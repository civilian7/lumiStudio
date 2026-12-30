/// <summary>
///   Range slider control. Two handles select a minimum/maximum range.
/// </summary>
unit Vcl.RangeSlider;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Messages,   { TMessage, CM_MOUSELEAVE: clears the hover when leaving the control }
  Vcl.WinControls,
  Vcl.Color,
  Vcl.BalloonTip,   { TBalloonTip: drag balloon of svpDrag (popup outside the control) }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.SliderDecor,   { Decoration vocabulary (caption, current value, ± buttons, ticks), shared with TSlider }
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.UIAutomation;   { UIA_RangeValueValuePropertyId · UIA_ValueValuePropertyId }
{$ENDREGION}

resourcestring
  { Names used when assistive technology points at and reads the two ends. Warning: they are translation targets,
    so not literals; if what the screen reader says does not match the screen language, it cannot be understood. }
  SRangeSliderLowName = '시작';
  SRangeSliderHighName = '끝';

type
  /// <summary>
  ///   The handle being dragged
  /// </summary>
  TRangeThumb = (
    rtNone,
    rtLow,
    rtHigh,
    /// <summary>The selected span itself, moved as a whole keeping its width.</summary>
    rtBand
  );

  /// <summary>
  ///   RangeSlider handle (thumb) shape
  /// </summary>
  /// <remarks>
  ///   Warning: a range boundary is not a "point" but a "place". In knobs straddling the track
  ///   (<c>tsRoundRect</c>, <c>tsCircle</c>, <c>tsRect</c>, <c>tsDiamond</c>) the center of the body is the
  ///   value, so the eye cannot tell where the span reaches; especially when the two values are close, the two
  ///   knobs stick together and smudge the boundary.
  ///   With <c>tsMarker</c> and <c>tsBeam</c> the place pointed at is itself the value, so there is no such
  ///   problem.
  /// </remarks>
  TRangeThumbShape = (
    tsRoundRect,
    tsCircle,
    tsRect,
    tsDiamond,
    /// <summary>A downward-pointing triangle sitting on the track (leftward if vertical). The tip is the
/// value.</summary>
    tsMarker,
    /// <summary>A thin beam crossing the track. Like a range handle in an editor, the boundary line is the
/// value.</summary>
    tsBeam
  );

  /// <summary>
  ///   Themed range slider. Highlights the span between the two handles LowValue/HighValue.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TRangeSlider = class(TCustomControl, IAccessibleControl)
  private
    FDragging: TRangeThumb;
    /// <summary>The handle under the mouse. Used only for hover display (unrelated to dragging).</summary>
    FHoverThumb: TRangeThumb;
    /// <summary>The value balloon shown while dragging (<c>svpDrag</c>). Created on first use.</summary>
    FDragTip: TBalloonTip;

    { Basis of span dragging (rtBand): the value and both ends at the moment of pressing. The delta must be measured
      as a value so the difference in coordinate direction between horizontal/vertical needs no separate handling. }
    FDragAnchor: Integer;
    FDragLow: Integer;
    FDragHigh: Integer;

    FHighValue: Integer;
    FLowValue: Integer;
    FMax: Integer;
    FMin: Integer;
    FMinSpan: Integer;
    FOrientation: TSliderOrientation;
    FShowTickLabels: Boolean;
    FShowTicks: Boolean;
    FThumbShape: TRangeThumbShape;
    FTickColor: TColor;
    FTickCount: Integer;

    { Decorations: the same vocabulary as TSlider. Rendered by Vcl.SliderDecor. }
    FCaptionPos: TSliderCaptionPos;
    FLastThumb: TRangeThumb;   { Target the ± buttons move (the last handle touched) }
    FShowSpinButtons: Boolean;
    FShowValue: Boolean;
    FSubTickCount: Integer;
    FValuePos: TSliderValuePos;
    FValueTipDir: TValueTipDir;
    FValueFormat: string;

    { Previous values for UIA change notification: not sent if the same. }
    FUIARangeLast: Double;
    FUIAValueLast: string;

    FOnChange: TNotifyEvent;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DoChange;
    procedure DrawThumb(const ARect: TRect; AHot: Boolean);
    /// <summary>Takes the handle nearest the cursor as <see cref="FHoverThumb"/>.</summary>
    procedure UpdateHoverThumb(AX, AY: Integer);
    /// <summary>Converts a 96 DPI logical value to pixels at the current DPI.</summary>
    function  Scaled(AValue: Integer): Integer; inline;
    /// <summary>Computes the value back from the click point. Uses x or y depending on the orientation.</summary>
    function  PosFromPoint(AX, AY: Integer): Integer;
    procedure SetHighValue(AValue: Integer);
    procedure SetLowValue(AValue: Integer);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetMinSpan(AValue: Integer);
    /// <summary>Moves the span keeping its width. ANewAnchor is the value the mouse points at now.</summary>
    procedure MoveBandTo(ANewAnchor: Integer);
    /// <summary>Starts a transition animation for the current state.</summary>
    procedure UpdateVisualState;
    procedure SetOrientation(AValue: TSliderOrientation);
    procedure SetShowTickLabels(AValue: Boolean);
    procedure SetShowTicks(AValue: Boolean);
    procedure SetThumbShape(AValue: TRangeThumbShape);
    procedure SetTickColor(AValue: TColor);
    procedure SetTickCount(AValue: Integer);
    /// <summary>Main axis coordinate (x if horizontal, y if vertical). Uses the same flip rule as
/// TSlider.ThumbRect.</summary>
    function  ThumbPos(AValue: Integer): Integer;
    /// <summary>Decoration render input. Fills the same record as TSlider.</summary>
    function  DecorParams: TSliderDecorParams;
    /// <summary>The track area without decorations. Paint, PosFromPoint and ThumbPos all use it.</summary>
    function  TrackBounds: TRect;
    /// <summary>Current span display string (ValueFormat applied).</summary>
    function  ValueText: string;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetCaptionPos(AValue: TSliderCaptionPos);
    procedure SetShowSpinButtons(AValue: Boolean);
    procedure SetShowValue(AValue: Boolean);
    procedure SetSubTickCount(AValue: Integer);
    procedure SetValueFormat(const AValue: string);
    procedure SetValuePos(AValue: TSliderValuePos);
    procedure SetValueTipDir(AValue: TValueTipDir);
    /// <summary>Draws the two value balloons. If they touch, they are merged into one box.</summary>
    procedure PaintValueBubbles(const ADecor: TSliderDecorLayout;
      const AParams: TSliderDecorParams);
    /// <summary>Shows or hides the drag balloon according to the current state (<c>svpDrag</c>).</summary>
    procedure UpdateDragTip;
    function  IsValueFormatStored: Boolean;
  protected
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;

    { IAccessibleControl: to convey a control with two values through patterns that hold one value, three
      routes are used: (1) <c>upValue</c> for the whole span ("40 ~ 60"), (2) <c>upRangeValue</c> for the last
      handle touched (with minimum, maximum and increment), (3) <c>UIAElements</c> for the two ends as child
      elements ("Start", "End").
      Warning: with one route alone something is bound not to reach: with only (2), adjusting High may make no
      change for a screen reader. }
    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into the own caption.</summary>
    /// <param name="AValue">The text to show (the slider's name label).</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: the ancestor <c>TCustomControl</c> answers that it takes no text; without this override
    ///   <c>AddControl</c> raises <c>EControlError</c> saying it does not take text.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    /// <summary>
    ///   Upper handle value (LowValue to Max)
    /// </summary>
    property HighValue: Integer read FHighValue write SetHighValue default 80;
    /// <summary>
    ///   Lower handle value (Min to HighValue)
    /// </summary>
    property LowValue: Integer read FLowValue write SetLowValue default 20;
    /// <summary>
    ///   Maximum
    /// </summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>
    ///   Minimum
    /// </summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>Minimum gap always left between the two values. Default 0 (they can touch).</summary>
    /// <remarks>
    ///   Warning: with 0 the span can become 0, and then the two handles overlap completely and one cannot
    ///   tell which was grabbed. Screens with a meaningful lower bound, such as "at least 1 night" or
    ///   "at least 10 minutes", must set it.
    /// </remarks>
    property MinSpan: Integer read FMinSpan write SetMinSpan default 0;
    /// <summary>
    ///   Orientation (default horizontal). If vertical, the bottom is the minimum and the top the maximum: the same
    ///   rule as <c>TSlider.Orientation</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: changing the orientation does not swap <c>Width</c>/<c>Height</c> automatically; for vertical use,
    ///   make it narrow and tall.
    /// </remarks>
    property Orientation: TSliderOrientation read FOrientation write SetOrientation default sldHorizontal;

    /// <summary>Whether to show ticks (default False). When on, ticks are drawn below the track.</summary>
    property ShowTicks: Boolean read FShowTicks write SetShowTicks default False;
    /// <summary>
    ///   Whether to show value labels below the ticks (default False). Ignored if <see cref="ShowTicks"/> is off.
    /// </summary>
    property ShowTickLabels: Boolean read FShowTickLabels write SetShowTickLabels default False;
    /// <summary>
    ///   Number of tick intervals (default 10). One more tick than this is actually drawn (both ends
    ///   included).
    /// </summary>
    /// <remarks>Warning: values below 1 are corrected to 1; 0 would divide by zero.</remarks>
    property TickCount: Integer read FTickCount write SetTickCount default 10;
    /// <summary>Tick color. With <c>clNone</c> (default), <c>Theme('text.secondary')</c>.</summary>
    property TickColor: TColor read FTickColor write SetTickColor default clNone;
    /// <summary>Number of minor ticks between major ticks. Default 0 (none).</summary>
    property SubTickCount: Integer read FSubTickCount write SetSubTickCount default 0;
    /// <summary>Title placed beside or above the track. Not shown if empty.</summary>
    property Caption;
    /// <summary>Title position (none/top/left). Default <c>scpTop</c>.</summary>
    property CaptionPos: TSliderCaptionPos read FCaptionPos write SetCaptionPos default scpTop;
    /// <summary>Whether to put −/+ buttons at both sides of the track. Default False. They move the last handle
/// touched.</summary>
    property ShowSpinButtons: Boolean read FShowSpinButtons write SetShowSpinButtons default False;
    /// <summary>Whether to show the current span on the right. Default False.</summary>
    property ShowValue: Boolean read FShowValue write SetShowValue default False;
    /// <summary>
    ///   Span display format. The arguments are two integers (low value, high value). Default
    ///   <c>'%d ~ %d'</c>.
    /// </summary>
    property ValueFormat: string read FValueFormat write SetValueFormat stored IsValueFormatStored;
    /// <summary>Where the current value goes (default <c>svpRight</c> = fixed cell right of the track).</summary>
    /// <remarks>
    ///   <para><c>svpThumb</c> attaches the two values as balloons under each handle.</para>
    ///   <para>Warning: when they come close enough to overlap, the two balloons merge into one box
    ///   (<c>40 ~ 60</c>): left overlapped, the numbers hide each other and neither can be read, and pushing them
    ///   apart makes the box point somewhere other than the value. The merged box has two tails, so which
    ///   handle each value belongs to still shows.</para>
    ///   <para>Warning: meaningful only horizontally; a vertical handle moves up and down, so a box fixed below
    ///   cannot follow.</para>
    ///   <para>Warning: <c>svpDrag</c> is the same balloon but appears only while dragging.
    ///   The height concern above disappears entirely: normally it uses no row, and it rides over the ticks only at
    ///   the moment the exact number matters (while changing the value), then goes away.
    ///   Warning: <c>ShowValue</c> must be on too; changing only this property does nothing
    ///     (it defaults to <c>False</c>).
    ///   Warning: it does not appear when changing with the keyboard or wheel.</para>
    /// </remarks>
    property ValuePos: TSliderValuePos read FValuePos write SetValuePos default svpRight;
    /// <summary>Direction of the drag value balloon's point (used only with <c>ValuePos = svpDrag</c>).</summary>
    /// <remarks>
    ///   Warning: the box sits opposite the point: the default <c>vtdUp</c> points up and the box appears
    ///   below the thumb.
    ///   Warning: for a slider at the bottom of a window the box covers the next row, so <c>vtdDown</c> is better.
    /// </remarks>
    property ValueTipDir: TValueTipDir read FValueTipDir write SetValueTipDir default vtdUp;
    /// <summary>Thumb shape (default rounded rectangle).</summary>
    property ThumbShape: TRangeThumbShape read FThumbShape write SetThumbShape default tsRoundRect;

    /// <summary>
    ///   Occurs on value change
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    /// <summary>Warning: the default is True: this control sits on top of the background and is not the background.
    ///   Leaving the ancestor's default (False) leaves a differently colored square just where this control is
    ///   whenever the parent paints with a token other than <c>Theme('bg')</c>.</summary>
    property Transparent default True;  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Vcl.Style,
  System.Lang;
{$ENDREGION}

{ 주의: 96 DPI 기준 <b>논리값</b>이다. 그대로 쓰면 고DPI 에서 크기가 안 따라오므로
  반드시 Scaled() 를 거쳐 현재 DPI 로 환산해 사용한다(CLAUDE.md High-DPI 규칙). }
const
  CMargin = 10;
  CTrackH = 4;
  CThumbW = 12;
  CThumbH = 16;
  CMarkerW = 11;   { tsMarker 밑변 }
  CMarkerH = 7;    { tsMarker 높이 — 꼭짓점이 트랙에 닿는다 }
  CBeamW = 3;      { tsBeam 두께 }
  CBeamOver = 5;   { tsBeam 이 트랙 밖으로 나가는 길이(한쪽) }
  CGrab = 9;       { 핸들을 잡은 것으로 볼 거리 - 이 밖이라야 구간 드래그가 된다 }

{$REGION 'TRangeSlider'}

function TRangeSlider.IsValueFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FValueFormat = '%d ~ %d');
end;

constructor TRangeSlider.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  { 주의: <b>TabStop 을 켠다</b> — DoEnter/DoExit 는 포커스를 받을 것을 전제로 짜여 있어,
    끄면 그 코드가 한 번도 불리지 않는다. 자매인 TSlider 도 TabStop := True 다. }
  TabStop := True;

  FDragging := rtNone;
  FHoverThumb := rtNone;
  FMin := 0;
  FMax := 100;
  FLowValue := 20;
  FHighValue := 80;
  FOrientation := sldHorizontal;   { 기존 화면은 전부 가로였다 — 기본값을 바꾸지 않는다. }
  FThumbShape := tsRoundRect;
  FShowTicks := False;
  FShowTickLabels := False;
  FTickCount := 10;
  FTickColor := clNone;

  { 장식은 전부 꺼진 상태가 기본 — 켜지 않으면 트랙+핸들만 그린다. }
  FCaptionPos := scpTop;
  FLastThumb := rtHigh;
  FShowSpinButtons := False;
  FShowValue := False;
  FSubTickCount := 0;
  FValueFormat := '%d ~ %d';

  Width := 220;
  Height := 28;
end;

function TRangeSlider.ValueText: string;
begin
  if FValueFormat = '' then
  begin
    Result := Format('%d ~ %d', [FLowValue, FHighValue]);
    Exit;
  end;

  { 서식이 인자와 안 맞아도 컨트롤이 죽으면 안 된다 — 실패하면 기본 형태로 보여 준다. }
  try
    Result := Format(FValueFormat, [FLowValue, FHighValue]);
  except
    on E: EConvertError do
    begin
      Result := Format('%d ~ %d', [FLowValue, FHighValue]);
    end;
  end;
end;

function TRangeSlider.DecorParams: TSliderDecorParams;
begin
  Result := Default(TSliderDecorParams);
  Result.Caption := Caption;
  Result.CaptionPos := FCaptionPos;
  Result.ShowValue := FShowValue;
  Result.ValueText := ValueText;
  Result.ShowSpinButtons := FShowSpinButtons;
  Result.ShowTicks := FShowTicks;
  Result.ShowTickLabels := FShowTickLabels;
  Result.TickCount := FTickCount;
  Result.SubTickCount := FSubTickCount;
  Result.FontName := Font.Name;
  Result.FontSize := Font.Size;
  Result.PPI := CurrentPPI;
  Result.Horizontal := FOrientation = sldHorizontal;
  { 주의: 썸이 움직이는 자리와 눈금이 놓이는 자리를 맞춘다 — 안 넘기면 눈금이 띠 전체에
    퍼져 썸 중심이 눈금선을 비껴간다(TSlider 와 같다). 이 컨트롤은
    여백이 상수 CMargin 이라 순환 걱정 없이 그대로 넘길 수 있다. }
  Result.TrackMargin := Scaled(CMargin);

  { 값 말풍선 — TSlider 와 같이 부분 스타일을 먼저 보고 없으면 툴팁 토큰으로 떨어진다. }
  Result.ValuePos := FValuePos;
  Result.ValueTipDir := FValueTipDir;

  var LValueStyle := ResolvedPartStyle('value', ssNormal);
  ResolveStyleColor(LValueStyle.Bg, Theme('tooltip.bg'), Result.ValueBg);
  ResolveStyleColor(LValueStyle.BorderColor, Theme('tooltip.border'), Result.ValueBorder);
  ResolveStyleColor(LValueStyle.Fg, Theme('tooltip.fg'), Result.ValueFg);

  ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), Result.TextColor);
  Result.ButtonColor := Result.TextColor;

  Result.TickColor := FTickColor;
  if Result.TickColor = clNone then
  begin
    { 주의: 눈금선은 <b>자</b>다 — 테두리보다 더 물러서야 값과 썸이 먼저 보인다. }
    Result.TickColor := Theme('border.subtle');
  end;

  { 주의: 눈금 값은 본문보다 <b>한 단계 흐리게</b> — 읽히되 앞에 나서지 않는다. }
  Result.TickLabelColor := Theme('text.secondary');
end;

function TRangeSlider.TrackBounds: TRect;
begin
  Result := TSliderDecor.Layout(D2D, ClientRect, DecorParams).Track;
end;

function TRangeSlider.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TRangeSlider.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TRangeSlider.SetCaptionPos(AValue: TSliderCaptionPos);
begin
  if FCaptionPos <> AValue then
  begin
    FCaptionPos := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.SetShowSpinButtons(AValue: Boolean);
begin
  if FShowSpinButtons <> AValue then
  begin
    FShowSpinButtons := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.SetShowValue(AValue: Boolean);
begin
  if FShowValue <> AValue then
  begin
    FShowValue := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.SetSubTickCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FSubTickCount <> AValue then
  begin
    FSubTickCount := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    Invalidate;
  end;
end;

function TRangeSlider.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

procedure TRangeSlider.DoChange;
begin
  { 주의: 값이 바뀌는 자리가 <b>전부 여기로 모인다</b> — 세터·드래그·구간 이동·MinSpan 보정.
    여기서 알리지 않으면 스크린리더는 아무 일도 없었다고 여긴다. }
  var LRangeNew := UIARange.Value;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, FUIARangeLast, LRangeNew);
  FUIARangeLast := LRangeNew;

  var LValueNew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LValueNew);
  FUIAValueLast := LValueNew;

  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TRangeSlider.PosFromPoint(AX, AY: Integer): Integer;
begin
  var LTrack := TrackBounds;
  var LMargin := Scaled(CMargin);

  if FOrientation = sldVertical then
  begin
    var LTrackH := LTrack.Height - LMargin * 2;
    if LTrackH <= 0 then
    begin
      Exit(FMin);
    end;

    { 주의: 세로는 아래가 최소다 — TSlider.PosFromPoint 와 같은 뒤집기. 한쪽만 뒤집으면
      드래그가 잡히는 위치와 보이는 위치가 어긋난다. }
    Result := FMin + MulDiv((LTrack.Bottom - LMargin) - AY, FMax - FMin, LTrackH);
  end
  else
  begin
    var LTrackW := LTrack.Width - LMargin * 2;
    if LTrackW <= 0 then
    begin
      Exit(FMin);
    end;

    Result := FMin + MulDiv(AX - LTrack.Left - LMargin, FMax - FMin, LTrackW);
  end;

  Result := EnsureRange(Result, FMin, FMax);
end;

procedure TRangeSlider.SetHighValue(AValue: Integer);
begin
  { 주의: 하한이 LowValue 가 아니라 <b>LowValue + MinSpan</b> 이다 — 간격을 세터에서 지키지
    않으면 드래그로는 못 붙여도 코드로는 붙일 수 있어 두 경로가 갈린다. }
  AValue := EnsureRange(AValue, FLowValue + FMinSpan, FMax);
  if FHighValue <> AValue then
  begin
    FHighValue := AValue;
    DoChange;
  end;
end;

procedure TRangeSlider.SetLowValue(AValue: Integer);
begin
  AValue := EnsureRange(AValue, FMin, FHighValue - FMinSpan);
  if FLowValue <> AValue then
  begin
    FLowValue := AValue;
    DoChange;
  end;
end;

procedure TRangeSlider.SetMinSpan(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FMinSpan = AValue then
  begin
    Exit;
  end;

  FMinSpan := AValue;

  { 이미 그보다 좁다면 <b>High 를 밀어</b> 맞춘다 — Low 를 당기면 사용자가 방금 정한
    시작점이 말없이 바뀐다. 밀 자리가 없으면(Max 에 걸리면) 그때만 Low 를 당긴다. }
  if FHighValue - FLowValue < FMinSpan then
  begin
    if FLowValue + FMinSpan <= FMax then
    begin
      FHighValue := FLowValue + FMinSpan;
    end
    else
    begin
      FHighValue := FMax;
      FLowValue := System.Math.Max(FMin, FMax - FMinSpan);
    end;

    DoChange;
  end;

  Invalidate;
end;

procedure TRangeSlider.SetMax(AValue: Integer);
begin
  if FMax <> AValue then
  begin
    FMax := AValue;
    if FHighValue > FMax then
      FHighValue := FMax;

    if FLowValue > FMax then
      FLowValue := FMax;

    Invalidate;
  end;
end;

procedure TRangeSlider.SetMin(AValue: Integer);
begin
  if FMin <> AValue then
  begin
    FMin := AValue;
    if FLowValue < FMin then
      FLowValue := FMin;

    if FHighValue < FMin then
      FHighValue := FMin;

    Invalidate;
  end;
end;

procedure TRangeSlider.SetOrientation(AValue: TSliderOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    Invalidate;
  end;
end;

function TRangeSlider.ThumbPos(AValue: Integer): Integer;
begin
  var LTrack := TrackBounds;
  var LMargin := Scaled(CMargin);

  if FOrientation = sldVertical then
  begin
    var LTrackH := LTrack.Height - LMargin * 2;
    if (FMax - FMin) > 0 then
      Result := LTrack.Bottom - LMargin - MulDiv(AValue - FMin, LTrackH, FMax - FMin)
    else
      Result := LTrack.Bottom - LMargin;

    Exit;
  end;

  var LTrackW := LTrack.Width - LMargin * 2;
  if (FMax - FMin) > 0 then
    Result := LTrack.Left + LMargin + MulDiv(AValue - FMin, LTrackW, FMax - FMin)
  else
    Result := LTrack.Left + LMargin;
end;

procedure TRangeSlider.SetThumbShape(AValue: TRangeThumbShape);
begin
  if FThumbShape <> AValue then
  begin
    FThumbShape := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.SetShowTicks(AValue: Boolean);
begin
  if FShowTicks <> AValue then
  begin
    FShowTicks := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.SetShowTickLabels(AValue: Boolean);
begin
  if FShowTickLabels <> AValue then
  begin
    FShowTickLabels := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.SetTickColor(AValue: TColor);
begin
  if FTickColor <> AValue then
  begin
    FTickColor := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.SetTickCount(AValue: Integer);
begin
  // 주의: 0 이면 눈금 루프에서 0 으로 나누게 된다 — 세터에서 막는다.
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FTickCount <> AValue then
  begin
    FTickCount := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.DrawThumb(const ARect: TRect; AHot: Boolean);
begin
  var LFill := Theme('button.bg');
  var LBorder := Theme('border');

  { 주의: 마커·빔은 <b>선택 구간과 한 벌</b>로 읽혀야 한다 — 노브처럼 밝은 button.bg 로
    칠하면 배경에 묻혀 「어디가 경계인지」라는 존재 이유가 사라진다. }
  if FThumbShape in [tsMarker, tsBeam] then
  begin
    LFill := Theme('accent');
    LBorder := LFill;
  end;

  { 호버는 <b>색만</b> 한 단계 올린다 — 크기를 키우면 꼭짓점·경계선이 가리키는 자리가
    흔들려, 값을 눈으로 읽는 이 컨트롤의 기준 자체가 움직인다. }
  if AHot then
  begin
    if FThumbShape in [tsMarker, tsBeam] then
    begin
      LFill := Theme('accent.hover');
      LBorder := LFill;
    end
    else
    begin
      LFill := Theme('button.hover');
      LBorder := Theme('border.strong');
    end;
  end;

  case FThumbShape of
    tsRoundRect:
      begin
        D2D.FillRoundRect(ARect, Scaled(3), LFill);
        D2D.DrawRoundRectOutline(ARect, Scaled(3), LBorder, 0.8);
      end;
    tsRect:
      begin
        D2D.FillRect(ARect, LFill);
        D2D.DrawRect(ARect, LBorder, 0.8);
      end;
    tsCircle:
      begin
        // 정사각형 기준 원: 폭/높이 중 작은 값을 지름으로
        var LCX := (ARect.Left + ARect.Right) div 2;
        var LCY := (ARect.Top + ARect.Bottom) div 2;
        // 주의: 이 클래스의 Min 프로퍼티와 충돌하므로 System.Math.Min 으로 정규화
        var LR := System.Math.Min(ARect.Width, ARect.Height) div 2;
        var LSq := Rect(LCX - LR, LCY - LR, LCX + LR, LCY + LR);
        D2D.FillCircle(LCX, LCY, LR, LFill);
        D2D.DrawRoundRectOutline(LSq, LR, LBorder, 0.8);  // 원 외곽선 근사
      end;
    tsDiamond:
      begin
        var LCX := (ARect.Left + ARect.Right) div 2;
        var LCY := (ARect.Top + ARect.Bottom) div 2;
        var LTop := Point(LCX, ARect.Top);
        var LRight := Point(ARect.Right, LCY);
        var LBottom := Point(LCX, ARect.Bottom);
        var LLeft := Point(ARect.Left, LCY);
        // 채움: 위쪽·아래쪽 삼각형 2개
        D2D.FillTriangle(LLeft, LTop, LRight, LFill);
        D2D.FillTriangle(LLeft, LBottom, LRight, LFill);
        // 외곽선: 네 변
        D2D.DrawLine(LTop.X, LTop.Y, LRight.X, LRight.Y, LBorder, 0.8, 1.0);
        D2D.DrawLine(LRight.X, LRight.Y, LBottom.X, LBottom.Y, LBorder, 0.8, 1.0);
        D2D.DrawLine(LBottom.X, LBottom.Y, LLeft.X, LLeft.Y, LBorder, 0.8, 1.0);
        D2D.DrawLine(LLeft.X, LLeft.Y, LTop.X, LTop.Y, LBorder, 0.8, 1.0);
      end;

    tsMarker:
      begin
        { 트랙 쪽을 <b>뾰족하게</b> — 그 꼭짓점이 값이다. 가로는 아래, 세로는 오른쪽을
          가리킨다(트랙이 그쪽에 있다). 선 조합은 이음매가 벌어지므로 폴리곤으로 채운다. }
        if FOrientation = sldVertical then
        begin
          D2D.FillPolygon([
            TPoint.Create(ARect.Right, (ARect.Top + ARect.Bottom) div 2),
            TPoint.Create(ARect.Left, ARect.Top),
            TPoint.Create(ARect.Left, ARect.Bottom)], LFill);
        end
        else
        begin
          D2D.FillPolygon([
            TPoint.Create((ARect.Left + ARect.Right) div 2, ARect.Bottom),
            TPoint.Create(ARect.Left, ARect.Top),
            TPoint.Create(ARect.Right, ARect.Top)], LFill);
        end;
      end;

    tsBeam:
      begin
        D2D.FillRect(ARect, LFill);
      end;
  end;
end;

{ 주의: <b>팝업을 여기서 반드시 없앤다</b> — 최상위 창이라 부모가 사라져도 화면에 남는다. }
destructor TRangeSlider.Destroy;
begin
  FreeAndNil(FDragTip);

  inherited;
end;

{ 끌기 말풍선 — 끄는 <b>그 핸들</b> 위에 뜬다.

  주의: <b>구간을 통째로 끌 때(rtBand)는 두 값을 한 상자에</b> 담아 가운데에 띄운다 —
    그때 바뀌는 것이 둘이라, 한쪽만 보이면 나머지가 어떻게 됐는지 알 수 없다. }
procedure TRangeSlider.UpdateDragTip;
begin
  if not (FShowValue and (FValuePos = svpDrag) and
          (FOrientation = sldHorizontal) and (FDragging <> rtNone)) then
  begin
    TSliderDecor.HideDragValue(FDragTip);

    Exit;
  end;

  var LX: Integer;
  var LText: string;

  case FDragging of
    rtLow:
      begin
        LX := ThumbPos(FLowValue);
        LText := IntToStr(FLowValue);
      end;

    rtHigh:
      begin
        LX := ThumbPos(FHighValue);
        LText := IntToStr(FHighValue);
      end;
  else
    LX := (ThumbPos(FLowValue) + ThumbPos(FHighValue)) div 2;
    LText := ValueText;
  end;

  { 앵커는 <b>트랙 높이</b>로 잡는다 — 핸들 모양이 셋이라(캡슐·마커·빔) 저마다 크기가
    다른데, 상자는 어차피 그 위에 뜨므로 트랙 윗변이면 충분하다. }
  var LTrack := TrackBounds;
  var LTopLeft := ClientToScreen(Point(LX, LTrack.Top));
  var LBottomRight := ClientToScreen(Point(LX, LTrack.Bottom));

  TSliderDecor.ShowDragValue(FDragTip,
    Rect(LTopLeft.X, LTopLeft.Y, LBottomRight.X, LBottomRight.Y),
    LText, DecorParams);
end;

procedure TRangeSlider.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus then
    SetFocus;

  { ±버튼을 먼저 본다 — 버튼은 트랙 밖이라 PosFromPoint 로 넘기면 값이 양 끝으로 튄다.
    움직일 대상은 <b>마지막으로 만진 핸들</b>이다(둘 중 어느 쪽인지 사용자가 방금
    정한 것이므로 가장 덜 놀랍다). }
  if FShowSpinButtons then
  begin
    var LDecor := TSliderDecor.Layout(D2D, ClientRect, DecorParams);
    var LPt := Point(AX, AY);
    var LStep := 0;

    if LDecor.SpinDown.Contains(LPt) then
    begin
      LStep := -1;
    end
    else
    if LDecor.SpinUp.Contains(LPt) then
    begin
      LStep := 1;
    end;

    if LStep <> 0 then
    begin
      if FLastThumb = rtLow then
      begin
        LowValue := FLowValue + LStep;
      end
      else
      begin
        HighValue := FHighValue + LStep;
      end;

      Exit;
    end;
  end;

  { 더 가까운 핸들을 잡는다. 동일 거리면 클릭 방향으로 결정.
    주의: 주축 좌표 — 가로는 AX, 세로는 AY(TSlider.PosFromPoint 와 같은 뒤집기 규칙). }
  var LClickPos := AX;
  if FOrientation = sldVertical then
  begin
    LClickPos := AY;
  end;

  var LDistLow := Abs(LClickPos - ThumbPos(FLowValue));
  var LDistHigh := Abs(LClickPos - ThumbPos(FHighValue));

  { ── 구간 통째로 끌기 ── 두 핸들 <b>사이</b>를 눌렀고 어느 핸들에도 가깝지 않을 때만.
    주의: 핸들이 우선이다 — 구간이 좁으면 안쪽이 전부 「사이」라, 밴드를 먼저 보면
    <b>핸들을 영영 잡을 수 없게</b> 된다. }
  var LGrab := Scaled(CGrab);
  if (LDistLow > LGrab) and (LDistHigh > LGrab) and
     (LClickPos > System.Math.Min(ThumbPos(FLowValue), ThumbPos(FHighValue))) and
     (LClickPos < System.Math.Max(ThumbPos(FLowValue), ThumbPos(FHighValue))) then
  begin
    FDragging := rtBand;
    FDragAnchor := PosFromPoint(AX, AY);
    FDragLow := FLowValue;
    FDragHigh := FHighValue;
    UpdateVisualState;

    Exit;   { 주의: 값을 건드리지 않는다 — 누르자마자 구간이 튀면 「옮기려다 망친다」 }
  end;

  if LDistLow < LDistHigh then
    FDragging := rtLow
  else
  if LDistHigh < LDistLow then
    FDragging := rtHigh
  else
  if FOrientation = sldVertical then
  begin
    { 세로는 아래가 최소(Low) — 더 아래(큰 Y) 쪽 클릭이면 Low 를 잡는다. }
    if LClickPos > ThumbPos(FLowValue) then
      FDragging := rtLow
    else
      FDragging := rtHigh;
  end
  else
  if LClickPos < ThumbPos(FLowValue) then
    FDragging := rtLow
  else
    FDragging := rtHigh;

  FLastThumb := FDragging;   { ±버튼이 움직일 대상 기억 }

  if FDragging = rtLow then
    LowValue := PosFromPoint(AX, AY)
  else
    HighValue := PosFromPoint(AX, AY);

  UpdateDragTip;
end;

procedure TRangeSlider.UpdateHoverThumb(AX, AY: Integer);
begin
  { 판정은 MouseDown 과 <b>같은 자</b>(주축 좌표 + CGrab)를 쓴다 — 잡히는 핸들과
    밝아지는 핸들이 어긋나면 호버가 거짓말을 하게 된다. }
  var LPos := AX;
  if FOrientation = sldVertical then
  begin
    LPos := AY;
  end;

  var LDistLow := Abs(LPos - ThumbPos(FLowValue));
  var LDistHigh := Abs(LPos - ThumbPos(FHighValue));
  var LGrab := Scaled(CGrab);

  var LNew := rtNone;
  if System.Math.Min(LDistLow, LDistHigh) <= LGrab then
  begin
    if LDistLow <= LDistHigh then
    begin
      LNew := rtLow;
    end
    else
    begin
      LNew := rtHigh;
    end;
  end;

  if FHoverThumb <> LNew then
  begin
    FHoverThumb := LNew;
    Invalidate;
  end;
end;

procedure TRangeSlider.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  { 나간 뒤에도 강조가 남으면 「지금 저기에 마우스가 있다」는 거짓 신호가 된다. }
  if FHoverThumb <> rtNone then
  begin
    FHoverThumb := rtNone;
    Invalidate;
  end;
end;

procedure TRangeSlider.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FDragging = rtNone then
  begin
    UpdateHoverThumb(AX, AY);
  end;

  case FDragging of
    rtLow:
      LowValue := PosFromPoint(AX, AY);
    rtHigh:
      HighValue := PosFromPoint(AX, AY);
    rtBand:
      MoveBandTo(PosFromPoint(AX, AY));
  end;

  UpdateDragTip;
end;

procedure TRangeSlider.SetValueTipDir(AValue: TValueTipDir);
begin
  if FValueTipDir <> AValue then
  begin
    FValueTipDir := AValue;
    UpdateDragTip;
  end;
end;

procedure TRangeSlider.SetValuePos(AValue: TSliderValuePos);
begin
  if FValuePos <> AValue then
  begin
    FValuePos := AValue;
    Invalidate;
  end;
end;

procedure TRangeSlider.PaintValueBubbles(const ADecor: TSliderDecorLayout;
  const AParams: TSliderDecorParams);
begin
  if ADecor.ValueBubble.IsEmpty then
  begin
    Exit;
  end;

  var LLowX := ThumbPos(FLowValue);
  var LHighX := ThumbPos(FHighValue);

  var LLowText := IntToStr(FLowValue);
  var LHighText := IntToStr(FHighValue);

  var LLowW := TSliderDecor.ValueBubbleWidth(D2D, LLowText, AParams);
  var LHighW := TSliderDecor.ValueBubbleWidth(D2D, LHighText, AParams);

  { 주의: 두 상자가 <b>겹칠 만큼</b> 붙으면 한 상자로 합친다. 겹친 채 두면 숫자가 서로를
    가려 둘 다 못 읽고, 서로 밀어내게 하면 상자가 가리키는 자리와 값이 어긋난다.
    사이 여백(SD_GAP 만큼)까지 보고 판정해야 「닿기 직전」의 지저분한 그림을 피한다. }
  var LGap := MulDiv(6, FCurrentPPI, 96);
  if Abs(LHighX - LLowX) < (LLowW + LHighW) div 2 + LGap then
  begin
    { 합친 상자는 두 핸들의 <b>가운데</b>에 두고 꼬리를 양쪽에 하나씩 — 어느 핸들의
      값인지가 그대로 보인다. ValueText 는 이미 두 값을 한 문장으로 만든다. }
    TSliderDecor.PaintValueBubble(D2D, ADecor.ValueBubble,
      (LLowX + LHighX) div 2, ValueText, AParams, LLowX, LHighX);

    Exit;
  end;

  TSliderDecor.PaintValueBubble(D2D, ADecor.ValueBubble, LLowX, LLowText, AParams);
  TSliderDecor.PaintValueBubble(D2D, ADecor.ValueBubble, LHighX, LHighText, AParams);
end;

procedure TRangeSlider.MoveBandTo(ANewAnchor: Integer);
begin
  var LSpan := FDragHigh - FDragLow;
  var LLow := FDragLow + (ANewAnchor - FDragAnchor);

  { 주의: <b>폭을 지키며</b> 범위 안으로 민다 — 끝에 닿았다고 구간이 줄어들면 옮기는
    동작이 크기까지 바꾸는 셈이 된다. 되돌아올 때 원래 폭이 살아 있어야 한다. }
  if LLow < FMin then
  begin
    LLow := FMin;
  end;

  if LLow + LSpan > FMax then
  begin
    LLow := FMax - LSpan;
  end;

  if (LLow = FLowValue) and (LLow + LSpan = FHighValue) then
  begin
    Exit;
  end;

  { 주의: 세터를 거치지 않고 <b>두 값을 함께</b> 넣는다 — LowValue 를 먼저 올리면 그 세터가
    HighValue 를 상한으로 삼아 잘라 버려, 오른쪽으로 옮길 때 구간이 찌그러진다. }
  FLowValue := LLow;
  FHighValue := LLow + LSpan;
  DoChange;
end;

procedure TRangeSlider.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton = mbLeft then
  begin
    FDragging := rtNone;
    UpdateVisualState;
    UpdateDragTip;   { 끌기가 끝났으니 숨긴다 }
  end;
end;

procedure TRangeSlider.UpdateVisualState;
begin
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FDragging <> rtNone then
  begin
    LState := ssPressed;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  ChangeVisualState(LState);
end;

procedure TRangeSlider.DoEnter;
begin
  inherited;

  UpdateVisualState;
end;

procedure TRangeSlider.DoExit;
begin
  inherited;

  UpdateVisualState;
end;

procedure TRangeSlider.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 드래그 > 포커스 > 비활성 > 일반.
    주의: UpdateVisualState 와 <b>같은 판정</b>이어야 한다 — 여기서 드래그를 빼먹으면
    전환 애니메이션은 도는데 화면은 그대로인, 아무도 못 보는 상태가 된다. }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FDragging <> rtNone then
  begin
    LState := ssPressed;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);

  { 컨트롤 배경. 주의: Transparent(기본 True)면 부모가 그 자리에 칠한 색을 쓴다 — 스타일 background 는 트랙 box 에 적용. }
  D2D.Clear(BackgroundColor(Theme('bg')));

  { ── 장식 ── 자리를 먼저 잡고 남은 영역만 트랙으로 쓴다. TSlider 와 <b>같은 렌더러</b>다. }
  var LDecorP := DecorParams;
  var LDecor := TSliderDecor.Layout(D2D, ClientRect, LDecorP);
  TSliderDecor.Paint(D2D, LDecor, LDecorP, FMin, FMax);

  var LBounds := LDecor.Track;

  { 트랙 배경 box(radius 2).
    주의: 트랙은 구조 요소이므로 상태 스타일을 타지 않는다. 상태별 스타일을 쓰면 해당
    상태에 투명 배경이 정의되는 순간 StyleFillBox 가 통째로 Exit 해 트랙이 사라진다.
    상태는 선택 구간/핸들이 표현한다.
    주의: 이 규칙은 세로에도 그대로 적용한다 — 트랙은 방향과 상관없이 늘 보여야 한다. }
  var LMargin := Scaled(CMargin);
  var LTrackH := Scaled(CTrackH);
  var LRadius := Scaled(2);

  { 끄는 동안에는 호버를 쓰지 않는다 — 눌린 상태가 이미 그 핸들을 가리키고 있고,
    커서가 핸들에서 벗어나도 끌기는 이어지므로 두 표현이 어긋난다. }
  var LHot := rtNone;
  if Enabled and (FDragging = rtNone) then
  begin
    LHot := FHoverThumb;
  end;

  { 주의: 트랙은 부분(part) 스타일을 쓴다 — 컨트롤 레벨 스타일을 쓰면 시트가 이 타입에 bg 를
    주는 순간 트랙이 본체 배경과 같은 색이 돼 사라진다(TSlider 에서 겪은 그것). }
  if FOrientation = sldVertical then
  begin
    var LTrackX := LBounds.Left + LBounds.Width div 2;
    StyleFillBox(Rect(LTrackX - LTrackH div 2, LBounds.Top + LMargin,
        LTrackX + LTrackH div 2, LBounds.Bottom - LMargin),
      ResolvedPartStyle('track', ssNormal), Theme('border'), LRadius);

    { 선택 구간 — Low(작은 값)는 아래(큰 Y), High 는 위(작은 Y). Rect 는 좌표가 작은 쪽이
      먼저 와야 하므로 Min/Max 로 정렬한다. }
    var LYLow := ThumbPos(FLowValue);
    var LYHigh := ThumbPos(FHighValue);
    D2D.FillRoundRect(Rect(LTrackX - LTrackH div 2, System.Math.Min(LYLow, LYHigh),
      LTrackX + LTrackH div 2, System.Math.Max(LYLow, LYHigh)), LRadius, Theme('accent'));

    { 두 핸들 — 세로는 가로/세로 치수를 맞바꾼다(TSlider.ThumbRect 와 같은 규칙: 손잡이가
      진행 방향으로 짧고 교차축으로 긴 캡슐이 되어야 자연스럽다). }
    var LThumbYs: array[0..1] of Integer;
    LThumbYs[0] := LYLow;
    LThumbYs[1] := LYHigh;
    for var K := 0 to 1 do
    begin
      var LY := LThumbYs[K];
      var LThumbKind := rtLow;
      if K = 1 then
      begin
        LThumbKind := rtHigh;
      end;

      var LThumb: TRect;

      case FThumbShape of
        tsMarker:
          begin
            { 트랙 <b>왼쪽</b>에 얹어 오른쪽을 가리킨다 — 가로판을 90° 돌린 것과 같다. }
            var LRight := LTrackX - LTrackH div 2;
            LThumb := Rect(LRight - Scaled(CMarkerH), LY - Scaled(CMarkerW) div 2,
              LRight, LY + Scaled(CMarkerW) div 2);
            if LThumb.Left < LBounds.Left then
            begin
              LThumb.Offset(LBounds.Left - LThumb.Left, 0);
            end;
          end;

        tsBeam:
          begin
            var LOver := Scaled(CBeamOver);
            LThumb := Rect(LTrackX - LTrackH div 2 - LOver, LY - Scaled(CBeamW) div 2,
              LTrackX + LTrackH div 2 + LOver, LY - Scaled(CBeamW) div 2 + Scaled(CBeamW));
          end;
      else
        begin
          var LThumbW := Scaled(CThumbH);
          var LThumbH := Scaled(CThumbW);
          LThumb := Rect(LTrackX - LThumbW div 2, LY - LThumbH div 2,
            LTrackX + LThumbW div 2, LY + LThumbH div 2);
        end;
      end;

      DrawThumb(LThumb, LHot = LThumbKind);
    end;
  end
  else
  begin
    var LTrackY := LBounds.Top + LBounds.Height div 2;
    StyleFillBox(Rect(LBounds.Left + LMargin, LTrackY - LTrackH div 2,
        LBounds.Right - LMargin, LTrackY + LTrackH div 2),
      ResolvedPartStyle('track', ssNormal), Theme('border'), LRadius);

    { 선택 구간 }
    var LXLow := ThumbPos(FLowValue);
    var LXHigh := ThumbPos(FHighValue);
    D2D.FillRoundRect(Rect(LXLow, LTrackY - LTrackH div 2, LXHigh, LTrackY + LTrackH div 2),
      LRadius, Theme('accent'));

    { 두 핸들 }
    var LThumbXs: array[0..1] of Integer;
    LThumbXs[0] := LXLow;
    LThumbXs[1] := LXHigh;
    for var K := 0 to 1 do
    begin
      var LX := LThumbXs[K];
      var LThumbKind := rtLow;
      if K = 1 then
      begin
        LThumbKind := rtHigh;
      end;

      var LThumb: TRect;

      case FThumbShape of
        tsMarker:
          begin
            { 트랙 <b>위</b>에 얹는다 — 꼭짓점이 트랙 윗변에 닿아 그 자리가 값임을 가리킨다. }
            var LMH := Scaled(CMarkerH);
            var LBottom := LTrackY - LTrackH div 2;
            LThumb := Rect(LX - Scaled(CMarkerW) div 2, LBottom - LMH,
              LX + Scaled(CMarkerW) div 2, LBottom);
            if LThumb.Top < LBounds.Top then
            begin
              LThumb.Offset(0, LBounds.Top - LThumb.Top);   // 위로 넘치면 안으로 당긴다
            end;
          end;

        tsBeam:
          begin
            var LOver := Scaled(CBeamOver);
            LThumb := Rect(LX - Scaled(CBeamW) div 2, LTrackY - LTrackH div 2 - LOver,
              LX - Scaled(CBeamW) div 2 + Scaled(CBeamW), LTrackY + LTrackH div 2 + LOver);
          end;
      else
        begin
          var LThumbW := Scaled(CThumbW);
          var LThumbH := Scaled(CThumbH);
          LThumb := Rect(LX - LThumbW div 2, LTrackY - LThumbH div 2,
            LX + LThumbW div 2, LTrackY + LThumbH div 2);
        end;
      end;

      DrawThumb(LThumb, LHot = LThumbKind);
    end;
  end;

  { 눈금은 이제 공용 렌더러가 그린다(위 TSliderDecor.Paint). 자체 PaintTicks 는
    보조 눈금을 모르고 TSlider 와 여백도 달라 제거했다. }

  { 주의: 값 말풍선은 <b>핸들을 그린 뒤</b> — 가로 위치가 핸들 자리라 여기서만 알 수 있다. }
  PaintValueBubbles(LDecor, LDecorP);
end;

procedure TRangeSlider.ThemeChanged;
begin
  GiveColor(Theme('bg'));

  inherited;
end;

function TRangeSlider.UIARole: TUIARole;
begin
  Result := urSlider;
end;

function TRangeSlider.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TRangeSlider.UIAValue: string;
begin
  { 주의: <b>구간 전체</b>를 문자열로 준다. RangeValue 는 값이 하나뿐이라 어느 쪽을 대표로
    삼든 나머지 하나는 스크린리더에 <b>영영 닿지 않는다</b> — 그 구멍을 이것이 메운다. }
  Result := ValueText;
end;

function TRangeSlider.UIAPatterns: TUIAPatterns;
begin
  { upValue 는 「40 ~ 60」 전체를, upRangeValue 는 마지막으로 만진 핸들을 노출한다.
    주의: 둘 다 광고하는 이유: 값 패턴만으로는 최소·최대·증분을 알 수 없고, 범위 패턴만으로는
    값이 둘이라는 사실 자체를 전할 수 없다. }
  Result := [upValue, upRangeValue];
end;

function TRangeSlider.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TRangeSlider.UIAInvoke;
begin
  // 범위 슬라이더는 Invoke 패턴 미지원 — 무동작.
end;

function TRangeSlider.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TRangeSlider.UIAToggle;
begin
  // 범위 슬라이더는 Toggle 패턴 미지원 — 무동작.
end;

function TRangeSlider.UIAReadOnly: Boolean;
begin
  // 범위 슬라이더는 값 설정이 가능하다 → RangeValue IsReadOnly=False.
  Result := False;
end;

procedure TRangeSlider.UIASetValue(const AValue: string);
begin
  { 「40 ~ 60」 꼴을 받아 두 끝을 한 번에 바꾼다. 자동화가 UIAValue 로 읽은 문자열을
    그대로 되쓰는 경로다.
    주의: <b>알아들을 수 없으면 아무것도 하지 않는다</b> — 반쪽만 적용하면 사용자가 보기에
    구간이 제멋대로 바뀐 것이 된다. }
  var LParts := AValue.Split(['~', '-', ',', ';'], TStringSplitOptions.ExcludeEmpty);
  if Length(LParts) <> 2 then
  begin
    Exit;
  end;

  var LLow := 0;
  var LHigh := 0;
  if not TryStrToInt(Trim(LParts[0]), LLow) or not TryStrToInt(Trim(LParts[1]), LHigh) then
  begin
    Exit;
  end;

  if LLow > LHigh then
  begin
    var LTmp := LLow;
    LLow := LHigh;
    LHigh := LTmp;
  end;

  { 주의: High 를 먼저 올린다 — Low 를 먼저 올리면 그 세터가 <b>현재</b> High 를 상한으로
    삼아 잘라 버려, 구간을 오른쪽으로 옮기는 값이 통째로 무시된다. }
  HighValue := LHigh;
  LowValue := LLow;
  HighValue := LHigh;   { Low 가 내려간 뒤 High 를 다시 시도(양쪽 순서 의존을 없앤다) }
end;

function TRangeSlider.UIAElements: TUIAElements;

  { 핸들 하나를 요소로. 주의: Enabled 를 반드시 채운다 — 레코드 제로필이 False 라
    빠뜨리면 프래그먼트가 <b>비활성으로 오보고</b>된다(Vcl.UIAProvider 주석의 경고). }
  function MakeThumb(AId: Integer; const AName: string; AValue: Integer): TUIAElement;
  begin
    Result := Default(TUIAElement);
    Result.Id := AId;
    Result.Role := urSlider;
    Result.Name := AName;
    Result.Value := IntToStr(AValue);
    Result.Enabled := Enabled;
    Result.Editable := False;
    Result.Level := -1;
    Result.ParentId := -1;

    var LPos := ThumbPos(AValue);
    var LTrack := TrackBounds;
    var LHalfW := Scaled(CThumbW) div 2;
    var LHalfH := Scaled(CThumbH) div 2;

    var LRect: TRect;
    if FOrientation = sldVertical then
    begin
      var LCx := LTrack.Left + LTrack.Width div 2;
      LRect := Rect(LCx - LHalfH, LPos - LHalfW, LCx + LHalfH, LPos + LHalfW);
    end
    else
    begin
      var LCy := LTrack.Top + LTrack.Height div 2;
      LRect := Rect(LPos - LHalfW, LCy - LHalfH, LPos + LHalfW, LCy + LHalfH);
    end;

    { 주의: 프래그먼트 Bounds 는 <b>스크린 좌표</b> 규약이다(get_BoundingRectangle). }
    Result.Bounds := TRect.Create(ClientToScreen(LRect.TopLeft), ClientToScreen(LRect.BottomRight));
  end;

begin
  { 주의: 두 끝을 <b>자식 요소</b>로 내놓는다 — RangeValue 는 값이 하나뿐이라 어느 쪽을
    대표로 삼아도 나머지는 닿지 않는다. 요소로 두면 보조기술이 「시작」·「끝」을
    따로 짚어 읽을 수 있다. 개수가 늘 둘이라 구조 변경 통지는 필요 없다. }
  Result := [
    MakeThumb(0, SRes(@SRangeSliderLowName), FLowValue),
    MakeThumb(1, SRes(@SRangeSliderHighName), FHighValue)];
end;

procedure TRangeSlider.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TRangeSlider.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TRangeSlider.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TRangeSlider.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TRangeSlider.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TRangeSlider.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TRangeSlider.UIARange: TUIARange;
begin
  { 주의: 대표값은 <b>마지막으로 만진 핸들</b>이다 — LowValue 로 고정하면 High 를
    조정해도 스크린리더는 Low 를 읽어 「바뀐 것이 없다」고 알린다. 방금 내가 움직인
    값이 읽히는 쪽이 훨씬 덜 놀랍다. 구간 전체는 UIAValue(upValue)가 따로 전한다. }
  if FLastThumb = rtHigh then
  begin
    Result.Value := FHighValue;
  end
  else
  begin
    Result.Value := FLowValue;
  end;
  Result.Min := FMin;
  Result.Max := FMax;
  Result.SmallChange := 1;
  if FMax > FMin then
  begin
    Result.LargeChange := (FMax - FMin) / 10;
  end
  else
  begin
    Result.LargeChange := 0;
  end;
  Result.ReadOnly := False;
end;

procedure TRangeSlider.UIARangeSetValue(const AValue: Double);
begin
  { 주의: 읽은 값과 <b>같은 핸들</b>에 쓴다 — UIARange 는 High 를 돌려주는데 여기서 Low 를
    바꾸면, 보조기술이 「읽고 조금 늘려 되쓰는」 흔한 동작에서 엉뚱한 끝이 움직인다. }
  if FLastThumb = rtHigh then
  begin
    HighValue := Round(AValue);
  end
  else
  begin
    LowValue := Round(AValue);
  end;
end;

function TRangeSlider.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TRangeSlider.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

var
  RangeSliderResStrings: array[0..1] of TResStringItem;

initialization
  RangeSliderResStrings[0].Res := @SRangeSliderLowName; RangeSliderResStrings[0].Name := 'SRangeSliderLowName';
  RangeSliderResStrings[1].Res := @SRangeSliderHighName; RangeSliderResStrings[1].Name := 'SRangeSliderHighName';
  RegisterLangStrings('Vcl.RangeSlider', RangeSliderResStrings);

finalization
  UnregisterLangStrings(RangeSliderResStrings);

end.
