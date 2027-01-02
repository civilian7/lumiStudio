"""lumi add, remove, rename and style on projects people wrote by hand: text in the ANSI code page, conditional uses
clauses, comments, a project below the project, files that cannot be written. What they change builds, and what they
cannot change they leave as it was."""
import json
import locale
import os
import shutil
import stat
import subprocess
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'project edits'

failures = []


def check(ok, name, detail=''):
    print(f"{'[OK]  ' if ok else '[FAIL]'} {name}" + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*args):
    run = subprocess.run([str(LUMI), *map(str, args)], capture_output=True, timeout=600, cwd=WORK)
    return run.returncode, run.stdout.decode('utf-8', errors='replace').strip()


def read(path):
    return path.read_bytes().decode('utf-8-sig')


def write(path, text, encoding='utf-8'):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode(encoding))


def made(name, *options, parent=WORK):
    parent.mkdir(parents=True, exist_ok=True)
    code, out = lumi('new', name, parent, *options)
    check(code == 0, f'new {name}', out)
    return parent / name


def sources(folder):
    return {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob('*')
            if p.is_file() and 'out' not in p.relative_to(folder).parts}


def builds(folder, name):
    code, out = lumi('build', folder)
    check(code == 0, f'{name}: builds', out[-600:])


def refused(name, folder, *args):
    """exit 1, and not one file of FOLDER changed"""
    before = sources(folder)
    code, out = lumi(*args)
    after = sources(folder)
    check(code == 1 and after == before, f'{name}: refused, nothing changed',
          f'{code} {out} {[k for k in before if after.get(k) != before[k]]}')
    return out


def unlocked(function, path, _):
    os.chmod(path, stat.S_IWRITE)
    function(path)


UNIT = 'unit {0};\r\n\r\ninterface\r\n\r\nvar {1}: Integer = 3;\r\n\r\nimplementation\r\n\r\nend.\r\n'

shutil.rmtree(WORK, onerror=unlocked) if WORK.exists() else None
WORK.mkdir(parents=True)

# ---- a source in the ANSI code page keeps it ----
# the code page's own letters: Korean where it is 949, accented ones where it is Western
ansi = locale.getencoding()
try:
    words = '가격 합계'
    words.encode(ansi)
except UnicodeEncodeError:
    words = 'prêt à été'
if ansi.lower() not in ('utf-8', 'cp65001', 'utf8'):
    old = made('Old', '--kind=console')
    program = ('program Old;\r\n\r\n{$APPTYPE CONSOLE}\r\n\r\nuses\r\n  Prices, Winapi.Windows;\r\n\r\nbegin\r\n  WriteLn(Total); // '
               + words + '\r\nend.\r\n')
    write(old / 'Old.fpr', program, ansi)
    write(old / 'Prices.pas', UNIT.format('Prices', 'Total').replace('implementation', 'implementation\r\n// ' + words), ansi)
    code, out = lumi('rename', 'Prices', 'Costs', old)
    check(code == 0 and (old / 'Old.fpr').read_bytes() == program.replace('Prices', 'Costs').encode(ansi),
          'rename: an ANSI program keeps its text', (out, (old / 'Old.fpr').read_bytes()))
    check(words.encode(ansi) in (old / 'Costs.pas').read_bytes(), 'rename: an ANSI unit keeps its text')
    lumi('add', 'unit', 'Orders', old)
    text = (old / 'Old.fpr').read_bytes()
    check(b'Orders' in text and words.encode(ansi) in text, 'add: an ANSI program keeps its text', text)
    lumi('remove', 'Orders', old)
    text = (old / 'Old.fpr').read_bytes()
    check(b'Orders' not in text and words.encode(ansi) in text, 'remove: an ANSI program keeps its text', text)
    code, out = lumi('build', old, '--fix')
    text = (old / 'Old.fpr').read_bytes()
    check(code == 0 and b'Winapi.Windows' not in text and words.encode(ansi) in text, 'build --fix: an ANSI program keeps its text',
          (out[-400:], text))
else:
    print('[skip] the ANSI code page is UTF-8')
# bytes of no encoding: the rest of the line is still the same
odd = made('Odd', '--kind=console')
write(odd / 'Odd.fpr', 'program Odd;\n\nuses\n  Prices;\n\nbegin\n  WriteLn(Total); // ?\nend.\n')
(odd / 'Odd.fpr').write_bytes((odd / 'Odd.fpr').read_bytes().replace(b'?', b'\xff\x81 \xc3'))
write(odd / 'Prices.pas', UNIT.format('Prices', 'Total'))
lumi('rename', 'Prices', 'Costs', odd)
text = (odd / 'Odd.fpr').read_bytes()
check(b'Costs;' in text and b'// \xff\x81 \xc3\n' in text, 'rename: bytes of no encoding stay', text)

# ---- the uses clause: directives, comments and line ends ----
clause = made('Clause', '--kind=console')
for unit in ('OrderRules', 'PriceRules', 'StockRules'):
    write(clause / f'{unit}.pas', UNIT.format(unit, unit + 'Count'))


def removed(name, before, after, unit='PriceRules'):
    head = 'program Clause;\r\n\r\n{$APPTYPE CONSOLE}\r\n\r\n'
    tail = '\r\n\r\nbegin\r\nend.\r\n'
    write(clause / 'Clause.fpr', head + before.replace('\n', '\r\n') + tail)
    code, out = lumi('remove', unit, clause)
    got = read(clause / 'Clause.fpr')
    check(code == 0 and got == head + after.replace('\n', '\r\n') + tail, name, out + got)
    builds(clause, name)


removed('remove: a unit inside {$IFDEF}',
        'uses\n  OrderRules,\n  {$IFDEF DEBUG}\n  PriceRules,\n  {$ENDIF}\n  StockRules;',
        'uses\n  OrderRules,\n  {$IFDEF DEBUG}\n  {$ENDIF}\n  StockRules;')
removed('remove: the comment above the next unit stays',
        'uses\n  OrderRules, // orders\n  PriceRules, // prices\n  // stock goes with the warehouse\n  StockRules;',
        'uses\n  OrderRules, // orders\n  // stock goes with the warehouse\n  StockRules;')
removed('remove: a unit before {$IFDEF} with commas in front',
        'uses\n  OrderRules,\n  PriceRules\n  {$IFDEF DEBUG}\n  , StockRules\n  {$ENDIF}\n  ;',
        'uses\n  OrderRules\n  {$IFDEF DEBUG}\n  , StockRules\n  {$ENDIF}\n  ;')
removed('remove: the first branch of {$IFDEF}',
        'uses\n  {$IFDEF DEBUG}\n  PriceRules,\n  {$ELSE}\n  OrderRules,\n  {$ENDIF}\n  StockRules;',
        'uses\n  {$IFDEF DEBUG}\n  {$ELSE}\n  OrderRules,\n  {$ENDIF}\n  StockRules;')
removed('remove: a unit of both branches',
        'uses\n  {$IFDEF DEBUG}\n  PriceRules,\n  {$ELSE}\n  PriceRules, OrderRules,\n  {$ENDIF}\n  StockRules;',
        'uses\n  {$IFDEF DEBUG}\n  {$ELSE}\n  OrderRules,\n  {$ENDIF}\n  StockRules;')
removed('remove: the last unit', 'uses\n  OrderRules, // orders\n  PriceRules;', 'uses\n  OrderRules; // orders')
removed('remove: one of a line', 'uses\n  OrderRules, PriceRules, StockRules;', 'uses\n  OrderRules, StockRules;')
removed('remove: the only unit', 'uses\n  PriceRules;\n\n{$R-}', '{$R-}')
write(clause / 'Clause.fpr', 'program Clause;\n\nuses\n  {$IFDEF DEBUG}\n  OrderRules,\n  {$ENDIF}\n  PriceRules;\n\nbegin\nend.\n')
out = refused('remove: no comma of its own to take', clause, 'remove', 'PriceRules', clause)
check('PriceRules' in out and 'by hand' in out, 'remove: says what to do', out)

write(clause / 'Clause.fpr', 'program Clause;\n\nbegin\nend.\n')
lumi('add', 'unit', 'NewRules', clause)
text = (clause / 'Clause.fpr').read_bytes()
check(b'NewRules;' in text and b'\r' not in text, 'add: a uses clause with the line ends of the file', text)
write(clause / 'Clause.fpr', 'program Clause;\n\nuses\n  {$IFDEF DEBUG}\n  OrderRules;\n  {$ELSE}\n  StockRules;\n  {$ENDIF}\n\nbegin\nend.\n')
lumi('add', 'unit', 'MoreRules', clause)
text = read(clause / 'Clause.fpr')
check('uses\n  MoreRules,\n  {$IFDEF DEBUG}' in text, 'add: a clause that ends in two branches gets the unit in both', text)
builds(clause, 'add: two branches')
builds_release = lumi('build', clause, '--config=Release')
check(builds_release[0] == 0, 'add: two branches, the other configuration', builds_release[1][-400:])
write(clause / 'Clause.fpr', 'program Clause;\n\n{$IFDEF DEBUG}\nuses OrderRules;\n{$ELSE}\nuses StockRules;\n{$ENDIF}\n\nbegin\nend.\n')
refused('add: a uses clause in each branch', clause, 'add', 'unit', 'LastRules', clause)

# ---- CreateForm: what made the form under a condition, and a comment behind it ----
shop = made('Shop')
for args in (['form', 'OrderForm', '--create'], ['form', 'LoginForm', '--create'], ['unit', 'PriceRules'], ['test', 'PriceRules']):
    lumi('add', *args, shop)
program = read(shop / 'Shop.fpr')
write(shop / 'Shop.fpr', program
      .replace('  Application.CreateForm(TLoginForm, LoginForm);', '  if ParamCount > 0 then\r\n    Application.CreateForm(TLoginForm, LoginForm);')
      .replace('  Application.CreateForm(TOrderForm, OrderForm);', '  Application.CreateForm(TOrderForm, OrderForm); // orders'))
code, out = lumi('remove', 'LoginForm', shop)
text = read(shop / 'Shop.fpr')
check(code == 0 and 'LoginForm' not in text and 'then\r\n    ;\r\n  Application.Run;' in text and 'condition' in out,
      'remove: what follows a condition does not fall under it', out + text)
lumi('remove', 'OrderForm', shop)
text = read(shop / 'Shop.fpr')
check('OrderForm' not in text and '// orders' not in text, 'remove: a CreateForm line with a comment goes', text)
builds(shop, 'remove: forms')
write(shop / 'Shop.fpr', text.replace('  Application.Run;', '  if ParamCount < 9 then\r\n    Application.Run;'))
lumi('add', 'form', 'PickForm', shop, '--create')
text = read(shop / 'Shop.fpr')
check('  Application.CreateForm(TPickForm, PickForm);\r\n  if ParamCount < 9 then\r\n    Application.Run;' in text,
      'add --create: before the condition of Application.Run', text)
builds(shop, 'add --create')

# ---- --delete: the project's own files only ----
inner = made('Inner', '--kind=console', parent=shop)
lumi('add', 'unit', 'Secret', inner)
refused('remove --delete: a unit of a project below', shop, 'remove', 'Secret', shop, '--delete')
refused('remove --delete: a unit of the tests', shop, 'remove', 'PriceRulesTests', shop, '--delete')
out = refused('remove --delete: a unit a test uses', shop, 'remove', 'PriceRules', shop, '--delete')
check('PriceRulesTests' in out, 'remove --delete: the test is named', out)
lumi('remove', 'PriceRules', shop)
check((shop / 'PriceRules.pas').exists(), 'remove: without --delete the files stay')

# ---- rename: names behind a dot, dotted units, members, other projects ----
names = made('Names')
lumi('add', 'form', 'OrderForm', names, '--create')
write(names / 'MainUnit.pas', read(names / 'MainUnit.pas').replace(
    'implementation', 'implementation\r\n\r\nuses\r\n  OrderUnit;\r\n\r\nprocedure Open;\r\nbegin\r\n  OrderUnit.OrderForm.Show;\r\nend;', 1))
builds(names, 'rename: before')
code, out = lumi('rename', 'OrderForm', 'SalesForm', names)
check(code == 0 and 'SalesUnit.SalesForm.Show' in read(names / 'MainUnit.pas'), 'rename: a name behind its unit',
      out + read(names / 'MainUnit.pas'))
builds(names, 'rename: a qualified form')

dotted = made('Dotted', '--kind=console')
write(dotted / 'Shop.Orders.pas', UNIT.format('Shop.Orders', 'Total'))
write(dotted / 'Dotted.fpr', 'program Dotted;\n\nuses\n  Shop.Orders;\n\nbegin\n  WriteLn(Shop.Orders.Total);\nend.\n')
code, out = lumi('rename', 'Shop.Orders', 'Shop.Sales', dotted)
text = read(dotted / 'Dotted.fpr')
check(code == 0 and 'Shop.Sales;' in text and 'Shop.Sales.Total' in text and (dotted / 'Shop.Sales.pas').exists(),
      'rename: a dotted unit', out + text)
builds(dotted, 'rename: a dotted unit')
code, out = lumi('rename', 'Shop.Sales', 'Sales', dotted)
check(code == 0 and '(Sales.Total)' in read(dotted / 'Dotted.fpr'), 'rename: a dotted unit to a plain one', out)
builds(dotted, 'rename: a dotted unit to a plain one')

member = made('Member', '--kind=console')
write(member / 'Prices.pas', 'unit Prices;\n\ninterface\n\ntype\n  TItem = class\n  public\n    Prices: Integer;\n  end;\n\n'
      'implementation\n\nend.\n')
write(member / 'Member.fpr', 'program Member;\n\nuses\n  Prices;\n\nbegin\n  var Item := Prices.TItem.Create;\n  Item.Prices := 3;\n'
      '  WriteLn(Item.Prices);\n  Item.Free;\nend.\n')
below = made('Tool', '--kind=console', parent=member)
lumi('add', 'unit', 'Prices', below)
lumi('add', 'test', 'Prices', member)
before = sources(below)
code, out = lumi('rename', 'Prices', 'Costs', member)
text = read(member / 'Member.fpr')
check(code == 0 and 'Costs.TItem.Create' in text and 'Item.Prices' in text and 'Prices: Integer' in read(member / 'Costs.pas'),
      'rename: a field called as the unit stays', out + text)
check(sources(below) == before, 'rename: a project below is left alone')
check((member / 'tests' / 'CostsTests.pas').exists(), 'rename: the tests follow', out)
builds(member, 'rename: a member')

texts = made('Texts')
lumi('add', 'frame', 'LineFrame', texts)
lumi('add', 'form', 'OrderForm', texts)
write(texts / 'OrderUnit.form', 'format 1\n\nform OrderForm: TOrderForm {\n  Height = 480\n  PathEdit: TEdit {\n    Text = "C:\\\\data\\\\"\n  }\n'
      '  NoteLabel: TLabel {\n    Caption = "OrderForm and LineFrame"\n  }\n  Line1: TLineFrame {\n    Top = 80\n  }\n}\n')
lumi('rename', 'OrderForm', 'SalesForm', texts)
lumi('rename', 'LineFrame', 'RowFrame', texts)
text = read(texts / 'SalesUnit.form')
check('"OrderForm and LineFrame"' in text and 'Line1: TRowFrame' in text and 'form SalesForm: TSalesForm' in text,
      'rename: a form whose text ends in a backslash', text)

# ---- all or nothing ----
held = made('Held')
for args in (['form', 'OrderForm', '--create'], ['unit', 'Aaa'], ['unit', 'Zebra']):
    lumi('add', *args, held)
write(held / 'Aaa.pas', read(held / 'Aaa.pas').replace('interface', 'interface\r\n\r\nuses OrderUnit;', 1))
os.chmod(held / 'OrderUnit.pas', stat.S_IREAD)
refused('rename: a read-only file', held, 'rename', 'OrderForm', 'SalesForm', held)
refused('remove --delete: a read-only file', held, 'remove', 'OrderForm', held, '--delete')
os.chmod(held / 'OrderUnit.pas', stat.S_IWRITE)
import ctypes
kernel = ctypes.WinDLL('kernel32')
kernel.CreateFileW.restype = ctypes.c_void_p
handle = kernel.CreateFileW(str(held / 'OrderUnit.form'), 0x80000000, 3, None, 3, 0, None)
refused('rename: a file another program holds', held, 'rename', 'OrderForm', 'SalesForm', held)
refused('remove --delete: a file another program holds', held, 'remove', 'OrderForm', held, '--delete')
kernel.CloseHandle(ctypes.c_void_p(handle))
code, out = lumi('rename', 'OrderForm', 'SalesForm', held)
check(code == 0, 'rename: once it is free', out)
os.chmod(held / 'Held.fpr', stat.S_IREAD)
refused('add: a read-only program', held, 'add', 'form', 'MoreForm', held)
os.chmod(held / 'Held.fpr', stat.S_IWRITE)

# ---- names that cannot be ----
for name in ('Begin', 'SysUtils', 'Held', 'System.Classes'):
    refused(f'add unit {name}', held, 'add', 'unit', name, held)
    refused(f'rename to {name}', held, 'rename', 'Zebra', name, held)
refused('add form with a reserved unit', held, 'add', 'form', 'GoodForm', held, '--unit=Type')
refused('rename a form to a reserved word', held, 'rename', 'SalesForm', 'Object', held)
for name, kind in (('Begin', 'console'), ('SysUtils', 'console'), ('MainUnit', 'app'), ('MainForm', 'app'),
                   ('SampleTests', 'test'), ('Unit1', 'activex')):
    code, out = lumi('new', name, f'--kind={kind}')
    check(code == 1 and not (WORK / name).exists(), f'new {name}: refused', out)

# ---- style: the sheet somebody wrote is never lost ----
style = made('Style')
write(style / 'app.css', read(style / 'app.css') + '\n/* mine */\n')
mine = (style / 'app.css').read_bytes()
for look in ('flat', 'ocean', 'rounded'):
    lumi('style', 'apply', look, style)
check((style / 'app.css.bak').read_bytes() == mine, 'style: my sheet is kept through several looks')
write(style / 'app.css', read(style / 'app.css') + '\n/* mine again */\n')
again = (style / 'app.css').read_bytes()
lumi('style', 'apply', 'flat', style)
check((style / 'app.css.bak').read_bytes() == again and mine in sources(style).values(), 'style: both of my sheets are kept',
      list(sources(style)))

# ---- --json: an error is JSON too ----
for args in (['add', 'unit', 'a b', held], ['remove', 'Nope', held], ['rename', 'Nope', 'Other', held], ['style', 'apply', 'nope', held],
             ['info', WORK / 'nofolder'], ['new', '1bad']):
    code, out = lumi(*args, '--json')
    try:
        answer = json.loads(out)
    except ValueError:
        answer = {}
    check(code == 1 and answer.get('ok') is False and answer['diagnostics'][0]['message'], f'{" ".join(map(str, args[:2]))} --json: the error', f'{code} {out}')

print('PROJECT EDITS ' + ('OK' if not failures else f'FAIL failures={len(failures)}'))
sys.exit(1 if failures else 0)
