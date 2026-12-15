import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../core/money/money.dart';
import '../../core/money/quantity.dart';
import 'expense_form_screen.dart';
import 'expense_models.dart';
import 'expense_repository.dart';
import 'items/expense_items_editor.dart';
import 'items/expense_items_screen.dart';

/// Result returned when the expense was deleted from this screen.
const String expenseDeletedResult = 'deleted';

class ExpenseDetailScreen extends StatefulWidget {
  const ExpenseDetailScreen({
    super.key,
    required this.repository,
    required this.businessId,
    required this.categories,
    required this.expense,
    required this.canModify,
  });

  final ExpenseRepository repository;
  final String businessId;
  final List<ExpenseCategory> categories;
  final Expense expense;

  /// Owners can change any expense; members only their own. The server enforces
  /// this too - hiding the buttons is just a courtesy.
  final bool canModify;

  @override
  State<ExpenseDetailScreen> createState() => _ExpenseDetailScreenState();
}

enum _ItemsStatus { loading, loaded, failed }

class _ExpenseDetailScreenState extends State<ExpenseDetailScreen> {
  late Expense _expense = widget.expense;
  bool _deleting = false;

  // The list does not carry items, so an expense opened from it has none loaded yet:
  // they are fetched here. Saying "no items" before that would be wrong.
  late _ItemsStatus _itemsStatus = widget.expense.itemsLoaded
      ? _ItemsStatus.loaded
      : _ItemsStatus.loading;
  String? _itemsError;

  @override
  void initState() {
    super.initState();
    if (_itemsStatus == _ItemsStatus.loading) unawaited(_loadItems());
  }

  Future<void> _loadItems() async {
    setState(() {
      _itemsStatus = _ItemsStatus.loading;
      _itemsError = null;
    });
    try {
      final fetched = await widget.repository.getExpense(
        widget.businessId,
        widget.expense.id,
      );
      if (!mounted) return;
      setState(() {
        // If the person already edited this expense meanwhile, that newer copy stays.
        if (!_expense.itemsLoaded) _expense = fetched;
        _itemsStatus = _ItemsStatus.loaded;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _itemsStatus = _ItemsStatus.failed;
        _itemsError = e.message;
      });
    }
  }

  Future<void> _editItems() async {
    final updated = await Navigator.of(context).push<Expense>(
      MaterialPageRoute<Expense>(
        builder: (_) => ExpenseItemsScreen(
          repository: widget.repository,
          businessId: widget.businessId,
          expense: _expense,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _expense = updated);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Items saved')));
    }
  }

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<Expense>(
      MaterialPageRoute<Expense>(
        builder: (_) => ExpenseFormScreen(
          repository: widget.repository,
          businessId: widget.businessId,
          categories: widget.categories,
          existing: _expense,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _expense = updated);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Changes saved')));
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this expense?'),
        content: Text(
          '${_expense.merchantName}, ${formatNpr(_expense.amountPaisa)}. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            key: const Key('delete-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('delete-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await widget.repository.deleteExpense(widget.businessId, _expense.id);
      if (!mounted) return;
      Navigator.of(context).pop(expenseDeletedResult);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Edit and Delete (and editing items) are offered only to the people allowed to, and never
  /// for an expense that a purchase created.
  bool get _canModify => widget.canModify && !_expense.isPurchaseLinked;

  @override
  Widget build(BuildContext context) {
    final e = _expense;
    final printed = e.originalDateText;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense'),
        actions: [
          if (_canModify) ...[
            IconButton(
              key: const Key('edit-expense'),
              tooltip: 'Edit',
              icon: const Icon(Icons.edit),
              onPressed: _deleting ? null : () => unawaited(_edit()),
            ),
            IconButton(
              key: const Key('delete-expense'),
              tooltip: 'Delete',
              icon: const Icon(Icons.delete),
              onPressed: _deleting ? null : () => unawaited(_confirmDelete()),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              formatNpr(e.amountPaisa),
              key: const Key('detail-amount'),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(e.merchantName, style: Theme.of(context).textTheme.titleLarge),
            if (e.isPurchaseLinked) ...[
              const SizedBox(height: 12),
              Text(
                'This expense was created by a purchase, so it cannot be edited '
                'or deleted here.',
                key: const Key('purchase-linked-note'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 16),
            _Row(label: 'Category', value: e.category.name),
            _Row(label: 'Date (AD)', value: formatApiDate(e.expenseDate)),
            if (printed != null)
              _Row(
                label: 'Printed date',
                value: '$printed (${e.originalCalendar.apiValue})',
              ),
            if (e.subtotalPaisa != null)
              _Row(label: 'Subtotal', value: formatNpr(e.subtotalPaisa!)),
            if (e.taxPaisa != null)
              _Row(label: 'Tax', value: formatNpr(e.taxPaisa!)),
            if (e.notes != null) _Row(label: 'Notes', value: e.notes!),
            const SizedBox(height: 24),
            _ItemsSection(
              expense: e,
              status: _itemsStatus,
              error: _itemsError,
              canModify: _canModify && !_deleting,
              onEdit: () => unawaited(_editItems()),
              onRetry: () => unawaited(_loadItems()),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Items section: what was saved, how it compares with the expense total, and (for
/// people who may change the expense) a way to edit it.
class _ItemsSection extends StatelessWidget {
  const _ItemsSection({
    required this.expense,
    required this.status,
    required this.error,
    required this.canModify,
    required this.onEdit,
    required this.onRetry,
  });

  final Expense expense;
  final _ItemsStatus status;
  final String? error;
  final bool canModify;
  final VoidCallback onEdit;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = expense.items;
    return Card(
      key: const Key('items-section'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    status == _ItemsStatus.loaded && items.isNotEmpty
                        ? 'Items (${items.length})'
                        : 'Items',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (canModify &&
                    status == _ItemsStatus.loaded &&
                    items.isNotEmpty)
                  TextButton.icon(
                    key: const Key('edit-items'),
                    icon: const Icon(Icons.edit, size: 18),
                    label: const Text('Edit items'),
                    onPressed: onEdit,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ..._body(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    final theme = Theme.of(context);
    switch (status) {
      case _ItemsStatus.loading:
        return const [
          Row(
            key: Key('items-loading'),
            children: [
              SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Text('Loading items...'),
            ],
          ),
        ];
      case _ItemsStatus.failed:
        return [
          Text(
            error ?? 'The items could not be loaded.',
            key: const Key('items-load-error'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('items-retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ),
        ];
      case _ItemsStatus.loaded:
        final items = expense.items;
        if (items.isEmpty) {
          return [
            const Text(
              'No items are saved for this expense.',
              key: Key('items-empty-state'),
            ),
            if (canModify)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('add-items'),
                  icon: const Icon(Icons.add),
                  label: const Text('Add items'),
                  onPressed: onEdit,
                ),
              ),
          ];
        }
        return [
          for (var i = 0; i < items.length; i++)
            _ItemTile(index: i, item: items[i]),
          ItemsTotalSummary(
            itemsTotalPaisa: expense.itemsTotalPaisa,
            expenseTotalPaisa: expense.amountPaisa,
          ),
        ];
    }
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.index, required this.item});

  final int index;
  final ExpenseItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final milli = item.quantityMilli;
    final unit = item.unitPricePaisa;
    final detail = [
      if (milli != null) 'Qty ${quantityMilliToText(milli)}',
      if (unit != null) 'at ${formatNpr(unit)}',
    ].join(' ');
    final calculated = item.calculatedLineTotalPaisa;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        key: Key('item-$index'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: theme.textTheme.bodyLarge),
                if (detail.isNotEmpty)
                  Text(detail, style: theme.textTheme.bodySmall),
                if (item.lineTotalMatches == false && calculated != null)
                  Text(
                    'Quantity x unit price is ${formatNpr(calculated)}.',
                    key: Key('item-$index-mismatch'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.tertiary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            formatNpr(item.lineTotalPaisa),
            key: Key('item-$index-amount'),
            style: theme.textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
