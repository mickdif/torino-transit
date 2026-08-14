import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:torino_transit/data/realtime/gtfs_realtime.dart';
import 'package:torino_transit/presentation/map/route_style.dart';

// Marker and badge builders for the map screen: the coloured circular line
// badge, the ETA pill, stop pins, and live vehicle markers. Pure functions of
// their arguments — no widget state — so the map screen only has to gather
// the right inputs and hand them here.

/// The coloured circular badge for a line, e.g. the "15" in green — used in
/// the stop menu, the line picker, and (larger) standing in for a vehicle's
/// own badge on the map.
Widget buildRouteBadge(
  dynamic route,
  String label, {
  double size = 36,
  double fontSize = 12,
}) {
  final isNight = route != null ? routeIsNight(route) : false;
  final color = isNight ? nightLineFillColor : colorForRoute(route);
  return Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: isNight
          ? Border.all(color: nightLineBorderColor, width: 2)
          : null,
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.bold,
        fontSize: fontSize,
      ),
    ),
  );
}

/// Countdown pill for "Linee vicino a te" — "10' · 22'" (next and the one
/// after), or just "10'" when there's no second one. Kept in its own fixed
/// element rather than appended to the row's text so it's never the part
/// that gets ellipsized when the line/headsign text is long.
Widget buildEtaPill(BuildContext context, int? minutes, int? minutes2) {
  final scheme = Theme.of(context).colorScheme;
  final String text;
  if (minutes == null) {
    text = '—';
  } else if (minutes <= 0) {
    text = minutes2 != null ? "in arrivo · $minutes2'" : 'in arrivo';
  } else {
    text = minutes2 != null ? "$minutes' · $minutes2'" : "$minutes'";
  }
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: scheme.onPrimaryContainer,
        fontWeight: FontWeight.bold,
        fontSize: 12,
      ),
    ),
  );
}

/// Stop markers always show a badge — the palina code by default, or the
/// station name for metro stops (riders navigate the metro by name rather
/// than by palina code) when [showStopNames] is on, falling back to a plain
/// pin if neither is available.
Marker buildStopMarker({
  required String stopId,
  required String? stopCode,
  required double lat,
  required double lon,
  required Color pinColor,
  required VoidCallback onTap,
  required bool showStopNames,
  required String Function(String raw) cleanStopName,
  String? stopName,
  bool isMetro = false,
}) {
  final cleanedName = stopName != null && stopName.isNotEmpty
      ? cleanStopName(stopName)
      : stopName;
  final showingName =
      cleanedName != null &&
      cleanedName.isNotEmpty &&
      (isMetro || showStopNames);
  final label = showingName
      ? (isMetro ? metroStationLabel(cleanedName) : cleanedName)
      : stopCode;
  if (label != null && label.isNotEmpty) {
    // Size the badge to the label instead of truncating it — palina codes
    // are short so this stays compact, while stop/station names get a wider
    // cap with ellipsis so they don't sprawl across the map.
    final maxWidth = showingName ? 140.0 : 60.0;
    final width = (label.length * 7.0 + 16).clamp(28.0, maxWidth);
    return Marker(
      width: width,
      height: 24,
      point: LatLng(lat, lon),
      builder: (ctx) => GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: pinColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isMetro ? Colors.red : Colors.white,
              width: 1.5,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: showingName
                ? TextOverflow.ellipsis
                : TextOverflow.visible,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
  return Marker(
    width: 40,
    height: 40,
    point: LatLng(lat, lon),
    builder: (ctx) => GestureDetector(
      onTap: onTap,
      child: Icon(Icons.location_on, color: pinColor, size: 28),
    ),
  );
}

/// One live vehicle's badge on the map: same fill/border language as the
/// line and stop-code badges, plus a direction wedge when [bearing] is
/// available, so a vehicle reads as "that badge, on the move" instead of a
/// new motif.
Marker buildVehicleMarker({
  required GtfsRealtimeVehiclePosition vehicle,
  required dynamic route,
  required double? bearing,
}) {
  final isNight = route != null ? routeIsNight(route) : false;
  final color = isNight ? nightLineFillColor : colorForRoute(route);
  final label =
      (route?.shortName ??
              vehicle.vehicleLabel ??
              vehicle.vehicleId ??
              vehicle.routeId)
          .toString();

  return Marker(
    width: 56,
    height: 56,
    point: LatLng(vehicle.latitude!, vehicle.longitude!),
    builder: (ctx) => Tooltip(
      message: 'Mezzo $label',
      child: GestureDetector(
        onTap: () {
          // TODO: optional vehicle detail sheet.
        },
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(
                  color: isNight ? nightLineBorderColor : Colors.white,
                  width: 2.5,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(iconForRoute(route), color: Colors.white, size: 16),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            // Direction wedge attached to the badge's rim — orbits around the
            // circle as bearing changes, so it stays centered on the route
            // line instead of sitting fixed in a corner. The main pictogram
            // stays upright regardless.
            if (bearing != null)
              SizedBox(
                width: 44,
                height: 44,
                child: Transform.rotate(
                  angle: bearing * math.pi / 180,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Transform.translate(
                      offset: const Offset(0, -6),
                      child: const Icon(
                        Icons.arrow_drop_up,
                        size: 28,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
