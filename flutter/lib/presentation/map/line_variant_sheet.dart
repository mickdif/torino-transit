import 'package:flutter/material.dart';
import 'package:torino_transit/presentation/map/route_variant.dart';

/// Small sheet listing a single line's variants (directions/capolinea) for
/// manual per-direction selection — reached via long-press on its chip in
/// the line picker, since the chip's tap already covers the common "select
/// the whole line" case.
///
/// [agList] entries are the aggregated-variant maps built by
/// `_aggregatedVariantsForGroup` in the map screen: `label` (String),
/// `isLandmark` (bool?), and `variantKeys` (`Set<String>`).
class LineVariantSheet extends StatefulWidget {
  final RouteGroup group;
  final List<Map<String, dynamic>> agList;

  /// Which variant keys are selected when the sheet opens.
  final Set<String> initialSelectedKeys;

  /// Applies the toggle to the real selection (and reloads shapes for newly
  /// selected variants) — the sheet's own checkboxes update optimistically,
  /// independent of when this future resolves.
  final Future<void> Function(List<String> variantKeys, bool selected) onToggle;

  const LineVariantSheet({
    super.key,
    required this.group,
    required this.agList,
    required this.initialSelectedKeys,
    required this.onToggle,
  });

  @override
  State<LineVariantSheet> createState() => _LineVariantSheetState();
}

class _LineVariantSheetState extends State<LineVariantSheet> {
  late final Set<String> _selectedKeys = {...widget.initialSelectedKeys};

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      // Same 85%-of-screen cap as the stop menus, so a line with many
      // variants scrolls internally instead of reaching the top.
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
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
                      widget.group.longName != null
                          ? '${widget.group.shortName} - ${widget.group.longName}'
                          : widget.group.shortName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: widget.agList.map((entry) {
                      final label = entry['label'] as String;
                      final isLandmark = entry['isLandmark'] as bool? ?? false;
                      final variantKeys = (entry['variantKeys'] as Set<String>)
                          .toList();
                      final isSelected = variantKeys.any(
                        _selectedKeys.contains,
                      );
                      return CheckboxListTile(
                        value: isSelected,
                        onChanged: (val) async {
                          final selected = val == true;
                          setState(() {
                            if (selected) {
                              _selectedKeys.addAll(variantKeys);
                            } else {
                              _selectedKeys.removeAll(variantKeys);
                            }
                          });
                          await widget.onToggle(variantKeys, selected);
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
  }
}
