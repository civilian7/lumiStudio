/// <summary>
///   Single source of truth (SSOT) for the state display rules of input controls.
///   The colors and thicknesses of the five states normal, mouse hover, focus, required and disabled are decided here.
/// </summary>
/// <remarks>
///   <para>Why it is needed: when each input control picked the border color in its own code, state
///   combinations differed per control. <c>TCustomEdit</c> in particular had only the three branches
///   <c>focus → required → normal</c>, so
///   <list type="bullet">
///     <item>there was no hover state at all,</item>
///     <item>nor a disabled state,</item>
///     <item>and focus overwrote the required mark, so the required highlight vanished the moment you entered a
///           required item.</item>
///   </list></para>
///
///   <para>Rules: precedence is disabled &gt; focus &gt; hover &gt; normal, and required is not a state
///   but an attribute on a different axis, so it is kept together with focus.
///   Focus is expressed by thickness, not color, so even when a required item is focused the required color
///   remains.</para>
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
  /// <summary>Visual state of an input control. Whether it is required is passed as a separate argument, not this enumeration.</summary>
  TInputState = (
    isNormal,
    isHover,
    isFocused,
    isDisabled
  );

  /// <summary>Result of resolving the state: the control just draws these values.</summary>
  TInputVisual = record
    /// <summary>Border color.</summary>
    BorderColor: TColor;
    /// <summary>Border thickness (logical value at 96 DPI). Thicker on focus.</summary>
    BorderWidth: Single;
    /// <summary>Background color.</summary>
    BgColor: TColor;
    /// <summary>Body text color.</summary>
    TextColor: TColor;
  end;

/// <summary>
///   Resolves an input control's color and thickness from state and required flag.
/// </summary>
/// <param name="AState">Current visual state.</param>
/// <param name="ARequired">True if a required input item. Kept together with focus.</param>
/// <returns>A bundle of colors and thickness to draw as is.</returns>
function ResolveInputVisual(AState: TInputState;
  ARequired: Boolean = False): TInputVisual;

/// <summary>
///   Makes a <see cref="TInputState"/> from focus, hover and enabled.
///   A helper so the precedence (disabled &gt; focus &gt; hover &gt; normal) is decided in one place only.
/// </summary>
/// <param name="AEnabled">Whether enabled.</param>
/// <param name="AFocused">Whether focused.</param>
/// <param name="AHover">Whether the mouse hovers.</param>
/// <returns>The resolved state.</returns>
function InputStateOf(AEnabled, AFocused, AHover: Boolean): TInputState;

/// <summary>
///   Border color with marks (error, required) laid over the state color. Precedence is error &gt; required &gt; state color.
/// </summary>
/// <remarks>
///   <para>Warning: all input controls go through this (<c>TCustomEdit</c>, <c>TCustomMemo</c>,
///   <c>TDateTimePicker</c>) — if each control picked separately, placing required cells side by side would drop the
///   color on one side.</para>
///   <para>Warning: no mark is laid when disabled — there is nothing to say "fill it" or "it is wrong" to a cell that cannot be used.</para>
///   <para>Warning: only the color changes. Nothing is drawn over, so the border shape (rounded corners) stays as the drawing side has it.</para>
/// </remarks>
/// <param name="ABaseColor">Color decided by state (normal, hover, focus, disabled) and the style sheet.</param>
/// <param name="AEnabled">Whether enabled.</param>
/// <param name="ARequired">True if a required input item. Kept even when a value is filled.</param>
/// <param name="AHasError">True if there is a validation failure reason (<c>ErrorText</c>).</param>
/// <returns>The border color to draw.</returns>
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
