import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:cross_file/cross_file.dart';
import 'package:share_plus/share_plus.dart';

import '../backup.dart';
import '../l10n.dart';
import '../theme.dart';
import '../util.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() job) async {
    final failed = tr(context, 'backup_failed');
    setState(() => _busy = true);
    try {
      await job();
    } catch (_) {
      if (mounted) toast(context, failed);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _backup() => _run(() async {
        final path = await createBackup();
        await SharePlus.instance.share(
            ShareParams(files: [XFile(path)], subject: 'Housewise backup'));
      });

  Future<void> _csv() => _run(() async {
        final paths = await exportCsvFiles();
        await SharePlus.instance.share(ShareParams(
            files: [for (final p in paths) XFile(p)], subject: 'Housewise export'));
      });

  Future<void> _restore() async {
    final ok = await confirm(
        context, tr(context, 'backup_restore'), tr(context, 'restore_confirm'));
    if (!ok || !mounted) return;
    final done = tr(context, 'restore_done');
    final bad = tr(context, 'restore_bad');
    final failed = tr(context, 'backup_failed');
    final picked = await FilePicker.pickFile();
    final path = picked?.path;
    if (path == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await restoreBackup(path);
      if (mounted) toast(context, done);
    } on BadBackup {
      if (mounted) toast(context, bad);
    } catch (_) {
      if (mounted) toast(context, failed);
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _action(IconData icon, String title, String sub, VoidCallback onTap) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF3A2D12),
          foregroundColor: Hw.gold,
          child: Icon(icon),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(sub),
        onTap: _busy ? null : onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'backup_title'))),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _action(Icons.backup, tr(context, 'backup_create'),
                  tr(context, 'backup_create_sub'), _backup),
              _action(Icons.restore, tr(context, 'backup_restore'),
                  tr(context, 'backup_restore_sub'), _restore),
              _action(Icons.table_chart, tr(context, 'export_csv'),
                  tr(context, 'export_csv_sub'), _csv),
              const SizedBox(height: 12),
              Text(tr(context, 'backup_tip'),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(tr(context, 'working')),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
