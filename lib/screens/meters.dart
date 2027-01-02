import 'package:flutter/material.dart';

import '../db.dart';
import '../files.dart';
import '../l10n.dart';
import '../logic.dart';
import '../meter_data.dart';
import '../meter_logic.dart';
import '../models.dart';
import '../scan/parse.dart';
import '../scan/scanner.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';
import 'meter_camera.dart';
import 'receipts.dart';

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

/// The saved picture of the meter digits; tap to enlarge.
Widget _strip(BuildContext context, String rel, double height) => GestureDetector(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => PhotoViewScreen(rel: rel))),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          photoFile(rel),
          height: height,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );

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
          FilledButton.icon(
            onPressed: () => _push(const ReadingEditScreen()),
            icon: const Icon(Icons.edit),
            label: Text(tr(context, 'type_reading')),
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
    final color = meterColor(s.type);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: glassBox(glow: color, radius: 18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _push(MeterDetailScreen(meterId: s.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color.lerp(color, Colors.white, 0.2)!, color],
                      ),
                      boxShadow: [BoxShadow(color: color.withAlpha(110), blurRadius: 10)],
                    ),
                    child: Icon(utilIcon(s.type), color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: hwTitle(size: 16, color: Hw.cyan)),
                        Text(
                            no.isEmpty ? tr(context, s.type) : '${tr(context, s.type)} · $no',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Hw.muted, fontSize: 12)),
                      ],
                    ),
                  ),
                  if (s.due)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Hw.amber.withAlpha(36),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Hw.amber.withAlpha(150)),
                      ),
                      child: Text(tr(context, 'reading_due'),
                          style: const TextStyle(
                              color: Hw.amber, fontSize: 10.5, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (latest != null)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(readingNum(s.latestValue!),
                        style: hwTitle(size: 24, color: Colors.white)),
                    const SizedBox(width: 5),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(s.unit,
                          style: const TextStyle(color: Hw.muted, fontSize: 13)),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(prettyDate(context, latest['date'] as String),
                          style: const TextStyle(
                              color: Hw.purple, fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(50),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TrendText(
                    trend: s.trend, unit: s.unit, align: CrossAxisAlignment.start),
              ),
            ],
          ),
        ),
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
                      '${readingNum((_rows.first['value'] as num).toDouble())} $unit',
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
      if (d >= 0) sub += ' · +${readingNum(d)} $unit';
    }
    final photo = r['photo'] as String?;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.edit_note),
            title: Text('${readingNum(value)} $unit',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(sub),
            onTap: () => _push(ReadingEditScreen(row: r)),
          ),
          if (photo != null && photo.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: _strip(context, photo, 64),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ meter form

class MeterEditScreen extends StatefulWidget {
  final DbRow? row;
  final String? initialType;
  const MeterEditScreen({super.key, this.row, this.initialType});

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
  final bool autoScan;

  const ReadingEditScreen({super.key, this.row, this.meterId, this.autoScan = false});

  @override
  State<ReadingEditScreen> createState() => _ReadingEditScreenState();
}

class _ReadingEditScreenState extends State<ReadingEditScreen> {
  List<DbRow> _meters = [];
  int? _meterId;
  DateTime _date = DateTime.now();
  final _value = TextEditingController();
  final _note = TextEditingController();
  String? _error;
  List<double> _found = []; // other possible readings from the photo
  bool _fromPhoto = false;
  String? _photo; // saved digit strip or picture
  String? _newPhoto; // removed again if not saved

  Future<void> _readPhoto() async {
    MeterShot? shot;
    final result = await scan(context, folder: 'meter_photos', document: false, camera: () async {
      shot = await Navigator.of(context).push<MeterShot>(
        MaterialPageRoute<MeterShot>(builder: (_) => const MeterCameraScreen()),
      );
      return shot?.path;
    });
    if (result == null || !mounted) return;
    if (result.photo != null) {
      await deletePhoto(_newPhoto);
      if (!mounted) return;
      setState(() {
        _photo = result.photo;
        _newPhoto = result.photo;
      });
    }
    final lines = result.first;
    if (lines.isEmpty) return;
    // Pick the meter whose number is visible in the photo.
    final digits = lines.map((l) => l.text).join(' ').replaceAll(RegExp(r'[^0-9]'), '');
    for (final m in _meters) {
      final no = ((m['meter_no'] as String?) ?? '').replaceAll(RegExp(r'\D'), '');
      if (no.length >= 5 && digits.contains(no)) _meterId = (m['id'] as num).toInt();
    }
    double? previous;
    var meterNo = '';
    if (_meterId != null) {
      final all = await Db.readings(_meterId);
      if (all.isNotEmpty) previous = (all.first['value'] as num).toDouble();
      for (final m in _meters) {
        if ((m['id'] as num).toInt() == _meterId) meterNo = (m['meter_no'] as String?) ?? '';
      }
    }
    if (!mounted) return;
    final found = meterCandidates(lines, previous: previous, meterNo: meterNo);
    if (shot != null) {
      // What is inside the frame comes first.
      final framed = stripReading(lines, redStart: shot!.redStart);
      if (framed != null) {
        found.remove(framed);
        found.insert(0, framed);
      }
    }
    setState(() {
      _found = found;
      _error = found.isEmpty ? tr(context, 'scan_failed') : null;
      if (found.isNotEmpty) {
        _value.text = fieldNum(found.first);
        _fromPhoto = true;
        _date = DateTime.now();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    if (r != null) {
      _meterId = (r['meter_id'] as num).toInt();
      _value.text = fieldNum((r['value'] as num).toDouble());
      _date = DateTime.parse(r['date'] as String);
      _note.text = (r['note'] as String?) ?? '';
    } else {
      _meterId = widget.meterId;
    }
    _photo = r?['photo'] as String?;
    _loadMeters().then((_) {
      if (widget.autoScan && mounted) _readPhoto();
    });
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
        builder: (_) => const MeterEditScreen(),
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

    await Db.saveReading({
      'id': myId,
      'meter_id': _meterId,
      'value': v,
      'date': dateIso,
      'source': _fromPhoto ? 'photo' : (widget.row?['source'] ?? 'manual'),
      'photo': _photo,
      'note': _note.text.trim(),
    });
    final old = widget.row?['photo'] as String?;
    if (old != null && old != _photo) await Db.deletePhotoFile(old);
    _newPhoto = null;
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
    String? unit;
    for (final m in _meters) {
      if ((m['id'] as num).toInt() == _meterId) unit = m['unit'] as String?;
    }
    return PopScope(
      onPopInvokedWithResult: (didPop, result) async {
        if (_newPhoto != null) await deletePhoto(_newPhoto);
      },
      child: Scaffold(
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
          FilledButton.tonalIcon(
            onPressed: _readPhoto,
            icon: const Icon(Icons.document_scanner),
            label: Text(tr(context, 'read_meter')),
          ),
          if (_photo != null) ...[
            const SizedBox(height: 8),
            _strip(context, _photo!, 90),
          ],
          if (_found.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(tr(context, 'check_reading'), style: const TextStyle(color: Hw.amber)),
            Wrap(
              spacing: 8,
              children: [
                for (final v in _found)
                  ChoiceChip(
                    label: Text(readingNum(v)),
                    selected: parseNum(_value.text) == v,
                    onSelected: (_) => setState(() => _value.text = fieldNum(v)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _value,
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
    ),
    );
  }
}
