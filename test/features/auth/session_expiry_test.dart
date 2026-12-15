import 'dart:io' show SocketException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/app.dart';
import 'package:http/http.dart' as http;

import '../../support/fake_expense_server.dart';
import '../../support/test_support.dart';

/// Opens the signed-in app on the expense list. [intercept] may answer a request itself
/// (return null to let the fake server answer) or throw to simulate a lost connection.
Future<TestApp> _openExpenses(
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
  return app;
}

bool _isExpenseDetail(http.Request r) =>
    r.method == 'GET' && r.url.path.contains('/expenses/');

void main() {
  group('session expiry on a pushed screen (F0.5)', () {
    testWidgets(
      'a 401 returns to sign-in and no business data stays on screen',
      (tester) async {
        final server = FakeExpenseServer()..seed('Himal Traders', 125050);
        var expire = false;
        final app = await _openExpenses(
          tester,
          server,
          intercept: (request) async => expire && _isExpenseDetail(request)
              ? jsonResponse(401, {'message': 'Unauthenticated.'})
              : null,
        );
        expect(find.text('Himal Traders'), findsOneWidget);

        expire = true;
        await tester.tap(find.text('Himal Traders'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('login-submit')), findsOneWidget);
        expect(find.byKey(const Key('detail-amount')), findsNothing);
        expect(find.text('Himal Traders'), findsNothing);
        expect(find.byKey(const Key('open-expenses')), findsNothing);
        expect(await app.tokenStore.read(), isNull);

        // Back is not possible: nothing is left underneath the sign-in screen.
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        expect(navigator.canPop(), isFalse);
      },
    );

    testWidgets('a temporary network failure keeps the screen and its retry', (
      tester,
    ) async {
      final server = FakeExpenseServer()..seed('Himal Traders', 125050);
      var offline = false;
      await _openExpenses(
        tester,
        server,
        intercept: (request) async {
          if (offline && _isExpenseDetail(request)) {
            throw const SocketException('unreachable');
          }
          return null;
        },
      );

      offline = true;
      await tester.tap(find.text('Himal Traders'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('detail-amount')), findsOneWidget);
      expect(find.byKey(const Key('items-load-error')), findsOneWidget);
      expect(find.byKey(const Key('login-submit')), findsNothing);

      offline = false;
      await tester.tap(find.byKey(const Key('items-retry')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('items-load-error')), findsNothing);
      expect(find.byKey(const Key('detail-amount')), findsOneWidget);
    });
  });
}
