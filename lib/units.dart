/// Unit tables for the converter. Factors are relative to a base unit per group.
class Unit {
  final String key; // also the translation key
  final double f;
  const Unit(this.key, this.f);
}

// Pakistani standards: 1 marla = 272.25 sq ft, 1 kanal = 20 marla,
// 1 tola = 11.6638038 g, 1 seer = 80 tola, 1 maund = 40 seer.
const double _sqft = 0.09290304;
const double _marla = 272.25 * _sqft;
const double _tola = 0.0116638038;
const double _seer = 80 * _tola;

const Map<String, List<Unit>> unitGroups = {
  'length': [
    Unit('u_m', 1),
    Unit('u_ft', 0.3048),
    Unit('u_in', 0.0254),
    Unit('u_yd', 0.9144),
    Unit('u_cm', 0.01),
    Unit('u_mm', 0.001),
    Unit('u_km', 1000),
    Unit('u_mi', 1609.344),
  ],
  'area': [
    Unit('u_marla', _marla),
    Unit('u_kanal', 20 * _marla),
    Unit('u_sqft', _sqft),
    Unit('u_sqyd', 0.83612736),
    Unit('u_sqm', 1),
    Unit('u_acre', 4046.8564224),
    Unit('u_hectare', 10000),
    Unit('u_sqkm', 1000000),
  ],
  'weight': [
    Unit('u_kg', 1),
    Unit('u_g', 0.001),
    Unit('u_tola', _tola),
    Unit('u_masha', _tola / 12),
    Unit('u_seer', _seer),
    Unit('u_maund', 40 * _seer),
    Unit('u_lb', 0.45359237),
    Unit('u_oz', 0.028349523125),
    Unit('u_ton', 1000),
  ],
  'volume': [
    Unit('u_l', 1),
    Unit('u_ml', 0.001),
    Unit('u_gal', 3.785411784),
    Unit('u_galuk', 4.54609),
    Unit('u_cup', 0.2365882365),
    Unit('u_floz', 0.0295735296),
  ],
  'temp': [
    Unit('u_c', 1),
    Unit('u_f', 1),
    Unit('u_k', 1),
  ],
};

const Map<String, List<String>> unitDefaults = {
  'length': ['u_m', 'u_ft'],
  'area': ['u_marla', 'u_sqft'],
  'weight': ['u_kg', 'u_tola'],
  'volume': ['u_l', 'u_gal'],
  'temp': ['u_c', 'u_f'],
};

double convertUnit(String group, String from, String to, double v) {
  if (group == 'temp') {
    final double c;
    switch (from) {
      case 'u_c':
        c = v;
        break;
      case 'u_f':
        c = (v - 32) * 5 / 9;
        break;
      default:
        c = v - 273.15;
    }
    switch (to) {
      case 'u_c':
        return c;
      case 'u_f':
        return c * 9 / 5 + 32;
      default:
        return c + 273.15;
    }
  }
  final list = unitGroups[group]!;
  final double ff = list.firstWhere((u) => u.key == from).f;
  final double tf = list.firstWhere((u) => u.key == to).f;
  return v * ff / tf;
}
