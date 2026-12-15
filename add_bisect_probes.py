#!/usr/bin/env python3
"""Adds three TEMPORARY bisect probes (each is the ORIGINAL test plus at most one change; they only
print, they assert nothing). Usage: python3 add_bisect_probes.py <test file>"""
import re, sys
p = sys.argv[1]
s = open(p).read()
if "TEMPORARY BISECT PROBES" in s:
    sys.exit("bisect probes already present")

block = r"""    // ==== TEMPORARY BISECT PROBES (delete after diagnosis; see remove_probes.py) ====
    String bisectState() =>
        'editor=${find.byKey(const Key('items-save')).evaluate().isNotEmpty} '
        'dialog=${find.byKey(const Key('discard-dialog')).evaluate().isNotEmpty}';

    testWidgets('PROBE bisect 0 original exactly', (tester) async {
      await openEditor(tester);
      await tester.enterText(find.byKey(const Key('item-description-0')), 'Changed');

      await tester.pageBack();
      await tester.pumpAndSettle();

      debugPrint('[bisect 0 original exactly] ${bisectState()}');
    });

    testWidgets('PROBE bisect 1 original plus pump after back', (tester) async {
      await openEditor(tester);
      await tester.enterText(find.byKey(const Key('item-description-0')), 'Changed');

      await tester.pageBack();
      await tester.pump(); // the ONLY change
      await tester.pumpAndSettle();

      debugPrint('[bisect 1 pump after back] ${bisectState()}');
    });

    testWidgets('PROBE bisect 2 original plus reads before back', (tester) async {
      await openEditor(tester);
      await tester.enterText(find.byKey(const Key('item-description-0')), 'Changed');

      // the ONLY change: the probe's read-only look at PopScope and the route
      final scopes = find
          .byType(PopScope)
          .evaluate()
          .map((e) => (e.widget as PopScope).canPop)
          .toList();
      final route = ModalRoute.of(tester.element(find.byKey(const Key('items-save'))))!;
      debugPrint('[bisect 2] canPop=$scopes popDisposition=${route.popDisposition}');

      await tester.pageBack();
      await tester.pumpAndSettle();

      debugPrint('[bisect 2 reads before back] ${bisectState()}');
    });
    // ==== END TEMPORARY BISECT PROBES ====

"""
m = re.search(r"^    testWidgets\(\s*'a failed save keeps every edit and can be retried'", s, re.M)
assert m, "anchor test not found"
open(p, "w").write(s[:m.start()] + block + s[m.start():])
print("bisect probes added")
