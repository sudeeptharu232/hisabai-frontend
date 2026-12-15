#!/usr/bin/env python3
"""Adds three TEMPORARY probe tests to the 'edit items screen' group. Matches on content, so it
works on the formatted file. Usage: python3 add_probes.py test/features/expenses/expense_items_screens_test.dart"""
import re, sys
p = sys.argv[1]
s = open(p).read()
if "TEMPORARY PROBES" in s:
    sys.exit("probes already present")

block = r"""    // ==== TEMPORARY PROBES (delete after diagnosis; see remove_probes.py) ====
    Future<void> probeBack(
      WidgetTester tester,
      String label,
      Future<void> Function() back,
    ) async {
      await openEditor(tester);
      await tester.enterText(find.byKey(const Key('item-description-0')), 'Changed');
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();

      String state() =>
          'editor=${find.byKey(const Key('items-save')).evaluate().isNotEmpty} '
          'dialog=${find.byKey(const Key('discard-dialog')).evaluate().isNotEmpty} '
          'detail=${find.byKey(const Key('detail-amount')).evaluate().isNotEmpty}';

      final scopes = find
          .byType(PopScope)
          .evaluate()
          .map((e) => (e.widget as PopScope).canPop)
          .toList();
      final route = ModalRoute.of(tester.element(find.byKey(const Key('items-save'))))!;
      debugPrint(
        '[$label] BEFORE: PopScope canPop=$scopes '
        'popDisposition=${route.popDisposition} '
        'backButtons=${find.byTooltip('Back').evaluate().length} '
        'navigators=${find.byType(Navigator).evaluate().length} '
        '${state()}',
      );

      await back();
      await tester.pump();
      debugPrint('[$label] AFTER back + one pump: ${state()}');
      await tester.pumpAndSettle();
      debugPrint('[$label] AFTER settle:          ${state()}');
    }

    testWidgets('PROBE back pageBack', (tester) async {
      await probeBack(tester, 'pageBack', () => tester.pageBack());
    });

    testWidgets('PROBE back maybePop', (tester) async {
      await probeBack(
        tester,
        'maybePop',
        () async {
          await Navigator.of(
            tester.element(find.byKey(const Key('items-save'))),
          ).maybePop();
        },
      );
    });

    testWidgets('PROBE back handlePopRoute', (tester) async {
      await probeBack(
        tester,
        'handlePopRoute',
        // ignore: invalid_use_of_protected_member
        () => tester.binding.handlePopRoute(),
      );
    });
    // ==== END TEMPORARY PROBES ====

"""
m = re.search(r"^    testWidgets\(\s*'a failed save keeps every edit and can be retried'", s, re.M)
assert m, "anchor test not found"
s = s[:m.start()] + block + s[m.start():]
open(p, "w").write(s)
print("probes added")
