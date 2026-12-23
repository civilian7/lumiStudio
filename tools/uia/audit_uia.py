"""Which of the palette's visual components describe themselves to UI Automation (IAccessibleControl, or the
Automation* methods of Vcl.Base.Controls)?  Static: class declarations of source\\**\\*.pas, the classes the *Reg.pas
register on the palette.  Prints the visual ones with no accessibility, by unit.
  python -X utf8 tools\\uia\\audit_uia.py [--all]
  python -X utf8 tools\\uia\\audit_uia.py --gen tests\\uia\\UiaAudit.pas   the program tests\\ide\\uia_audit.py runs: one
    of each registered visual control on a form, whose UIA tree it then reads"""
import re, sys, pathlib
root = pathlib.Path(__file__).resolve().parents[2] / 'source'
decl = re.compile(r'^\s*(T\w+)\s*=\s*class\s*(?:\(\s*([^)]*)\))?\s*(?:;|$)', re.M)
classes = {}   # short name -> (unit, parents, text)
for f in root.rglob('*.pas'):
    text = f.read_text(encoding='utf-8-sig', errors='replace')
    unit = f.stem
    for m in decl.finditer(text):
        name, parents = m.group(1), m.group(2)
        if parents is None:
            continue   # forward declaration  TFoo = class;
        # the class body, up to its 'end;' at the same indentation
        start = m.end()
        end = text.find('\n  end;', start)
        body = text[start:end if end > 0 else start + 200000]
        following = re.search(r'^\s*T\w+\s*=\s*(?:class|record|interface)\b', body, re.M)
        if following:
            body = body[:following.start()]
        classes.setdefault(name, (unit, [p.strip().split('.')[-1] for p in parents.split(',')], body))

def ancestors(name, seen=None):
    seen = seen if seen is not None else set()
    if name in seen:
        return seen
    seen.add(name)
    if name not in classes:
        return seen
    for parent in classes[name][1]:
        ancestors(parent, seen)
    return seen

def is_control(name):
    chain = ancestors(name)
    return bool(chain & {'TControl', 'TWinControl', 'TCustomControl', 'TGraphicControl'}) or any(
        c in chain for c in ('TCustomControl',))

def accessible(name):
    chain = ancestors(name)
    if 'IAccessibleControl' in chain:
        return True
    # the Automation* methods of a control (Vcl.Base): AutomationKind overridden somewhere on the way
    for c in chain:
        if c in classes and re.search(r'\bAutomationKind\b', classes[c][2]) and c != 'TControl':
            return True
    return False

registered = {}
for f in root.rglob('*Reg.pas'):
    text = f.read_text(encoding='utf-8-sig', errors='replace')
    for m in re.finditer(r"RegisterComponents\(\s*'([^']*)'\s*,\s*\[(.*?)\]\s*\)", text, re.S):
        for item in re.split(r'[,\s]+', m.group(2).strip()):
            if item:
                registered[item.split('.')[-1]] = m.group(1)

visual = [n for n in sorted(registered) if n in classes and is_control(n) and not n.endswith('Dialog')]
missing = [n for n in visual if not accessible(n)]
unknown = [n for n in sorted(registered) if n not in classes]
by_unit = {}
for n in missing:
    by_unit.setdefault(classes[n][0], []).append(n)
print(f'{len(registered)} registered, {len(visual)} visual controls, {len(visual) - len(missing)} accessible, {len(missing)} not')
for unit in sorted(by_unit):
    print(f'  {unit}: {", ".join(by_unit[unit])}')
if unknown:
    print('registered but no class declaration found (not checked): ' + ', '.join(unknown))
if '--all' in sys.argv:
    print('accessible: ' + ', '.join(n for n in visual if accessible(n)))
if '--gen' in sys.argv:
    target = pathlib.Path(sys.argv[sys.argv.index('--gen') + 1])
    units = sorted({classes[n][0] for n in visual} - {'Vcl.Base.Controls', 'Vcl.Base.Forms'})
    lines = ['// Made by tools\\uia\\audit_uia.py --gen: one of each registered visual control on a form.',
             'program UiaAudit;', '', '{$APPTYPE GUI}', '', 'uses', '  SysUtils, Classes, System.TypInfo, Vcl.Base.Controls, Vcl.Base.Forms,',
             '  ' + ',\n  '.join(units) + ';', '', 'type', '  TControlClass = class of TControl;', '',
             'var', '  Form: TForm;', '  Log: TStringList;', '  Index: Integer;', '',
             'procedure Add(AClass: TControlClass);', 'begin', '  try',
             '    var Control := AClass.Create(Form);', "    Control.Name := Copy(AClass.ClassName, 2, 100);",
             '    Control.Parent := Form;', '    Control.SetBounds(8 + (Index mod 4) * 220, 8 + (Index div 4) * 70, 200, 60);',
             '    Inc(Index);', '  except', "    on E: Exception do Log.Add(AClass.ClassName + ': ' + E.Message);", '  end;', 'end;', '',
             'type', '  THandlers = class', '    procedure Click(Sender: TObject);', '  end;', '',
             'procedure THandlers.Click(Sender: TObject);', 'begin',
             "  SetStrProp(Sender, GetPropInfo(Sender, 'Caption'), 'Clicked');", 'end;', '',
             'var', '  Handlers: THandlers;', '',
             'procedure SetData;', 'var', '  Node: TTreeNode;', 'begin',
             "  TButton(Form.FindComponent('Button')).OnClick := Handlers.Click;",
             "  for var Text in ['one', 'two', 'three'] do TListItem(TListBox(Form.FindComponent('ListBox')).Items.Add).Caption := Text;",
             "  Node := TTreeNode(TTreeView(Form.FindComponent('TreeView')).RootNodes.Add);", "  Node.Text := 'parent';",
             "  Node.AddChild('child');",
             "  TSlider(Form.FindComponent('Slider')).Max := 100;",
             "  for var K := 4 to 40 do TListItem(TListBox(Form.FindComponent('ListBox')).Items.Add).Caption := 'row ' + IntToStr(K);",
             "  for var Text in ['red', 'green', 'blue'] do TComboBox(Form.FindComponent('ComboBox')).Items.Add(Text);",
             "  TGrid(Form.FindComponent('Grid')).Columns.AddColumn('first');",
             "  TGrid(Form.FindComponent('Grid')).Columns.AddColumn('second');",
             "  TGrid(Form.FindComponent('Grid')).RowCount := 3;", "  TGrid(Form.FindComponent('Grid')).Cells[0, 1] := 'cell';",
             '  { two pages, a button on each: the tree has the tabs and what the open page holds }',
             "  for var PageName in ['Open', 'Closed'] do", '  begin',
             "    var Page := TPageControl(Form.FindComponent('PageControl')).AddTab(PageName);",
             '    var Inside := TButton.Create(Form);', "    Inside.Name := 'On' + PageName;", '    Inside.Parent := Page;', '  end;',
             "  TPageControl(Form.FindComponent('PageControl')).TabIndex := 0;",
             'end;', '',
             'procedure SetSample;', 'var', '  Done: TStringList;', '  I: Integer;', '  Info: PPropInfo;', 'begin',
             '  Done := TStringList.Create;', '  for I := 0 to Form.ComponentCount - 1 do', '  begin',
             "    for var Prop in ['Caption', 'Text'] do", '    begin', '      Info := GetPropInfo(Form.Components[I], Prop);',
             '      if (Info <> nil) and (Info^.PropType^.Kind in [tkString, tkLString, tkUString, tkWString]) then',
             '      begin', "        SetStrProp(Form.Components[I], Info, 'Sample');",
             '        { a control may refuse it: the PIN boxes take digits }',
             "        if GetStrProp(Form.Components[I], Info) = 'Sample' then",
             "          Done.Add(Form.Components[I].ClassName + '=' + Prop);", '        Break;', '      end;', '    end;', '  end;',
             "  Done.SaveToFile(ChangeFileExt(ParamStr(0), '.set'));", 'end;', '',
             'begin', '  Log := TStringList.Create;', '  Application.Initialize;',
             '  { beside the screen and deaf to the keyboard: what the user types meanwhile stays out of the boxes }',
             '  Application.Unattended := True;',
             '  Application.CreateForm(TForm, Form);', "  Form.Caption := 'UiaAudit';", '  Form.SetBounds(0, 0, 940, 1400);']
    for n in visual:
        lines.append(f'  Add({n});')
    # what the audit reads back: the caption or text each control that publishes one says
    lines.append('  SetSample;')
    lines.append('  Handlers := THandlers.Create;')
    lines.append('  SetData;')
    lines += ['  Log.SaveToFile(ChangeFileExt(ParamStr(0), \'.log\'));', '  Application.Run;', 'end.', '']
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text('\n'.join(lines), encoding='utf-8')
    print(f'{target}: {len(visual)} controls')
    sys.exit(0)
sys.exit(1 if missing else 0)
