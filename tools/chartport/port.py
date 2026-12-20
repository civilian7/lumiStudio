r"""SC's chart (SC_SOURCE\Component\chart: its FBChart package) into the platform as source\vcl\Chart\Vcl.Chart.*
(2026-12-11: "chart 이식하자"). Plotly's figure model in Pascal: 66 renderers, 3D in software, the ECharts adapter,
TChart and TMapView.

  python -I tools\chartport\port.py            copy the units, SC's names renamed, into source\vcl\Chart
  python -I tools\chartport\port.py --plan     the units and the SC names they use, nothing written
  python -I tools\chartport\port.py --golden   SC's golden test (test\ChartGolden.dpr, its dump unit) into
                                               tests\chart: every ECharts sample parsed, a hash a sample

One-shot, as tools\netport\port.py: once source\vcl\Chart has been edited by hand, running it again overwrites
those edits. SC's sources are only read.
"""
import io
import os
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))   # renames.py beside it (python -I leaves it out)

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'source'
CHART = Path(os.environ.get('SC_SOURCE', 'SC')) / 'Component' / 'chart'   # SC_SOURCE: SC's checkout
OUT = SOURCE / 'vcl' / 'Chart'

# SC's units the chart uses: the platform's
OTHER_UNITS = {
    'SCCanvas': 'Vcl.Canvas', 'SCDirect2D': 'Vcl.Direct2D', 'SCD2DBitmap': 'Vcl.Direct2D', 'SCSvgCanvas': 'Vcl.Svg',
    'SCGeoJson': 'System.GeoJson', 'SCColor': 'Vcl.Color', 'SCTheme': 'Vcl.Themes', 'SCPanel': 'Vcl.Panel',
    'SCBase': 'Vcl.Controls', 'SCActionTargets': 'Vcl.ActionTargets', 'SCUIAProvider': 'Vcl.UIAProvider',
    'SCSplitter': 'Vcl.Splitter', 'SCRangeControls': 'Vcl.RangeControls', 'SCPageControl': 'Vcl.PageControl',
    'SCMemo': 'Vcl.Memo', 'SCListBox': 'Vcl.ListBox', 'SCLabels': 'Vcl.Labels', 'SCForm': 'Vcl.Forms',
    'SCEvents': 'Vcl.ControlEvents', 'SCEditTarget': 'Vcl.EditTarget', 'SCEdit': 'Vcl.Edit',
    'SCDialogService': 'Vcl.DialogService', 'SCDialogFooter': 'Vcl.DialogFooter', 'SCComboBox': 'Vcl.ComboBox',
    'SCColorButton': 'Vcl.ColorButton', 'SCCheckControls': 'Vcl.CheckControls', 'SCButtons': 'Vcl.Buttons',
    'SCQuickJS.API': 'System.Script.QuickJS.Api', 'SCThorVG': 'Vcl.ThorVG',
    'SCJson': 'System.Json', 'SCJsonHelpers': 'System.JsonHelpers', 'SCLog': 'System.Log',
    'SCLang': 'System.Lang',
    'SCHash.Crypto': 'System.Hash.Crypto', 'SCHash.IO': 'System.Hash.IO',
}
GOLDEN = ROOT / 'tests' / 'chart'
GOLDEN_UNITS = {'ChartGolden.dpr': 'ChartGolden.fpr', 'SCChart.Golden.Dump.pas': 'Vcl.Chart.Golden.Dump.pas'}

DECL = re.compile(r'^\s*([TIEP]\w+)\s*=\s*(?:packed\s+)?(class|interface|record|\(|set|type|array|procedure|'
                  r'function|reference|\^|[\w.<>, ]+\s*;)', re.I | re.M)
SC_NAME = re.compile(r'(?<![A-Za-z0-9_])([TIEP]SC[A-Z][A-Za-z0-9_]*)(?![A-Za-z0-9_])')
UNIT_IN = re.compile(r"([\w.]+) in '\.\.[\\/]src[\\/]([^']+)'")

# names by hand: where dropping SC clashes or says too little
BY_HAND = {
    # not paired by the alignment (SCCanvas' TSCTextAlign became Delphi's TAlignment)
    'staRight': 'taRightJustify',
}


def read(path):
    return io.open(path, encoding='utf-8-sig', errors='replace').read()


def units():
    """(unit, its path under src)"""
    return UNIT_IN.findall(read(CHART / 'package' / 'FBChart.dpk'))


def new_unit(name):
    if name == 'SCChart.UI.Chart':
        return 'Vcl.Chart'
    if name == 'SCChart.UI.Editor':
        return 'Vcl.Chart.Editor'
    if name == 'SCMapView':
        return 'Vcl.MapView'
    assert name.startswith('SCChart.'), name
    return 'Vcl.Chart.' + name[len('SCChart.'):]


def declared(skip):
    names = {}
    for base, dirs, files in os.walk(SOURCE):
        dirs[:] = [d for d in dirs if d.lower() not in ('lang', 'highlighters', 'res', '__history')]
        for f in files:
            if f.lower().endswith(('.pas', '.inc')) and f[:-4] not in skip:
                for m in DECL.finditer(read(os.path.join(base, f))):
                    names.setdefault(m.group(1).lower(), os.path.join(base, f))
    return names


def rename_maps():
    result = {}
    for name in ('rename-map.txt', 'rename-step3.txt'):
        for line in read(ROOT / 'tools' / 'screname' / name).splitlines():
            if line.startswith('#') or '	' not in line:
                continue
            old, new = line.split('	')[:2]
            result[old.strip().lower()] = new.strip()
    return result


def exported():
    """the identifiers in the interface parts of SC's other units"""
    import renames
    result = set()
    for sc_unit in OTHER_UNITS:
        path = renames.find_sc(sc_unit)
        if path:
            interface = re.split(r'^implementation', read(path), maxsplit=1, flags=re.M)[0]
            result |= set(re.findall(r'[A-Za-z_]\w*', interface))
    return result


def sc_declarations():
    """a name SC's other units declare -> the unit"""
    import renames
    result = {}
    for sc_unit in OTHER_UNITS:
        path = renames.find_sc(sc_unit)
        if path:
            interface = re.split(r'^implementation', read(path), maxsplit=1, flags=re.M)[0]
            for m in DECL.finditer(interface):
                result.setdefault(m.group(1), sc_unit)
    return result


_declared_in = {}


def declared_in(unit):
    if unit not in _declared_in:
        names = set()
        for path in SOURCE.rglob(f'{unit}.pas'):
            names |= {m.group(1).lower() for m in DECL.finditer(read(path))}
        _declared_in[unit] = names
    return _declared_in[unit]


def words_cased(text):
    result = set()
    for body in text.values():
        result |= set(re.findall(r'[A-Za-z_]\w*', body))
    return result


def plan(unit_list):
    platform = declared([new_unit(u) for u, _ in unit_list])
    ours = {}
    text = {}
    for name, path in unit_list:
        text[name] = read(CHART / 'src' / path)
        for m in DECL.finditer(text[name]):
            ours.setdefault(m.group(1).lower(), m.group(1))
    words = set()
    for body in text.values():
        words |= {w.lower() for w in re.findall(r'[A-Za-z_]\w*', body)}
    maps = rename_maps()
    names, clashes, unknown = {}, [], []
    used = set()
    for body in text.values():
        used |= set(SC_NAME.findall(body))
    # SC's other units: a name they declare is the dropped one if the platform unit they became declares that,
    # else the name the alignment finds (tools\chartport\renames.py: TSCColor -> TColorArgb, not System.UITypes'
    # TColor); their scl* colours and sta* alignments by the alignment
    import renames
    aligned, _ = renames.pairs()
    home = sc_declarations()
    for name in sorted(words_cased(text)):
        if name in BY_HAND:
            names[name] = BY_HAND[name]
            used.discard(name)
            continue
        if name.lower() in ours:
            continue
        if re.match(r'(scl|sta)[A-Z]', name) and name in aligned:
            names[name] = aligned[name]
        elif name in home and SC_NAME.fullmatch(name):
            dropped = name[0] + name[3:]
            if dropped.lower() in declared_in(OTHER_UNITS[home[name]]):
                names[name] = dropped
            elif name in aligned:
                names[name] = aligned[name]
            else:
                unknown.append(name)
            used.discard(name)
    for name in sorted(used):
        if name in BY_HAND:
            names[name] = BY_HAND[name]
            continue
        dropped = name[0] + name[3:]
        if name.lower() in ours:
            names[name] = dropped
            if dropped.lower() in platform:
                clashes.append((name, dropped, platform[dropped.lower()]))
            elif dropped.lower() in words:
                clashes.append((name, dropped, 'a name the sources use'))
        elif name.lower() in maps:
            names[name] = maps[name.lower()]
        elif dropped.lower() in platform:
            names[name] = dropped
        else:
            unknown.append(name)
    return names, clashes, unknown


def golden(unit_list, names):
    """the golden test: its units with the chart's names; the uses' "in '..\\src\\...'" paths go (the
    package's units are found by the build)"""
    unit_map = dict(OTHER_UNITS)
    for name, _ in unit_list:
        unit_map[name] = new_unit(name)
    unit_map['SCChart.Golden.Dump'] = 'Vcl.Chart.Golden.Dump'
    unit_re = re.compile(r'(?<![A-Za-z0-9_.])(' + '|'.join(re.escape(u) for u in sorted(unit_map, key=len, reverse=True))
                         + r')(?![A-Za-z0-9_])(?!\.[A-Za-z])')
    names = dict(names, TSCChartGoldenDump='TChartGoldenDump', TSCHashIO='THashIO')
    name_re = re.compile(r'(?<![A-Za-z0-9_])(' + '|'.join(re.escape(n) for n in sorted(names, key=len, reverse=True)) +
                         r')(?![A-Za-z0-9_])')
    GOLDEN.mkdir(parents=True, exist_ok=True)
    for source, target in GOLDEN_UNITS.items():
        text = read(CHART / 'test' / source)
        text = re.sub(r"\s+in\s+'[^']*'", '', text)
        text = unit_re.sub(lambda m: unit_map[m.group(1)], text)
        text = name_re.sub(lambda m: names[m.group(1)], text)
        text = text.replace('\r\n', '\n').replace('\n', '\r\n')
        (GOLDEN / target).write_bytes(b'\xef\xbb\xbf' + text.encode('utf-8'))
    (GOLDEN / 'golden-figure.txt').write_bytes((CHART / 'test' / 'golden-figure.txt').read_bytes())


def port(unit_list, names):
    unit_map = dict(OTHER_UNITS)
    for name, _ in unit_list:
        unit_map[name] = new_unit(name)
    unit_re = re.compile(r'(?<![A-Za-z0-9_.])(' + '|'.join(re.escape(u) for u in sorted(unit_map, key=len, reverse=True))
                         + r')(?![A-Za-z0-9_])(?!\.[A-Za-z])')
    name_re = re.compile(r'(?<![A-Za-z0-9_])(' + '|'.join(re.escape(n) for n in sorted(names, key=len, reverse=True)) +
                         r')(?![A-Za-z0-9_])')
    OUT.mkdir(parents=True, exist_ok=True)
    for name, path in unit_list:
        text = read(CHART / 'src' / path)
        text = unit_re.sub(lambda m: unit_map[m.group(1)], text)
        text = name_re.sub(lambda m: names[m.group(1)], text)
        text = text.replace('\r\n', '\n').replace('\n', '\r\n')
        (OUT / f'{new_unit(name)}.pas').write_bytes(b'\xef\xbb\xbf' + text.encode('utf-8'))


def main():
    unit_list = units()
    names, clashes, unknown = plan(unit_list)
    if '--plan' in sys.argv:
        for name, _ in unit_list:
            print(f'unit  {name:40} {new_unit(name)}')
        for old, new in sorted(names.items()):
            print(f'name  {old:40} {new}')
    for name, dropped, where in clashes:
        print(f'CLASH {name} -> {dropped}: {where}')
    for name in unknown:
        print(f'UNKNOWN {name}')
    if '--plan' in sys.argv:
        return
    if clashes or unknown:
        sys.exit('settle them in BY_HAND first')
    if '--golden' in sys.argv:
        golden(unit_list, names)
        print(f'golden test -> {os.path.relpath(GOLDEN, ROOT)}')
        return
    port(unit_list, names)
    print(f'{len(unit_list)} units -> {os.path.relpath(OUT, ROOT)}')


if __name__ == '__main__':
    main()
