{ Clicking fast: Windows sends the second press as WM_LBUTTONDBLCLK, and it is a press all the same - a button clicked
  four times quickly is clicked four times. On a control with a double-click it is that, and the press with ssDouble. }
unit RapidClickTests;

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
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.WinXCtrls,
  Vcl.ListBox,
  Vcl.TreeView,
  Vcl.TreeList,
  Vcl.PaintBox,
  Vcl.Memo,
  Vcl.Forms;
{$ENDREGION}

type
  TRapidClickTests = class(TTestCase)
  private
    FHost: TForm;
    FClicks: Integer;
    FDoubles: Integer;
    FLog: string;
    procedure Counted(Sender: TObject);
    procedure Doubled(Sender: TObject);
    procedure Down(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure Up(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure ShowDialog(Sender: TObject);
    { clicks at one place as fast as Windows calls a double-click: every second press is one }
    procedure ClickFast(AControl: TControl; ATimes, X, Y: Integer);
    procedure Put(AControl: TCustomControl);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Buttons_CountEveryClick;
    procedure CheckBox_TurnsEveryTime;
    procedure Switch_TurnsEveryTime;
    procedure ListCheck_TurnsEveryTime;
    procedure Double_IsOneClick;
    procedure Double_OnAButtonWhenAsked;
    procedure Double_ThatShowsADialogLetsGo;
    procedure Tree_ArrowFoldsEveryTime;
    procedure Tree_DoubleOnTextOnce;
    procedure Memo_WordThenLine;
  end;

implementation

procedure TRapidClickTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 400, 300);
  FHost.Show;
end;

procedure TRapidClickTests.TearDown;
begin
  ReleaseCapture;
  FreeAndNil(FHost);
end;

procedure TRapidClickTests.Counted(Sender: TObject);
begin
  Inc(FClicks);
  FLog := FLog + 'click ';
end;

procedure TRapidClickTests.Doubled(Sender: TObject);
begin
  Inc(FDoubles);
  FLog := FLog + 'double ';
end;

procedure TRapidClickTests.Down(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FLog := FLog + (if ssDouble in Shift then 'down2 ' else 'down ');
end;

procedure TRapidClickTests.Up(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FLog := FLog + 'up ';
end;

{ what a dialog does to the window under it }
procedure TRapidClickTests.ShowDialog(Sender: TObject);
begin
  FLog := FLog + 'double ';
  EnableWindow(FHost.Handle, False);
  EnableWindow(FHost.Handle, True);
end;

procedure TRapidClickTests.Put(AControl: TCustomControl);
begin
  AControl.Parent := FHost;
  AControl.SetBounds(10, 10, 200, 150);
  Application.ProcessMessages;
end;

procedure TRapidClickTests.ClickFast(AControl: TControl; ATimes, X, Y: Integer);
begin
  var At := AControl.ClientToScreen(Point(X, Y));
  Winapi.Windows.ScreenToClient(FHost.Handle, At);
  var Place := MakeLParam(Word(At.X), Word(At.Y));
  for var I := 1 to ATimes do
  begin
    SendMessage(FHost.Handle, if Odd(I) then WM_LBUTTONDOWN else WM_LBUTTONDBLCLK, MK_LBUTTON, Place);
    SendMessage(FHost.Handle, WM_LBUTTONUP, 0, Place);
    Application.ProcessMessages;
  end;
end;

procedure TRapidClickTests.Buttons_CountEveryClick;
begin
  var Plain := TButton.Create(FHost);
  Put(Plain);
  Plain.OnClick := Counted;
  ClickFast(Plain, 4, 20, 10);
  Chk.AreEqual(4, FClicks, 'TButton');
  Plain.Visible := False;

  FClicks := 0;
  var Speed := TSpeedButton.Create(FHost);
  Put(Speed);
  Speed.OnClick := Counted;
  ClickFast(Speed, 4, 20, 10);
  Chk.AreEqual(4, FClicks, 'TSpeedButton');
end;

procedure TRapidClickTests.CheckBox_TurnsEveryTime;
begin
  var Box := TCheckBox.Create(FHost);
  Put(Box);
  Box.Height := 24;
  ClickFast(Box, 2, 8, 12);
  Chk.IsFalse(Box.Checked, 'on and off');
  ClickFast(Box, 3, 8, 12);
  Chk.IsTrue(Box.Checked);
end;

procedure TRapidClickTests.Switch_TurnsEveryTime;
begin
  var Switch := TSwitch.Create(FHost);
  Put(Switch);
  Switch.SetBounds(10, 10, 60, 24);
  var Was := Switch.Checked;
  ClickFast(Switch, 2, 10, 12);
  Chk.IsTrue(Switch.Checked = Was, 'there and back');
  ClickFast(Switch, 1, 10, 12);
  Chk.IsTrue(Switch.Checked <> Was);
end;

procedure TRapidClickTests.ListCheck_TurnsEveryTime;
begin
  var List := TListBox.Create(FHost);
  List.ShowCheckBoxes := True;
  List.Add('one');
  List.Add('two');
  Put(List);
  ClickFast(List, 2, 10, 10);
  Chk.IsFalse(List.Items[0].Checked, 'on and off');
  ClickFast(List, 1, 10, 10);
  Chk.IsTrue(List.Items[0].Checked);
end;

procedure TRapidClickTests.Double_IsOneClick;
begin
  var Box := TPaintBox.Create(FHost);
  Box.Parent := FHost;
  Box.SetBounds(10, 10, 100, 100);
  Box.OnClick := Counted;
  Box.OnDblClick := Doubled;
  Box.OnMouseDown := Down;
  Box.OnMouseUp := Up;
  ClickFast(Box, 2, 20, 20);
  Chk.AreEqual('down up click down2 double up ', FLog);
end;

procedure TRapidClickTests.Double_OnAButtonWhenAsked;
begin
  var Speed := TSpeedButton.Create(FHost);
  Put(Speed);
  Speed.OnDblClick := Doubled;
  ClickFast(Speed, 2, 20, 10);
  Chk.AreEqual(1, FDoubles);
end;

procedure TRapidClickTests.Double_ThatShowsADialogLetsGo;
begin
  var Box := TPaintBox.Create(FHost);
  Box.Parent := FHost;
  Box.SetBounds(10, 10, 100, 100);
  Box.OnDblClick := ShowDialog;
  Box.OnMouseDown := Down;
  Box.OnMouseUp := Up;
  SendMessage(FHost.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, MakeLParam(30, 30));
  Chk.AreEqual('down2 double up ', FLog, 'the release went to the dialog');
  Chk.IsTrue(GetCapture = 0, 'the mouse is not held');
end;

procedure TRapidClickTests.Tree_ArrowFoldsEveryTime;
begin
  var Tree := TTreeView.Create(FHost);
  Tree.AnimateCollapse := False;
  Tree.ToggleOnNodeClick := False;
  var Top := Tree.RootNodes.Add('top');
  Top.AddChild('child');
  Put(Tree);
  var Was := Top.Expanded;
  { where the arrow is: the place that folds without choosing }
  var ArrowX := -1;
  for var X := 1 to 40 do
  begin
    ClickFast(Tree, 1, X, 10);
    if Top.Expanded <> Was then
    begin
      ArrowX := X + 2;
      Break;
    end;
  end;
  Chk.IsTrue(ArrowX > 0, 'an arrow');
  Was := Top.Expanded;
  ClickFast(Tree, 2, ArrowX, 10);
  Chk.IsTrue(Top.Expanded = Was, 'there and back');

  Tree.ToggleOnNodeClick := True;
  ClickFast(Tree, 2, ArrowX, 10);
  Chk.IsTrue(Top.Expanded = Was, 'the same where a press on the text folds too');
end;

procedure TRapidClickTests.Tree_DoubleOnTextOnce;
begin
  var Tree := TTreeView.Create(FHost);
  Tree.AnimateCollapse := False;
  Tree.ToggleOnNodeClick := True;
  var Top := Tree.RootNodes.Add('top of the tree');
  Top.AddChild('child');
  Put(Tree);
  var Was := Top.Expanded;
  ClickFast(Tree, 2, 60, 10);
  Chk.IsTrue(Top.Expanded <> Was, 'a double-click by habit does not fold it again');
end;

procedure TRapidClickTests.Memo_WordThenLine;
begin
  var Memo := TMemo.Create(FHost);
  Memo.Text := 'first second'#13#10'other';
  Put(Memo);
  ClickFast(Memo, 2, 12, 12);
  Chk.AreEqual('first', Memo.SelText);
  ClickFast(Memo, 1, 12, 12);
  Chk.IsTrue(Memo.SelText.StartsWith('first second'), Memo.SelText);
end;

initialization
  RegisterTest(TRapidClickTests);

end.
