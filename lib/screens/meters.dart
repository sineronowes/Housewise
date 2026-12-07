import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../db.dart';
import '../l10n.dart';
import '../logic.dart';
import '../meter_data.dart';
import '../meter_logic.dart';
import '../models.dart';
import '../scan.dart';
import '../util.dart';
import '../widgets.dart';

const List<String> meterTypes = ['electricity', 'gas', 'water'];

String defaultUnit(String type) => type == 'electricity' ? 'kWh' : 'm³';

Color meterColor(String type) {
  switch (type) {
    case 'electricity':
      return Colors.orange.shade700;
    case 'gas':
      return Colors.deepOrange.shade600;
    default:
      return Colors.blue.shade600;
  }
}

/// Weekly consumption with an up/down arrow against the previous period.
class TrendText extends StatelessWidget {
  final Consumption? trend;
  final String unit;
  final CrossAxisAlignment align;
  const TrendText({
    super.key,
    required this.trend,
    required this.unit,
    this.align = CrossAxisAlignment.end,
  });

  @override
  Widget build(BuildContext context) {
    final t = trend;
    final small = Theme.of(context).textTheme.bodySmall;
    if (t == null) {
      return Text(tr(context, 'need_readings'), style: small);
    }
    final pct = t.changePct;
    Widget? change;
    if (pct != null) {
      if (pct.abs() < 1) {
        change = Text('— ${tr(context, 'no_change')}', style: small);
      } else {
        final up = pct > 0;
        change = Text(
          '${up ? '▲' : '▼'} ${pct.abs().toStringAsFixed(0)}% ${tr(context, 'vs_previous')}',
          style: small?.copyWith(
            color: up ? expenseColor(context) : incomeColor(context),
            fontWeight: FontWeight.w600,
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${plainNum(t.perWeek)} $unit ${tr(context, 'per_week')}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        if (change != null) change,
      ],
    );
  }
}

/// Camera / gallery -> read the photo -> open the reading form with suggestions.
Future<void> chooseAndScan(BuildContext context, {int? meterId}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: Text(tr(ctx, 'scan_camera')),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: Text(tr(ctx, 'from_gallery')),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return;

  final failMsg = tr(context, 'photo_failed');
  final progressMsg = tr(context, 'scanning');
  String? path;
  try {
    path = await pickMeterImage(source);
  } catch (_) {
    if (context.mounted) toast(context, failMsg);
    return;
  }
  if (path == null || !context.mounted) return;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(child: Text(progressMsg)),
          ],
        ),
      ),
    ),
  );

  String text = '';
  bool failed = false;
  try {
    text = await recognizeText(path);
  } catch (_) {
    failed = true;
  }

  final meters = await Db.meters();
  final refs = [
    for (final m in meters)
      MeterRef((m['id'] as num).toInt(), m['meter_no'] as String?),
  ];
  final int? matchedId = meterId ?? matchMeterId(text, refs);
  String? type = guessMeterType(text);
  double? lastValue;
  final exclude = <String>{};
  if (matchedId != null) {
    for (final m in meters) {
      if ((m['id'] as num).toInt() == matchedId) {
        type = m['type'] as String;
        final no = (m['meter_no'] as String?) ?? '';
        final digits = no.replaceAll(RegExp(r'[^0-9]'), '');
        if (digits.isNotEmpty) exclude.add(digits);
      }
    }
    final rs = await Db.readings(matchedId);
    if (rs.isNotEmpty) lastValue = (rs.first['value'] as num).toDouble();
  }
  final cands = readingCandidates(text, lastValue: lastValue, excludeDigits: exclude);

  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop(); // close progress dialog
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ReadingEditScreen(
        meterId: matchedId,
        photoPath: path,
        ocrText: text,
        guessedType: type,
        candidates: cands,
        autoMatched: meterId == null && matchedId != null,
        ocrFailed: failed,
      ),
    ),
  );
}

// ------------------------------------------------------------------ tab

class MetersTab extends StatefulWidget {
  const MetersTab({super.key});

  @override
  State<MetersTab> createState() => _MetersTabState();
}

class _MetersTabState extends State<MetersTab> {
  List<MeterSummary> _items = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await loadMeterSummaries();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loaded = true;
    });
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _push(const MeterEditScreen()),
        icon: const Icon(Icons.add),
        label: Text(tr(context, 'add_meter')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    await chooseAndScan(context);
                    _load();
                  },
                  icon: const Icon(Icons.document_scanner),
                  label: Text(tr(context, 'scan_meter')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => _push(const ReadingEditScreen()),
                  icon: const Icon(Icons.edit),
                  label: Text(tr(context, 'type_reading')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loaded && _items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(tr(context, 'no_meters_hint'), textAlign: TextAlign.center),
              ),
            ),
          for (final s in _items) _meterCard(context, s),
        ],
      ),
    );
  }

  Widget _meterCard(BuildContext context, MeterSummary s) {
    final no = (s.meter['meter_no'] as String?) ?? '';
    final latest = s.latest;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        isThreeLine: true,
        leading: CircleAvatar(
          backgroundColor: meterColor(s.type),
          foregroundColor: Colors.white,
          child: Icon(utilIcon(s.type)),
        ),
        title: Text(s.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(no.isEmpty ? tr(context, s.type) : '${tr(context, s.type)} · $no'),
            if (latest != null)
              Text(
                '${plainNum(s.latestValue!)} ${s.unit} · ${prettyDate(context, latest['date'] as String)}',
              ),
            if (s.due)
              Text(
                tr(context, 'reading_due'),
                style: TextStyle(
                  color: Colors.orange.shade800,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        trailing: TrendText(trend: s.trend, unit: s.unit),
        onTap: () => _push(MeterDetailScreen(meterId: s.id)),
      ),
    );
  }
}

// ------------------------------------------------------------------ detail

class MeterDetailScreen extends StatefulWidget {
  final int meterId;
  const MeterDetailScreen({super.key, required this.meterId});

  @override
  State<MeterDetailScreen> createState() => _MeterDetailScreenState();
}

class _MeterDetailScreenState extends State<MeterDetailScreen> {
  DbRow? _meter;
  List<DbRow> _rows = []; // newest first
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await Db.meter(widget.meterId);
    final rows = await Db.readings(widget.meterId);
    if (!mounted) return;
    if (m == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _meter = m;
      _rows = rows;
      _loaded = true;
    });
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final m = _meter;
    if (!_loaded || m == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final unit = (m['unit'] as String?) ?? '';
    final type = m['type'] as String;
    final asc = _rows.reversed.toList();
    final points = [
      for (final r in asc)
        ReadingPoint.fromIso(r['date'] as String, (r['value'] as num).toDouble()),
    ];
    final trend = consumptionTrend(points);
    final labels = <String>[];
    final deltas = <double>[];
    for (var i = 1; i < asc.length; i++) {
      final d = (asc[i]['value'] as num).toDouble() - (asc[i - 1]['value'] as num).toDouble();
      if (d < 0) continue;
      final date = DateTime.parse(asc[i]['date'] as String);
      labels.add('${date.day}/${date.month}');
      deltas.add(d);
    }
    final shownLabels = labels.length > 6 ? labels.sublist(labels.length - 6) : labels;
    final shownDeltas = deltas.length > 6 ? deltas.sublist(deltas.length - 6) : deltas;

    return Scaffold(
      appBar: AppBar(
        title: Text(m['name'] as String),
        actions: [
          IconButton(
            tooltip: tr(context, 'scan_meter'),
            icon: const Icon(Icons.document_scanner),
            onPressed: () async {
              await chooseAndScan(context, meterId: widget.meterId);
              _load();
            },
          ),
          IconButton(
            tooltip: tr(context, 'edit'),
            icon: const Icon(Icons.edit),
            onPressed: () => _push(MeterEditScreen(row: m)),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _push(ReadingEditScreen(meterId: widget.meterId)),
        icon: const Icon(Icons.add),
        label: Text(tr(context, 'add_reading')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: meterColor(type),
                        foregroundColor: Colors.white,
                        child: Icon(utilIcon(type)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          (m['meter_no'] as String?)?.isNotEmpty == true
                              ? '${tr(context, type)} · ${m['meter_no']}'
                              : tr(context, type),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_rows.isNotEmpty)
                    resultRow(
                      context,
                      tr(context, 'latest'),
                      '${plainNum((_rows.first['value'] as num).toDouble())} $unit',
                      big: true,
                    ),
                  const SizedBox(height: 4),
                  TrendText(trend: trend, unit: unit, align: CrossAxisAlignment.start),
                ],
              ),
            ),
          ),
          if (shownDeltas.length >= 2) ...[
            sectionTitle(context, '${tr(context, 'consumption')} ($unit)'),
            SimpleBars(labels: shownLabels, values: shownDeltas),
          ],
          sectionTitle(context, tr(context, 'readings')),
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text(tr(context, 'no_entries'))),
            ),
          for (var i = 0; i < _rows.length; i++) _readingTile(context, i, unit),
        ],
      ),
    );
  }

  Widget _readingTile(BuildContext context, int i, String unit) {
    final r = _rows[i];
    final value = (r['value'] as num).toDouble();
    String sub = prettyDate(context, r['date'] as String);
    if (i + 1 < _rows.length) {
      final prev = (_rows[i + 1]['value'] as num).toDouble();
      final d = value - prev;
      if (d >= 0) sub += ' · +${plainNum(d)} $unit';
    }
    final hasPhoto = (r['photo'] as String?)?.isNotEmpty == true;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: Icon(hasPhoto ? Icons.photo_camera : Icons.edit_note),
        title: Text('${plainNum(value)} $unit', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(sub),
        onTap: () => _push(ReadingEditScreen(row: r)),
      ),
    );
  }
}

// ------------------------------------------------------------------ meter form

class MeterEditScreen extends StatefulWidget {
  final DbRow? row;
  final String? initialType;
  final String ocrText;
  const MeterEditScreen({super.key, this.row, this.initialType, this.ocrText = ''});

  @override
  State<MeterEditScreen> createState() => _MeterEditScreenState();
}

class _MeterEditScreenState extends State<MeterEditScreen> {
  String _type = 'electricity';
  final _name = TextEditingController();
  final _no = TextEditingController();
  final _unit = TextEditingController();
  bool _unitTouched = false;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    if (r != null) {
      _type = r['type'] as String;
      _name.text = r['name'] as String;
      _no.text = (r['meter_no'] as String?) ?? '';
      _unit.text = (r['unit'] as String?) ?? defaultUnit(_type);
      _unitTouched = true;
    } else {
      final t = widget.initialType;
      if (t != null && meterTypes.contains(t)) _type = t;
      _unit.text = defaultUnit(_type);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _no.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim().isEmpty
        ? '${tr(context, _type)} ${tr(context, 'meter')}'
        : _name.text.trim();
    final id = await Db.saveMeter({
      'id': widget.row?['id'],
      'name': name,
      'type': _type,
      'meter_no': _no.text.trim(),
      'unit': _unit.text.trim().isEmpty ? defaultUnit(_type) : _unit.text.trim(),
    });
    if (!mounted) return;
    Navigator.of(context).pop(id);
  }

  Future<void> _delete() async {
    final id = widget.row?['id'];
    if (id == null) return;
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_meter_confirm'));
    if (!ok) return;
    await Db.deleteMeter((id as num).toInt());
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cands = meterNoCandidates(widget.ocrText);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.row == null ? tr(context, 'add_meter') : tr(context, 'edit')),
        actions: [
          if (widget.row != null)
            IconButton(
              tooltip: tr(context, 'delete'),
              icon: const Icon(Icons.delete),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(tr(context, 'meter_type'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final t in meterTypes)
                ChoiceChip(
                  avatar: Icon(utilIcon(t), size: 18),
                  label: Text(tr(context, t)),
                  selected: _type == t,
                  onSelected: (_) {
                    setState(() {
                      _type = t;
                      if (!_unitTouched) _unit.text = defaultUnit(t);
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: tr(context, 'meter_name'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _no,
            decoration: InputDecoration(
              labelText: tr(context, 'meter_no'),
              helperText: tr(context, 'meter_no_help'),
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
          if (cands.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(tr(context, 'possible_numbers'), style: Theme.of(context).textTheme.bodySmall),
            Wrap(
              spacing: 8,
              children: [
                for (final c in cands)
                  ActionChip(label: Text(c), onPressed: () => setState(() => _no.text = c)),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _unit,
            onChanged: (_) => _unitTouched = true,
            decoration: InputDecoration(
              labelText: tr(context, 'unit'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(tr(context, 'save')),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ reading form

class ReadingEditScreen extends StatefulWidget {
  final DbRow? row;
  final int? meterId;
  final String? photoPath; // new photo from the camera/gallery (not saved yet)
  final String ocrText;
  final String? guessedType;
  final List<double> candidates;
  final bool autoMatched;
  final bool ocrFailed;

  const ReadingEditScreen({
    super.key,
    this.row,
    this.meterId,
    this.photoPath,
    this.ocrText = '',
    this.guessedType,
    this.candidates = const [],
    this.autoMatched = false,
    this.ocrFailed = false,
  });

  @override
  State<ReadingEditScreen> createState() => _ReadingEditScreenState();
}

class _ReadingEditScreenState extends State<ReadingEditScreen> {
  List<DbRow> _meters = [];
  int? _meterId;
  DateTime _date = DateTime.now();
  final _value = TextEditingController();
  final _note = TextEditingController();
  String? _photo;
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    if (r != null) {
      _meterId = (r['meter_id'] as num).toInt();
      _value.text = fieldNum((r['value'] as num).toDouble());
      _date = DateTime.parse(r['date'] as String);
      _note.text = (r['note'] as String?) ?? '';
      _photo = r['photo'] as String?;
    } else {
      _meterId = widget.meterId;
    }
    _loadMeters();
  }

  @override
  void dispose() {
    _value.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadMeters() async {
    final m = await Db.meters();
    if (!mounted) return;
    setState(() {
      _meters = m;
      if (_meterId == null && m.length == 1 && widget.row == null) {
        _meterId = (m.first['id'] as num).toInt();
      }
    });
  }

  Future<void> _newMeter() async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => MeterEditScreen(
          initialType: widget.guessedType,
          ocrText: widget.ocrText,
        ),
      ),
    );
    if (id == null || !mounted) return;
    await _loadMeters();
    if (!mounted) return;
    setState(() => _meterId = id);
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    final v = parseNum(_value.text);
    if (_meterId == null) {
      setState(() => _error = tr(context, 'select_meter'));
      return;
    }
    if (v == null || v < 0) {
      setState(() => _error = tr(context, 'enter_valid_reading'));
      return;
    }
    final lowerTitle = tr(context, 'reading');
    final lowerMsg = tr(context, 'reading_lower');
    final dateIso = isoDate(_date);
    final myId = widget.row?['id'];

    // Warn if the value is below the previous reading (it may be a reset or a typo).
    final all = await Db.readings(_meterId); // newest first
    DbRow? prev;
    for (final r in all) {
      if (myId != null && r['id'] == myId) continue;
      if ((r['date'] as String).compareTo(dateIso) <= 0) {
        prev = r;
        break;
      }
    }
    if (prev != null && v < (prev['value'] as num).toDouble()) {
      if (!mounted) return;
      final ok = await confirm(context, lowerTitle, lowerMsg);
      if (!ok) return;
    }

    String? photo = _photo;
    if (widget.photoPath != null) photo = await savePhoto(widget.photoPath!);
    await Db.saveReading({
      'id': myId,
      'meter_id': _meterId,
      'value': v,
      'date': dateIso,
      'photo': photo,
      'source': widget.photoPath != null ? 'scan' : (widget.row?['source'] ?? 'manual'),
      'note': _note.text.trim(),
    });
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final id = widget.row?['id'];
    if (id == null) return;
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok) return;
    await Db.deleteReading((id as num).toInt());
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final previewPath = widget.photoPath ?? _photo;
    final scanned = widget.photoPath != null;
    String? unit;
    for (final m in _meters) {
      if ((m['id'] as num).toInt() == _meterId) unit = m['unit'] as String?;
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.row == null ? tr(context, 'add_reading') : tr(context, 'edit')),
        actions: [
          if (widget.row != null)
            IconButton(
              tooltip: tr(context, 'delete'),
              icon: const Icon(Icons.delete),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (previewPath != null && File(previewPath).existsSync())
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(previewPath),
                  height: 200,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          if (scanned)
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.ocrFailed)
                      Text(tr(context, 'scan_failed'))
                    else ...[
                      if (widget.autoMatched)
                        Text('✓ ${tr(context, 'matched_meter')}',
                            style: const TextStyle(fontWeight: FontWeight.bold))
                      else if (widget.guessedType != null)
                        Text(
                          '${tr(context, 'looks_like')}: ${tr(context, widget.guessedType!)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      Text(tr(context, 'scan_hint')),
                    ],
                  ],
                ),
              ),
            ),
          Text(tr(context, 'select_meter'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final m in _meters)
                ChoiceChip(
                  avatar: Icon(utilIcon(m['type'] as String), size: 18),
                  label: Text(m['name'] as String),
                  selected: _meterId == (m['id'] as num).toInt(),
                  onSelected: (_) => setState(() {
                    _meterId = (m['id'] as num).toInt();
                    _error = null;
                  }),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: Text(tr(context, 'new_meter')),
                onPressed: _newMeter,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (widget.candidates.isNotEmpty) ...[
            Text(tr(context, 'pick_reading'), style: Theme.of(context).textTheme.bodySmall),
            Wrap(
              spacing: 8,
              children: [
                for (final c in widget.candidates)
                  ActionChip(
                    label: Text(fieldNum(c)),
                    onPressed: () => setState(() {
                      _value.text = fieldNum(c);
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _value,
            autofocus: widget.row == null && !scanned,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 24),
            decoration: InputDecoration(
              labelText: tr(context, 'reading_value'),
              suffixText: unit,
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(prettyDate(context, isoDate(_date))),
            trailing: const Icon(Icons.edit_calendar),
            onTap: _pickDate,
          ),
          TextField(
            controller: _note,
            decoration: InputDecoration(
              labelText: tr(context, 'note'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(tr(context, 'save')),
          ),
        ],
      ),
    );
  }
}
