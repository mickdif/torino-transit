// Pure helpers for GTFS's "seconds since midnight" time representation
// (stop_times.departure_time etc.) — no dependency on app/UI state, so
// these are trivially unit-testable and safe to share across the app.

/// Parses a GTFS time string ("HH:MM:SS", hours can exceed 23 for
/// after-midnight service, e.g. "25:30:00") into seconds since midnight.
/// Returns 0 for malformed input rather than throwing.
int parseGtfsTime(String timeStr) {
  try {
    final parts = timeStr.split(':');
    if (parts.length < 3) return 0;
    final h = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final s = int.parse(parts[2]);
    return h * 3600 + m * 60 + s;
  } catch (_) {
    return 0;
  }
}

/// Builds a [DateTime] for GTFS [seconds] relative to [baseDate]. If the
/// result is already in the past relative to [now] (beyond [pastTolerance]),
/// advances by one day — handles feeds that express early-morning services
/// using absolute times (e.g. "03:00:00") instead of extended hours
/// ("27:00:00").
DateTime dateTimeFromGtfsSeconds(
  DateTime baseDate,
  int seconds, {
  required DateTime now,
  Duration pastTolerance = const Duration(minutes: 5),
}) {
  final base = DateTime(baseDate.year, baseDate.month, baseDate.day);
  DateTime dt = base.add(Duration(seconds: seconds));
  if (dt.isBefore(now.subtract(pastTolerance))) {
    dt = dt.add(const Duration(days: 1));
  }
  return dt;
}
