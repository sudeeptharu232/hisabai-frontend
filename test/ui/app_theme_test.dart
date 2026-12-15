import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/app.dart';
import 'package:hisabai/ui/app_theme.dart';
import 'package:hisabai/ui/app_tokens.dart';

import '../support/test_support.dart';

Future<void> pumpThemed(WidgetTester tester, Widget body) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: Center(child: body)),
    ),
  );
}

void main() {
  group('design tokens', () {
    test('have the approved values', () {
      expect(AppSpacing.xs, 4);
      expect(AppSpacing.sm, 8);
      expect(AppSpacing.md, 12);
      expect(AppSpacing.lg, 16);
      expect(AppSpacing.xl, 24);
      expect(AppSpacing.xxl, 32);
      expect(AppRadius.input, 8);
      expect(AppRadius.card, 12);
      expect(AppRadius.sheet, 16);
      expect(AppSizes.minTouchTarget, 48);
      expect(AppSizes.maxContentWidth, 600);
    });
  });

  group('AppTheme.light()', () {
    test(
      'is Material 3, light, and keeps the colours of the old teal seed',
      () {
        final theme = AppTheme.light();
        final seeded = ColorScheme.fromSeed(seedColor: Colors.teal);

        expect(theme.useMaterial3, isTrue);
        expect(theme.brightness, Brightness.light);
        expect(theme.colorScheme.primary, seeded.primary);
        expect(theme.colorScheme.surface, seeded.surface);
        expect(
          theme.colorScheme.primary,
          ThemeData(
            colorSchemeSeed: Colors.teal,
            useMaterial3: true,
          ).colorScheme.primary,
        );
      },
    );

    test('sets the Filled and Outlined button minimum size to 64 x 48', () {
      final theme = AppTheme.light();
      const none = <WidgetState>{};

      expect(
        theme.filledButtonTheme.style!.minimumSize!.resolve(none),
        const Size(64, 48),
      );
      expect(
        theme.outlinedButtonTheme.style!.minimumSize!.resolve(none),
        const Size(64, 48),
      );
    });

    testWidgets('Filled and Outlined buttons draw at least 48 high', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton(onPressed: () {}, child: const Text('Filled')),
            OutlinedButton(onPressed: () {}, child: const Text('Outlined')),
          ],
        ),
      );

      for (final type in [FilledButton, OutlinedButton]) {
        final surface = find.descendant(
          of: find.byType(type),
          matching: find.byType(Material),
        );
        expect(
          tester.getSize(surface.first).height,
          greaterThanOrEqualTo(48),
          reason: '$type',
        );
      }
    });

    testWidgets('a Card is flat with a 12 dp outlined shape', (tester) async {
      await pumpThemed(
        tester,
        const Card(child: SizedBox(width: 120, height: 60)),
      );

      final material = tester.widget<Material>(
        find
            .descendant(of: find.byType(Card), matching: find.byType(Material))
            .first,
      );
      final shape = material.shape! as RoundedRectangleBorder;

      expect(material.elevation, 0);
      expect(shape.borderRadius, BorderRadius.circular(12));
      expect(shape.side.color, AppTheme.light().colorScheme.outlineVariant);
    });

    test('input fields get an outlined border with an 8 dp radius', () {
      final border =
          AppTheme.light().inputDecorationTheme.border! as OutlineInputBorder;

      expect(border.borderRadius, BorderRadius.circular(8));
    });

    test('dialogs and bottom sheets have 16 dp corners', () {
      final theme = AppTheme.light();

      expect(
        (theme.dialogTheme.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(16),
      );
      expect(
        (theme.bottomSheetTheme.shape! as RoundedRectangleBorder).borderRadius,
        const BorderRadius.vertical(top: Radius.circular(16)),
      );
    });

    test('navigation bar labels are always shown', () {
      expect(
        AppTheme.light().navigationBarTheme.labelBehavior,
        NavigationDestinationLabelBehavior.alwaysShow,
      );
    });
  });

  group('the app uses it', () {
    testWidgets('the signed-out app is themed by AppTheme.light()', (
      tester,
    ) async {
      final app = TestApp((_) async => jsonResponse(500));

      await tester.pumpWidget(
        HisabAiApp(
          auth: app.auth,
          healthClient: app.healthClient,
          expenseRepository: app.expenseRepository,
        ),
      );
      await tester.pumpAndSettle();

      final theme = tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!;
      final expected = AppTheme.light();

      expect(theme.colorScheme.primary, expected.colorScheme.primary);
      expect(theme.cardTheme.elevation, expected.cardTheme.elevation);
      expect(
        theme.filledButtonTheme.style!.minimumSize!.resolve(
          const <WidgetState>{},
        ),
        const Size(64, 48),
      );
      expect(find.text('Create an account'), findsOneWidget);
    });
  });
}
