// Lettore minimo di protobuf, per i feed GTFS-Realtime.
export type Field = number | Uint8Array;
export type Message = Map<number, Field[]>;

// Restituisce i valori di ogni campo, per numero. I varint oltre 2^53 perdono precisione.
export function fields(bytes: Uint8Array): Message {
  const out: Message = new Map();
  let i = 0;
  const varint = () => {
    let low = 0n;
    let shift = 0n;
    for (;;) {
      if (i >= bytes.length) throw new Error('feed troncato');
      const byte = bytes[i++];
      low |= BigInt(byte & 127) << shift;
      // Con il segno: i ritardi negativi (anticipi) arrivano come numeri a 64 bit.
      if (byte < 128) return Number(BigInt.asIntN(64, low));
      shift += 7n;
    }
  };
  const take = (length: number) => {
    if (length < 0 || i + length > bytes.length) throw new Error('feed troncato');
    return bytes.subarray(i, (i += length));
  };
  while (i < bytes.length) {
    const key = varint();
    const wire = key % 8;
    let value: Field;
    if (wire === 0) value = varint();
    else if (wire === 1) value = take(8);
    else if (wire === 2) value = take(varint());
    else if (wire === 5) value = take(4);
    else throw new Error(`feed non valido (tipo ${wire})`);
    const number = Math.floor(key / 8);
    const list = out.get(number);
    if (list) list.push(value);
    else out.set(number, [value]);
  }
  return out;
}

export function message(parent: Message, number: number): Message {
  const value = parent.get(number)?.[0];
  return value instanceof Uint8Array ? fields(value) : new Map();
}

export function messages(parent: Message, number: number): Message[] {
  return (parent.get(number) ?? []).flatMap((v) => (v instanceof Uint8Array ? [fields(v)] : []));
}

const decoder = new TextDecoder();
export function text(parent: Message, number: number): string {
  const value = parent.get(number)?.[0];
  return value instanceof Uint8Array ? decoder.decode(value) : '';
}

export function integer(parent: Message, number: number): number | null {
  const value = parent.get(number)?.[0];
  return typeof value === 'number' ? value : null;
}

export function float(parent: Message, number: number): number | null {
  const value = parent.get(number)?.[0];
  return value instanceof Uint8Array ? new DataView(value.buffer, value.byteOffset, 4).getFloat32(0, true) : null;
}
