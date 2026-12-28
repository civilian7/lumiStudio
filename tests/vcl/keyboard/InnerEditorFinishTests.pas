{ A tool button pressed while a value is typed into an editor a control keeps inside itself: the value is there when the
  button's OnClick runs, and what is no value keeps the button from running. }
unit InnerEditorFinishTests;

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
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.Graphics,
  Vcl.Grid,
  Vcl.Inspector,
  Vcl.Inspector.Types,
  Vcl.Kanban,
  Vcl.ListView,
  Vcl.TreeView,
  Vcl.ValEdit,
  Vcl.Forms;
{$ENDREGION}

type
  { BeginEdit is protected }
  TOpenInspector = class(TObjectInspector);

  TInnerEditorFinishTests = class(TKeyTestCase)
  private
    FTool: TSpeedButton;
    FInspector: TOpenInspector;
    FTarget: TEdit;
    procedure Start;
    { its OnClick runs, as from a mouse: the focus stays where it is }
    procedure PressTool;
    procedure EditProperty(const AName, AText: string);
    { the form is painted now, not when its window comes to it }
    procedure Paint;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Inspector_TypedIsTaken;
    procedure Inspector_NoValueKeepsTheButton;
    procedure Inspector_UntouchedIsNotWritten;
    procedure ValueList_TypedIsTaken;
    procedure ValueList_LeavingKeepsTheNextCheck;
    procedure Tree_TypedIsTaken;
    procedure List_TypedIsTaken;
    procedure Kanban_TypedIsTaken;
    { the first paint makes the control's window and sizes it: what is typed by then goes on being typed }
    procedure Grid_OpenedBeforeTheFirstPaint;
    procedure List_OpenedBeforeTheFirstPaint;
  end;

implementation

procedure TInnerEditorFinishTests.SetUp;
begin
  inherited;
  { an unattended form is never the active one, which commands go by; the desktop is the test's own }
  Application.Unattended := False;
  FTool := TSpeedButton.Create(Form);
  FTool.OnClick := CountOk;
  Place(FTool, 8);
  FTarget := TEdit.Create(nil);
  FTarget.Height := 24;
end;

procedure TInnerEditorFinishTests.TearDown;
begin
  inherited;
  FreeAndNil(FTarget);
end;

procedure TInnerEditorFinishTests.Start;
begin
  Form.Show;
  SetActiveWindow(Form.Handle);
  Pump;
end;

procedure TInnerEditorFinishTests.Paint;
begin
  var Picture := TBitmap.Create;
  try
    Picture.SetSize(Form.Width, Form.Height);
    Form.PaintTo(Picture.Canvas, 0, 0);
  finally
    Picture.Free;
  end;
end;

procedure TInnerEditorFinishTests.Grid_OpenedBeforeTheFirstPaint;
begin
  Start;
  var Grid := TGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 10, 300, 180);
  Grid.Columns.Add;
  Grid.Options := Grid.Options - [goReadOnly];
  Grid.RowCount := 2;
  Grid.Cells[0, 0] := 'old';
  Grid.SetFocus;
  Grid.EditorMode := True;
  Chk.IsTrue(Grid.EditorMode, 'opened');
  { before a character comes: one that comes to a grid whose editor was closed opens it again }
  Paint;
  Chk.IsTrue(Grid.EditorMode, 'still being edited');
  TCustomEdit(Form.ActiveControl).SelectAll;
  Say('new');
  Chk.AreEqual('old', Grid.Cells[0, 0], 'only typed');
  Press(VK_RETURN);
  Chk.AreEqual('new', Grid.Cells[0, 0]);
  { a grid that does change its size takes what was typed }
  Grid.Row := 0;
  Grid.EditorMode := True;
  TCustomEdit(Form.ActiveControl).SelectAll;
  Say('newer');
  Grid.Width := 250;
  Chk.IsFalse(Grid.EditorMode);
  Chk.AreEqual('newer', Grid.Cells[0, 0]);
end;

procedure TInnerEditorFinishTests.List_OpenedBeforeTheFirstPaint;
begin
  Start;
  var List := TListView.Create(Form);
  List.Parent := Form;
  List.SetBounds(10, 10, 300, 180);
  List.Columns.Add.Width := 200;
  List.AllowItemEdit := True;
  List.Items.Add.Caption := 'old';
  List.SetFocus;
  List.BeginItemEdit(0);
  Chk.IsTrue(List.IsEditing, 'opened');
  PostMessage(Form.Handle, WM_CHAR, Ord('n'), 1);
  Pump;
  Paint;
  Chk.IsTrue(List.IsEditing, 'still being edited');
  Say('ew');
  Press(VK_RETURN);
  Chk.AreEqual('new', List.Items[0].Caption);
end;

procedure TInnerEditorFinishTests.PressTool;
begin
  var Position := MakeLParam(FTool.Left + 5, FTool.Top + 5);
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Position);
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, Position);
  Pump;
end;

procedure TInnerEditorFinishTests.EditProperty(const AName, AText: string);
begin
  if not Assigned(FInspector) or (FInspector.Owner <> Form) then
  begin
    FInspector := TOpenInspector.Create(Form);
    FInspector.Parent := Form;
    FInspector.SetBounds(10, 10, 300, 240);
    FInspector.Component := FTarget;
    Start;
  end;

  var Found := False;
  for var I := 0 to FInspector.VisibleItems.Count - 1 do
    if FInspector.VisibleItems[I].Name = AName then
    begin
      Found := True;
      FInspector.BeginEdit(FInspector.VisibleItems[I]);
      Break;
    end;
  Chk.IsTrue(Found, AName);
  Pump;
  Say(AText);
end;

procedure TInnerEditorFinishTests.Inspector_TypedIsTaken;
begin
  EditProperty('Height', '37');
  Chk.AreEqual(24, FTarget.Height, 'only typed');
  PressTool;
  Chk.AreEqual(37, FTarget.Height);
  Chk.AreEqual(1, Oks);
  { typing goes on where it was }
  Press(VK_BACK);
  Say('8');
  PressTool;
  Chk.AreEqual(38, FTarget.Height, 'typed on');
  Chk.AreEqual(2, Oks);
  EditProperty('Hint', 'HINT');
  PressTool;
  Chk.AreEqual('HINT', FTarget.Hint);
end;

procedure TInnerEditorFinishTests.Inspector_NoValueKeepsTheButton;
begin
  EditProperty('Height', 'zz');
  PressTool;
  Chk.AreEqual(0, Oks, 'the button did not run');
  Chk.AreEqual(24, FTarget.Height);
  Chk.IsTrue(Form.ActiveControl is TEdit, 'still in the editor');
  Chk.AreEqual('zz', TEdit(Form.ActiveControl).Text, 'what was typed is there to mend');
  Press(VK_ESCAPE);
  PressTool;
  Chk.AreEqual(1, Oks, 'given up');
  Chk.AreEqual(24, FTarget.Height);
end;

procedure TInnerEditorFinishTests.Inspector_UntouchedIsNotWritten;
begin
  EditProperty('Height', '');
  FInspector.OnValueChanged := CountChange;
  PressTool;
  Chk.AreEqual(1, Oks);
  Chk.AreEqual(0, Changes);
end;

procedure TInnerEditorFinishTests.ValueList_TypedIsTaken;
begin
  var List := TValueListEditor.Create(Form);
  List.Parent := Form;
  List.SetBounds(10, 10, 300, 180);
  List.Items.Add('Name', 'old');
  Start;
  var Position := MakeLParam(List.Left + List.Width - 80, List.Top + List.RowHeight + List.RowHeight div 2);
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Position);
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, Position);
  Pump;
  Chk.IsTrue(Form.ActiveControl is TEdit, 'opened');
  TEdit(Form.ActiveControl).SelectAll;
  Say('new');
  PressTool;
  Chk.AreEqual('new', List.Items[0].Value);
  Chk.AreEqual(1, Oks);
  Chk.IsTrue(Form.ActiveControl is TEdit, 'still open');
end;

procedure TInnerEditorFinishTests.ValueList_LeavingKeepsTheNextCheck;
begin
  var List := TValueListEditor.Create(Form);
  List.Parent := Form;
  List.SetBounds(10, 10, 300, 180);
  List.Items.Add('Name', 'old');
  List.Items.Add('Active', 'yes').EditorKind := vekCheck;
  Start;
  { the value confirmed: the row after it is come to, not turned over }
  for var Key in [Word(VK_RETURN), Word(VK_TAB)] do
  begin
    List.SelectedRow := 0;
    List.SetFocus;
    PostMessage(Form.Handle, WM_KEYDOWN, VK_RETURN, 1);
    Pump;
    Chk.IsTrue(Form.ActiveControl is TEdit, 'Enter opens the row, not the default button');
    PostMessage(Form.Handle, WM_KEYDOWN, Key, 1);
    Pump;
    { Tab goes on to the form's next control }
    Chk.AreEqual(if Key = VK_RETURN then 1 else 0, List.SelectedRow);
    Chk.AreEqual('yes', List.Items[1].Value);
  end;
  { Enter on the row itself does turn it over }
  List.SelectedRow := 1;
  List.SetFocus;
  PostMessage(Form.Handle, WM_KEYDOWN, VK_RETURN, 1);
  Pump;
  Chk.AreEqual('no', List.Items[1].Value);
  Chk.AreEqual(0, Oks);
end;

procedure TInnerEditorFinishTests.Tree_TypedIsTaken;
begin
  var Tree := TTreeView.Create(Form);
  Tree.Parent := Form;
  Tree.SetBounds(10, 10, 300, 180);
  Tree.AllowNodeEdit := True;
  var Node := Tree.RootNodes.Add as TTreeNode;
  Node.Text := 'old';
  Start;
  Tree.BeginNodeEdit(Node);
  Pump;
  TEdit(Form.ActiveControl).SelectAll;
  Say('new');
  PressTool;
  Chk.AreEqual('new', Node.Text);
  Chk.AreEqual(1, Oks);
end;

procedure TInnerEditorFinishTests.List_TypedIsTaken;
begin
  var List := TListView.Create(Form);
  List.Parent := Form;
  List.SetBounds(10, 10, 300, 180);
  List.Columns.Add.Width := 200;
  List.AllowItemEdit := True;
  var Item := List.Items.Add;
  Item.Caption := 'old';
  Start;
  List.BeginItemEdit(0);
  Pump;
  Chk.IsTrue(List.IsEditing, 'opened');
  TEdit(Form.ActiveControl).SelectAll;
  Say('new');
  PressTool;
  Chk.AreEqual('new', Item.Caption);
  Chk.AreEqual(1, Oks);
end;

procedure TInnerEditorFinishTests.Kanban_TypedIsTaken;
begin
  var Board := TKanban.Create(Form);
  Board.Parent := Form;
  Board.SetBounds(10, 10, 400, 240);
  var Card := Board.AddCard(Board.Columns.Add('Column') as TKanbanColumn, 'old');
  Start;
  Board.BeginCardEdit(Card);
  Pump;
  TEdit(Form.ActiveControl).SelectAll;
  Say('new');
  PressTool;
  Chk.AreEqual('new', Card.Caption);
  Chk.AreEqual(1, Oks);
end;

initialization
  RegisterTest(TInnerEditorFinishTests);

end.
