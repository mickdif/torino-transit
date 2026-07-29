from pathlib import Path

B = Path('/tmp/gtt_vehicle.bin').read_bytes()


def read_varint(buf, i):
    shift = 0
    val = 0
    while True:
        if i >= len(buf):
            raise EOFError
        x = buf[i]
        i += 1
        val |= (x & 0x7F) << shift
        if (x & 0x80) == 0:
            return val, i
        shift += 7
        if shift > 70:
            raise ValueError('varint too long')


def parse_fields(buf):
    i = 0
    out = []
    while i < len(buf):
        tag, i = read_varint(buf, i)
        f, wt = tag >> 3, tag & 7
        if wt == 0:
            v, i = read_varint(buf, i)
        elif wt == 1:
            v = int.from_bytes(buf[i:i+8], 'little')
            i += 8
        elif wt == 2:
            ln, i = read_varint(buf, i)
            v = buf[i:i+ln]
            i += ln
        elif wt == 5:
            v = int.from_bytes(buf[i:i+4], 'little')
            i += 4
        else:
            v = None
            break
        out.append((f, wt, v))
    return out


def summarize(fields):
    out = []
    for f, wt, v in fields:
        if isinstance(v, (bytes, bytearray)):
            out.append((f, wt, len(v), v[:16]))
        else:
            out.append((f, wt, v))
    return out

print('top-level', summarize(parse_fields(B)[:20]))
entities = [v for f, wt, v in parse_fields(B) if f == 2 and wt == 2]
print('entities', len(entities))
for idx, entity in enumerate(entities[:3]):
    ef = parse_fields(entity)
    print(f'entity {idx}', summarize(ef))
    for f, wt, v in ef:
        if wt == 2:
            try:
                nested = parse_fields(v)
                print(f'  nested field {f}', summarize(nested))
            except Exception as e:
                print(f'  nested field {f} parse error: {e}')

