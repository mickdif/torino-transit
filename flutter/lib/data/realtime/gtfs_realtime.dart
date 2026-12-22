import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:gtfs_realtime_bindings/gtfs_realtime_bindings.dart' as gtfsrt;
import 'package:latlong2/latlong.dart';

class GtfsRealtimeSnapshot {
  final DateTime? feedTimestamp;
  final List<GtfsRealtimeVehiclePosition> vehicles;
  final List<GtfsRealtimeTripUpdate> tripUpdates;

  const GtfsRealtimeSnapshot({
    required this.feedTimestamp,
    required this.vehicles,
    required this.tripUpdates,
  });

  static const empty = GtfsRealtimeSnapshot(
    feedTimestamp: null,
    vehicles: [],
    tripUpdates: [],
  );
}

GtfsRealtimeSnapshot parseGtfsRealtimeSnapshot(Uint8List decoded) {
  final message = gtfsrt.FeedMessage.fromBuffer(decoded);
  final vehicles = <GtfsRealtimeVehiclePosition>[];
  final tripUpdates = <GtfsRealtimeTripUpdate>[];
  DateTime? feedTimestamp;

  if (message.hasHeader() && message.header.hasTimestamp()) {
    feedTimestamp = DateTime.fromMillisecondsSinceEpoch(
      message.header.timestamp.toInt() * 1000,
      isUtc: true,
    ).toLocal();
  }

  for (final entity in message.entity) {
    if (entity.hasVehicle()) {
      final vehicle = entity.vehicle;
      // (0, 0) — "null island" — is a common GTFS-RT sentinel for "no GPS
      // fix yet" rather than a real position; treat it as absent like any
      // other missing field, so it doesn't produce a phantom marker or feed
      // bogus distances into the ETA/bearing geometry.
      final hasUsablePosition =
          vehicle.hasPosition() &&
          !(vehicle.position.latitude == 0.0 &&
              vehicle.position.longitude == 0.0);
      vehicles.add(
        GtfsRealtimeVehiclePosition(
          entityId: entity.id,
          tripId: vehicle.hasTrip() ? vehicle.trip.tripId : null,
          routeId: vehicle.hasTrip() && vehicle.trip.hasRouteId()
              ? vehicle.trip.routeId
              : null,
          serviceDate: vehicle.hasTrip() ? vehicle.trip.startDate : null,
          startTime: vehicle.hasTrip() && vehicle.trip.hasStartTime()
              ? vehicle.trip.startTime
              : null,
          vehicleId: vehicle.hasVehicle() && vehicle.vehicle.hasId()
              ? vehicle.vehicle.id
              : null,
          vehicleLabel: vehicle.hasVehicle() && vehicle.vehicle.hasLabel()
              ? vehicle.vehicle.label
              : null,
          stopId: vehicle.hasStopId() ? vehicle.stopId : null,
          currentStopSequence: vehicle.hasCurrentStopSequence()
              ? vehicle.currentStopSequence
              : null,
          latitude: hasUsablePosition ? vehicle.position.latitude : null,
          longitude: hasUsablePosition ? vehicle.position.longitude : null,
          bearing: hasUsablePosition && vehicle.position.hasBearing()
              ? vehicle.position.bearing
              : null,
          speedMps: hasUsablePosition && vehicle.position.hasSpeed()
              ? vehicle.position.speed
              : null,
          currentStatus: vehicle.hasCurrentStatus()
              ? vehicle.currentStatus.value
              : null,
          timestamp: vehicle.hasTimestamp()
              ? DateTime.fromMillisecondsSinceEpoch(
                  vehicle.timestamp.toInt() * 1000,
                  isUtc: true,
                ).toLocal()
              : null,
        ),
      );
    }

    if (entity.hasTripUpdate()) {
      final tripUpdate = entity.tripUpdate;
      tripUpdates.add(
        GtfsRealtimeTripUpdate(
          entityId: entity.id,
          tripId: tripUpdate.hasTrip() ? tripUpdate.trip.tripId : null,
          routeId: tripUpdate.hasTrip() && tripUpdate.trip.hasRouteId()
              ? tripUpdate.trip.routeId
              : null,
          serviceDate: tripUpdate.hasTrip() ? tripUpdate.trip.startDate : null,
          startTime: tripUpdate.hasTrip() && tripUpdate.trip.hasStartTime()
              ? tripUpdate.trip.startTime
              : null,
          timestamp: tripUpdate.hasTimestamp()
              ? DateTime.fromMillisecondsSinceEpoch(
                  tripUpdate.timestamp.toInt() * 1000,
                  isUtc: true,
                ).toLocal()
              : null,
          vehicleId: tripUpdate.hasVehicle() && tripUpdate.vehicle.hasId()
              ? tripUpdate.vehicle.id
              : null,
          vehicleLabel: tripUpdate.hasVehicle() && tripUpdate.vehicle.hasLabel()
              ? tripUpdate.vehicle.label
              : null,
          stopTimeUpdates: tripUpdate.stopTimeUpdate
              .map(
                (u) => GtfsRealtimeStopTimeUpdate(
                  stopSequence: u.hasStopSequence() ? u.stopSequence : null,
                  stopId: u.hasStopId() ? u.stopId : null,
                  arrivalTime: u.hasArrival() && u.arrival.hasTime()
                      ? DateTime.fromMillisecondsSinceEpoch(
                          u.arrival.time.toInt() * 1000,
                          isUtc: true,
                        ).toLocal()
                      : null,
                  departureTime: u.hasDeparture() && u.departure.hasTime()
                      ? DateTime.fromMillisecondsSinceEpoch(
                          u.departure.time.toInt() * 1000,
                          isUtc: true,
                        ).toLocal()
                      : null,
                  arrivalDelaySeconds: u.hasArrival() && u.arrival.hasDelay()
                      ? u.arrival.delay
                      : null,
                  departureDelaySeconds:
                      u.hasDeparture() && u.departure.hasDelay()
                      ? u.departure.delay
                      : null,
                ),
              )
              .toList(),
        ),
      );
    }
  }

  return GtfsRealtimeSnapshot(
    feedTimestamp: feedTimestamp,
    vehicles: vehicles,
    tripUpdates: tripUpdates,
  );
}

class GtfsRealtimeVehiclePosition {
  final String entityId;
  final String? tripId;
  final String? routeId;
  final String? serviceDate;
  // TripDescriptor.start_time (HH:MM:SS, the trip's scheduled departure
  // from its first stop) — combined with routeId, the GTFS-RT spec's own
  // recommended fallback for identifying a trip when trip_id can't be
  // trusted to match the static schedule's own ids.
  final String? startTime;
  final String? vehicleId;
  final String? vehicleLabel;
  final String? stopId;
  final int? currentStopSequence;
  final double? latitude;
  final double? longitude;
  final double? bearing;
  final double? speedMps;
  final int? currentStatus;
  final DateTime? timestamp;

  const GtfsRealtimeVehiclePosition({
    required this.entityId,
    required this.tripId,
    required this.routeId,
    required this.serviceDate,
    required this.startTime,
    required this.vehicleId,
    required this.vehicleLabel,
    required this.stopId,
    required this.currentStopSequence,
    required this.latitude,
    required this.longitude,
    required this.bearing,
    required this.speedMps,
    required this.currentStatus,
    required this.timestamp,
  });
}

class GtfsRealtimeTripUpdate {
  final String entityId;
  final String? tripId;
  final String? routeId;
  final String? serviceDate;
  final String? startTime;
  final DateTime? timestamp;
  final String? vehicleId;
  final String? vehicleLabel;
  final List<GtfsRealtimeStopTimeUpdate> stopTimeUpdates;

  const GtfsRealtimeTripUpdate({
    required this.entityId,
    required this.tripId,
    required this.routeId,
    required this.serviceDate,
    required this.startTime,
    required this.timestamp,
    this.vehicleId,
    this.vehicleLabel,
    required this.stopTimeUpdates,
  });
}

class GtfsRealtimeStopTimeUpdate {
  final int? stopSequence;
  final String? stopId;
  final DateTime? arrivalTime;
  final DateTime? departureTime;
  final int? arrivalDelaySeconds;
  final int? departureDelaySeconds;

  const GtfsRealtimeStopTimeUpdate({
    required this.stopSequence,
    required this.stopId,
    required this.arrivalTime,
    required this.departureTime,
    required this.arrivalDelaySeconds,
    required this.departureDelaySeconds,
  });
}

class GtfsRealtimeService {
  static final Uri defaultFeedUri = Uri.parse(
    'https://percorsieorari.gtt.to.it/das_gtfsrt/vehicle_position.aspx',
  );
  static final Uri defaultTripUpdateUri = Uri.parse(
    'https://percorsieorari.gtt.to.it/das_gtfsrt/trip_update.aspx',
  );

  final Uri feedUri;
  final Uri tripUpdateFeedUri;
  final Duration timeout;
  final HttpClient _client;

  GtfsRealtimeService({
    Uri? feedUri,
    Uri? tripUpdateUri,
    this.timeout = const Duration(seconds: 20),
    HttpClient? client,
  }) : feedUri = feedUri ?? defaultFeedUri,
       tripUpdateFeedUri = tripUpdateUri ?? defaultTripUpdateUri,
       _client = client ?? HttpClient();

  Future<GtfsRealtimeSnapshot> fetchSnapshot() async {
    final request = await _client.getUrl(feedUri);
    request.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
    request.headers.set(HttpHeaders.userAgentHeader, 'TorinoTransit/1.0');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GTFS-RT HTTP ${response.statusCode}', uri: feedUri);
    }

    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
    }
    final raw = builder.takeBytes();
    final decoded = _maybeDecompress(raw);
    return parseGtfsRealtimeSnapshot(Uint8List.fromList(decoded));
  }

  /// Fetch trip updates from the dedicated TripUpdate endpoint.
  Future<GtfsRealtimeSnapshot> fetchTripUpdatesSnapshot() async {
    final request = await _client.getUrl(tripUpdateFeedUri);
    request.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
    request.headers.set(HttpHeaders.userAgentHeader, 'TorinoTransit/1.0');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'GTFS-RT HTTP ${response.statusCode}',
        uri: tripUpdateFeedUri,
      );
    }

    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
    }
    final raw = builder.takeBytes();
    final decoded = _maybeDecompress(raw);
    return parseGtfsRealtimeSnapshot(Uint8List.fromList(decoded));
  }

  /// Fetch both feeds and merge vehicles and trip updates. If one of the feeds fails,
  /// returns the data from the other when possible.
  Future<GtfsRealtimeSnapshot> fetchCombinedSnapshot() async {
    GtfsRealtimeSnapshot vehiclesSnap = GtfsRealtimeSnapshot.empty;
    GtfsRealtimeSnapshot tripUpdatesSnap = GtfsRealtimeSnapshot.empty;
    try {
      vehiclesSnap = await fetchSnapshot();
    } catch (e) {
      // ignore and try trip updates
      stderr.writeln('Failed fetching vehicle feed: $e');
    }
    try {
      tripUpdatesSnap = await fetchTripUpdatesSnapshot();
    } catch (e) {
      stderr.writeln('Failed fetching trip update feed: $e');
    }

    final timestamp =
        tripUpdatesSnap.feedTimestamp ?? vehiclesSnap.feedTimestamp;
    final vehicles = vehiclesSnap.vehicles;
    final tripUpdates = tripUpdatesSnap.tripUpdates;
    return GtfsRealtimeSnapshot(
      feedTimestamp: timestamp,
      vehicles: vehicles,
      tripUpdates: tripUpdates,
    );
  }

  void close() {
    _client.close(force: true);
  }
}

Uint8List _maybeDecompress(Uint8List bytes) {
  if (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
    return Uint8List.fromList(gzip.decode(bytes));
  }
  return bytes;
}

// Utility helpers for vehicle ETA estimation on shapes.
class RealtimeGeometry {
  static const double _earthRadiusMeters = 6371000.0;

  static double distanceMeters(LatLng a, LatLng b) {
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);
    final dLat = _degToRad(b.latitude - a.latitude);
    final dLon = _degToRad(b.longitude - a.longitude);
    final sinLat = math.sin(dLat / 2);
    final sinLon = math.sin(dLon / 2);
    final h =
        sinLat * sinLat + math.cos(lat1) * math.cos(lat2) * sinLon * sinLon;
    return 2 * _earthRadiusMeters * math.asin(math.min(1.0, math.sqrt(h)));
  }

  static ProjectionResult projectDistanceAlongPolyline(
    List<LatLng> polyline,
    LatLng point,
  ) {
    if (polyline.length < 2)
      return const ProjectionResult(
        distanceAlongMeters: 0,
        distanceToPolylineMeters: double.infinity,
      );
    final refLat =
        polyline.map((p) => p.latitude).reduce((a, b) => a + b) /
        polyline.length;
    final refLon =
        polyline.map((p) => p.longitude).reduce((a, b) => a + b) /
        polyline.length;
    final ref = _LocalProjection(refLat: refLat, refLon: refLon);

    final pointXY = ref.toXY(point);
    var bestDistance = double.infinity;
    var bestAlong = 0.0;
    var cumulative = 0.0;

    for (var i = 0; i < polyline.length - 1; i++) {
      final a = ref.toXY(polyline[i]);
      final b = ref.toXY(polyline[i + 1]);
      final dx = b.x - a.x;
      final dy = b.y - a.y;
      final segLen2 = dx * dx + dy * dy;
      final t = segLen2 == 0
          ? 0.0
          : (((pointXY.x - a.x) * dx + (pointXY.y - a.y) * dy) / segLen2).clamp(
              0.0,
              1.0,
            );
      final projX = a.x + t * dx;
      final projY = a.y + t * dy;
      final dist = math.sqrt(
        math.pow(pointXY.x - projX, 2) + math.pow(pointXY.y - projY, 2),
      );
      final segLen = math.sqrt(segLen2);
      if (dist < bestDistance) {
        bestDistance = dist;
        bestAlong = cumulative + segLen * t;
      }
      cumulative += segLen;
    }

    return ProjectionResult(
      distanceAlongMeters: bestAlong,
      distanceToPolylineMeters: bestDistance,
    );
  }

  static double? remainingDistanceMeters(
    List<LatLng> polyline,
    LatLng from,
    LatLng to,
  ) {
    if (polyline.length < 2) return null;
    final fromProj = projectDistanceAlongPolyline(polyline, from);
    final toProj = projectDistanceAlongPolyline(polyline, to);
    if (fromProj.distanceToPolylineMeters.isInfinite ||
        toProj.distanceToPolylineMeters.isInfinite)
      return null;
    return toProj.distanceAlongMeters - fromProj.distanceAlongMeters;
  }

  static double _degToRad(double deg) => deg * math.pi / 180.0;
}

class ProjectionResult {
  final double distanceAlongMeters;
  final double distanceToPolylineMeters;
  const ProjectionResult({
    required this.distanceAlongMeters,
    required this.distanceToPolylineMeters,
  });
}

class _LocalProjection {
  final double refLat;
  final double refLon;
  const _LocalProjection({required this.refLat, required this.refLon});

  _XY toXY(LatLng p) {
    const metersPerDegreeLat = 111320.0;
    final metersPerDegreeLon = 111320.0 * math.cos(refLat * math.pi / 180.0);
    return _XY(
      x: (p.longitude - refLon) * metersPerDegreeLon,
      y: (p.latitude - refLat) * metersPerDegreeLat,
    );
  }
}

class _XY {
  final double x;
  final double y;
  const _XY({required this.x, required this.y});
}
