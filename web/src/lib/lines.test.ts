import { describe, expect, it } from 'vitest';
import type { Calendar, Route, Trip } from './gtfs';
import {
  activeVariants,
  agencies,
  allVariants,
  badgeColors,
  routeMatchesFilters,
  type LineFilters,
  cleanStopName,
  groupLines,
  lineColor,
  NIGHT_FILL,
  searchLines,
  variantsOfGroup,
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

describe('varianti attive', () => {
  const calendar: Record<string, Calendar> = {
    feriale: { days: [true, true, true, true, true, false, false], start: '20260901', end: '20261231', added: [], removed: [] },
    festivo: { days: [false, false, false, false, false, true, true], start: '20260901', end: '20261231', added: [], removed: [] },
  };
  const trips: Record<string, Trip> = {
    t1: ['27', 'feriale', 'A', 'shapeA'],
    t2: ['27', 'feriale', 'A', 'shapeA'], // stesso tracciato: una sola variante
    t3: ['27', 'festivo', 'B', 'shapeB'], // solo festivi
    t4: ['27', 'feriale', 'C', null], // senza tracciato: escluso
  };

  it('considera solo corse del giorno e tracciati presenti, senza duplicati', () => {
    const variants = activeVariants(trips, calendar, '20260908', 1); // martedì
    expect(variants.map((v) => v.key)).toEqual(['27|shapeA']);
  });

  it('filtra le varianti per gruppo di linea', () => {
    const groups = groupLines({ '27': route({ short: '27' }), '28': route({ short: '28' }) });
    const variants = activeVariants(trips, calendar, '20260908', 1);
    expect(variantsOfGroup(groups.find((g) => g.shortName === '27')!, variants)).toHaveLength(1);
    expect(variantsOfGroup(groups.find((g) => g.shortName === '28')!, variants)).toHaveLength(0);
  });

  it('"tutte le varianti" include anche i tracciati dei festivi', () => {
    expect(allVariants(trips).map((v) => v.key).sort()).toEqual(['27|shapeA', '27|shapeB']);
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
