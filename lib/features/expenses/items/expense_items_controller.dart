import 'package:flutter/material.dart';

import '../../../core/money/money.dart';
import '../../../core/money/quantity.dart';
import '../../receipts/receipt_models.dart';
import '../expense_models.dart';

/// One editable line. Its [key] is only used to give the fields stable widget keys.
class ItemRow {
  ItemRow(
    this.key, {
    this.serverId,
    String name = '',
    String quantity = '',
    String unitPrice = '',
    String lineTotal = '',
  }) : name = TextEditingController(text: name),
       quantity = TextEditingController(text: quantity),
       unitPrice = TextEditingController(text: unitPrice),
       lineTotal = TextEditingController(text: lineTotal);

  final int key;

  /// The saved item this row edits, or null for a new one.
  final String? serverId;
  final TextEditingController name;
  final TextEditingController quantity;
  final TextEditingController unitPrice;
  final TextEditingController lineTotal;

  String? nameError;
  String? quantityError;
  String? unitPriceError;
  String? lineTotalError;

  /// An error the server reported for this row (shown under it).
  String? serverError;

  /// A row with nothing typed in it. Blank rows are dropped when saving.
  bool get isBlank =>
      name.text.trim().isEmpty &&
      quantity.text.trim().isEmpty &&
      unitPrice.text.trim().isEmpty &&
      lineTotal.text.trim().isEmpty;

  bool get hasError =>
      nameError != null ||
      quantityError != null ||
      unitPriceError != null ||
      lineTotalError != null;

  String get signature =>
      '${serverId ?? ''}|${name.text.trim()}|${quantity.text.trim()}|${unitPrice.text.trim()}|${lineTotal.text.trim()}';

  void clearErrors() {
    nameError = null;
    quantityError = null;
    unitPriceError = null;
    lineTotalError = null;
    serverError = null;
  }

  void dispose() {
    name.dispose();
    quantity.dispose();
    unitPrice.dispose();
    lineTotal.dispose();
  }
}

/// A line whose confirmed amount differs from quantity x unit price by more than the
/// rounding tolerance. A warning for the person to look at, never an error.
class ItemMismatch {
  const ItemMismatch({
    required this.row,
    required this.calculatedPaisa,
    required this.enteredPaisa,
  });

  final ItemRow row;
  final int calculatedPaisa;
  final int enteredPaisa;
}

/// The rows being edited, their validation, and what to send to the server.
///
/// Rules: completely empty rows are dropped; every other row needs a name and an amount;
/// quantity and unit price may stay empty when genuinely unknown. The amount the person
/// confirmed is kept exactly as entered: quantity x unit price is only compared with it.
class ExpenseItemsController extends ChangeNotifier {
  ExpenseItemsController._(this._rows, this._nextKey) {
    _initial = _rows.map((r) => r.signature).toList();
  }

  factory ExpenseItemsController.empty() => ExpenseItemsController._([], 0);

  /// Rows for items that are already saved.
  factory ExpenseItemsController.fromExpenseItems(List<ExpenseItem> items) {
    final rows = <ItemRow>[
      for (var i = 0; i < items.length; i++)
        ItemRow(
          i,
          serverId: items[i].id,
          name: items[i].name,
          quantity: items[i].quantityMilli == null
              ? ''
              : quantityMilliToText(items[i].quantityMilli!),
          unitPrice: items[i].unitPricePaisa == null
              ? ''
              : paisaToInputText(items[i].unitPricePaisa!),
          lineTotal: paisaToInputText(items[i].lineTotalPaisa),
        ),
    ];
    return ExpenseItemsController._(rows, rows.length);
  }

  /// Rows for the items read from a receipt. Nothing is invented: what could not be read
  /// is left as printed (for the person to correct) or empty.
  factory ExpenseItemsController.fromReceipt(List<ReceiptLineItem> items) {
    String amount(ReceiptAmount a) =>
        a.paisa != null ? paisaToInputText(a.paisa!) : (a.text ?? '');

    String quantity(String? text) {
      if (text == null) return '';
      final milli = parseQuantityMilli(text);
      return milli == null ? text : quantityMilliToText(milli);
    }

    final rows = <ItemRow>[
      for (var i = 0; i < items.length; i++)
        ItemRow(
          i,
          name: items[i].description ?? '',
          quantity: quantity(items[i].quantityText),
          unitPrice: amount(items[i].unitPrice),
          lineTotal: amount(items[i].lineTotal),
        ),
    ];
    return ExpenseItemsController._(rows, rows.length);
  }

  final List<ItemRow> _rows;
  int _nextKey;
  late final List<String> _initial;
  List<ItemRow> _submitted = const [];

  List<ItemRow> get rows => List.unmodifiable(_rows);

  /// True when the rows differ from what they were when this controller was made.
  bool get isDirty {
    final now = _rows.map((r) => r.signature).toList();
    if (now.length != _initial.length) return true;
    for (var i = 0; i < now.length; i++) {
      if (now[i] != _initial[i]) return true;
    }
    return false;
  }

  bool get canAddMore => _rows.length < maxExpenseItems;

  void addRow() {
    if (!canAddMore) return;
    _rows.add(ItemRow(_nextKey++));
    notifyListeners();
  }

  void removeRow(ItemRow row) {
    if (!_rows.remove(row)) return;
    notifyListeners();
    // Dispose after the frame that stops using the controllers.
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
  }

  /// Call when the text of a row changed (clears its errors and refreshes the totals).
  void edited(ItemRow row) {
    row.clearErrors();
    notifyListeners();
  }

  /// Sets a row's amount to the calculated one. Only ever done when the person asks.
  void useCalculatedTotal(ItemRow row) {
    final mismatch = mismatchOf(row);
    if (mismatch == null) return;
    row.lineTotal.text = paisaToInputText(mismatch.calculatedPaisa);
    edited(row);
  }

  /// The rows that will be saved: everything except completely empty rows.
  List<ItemRow> get _kept => _rows.where((r) => !r.isBlank).toList();

  /// Sum of the amounts that can be read, or null when there are none. Integer paisa.
  int? get totalPaisa {
    int? sum;
    for (final row in _kept) {
      final paisa = _amount(row.lineTotal.text);
      if (paisa != null) sum = (sum ?? 0) + paisa;
    }
    return sum;
  }

  /// True when there is at least one item and EVERY item has an amount that can be read.
  /// [totalPaisa] adds up only the amounts it can read, so while this is false that sum is
  /// partial and must not be offered as a total (an unreadable or missing amount would
  /// silently be counted as zero).
  bool get totalIsComplete {
    final kept = _kept;
    if (kept.isEmpty) return false;
    return kept.every((row) => _amount(row.lineTotal.text) != null);
  }

  static int? _amount(String text) =>
      text.trim().isEmpty ? null : parseRupeesToPaisa(text);

  ItemMismatch? mismatchOf(ItemRow row) {
    final milli = parseQuantityMilli(row.quantity.text);
    final unit = _amount(row.unitPrice.text);
    final total = _amount(row.lineTotal.text);
    if (milli == null || unit == null || total == null) return null;
    if (unit > maxPaisa || total > maxPaisa) return null;
    final calculated = calculatedLineTotalPaisa(unit, milli);
    if (lineTotalMatches(calculated, total)) return null;
    return ItemMismatch(
      row: row,
      calculatedPaisa: calculated,
      enteredPaisa: total,
    );
  }

  /// Every kept row whose amount differs from quantity x unit price.
  List<ItemMismatch> get mismatches => [
    for (final row in _kept)
      if (mismatchOf(row) case final m?) m,
  ];

  /// Checks every kept row and records the messages on the rows. Returns true when all
  /// are fine (completely empty rows are ignored).
  bool validate() {
    var ok = true;
    for (final row in _rows) {
      row.clearErrors();
      if (row.isBlank) continue;

      final name = row.name.text.trim();
      if (name.isEmpty) {
        row.nameError = 'Give this item a name';
      } else if (name.length > maxItemNameLength) {
        row.nameError = 'The name is too long';
      }

      if (row.quantity.text.trim().isNotEmpty &&
          parseQuantityMilli(row.quantity.text) == null) {
        row.quantityError = 'Enter a quantity like 2 or 1.5';
      }

      row.unitPriceError = _amountError(row.unitPrice.text, required: false);
      row.lineTotalError = _amountError(row.lineTotal.text, required: true);

      if (row.hasError) ok = false;
    }
    if (_kept.length > maxExpenseItems) ok = false;
    notifyListeners();
    return ok;
  }

  static String? _amountError(String text, {required bool required}) {
    if (text.trim().isEmpty)
      return required ? 'Enter the amount for this item' : null;
    final paisa = parseRupeesToPaisa(text);
    if (paisa == null) return 'Enter an amount like 100.00';
    if (paisa > maxPaisa) return 'The amount is too large';
    return null;
  }

  /// What to send. Call only after [validate] returned true. Remembers which row each
  /// position came from, so a server error for `items.2` can be shown on the right row.
  List<ExpenseItemInput> toInputs() {
    _submitted = _kept;
    return [
      for (final row in _submitted)
        ExpenseItemInput(
          id: row.serverId,
          name: row.name.text.trim(),
          quantityMilli: parseQuantityMilli(row.quantity.text),
          unitPricePaisa: _amount(row.unitPrice.text),
          lineTotalPaisa: _amount(row.lineTotal.text)!,
        ),
    ];
  }

  /// Puts the server's messages for `items.N.field` on the rows that were sent. Returns
  /// true when at least one was placed on a row.
  bool applyServerErrors(Map<String, String> errors) {
    var placed = false;
    errors.forEach((key, message) {
      final match = RegExp(r'^items\.(\d+)\.(\w+)$').firstMatch(key);
      if (match == null) return;
      final index = int.parse(match.group(1)!);
      if (index >= _submitted.length) return;
      final row = _submitted[index];
      switch (match.group(2)) {
        case 'name':
          row.nameError = message;
        case 'quantity_milli':
          row.quantityError = message;
        case 'unit_price_paisa':
          row.unitPriceError = message;
        case 'line_total_paisa':
          row.lineTotalError = message;
        default:
          row.serverError = message;
      }
      placed = true;
    });
    if (placed) notifyListeners();
    return placed;
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }
}
