import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../files.dart';
import '../l10n.dart';
import '../theme.dart';
import '../util.dart';

const Color padBg = Color(0xFF050912);
const List<Color> padColors = [
  Color(0xFFFFFFFF),
  Hw.gold,
  Hw.cyan,
  Hw.amber,
  Hw.green,
  Color(0xFFF472B6),
  Hw.red,
];

class PenStroke {
  final Color color;
  final double width;
  final List<Offset> pts = [];
  PenStroke(this.color, this.width);
}

class PenPainter extends CustomPainter {
  final List<PenStroke> strokes;
  final bool fill;
  PenPainter(this.strokes, {this.fill = false});

  @override
  void paint(Canvas canvas, Size size) {
    if (fill) canvas.drawRect(Offset.zero & size, Paint()..color = padBg);
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.pts.length == 1) {
        canvas.drawCircle(s.pts.first, s.width / 2, paint..style = PaintingStyle.fill);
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
  bool shouldRepaint(PenPainter old) => true;
}

class PenResult {
  final String path; // relative, "notes/xxx.png"
  final String title;
  const PenResult(this.path, this.title);
}

/// Full-page drawing pad. Returns the saved picture, or null when closed without saving.
class PenPadScreen extends StatefulWidget {
  final String? initialDrawing;
  final String initialTitle;
  const PenPadScreen({super.key, this.initialDrawing, this.initialTitle = ''});

  @override
  State<PenPadScreen> createState() => _PenPadScreenState();
}

class _PenPadScreenState extends State<PenPadScreen> {
  final _title = TextEditingController();
  final List<PenStroke> _strokes = [];
  Color _color = padColors.first;
  double _width = 3.4;
  Size _size = const Size(300, 500);
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _title.text = widget.initialTitle;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_strokes.isEmpty && widget.initialDrawing == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    final nav = Navigator.of(context);
    const scale = 2.0;
    final size = _size;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(scale, scale);
    canvas.drawRect(Offset.zero & size, Paint()..color = padBg);
    final old = widget.initialDrawing;
    if (old != null) {
      try {
        final bytes = await photoFile(old).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        final img = (await codec.getNextFrame()).image;
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Offset.zero & size,
          Paint()..filterQuality = FilterQuality.medium,
        );
      } catch (_) {}
    }
    PenPainter(_strokes).paint(canvas, size);
    final out = await recorder
        .endRecording()
        .toImage((size.width * scale).round(), (size.height * scale).round());
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory(p.join(docsPath, 'notes'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final name = '${DateTime.now().microsecondsSinceEpoch}.png';
    await File(p.join(dir.path, name)).writeAsBytes(data!.buffer.asUint8List());
    nav.pop(PenResult('notes/$name', _title.text.trim()));
  }

  Future<void> _askLeave() async {
    final nav = Navigator.of(context);
    final ok = await confirm(
        context, tr(context, 'discard_title'), tr(context, 'discard_body'));
    if (ok) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _strokes.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _askLeave();
      },
      child: _page(context),
    );
  }

  Widget _page(BuildContext context) {
    return Scaffold(
      backgroundColor: Hw.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _title,
                      style: const TextStyle(color: Hw.text, fontSize: 14.5),
                      decoration: InputDecoration(
                        hintText: tr(context, 'title_optional'),
                        isDense: true,
                        filled: true,
                        fillColor: padBg,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Hw.cyan, width: 1.4),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFFFC46B), width: 1.6),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _saving ? null : _save,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF7DF2AE), Color(0xFF12A857)],
                        ),
                        boxShadow: [
                          BoxShadow(
                              color: const Color(0xFF12A857).withAlpha(110),
                              blurRadius: 10,
                              offset: const Offset(0, 4)),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check, size: 18, color: Color(0xFF0B2A18)),
                          const SizedBox(width: 4),
                          Text(tr(context, 'save'),
                              style: const TextStyle(
                                  fontFamily: 'Poppins',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: Color(0xFF0B2A18))),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: padBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Hw.cyan.withAlpha(180), width: 1.6),
                  boxShadow: [
                    BoxShadow(
                        color: Hw.cyan.withAlpha(40),
                        blurRadius: 14,
                        offset: const Offset(0, 4)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      _size = Size(c.maxWidth, c.maxHeight);
                      return Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) => setState(() =>
                            _strokes.add(PenStroke(_color, _width)..pts.add(e.localPosition))),
                        onPointerMove: (e) => setState(() {
                          if (_strokes.isNotEmpty) _strokes.last.pts.add(e.localPosition);
                        }),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (widget.initialDrawing != null)
                              Image.file(photoFile(widget.initialDrawing!),
                                  fit: BoxFit.fill,
                                  errorBuilder: (_, __, ___) => const SizedBox()),
                            if (_strokes.isEmpty && widget.initialDrawing == null)
                              Center(
                                child: Text(tr(context, 'draw_here'),
                                    style: TextStyle(color: Hw.muted.withAlpha(170))),
                              ),
                            CustomPaint(painter: PenPainter(_strokes)),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
              child: Row(
                children: [
                  for (final c in padColors)
                    GestureDetector(
                      onTap: () => setState(() => _color = c),
                      child: Container(
                        width: 26,
                        height: 26,
                        margin: const EdgeInsetsDirectional.only(end: 8),
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == c ? Colors.white : Colors.white24,
                            width: _color == c ? 3 : 1,
                          ),
                          boxShadow: [BoxShadow(color: c.withAlpha(90), blurRadius: 6)],
                        ),
                      ),
                    ),
                  const Spacer(),
                  for (final w in const [2.0, 3.4, 6.5])
                    GestureDetector(
                      onTap: () => setState(() => _width = w),
                      child: Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: _width == w ? Hw.gold : Colors.transparent, width: 1.6),
                        ),
                        child: Container(
                          width: w + 3,
                          height: w + 3,
                          decoration:
                              BoxDecoration(color: _color, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: tr(context, 'undo'),
                    onPressed:
                        _strokes.isEmpty ? null : () => setState(() => _strokes.removeLast()),
                    icon: const Icon(Icons.undo, color: Hw.cyan),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: tr(context, 'clear'),
                    onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear),
                    icon: const Icon(Icons.delete_sweep, color: Hw.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
