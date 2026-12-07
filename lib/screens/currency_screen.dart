import 'package:flutter/material.dart';

import '../currencies.dart';
import '../l10n.dart';
import '../state.dart';
import '../theme.dart';

/// Searchable list of all world currencies.
class CurrencyScreen extends StatefulWidget {
  const CurrencyScreen({super.key});

  @override
  State<CurrencyScreen> createState() => _CurrencyScreenState();
}

class _CurrencyScreenState extends State<CurrencyScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = [
      for (final c in allCurrencies)
        if (q.isEmpty ||
            c.code.toLowerCase().contains(q) ||
            c.name.toLowerCase().contains(q))
          c,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'currency'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: tr(context, 'search_currency'),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) {
                final c = list[i];
                final selected = c.code == app.currency;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        selected ? Hw.gold : const Color(0xFF16243D),
                    foregroundColor:
                        selected ? const Color(0xFF1B1405) : Hw.gold,
                    child: FittedBox(
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Text(c.symbol,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                  title: Text('${c.code} · ${c.name}'),
                  trailing: selected ? const Icon(Icons.check_circle, color: Hw.gold) : null,
                  onTap: () async {
                    await app.setCurrency(c.code);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
