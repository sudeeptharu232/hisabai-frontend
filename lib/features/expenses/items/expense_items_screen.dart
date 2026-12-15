import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_exception.dart';
import '../expense_models.dart';
import '../expense_repository.dart';
import 'expense_items_controller.dart';
import 'expense_items_editor.dart';

/// Edit the items of a saved expense. Pops with the updated [Expense] after a successful
/// save; Cancel (or back) changes nothing. A failed save keeps everything typed.
///
/// Saves ONLY the items (a PATCH with just `items`): the expense's own fields are not sent,
/// and the expense total is never changed by what is entered here.
class ExpenseItemsScreen extends StatefulWidget {
  const ExpenseItemsScreen({
    super.key,
    required this.repository,
    required this.businessId,
    required this.expense,
  });

  final ExpenseRepository repository;
  final String businessId;
  final Expense expense;

  @override
  State<ExpenseItemsScreen> createState() => _ExpenseItemsScreenState();
}

class _ExpenseItemsScreenState extends State<ExpenseItemsScreen> {
  late final ExpenseItemsController _controller;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = ExpenseItemsController.fromExpenseItems(widget.expense.items);
    // An expense without items starts with one empty row to type into.
    if (widget.expense.items.isEmpty) _controller.addRow();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('discard-dialog'),
        title: const Text('Discard your changes?'),
        content: const Text(
          'The changes you made to the items have not been saved.',
        ),
        actions: [
          TextButton(
            key: const Key('discard-keep-editing'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            key: const Key('discard-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<void> _cancel() async {
    if (_saving) return;
    if (_controller.isDirty && !await _confirmDiscard()) return;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    // A second tap while a save is running must do nothing.
    if (_saving) return;

    setState(() => _error = null);
    if (!_controller.validate()) {
      setState(() => _error = 'Fix the items marked in red, then save again.');
      return;
    }
    if (!await confirmItemMismatches(context, _controller.mismatches)) return;
    if (!mounted) return;

    final inputs = _controller.toInputs();
    setState(() => _saving = true);
    try {
      final updated = await widget.repository.saveItems(
        widget.businessId,
        widget.expense.id,
        inputs,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } on ValidationException catch (e) {
      // Everything typed stays on screen.
      if (!mounted) return;
      final errors = e.fieldMessages();
      final placed = _controller.applyServerErrors(errors);
      setState(
        () => _error =
            errors['items'] ??
            (placed
                ? 'Some items were refused. Fix them and save again.'
                : e.message),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => PopScope(
        canPop: !_controller.isDirty || _saving,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) unawaited(_cancel());
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Edit items')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.expense.merchantName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Add, change or remove the items of this expense. Rows left '
                  'completely empty are ignored. Nothing changes until you tap Save items.',
                ),
                const SizedBox(height: 12),
                ExpenseItemsEditor(
                  controller: _controller,
                  enabled: !_saving,
                  expenseTotalPaisa: widget.expense.amountPaisa,
                ),
                const SizedBox(height: 16),
                if (_error != null) ...[
                  Text(
                    _error!,
                    key: const Key('items-error'),
                    style: TextStyle(color: scheme.error),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  key: const Key('items-save'),
                  onPressed: _saving ? null : () => unawaited(_save()),
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save items'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const Key('items-cancel'),
                  onPressed: _saving ? null : () => unawaited(_cancel()),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
