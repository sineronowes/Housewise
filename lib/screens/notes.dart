import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:record/record.dart';

import '../db.dart';
import '../files.dart';
import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';

/// Accent colour of each note (tab on the left edge), picked from the app palette.
const List<Color> noteColors = [
  Hw.gold,
  Hw.cyan,
  Hw.amber,
  Hw.green,
  Hw.violet,
  Color(0xFFF472B6), // rose
  Color(0xFF60A5FA), // blue
];

const Color _panelBg = Color(0xFF050912);
const List<Color> _penColors = [
  Color(0xFFFFFFFF),
  Hw.gold,
  Hw.cyan,
  Hw.amber,
  Hw.green,
  Color(0xFFF472B6),
];

enum _Mode { text, list, pen }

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

class _Stroke {
  final Color color;
  final List<Offset> pts = [];
  _Stroke(this.color);
}

class _PenPainter extends CustomPainter {
  final List<_Stroke> strokes;
  final bool fill;
  _PenPainter(this.strokes, {this.fill = false});

  @override
  void paint(Canvas canvas, Size size) {
    if (fill) canvas.drawRect(Offset.zero & size, Paint()..color = _panelBg);
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.pts.length == 1) {
        canvas.drawCircle(s.pts.first, 1.9, paint..style = PaintingStyle.fill);
        continue;
      }
      final path = Path()..moveTo(s.pts.first.dx, s.pts.first.dy);
      for (var i = 1; i < s.pts.length; i++) {
        final a = s.pts[i - 1];
        final b = s.pts[i];
        path.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      }
      path.lineTo(s.pts.last.dx, s.pts.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_PenPainter old) => true;
}

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _scroll = ScrollController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final List<_ItemRow> _items = [_ItemRow('', false)];
  final List<_Stroke> _strokes = [];
  Color _penColor = _penColors.first;
  Size _penSize = const Size(300, 230);
  bool _penDown = false;

  List<DbRow> _notes = [];
  bool _loaded = false;
  bool _savedOpen = true;

  _Mode _mode = _Mode.text;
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
    _load();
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

  Future<void> _load() async {
    final n = await Db.notes();
    if (!mounted) return;
    setState(() {
      _notes = n;
      _loaded = true;
    });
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
    _strokes.clear();
    _mode = _Mode.text;
    _editId = null;
    _color = 0;
    _pinned = false;
    _image = null;
    _drawing = null;
    _audio = null;
    _playing = false;
  }

  void _edit(DbRow n) {
    setState(() {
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
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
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

  Future<String> _renderDrawing() async {
    const scale = 2.0;
    final size = _penSize;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(scale, scale);
    _PenPainter(_strokes, fill: true).paint(canvas, size);
    final img = await recorder
        .endRecording()
        .toImage((size.width * scale).round(), (size.height * scale).round());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory(p.join(docsPath, 'notes'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final name = '${DateTime.now().microsecondsSinceEpoch}.png';
    await File(p.join(dir.path, name)).writeAsBytes(data!.buffer.asUint8List());
    return 'notes/$name';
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
      var drawing = _drawing;
      if (_mode == _Mode.pen && _strokes.isNotEmpty) {
        final fresh = await _renderDrawing();
        if (drawing != null) _dropFile(drawing);
        drawing = fresh;
        _fresh.add(fresh);
      }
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
      setState(_resetEditor);
      toast(context, saved);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteNote(DbRow n) async {
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok) return;
    final id = (n['id'] as num).toInt();
    await Db.deleteNote(id);
    if (!mounted) return;
    if (_editId == id) setState(_resetEditor);
    await _load();
  }

  Future<void> _togglePin(DbRow n) async {
    final d = Map<String, Object?>.from(n);
    d['pinned'] = (n['pinned'] as num).toInt() == 1 ? 0 : 1;
    await Db.saveNote(d);
    await _load();
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        controller: _scroll,
        physics: _penDown ? const NeverScrollableScrollPhysics() : null,
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 28),
        children: [
          Center(
            child: GradientText(
              tr(context, 'notepad'),
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w700,
                fontSize: 30,
                letterSpacing: app.lang == 'en' ? 3 : 0,
              ),
              colors: const [Color(0xFFFFF1C2), Color(0xFFE8B84F), Color(0xFFB27F25)],
            ),
          ),
          const SizedBox(height: 12),
          _editor(context),
          const SizedBox(height: 14),
          _savedBar(context),
          if (_savedOpen) ...[
            const SizedBox(height: 10),
            if (_loaded && _notes.isEmpty)
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(tr(context, 'notes_hint'),
                    style: const TextStyle(color: Hw.text, fontSize: 15, height: 1.4)),
              ),
            for (final n in _notes) _card(context, n),
          ],
        ],
      ),
    );
  }

  Widget _editor(BuildContext context) {
    return GlassCard(
      glow: Hw.cyan,
      radius: 24,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _modeBtn(tr(context, 'text_note'), Icons.notes, _Mode.text),
              const SizedBox(width: 8),
              _modeBtn(tr(context, 'list_mode'), Icons.checklist, _Mode.list),
              const SizedBox(width: 8),
              _modeBtn(tr(context, 'pen'), Icons.edit, _Mode.pen),
            ],
          ),
          const SizedBox(height: 10),
          _field(_title, tr(context, 'title_optional'), minLines: 1, maxLines: 1),
          const SizedBox(height: 10),
          if (_mode == _Mode.text)
            _field(_body, tr(context, 'write_note_here'), minLines: 7, maxLines: 12),
          if (_mode == _Mode.list) _listEditor(context),
          if (_mode == _Mode.pen) _penEditor(context),
          const SizedBox(height: 8),
          _colorRow(),
          ..._attachments(context),
          const SizedBox(height: 10),
          Text(tr(context, 'add_to_note'),
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w700,
                color: Hw.cyan,
                fontSize: 13,
                letterSpacing: app.lang == 'en' ? 1.2 : 0,
              )),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _GelButton(
                  label: tr(context, 'voice'),
                  icon: _recording ? Icons.stop_circle : Icons.mic,
                  colors: _recording
                      ? const [Color(0xFFFF8A8A), Color(0xFFE23B3B)]
                      : const [Color(0xFFFFC46B), Color(0xFFF08A1C)],
                  onTap: _toggleRecord,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GelButton(
                  label: tr(context, 'photo'),
                  icon: Icons.photo_camera,
                  colors: const [Color(0xFFFFEFA8), Color(0xFFF2C94C)],
                  onTap: () => _pick(ImageSource.camera),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GelButton(
                  label: tr(context, 'gallery'),
                  icon: Icons.image,
                  colors: const [Color(0xFF9BEBFF), Color(0xFF1FB8DC)],
                  onTap: () => _pick(ImageSource.gallery),
                ),
              ),
            ],
          ),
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
          const SizedBox(height: 10),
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

  Widget _modeBtn(String label, IconData icon, _Mode m) {
    final on = _mode == m;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _mode = m),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: on
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFC46B), Color(0xFFF08A1C)],
                  )
                : null,
            border: Border.all(
                color: on ? const Color(0xFFFFE2A8) : Hw.cyan.withAlpha(150),
                width: 1.6),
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
              Icon(icon, size: 18, color: on ? const Color(0xFF2A1700) : Hw.cyan),
              const SizedBox(width: 5),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: on ? const Color(0xFF2A1700) : Hw.cyan,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String hint,
      {required int minLines, required int maxLines}) {
    return TextField(
      controller: c,
      minLines: minLines,
      maxLines: maxLines,
      keyboardType: maxLines == 1 ? TextInputType.text : TextInputType.multiline,
      style: const TextStyle(color: Hw.text, fontSize: 17, height: 1.35),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Hw.muted.withAlpha(200), fontSize: 17),
        filled: true,
        fillColor: _panelBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Hw.cyan, width: 1.8),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFFFC46B), width: 2),
        ),
      ),
    );
  }

  Widget _listEditor(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
      decoration: BoxDecoration(
        color: _panelBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Hw.cyan, width: 1.8),
      ),
      child: Column(
        children: [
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
                      color: Hw.text,
                      decoration: _items[i].done ? TextDecoration.lineThrough : null,
                    ),
                    decoration: InputDecoration(
                      hintText: tr(context, 'add_item'),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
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
      ),
    );
  }

  Widget _penEditor(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 230,
          decoration: BoxDecoration(
            color: _panelBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Hw.cyan, width: 1.8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: LayoutBuilder(
              builder: (context, c) {
                _penSize = Size(c.maxWidth, c.maxHeight);
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => setState(() {
                    _penDown = true;
                    _strokes.add(_Stroke(_penColor)..pts.add(e.localPosition));
                  }),
                  onPointerMove: (e) => setState(() {
                    if (_strokes.isNotEmpty) _strokes.last.pts.add(e.localPosition);
                  }),
                  onPointerUp: (_) => setState(() => _penDown = false),
                  onPointerCancel: (_) => setState(() => _penDown = false),
                  child: Stack(
                    children: [
                      if (_strokes.isEmpty)
                        Center(
                          child: Text(tr(context, 'draw_here'),
                              style: TextStyle(color: Hw.muted.withAlpha(170))),
                        ),
                      Positioned.fill(
                        child: CustomPaint(painter: _PenPainter(_strokes)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final c in _penColors)
              GestureDetector(
                onTap: () => setState(() => _penColor = c),
                child: Container(
                  width: 28,
                  height: 28,
                  margin: const EdgeInsetsDirectional.only(end: 8),
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _penColor == c ? Colors.white : Colors.white24,
                      width: _penColor == c ? 3 : 1,
                    ),
                    boxShadow: [BoxShadow(color: c.withAlpha(90), blurRadius: 6)],
                  ),
                ),
              ),
            const Spacer(),
            IconButton(
              tooltip: tr(context, 'undo'),
              onPressed:
                  _strokes.isEmpty ? null : () => setState(() => _strokes.removeLast()),
              icon: const Icon(Icons.undo, color: Hw.cyan),
            ),
          ],
        ),
      ],
    );
  }

  Widget _colorRow() {
    return Row(
      children: [
        for (var i = 0; i < noteColors.length; i++)
          GestureDetector(
            onTap: () => setState(() => _color = i),
            child: Container(
              width: 22,
              height: 22,
              margin: const EdgeInsetsDirectional.only(end: 9),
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
              color: _pinned ? Hw.gold : Hw.muted, size: 22),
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
                  width: 86, height: 86, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                      width: 86,
                      height: 86,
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
        height: 86,
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
                  size: 38, color: const Color(0xFFFFC46B)),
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

  Widget _savedBar(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => _savedOpen = !_savedOpen),
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            colors: [Color(0xFF123049), Color(0xFF3A2A18)],
          ),
          border: Border.all(color: Hw.cyan.withAlpha(120), width: 1.4),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withAlpha(150),
                blurRadius: 12,
                offset: const Offset(0, 6)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Row(
            children: [
              Container(width: 7, color: const Color(0xFFF08A1C)),
              const SizedBox(width: 14),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: tr(context, 'saved_notes'),
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                        color: const Color(0xFFFFC46B),
                        letterSpacing: app.lang == 'en' ? 1 : 0,
                      ),
                    ),
                    TextSpan(
                      text: '  (${_notes.length})',
                      style: const TextStyle(color: Hw.text, fontSize: 15),
                    ),
                  ]),
                ),
              ),
              Container(
                width: 38,
                height: 38,
                margin: const EdgeInsetsDirectional.only(end: 12),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF6CE3FF), Color(0xFF16A9CF)],
                  ),
                  boxShadow: [
                    BoxShadow(
                        color: Hw.cyan.withAlpha(110),
                        blurRadius: 10,
                        offset: const Offset(0, 3)),
                  ],
                ),
                child: Icon(
                    _savedOpen ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                    color: const Color(0xFF06202B),
                    size: 30),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _preview(DbRow n) {
    final body = (n['body'] as String?) ?? '';
    if ((n['is_list'] as num).toInt() == 1) {
      return _decodeItems(body)
          .take(4)
          .map((e) => '${e['d'] == true ? '☑' : '☐'} ${e['t']}')
          .join('\n');
    }
    return body;
  }

  Widget _card(BuildContext context, DbRow n) {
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

    final image = s('image');
    final drawing = s('drawing');
    final hasAudio = s('audio') != null;
    final editing = _editId == (n['id'] as num).toInt();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: glassBox(glow: editing ? Hw.gold : color, radius: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => _edit(n),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 6, color: color),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title.isEmpty
                                    ? (isList
                                        ? tr(context, 'new_list')
                                        : tr(context, 'new_note'))
                                    : title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: hwTitle(size: 16),
                              ),
                            ),
                            if (isList) Icon(Icons.checklist, size: 17, color: color),
                            if (hasAudio)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Icon(Icons.mic, size: 17, color: color),
                              ),
                          ],
                        ),
                        if (updated != null)
                          Text(
                            prettyDate(context, isoDate(updated)),
                            style: TextStyle(
                                color: color,
                                fontSize: 11,
                                letterSpacing: 0.8,
                                fontWeight: FontWeight.w600),
                          ),
                        if (preview.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(preview,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Hw.muted, height: 1.4)),
                        ],
                        if (image != null || drawing != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (final rel in [image, drawing])
                                if (rel != null)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(end: 8),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(photoFile(rel),
                                          width: 58,
                                          height: 58,
                                          fit: BoxFit.cover,
                                          cacheWidth: 160,
                                          errorBuilder: (_, __, ___) =>
                                              const SizedBox(width: 58, height: 58)),
                                    ),
                                  ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined,
                          size: 20, color: pinned ? Hw.gold : Hw.muted),
                      onPressed: () => _togglePin(n),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, size: 21, color: Hw.muted),
                      onPressed: () => _deleteNote(n),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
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
                        blurRadius: 12,
                        offset: const Offset(0, 5)),
                    const BoxShadow(
                        color: Colors.black54, blurRadius: 4, offset: Offset(0, 3)),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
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
