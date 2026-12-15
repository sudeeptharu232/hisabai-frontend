Increment 2: shared UI widgets. Five NEW files, nothing existing is modified.

  lib/ui/status_views.dart        LoadingView, EmptyView, ErrorView
  lib/ui/section_card.dart        SectionCard
  lib/ui/amount_text.dart         AmountText (uses the existing formatNpr)
  lib/ui/quick_action_tile.dart   QuickActionTile
  test/ui/shared_widgets_test.dart

From the project root (cp -n and unzip -n never overwrite an existing file):
  unzip -n hisabai-increment2.zip -d /tmp/inc2-patch
  cp -n /tmp/inc2-patch/lib/ui/*.dart lib/ui/
  cp -n /tmp/inc2-patch/test/ui/shared_widgets_test.dart test/ui/

Check:
  dart format lib/ui/status_views.dart lib/ui/section_card.dart lib/ui/amount_text.dart lib/ui/quick_action_tile.dart test/ui/shared_widgets_test.dart
  flutter test test/ui/shared_widgets_test.dart
  flutter analyze          # baseline: 14 issues
  flutter test             # baseline: 388 passed, 7 failed
  git status --short       # new: five files only (lib/ui/ and test/ui/ already exist from increment 1)
  shasum -a 256 lib/ui/status_views.dart lib/ui/section_card.dart lib/ui/amount_text.dart lib/ui/quick_action_tile.dart test/ui/shared_widgets_test.dart
