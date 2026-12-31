/// <summary>
///   Common engine for layout and rendering of button content (icon+text+description). DPI scaling is the caller's
///   responsibility. DrawSegmentContent / BarSegmentColors are common primitives for rendering toolbar and status
///   bar segments.
/// </summary>
unit Vcl.ButtonRender;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.BarBase,
  Vcl.ButtonTypes,
  Vcl.Direct2D,
  Vcl.Svg;
{$ENDREGION}

/// <summary>When the caption is short by AExcess pixels, takes that much evenly from the three margins (left, beside
///   the picture, right). If taking all of it is still not enough, all three are 0, and only then is the caption
///   ellipsized. If AExcess is 0 or less, they stay as they are.</summary>
procedure GiveUpPadding(AExcess: Integer; var ALeft, AGap, ARight: Integer);

/// <summary>Lays out and renders button content inside ARect by the Display/IconPosition rules.
///   AIconSize/AGap/APad are pixel values that the caller passes already DPI scaled.</summary>
/// <param name="AEnabled">If False, the color icon (full SVG) is drawn faded (<c>TSvgIcon.DrawState</c>). The
///   disabled color of text and monochrome icons is passed through AFg as before.</param>
/// <remarks>When AWordWrap is True, the caption wraps when it exceeds the width of its place (Delphi
/// <c>TButton.WordWrap</c>). Not used for the display with a description (bdIconTextDesc).</remarks>
procedure DrawButtonContent(AD2D: TD2DCanvas; const ARect: TRect;
  ADisplay: TButtonDisplay; AIconPos: TIconPosition;
  const AIconName, ACaption, ADescription: string;
  AIconSize, AGap: Integer; const APad: TRect; AFg, ADescFg: TColor;
  const AFontName: string; AFontSize: Integer; AIcon: TSvgIcon = nil; ABold: Boolean = False;
  AWordWrap: Boolean = False; AEnabled: Boolean = True);

/// <summary>
///   Measures the minimum width <see cref="DrawButtonContent"/> needs to draw without clipping.
/// </summary>
/// <param name="AD2D">Canvas used to measure text. Returns 0 if nil.</param>
/// <param name="ADisplay">Combination of icon/text display.</param>
/// <param name="AIconName">Icon name (empty string means no icon).</param>
/// <param name="ACaption">Button text (display string with the accelerator <c>&amp;</c> removed).</param>
/// <param name="AIconSize">Icon size (px, DPI scaled by the caller).</param>
/// <param name="AGap">Gap between icon and text (px).</param>
/// <param name="APad">Inner margin (px).</param>
/// <param name="AFontName">Font name.</param>
/// <param name="AFontSize">Font size (pt).</param>
/// <returns>Minimum width needed (px).</returns>
/// <remarks>
///   Warning: the drawing side and the measuring side must use the same rules. If a caller adds up margins and icon
///   size separately to set the width, the moment that figure diverges from the renderer the text is ellipsized;
///   the "Details" button of TaskDialog was actually cut off that way.
/// </remarks>
function MeasureButtonContentWidth(AD2D: TD2DCanvas;
  ADisplay: TButtonDisplay; const AIconName, ACaption: string;
  AIconSize, AGap: Integer; const APad: TRect;
  const AFontName: string; AFontSize: Integer; ABold: Boolean = False): Integer;

/// <summary>Draws the drop-down ▼ mark in a uniform shape (chevron-down SVG) at the right of ARect.
///   AIconSize and padding are 96 DPI logical values scaled by ACurrentPPI.</summary>
procedure DrawDropChevron(AD2D: TD2DCanvas; const ARect: TRect; AColor: TColor; ACurrentPPI: Integer);

/// <summary>
///   Draws a drop-down chevron at center coordinates. For controls that have already calculated the button cell.
/// </summary>
/// <remarks>
///   Warning: the ARect version (<see cref="DrawDropChevron"/>) also decides the placement "stuck to the right of
///   the rectangle". Controls such as combo boxes and edits, where the center of the button cell is already fixed,
///   use this function: drawing a triangle directly with <c>FillTriangle</c> gives a shape different from the
///   chevron.
/// </remarks>
/// <param name="AD2D">Canvas.</param>
/// <param name="ACX">Center X.</param>
/// <param name="ACY">Center Y.</param>
/// <param name="AColor">Glyph color.</param>
/// <param name="ACurrentPPI">Current DPI.</param>
procedure DrawDropChevronAt(AD2D: TD2DCanvas; ACX, ACY: Integer; AColor: TColor; ACurrentPPI: Integer);


/// <summary>Primitive that lays out and renders icon+text for toolbar and status bar segments.
///   Lays out and renders inside ARect in the ADisplay form (icon/text/icon+text).
///   AIconSize is a logical value at 96 DPI, scaled by ACurrentPPI.
///   AAlign is used to align the text (and the horizontal group).</summary>
/// <param name="AD2D">D2D canvas used for rendering</param>
/// <param name="ARect">Area to lay out the content in</param>
/// <param name="ACaption">Caption to show. Ignored for bdIcon or an empty string.</param>
/// <param name="AIconName">SVG icon name. Ignored for bdText or an empty string.</param>
/// <param name="ADisplay">Display form (bdIcon/bdText/bdIconText). bdIconTextDesc is not supported.</param>
/// <param name="AIconSize">Icon size (logical px at 96 DPI). Scaled by ACurrentPPI internally.</param>
/// <param name="AFg">Foreground color of icon and text</param>
/// <param name="ACurrentPPI">Current DPI. Used to scale the icon and gap.</param>
/// <param name="AAlign">Horizontal alignment of the text and group</param>
/// <param name="AEnabled">If False, the color icon (full SVG) is drawn faded (<c>TSvgIcon.DrawState</c>)</param>
/// <param name="AIcon">Icon to draw (an image list picture, etc.). If given, drawn instead of AIconName</param>
/// <param name="AGap">Between icon and text (96 DPI logical px). Negative means the default gap</param>
/// <param name="ATight">If True, when text overflows, the margins around the text and the space to the icon are
///   reduced down to 0 before ellipsizing (buttons)</param>
procedure DrawSegmentContent(AD2D: TD2DCanvas; const ARect: TRect;
  const ACaption, AIconName: string;
  ADisplay: TButtonDisplay; AIconSize: Integer;
  AFg: TColor; ACurrentPPI: Integer; AAlign: TAlignment; AEnabled: Boolean = True;
  AIcon: TSvgIcon = nil; AGap: Integer = -1; ATight: Boolean = False);

/// <summary>Converts a set of bar item states (TBarItemStates) to theme token colors.
///   Priority: Disabled > Pressed > Checked > Hot > default.
///   ABg = clNone means the background is not rendered.</summary>
/// <param name="AState">Set of runtime states of the bar item</param>
/// <param name="ABg">Output: background color (clNone = transparent/not rendered)</param>
/// <param name="AFg">Output: foreground (text and icon) color</param>
/// <param name="ABgOpacity">Output: background alpha (0.0 to 1.0)</param>
procedure BarSegmentColors(const AState: TBarItemStates;
  out ABg: TColor; out AFg: TColor; out ABgOpacity: Single);

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

// 96DPI 기준 세그먼트 기본 갭(px)
const
  CSEG_GAP_DEFAULT = 6;

procedure BarSegmentColors(const AState: TBarItemStates;
  out ABg: TColor; out AFg: TColor; out ABgOpacity: Single);
begin
  // 우선순위: bisDisabled > bisPressed > bisChecked > bisHot > 기본
  if bisDisabled in AState then
  begin
    ABg := clNone;
    AFg := Theme('text.secondary');
    ABgOpacity := 1.0;
  end
  else
  if bisPressed in AState then
  begin
    ABg := Theme('button.pressed');
    AFg := Theme('text');
    ABgOpacity := 1.0;
  end
  else
  if bisChecked in AState then
  begin
    ABg := Theme('button.pressed');
    { 주의: <b>「켜짐」은 「눌림」보다 옅어야 한다</b>. 0.8 은 누른 색과 거의 같아, 켜 둔 단추가
      <b>계속 눌려 있는 것처럼</b> 보인다 — 툴바에 토글이 여럿이면 그 띠가 얼룩덜룩해진다.
      주의: 색은 그대로 두고 <b>농도만</b> 내린다: 팔레트를 건드리면 테마마다 다시 골라야 한다.
      실측(밝은 테마, 바탕 #F3F3F3): 0.8 → #CACACA, 0.45 → #DCDCDC. 호버(#E8E8E8)보다는
      진하고 눌림(#C0C0C0)보다는 옅어 세 상태가 그대로 갈린다. }
    AFg := Theme('text');
    ABgOpacity := 0.45;
  end
  else
  if bisHot in AState then
  begin
    ABg := Theme('button.hover');
    AFg := Theme('text');
    ABgOpacity := 1.0;
  end
  else
  begin
    ABg := clNone;
    AFg := Theme('text');
    ABgOpacity := 1.0;
  end;
end;

const
  { DrawTextRect 가 글자 좌우에 두는 여백 }
  TEXT_RECT_PAD = 4;

procedure DrawSegmentContent(AD2D: TD2DCanvas; const ARect: TRect;
  const ACaption, AIconName: string;
  ADisplay: TButtonDisplay; AIconSize: Integer;
  AFg: TColor; ACurrentPPI: Integer; AAlign: TAlignment; AEnabled: Boolean = True;
  AIcon: TSvgIcon = nil; AGap: Integer = -1; ATight: Boolean = False);
var
  LIcon: TSvgIcon;
  LScaledIconSize: Integer;
  LGap: Integer;
  LHasIcon: Boolean;
  LHasText: Boolean;
  LTextW: Integer;
  LIconExtent: Integer;
  LGroupW: Integer;
  LStartX: Integer;
  LIY: Integer;
  LX: Integer;
begin
  LScaledIconSize := MulDiv(AIconSize, ACurrentPPI, 96);
  LGap := MulDiv(if AGap < 0 then CSEG_GAP_DEFAULT else AGap, ACurrentPPI, 96);

  LHasIcon := (ADisplay in [bdIcon, bdIconText]) and ((AIcon <> nil) or (AIconName <> ''));
  LHasText := (ADisplay in [bdText, bdIconText]) and (ACaption <> '');

  // 아이콘 조회
  LIcon := AIcon;

  if LHasIcon and (LIcon = nil) then
  begin
    LIcon := SvgIcons.Get(AIconName);
  end;

  { 아이콘 전용 — ARect 중앙 }
  if LHasIcon and (not LHasText) then
  begin
    if LIcon <> nil then
    begin
      var LIX := ARect.Left + (ARect.Width - LScaledIconSize) div 2;
      LIY := ARect.Top + (ARect.Height - LScaledIconSize) div 2;
      LIcon.DrawState(AD2D, LIX, LIY, LScaledIconSize, AFg, AEnabled);
    end;

    Exit;
  end;

  { 텍스트 전용 }
  if LHasText and (not LHasIcon) then
  begin
    AD2D.DrawTextRect(ARect, ACaption, AAlign, AFg, 1.0,
      if ATight and (AD2D.TextWidth(ACaption) > ARect.Width - 2 * TEXT_RECT_PAD) then 0 else TEXT_RECT_PAD);

    Exit;
  end;

  { 아이콘+텍스트 — 수평 그룹 AAlign 정렬 }
  LTextW := 0;

  if LHasText then
  begin
    LTextW := AD2D.TextWidth(ACaption);
  end;

  var LTextPad := TEXT_RECT_PAD;
  if ATight and (LIcon <> nil) and (LScaledIconSize + LGap + LTextW + 2 * TEXT_RECT_PAD > ARect.Width) then
  begin
    LTextPad := 0;
    LGap := Max(0, Min(LGap + TEXT_RECT_PAD, ARect.Width - LScaledIconSize - LTextW));
  end;

  LIconExtent := IfThen(LIcon <> nil, LScaledIconSize + IfThen(LHasText, LGap, 0), 0);
  LGroupW := LIconExtent + LTextW;

  case AAlign of
    taCenter:
    begin
      LStartX := ARect.Left + (ARect.Width - LGroupW) div 2;

      if LStartX < ARect.Left then
      begin
        LStartX := ARect.Left;
      end;
    end;

    taRightJustify:
    begin
      LStartX := ARect.Right - LGroupW;

      if LStartX < ARect.Left then
      begin
        LStartX := ARect.Left;
      end;
    end;
  else
    // taLeftJustify
    LStartX := ARect.Left;
  end;

  LIY := ARect.Top + (ARect.Height - LScaledIconSize) div 2;
  LX := LStartX;

  if LIcon <> nil then
  begin
    LIcon.DrawState(AD2D, LX, LIY, LScaledIconSize, AFg, AEnabled);
    LX := LX + LScaledIconSize + IfThen(LHasText, LGap, 0);
  end;

  if LHasText then
  begin
    { 그룹의 폭은 글자 둘레의 여백 없이 잰 것이다: 그 여백 때문에 말줄임되지 않게 사각을 넓힌다 }
    var LTextRight := if ATight and (LTextPad > 0) then Max(ARect.Right, LX + LTextW + 2 * LTextPad) else ARect.Right;
    AD2D.DrawTextRect(Rect(LX, ARect.Top, LTextRight, ARect.Bottom), ACaption, taLeftJustify, AFg, 1.0, LTextPad);
  end;
end;

function MeasureButtonContentWidth(AD2D: TD2DCanvas;
  ADisplay: TButtonDisplay; const AIconName, ACaption: string;
  AIconSize, AGap: Integer; const APad: TRect;
  const AFontName: string; AFontSize: Integer; ABold: Boolean = False): Integer;
begin
  if AD2D = nil then
  begin
    Exit(0);
  end;

  var LHasIcon := (ADisplay in [bdIcon, bdIconText, bdIconTextDesc]) and (AIconName <> '');
  var LHasText := (ADisplay in [bdText, bdIconText, bdIconTextDesc]) and (ACaption <> '');

  Result := APad.Left + APad.Right;

  if LHasIcon then
  begin
    Result := Result + AIconSize;
    if LHasText then
    begin
      Result := Result + AGap;
    end;
  end;

  if LHasText then
  begin
    AD2D.SetFont(AFontName, AFontSize, ABold);
    Result := Result + AD2D.TextWidth(ACaption);
  end;
end;

procedure GiveUpPadding(AExcess: Integer; var ALeft, AGap, ARight: Integer);
begin
  var LAll := ALeft + AGap + ARight;
  if (AExcess <= 0) or (LAll <= 0) then
  begin
    Exit;
  end;

  var LKept := Max(0, LAll - AExcess);
  ALeft := ALeft * LKept div LAll;
  AGap := AGap * LKept div LAll;
  ARight := LKept - ALeft - AGap;
end;

procedure DrawButtonContent(AD2D: TD2DCanvas; const ARect: TRect;
  ADisplay: TButtonDisplay; AIconPos: TIconPosition;
  const AIconName, ACaption, ADescription: string;
  AIconSize, AGap: Integer; const APad: TRect; AFg, ADescFg: TColor;
  const AFontName: string; AFontSize: Integer; AIcon: TSvgIcon = nil; ABold: Boolean = False;
  AWordWrap: Boolean = False; AEnabled: Boolean = True);
begin
  var LInner := Rect(ARect.Left + APad.Left, ARect.Top + APad.Top,
    ARect.Right - APad.Right, ARect.Bottom - APad.Bottom);

  var LHasIcon := (ADisplay in [bdIcon, bdIconText, bdIconTextDesc]) and ((AIcon <> nil) or (AIconName <> ''));
  var LHasText := (ADisplay in [bdText, bdIconText, bdIconTextDesc]) and (ACaption <> '');
  var LHasDesc := (ADisplay = bdIconTextDesc) and (ADescription <> '');

  AD2D.SetFont(AFontName, AFontSize, ABold);

  // AIcon(이미지리스트 등 직접 지정) 우선, 없으면 AIconName 을 레지스트리에서 해석.
  var LIcon: TSvgIcon := nil;
  if LHasIcon then
  begin
    if AIcon <> nil then
    begin
      LIcon := AIcon;
    end
    else
    begin
      LIcon := SvgIcons.Get(AIconName);
    end;
  end;

  { 아이콘 전용 — inner 중앙 }
  if LHasIcon and (not LHasText) then
  begin
    if LIcon <> nil then
    begin
      var LIX := LInner.Left + (LInner.Width - AIconSize) div 2;
      var LIY := LInner.Top + (LInner.Height - AIconSize) div 2;
      LIcon.DrawState(AD2D, LIX, LIY, AIconSize, AFg, AEnabled);
    end;

    Exit;
  end;

  { 아이콘+캡션+설명 — 좌측 정렬, 캡션 bold 위/설명 dim 아래 }
  if LHasDesc then
  begin
    var LLeft := LInner.Left;
    if LIcon <> nil then
    begin
      var LIY := LInner.Top + (LInner.Height - AIconSize) div 2;
      LIcon.DrawState(AD2D, LLeft, LIY, AIconSize, AFg, AEnabled);
      LLeft := LLeft + AIconSize + AGap;
    end;

    var LCapH := AD2D.TextHeight('Ag');
    var LTop := LInner.Top + (LInner.Height - LCapH * 2 - 2) div 2;

    AD2D.SetFont(AFontName, AFontSize, True);
    AD2D.DrawText(ACaption, LLeft, LTop, AFg);
    AD2D.SetFont(AFontName, AFontSize - 1);
    AD2D.DrawText(ADescription, LLeft, LTop + LCapH + 2, ADescFg);
    AD2D.SetFont(AFontName, AFontSize, ABold);

    Exit;
  end;

  { 텍스트 전용 또는 아이콘+텍스트 }
  var LTextW := 0;
  if LHasText then
  begin
    LTextW := AD2D.TextWidth(ACaption);
  end;

  if AIconPos = ipTop then
  begin
    var LTextH := AD2D.TextHeight('Ag');
    { 줄바꿈: 글자 자리는 안쪽 폭에서 잰 높이(아이콘 아래 남는 높이까지) }
    if AWordWrap and LHasText then
    begin
      var LWrapH := AD2D.TextHeightForWidth(ACaption, LInner.Width - 8);
      var LRoom := LInner.Height - IfThen(LIcon <> nil, AIconSize + AGap, 0);
      LTextH := Max(LTextH, Min(LWrapH, LRoom));
    end;
    var LTotalH := IfThen(LIcon <> nil, AIconSize, 0) + IfThen(LHasText, AGap + LTextH, 0);
    var LTop := LInner.Top + (LInner.Height - LTotalH) div 2;

    if LIcon <> nil then
    begin
      var LIX := LInner.Left + (LInner.Width - AIconSize) div 2;
      LIcon.DrawState(AD2D, LIX, LTop, AIconSize, AFg, AEnabled);
      LTop := LTop + AIconSize + AGap;
    end;

    if LHasText then
    begin
      { 넘치면 여백 없이 버튼 폭을 다 쓴다 }
      if not AWordWrap and (LTextW > LInner.Width - 2 * TEXT_RECT_PAD) then
        AD2D.DrawTextRect(Rect(ARect.Left, LTop, ARect.Right, LTop + LTextH), ACaption, taCenter, AFg, 1.0, 0)
      else
        AD2D.DrawTextRect(Rect(LInner.Left, LTop, LInner.Right, LTop + LTextH), ACaption, taCenter, AFg, 1.0, 4,
          not AWordWrap);
    end;

    Exit;
  end;

  { 주의: 아이콘이 없으면 **재지 않고** 렌더러에게 중앙 정렬을 맡긴다.
    잰 폭으로 시작 X 를 구하면, 실측이 실제 렌더 폭보다 좁게 나올 때(폰트 대체 등 —
    TButton.PreferredWidth 주석이 말하는 그 현상) 시작점이 그만큼 왼쪽으로 덜 밀려
    글자가 오른쪽으로 치우쳐 보이고 끝이 잘린다. 사용자가 '취소 버튼이 오른쪽으로
    치우쳐 보인다' 고 지적한 그것이다. 중앙 정렬은 렌더러 스스로 계산하므로 어긋날 수 없다. }
  if not LHasIcon and LHasText then
  begin
    { 넘치면 여백 없이 버튼 폭을 다 쓴다 — 가운데에 놓이므로 좌우 여백이 고르게 준다 }
    if not AWordWrap and (LTextW > LInner.Width - 2 * TEXT_RECT_PAD) then
      AD2D.DrawTextRect(Rect(ARect.Left, LInner.Top, ARect.Right, LInner.Bottom), ACaption, taCenter, AFg, 1.0, 0)
    else
      AD2D.DrawTextRect(LInner, ACaption, taCenter, AFg, 1.0, 4, not AWordWrap);
    Exit;
  end;

  { ipLeft / ipRight — 수평 그룹 중앙 }
  var LIconExtent := IfThen(LIcon <> nil, AIconSize + IfThen(LHasText, AGap, 0), 0);

  { 줄바꿈: 글자는 아이콘 옆에 남는 폭까지만 차지하고, 넘치면 그 폭 안에서 줄을 바꾼다 }
  if AWordWrap and LHasText then
  begin
    LTextW := Min(LTextW, Max(0, LInner.Width - LIconExtent));
  end;

  var LGroupW := LIconExtent + LTextW;

  { 넘치면 말줄임보다 먼저 여백과 그림 옆 사이를 줄인다. 글자는 넉넉할 때 제 사각의 안쪽 여백만큼 오른쪽에 놓이므로, 그
    여백을 그림이 왼쪽이면 사이에, 오른쪽이면 왼쪽 여백에 넣어 센다. }
  if (LIcon <> nil) and LHasText and not AWordWrap and (LGroupW > LInner.Width) then
  begin
    var LLeftPad := APad.Left + IfThen(AIconPos = ipRight, TEXT_RECT_PAD, 0);
    var LGapPad := Max(0, AGap + IfThen(AIconPos = ipRight, -TEXT_RECT_PAD, TEXT_RECT_PAD));
    var LRightPad := Max(0, APad.Right - IfThen(AIconPos = ipRight, 0, TEXT_RECT_PAD));
    GiveUpPadding(LLeftPad + AIconSize + LGapPad + LTextW + LRightPad - ARect.Width, LLeftPad, LGapPad, LRightPad);
    var LIconTop := LInner.Top + (LInner.Height - AIconSize) div 2;
    if AIconPos = ipRight then
    begin
      var LIconLeft := ARect.Right - LRightPad - AIconSize;
      AD2D.DrawTextRect(Rect(ARect.Left + LLeftPad, LInner.Top, LIconLeft - LGapPad, LInner.Bottom), ACaption, taLeftJustify,
        AFg, 1.0, 0);
      LIcon.DrawState(AD2D, LIconLeft, LIconTop, AIconSize, AFg, AEnabled);
    end
    else
    begin
      LIcon.DrawState(AD2D, ARect.Left + LLeftPad, LIconTop, AIconSize, AFg, AEnabled);
      AD2D.DrawTextRect(Rect(ARect.Left + LLeftPad + AIconSize + LGapPad, LInner.Top, ARect.Right - LRightPad, LInner.Bottom),
        ACaption, taLeftJustify, AFg, 1.0, 0);
    end;
    Exit;
  end;

  var LStartX := LInner.Left + (LInner.Width - LGroupW) div 2;
  if LStartX < LInner.Left then
  begin
    LStartX := LInner.Left;
  end;

  var LIY := LInner.Top + (LInner.Height - AIconSize) div 2;

  { 주의: <b>글자 사각은 <c>DrawTextRect</c> 의 안쪽 여백만큼 넓혀 준다</b>.
    <c>DrawTextRect</c> 는 기본으로 사각의 좌우를 <c>APadding</c>(4px)씩 깎는데, 위의 시작 X·남은 폭은 <b>그 여백 없이</b> 잰
    글자 폭으로 구한다. 넓혀 주지 않으면 글자 영역이 8px 모자라 — 잰 폭 그대로 맞춘 버튼(<c>PreferredWidth</c>)에서 말줄임이 난다.
    주의: 글자가 놓이는 자리는 그대로다(왼쪽 가장자리 + 여백) — 늘어나는 것은 <b>오른쪽 끝</b>뿐이다. }
  if AIconPos = ipRight then
  begin
    if LHasText then
    begin
      AD2D.DrawTextRect(Rect(LStartX, LInner.Top, LStartX + LTextW + TEXT_RECT_PAD * 2, LInner.Bottom),
        ACaption, taLeftJustify, AFg, 1.0, 4, not AWordWrap);
    end;

    if LIcon <> nil then
    begin
      LIcon.DrawState(AD2D, LStartX + LTextW + IfThen(LHasText, AGap, 0), LIY, AIconSize, AFg, AEnabled);
    end;
  end
  else
  begin
    var LX := LStartX;
    if LIcon <> nil then
    begin
      LIcon.DrawState(AD2D, LX, LIY, AIconSize, AFg, AEnabled);
      LX := LX + AIconSize + IfThen(LHasText, AGap, 0);
    end;

    if LHasText then
    begin
      { 줄바꿈이면 오른쪽 끝을 안쪽에 둔다 — 넓힌 사각에서는 버튼 밖에서 줄이 바뀐다 }
      AD2D.DrawTextRect(Rect(LX, LInner.Top, if AWordWrap then Min(LInner.Right + TEXT_RECT_PAD, LX + LTextW + TEXT_RECT_PAD * 2)
        else LInner.Right + TEXT_RECT_PAD * 2, LInner.Bottom),
        ACaption, taLeftJustify, AFg, 1.0, 4, not AWordWrap);
    end;
  end;
end;

{ 꺾쇠 글리프 규격 — 두 진입점(ARect 판/중심 좌표 판)이 같은 값을 쓴다. }
const
  CChevronSz = 14;    // 96DPI 논리 px
  CChevronPad = 6;    // ARect 우측 여백(96DPI 논리 px)

procedure DrawDropChevronAt(AD2D: TD2DCanvas; ACX, ACY: Integer; AColor: TColor; ACurrentPPI: Integer);
begin
  var LIcon := SvgIcons.Get('chevron-down');
  if LIcon = nil then
  begin
    Exit;
  end;

  var LSz := MulDiv(CChevronSz, ACurrentPPI, 96);
  LIcon.Draw(AD2D, ACX - LSz div 2, ACY - LSz div 2, LSz, AColor);
end;

procedure DrawDropChevron(AD2D: TD2DCanvas; const ARect: TRect; AColor: TColor; ACurrentPPI: Integer);
begin
  var LSz := MulDiv(CChevronSz, ACurrentPPI, 96);
  var LPad := MulDiv(CChevronPad, ACurrentPPI, 96);

  { 우측 여백만큼 띄운 자리의 중심 — 배치만 정하고 렌더는 중심 좌표 판에 위임한다. }
  DrawDropChevronAt(AD2D, ARect.Right - LPad - LSz div 2,
    ARect.Top + ARect.Height div 2, AColor, ACurrentPPI);
end;

end.
