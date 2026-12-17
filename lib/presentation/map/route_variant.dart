// How the route selector filters variants by service calendar.
enum VariantDateFilter { today, all, specificDate }

// Simple model for a route variant (route + service + shape).
// key must be unique per variant e.g. '$routeId|$serviceId|$shapeId'
class RouteVariant {
  final String key;
  final String routeId;
  final String? serviceId;
  final String? shapeId;
  final int shapeCount;
  final String label;
  final bool activeToday;
  // Earliest/latest scheduled departure across this variant's trips, in GTFS
  // seconds-since-midnight (can exceed 86400 for after-midnight service).
  // Null when unknown (e.g. the no-trips fallback variant) — treated as
  // "always running" rather than filtered out.
  final int? firstDepartureSecs;
  final int? lastDepartureSecs;
  // Whether the label mentions a recognizable landmark (station, metro stop,
  // park, well-known neighborhood) — shown with a small marker in the picker
  // so a variant's destination reads as more than just an unfamiliar name.
  final bool isLandmark;
  RouteVariant({
    required this.key,
    required this.routeId,
    this.serviceId,
    this.shapeId,
    required this.shapeCount,
    required this.label,
    required this.activeToday,
    this.firstDepartureSecs,
    this.lastDepartureSecs,
    this.isLandmark = false,
  });
}

/// Every route sharing one short_name (e.g. all agencies/directions of
/// line "15"), grouped so the UI can offer one chip/row per line rather
/// than one per underlying GTFS route id.
class RouteGroup {
  final String shortName;
  final String? longName;
  final List<dynamic> routes;
  RouteGroup({required this.shortName, required this.routes, this.longName});
}
