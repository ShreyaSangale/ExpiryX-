import 'date_formatter.dart';

/// Shared form and domain validation functions for ExpiryX.
class Validators {
  Validators._();

  static const int maxNameLength = 120;
  static const int maxNotesLength = 1000;
  static const int maxFutureYears = 50;

  /// Validates an item name (required, non-blank, max 120 chars).
  static String? validateItemName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Product name is required.';
    }
    if (trimmed.length > maxNameLength) {
      return 'Product name must be at most $maxNameLength characters.';
    }
    return null;
  }

  /// Validates a positive integer quantity.
  static String? validateQuantity(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Quantity is required.';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed <= 0) {
      return 'Quantity must be a whole number greater than 0.';
    }
    return null;
  }

  /// Validates optional item notes length.
  static String? validateNotes(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }
    if (value.length > maxNotesLength) {
      return 'Notes must be at most $maxNotesLength characters.';
    }
    return null;
  }

  /// Validates a selected [DateTime] expiry date against [referenceDate]
  /// (defaults to today).
  ///
  /// When [allowPast] is `false`, dates strictly earlier than today are rejected.
  static String? validateExpiryDate(
    DateTime? date, {
    DateTime? referenceDate,
    bool allowPast = false,
  }) {
    if (date == null) {
      return 'Expiry date is required.';
    }

    final normalizedDate = DateFormatter.dateOnly(date);
    final today = DateFormatter.dateOnly(referenceDate ?? DateTime.now());

    if (!allowPast && normalizedDate.isBefore(today)) {
      return 'Expiry date cannot be in the past.';
    }

    final maxAllowedDate = DateTime(
      today.year + maxFutureYears,
      today.month,
      today.day,
    );
    if (normalizedDate.isAfter(maxAllowedDate)) {
      return 'Expiry date cannot be more than $maxFutureYears years ahead.';
    }

    return null;
  }

  /// Validates a raw `yyyy-MM-dd` expiry date string.
  static String? validateExpiryDateText(
    String? raw, {
    DateTime? referenceDate,
    bool allowPast = false,
  }) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Expiry date is required.';
    }
    final parsed = DateFormatter.tryParseStrictDate(trimmed);
    if (parsed == null) {
      return 'Enter a valid expiry date (YYYY-MM-DD).';
    }
    return validateExpiryDate(
      parsed,
      referenceDate: referenceDate,
      allowPast: allowPast,
    );
  }

  /// Validates an email address for authentication forms.
  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Email is required.';
    }
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  /// Validates a password for authentication forms.
  static String? validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) {
      return 'Password is required.';
    }
    if (password.length < 6) {
      return 'Password must be at least 6 characters.';
    }
    return null;
  }
}
