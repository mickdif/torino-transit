import 'package:flutter/material.dart';
import 'package:torino_transit/presentation/map/route_variant.dart';

/// One (line, nearby stop) pair actually running right now — see
/// _showNearbyLines in the map screen for how these are gathered.
typedef NearbyLineEntry = ({
  RouteGroup group,
  String stopId,
  String stopName,
  double dist,
  Set<String> keys,
  int? nextMinutes,
  int? nextMinutes2,
  String? headsign,
});

/// "Linee vicino a te": every line running near the user right now, either
/// grouped per line (closest stop each) or per stop (every line serving it).
/// Presentation only — the caller has already done the geo/schedule query.
class NearbyLinesSheet extends StatefulWidget {
  /// One row per line, its closest nearby stop, sorted by distance.
  final List<NearbyLineEntry> lineRows;

  /// Every entry grouped under its stop id, for the "per fermata" view.
  final Map<String, List<NearbyLineEntry>> byStop;

  /// Stop ids in the order they should appear in the "per fermata" view
  /// (sorted by distance).
  final List<String> stopIdsOrdered;
  final Map<String, String> stopNameById;
  final Map<String, (double, double)> stopLatLonById;
  final Map<String, double> distByStopId;

  final Widget Function(
    dynamic route,
    String shortName, {
    double size,
    double fontSize,
  })
  routeBadgeBuilder;
  final Widget Function(BuildContext context, int? minutes, int? minutes2)
  etaPillBuilder;

  /// Tapping a line row, or "mostra tutte sulla mappa": selects these
  /// variants and closes the sheet.
  final Future<void> Function(Set<String> keys) onSelectVariants;

  /// "Vedi fermata": pans the map there, opens its stop menu, and closes
  /// this sheet.
  final void Function(String stopId, double lat, double lon) onGoToStop;

  const NearbyLinesSheet({
    super.key,
    required this.lineRows,
    required this.byStop,
    required this.stopIdsOrdered,
    required this.stopNameById,
    required this.stopLatLonById,
    required this.distByStopId,
    required this.routeBadgeBuilder,
    required this.etaPillBuilder,
    required this.onSelectVariants,
    required this.onGoToStop,
  });

  @override
  State<NearbyLinesSheet> createState() => _NearbyLinesSheetState();
}

class _NearbyLinesSheetState extends State<NearbyLinesSheet> {
  // Toggle between "per linea" (one row per line) and "per fermata" (each
  // nearby stop with the lines that serve it).
  bool _byStopView = false;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context),
            const SizedBox(height: 4),
            _buildViewToggle(),
            const SizedBox(height: 4),
            Flexible(
              child: SingleChildScrollView(
                child: _byStopView
                    ? _buildByStopView(context)
                    : _buildByLineView(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Linee vicino a te',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        IconButton(
          icon: const Icon(Icons.route),
          tooltip: 'Mostra tutte sulla mappa',
          onPressed: () async {
            final allKeys = <String>{
              for (final entry in widget.lineRows) ...entry.keys,
            };
            Navigator.of(context).pop();
            await widget.onSelectVariants(allKeys);
          },
        ),
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Chiudi',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _buildViewToggle() {
    return Align(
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
        selected: {_byStopView},
        onSelectionChanged: (selected) {
          setState(() => _byStopView = selected.first);
        },
      ),
    );
  }

  Widget _buildByLineView() {
    return Column(
      children: widget.lineRows.map((e) => _buildLineTile(e)).toList(),
    );
  }

  Widget _buildByStopView(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widget.stopIdsOrdered
          .expand(
            (stopId) => [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${widget.stopNameById[stopId] ?? stopId} · '
                        '${(widget.distByStopId[stopId] ?? 0).round()}m',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    // One "vedi fermata" per stop group instead of repeating
                    // it on every line under it.
                    IconButton(
                      icon: const Icon(Icons.location_on_outlined),
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      tooltip: 'Vedi fermata',
                      onPressed: widget.stopLatLonById[stopId] == null
                          ? null
                          : () {
                              final latLon = widget.stopLatLonById[stopId]!;
                              Navigator.of(context).pop();
                              widget.onGoToStop(stopId, latLon.$1, latLon.$2);
                            },
                    ),
                  ],
                ),
              ),
              ...widget.byStop[stopId]!.map(
                (e) => _buildLineTile(e, showStopName: false),
              ),
              const Divider(height: 8),
            ],
          )
          .toList(),
    );
  }

  // "13 → Rivoli" — the eta lives in its own pill (below) instead of inline
  // here, so it's never the part that gets ellipsized when a headsign is
  // long. Tapping the row already selects+draws this line's currently
  // running variants, which covers "vedi linea" for the common case — no
  // separate button needed. "Vedi fermata" stays as a button only in the
  // per-linea view, where each row has its own distinct stop; in per-fermata
  // it's already on the group's header, once per stop.
  Widget _buildLineTile(NearbyLineEntry entry, {bool showStopName = true}) {
    final g = entry.group;
    final mainLine = entry.headsign != null && entry.headsign!.isNotEmpty
        ? '${g.shortName} → ${entry.headsign}'
        : g.shortName;
    const compactIconConstraints = BoxConstraints(minWidth: 32, minHeight: 32);
    final stopLatLon = widget.stopLatLonById[entry.stopId];
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.only(left: 8),
      minLeadingWidth: 0,
      leading: widget.routeBadgeBuilder(
        g.routes.isNotEmpty ? g.routes.first : null,
        g.shortName,
        size: 30,
        fontSize: 11,
      ),
      title: Text(mainLine, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: showStopName
          ? Text(
              '${entry.stopName} · ${entry.dist.round()}m',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          widget.etaPillBuilder(context, entry.nextMinutes, entry.nextMinutes2),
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
                      Navigator.of(context).pop();
                      widget.onGoToStop(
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
        Navigator.of(context).pop();
        await widget.onSelectVariants(entry.keys);
      },
    );
  }
}
