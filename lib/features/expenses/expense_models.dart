import '../../core/api/api_exception.dart';

class ExpenseCategory {
  const ExpenseCategory({
    required this.id,
    required this.name,
    required this.isSystem,
    this.slug,
  });

  factory ExpenseCategory.fromJson(Map<String, dynamic> json) {
    return ExpenseCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      slug: json['slug'] as String?,
      isSystem: json['is_system'] as bool,
    );
  }

  final String id;
  final String name;
  final String? slug;
  final bool isSystem;
}

/// How the date printed on the bill was written, as chosen by the user.
/// The app never converts between calendars; `expenseDate` is always the AD date
/// the user confirmed.
enum PrintedCalendar {
  unknown('unknown', 'Not sure'),
  ad('AD', 'AD (Gregorian)'),
  bs('BS', 'BS (Bikram Sambat)');

  const PrintedCalendar(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PrintedCalendar fromApi(String value) {
    return PrintedCalendar.values.firstWhere(
      (c) => c.apiValue == value,
      orElse: () => PrintedCalendar.unknown,
    );
  }
}

/// Formats a date as `YYYY-MM-DD`, the API's date format.
String formatApiDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

class Expense {
  const Expense({
    required this.id,
    required this.merchantName,
    required this.amountPaisa,
    required this.currency,
    required this.category,
    required this.expenseDate,
    required this.originalCalendar,
    this.createdBy,
    this.subtotalPaisa,
    this.taxPaisa,
    this.originalDateText,
    this.notes,
    this.items = const [],
    this.itemsLoaded = false,
    this.itemsTotalPaisa,
    this.purchaseId,
  });

  factory Expense.fromJson(Map<String, dynamic> json) {
    final categoryJson = json['category'];
    if (categoryJson is! Map<String, dynamic>) {
      throw const UnexpectedResponseException(
        'The server sent an expense without a category.',
      );
    }
    return Expense(
      id: json['id'] as String,
      createdBy: json['created_by'] as int?,
      merchantName: json['merchant_name'] as String,
      amountPaisa: json['amount_paisa'] as int,
      currency: json['currency'] as String,
      subtotalPaisa: json['subtotal_paisa'] as int?,
      taxPaisa: json['tax_paisa'] as int?,
      category: ExpenseCategory.fromJson(categoryJson),
      expenseDate: DateTime.parse(json['expense_date'] as String),
      originalDateText: json['original_date_text'] as String?,
      originalCalendar: PrintedCalendar.fromApi(
        json['original_calendar'] as String,
      ),
      notes: json['notes'] as String?,
      // The list endpoint has no `items` key at all; show/create/update always do.
      items: _parseItems(json['items']),
      itemsLoaded: json['items'] is List,
      itemsTotalPaisa: json['items_total_paisa'] as int?,
      // Present (not null) when a purchase created this expense. Read leniently: an unexpected
      // type must still count as "linked", never silently as "not linked".
      purchaseId: json['purchase_id']?.toString(),
    );
  }

  static List<ExpenseItem> _parseItems(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map<String, dynamic>) ExpenseItem.fromJson(item),
    ];
  }

  final String id;
  final int? createdBy;
  final String merchantName;
  final int amountPaisa;
  final String currency;
  final int? subtotalPaisa;
  final int? taxPaisa;
  final ExpenseCategory category;
  final DateTime expenseDate;
  final String? originalDateText;
  final PrintedCalendar originalCalendar;
  final String? notes;

  /// The saved items, in receipt order. Empty for an expense without items AND for an
  /// expense that came from the list: check [itemsLoaded] before saying "no items".
  final List<ExpenseItem> items;

  /// True when this expense came from a response that included its items (not the list).
  final bool itemsLoaded;

  /// The SUM of the confirmed line totals (null when there are none). Information only:
  /// it does not have to equal [amountPaisa].
  final int? itemsTotalPaisa;

  /// The purchase that created this expense, or null for an ordinary expense.
  final String? purchaseId;

  /// A purchase's expense is managed through the purchase, not edited or deleted on its own.
  /// The server enforces this too; the app just does not offer the actions.
  bool get isPurchaseLinked => purchaseId != null;
}

/// One saved line of an expense. Money is integer paisa, quantity integer thousandths.
class ExpenseItem {
  const ExpenseItem({
    required this.id,
    required this.name,
    required this.lineTotalPaisa,
    this.position = 0,
    this.quantityMilli,
    this.unitPricePaisa,
    this.calculatedLineTotalPaisa,
    this.lineTotalMatches,
  });

  factory ExpenseItem.fromJson(Map<String, dynamic> json) {
    return ExpenseItem(
      id: json['id'] as String,
      position: (json['position'] as int?) ?? 0,
      name: json['name'] as String,
      quantityMilli: json['quantity_milli'] as int?,
      unitPricePaisa: json['unit_price_paisa'] as int?,
      lineTotalPaisa: json['line_total_paisa'] as int,
      calculatedLineTotalPaisa: json['calculated_line_total_paisa'] as int?,
      lineTotalMatches: json['line_total_matches'] as bool?,
    );
  }

  final String id;
  final int position;
  final String name;
  final int? quantityMilli;
  final int? unitPricePaisa;

  /// The amount the person confirmed. Never recomputed.
  final int lineTotalPaisa;

  /// Quantity x unit price, when both are known. A comparison only.
  final int? calculatedLineTotalPaisa;

  /// False means the confirmed total differs from quantity x unit price by more than the
  /// rounding tolerance. Null when it cannot be compared.
  final bool? lineTotalMatches;
}

/// An item as it is sent to the server. [id] is set for an item that already exists
/// (it is updated); an item without one is created. Items missing from the list that is
/// sent are removed.
class ExpenseItemInput {
  const ExpenseItemInput({
    required this.name,
    required this.lineTotalPaisa,
    this.id,
    this.quantityMilli,
    this.unitPricePaisa,
  });

  final String? id;
  final String name;
  final int? quantityMilli;
  final int? unitPricePaisa;
  final int lineTotalPaisa;

  Map<String, Object?> toJson() => {
    if (id != null) 'id': id,
    'name': name,
    'quantity_milli': quantityMilli,
    'unit_price_paisa': unitPricePaisa,
    'line_total_paisa': lineTotalPaisa,
  };
}

class ExpensePage {
  const ExpensePage({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  final List<Expense> items;
  final int currentPage;
  final int lastPage;
  final int total;

  bool get hasMore => currentPage < lastPage;
}

/// What the form submits. Optional fields that are null are sent as null, which
/// clears them on the server when editing.
class ExpenseInput {
  const ExpenseInput({
    required this.merchantName,
    required this.amountPaisa,
    required this.categoryId,
    required this.expenseDate,
    required this.originalCalendar,
    this.originalDateText,
    this.subtotalPaisa,
    this.taxPaisa,
    this.notes,
    this.items,
  });

  final String merchantName;
  final int amountPaisa;
  final String categoryId;
  final DateTime expenseDate;
  final PrintedCalendar originalCalendar;
  final String? originalDateText;
  final int? subtotalPaisa;
  final int? taxPaisa;
  final String? notes;

  /// NULL (the default) means "do not touch the items": the `items` key is not sent at all,
  /// so editing ordinary expense fields can never remove saved items. A list replaces the
  /// whole collection on the server (an empty list removes every item).
  final List<ExpenseItemInput>? items;

  Map<String, Object?> toJson() => {
    'merchant_name': merchantName.trim(),
    'amount_paisa': amountPaisa,
    'category_id': categoryId,
    'expense_date': formatApiDate(expenseDate),
    'original_calendar': originalCalendar.apiValue,
    'original_date_text': _blankToNull(originalDateText),
    'subtotal_paisa': subtotalPaisa,
    'tax_paisa': taxPaisa,
    'notes': _blankToNull(notes),
    if (items != null) 'items': [for (final item in items!) item.toJson()],
  };

  static String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
