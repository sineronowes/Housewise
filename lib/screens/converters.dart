import 'package:flutter/material.dart';

import '../l10n.dart';
import '../logic.dart';
import '../units.dart';
import '../util.dart';
import '../widgets.dart';

class ConvertersScreen extends StatefulWidget {
  const ConvertersScreen({super.key});

  @override
  State<ConvertersScreen> createState() => _ConvertersScreenState();
}

class _ConvertersScreenState extends State<ConvertersScreen> {
  String _group = 'area';
  String _from = 'u_marla';
  String _to = 'u_sqft';
  final _input = TextEditingController(text: '1');

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _setGroup(String g) {
    final d = unitDefaults[g]!;
    setState(() {
      _group = g;
      _from = d[0];
      _to = d[1];
    });
  }

  Widget _unitPicker(String value, ValueChanged<String> onChanged) {
    return DropdownButton<String>(
      isExpanded: true,
      value: value,
      items: [
        for (final u in unitGroups[_group]!)
          DropdownMenuItem<String>(value: u.key, child: Text(tr(context, u.key))),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = parseNum(_input.text);
    final result = value == null ? null : convertUnit(_group, _from, _to, value);
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_conv'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final g in unitGroups.keys)
                ChoiceChip(
                  label: Text(tr(context, 'g_$g')),
                  selected: _group == g,
                  onSelected: (_) => _setGroup(g),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _input,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            style: const TextStyle(fontSize: 22),
            decoration: InputDecoration(
              labelText: tr(context, 'value'),
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _unitPicker(_from, (v) => setState(() => _from = v))),
              IconButton(
                tooltip: tr(context, 'swap'),
                icon: const Icon(Icons.swap_horiz),
                onPressed: () => setState(() {
                  final t = _from;
                  _from = _to;
                  _to = t;
                }),
              ),
              Expanded(child: _unitPicker(_to, (v) => setState(() => _to = v))),
            ],
          ),
          resultCard(context, [
            Text(
              result == null ? '—' : '${preciseNum(result)} ${tr(context, _to)}',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ]),
          if (value != null) ...[
            sectionTitle(context, tr(context, 'all_units')),
            for (final u in unitGroups[_group]!)
              ListTile(
                dense: true,
                title: Text(tr(context, u.key)),
                trailing: Text(
                  preciseNum(convertUnit(_group, _from, u.key, value)),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
          ],
          if (_group == 'area')
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(tr(context, 'area_note'), style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}
