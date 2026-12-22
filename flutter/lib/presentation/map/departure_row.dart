import 'package:torino_transit/data/local/database.dart';

// One upcoming (or just-passed) departure of one trip from one stop, plus the
// pure helpers that order and label a list of them. Kept apart from the map
// screen so the "which departures do we show, and how do we phrase them"
// rules can be unit-tested without mounting any UI.

/// How long after its time a departure still counts as current rather than
/// missed — GTT's schedule and the realtime feed both drift by a minute or
/// two, so a hard cutoff at zero would hide buses that are still coming.
const Duration kPastTolerance = Duration(minutes: 5);

class DepartureRow {
  final StopTime stopTime;
  final dynamic trip;
  final dynamic route;
  final DateTime scheduledTime;
  final DateTime? estimatedTime;

  /// Whether a live vehicle was matched for this trip (by tripId, or the
  /// route+start_time fallback) — resolved once when the row is built, so the
  /// widget-building code doesn't need to re-scan the realtime snapshot
  /// synchronously.
  final bool hasVehicle;
  final String? tripStartTime;

  const DepartureRow({
    required this.stopTime,
    required this.trip,
    required this.route,
    required this.scheduledTime,
    required this.estimatedTime,
    required this.hasVehicle,
    required this.tripStartTime,
  });

  /// The time this row is actually sorted and displayed by: the realtime
  /// estimate when we have one, otherwise the schedule.
  DateTime get effectiveTime => estimatedTime ?? scheduledTime;

  bool isPast(DateTime now) =>
      effectiveTime.isBefore(now.subtract(kPastTolerance));
}

/// Picks up to [count] rows centered on "now": as many future ones as fit
/// first, backfilling with the closest past ones (not the day's earliest —
/// [sortedRows] must already be chronologically sorted) if fewer than [count]
/// are still upcoming.
List<DepartureRow> pickDisplayRows(
  List<DepartureRow> sortedRows,
  DateTime now, {
  int count = 3,
}) {
  final future = <DepartureRow>[];
  final past = <DepartureRow>[];
  for (final row in sortedRows) {
    if (row.isPast(now)) {
      past.add(row);
    } else {
      future.add(row);
    }
  }
  if (future.length >= count) return future.take(count).toList();
  final needed = count - future.length;
  final fromPast = past.length > needed
      ? past.sublist(past.length - needed)
      : past;
  return [...fromPast, ...future];
}

/// "tra 3 min" countdown for an upcoming row. Empty beyond 99 minutes, where
/// a countdown stops being more useful than the clock time next to it.
String minutesUntilLabel(DepartureRow row, DateTime now) {
  final diff = row.effectiveTime.difference(now).inMinutes;
  if (diff <= 0) return 'in arrivo';
  if (diff > 99) return '';
  return 'tra $diff min';
}

/// Collapsed summary of a line's next two departures, e.g. "tra 4 min e 12 min".
String stopMenuEtaPhrase(int? minutes, int? minutes2) {
  if (minutes == null) return 'nessuna corsa in programma';
  if (minutes > 99) return '';
  final first = minutes <= 0 ? 'in arrivo' : 'tra $minutes min';
  if (minutes2 == null) return '$first - ultima corsa';
  if (minutes2 > 99) return first;
  return '$first e $minutes2 min';
}

String formatClock(DateTime dt) {
  final local = dt.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}

/// Strips the redundant "Fermata 1234 - " prefix GTT puts on every stop_name.
String cleanStopName(String raw) {
  final stripped = raw.replaceFirst(
    RegExp(r'^Fermata\s+\S+\s*-\s*', caseSensitive: false),
    '',
  );
  return stripped.isNotEmpty ? stripped : raw;
}
