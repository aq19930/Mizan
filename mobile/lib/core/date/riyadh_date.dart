/// Riyadh (`Asia/Riyadh`, permanent UTC+03:00, no DST) calendar-day helpers.
///
/// Commitment/bill due dates represent a calendar day in Riyadh serialized as
/// UTC midnight (`YYYY-MM-DDT00:00:00.000Z`) so date-only choices such as
/// `2026-03-01` or `2026-01-31` never shift backward into the previous day when
/// serialized or parsed across timezones.
class RiyadhDate {
  RiyadhDate._();

  static const Duration offset = Duration(hours: 3);

  /// Returns today's calendar day in Riyadh as UTC midnight.
  static DateTime todayInRiyadh({DateTime? now}) {
    final instant = (now ?? DateTime.now()).toUtc();
    return fromInstantToRiyadhDayUtc(instant);
  }

  /// Converts an exact UTC/local instant to its Riyadh calendar day at UTC midnight.
  static DateTime fromInstantToRiyadhDayUtc(DateTime instant) {
    final riyadh = instant.toUtc().add(offset);
    return DateTime.utc(riyadh.year, riyadh.month, riyadh.day);
  }

  /// Preserves the picked calendar year/month/day directly as UTC midnight
  /// without applying local-to-UTC offset subtraction.
  static DateTime calendarDayAsUtcMidnight(DateTime picked) {
    return DateTime.utc(picked.year, picked.month, picked.day);
  }

  /// Serializes a calendar day as `YYYY-MM-DDT00:00:00.000Z`.
  static String formatCalendarDayIsoUtc(DateTime picked) {
    return calendarDayAsUtcMidnight(picked).toIso8601String();
  }

  /// Formats a calendar day as `YYYY-MM-DD`.
  static String formatIsoDateOnly(DateTime date) {
    final d = calendarDayAsUtcMidnight(date);
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  /// Parses server-returned commitment/occurrence dates safely into UTC midnight
  /// for the exact calendar day, guarding against server timestamps that omit
  /// the trailing `Z` UTC marker (FIN-014/FIN-019).
  static DateTime parseCalendarDay(String? raw, {DateTime? fallback}) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) {
      return calendarDayAsUtcMidnight(fallback ?? todayInRiyadh());
    }

    // Extract explicit ISO calendar date prefix `YYYY-MM-DD` when present and
    // either date-only, UTC (`Z`), or unmarked timestamp (no offset).
    final dateOnlyOrUnmarked = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?(Z)?)?$',
      caseSensitive: false,
    ).firstMatch(text);
    if (dateOnlyOrUnmarked != null) {
      final year = int.parse(dateOnlyOrUnmarked.group(1)!);
      final month = int.parse(dateOnlyOrUnmarked.group(2)!);
      final day = int.parse(dateOnlyOrUnmarked.group(3)!);
      return DateTime.utc(year, month, day);
    }

    // For timestamps carrying an explicit timezone offset (e.g. `+03:00`),
    // convert to Riyadh civil day.
    final parsed = DateTime.tryParse(text);
    if (parsed != null) {
      return fromInstantToRiyadhDayUtc(parsed);
    }

    return calendarDayAsUtcMidnight(fallback ?? todayInRiyadh());
  }

  /// Whole calendar-day difference from Riyadh today to [target].
  static int daysUntilCalendarDay(DateTime target, {DateTime? now}) {
    final today = todayInRiyadh(now: now);
    final due = calendarDayAsUtcMidnight(target);
    return due.difference(today).inDays;
  }
}
