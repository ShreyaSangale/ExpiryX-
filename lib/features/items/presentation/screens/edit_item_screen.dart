import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/item.dart';
import '../providers/item_providers.dart';
import '../widgets/item_form.dart';

/// Screen for editing an existing item.
class EditItemScreen extends ConsumerStatefulWidget {
  const EditItemScreen({
    super.key,
    required this.itemId,
  });

  final String itemId;

  @override
  ConsumerState<EditItemScreen> createState() => _EditItemScreenState();
}

class _EditItemScreenState extends ConsumerState<EditItemScreen> {
  bool _isSubmitting = false;
  String? _errorMessage;

  Future<void> _updateItem(Item existing, ItemInput input) async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(itemsControllerProvider.notifier).updateItem(
            id: existing.id,
            input: ItemInput(
              name: input.name,
              category: input.category,
              expiryDate: input.expiryDate,
              quantity: input.quantity,
              status: existing.status,
              notes: input.notes,
            ),
          );
      ref.invalidate(itemByIdProvider(existing.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Item updated successfully.')),
      );
      context.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = mapErrorMessage(error);
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemAsync = ref.watch(itemByIdProvider(widget.itemId));

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Item')),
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
          return ItemForm(
            initialItem: item,
            submitLabel: 'Update Item',
            isSubmitting: _isSubmitting,
            errorMessage: _errorMessage,
            onSubmit: (input) => _updateItem(item, input),
          );
        },
      ),
    );
  }
}
