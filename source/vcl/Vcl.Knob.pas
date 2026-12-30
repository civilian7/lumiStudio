/// <summary>
///   D2D rotary knob: an input control expressing the same value vocabulary as a slider as a circular dial.
/// </summary>
/// <remarks>
///   Values and events are the same as <c>TSlider</c> (<c>Vcl.RangeControls</c>): <c>Min</c>/<c>Max</c>/
///   <c>Position</c> (Integer), <c>OnChange</c>, and arrows step 1/20 of the range.
///   <para>The angle vocabulary (<c>StartAngle</c>, <c>SweepAngle</c>) overlaps with the dashboard <c>TGauge</c>
///   (<c>Vcl.Gauge</c>), but that one is a read-only indicator — no derivation from it.</para>
/// </remarks>
unit Vcl.Knob;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.UIAutomation,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>Knob body shape.</summary>
  TKnobStyle = (
    /// <summary>Flat disc + thin border (default). Same tone as other platform controls.</summary>
    kstFlat,
    /// <summary>Handle with a sense of depth from a top→bottom gradient and a shaded border.</summary>
    kstMetallic,
    /// <summary>Only a thick ring without a body. The center is given to the value or icon.</summary>
    kstRing,
    /// <summary>A single border line. Not filled.</summary>
    kstMinimal
  );

  /// <summary>Indicator (mark pointing to the value) shape.</summary>
  TKnobIndicator = (
    /// <summary>Rounded bar (default).</summary>
    kinCapsule,
    /// <summary>Thin straight line.</summary>
    kinLine,
    /// <summary>Dot near the edge.</summary>
    kinDot,
    /// <summary>Triangle marker pointing outward.</summary>
    kinTriangle,
    /// <summary>No mark: for showing with the value arc (<c>ShowArc</c>) only.</summary>
    kinNone
  );

  /// <summary>Where the value arc fills from.</summary>
  TKnobArcOrigin = (
    /// <summary>From <c>Min</c> to the current value (default).</summary>
    kaoMin,
    /// <summary>
    ///   From the middle of the range to the current value: stretches left or right.
    /// </summary>
    /// <remarks>Used for values treating ± around 0, such as pan, balance and trim.</remarks>
    kaoCenter
  );

  /// <summary>Place of the text around the knob (title, current value).</summary>
  /// <remarks>
  ///   Warning: <c>TSliderCaptionPos</c>/<c>TSliderValuePos</c> are not used — their values are words such as
  ///   <c>scpLeft</c>, <c>svpThumb</c>, <c>svpDrag</c> that assume a straight track and thumb, with no
  ///   counterpart on a round knob. Forcing them would make name and behavior disagree.
  /// </remarks>
  TKnobTextPos = (
    /// <summary>Not shown.</summary>
    ktpNone,
    /// <summary>Line above the knob.</summary>
    ktpTop,
    /// <summary>Line below the knob.</summary>
    ktpBottom,
    /// <summary>Center of the knob.</summary>
    ktpCenter
  );

  /// <summary>
  ///   D2D rotary knob. Handles the same values as a slider with a dial.
  /// </summary>
  /// <remarks>
  ///   Warning: rotary dragging has a dead zone. If <c>SweepAngle</c> is under 360 there is a section without
  ///   value at the bottom — passing over it while dragging would jump between <c>Min</c> and <c>Max</c>. So a move
  ///   of more than half the range at once during a drag is discarded. Even if the mouse crosses the empty section
  ///   the value stays stuck at the end.
  ///   <para>Dragging with <c>Shift</c> held reflects only 1/5 of the angle change for fine adjustment.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TKnob = class(TCustomControl, IAccessibleControl)
  private
    FArcColor: TColor;
    FArcOrigin: TKnobArcOrigin;
    FArcThickness: Integer;
    FBorderColor: TColor;
    FCaptionPos: TKnobTextPos;
    FDefaultPosition: Integer;
    FDragging: Boolean;

    /// <summary>Whether the mouse is over it. Used only for hover display.</summary>
    FHovering: Boolean;

    { Warning: the unrounded value during a drag. Holding only Position, moves under 1 in Shift fine adjustment would
      be eaten by rounding every time and never move. }
    FDragValue: Single;
    { The value the previous mouse position pointed to: the drag change is how far the cursor moved, not the value. }
    FDragCursor: Single;
    FIndicator: TKnobIndicator;
    FIndicatorColor: TColor;
    FIndicatorLength: Integer;
    FIndicatorWidth: Integer;
    FKnobColor: TColor;
    FKnobStyle: TKnobStyle;
    FMax: Integer;
    FMaxCaption: string;
    FMin: Integer;
    FMinCaption: string;
    FPosition: Integer;
    FResetOnDblClick: Boolean;
    FShowArc: Boolean;
    FShowTickLabels: Boolean;
    FShowTicks: Boolean;
    FShowValue: Boolean;
    FSnapToTicks: Boolean;
    FStartAngle: Integer;
    FSubTickCount: Integer;
    FSweepAngle: Integer;
    FTickColor: TColor;
    FTickCount: Integer;
    FTickLabelFormat: string;
    FTickLength: Integer;
    FValueFormat: string;
    FValuePos: TKnobTextPos;

    FOnChange: TNotifyEvent;

    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Angle (degrees) pointed to by <paramref name="APos"/>. 0 degrees = 3 o'clock, clockwise positive.</summary>
    function  AngleFor(APos: Integer): Single;
    /// <summary>Computes the square area the knob body goes in and the body radius excluding ticks and arc.</summary>
    procedure CalcGeometry(const ARect: TRect; out ACenter: TPoint; out ABodyR, AArcR, ATickR: Integer);
    procedure DrawArcValue(const ACenter: TPoint; AR: Integer; AColor: TColor);
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure DrawBody(const ACenter: TPoint; AR: Integer; AKnob, ABorder: TColor);
    procedure DrawEndCaptions(const ACenter: TPoint; AR: Integer; AColor: TColor);
    procedure DrawIndicator(const ACenter: TPoint; AR: Integer; AColor: TColor);
    procedure DrawTicks(const ACenter: TPoint; AR: Integer; ATick, ALabelColor: TColor);
    /// <summary>Converts the cursor position into 0..1 progress. The dead zone is cut to the nearer end.</summary>
    function  FractionFromPoint(AX, AY: Integer; const ACenter: TPoint): Single;
    /// <summary>One step of keyboard or wheel: 1/20 of the range, as with a slider.</summary>
    function  KeyStep: Integer;
    /// <summary>Total number of divisions of the ticks (major ticks × (minor+1)).</summary>
    function  TickSteps: Integer;
    procedure ResolveColors(out AKnob, ABorder, AIndicator, AArc, ATick, ATickLabel, AText: TColor);
    /// <summary>If <c>SnapToTicks</c> is on, moves to the nearest tick value.</summary>
    function  SnapValue(AValue: Single): Single;
    function  ValueText: string;
    procedure SetArcColor(AValue: TColor);
    procedure SetArcOrigin(AValue: TKnobArcOrigin);
    procedure SetArcThickness(AValue: Integer);
    procedure SetBorderColor(AValue: TColor);
    procedure SetCaptionPos(AValue: TKnobTextPos);
    procedure SetIndicator(AValue: TKnobIndicator);
    procedure SetIndicatorColor(AValue: TColor);
    procedure SetIndicatorLength(AValue: Integer);
    procedure SetIndicatorWidth(AValue: Integer);
    procedure SetKnobColor(AValue: TColor);
    procedure SetKnobStyle(AValue: TKnobStyle);
    procedure SetMax(AValue: Integer);
    procedure SetMaxCaption(const AValue: string);
    procedure SetMin(AValue: Integer);
    procedure SetMinCaption(const AValue: string);
    procedure SetPosition(AValue: Integer);
    procedure SetShowArc(AValue: Boolean);
    procedure SetShowTickLabels(AValue: Boolean);
    procedure SetShowTicks(AValue: Boolean);
    procedure SetShowValue(AValue: Boolean);
    procedure SetSnapToTicks(AValue: Boolean);
    procedure SetStartAngle(AValue: Integer);
    procedure SetSubTickCount(AValue: Integer);
    procedure SetSweepAngle(AValue: Integer);
    procedure SetTickColor(AValue: TColor);
    procedure SetTickCount(AValue: Integer);
    procedure SetTickLabelFormat(const AValue: string);
    procedure SetTickLength(AValue: Integer);
    procedure SetValueFormat(const AValue: string);
    procedure SetValuePos(AValue: TKnobTextPos);
  protected
    procedure DblClick; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>Adjusts Min/Max/Position at once after the form file loading finishes.</summary>
    /// <remarks>
    ///   Warning: they do not clamp each other during loading. If setters clamped right away, values would
    ///   depend on streaming order — the constructor default is 0..100, so whether <c>Max=300</c> comes before or
    ///   after <c>Min=200</c> would silently squash one side.
    /// </remarks>
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
    function  WantKeyDlgCode: Word; override;
    /// <summary>Fires <see cref="OnChange"/>.</summary>
    procedure DoChange; virtual;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into its own caption.</summary>
    /// <param name="AValue">Text to show (knob title).</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: the ancestor <c>TCustomControl</c> answers that it does not take text — without overriding,
    ///   <c>AddControl</c> raises <c>EControlError</c> saying it "does not take text".
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl: like a slider, exposes the two patterns RangeValue + Value for read/write.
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
    { ---- Value ---- }

    { Warning: declaration order = form file streaming order. The side widening the range (Max) goes first. }
    /// <summary>Value to regard as the end of rotation (right end).</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>Value to regard as the start of rotation (left end).</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>Current value. Stored corrected into the <see cref="Min"/>..<see cref="Max"/> range.</summary>
    property Position: Integer read FPosition write SetPosition default 0;
    /// <summary>
    ///   Whether to snap to ticks. When on, the value moves to the nearest tick while dragging.
    /// </summary>
    /// <remarks>
    ///   Warning: the basis is not the major ticks but all divisions including minor ticks
    ///   (<see cref="TickCount"/> × (<see cref="SubTickCount"/> + 1)), so that the visible ticks and the snap places
    ///   do not differ.
    /// </remarks>
    property SnapToTicks: Boolean read FSnapToTicks write SetSnapToTicks default False;
    /// <summary>Whether double-click returns to <see cref="DefaultPosition"/>. Default False.</summary>
    property ResetOnDblClick: Boolean read FResetOnDblClick write FResetOnDblClick default False;
    /// <summary>Value returned to by double-click. Used only when <see cref="ResetOnDblClick"/> is on.</summary>
    property DefaultPosition: Integer read FDefaultPosition write FDefaultPosition default 0;

    { ---- Angle ---- }

    /// <summary>
    ///   Angle (degrees) where <see cref="Min"/> sits. 0 degrees is 3 o'clock, clockwise is positive.
    ///   Default 135 (half past seven).
    /// </summary>
    property StartAngle: Integer read FStartAngle write SetStartAngle default 135;
    /// <summary>
    ///   Angle (degrees) swept from <see cref="Min"/> to <see cref="Max"/>. Default 270.
    /// </summary>
    /// <remarks>
    ///   Warning: at 360 the dead zone disappears — there is no section without value, so rotary dragging is not
    ///   cut in either direction. But start and end are the same place and cannot be told apart by eye, so turn on
    ///   ticks or the value arc too.
    /// </remarks>
    property SweepAngle: Integer read FSweepAngle write SetSweepAngle default 270;

    { ---- Body, indicator ---- }

    /// <summary>Knob body shape.</summary>
    property KnobStyle: TKnobStyle read FKnobStyle write SetKnobStyle default kstFlat;
    /// <summary>
    ///   Body color. With <c>clNone</c> (default), follows the style/theme.
    /// </summary>
    /// <remarks>
    ///   In <c>kstMetallic</c> this color becomes the middle tone, fading brighter above and darker below. In
    ///   <c>kstRing</c> it is the color of the ring itself.
    /// </remarks>
    property KnobColor: TColor read FKnobColor write SetKnobColor default clNone;
    /// <summary>Border color. With <c>clNone</c> (default), follows the style/theme.</summary>
    property BorderColor: TColor read FBorderColor write SetBorderColor default clNone;
    /// <summary>Indicator shape.</summary>
    property Indicator: TKnobIndicator read FIndicator write SetIndicator default kinCapsule;
    /// <summary>Indicator color. With <c>clNone</c> (default), the theme's accent color is used.</summary>
    property IndicatorColor: TColor read FIndicatorColor write SetIndicatorColor default clNone;
    /// <summary>What percent of the body radius the indicator reaches (10-100). Default 74.</summary>
    property IndicatorLength: Integer read FIndicatorLength write SetIndicatorLength default 74;
    /// <summary>Indicator thickness (px at 96 DPI). Default 6.</summary>
    property IndicatorWidth: Integer read FIndicatorWidth write SetIndicatorWidth default 6;

    { ---- Value arc ---- }

    /// <summary>Whether to draw an arc outside the body filled up to the current value. Default False.</summary>
    property ShowArc: Boolean read FShowArc write SetShowArc default False;
    /// <summary>Value arc color. With <c>clNone</c> (default), the theme's accent color is used.</summary>
    property ArcColor: TColor read FArcColor write SetArcColor default clNone;
    /// <summary>Value arc thickness (px at 96 DPI). Default 4.</summary>
    property ArcThickness: Integer read FArcThickness write SetArcThickness default 4;
    /// <summary>Where the value arc fills from.</summary>
    property ArcOrigin: TKnobArcOrigin read FArcOrigin write SetArcOrigin default kaoMin;

    { ---- Ticks ---- }

    /// <summary>Whether to draw ticks around it. Default True.</summary>
    property ShowTicks: Boolean read FShowTicks write SetShowTicks default True;
    /// <summary>Number of divisions the major ticks make. There are <c>TickCount + 1</c> ticks. Default 10.</summary>
    property TickCount: Integer read FTickCount write SetTickCount default 10;
    /// <summary>Number of minor ticks between major ticks. Default 0.</summary>
    property SubTickCount: Integer read FSubTickCount write SetSubTickCount default 0;
    /// <summary>Major tick length (px at 96 DPI). Minor ticks are half this. Default 6.</summary>
    property TickLength: Integer read FTickLength write SetTickLength default 6;
    /// <summary>Tick color. With <c>clNone</c> (default), follows the theme.</summary>
    property TickColor: TColor read FTickColor write SetTickColor default clNone;
    /// <summary>Whether to write values next to major ticks. Default False.</summary>
    property ShowTickLabels: Boolean read FShowTickLabels write SetShowTickLabels default False;
    /// <summary>Tick value format. If empty, writes the integer as is.</summary>
    property TickLabelFormat: string read FTickLabelFormat write SetTickLabelFormat;

    { ---- Text ---- }

    /// <summary>Title. Takes no space if empty.</summary>
    property Caption;
    /// <summary>Title place.</summary>
    property CaptionPos: TKnobTextPos read FCaptionPos write SetCaptionPos default ktpTop;
    /// <summary>Whether to show the current value as text. Default False.</summary>
    property ShowValue: Boolean read FShowValue write SetShowValue default False;
    /// <summary>Current value place. The default is the center of the knob.</summary>
    property ValuePos: TKnobTextPos read FValuePos write SetValuePos default ktpCenter;
    /// <summary>Current value format. If empty, writes the integer as is.</summary>
    property ValueFormat: string read FValueFormat write SetValueFormat;
    /// <summary>
    ///   Text written at the rotation start side. The default is an empty string (hidden).
    /// </summary>
    /// <remarks>
    ///   Warning: to look like a classic knob, put in <c>'MIN'</c>/<c>'MAX'</c>. For why the default is empty see
    ///   <see cref="MaxCaption"/>.
    /// </remarks>
    property MinCaption: string read FMinCaption write SetMinCaption;
    /// <summary>
    ///   Text written at the rotation end side. The default is an empty string (hidden).
    /// </summary>
    /// <remarks>
    ///   Warning: leaving the default empty is not taste but a streaming constraint. A string property is not
    ///   saved in the form file when empty — if the constructor put <c>'MAX'</c>, clearing it in the designer would
    ///   not be recorded, and the text would come back when the form is reopened.
    /// </remarks>
    property MaxCaption: string read FMaxCaption write SetMaxCaption;

    { ---- Events ---- }

    /// <summary>Raised when the value actually changed.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    /// <summary>Warning: the default is True: this control sits on top of the background and is not the background.
    ///   Leaving the ancestor's default (False) leaves a differently colored square just where this control is
    ///   whenever the parent paints with a token other than <c>Theme('bg')</c>.</summary>
    property Transparent default True;  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

const
  /// 눈금·호·몸통 사이 간격(96DPI px).
  KNOB_GAP_96 = 3;
  /// 지시자(막대·선)가 중심에서 떨어져 시작하는 비율 — 이미지의 손잡이 표식과 같은 비례.
  KNOB_IND_INNER = 0.34;

{$REGION 'TKnob'}

constructor TKnob.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  TabStop := True;
  Width := 96;
  Height := 96;

  FMin := 0;
  FMax := 100;
  FPosition := 0;
  FDefaultPosition := 0;
  FResetOnDblClick := False;
  FSnapToTicks := False;

  FStartAngle := 135;
  FSweepAngle := 270;

  FKnobStyle := kstFlat;
  FKnobColor := clNone;
  FBorderColor := clNone;
  FIndicator := kinCapsule;
  FIndicatorColor := clNone;
  FIndicatorLength := 74;
  FIndicatorWidth := 6;

  FShowArc := False;
  FArcColor := clNone;
  FArcThickness := 4;
  FArcOrigin := kaoMin;

  FShowTicks := True;
  FTickCount := 10;
  FSubTickCount := 0;
  FTickLength := 6;
  FTickColor := clNone;
  FShowTickLabels := False;

  FCaptionPos := ktpTop;
  FShowValue := False;
  FValuePos := ktpCenter;
  { 주의: <b>빈 문자열로 둔다.</b> 생성자에서 'MIN'/'MAX' 를 넣으면 디자이너에서 지울 수가
    없다 — TWriter 는 문자열 프로퍼티가 빈 값이면 .dfm 에 <b>쓰지 않으므로</b>, 지운 상태가
    저장되지 않고 다시 열면 생성자 값이 되살아난다. 고전적인 노브 모양이 필요하면 쓰는
    쪽에서 'MIN'/'MAX' 를 넣는다(그 값은 비어 있지 않으므로 정상 저장된다). }
  FMinCaption := '';
  FMaxCaption := '';
end;

function TKnob.AngleFor(APos: Integer): Single;
begin
  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit(FStartAngle);
  end;

  Result := FStartAngle + FSweepAngle * ((APos - FMin) / LRange);
end;

procedure TKnob.CalcGeometry(const ARect: TRect; out ACenter: TPoint;
  out ABodyR, AArcR, ATickR: Integer);
begin
  ACenter := Point((ARect.Left + ARect.Right) div 2, (ARect.Top + ARect.Bottom) div 2);

  var LGap := Sc(KNOB_GAP_96);
  var LR := System.Math.Min(ARect.Width, ARect.Height) div 2;

  { 주의: 바깥에서 안으로 깎아 들어간다 — 눈금 라벨 → 눈금 → 값 호 → 몸통 순.
    몸통 크기를 먼저 정하고 나머지를 바깥에 붙이면 컨트롤 밖으로 삐져나간다. }
  if FShowTicks and FShowTickLabels then
  begin
    LR := LR - D2D.TextHeight('0') - LGap;
  end;

  ATickR := LR;
  if FShowTicks then
  begin
    LR := LR - Sc(FTickLength) - LGap;
  end;

  AArcR := 0;
  if FShowArc then
  begin
    var LThick := Sc(FArcThickness);
    AArcR := LR - LThick div 2;
    LR := LR - LThick - LGap;
  end;

  ABodyR := System.Math.Max(4, LR);
end;

procedure TKnob.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  { 주의: 기반 클래스는 호버를 추적하지 않는다 — CM_MOUSEENTER 핸들러가 없어서, 파생이
    직접 잡지 않으면 <b>누를 수 있는 컨트롤인데 마우스를 올려도 아무 반응이 없다</b>. }
  if not FHovering then
  begin
    FHovering := True;
    Invalidate;
  end;
end;

procedure TKnob.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHovering then
  begin
    FHovering := False;
    Invalidate;
  end;
end;

procedure TKnob.DblClick;
begin
  if FResetOnDblClick then
  begin
    Position := FDefaultPosition;
  end;

  inherited;
end;

procedure TKnob.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

function TKnob.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  { 주의: 포커스가 없으면 받지 않는다 — 커서만 얹었는데 값이 바뀌면 사고다.
    스크롤 중 지나가다 노브 위를 스쳤을 뿐인 경우가 대부분이다. }
  if not Focused then
  begin
    Exit(False);
  end;

  var LStep := KeyStep;
  if ssShift in AShift then
  begin
    LStep := 1;
  end;

  if AWheelDelta > 0 then
  begin
    Position := FPosition + LStep;
  end
  else
  begin
    Position := FPosition - LStep;
  end;

  Result := True;
end;

procedure TKnob.DrawArcValue(const ACenter: TPoint; AR: Integer; AColor: TColor);
begin
  if (AR <= 0) or (FMax <= FMin) then
  begin
    Exit;
  end;

  var LThick := System.Math.Max(1, Sc(FArcThickness));

  var LFrom: Single := FStartAngle;
  if FArcOrigin = kaoCenter then
  begin
    LFrom := AngleFor(FMin + (FMax - FMin) div 2);
  end;

  var LTo := AngleFor(FPosition);
  if SameValue(LFrom, LTo) then
  begin
    Exit;
  end;

  { DrawArc 는 sweep 이 음수면 반시계로 돈다 — 중앙 기준일 때 왼쪽으로 뻗는 경우가 그것이다. }
  D2D.DrawArc(ACenter.X, ACenter.Y, AR, LFrom, LTo - LFrom, AColor, 1.0, LThick);
end;

procedure TKnob.DrawBody(const ACenter: TPoint; AR: Integer; AKnob, ABorder: TColor);
begin
  var LBox := Rect(ACenter.X - AR, ACenter.Y - AR, ACenter.X + AR, ACenter.Y + AR);

  case FKnobStyle of
    kstMetallic:
      begin
        { 주의: 원 밖으로 새지 않게 <b>경로 클립</b>을 씌우고 세로 그라디언트를 칠한다.
          FillRadialGradient 로는 위가 밝고 아래가 어두운 손잡이 느낌이 나오지 않는다
          (그쪽은 가운데가 밝은 구슬이 된다). }
        D2D.BeginPath;
        D2D.PathArc(ACenter.X, ACenter.Y, AR, 0, 2 * Pi);
        D2D.ClosePath;
        D2D.PushClipPath;
        try
          D2D.FillGradientRect(LBox, BlendColor(AKnob, clWhite, 0.22),
            BlendColor(AKnob, clBlack, 0.20), True);
        finally
          D2D.PopClip;
        end;

        { 위쪽은 밝게, 아래쪽은 어둡게 — 테두리 두 겹으로 도드라지게 한다. }
        D2D.DrawEllipse(LBox, BlendColor(AKnob, clBlack, 0.35), 1.0, Sc(1.5));
        D2D.DrawArc(ACenter.X, ACenter.Y, AR - Sc(1), 190, 160,
          BlendColor(AKnob, clWhite, 0.45), 0.65, Sc(1.5));
      end;

    kstRing:
      begin
        D2D.DrawArc(ACenter.X, ACenter.Y, AR - Sc(3), 0, 360, AKnob, 1.0, Sc(6));
      end;

    kstMinimal:
      begin
        D2D.DrawEllipse(LBox, ABorder, 1.0, Sc(1.0));
      end;
  else
    { kstFlat }
    D2D.FillCircle(ACenter.X, ACenter.Y, AR, AKnob);
    D2D.DrawEllipse(LBox, ABorder, 1.0, Sc(1.0));
  end;

  if Focused then
  begin
    var LFocusR := AR + Sc(2);
    D2D.DrawEllipse(Rect(ACenter.X - LFocusR, ACenter.Y - LFocusR,
      ACenter.X + LFocusR, ACenter.Y + LFocusR), Theme('border.focus'), 1.0, Sc(1.5));
  end;
end;

procedure TKnob.DrawEndCaptions(const ACenter: TPoint; AR: Integer; AColor: TColor);
begin
  if (FMinCaption = '') and (FMaxCaption = '') then
  begin
    Exit;
  end;

  var LH := D2D.TextHeight('0');
  var LR := AR + Sc(KNOB_GAP_96);

  { 주의: 고정 좌표(왼쪽 아래·오른쪽 아래)로 박지 않는다 — StartAngle/SweepAngle 을 바꾸면
    끝이 어디로든 가므로, <b>실제 시작·끝 각도</b> 자리에 붙여야 따라간다. }
  for var I := 0 to 1 do
  begin
    var LText := FMinCaption;
    var LDeg := FStartAngle;
    if I = 1 then
    begin
      LText := FMaxCaption;
      LDeg := FStartAngle + FSweepAngle;
    end;

    if LText = '' then
    begin
      Continue;
    end;

    var LRad := DegToRad(LDeg);
    var LX := ACenter.X + Round(LR * Cos(LRad));
    var LY := ACenter.Y + Round(LR * Sin(LRad));
    var LW := D2D.TextWidth(LText);

    D2D.DrawTextRect(Rect(LX - LW, LY - LH div 2, LX + LW, LY + LH div 2),
      LText, taCenter, AColor, 1.0, 0, False);
  end;
end;

procedure TKnob.DrawIndicator(const ACenter: TPoint; AR: Integer; AColor: TColor);
begin
  if (FIndicator = kinNone) or (AR <= 0) then
  begin
    Exit;
  end;

  var LRad := DegToRad(AngleFor(FPosition));
  var LCos := Cos(LRad);
  var LSin := Sin(LRad);

  var LOuter := AR * (EnsureRange(FIndicatorLength, 10, 100) / 100);
  var LInner := AR * KNOB_IND_INNER;
  var LW := System.Math.Max(1, Sc(FIndicatorWidth));

  var LX2 := ACenter.X + Round(LOuter * LCos);
  var LY2 := ACenter.Y + Round(LOuter * LSin);

  case FIndicator of
    kinLine:
      begin
        D2D.DrawLine(ACenter.X + Round(LInner * LCos), ACenter.Y + Round(LInner * LSin),
          LX2, LY2, AColor, 1.0, System.Math.Max(1.0, LW / 2));
      end;

    kinDot:
      begin
        D2D.FillCircle(LX2, LY2, System.Math.Max(2, LW), AColor);
      end;

    kinTriangle:
      begin
        { 바깥을 가리키는 삼각 — 꼭짓점은 지시자 끝, 밑변은 그 안쪽에 수직으로. }
        var LBaseX := ACenter.X + Round((LOuter - LW * 1.6) * LCos);
        var LBaseY := ACenter.Y + Round((LOuter - LW * 1.6) * LSin);
        D2D.FillTriangle(Point(LX2, LY2),
          Point(LBaseX - Round(LW * LSin), LBaseY + Round(LW * LCos)),
          Point(LBaseX + Round(LW * LSin), LBaseY - Round(LW * LCos)), AColor);
      end;
  else
    { kinCapsule — 굵은 막대 양 끝에 원을 얹어 둥근 캡을 만든다.
      주의: D2D 의 기본 선 끝은 평평해서, 선만 그리면 이미지의 손잡이 표식이 되지 않는다. }
    var LX1 := ACenter.X + Round(LInner * LCos);
    var LY1 := ACenter.Y + Round(LInner * LSin);
    var LCapR := System.Math.Max(1, LW div 2);

    D2D.DrawLine(LX1, LY1, LX2, LY2, AColor, 1.0, LW);
    D2D.FillCircle(LX1, LY1, LCapR, AColor);
    D2D.FillCircle(LX2, LY2, LCapR, AColor);
  end;
end;

procedure TKnob.DrawTicks(const ACenter: TPoint; AR: Integer; ATick, ALabelColor: TColor);
begin
  if not FShowTicks then
  begin
    Exit;
  end;

  var LSteps := TickSteps;
  var LSub := System.Math.Max(0, FSubTickCount);
  var LLen := System.Math.Max(1, Sc(FTickLength));
  var LSubLen := System.Math.Max(1, LLen div 2);
  var LLabelH := D2D.TextHeight('0');

  for var I := 0 to LSteps do
  begin
    var LIsMajor := (I mod (LSub + 1)) = 0;
    var LThisLen := LSubLen;
    if LIsMajor then
    begin
      LThisLen := LLen;
    end;

    var LRad := DegToRad(FStartAngle + FSweepAngle * (I / LSteps));
    var LCos := Cos(LRad);
    var LSin := Sin(LRad);
    var LFrom := AR - LThisLen;

    D2D.DrawLine(ACenter.X + Round(LFrom * LCos), ACenter.Y + Round(LFrom * LSin),
      ACenter.X + Round(AR * LCos), ACenter.Y + Round(AR * LSin),
      ATick, 1.0, Sc(1.0));

    if LIsMajor and FShowTickLabels then
    begin
      var LVal := FMin + MulDiv(I, FMax - FMin, LSteps);
      var LTxt := IntToStr(LVal);
      if FTickLabelFormat <> '' then
      begin
        { 서식이 인자와 안 맞아도 노브가 죽으면 안 된다 — 실패하면 숫자만 보여 준다. }
        try
          LTxt := Format(FTickLabelFormat, [LVal]);
        except
          on E: EConvertError do
          begin
            LTxt := IntToStr(LVal);
          end;
        end;
      end;

      var LLR := AR + Sc(KNOB_GAP_96) + LLabelH div 2;
      var LLX := ACenter.X + Round(LLR * LCos);
      var LLY := ACenter.Y + Round(LLR * LSin);
      var LLW := D2D.TextWidth(LTxt);

      { 주의: 눈금 값에 말줄임이 있어서는 안 된다 — 사각을 글자 폭에 맞춰 주고 패딩 0·트리밍 끔. }
      D2D.DrawTextRect(Rect(LLX - LLW, LLY - LLabelH div 2, LLX + LLW, LLY + LLabelH div 2),
        LTxt, taCenter, ALabelColor, 1.0, 0, False);
    end;
  end;
end;

function TKnob.FractionFromPoint(AX, AY: Integer; const ACenter: TPoint): Single;
begin
  var LDeg := RadToDeg(ArcTan2(AY - ACenter.Y, AX - ACenter.X));

  { StartAngle 부터 한 바퀴를 창으로 잡는다. }
  while LDeg < FStartAngle do
  begin
    LDeg := LDeg + 360;
  end;

  while LDeg >= FStartAngle + 360 do
  begin
    LDeg := LDeg - 360;
  end;

  var LRel := LDeg - FStartAngle;
  if LRel <= FSweepAngle then
  begin
    Exit(LRel / FSweepAngle);
  end;

  { 사각지대 — 빈 구간의 가운데를 기준으로 가까운 끝에 붙인다. }
  if LRel < FSweepAngle + (360 - FSweepAngle) / 2 then
  begin
    Result := 1.0;
  end
  else
  begin
    Result := 0.0;
  end;
end;

function TKnob.KeyStep: Integer;
begin
  Result := System.Math.Max(1, (FMax - FMin) div 20);
end;

procedure TKnob.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  var LStep := KeyStep;

  case Key of
    VK_LEFT, VK_DOWN:
      begin
        Position := FPosition - LStep;
      end;
    VK_RIGHT, VK_UP:
      begin
        Position := FPosition + LStep;
      end;
    VK_HOME:
      begin
        Position := FMin;
      end;
    VK_END:
      begin
        Position := FMax;
      end;
    { 주의: PgUp 은 위쪽 화살표와 같은 방향이어야 한다 — TSlider 와 같은 규칙. }
    VK_PRIOR:
      begin
        Position := FPosition + LStep * 5;
      end;
    VK_NEXT:
      begin
        Position := FPosition - LStep * 5;
      end;
  end;
end;

procedure TKnob.Loaded;
begin
  inherited;

  if FMax < FMin then
  begin
    FMax := FMin;
  end;

  FPosition := EnsureRange(FPosition, FMin, FMax);
  Invalidate;
end;

procedure TKnob.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or not Enabled then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  var LCenter: TPoint;
  var LBodyR: Integer;
  var LArcR: Integer;
  var LTickR: Integer;
  CalcGeometry(ClientRect, LCenter, LBodyR, LArcR, LTickR);

  { 주의: 두 번 누르기의 둘째 누름에는 값을 옮기지 않는다 — DblClick 이 기본값으로 되돌린 뒤 이 누름이 다시 누른 각도로
    놓아, 되돌리기가 보이지도 않고 OnChange 만 두 번 났다. }
  if FResetOnDblClick and (ssDouble in AShift) then
  begin
    Exit;
  end;

  FDragging := True;
  FDragValue := FMin + FractionFromPoint(AX, AY, LCenter) * (FMax - FMin);
  FDragCursor := FDragValue;
  Position := Round(SnapValue(FDragValue));
end;

procedure TKnob.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if not FDragging then
  begin
    Exit;
  end;

  var LCenter: TPoint;
  var LBodyR: Integer;
  var LArcR: Integer;
  var LTickR: Integer;
  CalcGeometry(ClientRect, LCenter, LBodyR, LArcR, LTickR);

  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit;
  end;

  { 주의: 변화량은 직전 커서 위치와의 차다. 지금 값과의 차로 잡으면 Shift 미세 조정이 「커서 쪽으로 거리의 1/5 씩 따라붙기」가
    되고, 값이 뒤처져 차이가 범위의 절반을 넘는 순간부터 모든 이동이 아래의 사각지대 판정에 걸려 노브가 얼어붙는다. }
  var LTarget := FMin + FractionFromPoint(AX, AY, LCenter) * LRange;
  var LDelta := LTarget - FDragCursor;
  FDragCursor := LTarget;

  { 주의: 사각지대를 가로지른 이동은 버린다 — 한 번의 마우스 이동이 범위의 절반을 넘을
    수는 없다. 이 줄이 없으면 바닥의 빈 구간을 스치는 순간 값이 MIN↔MAX 로 튄다. }
  if Abs(LDelta) > LRange * 0.5 then
  begin
    Exit;
  end;

  if ssShift in AShift then
  begin
    LDelta := LDelta / 5;
  end;

  FDragValue := EnsureRange(FDragValue + LDelta, FMin, FMax);
  Position := Round(SnapValue(FDragValue));
end;

procedure TKnob.CancelPointerTracking;
begin
  inherited;

  { 주의: 끌거나 누른 채 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 버튼 떼기가 오지 않는다. 그대로 두면 버튼 없이 마우스만 움직여도 값이 돈다 — 상태를 내린다. }
  FDragging := False;
end;

procedure TKnob.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FDragging := False;
  inherited;
end;

procedure TKnob.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LKnob: TColor;
  var LBorder: TColor;
  var LIndicator: TColor;
  var LArc: TColor;
  var LTick: TColor;
  var LTickLabel: TColor;
  var LText: TColor;
  ResolveColors(LKnob, LBorder, LIndicator, LArc, LTick, LTickLabel, LText);

  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, BackgroundColor(Theme('bg')), LBg);
  D2D.Clear(LBg);

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

  { 제목·값 줄을 먼저 떼어 낸 나머지가 노브 자리다. }
  var LArea := ClientRect;
  var LLineH := D2D.TextHeight('0');

  var LCaptionRect := TRect.Empty;
  if (Caption <> '') and (FCaptionPos in [ktpTop, ktpBottom]) then
  begin
    if FCaptionPos = ktpTop then
    begin
      LCaptionRect := Rect(LArea.Left, LArea.Top, LArea.Right, LArea.Top + LLineH);
      LArea.Top := LCaptionRect.Bottom;
    end
    else
    begin
      LCaptionRect := Rect(LArea.Left, LArea.Bottom - LLineH, LArea.Right, LArea.Bottom);
      LArea.Bottom := LCaptionRect.Top;
    end;
  end;

  var LValueRect := TRect.Empty;
  if FShowValue and (FValuePos in [ktpTop, ktpBottom]) then
  begin
    if FValuePos = ktpTop then
    begin
      LValueRect := Rect(LArea.Left, LArea.Top, LArea.Right, LArea.Top + LLineH);
      LArea.Top := LValueRect.Bottom;
    end
    else
    begin
      LValueRect := Rect(LArea.Left, LArea.Bottom - LLineH, LArea.Right, LArea.Bottom);
      LArea.Bottom := LValueRect.Top;
    end;
  end;

  { MIN/MAX 글자는 눈금 바깥에 놓이므로 아래·양옆으로 한 줄만큼 자리를 비워 준다. }
  if (FMinCaption <> '') or (FMaxCaption <> '') then
  begin
    LArea.Inflate(-LLineH, -LLineH div 2);
  end;

  var LCenter: TPoint;
  var LBodyR: Integer;
  var LArcR: Integer;
  var LTickR: Integer;
  CalcGeometry(LArea, LCenter, LBodyR, LArcR, LTickR);

  DrawTicks(LCenter, LTickR, LTick, LTickLabel);

  if FShowArc then
  begin
    DrawArcValue(LCenter, LArcR, LArc);
  end;

  DrawBody(LCenter, LBodyR, LKnob, LBorder);
  DrawIndicator(LCenter, LBodyR, LIndicator);
  DrawEndCaptions(LCenter, LTickR, LTickLabel);

  if not LCaptionRect.IsEmpty then
  begin
    D2D.DrawTextRect(LCaptionRect, Caption, taCenter, LText);
  end;

  if FShowValue then
  begin
    if FValuePos = ktpCenter then
    begin
      D2D.DrawTextRect(Rect(LCenter.X - LBodyR, LCenter.Y - LLineH div 2,
        LCenter.X + LBodyR, LCenter.Y + LLineH div 2), ValueText, taCenter, LText);
    end
    else
    if not LValueRect.IsEmpty then
    begin
      D2D.DrawTextRect(LValueRect, ValueText, taCenter, LText);
    end;
  end;
end;

procedure TKnob.ResolveColors(out AKnob, ABorder, AIndicator, AArc, ATick,
  ATickLabel, AText: TColor);
begin
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  if FKnobColor <> clNone then
  begin
    AKnob := FKnobColor;
  end
  else
  begin
    ResolveStyleColor(LStyle.Bg, Theme('control.bg'), AKnob);
  end;

  { 호버 — 몸통을 조금 들어 올린다. 노브는 잡아 돌리는 물건이라 "여기가 잡힌다"가
    보여야 한다. }
  if FHovering and Enabled then
  begin
    AKnob := BlendColor(AKnob, clWhite, 0.12);
  end;

  if FBorderColor <> clNone then
  begin
    ABorder := FBorderColor;
  end
  else
  begin
    ResolveStyleColor(LStyle.BorderColor, Theme('border'), ABorder);
  end;

  if FIndicatorColor <> clNone then
  begin
    AIndicator := FIndicatorColor;
  end
  else
  begin
    ResolveStyleColor(ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), AIndicator);
  end;

  AArc := FArcColor;
  if AArc = clNone then
  begin
    AArc := AIndicator;
  end;

  ATick := FTickColor;
  if ATick = clNone then
  begin
    ATick := Theme('border.subtle');
  end;

  ATickLabel := Theme('text.secondary');
  ResolveStyleColor(LStyle.Fg, Theme('text'), AText);
end;

procedure TKnob.SetArcColor(AValue: TColor);
begin
  if FArcColor <> AValue then
  begin
    FArcColor := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetArcOrigin(AValue: TKnobArcOrigin);
begin
  if FArcOrigin <> AValue then
  begin
    FArcOrigin := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetArcThickness(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 64);
  if FArcThickness <> AValue then
  begin
    FArcThickness := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetBorderColor(AValue: TColor);
begin
  if FBorderColor <> AValue then
  begin
    FBorderColor := AValue;
    Invalidate;
  end;
end;

function TKnob.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TKnob.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TKnob.SetCaptionPos(AValue: TKnobTextPos);
begin
  if FCaptionPos <> AValue then
  begin
    FCaptionPos := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetIndicator(AValue: TKnobIndicator);
begin
  if FIndicator <> AValue then
  begin
    FIndicator := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetIndicatorColor(AValue: TColor);
begin
  if FIndicatorColor <> AValue then
  begin
    FIndicatorColor := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetIndicatorLength(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 10, 100);
  if FIndicatorLength <> AValue then
  begin
    FIndicatorLength := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetIndicatorWidth(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 64);
  if FIndicatorWidth <> AValue then
  begin
    FIndicatorWidth := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetKnobColor(AValue: TColor);
begin
  if FKnobColor <> AValue then
  begin
    FKnobColor := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetKnobStyle(AValue: TKnobStyle);
begin
  if FKnobStyle <> AValue then
  begin
    FKnobStyle := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetMax(AValue: Integer);
begin
  if not (csLoading in ComponentState) and (AValue < FMin) then
  begin
    AValue := FMin;
  end;

  if FMax <> AValue then
  begin
    FMax := AValue;
    { 잘린 값도 바뀐 값이다 — 설정자를 거쳐 OnChange·보조기술 통지를 낸다. 필드에 바로 쓰면 값을 묶어 둔 쪽이 옛 값에
      남는다. }
    if not (csLoading in ComponentState) and (FPosition > FMax) then
    begin
      Position := FMax;
    end;

    Invalidate;
  end;
end;

procedure TKnob.SetMaxCaption(const AValue: string);
begin
  if FMaxCaption <> AValue then
  begin
    FMaxCaption := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetMin(AValue: Integer);
begin
  if not (csLoading in ComponentState) and (AValue > FMax) then
  begin
    AValue := FMax;
  end;

  if FMin <> AValue then
  begin
    FMin := AValue;
    if not (csLoading in ComponentState) and (FPosition < FMin) then
    begin
      Position := FMin;
    end;

    Invalidate;
  end;
end;

procedure TKnob.SetMinCaption(const AValue: string);
begin
  if FMinCaption <> AValue then
  begin
    FMinCaption := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetPosition(AValue: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    AValue := EnsureRange(AValue, FMin, FMax);
  end;

  if FPosition = AValue then
  begin
    Exit;
  end;

  { 주의: 값이 바뀐 이 자리에서만 보조기술에 알린다 — 노브는 포커스가 그대로인 채 값만
    바뀌는 자리라, 알리지 않으면 스크린리더가 아무 일도 없었다고 여긴다. }
  var LOld := FPosition;
  FPosition := AValue;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LOld, FPosition);

  Invalidate;
  DoChange;
end;

procedure TKnob.SetShowArc(AValue: Boolean);
begin
  if FShowArc <> AValue then
  begin
    FShowArc := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetShowTickLabels(AValue: Boolean);
begin
  if FShowTickLabels <> AValue then
  begin
    FShowTickLabels := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetShowTicks(AValue: Boolean);
begin
  if FShowTicks <> AValue then
  begin
    FShowTicks := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetShowValue(AValue: Boolean);
begin
  if FShowValue <> AValue then
  begin
    FShowValue := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetSnapToTicks(AValue: Boolean);
begin
  if FSnapToTicks <> AValue then
  begin
    FSnapToTicks := AValue;
    if FSnapToTicks then
    begin
      Position := Round(SnapValue(FPosition));
    end;
  end;
end;

procedure TKnob.SetStartAngle(AValue: Integer);
begin
  if FStartAngle <> AValue then
  begin
    FStartAngle := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetSubTickCount(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 0, 20);
  if FSubTickCount <> AValue then
  begin
    FSubTickCount := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetSweepAngle(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 30, 360);
  if FSweepAngle <> AValue then
  begin
    FSweepAngle := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetTickColor(AValue: TColor);
begin
  if FTickColor <> AValue then
  begin
    FTickColor := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetTickCount(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 200);
  if FTickCount <> AValue then
  begin
    FTickCount := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetTickLabelFormat(const AValue: string);
begin
  if FTickLabelFormat <> AValue then
  begin
    FTickLabelFormat := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetTickLength(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 64);
  if FTickLength <> AValue then
  begin
    FTickLength := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    Invalidate;
  end;
end;

procedure TKnob.SetValuePos(AValue: TKnobTextPos);
begin
  if FValuePos <> AValue then
  begin
    FValuePos := AValue;
    Invalidate;
  end;
end;

function TKnob.SnapValue(AValue: Single): Single;
begin
  Result := AValue;
  if not FSnapToTicks then
  begin
    Exit;
  end;

  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit;
  end;

  var LSteps := TickSteps;
  var LIdx := Round((AValue - FMin) / LRange * LSteps);
  Result := FMin + LIdx * LRange / LSteps;
end;

procedure TKnob.ThemeChanged;
begin
  Invalidate;
end;

function TKnob.TickSteps: Integer;
begin
  { 총 분할 수 = TickCount × (SubTickCount + 1) — 그래야 주 눈금이 항상 격자에 얹힌다
    (TSlider 의 눈금 규칙과 같다). }
  Result := System.Math.Max(1, FTickCount) * (System.Math.Max(0, FSubTickCount) + 1);
end;

function TKnob.ValueText: string;
begin
  if FValueFormat = '' then
  begin
    Result := IntToStr(FPosition);
    Exit;
  end;

  { 서식이 인자와 안 맞아도 노브가 죽으면 안 된다 — 실패하면 숫자만 보여 준다. }
  try
    Result := Format(FValueFormat, [FPosition]);
  except
    on E: EConvertError do
    begin
      Result := IntToStr(FPosition);
    end;
  end;
end;

function TKnob.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

function TKnob.UIARole: TUIARole;
begin
  Result := urSlider;
end;

function TKnob.UIAName: string;
begin
  Result := Caption;
  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TKnob.UIAValue: string;
begin
  // 주의: RangeValue 만 노출하면 값을 읽지 못하는 소비자가 많다 — TSlider 와 같이 둘 다 준다.
  Result := IntToStr(FPosition);
end;

function TKnob.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue, upValue];
end;

function TKnob.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TKnob.UIAInvoke;
begin
  // 노브는 Invoke 패턴 미지원 — 무동작.
end;

function TKnob.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TKnob.UIAToggle;
begin
  // 노브는 Toggle 패턴 미지원 — 무동작.
end;

function TKnob.UIAReadOnly: Boolean;
begin
  // 주의: 진행바와 달리 <b>사용자가 값을 바꿀 수 있는</b> 컨트롤이다.
  Result := not Enabled;
end;

procedure TKnob.UIASetValue(const AValue: string);
begin
  var LValue := 0;
  if TryStrToInt(Trim(AValue), LValue) then
  begin
    Position := LValue;
  end;
end;

function TKnob.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TKnob.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TKnob.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TKnob.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TKnob.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TKnob.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TKnob.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TKnob.UIARange: TUIARange;
begin
  Result.Value := FPosition;
  Result.Min := FMin;
  Result.Max := FMax;
  Result.SmallChange := 1;
  Result.LargeChange := KeyStep;
  Result.ReadOnly := not Enabled;
end;

procedure TKnob.UIARangeSetValue(const AValue: Double);
begin
  Position := Round(AValue);
end;

function TKnob.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TKnob.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
