"""Puts the names of functions into traces of CrashTrace and counts equal ones:
     python -I tests/net/ending/addresses.py <folder of traces> <folder of the program> [frames]
   The names come from the symbols in the program, or in a .dbg file beside it (packages)."""
import bisect, collections, os, struct, sys


def symbols(path):
    data = open(path, 'rb').read()
    pe = struct.unpack_from('<I', data, 0x3C)[0]
    sections, table, count, extra = *struct.unpack_from('<H', data, pe + 6), *struct.unpack_from('<IIH', data, pe + 12)
    starts = [struct.unpack_from('<I', data, pe + 24 + extra + 40 * i + 12)[0] for i in range(sections)]
    strings, found, i = table + 18 * count, [], 0
    while i < count:
        name, value, section, _, _, aux = struct.unpack_from('<8sIhHBB', data, table + 18 * i)
        if name[:4] == b'\0\0\0\0':
            at = strings + struct.unpack('<I', name[4:])[0]
            name = data[at:data.index(b'\0', at)]
        if section > 0:
            found.append((starts[section - 1] + value, name.rstrip(b'\0').decode('latin-1')))
        i += 1 + aux
    return sorted(found)


known = {}


def name_of(folder, module, offset):
    if module not in known:
        known[module] = []
        for name in (module, os.path.splitext(module)[0] + '.dbg'):
            path = os.path.join(folder, name)
            if not known[module] and os.path.exists(path):
                known[module] = symbols(path)
    table = known[module]
    place = bisect.bisect_right(table, (offset, '\uffff')) - 1
    return f'{table[place][1]}+{offset - table[place][0]:X}' if table and place >= 0 else f'{module}+{offset:X}'


if __name__ == '__main__':
    traces, folder = sys.argv[1:3]
    frames = int(sys.argv[3]) if len(sys.argv) > 3 else 30
    seen = collections.Counter()
    for file in os.listdir(traces):
        if file.startswith(('ports', 'hang')):
            continue
        lines = open(os.path.join(traces, file), encoding='latin-1').read().splitlines()
        if not lines:
            seen['(the process was gone before it could be written)'] += 1
            continue
        text = ['main thread' if '(main)' in lines[0] else 'another thread']
        for line in lines[1:frames + 1]:
            parts = line.split()
            text.append(name_of(folder, parts[1], int(parts[-1][1:], 16)) if parts[-1][:1] == '+' else line)
        seen['\n    '.join(text)] += 1
    for text, count in seen.most_common(12):
        print(count, 'x', text)
