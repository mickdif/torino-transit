import 'package:latlong2/latlong.dart';

import 'gtfs_realtime.dart';
import '../gtfs/gtfs_time.dart';

// Reconciling the static GTFS schedule with the live realtime feed: matching a
// scheduled trip to its live entity, and estimating when it will actually
// reach a stop. GTT's feed uses trip_ids from a different namespace than the
// bundled static GTFS, so they never match directly; route_id + start_time is
// the GTFS-RT spec's own recommended fallback. Pure functions over a snapshot
// — no app/UI/database state — so these rules can be unit-tested on their own.

/// Finds the live vehicle for [tripId]: exact trip_id first, then
/// route_id + start_time, then via a matching TripUpdate's vehicle descriptor.
/// Only returns vehicles that carry a usable position.
GtfsRealtimeVehiclePosition? findVehicleForTrip(
  GtfsRealtimeSnapshot snapshot,
  String tripId, {
  String? routeId,
  String? startTime,
}) {
  if (tripId.isNotEmpty) {
    for (final v in snapshot.vehicles) {
      if (v.tripId == tripId && v.latitude != null && v.longitude != null) {
        return v;
      }
    }
  }

  if (routeId != null && startTime != null) {
    for (final v in snapshot.vehicles) {
      if (v.routeId == routeId &&
          v.startTime == startTime &&
          v.latitude != null &&
          v.longitude != null) {
        return v;
      }
    }
  }

  final tu = findTripUpdateForTrip(
    snapshot,
    tripId,
    routeId: routeId,
    startTime: startTime,
  );
  if (tu == null) return null;

  if (tu.vehicleId != null) {
    for (final v in snapshot.vehicles) {
      if (v.vehicleId != null &&
          v.vehicleId == tu.vehicleId &&
          v.latitude != null &&
          v.longitude != null) {
        return v;
      }
    }
  }
  if (tu.vehicleLabel != null) {
    for (final v in snapshot.vehicles) {
      if (v.vehicleLabel != null &&
          v.vehicleLabel == tu.vehicleLabel &&
          v.latitude != null &&
          v.longitude != null) {
        return v;
      }
    }
  }
  return null;
}

/// Finds the live TripUpdate for a static [tripId]: exact trip_id match
/// first (per the GTFS-RT spec, though GTT's trip_ids never actually
/// coincide with the static schedule's — see the file-level comment), then
/// by route_id + start_time, cross-referencing the vehicle position feed to
/// get each candidate's route_id.
///
/// GTT's TripUpdate messages never populate their own TripDescriptor's
/// route_id (confirmed empirically: 0 non-empty route_id across hundreds of
/// live TripUpdates, vs. 100% presence on VehiclePosition) — so a direct
/// route_id+start_time match on the TripUpdate side alone can never succeed
/// against this feed. The vehicle position feed reliably carries route_id,
/// and ~95% of vehicle_ids are shared between the two feeds, so looking up
/// each start-time-matching TripUpdate's vehicle in the position feed is
/// the only currently-viable way to confirm which route it belongs to.
GtfsRealtimeTripUpdate? findTripUpdateForTrip(
  GtfsRealtimeSnapshot snapshot,
  String tripId, {
  String? routeId,
  String? startTime,
}) {
  if (tripId.isNotEmpty) {
    for (final u in snapshot.tripUpdates) {
      if (u.tripId == tripId) return u;
    }
  }
  if (routeId == null || startTime == null) return null;

  // Direct match, kept first in case GTT ever starts populating route_id.
  for (final u in snapshot.tripUpdates) {
    if (u.routeId == routeId && u.startTime == startTime) return u;
  }

  final routeIdByVehicleId = <String, String>{};
  for (final v in snapshot.vehicles) {
    if (v.vehicleId != null && v.routeId != null) {
      routeIdByVehicleId[v.vehicleId!] = v.routeId!;
    }
  }
  for (final u in snapshot.tripUpdates) {
    if (u.startTime != startTime || u.vehicleId == null) continue;
    if (routeIdByVehicleId[u.vehicleId!] == routeId) return u;
  }
  return null;
}

/// Arrival time for [stopSequence]/[stopId] taken straight from [tripUpdate]'s
/// own predictions — the authoritative source when the feed provides one.
/// Prefers an absolute arrival/departure time, and falls back to applying the
/// reported delay to [scheduledDepartureTime] (a GTFS "HH:MM:SS" string).
/// Returns null when this trip update says nothing about this stop.
DateTime? estimateArrivalFromTripUpdate({
  required GtfsRealtimeTripUpdate tripUpdate,
  required int stopSequence,
  required String stopId,
  required String scheduledDepartureTime,
  required DateTime now,
}) {
  GtfsRealtimeStopTimeUpdate? matching;
  for (final update in tripUpdate.stopTimeUpdates) {
    if (update.stopSequence != null && update.stopSequence == stopSequence) {
      matching = update;
      break;
    }
    if (update.stopId != null && update.stopId == stopId) {
      matching = update;
      break;
    }
  }
  if (matching == null) return null;

  if (matching.arrivalTime != null) return matching.arrivalTime;
  if (matching.departureTime != null) return matching.departureTime;
  final delay = matching.arrivalDelaySeconds ?? matching.departureDelaySeconds;
  if (delay == null) return null;
  return dateTimeFromGtfsSeconds(
    now,
    parseGtfsTime(scheduledDepartureTime),
    now: now,
  ).add(Duration(seconds: delay));
}

/// Fallback estimate for feeds that report positions but no predictions:
/// measures how far the vehicle still has to travel along its own route shape
/// to reach the stop, then divides by its speed. Falls back to a 7 m/s
/// (~25 km/h) city average when the feed reports no usable speed.
///
/// Returns null when the geometry can't place the vehicle on the shape, or
/// when the result is implausible (already passed, or more than 3 hours out —
/// usually a sign the vehicle was matched to the wrong shape).
///
/// NOT currently called by the app — suspended, not deleted. It assumes the
/// vehicle is physically following its published static shape, which breaks
/// down under an active detour: confirmed live against a real GTT service
/// alert, where a vehicle that had already passed a stop (on its detoured
/// path) was shown as still approaching, because its real GPS position
/// still projected somewhere onto the un-detoured static shape. The product
/// decision is that an arrival time should only ever come from GTT's own
/// prediction (or the plain schedule), never from our own extrapolation. A
/// future schedule+delay-based estimate may be worth revisiting instead.
DateTime? estimateArrivalFromVehiclePosition({
  required GtfsRealtimeVehiclePosition vehicle,
  required List<LatLng> shapePoints,
  required LatLng stopPoint,
  required DateTime now,
}) {
  if (vehicle.latitude == null || vehicle.longitude == null) return null;
  if (shapePoints.length < 2) return null;

  final remaining = RealtimeGeometry.remainingDistanceMeters(
    shapePoints,
    LatLng(vehicle.latitude!, vehicle.longitude!),
    stopPoint,
  );
  if (remaining == null || remaining <= 0 || remaining.isNaN) return null;

  final speed = (vehicle.speedMps != null && vehicle.speedMps! > 0.5)
      ? vehicle.speedMps!
      : 7.0;
  final seconds = (remaining / speed).round();
  if (seconds <= 0 || seconds > 3 * 3600) return null;
  return now.add(Duration(seconds: seconds));
}
