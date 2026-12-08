import 'money.dart';

final RegExp _upiRegex = RegExp(r'^[a-zA-Z0-9._-]{2,}@[a-zA-Z]{2,}$');

bool isValidUpiId(String? value) {
  if (value == null || value.trim().isEmpty) {
    return false;
  }
  return _upiRegex.hasMatch(value.trim());
}

Uri? buildUpiPaymentUri({
  required String? upiId,
  required String payeeName,
  required int amountMinor,
  String currency = 'INR',
  String? note,
}) {
  final trimmed = (upiId ?? '').trim();
  if (!isValidUpiId(trimmed) || amountMinor <= 0) {
    return null;
  }
  final decimal = minorToDecimal(amountMinor, currency: currency);
  final params = <String, String>{
    'pa': trimmed,
    'pn': payeeName.trim().isEmpty ? 'Trip Member' : payeeName.trim(),
    'am': decimal,
    'cu': currency.toUpperCase(),
    if (note != null && note.trim().isNotEmpty) 'tn': note.trim(),
  };

  return Uri(
    scheme: 'upi',
    host: 'pay',
    queryParameters: params,
  );
}
