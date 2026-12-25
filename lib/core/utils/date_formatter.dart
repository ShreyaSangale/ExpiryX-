import 'package:intl/intl.dart';

/// Date formatting and PostgreSQL `date` serialization helpers.
class DateFormatter {
  DateFormatter._();

  static final DateFormat _displayFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _isoDateFormat = DateFormat('yyyy-MM-dd');

  /// Normalizes a [DateTime] to local midnight (`year`, `month`, `day`).
  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Formats a [DateTime] for display in UI (e.g., `14 Dec 2026`).
  static String formatDisplay(DateTime date) =>
      _displayFormat.format(dateOnly(date));

  /// Formats a [DateTime] as a PostgreSQL `date` string (`yyyy-MM-dd`).
  static String toIsoDateString(DateTime date) =>
      _isoDateFormat.format(dateOnly(date));

  /// Parses a strict `yyyy-MM-dd` or ISO-8601 date string into a local date-only
  /// [DateTime], or returns `null` if invalid.
  static DateTime? tryParseStrictDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    if (match != null) {
      final year = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final day = int.parse(match.group(3)!);
      if (month < 1 || month > 12 || day < 1 || day > 31) {
        return null;
      }
      final candidate = DateTime(year, month, day);
      if (candidate.year != year ||
          candidate.month != month ||
          candidate.day != day) {
        return null;
      }
      return candidate;
    }

    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) {
      return null;
    }
    return dateOnly(parsed);
  }
}
