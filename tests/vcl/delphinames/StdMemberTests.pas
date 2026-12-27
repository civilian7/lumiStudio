/// <summary>Members of the standard controls that Delphi code uses, each by what it does and not by its name alone.</summary>
unit StdMemberTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Base.Forms,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Vcl.Styles,
  Vcl.Edit,
  Vcl.Panel,
  Vcl.PageControl,
  Vcl.ScrollBox,
  Vcl.RangeControls,
  Vcl.UpDown,
  Vcl.StatusBar,
  Vcl.RadioGroup,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.ComboBox,
  Vcl.Menus,
  Vcl.Bar,
  Vcl.Bar.Popup;
{$ENDREGION}

type
  TStdMemberTests = class(TTestCase)
  private
    FForm: TForm;
    FBefore: TColorScheme;
    FCalls: Integer;
    FMenu: TPopupMenu;
    FMenuRect: TRect;
    FDrawn: TRect;
    FHighlighted: Boolean;
    procedure Place(AControl: TWinControl; AWidth, AHeight: Integer);
    function  Shot: TBitmap;
    { how many pixels of ARect are close to AColor }
    function  Count(APicture: TBitmap; const ARect: TRect; AColor: TColor): Integer;
    { how many pixels of the two pictures differ in ARect }
    function  Differ(AOne, AOther: TBitmap; const ARect: TRect): Integer;
    procedure DrawPanel(AStatusBar: TStatusBar; APanel: TStatusPanel; const ARect: TRect);
    procedure ActiveChanged(ASender: TObject);
    procedure MeasureItem(ASender: TObject; ACanvas: TCanvas; var AWidth, AHeight: Integer);
    procedure DrawItem(ASender: TObject; ACanvas: TCanvas; ARect: TRect; ASelected: Boolean);
    procedure LookAtTheMenu(ASender: TObject);
    procedure ShowMenu(AX, AY: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ProgressBar_VerticalFillsFromTheBottom;
    procedure ProgressBar_MarqueeIsIndeterminate;
    procedure Form_PixelsPerInch;
    procedure Form_TransparentColorIsOnTheWindow;
    procedure Screen_TellsTheActiveForm;
    procedure RightToLeft_IsNever;
    procedure Application_Hints;
    procedure TabSheet_PageIndexMovesIt;
    procedure TabSheet_PageControlMovesIt;
    procedure TabSheet_HighlightedIsFilled;
    procedure Panel_BevelOuterIsTheBorder;
    procedure Panel_BevelsAreSeen;
    procedure Panel_ShowCaptionHidesIt;
    procedure ListBox_ItemAtPos;
    procedure ListBox_TabWidth;
    procedure ScrollBox_AutoScroll;
    procedure ScrollBox_ScrollInView;
    procedure ScrollBox_Margin;
    procedure ListView_MakeVisible;
    procedure ListView_AlphaSort;
    procedure ListView_ItemFocused;
    procedure ComboBox_AutoComplete;
    procedure Edit_SetTextBuf;
    procedure UpDown_Thousands;
    procedure StatusPanel_StyleAndBevel;
    procedure RadioGroup_Buttons;
    procedure PopupMenu_Alignment;
    procedure Menu_OwnerDraw;
    procedure MenuBar_OwnerDraw;
    procedure NaturalNumber_IsThere;
  end;

implementation

procedure TStdMemberTests.SetUp;
begin
  FBefore := Vcl.Base.Forms.Application.ColorScheme;
  Vcl.Base.Forms.Application.ColorScheme := csLight;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
  FCalls := 0;
end;

procedure TStdMemberTests.TearDown;
begin
  FreeAndNil(FMenu);
  FreeAndNil(FForm);
  Vcl.Base.Forms.Application.ColorScheme := FBefore;
end;

procedure TStdMemberTests.Place(AControl: TWinControl; AWidth, AHeight: Integer);
begin
  AControl.Parent := FForm;
  AControl.SetBounds(20, 40, AWidth, AHeight);
  FForm.HandleNeeded;
end;

function TStdMemberTests.Shot: TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(FForm.Width, FForm.Height);
  FForm.HandleNeeded;
  FForm.PaintTo(Result.Canvas, 0, 0);
end;

function TStdMemberTests.Count(APicture: TBitmap; const ARect: TRect; AColor: TColor): Integer;
begin
  Result := 0;
  var Wanted := ColorToRGB(AColor);
  for var Y := ARect.Top to ARect.Bottom - 1 do
    for var X := ARect.Left to ARect.Right - 1 do
    begin
      var Dot := ColorToRGB(APicture.Canvas.Pixels[X, Y]);
      var Far := 0;
      for var Shift in [0, 8, 16] do
        Far := Far + Abs(((Dot shr Shift) and $FF) - ((Wanted shr Shift) and $FF));
      if Far < 30 then
        Inc(Result);
    end;
end;

function TStdMemberTests.Differ(AOne, AOther: TBitmap; const ARect: TRect): Integer;
begin
  Result := 0;
  for var Y := ARect.Top to ARect.Bottom - 1 do
    for var X := ARect.Left to ARect.Right - 1 do
      if AOne.Canvas.Pixels[X, Y] <> AOther.Canvas.Pixels[X, Y] then
        Inc(Result);
end;

procedure TStdMemberTests.ProgressBar_VerticalFillsFromTheBottom;
begin
  var Bar := TProgressBar.Create(FForm);
  AssertTrue('horizontal at first', Bar.Orientation = pbHorizontal);
  Place(Bar, 30, 200);
  Bar.Orientation := pbVertical;
  AssertEquals('the size stays', 200, Bar.Height);

  Bar.Position := 0;
  var Empty := Shot;
  Bar.Position := 30;
  var Part := Shot;
  try
    AssertEquals('nothing at the top', 0, Differ(Empty, Part, Rect(30, 50, 40, 150)));
    AssertTrue('the bottom is filled', Differ(Empty, Part, Rect(30, 200, 40, 225)) > 200);
  finally
    Part.Free;
    Empty.Free;
  end;
end;

procedure TStdMemberTests.ProgressBar_MarqueeIsIndeterminate;
begin
  var Bar := TProgressBar.Create(FForm);
  AssertTrue(Bar.Style = pbstNormal);
  Bar.Style := pbstMarquee;
  AssertTrue(Bar.Indeterminate);
  Bar.Style := pbstNormal;
  AssertFalse(Bar.Indeterminate);
end;

procedure TStdMemberTests.Form_PixelsPerInch;
begin
  AssertEquals(96, FForm.PixelsPerInch);
end;

procedure TStdMemberTests.Form_TransparentColorIsOnTheWindow;
begin
  AssertFalse('off at first', FForm.TransparentColor);
  FForm.TransparentColorValue := clFuchsia;
  FForm.TransparentColor := True;
  FForm.HandleNeeded;

  var Key: COLORREF := 0;
  var Alpha: Byte := 0;
  var Flags: DWORD := 0;
  AssertTrue('layered', GetLayeredWindowAttributes(FForm.Handle, Key, Alpha, Flags));
  AssertTrue('by color', (Flags and LWA_COLORKEY) <> 0);
  AssertEquals('that color', Integer(ColorToRGB(clFuchsia)), Integer(Key));

  FForm.TransparentColor := False;
  AssertEquals('gone', 0, Integer(GetWindowLong(FForm.Handle, GWL_EXSTYLE) and WS_EX_LAYERED));
end;

procedure TStdMemberTests.ActiveChanged(ASender: TObject);
begin
  Inc(FCalls);
  Chk.IsTrue(ASender = Screen, 'the sender is the screen');
end;

procedure TStdMemberTests.Screen_TellsTheActiveForm;
begin
  Screen.OnActiveFormChange := ActiveChanged;
  try
    FForm.Show;
    SendMessage(FForm.Handle, WM_ACTIVATE, WA_ACTIVE, 0);
    AssertTrue('told', FCalls > 0);
    var Before := FCalls;
    SendMessage(FForm.Handle, WM_ACTIVATE, WA_ACTIVE, 0);
    AssertEquals('once for a form', Before, FCalls);
  finally
    Screen.OnActiveFormChange := nil;
  end;
end;

procedure TStdMemberTests.RightToLeft_IsNever;
begin
  var Edit := TEdit.Create(FForm);
  AssertFalse(Edit.IsRightToLeft);
  AssertFalse(Edit.UseRightToLeftAlignment);
  AssertTrue(Application.BiDiMode = bdLeftToRight);
end;

procedure TStdMemberTests.Application_Hints;
begin
  AssertTrue(Application.ShowHint);
  var Before := Application.HintColor;
  Application.HintColor := clYellow;
  AssertEquals(Integer(clYellow), Integer(Application.HintColor));
  Application.HintColor := Before;
end;

procedure TStdMemberTests.TabSheet_PageIndexMovesIt;
begin
  var Pages := TPageControl.Create(FForm);
  Place(Pages, 400, 200);
  var Sheets: array[0..2] of TPageTabSheet;
  for var I := 0 to 2 do
  begin
    Sheets[I] := TPageTabSheet.Create(FForm);
    Sheets[I].Caption := 'Page ' + I.ToString;
    Sheets[I].PageControl := Pages;
  end;

  AssertEquals(3, Pages.PageCount);
  Pages.ActivePage := Sheets[1];
  Sheets[2].PageIndex := 0;
  AssertTrue('moved', Pages.Pages[0] = Sheets[2]);
  AssertEquals(0, Sheets[2].PageIndex);
  AssertTrue('the active page stays', Pages.ActivePage = Sheets[1]);

  for var Wrong in [-1, 3] do
  begin
    var Refused := False;
    try
      Sheets[0].PageIndex := Wrong;
    except
      on EListError do
        Refused := True;
    end;
    AssertTrue('out of range', Refused);
  end;
end;

procedure TStdMemberTests.TabSheet_PageControlMovesIt;
begin
  var One := TPageControl.Create(FForm);
  Place(One, 200, 150);
  var Other := TPageControl.Create(FForm);
  Other.Parent := FForm;
  Other.SetBounds(240, 40, 200, 150);

  var Sheet := TPageTabSheet.Create(FForm);
  Sheet.PageControl := One;
  AssertEquals(1, One.PageCount);
  AssertTrue('the first one shows', One.ActivePage = Sheet);
  Sheet.PageControl := Other;
  AssertEquals(0, One.PageCount);
  AssertTrue('in the other', Other.Pages[0] = Sheet);
  Sheet.PageControl := nil;
  AssertEquals(0, Other.PageCount);
  AssertEquals(-1, Sheet.PageIndex);
  Sheet.Free;
end;

procedure TStdMemberTests.TabSheet_HighlightedIsFilled;
begin
  var Pages := TPageControl.Create(FForm);
  Place(Pages, 400, 200);
  var Sheets: array[0..1] of TPageTabSheet;
  for var I := 0 to 1 do
  begin
    Sheets[I] := TPageTabSheet.Create(FForm);
    Sheets[I].Caption := 'Page ' + I.ToString;
    Sheets[I].PageControl := Pages;
  end;
  Pages.ActivePage := Sheets[0];

  var Before := Shot;
  Sheets[1].Highlighted := True;
  var After := Shot;
  try
    AssertTrue('seen though it is not the active one', Differ(Before, After, Rect(20, 40, 420, 75)) > 300);
  finally
    After.Free;
    Before.Free;
  end;
end;

procedure TStdMemberTests.Panel_BevelOuterIsTheBorder;
begin
  var Panel := TPanel.Create(FForm);
  AssertTrue('none at first', Panel.BevelOuter = bvNone);
  AssertTrue('no inner one', Panel.BevelInner = bvNone);
  Panel.BevelOuter := bvRaised;
  AssertTrue('the border', Panel.Border.Visible);
  Panel.BevelOuter := bvNone;
  AssertFalse('no border', Panel.Border.Visible);
  Panel.BevelOuter := bvLowered;
  AssertTrue(Panel.Border.Visible);
  Panel.Border.Visible := False;
  AssertTrue('gone the other way', Panel.BevelOuter = bvNone);
end;

procedure TStdMemberTests.Panel_BevelsAreSeen;
begin
  var Panel := TPanel.Create(FForm);
  Place(Panel, 200, 100);
  var Area := Rect(20, 40, 220, 140);
  Panel.BevelOuter := bvRaised;
  var Raised := Shot;
  try
    for var Bevel in [bvNone, bvLowered, bvSpace] do
    begin
      Panel.BevelOuter := Bevel;
      var Other := Shot;
      AssertTrue('outer ' + Ord(Bevel).ToString, Differ(Raised, Other, Area) > 100);
      Other.Free;
    end;

    Panel.BevelOuter := bvRaised;
    Panel.BorderWidth := 5;
    for var Bevel in [bvLowered, bvRaised] do
    begin
      Panel.BevelInner := Bevel;
      var Other := Shot;
      AssertTrue('inner ' + Ord(Bevel).ToString, Differ(Raised, Other, Rect(24, 44, 216, 136)) > 100);
      Other.Free;
    end;

    var Child := TEdit.Create(FForm);
    Child.Parent := Panel;
    Child.Align := alTop;
    AssertEquals('a child is inside both', 7, Round(Child.Left));
  finally
    Raised.Free;
  end;
end;

procedure TStdMemberTests.Panel_ShowCaptionHidesIt;
begin
  var Panel := TPanel.Create(FForm);
  AssertTrue(Panel.ShowCaption);
  Place(Panel, 200, 100);
  var Bare := Shot;
  Panel.Caption := 'IIIIIIII';
  var Written := Shot;
  Panel.ShowCaption := False;
  var Hidden := Shot;
  try
    var Area := Rect(20, 40, 220, 140);
    AssertTrue('shown', Differ(Bare, Written, Area) > 20);
    AssertEquals('hidden', 0, Differ(Bare, Hidden, Area));
    AssertEquals('kept', 'IIIIIIII', Panel.Caption);
  finally
    Hidden.Free;
    Written.Free;
    Bare.Free;
  end;
end;

procedure TStdMemberTests.ListBox_ItemAtPos;
begin
  var List := TListBox.Create(FForm);
  Place(List, 200, 200);
  for var I := 0 to 2 do
    List.Items.Add('Item ' + I.ToString);
  var Middle := List.ItemRect(1).CenterPoint;
  AssertEquals(1, List.ItemAtPos(Middle, True));
  AssertEquals(1, List.ItemAtPos(Middle, False));
  var Below := Point(10, List.ItemRect(2).Bottom + 20);
  AssertEquals('none there', -1, List.ItemAtPos(Below, True));
  AssertEquals('after the last', 3, List.ItemAtPos(Below, False));
  AssertEquals('outside', -1, List.ItemAtPos(Point(-5, 5), False));
  AssertEquals('outside', -1, List.ItemAtPos(Point(10, 500), False));
end;

procedure TStdMemberTests.ListBox_TabWidth;
begin
  var List := TListBox.Create(FForm);
  AssertEquals(0, List.TabWidth);
  Place(List, 300, 100);
  List.TabWidth := 80;
  List.Items.Add('I'#9'II');
  List.Items.Add('IIII'#9'II');
  var Picture := Shot;
  try
    { the second column starts at the same place on both lines: the rows are equal there }
    var First := List.ItemRect(0);
    var Second := List.ItemRect(1);
    var Different := 0;
    var Dark := 0;
    { without the lines around the rows }
    for var Y := 3 to First.Height - 4 do
      for var X := 90 to 200 do
      begin
        var Above := Picture.Canvas.Pixels[20 + X, 40 + First.Top + Y];
        if Above <> Picture.Canvas.Pixels[20 + X, 40 + Second.Top + Y] then
          Inc(Different);
        if Above <> Picture.Canvas.Pixels[20 + 250, 40 + First.Top + Y] then
          Inc(Dark);
      end;
    AssertEquals('in line', 0, Different);
    AssertTrue('there is a text', Dark > 5);
  finally
    Picture.Free;
  end;
end;

procedure TStdMemberTests.ScrollBox_AutoScroll;
begin
  var Box := TScrollBox.Create(FForm);
  Place(Box, 200, 100);
  AssertTrue(Box.AutoScroll);
  var Child := TPanel.Create(FForm);
  Child.Parent := Box;
  Child.SetBounds(0, 0, 50, 400);
  Box.VertScrollBar.Position := 100;
  AssertEquals(100, Box.VertScrollBar.Position);

  Box.AutoScroll := False;
  AssertEquals('back at the start', 0, Box.VertScrollBar.Position);
  AssertEquals('the child too', 0, Round(Child.Top));
  AssertFalse('no bar', Box.VertScrollBar.IsScrollBarVisible);
  Box.ScrollInView(Child);
  AssertEquals(0, Box.VertScrollBar.Position);

  Box.VertScrollBar.Range := 300;
  AssertEquals('the range given', 300, Box.VertScrollBar.Range);
  AssertTrue(Box.VertScrollBar.IsScrollBarVisible);
end;

procedure TStdMemberTests.ScrollBox_ScrollInView;
begin
  var Box := TScrollBox.Create(FForm);
  Place(Box, 200, 100);
  var Holder := TPanel.Create(FForm);
  Holder.Parent := Box;
  Holder.SetBounds(0, 100, 100, 300);
  var Edit := TEdit.Create(FForm);
  Edit.Parent := Holder;
  Edit.SetBounds(10, 100, 50, 20);

  Box.ScrollInView(Edit);
  AssertEquals('its bottom is at the bottom', 200 + Round(Edit.Height) - Box.ClientHeight, Box.VertScrollBar.Position);
  Box.VertScrollBar.Position := 280;
  Box.ScrollInView(Edit);
  AssertEquals('its top is at the top', 200, Box.VertScrollBar.Position);
  Box.VertScrollBar.Position := 180;
  Box.ScrollInView(Edit);
  AssertEquals('in view already', 180, Box.VertScrollBar.Position);
  Box.ScrollInView(Box.Parent);
  AssertEquals('not inside', 180, Box.VertScrollBar.Position);
end;

procedure TStdMemberTests.ScrollBox_Margin;
begin
  var Box := TScrollBox.Create(FForm);
  Place(Box, 200, 100);
  var Child := TPanel.Create(FForm);
  Child.Parent := Box;
  Child.SetBounds(0, 300, 50, 20);
  AssertEquals(320, Box.VertScrollBar.Range);
  Box.VertScrollBar.Margin := 15;
  AssertEquals('at the end of the range', 335, Box.VertScrollBar.Range);
  Box.ScrollInView(Child);
  AssertEquals('and beside the control', 335 - Box.ClientHeight, Box.VertScrollBar.Position);
  { a form's bar holds it }
  FForm.VertScrollBar.Margin := 8;
  AssertEquals(8, FForm.VertScrollBar.Margin);
end;

procedure TStdMemberTests.ListView_MakeVisible;
begin
  var View := TListView.Create(FForm);
  Place(View, 200, 150);
  for var I := 0 to 99 do
    View.Items.Add('Item ' + I.ToString);
  AssertTrue(View.Items[50].MakeVisible(False));
  AssertTrue('whole, at the bottom', View.ItemRect(50).Bottom <= View.ClientHeight);
  AssertTrue('and no further', View.ItemRect(51).Bottom > View.ClientHeight);
  View.ScrollTop := View.ScrollTop - 5;
  var Before := View.ScrollTop;
  View.Items[50].MakeVisible(True);
  AssertEquals('a part is enough', Before, View.ScrollTop);
  View.Items[50].MakeVisible(False);
  AssertTrue('not now', View.ScrollTop > Before);
end;

procedure TStdMemberTests.ListView_AlphaSort;
begin
  var View := TListView.Create(FForm);
  Place(View, 200, 150);
  for var Text in ['c', 'a', 'b'] do
    View.Items.Add(Text);
  View.Selected := View.Items[0];
  AssertTrue(View.AlphaSort);
  AssertEquals('abc', View.Items[0].Caption + View.Items[1].Caption + View.Items[2].Caption);
  AssertEquals('still the chosen one', 'c', View.Selected.Caption);
  AssertEquals('no mark on a header', -1, View.SortColumn);
end;

procedure TStdMemberTests.ListView_ItemFocused;
begin
  var View := TListView.Create(FForm);
  Place(View, 200, 150);
  AssertTrue(View.ItemFocused = nil);
  View.MultiSelect := True;
  for var Text in ['a', 'b', 'c'] do
    View.Items.Add(Text);
  View.Selected := View.Items[0];
  AssertTrue(View.ItemFocused = View.Items[0]);
  View.ItemFocused := View.Items[2];
  AssertTrue('moved', View.ItemFocused = View.Items[2]);
  AssertTrue('what is chosen stays', View.Selected = View.Items[0]);
  AssertFalse(View.Items[2].Selected);
end;

procedure TStdMemberTests.ComboBox_AutoComplete;
begin
  var Combo := TComboBox.Create(FForm);
  AssertTrue(Combo.AutoComplete);
  Combo.AutoComplete := False;
  AssertFalse('no list for what is typed', Combo.AutoFilter);
end;

procedure TStdMemberTests.Edit_SetTextBuf;
begin
  var Edit := TEdit.Create(FForm);
  Place(Edit, 100, 24);
  Edit.SetTextBuf('typed');
  AssertEquals('typed', Edit.Text);
  Edit.SetTextBuf(nil);
  AssertEquals('', Edit.Text);
end;

procedure TStdMemberTests.UpDown_Thousands;
begin
  var Edit := TEdit.Create(FForm);
  Place(Edit, 100, 24);
  var Buttons := TUpDown.Create(FForm);
  Buttons.Parent := FForm;
  Buttons.Max := 100000;
  Buttons.Associate := Edit;
  Buttons.Position := 12345;
  AssertEquals('as before', '12345', Edit.Text);
  Buttons.Thousands := True;
  AssertEquals('12' + FormatSettings.ThousandSeparator + '345', Edit.Text);
  AssertEquals('read back', 12345, Buttons.Position);
end;

procedure TStdMemberTests.DrawPanel(AStatusBar: TStatusBar; APanel: TStatusPanel; const ARect: TRect);
begin
  Inc(FCalls);
  AStatusBar.Canvas.Brush.Color := clRed;
  AStatusBar.Canvas.FillRect(ARect);
end;

procedure TStdMemberTests.StatusPanel_StyleAndBevel;
begin
  var Bar := TStatusBar.Create(FForm);
  Bar.Parent := FForm;
  var Panel := Bar.Panels.Add;
  Panel.Width := 100;
  Bar.Panels.Add.Text := 'x';
  AssertTrue(Panel.Style = psText);
  AssertTrue(Panel.Bevel = pbLowered);
  Bar.OnDrawPanel := DrawPanel;
  Panel.Style := psOwnerDraw;
  var Drawn := Shot;
  try
    AssertTrue('asked', FCalls > 0);
    AssertTrue('drawn', Count(Drawn, FForm.ClientRect, clRed) > 500);
    Panel.Bevel := pbNone;
    var Bare := Shot;
    AssertTrue('without the line', Differ(Drawn, Bare, FForm.ClientRect) > 5);
    Bare.Free;
  finally
    Drawn.Free;
  end;
end;

procedure TStdMemberTests.RadioGroup_Buttons;
begin
  var Group := TRadioGroup.Create(FForm);
  Place(Group, 200, 100);
  Group.Items.Add('One');
  Group.Items.Add('Two');
  Group.Buttons[1].Enabled := False;
  AssertEquals('Two', Group.Buttons[1].Caption);
  AssertTrue(Group.Buttons[0].Enabled);
  AssertFalse(Group.Buttons[1].Enabled);
end;

procedure TStdMemberTests.LookAtTheMenu(ASender: TObject);
begin
  if not HasActivePopup then
    Exit;
  FMenuRect := ActivePopupScreenRect;
  { a hidden desktop paints no window by itself }
  var Window := WindowFromPoint(FMenuRect.CenterPoint);
  if Window <> 0 then
    RedrawWindow(Window, nil, 0, RDW_INVALIDATE or RDW_UPDATENOW);
  CloseAllBarPopups;
end;

procedure TStdMemberTests.ShowMenu(AX, AY: Integer);
begin
  FForm.Show;
  var Timer := TTimer.Create(FForm);
  Timer.Interval := 100;
  Timer.OnTimer := LookAtTheMenu;
  Timer.Enabled := True;
  FMenuRect := TRect.Empty;
  FMenu.Popup(AX, AY);
  Timer.Free;
end;

procedure TStdMemberTests.PopupMenu_Alignment;
begin
  FMenu := NewPopupMenu(nil, 'M', paLeft, True, [NewItem('A long line of a menu', 0, False, True, nil, 0, '')]);
  { an unattended program puts its windows beside the desktop }
  var Unattended := Vcl.Base.Forms.Application.Unattended;
  Vcl.Base.Forms.Application.Unattended := False;
  try
    ShowMenu(400, 100);
    AssertEquals('left', 400, FMenuRect.Left);
    FMenu.Alignment := paRight;
    ShowMenu(400, 100);
    AssertTrue('right', Abs(FMenuRect.Right - 400) <= 1);
    FMenu.Alignment := paCenter;
    ShowMenu(400, 100);
    AssertTrue('in the middle', Abs(FMenuRect.CenterPoint.X - 400) <= 1);
  finally
    Vcl.Base.Forms.Application.Unattended := Unattended;
  end;
end;

procedure TStdMemberTests.MeasureItem(ASender: TObject; ACanvas: TCanvas; var AWidth, AHeight: Integer);
begin
  Chk.IsTrue(ACanvas.TextWidth('text') > 0, 'the canvas measures');
  Chk.IsTrue((AWidth > 0) and (AHeight > 0), 'the usual size comes');
  AWidth := 300;
  AHeight := 50;
end;

procedure TStdMemberTests.DrawItem(ASender: TObject; ACanvas: TCanvas; ARect: TRect; ASelected: Boolean);
begin
  Inc(FCalls);
  FDrawn := ARect;
  FHighlighted := FHighlighted or ASelected;
  ACanvas.Brush.Color := clRed;
  ACanvas.FillRect(ARect);
end;

procedure TStdMemberTests.Menu_OwnerDraw;
begin
  FMenu := NewPopupMenu(nil, 'M', paLeft, True, [NewItem('One', 0, False, True, nil, 0, ''),
    NewItem('Two', 0, False, True, nil, 0, '')]);
  FMenu.Items[0].OnMeasureItem := MeasureItem;
  FMenu.Items[0].OnDrawItem := DrawItem;
  ShowMenu(100, 100);
  AssertEquals('not without OwnerDraw', 0, FCalls);
  AssertTrue(FMenu.Items[0].Bounds.Height < 50);
  var Usual := FMenu.Items[1].Bounds.Height;

  FMenu.OwnerDraw := True;
  ShowMenu(100, 100);
  AssertTrue('drawn', FCalls > 0);
  AssertEquals('its height', 50, FDrawn.Height);
  AssertEquals('its width', 300, FDrawn.Width);
  AssertEquals('the other stays', Usual, FMenu.Items[1].Bounds.Height);
end;

procedure TStdMemberTests.MenuBar_OwnerDraw;
begin
  var Bar := TMenuBar.Create(FForm);
  Bar.Parent := FForm;
  Bar.Items.Add.Caption := 'File';
  Bar.Items.Add.Caption := 'Edit';
  Bar.Items[1].OnMeasureItem := MeasureItem;
  Bar.Items[1].OnDrawItem := DrawItem;
  Shot.Free;
  AssertEquals(0, FCalls);
  Bar.OwnerDraw := True;
  { the first one gives the bar its new width }
  Shot.Free;
  var Picture := Shot;
  try
    AssertTrue('drawn', FCalls > 0);
    AssertEquals('its width', 300, Bar.Items[1].Bounds.Width);
    AssertTrue('seen', Count(Picture, FForm.ClientRect, clRed) > 3000);
  finally
    Picture.Free;
  end;
end;

procedure TStdMemberTests.NaturalNumber_IsThere;
begin
  var Size: NaturalNumber := 30;
  AssertEquals(30, Size);
  AssertEquals(1, Low(NaturalNumber));
end;

initialization
  RegisterTest(TStdMemberTests);

end.
