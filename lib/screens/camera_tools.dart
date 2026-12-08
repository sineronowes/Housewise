import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

/// Mirror (front camera) and magnifier (back camera with zoom, light and freeze).
class CameraToolScreen extends StatefulWidget {
  final bool mirror;
  const CameraToolScreen({super.key, required this.mirror});

  @override
  State<CameraToolScreen> createState() => _CameraToolScreenState();
}

class _CameraToolScreenState extends State<CameraToolScreen> with WidgetsBindingObserver {
  CameraController? _c;
  bool _error = false;
  bool _flip = false; // mirror: show flipped like a real mirror
  bool _light = false; // mirror: white frame for extra light
  bool _torch = false;
  bool _frozen = false;
  double _zoom = 1, _minZoom = 1, _maxZoom = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw StateError('no camera');
      final want = widget.mirror ? CameraLensDirection.front : CameraLensDirection.back;
      final cam = cams.firstWhere((c) => c.lensDirection == want, orElse: () => cams.first);
      final c = CameraController(cam, ResolutionPreset.high, enableAudio: false);
      await c.initialize();
      double mn = 1, mx = 1;
      try {
        mn = await c.getMinZoomLevel();
        mx = await c.getMaxZoomLevel();
      } catch (_) {}
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _c = c;
        _minZoom = mn;
        _maxZoom = mx > 8 ? 8 : mx;
        _zoom = mn;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      c.dispose();
      _c = null;
    } else if (state == AppLifecycleState.resumed) {
      _init();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  Future<void> _setZoom(double v) async {
    setState(() => _zoom = v);
    try {
      await _c?.setZoomLevel(v);
    } catch (_) {}
  }

  Future<void> _toggleTorch() async {
    try {
      await _c?.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      if (mounted) setState(() => _torch = !_torch);
    } catch (_) {}
  }

  Future<void> _toggleFreeze() async {
    try {
      if (_frozen) {
        await _c?.resumePreview();
      } else {
        await _c?.pausePreview();
      }
      if (mounted) setState(() => _frozen = !_frozen);
    } catch (_) {}
  }

  Widget _btn(IconData icon, String label, bool on, VoidCallback tap) => GestureDetector(
        onTap: tap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? Hw.gold : Colors.black.withAlpha(140),
                border: Border.all(color: Hw.gold.withAlpha(160)),
              ),
              child: Icon(icon, color: on ? const Color(0xFF1B1405) : Colors.white),
            ),
            const SizedBox(height: 3),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 11)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final title = widget.mirror ? tr(context, 't_mirror') : tr(context, 't_magnifier');
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(title, style: hwTitle(size: 19))),
      body: _error
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(tr(context, 'cam_denied'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Hw.muted)),
              ),
            )
          : c == null || !c.value.isInitialized
              ? const Center(child: CircularProgressIndicator())
              : Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        color: Colors.white,
                        padding: EdgeInsets.all(widget.mirror && _light ? 26 : 0),
                        child: ClipRect(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: c.value.previewSize?.height ?? 1080,
                              height: c.value.previewSize?.width ?? 1920,
                              child: Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.diagonal3Values(_flip ? -1 : 1, 1, 1),
                                child: CameraPreview(c),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 12,
                      child: Column(
                        children: [
                          if (!widget.mirror && _maxZoom > _minZoom)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              child: Row(children: [
                                const Icon(Icons.zoom_out, color: Colors.white),
                                Expanded(
                                  child: Slider(
                                    min: _minZoom,
                                    max: _maxZoom,
                                    value: _zoom.clamp(_minZoom, _maxZoom),
                                    onChanged: _setZoom,
                                  ),
                                ),
                                const Icon(Icons.zoom_in, color: Colors.white),
                              ]),
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: widget.mirror
                                ? [
                                    _btn(Icons.flip, tr(context, 'cam_flip'), _flip,
                                        () => setState(() => _flip = !_flip)),
                                    _btn(Icons.light_mode, tr(context, 'cam_light'), _light,
                                        () => setState(() => _light = !_light)),
                                  ]
                                : [
                                    _btn(Icons.flashlight_on, tr(context, 'cam_torch'),
                                        _torch, _toggleTorch),
                                    _btn(Icons.pause_circle, tr(context, 'cam_freeze'),
                                        _frozen, _toggleFreeze),
                                  ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}
