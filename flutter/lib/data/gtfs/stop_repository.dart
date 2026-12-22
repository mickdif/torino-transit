import 'package:drift/drift.dart' as drift;
import 'package:torino_transit/data/local/database.dart';
import 'package:torino_transit/presentation/map/route_variant.dart';

// Stop lookups backing the map's two stop-marker sources ("what's in the
// current viewport" and "what's served by the currently selected lines").
// Returns plain row data — building markers, applying viewport bounds, and
// widget state stay with the caller.

typedef StopRow = ({
  String id,
  String? code,
  String name,
  double lat,
  double lon,
});

/// Every stop inside a lat/lon bounding box, optionally restricted to those
/// served by an agency (pass null or 'ALL' for no restriction) — keeps
/// viewport stops consistent with the route selector's agency filter.
Future<List<StopRow>> stopsInBoundingBox(
  AppDatabase db, {
  required double minLat,
  required double maxLat,
  required double minLon,
  required double maxLon,
  String? agencyFilter,
}) async {
  late final List<dynamic> result;
  if (agencyFilter == null || agencyFilter == 'ALL') {
    result = await db
        .customSelect(
          'SELECT id, code, name, lat, lon FROM stops WHERE lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?',
          variables: [
            drift.Variable.withReal(minLat),
            drift.Variable.withReal(maxLat),
            drift.Variable.withReal(minLon),
            drift.Variable.withReal(maxLon),
          ],
        )
        .get();
  } else {
    // Restrict to stops referenced by trips/routes whose routes.agency_id
    // matches the active filter.
    final vars = [
      drift.Variable.withReal(minLat),
      drift.Variable.withReal(maxLat),
      drift.Variable.withReal(minLon),
      drift.Variable.withReal(maxLon),
      drift.Variable.withString(agencyFilter),
    ];
    const subcondition = 'routes.agency_id = ?';
    final sql =
        'SELECT id, code, name, lat, lon FROM stops WHERE lat BETWEEN ? AND ? AND lon BETWEEN ? AND ? AND id IN (SELECT DISTINCT stop_times.stop_id FROM stop_times JOIN trips ON trips.id = stop_times.trip_id JOIN routes ON routes.id = trips.route_id WHERE $subcondition)';
    result = await db.customSelect(sql, variables: vars).get();
  }

  return [
    for (final row in result)
      (
        id: row.read<String>('id'),
        code: row.read<String?>('code'),
        name: row.read<String>('name'),
        lat: row.read<double>('lat'),
        lon: row.read<double>('lon'),
      ),
  ];
}

/// Every trip belonging to any of [variants] (matching route_id, and
/// service_id/shape_id when the variant specifies them).
Future<Set<String>> tripIdsForVariants(
  AppDatabase db,
  Iterable<RouteVariant> variants,
) async {
  final tripIds = <String>{};
  for (final v in variants) {
    final trips =
        await (db.select(db.trips)..where((t) {
              drift.Expression<bool> expr = t.routeId.equals(v.routeId);
              if (v.serviceId != null && v.serviceId!.isNotEmpty) {
                expr = expr & t.serviceId.equals(v.serviceId!);
              }
              if (v.shapeId != null && v.shapeId!.isNotEmpty) {
                expr = expr & t.shapeId.equals(v.shapeId!);
              }
              return expr;
            }))
            .get();
    for (final t in trips) {
      tripIds.add(t.id);
    }
  }
  return tripIds;
}

/// Every distinct stop served by any of [tripIds].
Future<List<StopRow>> stopsForTripIds(
  AppDatabase db,
  Set<String> tripIds,
) async {
  if (tripIds.isEmpty) return [];
  final stopTimes = await (db.select(
    db.stopTimes,
  )..where((st) => st.tripId.isIn(tripIds.toList()))).get();
  final stopIds = stopTimes.map((st) => st.stopId).toSet().toList();
  if (stopIds.isEmpty) return [];

  final stops = await (db.select(
    db.stops,
  )..where((s) => s.id.isIn(stopIds))).get();
  return [
    for (final s in stops)
      (id: s.id, code: s.code, name: s.name, lat: s.lat, lon: s.lon),
  ];
}
