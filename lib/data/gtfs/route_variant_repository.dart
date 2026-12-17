import 'package:drift/drift.dart' as drift;
import 'package:torino_transit/data/gtfs/gtfs_service_calendar.dart';
import 'package:torino_transit/data/gtfs/gtfs_time.dart';
import 'package:torino_transit/data/local/database.dart';
import 'package:torino_transit/presentation/map/route_variant.dart';

// Building RouteVariants (one per distinct service+shape combination of a
// route) from the static GTFS schedule — the DB-query-heavy counterpart to
// route_variant.dart's plain data class. Kept apart from the map screen so
// this can be tested without mounting the whole widget tree.

/// "sabato"/"feriale"/"festivo" from a raw service_id, for feeds (or ids)
/// the service calendar doesn't already have a friendlier label for —
/// heuristic on common substrings in either English or Italian.
String friendlyServiceLabel(String? serviceId) {
  final s = (serviceId ?? '').trim();
  if (s.isEmpty) return 'default';
  final low = s.toLowerCase();
  if (low.contains('fest') ||
      low.contains('sun') ||
      low.contains('dom') ||
      low.contains('holiday')) {
    return 'festivo';
  }
  if (low.contains('sat') || low.contains('sab')) return 'sabato';
  if (low.contains('week') ||
      low.contains('fer') ||
      low.contains('wd') ||
      low.contains('work') ||
      low.contains('lavor')) {
    return 'feriale';
  }
  return serviceId!;
}

// Recognizable landmarks worth flagging in a variant's direction label —
// stations/hubs, metro stops, well-known neighborhoods/squares, and parks
// in general — so "→ Lingotto" reads as more than an arbitrary place name
// even to someone who doesn't already know Turin's stop names.
const List<String> _landmarkKeywords = [
  'STAZIONE',
  'AUTOSTAZIONE',
  'METRO',
  'LINGOTTO',
  'PARELLA',
  'PARRELLA',
  'POZZO STRADA',
  'PIAZZA VITTORIO',
  'SAN PAOLO',
  'CROCETTA',
  'SUPERGA',
  'SASSI',
  'SAN SALVARIO',
  'PARCO',
];

bool matchesLandmarkKeyword(List<String?> texts) {
  final combined = texts
      .where((t) => t != null && t.isNotEmpty)
      .join(' ')
      .toUpperCase();
  if (combined.isEmpty) return false;
  return _landmarkKeywords.any((kw) => combined.contains(kw));
}

/// Every RouteVariant for [route] (dynamic — a Drift `Route` row): one per
/// distinct service_id+shape_id combination among its trips, or a single
/// zero-trip fallback variant if the route has no trips at all.
Future<List<RouteVariant>> buildVariantsForRoute(
  AppDatabase db,
  dynamic route, {
  required GtfsServiceCalendar? serviceCalendar,
  required DateTime today,
}) async {
  final routeId = route.id as String;
  final tripsForRoute = await (db.select(
    db.trips,
  )..where((t) => t.routeId.equals(routeId))).get();

  // Build a mapping: serviceId -> shapeId -> list of trips (so we can
  // create a variant per shape/direction).
  final Map<String, Map<String, List<dynamic>>> serviceShapeMap = {};
  for (final tr in tripsForRoute) {
    final serviceId = (tr.serviceId ?? '').toString();
    final shapeId = (tr.shapeId ?? '').toString();
    serviceShapeMap.putIfAbsent(serviceId, () => {});
    serviceShapeMap[serviceId]!.putIfAbsent(shapeId, () => []).add(tr);
  }

  final variants = <RouteVariant>[];

  for (final serviceEntry in serviceShapeMap.entries) {
    final serviceId = serviceEntry.key;
    final shapeMap = serviceEntry.value;
    final serviceLabel = serviceId.isEmpty
        ? 'default'
        : (serviceCalendar?.labelFor(serviceId) ??
              friendlyServiceLabel(serviceId));
    final isServiceActive = serviceId.isEmpty
        ? true
        : (serviceCalendar?.isActive(serviceId, today) ?? true);

    for (final shapeEntry in shapeMap.entries) {
      final shapeId = shapeEntry.key;
      final tripsList = shapeEntry.value;
      final key = '$routeId|$serviceId|$shapeId';

      final baseLabel = serviceId.isEmpty
          ? route.shortName
          : '${route.shortName} - $serviceLabel';
      const shapeCount = 1;

      // Direction shown to the rider: prefer the trip headsign (short,
      // already what's printed on the vehicle) over the start→end stop
      // names, which can be misleading on long/curvy lines and degrade to
      // a raw shape id when nothing else is available.
      String directionLabel = '';
      bool isLandmark = false;
      if (tripsList.isNotEmpty) {
        try {
          final sampleTrip = tripsList.first;
          final headsign = (sampleTrip.headsign as String?)?.trim();
          String? endStopName;
          String? endStopDesc;
          final tripId = sampleTrip.id as String;
          final stopTimes =
              await (db.select(db.stopTimes)
                    ..where((st) => st.tripId.equals(tripId))
                    ..orderBy([
                      (st) => drift.OrderingTerm(expression: st.stopSequence),
                    ]))
                  .get();
          if (stopTimes.isNotEmpty) {
            final endStopId = stopTimes.last.stopId;
            final endStop = await (db.select(
              db.stops,
            )..where((s) => s.id.equals(endStopId))).getSingleOrNull();
            endStopName = endStop?.name;
            endStopDesc = endStop?.desc;
          }
          directionLabel = (headsign != null && headsign.isNotEmpty)
              ? headsign
              : (endStopName ??
                    (shapeId.isNotEmpty ? 'tracciato $shapeId' : ''));
          isLandmark = matchesLandmarkKeyword([
            headsign,
            endStopName,
            endStopDesc,
          ]);
        } catch (e) {
          if (shapeId.isNotEmpty) directionLabel = 'tracciato $shapeId';
        }
      } else if (shapeId.isNotEmpty) {
        directionLabel = 'tracciato $shapeId';
      }

      final label = directionLabel.isNotEmpty
          ? (serviceId.isEmpty
                ? directionLabel
                : '$directionLabel · $serviceLabel')
          : baseLabel;

      // Earliest/latest departure across this variant's trips — lets the
      // "in servizio ora" filter tell apart a line that's active today (per
      // the calendar) from one that's actually running at this hour.
      int? firstDepartureSecs;
      int? lastDepartureSecs;
      if (tripsList.isNotEmpty) {
        try {
          final tripIds = tripsList.map((t) => t.id as String).toList();
          final placeholders = List.filled(tripIds.length, '?').join(',');
          final row = await db
              .customSelect(
                'SELECT MIN(departure_time) AS min_t, MAX(departure_time) AS max_t '
                'FROM stop_times WHERE trip_id IN ($placeholders)',
                variables: tripIds
                    .map((id) => drift.Variable.withString(id))
                    .toList(),
              )
              .getSingleOrNull();
          final minT = row?.read<String?>('min_t');
          final maxT = row?.read<String?>('max_t');
          if (minT != null) firstDepartureSecs = parseGtfsTime(minT);
          if (maxT != null) lastDepartureSecs = parseGtfsTime(maxT);
        } catch (_) {
          // Leave null — treated as "always running" rather than filtered out.
        }
      }

      variants.add(
        RouteVariant(
          key: key,
          routeId: routeId,
          serviceId: serviceId.isEmpty ? null : serviceId,
          shapeId: shapeId.isEmpty ? null : shapeId,
          shapeCount: shapeCount,
          label: label,
          activeToday: isServiceActive && tripsList.isNotEmpty,
          firstDepartureSecs: firstDepartureSecs,
          lastDepartureSecs: lastDepartureSecs,
          isLandmark: isLandmark,
        ),
      );
    }
  }

  // If the route had no trips at all, still return a default variant.
  if (variants.isEmpty) {
    variants.add(
      RouteVariant(
        key: '$routeId||',
        routeId: routeId,
        serviceId: null,
        shapeId: null,
        shapeCount: 0,
        label: '${route.shortName}',
        activeToday: true,
      ),
    );
  }

  return variants;
}
