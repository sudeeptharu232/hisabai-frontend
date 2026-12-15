import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/core/money/money.dart';
import 'package:hisabai/ui/amount_text.dart';
import 'package:hisabai/ui/app_theme.dart';
import 'package:hisabai/ui/quick_action_tile.dart';
import 'package:hisabai/ui/section_card.dart';
import 'package:hisabai/ui/status_views.dart';

/// Pumps [body] under the real app theme. [textScale] and the box size let a test squeeze a
/// widget the way a small phone with large system text would.
Future<void> pumpThemed(
  WidgetTester tester,
  Widget body, {
  double? width,
  double? height,
  double textScale = 1,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: SizedBox(width: width, height: height, child: body),
        ),
      ),
    ),
  );
}

bool isLiveRegion(Widget w) =>
    w is Semantics && w.properties.liveRegion == true;

void main() {
  group('LoadingView', () {
    testWidgets('shows a spinner and the default message', (tester) async {
      await pumpThemed(tester, const LoadingView());

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading…'), findsOneWidget);
    });

    testWidgets('shows a custom message', (tester) async {
      await pumpThemed(tester, const LoadingView(message: 'Loading sales…'));

      expect(find.text('Loading sales…'), findsOneWidget);
      expect(find.text('Loading…'), findsNothing);
    });

    testWidgets('is announced to screen readers', (tester) async {
      await pumpThemed(tester, const LoadingView());

      expect(find.byWidgetPredicate(isLiveRegion), findsOneWidget);
    });
  });

  group('EmptyView', () {
    testWidgets('shows the message and a default icon, and no button', (
      tester,
    ) async {
      await pumpThemed(tester, const EmptyView(message: 'No expenses yet.'));

      expect(find.text('No expenses yet.'), findsOneWidget);
      expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('uses the icon it is given', (tester) async {
      await pumpThemed(
        tester,
        const EmptyView(message: 'Nothing here.', icon: Icons.receipt_long),
      );

      expect(find.byIcon(Icons.receipt_long), findsOneWidget);
      expect(find.byIcon(Icons.inbox_outlined), findsNothing);
    });

    testWidgets('shows an action that calls back when tapped', (tester) async {
      var taps = 0;
      await pumpThemed(
        tester,
        EmptyView(
          message: 'No expenses yet.',
          actionLabel: 'Add expense',
          onAction: () => taps++,
        ),
      );

      await tester.tap(find.text('Add expense'));
      await tester.pump();

      expect(taps, 1);
    });

    testWidgets('needs both a label and a callback to show the action', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        const EmptyView(message: 'Empty.', actionLabel: 'Add'),
      );
      expect(find.byType(FilledButton), findsNothing);

      await pumpThemed(tester, EmptyView(message: 'Empty.', onAction: () {}));
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group('ErrorView', () {
    testWidgets('shows the message and an error-coloured icon', (tester) async {
      await pumpThemed(tester, const ErrorView(message: 'Could not load.'));

      final icon = tester.widget<Icon>(find.byIcon(Icons.error_outline));
      expect(find.text('Could not load.'), findsOneWidget);
      expect(icon.color, AppTheme.light().colorScheme.error);
    });

    testWidgets('shows Try again and calls back when tapped', (tester) async {
      var retries = 0;
      await pumpThemed(
        tester,
        ErrorView(message: 'Could not load.', onRetry: () => retries++),
      );

      await tester.tap(find.text('Try again'));
      await tester.pump();

      expect(retries, 1);
    });

    testWidgets('has no button when there is nothing to retry', (tester) async {
      await pumpThemed(tester, const ErrorView(message: 'Could not load.'));

      expect(find.byType(FilledButton), findsNothing);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('uses a custom retry label', (tester) async {
      await pumpThemed(
        tester,
        ErrorView(message: 'Offline.', onRetry: () {}, retryLabel: 'Reload'),
      );

      expect(find.text('Reload'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('the retry button is at least 48 high', (tester) async {
      await pumpThemed(tester, ErrorView(message: 'Offline.', onRetry: () {}));

      expect(
        tester.getSize(find.byType(FilledButton)).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('is announced to screen readers', (tester) async {
      await pumpThemed(tester, const ErrorView(message: 'Could not load.'));

      expect(find.byWidgetPredicate(isLiveRegion), findsOneWidget);
    });
  });

  group('status views in a small box with large text', () {
    testWidgets('none of them overflows', (tester) async {
      final views = <Widget>[
        const LoadingView(message: 'Loading a rather long message here…'),
        EmptyView(
          message: 'There is nothing to show here for the moment at all.',
          actionLabel: 'Add something',
          onAction: () {},
        ),
        ErrorView(
          message: 'Something went wrong while loading, please try again.',
          onRetry: () {},
        ),
      ];

      for (final view in views) {
        await pumpThemed(
          tester,
          view,
          width: 240,
          height: 200,
          textScale: 2,
        );

        expect(tester.takeException(), isNull, reason: '${view.runtimeType}');
      }
    });
  });

  group('SectionCard', () {
    testWidgets('shows the title, the content and the trailing widget', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        SectionCard(
          title: 'Recent expenses',
          trailing: TextButton(onPressed: () {}, child: const Text('See all')),
          child: const Text('content'),
        ),
        width: 360,
      );

      expect(find.byType(Card), findsOneWidget);
      expect(find.text('Recent expenses'), findsOneWidget);
      expect(find.text('See all'), findsOneWidget);
      expect(find.text('content'), findsOneWidget);
    });

    testWidgets('without a title or trailing widget there is no header row', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        const SectionCard(child: Text('content')),
        width: 360,
      );

      expect(
        find.descendant(
          of: find.byType(SectionCard),
          matching: find.byType(Row),
        ),
        findsNothing,
      );
      expect(find.text('content'), findsOneWidget);
    });

    testWidgets('pads its content by 16 dp inside the themed card', (
      tester,
    ) async {
      const key = Key('content');
      await pumpThemed(
        tester,
        const SectionCard(child: SizedBox(key: key, width: 50, height: 20)),
        width: 360,
      );

      final card = find.descendant(
        of: find.byType(SectionCard),
        matching: find.byType(Card),
      );

      final offset = tester.getTopLeft(find.byKey(key)) -
          tester.getTopLeft(card);
      expect(offset.dx, closeTo(16, 0.01));
      expect(offset.dy, closeTo(16, 0.01));
    });

    testWidgets('accepts custom padding', (tester) async {
      const key = Key('content');
      await pumpThemed(
        tester,
        const SectionCard(
          padding: EdgeInsets.zero,
          child: SizedBox(key: key, width: 50, height: 20),
        ),
        width: 360,
      );

      final card = find.descendant(
        of: find.byType(SectionCard),
        matching: find.byType(Card),
      );

      final offset = tester.getTopLeft(find.byKey(key)) -
          tester.getTopLeft(card);
      expect(offset.dx, closeTo(0, 0.01));
      expect(offset.dy, closeTo(0, 0.01));
    });

    testWidgets('the trailing widget is tappable', (tester) async {
      var taps = 0;
      await pumpThemed(
        tester,
        SectionCard(
          title: 'Sales',
          trailing: TextButton(
            onPressed: () => taps++,
            child: const Text('See all'),
          ),
          child: const Text('content'),
        ),
        width: 360,
      );

      await tester.tap(find.text('See all'));
      await tester.pump();

      expect(taps, 1);
    });

    testWidgets('a long title shortens instead of overflowing', (tester) async {
      await pumpThemed(
        tester,
        SectionCard(
          title:
              'A very long section title that cannot possibly fit on one line '
              'of a small phone screen with large text turned on',
          trailing: TextButton(onPressed: () {}, child: const Text('See all')),
          child: const Text('content'),
        ),
        width: 240,
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('AmountText', () {
    testWidgets('shows the amount exactly as formatNpr does', (tester) async {
      for (final paisa in [0, 1, 99, 100, 125050, 12345678, -5000, maxPaisa]) {
        await pumpThemed(tester, AmountText(paisa));

        expect(find.text(formatNpr(paisa)), findsOneWidget, reason: '$paisa');
      }
    });

    testWidgets('uses South Asian grouping and two decimals', (tester) async {
      await pumpThemed(tester, const AmountText(12345678));
      expect(find.text('NPR 1,23,456.78'), findsOneWidget);

      await pumpThemed(tester, const AmountText(125050));
      expect(find.text('NPR 1,250.50'), findsOneWidget);

      await pumpThemed(tester, const AmountText(0));
      expect(find.text('NPR 0.00'), findsOneWidget);
    });

    testWidgets('lines digits up with tabular figures', (tester) async {
      await pumpThemed(tester, const AmountText(125050));

      final style = tester.widget<Text>(find.byType(Text)).style!;

      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
    });

    testWidgets('keeps the style the caller gives', (tester) async {
      await pumpThemed(
        tester,
        const AmountText(
          125050,
          style: TextStyle(fontSize: 30, color: Colors.red),
        ),
      );

      final style = tester.widget<Text>(find.byType(Text)).style!;

      expect(style.fontSize, 30);
      expect(style.color, Colors.red);
      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
    });

    testWidgets('passes the alignment through', (tester) async {
      await pumpThemed(
        tester,
        const AmountText(100, textAlign: TextAlign.end),
      );

      expect(tester.widget<Text>(find.byType(Text)).textAlign, TextAlign.end);
    });
  });

  group('QuickActionTile', () {
    testWidgets('shows the icon and the label, and calls back when tapped', (
      tester,
    ) async {
      var taps = 0;
      await pumpThemed(
        tester,
        QuickActionTile(
          icon: Icons.add,
          label: 'Add expense',
          onTap: () => taps++,
        ),
      );

      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.text('Add expense'), findsOneWidget);

      await tester.tap(find.byType(QuickActionTile));
      await tester.pump();

      expect(taps, 1);
    });

    testWidgets('the touch target is at least 48 x 48, even for a short label', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        QuickActionTile(icon: Icons.add, label: 'Go', onTap: () {}),
      );

      final size = tester.getSize(
        find.descendant(
          of: find.byType(QuickActionTile),
          matching: find.byType(InkWell),
        ),
      );

      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });

    testWidgets('without onTap it is disabled and dimmed', (tester) async {
      await pumpThemed(
        tester,
        const QuickActionTile(icon: Icons.add, label: 'Soon', onTap: null),
      );

      final inkWell = tester.widget<InkWell>(
        find.descendant(
          of: find.byType(QuickActionTile),
          matching: find.byType(InkWell),
        ),
      );
      final icon = tester.widget<Icon>(find.byIcon(Icons.add));

      expect(inkWell.onTap, isNull);
      expect(icon.color, isNot(AppTheme.light().colorScheme.primary));
    });

    testWidgets('a long label wraps to two lines and does not overflow', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        QuickActionTile(
          icon: Icons.receipt_long,
          label: 'Scan a receipt from the camera or gallery',
          onTap: () {},
        ),
        width: 110,
        textScale: 1.5,
      );

      expect(tester.takeException(), isNull);
    });
  });
}
