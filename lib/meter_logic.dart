/// Pure logic for meters: trends, reading extraction and meter recognition.

class ReadingPoint {
  final DateTime date; // UTC midnight
  final double value;
  const ReadingPoint(this.date, this.value);

  factory ReadingPoint.fromIso(String iso, double value) {
    final p = iso.split('-');
    return ReadingPoint(
      DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])),
      value,
    );
  }
}

class Consumption {
  final double lastDelta; // units used in the latest interval
  final int lastDays; // days in the latest interval
  final double perWeek; // latest rate, scaled to 7 days
  final double? prevPerWeek; // previous interval rate, scaled to 7 days
  final double? changePct; // change of rate vs previous interval
  const Consumption(
      this.lastDelta, this.lastDays, this.perWeek, this.prevPerWeek, this.changePct);
}

/// Uses the daily rate between consecutive readings, so it works for weekly,
/// fortnightly and monthly readings alike. Negative steps (meter reset) are skipped.
Consumption? consumptionTrend(List<ReadingPoint> points) {
  final pts = [...points]..sort((a, b) => a.date.compareTo(b.date));
  final rates = <double>[];
  double lastDelta = 0;
  int lastDays = 0;
  for (var i = 1; i < pts.length; i++) {
    final days = pts[i].date.difference(pts[i - 1].date).inDays;
    final delta = pts[i].value - pts[i - 1].value;
    if (days <= 0 || delta < 0) continue;
    rates.add(delta / days);
    lastDelta = delta;
    lastDays = days;
  }
  if (rates.isEmpty) return null;
  final r1 = rates.last;
  final double? r0 = rates.length > 1 ? rates[rates.length - 2] : null;
  double? change;
  if (r0 != null && r0 > 0) change = (r1 - r0) / r0 * 100;
  return Consumption(lastDelta, lastDays, r1 * 7, r0 == null ? null : r0 * 7, change);
}

class MeterRef {
  final int id;
  final String? meterNo;
  const MeterRef(this.id, this.meterNo);
}

/// Upper-cases, keeps letters and digits, and folds look-alike characters so
/// that OCR slips such as O/0, I/1, S/5, B/8 still match.
String foldText(String s) {
  final b = StringBuffer();
  for (final rune in s.toUpperCase().runes) {
    final ch = String.fromCharCode(rune);
    switch (ch) {
      case 'O':
      case 'Q':
      case 'D':
        b.write('0');
        break;
      case 'I':
      case 'L':
        b.write('1');
        break;
      case 'Z':
        b.write('2');
        break;
      case 'S':
        b.write('5');
        break;
      case 'B':
        b.write('8');
        break;
      default:
        if (RegExp(r'[A-Z0-9]').hasMatch(ch)) b.write(ch);
    }
  }
  return b.toString();
}

/// Finds which saved meter the photo belongs to, by its meter number / model.
int? matchMeterId(String ocrText, List<MeterRef> meters) {
  final text = foldText(ocrText);
  int? best;
  int bestLen = 0;
  for (final m in meters) {
    final no = m.meterNo;
    if (no == null) continue;
    final f = foldText(no);
    if (f.length < 5) continue;
    if (text.contains(f) && f.length > bestLen) {
      best = m.id;
      bestLen = f.length;
    }
  }
  return best;
}

final Map<String, List<(RegExp, int)>> _typePatterns = {
  'electricity': [
    (RegExp(r'k\s?w\s?h', caseSensitive: false), 3),
    (RegExp(r'\b(wapda|lesco|iesco|fesco|mepco|pesco|hesco|gepco|qesco|sepco|tesco|k-?electric)\b', caseSensitive: false), 3),
    (RegExp(r'\b(electric|electricity|energy|volts?|230\s?v|240\s?v|50\s?hz|hexing|sanxing|escort|holley|landis)\b', caseSensitive: false), 2),
  ],
  'gas': [
    (RegExp(r'\b(gas|sngpl|ssgc|mmbtu|btu|diaphragm|qmax|nm3)\b', caseSensitive: false), 3),
    (RegExp(r'm\s?[³3]\s?/\s?h', caseSensitive: false), 2),
    (RegExp(r'\b(g4|g6|g10)\b', caseSensitive: false), 2),
  ],
  'water': [
    (RegExp(r'\b(water|wasa|kwsb|cubic)\b', caseSensitive: false), 3),
    (RegExp(r'\bdn\s?(15|20|25|32|40)\b', caseSensitive: false), 2),
    (RegExp(r'm\s?[³3]', caseSensitive: false), 1),
  ],
};

/// Guesses electricity / gas / water from words printed on the meter.
/// Returns null when the text is not clear enough.
String? guessMeterType(String text) {
  final scores = <String, int>{};
  _typePatterns.forEach((type, pats) {
    var s = 0;
    for (final (re, w) in pats) {
      if (re.hasMatch(text)) s += w;
    }
    scores[type] = s;
  });
  String? best;
  int bestScore = 0;
  bool tie = false;
  scores.forEach((t, s) {
    if (s > bestScore) {
      best = t;
      bestScore = s;
      tie = false;
    } else if (s == bestScore && s > 0) {
      tie = true;
    }
  });
  if (bestScore < 2 || tie) return null;
  return best;
}

/// Number-like strings from the photo text that could be the meter reading.
/// If [lastValue] is known, readings at or above it come first (closest first).
List<double> readingCandidates(String text,
    {double? lastValue, Set<String> excludeDigits = const {}}) {
  final found = <String>[];
  for (final raw in text.split(RegExp(r'[\r\n]+'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    // Digit windows are often read as "0 1 2 3 4": join them.
    if (RegExp(r'^[\d\s.,]+$').hasMatch(line) &&
        RegExp(r'\d').allMatches(line).length >= 3) {
      found.add(line.replaceAll(RegExp(r'\s+'), ''));
    }
    for (final m in RegExp(r'\d{2,9}(?:[.,]\d{1,3})?').allMatches(line)) {
      found.add(m.group(0)!);
    }
  }
  final seen = <double>{};
  final out = <double>[];
  for (final s in found) {
    final digits = s.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 3 || digits.length > 9) continue;
    if (excludeDigits.contains(digits)) continue;
    final v = double.tryParse(s.replaceAll(',', '.'));
    if (v == null) continue;
    if (seen.add(v)) out.add(v);
  }
  if (lastValue != null) {
    final above = out.where((v) => v >= lastValue).toList()
      ..sort((a, b) => (a - lastValue).compareTo(b - lastValue));
    final below = out.where((v) => v < lastValue).toList();
    return [...above, ...below].take(8).toList();
  }
  return out.take(8).toList();
}

/// Longer codes that could be the meter number or model.
List<String> meterNoCandidates(String text) {
  final out = <String>[];
  for (final m in RegExp(r'[A-Z0-9][A-Z0-9\-]{5,15}').allMatches(text.toUpperCase())) {
    final t = m.group(0)!;
    if (RegExp(r'\d').allMatches(t).length < 4) continue;
    if (!out.contains(t)) out.add(t);
  }
  return out.take(5).toList();
}
