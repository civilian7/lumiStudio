{ The standard actions (Vcl.StdActns) find the control they are for: the fixed one, the focused one, the only one of the
  form - and none when that is not clear. And a tree's clicks: the arrow folds, the text selects, a double-click folds. }
unit StandardActionTests;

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
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ShortCuts,
  Vcl.ActionList,
  Vcl.StdActns,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.TreeView,
  Vcl.Forms;
{$ENDREGION}

type
  TStandardActionTests = class(TTestCase)
  private
    FForm: TForm;
    FFirst, FSecond: TEdit;
    FList: TActionList;
    FRan: Integer;
    function NewEdit(AForm: TForm; const AText: string; ATop: Integer): TEdit;
    function NewAction(ACommand: TEditCommand; AControl: TControl = nil): TEditAction;
    procedure Ran(Sender: TObject);
    procedure Click(AControl: TControl; X, Y: Integer; ADouble: Boolean = False);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  public
    procedure RunBare; override;
  published
    procedure Fixed_WhateverHasTheFocus;
    procedure Fixed_OfAWrongKind_IsNoTarget;
    procedure Focused_IsTheTarget;
    procedure OnlyOne_IsTheTargetWithoutTheFocus;
    procedure Several_NoneIsTaken;
    procedure Paste_NeverGoesToTheOnlyOne;
    procedure Button_TookTheFocus_TheControlBeforeIsMeant;
    procedure OnExecute_ComesFirst;
    procedure PlainAction_IsLeftAlone;
    procedure DelphiStyleAction_GetsItsTarget;
    procedure ShortCut_RunsOnlyWhenItCan;
    procedure MdiChild_ComesBeforeTheMainForm;
    procedure Tree_ArrowFoldsTextSelects;
  end;

implementation

type
  { as a Delphi program writes one }
  TUpperAction = class(TAction)
  public
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

function TUpperAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (Target is TEdit) and TEdit(Target).Focused;
end;

procedure TUpperAction.UpdateTarget(Target: TObject);
begin
  Enabled := TEdit(Target).Text <> '';
end;

procedure TUpperAction.ExecuteTarget(Target: TObject);
begin
  TEdit(Target).Text := UpperCase(TEdit(Target).Text);
end;

procedure TStandardActionTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, 'Fixed_WhateverHasTheFocus,Fixed_OfAWrongKind_IsNoTarget,Focused_IsTheTarget,' +
    'OnlyOne_IsTheTargetWithoutTheFocus,Several_NoneIsTaken,Paste_NeverGoesToTheOnlyOne,' +
    'Button_TookTheFocus_TheControlBeforeIsMeant,OnExecute_ComesFirst,PlainAction_IsLeftAlone,' +
    'DelphiStyleAction_GetsItsTarget,ShortCut_RunsOnlyWhenItCan,MdiChild_ComesBeforeTheMainForm,' +
    'Tree_ArrowFoldsTextSelects') then
    inherited RunBare;
end;

function TStandardActionTests.NewEdit(AForm: TForm; const AText: string; ATop: Integer): TEdit;
begin
  Result := TEdit.Create(AForm);
  Result.Parent := AForm;
  Result.SetBounds(10, ATop, 150, 26);
  Result.Text := AText;
  Result.SelLength := 0;
end;

function TStandardActionTests.NewAction(ACommand: TEditCommand; AControl: TControl): TEditAction;
begin
  Result := TEditAction.Create(FForm);
  Result.ActionList := FList;
  Result.Command := ACommand;
  Result.Control := AControl;
end;

procedure TStandardActionTests.Ran(Sender: TObject);
begin
  Inc(FRan);
end;

procedure TStandardActionTests.SetUp;
begin
  FRan := 0;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FList := TActionList.Create(FForm);
  FFirst := NewEdit(FForm, 'first', 10);
  FSecond := NewEdit(FForm, 'second', 50);
  FForm.Show;
  SetActiveWindow(FForm.Handle);
end;

procedure TStandardActionTests.TearDown;
begin
  Vcl.Forms.Application.SetMainForm(nil);
  FreeAndNil(FForm);
end;

procedure TStandardActionTests.Fixed_WhateverHasTheFocus;
begin
  FSecond.SetFocus;
  FSecond.SelLength := 0;
  AssertTrue('executed', NewAction(ecSelectAll, FFirst).Execute);
  AssertEquals('the fixed one', 'first', FFirst.SelText);
  AssertEquals('not the focused one', '', FSecond.SelText);
end;

procedure TStandardActionTests.Fixed_OfAWrongKind_IsNoTarget;
begin
  var Button := TButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(200, 10, 80, 26);
  FSecond.SetFocus;
  FSecond.SelLength := 0;
  var Action := NewAction(ecSelectAll, Button);
  AssertFalse('executed', Action.Execute);
  AssertFalse('dimmed', Action.Enabled);
  AssertEquals('the focused one is left alone', '', FSecond.SelText);
end;

procedure TStandardActionTests.Focused_IsTheTarget;
begin
  { the first one had the focus when the form came: its text is selected }
  FFirst.SelLength := 0;
  FSecond.SetFocus;
  FSecond.SelLength := 0;
  var All := NewAction(ecSelectAll);
  var Copy := NewAction(ecCopy);
  Copy.Update;
  AssertFalse('nothing selected: copy is dimmed', Copy.Enabled);
  AssertTrue('executed', All.Execute);
  AssertEquals('second', FSecond.SelText);
  AssertEquals('', FFirst.SelText);
  Copy.Update;
  AssertTrue('copy is there again', Copy.Enabled);
end;

procedure TStandardActionTests.OnlyOne_IsTheTargetWithoutTheFocus;
begin
  FreeAndNil(FSecond);
  var Button := TButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(200, 10, 80, 26);
  Button.SetFocus;
  FFirst.SelLength := 0;
  AssertTrue('executed', NewAction(ecSelectAll).Execute);
  AssertEquals('first', FFirst.SelText);
end;

procedure TStandardActionTests.Several_NoneIsTaken;
begin
  var Button := TButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(200, 10, 80, 26);
  Button.SetFocus;
  FFirst.SelLength := 0;
  FSecond.SelLength := 0;
  var Action := NewAction(ecSelectAll);
  AssertFalse('executed', Action.Execute);
  AssertFalse('dimmed', Action.Enabled);
  AssertEquals('', FFirst.SelText + FSecond.SelText);
  FSecond.Visible := False;
  AssertTrue('the other one is hidden: executed', Action.Execute);
  AssertEquals('first', FFirst.SelText);
end;

procedure TStandardActionTests.Paste_NeverGoesToTheOnlyOne;
begin
  FreeAndNil(FSecond);
  var Button := TButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(200, 10, 80, 26);
  Button.SetFocus;
  FFirst.SelectAll;
  var Action := NewAction(ecDelete);
  AssertFalse('executed', Action.Execute);
  AssertEquals('first', FFirst.Text);
  FFirst.SetFocus;
  FFirst.SelectAll;
  AssertTrue('focused: executed', Action.Execute);
  AssertEquals('', FFirst.Text);
end;

procedure TStandardActionTests.Button_TookTheFocus_TheControlBeforeIsMeant;
begin
  var Action := NewAction(ecSelectAll);
  var Button := TButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(200, 10, 80, 26);
  Button.Action := Action;
  FSecond.SetFocus;
  Action.Update;
  Button.SetFocus;
  FFirst.SelLength := 0;
  FSecond.SelLength := 0;
  Action.Update;
  AssertTrue('still there', Action.Enabled);
  Button.Click;
  AssertEquals('second', FSecond.SelText);
  AssertEquals('', FFirst.SelText);
end;

procedure TStandardActionTests.OnExecute_ComesFirst;
begin
  FFirst.SetFocus;
  FFirst.SelLength := 0;
  var Action := NewAction(ecSelectAll);
  Action.OnExecute := Ran;
  AssertTrue('executed', Action.Execute);
  AssertEquals('the program''s code', 1, FRan);
  AssertEquals('and nothing else', '', FFirst.SelText);
end;

procedure TStandardActionTests.PlainAction_IsLeftAlone;
begin
  var Action := TAction.Create(FForm);
  Action.ActionList := FList;
  AssertFalse('takes no target', Action.TakesTargets);
  AssertTrue('a standard one does', NewAction(ecCopy).TakesTargets);
  Action.OnExecute := Ran;
  Action.Enabled := False;
  Action.Update;
  AssertFalse('Enabled is the program''s', Action.Enabled);
end;

procedure TStandardActionTests.DelphiStyleAction_GetsItsTarget;
begin
  var Action := TUpperAction.Create(FForm);
  Action.ActionList := FList;
  FSecond.SetFocus;
  AssertTrue('executed', Action.Execute);
  AssertEquals('SECOND', FSecond.Text);
  AssertEquals('first', FFirst.Text);
  FSecond.Text := '';
  Action.Update;
  AssertFalse('UpdateTarget is asked', Action.Enabled);
end;

procedure TStandardActionTests.ShortCut_RunsOnlyWhenItCan;
begin
  var Action := NewAction(ecCopy);
  Action.ShortCut := TextToShortCut('Ctrl+Shift+F9');
  FFirst.SetFocus;
  FFirst.SelLength := 0;
  AssertFalse('nothing selected: the key goes on', ActionShortCut(FForm, Action.ShortCut));
  Action.Command := ecSelectAll;
  AssertTrue('taken', ActionShortCut(FForm, Action.ShortCut));
  AssertEquals('first', FFirst.SelText);
end;

procedure TStandardActionTests.MdiChild_ComesBeforeTheMainForm;
begin
  FreeAndNil(FSecond);
  Vcl.Forms.Application.SetMainForm(FForm);
  FForm.FormStyle := fsMDIForm;
  var Back := TForm.CreateNew(FForm);
  var BackEdit := NewEdit(Back, 'back', 10);
  Back.FormStyle := fsMDIChild;
  Back.Visible := True;
  var Front := TForm.CreateNew(FForm);
  var FrontEdit := NewEdit(Front, 'front', 10);
  Front.FormStyle := fsMDIChild;
  Front.Visible := True;
  AssertTrue('the second child is the active one', FForm.ActiveMDIChild = Front);
  for var Edit in [FFirst, BackEdit, FrontEdit] do
    Edit.SelLength := 0;
  var Action := NewAction(ecSelectAll);
  AssertTrue('executed', Action.Execute);
  AssertEquals('front', FrontEdit.SelText);
  AssertEquals('', BackEdit.SelText + FFirst.SelText);
end;

procedure TStandardActionTests.Click(AControl: TControl; X, Y: Integer; ADouble: Boolean);
begin
  var Place := FForm.ScreenToClient(AControl.ClientToScreen(Point(X, Y)));
  var At := MakeLParam(Word(MulDiv(Place.X, GetDpiForWindow(FForm.Handle), 96)),
    Word(MulDiv(Place.Y, GetDpiForWindow(FForm.Handle), 96)));
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, At);
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, At);
  if ADouble then
  begin
    SendMessage(FForm.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, At);
    SendMessage(FForm.Handle, WM_LBUTTONUP, 0, At);
  end;
end;

procedure TStandardActionTests.Tree_ArrowFoldsTextSelects;
begin
  var Tree := TTreeView.Create(FForm);
  Tree.Parent := FForm;
  Tree.SetBounds(10, 90, 300, 180);
  Tree.ToggleOnNodeClick := False;
  Tree.AnimateCollapse := False;
  var One := Tree.RootNodes.Add('One');
  One.Children.Add('Below');
  var Two := Tree.RootNodes.Add('Two');
  Two.Children.Add('Below');
  Tree.SelectNode(Two);
  var Y := 12;
  Click(Tree, 60, Y);
  AssertTrue('the text: selected', Tree.SelectedNode = One);
  AssertFalse('and not opened', One.Expanded);
  Tree.SelectNode(Two);
  Click(Tree, 12, Y);
  AssertTrue('the arrow: opened', One.Expanded);
  AssertTrue('and not selected', Tree.SelectedNode = Two);
  Click(Tree, 12, Y, True);
  AssertTrue('the arrow twice, fast: closed and opened', One.Expanded);
  AssertFalse('the selected one is left alone', Two.Expanded);
  Click(Tree, 60, Y, True);
  AssertFalse('the text twice: closed', One.Expanded);
end;

initialization
  RegisterTest(TStandardActionTests);

end.
