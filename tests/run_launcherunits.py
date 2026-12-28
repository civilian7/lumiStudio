"""The launcher's units (source/vcl/Launcher) come with the library, in the package vcllauncher: a program that shows its
updates, and its launcher, build with no source of them on "paths". The projects of 0.4.0 name ../lumi/tools/launcher/src
there and a syntax definition of a checkout beside them; with neither folder there, as with an installed lumiStudio, they
build too and nothing is said of it.

python -I tests\\run_launcherunits.py
Prints LAUNCHER UNITS OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
os.environ['PATH'] = str(ROOT / 'bin') + os.pathsep + os.environ.get('PATH', '')
WORK = ROOT / 'out' / 'tests' / 'launcherunits-work'
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def build(folder):
    run = subprocess.run([str(LUMI), 'build', str(folder), '--json'], capture_output=True, timeout=600, creationflags=FLAGS)
    lines = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    try:
        return run.returncode, [d.get('message') for d in json.loads(lines[-1]).get('diagnostics', [])]
    except (IndexError, ValueError):
        return run.returncode, lines


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode('utf-8'))


def project(folder, source, **settings):
    write(folder / f'{folder.name}.lumiproj', json.dumps({'main': f'{folder.name}.fpr', 'outputDir': 'out',
                                                          'paths': ['../lumi/tools/launcher/src'], **settings}))
    write(folder / f'{folder.name}.fpr', source)


APP = '''program %s;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Classes, Winapi.Windows, System.Lang, Launcher.Texts, Launcher.Client, Launcher.Prompt, Launcher.Chip,
  Launcher.Sponsor, Launcher.TitleTools;

begin
  ChangeLanguage('en');
  Writeln(SRes(@SUpdateInstall));
  Writeln(TUpdateChip.ClassName, ' ', TProgramChip.ClassName, ' ', TSponsorButton.ClassName, ' ', TTitleTools.ClassName);
  var Syntax := autofree TResourceStream.Create(HInstance, 'SYNTAX', RT_RCDATA);
  Writeln(Syntax.Size);
end.
'''

LAUNCHER = '''program launcherprogram;

{$APPTYPE GUI}

uses
  Launcher;

begin
  var Settings: TLauncherSettings;
  Settings.Title := 'Sample';
  Settings.ExeName := 'Sample.exe';
  Settings.Repository := 'owner/sample';
  Settings.TagPrefix := 'v';
  Settings.AssetPrefix := 'Sample';
  RunLauncher(Settings);
end.
'''

shutil.rmtree(WORK, ignore_errors=True)
syntax = 'source/vcl/TextEditor/Highlighters/JSON.json'
size = (ROOT / syntax).stat().st_size
for name, packages in [('linkedapp', False), ('packagesapp', True)]:
    folder = WORK / name
    project(folder, APP % name, runtimePackages=packages, resources=[{'file': '../lumi/' + syntax, 'name': 'SYNTAX'}])
    code, messages = build(folder)
    check(code == 0 and not messages, f'{name}: builds, and nothing is said of the folders that are not there', messages)
    program = folder / 'out' / f'{name}.exe'
    said = subprocess.run([str(program)], capture_output=True, timeout=60, creationflags=FLAGS) if program.exists() else None
    lines = said.stdout.decode('utf-8', 'replace').splitlines() if said else []
    check(lines == ['Update', 'TUpdateChip TProgramChip TSponsorButton TTitleTools', str(size)] and said.returncode == 0,
          f'{name}: the units, their English texts and the syntax definition are in it', lines)
    check(program.exists() and (b'vcllauncher' in program.read_bytes()) == packages,
          f'{name}: {"runs on" if packages else "does without"} the package')

folder = WORK / 'launcherprogram'
project(folder, LAUNCHER, appType='gui', runtimePackages=False, optimize=True, optimization=2, stripSymbols=True)
code, messages = build(folder)
check(code == 0 and not messages, 'launcher: builds', messages)
program, info = folder / 'out' / 'launcherprogram.exe', folder / 'info.json'
if program.exists():
    subprocess.run([str(program), f'--launcher-info={info}'], timeout=60, creationflags=FLAGS)
check(info.exists() and json.loads(info.read_text(encoding='utf-8-sig')).get('assetPrefix') == 'Sample', 'launcher: runs')
# 2.4 MB; with the visual library linked it would be several times that
check(program.exists() and program.stat().st_size < 3_000_000, 'launcher: stays small, without the visual library',
      program.exists() and program.stat().st_size)

# a file that is nowhere is still said, by the name the project gives it
folder = WORK / 'nofile'
project(folder, 'program nofile;\n\nbegin\nend.\n', resources=[{'file': '../lumi/source/none.json', 'name': 'NONE'}])
code, messages = build(folder)
check(code != 0 and any('none.json' in (m or '') for m in messages), 'a resource that is nowhere is an error', messages)

print('LAUNCHER UNITS OK' if not failures else f'{len(failures)} failed: {failures}')
sys.exit(1 if failures else 0)
