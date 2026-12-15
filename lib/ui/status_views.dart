import 'package:flutter/material.dart';

import 'app_tokens.dart';

// Shared loading, empty and error states (increment 2).
//
// Each view centres its content, scrolls if the screen is too short (large text sizes), and
// reads out its message to screen readers. None of them owns data or navigation: the caller
// decides what "try again" or the action does.

/// A spinner with an optional message. Use while the first load is running.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message = 'Loading…'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return _StatusLayout(
      announce: message,
      icon: const CircularProgressIndicator(),
      message: message,
    );
  }
}

/// "Nothing here yet", with an optional action such as "Add expense".
///
/// The action button is shown only when both [actionLabel] and [onAction] are given.
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _StatusLayout(
      icon: Icon(icon, size: 48, color: scheme.outline),
      message: message,
      action: actionLabel != null && onAction != null
          ? FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!))
          : null,
    );
  }
}

/// Something failed. Shows [message] and, when [onRetry] is given, a "Try again" button.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Try again',
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _StatusLayout(
      announce: message,
      icon: Icon(Icons.error_outline, size: 48, color: scheme.error),
      message: message,
      action: onRetry == null
          ? null
          : FilledButton.tonal(onPressed: onRetry, child: Text(retryLabel)),
    );
  }
}

/// The layout the three views share: icon or spinner, message, optional action.
class _StatusLayout extends StatelessWidget {
  const _StatusLayout({
    required this.icon,
    required this.message,
    this.action,
    this.announce,
  });

  final Widget icon;
  final String message;
  final Widget? action;

  /// When set, screen readers announce this text when the view appears.
  final String? announce;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(height: AppSpacing.lg),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.lg),
            action!,
          ],
        ],
      ),
    );

    return Center(
      child: SingleChildScrollView(
        child: announce == null
            ? content
            : Semantics(liveRegion: true, child: content),
      ),
    );
  }
}
