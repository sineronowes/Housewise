import 'package:flutter/material.dart';

import '../currencies.dart';
import '../db.dart';
import '../deliver.dart';
import '../l10n.dart';
import '../notify.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import 'about.dart';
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

  Widget _label(String t) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 12, 6, 6),
        child: Text(t,
            style: const TextStyle(
                color: Hw.purple, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
      );

  Widget _group(List<Widget> rows) {
    final out = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        out.add(Divider(height: 1, indent: 58, color: Colors.white.withAlpha(14)));
      }
      out.add(rows[i]);
    }
    return Container(
      decoration: glassBox(glow: Hw.cyan, radius: 16),
      child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Column(children: out)),
    );
  }

  Widget _icon(IconData icon, Color c) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(c, Colors.white, 0.18)!, Color.lerp(c, Colors.black, 0.35)!],
          ),
          boxShadow: [BoxShadow(color: c.withAlpha(90), blurRadius: 8, offset: const Offset(0, 3))],
        ),
        child: Icon(icon, color: Colors.white, size: 19),
      );

  Widget _row(IconData icon, Color c, String title, String? sub,
      {VoidCallback? onTap, Widget? trailing, bool chevron = true}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            _icon(icon, c),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: Hw.cyan, fontSize: 14, fontWeight: FontWeight.w700)),
                  if (sub != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(sub,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Hw.muted, fontSize: 11.5, height: 1.25)),
                    ),
                ],
              ),
            ),
            if (trailing != null)
              trailing
            else if (chevron && onTap != null)
              const Icon(Icons.chevron_right, color: Hw.iconWhite, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _seg(List<(String, String)> items, String value, void Function(String) on) {
    return SegmentedButton<String>(
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity(horizontal: -3, vertical: -3),
        textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ),
      segments: [for (final i in items) ButtonSegment<String>(value: i.$1, label: Text(i.$2))],
      selected: {value},
      onSelectionChanged: (s) => on(s.first),
    );
  }

  Widget _page(BuildContext context) {
    final t = app.reminderMinutes;
    final time = '${(t ~/ 60).toString().padLeft(2, '0')}:${(t % 60).toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        title: Text(tr(context, 'settings'), style: hwTitle(size: 20)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: [
          _label(tr(context, 'sec_general')),
          _group([
            _row(Icons.language, const Color(0xFF3B82F6), tr(context, 'language'), null,
                trailing: _seg(const [('en', 'English'), ('ur', 'اردو')], app.lang, app.setLang)),
            _row(Icons.payments_rounded, const Color(0xFF10B981), tr(context, 'currency'),
                '${app.currency} · ${currencyByCode(app.currency).name}',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CurrencyScreen()))),
            _row(Icons.alarm, const Color(0xFFF59E0B), tr(context, 'reminder_time'), time,
                onTap: () async {
              final p = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: t ~/ 60, minute: t % 60),
              );
              if (p == null) return;
              await app.setReminderMinutes(p.hour * 60 + p.minute);
              Notifier.refresh();
            }),
            _row(
              Icons.folder_rounded,
              const Color(0xFFEA580C),
              tr(context, 'save_folder'),
              app.saveDir.isEmpty ? tr(context, 'save_folder_ask') : app.saveDir,
              onTap: pickSaveFolder,
              trailing: app.saveDir.isEmpty
                  ? null
                  : IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 18, color: Hw.iconWhite),
                      tooltip: tr(context, 'save_folder_reset'),
                      onPressed: () => app.setSaveDir(''),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  _icon(Icons.speed_rounded, const Color(0xFF8B5CF6)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(tr(context, 'reading_freq'),
                        style: const TextStyle(
                            color: Hw.cyan, fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: SizedBox(
                width: double.infinity,
                child: _seg([
                  ('weekly', tr(context, 'weekly')),
                  ('fortnightly', tr(context, 'fortnightly')),
                  ('monthly', tr(context, 'monthly')),
                ], app.freq, app.setFreq),
              ),
            ),
          ]),
          _label(tr(context, 'sec_data')),
          _group([
            _row(Icons.cloud_upload_rounded, const Color(0xFF0EA5E9), tr(context, 't_backup'),
                tr(context, 'backup_create_sub'),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const BackupScreen()))),
            _row(Icons.delete_forever_rounded, const Color(0xFFDC2626), tr(context, 'delete_all'), null,
                onTap: () => _wipe(context)),
          ]),
          _label(tr(context, 'sec_about')),
          _group([
            _row(Icons.lock_rounded, const Color(0xFF14B8A6), tr(context, 'privacy'),
                tr(context, 'privacy_note'),
                chevron: false),
            _row(Icons.auto_awesome_rounded, const Color(0xFFF59E0B), tr(context, 'features'),
                tr(context, 'features_sub'),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const FeaturesScreen()))),
            _row(Icons.info_rounded, const Color(0xFF6366F1), tr(context, 'about'),
                'Housewise $appVersion · BrightPath Apps',
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const AboutScreen()))),
          ]),
        ],
      ),
    );
  }
}
