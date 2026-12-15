/// Design tokens shared by the whole app (increment 1). Constants only: no widgets, no logic.
library;

/// Spacing scale in logical pixels. Screen padding is [lg]; card inner padding is [lg].
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Corner radii in logical pixels.
abstract final class AppRadius {
  /// Text fields and chips.
  static const double input = 8;

  /// Cards.
  static const double card = 12;

  /// Dialogs and bottom sheets.
  static const double sheet = 16;
}

/// Sizes in logical pixels.
abstract final class AppSizes {
  /// Smallest comfortable touch target, and the minimum height of Filled and Outlined buttons.
  static const double minTouchTarget = 48;

  /// Widest a content column should grow on a large screen.
  static const double maxContentWidth = 600;
}
