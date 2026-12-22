import { describe, expect, it } from 'vitest';
import type { TodayDeparture } from './gtfs';
import { etaPhrase, groupByLine, lineSummary, minutesUntilLabel, pickDisplayRows } from './departures';

const row = (seconds: number, short = '30', headsign = 'Centro'): TodayDeparture => ({
  time: '',
  seconds,
  route: { short, long: '', agency: 'U', color: '', type: 3 },
  headsign,
});

describe('pickDisplayRows', () => {
  it('riempie con le corse passate più vicine quando le future non bastano', () => {
    const now = 10 * 3600;
    const rows = [row(9 * 3600), row(9.5 * 3600), row(now + 600)];
    const picked = pickDisplayRows(rows, now, 3);
    expect(picked.map((r) => r.seconds)).toEqual([9 * 3600, 9.5 * 3600, now + 600]);
  });

  it('mostra solo le future quando ce ne sono abbastanza', () => {
    const now = 10 * 3600;
    const rows = [row(now - 3600), row(now + 60), row(now + 600), row(now + 1200), row(now + 1800)];
    expect(pickDisplayRows(rows, now, 3).map((r) => r.seconds)).toEqual([now + 60, now + 600, now + 1200]);
  });
});

describe('minutesUntilLabel', () => {
  it('dice "in arrivo" a zero minuti e nulla oltre 99', () => {
    const now = 1000;
    expect(minutesUntilLabel(now + 30, now)).toBe('in arrivo');
    expect(minutesUntilLabel(now + 100 * 60, now)).toBe('');
    expect(minutesUntilLabel(now + 3 * 60, now)).toBe('tra 3 min');
  });
});

describe('etaPhrase', () => {
  it('combina le prime due corse e segnala l\'ultima', () => {
    expect(etaPhrase(4, 12)).toBe('tra 4 min e 12 min');
    expect(etaPhrase(4, null)).toBe('tra 4 min - ultima corsa');
    expect(etaPhrase(null, null)).toBe('nessuna corsa in programma');
  });
});

describe('lineSummary', () => {
  it('usa la destinazione della prossima corsa futura', () => {
    const now = 10 * 3600;
    const rows = [row(9 * 3600, '30', 'Vecchia'), row(now + 120, '30', 'Lingotto'), row(now + 900, '30', 'Lingotto')];
    expect(lineSummary(rows, now)).toEqual({ headsign: 'Lingotto', phrase: 'tra 2 min e 15 min' });
  });

  it('senza corse future non ha destinazione', () => {
    expect(lineSummary([row(1000)], 10 * 3600)).toEqual({ headsign: '', phrase: 'nessuna corsa in programma' });
  });
});

describe('groupByLine', () => {
  it('raggruppa per linea mantenendo l\'ordine di prima comparsa', () => {
    const groups = groupByLine([row(100, '30'), row(200, '3006'), row(300, '30')]);
    expect([...groups.keys()]).toEqual(['30', '3006']);
    expect(groups.get('30')).toHaveLength(2);
  });
});
