import 'dart:async';
import 'dart:convert';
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
      vehicles.add(
        GtfsRealtimeVehiclePosition(
          entityId: entity.id,
          tripId: vehicle.hasTrip() ? vehicle.trip.tripId : null,
          routeId: vehicle.hasTrip() ? vehicle.trip.routeId : null,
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
          latitude: vehicle.hasPosition() ? vehicle.position.latitude : null,
          longitude: vehicle.hasPosition() ? vehicle.position.longitude : null,
          bearing: vehicle.hasPosition() && vehicle.position.hasBearing()
              ? vehicle.position.bearing
              : null,
          speedMps: vehicle.hasPosition() && vehicle.position.hasSpeed()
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
          routeId: tripUpdate.hasTrip() ? tripUpdate.trip.routeId : null,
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

class GtfsRealtimeParser {
  GtfsRealtimeSnapshot parse(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    DateTime? feedTimestamp;
    final vehicles = <GtfsRealtimeVehiclePosition>[];
    final tripUpdates = <GtfsRealtimeTripUpdate>[];

    while (!reader.isEof) {
      final tag = reader.readTag();
      final field = tag.fieldNumber;
      switch (field) {
        case 1:
          final feedHeader = _parseFeedHeader(reader.readLengthDelimited());
          feedTimestamp = feedHeader.timestamp ?? feedTimestamp;
          break;
        case 2:
          final entity = _parseFeedEntity(reader.readLengthDelimited());
          if (entity.vehicle != null) vehicles.add(entity.vehicle!);
          if (entity.tripUpdate != null) tripUpdates.add(entity.tripUpdate!);
          break;
        default:
          reader.skip(tag.wireType);
      }
    }

    return GtfsRealtimeSnapshot(
      feedTimestamp: feedTimestamp,
      vehicles: vehicles,
      tripUpdates: tripUpdates,
    );
  }

  _FeedHeader _parseFeedHeader(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    DateTime? timestamp;
    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 3:
          timestamp = _dateTimeFromSeconds(reader.readVarint());
          break;
        default:
          reader.skip(tag.wireType);
      }
    }
    return _FeedHeader(timestamp: timestamp);
  }

  _FeedEntity _parseFeedEntity(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    String? id;
    bool isDeleted = false;
    GtfsRealtimeVehiclePosition? vehicle;
    GtfsRealtimeTripUpdate? tripUpdate;

    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 1:
          id = reader.readString();
          break;
        case 2:
          isDeleted = reader.readVarint() != 0;
          break;
        case 3:
          tripUpdate = _parseTripUpdate(id ?? '', reader.readLengthDelimited());
          break;
        case 4:
          vehicle = _parseVehiclePosition(
            id ?? '',
            reader.readLengthDelimited(),
          );
          break;
        default:
          reader.skip(tag.wireType);
      }
    }

    if (isDeleted) {
      return _FeedEntity(id: id, vehicle: null, tripUpdate: null);
    }
    return _FeedEntity(id: id, vehicle: vehicle, tripUpdate: tripUpdate);
  }

  GtfsRealtimeVehiclePosition _parseVehiclePosition(
    String entityId,
    Uint8List bytes,
  ) {
    final reader = _ProtoReader(bytes);
    _TripDescriptor? trip;
    _VehicleDescriptor? vehicle;
    _Position? position;
    int? currentStopSequence;
    String? stopId;
    int? currentStatus;
    DateTime? timestamp;

    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 1:
          trip = _parseTripDescriptor(reader.readLengthDelimited());
          break;
        case 2:
          vehicle = _parseVehicleDescriptor(reader.readLengthDelimited());
          break;
        case 3:
          position = _parsePosition(reader.readLengthDelimited());
          break;
        case 4:
          currentStopSequence = reader.readVarint();
          break;
        case 5:
          stopId = reader.readString();
          break;
        case 6:
          currentStatus = reader.readVarint();
          break;
        case 7:
          timestamp = _dateTimeFromSeconds(reader.readVarint());
          break;
        default:
          reader.skip(tag.wireType);
      }
    }

    return GtfsRealtimeVehiclePosition(
      entityId: entityId,
      tripId: trip?.tripId,
      routeId: trip?.routeId,
      serviceDate: trip?.startDate,
      startTime: null,
      vehicleId: vehicle?.id,
      vehicleLabel: vehicle?.label,
      stopId: stopId,
      currentStopSequence: currentStopSequence,
      latitude: position?.latitude,
      longitude: position?.longitude,
      bearing: position?.bearing,
      speedMps: position?.speed,
      currentStatus: currentStatus,
      timestamp: timestamp,
    );
  }

  GtfsRealtimeTripUpdate _parseTripUpdate(String entityId, Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    _TripDescriptor? trip;
    DateTime? timestamp;
    final stopUpdates = <GtfsRealtimeStopTimeUpdate>[];

    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 1:
          trip = _parseTripDescriptor(reader.readLengthDelimited());
          break;
        case 3:
          // Vehicle descriptor is optional and ignored for our UI.
          reader.skip(tag.wireType);
          break;
        case 4:
          timestamp = _dateTimeFromSeconds(reader.readVarint());
          break;
        case 2:
          stopUpdates.add(_parseStopTimeUpdate(reader.readLengthDelimited()));
          break;
        case 5:
          // delay field in TripUpdate; not needed because we use explicit stop events when present.
          reader.skip(tag.wireType);
          break;
        default:
          reader.skip(tag.wireType);
      }
    }

    return GtfsRealtimeTripUpdate(
      entityId: entityId,
      tripId: trip?.tripId,
      routeId: trip?.routeId,
      serviceDate: trip?.startDate,
      startTime: null,
      timestamp: timestamp,
      stopTimeUpdates: stopUpdates,
    );
  }

  GtfsRealtimeStopTimeUpdate _parseStopTimeUpdate(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    int? stopSequence;
    String? stopId;
    _TimeEvent? arrival;
    _TimeEvent? departure;

    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 1:
          stopSequence = reader.readVarint();
          break;
        case 2:
          stopId = reader.readString();
          break;
        case 3:
          arrival = _parseTimeEvent(reader.readLengthDelimited());
          break;
        case 4:
          departure = _parseTimeEvent(reader.readLengthDelimited());
          break;
        default:
          reader.skip(tag.wireType);
      }
    }

    return GtfsRealtimeStopTimeUpdate(
      stopSequence: stopSequence,
      stopId: stopId,
      arrivalTime: arrival?.time,
      departureTime: departure?.time,
      arrivalDelaySeconds: arrival?.delay,
      departureDelaySeconds: departure?.delay,
    );
  }

  _TripDescriptor _parseTripDescriptor(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    String? tripId;
    String? routeId;
    String? startDate;

    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 1:
          tripId = reader.readString();
          break;
        case 2:
          routeId = reader.readString();
          break;
        case 5:
          startDate = reader.readString();
          break;
        default:
          reader.skip(tag.wireType);
      }
    }

    return _TripDescriptor(
      tripId: tripId,
      routeId: routeId,
      startDate: startDate,
    );
  }

  _VehicleDescriptor _parseVehicleDescriptor(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    String? id;
    String? label;
    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 1:
          id = reader.readString();
          break;
        case 2:
          label = reader.readString();
          break;
        default:
          reader.skip(tag.wireType);
      }
    }
    return _VehicleDescriptor(id: id, label: label);
  }

  _Position _parsePosition(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    double? latitude;
    double? longitude;
    double? bearing;
    double? speed;
    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 1:
          latitude = reader.readFloat32();
          break;
        case 2:
          longitude = reader.readFloat32();
          break;
        case 3:
          bearing = reader.readFloat32();
          break;
        case 5:
          speed = reader.readFloat32();
          break;
        default:
          reader.skip(tag.wireType);
      }
    }
    return _Position(
      latitude: latitude,
      longitude: longitude,
      bearing: bearing,
      speed: speed,
    );
  }

  _TimeEvent _parseTimeEvent(Uint8List bytes) {
    final reader = _ProtoReader(bytes);
    int? delay;
    DateTime? time;
    while (!reader.isEof) {
      final tag = reader.readTag();
      switch (tag.fieldNumber) {
        case 1:
          delay = reader.readVarint();
          break;
        case 2:
          time = _dateTimeFromSeconds(reader.readVarint());
          break;
        default:
          reader.skip(tag.wireType);
      }
    }
    return _TimeEvent(delay: delay, time: time);
  }
}

class _FeedHeader {
  final DateTime? timestamp;
  const _FeedHeader({required this.timestamp});
}

class _FeedEntity {
  final String? id;
  final GtfsRealtimeVehiclePosition? vehicle;
  final GtfsRealtimeTripUpdate? tripUpdate;
  const _FeedEntity({
    required this.id,
    required this.vehicle,
    required this.tripUpdate,
  });
}

class _TripDescriptor {
  final String? tripId;
  final String? routeId;
  final String? startDate;
  const _TripDescriptor({
    required this.tripId,
    required this.routeId,
    required this.startDate,
  });
}

class _VehicleDescriptor {
  final String? id;
  final String? label;
  const _VehicleDescriptor({required this.id, required this.label});
}

class _Position {
  final double? latitude;
  final double? longitude;
  final double? bearing;
  final double? speed;
  const _Position({
    required this.latitude,
    required this.longitude,
    required this.bearing,
    required this.speed,
  });
}

class _TimeEvent {
  final int? delay;
  final DateTime? time;
  const _TimeEvent({required this.delay, required this.time});
}

class _ProtoTag {
  final int fieldNumber;
  final int wireType;
  const _ProtoTag(this.fieldNumber, this.wireType);
}

class _ProtoReader {
  final Uint8List bytes;
  int _index = 0;

  _ProtoReader(this.bytes);

  bool get isEof => _index >= bytes.length;

  _ProtoTag readTag() {
    final tag = readVarint();
    return _ProtoTag(tag >> 3, tag & 0x7);
  }

  int readVarint() {
    var shift = 0;
    var result = 0;
    while (true) {
      if (_index >= bytes.length) {
        throw const FormatException('Unexpected end of protobuf varint');
      }
      final b = bytes[_index++];
      result |= (b & 0x7f) << shift;
      if ((b & 0x80) == 0) return result;
      shift += 7;
      if (shift > 63) {
        throw const FormatException('Protobuf varint too long');
      }
    }
  }

  Uint8List readLengthDelimited() {
    final length = readVarint();
    if (length < 0 || _index + length > bytes.length) {
      throw const FormatException('Invalid protobuf length');
    }
    final slice = bytes.sublist(_index, _index + length);
    _index += length;
    return Uint8List.fromList(slice);
  }

  String readString() {
    return utf8.decode(readLengthDelimited());
  }

  double readFloat32() {
    if (_index + 4 > bytes.length) {
      throw const FormatException('Unexpected end of float32');
    }
    final data = ByteData.sublistView(bytes, _index, _index + 4);
    _index += 4;
    return data.getFloat32(0, Endian.little);
  }

  void skip(int wireType) {
    switch (wireType) {
      case 0:
        readVarint();
        break;
      case 1:
        _index += 8;
        break;
      case 2:
        final len = readVarint();
        _index += len;
        break;
      case 5:
        _index += 4;
        break;
      default:
        throw FormatException('Unsupported protobuf wire type: $wireType');
    }
    if (_index > bytes.length) {
      throw const FormatException(
        'Unexpected end while skipping protobuf field',
      );
    }
  }
}

Uint8List _maybeDecompress(Uint8List bytes) {
  if (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
    return Uint8List.fromList(gzip.decode(bytes));
  }
  return bytes;
}

DateTime? _dateTimeFromSeconds(int seconds) {
  if (seconds <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(
    seconds * 1000,
    isUtc: true,
  ).toLocal();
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
