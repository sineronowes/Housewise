import 'package:flutter/material.dart';

import '../db.dart';
import '../files.dart';
import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../scan/parse.dart';
import '../scan/scanner.dart';
import '../theme.dart';
import '../state.dart';
import '../util.dart';
import '../widgets.dart';

/// Full-screen, zoomable photo.
class PhotoViewScreen extends StatelessWidget {
  final String rel;
  const PhotoViewScreen({super.key, required this.rel});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black),
      body: Center(
        child: InteractiveViewer(
          maxScale: 6,
          child: Image.file(
            photoFile(rel),
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 64),
          ),
        ),
      ),
    );
  }
}

class ReceiptsScreen extends StatefulWidget {
  const ReceiptsScreen({super.key});

  @override
  State<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends State<ReceiptsScreen> {
  List<DbRow> _rows = [];
  bool _loaded = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Db.receipts();
    if (!mounted) return;
    setState(() {
      _rows = r;
      _loaded = true;
    });
  }

  Future<void> _open([DbRow? row, bool autoScan = false]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
          builder: (_) => ReceiptEditScreen(row: row, autoScan: autoScan)),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final shown = [
      for (final r in _rows)
        if (q.isEmpty ||
            '${r['title']}'.toLowerCase().contains(q) ||
            '${r['store'] ?? ''}'.toLowerCase().contains(q))
          r,
    ];
    double total = 0;
    for (final r in shown) {
      total += (r['amount'] as num?)?.toDouble() ?? 0;
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_receipts'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(null, true),
        icon: const Icon(Icons.document_scanner),
        label: Text(tr(context, 'add_receipt')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: tr(context, 'search'),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 8),
          if (shown.isNotEmpty)
            resultRow(context, '${tr(context, 'receipts_total')} (${shown.length})',
                money(total),
                big: true, color: Hw.gold),
          if (_loaded && shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(tr(context, 'no_receipts'))),
            ),
          for (final r in shown) _tile(context, r),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, DbRow r) {
    final photo = r['photo'] as String?;
    final amount = (r['amount'] as num?)?.toDouble();
    final store = (r['store'] as String?) ?? '';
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
                    child: Icon(Icons.receipt_long, color: Hw.gold),
                  ),
          ),
        ),
        title: Text('${r['title']}'),
        subtitle: Text([
          prettyDate(context, r['date'] as String),
          if (store.isNotEmpty) store,
        ].join(' · ')),
        trailing: amount == null
            ? null
            : Text(money(amount),
                style: const TextStyle(fontWeight: FontWeight.bold)),
        onTap: () => _open(r),
      ),
    );
  }
}

class ReceiptEditScreen extends StatefulWidget {
  final DbRow? row;
  final bool autoScan; // open the scanner at once
  const ReceiptEditScreen({super.key, this.row, this.autoScan = false});

  @override
  State<ReceiptEditScreen> createState() => _ReceiptEditScreenState();
}

class _ReceiptEditScreenState extends State<ReceiptEditScreen> {
  final _title = TextEditingController();
  final _store = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  DateTime? _remind;
  String _cat = 'shopping';
  String? _photo;
  String? _newPhoto; // taken in this session, removed again if not saved
  String? _error;
  bool _amountUnsure = false;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    if (r != null) {
      _title.text = '${r['title']}';
      _store.text = (r['store'] as String?) ?? '';
      final a = (r['amount'] as num?)?.toDouble();
      if (a != null) _amount.text = fieldNum(a);
      _date = DateTime.parse(r['date'] as String);
      _cat = (r['category'] as String?) ?? 'shopping';
      _note.text = (r['note'] as String?) ?? '';
      _photo = r['photo'] as String?;
      final rm = r['remind'] as String?;
      if (rm != null && rm.isNotEmpty) _remind = DateTime.tryParse(rm);
    }
    if (widget.autoScan) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
    }
  }

  /// Fills the form from the recognised text. Typed values are kept.
  void _fill(List<OcrLine> lines) {
    if (lines.isEmpty) return;
    final d = parseReceipt(lines);
    final store = d.store;
    if (store != null) {
      if (_title.text.trim().isEmpty) _title.text = store;
      if (_store.text.trim().isEmpty) _store.text = store;
    }
    if (_amount.text.trim().isEmpty && d.total != null) {
      _amount.text = fieldNum(d.total!);
      _amountUnsure = !d.totalSure;
    }
    if (widget.row == null) {
      if (d.date != null) _date = d.date!;
      if (expenseCats.contains(d.category)) _cat = d.category;
    }
    _error = null;
  }

  @override
  void dispose() {
    _title.dispose();
    _store.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await scan(context, folder: 'receipts');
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
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickRemind() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _remind ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _remind = d);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = tr(context, 'need_title'));
      return;
    }
    final oldPhoto = widget.row?['photo'] as String?;
    if (oldPhoto != null && oldPhoto != _photo) await deletePhoto(oldPhoto);
    await Db.saveReceipt({
      'id': widget.row?['id'],
      'title': _title.text.trim(),
      'store': _store.text.trim(),
      'amount': parseNum(_amount.text),
      'date': isoDate(_date),
      'category': _cat,
      'note': _note.text.trim(),
      'photo': _photo,
      'remind': _remind == null ? null : isoDate(_remind!),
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
    await Db.deleteReceipt((id as num).toInt());
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    return PopScope(
      onPopInvokedWithResult: (didPop, result) async {
        // Leaving without saving: drop a photo taken just now.
        if (_newPhoto != null) await deletePhoto(_newPhoto);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.row == null
              ? tr(context, 'add_receipt')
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
                    height: 220,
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
              controller: _title,
              decoration: InputDecoration(
                labelText: tr(context, 'receipt_title'),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _store,
              decoration: InputDecoration(labelText: tr(context, 'store')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: tr(context, 'amount'),
                prefixText: '${app.currencySymbol} ',
                helperText: _amountUnsure ? tr(context, 'check_amount') : null,
                helperStyle: const TextStyle(color: Hw.amber),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final c in expenseCats)
                  ChoiceChip(
                    avatar: Icon(catIcon(c), size: 16),
                    label: Text(tr(context, c)),
                    selected: _cat == c,
                    onSelected: (_) => setState(() => _cat = c),
                  ),
              ],
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(prettyDate(context, isoDate(_date))),
              trailing: const Icon(Icons.edit_calendar),
              onTap: _pickDate,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.notifications_active),
              title: Text(_remind == null
                  ? tr(context, 'remind_on')
                  : '${tr(context, 'ev_receipt')}: ${prettyDate(context, isoDate(_remind!))}'),
              trailing: _remind == null
                  ? const Icon(Icons.edit_calendar)
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _remind = null),
                    ),
              onTap: _pickRemind,
            ),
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
