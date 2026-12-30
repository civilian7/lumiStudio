{ A form with AutoScroll: its content moves by its bars, the wheel and the focus, between what keeps its place (the menu
  bar, the status bar, a dialog's buttons). Without AutoScroll nothing of it happens. }
unit FormScrollTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Buttons,
  Vcl.Panel,
  Vcl.StatusBar,
  Vcl.FormFile.Design,
  Vcl.ScrollControl,
  Vcl.ScrollBox;
{$ENDREGION}

type
  TFormScrollTests = class(TTestCase)
  private
    FForm: TForm;
    function  AddPanel(ALeft, ATop, AWidth, AHeight: Integer; AAlign: TAlign = alNone): TPanel;
    function  AddEdit(AParent: TWinControl; ALeft, ATop: Integer): TEdit;
    function  Bars(AVertical: Boolean): TScrollStrip;
    function  BarWidth: Integer;
    { the wheel over a point of the form }
    procedure Wheel(X, Y, ADelta: Integer; AKeys: Word = 0);
    procedure Mouse(AMessage: UINT; X, Y: Integer; AKeys: WPARAM = 0);
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Off_NothingScrolls;
    procedure Fits_NoBars;
    procedure Larger_Scrolls;
    procedure Child_FollowsChanges;
    procedure OneBar_MayNeedTheOther;
    procedure TurnedOff_GoesBack;
    procedure Aligned_StaysBesideTheBar;
    procedure Anchored_StaysBesideTheBar;
    procedure StatusBar_KeepsItsPlace;
    procedure KeepsPlace_ForAnyBar;
    procedure UnderTheStatusBar_IsNotHit;
    procedure Bar_ValuesFromBefore;
    procedure Bar_RangeMarginVisible;
    procedure Resized_FollowsTheSize;
    procedure Wheel_Scrolls;
    procedure Wheel_OverALabel;
    procedure Wheel_InnerBoxFirst;
    procedure PageKeys_Scroll;
    procedure Bar_DraggedByTheMouse;
    procedure Focus_IsFollowed;
    procedure Focus_ByTheMouseStays;
    procedure ScrollInView_ShowsIt;
    procedure ContentPanel_Scrolls;
    procedure MdiForm_DoesNot;
    procedure MdiChild_Scrolls;
    procedure InAPanel_Scrolls;
    procedure InTheFormFile_IsWritten;
  end;

implementation

procedure TFormScrollTests.RunBare;
const
  INPUT_TESTS =
    'Off_NothingScrolls,Fits_NoBars,Larger_Scrolls,Child_FollowsChanges,OneBar_MayNeedTheOther,TurnedOff_GoesBack,' +
    'Aligned_StaysBesideTheBar,Anchored_StaysBesideTheBar,StatusBar_KeepsItsPlace,KeepsPlace_ForAnyBar,' +
    'UnderTheStatusBar_IsNotHit,Bar_ValuesFromBefore,Bar_RangeMarginVisible,Resized_FollowsTheSize,Wheel_Scrolls,' +
    'PageKeys_Scroll,Wheel_OverALabel,Wheel_InnerBoxFirst,Bar_DraggedByTheMouse,Focus_IsFollowed,Focus_ByTheMouseStays,' +
    'ScrollInView_ShowsIt,ContentPanel_Scrolls,MdiForm_DoesNot,MdiChild_Scrolls,InAPanel_Scrolls,InTheFormFile_IsWritten';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TFormScrollTests.SetUp;
begin
  Application.Unattended := True;
  FForm := TForm.CreateNew(nil);
  FForm.ClientWidth := 400;
  FForm.ClientHeight := 300;
  FForm.AutoScroll := True;
  FForm.Show;
  Application.ProcessMessages;
end;

procedure TFormScrollTests.TearDown;
begin
  FreeAndNil(FForm);
end;

function TFormScrollTests.AddPanel(ALeft, ATop, AWidth, AHeight: Integer; AAlign: TAlign): TPanel;
begin
  Result := TPanel.Create(FForm);
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
  Result.Align := AAlign;
  Result.Parent := FForm;
end;

function TFormScrollTests.AddEdit(AParent: TWinControl; ALeft, ATop: Integer): TEdit;
begin
  Result := TEdit.Create(FForm);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, 100, 28);
end;

function TFormScrollTests.Bars(AVertical: Boolean): TScrollStrip;
begin
  Result := nil;
  for var I := 0 to FForm.ControlCount - 1 do
  begin
    var Child: Vcl.WinControls.TControl := FForm.Controls[I];
    if (Child is TScrollStrip) and Child.Visible and ((Child.Height > Child.Width) = AVertical) then
      Exit(TScrollStrip(Child));
  end;
end;

function TFormScrollTests.BarWidth: Integer;
begin
  Chk.IsTrue(Assigned(Bars(True)), 'the vertical bar is there');
  Result := Round(Bars(True).Width);
end;

procedure TFormScrollTests.Mouse(AMessage: UINT; X, Y: Integer; AKeys: WPARAM);
begin
  SendMessage(FForm.Handle, AMessage, AKeys, MakeLParam(Word(X), Word(Y)));
end;

procedure TFormScrollTests.Wheel(X, Y, ADelta: Integer; AKeys: Word);
begin
  Mouse(WM_MOUSEMOVE, X, Y);
  var Point := TPoint.Create(X, Y);
  Winapi.Windows.ClientToScreen(FForm.Handle, Point);
  SendMessage(FForm.Handle, WM_MOUSEWHEEL, WPARAM(MakeLong(AKeys, Word(SmallInt(ADelta)))),
    LPARAM(MakeLong(Word(Point.X), Word(Point.Y))));
end;

procedure TFormScrollTests.Off_NothingScrolls;
begin
  FForm.AutoScroll := False;
  var Panel := AddPanel(10, 10, 900, 900);
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible);
  Chk.IsFalse(Assigned(Bars(True)), 'no bar');
  Wheel(50, 50, -WHEEL_DELTA);
  FForm.ScrollInView(Panel);
  Chk.AreEqual(10, Round(Panel.Top), 'it stays');
  Chk.AreEqual(0, FForm.VertScrollBar.Position);
end;

procedure TFormScrollTests.Fits_NoBars;
begin
  AddPanel(0, 0, 400, 300);
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible, 'exactly the form');
  Chk.IsFalse(FForm.HorzScrollBar.IsScrollBarVisible);
  AddPanel(0, 0, 400, 20, alTop);
  AddPanel(0, 0, 20, 100, alRight);
  AddPanel(0, 0, 100, 100, alClient);
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible, 'aligned ones fit');
  Chk.IsFalse(FForm.HorzScrollBar.IsScrollBarVisible);
end;

procedure TFormScrollTests.Larger_Scrolls;
begin
  var Panel := AddPanel(10, 10, 100, 900);
  Chk.IsTrue(FForm.VertScrollBar.IsScrollBarVisible, 'too tall');
  Chk.IsFalse(FForm.HorzScrollBar.IsScrollBarVisible, 'not too wide');
  Chk.AreEqual(910, FForm.VertScrollBar.Range, 'as far as the panel');
  Chk.IsTrue(Assigned(Bars(True)), 'the bar is there');
  Chk.AreEqual(400, Round(Bars(True).Left + Bars(True).Width), 'at the right edge');

  FForm.VertScrollBar.Position := 200;
  Chk.AreEqual(-190, Round(Panel.Top), 'moved up');
  Chk.AreEqual(910, FForm.VertScrollBar.Range, 'the range is as it was');
  Chk.AreEqual(400, Round(Bars(True).Left + Bars(True).Width), 'the bar stays');
  Chk.AreEqual(0, Round(Bars(True).Top));

  FForm.VertScrollBar.Position := 5000;
  Chk.AreEqual(610, FForm.VertScrollBar.Position, 'to its end');
  Chk.AreEqual(300, Round(Panel.Top + Panel.Height), 'whose end is at the bottom');
end;

procedure TFormScrollTests.Child_FollowsChanges;
begin
  var Panel := AddPanel(0, 0, 50, 50);
  Panel.Top := 700;
  Chk.AreEqual(750, FForm.VertScrollBar.Range, 'moved');
  FForm.VertScrollBar.Position := 450;
  Panel.Height := 20;
  Chk.AreEqual(720, FForm.VertScrollBar.Range, 'smaller');
  Chk.AreEqual(420, FForm.VertScrollBar.Position, 'the position is pulled in');
  Panel.Visible := False;
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible, 'hidden');
  Panel.Visible := True;
  Chk.IsTrue(FForm.VertScrollBar.IsScrollBarVisible, 'shown');
  Panel.Free;
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible, 'freed');
  Chk.IsFalse(Assigned(Bars(True)), 'and no bar on the screen');
end;

procedure TFormScrollTests.OneBar_MayNeedTheOther;
begin
  { as wide as the form: beside the vertical bar it no longer fits }
  AddPanel(0, 0, 400, 900);
  Chk.IsTrue(FForm.VertScrollBar.IsScrollBarVisible);
  Chk.IsTrue(FForm.HorzScrollBar.IsScrollBarVisible);
  FForm.HorzScrollBar.Position := 1000;
  Chk.AreEqual(BarWidth, FForm.HorzScrollBar.Position, 'by the width of the bar');
end;

procedure TFormScrollTests.TurnedOff_GoesBack;
begin
  var Panel := AddPanel(10, 10, 100, 900);
  var Top := AddPanel(0, 0, 10, 30, alTop);
  FForm.VertScrollBar.Position := 200;
  Chk.AreEqual(-200, Round(Top.Top));
  FForm.AutoScroll := False;
  Chk.AreEqual(10, Round(Panel.Top), 'where it was');
  Chk.AreEqual(0, Round(Top.Top));
  Chk.AreEqual(400, Round(Top.Width), 'the bar''s room is free again');
  Chk.IsFalse(Assigned(Bars(True)));
  FForm.AutoScroll := True;
  Chk.IsTrue(FForm.VertScrollBar.IsScrollBarVisible, 'on again');
  Chk.AreEqual(910, FForm.VertScrollBar.Range);
end;

procedure TFormScrollTests.Aligned_StaysBesideTheBar;
begin
  var Top := AddPanel(0, 0, 10, 40, alTop);
  var Client := AddPanel(0, 0, 10, 10, alClient);
  AddPanel(10, 100, 100, 800);
  Chk.AreEqual(400 - BarWidth, Round(Top.Width), 'the top one');
  Chk.AreEqual(400 - BarWidth, Round(Client.Width), 'the client one');
  Chk.AreEqual(260, Round(Client.Height));
  FForm.VertScrollBar.Position := 100;
  Chk.AreEqual(-100, Round(Top.Top), 'it goes with the content');
  Chk.AreEqual(-60, Round(Client.Top));
end;

procedure TFormScrollTests.Anchored_StaysBesideTheBar;
begin
  var Right := AddPanel(340, 10, 60, 30);
  Right.Anchors := [akTop, akRight];
  var Wide := AddPanel(10, 50, 390, 30);
  Wide.Anchors := [akLeft, akTop, akRight];
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible);
  var Tall := AddPanel(10, 100, 50, 900);
  Chk.AreEqual(400 - BarWidth, Round(Right.Left + Right.Width), 'beside the bar');
  Chk.AreEqual(400 - BarWidth, Round(Wide.Left + Wide.Width));
  Chk.IsFalse(FForm.HorzScrollBar.IsScrollBarVisible, 'no need to go sideways');
  Tall.Height := 50;
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible);
  Chk.AreEqual(400, Round(Right.Left + Right.Width), 'back at the edge');
  Chk.AreEqual(390, Round(Wide.Width));
end;

procedure TFormScrollTests.StatusBar_KeepsItsPlace;
begin
  var Bar := TStatusBar.Create(FForm);
  Bar.Parent := FForm;
  var Panel := AddPanel(0, 0, 100, 900);
  Chk.AreEqual(400, Round(Bar.Width), 'as wide as the form');
  Chk.AreEqual(300, Round(Bar.Top + Bar.Height));
  Chk.AreEqual(Round(Bar.Top), Round(Bars(True).Top + Bars(True).Height), 'the scroll bar ends above it');
  FForm.VertScrollBar.Position := 5000;
  Chk.AreEqual(300, Round(Bar.Top + Bar.Height), 'it stays');
  Chk.AreEqual(Round(Bar.Top), Round(Panel.Top + Panel.Height), 'the content ends above it');
end;

procedure TFormScrollTests.KeepsPlace_ForAnyBar;
begin
  AddPanel(0, 40, 100, 860);
  var Top := AddPanel(0, 0, 10, 40, alTop);
  Top.KeepsPlace := True;
  FForm.VertScrollBar.Position := 100;
  FForm.Realign;
  Chk.AreEqual(0, Round(Top.Top), 'it stays');
  Chk.AreEqual(400, Round(Top.Width), 'over the bar');
  Chk.AreEqual(40, Round(Bars(True).Top), 'which begins under it');
end;

procedure TFormScrollTests.UnderTheStatusBar_IsNotHit;
begin
  var Bar := TStatusBar.Create(FForm);
  Bar.Parent := FForm;
  var Panel := AddPanel(0, 0, 100, 900);
  Panel.BringToFront;
  Chk.IsTrue(FForm.ControlAt(50, 100) = Vcl.WinControls.TControl(Panel), 'in the content');
  Chk.IsTrue(FForm.ControlAt(50, 295) = Vcl.WinControls.TControl(Bar), 'on the status bar');
end;

procedure TFormScrollTests.Bar_ValuesFromBefore;
begin
  FForm.AutoScroll := False;
  FForm.VertScrollBar.Range := 1000;
  FForm.VertScrollBar.Position := 300;
  FForm.HorzScrollBar.Visible := False;
  var Panel := AddPanel(0, 0, 700, 50);
  FForm.AutoScroll := True;
  Chk.AreEqual(1000, FForm.VertScrollBar.Range);
  Chk.AreEqual(300, FForm.VertScrollBar.Position, 'it begins where it was put');
  Chk.AreEqual(-300, Round(Panel.Top));
  Chk.IsFalse(FForm.HorzScrollBar.IsScrollBarVisible, 'no bar sideways');
  FForm.AutoScroll := False;
  Chk.AreEqual(1000, FForm.VertScrollBar.Range, 'the values are kept');
  Chk.IsFalse(FForm.HorzScrollBar.Visible);
  Chk.AreEqual(0, Round(Panel.Top));
end;

procedure TFormScrollTests.Bar_RangeMarginVisible;
begin
  AddPanel(0, 0, 100, 500);
  FForm.VertScrollBar.Margin := 20;
  Chk.AreEqual(520, FForm.VertScrollBar.Range, 'the margin after the last one');
  FForm.VertScrollBar.Range := 800;
  Chk.AreEqual(800, FForm.VertScrollBar.Range, 'at least this');
  FForm.VertScrollBar.Visible := False;
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible);
  Chk.IsFalse(Assigned(Bars(True)));
  FForm.VertScrollBar.Visible := True;
  Chk.IsTrue(Assigned(Bars(True)));
end;

procedure TFormScrollTests.Resized_FollowsTheSize;
begin
  var Panel := AddPanel(0, 0, 100, 500);
  FForm.VertScrollBar.Position := 200;
  FForm.ClientHeight := 400;
  Chk.AreEqual(100, FForm.VertScrollBar.Position, 'no emptiness under the content');
  Chk.AreEqual(-100, Round(Panel.Top));
  FForm.ClientHeight := 600;
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible, 'all of it fits');
  Chk.AreEqual(0, Round(Panel.Top));
  FForm.ClientHeight := 200;
  Chk.IsTrue(FForm.VertScrollBar.IsScrollBarVisible);
end;

procedure TFormScrollTests.Wheel_Scrolls;
begin
  AddPanel(0, 0, 900, 900);
  Wheel(50, 50, -WHEEL_DELTA);
  Chk.AreEqual(40, FForm.VertScrollBar.Position, 'over a panel');
  Wheel(50, 50, -WHEEL_DELTA, MK_SHIFT);
  Chk.AreEqual(40, FForm.HorzScrollBar.Position, 'Shift: sideways');
  Wheel(50, 50, WHEEL_DELTA);
  Chk.AreEqual(0, FForm.VertScrollBar.Position);
end;

procedure TFormScrollTests.Wheel_OverALabel;
begin
  AddPanel(200, 0, 10, 900);
  var Text := TLabel.Create(FForm);
  Text.Parent := FForm;
  Text.AutoSize := False;
  Text.SetBounds(10, 10, 150, 150);
  Text.Caption := 'wheel';
  Wheel(50, 50, -WHEEL_DELTA);
  Chk.AreEqual(40, FForm.VertScrollBar.Position, 'over a label');
  Wheel(300, 200, -WHEEL_DELTA);
  Chk.AreEqual(80, FForm.VertScrollBar.Position, 'over nothing');
end;

procedure TFormScrollTests.Wheel_InnerBoxFirst;
begin
  AddPanel(300, 0, 10, 900);
  var Box := TScrollBox.Create(FForm);
  Box.Parent := FForm;
  Box.SetBounds(0, 0, 200, 280);
  var Inside := TPanel.Create(FForm);
  Inside.Parent := Box;
  Inside.SetBounds(0, 0, 100, 380);
  { its first paint makes its handle, and only then its content is measured }
  Application.ProcessMessages;
  Wheel(50, 50, -WHEEL_DELTA);
  Chk.IsTrue(Box.ScrollTop > 0, Format('the box: %d of %d, the form at %d', [Box.ScrollTop, Box.MaxScrollTop,
    FForm.VertScrollBar.Position]));
  Chk.AreEqual(0, FForm.VertScrollBar.Position, 'not the form');
end;

procedure TFormScrollTests.PageKeys_Scroll;

  procedure Key(AKey: Word);
  begin
    SendMessage(FForm.Handle, WM_KEYDOWN, AKey, 0);
    SendMessage(FForm.Handle, WM_KEYUP, AKey, 0);
  end;

begin
  AddPanel(300, 0, 10, 2000);
  Key(VK_NEXT);
  Chk.AreEqual(FForm.ClientHeight, FForm.VertScrollBar.Position, 'no field has the focus');
  Key(VK_PRIOR);
  Chk.AreEqual(0, FForm.VertScrollBar.Position);

  var Field := AddEdit(FForm, 10, 10);
  Field.SetFocus;
  Key(VK_NEXT);
  Chk.AreEqual(FForm.ClientHeight, FForm.VertScrollBar.Position, 'from a field');
  Chk.IsTrue(Field.Focused);
  FForm.VertScrollBar.Position := 0;

  var Button := TButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(10, 50, 80, 30);
  Button.SetFocus;
  Key(VK_NEXT);
  Chk.AreEqual(FForm.ClientHeight, FForm.VertScrollBar.Position, 'from a button');
  FForm.VertScrollBar.Position := 0;

  { its own keys }
  var Memo := TMemo.Create(FForm);
  Memo.Parent := FForm;
  Memo.SetBounds(10, 90, 200, 80);
  Memo.SetFocus;
  Key(VK_NEXT);
  Chk.AreEqual(0, FForm.VertScrollBar.Position, 'a memo pages itself');

  { the box around the field, not the form }
  var Box := TScrollBox.Create(FForm);
  Box.Parent := FForm;
  Box.SetBounds(10, 180, 200, 100);
  var Tall := TPanel.Create(FForm);
  Tall.Parent := Box;
  Tall.SetBounds(150, 0, 10, 900);
  { shown: it knows its size and that of its content }
  Application.ProcessMessages;
  AddEdit(Box, 5, 5).SetFocus;
  Key(VK_NEXT);
  Chk.AreEqual(Box.ClientHeight, Box.ScrollTop, 'the box');
  Chk.AreEqual(0, FForm.VertScrollBar.Position, 'and not the form');
end;

procedure TFormScrollTests.Bar_DraggedByTheMouse;
begin
  AddPanel(0, 0, 100, 900);
  var X := 400 - BarWidth div 2;
  Mouse(WM_MOUSEMOVE, X, 40);
  Mouse(WM_LBUTTONDOWN, X, 40, MK_LBUTTON);
  Mouse(WM_MOUSEMOVE, X, 100, MK_LBUTTON);
  var Dragged := FForm.VertScrollBar.Position;
  Chk.IsTrue(Dragged > 100, Format('dragged to %d', [Dragged]));
  Mouse(WM_LBUTTONUP, X, 100);
  Mouse(WM_MOUSEMOVE, X, 200);
  Chk.AreEqual(Dragged, FForm.VertScrollBar.Position, 'let go');
end;

procedure TFormScrollTests.Focus_IsFollowed;
begin
  var First := AddEdit(FForm, 10, 10);
  var Last := AddEdit(FForm, 10, 800);
  First.SetFocus;
  Chk.AreEqual(0, FForm.VertScrollBar.Position);
  Last.SetFocus;
  Chk.IsTrue((Last.Top >= 0) and (Last.Top + Last.Height <= 300), Format('the last one is seen, at %d', [Round(Last.Top)]));
  First.SetFocus;
  Chk.AreEqual(10, Round(First.Top) + FForm.VertScrollBar.Position);
  Chk.IsTrue(First.Top >= 0, 'the first one is seen');
end;

procedure TFormScrollTests.Focus_ByTheMouseStays;
begin
  var Cut := AddEdit(FForm, 10, 285);
  AddPanel(200, 0, 10, 900);
  Mouse(WM_LBUTTONDOWN, 20, 290, MK_LBUTTON);
  Mouse(WM_LBUTTONUP, 20, 290);
  Chk.IsTrue(Cut.Focused, 'it has the focus');
  Chk.AreEqual(0, FForm.VertScrollBar.Position, 'under the pointer it stays');
end;

procedure TFormScrollTests.ScrollInView_ShowsIt;
begin
  var Holder := AddPanel(0, 400, 300, 400);
  var Edit := AddEdit(Holder, 10, 200);
  FForm.ScrollInView(Edit);
  Chk.AreEqual(600 + Round(Edit.Height) - 300, FForm.VertScrollBar.Position, 'its bottom at the bottom');
  FForm.VertScrollBar.Position := 0;
  FForm.VertScrollBar.Margin := 10;
  FForm.ScrollInView(Edit);
  Chk.AreEqual(610 + Round(Edit.Height) - 300, FForm.VertScrollBar.Position, 'with the margin');
end;

procedure TFormScrollTests.ContentPanel_Scrolls;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    Dialog.ClientWidth := 400;
    Dialog.ClientHeight := 300;
    Dialog.AutoScroll := True;
    var Bottom := TPanel.Create(Dialog);
    Bottom.Height := 40;
    Bottom.Align := alBottom;
    Bottom.KeepsPlace := True;
    Bottom.Parent := Dialog.ContentPanel;
    var Panel := TPanel.Create(Dialog);
    Panel.Parent := Dialog.ContentPanel;
    Panel.SetBounds(0, 0, 100, 900);
    Dialog.Show;
    Application.ProcessMessages;
    Chk.IsTrue(Dialog.VertScrollBar.IsScrollBarVisible);
    var StaysAt := Round(Bottom.Top);
    Dialog.VertScrollBar.Position := 5000;
    Chk.AreEqual(StaysAt, Round(Bottom.Top), 'the bottom stays');
    Chk.IsTrue(Abs(Round(Panel.Top + Panel.Height) - StaysAt) <= Dialog.ContentPanel.Padding.Bottom,
      Format('the content ends above it: %d of %d', [Round(Panel.Top + Panel.Height), StaysAt]));
  finally
    Dialog.Free;
  end;
end;

procedure TFormScrollTests.MdiForm_DoesNot;
begin
  AddPanel(0, 0, 100, 900);
  FForm.FormStyle := fsMDIForm;
  Chk.IsFalse(FForm.VertScrollBar.IsScrollBarVisible, 'the MDI form');
  FForm.FormStyle := fsNormal;
  Chk.IsTrue(FForm.VertScrollBar.IsScrollBarVisible, 'an ordinary one again');
end;

procedure TFormScrollTests.MdiChild_Scrolls;
begin
  FForm.AutoScroll := False;
  FForm.FormStyle := fsMDIForm;
  var Child := TForm.CreateNew(FForm);
  Child.AutoScroll := True;
  var Panel := TPanel.Create(Child);
  Panel.Parent := Child;
  Panel.SetBounds(0, 0, 100, 900);
  Child.FormStyle := fsMDIChild;
  Child.Show;
  Application.ProcessMessages;
  Chk.IsTrue(Child.VertScrollBar.IsScrollBarVisible);
  Child.VertScrollBar.Position := 5000;
  Chk.AreEqual(Child.ClientHeight, Round(Panel.Top + Panel.Height), 'to its end');
end;

procedure TFormScrollTests.InAPanel_Scrolls;
begin
  FForm.AutoScroll := False;
  var Holder := AddPanel(0, 0, 200, 200);
  var Inner := TForm.CreateNew(FForm);
  Inner.AutoScroll := True;
  Inner.BorderStyle := bsNone;
  Inner.Parent := Holder;
  Inner.Align := alClient;
  var Panel := TPanel.Create(Inner);
  Panel.Parent := Inner;
  Panel.SetBounds(0, 0, 100, 900);
  Inner.Visible := True;
  Application.ProcessMessages;
  Chk.IsTrue(Inner.VertScrollBar.IsScrollBarVisible);
  Wheel(50, 50, -WHEEL_DELTA);
  Chk.AreEqual(40, Inner.VertScrollBar.Position, 'by the wheel');
  Inner.VertScrollBar.Position := 5000;
  Chk.AreEqual(Inner.ClientHeight, Round(Panel.Top + Panel.Height), 'to its end');
end;

procedure TFormScrollTests.InTheFormFile_IsWritten;
begin
  FForm.AutoScroll := False;
  var Text := SaveFormFile(FForm);
  Chk.IsFalse(Text.Contains('Scroll'), 'nothing of it when it was not set');
  FForm.AutoScroll := True;
  FForm.VertScrollBar.Range := 700;
  Text := SaveFormFile(FForm);
  Chk.IsTrue(Text.Contains('AutoScroll = true'), 'AutoScroll');
  Chk.IsTrue(Text.Contains('Range = 700'), 'the range');
  Chk.IsFalse(Text.Contains('HorzScrollBar'), 'the other bar was not set');
end;

initialization
  RegisterTest(TFormScrollTests);

end.
