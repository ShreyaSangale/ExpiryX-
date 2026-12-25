import '../../../core/errors/app_exception.dart';
import '../../items/domain/item.dart';
import '../../items/domain/item_category.dart';

/// Image metadata produced by capturing a product label for OCR.
class CapturedLabelImage {
  const CapturedLabelImage({
    required this.imagePath,
    required this.capturedAt,
  });

  final String imagePath;
  final DateTime capturedAt;
}

/// Output of OCR expiry-date extraction prior to user confirmation.
class OcrExtractionResult {
  const OcrExtractionResult({
    required this.rawText,
    this.matchedDateToken,
    this.normalizedExpiryDate,
    this.confidence = 0.0,
    this.requiresUserConfirmation = true,
  });

  final String rawText;
  final String? matchedDateToken;
  final DateTime? normalizedExpiryDate;
  final double confidence;
  final bool requiresUserConfirmation;
}

/// Pending OCR draft requiring explicit user confirmation before persistence.
class OcrItemConfirmationDraft {
  const OcrItemConfirmationDraft({
    required this.extraction,
    this.confirmedByUser = false,
    this.confirmedExpiryDate,
  });

  final OcrExtractionResult extraction;
  final bool confirmedByUser;
  final DateTime? confirmedExpiryDate;

  DateTime? get effectiveExpiryDate =>
      confirmedExpiryDate ?? extraction.normalizedExpiryDate;

  OcrItemConfirmationDraft confirm({DateTime? overrideExpiryDate}) {
    final chosenDate = overrideExpiryDate ?? effectiveExpiryDate;
    if (chosenDate == null) {
      throw const AppException(
        'A valid expiry date must be selected before confirming OCR scan.',
      );
    }
    return OcrItemConfirmationDraft(
      extraction: extraction,
      confirmedByUser: true,
      confirmedExpiryDate: chosenDate,
    );
  }

  /// Builds an [ItemInput] only after explicit user confirmation.
  ItemInput toItemInput({
    required String name,
    required ItemCategory category,
    int quantity = 1,
    String? notes,
  }) {
    if (extraction.requiresUserConfirmation && !confirmedByUser) {
      throw const AppException(
        'User confirmation is required before saving an OCR-extracted date.',
      );
    }
    final expiry = effectiveExpiryDate;
    if (expiry == null) {
      throw const AppException('No valid expiry date was extracted.');
    }
    return ItemInput(
      name: name,
      category: category,
      expiryDate: expiry,
      quantity: quantity,
      notes: notes,
    );
  }
}
