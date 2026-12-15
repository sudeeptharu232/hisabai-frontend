/// Quantity and line-total helpers for expense items. Quantities are ALWAYS integer
/// thousandths (1500 = 1.5), like money is integer paisa: floating point is never used.
/// Mirrors the server (config/expenses.php and App\Support\ExpenseItemMath).
library;

import 'money.dart';

/// 1,000,000 units: the API's upper limit for a quantity.
const int maxQuantityMilli = 1000000000;

/// Most items one expense can have (the API refuses more).
const int maxExpenseItems = 100;

/// Longest item name the API accepts.
const int maxItemNameLength = 200;

/// Quantity x unit price may differ from the confirmed line total by this much
/// before the line is flagged (NPR 1.00, the same tolerance as everywhere else).
const int itemRoundingTolerancePaisa = roundingTolerancePaisa;

/// `1500` -> `1.5`, `2000` -> `2`, `1` -> `0.001`.
String quantityMilliToText(int milli) {
  final whole = milli ~/ 1000;
  final fraction = (milli % 1000)
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty ? '$whole' : '$whole.$fraction';
}

/// Parses what a person typed (up to three decimals) into thousandths using only
/// integer arithmetic. Returns null when the text is not a valid quantity: it must be
/// more than zero and at most [maxQuantityMilli]. ASCII or Devanagari digits.
int? parseQuantityMilli(String? input) {
  if (input == null) return null;
  final text = _digitsToAscii(
    input.trim().replaceAll(',', '').replaceAll(' ', ''),
  );
  final match = RegExp(r'^(\d{1,7})?(?:\.(\d{1,3}))?$').firstMatch(text);
  if (match == null) return null;

  final whole = match.group(1);
  final fraction = match.group(2);
  if (whole == null && fraction == null) return null;

  final milli =
      (whole == null ? 0 : int.parse(whole)) * 1000 +
      (fraction == null ? 0 : int.parse(fraction.padRight(3, '0')));
  if (milli < 1 || milli > maxQuantityMilli) return null;
  return milli;
}

/// unit price x quantity, in paisa, rounded half up. Exactly what the server computes
/// (including how the price is split so nothing can overflow).
int calculatedLineTotalPaisa(int unitPricePaisa, int quantityMilli) {
  final whole = unitPricePaisa ~/ 1000;
  final rest = unitPricePaisa % 1000;
  return whole * quantityMilli + (rest * quantityMilli + 500) ~/ 1000;
}

/// True when the confirmed total is within the rounding tolerance of the calculated one.
bool lineTotalMatches(int calculatedPaisa, int lineTotalPaisa) =>
    (calculatedPaisa - lineTotalPaisa).abs() <= itemRoundingTolerancePaisa;

String _digitsToAscii(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x0966 && rune <= 0x096F) {
      buffer.writeCharCode(0x30 + (rune - 0x0966));
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}
