"""What lumi build's form check runs of a program: the units' initialization, and nothing after it - no line of the program,
no constructor, Loaded or OnCreate of a form, no finalization, no window. A program that registers a style sheet in its own
lines runs up to its first form. What waits in an initialization is not on the user's screen.

python -I tests\\run_formcheck.py
Prints FORM CHECK OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
WORK = ROOT / 'out' / 'tests' / 'formcheck-work'
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode('utf-8'))


# each step of the program leaves its name in trace.txt
TRACE = '''unit Trace;

interface

procedure Say(const AText: string);

implementation

uses
  System.SysUtils, System.IOUtils;

procedure Say(const AText: string);
begin
  TFile.AppendAllText('%s', AText + #10);
end;

end.
'''

UNIT = '''unit MainUnit;

interface

uses
  System.Classes, Vcl.Forms, Vcl.Buttons;

type
  TMainForm = class(TForm)
    Go: TButton;
    procedure FormCreate(Sender: TObject);
  protected
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  MainForm: TMainForm;

implementation

uses
  Trace;

{$R *.form}

constructor TMainForm.Create(AOwner: TComponent);
begin
  Say('constructor');
  inherited;
end;

procedure TMainForm.Loaded;
begin
  inherited;
  Say('loaded');
end;

procedure TMainForm.FormCreate(Sender: TObject);
begin
  Say('oncreate');
end;

initialization
  Say('initialization ' + GetDesktop);

finalization
  Say('finalization');

end.
'''

DESKTOP = '''
function GetUserObjectInformationW(AObject: THandle; AIndex: Integer; AInfo: Pointer; ALength: DWORD; ANeeded: Pointer): LongBool;
  stdcall; external 'user32.dll';
function GetThreadDesktop(AThread: DWORD): THandle; stdcall; external 'user32.dll';

function GetDesktop: string;
begin
  var Name: array[0..99] of WideChar;
  var Needed: DWORD := 0;
  GetUserObjectInformationW(GetThreadDesktop(GetCurrentThreadId), 2 { UOI_NAME }, @Name[0], SizeOf(Name), @Needed);
  Result := string(UnicodeString(PWideChar(@Name[0])));
end;
'''
UNIT = UNIT.replace('uses\n  Trace;\n\n{$R *.form}\n', 'uses\n  Winapi.Windows, Trace;\n\n{$R *.form}\n' + DESKTOP)

FORM = '''format 1

form MainForm: TMainForm {
  OnCreate = FormCreate
  Go: TButton {
    %s = "Go"
  }
}
'''


def project(name, lines, prop='Caption', uses=''):
    folder = WORK / name
    trace = folder / 'trace.txt'
    write(folder / 'App.lumiproj', json.dumps({'main': 'App.fpr'}))
    write(folder / 'App.fpr', f'program App;\n\nuses\n  Vcl.Forms,{uses}\n  Trace,\n  MainUnit;\n\nbegin\n{lines}end.\n')
    write(folder / 'Trace.pas', TRACE % trace)
    write(folder / 'MainUnit.pas', UNIT)
    write(folder / 'MainUnit.form', FORM % prop)
    try:
        run = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'build', str(folder), '--json'], capture_output=True, timeout=600,
                             creationflags=FLAGS)
        out = run.stdout.decode('utf-8', 'replace')
        code = run.returncode
    except subprocess.TimeoutExpired:
        out, code = 'the build did not end', -1
    steps = trace.read_text(encoding='utf-8').split('\n')[:-1] if trace.exists() else []
    return code, out, steps


shutil.rmtree(WORK, ignore_errors=True)

# Delphi's own way: the form made without Application.CreateForm, and shown
code, out, steps = project('direct', "  Say('program');\n  MainForm := TMainForm.Create(nil);\n  MainForm.Show;\n")
check(code == 0, 'a program that makes its form itself builds', out)
check(len(steps) == 1 and steps[0].startswith('initialization '), 'only the units are initialized', steps)
check(len(steps) > 0 and not steps[0].endswith(' Default'), "not on the user's desktop", steps)

code, out, steps = project('usual', "  Say('program');\n  ShowMessage('Hello');\n  Application.Initialize;\n"
                           '  Application.CreateForm(TMainForm, MainForm);\n  Application.Run;\n', uses=' Vcl.Dialogs,')
check(code == 0 and len(steps) == 1, 'a message box before the first form is not reached', (code, steps, out))

# the check still checks
code, out, steps = project('wrong', '  Application.CreateForm(TMainForm, MainForm);\n  Application.Run;\n', prop='Captoin')
check(code != 0 and 'LUMI1002' in out, 'a property that is not there is told', (code, out))

# a style sheet the program registers itself: its lines run, up to the first form
STYLE = "  RegisterAppStyle('#Go { colr: red; }', 'app.css');\n  Say('program');\n"
for name, first in (('style', '  Application.CreateForm(TMainForm, MainForm);\n'),
                    ('styledirect', '  MainForm := TMainForm.Create(nil);\n  MainForm.Show;\n'),
                    ('stylemessage', "  ShowMessage('Hello');\n")):
    code, out, steps = project(name, STYLE + first + "  Say('after');\n", uses=' Vcl.Styles, Vcl.Dialogs,')
    check(code != 0 and 'app.css' in out and 'LUMI2' in out, name + ': the sheet of the program is checked', (code, out))
    check([step.split(' ')[0] for step in steps if step != 'constructor'] == ['initialization', 'program'],
          name + ': nothing after the first form or message', steps)

# a server beside a tool's unit that writes a form program out: the name in a string or a comment registers nothing
for name, body, forms in (('template', "// RegisterAppStyle\n{ RegisterFormStyle }\nconst\n  T = 'RegisterAppStyle(it''s)';\n  M = '''\n    it's RegisterFormText\n    ''';\n", False),
                          ('call', "procedure Go;\nbegin\n  RegisterAppStyle('');\nend;\n", True)):
    folder = WORK / name
    write(folder / 'Server.fpr', "program Server;\n\n{$APPTYPE CONSOLE}\n\nuses\n  System.SysUtils;\n\nbegin\n  Writeln('up');\nend.\n")
    write(folder / 'Server.lumiproj', '{ "main": "Server.fpr" }')
    write(folder / 'Tool.pas', 'unit Tool;\n\ninterface\n\nimplementation\n\n' + body + '\nend.\n')
    run = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'build', str(folder)], capture_output=True, timeout=300, creationflags=FLAGS)
    made = list((folder / 'out').rglob('LumiForms_*.pas'))
    check(run.returncode == 0 and bool(made) == forms, name + ': the forms\' unit', (run.returncode, made, run.stdout[-300:]))

shutil.rmtree(WORK, ignore_errors=True)
print('FORM CHECK ' + ('FAILED: ' + ', '.join(failures) if failures else 'OK'))
sys.exit(1 if failures else 0)
