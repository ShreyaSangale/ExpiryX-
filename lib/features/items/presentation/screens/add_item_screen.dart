import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/item.dart';
import '../providers/item_providers.dart';
import '../widgets/item_form.dart';

/// Screen for creating a new expiry-tracked item.
class AddItemScreen extends ConsumerStatefulWidget {
  const AddItemScreen({super.key});

  @override
  ConsumerState<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends ConsumerState<AddItemScreen> {
  bool _isSubmitting = false;
  String? _errorMessage;

  Future<void> _createItem(ItemInput input) async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(itemsControllerProvider.notifier).createItem(input);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Item added successfully.')),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Add Item')),
      body: ItemForm(
        submitLabel: 'Save Item',
        isSubmitting: _isSubmitting,
        errorMessage: _errorMessage,
        onSubmit: _createItem,
      ),
    );
  }
}
