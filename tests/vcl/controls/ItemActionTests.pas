{ The actions of items that are no controls (a ribbon's, a status bar's, an edit's buttons ...) are updated while the
  application is idle too: only what is shown is asked, and what was hidden is asked as it comes up. }
unit ItemActionTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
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
  Vcl.Ribbon,
  Vcl.Backstage,
  Vcl.StatusBar,
  Vcl.PageControl,
  Vcl.ButtonEdit,
  Vcl.TitleBarCtrls,
  Vcl.Forms;
{$ENDREGION}

type
  TItemActionTests = class(TTestCase)
  private
    FForm: TFramelessForm;
    FAction: TAction;
    FAsked, FReported, FRan: Integer;
    FKeptIdle: TIdleEvent;
    FKeptException: TExceptionEvent;
    FIdled: Boolean;
    FRibbon: TRibbon;
    FDropdown: TToolItem;
    procedure Woken(Sender: TObject; var Done: Boolean);
    procedure Reported(Sender: TObject; E: Exception);
    procedure Idle;
    function NewAction(AUpdate: TNotifyEvent): TAction;
    procedure NewRibbon;
    procedure Ran(Sender: TObject);
    procedure TurnOff(Sender: TObject);
    procedure Hide(Sender: TObject);
    procedure Fail(Sender: TObject);
    procedure FailItem(Sender: TObject);
    procedure ClearTheTabs(Sender: TObject);
    procedure FreeTheRibbon(Sender: TObject);
    procedure FreeTheForm(Sender: TObject);
    procedure ClearTheDropdown(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Ribbon_FollowsOnUpdate;
    procedure Ribbon_HiddenTabIsAskedWhenItComesUp;
    procedure Ribbon_MinimizedAsksNothing;
    procedure Ribbon_ItemItsActionHidComesBack;
    procedure Ribbon_QuickAccessHasTheAction;
    procedure Backstage_AsksWhileItIsOpen;
    procedure StatusPanel_TakesTheCaption;
    procedure StatusBar_SimplePanelAsksNothing;
    procedure PageControl_Tools;
    procedure ButtonEdit_Buttons;
    procedure TitleBar_Buttons;
    procedure HiddenHost_IsNotAsked;
    procedure Raises_SaidOnceAndTheOthersGoOn;
    procedure ToolBar_RaisesSaidOnceAndTheOthersGoOn;
    procedure ToolBar_ItemsOwnUpdateRaises;
    procedure Update_ClearsItsItems;
    procedure Update_FreesItsRibbon;
    procedure Update_FreesItsForm;
    procedure Dropdown_AsksAsItOpens;
    procedure FreedAction_IsNotAsked;
    procedure OwnCaption_StaysWhenTheActionTurnsOff;
  end;

implementation

procedure TItemActionTests.SetUp;
begin
  FAsked := 0;
  FReported := 0;
  FRan := 0;
  FKeptIdle := Application.OnIdle;
  FKeptException := Application.OnException;
  Application.OnIdle := Woken;
  Application.OnException := Reported;
  FForm := TFramelessForm.CreateNew(nil);
  FForm.ShowActivated := False;
  FForm.SetBounds(0, 0, 600, 400);
  FAction := NewAction(TurnOff);
  FForm.Show;
end;

procedure TItemActionTests.TearDown;
begin
  FreeAndNil(FForm);
  Application.OnException := FKeptException;
  Application.OnIdle := FKeptIdle;
end;

{ the application waits for a message after the updates: one is there }
procedure TItemActionTests.Woken(Sender: TObject; var Done: Boolean);
begin
  FIdled := True;
  PostThreadMessage(GetCurrentThreadId, WM_NULL, 0, 0);
end;

procedure TItemActionTests.Reported(Sender: TObject; E: Exception);
begin
  Inc(FReported);
end;

procedure TItemActionTests.Idle;
begin
  FIdled := False;
  repeat
    Application.HandleMessage;
  until FIdled;
end;

function TItemActionTests.NewAction(AUpdate: TNotifyEvent): TAction;
begin
  Result := TAction.Create(FForm);
  Result.Caption := 'Paste';
  Result.OnExecute := Ran;
  Result.OnUpdate := AUpdate;
end;

{ two tabs, a group in each }
procedure TItemActionTests.NewRibbon;
begin
  FRibbon := TRibbon.Create(FForm);
  FRibbon.Parent := FForm;
  FRibbon.Tabs.Add('Home').Groups.Add('Clipboard');
  FRibbon.Tabs.Add('View').Groups.Add('Zoom');
  FRibbon.ActiveTabIndex := 0;
end;

procedure TItemActionTests.Ran(Sender: TObject);
begin
  Inc(FRan);
end;

procedure TItemActionTests.TurnOff(Sender: TObject);
begin
  Inc(FAsked);
  TAction(Sender).Enabled := False;
end;

procedure TItemActionTests.Hide(Sender: TObject);
begin
  Inc(FAsked);
  TAction(Sender).Visible := FAsked > 3;
end;

procedure TItemActionTests.Fail(Sender: TObject);
begin
  Inc(FAsked);
  raise Exception.Create('no');
end;

procedure TItemActionTests.FailItem(Sender: TObject);
begin
  Fail(Sender);
end;

procedure TItemActionTests.ClearTheTabs(Sender: TObject);
begin
  Inc(FAsked);
  FRibbon.Tabs.Clear;
end;

procedure TItemActionTests.FreeTheRibbon(Sender: TObject);
begin
  Inc(FAsked);
  FreeAndNil(FRibbon);
end;

procedure TItemActionTests.FreeTheForm(Sender: TObject);
begin
  Inc(FAsked);
  FreeAndNil(FForm);
end;

procedure TItemActionTests.ClearTheDropdown(Sender: TObject);
begin
  Inc(FAsked);
  FDropdown.SubItems.Clear;
end;

procedure TItemActionTests.Ribbon_FollowsOnUpdate;
begin
  NewRibbon;
  var Command := FRibbon.Tabs[0].Groups[0].Items.Add;
  Command.Action := FAction;
  var Gallery := FRibbon.Tabs[0].Groups[0].Items.Add;
  Gallery.Kind := rikGallery;
  Gallery.Action := NewAction(TurnOff);
  Chk.IsTrue(Command.Enabled and Gallery.Enabled, 'on at first');
  Idle;
  Chk.IsFalse(Command.Enabled, 'the command');
  Chk.IsFalse(Gallery.Enabled, 'the gallery');
end;

procedure TItemActionTests.Ribbon_HiddenTabIsAskedWhenItComesUp;
begin
  NewRibbon;
  var Command := FRibbon.Tabs[1].Groups[0].Items.Add;
  Command.Action := FAction;
  Idle;
  Idle;
  Chk.AreEqual(0, FAsked, 'nobody sees it');
  FRibbon.ActiveTabIndex := 1;
  Chk.AreEqual(1, FAsked, 'before its first painting');
  Chk.IsFalse(Command.Enabled);
  Idle;
  Chk.IsTrue(FAsked > 1, 'and while it is up');
end;

procedure TItemActionTests.Ribbon_MinimizedAsksNothing;
begin
  NewRibbon;
  FRibbon.Tabs[0].Groups[0].Items.Add.Action := FAction;
  FRibbon.Minimized := True;
  Idle;
  Chk.AreEqual(0, FAsked, 'folded');
  FRibbon.Minimized := False;
  Idle;
  Chk.IsTrue(FAsked > 0, 'unfolded');
end;

procedure TItemActionTests.Ribbon_ItemItsActionHidComesBack;
begin
  NewRibbon;
  FAction.OnUpdate := Hide;
  var Command := FRibbon.Tabs[0].Groups[0].Items.Add;
  Command.Action := FAction;
  Idle;
  Chk.IsFalse(Command.Visible, 'hidden by its action');
  for var I := 1 to 5 do
    Idle;
  Chk.IsTrue(Command.Visible, 'asked still: shown again');
end;

procedure TItemActionTests.Ribbon_QuickAccessHasTheAction;
begin
  NewRibbon;
  var Command := FRibbon.Tabs[1].Groups[0].Items.Add;
  Command.Action := FAction;
  var Quick := FRibbon.AddToQuickAccess(Command);
  Chk.IsTrue(Quick.Action = TBasicAction(FAction), 'the copy has the action');
  Quick.InvokeClick;
  Chk.AreEqual(1, FRan, 'and runs it');
  Idle;
  Chk.IsFalse(Quick.Enabled, 'in sight, whatever the tab');
  FRibbon.ShowQuickAccess := False;
  Idle;
  FAsked := 0;
  Idle;
  Chk.AreEqual(0, FAsked, 'not shown');
end;

procedure TItemActionTests.Backstage_AsksWhileItIsOpen;
begin
  NewRibbon;
  var Stage := TBackstage.Create(FForm);
  Stage.Visible := False;
  Stage.Parent := FForm;
  FRibbon.Backstage := Stage;
  var Save := Stage.Items.Add;
  Save.Action := FAction;
  var UnderIt := NewAction(TurnOff);
  var Command := FRibbon.Tabs[0].Groups[0].Items.Add;
  Idle;
  Chk.AreEqual(0, FAsked, 'closed');
  Stage.Open;
  Chk.AreEqual(1, FAsked, 'as it opens');
  Chk.IsFalse(Save.Enabled);
  Command.Action := UnderIt;
  Idle;
  Chk.IsTrue(Command.Enabled, 'the ribbon is covered');
  Stage.Visible := False;
  Idle;
  Chk.IsFalse(Command.Enabled, 'in sight again');
end;

procedure TItemActionTests.StatusPanel_TakesTheCaption;
begin
  var Bar := TStatusBar.Create(FForm);
  Bar.Parent := FForm;
  var Panel := Bar.Panels.Add;
  FAction.OnUpdate := TurnOff;
  Panel.Action := FAction;
  FAction.Caption := 'Line 1';
  Idle;
  Chk.IsTrue(FAsked > 0, 'asked');
  Chk.AreEqual('Line 1', Panel.Text);
end;

procedure TItemActionTests.StatusBar_SimplePanelAsksNothing;
begin
  var Bar := TStatusBar.Create(FForm);
  Bar.Parent := FForm;
  Bar.Panels.Add.Action := FAction;
  Bar.SimplePanel := True;
  Idle;
  Chk.AreEqual(0, FAsked);
end;

procedure TItemActionTests.PageControl_Tools;
begin
  var Pages := TPageControl.Create(FForm);
  Pages.Parent := FForm;
  var Tool := Pages.ToolbarItems.Add;
  Tool.Action := FAction;
  Idle;
  Chk.IsFalse(Tool.Enabled);
end;

procedure TItemActionTests.ButtonEdit_Buttons;
begin
  var Edit := TButtonEdit.Create(FForm);
  Edit.Parent := FForm;
  var Search := Edit.Buttons.Add('search');
  Search.Action := FAction;
  Idle;
  Chk.IsFalse(Search.Enabled);
end;

procedure TItemActionTests.TitleBar_Buttons;
begin
  var Help := FForm.CaptionButtons.Add;
  Help.LinkedAction := FAction;
  Idle;
  Chk.IsFalse(Help.Enabled);
end;

procedure TItemActionTests.HiddenHost_IsNotAsked;
begin
  NewRibbon;
  FRibbon.Tabs[0].Groups[0].Items.Add.Action := FAction;
  FRibbon.Visible := False;
  Idle;
  Chk.AreEqual(0, FAsked);
end;

procedure TItemActionTests.Raises_SaidOnceAndTheOthersGoOn;
begin
  NewRibbon;
  { the last linked is the first asked }
  var Other := FRibbon.Tabs[0].Groups[0].Items.Add;
  Other.Action := FAction;
  var Failing := NewAction(Fail);
  FRibbon.Tabs[0].Groups[0].Items.Add.Action := Failing;
  Idle;
  Idle;
  Idle;
  Chk.AreEqual(1, FReported, 'said once');
  Chk.IsFalse(Other.Enabled, 'the others asked');
end;

procedure TItemActionTests.ToolBar_RaisesSaidOnceAndTheOthersGoOn;
begin
  var Bar := TToolBar.Create(FForm);
  Bar.Parent := FForm;
  var Failing := TToolItem(Bar.Items.Add);
  Failing.Action := NewAction(Fail);
  var Other := TToolItem(Bar.Items.Add);
  Other.Action := FAction;
  Idle;
  Idle;
  Idle;
  Chk.AreEqual(1, FReported, 'said once');
  Chk.IsFalse(Other.Enabled, 'the next item asked');
  Failing.Action.OnUpdate := TurnOff;
  Idle;
  Failing.Action.OnUpdate := Fail;
  Idle;
  Chk.AreEqual(2, FReported, 'said again after it had worked');
end;

procedure TItemActionTests.ToolBar_ItemsOwnUpdateRaises;
begin
  var Bar := TToolBar.Create(FForm);
  Bar.Parent := FForm;
  TToolItem(Bar.Items.Add).OnUpdate := FailItem;
  var Other := TToolItem(Bar.Items.Add);
  Other.Action := FAction;
  Idle;
  Idle;
  Chk.AreEqual(1, FReported, 'said once');
  Chk.IsFalse(Other.Enabled, 'the next item asked');
end;

procedure TItemActionTests.Update_ClearsItsItems;
begin
  NewRibbon;
  FAction.OnUpdate := ClearTheTabs;
  for var I := 1 to 3 do
    FRibbon.Tabs[0].Groups[0].Items.Add.Action := FAction;
  Idle;
  Chk.AreEqual(1, FAsked, 'the others went with it');
  Chk.AreEqual(0, FReported);
end;

procedure TItemActionTests.Update_FreesItsRibbon;
begin
  NewRibbon;
  FAction.OnUpdate := FreeTheRibbon;
  FRibbon.Tabs[1].Groups[0].Items.Add.Action := FAction;
  FRibbon.Tabs[1].Groups[0].Items.Add.Action := FAction;
  FRibbon.Tabs[0].Groups[0].Items.Add.Action := FAction;
  Idle;
  Chk.AreEqual(1, FAsked);
  Chk.IsTrue(FRibbon = nil);
  Chk.AreEqual(0, FReported);
end;

procedure TItemActionTests.Update_FreesItsForm;
begin
  NewRibbon;
  FAction.OnUpdate := FreeTheForm;
  FRibbon.Tabs[0].Groups[0].Items.Add.Action := FAction;
  FRibbon.Tabs[0].Groups[0].Items.Add.Action := FAction;
  Idle;
  Chk.AreEqual(1, FAsked);
  Chk.AreEqual(0, FReported);
end;

procedure TItemActionTests.Dropdown_AsksAsItOpens;
begin
  var Bar := TToolBar.Create(FForm);
  Bar.Parent := FForm;
  FDropdown := TToolItem(Bar.Items.Add);
  FDropdown.ItemType := tisDropdown;
  FAction.OnUpdate := ClearTheDropdown;
  FDropdown.SubItems.Add.Action := FAction;
  FDropdown.SubItems.Add.Action := FAction;
  Idle;
  Chk.AreEqual(0, FAsked, 'closed');
  { nothing is left to be shown: it does not open }
  FDropdown.ShowDropdown;
  Chk.AreEqual(1, FAsked, 'asked as it opens');
end;

procedure TItemActionTests.FreedAction_IsNotAsked;
begin
  NewRibbon;
  var Command := FRibbon.Tabs[0].Groups[0].Items.Add;
  Command.Action := FAction;
  FreeAndNil(FAction);
  Chk.IsTrue(Command.Action = nil, 'gone with it');
  Idle;
  Chk.AreEqual(0, FReported);
end;

procedure TItemActionTests.OwnCaption_StaysWhenTheActionTurnsOff;
begin
  NewRibbon;
  var Command := FRibbon.Tabs[1].Groups[0].Items.Add;
  Command.Action := FAction;
  Chk.AreEqual('Paste', Command.Caption, 'the action''s at first');
  Command.Caption := 'Paste here';
  FAction.Enabled := False;
  Chk.IsFalse(Command.Enabled, 'follows without an update');
  Chk.AreEqual('Paste here', Command.Caption, 'only what has changed');
  FAction.Caption := 'Insert';
  Chk.AreEqual('Insert', Command.Caption);
end;

initialization
  RegisterTest(TItemActionTests);

end.
