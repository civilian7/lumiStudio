/// <summary>Members a Delphi unit that derives from a standard control uses, and what they have to do here.</summary>
unit ControlNamesTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.TypInfo,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Imaging.jpeg,
  Vcl.Svg,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Buttons,
  Vcl.ButtonTypes,
  Vcl.Panel,
  Vcl.WinXCtrls,
  Vcl.KeyCaptureEdit,
  Vcl.Menus,
  Vcl.Bar,
  Vcl.TabControl,
  Vcl.PageControl,
  Vcl.Themes,
  Vcl.FormFile,
  Vcl.FormFile.Design;
{$ENDREGION}

type
  TShoutingEdit = class(TEdit)
  protected
    function GetSelText: string; override;
  end;

  TShoutingMemo = class(TMemo)
  protected
    function GetSelText: string; override;
  end;

  { takes F2 before OnKeyDown hears of it }
  TKeyEdit = class(TEdit)
  private
    FAsked: Integer;
  protected
    function DoKeyDown(var Message: TWMKey): Boolean; override;
  end;

  TRedPanel = class(TCustomControl)
  protected
    procedure Paint; override;
    function PaintsWithGdi: Boolean; override;
  end;

  TChildPainter = class(TCustomControl)
  private
    FState: TControlState;
  protected
    procedure Paint; override;
  public
    procedure DrawChildren(ADC: HDC; AFirst: TControl);
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  end;

  { lets its parent show through, as an old button does }
  TSeeThrough = class(TCustomControl)
  private
    FDrawn: Boolean;
  protected
    procedure Paint; override;
    function PaintsWithGdi: Boolean; override;
  end;

  TPagesAccess = class(TPageControl);

  TControlNamesTests = class(TTestCase)
  private
    FForm: TForm;
    FTold: string;
    FIsRefusing: Boolean;
    procedure Changing(Sender: TObject; var AllowChange: Boolean);
    procedure Changed(Sender: TObject);
    procedure TabChanged(Sender: TObject; NewIndex: Integer);
    procedure Clicked(Sender: TObject);
    procedure KeyWasPressed(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure PopsUp(Sender: TObject);
    function NewPages: TPageControl;
    { the form has a target once it was painted }
    procedure PaintForm;
    function Shot(AControl: TCustomWinControl): TBitmap;
    { the first and last column that is not the button's ground }
    procedure InkOf(AControl: TCustomWinControl; out AFirst, ALast: Integer);
    procedure PlaceField(AControl: TCustomWinControl);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { TPageControl showed its ancestor's OnChange and never called it (2026-12-27) }
    procedure PageChange_IsTheUsers;
    procedure PageChanging_Refuses;
    procedure PageTabs_HaveDelphisSizes;
    procedure ParentLook_CanBePublished;
    procedure ParentLook_IsTheControlsOwn;
    procedure TabSizes_AreReadFromAFormFile;
    procedure TabSizes_LumisNamesWinInAnyOrder;
    procedure GetSelText_IsWhatIsRead;
    procedure DoKeyDown_IsAsked;
    { and the form's OnKeyDown set from outside was the platform's, which KeyPreview does not call }
    procedure DoKeyDown_AfterTheFormsPreview;
    procedure PaintControls_DrawsTheChildren;
    procedure Transparent_IsTheGraphics;
    procedure AutoPopup_Off;
    procedure ButtonMargin_MovesThePicture;
    procedure ButtonSpacing_IsBetween;
    procedure ButtonDefaults_LookTheSame;
    procedure BorderStyle_IsOneType;
    procedure BorderStyle_InTheForm;
    procedure ScreenFonts_AreWindows;
    procedure DefocusControl_TakesTheFocus;
    procedure ControlState_FollowsTheButton;
    procedure ControlState_WhileItIsCopied;
    procedure TransparentStretchBlt_UsesTheMask;
    procedure StyleColors_AreTheSystems;
    procedure ParentBackground_IsWhatTheParentPaints;
    procedure ParentBackground_OnlyIfTransparent;
  end;

implementation

function TShoutingEdit.GetSelText: string;
begin
  Result := inherited GetSelText.ToUpper + '!';
end;

function TShoutingMemo.GetSelText: string;
begin
  Result := inherited GetSelText.ToUpper + '!';
end;

function TKeyEdit.DoKeyDown(var Message: TWMKey): Boolean;
begin
  Inc(FAsked);
  if Message.CharCode = VK_F2 then
    Exit(True);
  Result := inherited DoKeyDown(Message);
end;

function TRedPanel.PaintsWithGdi: Boolean;
begin
  Result := True;
end;

procedure TRedPanel.Paint;
begin
  Canvas.Brush.Color := clRed;
  Canvas.FillRect(ClientRect);
  Canvas.Brush.Color := clBlue;
  Canvas.FillRect(Rect(50, 0, 60, Height));
end;

procedure TChildPainter.Paint;
begin
  FState := ControlState;
end;

procedure TChildPainter.DrawChildren(ADC: HDC; AFirst: TControl);
begin
  PaintControls(ADC, AFirst);
end;

procedure TChildPainter.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  FState := ControlState;
end;

function TSeeThrough.PaintsWithGdi: Boolean;
begin
  Result := True;
end;

procedure TSeeThrough.Paint;
begin
  FDrawn := StyleServices.DrawParentBackground(Handle, Canvas.Handle, nil, False);
end;

{ TControlNamesTests }

procedure TControlNamesTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
  FTold := '';
  FIsRefusing := False;
end;

procedure TControlNamesTests.TearDown;
begin
  FForm.Free;
end;

procedure TControlNamesTests.Changing(Sender: TObject; var AllowChange: Boolean);
begin
  FTold := FTold + 'ask ';
  AllowChange := not FIsRefusing;
end;

procedure TControlNamesTests.Changed(Sender: TObject);
begin
  FTold := FTold + 'change ';
end;

procedure TControlNamesTests.TabChanged(Sender: TObject; NewIndex: Integer);
begin
  FTold := FTold + 'tab ';
end;

procedure TControlNamesTests.Clicked(Sender: TObject);
begin
  FTold := FTold + 'click ';
end;

procedure TControlNamesTests.KeyWasPressed(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Sender = FForm then
    FTold := FTold + 'form '
  else
    FTold := FTold + 'control ';
end;

procedure TControlNamesTests.PopsUp(Sender: TObject);
begin
  FTold := FTold + 'popup ';
end;

function TControlNamesTests.NewPages: TPageControl;
begin
  Result := TPageControl.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(0, 0, 400, 300);
  Result.AddTab('one');
  Result.AddTab('two');
  Result.ActiveTabIndex := 0;
  FForm.HandleNeeded;
end;

procedure TControlNamesTests.PaintForm;
begin
  var Drawn := TBitmap.Create;
  try
    Drawn.SetSize(FForm.Width, FForm.Height);
    FForm.PaintTo(Drawn.Canvas, 0, 0);
  finally
    Drawn.Free;
  end;
end;

function TControlNamesTests.Shot(AControl: TCustomWinControl): TBitmap;
begin
  FForm.HandleNeeded;
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(AControl.Width, AControl.Height);
  AControl.PaintTo(Result.Canvas, 0, 0);
end;

procedure TControlNamesTests.InkOf(AControl: TCustomWinControl; out AFirst, ALast: Integer);
begin
  AFirst := MaxInt;
  ALast := -1;
  var Drawn := Shot(AControl);
  try
    var Ground := Drawn.Canvas.Pixels[AControl.Width div 2, 3];
    for var Y := 4 to Drawn.Height - 5 do
      for var X := 3 to Drawn.Width - 4 do
        if Drawn.Canvas.Pixels[X, Y] <> Ground then
        begin
          if X < AFirst then
            AFirst := X;
          if X > ALast then
            ALast := X;
        end;
  finally
    Drawn.Free;
  end;
end;

procedure Press(AControl: TPagesAccess; ATab: Integer);
begin
  var Spot := AControl.TabRect(ATab).CenterPoint;
  AControl.MouseDown(mbLeft, [ssLeft], Spot.X, Spot.Y);
  AControl.MouseUp(mbLeft, [], Spot.X, Spot.Y);
end;

procedure TControlNamesTests.PageChange_IsTheUsers;
begin
  var Pages := NewPages;
  Pages.OnChanging := Changing;
  Pages.OnChange := Changed;
  Pages.OnTabChange := TabChanged;

  Press(TPagesAccess(Pages), 1);
  Chk.AreEqual(1, Pages.ActiveTabIndex, 'a click');
  Chk.AreEqual('ask tab change ', FTold, 'each once');

  FTold := '';
  Press(TPagesAccess(Pages), 1);
  Chk.AreEqual('', FTold, 'the same tab again');

  Pages.ActiveTabIndex := 0;
  Chk.AreEqual('tab ', FTold, 'from code, as Delphi: no OnChange');
end;

procedure TControlNamesTests.PageChanging_Refuses;
begin
  var Pages := NewPages;
  Pages.OnChanging := Changing;
  Pages.OnChange := Changed;
  FIsRefusing := True;
  Press(TPagesAccess(Pages), 1);
  Chk.AreEqual(0, Pages.ActiveTabIndex, 'it stays');
  Chk.AreEqual('ask ', FTold, 'asked only');
end;

procedure TControlNamesTests.PageTabs_HaveDelphisSizes;
begin
  var Pages := NewPages;
  var Usual := Pages.TabHeight;
  var Fitting := Pages.TabRect(0).Width;
  Pages.TabHeight := Usual + 12;
  Chk.AreEqual(Usual + 12, Pages.TabBarHeight, 'TabHeight');
  Pages.TabHeight := 0;
  Chk.AreEqual(Usual, Pages.TabHeight, '0 is the usual');

  Pages.TabWidth := 150;
  Chk.AreEqual(150, Pages.TabRect(0).Width, 'TabWidth');
  Chk.AreEqual(150, Pages.TabRect(1).Width, 'of each');
  Pages.TabWidth := 0;
  Chk.AreEqual(Fitting, Pages.TabRect(0).Width, '0 fits the text');
end;

type
  { a control library's, on the bare control }
  TPlainControl = class(TControl)
  published
    property ParentColor;
    property ParentFont;
  end;

  TControlAccess = class(TControl);

procedure TControlNamesTests.ParentLook_CanBePublished;
begin
  var Plain := TPlainControl.Create(FForm);
  Chk.IsTrue(Plain.ParentColor and Plain.ParentFont, 'the usual');
  Chk.IsTrue(IsPublishedProp(Plain, 'ParentColor') and IsPublishedProp(Plain, 'ParentFont'));
  SetOrdProp(Plain, 'ParentFont', 0);
  Chk.IsFalse(Plain.ParentFont);
end;

procedure TControlNamesTests.ParentLook_IsTheControlsOwn;
begin
  { reached as Delphi code reaches a protected property }
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.Font.Size := 14;
  var Edit := TEdit.Create(FForm);
  Edit.Parent := Panel;
  Edit.Font.Size := 20;
  Chk.IsFalse(TControlAccess(TControl(Edit)).ParentFont, 'its own font');
  TControlAccess(TControl(Edit)).ParentFont := True;
  Chk.AreEqual(14, Edit.Font.Size, 'the panel''s now');
  Edit.Color := clRed;
  Chk.IsFalse(TControlAccess(TControl(Edit)).ParentColor);
end;

type
  { a form of its own: nothing is registered for it }
  TTabSizesForm = class(TForm)
  published
    Pages: TPageControl;
  end;

{ the sizes of the page control after a form file gave it ALines: its TabHeight, TabMinWidth and TabMaxWidth }
function SizesFrom(const ALines: string; out ASaved: string): string;
begin
  var Host := TTabSizesForm.CreateNew(nil);
  try
    LoadFormText(Host, 'format 1' + #10 + 'form Host: TTabSizesForm {' + #10 + '  Pages: TPageControl {' + #10 + ALines + #10 +
      '  }' + #10 + '}', 'sizes.form');
    var Pages := Host.FindComponent('Pages') as TPageControl;
    Result := Format('%d %d %d', [Pages.TabHeight, Pages.TabMinWidth, Pages.TabMaxWidth]);
    ASaved := SaveFormFile(Host);
  finally
    Host.Free;
  end;
end;

procedure TControlNamesTests.TabSizes_AreReadFromAFormFile;
begin
  var Saved: string;
  Chk.AreEqual('50 120 120', SizesFrom('TabHeight = 50' + #10 + 'TabWidth = 120', Saved));
  Chk.IsTrue(Saved.Contains('TabMinWidth = 120') and not Saved.Contains('TabWidth = ') and not Saved.Contains('TabHeight = '), Saved);
  Chk.AreEqual('30 0 0', SizesFrom('TabHeight = 0' + #10 + 'TabWidth = 0', Saved));
  Chk.IsFalse(Saved.Contains('Width = 0') or Saved.Contains('BarHeight'), 'nothing of the usual: ' + Saved);

  var Tabs := TTabControl.Create(FForm);
  Chk.IsTrue(IsPublishedProp(Tabs, 'TabWidth') and not IsStoredProp(Tabs, 'TabWidth') or (Tabs.TabWidth = 0));
  Tabs.TabHeight := 40;
  Tabs.TabHeight := 0;
  Chk.AreEqual(28, Tabs.TabHeight, '0 is the usual');
end;

procedure TControlNamesTests.TabSizes_LumisNamesWinInAnyOrder;
begin
  var Saved: string;
  for var Pair in ['TabHeight = 50|TabBarHeight = 36', 'TabHeight = 50|TabOptions.BarHeight = 36', 'TabHeight = 50|TabOptions = {;BarHeight = 36;}'] do
  begin
    var Lines := Pair.Replace(';', #10).Split(['|']);
    Chk.AreEqual('36 0 0', SizesFrom(Lines[0] + #10 + Lines[1], Saved), Pair);
    Chk.AreEqual('36 0 0', SizesFrom(Lines[1] + #10 + Lines[0], Saved), 'the other way round: ' + Pair);
  end;

  Chk.AreEqual('30 60 120', SizesFrom('TabWidth = 120' + #10 + 'TabMinWidth = 60', Saved));
  Chk.AreEqual('30 60 120', SizesFrom('TabMinWidth = 60' + #10 + 'TabWidth = 120', Saved));
end;

procedure TControlNamesTests.GetSelText_IsWhatIsRead;
begin
  var Edit := TShoutingEdit.Create(FForm);
  Edit.Parent := FForm;
  Edit.Text := 'one two';
  Edit.SelStart := 4;
  Edit.SelLength := 3;
  Chk.AreEqual('TWO!', Edit.SelText, 'an edit');

  var Memo := TShoutingMemo.Create(FForm);
  Memo.Parent := FForm;
  Memo.SetBounds(0, 60, 200, 100);
  Memo.Text := 'one two';
  Memo.SelStart := 4;
  Memo.SelLength := 3;
  Chk.AreEqual('TWO!', Memo.SelText, 'a memo');
  Memo.SelText := 'x';
  Chk.AreEqual('one x', Memo.Text, 'writing is not changed');
end;

procedure TControlNamesTests.DoKeyDown_IsAsked;
begin
  var Edit := TKeyEdit.Create(FForm);
  Edit.Parent := FForm;
  Edit.OnKeyDown := KeyWasPressed;
  FForm.Show;
  Edit.SetFocus;
  SendMessage(FForm.Handle, WM_KEYDOWN, VK_F2, 0);
  Chk.AreEqual(1, Edit.FAsked, 'a key of the window');
  Chk.AreEqual('', FTold, 'taken: no OnKeyDown');
  SendMessage(FForm.Handle, WM_KEYDOWN, VK_F3, 0);
  Chk.AreEqual(2, Edit.FAsked, 'another');
  Chk.AreEqual('control ', FTold, 'inherited calls OnKeyDown');
end;

procedure TControlNamesTests.DoKeyDown_AfterTheFormsPreview;
begin
  var Edit := TKeyEdit.Create(FForm);
  Edit.Parent := FForm;
  Edit.OnKeyDown := KeyWasPressed;
  FForm.KeyPreview := True;
  FForm.OnKeyDown := KeyWasPressed;
  FForm.Show;
  Edit.SetFocus;
  SendMessage(FForm.Handle, WM_KEYDOWN, VK_F3, 0);
  Chk.AreEqual('form control ', FTold, 'the form first, each once');
  Chk.AreEqual(1, Edit.FAsked, 'once');
end;

procedure TControlNamesTests.PaintControls_DrawsTheChildren;
begin
  var Host := TChildPainter.Create(FForm);
  Host.Parent := FForm;
  Host.SetBounds(20, 20, 200, 100);
  var First := TRedPanel.Create(FForm);
  First.Parent := Host;
  First.SetBounds(10, 10, 40, 20);
  var Second := TRedPanel.Create(FForm);
  Second.Parent := Host;
  Second.SetBounds(100, 10, 40, 20);
  FForm.HandleNeeded;

  var Drawn := TBitmap.Create;
  try
    Drawn.PixelFormat := pf32bit;
    Drawn.SetSize(200, 100);
    Drawn.Canvas.Brush.Color := clWhite;
    Drawn.Canvas.FillRect(Rect(0, 0, 200, 100));
    Host.DrawChildren(Drawn.Canvas.Handle, nil);
    Chk.IsTrue(Drawn.Canvas.Pixels[12, 12] = clRed, 'the first');
    Chk.IsTrue(Drawn.Canvas.Pixels[110, 12] = clRed, 'the second');
    Chk.IsTrue(Drawn.Canvas.Pixels[80, 12] = clWhite, 'nothing between');

    Drawn.Canvas.FillRect(Rect(0, 0, 200, 100));
    Host.DrawChildren(Drawn.Canvas.Handle, Second);
    Chk.IsTrue(Drawn.Canvas.Pixels[12, 12] = clWhite, 'from the second on');
    Chk.IsTrue(Drawn.Canvas.Pixels[110, 12] = clRed, 'the second again');

    Second.Visible := False;
    Drawn.Canvas.FillRect(Rect(0, 0, 200, 100));
    Host.DrawChildren(Drawn.Canvas.Handle, nil);
    Chk.IsTrue(Drawn.Canvas.Pixels[110, 12] = clWhite, 'not a hidden one');
  finally
    Drawn.Free;
  end;
end;

procedure TControlNamesTests.Transparent_IsTheGraphics;
begin
  var Picture := TBitmap.Create;
  var Ground := TBitmap.Create;
  var Photo := TJPEGImage.Create;
  var Icon := TIcon.Create;
  var Drawing := TSvgGraphic.Create;
  try
    Picture.PixelFormat := pf24bit;
    Picture.SetSize(10, 10);
    Picture.Canvas.Brush.Color := clLime;
    Picture.Canvas.FillRect(Rect(0, 0, 10, 10));
    Picture.Canvas.Brush.Color := clRed;
    Picture.Canvas.FillRect(Rect(0, 0, 5, 5));
    Picture.TransparentColor := clLime;
    var Graphic: TGraphic := Picture;
    Chk.IsFalse(Graphic.Transparent, 'a bitmap is not');
    Graphic.Transparent := True;
    Chk.IsTrue(Picture.Transparent, 'the same property');

    Ground.PixelFormat := pf32bit;
    Ground.SetSize(10, 10);
    Ground.Canvas.Brush.Color := clBlue;
    Ground.Canvas.FillRect(Rect(0, 0, 10, 10));
    Ground.Canvas.Draw(0, 0, Graphic);
    Chk.IsTrue(Ground.Canvas.Pixels[2, 2] = clRed, 'drawn');
    Chk.IsTrue(Ground.Canvas.Pixels[8, 8] = clBlue, 'seen through');

    Photo.Assign(Picture);
    Chk.IsFalse(TGraphic(Photo).Transparent, 'a photo never');
    TGraphic(Photo).Transparent := True;
    Chk.IsFalse(TGraphic(Photo).Transparent, 'whatever is written');
    TGraphic(Icon).Transparent := False;
    Chk.IsTrue(TGraphic(Icon).Transparent, 'an icon always');
    Chk.IsTrue(TGraphic(Drawing).Transparent, 'an SVG always');
  finally
    Drawing.Free;
    Icon.Free;
    Photo.Free;
    Ground.Free;
    Picture.Free;
  end;
end;

procedure TControlNamesTests.AutoPopup_Off;
begin
  var Menu := TPopupMenu.Create(FForm);
  Menu.OnPopup := PopsUp;
  Chk.IsTrue(Menu.AutoPopup, 'Delphi''s default');
  Menu.AutoPopup := False;
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.PopupMenu := Menu;
  FForm.Show;
  Chk.IsFalse(PopupContextMenu(Panel, Menu, Point(5, 5)), 'not by the right button');
  Chk.AreEqual('', FTold, 'nothing opened');
end;

procedure TControlNamesTests.ButtonMargin_MovesThePicture;
begin
  var Button := TSpeedButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(10, 10, 200, 30);
  Button.IconName := 'check';
  Button.Caption := 'Go';
  var First, Last, MovedFirst, MovedLast: Integer;
  InkOf(Button, First, Last);
  Button.Margin := 6;
  InkOf(Button, MovedFirst, MovedLast);
  Chk.AreEqual(First, MovedFirst, 'the usual margin');
  Button.Margin := 46;
  InkOf(Button, MovedFirst, MovedLast);
  Chk.AreEqual(First + 40, MovedFirst, 'the picture');
  Chk.AreEqual(Last + 40, MovedLast, 'and the caption with it');

  Button.IconPosition := ipRight;
  Button.Margin := 20;
  InkOf(Button, MovedFirst, MovedLast);
  Chk.IsTrue((MovedLast > 200 - 20 - 6) and (MovedLast < 200 - 20), 'from the right edge');
  Chk.IsTrue(MovedFirst > 100, 'the caption beside it');

  Button.IconPosition := ipLeft;
  Button.Caption := '';
  Button.Margin := 30;
  InkOf(Button, MovedFirst, MovedLast);
  Chk.IsTrue(MovedLast < 30 + Button.IconSize, 'a picture alone');
end;

procedure TControlNamesTests.ButtonSpacing_IsBetween;
begin
  var Button := TSpeedButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(10, 10, 200, 30);
  Button.IconName := 'check';
  Button.Caption := 'Go';
  var Wide := Button.PreferredWidth;
  var First, Last, MovedFirst, MovedLast: Integer;
  InkOf(Button, First, Last);
  Button.Spacing := 24;
  InkOf(Button, MovedFirst, MovedLast);
  Chk.AreEqual(First, MovedFirst, 'the picture stays');
  Chk.AreEqual(Last + 20, MovedLast, 'the caption goes');
  Chk.AreEqual(Wide + 20, Button.PreferredWidth, 'and is counted');
  Button.Margin := 16;
  Chk.AreEqual(Wide + 30, Button.PreferredWidth, 'as the margin is');

  Button.Margin := -1;
  Button.Spacing := -1;
  InkOf(Button, MovedFirst, MovedLast);
  Chk.IsTrue((MovedLast > 100) and (MovedLast < 130), 'in the middle of the rest');
end;

procedure TControlNamesTests.ButtonDefaults_LookTheSame;
begin
  var Button := TSpeedButton.Create(FForm);
  Chk.AreEqual(-1, Button.Margin, 'Margin');
  Chk.AreEqual(4, Button.Spacing, 'Spacing');
  Button.Parent := FForm;
  Button.SetBounds(10, 10, 200, 30);
  Button.IconName := 'check';
  Button.Caption := 'Go';
  var Before := Shot(Button);
  Button.Margin := 6;
  Button.Spacing := 4;
  var After := Shot(Button);
  try
    var Different := 0;
    for var Y := 0 to 29 do
      for var X := 0 to 199 do
        if Before.Canvas.Pixels[X, Y] <> After.Canvas.Pixels[X, Y] then
          Inc(Different);
    Chk.AreEqual(0, Different, 'what was drawn before is these two');
  finally
    After.Free;
    Before.Free;
  end;
end;

procedure TControlNamesTests.PlaceField(AControl: TCustomWinControl);
begin
  AControl.Parent := FForm;
  AControl.SetBounds(10, 10, 120, 30);
  FForm.HandleNeeded;
end;

procedure TControlNamesTests.BorderStyle_IsOneType;
begin
  var Edit := TEdit.Create(FForm);
  PlaceField(Edit);
  Edit.BorderLine := blsDotted;
  var Before: TBorderStyle := Edit.BorderStyle;
  Chk.IsTrue(Before = bsSingle, 'a line');
  Edit.BorderStyle := bsNone;
  Chk.IsTrue(Edit.BorderLine = blsNone, 'none');
  var Drawn := Shot(Edit);
  try
    Chk.IsTrue(Drawn.Canvas.Pixels[60, 0] = Drawn.Canvas.Pixels[60, 3], 'nothing at the edge');
  finally
    Drawn.Free;
  end;
  Edit.BorderStyle := Before;
  Chk.IsTrue(Edit.BorderLine = blsDotted, 'the line it had');

  var Search := TSearchBox.Create(FForm);
  PlaceField(Search);
  Search.BorderStyle := bsNone;
  Chk.IsTrue(Search.BorderLine = blsNone, 'a search box');
  Search.BorderStyle := bsSingle;
  Chk.IsTrue(Search.BorderLine = blsSolid, 'and back');
  var Keys := TKeyCaptureEdit.Create(FForm);
  PlaceField(Keys);
  Keys.BorderStyle := bsNone;
  Chk.IsTrue(Keys.BorderLine = blsNone, 'a key capture edit');
end;

procedure TControlNamesTests.BorderStyle_InTheForm;
begin
  var Stream := TMemoryStream.Create;
  var Edit := TEdit.Create(nil);
  var Again := TEdit.Create(nil);
  try
    Edit.BorderStyle := bsNone;
    Stream.WriteComponent(Edit);
    Stream.Position := 0;
    Stream.ReadComponent(Again);
    Chk.IsTrue(Again.BorderStyle = bsNone, 'read back');
    Chk.IsTrue(Again.BorderLine = blsNone, 'by the line');
  finally
    Again.Free;
    Edit.Free;
    Stream.Free;
  end;
end;

procedure TControlNamesTests.ScreenFonts_AreWindows;
begin
  var Metrics := Default(NONCLIENTMETRICSW);
  Metrics.cbSize := SizeOf(Metrics);
  Chk.IsTrue(SystemParametersInfoForDpi(Cardinal(SPI_GETNONCLIENTMETRICS), SizeOf(Metrics), @Metrics, 0, 96), 'asked');
  Chk.AreEqual(string(PChar(@Metrics.lfMenuFont.lfFaceName[0])), Screen.MenuFont.Name, 'the menu''s name');
  Chk.AreEqual(Integer(Metrics.lfMenuFont.lfHeight), Screen.MenuFont.Height, 'its height');
  Chk.AreEqual(Integer(Metrics.lfStatusFont.lfHeight), Screen.HintFont.Height, 'the hint''s');
  Chk.AreEqual(Integer(Metrics.lfMessageFont.lfHeight), Screen.MessageFont.Height, 'the message''s');
  Chk.AreEqual(Integer(Metrics.lfCaptionFont.lfHeight), Screen.CaptionFont.Height, 'the caption''s');
  Chk.IsTrue(Screen.IconFont.Name <> '', 'the icon''s');

  { a form hears of a change of settings: read again, into the same object }
  var MenuFont := Screen.MenuFont;
  MenuFont.Height := -77;
  FForm.HandleNeeded;
  SendMessage(FForm.Handle, WM_SETTINGCHANGE, 0, 0);
  Chk.IsTrue(MenuFont = Screen.MenuFont, 'the same font');
  Chk.AreEqual(Integer(Metrics.lfMenuFont.lfHeight), MenuFont.Height, 'read again');
end;

procedure TControlNamesTests.DefocusControl_TakesTheFocus;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.SetBounds(0, 0, 200, 100);
  var Inside := TEdit.Create(FForm);
  Inside.Parent := Panel;
  var Outside := TEdit.Create(FForm);
  Outside.Parent := FForm;
  Outside.Top := 150;
  FForm.Show;
  Inside.SetFocus;
  FForm.DefocusControl(Outside, False);
  Chk.IsTrue(FForm.ActiveControl = Inside, 'another control''s stays');
  FForm.DefocusControl(Panel, False);
  Chk.IsTrue(FForm.ActiveControl = nil, 'what is in it');
  Outside.SetFocus;
  FForm.DefocusControl(Outside, True);
  Chk.IsTrue(FForm.ActiveControl = nil, 'itself');
end;

procedure TControlNamesTests.ControlState_FollowsTheButton;
begin
  var Host := TChildPainter.Create(FForm);
  Host.Parent := FForm;
  Host.SetBounds(0, 0, 100, 100);
  Host.OnClick := Clicked;
  FForm.Show;
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(20, 20));
  Chk.IsTrue([csLButtonDown, csClicked] <= Host.FState, 'down');
  var Plain: TControl := Host;
  Chk.IsTrue(csLButtonDown in Plain.ControlState, 'of a TControl');
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLParam(20, 20));
  Chk.IsTrue(Host.ControlState * [csLButtonDown, csClicked] = [], 'up');
  Chk.AreEqual('click ', FTold, 'a click');

  FTold := '';
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(20, 20));
  Host.ControlState := Host.ControlState - [csClicked];
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLParam(20, 20));
  Chk.AreEqual('', FTold, 'csClicked taken out: none');
end;

procedure TControlNamesTests.ControlState_WhileItIsCopied;
begin
  var Host := TChildPainter.Create(FForm);
  Host.Parent := FForm;
  Host.SetBounds(0, 0, 100, 100);
  Host.ControlStyle := Host.ControlStyle + [csReplicatable];
  Shot(Host).Free;
  Chk.IsTrue(csPaintCopy in Host.FState, 'while it is drawn');
  Chk.IsFalse(csPaintCopy in Host.ControlState, 'not after');
  Host.ControlStyle := Host.ControlStyle - [csReplicatable];
  Shot(Host).Free;
  Chk.IsFalse(csPaintCopy in Host.FState, 'only one that says so');
end;

procedure TControlNamesTests.TransparentStretchBlt_UsesTheMask;
begin
  var Source := TBitmap.Create;
  var Mask := TBitmap.Create;
  var Target := TBitmap.Create;
  try
    Source.PixelFormat := pf32bit;
    Source.SetSize(10, 10);
    Source.Canvas.Brush.Color := clRed;
    Source.Canvas.FillRect(Rect(0, 0, 10, 10));
    Mask.Monochrome := True;
    Mask.SetSize(10, 10);
    Mask.Canvas.Brush.Color := clWhite;
    Mask.Canvas.FillRect(Rect(0, 0, 10, 10));
    Mask.Canvas.Brush.Color := clBlack;
    Mask.Canvas.FillRect(Rect(0, 0, 5, 10));
    Target.PixelFormat := pf32bit;
    Target.SetSize(40, 40);
    Target.Canvas.Brush.Color := clBlue;
    Target.Canvas.FillRect(Rect(0, 0, 40, 40));

    SetTextColor(Target.Canvas.Handle, $123456);
    Chk.IsTrue(TransparentStretchBlt(Target.Canvas.Handle, 10, 10, 20, 20, Source.Canvas.Handle, 0, 0, 10, 10,
      Mask.Canvas.Handle, 0, 0), 'done');
    Chk.AreEqual($123456, Integer(GetTextColor(Target.Canvas.Handle)), 'the DC''s own color is back');
    Chk.IsTrue(Target.Canvas.Pixels[12, 12] = clRed, 'black: the source');
    Chk.IsTrue(Target.Canvas.Pixels[27, 12] = clBlue, 'white: what was there');
    Chk.IsTrue(Target.Canvas.Pixels[5, 5] = clBlue, 'not outside');
    Chk.IsFalse(TransparentStretchBlt(Target.Canvas.Handle, 0, 0, 0, 20, Source.Canvas.Handle, 0, 0, 10, 10,
      Mask.Canvas.Handle, 0, 0), 'no width');
  finally
    Target.Free;
    Mask.Free;
    Source.Free;
  end;
end;

procedure TControlNamesTests.StyleColors_AreTheSystems;
begin
  var Which: TStyleColor := scEdit;
  Chk.IsTrue(StyleServices.GetStyleColor(Which) = clWindow, 'an edit');
  Chk.IsTrue(StyleServices.GetStyleColor(scPanel) = clBtnFace, 'a panel');
  Chk.IsTrue(StyleServices.GetStyleColor(scWindow) = clBtnFace, 'a form');
  Chk.IsTrue(StyleServices.GetStyleColor(scBorder) = clBtnShadow, 'a border');
end;

procedure TControlNamesTests.ParentBackground_IsWhatTheParentPaints;
begin
  var Host := TRedPanel.Create(FForm);
  Host.Parent := FForm;
  Host.SetBounds(20, 20, 200, 100);
  var Child := TSeeThrough.Create(FForm);
  Child.Parent := Host;
  Child.SetBounds(40, 10, 60, 40);
  FForm.HandleNeeded;
  PaintForm;

  var Drawn := Shot(Child);
  try
    Chk.IsTrue(Child.FDrawn, 'drawn while the frame is painted');
    Chk.IsTrue(Drawn.Canvas.Pixels[5, 5] = clRed, 'the parent''s color');
    Chk.IsTrue(Drawn.Canvas.Pixels[15, 5] = clBlue, 'and its picture at that place');
    Chk.IsTrue(Drawn.Canvas.Pixels[25, 5] = clRed, 'after it');
  finally
    Drawn.Free;
  end;

  { outside of painting, a part of it }
  Drawn := TBitmap.Create;
  try
    Drawn.PixelFormat := pf32bit;
    Drawn.SetSize(60, 40);
    Drawn.Canvas.Brush.Color := clWhite;
    Drawn.Canvas.FillRect(Rect(0, 0, 60, 40));
    var Part := Rect(10, 10, 30, 20);
    Chk.IsTrue(StyleServices.DrawParentBackground(Child.Handle, Drawn.Canvas.Handle, nil, False, @Part), 'a part');
    Chk.IsTrue(Drawn.Canvas.Pixels[12, 12] = clBlue, 'at its place');
    Chk.IsTrue(Drawn.Canvas.Pixels[25, 12] = clRed, 'and beside');
    Chk.IsTrue(Drawn.Canvas.Pixels[5, 5] = clWhite, 'only there');
  finally
    Drawn.Free;
  end;
end;

procedure TControlNamesTests.ParentBackground_OnlyIfTransparent;
begin
  var Host := TRedPanel.Create(FForm);
  Host.Parent := FForm;
  Host.SetBounds(20, 20, 200, 100);
  var Child := TSeeThrough.Create(FForm);
  Child.Parent := Host;
  Child.SetBounds(0, 0, 40, 40);
  FForm.HandleNeeded;
  PaintForm;
  var Drawn := TBitmap.Create;
  try
    Drawn.PixelFormat := pf32bit;
    Drawn.SetSize(40, 40);
    var Button := StyleServices.GetElementDetails(tbPushButtonNormal);
    Chk.IsTrue(StyleServices.HasTransparentParts(Button), 'a button has round corners');
    Chk.IsTrue(StyleServices.DrawParentBackground(Child.Handle, Drawn.Canvas.Handle, Button, True), 'so it is drawn');
    Chk.IsTrue(Drawn.Canvas.Pixels[5, 5] = clRed, 'the parent');
    var Solid := StyleServices.GetElementDetails(thHeaderItemNormal);
    if not StyleServices.HasTransparentParts(Solid) then
      Chk.IsFalse(StyleServices.DrawParentBackground(Child.Handle, Drawn.Canvas.Handle, Solid, True, Rect(0, 0, 9, 9)),
        'a solid one is not');
    Chk.IsFalse(StyleServices.DrawParentBackground(0, Drawn.Canvas.Handle, nil, False), 'no window');
  finally
    Drawn.Free;
  end;
end;

initialization
  RegisterTest(TControlNamesTests);

end.
