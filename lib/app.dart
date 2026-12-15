import 'dart:async';

import 'package:flutter/material.dart';

import 'core/api/health_client.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/register_screen.dart';
import 'features/health/health_screen.dart';
import 'features/expenses/expense_repository.dart';
import 'features/receipts/receipt_repository.dart';
import 'features/home/home_screen.dart';
import 'ui/app_theme.dart';

class HisabAiApp extends StatelessWidget {
  const HisabAiApp({
    super.key,
    required this.auth,
    required this.healthClient,
    required this.expenseRepository,
    this.receiptRepository,
  });

  final AuthController auth;
  final HealthClient healthClient;
  final ExpenseRepository expenseRepository;

  /// Optional: without it the app has no "Scan receipt" entry point.
  final ReceiptRepository? receiptRepository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HisabAI',
      theme: AppTheme.light(),
      home: AuthGate(
        auth: auth,
        healthClient: healthClient,
        expenseRepository: expenseRepository,
        receiptRepository: receiptRepository,
      ),
    );
  }
}

/// Chooses what to show from the authentication state.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.auth,
    required this.healthClient,
    required this.expenseRepository,
    this.receiptRepository,
  });

  final AuthController auth;
  final HealthClient healthClient;
  final ExpenseRepository expenseRepository;
  final ReceiptRepository? receiptRepository;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _registering = false;
  late AuthStatus _previousStatus;

  @override
  void initState() {
    super.initState();
    _previousStatus = widget.auth.status;
    widget.auth.addListener(_onAuthChanged);
    unawaited(widget.auth.restore());
  }

  @override
  void dispose() {
    widget.auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  /// When the session ends (a 401 on any screen, or signing out), screens that were pushed on
  /// top of this one would otherwise stay visible with the old business's data: this widget
  /// only swaps what is underneath them. Remove them so only the sign-in flow remains.
  /// A temporary network failure (restoreFailed) is not a session end and does not do this.
  void _onAuthChanged() {
    final status = widget.auth.status;
    final wasSignedOut = _previousStatus == AuthStatus.unauthenticated;
    _previousStatus = status;
    if (status != AuthStatus.unauthenticated || wasSignedOut) return;

    _registering =
        false; // always land on sign-in, not on a half-opened register form
    // After this frame, which builds the sign-in screen, never in the middle of a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  void _openConnectionCheck() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HealthScreen(client: widget.healthClient),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) {
        switch (widget.auth.status) {
          case AuthStatus.restoring:
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          case AuthStatus.restoreFailed:
            return _RestoreFailedScreen(
              message:
                  widget.auth.restoreError ?? 'Could not reach the server.',
              onRetry: () => unawaited(widget.auth.restore()),
              onSignOut: () => unawaited(widget.auth.logout()),
            );
          case AuthStatus.unauthenticated:
            return _registering
                ? RegisterScreen(
                    auth: widget.auth,
                    onShowLogin: () => setState(() => _registering = false),
                  )
                : LoginScreen(
                    auth: widget.auth,
                    onShowRegister: () => setState(() => _registering = true),
                    onCheckConnection: _openConnectionCheck,
                  );
          case AuthStatus.authenticated:
            return HomeScreen(
              auth: widget.auth,
              expenseRepository: widget.expenseRepository,
              receiptRepository: widget.receiptRepository,
              onCheckConnection: _openConnectionCheck,
            );
        }
      },
    );
  }
}

class _RestoreFailedScreen extends StatelessWidget {
  const _RestoreFailedScreen({
    required this.message,
    required this.onRetry,
    required this.onSignOut,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 64),
              const SizedBox(height: 16),
              Text(
                'Cannot verify your sign-in',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('restore-retry'),
                onPressed: onRetry,
                child: const Text('Try again'),
              ),
              TextButton(
                key: const Key('restore-sign-out'),
                onPressed: onSignOut,
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
