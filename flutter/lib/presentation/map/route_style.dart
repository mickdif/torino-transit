import 'package:flutter/material.dart';

// How a GTFS route is drawn: category checks (mode, night line) and the
// color/icon/label rules derived from them. Pure functions over a route
// (dynamic — a Drift `Route` row or similar with `routeType`/`agencyId`/
// `longName`), so they're shared identically by the route badge, the vehicle
// markers, and the line picker chips without any widget state.

/// GTFS route_type: 0 = tram, 1 = metro/subway (see routes.txt, e.g. "METROU").
bool routeIsTram(dynamic route) {
  try {
    final rt = route.routeType;
    if (rt == null) return false;
    if (rt is int) return rt == 0;
    return rt.toString() == '0';
  } catch (_) {
    return false;
  }
}

bool routeIsMetro(dynamic route) {
  try {
    final rt = route.routeType;
    if (rt == null) return false;
    if (rt is int) return rt == 1;
    return rt.toString() == '1';
  } catch (_) {
    return false;
  }
}

/// route_long_name starts with "notturna" for night lines in this feed
/// (e.g. "notturna, piazza Vittorio Veneto - via Cafasso") — the short_name
/// has no consistent prefix for them (N04, S05, W15, E68 are all night), so
/// the long name is the only reliable signal.
bool routeIsNight(dynamic route) {
  try {
    final longName = (route.longName ?? '').toString().trim().toLowerCase();
    return longName.startsWith('notturna');
  } catch (_) {
    return false;
  }
}

/// Shared "night" palette — used by the night-line chips, the moon filter
/// toggle, and every badge/marker for a night route, so they all read as the
/// same visual language: a midnight-blue fill with a moon-yellow border.
const Color nightLineFillColor = Color(0xFF191970); // midnight blue
final Color nightLineBorderColor = Colors.amber.shade600;

/// Color by category, used for the vehicle icon, the drawn route line and its
/// number label: metro red, urban tram green, urban bus blue, extraurbano
/// orange, anything else (e.g. ferroviario/turistici) purple. Night lines
/// override this with [nightLineFillColor] at the call site.
Color colorForRoute(dynamic route) {
  if (route == null) return Colors.blue;
  if (routeIsMetro(route)) return Colors.red;
  final agencyId = (route.agencyId ?? '').toString();
  if (agencyId == 'E') return Colors.orange;
  if (agencyId == 'U') {
    return routeIsTram(route) ? Colors.green : Colors.blue;
  }
  return Colors.purple;
}

/// Distinct pictogram per mode so bus/tram/metro read at a glance without
/// relying on color alone.
IconData iconForRoute(dynamic route) {
  if (route == null) return Icons.directions_bus;
  if (routeIsMetro(route)) return Icons.subway;
  if (routeIsTram(route)) return Icons.tram;
  return Icons.directions_bus;
}

/// "METRO FERMI" -> "M1 - FERMI": drops the redundant "Metro" word (the
/// badge's red border already says that) and prefixes the line instead.
String metroStationLabel(String name) {
  final stripped = name.replaceFirst(
    RegExp(r'^metro\s+', caseSensitive: false),
    '',
  );
  return 'M1 - $stripped';
}
