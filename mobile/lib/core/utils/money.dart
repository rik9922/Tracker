import 'dart:math' as math;

class CurrencyMeta {
  const CurrencyMeta({
    required this.code,
    required this.symbol,
    required this.name,
  });

  final String code;
  final String symbol;
  final String name;
}

const Map<String, int> _minorUnits = {
  'BIF': 0,
  'CLP': 0,
  'DJF': 0,
  'GNF': 0,
  'ISK': 0,
  'JPY': 0,
  'KMF': 0,
  'KRW': 0,
  'PYG': 0,
  'RWF': 0,
  'UGX': 0,
  'VND': 0,
  'VUV': 0,
  'XAF': 0,
  'XOF': 0,
  'XPF': 0,
  'BHD': 3,
  'IQD': 3,
  'JOD': 3,
  'KWD': 3,
  'LYD': 3,
  'OMR': 3,
  'TND': 3,
  'CLF': 4,
};

const List<CurrencyMeta> supportedCurrencies = [
  CurrencyMeta(code: 'INR', symbol: '₹', name: 'Indian Rupee'),
  CurrencyMeta(code: 'USD', symbol: r'$', name: 'US Dollar'),
  CurrencyMeta(code: 'EUR', symbol: '€', name: 'Euro'),
  CurrencyMeta(code: 'GBP', symbol: '£', name: 'British Pound'),
  CurrencyMeta(code: 'AED', symbol: 'د.إ', name: 'UAE Dirham'),
  CurrencyMeta(code: 'THB', symbol: '฿', name: 'Thai Baht'),
  CurrencyMeta(code: 'SGD', symbol: r'S$', name: 'Singapore Dollar'),
  CurrencyMeta(code: 'MYR', symbol: 'RM', name: 'Malaysian Ringgit'),
  CurrencyMeta(code: 'IDR', symbol: 'Rp', name: 'Indonesian Rupiah'),
  CurrencyMeta(code: 'LKR', symbol: 'Rs', name: 'Sri Lankan Rupee'),
  CurrencyMeta(code: 'NPR', symbol: 'Rs', name: 'Nepalese Rupee'),
  CurrencyMeta(code: 'JPY', symbol: '¥', name: 'Japanese Yen'),
  CurrencyMeta(code: 'AUD', symbol: r'A$', name: 'Australian Dollar'),
  CurrencyMeta(code: 'CAD', symbol: r'C$', name: 'Canadian Dollar'),
  CurrencyMeta(code: 'CHF', symbol: 'CHF', name: 'Swiss Franc'),
  CurrencyMeta(code: 'SAR', symbol: 'SAR', name: 'Saudi Riyal'),
  CurrencyMeta(code: 'QAR', symbol: 'QAR', name: 'Qatari Riyal'),
  CurrencyMeta(code: 'OMR', symbol: 'OMR', name: 'Omani Rial'),
  CurrencyMeta(code: 'KWD', symbol: 'KWD', name: 'Kuwaiti Dinar'),
  CurrencyMeta(code: 'VND', symbol: '₫', name: 'Vietnamese Dong'),
];

const int rateScale = 1000000000;

int minorUnitDigits(String? currency) {
  final code = (currency ?? 'INR').toUpperCase();
  return _minorUnits[code] ?? 2;
}

String currencySymbol(String? currency) {
  final code = (currency ?? 'INR').toUpperCase();
  for (final item in supportedCurrencies) {
    if (item.code == code) {
      return item.symbol;
    }
  }
  return '$code ';
}

String _groupIndianInteger(String digits) {
  if (digits.length <= 3) {
    return digits;
  }
  final lastThree = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final chunks = <String>[];
  while (rest.length > 2) {
    chunks.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) {
    chunks.insert(0, rest);
  }
  return '${chunks.join(',')},$lastThree';
}

String _groupWesternInteger(String digits) {
  final chunks = <String>[];
  var cur = digits;
  while (cur.length > 3) {
    chunks.insert(0, cur.substring(cur.length - 3));
    cur = cur.substring(0, cur.length - 3);
  }
  if (cur.isNotEmpty) {
    chunks.insert(0, cur);
  }
  return chunks.join(',');
}

String formatMinor(
  int minor, {
  String currency = 'INR',
  bool showSign = false,
  bool includeSymbol = true,
  bool compactDecimals = false,
}) {
  final code = currency.toUpperCase();
  final digits = minorUnitDigits(code);
  final absMinor = minor.abs();
  final divisor = math.pow(10, digits).toInt();

  final whole = (absMinor ~/ divisor).toString();
  final groupedWhole =
      code == 'INR' ? _groupIndianInteger(whole) : _groupWesternInteger(whole);

  String fraction = '';
  if (digits > 0) {
    final rem = absMinor % divisor;
    if (!(compactDecimals && rem == 0)) {
      fraction = '.${rem.toString().padLeft(digits, '0')}';
    }
  }

  final sign = minor < 0
      ? '-'
      : showSign && minor > 0
          ? '+'
          : '';
  final symbol = includeSymbol ? currencySymbol(code) : '';
  return '$sign$symbol$groupedWhole$fraction';
}

String minorToDecimal(int minor, {String currency = 'INR'}) {
  final digits = minorUnitDigits(currency);
  final divisor = math.pow(10, digits).toInt();
  final value = minor / divisor;
  return value.toStringAsFixed(digits);
}

int? parseAmountToMinor(String input, {String currency = 'INR'}) {
  final cleaned = input.replaceAll(',', '').trim();
  if (cleaned.isEmpty) {
    return null;
  }
  final match = RegExp(r'^([+-]?)(\d+)(?:\.(\d+))?$').firstMatch(cleaned);
  if (match == null) {
    return null;
  }
  final sign = match.group(1) == '-' ? -1 : 1;
  final wholePart = match.group(2)!;
  final fracPart = match.group(3) ?? '';
  final digits = minorUnitDigits(currency);

  if (fracPart.length > digits) {
    // Round half-up to minor digits if user pasted extra decimals
    final padded = fracPart.padRight(digits + 1, '0');
    final baseNum = int.parse(wholePart + padded.substring(0, digits));
    final roundDigit = int.parse(padded[digits]);
    final rounded = roundDigit >= 5 ? baseNum + 1 : baseNum;
    return sign * rounded;
  }

  final padded = fracPart.padRight(digits, '0');
  final combined = int.tryParse('$wholePart$padded');
  if (combined == null) {
    return null;
  }
  return sign * combined;
}

int convertToBase({
  required int amountMinor,
  required String fromCurrency,
  required String toCurrency,
  required int exchangeRateScaled,
}) {
  if (fromCurrency.toUpperCase() == toCurrency.toUpperCase()) {
    return amountMinor;
  }
  final fromDigits = minorUnitDigits(fromCurrency);
  final toDigits = minorUnitDigits(toCurrency);
  final numResult =
      BigInt.from(amountMinor) *
      BigInt.from(exchangeRateScaled) *
      BigInt.from(math.pow(10, toDigits).toInt());
  final denResult =
      BigInt.from(rateScale) * BigInt.from(math.pow(10, fromDigits).toInt());
  return (numResult ~/ denResult).toInt();
}
