/// Normalizes printed expiry-date snippets extracted by future OCR engines
/// into date-only [DateTime] values.
class OcrDateNormalizer {
  const OcrDateNormalizer._();

  static const Map<String, int> _monthNames = {
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

  /// Attempts to extract and normalize an expiry date from [rawText].
  /// Returns `null` when no valid calendar date is recognized.
  static DateTime? normalize(String rawText) {
    final cleaned = rawText.trim();
    if (cleaned.isEmpty) return null;

    // 1. ISO YYYY-MM-DD or YYYY/MM/DD
    final isoMatch = RegExp(
      r'\b(\d{4})[-/](\d{1,2})[-/](\d{1,2})\b',
    ).firstMatch(cleaned);
    if (isoMatch != null) {
      return _validDate(
        int.parse(isoMatch.group(1)!),
        int.parse(isoMatch.group(2)!),
        int.parse(isoMatch.group(3)!),
      );
    }

    // 2. DD/MM/YYYY or DD-MM-YYYY or DD.MM.YYYY
    final dmyMatch = RegExp(
      r'\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})\b',
    ).firstMatch(cleaned);
    if (dmyMatch != null) {
      return _validDate(
        int.parse(dmyMatch.group(3)!),
        int.parse(dmyMatch.group(2)!),
        int.parse(dmyMatch.group(1)!),
      );
    }

    // 3. DD MMM YYYY (e.g. 25 Dec 2026)
    final dMonthYMatch = RegExp(
      r'\b(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{4})\b',
    ).firstMatch(cleaned);
    if (dMonthYMatch != null) {
      final month = _monthNames[dMonthYMatch.group(2)!.toLowerCase()];
      if (month != null) {
        return _validDate(
          int.parse(dMonthYMatch.group(3)!),
          month,
          int.parse(dMonthYMatch.group(1)!),
        );
      }
    }

    // 4. Month/Year (MM/YYYY or MM-YYYY) -> end of that month
    final myMatch = RegExp(
      r'\b(\d{1,2})[-/](\d{4})\b',
    ).firstMatch(cleaned);
    if (myMatch != null) {
      final month = int.parse(myMatch.group(1)!);
      final year = int.parse(myMatch.group(2)!);
      if (month >= 1 && month <= 12) {
        return _lastDayOfMonth(year, month);
      }
    }

    // 5. MMM YYYY (e.g. Dec 2026) -> end of that month
    final monthYMatch = RegExp(
      r'\b([A-Za-z]{3,9})\s+(\d{4})\b',
    ).firstMatch(cleaned);
    if (monthYMatch != null) {
      final month = _monthNames[monthYMatch.group(1)!.toLowerCase()];
      if (month != null) {
        final year = int.parse(monthYMatch.group(2)!);
        return _lastDayOfMonth(year, month);
      }
    }

    return null;
  }

  static DateTime? _validDate(int year, int month, int day) {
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

  static DateTime _lastDayOfMonth(int year, int month) {
    // Day 0 of next month resolves to last day of `month`.
    return DateTime(year, month + 1, 0);
  }
}
