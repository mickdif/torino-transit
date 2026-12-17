import 'package:flutter_test/flutter_test.dart';
import 'package:torino_transit/data/gtfs/gtfs_time.dart';

void main() {
  group('parseGtfsTime', () {
    test('parses a normal time', () {
      expect(parseGtfsTime('08:05:30'), 8 * 3600 + 5 * 60 + 30);
    });

    test('parses after-midnight extended hours', () {
      expect(parseGtfsTime('25:15:00'), 25 * 3600 + 15 * 60);
    });

    test('returns 0 for malformed input', () {
      expect(parseGtfsTime('not-a-time'), 0);
      expect(parseGtfsTime(''), 0);
    });
  });

  group('dateTimeFromGtfsSeconds', () {
    test('keeps a still-upcoming time on the base date', () {
      final base = DateTime(2026, 3, 5);
      final now = DateTime(2026, 3, 5, 10, 0);
      final result = dateTimeFromGtfsSeconds(
        base,
        12 * 3600, // 12:00:00
        now: now,
      );
      expect(result, DateTime(2026, 3, 5, 12, 0));
    });

    test('rolls a strictly-past time to the next day', () {
      final base = DateTime(2026, 3, 5);
      final now = DateTime(2026, 3, 5, 14, 0);
      final result = dateTimeFromGtfsSeconds(
        base,
        8 * 3600, // 08:00:00 — well before "now"
        now: now,
      );
      expect(result, DateTime(2026, 3, 6, 8, 0));
    });

    test('keeps a departure within pastTolerance as still current', () {
      final base = DateTime(2026, 3, 5);
      final now = DateTime(2026, 3, 5, 10, 3);
      final result = dateTimeFromGtfsSeconds(
        base,
        10 * 3600, // 10:00:00 — 3 minutes ago
        now: now,
        pastTolerance: const Duration(minutes: 5),
      );
      expect(result, DateTime(2026, 3, 5, 10, 0));
    });
  });
}
