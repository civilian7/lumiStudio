/// <summary>TCheckBox.Toggle as Delphi's (every press goes through it), and the border of a converted grid.</summary>
unit SmallNamesTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Data.DB,
  Data.JsonDataSet,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.CheckControls,
  Vcl.DataControls,
  Vcl.ActnList,
  DelphiGrid;
{$ENDREGION}

type
  { as converted code derives: Toggle overridden, and called at the press }
  TWatchedBox = class(TCheckBox)
  protected
    procedure Toggle; override;
  public
    Toggled: Integer;
    IsShut, IsOwnState: Boolean;
  end;

  TPressBox = class(TCheckBox)
  private
    procedure WMLButtonDown(var Message: TWMLButtonDown); message WM_LBUTTONDOWN;
  end;

  TPlainGrid = class(TStringGrid)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TSmallNamesTests = class(TTestCase)
  private
    FForm: TForm;
    FClicks: Integer;
    FStateAtClick: TCheckBoxState;
    procedure Clicked(Sender: TObject);
    procedure Executed(Sender: TObject);
    procedure Place(AControl: TControl);
    procedure Press(AControl: TWinControl);
    procedure PressSpace(AControl: TWinControl);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Toggle_GoesDelphisWay;
    procedure Toggle_IsWhatEveryPressCalls;
    procedure Toggle_ThatDoesNothingKeepsTheBox;
    procedure Toggle_ThatSetsTheStateIsAClick;
    procedure Toggle_AtThePressClicksOnce;
    procedure Toggle_ExecutesTheAction;
    procedure DbCheckBox_EditsTheRecordOnEveryWay;
    procedure RadioButton_ClicksWhenItIsChosen;
    procedure GridBorder_IsSeenUnlessNone;
    procedure GridBorder_StaysWithOtherOptions;
    procedure GridBorder_IsInTheForm;
  end;

implementation

procedure TWatchedBox.Toggle;
begin
  Inc(Toggled);
  if IsShut then
    Exit;
  if IsOwnState then
    State := cbGrayed
  else
    inherited;
end;

procedure TPressBox.WMLButtonDown(var Message: TWMLButtonDown);
begin
  Toggle;
end;

constructor TPlainGrid.Create(AOwner: TComponent);
begin
  inherited;
  BorderStyle := bsNone;
end;

{ TSmallNamesTests }

procedure TSmallNamesTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FClicks := 0;
end;

procedure TSmallNamesTests.TearDown;
begin
  FForm.Free;
end;

procedure TSmallNamesTests.Clicked(Sender: TObject);
begin
  Inc(FClicks);
  if Sender is TCustomCheckBox then
    FStateAtClick := TCustomCheckBox(Sender).State;
end;

procedure TSmallNamesTests.Executed(Sender: TObject);
begin
  Inc(FClicks);
end;

procedure TSmallNamesTests.Place(AControl: TControl);
begin
  AControl.SetBounds(10, 10, 120, 24);
  AControl.Parent := FForm;
  FForm.HandleNeeded;
end;

{ to the window, which the form's controls share: it finds the control at the point }
procedure TSmallNamesTests.Press(AControl: TWinControl);
begin
  FForm.Show;
  var Spot := FForm.ScreenToClient(AControl.ClientToScreen(Point(8, 8)));
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Spot.X, Spot.Y));
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLParam(Spot.X, Spot.Y));
end;

procedure TSmallNamesTests.PressSpace(AControl: TWinControl);
begin
  SendMessage(AControl.Handle, WM_KEYDOWN, VK_SPACE, 0);
  SendMessage(AControl.Handle, WM_KEYUP, VK_SPACE, 0);
end;

procedure TSmallNamesTests.Toggle_GoesDelphisWay;
begin
  var Box := TWatchedBox.Create(FForm);
  Place(Box);
  Box.OnClick := Clicked;

  Box.Toggle;
  Chk.IsTrue(Box.State = cbChecked, 'checked');
  Box.Toggle;
  Chk.IsTrue(Box.State = cbUnchecked, 'and not');

  Box.AllowGrayed := True;
  Box.Toggle;
  Chk.IsTrue(Box.State = cbGrayed, 'grayed comes first');
  Box.Toggle;
  Chk.IsTrue(Box.State = cbChecked, 'then checked');
  Box.Toggle;
  Chk.IsTrue(Box.State = cbUnchecked, 'then not');

  Box.AllowGrayed := False;
  Box.State := cbGrayed;
  Box.Toggle;
  Chk.IsTrue(Box.State = cbChecked, 'a grayed one set in code');
  Chk.AreEqual(6, FClicks, 'a click for each');
end;

procedure TSmallNamesTests.Toggle_IsWhatEveryPressCalls;
begin
  var Box := TWatchedBox.Create(FForm);
  Place(Box);
  Box.OnClick := Clicked;

  Press(Box);
  Chk.AreEqual(1, Box.Toggled, 'the mouse');
  Chk.IsTrue(FStateAtClick = cbChecked, 'OnClick sees the new state');
  PressSpace(Box);
  Chk.AreEqual(2, Box.Toggled, 'the space bar');
  Box.UIAToggle;
  Chk.AreEqual(3, Box.Toggled, 'a screen reader');
  Chk.AreEqual(3, FClicks, 'one click each');
  Chk.IsTrue(Box.Checked, 'three presses');

  Box.Enabled := False;
  Box.UIAToggle;
  Chk.AreEqual(3, Box.Toggled, 'not while it is disabled');
end;

procedure TSmallNamesTests.Toggle_ThatDoesNothingKeepsTheBox;
begin
  var Box := TWatchedBox.Create(FForm);
  Place(Box);
  Box.OnClick := Clicked;
  Box.IsShut := True;

  Press(Box);
  PressSpace(Box);
  Box.UIAToggle;
  Chk.AreEqual(3, Box.Toggled, 'asked');
  Chk.IsFalse(Box.Checked, 'not changed');
  Chk.AreEqual(0, FClicks, 'and no click');
end;

procedure TSmallNamesTests.Toggle_ThatSetsTheStateIsAClick;
begin
  var Box := TWatchedBox.Create(FForm);
  Place(Box);
  Box.OnClick := Clicked;
  Box.IsOwnState := True;

  Press(Box);
  Chk.IsTrue(Box.State = cbGrayed, 'its own state');
  Chk.AreEqual(1, FClicks, 'a click');
  Press(Box);
  Chk.AreEqual(1, FClicks, 'none when it stays');
end;

procedure TSmallNamesTests.Toggle_AtThePressClicksOnce;
begin
  var Box := TPressBox.Create(FForm);
  Place(Box);
  Box.OnClick := Clicked;

  Press(Box);
  Chk.IsTrue(Box.Checked, 'at the press');
  Chk.AreEqual(1, FClicks, 'not again when it is let go');
end;

procedure TSmallNamesTests.Toggle_ExecutesTheAction;
begin
  var Action := TAction.Create(FForm);
  Action.AutoCheck := True;
  Action.OnExecute := Executed;
  var Box := TWatchedBox.Create(FForm);
  Place(Box);
  Box.Action := Action;

  Press(Box);
  Chk.AreEqual(1, FClicks, 'executed once');
  Chk.IsTrue(Box.Checked and Action.Checked, 'both are checked');
  Box.Toggle;
  Chk.AreEqual(2, FClicks, 'from code too');
  Chk.IsFalse(Box.Checked or Action.Checked, 'neither is');
end;

procedure TSmallNamesTests.DbCheckBox_EditsTheRecordOnEveryWay;
begin
  var Rows := TJsonDataSet.Create(FForm);
  Rows.AttachJson('[{"IsPaid":false}]');
  Rows.Open;
  var Source := TDataSource.Create(FForm);
  Source.DataSet := Rows;
  var Box := TDbCheckBox.Create(FForm);
  Place(Box);
  Box.DataSource := Source;
  Box.DataField := 'IsPaid';
  Chk.IsFalse(Box.Checked, 'as the record is');

  Box.UIAToggle;
  Chk.IsTrue(Rows.State = dsEdit, 'a screen reader edits it');
  Rows.Post;
  Chk.IsTrue(Rows.FieldByName('IsPaid').AsBoolean, 'and it is stored');

  Press(Box);
  Chk.IsTrue(Rows.State = dsEdit, 'the mouse');
  Rows.Post;
  Chk.IsFalse(Rows.FieldByName('IsPaid').AsBoolean, 'stored');

  PressSpace(Box);
  Rows.Post;
  Chk.IsTrue(Rows.FieldByName('IsPaid').AsBoolean, 'the space bar');

  Source.AutoEdit := False;
  Press(Box);
  PressSpace(Box);
  Box.UIAToggle;
  Chk.IsTrue(Box.Checked, 'a record that may not be edited keeps the box');
  Chk.IsTrue(Rows.State = dsBrowse, 'and is not edited');
end;

procedure TSmallNamesTests.RadioButton_ClicksWhenItIsChosen;
begin
  var First := TRadioButton.Create(FForm);
  Place(First);
  var Second := TRadioButton.Create(FForm);
  Place(Second);
  Second.Top := 60;
  First.OnClick := Clicked;
  Second.OnClick := Clicked;

  Press(First);
  Chk.IsTrue(First.Checked, 'chosen');
  Chk.AreEqual(1, FClicks, 'a click');
  Press(First);
  Chk.AreEqual(1, FClicks, 'not when it is already');
  Second.UIASelectSelf;
  Chk.IsTrue(Second.Checked and not First.Checked, 'the other one');
  Chk.AreEqual(2, FClicks, 'its click only');
end;

{ how many of the 131 points of the window's last column that are measured are not the ground of the grid }
function EdgePoints(AGrid: TStringGrid): Integer;
begin
  Result := 0;
  var Shot := TBitmap.Create;
  try
    Shot.PixelFormat := pf32bit;
    Shot.SetSize(AGrid.Width, AGrid.Height);
    AGrid.PaintTo(Shot.Canvas, 0, 0);
    var Ground := Shot.Canvas.Pixels[AGrid.Width - 10, AGrid.Height - 10];
    for var I := 60 to AGrid.Height - 10 do
      if Shot.Canvas.Pixels[AGrid.Width - 1, I] <> Ground then
        Inc(Result);
  finally
    Shot.Free;
  end;
end;

procedure TSmallNamesTests.GridBorder_IsSeenUnlessNone;
begin
  var Bordered := TStringGrid.Create(FForm);
  Bordered.ColCount := 2;
  Bordered.RowCount := 2;
  Place(Bordered);
  Bordered.SetBounds(0, 0, 300, 200);
  Chk.IsTrue(Bordered.BorderStyle = bsSingle, 'Delphi''s default');
  Chk.AreEqual(131, EdgePoints(Bordered), 'a line down the edge');
  var CellBefore := Bordered.CellRect(1, 1);

  Bordered.BorderStyle := bsNone;
  Chk.AreEqual(0, EdgePoints(Bordered), 'no line');
  Chk.IsTrue(Bordered.CellRect(1, 1) = CellBefore, 'the cells stay');
  Bordered.BorderStyle := bsSingle;
  Chk.AreEqual(131, EdgePoints(Bordered), 'and again');

  var Plain := TPlainGrid.Create(FForm);
  Plain.ColCount := 2;
  Plain.RowCount := 2;
  Place(Plain);
  Plain.SetBounds(0, 0, 300, 200);
  Chk.AreEqual(0, EdgePoints(Plain), 'none from the constructor of a derived grid');
end;

procedure TSmallNamesTests.GridBorder_StaysWithOtherOptions;
begin
  var Plain := TPlainGrid.Create(FForm);
  Plain.ColCount := 2;
  Plain.RowCount := 2;
  Place(Plain);
  Plain.SetBounds(0, 0, 300, 200);
  Plain.Options := Plain.Options + [goEditing, goRowSelect];
  Plain.GridLineWidth := 0;
  Chk.AreEqual(0, EdgePoints(Plain), 'other options do not bring it back');

  Plain.BorderStyle := bsSingle;
  Chk.IsTrue(goRowSelect in Plain.Options, 'nor does it change them');
  Plain.Options := Plain.Options - [goRowSelect];
  Chk.AreEqual(131, EdgePoints(Plain), 'and they do not take it away');
end;

procedure TSmallNamesTests.GridBorder_IsInTheForm;
begin
  var Stream := TMemoryStream.Create;
  var Grid := TStringGrid.Create(nil);
  var Again := TStringGrid.Create(nil);
  try
    Grid.BorderStyle := bsNone;
    Stream.WriteComponent(Grid);
    Stream.Position := 0;
    Stream.ReadComponent(Again);
    Chk.IsTrue(Again.BorderStyle = bsNone, 'read back');
  finally
    Again.Free;
    Grid.Free;
    Stream.Free;
  end;
end;

initialization
  RegisterTest(TSmallNamesTests);

end.
