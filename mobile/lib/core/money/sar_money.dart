/// Decimal-safe monetary helper for SAR (and 2-decimal currencies) backed by
/// integer minor units (halalas: 100 minor units = 1.00 SAR).
///
/// Avoids binary floating-point drift in parsing, addition, subtraction,
/// comparison, and display formatting.
class SarMoney {
  SarMoney._();

  static const int scaleFactor = 100;

  static const Map<String, String> _arabicDigits = {
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
    '۰': '0',
    '۱': '1',
    '۲': '2',
    '۳': '3',
    '۴': '4',
    '۵': '5',
    '۶': '6',
    '۷': '7',
    '۸': '8',
    '۹': '9',
  };

  /// Normalizes Arabic-Indic numerals, Arabic decimal/thousands separators,
  /// and surrounding whitespace into an ASCII decimal candidate.
  static String normalizeNumericText(String raw) {
    final buffer = StringBuffer();
    for (final rune in raw.trim().runes) {
      final ch = String.fromCharCode(rune);
      if (_arabicDigits.containsKey(ch)) {
        buffer.write(_arabicDigits[ch]);
      } else if (ch == '٫') {
        buffer.write('.');
      } else if (ch == ',' || ch == '٬' || ch == ' ' || ch == '_') {
        // Ignore thousands separators and spaces.
      } else {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  /// Strictly parses a user-entered monetary string into non-negative minor
  /// units (halalas). Accepts at most 2 fractional digits and rejects signs
  /// or malformed text.
  static int? tryParseStrictInputMinor(String raw) {
    final normalized = normalizeNumericText(raw);
    if (normalized.isEmpty) return null;
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(normalized);
    if (match == null) return null;

    final major = int.tryParse(match.group(1)!);
    if (major == null) return null;
    final fracRaw = match.group(2) ?? '';
    final fracPadded = fracRaw.padRight(2, '0');
    final minor = int.tryParse(fracPadded);
    if (minor == null) return null;

    return major * scaleFactor + minor;
  }

  /// Parses JSON / API values (`int`, `double`, `String`) into integer minor
  /// units without binary float multiplication drift.
  static int? tryParseMinor(Object? raw) {
    if (raw == null) return null;
    if (raw is int) return raw * scaleFactor;
    if (raw is double) {
      if (!raw.isFinite) return null;
      return _parseDecimalStringRounded(raw.toStringAsFixed(6));
    }
    if (raw is String) {
      final normalized = normalizeNumericText(raw);
      if (normalized.isEmpty) return null;
      return _parseDecimalStringRounded(normalized);
    }
    return null;
  }

  static int parseMinorOrZero(Object? raw) => tryParseMinor(raw) ?? 0;

  static int _parseDecimalStringRounded(String text) {
    final match = RegExp(r'^([+-]?)(\d+)(?:\.(\d+))?$').firstMatch(text);
    if (match == null) return 0;

    final negative = match.group(1) == '-';
    final major = int.parse(match.group(2)!);
    final frac = match.group(3) ?? '';

    int minor;
    if (frac.isEmpty) {
      minor = 0;
    } else if (frac.length == 1) {
      minor = int.parse(frac) * 10;
    } else if (frac.length == 2) {
      minor = int.parse(frac);
    } else {
      minor = int.parse(frac.substring(0, 2));
      final thirdDigit = int.parse(frac[2]);
      if (thirdDigit >= 5) {
        minor += 1;
      }
    }

    final total = major * scaleFactor + minor;
    return negative ? -total : total;
  }

  /// Formats integer minor units as a fixed 2-decimal string (e.g. `1234.50`).
  static String formatMinor(int minorUnits, {bool withCommas = false}) {
    final negative = minorUnits < 0;
    final absMinor = minorUnits.abs();
    final major = absMinor ~/ scaleFactor;
    final frac = (absMinor % scaleFactor).toString().padLeft(2, '0');
    final majorStr = withCommas ? _insertCommas(major.toString()) : major.toString();
    return '${negative ? '-' : ''}$majorStr.$frac';
  }

  /// Converts minor units to a canonical decimal string for API serialization.
  static String toApiDecimalString(int minorUnits) => formatMinor(minorUnits);

  /// Converts minor units to a JSON numeric value matching exact 2-decimal text
  /// for legacy API DTOs expecting a JSON number (bound to C# `decimal`).
  static double toApiJsonNumber(int minorUnits) =>
      double.parse(formatMinor(minorUnits));

  static int add(int aMinor, int bMinor) => aMinor + bMinor;

  static String _insertCommas(String digits) {
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final remaining = digits.length - i;
      if (i > 0 && remaining % 3 == 0) {
        buf.write(',');
      }
      buf.write(digits[i]);
    }
    return buf.toString();
  }
}
