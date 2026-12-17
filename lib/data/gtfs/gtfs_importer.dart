import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import '../local/database.dart';
import 'package:drift/drift.dart';

class GtfsImporter {
  final AppDatabase db;
  GtfsImporter(this.db);

  Future<List<List<dynamic>>> _loadCsv(String assetPath) async {
    final raw = await rootBundle.loadString(assetPath);
    return const CsvToListConverter(eol: '\n').convert(raw);
  }

  Future<void> importStops() async {
    final rows = await _loadCsv('assets/gtfs/stops.txt');
    final companions = <StopsCompanion>[];
    for (final row in rows.skip(1)) {
      try {
        final id = row[0].toString();
        final code = row.length > 1 && row[1].toString().trim().isNotEmpty
            ? row[1].toString().trim()
            : null;
        final name = row.length > 2 ? row[2].toString() : '';
        final desc = row.length > 3 && row[3].toString().trim().isNotEmpty
            ? row[3].toString().trim()
            : null;
        final lat = double.parse(row[4].toString());
        final lon = double.parse(row[5].toString());
        companions.add(
          StopsCompanion.insert(
            id: id,
            name: name,
            lat: lat,
            lon: lon,
            code: Value(code),
            desc: Value(desc),
          ),
        );
      } catch (e) {
        // Skip malformed row but log
        print('Skipping stop row due to parse error: $e -- row: $row');
      }
    }

    if (companions.isNotEmpty) {
      await db.batch((b) {
        b.insertAllOnConflictUpdate(db.stops, companions);
      });
    }

    print('Imported ${companions.length} stops');
  }

  Future<void> importRoutes() async {
    final rows = await _loadCsv('assets/gtfs/routes.txt');
    final companions = <RoutesCompanion>[];
    for (final row in rows.skip(1)) {
      try {
        final id = row[0].toString();
        final agencyId =
            row.length > 1 && row[1] != null && row[1].toString().isNotEmpty
            ? row[1].toString()
            : null;
        final shortName = row.length > 2 ? row[2].toString() : '';
        final longName = row.length > 3 && row[3] != null
            ? row[3].toString()
            : null;
        final routeType =
            row.length > 5 && row[5] != null && row[5].toString().isNotEmpty
            ? int.tryParse(row[5].toString())
            : null;
        final color =
            row.length > 7 && row[7] != null && row[7].toString().isNotEmpty
            ? row[7].toString()
            : null;

        var comp = RoutesCompanion.insert(
          id: id,
          shortName: shortName,
          longName: Value(longName),
          color: Value(color),
        );
        // add optional fields via copyWith to avoid depending on insert signature
        comp = comp.copyWith(
          agencyId: Value(agencyId),
          routeType: Value(routeType),
        );
        companions.add(comp);
      } catch (e) {
        print('Skipping route row due to parse error: $e -- row: $row');
      }
    }

    if (companions.isNotEmpty) {
      await db.batch((b) {
        b.insertAllOnConflictUpdate(db.routes, companions);
      });
    }

    print('Imported ${companions.length} routes');
  }

  // shapes.txt can be large; consider streaming/batching carefully
  Future<void> importShapes({int batchSize = 10000}) async {
    final rows = await _loadCsv('assets/gtfs/shapes.txt');
    final companions = <ShapePointsCompanion>[];
    for (final row in rows.skip(1)) {
      try {
        final shapeId = row[0].toString();
        final lat = double.parse(row[1].toString());
        final lon = double.parse(row[2].toString());
        final seq = int.parse(row[3].toString());

        companions.add(
          ShapePointsCompanion.insert(
            shapeId: shapeId,
            lat: lat,
            lon: lon,
            sequence: seq,
          ),
        );

        if (companions.length >= batchSize) {
          try {
            await db.batch((b) => b.insertAll(db.shapePoints, companions));
          } catch (e) {
            // Fall back to per-row insert to skip problematic rows on fragile schemas
            for (final c in companions) {
              try {
                await db.into(db.shapePoints).insert(c);
              } catch (_) {
                // skip problematic row
              }
            }
          }
          companions.clear();
        }
      } catch (e) {
        print('Skipping shape row due to parse error: $e -- row: $row');
      }
    }

    if (companions.isNotEmpty) {
      try {
        await db.batch((b) => b.insertAll(db.shapePoints, companions));
      } catch (e) {
        for (final c in companions) {
          try {
            await db.into(db.shapePoints).insert(c);
          } catch (_) {
            // skip
          }
        }
      }
    }

    print('Imported shapes (rows processed: ${rows.length - 1})');
  }

  Future<void> importTrips() async {
    final rows = await _loadCsv('assets/gtfs/trips.txt');
    final companions = <TripsCompanion>[];
    for (final row in rows.skip(1)) {
      try {
        final routeId = row[0].toString();
        final serviceId = row.length > 1 ? row[1].toString() : null;
        final tripId = row.length > 2 ? row[2].toString() : null;
        final headsign = row.length > 3 && row[3].toString().trim().isNotEmpty
            ? row[3].toString().trim()
            : null;
        final shapeId = row.length > 7 ? row[7].toString() : null;
        if (tripId != null) {
          companions.add(
            TripsCompanion.insert(
              id: tripId,
              routeId: routeId,
              serviceId: Value(serviceId),
              shapeId: Value(shapeId),
              headsign: Value(headsign),
            ),
          );
        }
      } catch (e) {
        print('Skipping trip row due to parse error: $e -- row: $row');
      }
    }

    if (companions.isNotEmpty) {
      await db.batch((b) {
        b.insertAllOnConflictUpdate(db.trips, companions);
      });
    }

    print('Imported ${companions.length} trips');
  }

  Future<void> importStopTimes({int batchSize = 50000}) async {
    final rows = await _loadCsv('assets/gtfs/stop_times.txt');
    final companions = <StopTimesCompanion>[];
    for (final row in rows.skip(1)) {
      try {
        final tripId = row[0].toString();
        final arrival = row.length > 1 ? row[1].toString() : '';
        final departure = row.length > 2 ? row[2].toString() : '';
        final stopId = row.length > 3 ? row[3].toString() : '';
        final seq = row.length > 4 ? int.parse(row[4].toString()) : 0;

        companions.add(
          StopTimesCompanion.insert(
            tripId: tripId,
            arrivalTime: arrival,
            departureTime: departure,
            stopId: stopId,
            stopSequence: seq,
          ),
        );

        if (companions.length >= batchSize) {
          try {
            await db.batch((b) => b.insertAll(db.stopTimes, companions));
          } catch (e) {
            // Fall back to per-row insert to skip conflicting rows on fragile schemas
            for (final c in companions) {
              try {
                await db.into(db.stopTimes).insert(c);
              } catch (_) {
                // skip problematic row
              }
            }
          }
          companions.clear();
        }
      } catch (e) {
        print('Skipping stop_time row due to parse error: $e -- row: $row');
      }
    }

    if (companions.isNotEmpty) {
      try {
        await db.batch((b) => b.insertAll(db.stopTimes, companions));
      } catch (e) {
        for (final c in companions) {
          try {
            await db.into(db.stopTimes).insert(c);
          } catch (_) {
            // skip
          }
        }
      }
    }

    print('Imported stop_times (rows processed: ${rows.length - 1})');
  }

  Future<void> importAll({
    bool includeShapes = false,
    bool includeStopTimes = true,
  }) async {
    await importStops();
    await importRoutes();
    await importTrips();
    if (includeStopTimes) {
      await importStopTimes();
    }
    if (includeShapes) {
      await importShapes();
    }
  }
}
