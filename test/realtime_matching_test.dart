import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:torino_transit/data/realtime/gtfs_realtime.dart';
import 'package:torino_transit/data/realtime/realtime_matching.dart';

GtfsRealtimeVehiclePosition vehicle({
  String entityId = 'v1',
  String? tripId,
  String? routeId,
  String? startTime,
  String? vehicleId,
  String? vehicleLabel,
  double? latitude = 45.07,
  double? longitude = 7.68,
  double? speedMps,
}) => GtfsRealtimeVehiclePosition(
  entityId: entityId,
  tripId: tripId,
  routeId: routeId,
  serviceDate: null,
  startTime: startTime,
  vehicleId: vehicleId,
  vehicleLabel: vehicleLabel,
  stopId: null,
  currentStopSequence: null,
  latitude: latitude,
  longitude: longitude,
  bearing: null,
  speedMps: speedMps,
  currentStatus: null,
  timestamp: null,
);

GtfsRealtimeTripUpdate tripUpdate({
  String entityId = 't1',
  String? tripId,
  String? routeId,
  String? startTime,
  String? vehicleId,
  String? vehicleLabel,
  List<GtfsRealtimeStopTimeUpdate> stopTimeUpdates = const [],
}) => GtfsRealtimeTripUpdate(
  entityId: entityId,
  tripId: tripId,
  routeId: routeId,
  serviceDate: null,
  startTime: startTime,
  timestamp: null,
  vehicleId: vehicleId,
  vehicleLabel: vehicleLabel,
  stopTimeUpdates: stopTimeUpdates,
);

GtfsRealtimeStopTimeUpdate stopTimeUpdate({
  int? stopSequence,
  String? stopId,
  DateTime? arrivalTime,
  DateTime? departureTime,
  int? arrivalDelaySeconds,
  int? departureDelaySeconds,
}) => GtfsRealtimeStopTimeUpdate(
  stopSequence: stopSequence,
  stopId: stopId,
  arrivalTime: arrivalTime,
  departureTime: departureTime,
  arrivalDelaySeconds: arrivalDelaySeconds,
  departureDelaySeconds: departureDelaySeconds,
);

GtfsRealtimeSnapshot snapshotOf({
  List<GtfsRealtimeVehiclePosition> vehicles = const [],
  List<GtfsRealtimeTripUpdate> tripUpdates = const [],
}) => GtfsRealtimeSnapshot(
  feedTimestamp: null,
  vehicles: vehicles,
  tripUpdates: tripUpdates,
);

void main() {
  group('findVehicleForTrip', () {
    test('matches on exact trip_id first', () {
      final wanted = vehicle(entityId: 'wanted', tripId: 'T1');
      final snapshot = snapshotOf(
        vehicles: [
          vehicle(entityId: 'other', tripId: 'T2'),
          wanted,
        ],
      );
      expect(findVehicleForTrip(snapshot, 'T1'), same(wanted));
    });

    test('falls back to route_id + start_time when trip_id never matches', () {
      // GTT's feed uses a different trip_id namespace than the static schedule.
      final wanted = vehicle(
        entityId: 'wanted',
        tripId: '99999',
        routeId: '15U',
        startTime: '12:40:00',
      );
      final snapshot = snapshotOf(
        vehicles: [
          vehicle(entityId: 'wrongTime', routeId: '15U', startTime: '13:00:00'),
          vehicle(entityId: 'wrongRoute', routeId: '4U', startTime: '12:40:00'),
          wanted,
        ],
      );
      final found = findVehicleForTrip(
        snapshot,
        'staticTripId',
        routeId: '15U',
        startTime: '12:40:00',
      );
      expect(found, same(wanted));
    });

    test('cross-references a matched TripUpdate vehicle descriptor', () {
      final wanted = vehicle(entityId: 'wanted', vehicleId: 'BUS-7');
      final snapshot = snapshotOf(
        vehicles: [
          vehicle(entityId: 'other', vehicleId: 'BUS-9'),
          wanted,
        ],
        tripUpdates: [tripUpdate(tripId: 'T1', vehicleId: 'BUS-7')],
      );
      expect(findVehicleForTrip(snapshot, 'T1'), same(wanted));
    });

    test('ignores vehicles without a position', () {
      final snapshot = snapshotOf(
        vehicles: [vehicle(tripId: 'T1', latitude: null, longitude: null)],
      );
      expect(findVehicleForTrip(snapshot, 'T1'), isNull);
    });

    test('returns null when nothing matches', () {
      final snapshot = snapshotOf(vehicles: [vehicle(tripId: 'T2')]);
      expect(
        findVehicleForTrip(
          snapshot,
          'T1',
          routeId: '15U',
          startTime: '12:40:00',
        ),
        isNull,
      );
    });
  });

  group('findTripUpdateForTrip', () {
    test('matches on exact trip_id first', () {
      final wanted = tripUpdate(entityId: 'wanted', tripId: 'T1');
      final snapshot = snapshotOf(
        tripUpdates: [
          tripUpdate(entityId: 'other', tripId: 'T2'),
          wanted,
        ],
      );
      expect(findTripUpdateForTrip(snapshot, 'T1'), same(wanted));
    });

    test('falls back to route_id + start_time', () {
      final wanted = tripUpdate(
        entityId: 'wanted',
        routeId: '15U',
        startTime: '12:40:00',
      );
      final snapshot = snapshotOf(
        tripUpdates: [
          tripUpdate(
            entityId: 'wrongTime',
            routeId: '15U',
            startTime: '13:00:00',
          ),
          wanted,
        ],
      );
      final found = findTripUpdateForTrip(
        snapshot,
        'staticTripId',
        routeId: '15U',
        startTime: '12:40:00',
      );
      expect(found, same(wanted));
    });

    test('requires both route_id and start_time for the fallback', () {
      final snapshot = snapshotOf(
        tripUpdates: [tripUpdate(routeId: '15U', startTime: '12:40:00')],
      );
      expect(findTripUpdateForTrip(snapshot, 'X', routeId: '15U'), isNull);
      expect(
        findTripUpdateForTrip(snapshot, 'X', startTime: '12:40:00'),
        isNull,
      );
    });

    // GTT's real feed never populates TripDescriptor.route_id on TripUpdate
    // messages (confirmed empirically against the live feed: 0/300+ had a
    // non-empty route_id, vs. 100% on VehiclePosition) — so route_id+
    // start_time can only ever match by cross-referencing each candidate's
    // vehicle_id against the vehicle position feed, which does carry route_id.
    test('matches by start_time + vehicle route_id when the TripUpdate itself '
        'has no route_id (the real GTT shape)', () {
      final wanted = tripUpdate(
        entityId: 'wanted',
        routeId: null,
        startTime: '12:40:00',
        vehicleId: 'BUS-7',
      );
      final snapshot = snapshotOf(
        // Two vehicles on different routes, both reporting the position
        // feed's reliable route_id.
        vehicles: [
          vehicle(vehicleId: 'BUS-7', routeId: '15U'),
          vehicle(vehicleId: 'BUS-9', routeId: '4U'),
        ],
        tripUpdates: [
          // Same start_time, different route — must not be picked.
          tripUpdate(
            entityId: 'wrongRoute',
            routeId: null,
            startTime: '12:40:00',
            vehicleId: 'BUS-9',
          ),
          wanted,
        ],
      );
      final found = findTripUpdateForTrip(
        snapshot,
        'staticTripId',
        routeId: '15U',
        startTime: '12:40:00',
      );
      expect(found, same(wanted));
    });

    test(
      'does not match when the candidate vehicle is on a different route',
      () {
        final snapshot = snapshotOf(
          vehicles: [vehicle(vehicleId: 'BUS-9', routeId: '4U')],
          tripUpdates: [tripUpdate(startTime: '12:40:00', vehicleId: 'BUS-9')],
        );
        expect(
          findTripUpdateForTrip(
            snapshot,
            'staticTripId',
            routeId: '15U',
            startTime: '12:40:00',
          ),
          isNull,
        );
      },
    );
  });

  group('estimateArrivalFromTripUpdate', () {
    final now = DateTime(2026, 8, 14, 12, 30);

    DateTime? estimate(GtfsRealtimeTripUpdate tu) =>
        estimateArrivalFromTripUpdate(
          tripUpdate: tu,
          stopSequence: 21,
          stopId: '3018',
          scheduledDepartureTime: '12:40:00',
          now: now,
        );

    test('prefers an absolute arrival time', () {
      final arrival = DateTime(2026, 8, 14, 12, 43);
      final result = estimate(
        tripUpdate(
          stopTimeUpdates: [
            stopTimeUpdate(
              stopSequence: 21,
              arrivalTime: arrival,
              departureTime: DateTime(2026, 8, 14, 12, 44),
            ),
          ],
        ),
      );
      expect(result, arrival);
    });

    test('falls back to departure time when there is no arrival', () {
      final departure = DateTime(2026, 8, 14, 12, 44);
      final result = estimate(
        tripUpdate(
          stopTimeUpdates: [
            stopTimeUpdate(stopSequence: 21, departureTime: departure),
          ],
        ),
      );
      expect(result, departure);
    });

    test('applies the reported delay to the scheduled time', () {
      final result = estimate(
        tripUpdate(
          stopTimeUpdates: [
            stopTimeUpdate(stopSequence: 21, arrivalDelaySeconds: 180),
          ],
        ),
      );
      expect(result, DateTime(2026, 8, 14, 12, 43));
    });

    test('matches by stop_id when the sequence is absent', () {
      final arrival = DateTime(2026, 8, 14, 12, 43);
      final result = estimate(
        tripUpdate(
          stopTimeUpdates: [
            stopTimeUpdate(stopId: '3018', arrivalTime: arrival),
          ],
        ),
      );
      expect(result, arrival);
    });

    test('returns null when the update says nothing about this stop', () {
      final result = estimate(
        tripUpdate(
          stopTimeUpdates: [
            stopTimeUpdate(
              stopSequence: 5,
              stopId: '9999',
              arrivalTime: DateTime(2026, 8, 14, 12, 35),
            ),
          ],
        ),
      );
      expect(result, isNull);
    });
  });

  group('estimateArrivalFromVehiclePosition', () {
    final now = DateTime(2026, 8, 14, 12, 30);
    // ~1.1 km of straight north-south shape; the stop sits at the far end.
    final shape = [const LatLng(45.060, 7.680), const LatLng(45.070, 7.680)];
    const stopPoint = LatLng(45.070, 7.680);

    test('divides the remaining shape distance by the reported speed', () {
      final result = estimateArrivalFromVehiclePosition(
        vehicle: vehicle(latitude: 45.065, longitude: 7.680, speedMps: 10.0),
        shapePoints: shape,
        stopPoint: stopPoint,
        now: now,
      );
      expect(result, isNotNull);
      // ~556 m remaining at 10 m/s — about a minute out, and never behind now.
      final seconds = result!.difference(now).inSeconds;
      expect(seconds, greaterThan(30));
      expect(seconds, lessThan(90));
    });

    test('a slower vehicle is predicted to arrive later', () {
      DateTime? at(double speed) => estimateArrivalFromVehiclePosition(
        vehicle: vehicle(latitude: 45.065, longitude: 7.680, speedMps: speed),
        shapePoints: shape,
        stopPoint: stopPoint,
        now: now,
      );
      expect(at(5.0)!.isAfter(at(15.0)!), isTrue);
    });

    test('uses the city-average fallback when speed is missing or idle', () {
      final idle = estimateArrivalFromVehiclePosition(
        vehicle: vehicle(latitude: 45.065, longitude: 7.680, speedMps: 0.0),
        shapePoints: shape,
        stopPoint: stopPoint,
        now: now,
      );
      final missing = estimateArrivalFromVehiclePosition(
        vehicle: vehicle(latitude: 45.065, longitude: 7.680),
        shapePoints: shape,
        stopPoint: stopPoint,
        now: now,
      );
      expect(idle, isNotNull);
      expect(idle, missing);
    });

    test('returns null when the vehicle has already passed the stop', () {
      final result = estimateArrivalFromVehiclePosition(
        vehicle: vehicle(latitude: 45.070, longitude: 7.680, speedMps: 10.0),
        shapePoints: shape,
        stopPoint: stopPoint,
        now: now,
      );
      expect(result, isNull);
    });

    test('returns null without a usable position or shape', () {
      expect(
        estimateArrivalFromVehiclePosition(
          vehicle: vehicle(latitude: null, longitude: null),
          shapePoints: shape,
          stopPoint: stopPoint,
          now: now,
        ),
        isNull,
      );
      expect(
        estimateArrivalFromVehiclePosition(
          vehicle: vehicle(latitude: 45.065, longitude: 7.680),
          shapePoints: const [LatLng(45.060, 7.680)],
          stopPoint: stopPoint,
          now: now,
        ),
        isNull,
      );
    });
  });
}
