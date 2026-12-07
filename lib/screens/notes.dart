import 'dart:convert';

import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../util.dart';

const List<Color> noteColors = [
  Color(0xFFFFF59D), // yellow
  Color(0xFFB2DFDB), // teal
  Color(0xFFFFCCBC), // orange
  Color(0xFFC5CAE9), // indigo
  Color(0xFFF8BBD0), // pink
  Color(0xFFC8E6C9), // green
  Color(0xFFE1BEE7), // purple
];

const Color _ink = Color(0xFF1F2937);

List<Map<String, Object?>> _decodeItems(String? body) {
  final out = <Map<String, Object?>>[];
  if (body == null || body.isEmpty) return out;
  try {
    final list = jsonDecode(body) as List<dynamic>;
    for (final e in list) {
      final m = e as Map<String, dynamic>;
      out.add({'t': (m['t'] ?? '').toString(), 'd': m['d'] == true});
    }
  } catch (_) {
    return [];
  }
  return out;
}

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  List<DbRow> _notes = [];
  String _query = '';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final n = await Db.notes();
    if (!mounted) return;
    setState(() {
      _notes = n;
      _loaded = true;
    });
  }

  Future<void> _open({DbRow? row, bool isList = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => NoteEditScreen(row: row, isList: isList)),
    );
    _load();
  }

  bool _matches(DbRow n) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return ((n['title'] as String?) ?? '').toLowerCase().contains(q) ||
        ((n['body'] as String?) ?? '').toLowerCase().contains(q);
  }

  String _preview(DbRow n) {
    final body = (n['body'] as String?) ?? '';
    if ((n['is_list'] as num).toInt() == 1) {
      final items = _decodeItems(body);
      return items
          .take(5)
          .map((e) => '${e['d'] == true ? '☑' : '☐'} ${e['t']}')
          .join('\n');
    }
    return body;
  }

  @override
  Widget build(BuildContext context) {
    final shown = _notes.where(_matches).toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_notes'))),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'new_list',
            tooltip: tr(context, 'new_list'),
            onPressed: () => _open(isList: true),
            child: const Icon(Icons.checklist),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'new_note',
            onPressed: () => _open(),
            icon: const Icon(Icons.edit),
            label: Text(tr(context, 'new_note')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 160),
        children: [
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: tr(context, 'search'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 12),
          if (_loaded && shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(tr(context, 'empty_notes'))),
            ),
          for (final n in shown) _card(context, n),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, DbRow n) {
    final color = noteColors[((n['color'] as num).toInt()) % noteColors.length];
    final title = (n['title'] as String?) ?? '';
    final preview = _preview(n);
    final pinned = (n['pinned'] as num).toInt() == 1;
    final isList = (n['is_list'] as num).toInt() == 1;
    return Card(
      color: color,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(row: n, isList: isList),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title.isEmpty ? (isList ? tr(context, 'new_list') : tr(context, 'new_note')) : title,
                      style: const TextStyle(
                          color: _ink, fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (isList) const Icon(Icons.checklist, size: 18, color: _ink),
                  if (pinned) const Icon(Icons.push_pin, size: 18, color: _ink),
                ],
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  preview,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _ink),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow {
  final TextEditingController text;
  bool done;
  _ItemRow(String t, this.done) : text = TextEditingController(text: t);
}

class NoteEditScreen extends StatefulWidget {
  final DbRow? row;
  final bool isList;
  const NoteEditScreen({super.key, this.row, this.isList = false});

  @override
  State<NoteEditScreen> createState() => _NoteEditScreenState();
}

class _NoteEditScreenState extends State<NoteEditScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final List<_ItemRow> _items = [];
  late bool _isList;
  int _color = 0;
  bool _pinned = false;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    _isList = widget.isList;
    if (r != null) {
      _isList = (r['is_list'] as num).toInt() == 1;
      _title.text = (r['title'] as String?) ?? '';
      _color = (r['color'] as num).toInt() % noteColors.length;
      _pinned = (r['pinned'] as num).toInt() == 1;
      final body = (r['body'] as String?) ?? '';
      if (_isList) {
        for (final e in _decodeItems(body)) {
          _items.add(_ItemRow(e['t'] as String, e['d'] == true));
        }
      } else {
        _body.text = body;
      }
    }
    if (_isList && _items.isEmpty) _items.add(_ItemRow('', false));
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    for (final i in _items) {
      i.text.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_deleted) return;
    final title = _title.text.trim();
    String body;
    if (_isList) {
      final items = [
        for (final i in _items)
          if (i.text.text.trim().isNotEmpty) {'t': i.text.text.trim(), 'd': i.done},
      ];
      body = items.isEmpty ? '' : jsonEncode(items);
    } else {
      body = _body.text.trim();
    }
    if (title.isEmpty && body.isEmpty) {
      // Nothing written: do not keep an empty note.
      final id = widget.row?['id'];
      if (id != null) await Db.deleteNote((id as num).toInt());
      return;
    }
    await Db.saveNote({
      'id': widget.row?['id'],
      'title': title,
      'body': body,
      'is_list': _isList ? 1 : 0,
      'color': _color,
      'pinned': _pinned ? 1 : 0,
      'updated': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _delete() async {
    final id = widget.row?['id'];
    if (id == null) {
      _deleted = true;
      Navigator.of(context).pop();
      return;
    }
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok) return;
    await Db.deleteNote((id as num).toInt());
    _deleted = true;
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bg = noteColors[_color];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        await _save();
        nav.pop();
      },
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          foregroundColor: _ink,
          title: Text(_isList ? tr(context, 'new_list') : tr(context, 'new_note')),
          actions: [
            IconButton(
              tooltip: tr(context, 'pin'),
              icon: Icon(_pinned ? Icons.push_pin : Icons.push_pin_outlined),
              onPressed: () => setState(() => _pinned = !_pinned),
            ),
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
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < noteColors.length; i++)
                  GestureDetector(
                    onTap: () => setState(() => _color = i),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: noteColors[i],
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _color == i ? _ink : Colors.black26,
                          width: _color == i ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              style: const TextStyle(color: _ink, fontSize: 22, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: tr(context, 'title'),
                border: InputBorder.none,
              ),
            ),
            if (!_isList)
              TextField(
                controller: _body,
                style: const TextStyle(color: _ink, fontSize: 17),
                minLines: 10,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(
                  hintText: tr(context, 'write_here'),
                  border: InputBorder.none,
                ),
              )
            else ...[
              for (var i = 0; i < _items.length; i++)
                Row(
                  children: [
                    Checkbox(
                      value: _items[i].done,
                      onChanged: (v) => setState(() => _items[i].done = v ?? false),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _items[i].text,
                        style: TextStyle(
                          color: _ink,
                          decoration: _items[i].done ? TextDecoration.lineThrough : null,
                        ),
                        decoration: InputDecoration(
                          hintText: tr(context, 'add_item'),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: _items.length <= 1
                          ? null
                          : () => setState(() {
                                _items[i].text.dispose();
                                _items.removeAt(i);
                              }),
                    ),
                  ],
                ),
              TextButton.icon(
                onPressed: () => setState(() => _items.add(_ItemRow('', false))),
                icon: const Icon(Icons.add),
                label: Text(tr(context, 'add_item')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
