import { describe, expect, it } from 'vitest';
import type { Calendar, Stop, Trip } from './gtfs';
import type { LineGroup } from './lines';
import { byLine, byStop, etaPill, nearbyEntries, nearbyStops } from './nearby';

const stop = (id: string, lat: number): Stop => ({ id, code: id, name: id, lat, lon: 7.68, wheelchair: '0' });
const everyDay: Calendar = { days: Array(7).fill(true), start: '20260101', end: '20261231', added: [], removed: [] };
const data = {
  trips: {
    a: ['4', 's', 'FALCHERA', 'x'],
    b: ['15', 's', 'SASSI', 'y'],
  } as Record<string, Trip>,
  calendar: { s: everyDay },
};
const groups: LineGroup[] = [
  { shortName: '4', longName: '', routeIds: ['4'] },
  { shortName: '15', longName: '', routeIds: ['15'] },
];
const now = { ymd: '20260908', weekdayIndex: 1, seconds: 14 * 3600 };

describe('linee vicino a te', () => {
  it('trova solo le fermate nel raggio, dalla più vicina', () => {
    const found = nearbyStops([stop('lontana', 45.08), stop('b', 45.071), stop('a', 45.0701)], 45.07, 7.68);
    expect(found.map((s) => s.stop.id)).toEqual(['a', 'b']);
  });

  const entries = nearbyEntries(
    [
      { stop: stop('vicina', 45.07), distance: 30, departures: [[14 * 3600 + 600, 'a'], [14 * 3600 + 120, 'b']] },
      { stop: stop('oltre', 45.071), distance: 110, departures: [[13 * 3600, 'a'], [14 * 3600 + 300, 'a']] },
    ],
    data,
    groups,
    (group) => [group.shortName === '4' ? '4|s|x' : '15|s|y'],
    now,
  );

  it('per linea tiene la fermata più vicina e le prossime partenze', () => {
    expect(byLine(entries).map((e) => [e.group.shortName, e.stop.id, e.minutes, e.headsign])).toEqual([
      ['4', 'vicina', 10, 'FALCHERA'],
      ['15', 'vicina', 2, 'SASSI'],
    ]);
  });

  it('per fermata ordina le linee per attesa', () => {
    expect(byStop(entries).map((s) => s.lines.map((e) => e.group.shortName))).toEqual([['15', '4'], ['4']]);
  });

  it('esclude le linee ferme a quest ora', () => {
    const stops = [{ stop: stop('v', 45.07), distance: 1, departures: [[14 * 3600 + 60, 'a'] as [number, string]] }];
    expect(nearbyEntries(stops, data, groups, () => [], now)).toEqual([]);
  });

  it('formatta le attese', () => {
    expect(etaPill(4, 12)).toBe("4' · 12'");
    expect(etaPill(0, null)).toBe('in arrivo');
    expect(etaPill(null, null)).toBe('—');
  });
});
