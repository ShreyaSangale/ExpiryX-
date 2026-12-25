import '../../../core/errors/app_exception.dart';
import '../../items/domain/item_category.dart';
import 'barcode_scan_result.dart';

/// Modular extension interface for future barcode scanning and product lookup.
abstract class BarcodeScannerService {
  /// Whether barcode scanning is available in the current build/device.
  Future<bool> isSupported();

  /// Captures a barcode from the camera or returns `null` if cancelled.
  Future<BarcodeCaptureResult?> captureBarcode();

  /// Looks up product metadata for [barcode] without requiring an external
  /// product API in Milestone 4.
  Future<BarcodeProductLookupResult> identifyProduct(String barcode);

  /// Orchestrates barcode capture, product name retrieval, and draft
  /// preparation for manual expiry date entry.
  Future<BarcodeItemDraft?> scanAndPrepareDraft({DateTime? expiryDate});
}

/// Default Milestone 4 implementation backed by an optional in-memory catalog
/// so no external barcode API or camera plugin is required yet.
class StubBarcodeScannerService implements BarcodeScannerService {
  StubBarcodeScannerService({
    Map<String, BarcodeProductLookupResult>? localCatalog,
  }) : _localCatalog = localCatalog ?? const {};

  final Map<String, BarcodeProductLookupResult> _localCatalog;

  @override
  Future<bool> isSupported() async => false;

  @override
  Future<BarcodeCaptureResult?> captureBarcode() async {
    throw const AppException(
      'Barcode scanning camera integration is scheduled for a future update.',
    );
  }

  @override
  Future<BarcodeProductLookupResult> identifyProduct(String barcode) async {
    final normalized = barcode.trim();
    if (normalized.isEmpty) {
      throw const AppException('Barcode value cannot be empty.');
    }
    final cached = _localCatalog[normalized];
    if (cached != null) {
      return cached;
    }
    return BarcodeProductLookupResult(
      barcode: normalized,
      found: false,
      suggestedCategory: ItemCategory.other,
    );
  }

  @override
  Future<BarcodeItemDraft?> scanAndPrepareDraft({DateTime? expiryDate}) async {
    final captured = await captureBarcode();
    if (captured == null) {
      return null;
    }
    final lookup = await identifyProduct(captured.rawValue);
    return BarcodeItemDraft(
      barcode: captured.rawValue,
      name: lookup.productName ?? '',
      category: lookup.suggestedCategory ?? ItemCategory.other,
      expiryDate: expiryDate ?? lookup.suggestedExpiryDate,
      notes: lookup.notes,
    );
  }
}
