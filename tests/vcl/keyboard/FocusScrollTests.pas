{ The focus goes to a field that is scrolled out of a scroll box: by a key and by code the box follows it, by the mouse it
  stays where it is. }
unit FocusScrollTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ScrollControl,
  Vcl.ScrollBox,
  Vcl.FieldPanel,
  Vcl.PageControl,
  Vcl.Panel,
  Vcl.CheckControls,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Forms;
{$ENDREGION}

type
  TFocusScrollTests = class(TKeyTestCase)
  private
    FBox: TScrollBox;
    FEdits: array[0..9] of TEdit;
    procedure FillWithEdits;
    { in a field panel an input is in a box with its label }
    procedure FillWithFields(APanel: TFieldPanel);
    function  AddEdit(AParent: TWinControl; ALeft, ATop: Integer): TEdit;
    { where AControl is in the box, whatever it is in }
    function  PlaceIn(ABox: TWinControl; AControl: Vcl.WinControls.TControl): TRect;
    procedure IsSeen(ABox: TScrollControl; AControl: Vcl.WinControls.TControl; const AWhat: string);
    procedure Click(AControl: Vcl.WinControls.TControl);
    procedure FocusLast(Sender: TObject);
  protected
    procedure SetUp; override;
  published
    procedure Tab_FollowsBothWays;
    procedure Code_Follows;
    procedure Seen_StaysWhereItIs;
    procedure Press_LeavesTheField;
    procedure ButtonsCode_Follows;
    procedure PressOnTheBox_CodeFollows;
    procedure Arrows_FollowTheRadioButtons;
    procedure Group_IsShownWhole;
    procedure LargeGroup_ShowsTheField;
    procedure LargeField_ShowsItsTop;
    procedure Sideways_WithItsBar;
    procedure ReadOnly_Follows;
    procedure InATab_Follows;
    procedure Nested_BothFollow;
    procedure FieldPanel_Follows;
    procedure FieldPanel_PressLeavesTheField;
    procedure FieldPanelInTheBox_Follows;
    procedure Enter_FollowsWithKeyEntry;
    procedure BeforeItIsShown_FollowsThen;
  end;

implementation

type
  TFormAccess = class(TCustomForm);

procedure TFocusScrollTests.SetUp;
begin
  inherited;
  Ok.Free;
  Cancel.Free;
  FBox := TScrollBox.Create(Form);
  FBox.Parent := Form;
  FBox.SetBounds(20, 20, 300, 200);
end;

function TFocusScrollTests.AddEdit(AParent: TWinControl; ALeft, ATop: Integer): TEdit;
begin
  Result := TEdit.Create(Form);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, 150, 28);
end;

procedure TFocusScrollTests.FillWithEdits;
begin
  for var I := 0 to High(FEdits) do
    FEdits[I] := AddEdit(FBox, 10, 10 + I * 60);
  Form.Show;
  Pump;
end;

procedure TFocusScrollTests.FillWithFields(APanel: TFieldPanel);
begin
  APanel.ColumnCount := 1;
  for var I := 0 to High(FEdits) do
  begin
    var Field := TFieldBox.Create(Form);
    Field.Caption := IntToStr(I);
    Field.Parent := APanel;
    FEdits[I] := TEdit.Create(Form);
    FEdits[I].Parent := Field;
  end;
  Form.Show;
  Pump;
end;

function TFocusScrollTests.PlaceIn(ABox: TWinControl; AControl: Vcl.WinControls.TControl): TRect;
begin
  Result := Rect(0, 0, AControl.Width, AControl.Height);
  while AControl <> ABox do
  begin
    Result.Offset(AControl.Left, AControl.Top);
    AControl := AControl.Parent;
  end;
end;

procedure TFocusScrollTests.IsSeen(ABox: TScrollControl; AControl: Vcl.WinControls.TControl; const AWhat: string);
begin
  var Place := PlaceIn(ABox, AControl);
  Chk.IsTrue((Place.Top >= 0) and (Place.Bottom <= ABox.ClientHeight), Format('%s: %d to %d of %d', [AWhat, Place.Top,
    Place.Bottom, ABox.ClientHeight]));
end;

procedure TFocusScrollTests.Click(AControl: Vcl.WinControls.TControl);
begin
  var Place := PlaceIn(FBox, AControl);
  var Point := FBox.ClientToScreen(TPoint.Create(Place.Left + 8, Place.Top + 4));
  Winapi.Windows.ScreenToClient(Form.Handle, Point);
  var Where := MakeLong(Word(Point.X), Word(Point.Y));
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Where);
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, Where);
  Pump;
end;

procedure TFocusScrollTests.FocusLast(Sender: TObject);
begin
  FEdits[9].SetFocus;
end;

procedure TFocusScrollTests.Tab_FollowsBothWays;
begin
  FillWithEdits;
  FEdits[0].SetFocus;
  Chk.AreEqual(0, FBox.ScrollTop);
  for var I := 1 to High(FEdits) do
  begin
    Press(VK_TAB);
    Chk.IsTrue(FEdits[I].Focused, 'the next field');
    IsSeen(FBox, FEdits[I], 'field ' + IntToStr(I));
  end;
  Chk.IsTrue(FBox.ScrollTop > 0, 'scrolled');
  HoldKey(VK_SHIFT, True);
  try
    for var I := High(FEdits) - 1 downto 0 do
    begin
      Press(VK_TAB);
      IsSeen(FBox, FEdits[I], 'back at field ' + IntToStr(I));
    end;
  finally
    HoldKey(VK_SHIFT, False);
  end;
end;

procedure TFocusScrollTests.Code_Follows;
begin
  FillWithEdits;
  FEdits[9].SetFocus;
  IsSeen(FBox, FEdits[9], 'the last');
  Form.ActiveControl := FEdits[0];
  IsSeen(FBox, FEdits[0], 'the first');
end;

procedure TFocusScrollTests.Seen_StaysWhereItIs;
begin
  FillWithEdits;
  FBox.ScrollTop := 60;
  FEdits[2].SetFocus;
  Chk.AreEqual(60, FBox.ScrollTop);
end;

procedure TFocusScrollTests.Press_LeavesTheField;
begin
  FillWithEdits;
  { field 3 is at 190 to 218: its upper part is seen }
  Click(FEdits[3]);
  Chk.IsTrue(FEdits[3].Focused, 'it has the focus');
  Chk.AreEqual(0, FBox.ScrollTop);
end;

procedure TFocusScrollTests.ButtonsCode_Follows;
begin
  var Go := TButton.Create(Form);
  Go.Parent := FBox;
  Go.SetBounds(180, 10, 80, 28);
  Go.OnClick := FocusLast;
  FillWithEdits;
  Click(Go);
  Chk.IsTrue(FEdits[9].Focused, 'the code moved it');
  IsSeen(FBox, FEdits[9], 'the last');
end;

procedure TFocusScrollTests.PressOnTheBox_CodeFollows;
begin
  FBox.OnClick := FocusLast;
  FillWithEdits;
  var Point := FBox.ClientToScreen(TPoint.Create(250, 50));
  Winapi.Windows.ScreenToClient(Form.Handle, Point);
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLong(Word(Point.X), Word(Point.Y)));
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, MakeLong(Word(Point.X), Word(Point.Y)));
  Pump;
  Chk.IsTrue(FEdits[9].Focused, 'the code moved it');
  IsSeen(FBox, FEdits[9], 'the last');
end;

procedure TFocusScrollTests.Arrows_FollowTheRadioButtons;
begin
  var Radios: array[0..7] of TRadioButton;
  for var I := 0 to High(Radios) do
  begin
    Radios[I] := TRadioButton.Create(Form);
    Radios[I].Parent := FBox;
    Radios[I].SetBounds(10, 10 + I * 60, 150, 24);
  end;
  Radios[0].Checked := True;
  Form.Show;
  Pump;
  Radios[0].SetFocus;
  for var I := 1 to High(Radios) do
  begin
    Press(VK_DOWN);
    Chk.IsTrue(Radios[I].Focused, 'the next button');
    IsSeen(FBox, Radios[I], 'button ' + IntToStr(I));
  end;
end;

procedure TFocusScrollTests.Group_IsShownWhole;
begin
  var Panel := TPanel.Create(Form);
  Panel.Parent := FBox;
  Panel.SetBounds(10, 400, 240, 150);
  var Field := AddEdit(Panel, 10, 60);
  AddEdit(FBox, 10, 700);
  Form.Show;
  Pump;
  Field.SetFocus;
  IsSeen(FBox, Panel, 'from above');
  FBox.ScrollTop := FBox.MaxScrollTop;
  Form.ActiveControl := nil;
  Field.SetFocus;
  IsSeen(FBox, Panel, 'from below');
end;

procedure TFocusScrollTests.LargeGroup_ShowsTheField;
begin
  var Outer := TPanel.Create(Form);
  Outer.Parent := FBox;
  Outer.SetBounds(10, 10, 260, 900);
  var Inner := TPanel.Create(Form);
  Inner.Parent := Outer;
  Inner.SetBounds(10, 500, 220, 120);
  var InGroup := AddEdit(Inner, 10, 40);
  var Alone := AddEdit(Outer, 10, 800);
  Form.Show;
  Pump;
  InGroup.SetFocus;
  IsSeen(FBox, Inner, 'the group that fits');
  Alone.SetFocus;
  IsSeen(FBox, Alone, 'the field alone');
end;

procedure TFocusScrollTests.LargeField_ShowsItsTop;
begin
  AddEdit(FBox, 10, 10);
  var Text := TMemo.Create(Form);
  Text.Parent := FBox;
  Text.SetBounds(10, 300, 200, 500);
  Form.Show;
  Pump;
  Text.SetFocus;
  Chk.AreEqual(0, PlaceIn(FBox, Text).Top, 'from above');
  FBox.ScrollTop := FBox.MaxScrollTop;
  Form.ActiveControl := nil;
  Text.SetFocus;
  Chk.AreEqual(0, PlaceIn(FBox, Text).Top, 'from below');
end;

procedure TFocusScrollTests.Sideways_WithItsBar;
begin
  AddEdit(FBox, 10, 10);
  var Far := AddEdit(FBox, 600, 300);
  Form.Show;
  Pump;
  Far.SetFocus;
  Chk.AreEqual(0, FBox.ScrollLeft, 'without a horizontal bar');
  Form.ActiveControl := nil;
  FBox.ScrollBarVisible := sbvBoth;
  Pump;
  Far.SetFocus;
  var Place := PlaceIn(FBox, Far);
  Chk.IsTrue((Place.Left >= 0) and (Place.Right <= FBox.ClientWidth), Format('%d to %d', [Place.Left, Place.Right]));
  IsSeen(FBox, Far, 'above the bar');
end;

procedure TFocusScrollTests.ReadOnly_Follows;
begin
  FillWithEdits;
  for var Edit in FEdits do
    Edit.ReadOnly := True;
  FEdits[0].SetFocus;
  for var I := 1 to High(FEdits) do
  begin
    Press(VK_TAB);
    Chk.IsTrue(FEdits[I].Focused, 'the next field');
    IsSeen(FBox, FEdits[I], 'field ' + IntToStr(I));
  end;
end;

procedure TFocusScrollTests.InATab_Follows;
begin
  { a page control in the box, and a box in a page }
  var Pages := TPageControl.Create(Form);
  Pages.Parent := FBox;
  Pages.SetBounds(10, 10, 260, 700);
  var Page := Pages.AddTab('One');
  var InPage := AddEdit(Page, 10, 550);
  FBox.BringToFront;
  Form.Show;
  Pump;
  InPage.SetFocus;
  IsSeen(FBox, InPage, 'in the page');

  var InnerBox := TScrollBox.Create(Form);
  InnerBox.Parent := Page;
  InnerBox.SetBounds(0, 0, 240, 150);
  var Deep := AddEdit(InnerBox, 10, 400);
  Pump;
  Deep.SetFocus;
  IsSeen(InnerBox, Deep, 'in its own box');
  IsSeen(FBox, Deep, 'in the outer box');
end;

procedure TFocusScrollTests.Nested_BothFollow;
begin
  var InnerBox := TScrollBox.Create(Form);
  InnerBox.Parent := FBox;
  InnerBox.SetBounds(10, 400, 260, 150);
  var Deep := AddEdit(InnerBox, 10, 500);
  AddEdit(FBox, 10, 900);
  Form.Show;
  Pump;
  Deep.SetFocus;
  IsSeen(InnerBox, Deep, 'in its own box');
  IsSeen(FBox, InnerBox, 'the inner box whole');

  { one that is larger than the view: the field in it }
  Form.ActiveControl := nil;
  InnerBox.Height := 450;
  FBox.ScrollTop := 0;
  InnerBox.ScrollTop := 0;
  Pump;
  Deep.SetFocus;
  IsSeen(InnerBox, Deep, 'in the large box');
  IsSeen(FBox, Deep, 'in the outer box');
end;

procedure TFocusScrollTests.FieldPanel_Follows;
begin
  var Panel := TFieldPanel.Create(Form);
  Panel.Parent := Form;
  Panel.AutoSize := False;
  Panel.SetBounds(20, 20, 300, 150);
  FBox.Visible := False;
  FillWithFields(Panel);
  FEdits[0].SetFocus;
  for var I := 1 to High(FEdits) do
  begin
    Press(VK_TAB);
    IsSeen(Panel, Form.ActiveControl, 'field ' + IntToStr(I));
  end;
end;

procedure TFocusScrollTests.FieldPanel_PressLeavesTheField;
begin
  var Panel := TFieldPanel.Create(Form);
  Panel.Parent := Form;
  FBox.Visible := False;
  Panel.AutoSize := False;
  Panel.SetBounds(20, 20, 300, 150);
  FillWithFields(Panel);
  { the fourth is seen in part }
  Panel.Height := PlaceIn(Panel, FEdits[3]).Top + 10;
  Pump;
  FEdits[0].SetFocus;
  Chk.AreEqual(0, Panel.ScrollTop);
  var Place := PlaceIn(Panel, FEdits[3]);
  Chk.IsTrue(Place.Bottom > Panel.ClientHeight, 'in part');
  var Where := MakeLong(Word(20 + Place.Left + 8), Word(20 + Place.Top + 4));
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Where);
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, Where);
  Pump;
  Chk.IsTrue(FEdits[3].Focused, 'it has the focus');
  Chk.AreEqual(0, Panel.ScrollTop, 'the mouse');
  FEdits[4].SetFocus;
  Chk.IsTrue(Panel.ScrollTop > 0, 'code');
end;

procedure TFocusScrollTests.FieldPanelInTheBox_Follows;
begin
  var Panel := TFieldPanel.Create(Form);
  Panel.Parent := FBox;
  Panel.SetBounds(0, 300, 280, 600);
  FillWithFields(Panel);
  FEdits[0].SetFocus;
  IsSeen(FBox, FEdits[0], 'the first');
  for var I := 1 to High(FEdits) do
  begin
    Press(VK_TAB);
    IsSeen(FBox, Form.ActiveControl, 'field ' + IntToStr(I));
  end;
end;

procedure TFocusScrollTests.Enter_FollowsWithKeyEntry;
begin
  FillWithEdits;
  TFormAccess(Form).KeyEntry := keOn;
  FEdits[0].SetFocus;
  for var I := 1 to High(FEdits) do
  begin
    Press(VK_RETURN);
    Chk.IsTrue(FEdits[I].Focused, 'the next field');
    IsSeen(FBox, FEdits[I], 'field ' + IntToStr(I));
  end;
end;

procedure TFocusScrollTests.BeforeItIsShown_FollowsThen;
begin
  for var I := 0 to High(FEdits) do
    FEdits[I] := AddEdit(FBox, 10, 10 + I * 60);
  Form.ActiveControl := FEdits[9];
  Form.Show;
  Pump;
  Chk.IsTrue(FEdits[9].Focused, 'it has the focus');
  IsSeen(FBox, FEdits[9], 'once it is shown');
end;

initialization
  RegisterTest(TFocusScrollTests);
end.
