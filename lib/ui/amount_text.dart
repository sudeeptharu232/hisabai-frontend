import 'package:flutter/material.dart';

import '../core/money/money.dart';

/// An amount of money shown the one way the app shows it, for example `NPR 1,23,456.78`
/// (increment 2).
///
/// It takes integer paisa and formats it with the existing [formatNpr], so there is a single
/// money formatter and no floating-point arithmetic. It only adds tabular figures, so digits
/// line up in lists, and keeps whatever [style] the caller gives.
class AmountText extends StatelessWidget {
  const AmountText(this.paisa, {super.key, this.style, this.textAlign});

  /// The amount in paisa (NPR 1.00 = 100). May be negative.
  final int paisa;

  /// Defaults to the theme's `bodyLarge`.
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyLarge;
    return Text(
      formatNpr(paisa),
      textAlign: textAlign,
      style: (base ?? const TextStyle()).copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
