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
  /// for the exact Riyadh calendar day, guarding against both:
  /// - unmarked UTC midnight timestamps lacking `Z` (FIN-014/FIN-019), e.g.
  ///   `2027-03-01T00:00:00` -> `2027-03-01`, and
  /// - legacy rows saved as Riyadh midnight in UTC (`21:00:00` of the previous
  ///   UTC day, with or without `Z`), e.g. `2027-02-28T21:00:00` -> `2027-03-01`.
  static DateTime parseCalendarDay(String? raw, {DateTime? fallback}) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) {
      return calendarDayAsUtcMidnight(fallback ?? todayInRiyadh());
    }

    // Pure date-only string `YYYY-MM-DD` already represents the civil day.
    final dateOnly = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (dateOnly != null) {
      return DateTime.utc(
        int.parse(dateOnly.group(1)!),
        int.parse(dateOnly.group(2)!),
        int.parse(dateOnly.group(3)!),
      );
    }

    // Any timestamp (Z-marked, explicit offset, or unmarked UTC like
    // `2027-03-01T00:00:00` or legacy `2027-02-28T21:00:00`) resolves via UTC
    // to its Riyadh civil day:
    // - `YYYY-MM-DDT00:00:00[Z]` + 3h = `YYYY-MM-DD 03:00` -> same day
    // - `YYYY-MM-DDT21:00:00[Z]` + 3h = next day `00:00`   -> Riyadh next day
    final hasExplicitZone = RegExp(
      r'(?:Z|[+-]\d{2}:?\d{2})$',
      caseSensitive: false,
    ).hasMatch(text);
    final normalized = hasExplicitZone ? text : '${text}Z';
    final parsed = DateTime.tryParse(normalized) ?? DateTime.tryParse(text);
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

  /// Parses an ISO-8601 server timestamp as a UTC instant.
  ///
  /// Server timestamps that omit a trailing `Z` or timezone offset (FIN-014)
  /// are treated as UTC rather than device-local time.
  static DateTime parseUtcInstant(String? raw, {DateTime? fallback}) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) {
      return (fallback ?? DateTime.now()).toUtc();
    }
    final hasExplicitZone = RegExp(
      r'(?:Z|[+-]\d{2}:?\d{2})$',
      caseSensitive: false,
    ).hasMatch(text);
    final normalized = hasExplicitZone ? text : '${text}Z';
    return DateTime.tryParse(normalized)?.toUtc() ??
        DateTime.tryParse(text)?.toUtc() ??
        (fallback ?? DateTime.now()).toUtc();
  }

  /// Converts an exact UTC/local [instant] to Riyadh (`UTC+03:00`, no DST)
  /// wall-clock components stored in a UTC-tagged [DateTime] so formatting is
  /// invariant to the device's OS timezone (FIN-024).
  static DateTime toRiyadhWallClock(DateTime instant) {
    return instant.toUtc().add(offset);
  }

  /// Formats [instant] as a Riyadh calendar date `YYYY-MM-DD` (FIN-024).
  static String formatRiyadhDate(DateTime instant) {
    final r = toRiyadhWallClock(instant);
    final y = r.year.toString().padLeft(4, '0');
    final m = r.month.toString().padLeft(2, '0');
    final d = r.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Formats [instant] as a Riyadh 24-hour clock time `HH:mm` (FIN-024).
  static String formatRiyadhTime(DateTime instant) {
    final r = toRiyadhWallClock(instant);
    final h = r.hour.toString().padLeft(2, '0');
    final min = r.minute.toString().padLeft(2, '0');
    return '$h:$min';
  }

  /// Formats [instant] as Riyadh date and time `YYYY-MM-DD HH:mm` (FIN-024).
  static String formatRiyadhDateTime(DateTime instant) {
    return '${formatRiyadhDate(instant)} ${formatRiyadhTime(instant)}';
  }
}
