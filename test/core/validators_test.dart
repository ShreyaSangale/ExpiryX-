import 'package:expiryx/core/utils/date_formatter.dart';
import 'package:expiryx/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final referenceDate = DateTime(2026, 12, 14);

  group('Validators - required fields', () {
    test('rejects empty and whitespace-only item names', () {
      expect(Validators.validateItemName(null), isNotNull);
      expect(Validators.validateItemName(''), isNotNull);
      expect(Validators.validateItemName('   '), isNotNull);
    });

    test('accepts valid item name and rejects overly long name', () {
      expect(Validators.validateItemName('Milk'), isNull);
      expect(
        Validators.validateItemName('a' * (Validators.maxNameLength + 1)),
        isNotNull,
      );
    });

    test('validates quantity as positive integer', () {
      expect(Validators.validateQuantity(null), isNotNull);
      expect(Validators.validateQuantity(''), isNotNull);
      expect(Validators.validateQuantity('0'), isNotNull);
      expect(Validators.validateQuantity('-3'), isNotNull);
      expect(Validators.validateQuantity('abc'), isNotNull);
      expect(Validators.validateQuantity('1.5'), isNotNull);
      expect(Validators.validateQuantity('1'), isNull);
      expect(Validators.validateQuantity('12'), isNull);
    });

    test('validates email and password fields', () {
      expect(Validators.validateEmail(''), isNotNull);
      expect(Validators.validateEmail('invalid-email'), isNotNull);
      expect(Validators.validateEmail('user@example.com'), isNull);

      expect(Validators.validatePassword(''), isNotNull);
      expect(Validators.validatePassword('12345'), isNotNull);
      expect(Validators.validatePassword('123456'), isNull);
    });
  });

  group('Validators - expiry dates', () {
    test('rejects missing expiry date', () {
      expect(
        Validators.validateExpiryDate(null, referenceDate: referenceDate),
        'Expiry date is required.',
      );
      expect(
        Validators.validateExpiryDateText('', referenceDate: referenceDate),
        'Expiry date is required.',
      );
    });

    test('rejects malformed or impossible calendar dates', () {
      expect(
        Validators.validateExpiryDateText(
          'not-a-date',
          referenceDate: referenceDate,
        ),
        isNotNull,
      );
      expect(
        Validators.validateExpiryDateText(
          '2026-02-30',
          referenceDate: referenceDate,
        ),
        isNotNull,
      );
      expect(
        Validators.validateExpiryDateText(
          '2026-13-01',
          referenceDate: referenceDate,
        ),
        isNotNull,
      );
      expect(DateFormatter.tryParseStrictDate('2026-02-29'), isNull);
    });

    test('rejects past expiry dates when allowPast is false', () {
      expect(
        Validators.validateExpiryDate(
          DateTime(2026, 12, 13),
          referenceDate: referenceDate,
        ),
        'Expiry date cannot be in the past.',
      );
      expect(
        Validators.validateExpiryDateText(
          '2026-12-13',
          referenceDate: referenceDate,
        ),
        'Expiry date cannot be in the past.',
      );
    });

    test('accepts today and future dates within allowed range', () {
      expect(
        Validators.validateExpiryDate(
          DateTime(2026, 12, 14),
          referenceDate: referenceDate,
        ),
        isNull,
      );
      expect(
        Validators.validateExpiryDateText(
          '2027-01-15',
          referenceDate: referenceDate,
        ),
        isNull,
      );
    });

    test('rejects dates more than 50 years in the future', () {
      expect(
        Validators.validateExpiryDate(
          DateTime(2077, 1, 1),
          referenceDate: referenceDate,
        ),
        isNotNull,
      );
    });
  });
}
