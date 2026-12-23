/// <summary>
///   체크박스·라디오·펼치기 토글 <b>글리프의 단일 출처(SSOT)</b>.
/// </summary>
/// <remarks>
///   지금까지 같은 개념의 글리프를 컨트롤마다 따로 그려서 모양이 서로 달랐다 —
///   <c>TCheckBox</c> 는 외곽선 + accent 체크, 목록의 체크 상자는 채운 박스 + 흰 체크,
///   그리드는 또 다른 모양이었다(리뷰 359: "공통사항이고 여러 곳에서 쓰니 공통화해야 함").
///   여기서 한 번만 그리고 모든 컨트롤이 이것을 호출한다.
///
///   <para><b>체크마크는 선이 아니라 폴리곤</b>이다. 두 개의 <c>DrawLine</c> 으로 그리면 이음매가
///   마이터 처리되지 않아 굵기가 들쭉날쭉해 보인다(리뷰 108: "선의 굵기가 일정하지 않음").
///   폴리곤으로 채우면 어느 크기·DPI 에서도 두께가 균일하다.</para>
///
///   <para><b>펼치기 토글은 전역 정책 + 개별 오버라이드</b>다(리뷰 19-20). 기본은 원형 chevron
///   이고, <see cref="TGlyphs.DefaultExpandGlyph"/> 를 바꾸면 이 헬퍼를 쓰는 모든 컨트롤이
///   한 번에 바뀐다. 컨트롤이 자기 값을 지정하면 그쪽이 이긴다.</para>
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
  /// <summary>체크박스의 세 가지 상태.</summary>
  TCheckGlyphState = (
    cgsUnchecked,
    cgsChecked,
    /// <summary>부분 선택(자식 일부만 체크) — 가운데 가로 막대로 표시한다.</summary>
    cgsIndeterminate
  );

  /// <summary>펼치기/접기 토글의 모양.</summary>
  TExpandGlyphKind = (
    /// <summary>전역 설정(<see cref="TGlyphs.DefaultExpandGlyph"/>)을 따른다. 컨트롤 기본값.</summary>
    egkDefault,
    /// <summary>원 안에 chevron(&gt; / v).</summary>
    egkCircleChevron,
    /// <summary>모서리가 살짝 둥근 사각 안에 + / − (전통적 트리 스타일).</summary>
    egkRoundRectSign,
    /// <summary>테두리도 배경도 없이 chevron 만(&gt; / v) — 윈도우 탐색기의 트리와 같다.</summary>
    /// <remarks>주의: <c>egkCircleChevron</c> 과 그림은 같고 <b>둘레가 없다</b>. 둘레가 빠진 만큼
    ///   글리프를 키워야 같은 크기로 읽힌다 — 그 보정은 <c>DrawExpand</c> 안에 있다.</remarks>
    egkChevron,
    /// <summary>아무것도 그리지 않는다 — 계층을 <b>들여쓰기만으로</b> 보이는 목록.</summary>
    /// <remarks>
    ///   주의: <b>노드가 「펼칠 수 없게」되는 것이 아니다</b> — 표시만 없다. 접기/펴기는 키보드와
    ///   더블클릭으로 여전히 되고, 접근성에도 「펼칠 수 있음」으로 그대로 나간다.
    ///   <para>문서 목차·분류 목록처럼 <b>항상 펼쳐 두는</b> 트리에서 쓴다. 그런 곳의 토글은
    ///   누를 일이 없는데 자리를 차지하고, 글자를 오른쪽으로 밀어 목록의 왼쪽 끝을 흐린다.</para>
    /// </remarks>
    egkNone
  );

  /// <summary>공용 글리프 렌더러. 인스턴스를 만들지 않는다.</summary>
  TGlyphs = class
  strict private
    class var FDefaultExpandGlyph: TExpandGlyphKind;

    class function ResolveExpandKind(AKind: TExpandGlyphKind): TExpandGlyphKind; static;
    class function ScaleW(AValue: Single; APPI: Integer): Single; static;
  public
    /// <summary>
    ///   체크박스 글리프(박스 + 체크/부분표시)를 그린다. 사각형 안에 정사각으로 맞춘다.
    /// </summary>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="ARect">글리프를 놓을 영역. 짧은 변에 맞춰 정사각으로 축소한다.</param>
    /// <param name="AState">체크 상태.</param>
    /// <param name="AHot">마우스 호버 여부.</param>
    /// <param name="AEnabled">활성 여부. False 면 흐리게 그린다.</param>
    /// <param name="APPI">현재 DPI.</param>
    class procedure DrawCheckBox(AD2D: TD2DCanvas; const ARect: TRect;
      AState: TCheckGlyphState; AHot, AEnabled: Boolean; APPI: Integer); static;

    /// <summary>라디오 글리프(원 + 가운데 점)를 그린다.</summary>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="ARect">글리프를 놓을 영역. 짧은 변에 맞춰 정원으로 축소한다.</param>
    /// <param name="AChecked">선택 여부.</param>
    /// <param name="AHot">마우스 호버 여부.</param>
    /// <param name="AEnabled">활성 여부.</param>
    /// <param name="APPI">현재 DPI.</param>
    class procedure DrawRadio(AD2D: TD2DCanvas; const ARect: TRect;
      AChecked, AHot, AEnabled: Boolean; APPI: Integer); static;

    /// <summary>켜고 끄는 <b>스위치</b> 글리프(둥근 트랙 + 흰 썸)를 그린다.</summary>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="ARect">글리프 영역. 트랙이 이 사각을 꽉 채운다.</param>
    /// <param name="AChecked">켜짐이면 True — 썸이 오른쪽, 트랙이 강조색.</param>
    /// <param name="AHot">마우스 호버 여부.</param>
    /// <param name="AEnabled">활성 여부.</param>
    /// <param name="APPI">현재 DPI.</param>
    /// <remarks>
    ///   주의: 색은 <c>TSwitch</c> 의 기본값과 같다(꺼짐 border.strong · 켜짐 accent · 썸 text.inverse ·
    ///   호버는 흰색 쪽으로 14%) — 목록 안의 스위치와 단독 스위치가 다른 물건처럼 보이면 안 된다.
    ///   애니메이션은 없다(목록 행마다 진행률을 둘 이유가 없다).
    /// </remarks>
    class procedure DrawSwitch(AD2D: TD2DCanvas; const ARect: TRect;
      AChecked, AHot, AEnabled: Boolean; APPI: Integer); static;

    /// <summary>펼치기/접기 토글을 그린다.</summary>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="ARect">글리프 영역.</param>
    /// <param name="AExpanded">펼쳐진 상태면 True.</param>
    /// <param name="AHot">마우스 호버 여부.</param>
    /// <param name="APPI">현재 DPI.</param>
    /// <param name="AKind">모양. egkDefault(기본)면 전역 설정을 따른다.</param>
    /// <param name="AColor">글리프 색. clDefault 면 테마 'toggle.fg'.</param>
    class procedure DrawExpand(AD2D: TD2DCanvas; const ARect: TRect;
      AExpanded, AHot: Boolean; APPI: Integer;
      AKind: TExpandGlyphKind = egkDefault; AColor: TColor = clDefault); static;


    /// <summary>슬라이더·바가 값을 가리키는 <b>삼각 마커</b>를 그린다.</summary>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="ARect">마커를 놓을 영역. 이 안에 꽉 차게 그린다.</param>
    /// <param name="ADirection">뾰족한 쪽. 0=왼쪽, 1=위, 2=오른쪽, 3=아래.</param>
    /// <param name="AColor">마커 색.</param>
    /// <remarks>
    ///   주의: 컨트롤마다 삼각형을 직접 그리면 크기·비율이 조금씩 달라진다 — 값을 가리키는
    ///   표시는 어느 컨트롤에서든 같아 보여야 하므로 여기서 한 번에 그린다.
    /// </remarks>
    class procedure DrawMarker(AD2D: TD2DCanvas; const ARect: TRect;
      ADirection: Integer; AColor: TColor); static;

    /// <summary>
    ///   펼치기/접기 토글의 <b>전역 기본 모양</b>. 개별 컨트롤이 egkDefault 를 쓰는 한
    ///   이 값을 바꾸면 앱 전체가 한 번에 바뀐다. 기본 <c>egkCircleChevron</c>.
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
