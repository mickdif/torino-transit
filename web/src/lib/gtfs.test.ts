import { describe, expect, it } from 'vitest';
import { departuresToday, type Calendar, type Trip } from './gtfs';
import { formatSeconds, serviceActiveOn, torinoDay } from './time';

const feriale: Calendar = {
  days: [true, true, true, true, true, false, false],
  start: '20260901',
  end: '20261231',
  added: ['20260906'], // domenica eccezionale
  removed: ['20260907'], // lunedì festivo
};

describe('departuresToday', () => {
  it('tiene solo le corse attive oggi e le ordina per orario', () => {
    const trips: Record<string, Trip> = {
      t1: ['L1', 'feriale', 'CENTRO', 's1'],
      t2: ['L2', 'festivo', 'PERIFERIA', 's2'],
    };
    const data = {
      trips,
      routes: { L1: { short: '1', long: '', agency: 'U', color: 'ff0000', type: 3 } },
      calendar: { feriale, festivo: { ...feriale, days: [false, false, false, false, false, false, true] } },
    };
    const result = departuresToday(
      [
        [9 * 3600, 't1'],
        [7 * 3600, 't1'],
        [8 * 3600, 't2'],
      ],
      data,
      '20260908',
      1,
    );
    expect(result.map((d) => d.time)).toEqual(['07:00', '09:00']);
    expect(result[0].route?.short).toBe('1');
  });
});

describe('dopo mezzanotte', () => {
  it('include le corse del servizio di ieri, riportate a oggi', () => {
    const data = {
      trips: { notte: ['L1', 'feriale', 'CENTRO', 's1'] as Trip },
      routes: {},
      calendar: { feriale },
    };
    // Sabato 12: il feriale non circola, ma la corsa delle 24:30 di venerdì sì.
    const saturday = departuresToday([[9 * 3600, 'notte'], [86400 - 120, 'notte'], [86400 + 1800, 'notte']], data, '20260912', 5);
    expect(saturday.map((d) => [d.time, d.seconds])).toEqual([
      ['23:58', -120],
      ['00:30', 1800],
    ]);
  });
});
