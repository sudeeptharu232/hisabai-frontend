import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/features/expenses/expense_models.dart';
import 'package:hisabai/features/expenses/items/expense_items_controller.dart';
import 'package:hisabai/features/receipts/receipt_models.dart';

ExpenseItem _saved(
  String id,
  String name, {
  int? qty,
  int? unit,
  int total = 1000,
}) => ExpenseItem(
  id: id,
  name: name,
  quantityMilli: qty,
  unitPricePaisa: unit,
  lineTotalPaisa: total,
);

/// Fills in a row the way a person would.
void _fill(
  ItemRow row, {
  String name = '',
  String qty = '',
  String unit = '',
  String total = '',
}) {
  row.name.text = name;
  row.quantity.text = qty;
  row.unitPrice.text = unit;
  row.lineTotal.text = total;
}

void main() {
  // removeRow() schedules the disposal of the row's text controllers for after the frame.
  TestWidgetsFlutterBinding.ensureInitialized();

  late ExpenseItemsController controller;

  tearDown(() => controller.dispose());

  group('starting rows', () {
    test('saved items become rows with their ids and readable text', () {
      controller = ExpenseItemsController.fromExpenseItems([
        _saved('i1', 'Rice 5kg', qty: 1500, unit: 125000, total: 187500),
        _saved('i2', 'Salt', total: 4000),
      ]);

      expect(controller.rows, hasLength(2));
      expect(controller.rows[0].serverId, 'i1');
      expect(controller.rows[0].name.text, 'Rice 5kg');
      expect(controller.rows[0].quantity.text, '1.5');
      expect(controller.rows[0].unitPrice.text, '1250.00');
      expect(controller.rows[0].lineTotal.text, '1875.00');
      expect(controller.rows[1].quantity.text, '');
      expect(controller.rows[1].unitPrice.text, '');
      expect(controller.isDirty, isFalse);
    });

    test('receipt items keep what was read and invent nothing', () {
      controller = ExpenseItemsController.fromReceipt(const [
        ReceiptLineItem(
          description: 'Rice 5kg',
          quantityText: '2',
          unitPrice: ReceiptAmount(text: '1,250.00', paisa: 125000),
          lineTotal: ReceiptAmount(text: '2,500.00', paisa: 250000),
        ),
        ReceiptLineItem(lineTotal: ReceiptAmount(text: '360.00', paisa: 36000)),
        ReceiptLineItem(
          description: 'Odd row',
          quantityText: 'two',
          lineTotal: ReceiptAmount(text: '1O0', paisa: null),
        ),
      ]);

      expect(controller.rows[0].quantity.text, '2');
      expect(controller.rows[0].unitPrice.text, '1250.00');
      expect(controller.rows[0].lineTotal.text, '2500.00');
      expect(controller.rows[0].serverId, isNull);
      expect(
        controller.rows[1].name.text,
        '',
        reason: 'a missing name stays missing',
      );
      expect(controller.rows[1].quantity.text, '');
      expect(
        controller.rows[2].quantity.text,
        'two',
        reason: 'unreadable text is left for the person to fix',
      );
      expect(controller.rows[2].lineTotal.text, '1O0');
    });

    test('an empty controller has no rows and no total', () {
      controller = ExpenseItemsController.empty();

      expect(controller.rows, isEmpty);
      expect(controller.totalPaisa, isNull);
      expect(controller.validate(), isTrue);
      expect(controller.toInputs(), isEmpty);
    });
  });

  group('blank rows', () {
    test('completely empty rows are dropped and never validated', () {
      controller = ExpenseItemsController.empty()
        ..addRow()
        ..addRow()
        ..addRow();
      _fill(controller.rows[1], name: 'Rice', total: '100');

      expect(controller.validate(), isTrue);
      final inputs = controller.toInputs();

      expect(inputs, hasLength(1));
      expect(inputs.single.name, 'Rice');
      expect(controller.rows[0].hasError, isFalse);
    });

    test('a row with only spaces counts as empty', () {
      controller = ExpenseItemsController.empty()..addRow();
      _fill(controller.rows[0], name: '   ', qty: ' ', unit: '  ', total: ' ');

      expect(controller.rows[0].isBlank, isTrue);
      expect(controller.validate(), isTrue);
      expect(controller.toInputs(), isEmpty);
    });
  });

  group('partially filled rows', () {
    setUp(() => controller = ExpenseItemsController.empty()..addRow());

    test('a name without an amount is refused', () {
      _fill(controller.rows[0], name: 'Rice');

      expect(controller.validate(), isFalse);
      expect(
        controller.rows[0].lineTotalError,
        'Enter the amount for this item',
      );
      expect(controller.rows[0].nameError, isNull);
    });

    test('an amount without a name is refused', () {
      _fill(controller.rows[0], total: '100');

      expect(controller.validate(), isFalse);
      expect(controller.rows[0].nameError, 'Give this item a name');
    });

    test(
      'a quantity or unit price alone is refused (name and amount are required)',
      () {
        _fill(controller.rows[0], qty: '2');
        expect(controller.validate(), isFalse);
        expect(controller.rows[0].nameError, isNotNull);
        expect(controller.rows[0].lineTotalError, isNotNull);
      },
    );

    test('quantity and unit price may stay empty when they are not known', () {
      _fill(controller.rows[0], name: 'Salt', total: '40');

      expect(controller.validate(), isTrue);
      final input = controller.toInputs().single;
      expect(input.quantityMilli, isNull);
      expect(input.unitPricePaisa, isNull);
      expect(input.lineTotalPaisa, 4000);
    });

    test('a zero amount is allowed (a free item)', () {
      _fill(controller.rows[0], name: 'Free sample', total: '0');

      expect(controller.validate(), isTrue);
      expect(controller.toInputs().single.lineTotalPaisa, 0);
    });

    test('invalid amounts and quantities are refused with a message', () {
      _fill(
        controller.rows[0],
        name: 'Rice',
        qty: '1.5555',
        unit: '12.345',
        total: 'abc',
      );

      expect(controller.validate(), isFalse);
      expect(
        controller.rows[0].quantityError,
        'Enter a quantity like 2 or 1.5',
      );
      expect(controller.rows[0].unitPriceError, 'Enter an amount like 100.00');
      expect(controller.rows[0].lineTotalError, 'Enter an amount like 100.00');
    });

    test('a quantity of zero or below is refused', () {
      for (final bad in ['0', '-1', '0.000']) {
        _fill(controller.rows[0], name: 'Rice', qty: bad, total: '10');
        expect(controller.validate(), isFalse, reason: bad);
        expect(controller.rows[0].quantityError, isNotNull);
      }
    });

    test('an amount above the maximum is refused', () {
      _fill(controller.rows[0], name: 'Rice', total: '100000001');

      expect(controller.validate(), isFalse);
      expect(controller.rows[0].lineTotalError, 'The amount is too large');
    });

    test(
      'a name longer than 200 characters is refused; exactly 200 is fine',
      () {
        _fill(controller.rows[0], name: 'a' * 201, total: '1');
        expect(controller.validate(), isFalse);
        expect(controller.rows[0].nameError, 'The name is too long');

        _fill(controller.rows[0], name: 'a' * 200, total: '1');
        expect(controller.validate(), isTrue);
      },
    );

    test('all the problems are reported at once, on every row', () {
      controller.addRow();
      _fill(controller.rows[0], name: 'Rice');
      _fill(controller.rows[1], total: '5');

      expect(controller.validate(), isFalse);
      expect(controller.rows[0].lineTotalError, isNotNull);
      expect(controller.rows[1].nameError, isNotNull);
    });

    test('editing a row clears its messages', () {
      _fill(controller.rows[0], name: 'Rice');
      controller.validate();
      expect(controller.rows[0].hasError, isTrue);

      controller.edited(controller.rows[0]);

      expect(controller.rows[0].hasError, isFalse);
    });
  });

  group('the number of rows', () {
    test('at most 100 can be added', () {
      controller = ExpenseItemsController.empty();
      for (var i = 0; i < 120; i++) {
        controller.addRow();
      }

      expect(controller.rows, hasLength(100));
      expect(controller.canAddMore, isFalse);
    });

    test('removing a row makes room again', () {
      controller = ExpenseItemsController.empty()
        ..addRow()
        ..addRow();

      controller.removeRow(controller.rows.first);

      expect(controller.rows, hasLength(1));
    });
  });

  group('totals and the quantity x price comparison', () {
    test(
      'the items total is the sum of the readable amounts, in integer paisa',
      () {
        controller = ExpenseItemsController.empty()
          ..addRow()
          ..addRow()
          ..addRow();
        _fill(controller.rows[0], name: 'A', total: '1250.50');
        _fill(controller.rows[1], name: 'B', total: '360');
        _fill(controller.rows[2], name: 'C', total: 'oops');

        expect(controller.totalPaisa, 125050 + 36000);
      },
    );

    test('a matching row has no mismatch', () {
      controller = ExpenseItemsController.empty()..addRow();
      _fill(
        controller.rows[0],
        name: 'Rice',
        qty: '2',
        unit: '1250',
        total: '2500',
      );

      expect(controller.mismatches, isEmpty);
      expect(controller.mismatchOf(controller.rows[0]), isNull);
    });

    test(
      'a different amount is reported with both numbers, and is NOT an error',
      () {
        controller = ExpenseItemsController.empty()..addRow();
        _fill(
          controller.rows[0],
          name: 'Sugar',
          qty: '3',
          unit: '100',
          total: '250',
        );

        expect(
          controller.validate(),
          isTrue,
          reason: 'a mismatch is a warning, never a refusal',
        );
        final mismatch = controller.mismatches.single;
        expect(mismatch.calculatedPaisa, 30000);
        expect(mismatch.enteredPaisa, 25000);
        expect(
          controller.toInputs().single.lineTotalPaisa,
          25000,
          reason: 'the entered amount is kept',
        );
      },
    );

    test('the tolerance is exactly NPR 1.00', () {
      controller = ExpenseItemsController.empty()..addRow();
      _fill(controller.rows[0], name: 'X', qty: '3', unit: '100', total: '301');
      expect(controller.mismatches, isEmpty);

      _fill(
        controller.rows[0],
        name: 'X',
        qty: '3',
        unit: '100',
        total: '301.01',
      );
      expect(controller.mismatches, hasLength(1));
    });

    test('without a quantity or a unit price there is nothing to compare', () {
      controller = ExpenseItemsController.empty()..addRow();
      _fill(controller.rows[0], name: 'X', unit: '100', total: '999');
      expect(controller.mismatches, isEmpty);

      _fill(controller.rows[0], name: 'X', qty: '3', total: '999');
      expect(controller.mismatches, isEmpty);
    });

    test(
      '"use the calculated amount" only happens when asked, and only then',
      () {
        controller = ExpenseItemsController.empty()..addRow();
        _fill(
          controller.rows[0],
          name: 'Sugar',
          qty: '3',
          unit: '100',
          total: '250',
        );
        expect(
          controller.rows[0].lineTotal.text,
          '250',
          reason: 'never changed silently',
        );

        controller.useCalculatedTotal(controller.rows[0]);

        expect(controller.rows[0].lineTotal.text, '300.00');
        expect(controller.mismatches, isEmpty);
      },
    );

    test('rounding is half up, like the server', () {
      controller = ExpenseItemsController.empty()..addRow();
      _fill(
        controller.rows[0],
        name: 'X',
        qty: '1.5',
        unit: '9.99',
        total: '14.99',
      );

      // 9.99 x 1.5 = 14.985 -> 14.99 (1499 paisa), so it matches exactly.
      expect(controller.mismatches, isEmpty);
    });
  });

  group('what is sent', () {
    test(
      'existing items keep their ids, new ones have none, order is the screen order',
      () {
        controller = ExpenseItemsController.fromExpenseItems([
          _saved('i1', 'First', total: 100),
          _saved('i2', 'Second', total: 200),
        ])..addRow();
        _fill(controller.rows[2], name: 'Third', total: '3');

        expect(controller.validate(), isTrue);
        final inputs = controller.toInputs();

        expect(inputs.map((i) => i.id), ['i1', 'i2', null]);
        expect(inputs.map((i) => i.name), ['First', 'Second', 'Third']);
        expect(inputs.map((i) => i.lineTotalPaisa), [100, 200, 300]);
      },
    );

    test(
      'a removed saved item is simply not in the list (so the server removes it)',
      () {
        controller = ExpenseItemsController.fromExpenseItems([
          _saved('i1', 'First'),
          _saved('i2', 'Second'),
        ]);

        controller.removeRow(controller.rows.first);
        controller.validate();

        expect(controller.toInputs().map((i) => i.id), ['i2']);
      },
    );

    test('names are trimmed and amounts become integer paisa', () {
      controller = ExpenseItemsController.empty()..addRow();
      _fill(
        controller.rows[0],
        name: '  Rice 5kg  ',
        qty: ' 2.5 ',
        unit: '1,250.50',
        total: '3,126.25',
      );

      controller.validate();
      final input = controller.toInputs().single;

      expect(input.name, 'Rice 5kg');
      expect(input.quantityMilli, 2500);
      expect(input.unitPricePaisa, 125050);
      expect(input.lineTotalPaisa, 312625);
    });
  });

  group('unsaved changes', () {
    test('untouched rows are not dirty', () {
      controller = ExpenseItemsController.fromExpenseItems([
        _saved('i1', 'Rice'),
      ]);

      expect(controller.isDirty, isFalse);
    });

    test('typing, adding or removing makes it dirty', () {
      controller = ExpenseItemsController.fromExpenseItems([
        _saved('i1', 'Rice'),
        _saved('i2', 'Salt'),
      ]);

      controller.rows[0].name.text = 'Rice 10kg';
      expect(controller.isDirty, isTrue);

      controller.rows[0].name.text = 'Rice';
      expect(
        controller.isDirty,
        isFalse,
        reason: 'putting it back is not a change',
      );

      controller.addRow();
      expect(controller.isDirty, isTrue);
    });

    test('removing a row is a change', () {
      controller = ExpenseItemsController.fromExpenseItems([
        _saved('i1', 'Rice'),
      ]);

      controller.removeRow(controller.rows.first);

      expect(controller.isDirty, isTrue);
    });
  });

  group('server messages', () {
    test(
      'a message for items.N.field lands on the row that was sent at position N',
      () {
        controller = ExpenseItemsController.empty()
          ..addRow()
          ..addRow()
          ..addRow();
        _fill(controller.rows[0], name: 'Kept', total: '1');
        // rows[1] stays blank and is not sent, so position 1 is the THIRD row
        _fill(controller.rows[2], name: 'Refused', total: '2');
        controller.validate();
        controller.toInputs();

        final placed = controller.applyServerErrors({
          'items.1.name': 'This item name is not accepted.',
          'items.0.line_total_paisa': 'Too big.',
        });

        expect(placed, isTrue);
        expect(controller.rows[2].nameError, 'This item name is not accepted.');
        expect(controller.rows[0].lineTotalError, 'Too big.');
        expect(controller.rows[1].hasError, isFalse);
      },
    );

    test('messages that are not about a row are not placed on one', () {
      controller = ExpenseItemsController.empty()..addRow();
      _fill(controller.rows[0], name: 'A', total: '1');
      controller.validate();
      controller.toInputs();

      expect(
        controller.applyServerErrors({
          'items': 'Too many items.',
          'merchant_name': 'x',
        }),
        isFalse,
      );
      expect(controller.rows[0].hasError, isFalse);
    });

    test(
      'an unknown field or an out-of-range position is shown or ignored safely',
      () {
        controller = ExpenseItemsController.empty()..addRow();
        _fill(controller.rows[0], name: 'A', total: '1');
        controller.validate();
        controller.toInputs();

        controller.applyServerErrors({
          'items.0.id': 'This item does not belong to this expense.',
          'items.9.name': 'x',
        });

        expect(
          controller.rows[0].serverError,
          'This item does not belong to this expense.',
        );
      },
    );
  });
}
