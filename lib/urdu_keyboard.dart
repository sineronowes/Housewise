import 'package:flutter/material.dart';

import 'theme.dart';

/// Simple on-screen Urdu keyboard. It types into whichever field [target]
/// returns, so it works next to the phone keyboard-free note editor.
class UrduKeyboard extends StatefulWidget {
  final TextEditingController? Function() target;
  const UrduKeyboard({super.key, required this.target});

  @override
  State<UrduKeyboard> createState() => _UrduKeyboardState();
}

class _UrduKeyboardState extends State<UrduKeyboard> {
  bool _more = false;

  static const _main = [
    ['ق', 'و', 'ع', 'ر', 'ت', 'ے', 'ء', 'ی', 'ہ', 'پ'],
    ['ا', 'س', 'د', 'ف', 'گ', 'ھ', 'ج', 'ک', 'ل', 'ں'],
    ['ز', 'ش', 'چ', 'ط', 'ب', 'ن', 'م', '،', '۔'],
  ];
  static const _extra = [
    ['ٹ', 'ؤ', 'ث', 'ڑ', 'ذ', 'ئ', 'ۓ', 'ۃ', 'ٰ', 'ً'],
    ['آ', 'ص', 'ڈ', 'ض', 'غ', 'ح', 'خ', 'ظ', 'ژ', 'ُ'],
    ['؟', '!', '(', ')', ':', '؛', '-', '"', '/'],
  ];
  static const _digits = ['۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹', '۰'];

  void _type(String s) {
    final c = widget.target();
    if (c == null) return;
    final t = c.text;
    final sel = c.selection;
    final a = sel.isValid ? sel.start : t.length;
    final b = sel.isValid ? sel.end : t.length;
    c.value = TextEditingValue(
      text: t.replaceRange(a, b, s),
      selection: TextSelection.collapsed(offset: a + s.length),
    );
  }

  void _back() {
    final c = widget.target();
    if (c == null) return;
    final t = c.text;
    final sel = c.selection;
    final a = sel.isValid ? sel.start : t.length;
    final b = sel.isValid ? sel.end : t.length;
    if (a != b) {
      c.value = TextEditingValue(
          text: t.replaceRange(a, b, ''), selection: TextSelection.collapsed(offset: a));
    } else if (a > 0) {
      c.value = TextEditingValue(
          text: t.replaceRange(a - 1, a, ''), selection: TextSelection.collapsed(offset: a - 1));
    }
  }

  Widget _key(String label,
      {VoidCallback? onTap, int flex = 1, Color? fill, IconData? icon, Color? fg}) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: fill ?? const Color(0xFF16213A),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap ?? () => _type(label),
            child: SizedBox(
              height: 38,
              child: Center(
                child: icon != null
                    ? Icon(icon, size: 20, color: fg ?? Hw.text)
                    : Text(label,
                        style: TextStyle(
                            color: fg ?? Hw.text,
                            fontSize: label.length > 1 ? 13 : 20,
                            fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _more ? _extra : _main;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, 4),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1424),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Hw.cyan.withAlpha(90)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [for (final d in _digits) _key(d, fill: const Color(0xFF101A30))]),
            for (var i = 0; i < rows.length; i++)
              Row(children: [
                if (i == 2)
                  _key('', icon: Icons.backspace_outlined, flex: 1, onTap: _back,
                      fill: const Color(0xFF2A1F12), fg: Hw.gold),
                for (final k in rows[i]) _key(k),
              ]),
            Row(children: [
              _key(_more ? 'اب پ' : 'ٹ ڈ ڑ',
                  flex: 2, onTap: () => setState(() => _more = !_more), fill: const Color(0xFF14325A)),
              _key('space', flex: 6, onTap: () => _type(' ')),
              _key('', icon: Icons.keyboard_return, flex: 2, onTap: () => _type('\n'),
                  fill: const Color(0xFF14325A)),
            ]),
          ],
        ),
      ),
    );
  }
}
