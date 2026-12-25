import '../../../core/errors/app_exception.dart';
import '../../items/domain/item.dart';
import '../../items/domain/item_category.dart';

/// Supported barcode symbologies for future camera scanner implementations.
enum BarcodeSymbology {
  ean13,
  ean8,
  upcA,
  upcE,
  code128,
  qr,
  unknown,
}

/// Raw barcode value captured from a camera or hardware scanner.
class BarcodeCaptureResult {
  const BarcodeCaptureResult({
    required this.rawValue,
    this.symbology = BarcodeSymbology.unknown,
    required this.capturedAt,
  });

  final String rawValue;
  final BarcodeSymbology symbology;
  final DateTime capturedAt;
}

/// Product metadata resolved from a barcode lookup provider or local catalog.
class BarcodeProductLookupResult {
  const BarcodeProductLookupResult({
    required this.barcode,
    required this.found,
    this.productName,
    this.brand,
    this.suggestedCategory,
    this.suggestedExpiryDate,
    this.notes,
  });

  final String barcode;
  final bool found;
  final String? productName;
  final String? brand;
  final ItemCategory? suggestedCategory;
  final DateTime? suggestedExpiryDate;
  final String? notes;
}

/// Pre-filled draft built from a scanned barcode awaiting expiry date entry
/// and user confirmation before persistence.
class BarcodeItemDraft {
  const BarcodeItemDraft({
    required this.barcode,
    required this.name,
    this.category = ItemCategory.other,
    this.expiryDate,
    this.quantity = 1,
    this.notes,
  });

  final String barcode;
  final String name;
  final ItemCategory category;
  final DateTime? expiryDate;
  final int quantity;
  final String? notes;

  /// Converts the draft into a persistable [ItemInput] once expiry date and
  /// product name are supplied.
  ItemInput toItemInput({
    String? overrideName,
    ItemCategory? overrideCategory,
    DateTime? overrideExpiryDate,
    int? overrideQuantity,
    String? overrideNotes,
  }) {
    final effectiveName = (overrideName ?? name).trim();
    if (effectiveName.isEmpty) {
      throw const AppException(
        'Product name is required before saving a scanned item.',
      );
    }
    final effectiveExpiryDate = overrideExpiryDate ?? expiryDate;
    if (effectiveExpiryDate == null) {
      throw const AppException(
        'Please enter an expiry date for the scanned product.',
      );
    }
    return ItemInput(
      name: effectiveName,
      category: overrideCategory ?? category,
      expiryDate: effectiveExpiryDate,
      quantity: overrideQuantity ?? quantity,
      notes: overrideNotes ?? notes,
    );
  }
}
