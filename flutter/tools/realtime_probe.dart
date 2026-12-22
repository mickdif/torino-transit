import 'dart:io';

import 'package:torino_transit/data/realtime/gtfs_realtime.dart';

Future<void> main(List<String> args) async {
  final service = GtfsRealtimeService();
  try {
    final snapshot = await service.fetchSnapshot();
    stdout.writeln('feedTimestamp=${snapshot.feedTimestamp}');
    stdout.writeln('vehicles=${snapshot.vehicles.length}');
    stdout.writeln('tripUpdates=${snapshot.tripUpdates.length}');

    for (final v in snapshot.vehicles.take(10)) {
      stdout.writeln('vehicle entity=${v.entityId} tripId=${v.tripId} routeId=${v.routeId} vehicleId=${v.vehicleId} label=${v.vehicleLabel} lat=${v.latitude} lon=${v.longitude} bearing=${v.bearing} speed=${v.speedMps}');
    }

    for (final u in snapshot.tripUpdates.take(10)) {
      stdout.writeln('tripUpdate entity=${u.entityId} tripId=${u.tripId} routeId=${u.routeId} serviceDate=${u.serviceDate} stopUpdates=${u.stopTimeUpdates.length}');
      for (final s in u.stopTimeUpdates.take(3)) {
        stdout.writeln('  stop seq=${s.stopSequence} stopId=${s.stopId} arrival=${s.arrivalTime} departure=${s.departureTime} arrivalDelay=${s.arrivalDelaySeconds} departureDelay=${s.departureDelaySeconds}');
      }
    }
  } catch (e, st) {
    stdout.writeln('ERROR: $e');
    stdout.writeln(st.toString());
    rethrow;
  } finally {
    service.close();
  }
}

