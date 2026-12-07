import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';
import 'backup_screen.dart';
import 'notes.dart';
import 'passwords.dart';
import 'receipts.dart';
import 'warranties.dart';

/// One place for the vaults: receipts, warranties, passwords, notebook and backup.
class VaultHubScreen extends StatelessWidget {
  const VaultHubScreen({super.key});

  Widget _item(BuildContext context, IconData icon, Color color, String title,
      String sub, Widget screen) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 7),
      decoration: glassBox(glow: color),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: CircleAvatar(
          radius: 26,
          backgroundColor: color.withAlpha(40),
          foregroundColor: color,
          child: Icon(icon, size: 28),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        subtitle: Text(sub),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'vaults'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _item(context, Icons.receipt_long, Hw.amber, tr(context, 't_receipts'),
              tr(context, 'receipts_sub'), const ReceiptsScreen()),
          _item(context, Icons.verified_user, Hw.green, tr(context, 't_warranty'),
              tr(context, 'warranty_sub'), const WarrantiesScreen()),
          _item(context, Icons.lock, Hw.gold, tr(context, 't_passwords'),
              tr(context, 'passwords_sub'), const PasswordsScreen()),
          _item(context, Icons.menu_book, Hw.violet, tr(context, 't_notes'),
              '', const NotesScreen()),
          _item(context, Icons.backup, Hw.cyan, tr(context, 't_backup'),
              tr(context, 'backup_create_sub'), const BackupScreen()),
        ],
      ),
    );
  }
}
