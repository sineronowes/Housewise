/// World currencies: code, English name, symbol shown in the app.
class Currency {
  final String code;
  final String name;
  final String symbol;
  const Currency(this.code, this.name, this.symbol);
}

const String _raw = '''
PKR|Pakistani Rupee|Rs
USD|US Dollar|\$
EUR|Euro|€
GBP|British Pound|£
AED|UAE Dirham|AED
SAR|Saudi Riyal|SAR
QAR|Qatari Riyal|QAR
KWD|Kuwaiti Dinar|KWD
BHD|Bahraini Dinar|BHD
OMR|Omani Rial|OMR
JOD|Jordanian Dinar|JOD
INR|Indian Rupee|₹
BDT|Bangladeshi Taka|৳
LKR|Sri Lankan Rupee|Rs
NPR|Nepalese Rupee|Rs
AFN|Afghan Afghani|؋
IRR|Iranian Rial|IRR
IQD|Iraqi Dinar|IQD
TRY|Turkish Lira|₺
EGP|Egyptian Pound|E£
CNY|Chinese Yuan|¥
JPY|Japanese Yen|¥
KRW|South Korean Won|₩
HKD|Hong Kong Dollar|HK\$
TWD|New Taiwan Dollar|NT\$
SGD|Singapore Dollar|S\$
MYR|Malaysian Ringgit|RM
IDR|Indonesian Rupiah|Rp
THB|Thai Baht|฿
VND|Vietnamese Dong|₫
PHP|Philippine Peso|₱
MMK|Myanmar Kyat|K
KHR|Cambodian Riel|៛
LAK|Lao Kip|₭
BND|Brunei Dollar|B\$
MVR|Maldivian Rufiyaa|MVR
BTN|Bhutanese Ngultrum|Nu
MNT|Mongolian Tugrik|₮
KZT|Kazakhstani Tenge|₸
UZS|Uzbekistani Som|UZS
KGS|Kyrgyzstani Som|KGS
TJS|Tajikistani Somoni|TJS
TMT|Turkmenistani Manat|TMT
AZN|Azerbaijani Manat|₼
GEL|Georgian Lari|₾
AMD|Armenian Dram|֏
RUB|Russian Ruble|₽
UAH|Ukrainian Hryvnia|₴
BYN|Belarusian Ruble|Br
MDL|Moldovan Leu|MDL
PLN|Polish Zloty|zł
CZK|Czech Koruna|Kč
HUF|Hungarian Forint|Ft
RON|Romanian Leu|lei
BGN|Bulgarian Lev|лв
RSD|Serbian Dinar|RSD
BAM|Bosnia-Herzegovina Mark|KM
MKD|Macedonian Denar|ден
ALL|Albanian Lek|L
HRK|Croatian Kuna|kn
ISK|Icelandic Krona|kr
NOK|Norwegian Krone|kr
SEK|Swedish Krona|kr
DKK|Danish Krone|kr
CHF|Swiss Franc|CHF
CAD|Canadian Dollar|C\$
AUD|Australian Dollar|A\$
NZD|New Zealand Dollar|NZ\$
FJD|Fijian Dollar|FJ\$
PGK|Papua New Guinean Kina|K
WST|Samoan Tala|WS\$
TOP|Tongan Paanga|T\$
VUV|Vanuatu Vatu|VT
SBD|Solomon Islands Dollar|SI\$
MXN|Mexican Peso|Mex\$
BRL|Brazilian Real|R\$
ARS|Argentine Peso|AR\$
CLP|Chilean Peso|CL\$
COP|Colombian Peso|COL\$
PEN|Peruvian Sol|S/
UYU|Uruguayan Peso|\$U
PYG|Paraguayan Guarani|₲
BOB|Bolivian Boliviano|Bs
VES|Venezuelan Bolivar|Bs.S
CRC|Costa Rican Colon|₡
GTQ|Guatemalan Quetzal|Q
HNL|Honduran Lempira|L
NIO|Nicaraguan Cordoba|C\$
PAB|Panamanian Balboa|B/.
DOP|Dominican Peso|RD\$
CUP|Cuban Peso|CUP
JMD|Jamaican Dollar|J\$
TTD|Trinidad and Tobago Dollar|TT\$
BBD|Barbadian Dollar|Bds\$
BSD|Bahamian Dollar|B\$
BZD|Belize Dollar|BZ\$
HTG|Haitian Gourde|G
GYD|Guyanese Dollar|G\$
SRD|Surinamese Dollar|Sr\$
ZAR|South African Rand|R
NGN|Nigerian Naira|₦
GHS|Ghanaian Cedi|GH₵
KES|Kenyan Shilling|KSh
UGX|Ugandan Shilling|USh
TZS|Tanzanian Shilling|TSh
RWF|Rwandan Franc|RF
ETB|Ethiopian Birr|Br
SOS|Somali Shilling|Sh
DJF|Djiboutian Franc|Fdj
ERN|Eritrean Nakfa|Nfk
SDG|Sudanese Pound|SDG
SSP|South Sudanese Pound|SSP
MAD|Moroccan Dirham|MAD
DZD|Algerian Dinar|DA
TND|Tunisian Dinar|DT
LYD|Libyan Dinar|LD
MRU|Mauritanian Ouguiya|UM
XOF|West African CFA Franc|CFA
XAF|Central African CFA Franc|FCFA
XPF|CFP Franc|F
GMD|Gambian Dalasi|D
GNF|Guinean Franc|FG
SLE|Sierra Leonean Leone|Le
LRD|Liberian Dollar|L\$
CVE|Cape Verdean Escudo|CVE
STN|Sao Tome and Principe Dobra|Db
AOA|Angolan Kwanza|Kz
CDF|Congolese Franc|FC
BIF|Burundian Franc|FBu
MWK|Malawian Kwacha|MK
ZMW|Zambian Kwacha|ZK
ZWL|Zimbabwean Dollar|Z\$
MZN|Mozambican Metical|MT
BWP|Botswana Pula|P
NAD|Namibian Dollar|N\$
SZL|Swazi Lilangeni|E
LSL|Lesotho Loti|L
MGA|Malagasy Ariary|Ar
MUR|Mauritian Rupee|Rs
SCR|Seychellois Rupee|SCR
KMF|Comorian Franc|CF
ILS|Israeli New Shekel|₪
LBP|Lebanese Pound|L£
SYP|Syrian Pound|SYP
YER|Yemeni Rial|YER
XCD|East Caribbean Dollar|EC\$
ANG|Netherlands Antillean Guilder|ƒ
AWG|Aruban Florin|ƒ
KYD|Cayman Islands Dollar|CI\$
BMD|Bermudian Dollar|BD\$
GIP|Gibraltar Pound|£
FKP|Falkland Islands Pound|£
XAU|Gold (troy ounce)|XAU
XAG|Silver (troy ounce)|XAG
''';

List<Currency> _parse() {
  final out = <Currency>[];
  for (final line in _raw.split('\n')) {
    final t = line.trim();
    if (t.isEmpty) continue;
    final p = t.split('|');
    if (p.length != 3) continue;
    out.add(Currency(p[0], p[1], p[2]));
  }
  return out;
}

final List<Currency> allCurrencies = _parse();

Currency currencyByCode(String code) {
  for (final c in allCurrencies) {
    if (c.code == code) return c;
  }
  return allCurrencies.first;
}
