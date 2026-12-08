import 'package:flutter_test/flutter_test.dart';
import 'package:goasplit/core/utils/money.dart';
import 'package:goasplit/core/utils/upi.dart';

void main() {
  group('Money utilities', () {
    test('formats INR lakh/crore grouping accurately', () {
      expect(formatMinor(12345600, currency: 'INR'), '₹1,23,456.00');
      expect(formatMinor(-50000, currency: 'INR', showSign: true), '-₹500.00');
      expect(formatMinor(50000, currency: 'INR', showSign: true), '+₹500.00');
    });

    test('parses amounts across 0, 2, and 3 decimal currencies', () {
      expect(parseAmountToMinor('1,250.50', currency: 'INR'), 125050);
      expect(parseAmountToMinor('500', currency: 'JPY'), 500);
      expect(parseAmountToMinor('1.234', currency: 'KWD'), 1234);
    });

    test('converts cross-currency amounts using scaled rate', () {
      // 10 USD -> INR at 83.5 INR/USD
      final converted = convertToBase(
        amountMinor: 1000,
        fromCurrency: 'USD',
        toCurrency: 'INR',
        exchangeRateScaled: 83500000000,
      );
      expect(converted, 83500);
    });
  });

  group('UPI utilities', () {
    test('validates UPI IDs and constructs payment URI', () {
      expect(isValidUpiId('ritik@oksbi'), isTrue);
      expect(isValidUpiId('bad-upi'), isFalse);

      final uri = buildUpiPaymentUri(
        upiId: 'ritik@oksbi',
        payeeName: 'Ritik',
        amountMinor: 250000,
        note: 'Goa Dinner',
      );
      expect(uri, isNotNull);
      expect(uri!.scheme, 'upi');
      expect(uri.queryParameters['pa'], 'ritik@oksbi');
      expect(uri.queryParameters['am'], '2500.00');
    });
  });
}
