import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/app.dart';
import 'package:hisabai/features/expenses/expense_models.dart';

import '../../support/fake_expense_server.dart';
import '../../support/test_support.dart';

Future<void> _openExpenses(
  WidgetTester tester,
  FakeExpenseServer server,
) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final app = TestApp(server.handle, storedToken: FakeExpenseServer.token);
  await tester.pumpWidget(
    HisabAiApp(
      auth: app.auth,
      healthClient: app.healthClient,
      expenseRepository: app.expenseRepository,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('open-expenses')));
  await tester.pumpAndSettle();
}

void main() {
  group('Expense.purchaseId (F0.6)', () {
    test('is read when present and null for an ordinary expense', () {
      final server = FakeExpenseServer();
      final linked = Expense.fromJson(
        server.seed('Supplier', 100, purchaseId: 'pur-1'),
      );
      final plain = Expense.fromJson(server.seed('Shop', 100));

      expect(linked.purchaseId, 'pur-1');
      expect(linked.isPurchaseLinked, isTrue);
      expect(plain.purchaseId, isNull);
      expect(plain.isPurchaseLinked, isFalse);
    });

    test('an unexpected type still counts as linked, never as unlinked', () {
      final json = {...FakeExpenseServer().seed('Supplier', 100)};
      json['purchase_id'] = 42;

      expect(Expense.fromJson(json).isPurchaseLinked, isTrue);
    });
  });

  group('detail screen (F0.6)', () {
    testWidgets('an ordinary expense still offers edit, delete and items', (
      tester,
    ) async {
      final server = FakeExpenseServer();
      final e = server.seed('Himal Traders', 100000);
      server.seedItems(e['id']! as String, [
        {'name': 'Rice', 'line_total_paisa': 100000},
      ]);
      await _openExpenses(tester, server);

      await tester.tap(find.text('Himal Traders'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('edit-expense')), findsOneWidget);
      expect(find.byKey(const Key('delete-expense')), findsOneWidget);
      expect(find.byKey(const Key('edit-items')), findsOneWidget);
      expect(find.byKey(const Key('purchase-linked-note')), findsNothing);
    });

    testWidgets(
      'a purchase-linked expense offers no edit, delete or item editing',
      (tester) async {
        final server = FakeExpenseServer();
        final e = server.seed('Supplier Bill', 100000, purchaseId: 'pur-1');
        server.seedItems(e['id']! as String, [
          {'name': 'Rice', 'line_total_paisa': 100000},
        ]);
        await _openExpenses(tester, server);

        await tester.tap(find.text('Supplier Bill'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('detail-amount')), findsOneWidget);
        expect(find.byKey(const Key('purchase-linked-note')), findsOneWidget);
        expect(find.byKey(const Key('edit-expense')), findsNothing);
        expect(find.byKey(const Key('delete-expense')), findsNothing);
        expect(find.byKey(const Key('edit-items')), findsNothing);
      },
    );

    testWidgets('a purchase-linked expense without items offers no Add items', (
      tester,
    ) async {
      final server = FakeExpenseServer()
        ..seed('Supplier Bill', 100000, purchaseId: 'pur-1');
      await _openExpenses(tester, server);

      await tester.tap(find.text('Supplier Bill'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('items-empty-state')), findsOneWidget);
      expect(find.byKey(const Key('add-items')), findsNothing);
    });
  });
}
