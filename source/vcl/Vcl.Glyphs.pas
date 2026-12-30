/// <summary>
///   Single source (SSOT) of the check box, radio and expand toggle glyphs.
/// </summary>
/// <remarks>
///   Glyphs of the same concept used to be drawn separately by each control, so their shapes differed -
///   <c>TCheckBox</c> an outline + accent check, the check box of lists a filled box + white check, and the grid
///   yet another shape. Here they are drawn once and every control calls this.
///
///   <para><b>The check mark is a polygon, not lines.</b> Drawn with two <c>DrawLine</c> calls, the joint is not
///   mitered and the thickness looks uneven. Filled as a polygon the thickness is uniform at any size and DPI.</para>
///
///   <para><b>The expand toggle is a global policy + individual override.</b> The default is a circled chevron, and
///   changing <see cref="TGlyphs.DefaultExpandGlyph"/> changes all controls using this helper at once. If a control
///   sets its own value, that one wins.</para>
/// </remarks>
unit Vcl.Glyphs;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Types,
  System.Math,
  Winapi.Windows,
  Vcl.Direct2D,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>The three states of a check box.</summary>
  TCheckGlyphState = (
    cgsUnchecked,
    cgsChecked,
    /// <summary>Partial selection (only some children checked) - shown as a horizontal bar in the middle.</summary>
    cgsIndeterminate
  );

  /// <summary>Shape of the expand and collapse toggle.</summary>
  TExpandGlyphKind = (
    /// <summary>Follows the global setting (<see cref="TGlyphs.DefaultExpandGlyph"/>). The control default.</summary>
    egkDefault,
    /// <summary>A chevron (&gt; / v) in a circle.</summary>
    egkCircleChevron,
    /// <summary>+ / − inside a square with slightly rounded corners (traditional tree style).</summary>
    egkRoundRectSign,
    /// <summary>Only the chevron (&gt; / v), without border or background - same as the tree of Windows Explorer.</summary>
    /// <remarks>Warning: same picture as <c>egkCircleChevron</c> but without the surround. With the surround gone the
    ///   glyph must be enlarged to read as the same size - that correction is inside <c>DrawExpand</c>.</remarks>
    egkChevron,
    /// <summary>Draws nothing - lists that show hierarchy by indentation only.</summary>
    /// <remarks>
    ///   Warning: the node does not become "unexpandable" - only the mark is gone. Collapsing and expanding still work
    ///   with keyboard and double click, and accessibility still reports it as "expandable".
    ///   <para>Used in trees always kept expanded, such as a document table of contents or a category list. There the
    ///   toggle takes space without ever being pressed and pushes text right, blurring the left edge of the list.</para>
    /// </remarks>
    egkNone
  );

  /// <summary>Shared glyph renderer. No instance is created.</summary>
  TGlyphs = class
  strict private
    class var FDefaultExpandGlyph: TExpandGlyphKind;

    class function ResolveExpandKind(AKind: TExpandGlyphKind): TExpandGlyphKind; static;
    class function ScaleW(AValue: Single; APPI: Integer): Single; static;
  public
    /// <summary>
    ///   Draws the check box glyph (box + check or partial mark). Fitted as a square inside the rectangle.
    /// </summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="ARect">Area for the glyph. Shrunk to a square fitting the short side.</param>
    /// <param name="AState">Check state.</param>
    /// <param name="AHot">Whether the mouse hovers.</param>
    /// <param name="AEnabled">Whether enabled. Drawn faint if False.</param>
    /// <param name="APPI">Current DPI.</param>
    class procedure DrawCheckBox(AD2D: TD2DCanvas; const ARect: TRect;
      AState: TCheckGlyphState; AHot, AEnabled: Boolean; APPI: Integer); static;

    /// <summary>Draws the radio glyph (circle + center dot).</summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="ARect">Area for the glyph. Shrunk to a circle fitting the short side.</param>
    /// <param name="AChecked">Whether selected.</param>
    /// <param name="AHot">Whether the mouse hovers.</param>
    /// <param name="AEnabled">Whether enabled.</param>
    /// <param name="APPI">Current DPI.</param>
    class procedure DrawRadio(AD2D: TD2DCanvas; const ARect: TRect;
      AChecked, AHot, AEnabled: Boolean; APPI: Integer); static;

    /// <summary>Draws the on/off switch glyph (round track + white thumb).</summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="ARect">Glyph area. The track fills this rectangle.</param>
    /// <param name="AChecked">True when on - the thumb on the right and the track in the accent color.</param>
    /// <param name="AHot">Whether the mouse hovers.</param>
    /// <param name="AEnabled">Whether enabled.</param>
    /// <param name="APPI">Current DPI.</param>
    /// <remarks>
    ///   Warning: the colors equal the defaults of <c>TSwitch</c> (off border.strong, on accent, thumb text.inverse,
    ///   hover 14% toward white) - a switch in a list and a standalone switch must not look like different things.
    ///   There is no animation (no reason to keep progress per list row).
    /// </remarks>
    class procedure DrawSwitch(AD2D: TD2DCanvas; const ARect: TRect;
      AChecked, AHot, AEnabled: Boolean; APPI: Integer); static;

    /// <summary>Draws the expand and collapse toggle.</summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="ARect">Glyph area.</param>
    /// <param name="AExpanded">True if expanded.</param>
    /// <param name="AHot">Whether the mouse hovers.</param>
    /// <param name="APPI">Current DPI.</param>
    /// <param name="AKind">Shape. egkDefault (default) follows the global setting.</param>
    /// <param name="AColor">Glyph color. clDefault is the theme's 'toggle.fg'.</param>
    class procedure DrawExpand(AD2D: TD2DCanvas; const ARect: TRect;
      AExpanded, AHot: Boolean; APPI: Integer;
      AKind: TExpandGlyphKind = egkDefault; AColor: TColor = clDefault); static;


    /// <summary>Draws the triangular marker by which sliders and bars point at a value.</summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="ARect">Area for the marker. Drawn to fill it.</param>
    /// <param name="ADirection">The pointed side. 0=left, 1=up, 2=right, 3=down.</param>
    /// <param name="AColor">Marker color.</param>
    /// <remarks>
    ///   Warning: if each control drew its own triangle, size and ratio would differ a little - a mark pointing at a
    ///   value must look the same in every control, so it is drawn here once.
    /// </remarks>
    class procedure DrawMarker(AD2D: TD2DCanvas; const ARect: TRect;
      ADirection: Integer; AColor: TColor); static;

    /// <summary>
    ///   Global default shape of the expand and collapse toggle. As long as individual controls use egkDefault,
    ///   changing this value changes the whole app at once. Default <c>egkCircleChevron</c>.
    /// </summary>
    class property DefaultExpandGlyph: TExpandGlyphKind
      read FDefaultExpandGlyph write FDefaultExpandGlyph;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Canvas,   { TColorArgb — HSL 로 체크 채움의 채도를 낮춘다 }
  Vcl.Style;
{$ENDREGION}

{$REGION 'TGlyphs'}

class function TGlyphs.ScaleW(AValue: Single; APPI: Integer): Single;
begin
  Result := AValue * APPI / 96;
  if Result < 1 then
  begin
    Result := 1;
  end;
end;

class function TGlyphs.ResolveExpandKind(AKind: TExpandGlyphKind): TExpandGlyphKind;
begin
  Result := AKind;

  if Result = egkDefault then
  begin
    Result := FDefaultExpandGlyph;
  end;

  { 전역값 자체가 egkDefault 로 잘못 설정된 경우의 안전망. }
  if Result = egkDefault then
  begin
    Result := egkCircleChevron;
  end;
end;

class procedure TGlyphs.DrawCheckBox(AD2D: TD2DCanvas; const ARect: TRect;
  AState: TCheckGlyphState; AHot, AEnabled: Boolean; APPI: Integer);
const
  { 체크된 상자 채움의 채도 배율(테마 강조색 대비). 1 이면 강조색 그대로. }
  CHECKBOX_FILL_SATURATION = 0.65;
begin
  var LSize := Min(ARect.Width, ARect.Height);
  if LSize < 6 then
  begin
    Exit;
  end;

  { 영역 안에서 정사각으로 가운데 정렬 }
  var LLeft := ARect.Left + (ARect.Width - LSize) div 2;
  var LTop := ARect.Top + (ARect.Height - LSize) div 2;
  var LBox := Rect(LLeft, LTop, LLeft + LSize, LTop + LSize);

  var LRadius := Max(2, MulDiv(3, APPI, 96));
  var LStroke := ScaleW(1.2, APPI);

  { 타입 단위 캐스케이드 조회(TStyleManager.Resolve(AClass, ...)) — 인스턴스가 없는
    static 렌더러라 ResolvedPartStyle 을 쓸 수 없지만, 클래스 자체를 키로 조회하면
    앱 전체가 항상 같은 답을 공유한다(SSOT 유지) + 프리셋이 `TGlyphs`/`TGlyphs:checked`
    등으로 전역 글리프 색을 지정할 수 있다. 미지정 시 기존 리터럴 = 회귀 0. }
  var LState := ssNormal;
  if not AEnabled then
  begin
    LState := ssDisabled;
  end
  else
  if AState <> cgsUnchecked then
  begin
    LState := ssChecked;
  end
  else
  if AHot then
  begin
    LState := ssHover;
  end;

  var LGlyphStyle := TStyleManager.Instance.Resolve(TGlyphs, '', LState, nil, 0, '');

  var LAccentDefault := Theme('accent');
  var LBorderDefault := Theme('border');
  var LMarkDefault := Theme('text.inverse');
  if not AEnabled then
  begin
    LAccentDefault := Theme('bg.disabled');
    LBorderDefault := Theme('border.subtle');
    LMarkDefault := Theme('text.disabled');
  end;

  var LAccent: TColor;
  ResolveStyleColor(LGlyphStyle.Bg, LAccentDefault, LAccent);
  { 주의: ResolveStyleColor 의 결과는 「그릴 색이 있는가」다 — 기본값으로 떨어져도 True. 스타일이 색을
    <b>지정했는가</b>는 원래 값이 clNone 이 아닌지로 본다(MergeStyle 의 「설정됨」 판정과 같다). }
  var LAccentFromStyle := LGlyphStyle.Bg <> clNone;
  var LBorder: TColor;
  ResolveStyleColor(LGlyphStyle.BorderColor, LBorderDefault, LBorder);
  var LMark: TColor;
  ResolveStyleColor(LGlyphStyle.Fg, LMarkDefault, LMark);

  if AState = cgsUnchecked then
  begin
    { 미체크 — 안쪽은 창 바탕색으로 채운다. 비워 두면 선택된 행의 바탕이 비쳐 옅은 테두리가
      묻힌다. 호버는 은은한 배경으로 알린다(일시적 강조라 리터럴 유지). }
    AD2D.FillRoundRect(LBox, LRadius, Theme('bg'));
    if AHot and AEnabled then
    begin
      AD2D.FillRoundRect(LBox, LRadius, Theme('accent'), 0.10);
      LBorder := LAccent;
    end;

    AD2D.DrawRoundRectOutline(LBox, LRadius, LBorder, 1.0, LStroke);
    Exit;
  end;

  { 체크/부분 — accent 로 채우고 그 위에 흰 표식(Windows·Fluent 표준). 모든 컨트롤이 이 한 모양을 쓴다. }
  var LFill := LAccent;
  if AHot and AEnabled then
  begin
    LFill := Theme('accent.hover');
  end;

  { 테마 강조색을 그대로 쓰면 작은 상자가 목록 안에서 너무 튀어, 채도만 비율로 낮춘다
    (비율이라 원래 채도가 낮은 테마가 회색으로 무너지지 않는다). 스타일로 색을 지정했으면
    그 색을 그대로 쓴다. }
  if AEnabled and not LAccentFromStyle then
  begin
    var LH: Single;
    var LS: Single;
    var LL: Single;
    var LFillArgb := TColorArgb.FromColor(LFill);
    LFillArgb.ToHSL(LH, LS, LL);
    LFill := TColorArgb.FromHSL(LH, LS * CHECKBOX_FILL_SATURATION, LL).ToColor;
  end;

  AD2D.FillRoundRect(LBox, LRadius, LFill);

  if AState = cgsIndeterminate then
  begin
    { 부분 선택 — 가운데 가로 막대 }
    var LBarH := Max(2, Round(LSize * 0.12));
    var LBarW := Round(LSize * 0.5);
    var LBarX := LBox.Left + (LSize - LBarW) div 2;
    var LBarY := LBox.Top + (LSize - LBarH) div 2;

    AD2D.FillRect(Rect(LBarX, LBarY, LBarX + LBarW, LBarY + LBarH), LMark);
    Exit;
  end;

  { 주의: 체크마크는 <b>폴리곤</b>으로 채운다 — 두 직선으로 그리면 이음매에서 굵기가 튄다.
    좌표는 박스 크기에 대한 비율(0~1)로 두고 마지막에 픽셀로 환산한다. }
  var LT := ScaleW(1.15, APPI) / LSize;   // 획 두께(비율)

  { 체크마크 6점: 짧은 획 아래끝 → 긴 획 위끝 → 안쪽 되짚기.
    좌표는 박스 크기에 대한 비율이다(0~1). }
  var CX1: Single := 0.26;   // 짧은 획 시작
  var CY1: Single := 0.52;
  var CX2: Single := 0.44;   // 꺾이는 점
  var CY2: Single := 0.70;
  var CX3: Single := 0.76;   // 긴 획 끝
  var CY3: Single := 0.32;

  var LPts: array[0..5] of TPoint;

  LPts[0] := Point(LBox.Left + Round(LSize * (CX1 - LT * 0.7)),
                   LBox.Top  + Round(LSize * (CY1 + LT * 0.7)));
  LPts[1] := Point(LBox.Left + Round(LSize * (CX1 + LT * 0.7)),
                   LBox.Top  + Round(LSize * (CY1 - LT * 0.7)));
  LPts[2] := Point(LBox.Left + Round(LSize * CX2),
                   LBox.Top  + Round(LSize * (CY2 - LT * 1.4)));
  LPts[3] := Point(LBox.Left + Round(LSize * (CX3 + LT * 0.7)),
                   LBox.Top  + Round(LSize * (CY3 - LT * 0.7)));
  LPts[4] := Point(LBox.Left + Round(LSize * (CX3 - LT * 0.7)),
                   LBox.Top  + Round(LSize * (CY3 + LT * 0.7)));
  LPts[5] := Point(LBox.Left + Round(LSize * CX2),
                   LBox.Top  + Round(LSize * CY2));

  AD2D.FillPolygon([LPts[0], LPts[1], LPts[2], LPts[3], LPts[4], LPts[5]], LMark);
end;

class procedure TGlyphs.DrawRadio(AD2D: TD2DCanvas; const ARect: TRect;
  AChecked, AHot, AEnabled: Boolean; APPI: Integer);
begin
  var LSize := Min(ARect.Width, ARect.Height);
  if LSize < 6 then
  begin
    Exit;
  end;

  var LCX := ARect.Left + ARect.Width div 2;
  var LCY := ARect.Top + ARect.Height div 2;
  var LRadius := LSize div 2;
  var LStroke := ScaleW(1.2, APPI);

  { TGlyphs.DrawCheckBox 와 동일한 타입 단위 캐스케이드 조회(SSOT 유지 + 프리셋이 전역
    라디오 색을 지정 가능). 미지정 시 기존 리터럴 = 회귀 0. }
  var LState := ssNormal;
  if not AEnabled then
  begin
    LState := ssDisabled;
  end
  else
  if AChecked then
  begin
    LState := ssChecked;
  end
  else
  if AHot then
  begin
    LState := ssHover;
  end;

  var LGlyphStyle := TStyleManager.Instance.Resolve(TGlyphs, '', LState, nil, 0, '');

  var LAccentDefault := Theme('accent');
  var LBorderDefault := Theme('border');
  if not AEnabled then
  begin
    LAccentDefault := Theme('bg.disabled');
    LBorderDefault := Theme('border.subtle');
  end
  else
  if AHot then
  begin
    LBorderDefault := Theme('accent');
  end;

  var LAccent: TColor;
  ResolveStyleColor(LGlyphStyle.Bg, LAccentDefault, LAccent);
  var LBorder: TColor;
  ResolveStyleColor(LGlyphStyle.BorderColor, LBorderDefault, LBorder);
  var LMark: TColor;
  ResolveStyleColor(LGlyphStyle.Fg, Theme('text.inverse'), LMark);

  var LOuter := Rect(LCX - LRadius, LCY - LRadius, LCX + LRadius, LCY + LRadius);

  if not AChecked then
  begin
    { 체크박스와 같은 규칙 — 선택된 행 위에서도 보이게 안쪽을 채운다. }
    AD2D.FillCircle(LCX, LCY, LRadius, Theme('bg'));
  end;

  if AHot and AEnabled and not AChecked then
  begin
    AD2D.FillCircle(LCX, LCY, LRadius, Theme('accent'), 0.10);
  end;

  if AChecked then
  begin
    { 체크박스와 같은 규칙 — accent 로 채우고 가운데를 비운다(도넛). }
    AD2D.FillCircle(LCX, LCY, LRadius, LAccent);

    var LDot := Max(2, Round(LSize * 0.22));
    AD2D.FillCircle(LCX, LCY, LDot, LMark);
    Exit;
  end;

  AD2D.DrawEllipse(LOuter, LBorder, 1.0, LStroke);
end;

class procedure TGlyphs.DrawSwitch(AD2D: TD2DCanvas; const ARect: TRect;
  AChecked, AHot, AEnabled: Boolean; APPI: Integer);
begin
  if (ARect.Width < 8) or (ARect.Height < 6) then
  begin
    Exit;
  end;

  var LTrack := Theme('border.strong');
  if not AEnabled then
  begin
    LTrack := Theme('border');
  end
  else
  if AChecked then
  begin
    LTrack := Theme('accent');
  end;

  if AHot and AEnabled then
  begin
    LTrack := BlendColor(LTrack, clWhite, 0.14);
  end;

  var LThumb := Theme('text.inverse');
  if not AEnabled then
  begin
    LThumb := Theme('text.secondary');
  end;

  var LRadius := ARect.Height div 2;
  AD2D.FillRoundRect(ARect, LRadius, LTrack);

  var LMargin := Max(2, MulDiv(3, APPI, 96));
  var LThumbR := Max(2, LRadius - LMargin);
  var LCY := ARect.Top + LRadius;

  var LCX := ARect.Left + LRadius;
  if AChecked then
  begin
    LCX := ARect.Right - LRadius;
  end;

  AD2D.FillCircle(LCX, LCY, LThumbR, LThumb);
end;

class procedure TGlyphs.DrawMarker(AD2D: TD2DCanvas; const ARect: TRect;
  ADirection: Integer; AColor: TColor);
begin
  if (AD2D = nil) or (ARect.Width <= 0) or (ARect.Height <= 0) then
  begin
    Exit;
  end;

  case ADirection of
    0:  { 왼쪽 }
      AD2D.FillTriangle(
        Point(ARect.Right, ARect.Top),
        Point(ARect.Right, ARect.Bottom),
        Point(ARect.Left, (ARect.Top + ARect.Bottom) div 2), AColor);

    1:  { 위 }
      AD2D.FillTriangle(
        Point(ARect.Left, ARect.Bottom),
        Point(ARect.Right, ARect.Bottom),
        Point((ARect.Left + ARect.Right) div 2, ARect.Top), AColor);

    3:  { 아래 }
      AD2D.FillTriangle(
        Point(ARect.Left, ARect.Top),
        Point(ARect.Right, ARect.Top),
        Point((ARect.Left + ARect.Right) div 2, ARect.Bottom), AColor);
  else  { 오른쪽 }
    AD2D.FillTriangle(
      Point(ARect.Left, ARect.Top),
      Point(ARect.Left, ARect.Bottom),
      Point(ARect.Right, (ARect.Top + ARect.Bottom) div 2), AColor);
  end;
end;

class procedure TGlyphs.DrawExpand(AD2D: TD2DCanvas; const ARect: TRect;
  AExpanded, AHot: Boolean; APPI: Integer; AKind: TExpandGlyphKind; AColor: TColor);
begin
  { 「없음」은 여기서 물러난다 — 아래의 색·스타일 조회까지 갈 이유가 없다.
    주의: <c>ResolveExpandKind</c> 를 거친다 — 전역 기본값이 <c>egkNone</c> 인 앱도 여기서 걸린다. }
  if ResolveExpandKind(AKind) = egkNone then
  begin
    Exit;
  end;

  var LSize := Min(ARect.Width, ARect.Height);
  if LSize < 6 then
  begin
    Exit;
  end;

  var LCX := (ARect.Left + ARect.Right) div 2;
  var LCY := (ARect.Top + ARect.Bottom) div 2;
  var LRadius := LSize div 2;

  { 타입 단위 캐스케이드 — AColor(호출측 명시 색)가 최우선이고, 그다음 프레임(테두리·
    호버 배경)에 SSOT 를 유지한 타입 단위 조회를 얹는다. 미지정 시 기존 리터럴 = 회귀 0. }
  var LExpandState := ssNormal;
  if AHot then
  begin
    LExpandState := ssHover;
  end;

  var LGlyphStyle := TStyleManager.Instance.Resolve(TGlyphs, '', LExpandState, nil, 0, '');

  var LColor := AColor;
  if LColor = clDefault then
  begin
    ResolveStyleColor(LGlyphStyle.Fg, Theme('toggle.fg'), LColor);
  end;

  var LFrameBg: TColor;
  ResolveStyleColor(LGlyphStyle.Bg, Theme('toggle.hover.bg'), LFrameBg);
  var LFrameBorder: TColor;
  ResolveStyleColor(LGlyphStyle.BorderColor, Theme('toggle.border'), LFrameBorder);

  var LStroke := ScaleW(1, APPI);

  if ResolveExpandKind(AKind) = egkRoundRectSign then
  begin
    { 전통적 트리 스타일 — 모서리가 살짝 둥근 사각 안에 + / − (리뷰 19) }
    var LBox := Rect(LCX - LRadius, LCY - LRadius, LCX + LRadius, LCY + LRadius);
    var LCorner := Max(2, MulDiv(2, APPI, 96));

    if AHot then
    begin
      AD2D.FillRoundRect(LBox, LCorner, LFrameBg);
    end;

    AD2D.DrawRoundRectOutline(LBox, LCorner, LFrameBorder, 1.0, LStroke);

    { 부호 — 접힘이면 +, 펼침이면 −. 획 두께는 글리프 크기에 비례시킨다. }
    var LArm := Round(LSize * 0.28);
    var LThick := Max(1, Round(LSize * 0.11));

    AD2D.FillRect(Rect(LCX - LArm, LCY - LThick div 2,
      LCX + LArm, LCY - LThick div 2 + LThick), LColor);

    if not AExpanded then
    begin
      AD2D.FillRect(Rect(LCX - LThick div 2, LCY - LArm,
        LCX - LThick div 2 + LThick, LCY + LArm), LColor);
    end;

    Exit;
  end;

  { 둘레 없는 chevron — 윈도우 탐색기의 트리. 호버에도 배경을 깔지 않는다: 탐색기는
    행 전체가 강조되지 실 글리프에는 아무 표시도 넣지 않는다. }
  var LBare := ResolveExpandKind(AKind) = egkChevron;

  if not LBare then
  begin
    if AHot then
    begin
      AD2D.FillCircle(LCX, LCY, LRadius, LFrameBg);
    end;

    AD2D.DrawEllipse(Rect(LCX - LRadius, LCY - LRadius, LCX + LRadius, LCY + LRadius),
      LFrameBorder, 1.0, LStroke);
  end;

  { 주의: 둘레가 없으면 <b>같은 크기로 안 읽힌다</b> — 원이 차지하던 시각적 무게가 사라지므로
    글리프 자체를 키워 균형을 맞춘다(0.55 → 0.85). }
  var LIconScale: Single := 0.55;
  if LBare then
  begin
    LIconScale := 0.85;
  end;

  var LIconSize := Round(LSize * LIconScale);

  var LIconName := 'chevron-right';
  if AExpanded then
  begin
    LIconName := 'chevron-down';
  end;

  SvgIcons.Draw(LIconName, AD2D, LCX - LIconSize div 2, LCY - LIconSize div 2, LIconSize, LColor);
end;

{$ENDREGION}

initialization
  TGlyphs.DefaultExpandGlyph := egkCircleChevron;

end.
