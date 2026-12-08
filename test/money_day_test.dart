import 'package:dd_guard/domain/day.dart';
import 'package:dd_guard/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatMoney', () {
    test('rupees use Indian grouping', () {
      expect(formatMoney(12345650, Currency.inr), '₹1,23,456.50');
      expect(formatMoney(100000000, Currency.inr), '₹10,00,000');
      expect(formatMoney(99900, Currency.inr), '₹999');
    });

    test('pesos and dollars use western grouping', () {
      expect(formatMoney(12345650, Currency.php), '₱123,456.50');
      expect(formatMoney(150000, Currency.usd), 'US\$1,500');
      expect(formatMoney(5, Currency.usd), 'US\$0.05');
    });

    test('negative amounts', () {
      expect(formatMoney(-150000, Currency.php), '-₱1,500');
      expect(plainAmount(-5), '-0.05');
      expect(plainAmount(123456), '1234.56');
    });
  });

  group('parseMoney', () {
    test('accepts what people type', () {
      expect(parseMoney('1500'), 150000);
      expect(parseMoney('1,500'), 150000);
      expect(parseMoney(' 1,500.5 '), 150050);
      expect(parseMoney('0.05'), 5);
      expect(parseMoney('12,34,567.89'), 123456789);
    });

    test('rejects anything ambiguous', () {
      for (final bad in ['', 'abc', '-5', '1.234', '1.2.3', '1e3', '₹100']) {
        expect(parseMoney(bad), isNull, reason: bad);
      }
    });

    test('rejects absurd amounts', () {
      expect(parseMoney('1000000001'), isNull);
      expect(parseMoney('1000000000'), maxAmountMinor);
    });
  });

  group('Day', () {
    test('parses strictly', () {
      expect(Day.tryParse('2026-12-08'), Day(2026, 12, 8));
      expect(Day.tryParse('2026-02-30'), isNull);
      expect(Day.tryParse('2026-13-01'), isNull);
      expect(Day.tryParse('8/12/2026'), isNull);
      expect(Day.tryParse(null), isNull);
      expect(Day.tryParse('2028-02-29'), Day(2028, 2, 29));
    });

    test('arithmetic and labels', () {
      final d = Day(2026, 12, 8);
      expect(d.weekday, DateTime.tuesday);
      expect(d.label(), 'Tue 8 Dec 2026');
      expect(d.shortLabel(), '8 Dec');
      expect(d.toCompact(), '20261208');
      expect(d.addDays(30), Day(2027, 1, 7));
      expect(d.daysUntil(Day(2027, 1, 7)), 30);
      expect(Day(2027, 1, 7).daysUntil(d), -30);
      expect(Day(2026, 3, 1).addDays(-1), Day(2026, 2, 28));
    });

    test('a local DateTime late at night is still that calendar date', () {
      expect(Day.of(DateTime(2026, 12, 8, 23, 59)), Day(2026, 12, 8));
    });
  });
}
