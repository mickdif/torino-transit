import { describe, expect, it } from 'vitest';
import { defaultFilters } from './filters';
import type { Calendar, Route } from './gtfs';
import type { LineGroup, Variant } from './lines';
import { indexByRoute, pickerLines, selectedLines, toDateFilter } from './selection';

const weekdays: Calendar = {
  days: [true, true, true, true, true, false, false],
  start: '20260101',
  end: '20261231',
  added: [],
  removed: [],
};
const route = (short: string, type: number, agency = 'U'): Route => ({ short, long: '', agency, color: '', type });
const routes = { r4: route('4', 0), rM: route('M1', 1), rE: route('3107', 3, 'E') };
const groups: LineGroup[] = [
  { shortName: '4', longName: '', routeIds: ['r4'] },
  { shortName: '3107', longName: '', routeIds: ['rE'] },
  { shortName: 'M1', longName: '', routeIds: ['rM'] },
];
const variant = (routeId: string): Variant => ({
  key: `${routeId}|s|x`,
  routeId,
  serviceId: 's',
  shapeId: 'x',
  headsign: '',
  first: null,
  last: null,
});
const byRoute = indexByRoute([variant('r4'), variant('rM'), variant('rE')]);
const data = { routes, calendar: { s: weekdays } };
const tuesday = new Date('2026-09-08T12:00:00Z');
const names = (lines: { group: LineGroup }[]) => lines.map((l) => l.group.shortName);

describe('selezione delle linee', () => {
  it('mostra le linee urbane in servizio, con la metro per prima', () => {
    expect(names(pickerLines(groups, byRoute, data, defaultFilters(tuesday), tuesday))).toEqual(['M1', '4']);
  });

  it('applica agenzia e data scelta', () => {
    const all = { ...defaultFilters(tuesday), agency: 'ALL' };
    expect(names(pickerLines(groups, byRoute, data, all, tuesday))).toEqual(['M1', '4', '3107']);
    const saturday = { ...all, dateMode: 'date' as const, pickedDate: '2026-09-12' };
    expect(pickerLines(groups, byRoute, data, saturday, tuesday)).toEqual([]);
  });

  it('per la data scelta usa quel giorno, non oggi', () => {
    const filters = { ...defaultFilters(tuesday), dateMode: 'date' as const, pickedDate: '2026-09-12' };
    expect(toDateFilter(filters, tuesday)).toMatchObject({ ymd: '20260912', weekdayIndex: 5 });
  });

  it('elenca le linee selezionate anche se escluse dai filtri', () => {
    expect(names(selectedLines(groups, byRoute, routes, new Set(['rE|s|x'])))).toEqual(['3107']);
  });
});
