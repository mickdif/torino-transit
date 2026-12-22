import 'package:flutter_test/flutter_test.dart';
import 'package:torino_transit/data/local/database.dart';
import 'package:torino_transit/presentation/map/departure_row.dart';

StopTime stopTime({
  String tripId = 'T1',
  String arrivalTime = '12:00:00',
  String departureTime = '12:00:00',
  String stopId = 'S1',
  int stopSequence = 1,
}) => StopTime(
  tripId: tripId,
  arrivalTime: arrivalTime,
  departureTime: departureTime,
  stopId: stopId,
  stopSequence: stopSequence,
);

DepartureRow rowAt(
  DateTime time, {
  DateTime? estimatedTime,
  bool hasVehicle = false,
}) => DepartureRow(
  stopTime: stopTime(),
  trip: null,
  route: null,
  scheduledTime: time,
  estimatedTime: estimatedTime,
  hasVehicle: hasVehicle,
  tripStartTime: null,
);

void main() {
  group('DepartureRow', () {
    test('effectiveTime prefers the realtime estimate over the schedule', () {
      final scheduled = DateTime(2026, 8, 14, 12, 40);
      final estimated = DateTime(2026, 8, 14, 12, 43);
      final row = rowAt(scheduled, estimatedTime: estimated);
      expect(row.effectiveTime, estimated);
    });

    test('isPast respects the past-tolerance grace window', () {
      final now = DateTime(2026, 8, 14, 12, 30);
      final justMissed = rowAt(now.subtract(const Duration(minutes: 2)));
      final longGone = rowAt(now.subtract(const Duration(minutes: 10)));
      expect(justMissed.isPast(now), isFalse);
      expect(longGone.isPast(now), isTrue);
    });
  });

  group('pickDisplayRows', () {
    final now = DateTime(2026, 8, 14, 12, 30);

    test('takes the next N future rows when there are enough', () {
      final rows = [
        rowAt(now.add(const Duration(minutes: 2))),
        rowAt(now.add(const Duration(minutes: 5))),
        rowAt(now.add(const Duration(minutes: 8))),
        rowAt(now.add(const Duration(minutes: 11))),
      ];
      final picked = pickDisplayRows(rows, now, count: 3);
      expect(picked.length, 3);
      expect(picked.every((r) => !r.isPast(now)), isTrue);
    });

    test('backfills with the closest past rows when short on future ones', () {
      final farPast = rowAt(now.subtract(const Duration(hours: 2)));
      final closePast = rowAt(now.subtract(const Duration(minutes: 20)));
      final future = rowAt(now.add(const Duration(minutes: 5)));
      final picked = pickDisplayRows(
        [farPast, closePast, future],
        now,
        count: 2,
      );
      // Backfill takes from the end of the past list (closest to now), not the
      // day's earliest.
      expect(picked, [closePast, future]);
    });
  });

  group('minutesUntilLabel', () {
    final now = DateTime(2026, 8, 14, 12, 30);

    test('counts down in minutes', () {
      final row = rowAt(now.add(const Duration(minutes: 7)));
      expect(minutesUntilLabel(row, now), 'tra 7 min');
    });

    test('reads "in arrivo" once the countdown reaches zero', () {
      final row = rowAt(now);
      expect(minutesUntilLabel(row, now), 'in arrivo');
    });

    test('is empty beyond 99 minutes out', () {
      final row = rowAt(now.add(const Duration(minutes: 150)));
      expect(minutesUntilLabel(row, now), '');
    });
  });

  group('stopMenuEtaPhrase', () {
    test('combines the next two departures', () {
      expect(stopMenuEtaPhrase(4, 12), 'tra 4 min e 12 min');
    });

    test('flags the last departure of the day', () {
      expect(stopMenuEtaPhrase(4, null), 'tra 4 min - ultima corsa');
    });

    test('drops a second departure that is too far out to be useful', () {
      expect(stopMenuEtaPhrase(4, 150), 'tra 4 min');
    });

    test('reports no scheduled service', () {
      expect(stopMenuEtaPhrase(null, null), 'nessuna corsa in programma');
    });
  });

  group('cleanStopName', () {
    test('strips the "Fermata <code> - " boilerplate prefix', () {
      expect(
        cleanStopName('Fermata 1073 - CASTELLO DI MIRAFIORI'),
        'CASTELLO DI MIRAFIORI',
      );
    });

    test('leaves names without the prefix untouched', () {
      expect(cleanStopName('CASTELLO'), 'CASTELLO');
    });
  });
}
