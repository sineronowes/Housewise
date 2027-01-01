import 'package:flutter/material.dart';

import '../db.dart';
import '../files.dart';
import '../l10n.dart';
import '../scan/parse.dart';
import '../scan/scanner.dart';
import '../theme.dart';
import '../util.dart';
import 'receipts.dart';

/// Warranty end date: purchase date plus [months] months.
String warrantyExpiry(DateTime purchase, int months) {
  final total = purchase.month - 1 + months;
  final year = purchase.year + total ~/ 12;
  final month = total % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = purchase.day > lastDay ? lastDay : purchase.day;
  return isoDate(DateTime(year, month, day));
}

int daysLeft(String expiryIso) {
  final e = DateTime.parse(expiryIso);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return DateTime(e.year, e.month, e.day).difference(today).inDays;
}

class WarrantiesScreen extends StatefulWidget {
  const WarrantiesScreen({super.key});

  @override
  State<WarrantiesScreen> createState() => _WarrantiesScreenState();
}

class _WarrantiesScreenState extends State<WarrantiesScreen> {
  List<DbRow> _rows = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Db.warranties();
    if (!mounted) return;
    setState(() {
      _rows = r;
      _loaded = true;
    });
  }

  Future<void> _open([DbRow? row, bool autoScan = false]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
          builder: (_) => WarrantyEditScreen(row: row, autoScan: autoScan)),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    // Active ones first (soonest end first), expired ones last.
    final active = [for (final r in _rows) if (daysLeft(r['expiry'] as String) >= 0) r];
    final expired = [for (final r in _rows) if (daysLeft(r['expiry'] as String) < 0) r];
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_warranty'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(null, true),
        icon: const Icon(Icons.document_scanner),
        label: Text(tr(context, 'add_warranty')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (_loaded && _rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(tr(context, 'no_warranties'))),
            ),
          for (final r in active) _tile(context, r),
          for (final r in expired) _tile(context, r),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, DbRow r) {
    final left = daysLeft(r['expiry'] as String);
    final Color c = left < 0 ? Hw.red : (left <= 30 ? Hw.amber : Hw.green);
    final String status = left < 0
        ? tr(context, 'expired')
        : '$left ${tr(context, 'days_left')}';
    final photo = r['photo'] as String?;
    final brand = (r['brand'] as String?) ?? '';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 52,
            height: 52,
            child: photo != null && photo.isNotEmpty
                ? Image.file(
                    photoFile(photo),
                    fit: BoxFit.cover,
                    cacheWidth: 160,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
                  )
                : const ColoredBox(
                    color: Color(0xFF16243D),
                    child: Icon(Icons.verified_user, color: Hw.gold),
                  ),
          ),
        ),
        title: Text('${r['item']}'),
        subtitle: Text([
          if (brand.isNotEmpty) brand,
          '${tr(context, 'expires')}: ${prettyDate(context, r['expiry'] as String)}',
        ].join(' · ')),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: c.withAlpha(36),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.withAlpha(120)),
          ),
          child: Text(status,
              style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 12)),
        ),
        onTap: () => _open(r),
      ),
    );
  }
}

class WarrantyEditScreen extends StatefulWidget {
  final DbRow? row;
  final bool autoScan; // open the scanner at once
  const WarrantyEditScreen({super.key, this.row, this.autoScan = false});

  @override
  State<WarrantyEditScreen> createState() => _WarrantyEditScreenState();
}

class _WarrantyEditScreenState extends State<WarrantyEditScreen> {
  final _item = TextEditingController();
  final _brand = TextEditingController();
  final _store = TextEditingController();
  final _serial = TextEditingController();
  final _note = TextEditingController();
  DateTime _purchase = DateTime.now();
  int _months = 12;
  String? _photo;
  String? _newPhoto;
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    if (r != null) {
      _item.text = '${r['item']}';
      _brand.text = (r['brand'] as String?) ?? '';
      _store.text = (r['store'] as String?) ?? '';
      _serial.text = (r['serial'] as String?) ?? '';
      _note.text = (r['note'] as String?) ?? '';
      _purchase = DateTime.parse(r['purchase'] as String);
      _months = (r['months'] as num).toInt();
      _photo = r['photo'] as String?;
    }
    if (widget.autoScan) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
    }
  }

  /// Fills empty fields from the recognised text.
  void _fill(List<OcrLine> lines) {
    if (lines.isEmpty) return;
    final d = parseWarranty(lines);
    void put(TextEditingController c, String? v) {
      if (v != null && c.text.trim().isEmpty) c.text = v;
    }

    put(_item, d.item ?? d.brand);
    put(_brand, d.brand);
    put(_store, d.store);
    put(_serial, d.serial);
    if (widget.row == null) {
      if (d.date != null) _purchase = d.date!;
      if (d.months != null) _months = d.months!;
    }
    _error = null;
  }

  @override
  void dispose() {
    _item.dispose();
    _brand.dispose();
    _store.dispose();
    _serial.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await scan(context, folder: 'warranties');
    if (r == null || !mounted) return;
    final p = r.photo;
    if (p != null && _newPhoto != null) await deletePhoto(_newPhoto);
    setState(() {
      if (p != null) {
        _newPhoto = p;
        _photo = p;
      }
      _fill(r.first);
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _purchase,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _purchase = d);
  }

  Future<void> _save() async {
    if (_item.text.trim().isEmpty) {
      setState(() => _error = tr(context, 'need_title'));
      return;
    }
    final oldPhoto = widget.row?['photo'] as String?;
    if (oldPhoto != null && oldPhoto != _photo) await deletePhoto(oldPhoto);
    await Db.saveWarranty({
      'id': widget.row?['id'],
      'item': _item.text.trim(),
      'brand': _brand.text.trim(),
      'store': _store.text.trim(),
      'serial': _serial.text.trim(),
      'purchase': isoDate(_purchase),
      'months': _months,
      'expiry': warrantyExpiry(_purchase, _months),
      'note': _note.text.trim(),
      'photo': _photo,
    });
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
    await Db.deleteWarranty((id as num).toInt());
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final expiry = warrantyExpiry(_purchase, _months);
    return PopScope(
      onPopInvokedWithResult: (didPop, result) async {
        if (_newPhoto != null) await deletePhoto(_newPhoto);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.row == null
              ? tr(context, 'add_warranty')
              : tr(context, 'edit')),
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
            if (photo != null && photo.isNotEmpty)
              GestureDetector(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PhotoViewScreen(rel: photo))),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.file(
                    photoFile(photo),
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(height: 60),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _pick,
                    icon: const Icon(Icons.add_a_photo),
                    label: Text(photo == null
                        ? tr(context, 'add_photo')
                        : tr(context, 'take_photo')),
                  ),
                ),
                if (photo != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: tr(context, 'remove_photo'),
                    icon: const Icon(Icons.hide_image),
                    onPressed: () => setState(() => _photo = null),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _item,
              decoration: InputDecoration(
                labelText: tr(context, 'item_name'),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _brand,
              decoration: InputDecoration(labelText: tr(context, 'brand')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _store,
              decoration: InputDecoration(labelText: tr(context, 'store')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _serial,
              decoration: InputDecoration(labelText: tr(context, 'serial')),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(
                  '${tr(context, 'purchase_date')}: ${prettyDate(context, isoDate(_purchase))}'),
              trailing: const Icon(Icons.edit_calendar),
              onTap: _pickDate,
            ),
            Text(tr(context, 'warranty_months'),
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final m in ({3, 6, 12, 24, 36, 60, _months}.toList()..sort()))
                  ChoiceChip(
                    label: Text('$m'),
                    selected: _months == m,
                    onSelected: (_) => setState(() => _months = m),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Card(
              color: const Color(0xFF0E3340),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.verified_user, color: Hw.cyan),
                    const SizedBox(width: 10),
                    Text('${tr(context, 'expires')}: ${prettyDate(context, expiry)}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(labelText: tr(context, 'note')),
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
