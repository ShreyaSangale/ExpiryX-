import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../barcode/barcode_scanner_service.dart';
import '../ocr/expiry_ocr_service.dart';

/// Replaceable provider for future barcode scanner implementations.
final barcodeScannerServiceProvider = Provider<BarcodeScannerService>((ref) {
  return StubBarcodeScannerService();
});

/// Replaceable provider for future product-label OCR implementations.
final expiryOcrServiceProvider = Provider<ExpiryOcrService>((ref) {
  return const StubExpiryOcrService();
});
