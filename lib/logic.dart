import 'dart:math' as math;

/// One electricity/gas/water slab: units up to [upTo] (cumulative) cost [rate] each.
/// A null [upTo] means "all remaining units".
class Slab {
  final double? upTo;
  final double rate;
  const Slab(this.upTo, this.rate);
}

class BillEstimate {
  final double energy;
  final double fixed;
  final double tax;
  final double total;
  const BillEstimate(this.energy, this.fixed, this.tax, this.total);
}

BillEstimate estimateBill(
    double units, List<Slab> slabs, double fixed, double taxPct) {
  double remaining = units < 0 ? 0 : units;
  double prev = 0;
  double energy = 0;
  for (final s in slabs) {
    if (remaining <= 0) break;
    final double cap = s.upTo == null ? double.infinity : s.upTo! - prev;
    if (cap > 0) {
      final double used = remaining < cap ? remaining : cap;
      energy += used * s.rate;
      remaining -= used;
    }
    if (s.upTo != null && s.upTo! > prev) prev = s.upTo!;
  }
  final double base = energy + fixed;
  final double tax = base * taxPct / 100;
  return BillEstimate(energy, fixed, tax, base + tax);
}

class LoanResult {
  final double emi;
  final double total;
  final double interest;
  const LoanResult(this.emi, this.total, this.interest);
}

LoanResult? loanEmi(double principal, double annualPct, int months) {
  if (principal <= 0 || months <= 0 || annualPct < 0) return null;
  final double r = annualPct / 1200;
  final double emi;
  if (r == 0) {
    emi = principal / months;
  } else {
    final double growth = math.pow(1 + r, months).toDouble();
    emi = principal * r * growth / (growth - 1);
  }
  final double total = emi * months;
  return LoanResult(emi, total, total - principal);
}

class ZakatResult {
  final double assets;
  final double net;
  final double nisab;
  final double due;
  final bool nisabKnown;
  const ZakatResult(this.assets, this.net, this.nisab, this.due, this.nisabKnown);
}

/// Nisab: 52.5 tola silver or 7.5 tola gold. Zakat rate: 2.5% of net wealth.
ZakatResult calcZakat({
  required double cash,
  required double goldTola,
  required double silverTola,
  required double goldPrice,
  required double silverPrice,
  required double business,
  required double receivable,
  required double debts,
  required bool silverBasis,
}) {
  final double assets = cash +
      goldTola * goldPrice +
      silverTola * silverPrice +
      business +
      receivable;
  final double net = assets - debts;
  final double nisab = silverBasis ? 52.5 * silverPrice : 7.5 * goldPrice;
  final bool known = nisab > 0;
  final double due = (known && net >= nisab) ? net * 0.025 : 0;
  return ZakatResult(assets, net, nisab, due, known);
}

double? parseNum(String s) {
  final t = s.trim().replaceAll(',', '');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}
