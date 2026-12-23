import { describe, expect, it } from 'vitest';
import type { TodayDeparture } from './gtfs';
import { etaPhrase, groupByLine, lineSummary, minutesUntilLabel, upcomingDepartures } from './departures';

const row = (seconds: number, short = '30', headsign = 'Centro'): TodayDeparture => ({
  time: '',
  seconds,
  route: { short, long: '', agency: 'U', color: '', type: 3 },
  headsign,
  trip: '',
  sequence: null,
  day: '',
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

describe('upcomingDepartures', () => {
  it('parte da adesso, non da mezzanotte', () => {
    const rows = [0, 8 * 3600, 14 * 3600 - 120, 15 * 3600].map((seconds) => ({
      seconds,
      time: '',
      route: undefined,
      headsign: '',
      trip: '',
      sequence: null,
      day: '',
    }));
    expect(upcomingDepartures(rows, 14 * 3600).map((d) => d.seconds)).toEqual([14 * 3600 - 120, 15 * 3600]);
  });
});
