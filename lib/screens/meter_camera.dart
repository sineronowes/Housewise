import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../l10n.dart';

/// The digit strip cut out of the photo. [redStart] is the x position (pixels)
/// where red (decimal) digits begin, or null.
class MeterShot {
  final String path;
  final double? redStart;
  const MeterShot(this.path, this.redStart);
}

/// Live camera with a frame for the meter value. Returns a [MeterShot].
class MeterCameraScreen extends StatefulWidget {
  const MeterCameraScreen({super.key});

  @override
  State<MeterCameraScreen> createState() => _MeterCameraScreenState();
}

/// The frame, as fractions of the screen.
const double _boxW = 0.80, _boxH = 0.11, _boxCy = 0.42;

class _MeterCameraScreenState extends State<MeterCameraScreen> {
  CameraController? _c;
  bool _error = false;
  bool _torch = false;
  bool _busy = false;
  Size _view = Size.zero;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      final cam = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cams.first);
      final c = CameraController(cam, ResolutionPreset.veryHigh, enableAudio: false);
      await c.initialize();
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      try {
        await c.setFlashMode(FlashMode.off);
      } catch (_) {}
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _c = c);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    try {
      await _c?.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      setState(() => _torch = !_torch);
    } catch (_) {}
  }

  Future<void> _shoot() async {
    final c = _c;
    if (c == null || _busy || _view.isEmpty) return;
    setState(() => _busy = true);
    try {
      final shot = await c.takePicture();
      final dir = (await getTemporaryDirectory()).path;
      final out = p.join(dir, 'meter_${DateTime.now().microsecondsSinceEpoch}.jpg');
      final red = await compute(_cut, [shot.path, out, _view.width, _view.height]);
      try {
        await File(shot.path).delete();
      } catch (_) {}
      if (mounted) Navigator.of(context).pop(MeterShot(out, red < 0 ? null : red));
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final size = c?.value.previewSize;
    return Scaffold(
      backgroundColor: Colors.black,
      body: c == null || size == null
          ? Center(
              child: _error
                  ? Text(tr(context, 'photo_failed'), style: const TextStyle(color: Colors.white))
                  : const CircularProgressIndicator(),
            )
          : LayoutBuilder(builder: (context, box) {
              _view = box.biggest;
              final w = box.maxWidth, h = box.maxHeight;
              return Stack(
                fit: StackFit.expand,
                children: [
                  ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      // The sensor is landscape, the screen portrait.
                      child: SizedBox(width: size.height, height: size.width, child: CameraPreview(c)),
                    ),
                  ),
                  CustomPaint(painter: _FramePainter()),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: h * (_boxCy - _boxH / 2) - 32,
                    child: Text(tr(context, 'point_meter'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 16)),
                  ),
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 4,
                    left: 4,
                    child: const BackButton(color: Colors.white),
                  ),
                  Positioned(
                    right: w * 0.07,
                    bottom: h * 0.18,
                    child: IconButton.filled(
                      style: IconButton.styleFrom(
                          backgroundColor: _torch ? Colors.amber : Colors.white30,
                          minimumSize: const Size(56, 56)),
                      onPressed: _toggleTorch,
                      icon: const Icon(Icons.flashlight_on, color: Colors.white),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: h * 0.07,
                    child: Center(
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFF4CAF50),
                          minimumSize: const Size(84, 84),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        ),
                        onPressed: _shoot,
                        icon: _busy
                            ? const CircularProgressIndicator(color: Colors.white)
                            : const Icon(Icons.photo_camera, size: 38, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              );
            }),
    );
  }
}

Rect _frame(Size s) => Rect.fromCenter(
    center: Offset(s.width / 2, s.height * _boxCy),
    width: s.width * _boxW,
    height: s.height * _boxH);

class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = _frame(size);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(r),
      Paint()..color = const Color(0x99000000),
    );
    final g = Paint()
      ..color = const Color(0xFF4CAF50)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    const k = 18.0;
    for (final (corner, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx + k * dx, corner.dy)
          ..lineTo(corner.dx, corner.dy)
          ..lineTo(corner.dx, corner.dy + k * dy),
        g,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Runs off the main thread: cuts the framed area out of the photo, saves it and
/// returns where the red digits start (-1 if there are none).
double _cut(List<Object> a) {
  final src = a[0] as String, out = a[1] as String;
  final vw = a[2] as double, vh = a[3] as double;
  final photo = img.bakeOrientation(img.decodeImage(File(src).readAsBytesSync())!);
  // The preview fills the screen ("cover"), so part of the photo is off screen.
  final scale = math.max(vw / photo.width, vh / photo.height);
  final f = _frame(Size(vw, vh));
  final x = ((f.left - (vw - photo.width * scale) / 2) / scale).round();
  final y = ((f.top - (vh - photo.height * scale) / 2) / scale).round();
  var cut = img.copyCrop(photo,
      x: math.max(0, x),
      y: math.max(0, y),
      width: (f.width / scale).round(),
      height: (f.height / scale).round());
  if (cut.width > 1200) cut = img.copyResize(cut, width: 1200);
  File(out).writeAsBytesSync(img.encodeJpg(cut, quality: 85));

  // First column, right of the middle part, that holds a fair amount of red.
  var run = 0;
  for (var cx = cut.width * 3 ~/ 10; cx < cut.width; cx++) {
    var red = 0;
    for (var cy = 0; cy < cut.height; cy++) {
      final px = cut.getPixel(cx, cy);
      if (px.r > 110 && px.r > px.g * 1.5 && px.r > px.b * 1.4) red++;
    }
    run = red > cut.height * 0.08 ? run + 1 : 0;
    if (run >= 3) return (cx - 2).toDouble();
  }
  return -1;
}
