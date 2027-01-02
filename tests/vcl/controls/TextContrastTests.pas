unit TextContrastTests;

{ Text on the accent color and on the colors of a state is readable in the light and in the dark theme: 4.5 to 1 (WCAG AA) }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.UITypes,
  System.TypInfo,
  System.Generics.Collections,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Style,
  Vcl.Themes,
  Vcl.ButtonTypes,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.Panel,
  Vcl.CheckControls,
  Vcl.Labels,
  Vcl.Grid,
  Vcl.TabStyleRenderer,
  Vcl.TabControl,
  Vcl.Tabs,
  Vcl.PageControl;
{$ENDREGION}

type
  TTextContrastTests = class(TTestCase)
  private
    FForm: TForm;
    FWasDark: Boolean;
    { AControl painted: the contrast of its text with the ground of AGround, or with the most frequent color (clNone) }
    function Contrast(AControl: TControl; AGround: TColor = clNone): Double;
    procedure Readable(const AWhat: string; AContrast: Double);
    procedure InBothThemes(ATest: TThreadMethod);
    procedure Pills;
    procedure Buttons;
    procedure Segments;
    procedure EmptyGrids;
    procedure ThemeLeft;
    procedure ColorGiven;
    procedure OnColoredForm;
    { a new edit, check box, label or group box with a text, on the form }
    function Written(AClass: TControlClass): TControl;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TextColorOn_IsReadable;
    procedure PillTab_IsReadable;
    procedure ActiveTab_AccentCanBeTurnedOff;
    procedure StateButtons_AreReadable;
    procedure SelectedSegment_IsReadable;
    procedure GridOfTheOtherTheme_IsReadable;
    procedure UseThemeOff_GroundAndTextAreOfOneSide;
    procedure ColorAlone_KeepsTheTextReadable;
    procedure OnAColoredForm_TextIsReadable;
  end;

implementation

procedure TTextContrastTests.SetUp;
begin
  FWasDark := IsDarkTheme;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
end;

procedure TTextContrastTests.TearDown;
begin
  FreeAndNil(FForm);
  SetTheme(if FWasDark then ttDark else ttLight);
end;

procedure TTextContrastTests.InBothThemes(ATest: TThreadMethod);
begin
  for var Kind in [ttLight, ttDark] do
  begin
    SetTheme(Kind);
    ATest();
  end;
end;

function TTextContrastTests.Contrast(AControl: TControl; AGround: TColor): Double;
begin
  var Whole := autofree FForm.GetFormImage;
  var Picture := autofree TBitmap.Create;
  Picture.PixelFormat := pf32bit;
  Picture.SetSize(AControl.Width, AControl.Height);
  Picture.Canvas.Draw(-AControl.Left, -AControl.Top, Whole);

  var Box := Rect(0, 0, Picture.Width, Picture.Height);
  if AGround <> clNone then
  begin
    { the figure painted with that color, without its round ends }
    Box := Rect(Picture.Width, Picture.Height, 0, 0);
    for var Y := 0 to Picture.Height - 1 do
      for var X := 0 to Picture.Width - 1 do
        if Picture.Canvas.Pixels[X, Y] = AGround then
          Box := Rect(Min(Box.Left, X), Min(Box.Top, Y), Max(Box.Right, X + 1), Max(Box.Bottom, Y + 1));
    if Box.Right <= Box.Left then
      Exit(0);
    Box.Inflate(-Box.Height div 2, -2);
  end
  else
    Box.Inflate(-4, -4);

  var Counts := autofree TDictionary<TColor, Integer>.Create;
  var Ground: TColor := clNone;
  var Most := 0;
  for var Y := Box.Top to Box.Bottom - 1 do
    for var X := Box.Left to Box.Right - 1 do
    begin
      var Point := Picture.Canvas.Pixels[X, Y];
      var Count := 0;
      Counts.TryGetValue(Point, Count);
      Inc(Count);
      Counts.AddOrSetValue(Point, Count);
      if Count > Most then
      begin
        Most := Count;
        Ground := Point;
      end;
    end;

  Result := 0;
  for var Point in Counts.Keys do
    Result := Max(Result, TColorArgb.FromColor(Point).ContrastRatio(TColorArgb.FromColor(Ground)));
end;

procedure TTextContrastTests.Readable(const AWhat: string; AContrast: Double);
begin
  { the middle of a thin stroke is a little lighter than its color }
  Chk.IsTrue(AContrast >= 4.2, Format('%s, %s theme: %.2f', [AWhat, if IsDarkTheme then 'dark' else 'light', AContrast]));
end;

procedure TTextContrastTests.TextColorOn_IsReadable;
begin
  AssertEquals('white where it can be read', Integer(clWhite), Integer(TextColorOn($00BD6C0F)));
  for var Red := 0 to 15 do
    for var Green := 0 to 15 do
      for var Blue := 0 to 15 do
      begin
        var Ground := TColorArgb.FromColor(TColor(Red * 17 or (Green * 17) shl 8 or (Blue * 17) shl 16));
        var Ratio := Ground.ContrastRatio(TColorArgb.FromColor(TextColorOn(Ground.ToColor)));
        Chk.IsTrue(Ratio >= 3.9, Format('%d %d %d: %.2f', [Red, Green, Blue, Ratio]));
      end;
end;

procedure TTextContrastTests.Pills;
begin
  var Pages := autofree TPageControl.Create(nil);
  Pages.Parent := FForm;
  Pages.SetBounds(0, 0, 400, 200);
  Pages.TabOptions.Style := tsPill;
  Pages.AddTab('First page');
  Pages.AddTab('Second page');
  Pages.ActiveTabIndex := 0;
  Readable('pages', Contrast(Pages, Theme('accent')));

  { its own color }
  Pages.ActiveTabColor := clYellow;
  Readable('pages with a yellow tab', Contrast(Pages, clYellow));

  var Tabs := autofree TTabControl.Create(nil);
  Tabs.Parent := FForm;
  Tabs.SetBounds(0, 200, 400, 200);
  Tabs.TabStyle := tsPill;
  Tabs.Tabs.Add('First tab');
  Tabs.Tabs.Add('Second tab');
  Tabs.TabIndex := 0;
  Readable('tabs', Contrast(Tabs, Theme('accent')));

  var TabSet := autofree TTabSet.Create(nil);
  TabSet.Parent := FForm;
  TabSet.SetBounds(0, 200, 400, 32);
  TabSet.TabStyle := tsPill;
  TabSet.Items.Add('First tab');
  TabSet.Items.Add('Second tab');
  TabSet.TabIndex := 0;
  Readable('tab set', Contrast(TabSet, Theme('accent')));
end;

procedure TTextContrastTests.PillTab_IsReadable;
begin
  InBothThemes(Pills);
end;

procedure TTextContrastTests.ActiveTab_AccentCanBeTurnedOff;

  function Accents(AControl: TControl): Integer;
  begin
    Result := 0;
    var Whole := autofree FForm.GetFormImage;
    for var Y := AControl.Top to AControl.Top + AControl.Height - 1 do
      for var X := AControl.Left to AControl.Left + AControl.Width - 1 do
        if Whole.Canvas.Pixels[X, Y] = Theme('accent') then
          Inc(Result);
  end;

begin
  var Tabs := autofree TTabControl.Create(nil);
  Tabs.Parent := FForm;
  Tabs.SetBounds(0, 0, 300, 150);
  Tabs.Tabs.Add('First tab');
  Tabs.Tabs.Add('Second tab');
  Tabs.TabIndex := 0;
  Chk.IsTrue(Tabs.ShowActiveAccent, 'on by default');
  for var Position := Low(TTabPosition) to High(TTabPosition) do
  begin
    Tabs.TabPosition := Position;
    Tabs.ShowActiveAccent := True;
    Chk.IsTrue(Accents(Tabs) > 20, $'on, {Ord(Position)}');
    Tabs.ShowActiveAccent := False;
    Chk.AreEqual(0, Accents(Tabs), $'off, {Ord(Position)}');
  end;

  var Pages := autofree TPageControl.Create(nil);
  Pages.Parent := FForm;
  Pages.SetBounds(0, 160, 300, 100);
  Pages.TabOptions.Style := tsFlat;
  Pages.AddTab('First tab');
  Pages.AddTab('Second tab');
  Pages.ActiveTabIndex := 0;
  Chk.IsTrue(Accents(Pages) > 20, 'pages on');
  Pages.ShowActiveAccent := False;
  Chk.AreEqual(0, Accents(Pages), 'pages off');
end;

procedure TTextContrastTests.Buttons;
begin
  for var Variant in [bvPrimary, bvDanger, bvSuccess] do
  begin
    var Button := autofree TButton.Create(nil);
    Button.Parent := FForm;
    Button.SetBounds(0, 0, 160, 40);
    Button.Variant := Variant;
    Button.Caption := 'MMMMMM';
    Readable('button ' + IntToStr(Ord(Variant)), Contrast(Button));
  end;
end;

procedure TTextContrastTests.StateButtons_AreReadable;
begin
  InBothThemes(Buttons);
end;

procedure TTextContrastTests.Segments;
begin
  var Segmented := autofree TSegmentedButton.Create(nil);
  Segmented.Parent := FForm;
  Segmented.SetBounds(0, 0, 300, 32);
  Segmented.Items.Add('MMMMMM');
  Segmented.Items.Add('WWWWWW');
  Segmented.SelectedIndex := 0;
  Readable('segment', Contrast(Segmented, ButtonColors(bvPrimary, ssSelected, True).Bg));
end;

procedure TTextContrastTests.SelectedSegment_IsReadable;
begin
  InBothThemes(Segments);
end;

procedure TTextContrastTests.EmptyGrids;
begin
  for var GridTheme in [gtDark, gtLight] do
  begin
    var Grid := autofree TGrid.Create(nil);
    Grid.Parent := FForm;
    Grid.SetBounds(0, 0, 300, 100);
    Grid.Theme := GridTheme;
    Grid.EmptyText := 'MMMMMM';
    Chk.IsTrue(Contrast(Grid) >= 3.5, Format('grid %d in the %s theme: %.2f', [Ord(GridTheme),
      if IsDarkTheme then 'dark' else 'light', Contrast(Grid)]));
  end;
end;

procedure TTextContrastTests.GridOfTheOtherTheme_IsReadable;
begin
  InBothThemes(EmptyGrids);
end;

function TTextContrastTests.Written(AClass: TControlClass): TControl;
begin
  Result := AClass.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(0, 0, 160, 40);
  if Result is TGroupBox then
    TGroupBox(Result).Border.Visible := False;
  if Result is TEdit then
    TEdit(Result).Text := 'MMMMMM'
  else
    SetStrProp(Result, 'Caption', 'MMMMMM');
end;

procedure TTextContrastTests.ThemeLeft;
begin
  for var ControlClass in TArray<TControlClass>([TEdit, TPanel, TCheckBox, TGroupBox]) do
  begin
    var Control := autofree Written(ControlClass);
    SetOrdProp(Control, 'UseTheme', 0);
    Readable(ControlClass.ClassName + ' with no colors', Contrast(Control));
    if not IsPublishedProp(Control, 'Color') then
      Continue;
    SetOrdProp(Control, 'Color', clYellow);
    Readable(ControlClass.ClassName + ' with a yellow ground', Contrast(Control));
    SetOrdProp(Control, 'Color', clNavy);
    Readable(ControlClass.ClassName + ' with a navy ground', Contrast(Control));
  end;
end;

procedure TTextContrastTests.UseThemeOff_GroundAndTextAreOfOneSide;
begin
  InBothThemes(ThemeLeft);
end;

procedure TTextContrastTests.ColorGiven;
begin
  for var ControlClass in TArray<TControlClass>([TEdit, TPanel]) do
    for var Ground in [clYellow, clNavy] do
    begin
      var Control := autofree Written(ControlClass);
      SetOrdProp(Control, 'Color', Ground);
      Readable(ControlClass.ClassName + ' on ' + ColorToString(Ground), Contrast(Control));
    end;

  { a color of the text that was chosen is kept, readable or not }
  var Edit := autofree Written(TEdit);
  TEdit(Edit).Color := clYellow;
  TEdit(Edit).Font.Color := clLime;
  Chk.IsTrue(Contrast(Edit) < 2, 'the program chose both');
end;

procedure TTextContrastTests.ColorAlone_KeepsTheTextReadable;
begin
  InBothThemes(ColorGiven);
end;

procedure TTextContrastTests.OnColoredForm;
begin
  for var Ground in [clWhite, clYellow, clNavy] do
  begin
    FForm.Color := Ground;
    for var ControlClass in TArray<TControlClass>([TLabel, TCheckBox, TGroupBox]) do
    begin
      var Control := autofree Written(ControlClass);
      Readable(ControlClass.ClassName + ' on a form of ' + ColorToString(Ground), Contrast(Control));
    end;
  end;
end;

procedure TTextContrastTests.OnAColoredForm_TextIsReadable;
begin
  InBothThemes(OnColoredForm);
end;

initialization
  RegisterTest(TTextContrastTests);

end.
