import 'package:flutter_test/flutter_test.dart';
import 'package:housewise/logic.dart';
import 'package:housewise/units.dart';

void main() {
  test('slab bill estimate', () {
    const slabs = [Slab(100, 10), Slab(200, 15), Slab(null, 20)];
    expect(estimateBill(150, slabs, 0, 0).total, closeTo(1750, 0.001));
    expect(estimateBill(250, slabs, 100, 10).total, closeTo((1000 + 1500 + 1000 + 100) * 1.1, 0.001));
    expect(estimateBill(0, slabs, 0, 0).total, 0);
  });

  test('loan EMI', () {
    final r = loanEmi(100000, 12, 12)!;
    expect(r.emi, closeTo(8884.88, 0.01));
    expect(loanEmi(1200, 0, 12)!.emi, closeTo(100, 0.0001));
    expect(loanEmi(0, 10, 12), isNull);
  });

  test('zakat', () {
    final r = calcZakat(
        cash: 1000000,
        goldTola: 0,
        silverTola: 0,
        goldPrice: 0,
        silverPrice: 3000,
        business: 0,
        receivable: 0,
        debts: 0,
        silverBasis: true);
    expect(r.nisab, closeTo(157500, 0.001));
    expect(r.due, closeTo(25000, 0.001));
  });

  test('unit conversion', () {
    expect(convertUnit('area', 'u_kanal', 'u_marla', 1), closeTo(20, 1e-9));
    expect(convertUnit('area', 'u_marla', 'u_sqft', 1), closeTo(272.25, 1e-6));
    expect(convertUnit('weight', 'u_maund', 'u_seer', 1), closeTo(40, 1e-9));
    expect(convertUnit('weight', 'u_seer', 'u_tola', 1), closeTo(80, 1e-9));
    expect(convertUnit('temp', 'u_c', 'u_f', 100), closeTo(212, 1e-9));
    expect(convertUnit('temp', 'u_k', 'u_c', 273.15), closeTo(0, 1e-9));
  });

  test('parseNum', () {
    expect(parseNum('1,250.5'), 1250.5);
    expect(parseNum(''), isNull);
    expect(parseNum('abc'), isNull);
  });
}
