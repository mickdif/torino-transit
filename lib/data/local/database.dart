import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

class Stops extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  RealColumn get lat => real()();
  RealColumn get lon => real()();
  // stop_code: the "palina" number printed on the physical stop sign, distinct
  // from the internal GTFS stop_id — this is what riders actually recognize.
  TextColumn get code => text().nullable()();
  // stop_desc: street/landmark detail (e.g. "AUTOSTAZIONE DORA"), more
  // specific than the short stop name.
  TextColumn get desc => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// Added Routes and ShapePoints tables
class Routes extends Table {
  TextColumn get id => text()();
  TextColumn get shortName => text()();
  TextColumn get longName => text().nullable()();
  TextColumn get color => text().nullable()();
  // agency_id used by the feed to mark urbano/extraurbano (U/E)
  TextColumn get agencyId => text().nullable()();
  // route_type (GTFS) — 0 typically indicates tram
  IntColumn get routeType => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ShapePoints extends Table {
  TextColumn get shapeId => text()();
  RealColumn get lat => real()();
  RealColumn get lon => real()();
  IntColumn get sequence => integer()();
}

class Trips extends Table {
  TextColumn get id => text()();
  TextColumn get routeId => text()();
  TextColumn get serviceId => text().nullable()();
  TextColumn get shapeId => text().nullable()();
  // trip_headsign: destination text shown on the vehicle, more specific than
  // the route's long_name (e.g. "MARONCELLI" vs the full route description).
  TextColumn get headsign => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class StopTimes extends Table {
  TextColumn get tripId => text()();
  TextColumn get arrivalTime => text()();
  TextColumn get departureTime => text()();
  TextColumn get stopId => text()();
  IntColumn get stopSequence => integer()();

  @override
  Set<Column> get primaryKey => {tripId, stopSequence};
}

@DriftDatabase(tables: [Stops, Routes, ShapePoints, Trips, StopTimes])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  // Increment schemaVersion because we've added new tables/columns
  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // When creating the DB from scratch, create all tables
    onCreate: (m) async {
      await m.createAll();
    },
    // When upgrading schema version, create any new tables/columns
    onUpgrade: (m, from, to) async {
      if (from < to) {
        await m.createAll();
      }
      if (from < 5) {
        await m.addColumn(trips, trips.headsign);
      }
      if (from < 6) {
        await m.addColumn(stops, stops.code);
      }
      if (from < 7) {
        await m.addColumn(stops, stops.desc);
      }
    },
  );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'transit.sqlite'));
    return NativeDatabase(file);
  });
}
