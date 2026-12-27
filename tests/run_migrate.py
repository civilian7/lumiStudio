"""lumi migrate: Delphi's forms and units as the platform's - the expected text, the binary form of the same, what is told and
what is not touched - and the rules against the schema of the form files.

python -I tests\\run_migrate.py [lumi's folder]     (default bin)
Prints MIGRATE OK, exit code 0, when every check passes. --accept writes the expected text anew."""

from concurrent.futures import ThreadPoolExecutor
import http.server
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import threading

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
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
    run = subprocess.run([str(BIN / 'lumi.exe'), *map(str, arguments), '--json'], capture_output=True, timeout=60)
    return run.returncode, json.loads(run.stdout.decode('utf-8', errors='replace').strip().splitlines()[-1])


def source(folder, files):
    """a Delphi project's folder: {name: text or bytes}"""
    path = WORK / folder
    path.mkdir(parents=True)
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
own = source('own', {'rules.json': json.dumps({'classes': {'TThirdPartyBox': {'to': 'TPanel'}},
                                               'props': {'TThirdPartyBox': {'Radius': 'drop'}}})})
broken = source('broken', {'Cut.dfm': 'object Cut: TCut\n  Caption = \'x\'\n', 'Good.dfm': form('Good')})
third = source('third/app', {'Main.dfm': form('Main',
    '  object Title: TShopLabel\n    Left = 1\n    Top = 2\n    Width = 30\n    Height = 14\n'
    "    Caption = 'x'\n    Glow = clRed\n    Layout = tlCenter\n  end\n"
    '  object Closed: TVendorDBTextEdit\n    Left = 1\n    Top = 30\n    Width = 30\n    Height = 14\n    Frame.Kind = fkFlat\n  end\n'
    '  object Grid: TDBGrid\n    Left = 1\n    Top = 50\n    Width = 90\n    Height = 40\n    Options = [dgEditing, dgColLines, dgRowSelect]\n'
    "    Columns = <\n      item\n        Expanded = False\n        FieldName = 'ID'\n        Title.Caption = 'No'\n        Width = 60\n      end>\n  end\n"
    "  object Kinds: TRadioGroup\n    Left = 1\n    Top = 95\n    Width = 90\n    Height = 20\n    Items.Strings = (\n      'a'\n      'b')\n  end\n")})
library = source('third/lib', {'ShopLabels.pas': 'unit ShopLabels; interface uses Vcl.StdCtrls; type TShopLabel = class(TBaseShopLabel) end; '
                               'TBaseShopLabel = class(Vcl.StdCtrls.TCustomLabel) property Glow: TColor; end; implementation end.'})
table = WORK / 'third' / 'components.json'
third_run = start('migrate', third, f'--lib={library}', f'--table={table}', f'--out={WORK / "third-out"}')
text_run = start('migrate', text, f'--out={WORK / "text-out"}')
binary_run = start('migrate', binary, f'--out={WORK / "binary-out"}')
project_run = start('migrate', project, f'--out={WORK / "project-out"}')
scaled_run = start('migrate', scaled, f'--out={WORK / "scaled-out"}', '--codepage=949')
own_run = start('migrate', text, f'--out={WORK / "own-out"}', f'--rules={own / "rules.json"}')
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
coded = source('coded', {'Coded.dpr': 'program Coded; uses Windows, Classes, IniFiles, Registry, IdHTTP; var Http: TIdHTTP; Data: TWMCopyData; Ini: TIniFile; Keys: TRegistry; begin '
    "Ini := TIniFile.Create('x.ini'); Ini.Free; Keys := TRegistry.Create; Keys.Free; "
    "Http := TIdHTTP.Create; Http.Free; Http := TIdHTTP.Create(nil); Http.ReadTimeout := 5; Http.Get('x'); Data.Msg := 1; Http.Free; end."})
coded_run = start('migrate', coded, '--adapters', f'--out={WORK / "coded-out"}')
vendor = source('library/vendor', {
    # Lock is a word here; a part of the unit is in a file that is named like one
    'VendorMath.pas': 'unit VendorMath; interface function Twice(AValue: Integer): Integer; type TGuard = class procedure Lock; end; implementation\n'
                      'procedure TGuard.Lock; begin end;\n{$I VendorTwice.PAS}\nend.',
    'VendorTwice.pas': 'function Twice(AValue: Integer): Integer; begin Result := AValue * 2; end;\n',
    'VendorPanels.pas': 'unit VendorPanels; interface uses Classes, ExtCtrls, VendorMath; type TVendorPanel = class(TPanel) private FDepth: Integer; '
                        'public function Draw: Boolean; published property Depth: Integer read FDepth write FDepth; end; implementation\n'
                        'function TVendorPanel.Draw: Boolean; begin Result := NowhereDraw(Self); end; end.',
    'VendorAsk.pas': 'unit VendorAsk; interface uses Forms, StdCtrls, Classes; type TVendorAskForm = class(TForm) Answer: TEdit; end; implementation {$R *.dfm} end.',
    'VendorAsk.dfm': "object VendorAskForm: TVendorAskForm\n  Caption = 'Ask'\n  ClientWidth = 200\n  ClientHeight = 100\n  object Answer: TEdit\n    Left = 8\n    Top = 8\n    AlignWithMargins = True\n    Margins.Left = 9\n    ShowHint = True\n    Text = 'seven'\n  end\nend\n",
    # which Delphi it is; TImageList in the interface, its unit in the implementation: Delphi's Controls has the name as well
    'VendorAges.pas': 'unit VendorAges; interface uses Classes, Controls; {$IFDEF FPC} type TOther = class(TNowhere) end; {$ENDIF}\n'
                      '{$IFNDEF VER350} type TOlder = class(TNowhere) end; {$ENDIF} {$IF CompilerVersion < 20} type TOldest = class(TNowhere) end; {$IFEND}\n'
                      'type TVendorAges = class(TComponent) public Images: TImageList; end; implementation uses SysUtils,\n  ImgList; end.',
    # units that are gone between conditions, a unit's name before one of its names, words of 16 bits, a Western letter before a quote
    'VendorOld.pas': ("unit VendorOld; interface uses Classes {$IFNDEF VER350}, OleAuto{$ENDIF}, { data } DBTables; function Half(A: Integer): Integer; forward;\n"
                      "const Accents: array[0..1] of string = ('\xe9','b'); function Wide: Boolean;\nfunction Fourth: Integer; stdcall; far\nfunction Fifth: Integer;\n"
                      "implementation uses Forms, Controls; type TOldBox = class(TWinControl) published property Ctl3D; property DragMode; property PopupMenu; end; function Fourth: Integer; begin Result := 4; end; function Fifth: Integer; begin Result := 5; end; function Third: Integer; far; begin Result := 1; end;\n"
                      "function Half(A: Integer): Integer; begin Result := A div 2 + Third - 1; end;\n"
                      "function Wide: Boolean; begin Result := forms.Screen.Width > 0; end; end.").encode('cp1252'),
    # compiles, and its function is in an object file of 32 bits
    'VendorLinked.pas': 'unit VendorLinked; interface function Packed16: Integer; implementation\n{$L packed.obj}\nfunction Packed16: Integer; external;\nend.',
    'packed.obj': b'\x80\x08\x00\x06packed',
    'VendorLost.pas': 'unit VendorLost; interface uses Forms, StdCtrls, Classes; type TVendorLostForm = class(TForm) Answer: TEdit; end; implementation {$R *.dfm} '
                      'initialization NowhereRegister; end.',
    'VendorLost.dfm': "object VendorLostForm: TVendorLostForm\n  Caption = 'Lost'\n  object Answer: TEdit\n    Nonsense = 5\n  end\nend\n",
    'VendorUnused.dfm': 'object Unused: TUnused\nend\n',
    'VendorUnused.pas': 'unit VendorUnused; interface implementation end.'})
user = source('library/app', {'LibraryApp.dpr': 'program LibraryApp; uses Forms, VendorMath, VendorPanels, VendorAsk, VendorLost, VendorAges, VendorOld, VendorLinked; var Panel: TVendorPanel; Ask: TVendorAskForm; begin '
    'Panel := TVendorPanel.Create(nil); Panel.Depth := 5; ExitCode := Twice(21) + Panel.Depth; Panel.Free; '
    'if Wide and (Packed16 = 0) and (Half(4) = 2) and (Accents[0] = #$E9) and (Accents[1] = \'b\') then ExitCode := ExitCode + 50; Ask := TVendorAskForm.Create(nil); if (Ask.Answer.Text = \'seven\') and Ask.Answer.AlignWithMargins and (Ask.Answer.Margins.Left = 9) and Ask.Answer.ShowHint then ExitCode := ExitCode + 100; Ask.Free; end.'})
library_run = start('migrate', user, f'--lib={vendor}', '--codepage=949', '--adapters', f'--out={WORK / "library-out"}')
# a package: the units it names, those they use, and the packages of the platform they come from
# a red point, as a .dfm has a TPicture: the class, the size, the file
red_point = (b'BM' + struct.pack('<IHHI', 58, 0, 0, 54) + struct.pack('<IiiHHIIiiII', 40, 1, 1, 1, 24, 0, 4, 0, 0, 0, 0) + bytes([0, 0, 255, 0]))
red_picture = (b'\x07TBitmap' + struct.pack('<I', len(red_point)) + red_point).hex().upper()
packaged = source('package/app', {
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
packaged_lib = source('package/vendor', {
    # a unit with a TImage of its own, which is not the one VendorImages comes from
    'AFigures.pas': 'unit AFigures; interface type TFigure = class(TObject) end; TImage = class(TFigure) end; implementation end.',
    'VendorImages.pas': 'unit VendorImages; interface uses Classes, Graphics, ExtCtrls; type TVendorImage = class(TImage) private FOver: TPicture; '
                        'procedure SetOver(Value: TPicture); public constructor Create(AOwner: TComponent); override; destructor Destroy; override; '
                        'published property PictureOver: TPicture read FOver write SetOver; end; implementation '
                        'constructor TVendorImage.Create(AOwner: TComponent); begin inherited; FOver := TPicture.Create; end; '
                        'destructor TVendorImage.Destroy; begin FOver.Free; inherited; end; '
                        'procedure TVendorImage.SetOver(Value: TPicture); begin FOver.Assign(Value); end; end.',
    # Edge: the platform's class has none; the class between declares it. Its code does not compile here: a stand-in
    'VendorNotes.pas': 'unit VendorNotes; interface uses Classes, Controls, Graphics; type TCustomVendorNote = class(TGraphicControl) private FEdge: Integer; '
                       'FMarks: TCollection; FLetters: TFont; public property Edge: Integer read FEdge write FEdge; property Letters: TFont read FLetters write FLetters; '
                       'property Marks: TCollection read FMarks write FMarks; procedure Draw; end; '
                       'TVendorNote = class(TCustomVendorNote) published property Edge; property Letters; property Marks; end; '
                       'TOtherNote = class(TGraphicControl) published property Edge; end; '
                       'implementation procedure TCustomVendorNote.Draw; begin NowhereDraw(Self); end; end.',
    'VendorOld.pas': 'unit VendorOld; {$IFDEF FPC}{$MODE DELPHI}{$ENDIF} interface function Old: Integer; implementation function Old: Integer; begin Result := 7; end; end.'})
packaged_run = start('migrate', packaged, f'--lib={packaged_lib}', '--adapters', f'--out={WORK / "package-out"}')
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
                'for I := 0 to Grid.ColCount - 1 do Lines.Add(IntToStr(Grid.ColWidths[I]));\n'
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
                                 "    ImeName = 'x'\n    Lines.Strings = (\n      'one'\n      'two')\n    ParentFont = False\n    ScrollBars = ssVertical\n    Zoom = 100\n"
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
schema_run = pool.submit(subprocess.run, [str(BIN / 'lumidesign.exe'), 'schema'], capture_output=True, timeout=60)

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
check(subjects(result, 'check') == {'TMainMenu', 'TMenuItem', 'TPageControl.OnChange'}, 'told: to check', subjects(result, 'check'))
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

# 5. a project's own rules
code, result = own_run.result()
check('  Extra: TPanel {' in (WORK / 'own-out' / 'Order.form').read_text('utf-8') and
      subjects(result, 'todo') == set(), '--rules: a component of their own', subjects(result, 'todo'))

# 6. components of others: with their source, without it, and the project's table
code, result = third_run.result()
main = (WORK / 'third-out' / 'Main.form').read_text('utf-8')
check('  Title: TShopLabel {' in main and 'Glow = 255' in main and 'Layout = svaCenter' in main,
      'a component with its source: kept, by the rules of what it descends from', main)
check('// Closed: TVendorDBTextEdit {' in main and '//   Frame.Kind = fkFlat' in main, 'without its source: a comment', main)
check('DataField = "ID"' in main and 'Title = "No"' in main and 'DbOptions = [dgEditing]' in main and 'SelectionMode = smRow' in main and
      'ShowHeader = false' in main, "a data grid's columns and options", main)
check('Caption = "b"' in main, 'lines that are items here', main)
components = json.loads(table.read_text('utf-8'))
states = {item['class']: item['state'] for item in components['components']}
check(states == {'TShopLabel': 'own', 'TVendorDBTextEdit': 'unknown', 'TDBGrid': 'same', 'TRadioGroup': 'same'}, 'the table: every component', states)
entry = components['classes'].get('TVendorDBTextEdit', {})
check(list(components['classes']) == ['TVendorDBTextEdit'] and entry['suggest'] == 'TDbEdit' and 'Frame.Kind' in entry['properties'],
      'the table: what is to decide, with a suggestion', components['classes'])
entry['to'] = 'TDbEdit'
components['props'] = {'TVendorDBTextEdit': {'Frame': 'drop'}}
table.write_text(json.dumps(components), 'utf-8')
code, result = lumi('migrate', third, f'--lib={library}', f'--table={table}', f'--out={WORK / "third-out2"}')
main = (WORK / 'third-out2' / 'Main.form').read_text('utf-8')
check(code == 0 or not subjects(result, 'todo'), 'the filled-in table: nothing left to do', subjects(result, 'todo'))
again = json.loads(table.read_text('utf-8'))
check('  Closed: TDbEdit {' in main and again['classes']['TVendorDBTextEdit']['to'] == 'TDbEdit' and
      again['props'] == components['props'], 'the filled-in table holds, and stays as it was written', again)

# 7. adapters: a library that did not come along - the form loads, the project builds and runs, the values are there
code, result = lumi('migrate', SAMPLES / 'adapters' / 'Shop.dfm', '--adapters', f'--table={WORK / "adapters.json"}', f'--out={WORK / "adapters"}')
check(result['ok'] and result['migrate']['adapters'] == 4 and result['migrate']['loadable'] == 1 and
      subjects(result, 'todo') == {'TVendorState'}, 'adapters: one for each component nobody knows', result['migrate']['notes'])
stand_ins = (WORK / 'adapters' / 'Adapters.pas').read_text('utf-8')
check('TVendorTextEdit = class(TEdit)' in stand_ins and 'TVendorShell = class(TPanel)' in stand_ins and
      'TVendorSkinController = class(TComponent)' in stand_ins, 'adapters: on the class nearest to them')
check('(fkFlat, fkSunken)' in stand_ins and stand_ins.index('SCOPEDENUMS ON') < stand_ins.index('(bsNone)'),
      "adapters: one enumeration for one prefix, the platform's names kept apart")
decided = json.loads((WORK / 'adapters.json').read_text('utf-8'))['classes']
check({name: entry['adapter'] for name, entry in decided.items()} == {'TVendorTextEdit': 'TEdit', 'TVendorShell': 'TPanel',
      'TVendorDataView': 'TPanel', 'TVendorSkinController': 'TComponent'}, 'adapters: the table says what each is made on', decided)
shutil.copytree(SAMPLES / 'adapters' / 'app', WORK / 'adapters', dirs_exist_ok=True)
code, result = lumi('build', WORK / 'adapters')
check(code == 0, 'adapters: the project builds, its form checked', result['diagnostics'])
if code == 0:
    ran = subprocess.run([next((WORK / 'adapters').rglob('ShopApp.exe'))], capture_output=True, timeout=30)
    check(ran.stdout.decode().split() == '2 Second T 99 2 TRUE TRUE -13 TRUE TRUE TRUE'.split(), 'adapters: the values are in the components', ran.stdout)

# 8. units: a whole project, which builds and does its work
code, result = shop_run.result()
check(result['ok'] and result['migrate']['units'] == 3 and not subjects(result, 'todo'), 'units: a project with nothing left to do',
      result.get('migrate', result))
for name in ('Main.pas', 'Prices.pas', 'ShopDesk.fpr'):
    made_unit = (WORK / 'shop-out' / name).read_text('utf-8')
    expected = SAMPLES / 'shop-expected' / name
    if '--accept' in sys.argv:
        expected.parent.mkdir(exist_ok=True)
        expected.write_text(made_unit, 'utf-8', newline='\n')
    check(made_unit == (expected.read_text('utf-8') if expected.is_file() else ''), f'units: the expected {name}')
stand_ins = (WORK / 'shop-out' / 'Adapters.pas').read_text('utf-8')
check('property Cells' not in stand_ins and 'procedure AddRow(' in stand_ins and 'property ColCount: Integer' in stand_ins and
      'property IsFull: Boolean' in stand_ins, 'units: the adapter has what the code uses and its class has not', stand_ins)
check('TVendorGrid.Cells' in subjects(result, 'check'), 'units: what compiles but means something else is told', result['migrate']['notes'])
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
check('Style = cbsDropDownList' in drawn_by_hand and 'OwnerDraw = true' in drawn_by_hand and 'LUMI1002' not in subjects(result, 'todo'), 'a combo box drawn by hand', (drawn_by_hand, subjects(result, 'todo')))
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
    check(said.is_file() and said.read_text('utf-8-sig').split() == '40 0 90 0Name 1tea 2 3 4end 1 3 ba'.split(),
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


# Indy's TIdHTTP and Delphi's JSON classes, as units of the project: asks a server here
class Answers(http.server.BaseHTTPRequestHandler):
    def log_message(self, *words):
        pass

    def answer(self, body, kind):
        self.send_response(200)
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        self.answer('{"response": [{"name": "\uac00"}, 2], "ok": true}'.encode(), 'application/json')

    def do_POST(self):
        self.answer(self.rfile.read(int(self.headers['Content-Length'])), 'text/plain; charset=utf-8')


server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Answers)
threading.Thread(target=server.serve_forever, daemon=True).start()


@side_by_side
def asking_checks():
    code, result = lumi('migrate', source('asking', {
        'Asking.dpr': "program Asking; {$APPTYPE CONSOLE} uses Ask in 'Ask.pas'; begin Run; end.",
        'Ask.pas': 'unit Ask; interface uses SysUtils, Classes, IdHTTP, IdSSLOpenSSL, IdBaseComponent, IdComponent, DBXJSON; procedure Run; implementation\n'
                   'procedure Run; var Http: TIdHTTP; Ssl: TIdSSLIOHandlerSocketOpenSSL; Json: TJSONObject; List, Lines: TStringList; I: Integer; Answer: TStringStream; begin\n'
                   'Http := TIdHTTP.Create(nil); Ssl := TIdSSLIOHandlerSocketOpenSSL.Create(nil); Lines := TStringList.Create; List := TStringList.Create;\n'
                   "Ssl.SSLOptions.Method := sslvSSLv23; Ssl.SSLOptions.Mode := sslmClient; Http.IOHandler := Ssl; Http.Request.ContentType := 'application/x-www-form-urlencoded';\n"
                   'Json := TJSONObject.ParseJSONValue(Http.Get(ParamStr(1))) as TJSONObject;\n'
                   "for I := 0 to Json.Size - 1 do Lines.Add(Json.Get(I).JsonString.Value); Lines.Add(IntToStr((Json.Get('response').JsonValue as TJSONArray).Size));\n"
                   "Lines.Add(((Json.Get('response').JsonValue as TJSONArray).Get(0) as TJSONObject).Get('name').JsonValue.Value);\n"
                   "List.Add('a=b c'); Answer := TStringStream.Create('', TEncoding.UTF8); Http.Post(ParamStr(1), List, Answer); Lines.Add(Answer.DataString); Lines.Add(IntToStr(Http.ResponseCode));\n"
                   'Lines.SaveToFile(ParamStr(2), TEncoding.UTF8); Json.Free; Http.Free; Ssl.Free; Answer.Free; List.Free; Lines.Free; end; end.'}), '--adapters', f'--out={WORK / "asking-out"}')
    check(code == 0 and result['ok'] and not result['migrate'].get('todo'), 'HTTP and JSON: nothing left to do', result)
    code, result = lumi('build', WORK / 'asking-out')
    check(code == 0, 'HTTP and JSON: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'asking.txt'
        subprocess.run([next((WORK / 'asking-out').rglob('Asking.exe')), f'http://127.0.0.1:{server.server_port}/', said], timeout=60)
        check(said.is_file() and said.read_text('utf-8-sig').split() == ['response', 'ok', '2', '\uac00', 'a=b%20c', '200'],
              'HTTP and JSON: asks, reads, sends', said.read_text('utf-8-sig') if said.is_file() else 'nothing said')
    server.shutdown()


# GDI+ by Delphi's units, by their old names: an object that a unit frees which was there before GDI+ was started, and
# a project that has units of those names itself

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
        run = subprocess.run([next((WORK / 'gdiplus-out').rglob('Drawing.exe')), WORK / 'gdiplus.png', said], timeout=60)
        check(run.returncode == 0 and said.is_file() and said.read_text('utf-8-sig').split() == ['Ok', 'FFFF0000', 'FF0000FF'],
              'GDI+: draws, saves, reads, and an object freed last does no harm', (run.returncode, said.read_text('utf-8-sig') if said.is_file() else 'nothing said'))
    own = 'unit GDIPAPI; interface const Answer = 42; implementation end.'
    code, result = lumi('migrate', source('gdiplus-own', {
        'Own.dpr': "program Own; {$APPTYPE CONSOLE} uses GDIPAPI in 'GDIPAPI.pas', Asks in 'Asks.pas'; begin Halt(Asked); end.", 'GDIPAPI.pas': own,
        'Asks.pas': 'unit Asks; interface function Asked: Integer; implementation uses SysUtils, GDIPAPI; function Asked: Integer; begin Result := Answer; end; end.'}), '--adapters', f'--out={WORK / "gdiplus-own-out"}')
    built, output = lumi('build', WORK / 'gdiplus-own-out')
    made = next((WORK / 'gdiplus-own-out').rglob('Own.exe'), None)
    check(code == 0 and built == 0 and made and subprocess.run([made], timeout=60).returncode == 42 and not list((WORK / 'gdiplus-own-out').rglob('Winapi.GDIP*.pas')),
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
                    'procedure TMainForm.Go; var Said: TStringList; Shot: TBitmap; begin Said := TStringList.Create; Show; Update; Shot := TBitmap.Create; Shot.SetSize(450, 150); PrintWindow(Handle, Shot.Canvas.Handle, 3);\n'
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
                    'Press.Glyph := Two; Said.Add(IntToStr(Press.NumGlyphs)); Show; Update; Shot := TBitmap.Create; Shot.SetSize(250, 125); PrintWindow(Handle, Shot.Canvas.Handle, 3);\n'
                    'Count := Points(Press, Shot, clRed, Top); Said.Add(IntToStr(Count) + \'at\' + IntToStr(Top)); Said.Add(IntToStr(Points(Press, Shot, clLime, Top)) + \'and\' + IntToStr(Points(Press, Shot, clFuchsia, Top)));\n'
                    'Press.Enabled := False; Update; PrintWindow(Handle, Shot.Canvas.Handle, 3); Said.Add(IntToStr(Points(Press, Shot, clRed, Top)) + \'and\' + IntToStr(Points(Press, Shot, clLime, Top)));\n'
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
                    'Kept.FullExpand; Told := \'\'; Show; Update; Shot := TBitmap.Create; Shot.SetSize(140, 150); PrintWindow(Handle, Shot.Canvas.Handle, 3); I := 0; for var Y := 0 to 139 do for var X := 0 to 129 do if (Shot.Canvas.Pixels[X, Y] and $FF > 180) and (Shot.Canvas.Pixels[X, Y] and $FF00 < $6000) then Inc(I); Said.Add(BoolToStr(I > 5, True)); Shot.Free;\n'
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
        subprocess.run([next((WORK / 'trees-out').rglob('Trees.exe')), said], timeout=60)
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


# items of menus that code names; a library's class on one that another form has itself
menus_lib = source('menus-lib', {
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
        f'--lib={menus_lib}', '--adapters', f'--out={WORK / "menus-out"}')
    text = (WORK / 'menus-out/Main.pas').read_text('utf-8-sig')
    check(code in (0, 3) and 'function Second: TMenuItem;' in text and 'function Unnamed' not in text, 'items of a menu that code names', text)
    code, result = lumi('build', WORK / 'menus-out')
    check(code == 0, 'items of a menu: the project builds', result['diagnostics'])
    check(code == 0 and subprocess.run([next((WORK / 'menus-out').rglob('Picks.exe'))], timeout=30).returncode == 7, 'items of a menu: they are those of the menu, one made in code too, and the form keeps its WindowState')


# names that are words of the language here, also in a library's unit that becomes a stand-in; what a form has no more
words_lib = source('words-lib', {
    'VendorSocket.pas': 'unit VendorSocket; interface uses Classes, VendorGone; type TVendorSocket = class(TComponent) private FGone: TGoneThing; public\n'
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
        f'--lib={words_lib}', '--adapters', f'--out={WORK / "words-out"}')
    text = (WORK / 'words-out/Main.pas').read_text('utf-8-sig')
    check(code in (0, 3) and 'function &Match(&Operator: Integer)' in text and 'class operator Equal' in text and 'if False then' in text, 'names that are words here', text)
    code, result = lumi('build', WORK / 'words-out')
    check(code == 0, 'names that are words here: the project builds', result['diagnostics'])
    check(code == 0 and subprocess.run([next((WORK / 'words-out').rglob('Named.exe'))], timeout=30).returncode == 7, 'names that are words here: it runs')


# a library's control that is only named like one of ours, with the member itself
vendor_pages = source('named-lib', {
    'VendorTabs.pas': 'unit VendorTabs; interface uses Classes, Controls; type TButton = class(TCustomControl) end; TVendorTabs = class(TCustomControl) private FAt: Integer; public property ActivePageIndex: Integer read FAt write FAt; end; '
                      'TVendorAlign = (vaNear, vaFar); TVendorPageControl = class(TVendorTabs) private FHot: Boolean; FAlign: TVendorAlign; published property HotTrack: Boolean read FHot write FHot; '
                      'property TabPosition: TVendorAlign read FAlign write FAlign; end; implementation end.',
    'VendorPages.pas': 'unit VendorPages; interface uses Classes, Controls; type TQRVendorLabel = class(TCustomControl) private FAuto: Boolean; published property Auto: Boolean read FAuto write FAuto; end; '
                       'TVendorSize = class(TPersistent) private FHeight, FWidth: Extended; published property Height: Extended read FHeight write FHeight stored False; property Width: Extended read FWidth write FWidth stored False; end; '
                       'TQRVendorBand = class(TCustomControl) private FSize: TVendorSize; public constructor Create(AOwner: TComponent); override; destructor Destroy; override; published property Size: TVendorSize read FSize write FSize; property Font; property Color; end; '
                       'implementation constructor TQRVendorBand.Create(AOwner: TComponent); begin inherited; FSize := TVendorSize.Create; end; destructor TQRVendorBand.Destroy; begin FSize.Free; inherited; end; end.'})


@side_by_side
def named_like_checks():
    code, result = lumi('migrate', source('named-like', {
        'Like.dpr': "program Like; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); MainForm.Tell; end.",
        'Main.dfm': form('MainForm', '  object Pages: TVendorPageControl\n    Left = 1\n    Top = 2\n    Width = 30\n    Height = 40\n    AlignWithMargins = True\n    Margins.Left = 7\n    ShowHint = True\n    HotTrack = True\n    TabPosition = vaFar\n  end\n'
                         '  object Press: TButton\n    Left = 1\n    Top = 90\n    Width = 30\n    Height = 20\n    Caption = \'Go\'\n    Default = True\n    WordWrap = True\n    ElevationRequired = True\n  end\n  object Title: TQRVendorLabel\n    Left = 1\n    Top = 50\n    Width = 30\n    Height = 40\n    Size.Values = (\n      1.5\n      2.5)\n    Auto = True\n    FontSize = 10\n  end\n  object Band: TQRVendorBand\n    Left = 1\n    Top = 150\n    Width = 718\n    Height = 26\n    Color = clWhite\n    Font.Color = clWindowText\n    Font.Height = -24\n    Font.Name = \'Gulim\'\n    Font.Style = [fsBold]\n    ParentFont = False\n    Size.Values = (\n      68.791666666666670000\n      1899.708333333333000000)\n  end\n'
                         '  object Edge: TShape\n    Left = 90\n    Top = 50\n    Width = 30\n    Height = 30\n    Pen.Style = psInsideFrame\n  end\n  object Dots: TShape\n    Left = 50\n    Top = 50\n    Width = 30\n    Height = 1\n    Pen.Style = psDot\n  end\n').replace('  object Pages', '  TransparentColorValue = clGreen\n  object Pages', 1),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, Graphics, StdCtrls, ExtCtrls, VendorTabs, VendorPages; type TMainForm = class(TForm) Pages: TVendorPageControl; Title: TQRVendorLabel; Band: TQRVendorBand; Press: StdCtrls.TButton; Dots, Edge: TShape; public procedure Go; procedure Tell; end; var MainForm: TMainForm; implementation {$R *.dfm}\n'
                    'procedure TMainForm.Tell; begin if (Round(Band.Size.Height * 1000) = 6879) and (Round(Band.Size.Width * 1000) = 189971) and (Band.Font.Height = -24) and (Band.Font.Name = \'Gulim\') and (fsBold in Band.Font.Style) and (Band.Color = clWhite) and (Band.Width = 718) then Halt(42); Halt(1); end;\n'
                    'procedure TMainForm.Go; begin Pages.ActivePageIndex := 1; Pages.Top := Pages.Left + 3; Dots.Pen.Style := psDash; end; end.'}), f'--lib={vendor_pages}', '--adapters', f'--out={WORK / "named-like-out"}')
    text = (WORK / 'named-like-out/Main.pas').read_text('utf-8-sig')
    check(code == 3 and 'Pages.ActivePageIndex := 1' in text, 'a member the library declares itself stays', text)
    written = (WORK / 'named-like-out/Main.form').read_text('utf-8-sig')
    check(subjects(result, 'todo') == {'TButton.ElevationRequired'} and 'WordWrap = true' in written and 'Pages.Top := Pages.Left + 3' in text and 'Dots.LineStyle := slsDash' in text and 'LineStyle = slsDot' in written and
          'TabPosition = vaFar' in written and 'Margins.Left = 7' in written and 'ShowHint = true' in written and 'Auto = true' in written and written.count('Size') == 2 and 'FontSize' not in written, 'what a component says twice goes, its place and its own values stay', (result, text, written))
    code, result = lumi('build', WORK / 'named-like-out')
    check(code == 0, 'a member the library declares itself: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'named-like-out').rglob('Like.exe'))], timeout=30).returncode == 42, 'a control that draws itself has its font, and the numbers it read by itself', written)


# Delphi's tool bar, while a unit of a library that the form does not use has a class of the button's name
@side_by_side
def tool_bar_checks():
    vendor = source('bar-lib', {'VendorBar.pas': 'unit VendorBar; interface uses Classes, Controls; type TToolButton = class(TCustomControl) end; implementation end.'})
    code, result = lumi('migrate', source('bar', {
        'Bar.dpr': "program Bar; uses Forms, VendorBar, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Mode.Width); end.",
        'Main.dfm': form('MainForm', '  object Bar: TToolBar\n    Left = 0\n    Top = 0\n    Width = 250\n    Height = 30\n    ButtonHeight = 24\n    ButtonWidth = 31\n    EdgeBorders = [ebBottom]\n    Images = Pictures\n    TabOrder = 0\n'
                         "    object Mode: TToolButton\n      Left = 0\n      Top = 0\n      Caption = 'Mode'\n      ImageIndex = 1\n      Style = tbsCheck\n    end\n"
                         "    object Gap: TToolButton\n      Left = 31\n      Top = 0\n      Width = 8\n      Caption = 'Gap'\n      ImageIndex = 2\n      Style = tbsSeparator\n    end\n  end\n"
                         '  object Pictures: TImageList\n    Left = 8\n    Top = 40\n  end\n'),
        'Main.pas': 'unit Main; interface uses Classes, Controls, Forms, ComCtrls, ToolWin, ImgList; type TMainForm = class(TForm) Bar: TToolBar; Mode: TToolButton; Gap: TToolButton; Pictures: TImageList; end; var MainForm: TMainForm; implementation {$R *.dfm} end.'}),
        f'--lib={vendor}', '--adapters', f'--out={WORK / "bar-out"}')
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
    vendor = source('dialogs-lib', {'VendorPick.pas': 'unit VendorPick;\ninterface\nuses ExtDlgs;\ntype\n  TSavePictureDialog = class(TOpenPictureDialog)\n  end;\nimplementation\nend.\n'})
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
'''}), f'--lib={vendor}', '--adapters', f'--out={WORK / "dialogs-out"}')
    written = (WORK / 'dialogs-out/Main.form').read_text('utf-8-sig')
    check(code == 0 and not result['migrate'].get('notes') and 'PrintDialog1: TDelphiPrintDialog' in written, 'dialogs: components of the form', (result, written))
    code, result = lumi('build', WORK / 'dialogs-out')
    check(code == 0, 'dialogs: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'dialogs-out').rglob('Dlg.exe'))], timeout=30).returncode == 42, 'dialogs: what the form says of them is there')


# a unit of a library that compiles once the lines with only one way out are changed; one that does not stays a stand-in, as it was
@side_by_side
def repaired_checks():
    vendor = source('repaired-lib', {
        'VendorGauge.pas': 'unit VendorGauge;\ninterface\nuses Windows, Classes, Controls, Graphics, StdCtrls;\n'
                           'function lstrlenA(Text: PAnsiChar): Integer; stdcall; external \'kernel32.dll\'\n\n{ the next }\nfunction GetTickCount: Cardinal; stdcall; external \'kernel32.dll\';\n'
                           'type\n  TVendorGauge = class(TCustomLabel)\n  protected\n    procedure NowhereCalled(const Text: string;\n      Count: Integer); override;\n  public\n    function Twice(Value: Integer): Integer;\n'
                           '    procedure Ink(DC: HDC);\n  published\n    property NowhereShown;\n    property Caption;\n  end;\nimplementation\n'
                           'procedure TVendorGauge.NowhereCalled(const Text: string; Count: Integer);\nbegin\n  inherited;\nend;\n'
                           'function TVendorGauge.Twice(Value: Integer): Integer;\nbegin\n  Result := Value * 2;\nend;\n'
                           'procedure TVendorGauge.Ink(DC: HDC);\nbegin\n  SetBkMode(DC, TRANSPARENT);\nend;\nend.\n',
        'VendorBroken.pas': 'unit VendorBroken;\ninterface\nuses Classes, Controls;\ntype\n  TVendorBroken = class(TCustomControl)\n  protected\n    procedure NowhereCalled; override;\n  public\n    procedure Go;\n  end;\n'
                            'implementation\nprocedure TVendorBroken.NowhereCalled;\nbegin\nend;\nprocedure TVendorBroken.Go;\nbegin\n  NowhereAtAll;\nend;\nend.\n'})
    code, result = lumi('migrate', source('repaired', {
        'Fix.dpr': "program Fix; uses VendorGauge, VendorBroken; begin Halt(TVendorGauge.Create(nil).Twice(21)); end."}), f'--lib={vendor}', '--adapters', f'--out={WORK / "repaired-out"}')
    told = result['migrate']
    notes = {note['subject']: note['text'] for note in told.get('notes', []) if note['grade'] == 'todo'}
    unit = (WORK / 'repaired-out/lib/VendorGauge.pas').read_text('utf-8-sig')
    check(told['standIns'] == 1 and 'NowhereCalled' in notes['VendorGauge'] and 'NowhereShown' in notes['VendorGauge'] and 'NowhereAtAll' in notes['VendorBroken'],
          'a unit of a library, changed where there is one way: told', (told, unit))
    check('Result := Value * 2' in unit and '//    property NowhereShown' in unit and 'Count: Integer); virtual;' in unit and "'kernel32.dll';\n\n{ the next }" in unit.replace('\r', '') and
          'SetBkMode(DC, 1{TRANSPARENT})' in unit, 'a unit of a library, changed where there is one way: its own code', unit)
    code, result = lumi('build', WORK / 'repaired-out')
    check(code == 0, 'a unit of a library, changed where there is one way: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'repaired-out').rglob('Fix.exe'))], timeout=30).returncode == 42, 'a unit of a library, changed where there is one way: it runs')


# a stand-in of a unit with an attribute before its class; a declaration without an end does not run on
@side_by_side
def attribute_checks():
    vendor = source('attribute-lib', {
        'VendorBar.pas': 'unit VendorBar;\ninterface\nuses Classes, Controls;\ntype\n  [ComponentPlatforms(pfidWindows)]\n  TVendorBar = class(TCustomControl)\n  public\n    function Items: TArray<Integer>;\n    procedure Go;\n  end;\n'
                         '  [Weak]\n  TVendorMore = class(TComponent)\n  published\n    property Size: Integer read FSize write FSize default 3;\n  end;\n'
                         'implementation\nfunction TVendorBar.Items: TArray<Integer>;\nbegin\n  Result := [1, 2];\n  if Result = nil then Result := [3];\nend;\nprocedure TVendorBar.Go;\nbegin\n  NowhereAtAll;\nend;\nend.\n'})
    code, result = lumi('migrate', source('attribute', {
        'Attr.dpr': "program Attr; uses VendorBar; begin Halt(Length(TVendorBar.Create(nil).Items) + TVendorMore.Create(nil).Size); end."}), f'--lib={vendor}', '--adapters', f'--out={WORK / "attribute-out"}')
    check('migrate' in result and result['migrate']['standIns'] == 1, 'a stand-in: an attribute before a class', result)
    code, result = lumi('build', WORK / 'attribute-out')
    check(code == 0, 'a stand-in: an attribute before a class, the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'attribute-out').rglob('Attr.exe'))], timeout=30).returncode == 3, 'a stand-in: an attribute before a class, it runs')


# boxes for numbers: the kind, the decimals and the value come along; another maker's takes decimals too
@side_by_side
def number_checks():
    code, result = lumi('migrate', source('number', {
        'Number.dpr': "program Number; uses Forms, Main in 'Main.pas' {MainForm}; begin Application.Initialize; Application.CreateForm(TMainForm, MainForm); Halt(MainForm.Tell); end.",
        'Main.dfm': form('MainForm', '  object Amount: TNumberBox\n    Left = 8\n    Top = 8\n    Width = 121\n    Height = 23\n    Decimal = 3\n    Mode = nbmFloat\n'
                                     '    MaxValue = 1000.500000000000000000\n    TabOrder = 0\n    Value = 12.250000000000000000\n  end\n'
                                     '  object Price: TShopCurrencyEdit\n    Left = 8\n    Top = 40\n    Width = 121\n    Height = 23\n    TabOrder = 1\n  end\n'),
        'Main.pas': 'unit Main; interface uses Forms, Classes, Controls, StdCtrls, NumberBox; type TMainForm = class(TForm) Amount: TNumberBox; Price: TShopCurrencyEdit; public function Tell: Integer; end; '
                    'var MainForm: TMainForm; implementation {$R *.dfm}\nfunction TMainForm.Tell: Integer; var Was: Double; begin Was := Amount.Value; Amount.ValueInt := 7; '
                    'Result := Round(Was * 4) + Amount.ValueInt; Amount.Value := Was + 1.5; if Amount.ValueFloat <> 13.75 then Result := 1; end; end.'}),
        '--adapters', f'--out={WORK / "number-out"}')
    made = (WORK / 'number-out' / 'Main.form').read_text('utf-8-sig')
    check('Amount: TNumberEdit {' in made and 'NumberKind = nkFloat' in made and 'MaxValue = "1000.5"' in made and 'MinValue = "0"' in made and 'ValueText = "12.25"' in made, 'a number box: its kind and its values', made)
    check('NumberKind = nkCurrency' in made and result['migrate']['todo'] == 0, "a number box: another maker's box for amounts", made)
    code, result = lumi('build', WORK / 'number-out')
    check(code == 0, 'a number box: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'number-out').rglob('Number.exe'))], timeout=30).returncode == 56, 'a number box: the code reads and writes its value')


# a stand-in has the collections its constructor made, with items that can be added, reached and taken out
@side_by_side
def collection_checks():
    vendor = source('collection-lib', {
        'VendorColumns.pas': 'unit VendorColumns;\ninterface\nuses Classes, Controls;\ntype\n'
                             '  TVendorColumn = class(TCollectionItem)\n  published\n    property Width: Integer read FWidth write FWidth;\n  end;\n'
                             '  TVendorColumns = class(TCollection)\n  private\n    FOwner: TComponent;\n    function GetItem(Index: Integer): TVendorColumn;\n  public\n    constructor Create(AOwner: TComponent);\n'
                             '    function Add: TVendorColumn;\n    function Insert(Index: Integer): TVendorColumn;\n    property Items[Index: Integer]: TVendorColumn read GetItem; default;\n  end;\n'
                             '  TVendorRows = class(TOwnedCollection)\n  public\n    constructor Create(AOwner: TPersistent);\n  end;\n'
                             '  TVendorTable = class(TCustomControl)\n  private\n    FColumns: TVendorColumns;\n    FRows: TVendorRows;\n    procedure SetColumns(const Value: TVendorColumns);\n  public\n    constructor Create(AOwner: TComponent); override;\n'
                             '    property Rows: TVendorRows read FRows;\n  published\n    property Columns: TVendorColumns read FColumns write SetColumns;\n  end;\n'
                             'implementation\nconstructor TVendorColumns.Create(AOwner: TComponent);\nbegin\n  inherited Create(TVendorColumn);\n  FOwner := AOwner;\nend;\n'
                             'function TVendorColumns.GetItem(Index: Integer): TVendorColumn;\nbegin\n  Result := TVendorColumn(inherited Items[Index]);\nend;\n'
                             'function TVendorColumns.Add: TVendorColumn;\nbegin\n  Result := TVendorColumn(inherited Add);\nend;\n'
                             'function TVendorColumns.Insert(Index: Integer): TVendorColumn;\nbegin\n  Result := TVendorColumn(inherited Insert(Index));\nend;\n'
                             'constructor TVendorRows.Create(AOwner: TPersistent);\nbegin\n  inherited Create(AOwner, TVendorColumn);\nend;\n'
                             'constructor TVendorTable.Create(AOwner: TComponent);\nbegin\n  inherited;\n  FColumns := TVendorColumns.Create(Self);\n  FRows := TVendorRows.Create(Self);\n  NowhereAtAll;\nend;\n'
                             'procedure TVendorTable.SetColumns(const Value: TVendorColumns);\nbegin\n  FColumns.Assign(Value);\nend;\nend.\n'})
    code, result = lumi('migrate', source('collection', {
        'Collect.dpr': 'program Collect; uses VendorColumns; var Table: TVendorTable; begin Table := TVendorTable.Create(nil); Table.Columns.Clear; Table.Columns.Add.Width := 30; '
                       'Table.Columns.Insert(0).Width := 5; Table.Columns.Add; Table.Columns.Delete(2); Table.Rows.Add; '
                       'Halt(Table.Columns[1].Width + Table.Columns[0].Width + Table.Columns.Count + Table.Rows.Count * 100 + Ord(Table.Rows.Owner = Table)); end.'}),
        f'--lib={vendor}', '--adapters', f'--out={WORK / "collection-out"}')
    check('migrate' in result and result['migrate']['standIns'] == 1, 'a stand-in with collections: it is one', result)
    code, result = lumi('build', WORK / 'collection-out')
    check(code == 0, 'a stand-in with collections: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'collection-out').rglob('Collect.exe'))], timeout=30).returncode == 138, 'a stand-in with collections: the items are there')


# two units that use each other, each with a line to change: the compiler tells the errors of both when it is asked for one
@side_by_side
def circle_checks():
    def half(name, other, result):
        return (f'unit {name};\ninterface\nuses Windows, Classes, Controls, StdCtrls;\ntype\n  T{name} = class(TCustomLabel)\n  public\n    procedure Ink(DC: HDC);\n    function Value: Integer;\n  end;\n'
                f'implementation\nuses {other};\nprocedure T{name}.Ink(DC: HDC);\nbegin\n  SetBkMode(DC, TRANSPARENT);\nend;\n'
                f'function T{name}.Value: Integer;\nbegin\n  Result := {result};\n  if T{other}.ClassName = \'\' then\n    Result := 0;\nend;\nend.\n')
    vendor = source('circle-lib', {'VendorSun.pas': half('VendorSun', 'VendorMoon', 20), 'VendorMoon.pas': half('VendorMoon', 'VendorSun', 13)})
    code, result = lumi('migrate', source('circle', {
        'Circle.dpr': "program Circle; uses VendorSun, VendorMoon; begin Halt(TVendorSun.Create(nil).Value + TVendorMoon.Create(nil).Value); end."}), f'--lib={vendor}', '--adapters', f'--out={WORK / "circle-out"}')
    check(result['migrate']['standIns'] == 0, 'units of a library that use each other: their own code', result)
    code, result = lumi('build', WORK / 'circle-out')
    check(code == 0, 'units of a library that use each other: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'circle-out').rglob('Circle.exe'))], timeout=30).returncode == 33, 'units of a library that use each other: it runs')


# a unit that does not compile takes the one along that it is compiled with: that one has its own code again afterwards
@side_by_side
def blamed_checks():
    vendor = source('blamed-lib', {
        'VendorLeaf.pas': 'unit VendorLeaf;\ninterface\nuses Classes;\ntype\n  TVendorLeaf = class(TComponent)\n  public\n    function Value: Integer;\n  end;\n'
                          "implementation\nuses VendorRoot;\nfunction TVendorLeaf.Value: Integer;\nbegin\n  Result := 7;\n  if TVendorRoot.ClassName = '' then\n    Result := 0;\nend;\nend.\n",
        'VendorRoot.pas': 'unit VendorRoot;\ninterface\nuses Classes, VendorLeaf;\ntype\n  TVendorRoot = class(TVendorLeaf)\n  public\n    procedure Go;\n  end;\n'
                          'implementation\nprocedure TVendorRoot.Go;\nbegin\n  NowhereAtAll;\nend;\nend.\n'})
    code, result = lumi('migrate', source('blamed', {
        'Blamed.dpr': 'program Blamed; uses VendorLeaf, VendorRoot; begin Halt(TVendorLeaf.Create(nil).Value + TVendorRoot.Create(nil).Value); end.'}), f'--lib={vendor}', '--adapters', f'--out={WORK / "blamed-out"}')
    check(result['migrate']['standIns'] == 1, "a unit compiled with one that does not compile: only that one is a stand-in", result)
    code, result = lumi('build', WORK / 'blamed-out')
    check(code == 0, 'a unit compiled with one that does not compile: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'blamed-out').rglob('Blamed.exe'))], timeout=30).returncode == 14, 'a unit compiled with one that does not compile: it runs its own code')


# what Delphi has and lumi leaves out on purpose, in a unit of a library: a style hook, csSimple; and a field by its name here
@side_by_side
def left_out_checks():
    vendor = source('left-out-lib', {
        'VendorHook.pas': 'unit VendorHook;\ninterface\nuses Windows, ActiveX, Messages, Classes, Graphics, Controls, StdCtrls, Themes;\ntype\n  TVendorCombo = class(TCustomComboBox)\n  private\n    class constructor Create;\n'
                          '  public\n    function Value: Integer;\n  end;\n  TVendorHook = class(TEditStyleHook)\n  strict protected\n    procedure PaintNC(Canvas: TCanvas); override;\n  public\n    constructor Create(AControl: TWinControl); override;\n  end;\n'
                          'implementation\nclass constructor TVendorCombo.Create;\nbegin\n  TCustomStyleEngine.RegisterStyleHook(TVendorCombo, TVendorHook);\nend;\n'
                          'constructor TVendorHook.Create(AControl: TWinControl);\nbegin\n  inherited;\nend;\nprocedure TVendorHook.PaintNC(Canvas: TCanvas);\nbegin\n  if StyleServices.Enabled then\n  begin\n    case 1 of\n      1: Canvas.Refresh;\n    end;\n  end;\nend;\n'
                          'function TVendorCombo.Value: Integer;\nvar\n  Medium: TStgMedium;\nbegin\n  Medium.unkForRelease := nil;\n  Result := 1;\n  if (Style <> csSimple) and (Medium.unkForRelease = nil) then\n    Result := 9;\n  if Style = csSimple then\n    Result := 2;\nend;\nend.\n'})
    code, result = lumi('migrate', source('left-out', {
        'LeftOut.dpr': 'program LeftOut; uses VendorHook; begin Halt(TVendorCombo.Create(nil).Value); end.'}), f'--lib={vendor}', '--adapters', f'--out={WORK / "left-out-out"}')
    check(result['migrate']['standIns'] == 0, 'left out on purpose: a style hook, csSimple; the unit has its own code', result)
    text = (WORK / 'left-out-out' / 'lib' / 'VendorHook.pas').read_text(encoding='utf-8-sig')
    check('TVendorHook.' not in text and 'TVendorHook = ' not in text, 'left out on purpose: nothing of the hook stays', text)
    code, result = lumi('build', WORK / 'left-out-out')
    check(code == 0, 'left out on purpose: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'left-out-out').rglob('LeftOut.exe'))], timeout=30).returncode == 9, 'left out on purpose: it runs')


# a library whose include file knows Delphi up to one older than ours: what it has for the newest it knows, not for the
# oldest; and lines that only an older Delphi, or Delphi's own type data, would take
@side_by_side
def older_checks():
    vendor = source('older-lib', {
        'VendorKnows.inc': '{$IFDEF VER130}{$DEFINE KNOWN}{$ENDIF}\n{$IFDEF VER230}\n{$DEFINE KNOWN}\n{$DEFINE NEWEST}\n{$ENDIF}\n',
        'VendorOlder.pas': 'unit VendorOlder;\n{$I VendorKnows.inc}\ninterface\nuses SysUtils, TypInfo, Buttons;\ntype\n  TPair = class\n    FUp: TSpeedButton;\n  end;\n  TArrow = class(TSpeedButton)\n    function Look: Integer;\n  end;\n  TSpin = class\n    FPair: TPair;\n    procedure Even(Value: Boolean);\n  end;\n  TDays = set of (dyOne, dyTwo);\n  TVendorShape = class\n    procedure Put(A: Integer); virtual; abstract;\n  end;\n'
                           '  TVendorDot = class(TVendorShape)\n    Total: Integer;\n    procedure Put(A: Integer); override;\n  end;\n'
                           '{$IFNDEF KNOWN}\n  TOlder = class(TNowhere) end;\n{$ENDIF}\nfunction Known: Integer;\nimplementation\n'
                           'function TArrow.Look: Integer;\nconst\n  Flats: array[Boolean] of Integer = (0, 3);\nbegin\n  Result := 1 or Flats[flat];\nend;\nprocedure TSpin.Even(Value: Boolean);\nbegin\n  if Value then\n    FPair.FUp.Flat := Value;\n  FPair.FUp.Down := Value;\nend;\n'
                           'procedure TVendorDot.Put(A: Integer);\nbegin\n  inherited;\n  Total := A;\nend;\n'
                           'function BaseOf(Data: PTypeInfo): PTypeInfo;\nbegin\n  Result := GetTypeData(Data).CompType^;\nend;\n'
                           'procedure Drop(var Obj);\nbegin\n  SysUtils.FreeAndNil(Obj);\nend;\n'
                           'function Known: Integer;\nvar\n  Dot: TVendorDot;\nbegin\n  Dot := TVendorDot.Create;\n  Dot.Put(5);\n  Result := Dot.Total;\n  Drop(Dot);\n  if Dot = nil then\n    Result := Result + 10;\n'
                           '  if BaseOf(TypeInfo(TDays)).Kind = tkEnumeration then\n    Result := Result + 20;\n{$IFDEF NEWEST}\n  Result := Result + 40;\n{$ENDIF}\n{$IFDEF VER230}\n  Result := 1;\n{$ENDIF}\nend;\nend.\n'})
    code, result = lumi('migrate', source('older', {'Older.dpr': 'program Older; uses VendorOlder; begin Halt(Known); end.'}), f'--lib={vendor}', '--adapters', f'--out={WORK / "older-out"}')
    check(result['migrate']['standIns'] == 0, 'a library that knows an older Delphi: the unit has its own code', result)
    code, result = lumi('build', WORK / 'older-out')
    check(code == 0, 'a library that knows an older Delphi: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'older-out').rglob('Older.exe'))], timeout=30).returncode == 75, 'a library that knows an older Delphi: the newest it knows, within its file only')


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


# a socket library's TWSocket: DelphiWSocket stands for its units, also under a class of another library, and they stay away
@side_by_side
def sockets_checks():
    library = source('sockets-lib', {
        'OverbyteIcsTypes.pas': 'unit OverbyteIcsTypes; interface type TIcsThing = Integer; implementation end.',
        'OverbyteIcsWSocket.pas': 'unit OverbyteIcsWSocket; interface uses Classes, OverbyteIcsTypes; type TWSocket = class(TComponent) procedure Old; end; implementation procedure TWSocket.Old; begin asm nop end; end; end.',
        'Packets.pas': 'unit Packets; interface uses Classes, OverbyteIcsWSocket; type TPacketSocket = class(TWSocket) private FText: AnsiString; protected function TriggerDataAvailable(ErrCode: Word): Boolean; override; public property Text: AnsiString read FText; end; procedure Register;\n'
                       "implementation procedure Register; begin RegisterComponents('Own', [TPacketSocket]); end;\nfunction TPacketSocket.TriggerDataAvailable(ErrCode: Word): Boolean; begin FText := FText + ReceiveStrA; Result := True; end; end."})
    # its two ends in one program: the exit code counts what arrived
    code, result = lumi('migrate', source('sockets', {
        'Sockets.dpr': "program Sockets; uses Forms, Main in 'Main.pas' {Main}; begin Application.CreateForm(TMain, MainForm); Halt(MainForm.Value); end.",
        'Main.dfm': form('MainForm', "  object Listener: TWSocket\n    LineMode = False\n    Addr = '127.0.0.1'\n    Port = '0'\n    Proto = 'tcp'\n    LocalAddr = '0.0.0.0'\n    MultiThreaded = False\n    ComponentOptions = []\n    OnSessionAvailable = ListenerSessionAvailable\n    Left = 10\n    Top = 10\n  end\n"
                                     "  object Reader: TPacketSocket\n    Addr = '127.0.0.1'\n    Proto = 'tcp'\n    FlushTimeout = 60\n    ComponentOptions = [wsoTcpNoDelay]\n    Left = 50\n    Top = 10\n  end\n").replace(': TMainForm', ': TMain'),
        'Main.pas': 'unit Main; interface uses Windows, Classes, Controls, Forms, OverbyteIcsWSocket, OverbyteIcsWndControl, Packets; type TMain = class(TForm) Listener: TWSocket; Reader: TPacketSocket; procedure ListenerSessionAvailable(Sender: TObject; ErrCode: Word); private FOther: TWSocket; public function Value: Integer; end;\n'
                    'var MainForm: TMain; implementation {$R *.dfm}\n'
                    "procedure TMain.ListenerSessionAvailable(Sender: TObject; ErrCode: Word); begin FOther := TWSocket.Create(Self); FOther.HSocket := Listener.Accept; FOther.SendStr('seven77'); end;\n"
                    'function TMain.Value: Integer; var I: Integer; begin Listener.Listen; Reader.Port := Listener.GetXPort; Reader.Connect;\n'
                    '  for I := 1 to 500 do begin Application.ProcessMessages; if Length(Reader.Text) >= 7 then Break; Sleep(10); end;\n'
                    '  Result := Length(Reader.Text); if Reader.State = wsConnected then Inc(Result, 10); end; end.'}),
        f'--lib={library}', '--adapters', f'--out={WORK / "sockets-out"}')
    check(result['migrate']['todo'] == 0, "a socket library's TWSocket: nothing left to do", result)
    written = {path.name for path in (WORK / 'sockets-out').rglob('*.pas')}
    check('DelphiWSocket.pas' in written and 'Packets.pas' in written and not [name for name in written if name.startswith('Overbyte')], "a socket library's TWSocket: its own units stay away", sorted(written))
    code, result = lumi('build', WORK / 'sockets-out')
    check(code == 0, "a socket library's TWSocket: the project builds", result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'sockets-out').rglob('Sockets.exe'))], timeout=30).returncode == 17, "a socket library's TWSocket: two ends in one program talk")


# copies of units under names of their own, one in the project and one in a library: the table says what stands for them
@side_by_side
def renamed_units_checks():
    library = source('copies-lib', {
        'OwnSockets.pas': 'unit OwnSockets; interface uses Classes; type TWSocket = class(TComponent) procedure Old; end; implementation procedure TWSocket.Old; begin asm nop end; end; end.'})
    folder = source('copies', {
        'Copies.dpr': "program Copies; uses Forms, OwnMath in 'OwnMath.pas', Work in 'Work.pas'; begin Halt(Value); end.",
        'OwnMath.pas': 'unit OwnMath; interface function Max(A, B: Integer): Integer; implementation function Max(A, B: Integer): Integer; asm nop end; end.',
        'Work.pas': 'unit Work; interface type State_ = (stOne, stTwo); TSocketState = State_; function Value: Integer; implementation uses Classes, OwnSockets,OwnMath;\nfunction Value: Integer; var S: OwnSockets.TWSocket; begin S := TWSocket.Create(nil); if S.State = wsClosed then Result := OwnMath.Max(3, 7) else Result := 0; S.Free; end; end.'})
    table = WORK / 'copies.json'
    table.write_text(json.dumps({'units': {'OwnMath': 'System.Math', 'OwnSockets': 'DelphiWSocket'}}), 'utf-8')
    code, result = lumi('migrate', folder, f'--lib={library}', '--adapters', f'--table={table}', f'--out={WORK / "copies-out"}')
    check(result['migrate']['todo'] == 0, 'units under other names: nothing left to do', result)
    head = (WORK / 'copies-out' / 'Work.pas').read_text('utf-8-sig').split('implementation')[0]
    check('DelphiWSocket' not in head, 'units under other names: a type the unit has itself, by a second name, needs no other unit', head)
    written = {path.name for path in (WORK / 'copies-out').rglob('*.pas')}
    check(written == {'Work.pas', 'DelphiWSocket.pas'}, 'units under other names: the copies stay away', sorted(written))
    check(json.loads(table.read_text('utf-8-sig')).get('units', {}).get('OwnMath') == 'System.Math', 'units under other names: the table keeps them', table.read_text('utf-8-sig'))
    code, result = lumi('build', WORK / 'copies-out')
    check(code == 0, 'units under other names: the project builds', result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'copies-out').rglob('Copies.exe'))], timeout=30).returncode == 7, 'units under other names: it does its work')


# what Delphi reads: a $ without digits, an OLE argument named end; a clause of uses that is off; assembler of 32 bits
@side_by_side
def spelling_checks():
    library = source('spelling-lib', {
        'WideOnes.pas': 'unit WideOnes;\ninterface\nfunction Found: Integer;\nimplementation\n'
                        'function StrScanW(Str: PWideChar; Chr: widechar): PWideChar;\nasm\n PUSH EDI\n PUSH EAX\n MOV EDI, Str\n@@1: POP EDI\nend;\n\n'
                        'function StrPosW(Str, SubStr: PWideChar): PWideChar;\n// where SubStr begins\nasm\n PUSH EDI\n PUSH ESI\n@@1: POP EDI\nend;\n\n'
                        "function Found: Integer;\nvar\n  S: PWideChar;\nbegin\n  S := 'aababc';\n  Result := StrPosW(S, 'abc') - S;\n  Result := Result * 10 + (StrScanW(S, 'b') - S);\n"
                        "  if (StrPosW(S, 'abd') = nil) and (StrPosW(S, '') = nil) and (StrScanW(S, 'x') = nil) and (StrScanW(S, #0) - S = 6) then\n    Inc(Result, 100);\nend;\nend.\n"})
    code, result = lumi('migrate', source('spelling', {
        'Spelling.dpr': "program Spelling; uses Forms, Work in 'Work.pas'; begin Halt(Value); end.",
        'Work.pas': 'unit Work;\ninterface\nfunction Value: Integer;\nimplementation\n{$IFDEF NOBODYSAYSSO}\nuses\n  Nowhere;\n{$ENDIF}\nfunction Value: Integer;\nvar\n  V, R: Variant;\n  Box: TComboBoxStyle;\nbegin\n'
                    '  Box := csDropDownList;\n  Result := WideOnes.Found;\n  if Result and $*8000 = $7000 then\n    Result := 1;\n  if Box = csDropDown then\n    R := V.Range(start := 0, end := 0);\nend;\nend.\n'.replace('interface\nfunction', 'interface\nuses WideOnes, StdCtrls;\nfunction')}),
        f'--lib={library}', '--adapters', f'--out={WORK / "spelling-out"}')
    check(result['migrate']['todo'] == 0 and result['migrate']['standIns'] == 0, "Delphi's spelling: nothing left to do", result)
    check('$' in subjects(result, 'check'), "Delphi's spelling: a $ without digits is told", result)
    code, result = lumi('build', WORK / 'spelling-out')
    check(code == 0, "Delphi's spelling: the project builds", result['diagnostics'])
    if code == 0:
        check(subprocess.run([next((WORK / 'spelling-out').rglob('Spelling.exe'))], timeout=30).returncode == 132, "Delphi's spelling: the functions in Pascal find what they did")


# a case of its own (tools/common/migrate) that Migrate.Cases does not name is never asked, and nothing tells so; two with
# one order stop lumi as it starts
@side_by_side
def case_checks():
    folder = ROOT / 'tools' / 'common' / 'migrate'
    listed = (folder / 'Migrate.Cases.pas').read_text(encoding='utf-8')
    texts = {path.stem: path.read_text(encoding='utf-8') for path in folder.glob('Migrate.*.pas')}
    cases = {name for name, text in texts.items() if re.search(r'^initialization\s+Register', text, re.M)}
    check(len(cases) >= 11, 'the cases: found', sorted(cases))
    check(not [name for name in cases if not re.search(re.escape(name) + r'[,;]', listed)], 'the cases: each is named in Migrate.Cases', sorted(cases))
    orders = [found for text in texts.values() for found in re.findall(r'^  (Register\w+\((?:\w+, )?\d+), \w+\.Create\)', text, re.M)]
    check(len(orders) == len(cases) and len(set(orders)) == len(orders), 'the cases: an order of its own for each', sorted(orders))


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


# a library without a source: Delphi writes down what it declares (interfaces, made by it from the sources in library), stand-ins
# of that; the values a form leaves out, a part of a control, a class with the name of one here
ASKED = SAMPLES / 'asked'


@side_by_side
def asked_checks():
    code, result = lumi('migrate', ASKED / 'app', f'--ask-delphi={WORK / "asked"}')
    program = (WORK / 'asked/AskDelphi.dpr').read_text('utf-8-sig')
    check(code == 0 and result['migrate']['asked'] == 2 and '  VendorBase,\n  VendorBox,\n  System.SysUtils' in program and '{DELPHI}' not in program and
          'idhttp' in program.lower(), 'asking Delphi: about the units without a source', (result, program[:1500]))
    reach = source('asked-reach', {
        'Reach.dpr': "program Reach; uses Forms, Main in 'Main.pas'; begin end.",
        'Main.pas': 'unit Main; interface uses {$IFDEF LINUX} Libc, {$ELSE} Windows, {$ENDIF} DBTables, idFTP, SHDocVw, Web.HTTPApp, SpeechLib_TLB, Near; implementation end.'})
    vendor = source('asked-vendor', {
        'Near.pas': 'unit Near; interface {$I Vendor.inc} uses {$IFDEF OLD} DsgnIntf {$ELSE} VendorNew {$ENDIF}, {$IFDEF CLX} QVendor {$ELSE} VendorFar {$ENDIF}; implementation end.',
        'Vendor.inc': '{$IF CompilerVersion < 15}{$DEFINE OLD}{$IFEND}{$IFDEF KYLIX}{$DEFINE CLX}{$ENDIF}',
        'Idle.pas': 'unit Idle; interface uses VendorIdle; implementation end.'})
    code, result = lumi('migrate', reach, f'--lib={vendor}', f'--ask-delphi={WORK / "asked-reach-out"}')
    asked = (WORK / 'asked-reach-out/AskDelphi.dpr').read_text('utf-8-sig')
    asked = asked[asked.index('{ the libraries of the project }'):asked.index('  System.SysUtils')].split()[7:]
    check(code == 0 and asked == ['VendorFar,', 'VendorNew,'], 'asking Delphi: only what the project comes to, as Delphi reads it', (result, asked))
    check(lumi('migrate', ASKED / 'app', f'--ask-delphi={WORK / "asked"}')[0] == 1, 'asking Delphi: never into a folder in use')
    code, result = lumi('migrate', ASKED / 'app', f'--lib={ASKED / "library"}', f'--ask-delphi={WORK / "asked-none"}')
    check(code == 0 and result['migrate']['asked'] == 0 and not (WORK / 'asked-none').exists(), 'asking Delphi: nothing, with the sources there', result)
    code, result = lumi('migrate', ASKED / 'app', f'--lib={ASKED / "interfaces"}', '--adapters', f'--out={WORK / "asked-out"}')
    told = result['migrate']
    check(told['standIns'] == 2 and told['loadable'] == 1 and subjects(result, 'todo') == {'VendorBase', 'VendorBox'}, 'without a source: stand-ins of what Delphi said', told)
    code, result = lumi('build', WORK / 'asked-out')
    check(code == 0, 'without a source: the project builds', result['diagnostics'])
    if code == 0:
        said = WORK / 'asked.txt'
        subprocess.run([next((WORK / 'asked-out').rglob('Shop.exe')), said], timeout=30)
        check(said.is_file() and said.read_text('utf-8-sig').split() == 'ask! 12 7 0 False 12.5 1 TPanel 12 True 9 thin'.split(),
              'without a source: its values, those the form leaves out as well', said.read_text('utf-8-sig') if said.is_file() else 'nothing said')


@side_by_side
def ask_program_checks():
    """the program itself, where there is a Delphi"""
    studios = sorted(Path('C:/Program Files (x86)/Embarcadero/Studio').glob('*/bin/dcc64.exe'))
    if not studios:
        print('[--] asking Delphi: no Delphi on this PC')
        return
    units = studios[-1].parents[1] / 'lib/win64/release'
    place = WORK / 'delphi'
    (place / 'dcu').mkdir(parents=True)
    code, result = lumi('migrate', ASKED / 'app', f'--ask-delphi={place / "ask"}')
    compiler = [studios[-1], '-Q', '-NSSystem;Vcl;Winapi']
    made = subprocess.run([*compiler, f'-U{units}', f'-NU{place / "dcu"}', 'VendorBase.pas', 'VendorBox.pas'], cwd=ASKED / 'library', capture_output=True, timeout=100)
    made = subprocess.run([*compiler, f'-U{units};{place / "dcu"}', f'-NU{place}', f'-E{place}', place / 'ask/AskDelphi.dpr'], cwd=place, capture_output=True, timeout=100)
    check(made.returncode == 0, 'asking Delphi: the program compiles', made.stdout)
    if made.returncode == 0:
        subprocess.run([place / 'AskDelphi.exe', ASKED / 'interfaces' if ('--accept' in sys.argv) else place / 'interfaces'], timeout=60)
        wrong = [item.name for item in (ASKED / 'interfaces').glob('*.pas') if not ('--accept' in sys.argv) and
                 (place / 'interfaces' / item.name).read_text('utf-8-sig') != item.read_text('utf-8-sig')]
        check(not wrong and (('--accept' in sys.argv) or len(list((place / 'interfaces').iterdir())) == 2), 'asking Delphi: what the units declare, and no other', wrong)


# 9. a library with its source: what compiles comes along, of the rest the declarations; what nobody uses stays
code, result = library_run.result()
told = result.get('migrate', result)
check(told.get('library') == 7 and told.get('standIns') == 3, 'library: the units in use, three of them stand-ins', told)
check(any(note['subject'] == 'VendorPanels' and 'NowhereDraw' in note['text'] for note in told.get('notes', [])), 'library: why a unit is a stand-in', told.get('notes'))
check(not any('Nonsense' in note['subject'] + note['text'] for note in told.get('notes', [])), "library: nothing to do in a stand-in's form", told.get('notes'))
brought = WORK / 'library-out' / 'lib'
check(sorted(item.name.lower() for item in brought.iterdir() if item.is_file()) == ['packed.obj', 'vendorages.pas', 'vendorask.form', 'vendorask.pas', 'vendorlinked.pas', 'vendorlost.pas', 'vendormath.pas', 'vendorold.pas', 'vendorpanels.pas', 'vendortwice.pas'], 'library: only what is used',
      list(brought.glob('*')))
check('procedure &Lock' in (brought / 'VendorMath.pas').read_text('utf-8-sig'), 'library: a unit that compiles is itself', (brought / 'VendorMath.pas').read_text('utf-8-sig'))
panels = (brought / 'VendorPanels.pas').read_text('utf-8-sig')
check('NowhereDraw' not in panels and 'property Depth: Integer' in panels, 'library: a stand-in has the declarations', panels)
code, result = lumi('build', WORK / 'library-out')
check(code == 0, 'library: the project builds with it', result['diagnostics'])
if code == 0:
    ran = subprocess.run([next((WORK / 'library-out').rglob('LibraryApp.exe'))], timeout=30)
    check(ran.returncode == 197, 'library: the code runs, its form is loaded, a stand-in keeps its values', ran.returncode)

code, result = second_run.result()
check(subjects(result, 'todo') == {'$I vendor.inc'} and subjects(result, 'check') == {'$I own.inc', '$I factor.inc'},
      "units: a library's include file is told, the project's go along", result['migrate']['notes'])
shared = (WORK / 'second-out' / 'Shared.pas').read_text('utf-8')
check('// 두 배' in shared and '{ migrate: $I vendor.inc }' in shared and '{$I own.inc}' in shared, 'units: a code page, include files', shared)
for name, answer in (('One', 2), ('Two', 4)):
    code, result = lumi('build', WORK / 'second-out' / name)
    check(code == 0 and subprocess.run([next((WORK / 'second-out' / name).rglob(name + '.exe'))], timeout=30).returncode == answer,
          f'units: two programs of one folder, {name}', result['diagnostics'])

# 9. what is refused
before = made
code, result = lumi('migrate', text, f'--out={WORK / "text-out"}')
check(code == 1 and (WORK / 'text-out' / 'Order.form').read_text('utf-8') == before, 'a folder with files in it is left alone')
code, result = refused_run.result()
check(code == 1 and '--out' in result['diagnostics'][0]['message'], 'no --out: says so')
code, result = broken_run.result()
check(code == 3 and result['migrate']['read'] == 1 and result['diagnostics'][0]['code'] == 'LUMI0095' and
      'line 3' in result['diagnostics'][0]['message'], 'a cut file is told, the others are done', result)
check(len(list(broken.iterdir())) == 2 and not list(Path(tempfile.gettempdir()).glob('lumi-migrate-*')), '--check leaves nothing')

# 10. the rules: every class and property they lead to exists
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

# 11. the palette: each of Delphi's components has an answer, a class a person takes is there, and the help shows the table
listed = subprocess.run([str(BIN / 'lumi.exe'), 'migrate', '--list'], capture_output=True, timeout=60).stdout.decode('utf-8').replace('\r\n', '\n')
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
check(built == 0 and (made / 'out' / 'Orders.fpl').exists(), "package: it builds, its form with the library's controls loads", build_output)
order_form = (made / 'OrderMain.form').read_text('utf-8-sig')
check('Edge = 5' in order_form and 'Letters.Charset = 129' in order_form and 'PasswordChar = 42' in order_form and
      not re.search('Marks|Values|OnTabChange|MultiLine', order_form),
      'package: the form has what the classes have', order_form)
stamp = order_form[order_form.index('Stamp: TVendorImage'):order_form.index('Photo:')]
check(all(text in stamp for text in ('Align = alRight', 'Stretch = true', 'OnClick = PagesChange', 'PictureOver = file("OrderMain.Stamp.PictureOver.bmp")')) and
      (made / 'OrderMain.Stamp.PictureOver.bmp').read_bytes() == red_point,
      "package: a control that comes from Delphi's keeps its properties, whatever else has the name", stamp)
check('VendorNote_1: TVendorNote' in (made / 'OrderMain.pas').read_text('utf-8-sig'), 'package: a component without a name gets a field')

for section in sections:
    section.result()
print('MIGRATE OK' if not failures else f'MIGRATE FAIL {len(failures)}')
sys.exit(1 if failures else 0)
