/// <summary>
///   입력 컨트롤의 <b>상태 표시 규칙 단일 출처(SSOT)</b>.
///   보통 · 마우스호버 · 포커스 · 필수입력 · 비활성 다섯 상태의 색과 두께를 여기서 정한다
///   (리뷰 10).
/// </summary>
/// <remarks>
///   <para><b>왜 필요한가</b> — 입력 컨트롤마다 테두리색을 자기 코드에서 골라 쓰다 보니
///   상태 조합이 컨트롤마다 달랐다. 특히 <c>TCustomEdit</c> 는
///   <c>포커스 → 필수 → 보통</c> 세 갈래뿐이라
///   <list type="bullet">
///     <item><b>호버 상태가 아예 없었고</b>(리뷰 10),</item>
///     <item><b>비활성 상태도 없었으며</b>(리뷰 63),</item>
///     <item>포커스가 필수 표시를 덮어써서 <b>필수 항목을 입력하는 순간 필수 강조가 사라졌다</b>
///           (리뷰 62 "필수항목 입력시 포커스가질때도 강조색 유지").</item>
///   </list></para>
///
///   <para><b>규칙</b> — 우선순위는 비활성 &gt; 포커스 &gt; 호버 &gt; 보통이며,
///   <b>필수</b>는 상태가 아니라 <b>축이 다른 속성</b>이라 포커스와 함께 유지된다.
///   포커스는 색이 아니라 <b>두께</b>로 표현하므로, 필수 항목에 포커스가 가도
///   필수 색이 그대로 남는다.</para>
/// </remarks>
unit Vcl.InputStyle;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>입력 컨트롤의 시각 상태. 필수 여부는 이 열거형이 아니라 별도 인자로 받는다.</summary>
  TInputState = (
    isNormal,
    isHover,
    isFocused,
    isDisabled
  );

  /// <summary>상태 해석 결과 — 컨트롤은 이 값을 그대로 그리면 된다.</summary>
  TInputVisual = record
    /// <summary>테두리 색.</summary>
    BorderColor: TColor;
    /// <summary>테두리 두께(96DPI 기준 논리값). 포커스에서 굵어진다.</summary>
    BorderWidth: Single;
    /// <summary>배경색.</summary>
    BgColor: TColor;
    /// <summary>본문 글자색.</summary>
    TextColor: TColor;
  end;

/// <summary>
///   상태와 필수 여부로 입력 컨트롤의 색·두께를 해석한다.
/// </summary>
/// <param name="AState">현재 시각 상태.</param>
/// <param name="ARequired">필수 입력 항목이면 True. 포커스와 <b>함께</b> 유지된다.</param>
/// <returns>그대로 그리면 되는 색·두께 묶음.</returns>
function ResolveInputVisual(AState: TInputState;
  ARequired: Boolean = False): TInputVisual;

/// <summary>
///   포커스·호버·활성 여부에서 <see cref="TInputState"/> 를 만든다.
///   우선순위(비활성 &gt; 포커스 &gt; 호버 &gt; 보통)를 한 곳에서만 정하기 위한 헬퍼다.
/// </summary>
/// <param name="AEnabled">활성 여부.</param>
/// <param name="AFocused">포커스 보유 여부.</param>
/// <param name="AHover">마우스 호버 여부.</param>
/// <returns>해석된 상태.</returns>
function InputStateOf(AEnabled, AFocused, AHover: Boolean): TInputState;

/// <summary>
///   상태색 위에 <b>표시</b>(오류·필수)를 얹은 테두리색. 우선순위는 오류 &gt; 필수 &gt; 상태색이다.
/// </summary>
/// <remarks>
///   <para>주의: <b>입력 컨트롤은 모두 이것을 거친다</b>(<c>TCustomEdit</c>·<c>TCustomMemo</c>·
///   <c>TDateTimePicker</c>) — 컨트롤마다 따로 고르면 필수 칸을 나란히 놓았을 때 한쪽만 색이 빠진다.</para>
///   <para>주의: 비활성이면 표시를 얹지 않는다 — 쓸 수 없는 칸에 「채우라」「틀렸다」고 말할 것이 없다.</para>
///   <para>주의: 색만 바꾼다. 덧그리지 않으므로 테두리의 모양(둥근 모서리)은 그리는 쪽 그대로다.</para>
/// </remarks>
/// <param name="ABaseColor">상태(보통·호버·포커스·비활성)와 스타일 시트로 정해진 색.</param>
/// <param name="AEnabled">활성 여부.</param>
/// <param name="ARequired">필수 입력 항목이면 True. 값이 채워져 있어도 유지된다.</param>
/// <param name="AHasError">검증 실패 사유(<c>ErrorText</c>)가 있으면 True.</param>
/// <returns>그릴 테두리색.</returns>
function InputMarkedBorderColor(ABaseColor: TColor; AEnabled, ARequired, AHasError: Boolean): TColor;

implementation

const
  /// 평상시 테두리 두께(96DPI 논리값).
  BORDER_W_NORMAL = 1.0;
  { 포커스 시 테두리 두께 — 색이 아니라 두께로 포커스를 표현한다(필수 색 유지를 위해).

    주의: 1.5 다. 2.0 은 보통의 <b>정확히 두 배</b>라 포커스 칸이 테두리가 아니라 슬래브로
    보이고, 배율이 오르면 절대 두께가 그대로 따라 커져 150% 에서 3px, 200% 에서 4px 이 된다. 1.5 는 보통과의 비를 1.5 로 낮추면서도
    네 배율 전부에서 한눈에 갈린다(오프스크린 렌더 실측 — 잉크 폭, 괄호는 보통):
      100% 1.50px(1.00) · 125% 1.87px(1.25) · 150% 2.25px(1.50) · 200% 3.00px(2.00)
    1.25 는 150% 에서 1.87px 이라 보통 1.50px 과 구분이 흐려지고,
    1.75 는 2.0 과 눈으로 구별되지 않는다.

    주의: 기기 픽셀로 <b>반올림(스냅)하지 않는다</b>. 반픽셀을 없애려고 두 두께를 정수로
    스냅하면 <u>둘이 같은 정수로 떨어지는 배율</u>이 생겨 포커스 표시가 통째로 사라진다
    — 150% 에서 Round(1.0*1.5)=2, Round(1.5*1.5)=2 로 보통과 포커스가 같아진다.
    게다가 델파이 Round 는 은행가 반올림이라 1.25 논리값은 100% 에서 1px 이 된다.
    스냅으로 얻을 것도 적다 — D2D 는 폭의 절반만큼 안으로 들여 그리므로
    (TD2DCanvas.DrawRoundRectOutline) 반픽셀은 <b>안쪽 한 줄에만</b> 남고,
    1.5 는 125%=1.875 · 200%=3.0 으로 거의 정수에 떨어져 번짐이 눈에 띄지 않는다. }
  BORDER_W_FOCUS  = 1.5;

function InputStateOf(AEnabled, AFocused, AHover: Boolean): TInputState;
begin
  if not AEnabled then
  begin
    Exit(isDisabled);
  end;

  if AFocused then
  begin
    Exit(isFocused);
  end;

  if AHover then
  begin
    Exit(isHover);
  end;

  Result := isNormal;
end;

function ResolveInputVisual(AState: TInputState; ARequired: Boolean): TInputVisual;
begin
  Result.BorderWidth := BORDER_W_NORMAL;
  Result.BgColor := Theme('input.bg');
  Result.TextColor := Theme('input.fg');

  if AState = isDisabled then
  begin
    { 비활성 — 배경·글자·테두리를 모두 낮춘다(리뷰 63).
      테두리만 흐리게 하면 "쓸 수 있어 보이는데 안 되는" 상태가 되어 혼란스럽다. }
    Result.BorderColor := Theme('border.subtle');
    Result.BgColor := Theme('bg.disabled');
    Result.TextColor := Theme('text.disabled');
    Exit;
  end;

  { 주의: 필수는 상태가 아니라 축이 다른 속성이다 — 포커스·호버와 <b>함께</b> 유지된다.
    포커스를 색이 아니라 두께로 표현하는 이유가 이것이다(리뷰 62). }
  if ARequired then
  begin
    Result.BorderColor := Theme('required.border');
  end
  else
  begin
    case AState of
      isFocused:
        begin
          Result.BorderColor := Theme('input.border.focus');
        end;

      isHover:
        begin
          Result.BorderColor := Theme('input.border.hover');
        end;
    else
      begin
        Result.BorderColor := Theme('input.border');
      end;
    end;
  end;

  if AState = isFocused then
  begin
    Result.BorderWidth := BORDER_W_FOCUS;
  end;
end;

function InputMarkedBorderColor(ABaseColor: TColor; AEnabled, ARequired, AHasError: Boolean): TColor;
begin
  Result := ABaseColor;

  if not AEnabled then
  begin
    Exit;
  end;

  { 주의: 오류가 필수를 이긴다 — 지금 사용자가 알아야 할 것은 "필수 항목이다"가 아니라
    "값이 잘못됐다"이다. 토큰은 <c>status.danger</c> — 'error' 라는 토큰은 없다
    (지어낸 이름은 조용히 폴백 색으로 떨어진다). }
  if AHasError then
  begin
    Result := Theme('status.danger');
  end
  else
  if ARequired then
  begin
    Result := Theme('required.border');
  end;
end;

end.
