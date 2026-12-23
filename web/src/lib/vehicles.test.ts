import { describe, expect, it } from 'vitest';
import { heading, liveLines } from './vehicles';

const vehicle = (bearing: number | null, lat = 45) => ({ id: '1', trip: '', route: '4U', lat, lon: 7.001, bearing });
// Tracciato verso est.
const shape: [number, number][] = [
  [45, 7],
  [45, 7.01],
];

describe('limite delle linee', () => {
  const lineOf = new Map([['a1', '4'], ['a2', '4'], ['b', '15'], ['c', '5'], ['d', '10'], ['e', '68']]);

  it('tiene le ultime quattro linee, contando le varianti una volta sola', () => {
    const { live, total } = liveLines(new Set(['a1', 'a2', 'b', 'c', 'd', 'e']), lineOf);
    expect(total).toBe(5);
    expect([...live]).toEqual(['15', '5', '10', '68']);
  });
});

describe('direzione del mezzo', () => {
  it('segue il tracciato', () => {
    expect(heading(vehicle(70), [shape])).toBeCloseTo(90);
    expect(heading(vehicle(null), [shape])).toBeCloseTo(90);
  });

  it('si fida del mezzo se il tracciato va al contrario o è lontano', () => {
    expect(heading(vehicle(270), [shape])).toBe(270);
    expect(heading(vehicle(10, 45.02), [shape])).toBe(10);
  });
});
