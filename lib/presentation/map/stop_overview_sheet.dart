import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:torino_transit/data/local/database.dart';
import 'package:torino_transit/presentation/map/departure_row.dart';

/// Builds the coloured circular badge for a line — owned by the map screen
/// (it knows route categories and colours), passed in so this sheet stays
/// free of that logic.
typedef RouteBadgeBuilder =
    Widget Function(
      dynamic route,
      String shortName, {
      double size,
      double fontSize,
    });

/// The stop menu: every line serving one stop, either grouped per line
/// (default) or merged into one chronological list. Presentation only — the
/// caller loads the departures and handles what tapping one does.
class StopOverviewSheet extends StatefulWidget {
  final Stop stop;

  /// Every departure at this stop, already sorted chronologically.
  final List<DepartureRow> rows;

  /// The same rows grouped by line short name, in display order.
  final Map<String, List<DepartureRow>> groups;

  /// Captured once when the sheet opens, so every countdown in it agrees.
  final DateTime now;

  final RouteBadgeBuilder routeBadgeBuilder;

  /// "Vedi linea sulla mappa" — selects the line's variants and closes.
  final void Function(BuildContext sheetContext, String shortName) onViewLine;

  /// Tapping a departure: pans the map to its live vehicle. Returns true if
  /// the map moved, in which case the sheet closes to reveal it.
  final Future<bool> Function(DepartureRow row) onDepartureTap;

  const StopOverviewSheet({
    super.key,
    required this.stop,
    required this.rows,
    required this.groups,
    required this.now,
    required this.routeBadgeBuilder,
    required this.onViewLine,
    required this.onDepartureTap,
  });

  @override
  State<StopOverviewSheet> createState() => _StopOverviewSheetState();
}

class _StopOverviewSheetState extends State<StopOverviewSheet> {
  /// How many rows are shown per line group ("mostra altre" adds 5 at a time);
  /// collapsing a group's tile resets its entry, so reopening it starts back
  /// at the default 3.
  final Map<String, int> _shownCountByGroup = {};

  /// "Per linea" (grouped, default) vs "Cronologico" (every departure from
  /// every line merged and sorted purely by time — mirrors how a real
  /// countdown display at the stop would read).
  bool _chronological = false;
  int _shownChronoCount = 15;

  @override
  Widget build(BuildContext context) {
    // Cap the height so the sheet never reaches the very top of the screen,
    // even fully expanded with every group showing all its rows — matches the
    // line picker's own max size.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context),
              const SizedBox(height: 8),
              _buildViewToggle(),
              const SizedBox(height: 8),
              if (_chronological)
                ..._buildChronologicalView()
              else
                ..._buildGroupedView(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final code = widget.stop.code;
    final title = code != null && code.isNotEmpty
        ? '${cleanStopName(widget.stop.name)} · $code'
        : cleanStopName(widget.stop.name);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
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
    return Row(
      children: [
        Expanded(
          child: ChoiceChip(
            label: const Text('Per linea'),
            selected: !_chronological,
            showCheckmark: false,
            onSelected: (_) => setState(() => _chronological = false),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ChoiceChip(
            label: const Text('Cronologico'),
            selected: _chronological,
            showCheckmark: false,
            onSelected: (_) => setState(() => _chronological = true),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildChronologicalView() {
    return [
      for (final row in widget.rows.take(_shownChronoCount))
        _buildDepartureTile(row, showLineBadge: true),
      if (_shownChronoCount < widget.rows.length)
        TextButton(
          onPressed: () => setState(() {
            _shownChronoCount = math.min(
              _shownChronoCount + 10,
              widget.rows.length,
            );
          }),
          child: const Text('Mostra altre corse'),
        ),
    ];
  }

  List<Widget> _buildGroupedView(BuildContext context) {
    return [
      for (final entry in widget.groups.entries)
        _buildLineGroup(context, entry.key, entry.value),
    ];
  }

  Widget _buildLineGroup(
    BuildContext context,
    String shortName,
    List<DepartureRow> groupRows,
  ) {
    // Collapsed-row eta and representative headsign, from the rows already in
    // hand — no extra query, and consistent with the pill used in "Linee
    // vicino a te". Different runs of the line can still terminate early
    // (short-turns), so this is "the" destination only in the common case —
    // each expanded row below shows its own headsign for the rare exception.
    final futureRows = groupRows.where((r) => !r.isPast(widget.now)).toList();
    final headsign = futureRows.isNotEmpty
        ? (futureRows[0].trip?.headsign as String?)?.trim()
        : null;
    final min1 = futureRows.isNotEmpty
        ? futureRows[0].effectiveTime.difference(widget.now).inMinutes
        : null;
    final min2 = futureRows.length > 1
        ? futureRows[1].effectiveTime.difference(widget.now).inMinutes
        : null;
    final etaPhrase = stopMenuEtaPhrase(min1, min2);
    final shown = _shownCountByGroup[shortName] ?? 3;

    return ExpansionTile(
      // Collapsing forgets how far this line was expanded, so reopening it
      // starts back at 3 — "mostra altre" progress isn't meant to persist.
      onExpansionChanged: (expanded) {
        if (!expanded) {
          setState(() => _shownCountByGroup.remove(shortName));
        }
      },
      tilePadding: const EdgeInsets.only(left: 8, right: 4),
      leading: widget.routeBadgeBuilder(
        groupRows.isNotEmpty ? groupRows.first.route : null,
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
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.route),
            iconSize: 20,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: 'Vedi linea sulla mappa',
            onPressed: () => widget.onViewLine(context, shortName),
          ),
        ],
      ),
      subtitle: etaPhrase.isEmpty
          ? null
          : Text(
              etaPhrase,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
      children: [
        ...(shown >= groupRows.length
                ? groupRows
                : pickDisplayRows(groupRows, widget.now, count: shown))
            .map<Widget>((row) => _buildDepartureTile(row)),
        if (shown < groupRows.length)
          TextButton(
            onPressed: () => setState(() {
              _shownCountByGroup[shortName] = math.min(
                shown + 5,
                groupRows.length,
              );
            }),
            child: const Text('Mostra altre corse'),
          ),
      ],
    );
  }

  /// A single departure row, shared by both views. [showLineBadge] adds a
  /// leading route badge, needed only in the chronological view where rows
  /// from different lines are interleaved.
  Widget _buildDepartureTile(DepartureRow row, {bool showLineBadge = false}) {
    final now = widget.now;
    final isPast = row.isPast(now);
    final isRealtime = row.estimatedTime != null;
    final rowHeadsign = (row.trip?.headsign as String?)?.trim();
    final shortName = (row.route?.shortName ?? row.trip?.routeId ?? 'linea')
        .toString();
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      enabled: row.hasVehicle,
      leading: showLineBadge
          ? widget.routeBadgeBuilder(
              row.route,
              shortName,
              size: 28,
              fontSize: 10,
            )
          : null,
      // Time and "tra Xmin" stay fixed-width so they're never the part that
      // truncates; the headsign — shown per-row since a short-turn run can
      // terminate earlier than the group's usual destination — is what gives
      // way if space is tight.
      title: Row(
        children: [
          Text(
            formatClock(row.effectiveTime),
            style: TextStyle(
              color: isPast ? Colors.grey : Colors.black,
              fontWeight: FontWeight.w600,
              fontSize: showLineBadge ? 16 : 14,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            isPast ? 'Corsa passata' : minutesUntilLabel(row, now),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: isPast
                  ? Colors.grey
                  : Theme.of(context).colorScheme.primary,
              fontSize: showLineBadge ? 13 : null,
            ),
          ),
          if (rowHeadsign != null && rowHeadsign.isNotEmpty) ...[
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '→ $rowHeadsign',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: isPast ? Colors.grey : null,
                  fontSize: showLineBadge ? 13 : null,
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
              isRealtime ? Icons.sensors : Icons.schedule,
              size: 14,
              color: Colors.grey,
            ),
          ),
        ],
      ),
      onTap: !row.hasVehicle
          ? null
          : () async {
              final moved = await widget.onDepartureTap(row);
              if (moved && mounted) {
                Navigator.of(context).pop();
              }
            },
    );
  }
}
