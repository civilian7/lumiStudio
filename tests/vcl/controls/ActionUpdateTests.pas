{ The actions of a form's controls are updated while the application is idle, as Delphi's are: which controls are asked,
  and that an update may free them or raise. }
unit ActionUpdateTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ActnList,
  Vcl.Buttons,
  Vcl.Bar,
  Vcl.Panel,
  Vcl.Forms;
{$ENDREGION}

type
  TActionUpdateTests = class(TTestCase)
  private
    FForm: TForm;
    FButton: TButton;
    FAction: TAction;
    FAsked, FReported: Integer;
    FKeptIdle: TIdleEvent;
    FKeptException: TExceptionEvent;
    FIdled: Boolean;
    procedure Woken(Sender: TObject; var Done: Boolean);
    procedure Reported(Sender: TObject; E: Exception);
    procedure Idle;
    function NewButton(AParent: TWinControl; AAction: TBasicAction): TButton;
    procedure Ran(Sender: TObject);
    procedure Asked(Sender: TObject);
    procedure TurnOff(Sender: TObject);
    procedure FreeTheButton(Sender: TObject);
    procedure FreeTheForm(Sender: TObject);
    procedure Fail(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Button_FollowsOnUpdate;
    procedure NothingExecutes_DisabledAsOnAToolBar;
    procedure HiddenAndDisabled_AreNotAsked;
    procedure HiddenByItsAction_ComesBack;
    procedure Update_FreesItsButton;
    procedure Update_FreesItsForm;
    procedure Update_Raises_SaidOnceAndTheOthersGoOn;
    procedure ActionClient_WithoutAnAction;
    procedure Form_UpdateActionsOverridden;
    procedure FreedControl_HearsNoMoreOfItsAction;
    procedure FreedAction_LeavesTheControl;
    procedure ManyControls_AreQuick;
    procedure Freed_GivesBackTouchAndText;
  end;

implementation

type
  TSelfAsking = class(TCustomControl)
  public
    Count: Integer;
    constructor Create(AOwner: TComponent); override;
    procedure InitiateAction; override;
  end;

  TAskedForm = class(TForm)
  protected
    procedure UpdateActions; override;
  public
    Count: Integer;
  end;

  { nothing has asked it for its canvas }
  TTextControl = class(TCustomWinControl)
  public
    property WindowText;
    property Touch;
  end;

constructor TSelfAsking.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csActionClient];
end;

procedure TSelfAsking.InitiateAction;
begin
  inherited;
  Inc(Count);
end;

procedure TAskedForm.UpdateActions;
begin
  Inc(Count);
  { may free the form }
  inherited;
end;

procedure TActionUpdateTests.SetUp;
begin
  FAsked := 0;
  FReported := 0;
  FKeptIdle := Application.OnIdle;
  FKeptException := Application.OnException;
  Application.OnIdle := Woken;
  Application.OnException := Reported;
  FForm := TAskedForm.CreateNew(nil);
  FForm.ShowActivated := False;
  FForm.SetBounds(0, 0, 400, 300);
  FAction := TAction.Create(FForm);
  FAction.OnExecute := Ran;
  FButton := NewButton(FForm, FAction);
  FForm.Show;
end;

procedure TActionUpdateTests.TearDown;
begin
  FreeAndNil(FForm);
  Application.OnException := FKeptException;
  Application.OnIdle := FKeptIdle;
end;

{ the application waits for a message after the updates: one is there }
procedure TActionUpdateTests.Woken(Sender: TObject; var Done: Boolean);
begin
  FIdled := True;
  PostThreadMessage(GetCurrentThreadId, WM_NULL, 0, 0);
end;

procedure TActionUpdateTests.Reported(Sender: TObject; E: Exception);
begin
  Inc(FReported);
end;

{ the application's own loop until it has been idle }
procedure TActionUpdateTests.Idle;
begin
  FIdled := False;
  repeat
    Application.HandleMessage;
  until FIdled;
end;

function TActionUpdateTests.NewButton(AParent: TWinControl; AAction: TBasicAction): TButton;
begin
  Result := TButton.Create(FForm);
  Result.Parent := AParent;
  Result.Action := AAction;
end;

procedure TActionUpdateTests.Ran(Sender: TObject);
begin
end;

procedure TActionUpdateTests.Asked(Sender: TObject);
begin
  Inc(FAsked);
end;

procedure TActionUpdateTests.TurnOff(Sender: TObject);
begin
  Inc(FAsked);
  TAction(Sender).Enabled := False;
  TAction(Sender).Caption := 'Off';
end;

procedure TActionUpdateTests.FreeTheButton(Sender: TObject);
begin
  Inc(FAsked);
  FreeAndNil(FButton);
end;

procedure TActionUpdateTests.FreeTheForm(Sender: TObject);
begin
  Inc(FAsked);
  FreeAndNil(FForm);
end;

procedure TActionUpdateTests.Fail(Sender: TObject);
begin
  Inc(FAsked);
  raise EInvalidOperation.Create('no');
end;

procedure TActionUpdateTests.Button_FollowsOnUpdate;
begin
  FAction.OnUpdate := TurnOff;
  Chk.IsTrue(FButton.Enabled, 'before');
  Idle;
  Chk.IsFalse(FButton.Enabled, 'the button is off');
  Chk.AreEqual('Off', FButton.Caption, 'and has the caption');
end;

procedure TActionUpdateTests.NothingExecutes_DisabledAsOnAToolBar;
begin
  var Orphan := TAction.Create(FForm);
  var Bar := TToolBar.Create(FForm);
  Bar.Parent := FForm;
  var Item := TToolItem(Bar.Items.Add);
  Item.Action := Orphan;
  var Button := NewButton(FForm, Orphan);
  Idle;
  Chk.IsFalse(Button.Enabled, 'the button');
  Chk.IsFalse(Item.Enabled, 'the tool bar''s item: the same');
  Chk.IsTrue(FButton.Enabled, 'one that executes stays');
end;

procedure TActionUpdateTests.HiddenAndDisabled_AreNotAsked;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  FButton.Parent := Panel;
  FAction.OnUpdate := Asked;
  Panel.Visible := False;
  Idle;
  Chk.AreEqual(0, FAsked, 'on a hidden panel');
  Panel.Visible := True;
  FButton.Visible := False;
  Idle;
  Chk.AreEqual(0, FAsked, 'hidden itself');
  FButton.Visible := True;
  EnableWindow(FForm.Handle, False);
  Idle;
  Chk.AreEqual(0, FAsked, 'behind a modal dialog');
  EnableWindow(FForm.Handle, True);
  Idle;
  Chk.IsTrue(FAsked > 0, 'asked again');
  FForm.Hide;
  FAsked := 0;
  Idle;
  Chk.AreEqual(0, FAsked, 'the form hidden');
end;

procedure TActionUpdateTests.HiddenByItsAction_ComesBack;
begin
  FAction.Visible := False;
  Chk.IsFalse(FButton.Visible, 'hidden by the action');
  FAction.OnUpdate := Asked;
  Idle;
  Chk.IsTrue(FAsked > 0, 'asked all the same: only the update can show it');
end;

procedure TActionUpdateTests.Update_FreesItsButton;
begin
  var Other := TAction.Create(FForm);
  Other.OnUpdate := TurnOff;
  var Before := NewButton(FForm, Other);
  FAction.OnUpdate := FreeTheButton;
  Idle;
  Chk.IsTrue(FButton = nil, 'freed');
  Chk.IsFalse(Before.Enabled, 'the others asked');
  Chk.AreEqual(0, FReported, 'nothing raised');
end;

procedure TActionUpdateTests.Update_FreesItsForm;
begin
  NewButton(FForm, FAction);
  FAction.OnUpdate := FreeTheForm;
  Idle;
  Chk.IsTrue(FForm = nil, 'freed');
  Chk.AreEqual(1, FAsked, 'asked once');
  Idle;
  Chk.AreEqual(0, FReported, 'nothing raised');
end;

procedure TActionUpdateTests.Update_Raises_SaidOnceAndTheOthersGoOn;
begin
  var Other := TAction.Create(FForm);
  Other.OnUpdate := TurnOff;
  var Second := NewButton(FForm, FAction);
  var Last := NewButton(FForm, Other);
  FButton.BringToFront;
  FAction.OnUpdate := Fail;
  Idle;
  Idle;
  Idle;
  Chk.IsTrue(FAsked > 3, 'asked every time');
  Chk.AreEqual(1, FReported, 'said once, for all its buttons');
  Chk.IsFalse(Last.Enabled, 'the others asked');
  FAction.OnUpdate := Asked;
  Idle;
  FAction.OnUpdate := Fail;
  Idle;
  Chk.AreEqual(2, FReported, 'said again after it had worked');
  Second.Free;
end;

procedure TActionUpdateTests.ActionClient_WithoutAnAction;
begin
  var Control := TSelfAsking.Create(FForm);
  Control.Parent := FForm;
  Idle;
  Chk.IsTrue(Control.Count > 0, 'csActionClient is enough');
  FButton.Action := nil;
  Chk.IsFalse(csActionClient in FButton.ControlStyle, 'gone with the action');
end;

procedure TActionUpdateTests.Form_UpdateActionsOverridden;
begin
  Idle;
  Chk.IsTrue(TAskedForm(FForm).Count > 0, 'called on idle');
end;

procedure TActionUpdateTests.FreedControl_HearsNoMoreOfItsAction;
begin
  FreeAndNil(FButton);
  FAction.Caption := 'Later';
  FAction.Enabled := False;
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  NewButton(Panel, FAction);
  Panel.Free;
  FAction.Caption := 'Later still';
  Chk.AreEqual('Later still', FAction.Caption, 'no one left to tell');
end;

procedure TActionUpdateTests.FreedAction_LeavesTheControl;
begin
  FreeAndNil(FAction);
  Chk.IsTrue(FButton.Action = nil, 'no action');
  Chk.IsFalse(csActionClient in FButton.ControlStyle, 'not asked');
  Idle;
end;

procedure TActionUpdateTests.ManyControls_AreQuick;
begin
  for var I := 1 to 3000 do
  begin
    var Panel := TPanel.Create(FForm);
    Panel.Visible := False;
    Panel.Parent := FForm;
    if I mod 30 = 0 then
      Panel.Visible := True;
  end;
  for var I := 1 to 100 do
    NewButton(FForm, FAction);
  FAction.OnUpdate := Asked;
  var Watch := TStopwatch.StartNew;
  for var I := 1 to 100 do
    TAskedForm(FForm).UpdateActions;
  Chk.AreEqual(101 * 100, FAsked, 'each linked control');
  Chk.IsTrue(Watch.ElapsedMilliseconds < 500, Format('100 times in %d ms', [Watch.ElapsedMilliseconds]));
end;

procedure TActionUpdateTests.Freed_GivesBackTouchAndText;

  procedure Round;
  begin
    { enough of them: the heap's figure moves by a megabyte or so }
    for var I := 1 to 10000 do
    begin
      var Control := TTextControl.Create(nil);
      Control.WindowText := StrNew(PChar(StringOfChar('x', 200)));
      Chk.IsNotNull(Control.Touch, 'made when asked for');
      Control.Free;
    end;
  end;

begin
  Round;
  var Before := Int64(GetFPCHeapStatus.CurrHeapUsed);
  Round;
  Chk.IsTrue(Int64(GetFPCHeapStatus.CurrHeapUsed) - Before < 2 * 1024 * 1024, Format('%d bytes kept',
    [Int64(GetFPCHeapStatus.CurrHeapUsed) - Before]));
end;

initialization
  RegisterTest(TActionUpdateTests);

end.
