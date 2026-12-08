/// Money in integer minor units (paise, centavos, cents). Never a double.
library;

/// The currencies a tariff can be written in. Shipping lines often quote
/// detention in US dollars even to Indian and Philippine shippers, while ports
/// and CFSs bill in local currency, so one container can carry two.
enum Currency {
  inr('INR', '₹'),
  php('PHP', '₱'),
  usd('USD', 'US\$');

  const Currency(this.code, this.symbol);

  final String code;
  final String symbol;

  static Currency fromCode(String? code) => Currency.values.firstWhere(
    (c) => c.code == code,
    orElse: () => Currency.inr,
  );
}

/// The largest amount accepted anywhere: 1,000,000,000.00 in major units.
/// Far above any real container charge, far below where an int overflows.
const int maxAmountMinor = 100000000000;

/// `₹1,23,456.50` (Indian grouping for rupees), `₱123,456.50`, `US$1,500`.
/// Whole amounts are shown without `.00`.
String formatMoney(int minor, Currency currency) {
  final negative = minor < 0;
  final abs = minor.abs();
  final major = abs ~/ 100;
  final fraction = abs % 100;
  final grouped = currency == Currency.inr
      ? _groupIndian(major.toString())
      : _groupWestern(major.toString());
  final tail = fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}${currency.symbol}$grouped$tail';
}

/// Plain `12345.50`, for CSV and letters that may be re-keyed elsewhere.
String plainAmount(int minor) {
  final negative = minor < 0;
  final abs = minor.abs();
  return '${negative ? '-' : ''}${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// Parses what a person types: `1500`, `1,500`, `1500.5`, `1,500.50`.
///
/// Returns minor units, or null for anything that is not a plain non-negative
/// amount with at most two decimals. Parsed digit by digit, so `0.1 + 0.2`
/// style float error cannot creep in.
int? parseMoney(String text) {
  final cleaned = text.trim().replaceAll(',', '').replaceAll(' ', '');
  final m = RegExp(r'^(\d{1,12})(?:\.(\d{1,2}))?$').firstMatch(cleaned);
  if (m == null) return null;
  final major = int.parse(m[1]!);
  final fractionText = m[2] ?? '';
  final fraction = fractionText.isEmpty
      ? 0
      : int.parse(fractionText.padRight(2, '0'));
  final minor = major * 100 + fraction;
  if (minor > maxAmountMinor) return null;
  return minor;
}

String _groupWestern(String digits) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

String _groupIndian(String digits) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  final rest = digits.substring(0, digits.length - 3);
  final out = StringBuffer();
  for (var i = 0; i < rest.length; i++) {
    if (i > 0 && (rest.length - i) % 2 == 0) out.write(',');
    out.write(rest[i]);
  }
  return '$out,$last3';
}
