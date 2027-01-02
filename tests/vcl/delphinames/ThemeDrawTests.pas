/// <summary>StyleServices as Delphi code draws with it: Windows' visual styles into a device context.</summary>
unit ThemeDrawTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  Winapi.UxTheme,
  Win32.UI.HiDpi,
  System.SysUtils,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Themes;
{$ENDREGION}

type
  TThemeDrawTests = class(TTestCase)
  private
    FDrawn: TBitmap;
    procedure Clear;
    { the points that are not the ground any more }
    function Inked: Integer; overload;
    function Inked(const AArea: TRect): Integer; overload;
    procedure CheckDetails(const ADetails: TThemedElementDetails; AElement: TThemedElement; APart, AState: Integer;
      const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Enabled_AsWindowsIs;
    procedure DrawElement_DrawsAButton;
    procedure DrawElement_StatesDiffer;
    procedure DrawElement_StaysInTheClipRect;
    procedure DrawElement_EveryClass;
    procedure Details_AreVsstylesNumbers;
    procedure Color_OfAPart;
    procedure Size_FollowsTheDpi;
    procedure ContentRect_IsInside;
    procedure DrawText_InTheGivenColor;
    procedure DrawText_Measures;
    procedure DrawText_WithDrawTextFlags;
    procedure DrawText_WithOptions;
    procedure FontColors_AreTheSystems;
    procedure ThemeChanged_OpensAgain;
    { teGrid was not there (2026-12-27) }
    procedure Grid_Colors;
    procedure Grid_IsDrawn;
    procedure Grid_Text;
  end;

implementation

const
  Ground = TColor($00FF00FF);

procedure TThemeDrawTests.SetUp;
begin
  FDrawn := TBitmap.Create;
  FDrawn.PixelFormat := pf32bit;
  FDrawn.SetSize(100, 40);
  Clear;
end;

procedure TThemeDrawTests.TearDown;
begin
  FreeAndNil(FDrawn);
end;

procedure TThemeDrawTests.Clear;
begin
  FDrawn.Canvas.Brush.Color := Ground;
  FDrawn.Canvas.FillRect(Rect(0, 0, FDrawn.Width, FDrawn.Height));
end;

function TThemeDrawTests.Inked: Integer;
begin
  Result := Inked(Rect(0, 0, FDrawn.Width, FDrawn.Height));
end;

function TThemeDrawTests.Inked(const AArea: TRect): Integer;
begin
  Result := 0;
  for var Y := AArea.Top to AArea.Bottom - 1 do
    for var X := AArea.Left to AArea.Right - 1 do
      if FDrawn.Canvas.Pixels[X, Y] <> Ground then
        Inc(Result);
end;

procedure TThemeDrawTests.CheckDetails(const ADetails: TThemedElementDetails; AElement: TThemedElement;
  APart, AState: Integer; const AWhat: string);
begin
  Chk.IsTrue(ADetails.Element = AElement, AWhat + ': class');
  Chk.AreEqual(APart, ADetails.Part, AWhat + ': part');
  Chk.AreEqual(AState, ADetails.State, AWhat + ': state');
end;

procedure TThemeDrawTests.Enabled_AsWindowsIs;
begin
  Chk.AreEqual(Boolean(IsThemeActive), StyleServices.Enabled, 'Enabled');
  Chk.AreEqual(StyleServices.Enabled, StyleServices.Available, 'Available');
  Chk.IsTrue(StyleServices.IsSystemStyle, 'no style file');
end;

procedure TThemeDrawTests.DrawElement_DrawsAButton;
begin
  var Details: TThemedElementDetails;
  Details := StyleServices.GetElementDetails(tbPushButtonNormal);
  Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, Details, Rect(10, 5, 90, 35)), 'drawn');
  Chk.IsTrue(Inked(Rect(10, 5, 90, 35)) > 2000, 'a face and an edge');
  Chk.AreEqual(Inked(Rect(10, 5, 90, 35)), Inked, 'nothing around it');
end;

procedure TThemeDrawTests.DrawElement_StatesDiffer;
var
  Middle: array[0..2] of TColor;
begin
  const States: array[0..2] of TThemedButton = (tbPushButtonNormal, tbPushButtonPressed, tbPushButtonDisabled);
  for var I := 0 to 2 do
  begin
    Clear;
    Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, StyleServices.GetElementDetails(States[I]),
      Rect(0, 0, 100, 40)), 'drawn');
    Middle[I] := FDrawn.Canvas.Pixels[50, 20];
  end;
  Chk.IsTrue((Middle[0] <> Middle[1]) and (Middle[1] <> Middle[2]) and (Middle[0] <> Middle[2]), 'three faces');
end;

procedure TThemeDrawTests.DrawElement_StaysInTheClipRect;
begin
  var Details := StyleServices.GetElementDetails(tbPushButtonNormal);
  var Clip := Rect(20, 10, 40, 20);
  Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, Details, Rect(0, 0, 100, 40), Clip), 'by value');
  Chk.AreEqual(200, Inked(Clip), 'all of the clip');
  Chk.AreEqual(200, Inked, 'and no more');
  Clear;
  Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, Details, Rect(0, 0, 100, 40), @Clip), 'by address');
  Chk.AreEqual(200, Inked, 'the same');
end;

procedure TThemeDrawTests.DrawElement_EveryClass;

  procedure Draws(const ADetails: TThemedElementDetails; const AWhat: string);
  begin
    Clear;
    Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, ADetails, Rect(0, 0, 100, 40)), AWhat + ' answers');
    Chk.IsTrue(Inked > 0, AWhat + ' draws');
  end;

begin
  var Services := StyleServices;
  Draws(Services.GetElementDetails(tcDropDownButtonNormal), 'combo box');
  Draws(Services.GetElementDetails(teEditBorderNoScrollNormal), 'edit');
  Draws(Services.GetElementDetails(tebNormalGroupHead), 'explorer bar');
  Draws(Services.GetElementDetails(thHeaderItemNormal), 'header');
  Draws(Services.GetElementDetails(tlListItemSelected), 'list view');
  Draws(Services.GetElementDetails(tmPopupItemHot), 'menu');
  Draws(Services.GetElementDetails(tpBar), 'progress bar');
  Draws(Services.GetElementDetails(trChevronHot), 'rebar');
  Draws(Services.GetElementDetails(tsArrowBtnUpNormal), 'scroll bar');
  Draws(Services.GetElementDetails(tsUpNormal), 'spin button');
  Draws(Services.GetElementDetails(tsGripper), 'status bar');
  Draws(Services.GetElementDetails(ttTabItemNormal), 'tab');
  Draws(Services.GetElementDetails(ttbButtonHot), 'tool bar');
  Draws(Services.GetElementDetails(tttStandardNormal), 'tool tip');
  Draws(Services.GetElementDetails(ttbThumbNormal), 'track bar');
  Draws(Services.GetElementDetails(ttGlyphClosed), 'tree view');
  Draws(Services.GetElementDetails(twCaptionActive), 'window');
end;

procedure TThemeDrawTests.Details_AreVsstylesNumbers;
begin
  { the first of a part, the last of one, and where the values do not simply go on: the numbers of vsstyle.h }
  var Services := StyleServices;
  CheckDetails(Services.GetElementDetails(tbButtonDontCare), teButton, 0, 0, 'tbButtonDontCare');
  CheckDetails(Services.GetElementDetails(tbPushButtonNormal), teButton, 1, 1, 'tbPushButtonNormal');
  CheckDetails(Services.GetElementDetails(tbRadioButtonCheckedDisabled), teButton, 2, 8, 'tbRadioButtonCheckedDisabled');
  CheckDetails(Services.GetElementDetails(tbCheckBoxMixedNormal), teButton, 3, 9, 'tbCheckBoxMixedNormal');
  CheckDetails(Services.GetElementDetails(tbUserButton), teButton, 5, 0, 'tbUserButton');
  CheckDetails(Services.GetElementDetails(tbCommandLinkGlyphDefaulted), teButton, 7, 5, 'tbCommandLinkGlyphDefaulted');
  CheckDetails(Services.GetElementDetails(tcBorderFocused), teComboBox, 4, 3, 'tcBorderFocused');
  CheckDetails(Services.GetElementDetails(teEditTextReadOnly), teEdit, 1, 6, 'teEditTextReadOnly');
  CheckDetails(Services.GetElementDetails(teEditBorderHVScrollDisabled), teEdit, 9, 4, 'teEditBorderHVScrollDisabled');
  CheckDetails(Services.GetElementDetails(tebHeaderPinSelectedPressed), teExplorerBar, 3, 6, 'tebHeaderPinSelectedPressed');
  CheckDetails(Services.GetElementDetails(thHeaderSortArrowSortedDown), teHeader, 4, 2, 'thHeaderSortArrowSortedDown');
  CheckDetails(Services.GetElementDetails(tlGroupHeaderCloseMixedSelectionHot), teListView, 6, 16, 'tlGroupHeaderClose...');
  CheckDetails(Services.GetElementDetails(tmMenuBarItem), teMenu, 3, 0, 'tmMenuBarItem');
  CheckDetails(Services.GetElementDetails(tmMenuBarItemDisabledPushed), teMenu, 8, 6, 'tmMenuBarItemDisabledPushed');
  CheckDetails(Services.GetElementDetails(tmPopupCheckNormal), teMenu, 11, 1, 'tmPopupCheckNormal');
  CheckDetails(Services.GetElementDetails(tmPopupBulletDisabled), teMenu, 11, 4, 'tmPopupBulletDisabled');
  CheckDetails(Services.GetElementDetails(tmPopupCheckBackgroundNormal), teMenu, 12, 2, 'tmPopupCheckBackgroundNormal');
  CheckDetails(Services.GetElementDetails(tpFill), teProgress, 5, 1, 'tpFill');
  CheckDetails(Services.GetElementDetails(trBand), teRebar, 3, 0, 'trBand');
  CheckDetails(Services.GetElementDetails(tsArrowBtnLeftNormal), teScrollBar, 1, 9, 'tsArrowBtnLeftNormal');
  CheckDetails(Services.GetElementDetails(tsArrowBtnRightHover), teScrollBar, 1, 20, 'tsArrowBtnRightHover');
  CheckDetails(Services.GetElementDetails(tsThumbBtnVertHover), teScrollBar, 3, 5, 'tsThumbBtnVertHover');
  CheckDetails(Services.GetElementDetails(tsUpperTrackVertNormal), teScrollBar, 7, 1, 'tsUpperTrackVertNormal');
  CheckDetails(Services.GetElementDetails(tsSizeBoxHalfTopLeftAlign), teScrollBar, 10, 8, 'tsSizeBoxHalfTopLeftAlign');
  CheckDetails(Services.GetElementDetails(tsDownHorzDisabled), teSpin, 4, 4, 'tsDownHorzDisabled');
  CheckDetails(Services.GetElementDetails(tsGripper), teStatus, 3, 0, 'tsGripper');
  CheckDetails(Services.GetElementDetails(ttTopTabItemSelected), teTab, 5, 3, 'ttTopTabItemSelected');
  CheckDetails(Services.GetElementDetails(ttAeroWizardBody), teTab, 11, 0, 'ttAeroWizardBody');
  CheckDetails(Services.GetElementDetails(ttbSeparatorVertCheckedHot), teToolBar, 6, 6, 'ttbSeparatorVertCheckedHot');
  CheckDetails(Services.GetElementDetails(tttClosePressed), teToolTip, 5, 3, 'tttClosePressed');
  CheckDetails(Services.GetElementDetails(ttbThumbRightDisabled), teTrackBar, 8, 5, 'ttbThumbRightDisabled');
  CheckDetails(Services.GetElementDetails(ttHotGlyphClosed), teTreeview, 4, 1, 'ttHotGlyphClosed');
  CheckDetails(Services.GetElementDetails(twCloseButtonPushed), teWindow, 18, 3, 'twCloseButtonPushed');
  CheckDetails(Services.GetElementDetails(twSmallFrameBottomSizingTemplate), teWindow, 37, 0, 'the last of the window');
end;

procedure TThemeDrawTests.Color_OfAPart;
begin
  var Normal, Disabled, Missing: TColor;
  Chk.IsTrue(StyleServices.GetElementColor(StyleServices.GetElementDetails(tbPushButtonNormal), ecTextColor, Normal),
    'a button has a text color');
  Chk.IsTrue(StyleServices.GetElementColor(StyleServices.GetElementDetails(tbPushButtonDisabled), ecTextColor, Disabled),
    'and one when disabled');
  Chk.IsTrue(Normal <> Disabled, 'another one');
  Chk.IsFalse(StyleServices.GetElementColor(StyleServices.GetElementDetails(tbUserButton), ecHeading1TextColor, Missing),
    'no heading in a button');
  Chk.IsTrue(Missing = clNone, 'none');
end;

procedure TThemeDrawTests.Size_FollowsTheDpi;
begin
  var Details := StyleServices.GetElementDetails(tbCheckBoxUncheckedNormal);
  var Plain, Double, InRect: TSize;
  Chk.IsTrue(StyleServices.GetElementSize(FDrawn.Canvas.Handle, Details, esActual, Plain), 'a size');
  Chk.AreEqual(13, Plain.cx, 'the check box of Windows at 96');
  Chk.IsTrue(StyleServices.GetElementSize(FDrawn.Canvas.Handle, Details, esStretch, Double, 192), 'at 192');
  Chk.IsTrue(Double.cx > Plain.cx, 'larger: ' + IntToStr(Double.cx));
  { how much larger is up to Windows: its theme has pictures of a few sizes (13, 20, 26...) and not always all of them }
  var Theme := OpenThemeDataForDpi(0, 'Button', 192);
  var Expected: TSize;
  Chk.IsTrue(Succeeded(GetThemePartSize(Theme, FDrawn.Canvas.Handle, Details.Part, Details.State, nil, TS_DRAW, Expected)),
    'asked of Windows');
  CloseThemeData(Theme);
  Chk.AreEqual(Expected.cx, Double.cx, 'what Windows says for 192');
  Chk.IsTrue(StyleServices.GetElementSize(FDrawn.Canvas.Handle, Details, Rect(0, 0, 100, 40), esActual, InRect),
    'in a rectangle');
  Chk.AreEqual(13, InRect.cx, 'the same');
end;

procedure TThemeDrawTests.ContentRect_IsInside;
begin
  var Details := StyleServices.GetElementDetails(tbPushButtonNormal);
  var Inside: TRect;
  Chk.IsTrue(StyleServices.GetElementContentRect(FDrawn.Canvas.Handle, Details, Rect(0, 0, 100, 40), Inside), 'known');
  Chk.IsTrue((Inside.Left > 0) and (Inside.Right < 100) and (Inside.Width > 80), 'within the edge');
  Chk.IsTrue(StyleServices.ContentRect(FDrawn.Canvas.Handle, Details, Rect(0, 0, 100, 40)) = Inside, 'as an answer');
  Chk.IsTrue(StyleServices.HasTransparentParts(Details), 'the corners show what is behind');
end;

procedure TThemeDrawTests.DrawText_InTheGivenColor;
begin
  var Details := StyleServices.GetElementDetails(tbPushButtonNormal);
  var Area := Rect(0, 0, 100, 40);
  Clear;
  Chk.IsTrue(StyleServices.DrawText(FDrawn.Canvas.Handle, Details, 'Hill', Area, [tfCenter, tfVerticalCenter, tfSingleLine]),
    'in the part''s');
  Chk.IsTrue(Inked > 20, 'letters');
  Chk.IsTrue(Area = Rect(0, 0, 100, 40), 'the rectangle stays');
  { on black only green can appear }
  FDrawn.Canvas.Brush.Color := clBlack;
  FDrawn.Canvas.FillRect(Rect(0, 0, 100, 40));
  Chk.IsTrue(StyleServices.DrawText(FDrawn.Canvas.Handle, Details, 'Hill', Area, [tfLeft], clLime), 'in lime');
  var Green := 0;
  var Other := 0;
  for var Y := 0 to 39 do
    for var X := 0 to 99 do
    begin
      var Point := ColorToRGB(FDrawn.Canvas.Pixels[X, Y]);
      if GetGValue(Point) > 200 then
        Inc(Green);
      if (GetRValue(Point) > 0) and (GetGValue(Point) = 0) then
        Inc(Other);
    end;
  Chk.IsTrue(Green > 10, 'green letters');
  Chk.AreEqual(0, Other, 'and no other color');
end;

procedure TThemeDrawTests.DrawText_Measures;
begin
  var Details := StyleServices.GetElementDetails(tbPushButtonNormal);
  var Area := Rect(0, 0, 0, 0);
  Chk.IsTrue(StyleServices.DrawText(FDrawn.Canvas.Handle, Details, 'Hill', Area, [tfCalcRect, tfSingleLine]), 'measured');
  Chk.IsTrue((Area.Width > 10) and (Area.Height > 8), 'the text''s size');
  Chk.AreEqual(0, Inked, 'nothing drawn');
  var Extent: TRect;
  Chk.IsTrue(StyleServices.GetTextExtent(FDrawn.Canvas.Handle, Details, 'Hill', [tfSingleLine], Extent), 'asked');
  Chk.AreEqual(Area.Width, Extent.Width, 'the same width');
end;

procedure TThemeDrawTests.DrawText_WithDrawTextFlags;
begin
  var Details := StyleServices.GetElementDetails(tbPushButtonNormal);
  Chk.IsTrue(StyleServices.DrawText(FDrawn.Canvas.Handle, Details, 'Hill', Rect(0, 0, 100, 40),
    DT_CENTER or DT_VCENTER or DT_SINGLELINE, 0), 'drawn');
  Chk.IsTrue(Inked > 20, 'letters');
  Chk.AreEqual(0, Inked(Rect(0, 0, 20, 40)), 'in the middle');
end;

procedure TThemeDrawTests.DrawText_WithOptions;
begin
  var Details := StyleServices.GetElementDetails(tbPushButtonNormal);
  var Area := Rect(0, 0, 100, 40);
  var Options := Default(TStyleTextOptions);
  StyleServices.DrawText(FDrawn.Canvas.Handle, Details, 'Hill', Area, [tfLeft], Options);
  var Plain := Inked;
  Clear;
  Options.Flags := [stfTextColor, stfShadowColor, stfShadowOffset];
  Options.TextColor := clBlack;
  Options.ShadowColor := clBlue;
  Options.ShadowOffset := Point(3, 3);
  Chk.IsTrue(StyleServices.DrawText(FDrawn.Canvas.Handle, Details, 'Hill', Area, [tfLeft], Options), 'drawn');
  Chk.IsTrue(Inked > Plain, 'the shadow too');
end;

procedure TThemeDrawTests.FontColors_AreTheSystems;
begin
  Chk.IsTrue(StyleServices.GetStyleFontColor(sfButtonTextNormal) = clBtnText, 'the first group');
  Chk.IsTrue(StyleServices.GetStyleFontColor(sfListItemTextSelected) = clHighlightText, 'selected');
  Chk.IsTrue(StyleServices.GetStyleFontColor(sfTextLabelTextDisabled) = clGrayText, 'disabled');
  Chk.IsTrue(StyleServices.GetStyleFontColor(sfWindowTextNormal) = clWindowText, 'the last');
end;

procedure TThemeDrawTests.ThemeChanged_OpensAgain;
begin
  var Form := TForm.CreateNew(nil);
  try
    Form.Show;
    var Before := StyleServices.Theme[teButton];
    Chk.IsTrue(Before <> 0, 'open');
    Chk.IsTrue(StyleServices.Theme[teButton] = Before, 'kept');
    var Size: TSize;
    Chk.IsTrue(Succeeded(GetThemePartSize(Before, 0, 3, 1, nil, TS_TRUE, Size)), 'in use');
    SendMessage(Form.Handle, WM_THEMECHANGED, 0, 0);
    Chk.IsFalse(Succeeded(GetThemePartSize(Before, 0, 3, 1, nil, TS_TRUE, Size)), 'closed');
    Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, StyleServices.GetElementDetails(tbPushButtonNormal),
      Rect(0, 0, 100, 40)), 'draws with a new one');
  finally
    Form.Free;
  end;
end;

procedure TThemeDrawTests.Grid_Colors;

  procedure Has(ADetail: TThemedGrid; ABorder, AFill, AText: TColor; const AWhat: string);
  begin
    var Details := StyleServices.GetElementDetails(ADetail);
    Chk.IsTrue(Details.Element = teGrid, AWhat + ': class');
    var Color: TColor;
    Chk.IsTrue(StyleServices.GetElementColor(Details, ecBorderColor, Color), AWhat + ': a line');
    Chk.AreEqual(Integer(ColorToRGB(ABorder)), Integer(Color), AWhat + ': its color');
    Chk.IsTrue(StyleServices.GetElementColor(Details, ecFillColor, Color), AWhat + ': a ground');
    Chk.AreEqual(Integer(ColorToRGB(AFill)), Integer(Color), AWhat + ': its color');
    Chk.IsTrue(StyleServices.GetElementColor(Details, ecTextColor, Color), AWhat + ': a text');
    Chk.AreEqual(Integer(ColorToRGB(AText)), Integer(Color), AWhat + ': its color');
    Chk.IsFalse(StyleServices.GetElementColor(Details, ecGlowColor, Color), AWhat + ': no glow');
    Chk.IsTrue(Color = clNone, AWhat + ': and no color for it');
  end;

begin
  Has(tgCellNormal, clBtnFace, clWindow, clWindowText, 'cell');
  Has(tgCellSelected, clBtnFace, clHighlight, clHighlightText, 'selected');
  Has(tgCellRowSelectedRight, clBtnFace, clHighlight, clHighlightText, 'the row''s last');
  Has(tgFixedCellNormal, clBtnShadow, clBtnFace, clBtnText, 'fixed');
  Has(tgClassicCellSelected, clBtnFace, clHighlight, clHighlightText, 'classic');
  Has(tgGradientFixedCellPressed, clBtnShadow, cl3DLight, clBtnText, 'gradient, fixed, pressed');
  var Color: TColor;
  Chk.IsFalse(StyleServices.GetElementColor(StyleServices.GetElementDetails(tgGridRoot), ecFillColor, Color), 'the grid itself');
  Chk.IsFalse(StyleServices.DrawElement(FDrawn.Canvas.Handle, StyleServices.GetElementDetails(tgGridDontCare),
    Rect(0, 0, 10, 10)), 'nor is it drawn');
  Chk.IsTrue(StyleServices.Theme[teGrid] = 0, 'Windows has none');
end;

procedure TThemeDrawTests.Grid_IsDrawn;
begin
  var Details := StyleServices.GetElementDetails(tgCellSelected);
  Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, Details, Rect(10, 5, 30, 15)), 'drawn');
  Chk.AreEqual(200, Inked, 'the cell and nothing else');
  Chk.AreEqual(Integer(ColorToRGB(clHighlight)), Integer(FDrawn.Canvas.Pixels[10, 5]), 'the ground');
  Chk.AreEqual(Integer(ColorToRGB(clBtnFace)), Integer(FDrawn.Canvas.Pixels[29, 8]), 'the line right');
  Chk.AreEqual(Integer(ColorToRGB(clBtnFace)), Integer(FDrawn.Canvas.Pixels[12, 14]), 'the line below');
  Clear;
  Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, Details, Rect(10, 5, 30, 15), Rect(0, 0, 15, 40)), 'clipped');
  Chk.AreEqual(50, Inked, 'only in the clip');
end;

procedure TThemeDrawTests.Grid_Text;
begin
  var Details := StyleServices.GetElementDetails(tgCellNormal);
  var Area: TRect;
  Chk.IsTrue(StyleServices.GetTextExtent(FDrawn.Canvas.Handle, Details, 'Cell', [tfLeft], Area), 'measured');
  Chk.IsTrue((Area.Width > 10) and (Area.Height > 8), Format('%d by %d', [Area.Width, Area.Height]));
  Area := Rect(0, 0, 100, 40);
  SetTextColor(FDrawn.Canvas.Handle, $123456);
  Chk.IsTrue(StyleServices.DrawText(FDrawn.Canvas.Handle, Details, 'Cell', Area, [tfLeft]), 'drawn');
  Chk.IsTrue(Inked > 20, 'letters');
  Chk.AreEqual($123456, Integer(GetTextColor(FDrawn.Canvas.Handle)), 'the caller''s color is back');
end;

initialization
  RegisterTest(TThemeDrawTests);

end.
