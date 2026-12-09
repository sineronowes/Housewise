import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:record/record.dart';

import 'pen_pad.dart';
import '../urdu_keyboard.dart';

import '../db.dart';
import '../files.dart';
import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';

/// Solid colour of each note tile (the user picks one per note).
const List<Color> noteColors = [
  Color(0xFFF9D057), // yellow
  Color(0xFF2979FF), // blue
  Color(0xFFE8400F), // red
  Color(0xFF3342A8), // indigo
  Color(0xFFBDEFA6), // mint
  Color(0xFF8B3FD9), // purple
  Color(0xFF0FA89B), // teal
  Color(0xFFF06292), // pink
];

/// Text colour that reads well on the note colour.
Color noteInk(Color c) =>
    c.computeLuminance() > 0.55 ? const Color(0xFF1A1405) : Colors.white;

const Color _panelBg = Color(0xFF050912);
enum _Mode { text, list }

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

class _ItemRow {
  final TextEditingController text;
  bool done;
  _ItemRow(String t, this.done) : text = TextEditingController(text: t);
}

/// The add / edit note page. Pops with true once the note is saved or deleted.
class NoteEditorScreen extends StatefulWidget {
  final DbRow? note;
  const NoteEditorScreen({super.key, this.note});

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  final _scroll = ScrollController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final List<_ItemRow> _items = [_ItemRow('', false)];

  _Mode _mode = _Mode.text;
  bool _urdu = false; // on-screen Urdu keyboard open
  TextEditingController? _target; // field the Urdu keyboard types into
  int? _editId;
  int _color = 0;
  bool _pinned = false;
  String? _image;
  String? _drawing;
  String? _audio;
  final List<String> _fresh = []; // files added in this edit, not saved yet
  final List<String> _removed = []; // saved files to delete once the note is saved

  final AudioRecorder _rec = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<void>? _playDone;
  bool _recording = false;
  bool _playing = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _playDone = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
    final n = widget.note;
    if (n != null) _fill(n);
  }

  @override
  void dispose() {
    _playDone?.cancel();
    _player.dispose();
    _rec.dispose();
    for (final f in _fresh) {
      deletePhoto(f);
    }
    _scroll.dispose();
    _title.dispose();
    _body.dispose();
    for (final i in _items) {
      i.text.dispose();
    }
    super.dispose();
  }

  TextEditingController? _urduTarget() {
    final t = _target;
    if (t == _title) return _title;
    if (_mode == _Mode.list) {
      if (t != null && _items.any((i) => i.text == t)) return t;
      return _items.isEmpty ? null : _items.last.text;
    }
    return _body;
  }

  // ---------- editor ----------

  void _resetEditor() {
    for (final f in _fresh) {
      deletePhoto(f);
    }
    _fresh.clear();
    _removed.clear();
    _player.stop();
    _title.clear();
    _body.clear();
    for (final i in _items) {
      i.text.dispose();
    }
    _items
      ..clear()
      ..add(_ItemRow('', false));
    _mode = _Mode.text;
    _editId = null;
    _color = 0;
    _pinned = false;
    _image = null;
    _drawing = null;
    _audio = null;
    _playing = false;
  }

  void _fill(DbRow n) {
    {
      _resetEditor();
      _editId = (n['id'] as num).toInt();
      _title.text = (n['title'] as String?) ?? '';
      _color = (n['color'] as num).toInt() % noteColors.length;
      _pinned = (n['pinned'] as num).toInt() == 1;
      final body = (n['body'] as String?) ?? '';
      if ((n['is_list'] as num).toInt() == 1) {
        _mode = _Mode.list;
        _items.clear();
        for (final e in _decodeItems(body)) {
          _items.add(_ItemRow(e['t'] as String, e['d'] == true));
        }
        if (_items.isEmpty) _items.add(_ItemRow('', false));
      } else {
        _body.text = body;
      }
      String? s(String k) {
        final v = n[k] as String?;
        return (v == null || v.isEmpty) ? null : v;
      }

      _image = s('image');
      _drawing = s('drawing');
      _audio = s('audio');
    }
  }

  void _dropFile(String rel) {
    if (_fresh.remove(rel)) {
      deletePhoto(rel);
    } else {
      _removed.add(rel);
    }
  }

  Future<void> _pick(ImageSource src) async {
    final path = await pickAndStoreImage(src, 'notes');
    if (path == null || !mounted) return;
    setState(() {
      if (_image != null) _dropFile(_image!);
      _image = path;
      _fresh.add(path);
    });
  }

  Future<void> _toggleRecord() async {
    final denied = tr(context, 'mic_denied');
    final failed = tr(context, 'backup_failed');
    if (_recording) {
      try {
        final path = await _rec.stop();
        if (!mounted) return;
        setState(() {
          _recording = false;
          if (path != null) {
            if (_audio != null) _dropFile(_audio!);
            _audio = 'notes/${p.basename(path)}';
            _fresh.add(_audio!);
          }
        });
      } catch (_) {
        if (mounted) {
          setState(() => _recording = false);
          toast(context, failed);
        }
      }
      return;
    }
    try {
      if (!await _rec.hasPermission()) {
        if (mounted) toast(context, denied);
        return;
      }
      await _player.stop();
      final dir = Directory(p.join(docsPath, 'notes'));
      if (!await dir.exists()) await dir.create(recursive: true);
      final name = '${DateTime.now().microsecondsSinceEpoch}.m4a';
      await _rec.start(
        const RecordConfig(
            encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 22050),
        path: p.join(dir.path, name),
      );
      if (mounted) setState(() {
        _recording = true;
        _playing = false;
      });
    } catch (_) {
      if (mounted) toast(context, failed);
    }
  }

  Future<void> _togglePlay() async {
    final a = _audio;
    if (a == null) return;
    if (_playing) {
      await _player.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    await _player.play(DeviceFileSource(p.join(docsPath, a)));
    if (mounted) setState(() => _playing = true);
  }

  Future<void> _openPad() async {
    final r = await Navigator.of(context).push<PenResult>(
      MaterialPageRoute<PenResult>(
        fullscreenDialog: true,
        builder: (_) =>
            PenPadScreen(initialDrawing: _drawing, initialTitle: _title.text),
      ),
    );
    if (r == null || !mounted) return;
    setState(() {
      if (_drawing != null) _dropFile(_drawing!);
      _drawing = r.path;
      _fresh.add(r.path);
      if (r.title.isNotEmpty) _title.text = r.title;
    });
    await _save();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_recording) await _toggleRecord();
    if (!mounted) return;
    final saved = tr(context, 'note_saved');
    setState(() => _busy = true);
    try {
      final title = _title.text.trim();
      var isList = _mode == _Mode.list;
      String body;
      if (isList) {
        final items = [
          for (final i in _items)
            if (i.text.text.trim().isNotEmpty) {'t': i.text.text.trim(), 'd': i.done},
        ];
        body = items.isEmpty ? '' : jsonEncode(items);
      } else {
        body = _body.text.trim();
      }
      final drawing = _drawing;
      if (title.isEmpty &&
          body.isEmpty &&
          _image == null &&
          drawing == null &&
          _audio == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (isList && body.isEmpty) isList = false;
      await Db.saveNote({
        'id': _editId,
        'title': title,
        'body': body,
        'is_list': isList ? 1 : 0,
        'color': _color,
        'pinned': _pinned ? 1 : 0,
        'updated': DateTime.now().toIso8601String(),
        'image': _image,
        'drawing': drawing,
        'audio': _audio,
      });
      _fresh.clear();
      for (final r in _removed) {
        await deletePhoto(r);
      }
      _removed.clear();
      if (!mounted) return;
      toast(context, saved);
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteThis() async {
    final id = _editId;
    if (id == null) return;
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok) return;
    await Db.deleteNote(id);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editId == null ? tr(context, 'new_note') : tr(context, 'edit'),
          style: hwTitle(size: 17),
        ),
        actions: [
          if (_editId != null)
            IconButton(
              tooltip: tr(context, 'delete'),
              icon: const Icon(Icons.delete_outline, color: Hw.iconWhite),
              onPressed: _deleteThis,
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: _editor(context),
      ),
    );
  }

  Widget _editor(BuildContext context) {
    return GlassCard(
      glow: Hw.cyan,
      radius: 16,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _modeBtn(tr(context, 'text_note'), Icons.notes, _mode == _Mode.text,
                  () => setState(() {
                        _mode = _Mode.text;
                        _target = _body;
                      })),
              const SizedBox(width: 6),
              _modeBtn(tr(context, 'list_mode'), Icons.checklist, _mode == _Mode.list,
                  () => setState(() => _mode = _Mode.list)),
              const SizedBox(width: 6),
              _modeBtn(tr(context, 'pen'), Icons.edit, false, _openPad),
              const SizedBox(width: 6),
              _attachBtn(context),
            ],
          ),
          const SizedBox(height: 6),
          _field(_title, tr(context, 'title_optional'), minLines: 1, maxLines: 1),
          const SizedBox(height: 6),
          Expanded(
            child: _mode == _Mode.text
                ? _field(_body, tr(context, 'write_note_here'),
                    minLines: 1, maxLines: 1, expand: true)
                : SingleChildScrollView(child: _listEditor(context)),
          ),
          const SizedBox(height: 6),
          if (app.lang == 'ur')
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _urdu = !_urdu;
                        if (_urdu) FocusManager.instance.primaryFocus?.unfocus();
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: _urdu ? Hw.cyan.withAlpha(50) : null,
                          border: Border.all(color: Hw.cyan.withAlpha(150)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.keyboard, size: 16, color: Hw.cyan),
                          const SizedBox(width: 6),
                          Text(tr(context, 'urdu_keyboard'),
                              style: const TextStyle(color: Hw.cyan, fontSize: 12.5)),
                        ]),
                      ),
                    ),
                  ),
                  if (_urdu) ...[
                    const SizedBox(height: 6),
                    UrduKeyboard(target: _urduTarget),
                  ],
                ],
              ),
            ),
          _colorRow(),
          ..._attachments(context),
          if (_recording)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const Icon(Icons.fiber_manual_record, color: Hw.red, size: 14),
                  const SizedBox(width: 6),
                  Text(tr(context, 'recording'),
                      style: const TextStyle(color: Hw.red, fontSize: 13)),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                flex: 11,
                child: _GelButton(
                  label: tr(context, 'save_note'),
                  icon: Icons.check,
                  colors: const [Color(0xFF7DF2AE), Color(0xFF12A857)],
                  onTap: _busy ? null : _save,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 10,
                child: _GelButton(
                  label: tr(context, 'clear'),
                  icon: Icons.close,
                  outlined: true,
                  colors: const [Hw.cyan, Hw.cyan],
                  onTap: () => setState(_resetEditor),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _attachBtn(BuildContext context) {
    return Expanded(
      child: PopupMenuButton<String>(
        tooltip: tr(context, 'attach'),
        padding: EdgeInsets.zero,
        position: PopupMenuPosition.under,
        onSelected: (v) {
          if (v == 'voice') {
            _toggleRecord();
          } else if (v == 'photo') {
            _pick(ImageSource.camera);
          } else {
            _pick(ImageSource.gallery);
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem<String>(
            value: 'voice',
            child: Row(children: [
              Icon(_recording ? Icons.stop_circle : Icons.mic,
                  color: _recording ? Hw.red : const Color(0xFFF08A1C), size: 20),
              const SizedBox(width: 10),
              Text(_recording ? tr(context, 'stop') : tr(context, 'voice')),
            ]),
          ),
          PopupMenuItem<String>(
            value: 'photo',
            child: Row(children: [
              const Icon(Icons.photo_camera, color: Hw.gold, size: 20),
              const SizedBox(width: 10),
              Text(tr(context, 'photo')),
            ]),
          ),
          PopupMenuItem<String>(
            value: 'gallery',
            child: Row(children: [
              const Icon(Icons.image, color: Hw.cyan, size: 20),
              const SizedBox(width: 10),
              Text(tr(context, 'gallery')),
            ]),
          ),
        ],
        child: _face(tr(context, 'attach'), Icons.attach_file, _recording),
      ),
    );
  }

  Widget _modeBtn(String label, IconData icon, bool on, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: _face(label, icon, on),
      ),
    );
  }

  Widget _face(String label, IconData icon, bool on) {
    return Builder(builder: (_) {
      return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: on
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFC46B), Color(0xFFF08A1C)],
                  )
                : null,
            border: Border.all(
                color: on ? const Color(0xFFFFE2A8) : Hw.cyan.withAlpha(150),
                width: 1.2),
            boxShadow: on
                ? [
                    BoxShadow(
                        color: const Color(0xFFF08A1C).withAlpha(100),
                        blurRadius: 12,
                        offset: const Offset(0, 4)),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: on ? const Color(0xFF2A1700) : Hw.cyan),
              const SizedBox(width: 4),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                      color: on ? const Color(0xFF2A1700) : Hw.cyan,
                    )),
              ),
            ],
          ),
        );
    });
  }

  Widget _field(TextEditingController c, String hint,
      {required int minLines, required int maxLines, bool expand = false}) {
    return TextField(
      controller: c,
      minLines: expand ? null : minLines,
      maxLines: expand ? null : maxLines,
      expands: expand,
      textAlignVertical: expand ? TextAlignVertical.top : null,
      onTap: () => _target = c,
      keyboardType: _urdu
          ? TextInputType.none
          : (maxLines == 1 && !expand ? TextInputType.text : TextInputType.multiline),
      style: const TextStyle(color: Hw.text, fontSize: 14, height: 1.3),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        hintStyle: TextStyle(color: Hw.muted.withAlpha(200), fontSize: 13),
        filled: true,
        fillColor: _panelBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Hw.cyan, width: 1.1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFFFC46B), width: 1.4),
        ),
      ),
    );
  }

  Widget _listEditor(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      decoration: BoxDecoration(
        color: _panelBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Hw.cyan, width: 1.1),
      ),
      child: Column(
        children: [
          for (var i = 0; i < _items.length; i++)
            Row(
              children: [
                Checkbox(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  value: _items[i].done,
                  onChanged: (v) => setState(() => _items[i].done = v ?? false),
                ),
                Expanded(
                  child: TextField(
                    controller: _items[i].text,
                    onTap: () => _target = _items[i].text,
                    keyboardType: _urdu ? TextInputType.none : TextInputType.text,
                    style: TextStyle(
                      color: Hw.text,
                      fontSize: 13,
                      decoration: _items[i].done ? TextDecoration.lineThrough : null,
                    ),
                    decoration: InputDecoration(
                      hintText: tr(context, 'add_item'),
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 16),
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
            style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 12.5)),
            onPressed: () => setState(() => _items.add(_ItemRow('', false))),
            icon: const Icon(Icons.add),
            label: Text(tr(context, 'add_item')),
          ),
        ],
      ),
    );
  }

  Widget _colorRow() {
    return Row(
      children: [
        for (var i = 0; i < noteColors.length; i++)
          GestureDetector(
            onTap: () => setState(() => _color = i),
            child: Container(
              width: 20,
              height: 20,
              margin: const EdgeInsetsDirectional.only(end: 8),
              decoration: BoxDecoration(
                color: noteColors[i],
                shape: BoxShape.circle,
                border: Border.all(
                  color: _color == i ? Colors.white : Colors.white24,
                  width: _color == i ? 2.6 : 1,
                ),
              ),
            ),
          ),
        const Spacer(),
        GestureDetector(
          onTap: () => setState(() => _pinned = !_pinned),
          child: Icon(_pinned ? Icons.push_pin : Icons.push_pin_outlined,
              color: _pinned ? Hw.gold : Hw.muted, size: 19),
        ),
      ],
    );
  }

  List<Widget> _attachments(BuildContext context) {
    Widget thumb(String rel, VoidCallback onRemove) => Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(photoFile(rel),
                  width: 52, height: 52, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                      width: 52,
                      height: 52,
                      color: _panelBg,
                      child: const Icon(Icons.broken_image, color: Hw.muted))),
            ),
            Positioned(
              top: -8,
              right: -8,
              child: GestureDetector(
                onTap: onRemove,
                child: const CircleAvatar(
                  radius: 12,
                  backgroundColor: Hw.red,
                  child: Icon(Icons.close, size: 15, color: Colors.white),
                ),
              ),
            ),
          ],
        );
    final shown = <Widget>[];
    if (_image != null) {
      shown.add(thumb(_image!, () => setState(() {
            _dropFile(_image!);
            _image = null;
          })));
    }
    if (_drawing != null) {
      shown.add(thumb(_drawing!, () => setState(() {
            _dropFile(_drawing!);
            _drawing = null;
          })));
    }
    if (_audio != null) {
      shown.add(Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: _panelBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFFC46B).withAlpha(160)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: _togglePlay,
              icon: Icon(_playing ? Icons.stop_circle : Icons.play_circle,
                  size: 32, color: const Color(0xFFFFC46B)),
            ),
            Text(tr(context, 'voice'), style: const TextStyle(color: Hw.text)),
            IconButton(
              tooltip: tr(context, 'remove'),
              onPressed: () => setState(() {
                _player.stop();
                _playing = false;
                _dropFile(_audio!);
                _audio = null;
              }),
              icon: const Icon(Icons.close, color: Hw.red, size: 20),
            ),
          ],
        ),
      ));
    }
    if (shown.isEmpty) return const [];
    return [
      const SizedBox(height: 12),
      Wrap(spacing: 14, runSpacing: 10, children: shown),
    ];
  }
}

/// Raised, glossy button like the ones in AeroLog.
class _GelButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback? onTap;
  final bool outlined;
  const _GelButton({
    required this.label,
    required this.icon,
    required this.colors,
    required this.onTap,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = outlined ? colors.first : const Color(0xFF1B1405);
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            gradient: outlined
                ? null
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: colors,
                  ),
            color: outlined ? _panelBg.withAlpha(120) : null,
            border: Border.all(
              color: outlined ? colors.first : Colors.white.withAlpha(150),
              width: outlined ? 1.8 : 1.2,
            ),
            boxShadow: outlined
                ? null
                : [
                    BoxShadow(
                        color: colors.last.withAlpha(110),
                        blurRadius: 8,
                        offset: const Offset(0, 3)),
                    const BoxShadow(
                        color: Colors.black54, blurRadius: 4, offset: Offset(0, 3)),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: fg,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Notepad home: search on top, square note tiles in a grid, + to add.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _search = TextEditingController();
  List<DbRow> _notes = [];
  bool _loaded = false;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final n = await Db.notes();
    if (!mounted) return;
    setState(() {
      _notes = n;
      _loaded = true;
    });
  }

  /// + opens a blank editor; a tile opens the finished note to read.
  Future<void> _open([DbRow? n]) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => n == null
            ? const NoteEditorScreen()
            : NoteViewScreen(id: (n['id'] as num).toInt()),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _menu(DbRow n) async {
    final pinned = (n['pinned'] as num).toInt() == 1;
    final act = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(pinned ? Icons.push_pin_outlined : Icons.push_pin,
                  color: Hw.gold),
              title: Text(pinned ? tr(ctx, 'unpin') : tr(ctx, 'pin')),
              onTap: () => Navigator.pop(ctx, 'pin'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Hw.red),
              title: Text(tr(ctx, 'delete')),
              onTap: () => Navigator.pop(ctx, 'del'),
            ),
          ],
        ),
      ),
    );
    if (act == null || !mounted) return;
    if (act == 'pin') {
      final d = Map<String, Object?>.from(n);
      d['pinned'] = pinned ? 0 : 1;
      await Db.saveNote(d);
    } else {
      final ok = await confirm(
          context, tr(context, 'delete'), tr(context, 'delete_confirm'));
      if (!ok) return;
      await Db.deleteNote((n['id'] as num).toInt());
    }
    if (mounted) _load();
  }

  Future<void> _togglePin(DbRow n) async {
    final pinned = (n['pinned'] as num).toInt() == 1;
    final d = Map<String, Object?>.from(n);
    d['pinned'] = pinned ? 0 : 1;
    await Db.saveNote(d);
    if (mounted) _load();
  }

  String _preview(DbRow n) {
    final body = (n['body'] as String?) ?? '';
    if ((n['is_list'] as num).toInt() == 1) {
      return _decodeItems(body)
          .take(5)
          .map((e) => '${e['d'] == true ? '\u2611' : '\u2610'} ${e['t']}')
          .join('\n');
    }
    return body;
  }

  bool _matches(DbRow n) {
    if (_q.isEmpty) return true;
    final q = _q.toLowerCase();
    return '${n['title'] ?? ''}'.toLowerCase().contains(q) ||
        '${n['body'] ?? ''}'.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _notes.where(_matches).toList();
    return Scaffold(
      appBar: AppBar(),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Hw.gold,
        foregroundColor: const Color(0xFF2A1700),
        onPressed: () => _open(),
        child: const Icon(Icons.add, size: 30),
      ),
      body: Column(
        children: [
          Center(
            child: GradientText(
              tr(context, 'notepad'),
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w700,
                fontSize: 22,
                letterSpacing: app.lang == 'en' ? 2.5 : 0,
              ),
              colors: const [Color(0xFFFFF1C2), Color(0xFFE8B84F), Color(0xFFB27F25)],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _q = v.trim()),
              style: const TextStyle(color: Hw.text, fontSize: 14),
              decoration: InputDecoration(
                hintText: tr(context, 'search_notes'),
                hintStyle: TextStyle(color: Hw.muted.withAlpha(200), fontSize: 14),
                prefixIcon: const Icon(Icons.search, color: Hw.iconWhite, size: 20),
                suffixIcon: _q.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() {
                          _search.clear();
                          _q = '';
                        }),
                      ),
                isDense: true,
                filled: true,
                fillColor: _panelBg,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: Hw.cyan.withAlpha(150), width: 1.1),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: const BorderSide(color: Color(0xFFFFC46B), width: 1.4),
                ),
              ),
            ),
          ),
          Expanded(
            child: _loaded && shown.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _notes.isEmpty ? tr(context, 'notes_hint') : tr(context, 'no_matches'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Hw.muted, fontSize: 13, height: 1.4),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1,
                    ),
                    itemCount: shown.length,
                    itemBuilder: (_, i) => _tile(shown[i]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tile(DbRow n) {
    final color = noteColors[((n['color'] as num).toInt()) % noteColors.length];
    final title = (n['title'] as String?) ?? '';
    final preview = _preview(n);
    final pinned = (n['pinned'] as num).toInt() == 1;
    final isList = (n['is_list'] as num).toInt() == 1;
    final updated = DateTime.tryParse((n['updated'] as String?) ?? '');
    String? s(String k) {
      final v = n[k] as String?;
      return (v == null || v.isEmpty) ? null : v;
    }

    final thumb = s('drawing') ?? s('image');
    final hasAudio = s('audio') != null;
    final ink = noteInk(color);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(n),
        onLongPress: () => _menu(n),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: color,
            boxShadow: [
              BoxShadow(
                  color: color.withAlpha(70), blurRadius: 10, offset: const Offset(0, 4)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        title.isEmpty
                            ? (isList ? tr(context, 'new_list') : tr(context, 'new_note'))
                            : title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.2),
                      ),
                    ),
                  ),
                  InkResponse(
                    radius: 18,
                    onTap: () => _togglePin(n),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined,
                          size: 18, color: pinned ? ink : ink.withAlpha(150)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: thumb != null && preview.isEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.file(photoFile(thumb),
                            width: double.infinity,
                            fit: BoxFit.cover,
                            cacheWidth: 300,
                            errorBuilder: (_, __, ___) => const SizedBox()),
                      )
                    : Text(preview,
                        overflow: TextOverflow.fade,
                        style: TextStyle(
                            color: ink.withAlpha(215), fontSize: 12.5, height: 1.35)),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      updated == null ? '' : prettyDate(context, isoDate(updated)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: ink.withAlpha(190),
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (isList) Icon(Icons.checklist, size: 14, color: ink),
                  if (hasAudio) Icon(Icons.mic, size: 14, color: ink),
                  if (thumb != null && preview.isNotEmpty)
                    Icon(Icons.image, size: 14, color: ink),
                  const SizedBox(width: 4),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Reads a saved note in full: text first, then the picture and the voice
/// recording below it. Editing is a separate step (the pencil).
class NoteViewScreen extends StatefulWidget {
  final int id;
  const NoteViewScreen({super.key, required this.id});

  @override
  State<NoteViewScreen> createState() => _NoteViewScreenState();
}

class _NoteViewScreenState extends State<NoteViewScreen> {
  DbRow? _n;
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<void>? _done;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _done = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
    _load();
  }

  @override
  void dispose() {
    _done?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final all = await Db.notes();
    if (!mounted) return;
    final f = all.where((x) => (x['id'] as num).toInt() == widget.id).toList();
    if (f.isEmpty) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _n = f.first);
  }

  String? _s(String k) {
    final v = _n?[k] as String?;
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<void> _edit() async {
    await _player.stop();
    if (!mounted) return;
    setState(() => _playing = false);
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => NoteEditorScreen(note: _n)),
    );
    if (mounted) _load();
  }

  /// Tick or untick a list item right in the reading view.
  Future<void> _tick(int i) async {
    final n = _n;
    if (n == null) return;
    final items = _decodeItems((n['body'] as String?) ?? '');
    if (i < 0 || i >= items.length) return;
    items[i]['d'] = items[i]['d'] != true;
    final d = Map<String, Object?>.from(n);
    d['body'] = jsonEncode(items);
    await Db.saveNote(d);
    if (mounted) setState(() => _n = d);
  }

  Future<void> _delete() async {
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok) return;
    await Db.deleteNote(widget.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _togglePlay() async {
    final a = _s('audio');
    if (a == null) return;
    if (_playing) {
      await _player.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    await _player.play(DeviceFileSource(p.join(docsPath, a)));
    if (mounted) setState(() => _playing = true);
  }

  void _zoom(String rel) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                child: Image.file(photoFile(rel), fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 32,
              right: 12,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pic(String rel) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: GestureDetector(
          onTap: () => _zoom(rel),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(photoFile(rel),
                width: double.infinity,
                fit: BoxFit.fitWidth,
                errorBuilder: (_, __, ___) => const SizedBox()),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final n = _n;
    if (n == null) return Scaffold(appBar: AppBar());
    final color = noteColors[((n['color'] as num).toInt()) % noteColors.length];
    final title = (n['title'] as String?) ?? '';
    final body = (n['body'] as String?) ?? '';
    final isList = (n['is_list'] as num).toInt() == 1;
    final updated = DateTime.tryParse((n['updated'] as String?) ?? '');
    final image = _s('image');
    final drawing = _s('drawing');
    final audio = _s('audio');
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: tr(context, 'edit'),
            icon: const Icon(Icons.edit_rounded, color: Hw.gold),
            onPressed: _edit,
          ),
          IconButton(
            tooltip: tr(context, 'delete'),
            icon: const Icon(Icons.delete_outline, color: Hw.iconWhite),
            onPressed: _delete,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Row(
            children: [
              Container(
                  width: 5,
                  height: 26,
                  decoration: BoxDecoration(
                      color: color, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title.isEmpty
                      ? (isList ? tr(context, 'new_list') : tr(context, 'new_note'))
                      : title,
                  style: hwTitle(size: 21),
                ),
              ),
            ],
          ),
          if (updated != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 15),
              child: Text(prettyDate(context, isoDate(updated)),
                  style: const TextStyle(
                      color: Hw.purple, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 14),
          if (isList)
            for (final entry in _decodeItems(body).asMap().entries)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _tick(entry.key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        child: Icon(
                            entry.value['d'] == true
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            key: ValueKey<bool>(entry.value['d'] == true),
                            size: 24,
                            color: entry.value['d'] == true ? Hw.green : Hw.cyan),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('${entry.value['t']}',
                            style: TextStyle(
                              color: entry.value['d'] == true ? Hw.muted : Hw.text,
                              fontSize: 16,
                              height: 1.3,
                              decoration: entry.value['d'] == true
                                  ? TextDecoration.lineThrough
                                  : null,
                            )),
                      ),
                    ],
                  ),
                ),
              )
          else if (body.isNotEmpty)
            SelectableText(body,
                style: const TextStyle(color: Hw.text, fontSize: 15.5, height: 1.5)),
          if (image != null) _pic(image),
          if (drawing != null) _pic(drawing),
          if (audio != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: _panelBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFFC46B).withAlpha(160)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _togglePlay,
                      icon: Icon(_playing ? Icons.stop_circle : Icons.play_circle,
                          size: 36, color: const Color(0xFFFFC46B)),
                    ),
                    Text(tr(context, 'voice'),
                        style: const TextStyle(color: Hw.text, fontSize: 14)),
                  ],
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.small(
        backgroundColor: Hw.gold,
        foregroundColor: const Color(0xFF2A1700),
        onPressed: _edit,
        child: const Icon(Icons.edit),
      ),
    );
  }
}
