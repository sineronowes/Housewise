import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../tool_grid.dart';
import 'calculators.dart';
import 'camera_tools.dart';
import 'converters.dart';
import 'health_tools.dart';
import 'notes.dart';
import 'passwords.dart';
import 'receipts.dart';
import 'sensor_tools.dart';
import 'warranties.dart';

class HubItem {
  final IconData icon;
  final Color color;
  final String titleKey;
  final String subKey; // empty for none
  final Widget Function() build;
  const HubItem(this.icon, this.color, this.titleKey, this.subKey, this.build);
}

/// A tab's start page: compact raised rows that open the tools and input screens.
class HubScreen extends StatelessWidget {
  final String titleKey;
  final List<HubItem> items;
  const HubScreen({super.key, required this.titleKey, required this.items});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: Navigator.of(context).canPop() ? AppBar(toolbarHeight: 44) : null,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: GradientText(
                tr(context, titleKey).toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w700,
                  fontSize: 26,
                  letterSpacing: app.lang == 'en' ? 2 : 0,
                ),
              ),
            ),
            for (final it in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: GestureDetector(
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => it.build())),
                  child: GlassCard(
                    glow: it.color,
                    radius: 16,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              center: const Alignment(-0.4, -0.5),
                              colors: [it.color.withAlpha(150), it.color.withAlpha(40)],
                            ),
                            border: Border.all(color: it.color.withAlpha(170)),
                            boxShadow: [
                              BoxShadow(
                                  color: it.color.withAlpha(80),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4)),
                            ],
                          ),
                          child: Icon(it.icon, color: Hw.iconWhite, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr(context, it.titleKey),
                                  style: hwTitle(size: 15.5)),
                              if (it.subKey.isNotEmpty)
                                Text(tr(context, it.subKey),
                                    style: const TextStyle(
                                        color: Hw.muted, fontSize: 12)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: it.color, size: 22),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Root page of the Tools tab: every tool in one two-column grid.
Widget toolsHub() => ToolGridScreen(titleKey: 'tools', items: [
      ToolItem(Icons.menu_book, Hw.violet, 't_notes', () => const NotesScreen()),
      ToolItem(Icons.calculate, Hw.cyan, 't_calc', () => const CalculatorsScreen()),
      ToolItem(Icons.swap_horiz, const Color(0xFFF59E0B), 't_conv',
          () => const ConvertersScreen()),
      ToolItem(Icons.monitor_weight, const Color(0xFF10B981), 't_bmi',
          () => const BmiScreen()),
      ToolItem(Icons.water_drop, const Color(0xFFEC4899), 't_period',
          () => const PeriodScreen()),
      ToolItem(Icons.vertical_align_center, const Color(0xFF22C55E), 't_level',
          () => const LevelScreen()),
      ToolItem(Icons.straighten, const Color(0xFFF97316), 't_ruler',
          () => const RulerScreen()),
      ToolItem(Icons.explore, const Color(0xFFEF4444), 't_compass',
          () => const CompassScreen()),
      ToolItem(Icons.graphic_eq, const Color(0xFF3B82F6), 't_sound',
          () => const SoundMeterScreen()),
      ToolItem(Icons.face, const Color(0xFF8B5CF6), 't_mirror',
          () => const CameraToolScreen(mirror: true)),
      ToolItem(Icons.zoom_in, const Color(0xFFEAB308), 't_magnifier',
          () => const CameraToolScreen(mirror: false)),
    ]);

Widget vaultsHub() => HubScreen(titleKey: 'vaults', items: [
      HubItem(Icons.receipt_long, Hw.amber, 't_receipts', 'receipts_sub',
          () => const ReceiptsScreen()),
      HubItem(Icons.verified_user, Hw.green, 't_warranty', 'warranty_sub',
          () => const WarrantiesScreen()),
      HubItem(Icons.lock, Hw.gold, 't_passwords', 'passwords_sub',
          () => const PasswordsScreen()),
    ]);
