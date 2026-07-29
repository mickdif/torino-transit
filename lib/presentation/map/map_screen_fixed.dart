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

  final AppDatabase _db = AppDatabase();

  // Available routes from DB (kept as dynamic to avoid name clashes with Flutter's Route type)
  List _routes = [];
  List<RouteGroup> _routeGroups = [];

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
  // Zoom threshold above which stop markers are shown
  final double _stopsZoomThreshold = 15.0;

  GtfsServiceCalendar? _serviceCalendar;
  bool _showAllVariants = false;

  final GtfsRealtimeService _realtimeService = GtfsRealtimeService();
  Timer? _realtimeTimer;
  Timer? _viewportDebounceTimer;
  bool _realtimePolling = false;
  GtfsRealtimeSnapshot _realtimeSnapshot = GtfsRealtimeSnapshot.empty;
  DateTime? _lastRealtimeFetch;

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
                    _viewportDebounceTimer = Timer(const Duration(milliseconds: 250), () {
                      if (mounted) {
                        _loadStopsForSelectedVariants();
                      }
                    });
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
                userAgentPackageName: 'it.example.torino_transit',
                maxNativeZoom: 19,
                maxZoom: 19,
                backgroundColor: Colors.grey.shade200,
              ),

               if (_variantPointsMap.isNotEmpty)
                 PolylineLayer(
                   polylines: _variantPointsMap.entries
                       .where((e) => _selectedVariantKeys.contains(e.key))
                       .map((e) {
                     final color = _variantColors[e.key] ?? Colors.blueAccent;
                     return Polyline(points: e.value, strokeWidth: 4.0, color: color);
                   }).toList(),
                 ),

                Builder(
                  builder: (_) {
                    final vehicleMarkers = _buildVehicleMarkers();
                    if (vehicleMarkers.isEmpty) return const SizedBox.shrink();
                    return MarkerLayer(markers: vehicleMarkers);
                  },
                ),

               // Show stop markers for selected variants only when zoomed in enough
               if (_selectedStopMarkers.isNotEmpty && _currentZoom >= _stopsZoomThreshold)
                 MarkerLayer(markers: _selectedStopMarkers),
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
      final tripsForRoute = await (_db.select(_db.trips)..where((t) => t.routeId.equals(routeId))).get();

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
        final serviceLabel = serviceId.isEmpty ? 'default' : (_serviceCalendar?.labelFor(serviceId) ?? _friendlyServiceLabel(serviceId));
        final isServiceActive = serviceId.isEmpty ? true : (_serviceCalendar?.isActive(serviceId, today) ?? true);

        for (final shapeEntry in shapeMap.entries) {
          final shapeId = shapeEntry.key;
          final tripsList = shapeEntry.value;
          final key = '$routeId|$serviceId|$shapeId';

          final baseLabel = serviceId.isEmpty ? rt.shortName : '${rt.shortName} - $serviceLabel';
          String directionNote = '';
          int shapeCount = 1;

          // Try to infer a human-friendly direction label from the trip's first/last stops
          if (tripsList.isNotEmpty) {
            try {
              final sampleTrip = tripsList.first;
              final tripId = sampleTrip.id as String;
              final stopTimes = await (_db.select(_db.stopTimes)
                    ..where((st) => st.tripId.equals(tripId))
                    ..orderBy([(st) => drift.OrderingTerm(expression: st.stopSequence)])
                  ).get();
              if (stopTimes.isNotEmpty) {
                final startStopId = stopTimes.first.stopId;
                final endStopId = stopTimes.last.stopId;
                final stopsRows = await (_db.select(_db.stops)..where((s) => s.id.isIn([startStopId, endStopId]))).get();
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

          final label = directionNote.isNotEmpty ? '$baseLabel • $directionNote' : baseLabel;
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

    _selectedVariantKeys.removeWhere((k) => !_variantsByKey.containsKey(k));
    final activeKeys = _variantsByKey.values.where((v) => v.activeToday).map((v) => v.key).toSet();
    if (!_showAllVariants) {
      _selectedVariantKeys.removeWhere((k) => !activeKeys.contains(k));
      if (_selectedVariantKeys.isEmpty) {
        _selectedVariantKeys.addAll(activeKeys);
      }
    } else if (_selectedVariantKeys.isEmpty) {
      _selectedVariantKeys.addAll(activeKeys);
      if (_selectedVariantKeys.isEmpty && _variantsByKey.isNotEmpty) {
        _selectedVariantKeys.add(_variantsByKey.keys.first);
      }
    }
  }

  List<RouteGroup> _buildRouteGroups(List routes) {
    final byShortName = <String, List<dynamic>>{};
    for (final r in routes) {
      final shortName = (r.shortName ?? '').toString().trim().isEmpty ? (r.id ?? '').toString() : r.shortName.toString().trim();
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
      return RouteGroup(shortName: entry.key, longName: longName, routes: routesInGroup);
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
      final shapeRows = await (_db.select(_db.shapePoints)
        ..where((s) => s.shapeId.equals(v.shapeId!))
        ..orderBy([(s) => drift.OrderingTerm(expression: s.sequence)])).get();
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
      _mapController.fitBounds(bounds, options: FitBoundsOptions(padding: EdgeInsets.all(40)));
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
      final snapshot = await _realtimeService.fetchSnapshot();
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
    if (selectedRouteIds.isEmpty || _realtimeSnapshot.vehicles.isEmpty) return [];

    final markers = <Marker>[];
    for (final vehicle in _realtimeSnapshot.vehicles) {
      final routeId = vehicle.routeId;
      if (routeId == null || !selectedRouteIds.contains(routeId)) continue;
      final lat = vehicle.latitude;
      final lon = vehicle.longitude;
      if (lat == null || lon == null) continue;

      final route = _routeById(routeId);
      final color = _parseColor(route?.color as String?, markers.length);
      final label = (route?.shortName ?? vehicle.vehicleLabel ?? vehicle.vehicleId ?? routeId).toString();
      final angle = ((vehicle.bearing ?? 0.0) * math.pi) / 180.0;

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
              child: Transform.rotate(
                angle: angle,
                child: Icon(Icons.navigation, color: color, size: 34),
              ),
            ),
          ),
        ),
      );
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
        final trips = await (tripsQuery
          ..where((t) {
            drift.Expression<bool> expr = t.routeId.equals(v.routeId);
            if (v.serviceId != null && v.serviceId!.isNotEmpty) expr = expr & t.serviceId.equals(v.serviceId!);
            if (v.shapeId != null && v.shapeId!.isNotEmpty) expr = expr & t.shapeId.equals(v.shapeId!);
            return expr;
          })).get();
        for (final t in trips) {
          tripIds.add(t.id);
        }
      }

      if (tripIds.isEmpty) {
        if (mounted) setState(() {});
        return;
      }

      final stopTimes = await (_db.select(_db.stopTimes)..where((st) => st.tripId.isIn(tripIds.toList()))).get();
      final stopIds = stopTimes.map((st) => st.stopId).toSet().toList();
      if (stopIds.isEmpty) {
        if (mounted) setState(() {});
        return;
      }

      var stops = await (_db.select(_db.stops)..where((s) => s.id.isIn(stopIds))).get();

      // If we can get visible bounds from the map, filter stops to the viewport
      try {
        final bounds = _mapController.bounds;
        if (bounds != null) {
          stops = stops.where((stop) => bounds.contains(LatLng(stop.lat, stop.lon))).toList();
        }
      } catch (_) {
        // ignore if bounds not available
      }

      final markers = <Marker>[];
      for (final stop in stops) {
        markers.add(Marker(
          width: 40,
          height: 40,
          point: LatLng(stop.lat, stop.lon),
          builder: (ctx) => GestureDetector(
            onTap: () => _showNextDepartures(stop.id, variantKeys: Set<String>.from(_selectedVariantKeys)),
            child: const Icon(Icons.location_on, color: Colors.red, size: 32),
          ),
        ));
      }

      _selectedStopMarkers = markers;
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Failed loading stops for selected variants: $e');
    }
  }

  Color _parseColor(String? colorStr, int fallbackIndex) {
    final defaultColor = Colors.primaries[fallbackIndex % Colors.primaries.length];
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
    if (low.contains('fest') || low.contains('sun') || low.contains('dom') || low.contains('holiday')) return 'festivo';
    if (low.contains('sat') || low.contains('sab')) return 'sabato';
    if (low.contains('week') || low.contains('fer') || low.contains('wd') || low.contains('work') || low.contains('lavor')) return 'feriale';
    return serviceId!;
  }

  Future<void> _openRouteSelector() async {
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx2, setModalState) {
          return SizedBox(
            height: 560,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(child: Text('Seleziona linee / variante', style: Theme.of(context).textTheme.titleLarge)),
                      Row(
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
                          // select all variants
                          _selectedVariantKeys.addAll(_variantsByKey.keys);
                          // load shapes and stops
                          for (final k in _selectedVariantKeys) {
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
                          _realtimeSnapshot = GtfsRealtimeSnapshot.empty;
                          setModalState(() {});
                          setState(() {});
                        },
                        child: const Text('Nessuna'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    itemCount: _routeGroups.length,
                    itemBuilder: (context, index) {
                      final group = _routeGroups[index];
                      final groupRoutes = group.routes;
                      final groupKey = group.shortName;
                      final allGroupVariants = <RouteVariant>[];
                      for (final r in groupRoutes) {
                        final routeId = r.id as String;
                        allGroupVariants.addAll((_routeVariants[routeId] ?? []).where((v) => _showAllVariants || v.activeToday));
                      }
                      return ExpansionTile(
                        title: Text(group.longName != null ? '${group.shortName} - ${group.longName}' : group.shortName),
                        subtitle: _showAllVariants ? null : const Text('Solo varianti attive oggi'),
                        children: allGroupVariants.map((v) {
                          final isSelected = _selectedVariantKeys.contains(v.key);
                          final route = _routes.firstWhere((r) => r.id == v.routeId);
                          final color = _variantColors[v.key] ?? _parseColor(route.color as String?, index);
                          return CheckboxListTile(
                            value: isSelected,
                            onChanged: (val) async {
                              if (val == true) {
                                _selectedVariantKeys.add(v.key);
                                await _loadVariantShape(v);
                              } else {
                                _selectedVariantKeys.remove(v.key);
                                _variantPointsMap.remove(v.key);
                                _variantColors.remove(v.key);
                                setState(() {});
                              }
                              await _loadStopsForSelectedVariants();
                              _refreshRealtimeSnapshot();
                              setModalState(() {});
                            },
                            title: Text(v.label),
                            subtitle: Text(v.activeToday ? 'attiva oggi' : 'non attiva oggi'),
                            secondary: CircleAvatar(backgroundColor: color, child: Text(groupKey, style: const TextStyle(color: Colors.white, fontSize: 12))),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        });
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
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('DB stats', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final s in info) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(s)),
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
                      snack.showSnackBar(const SnackBar(content: Text('Importing GTFS routes...')));
                      final importer = GtfsImporter(_db);
                      await importer.importRoutes();
                      await importer.importTrips();
                      await importer.importShapes();
                      snack.showSnackBar(const SnackBar(content: Text('GTFS import completed')));
                      _loadRouteData();
                    },
                  child: const Text('Import GTFS (assets)'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showNextDepartures(String stopId, {Set<String>? variantKeys, Set<String>? routeIds}) async {
    final now = DateTime.now();

    final selectedTripIds = <String>{};
    if (variantKeys != null && variantKeys.isNotEmpty) {
      for (final key in variantKeys) {
        final v = _variantsByKey[key];
        if (v == null) continue;
        final trips = await (_db.select(_db.trips)
              ..where((t) {
                drift.Expression<bool> expr = t.routeId.equals(v.routeId);
                if (v.serviceId != null && v.serviceId!.isNotEmpty) expr = expr & t.serviceId.equals(v.serviceId!);
                if (v.shapeId != null && v.shapeId!.isNotEmpty) expr = expr & t.shapeId.equals(v.shapeId!);
                return expr;
              }))
            .get();
        selectedTripIds.addAll(trips.map((t) => t.id));
      }
    } else if (routeIds != null && routeIds.isNotEmpty) {
      final tripsForRoutes = await (_db.select(_db.trips)..where((t) => t.routeId.isIn(routeIds.toList()))).get();
      selectedTripIds.addAll(tripsForRoutes.map((t) => t.id));
    } else {
      final allTrips = await _db.select(_db.trips).get();
      selectedTripIds.addAll(allTrips.map((t) => t.id));
    }

    final stop = await (_db.select(_db.stops)..where((s) => s.id.equals(stopId))).getSingleOrNull();
    final tripRows = await _db.select(_db.trips).get();
    final tripsById = {for (final t in tripRows) t.id: t};
    final routeRows = await _db.select(_db.routes).get();
    final routesById = {for (final r in routeRows) r.id: r};

    final allStopTimes = await (_db.select(_db.stopTimes)..where((st) => st.stopId.equals(stopId))).get();
    final candidateStopTimes = allStopTimes.where((st) => selectedTripIds.contains(st.tripId)).toList();

    candidateStopTimes.sort((a, b) => _parseGtfsTime(a.departureTime).compareTo(_parseGtfsTime(b.departureTime)));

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
      rows.add(_DepartureRow(
        stopTime: st,
        trip: trip,
        route: route,
        scheduledTime: scheduledTime,
        estimatedTime: estimated,
      ));
    }

    rows.sort((a, b) => _sortDepartureTime(a).compareTo(_sortDepartureTime(b)));
    final selectedRows = <_DepartureRow>[];
    final futureRows = rows.where((row) => !_sortDepartureTime(row).isBefore(now)).toList();
    selectedRows.addAll(futureRows.take(3));
    if (selectedRows.length < 3) {
      for (final row in rows) {
        if (selectedRows.contains(row)) continue;
        selectedRows.add(row);
        if (selectedRows.length >= 3) break;
      }
    }

    final lines = <String>[];
    for (final row in selectedRows) {
      final routeLabel = row.route?.shortName ?? row.trip?.routeId ?? 'linea';
      final scheduledLabel = _formatClock(row.scheduledTime);
      final estimatedLabel = row.estimatedTime != null ? _formatClock(row.estimatedTime!) : null;
      if (estimatedLabel != null && estimatedLabel != scheduledLabel) {
        lines.add('$routeLabel • $scheduledLabel → $estimatedLabel${_delaySuffix(row)}');
      } else if (estimatedLabel != null) {
        lines.add('$routeLabel • $estimatedLabel${_delaySuffix(row)}');
      } else {
        lines.add('$routeLabel • $scheduledLabel (programmato)');
      }
    }

    if (lines.isEmpty) lines.add('Nessuna corsa trovata');
    if (_realtimeSnapshot.tripUpdates.isEmpty) {
      lines.insert(0, 'Feed realtime attivo: veicoli visibili, ETA non disponibili su questo endpoint');
    }

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Prossime corse', style: Theme.of(context).textTheme.titleLarge),
            if (_lastRealtimeFetch != null)
              Padding(
                padding: const EdgeInsets.only(top: 4.0, bottom: 8.0),
                child: Text('Realtime aggiornato alle ${_formatClock(_lastRealtimeFetch!)}', style: Theme.of(context).textTheme.bodySmall),
              ),
            const SizedBox(height: 8),
            for (final l in lines) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(l)),
          ],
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
        if (update.stopSequence != null && update.stopSequence == stopTime.stopSequence) {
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
        final delay = matching.arrivalDelaySeconds ?? matching.departureDelaySeconds;
        if (delay != null) {
          return _dateTimeFromGtfsSeconds(DateTime.now(), _parseGtfsTime(stopTime.departureTime)).add(Duration(seconds: delay));
        }
      }
    }

    if (vehicle == null || vehicle.latitude == null || vehicle.longitude == null) return null;
    final shapeId = trip.shapeId as String?;
    if (shapeId == null || shapeId.isEmpty) return null;
    final shapePoints = await _shapePointsForShapeId(shapeId);
    if (shapePoints == null || shapePoints.length < 2) return null;

    final stopLat = (stop.lat as num?)?.toDouble();
    final stopLon = (stop.lon as num?)?.toDouble();
    if (stopLat == null || stopLon == null) return null;

    final vehiclePoint = LatLng(vehicle.latitude!, vehicle.longitude!);
    final stopPoint = LatLng(stopLat, stopLon);
    final remaining = RealtimeGeometry.remainingDistanceMeters(shapePoints, vehiclePoint, stopPoint);
    if (remaining == null || remaining <= 0 || remaining.isNaN) return null;
    final speed = (vehicle.speedMps != null && vehicle.speedMps! > 0.5) ? vehicle.speedMps! : 7.0;
    final seconds = (remaining / speed).round();
    if (seconds <= 0 || seconds > 3 * 3600) return null;
    return DateTime.now().add(Duration(seconds: seconds));
  }

  Future<List<LatLng>?> _shapePointsForShapeId(String shapeId) async {
    final cached = _shapePointsCache[shapeId];
    if (cached != null && cached.isNotEmpty) return cached;
    final rows = await (_db.select(_db.shapePoints)
          ..where((s) => s.shapeId.equals(shapeId))
          ..orderBy([(s) => drift.OrderingTerm(expression: s.sequence)])).get();
    if (rows.isEmpty) return null;
    final points = rows.map((s) => LatLng(s.lat, s.lon)).toList();
    _shapePointsCache[shapeId] = points;
    return points;
  }

  DateTime _dateTimeFromGtfsSeconds(DateTime baseDate, int seconds) {
    final base = DateTime(baseDate.year, baseDate.month, baseDate.day);
    return base.add(Duration(seconds: seconds));
  }

  DateTime _sortDepartureTime(_DepartureRow row) => row.estimatedTime ?? row.scheduledTime;

  String _delaySuffix(_DepartureRow row) {
    if (row.estimatedTime == null) return '';
    final delta = row.estimatedTime!.difference(row.scheduledTime).inMinutes;
    if (delta.abs() < 1) return '';
    return delta > 0 ? ' (ritardo +$delta min)' : ' (anticipo ${delta.abs()} min)';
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

