import 'dart:convert';

import 'package:http/http.dart' as http;

// Client for "Muoversi a Torino" (5T S.r.l. / Città di Torino)'s public
// OpenTripPlanner GraphQL endpoint — an evaluation alternative to combining
// GTFS static + GTFS-RT ourselves (see lib/data/realtime/). OTP already
// reconciles the static schedule with GTT's realtime feed server-side, so
// each stop query returns pre-matched departures with an explicit
// realtime/scheduled flag, at a fraction of the size and complexity of
// fetching and locally matching the whole-city GTFS-RT feeds.
//
// Endpoint and query shape discovered via the open-source project GTTTools
// (https://github.com/ornato-t/GTTTools, GPL-3.0), which calls the same
// query from its own backend. Undocumented for third-party use — no
// published rate limits or stability guarantees, so treat failures as
// routine and never assume it as the only source of schedule data.

class MatoStopArrival {
  /// GTFS route_id in our own static schedule's format, e.g. "33U".
  final String routeId;
  final String routeShortName;
  final String headsign;
  final DateTime departureTime;
  final bool isRealtime;
  final bool wheelchairAccessible;

  /// One of OTP's OccupancyStatus enum values (e.g. "EMPTY",
  /// "MANY_SEATS_AVAILABLE", "FULL"), or "NO_INFORMATION" when GTT reports
  /// nothing for this trip.
  final String occupancyStatus;

  const MatoStopArrival({
    required this.routeId,
    required this.routeShortName,
    required this.headsign,
    required this.departureTime,
    required this.isRealtime,
    required this.wheelchairAccessible,
    required this.occupancyStatus,
  });
}

class MatoArrivalsService {
  static final Uri defaultEndpoint = Uri.parse(
    'https://plan.muoversiatorino.it/otp/routers/mato/index/graphql',
  );

  static const _query = r'''
    query StopArrivals($id: String!, $startTime: Long!, $timeRange: Int!, $numberOfDepartures: Int!) {
      stop(id: $id) {
        stoptimesWithoutPatterns(
          startTime: $startTime
          timeRange: $timeRange
          numberOfDepartures: $numberOfDepartures
          omitCanceled: true
        ) {
          serviceDay
          realtimeDeparture
          realtime
          trip {
            tripHeadsign
            wheelchairAccessible
            occupancyStatus
            pattern { route { gtfsId shortName } }
          }
        }
      }
    }
  ''';

  final Uri endpoint;
  final Duration timeout;
  final http.Client _client;

  MatoArrivalsService({
    Uri? endpoint,
    this.timeout = const Duration(seconds: 15),
    http.Client? client,
  }) : endpoint = endpoint ?? defaultEndpoint,
       _client = client ?? http.Client();

  /// Departures for a stop identified by its GTFS stop_code (the "palina"
  /// number printed on the physical sign, e.g. 867 for MARSIGLI) — not our
  /// internal stop id. Sorted by time.
  Future<List<MatoStopArrival>> fetchStopArrivals(
    String stopCode, {
    Duration timeRange = const Duration(hours: 1),
    int numberOfDepartures = 20,
  }) async {
    final now = DateTime.now();
    final response = await _client
        .post(
          endpoint,
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'query': _query,
            'variables': {
              'id': 'gtt:$stopCode',
              'startTime': now.millisecondsSinceEpoch ~/ 1000,
              'timeRange': timeRange.inSeconds,
              'numberOfDepartures': numberOfDepartures,
            },
          }),
        )
        .timeout(timeout);

    if (response.statusCode != 200) {
      throw http.ClientException(
        'MATO GraphQL HTTP ${response.statusCode}',
        endpoint,
      );
    }
    return parseStopArrivalsResponse(response.body);
  }

  void close() => _client.close();
}

final _routeIdPattern = RegExp(r'^gtt:(.+)$');

/// Parses a raw MATO GraphQL response body into arrivals, sorted by time.
/// Pure function of the response text — split out from the network call so
/// it can be unit-tested against a fixed payload, without a live server.
List<MatoStopArrival> parseStopArrivalsResponse(String body) {
  final json = jsonDecode(body) as Map<String, dynamic>;
  final stop = json['data']?['stop'] as Map<String, dynamic>?;
  if (stop == null) return const [];
  final stoptimes =
      stop['stoptimesWithoutPatterns'] as List<dynamic>? ?? const [];

  final arrivals = <MatoStopArrival>[];
  for (final raw in stoptimes) {
    final st = raw as Map<String, dynamic>;
    final trip = st['trip'] as Map<String, dynamic>;
    final route =
        (trip['pattern'] as Map<String, dynamic>)['route']
            as Map<String, dynamic>;
    final gtfsId = route['gtfsId'] as String;
    final match = _routeIdPattern.firstMatch(gtfsId);
    final serviceDay = st['serviceDay'] as int;
    final realtimeDeparture = st['realtimeDeparture'] as int;
    arrivals.add(
      MatoStopArrival(
        routeId: match != null ? match.group(1)! : gtfsId,
        routeShortName: route['shortName'] as String,
        headsign: (trip['tripHeadsign'] as String?) ?? '',
        departureTime: DateTime.fromMillisecondsSinceEpoch(
          (serviceDay + realtimeDeparture) * 1000,
        ),
        isRealtime: (st['realtime'] as bool?) ?? false,
        wheelchairAccessible: trip['wheelchairAccessible'] == 'POSSIBLE',
        occupancyStatus:
            (trip['occupancyStatus'] as String?) ?? 'NO_INFORMATION',
      ),
    );
  }
  arrivals.sort((a, b) => a.departureTime.compareTo(b.departureTime));
  return arrivals;
}
