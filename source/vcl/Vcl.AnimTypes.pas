/// <summary>
///   Animation easing and value interpolation. Contains only pure computation and depends on no timer or
///   control.
/// </summary>
/// <remarks>
///   <para>Shared by the engine (<c>Vcl.AnimEngine</c>) and the helper (<c>Vcl.Animate</c>). Being computation only,
///   it is easy to test, and code that does not use animation does not drag in a timer by mistake.</para>
///
///   <para>Warning: easing names follow convention: <c>In</c> starts slow, <c>Out</c> ends slow, <c>InOut</c>
///   is slow at both ends. The most used in UI transitions is <c>ekOutCubic</c> (reacts the moment pressed and comes
///   to rest smoothly).</para>
/// </remarks>
unit Vcl.AnimTypes;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes;
{$ENDREGION}

type
  /// <summary>Kind of easing curve.</summary>
  /// <remarks>
  ///   Warning: the first five have the same names as the old <c>SCAnim.TEaseKind</c>: matched on purpose so
  ///   existing code compiles unchanged (value order may differ but the names are kept).
  /// </remarks>
  TEaseKind = (
    ekLinear,
    ekOutQuad,
    ekInOutQuad,
    ekOutCubic,
    ekInOutCubic,

    ekInQuad,
    ekInCubic,
    ekInQuart,
    ekOutQuart,
    ekInOutQuart,
    ekInSine,
    ekOutSine,
    ekInOutSine,
    ekInExpo,
    ekOutExpo,
    ekInOutExpo,
    ekInCirc,
    ekOutCirc,
    ekInOutCirc,
    ekInBack,
    ekOutBack,
    ekInOutBack,
    ekInElastic,
    ekOutElastic,
    ekInOutElastic,
    ekInBounce,
    ekOutBounce,
    ekInOutBounce
  );

  /// <summary>Converts an easing curve kind to an English display name.</summary>
  TEaseKindHelper = record helper for TEaseKind
    /// <summary>Human-readable name (for design-time lists and logs).</summary>
    function ToString: string;
  end;

/// <summary>Applies the easing curve to the progress.</summary>
/// <param name="AKind">Curve to apply.</param>
/// <param name="AT">Linear progress. Clamped if outside 0..1.</param>
/// <returns>Transformed progress.</returns>
/// <remarks>
///   Warning: the <c>ekInBack</c> and <c>ekOutElastic</c> families give values outside 0..1 (overshoot and sag
///   are the essence of the effect). When the result is used directly for coordinates or colors, the caller must
///   allow for the range: colors are safe because <see cref="LerpColor"/> clamps internally.
/// </remarks>
function ApplyEase(AKind: TEaseKind; AT: Single): Single;

/// <summary>Linearly interpolates two values.</summary>
/// <param name="AFrom">Start value.</param>
/// <param name="ATo">End value.</param>
/// <param name="AT">Progress (no range limit: so overshoot easing passes through).</param>
function LerpSingle(AFrom, ATo, AT: Single): Single; inline;

/// <summary>Linearly interpolates two integers (rounded). Returns AFrom if AT is NaN.</summary>
function LerpInt(AFrom, ATo: Integer; AT: Single): Integer;

/// <summary>Linearly interpolates two bytes (clamped to 0..255). Returns AFrom if AT is NaN.</summary>
/// <remarks>Used for byte properties like <c>Opacity</c>.</remarks>
function LerpByte(AFrom, ATo: Byte; AT: Single): Byte;

/// <summary>Interpolates two colors channel by channel.</summary>
/// <param name="AFrom">Start color. If <c>clNone</c>, treated as a transparent form of the end color.</param>
/// <param name="ATo">End color.</param>
/// <param name="AT">Progress. Clamped to 0..1.</param>
/// <returns>Interpolated color.</returns>
/// <remarks>
///   <para>Warning: system colors are resolved first: values like <c>clBtnFace</c> are indexes, not RGB, and
///   mixing them as they are gives a wrong color (through <c>ColorToRGB</c>).</para>
///
///   <para>Warning: it is linear interpolation in sRGB. Gamma correction makes the intermediate color more
///   natural, but for close colors such as UI state transitions there is almost no difference and only cost.</para>
/// </remarks>
function LerpColor(AFrom, ATo: TColor; AT: Single): TColor;

/// <summary>Interpolates each edge of two rectangles.</summary>
function LerpRect(const AFrom, ATo: TRect; AT: Single): TRect;

/// <summary>Interpolates two points.</summary>
function LerpPoint(const AFrom, ATo: TPoint; AT: Single): TPoint;

type
  /// <summary>
  ///   One keyframe: the value is <see cref="Value"/> at the point <see cref="Time"/> of the whole duration.
  /// </summary>
  /// <remarks>
  ///   <see cref="Ease"/> applies to the section from the previous frame to this frame: the first frame's Ease
  ///   is unused because it has no preceding section.
  /// </remarks>
  TAnimKeyframe = record
    /// <summary>Position within the whole duration (0..1). Must be given in ascending order.</summary>
    Time: Single;
    /// <summary>Value at this point.</summary>
    Value: Single;
    /// <summary>Easing from the previous frame to here.</summary>
    Ease: TEaseKind;
  end;

/// <summary>Makes one keyframe.</summary>
/// <param name="ATime">Position within the whole duration (0..1).</param>
/// <param name="AValue">Value at this point.</param>
/// <param name="AEase">Easing from the previous frame to here.</param>
function Keyframe(ATime, AValue: Single; AEase: TEaseKind = ekLinear): TAnimKeyframe;

/// <summary>
///   Gets the keyframe value at progress <paramref name="AT"/>.
/// </summary>
/// <param name="AFrames">Keyframes in ascending Time order. Returns 0 if empty.</param>
/// <param name="AT">Progress (0..1). Usually pass what the engine gave.</param>
/// <remarks>
///   Warning: using it with engine easing on applies easing twice: with keyframes keep the engine side at
///   <c>ekLinear</c> and give the curve through each frame's <c>Ease</c>.
///
///   Outside the range (before the first frame or after the last) it is clipped to the end values.
/// </remarks>
function EvalKeyframes(const AFrames: TArray<TAnimKeyframe>; AT: Single): Single;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  Winapi.Windows;   { RGB / GetRValue 계열, GetSysColor — 아래 ToRGBColor }
{$ENDREGION}

const
  { ekBack 계열의 되튐 세기. 표준 easing 표(Penner)의 관례값. }
  BACK_OVERSHOOT = 1.70158;
  { ekElastic 계열의 진동 주기. }
  { 주의: (10t − 0.75) 꼴의 탄성 식에 맞는 주기는 2π/3 이다 — 펜너 식의 0.3 주기(2π/0.3)를 섞으면 열 배 빠르게 떨려
    용수철이 아니라 떨림으로 보였다(OutElastic(0.1) 이 1.25 가 아니라 0.57). }
  ELASTIC_PERIOD = 3;

{$REGION '이징'}

/// <summary>0..1 로 자른다. NaN 은 0 으로 본다.</summary>
function Clamp01(AT: Single): Single; inline;
begin
  { 주의: NaN 은 어느 비교에도 걸리지 않고 그대로 나가, 받는 쪽의 Round 가 EInvalidOp 를 던진다. }
  if IsNan(AT) or (AT < 0) then
  begin
    Exit(0);
  end;

  if AT > 1 then
  begin
    Exit(1);
  end;

  Result := AT;
end;

/// <summary>튀어 오르는 감속(ekOutBounce 의 본체). In/InOut 이 이 함수를 뒤집어 쓴다.</summary>
function EaseOutBounce(AT: Single): Single;
const
  N1 = 7.5625;
  D1 = 2.75;
begin
  if AT < 1 / D1 then
  begin
    Exit(N1 * AT * AT);
  end;

  if AT < 2 / D1 then
  begin
    var LT := AT - 1.5 / D1;

    Exit(N1 * LT * LT + 0.75);
  end;

  if AT < 2.5 / D1 then
  begin
    var LT := AT - 2.25 / D1;

    Exit(N1 * LT * LT + 0.9375);
  end;

  var LT := AT - 2.625 / D1;
  Result := N1 * LT * LT + 0.984375;
end;

function ApplyEase(AKind: TEaseKind; AT: Single): Single;
begin
  var LT := Clamp01(AT);

  { 양 끝은 곡선과 무관하게 정확히 0·1 이어야 한다 — 되튐 계열이 끝에서 미세하게 어긋나면
    "다 끝났는데 1px 남는" 증상이 된다. }
  if LT <= 0 then
  begin
    Exit(0);
  end;

  if LT >= 1 then
  begin
    Exit(1);
  end;

  case AKind of
    ekLinear:
      begin
        Result := LT;
      end;

    ekInQuad:
      begin
        Result := LT * LT;
      end;
    ekOutQuad:
      begin
        Result := 1 - Sqr(1 - LT);
      end;
    ekInOutQuad:
      begin
        if LT < 0.5 then
        begin
          Result := 2 * Sqr(LT);
        end
        else
        begin
          Result := 1 - Sqr(-2 * LT + 2) / 2;
        end;
      end;

    ekInCubic:
      begin
        Result := Power(LT, 3);
      end;
    ekOutCubic:
      begin
        Result := 1 - Power(1 - LT, 3);
      end;
    ekInOutCubic:
      begin
        if LT < 0.5 then
        begin
          Result := 4 * Power(LT, 3);
        end
        else
        begin
          Result := 1 - Power(-2 * LT + 2, 3) / 2;
        end;
      end;

    ekInQuart:
      begin
        Result := Power(LT, 4);
      end;
    ekOutQuart:
      begin
        Result := 1 - Power(1 - LT, 4);
      end;
    ekInOutQuart:
      begin
        if LT < 0.5 then
        begin
          Result := 8 * Power(LT, 4);
        end
        else
        begin
          Result := 1 - Power(-2 * LT + 2, 4) / 2;
        end;
      end;

    ekInSine:
      begin
        Result := 1 - Cos(LT * Pi / 2);
      end;
    ekOutSine:
      begin
        Result := Sin(LT * Pi / 2);
      end;
    ekInOutSine:
      begin
        Result := -(Cos(Pi * LT) - 1) / 2;
      end;

    ekInExpo:
      begin
        Result := Power(2, 10 * LT - 10);
      end;
    ekOutExpo:
      begin
        Result := 1 - Power(2, -10 * LT);
      end;
    ekInOutExpo:
      begin
        if LT < 0.5 then
        begin
          Result := Power(2, 20 * LT - 10) / 2;
        end
        else
        begin
          Result := (2 - Power(2, -20 * LT + 10)) / 2;
        end;
      end;

    ekInCirc:
      begin
        Result := 1 - Sqrt(1 - Sqr(LT));
      end;
    ekOutCirc:
      begin
        Result := Sqrt(1 - Sqr(LT - 1));
      end;
    ekInOutCirc:
      begin
        if LT < 0.5 then
        begin
          Result := (1 - Sqrt(1 - Sqr(2 * LT))) / 2;
        end
        else
        begin
          Result := (Sqrt(1 - Sqr(-2 * LT + 2)) + 1) / 2;
        end;
      end;

    ekInBack:
      begin
        Result := (BACK_OVERSHOOT + 1) * Power(LT, 3) - BACK_OVERSHOOT * Sqr(LT);
      end;
    ekOutBack:
      begin
        Result := 1 + (BACK_OVERSHOOT + 1) * Power(LT - 1, 3) + BACK_OVERSHOOT * Sqr(LT - 1);
      end;
    ekInOutBack:
      begin
        var LC := BACK_OVERSHOOT * 1.525;
        if LT < 0.5 then
        begin
          Result := (Sqr(2 * LT) * ((LC + 1) * 2 * LT - LC)) / 2;
        end
        else
        begin
          Result := (Sqr(2 * LT - 2) * ((LC + 1) * (LT * 2 - 2) + LC) + 2) / 2;
        end;
      end;

    ekInElastic:
      begin
        Result := -Power(2, 10 * LT - 10) * Sin((LT * 10 - 10.75) * (2 * Pi / ELASTIC_PERIOD));
      end;
    ekOutElastic:
      begin
        Result := Power(2, -10 * LT) * Sin((LT * 10 - 0.75) * (2 * Pi / ELASTIC_PERIOD)) + 1;
      end;
    ekInOutElastic:
      begin
        var LC := 2 * Pi / 4.5;
        if LT < 0.5 then
        begin
          Result := -(Power(2, 20 * LT - 10) * Sin((20 * LT - 11.125) * LC)) / 2;
        end
        else
        begin
          Result := (Power(2, -20 * LT + 10) * Sin((20 * LT - 11.125) * LC)) / 2 + 1;
        end;
      end;

    ekInBounce:
      begin
        Result := 1 - EaseOutBounce(1 - LT);
      end;
    ekOutBounce:
      begin
        Result := EaseOutBounce(LT);
      end;
    ekInOutBounce:
      begin
        if LT < 0.5 then
        begin
          Result := (1 - EaseOutBounce(1 - 2 * LT)) / 2;
        end
        else
        begin
          Result := (1 + EaseOutBounce(2 * LT - 1)) / 2;
        end;
      end;
  else
    Result := LT;
  end;
end;

function TEaseKindHelper.ToString: string;
begin
  case Self of
    ekLinear:        Result := 'Linear';
    ekInQuad:        Result := 'In Quad';
    ekOutQuad:       Result := 'Out Quad';
    ekInOutQuad:     Result := 'InOut Quad';
    ekInCubic:       Result := 'In Cubic';
    ekOutCubic:      Result := 'Out Cubic';
    ekInOutCubic:    Result := 'InOut Cubic';
    ekInQuart:       Result := 'In Quart';
    ekOutQuart:      Result := 'Out Quart';
    ekInOutQuart:    Result := 'InOut Quart';
    ekInSine:        Result := 'In Sine';
    ekOutSine:       Result := 'Out Sine';
    ekInOutSine:     Result := 'InOut Sine';
    ekInExpo:        Result := 'In Expo';
    ekOutExpo:       Result := 'Out Expo';
    ekInOutExpo:     Result := 'InOut Expo';
    ekInCirc:        Result := 'In Circ';
    ekOutCirc:       Result := 'Out Circ';
    ekInOutCirc:     Result := 'InOut Circ';
    ekInBack:        Result := 'In Back';
    ekOutBack:       Result := 'Out Back';
    ekInOutBack:     Result := 'InOut Back';
    ekInElastic:     Result := 'In Elastic';
    ekOutElastic:    Result := 'Out Elastic';
    ekInOutElastic:  Result := 'InOut Elastic';
    ekInBounce:      Result := 'In Bounce';
    ekOutBounce:     Result := 'Out Bounce';
    ekInOutBounce:   Result := 'InOut Bounce';
  else
    Result := 'Linear';
  end;
end;

{$ENDREGION}

{$REGION '보간'}

function LerpSingle(AFrom, ATo, AT: Single): Single;
begin
  Result := AFrom + (ATo - AFrom) * AT;
end;

function LerpInt(AFrom, ATo: Integer; AT: Single): Integer;
begin
  { NaN 진행률(0/0 길이 등)은 Round 가 던진다 — 시작값에 머문다. }
  if IsNan(AT) then
  begin
    Exit(AFrom);
  end;

  Result := Round(AFrom + (ATo - AFrom) * AT);
end;

function LerpByte(AFrom, ATo: Byte; AT: Single): Byte;
begin
  if IsNan(AT) then
  begin
    Exit(AFrom);
  end;

  var LValue := Round(AFrom + (Integer(ATo) - Integer(AFrom)) * AT);

  { 되튐 이징은 0..1 을 넘나든다 — 바이트 범위로 잘라야 한다. }
  if LValue < 0 then
  begin
    Exit(0);
  end;

  if LValue > 255 then
  begin
    Exit(255);
  end;

  Result := Byte(LValue);
end;

/// <summary>
///   <c>Vcl.Graphics.ColorToRGB</c> 와 동일 동작의 자체 구현.
/// </summary>
/// <remarks>
///   주의: core(FBCore)가 vcl370 을 non-delay 로 끌고 들어오는 마지막 고리를 끊기 위해
///   이 유닛만을 위해 옮겨왔다 — <c>Winapi.Windows.GetSysColor</c> 만 있으면 되는 두 줄짜리
///   함수를 위해 <c>Vcl.Graphics</c> 전체를 링크할 이유가 없다. RTL 원본(Vcl.Graphics.pas,
///   Delphi 13.0/Studio 37.0)과 대조해 동일함을 확인했다:
///   <code>
///   function ColorToRGB(Color: TColor): Longint;
///   begin
///     if Color &lt; 0 then
///       Result := GetSysColor(Color and $000000FF) else
///       Result := Color;
///   end;
///   </code>
/// </remarks>
function ToRGBColor(AColor: TColor): Longint;
begin
  if AColor < 0 then
  begin
    Result := Winapi.Windows.GetSysColor(AColor and $000000FF);
  end
  else
  begin
    Result := AColor;
  end;
end;

function LerpColor(AFrom, ATo: TColor; AT: Single): TColor;
begin
  { 주의: clNone·clDefault 는 색이 아니다 — 문서대로 맞은편 색의 투명판으로 본다. 그대로 섞으면 clNone 은 흰색,
    clDefault 는 검정이 되어 투명에서 강조색으로 가는 호버가 먼저 하얗게 번쩍였다. }
  // clNone = $1FFFFFFF, clDefault = $20000000 — 이 유닛은 Vcl.Graphics 를 물지 않는다.
  if (AFrom = TColor($1FFFFFFF)) or (AFrom = TColor($20000000)) then
    AFrom := ATo;
  if (ATo = TColor($1FFFFFFF)) or (ATo = TColor($20000000)) then
    ATo := AFrom;

  { 주의: 시스템 색(clBtnFace 등)은 인덱스라 그대로 섞으면 엉뚱한 색이 된다. }
  var LFrom := ToRGBColor(AFrom);
  var LTo := ToRGBColor(ATo);

  var LT := Clamp01(AT);

  var LR := LerpByte(GetRValue(LFrom), GetRValue(LTo), LT);
  var LG := LerpByte(GetGValue(LFrom), GetGValue(LTo), LT);
  var LB := LerpByte(GetBValue(LFrom), GetBValue(LTo), LT);

  Result := TColor(RGB(LR, LG, LB));
end;

function LerpRect(const AFrom, ATo: TRect; AT: Single): TRect;
begin
  Result.Left := LerpInt(AFrom.Left, ATo.Left, AT);
  Result.Top := LerpInt(AFrom.Top, ATo.Top, AT);
  Result.Right := LerpInt(AFrom.Right, ATo.Right, AT);
  Result.Bottom := LerpInt(AFrom.Bottom, ATo.Bottom, AT);
end;

function LerpPoint(const AFrom, ATo: TPoint; AT: Single): TPoint;
begin
  Result.X := LerpInt(AFrom.X, ATo.X, AT);
  Result.Y := LerpInt(AFrom.Y, ATo.Y, AT);
end;

{$ENDREGION}

{$REGION '키프레임'}

function Keyframe(ATime, AValue: Single; AEase: TEaseKind): TAnimKeyframe;
begin
  Result.Time := ATime;
  Result.Value := AValue;
  Result.Ease := AEase;
end;

function EvalKeyframes(const AFrames: TArray<TAnimKeyframe>; AT: Single): Single;
begin
  if Length(AFrames) = 0 then
  begin
    Exit(0);
  end;

  var LLast := High(AFrames);

  { 범위 밖은 양 끝 값으로 자른다 — 프레임이 0/1 에서 시작·끝나지 않아도 값이 튀지 않는다. }
  if (LLast = 0) or (AT <= AFrames[0].Time) then
  begin
    Exit(AFrames[0].Value);
  end;

  if AT >= AFrames[LLast].Time then
  begin
    Exit(AFrames[LLast].Value);
  end;

  for var I := 1 to LLast do
  begin
    if AT > AFrames[I].Time then
    begin
      Continue;
    end;

    var LSpan := AFrames[I].Time - AFrames[I - 1].Time;

    { 같은 시각에 두 프레임이 있으면(계단식 변화) 뒤쪽 값으로 바로 넘어간다. }
    if LSpan <= 0 then
    begin
      Exit(AFrames[I].Value);
    end;

    Exit(LerpSingle(AFrames[I - 1].Value, AFrames[I].Value,
      ApplyEase(AFrames[I].Ease, (AT - AFrames[I - 1].Time) / LSpan)));
  end;

  Result := AFrames[LLast].Value;
end;

{$ENDREGION}

end.
