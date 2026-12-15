import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/core/money/quantity.dart';

void main() {
  group('quantityMilliToText', () {
    test('trims useless zeros and keeps up to three decimals', () {
      expect(quantityMilliToText(1500), '1.5');
      expect(quantityMilliToText(2000), '2');
      expect(quantityMilliToText(1), '0.001');
      expect(quantityMilliToText(10), '0.01');
      expect(quantityMilliToText(1250), '1.25');
      expect(quantityMilliToText(1000000000), '1000000');
      expect(quantityMilliToText(999), '0.999');
    });
  });

  group('parseQuantityMilli', () {
    test('parses whole and fractional quantities exactly', () {
      expect(parseQuantityMilli('2'), 2000);
      expect(parseQuantityMilli('1.5'), 1500);
      expect(parseQuantityMilli('0.001'), 1);
      expect(parseQuantityMilli('.5'), 500);
      expect(parseQuantityMilli(' 3 '), 3000);
      expect(
        parseQuantityMilli('1,000'),
        1000000,
        reason: 'a thousands separator is ignored',
      );
      expect(parseQuantityMilli('1000000'), 1000000000);
    });

    test('reads Devanagari digits', () {
      expect(parseQuantityMilli('२'), 2000);
      expect(parseQuantityMilli('१.५'), 1500);
    });

    test(
      'refuses anything that is not a quantity above zero and within the limit',
      () {
        for (final bad in [
          null,
          '',
          ' ',
          '0',
          '0.0',
          '0.000',
          '-1',
          'abc',
          '1.2.3',
          '1.5555',
          '1e3',
          '2 kg',
          '1000001',
          '99999999',
        ]) {
          expect(parseQuantityMilli(bad), isNull, reason: '$bad');
        }
      },
    );

    test('round-trips with quantityMilliToText', () {
      for (final milli in [
        1,
        10,
        100,
        999,
        1000,
        1500,
        2750,
        123456,
        1000000000,
      ]) {
        expect(parseQuantityMilli(quantityMilliToText(milli)), milli);
      }
    });
  });

  group('calculatedLineTotalPaisa (same table as the server)', () {
    // unit price paisa, quantity milli, expected paisa: identical to ExpenseItemMathTest.
    const cases = <(int, int, int)>[
      (125000, 2000, 250000),
      (999, 1500, 1499), // 1498.5 rounds half up
      (1, 500, 1), // exactly half a paisa rounds up
      (1, 499, 0),
      (500, 1, 1),
      (100, 1, 0),
      (3333, 3000, 9999),
      (125050, 2500, 312625),
      (0, 5000, 0),
      (
        10000000000,
        1000000000,
        10000000000000000,
      ), // maximum values: no overflow
      (9999999999, 999999999, 9999999989000000),
    ];

    for (final (unit, quantity, expected) in cases) {
      test('$unit x $quantity / 1000 = $expected', () {
        expect(calculatedLineTotalPaisa(unit, quantity), expected);
      });
    }
  });

  group('lineTotalMatches', () {
    test('allows exactly NPR 1.00 either way and no more', () {
      expect(lineTotalMatches(30000, 30000), isTrue);
      expect(lineTotalMatches(30000, 30100), isTrue);
      expect(lineTotalMatches(30000, 29900), isTrue);
      expect(lineTotalMatches(30000, 30101), isFalse);
      expect(lineTotalMatches(30000, 29899), isFalse);
    });
  });

  test('the limits match the API', () {
    expect(maxQuantityMilli, 1000000000);
    expect(maxExpenseItems, 100);
    expect(maxItemNameLength, 200);
    expect(itemRoundingTolerancePaisa, 100);
  });
}
