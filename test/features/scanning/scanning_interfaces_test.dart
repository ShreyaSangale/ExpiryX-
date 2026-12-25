import 'package:expiryx/core/errors/app_exception.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/scanning/barcode/barcode_scan_result.dart';
import 'package:expiryx/features/scanning/barcode/barcode_scanner_service.dart';
import 'package:expiryx/features/scanning/ocr/expiry_ocr_service.dart';
import 'package:expiryx/features/scanning/ocr/ocr_date_normalizer.dart';
import 'package:expiryx/features/scanning/ocr/ocr_scan_result.dart';
import 'package:expiryx/features/scanning/presentation/scanning_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockHardwareBarcodeService extends StubBarcodeScannerService {
  _MockHardwareBarcodeService({super.localCatalog});

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<BarcodeCaptureResult?> captureBarcode() async {
    return BarcodeCaptureResult(
      rawValue: '8901234567890',
      symbology: BarcodeSymbology.ean13,
      capturedAt: DateTime(2026, 12, 24),
    );
  }
}

class _MockOcrService extends StubExpiryOcrService {
  const _MockOcrService();

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<CapturedLabelImage?> captureProductLabel() async {
    return CapturedLabelImage(
      imagePath: '/tmp/label.jpg',
      capturedAt: DateTime(2026, 12, 24),
    );
  }

  @override
  Future<OcrExtractionResult> extractExpiryDate(CapturedLabelImage image) async {
    const raw = 'BEST BEFORE 25/03/2027';
    return OcrExtractionResult(
      rawText: raw,
      matchedDateToken: '25/03/2027',
      normalizedExpiryDate: normalizeExtractedDate(raw),
      confidence: 0.94,
      requiresUserConfirmation: true,
    );
  }
}

void main() {
  group('BarcodeScannerService extension interface', () {
    test('stub identifies local catalog entries and fails cleanly on empty code',
        () async {
      final service = StubBarcodeScannerService(
        localCatalog: {
          '012345678905': const BarcodeProductLookupResult(
            barcode: '012345678905',
            found: true,
            productName: 'Oat Milk 1L',
            brand: 'ExpiryFarm',
            suggestedCategory: ItemCategory.food,
          ),
        },
      );

      expect(await service.isSupported(), isFalse);
      await expectLater(
        service.captureBarcode(),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        service.identifyProduct('   '),
        throwsA(isA<AppException>()),
      );

      final known = await service.identifyProduct('012345678905');
      expect(known.found, isTrue);
      expect(known.productName, 'Oat Milk 1L');
      expect(known.suggestedCategory, ItemCategory.food);

      final unknown = await service.identifyProduct('999999999999');
      expect(unknown.found, isFalse);
      expect(unknown.productName, isNull);
    });

    test('prepares BarcodeItemDraft requiring expiry date before ItemInput',
        () async {
      final container = ProviderContainer(
        overrides: [
          barcodeScannerServiceProvider.overrideWithValue(
            _MockHardwareBarcodeService(
              localCatalog: {
                '8901234567890': const BarcodeProductLookupResult(
                  barcode: '8901234567890',
                  found: true,
                  productName: 'Vitamin C Tablets',
                  suggestedCategory: ItemCategory.medicine,
                ),
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final service = container.read(barcodeScannerServiceProvider);
      expect(await service.isSupported(), isTrue);

      final draft = await service.scanAndPrepareDraft();
      expect(draft, isNotNull);
      expect(draft!.name, 'Vitamin C Tablets');
      expect(draft.category, ItemCategory.medicine);
      expect(draft.expiryDate, isNull);

      // Cannot persist until user supplies an expiry date.
      expect(() => draft.toItemInput(), throwsA(isA<AppException>()));

      final input = draft.toItemInput(
        overrideExpiryDate: DateTime(2027, 6, 30),
        overrideQuantity: 2,
      );
      expect(input.name, 'Vitamin C Tablets');
      expect(input.expiryDate, DateTime(2027, 6, 30));
      expect(input.quantity, 2);
    });
  });

  group('ExpiryOcrService & OcrDateNormalizer extension interface', () {
    test('normalizes common printed expiry date formats and rejects invalid ones',
        () {
      expect(
        OcrDateNormalizer.normalize('EXP: 2027-05-20'),
        DateTime(2027, 5, 20),
      );
      expect(
        OcrDateNormalizer.normalize('BB 25/12/2026'),
        DateTime(2026, 12, 25),
      );
      expect(
        OcrDateNormalizer.normalize('Use By 14-02-2027'),
        DateTime(2027, 2, 14),
      );
      expect(
        OcrDateNormalizer.normalize('EXP 25 Dec 2026'),
        DateTime(2026, 12, 25),
      );
      expect(
        OcrDateNormalizer.normalize('EXP 02/2026'),
        DateTime(2026, 2, 28),
      );
      expect(
        OcrDateNormalizer.normalize('Best Before Dec 2026'),
        DateTime(2026, 12, 31),
      );
      expect(OcrDateNormalizer.normalize('30/02/2026'), isNull);
      expect(OcrDateNormalizer.normalize('No date here'), isNull);
    });

    test('enforces user confirmation before converting OCR draft to ItemInput',
        () async {
      final container = ProviderContainer(
        overrides: [
          expiryOcrServiceProvider.overrideWithValue(const _MockOcrService()),
        ],
      );
      addTearDown(container.dispose);

      final ocrService = container.read(expiryOcrServiceProvider);
      expect(await ocrService.isSupported(), isTrue);

      final draft = await ocrService.scanLabelForConfirmation();
      expect(draft, isNotNull);
      expect(draft!.confirmedByUser, isFalse);
      expect(draft.effectiveExpiryDate, DateTime(2027, 3, 25));

      // Saving before user confirmation is blocked.
      expect(
        () => draft.toItemInput(
          name: 'Almond Butter',
          category: ItemCategory.food,
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('confirmation'),
          ),
        ),
      );

      // Explicit confirmation allows conversion to ItemInput.
      final confirmed = draft.confirm();
      final input = confirmed.toItemInput(
        name: 'Almond Butter',
        category: ItemCategory.food,
        quantity: 1,
      );
      expect(input.name, 'Almond Butter');
      expect(input.expiryDate, DateTime(2027, 3, 25));
    });
  });
}
