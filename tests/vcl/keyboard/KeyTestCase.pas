{ A form with a default and a cancel button, and keys posted to it: through the application's loop, the form and its
  dialog keys, to the control with the focus. Each test runs on a desktop of its own. }
unit KeyTestCase;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testutils,
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.Timers,
  Vcl.PopupControl,
  Vcl.Forms;
{$ENDREGION}

type
  TKeyTestCase = class(TTestCase)
  private
    FTimer: TTimer;
    FSteps: TArray<string>;
    FStep: Integer;
    procedure NextStep(Sender: TObject);
  protected
    Form: TCustomForm;
    { made before the fields: they are asked for Enter and Esc first, as in many forms }
    Ok, Cancel: TButton;
    Oks, Cancels, Changes: Integer;
    { what OK found, when a test asks }
    WhenOk: TProc;
    WhenLast: TProc;
    procedure CountOk(Sender: TObject);
    procedure CountCancel(Sender: TObject);
    procedure CountChange(Sender: TObject);
    procedure Place(AControl: TCustomControl; ARow: Integer; AParent: TWinControl = nil);
    { a key pressed and let go; ARepeats: how often it repeats while it is held }
    procedure Press(AKey: Word; ARepeats: Integer = 0);
    { held down, not let go }
    procedure Hold(AKey: Word; ARepeats: Integer);
    procedure LetGo(AKey: Word);
    { characters, each with its key where it is a digit }
    procedure Say(const AText: string);
    procedure Pump;
    { Shift or Control for the keys that follow: this thread's own key state, nothing is typed anywhere }
    procedure HoldKey(AKey: Word; ADown: Boolean);
    // keys one at a time from a timer, for what runs a loop of its own while it is open (a list, a calendar):
    // 'le{DOWN}{TAB}', '{SHIFT+TAB}', '{ALT+N}'. ABeforeLast is called before the last one
    procedure Drive(const AKeys: string; const ABeforeLast: TProc = nil);
    procedure SetUp; override;
    procedure TearDown; override;
    procedure RunBare; override;
  end;

implementation

const
  { lParam: once, and "it was down before" }
  FIRST_DOWN = 1;
  HELD_DOWN = 1 or (1 shl 30);
  KEY_UP = LPARAM(1) or (LPARAM(1) shl 30) or (LPARAM(1) shl 31);

procedure TKeyTestCase.RunBare;
begin
  var Names := '';
  var Methods := TStringList.Create;
  try
    GetMethodList(ClassType, Methods);
    for var I := 0 to Methods.Count - 1 do
      Names := Names + (if Names = '' then '' else ',') + Methods[I];
  finally
    Methods.Free;
  end;
  if not RanOnOwnDesktop(Self, Names) then
    inherited RunBare;
end;

procedure TKeyTestCase.SetUp;
begin
  Application.Unattended := True;
  Form := TForm.CreateNew(nil);
  Form.SetBounds(0, 0, 500, 400);
  Oks := 0;
  Cancels := 0;
  Changes := 0;
  WhenOk := nil;
  Ok := TButton.Create(Form);
  Ok.Default := True;
  Ok.OnClick := CountOk;
  Place(Ok, 9);
  Cancel := TButton.Create(Form);
  Cancel.Cancel := True;
  Cancel.OnClick := CountCancel;
  Place(Cancel, 10);
end;

procedure TKeyTestCase.TearDown;
begin
  FreeAndNil(Form);
end;

procedure TKeyTestCase.CountOk(Sender: TObject);
begin
  Inc(Oks);
  if Assigned(WhenOk) then
    WhenOk();
end;

procedure TKeyTestCase.CountCancel(Sender: TObject);
begin
  Inc(Cancels);
end;

procedure TKeyTestCase.CountChange(Sender: TObject);
begin
  Inc(Changes);
end;

procedure TKeyTestCase.Place(AControl: TCustomControl; ARow: Integer; AParent: TWinControl);
begin
  AControl.Parent := if Assigned(AParent) then AParent else Form;
  AControl.SetBounds(10, 10 + ARow * 32, 200, 28);
end;

procedure TKeyTestCase.Pump;
begin
  Application.ProcessMessages;
end;

procedure TKeyTestCase.Drive(const AKeys: string; const ABeforeLast: TProc);
begin
  FSteps := nil;
  var I := 1;
  while I <= Length(AKeys) do
  begin
    var Ends := I;
    if AKeys[I] = '{' then
      Ends := Pos('}', AKeys, I);
    FSteps := FSteps + [Copy(AKeys, I, Ends - I + 1)];
    I := Ends + 1;
  end;
  FStep := 0;
  WhenLast := ABeforeLast;
  FTimer := TTimer.Create(nil);
  try
    FTimer.Interval := 30;
    FTimer.OnTimer := NextStep;
    FTimer.Enabled := True;
    while FTimer.Enabled do
    begin
      Pump;
      Sleep(5);
    end;
  finally
    FreeAndNil(FTimer);
    WhenLast := nil;
    HoldKey(VK_SHIFT, False);
    HoldKey(VK_CONTROL, False);
    HoldKey(VK_MENU, False);
  end;
  AssertFalse('what was open is closed by the keys', FStep >= 100);
end;

procedure TKeyTestCase.HoldKey(AKey: Word; ADown: Boolean);
begin
  var State: TKeyboardState;
  GetKeyboardState(State);
  State[AKey] := if ADown then $80 else 0;
  SetKeyboardState(State);
end;

procedure TKeyTestCase.NextStep(Sender: TObject);
const
  NAMES: array[0..13] of string = ('TAB', 'SHIFT+TAB', 'ENTER', 'ESC', 'UP', 'DOWN', 'LEFT', 'RIGHT', 'F4', 'CTRL+ENTER',
    'SHIFT+RIGHT', 'T', 'F2', 'CTRL+TAB');
  CODES: array[0..13] of Word = (VK_TAB, VK_TAB, VK_RETURN, VK_ESCAPE, VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT, VK_F4, VK_RETURN,
    VK_RIGHT, Ord('T'), VK_F2, VK_TAB);
begin
  Inc(FStep);
  if FStep > Length(FSteps) then
  begin
    { a few beats for what was posted, then until everything is closed }
    if (FStep > Length(FSteps) + 3) and (not HasActivePopupControl or (FStep >= 100)) then
    begin
      FTimer.Enabled := False;
      CloseUnrelatedPopups(nil);
    end;
    Exit;
  end;
  if (FStep = Length(FSteps)) and Assigned(WhenLast) then
    WhenLast();
  var Target := GetFocus;
  if Target = 0 then
    Target := Form.Handle;
  var Step := FSteps[FStep - 1];
  if Step[1] <> '{' then
  begin
    PostMessage(Target, WM_CHAR, Ord(Step[1]), FIRST_DOWN);
    Exit;
  end;
  Step := Copy(Step, 2, Length(Step) - 2);
  if (Step = 'ALT+DOWN') or (Step = 'ALT+F4') then
  begin
    { Windows closes the active window; an unattended form has given that up }
    if GetActiveWindow = 0 then
      SetActiveWindow(Form.Handle);
    PostMessage(Target, WM_SYSKEYDOWN, if Step = 'ALT+F4' then VK_F4 else VK_DOWN, FIRST_DOWN or (1 shl 29));
    HoldKey(VK_MENU, True);
    Exit;
  end;
  HoldKey(VK_MENU, False);
  if Pos('ALT+', Step) = 1 then
  begin
    PostMessage(Target, WM_SYSCHAR, Ord(Step[5]), FIRST_DOWN);
    Exit;
  end;
  HoldKey(VK_SHIFT, Pos('SHIFT+', Step) = 1);
  HoldKey(VK_CONTROL, Pos('CTRL+', Step) = 1);
  for var I := 0 to High(NAMES) do
    if NAMES[I] = Step then
    begin
      PostMessage(Target, WM_KEYDOWN, CODES[I], FIRST_DOWN);
      if CODES[I] = VK_RETURN then
        PostMessage(Target, WM_CHAR, 13, FIRST_DOWN);
    end;
end;

procedure TKeyTestCase.Hold(AKey: Word; ARepeats: Integer);
begin
  PostMessage(Form.Handle, WM_KEYDOWN, AKey, FIRST_DOWN);
  Pump;
  for var I := 1 to ARepeats do
  begin
    PostMessage(Form.Handle, WM_KEYDOWN, AKey, HELD_DOWN);
    Pump;
  end;
end;

procedure TKeyTestCase.LetGo(AKey: Word);
begin
  PostMessage(Form.Handle, WM_KEYUP, AKey, KEY_UP);
  Pump;
end;

procedure TKeyTestCase.Press(AKey: Word; ARepeats: Integer);
begin
  Hold(AKey, ARepeats);
  LetGo(AKey);
end;

procedure TKeyTestCase.Say(const AText: string);
begin
  for var Letter in AText do
    if CharInSet(Letter, ['0'..'9']) then
      Press(Ord(Letter))
    else
    begin
      PostMessage(Form.Handle, WM_CHAR, Ord(Letter), FIRST_DOWN);
      Pump;
    end;
end;

end.
