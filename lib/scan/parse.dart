/// Pure logic that turns recognised text into entries. No Flutter imports, so it is unit tested.
library;

class OcrLine {
  final String text;
  final double left, top, right, bottom;
  const OcrLine(this.text, this.left, this.top, this.right, this.bottom);
  double get height => bottom - top;
  double get cy => (top + bottom) / 2;
}

/// Joins pieces that sit on the same printed line, ordered left to right.
List<List<OcrLine>> groupRows(List<OcrLine> lines) {
  final sorted = [...lines]..sort((a, b) => a.cy.compareTo(b.cy));
  final rows = <List<OcrLine>>[];
  for (final l in sorted) {
    if (rows.isNotEmpty) {
      final last = rows.last.last;
      if ((l.cy - last.cy).abs() < 0.6 * (l.height < last.height ? l.height : last.height)) {
        rows.last.add(l);
        continue;
      }
    }
    rows.add([l]);
  }
  for (final r in rows) {
    r.sort((a, b) => a.left.compareTo(b.left));
  }
  return rows;
}

String rowText(List<OcrLine> r) => r.map((e) => e.text).join('  ');

// ---------------------------------------------------------------- dates

const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

final _isoRe = RegExp(r'\b(20\d\d)[-/.](\d{1,2})[-/.](\d{1,2})\b');
final _dmyRe = RegExp(r'\b(\d{1,2})[-/.](\d{1,2})[-/.](20\d\d|\d\d)\b');
final _dMonRe = RegExp(
    r'\b(\d{1,2})[-/. ]{0,2}(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[-/., ]{0,3}(20\d\d|\d\d)\b',
    caseSensitive: false);
final _monDRe = RegExp(
    r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[-/. ]{1,2}(\d{1,2})[-/., ]{1,3}(20\d\d)\b',
    caseSensitive: false);

DateTime? _date(int y, int m, int d) {
  if (y < 100) y += 2000;
  if (y < 2000 || y > 2099 || m < 1 || m > 12 || d < 1) return null;
  final out = DateTime(y, m, d);
  return out.month == m ? out : null;
}

class FoundDate {
  final DateTime date;
  final int start, end;
  const FoundDate(this.date, this.start, this.end);
}

/// First date in [s]. Numbers are read day first, as printed in Pakistan.
FoundDate? findDate(String s) {
  final found = <FoundDate>[];
  void add(RegExp re, DateTime? Function(Match) f) {
    for (final m in re.allMatches(s)) {
      final d = f(m);
      if (d != null) {
        found.add(FoundDate(d, m.start, m.end));
        return;
      }
    }
  }

  int n(Match m, int g) => int.parse(m.group(g)!);
  int mon(Match m, int g) => _months.indexOf(m.group(g)!.toLowerCase()) + 1;
  add(_isoRe, (m) => _date(n(m, 1), n(m, 2), n(m, 3)));
  add(_dmyRe, (m) => _date(n(m, 3), n(m, 2), n(m, 1)));
  add(_dMonRe, (m) => _date(n(m, 3), mon(m, 2), n(m, 1)));
  add(_monDRe, (m) => _date(n(m, 3), mon(m, 1), n(m, 2)));
  if (found.isEmpty) return null;
  found.sort((a, b) => a.start.compareTo(b.start));
  return found.first;
}

// ---------------------------------------------------------------- money

class Money {
  final double value; // always positive
  final bool negative;
  final String mark; // 'cr', 'dr' or ''
  final bool exact; // printed with a comma or decimals
  final double right; // right edge on the page
  const Money(this.value, this.negative, this.mark, this.exact, this.right);
}

final _moneyRe = RegExp(
    r'(?<![\w./-])(-)?\(?((?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?)\)?(?:\s?(cr|dr)\b\.?)?(?![\w/])(?![.,-]\d)',
    caseSensitive: false);

/// Amounts on one row, left to right. Dates are skipped.
List<Money> findMoney(List<OcrLine> row) {
  final out = <Money>[];
  for (final l in row) {
    var t = l.text;
    for (var d = findDate(t); d != null; d = findDate(t)) {
      t = t.replaceRange(d.start, d.end, ' ' * (d.end - d.start));
    }
    for (final m in _moneyRe.allMatches(t)) {
      final raw = m.group(2)!;
      final v = double.tryParse(raw.replaceAll(',', ''));
      if (v == null || v > 999999999) continue;
      final right = l.left + (l.right - l.left) * (m.end / (t.isEmpty ? 1 : t.length));
      out.add(Money(v, m.group(1) != null, (m.group(3) ?? '').toLowerCase(),
          raw.contains(',') || raw.contains('.'), right));
    }
  }
  return out;
}

// ---------------------------------------------------------------- categories

const Map<String, List<String>> _catWords = {
  'fuel': ['petrol', 'diesel', 'fuel', 'pso ', 'shell', 'total parco', 'attock'],
  'utilities': [
    'electric', 'iesco', 'lesco', 'k-electric', 'kelectric', 'pesco', 'gepco', 'fesco', 'mepco',
    'sngpl', 'ssgc', 'sui gas', 'wasa', 'ptcl', 'jazz', 'zong', 'ufone', 'telenor', 'internet'
  ],
  'school': ['school', 'college', 'university', 'tuition', 'academy', 'books'],
  'health': ['hospital', 'clinic', 'pharmacy', 'pharma', 'medical', 'laborator', 'chemist'],
  'food': ['restaurant', 'food', 'bakery', 'grocer', 'mart', 'cafe', 'pizza', 'kfc', 'sweets'],
  'rent': ['rent'],
  'transport': ['careem', 'uber', 'indrive', 'toll', 'airline', 'railway', 'daewoo', 'm-tag'],
  'shopping': ['store', 'shop', 'cloth', 'garment', 'shoes', 'electronics', 'daraz', 'pos '],
};

String guessExpenseCat(String text) {
  final t = '${text.toLowerCase()} ';
  for (final e in _catWords.entries) {
    for (final w in e.value) {
      if (RegExp('\\b${RegExp.escape(w)}').hasMatch(t)) return e.key;
    }
  }
  return 'other';
}

String guessIncomeCat(String text) {
  final t = text.toLowerCase();
  if (t.contains('salary') || t.contains('payroll') || t.contains('pension')) return 'salary';
  if (t.contains('rent')) return 'rental';
  return 'other_income';
}

// ---------------------------------------------------------------- receipts

class ReceiptData {
  final String? store;
  final double? total;
  final bool totalSure; // found next to a "total" label
  final DateTime? date;
  final String category;
  const ReceiptData(this.store, this.total, this.totalSure, this.date, this.category);
}

const _totalLabels = [
  'grand total', 'net payable', 'net amount', 'amount payable', 'total payable', 'amount due',
  'total amount', 'bill amount', 'net total', 'total'
];

String? _storeName(List<List<OcrLine>> rows) {
  final skip = RegExp(r'receipt|invoice|sales tax|welcome|duplicate|original|customer copy|date|ntn|strn',
      caseSensitive: false);
  for (final r in rows.take(6)) {
    final t = rowText(r).trim();
    if (RegExp(r'[A-Za-z]').allMatches(t).length >= 3 && !skip.hasMatch(t)) {
      return t.length > 60 ? t.substring(0, 60) : t;
    }
  }
  return null;
}

ReceiptData parseReceipt(List<OcrLine> lines) {
  final rows = groupRows(lines);
  double? total;
  var sure = false;
  outer:
  for (final label in _totalLabels) {
    for (var i = rows.length - 1; i >= 0; i--) {
      final t = rowText(rows[i]).toLowerCase();
      if (!t.contains(label)) continue;
      if (RegExp(r'sub\s?-?total|total (items|qty|quantity|discount|tax|gst)').hasMatch(t)) continue;
      var m = findMoney(rows[i]);
      if (m.isEmpty && i + 1 < rows.length) m = findMoney(rows[i + 1]);
      if (m.isEmpty || m.last.value <= 0) continue;
      total = m.last.value;
      sure = true;
      break outer;
    }
  }
  if (total == null) {
    for (final r in rows) {
      for (final m in findMoney(r)) {
        if (m.exact && (total == null || m.value > total)) total = m.value;
      }
    }
  }
  DateTime? date;
  for (final r in rows) {
    date = findDate(rowText(r))?.date;
    if (date != null) break;
  }
  final all = rows.map(rowText).join('\n');
  return ReceiptData(_storeName(rows), total, sure, date, guessExpenseCat(all));
}

// ---------------------------------------------------------------- warranty cards

class WarrantyData {
  final String? item, brand, store, serial;
  final int? months;
  final DateTime? date;
  const WarrantyData(this.item, this.brand, this.store, this.serial, this.months, this.date);
}

const _brands = [
  'Haier', 'Dawlance', 'PEL', 'Orient', 'Gree', 'Kenwood', 'Samsung', 'LG', 'Sony', 'Philips',
  'Waves', 'TCL', 'Panasonic', 'Xiaomi', 'Infinix', 'Tecno', 'Vivo', 'Oppo', 'Realme', 'Apple',
  'HP', 'Dell', 'Lenovo', 'Super Asia', 'Homage', 'Anex', 'Westpoint', 'Hisense', 'EcoStar'
];

const _items = [
  'Refrigerator', 'Deep Freezer', 'Air Conditioner', 'Washing Machine', 'Microwave', 'Water Dispenser',
  'LED TV', 'Television', 'Mobile Phone', 'Smartphone', 'Laptop', 'Printer', 'Geyser', 'Heater',
  'Fan', 'Iron', 'Blender', 'Juicer', 'Battery', 'UPS', 'Inverter', 'Solar Panel'
];

String? _firstWord(List<String> words, String text) {
  for (final w in words) {
    if (RegExp('\\b${RegExp.escape(w)}\\b', caseSensitive: false).hasMatch(text)) return w;
  }
  return null;
}

WarrantyData parseWarranty(List<OcrLine> lines) {
  final rows = groupRows(lines);
  final all = rows.map(rowText).join('\n');

  int? months;
  final num1 = RegExp(r'\b(\d{1,2}|one|two|three|five)\s*[- ]?\s*(years?|yrs?|months?)\b',
          caseSensitive: false)
      .firstMatch(all);
  if (num1 != null) {
    const words = {'one': 1, 'two': 2, 'three': 3, 'five': 5};
    final n = words[num1.group(1)!.toLowerCase()] ?? int.parse(num1.group(1)!);
    final m = num1.group(2)!.toLowerCase().startsWith('m') ? n : n * 12;
    if (m > 0 && m <= 144) months = m;
  }

  final serial = RegExp(
          r'(?:serial\s*(?:no|number)?|s/n|sr\.?\s*no|imei)[\s.:#-]*((?=[A-Z-]*\d)[A-Z0-9-]{5,})',
          caseSensitive: false)
      .firstMatch(all)
      ?.group(1);

  DateTime? date;
  for (final r in rows) {
    date = findDate(rowText(r))?.date;
    if (date != null) break;
  }
  final brand = _firstWord(_brands, all);
  return WarrantyData(_firstWord(_items, all), brand, _storeName(rows), serial, months, date);
}

// ---------------------------------------------------------------- bank statements

class StatementEntry {
  final DateTime date;
  String description;
  final double amount;
  bool income;
  bool checked; // direction confirmed by the running balance
  final double? balance;
  StatementEntry(this.date, this.description, this.amount, this.income, this.checked, this.balance);
}

class _Raw {
  final DateTime date;
  String desc;
  final double amount;
  final double? balance;
  final bool? hint; // true = money in
  _Raw(this.date, this.desc, this.amount, this.balance, this.hint);
}

bool _near(double a, double b) => (a - b).abs() < 0.011;

double _signed(Money m) => m.negative || m.mark == 'dr' ? -m.value : m.value;

List<StatementEntry> parseStatement(List<List<OcrLine>> pages) {
  final raws = <_Raw>[];
  double? opening;
  double? debitX, creditX;
  final inWords = RegExp(
      r'salary|deposit|received|incoming|inward|credit(?! card)|profit paid|reversal|refund|\bfrom\b',
      caseSensitive: false);

  for (final page in pages) {
    var last = -1; // row that may receive a wrapped description
    for (final row in groupRows(page)) {
      final text = rowText(row);
      final low = text.toLowerCase();

      // Column headings
      double? dx, cx;
      for (final l in row) {
        final t = l.text.toLowerCase();
        if (RegExp(r'debit|withdrawal').hasMatch(t)) dx = l.right;
        if (RegExp(r'credit|deposit').hasMatch(t)) cx = l.right;
      }
      if (dx != null && cx != null && dx != cx && findDate(text) == null) {
        debitX = dx;
        creditX = cx;
        continue;
      }

      final money = findMoney(row).where((m) => m.exact).toList();
      if (RegExp(r'opening balance|brought forward|balance b/f').hasMatch(low)) {
        if (money.isNotEmpty) opening ??= _signed(money.last);
        last = -1;
        continue;
      }
      if (RegExp(r'closing balance|carried forward|total|statement (period|date)|page \d').hasMatch(low)) {
        last = -1;
        continue;
      }

      final date = findDate(text);
      if (date == null || date.start > 14 || money.isEmpty) {
        // A second line of the description.
        if (date == null && money.isEmpty && last >= 0 && text.length < 80) {
          raws[last].desc = '${raws[last].desc} $text'.trim();
          last = -1;
        }
        continue;
      }

      final balance = money.length >= 2 ? _signed(money.last) : null;
      final moves = (money.length >= 2 ? money.sublist(0, money.length - 1) : money)
          .where((m) => m.value > 0)
          .toList();
      if (moves.isEmpty) continue;
      final m = moves.last;

      bool? hint;
      if (m.mark == 'cr') {
        hint = true;
      } else if (m.mark == 'dr' || m.negative) {
        hint = false;
      } else if (debitX != null && creditX != null) {
        hint = (m.right - creditX).abs() < (m.right - debitX).abs();
      }

      var desc = text.substring(date.end);
      for (var d = findDate(desc); d != null; d = findDate(desc)) {
        desc = desc.replaceRange(d.start, d.end, ' ');
      }
      desc = desc
          .replaceAll(RegExp(r'-?\(?\d{1,3}(,\d{2,3})*\.\d{1,2}\)?(\s?(CR|DR)\b)?', caseSensitive: false), ' ')
          .replaceAll(RegExp(r'\d{1,3}(,\d{2,3})+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      raws.add(_Raw(date.date, desc, m.value, balance, hint));
      last = raws.length - 1;
    }
  }

  // Which way does the statement run? Use whichever order makes the balances add up.
  bool fits(int i, double? other) {
    final b = raws[i].balance;
    return b != null && other != null && _near((b - other).abs(), raws[i].amount);
  }

  var down = 0, up = 0;
  for (var i = 0; i < raws.length; i++) {
    if (i > 0 && fits(i, raws[i - 1].balance)) down++;
    if (i + 1 < raws.length && fits(i, raws[i + 1].balance)) up++;
  }
  final newestFirst = up > down;

  final out = <StatementEntry>[];
  for (var i = 0; i < raws.length; i++) {
    final r = raws[i];
    final j = newestFirst ? i + 1 : i - 1;
    final prev = (j >= 0 && j < raws.length) ? raws[j].balance : opening;
    final proven = fits(i, prev);
    final income = proven ? r.balance! > prev! : (r.hint ?? inWords.hasMatch(r.desc));
    out.add(StatementEntry(r.date, r.desc, r.amount, income, proven, r.balance));
  }
  return out;
}

// ---------------------------------------------------------------- meters

/// Likely meter readings, best first. [previous] is the last saved reading.
List<double> meterCandidates(List<OcrLine> lines, {double? previous, String meterNo = ''}) {
  final ignore = RegExp(r'\d\s*(v|hz|a)\b|imp|rev|/kwh|class|type|ser(ial)?\b|\bs/?n\b|\bno\b|made|iec|year',
      caseSensitive: false);
  final no = meterNo.replaceAll(RegExp(r'\D'), '');
  final scored = <double, double>{};
  var tallest = 1.0;
  for (final l in lines) {
    if (l.height > tallest) tallest = l.height;
  }
  for (final row in groupRows(lines)) {
    var text = rowText(row);
    if (ignore.hasMatch(text)) continue;
    if (findDate(text) != null) continue;
    // Rolling-number meters are often read with gaps between the digits.
    text = text.replaceAllMapped(RegExp(r'(?<![\d.])\d(?:\s+\d){2,}(?![\d.])'),
        (m) => m.group(0)!.replaceAll(RegExp(r'\s'), ''));
    final size = row.map((e) => e.height).reduce((a, b) => a > b ? a : b) / tallest;
    for (final m in RegExp(r'(?<![\d.])\d{2,8}(?:\.\d{1,3})?(?![\d.])').allMatches(text)) {
      final raw = m.group(0)!;
      if (no.isNotEmpty && raw == no) continue;
      final v = double.parse(raw);
      var score = size * 2;
      if (raw.split('.').first.length >= 4) score += 0.5;
      if (RegExp(r'kwh|m3|m³', caseSensitive: false).hasMatch(text)) score += 1;
      if (previous != null) {
        if (v >= previous && v - previous <= 3000) {
          score += 3 - (v - previous) / 3000;
        } else if (v < previous) {
          score -= 1;
        }
      }
      if (score > (scored[v] ?? -99)) scored[v] = score;
    }
  }
  final keys = scored.keys.toList()..sort((a, b) => scored[b]!.compareTo(scored[a]!));
  return keys.take(4).toList();
}

/// The value inside the camera frame: the row with the most digits, read as one number.
/// [redStart] is where red digits begin; those are decimals.
double? stripReading(List<OcrLine> lines, {double? redStart}) {
  var digits = '';
  var left = 0.0, right = 0.0;
  var dot = false;
  for (final row in groupRows(lines)) {
    final raw = rowText(row)
        .replaceAll(RegExp(r'[Oo]'), '0')
        .replaceAll(RegExp(r'kwh|m3|m³', caseSensitive: false), '');
    final d = raw.replaceAll(RegExp(r'[^0-9.,]'), '').replaceAll(',', '.');
    final only = d.replaceAll('.', '');
    if (only.length > digits.replaceAll('.', '').length) {
      digits = d;
      left = row.first.left;
      right = row.last.right;
      dot = d.contains('.');
    }
  }
  var only = digits.replaceAll('.', '');
  if (only.length < 2 || only.length > 10) return null;
  if (dot) return double.tryParse(digits);
  if (redStart != null && right > left) {
    final n = ((right - redStart) / (right - left) * only.length).round();
    if (n >= 1 && n <= 3 && n < only.length) {
      only = '${only.substring(0, only.length - n)}.${only.substring(only.length - n)}';
    }
  }
  return double.tryParse(only);
}
