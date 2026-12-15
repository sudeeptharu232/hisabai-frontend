import 'package:flutter/material.dart';

import '../../../core/money/money.dart';
import 'expense_items_controller.dart';

/// The editable list of items: one card per item, an Add button, and a calculated total.
///
/// Used by the "Edit items" screen and by the receipt review, so both follow the same
/// rules. It only edits the [controller]; saving is the screen's job.
class ExpenseItemsEditor extends StatelessWidget {
  const ExpenseItemsEditor({
    super.key,
    required this.controller,
    this.enabled = true,
    this.expenseTotalPaisa,
    this.onUseItemsTotal,
  });

  final ExpenseItemsController controller;

  /// False while a save is running.
  final bool enabled;

  /// The expense's own total, to show how the items compare with it. Null hides that line.
  final int? expenseTotalPaisa;

  /// When set, a "Use items total" button is offered (only while every item has a readable
  /// amount) and this runs when it is tapped. Nothing changes the expense total unless the
  /// person taps it. Null (the default) keeps the editor exactly as it was.
  final VoidCallback? onUseItemsTotal;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final rows = controller.rows;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (rows.isEmpty)
              const Text('No items yet.', key: Key('items-empty')),
            for (final row in rows)
              _ItemCard(controller: controller, row: row, enabled: enabled),
            TextButton.icon(
              key: const Key('add-line-item'),
              icon: const Icon(Icons.add),
              label: const Text('Add item'),
              onPressed: enabled && controller.canAddMore
                  ? controller.addRow
                  : null,
            ),
            ItemsTotalSummary(
              itemsTotalPaisa: controller.totalPaisa,
              expenseTotalPaisa: expenseTotalPaisa,
              itemsTotalIsComplete: controller.totalIsComplete,
              onUseItemsTotal: enabled ? onUseItemsTotal : null,
            ),
          ],
        );
      },
    );
  }
}

/// "Items total X" and, when it differs from the expense total, by how much, with the
/// reminder that this is allowed. Nothing here changes any amount.
class ItemsTotalSummary extends StatelessWidget {
  const ItemsTotalSummary({
    super.key,
    required this.itemsTotalPaisa,
    required this.expenseTotalPaisa,
    this.itemsTotalIsComplete = true,
    this.onUseItemsTotal,
  });

  final int? itemsTotalPaisa;
  final int? expenseTotalPaisa;

  /// False when some item has no readable amount, so [itemsTotalPaisa] is only a partial sum.
  final bool itemsTotalIsComplete;

  /// Null hides the "Use items total" action and the incomplete-total note.
  final VoidCallback? onUseItemsTotal;

  @override
  Widget build(BuildContext context) {
    final items = itemsTotalPaisa;
    if (items == null) return const SizedBox.shrink();
    final expense = expenseTotalPaisa;
    final differs = expense != null && expense != items;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Text(
          //   'Items total (calculated by the app): ${formatNpr(items)}',
          //   key: const Key('line-items-total'),
          //   style: Theme.of(context).textTheme.bodyMedium,
          // ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Items total (calculated by the app): ',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                TextSpan(
                  text: formatNpr(items),
                  style: const TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            key: const Key('line-items-total'),
          ),
          if (differs) ...[
            const SizedBox(height: 4),
            // Text(
            //   'The expense total is ${formatNpr(expense)}, which differs from the '
            //   'items total by ${formatNpr((expense - items).abs())}. That is allowed: '
            //   'tax, a discount or items that are not listed can explain it. The '
            //   'expense total is not changed.',
            //   key: const Key('line-items-difference'),
            //   style: Theme.of(context).textTheme.bodySmall,
            // ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'The expense total is '),
                  TextSpan(
                    text: formatNpr(expense),
                    style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextSpan(text: ', which differs from the items total by '),
                  TextSpan(
                    text: formatNpr((expense - items).abs()),
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextSpan(
                    text:
                        '. That is allowed: tax, a discount or items that are not listed can explain it. The expense total is not changed.',
                  ),
                ],
                style: Theme.of(context).textTheme.bodySmall,
              ),
              key: const Key('line-items-difference'),
            ),
          ],
          if (onUseItemsTotal != null) ...[
            if (!itemsTotalIsComplete)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Some items have no readable amount, so this items total is '
                  'incomplete and cannot be used as the expense total.',
                  key: const Key('line-items-incomplete'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else if (expense == null || differs)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('use-items-total'),
                  onPressed: onUseItemsTotal,
                  child: Text('Use items total (${formatNpr(items)})'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.controller,
    required this.row,
    required this.enabled,
  });

  final ExpenseItemsController controller;
  final ItemRow row;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final k = row.key;
    final mismatch = controller.mismatchOf(row);
    final scheme = Theme.of(context).colorScheme;

    Widget field({
      required String keyName,
      required TextEditingController text,
      required String label,
      String? error,
      bool numeric = false,
    }) {
      return TextField(
        key: Key(keyName),
        controller: text,
        enabled: enabled,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : null,
        textCapitalization: numeric
            ? TextCapitalization.none
            : TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          errorMaxLines: 2,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: (_) => controller.edited(row),
      );
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: field(
                    keyName: 'item-description-$k',
                    text: row.name,
                    label: 'Item',
                    error: row.nameError,
                  ),
                ),
                IconButton(
                  key: Key('remove-item-$k'),
                  tooltip: 'Remove this item',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: enabled ? () => controller.removeRow(row) : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: field(
                    keyName: 'item-quantity-$k',
                    text: row.quantity,
                    label: 'Qty',
                    error: row.quantityError,
                    numeric: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: field(
                    keyName: 'item-unit-price-$k',
                    text: row.unitPrice,
                    label: 'Unit price',
                    error: row.unitPriceError,
                    numeric: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: field(
                    keyName: 'item-line-total-$k',
                    text: row.lineTotal,
                    label: 'Amount',
                    error: row.lineTotalError,
                    numeric: true,
                  ),
                ),
              ],
            ),
            if (mismatch != null) ...[
              const SizedBox(height: 8),
              Text(
                'Quantity x unit price is ${formatNpr(mismatch.calculatedPaisa)}, but '
                'the amount is ${formatNpr(mismatch.enteredPaisa)}. That is fine if '
                'the receipt shows it (a discount on the row, say); the amount you '
                'entered is kept.',
                key: Key('item-mismatch-$k'),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.tertiary),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key('item-use-calculated-$k'),
                  onPressed: enabled
                      ? () => controller.useCalculatedTotal(row)
                      : null,
                  child: Text(
                    'Use ${formatNpr(mismatch.calculatedPaisa)} instead',
                  ),
                ),
              ),
            ],
            if (row.serverError != null) ...[
              const SizedBox(height: 4),
              Text(
                row.serverError!,
                key: Key('item-server-error-$k'),
                style: TextStyle(color: scheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Asks the person to confirm saving lines whose amount differs from quantity x unit
/// price. Returns true to save them as entered. Nothing is recalculated either way.
Future<bool> confirmItemMismatches(
  BuildContext context,
  List<ItemMismatch> mismatches,
) async {
  if (mismatches.isEmpty) return true;
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('mismatch-dialog'),
      title: const Text('Some amounts do not match'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'For these items, quantity x unit price is not the amount you '
              'entered. They will be saved with the amount you entered.',
            ),
            const SizedBox(height: 12),
            for (final m in mismatches)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${m.row.name.text.trim().isEmpty ? 'Item' : m.row.name.text.trim()}: '
                  '${formatNpr(m.calculatedPaisa)} calculated, '
                  '${formatNpr(m.enteredPaisa)} entered',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('mismatch-go-back'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Go back'),
        ),
        FilledButton(
          key: const Key('mismatch-save-anyway'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Save as entered'),
        ),
      ],
    ),
  );
  return answer ?? false;
}
