import 'dart:io' show SocketException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/app.dart';
import 'package:http/http.dart' as http;

import '../../support/fake_expense_server.dart';
import '../../support/test_support.dart';

final _key = RegExp(r'^[0-9a-f]{32}$');

/// Opens the expense list of the signed-in app. [intercept] may answer a request itself
/// (null = let the fake server answer) or throw to simulate a lost connection.
Future<void> _openExpenses(
  WidgetTester tester,
  FakeExpenseServer server, {
  Future<http.Response?> Function(http.Request request)? intercept,
}) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final app = TestApp((request) async {
    final answer = await intercept?.call(request);
    return answer ?? server.handle(request);
  }, storedToken: FakeExpenseServer.token);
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

Future<void> _openAddForm(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('add-expense')));
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester, String merchant, String amount) async {
  await tester.enterText(find.byKey(const Key('expense-merchant')), merchant);
  await tester.enterText(find.byKey(const Key('expense-amount')), amount);
  await tester.tap(find.byKey(const Key('expense-category')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Rent').last);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('expense-save')));
  await tester.pumpAndSettle();
}

bool _isCreate(http.Request r) =>
    r.method == 'POST' && r.url.path.endsWith('/expenses');

void main() {
  group('creating an expense is safe to retry (F0.2)', () {
    testWidgets('the first save sends an idempotency key', (tester) async {
      final server = FakeExpenseServer();
      await _openExpenses(tester, server);
      await _openAddForm(tester);
      await _fill(tester, 'Himal Traders', '1500');
      await _save(tester);

      expect(server.createIdempotencyKeys, hasLength(1));
      expect(server.createIdempotencyKeys.single, matches(_key));
      expect(server.expenses, hasLength(1));
      expect(
        find.byKey(const Key('expense-save')),
        findsNothing,
        reason: 'form closed',
      );
    });

    testWidgets(
      'a lost answer then a retry sends exactly the same key, and saves once',
      (tester) async {
        final server = FakeExpenseServer();
        var lose = 1;
        await _openExpenses(
          tester,
          server,
          intercept: (request) async {
            if (lose > 0 && _isCreate(request)) {
              lose--;
              await server.handle(request); // the server saves it...
              throw const SocketException(
                'connection lost',
              ); // ...the app never hears
            }
            return null;
          },
        );
        await _openAddForm(tester);
        await _fill(tester, 'Himal Traders', '1500');

        await _save(tester);
        expect(
          find.byKey(const Key('expense-save')),
          findsOneWidget,
          reason: 'still on the form',
        );
        expect(server.expenses, hasLength(1));

        await _save(tester);

        expect(server.createIdempotencyKeys, hasLength(2));
        expect(server.createIdempotencyKeys.first, isNotNull);
        expect(
          server.createIdempotencyKeys.last,
          server.createIdempotencyKeys.first,
        );
        expect(
          server.expenses,
          hasLength(1),
          reason: 'the retry did not create a second one',
        );
        expect(
          find.byKey(const Key('expense-save')),
          findsNothing,
          reason: 'saved, form closed',
        );
        expect(find.text('Himal Traders'), findsOneWidget);
      },
    );

    testWidgets('a key conflict creates nothing more and blocks saving', (
      tester,
    ) async {
      final server = FakeExpenseServer();
      var lose = 1;
      await _openExpenses(
        tester,
        server,
        intercept: (request) async {
          if (lose > 0 && _isCreate(request)) {
            lose--;
            await server.handle(request);
            throw const SocketException('connection lost');
          }
          return null;
        },
      );
      await _openAddForm(tester);
      await _fill(tester, 'Himal Traders', '1500');
      await _save(tester); // answer lost, but the server saved it

      // The person changes the amount, so the retry no longer matches the first attempt.
      await tester.enterText(find.byKey(const Key('expense-amount')), '1600');
      await _save(tester);

      expect(
        find.textContaining(
          'An earlier attempt to save this expense may already have gone through',
        ),
        findsOneWidget,
      );
      expect(server.createIdempotencyKeys, hasLength(2));
      expect(server.expenses, hasLength(1), reason: 'nothing else was created');
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('expense-save')))
            .onPressed,
        isNull,
        reason: 'saving is blocked until the list has been checked',
      );

      await tester.tap(
        find.byKey(const Key('expense-save')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(
        server.createIdempotencyKeys,
        hasLength(2),
        reason: 'no new request',
      );

      // Going back refreshes the list, where the first attempt is visible.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Himal Traders'), findsOneWidget);
      expect(server.expenses, hasLength(1));
    });

    testWidgets('after a confirmed save the next new expense gets a new key', (
      tester,
    ) async {
      final server = FakeExpenseServer();
      await _openExpenses(tester, server);

      await _openAddForm(tester);
      await _fill(tester, 'First Shop', '100');
      await _save(tester);
      await _openAddForm(tester);
      await _fill(tester, 'Second Shop', '200');
      await _save(tester);

      expect(server.createIdempotencyKeys, hasLength(2));
      expect(
        server.createIdempotencyKeys.first,
        isNot(server.createIdempotencyKeys.last),
      );
      expect(server.expenses, hasLength(2));
    });

    testWidgets('editing an existing expense sends no idempotency key', (
      tester,
    ) async {
      final server = FakeExpenseServer()
        ..seed('Himal Traders', 125050, categoryId: 'cat-rent');
      await _openExpenses(tester, server);

      await tester.tap(find.text('Himal Traders'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('expense-merchant')),
        'Himal Wholesale',
      );
      await _save(tester);

      expect(server.createIdempotencyKeys, isEmpty);
      expect(
        server.requests.where((r) => r.startsWith('PATCH ')),
        hasLength(1),
      );
      expect(server.expenses.single['merchant_name'], 'Himal Wholesale');
    });
  });
}
