import { describe, expect, it } from 'vitest';
import { parseVehicles } from './vehicles';

// Costruisce messaggi protobuf di prova.
const varint = (n: number): number[] => (n < 128 ? [n] : [(n % 128) + 128, ...varint(Math.floor(n / 128))]);
const bytes = (field: number, body: number[]) => [...varint(field * 8 + 2), ...varint(body.length), ...body];
const str = (field: number, value: string) => bytes(field, [...new TextEncoder().encode(value)]);
const float = (field: number, value: number) => [...varint(field * 8 + 5), ...new Uint8Array(new Float32Array([value]).buffer)];

const entity = (id: string, lat: number, lon: number) =>
  bytes(2, [
    ...str(1, 'e'),
    ...bytes(4, [
      ...bytes(1, [...str(1, 'T1'), ...str(5, '4U')]),
      ...bytes(2, [...float(1, lat), ...float(2, lon), ...float(3, 90)]),
      ...bytes(8, str(1, id)),
    ]),
  ]);

describe('feed delle posizioni', () => {
  it('estrae i mezzi e scarta le posizioni (0, 0)', () => {
    const feed = new Uint8Array([
      ...bytes(1, [...varint(3 * 8), ...varint(1798000000)]),
      ...entity('100', 45.07, 7.68),
      ...entity('200', 0, 0),
    ]);
    expect(parseVehicles(feed)).toEqual({
      time: 1798000000,
      vehicles: [{ id: '100', trip: 'T1', route: '4U', lat: 45.07, lon: 7.68, bearing: 90 }],
    });
  });

  it('rifiuta un feed troncato', () => {
    expect(() => parseVehicles(new Uint8Array([0x12, 0x50, 0x0a]))).toThrow();
  });
});
