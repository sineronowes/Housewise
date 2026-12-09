import 'package:flutter/material.dart';

import '../l10n.dart';
import '../logic.dart';
import '../units.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';

class ConvertersScreen extends StatefulWidget {
  const ConvertersScreen({super.key});

  @override
  State<ConvertersScreen> createState() => _ConvertersScreenState();
}

Color _groupColor(String g) {
  switch (g) {
    case 'length':
      return const Color(0xFF3B82F6);
    case 'area':
      return const Color(0xFF10B981);
    case 'weight':
      return const Color(0xFFF59E0B);
    case 'volume':
      return const Color(0xFF06B6D4);
    case 'temperature':
      return const Color(0xFFEF6B5B);
    default:
      return const Color(0xFF8B5CF6);
  }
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

  Widget _groupChip(String g) {
    final c = _groupColor(g);
    final on = _group == g;
    return GestureDetector(
      onTap: () => _setGroup(g),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: on ? LinearGradient(colors: [Color.lerp(c, Colors.white, 0.12)!, c]) : null,
          color: on ? null : c.withAlpha(30),
          border: Border.all(color: on ? Colors.white54 : c.withAlpha(140)),
        ),
        child: Text(tr(context, 'g_$g'),
            style: TextStyle(
                color: on ? Colors.white : Color.lerp(c, Colors.white, 0.5),
                fontWeight: FontWeight.w700)),
      ),
    );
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
    final gc = _groupColor(_group);
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_conv'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in unitGroups.keys) _groupChip(g),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _input,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            style: const TextStyle(fontSize: 22),
            decoration: InputDecoration(
              labelText: tr(context, 'value'),
              filled: true,
              fillColor: gc.withAlpha(22),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: gc.withAlpha(150)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: gc, width: 1.8),
              ),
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
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(gc.withAlpha(110), const Color(0xFF0B1424)),
                  Color.alphaBlend(gc.withAlpha(40), const Color(0xFF070D1A)),
                ],
              ),
              border: Border.all(color: gc.withAlpha(170)),
              boxShadow: [BoxShadow(color: gc.withAlpha(60), blurRadius: 12, offset: const Offset(0, 5))],
            ),
            child: Text(
              result == null ? '—' : '${preciseNum(result)} ${tr(context, _to)}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
            ),
          ),
          if (value != null) ...[
            sectionTitle(context, tr(context, 'all_units')),
            for (final u in unitGroups[_group]!)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 3),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: gc.withAlpha(u.key == _from || u.key == _to ? 46 : 18),
                  border: Border.all(
                      color: gc.withAlpha(u.key == _from || u.key == _to ? 150 : 50)),
                ),
                child: Row(
                  children: [
                    Expanded(
                        child: Text(tr(context, u.key),
                            style: const TextStyle(color: Hw.text, fontSize: 14.5))),
                    Text(
                      preciseNum(convertUnit(_group, _from, u.key, value)),
                      style: TextStyle(
                          color: Color.lerp(gc, Colors.white, 0.55),
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5),
                    ),
                  ],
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
