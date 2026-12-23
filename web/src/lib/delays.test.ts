import { describe, expect, it } from 'vitest';
import { applyDelays, delayLabel } from './delays';

const departure = (trip: string, seconds: number, sequence = 5) => ({
  time: '',
  seconds,
  route: undefined,
  headsign: '',
  trip,
  sequence,
  day: '20261223',
});
const now = 1_798_000_000_000;
const feed = {
  time: now / 1000,
  trips: {
    A: { day: '20261223', cancelled: false, stops: { 5: { delay: 600, time: null } } },
    B: { day: '20261223', cancelled: false, stops: { 5: { delay: null, time: now / 1000 + 60 } } },
    C: { day: '20261223', cancelled: true, stops: {} },
    D: { day: '20261222', cancelled: false, stops: { 5: { delay: 600, time: null } } },
    E: { day: '20261223', cancelled: false, stops: { 9: { delay: 600, time: null } } },
  },
};

describe('tempo reale alle fermate', () => {
  it('sposta e riordina le corse con una previsione per la fermata', () => {
    const out = applyDelays([departure('A', 36000), departure('B', 36300)], feed, now, 36000);
    expect(out.map((d) => [d.trip, d.seconds, d.live?.delayMinutes])).toEqual([
      ['B', 36060, -4],
      ['A', 36600, 10],
    ]);
  });

  it('segnala le soppresse e ignora altri giorni, altre fermate e feed vecchi', () => {
    const rows = [departure('C', 1), departure('D', 2), departure('E', 3)];
    const out = applyDelays(rows, feed, now, 0);
    expect(out.map((d) => [d.cancelled ?? false, d.live])).toEqual([[true, undefined], [false, undefined], [false, undefined]]);
    expect(applyDelays([departure('A', 1)], feed, now + 300_000, 0)[0].live).toBeUndefined();
  });

  it('descrive lo scarto', () => {
    expect([delayLabel(0), delayLabel(3), delayLabel(-2)]).toEqual(['in orario', '+3 min', '-2 min']);
  });
});
