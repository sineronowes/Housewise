import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../l10n.dart';
import '../state.dart';
import '../theme.dart';

const double _g = 9.80665;

Widget _noSensor(BuildContext context) => Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Text(tr(context, 'no_sensor'),
            textAlign: TextAlign.center, style: const TextStyle(color: Hw.muted)),
      ),
    );

// ===================================================================== level

/// Spirit level: a round bubble for flat surfaces and tubes for upright use.
class LevelScreen extends StatefulWidget {
  const LevelScreen({super.key});

  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

class _LevelScreenState extends State<LevelScreen> {
  StreamSubscription<AccelerometerEvent>? _sub;
  double _x = 0, _y = 0, _z = _g;
  bool _upright = false;
  bool _error = false;
  bool _got = false;

  @override
  void initState() {
    super.initState();
    _sub = accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen(
      (e) {
        if (!mounted) return;
        setState(() {
          _got = true;
          _x += (e.x - _x) * 0.25;
          _y += (e.y - _y) * 0.25;
          _z += (e.z - _z) * 0.25;
        });
      },
      onError: (_) {
        if (mounted) setState(() => _error = true);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  double _deg(double v) => math.asin((v / _g).clamp(-1.0, 1.0)) * 180 / math.pi;

  @override
  Widget build(BuildContext context) {
    // tilt angles for the current pose
    final tx = _deg(_x); // left-right
    final ty = _upright ? _deg(_z) : _deg(_y); // forward-back
    final level = tx.abs() < 1 && ty.abs() < 1;
    final color = level ? Hw.green : Hw.amber;
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_level'), style: hwTitle(size: 19))),
      body: _error
          ? _noSensor(context)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                children: [
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                        visualDensity: VisualDensity(horizontal: -2, vertical: -2)),
                    segments: [
                      ButtonSegment(value: false, label: Text(tr(context, 'lvl_flat'))),
                      ButtonSegment(value: true, label: Text(tr(context, 'lvl_upright'))),
                    ],
                    selected: {_upright},
                    onSelectionChanged: (s) => setState(() => _upright = s.first),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: CustomPaint(
                          painter: _LevelPainter(
                            // bubble moves toward the high side
                            dx: (_x / _g).clamp(-1.0, 1.0),
                            dy: _upright
                                ? (-_z / _g).clamp(-1.0, 1.0)
                                : (-_y / _g).clamp(-1.0, 1.0),
                            color: color,
                            level: level,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    level ? tr(context, 'lvl_level') : '',
                    style: hwTitle(size: 22, color: Hw.green),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    _readout(tr(context, 'lvl_lr'), tx, color),
                    const SizedBox(width: 10),
                    _readout(tr(context, 'lvl_fb'), ty, color),
                  ]),
                  if (!_got)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: LinearProgressIndicator(),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _readout(String label, double deg, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: c.withAlpha(24),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.withAlpha(120)),
          ),
          child: Column(children: [
            Text(label, style: const TextStyle(color: Hw.purple, fontSize: 11.5)),
            Text('${deg.abs().toStringAsFixed(1)}°',
                style: hwTitle(size: 24, color: Colors.white)),
          ]),
        ),
      );
}

class _LevelPainter extends CustomPainter {
  final double dx, dy; // -1..1
  final Color color;
  final bool level;
  _LevelPainter({required this.dx, required this.dy, required this.color, required this.level});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xFF16406B), Color(0xFF0A1830)],
          ).createShader(Rect.fromCircle(center: c, radius: r)));
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Hw.cyan.withAlpha(140));
    final grid = Paint()
      ..color = Colors.white.withAlpha(40)
      ..strokeWidth = 1;
    for (final f in [0.33, 0.66]) {
      canvas.drawCircle(c, r * f, grid..style = PaintingStyle.stroke);
    }
    canvas.drawLine(Offset(c.dx - r, c.dy), Offset(c.dx + r, c.dy), grid);
    canvas.drawLine(Offset(c.dx, c.dy - r), Offset(c.dx, c.dy + r), grid);
    // target ring
    canvas.drawCircle(
        c,
        r * 0.12,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withAlpha(150));
    // bubble
    var o = Offset(dx, dy) * r * 0.9;
    if (o.distance > r * 0.78) o = o / o.distance * r * 0.78;
    final bc = c + o;
    canvas.drawCircle(
        bc,
        r * 0.16,
        Paint()
          ..color = color.withAlpha(90)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    canvas.drawCircle(
        bc,
        r * 0.12,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.4, -0.5),
            colors: [Colors.white, color],
          ).createShader(Rect.fromCircle(center: bc, radius: r * 0.12)));
  }

  @override
  bool shouldRepaint(_LevelPainter old) =>
      old.dx != dx || old.dy != dy || old.color != color;
}

// ===================================================================== ruler

/// On-screen ruler in centimetres and inches. Calibrate once with a bank card.
class RulerScreen extends StatefulWidget {
  const RulerScreen({super.key});

  @override
  State<RulerScreen> createState() => _RulerScreenState();
}

class _RulerScreenState extends State<RulerScreen> {
  // Android logical pixels are 1/160 inch; the slider corrects small differences.
  double _scale = 1;
  bool _calibrate = false;

  @override
  void initState() {
    super.initState();
    _scale = app.prefs.getDouble('ruler_scale') ?? 1;
  }

  @override
  Widget build(BuildContext context) {
    final pxPerMm = 160 / 25.4 * _scale;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 't_ruler'), style: hwTitle(size: 19)),
        actions: [
          TextButton.icon(
            onPressed: () => setState(() => _calibrate = !_calibrate),
            icon: const Icon(Icons.straighten, size: 18),
            label: Text(tr(context, 'calibrate')),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_calibrate)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0B1424),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Hw.gold.withAlpha(120)),
              ),
              child: Column(
                children: [
                  Text(tr(context, 'ruler_card_hint'),
                      style: const TextStyle(color: Hw.text, fontSize: 12.5)),
                  Slider(
                    min: 0.8,
                    max: 1.25,
                    value: _scale,
                    onChanged: (v) => setState(() => _scale = v),
                    onChangeEnd: (v) => app.prefs.setDouble('ruler_scale', v),
                  ),
                ],
              ),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => CustomPaint(
                size: Size(c.maxWidth, c.maxHeight),
                painter: _RulerPainter(pxPerMm, _calibrate),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  final double pxPerMm;
  final bool card;
  _RulerPainter(this.pxPerMm, this.card);

  void _label(Canvas canvas, String t, Offset at, {bool right = false, Color? c}) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(color: c ?? Hw.text, fontSize: 13, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, right ? at - Offset(tp.width, tp.height / 2) : at - Offset(0, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0B1424));
    final cm = Paint()
      ..color = Hw.cyan
      ..strokeWidth = 1.5;
    final inch = Paint()
      ..color = Hw.amber
      ..strokeWidth = 1.5;
    // centimetres on the left edge
    final mmCount = (size.height / pxPerMm).floor();
    for (var mm = 0; mm <= mmCount; mm++) {
      final y = mm * pxPerMm;
      final len = mm % 10 == 0 ? 34.0 : (mm % 5 == 0 ? 24.0 : 14.0);
      canvas.drawLine(Offset(0, y), Offset(len, y), cm);
      if (mm % 10 == 0 && mm > 0) _label(canvas, '${mm ~/ 10}', Offset(40, y), c: Hw.cyan);
    }
    // inches on the right edge, eighths
    final pxPerIn = pxPerMm * 25.4;
    final eighths = (size.height / (pxPerIn / 8)).floor();
    for (var i = 0; i <= eighths; i++) {
      final y = i * pxPerIn / 8;
      final len = i % 8 == 0 ? 34.0 : (i % 4 == 0 ? 26.0 : (i % 2 == 0 ? 18.0 : 11.0));
      canvas.drawLine(Offset(size.width, y), Offset(size.width - len, y), inch);
      if (i % 8 == 0 && i > 0) {
        _label(canvas, '${i ~/ 8}', Offset(size.width - 40, y), right: true, c: Hw.amber);
      }
    }
    _label(canvas, 'cm', const Offset(44, 12), c: Hw.cyan);
    _label(canvas, 'in', Offset(size.width - 44, 12), right: true, c: Hw.amber);
    if (card) {
      // a bank card is 85.6 x 53.98 mm
      final w = 85.6 * pxPerMm;
      final h = 53.98 * pxPerMm;
      final r = RRect.fromRectAndRadius(
          Rect.fromLTWH((size.width - w) / 2, 60, w, h), const Radius.circular(10));
      canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = Hw.gold);
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.pxPerMm != pxPerMm || old.card != card;
}

// =================================================================== compass

/// Compass from the magnetometer, corrected for tilt with the accelerometer.
class CompassScreen extends StatefulWidget {
  const CompassScreen({super.key});

  @override
  State<CompassScreen> createState() => _CompassScreenState();
}

class _CompassScreenState extends State<CompassScreen> {
  StreamSubscription<AccelerometerEvent>? _a;
  StreamSubscription<MagnetometerEvent>? _m;
  double _ax = 0, _ay = 0, _az = _g;
  double _mx = 0, _my = 0, _mz = 0;
  double _sin = 0, _cos = 1; // smoothed heading as a vector
  double _field = 0;
  bool _hasMag = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _a = accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen(
      (e) {
        _ax += (e.x - _ax) * 0.2;
        _ay += (e.y - _ay) * 0.2;
        _az += (e.z - _az) * 0.2;
      },
      onError: (_) {
        if (mounted) setState(() => _error = true);
      },
    );
    _m = magnetometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen(
      (e) {
        _mx += (e.x - _mx) * 0.2;
        _my += (e.y - _my) * 0.2;
        _mz += (e.z - _mz) * 0.2;
        _field = math.sqrt(_mx * _mx + _my * _my + _mz * _mz);
        // A = gravity reading, H = East, M = North (same maths as Android's rotation matrix)
        final an = math.sqrt(_ax * _ax + _ay * _ay + _az * _az);
        if (an < 1) return;
        final a = [_ax / an, _ay / an, _az / an];
        var h = [
          _my * a[2] - _mz * a[1],
          _mz * a[0] - _mx * a[2],
          _mx * a[1] - _my * a[0],
        ];
        final hn = math.sqrt(h[0] * h[0] + h[1] * h[1] + h[2] * h[2]);
        if (hn < 0.1) return;
        h = [h[0] / hn, h[1] / hn, h[2] / hn];
        final north = [
          a[1] * h[2] - a[2] * h[1],
          a[2] * h[0] - a[0] * h[2],
          a[0] * h[1] - a[1] * h[0],
        ];
        final az = math.atan2(h[1], north[1]);
        _sin += (math.sin(az) - _sin) * 0.25;
        _cos += (math.cos(az) - _cos) * 0.25;
        if (mounted) {
          setState(() => _hasMag = true);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _error = true);
      },
    );
  }

  @override
  void dispose() {
    _a?.cancel();
    _m?.cancel();
    super.dispose();
  }

  String _name(double deg) {
    const n = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return n[((deg + 22.5) % 360 ~/ 45)];
  }

  @override
  Widget build(BuildContext context) {
    var deg = math.atan2(_sin, _cos) * 180 / math.pi;
    if (deg < 0) deg += 360;
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_compass'), style: hwTitle(size: 19))),
      body: _error
          ? _noSensor(context)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                children: [
                  Text('${deg.round()}°  ${_name(deg)}',
                      style: hwTitle(size: 34, color: Colors.white)),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: CustomPaint(painter: _CompassPainter(deg)),
                      ),
                    ),
                  ),
                  Text('${tr(context, 'mag_field')}: ${_field.toStringAsFixed(0)} µT',
                      style: const TextStyle(color: Hw.cyan, fontSize: 13)),
                  const SizedBox(height: 6),
                  Text(_hasMag ? tr(context, 'compass_tip') : tr(context, 'compass_wait'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Hw.muted, fontSize: 11.5, height: 1.35)),
                ],
              ),
            ),
    );
  }
}

class _CompassPainter extends CustomPainter {
  final double heading;
  _CompassPainter(this.heading);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 8;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xFF16406B), Color(0xFF080F1F)],
          ).createShader(Rect.fromCircle(center: c, radius: r)));
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = Hw.gold.withAlpha(200));
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-heading * math.pi / 180);
    for (var d = 0; d < 360; d += 5) {
      final a = d * math.pi / 180;
      final major = d % 30 == 0;
      final len = major ? 16.0 : 8.0;
      canvas.drawLine(
          Offset(math.sin(a), -math.cos(a)) * (r - 6),
          Offset(math.sin(a), -math.cos(a)) * (r - 6 - len),
          Paint()
            ..strokeWidth = major ? 2.2 : 1.2
            ..color = Colors.white.withAlpha(major ? 220 : 110));
    }
    const letters = {0: 'N', 90: 'E', 180: 'S', 270: 'W'};
    letters.forEach((d, t) {
      final a = d * math.pi / 180;
      final tp = TextPainter(
        text: TextSpan(
            text: t,
            style: TextStyle(
                color: t == 'N' ? Hw.red : Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800)),
        textDirection: TextDirection.ltr,
      )..layout();
      final o = Offset(math.sin(a), -math.cos(a)) * (r - 48);
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(a);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    });
    // needle: red north, white south
    final north = Path()
      ..moveTo(0, -r * 0.55)
      ..lineTo(-12, 0)
      ..lineTo(12, 0)
      ..close();
    final south = Path()
      ..moveTo(0, r * 0.55)
      ..lineTo(-12, 0)
      ..lineTo(12, 0)
      ..close();
    canvas.drawPath(north, Paint()..color = Hw.red);
    canvas.drawPath(south, Paint()..color = Colors.white70);
    canvas.restore();
    canvas.drawCircle(c, 6, Paint()..color = Hw.gold);
    // fixed pointer at the top
    final tri = Path()
      ..moveTo(c.dx, c.dy - r - 2)
      ..lineTo(c.dx - 9, c.dy - r + 16)
      ..lineTo(c.dx + 9, c.dy - r + 16)
      ..close();
    canvas.drawPath(tri, Paint()..color = Hw.gold);
  }

  @override
  bool shouldRepaint(_CompassPainter old) => old.heading != heading;
}

// ============================================================== sound meter

/// Approximate decibel meter from the microphone. Not a calibrated instrument.
class SoundMeterScreen extends StatefulWidget {
  const SoundMeterScreen({super.key});

  @override
  State<SoundMeterScreen> createState() => _SoundMeterScreenState();
}

class _SoundMeterScreenState extends State<SoundMeterScreen> {
  final AudioRecorder _rec = AudioRecorder();
  StreamSubscription<Amplitude>? _sub;
  String? _tmp;
  bool _running = false;
  bool _denied = false;
  double _db = 0;
  double _min = 200, _max = 0, _sum = 0;
  int _n = 0;
  final List<double> _hist = [];
  double _offset = 90; // dBFS -> approximate dB SPL

  @override
  void initState() {
    super.initState();
    _offset = app.prefs.getDouble('db_offset') ?? 90;
    _start();
  }

  Future<void> _start() async {
    try {
      if (!await _rec.hasPermission()) {
        if (mounted) setState(() => _denied = true);
        return;
      }
      final dir = await getTemporaryDirectory();
      _tmp = p.join(dir.path, 'sound_meter_tmp.m4a');
      await _rec.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 22050),
        path: _tmp!,
      );
      _sub = _rec.onAmplitudeChanged(const Duration(milliseconds: 150)).listen((a) {
        final v = (a.current + _offset).clamp(0.0, 130.0);
        if (!mounted) return;
        setState(() {
          _db = _db * 0.5 + v * 0.5;
          _hist.add(_db);
          if (_hist.length > 120) _hist.removeAt(0);
          if (_db < _min) _min = _db;
          if (_db > _max) _max = _db;
          _sum += _db;
          _n++;
        });
      });
      if (mounted) setState(() => _running = true);
    } catch (_) {
      if (mounted) setState(() => _denied = true);
    }
  }

  Future<void> _stop() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await _rec.stop();
    } catch (_) {}
    final t = _tmp;
    if (t != null) {
      try {
        await File(t).delete();
      } catch (_) {}
    }
    if (mounted) setState(() => _running = false);
  }

  @override
  void dispose() {
    _sub?.cancel();
    () async {
      try {
        await _rec.stop();
      } catch (_) {}
      final t = _tmp;
      if (t != null) {
        try {
          await File(t).delete();
        } catch (_) {}
      }
      await _rec.dispose();
    }();
    super.dispose();
  }

  (String, Color) get _level {
    if (_db < 40) return ('db_quiet', Hw.cyan);
    if (_db < 60) return ('db_normal', Hw.green);
    if (_db < 80) return ('db_loud', Hw.amber);
    if (_db < 100) return ('db_veryloud', const Color(0xFFFF8A4B));
    return ('db_danger', Hw.red);
  }

  @override
  Widget build(BuildContext context) {
    final lv = _level;
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_sound'), style: hwTitle(size: 19))),
      body: _denied
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(tr(context, 'mic_denied'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Hw.muted)),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                GlassCard(
                  glow: lv.$2,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Column(
                    children: [
                      Text(_db.toStringAsFixed(0),
                          style: hwTitle(size: 72, color: lv.$2)),
                      const Text('dB', style: TextStyle(color: Hw.muted, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(tr(context, lv.$1),
                          style: TextStyle(
                              color: lv.$2, fontSize: 17, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 120,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B1424),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Hw.cyan.withAlpha(60)),
                  ),
                  child: CustomPaint(
                    size: const Size(double.infinity, 104),
                    painter: _DbGraphPainter(List.of(_hist), lv.$2),
                  ),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  _stat(tr(context, 'db_min'), _n == 0 ? '-' : _min.toStringAsFixed(0)),
                  _stat(tr(context, 'db_avg'), _n == 0 ? '-' : (_sum / _n).toStringAsFixed(0)),
                  _stat(tr(context, 'db_max'), _n == 0 ? '-' : _max.toStringAsFixed(0)),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _running ? _stop : _start,
                      icon: Icon(_running ? Icons.stop : Icons.mic),
                      label: Text(_running ? tr(context, 'stop') : tr(context, 'start')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () => setState(() {
                      _min = 200;
                      _max = 0;
                      _sum = 0;
                      _n = 0;
                      _hist.clear();
                    }),
                    child: Text(tr(context, 'reset')),
                  ),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Text(tr(context, 'db_adjust'),
                      style: const TextStyle(color: Hw.purple, fontSize: 12)),
                  Expanded(
                    child: Slider(
                      min: 70,
                      max: 120,
                      value: _offset,
                      onChanged: (v) => setState(() => _offset = v),
                      onChangeEnd: (v) => app.prefs.setDouble('db_offset', v),
                    ),
                  ),
                ]),
                Text(tr(context, 'db_note'),
                    style: const TextStyle(color: Hw.muted, fontSize: 11, height: 1.35)),
              ],
            ),
    );
  }

  Widget _stat(String label, String v) => Expanded(
        child: Column(children: [
          Text(label, style: const TextStyle(color: Hw.purple, fontSize: 11.5)),
          Text(v, style: hwTitle(size: 22, color: Colors.white)),
        ]),
      );
}

class _DbGraphPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  _DbGraphPainter(this.values, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white.withAlpha(24)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (values.length < 2) return;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / 119;
      final y = size.height - (values[i] / 130).clamp(0.0, 1.0) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = color.withAlpha(70)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeJoin = StrokeJoin.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_DbGraphPainter old) => true;
}
