import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fixnum/fixnum.dart';
import 'package:gtfs_realtime_bindings/gtfs_realtime_bindings.dart' as gtfsrt;
import 'package:torino_transit/data/realtime/gtfs_realtime.dart';

void main() {
  test('parses GTFS realtime vehicle positions and trip updates', () {
    final now =
        DateTime.utc(2026, 7, 29, 8, 0, 0).millisecondsSinceEpoch ~/ 1000;
    final feed = gtfsrt.FeedMessage(
      header: gtfsrt.FeedHeader(
        gtfsRealtimeVersion: '2.0',
        timestamp: Int64(now),
      ),
      entity: [
        gtfsrt.FeedEntity(
          id: 'e1',
          vehicle: gtfsrt.VehiclePosition(
            trip: gtfsrt.TripDescriptor(
              tripId: 'T1',
              startDate: '20260729',
              routeId: 'R1',
            ),
            vehicle: gtfsrt.VehicleDescriptor(id: 'veh-1', label: 'Bus 1'),
            position: gtfsrt.Position(
              latitude: 45.0700,
              longitude: 7.6800,
              bearing: 90.0,
              speed: 10.0,
            ),
            currentStopSequence: 12,
            stopId: 'STOP_A',
            timestamp: Int64(now),
          ),
        ),
      ],
    );

    final snapshot = parseGtfsRealtimeSnapshot(
      Uint8List.fromList(feed.writeToBuffer()),
    );
    expect(snapshot.vehicles, hasLength(1));
    expect(snapshot.tripUpdates, isEmpty);

    final vehicle = snapshot.vehicles.single;
    expect(vehicle.tripId, 'T1');
    expect(vehicle.routeId, 'R1');
    expect(vehicle.vehicleId, 'veh-1');
    expect(vehicle.vehicleLabel, 'Bus 1');
    expect(vehicle.stopId, 'STOP_A');
    expect(vehicle.currentStopSequence, 12);
    expect(vehicle.latitude, closeTo(45.07, 0.0001));
    expect(vehicle.longitude, closeTo(7.68, 0.0001));
    expect(vehicle.bearing, closeTo(90.0, 0.001));
    expect(vehicle.speedMps, closeTo(10.0, 0.001));
  });

  test('treats a (0, 0) position as absent, not a real fix', () {
    final now =
        DateTime.utc(2026, 7, 29, 8, 0, 0).millisecondsSinceEpoch ~/ 1000;
    final feed = gtfsrt.FeedMessage(
      header: gtfsrt.FeedHeader(
        gtfsRealtimeVersion: '2.0',
        timestamp: Int64(now),
      ),
      entity: [
        gtfsrt.FeedEntity(
          id: 'e1',
          vehicle: gtfsrt.VehiclePosition(
            trip: gtfsrt.TripDescriptor(tripId: 'T1', routeId: 'R1'),
            position: gtfsrt.Position(
              latitude: 0.0,
              longitude: 0.0,
              bearing: 90.0,
              speed: 10.0,
            ),
          ),
        ),
      ],
    );

    final snapshot = parseGtfsRealtimeSnapshot(
      Uint8List.fromList(feed.writeToBuffer()),
    );
    final vehicle = snapshot.vehicles.single;
    expect(vehicle.latitude, isNull);
    expect(vehicle.longitude, isNull);
    expect(vehicle.bearing, isNull);
    expect(vehicle.speedMps, isNull);
  });
}
