/// <summary>
///   슬라이더 장식(제목·현재값·스핀 버튼·눈금) 공용 레이아웃·렌더러.
///   <c>TSlider</c> 와 <c>TRangeSlider</c> 가 <b>같은 코드</b>를 거쳐 같은 어휘를 쓴다.
/// </summary>
/// <remarks>
///   주의: 두 컨트롤이 각자 구현하면 프로퍼티 이름과 여백이 갈라진다 — 실제로 눈금은
///   <c>TRangeSlider</c> 에만 있었고 <c>TSlider</c> 에는 없었다. 레이아웃 계산을 한 곳에
///   모아 두면 렌더와 히트테스트가 같은 사각형을 보게 되는 이점도 같이 따라온다
///   (<see cref="TGroupTitleRenderer"/> 와 같은 판단).
/// </remarks>
unit Vcl.SliderDecor;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  System.Classes,
  Vcl.Direct2D,
  Vcl.BalloonTip,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>제목을 어디에 둘지.</summary>
  TSliderCaptionPos = (
    /// 제목 없음.
    scpNone,
    /// 트랙 위쪽 줄.
    scpTop,
    /// 트랙 왼쪽.
    scpLeft
  );

  /// <summary>
  ///   슬라이더 배치 방향. <c>TSlider</c>·<c>TRangeSlider</c> 가 공유하는 어휘다
  ///   (두 컨트롤이 같은 이름으로 같은 타입을 쓰게 하려면 공용 유닛에 하나만 있어야 한다).
  /// </summary>
  TSliderOrientation = (
    sldHorizontal,
    sldVertical
  );

  /// <summary>
  ///   트랙 양 끝(가로면 좌/우, 세로면 상/하)에 표시할 라벨 종류.
  /// </summary>
  TSliderLabelMode = (
    /// 라벨 없음(기본) — 기존 화면과 동일하다.
    slmNone,
    /// 양 끝에 최소·최대값을 고정 표시한다(가로: 왼쪽=최소·오른쪽=최대, 세로: 위=최대·아래=최소).
    slmMinMax,
    /// 트랙 끝(가로 오른쪽·세로 아래)에 현재 선택된 값을 표시한다.
    slmValue
  );

  /// <summary>현재값을 어디에 보일지.</summary>
  /// <remarks>
  ///   주의: <b>고정 칸은 눈이 건너뛰어야 한다.</b> 트랙 끝에 값을 두면 썸을 보다가 라벨로
  ///   시선을 옮겨야 하고, 슬라이더가 여럿이면 어느 값이 어느 것인지 한 번 더 짚어야 한다.
  ///   <c>svpThumb</c> 는 값을 <b>썸 아래에 붙여</b> 함께 움직이므로 그 이동이 없다.
  /// </remarks>
  TSliderValuePos = (
    /// <summary>트랙 오른쪽(세로면 아래) 고정 칸 — 기존 모습.</summary>
    svpRight,
    /// <summary>썸 아래 말풍선. 꼬리가 썸을 가리키고 값과 함께 움직인다.</summary>
    svpThumb,
    /// <summary>같은 말풍선인데 <b>끄는 동안에만</b> 뜬다.</summary>
    /// <remarks>
    ///   주의: <b>평소에는 자리를 한 줄도 쓰지 않는다.</b> <c>svpThumb</c> 는 늘 떠 있어
    ///   눈금 값 줄과 자리를 다투는데(그래서 <c>Compact</c> 니 겹치기니 하는 손질이
    ///   붙었다), 정작 <b>정확한 숫자가 궁금한 때는 값을 바꾸는 동안</b>이다.
    ///   끌기가 끝나면 사라지므로 촘촘한 설정 창에서도 눈금과 다투지 않는다.
    ///   주의: <b>키보드·휠로 바꿀 때는 뜨지 않는다</b> — 「끄는 동안」이라는 이름 그대로다.
    ///     그쪽까지 필요하면 <c>svpRight</c> 를 함께 쓰는 편이 낫다.
    /// </remarks>
    svpDrag
  );

  /// <summary>끌기 값 말풍선의 <b>꼭지점이 향하는 쪽</b>.</summary>
  /// <remarks>
  ///   주의: 상자는 꼭지점의 <b>반대편</b>에 붙는다 — 꼭지가 위를 가리키면 상자가 아래에 뜬다.
  ///   주의: <c>vtdAuto</c> 는 화면 아래쪽 여유를 보고 고른다. 화면 맨 아래 줄의 슬라이더는
  ///     아래에 상자를 둘 자리가 없으므로 위로 뒤집힌다.
  /// </remarks>
  TValueTipDir = (
    /// <summary>꼭지점이 <b>위</b>를 가리키고 상자는 아래에 뜬다(기본).</summary>
    vtdUp,
    /// <summary>꼭지점이 <b>아래</b>를 가리키고 상자는 위에 뜬다.</summary>
    vtdDown,
    /// <summary>자리를 보고 고른다.</summary>
    vtdAuto
  );

  /// <summary>장식 렌더에 필요한 입력값 묶음.</summary>
  TSliderDecorParams = record
    /// <summary>제목 텍스트.</summary>
    Caption: string;
    /// <summary>제목 위치.</summary>
    CaptionPos: TSliderCaptionPos;
    /// <summary>현재값을 표시할지.</summary>
    ShowValue: Boolean;
    /// <summary>현재값을 어디에 둘지(기본 <c>svpRight</c> = 기존 모습).</summary>
    ValuePos: TSliderValuePos;
    /// <summary>말풍선 배경색(<c>svpThumb</c> 전용).</summary>
    ValueBg: TColor;
    /// <summary>말풍선 테두리색(<c>svpThumb</c> 전용).</summary>
    ValueBorder: TColor;
    /// <summary>말풍선 글자색(<c>svpThumb</c> 전용). <c>TextColor</c> 와 따로 둔다 — 배경이 다르다.</summary>
    ValueFg: TColor;
    /// <summary>표시할 현재값 문자열(호출측이 서식을 적용해 넘긴다).</summary>
    ValueText: string;
    /// <summary>트랙 양 끝에 표시할 라벨 종류(없음/최소·최대/현재값).</summary>
    LabelMode: TSliderLabelMode;
    /// <summary>−/+ 버튼을 트랙 양옆에 둘지.</summary>
    ShowSpinButtons: Boolean;
    /// <summary>−/+ 버튼 가운데 <b>마우스가 올라간</b> 것: -1 없음 · 0 = −(내림) · 1 = +(올림).</summary>
    /// <remarks>
    ///   주의: <b>눌리는데 아무 반응이 없으면 「안 눌린 줄」 안다</b>.
    ///   −/+ 를 <b>글리프만</b> 그리면 눌러도 화면이 미동도 하지 않는다 —
    ///   값은 바뀌는데 <b>누른 것을 확인할 길이 없어</b> 사용자가 한 번 더 누른다.
    /// </remarks>
    SpinHot: Integer;
    /// <summary>−/+ 버튼 가운데 <b>지금 눌려 있는</b> 것: -1 없음 · 0 = − · 1 = +.</summary>
    SpinPressed: Integer;
    /// <summary>눈금 표시 여부.</summary>
    ShowTicks: Boolean;
    /// <summary>눈금 값 라벨 표시 여부.</summary>
    ShowTickLabels: Boolean;
    /// <summary>주 눈금 구간 수(눈금 개수는 이 값 + 1).</summary>
    TickCount: Integer;
    /// <summary>주 눈금 사이에 넣을 보조 눈금 수. 0 이면 없음.</summary>
    SubTickCount: Integer;
    /// <summary>제목·값 글자색.</summary>
    TextColor: TColor;
    /// <summary>눈금 색.</summary>
    TickColor: TColor;
    /// <summary><b>낮은 키</b>로 그린다 — 최소 높이를 줄인다.</summary>
    /// <remarks>
    ///   주의: <b>같은 슬라이더를 두 가지 키로 쓴다.</b> 설정 창처럼 <b>줄이 촘촘한 화면</b>
    ///   에서는 눈금과 말풍선이 각자 띠를 차지해 한 줄이 <b>두 줄 몫</b>을 먹는다.
    ///   <c>Compact</c> 는 ①눈금선을 트랙에 붙이고 ②말풍선의 <b>꼬리를 없애</b>
    ///   ③그 상자를 <b>눈금 값 줄에 겹쳐</b> 놓는다 — 세 가지로 한 줄 몫이 준다.
    ///   주의: <b>기본은 꺼짐</b>이다. 이미 쓰는 화면의 높이가 말없이 달라지면 안 된다.
    /// </remarks>
    Compact: Boolean;
    /// <summary>눈금 <b>값</b> 글자색. <c>clNone</c> 이면 <see cref="TextColor"/>.</summary>
    /// <remarks>
    ///   주의: <b>본문 글자와 같은 색으로 그리면 눈금이 내용처럼 읽힌다.</b> 눈금 값은 자를
    ///   재는 표시라 <b>읽히되 앞에 나서지 않아야</b> 한다 — 제목·값과 같은 무게면
    ///   슬라이더가 숫자 무더기로 보인다.
    /// </remarks>
    TickLabelColor: TColor;
    /// <summary>트랙 양 끝에 비워 둔 여백(px, 이미 DPI 가 적용된 값).</summary>
    /// <remarks>
    ///   주의: <b>눈금이 썸과 같은 자리에 오려면 이 값이 필요하다.</b> 썸은 여백 안쪽에서만
    ///   움직이는데(양 끝에서 잘리지 않으려고) 눈금을 띠 전체에 균등 배치하면 두 좌표계가
    ///   달라져 <b>썸 중심이 눈금선에서 벗어난다</b> — 가운데로 갈수록 어긋남이 작아
    ///   눈에 안 띄다가 양 끝에서 벌어진다. 0 이면 띠 전체에 배치한다.
    /// </remarks>
    TrackMargin: Integer;
    /// <summary>버튼 글리프·테두리 색.</summary>
    ButtonColor: TColor;
    /// <summary>글꼴 이름.</summary>
    FontName: string;
    /// <summary>글꼴 크기(pt).</summary>
    FontSize: Integer;
    /// <summary>현재 DPI(96=100%).</summary>
    PPI: Integer;
    /// <summary>가로 방향인지. 세로면 제목은 위, 값은 아래에 둔다.</summary>
    Horizontal: Boolean;
    /// <summary>끌기 말풍선의 꼭지점 방향(<c>ValuePos = svpDrag</c> 에서만 쓴다).</summary>
    ValueTipDir: TValueTipDir;
  end;

  /// <summary>레이아웃 결과. 빈 사각형(<c>IsEmpty</c>)이면 그 요소가 없다는 뜻.</summary>
  TSliderDecorLayout = record
    /// <summary>장식을 뺀 나머지 — 트랙·썸이 쓸 영역.</summary>
    Track: TRect;
    /// <summary>제목 영역.</summary>
    Caption: TRect;
    /// <summary>현재값 영역.</summary>
    Value: TRect;
    /// <summary>트랙 시작 쪽 끝 라벨(가로=왼쪽, 세로=위). <c>slmMinMax</c> 에서만 채워진다.</summary>
    LeadLabel: TRect;
    /// <summary>트랙 끝 쪽 끝 라벨(가로=오른쪽, 세로=아래).</summary>
    TrailLabel: TRect;
    /// <summary>− 버튼.</summary>
    SpinDown: TRect;
    /// <summary>+ 버튼.</summary>
    SpinUp: TRect;
    /// <summary>눈금(+라벨) 띠.</summary>
    TickBand: TRect;
    /// <summary>썸 아래 말풍선 자리(<c>svpThumb</c> 에서만 채워진다). 꼬리를 포함한 높이다.</summary>
    /// <remarks>
    ///   주의: 가로 위치는 여기 담기지 않는다 — 썸이 어디 있는지는 <b>컨트롤만 안다</b>.
    ///   <see cref="TSliderDecor.PaintValueBubble"/> 에 썸 중심 x 를 따로 넘긴다.
    /// </remarks>
    ValueBubble: TRect;
  end;

  /// <summary>슬라이더 장식 레이아웃·렌더. 무상태 클래스 메서드 모음.</summary>
  TSliderDecor = class
  public
    /// <summary>
    ///   장식 요소들의 자리를 잡고 남은 트랙 영역을 돌려줍니다.
    /// </summary>
    /// <param name="AD2D">텍스트 측정용 캔버스. nil 이면 글꼴 기반 측정 대신 기본값을 쓴다.</param>
    /// <param name="ABounds">컨트롤 클라이언트 영역.</param>
    /// <param name="AParams">장식 입력값.</param>
    /// <returns>각 요소의 사각형과 남은 트랙 영역.</returns>
    class function  Layout(AD2D: TD2DCanvas; const ABounds: TRect;
      const AParams: TSliderDecorParams): TSliderDecorLayout; static;
    /// <summary>
    ///   <see cref="Layout"/> 결과에 맞춰 제목·현재값·버튼·눈금을 그립니다.
    ///   트랙과 썸은 <b>그리지 않습니다</b> — 그건 각 컨트롤의 몫입니다.
    /// </summary>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="ALayout">Layout 결과.</param>
    /// <param name="AParams">장식 입력값.</param>
    /// <param name="AMin">값 하한(눈금 라벨 계산용).</param>
    /// <param name="AMax">값 상한(눈금 라벨 계산용).</param>
    class procedure Paint(AD2D: TD2DCanvas; const ALayout: TSliderDecorLayout;
      const AParams: TSliderDecorParams; AMin, AMax: Integer); static;
    /// <summary>썸 아래 값 말풍선을 그립니다(<c>ValuePos = svpThumb</c>).</summary>
    /// <param name="ABubble"><see cref="Layout"/> 이 잡아 둔 자리. 비어 있으면 아무것도 안 한다.</param>
    /// <param name="ACenterX">썸 중심의 가로 좌표. 말풍선은 이 값을 따라 움직인다.</param>
    /// <param name="AText">보일 값 문자열(서식은 호출측이 이미 적용).</param>
    /// <remarks>
    ///   주의: <b>말풍선은 컨트롤 밖으로 나가지 않게 좌우로 민다</b> — 값이 양 끝에 갔을 때
    ///   상자가 잘리면 정작 그때 값을 못 읽는다. 꼬리는 밀지 않고 <b>썸 자리에 남긴다</b>:
    ///   꼬리까지 따라 밀면 어느 썸을 가리키는지가 흐려진다.
    /// </remarks>
    /// <param name="ATailA">꼬리를 그릴 자리. <c>-1</c> 이면 <c>ACenterX</c> 에 하나.</param>
    /// <param name="ATailB">
    ///   두 번째 꼬리 자리. 값 두 개를 <b>한 상자에 합쳐</b> 보일 때 쓴다
    ///   (범위 슬라이더의 두 핸들이 붙었을 때). <c>-1</c> 이면 그리지 않는다.
    /// </param>
    class procedure PaintValueBubble(AD2D: TD2DCanvas; const ABubble: TRect;
      ACenterX: Integer; const AText: string; const AParams: TSliderDecorParams;
      ATailA: Integer = -1; ATailB: Integer = -1); static;
    /// <summary>
    ///   끄는 동안 컨트롤 <b>밖</b>에 뜨는 값 말풍선을 보입니다(<c>ValuePos = svpDrag</c>).
    /// </summary>
    /// <param name="ATip">호출측이 들고 있는 팝업. <c>nil</c> 이면 여기서 만든다.</param>
    /// <param name="AAnchorScreen">썸의 <b>스크린</b> 좌표 사각형. 상자는 이 <b>아래</b>에
    ///   뜨고 꼭지점이 위로 썸을 가리킨다.</param>
    /// <param name="AText">보일 값 문자열. 비면 숨긴다.</param>
    /// <remarks>
    ///   주의: <b>컨트롤 밖이라야 온전한 모양이 나온다.</b> 설정 창처럼 촘촘한 줄에서는
    ///   컨트롤 안에 꼬리를 그릴 자리가 없다(<see cref="Layout"/> 의 실측 주석 참조).
    ///   주의: <b>스스로 사라지지 않는다</b> — <see cref="HideDragValue"/> 를 반드시 부른다.
    ///     끌기가 끝나는 자리(<c>MouseUp</c>)뿐 아니라 <b>컨트롤이 사라질 때</b>도.
    ///     팝업은 최상위 창이라 부모가 없어져도 화면에 남는다.
    ///   주의: <b>포커스를 뺏지 않는다</b>(<c>WS_EX_NOACTIVATE</c>) — 끌던 손이 풀리면 안 된다.
    /// </remarks>
    class procedure ShowDragValue(var ATip: TBalloonTip; const AAnchorScreen: TRect;
      const AText: string; const AParams: TSliderDecorParams); static;
    /// <summary>끌기 말풍선을 숨깁니다. 팝업 객체는 살려 둔다(다음 끌기에 다시 쓴다).</summary>
    class procedure HideDragValue(var ATip: TBalloonTip); static;
    /// <summary>그 문자열을 담을 말풍선 상자의 폭(px). 겹침 판정에 쓴다.</summary>
    /// <remarks>
    ///   주의: <b>그리는 쪽과 재는 쪽이 같은 식을 써야 한다</b> — 여기서 잰 폭으로 "겹친다"고
    ///   판정했는데 실제로 그린 상자가 그보다 넓으면, 합치지 않기로 한 두 상자가 겹쳐 그려진다.
    /// </remarks>
    class function  ValueBubbleWidth(AD2D: TD2DCanvas; const AText: string;
      const AParams: TSliderDecorParams): Integer; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows;
{$ENDREGION}

{ 96DPI 기준 논리 상수 }
const
  SD_GAP        = 6;    { 요소 사이 간격 }
  { −/+ 단추와 트랙 사이 간격. 주의: 단추가 <b>동그라미</b>라 <c>SD_GAP</c> 을 그대로 쓰면
    원과 트랙 사이가 실제보다 넓어 보인다 — 원의 좌우 끝이 사각형보다 안쪽이라
    같은 간격이 더 벌어져 보인다. <c>SD_GAP</c> 은 <b>글리프 크기 산식</b>도 쓰므로 그것을 줄이면 −/+ 가 함께
    작아진다 — 그래서 따로 둔다. }
  SD_SPIN_GAP   = 2;
  SD_BTN_W      = 18;   { 스핀 버튼 폭 }
  SD_VALUE_W    = 44;   { 현재값 칸 기본 폭 }
  SD_CAP_LEFT_W = 72;   { 제목을 왼쪽에 둘 때 기본 폭 }
  SD_TICK_H     = 6;    { 눈금 선 길이 }
  SD_TICK_H_COMPACT = 3;{ <c>Compact</c> 의 눈금 선 길이 — 트랙에 붙인다 }
  /// <summary><c>Compact</c> 에서 <b>바 아래면과 눈금선 사이</b>(96DPI 논리 px).</summary>
  /// <remarks>
  ///   주의: <b>눈금 띠를 컨트롤 <u>맨 아래</u>에 붙이면 안 된다.</b> 그러면 남는 높이가
  ///   통째로 <b>바와 눈금 사이의 빈칸</b>이 되어, 같은 컨트롤이 높이에 따라 다르게
  ///   보인다(56px 일 때 17px 이 벌어졌다). <c>Compact</c> 는 <b>위에서부터</b> 자리를
  ///   잡는다 — 썸 반지름만큼 띄워 바를 놓고, 그 바로 아래에 눈금을 붙인다.
  ///   남는 높이는 <b>아래에</b> 남는다.
  /// </remarks>
  SD_COMPACT_TICK_TOP = 3;
  SD_TICK_GAP   = 2;    { 눈금과 라벨 사이 }
  SD_BUBBLE_TAIL  = 5;  { 말풍선 꼬리 높이 }
  SD_BUBBLE_TAIL_W = 10;{ 말풍선 꼬리 밑변 }
  SD_BUBBLE_PAD_Y = 3;  { 말풍선 상자 위아래 안쪽 여백 }
  SD_BUBBLE_PAD_X = 8;  { 말풍선 상자 좌우 안쪽 여백 }
  SD_BUBBLE_RADIUS = 3; { 말풍선 상자 모서리 }
  /// <summary>눈금 값 라벨 사각을 글자 폭보다 좌우로 넓히는 양(96DPI 논리 px).</summary>
  /// <remarks>주의: DrawTextRect 의 패딩이 좌우 양쪽에 먹는 것을 상쇄한다 — 없으면 잘린다.</remarks>
  SD_TICK_LABEL_PAD = 4;

{ 눈금선 길이(96DPI 논리 px). 주의: 배치와 그리기가 <b>같은 값</b>을 보게 하려고 함수로 뺐다 —
  한쪽에만 상수를 적어 두었더니 Compact 에서 둘이 어긋났다. }
function SDTickLen(const AParams: TSliderDecorParams): Integer;
begin
  if AParams.Compact then
  begin
    Result := SD_TICK_H_COMPACT;
  end
  else
  begin
    Result := SD_TICK_H;
  end;
end;

function SDTickLabelColor(const AParams: TSliderDecorParams): TColor;
begin
  Result := AParams.TickLabelColor;
  if Result = clNone then
  begin
    Result := AParams.TextColor;
  end;
end;

{$REGION 'TSliderDecor'}

class function TSliderDecor.Layout(AD2D: TD2DCanvas; const ABounds: TRect;
  const AParams: TSliderDecorParams): TSliderDecorLayout;
begin
  Result := Default(TSliderDecorLayout);
  Result.Track := ABounds;

  var LGap := MulDiv(SD_GAP, AParams.PPI, 96);

  { 텍스트 높이 — 측정 불가 시 글꼴 크기에서 어림잡는다(핸들이 아직 없을 때). }
  var LTextH := MulDiv(AParams.FontSize + 6, AParams.PPI, 96);
  if Assigned(AD2D) then
  begin
    AD2D.SetFont(AParams.FontName, AParams.FontSize, False);
    LTextH := AD2D.TextHeight('Ag');
  end;

  { ── 제목 ── }
  if (AParams.CaptionPos <> scpNone) and (AParams.Caption <> '') then
  begin
    if AParams.CaptionPos = scpTop then
    begin
      Result.Caption := Rect(Result.Track.Left, Result.Track.Top,
        Result.Track.Right, Result.Track.Top + LTextH);
      Inc(Result.Track.Top, LTextH + LGap);
    end
    else
    begin
      var LCapW := MulDiv(SD_CAP_LEFT_W, AParams.PPI, 96);
      if Assigned(AD2D) then
      begin
        LCapW := AD2D.TextWidth(AParams.Caption) + LGap;
      end;

      Result.Caption := Rect(Result.Track.Left, Result.Track.Top,
        Result.Track.Left + LCapW, Result.Track.Bottom);
      Inc(Result.Track.Left, LCapW + LGap);
    end;
  end;

  { ── 트랙 끝 라벨(최소/최대 또는 현재값) ── 가로면 좌/우, 세로면 상/하.
    slmMinMax 는 양 끝 모두 예약하고, slmValue 는 끝(가로 오른쪽·세로 아래) 하나만 예약한다
    — 안 쓰는 쪽에 빈 칸을 남기지 않기 위해서다. Caption 바로 다음 단계로 둬서 트랙에
    가장 가깝게 붙는다(양 끝 값은 트랙과 직접 대응되는 정보라서). }
  if AParams.LabelMode <> slmNone then
  begin
    if AParams.Horizontal then
    begin
      var LLabelW := MulDiv(SD_VALUE_W, AParams.PPI, 96);

      if AParams.LabelMode = slmMinMax then
      begin
        Result.LeadLabel := Rect(Result.Track.Left, Result.Track.Top,
          Result.Track.Left + LLabelW, Result.Track.Bottom);
        Inc(Result.Track.Left, LLabelW + LGap);
      end;

      Result.TrailLabel := Rect(Result.Track.Right - LLabelW, Result.Track.Top,
        Result.Track.Right, Result.Track.Bottom);
      Dec(Result.Track.Right, LLabelW + LGap);
    end
    else
    begin
      if AParams.LabelMode = slmMinMax then
      begin
        Result.LeadLabel := Rect(Result.Track.Left, Result.Track.Top,
          Result.Track.Right, Result.Track.Top + LTextH);
        Inc(Result.Track.Top, LTextH + LGap);
      end;

      Result.TrailLabel := Rect(Result.Track.Left, Result.Track.Bottom - LTextH,
        Result.Track.Right, Result.Track.Bottom);
      Dec(Result.Track.Bottom, LTextH + LGap);
    end;
  end;

  { ── 현재값 ── 가로면 오른쪽, 세로면 아래. svpThumb 은 여기서 자리를 잡지 않는다 —
    눈금 띠까지 다 앉힌 <b>맨 아래</b>에 둬야 눈금이 트랙에서 떨어지지 않는다. }
  if AParams.ShowValue and (AParams.ValuePos = svpRight) then
  begin
    if AParams.Horizontal then
    begin
      var LValW := MulDiv(SD_VALUE_W, AParams.PPI, 96);
      if Assigned(AD2D) and (AParams.ValueText <> '') then
      begin
        LValW := Max(LValW, AD2D.TextWidth(AParams.ValueText) + LGap);
      end;

      Result.Value := Rect(Result.Track.Right - LValW, Result.Track.Top,
        Result.Track.Right, Result.Track.Bottom);
      Dec(Result.Track.Right, LValW + LGap);
    end
    else
    begin
      Result.Value := Rect(Result.Track.Left, Result.Track.Bottom - LTextH,
        Result.Track.Right, Result.Track.Bottom);
      Dec(Result.Track.Bottom, LTextH + LGap);
    end;
  end;

  { ── 스핀 버튼 ── 트랙 양옆(가로) / 위아래(세로) }
  if AParams.ShowSpinButtons then
  begin
    var LBtn := MulDiv(SD_BTN_W, AParams.PPI, 96);
    var LSpinGap := MulDiv(SD_SPIN_GAP, AParams.PPI, 96);

    if AParams.Horizontal then
    begin
      Result.SpinDown := Rect(Result.Track.Left, Result.Track.Top,
        Result.Track.Left + LBtn, Result.Track.Bottom);
      Result.SpinUp := Rect(Result.Track.Right - LBtn, Result.Track.Top,
        Result.Track.Right, Result.Track.Bottom);
      Inc(Result.Track.Left, LBtn + LSpinGap);
      Dec(Result.Track.Right, LBtn + LSpinGap);
    end
    else
    begin
      { 세로는 위가 +, 아래가 − 다(값이 위로 갈수록 크다). }
      Result.SpinUp := Rect(Result.Track.Left, Result.Track.Top,
        Result.Track.Right, Result.Track.Top + LBtn);
      Result.SpinDown := Rect(Result.Track.Left, Result.Track.Bottom - LBtn,
        Result.Track.Right, Result.Track.Bottom);
      Inc(Result.Track.Top, LBtn + LSpinGap);
      Dec(Result.Track.Bottom, LBtn + LSpinGap);
    end;
  end;

  { ── 눈금 띠 ── 트랙 아래(가로) / 오른쪽(세로) }
  if AParams.ShowTicks then
  begin
    { 주의: <c>Compact</c> 는 눈금선을 <b>짧게</b> 하고 라벨과의 틈을 없앤다 — 선은 「여기쯤」
      을 가리키는 표시라 길 필요가 없다. }
    var LTickLen := SDTickLen(AParams);
    var LTickGap := SD_TICK_GAP;
    if AParams.Compact then
    begin
      LTickGap := 0;
    end;

    var LBandH := MulDiv(LTickLen, AParams.PPI, 96);
    if AParams.ShowTickLabels then
    begin
      Inc(LBandH, MulDiv(LTickGap, AParams.PPI, 96) + LTextH);
    end;

    if AParams.Horizontal and AParams.Compact then
    begin
      { 썸의 <b>위쪽 반지름</b>만큼만 띄워 바를 놓고 그 바로 아래에 눈금을 붙인다.
        주의: <c>TrackMargin</c> 이 곧 「썸 반지름 + 바깥 표현」이다 — 가로 여백을 그 값으로
          잡아 두었으므로 세로로도 그만큼 있어야 썸이 잘리지 않는다. }
      var LHalf := AParams.TrackMargin;
      var LTop := Result.Track.Top + LHalf + MulDiv(SD_COMPACT_TICK_TOP, AParams.PPI, 96);
      if LTop + LBandH > Result.Track.Bottom then
      begin
        LTop := Result.Track.Bottom - LBandH;   { 자리가 모자라면 바닥에 붙인다 }
      end;

      Result.TickBand := Rect(Result.Track.Left, LTop, Result.Track.Right, LTop + LBandH);
      { 바는 남은 자리 <b>한가운데</b>에 놓이므로, 위아래 반지름만큼만 남겨 중심을 고정한다. }
      Result.Track.Bottom := Result.Track.Top + LHalf * 2;
    end
    else
    if AParams.Horizontal then
    begin
      Result.TickBand := Rect(Result.Track.Left, Result.Track.Bottom - LBandH,
        Result.Track.Right, Result.Track.Bottom);
      Dec(Result.Track.Bottom, LBandH);
    end
    else
    begin
      { 주의: 세로 띠의 라벨 자리는 <b>폭</b>이다 — 글자 높이로 잡으면 「100」 같은 값이 패딩을 빼고 남는 십여 px 에 들지
        못해 「1…」 로 잘렸다. 라벨은 정수라 넉넉한 다섯 자리(부호 포함)의 폭에 그리기 패딩(좌우)을 더한다. }
      var LBandW := LBandH;
      if AParams.ShowTickLabels and Assigned(AD2D) then
      begin
        LBandW := MulDiv(LTickLen + LTickGap, AParams.PPI, 96) + Round(AD2D.TextWidth('-8888')) +
          MulDiv(8, AParams.PPI, 96);
      end;

      Result.TickBand := Rect(Result.Track.Right - LBandW, Result.Track.Top,
        Result.Track.Right, Result.Track.Bottom);
      Dec(Result.Track.Right, LBandW);
    end;
  end;

  { ── 썸 아래 값 말풍선 ── 주의: <b>자리를 가져가지 않는다</b>. 다른 장식처럼 트랙을 깎으면
    값 하나 때문에 트랙이 눈에 띄게 얇아지고, 같은 Height 에서 썸까지 작아진다.
    말풍선은 <b>겹쳐 그리는 오버레이</b>다 — 썸 바로 아래에 얹히므로 눈금선과 겹칠 수
    있지만, 꼬리가 썸을 가리키고 있어 무엇을 말하는지는 흐려지지 않는다.
    주의: <b>가로 슬라이더에서만</b> 뜻이 있다 — 세로에서는 썸이 위아래로 움직이므로 아래에
    고정된 상자가 썸을 따라갈 수 없다. 세로는 svpRight(아래 고정 칸)로 두는 편이 낫다. }
  { 주의: <c>svpDrag</c> 는 <b>여기서 자리를 잡지 않는다</b> — 컨트롤 <b>밖</b>에 뜨는
    팝업이라(<see cref="ShowDragValue"/>) 레이아웃과 무관하다.
    주의: 컨트롤 안에 그리지 않는다: 썸 바깥지름 18 +
      꼬리 5 + 상자 21 이 트랙 중심 아래로 필요한데 눈금 값 띠(23)를 빼면 <b>47px</b> 짜리
      슬라이더라야 들어간다. 33px 줄에서는 <b>꼬리가 썸 뒤에 통째로 가려</b>
      상자만 덩그러니 남는다 — 「위로 꼭지점」이라는 모양이 그 순간 사라진다. }
  if AParams.ShowValue and (AParams.ValuePos = svpThumb) and AParams.Horizontal then
  begin
    { 주의: <c>Compact</c> 는 꼬리를 두지 않는다 — 눈금 값 줄에 <b>겹쳐 얹는</b> 것이라
      가리킬 자리가 이미 그 아래에 있고, 꼬리 높이만큼 컨트롤이 높아진다. }
    var LTail := MulDiv(SD_BUBBLE_TAIL, AParams.PPI, 96);
    if AParams.Compact then
    begin
      LTail := 0;
    end;

    var LBubbleH := LTail + LTextH + MulDiv(SD_BUBBLE_PAD_Y * 2, AParams.PPI, 96);

    { 썸 아래에서 시작한다 — TrackMargin 이 썸 반지름 + 바깥 표현만큼이라 그 아래면
      노브를 가리지 않는다. }
    var LTop := Result.Track.Top + Result.Track.Height div 2 + AParams.TrackMargin;

    { 주의: <b>눈금에 <u>글자</u>가 붙어 있으면 그 아래로 내린다</b>.
      둘이 <b>같은 띠</b>를 쓰면 겹친다 — 그런데 필요한 것은 <b>눈금자와 현재값을 함께 보는 것</b>이다
      (눈금은 어디쯤인지를, 말풍선은 정확히 얼마인지를 말한다).
      주의: <b>컨트롤이 그만큼 높아야 한다</b> — 모자라면 아래의 당김이 다시 겹치게 만든다.
        눈금 글자까지 쓸 거면 높이를 넉넉히 준다(96DPI 에서 56px 안팎).
      주의: 눈금 <b>표시</b>만 있고 글자가 없으면 내리지 않는다 — 선 위에 얹혀도 꼬리가
        썸을 가리키고 있어 흐려지지 않는다. }
    if AParams.ShowTicks and AParams.ShowTickLabels and
       (Result.TickBand.Bottom > Result.TickBand.Top) then
    begin
      if AParams.Compact then
      begin
        { 주의: <b>내리지 않고 <u>겹친다</u>.</b> 눈금 값 줄 위에 상자가 얹혀, 지금 값이
          있는 자리의 눈금만 가린다 — 그 자리는 어차피 말풍선이 더 정확히 말한다. }
        LTop := Result.TickBand.Top + MulDiv(SD_TICK_H_COMPACT, AParams.PPI, 96);
      end
      else
      begin
        LTop := Result.TickBand.Bottom + MulDiv(SD_TICK_GAP, AParams.PPI, 96);
      end;
    end;
    if LTop + LBubbleH > ABounds.Bottom then
    begin
      LTop := ABounds.Bottom - LBubbleH;   // 컨트롤 밖으로 나가면 안으로 당긴다
    end;

    Result.ValueBubble := Rect(Result.Track.Left, LTop, Result.Track.Right, LTop + LBubbleH);
  end;
end;

class procedure TSliderDecor.Paint(AD2D: TD2DCanvas; const ALayout: TSliderDecorLayout;
  const AParams: TSliderDecorParams; AMin, AMax: Integer);
begin
  if not Assigned(AD2D) then
  begin
    Exit;
  end;

  AD2D.SetFont(AParams.FontName, AParams.FontSize, False);

  { 주의: Caption/Value 는 여기 APadding 을 0 으로 명시한다 — Layout 이 이미 각 사각형을
    "실측 글자폭 + SD_GAP" 으로 <b>정확히</b> 맞춰 놨는데(TSliderDecor.Layout 의
    LCapW/LValW 계산), DrawTextRect 의 기본 APadding=4 는 그 사각형 좌우에서 다시
    4px 씩(총 8px) 깎아 먹는다. SD_GAP(6)이 그 손실을 못 메워 순폭이 실측폭보다
    작아지고, DirectWrite 가 트리밍(ATrimming 기본 True)으로 말줄임을 넣는다 —
    "채우기"→"채우…", "상하 위치"→"상하 위…" 처럼 여유 있어 보이는 짧은 캡션도
    잘린다. Layout 이 이미 폭을 확정해 뒀으므로 여기서
    또 안쪽 여백을 먹을 필요가 없다 — 0 으로 넘겨 실측폭 그대로 그린다. }
  if not ALayout.Caption.IsEmpty then
  begin
    AD2D.DrawTextRect(ALayout.Caption, AParams.Caption, taLeftJustify, AParams.TextColor, 1.0, 0);
  end;

  if not ALayout.Value.IsEmpty then
  begin
    { 값은 오른쪽 정렬 — 자릿수가 바뀌어도 오른쪽 끝이 흔들리지 않는다. 패딩 0 인 이유는
      바로 위 Caption 주석과 같다(LValW 도 같은 방식으로 실측폭에 맞춰 놨다). }
    AD2D.DrawTextRect(ALayout.Value, AParams.ValueText, taRightJustify, AParams.TextColor, 1.0, 0);
  end;

  { ── 트랙 끝 라벨 ── 세로는 위가 최대다(슬라이더 본체의 규칙과 동일) — 그래서
    Lead(=위)/Trail(=아래) 가 가로일 때와 반대로 최대/최소를 가진다. }
  if not ALayout.LeadLabel.IsEmpty then
  begin
    var LLeadAlign := taLeftJustify;
    var LLeadText := '';

    if AParams.LabelMode = slmMinMax then
    begin
      if AParams.Horizontal then
      begin
        LLeadText := IntToStr(AMin);
      end
      else
      begin
        LLeadText := IntToStr(AMax);
        LLeadAlign := taCenter;
      end;
    end;

    AD2D.DrawTextRect(ALayout.LeadLabel, LLeadText, LLeadAlign, AParams.TextColor);
  end;

  if not ALayout.TrailLabel.IsEmpty then
  begin
    var LTrailAlign := taRightJustify;
    var LTrailText: string;

    if AParams.LabelMode = slmMinMax then
    begin
      if AParams.Horizontal then
      begin
        LTrailText := IntToStr(AMax);
      end
      else
      begin
        LTrailText := IntToStr(AMin);
        LTrailAlign := taCenter;
      end;
    end
    else
    begin
      { slmValue — 현재값. 서식은 호출측(TSlider.ValueText)이 이미 적용해 넘긴 문자열. }
      LTrailText := AParams.ValueText;
      if not AParams.Horizontal then
      begin
        LTrailAlign := taCenter;
      end;
    end;

    AD2D.DrawTextRect(ALayout.TrailLabel, LTrailText, LTrailAlign, AParams.TextColor);
  end;

  { −/+ 는 공용 캔버스 글리프를 쓴다 — 손으로 선을 그으면 DPI 스케일을 빠뜨린다
    (글리프 통합 규칙). 두 글리프의 획 길이는 같은 산식에서 나온다. }
  var LGlyph := MulDiv(SD_GAP + 2, AParams.PPI, 96);

  { 주의: <b>바탕을 먼저 깐다 — 그것이 「눌렸다」를 말하는 전부다.</b> 글리프만 그리면 눌러도
    화면이 미동도 하지 않아 사용자가 한 번 더 누른다.
    누른 것은 진하게, 올라간 것은 옅게 — 마우스가 지나가는 것과 누른 것을 구분한다.
    주의: <b>테두리·채움은 <u>마우스가 올라갔을 때만</u> 그린다</b>. −/+ 글리프 자체가 이미
    「누를 것」을 말하므로, 늘 켜 둔 동그라미는 상태 표시줄에 단추 셋이 앉은 것처럼 보인다.
    모양은 동그라미를 그대로 둔다 — 옆의 「100%」 네모와 대비되어 역할이 갈린다. }
  for var LSpin := 0 to 1 do
  begin
    var LSpinRect := ALayout.SpinDown;

    if LSpin = 1 then
    begin
      LSpinRect := ALayout.SpinUp;
    end;

    if LSpinRect.IsEmpty then
    begin
      Continue;
    end;

    { 주의: 평상시에는 아무것도 깔지 않는다 — 아래에서 글리프만 그려 나간다. }
    if (AParams.SpinPressed <> LSpin) and (AParams.SpinHot <> LSpin) then
    begin
      Continue;
    end;

    var LR := Min(LSpinRect.Width, LSpinRect.Height) div 2;

    if LR <= 1 then
    begin
      Continue;
    end;

    var LCX := LSpinRect.CenterPoint.X;
    var LCY := LSpinRect.CenterPoint.Y;
    var LAlpha := 0.16;

    if AParams.SpinPressed = LSpin then
    begin
      LAlpha := 0.32;
    end;

    AD2D.FillCircle(LCX, LCY, LR, AParams.ButtonColor, LAlpha);
    AD2D.DrawEllipse(Rect(LCX - LR, LCY - LR, LCX + LR, LCY + LR),
      AParams.ButtonColor, 0.28, 1.0);
  end;

  if not ALayout.SpinDown.IsEmpty then
  begin
    AD2D.DrawMinus(ALayout.SpinDown.CenterPoint.X, ALayout.SpinDown.CenterPoint.Y,
      LGlyph, AParams.ButtonColor);
  end;

  if not ALayout.SpinUp.IsEmpty then
  begin
    AD2D.DrawPlus(ALayout.SpinUp.CenterPoint.X, ALayout.SpinUp.CenterPoint.Y,
      LGlyph, AParams.ButtonColor);
  end;

  if ALayout.TickBand.IsEmpty or (AMax <= AMin) then
  begin
    Exit;
  end;

  { ── 눈금 ── 주 눈금 사이에 보조 눈금을 균등 배치한다.
    총 분할 수 = TickCount * (SubTickCount + 1) — 그래야 주 눈금이 항상 격자에 얹힌다. }
  var LMajor := Max(1, AParams.TickCount);
  var LSub := Max(0, AParams.SubTickCount);
  var LSteps := LMajor * (LSub + 1);

  { 주의: <b>배치와 같은 길이를 써야 한다</b> — 여기만 <c>SD_TICK_H</c> 로 굳어 있어서
    <c>Compact</c> 에서 배치는 3 을 잡아 두고 그림은 6 을 그렸다. 라벨 사각의 위가
    <c>TickBand.Top + LTickLen</c> 이라 <b>라벨이 3px 낮게, 그만큼 좁게</b> 나왔다. }
  var LTickLen := MulDiv(SDTickLen(AParams), AParams.PPI, 96);
  var LSubLen := Max(1, LTickLen div 2);

  { 주의: 눈금이 놓이는 자리는 <b>썸이 움직이는 자리</b>와 같아야 한다 — 양 끝 여백만큼
    안쪽으로 들이고 그 사이를 나눈다. 여백을 빼지 않으면 눈금이 조금씩 바깥으로
    벌어져 썸 중심이 눈금선을 비껴간다. }
  var LSpanX := ALayout.TickBand.Width - AParams.TrackMargin * 2;
  var LSpanY := ALayout.TickBand.Height - AParams.TrackMargin * 2;

  for var I := 0 to LSteps do
  begin
    var LIsMajor := (I mod (LSub + 1)) = 0;
    var LLen := LSubLen;
    if LIsMajor then
    begin
      LLen := LTickLen;
    end;

    if AParams.Horizontal then
    begin
      var LX := ALayout.TickBand.Left + AParams.TrackMargin + MulDiv(I, LSpanX, LSteps);
      AD2D.DrawVLine(LX, ALayout.TickBand.Top, ALayout.TickBand.Top + LLen, AParams.TickColor);

      if LIsMajor and AParams.ShowTickLabels then
      begin
        var LVal := AMin + MulDiv(I, AMax - AMin, LSteps);
        var LTxt := IntToStr(LVal);
        { 주의: <b>눈금 값에는 말줄임이 있어서는 안 된다</b> — "-100" 이 "-1…" 이 되면 눈금이
          가리키는 값을 알 수 없어 눈금을 켠 뜻이 사라진다. 그래서 패딩 0 · 트리밍 끔으로
          부른다: 기본값(패딩 4·트리밍 켬)은 좌우 <b>양쪽</b>에서 4px 씩 먹은 뒤 남는 폭에
          맞춰 글자를 줄이는데, 사각을 글자 폭에 맞춰 준 이 자리에서는 언제나 모자란다.
          여유는 잘림 방지가 아니라 <b>이웃 라벨과 붙지 않게</b> 하려는 것이다. }
        { 주의: <b>양 끝 값은 가운데 정렬로 두면 영역을 벗어난다</b> — 첫 눈금은 왼쪽 절반이,
          마지막 눈금은 오른쪽 절반이 밖으로 나간다. 컨트롤이 잘라 내므로 <b>숫자가
          반쪽만 보이거나 아예 안 보인다</b>(0 과 100 이 그랬다).
          → <b>처음은 눈금 오른쪽으로, 마지막은 눈금 왼쪽으로</b> 밀어 붙이고,
            <b>가운데 것만</b> 눈금 중앙에 맞춘다. 눈금이 가리키는 자리는 그대로다. }
        var LTw := AD2D.TextWidth(LTxt);
        var LPad := MulDiv(SD_TICK_LABEL_PAD, AParams.PPI, 96);
        var LL: Integer;
        var LR: Integer;

        if I = 0 then
        begin
          { 첫 눈금 — 라벨의 왼쪽 끝을 눈금에 맞춘다(오른쪽으로 뻗는다). }
          LL := LX;
          LR := LX + LTw + LPad * 2;
        end
        else
        if I = LSteps then
        begin
          { 마지막 눈금 — 라벨의 오른쪽 끝을 눈금에 맞춘다(왼쪽으로 뻗는다). }
          LL := LX - LTw - LPad * 2;
          LR := LX;
        end
        else
        begin
          LL := LX - LTw div 2 - LPad;
          LR := LX + LTw div 2 + LPad;
        end;

        { 주의: <b>그래도 띠 밖으로 나가면 안으로 당긴다</b> — 폭이 아주 좁거나 글자가
          길면 위 규칙만으로 모자랄 수 있다. }
        if LL < ALayout.TickBand.Left then
        begin
          LR := LR + (ALayout.TickBand.Left - LL);
          LL := ALayout.TickBand.Left;
        end;

        if LR > ALayout.TickBand.Right then
        begin
          LL := LL - (LR - ALayout.TickBand.Right);
          LR := ALayout.TickBand.Right;
        end;

        AD2D.DrawTextRect(
          Rect(LL, ALayout.TickBand.Top + LTickLen, LR, ALayout.TickBand.Bottom),
          LTxt, taCenter, SDTickLabelColor(AParams), 1.0, 0, False);
      end;
    end
    else
    begin
      { 세로는 아래가 최솟값이다 — 위로 갈수록 값이 커진다. }
      var LY := ALayout.TickBand.Bottom - 1 - AParams.TrackMargin - MulDiv(I, LSpanY, LSteps);
      AD2D.DrawHLine(ALayout.TickBand.Left, ALayout.TickBand.Left + LLen, LY, AParams.TickColor);

      if LIsMajor and AParams.ShowTickLabels then
      begin
        var LVal := AMin + MulDiv(I, AMax - AMin, LSteps);
        AD2D.DrawTextRect(
          Rect(ALayout.TickBand.Left + LTickLen, LY - AD2D.TextHeight('Ag') div 2,
            ALayout.TickBand.Right, LY + AD2D.TextHeight('Ag') div 2),
          IntToStr(LVal), taLeftJustify, SDTickLabelColor(AParams));
      end;
    end;
  end;
end;

class procedure TSliderDecor.ShowDragValue(var ATip: TBalloonTip;
  const AAnchorScreen: TRect; const AText: string; const AParams: TSliderDecorParams);
begin
  if AText = '' then
  begin
    HideDragValue(ATip);

    Exit;
  end;

  if not Assigned(ATip) then
  begin
    ATip := TBalloonTip.Create;
  end;

  { 주의: <b>모양·색을 컨트롤 안 말풍선과 맞춘다</b> — 같은 값을 말하는 물건이 자리에 따라
    다르게 생기면 다른 것으로 읽힌다. 색은 이미 시트·테마를 거쳐 온 값이다. }
  var LStyle := DefaultBalloonStyle;
  { 주의: <b>꼭지점이 향하는 쪽을 고를 수 있다.</b> 기본(<c>vtdUp</c>)은 컨트롤 안 말풍선과
    같은 모양이라 같은 물건으로 읽힌다. 창 아래쪽에 붙은 슬라이더처럼 상자가 다른 줄을
    가리는 자리에서는 <c>vtdDown</c> 으로 뒤집는다.
    주의: 이름이 <b>서로 반대</b>인 것에 주의한다 — 우리 <c>vtdUp</c>(꼭지가 위)이 말풍선의
      <c>bpBelow</c>(본문이 앵커 아래)다. 말풍선은 <b>상자</b>가 어디 붙는지로 이름 짓고
      우리는 <b>꼭지</b>가 어디를 가리키는지로 이름 짓는다. }
  case AParams.ValueTipDir of
    vtdDown:
      LStyle.Placement := bpAbove;

    vtdAuto:
      LStyle.Placement := bpAuto;
  else
    LStyle.Placement := bpBelow;
  end;
  { 주의: 값 한 조각짜리 상자다 — 안내문용 기본 여백(16/10)을 그대로 쓰면 <b>글자보다 상자가
    훨씬 커</b> 둔해 보인다. 컨트롤 안 말풍선과 같은 값을 준다. }
  LStyle.PadX         := MulDiv(SD_BUBBLE_PAD_X, AParams.PPI, 96);
  LStyle.PadY         := MulDiv(SD_BUBBLE_PAD_Y, AParams.PPI, 96);
  LStyle.CornerRadius := MulDiv(SD_BUBBLE_RADIUS, AParams.PPI, 96);
  LStyle.ArrowSize    := MulDiv(SD_BUBBLE_TAIL, AParams.PPI, 96);
  LStyle.BackColor    := AParams.ValueBg;
  LStyle.BorderColor  := AParams.ValueBorder;
  LStyle.FontColor    := AParams.ValueFg;
  { 주의: <b>불투명하게</b> — 기본값(0.90)은 알림용이라 뒤가 비쳐 숫자가 흐려진다. }
  LStyle.BackAlpha    := 1.0;
  LStyle.BorderAlpha  := 1.0;
  LStyle.FontName     := AParams.FontName;
  LStyle.FontSize     := AParams.FontSize;
  ATip.Style := LStyle;

  { 주의: <b>0 = 스스로 안 닫힌다</b>. 기본값(1800ms)을 그대로 쓰면 <b>끄는 도중에 사라진다</b>. }
  ATip.Show(AAnchorScreen, AText, 0);
end;

class procedure TSliderDecor.HideDragValue(var ATip: TBalloonTip);
begin
  if Assigned(ATip) then
  begin
    ATip.Hide;
  end;
end;

class function TSliderDecor.ValueBubbleWidth(AD2D: TD2DCanvas; const AText: string;
  const AParams: TSliderDecorParams): Integer;
begin
  if not Assigned(AD2D) then
  begin
    Exit(0);
  end;

  Result := AD2D.TextWidth(AText) + MulDiv(SD_BUBBLE_PAD_X, AParams.PPI, 96) * 2;
end;

class procedure TSliderDecor.PaintValueBubble(AD2D: TD2DCanvas; const ABubble: TRect;
  ACenterX: Integer; const AText: string; const AParams: TSliderDecorParams;
  ATailA: Integer = -1; ATailB: Integer = -1);
begin
  if not Assigned(AD2D) or ABubble.IsEmpty or (AText = '') then
  begin
    Exit;
  end;

  var LTail := MulDiv(SD_BUBBLE_TAIL, AParams.PPI, 96);
  var LTailW := MulDiv(SD_BUBBLE_TAIL_W, AParams.PPI, 96);

  var LBoxW := ValueBubbleWidth(AD2D, AText, AParams);
  var LBox := Rect(ACenterX - LBoxW div 2, ABubble.Top + LTail,
    ACenterX - LBoxW div 2 + LBoxW, ABubble.Bottom);

  { 주의: 상자만 안쪽으로 민다 — 꼬리는 썸 자리에 남는다. 꼬리까지 따라 밀면 어느 자리를
    가리키는지 흐려지고, 상자를 밀지 않으면 양 끝에서 값이 잘려 정작 그때 못 읽는다. }
  if LBox.Left < ABubble.Left then
  begin
    LBox.Offset(ABubble.Left - LBox.Left, 0);
  end;

  if LBox.Right > ABubble.Right then
  begin
    LBox.Offset(ABubble.Right - LBox.Right, 0);
  end;

  var LRadius := MulDiv(SD_BUBBLE_RADIUS, AParams.PPI, 96);
  AD2D.FillRoundRect(LBox, LRadius, AParams.ValueBg);
  AD2D.DrawRoundRectOutline(LBox, LRadius, AParams.ValueBorder);

  { 꼬리 — 위를 가리키는 삼각. 테두리 위에 겹쳐 그려 이음매를 덮는다(선 조합은 벌어진다).
    주의: 꼬리는 <b>상자 안쪽</b>에 머물러야 한다 — 상자를 안으로 밀었는데 꼬리가 그대로면
    상자 밖 허공에 삼각만 떠 있게 된다. }
  { 주의: <c>Compact</c> 는 꼬리를 그리지 않는다(<c>Layout</c> 이 그 높이를 안 잡아 두었다). }
  if AParams.Compact then
  begin
    AD2D.DrawTextRect(LBox, AText, taCenter, AParams.ValueFg, 1.0, 0, False);

    Exit;
  end;

  var LTails: TArray<Integer> := [ACenterX];
  if ATailA >= 0 then
  begin
    LTails := [ATailA];
    if ATailB >= 0 then
    begin
      LTails := [ATailA, ATailB];
    end;
  end;

  for var LTx in LTails do
  begin
    var LX := EnsureRange(LTx, LBox.Left + LTailW div 2, LBox.Right - LTailW div 2);
    AD2D.FillPolygon([
      TPoint.Create(LX, ABubble.Top),
      TPoint.Create(LX - LTailW div 2, LBox.Top + 1),
      TPoint.Create(LX + LTailW div 2, LBox.Top + 1)], AParams.ValueBorder);
    AD2D.FillPolygon([
      TPoint.Create(LX, ABubble.Top + 1),
      TPoint.Create(LX - LTailW div 2 + 1, LBox.Top + 1),
      TPoint.Create(LX + LTailW div 2 - 1, LBox.Top + 1)], AParams.ValueBg);
  end;

  { 주의: 말줄임 금지 — 값이 "1…" 이 되면 보여 주는 뜻이 없다. 상자를 글자에 맞춰 잡았으므로
    패딩 0 으로 부른다(기본 패딩 4 는 좌우 양쪽에 먹어 글자를 도로 줄인다). }
  AD2D.DrawTextRect(LBox, AText, taCenter, AParams.ValueFg, 1.0, 0, False);
end;

{$ENDREGION}

end.
