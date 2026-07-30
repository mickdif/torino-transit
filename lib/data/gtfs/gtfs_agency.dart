import 'package:csv/csv.dart';
import 'package:flutter/services.dart';

/// Loads GTFS agency.txt into a simple {agency_id: agency_name} map, used to
/// drive the urban/extraurban/etc. route filter with the feed's real agencies
/// instead of a hardcoded U/E/"other" split.
Future<Map<String, String>> loadGtfsAgencyNames({
  String assetPath = 'assets/gtfs/agency.txt',
}) async {
  final raw = await rootBundle.loadString(assetPath);
  final rows = const CsvToListConverter(eol: '\n').convert(raw);
  final names = <String, String>{};
  for (final row in rows.skip(1)) {
    if (row.isEmpty) continue;
    final id = row[0].toString();
    if (id.isEmpty) continue;
    names[id] = row.length > 1 ? row[1].toString() : id;
  }
  return names;
}
