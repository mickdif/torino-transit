import { describe, expect, it } from 'vitest';
import { metroLabels, stopsOfVariants } from './stopLines';

const stop = (id: string, name: string) => ({ id, code: id, name, lat: 0, lon: 0, wheelchair: '' });
const stops = [stop('1', 'Fermata 8201 - METRO FERMI'), stop('2', 'CORSO FRANCIA'), stop('3', 'SENZA CORSE')];
const index = { variants: ['M|a|s1', 'B|a|s2'], stops: { '1': [0], '2': [0, 1] } };
const routes = {
  M: { short: 'M1', long: '', agency: 'U', color: '', type: 1 },
  B: { short: '33', long: '', agency: 'U', color: '', type: 3 },
};

describe('fermate delle linee', () => {
  it('restituisce solo le fermate delle varianti scelte', () => {
    expect(stopsOfVariants(stops, index, new Set(['B|a|s2'])).map((s) => s.id)).toEqual(['2']);
    expect(stopsOfVariants(stops, index, new Set(['M|a|s1'])).map((s) => s.id)).toEqual(['1', '2']);
    expect(stopsOfVariants(stops, index, new Set())).toEqual([]);
  });

  it('dà il nome della stazione solo alle fermate di sola metro', () => {
    expect([...metroLabels({ stops, routes, stopVariants: index })]).toEqual([['1', 'M1 - FERMI']]);
  });
});
