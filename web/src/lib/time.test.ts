import { describe, expect, it } from 'vitest';
import type { Calendar } from './gtfs';
import { formatSeconds, serviceActiveOn, torinoDay } from './time';

const feriale: Calendar = {
  days: [true, true, true, true, true, false, false],
  start: '20260901',
  end: '20261231',
  added: ['20260906'], // domenica eccezionale
  removed: ['20260907'], // lunedì festivo
};

describe('serviceActiveOn', () => {
  it('segue i giorni della settimana nel periodo', () => {
    expect(serviceActiveOn(feriale, '20260908', 1)).toBe(true); // martedì
    expect(serviceActiveOn(feriale, '20260912', 5)).toBe(false); // sabato
  });

  it('applica eccezioni di rimozione e aggiunta', () => {
    expect(serviceActiveOn(feriale, '20260907', 0)).toBe(false);
    expect(serviceActiveOn(feriale, '20260906', 6)).toBe(true);
  });

  it('fuori dal periodo non è attivo', () => {
    expect(serviceActiveOn(feriale, '20270102', 4)).toBe(false);
  });
});

describe('formatSeconds', () => {
  it('formatta e riporta gli orari oltre mezzanotte nel giorno', () => {
    expect(formatSeconds(8 * 3600 + 5 * 60)).toBe('08:05');
    expect(formatSeconds(25 * 3600 + 30 * 60)).toBe('01:30');
  });
});

describe('torinoDay', () => {
  it('usa la data locale di Torino e il lunedì come 0', () => {
    // 2026-12-18 è venerdì (indice 4); 23:30 UTC del 17 è già il 18 a Torino
    expect(torinoDay(new Date('2026-12-17T23:30:00Z'))).toEqual({ ymd: '20261218', weekdayIndex: 4 });
  });
});
