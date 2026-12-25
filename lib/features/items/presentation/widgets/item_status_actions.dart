import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/item.dart';
import '../../domain/item_status.dart';
import '../providers/item_providers.dart';

/// Shared status-transition UI handler used by both Dashboard quick actions
/// and Item Details actions.
class ItemStatusActions {
  ItemStatusActions._();

  static Future<bool> applyStatus({
    required BuildContext context,
    required WidgetRef ref,
    required Item item,
    required ItemStatus targetStatus,
  }) async {
    try {
      ItemStatusTransitionValidator.validate(
        from: item.status,
        to: targetStatus,
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(mapErrorMessage(error))),
        );
      }
      return false;
    }

    if (targetStatus == ItemStatus.discarded) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Discard Item'),
          content: Text(
            'Mark "${item.name}" as discarded? It will be removed from active '
            'expiry sections and its pending reminders will be cancelled.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_discard_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) {
        return false;
      }
    }

    try {
      await ref.read(itemsControllerProvider.notifier).updateItemStatus(
            item: item,
            status: targetStatus,
          );
      ref.invalidate(itemByIdProvider(item.id));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Marked "${item.name}" as ${targetStatus.label}. '
              'Pending reminders cancelled.',
            ),
          ),
        );
      }
      return true;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(mapErrorMessage(error))),
        );
      }
      return false;
    }
  }
}
