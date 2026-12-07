import 'package:flutter/material.dart';

import '../l10n.dart';
import '../logic.dart';
import '../state.dart';
import '../util.dart';
import '../widgets.dart';

class CalculatorsScreen extends StatelessWidget {
  const CalculatorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, Widget)>[
      (Icons.dialpad, tr(context, 'c_standard'), const StandardCalcScreen()),
      (Icons.percent, tr(context, 'c_percent'), const PercentCalcScreen()),
      (Icons.account_balance, tr(context, 'c_loan'), const LoanCalcScreen()),
      (Icons.volunteer_activism, tr(context, 'c_zakat'), const ZakatCalcScreen()),
      (Icons.local_offer, tr(context, 'c_discount'), const DiscountCalcScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_calc'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final it in items)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: Icon(it.$1, size: 32),
                title: Text(it.$2, style: Theme.of(context).textTheme.titleMedium),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => it.$3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- standard

class StandardCalcScreen extends StatefulWidget {
  const StandardCalcScreen({super.key});

  @override
  State<StandardCalcScreen> createState() => _StandardCalcScreenState();
}

class _StandardCalcScreenState extends State<StandardCalcScreen> {
  String _disp = '0';
  double? _acc;
  String? _op;
  bool _fresh = true;

  double get _cur => double.tryParse(_disp) ?? 0;

  String _fmt(double v) {
    if (v.isNaN || v.isInfinite) return 'Error';
    if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
    var s = v.toStringAsPrecision(12);
    if (s.contains('e')) return s;
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      s = s.replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  double _apply(double a, String op, double b) {
    switch (op) {
      case '+':
        return a + b;
      case '−':
        return a - b;
      case '×':
        return a * b;
      case '÷':
        return b == 0 ? double.nan : a / b;
    }
    return b;
  }

  void _press(String k) {
    setState(() {
      if (_disp == 'Error' && k != 'C') return;
      if (RegExp(r'^[0-9]$').hasMatch(k)) {
        if (_fresh) {
          _disp = k;
          _fresh = false;
        } else if (_disp.replaceAll('-', '').replaceAll('.', '').length < 15) {
          _disp = _disp == '0' ? k : _disp + k;
        }
      } else if (k == '.') {
        if (_fresh) {
          _disp = '0.';
          _fresh = false;
        } else if (!_disp.contains('.')) {
          _disp += '.';
        }
      } else if (k == 'C') {
        _disp = '0';
        _acc = null;
        _op = null;
        _fresh = true;
      } else if (k == '⌫') {
        if (!_fresh) {
          _disp = _disp.length > 1 ? _disp.substring(0, _disp.length - 1) : '0';
          if (_disp == '-') _disp = '0';
        }
      } else if (k == '±') {
        if (_disp != '0') {
          _disp = _disp.startsWith('-') ? _disp.substring(1) : '-$_disp';
        }
      } else if (k == '%') {
        _disp = _fmt(_cur / 100);
        _fresh = true;
      } else if (k == '=') {
        if (_op != null && _acc != null) {
          _disp = _fmt(_apply(_acc!, _op!, _cur));
          _acc = null;
          _op = null;
          _fresh = true;
        }
      } else {
        if (_op != null && _acc != null && !_fresh) {
          final r = _apply(_acc!, _op!, _cur);
          _acc = r;
          _disp = _fmt(r);
        } else {
          _acc = _cur;
        }
        _op = k;
        _fresh = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const rows = [
      ['C', '⌫', '%', '÷'],
      ['7', '8', '9', '×'],
      ['4', '5', '6', '−'],
      ['1', '2', '3', '+'],
      ['±', '0', '.', '='],
    ];
    final isOp = RegExp(r'^[÷×−+=]$');
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'c_standard'))),
      body: SafeArea(
        child: ltr(
          Column(
            children: [
              Expanded(
                flex: 2,
                child: Container(
                  alignment: Alignment.bottomRight,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _acc == null ? '' : '${_fmt(_acc!)} ${_op ?? ''}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _disp,
                          style: Theme.of(context)
                              .textTheme
                              .displayMedium
                              ?.copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    children: [
                      for (final row in rows)
                        Expanded(
                          child: Row(
                            children: [
                              for (final k in row)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: isOp.hasMatch(k)
                                        ? FilledButton(
                                            style: FilledButton.styleFrom(shape: shape),
                                            onPressed: () => _press(k),
                                            child: Text(k, style: const TextStyle(fontSize: 26)),
                                          )
                                        : FilledButton.tonal(
                                            style: FilledButton.styleFrom(shape: shape),
                                            onPressed: () => _press(k),
                                            child: Text(k, style: const TextStyle(fontSize: 26)),
                                          ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- percentage

class PercentCalcScreen extends StatefulWidget {
  const PercentCalcScreen({super.key});

  @override
  State<PercentCalcScreen> createState() => _PercentCalcScreenState();
}

class _PercentCalcScreenState extends State<PercentCalcScreen> {
  final _a1 = TextEditingController();
  final _b1 = TextEditingController();
  final _a2 = TextEditingController();
  final _b2 = TextEditingController();
  final _a3 = TextEditingController();
  final _b3 = TextEditingController();

  @override
  void dispose() {
    for (final c in [_a1, _b1, _a2, _b2, _a3, _b3]) {
      c.dispose();
    }
    super.dispose();
  }

  void _refresh() => setState(() {});

  String _show(double? v, {String suffix = ''}) =>
      v == null || v.isNaN || v.isInfinite ? '—' : '${plainNum(v)}$suffix';

  @override
  Widget build(BuildContext context) {
    final a1 = parseNum(_a1.text);
    final b1 = parseNum(_b1.text);
    final a2 = parseNum(_a2.text);
    final b2 = parseNum(_b2.text);
    final a3 = parseNum(_a3.text);
    final b3 = parseNum(_b3.text);
    final r1 = (a1 != null && b1 != null) ? a1 * b1 / 100 : null;
    final r2 = (a2 != null && b2 != null && b2 != 0) ? a2 / b2 * 100 : null;
    final r3 = (a3 != null && b3 != null && a3 != 0) ? (b3 - a3) / a3 * 100 : null;
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'c_percent'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          sectionTitle(context, tr(context, 'p_of')),
          numField(_a1, tr(context, 'percent'), _refresh, suffix: '%'),
          numField(_b1, tr(context, 'of_value'), _refresh),
          resultCard(context, [resultRow(context, tr(context, 'result'), _show(r1), big: true)]),
          sectionTitle(context, tr(context, 'p_what')),
          numField(_a2, tr(context, 'value'), _refresh),
          numField(_b2, tr(context, 'of_value'), _refresh),
          resultCard(context, [resultRow(context, tr(context, 'result'), _show(r2, suffix: ' %'), big: true)]),
          sectionTitle(context, tr(context, 'p_change')),
          numField(_a3, tr(context, 'from_value'), _refresh),
          numField(_b3, tr(context, 'to_value'), _refresh),
          resultCard(context, [resultRow(context, tr(context, 'result'), _show(r3, suffix: ' %'), big: true)]),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- loan

class LoanCalcScreen extends StatefulWidget {
  const LoanCalcScreen({super.key});

  @override
  State<LoanCalcScreen> createState() => _LoanCalcScreenState();
}

class _LoanCalcScreenState extends State<LoanCalcScreen> {
  final _amount = TextEditingController();
  final _rate = TextEditingController();
  final _months = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _rate.dispose();
    _months.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final p = parseNum(_amount.text);
    final r = parseNum(_rate.text) ?? 0;
    final m = parseNum(_months.text);
    final res = (p != null && m != null) ? loanEmi(p, r, m.round()) : null;
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'c_loan'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          numField(_amount, tr(context, 'loan_amount'), _refresh, suffix: app.currencySymbol),
          numField(_rate, tr(context, 'annual_rate'), _refresh, suffix: '%'),
          numField(_months, tr(context, 'months'), _refresh),
          resultCard(context, [
            resultRow(context, tr(context, 'monthly_installment'),
                res == null ? '—' : money(res.emi), big: true),
            const Divider(),
            resultRow(context, tr(context, 'total_payable'), res == null ? '—' : money(res.total)),
            resultRow(context, tr(context, 'total_interest'), res == null ? '—' : money(res.interest)),
          ]),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- zakat

class ZakatCalcScreen extends StatefulWidget {
  const ZakatCalcScreen({super.key});

  @override
  State<ZakatCalcScreen> createState() => _ZakatCalcScreenState();
}

class _ZakatCalcScreenState extends State<ZakatCalcScreen> {
  final _cash = TextEditingController();
  final _gold = TextEditingController();
  final _silver = TextEditingController();
  final _goldPrice = TextEditingController();
  final _silverPrice = TextEditingController();
  final _business = TextEditingController();
  final _receivable = TextEditingController();
  final _debts = TextEditingController();
  bool _silverBasis = true;

  @override
  void dispose() {
    for (final c in [
      _cash,
      _gold,
      _silver,
      _goldPrice,
      _silverPrice,
      _business,
      _receivable,
      _debts,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _refresh() => setState(() {});

  double _v(TextEditingController c) => parseNum(c.text) ?? 0;

  @override
  Widget build(BuildContext context) {
    final res = calcZakat(
      cash: _v(_cash),
      goldTola: _v(_gold),
      silverTola: _v(_silver),
      goldPrice: _v(_goldPrice),
      silverPrice: _v(_silverPrice),
      business: _v(_business),
      receivable: _v(_receivable),
      debts: _v(_debts),
      silverBasis: _silverBasis,
    );
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'c_zakat'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          numField(_cash, tr(context, 'z_cash'), _refresh, suffix: app.currencySymbol),
          numField(_gold, tr(context, 'z_gold'), _refresh, suffix: tr(context, 'u_tola')),
          numField(_silver, tr(context, 'z_silver'), _refresh, suffix: tr(context, 'u_tola')),
          numField(_business, tr(context, 'z_business'), _refresh, suffix: app.currencySymbol),
          numField(_receivable, tr(context, 'z_receivable'), _refresh, suffix: app.currencySymbol),
          numField(_debts, tr(context, 'z_debts'), _refresh, suffix: app.currencySymbol),
          sectionTitle(context, tr(context, 'z_prices')),
          numField(_goldPrice, tr(context, 'z_gold_price'), _refresh, suffix: app.currencySymbol),
          numField(_silverPrice, tr(context, 'z_silver_price'), _refresh, suffix: app.currencySymbol),
          Text(tr(context, 'z_nisab_basis')),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment<bool>(value: true, label: Text(tr(context, 'silver'))),
              ButtonSegment<bool>(value: false, label: Text(tr(context, 'gold'))),
            ],
            selected: {_silverBasis},
            onSelectionChanged: (s) => setState(() => _silverBasis = s.first),
          ),
          const SizedBox(height: 12),
          resultCard(context, [
            resultRow(context, tr(context, 'z_total_assets'), money(res.assets)),
            resultRow(context, tr(context, 'z_net'), money(res.net)),
            resultRow(context, tr(context, 'z_nisab'), res.nisabKnown ? money(res.nisab) : '—'),
            const Divider(),
            resultRow(context, tr(context, 'z_due'), money(res.due), big: true),
          ]),
          if (!res.nisabKnown)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(tr(context, 'z_need_price')),
            )
          else if (res.due == 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(tr(context, 'z_below_nisab')),
            ),
          Text(tr(context, 'z_note'), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- discount

class DiscountCalcScreen extends StatefulWidget {
  const DiscountCalcScreen({super.key});

  @override
  State<DiscountCalcScreen> createState() => _DiscountCalcScreenState();
}

class _DiscountCalcScreenState extends State<DiscountCalcScreen> {
  final _price = TextEditingController();
  final _d1 = TextEditingController();
  final _d2 = TextEditingController();

  @override
  void dispose() {
    _price.dispose();
    _d1.dispose();
    _d2.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final price = parseNum(_price.text);
    final d1 = parseNum(_d1.text) ?? 0;
    final d2 = parseNum(_d2.text) ?? 0;
    double? finalPrice;
    if (price != null) {
      finalPrice = price * (1 - d1 / 100) * (1 - d2 / 100);
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'c_discount'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          numField(_price, tr(context, 'original_price'), _refresh, suffix: app.currencySymbol),
          numField(_d1, tr(context, 'discount_pct'), _refresh, suffix: '%'),
          numField(_d2, tr(context, 'extra_discount_pct'), _refresh, suffix: '%'),
          resultCard(context, [
            resultRow(context, tr(context, 'final_price'),
                finalPrice == null ? '—' : money(finalPrice), big: true),
            const Divider(),
            resultRow(context, tr(context, 'you_save'),
                finalPrice == null ? '—' : money(price! - finalPrice)),
          ]),
        ],
      ),
    );
  }
}
