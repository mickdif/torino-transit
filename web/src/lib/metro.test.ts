import { describe, expect, it } from 'vitest';
import type { Calendar, Departure, Route, Trip } from './gtfs';
import { isMetroOnly, metroBoard, metroLines, waitLabel } from './metro';

const everyDay: Calendar = { days: Array(7).fill(true), start: '20260101', end: '20261231', added: [], removed: [] };
const data = {
  routes: {
    M: { short: 'M1', long: '', agency: 'U', color: '', type: 1 } as Route,
    B: { short: '4', long: '', agency: 'U', color: '', type: 0 } as Route,
  },
  trips: {
    fermi: ['M', 's', 'METRO FERMI', null],
    bengasi: ['M', 's', 'METRO BENGASI', null],
    night: ['M', 's', 'METRO FERMI', null],
    tram: ['B', 's', 'CENTRO', null],
  } as Record<string, Trip>,
  calendar: { s: everyDay },
};
const departures: Departure[] = [
  [6 * 3600, 'fermi'],
  [14 * 3600 + 120, 'bengasi'],
  [14 * 3600 + 300, 'fermi'],
  [14 * 3600 + 600, 'bengasi'],
  [24 * 3600 + 1200, 'night'],
];
const now = new Date('2026-09-08T12:00:00Z');

describe('tabellone metro', () => {
  it('separa le due direzioni, con le partenze in ordine', () => {
    const board = metroBoard(departures, data, 'Fermata 1 - METRO DANTE', now, 14 * 3600, 2);
    expect(board.map((d) => d.destination)).toEqual(['BENGASI', 'FERMI']);
    expect(board[0].next.map((n) => n.time)).toEqual(['14:02', '14:10']);
  });

  it('al capolinea esclude gli arrivi', () => {
    const board = metroBoard(departures, data, 'Fermata 8210 - METRO FERMI', now, 14 * 3600);
    expect(board.map((d) => d.destination)).toEqual(['BENGASI']);
  });

  it('dopo mezzanotte mostra le corse del servizio del giorno prima', () => {
    const board = metroBoard(departures, data, 'METRO DANTE', now, 600);
    expect(board[1].next[0]).toEqual({ wait: 600, time: '00:20' });
  });

  it('a servizio chiuso mostra la prima corsa del giorno dopo', () => {
    const board = metroBoard(departures, data, 'METRO DANTE', now, 23 * 3600);
    expect(board[0].next[0].time).toBe('14:02');
  });

  it('prende il nome della linea dai dati', () => {
    expect(metroLines(departures, data).map((r) => r.short)).toEqual(['M1']);
  });

  it('formatta l attesa', () => {
    expect(waitLabel({ wait: 30, time: '14:00' })).toBe('in arrivo');
    expect(waitLabel({ wait: 185, time: '14:03' })).toBe('3 min');
    expect(waitLabel({ wait: 7200, time: '16:00' })).toBe('16:00');
  });

  it('riconosce le fermate servite solo dalla metro', () => {
    expect(isMetroOnly(departures, data)).toBe(true);
    expect(isMetroOnly([...departures, [1, 'tram']], data)).toBe(false);
    expect(isMetroOnly([], data)).toBe(false);
  });
});
