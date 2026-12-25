import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/date_formatter.dart';
import '../../domain/expiry_classifier.dart';
import '../../domain/item_category.dart';
import '../../domain/item_status.dart';
import 'status_badge.dart';

/// Card displaying a classified inventory item on the Home Dashboard with quick
/// Mark Used and Mark Discarded actions.
class DashboardItemCard extends StatelessWidget {
  const DashboardItemCard({
    super.key,
    required this.classifiedItem,
    required this.onTap,
    this.onMarkUsed,
    this.onMarkDiscarded,
  });

  final ClassifiedItem classifiedItem;
  final VoidCallback onTap;
  final VoidCallback? onMarkUsed;
  final VoidCallback? onMarkDiscarded;

  IconData _iconForCategory(ItemCategory category) {
    switch (category) {
      case ItemCategory.food:
        return Icons.restaurant_outlined;
      case ItemCategory.medicine:
        return Icons.medication_outlined;
      case ItemCategory.other:
        return Icons.inventory_2_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = classifiedItem.item;
    final theme = Theme.of(context);
    final canMarkUsed = onMarkUsed != null &&
        ItemStatusTransitionValidator.canTransition(
          from: item.status,
          to: ItemStatus.used,
        );
    final canMarkDiscarded = onMarkDiscarded != null &&
        ItemStatusTransitionValidator.canTransition(
          from: item.status,
          to: ItemStatus.discarded,
        );

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: theme.colorScheme.primaryContainer,
                foregroundColor: theme.colorScheme.onPrimaryContainer,
                child: Icon(_iconForCategory(item.category)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.category.label} • Qty ${item.quantity} • '
                      '${DateFormatter.formatDisplay(item.expiryDate)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ExpiryStatusBadge(classifiedItem: classifiedItem),
                  ],
                ),
              ),
              if (canMarkUsed || canMarkDiscarded)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (canMarkUsed)
                      IconButton(
                        key: Key('quick_used_${item.id}'),
                        tooltip: 'Mark Used',
                        visualDensity: VisualDensity.compact,
                        onPressed: onMarkUsed,
                        icon: Icon(
                          Icons.check_circle_outline,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    if (canMarkDiscarded)
                      IconButton(
                        key: Key('quick_discard_${item.id}'),
                        tooltip: 'Mark Discarded',
                        visualDensity: VisualDensity.compact,
                        onPressed: onMarkDiscarded,
                        icon: Icon(
                          Icons.delete_sweep_outlined,
                          color: theme.colorScheme.error,
                        ),
                      ),
                  ],
                )
              else
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Icon(Icons.chevron_right),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
