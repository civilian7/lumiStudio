/// <summary>
///   그룹 제목(캡션) 표시의 <b>단일 출처</b>. 그룹 상자 계열(<c>TGroupBox</c>·
///   <c>TRadioGroup</c> 등)이 제목 띠를 같은 규칙으로 그리도록 렌더 로직을 모은다 —
///   테두리/카드형 헤더, 캡션 사용 여부, 캡션의 위치(왼쪽·가운데·오른쪽).
///
///   주의: 스크롤바(<c>Vcl.ScrollBarRenderer</c>)·체크 글리프(<c>Vcl.Glyphs</c>)·탭 스타일
///   (<c>Vcl.TabStyleRenderer</c>)과 같은 패턴이다 — 렌더는 여기 한 곳에만 두고 컨트롤은
///   파라미터만 넘긴다. 한 곳을 고치면 소비 컨트롤 전체가 함께 바뀐다.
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
  /// <summary>그룹 제목 표시 방식.</summary>
  TGroupTitleStyle = (
    /// <summary>전통적 그룹 상자 — 캡션이 상단 테두리 위에 얹혀 선을 끊는다(기존 동작).</summary>
    gtsEmbedded,
    /// <summary>카드형 — 상단에 배경 띠를 깔고 그 위에 캡션을 얹는다. 테두리는 띠 아래 구분선.</summary>
    gtsHeaderBar,
    /// <summary>배경·선 없이 캡션 텍스트만. 테두리는 컨트롤 전체를 감싼다.</summary>
    gtsPlain,
    /// <summary>캡션을 표시하지 않는다. 테두리만 컨트롤 전체를 감싼다.</summary>
    gtsNone,
    /// <summary>구분선형 — 캡션 옆으로 가는 선 하나(<c>TDivider</c> 와 같은 모양). <b>사각 테두리는 그리지 않는다.</b>
    ///   입력칸처럼 제 테두리를 가진 자식을 묶을 때 선이 두 겹으로 보이지 않고, 여러 그룹을 세로로 쌓아도
    ///   자식의 열이 그룹을 가로질러 맞는다(그룹박스는 컨테이너 구실만 한다).</summary>
    gtsDivider
  );

  /// <summary><see cref="TGroupTitleStyle"/> ↔ 문자열 변환 헬퍼.</summary>
  TGroupTitleStyleHelper = record helper for TGroupTitleStyle
    /// <summary>enum 을 소문자 식별자로 변환한다(예: gtsHeaderBar → 'headerbar').</summary>
    function ToString: string;
  end;

  /// <summary>
  ///   제목 띠 한 번을 그리는 데 필요한 값 묶음. 색은 <b>이미 해석된</b> 값을 받는다
  ///   (테마·스타일시트 캐스케이드는 소비 컨트롤의 책임).
  /// </summary>
  TGroupTitleParams = record
    /// <summary>표시할 캡션. 빈 문자열이면 아무 것도 그리지 않는다.</summary>
    Text: string;
    /// <summary>표시 방식.</summary>
    Style: TGroupTitleStyle;
    /// <summary>캡션 가로 정렬(왼쪽/가운데/오른쪽).</summary>
    Alignment: TAlignment;
    /// <summary>캡션 글자색.</summary>
    TextColor: TColor;
    /// <summary>
    ///   <c>gtsEmbedded</c> 에서 테두리 선을 끊을 때 칠할 색(= 컨트롤 배경색),
    ///   <c>gtsHeaderBar</c> 에서는 띠 배경색.
    /// </summary>
    BgColor: TColor;
    /// <summary>테두리·구분선 색.</summary>
    BorderColor: TColor;
    /// <summary>캡션 글꼴 이름.</summary>
    FontName: string;
    /// <summary>캡션 글꼴 크기(pt).</summary>
    FontSize: Integer;
    /// <summary>캡션을 굵게 그릴지 여부.</summary>
    Bold: Boolean;
    /// <summary>현재 DPI(96=100%). 내부 논리 상수 스케일에 쓴다.</summary>
    PPI: Integer;
    /// <summary>
    ///   제목 띠 높이(device px). <b>0 이면 글꼴에서 자동 계산</b>(기존 동작).
    ///   <c>gtsHeaderBar</c> 처럼 띠 높이를 직접 정하고 싶을 때만 채운다.
    /// </summary>
    BandHeightPx: Integer;
  end;

  /// <summary>그룹 제목 띠 렌더러(무상태 — 클래스 메서드만).</summary>
  TGroupTitleRenderer = record
  public
    /// <summary>
    ///   제목 띠가 차지하는 높이(px). <c>gtsNone</c> 이거나 캡션이 비었으면 0.
    /// </summary>
    /// <param name="AD2D">글꼴 메트릭 조회용 캔버스. nil 이면 논리 기본값으로 추정한다.</param>
    /// <param name="AParams">제목 파라미터.</param>
    /// <returns>띠 높이(px, 현재 DPI 기준).</returns>
    class function BandHeight(AD2D: TD2DCanvas; const AParams: TGroupTitleParams): Integer; static;

    /// <summary>
    ///   사각 테두리가 놓일 자리. <c>gtsEmbedded</c> 는 띠 중앙부터, 나머지는 0 부터 시작한다.
    ///   <c>gtsDivider</c> 는 테두리가 없으므로 <b>빈 사각</b>을 돌려준다.
    /// </summary>
    /// <remarks>테두리를 <b>서술자(<c>TBorder</c>)대로</b> 그리는 컨트롤(<c>TGroupBox</c>)은
    ///   이 자리만 받아 <c>StyleDrawBorder</c> 로 그린다 — 파선·둥근 모서리가 다른 컨트롤과 같은 규칙이 된다.
    ///   <see cref="PaintFrame"/> 은 이 자리에 1px 실선을 긋는 기본 판이다.</remarks>
    class function FrameRect(AD2D: TD2DCanvas; const ABounds: TRect; const AParams: TGroupTitleParams): TRect; static;

    /// <summary>
    ///   컨트롤 전체 테두리를 그린다. 방식에 따라 시작 y 가 달라진다 —
    ///   <c>gtsEmbedded</c> 는 띠 중앙에서, 나머지는 0 에서 시작한다. <c>gtsDivider</c> 는 그리지 않는다.
    /// </summary>
    /// <param name="AD2D">렌더 캔버스.</param>
    /// <param name="ABounds">컨트롤 클라이언트 사각.</param>
    /// <param name="AParams">제목 파라미터.</param>
    /// <param name="ABorderWidth">테두리 두께(px, DPI 스케일 완료).</param>
    class procedure PaintFrame(AD2D: TD2DCanvas; const ABounds: TRect;
      const AParams: TGroupTitleParams; ABorderWidth: Single); static;

    /// <summary>
    ///   제목 띠(배경 + 캡션)를 그린다. <see cref="PaintFrame"/> 뒤에 호출해야
    ///   <c>gtsEmbedded</c> 의 "선 끊기"가 테두리 위에 얹힌다.
    /// </summary>
    /// <param name="AD2D">렌더 캔버스.</param>
    /// <param name="ABounds">컨트롤 클라이언트 사각.</param>
    /// <param name="AParams">제목 파라미터.</param>
    class procedure PaintTitle(AD2D: TD2DCanvas; const ABounds: TRect;
      const AParams: TGroupTitleParams); static;
  end;

const
  /// <summary>캡션 좌우 안쪽 여백(96DPI 논리 px) — 정렬이 왼쪽/오른쪽일 때 가장자리와의 간격.</summary>
  SC_GROUP_TITLE_PAD = 10;
  /// <summary>캡션 배경이 테두리 선을 끊을 때 텍스트 좌우로 더 칠하는 여유(96DPI 논리 px).</summary>
  SC_GROUP_TITLE_GAP = 4;
  /// <summary>글꼴 메트릭을 못 구할 때 쓰는 띠 높이 기본값(96DPI 논리 px).</summary>
  SC_GROUP_TITLE_H = 18;
  /// <summary><c>gtsDivider</c> 의 선 굵기(96DPI 논리 px). 점선이라 1px 은 안 보이고 3px 은 무겁다.</summary>
  SC_GROUP_DIVIDER_WIDTH = 2;
  /// <summary><c>gtsDivider</c> 의 선 불투명도 — 입력칸 테두리보다 흐리게.</summary>
  SC_GROUP_DIVIDER_ALPHA = 0.35;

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
    Result := MulDiv(SC_GROUP_TITLE_H, AParams.PPI, 96);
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
  AD2D.DrawRoundRectOutline(LRect, SCControlRadius(-1, AParams.PPI), AParams.BorderColor, 1.0, ABorderWidth);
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
  var LPad := MulDiv(SC_GROUP_TITLE_PAD, AParams.PPI, 96);
  var LGap := MulDiv(SC_GROUP_TITLE_GAP, AParams.PPI, 96);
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
        var LWidth := MulDiv(SC_GROUP_DIVIDER_WIDTH, AParams.PPI, 96);
        var LStroke := SCDashStroke([1, 1.5]);
        LStroke.StartCap := csRound;
        LStroke.EndCap := csRound;
        if LX - LGap > LLeft then
        begin
          AD2D.DrawLineEx(LLeft, LY, LX - LGap, LY, AParams.BorderColor, LStroke, SC_GROUP_DIVIDER_ALPHA, LWidth);
        end;

        if LX + LTextW + LGap < LRight then
        begin
          AD2D.DrawLineEx(LX + LTextW + LGap, LY, LRight, LY, AParams.BorderColor, LStroke,
            SC_GROUP_DIVIDER_ALPHA, LWidth);
        end;
      end;
  end;

  { 텍스트 — 띠 수직 중앙. DrawTextRect 대신 좌표 지정으로 그려 정렬 계산을 한 곳(LX)에 모은다. }
  var LTextH := AD2D.TextHeight('Ag');
  AD2D.DrawText(AParams.Text, LX, ABounds.Top + (LBandH - LTextH) div 2, AParams.TextColor);
end;

{$ENDREGION}

end.
