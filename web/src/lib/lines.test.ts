import { describe, expect, it } from 'vitest';
import type { Calendar, Route, Trip } from './gtfs';
import {
  agencies,
  buildVariants,
  compareShortName,
  selectionState,
  variantEntries,
  variantMatchesDate,
  type DateFilter,
  badgeColors,
  routeMatchesFilters,
  type LineFilters,
  cleanStopName,
  groupLines,
  lineColor,
  NIGHT_FILL,
  searchLines,
  EXTRAURBANO_ORANGE,
  METRO_RED,
  OTHER_PURPLE,
  TRAM_GREEN,
  URBAN_BUS_BLUE,
} from './lines';

const route = (over: Partial<Route>): Route => ({ short: '1', long: '', agency: 'U', color: '', type: 3, ...over });

describe('lineColor', () => {
  it('colora per categoria come nell app Flutter', () => {
    expect(lineColor(route({ type: 1 }))).toBe(METRO_RED);
    expect(lineColor(route({ type: 0 }))).toBe(TRAM_GREEN);
    expect(lineColor(route({ type: 3 }))).toBe(URBAN_BUS_BLUE);
    expect(lineColor(route({ agency: 'E' }))).toBe(EXTRAURBANO_ORANGE);
    expect(lineColor(route({ agency: 'F', type: 2 }))).toBe(OTHER_PURPLE);
  });
});

describe('badgeColors', () => {
  it('le linee notturne hanno il blu notte con bordo ambra', () => {
    const night = badgeColors(route({ long: 'notturna, piazza Vittorio Veneto - via Cafasso' }));
    expect(night.fill).toBe(NIGHT_FILL);
    expect(night.border).not.toBeNull();
  });
});

describe('cleanStopName', () => {
  it('rimuove il prefisso "Fermata codice -"', () => {
    expect(cleanStopName('Fermata 867 - RUBIANA')).toBe('RUBIANA');
  });
});

describe('ricerca linee', () => {
  const routes = {
    r27: route({ short: '27', long: 'Porta Nuova - Mirafiori' }),
    r127: route({ short: '127', long: 'Circolare' }),
    rN1: route({ short: 'N1', long: 'notturna' }),
  };

  it('raggruppa per numero linea e mette prima la corrispondenza esatta', () => {
    const groups = groupLines(routes);
    expect(groups).toHaveLength(3);
    expect(searchLines(groups, '27').map((g) => g.shortName)).toEqual(['27', '127']);
  });

  it('una query vuota non restituisce risultati', () => {
    expect(searchLines(groupLines(routes), '   ')).toEqual([]);
  });
});

describe('varianti', () => {
  const calendar: Record<string, Calendar> = {
    feriale: { days: [true, true, true, true, true, false, false], start: '20260901', end: '20261231', added: [], removed: [] },
    festivo: { days: [false, false, false, false, false, false, true], start: '20260901', end: '20261231', added: [], removed: [] },
  };
  const trips: Record<string, Trip> = {
    t1: ['27', 'feriale', 'STAZIONE', 'shapeA', 8 * 3600, 9 * 3600],
    t2: ['27', 'feriale', 'STAZIONE', 'shapeA', 23 * 3600, 25 * 3600], // stessa variante
    t3: ['27', 'festivo', 'B', 'shapeB', 8 * 3600, 9 * 3600],
    t4: ['27', 'feriale', 'C', null], // senza tracciato: escluso
  };
  const tuesday: DateFilter = { mode: 'today', ymd: '20260908', weekdayIndex: 1, runningNow: false, nowSeconds: 0 };
  const keys = (filter: DateFilter) =>
    buildVariants(trips).filter((v) => variantMatchesDate(v, calendar, filter)).map((v) => v.key);

  it('unisce le corse per linea, servizio e tracciato', () => {
    const variants = buildVariants(trips);
    expect(variants).toHaveLength(2);
    expect(variants[0]).toMatchObject({ first: 8 * 3600, last: 25 * 3600 });
  });

  it('filtra per giorno, oppure mostra tutto', () => {
    expect(keys(tuesday)).toEqual(['27|feriale|shapeA']);
    expect(keys({ ...tuesday, mode: 'all' })).toHaveLength(2);
  });

  it('"in servizio ora" considera anche gli orari oltre le 24', () => {
    const running = { ...tuesday, runningNow: true };
    expect(keys({ ...running, nowSeconds: 1800 })).toHaveLength(1); // 00:30
    expect(keys({ ...running, nowSeconds: 5 * 3600 })).toHaveLength(0);
  });

  it('dopo mezzanotte guarda il servizio del giorno prima', () => {
    const saturday = { ...tuesday, ymd: '20260912', weekdayIndex: 5, runningNow: true };
    expect(keys({ ...saturday, nowSeconds: 1800 })).toEqual(['27|feriale|shapeA']); // servizio di venerdì
    expect(keys({ ...saturday, nowSeconds: 8 * 3600 })).toHaveLength(0); // di sabato non circola
  });

  it('etichetta le direzioni con destinazione e tipo di giorno', () => {
    const entries = variantEntries(buildVariants(trips), calendar);
    expect(entries.map((e) => [e.label, e.landmark])).toEqual([
      ['B · festivo', false],
      ['STAZIONE · feriale', true],
    ]);
  });

  it('distingue selezione completa, parziale e assente', () => {
    expect(selectionState(['a', 'b'], new Set())).toBe('none');
    expect(selectionState(['a', 'b'], new Set(['a']))).toBe('some');
    expect(selectionState(['a', 'b'], new Set(['a', 'b']))).toBe('all');
  });

  it('ordina le linee per numero', () => {
    expect(['10', 'N1', '2', '10N'].sort(compareShortName)).toEqual(['2', '10', '10N', 'N1']);
  });
});

describe('filtri linee', () => {
  const routes: Record<string, Route> = {
    '27': route({ short: '27', agency: 'U' }),
    '30': route({ short: '30', agency: 'E' }),
    N1: route({ short: 'N1', long: 'Notturna 1', agency: 'U' }),
  };

  it('filtra per agenzia e per linee notturne', () => {
    const pass = (id: string, f: LineFilters) => routeMatchesFilters(routes[id], f);
    expect(pass('30', { agency: 'E', nightOnly: false })).toBe(true);
    expect(pass('27', { agency: 'E', nightOnly: false })).toBe(false);
    expect(pass('27', { agency: 'ALL', nightOnly: true })).toBe(false);
    expect(pass('N1', { agency: 'ALL', nightOnly: true })).toBe(true);
  });

  it('elenca le agenzie presenti', () => {
    expect(agencies(routes)).toEqual(['E', 'U']);
  });
});
