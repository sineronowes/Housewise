import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../files.dart';
import '../l10n.dart';
import '../util.dart';
import 'parse.dart';

const _channel = MethodChannel('housewise/scan');

class ScanResult {
  /// Stored picture ("folder/name.jpg"), or null when no folder was given.
  final String? photo;

  /// Recognised lines, page by page. Empty when reading failed.
  final List<List<OcrLine>> pages;
  const ScanResult(this.photo, this.pages);
  List<OcrLine> get first => pages.isEmpty ? const [] : pages.first;
}

enum _Source { camera, gallery, pdf }

Future<List<List<OcrLine>>> _read(String method, Map<String, Object?> args) async {
  final raw = await _channel.invokeMethod<List<Object?>>(method, args);
  return [
    for (final page in raw ?? const [])
      [
        for (final l in (page as List).cast<Map>())
          OcrLine(l['t'] as String, (l['l'] as num).toDouble(), (l['y'] as num).toDouble(),
              (l['r'] as num).toDouble(), (l['b'] as num).toDouble()),
      ],
  ];
}

/// Google's document camera, falling back to the normal camera on phones without it.
Future<String?> _takePhoto(bool document) async {
  if (document) {
    try {
      return await _channel.invokeMethod<String>('document');
    } on PlatformException catch (_) {}
  }
  final x = await ImagePicker()
      .pickImage(source: ImageSource.camera, maxWidth: 2400, imageQuality: 90);
  return x?.path;
}

/// Asks for camera, gallery or PDF, then reads the text. Null if cancelled.
/// With a [folder], a private copy of the picture is kept there.
/// [camera] replaces the normal camera (used by the meter scanner).
Future<ScanResult?> scan(BuildContext context,
    {String? folder, bool document = true, Future<String?> Function()? camera}) async {
  final source = await showModalBottomSheet<_Source>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: Text(tr(ctx, 'scan_camera')),
            onTap: () => Navigator.pop(ctx, _Source.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: Text(tr(ctx, 'from_gallery')),
            onTap: () => Navigator.pop(ctx, _Source.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf),
            title: Text(tr(ctx, 'from_pdf')),
            onTap: () => Navigator.pop(ctx, _Source.pdf),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  final failPhoto = tr(context, 'photo_failed');
  final failRead = tr(context, 'read_failed');
  final failLocked = tr(context, 'pdf_locked');
  final reading = tr(context, 'reading_file');

  String? path;
  try {
    switch (source) {
      case _Source.camera:
        path = await (camera != null ? camera() : _takePhoto(document));
      case _Source.gallery:
        final x = await ImagePicker()
            .pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 90);
        path = x?.path;
      case _Source.pdf:
        final picked = await FilePicker.pickFile();
        path = picked?.path;
    }
  } catch (_) {
    if (context.mounted) toast(context, failPhoto);
    return null;
  }
  if (path == null || !context.mounted) return null;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(child: Text(reading)),
          ],
        ),
      ),
    ),
  );
  final navigator = Navigator.of(context, rootNavigator: true);

  String? rel;
  var pages = <List<OcrLine>>[];
  String? problem;
  try {
    String? target;
    if (folder != null) {
      final dir = Directory(p.join(docsPath, folder));
      await dir.create(recursive: true);
      final name = '${DateTime.now().microsecondsSinceEpoch}.jpg';
      target = p.join(dir.path, name);
      rel = '$folder/$name';
    }
    if (source == _Source.pdf) {
      pages = await _read('pdf', {'path': path, 'preview': target});
    } else {
      if (target != null) await File(path).copy(target);
      pages = await _read('image', {'path': path});
    }
    if (pages.every((x) => x.isEmpty)) problem = failRead;
  } on PlatformException catch (e) {
    problem = e.code == 'locked' ? failLocked : failRead;
  } catch (_) {
    problem = failRead;
  }
  // The picker's temporary copy is no longer needed.
  try {
    final tmp = (await getTemporaryDirectory()).path;
    if (p.isWithin(tmp, path)) await File(path).delete();
  } catch (_) {}
  navigator.pop();
  if (rel != null && !await photoFile(rel).exists()) rel = null;
  if (problem != null && context.mounted) toast(context, problem);
  return ScanResult(rel, pages);
}
