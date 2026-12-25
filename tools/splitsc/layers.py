r"""Lay the visual library's units out in run-time packages by what needs them (docs\design\standard-controls.md):

  vcl       the base: forms, styles, the windowless controls and what the simplest controls (label, panel) need;
  vclctrls  the standard controls and the grid, with what they need beyond the base - what an application links;
  vcleditor*  the text editor, by what it does (TextEditor\Core, Code, Diff, Sql, Markdown): an application's;
  vclx      the rest (docking, the inspector, viewers ...): the IDE's and an application's.

Each package requires only the ones before it, and stays under the PE export limit (65535; the compiler rejects
more, error 09226). The units and their uses come from the ppus of a packages build (lib\win64\studio, made by
build-studio.ps1 -Packages); the exports each unit adds, from the packages built there (bin\*.fpl) and the
units' object files.

  python tools\splitsc\layers.py            the plan
  python tools\splitsc\layers.py --write    write source\vcl\*.fpk
  --source   the uses from the sources (interface and implementation), not the ppus: when the packages do not
             build yet (units merged); the exports of a unit without an object file count 0 then
"""
import argparse, json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
SOURCE = os.path.join(ROOT, 'source')
LIB = os.path.join(ROOT, 'lib', 'win64', 'studio')
BIN = os.path.join(os.environ.get('LUMI_TOOLCHAIN') or os.path.join(ROOT, '..', 'MoonCompiler', 'toolchain'), 'bin', 'x86_64-win64')
# vcl: the base (2026-12-05: the platform's ui and SC's sc in one, named vcl since, built with one profile - source/vcl/vcl.cfg)
PACKAGES = ['vcl', 'vclctrls', 'vclgrid', 'vcldb', 'vcleditor', 'vcleditorcode', 'vcleditordiff', 'vcleditorsql', 'vcleditormd',
            'vcleditordb', 'vclx']
# the text editor by what it does (2026-12-06): each package one folder of source\vcl\TextEditor, an application's
# (above vclctrls, which takes in what they need beyond it); TextEditor\Spell is in none (compiled out:
# TEXT_EDITOR_SPELL_CHECK is not defined)
EDITOR_FOLDERS = {'vcleditor': 'Core', 'vcleditorcode': 'Code', 'vcleditordiff': 'Diff', 'vcleditorsql': 'Sql',
                  'vcleditormd': 'Markdown', 'vcleditordb': 'Db'}
# the grid (Vcl.Grid, the tree list) and what only it uses - filters, change tracking, undo, export to CSV, Excel
# and the rest (2026-12-06: a fifth of vclctrls' exports): above vclctrls, an application without a grid leaves it
GRID_ROOTS = ['Vcl.Grid', 'Vcl.TreeList', 'Vcl.GridFilterBuilderDlg']
# the data-aware controls (Delphi's vcldb, 2026-12-06; the data window was removed 2026-12-21): above vclctrls, what they need beyond it
# with them - an application without data sets does not link them
# (in no package yet: Vcl.DbBoardCtrls uses the pivot grid, whose engine - SCPivotEngine - is not ported yet;
# Vcl.DbMoreCtrls the barcode, whose System.Barcode.Engine, Options and Types are not either; Vcl.DbMarkdownEditor
# the markdown editor, on the WebView2 viewer - Vcl.Edge, the IDE's)
DB_ROOTS = ['Vcl.DataControls', 'Vcl.DataSetBinding', 'Vcl.DBCtrls', 'Vcl.DbFieldLink', 'Vcl.DBGrids', 'Vcl.DbLookupCombo',
            'Vcl.DbMapping', 'Vcl.DbNavigator', 'Vcl.DbExtraCtrls', 'Vcl.DbFieldControls',
            'Vcl.DbListCtrls', 'Vcl.DbValueCtrls']
LIMIT = 58000
# what the simplest controls are, and what an application's palette holds
BASE_ROOTS = ['Vcl.Labels', 'Vcl.Panel',
              # what the platform's ui package held: forms, the windowless controls, styles, the IDE's open API
              'System.Lang', 'Vcl.Styles', 'Vcl.Rtti', 'Vcl.CommandLine', 'Vcl.Settings', 'Vcl.FormFile', 'Vcl.FormFile.Check', 'Vcl.Base.Graphics',
              'Vcl.Base.Controls', 'Vcl.Timers', 'Vcl.Clipbrd', 'Vcl.Base.Dialogs', 'Vcl.Base.Forms', 'Vcl.Automation', 'Vcl.Base.StdCtrls',
              'Vcl.Base.ExtCtrls', 'Vcl.Commands', 'Vcl.Events', 'Vcl.Jobs', 'Vcl.CommandServer',
              'Ide.ToolsApi', 'Vcl.IdeServices', 'Vcl.IdeServices.Api',
              # every form's tooltip, with simple HTML (2026-12-21: was vclctrls', so an application on vcl alone had plain ones)
              'Vcl.HintWindow']
CONTROL_ROOTS = ['Vcl.Buttons', 'Vcl.Edit', 'Vcl.Memo', 'Vcl.ListBox', 'Vcl.ComboBox', 'Vcl.CheckControls', 'Vcl.RadioGroup',
                 'Vcl.PageControl', 'Vcl.TreeView', 'Vcl.Samples.Spin', 'Vcl.StatusBar', 'Vcl.ScrollBox', 'Vcl.Mask',
                 'Vcl.DateTimePicker', 'Vcl.ImageBox',
                 # the rest of Delphi's palette pages (Additional, Win32, Windows 10, Dialogs)
                 'Vcl.Splitter', 'Vcl.ListView', 'Vcl.Shape', 'Vcl.Bevel', 'Vcl.UpDown', 'Vcl.TabControl', 'Vcl.FlowPanel',
                 'Vcl.GridPanel', 'Vcl.ValEdit', 'Vcl.WinXCtrls', 'Vcl.PaintBox', 'Vcl.TrayIcon', 'Vcl.RangeControls',
                 'Vcl.MonthCalendar', 'Vcl.Bar', 'Vcl.WinXCtrls', 'Vcl.PrintDialog', 'Vcl.TaskDialog']
# the platform in one name (source\vcl\Lumi.pas, `uses Lumi`), which passes the standard controls and the data
# window on: in vcldb, the top of what an application links
EXTRA = {'vcldb': (['Lumi'], [])}
# the designer and the form files' design side: in designide (source/vcl/designide.fpk, by hand), a design host's
# and the design packages' - in none of these layers
DESIGNIDE = ['Vcl.Designer', 'Vcl.FormFile.Design']
HEAD = {
    'vcl': """{ The base of the visual library (source\\vcl): forms, the windowless controls, styles, graphics and what
  the simplest controls (label, panel) need, with the IDE's open API. With vclctrls, vcldb and vcleditor*, what an
  application links; vclx is the rest. The units are laid out by what needs them (tools\\splitsc\\layers.py):
  each package requires only the ones before it and stays under a Windows image's 65535 exports (LUMI/FPC 09226).
  Every unit is named here: one left out would be linked into each module that uses it. Built by lumi lib: the
  units of the application's packages in one compiler run, then the packages. }""",
    'vclctrls': """{ The standard controls (buttons, edits, lists, trees, pages, the grid ...) and what they need beyond
  vcl: the controls an application's forms are made of (see vcl.fpk). }""",
    'vclgrid': """{ The grid (Vcl.Grid) and the tree list, with what only they use: editors, filters and the filter builder,
  selection, change tracking, undo, style rules, export (CSV, Excel ...). }""",
    'vcldb': """{ The data-aware controls (edits, grids, lookups, navigator, boards ...), with Lumi, the platform in one name:
  Delphi's vcldb. }""",
    'vcleditordb': """{ The text editor bound to a data set field (TextEditor\\Db: TDBTextEditor). }""",
    'vclx': """{ The rest of the components (see vcl.fpk): docking, the inspector, viewers, dialogs ... - the IDE's and an application's. }""",
    'vcleditor': """{ The text editor's core (source\\vcl\\TextEditor\\Core): the control - lines, caret, painting,
  highlighting, search, undo, folding, margins, minimap, completion. }""",
    'vcleditorcode': """{ The code editor on the text editor (TextEditor\\Code): find bar and dialog, sticky scroll, status bar,
  lint, snippets, key maps, symbols, split host, plug-ins. }""",
    'vcleditordiff': """{ Comparing texts on the text editor (TextEditor\\Diff): diff and the diff viewer. }""",
    'vcleditorsql': """{ The SQL editor on the code editor (TextEditor\\Sql): SQL and its dialects, context, the editor. }""",
    'vcleditormd': """{ Markdown on the code editor (TextEditor\\Markdown): scanning, the source editor, box drawing. }""",
}



def dpk_path(package):
    # a package's source: source/vcl
    return os.path.join(SOURCE, 'vcl', package + '.fpk')

def contained(name):
    text = open(dpk_path(name), encoding='utf-8-sig').read()
    body = re.search(r'\bcontains\b([\s\S]*?);', text).group(1)
    return re.findall(r'([A-Za-z][\w.]*)', re.sub(r'\{[^}]*\}', '', body))


def uses_of(path):
    out = subprocess.run([os.path.join(BIN, 'ppudump.exe'), '-Vhim', path], capture_output=True, text=True,
                         errors='replace').stdout
    return [u.lower() for u in re.findall(r'^Uses unit: (\S+)', out, re.M)]


def exported_names():
    names = set()
    for package in PACKAGES + ['sc']:
        image = os.path.join(ROOT, 'bin', package + '.fpl')
        if not os.path.exists(image):
            continue
        dump = subprocess.run([os.path.join(BIN, 'objdump.exe'), '-p', image], capture_output=True, text=True,
                              errors='replace').stdout
        table = dump[dump.index('[Ordinal/Name Pointer] Table'):]
        names |= set(re.findall(r'^\s*\[\s*\d+\]\s+(\S+)', table, re.M))
    return names


def components(nodes, graph):
    """Strongly connected components of the uses among nodes, dependencies first (Tarjan)."""
    index, low, on, stack, result, counter = {}, {}, set(), [], [], [0]
    for root in sorted(nodes):
        if root in index:
            continue
        index[root] = low[root] = counter[0]; counter[0] += 1
        stack.append(root); on.add(root)
        work = [(root, iter(sorted(d for d in graph[root] if d in nodes)))]
        while work:
            node, it = work[-1]
            advanced = False
            for nxt in it:
                if nxt not in index:
                    index[nxt] = low[nxt] = counter[0]; counter[0] += 1
                    stack.append(nxt); on.add(nxt)
                    work.append((nxt, iter(sorted(d for d in graph[nxt] if d in nodes))))
                    advanced = True
                    break
                elif nxt in on:
                    low[node] = min(low[node], index[nxt])
            if advanced:
                continue
            work.pop()
            if work:
                low[work[-1][0]] = min(low[work[-1][0]], low[node])
            if low[node] == index[node]:
                component = []
                while True:
                    unit = stack.pop(); on.discard(unit); component.append(unit)
                    if unit == node:
                        break
                result.append(component)
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--write', action='store_true')
    parser.add_argument('--source', action='store_true')
    options = parser.parse_args()

    spelling = {}
    # (and sc, the base before ui took it in)
    for package in PACKAGES + ['sc']:
        if os.path.exists(dpk_path(package)):
            for unit in contained(package):
                spelling[unit.lower()] = unit
    # the packages build's own, then the platform's (an RTL unit SC's package contains: comobj)
    ppus = {}
    for folder in [LIB, os.path.dirname(LIB)] + [os.path.join(os.path.dirname(LIB), d) for d in os.listdir(os.path.dirname(LIB))]:
        if os.path.isdir(folder):
            for f in os.listdir(folder):
                if f.lower().endswith('.ppu'):
                    ppus.setdefault(f[:-4].lower(), os.path.join(folder, f))
    missing = sorted(u for u in spelling if u not in ppus)
    if missing and not options.source:
        sys.exit('no ppu in %s for %s (build-studio.ps1 -Packages first)' % (LIB, ', '.join(missing)))
    extras = {u.lower() for names, _ in EXTRA.values() for u in names}
    for unit in extras | {u.lower() for u in DESIGNIDE}:
        spelling.pop(unit, None)
    # the text editor's folders: every unit of each, by the folder; TextEditor\Spell in no package
    editor_of = {}
    for package, folder in list(EDITOR_FOLDERS.items()) + [(None, 'Spell')]:
        for f in os.listdir(os.path.join(SOURCE, 'vcl', 'TextEditor', folder)):
            if f.lower().endswith('.pas'):
                if package:
                    spelling[f[:-4].lower()] = f[:-4]
                    editor_of[f[:-4].lower()] = package
                else:
                    spelling.pop(f[:-4].lower(), None)
    # the data-aware controls, some in no package before
    db_names = {u.lower() for u in DB_ROOTS}
    for unit in DB_ROOTS:
        spelling[unit.lower()] = unit
    units = sorted(spelling)
    if options.source:
        files = {}
        for top in ('vcl', 'system', 'net', 'data', 'rtl', 'ToolsAPI'):
            for base, dirs, names in os.walk(os.path.join(SOURCE, top)):
                for f in names:
                    if f.lower().endswith('.pas'):
                        files[f[:-4].lower()] = os.path.join(base, f)
        aliases = {}
        for line in open(os.path.join(SOURCE, 'vcl', 'vcl.cfg'), encoding='utf-8'):
            if line.startswith('-Ua') and '=' in line:
                alias, real = line[3:].strip().split('=')
                aliases[alias.lower()] = real.lower()

        def source_uses(unit):
            text = open(files[unit], encoding='utf-8-sig', errors='replace').read()
            out = []
            code = re.sub(r"\{[^}]*\}|\(\*.*?\*\)|//[^\n]*|'[^'\n]*'", ' ', text, flags=re.S)
            for m in re.finditer(r'(?<![\w.])uses\b([^;]*);', code, re.I):
                for item in m.group(1).split(','):
                    w = item.split()
                    if w:
                        name = (w[1] if w[0].lower() == 'export' and len(w) > 1 else w[0]).lower()
                        out.append(aliases.get(name, name))
            return out
        # what the data-aware controls and the text editor use that is in no package yet (charts, pickers, the
        # standard actions ...): in one now
        spell = {f[:-4].lower() for f in os.listdir(os.path.join(SOURCE, 'vcl', 'TextEditor', 'Spell'))}
        seen, todo = set(), [u.lower() for u in DB_ROOTS] + list(editor_of)
        while todo:
            unit = todo.pop()
            if unit in seen or unit not in files or unit in extras or unit in spell:
                continue
            seen.add(unit)
            # (the library's own: the RTL's are the rtl packages')
            if os.path.dirname(files[unit]).lower().startswith(os.path.join(SOURCE, 'vcl').lower()):
                spelling.setdefault(unit, os.path.basename(files[unit])[:-4])
            todo += source_uses(unit)
        units = sorted(spelling)
        graph = {u: [d for d in source_uses(u) if d in spelling and d != u] for u in units}
        ppus = {u: ppus.get(u, os.path.join(LIB, u + '.ppu')) for u in units}
    else:
        with ThreadPoolExecutor(16) as pool:
            graph = {u: [d for d in deps if d in spelling and d != u] for u, deps in zip(units, pool.map(
                uses_of, [ppus[u] for u in units]))}

    exported = exported_names()

    def exports_of(unit):
        obj = ppus[unit][:-4] + '.o'
        if not os.path.exists(obj):
            return 0
        out = subprocess.run([os.path.join(BIN, 'nm.exe'), '-g', '--defined-only', obj], capture_output=True,
                             text=True, errors='replace').stdout
        return sum(1 for line in out.splitlines() if line.split() and line.split()[-1] in exported)

    with ThreadPoolExecutor(16) as pool:
        size = dict(zip(units, pool.map(exports_of, units)))

    def closure(roots):
        seen, todo = set(), [r.lower() for r in roots]
        while todo:
            unit = todo.pop()
            if unit not in seen:
                seen.add(unit)
                todo += graph[unit]
        return seen

    base = closure(BASE_ROOTS)
    # what Lumi (controls' unit of the platform in one name) passes on is controls' too: the data controls ...
    lumi = open(os.path.join(SOURCE, 'vcl', 'Lumi.pas'), encoding='utf-8-sig').read()
    lumi = re.sub(r"\{[^}]*\}|\(\*.*?\*\)|//[^\n]*", ' ', lumi, flags=re.S)
    passed = [w.split()[-1] for m in re.finditer(r'\buses\b([^;]*);', lumi, re.I) for w in m.group(1).split(',')
              if w.split() and w.split()[-1].lower() in spelling]
    # ... and what the design packages of these layers register (tools/dcl/gen_dcl.py writes them)
    for folder, dirs, names in [(os.path.join(SOURCE, 'vcl'), [], ['Vcl.Reg.pas', 'Vcl.ControlsReg.pas', 'Vcl.GridReg.pas', 'Vcl.DBReg.pas'])]:
        for f in names:
            if f.lower().endswith('.pas'):
                text = re.sub(r"\{[^}]*\}|\(\*.*?\*\)|//[^\n]*", ' ',
                              open(os.path.join(folder, f), encoding='utf-8-sig', errors='replace').read(), flags=re.S)
                passed += [w.split()[-1] for m in re.finditer(r'\buses\b([^;]*);', text, re.I)
                           for w in m.group(1).split(',') if w.split() and w.split()[-1].lower() in spelling]
    # the text editor's packages are an application's: what they need beyond vcl is vclctrls' (the editor's folders
    # by themselves), the rest - vclx
    editor_units = set(editor_of)
    grid_names = {u.lower() for u in GRID_ROOTS}
    controls = closure(BASE_ROOTS + CONTROL_ROOTS + [u for u in passed if u.lower() not in db_names | grid_names]) - base
    grid = closure(GRID_ROOTS) - base - controls - editor_units
    data_aware = closure(DB_ROOTS) - base - controls - grid - editor_units
    for unit in editor_units:
        controls |= closure([unit]) - base - editor_units - data_aware
    # the plain controls the data-aware ones are made of (rating, range slider, thumbnails, the HTML viewer ...) are
    # vclctrls': vcldb holds the data-aware units and what only they use
    only_data = db_names | {'vcl.griddatabinder', 'lumi'}
    # (vclgrid's, those made on the grid: the band grid, the vertical grid ...)
    plain = {u for u in data_aware if u not in only_data}
    on_grid = {u for u in plain if closure([u]) & grid}
    grid |= on_grid
    controls |= plain - on_grid
    data_aware -= controls | grid
    grid -= controls
    rest = set(units) - base - controls - grid - data_aware - editor_units
    layout = {'vcl': base, 'vclctrls': controls, 'vclgrid': grid, 'vcldb': data_aware, 'vclx': rest}
    for package in EDITOR_FOLDERS:
        layout[package] = {u for u in editor_units if editor_of[u] == package}

    owner = {u: p for p, members in layout.items() for u in members}
    plan = {}
    for i, package in enumerate(PACKAGES):
        needs = sorted({owner[d] for u in layout[package] for d in graph[u]} - {package}, key=PACKAGES.index)
        late = [n for n in needs if PACKAGES.index(n) > i]
        exports = sum(size[u] for u in layout[package])
        print('%-9s units %3d  exports %6d  requires %s%s' % (package, len(layout[package]), exports, needs,
              '  (LATER: %s)' % late if late else ''))
        if late or exports > LIMIT:
            sys.exit('the layout does not hold')
        plan[package] = needs

    if options.write:
        for package in PACKAGES:
            extra_units, extra_requires = EXTRA.get(package, ([], []))
            requires = ['rtlwin', 'rtl'] + (['dbrtl'] if package == 'vcl' else []) + extra_requires + plan[package]
            members = sorted([spelling[u] for u in layout[package]] + extra_units, key=str.lower)
            text = 'package %s;\n\n%s\n\n{$I package.inc}\n\nrequires\n%s;\n\ncontains\n%s;\n\nend.\n' % (
                package, HEAD[package], ',\n'.join('  ' + r for r in requires), ',\n'.join('  ' + u for u in members))
            with open(dpk_path(package), 'w', encoding='utf-8', newline='\r\n') as f:
                f.write(text)
        # sc, the base ui took in
        if os.path.exists(os.path.join(SOURCE, 'vcl', 'sc.dpk')):
            os.remove(os.path.join(SOURCE, 'vcl', 'sc.dpk'))
        print('written')


main()
