import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/validators.dart';
import '../../domain/item.dart';
import '../../domain/item_category.dart';

/// Reusable validated form shared by Add Item and Edit Item screens.
class ItemForm extends StatefulWidget {
  const ItemForm({
    super.key,
    this.initialItem,
    required this.submitLabel,
    required this.onSubmit,
    this.isSubmitting = false,
    this.errorMessage,
    this.allowPastExpiry = false,
  });

  final Item? initialItem;
  final String submitLabel;
  final Future<void> Function(ItemInput input) onSubmit;
  final bool isSubmitting;
  final String? errorMessage;
  final bool allowPastExpiry;

  @override
  State<ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<ItemForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _expiryDateController;
  late final TextEditingController _quantityController;
  late final TextEditingController _notesController;
  late ItemCategory _selectedCategory;

  @override
  void initState() {
    super.initState();
    final item = widget.initialItem;
    _nameController = TextEditingController(text: item?.name ?? '');
    _expiryDateController = TextEditingController(
      text: item != null
          ? DateFormatter.toIsoDateString(item.expiryDate)
          : '',
    );
    _quantityController = TextEditingController(
      text: (item?.quantity ?? 1).toString(),
    );
    _notesController = TextEditingController(text: item?.notes ?? '');
    _selectedCategory = item?.category ?? ItemCategory.food;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _expiryDateController.dispose();
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiryDate() async {
    final today = DateFormatter.dateOnly(DateTime.now());
    final parsedCurrent =
        DateFormatter.tryParseStrictDate(_expiryDateController.text);
    final initialDate = parsedCurrent != null && !parsedCurrent.isBefore(today)
        ? parsedCurrent
        : today;

    final firstDate = widget.allowPastExpiry
        ? DateTime(today.year - 10, today.month, today.day)
        : today;
    final lastDate = DateTime(
      today.year + Validators.maxFutureYears,
      today.month,
      today.day,
    );

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(firstDate) ? firstDate : initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (picked != null && mounted) {
      setState(() {
        _expiryDateController.text = DateFormatter.toIsoDateString(picked);
      });
    }
  }

  String? _validateExpiry(String? value) {
    final existingDate = widget.initialItem?.expiryDate;
    final parsed = value == null
        ? null
        : DateFormatter.tryParseStrictDate(value);

    final unchangedExistingDate = existingDate != null &&
        parsed != null &&
        DateFormatter.dateOnly(existingDate) == parsed;

    return Validators.validateExpiryDateText(
      value,
      allowPast: widget.allowPastExpiry || unchangedExistingDate,
    );
  }

  Future<void> _handleSubmit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final parsedDate =
        DateFormatter.tryParseStrictDate(_expiryDateController.text)!;
    final quantity = int.parse(_quantityController.text.trim());

    final input = ItemInput(
      name: _nameController.text.trim(),
      category: _selectedCategory,
      expiryDate: parsedDate,
      quantity: quantity,
      notes: _notesController.text,
    );

    await widget.onSubmit(input);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.errorMessage!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              key: const Key('item_name_field'),
              controller: _nameController,
              enabled: !widget.isSubmitting,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Product Name *',
                hintText: 'e.g. Organic Whole Milk',
                prefixIcon: Icon(Icons.label_outline),
              ),
              validator: Validators.validateItemName,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<ItemCategory>(
              key: const Key('item_category_field'),
              initialValue: _selectedCategory,
              decoration: const InputDecoration(
                labelText: 'Category *',
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: ItemCategory.values
                  .map(
                    (category) => DropdownMenuItem<ItemCategory>(
                      value: category,
                      child: Text(category.label),
                    ),
                  )
                  .toList(),
              onChanged: widget.isSubmitting
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _selectedCategory = value);
                      }
                    },
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('item_expiry_date_field'),
              controller: _expiryDateController,
              enabled: !widget.isSubmitting,
              keyboardType: TextInputType.datetime,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Expiry Date (YYYY-MM-DD) *',
                hintText: '2026-12-31',
                prefixIcon: const Icon(Icons.event_outlined),
                suffixIcon: IconButton(
                  key: const Key('item_date_picker_button'),
                  tooltip: 'Select expiry date',
                  onPressed: widget.isSubmitting ? null : _pickExpiryDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                ),
              ),
              validator: _validateExpiry,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('item_quantity_field'),
              controller: _quantityController,
              enabled: !widget.isSubmitting,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Quantity *',
                hintText: '1',
                prefixIcon: Icon(Icons.numbers_outlined),
              ),
              validator: Validators.validateQuantity,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('item_notes_field'),
              controller: _notesController,
              enabled: !widget.isSubmitting,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notes (Optional)',
                hintText: 'Storage instructions or batch details',
                alignLabelWithHint: true,
                prefixIcon: Icon(Icons.notes_outlined),
              ),
              validator: Validators.validateNotes,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('item_submit_button'),
              onPressed: widget.isSubmitting ? null : _handleSubmit,
              icon: widget.isSubmitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(widget.submitLabel),
            ),
          ],
        ),
      ),
    );
  }
}
