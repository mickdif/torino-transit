import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:torino_transit/data/local/database.dart';
import 'package:torino_transit/data/gtfs/gtfs_importer.dart';
import 'package:torino_transit/data/gtfs/gtfs_service_calendar.dart';
import 'package:torino_transit/data/gtfs/gtfs_agency.dart';
import 'package:torino_transit/data/realtime/gtfs_realtime.dart';
import 'package:drift/drift.dart' as drift;

// How the route selector filters variants by service calendar.
enum _VariantDateFilter { today, all, specificDate }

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
  // agency_id -> agency_name, loaded from assets/gtfs/agency.txt. Drives the
  // route filter dropdown so it reflects the feed's actual agencies instead
  // of a hardcoded U/E/"other" split.
  Map<String, String> _agencyNames = {};

  // Variants: routeId -> list of variants (service/shape combinations)
  final Map<String, List<RouteVariant>> _routeVariants = {};
  // trip_id -> its first stop's departure_time (GTFS "start_time"), cached
  // since it never changes for a given trip. Used to match realtime
  // vehicles/trip updates by route+start_time when trip_id doesn't line up
  // between the realtime feed and the bundled static schedule.
  final Map<String, String?> _tripStartTimeCache = {};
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

  // Stop ids served by at least one metro route (route_type == 1), loaded
  // once at startup — metro stations show their name instead of the palina
  // code, since riders navigate the metro by station name, not by code.
  Set<String> _metroStopIds = {};

  // Left-side controls panel: collapsed to bare icons by default (the
  // decluttered state), expands to icon+label FABs on demand so a new user
  // can tell what each one does without having to guess or long-press.
  bool _leftMenuExpanded = false;
  // Independent of the left menu itself — lets the zoom +/-/reset stack be
  // hidden entirely for someone who just pinch-zooms and finds it clutter.
  bool _showZoomButtons = true;

  // Markers for stops belonging to selected variants
  List<Marker> _selectedStopMarkers = [];
  // Markers for stops in the current viewport when user requests them
  List<Marker> _viewportStopMarkers = [];
  bool _showViewportStops = false;
  // Zoom threshold above which stop markers are shown
  final double _stopsZoomThreshold = 15.0;
  // Whether non-metro stop badges show the stop's name instead of its
  // palina code (metro stations always show their name regardless — riders
  // navigate the metro by name, not by code).
  bool _showStopNames = false;

  // Whether real-time vehicle positions are drawn on the map.
  bool _showLiveVehicles = true;

  GtfsServiceCalendar? _serviceCalendar;
  // Active filter for which routes should be shown in the selector / used when
  // querying viewport stops. Default to urbano ('U') as requested, but note
  // that we still keep variant selection empty on startup for simplicity.
  // Allowed values: 'ALL', 'U', 'E', or any other agency id present in the DB.
  String _activeRouteFilter = 'U';
  // Independent of the agency filter: restricts the picker to night lines
  // (route_desc starting with "notturna"), combined with it via AND.
  bool _onlyNightLines = false;
  // Which variants the picker shows/lets you bulk-select: only those active
  // today (default), every variant regardless of service calendar, or only
  // those active on a specific chosen date.
  _VariantDateFilter _variantDateFilter = _VariantDateFilter.today;
  DateTime _variantFilterDate = DateTime.now();
  // Extra restriction on top of "today": only variants with a trip running
  // right now (schedule-based, not tied to the realtime feed). Only
  // meaningful when _variantDateFilter is "today" — "now" doesn't map onto
  // "all dates" or an arbitrary chosen date.
  bool _onlyRunningNow = false;
  String _routeSearchQuery = '';
  // Whether the picker's search field is expanded (it starts collapsed to a
  // single magnifying-glass icon to save space).
  bool _searchExpanded = false;
  final FocusNode _routeSearchFocusNode = FocusNode();

  // Global top-bar search (lines + stops), separate from the picker's own
  // line search above.
  final TextEditingController _globalSearchController = TextEditingController();
  final FocusNode _globalSearchFocusNode = FocusNode();
  String _globalSearchQuery = '';
  Timer? _globalSearchDebounce;
  List<dynamic> _globalSearchStopResults = [];
  // Stop picked from the global search, so its viewport-stops badge stands
  // out red among the rest instead of blending in with all the others.
  String? _highlightedSearchStopId;

  final GtfsRealtimeService _realtimeService = GtfsRealtimeService();
  Timer? _realtimeTimer;
  Timer? _viewportDebounceTimer;
  bool _realtimePolling = false;
  GtfsRealtimeSnapshot _realtimeSnapshot = GtfsRealtimeSnapshot.empty;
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
    _routeSearchFocusNode.dispose();
    _globalSearchController.dispose();
    _globalSearchFocusNode.dispose();
    _globalSearchDebounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(_leftMenuExpanded ? Icons.close : Icons.menu),
          tooltip: _leftMenuExpanded
              ? 'Comprimi i pulsanti'
              : 'Mostra la descrizione dei pulsanti e altre impostazioni',
          onPressed: () =>
              setState(() => _leftMenuExpanded = !_leftMenuExpanded),
        ),
        title: TextField(
          controller: _globalSearchController,
          focusNode: _globalSearchFocusNode,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Cerca linea o fermata',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _globalSearchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _clearGlobalSearch,
                  )
                : null,
            filled: true,
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: _onGlobalSearchChanged,
        ),
      ),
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
                    final labelMarkers = <Marker>[];
                    // Only break the line into labeled segments when zoomed in
                    // enough to read them; otherwise draw it solid as before.
                    final showLineLabels = _currentZoom >= _stopsZoomThreshold;
                    for (final e in _variantPointsMap.entries.where(
                      (e) => _selectedVariantKeys.contains(e.key),
                    )) {
                      final variantKey = e.key;
                      final pts = e.value;
                      final baseColor =
                          _variantColors[variantKey] ?? Colors.blueAccent;

                      // If this variant corresponds to the highlighted shape, try to split
                      final variant = _variantsByKey[variantKey];
                      final route = variant != null
                          ? _routeById(variant.routeId)
                          : null;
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

                      // Default: draw the polyline, periodically interrupted by
                      // just the line number so identity isn't lost — this is
                      // the only place route number is now shown once a stop's
                      // badge is switched to its palina code instead.
                      final number = route?.shortName ?? variant?.routeId ?? '';
                      if (showLineLabels &&
                          number.isNotEmpty &&
                          pts.length >= 2) {
                        final split = _splitPolylineForLabels(pts);
                        for (final segment in split.segments) {
                          if (segment.length >= 2) {
                            polylines.add(
                              Polyline(
                                points: segment,
                                strokeWidth: 4.0,
                                color: baseColor,
                              ),
                            );
                          }
                        }
                        for (final labelPoint in split.labelPoints) {
                          labelMarkers.add(
                            _buildRouteNumberLabelMarker(
                              labelPoint,
                              number,
                              baseColor,
                            ),
                          );
                        }
                      } else {
                        polylines.add(
                          Polyline(
                            points: pts,
                            strokeWidth: 4.0,
                            color: baseColor,
                          ),
                        );
                      }
                    }
                    return Stack(
                      children: [
                        PolylineLayer(polylines: polylines),
                        if (labelMarkers.isNotEmpty)
                          MarkerLayer(markers: labelMarkers),
                      ],
                    );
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
              if (_showLiveVehicles)
                Builder(
                  builder: (_) {
                    final vehicleMarkers = _buildVehicleMarkers();
                    if (vehicleMarkers.isEmpty) return const SizedBox.shrink();
                    return MarkerLayer(markers: vehicleMarkers);
                  },
                ),
            ],
          ),

          // "My location" (really: recenter on Torino) stays visible
          // regardless of the zoom-buttons setting — it's a distinct action
          // (recenter), not a zoom control, so hiding it together with +/-
          // would be surprising.
          Positioned(
            right: 12,
            bottom: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_showZoomButtons) ...[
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
                ],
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

          // Left-side controls panel — same position whether collapsed or
          // expanded (toggled from the hamburger left of the search bar);
          // expanding just adds a label to each button so what it does is
          // clear without guessing, plus a settings section below for
          // things that aren't everyday quick actions (db info, the zoom
          // toggle, room for more later).
          Positioned(
            left: 12,
            top: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _leftMenuButton(
                  heroTag: 'routes_menu',
                  icon: Icons.directions_bus,
                  label: 'Linee',
                  onPressed: _openRouteSelector,
                ),
                const SizedBox(height: 8),
                _leftMenuButton(
                  heroTag: 'viewport_stops',
                  icon: Icons.place,
                  label: 'Fermate in vista',
                  active: _showViewportStops,
                  onPressed: _toggleViewportStops,
                ),
                const SizedBox(height: 8),
                _leftMenuButton(
                  heroTag: 'nearby_lines',
                  icon: Icons.near_me,
                  label: 'Linee vicino a te',
                  onPressed: _showNearbyLines,
                ),
                if (_leftMenuExpanded) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      'Impostazioni',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _leftMenuButton(
                    heroTag: 'zoom_toggle',
                    icon: Icons.zoom_in,
                    label: 'Pulsanti zoom',
                    active: _showZoomButtons,
                    onPressed: () => setState(() {
                      _showZoomButtons = !_showZoomButtons;
                    }),
                  ),
                  const SizedBox(height: 8),
                  _leftMenuButton(
                    heroTag: 'debug_db',
                    icon: Icons.info_outline,
                    label: 'Info database',
                    onPressed: _debugDbStats,
                  ),
                ],
              ],
            ),
          ),

          // Palina code vs stop name toggle — only worth showing when stop
          // badges are actually on screen, otherwise it's a control for
          // nothing visible.
          if ((_viewportStopMarkers.isNotEmpty ||
                  _selectedStopMarkers.isNotEmpty) &&
              _currentZoom >= _stopsZoomThreshold)
            Positioned(
              right: 12,
              top: 12,
              child: FloatingActionButton(
                heroTag: 'stop_label_toggle',
                mini: true,
                tooltip: _showStopNames
                    ? 'Mostra il codice palina'
                    : 'Mostra il nome della fermata',
                // Rebuild the marker lists right away — they're built once
                // and cached, so a plain setState alone wouldn't relabel
                // them until something else (a pan/zoom) reloaded them.
                onPressed: () async {
                  setState(() {
                    _showStopNames = !_showStopNames;
                  });
                  if (_showViewportStops) await _loadStopsInViewport();
                  if (_selectedVariantKeys.isNotEmpty) {
                    await _loadStopsForSelectedVariants();
                  }
                },
                child: Icon(_showStopNames ? Icons.abc : Icons.numbers),
              ),
            ),

          // Live suggestions for the top search bar — lines and stops
          // matching the query, shown as soon as there's text to match.
          if (_globalSearchQuery.isNotEmpty)
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: Builder(
                    builder: (context) {
                      final matchingLines = _matchingLineGroups(
                        _globalSearchQuery,
                      ).take(10).toList();
                      final matchingStops = _globalSearchStopResults;
                      if (matchingLines.isEmpty && matchingStops.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Nessun risultato'),
                        );
                      }
                      return ListView(
                        shrinkWrap: true,
                        children: [
                          ...matchingLines.map(
                            (group) => ListTile(
                              leading: CircleAvatar(
                                backgroundColor: _colorForRoute(
                                  group.routes.isNotEmpty
                                      ? group.routes.first
                                      : null,
                                ),
                                child: Text(
                                  group.shortName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              title: Text(
                                group.longName != null
                                    ? '${group.shortName} - ${group.longName}'
                                    : group.shortName,
                              ),
                              onTap: () => _selectLineFromSearch(group),
                            ),
                          ),
                          ...matchingStops.map((row) {
                            final code = row.read<String?>('code');
                            return ListTile(
                              leading: const Icon(Icons.location_on),
                              title: Text(
                                _cleanStopName(row.read<String>('name')),
                              ),
                              subtitle: code != null
                                  ? Text('Fermata $code')
                                  : null,
                              onTap: () => _selectStopFromSearch(row),
                            );
                          }),
                        ],
                      );
                    },
                  ),
                ),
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
    if (_agencyNames.isEmpty) {
      _agencyNames = await loadGtfsAgencyNames();
    }
    if (_metroStopIds.isEmpty) {
      final metroRows = await _db
          .customSelect(
            'SELECT DISTINCT stop_times.stop_id AS stop_id FROM stop_times '
            'JOIN trips ON trips.id = stop_times.trip_id '
            'JOIN routes ON routes.id = trips.route_id '
            'WHERE routes.route_type = 1',
          )
          .get();
      _metroStopIds = {for (final r in metroRows) r.read<String>('stop_id')};
    }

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
          int shapeCount = 1;

          // Direction shown to the rider: prefer the trip headsign (short,
          // already what's printed on the vehicle) over the start→end stop
          // names, which can be misleading on long/curvy lines and degrade
          // to a raw shape id when nothing else is available.
          String directionLabel = '';
          bool isLandmark = false;
          if (tripsList.isNotEmpty) {
            try {
              final sampleTrip = tripsList.first;
              final headsign = (sampleTrip.headsign as String?)?.trim();
              String? endStopName;
              String? endStopDesc;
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
                final endStopId = stopTimes.last.stopId;
                final endStop = await (_db.select(
                  _db.stops,
                )..where((s) => s.id.equals(endStopId))).getSingleOrNull();
                endStopName = endStop?.name;
                endStopDesc = endStop?.desc;
              }
              directionLabel = (headsign != null && headsign.isNotEmpty)
                  ? headsign
                  : (endStopName ??
                        (shapeId.isNotEmpty ? 'tracciato $shapeId' : ''));
              isLandmark = _matchesLandmarkKeyword([
                headsign,
                endStopName,
                endStopDesc,
              ]);
            } catch (e) {
              if (shapeId.isNotEmpty) directionLabel = 'tracciato $shapeId';
            }
          } else if (shapeId.isNotEmpty) {
            directionLabel = 'tracciato $shapeId';
          }

          final label = directionLabel.isNotEmpty
              ? (serviceId.isEmpty
                    ? directionLabel
                    : '$directionLabel · $serviceLabel')
              : baseLabel;

          // Earliest/latest departure across this variant's trips — lets the
          // "in servizio ora" filter tell apart a line that's active today
          // (per the calendar) from one that's actually running at this hour.
          int? firstDepartureSecs;
          int? lastDepartureSecs;
          if (tripsList.isNotEmpty) {
            try {
              final tripIds = tripsList.map((t) => t.id as String).toList();
              final placeholders = List.filled(tripIds.length, '?').join(',');
              final row = await _db
                  .customSelect(
                    'SELECT MIN(departure_time) AS min_t, MAX(departure_time) AS max_t '
                    'FROM stop_times WHERE trip_id IN ($placeholders)',
                    variables: tripIds
                        .map((id) => drift.Variable.withString(id))
                        .toList(),
                  )
                  .getSingleOrNull();
              final minT = row?.read<String?>('min_t');
              final maxT = row?.read<String?>('max_t');
              if (minT != null) firstDepartureSecs = _parseGtfsTime(minT);
              if (maxT != null) lastDepartureSecs = _parseGtfsTime(maxT);
            } catch (_) {
              // Leave null — treated as "always running" rather than filtered out.
            }
          }

          final v = RouteVariant(
            key: key,
            routeId: routeId,
            serviceId: serviceId.isEmpty ? null : serviceId,
            shapeId: shapeId.isEmpty ? null : shapeId,
            shapeCount: shapeCount,
            label: label,
            activeToday: isServiceActive && tripsList.isNotEmpty,
            firstDepartureSecs: firstDepartureSecs,
            lastDepartureSecs: lastDepartureSecs,
            isLandmark: isLandmark,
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

  // Relevance rank for a search match: 0 = exact, 1 = starts with the query,
  // 2 = contains it elsewhere, 3 = no match on this field at all. Lower is
  // more relevant — used to rank "867" above "1867" instead of returning
  // whatever order the data happens to be in.
  int _searchMatchRank(String value, String query) {
    final v = value.toLowerCase();
    if (v == query) return 0;
    if (v.startsWith(query)) return 1;
    if (v.contains(query)) return 2;
    return 3;
  }

  // Line groups whose short_name or long_name contains the query — used by
  // the global top-bar search, independent of the picker's own agency/
  // night/date filters (a global search should find any line by name).
  // Ranked so a closer match on the line number (e.g. "27") outranks one
  // that merely contains it (e.g. "127").
  List<RouteGroup> _matchingLineGroups(String query) {
    final q = query.toLowerCase();
    final matches = _routeGroups.where((g) {
      final short = g.shortName.toLowerCase();
      final long = (g.longName ?? '').toLowerCase();
      return short.contains(q) || long.contains(q);
    }).toList();
    matches.sort((a, b) {
      final rankA = _searchMatchRank(a.shortName, q);
      final rankB = _searchMatchRank(b.shortName, q);
      if (rankA != rankB) return rankA.compareTo(rankB);
      return a.shortName.length.compareTo(b.shortName.length);
    });
    return matches;
  }

  // Every variant active today across all routes sharing this group's
  // short_name — the sensible default for "select this line" from a global
  // search, independent of whatever date/agency filters the picker happens
  // to have set.
  Set<String> _activeTodayVariantKeysForGroup(RouteGroup group) {
    final keys = <String>{};
    for (final r in group.routes) {
      final routeId = r.id as String;
      for (final v in (_routeVariants[routeId] ?? [])) {
        if (v.activeToday) keys.add(v.key);
      }
    }
    return keys;
  }

  // Same as _activeTodayVariantKeysForGroup, but further restricted to
  // variants with a trip scheduled at this very moment (_variantRunningNow)
  // — used by "Linee vicino a te" so it shows only what's actually passing
  // now, not every pattern that happens to run at some point today.
  Set<String> _runningNowVariantKeysForGroup(RouteGroup group) {
    final keys = <String>{};
    for (final r in group.routes) {
      final routeId = r.id as String;
      for (final v in (_routeVariants[routeId] ?? [])) {
        if (v.activeToday && _variantRunningNow(v)) keys.add(v.key);
      }
    }
    return keys;
  }

  void _clearGlobalSearch() {
    _globalSearchController.clear();
    _globalSearchQuery = '';
    _globalSearchStopResults = [];
    _globalSearchFocusNode.unfocus();
    if (mounted) setState(() {});
  }

  void _onGlobalSearchChanged(String value) {
    _globalSearchQuery = value.trim();
    setState(() {});
    _globalSearchDebounce?.cancel();
    if (_globalSearchQuery.isEmpty) {
      _globalSearchStopResults = [];
      return;
    }
    _globalSearchDebounce = Timer(const Duration(milliseconds: 200), () {
      _searchStops(_globalSearchQuery);
    });
  }

  Future<void> _searchStops(String query) async {
    try {
      // Match on both the palina code and the name (which embeds the code,
      // e.g. "Fermata 867 - RUBIANA"), then rank by the code so "867" beats
      // "1867" instead of coming back in arbitrary row order. Casts a wider
      // net than the final list (candidates, not the display limit).
      final rows = await _db
          .customSelect(
            'SELECT id, code, name, lat, lon FROM stops '
            'WHERE code LIKE ? OR name LIKE ? COLLATE NOCASE LIMIT 60',
            variables: [
              drift.Variable.withString('%$query%'),
              drift.Variable.withString('%$query%'),
            ],
          )
          .get();
      if (!mounted || query != _globalSearchQuery) return;
      final q = query.toLowerCase();
      rows.sort((a, b) {
        final codeA = a.read<String?>('code') ?? '';
        final codeB = b.read<String?>('code') ?? '';
        final rankA = _searchMatchRank(codeA, q);
        final rankB = _searchMatchRank(codeB, q);
        if (rankA != rankB) return rankA.compareTo(rankB);
        return codeA.length.compareTo(codeB.length);
      });
      setState(() {
        _globalSearchStopResults = rows.take(15).toList();
      });
    } catch (e) {
      debugPrint('Global stop search failed: $e');
    }
  }

  // Selects every variant active today for this line and shows it on the
  // map — the line then appears selected in the usual picker too, since
  // both read from the same _selectedVariantKeys.
  Future<void> _selectLineFromSearch(RouteGroup group) async {
    final keys = _activeTodayVariantKeysForGroup(group);
    _clearGlobalSearch();
    if (keys.isEmpty) return;
    await _setVariantsSelected(keys, true);
  }

  // Radius used by "Linee vicino a te" to decide which stops count as nearby.
  static const double _nearbyStopsRadiusMeters = 200.0;

  // Locates the user, centers the map there, and shows every line whose
  // stops fall within _nearbyStopsRadiusMeters — an "at a glance" way to
  // answer "what passes near me" without knowing any line numbers upfront.
  Future<void> _showNearbyLines() async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Attiva la localizzazione per usare questa funzione'),
        ),
      );
      return;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Permesso di localizzazione negato')),
      );
      return;
    }

    Position position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Impossibile ottenere la posizione: $e')),
      );
      return;
    }
    if (!mounted) return;

    final userPoint = LatLng(position.latitude, position.longitude);
    final targetZoom = math.max(_currentZoom, _stopsZoomThreshold);
    _mapController.move(userPoint, targetZoom);
    setState(() {
      _currentCenter = userPoint;
      _currentZoom = targetZoom;
    });

    // Bounding box in degrees to pre-filter via SQL before the precise
    // great-circle check — cheap upper bound, ~111km per degree latitude.
    final degreeMargin = _nearbyStopsRadiusMeters / 111000;
    final stopRows = await _db
        .customSelect(
          'SELECT id, lat, lon FROM stops WHERE lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?',
          variables: [
            drift.Variable.withReal(userPoint.latitude - degreeMargin),
            drift.Variable.withReal(userPoint.latitude + degreeMargin),
            drift.Variable.withReal(userPoint.longitude - degreeMargin),
            drift.Variable.withReal(userPoint.longitude + degreeMargin),
          ],
        )
        .get();

    const distanceCalc = Distance();
    final distByStopId = <String, double>{};
    for (final row in stopRows) {
      final lat = row.read<double>('lat');
      final lon = row.read<double>('lon');
      final d = distanceCalc(userPoint, LatLng(lat, lon));
      if (d <= _nearbyStopsRadiusMeters) {
        distByStopId[row.read<String>('id')] = d;
      }
    }

    if (distByStopId.isEmpty) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Nessuna fermata entro ${_nearbyStopsRadiusMeters.round()}m',
          ),
        ),
      );
      return;
    }

    final stopIds = distByStopId.keys.toList();
    final placeholders = List.filled(stopIds.length, '?').join(',');
    final routeRows = await _db
        .customSelect(
          'SELECT DISTINCT routes.short_name AS short_name, stop_times.stop_id AS stop_id '
          'FROM stop_times '
          'JOIN trips ON trips.id = stop_times.trip_id '
          'JOIN routes ON routes.id = trips.route_id '
          'WHERE stop_times.stop_id IN ($placeholders)',
          variables: stopIds
              .map((id) => drift.Variable.withString(id))
              .toList(),
        )
        .get();

    // Name and coordinates for every nearby stop — the latter so tapping a
    // row can pan the map there, needed by the per-stop view too.
    final stopNameRows = await _db
        .customSelect(
          'SELECT id, name, lat, lon FROM stops WHERE id IN ($placeholders)',
          variables: stopIds
              .map((id) => drift.Variable.withString(id))
              .toList(),
        )
        .get();
    final stopNameById = {
      for (final row in stopNameRows)
        row.read<String>('id'): _cleanStopName(row.read<String>('name')),
    };
    final stopLatLonById = {
      for (final row in stopNameRows)
        row.read<String>('id'): (
          row.read<double>('lat'),
          row.read<double>('lon'),
        ),
    };

    // One entry per (line, nearby stop) pair actually running right now —
    // geographic proximity alone would also surface lines whose only nearby
    // service is hours away. Feeds both the per-line view (keep the closest
    // stop per line) and the per-stop view (keep every line per stop).
    final now = DateTime.now();
    final groupByShortName = {for (final g in _routeGroups) g.shortName: g};
    final seenPairs = <String>{};
    final entries =
        <
          ({
            RouteGroup group,
            String stopId,
            String stopName,
            double dist,
            Set<String> keys,
            int? nextMinutes,
            int? nextMinutes2,
            String? headsign,
          })
        >[];
    for (final row in routeRows) {
      final shortName = row.read<String>('short_name');
      final stopId = row.read<String>('stop_id');
      final pairKey = '$shortName|$stopId';
      if (!seenPairs.add(pairKey)) continue;
      final group = groupByShortName[shortName];
      if (group == null) continue;
      final keys = _runningNowVariantKeysForGroup(group);
      if (keys.isEmpty) continue;
      final next = await _minutesUntilNextAtStop(keys, stopId, now);
      entries.add((
        group: group,
        stopId: stopId,
        stopName: stopNameById[stopId] ?? '',
        dist: distByStopId[stopId] ?? _nearbyStopsRadiusMeters,
        keys: keys,
        nextMinutes: next?.minutes,
        nextMinutes2: next?.minutes2,
        headsign: next?.headsign,
      ));
    }

    if (!mounted) return;
    if (entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nessuna linea in servizio ora entro ${_nearbyStopsRadiusMeters.round()}m',
          ),
        ),
      );
      return;
    }

    // Per-line view: one row per line, keeping its closest nearby stop.
    final byLine =
        <
          String,
          ({
            RouteGroup group,
            String stopId,
            String stopName,
            double dist,
            Set<String> keys,
            int? nextMinutes,
            int? nextMinutes2,
            String? headsign,
          })
        >{};
    for (final e in entries) {
      final current = byLine[e.group.shortName];
      if (current == null || e.dist < current.dist) {
        byLine[e.group.shortName] = e;
      }
    }
    final lineRows = byLine.values.toList()
      ..sort((a, b) => a.dist.compareTo(b.dist));

    // Per-stop view: every line grouped under its stop, stops sorted by
    // distance, lines within a stop sorted by next departure.
    final stopIdsOrdered = entries.map((e) => e.stopId).toSet().toList()
      ..sort((a, b) => (distByStopId[a] ?? 0).compareTo(distByStopId[b] ?? 0));
    final byStop =
        <
          String,
          List<
            ({
              RouteGroup group,
              String stopId,
              String stopName,
              double dist,
              Set<String> keys,
              int? nextMinutes,
              int? nextMinutes2,
              String? headsign,
            })
          >
        >{};
    for (final e in entries) {
      byStop.putIfAbsent(e.stopId, () => []).add(e);
    }
    for (final list in byStop.values) {
      list.sort((a, b) {
        final an = a.nextMinutes;
        final bn = b.nextMinutes;
        if (an == null && bn == null) return 0;
        if (an == null) return 1;
        if (bn == null) return -1;
        return an.compareTo(bn);
      });
    }

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        var byStopView = false;
        return StatefulBuilder(
          builder: (ctx2, setModalState) {
            Widget buildLineTile(
              ({
                RouteGroup group,
                String stopId,
                String stopName,
                double dist,
                Set<String> keys,
                int? nextMinutes,
                int? nextMinutes2,
                String? headsign,
              })
              entry, {
              bool showStopName = true,
            }) {
              final g = entry.group;
              // "13 → Rivoli" — the eta lives in its own pill (below) instead
              // of inline here, so it's never the part that gets ellipsized
              // when a headsign is long.
              final mainLine =
                  entry.headsign != null && entry.headsign!.isNotEmpty
                  ? '${g.shortName} → ${entry.headsign}'
                  : g.shortName;
              const compactIconConstraints = BoxConstraints(
                minWidth: 32,
                minHeight: 32,
              );
              final stopLatLon = stopLatLonById[entry.stopId];
              // Tapping the row already selects+draws this line's currently
              // running variants, which covers "vedi linea" for the common
              // case — no separate button needed. "Vedi fermata" stays as a
              // button only in the per-linea view, where each row has its
              // own distinct stop; in per-fermata it's already on the
              // group's header, once per stop.
              return ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                contentPadding: const EdgeInsets.only(left: 8),
                minLeadingWidth: 0,
                leading: _buildRouteBadge(
                  g.routes.isNotEmpty ? g.routes.first : null,
                  g.shortName,
                  size: 30,
                  fontSize: 11,
                ),
                title: Text(
                  mainLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: showStopName
                    ? Text(
                        '${entry.stopName} · ${entry.dist.round()}m',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx2).textTheme.bodySmall,
                      )
                    : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildEtaPill(ctx2, entry.nextMinutes, entry.nextMinutes2),
                    if (showStopName) ...[
                      const SizedBox(width: 2),
                      IconButton(
                        icon: const Icon(Icons.location_on_outlined),
                        iconSize: 20,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: compactIconConstraints,
                        tooltip: 'Vedi fermata',
                        onPressed: stopLatLon == null
                            ? null
                            : () {
                                Navigator.of(ctx2).pop();
                                _goToStopAndHighlight(
                                  entry.stopId,
                                  stopLatLon.$1,
                                  stopLatLon.$2,
                                );
                              },
                      ),
                    ],
                  ],
                ),
                onTap: () async {
                  Navigator.of(ctx2).pop();
                  await _setVariantsSelected(entry.keys, true);
                },
              );
            }

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx2).size.height * 0.85,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Linee vicino a te',
                            style: Theme.of(ctx2).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.route),
                          tooltip: 'Mostra tutte sulla mappa',
                          onPressed: () async {
                            final allKeys = <String>{
                              for (final entry in lineRows) ...entry.keys,
                            };
                            Navigator.of(ctx2).pop();
                            await _setVariantsSelected(allKeys, true);
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'Chiudi',
                          onPressed: () => Navigator.of(ctx2).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Toggle between "per linea" (one row per line) and "per
                    // fermata" (each nearby stop with the lines that serve it).
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SegmentedButton<bool>(
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('Per linea'),
                            icon: Icon(Icons.route, size: 16),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('Per fermata'),
                            icon: Icon(Icons.location_on, size: 16),
                          ),
                        ],
                        selected: {byStopView},
                        onSelectionChanged: (selected) {
                          setModalState(() => byStopView = selected.first);
                        },
                      ),
                    ),
                    const SizedBox(height: 4),
                    Flexible(
                      child: SingleChildScrollView(
                        child: byStopView
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: stopIdsOrdered
                                    .expand(
                                      (stopId) => [
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            8,
                                            4,
                                            8,
                                            0,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${stopNameById[stopId] ?? stopId} · '
                                                  '${(distByStopId[stopId] ?? 0).round()}m',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(ctx2)
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                ),
                                              ),
                                              // One "vedi fermata" per stop
                                              // group instead of repeating it
                                              // on every line under it.
                                              IconButton(
                                                icon: const Icon(
                                                  Icons.location_on_outlined,
                                                ),
                                                iconSize: 18,
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 32,
                                                      minHeight: 32,
                                                    ),
                                                tooltip: 'Vedi fermata',
                                                onPressed:
                                                    stopLatLonById[stopId] ==
                                                        null
                                                    ? null
                                                    : () {
                                                        final latLon =
                                                            stopLatLonById[stopId]!;
                                                        Navigator.of(
                                                          ctx2,
                                                        ).pop();
                                                        _goToStopAndHighlight(
                                                          stopId,
                                                          latLon.$1,
                                                          latLon.$2,
                                                        );
                                                      },
                                              ),
                                            ],
                                          ),
                                        ),
                                        ...byStop[stopId]!.map(
                                          (e) => buildLineTile(
                                            e,
                                            showStopName: false,
                                          ),
                                        ),
                                        const Divider(height: 8),
                                      ],
                                    )
                                    .toList(),
                              )
                            : Column(
                                children: lineRows
                                    .map((e) => buildLineTile(e))
                                    .toList(),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Minutes until the next scheduled departure of any of [variantKeys]'s
  // trips at [stopId], or null if none remain for the rest of the service
  // day. Schedule-based only (no realtime ETA) — used by "Linee vicino a
  // te", where the realtime feed's trip ids can't be matched anyway.
  Future<({int minutes, int? minutes2, String? headsign})?>
  _minutesUntilNextAtStop(
    Set<String> variantKeys,
    String stopId,
    DateTime now,
  ) async {
    final tripIds = <String>{};
    for (final key in variantKeys) {
      final v = _variantsByKey[key];
      if (v == null) continue;
      final trips =
          await (_db.select(_db.trips)..where((t) {
                drift.Expression<bool> expr = t.routeId.equals(v.routeId);
                if (v.serviceId != null && v.serviceId!.isNotEmpty) {
                  expr = expr & t.serviceId.equals(v.serviceId!);
                }
                if (v.shapeId != null && v.shapeId!.isNotEmpty) {
                  expr = expr & t.shapeId.equals(v.shapeId!);
                }
                return expr;
              }))
              .get();
      tripIds.addAll(trips.map((t) => t.id));
    }
    if (tripIds.isEmpty) return null;

    final nowSecs = now.hour * 3600 + now.minute * 60 + now.second;
    final nowStr =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}';
    final placeholders = List.filled(tripIds.length, '?').join(',');
    final rows = await _db
        .customSelect(
          'SELECT stop_times.departure_time AS dep_t, trips.headsign AS headsign '
          'FROM stop_times JOIN trips ON trips.id = stop_times.trip_id '
          'WHERE stop_times.stop_id = ? AND stop_times.trip_id IN ($placeholders) '
          'AND stop_times.departure_time >= ? '
          'ORDER BY stop_times.departure_time ASC LIMIT 2',
          variables: [
            drift.Variable.withString(stopId),
            ...tripIds.map((id) => drift.Variable.withString(id)),
            drift.Variable.withString(nowStr),
          ],
        )
        .get();
    if (rows.isEmpty) return null;
    final nextT = rows[0].read<String?>('dep_t');
    if (nextT == null) return null;
    final diffSecs = _parseGtfsTime(nextT) - nowSecs;
    if (diffSecs < 0) return null;

    int? minutes2;
    if (rows.length > 1) {
      final secondT = rows[1].read<String?>('dep_t');
      if (secondT != null) {
        final diffSecs2 = _parseGtfsTime(secondT) - nowSecs;
        if (diffSecs2 >= 0) minutes2 = (diffSecs2 / 60).round();
      }
    }

    return (
      minutes: (diffSecs / 60).round(),
      minutes2: minutes2,
      headsign: rows[0].read<String?>('headsign'),
    );
  }

  // Pans (and zooms in if needed) to the stop (palina-code badges are always
  // shown), highlights this one in red so it stands out among them, then
  // opens its usual departures menu — unlike selecting a line, a stop search
  // is explicitly meant to take the user there.
  Future<void> _selectStopFromSearch(dynamic stopRow) async {
    final id = stopRow.read<String>('id');
    final lat = stopRow.read<double>('lat');
    final lon = stopRow.read<double>('lon');
    _clearGlobalSearch();
    await _goToStopAndHighlight(id, lat, lon);
  }

  // Pans (and zooms in if needed) to a stop, highlights it in red (its
  // palina-code badge is always shown, so this is what stands out), then
  // opens its departures menu. Shared by search-stop selection and any
  // other "take me to this stop" action (e.g. "Linee vicino a te").
  Future<void> _goToStopAndHighlight(
    String stopId,
    double lat,
    double lon,
  ) async {
    final point = LatLng(lat, lon);
    final targetZoom = math.max(_currentZoom, _stopsZoomThreshold + 1);
    _mapController.move(point, targetZoom);
    _highlightedSearchStopId = stopId;
    _showViewportStops = true;
    setState(() {
      _currentCenter = point;
      _currentZoom = targetZoom;
    });
    await _loadStopsInViewport();
    await _showStopOverview(stopId);
  }

  // Aggregates a line group's variants across every route that shares its
  // short_name (respecting the agency/night/date filters), one entry per
  // distinct service+shape+label combination. Shared by the line grid chip
  // (to compute its selection state/color) and its per-line detail sheet.
  List<Map<String, dynamic>> _aggregatedVariantsForGroup(RouteGroup group) {
    final Map<String, Map<String, dynamic>> aggregated = {};
    for (final r in group.routes) {
      if (!_routeMatchesFilters(r)) continue;
      final routeId = r.id as String;
      final variants = (_routeVariants[routeId] ?? []).where(
        _variantMatchesDateFilter,
      );
      for (final v in variants) {
        final agKey = '${v.serviceId ?? ''}|${v.shapeId ?? ''}|${v.label}';
        final entry = aggregated.putIfAbsent(
          agKey,
          () => {
            'label': v.label,
            'routeIds': <String>{},
            'variantKeys': <String>{},
            'shapeId': v.shapeId,
            'serviceId': v.serviceId,
            'isLandmark': v.isLandmark,
          },
        );
        (entry['routeIds'] as Set<String>).add(routeId);
        (entry['variantKeys'] as Set<String>).add(v.key);
      }
    }
    return aggregated.entries.map((e) => e.value).toList();
  }

  // A single tappable circle in the line grid: colored by category, showing
  // the line number. Tap selects/clears all its variants in one go (the
  // common case — most users don't care which capolinea, just the line);
  // long-press opens a small sheet to pick a single direction manually.
  Widget _buildLineChip({
    required RouteGroup group,
    required List<Map<String, dynamic>> agList,
    required StateSetter setModalState,
  }) {
    final allVariantKeysForLine = <String>{
      for (final entry in agList) ...(entry['variantKeys'] as Set<String>),
    };
    final selectedCount = allVariantKeysForLine
        .where((k) => _selectedVariantKeys.contains(k))
        .length;
    // true = fully selected, false = none selected, null = some but not all.
    final bool? state = selectedCount == 0
        ? false
        : selectedCount == allVariantKeysForLine.length
        ? true
        : null;

    dynamic route;
    for (final r in group.routes) {
      if (_routeMatchesFilters(r)) {
        route = r;
        break;
      }
    }
    final isNight = route != null ? _routeIsNight(route) : false;
    final color = isNight ? _nightLineFillColor : _colorForRoute(route);

    return GestureDetector(
      onTap: () async {
        await _setVariantsSelected(allVariantKeysForLine, state != true);
        setModalState(() {});
      },
      onLongPress: () => _openLineVariantSheet(group, agList, setModalState),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              // The border marks night lines (a fixed attribute), separate
              // from selection state, which the icon below already conveys.
              border: isNight
                  ? Border.all(color: _nightLineBorderColor, width: 3)
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              group.shortName,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(height: 2),
          if (state == true)
            Icon(Icons.check_circle, size: 14, color: Colors.green.shade700)
          else if (state == null)
            Icon(Icons.remove_circle, size: 14, color: Colors.orange.shade700)
          else
            const SizedBox(height: 14),
        ],
      ),
    );
  }

  // Small sheet listing a single line's variants (directions/capolinea) for
  // manual per-direction selection — reached via long-press on its chip,
  // since the chip's tap already covers the common "select the whole line" case.
  Future<void> _openLineVariantSheet(
    RouteGroup group,
    List<Map<String, dynamic>> agList,
    StateSetter parentSetModalState,
  ) async {
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx2, setSheetState) {
            return SafeArea(
              // Same 85%-of-screen cap as the stop menus, so a line with many
              // variants scrolls internally instead of reaching the top.
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx2).size.height * 0.85,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              group.longName != null
                                  ? '${group.shortName} - ${group.longName}'
                                  : group.shortName,
                              style: Theme.of(ctx2).textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.of(ctx2).pop(),
                          ),
                        ],
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            children: agList.map((entry) {
                              final label = entry['label'] as String;
                              final isLandmark =
                                  entry['isLandmark'] as bool? ?? false;
                              final variantKeys =
                                  (entry['variantKeys'] as Set<String>)
                                      .toList();
                              final isSelected = variantKeys.any(
                                (k) => _selectedVariantKeys.contains(k),
                              );
                              return CheckboxListTile(
                                value: isSelected,
                                onChanged: (val) async {
                                  await _setVariantsSelected(
                                    variantKeys,
                                    val == true,
                                  );
                                  setSheetState(() {});
                                  parentSetModalState(() {});
                                },
                                title: isLandmark
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(child: Text(label)),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.place,
                                            size: 16,
                                            color: Colors.grey,
                                          ),
                                        ],
                                      )
                                    : Text(label),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Consolidated filters sheet — agency, night lines, running-now and date,
  // previously four separate toolbar icons. Nested inside the picker like
  // _openLineVariantSheet, reporting changes back via parentSetModalState so
  // the chip grid underneath updates immediately.
  Future<void> _openLineFiltersSheet(StateSetter parentSetModalState) async {
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx2, setSheetState) {
            void refresh() {
              setSheetState(() {});
              parentSetModalState(() {});
            }

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Filtri',
                            style: Theme.of(ctx2).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'Chiudi',
                          onPressed: () => Navigator.of(ctx2).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Agency: built from assets/gtfs/agency.txt so it reflects
                    // the feed's real agencies (urbano/extraurbano/
                    // ferroviario/turistici) instead of a hardcoded split.
                    DropdownButtonFormField<String>(
                      initialValue: _activeRouteFilter,
                      decoration: const InputDecoration(
                        labelText: 'Agenzia',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'ALL',
                          child: Text('Tutte'),
                        ),
                        for (final id in _orderedAgencyIds())
                          DropdownMenuItem(
                            value: id,
                            child: Text(_shortAgencyLabel(id)),
                          ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        _activeRouteFilter = v;
                        refresh();
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Solo linee notturne'),
                      value: _onlyNightLines,
                      onChanged: (v) {
                        _onlyNightLines = v;
                        refresh();
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Solo linee in servizio ora'),
                      subtitle: _variantDateFilter != _VariantDateFilter.today
                          ? const Text(
                              'Disponibile solo col filtro "Attive oggi"',
                            )
                          : null,
                      value: _onlyRunningNow,
                      onChanged: _variantDateFilter != _VariantDateFilter.today
                          ? null
                          : (v) async {
                              _onlyRunningNow = v;
                              await _pruneSelectionsNotMatchingDateFilter();
                              refresh();
                            },
                    ),
                    const SizedBox(height: 12),
                    Text('Data', style: Theme.of(ctx2).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Attive oggi'),
                          selected:
                              _variantDateFilter == _VariantDateFilter.today,
                          onSelected: (_) async {
                            _variantDateFilter = _VariantDateFilter.today;
                            await _pruneSelectionsNotMatchingDateFilter();
                            refresh();
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Tutte le varianti'),
                          selected:
                              _variantDateFilter == _VariantDateFilter.all,
                          onSelected: (_) async {
                            _variantDateFilter = _VariantDateFilter.all;
                            await _pruneSelectionsNotMatchingDateFilter();
                            refresh();
                          },
                        ),
                        ChoiceChip(
                          label: Text(
                            _variantDateFilter ==
                                    _VariantDateFilter.specificDate
                                ? _formatDateShort(_variantFilterDate)
                                : 'Scegli data...',
                          ),
                          selected:
                              _variantDateFilter ==
                              _VariantDateFilter.specificDate,
                          onSelected: (_) async {
                            final now = DateTime.now();
                            final picked = await showDatePicker(
                              context: ctx2,
                              initialDate: _variantFilterDate,
                              firstDate: DateTime(now.year - 1),
                              lastDate: DateTime(now.year + 1),
                            );
                            if (picked == null) return;
                            _variantFilterDate = picked;
                            _variantDateFilter =
                                _VariantDateFilter.specificDate;
                            await _pruneSelectionsNotMatchingDateFilter();
                            refresh();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Line groups that currently have at least one selected variant, with the
  // set of their selected variant keys and a display color — drives the
  // "selected lines" chip strip in the picker so they can be spotted/cleared
  // quickly regardless of the current filter or search text.
  List<({String shortName, Set<String> variantKeys, Color color})>
  _selectedLineChips() {
    final result =
        <({String shortName, Set<String> variantKeys, Color color})>[];
    for (final group in _routeGroups) {
      final keysForGroup = <String>{};
      dynamic firstRoute;
      for (final r in group.routes) {
        final routeId = r.id as String;
        for (final v in (_routeVariants[routeId] ?? [])) {
          if (_selectedVariantKeys.contains(v.key)) {
            keysForGroup.add(v.key);
            firstRoute ??= r;
          }
        }
      }
      if (keysForGroup.isNotEmpty) {
        result.add((
          shortName: group.shortName,
          variantKeys: keysForGroup,
          color: _colorForRoute(firstRoute),
        ));
      }
    }
    return result;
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

  // Agency ids for the route filter dropdown: only agencies that actually
  // have routes in this feed (e.g. Ferroviario currently has none, so it'd
  // be a dead option), 'U'/'E' first since they're the primary/default
  // filters, then any others alphabetically by name.
  List<String> _orderedAgencyIds() {
    final agencyIdsWithRoutes = _routes
        .map((r) => (r.agencyId ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet();
    final ids = _agencyNames.keys.where(agencyIdsWithRoutes.contains).toList();
    const priority = {'U': 0, 'E': 1};
    ids.sort((a, b) {
      final pa = priority[a];
      final pb = priority[b];
      if (pa != null || pb != null) {
        return (pa ?? 2).compareTo(pb ?? 2);
      }
      return (_agencyNames[a] ?? a).compareTo(_agencyNames[b] ?? b);
    });
    return ids;
  }

  // Short display label for the agency dropdown — agency.txt's own names are
  // verbose ("GTT Servizio Urbano"); falls back to the full name for any
  // agency not covered here.
  String _shortAgencyLabel(String agencyId) {
    const shortLabels = {
      'U': 'Urbano',
      'E': 'Extraurbano',
      'F': 'Ferroviario',
      'T': 'Turistico',
    };
    return shortLabels[agencyId] ?? (_agencyNames[agencyId] ?? agencyId);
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
      // Color the drawn line by category (bus/tram/metro/agency) instead of
      // the GTFS route.color, so it matches the vehicle icon on the map.
      dynamic route;
      for (final r in _routes) {
        if (r.id == v.routeId) {
          route = r;
          break;
        }
      }
      final color = _colorForRoute(route);
      _variantColors[v.key] = color;
      if (mounted) setState(() {});
      // Deliberately not re-fitting/centering the map to the selected line:
      // the app is meant to show what's around the user's current view, so
      // selecting a line must never move or zoom the map.
    } catch (e) {
      debugPrint('Failed loading variant shape ${v.key}: $e');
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

  // GTFS route_type: 0 = tram, 1 = metro/subway (see routes.txt, e.g. "METROU").
  bool _routeIsMetro(dynamic r) {
    try {
      final rt = r.routeType;
      if (rt == null) return false;
      if (rt is int) return rt == 1;
      return rt.toString() == '1';
    } catch (_) {
      return false;
    }
  }

  // route_long_name starts with "notturna" for night lines in this feed
  // (e.g. "notturna, piazza Vittorio Veneto - via Cafasso") — the
  // short_name has no consistent prefix for them (N04, S05, W15, E68 are all
  // night), so the long name is the only reliable signal.
  bool _routeIsNight(dynamic r) {
    try {
      final longName = (r.longName ?? '').toString().trim().toLowerCase();
      return longName.startsWith('notturna');
    } catch (_) {
      return false;
    }
  }

  // Whether a route matches both the agency dropdown and the "solo notturne"
  // toggle — the single place this combination is decided, reused by the
  // list, the bulk "select all"/"deselect" actions, and their highlighted state.
  bool _routeMatchesFilters(dynamic route) {
    if (route == null) return false;
    final agencyId = (route.agencyId ?? '').toString();
    final matchAgency =
        (_activeRouteFilter == 'ALL') || (agencyId == _activeRouteFilter);
    if (!matchAgency) return false;
    if (_onlyNightLines && !_routeIsNight(route)) return false;
    return true;
  }

  // Shared "night" palette — used by both the night-line chips and the
  // moon filter toggle so the two read as the same visual language: a
  // midnight-blue fill with a moon-yellow border/icon.
  static const Color _nightLineFillColor = Color(0xFF191970); // midnight blue
  static final Color _nightLineBorderColor = Colors.amber.shade600;

  // Color by category, used for the vehicle icon, the drawn route line and its
  // number label: metro red, urban tram green, urban bus blue, extraurbano
  // orange, anything else (e.g. ferroviario/turistici) purple.
  Color _colorForRoute(dynamic route) {
    if (route == null) return Colors.blue;
    if (_routeIsMetro(route)) return Colors.red;
    final agencyId = (route.agencyId ?? '').toString();
    if (agencyId == 'E') return Colors.orange;
    if (agencyId == 'U') {
      return _routeIsTram(route) ? Colors.green : Colors.blue;
    }
    return Colors.purple;
  }

  // Distinct pictogram per mode so bus/tram/metro read at a glance without
  // relying on color alone.
  IconData _iconForRoute(dynamic route) {
    if (route == null) return Icons.directions_bus;
    if (_routeIsMetro(route)) return Icons.subway;
    if (_routeIsTram(route)) return Icons.tram;
    return Icons.directions_bus;
  }

  // Initial bearing from [from] to [to], in degrees clockwise from north —
  // standard great-circle formula (accurate enough at city scale).
  double _bearingDegrees(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180;
    final lat2 = to.latitude * math.pi / 180;
    final dLon = (to.longitude - from.longitude) * math.pi / 180;
    final y = math.sin(dLon) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final bearingRad = math.atan2(y, x);
    return (bearingRad * 180 / math.pi + 360) % 360;
  }

  // Direction of travel derived from the route's own shape rather than the
  // GPS-reported bearing: movement along a line is inherently one-way (each
  // direction has its own shape, walked in sequence order), so the local
  // tangent where the vehicle sits on its shape is a stable heading — no
  // jitter from GPS noise at turns/intersections like raw bearing has.
  // Only works for routes with a selected variant (its shape is already
  // loaded); tries every selected variant of the vehicle's route and picks
  // whichever shape the vehicle actually sits closest to.
  double? _pathBearingForVehicle(GtfsRealtimeVehiclePosition vehicle) {
    final routeId = vehicle.routeId;
    final lat = vehicle.latitude;
    final lon = vehicle.longitude;
    if (routeId == null || lat == null || lon == null) return null;
    final vehiclePoint = LatLng(lat, lon);

    List<LatLng>? bestShape;
    int bestSegment = -1;
    double bestDistance = double.infinity;
    for (final key in _selectedVariantKeys) {
      final variant = _variantsByKey[key];
      if (variant == null || variant.routeId != routeId) continue;
      final shapePoints = _variantPointsMap[key];
      if (shapePoints == null || shapePoints.length < 2) continue;
      final proj = _projectPointOntoShape(shapePoints, vehiclePoint);
      if (proj.point != null && proj.distanceMeters < bestDistance) {
        bestDistance = proj.distanceMeters;
        bestShape = shapePoints;
        bestSegment = proj.segmentIndex;
      }
    }
    // Ignore obviously-wrong matches (e.g. a stale/misrouted vehicle far
    // from any of this route's shapes).
    if (bestShape == null || bestDistance > 300.0) return null;
    return _bearingDegrees(bestShape[bestSegment], bestShape[bestSegment + 1]);
  }

  // Colored circular line badge shared by the departure panels (stop
  // overview, next-departures) and the picker's chip grid, so a line reads
  // the same way everywhere: category color, midnight-blue + yellow border
  // for night lines.
  Widget _buildRouteBadge(
    dynamic route,
    String label, {
    double size = 36,
    double fontSize = 12,
  }) {
    final isNight = route != null ? _routeIsNight(route) : false;
    final color = isNight ? _nightLineFillColor : _colorForRoute(route);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: isNight
            ? Border.all(color: _nightLineBorderColor, width: 2)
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

  // Countdown pill for "Linee vicino a te" — "10' · 22'" (next and the one
  // after), or just "10'" when there's no second one. Kept in its own fixed
  // element rather than appended to the row's text so it's never the part
  // that gets ellipsized when the line/headsign text is long.
  Widget _buildEtaPill(BuildContext context, int? minutes, int? minutes2) {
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

  // Countdown phrase for the stop menu's line header — "tra 5min e 18min",
  // "tra 5min - ultima corsa" (no further departures today after this one),
  // "tra 5min" (the second one's over 99min out, not actionable), or empty
  // when even the next one is more than 99min away — not useful at a glance,
  // so we'd rather show nothing than a number nobody can act on.
  String _stopMenuEtaPhrase(int? minutes, int? minutes2) {
    if (minutes == null) return 'nessuna corsa in programma';
    if (minutes > 99) return '';
    final first = minutes <= 0 ? 'in arrivo' : 'tra ${minutes} min';
    if (minutes2 == null) return '$first - ultima corsa';
    if (minutes2 > 99) return first;
    return '$first e ${minutes2} min';
  }

  // Route ids covered by the currently selected variants — the finest
  // granularity we can reliably filter realtime vehicles by. GTT's realtime
  // feed reports trip ids from a different id space than our bundled static
  // schedule (confirmed: none of the live trip ids ever appear among the
  // schedule's), so per-variant/per-trip filtering isn't achievable here —
  // route id is the only field both sides agree on.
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
    if (selectedRouteIds.isEmpty || _realtimeSnapshot.vehicles.isEmpty) {
      return [];
    }

    final markers = <Marker>[];
    for (final vehicle in _realtimeSnapshot.vehicles) {
      final routeId = vehicle.routeId;
      if (routeId == null || !selectedRouteIds.contains(routeId)) continue;
      final lat = vehicle.latitude;
      final lon = vehicle.longitude;
      if (lat == null || lon == null) continue;

      final route = _routeById(routeId);
      final isNight = route != null ? _routeIsNight(route) : false;
      // Same fill/border language as the line and stop-code badges, so a
      // vehicle reads as "that badge, on the move" instead of a new motif.
      final color = isNight ? _nightLineFillColor : _colorForRoute(route);
      final label =
          (route?.shortName ??
                  vehicle.vehicleLabel ??
                  vehicle.vehicleId ??
                  routeId)
              .toString();
      // Prefer the route-shape tangent (stable, no GPS jitter) over the raw
      // reported bearing; fall back to the latter if the shape isn't loaded.
      final bearing = _pathBearingForVehicle(vehicle) ?? vehicle.bearing;

      markers.add(
        Marker(
          width: 56,
          height: 56,
          point: LatLng(lat, lon),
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
                        color: isNight ? _nightLineBorderColor : Colors.white,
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
                        Icon(
                          _iconForRoute(route),
                          color: Colors.white,
                          size: 16,
                        ),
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
                  // Direction wedge attached to the badge's rim — orbits
                  // around the circle as bearing changes, so it stays
                  // centered on the route line instead of sitting fixed in
                  // a corner. The main pictogram stays upright regardless.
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

      final markers = <Marker>[];
      for (final stop in stops) {
        markers.add(
          _buildStopMarker(
            stopId: stop.id,
            stopCode: stop.code,
            stopName: stop.name,
            isMetro: _metroStopIds.contains(stop.id),
            lat: stop.lat,
            lon: stop.lon,
            // Blue like any other stop — red is reserved for the one stop
            // the user specifically picked (search, "Linee vicino a te"),
            // not "these happen to serve the selected line".
            pinColor: stop.id == _highlightedSearchStopId
                ? Colors.red
                : Colors.blueAccent,
            // Same stop menu everywhere, unfiltered — every line serving
            // this stop, not just the one that got you here.
            onTap: () => _showStopOverview(stop.id),
          ),
        );
      }

      _selectedStopMarkers = markers;
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Failed loading stops for selected variants: $e');
    }
  }

  // "Fermata 2176 - GIULIO" -> "GIULIO": the GTFS stop_name always repeats
  // "Fermata <code> - " ahead of the actual place name — boilerplate once
  // the code is shown separately (or not shown at all, in name mode).
  String _cleanStopName(String raw) {
    final stripped = raw.replaceFirst(
      RegExp(r'^Fermata\s+\S+\s*-\s*', caseSensitive: false),
      '',
    );
    return stripped.isNotEmpty ? stripped : raw;
  }

  // "METRO FERMI" -> "M1 - FERMI": drops the redundant "Metro" word (the
  // badge's red border already says that) and prefixes the line instead.
  String _metroStationLabel(String name) {
    final stripped = name.replaceFirst(
      RegExp(r'^metro\s+', caseSensitive: false),
      '',
    );
    return 'M1 - $stripped';
  }

  // Stop markers always show a badge — the palina code by default, or the
  // station name for metro stops, since riders navigate the metro by name
  // rather than by palina code (falls back to a plain pin if neither is
  // available).
  Marker _buildStopMarker({
    required String stopId,
    required String? stopCode,
    required double lat,
    required double lon,
    required Color pinColor,
    required VoidCallback onTap,
    String? stopName,
    bool isMetro = false,
  }) {
    final cleanedName = stopName != null && stopName.isNotEmpty
        ? _cleanStopName(stopName)
        : stopName;
    final showingName =
        cleanedName != null &&
        cleanedName.isNotEmpty &&
        (isMetro || _showStopNames);
    final label = showingName
        ? (isMetro ? _metroStationLabel(cleanedName) : cleanedName)
        : stopCode;
    if (label != null && label.isNotEmpty) {
      // Size the badge to the label instead of truncating it — palina codes
      // are short so this stays compact, while stop/station names get a
      // wider cap with ellipsis so they don't sprawl across the map.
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

  // One button in the left controls panel — a bare icon FAB when collapsed
  // (today's decluttered default), or an icon+label extended FAB when the
  // panel is expanded, so a new user can tell what it does without guessing.
  Widget _leftMenuButton({
    required String heroTag,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool active = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final bg = active ? scheme.primary : null;
    final fg = active ? scheme.onPrimary : null;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.centerLeft,
      child: _leftMenuExpanded
          ? FloatingActionButton.extended(
              heroTag: heroTag,
              backgroundColor: bg,
              foregroundColor: fg,
              onPressed: onPressed,
              icon: Icon(icon),
              label: Text(label),
            )
          : FloatingActionButton(
              heroTag: heroTag,
              mini: true,
              tooltip: label,
              backgroundColor: bg,
              foregroundColor: fg,
              onPressed: onPressed,
              child: Icon(icon),
            ),
    );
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
              'SELECT id, code, name, lat, lon FROM stops WHERE lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?',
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
        // whose routes.agency_id matches the active filter.
        List<drift.Variable> vars = [
          drift.Variable.withReal(minLat),
          drift.Variable.withReal(maxLat),
          drift.Variable.withReal(minLon),
          drift.Variable.withReal(maxLon),
        ];
        const subcondition = 'routes.agency_id = ?';
        // Use withString for textual variables (withText isn't available on this Drift version).
        vars.add(drift.Variable.withString(_activeRouteFilter));
        final sql =
            'SELECT id, code, name, lat, lon FROM stops WHERE lat BETWEEN ? AND ? AND lon BETWEEN ? AND ? AND id IN (SELECT DISTINCT stop_times.stop_id FROM stop_times JOIN trips ON trips.id = stop_times.trip_id JOIN routes ON routes.id = trips.route_id WHERE $subcondition)';
        result = await _db.customSelect(sql, variables: vars).get();
      }

      final markers = <Marker>[];
      for (final row in result) {
        final id = row.read<String>('id');
        final code = row.read<String?>('code');
        final name = row.read<String>('name');
        final lat = row.read<double>('lat');
        final lon = row.read<double>('lon');
        markers.add(
          _buildStopMarker(
            stopId: id,
            stopCode: code,
            stopName: name,
            isMetro: _metroStopIds.contains(id),
            lat: lat,
            lon: lon,
            pinColor: id == _highlightedSearchStopId
                ? Colors.red
                : Colors.blueAccent,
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

  // First stop's departure_time for a trip (its GTFS "start_time"), cached —
  // combined with route_id, this is the GTFS-RT spec's own recommended way
  // to match a realtime entity to a static trip when trip_id can't be
  // trusted (confirmed empirically: GTT's realtime trip ids live in a
  // different numeric space than the bundled static schedule's and never
  // match).
  Future<String?> _tripStartTime(String tripId) async {
    if (_tripStartTimeCache.containsKey(tripId)) {
      return _tripStartTimeCache[tripId];
    }
    final row =
        await (_db.select(_db.stopTimes)
              ..where((st) => st.tripId.equals(tripId))
              ..orderBy([
                (st) => drift.OrderingTerm(expression: st.stopSequence),
              ])
              ..limit(1))
            .getSingleOrNull();
    final startTime = row?.departureTime;
    _tripStartTimeCache[tripId] = startTime;
    return startTime;
  }

  /// Move map to the vehicle associated with given tripId if available in the realtime snapshot.
  /// Returns true if the map was moved.
  // Looks up the live vehicle for a trip (direct tripId match, then the
  // TripUpdate's vehicle descriptor, then route+start_time as a last
  // resort), requiring a usable lat/lon. Used both to decide whether a
  // departure row can be tapped and to center the map on it.
  GtfsRealtimeVehiclePosition? _findVehicleForTrip(
    String tripId, {
    String? routeId,
    String? startTime,
  }) {
    if (tripId.isNotEmpty) {
      for (final v in _realtimeSnapshot.vehicles) {
        if (v.tripId == tripId && v.latitude != null && v.longitude != null) {
          return v;
        }
      }
    }

    if (routeId != null && startTime != null) {
      for (final v in _realtimeSnapshot.vehicles) {
        if (v.routeId == routeId &&
            v.startTime == startTime &&
            v.latitude != null &&
            v.longitude != null) {
          return v;
        }
      }
    }

    GtfsRealtimeTripUpdate? tu;
    if (tripId.isNotEmpty) {
      for (final u in _realtimeSnapshot.tripUpdates) {
        if (u.tripId == tripId) {
          tu = u;
          break;
        }
      }
    }
    if (tu == null && routeId != null && startTime != null) {
      for (final u in _realtimeSnapshot.tripUpdates) {
        if (u.routeId == routeId && u.startTime == startTime) {
          tu = u;
          break;
        }
      }
    }
    if (tu == null) return null;

    if (tu.vehicleId != null) {
      for (final v in _realtimeSnapshot.vehicles) {
        if (v.vehicleId != null &&
            v.vehicleId == tu.vehicleId &&
            v.latitude != null &&
            v.longitude != null) {
          return v;
        }
      }
    }
    if (tu.vehicleLabel != null) {
      for (final v in _realtimeSnapshot.vehicles) {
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

  Future<bool> _moveMapToVehicleForTrip(
    String tripId, {
    String? routeId,
    String? startTime,
  }) async {
    final vehicle = _findVehicleForTrip(
      tripId,
      routeId: routeId,
      startTime: startTime,
    );
    if (vehicle == null) return false;
    final point = LatLng(vehicle.latitude!, vehicle.longitude!);
    // Keep the user's current zoom — only pan to the vehicle, never force a closer zoom.
    _mapController.move(point, _currentZoom);
    if (mounted) {
      setState(() {
        _currentCenter = point;
      });
    }
    return true;
  }

  // Same tripId-first, route+start_time-fallback matching as
  // _findVehicleForTrip, but for TripUpdates (used for the per-stop arrival
  // estimate rather than the vehicle's live position).
  GtfsRealtimeTripUpdate? _findTripUpdateForTrip(
    String tripId, {
    String? routeId,
    String? startTime,
  }) {
    if (tripId.isNotEmpty) {
      for (final u in _realtimeSnapshot.tripUpdates) {
        if (u.tripId == tripId) return u;
      }
    }
    if (routeId != null && startTime != null) {
      for (final u in _realtimeSnapshot.tripUpdates) {
        if (u.routeId == routeId && u.startTime == startTime) return u;
      }
    }
    return null;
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

  // "Vedi linea": selects every variant active today for this line's group
  // (shared shortName across routes/agencies) and closes the stop menu so the
  // map — already updated underneath — is immediately visible.
  Future<void> _viewLineFromStopMenu(
    BuildContext sheetContext,
    String shortName,
  ) async {
    RouteGroup? group;
    for (final g in _routeGroups) {
      if (g.shortName == shortName) {
        group = g;
        break;
      }
    }
    if (group == null) return;
    final keys = _activeTodayVariantKeysForGroup(group);
    if (keys.isEmpty) return;
    await _setVariantsSelected(keys, true);
    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
  }

  // Grouped-per-line stop menu — the one and only stop menu in the app,
  // always showing every line serving this stop, regardless of how the user
  // got here (a plain stop tap, or the marker of an already-selected line).
  Future<void> _showStopOverview(String stopId) async {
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
          child: Text('Nessuna corsa per ${_cleanStopName(stop.name)}'),
        ),
      );
      return;
    }

    final tripRows = await _db.select(_db.trips).get();
    final tripsById = {for (final t in tripRows) t.id: t};
    final routeRows = await _db.select(_db.routes).get();
    final routesById = {for (final r in routeRows) r.id: r};

    final rows = <_DepartureRow>[];
    for (final st in allStopTimes) {
      final trip = tripsById[st.tripId];
      final route = trip == null ? null : routesById[trip.routeId];
      final scheduledSecs = _parseGtfsTime(st.departureTime);
      final scheduledTime = _dateTimeFromGtfsSeconds(now, scheduledSecs);
      final tripId = trip?.id;
      final routeId = trip?.routeId;
      final tripStartTime = tripId != null
          ? await _tripStartTime(tripId)
          : null;
      final vehicle = tripId == null
          ? null
          : _findVehicleForTrip(
              tripId,
              routeId: routeId,
              startTime: tripStartTime,
            );
      final tripUpdate = tripId == null
          ? null
          : _findTripUpdateForTrip(
              tripId,
              routeId: routeId,
              startTime: tripStartTime,
            );
      final estimated = await _estimateRealtimeArrival(
        stop: stop,
        stopTime: st,
        trip: trip,
        vehicle: vehicle,
        tripUpdate: tripUpdate,
      );
      rows.add(
        _DepartureRow(
          stopTime: st,
          trip: trip,
          route: route,
          scheduledTime: scheduledTime,
          estimatedTime: estimated,
          hasVehicle: vehicle != null,
          tripStartTime: tripStartTime,
        ),
      );
    }

    rows.sort((a, b) => _sortDepartureTime(a).compareTo(_sortDepartureTime(b)));

    // Group by line only — a physical stop only ever serves one direction of
    // travel (right-hand traffic means the opposite direction stops on the
    // other side of the road), so merging is safe. Different runs of the
    // same line can still have different termini (short-turns), which is
    // why each departure row below shows its own headsign rather than
    // assuming the group's one representative destination applies to all.
    final Map<String, List<_DepartureRow>> unorderedGroups = {};
    for (final r in rows) {
      final shortName = (r.route?.shortName ?? r.trip?.routeId ?? 'linea')
          .toString();
      unorderedGroups.putIfAbsent(shortName, () => []).add(r);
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
        // How many rows are shown per line group ("mostra altre" adds 5 at a
        // time); collapsing a group's tile resets its entry, so reopening it
        // starts back at the default 3 — local to this sheet.
        final shownCountByGroup = <String, int>{};
        return StatefulBuilder(
          builder: (ctx2, setModalState) {
            // Cap the height so the sheet never reaches the very top of the
            // screen, even fully expanded with every group showing all its
            // rows — matches the line picker's own max size.
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx2).size.height * 0.85,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              _cleanStopName(stop.name),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            tooltip: 'Chiudi',
                            onPressed: () => Navigator.of(ctx2).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (final entry in groups.entries)
                        Builder(
                          builder: (context) {
                            final shortName = entry.key;
                            // Collapsed-row eta and representative headsign,
                            // from the rows already in hand — no extra
                            // query, and consistent with the pill used in
                            // "Linee vicino a te". Different runs of the
                            // line can still terminate early (short-turns),
                            // so this is "the" destination only in the
                            // common case — each expanded row below shows
                            // its own headsign for the rare exception.
                            final futureRows = entry.value
                                .where(
                                  (r) => !_sortDepartureTime(
                                    r,
                                  ).isBefore(now.subtract(_pastTolerance)),
                                )
                                .toList();
                            final headsign = futureRows.isNotEmpty
                                ? (futureRows[0].trip?.headsign as String?)
                                      ?.trim()
                                : null;
                            final min1 = futureRows.isNotEmpty
                                ? _sortDepartureTime(
                                    futureRows[0],
                                  ).difference(now).inMinutes
                                : null;
                            final min2 = futureRows.length > 1
                                ? _sortDepartureTime(
                                    futureRows[1],
                                  ).difference(now).inMinutes
                                : null;
                            final stopEtaPhrase = _stopMenuEtaPhrase(
                              min1,
                              min2,
                            );
                            return ExpansionTile(
                              // Collapsing forgets how far this line was
                              // expanded, so reopening it starts back at 3 —
                              // "mostra altre" progress isn't meant to persist.
                              onExpansionChanged: (expanded) {
                                if (!expanded) {
                                  setModalState(() {
                                    shownCountByGroup.remove(entry.key);
                                  });
                                }
                              },
                              tilePadding: const EdgeInsets.only(
                                left: 8,
                                right: 4,
                              ),
                              leading: _buildRouteBadge(
                                entry.value.isNotEmpty
                                    ? entry.value.first.route
                                    : null,
                                shortName,
                                size: 32,
                                fontSize: 11,
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      headsign != null && headsign.isNotEmpty
                                          ? '$shortName → $headsign'
                                          : shortName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.route),
                                    iconSize: 20,
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    tooltip: 'Vedi linea sulla mappa',
                                    onPressed: () =>
                                        _viewLineFromStopMenu(ctx2, shortName),
                                  ),
                                ],
                              ),
                              subtitle: stopEtaPhrase.isEmpty
                                  ? null
                                  : Text(
                                      stopEtaPhrase,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                          ),
                                    ),
                              children: [
                                ...(() {
                                  final shown =
                                      shownCountByGroup[entry.key] ?? 3;
                                  return shown >= entry.value.length
                                      ? entry.value
                                      : _pickDisplayRows(
                                          entry.value,
                                          now,
                                          count: shown,
                                        );
                                }()).map<Widget>((row) {
                                  final isPast = _sortDepartureTime(
                                    row,
                                  ).isBefore(now.subtract(_pastTolerance));
                                  final tripId = row.stopTime.tripId;
                                  final hasVehicle = row.hasVehicle;
                                  final isRealtime = row.estimatedTime != null;
                                  final rowHeadsign =
                                      (row.trip?.headsign as String?)?.trim();
                                  return ListTile(
                                    dense: true,
                                    visualDensity: VisualDensity.compact,
                                    enabled: hasVehicle,
                                    // Time and "tra Xmin" stay fixed-width so
                                    // they're never the part that truncates;
                                    // the headsign — shown per-row since a
                                    // short-turn run can terminate earlier
                                    // than the group's usual destination —
                                    // is what gives way if space is tight.
                                    title: Row(
                                      children: [
                                        Text(
                                          isRealtime
                                              ? _formatClock(row.estimatedTime!)
                                              : _formatClock(row.scheduledTime),
                                          style: isPast
                                              ? const TextStyle(
                                                  color: Colors.grey,
                                                )
                                              : null,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          isPast
                                              ? 'Corsa passata'
                                              : _minutesUntilLabel(row, now),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: isPast
                                                    ? Colors.grey
                                                    : Theme.of(
                                                        context,
                                                      ).colorScheme.primary,
                                              ),
                                        ),
                                        if (rowHeadsign != null &&
                                            rowHeadsign.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              '→ $rowHeadsign',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: isPast
                                                        ? Colors.grey
                                                        : null,
                                                  ),
                                            ),
                                          ),
                                        ] else
                                          const Spacer(),
                                        Tooltip(
                                          message: isRealtime
                                              ? 'Orario stimato in tempo reale'
                                              : 'Orario da programma',
                                          child: Icon(
                                            isRealtime
                                                ? Icons.sensors
                                                : Icons.schedule,
                                            size: 14,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      ],
                                    ),
                                    onTap: !hasVehicle
                                        ? null
                                        : () async {
                                            final routeId =
                                                row.trip?.routeId ??
                                                row.route?.id ??
                                                row.trip?.routeId;
                                            // Highlight and select route variants
                                            _highlightedTripId = tripId;
                                            // try to capture shapeId for the trip so we can split the polyline
                                            try {
                                              _highlightedShapeId =
                                                  row.trip?.shapeId as String?;
                                            } catch (_) {
                                              _highlightedShapeId = null;
                                            }
                                            _highlightedTripPosition = LatLng(
                                              stop.lat,
                                              stop.lon,
                                            );
                                            if (routeId != null) {
                                              await _selectVariantsForRoute(
                                                routeId,
                                              );
                                            }
                                            setState(() {});

                                            final moved =
                                                await _moveMapToVehicleForTrip(
                                                  tripId,
                                                  routeId:
                                                      row.trip?.routeId
                                                          as String?,
                                                  startTime: row.tripStartTime,
                                                );
                                            if (moved) {
                                              // center is already updated by _moveMapToVehicleForTrip
                                              _highlightedTripPosition =
                                                  _currentCenter;
                                              if (ctx2.mounted) {
                                                Navigator.of(ctx2).pop();
                                              }
                                            }
                                          },
                                  );
                                }),
                                if ((shownCountByGroup[entry.key] ?? 3) <
                                    entry.value.length)
                                  TextButton(
                                    onPressed: () => setModalState(() {
                                      final current =
                                          shownCountByGroup[entry.key] ?? 3;
                                      shownCountByGroup[entry.key] = math.min(
                                        current + 5,
                                        entry.value.length,
                                      );
                                    }),
                                    child: const Text('Mostra altre corse'),
                                  ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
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

  // Recognizable landmarks worth flagging in a variant's direction label —
  // stations/hubs, metro stops, well-known neighborhoods/squares, and parks
  // in general — so "→ Lingotto" reads as more than an arbitrary place name
  // even to someone who doesn't already know Turin's stop names.
  static const List<String> _landmarkKeywords = [
    'STAZIONE',
    'AUTOSTAZIONE',
    'METRO',
    'LINGOTTO',
    'PARELLA',
    'PARRELLA',
    'POZZO STRADA',
    'PIAZZA VITTORIO',
    'SAN PAOLO',
    'CROCETTA',
    'SUPERGA',
    'SASSI',
    'SAN SALVARIO',
    'PARCO',
  ];

  bool _matchesLandmarkKeyword(List<String?> texts) {
    final combined = texts
        .where((t) => t != null && t.isNotEmpty)
        .join(' ')
        .toUpperCase();
    if (combined.isEmpty) return false;
    return _landmarkKeywords.any((kw) => combined.contains(kw));
  }

  // Prefer the trip's headsign (destination shown on the vehicle, e.g. "MARONCELLI")
  // over the route's long_name, which describes the whole line rather than this
  // specific direction/run.
  // "tra 3min" countdown for an upcoming row — replaces the headsign, which
  // is usually a terminus stop's own name and read as clutter once the row
  // is already grouped under its line.
  String _minutesUntilLabel(_DepartureRow row, DateTime now) {
    final target = row.estimatedTime ?? row.scheduledTime;
    final diff = target.difference(now).inMinutes;
    if (diff <= 0) return 'in arrivo';
    if (diff > 99) return '';
    return 'tra ${diff} min';
  }

  // Whether a variant is active on an arbitrary date — unlike RouteVariant's
  // own `activeToday`, which is baked in for "today" at load time, this can
  // answer for any date the user picks, reusing the same GTFS service
  // calendar logic (calendar.txt weekday pattern + calendar_dates.txt
  // exceptions) that already backs "active today".
  bool _isVariantActiveOn(RouteVariant v, DateTime date) {
    if (v.serviceId == null || v.serviceId!.isEmpty) return true;
    return _serviceCalendar?.isActive(v.serviceId!, date) ?? true;
  }

  // Whether a variant matches the picker's current date filter: always true
  // in "all" mode, RouteVariant.activeToday in "today" mode (cheap, already
  // computed), or a dynamic per-date check in "specific date" mode.
  bool _variantMatchesDateFilter(RouteVariant v) {
    final bool matchesDate;
    switch (_variantDateFilter) {
      case _VariantDateFilter.all:
        matchesDate = true;
        break;
      case _VariantDateFilter.today:
        matchesDate = v.activeToday;
        break;
      case _VariantDateFilter.specificDate:
        matchesDate = _isVariantActiveOn(v, _variantFilterDate);
        break;
    }
    if (!matchesDate) return false;
    if (_onlyRunningNow && _variantDateFilter == _VariantDateFilter.today) {
      return _variantRunningNow(v);
    }
    return true;
  }

  // Whether [v] has a trip scheduled at this very moment — unlike
  // activeToday (which only checks the service calendar), this also checks
  // the time of day, using the variant's precomputed first/last departure.
  // Handles after-midnight service (times >= 24:00) by also checking "now"
  // shifted forward a day.
  bool _variantRunningNow(RouteVariant v) {
    if (v.firstDepartureSecs == null || v.lastDepartureSecs == null) {
      return true;
    }
    final now = DateTime.now();
    final nowSecs = now.hour * 3600 + now.minute * 60 + now.second;
    if (nowSecs >= v.firstDepartureSecs! && nowSecs <= v.lastDepartureSecs!) {
      return true;
    }
    final shifted = nowSecs + 86400;
    return shifted >= v.firstDepartureSecs! && shifted <= v.lastDepartureSecs!;
  }

  // Removes any current selection that no longer matches the date filter —
  // called whenever the filter mode/date changes, so a selection made under
  // a looser filter (e.g. "tutte") doesn't linger invisible on the map once
  // the filter narrows.
  Future<void> _pruneSelectionsNotMatchingDateFilter() async {
    if (_variantDateFilter == _VariantDateFilter.all) return;
    final toRemove = _selectedVariantKeys.where((k) {
      final v = _variantsByKey[k];
      return v != null && !_variantMatchesDateFilter(v);
    }).toList();
    if (toRemove.isNotEmpty) {
      await _setVariantsSelected(toRemove, false);
    }
  }

  // Whether every variant currently matching the agency+date filters is
  // already selected — drives the "seleziona tutte" icon's highlighted state
  // (false if nothing matches, so it never looks "active" on an empty set).
  bool _allMatchingFilterSelected() {
    var foundAny = false;
    for (final entry in _variantsByKey.entries) {
      final v = entry.value;
      final route = _routeById(v.routeId);
      if (!_routeMatchesFilters(route)) continue;
      if (_variantDateFilter != _VariantDateFilter.all &&
          !_variantMatchesDateFilter(v)) {
        continue;
      }
      foundAny = true;
      if (!_selectedVariantKeys.contains(entry.key)) return false;
    }
    return foundAny;
  }

  // Selects every variant matching _activeRouteFilter (respecting the agency
  // dropdown), optionally restricted to variants matching the date filter.
  // Shared by the modal's "Tutte" button and the quick "all active lines" FAB.
  Future<void> _selectAllMatchingFilter({required bool onlyActive}) async {
    final keysToSelect = <String>{};
    for (final entry in _variantsByKey.entries) {
      final v = entry.value;
      final route = _routeById(v.routeId);
      if (!_routeMatchesFilters(route)) continue;
      if (onlyActive && !_variantMatchesDateFilter(v)) continue;
      keysToSelect.add(entry.key);
    }
    _selectedVariantKeys.addAll(keysToSelect);
    for (final k in keysToSelect) {
      final v = _variantsByKey[k];
      if (v != null) await _loadVariantShape(v);
    }
    // Selecting every line at once would flood the map with stop badges
    // and vehicle markers across the whole network — skip loading both by
    // default so the result stays legible; the user can turn either back
    // on from their own FABs if they want them.
    _showLiveVehicles = false;
    _selectedStopMarkers = [];
    if (mounted) setState(() {});
  }

  void _clearAllSelections() {
    _selectedVariantKeys.clear();
    _variantPointsMap.clear();
    _variantColors.clear();
    _selectedStopMarkers.clear();
    _realtimeSnapshot = GtfsRealtimeSnapshot.empty;
    if (mounted) setState(() {});
  }

  // Adds or removes a batch of variant keys (loading/unloading their shapes
  // and refreshing stops+realtime once for the whole batch instead of once
  // per key). Shared by the per-variant checkbox and the per-line "select
  // all active variants" checkbox in the picker.
  Future<void> _setVariantsSelected(Iterable<String> keys, bool select) async {
    if (select) {
      for (final k in keys) {
        _selectedVariantKeys.add(k);
        final v = _variantsByKey[k];
        if (v != null) await _loadVariantShape(v);
      }
    } else {
      for (final k in keys) {
        _selectedVariantKeys.remove(k);
        _variantPointsMap.remove(k);
        _variantColors.remove(k);
      }
      if (mounted) setState(() {});
    }
    await _loadStopsForSelectedVariants();
    _refreshRealtimeSnapshot();
  }

  Future<void> _openRouteSelector() async {
    if (!mounted) return;
    _routeSearchQuery = '';
    _searchExpanded = false;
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
                                  'Linee',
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
                              // Single "Filtri" button collapsing what used to
                              // be four separate icon controls (agenzia,
                              // notturne, in-servizio-ora, data) — a dot marks
                              // it when any of them differs from the default,
                              // since a wall of same-weight icons made it hard
                              // to tell at a glance what was actually active.
                              IconButton(
                                tooltip: 'Filtri',
                                icon: Badge(
                                  isLabelVisible:
                                      _activeRouteFilter != 'U' ||
                                      _onlyNightLines ||
                                      _onlyRunningNow ||
                                      _variantDateFilter !=
                                          _VariantDateFilter.today,
                                  smallSize: 8,
                                  child: const Icon(Icons.tune),
                                ),
                                onPressed: () =>
                                    _openLineFiltersSheet(setModalState),
                              ),
                              IconButton(
                                tooltip: _showLiveVehicles
                                    ? 'Nascondi mezzi in tempo reale'
                                    : 'Mostra mezzi in tempo reale',
                                // Filled background when active (the
                                // default) instead of just a tinted icon —
                                // this is the app's primary realtime
                                // feature, it should read as "on" at a
                                // glance, not blend in with the other
                                // toolbar icons.
                                icon: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _showLiveVehicles
                                        ? Theme.of(context).colorScheme.primary
                                        : null,
                                  ),
                                  child: Icon(
                                    Icons.sensors,
                                    color: _showLiveVehicles
                                        ? Theme.of(
                                            context,
                                          ).colorScheme.onPrimary
                                        : null,
                                  ),
                                ),
                                onPressed: () {
                                  _showLiveVehicles = !_showLiveVehicles;
                                  setState(() {});
                                  setModalState(() {});
                                },
                              ),
                              IconButton(
                                tooltip: 'Seleziona tutte le linee mostrate',
                                icon: Icon(
                                  Icons.playlist_add_check,
                                  color: _allMatchingFilterSelected()
                                      ? Theme.of(context).colorScheme.primary
                                      : null,
                                ),
                                onPressed: () async {
                                  await _selectAllMatchingFilter(
                                    onlyActive:
                                        _variantDateFilter !=
                                        _VariantDateFilter.all,
                                  );
                                  setModalState(() {});
                                },
                              ),
                              IconButton(
                                tooltip: 'Deseleziona tutte',
                                icon: Icon(
                                  Icons.playlist_remove,
                                  color: _selectedVariantKeys.isNotEmpty
                                      ? Theme.of(context).colorScheme.primary
                                      : null,
                                ),
                                onPressed: () {
                                  _clearAllSelections();
                                  setModalState(() {});
                                },
                              ),
                              if (!_searchExpanded)
                                IconButton(
                                  tooltip: 'Cerca linea',
                                  icon: const Icon(Icons.search),
                                  onPressed: () {
                                    _searchExpanded = true;
                                    setModalState(() {});
                                    // autofocus alone can miss on a field that
                                    // just entered the tree via setState; ask
                                    // explicitly once it's actually built so
                                    // the keyboard is ready with no extra tap.
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                          _routeSearchFocusNode.requestFocus();
                                        });
                                  },
                                ),
                            ],
                          ),
                          if (_searchExpanded) const SizedBox(height: 8),
                          if (_searchExpanded)
                            TextField(
                              focusNode: _routeSearchFocusNode,
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.search),
                                labelText: 'Cerca linea',
                                isDense: true,
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  icon: const Icon(Icons.close),
                                  tooltip: 'Chiudi ricerca',
                                  onPressed: () {
                                    _routeSearchQuery = '';
                                    _searchExpanded = false;
                                    setModalState(() {});
                                  },
                                ),
                              ),
                              onChanged: (v) {
                                _routeSearchQuery = v.trim().toLowerCase();
                                setModalState(() {});
                              },
                            ),
                          Builder(
                            builder: (context) {
                              final selectedChips = _selectedLineChips();
                              if (selectedChips.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: SizedBox(
                                  height: 44,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: selectedChips.length,
                                    separatorBuilder: (context, index) =>
                                        const SizedBox(width: 8),
                                    itemBuilder: (context, i) {
                                      final chip = selectedChips[i];
                                      return GestureDetector(
                                        onTap: () async {
                                          await _setVariantsSelected(
                                            chip.variantKeys,
                                            false,
                                          );
                                          setModalState(() {});
                                        },
                                        child: Tooltip(
                                          message:
                                              'Deseleziona linea ${chip.shortName}',
                                          child: CircleAvatar(
                                            radius: 20,
                                            backgroundColor: chip.color,
                                            child: Text(
                                              chip.shortName,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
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
                          // Pre-aggregate once so groups with nothing matching
                          // the current filters are skipped entirely instead
                          // of leaving gaps in the grid.
                          final allChipEntries = visibleGroups
                              .map(
                                (g) => (
                                  group: g,
                                  agList: _aggregatedVariantsForGroup(g),
                                ),
                              )
                              .where((e) => e.agList.isNotEmpty)
                              .toList();
                          // Metro first — it's the flagship line — then
                          // everything else in its existing numeric/alpha order.
                          final chipEntries = [
                            ...allChipEntries.where(
                              (e) => e.group.routes.any(_routeIsMetro),
                            ),
                            ...allChipEntries.where(
                              (e) => !e.group.routes.any(_routeIsMetro),
                            ),
                          ];
                          return GridView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.all(12),
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 76,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 0.8,
                                ),
                            itemCount: chipEntries.length,
                            itemBuilder: (context, index) {
                              final entry = chipEntries[index];
                              return _buildLineChip(
                                group: entry.group,
                                agList: entry.agList,
                                setModalState: setModalState,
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

  // Breaks [pts] into polyline pieces with a small gap every ~intervalMeters,
  // returning both the pieces (to draw as separate Polylines) and the point at
  // the center of each gap (where the line-number label goes). Keeps the
  // label and the visual break perfectly aligned since both come from the
  // same sampling pass.
  ({List<List<LatLng>> segments, List<LatLng> labelPoints})
  _splitPolylineForLabels(
    List<LatLng> pts, {
    double intervalMeters = 300.0,
    double gapMeters = 22.0,
  }) {
    final distance = Distance();
    final segments = <List<LatLng>>[];
    final labelPoints = <LatLng>[];
    if (pts.length < 2) return (segments: [pts], labelPoints: labelPoints);

    var current = <LatLng>[pts.first];
    var accumulated = 0.0;
    var nextLabelAt = intervalMeters;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final segLen = distance.as(LengthUnit.Meter, a, b);
      if (segLen <= 0) continue;
      while (nextLabelAt <= accumulated + segLen) {
        final tCenter = (nextLabelAt - accumulated) / segLen;
        final halfGapT = (gapMeters / 2) / segLen;
        final tStart = (tCenter - halfGapT).clamp(0.0, 1.0);
        final tEnd = (tCenter + halfGapT).clamp(0.0, 1.0);
        labelPoints.add(_lerpLatLng(a, b, tCenter));
        // Only cut a visible gap if the segment is long enough for one —
        // otherwise just leave the label sitting on the unbroken line.
        if (tEnd > tStart) {
          current.add(_lerpLatLng(a, b, tStart));
          if (current.length >= 2) segments.add(current);
          current = [_lerpLatLng(a, b, tEnd)];
        }
        nextLabelAt += intervalMeters;
      }
      current.add(b);
      accumulated += segLen;
    }
    if (current.length >= 2) segments.add(current);
    return (segments: segments, labelPoints: labelPoints);
  }

  LatLng _lerpLatLng(LatLng a, LatLng b, double t) {
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  // Small "just the number" marker for a line-label gap: colored to match the
  // route, with a white halo (stroked text behind the fill) for legibility
  // over any basemap tile color.
  Marker _buildRouteNumberLabelMarker(
    LatLng point,
    String number,
    Color color,
  ) {
    final width = (number.length * 8.0 + 8).clamp(20.0, 50.0);
    return Marker(
      width: width,
      height: 18,
      point: point,
      builder: (ctx) => IgnorePointer(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              number,
              maxLines: 1,
              overflow: TextOverflow.visible,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 3
                  ..color = Colors.white,
              ),
            ),
            Text(
              number,
              maxLines: 1,
              overflow: TextOverflow.visible,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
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

  // Picks up to [count] rows centered on "now": as many future ones as fit
  // first, backfilling with the closest past ones (not the day's earliest —
  // [rows] must already be chronologically sorted) if fewer than [count]
  // are still upcoming. Shared by the stop overview and next-departures panels.
  List<_DepartureRow> _pickDisplayRows(
    List<_DepartureRow> sortedRows,
    DateTime now, {
    int count = 3,
  }) {
    final future = <_DepartureRow>[];
    final past = <_DepartureRow>[];
    for (final row in sortedRows) {
      if (_sortDepartureTime(row).isBefore(now.subtract(_pastTolerance))) {
        past.add(row);
      } else {
        future.add(row);
      }
    }
    if (future.length >= count) return future.take(count).toList();
    final needed = count - future.length;
    final fromPast = past.length > needed
        ? past.sublist(past.length - needed)
        : past;
    return [...fromPast, ...future];
  }

  String _formatClock(DateTime dt) {
    final local = dt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  String _formatDateShort(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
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
  // Whether a live vehicle was matched for this trip (tripId, or route+
  // start_time fallback) — resolved once when the row is built, so the
  // widget-building code below doesn't need to re-scan the realtime
  // snapshot synchronously.
  final bool hasVehicle;
  final String? tripStartTime;

  const _DepartureRow({
    required this.stopTime,
    required this.trip,
    required this.route,
    required this.scheduledTime,
    required this.estimatedTime,
    required this.hasVehicle,
    required this.tripStartTime,
  });
}
