import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';
import 'calculators.dart';
import 'converters.dart';
import 'expenses.dart';
import 'notes.dart';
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

/// A tab's start page: big raised buttons that open the tools and input screens.
class HubScreen extends StatelessWidget {
  final String titleKey;
  final List<HubItem> items;
  const HubScreen({super.key, required this.titleKey, required this.items});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, titleKey))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final it in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: GestureDetector(
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => it.build())),
                child: GlassCard(
                  glow: it.color,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            center: const Alignment(-0.4, -0.5),
                            colors: [
                              it.color.withAlpha(120),
                              it.color.withAlpha(30),
                            ],
                          ),
                          border: Border.all(color: it.color.withAlpha(160)),
                          boxShadow: [
                            BoxShadow(
                                color: it.color.withAlpha(70),
                                blurRadius: 14,
                                offset: const Offset(0, 5)),
                          ],
                        ),
                        child: Icon(it.icon, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr(context, it.titleKey),
                                style: const TextStyle(
                                    color: Hw.text,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800)),
                            if (it.subKey.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(tr(context, it.subKey),
                                    style: const TextStyle(color: Hw.muted, fontSize: 13)),
                              ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: it.color),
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

/// Root pages of the Money, Tools and Vaults tabs.
Widget moneyHub() => HubScreen(titleKey: 'nav_money', items: [
      HubItem(Icons.account_balance_wallet, Hw.gold, 't_money', 'money_sub',
          () => const ExpensesScreen()),
      HubItem(Icons.receipt_long, Hw.cyan, 't_utils', 'utils_sub',
          () => const UtilitiesScreen()),
    ]);

Widget toolsHub() => HubScreen(titleKey: 'tools', items: [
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
