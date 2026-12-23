import { describe, expect, it } from 'vitest';
import { parseDelays } from './delays';

const varint = (n: bigint): number[] => (n < 128n ? [Number(n)] : [Number(n % 128n) + 128, ...varint(n / 128n)]);
const int = (field: number, value: number) => [...varint(BigInt(field * 8)), ...varint(BigInt.asUintN(64, BigInt(value)))];
const bytes = (field: number, body: number[]) => [...varint(BigInt(field * 8 + 2)), ...varint(BigInt(body.length)), ...body];
const str = (field: number, value: string) => bytes(field, [...new TextEncoder().encode(value)]);

describe('feed dei passaggi', () => {
  it('legge anticipi, orari previsti e corse soppresse', () => {
    const feed = new Uint8Array([
      ...bytes(1, int(3, 1798000000)),
      ...bytes(2, bytes(3, [
        ...bytes(1, [...str(1, 'T1'), ...str(3, '20261223')]),
        ...bytes(2, [...int(1, 13), ...bytes(2, int(1, -300))]),
        ...bytes(2, [...int(1, 14), ...bytes(2, int(2, 1798000100))]),
      ])),
      ...bytes(2, bytes(3, bytes(1, [...str(1, 'T2'), ...str(3, '20261223'), ...int(4, 3)]))),
    ]);
    expect(parseDelays(feed)).toEqual({
      time: 1798000000,
      trips: {
        T1: {
          day: '20261223',
          cancelled: false,
          stops: { 13: { delay: -300, time: null }, 14: { delay: null, time: 1798000100 } },
        },
        T2: { day: '20261223', cancelled: true, stops: {} },
      },
    });
  });
});
