{ The focus going in and out of containers (OnEnter, OnExit, CM_ENTER, CM_EXIT: Delphi 13's order), what an OnExit may do,
  and the focus without TabStop. }
unit FocusEnterTests;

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
  Vcl.Base.Controls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.PageControl,
  Vcl.Panel,
  Vcl.Forms;
{$ENDREGION}

type
  TExitAction = (eaNone, eaTakeBack, eaRaise, eaMoveOn, eaHideOther, eaFreeOther, eaFreeSelf);

  { owned by a control or a form: asks for its window while that is being freed }
  TWindowAsker = class(TComponent)
  private
    FAsked: TComponent;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  TFocusEnterTests = class(TTestCase)
  private
    FForm: TForm;
    FOuter, FInner, FSide: TPanel;
    FFirst, FSecond, FDeep, FFar, FLoose: TEdit;
    FAction: TExitAction;
    FOther: TEdit;
    procedure Entered(ASender: TObject);
    procedure Left(ASender: TObject);
    function NewPanel(AParent: TWinControl; const AName: string): TPanel;
    function NewEdit(AParent: TWinControl; const AName: string): TEdit;
    function Heard: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Into_OutsideIn;
    procedure Out_InsideOut;
    procedure Inside_IsSilent;
    procedure ContainerItself_ToItsChild_AndBack;
    procedure Overrides_AreCalled;
    procedure OtherForm_IsSilent;
    procedure Exit_TakesItBack;
    procedure Exit_Raises_KeepsTheFocus;
    procedure Exit_MovesOn;
    procedure Exit_HidesTheTarget;
    procedure Exit_FreesTheTarget;
    procedure Exit_FreesItself;
    procedure Exit_FreesItself_LeavesNoWindow;
    procedure Entered_FreesItself;
    procedure Freed_MakesNoWindow;
    procedure Freed_WithTheFocus;
    procedure TakenOut_HasNoFocus;
    procedure TakenOutForAMoment_KeepsTheFocus;
    procedure TakenOut_IntoAnotherWindow;
    procedure ParentFreed_ItsChildHasNoFocus;
    procedure Cleared_LeavesAll;
    procedure NoTabStop_TakesTheFocus;
    procedure Hidden_HasNoFocus;
    procedure HiddenForm_KeepsItsFocus;
    procedure PageChange_FocusGoesAlong;
    procedure NoTabStop_IsLeftByTabAndClick;
    procedure MouseDown_MaySetFocus;
    procedure Label_TakesNone;
    { a letter typed then filled the stack (2026-12-27) }
    procedure FormItself_TakesTheKeys;
  end;

implementation

type
  TEnterPanel = class(TPanel)
  public
    Enters, Exits: Integer;
  protected
    procedure DoEnter; override;
    procedure DoExit; override;
  end;

  { the form with the focus: how often its handler and its events saw a key }
  TKeyForm = class(TForm)
  public
    Messages, Downs, Presses, Ups: Integer;
    Typed: string;
    procedure WMChar(var Message: TWMChar); message WM_CHAR;
    procedure Down(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Press(Sender: TObject; var Key: Char);
    procedure Up(Sender: TObject; var Key: Word; Shift: TShiftState);
  end;

  TClickedControl = class(TCustomControl)
  public
    Takes: Boolean;
  protected
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
  end;

var
  Log: string;

procedure TKeyForm.WMChar(var Message: TWMChar);
begin
  Inc(Messages);
  inherited;
end;

procedure TKeyForm.Down(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Inc(Downs);
end;

procedure TKeyForm.Press(Sender: TObject; var Key: Char);
begin
  Inc(Presses);
  Typed := Typed + Key;
end;

procedure TKeyForm.Up(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Inc(Ups);
end;

procedure TEnterPanel.DoEnter;
begin
  inherited;
  Inc(Enters);
end;

procedure TEnterPanel.DoExit;
begin
  inherited;
  Inc(Exits);
end;

procedure TClickedControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  if Takes then
    SetFocus;
  inherited;
end;

procedure TFocusEnterTests.FormItself_TakesTheKeys;
begin
  var Keys := TKeyForm.CreateNew(nil);
  try
    Keys.SetBounds(-3000, -3000, 200, 100);
    Keys.Visible := True;
    Keys.OnKeyDown := Keys.Down;
    Keys.OnKeyPress := Keys.Press;
    Keys.OnKeyUp := Keys.Up;
    Keys.SetFocus;
    Chk.IsTrue(Keys.FocusedControl = Keys, 'the form itself has the focus');
    SendMessage(Keys.Handle, WM_KEYDOWN, Ord('N'), 1);
    SendMessage(Keys.Handle, WM_CHAR, Ord('n'), 1);
    SendMessage(Keys.Handle, WM_CHAR, $AC00, 1);
    SendMessage(Keys.Handle, WM_KEYUP, Ord('N'), 1);
    Chk.AreEqual('n' + WideChar($AC00), Keys.Typed, 'each letter once');
    Chk.AreEqual(2, Keys.Messages, 'the form''s own handler, once each');
    Chk.AreEqual(1, Keys.Downs, 'OnKeyDown');
    Chk.AreEqual(1, Keys.Ups, 'OnKeyUp');
    SendMessage(Keys.Handle, WM_MOUSEWHEEL, WPARAM(120) shl 16, 0);
  finally
    Keys.Free;
  end;
end;

function TFocusEnterTests.NewPanel(AParent: TWinControl; const AName: string): TPanel;
begin
  Result := TEnterPanel.Create(FForm);
  Result.Name := AName;
  Result.Parent := AParent;
  Result.OnEnter := Entered;
  Result.OnExit := Left;
end;

function TFocusEnterTests.NewEdit(AParent: TWinControl; const AName: string): TEdit;
begin
  Result := TEdit.Create(FForm);
  Result.Name := AName;
  Result.Parent := AParent;
  Result.OnEnter := Entered;
  Result.OnExit := Left;
end;

procedure TFocusEnterTests.Entered(ASender: TObject);
begin
  Log := Log + '+' + TComponent(ASender).Name + ' ';
end;

procedure TFocusEnterTests.Left(ASender: TObject);
begin
  Log := Log + '-' + TComponent(ASender).Name + ' ';
  var Action := FAction;
  FAction := eaNone;
  case Action of
    eaTakeBack: TEdit(ASender).SetFocus;
    eaRaise: raise EConvertError.Create('not a value');
    eaMoveOn: FOther.SetFocus;
    eaHideOther: FOther.Visible := False;
    eaFreeOther: FreeAndNil(FOther);
    eaFreeSelf: ASender.Free;
  end;
end;

function TFocusEnterTests.Heard: string;
begin
  Result := Trim(Log);
  Log := '';
end;

procedure TFocusEnterTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 300, 200);
  FOuter := NewPanel(FForm, 'A');
  FInner := NewPanel(FOuter, 'B');
  FSide := NewPanel(FForm, 'D');
  FFirst := NewEdit(FOuter, 'E1');
  FSecond := NewEdit(FOuter, 'E2');
  FDeep := NewEdit(FInner, 'E3');
  FFar := NewEdit(FSide, 'E4');
  FLoose := NewEdit(FForm, 'E5');
  FForm.Show;
  FLoose.SetFocus;
  FAction := eaNone;
  Log := '';
end;

procedure TFocusEnterTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TFocusEnterTests.Into_OutsideIn;
begin
  FDeep.SetFocus;
  Chk.AreEqual('-E5 +A +B +E3', Heard);
end;

procedure TFocusEnterTests.Out_InsideOut;
begin
  FDeep.SetFocus;
  Heard;
  FFar.SetFocus;
  Chk.AreEqual('-E3 -B -A +D +E4', Heard);
end;

procedure TFocusEnterTests.Inside_IsSilent;
begin
  FFirst.SetFocus;
  Heard;
  FSecond.SetFocus;
  Chk.AreEqual('-E1 +E2', Heard);
  FDeep.SetFocus;
  Chk.AreEqual('-E2 +B +E3', Heard);
  FFirst.SetFocus;
  Chk.AreEqual('-E3 -B +E1', Heard);
end;

procedure TFocusEnterTests.ContainerItself_ToItsChild_AndBack;
begin
  FOuter.SetFocus;
  Chk.AreEqual('-E5 +A', Heard);
  FFirst.SetFocus;
  Chk.AreEqual('+E1', Heard);
  FOuter.SetFocus;
  Chk.AreEqual('-E1', Heard);
  Chk.IsTrue(FOuter.Focused, 'the panel has it');
  FFar.SetFocus;
  Chk.AreEqual('-A +D +E4', Heard);
end;

procedure TFocusEnterTests.Overrides_AreCalled;
begin
  { the form gave its first edit the focus as it was shown }
  TEnterPanel(FOuter).Enters := 0;
  TEnterPanel(FOuter).Exits := 0;
  FFirst.SetFocus;
  FSecond.SetFocus;
  Chk.AreEqual(1, TEnterPanel(FOuter).Enters);
  Chk.AreEqual(0, TEnterPanel(FOuter).Exits);
  FLoose.SetFocus;
  Chk.AreEqual(1, TEnterPanel(FOuter).Exits);
end;

{ another window becomes the active one and this one again: no one is left (Delphi's) }
procedure TFocusEnterTests.OtherForm_IsSilent;
begin
  FDeep.SetFocus;
  Heard;
  var Other := TForm.CreateNew(nil);
  try
    Other.Show;
    SendMessage(FForm.Handle, WM_ACTIVATE, WA_INACTIVE, 0);
    SendMessage(FForm.Handle, WM_ACTIVATE, WA_ACTIVE, 0);
    Chk.AreEqual('', Heard);
  finally
    Other.Free;
  end;
end;

procedure TFocusEnterTests.Exit_TakesItBack;
begin
  FDeep.SetFocus;
  Heard;
  FAction := eaTakeBack;
  FFar.SetFocus;
  Chk.AreEqual('-E3 +E3', Heard);
  Chk.IsTrue(FDeep.Focused);
end;

procedure TFocusEnterTests.Exit_Raises_KeepsTheFocus;
begin
  FDeep.SetFocus;
  Heard;
  FAction := eaRaise;
  var Raised := False;
  try
    FFar.SetFocus;
  except
    on EConvertError do
      Raised := True;
  end;
  Chk.IsTrue(Raised, 'the caller hears of it');
  Chk.AreEqual('-E3 +E3', Heard);
  Chk.IsTrue(FDeep.Focused, 'the focus stays');
  FFar.SetFocus;
  Chk.AreEqual('-E3 -B -A +D +E4', Heard, 'the next one goes');
end;

procedure TFocusEnterTests.Exit_MovesOn;
begin
  FDeep.SetFocus;
  Heard;
  FAction := eaMoveOn;
  FOther := FLoose;
  FFar.SetFocus;
  Chk.AreEqual('-E3 -B -A +E5', Heard);
  Chk.IsTrue(FLoose.Focused);
end;

procedure TFocusEnterTests.Exit_HidesTheTarget;
begin
  FDeep.SetFocus;
  Heard;
  FAction := eaHideOther;
  FOther := FFar;
  FFar.SetFocus;
  Chk.AreEqual('-E3 -B -A', Heard);
  Chk.IsFalse(FFar.Focused);
end;

procedure TFocusEnterTests.Exit_FreesTheTarget;
begin
  FDeep.SetFocus;
  Heard;
  FAction := eaFreeOther;
  FOther := FFar;
  FFar.SetFocus;
  Chk.AreEqual('-E3 -B -A', Heard);
  FFirst.SetFocus;
  Chk.AreEqual('+A +E1', Heard);
end;

procedure TFocusEnterTests.Exit_FreesItself;
begin
  FDeep.SetFocus;
  Heard;
  FAction := eaFreeSelf;
  FFar.SetFocus;
  Chk.AreEqual('-E3 -B -A +D +E4', Heard);
end;

{ the windows the controls and forms of this thread get their messages in }
function MessageWindows: Integer;

  function OfClass(const AName: UnicodeString): Integer;
  begin
    Result := 0;
    var Window := FindWindowExW(HWND_MESSAGE, 0, PWideChar(AName), nil);
    while Window <> 0 do
    begin
      if GetWindowThreadProcessId(Window, nil) = GetCurrentThreadId then
        Inc(Result);
      Window := FindWindowExW(HWND_MESSAGE, Window, PWideChar(AName), nil);
    end;
  end;

begin
  Result := OfClass('SC.ControlMessageWindow') + OfClass('SC.FormMessageWindow');
end;

function CountForm(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  { not the input method's: they come and go }
  var Name: array[0..63] of WideChar;
  if (GetClassNameW(AWindow, @Name[0], Length(Name)) > 0) and (Pos('IME', string(PWideChar(@Name[0]))) = 0) then
    Inc(PInteger(AParam)^);
  Result := True;
end;

function TopWindows: Integer;
begin
  Result := 0;
  EnumThreadWindows(GetCurrentThreadId, @CountForm, LPARAM(@Result));
end;

constructor TWindowAsker.Create(AOwner: TComponent);
begin
  inherited;
  FAsked := AOwner;
end;

destructor TWindowAsker.Destroy;
begin
  if FAsked is TForm then
  begin
    TForm(FAsked).HandleNeeded;
    TForm(FAsked).MessageHandle;
  end
  else
    TEdit(FAsked).HandleNeeded;
  inherited;
end;

{ the edit went on after its OnExit and made a window for itself, gone as it was: the next message to that window was an
  access violation (2026-12-28) }
procedure TFocusEnterTests.Exit_FreesItself_LeavesNoWindow;
begin
  FreeAndNil(FForm);
  var Before := MessageWindows;
  SetUp;
  FDeep.SetFocus;
  FAction := eaFreeSelf;
  FFar.SetFocus;
  FreeAndNil(FForm);
  Chk.AreEqual(Before, MessageWindows);
end;

procedure TFocusEnterTests.Entered_FreesItself;
begin
  FreeAndNil(FForm);
  var Before := MessageWindows;
  SetUp;
  FFar.OnEnter := Left;
  FLoose.OnExit := nil;
  FAction := eaFreeSelf;
  FFar.SetFocus;
  Chk.IsTrue(FForm.FocusedControl = nil, 'no one has the focus');
  FreeAndNil(FForm);
  Chk.AreEqual(Before, MessageWindows);
end;

procedure TFocusEnterTests.Freed_MakesNoWindow;
begin
  FreeAndNil(FForm);
  var Before := MessageWindows;
  var TopsBefore := TopWindows;
  var Form := TForm.CreateNew(nil);
  TWindowAsker.Create(Form);
  var Edit := TEdit.Create(Form);
  TWindowAsker.Create(Edit);
  Edit.Parent := Form;
  Form.Free;
  Chk.AreEqual(Before, MessageWindows, 'for messages');
  Chk.AreEqual(TopsBefore, TopWindows, 'of the form');
end;

{ the ones around it are left when the focus goes on }
procedure TFocusEnterTests.Freed_WithTheFocus;
begin
  FDeep.SetFocus;
  Heard;
  FreeAndNil(FDeep);
  FFar.SetFocus;
  Chk.AreEqual('-B -A +D +E4', Heard);
end;

{ out of the window with the focus in it: what is typed then does not go to a control nobody sees }
procedure TFocusEnterTests.TakenOut_HasNoFocus;
begin
  FDeep.SetFocus;
  Heard;
  FInner.Parent := nil;
  Chk.IsNull(FForm.ActiveControl, 'nothing has it');
  SendMessage(FForm.Handle, WM_CHAR, Ord('a'), 1);
  Chk.AreEqual('', FDeep.Text, 'nothing typed into it');
  FFar.SetFocus;
  Chk.AreEqual('-A +D +E4', Heard, 'no OnExit of what is out');
  FInner.Parent := FOuter;
  Chk.IsTrue(FFar.Focused, 'back: the focus stays where it went');
  FDeep.SetFocus;
  Chk.AreEqual('-E4 -D +A +B +E3', Heard);
end;

{ taken out and put back by a layout: it has the focus still, and no event tells of it }
procedure TFocusEnterTests.TakenOutForAMoment_KeepsTheFocus;
begin
  FDeep.SetFocus;
  Heard;
  FInner.Parent := nil;
  FInner.Parent := FOuter;
  Chk.IsTrue(FDeep.Focused);
  Chk.AreEqual('', Heard);
  SendMessage(FForm.Handle, WM_CHAR, Ord('a'), 1);
  Chk.AreEqual('a', FDeep.Text);
  FFar.SetFocus;
  Chk.AreEqual('-E3 -B -A +D +E4', Heard);
end;

procedure TFocusEnterTests.TakenOut_IntoAnotherWindow;
begin
  var Other := TForm.CreateNew(nil);
  try
    Other.SetBounds(0, 0, 200, 100);
    Other.Show;
    FDeep.SetFocus;
    Heard;
    FInner.Parent := nil;
    FInner.Parent := Other;
    Chk.IsNull(FForm.ActiveControl, 'not the old window''s any more');
    FreeAndNil(FDeep);
    FFar.SetFocus;
    Chk.AreEqual('-A +D +E4', Heard);
  finally
    Other.Free;
  end;
end;

{ the edit is the form's, not the panel's: it lives on without a parent }
procedure TFocusEnterTests.ParentFreed_ItsChildHasNoFocus;
begin
  FDeep.SetFocus;
  Heard;
  FreeAndNil(FInner);
  Chk.IsNull(FForm.ActiveControl);
  SendMessage(FForm.Handle, WM_CHAR, Ord('a'), 1);
  Chk.AreEqual('', FDeep.Text);
  FFar.SetFocus;
  Chk.AreEqual('-A +D +E4', Heard);
end;

procedure TFocusEnterTests.Cleared_LeavesAll;
begin
  FDeep.SetFocus;
  Heard;
  FForm.ActiveControl := nil;
  Chk.AreEqual('-E3 -B -A', Heard);
end;

procedure TFocusEnterTests.NoTabStop_TakesTheFocus;
begin
  FFirst.TabStop := False;
  Chk.IsTrue(FFirst.CanFocus, 'CanFocus');
  Chk.IsTrue(FSide.CanFocus, 'a panel');
  FFirst.SetFocus;
  Chk.IsTrue(FFirst.Focused, 'SetFocus');
  FFirst.Enabled := False;
  Chk.IsFalse(FFirst.CanFocus, 'disabled');
  FOuter.Visible := False;
  Chk.IsFalse(FSecond.CanFocus, 'in a hidden one');
end;

procedure TFocusEnterTests.Hidden_HasNoFocus;
begin
  FFirst.SetFocus;
  FFirst.Visible := False;
  Chk.IsTrue(FForm.ActiveControl = nil, 'itself hidden');
  FDeep.SetFocus;
  Heard;
  FOuter.Visible := False;
  Chk.IsTrue(FForm.ActiveControl = nil, 'what it is in hidden');
  Chk.AreEqual('-E3 -B -A', Heard);
  FFar.SetFocus;
  FOuter.Visible := True;
  FOuter.Visible := False;
  Chk.IsTrue(FFar.Focused, 'another one hidden');
end;

procedure TFocusEnterTests.HiddenForm_KeepsItsFocus;
begin
  FDeep.SetFocus;
  FForm.Hide;
  FForm.Show;
  Chk.IsTrue(FDeep.Focused);
end;

procedure TFocusEnterTests.PageChange_FocusGoesAlong;
begin
  var Pages := TPageControl.Create(FForm);
  Pages.Parent := FForm;
  Pages.SetBounds(0, 0, 200, 150);
  var One := NewEdit(Pages.AddTab('One'), 'One');
  var Two := NewEdit(Pages.AddTab('Two'), 'Two');
  Pages.ActiveTabIndex := 0;
  One.SetFocus;
  Pages.ActiveTabIndex := 1;
  Chk.IsTrue(Two.Focused, 'to the page that came');
  FFar.SetFocus;
  Pages.ActiveTabIndex := 0;
  Chk.IsTrue(FFar.Focused, 'the focus was not in the pages');
end;

procedure TFocusEnterTests.NoTabStop_IsLeftByTabAndClick;
begin
  FFirst.TabStop := False;
  FSecond.TabStop := False;
  FDeep.SetFocus;
  for var I := 1 to 6 do
  begin
    Vcl.Base.Controls.TWinControl(FForm).FocusNext(False);
    Chk.IsFalse(FFirst.Focused or FSecond.Focused or FOuter.Focused, 'Tab');
  end;
  FFar.SetFocus;
  FSide.SetBounds(100, 100, 80, 40);
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLong(170, 135));
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLong(170, 135));
  Chk.IsFalse(FSide.Focused, 'a click on a panel');
end;

procedure TFocusEnterTests.MouseDown_MaySetFocus;
begin
  var Clicked := TClickedControl.Create(FForm);
  Clicked.Parent := FForm;
  Clicked.TabStop := False;
  Clicked.SetBounds(0, 0, 40, 40);
  Clicked.BringToFront;
  var Origin := Clicked.ClientToScreen(System.Types.Point(5, 5));
  Winapi.Windows.ScreenToClient(FForm.Handle, Origin);
  var Point := MakeLong(Origin.X, Origin.Y);
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Point);
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, Point);
  Chk.IsFalse(Clicked.Focused, 'by the click alone');
  Clicked.Takes := True;
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Point);
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, Point);
  Chk.IsTrue(Clicked.Focused, 'by its MouseDown');
end;

procedure TFocusEnterTests.Label_TakesNone;
begin
  var Drawn := TGraphicControl.Create(FForm);
  Drawn.Parent := FForm;
  Chk.IsFalse(Vcl.Base.Controls.TControl(Drawn).CanFocus);
end;

initialization
  RegisterTest(TFocusEnterTests);

end.
