import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import 'l10n.dart';
import 'state.dart';
import 'util.dart';

/// Hands finished files (backup, PDF, CSV) to the user. When a default folder
/// is set the files are copied there; if that is not possible, or no folder is
/// set, the normal share sheet opens so nothing is ever lost.
Future<void> deliverFiles(BuildContext context, List<String> paths, String subject) async {
  final savedTo = tr(context, 'saved_to');
  final fallback = tr(context, 'folder_fallback');
  final dir = app.saveDir;
  if (dir.isNotEmpty) {
    try {
      final d = Directory(dir);
      if (!await d.exists()) await d.create(recursive: true);
      for (final src in paths) {
        await File(src).copy(p.join(dir, p.basename(src)));
      }
      if (context.mounted) toast(context, '$savedTo $dir');
      return;
    } catch (_) {
      if (context.mounted) toast(context, fallback);
    }
  }
  await SharePlus.instance
      .share(ShareParams(files: [for (final f in paths) XFile(f)], subject: subject));
}

/// Lets the user choose the default folder for backups and exports.
Future<bool> pickSaveFolder() async {
  // ignore: deprecated_member_use
  final dir = await FilePicker.getDirectoryPath();
  if (dir == null || dir.isEmpty) return false;
  await app.setSaveDir(dir);
  return true;
}
