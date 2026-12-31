/// <summary>
///   Common layout and renderer for slider decorations (title, current value, spin buttons, ticks).
///   <c>TSlider</c> and <c>TRangeSlider</c> go through the same code and use the same vocabulary.
/// </summary>
/// <remarks>
///   Warning: if the two controls implemented it separately, property names and margins would diverge: in fact ticks
///   existed only in <c>TRangeSlider</c>, not in <c>TSlider</c>. Gathering layout computation in one place also
///   gives the benefit that rendering and hit testing see the same rectangles
///   (the same judgment as <see cref="TGroupTitleRenderer"/>).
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
  /// <summary>Where to put the title.</summary>
  TSliderCaptionPos = (
    /// No title.
    scpNone,
    /// Line above the track.
    scpTop,
    /// Left of the track.
    scpLeft
  );

  /// <summary>
  ///   Slider orientation. A vocabulary shared by <c>TSlider</c> and <c>TRangeSlider</c>
  ///   (for both controls to use the same type under the same name there must be only one, in a common unit).
  /// </summary>
  TSliderOrientation = (
    sldHorizontal,
    sldVertical
  );

  /// <summary>
  ///   Kind of labels at both ends of the track (left/right if horizontal, top/bottom if vertical).
  /// </summary>
  TSliderLabelMode = (
    /// No label (default): same as existing screens.
    slmNone,
    /// Shows minimum and maximum fixed at the two ends (horizontal: left = min, right = max; vertical: top = max, bottom =
/// min).
    slmMinMax,
    /// Shows the currently selected value at the track end (right if horizontal, bottom if vertical).
    slmValue
  );

  /// <summary>Where to show the current value.</summary>
  /// <remarks>
  ///   Warning: a fixed cell makes the eye jump. With the value at the track end you must move your gaze from
  ///   the thumb to the label, and with several sliders must check again which value is which.
  ///   <c>svpThumb</c> attaches the value below the thumb so it moves together, with no such movement.
  /// </remarks>
  TSliderValuePos = (
    /// <summary>Fixed cell to the right of the track (below, if vertical): the existing look.</summary>
    svpRight,
    /// <summary>Bubble below the thumb. Its tail points to the thumb and it moves with the value.</summary>
    svpThumb,
    /// <summary>The same bubble, but appearing only while dragging.</summary>
    /// <remarks>
    ///   Warning: normally it takes no space at all. <c>svpThumb</c> is always shown and competes for space
    ///   with the tick value row (hence adjustments like <c>Compact</c> and overlapping), while one wants the
    ///   exact number while changing the value.
    ///   It disappears when the drag ends, so it does not compete with ticks even in a dense settings window.
    ///   Warning: it does not appear for keyboard or wheel changes: exactly as the name "while dragging" says.
    ///     If you need those too, use <c>svpRight</c> along with it.
    /// </remarks>
    svpDrag
  );

  /// <summary>The direction the pointer tip faces in the drag value bubble.</summary>
  /// <remarks>
  ///   Warning: the box is attached opposite the tip: if the tip points up, the box is below.
  ///   Warning: <c>vtdAuto</c> chooses by looking at room below on screen. A slider on the bottom row of the screen
  ///     has no room for a box below, so it flips upward.
  /// </remarks>
  TValueTipDir = (
    /// <summary>The tip points up and the box appears below (default).</summary>
    vtdUp,
    /// <summary>The tip points down and the box appears above.</summary>
    vtdDown,
    /// <summary>Chooses by looking at the room.</summary>
    vtdAuto
  );

  /// <summary>Bundle of inputs needed for decoration rendering.</summary>
  TSliderDecorParams = record
    /// <summary>Title text.</summary>
    Caption: string;
    /// <summary>Title position.</summary>
    CaptionPos: TSliderCaptionPos;
    /// <summary>Whether to show the current value.</summary>
    ShowValue: Boolean;
    /// <summary>Where to put the current value (default <c>svpRight</c> = existing look).</summary>
    ValuePos: TSliderValuePos;
    /// <summary>Bubble background color (<c>svpThumb</c> only).</summary>
    ValueBg: TColor;
    /// <summary>Bubble border color (<c>svpThumb</c> only).</summary>
    ValueBorder: TColor;
    /// <summary>Bubble text color (<c>svpThumb</c> only). Kept separate from <c>TextColor</c>: the background
/// differs.</summary>
    ValueFg: TColor;
    /// <summary>Current value string to show (the caller applies formatting and passes it).</summary>
    ValueText: string;
    /// <summary>Kind of labels at both track ends (none/min-max/current value).</summary>
    LabelMode: TSliderLabelMode;
    /// <summary>Whether to put −/+ buttons on both sides of the track.</summary>
    ShowSpinButtons: Boolean;
    /// <summary>Which of the −/+ buttons the mouse is over: -1 none, 0 = − (down), 1 = + (up).</summary>
    /// <remarks>
    ///   Warning: if pressing gives no reaction, one thinks it was not pressed.
    ///   Drawing −/+ as glyphs only means the screen does not move at all when pressed:
    ///   the value changes but there is no way to confirm the press, so the user presses again.
    /// </remarks>
    SpinHot: Integer;
    /// <summary>Which of the −/+ buttons is pressed now: -1 none, 0 = −, 1 = +.</summary>
    SpinPressed: Integer;
    /// <summary>Whether to show ticks.</summary>
    ShowTicks: Boolean;
    /// <summary>Whether to show tick value labels.</summary>
    ShowTickLabels: Boolean;
    /// <summary>Number of major tick intervals (tick count is this + 1).</summary>
    TickCount: Integer;
    /// <summary>Number of minor ticks between major ticks. None if 0.</summary>
    SubTickCount: Integer;
    /// <summary>Title and value text color.</summary>
    TextColor: TColor;
    /// <summary>Tick color.</summary>
    TickColor: TColor;
    /// <summary>Draws with a short height: reduces the minimum height.</summary>
    /// <remarks>
    ///   Warning: one slider is used with two heights. On screens with dense rows like a settings
    ///   window, ticks and bubble each take a band, so one row eats two rows' worth.
    ///   <c>Compact</c> (1) attaches tick lines to the track, (2) removes the bubble's tail and (3) lays
    ///   that box over the tick value row: these three bring it down to one row.
    ///   Warning: off by default. Heights of screens already in use must not change silently.
    /// </remarks>
    Compact: Boolean;
    /// <summary>Text color of tick values. <see cref="TextColor"/> if <c>clNone</c>.</summary>
    /// <remarks>
    ///   Warning: drawn in the body text color, ticks read like content. Tick values are ruler markings, so
    ///   they should be readable but not stand out: with the same weight as title and value, the slider looks
    ///   like a pile of numbers.
    /// </remarks>
    TickLabelColor: TColor;
    /// <summary>Margin left at both track ends (px, already DPI applied).</summary>
    /// <remarks>
    ///   Warning: needed for ticks to line up with the thumb. The thumb moves only inside the margin (so it is
    ///   not clipped at the ends), and spreading ticks evenly over the whole band would make two coordinate systems
    ///   so the thumb center drifts off the tick line: the mismatch is small toward the middle and unnoticed,
    ///   then widens at the ends. If 0, spread over the whole band.
    /// </remarks>
    TrackMargin: Integer;
    /// <summary>Button glyph and border color.</summary>
    ButtonColor: TColor;
    /// <summary>Font name.</summary>
    FontName: string;
    /// <summary>Font size (pt).</summary>
    FontSize: Integer;
    /// <summary>Current DPI (96=100%).</summary>
    PPI: Integer;
    /// <summary>Whether horizontal. If vertical, the title is above and the value below.</summary>
    Horizontal: Boolean;
    /// <summary>Tip direction of the drag bubble (used only when <c>ValuePos = svpDrag</c>).</summary>
    ValueTipDir: TValueTipDir;
  end;

  /// <summary>Layout result. An empty rectangle (<c>IsEmpty</c>) means that element is absent.</summary>
  TSliderDecorLayout = record
    /// <summary>What remains after decorations: the area for track and thumb.</summary>
    Track: TRect;
    /// <summary>Title area.</summary>
    Caption: TRect;
    /// <summary>Current value area.</summary>
    Value: TRect;
    /// <summary>End label on the track start side (left if horizontal, top if vertical). Filled only for
/// <c>slmMinMax</c>.</summary>
    LeadLabel: TRect;
    /// <summary>End label on the track end side (right if horizontal, bottom if vertical).</summary>
    TrailLabel: TRect;
    /// <summary>− button.</summary>
    SpinDown: TRect;
    /// <summary>+ button.</summary>
    SpinUp: TRect;
    /// <summary>Tick (+ label) band.</summary>
    TickBand: TRect;
    /// <summary>Bubble position below the thumb (filled only for <c>svpThumb</c>). Height includes the tail.</summary>
    /// <remarks>
    ///   Warning: the horizontal position is not held here: only the control knows where the thumb is.
    ///   Pass the thumb center x separately to <see cref="TSliderDecor.PaintValueBubble"/>.
    /// </remarks>
    ValueBubble: TRect;
  end;

  /// <summary>Slider decoration layout and rendering. A collection of stateless class methods.</summary>
  TSliderDecor = class
  public
    /// <summary>
    ///   Places the decoration elements and returns the remaining track area.
    /// </summary>
    /// <param name="AD2D">Canvas for text measurement. If nil, default values are used instead of font-based
    /// measurement.</param>
    /// <param name="ABounds">Control client area.</param>
    /// <param name="AParams">Decoration inputs.</param>
    /// <returns>Rectangle of each element and the remaining track area.</returns>
    class function  Layout(AD2D: TD2DCanvas; const ABounds: TRect;
      const AParams: TSliderDecorParams): TSliderDecorLayout; static;
    /// <summary>
    ///   Draws title, current value, buttons and ticks according to the <see cref="Layout"/> result.
    ///   It does not draw the track or thumb: that is each control's job.
    /// </summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="ALayout">Layout result.</param>
    /// <param name="AParams">Decoration inputs.</param>
    /// <param name="AMin">Value lower bound (for tick label computation).</param>
    /// <param name="AMax">Value upper bound (for tick label computation).</param>
    class procedure Paint(AD2D: TD2DCanvas; const ALayout: TSliderDecorLayout;
      const AParams: TSliderDecorParams; AMin, AMax: Integer); static;
    /// <summary>Draws the value bubble below the thumb (<c>ValuePos = svpThumb</c>).</summary>
    /// <param name="ABubble">Position set up by <see cref="Layout"/>. Nothing is done if empty.</param>
    /// <param name="ACenterX">Horizontal coordinate of the thumb center. The bubble follows this value.</param>
    /// <param name="AText">Value string to show (formatting already applied by the caller).</param>
    /// <remarks>
    ///   Warning: the bubble is pushed left or right so it does not leave the control: if the box were clipped
    ///   when the value reaches an end, the value could not be read just then. The tail is not pushed and stays at
    ///   the thumb: pushing the tail along would blur which thumb it points to.
    /// </remarks>
    /// <param name="ATailA">Position for the tail. If <c>-1</c>, one at <c>ACenterX</c>.</param>
    /// <param name="ATailB">
    ///   Second tail position. Used when showing two values merged in one box
    ///   (when the two handles of a range slider are together). Not drawn if <c>-1</c>.
    /// </param>
    class procedure PaintValueBubble(AD2D: TD2DCanvas; const ABubble: TRect;
      ACenterX: Integer; const AText: string; const AParams: TSliderDecorParams;
      ATailA: Integer = -1; ATailB: Integer = -1); static;
    /// <summary>
    ///   Shows the value bubble appearing outside the control while dragging (<c>ValuePos = svpDrag</c>).
    /// </summary>
    /// <param name="ATip">Popup held by the caller. Created here if <c>nil</c>.</param>
    /// <param name="AAnchorScreen">Thumb rectangle in screen coordinates. The box appears below it
    ///   with the tip pointing up at the thumb.</param>
    /// <param name="AText">Value string to show. Hidden if empty.</param>
    /// <remarks>
    ///   Warning: only outside the control does it take its full shape. In dense rows like a settings window
    ///   there is no room to draw the tail inside the control (see the comment in <see cref="Layout"/>).
    ///   Warning: it does not disappear on its own: be sure to call <see cref="HideDragValue"/>.
    ///     Not only where the drag ends (<c>MouseUp</c>) but also when the control goes away.
    ///     The popup is a top-level window, so it stays on screen even if the parent disappears.
    ///   Warning: it does not steal focus (<c>WS_EX_NOACTIVATE</c>): the dragging hand must not be released.
    /// </remarks>
    class procedure ShowDragValue(var ATip: TBalloonTip; const AAnchorScreen: TRect;
      const AText: string; const AParams: TSliderDecorParams); static;
    /// <summary>Hides the drag bubble. The popup object is kept (reused at the next drag).</summary>
    class procedure HideDragValue(var ATip: TBalloonTip); static;
    /// <summary>Width (px) of the bubble box holding that string. Used for overlap checking.</summary>
    /// <remarks>
    ///   Warning: the drawing side and the measuring side must use the same formula: if it is judged
    ///   "overlapping" with the width measured here but the box actually drawn is wider, two boxes decided not to be
    ///   merged are drawn overlapping.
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
