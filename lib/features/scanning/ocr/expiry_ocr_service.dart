import '../../../core/errors/app_exception.dart';
import 'ocr_date_normalizer.dart';
import 'ocr_scan_result.dart';

/// Modular extension interface for future product-label OCR expiry extraction.
abstract class ExpiryOcrService {
  /// Whether on-device OCR scanning is enabled in the current build.
  Future<bool> isSupported();

  /// Captures a product label image or returns `null` if cancelled.
  Future<CapturedLabelImage?> captureProductLabel();

  /// Extracts candidate expiry-date text and normalizes it for user review.
  Future<OcrExtractionResult> extractExpiryDate(CapturedLabelImage image);

  /// Normalizes a raw OCR date string into a calendar [DateTime].
  DateTime? normalizeExtractedDate(String rawDateText);

  /// Orchestrates image capture, text extraction, and confirmation draft setup.
  Future<OcrItemConfirmationDraft?> scanLabelForConfirmation();
}

/// Default Milestone 4 OCR stub delegating date normalization to
/// [OcrDateNormalizer] while leaving ML OCR engine integration decoupled.
class StubExpiryOcrService implements ExpiryOcrService {
  const StubExpiryOcrService();

  @override
  Future<bool> isSupported() async => false;

  @override
  Future<CapturedLabelImage?> captureProductLabel() async {
    throw const AppException(
      'OCR product label scanning is scheduled for a future update.',
    );
  }

  @override
  Future<OcrExtractionResult> extractExpiryDate(CapturedLabelImage image) async {
    throw const AppException(
      'OCR text extraction engine is not configured in this release.',
    );
  }

  @override
  DateTime? normalizeExtractedDate(String rawDateText) {
    return OcrDateNormalizer.normalize(rawDateText);
  }

  @override
  Future<OcrItemConfirmationDraft?> scanLabelForConfirmation() async {
    final image = await captureProductLabel();
    if (image == null) {
      return null;
    }
    final extraction = await extractExpiryDate(image);
    return OcrItemConfirmationDraft(
      extraction: extraction,
      confirmedByUser: false,
    );
  }
}
