import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/core/api/api_exception.dart';
import 'package:hisabai/features/expenses/expense_models.dart';

import '../../support/fake_expense_server.dart';
import '../../support/test_support.dart';

const _businessId = FakeExpenseServer.businessId;

ExpenseInput _input({
  List<ExpenseItemInput>? items,
  String merchant = 'Himal Traders',
}) => ExpenseInput(
  merchantName: merchant,
  amountPaisa: 316400,
  categoryId: 'cat-inv',
  expenseDate: DateTime(2026, 10, 27),
  originalCalendar: PrintedCalendar.ad,
  items: items,
);

void main() {
  late FakeExpenseServer server;
  late TestApp app;

  setUp(() {
    server = FakeExpenseServer();
    app = TestApp(server.handle, storedToken: FakeExpenseServer.token);
  });

  Seen lastSent(String method) => app.seen.lastWhere((s) => s.method == method);

  group('creating an expense with items', () {
    test(
      'sends the items in the same request and gets them back with their ids',
      () async {
        final saved = await app.expenseRepository.createExpense(
          _businessId,
          _input(
            items: const [
              ExpenseItemInput(
                name: 'Rice',
                quantityMilli: 2000,
                unitPricePaisa: 125000,
                lineTotalPaisa: 250000,
              ),
              ExpenseItemInput(name: 'Salt', lineTotalPaisa: 4000),
            ],
          ),
        );

        final body = jsonDecode(lastSent('POST').body) as Map<String, dynamic>;
        expect((body['items'] as List<dynamic>).length, 2);
        expect(saved.itemsLoaded, isTrue);
        expect(saved.items.map((i) => i.name), ['Rice', 'Salt']);
        expect(saved.items.every((i) => i.id.isNotEmpty), isTrue);
        expect(saved.itemsTotalPaisa, 254000);
        expect(
          app.requestKeys.where((k) => k.startsWith('POST')).length,
          1,
          reason: 'one request: expense and items together',
        );
      },
    );

    test(
      'an expense without items is created exactly as before (no items key)',
      () async {
        final saved = await app.expenseRepository.createExpense(
          _businessId,
          _input(),
        );

        expect(jsonDecode(lastSent('POST').body), isNot(contains('items')));
        expect(saved.items, isEmpty);
        expect(saved.itemsTotalPaisa, isNull);
      },
    );

    test('an Idempotency-Key header is sent only when one is given', () async {
      await app.expenseRepository.createExpense(_businessId, _input());
      await app.expenseRepository.createExpense(
        _businessId,
        _input(),
        idempotencyKey: 'abcdef0123456789abcdef0123456789',
      );

      expect(server.createIdempotencyKeys, [
        null,
        'abcdef0123456789abcdef0123456789',
      ]);
      expect(
        lastSent('POST').headers['Idempotency-Key'],
        'abcdef0123456789abcdef0123456789',
      );
      expect(
        lastSent('POST').headers['Authorization'],
        'Bearer ${FakeExpenseServer.token}',
        reason: 'authentication is untouched',
      );
    });

    test(
      'a retry with the same key and body returns the SAME expense, once',
      () async {
        const key = 'retry0123456789retry0123456789ab';
        final items = const [
          ExpenseItemInput(name: 'Rice', lineTotalPaisa: 100),
        ];

        final first = await app.expenseRepository.createExpense(
          _businessId,
          _input(items: items),
          idempotencyKey: key,
        );
        final second = await app.expenseRepository.createExpense(
          _businessId,
          _input(items: items),
          idempotencyKey: key,
        );

        expect(second.id, first.id);
        expect(server.expenses, hasLength(1));
        expect(server.itemsByExpense[first.id], hasLength(1));
      },
    );

    test(
      'the same key for a different expense is refused with its code',
      () async {
        const key = 'retry0123456789retry0123456789ab';
        await app.expenseRepository.createExpense(
          _businessId,
          _input(),
          idempotencyKey: key,
        );

        await expectLater(
          app.expenseRepository.createExpense(
            _businessId,
            _input(merchant: 'Somewhere else'),
            idempotencyKey: key,
          ),
          throwsA(
            isA<ConflictException>().having(
              (e) => e.code,
              'code',
              'idempotency_key_reused',
            ),
          ),
        );
        expect(server.expenses, hasLength(1));
      },
    );

    test(
      'a refused item is a validation error that names the row and field',
      () async {
        await expectLater(
          app.expenseRepository.createExpense(
            _businessId,
            _input(
              items: const [
                ExpenseItemInput(name: 'Fine', lineTotalPaisa: 1),
                ExpenseItemInput(name: 'REJECT-ITEM', lineTotalPaisa: 1),
              ],
            ),
          ),
          throwsA(
            isA<ValidationException>().having(
              (e) => e.fieldMessages()['items.1.name'],
              'items.1.name',
              'This item name is not accepted.',
            ),
          ),
        );
        expect(server.expenses, isEmpty, reason: 'nothing was saved');
      },
    );
  });

  group('reading an expense', () {
    test('getExpense returns the saved items', () async {
      final seeded = server.seed('Himal Traders', 316400);
      server.seedItems(seeded['id']! as String, [
        {
          'name': 'Rice',
          'quantity_milli': 2000,
          'unit_price_paisa': 125000,
          'line_total_paisa': 250000,
        },
        {'name': 'Sugar', 'line_total_paisa': 36000},
      ]);

      final expense = await app.expenseRepository.getExpense(
        _businessId,
        seeded['id']! as String,
      );

      expect(expense.itemsLoaded, isTrue);
      expect(expense.items, hasLength(2));
      expect(expense.items[0].lineTotalMatches, isTrue);
      expect(expense.itemsTotalPaisa, 286000);
    });

    test('an expense created before items existed has none', () async {
      final seeded = server.seed('Old Shop', 125050);

      final expense = await app.expenseRepository.getExpense(
        _businessId,
        seeded['id']! as String,
      );

      expect(
        expense.itemsLoaded,
        isTrue,
        reason: 'the server answered: it just has none',
      );
      expect(expense.items, isEmpty);
    });

    test(
      'the list does not carry items, so those expenses are not "loaded"',
      () async {
        final seeded = server.seed('Himal Traders', 316400);
        server.seedItems(seeded['id']! as String, [
          {'name': 'Rice', 'line_total_paisa': 100},
        ]);

        final page = await app.expenseRepository.listExpenses(_businessId);

        expect(page.items.single.itemsLoaded, isFalse);
        expect(page.items.single.items, isEmpty);
      },
    );
  });

  group('saving items of an existing expense', () {
    test('sends ONLY items: no other field of the expense', () async {
      final seeded = server.seed('Himal Traders', 316400);

      await app.expenseRepository.saveItems(
        _businessId,
        seeded['id']! as String,
        const [ExpenseItemInput(name: 'Rice', lineTotalPaisa: 250000)],
      );

      final body = jsonDecode(lastSent('PATCH').body) as Map<String, dynamic>;
      expect(body.keys.toList(), ['items']);
    });

    test(
      'replaces the whole collection: updates by id, adds, removes',
      () async {
        final seeded = server.seed('Himal Traders', 316400);
        final id = seeded['id']! as String;
        server.seedItems(id, [
          {'name': 'A', 'line_total_paisa': 100},
          {'name': 'B', 'line_total_paisa': 200},
          {'name': 'C', 'line_total_paisa': 300},
        ]);
        final before = await app.expenseRepository.getExpense(_businessId, id);

        final updated = await app.expenseRepository.saveItems(_businessId, id, [
          ExpenseItemInput(
            id: before.items[1].id,
            name: 'B renamed',
            lineTotalPaisa: 250,
          ),
          const ExpenseItemInput(name: 'New', lineTotalPaisa: 400),
        ]);

        expect(updated.items.map((i) => i.name), ['B renamed', 'New']);
        expect(
          updated.items[0].id,
          before.items[1].id,
          reason: 'an existing item keeps its id',
        );
        expect(updated.itemsTotalPaisa, 650);
        expect(
          updated.amountPaisa,
          316400,
          reason: 'the expense total is untouched',
        );
      },
    );

    test('an empty list removes every item', () async {
      final seeded = server.seed('Himal Traders', 316400);
      server.seedItems(seeded['id']! as String, [
        {'name': 'A', 'line_total_paisa': 100},
      ]);

      final updated = await app.expenseRepository.saveItems(
        _businessId,
        seeded['id']! as String,
        const [],
      );

      expect(updated.items, isEmpty);
      expect(updated.itemsTotalPaisa, isNull);
    });

    test(
      'an ordinary edit without items does not remove the saved items',
      () async {
        final seeded = server.seed('Himal Traders', 316400);
        final id = seeded['id']! as String;
        server.seedItems(id, [
          {'name': 'Keep me', 'line_total_paisa': 100},
        ]);

        final updated = await app.expenseRepository.updateExpense(
          _businessId,
          id,
          _input(merchant: 'Renamed shop'),
        );

        expect(jsonDecode(lastSent('PATCH').body), isNot(contains('items')));
        expect(updated.merchantName, 'Renamed shop');
        expect(updated.items.map((i) => i.name), ['Keep me']);
      },
    );

    test('a refused item is a validation error and changes nothing', () async {
      final seeded = server.seed('Himal Traders', 316400);
      final id = seeded['id']! as String;
      server.seedItems(id, [
        {'name': 'Original', 'line_total_paisa': 100},
      ]);

      await expectLater(
        app.expenseRepository.saveItems(_businessId, id, const [
          ExpenseItemInput(name: 'REJECT-ITEM', lineTotalPaisa: 1),
        ]),
        throwsA(isA<ValidationException>()),
      );
      expect(server.itemsByExpense[id]!.single['name'], 'Original');
    });

    test(
      'a server error and a lost connection surface as the usual exceptions',
      () async {
        final seeded = server.seed('Himal Traders', 316400);
        final id = seeded['id']! as String;

        server
          ..failItemPatchTimes = 1
          ..patchFailureStatus = 500;
        await expectLater(
          app.expenseRepository.saveItems(_businessId, id, const [
            ExpenseItemInput(name: 'A', lineTotalPaisa: 1),
          ]),
          throwsA(isA<ServerException>()),
        );

        final offline = TestApp(
          (_) async => throw const SocketException('unreachable'),
          storedToken: FakeExpenseServer.token,
        );
        await expectLater(
          offline.expenseRepository.saveItems(_businessId, id, const [
            ExpenseItemInput(name: 'A', lineTotalPaisa: 1),
          ]),
          throwsA(isA<NetworkException>()),
        );
      },
    );
  });
}
