import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import 'calculators.dart';
import 'converters.dart';
import 'expenses.dart';
import 'notes.dart';
import 'organizer.dart';
import 'passwords.dart';
import 'receipts.dart';
import 'utilities.dart';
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
                          child: Icon(it.icon, color: Colors.white, size: 22),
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

/// Root pages of the Money, Tools and Vaults tabs.
Widget moneyHub() => HubScreen(titleKey: 'nav_money', items: [
      HubItem(Icons.account_balance_wallet, Hw.gold, 't_money', 'money_sub',
          () => const ExpensesScreen()),
      HubItem(Icons.receipt_long, Hw.cyan, 't_utils', 'utils_sub',
          () => const UtilitiesScreen()),
    ]);

Widget toolsHub() => HubScreen(titleKey: 'tools', items: [
      HubItem(Icons.event_available, Hw.gold, 'organizer', 'organizer_sub',
          () => const OrganizerScreen()),
      HubItem(Icons.menu_book, Hw.violet, 't_notes', '', () => const NotesScreen()),
      HubItem(Icons.calculate, Hw.cyan, 't_calc', '', () => const CalculatorsScreen()),
      HubItem(Icons.swap_horiz, Hw.amber, 't_conv', '', () => const ConvertersScreen()),
    ]);

Widget vaultsHub() => HubScreen(titleKey: 'vaults', items: [
      HubItem(Icons.receipt_long, Hw.amber, 't_receipts', 'receipts_sub',
          () => const ReceiptsScreen()),
      HubItem(Icons.verified_user, Hw.green, 't_warranty', 'warranty_sub',
          () => const WarrantiesScreen()),
      HubItem(Icons.lock, Hw.gold, 't_passwords', 'passwords_sub',
          () => const PasswordsScreen()),
    ]);
