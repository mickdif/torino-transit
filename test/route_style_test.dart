import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torino_transit/presentation/map/route_style.dart';

class _FakeRoute {
  final int? routeType;
  final String? agencyId;
  final String? longName;
  const _FakeRoute({this.routeType, this.agencyId, this.longName});
}

void main() {
  group('routeIsTram / routeIsMetro', () {
    test('route_type 0 is tram, 1 is metro', () {
      final tram = _FakeRoute(routeType: 0);
      final metro = _FakeRoute(routeType: 1);
      expect(routeIsTram(tram), isTrue);
      expect(routeIsMetro(tram), isFalse);
      expect(routeIsMetro(metro), isTrue);
      expect(routeIsTram(metro), isFalse);
    });

    test('anything else, or a malformed route, is neither', () {
      final bus = _FakeRoute(routeType: 3);
      expect(routeIsTram(bus), isFalse);
      expect(routeIsMetro(bus), isFalse);
      expect(routeIsTram(null), isFalse);
      expect(routeIsMetro(null), isFalse);
    });
  });

  group('routeIsNight', () {
    test('flags routes whose long name starts with "notturna"', () {
      final night = _FakeRoute(
        longName: 'notturna, piazza Vittorio Veneto - via Cafasso',
      );
      expect(routeIsNight(night), isTrue);
    });

    test('is case-insensitive and trims leading whitespace', () {
      final night = _FakeRoute(longName: '  NOTTURNA extra');
      expect(routeIsNight(night), isTrue);
    });

    test('day routes are not flagged', () {
      final day = _FakeRoute(longName: 'via Roma - piazza Castello');
      expect(routeIsNight(day), isFalse);
      expect(routeIsNight(null), isFalse);
    });
  });

  group('colorForRoute', () {
    test('metro is always red, regardless of agency', () {
      expect(
        colorForRoute(_FakeRoute(routeType: 1, agencyId: 'U')),
        Colors.red,
      );
    });

    test('extraurbano (agency E) is orange', () {
      expect(colorForRoute(_FakeRoute(agencyId: 'E')), Colors.orange);
    });

    test('urban (agency U) tram is green, bus is blue', () {
      expect(
        colorForRoute(_FakeRoute(agencyId: 'U', routeType: 0)),
        Colors.green,
      );
      expect(
        colorForRoute(_FakeRoute(agencyId: 'U', routeType: 3)),
        Colors.blue,
      );
    });

    test('any other agency falls back to purple, missing route to blue', () {
      expect(colorForRoute(_FakeRoute(agencyId: 'X')), Colors.purple);
      expect(colorForRoute(null), Colors.blue);
    });
  });

  group('iconForRoute', () {
    test('picks a distinct icon per mode', () {
      expect(iconForRoute(_FakeRoute(routeType: 1)), Icons.subway);
      expect(iconForRoute(_FakeRoute(routeType: 0)), Icons.tram);
      expect(iconForRoute(_FakeRoute(routeType: 3)), Icons.directions_bus);
      expect(iconForRoute(null), Icons.directions_bus);
    });
  });

  group('metroStationLabel', () {
    test('drops the "Metro" word and prefixes the line', () {
      expect(metroStationLabel('METRO FERMI'), 'M1 - FERMI');
    });

    test('is case-insensitive on the prefix', () {
      expect(metroStationLabel('metro Porta Nuova'), 'M1 - Porta Nuova');
    });
  });
}
