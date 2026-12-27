/// <summary>
///   버튼 콘텐츠(아이콘+텍스트+설명) 레이아웃·렌더 공용 엔진. DPI 스케일은 호출부 책임.
///   DrawSegmentContent / BarSegmentColors 는 툴바·상태바 세그먼트 렌더용 공통 프리미티브.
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

/// <summary>캡션이 AExcess 픽셀만큼 모자랄 때 여백 셋(왼쪽·그림 옆·오른쪽)에서 그만큼을 고르게 덜어 냅니다. 다 덜어도
///   모자라면 셋 모두 0 이고, 그때에야 캡션이 말줄임됩니다. AExcess 가 0 이하이면 그대로입니다.</summary>
procedure GiveUpPadding(AExcess: Integer; var ALeft, AGap, ARight: Integer);

/// <summary>버튼 콘텐츠를 ARect 안에 Display/IconPosition 규칙으로 배치·렌더합니다.
///   AIconSize/AGap/APad 는 호출부가 DPI 스케일해 전달한 픽셀값입니다.</summary>
/// <param name="AEnabled">False 이면 색 아이콘(풀 SVG)을 옅게 그립니다(<c>TSvgIcon.DrawState</c>). 글자·단색 아이콘의
///   비활성 색은 지금처럼 AFg 로 넘깁니다.</param>
/// <remarks>AWordWrap 이 True 면 캡션이 글자 자리의 폭을 넘을 때 줄을 바꿉니다(델파이 <c>TButton.WordWrap</c>). 설명이 붙는 표시(bdIconTextDesc)에는 쓰이지 않습니다.</remarks>
procedure DrawButtonContent(AD2D: TD2DCanvas; const ARect: TRect;
  ADisplay: TButtonDisplay; AIconPos: TIconPosition;
  const AIconName, ACaption, ADescription: string;
  AIconSize, AGap: Integer; const APad: TRect; AFg, ADescFg: TColor;
  const AFontName: string; AFontSize: Integer; AIcon: TSvgIcon = nil; ABold: Boolean = False;
  AWordWrap: Boolean = False; AEnabled: Boolean = True);

/// <summary>
///   <see cref="DrawButtonContent"/> 가 잘리지 않고 그리는 데 필요한 <b>최소 폭</b>을 잽니다.
/// </summary>
/// <param name="AD2D">글자를 잴 캔버스. nil 이면 0 을 돌려줍니다.</param>
/// <param name="ADisplay">아이콘/텍스트 표시 조합.</param>
/// <param name="AIconName">아이콘 이름(빈 문자열이면 아이콘 없음).</param>
/// <param name="ACaption">버튼 글자(액셀러레이터 <c>&amp;</c> 를 뗀 표시용 문자열).</param>
/// <param name="AIconSize">아이콘 크기(px, 호출부가 DPI 스케일).</param>
/// <param name="AGap">아이콘과 글자 사이 간격(px).</param>
/// <param name="APad">안쪽 여백(px).</param>
/// <param name="AFontName">글꼴 이름.</param>
/// <param name="AFontSize">글꼴 크기(pt).</param>
/// <returns>필요한 최소 폭(px).</returns>
/// <remarks>
///   주의: 그리는 쪽과 재는 쪽이 <b>같은 규칙</b>을 써야 한다. 호출부가 여백·아이콘 크기를 따로
///   더해 폭을 잡으면 그 수치가 렌더러와 어긋나는 순간 글자가 말줄임으로 잘린다 —
///   TaskDialog 의 "자세히" 버튼이 실제로 그렇게 잘려 있었다.
/// </remarks>
function MeasureButtonContentWidth(AD2D: TD2DCanvas;
  ADisplay: TButtonDisplay; const AIconName, ACaption: string;
  AIconSize, AGap: Integer; const APad: TRect;
  const AFontName: string; AFontSize: Integer; ABold: Boolean = False): Integer;

/// <summary>드롭다운 ▼ 표시를 통일된 형태(chevron-down SVG)로 ARect 우측에 그립니다.
///   AIconSize/패딩은 96DPI 논리값을 ACurrentPPI 로 스케일합니다.</summary>
procedure DrawDropChevron(AD2D: TD2DCanvas; const ARect: TRect; AColor: TColor; ACurrentPPI: Integer);

/// <summary>
///   드롭다운 꺾쇠를 <b>중심 좌표</b>에 그립니다. 버튼 칸을 이미 계산해 둔 컨트롤용입니다.
/// </summary>
/// <remarks>
///   주의: ARect 판(<see cref="DrawDropChevron"/>)은 "사각형 우측에 붙여" 놓는 배치까지 정해 준다.
///   콤보박스·에디트처럼 버튼 칸 중심이 이미 정해진 쪽은 이 함수를 쓴다 — <c>FillTriangle</c> 로
///   삼각형을 직접 찍으면 꺾쇠와 <b>모양이 달라진다</b>.
/// </remarks>
/// <param name="AD2D">캔버스.</param>
/// <param name="ACX">중심 X.</param>
/// <param name="ACY">중심 Y.</param>
/// <param name="AColor">글리프 색.</param>
/// <param name="ACurrentPPI">현재 DPI.</param>
procedure DrawDropChevronAt(AD2D: TD2DCanvas; ACX, ACY: Integer; AColor: TColor; ACurrentPPI: Integer);


/// <summary>툴바·상태바 세그먼트 아이콘+텍스트 레이아웃 렌더 프리미티브.
///   ARect 내부에 ADisplay 형태(아이콘/텍스트/아이콘+텍스트)로 배치·렌더합니다.
///   AIconSize 는 96DPI 기준 논리값이며 ACurrentPPI 로 스케일됩니다.
///   AAlign 은 텍스트(및 수평 그룹) 정렬에 사용됩니다.</summary>
/// <param name="AD2D">렌더링에 사용할 D2D 캔버스</param>
/// <param name="ARect">콘텐츠를 배치할 영역</param>
/// <param name="ACaption">표시할 캡션. bdIcon 또는 빈 문자열이면 무시됩니다.</param>
/// <param name="AIconName">SVG 아이콘 이름. bdText 또는 빈 문자열이면 무시됩니다.</param>
/// <param name="ADisplay">표시 형태 (bdIcon/bdText/bdIconText). bdIconTextDesc는 미지원.</param>
/// <param name="AIconSize">아이콘 크기(96DPI 기준 논리 px). 내부에서 ACurrentPPI로 스케일됩니다.</param>
/// <param name="AFg">아이콘·텍스트 전경색</param>
/// <param name="ACurrentPPI">현재 DPI. 아이콘·갭을 스케일하는 데 사용됩니다.</param>
/// <param name="AAlign">텍스트 및 그룹 수평 정렬</param>
/// <param name="AEnabled">False 이면 색 아이콘(풀 SVG)을 옅게 그립니다(<c>TSvgIcon.DrawState</c>)</param>
/// <param name="AIcon">그릴 아이콘(이미지 리스트의 그림 등). 있으면 AIconName 대신 그립니다</param>
/// <param name="AGap">아이콘과 글자 사이(96DPI 논리 px). 음수면 기본 간격</param>
/// <param name="ATight">True 면 글자가 넘칠 때 말줄임보다 먼저 글자 둘레의 여백과 아이콘과의 사이를 0 까지 줄인다(단추)</param>
procedure DrawSegmentContent(AD2D: TD2DCanvas; const ARect: TRect;
  const ACaption, AIconName: string;
  ADisplay: TButtonDisplay; AIconSize: Integer;
  AFg: TColor; ACurrentPPI: Integer; AAlign: TAlignment; AEnabled: Boolean = True;
  AIcon: TSvgIcon = nil; AGap: Integer = -1; ATight: Boolean = False);

/// <summary>바 아이템 상태 집합(TBarItemStates)을 테마 토큰 색으로 변환합니다.
///   우선순위: Disabled > Pressed > Checked > Hot > 기본.
///   ABg = clNone 은 배경을 렌더하지 않음을 의미합니다.</summary>
/// <param name="AState">바 아이템 런타임 상태 집합</param>
/// <param name="ABg">출력: 배경색 (clNone = 투명/미렌더)</param>
/// <param name="AFg">출력: 전경(텍스트·아이콘)색</param>
/// <param name="ABgOpacity">출력: 배경 알파 (0.0~1.0)</param>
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
