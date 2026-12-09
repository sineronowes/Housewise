import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../deliver.dart';
import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';

const String appVersion = '1.0.0';

/// One block of the pamphlet. [key] gives the localized title (`fp_<key>`) and
/// text (`fp_<key>_d`); the English wording is also used for the PDF.
class _Feature {
  final String key;
  final IconData icon;
  final Color color;
  final String en;
  final String enDesc;
  const _Feature(this.key, this.icon, this.color, this.en, this.enDesc);
}

const List<_Feature> _features = [
  _Feature('money', Icons.account_balance_wallet_rounded, Color(0xFF16A34A),
      'Income & expenses',
      'Track income and spending by category with monthly totals and a cash-flow graph you can save as a PDF.'),
  _Feature('utility', Icons.bolt_rounded, Color(0xFF2563EB), 'Utility log',
      'Electricity, gas, water, internet and phone bills with units, due dates, meter readings and a slab bill estimator.'),
  _Feature('planner', Icons.event_available_rounded, Color(0xFF0D9488),
      'Planner & Organizer',
      'A calendar timeline and 78 ready-made household tasks in coloured categories, with repeats and reminders.'),
  _Feature('notes', Icons.menu_book_rounded, Color(0xFF7C3AED), 'Notepad',
      'Colourful notes and checklists with photos, voice recordings, pen drawing, pins and search.'),
  _Feature('vaults', Icons.shield_rounded, Color(0xFF4F46E5), 'Vaults',
      'Receipts, warranties and an encrypted Personal Data Vault, all kept privately on your phone.'),
  _Feature('calc', Icons.calculate_rounded, Color(0xFF0891B2), 'Calculators',
      'Standard, percentage, loan and instalment, zakat and discount calculators.'),
  _Feature('conv', Icons.swap_horiz_rounded, Color(0xFFD97706), 'Converters',
      'Marla, kanal, tola, maund and more, plus length, weight, volume and temperature.'),
  _Feature('health', Icons.favorite_rounded, Color(0xFFDB2777), 'Health',
      'BMI calculator with a graph and PDF report, and a private period and ovulation tracker.'),
  _Feature('gadgets', Icons.handyman_rounded, Color(0xFFEA580C), 'Gadgets',
      'Bubble level, ruler, compass, sound meter, mirror and magnifier.'),
  _Feature('backup', Icons.cloud_upload_rounded, Color(0xFF0284C7), 'Backup & export',
      'Back up and restore all your data, export PDF and CSV files and pick a default save folder.'),
  _Feature('lang', Icons.translate_rounded, Color(0xFFDC2626), 'Urdu & English',
      'Full right-to-left Urdu with an on-screen Urdu keyboard for notes, and your choice of currency.'),
  _Feature('private', Icons.wifi_off_rounded, Color(0xFF15803D), 'Offline & private',
      'No account and no server. It works without internet and your data stays on your phone.'),
];

PdfColor _pc(Color c) => PdfColor(c.r, c.g, c.b);

/// Builds the one-page A4 pamphlet and returns the file path.
Future<String> buildPamphletPdf() async {
  final doc = pw.Document(title: 'Housewise features');
  const navy = PdfColor.fromInt(0xFF0A1226);
  const gold = PdfColor.fromInt(0xFFE8B84F);
  pw.Widget box(_Feature f) => pw.Container(
        width: 252,
        padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: pw.BoxDecoration(
          color: _pc(f.color),
          borderRadius: pw.BorderRadius.circular(12),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(f.en,
                style: pw.TextStyle(
                    color: PdfColors.white, fontSize: 13.5, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text(f.enDesc,
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 9.5, lineSpacing: 2)),
          ],
        ),
      );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(0),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: double.infinity,
            color: navy,
            padding: const pw.EdgeInsets.fromLTRB(32, 30, 32, 24),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Housewise',
                    style: pw.TextStyle(
                        color: gold, fontSize: 38, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.Text('Your home money and daily tools in one simple offline app',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 13)),
                pw.SizedBox(height: 8),
                pw.Container(width: 90, height: 3, color: gold),
              ],
            ),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(32, 22, 32, 0),
            child: pw.Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [for (final f in _features) box(f)],
            ),
          ),
          pw.Spacer(),
          pw.Container(
            width: double.infinity,
            color: navy,
            padding: const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 32),
            child: pw.Text(
                'Built for Pakistan  |  Works offline  |  BrightPath Apps  |  Version $appVersion',
                style: const pw.TextStyle(color: gold, fontSize: 10)),
          ),
        ],
      ),
    ),
  );
  final tmp = await getTemporaryDirectory();
  final file = File(p.join(tmp.path, 'housewise_features.pdf'));
  await file.writeAsBytes(await doc.save(), flush: true);
  return file.path;
}

Widget _hero(BuildContext context, {required String subtitle}) {
  return Container(
    padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1E3A8A), Color(0xFF0E1D3A), Color(0xFF3B2A0A)],
      ),
      border: Border.all(color: Hw.gold.withAlpha(120)),
      boxShadow: [BoxShadow(color: Hw.gold.withAlpha(50), blurRadius: 20, offset: const Offset(0, 8))],
    ),
    child: Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFE08A), Color(0xFFD99A1E)]),
            boxShadow: [BoxShadow(color: Hw.gold.withAlpha(110), blurRadius: 14)],
          ),
          child: const Icon(Icons.home_rounded, size: 38, color: Color(0xFF2A1700)),
        ),
        const SizedBox(height: 10),
        GradientText(
          'Housewise',
          style: const TextStyle(
              fontFamily: 'Poppins', fontWeight: FontWeight.w800, fontSize: 28),
          colors: const [Color(0xFFFFF1C2), Color(0xFFE8B84F), Color(0xFFB27F25)],
        ),
        const Text('گھرداری',
            style: TextStyle(color: Hw.gold, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.35)),
      ],
    ),
  );
}

/// The colourful features pamphlet, with a button that saves it as a PDF.
class FeaturesScreen extends StatefulWidget {
  const FeaturesScreen({super.key});

  @override
  State<FeaturesScreen> createState() => _FeaturesScreenState();
}

class _FeaturesScreenState extends State<FeaturesScreen> {
  bool _busy = false;

  Future<void> _pdf() async {
    setState(() => _busy = true);
    try {
      final path = await buildPamphletPdf();
      if (!mounted) return;
      await deliverFiles(context, [path], 'Housewise features');
    } catch (_) {
      if (mounted) toast(context, tr(context, 'backup_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'features'), style: hwTitle(size: 18))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: [
          _hero(context, subtitle: tr(context, 'fp_tagline')),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _pdf,
            icon: const Icon(Icons.picture_as_pdf),
            label: Text(tr(context, 'save_pamphlet')),
          ),
          const SizedBox(height: 12),
          for (final f in _features)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 5),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color.lerp(f.color, Colors.white, 0.12)!, Color.lerp(f.color, Colors.black, 0.45)!],
                ),
                border: Border.all(color: Colors.white.withAlpha(50)),
                boxShadow: [
                  BoxShadow(color: f.color.withAlpha(80), blurRadius: 12, offset: const Offset(0, 5)),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withAlpha(45),
                      border: Border.all(color: Colors.white.withAlpha(90)),
                    ),
                    child: Icon(f.icon, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr(context, 'fp_${f.key}'),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(tr(context, 'fp_${f.key}_d'),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12.5, height: 1.35)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// About Housewise: version, developer, promise and shortcuts.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Widget _info(BuildContext context, IconData icon, Color c, String title, String body) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(12),
      decoration: glassBox(glow: c, radius: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: LinearGradient(colors: [Color.lerp(c, Colors.white, 0.2)!, c]),
            ),
            child: Icon(icon, color: Colors.white, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: Hw.cyan, fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body,
                    style: const TextStyle(color: Hw.muted, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'about'), style: hwTitle(size: 18))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: [
          _hero(context, subtitle: tr(context, 'fp_tagline')),
          const SizedBox(height: 10),
          _info(context, Icons.tag_rounded, const Color(0xFF6366F1), tr(context, 'version'),
              '$appVersion'),
          _info(context, Icons.business_rounded, const Color(0xFFF59E0B),
              tr(context, 'developer'), 'BrightPath Apps'),
          _info(context, Icons.flag_rounded, const Color(0xFF16A34A),
              tr(context, 'about_made'), tr(context, 'about_made_d')),
          _info(context, Icons.lock_rounded, const Color(0xFF14B8A6), tr(context, 'privacy'),
              tr(context, 'about_privacy_d')),
          _info(context, Icons.health_and_safety_rounded, const Color(0xFFDC2626),
              tr(context, 'about_note'), tr(context, 'about_note_d')),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const FeaturesScreen())),
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(tr(context, 'features'),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => SharePlus.instance.share(ShareParams(
                      text: 'Housewise (گھرداری) - an offline household money, bills and '
                          'daily tools app for Pakistan, by BrightPath Apps.')),
                  icon: const Icon(Icons.share),
                  label: Text(tr(context, 'share_app'),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => showLicensePage(
                context: context,
                applicationName: 'Housewise',
                applicationVersion: appVersion,
                applicationLegalese: '© BrightPath Apps'),
            child: Text(tr(context, 'licences')),
          ),
          const Center(
            child: Text('© BrightPath Apps',
                style: TextStyle(color: Hw.muted, fontSize: 11.5)),
          ),
        ],
      ),
    );
  }
}
