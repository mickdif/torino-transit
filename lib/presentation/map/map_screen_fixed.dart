import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:torino_transit/data/local/database.dart';
import 'package:torino_transit/data/gtfs/gtfs_importer.dart';
import 'package:torino_transit/data/gtfs/gtfs_service_calendar.dart';
import 'package:torino_transit/data/realtime/gtfs_realtime.dart';
import 'package:drift/drift.dart' as drift;

// Simple model for a route variant (route + service + shape)
// key must be unique per variant e.g. '$routeId|$serviceId|$shapeId'
class RouteVariant {
  final String key;
  final String routeId;
  final String? serviceId;
  final String? shapeId;
  final int shapeCount;
  final String label;
  final bool activeToday;
  RouteVariant({
    required this.key,
    required this.routeId,
    this.serviceId,
    this.shapeId,
    required this.shapeCount,
    required this.label,
    required this.activeToday,
  });
}

class RouteGroup {
  final String shortName;
  final String? longName;
  final List<dynamic> routes;
  RouteGroup({required this.shortName, required this.routes, this.longName});
}

// Small value object used when projecting a LatLng onto a polyline.
class _ProjectPointResult {
  final LatLng? point;
  final int segmentIndex;
  final double t;
  final double distanceMeters;
  const _ProjectPointResult(
    this.point,
    this.segmentIndex,
    this.t,
    this.distanceMeters,
  );
}

class MapScreenFixed extends StatefulWidget {
  const MapScreenFixed({super.key});

  @override
  State<MapScreenFixed> createState() => _MapScreenFixedState();
}

class _MapScreenFixedState extends State<MapScreenFixed> {
  static final _torinoCenter = LatLng(45.0703, 7.6869);
  final MapController _mapController = MapController();
  double _currentZoom = 13.0;
  LatLng _currentCenter = _torinoCenter;
  // Treat departures up to this past tolerance as still "current"
  static const Duration _pastTolerance = Duration(minutes: 5);

  final AppDatabase _db = AppDatabase();

  // Available routes from DB (kept as dynamic to avoid name clashes with Flutter's Route type)
  List _routes = [];
  List<RouteGroup> _routeGroups = [];
  // Routes split by agency_id semantics: 'U' = urbano, 'E' = extraurbano
  // Each entry is a map { 'route': <db row>, 'isTram': bool }
  List<Map<String, dynamic>> _urbanRoutes = [];
  List<Map<String, dynamic>> _extraUrbanRoutes = [];
  // Routes with agency_id different from 'U' or 'E'
  List<Map<String, dynamic>> _otherRoutes = [];

  // Variants: routeId -> list of variants (service/shape combinations)
  final Map<String, List<RouteVariant>> _routeVariants = {};
  // Lookup variantKey -> RouteVariant
  final Map<String, RouteVariant> _variantsByKey = {};
  // Selected variants (keys)
  final Set<String> _selectedVariantKeys = {};

  // Map variantKey -> polyline points
  final Map<String, List<LatLng>> _variantPointsMap = {};
  // Cache shapeId -> polyline points, used for realtime ETA estimation
  final Map<String, List<LatLng>> _shapePointsCache = {};
  // Map variantKey -> display color
  final Map<String, Color> _variantColors = {};

  // Markers for stops belonging to selected variants
  List<Marker> _selectedStopMarkers = [];
  // Markers for stops in the current viewport when user requests them
  List<Marker> _viewportStopMarkers = [];
  bool _showViewportStops = false;
  // Zoom threshold above which stop markers are shown
  final double _stopsZoomThreshold = 15.0;

  // When true, stop markers render as badges listing the short names of the
  // routes serving them (filtered by _activeRouteFilter) instead of a plain pin.
  bool _showStopRouteBadges = false;
  // stopId -> sorted route short names serving it, refreshed whenever stop
  // markers are (re)loaded while _showStopRouteBadges is enabled.
  Map<String, List<String>> _stopRouteNames = {};

  GtfsServiceCalendar? _serviceCalendar;
  // Active filter for which routes should be shown in the selector / used when
  // querying viewport stops. Default to urbano ('U') as requested, but note
  // that we still keep variant selection empty on startup for simplicity.
  // Allowed values: 'ALL', 'U', 'E', or any other agency id present in the DB.
  String _activeRouteFilter = 'U';
  bool _showAllVariants = false;
  String _routeSearchQuery = '';

  final GtfsRealtimeService _realtimeService = GtfsRealtimeService();
  Timer? _realtimeTimer;
  Timer? _viewportDebounceTimer;
  bool _realtimePolling = false;
  GtfsRealtimeSnapshot _realtimeSnapshot = GtfsRealtimeSnapshot.empty;
  DateTime? _lastRealtimeFetch;
  // Trip currently highlighted by the user (tapped). We show a red arrow for it.
  String? _highlightedTripId;
  LatLng? _highlightedTripPosition;
  // Shape id for the highlighted trip (if available) to enable splitting the polyline.
  String? _highlightedShapeId;

  // Simple model for a route variant (route + service + shape)
  // key must be unique per variant e.g. '$routeId|$serviceId|$shapeId'

  @override
  void initState() {
    super.initState();
    _loadRouteData();
    _startRealtimePolling();
  }

  @override
  void dispose() {
    _realtimeTimer?.cancel();
    _viewportDebounceTimer?.cancel();
    _realtimeService.close();
    _db.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Torino Transit')),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              center: _torinoCenter,
              zoom: _currentZoom,
              minZoom: 0,
              maxZoom: 19,
              onPositionChanged: (pos, hasGesture) {
                final prevZoom = _currentZoom;
                final newZoom = pos.zoom ?? _currentZoom;
                final newCenter = pos.center ?? _currentCenter;
                final wasBelow = prevZoom < _stopsZoomThreshold;
                final nowAbove = newZoom >= _stopsZoomThreshold;
                setState(() {
                  _currentZoom = newZoom;
                  _currentCenter = newCenter;
                });
                // If we've just zoomed in beyond the threshold, (re)load stop markers
                if (wasBelow && nowAbove) {
                  _loadStopsForSelectedVariants();
                } else if (newZoom >= _stopsZoomThreshold) {
                  _viewportDebounceTimer?.cancel();
                  _viewportDebounceTimer = Timer(
                    const Duration(milliseconds: 250),
                    () {
                      if (mounted) {
                        if (_showViewportStops) {
                          _loadStopsInViewport();
                        } else {
                          _loadStopsForSelectedVariants();
                        }
                      }
                    },
                  );
                }
                // If viewport-stop mode is enabled, whenever the map moves while zoomed-in
                // refresh the viewport stops (debounced above). If zoom is below threshold
                // we clear viewport stops.
                if (_showViewportStops && newZoom < _stopsZoomThreshold) {
                  _viewportStopMarkers = [];
                  if (mounted) setState(() {});
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate:
                    'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
                userAgentPackageName: 'it.example.torino_transit',
                maxNativeZoom: 19,
                maxZoom: 19,
                backgroundColor: Colors.grey.shade200,
              ),

              if (_variantPointsMap.isNotEmpty)
                Builder(
                  builder: (_) {
                    final polylines = <Polyline>[];
                    for (final e in _variantPointsMap.entries.where(
                      (e) => _selectedVariantKeys.contains(e.key),
                    )) {
                      final variantKey = e.key;
                      final pts = e.value;
                      final baseColor =
                          _variantColors[variantKey] ?? Colors.blueAccent;

                      // If this variant corresponds to the highlighted shape, try to split
                      final variant = _variantsByKey[variantKey];
                      final shapeId = variant?.shapeId;
                      if (shapeId != null &&
                          _highlightedShapeId != null &&
                          shapeId == _highlightedShapeId &&
                          pts.length >= 2) {
                        // get the realtime vehicle position for the highlighted trip if present
                        GtfsRealtimeVehiclePosition? hv;
                        for (final v in _realtimeSnapshot.vehicles) {
                          if (v.tripId == _highlightedTripId) {
                            hv = v;
                            break;
                          }
                        }

                        final refPos =
                            (hv != null &&
                                hv.latitude != null &&
                                hv.longitude != null)
                            ? LatLng(hv.latitude!, hv.longitude!)
                            : _highlightedTripPosition;

                        if (refPos != null) {
                          final proj = _projectPointOntoShape(pts, refPos);
                          // only split if the projection is reasonably close to the route
                          if (proj.point != null &&
                              proj.distanceMeters < 500.0) {
                            final past = _sublistBetween(
                              pts,
                              0,
                              0.0,
                              proj.segmentIndex,
                              proj.t,
                            );
                            final future = _sublistBetween(
                              pts,
                              proj.segmentIndex,
                              proj.t,
                              pts.length - 2,
                              1.0,
                            );
                            if (past.length >= 2)
                              polylines.add(
                                Polyline(
                                  points: past,
                                  color: baseColor.withOpacity(0.35),
                                  strokeWidth: 4.0,
                                ),
                              );
                            if (future.length >= 2)
                              polylines.add(
                                Polyline(
                                  points: future,
                                  color: baseColor,
                                  strokeWidth: 5.0,
                                ),
                              );
                            continue;
                          }
                        }
                      }

                      // Default: draw full polyline
                      polylines.add(
                        Polyline(
                          points: pts,
                          strokeWidth: 4.0,
                          color: baseColor,
                        ),
                      );
                    }
                    return PolylineLayer(polylines: polylines);
                  },
                ),

              // Viewport stops (toggled by the user) - only when zoomed in enough
              if (_viewportStopMarkers.isNotEmpty &&
                  _currentZoom >= _stopsZoomThreshold)
                MarkerLayer(markers: _viewportStopMarkers),

              // Show stop markers for selected variants only when zoomed in enough
              if (_selectedStopMarkers.isNotEmpty &&
                  _currentZoom >= _stopsZoomThreshold)
                MarkerLayer(markers: _selectedStopMarkers),

              // Vehicles (including the highlighted trip's red arrow) painted last
              // so they stay on top of stop pins/badges instead of being hidden under them.
              Builder(
                builder: (_) {
                  final vehicleMarkers = _buildVehicleMarkers();
                  if (vehicleMarkers.isEmpty) return const SizedBox.shrink();
                  return MarkerLayer(markers: vehicleMarkers);
                },
              ),
            ],
          ),

          Positioned(
            right: 12,
            bottom: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton(
                  heroTag: 'zoom_in',
                  mini: true,
                  onPressed: () {
                    final newZoom = (_currentZoom + 1).clamp(0.0, 19.0);
                    _mapController.move(_currentCenter, newZoom);
                    setState(() => _currentZoom = newZoom);
                  },
                  child: const Icon(Icons.add),
                ),
                const SizedBox(height: 8),
                FloatingActionButton(
                  heroTag: 'zoom_out',
                  mini: true,
                  onPressed: () {
                    final newZoom = (_currentZoom - 1).clamp(0.0, 19.0);
                    _mapController.move(_currentCenter, newZoom);
                    setState(() => _currentZoom = newZoom);
                  },
                  child: const Icon(Icons.remove),
                ),
                const SizedBox(height: 8),
                FloatingActionButton(
                  heroTag: 'zoom_reset',
                  mini: true,
                  onPressed: () {
                    final resetZoom = 13.0;
                    _mapController.move(_torinoCenter, resetZoom);
                    setState(() {
                      _currentZoom = resetZoom;
                      _currentCenter = _torinoCenter;
                    });
                  },
                  child: const Icon(Icons.my_location),
                ),
              ],
            ),
          ),

          // Route selector button (top-left)
          Positioned(
            left: 12,
            top: 12,
            child: FloatingActionButton(
              heroTag: 'routes_menu',
              mini: true,
              onPressed: _openRouteSelector,
              child: const Icon(Icons.directions_bus),
            ),
          ),

          // Button to toggle showing all stops in current viewport (requires zoom)
          Positioned(
            left: 12,
            top: 72,
            child: FloatingActionButton(
              heroTag: 'viewport_stops',
              mini: true,
              onPressed: _toggleViewportStops,
              child: const Icon(Icons.place),
            ),
          ),

          // Button to toggle showing which routes serve each visible stop
          Positioned(
            left: 12,
            top: 132,
            child: FloatingActionButton(
              heroTag: 'stop_route_badges',
              mini: true,
              backgroundColor: _showStopRouteBadges
                  ? Theme.of(context).colorScheme.primary
                  : null,
              foregroundColor: _showStopRouteBadges
                  ? Theme.of(context).colorScheme.onPrimary
                  : null,
              onPressed: _toggleStopRouteBadges,
              child: const Icon(Icons.route),
            ),
          ),

          Positioned(
            right: 12,
            top: 12,
            child: FloatingActionButton(
              heroTag: 'debug_db',
              mini: true,
              onPressed: _debugDbStats,
              child: const Icon(Icons.info_outline),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadRouteData() async {
    final routes = await _db.select(_db.routes).get();
    _routes = routes;
    // Build urban / extraurban lists based on agency_id convention
    _urbanRoutes = [];
    _extraUrbanRoutes = [];
    _otherRoutes = [];
    for (final r in routes) {
      final agencyId = (r.agencyId ?? '').toString();
      final entry = {'route': r, 'isTram': _routeIsTram(r)};
      if (agencyId == 'U') {
        _urbanRoutes.add(entry);
      } else if (agencyId == 'E') {
        _extraUrbanRoutes.add(entry);
      } else {
        _otherRoutes.add(entry);
      }
    }
    _routeGroups = _buildRouteGroups(routes);

    _serviceCalendar ??= await GtfsServiceCalendar.loadFromAssets();

    // Build variants (service/shape combinations) for each route
    await _buildRouteVariants();

    // Clear existing polylines/colors and reload only for selected variants
    _variantPointsMap.clear();
    _variantColors.clear();
    _shapePointsCache.clear();

    // Load shapes for selected variants (if any)
    for (final key in _selectedVariantKeys) {
      final v = _variantsByKey[key];
      if (v != null) {
        await _loadVariantShape(v);
      }
    }

    // Load stops for selected variants
    await _loadStopsForSelectedVariants();

    if (!mounted) return;
    setState(() {});
    _refreshRealtimeSnapshot();
  }

  Future<void> _buildRouteVariants() async {
    _routeVariants.clear();
    _variantsByKey.clear();

    final today = DateTime.now();

    for (final rt in _routes) {
      final routeId = rt.id as String;
      final tripsForRoute = await (_db.select(
        _db.trips,
      )..where((t) => t.routeId.equals(routeId))).get();

      // Build a mapping: serviceId -> shapeId -> list of trips (so we can create a variant per shape/direction)
      final Map<String, Map<String, List<dynamic>>> serviceShapeMap = {};
      for (final tr in tripsForRoute) {
        final serviceId = (tr.serviceId ?? '').toString();
        final shapeId = (tr.shapeId ?? '').toString();
        serviceShapeMap.putIfAbsent(serviceId, () => {});
        serviceShapeMap[serviceId]!.putIfAbsent(shapeId, () => []).add(tr);
      }

      final variants = <RouteVariant>[];

      for (final serviceEntry in serviceShapeMap.entries) {
        final serviceId = serviceEntry.key;
        final shapeMap = serviceEntry.value;
        final serviceLabel = serviceId.isEmpty
            ? 'default'
            : (_serviceCalendar?.labelFor(serviceId) ??
                  _friendlyServiceLabel(serviceId));
        final isServiceActive = serviceId.isEmpty
            ? true
            : (_serviceCalendar?.isActive(serviceId, today) ?? true);

        for (final shapeEntry in shapeMap.entries) {
          final shapeId = shapeEntry.key;
          final tripsList = shapeEntry.value;
          final key = '$routeId|$serviceId|$shapeId';

          final baseLabel = serviceId.isEmpty
              ? rt.shortName
              : '${rt.shortName} - $serviceLabel';
          String directionNote = '';
          int shapeCount = 1;

          // Try to infer a human-friendly direction label from the trip's first/last stops
          if (tripsList.isNotEmpty) {
            try {
              final sampleTrip = tripsList.first;
              final tripId = sampleTrip.id as String;
              final stopTimes =
                  await (_db.select(_db.stopTimes)
                        ..where((st) => st.tripId.equals(tripId))
                        ..orderBy([
                          (st) =>
                              drift.OrderingTerm(expression: st.stopSequence),
                        ]))
                      .get();
              if (stopTimes.isNotEmpty) {
                final startStopId = stopTimes.first.stopId;
                final endStopId = stopTimes.last.stopId;
                final stopsRows = await (_db.select(
                  _db.stops,
                )..where((s) => s.id.isIn([startStopId, endStopId]))).get();
                final stopsById = {for (final s in stopsRows) s.id: s};
                final startName = stopsById[startStopId]?.name ?? startStopId;
                final endName = stopsById[endStopId]?.name ?? endStopId;
                directionNote = '$startName → $endName';
              } else if (shapeId.isNotEmpty) {
                directionNote = 'tracciato $shapeId';
              }
            } catch (e) {
              if (shapeId.isNotEmpty) directionNote = 'tracciato $shapeId';
            }
          } else if (shapeId.isNotEmpty) {
            directionNote = 'tracciato $shapeId';
          }

          final label = directionNote.isNotEmpty
              ? '$baseLabel • $directionNote'
              : baseLabel;
          final v = RouteVariant(
            key: key,
            routeId: routeId,
            serviceId: serviceId.isEmpty ? null : serviceId,
            shapeId: shapeId.isEmpty ? null : shapeId,
            shapeCount: shapeCount,
            label: label,
            activeToday: isServiceActive && tripsList.isNotEmpty,
          );
          variants.add(v);
          _variantsByKey[key] = v;
        }
      }

      // If route had no trips at all, still add a default variant
      if (variants.isEmpty) {
        final key = '$routeId||';
        final label = '${rt.shortName}';
        final v = RouteVariant(
          key: key,
          routeId: routeId,
          serviceId: null,
          shapeId: null,
          shapeCount: 0,
          label: label,
          activeToday: true,
        );
        variants.add(v);
        _variantsByKey[key] = v;
      }

      _routeVariants[routeId] = variants;
    }

    // Remove any selected keys that no longer exist
    _selectedVariantKeys.removeWhere((k) => !_variantsByKey.containsKey(k));
    // Do NOT auto-select active variants on startup: leave selection empty by default.
    // The user can choose variants manually, or use the 'Tutte' / 'Nessuna' buttons.
  }

  List<RouteGroup> _buildRouteGroups(List routes) {
    final byShortName = <String, List<dynamic>>{};
    for (final r in routes) {
      final shortName = (r.shortName ?? '').toString().trim().isEmpty
          ? (r.id ?? '').toString()
          : r.shortName.toString().trim();
      byShortName.putIfAbsent(shortName, () => <dynamic>[]).add(r);
    }

    final groups = byShortName.entries.map((entry) {
      final routesInGroup = entry.value;
      String? longName;
      for (final r in routesInGroup) {
        final ln = (r.longName ?? '').toString().trim();
        if (ln.isNotEmpty) {
          longName = ln;
          break;
        }
      }
      return RouteGroup(
        shortName: entry.key,
        longName: longName,
        routes: routesInGroup,
      );
    }).toList();

    groups.sort((a, b) => _compareRouteShortName(a.shortName, b.shortName));
    return groups;
  }

  // Compare route short names numerically when possible so that '10' comes before '11' and '100' after '99'.
  // If both names have a leading number, compare those numbers first and fall back to suffix comparison.
  int _compareRouteShortName(String a, String b) {
    final numRe = RegExp(r'^(\d+)');
    final ma = numRe.firstMatch(a);
    final mb = numRe.firstMatch(b);
    final na = ma != null ? int.tryParse(ma.group(1)!) : null;
    final nb = mb != null ? int.tryParse(mb.group(1)!) : null;
    if (na != null && nb != null) {
      if (na != nb) return na.compareTo(nb);
      final sa = a.substring(ma!.group(1)!.length);
      final sb = b.substring(mb!.group(1)!.length);
      return sa.compareTo(sb);
    }
    if (na != null && nb == null) return -1;
    if (na == null && nb != null) return 1;
    return a.compareTo(b);
  }

  Future<void> _loadVariantShape(RouteVariant v) async {
    try {
      if (v.shapeId == null || v.shapeId!.isEmpty) return;
      final shapeRows =
          await (_db.select(_db.shapePoints)
                ..where((s) => s.shapeId.equals(v.shapeId!))
                ..orderBy([(s) => drift.OrderingTerm(expression: s.sequence)]))
              .get();
      final points = shapeRows.map((s) => LatLng(s.lat, s.lon)).toList();
      _variantPointsMap[v.key] = points;
      _shapePointsCache[v.shapeId!] = points;
      // color per variant: try route color first
      dynamic route;
      for (final r in _routes) {
        if (r.id == v.routeId) {
          route = r;
          break;
        }
      }
      final color = _parseColor(route?.color as String?, _variantColors.length);
      _variantColors[v.key] = color;
      if (mounted) setState(() {});
      _fitToSelectedVariants();
    } catch (e) {
      debugPrint('Failed loading variant shape ${v.key}: $e');
    }
  }

  void _fitToSelectedVariants() {
    final allPoints = _variantPointsMap.entries
        .where((e) => _selectedVariantKeys.contains(e.key))
        .expand((e) => e.value)
        .toList();
    if (allPoints.isEmpty) return;
    try {
      final bounds = LatLngBounds.fromPoints(allPoints);
      _mapController.fitBounds(
        bounds,
        options: FitBoundsOptions(padding: EdgeInsets.all(40)),
      );
    } catch (e) {
      debugPrint('fitBounds failed: $e');
    }
  }

  void _startRealtimePolling() {
    _realtimeTimer?.cancel();
    _realtimeTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _refreshRealtimeSnapshot();
    });
    _refreshRealtimeSnapshot();
  }

  Future<void> _refreshRealtimeSnapshot() async {
    if (_realtimePolling) return;
    _realtimePolling = true;
    try {
      final snapshot = await _realtimeService.fetchCombinedSnapshot();
      if (!mounted) return;
      setState(() {
        _realtimeSnapshot = snapshot;
        _lastRealtimeFetch = DateTime.now();
      });
    } catch (e) {
      debugPrint('Realtime fetch failed: $e');
    } finally {
      _realtimePolling = false;
    }
  }

  dynamic _routeById(String? routeId) {
    if (routeId == null) return null;
    for (final r in _routes) {
      if (r.id == routeId) return r;
    }
    return null;
  }

  bool _routeIsTram(dynamic r) {
    try {
      final rt = r.routeType;
      if (rt == null) return false;
      if (rt is int) return rt == 0;
      final s = rt.toString();
      return s == '0';
    } catch (_) {
      return false;
    }
  }

  Set<String> _selectedRouteIds() {
    final ids = <String>{};
    for (final key in _selectedVariantKeys) {
      final v = _variantsByKey[key];
      if (v != null) ids.add(v.routeId);
    }
    return ids;
  }

  List<Marker> _buildVehicleMarkers() {
    final selectedRouteIds = _selectedRouteIds();
    if (selectedRouteIds.isEmpty || _realtimeSnapshot.vehicles.isEmpty)
      return [];

    final markers = <Marker>[];
    for (final vehicle in _realtimeSnapshot.vehicles) {
      final routeId = vehicle.routeId;
      if (routeId == null || !selectedRouteIds.contains(routeId)) continue;
      final lat = vehicle.latitude;
      final lon = vehicle.longitude;
      if (lat == null || lon == null) continue;

      final route = _routeById(routeId);
      final color = _routeIsTram(route) ? Colors.green : Colors.blue;
      final label =
          (route?.shortName ??
                  vehicle.vehicleLabel ??
                  vehicle.vehicleId ??
                  routeId)
              .toString();

      markers.add(
        Marker(
          width: 46,
          height: 46,
          point: LatLng(lat, lon),
          builder: (ctx) => Tooltip(
            message: 'Mezzo $label',
            child: GestureDetector(
              onTap: () {
                // TODO: optional vehicle detail sheet.
              },
              child: Icon(Icons.directions_bus, color: color, size: 34),
            ),
          ),
        ),
      );
    }

    // If the user highlighted a trip, render a prominent red arrow marker for it on top.
    if (_highlightedTripId != null) {
      GtfsRealtimeVehiclePosition? hv;
      for (final v in _realtimeSnapshot.vehicles) {
        if (v.tripId == _highlightedTripId) {
          hv = v;
          break;
        }
      }

      if (hv != null && hv.latitude != null && hv.longitude != null) {
        final angle = ((hv.bearing ?? 0.0) * math.pi) / 180.0;
        markers.add(
          Marker(
            width: 52,
            height: 52,
            point: LatLng(hv.latitude!, hv.longitude!),
            builder: (ctx) => Transform.rotate(
              angle: angle,
              child: Icon(Icons.navigation, color: Colors.red, size: 44),
            ),
          ),
        );
      } else if (_highlightedTripPosition != null) {
        // Fallback: show red arrow at the stored fallback position (usually the stop)
        markers.add(
          Marker(
            width: 48,
            height: 48,
            point: _highlightedTripPosition!,
            builder: (ctx) =>
                const Icon(Icons.navigation, color: Colors.red, size: 40),
          ),
        );
      }
    }
    return markers;
  }

  Future<void> _loadStopsForSelectedVariants() async {
    _selectedStopMarkers = [];
    // Don't load stops if zoom is too small
    if (_currentZoom < _stopsZoomThreshold) {
      if (mounted) setState(() {});
      return;
    }
    if (_selectedVariantKeys.isEmpty) {
      if (mounted) setState(() {});
      return;
    }

    try {
      final tripIds = <String>{};
      for (final key in _selectedVariantKeys) {
        final v = _variantsByKey[key];
        if (v == null) continue;
        final tripsQuery = _db.select(_db.trips);
        final trips =
            await (tripsQuery..where((t) {
                  drift.Expression<bool> expr = t.routeId.equals(v.routeId);
                  if (v.serviceId != null && v.serviceId!.isNotEmpty)
                    expr = expr & t.serviceId.equals(v.serviceId!);
                  if (v.shapeId != null && v.shapeId!.isNotEmpty)
                    expr = expr & t.shapeId.equals(v.shapeId!);
                  return expr;
                }))
                .get();
        for (final t in trips) {
          tripIds.add(t.id);
        }
      }

      if (tripIds.isEmpty) {
        if (mounted) setState(() {});
        return;
      }

      final stopTimes = await (_db.select(
        _db.stopTimes,
      )..where((st) => st.tripId.isIn(tripIds.toList()))).get();
      final stopIds = stopTimes.map((st) => st.stopId).toSet().toList();
      if (stopIds.isEmpty) {
        if (mounted) setState(() {});
        return;
      }

      var stops = await (_db.select(
        _db.stops,
      )..where((s) => s.id.isIn(stopIds))).get();

      // If we can get visible bounds from the map, filter stops to the viewport
      try {
        final bounds = _mapController.bounds;
        if (bounds != null) {
          stops = stops
              .where((stop) => bounds.contains(LatLng(stop.lat, stop.lon)))
              .toList();
        }
      } catch (_) {
        // ignore if bounds not available
      }

      if (_showStopRouteBadges) {
        await _loadRouteNamesForStops(stops.map((s) => s.id).toList());
      }

      final markers = <Marker>[];
      for (final stop in stops) {
        markers.add(
          _buildStopMarker(
            stopId: stop.id,
            lat: stop.lat,
            lon: stop.lon,
            pinColor: Colors.red,
            onTap: () => _showNextDepartures(
              stop.id,
              variantKeys: Set<String>.from(_selectedVariantKeys),
            ),
          ),
        );
      }

      _selectedStopMarkers = markers;
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Failed loading stops for selected variants: $e');
    }
  }

  // Builds either a plain pin or, when _showStopRouteBadges is on and route
  // names were fetched for this stop, a compact badge listing them (capped to
  // 3 + "+N" so hub stops with many lines stay readable).
  Marker _buildStopMarker({
    required String stopId,
    required double lat,
    required double lon,
    required Color pinColor,
    required VoidCallback onTap,
  }) {
    final routeNames = _stopRouteNames[stopId];
    if (_showStopRouteBadges && routeNames != null && routeNames.isNotEmpty) {
      final shown = routeNames.take(3).join(' ');
      final extra = routeNames.length > 3 ? ' +${routeNames.length - 3}' : '';
      final label = '$shown$extra';
      // Size the badge to the label instead of truncating it — route codes
      // are short, so this stays compact while still showing everything.
      final width = (label.length * 7.0 + 16).clamp(32.0, 110.0);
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
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.visible,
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

  // Aggregates, per stop, the short names of routes serving it (respecting
  // _activeRouteFilter) via a single grouped query instead of one query per marker.
  Future<void> _loadRouteNamesForStops(List<String> stopIds) async {
    if (stopIds.isEmpty) {
      _stopRouteNames = {};
      return;
    }
    final placeholders = List.filled(stopIds.length, '?').join(',');
    final vars = <drift.Variable>[
      for (final id in stopIds) drift.Variable.withString(id),
    ];
    var agencyCondition = '';
    if (_activeRouteFilter == 'O') {
      agencyCondition = "AND routes.agency_id NOT IN ('U','E')";
    } else if (_activeRouteFilter != 'ALL') {
      agencyCondition = 'AND routes.agency_id = ?';
      vars.add(drift.Variable.withString(_activeRouteFilter));
    }
    final sql =
        'SELECT stop_times.stop_id AS stop_id, GROUP_CONCAT(DISTINCT routes.short_name) AS names '
        'FROM stop_times '
        'JOIN trips ON trips.id = stop_times.trip_id '
        'JOIN routes ON routes.id = trips.route_id '
        'WHERE stop_times.stop_id IN ($placeholders) $agencyCondition '
        'GROUP BY stop_times.stop_id';
    final rows = await _db.customSelect(sql, variables: vars).get();
    final map = <String, List<String>>{};
    for (final row in rows) {
      final stopId = row.read<String>('stop_id');
      final names = row.read<String>('names').split(',')
        ..sort(_compareRouteShortNames);
      map[stopId] = names;
    }
    _stopRouteNames = map;
  }

  // Numeric-aware compare so line "2" sorts before "13" (plain string sort
  // would put "13" first); falls back to lexical compare for non-numeric codes.
  int _compareRouteShortNames(String a, String b) {
    final numA = RegExp(r'^\d+').stringMatch(a);
    final numB = RegExp(r'^\d+').stringMatch(b);
    if (numA != null && numB != null) {
      final cmp = int.parse(numA).compareTo(int.parse(numB));
      if (cmp != 0) return cmp;
      return a.compareTo(b);
    }
    if (numA != null) return -1;
    if (numB != null) return 1;
    return a.compareTo(b);
  }

  Future<void> _toggleStopRouteBadges() async {
    _showStopRouteBadges = !_showStopRouteBadges;
    if (mounted) setState(() {});
    // Refresh whichever stop markers are currently visible so they pick up
    // (or drop) the route-name badges immediately.
    if (_showViewportStops) await _loadStopsInViewport();
    if (_selectedVariantKeys.isNotEmpty) await _loadStopsForSelectedVariants();
  }

  Future<void> _toggleViewportStops() async {
    if (_showViewportStops) {
      _showViewportStops = false;
      _viewportStopMarkers = [];
      if (mounted) setState(() {});
      return;
    }
    // show stops in viewport
    _showViewportStops = true;
    await _loadStopsInViewport();
  }

  Future<void> _loadStopsInViewport() async {
    _viewportStopMarkers = [];
    if (_currentZoom < _stopsZoomThreshold) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Effettua uno zoom più ravvicinato per mostrare le fermate nell'area",
            ),
          ),
        );
      }
      if (mounted) setState(() {});
      return;
    }
    try {
      final bounds = _mapController.bounds;
      if (bounds == null) {
        if (mounted)
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Mappa non pronta')));
        return;
      }

      // Query stops using a bounding box to avoid loading the entire table into memory.
      final sw = bounds.southWest;
      final ne = bounds.northEast;
      final minLat = sw.latitude;
      final maxLat = ne.latitude;
      final minLon = sw.longitude;
      final maxLon = ne.longitude;

      // If an active route filter is present (e.g. 'U' = urbano), only return
      // stops that are served by routes matching that filter. This keeps viewport
      // stops consistent with the route selector filter.
      late final List<dynamic> result;
      if (_activeRouteFilter == 'ALL') {
        result = await _db
            .customSelect(
              'SELECT id, name, lat, lon FROM stops WHERE lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?',
              variables: [
                drift.Variable.withReal(minLat),
                drift.Variable.withReal(maxLat),
                drift.Variable.withReal(minLon),
                drift.Variable.withReal(maxLon),
              ],
            )
            .get();
      } else {
        // Build a query that restricts stops to those referenced by trips/routes
        // whose routes.agency_id matches the active filter. For 'O' (Altre) we
        // accept agency_id NOT IN ('U','E').
        String subcondition;
        List<drift.Variable> vars = [
          drift.Variable.withReal(minLat),
          drift.Variable.withReal(maxLat),
          drift.Variable.withReal(minLon),
          drift.Variable.withReal(maxLon),
        ];
        if (_activeRouteFilter == 'O') {
          subcondition = "routes.agency_id NOT IN ('U','E')";
        } else {
          subcondition = 'routes.agency_id = ?';
          // Use withString for textual variables (withText isn't available on this Drift version).
          vars.add(drift.Variable.withString(_activeRouteFilter));
        }
        final sql =
            'SELECT id, name, lat, lon FROM stops WHERE lat BETWEEN ? AND ? AND lon BETWEEN ? AND ? AND id IN (SELECT DISTINCT stop_times.stop_id FROM stop_times JOIN trips ON trips.id = stop_times.trip_id JOIN routes ON routes.id = trips.route_id WHERE $subcondition)';
        result = await _db.customSelect(sql, variables: vars).get();
      }

      if (_showStopRouteBadges) {
        await _loadRouteNamesForStops(
          result.map((row) => row.read<String>('id') as String).toList(),
        );
      }

      final markers = <Marker>[];
      for (final row in result) {
        final id = row.read<String>('id');
        final lat = row.read<double>('lat');
        final lon = row.read<double>('lon');
        markers.add(
          _buildStopMarker(
            stopId: id,
            lat: lat,
            lon: lon,
            pinColor: Colors.blueAccent,
            onTap: () => _showStopOverview(id),
          ),
        );
      }

      _viewportStopMarkers = markers;
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Failed loading viewport stops: $e');
    }
  }

  /// Move map to the vehicle associated with given tripId if available in the realtime snapshot.
  /// Returns true if the map was moved.
  Future<bool> _moveMapToVehicleForTrip(String tripId) async {
    if (tripId.isEmpty) return false;
    GtfsRealtimeVehiclePosition? vehicle;
    for (final v in _realtimeSnapshot.vehicles) {
      if (v.tripId == tripId) {
        vehicle = v;
        break;
      }
    }
    if (vehicle != null &&
        vehicle.latitude != null &&
        vehicle.longitude != null) {
      final point = LatLng(vehicle.latitude!, vehicle.longitude!);
      // Keep the user's current zoom — only pan to the vehicle, don't force a closer zoom.
      _mapController.move(point, _currentZoom);
      if (mounted)
        setState(() {
          _currentCenter = point;
        });
      return true;
    }

    // Fallback: try to match via TripUpdate.vehicle descriptor
    GtfsRealtimeTripUpdate? tu;
    for (final u in _realtimeSnapshot.tripUpdates) {
      if (u.tripId == tripId) {
        tu = u;
        break;
      }
    }
    if (tu != null) {
      if (tu.vehicleId != null) {
        for (final v in _realtimeSnapshot.vehicles) {
          if (v.vehicleId != null && v.vehicleId == tu.vehicleId) {
            vehicle = v;
            break;
          }
        }
      }
      if (vehicle == null && tu.vehicleLabel != null) {
        for (final v in _realtimeSnapshot.vehicles) {
          if (v.vehicleLabel != null && v.vehicleLabel == tu.vehicleLabel) {
            vehicle = v;
            break;
          }
        }
      }
      if (vehicle != null &&
          vehicle.latitude != null &&
          vehicle.longitude != null) {
        final point = LatLng(vehicle.latitude!, vehicle.longitude!);
        _mapController.move(point, _currentZoom);
        if (mounted)
          setState(() {
            _currentCenter = point;
          });
        return true;
      }
    }
    return false;
  }

  /// Select all variants belonging to [routeId], load their shapes and stops.
  Future<void> _selectVariantsForRoute(String routeId) async {
    final keys = _variantsByKey.entries
        .where((e) => e.value.routeId == routeId)
        .map((e) => e.key)
        .toList();
    if (keys.isEmpty) return;
    // Focus selection: clear previous variants and show only this route's variants
    _selectedVariantKeys.clear();
    _variantPointsMap.clear();
    _variantColors.clear();
    for (final k in keys) {
      _selectedVariantKeys.add(k);
      final v = _variantsByKey[k];
      if (v != null) await _loadVariantShape(v);
    }
    await _loadStopsForSelectedVariants();
    _refreshRealtimeSnapshot();
    if (mounted) setState(() {});
  }

  Future<void> _showStopOverview(String stopId) async {
    // Similar to _showNextDepartures but grouped per line (route shortName)
    final now = DateTime.now();
    final stop = await (_db.select(
      _db.stops,
    )..where((s) => s.id.equals(stopId))).getSingleOrNull();
    if (stop == null) return;

    final allStopTimes = await (_db.select(
      _db.stopTimes,
    )..where((st) => st.stopId.equals(stopId))).get();
    if (allStopTimes.isEmpty) {
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Nessuna corsa per ${stop.name}'),
        ),
      );
      return;
    }

    final tripRows = await _db.select(_db.trips).get();
    final tripsById = {for (final t in tripRows) t.id: t};
    final routeRows = await _db.select(_db.routes).get();
    final routesById = {for (final r in routeRows) r.id: r};

    final vehicleByTripId = <String, GtfsRealtimeVehiclePosition>{
      for (final v in _realtimeSnapshot.vehicles)
        if (v.tripId != null) v.tripId!: v,
    };
    final tripUpdateByTripId = <String, GtfsRealtimeTripUpdate>{
      for (final u in _realtimeSnapshot.tripUpdates)
        if (u.tripId != null) u.tripId!: u,
    };

    final rows = <_DepartureRow>[];
    for (final st in allStopTimes) {
      final trip = tripsById[st.tripId];
      final route = trip == null ? null : routesById[trip.routeId];
      final scheduledSecs = _parseGtfsTime(st.departureTime);
      final scheduledTime = _dateTimeFromGtfsSeconds(now, scheduledSecs);
      final estimated = await _estimateRealtimeArrival(
        stop: stop,
        stopTime: st,
        trip: trip,
        vehicle: trip == null ? null : vehicleByTripId[trip.id],
        tripUpdate: trip == null ? null : tripUpdateByTripId[trip.id],
      );
      rows.add(
        _DepartureRow(
          stopTime: st,
          trip: trip,
          route: route,
          scheduledTime: scheduledTime,
          estimatedTime: estimated,
        ),
      );
    }

    rows.sort((a, b) => _sortDepartureTime(a).compareTo(_sortDepartureTime(b)));

    // Group by route shortName, then order the groups by line number instead of
    // by first-departure time (insertion order) so they read naturally (4, 13, 27…).
    final Map<String, List<_DepartureRow>> unorderedGroups = {};
    for (final r in rows) {
      final key = (r.route?.shortName ?? r.trip?.routeId ?? 'linea');
      unorderedGroups.putIfAbsent(key, () => []).add(r);
    }
    final groupKeys = unorderedGroups.keys.toList()
      ..sort(_compareRouteShortName);
    final groups = {for (final key in groupKeys) key: unorderedGroups[key]!};

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      // Allow the modal to expand when content is larger than the default
      // constraints so the internal SingleChildScrollView can scroll safely.
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stop.name ?? stopId,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                for (final entry in groups.entries)
                  ExpansionTile(
                    title: Text(
                      entry.key,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    children: entry.value.take(6).map<Widget>((row) {
                      final isPast = _sortDepartureTime(
                        row,
                      ).isBefore(now.subtract(_pastTolerance));
                      return ListTile(
                        dense: true,
                        title: Text(
                          row.estimatedTime != null
                              ? _formatClock(row.estimatedTime!)
                              : _formatClock(row.scheduledTime),
                          style: isPast
                              ? const TextStyle(color: Colors.grey)
                              : null,
                        ),
                        subtitle: isPast
                            ? const Text('Corsa passata')
                            : Text(row.route?.longName ?? ''),
                        onTap: () async {
                          final tripId = row.stopTime.tripId;
                          final routeId =
                              row.trip?.routeId ??
                              row.route?.id ??
                              row.trip?.routeId;
                          // Highlight and select route variants
                          _highlightedTripId = tripId;
                          // try to capture shapeId for the trip so we can split the polyline
                          try {
                            _highlightedShapeId = row.trip?.shapeId as String?;
                          } catch (_) {
                            _highlightedShapeId = null;
                          }
                          _highlightedTripPosition = LatLng(stop.lat, stop.lon);
                          if (routeId != null)
                            await _selectVariantsForRoute(routeId);
                          setState(() {});

                          final moved = await _moveMapToVehicleForTrip(tripId);
                          if (moved) {
                            // center is already updated by _moveMapToVehicleForTrip
                            _highlightedTripPosition = _currentCenter;
                            Navigator.of(context).pop();
                          } else {
                            if (mounted)
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Posizione del mezzo non disponibile per questa corsa',
                                  ),
                                ),
                              );
                          }
                        },
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _parseColor(String? colorStr, int fallbackIndex) {
    final defaultColor =
        Colors.primaries[fallbackIndex % Colors.primaries.length];
    if (colorStr == null || colorStr.trim().isEmpty) return defaultColor;
    var s = colorStr.trim();
    if (s.startsWith('#')) s = s.substring(1);
    if (s.startsWith('0x')) s = s.replaceFirst('0x', '');
    if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
    if (s.length == 6) s = 'FF$s';
    if (s.length != 8) return defaultColor;
    try {
      return Color(int.parse('0x$s'));
    } catch (_) {
      return defaultColor;
    }
  }

  String _friendlyServiceLabel(String? serviceId) {
    final s = (serviceId ?? '').trim();
    if (s.isEmpty) return 'default';
    final low = s.toLowerCase();
    if (low.contains('fest') ||
        low.contains('sun') ||
        low.contains('dom') ||
        low.contains('holiday'))
      return 'festivo';
    if (low.contains('sat') || low.contains('sab')) return 'sabato';
    if (low.contains('week') ||
        low.contains('fer') ||
        low.contains('wd') ||
        low.contains('work') ||
        low.contains('lavor'))
      return 'feriale';
    return serviceId!;
  }

  Future<void> _openRouteSelector() async {
    if (!mounted) return;
    _routeSearchQuery = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx2, setModalState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.6,
              minChildSize: 0.35,
              maxChildSize: 0.85,
              builder: (context, scrollController) {
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Seleziona linee / variante',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                tooltip: 'Chiudi',
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // Filter dropdown to show only urbano/extraurbano/altre/tutte in the selector
                              DropdownButton<String>(
                                value: _activeRouteFilter,
                                items: const [
                                  DropdownMenuItem(
                                    value: 'ALL',
                                    child: Text('Tutte'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'U',
                                    child: Text('Urbane'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'E',
                                    child: Text('Extraurbane'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'O',
                                    child: Text('Altre'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v == null) return;
                                  _activeRouteFilter = v;
                                  setModalState(() {});
                                },
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Solo attive'),
                                  Switch(
                                    value: !_showAllVariants,
                                    onChanged: (v) {
                                      _showAllVariants = !v;
                                      setModalState(() {});
                                    },
                                  ),
                                ],
                              ),
                              TextButton(
                                onPressed: () async {
                                  // select all variants matching the active filter (respecting 'Solo attive')
                                  final keysToSelect = <String>{};
                                  for (final entry in _variantsByKey.entries) {
                                    final v = entry.value;
                                    final route = _routeById(v.routeId);
                                    final agencyId = (route?.agencyId ?? '')
                                        .toString();
                                    final matchFilter =
                                        (_activeRouteFilter == 'ALL') ||
                                        (_activeRouteFilter == 'O'
                                            ? (agencyId != 'U' &&
                                                  agencyId != 'E')
                                            : (agencyId == _activeRouteFilter));
                                    if (!matchFilter) continue;
                                    if (!_showAllVariants && !v.activeToday)
                                      continue;
                                    keysToSelect.add(entry.key);
                                  }
                                  _selectedVariantKeys.addAll(keysToSelect);
                                  // load shapes and stops for newly selected variants
                                  for (final k in keysToSelect) {
                                    final v = _variantsByKey[k];
                                    if (v != null) await _loadVariantShape(v);
                                  }
                                  await _loadStopsForSelectedVariants();
                                  _refreshRealtimeSnapshot();
                                  setModalState(() {});
                                },
                                child: const Text('Tutte'),
                              ),
                              TextButton(
                                onPressed: () {
                                  _selectedVariantKeys.clear();
                                  _variantPointsMap.clear();
                                  _variantColors.clear();
                                  _selectedStopMarkers.clear();
                                  _realtimeSnapshot =
                                      GtfsRealtimeSnapshot.empty;
                                  setModalState(() {});
                                  setState(() {});
                                },
                                child: const Text('Nessuna'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              labelText: 'Cerca linea',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) {
                              _routeSearchQuery = v.trim().toLowerCase();
                              setModalState(() {});
                            },
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final visibleGroups = _routeSearchQuery.isEmpty
                              ? _routeGroups
                              : _routeGroups.where((g) {
                                  final short = g.shortName.toLowerCase();
                                  final long = (g.longName ?? '').toLowerCase();
                                  return short.contains(_routeSearchQuery) ||
                                      long.contains(_routeSearchQuery);
                                }).toList();
                          return ListView.builder(
                            controller: scrollController,
                            itemCount: visibleGroups.length,
                            itemBuilder: (context, index) {
                              final group = visibleGroups[index];
                              final groupRoutes = group.routes;
                              final groupKey = group.shortName;

                              // Aggregate variants across all routeIds that share the same shortName
                              final Map<String, Map<String, dynamic>>
                              aggregated = {};
                              for (final r in groupRoutes) {
                                // Apply active route filter: skip routes whose agency_id doesn't match
                                final agencyId = (r.agencyId ?? '').toString();
                                if (_activeRouteFilter != 'ALL') {
                                  if (_activeRouteFilter == 'O') {
                                    // 'Altre' = not U and not E
                                    if (agencyId == 'U' || agencyId == 'E')
                                      continue;
                                  } else {
                                    if (agencyId != _activeRouteFilter)
                                      continue;
                                  }
                                }
                                final routeId = r.id as String;
                                final variants = (_routeVariants[routeId] ?? [])
                                    .where(
                                      (v) => _showAllVariants || v.activeToday,
                                    );
                                for (final v in variants) {
                                  final agKey =
                                      '${v.serviceId ?? ''}|${v.shapeId ?? ''}|${v.label}';
                                  final entry = aggregated.putIfAbsent(
                                    agKey,
                                    () => {
                                      'label': v.label,
                                      'routeIds': <String>{},
                                      'variantKeys': <String>{},
                                      'activeToday': false,
                                      'shapeId': v.shapeId,
                                      'serviceId': v.serviceId,
                                    },
                                  );
                                  (entry['routeIds'] as Set<String>).add(
                                    routeId,
                                  );
                                  (entry['variantKeys'] as Set<String>).add(
                                    v.key,
                                  );
                                  entry['activeToday'] =
                                      (entry['activeToday'] as bool) ||
                                      v.activeToday;
                                }
                              }

                              final agList = aggregated.entries
                                  .map((e) => e.value)
                                  .toList();
                              if (agList.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return ExpansionTile(
                                title: Text(
                                  group.longName != null
                                      ? '${group.shortName} - ${group.longName}'
                                      : group.shortName,
                                ),
                                subtitle: _showAllVariants
                                    ? null
                                    : const Text('Solo varianti attive oggi'),
                                children: agList.map((entry) {
                                  final label = entry['label'] as String;
                                  final variantKeys =
                                      (entry['variantKeys'] as Set<String>)
                                          .toList();
                                  final routeIds =
                                      (entry['routeIds'] as Set<String>)
                                          .toList();
                                  final isSelected = variantKeys.any(
                                    (k) => _selectedVariantKeys.contains(k),
                                  );

                                  // choose a color based on the first route in the aggregated set
                                  Color color;
                                  dynamic route;
                                  if (routeIds.isNotEmpty) {
                                    route = _routes.firstWhere(
                                      (r) => r.id == routeIds.first,
                                    );
                                  }
                                  color = _parseColor(
                                    route?.color as String?,
                                    index,
                                  );
                                  final bool isTram = route != null
                                      ? _routeIsTram(route)
                                      : false;

                                  return CheckboxListTile(
                                    value: isSelected,
                                    onChanged: (val) async {
                                      if (val == true) {
                                        // add all underlying variant keys
                                        for (final k in variantKeys) {
                                          _selectedVariantKeys.add(k);
                                          final v = _variantsByKey[k];
                                          if (v != null)
                                            await _loadVariantShape(v);
                                        }
                                      } else {
                                        for (final k in variantKeys) {
                                          _selectedVariantKeys.remove(k);
                                          _variantPointsMap.remove(k);
                                          _variantColors.remove(k);
                                        }
                                        setState(() {});
                                      }
                                      await _loadStopsForSelectedVariants();
                                      _refreshRealtimeSnapshot();
                                      setModalState(() {});
                                    },
                                    title: Text(label),
                                    subtitle: Text(
                                      entry['activeToday'] as bool
                                          ? 'attiva oggi'
                                          : 'non attiva oggi',
                                    ),
                                    secondary: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: color,
                                          child: Text(
                                            groupKey,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        if (isTram)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 4.0,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6.0,
                                                    vertical: 2.0,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.grey.shade200,
                                                borderRadius:
                                                    BorderRadius.circular(8.0),
                                              ),
                                              child: const Text(
                                                'tram',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: Colors.black87,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _debugDbStats() async {
    final stops = await _db.select(_db.stops).get();
    final routes = await _db.select(_db.routes).get();
    final trips = await _db.select(_db.trips).get();
    final stps = await _db.select(_db.stopTimes).get();
    final shapes = await _db.select(_db.shapePoints).get();

    final info = <String>[];
    info.add('stops: ${stops.length}');
    info.add('routes: ${routes.length}');
    info.add('trips: ${trips.length}');
    info.add('stop_times: ${stps.length}');
    info.add('shape_points: ${shapes.length}');

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('DB stats', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              for (final s in info)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(s),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _loadRouteData();
                    },
                    child: const Text('Force reload route'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      // Import only routes/trips/shapes from bundled assets (skip stops)
                      final snack = ScaffoldMessenger.of(context);
                      snack.showSnackBar(
                        const SnackBar(
                          content: Text('Importing GTFS routes...'),
                        ),
                      );
                      final importer = GtfsImporter(_db);
                      await importer.importRoutes();
                      await importer.importTrips();
                      await importer.importShapes();
                      snack.showSnackBar(
                        const SnackBar(content: Text('GTFS import completed')),
                      );
                      _loadRouteData();
                    },
                    child: const Text('Import GTFS (assets)'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showNextDepartures(
    String stopId, {
    Set<String>? variantKeys,
    Set<String>? routeIds,
  }) async {
    final now = DateTime.now();

    final selectedTripIds = <String>{};
    if (variantKeys != null && variantKeys.isNotEmpty) {
      for (final key in variantKeys) {
        final v = _variantsByKey[key];
        if (v == null) continue;
        final trips =
            await (_db.select(_db.trips)..where((t) {
                  drift.Expression<bool> expr = t.routeId.equals(v.routeId);
                  if (v.serviceId != null && v.serviceId!.isNotEmpty)
                    expr = expr & t.serviceId.equals(v.serviceId!);
                  if (v.shapeId != null && v.shapeId!.isNotEmpty)
                    expr = expr & t.shapeId.equals(v.shapeId!);
                  return expr;
                }))
                .get();
        selectedTripIds.addAll(trips.map((t) => t.id));
      }
    } else if (routeIds != null && routeIds.isNotEmpty) {
      final tripsForRoutes = await (_db.select(
        _db.trips,
      )..where((t) => t.routeId.isIn(routeIds.toList()))).get();
      selectedTripIds.addAll(tripsForRoutes.map((t) => t.id));
    } else {
      final allTrips = await _db.select(_db.trips).get();
      selectedTripIds.addAll(allTrips.map((t) => t.id));
    }

    final stop = await (_db.select(
      _db.stops,
    )..where((s) => s.id.equals(stopId))).getSingleOrNull();
    final tripRows = await _db.select(_db.trips).get();
    final tripsById = {for (final t in tripRows) t.id: t};
    final routeRows = await _db.select(_db.routes).get();
    final routesById = {for (final r in routeRows) r.id: r};

    final allStopTimes = await (_db.select(
      _db.stopTimes,
    )..where((st) => st.stopId.equals(stopId))).get();
    final candidateStopTimes = allStopTimes
        .where((st) => selectedTripIds.contains(st.tripId))
        .toList();

    candidateStopTimes.sort(
      (a, b) => _parseGtfsTime(
        a.departureTime,
      ).compareTo(_parseGtfsTime(b.departureTime)),
    );

    final vehicleByTripId = <String, GtfsRealtimeVehiclePosition>{
      for (final v in _realtimeSnapshot.vehicles)
        if (v.tripId != null) v.tripId!: v,
    };
    final tripUpdateByTripId = <String, GtfsRealtimeTripUpdate>{
      for (final u in _realtimeSnapshot.tripUpdates)
        if (u.tripId != null) u.tripId!: u,
    };

    final rows = <_DepartureRow>[];
    for (final st in candidateStopTimes) {
      final trip = tripsById[st.tripId];
      final route = trip == null ? null : routesById[trip.routeId];
      final scheduledSecs = _parseGtfsTime(st.departureTime);
      final scheduledTime = _dateTimeFromGtfsSeconds(now, scheduledSecs);
      final estimated = await _estimateRealtimeArrival(
        stop: stop,
        stopTime: st,
        trip: trip,
        vehicle: trip == null ? null : vehicleByTripId[trip.id],
        tripUpdate: trip == null ? null : tripUpdateByTripId[trip.id],
      );
      rows.add(
        _DepartureRow(
          stopTime: st,
          trip: trip,
          route: route,
          scheduledTime: scheduledTime,
          estimatedTime: estimated,
        ),
      );
    }

    rows.sort((a, b) => _sortDepartureTime(a).compareTo(_sortDepartureTime(b)));
    final selectedRows = <_DepartureRow>[];
    final futureRows = rows
        .where(
          (row) =>
              !_sortDepartureTime(row).isBefore(now.subtract(_pastTolerance)),
        )
        .toList();
    selectedRows.addAll(futureRows.take(3));
    if (selectedRows.length < 3) {
      for (final row in rows) {
        if (selectedRows.contains(row)) continue;
        selectedRows.add(row);
        if (selectedRows.length >= 3) break;
      }
    }

    final widgets = <Widget>[];
    for (final row in selectedRows) {
      final routeLabel = row.route?.shortName ?? row.trip?.routeId ?? 'linea';
      final scheduledLabel = _formatClock(row.scheduledTime);
      final estimatedLabel = row.estimatedTime != null
          ? _formatClock(row.estimatedTime!)
          : null;
      final labelText =
          (estimatedLabel != null && estimatedLabel != scheduledLabel)
          ? '$routeLabel • $scheduledLabel → $estimatedLabel${_delaySuffix(row)}'
          : (estimatedLabel != null
                ? '$routeLabel • $estimatedLabel${_delaySuffix(row)}'
                : '$routeLabel • $scheduledLabel (programmato)');

      final isPast = _sortDepartureTime(
        row,
      ).isBefore(now.subtract(_pastTolerance));

      widgets.add(
        ListTile(
          title: Text(
            labelText,
            style: isPast ? const TextStyle(color: Colors.grey) : null,
          ),
          subtitle: isPast
              ? const Text('Corsa passata')
              : Text(row.route?.longName ?? ''),
          onTap: () async {
            // Highlight the tapped trip and select its route variants so the polyline/stops are shown.
            final tripId = row.stopTime.tripId;
            final routeId =
                row.trip?.routeId ?? row.route?.id ?? row.trip?.routeId;
            // Fallback highlight position: the stop being inspected (available in this scope)
            if (stop != null) {
              _highlightedTripPosition = LatLng(stop.lat, stop.lon);
            } else {
              _highlightedTripPosition = null;
            }
            _highlightedTripId = tripId;
            try {
              _highlightedShapeId = row.trip?.shapeId as String?;
            } catch (_) {
              _highlightedShapeId = null;
            }
            if (routeId != null) await _selectVariantsForRoute(routeId);
            setState(() {});

            final moved = await _moveMapToVehicleForTrip(tripId);
            if (moved) {
              // center is already updated by _moveMapToVehicleForTrip
              _highlightedTripPosition = _currentCenter;
              if (mounted) Navigator.of(context).pop();
            } else if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Posizione del mezzo non disponibile per questa corsa',
                  ),
                ),
              );
            }
          },
        ),
      );
    }

    if (widgets.isEmpty) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('Nessuna corsa trovata'),
        ),
      );
    }
    if (_realtimeSnapshot.tripUpdates.isEmpty) {
      widgets.insert(
        0,
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Feed realtime attivo: veicoli visibili, ETA non disponibili su questo endpoint',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Prossime corse',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (_lastRealtimeFetch != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4.0, bottom: 8.0),
                  child: Text(
                    'Realtime aggiornato alle ${_formatClock(_lastRealtimeFetch!)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 8),
              ...widgets,
            ],
          ),
        ),
      ),
    );
  }

  Future<DateTime?> _estimateRealtimeArrival({
    required dynamic stop,
    required StopTime stopTime,
    required dynamic trip,
    required GtfsRealtimeVehiclePosition? vehicle,
    required GtfsRealtimeTripUpdate? tripUpdate,
  }) async {
    if (trip == null) return null;

    if (tripUpdate != null) {
      GtfsRealtimeStopTimeUpdate? matching;
      for (final update in tripUpdate.stopTimeUpdates) {
        if (update.stopSequence != null &&
            update.stopSequence == stopTime.stopSequence) {
          matching = update;
          break;
        }
        if (update.stopId != null && update.stopId == stopTime.stopId) {
          matching = update;
          break;
        }
      }
      if (matching != null) {
        if (matching.arrivalTime != null) return matching.arrivalTime;
        if (matching.departureTime != null) return matching.departureTime;
        final delay =
            matching.arrivalDelaySeconds ?? matching.departureDelaySeconds;
        if (delay != null) {
          return _dateTimeFromGtfsSeconds(
            DateTime.now(),
            _parseGtfsTime(stopTime.departureTime),
          ).add(Duration(seconds: delay));
        }
      }
    }

    if (vehicle == null ||
        vehicle.latitude == null ||
        vehicle.longitude == null)
      return null;
    final shapeId = trip.shapeId as String?;
    if (shapeId == null || shapeId.isEmpty) return null;
    final shapePoints = await _shapePointsForShapeId(shapeId);
    if (shapePoints == null || shapePoints.length < 2) return null;

    final stopLat = (stop.lat as num?)?.toDouble();
    final stopLon = (stop.lon as num?)?.toDouble();
    if (stopLat == null || stopLon == null) return null;

    final vehiclePoint = LatLng(vehicle.latitude!, vehicle.longitude!);
    final stopPoint = LatLng(stopLat, stopLon);
    final remaining = RealtimeGeometry.remainingDistanceMeters(
      shapePoints,
      vehiclePoint,
      stopPoint,
    );
    if (remaining == null || remaining <= 0 || remaining.isNaN) return null;
    final speed = (vehicle.speedMps != null && vehicle.speedMps! > 0.5)
        ? vehicle.speedMps!
        : 7.0;
    final seconds = (remaining / speed).round();
    if (seconds <= 0 || seconds > 3 * 3600) return null;
    return DateTime.now().add(Duration(seconds: seconds));
  }

  Future<List<LatLng>?> _shapePointsForShapeId(String shapeId) async {
    final cached = _shapePointsCache[shapeId];
    if (cached != null && cached.isNotEmpty) return cached;
    final rows =
        await (_db.select(_db.shapePoints)
              ..where((s) => s.shapeId.equals(shapeId))
              ..orderBy([(s) => drift.OrderingTerm(expression: s.sequence)]))
            .get();
    if (rows.isEmpty) return null;
    final points = rows.map((s) => LatLng(s.lat, s.lon)).toList();
    _shapePointsCache[shapeId] = points;
    return points;
  }

  // Geometry helpers: project a point onto a polyline and extract sublists between
  // two projected positions. These are simple, fast approximations suitable for
  // route geometries within a city.

  _ProjectPointResult _projectPointOntoShape(List<LatLng> pts, LatLng p) {
    if (pts.length < 2)
      return _ProjectPointResult(null, -1, 0.0, double.infinity);
    final distance = Distance();
    double bestDist = double.infinity;
    LatLng? bestPoint;
    int bestSeg = -1;
    double bestT = 0.0;

    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final ax = a.longitude;
      final ay = a.latitude;
      final bx = b.longitude;
      final by = b.latitude;
      final px = p.longitude;
      final py = p.latitude;

      final vx = bx - ax;
      final vy = by - ay;
      final wx = px - ax;
      final wy = py - ay;

      final segLen2 = vx * vx + vy * vy;
      double t = 0.0;
      if (segLen2 > 0) {
        t = ((wx * vx + wy * vy) / segLen2).clamp(0.0, 1.0);
      }
      final projLon = ax + t * vx;
      final projLat = ay + t * vy;
      final proj = LatLng(projLat, projLon);
      final d = distance.as(LengthUnit.Meter, p, proj);
      if (d < bestDist) {
        bestDist = d;
        bestPoint = proj;
        bestSeg = i;
        bestT = t;
      }
    }
    return _ProjectPointResult(bestPoint, bestSeg, bestT, bestDist);
  }

  List<LatLng> _sublistBetween(
    List<LatLng> pts,
    int startSeg,
    double startT,
    int endSeg,
    double endT,
  ) {
    if (pts.length < 2) return <LatLng>[];
    final startOrder = startSeg + startT;
    final endOrder = endSeg + endT;
    if (startOrder > endOrder) {
      return _sublistBetween(
        pts,
        endSeg,
        endT,
        startSeg,
        startT,
      ).reversed.toList();
    }

    final result = <LatLng>[];
    // start interpolated point
    final sa = pts[startSeg];
    final sb = pts[startSeg + 1];
    final startLon = sa.longitude + (sb.longitude - sa.longitude) * startT;
    final startLat = sa.latitude + (sb.latitude - sa.latitude) * startT;
    result.add(LatLng(startLat, startLon));

    // intermediate vertices
    for (var i = startSeg + 1; i <= endSeg; i++) {
      result.add(pts[i]);
    }

    // end interpolated point
    final ea = pts[endSeg];
    final eb = pts[endSeg + 1];
    final endLon = ea.longitude + (eb.longitude - ea.longitude) * endT;
    final endLat = ea.latitude + (eb.latitude - ea.latitude) * endT;
    final endPoint = LatLng(endLat, endLon);
    final last = result.isNotEmpty ? result.last : null;
    if (last == null ||
        last.latitude != endPoint.latitude ||
        last.longitude != endPoint.longitude) {
      result.add(endPoint);
    }
    return result;
  }

  DateTime _dateTimeFromGtfsSeconds(DateTime baseDate, int seconds) {
    // Build a DateTime for the GTFS seconds relative to the provided base date.
    // If the resulting time is already in the past (earlier today), assume the
    // service refers to the next day's occurrence and advance by one day. This
    // handles feeds that express early-morning services using absolute times
    // (e.g. "03:00:00") instead of extended hours ("27:00:00").
    final base = DateTime(baseDate.year, baseDate.month, baseDate.day);
    DateTime dt = base.add(Duration(seconds: seconds));
    final now = DateTime.now();
    // Consider times within a small past tolerance as already departed; map any
    // strictly past scheduled time to the next day so we show upcoming runs.
    // Use a slightly larger tolerance so that very recent departures (e.g. a
    // few minutes ago) are still considered "current" by the UI.
    if (dt.isBefore(now.subtract(_pastTolerance))) {
      dt = dt.add(const Duration(days: 1));
    }
    return dt;
  }

  DateTime _sortDepartureTime(_DepartureRow row) =>
      row.estimatedTime ?? row.scheduledTime;

  String _delaySuffix(_DepartureRow row) {
    if (row.estimatedTime == null) return '';
    final delta = row.estimatedTime!.difference(row.scheduledTime).inMinutes;
    if (delta.abs() < 1) return '';
    return delta > 0
        ? ' (ritardo +$delta min)'
        : ' (anticipo ${delta.abs()} min)';
  }

  String _formatClock(DateTime dt) {
    final local = dt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  int _parseGtfsTime(String timeStr) {
    try {
      final parts = timeStr.split(':');
      if (parts.length < 3) return 0;
      final h = int.parse(parts[0]);
      final m = int.parse(parts[1]);
      final s = int.parse(parts[2]);
      return h * 3600 + m * 60 + s;
    } catch (_) {
      return 0;
    }
  }
}

class _DepartureRow {
  final StopTime stopTime;
  final dynamic trip;
  final dynamic route;
  final DateTime scheduledTime;
  final DateTime? estimatedTime;

  const _DepartureRow({
    required this.stopTime,
    required this.trip,
    required this.route,
    required this.scheduledTime,
    required this.estimatedTime,
  });
}
