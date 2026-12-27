{ DelphiGrid's cell editor, used as Delphi projects use theirs: a grid that makes its own in CreateEditor, one that
  reads InplaceEditor, and the keys that go through the grid. }
unit GridEditorTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.Forms,
  DelphiGrid;
{$ENDREGION}

type
  TOwnEditor = class(TInplaceEdit)
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure UpdateContents; override;
    procedure BoundsChanged; override;
  public
    Keys, Placed: Integer;
  end;

  TOwnGrid = class(TStringGrid)
  protected
    function CreateEditor: TInplaceEdit; override;
    function CanEditShow: Boolean; override;
    function CanEditModify: Boolean; override;
    function CanEditAcceptKey(Key: Char): Boolean; override;
    function GetEditLimit: Integer; override;
    procedure KeyPress(var Key: Char); override;
    procedure SetEditText(ACol, ARow: Longint; const Value: string); override;
  public
    Made, Limit: Integer;
    ShutCol: Integer;
    IsLocked, EnterMovesRight: Boolean;
    Told: string;
    function Editor: TInplaceEdit;
    procedure Close;
  end;

  TGridEditorTests = class(TTestCase)
  private
    FForm: TForm;
    FGrid: TOwnGrid;
    FButton: TButton;
    FKeys: string;
    procedure Press(AKey: Word);
    procedure TypeText(const AText: string);
    procedure Open(ACol, ARow: Integer);
    procedure GridKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure SwallowKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure AskWithPoints(Sender: TObject; ACol, ARow: Integer; var Value: string);
    procedure AskMask(Sender: TObject; ACol, ARow: Integer; var Value: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Editor_IsMadeOnceByCreateEditor;
    procedure Contents_AreTheGridsAndTheEditorsOwn;
    procedure Typed_IsStoredAndTold;
    procedure Untouched_LeavesTheCell;
    procedure Escape_LeavesTheCell;
    procedure Arrows_GoThroughTheGrid;
    procedure OnKeyDown_MaySwallowAnArrow;
    procedure OnKeyDown_OnceWhileNothingIsEdited;
    procedure Enter_ClosesOrDoesWhatTheGridSays;
    procedure CanEditShow_KeepsACellShut;
    procedure CanEditModify_KeepsTheText;
    procedure AcceptKey_AndLimit;
    procedure Mask_IsAskedFor;
    procedure CellSetWhileEdited_IsKept;
    procedure Focus_ElsewhereKeepsTheText;
    procedure Move_PlacesTheEditor;
    procedure FreedEditor_IsMadeAgain;
    procedure List_KeepsTheGridsOwnEditor;
    procedure EditText_WrittenIsTyped;
    procedure ScrollBars_AreShownAsAsked;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Grid;
{$ENDREGION}

{ ---- the project's editor and grid ---- }

procedure TOwnEditor.KeyDown(var Key: Word; Shift: TShiftState);
begin
  Inc(Keys);
  inherited;
end;

procedure TOwnEditor.KeyPress(var Key: Char);
begin
  if Key = 'q' then
    Key := 'Q';
  inherited;
end;

procedure TOwnEditor.UpdateContents;
begin
  inherited;
  if Text = 'long' then
    Text := 'from the editor';
end;

procedure TOwnEditor.BoundsChanged;
begin
  Inc(Placed);
  inherited;
end;

function TOwnGrid.CreateEditor: TInplaceEdit;
begin
  Inc(Made);
  Result := TOwnEditor.Create(Self);
end;

function TOwnGrid.CanEditShow: Boolean;
begin
  Result := inherited CanEditShow and (Col <> ShutCol);
end;

function TOwnGrid.CanEditModify: Boolean;
begin
  Result := inherited CanEditModify and not IsLocked;
end;

function TOwnGrid.CanEditAcceptKey(Key: Char): Boolean;
begin
  Result := inherited CanEditAcceptKey(Key) and (Key <> '#');
end;

function TOwnGrid.GetEditLimit: Integer;
begin
  Result := Limit;
end;

procedure TOwnGrid.KeyPress(var Key: Char);
begin
  if EnterMovesRight and EditorMode and (Key = #13) then
  begin
    Key := #0;
    EditorMode := False;
    Col := Col + 1;
    EditorMode := True;
  end;
  inherited;
end;

procedure TOwnGrid.SetEditText(ACol, ARow: Longint; const Value: string);
begin
  Told := Told + Format('%d,%d=%s;', [ACol, ARow, Value]);
  inherited;
end;

function TOwnGrid.Editor: TInplaceEdit;
begin
  Result := InplaceEditor;
end;

procedure TOwnGrid.Close;
begin
  HideEditor;
end;

{ ---- the tests ---- }

procedure TGridEditorTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 420, 300);
  FGrid := TOwnGrid.Create(FForm);
  FGrid.ShutCol := -1;
  FGrid.SetBounds(0, 0, 400, 200);
  FGrid.Parent := FForm;
  FGrid.Options := FGrid.Options + [goEditing];
  FGrid.ColCount := 5;
  FGrid.RowCount := 5;
  FGrid.Cells[1, 1] := 'tea';
  FButton := TButton.Create(FForm);
  FButton.SetBounds(0, 210, 80, 25);
  FButton.Parent := FForm;
  FForm.Show;
  FGrid.SetFocus;
  FKeys := '';
end;

procedure TGridEditorTests.TearDown;
begin
  FForm.Free;
end;

procedure TGridEditorTests.Open(ACol, ARow: Integer);
begin
  FGrid.Col := ACol;
  FGrid.Row := ARow;
  FGrid.EditorMode := True;
end;

{ to the editor's window, as the queue would bring them }
procedure TGridEditorTests.Press(AKey: Word);
begin
  SendMessage(FGrid.Editor.Handle, WM_KEYDOWN, AKey, 0);
end;

procedure TGridEditorTests.TypeText(const AText: string);
begin
  for var I := 1 to Length(AText) do
    SendMessage(FGrid.Editor.Handle, WM_CHAR, Ord(AText[I]), 0);
end;

procedure TGridEditorTests.GridKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  FKeys := FKeys + IntToStr(Key) + (if FGrid.EditorMode then 'e ' else ' ');
end;

procedure TGridEditorTests.SwallowKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Key := 0;
end;

procedure TGridEditorTests.AskWithPoints(Sender: TObject; ACol, ARow: Integer; var Value: string);
begin
  Value := Value + '...';
end;

procedure TGridEditorTests.AskMask(Sender: TObject; ACol, ARow: Integer; var Value: string);
begin
  if ACol = 2 then
    Value := '00.00;1;_';
end;

procedure TGridEditorTests.EditText_WrittenIsTyped;
begin
  Open(1, 1);
  FGrid.Editor.EditText := 'teapot';
  Chk.AreEqual('teapot', FGrid.Editor.EditText, 'the editor has it');
  Chk.AreEqual('tea', FGrid.Cells[1, 1], 'the cell not yet');
  FGrid.Close;
  Chk.AreEqual('teapot', FGrid.Cells[1, 1], 'the cell has it');
  Chk.AreEqual('1,1=teapot;', FGrid.Told, 'told once');
  Open(1, 1);
  FGrid.Editor.EditText := 'cup';
  Press(VK_ESCAPE);
  Chk.AreEqual('teapot', FGrid.Cells[1, 1], 'Esc drops it');
end;

procedure TGridEditorTests.ScrollBars_AreShownAsAsked;
begin
  Chk.IsTrue(FGrid.ScrollBars = ssBoth, 'both at first');
  for var Style in [ssNone, ssHorizontal, ssVertical, ssBoth] do
  begin
    FGrid.ScrollBars := Style;
    Chk.IsTrue(FGrid.ScrollBars = Style, 'as written');
    Chk.IsTrue((FGrid.VScrollBarStyle = blsNone) = (Style in [ssNone, ssHorizontal]), 'the vertical one');
    Chk.IsTrue((FGrid.HScrollBarStyle = blsNone) = (Style in [ssNone, ssVertical]), 'the horizontal one');
  end;
  FGrid.VScrollBarStyle := sbsAlways;
  FGrid.ScrollBars := ssVertical;
  Chk.IsTrue(FGrid.VScrollBarStyle = sbsAlways, 'a style of its own stays');
  Chk.AreEqual(127, MaxShortInt, 'Delphi''s constant');
end;

procedure TGridEditorTests.Editor_IsMadeOnceByCreateEditor;
begin
  Chk.IsTrue(FGrid.Editor = nil, 'none before a cell was edited');
  Open(1, 1);
  Chk.IsTrue(FGrid.EditorMode, 'edited');
  Chk.IsTrue(FGrid.Editor is TOwnEditor, 'the project''s class');
  Chk.IsTrue(FGrid.Editor.Visible, 'seen');
  Chk.IsTrue(FGrid.Editor.Focused, 'has the focus');
  FGrid.EditorMode := False;
  Chk.IsFalse(FGrid.Editor.Visible, 'closed');
  Chk.IsTrue(FGrid.Focused, 'the focus is the grid''s again');
  Open(2, 2);
  Chk.AreEqual(1, FGrid.Made, 'one editor');
end;

procedure TGridEditorTests.Contents_AreTheGridsAndTheEditorsOwn;
begin
  Open(1, 1);
  Chk.AreEqual('tea', FGrid.Editor.Text, 'the cell''s');
  Chk.AreEqual(0, FGrid.Editor.SelLength, 'EditorMode deselects');
  FGrid.Editor.SelectAll;
  Chk.AreEqual(3, FGrid.Editor.SelLength, 'SelectAll');
  FGrid.Close;
  FGrid.Cells[2, 2] := 'long';
  Open(2, 2);
  Chk.AreEqual('from the editor', FGrid.Editor.Text, 'UpdateContents was overridden');
  Chk.IsTrue(TOwnEditor(FGrid.Editor).Placed > 0, 'BoundsChanged');
end;

procedure TGridEditorTests.Typed_IsStoredAndTold;
begin
  Open(1, 1);
  TypeText('q1');
  Chk.AreEqual('teaQ1', FGrid.Editor.Text, 'the editor''s KeyPress saw the key');
  FGrid.Close;
  Chk.AreEqual('teaQ1', FGrid.Cells[1, 1], 'in the cell');
  Chk.AreEqual('1,1=teaQ1;', FGrid.Told, 'SetEditText, with Delphi''s row');
end;

procedure TGridEditorTests.Untouched_LeavesTheCell;
begin
  FGrid.OnGetEditText := AskWithPoints;
  Open(1, 1);
  Chk.AreEqual('tea...', FGrid.Editor.Text, 'the text the handler gives');
  Chk.AreEqual('tea', FGrid.Cells[1, 1], 'the cell is not touched by opening');
  FGrid.Close;
  Chk.AreEqual('tea', FGrid.Cells[1, 1], 'nor by closing');
  Chk.AreEqual('', FGrid.Told, 'nothing told');
end;

procedure TGridEditorTests.Escape_LeavesTheCell;
begin
  Open(1, 1);
  TypeText('x');
  Press(VK_ESCAPE);
  Chk.IsFalse(FGrid.EditorMode, 'closed');
  Chk.AreEqual('tea', FGrid.Cells[1, 1], 'as it was');
end;

procedure TGridEditorTests.Arrows_GoThroughTheGrid;
begin
  FGrid.OnKeyDown := GridKeyDown;
  Open(1, 1);
  TypeText('!');
  Press(VK_DOWN);
  Chk.AreEqual('40e', Trim(FKeys), 'OnKeyDown once, while the editor is open');
  Chk.AreEqual(1, TOwnEditor(FGrid.Editor).Keys, 'the editor''s KeyDown');
  Chk.AreEqual(2, FGrid.Row, 'a row down');
  Chk.AreEqual('tea!', FGrid.Cells[1, 1], 'kept');
  Open(1, 1);
  Press(VK_UP);
  Chk.AreEqual(1, FGrid.Row, 'not into the titles');
  Open(4, 1);
  Press(VK_TAB);
  Chk.AreEqual(1, FGrid.Col, 'Tab: the first cell');
  Chk.AreEqual(2, FGrid.Row, 'of the next row');
end;

procedure TGridEditorTests.OnKeyDown_MaySwallowAnArrow;
begin
  FGrid.OnKeyDown := SwallowKey;
  Open(1, 1);
  Press(VK_DOWN);
  Chk.IsTrue(FGrid.EditorMode, 'still edited');
  Chk.AreEqual(1, FGrid.Row, 'not moved');
end;

procedure TGridEditorTests.OnKeyDown_OnceWhileNothingIsEdited;
begin
  FGrid.OnKeyDown := GridKeyDown;
  FGrid.Row := 1;
  for var Key in [VK_RETURN, VK_DOWN, VK_F2] do
  begin
    FGrid.EditorMode := False;
    FKeys := '';
    SendMessage(FGrid.Handle, WM_KEYDOWN, Key, 0);
    Chk.AreEqual(IntToStr(Key), Trim(FKeys));
  end;
end;

procedure TGridEditorTests.Enter_ClosesOrDoesWhatTheGridSays;
begin
  Open(1, 1);
  TypeText('1'#13);
  Chk.IsFalse(FGrid.EditorMode, 'closed');
  Chk.AreEqual(1, FGrid.Row, 'on the same cell');
  Chk.AreEqual('tea1', FGrid.Cells[1, 1], 'kept');
  FGrid.EnterMovesRight := True;
  Open(1, 1);
  TypeText('2'#13);
  Chk.AreEqual('tea12', FGrid.Cells[1, 1], 'kept by the grid''s KeyPress');
  Chk.AreEqual(2, FGrid.Col, 'moved by it');
  Chk.IsTrue(FGrid.EditorMode, 'the next cell is open');
end;

procedure TGridEditorTests.CanEditShow_KeepsACellShut;
begin
  FGrid.ShutCol := 2;
  Open(2, 1);
  Chk.IsFalse(FGrid.EditorMode, 'shut');
  Open(1, 1);
  Chk.IsTrue(FGrid.EditorMode, 'another');
  FGrid.Close;
  FGrid.Options := FGrid.Options + [goRowSelect];
  Open(1, 1);
  Chk.IsFalse(FGrid.EditorMode, 'rows are selected: no editor, as in Delphi');
end;

procedure TGridEditorTests.CanEditModify_KeepsTheText;
begin
  FGrid.IsLocked := True;
  Open(1, 1);
  Chk.IsTrue(FGrid.EditorMode, 'open');
  TypeText('x'#8);
  FGrid.Editor.SelectAll;
  Press(VK_DELETE);
  FGrid.Editor.CutToClipboard;
  Chk.AreEqual('tea', FGrid.Editor.Text, 'not changed');
  FGrid.Close;
  FGrid.IsLocked := False;
  FGrid.Limit := -1;
  Open(1, 1);
  TypeText('x');
  Chk.AreEqual('tea', FGrid.Editor.Text, 'a limit of -1');
end;

procedure TGridEditorTests.AcceptKey_AndLimit;
begin
  FGrid.Limit := 5;
  Open(1, 1);
  TypeText('#1#23');
  Chk.AreEqual('tea12', FGrid.Editor.Text, 'no #, and five characters');
end;

procedure TGridEditorTests.Mask_IsAskedFor;
begin
  FGrid.OnGetEditMask := AskMask;
  Open(2, 1);
  Chk.AreEqual('00.00;1;_', FGrid.Editor.EditMask, 'the handler''s');
  FGrid.Close;
  Chk.AreEqual('', FGrid.Cells[2, 1], 'nothing typed: no characters of the mask');
  Open(2, 1);
  FGrid.Editor.SelStart := 0;
  TypeText('1231');
  FGrid.Close;
  Chk.AreEqual('12.31', FGrid.Cells[2, 1], 'typed');
  Open(1, 1);
  Chk.AreEqual('', FGrid.Editor.EditMask, 'another column has none');
  Chk.AreEqual('tea', FGrid.Editor.Text, 'its text');
end;

procedure TGridEditorTests.CellSetWhileEdited_IsKept;
begin
  Open(1, 1);
  FGrid.Cells[1, 1] := 'coffee';
  Chk.AreEqual('coffee', FGrid.Editor.Text, 'the editor has it');
  FGrid.Close;
  Chk.AreEqual('coffee', FGrid.Cells[1, 1], 'not written over');
  Open(1, 1);
  FGrid.Cells[1, 1] := 'milk';
  FGrid.Editor.Text := 'coffee';
  FGrid.Close;
  Chk.AreEqual('coffee', FGrid.Cells[1, 1], 'typed back to what it was first');
  Open(1, 1);
  FGrid.Cells[2, 1] := 'other';
  Chk.AreEqual('coffee', FGrid.Editor.Text, 'another cell');
end;

procedure TGridEditorTests.Focus_ElsewhereKeepsTheText;
begin
  Open(1, 1);
  TypeText('s');
  FButton.SetFocus;
  Chk.IsFalse(FGrid.EditorMode, 'closed');
  Chk.AreEqual('teas', FGrid.Cells[1, 1], 'kept');
  Chk.IsTrue(FButton.Focused, 'the focus stays there');
end;

procedure TGridEditorTests.Move_PlacesTheEditor;
begin
  Open(1, 1);
  var Place := Rect(20, 30, 120, 60);
  FGrid.Editor.Move(Place);
  Chk.IsTrue(FGrid.Editor.PosEqual(Place), 'there');
  Chk.IsTrue(FGrid.Editor.Visible, 'seen');
end;

procedure TGridEditorTests.FreedEditor_IsMadeAgain;
begin
  Open(1, 1);
  FGrid.Close;
  FGrid.Editor.Free;
  Chk.IsTrue(FGrid.Editor = nil, 'forgotten');
  Open(1, 1);
  Chk.AreEqual(2, FGrid.Made, 'another');
  { freed with the grid, open }
  FreeAndNil(FGrid);
end;

procedure TGridEditorTests.List_KeepsTheGridsOwnEditor;
begin
  FGrid.OnGetEditText := AskWithPoints;
  FGrid.Columns[1].EditorKind := ekSpin;
  FGrid.Cells[1, 1] := '7';
  Open(1, 1);
  Chk.IsTrue(FGrid.EditorMode, 'edited');
  Chk.IsTrue(FGrid.Editor = nil, 'not by a TInplaceEdit');
end;

initialization
  RegisterTest(TGridEditorTests);

end.
