import 'package:flutter/material.dart';
import 'package:torino_transit/presentation/map/route_variant.dart';

/// Consolidated filters sheet for the line picker — agency, night lines,
/// running-now and date — previously four separate toolbar icons.
/// Presentation only: every change is reported back through a callback,
/// and the caller (which owns the actual filter state) decides what to do
/// with it, including any pruning of selections that no longer match.
class LineFiltersSheet extends StatefulWidget {
  final String activeAgencyFilter;
  final bool onlyNightLines;
  final bool onlyRunningNow;
  final VariantDateFilter variantDateFilter;
  final DateTime variantFilterDate;

  final List<String> orderedAgencyIds;
  final String Function(String agencyId) agencyLabel;
  final String Function(DateTime date) formatDateShort;

  final void Function(String agencyId) onAgencyChanged;
  final void Function(bool value) onNightLinesToggled;
  final Future<void> Function(bool value) onRunningNowToggled;
  final Future<void> Function(VariantDateFilter filter, DateTime? date)
  onDateFilterChanged;

  const LineFiltersSheet({
    super.key,
    required this.activeAgencyFilter,
    required this.onlyNightLines,
    required this.onlyRunningNow,
    required this.variantDateFilter,
    required this.variantFilterDate,
    required this.orderedAgencyIds,
    required this.agencyLabel,
    required this.formatDateShort,
    required this.onAgencyChanged,
    required this.onNightLinesToggled,
    required this.onRunningNowToggled,
    required this.onDateFilterChanged,
  });

  @override
  State<LineFiltersSheet> createState() => _LineFiltersSheetState();
}

class _LineFiltersSheetState extends State<LineFiltersSheet> {
  late String _activeAgencyFilter = widget.activeAgencyFilter;
  late bool _onlyNightLines = widget.onlyNightLines;
  late bool _onlyRunningNow = widget.onlyRunningNow;
  late VariantDateFilter _variantDateFilter = widget.variantDateFilter;
  late DateTime _variantFilterDate = widget.variantFilterDate;

  @override
  Widget build(BuildContext context) {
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
            // Agency: built from assets/gtfs/agency.txt so it reflects the
            // feed's real agencies (urbano/extraurbano/ferroviario/
            // turistici) instead of a hardcoded split.
            DropdownButtonFormField<String>(
              initialValue: _activeAgencyFilter,
              decoration: const InputDecoration(
                labelText: 'Agenzia',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem(value: 'ALL', child: Text('Tutte')),
                for (final id in widget.orderedAgencyIds)
                  DropdownMenuItem(
                    value: id,
                    child: Text(widget.agencyLabel(id)),
                  ),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _activeAgencyFilter = v);
                widget.onAgencyChanged(v);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Solo linee notturne'),
              value: _onlyNightLines,
              onChanged: (v) {
                setState(() => _onlyNightLines = v);
                widget.onNightLinesToggled(v);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Solo linee in servizio ora'),
              subtitle: _variantDateFilter != VariantDateFilter.today
                  ? const Text('Disponibile solo col filtro "Attive oggi"')
                  : null,
              value: _onlyRunningNow,
              onChanged: _variantDateFilter != VariantDateFilter.today
                  ? null
                  : (v) async {
                      setState(() => _onlyRunningNow = v);
                      await widget.onRunningNowToggled(v);
                    },
            ),
            const SizedBox(height: 12),
            Text('Data', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Attive oggi'),
                  selected: _variantDateFilter == VariantDateFilter.today,
                  onSelected: (_) async {
                    setState(
                      () => _variantDateFilter = VariantDateFilter.today,
                    );
                    await widget.onDateFilterChanged(
                      VariantDateFilter.today,
                      null,
                    );
                  },
                ),
                ChoiceChip(
                  label: const Text('Tutte le varianti'),
                  selected: _variantDateFilter == VariantDateFilter.all,
                  onSelected: (_) async {
                    setState(() => _variantDateFilter = VariantDateFilter.all);
                    await widget.onDateFilterChanged(
                      VariantDateFilter.all,
                      null,
                    );
                  },
                ),
                ChoiceChip(
                  label: Text(
                    _variantDateFilter == VariantDateFilter.specificDate
                        ? widget.formatDateShort(_variantFilterDate)
                        : 'Scegli data...',
                  ),
                  selected:
                      _variantDateFilter == VariantDateFilter.specificDate,
                  onSelected: (_) async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _variantFilterDate,
                      firstDate: DateTime(now.year - 1),
                      lastDate: DateTime(now.year + 1),
                    );
                    if (picked == null) return;
                    setState(() {
                      _variantFilterDate = picked;
                      _variantDateFilter = VariantDateFilter.specificDate;
                    });
                    await widget.onDateFilterChanged(
                      VariantDateFilter.specificDate,
                      picked,
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
