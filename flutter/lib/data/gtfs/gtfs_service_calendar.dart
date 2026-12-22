import 'package:csv/csv.dart';
import 'package:flutter/services.dart';

class GtfsServiceCalendar {
  final Map<String, _CalendarRule> _rules;
  final Map<String, Map<String, int>> _exceptions;

  GtfsServiceCalendar._(this._rules, this._exceptions);

  static Future<GtfsServiceCalendar> loadFromAssets({
    String calendarAssetPath = 'assets/gtfs/calendar.txt',
    String calendarDatesAssetPath = 'assets/gtfs/calendar_dates.txt',
  }) async {
    final rules = <String, _CalendarRule>{};
    final exceptions = <String, Map<String, int>>{};

    final calendarRaw = await rootBundle.loadString(calendarAssetPath);
    final calendarRows = const CsvToListConverter(
      eol: '\n',
    ).convert(calendarRaw);
    for (final row in calendarRows.skip(1)) {
      if (row.isEmpty) continue;
      try {
        final serviceId = row[0].toString();
        rules[serviceId] = _CalendarRule(
          serviceId: serviceId,
          monday: _parseBool(row[1]),
          tuesday: _parseBool(row[2]),
          wednesday: _parseBool(row[3]),
          thursday: _parseBool(row[4]),
          friday: _parseBool(row[5]),
          saturday: _parseBool(row[6]),
          sunday: _parseBool(row[7]),
          startDate: _parseYmd(row[8].toString()),
          endDate: _parseYmd(row[9].toString()),
        );
      } catch (_) {
        // skip malformed calendar row
      }
    }

    try {
      final datesRaw = await rootBundle.loadString(calendarDatesAssetPath);
      final datesRows = const CsvToListConverter(eol: '\n').convert(datesRaw);
      for (final row in datesRows.skip(1)) {
        if (row.length < 3) continue;
        try {
          final serviceId = row[0].toString();
          final dateKey = row[1].toString();
          final exceptionType = int.tryParse(row[2].toString()) ?? 0;
          exceptions.putIfAbsent(serviceId, () => <String, int>{})[dateKey] =
              exceptionType;
        } catch (_) {
          // skip malformed exception row
        }
      }
    } catch (_) {
      // calendar_dates is optional in some feeds
    }

    return GtfsServiceCalendar._(rules, exceptions);
  }

  bool isActive(String serviceId, DateTime date) {
    final rule = _rules[serviceId];
    final dateKey = _yyyymmdd(date);
    final exceptionType = _exceptions[serviceId]?[dateKey];

    if (exceptionType == 1) return true;
    if (exceptionType == 2) return false;

    if (rule == null) {
      // If we don't know the calendar rule, fall back to exception table only.
      return exceptionType == 1;
    }

    final day = DateTime(date.year, date.month, date.day);
    if (day.isBefore(rule.startDate) || day.isAfter(rule.endDate)) return false;

    switch (day.weekday) {
      case DateTime.monday:
        return rule.monday;
      case DateTime.tuesday:
        return rule.tuesday;
      case DateTime.wednesday:
        return rule.wednesday;
      case DateTime.thursday:
        return rule.thursday;
      case DateTime.friday:
        return rule.friday;
      case DateTime.saturday:
        return rule.saturday;
      case DateTime.sunday:
        return rule.sunday;
      default:
        return false;
    }
  }

  List<String> activeServiceIds(DateTime date) {
    final result = <String>[];
    for (final serviceId in _rules.keys) {
      if (isActive(serviceId, date)) result.add(serviceId);
    }

    // services that only appear in calendar_dates additions
    for (final entry in _exceptions.entries) {
      final serviceId = entry.key;
      if (_rules.containsKey(serviceId)) continue;
      if (entry.value[_yyyymmdd(date)] == 1) result.add(serviceId);
    }
    return result;
  }

  String labelFor(String serviceId) {
    final rule = _rules[serviceId];
    if (rule == null) return serviceId;

    final weekdays = [
      rule.monday,
      rule.tuesday,
      rule.wednesday,
      rule.thursday,
      rule.friday,
    ];
    final hasWeekdays = weekdays.any((v) => v);
    final hasWeekend = rule.saturday || rule.sunday;

    if (rule.monday &&
        rule.tuesday &&
        rule.wednesday &&
        rule.thursday &&
        rule.friday &&
        !rule.saturday &&
        !rule.sunday) {
      return 'feriale';
    }
    if (!rule.monday &&
        !rule.tuesday &&
        !rule.wednesday &&
        !rule.thursday &&
        !rule.friday &&
        rule.saturday &&
        !rule.sunday) {
      return 'sabato';
    }
    if (!rule.monday &&
        !rule.tuesday &&
        !rule.wednesday &&
        !rule.thursday &&
        !rule.friday &&
        !rule.saturday &&
        rule.sunday) {
      return 'festivo';
    }
    if (hasWeekdays && hasWeekend) return 'misto';
    if (rule.monday &&
        rule.tuesday &&
        rule.wednesday &&
        rule.thursday &&
        rule.friday &&
        rule.saturday &&
        rule.sunday) {
      return 'tutti i giorni';
    }
    return serviceId;
  }
}

class _CalendarRule {
  final String serviceId;
  final bool monday;
  final bool tuesday;
  final bool wednesday;
  final bool thursday;
  final bool friday;
  final bool saturday;
  final bool sunday;
  final DateTime startDate;
  final DateTime endDate;

  _CalendarRule({
    required this.serviceId,
    required this.monday,
    required this.tuesday,
    required this.wednesday,
    required this.thursday,
    required this.friday,
    required this.saturday,
    required this.sunday,
    required this.startDate,
    required this.endDate,
  });
}

bool _parseBool(dynamic v) => v.toString() == '1';

DateTime _parseYmd(String yyyymmdd) {
  if (yyyymmdd.length != 8) {
    return DateTime(1970, 1, 1);
  }
  final y = int.tryParse(yyyymmdd.substring(0, 4)) ?? 1970;
  final m = int.tryParse(yyyymmdd.substring(4, 6)) ?? 1;
  final d = int.tryParse(yyyymmdd.substring(6, 8)) ?? 1;
  return DateTime(y, m, d);
}

String _yyyymmdd(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
