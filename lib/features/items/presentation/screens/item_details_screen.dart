import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../domain/item.dart';
import '../../domain/item_status.dart';
import '../providers/item_providers.dart';
import '../widgets/item_status_actions.dart';

/// Screen displaying full details for a single item with Edit, Delete, and
/// validated Used/Discarded status controls.
class ItemDetailsScreen extends ConsumerStatefulWidget {
  const ItemDetailsScreen({
    super.key,
    required this.itemId,
  });

  final String itemId;

  @override
  ConsumerState<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends ConsumerState<ItemDetailsScreen> {
  bool _isBusy = false;

  Future<void> _updateStatus(Item item, ItemStatus status) async {
    setState(() => _isBusy = true);
    final updated = await ItemStatusActions.applyStatus(
      context: context,
      ref: ref,
      item: item,
      targetStatus: status,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (updated && status.isCompletedOrDiscarded) {
      context.go(AppRoutes.items);
    }
  }

  Future<void> _confirmAndDelete(Item item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Item'),
        content: Text('Are you sure you want to delete "${item.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_delete_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(itemsControllerProvider.notifier).deleteItem(item.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Item deleted.')),
      );
      context.go(AppRoutes.items);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapErrorMessage(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemAsync = ref.watch(itemByIdProvider(widget.itemId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Item Details'),
        actions: itemAsync.maybeWhen(
          data: (item) => item == null
              ? const <Widget>[]
              : [
                  IconButton(
                    key: const Key('edit_item_button'),
                    tooltip: 'Edit item',
                    onPressed: _isBusy
                        ? null
                        : () => context.push(AppRoutes.editItem(item.id)),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    key: const Key('delete_item_button'),
                    tooltip: 'Delete item',
                    onPressed: _isBusy ? null : () => _confirmAndDelete(item),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
          orElse: () => const <Widget>[],
        ),
      ),
      body: itemAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(mapErrorMessage(error)),
          ),
        ),
        data: (item) {
          if (item == null) {
            return const Center(child: Text('Item not found.'));
          }

          final canMarkUsed = ItemStatusTransitionValidator.canTransition(
            from: item.status,
            to: ItemStatus.used,
          );
          final canMarkDiscarded = ItemStatusTransitionValidator.canTransition(
            from: item.status,
            to: ItemStatus.discarded,
          );

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _DetailRow(
                        icon: Icons.category_outlined,
                        label: 'Category',
                        value: item.category.label,
                      ),
                      const Divider(height: 24),
                      _DetailRow(
                        icon: Icons.event_outlined,
                        label: 'Expiry Date',
                        value: DateFormatter.formatDisplay(item.expiryDate),
                      ),
                      const Divider(height: 24),
                      _DetailRow(
                        icon: Icons.numbers_outlined,
                        label: 'Quantity',
                        value: item.quantity.toString(),
                      ),
                      const Divider(height: 24),
                      _DetailRow(
                        icon: Icons.verified_outlined,
                        label: 'Status',
                        value: item.status.label,
                      ),
                      const Divider(height: 24),
                      _DetailRow(
                        icon: Icons.notes_outlined,
                        label: 'Notes',
                        value: (item.notes == null || item.notes!.isEmpty)
                            ? 'No notes added'
                            : item.notes!,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (canMarkUsed || canMarkDiscarded) ...[
                Row(
                  children: [
                    if (canMarkUsed)
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('mark_used_button'),
                          onPressed: _isBusy
                              ? null
                              : () => _updateStatus(item, ItemStatus.used),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Mark Used'),
                        ),
                      ),
                    if (canMarkUsed && canMarkDiscarded)
                      const SizedBox(width: 12),
                    if (canMarkDiscarded)
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('mark_discarded_button'),
                          onPressed: _isBusy
                              ? null
                              : () => _updateStatus(item, ItemStatus.discarded),
                          icon: const Icon(Icons.delete_sweep_outlined),
                          label: const Text('Mark Discarded'),
                        ),
                      ),
                  ],
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'This item is marked as ${item.status.label} and has been '
                    'removed from active expiry sections.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isBusy
                          ? null
                          : () => context.push(AppRoutes.editItem(item.id)),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed:
                          _isBusy ? null : () => _confirmAndDelete(item),
                      icon: _isBusy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.delete_outline),
                      label: const Text('Delete'),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
