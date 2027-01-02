"""lumi migrate: Delphi's forms and units as the platform's - the expected text, the binary form of the same, what is told and
what is not touched - and the rules against the schema of the form files.

python -I tests\\run_migrate.py [lumi's folder]     (default bin)
Prints MIGRATE OK, exit code 0, when every check passes. --accept writes the expected text anew."""

from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LEFT_BEFORE = set(Path(tempfile.gettempdir()).glob('lumi-migrate-*'))
ARGUMENTS = [argument for argument in sys.argv[1:] if not argument.startswith('--')]
BIN = Path(ARGUMENTS[0]).resolve() if ARGUMENTS else ROOT / 'bin'
SAMPLES = ROOT / 'tests' / 'migrate'
WORK = ROOT / 'out' / 'tests' / 'migrate-work'
failures = []


def check(ok, name, detail=''):
    sys.stdout.write(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else '') + '\n')
    if not ok:
        failures.append(name)


def lumi(*arguments):
    run = subprocess.run([str(BIN / 'lumi.exe'), *map(str, arguments), '--json'], capture_output=True, timeout=300)
    return run.returncode, json.loads(run.stdout.decode('utf-8', errors='replace').strip().splitlines()[-1])


def source(folder, files):
    """a Delphi project's folder: {name: text or bytes}"""
    path = WORK / folder
    path.mkdir(parents=True, exist_ok=True)
    for name, text in files.items():
        (path / name).parent.mkdir(parents=True, exist_ok=True)
        (path / name).write_bytes(text if isinstance(text, bytes) else text.encode('utf-8'))
    return path


def form(name, body='', kind='object', ppi=96):
    return (f'{kind} {name}: T{name}\n  ClientHeight = 125\n  ClientWidth = 250\n  PixelsPerInch = {ppi}\n'
            f'{body}end\n')


def subjects(result, grade):
    return {note['subject'] for note in result['migrate'].get('notes', []) if note['grade'] == grade}


shutil.rmtree(WORK, ignore_errors=True)
# lumi's runs do not depend on each other: started where their sources are written, awaited where they are checked
pool = ThreadPoolExecutor(4)


def start(*arguments):
    return pool.submit(lumi, *arguments)


sections = []


def side_by_side(section):
    """a part of the checks that needs nothing of the others: started here, awaited at the end"""
    sections.append(pool.submit(section))
    return section


text = source('text', {'Order.dfm': (SAMPLES / 'Order.dfm').read_bytes()})
binary = source('binary', {'Order.dfm': (SAMPLES / 'Order.binary.dfm').read_bytes()})
project = source('project', {
    'Base.dfm': form('BaseForm', '  object Shut: TButton\n    Left = 10\n    Top = 10\n    Width = 75\n    Height = 25\n  end\n'),
    'Base.pas': 'unit Base; interface type TBaseForm = class(TForm) Shut: TButton; end; implementation end.',
    'sub/Child.dfm': form('ChildForm', "  inherited Shut: TButton\n    Caption = 'Close'\n  end\n", 'inherited'),
    'sub/Child.pas': 'unit Child; interface type { TChildForm = class(TWrong) } TChildForm = class(TBaseForm) end; implementation end.',
    'Lines.dfm': form('LinesFrame'),
    'Lines.pas': 'unit Lines; interface type TLinesFrame = class(TFrame) end; implementation end.',
    'Host.dfm': form('HostForm', '  inline Lines1: TLinesFrame\n    Left = 1\n    Top = 2\n    Width = 30\n    Height = 40\n  end\n'),
    '__history/Old.dfm': 'nonsense', 'Win32/Debug/Old.dfm': 'nonsense'})
label = '  object Text: TLabel\n    Left = 10\n    Top = 20\n    Width = 100\n    Height = 25\n    Caption = %s\n  end\n'
scaled = source('scaled', {'Big.dfm': form('Big', label % "'x'", ppi=120), 'Korean.dfm': form('Korean', label % "'주문'").encode('cp949')})
broken = source('broken', {'Cut.dfm': 'object Cut: TCut\n  Caption = \'x\'\n', 'Good.dfm': form('Good')})
# ShopLabels: a component of their own, in the project
third = source('third', {'ShopLabels.pas': 'unit ShopLabels; interface uses Vcl.StdCtrls; type TShopLabel = class(TBaseShopLabel) end; '
    'TBaseShopLabel = class(Vcl.StdCtrls.TCustomLabel) property Glow: TColor; end; implementation end.', 'Main.dfm': form('Main',
    '  object Title: TShopLabel\n    Left = 1\n    Top = 2\n    Width = 30\n    Height = 14\n'
    "    Caption = 'x'\n    Glow = clRed\n    Layout = tlCenter\n  end\n"
    '  object Closed: TVendorDBTextEdit\n    Left = 1\n    Top = 30\n    Width = 30\n    Height = 14\n    Frame.Kind = fkFlat\n  end\n'
    '  object Grid: TDBGrid\n    Left = 1\n    Top = 50\n    Width = 90\n    Height = 40\n    Options = [dgEditing, dgColLines, dgRowSelect]\n'
    "    Columns = <\n      item\n        Expanded = False\n        FieldName = 'ID'\n        Title.Caption = 'No'\n        Width = 60\n      end>\n  end\n"
    "  object Kinds: TRadioGroup\n    Left = 1\n    Top = 95\n    Width = 90\n    Height = 20\n    Items.Strings = (\n      'a'\n      'b')\n  end\n")})
third_run = start('migrate', third, f'--out={WORK / "third-out"}')
text_run = start('migrate', text, f'--out={WORK / "text-out"}')
binary_run = start('migrate', binary, f'--out={WORK / "binary-out"}')
project_run = start('migrate', project, f'--out={WORK / "project-out"}')
scaled_run = start('migrate', scaled, f'--out={WORK / "scaled-out"}', '--codepage=949')
broken_run = start('migrate', broken, '--check')
refused_run = start('migrate', text)
with_project = source('with', {
    'Main.dfm': form('Main', '  object Grid: TStringGrid\n    Left = 1\n    Top = 1\n    Width = 90\n    Height = 40\n  end\n'
                             '  object Kind: TComboBox\n    Style = csOwnerDrawFixed\n    Left = 1\n    Top = 50\n    Width = 90\n    Height = 21\n  end\n'),
    'Main.pas': 'unit Main; interface uses Windows, Classes, Forms, Grids, StdCtrls, Jpeg; type TMain = class(TForm) Grid: TStringGrid; Kind: TComboBox; '
                'procedure Fill; end; implementation {$R *.dfm}\nprocedure TMain.Fill; var Total: Integer; Photo: TJPEGImage; begin\n'
                'with Grid do begin Total := 3; Width := Total; ColWidths[0] := 40; end;\nwith Self.Grid do RowHeights[0] := 20;\nwith Self.Grid do NoMemberOfOurs := 20; NoNameAtAll := 1;\n'
                'with Kind do Style := csDropDownList;\nPhoto := TJPEGImage.Create; Photo.Free; end; end.'})
with_run = start('migrate', with_project, f'--out={WORK / "with-out"}')
coded = source('coded', {'Coded.dpr': 'program Coded; uses Windows, Classes, IniFiles, Registry; var Data: TWMCopyData; Ini: TIniFile; Keys: TRegistry; begin '
    "Ini := TIniFile.Create('x.ini'); Ini.Free; Keys := TRegistry.Create; Keys.Free; "
    "Data.Msg := 1; end."})
coded_run = start('migrate', coded, '--adapters', f'--out={WORK / "coded-out"}')
# a package: the units it names, those they use, and the packages of the platform they come from
# a red point, as a .dfm has a TPicture: the class, the size, the file
red_point = (b'BM' + struct.pack('<IHHI', 58, 0, 0, 54) + struct.pack('<IiiHHIIiiII', 40, 1, 1, 1, 24, 0, 4, 0, 0, 0, 0) + bytes([0, 0, 255, 0]))
red_picture = (b'\x07TBitmap' + struct.pack('<I', len(red_point)) + red_point).hex().upper()
packaged = source('package', {
    'Orders.dpk': "package Orders;\n{$R *.res}\n{$RUNONLY}\nrequires rtl, vcl, VendorPackage;\ncontains\n  OrderMain in 'OrderMain.pas' {OrderForm},\n"
                  "  Gone in 'Gone.pas'; { a note }\nend.\n",
    'OrderMain.dfm': form('OrderForm', '  object Grid: TDBGrid\n    Left = 1\n    Top = 1\n    Width = 90\n    Height = 40\n  end\n'
                          '  object Note: TVendorNote\n    Left = 1\n    Top = 50\n    Width = 90\n    Height = 20\n    Margins.Left = 1\n    Edge = 5\n'
                          '    Marks = <>\n    Size.Values = (\n      1.5\n      2)\n    Letters.Charset = HANGEUL_CHARSET\n  end\n'
                          '  object TVendorNote\n    Left = 1\n    Top = 75\n    Width = 90\n    Height = 20\n    Edge = 6\n  end\n'
                          '  object Stamp: TVendorImage\n    Left = 150\n    Top = 1\n    Width = 40\n    Height = 40\n    Align = alRight\n    Stretch = True\n'
                          '    OnClick = PagesChange\n    PictureOver.Data = {' + red_picture + '}\n  end\n'
                          '  object Secret: TEdit\n    Left = 1\n    Top = 100\n    Width = 90\n    Height = 20\n    PasswordChar = \'*\'\n  end\n'
                          '  object Kinds: TTabControl\n    Left = 200\n    Top = 50\n    Width = 40\n    Height = 40\n    MultiLine = True\n  end\n'
                          '  object Photo: TImage\n    Left = 100\n    Top = 1\n    Width = 40\n    Height = 40\n    OnMouseDown = PhotoMouseDown\n  end\n'
                          '  object Pages: TPageControl\n    Left = 100\n    Top = 50\n    Width = 90\n    Height = 40\n    OnChange = PagesChange\n  end\n'),
    'OrderMain.pas': 'unit OrderMain; interface uses Classes, Controls, Forms, StdCtrls, DBGrids, ExtCtrls, ComCtrls, VendorNotes, VendorImages, OrderSums; type TOrderForm = class(TForm) '
                     'Grid: TDBGrid; Note: TVendorNote; Stamp: TVendorImage; Secret: TEdit; Kinds: TTabControl; Photo: TImage; Pages: TPageControl; procedure PagesChange(Sender: TObject); '
                     'procedure PhotoMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer); end; '
                     'implementation {$R *.dfm}\nprocedure TOrderForm.PagesChange(Sender: TObject); begin Tag := 1; end;\n'
                     'procedure TOrderForm.PhotoMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer); begin Tag := X; end; end.',
    'OrderSums.pas': 'unit OrderSums; interface uses VendorOld; function Sum: Integer; implementation function Sum: Integer; begin Result := Old; end; end.'})
# a copy somebody kept: not the one the package is of
(packaged / 'backup').mkdir()
(packaged / 'backup' / 'OrderMain.pas').write_text('unit OrderMain; interface uses OrderKept; implementation end.', 'utf-8')
(packaged / 'backup' / 'OrderKept.pas').write_text('unit OrderKept; interface implementation end.', 'utf-8')
source('package', {
    # a unit with a TImage of its own, which is not the one VendorImages comes from
    'AFigures.pas': 'unit AFigures; interface type TFigure = class(TObject) end; TImage = class(TFigure) end; implementation end.',
    'VendorImages.pas': 'unit VendorImages; interface uses Classes, Graphics, ExtCtrls; type TVendorImage = class(TImage) private FOver: TPicture; '
                        'procedure SetOver(Value: TPicture); public constructor Create(AOwner: TComponent); override; destructor Destroy; override; '
                        'published property PictureOver: TPicture read FOver write SetOver; end; implementation '
                        'constructor TVendorImage.Create(AOwner: TComponent); begin inherited; FOver := TPicture.Create; end; '
                        'destructor TVendorImage.Destroy; begin FOver.Free; inherited; end; '
                        'procedure TVendorImage.SetOver(Value: TPicture); begin FOver.Assign(Value); end; end.',
    # Edge: the platform's class has none; the class between declares it
    'VendorNotes.pas': 'unit VendorNotes; interface uses Classes, Controls, Graphics; type TCustomVendorNote = class(TGraphicControl) private FEdge: Integer; '
                       'FMarks: TCollection; FLetters: TFont; public property Edge: Integer read FEdge write FEdge; property Letters: TFont read FLetters write FLetters; '
                       'property Marks: TCollection read FMarks write FMarks; end; '
                       'TVendorNote = class(TCustomVendorNote) published property Edge; property Letters; property Marks; end; '
                       ''
                       'implementation end.',
    'VendorOld.pas': 'unit VendorOld; {$IFDEF FPC}{$MODE DELPHI}{$ENDIF} interface function Old: Integer; implementation function Old: Integer; begin Result := 7; end; end.'})
packaged_run = start('migrate', packaged, '--adapters', f'--out={WORK / "package-out"}')
# Delphi's string grid: its rows count the titles, in the form and in the code
gridded = source('gridded', {
    'Gridded.dpr': "program Gridded; uses Forms, Main in 'Main.pas' {MainForm}; {$R *.res} begin Application.Initialize; "
                   'Application.CreateForm(TMainForm, MainForm); MainForm.Tell; end.',
    'Main.dfm': form('MainForm', '  object Grid: TStringGrid\n    Left = 1\n    Top = 1\n    Width = 390\n    Height = 140\n    ColCount = 3\n'
                                 '    BorderStyle = bsNone\n    DefaultRowHeight = 20\n    GridLineWidth = 0\n    RowCount = 4\n    Options = [goVertLine, goHorzLine, goEditing]\n    ScrollBars = ssVertical\n'
                                 '    OnSelectCell = GridSelectCell\n    OnDrawCell = GridDrawCell\n    ColWidths = (\n      40\n      -1\n      90)\n  end\n'),
    'Main.pas': 'unit Main; interface uses Windows, SysUtils, Classes, Graphics, Forms, Grids; '
                'type TCellEdit = class(TInplaceEdit) protected procedure KeyPress(var Key: Char); override; end; '
                'TRowGrid = class(TStringGrid) protected function CreateEditor: TInplaceEdit; override; end; '
                'TMainForm = class(TForm) Grid: TStringGrid; '
                'procedure GridSelectCell(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean); '
                'procedure GridDrawCell(Sender: TObject; ACol, ARow: Integer; Rect: TRect; State: TGridDrawState); public procedure Tell; end; '
                'var MainForm: TMainForm; implementation {$R *.dfm}\n'
                "procedure TCellEdit.KeyPress(var Key: Char); begin if Key = '.' then Key := ','; inherited KeyPress(Key); end;\n"
                'function TRowGrid.CreateEditor: TInplaceEdit; begin Result := TCellEdit.Create(Self); end;\n'
                'procedure TMainForm.GridSelectCell(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean); begin CanSelect := ARow <> 2; end;\n'
                'procedure TMainForm.GridDrawCell(Sender: TObject; ACol, ARow: Integer; Rect: TRect; State: TGridDrawState); begin\n'
                'if gdFixed in State then Grid.Canvas.Brush.Color := clRed; Grid.Canvas.TextRect(Rect, Rect.Left, Rect.Top, Grid.Cells[ACol, ARow]); end;\n'
                'procedure TMainForm.Tell; var Made: TRowGrid; Area: TGridRect; Lines: TStringList; I: Integer; begin Lines := TStringList.Create;\n'
                "Grid.Cells[0, 0] := 'Name'; Grid.Cells[0, 1] := 'tea'; Grid.RowCount := Grid.RowCount + 1; Grid.Cells[0, 4] := 'end';\n"
                'for I := 0 to Grid.ColCount - 1 do Lines.Add(IntToStr(Grid.ColWidths[I])); Lines.Add(IntToStr(Grid.ColWidths[99]));\n'
                'for I := 0 to Grid.RowCount - 1 do Lines.Add(IntToStr(I) + Grid.Cells[0, I]); Grid.Row := 1; Grid.Row := 2; Lines.Add(IntToStr(Grid.Row));\n'
                'Area.Left := 0; Area.Top := 3; Area.Right := 0; Area.Bottom := 4; Grid.Selection := Area; Lines.Add(IntToStr(Grid.Selection.Top));\n'
                "Made := TRowGrid.Create(Self); Made.Rows[1].CommaText := 'a,b'; Lines.Add(Made.Cells[1, 1] + Made.Cols[0][1]); Lines.SaveToFile(ParamStr(1)); Lines.Free; end; end."})
# a form on a library's form, with a property of that one
based = source('based', {
    'Based.dfm': 'object Based: TBased\n  ClientHeight = 125\n  ClientWidth = 250\n  PixelsPerInch = 96\n  ShopName = \'tea\'\nend\n',
    'Based.pas': 'unit Based; interface uses Forms, VendorForms; type TBased = class(TVendorForm) end; implementation {$R *.dfm} end.'})
based_run = start('migrate', based, '--adapters', f'--out={WORK / "based-out"}')
# a rich edit: Windows' own, with its formats
rich = source('rich', {
    'Rich.dpr': "program Rich; uses Forms, Main in 'Main.pas' {MainForm}; {$R *.res} begin Application.Initialize; "
                'Application.CreateForm(TMainForm, MainForm); MainForm.Tell; end.',
    'Main.dfm': form('MainForm', "  object Note: TRichEdit\n    Left = 1\n    Top = 1\n    Width = 200\n    Height = 90\n    Color = clInfoBk\n"
                                 "    Font.Charset = HANGEUL_CHARSET\n    Font.Color = clWindowText\n    Font.Height = -16\n    Font.Name = 'Tahoma'\n    Font.Style = []\n"
                                 "    ImeName = 'x'\n    Lines.Strings = (\n      'one'\n      'two')\n    ParentFont = False\n    ScrollBars = ssVertical\n    Zoom = 100\n    AlignWithMargins = True\n    Margins.Left = 12\n"
                                 '    OnChange = NoteChange\n  end\n'),
    'Main.pas': 'unit Main; interface uses Windows, Messages, SysUtils, Classes, Graphics, Controls, StdCtrls, Forms, ComCtrls; type TMainForm = class(TForm) Note: TRichEdit; '
                'procedure NoteChange(Sender: TObject); public Changes: Integer; procedure Tell; procedure Paint(Edit: TCustomRichEdit; Style: TNumberingStyle); end; '
                'var MainForm: TMainForm; implementation {$R *.dfm}\nprocedure TMainForm.NoteChange(Sender: TObject); begin Inc(Changes); end;\n'
                'procedure TMainForm.Paint(Edit: TCustomRichEdit; Style: TNumberingStyle); begin TRichEdit(Edit).Paragraph.Numbering := Style; end;\n'
                'procedure TMainForm.Tell; var Lines: TStringList; Kept: TMemoryStream; begin Lines := TStringList.Create; Kept := TMemoryStream.Create;\n'
                'Lines.Add(Note.Lines[1]); Lines.Add(IntToStr(Note.DefAttributes.Size)); Note.SelStart := Length(Note.Text);\n'
                "with Note do begin SelAttributes.Color := clRed; SelAttributes.Style := [fsBold]; Lines.Add('red'); end; Paint(Note, nsBullet);\n"
                'Note.Lines.SaveToStream(Kept); Note.Clear; Lines.Add(IntToStr(Note.Lines.Count)); Kept.Position := 0; Note.Lines.LoadFromStream(Kept);\n'
                "Note.SelStart := Note.FindText('red', 0, Length(Note.Text), [stMatchCase]); Note.SelLength := 3;\n"
                "Lines.Add(Note.SelText); if (Note.SelAttributes.Color = clRed) and (fsBold in Note.SelAttributes.Style) then Lines.Add('bold');\n"
                "SendMessage(Note.Handle, EM_SETSEL, 0, 3); Lines.Add(Note.SelText); if Changes > 0 then Lines.Add('changed');\n"
                'Lines.SaveToFile(ParamStr(1)); Kept.Free; Lines.Free; end; end.'})
rich_run = start('migrate', rich, '--adapters', f'--out={WORK / "rich-out"}')
gridded_run = start('migrate', gridded, '--adapters', f'--out={WORK / "gridded-out"}')
# check boxes and radio buttons: OnClick at a change in code, not while a form is read, a form that inherits either
ticked = source('ticked', {
    'Ticked.dpr': "program Ticked; uses Forms, Base in 'Base.pas' {BaseForm}, Main in 'Main.pas' {MainForm}; {$R *.res} begin Application.Initialize; "
                  'Application.CreateForm(TMainForm, MainForm); MainForm.Tell; end.',
    'Base.dfm': form('BaseForm', '  object Paid: TCheckBox\n    Left = 1\n    Top = 1\n    Width = 90\n    Height = 17\n    Color = clBtnFace\n    OnClick = Clicked\n  end\n'
                                 '  object Cash: TRadioButton\n    Left = 1\n    Top = 30\n    Width = 90\n    Height = 17\n    Checked = True\n    TabStop = True\n    OnClick = Clicked\n  end\n'
                                 '  object Card: TRadioButton\n    Left = 1\n    Top = 60\n    Width = 90\n    Height = 17\n    OnClick = Clicked\n  end\n'),
    'Base.pas': 'unit Base; interface uses SysUtils, Classes, Controls, StdCtrls, Forms; type TBaseForm = class(TForm) Paid: TCheckBox; Cash: TRadioButton; Card: TRadioButton; '
                'procedure Clicked(Sender: TObject); public Said: string; end; var BaseForm: TBaseForm; implementation {$R *.dfm}\n'
                "procedure TBaseForm.Clicked(Sender: TObject); begin Said := Said + TComponent(Sender).Name + ' '; end; end.",
    'Main.dfm': 'inherited MainForm: TMainForm\n  inherited Paid: TCheckBox\n    Checked = True\n    State = cbChecked\n  end\n'
                '  inherited Cash: TRadioButton\n    Checked = False\n    TabStop = False\n  end\n  inherited Card: TRadioButton\n    Checked = True\n    TabStop = True\n  end\nend\n',
    'Main.pas': 'unit Main; interface uses SysUtils, Classes, Controls, StdCtrls, Forms, Base; type TMainForm = class(TBaseForm) public procedure Tell; end; '
                'var MainForm: TMainForm; implementation {$R *.dfm}\n'
                'procedure TMainForm.Tell; var Lines: TStringList; Made: TCheckBox; begin Lines := TStringList.Create;\n'
                "if Paid.Checked and Card.Checked and not Cash.Checked then Said := Said + 'read '; Paid.Checked := False; Paid.Checked := False; Cash.Checked := True;\n"
                "Made := TCheckBox.Create(Self); Made.Name := 'Made'; Made.OnClick := Clicked; TCustomCheckBox(Made).Name := 'New'; Made.State := cbGrayed;\n"
                'Lines.Text := Said; Lines.SaveToFile(ParamStr(1)); Lines.Free; end; end.'})
ticked_run = start('migrate', ticked, '--adapters', f'--out={WORK / "ticked-out"}')
ticked_rows = source('ticked-rows', {
    'Rows.dfm': form('Rows', "  object Paid: TDBCheckBox\n    Left = 1\n    Top = 1\n    Width = 90\n    Height = 17\n    DataField = 'Paid'\n    ValueChecked = 'Y'\n    ValueUnchecked = 'False'\n  end\n"),
    'Rows.pas': 'unit Rows; interface uses SysUtils, Classes, Controls, StdCtrls, DBCtrls, Forms; type TRows = class(TForm) Paid: TDBCheckBox; procedure Mark; end; '
                'implementation {$R *.dfm} procedure TRows.Mark; begin Paid.Checked := True; end; end.',
    'RowsTest.dpr': "program RowsTest; uses Forms, Rows in 'Rows.pas' {Rows}; begin end."})
ticked_rows_run = start('migrate', ticked_rows, '--adapters', f'--out={WORK / "ticked-rows-out"}')
shop = WORK / 'shop'
shutil.copytree(SAMPLES / 'shop', shop)
# a second program in the folder of another, and a library's file
second = source('second', {
    'One.dpr': "program One;\n\nuses\n  Forms,\n  Shared in 'Shared.pas';\n\nbegin\n  Halt(Twice(1));\nend.\n",
    'Two.dpr': "program Two;\n\nuses\n  Shared in 'Shared.pas';\n\nbegin\n  Halt(Twice(2));\nend.\n",
    'Shared.pas': "unit Shared;\n\n{$I vendor.inc}\n{$I own.inc}\n\ninterface\n\nfunction Twice(A: Integer): Integer; // 두 배\n\n"
                  "implementation\n\nfunction Twice(A: Integer): Integer;\nbegin\n  Result := A * Factor;\nend;\n\nend.\n".replace(
                      'implementation\n', 'implementation\n\n{$I factor.inc}\n').encode('cp949'),
    'own.inc': '{$DEFINE OWN}\n', 'factor.inc': 'const\n  Factor = 2;\n'})
shop_run = start('migrate', shop, '--adapters', f'--out={WORK / "shop-out"}')
second_run = start('migrate', second, '--codepage=949', f'--out={WORK / "second-out"}')
schema_run = pool.submit(subprocess.run, [str(BIN / 'lumidesign.exe'), 'schema'], capture_output=True, timeout=300)

# 1. the text form, whole
code, result = text_run.result()
if not (WORK / 'text-out' / 'Order.form').exists():
    sys.exit(f'no form was written: {code} {result}')
made = (WORK / 'text-out' / 'Order.form').read_text('utf-8')
expected = SAMPLES / 'Order.expected.form'
if '--accept' in sys.argv:
    expected.write_text(made, 'utf-8', newline='\n')
check(made == expected.read_text('utf-8'), 'text .dfm: the expected form')
check(code == 3 and result['ok'], 'something left to a person: exit code 3', code)
check(result['migrate']['loadable'] == 1, 'the result loads in the designer', result['migrate']['notes'])
check(subjects(result, 'todo') == {'TThirdPartyBox'}, 'told: to do', subjects(result, 'todo'))
check(subjects(result, 'check') == {'TMainMenu', 'TMenuItem'}, 'told: to check', subjects(result, 'check'))
notes = {note['subject']: note for note in result['migrate']['notes']}
lines = (SAMPLES / 'Order.dfm').read_text('utf-8').splitlines()
check('TThirdPartyBox' in lines[notes['TThirdPartyBox']['line'] - 1], 'a note has its line in the .dfm')
check('Extra' in made.splitlines()[notes['TThirdPartyBox']['targetLine'] - 1], 'a note has its line in the .form')
picture = WORK / 'text-out' / 'Order.Logo.Picture.bmp'
check(picture.is_file() and picture.read_bytes()[:2] == b'BM' and picture.stat().st_size == 58, 'the picture is a file')
check((WORK / 'text-out' / 'migrate-report.md').is_file(), 'the report is beside the forms')
check((text / 'Order.dfm').read_bytes() == (SAMPLES / 'Order.dfm').read_bytes() and len(list(text.iterdir())) == 1,
      'the source is not touched')

# 2. the binary form of the same
binary_run.result()
check((WORK / 'binary-out' / 'Order.form').read_text('utf-8') == made, 'binary .dfm: the same form')

# 3. a project: a form of a form, a frame on a form, folders, Delphi's own folders
code, result = project_run.result()
check(code == 0 and result['migrate']['forms'] == 4, 'a project with nothing left: exit code 0', result)
child = (WORK / 'project-out' / 'sub' / 'Child.form').read_text('utf-8')
check('form ChildForm: TChildForm extends TBaseForm {' in child and '  inherited Shut {\n    Caption = "Close"' in child,
      'an inherited form names its base', child)
check('Lines1: TLinesFrame {' in (WORK / 'project-out' / 'Host.form').read_text('utf-8'), "the project's frame is a known class")

# 4. another resolution, another code page
scaled_run.result()
big = (WORK / 'scaled-out' / 'Big.form').read_text('utf-8')
check('Width = 200' in big and 'Bounds = (8, 16, 80, 20)' in big, 'made at 120 DPI: sizes at 96', big)
check('Caption = "주문"' in (WORK / 'scaled-out' / 'Korean.form').read_text('utf-8'), 'a text in a code page')

# 5. components: the project's own, and one of another maker's; the options of the tool that takes libraries too
code, result = third_run.result()
main = (WORK / 'third-out' / 'Main.form').read_text('utf-8')
check('  Title: TShopLabel {' in main and 'Glow = 255' in main and 'Layout = svaCenter' in main,
      'a component with its source: kept, by the rules of what it descends from', main)
check('// Closed: TVendorDBTextEdit {' in main and '//   Frame.Kind = fkFlat' in main, 'without its source: a comment', main)
check('DataField = "ID"' in main and 'Title = "No"' in main and 'DbOptions = [dgEditing]' in main and 'SelectionMode = smRow' in main and
      'ShowHeader = false' in main, "a data grid's columns and options", main)
check('Caption = "b"' in main, 'lines that are items here', main)
for option in ('--lib=C:\\Lib', '--table=x.json', '--rules=x.json', '--ask-delphi=x'):
    refused = subprocess.run([str(BIN / 'lumi.exe'), 'migrate', str(third), option, f'--out={WORK / "third-out2"}'], capture_output=True, timeout=30)
    check(refused.returncode == 2 and not (WORK / 'third-out2').exists(), f'no option {option.split("=")[0]}', (refused.returncode, refused.stdout, refused.stderr))

# 6. units: a whole project, which builds and does its work
code, result = shop_run.result()
check(result['ok'] and result['migrate']['units'] == 4 and not subjects(result, 'todo'), 'units: a project with nothing left to do',
      result.get('migrate', result))
for name in ('Main.pas', 'Prices.pas', 'ShopGrids.pas', 'ShopDesk.fpr'):
    made_unit = (WORK / 'shop-out' / name).read_text('utf-8')
    expected = SAMPLES / 'shop-expected' / name
    if '--accept' in sys.argv:
        expected.parent.mkdir(exist_ok=True)
        expected.write_text(made_unit, 'utf-8', newline='\n')
    check(made_unit == (expected.read_text('utf-8') if expected.is_file() else ''), f'units: the expected {name}')
code, result = lumi('build', WORK / 'shop-out')
check(code == 0, 'units: the project builds', result['diagnostics'])
if code == 0:
    said = WORK / 'shop.txt'
    subprocess.run([next((WORK / 'shop-out').rglob('ShopDesk.exe')), said], timeout=30)
    check(said.is_file() and said.read_text('utf-8-sig').split() == '4.50 1 2 . OrderSheet'.split(), 'units: the application does its work',
          said.read_text('utf-8-sig') if said.is_file() else 'nothing said')

code, result = with_run.result()
within = (WORK / 'with-out' / 'Main.pas').read_text('utf-8-sig')
check('Style := cbsDropDownList' in within, 'with: a value', within)
check({'TStringGrid.ColWidths', 'TStringGrid.RowHeights'} <= subjects(result, 'todo') and 'TStringGrid.Width' not in subjects(result, 'todo'),
      'with: members told as after a dot, others left alone', result['migrate']['notes'])
check('NoNameAtAll' in subjects(result, 'todo') and 'NoMemberOfOurs' not in subjects(result, 'todo'), 'with: a name may be a member of what stands there', subjects(result, 'todo'))
drawn_by_hand = (WORK / 'with-out' / 'Main.form').read_text('utf-8-sig')
check('Style = cbsOwnerDrawFixed' in drawn_by_hand and 'LUMI1002' not in subjects(result, 'todo'), 'a combo box drawn by hand', (drawn_by_hand, subjects(result, 'todo')))
check('TJPEGImage.Create' in within and 'Vcl.Imaging.jpeg' in within, 'names: a picture class that is here by its own name', within)

code, result = coded_run.result()
code, result = lumi('build', WORK / 'coded-out')
check(code == 0, 'adapters: a class only the code makes, types of Delphi the platform has not', result['diagnostics'])

code, result = based_run.result()
check(result['migrate']['loadable'] == 1, "a form with a property of its library's base form loads", result)

code, result = gridded_run.result()
check(code == 0 and result['ok'], 'grid: nothing left to do', result)
gridded_unit = (WORK / 'gridded-out' / 'Main.pas').read_text('utf-8-sig')
check('ssVertical' in (WORK / 'gridded-out' / 'Main.form').read_text('utf-8-sig'), 'grid: its scroll bars are kept')
check('DelphiGrid' in gridded_unit and (WORK / 'gridded-out' / 'DelphiGrid.pas').is_file(), 'grid: its unit is in the project', gridded_unit)
gridded_form = (WORK / 'gridded-out' / 'Main.form').read_text('utf-8-sig')
check('BorderStyle = bsNone' in gridded_form, 'grid: its border, or that it has none, stays in the form', gridded_form)
code, result = lumi('build', WORK / 'gridded-out')
check(code == 0, 'grid: the project builds', result['diagnostics'])
if code == 0:
    said = WORK / 'gridded.txt'
    subprocess.run([next((WORK / 'gridded-out').rglob('Gridded.exe')), said], timeout=30)
    check(said.is_file() and said.read_text('utf-8-sig').split() == '40 0 90 64 0Name 1tea 2 3 4end 1 3 ba'.split(),
          'grid: row 0 is the titles, a hidden column, a cell that may not be selected', said.read_text('utf-8-sig') if said.is_file() else 'nothing said')

code, result = ticked_run.result()
check(not [note for note in result['migrate'].get('notes', []) if 'declared nowhere' in note['text']], 'check boxes: what a form has from the one it comes from is known', result['migrate'])
check(code in (0, 3) and not any('Box' in name or 'Radio' in name for name in subjects(result, 'todo') | subjects(result, 'check')), 'check boxes: nothing to do about them', result)
ticked_form = (WORK / 'ticked-out' / 'Base.form').read_text('utf-8-sig')
check('Paid: TDelphiCheckBox' in ticked_form and 'Card: TDelphiRadioButton' in ticked_form and 'Color' not in ticked_form and
      'Paid: TDelphiCheckBox' in (WORK / 'ticked-out' / 'Base.pas').read_text('utf-8-sig') and not (WORK / 'ticked-out' / 'DelphiDBCheckBox.pas').exists(),
      'check boxes: the form and its unit have the classes of the unit, no data controls', ticked_form)
code, result = lumi('build', WORK / 'ticked-out')
check(code == 0, 'check boxes: the project builds', result['diagnostics'])
if code == 0:
    said = WORK / 'ticked.txt'
    subprocess.run([next((WORK / 'ticked-out').rglob('Ticked.exe')), said], timeout=30)
    check(said.is_file() and said.read_text('utf-8-sig').split() == 'read Paid Cash New'.split(),
          'check boxes: OnClick for a change in code, once, and none while the forms are read', said.read_text('utf-8-sig') if said.is_file() else 'nothing said')
code, result = ticked_rows_run.result()
rows_form = (WORK / 'ticked-rows-out' / 'Rows.form').read_text('utf-8-sig')
check(code == 0 and result['ok'] and 'Paid: TDelphiDBCheckBox' in rows_form and "ValueChecked = 'Y'" in rows_form.replace('"', "'") and 'ValueUnchecked' not in rows_form,
      'check boxes: one of a field', (result, rows_form))
code, result = lumi('build', WORK / 'ticked-rows-out')
check(code == 0, 'check boxes: one of a field builds', result['diagnostics'])

code, result = rich_run.result()
check(code == 0 and result['ok'], 'rich edit: nothing left to do', result)
code, result = lumi('build', WORK / 'rich-out')
check(code == 0, 'rich edit: the project builds', result['diagnostics'])
if code == 0:
    said = WORK / 'rich.txt'
    subprocess.run([next((WORK / 'rich-out').rglob('Rich.exe')), said], timeout=30)
    check(said.is_file() and said.read_text('utf-8-sig').split() == 'two 12 0 red bold one changed'.split(),
          'rich edit: lines of the form, a format, RTF there and back', said.read_text('utf-8-sig') if said.is_file() else 'nothing said')

# a unit of the project's with names of Dialogs of its own: they win when it comes later, as before

@side_by_side
def hiding_checks():
    code, result = lumi('migrate', source('hiding', {
        'Hiding.dpr': "program Hiding; uses Own in 'Own.pas', Late in 'Late.pas', Early in 'Early.pas', Drawn in 'Drawn.pas'; begin Ask; Tell; Draw(clRed); end.",
        'Own.pas': 'unit Own; interface type TMsgDlgBtn = (mbYes, mbOK); TMsgDlgButtons = set of TMsgDlgBtn; '
                   'procedure Say(const Text: string; Buttons: TMsgDlgButtons); implementation '
                   'procedure Say(const Text: string; Buttons: TMsgDlgButtons); begin end; end.',
        'Late.pas': "unit Late; interface uses SysUtils, Dialogs, Own; procedure Ask; implementation procedure Ask; begin ShowMessage('x'); Say('x', [mbOK]); end; end.",
        'Drawn.pas': "unit Drawn; interface uses SysUtils, Own, Graphics; procedure Draw(Color: TColor); implementation procedure Draw(Color: TColor); begin Say('x', [mbOK]); end; end.",
        'Early.pas': "unit Early; interface uses SysUtils, Own, Dialogs; procedure Tell; implementation procedure Tell; begin MessageDlg('x', mtError, [mbOK], 0); end; end."}),
        f'--out={WORK / "hiding-out"}')
    check(code == 0 and result['ok'], 'names of the project: nothing left to do', result)
    code, result = lumi('build', WORK / 'hiding-out')
    check(code == 0, 'names of the project: the later unit wins, as in Delphi', result['diagnostics'])


# String is a word of the language that the index has as a name of Classes: that unit is not named twice

@side_by_side
def twice_checks():
    code, result = lumi('migrate', source('twice', {
        'Twice.dpr': 'program Twice; uses Classes; begin end.',
        'Part.pas': 'unit Part; interface uses Classes; var L: TList; S: String; implementation initialization S := String(S); end.'}), f'--out={WORK / "twice-out"}')
    check((WORK / 'twice-out/Part.pas').read_text('utf-8-sig').count('System.Classes') == 1, 'a unit is in uses once', result)


# Delphi's older JSON classes, as a unit of the project
@side_by_side
def json_checks():
    code, result = lumi('migrate', source('json', {
        'Asking.dpr': "program Asking; {$APPTYPE CONSOLE} uses Ask in 'Ask.pas'; begin Run; end.",
        'Ask.pas': 'unit Ask; interface uses SysUtils, Classes, DBXJSON; procedure Run; implementation\n'
                   'procedure Run; var Json: TJSONObject; Lines: TStringList; I: Integer; begin Lines := TStringList.Create;\n'
                   "Json := TJSONObject.ParseJSONValue('{\"response\": [{\"name\": \"\uac00\"}, 2], \"ok\": true}') as TJSONObject;\n"
                   "for I := 0 to Json.Size - 1 do Lines.Add(Json.Get(I).JsonString.Value); Lines.Add(IntToStr((Json.Get('response').JsonValue as TJSONArray).Size));\n"
                   "Lines.Add(((Json.Get('response').JsonValue as TJSONArray).Get(0) as TJSONObject).Get('name').JsonValue.Value);\n"
                   'Lines.SaveToFile(ParamStr(1), TEncoding.UTF8); Json.Free; Lines.Free; end; end.'}), '--adapters', f'--out={WORK / "json-out"}')
    check(code == 0 and result['ok'] and not result['migrate'].get('todo'), 'JSON: nothing left to do', result)
    code, result = lumi('build', WORK / 'json-out')
    check(code == 0, 'JSON: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'json.txt'
        subprocess.run([next((WORK / 'json-out').rglob('Asking.exe')), said], timeout=300)
        check(said.is_file() and said.read_text('utf-8-sig').split() == ['response', 'ok', '2', '\uac00'], 'JSON: reads', said.read_text('utf-8-sig') if said.is_file() else 'nothing said')


@side_by_side
def gdiplus_checks():
    drawing = ('unit Draws; interface uses Windows, SysUtils, Classes, GDIPAPI, GDIPOBJ, GDIPUTIL, Kept; procedure Run; implementation\n'
               'procedure Run; var Bitmap: TGPBitmap; Graphics: TGPGraphics; Pen: TGPPen; Brush: TGPSolidBrush; Font: TGPFont; Encoder: TGUID; Color: ARGB; Lines: TStringList; Status: TStatus; begin\n'
               'Bitmap := TGPBitmap.Create(40, 30, PixelFormat32bppARGB); Graphics := TGPGraphics.Create(Bitmap); Graphics.SetSmoothingMode(SmoothingModeAntiAlias); Graphics.Clear(MakeColor(255, 255, 255));\n'
               'Pen := TGPPen.Create(MakeColor(255, 0, 0), 5); Pen.SetDashStyle(DashStyleSolid); Graphics.DrawLine(Pen, 0, 10, 40, 10); Brush := TGPSolidBrush.Create(aclBlue); Graphics.FillRectangle(Brush, MakeRect(0, 20, 40, 10));\n'
               "Font := TGPFont.Create('Arial', 8); Graphics.DrawString('x', -1, Font, MakePoint(1.0, 1.0), Brush); Font.Free; Brush.Free; Pen.Free; Graphics.Free;\n"
               "GetEncoderClsid('image/png', Encoder); Status := Bitmap.Save(ParamStr(1), Encoder, nil); Bitmap.Free; Lines := TStringList.Create; Lines.Add(GetStatus(Status));\n"
               'Bitmap := TGPBitmap.Create(ParamStr(1)); Bitmap.GetPixel(20, 10, Color); Lines.Add(IntToHex(Color, 8)); Bitmap.GetPixel(20, 25, Color); Lines.Add(IntToHex(Color, 8));\n'
               'Late := Bitmap; Lines.SaveToFile(ParamStr(2)); Lines.Free; end; end.')
    kept = 'unit Kept; interface var Late: TObject; implementation initialization finalization Late.Free; end.'
    code, result = lumi('migrate', source('gdiplus', {
        'Drawing.dpr': "program Drawing; {$APPTYPE CONSOLE} uses Kept in 'Kept.pas', Draws in 'Draws.pas'; begin Run; end.", 'Kept.pas': kept, 'Draws.pas': drawing}),
        '--adapters', f'--out={WORK / "gdiplus-out"}')
    check(code == 0 and result['ok'] and not result['migrate'].get('todo'), 'GDI+: nothing left to do', result)
    code, result = lumi('build', WORK / 'gdiplus-out')
    check(code == 0, 'GDI+: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'gdiplus.txt'
        run = subprocess.run([next((WORK / 'gdiplus-out').rglob('Drawing.exe')), WORK / 'gdiplus.png', said], timeout=300)
        check(run.returncode == 0 and said.is_file() and said.read_text('utf-8-sig').split() == ['Ok', 'FFFF0000', 'FF0000FF'],
              'GDI+: draws, saves, reads, and an object freed last does no harm', (run.returncode, said.read_text('utf-8-sig') if said.is_file() else 'nothing said'))
    own = 'unit GDIPAPI; interface const Answer = 42; implementation end.'
    code, result = lumi('migrate', source('gdiplus-own', {
        'Own.dpr': "program Own; {$APPTYPE CONSOLE} uses GDIPAPI in 'GDIPAPI.pas', Asks in 'Asks.pas'; begin Halt(Asked); end.", 'GDIPAPI.pas': own,
        'Asks.pas': 'unit Asks; interface function Asked: Integer; implementation uses SysUtils, GDIPAPI; function Asked: Integer; begin Result := Answer; end; end.'}), '--adapters', f'--out={WORK / "gdiplus-own-out"}')
    built, output = lumi('build', WORK / 'gdiplus-own-out')
    made = next((WORK / 'gdiplus-own-out').rglob('Own.exe'), None)
    check(code == 0 and built == 0 and made and subprocess.run([made], timeout=300).returncode == 42 and not list((WORK / 'gdiplus-own-out').rglob('Winapi.GDIP*.pas')),
          "GDI+: a project's own unit of that name stays", (result, output))


# members with another name here, and those that are a call

@side_by_side
def named_checks():
    code, result = lumi('migrate', source('named', {
        'Named.dpr': "program Named; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); end.",
        'Main.dfm': form('MainForm', '  object Pages: TPageControl\n  end\n  object List: TListBox\n    Items.Strings = (\n      \'one\')\n  end\n  object Checks: TCheckListBox\n  end\n  object Tree: TTreeView\n  end\n'
                                     '  object Box: TScrollBox\n    VertScrollBar.Tracking = True\n  end\n'),
        'Main.pas': 'unit Main; interface uses Windows, Classes, Controls, StdCtrls, CheckLst, ComCtrls, Forms; type TKept = class Name: string; end; TOwnPages = class(TPageControl) private function GetIt: Integer; public property ActivePageIndex: Integer read GetIt; end; TMainForm = class(TForm) Pages: TPageControl; List: TListBox; '
                    'Checks: TCheckListBox; Tree: TTreeView; Box: TScrollBox; public procedure Go; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'function TOwnPages.GetIt: Integer; begin Result := 0; end;\n'
                    'procedure TMainForm.Go; var Node: TTreeNode; Kept: TKept; Own: TOwnPages; begin Own := nil; if Assigned(Own) and (Own.ActivePageIndex = 1) then Exit; Kept := TKept.Create; Kept.Free;\n'
                    'Pages.ActivePageIndex := 1; if List.ItemIndex >= 0 then List.ItemIndex := -1;\n'
                    'Checks.Checked[List.ItemIndex + 1] := not Checks.Checked[0];\n'
                    'if List.Items.IndexOf(List.Items[0]) < 0 then List.Items.AddObject(List.Items.Text, Kept); List.Items := Checks.Items;\n'
                    'Tree.Selected := Tree.TopItem; Node := Tree.Selected; if Node <> nil then Tree.Selected := Node; Node := Tree.GetNodeAt(1, 2);\n'
                    'Box.VertScrollBar.Position := Box.VertScrollBar.Position + 10; Box.HorzScrollBar.Position := 0; Box.VertScrollBar.Range := 5;\nend; end.'}), '--adapters', f'--out={WORK / "named-out"}')
    check(code == 0 and result['ok'] and not result['migrate'].get('todo'), 'members of another name: nothing left to do', result)
    text = (WORK / 'named-out/Main.pas').read_text('utf-8-sig')
    for wanted in ('Pages.ActiveTabIndex := 1', 'Checks.Items[List.SelectedIndex + 1].Checked := not Checks.Items[0].Checked;', 'Tree.Selected := Tree.TopItem; Node := Tree.Selected;',
                   'List.Strings.IndexOf(List.Strings[0]) < 0 then List.Strings.AddObject(List.Strings.Text, Kept); List.Strings.Assign(Checks.Strings);',
                   'Box.ScrollTop := Box.ScrollTop + 10; Box.ScrollLeft := 0;'):
        check(wanted in text, f'members of another name: {wanted}', text)
    check('(Own.ActivePageIndex = 1)' in text, 'members of another name: one the class declares itself stays', text)
    code, result = lumi('build', WORK / 'named-out')
    check(code == 0, 'members of another name: the project builds', result['diagnostics'])
    code, result = lumi('migrate', WORK / 'named', f'--out={WORK / "named-plain"}')
    text = (WORK / 'named-plain/Main.pas').read_text('utf-8-sig')
    for wanted in ('Tree.SelectNode(Tree.TopNode); Node := Tree.SelectedNode;', 'then Tree.SelectNode(Node);', 'Node := Tree.NodeAtPos(1, 2);'):
        check(wanted in text, f"members of another name, the platform's tree: {wanted}", text)


# Delphi's TImage: the form's picture as Delphi stores it, drawing on it, a class on it, one of the project's own that has the name
pixels = b'\x00\x00\xff\x00' * 6
bitmap = (b'BM' + (54 + len(pixels)).to_bytes(4, 'little') + bytes(4) + (54).to_bytes(4, 'little') + (40).to_bytes(4, 'little') + (3).to_bytes(4, 'little') +
          (2).to_bytes(4, 'little') + (1).to_bytes(2, 'little') + (32).to_bytes(2, 'little') + bytes(24) + pixels)
stored = (bytes([7]) + b'TBitmap' + len(bitmap).to_bytes(4, 'little') + bitmap).hex().upper()


def old_bitmap(bits, width, rows, palette=()):
    """a bitmap of 4, 8 or 16 bits a point; rows from the top down"""
    lines = b''
    for row in reversed(rows):
        line = b''.join(value.to_bytes(2, 'little') for value in row) if bits == 16 else bytes(row) if bits == 8 else bytes(
            (first << 4) | second for first, second in zip(row[::2], (row + [0])[1::2]))
        lines += line + bytes(-len(line) % 4)
    colors = b''.join(bytes([blue, green, red, 0]) for red, green, blue in palette)
    start = 54 + len(colors)
    return (b'BM' + struct.pack('<IHHI', start + len(lines), 0, 0, start) + struct.pack('<IiiHHIIiiII', 40, width, len(rows), 1, bits, 0, len(lines), 0, 0, len(palette), 0) +
            colors + lines)


def old_picture(name, left, data):
    return (f'  object {name}: TImage\n    Left = {left}\n    Top = 60\n    Width = 9\n    Height = 9\n    Picture.Data = {{' +
            (bytes([7]) + b'TBitmap' + struct.pack('<I', len(data)) + data).hex().upper() + '}\n  end\n')


red_blue = [(255, 0, 0), (0, 0, 255)]
old_pictures = (old_picture('Four', 1, old_bitmap(4, 3, [[0, 1, 0], [1, 1, 0]], red_blue)) + old_picture('Eight', 20, old_bitmap(8, 3, [[0, 1, 0], [1, 1, 0]], red_blue)) +
                old_picture('Sixteen', 40, old_bitmap(16, 3, [[0x7C00, 0x001F, 0x7C00], [0x001F, 0x001F, 0x7C00]])))


@side_by_side
def images_checks():
    code, result = lumi('migrate', source('images', {
        'Images.dpr': "program Images; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Go; end.",
        'Main.dfm': form('MainForm', '  object Logo: TImage\n    Left = 1\n    Top = 2\n    Width = 30\n    Height = 40\n    AutoSize = True\n    Center = True\n    Stretch = True\n    Transparent = True\n'
                         '    Picture.Data = {\n      ' + stored + '}\n  end\n  object Board: TImage\n    Left = 50\n    Top = 2\n    Width = 30\n    Height = 40\n  end\n' + old_pictures),
        'Mine.pas': 'unit Mine; interface type TImage = class public Depth: Integer; end; implementation end.',
        'Other.pas': 'unit Other; interface uses Mine; function Deep: Integer; implementation function Deep: Integer; var Image: TImage; begin Image := TImage.Create; Image.Depth := 7; Result := Image.Depth; Image.Free; end; end.',
        'Main.pas': 'unit Main; interface uses Windows, Classes, SysUtils, Graphics, Controls, ExtCtrls, Forms; type TBadge = class(TImage) end; '
                    'TMainForm = class(TForm) Logo: TImage; Board: TImage; Four, Eight, Sixteen: TImage; public procedure Go; end; var MainForm: TMainForm; implementation uses Other; {$R *.dfm}\n'
                    'procedure Corners(Said: TStringList; Image: TImage); var Canvas: TCanvas; begin Canvas := Image.Picture.Bitmap.Canvas; Said.Add(ColorToString(Canvas.Pixels[0, 0]) + '
                    'ColorToString(Canvas.Pixels[1, 0]) + ColorToString(Canvas.Pixels[0, 1]) + ColorToString(Canvas.Pixels[2, 1])); end;\n'
                    'procedure TMainForm.Go; var Badge: TBadge; Said: TStringList; Side: Integer; Meta, Again: TMetafile; Pen: TMetafileCanvas; Stream: TMemoryStream; begin Said := TStringList.Create; Badge := TBadge.Create(Self); Badge.Parent := Self;\n'
                    'Said.Add(IntToStr(Logo.Picture.Width) + Logo.Picture.Graphic.ClassName); Said.Add(IntToStr(Logo.Picture.Bitmap.Canvas.Pixels[1, 1]));\n'
                    'Board.Canvas.Brush.Color := clBlue; Board.Canvas.FillRect(Rect(0, 0, 10, 10)); Side := Board.Width; Said.Add(IntToStr(Side) + ColorToString(Board.Picture.Bitmap.Canvas.Pixels[5, 5]));\n'
                    'Badge.Picture.Assign(Board.Picture); Badge.Picture.Bitmap.SetSize(12, 13); Badge.AutoSize := True; Said.Add(IntToStr(Badge.Width) + IntToStr(Badge.Height)); Said.Add(IntToStr(Deep));\n'
                    'Meta := TMetafile.Create; Meta.Width := 40; Meta.Height := 30; Pen := TMetafileCanvas.Create(Meta, 0); Pen.Brush.Color := clLime; Pen.FillRect(Rect(0, 0, 40, 30)); Pen.Free;\n'
                    'Stream := TMemoryStream.Create; Meta.SaveToStream(Stream); Stream.Position := 0; Again := TMetafile.Create; Again.LoadFromStream(Stream); Again.Width := 40; Again.Height := 30;\n'
                    'Board.Canvas.Draw(0, 0, Again); Said.Add(ColorToString(Board.Canvas.Pixels[5, 5])); Board.Picture.Graphic := Again; Said.Add(Board.Picture.Graphic.ClassName + IntToStr(Board.Picture.Width));\n'
                    'Corners(Said, Four); Corners(Said, Eight); Corners(Said, Sixteen);\n'
                    'Said.SaveToFile(ParamStr(1)); Said.Free; end; end.'}), '--adapters', f'--out={WORK / "images-out"}')
    check(code == 0 and not result['migrate'].get('todo'), 'image: nothing left to do', result)
    check('Image: TImage;' in (WORK / 'images-out/Other.pas').read_text('utf-8-sig'), "image: a class of the project's own with that name stays")
    code, result = lumi('build', WORK / 'images-out')
    check(code == 0, 'image: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'images.txt'
        subprocess.run([next((WORK / 'images-out').rglob('Images.exe')), said], timeout=30)
        check(said.is_file() and said.read_text('utf-8-sig').split() == '3TBitmap 255 30clBlue 1213 7 clLime TMetafile40 clRedclBlueclBlueclRed clRedclBlueclBlueclRed clRedclBlueclBlueclRed'.split(),
              "image: the form's picture, drawing on it, its size", said.read_text('utf-8-sig') if said.is_file() else 'nothing said')


# the picture of a button that code uses stays one: the first of two, seen through where it has the color of its lowest left point
two_states = old_bitmap(4, 4, [[0, 1, 1, 1], [1, 0, 1, 1]], red_blue)


@side_by_side
def glyphs_checks():
    code, result = lumi('migrate', source('glyphs', {
        'Main.pas': 'unit Main; interface uses Forms, Buttons, Graphics; type TMainForm = class(TForm) Press: TSpeedButton; procedure Go; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'procedure TMainForm.Go; begin Press.Glyph.Canvas.Pixels[0, 0] := clRed; end; end.',
        'Main.dfm': form('MainForm', '  object Press: TSpeedButton\n    Layout = blGlyphTop\n    Left = 1\n    Top = 2\n    Width = 30\n    Height = 30\n    Glyph.Data = {' +
                         (struct.pack('<I', len(two_states)) + two_states).hex().upper() + '}\n    NumGlyphs = 2\n  end\n')}), f'--out={WORK / "glyphs-out"}')
    drawn = WORK / 'glyphs-out/Main.Press.Glyph.bmp'
    clear_blue, solid_red = bytes([255, 0, 0, 0]), bytes([0, 0, 255, 255])
    check(code == 0 and 'Glyph = file("Main.Press.Glyph.bmp")' in (WORK / 'glyphs-out/Main.form').read_text('utf-8-sig') and drawn.is_file() and
          struct.unpack('<iiHH', drawn.read_bytes()[18:30]) == (2, 2, 1, 32) and drawn.read_bytes()[54:] == clear_blue + solid_red + solid_red + clear_blue,
          "the picture of a button code uses: one of its states, clear where Delphi's is", (result, drawn.is_file() and drawn.read_bytes()[54:].hex()))


# the size before a bitmap is not the picture's first bytes, also where it reads as such: 19778 is 'BM', 65536 an icon's head
@side_by_side
def glyph_sizes_checks():
    names = {'Plain': len(two_states), 'Letters': 0x4D42, 'IconHead': 0x10000}
    buttons = ''.join(f'  object {name}: TSpeedButton\n    Left = {40 * index}\n    Top = 2\n    Width = 30\n    Height = 30\n    Glyph.Data = {{' +
                      (struct.pack('<I', size) + two_states + bytes(size - len(two_states))).hex().upper() + '}\n    NumGlyphs = 2\n  end\n'
                      for index, (name, size) in enumerate(names.items()))
    uses = ' '.join(f'{name}.Glyph.Canvas.Pixels[0, 0] := clRed;' for name in names)
    code, result = lumi('migrate', source('glyph-sizes', {
        'Main.pas': 'unit Main; interface uses Forms, Buttons, Graphics; type TMainForm = class(TForm) ' + ' '.join(f'{name}: TSpeedButton;' for name in names) +
                    ' procedure Go; end; var MainForm: TMainForm; implementation {$R *.dfm}\nprocedure TMainForm.Go; begin ' + uses + ' end; end.',
        'Main.dfm': form('MainForm', buttons)}), f'--out={WORK / "glyph-sizes-out"}')
    drawn = {name: WORK / f'glyph-sizes-out/Main.{name}.Glyph.bmp' for name in names}
    plain = drawn['Plain'].read_bytes() if drawn['Plain'].is_file() else b'none'
    for name in ('Letters', 'IconHead'):
        check(drawn[name].is_file() and drawn[name].read_bytes() == plain, f'a glyph of {names[name]} bytes: its picture', result)


# small pictures are shapes: of buttons in an image list of the form, one for the same picture; of an image list each in its place
def square(back, front, side=16):
    return [[front if 4 <= x < 12 and 4 <= y < 12 else back for x in range(side)] for y in range(side)]


def strip(pictures, seen):
    """an image list as a .dfm has it: 16 x 16, four across; pictures: the colors (B, G, R); seen: rows of True"""
    rows = [[point for x in range(4) for point in (pictures[x][y] if x < len(pictures) else [(0, 0, 0)] * 16)] for y in range(16)]
    colors = b''.join(bytes([*point, 0]) for row in reversed(rows) for point in row)
    hidden = [[not seen[x][y][column] if x < len(seen) else True for x in range(4) for column in range(16)] for y in range(16)]
    bits = b''.join(int(''.join('1' if point else '0' for point in row), 2).to_bytes(8, 'big') for row in reversed(hidden))
    head = struct.pack('<2sHHHHHHIH4H', b'IL', 0x101, len(pictures), 4, 4, 16, 16, 0xFFFFFFFF, 0x10FF, *[0xFFFF] * 4)
    return (head + b'BM' + struct.pack('<IHHI', 54 + len(colors), 0, 0, 54) + struct.pack('<IiiHHIIiiII', 40, 64, 16, 1, 32, 0, len(colors), 0, 0, 0, 0) + colors +
            b'BM' + struct.pack('<IHHI', 62 + len(bits), 0, 0, 62) + struct.pack('<IiiHHIIiiII', 40, 64, 16, 1, 1, 0, len(bits), 0, 0, 2, 0) + bytes(4) + b'\xff\xff\xff\x00' + bits)


red, blue, white = (0, 0, 255), (255, 0, 0), (255, 255, 255)
inner = square(False, True)
squares = strip([square(white, red), square(white, white), square(white, blue)], [inner, square(False, False), inner])
glyph = old_bitmap(4, 16, square(1, 0), red_blue)
glyph = '    Glyph.Data = {' + (struct.pack('<I', len(glyph)) + glyph).hex().upper() + '}\n'
place = '    Left = {}\n    Top = 0\n    Width = 80\n    Height = 60\n'


# The pictures are painted, not taken of the window: PrintWindow gives an empty one while the display is off

@side_by_side
def shapes_checks():
    code, result = lumi('migrate', source('shapes', {
        'Shapes.dpr': "program Shapes; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Go; end.",
        'Main.dfm': form('MainForm', '  object Press: TBitBtn\n' + place.format(0) + "    Caption = 'Go'\n    Layout = blGlyphTop\n" + glyph + '  end\n  object Fast: TSpeedButton\n' + place.format(100) + glyph +
                         '    Layout = blGlyphRight\n  end\n  object Kept: TBitBtn\n' + place.format(200) + glyph + '  end\n  object Menu: TPopupMenu\n    object Paint: TMenuItem\n      Caption = \'Paint\'\n      ImageIndex = 7\n' + glyph.replace('Glyph.', 'Bitmap.') + '    end\n  end\n'
                         '  object Listed: TPopupMenu\n    Images = Sheet\n    object Third: TMenuItem\n      Caption = \'Third\'\n      ImageIndex = 2\n' + glyph.replace('Glyph.', 'Bitmap.') + '    end\n  end\n  object Sheet: TImageList\n    Left = 8\n    Top = 80\n    Bitmap = {' + squares.hex().upper() + '}\n  end\n'),
        'Main.pas': 'unit Main; interface uses Windows, Classes, SysUtils, Graphics, Controls, Buttons, ImgList, Menus, Forms; type TMainForm = class(TForm) Press: TBitBtn; Fast: TSpeedButton; Kept: TBitBtn; Menu, Listed: TPopupMenu; Sheet: TImageList; public procedure Go; end;\n'
                    'var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'function Points(Control: TControl; Shot: TBitmap; Color: TColor): Integer; var X, Y: Integer; begin Result := 0;\n'
                    'for Y := 0 to Control.Height - 1 do for X := 0 to Control.Width - 1 do if Shot.Canvas.Pixels[Control.Left + X, Control.Top + Y] = Color then Inc(Result); end;\n'
                    'procedure TMainForm.Go; var Said: TStringList; Shot: TBitmap; begin Said := TStringList.Create; Show; Update; Shot := TBitmap.Create; Shot.SetSize(450, 150); for var Shown := 0 to ControlCount - 1 do PaintControlTo(Controls[Shown], Shot.Canvas.Handle, Round(Controls[Shown].Left), Round(Controls[Shown].Top));\n'
                    'Said.Add(IntToStr(Sheet.Count)); Said.Add(IntToStr(Press.ImageIndex) + IntToStr(Fast.ImageIndex)); Said.Add(IntToStr(Kept.Glyph.Width));\n'
                    'Said.Add(IntToStr(Points(Press, Shot, clRed))); Said.Add(IntToStr(Points(Fast, Shot, clRed))); Said.Add(IntToStr(Points(Kept, Shot, clRed))); Said.Add(IntToStr(Points(Press, Shot, clBlue) + Points(Fast, Shot, clBlue)));\n'
                    'Shot.SaveToFile(ParamStr(1) + \'.bmp\'); Said.SaveToFile(ParamStr(1)); Said.Free; Shot.Free; end; end.'}), '--adapters', f'--out={WORK / "shapes-out"}')
    written = (WORK / 'shapes-out/Main.form').read_text('utf-8-sig') if code == 0 else ''
    drawings = sorted(path.name for path in (WORK / 'shapes-out').glob('*.svg')) if code == 0 else []
    texts = [re.findall(r'file\("([^"]*)"\)|(\{)', part) for part in re.findall(r'Items = \[(.*?)\n    \]', written[written.find('  Sheet: TImageList'):], re.S)]
    check(code == 0 and not result['migrate'].get('todo') and len(drawings) == 2 and [len([1 for item in part if item[1]]) for part in texts] == [3, 1] and
          [item[0] for item in texts[0]] == ['', drawings[0], '', '', drawings[1]] and texts[1][1][0] == drawings[0] and 'MainFormGlyphs: TImageList {' in written and
          written.count('Images = MainFormGlyphs') == 3 and written.count('ImageIndex = 0') == 3 and 'Images = Sheet' in written and 'ImageIndex = 2' in written and
          'ImageIndex = 7' not in written and 'IconPosition = ipRight' in written and 'Glyph = file("Main.Kept.Glyph.bmp")' in written,
          'small pictures as shapes: one file for the same picture, an empty one keeps its number', (drawings, texts, written, result))
    check(code == 0 and 'fill="#FF0000"' in (WORK / 'shapes-out' / drawings[0]).read_text('utf-8') and (WORK / 'shapes-out' / drawings[0]).read_text('utf-8').count('<path') == 1,
          'small pictures as shapes: what is clear is not drawn', drawings)
    code, result = lumi('build', WORK / 'shapes-out')
    check(code == 0, 'small pictures as shapes: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'shapes.txt'
        subprocess.run([next((WORK / 'shapes-out').rglob('Shapes.exe')), said], timeout=30)
        told = said.read_text('utf-8-sig').split() if said.is_file() else []
        check(len(told) == 7 and told[:3] == ['3', '00', '16'] and all(40 <= int(count) <= 300 for count in told[3:6]) and told[6] == '0', 'small pictures as shapes: they are drawn', told)


# Delphi's spin edit: whole numbers to the code, and no limits where none is set; the form's scrolling and its clear color

@side_by_side
def spin_checks():
    code, result = lumi('migrate', source('spin', {
        'Spins.dpr': "program Spins; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Go; end.",
        'Main.dfm': form('MainForm', '  AutoScroll = True\n  VertScrollBar.Tracking = True\n  TransparentColor = True\n  TransparentColorValue = clGreen\n  object Free: TSpinEdit\n    Left = 1\n    Top = 1\n    Width = 80\n    Height = 22\n    Value = 7\n  end\n  object Held: TSpinEdit\n    Left = 1\n    Top = 30\n    Width = 80\n    Height = 22\n    MaxValue = 500\n    Value = 250\n  end\n'),
        'Main.pas': 'unit Main; interface uses SysUtils, Classes, Graphics, Forms, StdCtrls, Spin; type TMainForm = class(TForm) Free, Held: TSpinEdit; public procedure Go; end;\n'
                    'var MainForm: TMainForm; implementation {$R *.dfm}\nprocedure TMainForm.Go; var Said: TStringList; Sum, I: Integer; Made: TSpinEdit; begin Said := TStringList.Create; Sum := Free.Value;\n'
                    'for I := 1 to Free.Value do Inc(Sum, Held.Value); Held.Value := Held.Value + 1; if Held.Value > Free.MaxValue then Inc(Sum, Held.MaxValue mod 7);\n'
                    'with Held do Said.Add(IntToStr(Value) + Format(\' %d \', [MaxValue])); Free.MaxValue := 0; Said.Add(IntToStr(Sum)); Free.Value := 1234; Said.Add(IntToStr(Free.Value)); Free.Value := -40; Said.Add(IntToStr(Free.Value));\n'
                    'Made := TSpinEdit.Create(Self); Made.Parent := Self; Made.Value := 777; Said.Add(IntToStr(Made.Value)); if AutoScroll and TransparentColor and (TransparentColorValue = clGreen) then Said.Add(\'form\');\n'
                    'Said.SaveToFile(ParamStr(1)); Said.Free; end; end.'}), f'--out={WORK / "spin-out"}')
    written = (WORK / 'spin-out/Main.form').read_text('utf-8-sig') if code == 0 else ''
    check(code == 0 and 'Max = 500' in written and 'TransparentColor = true' in written and not subjects(result, 'todo'), 'a spin edit: its limits; a form that scrolls and has a clear color', (written, result))
    code, result = lumi('build', WORK / 'spin-out')
    check(code == 0, 'a spin edit: its value is a whole number to the code', result['diagnostics'])
    if code == 0:
        said = WORK / 'spin.txt'
        subprocess.run([next((WORK / 'spin-out').rglob('Spins.exe')), said], timeout=30)
        told = said.read_text('utf-8-sig').split() if said.is_file() else []
        check(told == ['251', '500', '1760', '1234', '-40', '777', 'form'], 'a spin edit: the program counts as in Delphi, without a limit nobody set', told)


# what cancels runs though the value being typed is refused

@side_by_side
def cancel_checks():
    def button(name, line=''):
        return f"  object {name}: TSpeedButton\n    Left = 1\n    Top = 1\n    Width = 23\n    Height = 22\n    OnClick = {name}Click\n{line}  end\n"
    names = ['Undo', 'Leave', 'Give', 'Send', 'Both', 'Far', 'Held', 'Nested']
    bodies = {'Undo': 'begin if Rows.State in dsEditModes then Rows.Cancel; end;', 'Leave': 'begin Close; end;', 'Give': 'begin ModalResult := mrCancel; end;',
              'Send': 'begin { Rows.Cancel } Rows.Post; Caption := \'Rows.Cancel;\'; end;', 'Both': 'begin if Tag = 0 then Rows.Cancel else Rows.Post; end;',
              'Far': 'begin DropAll; end;', 'Held': 'begin Other.Cancel := True; Tag := 1; end;',
              'Nested': 'procedure Inside; begin Tag := 2; end; begin Inside; with Rows do Cancel; end;'}
    code, result = lumi('migrate', source('cancel', {
        'Main.dfm': form('MainForm', ''.join(map(button, names)) + '  object Other: TButton\n    Left = 1\n    Top = 1\n    Width = 75\n    Height = 25\n  end\n'
                         '  object Menu: TPopupMenu\n    object Drop: TMenuItem\n      Caption = \'Drop\'\n      OnClick = UndoClick\n    end\n    object Keep: TMenuItem\n      Caption = \'Keep\'\n      OnClick = SendClick\n    end\n  end\n'
                         '  object Actions: TActionList\n    object Stop: TAction\n      Caption = \'Stop\'\n      OnExecute = UndoClick\n    end\n    object Save: TAction\n      Caption = \'Save\'\n      OnExecute = SendClick\n    end\n  end\n'),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, StdCtrls, Buttons, Menus, ActnList, DB; type TMainForm = class(TForm) Actions: TActionList; Stop, Save: TAction; ' + ''.join(f'{n}: TSpeedButton; ' for n in names) +
                    'Other: TButton; Menu: TPopupMenu; Drop: TMenuItem; Keep: TMenuItem; ' + ''.join(f'procedure {n}Click(Sender: TObject); ' for n in names) + 'private Rows: TDataSet; procedure DropAll; end;\n'
                    'implementation {$R *.dfm}\nprocedure TMainForm.DropAll; begin Rows.Cancel; end;\n' + ''.join(f'procedure TMainForm.{n}Click(Sender: TObject); {bodies[n]}\n' for n in names) + 'end.'}),
        f'--out={WORK / "cancel-out"}')
    written = (WORK / 'cancel-out/Main.form').read_text('utf-8-sig') if code in (0, 3) else ''
    runs = [n for n in names if re.search(rf'^  {n}: TSpeedButton {{[^}}]*FinishesEdit = false', written, re.M | re.I)]
    check(runs == ['Undo', 'Leave', 'Give', 'Nested'], 'what cancels or only closes runs though a value is refused', (runs, written, result))
    check(written.lower().count('finishesedit = false') == 6 and re.search(r'Stop: TAction {[^}]*FinishesEdit = false', written, re.I) is not None, 'and so do the menu item and the action that cancel', written)
    report = (WORK / 'cancel-out/migrate-report.md').read_text('utf-8-sig') if written else ''
    check(len(re.findall('^- todo.*FinishesEdit = False if it cancels', report, re.M)) == 2 and 'FarClick calls DropAll' in report and 'BothClick calls both' in report, 'one that may cancel is told', report)


# what the standard controls have of Delphi's by the same name: bevels, a shape that is not filled, a bar without an end,
# a status bar of one text, thousands in an up-down; and a grid whose class paints twice

@side_by_side
def kept_checks():
    code, result = lumi('migrate', source('kept', {
        'Kept.dpr': "program Kept; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Go; end.",
        'Main.dfm': form('MainForm', '  object Ground: TPanel\n    Left = 0\n    Top = 0\n    Width = 100\n    Height = 60\n    BevelInner = bvLowered\n    BevelOuter = bvLowered\n    Caption = \'Hidden\'\n    ShowCaption = False\n  end\n'
                         '  object Clear: TShape\n    Left = 110\n    Top = 0\n    Width = 60\n    Height = 60\n    Brush.Style = bsClear\n    Pen.Color = clRed\n  end\n'
                         '  object Emptied: TShape\n    Left = 180\n    Top = 0\n    Width = 60\n    Height = 60\n    Brush.Color = clBlue\n    Brush.Style = bsClear\n    Pen.Color = clRed\n  end\n'
                         '  object Bar: TProgressBar\n    Left = 0\n    Top = 70\n    Width = 100\n    Height = 16\n    Style = pbstMarquee\n  end\n'
                         '  object Amount: TEdit\n    Left = 110\n    Top = 70\n    Width = 60\n    Height = 21\n    Text = \'0\'\n  end\n'
                         '  object Step: TUpDown\n    Left = 170\n    Top = 70\n    Width = 16\n    Height = 21\n    Associate = Amount\n    Max = 9999\n  end\n'
                         '  object Low: TStatusBar\n    Left = 0\n    Top = 180\n    Width = 400\n    Height = 19\n    Panels = <>\n    SimplePanel = True\n    SimpleText = \'Ready\'\n    SizeGrip = False\n  end\n'),
        'Main.pas': 'unit Main; interface uses Windows, Classes, SysUtils, Graphics, Controls, StdCtrls, ExtCtrls, ComCtrls, Grids, Forms;\n'
                    'type TTwice = class(TDrawGrid) private FOver: Boolean; protected procedure Paint; override; procedure DrawCell(ACol, ARow: Longint; ARect: TRect; AState: TGridDrawState); override; end;\n'
                    'TMainForm = class(TForm) Ground: TPanel; Clear, Emptied: TShape; Bar: TProgressBar; Amount: TEdit; Step: TUpDown; Low: TStatusBar; public procedure Go; end;\n'
                    'var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'procedure TTwice.Paint; begin FOver := False; inherited Paint; FOver := True; inherited Paint; end;\n'
                    'procedure TTwice.DrawCell(ACol, ARow: Longint; ARect: TRect; AState: TGridDrawState); begin if FOver then begin Canvas.Brush.Color := clBlue; Canvas.FillRect(Rect(ARect.Left + 4, ARect.Top + 4, ARect.Left + 8, ARect.Top + 8)); end\n'
                    'else begin Canvas.Brush.Color := clRed; Canvas.FillRect(ARect); end; end;\n'
                    'procedure TMainForm.Go; var Said: TStringList; Shot: TBitmap; Grid: TTwice;\n'
                    'function Points(Control: TControl; Color: TColor): Integer; var X, Y: Integer; begin Result := 0;\n'
                    'for Y := 0 to Control.Height - 1 do for X := 0 to Control.Width - 1 do if Shot.Canvas.Pixels[Control.Left + X, Control.Top + Y] = Color then Inc(Result); end;\n'
                    'begin Grid := TTwice.Create(Self); Grid.Parent := Self; Grid.BorderStyle := bsNone; Grid.DefaultDrawing := False; Grid.Options := []; Grid.FixedCols := 0; Grid.FixedRows := 0; Grid.ColCount := 2; Grid.RowCount := 2; Grid.SetBounds(200, 80, 150, 80);\n'
                    'Said := TStringList.Create; Show; Update; Shot := TBitmap.Create; Shot.SetSize(450, 200); for var Shown := 0 to ControlCount - 1 do PaintControlTo(Controls[Shown], Shot.Canvas.Handle, Round(Controls[Shown].Left), Round(Controls[Shown].Top));\n'
                    'Said.Add(IntToStr(Points(Grid, clRed))); Said.Add(IntToStr(Points(Grid, clBlue))); Said.Add(IntToStr(Points(Emptied, clBlue))); Said.Add(IntToStr(Points(Clear, clRed)));\n'
                    'Step.Position := 1234; Said.Add(Amount.Text); Said.Add(Low.SimpleText); Said.Add(BoolToStr(Ground.ShowCaption, True)); Said.Add(IntToStr(Ord(Ground.BevelOuter)) + IntToStr(Ord(Ground.BevelInner)));\n'
                    'Shot.SaveToFile(ParamStr(1) + \'.bmp\'); Said.SaveToFile(ParamStr(1)); Said.Free; Shot.Free; end; end.'}), '--adapters', f'--out={WORK / "kept-out"}')
    written = (WORK / 'kept-out/Main.form').read_text('utf-8-sig') if code == 0 else ''
    check(code == 0 and not result['migrate'].get('todo') and all(line in written for line in
          ['BevelInner = bvLowered', 'BevelOuter = bvLowered', 'ShowCaption = false', 'Style = pbstMarquee', 'Thousands = true', 'SimplePanel = true', 'SimpleText = "Ready"', 'SizeGrip = false', 'AutoHint = false']) and
          written.count('Brush.Style = bsClear') == 2,
          'kept by name: bevels, a clear shape, an endless bar, one text in the status bar, thousands', (written, result))
    code, result = lumi('build', WORK / 'kept-out')
    check(code == 0, 'kept by name: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'kept.txt'
        subprocess.run([next((WORK / 'kept-out').rglob('Kept.exe')), said], timeout=30)
        told = said.read_text('utf-8-sig').split() if said.is_file() else []
        check(len(told) == 8 and int(told[0]) > 4000 and told[1:3] == ['64', '0'] and int(told[3]) > 100 and told[4:] == ['1,234', 'Ready', 'False', '11'],
              'kept by name: as in Delphi when it runs; a grid that paints twice keeps the first time', told)
    code, result = lumi('migrate', source('simple', {'Simple.dpr': "program Simple; uses One in 'One.pas'; begin end.",
        'One.pas': 'unit One; interface uses StdCtrls; procedure Ask(Box: TComboBox); implementation procedure Ask(Box: TComboBox); begin Box.Style := csSimple; end; end.'}), f'--out={WORK / "simple-out"}')
    check(any('csSimple' in name for name in subjects(result, 'todo')), 'a combo box that is always open is told', result)


# Delphi's TBitBtn: one of two pictures, above the caption, clear in its corner; another when it is off; Kind; a class on it

@side_by_side
def pressing_checks():
    code, result = lumi('migrate', source('pressing', {
        'Pressing.dpr': "program Pressing; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Go; end.",
        'Main.dfm': form('MainForm', '  object Press: TBitBtn\n    Left = 0\n    Top = 0\n    Width = 80\n    Height = 60\n    Caption = \'Go\'\n    Layout = blGlyphTop\n    Margin = 5\n    NumGlyphs = 2\n    Spacing = 3\n  end\n'
                         '  object Close: TPressing\n    Left = 100\n    Top = 0\n    Width = 80\n    Height = 60\n    Kind = bkClose\n  end\n'),
        'Main.pas': 'unit Main; interface uses Windows, Classes, SysUtils, Graphics, Controls, Buttons, Forms; type TPressing = class(TBitBtn) end; TMainForm = class(TForm) Press: TBitBtn; Close: TPressing; public procedure Go; end;\n'
                    'var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'function Points(Control: TControl; Shot: TBitmap; Color: TColor; var Top: Integer): Integer; var X, Y: Integer; begin Result := 0; Top := -1;\n'
                    'for Y := 0 to Control.Height - 1 do for X := 0 to Control.Width - 1 do if Shot.Canvas.Pixels[Control.Left + X, Control.Top + Y] = Color then begin Inc(Result); if Top < 0 then Top := Y; end; end;\n'
                    'procedure TMainForm.Go; var Said: TStringList; Two, Shot: TBitmap; Top, Count: Integer; begin Said := TStringList.Create; Two := TBitmap.Create; Two.PixelFormat := pf24bit; Two.SetSize(32, 16);\n'
                    'Two.Canvas.Brush.Color := clFuchsia; Two.Canvas.FillRect(Rect(0, 0, 32, 16)); Two.Canvas.Brush.Color := clRed; Two.Canvas.FillRect(Rect(4, 4, 12, 12)); Two.Canvas.Brush.Color := clLime; Two.Canvas.FillRect(Rect(20, 4, 28, 12));\n'
                    'Press.Glyph := Two; Said.Add(IntToStr(Press.NumGlyphs)); Show; Update; Shot := TBitmap.Create; Shot.SetSize(250, 125); for var Shown := 0 to ControlCount - 1 do PaintControlTo(Controls[Shown], Shot.Canvas.Handle, Round(Controls[Shown].Left), Round(Controls[Shown].Top));\n'
                    'Count := Points(Press, Shot, clRed, Top); Said.Add(IntToStr(Count) + \'at\' + IntToStr(Top)); Said.Add(IntToStr(Points(Press, Shot, clLime, Top)) + \'and\' + IntToStr(Points(Press, Shot, clFuchsia, Top)));\n'
                    'Press.Enabled := False; Update; for var Shown := 0 to ControlCount - 1 do PaintControlTo(Controls[Shown], Shot.Canvas.Handle, Round(Controls[Shown].Left), Round(Controls[Shown].Top)); Said.Add(IntToStr(Points(Press, Shot, clRed, Top)) + \'and\' + IntToStr(Points(Press, Shot, clLime, Top)));\n'
                    'Said.Add(Close.Caption + IntToStr(Close.ModalResult)); Shot.SaveToFile(ParamStr(1) + \'.bmp\'); Said.SaveToFile(ParamStr(1)); Said.Free; Two.Free; Shot.Free; end; end.'}), '--adapters', f'--out={WORK / "pressing-out"}')
    check(code == 0 and not result['migrate'].get('todo'), 'button with a picture: nothing left to do', result)
    code, result = lumi('build', WORK / 'pressing-out')
    check(code == 0, 'button with a picture: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'pressing.txt'
        subprocess.run([next((WORK / 'pressing-out').rglob('Pressing.exe')), said], timeout=30)
        told = said.read_text('utf-8-sig').split() if said.is_file() else []
        # by the screen's scale: 64 points at 96 dpi
        check(len(told) == 5 and told[0] == '2' and int(told[1].split('at')[0]) >= 40 and told[2] == '0and0' and told[3].startswith('0and') and
              int(told[3][4:]) >= 40 and told[4] == '&Close11', 'button with a picture: the one of its state is drawn, clear in its corner', told)


# Delphi's TTreeView: nodes the form keeps, their neighbours, order, moves, events, a class on the tree, a drawn item
def tree_node(text, children=b'', count=0, picture=0):
    body = b''.join(number.to_bytes(4, 'little', signed=True) for number in (picture, 0, -1, -1)) + bytes(8) + count.to_bytes(4, 'little') + bytes([1, len(text)]) + text.encode('utf-16-le')
    return len(body).to_bytes(4, 'little') + body + children
kept = (bytes([3]) + (2).to_bytes(4, 'little') + tree_node('one', tree_node('deep'), 1, 4) + tree_node('two')).hex().upper()


@side_by_side
def trees_checks():
    code, result = lumi('migrate', source('trees', {
        'Trees.dpr': "program Trees; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Go; end.",
        'Main.dfm': form('MainForm', '  object Kept: TTreeView\n    Left = 1\n    Top = 2\n    Width = 130\n    Height = 140\n    HideSelection = False\n    Indent = 19\n    ReadOnly = True\n    TabOrder = 0\n'
                         '    OnChange = KeptChange\n    OnCustomDrawItem = KeptCustomDrawItem\n    OnDeletion = KeptDeletion\n    OnExpanding = KeptExpanding\n    Items.NodeData = {\n      ' + kept + '}\n  end\n'),
        'Main.pas': 'unit Main; interface uses Windows, Classes, SysUtils, Graphics, Controls, ComCtrls, Forms; type TBranch = class(TCustomTreeview) end;\n'
                    'TMainForm = class(TForm) Kept: TTreeView; procedure KeptChange(Sender: TObject; Node: TTreeNode); procedure KeptDeletion(Sender: TObject; Node: TTreeNode);\n'
                    'procedure KeptExpanding(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean);\n'
                    'procedure KeptCustomDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);\n'
                    'public Said: TStringList; Told: string; procedure Go; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'procedure TMainForm.KeptChange(Sender: TObject; Node: TTreeNode); begin if Node <> nil then Told := Told + \'c\' + Node.Text; end;\n'
                    'procedure TMainForm.KeptDeletion(Sender: TObject; Node: TTreeNode); begin Told := Told + \'d\' + Node.Text; end;\n'
                    'procedure TMainForm.KeptExpanding(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean); begin Told := Told + \'e\' + Node.Text; AllowExpansion := Node.Text <> \'shut\'; end;\n'
                    'procedure TMainForm.KeptCustomDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);\n'
                    'begin if cdsSelected in State then Sender.Canvas.Font.Color := clRed; if Node.Level = 1 then Sender.Canvas.Font.Style := [fsBold]; end;\n'
                    'function Same(Tree: TTreeview): TTreeview; begin Result := Tree; end;\n'
                    'function Backwards(First, Second, Data: LPARAM): Integer; stdcall; begin Result := CompareText(TTreeNode(Second).Text, TTreeNode(First).Text); end;\n'
                    'procedure TMainForm.Go; var Node, Other: TTreeNode; I: Integer; All: string; Branch: TBranch; Hit: THitTests; Shot: TBitmap;\n'
                    '  procedure Tell; var J: Integer; begin All := \'\'; for J := 0 to Kept.Items.Count - 1 do All := All + IntToStr(Kept.Items[J].Level) + Kept.Items[J].Text; Said.Add(All + \'/\' + Told); Told := \'\'; end;\n'
                    'begin if SysInit.HInstance = 0 then Halt(9); Said := TStringList.Create; Tell; Said.Add(IntToStr(Kept.Items[0].ImageIndex) + IntToStr(Kept.Items[1].Parent.AbsoluteIndex));\n'
                    '{ a hidden node is shown when it is selected; its branch closes: that one is }\n'
                    'Kept.Selected := Kept.Items[1]; Said.Add(BoolToStr(Kept.Items[0].Expanded, True)); Kept.Items[0].Collapse(False); Said.Add(Kept.Selected.Text); Tell;\n'
                    'Kept.Items.BeginUpdate; Node := Kept.Items.Add(nil, \'shut\'); Node.SelectedIndex := 1; Node.Data := Pointer(5); Other := Kept.Items.AddChild(Node, \'b\'); Kept.Items.AddChildObject(Node, \'c\', Pointer(7)); Kept.Items.AddChildFirst(Node, \'a\'); Kept.Items.Insert(Other, \'ab\'); Kept.Items.EndUpdate; Tell;\n'
                    'Node.Expand(False); Said.Add(BoolToStr(Node.Expanded, True) + IntToStr(Integer(Node.Item[3].Data)) + Node.GetNext.Text + Node.GetPrev.Text + Other.GetPrevSibling.Text + Other.GetNextSibling.Text + Node.GetLastChild.Text); Told := \'\';\n'
                    'Node.CustomSort(@Backwards, 0); Tell; Node.AlphaSort; Other.MoveTo(Kept.Items[0], naAddChildFirst); Tell; Other.MoveTo(Kept.Items[0], naInsert); Tell;\n'
                    'Node.MoveTo(Node.GetFirstChild, naAddChild); Tell;\n'
                    '{ the selected node goes: the next one is; Data can be given back in OnDeletion }\n'
                    'Kept.Selected := Kept.Items[0]; Kept.Selected.Delete; Said.Add(Kept.Selected.Text); Tell; Node.Free; Tell;\n'
                    'Hit := Kept.GetHitTestInfoAt(5, 135); Said.Add(BoolToStr(htNowhere in Hit, True) + BoolToStr(Kept.GetNodeAt(5, 5) = Kept.Items.GetFirstNode, True));\n'
                    'with Kept.Items[0].DisplayRect(True) do Said.Add(BoolToStr((Left > 0) and (Right > Left) and (htOnItem in Kept.GetHitTestInfoAt(Left + 2, Top + 2)), True));\n'
                    'Kept.FullExpand; Told := \'\'; Show; Update; Shot := TBitmap.Create; Shot.SetSize(140, 150); for var Shown := 0 to ControlCount - 1 do PaintControlTo(Controls[Shown], Shot.Canvas.Handle, Round(Controls[Shown].Left), Round(Controls[Shown].Top)); I := 0; for var Y := 0 to 139 do for var X := 0 to 129 do if (Shot.Canvas.Pixels[X, Y] and $FF > 180) and (Shot.Canvas.Pixels[X, Y] and $FF00 < $6000) then Inc(I); Said.Add(BoolToStr(I > 5, True)); Shot.Free;\n'
                    'Branch := TBranch.Create(Self); Same(Branch); Branch.Parent := Self; Branch.Items.Assign(Kept.Items); Said.Add(IntToStr(Branch.Items.Count) + Branch.Items[1].Text);\n'
                    'Branch.SaveToFile(ParamStr(1) + \'.tree\'); Branch.Items.Clear; Branch.LoadFromFile(ParamStr(1) + \'.tree\'); Said.Add(IntToStr(Branch.Items.Count) + IntToStr(Branch.Items[1].Level)); Branch.Free;\n'
                    'Kept.Items.Clear; Tell; Said.Add(BoolToStr(Kept.Selected = nil, True));\n'
                    'for I := 0 to 19999 do Node := Kept.Items.AddChild(nil, \'x\'); Said.Add(IntToStr(Kept.Items.Count) + IntToStr(Node.AbsoluteIndex)); Kept.OnDeletion := nil;\n'
                    'Said.SaveToFile(ParamStr(1)); Said.Free; Halt(0); end; end.'}), '--adapters', f'--out={WORK / "trees-out"}')
    check(code == 0 and not result['migrate'].get('todo'), 'tree: nothing left to do', result)
    code, result = lumi('build', WORK / 'trees-out')
    check(code == 0, 'tree: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'trees.txt'
        subprocess.run([next((WORK / 'trees-out').rglob('Trees.exe')), said], timeout=300)
        said = said.read_text('utf-8-sig').split('\n') if said.is_file() else ['nothing said']
        check([line.strip() for line in said if line.strip()] == [
            '0one1deep0two/', '40', 'True', 'one', '0one1deep0two/eonecdeepcone',
            '0one1deep0two0shut1a1ab1b1c/', 'False7atwoabcc', '0one1deep0two0shut1c1b1ab1a/', '0one1b1deep0two0shut1a1ab1c/', '0b0one1deep0two0shut1a1ab1c/',
            '0b0one1deep0two0shut1a1ab1c/', 'one', '0one1deep0two0shut1a1ab1c/cbdbcone', '0one1deep0two/dcdabdadshut',
            'TrueTrue', 'True', 'True', '3deep', '31', '/dtwoddeepdone', 'True', '2000019999'], 'tree: nodes, order, moves, events, drawing', said)


# a component of another form; a value that is not here goes out with its line

@side_by_side
def across_checks():
    code, result = lumi('migrate', source('across', {
        'Across.dpr': "program Across; uses Forms, Main in 'Main.pas' {MainForm}, Side in 'Side.pas' {SideForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); end.",
        'Main.dfm': form('MainForm', ''),
        'Side.dfm': form('SideForm', '  object Note: TMemo\n    Left = 1\n    Top = 2\n    Width = 30\n    Height = 40\n  end\n  object Choice: TListBox\n    Left = 1\n    Top = 60\n    Width = 30\n    Height = 40\n  end\n'),
        'Side.pas': 'unit Side; interface uses Classes, Controls, StdCtrls, Forms; type TSideForm = class(TForm) Note: TMemo; Choice: TListBox; end; var SideForm: TSideForm; implementation {$R *.dfm} end.',
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, Side; type TMainForm = class(TForm) public procedure Go(AForm: TForm; AStyle: TFormStyle); end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'procedure TMainForm.Go; begin SideForm.Note.BorderStyle := bsNone; SideForm.Choice.ItemIndex := 1;\nAForm.Align := alCustom;\nAForm.FormStyle := fsMDIChild;\nAForm.FormStyle := AStyle; end; end.'}),
        '--adapters', f'--out={WORK / "across-out"}')
    text = (WORK / 'across-out/Main.pas').read_text('utf-8-sig')
    check('{ migrate: SideForm.Note.BorderStyle := bsNone }' in text and 'SideForm.Choice.SelectedIndex := 1' in text, "a component of another form's", text)
    check('{ migrate: AForm.Align := alCustom }' in text and 'AForm.FormStyle := AStyle' in text and any(note['subject'] == 'alCustom' for note in result['migrate']['notes']), 'a value that is not here', text)
    # MDI is here (2026-12-25): the styles of Delphi's MDI stay as they are
    check('\nAForm.FormStyle := fsMDIChild;' in text and not any(note['subject'] == 'fsMDIChild' for note in result['migrate']['notes']), 'MDI: fsMDIChild is kept', text)
    code, result = lumi('build', WORK / 'across-out')
    check(code == 0, "a component of another form's: the project builds", result['diagnostics'])


# items of menus that code names; a control on one that another form has itself
source('menus', {
    'VendorSheets.pas': 'unit VendorSheets; interface uses Classes, Controls, Menus; type TVendorMenu = class(TPopupMenu) end; TVendorSheet = class(TCustomControl) end; TVendorFormSheet = class(TVendorSheet) end; implementation end.'})


@side_by_side
def menus_checks():
    code, result = lumi('migrate', source('menus', {
        'Picks.dpr': "program Picks; uses Forms, Main in 'Main.pas' {MainForm}, Side in 'Side.pas' {SideForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Go; end.",
        'Side.dfm': form('SideForm', '  object Sheet: TVendorSheet\n  end\n  object Menu: TVendorMenu\n    object Third: TMenuItem\n      Caption = \'three\'\n    end\n  end\n'),
        'Side.pas': 'unit Side; interface uses Classes, Controls, Forms, Menus, VendorSheets; type TSideForm = class(TForm) Sheet: TVendorSheet; Menu: TVendorMenu; Third: TMenuItem; procedure Go; end; var SideForm: TSideForm; implementation {$R *.dfm} uses SysUtils; procedure TSideForm.Go; begin Third.Visible := False; end; end.',
        'Main.dfm': form('MainForm', '  WindowState = wsMaximized\n  object Sheet: TVendorFormSheet\n  end\n  object Popup: TPopupMenu\n    object First: TMenuItem\n      Caption = \'one\'\n      object Second: TMenuItem\n        Caption = \'two\'\n      end\n    end\n'
                                     '    object Unnamed: TMenuItem\n      Caption = \'three\'\n    end\n  end\n'),
        'Main.pas': 'unit Main;\ninterface\nuses Classes, SysUtils, Controls, Forms, Menus, VendorSheets, Side;\ntype\n  TMainForm = class(TForm)\n    Popup: TPopupMenu;\n    First, Second: TMenuItem;\n'
                    '    Unnamed: TMenuItem;\n    Sheet: TVendorFormSheet;\n    procedure Go;\n  private\n    FCount: Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    'procedure TMainForm.Go;\nvar Added: TMenuItem;\nbegin\n  Added := TMenuItem.Create(Self);\n  Added.Caption := \'added\';\n  Popup.Items.Add(Added);\n  Second.Enabled := False;\n  First.Caption := \'changed\';\n  Halt(Ord((Popup.Items[0].Caption = \'changed\') and not Second.Enabled and Assigned(Sheet) and (Popup.Items[2].Caption = \'added\') and (WindowState = wsMaximized)) + 6);\nend;\nend.\n'}),
        '--adapters', f'--out={WORK / "menus-out"}')
    text = (WORK / 'menus-out/Main.pas').read_text('utf-8-sig')
    check(code in (0, 3) and 'function Second: TMenuItem;' in text and 'function Unnamed' not in text, 'items of a menu that code names', text)
    code, result = lumi('build', WORK / 'menus-out')
    check(code == 0, 'items of a menu: the project builds', result['diagnostics'])
    check(code == 0 and subprocess.run([next((WORK / 'menus-out').rglob('Picks.exe'))], timeout=30).returncode == 7, 'items of a menu: they are those of the menu, one made in code too, and the form keeps its WindowState')


# names that are words of the language here; what a form has no more
source('words', {
    'VendorSocket.pas': 'unit VendorSocket; interface uses Classes; type TVendorSocket = class(TComponent) public\n'
                        '  procedure Send(const Value: Word); overload;\n  procedure Send(Value: TStream; AutoFree: Boolean = True); overload; end; implementation\n'
                        'procedure TVendorSocket.Send(const Value: Word); begin end;\nprocedure TVendorSocket.Send(Value: TStream; AutoFree: Boolean); begin end;\nend.'})


@side_by_side
def words_checks():
    code, result = lumi('migrate', source('words', {
        'Named.dpr': "program Named; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Match(3)); end.",
        'Main.dfm': form('MainForm', '  object Socket: TVendorSocket\n  end\n  object Go: TBitBtn\n  end\n'),
        'Main.pas': 'unit Main;\ninterface\nuses Classes, Controls, Forms, Buttons, VendorSocket;\ntype\n  TPlace = record\n    X: Integer;\n    class operator Equal(const A, B: TPlace): Boolean;\n  end;\n'
                    '  TMainForm = class(TForm)\n    Socket: TVendorSocket;\n    Go: TBitBtn;\n    function Match(Operator: Integer): Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    'class operator TPlace.Equal(const A, B: TPlace): Boolean;\nbegin\n  Result := A.X = B.X;\nend;\n'
                    'function TMainForm.Match(Operator: Integer): Integer;\nvar\n  Defer: Integer;\n  Other: TCustomForm;\nbegin\n  Defer := 4;\n  Other := Self;\n  Go.Glyph := nil;\n  Socket.Send(nil, True);\n'
                    '  if Other.OldCreateOrder then\n    Defer := 0;\n  if Self.Go <> nil then\n    Result := Operator + Defer;\nend;\nend.\n'}),
        '--adapters', f'--out={WORK / "words-out"}')
    text = (WORK / 'words-out/Main.pas').read_text('utf-8-sig')
    check(code in (0, 3) and 'function &Match(&Operator: Integer)' in text and 'class operator Equal' in text and 'if False then' in text, 'names that are words here', text)
    code, result = lumi('build', WORK / 'words-out')
    check(code == 0, 'names that are words here: the project builds', result['diagnostics'])
    check(code == 0 and subprocess.run([next((WORK / 'words-out').rglob('Named.exe'))], timeout=30).returncode == 7, 'names that are words here: it runs')


# a control of the project's that is only named like one of ours, with the member itself
source('named-like', {
    'VendorTabs.pas': 'unit VendorTabs; interface uses Classes, Controls; type TButton = class(TCustomControl) end; TVendorTabs = class(TCustomControl) private FAt: Integer; public property ActivePageIndex: Integer read FAt write FAt; end; '
                      'TVendorAlign = (vaNear, vaFar); TVendorPageControl = class(TVendorTabs) private FHot: Boolean; FAlign: TVendorAlign; published property HotTrack: Boolean read FHot write FHot; '
                      'property TabPosition: TVendorAlign read FAlign write FAlign; end; implementation end.',
    'VendorPages.pas': 'unit VendorPages; interface uses Classes, Controls; type TVendorLabel = class(TCustomControl) private FAuto: Boolean; published property Auto: Boolean read FAuto write FAuto; end; '
                       'TVendorBand = class(TCustomControl) published property Font; property Color; end; '
                       'implementation end.'})


@side_by_side
def named_like_checks():
    code, result = lumi('migrate', source('named-like', {
        'Like.dpr': "program Like; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Tell; end.",
        'Main.dfm': form('MainForm', '  object Pages: TVendorPageControl\n    Left = 1\n    Top = 2\n    Width = 30\n    Height = 40\n    AlignWithMargins = True\n    Margins.Left = 7\n    ShowHint = True\n    HotTrack = True\n    TabPosition = vaFar\n  end\n'
                         '  object Press: TButton\n    Left = 1\n    Top = 90\n    Width = 30\n    Height = 20\n    Caption = \'Go\'\n    Default = True\n    WordWrap = True\n    ElevationRequired = True\n  end\n  object Title: TVendorLabel\n    Left = 1\n    Top = 50\n    Width = 30\n    Height = 40\n    Auto = True\n  end\n  object Band: TVendorBand\n    Left = 1\n    Top = 150\n    Width = 718\n    Height = 26\n    Color = clWhite\n    Font.Color = clWindowText\n    Font.Height = -24\n    Font.Name = \'Gulim\'\n    Font.Style = [fsBold]\n    ParentFont = False\n  end\n'
                         '  object Edge: TShape\n    Left = 90\n    Top = 50\n    Width = 30\n    Height = 30\n    Pen.Style = psInsideFrame\n  end\n  object Dots: TShape\n    Left = 50\n    Top = 50\n    Width = 30\n    Height = 1\n    Pen.Style = psDot\n  end\n').replace('  object Pages', '  TransparentColorValue = clGreen\n  object Pages', 1),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, Graphics, StdCtrls, ExtCtrls, VendorTabs, VendorPages; type TMainForm = class(TForm) Pages: TVendorPageControl; Title: TVendorLabel; Band: TVendorBand; Press: StdCtrls.TButton; Dots, Edge: TShape; public procedure Go; procedure Tell; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'procedure TMainForm.Tell; begin if (Band.Font.Height = -24) and (Band.Font.Name = \'Gulim\') and (fsBold in Band.Font.Style) and (Band.Color = clWhite) and (Band.Width = 718) then Halt(42); Halt(1); end;\n'
                    'procedure TMainForm.Go; begin Pages.ActivePageIndex := 1; Pages.Top := Pages.Left + 3; Dots.Pen.Style := psDash; end; end.'}), '--adapters', f'--out={WORK / "named-like-out"}')
    text = (WORK / 'named-like-out/Main.pas').read_text('utf-8-sig')
    check(code == 3 and 'Pages.ActivePageIndex := 1' in text, 'a member the control declares itself stays', text)
    written = (WORK / 'named-like-out/Main.form').read_text('utf-8-sig')
    check(subjects(result, 'todo') == {'TButton.ElevationRequired'} and 'WordWrap = true' in written and 'Pages.Top := Pages.Left + 3' in text and 'Dots.Pen.Style := psDash' in text and 'Pen.Style = psDot' in written and
          'TabPosition = vaFar' in written and 'Margins.Left = 7' in written and 'ShowHint = true' in written and 'Auto = true' in written, 'a control of the project: its place and its own values stay', (result, text, written))
    code, result = lumi('build', WORK / 'named-like-out')
    check(code == 0, 'a member the control declares itself: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'named-like-out').rglob('Like.exe'))], timeout=30).returncode == 42, 'a control that draws itself has its font and its color', written)


# a color behind a text is seen only where Transparent is off, in Delphi as here
@side_by_side
def label_color_checks():
    texts = ''.join(f"  object Text{i}: {kind}\n    Left = 10\n    Top = {10 + i * 30}\n    Width = 80\n    Height = 17\n    AutoSize = False\n    Caption = 'x'\n    Color = clLime\n    ParentColor = False\n{seen}  end\n"
                    for i, (kind, seen) in enumerate([('TLabel', '    Transparent = False\n'), ('TLabel', ''), ('TStaticText', '    Transparent = False\n'), ('TStaticText', '')]))
    code, result = lumi('migrate', source('label-color', {
        'Texts.dpr': "program Texts; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', texts),
        'Main.pas': 'unit Main; interface uses Windows, Classes, Graphics, Controls, Forms, StdCtrls; type TMainForm = class(TForm) Text0, Text1: TLabel; Text2, Text3: TStaticText; public function Value: Integer; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'function TMainForm.Value: Integer; var I: Integer; Picture: TBitmap; begin Result := 0; Show; Update; Picture := TBitmap.Create; Picture.SetSize(300, 200);\n'
                    'for I := 0 to ControlCount - 1 do begin PaintControlTo(Controls[I], Picture.Canvas.Handle, Controls[I].Left, Controls[I].Top); if Picture.Canvas.Pixels[80, Controls[I].Top + 8] = clLime then Result := Result or (1 shl I); end; end; end.\n'}),
        f'--out={WORK / "label-color-out"}')
    check(code == 0, 'the color behind a text: converted', result)
    code, result = lumi('build', WORK / 'label-color-out')
    check(code == 0, 'the color behind a text: the project builds', result['diagnostics'])
    if code == 0:
        drawn = subprocess.run([next((WORK / 'label-color-out').rglob('Texts.exe'))], timeout=30).returncode
        check(drawn == 5, 'the color behind a text: drawn only where Transparent is off', drawn)


# a data set in memory: its columns, its indexes and the order; totals are told, for they are said in another way
@side_by_side
def data_set_checks():
    code, result = lumi('migrate', source('data-set', {
        'Rows.dpr': "program Rows; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', "  object Lines: TClientDataSet\n    Aggregates = <\n      item\n        Active = True\n        Expression = 'SUM(Id)'\n      end>\n"
                                     "    FieldDefs = <\n      item\n        Name = 'Id'\n        DataType = ftInteger\n      end\n      item\n        Name = 'Text'\n        DataType = ftString\n        Size = 20\n      end>\n"
                                     "    IndexDefs = <\n      item\n        Name = 'ByText'\n        Fields = 'Text'\n      end>\n    IndexFieldNames = 'Id'\n    Params = <>\n    StoreDefs = True\n  end\n"
                                     "  object Others: TClientDataSet\n    Aggregates = <>\n    Params = <>\n  end\n"),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, DB, DBClient; type TMainForm = class(TForm) Lines: TClientDataSet; Others: TClientDataSet; public function Value: Integer; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    "function TMainForm.Value: Integer; begin Lines.CreateDataSet; Lines.AppendRecord([20, 'a']); Lines.AppendRecord([3, 'b']); Lines.First; Result := Lines.FieldByName('Id').AsInteger; Lines.IndexName := 'ByText'; Lines.First; Result := Result + Lines.FieldByName('Id').AsInteger; end; end.\n"}),
        '--adapters', f'--out={WORK / "data-set-out"}')
    written = (WORK / 'data-set-out/Main.form').read_text('utf-8-sig')
    told = [(note['component'], note['subject']) for note in result['migrate']['notes'] if note['grade'] == 'todo']
    check(told == [('Lines', 'TClientDataSet.Aggregates')], 'a data set in memory: only its totals are left to do', (told, written))
    code, result = lumi('build', WORK / 'data-set-out')
    check(code == 0, 'a data set in memory: the project builds', (result['diagnostics'], written))
    if code == 0:
        check(subprocess.run([next((WORK / 'data-set-out').rglob('Rows.exe'))], timeout=30).returncode == 23, 'a data set in memory: its indexes put the rows in order')


# names two units of the platform's have: the one Delphi means
@side_by_side
def shared_name_checks():
    code, result = lumi('migrate', source('shared-names', {
        'Names.dpr': "program Names; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm'),
        'Main.pas': 'unit Main;\ninterface\nuses Windows, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, StdCtrls, ExtCtrls;\ntype\n  TBox = class(TCustomControl)\n  published\n    property BevelKind;\n  end;\n  TMainForm = class(TForm)\n  public\n    Item: TListItem;\n    Column: TListColumn;\n    Bevel: TBevelKind;\n    Shown: TWindowState;\n'
                    '    Kind: TFrameClass;\n    function Value: Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    "function TMainForm.Value: Integer;\nvar\n  Box: TBox;\nbegin\n  Box := TBox.Create(Self);\n  Box.BevelKind := bkNone;\n  Bevel := bkFlat;\n  Shown := wsMaximized;\n  if Item <> nil then\n    Item.SubItems.Add('x');\n  if Column <> nil then\n    Column.Caption := 'x';\n"
                    '  if (Box.BevelKind <> bkNone) or (Bevel = bkTile) or (Kind <> nil) or (Shown = wsNormal) then\n    Exit(1);\n  Result := 42;\nend;\nend.\n'}),
        '--adapters', f'--out={WORK / "shared-names-out"}')
    text = (WORK / 'shared-names-out/Main.pas').read_text('utf-8-sig')
    code, built = lumi('build', WORK / 'shared-names-out')
    check(code == 0 and result['migrate']['todo'] == 0, 'names two units have: the project builds', (built['diagnostics'], result, text))
    if code == 0:
        check(subprocess.run([next((WORK / 'shared-names-out').rglob('Names.exe'))], timeout=30).returncode == 42, 'names two units have: the values are the ones Delphi means')


# the user chooses a VCL style: a theme here
@side_by_side
def vcl_styles_checks():
    code, result = lumi('migrate', source('styles', {
        'Skins.dpr': "program Skins; uses Forms, Vcl.Themes, Vcl.Styles, Main in 'Main.pas' {MainForm}; begin Application.Initialize; TStyleManager.TrySetStyle('Carbon'); Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', '  object Choice: TComboBox\n    Left = 1\n    Top = 1\n    Width = 90\n    Height = 21\n  end\n'),
        'Main.pas': 'unit Main;\ninterface\nuses Classes, SysUtils, Controls, Forms, StdCtrls, Vcl.Themes;\ntype\n  TMainForm = class(TForm)\n    Choice: TComboBox;\n  public\n    function Value: Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    "function TMainForm.Value: Integer;\nvar\n  I: Integer;\n  Name: string;\nbegin\n  Result := 1;\n  for I := 0 to Length(TStyleManager.StyleNames) - 1 do\n    Choice.Items.Add(TStyleManager.StyleNames[I]);\n"
                    "  for Name in TStyleManager.StyleNames do\n    if Choice.Items.IndexOf(Name) < 0 then\n      Exit;\n  TStyleManager.SetStyle('Windows10 Dark');\n  TStyleManager.SetStyle(Choice.Items[0]);\n  if TStyleManager.ActiveStyle.Name <> Choice.Items[0] then\n    Exit;\n"
                    '  TStyleManager.TrySetStyle(Choice.Items[Choice.Items.Count - 1]);\n  if (Choice.Items.Count > 1) and (TStyleManager.ActiveStyle.Name = Choice.Items[Choice.Items.Count - 1]) then\n    Result := 42;\nend;\nend.\n'}),
        '--adapters', f'--out={WORK / "styles-out"}')
    text = (WORK / 'styles-out/Main.pas').read_text('utf-8-sig')
    check('TStyleManager.SetStyle' in str(subjects(result, 'check')) and "{ migrate: TStyleManager.SetStyle('Windows10 Dark') }" in text, 'VCL styles: one of Delphi\'s by name is out', (result, text))
    code, result = lumi('build', WORK / 'styles-out')
    check(code == 0, 'VCL styles: the project builds', (result['diagnostics'], text))
    if code == 0:
        check(subprocess.run([next((WORK / 'styles-out').rglob('Skins.exe'))], timeout=30).returncode == 42, 'VCL styles: the themes are there to choose from')


# an MDI main form that draws into the client window itself, or asks for its place in a condition
@side_by_side
def mdi_window_checks():
    code, result = lumi('migrate', source('mdi-window', {
        'Back.dpr': "program Back; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm').replace('  ClientHeight', '  FormStyle = fsMDIForm\n  ClientHeight', 1),
        'Main.pas': 'unit Main;\ninterface\nuses Windows, Messages, Classes, Controls, Forms;\ntype\n  TMainForm = class(TForm)\n  private\n    FInstance, FBefore: Pointer;\n    procedure ClientProc(var Message: TMessage);\n  public\n    procedure HideBars;\n'
                    '    function Value: Integer;\n    constructor Create(AOwner: TComponent); override;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    'constructor TMainForm.Create(AOwner: TComponent);\nbegin\n  inherited;\n  FInstance := MakeObjectInstance(ClientProc);\n  FBefore := Pointer(GetWindowLong(ClientHandle, GWL_WNDPROC));\n  SetWindowLong(ClientHandle, GWL_WNDPROC, LongInt(FInstance));\nend;\n'
                    'procedure TMainForm.ClientProc(var Message: TMessage);\nbegin\n  with Message do\n    case Msg of\n      WM_ERASEBKGND: Result := 1;\n    else\n      Result := CallWindowProc(FBefore, ClientHandle, Msg, WParam, LParam);\n    end;\nend;\n'
                    'procedure TMainForm.HideBars;\nbegin\n  if ClientHandle <> 0 then\n  begin\n    if GetWindowLong(ClientHandle, GWL_USERDATA) = 0 then\n      SetWindowLong(ClientHandle, GWL_USERDATA, SetWindowLong(ClientHandle, GWL_WNDPROC, 1));\n  end;\nend;\n'
                    'function TMainForm.Value: Integer;\nvar\n  R, Inside: TRect;\nbegin\n  Result := 1;\n  HideBars;\n  if GetWindowRect(ClientHandle, R) then\n    Result := R.Right - R.Left;\n'
                    '  if GetClientRect(Application.MainForm.ClientHandle, Inside) then\n  begin\n    if (Result > 1) and (Inside.Right > 0) then\n      Result := 42;\n  end\n  else\n    Result := 2;\nend;\nend.\n'}),
        '--adapters', f'--out={WORK / "mdi-window-out"}')
    text = (WORK / 'mdi-window-out/Main.pas').read_text('utf-8-sig')
    check([note['subject'] for note in result['migrate']['notes'] if note['grade'] == 'todo'] == ['SetWindowLong'], 'MDI: a window procedure of its own is told once', (result, text))
    code, result = lumi('build', WORK / 'mdi-window-out')
    check(code == 0, 'MDI: the project with a window procedure builds', (result['diagnostics'], text))
    if code == 0:
        check(subprocess.run([next((WORK / 'mdi-window-out').rglob('Back.exe'))], timeout=30).returncode == 42, 'MDI: the area in a condition')


# the table names the units the platform has: one added since is missing there, and the converter would drop it
@side_by_side
def unit_list_checks():
    units = json.loads((ROOT / 'source/ide/data/migrate/vcl.json').read_text('utf-8-sig'))['units']
    have = {item.stem.lower() for item in (ROOT / 'source').rglob('*.pas') if 'ide' not in item.relative_to(ROOT / 'source').parts[:1]}
    check([name for name in units['delphi'] if name.lower() in have] == [], "units: none the platform has is listed as Delphi's alone")
    check([name for name in units['here'] if name.lower() not in have] == [], 'units: those listed as here are here')
    check([name for name in units['gone'] if name.lower() in have] == [], 'units: none the platform has is dropped')


# the Internet functions keep their unit
@side_by_side
def wininet_checks():
    consts = lumi('migrate', source('consts', {'Texts.dpr': "program Texts; uses SysUtils, Consts; begin Halt(Length(SOKButton) + Ord(SMsgDlgYes <> '') * 40); end."}), f'--out={WORK / "consts-out"}')
    code, result = lumi('build', WORK / 'consts-out')
    check(code == 0, "Consts: the texts of Delphi's buttons are there", (result['diagnostics'], consts))
    code, result = lumi('migrate', source('wininet', {'Inet.dpr': 'program Inet; uses Windows, WinInet; var Net: HINTERNET; begin Net := nil; if InternetCloseHandle(Net) then Halt(1); Halt(INTERNET_OPEN_TYPE_DIRECT + 41); end.'}), f'--out={WORK / "wininet-out"}')
    code, result = lumi('build', WORK / 'wininet-out')
    check(code == 0, 'WinInet: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'wininet-out').rglob('Inet.exe'))], timeout=30).returncode == 42, 'WinInet: it runs')


# a menu becomes a TMenuBar of the platform's, also where the project has a class of that name
@side_by_side
def menu_bar_checks():
    code, result = lumi('migrate', source('menubar', {
        'Bars.dpr': "program Bars; uses Forms, Other in 'Other.pas', Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Other.pas': 'unit Other;\ninterface\nuses Classes;\ntype\n  TMenuBar = class(TComponent)\n  end;\nimplementation\nend.\n',
        'Main.dfm': form('MainForm', 'Menu = MainMenu1\nobject Below: TPanel\n Left = 0\n Top = 0\n Width = 250\n Height = 30\n Align = alTop\n end\nobject Free: TButton\n Left = 8\n Top = 40\n Width = 90\n Height = 30\n end\nobject MainMenu1: TMainMenu\n object mnuFile: TMenuItem\n Caption = \'File\'\n object mnuSkin: TMenuItem\n Caption = \'Skin\'\n end\n end\n end\n'),
        'Main.pas': 'unit Main;\ninterface\nuses Classes, Forms, Menus, ExtCtrls, StdCtrls;\ntype\n  TMainForm = class(TForm)\n    Below: TPanel;\n    Free: TButton;\n    MainMenu1: TMainMenu;\n    mnuFile: TMenuItem;\n    mnuSkin: TMenuItem;\n  public\n    function Value: Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    'function TMainForm.Value: Integer;\nvar\n  Item: TMenuItem;\nbegin\n  Item := TMenuItem.Create(nil);\n  Item.Caption := \'One\';\n  mnuSkin.Add(Item);\n  Result := 41 + mnuSkin.Count;\n  if (Below.Top <> 26) or (Free.Top <> 66) or (ClientHeight <> 151) then\n    Result := 1;\nend;\nend.\n'}),
        f'--out={WORK / "menubar-out"}')
    text = (WORK / 'menubar-out/Main.form').read_text('utf-8-sig')
    check('mnuSkin' in text, "a menu bar: its items are there beside a class of that name", (result, text))
    code, result = lumi('build', WORK / 'menubar-out')
    check(code == 0, 'a menu bar: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'menubar-out').rglob('Bars.exe'))], timeout=30).returncode == 42, 'a menu bar: an item is added')


# the names of package files in the code
@side_by_side
def package_name_checks():
    code, result = lumi('migrate', source('package-names', {'Names.dpr': "program Names; uses SysUtils; const Filter = 'Modules (*.bpl)|*.BPL'; Other = 'a.bplist'; begin Halt(Pos('.fpl', Filter) + Pos('.FPL', Filter) + Pos('.bplist', Other) + Length(ExtractFileExt('x.bpl'))); end."}), f'--out={WORK / "package-names-out"}')
    text = (WORK / 'package-names-out/Names.fpr').read_text('utf-8-sig')
    check("'Modules (*.fpl)|*.FPL'" in text and "'a.bplist'" in text and "'x.fpl'" in text, 'package files: .bpl in a text is .fpl', text)
    check([note['subject'] for note in result['migrate']['notes']].count('.bpl') == 1, 'package files: told once', result)


# ANSI text given to a function without a letter: its A one
@side_by_side
def ansi_call_checks():
    code, result = lumi('migrate', source('ansi-calls', {'Ansi.dpr': "program Ansi; uses Windows, SysUtils; var DC: HDC; Text: AnsiString; Size, Wide: TSize; begin Text := 'width'; DC := GetDC(0);\n"
        "GetTextExtentPoint32(DC, PAnsiChar(Text), Length(Text), Size); Windows.GetTextExtentPoint32(DC, PChar(string(Text)), Length(Text), Wide);\n"
        "OutputDebugString(PAnsiChar(Text)); OutputDebugString(PChar(string(PAnsiChar(Text)))); ReleaseDC(0, DC); if (Size.cx = Wide.cx) and (Size.cx > 0) then Halt(42); end."}), f'--out={WORK / "ansi-calls-out"}')
    text = (WORK / 'ansi-calls-out/Ansi.fpr').read_text('utf-8-sig')
    check(text.count('GetTextExtentPoint32A(') == 1 and text.count('OutputDebugStringA(') == 1, 'ANSI text: the A function', text)
    code, result = lumi('build', WORK / 'ansi-calls-out')
    check(code == 0, 'ANSI text: the program builds', (result['diagnostics'], text))
    if code == 0:
        check(subprocess.run([next((WORK / 'ansi-calls-out').rglob('Ansi.exe'))], timeout=30).returncode == 42, 'ANSI text: measured as the wide one is')


# a short string constant with letters outside ASCII: a string
@side_by_side
def short_text_checks():
    code, result = lumi('migrate', source('short-text', {'Days.dpr': "program Days; const Day: array[1..2] of string[2] = ('일', '월'); Code: string[3] = 'ab'; var Room: string[4]; "
        "begin Room := Code; if (Day[2] = '월') and (Room = 'ab') then Halt(42); end."}), f'--out={WORK / "short-text-out"}')
    text = (WORK / 'short-text-out/Days.fpr').read_text('utf-8-sig')
    check('of string = (' in text and 'Code: string[3]' in text and 'Room: string[4]' in text, 'short text: the constant with such letters is a string', text)
    code, result = lumi('build', WORK / 'short-text-out')
    check(code == 0, 'short text: the program builds', (result['diagnostics'], text))


# two files of one unit: the one the program names is the unit, the other one is no part of it
@side_by_side
def shadowed_unit_checks():
    code, result = lumi('migrate', source('shadowed', {
        'Dial.dpr': "program Dial; uses Phone in 'call\\Phone.pas'; begin Halt(Number); end.",
        'arch/Old.dpr': "program Old; uses Ring in 'gone\\\\Ring.pas'; begin end.",
        'call/Ring.pas': 'unit Ring; interface implementation end.',
        'call/Phone.pas': 'unit Phone; interface function Number: Integer; implementation function Number: Integer; begin Result := 42; end; end.',
        'old/Phone.pas': 'unit Phone; interface function Number: Integer; implementation function Number: Integer; begin Result := Missing; end; end.'}), f'--out={WORK / "shadowed-out"}')
    out = WORK / 'shadowed-out'
    check((out / 'call/Ring.pas').exists(), 'a unit of one file stays though a program names a place nothing is at', [str(f) for f in out.rglob('*.pas')])
    check((out / 'call/Phone.pas').exists() and not (out / 'old/Phone.pas').exists(), 'a unit of two files: the one the program names', [str(f) for f in out.rglob('*.pas')])
    check([note['subject'] for note in result['migrate']['notes']].count('Phone') == 1, 'a unit of two files: the other one is told', result)
    code, result = lumi('build', out)
    check(code == 0, 'a unit of two files: the program builds', result['diagnostics'])


# a program that names files further up than its own folder: Delphi's projects often share their base forms that way
@side_by_side
def files_further_up_checks():
    top = source('further', {
        'shared/Base.dfm': form('BaseForm', '  object Shut: TButton\n    Left = 10\n    Top = 10\n    Width = 75\n    Height = 25\n  end\n'),
        'shared/Base.pas': 'unit Base; interface uses Classes, Controls, Forms, StdCtrls; type TBaseForm = class(TForm) Shut: TButton; end; implementation {$R *.dfm} end.',
        'shared/Other.pas': 'unit Other; interface implementation nonsense end.',
        'apps/one/One.dpr': "program One; uses Forms, Main in 'Main.pas' {MainForm}, Base in '..\\..\\shared\\Base.pas' {BaseForm}; "
                            'begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Application.Run; end.',
        'apps/one/Main.dfm': form('MainForm', "  inherited Shut: TButton\n    Caption = 'Close'\n  end\n", 'inherited'),
        'apps/one/Main.pas': 'unit Main; interface uses Base; type TMainForm = class(TBaseForm) end; var MainForm: TMainForm; implementation {$R *.dfm} end.'})
    out = WORK / 'further-out'
    for arguments in (['--check'], [f'--out={out}']):
        code, result = lumi('migrate', top / 'apps/one', *arguments)
        check(code == 0 and not subjects(result, 'todo') and result['migrate']['forms'] == 2, f'files further up: the base form is read {arguments[0][:7]}', result)
    made = sorted(str(f.relative_to(out)).replace('\\', '/') for f in out.rglob('*') if f.suffix in ('.pas', '.form', '.fpr', '.lumiproj'))
    check(made == ['apps/one/Main.form', 'apps/one/Main.pas', 'apps/one/One.fpr', 'apps/one/One.lumiproj', 'shared/Base.form', 'shared/Base.pas'],
          'files further up: the folders are as they were, with the files it names alone', made)
    check('apps\\one' in next((note['text'] for note in result['migrate']['notes'] if note['subject'] == 'folders'), ''), 'files further up: where the project is now is told', result)
    code, result = lumi('build', out / 'apps/one')
    check(code == 0, 'files further up: the program builds', result['diagnostics'])


# the title of a grid's column is a text
@side_by_side
def column_title_checks():
    code, result = lumi('migrate', source('column-title', {'Titles.dpr': "program Titles; uses DBGrids; var Grid: TDBGrid; begin Grid := TDBGrid.Create(nil); Grid.Columns.Add; "
        "Grid.Columns[0].Title.Caption := 'Name'; if Grid.Columns[0].Title.Caption = 'Name' then Halt(42); end."}), f'--out={WORK / "column-title-out"}')
    text = (WORK / 'column-title-out/Titles.fpr').read_text('utf-8-sig')
    check('Title.Caption' not in text and "Columns[0].Title := 'Name'" in text, 'column title: the title is the text', text)
    code, result = lumi('build', WORK / 'column-title-out')
    check(code == 0, 'column title: the program builds', (result['diagnostics'], text))


# Windows.SIZE: the same thing, with the name TSize has
@side_by_side
def size_type_checks():
    code, result = lumi('migrate', source('size-type', {'Sizes.dpr': "program Sizes; uses Windows; var S: SIZE;\n"
        "function Get: SIZE; begin Result.cx := 3; Result.cy := 4; end;\n"
        "begin S := Get; Halt(S.cx + S.cy); end."}), f'--out={WORK / "size-type-out"}')
    text = (WORK / 'size-type-out/Sizes.fpr').read_text('utf-8-sig')
    check(not result['migrate'].get('todo'), 'the size of a window: nothing left to do', result)
    check(': TSize' in text and ': SIZE' not in text, 'the size of a window: the type has the name TSize has', text)
    code, result = lumi('build', WORK / 'size-type-out')
    check(code == 0, 'the size of a window: the program builds', (result['diagnostics'], text))
    if code == 0:
        check(subprocess.run([next((WORK / 'size-type-out').rglob('Sizes.exe'))], timeout=30).returncode == 7, 'the size of a window: cx and cy')


# a base class chosen by a condition: not FireMonkey's
@side_by_side
def conditional_base_checks():
    unit = ("unit Parts; interface uses Classes; type {$IFDEF FMXBASE} TRoot = class(TFmxObject); {$ELSE} TRoot = class(TComponent); {$ENDIF} "
        "TPart = class(TRoot) private FSize: Integer; published property Size: Integer read FSize write FSize; end; implementation end.")
    code, result = lumi('migrate', source('conditional-base', {'Parts.pas': unit,
        'Main.pas': "unit Main; interface uses Forms, Classes, Parts; type TForm1 = class(TForm) Part1: TPart; end; var Form1: TForm1; implementation {$R *.dfm} end.",
        'Main.dfm': "object Form1: TForm1\n  object Part1: TPart\n    Size = 3\n  end\nend\n",
        'Based.dpr': "program Based; uses Forms, Parts in 'Parts.pas', Main in 'Main.pas' {Form1}; begin Application.CreateForm(TForm1, Form1); "
            "if Form1.Part1.Size = 3 then Halt(42); end."}), f'--out={WORK / "conditional-base-out"}')
    form = (WORK / 'conditional-base-out/Main.form').read_text('utf-8-sig')
    check('// Part1' not in form and 'Part1' in form, 'conditional base: the component stays on the form', form)


# an address in a message: whole
@side_by_side
def message_cast_checks():
    code, result = lumi('migrate', source('casts', {'Cast.dpr': "program Cast; uses Windows, Messages, SysUtils; var Text: array[0..31] of Char; W: HWND; begin W := CreateWindowEx(0, 'EDIT', 'before', 0, 0, 0, 9, 9, 0, 0, HInstance, nil);\n"
        "SendMessage(W, WM_SETTEXT, 0, Longint(PChar('forty two'))); SendMessage(W, WM_GETTEXT, Cardinal(Length(Text)), Integer(@Text)); SendMessage(W, WM_SETTEXT, 0, LPARAM(Integer(0)));\n"
        "DestroyWindow(W); if Text = 'forty two' then Halt(Integer(42)); end."}), f'--out={WORK / "casts-out"}')
    text = (WORK / 'casts-out/Cast.fpr').read_text('utf-8-sig')
    check("NativeInt(PChar('forty two'))" in text and 'NativeUInt(Length(Text)), NativeInt(@Text)' in text and 'LPARAM(Integer(0))' in text and 'Halt(Integer(42))' in text, 'a message: no address is cut', text)
    code, result = lumi('build', WORK / 'casts-out')
    check(code == 0, 'a message: the program builds', (result['diagnostics'], text))
    if code == 0:
        check(subprocess.run([next((WORK / 'casts-out').rglob('Cast.exe'))], timeout=30).returncode == 42, 'a message: the text arrives')


# a message a list box does not answer, and the names of a library that is not there
@side_by_side
def told_once_checks():
    names = ' '.join(f'VendorTrace{number}(1);' for number in range(12))
    code, result = lumi('migrate', source('told', {
        'Told.dpr': "program Told; uses Windows, Messages, Traces in 'Traces.pas', Few in 'Few.pas'; begin SendMessage(0, LB_SETTABSTOPS, 0, 0); SendMessage(0, LB_SETTABSTOPS, 1, 0); SendMessage(0, LB_ADDSTRING, 0, 0); end.",
        'Traces.pas': f'unit Traces; interface procedure Go; implementation procedure Go; begin {names} end; end.',
        'Few.pas': 'unit Few; interface procedure Go; implementation procedure Go; begin VendorOne(1); VendorTwo(2); end; end.'}), f'--out={WORK / "told-out"}')
    notes = [(note['subject'], note['text']) for note in result['migrate'].get('notes', []) if note['grade'] == 'todo']
    check([subject for subject, _ in notes].count('LB_SETTABSTOPS') == 1 and 'LB_ADDSTRING' not in str(notes), 'a message nobody answers: told once', notes)
    check([subject for subject, _ in notes if subject.startswith('Vendor')] == ['VendorOne', 'VendorTwo'] and
          [text for subject, text in notes if subject == 'Traces'][0].startswith('12 names') and 'VendorTrace11' in str(notes), 'many names of a library that is not there: one thing to do', notes)


# a grid of a library asks about itself at every message, before it is made and while it goes
@side_by_side
def asking_grid_checks():
    code, result = lumi('migrate', source('asking', {'Asking.dpr': "program Asking; uses Asker in 'Asker.pas'; begin Halt(Asked); end.",
        'Asker.pas': 'unit Asker; interface uses Windows, Messages, Classes, Controls, Grids;\ntype TAsker = class(TStringGrid) private FSum, FAsked: Integer; protected procedure WndProc(var Message: TMessage); override; end;\n'
                     'function Asked: Integer; implementation\nvar Early: Integer;\nprocedure TAsker.WndProc(var Message: TMessage); var Before: TGridRect; begin Before := Selection; Inc(FAsked); if ColCount = 0 then Inc(Early);\n'
                     'FSum := Before.Left + Col + Row + ColCount + RowCount + LeftCol + TopRow + DefaultColWidth + DefaultRowHeight + ColWidths[0] + RowHeights[0] + VisibleColCount + VisibleRowCount + CellRect(1, 1).Left + MouseCoord(1, 1).X + Ord(EditorMode);\n'
                     'inherited; end;\nfunction Asked: Integer; var Grid: TAsker; begin Grid := TAsker.Create(nil); Result := Grid.ColCount * 8; if Early > 0 then Inc(Result); Grid.Perform(WM_USER, 0, 0); if Grid.Selection.Left = 1 then Inc(Result); Grid.Free; end; end.\n'}),
        '--adapters', f'--out={WORK / "asking-out"}')
    code, result = lumi('build', WORK / 'asking-out')
    check(code == 0, 'a grid that asks about itself: the program builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'asking-out').rglob('Asking.exe'))], timeout=30).returncode == 42, 'a grid that asks about itself: zeros before it is made, answers after')




# a form docked into a control by code
@side_by_side
def manual_dock_checks():
    code, result = lumi('migrate', source('docked', {'Docked.dpr': "program Docked; uses Forms, Shown in 'Shown.pas'; begin Application.Initialize; Halt(Value); end.",
        'Shown.pas': 'unit Shown; interface uses Classes, Controls, Forms, ExtCtrls; function Value: Integer; implementation\n'
                     'function Value: Integer; var Main, One, Two: TForm; Panel: TPanel; Forms: TList; begin Main := TForm.CreateNew(nil); Panel := TPanel.Create(Main); Panel.Parent := Main;\n'
                     'One := TForm.CreateNew(Main); Two := TForm.CreateNew(Main); Forms := TList.Create; Forms.Add(Two); Result := 0;\n'
                     'if Panel.Parent = Main then One.ManualDock(Panel, nil, alClient) else One.ManualDock(nil);\nTForm(Forms[0]).ManualDock( Panel );\n'
                     'if (One.Parent = Panel) and (One.Align = alClient) then Inc(Result, 40); if (Two.Parent = Panel) and (Two.Align = alNone) then Inc(Result, 2); Forms.Free; Main.Free; end; end.\n'}), f'--out={WORK / "docked-out"}')
    unit = (WORK / 'docked-out/Shown.pas').read_text('utf-8-sig')
    check('begin One.Parent := Panel; One.Align := alClient; end else One.Parent := nil;' in unit, 'ManualDock: the parent and the side', unit)
    code, result = lumi('build', WORK / 'docked-out')
    check(code == 0, 'ManualDock: the program builds', (result['diagnostics'], unit))
    if code == 0:
        check(subprocess.run([next((WORK / 'docked-out').rglob('Docked.exe'))], timeout=30).returncode == 42, 'ManualDock: the form is in the control')


# the type information of a property
@side_by_side
def prop_type_checks():
    code, result = lumi('migrate', source('proptype', {'Told.dpr': "program Told; uses Classes, TypInfo; type TKind = (kOne, kTwo); {$M+} THolder = class private FKind: TKind; published property Kind: TKind read FKind write FKind; end;\n"
        "var Info: PPropInfo; Holder: THolder; begin Holder := THolder.Create; Holder.Kind := kTwo; Info := GetPropInfo(Holder.ClassInfo, 'Kind');\n"
        "if (Info^.PropType^.Kind = tkEnumeration) and (GetTypeData(Info.PropType^)^.MaxValue = 1) and (GetEnumName(Info.PropType^, GetOrdProp(Holder, Info)) = 'kTwo') then Halt(42); end."}), f'--out={WORK / "proptype-out"}')
    code, result = lumi('build', WORK / 'proptype-out')
    check(code == 0, "a property's type information: the program builds", (result['diagnostics'], (WORK / 'proptype-out/Told.fpr').read_text('utf-8-sig')))
    if code == 0:
        check(subprocess.run([next((WORK / 'proptype-out').rglob('Told.exe'))], timeout=30).returncode == 42, "a property's type information: the same answers")


# a control derived from TCustomTabControl, and what a page control draws its tabs with
@side_by_side
def tab_base_checks():
    code, result = lumi('migrate', source('tab-base', {'Tabs.dpr': "program Tabs; uses Forms, Main in 'Main.pas' {MainForm}, OwnTabs in 'OwnTabs.pas'; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'OwnTabs.pas': 'unit OwnTabs; interface uses Classes, ComCtrls; type TOwnTabs = class(TCustomTabControl) private FExtra: Integer; public function Kind: TCustomTabControl; published property Extra: Integer read FExtra write FExtra; end;\n'
                       'implementation function TOwnTabs.Kind: TCustomTabControl; begin Result := Self; end; end.',
        'Main.dfm': form('MainForm', '  object Own: TOwnTabs\n    Left = 1\n    Top = 1\n    Width = 90\n    Height = 60\n    Extra = 40\n  end\n  object Pages: TPageControl\n    Left = 1\n    Top = 80\n    Width = 90\n    Height = 60\n'
                                     '    OwnerDraw = True\n    TabHeight = 30\n    OnDrawTab = PagesDrawTab\n  end\n'),
        'Main.pas': 'unit Main; interface uses Windows, Classes, Controls, Forms, ComCtrls, OwnTabs; type TMainForm = class(TForm) Own: TOwnTabs; Pages: TPageControl; procedure PagesDrawTab(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean);\n'
                    'public function Value: Integer; end; var MainForm: TMainForm; implementation {$R *.dfm}\nprocedure TMainForm.PagesDrawTab(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean); begin Control.Tag := TabIndex; end;\n'
                    'function TMainForm.Value: Integer; begin Result := Own.Extra + Ord(Own.Kind = Own) + Ord(Assigned(Pages.OnDrawTab)); end; end.\n'}), '--adapters', f'--out={WORK / "tab-base-out"}')
    unit, shown = ((WORK / 'tab-base-out' / name).read_text('utf-8-sig') for name in ('Main.pas', 'Main.form'))
    check('Own: TOwnTabs {' in shown and 'OnDrawTab = PagesDrawTab' in shown and 'Control: TCustomTabControl;' in unit, 'TCustomTabControl: what comes from it is in the form, its name stays in code', (shown, unit))
    code, result = lumi('build', WORK / 'tab-base-out')
    check(code == 0, 'TCustomTabControl: the program builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'tab-base-out').rglob('Tabs.exe'))], timeout=30).returncode == 42, 'TCustomTabControl: it runs')


# what is asked of a control's PopupMenu
@side_by_side
def popup_menu_checks():
    code, result = lumi('migrate', source('popup-menu', {
        'Pop.dpr': "program Pop; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', "  object Name1: TEdit\n    Left = 1\n    Top = 1\n    Width = 90\n    Height = 21\n    PopupMenu = Things\n  end\n  object Things: TPopupMenu\n    object One: TMenuItem\n      Caption = 'One'\n    end\n  end\n"),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, StdCtrls, Menus; type TMainForm = class(TForm) Name1: TEdit; Things: TPopupMenu; One: TMenuItem; public function Value: Integer; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'function TMainForm.Value: Integer; var Item: TMenuItem; begin PopupMenu := TPopupMenu.Create(Self); PopupMenu.AutoHotkeys := maManual; Item := TMenuItem.Create(Self); PopupMenu.Items.Add(Item);\n'
                    'Name1.PopupMenu.Items[0].Enabled := False; Self.Name1.PopupMenu.Items[0].Tag := 40; Result := PopupMenu.Items.Count + Things.Items[0].Tag + Ord(not Things.Items[0].Enabled); end; end.\n'}), '--adapters', f'--out={WORK / "popup-menu-out"}')
    unit = (WORK / 'popup-menu-out/Main.pas').read_text('utf-8-sig')
    check('TPopupMenu(Self.Name1.PopupMenu).Items[0].Tag' in unit, "a control's PopupMenu: as what it is", unit)
    code, result = lumi('build', WORK / 'popup-menu-out')
    check(code == 0, "a control's PopupMenu: the project builds", (result['diagnostics'], unit))
    if code == 0:
        check(subprocess.run([next((WORK / 'popup-menu-out').rglob('Pop.exe'))], timeout=30).returncode == 42, "a control's PopupMenu: its items are reached")


# a menu's items are no components: looked for there they are not found, and the project still builds
@side_by_side
def menu_component_checks():
    code, result = lumi('migrate', source('menu-parts', {
        'Parts.dpr': "program Parts; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', "  object Bar: TMainMenu\n    object One: TMenuItem\n      Caption = 'One'\n    end\n  end\n"),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, Menus; type TMainForm = class(TForm) Bar: TMainMenu; One: TMenuItem; public function Value: Integer; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'function TMainForm.Value: Integer; var I: Integer; Item: TMenuItem; begin Result := 42; for I := 0 to ComponentCount - 1 do begin\n'
                    'if Components[I] is TMenuItem then Result := 1; if Self.Components[I] is TMenuItem then Result := 2; if ((Self as TForm).Components[I]) is TMenuItem then Result := 3;\n'
                    "if Components[I].Name = 'One' then begin Item := ((Self as TForm).Components[I]) as TMenuItem; Item.Caption := (Components[I] as TMenuItem).Caption; end; end;\n"
                    "if TMenuItem(Self.FindComponent('One')) <> nil then Result := 4; if (FindComponent('One') as TMenuItem) <> nil then Result := 5; end; end.\n"}), f'--out={WORK / "menu-parts-out"}')
    unit = (WORK / 'menu-parts-out/Main.pas').read_text('utf-8-sig')
    check([note['subject'] for note in result['migrate']['notes'] if note['grade'] == 'todo'] == ['Components'], 'menu items as components: told once', (result['migrate'], unit))
    code, result = lumi('build', WORK / 'menu-parts-out')
    check(code == 0, 'menu items as components: the project builds', (result['diagnostics'], unit))
    if code == 0:
        check(subprocess.run([next((WORK / 'menu-parts-out').rglob('Parts.exe'))], timeout=30).returncode == 42, 'menu items as components: none is found there')


# a client data set, its provider and the query on one form: the data set in memory reads from the query and saves with it
@side_by_side
def client_data_checks():
    code, result = lumi('migrate', source('client-data', {
        'Goods.dpr': "program Goods; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', "  object Base: TFDConnection\n  end\n  object Rows: TFDQuery\n    Connection = Base\n    SQL.Strings = (\n      'select id, name from goods where id > :low')\n  end\n"
                                     "  object Prov: TDataSetProvider\n    DataSet = Rows\n    Left = 8\n  end\n  object Table: TClientDataSet\n    Aggregates = <>\n    Params = <>\n    ProviderName = 'Prov'\n  end\n"),
        'Main.pas': 'unit Main;\ninterface\nuses Classes, Controls, Forms, DB, DBClient, Provider, FireDAC.Comp.Client;\ntype\n  TMainForm = class(TForm)\n    Base: TFDConnection;\n    Rows: TFDQuery;\n    Prov: TDataSetProvider;\n    Table: TClientDataSet;\n'
                    '  public\n    procedure Prepare;\n    function Value: Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\nprocedure TMainForm.Prepare;\nbegin\n  Tag := 1;\nend;\n'
                    "function TMainForm.Value: Integer;\nbegin\n  Prepare;\n  Table.Params.ParamByName('low').AsInteger := 1;\n  Table.Open;\n  if Table.RecordCount <> 1 then Exit(1);\n  Table.Edit;\n  Table.FieldByName('name').AsString := 'new';\n  Table.Post;\n"
                    "  if Table.ApplyUpdates(0) <> 0 then Exit(2);\n  MainForm.Table.Close;\n  if Tag = 1 then MainForm.Table.Active := True else Exit(3);\n  if Table.FieldByName('name').AsString = 'new' then Result := 42 else Result := 4;\nend;\nend.\n"}),
        f'--out={WORK / "client-data-out"}')
    written = (WORK / 'client-data-out/Main.form').read_text('utf-8-sig')
    unit = (WORK / 'client-data-out/Main.pas').read_text('utf-8-sig')
    check('UpdateDataSet = Rows' in written and 'Prov' not in written, 'client data set: the query behind the provider is its own', written)
    told = {(note['component'], note['subject']) for note in result['migrate']['notes'] if note['grade'] == 'todo'}
    check(told == {('Rows', 'TFDQuery')}, 'client data set: the table to save to is left to do', (told, unit))
    # a data base in memory stands for the server
    (WORK / 'client-data-out/Main.pas').write_text(unit.replace('Tag := 1;', "Tag := 1; Base.Driver := dbSQLite; Base.DatabaseName := ':memory:'; Base.Pooling.Enabled := False;\n"
        "  for var Text in ['create table goods (id integer primary key, name varchar(20))', 'insert into goods values (1, ''one'')', 'insert into goods values (2, ''two'')'] do\n"
        "  begin\n    var Command := autofree TQuery.Create(nil);\n    Command.Database := Base;\n    Command.SQL.Text := Text;\n    Command.ExecSQL;\n  end;\n  Rows.TableName := 'goods';\n  Rows.KeyFields := 'id';", 1), 'utf-8')
    code, result = lumi('build', WORK / 'client-data-out')
    check(code == 0, 'client data set: the project builds', (result['diagnostics'], unit))
    if code == 0:
        check(subprocess.run([next((WORK / 'client-data-out').rglob('Goods.exe'))], timeout=30, env={**os.environ, 'PATH': str(ROOT / 'bin') + os.pathsep + os.environ['PATH']}).returncode == 42, 'client data set: a change is saved and read again')


# what a connection was told, in the form and in code: each value is a property here, the password stays out of the form
@side_by_side
def connection_checks():
    parts = lambda *lines: ''.join(f"\n      '{line}'" for line in lines) + ')'
    code, result = lumi('migrate', source('connection', {
        'Conn.dpr': "program Conn; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', '  object Base: TFDConnection\n    Params.Strings = (' + parts('Database=shop', 'User_Name=sales', 'Password=s3cret', 'Server=db1', 'Port=5433', 'DriverID=PG', 'MetaDefSchema=x') + '\n    LoginPrompt = False\n  end\n'
                         "  object Ado: TADOConnection\n    ConnectionString = 'Provider=SQLOLEDB.1;Integrated Security=SSPI;Persist Security Info=False;Initial Catalog=\"a;b\";Data Source=pc\\\\one'\n    Provider = 'SQLOLEDB.1'\n  end\n".replace('\\\\', '\\')
                         + '  object Other: TFDConnection\n    Params.Strings = (' + parts('DriverID=IB', 'Database=a.gdb') + '\n  end\n  object Named: TFDConnection\n    Params.Strings = (' + parts('ConnectionDef=Shop') + '\n  end\n  object Mem: TFDConnection\n  end\n'
                         "  object Rows: TFDQuery\n    Connection = Mem\n    MasterFields = 'ID'\n    SQL.Strings = (\n      'select id, name from goods where id = :id and name = :name')\n    ParamData = <\n      item\n        Name = 'ID'\n        DataType = ftInteger\n        ParamType = ptInput\n        Value = 2\n      end\n      item\n        Position = 2\n        Name = 'NAME'\n        DataType = ftString\n        ParamType = ptInput\n        Size = 20\n      end>\n  end\n"
                         "  object Detail: TFDQuery\n    Connection = Mem\n    MasterFields = 'id'\n    SQL.Strings = (\n      'select id from goods where idx = :idx')\n  end\n"),
        'Main.pas': 'unit Main;\ninterface\nuses Classes, SysUtils, Variants, Controls, Forms, DB, ADODB, FireDAC.Comp.Client;\ntype\n  TMainForm = class(TForm)\n    Base: TFDConnection;\n    Ado: TADOConnection;\n    Other: TFDConnection;\n    Named: TFDConnection;\n    Mem: TFDConnection;\n    Rows: TFDQuery;\n    Detail: TFDQuery;\n  public\n    function Value: Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    "function TMainForm.Value: Integer;\nvar Place: string;\nbegin\n  Place := 'memory:';\n  Mem.Params.Clear;\n  Mem.Params.Add('DriverID=SQLite');\n  Mem.Params.Add('Database=:' + Place);\n  Mem.Params.Values['User_Name'] := 'nobody';\n  Mem.Params.UserName := '';\n  Mem.DriverName := 'SQLite';\n  Mem.Open;\n"
                    "  Mem.ExecSQL('drop table goods', True);\n  Mem.ExecSQL('create table goods (id integer primary key, name varchar(20))');\n  Mem.ExecSQL('insert into goods values (:id, :name)', [2, 'two']);\n  Rows.ParamByName('id').AsInteger := 2;\n  Rows.ParamByName('name').AsString := 'two';\n  Rows.Open;\n"
                    "  if (Rows.RecordCount = 1) and (Mem.ExecSQLScalar('select count(*) from goods') = 1) then Result := 42 else Result := Rows.RecordCount;\nend;\nend.\n"}),
        f'--out={WORK / "connection-out"}')
    written = (WORK / 'connection-out/Main.form').read_text('utf-8-sig')
    unit = (WORK / 'connection-out/Main.pas').read_text('utf-8-sig')
    base, _, rest = written[written.index('Base: TDatabase'):].partition('Ado: TDatabase')
    ado, _, rest = rest.partition('Other: TDatabase')
    other = rest.partition('Mem: TDatabase')[0]
    check(all(line in base for line in ("Driver = dbPostgreSQL", 'Server = "db1"', 'DatabaseName = "shop"', 'UserName = "sales"', 'Port = 5433')), 'a connection: its values are properties', written)
    check('s3cret' not in written and 's3cret' not in json.dumps(result), 'a connection: the password is in no file and not told', written)
    check(all(line in ado for line in ('Driver = dbSQLServer', '"a;b"', '"pc\\\\one"', 'trusted_connection=yes')), 'an ADO text: its values are properties', ado)
    check('Driver' not in other and 'a.gdb' not in other, 'a driver there is none of: nothing is written', other)
    told = {(note['component'], note['subject']) for note in result['migrate']['notes'] if note['grade'] == 'todo'}
    check(told == {('Base', 'TFDConnection.Password'), ('Other', 'TFDConnection.Params'), ('Named', 'TFDConnection.Params'), ('Detail', 'TFDQuery.MasterFields'), ('Rows', 'TFDQuery.ParamData[].Value')}, 'a connection: what is left to do', (told, unit))
    code, result = lumi('build', WORK / 'connection-out')
    check(code == 0, 'a connection: the project builds', (result['diagnostics'], unit))
    if code == 0:
        check(subprocess.run([next((WORK / 'connection-out').rglob('Conn.exe'))], timeout=30, env={**os.environ, 'PATH': str(ROOT / 'bin') + os.pathsep + os.environ['PATH']}).returncode == 42, 'a connection: the statements run', unit)


# a form whose connection and query are open in the form file: looking at it opens nothing, and nothing to open is no error
@side_by_side
def open_connection_checks():
    code, result = lumi('migrate', source('open-connection', {
        'Open.dpr': "program Open; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Application.Run; end.",
        'Main.dfm': form('MainForm', "  object Base: TFDConnection\n    Params.Strings = (\n      'DriverID=SQLite'\n      'Database=MadeByACheck')\n    Connected = True\n  end\n  object Nothing: TFDConnection\n    Connected = True\n  end\n"
                         "  object Rows: TFDQuery\n    Active = True\n    Connection = Base\n    SQL.Strings = (\n      'select 1')\n  end\n"),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, DB, FireDAC.Comp.Client; type TMainForm = class(TForm) Base: TFDConnection; Nothing: TFDConnection; Rows: TFDQuery; end; var MainForm: TMainForm; implementation {$R *.dfm} end.'}),
        f'--out={WORK / "open-connection-out"}')
    check(code == 0 and result['migrate']['loadable'] == 1, 'an open connection: the form is looked at', result)
    made = [path for folder in (Path.cwd(), ROOT, WORK / 'open-connection', WORK / 'open-connection-out') for path in folder.glob('MadeByACheck*')]
    check(not made, 'an open connection: looking at the form opens no data base', made)


# small members of Delphi's that a form and its code have
@side_by_side
def small_member_checks():
    code, result = lumi('migrate', source('members', {
        'Small.dpr': "program Small; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', "  object Notes: TMemo\n    Left = 1\n    Top = 1\n    Width = 90\n    Height = 30\n    Align = alCustom\n  end\n  object Cards: TCardPanel\n    Left = 1\n    Top = 40\n    Width = 90\n    Height = 30\n    ActiveCard = One\n"
                         "    object One: TCard\n      Caption = 'One'\n    end\n    object Two: TCard\n      Caption = 'Two'\n    end\n  end\n  object Bar: TToolBar\n    Left = 0\n    Top = 0\n    Width = 90\n    Height = 20\n    Caption = 'Bar'\n  end\n"
                         "  object Grid: TDBGrid\n    Left = 1\n    Top = 80\n    Width = 90\n    Height = 40\n    DataSource = Source\n    ReadOnly = True\n    Columns = <\n      item\n        FieldName = 'name'\n        ImeMode = imSAlpha\n      end>\n  end\n  object Source: TDataSource\n    DataSet = Table\n  end\n"
                         "  object Table: TFDMemTable\n    CachedUpdates = True\n    FieldDefs = <\n      item\n        Name = 'name'\n        DataType = ftString\n        Size = 20\n      end>\n  end\n  object Pop: TPopupMenu\n    object Lines: TMenuItem\n      AutoCheck = True\n      Caption = 'Lines'\n    end\n  end\n"),
        'Main.pas': 'unit Main;\ninterface\nuses Classes, Controls, Forms, StdCtrls, ComCtrls, WinXPanels, Menus, DB, DBGrids, FireDAC.Comp.Client;\ntype\n  TMainForm = class(TForm)\n    Notes: TMemo;\n    Cards: TCardPanel;\n    One: TCard;\n    Two: TCard;\n    Bar: TToolBar;\n    Grid: TDBGrid;\n    Source: TDataSource;\n    Table: TFDMemTable;\n    Pop: TPopupMenu;\n    Lines: TMenuItem;\n  public\n    function Value: Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    "function TMainForm.Value: Integer;\nbegin\n  Result := 1;\n  Table.CachedUpdates := True;\n  Table.CreateDataSet;\n  Table.AppendRecord(['a']);\n  if Table.ChangeCount <> 1 then Exit;\n  Table.CommitUpdates;\n  if Table.ChangeCount <> 0 then Exit(2);\n  Grid.SelectedField := Table.FieldByName('name');\n  if Grid.SelectedField <> Table.Fields[0] then Exit(3);\n  if not Grid.ReadOnly then Exit(4);\n"
                    "  Cards.NextCard;\n  if Cards.ActiveCard <> Two then Exit(5);\n  Cards.PreviousCard;\n  if Cards.ActiveCard <> One then Exit(6);\n  Lines.Click;\n  if not Lines.Checked then Exit(7);\n  Result := 42;\nend;\nend.\n"}),
        f'--out={WORK / "members-out"}')
    written = (WORK / 'members-out/Main.form').read_text('utf-8-sig')
    unit = (WORK / 'members-out/Main.pas').read_text('utf-8-sig')
    check(result['migrate']['todo'] == 0, 'small members: nothing is left to do', result['migrate'])
    check('ImeMode = imSAlpha' in written and 'AutoCheck = true' in written, 'small members: the form has them', written)
    code, result = lumi('build', WORK / 'members-out')
    check(code == 0, 'small members: the project builds', (result['diagnostics'], unit))
    if code == 0:
        got = subprocess.run([next((WORK / 'members-out').rglob('Small.exe'))], timeout=30).returncode
        check(got == 42, 'small members: they do what they did', (got, unit))


# DataSnap is told, not converted; a client data set of the same program is
@side_by_side
def datasnap_checks():
    code, result = lumi('migrate', source('datasnap', {
        'Client.dpr': "program Client; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Application.Run; end.",
        'Main.dfm': form('MainForm', "  object Link: TSocketConnection\n    ServerName = 'Shop.Rows'\n    Address = '127.0.0.1'\n  end\n  object Far: TClientDataSet\n    Aggregates = <>\n    Params = <>\n    ProviderName = 'Rows'\n    RemoteServer = Link\n  end\n"
                                     "  object Near: TClientDataSet\n    Aggregates = <>\n    Params = <>\n  end\n  object Server: TDSServer\n  end\n"),
        'Main.pas': 'unit Main;\ninterface\nuses Classes, Controls, Forms, DB, DBClient, MConnect, SConnect, Datasnap.DSServer;\ntype\n  TMainForm = class(TForm)\n    Link: TSocketConnection;\n    Far: TClientDataSet;\n    Near: TClientDataSet;\n    Server: TDSServer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\nend.\n'}),
        f'--out={WORK / "datasnap-out"}')
    told = [note for note in result['migrate']['notes'] if note['grade'] == 'todo' and note['text'].startswith('DataSnap: moved as a whole')]
    where = ' '.join(f"{note['component']}.{note['subject']}" for note in told)
    check('TSocketConnection' in where and 'TDSServer' in where and 'RemoteServer' in where and 'Near' not in where, 'DataSnap: told where it is, and only there', result)


# an MDI main form: what the code asked Windows about the window of the children, the children, a combo box drawn by hand
@side_by_side
def mdi_checks():
    code, result = lumi('migrate', source('mdi', {
        'Desk.dpr': "program Desk; uses Forms, Main in 'Main.pas' {MainForm}, Sheet in 'Sheet.pas' {SheetForm}, List in 'List.pas' {ListForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Value); end.",
        'Sheet.dfm': form('SheetForm', "  object Kind: TComboBox\n    Style = csOwnerDrawFixed\n    Left = 1\n    Top = 5\n    Width = 90\n    Height = 21\n    OnDrawItem = KindDrawItem\n  end\n").replace('  ClientHeight', '  FormStyle = fsMDIChild\n  ClientHeight', 1),
        'List.dfm': form('ListForm').replace('  ClientHeight', '  FormStyle = fsMDIChild\n  ClientHeight', 1),
        'List.pas': 'unit List; interface uses Forms; type TListForm = class(TForm) end; implementation {$R *.dfm} end.',
        'Sheet.pas': 'unit Sheet; interface uses Windows, Classes, Controls, Forms, StdCtrls; type TSheetForm = class(TForm) Kind: TComboBox; procedure KindDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState); end; '
                     'implementation {$R *.dfm}\nprocedure TSheetForm.KindDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState); begin Kind.Canvas.TextOut(Rect.Left, Rect.Top, Kind.Items[Index]); end; end.',
        'Main.dfm': form('MainForm').replace('  ClientHeight', '  FormStyle = fsMDIForm\n  ClientHeight', 1),
        'Main.pas': 'unit Main;\ninterface\nuses Windows, Messages, Classes, Controls, Forms, Sheet, List;\ntype\n  TMainForm = class(TForm)\n  public\n    function Value: Integer;\n  end;\nvar MainForm: TMainForm;\nimplementation\n{$R *.dfm}\n'
                    'function TMainForm.Value: Integer;\nvar\n  R, Inside: TRect;\n  Child: TForm;\nbegin\n  Result := 1;\n  LockWindowUpdate(ClientHandle);\n  try\n    TSheetForm.Create(Self);\n    TSheetForm.Create(Self);\n    TListForm.Create(Self);\n  finally\n    LockWindowUpdate(0);\n  end;\n'
                    '  GetWindowRect(ClientHandle, R);\n  Windows.GetClientRect(Handle, Inside);\n  GetClientRect(MainForm.ClientHandle, Inside);\n  InvalidateRect(ClientHandle, @R, True);\n'
                    '  SendMessage(ClientHandle, WM_MDICASCADE, 0, 0);\n  if MDIChildCount = 3 then\n    SendMessage(Self.ClientHandle, WM_MDITILE, MDITILE_VERTICAL, 0)\n  else\n    Exit;\n  SendMessage(ClientHandle, WM_MDINEXT, 0, 0);\n'
                    '  Child := MDIChildren[1];\n  if Child = ActiveMDIChild then\n    Exit;\n  Child := MainForm.ActiveMDIChild;\n  if (Child <> nil) and (R.Right - R.Left > 0) and (Inside.Right > 0) and (TileMode = tbVertical) then\n    Result := 42;\nend;\nend.\n'}),
        '--adapters', f'--out={WORK / "mdi-out"}')
    text = (WORK / 'mdi-out/Main.pas').read_text('utf-8-sig')
    written = (WORK / 'mdi-out/Sheet.form').read_text('utf-8-sig')
    check(result['migrate']['todo'] == 0 and 'ClientHandle' not in text.replace('{ migrate: LockWindowUpdate(ClientHandle) }', '') and '{ migrate: LockWindowUpdate(0) }' in text, 'MDI: nothing asks for the window of the children', (result, text))
    check('Style = cbsOwnerDrawFixed' in written and '  OnDrawItem = KindDrawItem' in written, 'a combo box drawn by hand: its handler', written)
    code, result = lumi('build', WORK / 'mdi-out')
    check(code == 0, 'MDI: the project builds', (result['diagnostics'], text))
    if code == 0:
        check(subprocess.run([next((WORK / 'mdi-out').rglob('Desk.exe'))], timeout=30).returncode == 42, 'MDI: the area and the children are there')


# Delphi's tool bar, while a unit that the form does not use has a class of the button's name
@side_by_side
def tool_bar_checks():
    source('bar', {'VendorBar.pas': 'unit VendorBar; interface uses Classes, Controls; type TToolButton = class(TCustomControl) end; implementation end.'})
    code, result = lumi('migrate', source('bar', {
        'Bar.dpr': "program Bar; uses Forms, VendorBar, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Mode.Width); end.",
        'Main.dfm': form('MainForm', '  object Bar: TToolBar\n    Left = 0\n    Top = 0\n    Width = 250\n    Height = 30\n    ButtonHeight = 24\n    ButtonWidth = 31\n    EdgeBorders = [ebBottom]\n    Images = Pictures\n    TabOrder = 0\n'
                         "    object Mode: TToolButton\n      Left = 0\n      Top = 0\n      Caption = 'Mode'\n      ImageIndex = 1\n      Style = tbsCheck\n    end\n"
                         "    object Gap: TToolButton\n      Left = 31\n      Top = 0\n      Width = 8\n      Caption = 'Gap'\n      ImageIndex = 2\n      Style = tbsSeparator\n    end\n  end\n"
                         '  object Pictures: TImageList\n    Left = 8\n    Top = 40\n  end\n'),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, ComCtrls, ToolWin, ImgList; type TMainForm = class(TForm) Bar: TToolBar; Mode: TToolButton; Gap: TToolButton; Pictures: TImageList; end; var MainForm: TMainForm; implementation {$R *.dfm} end.'}),
        '--adapters', f'--out={WORK / "bar-out"}')
    written = (WORK / 'bar-out/Main.form').read_text('utf-8-sig')
    mode, _, gap = written[written.index('Mode: TToolButton'):].partition('Gap: TToolButton')
    check(not [note for note in result['migrate'].get('notes', []) if note['grade'] == 'todo'] and 'Images = Pictures' in mode and 'ImageIndex = 1' in mode and 'Kind = tbkCheck' in mode and 'Caption' not in written.split('Bar: TToolBar')[1] and
          'Kind = tbkSeparator' in gap and 'ImageIndex' not in gap, 'a tool bar: its buttons have what it said for them', (result, written))
    code, result = lumi('build', WORK / 'bar-out')
    check(code == 0, 'a tool bar: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'bar-out').rglob('Bar.exe'))], timeout=30).returncode == 31, 'a tool bar: a button has its width')


# Delphi's dialogs stand on a form, with their values and events; Picture.Metafile
@side_by_side
def dialog_checks():
    # a unit nobody uses has a class with the name of one of the dialogs: the others are there all the same
    source('dialogs', {'VendorPick.pas': 'unit VendorPick;\ninterface\nuses ExtDlgs;\ntype\n  TSavePictureDialog = class(TOpenPictureDialog)\n  end;\nimplementation\nend.\n'})
    code, result = lumi('migrate', source('dialogs', {
        'Dlg.dpr': "program Dlg;\nuses Forms, Main in 'Main.pas' {MainForm};\nbegin\n  Application.Initialize;\n  Application.CreateForm(TMainForm, MainForm);\n  MainForm.Check;\nend.\n",
        'Main.dfm': '''object MainForm: TMainForm
  Left = 0
  Top = 0
  Caption = 'M'
  ClientHeight = 200
  ClientWidth = 300
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Tahoma'
  Font.Style = []
  PixelsPerInch = 96
  object Pic: TImage
    Left = 1
    Top = 1
    Width = 10
    Height = 10
  end
  object OpenDialog1: TOpenDialog
    DefaultExt = 'txt'
    Filter = 'Text|*.txt|All|*.*'
    Options = [ofHideReadOnly, ofAllowMultiSelect, ofEnableSizing]
    Title = 'Pick'
    OnCanClose = OpenDialog1CanClose
    Left = 40
    Top = 8
  end
  object SaveDialog1: TSaveDialog
    FileName = 'a.txt'
    Options = [ofOverwritePrompt, ofHideReadOnly, ofPathMustExist, ofEnableSizing]
    Left = 40
    Top = 8
  end
  object OpenPictureDialog1: TOpenPictureDialog
    Left = 40
    Top = 8
  end
  object ColorDialog1: TColorDialog
    Ctl3D = True
    Color = 12345
    CustomColors.Strings = (
      'ColorA=00FF00')
    Options = [cdFullOpen]
    Left = 40
    Top = 8
  end
  object FontDialog1: TFontDialog
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clRed
    Font.Height = -16
    Font.Name = 'Tahoma'
    Font.Style = [fsBold]
    MinFontSize = 6
    MaxFontSize = 40
    Left = 40
    Top = 8
  end
  object PrintDialog1: TPrintDialog
    Copies = 3
    Options = [poPageNums]
    Left = 40
    Top = 8
  end
  object PrinterSetupDialog1: TPrinterSetupDialog
    Left = 40
    Top = 8
  end
end
''',
        'Main.pas': '''unit Main;

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Dialogs, ExtCtrls, ExtDlgs, Printers;

type
  TMainForm = class(TForm)
    Pic: TImage;
    OpenDialog1: TOpenDialog;
    SaveDialog1: TSaveDialog;
    OpenPictureDialog1: TOpenPictureDialog;
    ColorDialog1: TColorDialog;
    FontDialog1: TFontDialog;
    PrintDialog1: TPrintDialog;
    PrinterSetupDialog1: TPrinterSetupDialog;
    procedure OpenDialog1CanClose(Sender: TObject; var CanClose: Boolean);
  public
    procedure Check;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.dfm}

procedure TMainForm.OpenDialog1CanClose(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := OpenDialog1.FileName <> '';
end;

procedure TMainForm.Check;
var
  Printing: TPrintDialog;
begin
  if (OpenDialog1.DefaultExt <> 'txt') or not (ofAllowMultiSelect in OpenDialog1.Options) or not Assigned(OpenDialog1.OnCanClose) then Halt(1);
  if (SaveDialog1.FileName <> 'a.txt') or not (SaveDialog1 is TOpenDialog) or (Pos('*.bmp', OpenPictureDialog1.Filter) = 0) then Halt(2);
  if (ColorDialog1.Color <> 12345) or (FontDialog1.Font.Size <> 12) or (FontDialog1.Font.Name <> 'Tahoma') then Halt(3);
  Pic.Picture.Metafile.Clear;
  if not Pic.Picture.Metafile.Empty then Halt(4);
  if (ColorDialog1.CustomColors.Count <> 1) or (FontDialog1.Font.Style <> [fsBold]) or (FontDialog1.Font.Color <> clRed) then Halt(5);
  if (PrintDialog1.Copies <> 3) or (PrintDialog1.PrintRange <> prAllPages) then Halt(10);
  Printing := TPrintDialog.Create(Self);
  Printing.Options := [poPageNums, poWarning];
  Halt(42);
end;

end.
'''}), '--adapters', f'--out={WORK / "dialogs-out"}')
    written = (WORK / 'dialogs-out/Main.form').read_text('utf-8-sig')
    check(code == 0 and not result['migrate'].get('notes') and 'PrintDialog1: TDelphiPrintDialog' in written, 'dialogs: components of the form', (result, written))
    code, result = lumi('build', WORK / 'dialogs-out')
    check(code == 0, 'dialogs: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'dialogs-out').rglob('Dlg.exe'))], timeout=30).returncode == 42, 'dialogs: what the form says of them is there')


# boxes for numbers: the kind, the decimals and the value come along
@side_by_side
def number_checks():
    code, result = lumi('migrate', source('number', {
        'Number.dpr': "program Number; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Tell); end.",
        'Main.dfm': form('MainForm', '  object Amount: TNumberBox\n    Left = 8\n    Top = 8\n    Width = 121\n    Height = 23\n    Decimal = 3\n    Mode = nbmFloat\n'
                                     '    MaxValue = 1000.500000000000000000\n    TabOrder = 0\n    Value = 12.250000000000000000\n  end\n'
                                     ''),
        'Main.pas': 'unit Main; interface uses Forms, Classes, Controls, StdCtrls, NumberBox; type TMainForm = class(TForm) Amount: TNumberBox; public function Tell: Integer; end; '
                    'var MainForm: TMainForm; implementation {$R *.dfm}\nfunction TMainForm.Tell: Integer; var Was: Double; begin Was := Amount.Value; Amount.ValueInt := 7; '
                    'Result := Round(Was * 4) + Amount.ValueInt; Amount.Value := Was + 1.5; if Amount.ValueFloat <> 13.75 then Result := 1; end; end.'}),
        '--adapters', f'--out={WORK / "number-out"}')
    made = (WORK / 'number-out' / 'Main.form').read_text('utf-8-sig')
    check('Amount: TNumberEdit {' in made and 'NumberKind = nkFloat' in made and 'MaxValue = "1000.5"' in made and 'MinValue = "0"' in made and 'ValueText = "12.25"' in made, 'a number box: its kind and its values', made)
    check(result['migrate']['todo'] == 0, 'a number box: nothing left to do', result)
    code, result = lumi('build', WORK / 'number-out')
    check(code == 0, 'a number box: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'number-out').rglob('Number.exe'))], timeout=30).returncode == 56, 'a number box: the code reads and writes its value')


# a text box with its label, and the dialog of the page: components with Delphi's names, in the project's own units
@side_by_side
def labeled_checks():
    code, result = lumi('migrate', source('labeled', {
        'Labeled.dpr': "program Labeled; uses Forms, Main in 'Main.pas' {Main}; begin Application.CreateForm(TMain, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', '  object Who: TLabeledEdit\n    Left = 80\n    Top = 30\n    Width = 120\n    Height = 21\n    EditLabel.Width = 40\n    EditLabel.Height = 13\n    EditLabel.Caption = \'Name\'\n    LabelPosition = lpLeft\n    LabelSpacing = 5\n    Text = \'abc\'\n  end\n'
                                     '  object Page: TPageSetupDialog\n    MarginLeft = 11\n    Options = [psoDisableMargins]\n    Units = pmMillimeters\n    Left = 10\n    Top = 90\n  end\n').replace(': TMainForm', ': TMain'),
        'Main.pas': 'unit Main; interface uses Windows, Classes, Controls, Forms, StdCtrls, ExtCtrls, Dialogs; type TMain = class(TForm) Who: TLabeledEdit; Page: TPageSetupDialog; public function Value: Integer; end;\n'
                    "var MainForm: TMain; implementation {$R *.dfm}\nfunction TMain.Value: Integer; begin Result := Page.MarginLeft;\n  if (Who.EditLabel.Caption = 'Name') and (Who.LabelPosition = lpLeft) and (Who.Text = 'abc') then Result := Result + Who.LabelSpacing; end; end."}), '--adapters', f'--out={WORK / "labeled-out"}')
    check(result['migrate']['todo'] == 0, 'a text box with its label, the dialog of the page: nothing left to do', result)
    code, result = lumi('build', WORK / 'labeled-out')
    check(code == 0, 'a text box with its label, the dialog of the page: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'labeled-out').rglob('Labeled.exe'))], timeout=30).returncode == 16, 'a text box with its label, the dialog of the page: what the form says is there')


# what Delphi reads: a $ without digits, an OLE argument named end; a clause of uses that is off
@side_by_side
def spelling_checks():
    code, result = lumi('migrate', source('spelling', {
        'Spelling.dpr': "program Spelling; uses Forms, Work in 'Work.pas'; begin Halt(Value); end.",
        'Work.pas': 'unit Work;\ninterface\nfunction Value: Integer;\nimplementation\n{$IFDEF NOBODYSAYSSO}\nuses\n  Nowhere;\n{$ENDIF}\nfunction Value: Integer;\nvar\n  V, R: Variant;\n  Box: TComboBoxStyle;\nbegin\n'
                    '  Box := csDropDownList;\n  Result := 132;\n  if Result and $*8000 = $7000 then\n    Result := 1;\n  if Box = csDropDown then\n    R := V.Range(start := 0, end := 0);\nend;\nend.\n'.replace('interface\nfunction', 'interface\nuses StdCtrls;\nfunction')}),
        '--adapters', f'--out={WORK / "spelling-out"}')
    check(result['migrate']['todo'] == 0 and result['migrate']['standIns'] == 0, "Delphi's spelling: nothing left to do", result)
    check('$' in subjects(result, 'check'), "Delphi's spelling: a $ without digits is told", result)
    code, result = lumi('build', WORK / 'spelling-out')
    check(code == 0, "Delphi's spelling: the project builds", result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'spelling-out').rglob('Spelling.exe'))], timeout=30).returncode == 132, "Delphi's spelling: it runs")


# a case of its own (tools/common/migrate) that Migrate.Cases does not name is never asked, and nothing tells so; two with
# one order stop lumi as it starts
@side_by_side
def case_checks():
    folder = ROOT / 'tools' / 'common' / 'migrate'
    listed = (folder / 'Migrate.Cases.pas').read_text(encoding='utf-8')
    texts = {path.stem: path.read_text(encoding='utf-8') for path in folder.glob('Migrate.*.pas')}
    cases = {name for name, text in texts.items() if re.search(r'^initialization\s+Register', text, re.M)}
    check(len(cases) >= 9, 'the cases: found', sorted(cases))
    check(not [name for name in cases if not re.search(re.escape(name) + r'[,;]', listed)], 'the cases: each is named in Migrate.Cases', sorted(cases))
    orders = [found for text in texts.values() for found in re.findall(r'^  (Register\w+\((?:\w+, )?\d+), \w+\.Create\)', text, re.M)]
    check(len(orders) >= len(cases) and len(set(orders)) == len(orders), 'the cases: an order of its own for each', sorted(orders))


# a program's icon: the file its settings name, the one in its .res, the one a new project gets; a console program has none
@side_by_side
def icon_checks():
    picture = (ROOT / 'source/ide/res/default-app-gat.ico').read_bytes()
    count = int.from_bytes(picture[4:6], 'little')

    def entry(kind, name, data):
        named = b'\xff\xff' + name.to_bytes(2, 'little') if isinstance(name, int) else (name + '\0').encode('utf-16-le')
        named += bytes(-len(named) % 4)
        head = len(data).to_bytes(4, 'little') + (28 + len(named)).to_bytes(4, 'little') + b'\xff\xff' + kind.to_bytes(2, 'little') + named + bytes(16)
        return head + data + bytes(-len(data) % 4)
    resource, group = entry(0, 0, b''), picture[:6]
    for index in range(count):
        place = picture[6 + index * 16:22 + index * 16]
        size, start = int.from_bytes(place[8:12], 'little'), int.from_bytes(place[12:16], 'little')
        resource += entry(3, index + 1, picture[start:start + size])
        group += place[:12] + (index + 1).to_bytes(2, 'little')
    resource += entry(14, 'MAINICON', group)
    program = "program Icon;\n{$R *.res}\nuses Forms;\nbegin\n  Application.Initialize;\nend.\n"
    settings = ('<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003"><PropertyGroup><MainSource>Icon.dpr</MainSource></PropertyGroup>'
                '<PropertyGroup Condition="\'$(Base)\'!=\'\'"><Icon_MainIcon>pics\\own.ico</Icon_MainIcon></PropertyGroup></Project>')

    def moved(folder, files):
        code, result = lumi('migrate', source(folder, files), f'--out={WORK / (folder + "-out")}')
        made = json.loads(next((WORK / (folder + '-out')).glob('*.lumiproj')).read_text('utf-8-sig')).get('icon')
        return result['migrate'], made, (WORK / (folder + '-out') / made).read_bytes() if made else b''
    told, made, data = moved('icon-named', {'Icon.dpr': program, 'Icon.dproj': settings, 'pics/own.ico': picture})
    check(made == 'own.ico' and data == picture, "a program's icon: the file its settings name", (told, made))
    told, made, data = moved('icon-res', {'Icon.dpr': program, 'Icon.res': resource})
    check(made == 'Icon.ico' and data == picture, "a program's icon: the one in its .res", (told, made, len(data), len(picture)))
    told, made, data = moved('icon-lost', {'Icon.dpr': program, 'Icon.dproj': settings, 'Icon.res': resource})
    check(made == 'Icon.ico' and data == picture and any('own.ico is not there' in note['text'] for note in told['notes']), "a program's icon: its file is not there, and that is told", (told, made))
    code, result = lumi('build', WORK / 'icon-lost-out')
    check(code == 0, "a program's icon: the project builds", result['diagnostics'])
    usual = ROOT / 'bin/default.ico'
    told, made, data = moved('icon-none', {'Icon.dpr': program})
    check((made == 'Icon.ico' and data == usual.read_bytes()) if usual.exists() else made is None, "a program's icon: the one a new project gets", (told, made))
    told, made, data = moved('icon-console', {'Icon.dpr': '{$APPTYPE CONSOLE}\n' + program, 'Icon.res': resource})
    check(made is None, "a program's icon: a console program has none", (told, made))


code, result = second_run.result()
check(subjects(result, 'todo') == {'$I vendor.inc'} and subjects(result, 'check') == {'$I own.inc', '$I factor.inc'},
      "units: a library's include file is told, the project's go along", result['migrate']['notes'])
shared = (WORK / 'second-out' / 'Shared.pas').read_text('utf-8')
check('// 두 배' in shared and '{ migrate: $I vendor.inc }' in shared and '{$I own.inc}' in shared, 'units: a code page, include files', shared)
for name, answer in (('One', 2), ('Two', 4)):
    code, result = lumi('build', WORK / 'second-out' / name)
    check(code == 0 and subprocess.run([next((WORK / 'second-out' / name).rglob(name + '.exe'))], timeout=30).returncode == answer,
          f'units: two programs of one folder, {name}', result['diagnostics'])

# 8. what is refused
before = made
code, result = lumi('migrate', text, f'--out={WORK / "text-out"}')
check(code == 1 and (WORK / 'text-out' / 'Order.form').read_text('utf-8') == before, 'a folder with files in it is left alone')
code, result = refused_run.result()
check(code == 1 and '--out' in result['diagnostics'][0]['message'], 'no --out: says so')
code, result = broken_run.result()
check(code == 3 and result['migrate']['read'] == 1 and result['diagnostics'][0]['code'] == 'LUMI0095' and
      'line 3' in result['diagnostics'][0]['message'], 'a cut file is told, the others are done', result)
check(len(list(broken.iterdir())) == 2 and not set(Path(tempfile.gettempdir()).glob('lumi-migrate-*')) - LEFT_BEFORE, '--check leaves nothing')

# 9. the rules: every class and property they lead to exists
rules = json.loads((ROOT / 'source' / 'ide' / 'data' / 'migrate' / 'vcl.json').read_text('utf-8'))
schema = json.loads(schema_run.result().stdout)['classes']
spelled = {name.lower(): name for name in schema}
wrong = []


def properties(name):
    found = {}
    while name in schema:
        for item in schema[name]['props']:
            found.setdefault(item['name'].lower(), item)
        name = schema[name].get('parent')
    return found


def counterpart(name):
    rule = rules['classes'].get(name)
    return spelled.get((rule.get('to', name) if isinstance(rule, dict) else name).lower())


for name, rule in rules['classes'].items():
    if isinstance(rule, dict) and 'to' in rule and rule['to'].lower() not in spelled:
        wrong.append(f'{name} -> {rule["to"]}')
for name, items in rules['props'].items():
    if name in ('*', 'TForm'):
        continue
    if name in rules['known'] and all(isinstance(rule, dict) and rule.get('code') for rule in items.values()):
        # met in code alone: the projects above build with it
        continue
    if counterpart(name) is None:
        wrong.append(name)
        continue
    has = properties(counterpart(name))
    for key, rule in items.items():
        if not isinstance(rule, dict) or not ({'to', 'values'} & set(rule)):
            continue
        if rule.get('code'):
            # a member only code has: not in the schema, the project above builds with it
            continue
        if rule.get('form') == '' and rule.get('dropIf'):
            # a form has it with these values alone: it writes nothing
            continue
        if 'form' in rule:
            # the form writes another than the code, which has a member of its own
            wrong += [] if rule['form'].lower() in has else [f'{name}.{key}: {rule["form"]}']
            continue
        # a property of a collection's items: the collection (the items' own are not in the schema)
        target = has.get((key if '[]' in key else rule.get('to', key)).split('.')[0].replace('[]', '').lower())
        if target is None:
            wrong.append(f'{name}.{key}')
        elif target['kind'] == 'enum':
            for value in rule.get('values', {}).values():
                # "a value; another property = its value"
                value, *others = value.split(';')
                wrong += [f'{name}.{key}: {value}'] if value not in target['values'] else []
                wrong += [f'{name}.{key}: {other}' for other in others if other.split(' = ')[0].lower() not in has]
for name, items in rules['defaults'].items():
    if name == 'about':
        continue
    has = properties(counterpart(name)) if counterpart(name) else {}
    for key in items:
        rule = rules['props'].get(name, {}).get(key, {})
        if (rule.get('to', key) if '[]' not in key else key.split('[')[0]).lower() not in has:
            wrong.append(f'defaults {name}.{key}')
check(not wrong, 'the rules lead to classes, properties and values there are', '; '.join(wrong))

# 10. the palette: each of Delphi's components has an answer, a class a person takes is there, and the help shows the table
listed = subprocess.run([str(BIN / 'lumi.exe'), 'migrate', '--list'], capture_output=True, timeout=300).stdout.decode('utf-8').replace('\r\n', '\n')
check('unknown' not in listed and listed.count('\n| T') == sum(map(len, rules['palette'].values())), 'the palette: every component is answered',
      [line for line in listed.splitlines() if 'unknown' in line])
absent = []
for name, rule in rules['classes'].items():
    if isinstance(rule, dict) and 'use' in rule:
        unit, _, kind = rule['use'].rpartition('.')
        found = [path for path in (ROOT / 'source').glob(f'*/**/{unit}.pas')]
        if not any(f' {kind} = class' in path.read_text('utf-8-sig', errors='replace') for path in found):
            absent.append(f'{name}: {rule["use"]}')
check(not absent, 'the classes a person takes exist', '; '.join(absent))
page = ROOT / 'help' / 'delphi-components.md'
text_of_page = page.read_text('utf-8')
marker = '<!-- lumi migrate --list -->\n\n'
if '--accept' in sys.argv:
    page.write_text(text_of_page.split(marker)[0] + marker + listed.rstrip() + '\n', 'utf-8', newline='\n')
check(page.read_text('utf-8').split(marker)[1] == listed.rstrip() + '\n', 'help/delphi-components.md shows the table (--accept writes it)')

packaged_code, packaged_output = packaged_run.result()
made = WORK / 'package-out'
clauses = (made / 'Orders.fpk').read_text('utf-8-sig') if (made / 'Orders.fpk').exists() else packaged_output
wanted, _, contained = clauses.partition('contains')
check(re.findall(r'\w+', contained) == ['OrderMain', 'what', 'those', 'use', 'VendorNotes', 'VendorImages', 'OrderSums', 'DelphiImage', 'VendorOld', 'end'] and '{$RUNONLY}' in clauses,
      'package: the units it names and those they use', clauses)
check(re.findall(r'\w+', wanted.partition('requires')[2])[0] == 'rtl' and 'vcldb' in wanted and 'VendorPackage' not in wanted,
      "package: the platform's packages its units come from", clauses)
notes = json.loads((made / 'migrate-report.json').read_text('utf-8-sig'))['notes']
check([note['grade'] for note in notes if note['subject'] == 'Gone'] == ['todo'], 'package: a unit that is not there is told', notes)
built, build_output = lumi('build', made)
check(built == 0 and (made / 'out' / 'debug' / 'Orders.fpl').exists(), "package: it builds, its form with its own controls loads", build_output)
order_form = (made / 'OrderMain.form').read_text('utf-8-sig')
check('Edge = 5' in order_form and 'Letters.Charset = 129' in order_form and 'PasswordChar = 42' in order_form and
      not re.search('Marks|Values|OnTabChange|MultiLine', order_form),
      'package: the form has what the classes have', order_form)
stamp = order_form[order_form.index('Stamp: TVendorImage'):order_form.index('Photo:')]
check(all(text in stamp for text in ('Align = alRight', 'Stretch = true', 'OnClick = PagesChange', 'PictureOver = file("OrderMain.Stamp.PictureOver.bmp")')) and
      (made / 'OrderMain.Stamp.PictureOver.bmp').read_bytes() == red_point,
      "package: a control that comes from Delphi's keeps its properties, whatever else has the name", stamp)
check('VendorNote_1: TVendorNote' in (made / 'OrderMain.pas').read_text('utf-8-sig'), 'package: a component without a name gets a field')

# A value of the platform's in place of Delphi's: its unit comes along. What a class has is asked with the units whose helpers
# give much of it, and about Application, Screen and a menu item as well

@side_by_side
def usual_code_checks():
    lines = ['Said.Layout := tlCenter;', 'Quick.Layout := blGlyphTop;', 'Box.Repaint;', 'Box.SelectNext(Quick, True, True);', 'Notes.Perform(EM_SCROLLCARET, 0, 0);',
             'Shape.Brush.Color := clRed;', 'Application.Title := Said.Caption;', 'Screen.Cursor := crHourGlass;', 'Item.Caption := Said.Caption;',
             "Item.ShortCut := TextToShortCut('Ctrl+C');", 'if Item.ShortCut = ShortCut(67, [ssCtrl]) then Item.ShortCut := 0;', 'with Item do ShortCut := Other.ShortCut;', 'with TLabel.Create(Self) do begin Parent := Box; Layout := tlBottom; end;',
             'Root := Menu.Items;', 'Root := Holder.FHeld.Items;', 'if (Item.Parent = Menu.Items) and (Menu.Items.Count > 0) then Menu.Items[0].Tag := 1;', 'for var Each in Menu.Items do Each.Tag := 2;', 'with Menu.Items do Clear;']
    gone = ['Application.NoSuchThing := True;', 'Screen.NoSuchThing := 1;', 'Item.NoSuchThing := nil;', 'Box.NoSuchThing;']
    code, result = lumi('migrate', source('usual', {
        'Usual.dpr': "program Usual; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Application.Run; end.",
        'Main.dfm': form('MainForm', '  object Said: TLabel\n  end\n  object Quick: TSpeedButton\n  end\n  object Box: TPanel\n  end\n  object Notes: TMemo\n  end\n  object Shape: TShape\n  end\n'
                         '  object Menu: TPopupMenu\n    object Item: TMenuItem\n    end\n    object Other: TMenuItem\n    end\n  end\n'),
        'Main.pas': 'unit Main; interface uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, Buttons, Menus;\n'
                    'type TMainForm = class(TForm) Said: TLabel; Quick: TSpeedButton; Box: TPanel; Notes: TMemo; Shape: TShape; Menu: TPopupMenu; Item, Other: TMenuItem; public procedure Go; end; THolder = class private FHeld: TPopupMenu; end;\n'
                    'var MainForm: TMainForm; implementation {$R *.dfm}\nprocedure TMainForm.Go; var Holder: THolder; Root: TMenuItem; begin Holder := nil;\n' + '\n'.join(lines) + '\n{$ifdef GONE}\n' + '\n'.join(gone) + '\n{$endif}\nend; end.'}),
        f'--out={WORK / "usual-out"}')
    check(code in (0, 3) and subjects(result, 'todo') == {'TApplication.NoSuchThing', 'TScreen.NoSuchThing', 'TMenuItem.NoSuchThing', 'TPanel.NoSuchThing'},
          'usual code: what is not there is told, and nothing else', result)
    text = (WORK / 'usual-out/Main.pas').read_text('utf-8-sig')
    check('Root := Menu.Items.Root;' in text and 'Root := Holder.FHeld.Items.Root;' in text and '(Item.Parent = Menu.Items.Root) and (Menu.Items.Count > 0)' in text and 'in Menu.Items do' in text and 'with Menu.Items do' in text, 'usual code: a menu\'s Items as an item is its Root', text)
    code, result = lumi('build', WORK / 'usual-out')
    check(code == 0, 'usual code: it builds', result['diagnostics'])


for section in sections:
    section.result()
print('MIGRATE OK' if not failures else f'MIGRATE FAIL {len(failures)}')
sys.exit(1 if failures else 0)
