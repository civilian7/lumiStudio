/// <summary>
///   Single source for showing group titles (captions). Gathers the render logic so that the group box family
///   (<c>TGroupBox</c>, <c>TRadioGroup</c> etc.) draws the title band by the same rules: border/card header, whether
///   a caption is used, and caption position (left, center, right).
///
///   Warning: it is the same pattern as scroll bars (<c>Vcl.ScrollBarRenderer</c>), check glyphs (<c>Vcl.Glyphs</c>)
///   and tab styles (<c>Vcl.TabStyleRenderer</c>): rendering lives in this one place only and controls just pass
///   parameters. Fixing one place changes all consuming controls together.
/// </summary>
unit Vcl.GroupTitleRenderer;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Vcl.Direct2D,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Group title display style.</summary>
  TGroupTitleStyle = (
    /// <summary>Traditional group box: the caption sits on the top border and breaks the line (existing behavior).</summary>
    gtsEmbedded,
    /// <summary>Card style: a background band at the top with the caption on it. The border is a divider below the band.</summary>
    gtsHeaderBar,
    /// <summary>Caption text only, without background or line. The border surrounds the whole control.</summary>
    gtsPlain,
    /// <summary>No caption shown. Only the border surrounds the whole control.</summary>
    gtsNone,
    /// <summary>Divider style: a single thin line beside the caption (same look as <c>TDivider</c>). No rectangular border is drawn.
    ///   When grouping children that have their own borders, such as input boxes, lines do not look double, and even with
    ///   several groups stacked vertically the children's columns line up across groups (the group box only acts as a container).</summary>
    gtsDivider
  );

  /// <summary><see cref="TGroupTitleStyle"/> ↔ string conversion helper.</summary>
  TGroupTitleStyleHelper = record helper for TGroupTitleStyle
    /// <summary>Converts an enum to a lowercase identifier (e.g. gtsHeaderBar → 'headerbar').</summary>
    function ToString: string;
  end;

  /// <summary>
  ///   Bundle of values needed to draw one title band. Colors are received already resolved
  ///   (the theme and stylesheet cascade is the consuming control's job).
  /// </summary>
  TGroupTitleParams = record
    /// <summary>Caption to show. Nothing is drawn if it is an empty string.</summary>
    Text: string;
    /// <summary>Display style.</summary>
    Style: TGroupTitleStyle;
    /// <summary>Horizontal caption alignment (left/center/right).</summary>
    Alignment: TAlignment;
    /// <summary>Caption text color.</summary>
    TextColor: TColor;
    /// <summary>
    ///   For <c>gtsEmbedded</c>, the color to paint when breaking the border line (= the control background color);
    ///   for <c>gtsHeaderBar</c>, the band background color.
    /// </summary>
    BgColor: TColor;
    /// <summary>Border and divider color.</summary>
    BorderColor: TColor;
    /// <summary>Caption font name.</summary>
    FontName: string;
    /// <summary>Caption font size (pt).</summary>
    FontSize: Integer;
    /// <summary>Whether to draw the caption in bold.</summary>
    Bold: Boolean;
    /// <summary>Current DPI (96=100%). Used to scale internal logical constants.</summary>
    PPI: Integer;
    /// <summary>
    ///   Title band height (device px). 0 computes it from the font (existing behavior).
    ///   Fill it only when you want to set the band height yourself, as with <c>gtsHeaderBar</c>.
    /// </summary>
    BandHeightPx: Integer;
  end;

  /// <summary>Group title band renderer (stateless: class methods only).</summary>
  TGroupTitleRenderer = record
  public
    /// <summary>
    ///   Height (px) the title band takes. 0 if <c>gtsNone</c> or the caption is empty.
    /// </summary>
    /// <param name="AD2D">Canvas for querying font metrics. If nil, estimated from logical defaults.</param>
    /// <param name="AParams">Title parameters.</param>
    /// <returns>Band height (px, at the current DPI).</returns>
    class function BandHeight(AD2D: TD2DCanvas; const AParams: TGroupTitleParams): Integer; static;

    /// <summary>
    ///   Where the rectangular border goes. <c>gtsEmbedded</c> starts at the middle of the band, the others at 0.
    ///   <c>gtsDivider</c> has no border, so it returns an empty rectangle.
    /// </summary>
    /// <remarks>A control that draws the border as the descriptor (<c>TBorder</c>) says (<c>TGroupBox</c>)
    ///   takes only this place and draws with <c>StyleDrawBorder</c> — dashed lines and rounded corners then follow
    ///   the same rules as other controls. <see cref="PaintFrame"/> is the basic version that draws a 1px solid line here.</remarks>
    class function FrameRect(AD2D: TD2DCanvas; const ABounds: TRect; const AParams: TGroupTitleParams): TRect; static;

    /// <summary>
    ///   Draws the border of the whole control. The start y differs by style —
    ///   <c>gtsEmbedded</c> starts at the middle of the band, the others at 0. <c>gtsDivider</c> draws none.
    /// </summary>
    /// <param name="AD2D">Render canvas.</param>
    /// <param name="ABounds">Control client rectangle.</param>
    /// <param name="AParams">Title parameters.</param>
    /// <param name="ABorderWidth">Border thickness (px, already DPI scaled).</param>
    class procedure PaintFrame(AD2D: TD2DCanvas; const ABounds: TRect;
      const AParams: TGroupTitleParams; ABorderWidth: Single); static;

    /// <summary>
    ///   Draws the title band (background + caption). Must be called after <see cref="PaintFrame"/> so that the
    ///   "line break" of <c>gtsEmbedded</c> sits on top of the border.
    /// </summary>
    /// <param name="AD2D">Render canvas.</param>
    /// <param name="ABounds">Control client rectangle.</param>
    /// <param name="AParams">Title parameters.</param>
    class procedure PaintTitle(AD2D: TD2DCanvas; const ABounds: TRect;
      const AParams: TGroupTitleParams); static;
  end;

const
  /// <summary>Inner left and right margin of the caption (96 DPI logical px): the gap to the edge when aligned left or right.</summary>
  GROUP_TITLE_PAD = 10;
  /// <summary>Extra painted left and right of the text when the caption background breaks the border line (96 DPI logical px).</summary>
  GROUP_TITLE_GAP = 4;
  /// <summary>Default band height used when font metrics cannot be obtained (96 DPI logical px).</summary>
  GROUP_TITLE_H = 18;
  /// <summary>Line thickness of <c>gtsDivider</c> (96 DPI logical px). It is dotted, so 1px is invisible and 3px is heavy.</summary>
  GROUP_DIVIDER_WIDTH = 2;
  /// <summary>Line opacity of <c>gtsDivider</c>: fainter than an input box border.</summary>
  GROUP_DIVIDER_ALPHA = 0.35;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.Canvas,
  Vcl.Themes;
{$ENDREGION}

{$REGION 'TGroupTitleStyleHelper'}
function TGroupTitleStyleHelper.ToString: string;
begin
  case Self of
    gtsEmbedded:  Result := 'embedded';
    gtsHeaderBar: Result := 'headerbar';
    gtsPlain:     Result := 'plain';
    gtsNone:      Result := 'none';
    gtsDivider:   Result := 'divider';
  else
    Result := 'embedded';
  end;
end;
{$ENDREGION}

{$REGION 'TGroupTitleRenderer'}

class function TGroupTitleRenderer.BandHeight(AD2D: TD2DCanvas;
  const AParams: TGroupTitleParams): Integer;
begin
  Result := 0;

  if (AParams.Style = gtsNone) or (AParams.Text = '') then
  begin
    Exit;
  end;

  { 호출측이 높이를 직접 정했으면 그대로 쓴다 — 렌더·히트테스트·항목 배치가 모두
    이 함수를 거치므로 여기 한 곳만 보면 전부 같은 값을 쓴다. }
  if AParams.BandHeightPx > 0 then
  begin
    Result := AParams.BandHeightPx;
    Exit;
  end;

  if Assigned(AD2D) then
  begin
    AD2D.SetFont(AParams.FontName, AParams.FontSize, AParams.Bold);
    Result := AD2D.TextHeight('Ag') + MulDiv(4, AParams.PPI, 96);
  end
  else
  begin
    Result := MulDiv(GROUP_TITLE_H, AParams.PPI, 96);
  end;
end;

class function TGroupTitleRenderer.FrameRect(AD2D: TD2DCanvas; const ABounds: TRect;
  const AParams: TGroupTitleParams): TRect;
begin
  { 구분선형은 사각 테두리가 없다 — 선은 PaintTitle 이 캡션 옆에 긋는다. }
  if AParams.Style = gtsDivider then
  begin
    Exit(TRect.Empty);
  end;

  var LBandH := BandHeight(AD2D, AParams);
  var LTop := ABounds.Top;

  { 전통 그룹 상자만 캡션 중앙선에서 테두리를 시작한다 — 캡션이 선을 끊는 모양을 만들기 위함.
    카드형은 띠가 테두리 안쪽에 들어가므로 위에서부터 온전한 사각을 그린다. }
  if (AParams.Style = gtsEmbedded) and (LBandH > 0) then
  begin
    LTop := ABounds.Top + LBandH div 2;
  end;

  Result := TRect.Create(ABounds.Left, LTop, ABounds.Right, ABounds.Bottom);
end;

class procedure TGroupTitleRenderer.PaintFrame(AD2D: TD2DCanvas; const ABounds: TRect;
  const AParams: TGroupTitleParams; ABorderWidth: Single);
begin
  if not Assigned(AD2D) then
  begin
    Exit;
  end;

  var LRect := FrameRect(AD2D, ABounds, AParams);
  if LRect.IsEmpty then
  begin
    Exit;
  end;

  { 다른 입력 컨트롤(에디트·콤보)과 같은 모서리 반경 — 테마 metric(radius.md) }
  AD2D.DrawRoundRectOutline(LRect, ControlRadius(-1, AParams.PPI), AParams.BorderColor, 1.0, ABorderWidth);
end;

class procedure TGroupTitleRenderer.PaintTitle(AD2D: TD2DCanvas; const ABounds: TRect;
  const AParams: TGroupTitleParams);
begin
  if not Assigned(AD2D) then
  begin
    Exit;
  end;

  if (AParams.Style = gtsNone) or (AParams.Text = '') then
  begin
    Exit;
  end;

  AD2D.SetFont(AParams.FontName, AParams.FontSize, AParams.Bold);

  var LBandH := BandHeight(AD2D, AParams);
  var LPad := MulDiv(GROUP_TITLE_PAD, AParams.PPI, 96);
  var LGap := MulDiv(GROUP_TITLE_GAP, AParams.PPI, 96);
  var LTextW := AD2D.TextWidth(AParams.Text);

  { 캡션 x — 정렬에 따라 결정. 가운데/오른쪽은 텍스트 폭이 있어야 계산되므로 여기서 처리한다. }
  var LX: Integer;
  case AParams.Alignment of
    taCenter:
      LX := ABounds.Left + (ABounds.Width - LTextW) div 2;
    taRightJustify:
      LX := ABounds.Right - LPad - LTextW;
  else
    LX := ABounds.Left + LPad;
  end;

  { 주의: <b>구분선형의 왼쪽 정렬은 글자를 왼쪽 끝에 붙인다</b>. 구분선형은 테두리가
    없어 캡션 앞에 선이 없는데, 여백만큼 들여 쓰면 <b>아무것도 없는 자리에 글자가 떠</b> 보이고 묶음 안
    항목의 왼쪽 선과도 어긋난다. 왼쪽을 띄우려면 그 자리에 선이 있어야 한다. }
  var LFlush := (AParams.Style = gtsDivider) and (AParams.Alignment = taLeftJustify);

  if LFlush then
  begin
    LX := ABounds.Left;
  end
  else
  if LX < ABounds.Left + LGap then
  begin
    { 음수/넘침 방어 — 캡션이 컨트롤보다 길면 왼쪽 여백에 붙인다. }
    LX := ABounds.Left + LGap;
  end;

  var LBandRect := TRect.Create(ABounds.Left, ABounds.Top, ABounds.Right, ABounds.Top + LBandH);

  case AParams.Style of
    gtsHeaderBar:
      begin
        { 카드형 — 띠 전체를 배경색으로 채우고 아래에 구분선을 둔다. }
        AD2D.FillRect(LBandRect, AParams.BgColor);
        AD2D.DrawHLine(ABounds.Left, ABounds.Right, LBandRect.Bottom - 1, AParams.BorderColor);
      end;

    gtsEmbedded:
      begin
        { 전통형 — 텍스트가 놓일 구간만 배경색으로 덮어 테두리 선을 끊는다. }
        AD2D.FillRect(TRect.Create(LX - LGap, ABounds.Top, LX + LTextW + LGap, ABounds.Top + LBandH),
          AParams.BgColor);
      end;

    gtsDivider:
      begin
        { 구분선형 — 띠 세로 중앙에 선 하나, 캡션 자리만 비운다. 왼쪽 정렬이면 캡션 뒤로,
          오른쪽 정렬이면 캡션 앞으로, 가운데면 양쪽으로 선이 뻗는다(TDivider 와 같은 규칙).
          주의: 선은 흐린 점선 2px 이다 — 실선 1px 은 입력칸 테두리와 같은 무게라
            제목 줄이 칸 사이 경계선처럼 읽힌다. 굵고 흐린 점선은 "구역"으로 읽힌다. }
        var LY := ABounds.Top + LBandH div 2;
        var LLeft := ABounds.Left + LPad;
        var LRight := ABounds.Right - LPad;

        // 글자를 왼쪽 끝에 붙였으면 선도 오른쪽 끝까지 — 묶음 안 항목의 오른쪽 끝과 같은 선이다.
        if LFlush then
        begin
          LLeft := ABounds.Left;
          LRight := ABounds.Right;
        end;
        var LWidth := MulDiv(GROUP_DIVIDER_WIDTH, AParams.PPI, 96);
        var LStroke := DashStroke([1, 1.5]);
        LStroke.StartCap := csRound;
        LStroke.EndCap := csRound;
        if LX - LGap > LLeft then
        begin
          AD2D.DrawLineEx(LLeft, LY, LX - LGap, LY, AParams.BorderColor, LStroke, GROUP_DIVIDER_ALPHA, LWidth);
        end;

        if LX + LTextW + LGap < LRight then
        begin
          AD2D.DrawLineEx(LX + LTextW + LGap, LY, LRight, LY, AParams.BorderColor, LStroke,
            GROUP_DIVIDER_ALPHA, LWidth);
        end;
      end;
  end;

  { 텍스트 — 띠 수직 중앙. DrawTextRect 대신 좌표 지정으로 그려 정렬 계산을 한 곳(LX)에 모은다. }
  var LTextH := AD2D.TextHeight('Ag');
  AD2D.DrawText(AParams.Text, LX, ABounds.Top + (LBandH - LTextH) div 2, AParams.TextColor);
end;

{$ENDREGION}

end.
