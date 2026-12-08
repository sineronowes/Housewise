import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../notify.dart';
import '../state.dart';
import '../util.dart';
import '../currencies.dart';
import 'backup_screen.dart';
import 'currency_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _wipe(BuildContext context) async {
    final title = tr(context, 'delete_all');
    final body = tr(context, 'delete_all_confirm');
    final done = tr(context, 'all_deleted');
    final ok = await confirm(context, title, body);
    if (!ok) return;
    await Db.deleteAll();
    if (!context.mounted) return;
    toast(context, done);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => _page(context),
    );
  }

  Widget _page(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(tr(context, 'language'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment<String>(value: 'en', label: Text('English')),
              ButtonSegment<String>(value: 'ur', label: Text('اردو')),
            ],
            selected: {app.lang},
            onSelectionChanged: (s) => app.setLang(s.first),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.payments),
              title: Text(tr(context, 'currency')),
              subtitle: Text(
                  '${app.currency} · ${currencyByCode(app.currency).name}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const CurrencyScreen()),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Card(
            child: ListTile(
              leading: const Icon(Icons.alarm),
              title: Text(tr(context, 'reminder_time')),
              subtitle: Text(
                  '${(app.reminderMinutes ~/ 60).toString().padLeft(2, '0')}:${(app.reminderMinutes % 60).toString().padLeft(2, '0')}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(
                      hour: app.reminderMinutes ~/ 60,
                      minute: app.reminderMinutes % 60),
                );
                if (t == null) return;
                await app.setReminderMinutes(t.hour * 60 + t.minute);
                Notifier.refresh();
              },
            ),
          ),
          const SizedBox(height: 4),
          Card(
            child: ListTile(
              leading: const Icon(Icons.folder_open),
              title: Text(tr(context, 'save_folder')),
              subtitle: Text(app.saveDir.isEmpty ? tr(context, 'save_folder_ask') : app.saveDir),
              trailing: app.saveDir.isEmpty
                  ? const Icon(Icons.chevron_right)
                  : IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: tr(context, 'save_folder_reset'),
                      onPressed: () => app.setSaveDir(''),
                    ),
              onTap: () async {
                // ignore: deprecated_member_use
                final dir = await FilePicker.getDirectoryPath();
                if (dir == null || dir.isEmpty) return;
                await app.setSaveDir(dir);
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(tr(context, 'reading_freq'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              ButtonSegment<String>(value: 'weekly', label: Text(tr(context, 'weekly'))),
              ButtonSegment<String>(
                  value: 'fortnightly', label: Text(tr(context, 'fortnightly'))),
              ButtonSegment<String>(value: 'monthly', label: Text(tr(context, 'monthly'))),
            ],
            selected: {app.freq},
            onSelectionChanged: (s) => app.setFreq(s.first),
          ),
          const SizedBox(height: 8),
          Text(tr(context, 'freq_help'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 24),
          Card(
            child: ListTile(
              leading: const Icon(Icons.backup),
              title: Text(tr(context, 't_backup')),
              subtitle: Text(tr(context, 'backup_create_sub')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const BackupScreen()),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.lock),
              title: Text(tr(context, 'privacy')),
              subtitle: Text(tr(context, 'privacy_note')),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.delete_forever),
              title: Text(tr(context, 'delete_all')),
              onTap: () => _wipe(context),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info),
              title: Text(tr(context, 'about')),
              subtitle: const Text('Housewise 1.0.0 · BrightPath Apps'),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'Housewise',
                applicationVersion: '1.0.0',
                applicationLegalese: '© BrightPath Apps',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
