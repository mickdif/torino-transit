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
            break
        out.append((f, wt, v))
    return out


def dump(buf, indent=0, max_depth=3):
    pad = '  ' * indent
    fields = parse_fields(buf)
    for f, wt, v in fields:
        if wt == 2:
            print(f'{pad}{f}:{wt} len={len(v)} head={v[:12].hex()}')
            if indent < max_depth:
                try:
                    dump(v, indent + 1, max_depth)
                except Exception as e:
                    print(f'{pad}  <nested parse error: {e}>')
        else:
            print(f'{pad}{f}:{wt} val={v}')


fields = parse_fields(B)
print('header fields:')
dump([v for f, wt, v in fields if f == 1 and wt == 2][0], 1, 2)
entities = [v for f, wt, v in fields if f == 2 and wt == 2]
print('entity count', len(entities))
for idx, entity in enumerate(entities[:3]):
    print(f'ENTITY {idx}')
    dump(entity, 1, 3)
    print()

