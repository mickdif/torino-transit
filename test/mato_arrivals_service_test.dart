import 'package:flutter_test/flutter_test.dart';
import 'package:torino_transit/data/mato/mato_arrivals_service.dart';

// Fixture captured live from the MATO GraphQL endpoint for stop 867
// (MARSIGLI) on 2026-08-17, ~11:00 local time.
const _liveFixture = '''
{"data":{"stop":{"name":"MARSIGLI","stoptimesWithoutPatterns":[
{"serviceDay":1786917600,"realtimeDeparture":40932,"realtime":true,
 "trip":{"tripHeadsign":"VAL SALICE, PIAZZALE ADUA","wheelchairAccessible":"POSSIBLE",
 "occupancyStatus":"EMPTY","pattern":{"route":{"gtfsId":"gtt:33U","shortName":"33"}}}},
{"serviceDay":1786917600,"realtimeDeparture":41892,"realtime":false,
 "trip":{"tripHeadsign":"OSPEDALI, VIA VENTIMIGLIA","wheelchairAccessible":"NO_INFORMATION",
 "occupancyStatus":"NO_INFORMATION","pattern":{"route":{"gtfsId":"gtt:42U","shortName":"42"}}}}
]}}}
''';

void main() {
  group('parseStopArrivalsResponse', () {
    test('parses arrivals with route id stripped of the gtt: prefix', () {
      final arrivals = parseStopArrivalsResponse(_liveFixture);
      expect(arrivals, hasLength(2));

      final line33 = arrivals[0];
      expect(line33.routeId, '33U');
      expect(line33.routeShortName, '33');
      expect(line33.headsign, 'VAL SALICE, PIAZZALE ADUA');
      expect(line33.isRealtime, isTrue);
      expect(line33.wheelchairAccessible, isTrue);
      expect(line33.occupancyStatus, 'EMPTY');
      // serviceDay (1786917600) + realtimeDeparture (40932s) in seconds.
      expect(
        line33.departureTime,
        DateTime.fromMillisecondsSinceEpoch((1786917600 + 40932) * 1000),
      );
    });

    test('marks scheduled-only departures as not realtime', () {
      final arrivals = parseStopArrivalsResponse(_liveFixture);
      final line42 = arrivals[1];
      expect(line42.routeId, '42U');
      expect(line42.isRealtime, isFalse);
      expect(line42.wheelchairAccessible, isFalse);
      expect(line42.occupancyStatus, 'NO_INFORMATION');
    });

    test('sorts arrivals by departure time', () {
      final arrivals = parseStopArrivalsResponse(_liveFixture);
      for (var i = 1; i < arrivals.length; i++) {
        expect(
          arrivals[i].departureTime.isBefore(arrivals[i - 1].departureTime),
          isFalse,
        );
      }
    });

    test('returns an empty list when the stop is not found', () {
      final arrivals = parseStopArrivalsResponse('{"data":{"stop":null}}');
      expect(arrivals, isEmpty);
    });

    test('returns an empty list when stoptimes are absent', () {
      final arrivals = parseStopArrivalsResponse(
        '{"data":{"stop":{"name":"MARSIGLI"}}}',
      );
      expect(arrivals, isEmpty);
    });
  });
}
