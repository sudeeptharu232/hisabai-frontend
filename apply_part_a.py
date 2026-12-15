import sys
import re

p = sys.argv[1]
with open(p) as f:
    s = f.read()

helper = """/// Text of a `Text.rich` (its `data` is null), for the colored items-total lines.
String _richText(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).textSpan!.toPlainText();

"""

if "String _richText(" not in s:
    m = re.search(r"^String _field\(", s, re.M)
    assert m, "anchor 'String _field(' not found"
    s = s[:m.start()] + helper + s[m.start():]

total = len(re.findall(
    r"_text\(tester, 'line-items-(?:total|difference)'\)", s
))
s = re.sub(
    r"_text\(tester, 'line-items-(total|difference)'\)",
    r"_richText(tester, 'line-items-\1')",
    s
)

with open(p, "w") as f:
    f.write(s)

print(f"converted {total} assertion(s)")
