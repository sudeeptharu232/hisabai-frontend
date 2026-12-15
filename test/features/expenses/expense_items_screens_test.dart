import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/app.dart';
import 'package:http/http.dart' as http;

import '../../support/fake_expense_server.dart';
import '../../support/test_support.dart';

const _base = '/api/v1/businesses/${FakeExpenseServer.businessId}';

/// Starts the whole app signed in and opens the expense list.
Future<TestApp> openExpenses(
  WidgetTester tester,
  FakeExpenseServer server, {
  Future<http.Response> Function(http.Request request)? handler,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final app = TestApp(
    handler ?? server.handle,
    storedToken: FakeExpenseServer.token,
  );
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
  return app;
}

Future<void> openDetail(WidgetTester tester, String merchant) async {
  await tester.tap(find.text(merchant));
  await tester.pumpAndSettle();
}

/// An expense for NPR 3,164.00 with two items that add up to NPR 2,860.00.
String seedExpenseWithItems(
  FakeExpenseServer server, {
  int amount = 316400,
  int createdBy = FakeExpenseServer.userId,
}) {
  final id =
      server.seed('Himal Traders', amount, createdBy: createdBy)['id']!
          as String;
  server.seedItems(id, [
    {
      'name': 'Rice 5kg',
      'quantity_milli': 2000,
      'unit_price_paisa': 125000,
      'line_total_paisa': 250000,
    },
    {
      'name': 'Sugar 1kg',
      'quantity_milli': 3000,
      'unit_price_paisa': 12000,
      'line_total_paisa': 36000,
    },
  ]);
  return id;
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data ?? '';

/// Text of a `Text.rich` (its `data` is null), for the colored items-total lines.
String _richText(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).textSpan!.toPlainText();

String _field(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

void main() {
  group('detail screen: the Items section', () {
    testWidgets(
      'shows each item with name, quantity, unit price and line total',
      (tester) async {
        final server = FakeExpenseServer();
        seedExpenseWithItems(server);
        await openExpenses(tester, server);

        await openDetail(tester, 'Himal Traders');

        expect(find.byKey(const Key('items-section')), findsOneWidget);
        expect(find.text('Items (2)'), findsOneWidget);
        expect(find.text('Rice 5kg'), findsOneWidget);
        expect(find.text('Qty 2 at NPR 1,250.00'), findsOneWidget);
        expect(_text(tester, 'item-0-amount'), 'NPR 2,500.00');
        expect(find.text('Sugar 1kg'), findsOneWidget);
        expect(find.text('Qty 3 at NPR 120.00'), findsOneWidget);
        expect(_text(tester, 'item-1-amount'), 'NPR 360.00');
        expect(_richText(tester, 'line-items-total'), contains('NPR 2,860.00'));
      },
    );

    testWidgets(
      'the detail screen fetches the expense, because the list has no items',
      (tester) async {
        final server = FakeExpenseServer();
        final id = seedExpenseWithItems(server);
        final app = await openExpenses(tester, server);
        expect(
          app.requestKeys,
          isNot(contains('GET $_base/expenses/$id')),
          reason: 'the list alone does not load items',
        );

        await openDetail(tester, 'Himal Traders');

        expect(
          app.requestKeys.where((k) => k == 'GET $_base/expenses/$id'),
          hasLength(1),
        );
        expect(find.text('Rice 5kg'), findsOneWidget);
      },
    );

    testWidgets(
      'shows a loading state, never "no items", while the items are being fetched',
      (tester) async {
        final server = FakeExpenseServer()..showGate = Completer<void>();
        seedExpenseWithItems(server);
        await openExpenses(tester, server);

        await tester.tap(find.text('Himal Traders'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byKey(const Key('items-loading')), findsOneWidget);
        expect(find.byKey(const Key('items-empty-state')), findsNothing);
        expect(find.text('Rice 5kg'), findsNothing);

        server.showGate!.complete();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('items-loading')), findsNothing);
        expect(find.text('Rice 5kg'), findsOneWidget);
      },
    );

    testWidgets(
      'a failed load says so (not "no items") and Try again recovers',
      (tester) async {
        final server = FakeExpenseServer()..failShowTimes = 1;
        seedExpenseWithItems(server);
        await openExpenses(tester, server);

        await openDetail(tester, 'Himal Traders');

        expect(find.byKey(const Key('items-load-error')), findsOneWidget);
        expect(find.byKey(const Key('items-empty-state')), findsNothing);
        expect(
          find.byKey(const Key('edit-items')),
          findsNothing,
          reason: 'nothing to edit until they load',
        );
        expect(
          find.byKey(const Key('detail-amount')),
          findsOneWidget,
          reason: 'the rest of the screen still works',
        );

        await tester.tap(find.byKey(const Key('items-retry')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('items-load-error')), findsNothing);
        expect(find.text('Rice 5kg'), findsOneWidget);
      },
    );

    testWidgets(
      'an expense from before items existed shows the empty state and still works',
      (tester) async {
        final server = FakeExpenseServer();
        server.seed('Old Shop', 125050);
        await openExpenses(tester, server);

        await openDetail(tester, 'Old Shop');

        expect(find.byKey(const Key('items-empty-state')), findsOneWidget);
        expect(find.byKey(const Key('add-items')), findsOneWidget);
        expect(find.byKey(const Key('detail-amount')), findsOneWidget);
        expect(find.byKey(const Key('edit-expense')), findsOneWidget);
        expect(find.byKey(const Key('delete-expense')), findsOneWidget);
      },
    );

    testWidgets(
      'shows how the items total compares with the expense total, and says it is allowed',
      (tester) async {
        final server = FakeExpenseServer();
        seedExpenseWithItems(
          server,
        ); // expense NPR 3,164.00, items NPR 2,860.00
        await openExpenses(tester, server);

        await openDetail(tester, 'Himal Traders');

        final difference = _richText(tester, 'line-items-difference');
        expect(difference, contains('NPR 3,164.00'));
        expect(difference, contains('NPR 304.00'));
        expect(difference, contains('allowed'));
        expect(difference, contains('not changed'));
      },
    );

    testWidgets(
      'no difference is shown when the items add up to the expense total',
      (tester) async {
        final server = FakeExpenseServer();
        seedExpenseWithItems(server, amount: 286000);
        await openExpenses(tester, server);

        await openDetail(tester, 'Himal Traders');

        expect(find.byKey(const Key('line-items-total')), findsOneWidget);
        expect(find.byKey(const Key('line-items-difference')), findsNothing);
      },
    );

    testWidgets(
      'a line whose amount is not quantity x price is marked, not hidden',
      (tester) async {
        final server = FakeExpenseServer();
        final id = server.seed('Himal Traders', 25000)['id']! as String;
        server.seedItems(id, [
          {
            'name': 'Sugar',
            'quantity_milli': 3000,
            'unit_price_paisa': 10000,
            'line_total_paisa': 25000,
          },
        ]);
        await openExpenses(tester, server);

        await openDetail(tester, 'Himal Traders');

        expect(
          _text(tester, 'item-0-amount'),
          'NPR 250.00',
          reason: 'the confirmed amount is shown',
        );
        expect(_text(tester, 'item-0-mismatch'), contains('NPR 300.00'));
      },
    );

    testWidgets('a member sees a colleague\'s items but cannot edit them', (
      tester,
    ) async {
      final server = FakeExpenseServer(isOwner: false);
      seedExpenseWithItems(server, createdBy: 99);
      await openExpenses(tester, server);

      await openDetail(tester, 'Himal Traders');

      expect(find.text('Rice 5kg'), findsOneWidget);
      expect(find.byKey(const Key('edit-items')), findsNothing);
      expect(find.byKey(const Key('add-items')), findsNothing);
    });

    testWidgets(
      'a member sees no "Add items" on a colleague\'s expense without items',
      (tester) async {
        final server = FakeExpenseServer(isOwner: false);
        server.seed('Colleague Shop', 100, createdBy: 99);
        await openExpenses(tester, server);

        await openDetail(tester, 'Colleague Shop');

        expect(find.byKey(const Key('items-empty-state')), findsOneWidget);
        expect(find.byKey(const Key('add-items')), findsNothing);
      },
    );

    testWidgets('editing the ordinary fields of the expense keeps its items', (
      tester,
    ) async {
      final server = FakeExpenseServer();
      final id = seedExpenseWithItems(server);
      final app = await openExpenses(tester, server);
      await openDetail(tester, 'Himal Traders');

      await tester.tap(find.byKey(const Key('edit-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense-merchant')),
        'Himal Wholesale',
      );
      await tester.tap(find.byKey(const Key('expense-save')));
      await tester.pumpAndSettle();

      final patch = app.seen.lastWhere((s) => s.method == 'PATCH');
      expect(
        patch.body,
        isNot(contains('"items"')),
        reason: 'the M2 form never sends items',
      );
      expect(server.itemsByExpense[id], hasLength(2));
      expect(find.text('Rice 5kg'), findsOneWidget);
      expect(find.text('Sugar 1kg'), findsOneWidget);
    });
  });

  group('edit items screen', () {
    Future<(FakeExpenseServer, TestApp, String)> openEditor(
      WidgetTester tester,
    ) async {
      final server = FakeExpenseServer();
      final id = seedExpenseWithItems(server);
      final app = await openExpenses(tester, server);
      await openDetail(tester, 'Himal Traders');
      await tester.tap(find.byKey(const Key('edit-items')));
      await tester.pumpAndSettle();
      return (server, app, id);
    }

    int patchCount(TestApp app) =>
        app.seen.where((s) => s.method == 'PATCH').length;

    testWidgets('opens with the saved items and nothing is changed yet', (
      tester,
    ) async {
      final (server, app, id) = await openEditor(tester);

      expect(find.text('Edit items'), findsWidgets);
      expect(_field(tester, 'item-description-0'), 'Rice 5kg');
      expect(_field(tester, 'item-quantity-0'), '2');
      expect(_field(tester, 'item-unit-price-0'), '1250.00');
      expect(_field(tester, 'item-line-total-0'), '2500.00');
      expect(_field(tester, 'item-description-1'), 'Sugar 1kg');
      expect(_richText(tester, 'line-items-total'), contains('NPR 2,860.00'));
      expect(patchCount(app), 0);
      expect(server.itemsByExpense[id], hasLength(2));
    });

    testWidgets(
      'editing an item saves it with its id, sends only items, and the detail updates',
      (tester) async {
        final (server, app, id) = await openEditor(tester);
        final originalIds = server.itemsByExpense[id]!
            .map((i) => i['id'])
            .toList();

        await tester.enterText(
          find.byKey(const Key('item-description-0')),
          'Rice 10kg',
        );
        await tester.enterText(find.byKey(const Key('item-quantity-0')), '4');
        await tester.enterText(
          find.byKey(const Key('item-line-total-0')),
          '5000',
        );
        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();

        final patch = app.seen.lastWhere((s) => s.method == 'PATCH');
        expect(patch.body, contains('"items"'));
        expect(
          patch.body,
          isNot(contains('merchant_name')),
          reason: 'only the items are sent',
        );
        expect(server.itemsByExpense[id]![0]['name'], 'Rice 10kg');
        expect(
          server.itemsByExpense[id]![0]['id'],
          originalIds[0],
          reason: 'the same item, updated',
        );
        expect(server.itemsByExpense[id]![0]['line_total_paisa'], 500000);
        expect(find.text('Items saved'), findsOneWidget);
        expect(find.text('Rice 10kg'), findsOneWidget);
        expect(
          find.byKey(const Key('items-save')),
          findsNothing,
          reason: 'back on the detail screen',
        );
      },
    );

    testWidgets('the expense total is never changed by editing items', (
      tester,
    ) async {
      final (server, _, _) = await openEditor(tester);

      await tester.enterText(
        find.byKey(const Key('item-line-total-0')),
        '9999',
      );
      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mismatch-dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('mismatch-save-anyway')));
      await tester.pumpAndSettle();

      expect(server.expenses.single['amount_paisa'], 316400);
      expect(find.text('NPR 3,164.00'), findsWidgets);
    });

    testWidgets('adding an item saves it at the end', (tester) async {
      final (server, _, id) = await openEditor(tester);

      await tester.tap(find.byKey(const Key('add-line-item')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('item-description-2')),
        'Salt',
      );
      await tester.enterText(find.byKey(const Key('item-line-total-2')), '40');
      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pumpAndSettle();

      expect(server.itemsByExpense[id]!.map((i) => i['name']), [
        'Rice 5kg',
        'Sugar 1kg',
        'Salt',
      ]);
      expect(find.text('Items (3)'), findsOneWidget);
    });

    testWidgets('removing an item and saving deletes it', (tester) async {
      final (server, _, id) = await openEditor(tester);

      await tester.tap(find.byKey(const Key('remove-item-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('item-description-0')), findsNothing);
      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pumpAndSettle();

      expect(server.itemsByExpense[id]!.map((i) => i['name']), ['Sugar 1kg']);
      expect(find.text('Rice 5kg'), findsNothing);
      expect(find.text('Items (1)'), findsOneWidget);
    });

    testWidgets('removing every item and saving leaves none', (tester) async {
      final (server, _, id) = await openEditor(tester);

      await tester.tap(find.byKey(const Key('remove-item-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remove-item-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pumpAndSettle();

      expect(server.itemsByExpense[id], isEmpty);
      expect(find.byKey(const Key('items-empty-state')), findsOneWidget);
    });

    testWidgets(
      'an expense without items starts with one empty row; empty rows are ignored on save',
      (tester) async {
        final server = FakeExpenseServer();
        final id = server.seed('Old Shop', 125050)['id']! as String;
        final app = await openExpenses(tester, server);
        await openDetail(tester, 'Old Shop');

        await tester.tap(find.byKey(const Key('add-items')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('item-description-0')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('item-description-0')),
          'Tea',
        );
        await tester.enterText(
          find.byKey(const Key('item-line-total-0')),
          '50',
        );
        await tester.tap(find.byKey(const Key('add-line-item')));
        await tester.pumpAndSettle(); // a second, empty row
        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();

        expect(server.itemsByExpense[id], hasLength(1));
        expect(app.seen.where((s) => s.method == 'PATCH'), hasLength(1));
        expect(find.text('Tea'), findsOneWidget);
      },
    );

    testWidgets(
      'saving with nothing but an empty row sends an empty list, not an error',
      (tester) async {
        final server = FakeExpenseServer();
        final id = server.seed('Old Shop', 125050)['id']! as String;
        await openExpenses(tester, server);
        await openDetail(tester, 'Old Shop');
        await tester.tap(find.byKey(const Key('add-items')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();

        expect(server.itemsByExpense[id] ?? const [], isEmpty);
        expect(find.byKey(const Key('items-error')), findsNothing);
      },
    );

    testWidgets(
      'a row with a name but no amount is refused on the device, nothing is sent',
      (tester) async {
        final (_, app, _) = await openEditor(tester);

        await tester.tap(find.byKey(const Key('add-line-item')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('item-description-2')),
          'Mystery',
        );
        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();

        expect(find.text('Enter the amount for this item'), findsOneWidget);
        expect(find.byKey(const Key('items-error')), findsOneWidget);
        expect(patchCount(app), 0);
      },
    );

    testWidgets('a row with an amount but no name is refused', (tester) async {
      final (_, app, _) = await openEditor(tester);

      await tester.enterText(find.byKey(const Key('item-description-1')), '');
      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pumpAndSettle();

      expect(find.text('Give this item a name'), findsOneWidget);
      expect(patchCount(app), 0);
    });

    testWidgets('quantity and unit price can be left empty', (tester) async {
      final (server, _, id) = await openEditor(tester);

      await tester.enterText(find.byKey(const Key('item-quantity-0')), '');
      await tester.enterText(find.byKey(const Key('item-unit-price-0')), '');
      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pumpAndSettle();

      expect(server.itemsByExpense[id]![0]['quantity_milli'], isNull);
      expect(server.itemsByExpense[id]![0]['unit_price_paisa'], isNull);
      expect(server.itemsByExpense[id]![0]['line_total_paisa'], 250000);
    });

    testWidgets(
      'an amount that is not quantity x price is flagged live, and saving asks first',
      (tester) async {
        final (server, app, id) = await openEditor(tester);

        await tester.enterText(
          find.byKey(const Key('item-line-total-1')),
          '250',
        ); // 3 x 120.00 = 360.00
        await tester.pumpAndSettle();
        expect(_text(tester, 'item-mismatch-1'), contains('NPR 360.00'));
        expect(_text(tester, 'item-mismatch-1'), contains('NPR 250.00'));

        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('mismatch-dialog')), findsOneWidget);
        expect(
          patchCount(app),
          0,
          reason: 'nothing is sent until the person confirms',
        );

        await tester.tap(find.byKey(const Key('mismatch-go-back')));
        await tester.pumpAndSettle();
        expect(patchCount(app), 0);
        expect(
          _field(tester, 'item-line-total-1'),
          '250',
          reason: 'the amount typed is still there',
        );

        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('mismatch-save-anyway')));
        await tester.pumpAndSettle();

        expect(patchCount(app), 1);
        expect(
          server.itemsByExpense[id]![1]['line_total_paisa'],
          25000,
          reason: 'saved as entered, not recalculated',
        );
      },
    );

    testWidgets(
      '"Use the calculated amount" changes the amount only when tapped',
      (tester) async {
        await openEditor(tester);
        await tester.enterText(
          find.byKey(const Key('item-line-total-1')),
          '250',
        );
        await tester.pumpAndSettle();
        expect(_field(tester, 'item-line-total-1'), '250');

        await tester.tap(find.byKey(const Key('item-use-calculated-1')));
        await tester.pumpAndSettle();

        expect(_field(tester, 'item-line-total-1'), '360.00');
        expect(find.byKey(const Key('item-mismatch-1')), findsNothing);
      },
    );

    testWidgets('cancelling without changes leaves at once and sends nothing', (
      tester,
    ) async {
      final (_, app, _) = await openEditor(tester);

      await tester.tap(find.byKey(const Key('items-cancel')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('items-save')), findsNothing);
      expect(find.byKey(const Key('discard-dialog')), findsNothing);
      expect(patchCount(app), 0);
    });

    testWidgets(
      'cancelling after changes asks first; keep editing keeps them, discard drops them',
      (tester) async {
        final (server, app, id) = await openEditor(tester);
        await tester.enterText(
          find.byKey(const Key('item-description-0')),
          'Changed',
        );
        await tester.pump();


        await tester.tap(find.byKey(const Key('items-cancel')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('discard-dialog')), findsOneWidget);

        await tester.tap(find.byKey(const Key('discard-keep-editing')));
        await tester.pumpAndSettle();
        expect(_field(tester, 'item-description-0'), 'Changed');

        await tester.tap(find.byKey(const Key('items-cancel')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('discard-confirm')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('items-save')), findsNothing);
        expect(
          find.text('Rice 5kg'),
          findsOneWidget,
          reason: 'the saved name is shown again',
        );
        expect(find.text('Changed'), findsNothing);
        expect(server.itemsByExpense[id]![0]['name'], 'Rice 5kg');
        expect(patchCount(app), 0);
      },
    );

    testWidgets('the system back button also asks before dropping changes', (
      tester,
    ) async {
      final (_, app, _) = await openEditor(tester);
      await tester.enterText(
        find.byKey(const Key('item-description-0')),
        'Changed',
      );

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
      expect(patchCount(app), 0);
    });

    testWidgets('a failed save keeps every edit and can be retried', (
      tester,
    ) async {
      final (server, app, id) = await openEditor(tester);
      server
        ..failItemPatchTimes = 1
        ..patchFailureStatus = 500;
      await tester.enterText(
        find.byKey(const Key('item-description-0')),
        'Edited name',
      );
      await tester.enterText(find.byKey(const Key('item-line-total-1')), '361');
      await tester.tap(find.byKey(const Key('add-line-item')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('item-description-2')),
        'New item',
      );
      await tester.enterText(find.byKey(const Key('item-line-total-2')), '5');

      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('items-error')), findsOneWidget);
      expect(find.textContaining('server had a problem'), findsOneWidget);
      expect(_field(tester, 'item-description-0'), 'Edited name');
      expect(_field(tester, 'item-line-total-1'), '361');
      expect(_field(tester, 'item-description-2'), 'New item');
      expect(
        server.itemsByExpense[id]![0]['name'],
        'Rice 5kg',
        reason: 'nothing was saved',
      );

      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pumpAndSettle();

      expect(patchCount(app), 2);
      expect(server.itemsByExpense[id]!.map((i) => i['name']), [
        'Edited name',
        'Sugar 1kg',
        'New item',
      ]);
    });

    testWidgets(
      'a lost connection keeps the edits and the save can be retried',
      (tester) async {
        final server = FakeExpenseServer();
        final id = seedExpenseWithItems(server);
        var offline = false;
        final app = await openExpenses(
          tester,
          server,
          handler: (request) async {
            if (offline && request.method == 'PATCH')
              throw const SocketException('unreachable');
            return server.handle(request);
          },
        );
        await openDetail(tester, 'Himal Traders');
        await tester.tap(find.byKey(const Key('edit-items')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('item-description-0')),
          'Edited offline',
        );

        offline = true;
        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();

        expect(find.textContaining('Cannot reach the server'), findsOneWidget);
        expect(_field(tester, 'item-description-0'), 'Edited offline');
        expect(
          server.itemsByExpense[id]![0]['name'],
          'Rice 5kg',
          reason: 'nothing was saved',
        );
        expect(
          find.byKey(const Key('items-save')),
          findsOneWidget,
          reason: 'still on the editor',
        );

        offline = false;
        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();

        expect(server.itemsByExpense[id]![0]['name'], 'Edited offline');
        expect(app.seen.where((s) => s.method == 'PATCH'), hasLength(2));
      },
    );

    testWidgets(
      'a refusal from the server is shown on the row it is about, and edits stay',
      (tester) async {
        final (server, _, id) = await openEditor(tester);
        await tester.enterText(
          find.byKey(const Key('item-description-1')),
          'REJECT-ITEM',
        );

        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();

        expect(find.text('This item name is not accepted.'), findsOneWidget);
        expect(_field(tester, 'item-description-1'), 'REJECT-ITEM');
        expect(server.itemsByExpense[id]![1]['name'], 'Sugar 1kg');

        await tester.enterText(
          find.byKey(const Key('item-description-1')),
          'Sugar 2kg',
        );
        await tester.tap(find.byKey(const Key('items-save')));
        await tester.pumpAndSettle();

        expect(server.itemsByExpense[id]![1]['name'], 'Sugar 2kg');
      },
    );

    testWidgets('tapping save twice sends one request', (tester) async {
      final (server, app, id) = await openEditor(tester);
      server.patchGate = Completer<void>();
      await tester.enterText(
        find.byKey(const Key('item-description-0')),
        'Once only',
      );

      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('items-save')),
        warnIfMissed: false,
      );
      await tester.pump();

      expect(patchCount(app), 1);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('items-save')))
            .onPressed,
        isNull,
      );

      server.patchGate!.complete();
      await tester.pumpAndSettle();

      expect(patchCount(app), 1);
      expect(server.itemsByExpense[id]![0]['name'], 'Once only');
    });

    testWidgets('while saving, the form cannot be edited or cancelled', (
      tester,
    ) async {
      final (server, _, _) = await openEditor(tester);
      server.patchGate = Completer<void>();
      await tester.enterText(
        find.byKey(const Key('item-description-0')),
        'Saving',
      );

      await tester.tap(find.byKey(const Key('items-save')));
      await tester.pump();

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('item-description-0')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('items-cancel')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('add-line-item')))
            .onPressed,
        isNull,
      );

      server.patchGate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets(
      'shows how the items compare with the expense total while editing',
      (tester) async {
        await openEditor(tester);

        expect(_richText(tester, 'line-items-total'), contains('NPR 2,860.00'));
        expect(_richText(tester, 'line-items-difference'), contains('NPR 304.00'));

        await tester.enterText(
          find.byKey(const Key('item-line-total-0')),
          '2804',
        );
        await tester.pumpAndSettle();
        // 2804.00 + 360.00 = 3164.00: equals the expense total now
        expect(find.byKey(const Key('line-items-difference')), findsNothing);
      },
    );
  });
}
