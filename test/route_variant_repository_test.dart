import 'package:flutter_test/flutter_test.dart';
import 'package:torino_transit/data/gtfs/route_variant_repository.dart';

void main() {
  group('friendlyServiceLabel', () {
    test(
      'recognizes festivo/sabato/feriale substrings, English or Italian',
      () {
        expect(friendlyServiceLabel('festivo'), 'festivo');
        expect(friendlyServiceLabel('sunday-service'), 'festivo');
        expect(friendlyServiceLabel('domenica'), 'festivo');
        expect(friendlyServiceLabel('holiday'), 'festivo');
        expect(friendlyServiceLabel('saturday'), 'sabato');
        expect(friendlyServiceLabel('sabato'), 'sabato');
        expect(friendlyServiceLabel('weekday'), 'feriale');
        expect(friendlyServiceLabel('feriale'), 'feriale');
        expect(friendlyServiceLabel('lavorativo'), 'feriale');
      },
    );

    test('falls back to the raw id when nothing matches', () {
      expect(friendlyServiceLabel('XYZ123'), 'XYZ123');
    });

    test('empty or null id returns "default"', () {
      expect(friendlyServiceLabel(''), 'default');
      expect(friendlyServiceLabel(null), 'default');
    });
  });

  group('matchesLandmarkKeyword', () {
    test('flags known landmark keywords, case-insensitively', () {
      expect(matchesLandmarkKeyword(['Stazione Porta Nuova']), isTrue);
      expect(matchesLandmarkKeyword(['lingotto']), isTrue);
      expect(
        matchesLandmarkKeyword([null, 'via Roma, PARCO del Valentino']),
        isTrue,
      );
    });

    test('is false for text with no landmark keyword', () {
      expect(matchesLandmarkKeyword(['via Roma 12']), isFalse);
    });

    test('is false for all-null or all-empty input', () {
      expect(matchesLandmarkKeyword([null, null]), isFalse);
      expect(matchesLandmarkKeyword([]), isFalse);
      expect(matchesLandmarkKeyword(['']), isFalse);
    });
  });
}
