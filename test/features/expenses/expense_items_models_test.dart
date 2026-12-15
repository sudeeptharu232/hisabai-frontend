import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/features/expenses/expense_models.dart';

Map<String, Object?> _expenseJson({Map<String, Object?> extra = const {}}) => {
  'id': 'exp-1',
  'business_id': 'b1',
  'created_by': 1,
  'merchant_name': 'Himal Traders',
  'amount_paisa': 316400,
  'currency': 'NPR',
  'subtotal_paisa': 280000,
  'tax_paisa': 36400,
  'category': {
    'id': 'cat-inv',
    'name': 'Inventory',
    'slug': 'inventory_supplies',
    'is_system': true,
  },
  'category_id': 'cat-inv',
  'expense_date': '2026-10-27',
  'original_date_text': '2026-10-27',
  'original_calendar': 'AD',
  'notes': null,
  'created_at': '2026-10-27T00:00:00+00:00',
  'updated_at': '2026-10-27T00:00:00+00:00',
  ...extra,
};

Map<String, Object?> _item(
  String id,
  String name, {
  int? qty,
  int? unit,
  int total = 1000,
  int position = 0,
  int? calc,
  bool? matches,
}) => {
  'id': id,
  'position': position,
  'name': name,
  'quantity_milli': qty,
  'unit_price_paisa': unit,
  'line_total_paisa': total,
  'calculated_line_total_paisa': calc,
  'line_total_matches': matches,
};

void main() {
  group('Expense.fromJson and items', () {
    test('parses the saved items, the total and the comparison flags', () {
      final expense = Expense.fromJson(
        _expenseJson(
          extra: {
            'items': [
              _item(
                'i1',
                'Rice 5kg',
                qty: 2000,
                unit: 125000,
                total: 250000,
                calc: 250000,
                matches: true,
              ),
              _item(
                'i2',
                'Sugar',
                qty: 3000,
                unit: 10000,
                total: 25000,
                position: 1,
                calc: 30000,
                matches: false,
              ),
            ],
            'items_total_paisa': 275000,
          },
        ),
      );

      expect(expense.itemsLoaded, isTrue);
      expect(expense.items, hasLength(2));
      expect(expense.items[0].name, 'Rice 5kg');
      expect(expense.items[0].quantityMilli, 2000);
      expect(expense.items[0].unitPricePaisa, 125000);
      expect(expense.items[0].lineTotalPaisa, 250000);
      expect(expense.items[0].lineTotalMatches, isTrue);
      expect(expense.items[1].lineTotalMatches, isFalse);
      expect(expense.items[1].calculatedLineTotalPaisa, 30000);
      expect(expense.items[1].position, 1);
      expect(expense.itemsTotalPaisa, 275000);
    });

    test('an expense with an empty items list is loaded and has none', () {
      final expense = Expense.fromJson(
        _expenseJson(extra: {'items': <Object?>[], 'items_total_paisa': null}),
      );

      expect(expense.itemsLoaded, isTrue);
      expect(expense.items, isEmpty);
      expect(expense.itemsTotalPaisa, isNull);
    });

    test(
      'a response without an items key (the list, or an old response) is NOT "loaded"',
      () {
        final expense = Expense.fromJson(_expenseJson());

        expect(
          expense.itemsLoaded,
          isFalse,
          reason: 'so the detail screen knows to fetch them',
        );
        expect(expense.items, isEmpty);
        expect(expense.itemsTotalPaisa, isNull);
      },
    );

    test(
      'items with only the required fields parse; the optional ones are null',
      () {
        final expense = Expense.fromJson(
          _expenseJson(
            extra: {
              'items': [_item('i1', 'Salt', total: 4000)],
            },
          ),
        );

        final item = expense.items.single;
        expect(item.quantityMilli, isNull);
        expect(item.unitPricePaisa, isNull);
        expect(item.calculatedLineTotalPaisa, isNull);
        expect(item.lineTotalMatches, isNull);
      },
    );

    test(
      'anything in `items` that is not an object is skipped, not a crash',
      () {
        final expense = Expense.fromJson(
          _expenseJson(
            extra: {
              'items': ['x', 5, null, _item('i1', 'Real', total: 100)],
            },
          ),
        );

        expect(expense.items.map((i) => i.name), ['Real']);
      },
    );

    test('items that is not a list at all is treated as absent', () {
      final expense = Expense.fromJson(_expenseJson(extra: {'items': 'oops'}));

      expect(expense.itemsLoaded, isFalse);
      expect(expense.items, isEmpty);
    });
  });

  group('ExpenseInput.toJson and items', () {
    ExpenseInput input({List<ExpenseItemInput>? items}) => ExpenseInput(
      merchantName: 'Himal Traders',
      amountPaisa: 316400,
      categoryId: 'cat-inv',
      expenseDate: DateTime(2026, 10, 27),
      originalCalendar: PrintedCalendar.unknown,
      items: items,
    );

    test(
      'by default there is NO items key, so editing ordinary fields cannot touch the items',
      () {
        expect(input().toJson().containsKey('items'), isFalse);
      },
    );

    test(
      'an empty list is sent as an empty list (it means "remove every item")',
      () {
        expect(input(items: const []).toJson()['items'], <Object?>[]);
      },
    );

    test('items are sent in order with only the fields the API knows', () {
      final json = input(
        items: const [
          ExpenseItemInput(
            name: 'Rice',
            quantityMilli: 2000,
            unitPricePaisa: 125000,
            lineTotalPaisa: 250000,
          ),
          ExpenseItemInput(id: 'i2', name: 'Salt', lineTotalPaisa: 4000),
        ],
      ).toJson();

      expect(json['items'], [
        {
          'name': 'Rice',
          'quantity_milli': 2000,
          'unit_price_paisa': 125000,
          'line_total_paisa': 250000,
        },
        {
          'id': 'i2',
          'name': 'Salt',
          'quantity_milli': null,
          'unit_price_paisa': null,
          'line_total_paisa': 4000,
        },
      ]);
    });

    test('the body is plain JSON with integers (no floats)', () {
      final text = jsonEncode(
        input(
          items: const [
            ExpenseItemInput(
              name: 'Rice',
              quantityMilli: 1500,
              unitPricePaisa: 99900,
              lineTotalPaisa: 149850,
            ),
          ],
        ).toJson(),
      );

      expect(text, contains('"quantity_milli":1500'));
      expect(text, contains('"line_total_paisa":149850'));
      expect(text, isNot(contains('.0')));
    });

    test('an id is only sent for an item that already exists', () {
      expect(
        const ExpenseItemInput(
          name: 'New',
          lineTotalPaisa: 1,
        ).toJson().containsKey('id'),
        isFalse,
      );
      expect(
        const ExpenseItemInput(
          id: 'abc',
          name: 'Old',
          lineTotalPaisa: 1,
        ).toJson()['id'],
        'abc',
      );
    });
  });
}
