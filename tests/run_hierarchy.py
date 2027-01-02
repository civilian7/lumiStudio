"""lumi hierarchy (Insight.Hierarchy): what comes from a type, in a project made here and in the platform.

Prints HIERARCHY OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'hierarchy-work'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments):
    run = subprocess.run([str(LUMI), 'hierarchy', *arguments], capture_output=True, timeout=120, cwd=WORK)
    return run.returncode, run.stdout.decode('utf-8', errors='replace')


def unit(name, interface, implementation=''):
    (WORK / f'{name}.pas').write_text(f'unit {name};\n\ninterface\n\n{interface}\nimplementation\n\n{implementation}\nend.\n', 'utf-8')


def tree(item):
    return {each['name']: tree(each) for each in item.get('below', [])}


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)
(WORK / 'App.lumiproj').write_text('{"name": "App", "kind": "console", "main": "App.fpr"}', 'utf-8')
(WORK / 'App.fpr').write_text('program App;\n\nuses Base, Middle, Other;\n\ntype\n  TInProgram = class(TShape)\n    X: Integer;\n  end;\n\n'
                              'begin\nend.\n', 'utf-8')
unit('Base', '''type
  IDrawn = interface
    procedure Draw;
  end;

  TShape = class
  private
    FSize: Integer;
  protected
    procedure Draw(AScale: Integer); virtual; abstract;
    procedure Store; virtual;
    property Size: Integer read FSize;
  end;

  TBox<T> = class
    procedure Put(AValue: T); virtual;
  end;

  TBox = class
  end;
''', '''procedure TShape.Store;
begin
end;

procedure TBox<T>.Put(AValue: T);
begin
end;
''')
unit('Middle', '''uses Base;

type
  TFigure = Base.TShape;

  { class(TShape) in a comment }
  TCircle = class(TShape)
  protected
    procedure Draw(AScale: Integer); override;
    procedure Store; override;
  end;

  TSquare = class(TFigure, IDrawn)
  public
    procedure Draw; overload;
    procedure Draw(AScale: Integer); overload; override;
    procedure Store; reintroduce;
  published
    property Size;
  end;

  TSmallSquare = class(TSquare, IDrawn)
    procedure Store;
  end;

  TNumbers = class(TBox<Integer>)
    procedure Put(AValue: Integer); override;
  end;

  TPlain = class(TBox)
    Y: Integer;
  end;
''', '''type
  TShapeAccess = class(TShape);

procedure TCircle.Draw(AScale: Integer);
begin
end;

procedure TCircle.Store;
begin
  // inherited in a comment is none
  inherited Store;
end;

procedure TSquare.Draw;
begin
end;

procedure TSquare.Draw(AScale: Integer);
begin
  inherited;
end;

procedure TSquare.Store;
begin
  WriteLn('inherited');
end;

procedure TSmallSquare.Store;
begin
end;

procedure TNumbers.Put(AValue: Integer);
begin
  inherited;
end;
''')
# another TShape: what comes from it is not the first one's
unit('Other', '''type
  TShape = class
  end;

  TOtherCircle = class(TShape)
    Z: Integer;
  end;
''')

asked = [['Base.TShape', '--json'], ['Base.TShape.Store', '--json'], ['Base.TShape.Draw', '--json'], ['TSquare.Size', '--json'], ['IDrawn', '--json'],
         ['IDrawn.Draw', '--json'], ['TBox', '--json'], ['TBox<T>', '--json'], ['TBox<T>.Put', '--json'], ['Base.TShape', '--json', '--depth=1'],
         ['TSmallSquare', '--json'], ['Base.TShape.Nothing'], ['TObject'], ['TNoSuch'], ['Base.TShape'], ['Base.TShape.Store'], ['TShape', '--depth=x'],
         ['TCustomTabControl', '--json'], ['TComponent']]
with ThreadPoolExecutor(6) as pool:
    answers = dict(zip([' '.join(words) for words in asked], pool.map(lambda words: lumi(*words), asked)))


def doc(words):
    code, text = answers[words + ' --json']
    if code != 0:
        check(False, words, text)
        return {}
    return json.loads(text)


def members(words):
    return {(each['class'], each['line'] and each['declaration']): each for each in doc(words).get('below', [])}


shape = doc('Base.TShape')
check(tree(shape) == {'TCircle': {}, 'TInProgram': {}, 'TSquare': {'TSmallSquare': {}}},
      'the types below: through another name for it, of the program; not a namesake\'s', tree(shape))
check(shape.get('emptyPrivate') == 1, 'an empty class of an implementation is only counted', shape)
check('Other.TShape' in shape.get('alsoIn', []), 'the namesake is said', shape.get('alsoIn'))

store = {each['class']: each for each in doc('Base.TShape.Store')['below']}
check(set(store) == {'TCircle', 'TSquare', 'TSmallSquare'}, 'a member: the classes that declare it', set(store))
check(store['TCircle']['directives'] == 'override' and store['TCircle']['callsInherited'] is True, 'an override that calls inherited', store['TCircle'])
check(store['TSquare']['directives'] == 'reintroduce' and store['TSquare']['callsInherited'] is False, 'the word in a string is no call', store['TSquare'])
check('directives' not in store['TSmallSquare'], 'one that hides it has no directive', store['TSmallSquare'])

draw = doc('Base.TShape.Draw')
check(draw['above'][0]['directives'] == 'virtual abstract' and 'callsInherited' not in draw['above'][0], 'an abstract method', draw['above'])
both = [(each['declaration'], each['callsInherited']) for each in draw['below'] if each['class'] == 'TSquare']
check(both == [('Draw', False), ('Draw(AScale: Integer)', True)], 'of overloads each has its own body', both)

size = doc('TSquare.Size')
check([each['visibility'] for each in size['above']] == ['published', 'protected'], 'a property: where it is published', size['above'])

drawn = doc('IDrawn')
check(tree(drawn) == {'TSquare': {'TSmallSquare': {}}}, 'an interface: a class that names it again is below the one that has it', tree(drawn))
check([each['class'] for each in doc('IDrawn.Draw')['below']] == ['TSquare', 'TSquare'], 'its method: where it is implemented', doc('IDrawn.Draw'))

check(tree(doc('TBox')) == {'TPlain': {}} and tree(doc('TBox<T>')) == {'TNumbers': {}}, 'TBox is not TBox<T>',
      (tree(doc('TBox')), tree(doc('TBox<T>'))))
check(doc('TBox<T>.Put')['below'][0]['callsInherited'] is True, 'a method of a generic type', doc('TBox<T>.Put'))
code, text = answers['Base.TShape --json --depth=1']
below = {each['name']: each.get('more') for each in json.loads(text)['below']}
check(below == {'TCircle': None, 'TInProgram': None, 'TSquare': 1}, '--depth: how many are left out', below)
check([each['name'] for each in doc('TSmallSquare')['ancestors']] == ['TSquare', 'TShape'], 'the ancestors, through another name',
      doc('TSmallSquare')['ancestors'])

for words, says in [('Base.TShape.Nothing', 'has a member Nothing'), ('TObject', 'everything comes from it'), ('TNoSuch', 'no type TNoSuch')]:
    code, text = answers[words]
    check(code == 1 and says in text, words + ': refused', text)
check(answers['TShape --depth=x'][0] == 2, '--depth needs a number', answers['TShape --depth=x'])

code, text = answers['Base.TShape']
check(code == 0 and '  TSquare  Middle.pas:' in text and '[IDrawn]' in text, 'the tree to read', text)
code, text = answers['Base.TShape.Store']
check('Store; override  protected  Middle.pas:' in text and 'calls inherited' in text, 'the members to read', text)

tabs = tree(doc('TCustomTabControl'))
check('TTabControl' in tabs and 'TPageControl' in tabs, 'the platform\'s types', tabs)
code, text = answers['TComponent']
check('levels shown' in text and len(text) < 40000, 'of many types the first levels only', len(text))

print('HIERARCHY ' + ('OK' if not failures else 'FAILED: ' + ', '.join(failures)))
sys.exit(1 if failures else 0)
