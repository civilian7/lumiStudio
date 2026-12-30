{ Analog gauge (instrument) - dial + needle + value.

  Warning: the key is 'the face once, only the needle each time'. The dial stays the same when the value changes, and
  redrawing it every frame would recompute all ticks, labels and band colors. The face is baked into one offscreen
  bitmap, and when the value changes that bitmap is placed and only the needle is drawn.

  The face can be made two ways.
    gfBuiltin - draws ticks, labels and band colors itself. Follows Min/Max and the theme.
    gfSvg     - draws the FaceSvg artwork. For decorative instruments (bezel, segmented rings and so on).

  Both use the same cache, so the cost when the value changes is 'one bitmap + needle' either way. }
unit Vcl.Gauge;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,        { TRect - return type of DialRect }
  System.UITypes,
  Winapi.D2D1,
  Winapi.Messages,  { TMessage · CM_TEXTCHANGED — caption update hook }
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl: screen readers and UI automation }
{$ENDREGION}

type
  /// <summary>What to draw the dial with.</summary>
  TGaugeFace = (
    /// <summary>
    ///   Built in rendering - draws bezel, ticks, tick labels and band colors itself.
    ///   Follows <c>Minimum</c>/<c>Maximum</c> and the theme.
    /// </summary>
    gfBuiltin,
    /// <summary>
    ///   Draws the artwork of <see cref="TGauge.FaceSvg"/>. For decorative instruments.
    /// </summary>
    /// <remarks>
    ///   Warning: the picture is fixed, so changing <c>Minimum</c>/<c>Maximum</c> leaves the numbers in the picture.
    ///   If the tick numbers must follow the data, use <c>gfBuiltin</c>.
    /// </remarks>
    gfSvg
  );

  /// <summary>Needle shape.</summary>
  TGaugeNeedle = (
    /// <summary>Needle wide at the root and pointed at the tip (default).</summary>
    gnTaper,
    /// <summary>Straight line of constant width.</summary>
    gnLine,
    /// <summary>Needle with an arrowhead at the tip.</summary>
    gnArrow,
    /// <summary>No needle - to show only band colors and the value.</summary>
    gnNone
  );

  /// <summary>Where vertically to put text inside the dial.</summary>
  TGaugeTextPos = (
    /// <summary>
    ///   Decides automatically by situation. Dead center if there is neither needle nor center cap; otherwise it
    ///   avoids the center and uses free space below (value) or above (caption).
    /// </summary>
    gtpAuto,
    /// <summary>Center of the dial.</summary>
    gtpCenter,
    /// <summary>Above the center.</summary>
    gtpAbove,
    /// <summary>Below the center.</summary>
    gtpBelow,
    /// <summary>Attached to the bottom edge of the dial.</summary>
    gtpBottom
  );

  TGauge = class;

  /// <summary>Value band to mark with color on the dial (for example a warning area).</summary>
  TGaugeRange = class(TCollectionItem)
  private
    FColor: TColor;
    FEndValue: Double;
    FStartValue: Double;

    procedure SetColor(AValue: TColor);
    procedure SetEndValue(AValue: Double);
    procedure SetStartValue(AValue: Double);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Band color. Not drawn if <c>clNone</c>.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>End value of the band.</summary>
    property EndValue: Double read FEndValue write SetEndValue;
    /// <summary>Start value of the band.</summary>
    property StartValue: Double read FStartValue write SetStartValue;
  end;

  /// <summary>List of value bands.</summary>
  TGaugeRanges = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGaugeRange;
    procedure SetItem(AIndex: Integer; AValue: TGaugeRange);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds one band.</summary>
    /// <param name="AStart">Start value.</param>
    /// <param name="AEnd">End value.</param>
    /// <param name="AColor">Band color.</param>
    /// <returns>The added band.</returns>
    function Add(AStart, AEnd: Double; AColor: TColor): TGaugeRange; overload;

    /// <summary>Accesses a band by index.</summary>
    property Items[AIndex: Integer]: TGaugeRange read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Analog gauge. A needle points at the value on the dial, with the value written in the middle.
  /// </summary>
  /// <remarks>
  ///   <para>Angles are in degrees, 3 o'clock is 0 and clockwise is positive. To start at bottom left and end at
  ///   bottom right like a car dashboard use <c>StartAngle=135, SweepAngle=270</c> (default).
  ///   A half circle is <c>StartAngle=180, SweepAngle=180</c>, a full circle <c>SweepAngle=360</c>.</para>
  ///   <code>
  ///   Gauge.Minimum := 0;
  ///   Gauge.Maximum := 200;
  ///   Gauge.MajorTicks := 8;
  ///   Gauge.Ranges.Add(160, 200, clRed);
  ///   Gauge.Value := 137;          // the needle glides if AnimateValue
  ///   </code>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TGauge = class(TCustomControl, IAccessibleControl)
  private
    FAnimateValue: Boolean;
    FAnimationMs: Integer;
    FCapColor: TColor;
    FCapRadius: Integer;
    FCaptionOffset: Integer;
    FCaptionPosition: TGaugeTextPos;
    FFace: TGaugeFace;
    FFaceSvg: TStrings;
    FMajorTicks: Integer;
    FMaximum: Double;
    FMinimum: Double;
    FMinorTicks: Integer;
    FNeedle: TGaugeNeedle;
    FNeedleColor: TColor;
    FNeedleLength: Integer;
    FNeedleWidth: Integer;
    FRanges: TGaugeRanges;
    FRangeThickness: Integer;
    FShowTrack: Boolean;
    FTrackColor: TColor;
    FRoundCaps: Boolean;
    FGlowIntensity: Single;
    FShowBezel: Boolean;
    FShowTickLabels: Boolean;
    FShowValue: Boolean;
    FStartAngle: Integer;
    FSweepAngle: Integer;
    FTickLabelFormat: string;
    FUnits: string;
    FValue: Double;
    FValueColor: TColor;
    FValueFontSize: Integer;
    FValueFormat: string;
    FValueText: string;
    FValueOffset: Integer;
    FValuePosition: TGaugeTextPos;

    { --- Face cache --- }
    FFaceBitmap: ID2D1Bitmap;
    FFaceDirty: Boolean;
    FFaceKey: string;
    FLastDeviceGen: Cardinal;

    { --- Needle animation --- }
    FDisplayValue: Double;

    FOnValueChanged: TNotifyEvent;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure FaceSvgChanged(ASender: TObject);
    function  ScF(AValue: Single): Single;
    procedure SetAnimationMs(AValue: Integer);
    procedure SetCapColor(AValue: TColor);
    procedure SetCapRadius(AValue: Integer);
    procedure SetCaptionOffset(AValue: Integer);
    procedure SetCaptionPosition(AValue: TGaugeTextPos);
    procedure SetFace(AValue: TGaugeFace);
    procedure SetFaceSvg(AValue: TStrings);
    procedure SetMajorTicks(AValue: Integer);
    procedure SetMaximum(AValue: Double);
    procedure SetMinimum(AValue: Double);
    procedure SetMinorTicks(AValue: Integer);
    procedure SetNeedle(AValue: TGaugeNeedle);
    procedure SetNeedleColor(AValue: TColor);
    procedure SetNeedleLength(AValue: Integer);
    procedure SetNeedleWidth(AValue: Integer);
    procedure SetRanges(AValue: TGaugeRanges);
    procedure SetRangeThickness(AValue: Integer);
    procedure SetShowTrack(AValue: Boolean);
    procedure SetTrackColor(AValue: TColor);
    procedure SetRoundCaps(AValue: Boolean);
    procedure SetGlowIntensity(AValue: Single);
    procedure SetShowBezel(AValue: Boolean);
    procedure SetShowTickLabels(AValue: Boolean);
    procedure SetShowValue(AValue: Boolean);
    procedure SetStartAngle(AValue: Integer);
    procedure SetSweepAngle(AValue: Integer);
    procedure SetTickLabelFormat(const AValue: string);
    procedure SetUnits(const AValue: string);
    procedure SetValue(AValue: Double);
    procedure SetValueColor(AValue: TColor);
    procedure SetValueFontSize(AValue: Integer);
    procedure SetValueFormat(const AValue: string);
    procedure SetValueOffset(AValue: Integer);
    procedure SetValuePosition(AValue: TGaugeTextPos);
    procedure SetValueText(const AValue: string);

    /// <summary>
    ///   Resolves <c>gtpAuto</c> into an actual position.
    /// </summary>
    /// <param name="APos">Specified position.</param>
    /// <param name="AIsValue">True for the value, False for the caption.</param>
    /// <returns>A concrete position that is not <c>gtpAuto</c>.</returns>
    function  ResolveTextPos(APos: TGaugeTextPos; AIsValue: Boolean): TGaugeTextPos;
    /// <summary>
    ///   Top coordinate at which to draw a text block. Confined so it does not leave the dial.
    /// </summary>
    /// <param name="ADial">Dial rectangle.</param>
    /// <param name="APos">Resolved position (not <c>gtpAuto</c>).</param>
    /// <param name="AOffsetPct">Extra shift relative to the radius (%). Negative moves up.</param>
    /// <param name="AHeight">Text height.</param>
    /// <returns>Y coordinate to draw at.</returns>
    function  TextBlockTop(const ADial: TRect; APos: TGaugeTextPos;
      AOffsetPct: Integer; AHeight: Single): Integer;

    /// <summary>Checks that the face bitmap is current and bakes it again if not.</summary>
    procedure EnsureFaceBitmap;
    /// <summary>Draws the face (bezel, bands, ticks, labels or SVG) on the current render target.</summary>
    procedure PaintFace;
    /// <summary>Draws the needle and center cap.</summary>
    procedure PaintNeedle;
    /// <summary>Draws the value, unit and caption.</summary>
    procedure PaintTexts;
    procedure ReadMaximumIsZero(AReader: TReader);
    procedure WriteMaximumIsZero(AWriter: TWriter);
    function  IsRangesStored: Boolean;
    function  IsMaximumStored: Boolean;
    function  IsTickLabelFormatStored: Boolean;
    function  IsValueFormatStored: Boolean;
  protected
    procedure MetricsChanged; override;
    procedure Resize; override;
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Stores a maximum of 0 separately - 0 in a floating property is not written to the form file and returns to the
/// constructor's 100.</summary>
    procedure DefineProperties(AFiler: TFiler); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Applies the current theme colors again.</summary>
    procedure ApplyTheme; override;

    /// <summary>
    ///   Makes the dial be baked again. Call after changing something that affects ticks, bands or size.
    /// </summary>
    /// <remarks>Property setters call it themselves, so usually there is no need to call it.</remarks>
    procedure InvalidateFace;

    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into its own caption.</summary>
    /// <param name="AValue">Text to show (gauge title).</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: the ancestor <c>TCustomControl</c> answers that it takes no text - without overriding,
    ///   <c>AddControl</c> raises <c>EControlError</c> saying "takes no text".
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    /// <summary>Moves the value immediately (without animation).</summary>
    /// <param name="AValue">New value.</param>
    procedure SetValueNow(AValue: Double);

    /// <summary>Converts a value to an angle.</summary>
    /// <param name="AValue">Value.</param>
    /// <returns>Angle in degrees. 3 o'clock is 0 and clockwise is positive.</returns>
    function ValueToAngle(AValue: Double): Double;

    /// <summary>Square area where the dial is placed.</summary>
    /// <returns>Dial rectangle (client coordinates).</returns>
    function DialRect: TRect;

    { IAccessibleControl - the dial is RangeValue itself (value, minimum, maximum). }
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
    function  UIACanSelectMultiple: Boolean;

    /// <summary>The value the needle actually points at - differs from the target during animation.</summary>
    property DisplayValue: Double read FDisplayValue;
  published
    /// <summary>If True (default), the needle glides when the value changes.</summary>
    property AnimateValue: Boolean read FAnimateValue write FAnimateValue default True;
    /// <summary>Needle animation time (milliseconds). Default 450.</summary>
    property AnimationMs: Integer read FAnimationMs write SetAnimationMs default 450;
    /// <summary>Center cap color. <c>clNone</c> uses the needle color.</summary>
    property CapColor: TColor read FCapColor write SetCapColor default clNone;
    /// <summary>Center cap radius (96 DPI logical value). 0 does not draw it. Default 7.</summary>
    property CapRadius: Integer read FCapRadius write SetCapRadius default 7;
    /// <summary>Description written above the middle value.</summary>
    property Caption;
    /// <summary>Moves the caption position further by this % of the radius. Negative moves up. Default 0.</summary>
    property CaptionOffset: Integer read FCaptionOffset write SetCaptionOffset default 0;
    /// <summary>Vertical position of the caption. Default automatic.</summary>
    property CaptionPosition: TGaugeTextPos read FCaptionPosition write SetCaptionPosition default gtpAuto;
    /// <summary>What to draw the dial with.</summary>
    property Face: TGaugeFace read FFace write SetFace default gfBuiltin;
    /// <summary>
    ///   SVG document to draw when <c>Face = gfSvg</c>. Stretched to fit the dial rectangle.
    /// </summary>
    property FaceSvg: TStrings read FFaceSvg write SetFaceSvg;
    /// <summary>Number of major ticks (number of intervals). There is one more tick line than this. Default 8.</summary>
    property MajorTicks: Integer read FMajorTicks write SetMajorTicks default 8;
    /// <summary>Scale maximum. Default 100.</summary>
    property Maximum: Double read FMaximum write SetMaximum stored IsMaximumStored;
    /// <summary>Scale minimum. Default 0.</summary>
    property Minimum: Double read FMinimum write SetMinimum;
    /// <summary>Number of minor ticks between major ticks. 0 draws none. Default 4.</summary>
    property MinorTicks: Integer read FMinorTicks write SetMinorTicks default 4;
    /// <summary>Needle shape.</summary>
    property Needle: TGaugeNeedle read FNeedle write SetNeedle default gnTaper;
    /// <summary>Needle color. <c>clNone</c> is the theme's accent color.</summary>
    property NeedleColor: TColor read FNeedleColor write SetNeedleColor default clNone;
    /// <summary>Needle length (% of the dial radius). Default 78.</summary>
    property NeedleLength: Integer read FNeedleLength write SetNeedleLength default 78;
    /// <summary>Needle root thickness (96 DPI logical value). Default 6.</summary>
    property NeedleWidth: Integer read FNeedleWidth write SetNeedleWidth default 6;
    /// <summary>Value bands to mark with color.</summary>
    property Ranges: TGaugeRanges read FRanges write SetRanges stored IsRangesStored;
    /// <summary>Thickness of the band strip (96 DPI logical value). Default 8.</summary>
    property RangeThickness: Integer read FRangeThickness write SetRangeThickness default 8;

    /// <summary>
    ///   First lays down a faint strip over the whole scale width (Min to Max) where the bands are placed.
    /// </summary>
    /// <remarks>
    ///   Warning: turn it on when used as a progress display. With a single band from <c>0 to the current value</c>,
    ///   without it only the filled part shows and "how far it can fill" is not on screen. With the track, the empty
    ///   part remains and the ratio is seen at a glance.
    /// </remarks>
    property ShowTrack: Boolean read FShowTrack write SetShowTrack default False;

    /// <summary>Track color. <c>clNone</c> (default) uses the theme's <c>chart.border</c>.</summary>
    property TrackColor: TColor read FTrackColor write SetTrackColor default clNone;

    /// <summary>Draws bands and track as lines with round ends.</summary>
    /// <remarks>
    ///   Warning: when off (default) they are drawn as filled strips with square ends. When on they are drawn as
    ///   strokes of the same thickness, so the ends are round - suits progress display.
    ///   Warning: with several bands, the places where they touch are rounded too and look separated. When bands are
    ///   joined end to end, as on a dial, do not turn it on.
    /// </remarks>
    property RoundCaps: Boolean read FRoundCaps write SetRoundCaps default False;

    /// <summary>Strength of the light bleeding around the bands (0=none to 1). Default 0.</summary>
    /// <remarks>
    ///   Warning: <c>FillGlow</c> is not used - it spreads around a single point, so it does not glow along the arc.
    ///   Here the same arc is drawn twice, wider and faint, and then the main line is laid over it to give a
    ///   fluorescent feel.
    /// </remarks>
    property GlowIntensity: Single read FGlowIntensity write SetGlowIntensity;
    /// <summary>If True (default), draws the outer border (bezel).</summary>
    property ShowBezel: Boolean read FShowBezel write SetShowBezel default True;
    /// <summary>If True (default), writes a number at each major tick.</summary>
    property ShowTickLabels: Boolean read FShowTickLabels write SetShowTickLabels default True;
    /// <summary>If True (default), writes the current value in the middle.</summary>
    property ShowValue: Boolean read FShowValue write SetShowValue default True;
    /// <summary>Angle where the scale starts (degrees). 3 o'clock is 0 and clockwise is positive. Default 135.</summary>
    property StartAngle: Integer read FStartAngle write SetStartAngle default 135;
    /// <summary>Angle the scale sweeps (degrees). Default 270. A half circle is 180, a full circle 360.</summary>
    property SweepAngle: Integer read FSweepAngle write SetSweepAngle default 270;
    /// <summary>Format of tick numbers (<c>Format</c> string). Default <c>'%g'</c>.</summary>
    property TickLabelFormat: string read FTickLabelFormat write SetTickLabelFormat stored IsTickLabelFormatStored;
    /// <summary>Unit appended after the value (for example <c>'km/h'</c>).</summary>
    property Units: string read FUnits write SetUnits;
    /// <summary>Current value. Clamped when out of range.</summary>
    property Value: Double read FValue write SetValue;
    /// <summary>Text color of the middle value. <c>clNone</c> (default) uses the theme's body color.</summary>
    /// <remarks>
    ///   Warning: <c>Font.Color</c> is not used for this text - together with tick numbers and caption it follows
    ///   theme tokens. Use this property to match contrast on screens that paint the background themselves (dark HUD
    ///   and so on).
    /// </remarks>
    property ValueColor: TColor read FValueColor write SetValueColor default clNone;
    /// <summary>
    ///   Font size (pt) of the middle value. 0 (default) decides automatically by the dial size.
    /// </summary>
    /// <remarks>
    ///   Even when automatic, if it exceeds the dial width it shrinks until it does not - so a text with a unit does
    ///   not stick out of the dial.
    /// </remarks>
    property ValueFontSize: Integer read FValueFontSize write SetValueFontSize default 0;
    /// <summary>Format of the middle value (<c>Format</c> string). Default <c>'%.0f'</c>.</summary>
    property ValueFormat: string read FValueFormat write SetValueFormat stored IsValueFormatStored;
    /// <summary>Moves the value position further by this % of the radius. Negative moves up. Default 0.</summary>
    property ValueOffset: Integer read FValueOffset write SetValueOffset default 0;
    /// <summary>
    ///   Writes this text as it is in the middle instead of <c>Value</c>. If empty (default), writes the value
    ///   formatted with <c>ValueFormat</c>.
    /// </summary>
    /// <remarks>
    ///   For gauges where the fill ratio of the arc and the unit of the number to show differ - for example network
    ///   usage makes sense when the arc fills as "% of link speed" while the text says <c>'31 KB/s'</c>.
    ///   <c>ValueFormat</c> takes just one <c>Double</c>, so it cannot make such a text.
    ///   Warning: when set, <c>Units</c> is not appended - it is taken as a finished text including the unit.
    /// </remarks>
    property ValueText: string read FValueText write SetValueText;
    /// <summary>
    ///   Vertical position of the value. Default automatic - dead center with neither needle nor cap, otherwise
    ///   below.
    /// </summary>
    property ValuePosition: TGaugeTextPos read FValuePosition write SetValuePosition default gtpAuto;

    /// <summary>Raised after <see cref="Value"/> changes (when the animation starts).</summary>
    property OnValueChanged: TNotifyEvent read FOnValueChanged write FOnValueChanged;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property ParentFont;
    property PopupMenu;
    property ShowHint;
    property Visible;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.Canvas,
  Vcl.Themes,
  Vcl.UIAutomation;   { UIA_RangeValueValuePropertyId }
{$ENDREGION}

const
  { 아래 값은 모두 96DPI 기준 논리 픽셀이다. 쓰는 자리에서 CurrentPPI 로 스케일한다. }
  CPAD = 6;              // 다이얼 바깥 여백
  CBEZEL_W = 2;          // 베젤 두께
  CTICK_MAJOR = 10;      // 큰 눈금 길이
  CTICK_MINOR = 5;       // 작은 눈금 길이
  CTICK_MAJOR_W = 2;     // 큰 눈금 두께
  CTICK_MINOR_W = 1;     // 작은 눈금 두께
  CLABEL_GAP = 6;        // 눈금선과 숫자 사이 간격
  CNEEDLE_TAIL = 12;     // 바늘 뒤쪽으로 나오는 길이(반지름 대비 %)

{$REGION 'TGaugeRange'}
constructor TGaugeRange.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FColor := clNone;
end;

procedure TGaugeRange.Assign(ASource: TPersistent);
begin
  if not (ASource is TGaugeRange) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TGaugeRange(ASource);
  FColor := LSrc.FColor;
  FEndValue := LSrc.FEndValue;
  FStartValue := LSrc.FStartValue;

  Changed(False);
end;

function TGaugeRange.GetDisplayName: string;
begin
  Result := Format('%g ~ %g', [FStartValue, FEndValue]);
end;

procedure TGaugeRange.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TGaugeRange.SetEndValue(AValue: Double);
begin
  if not SameValue(FEndValue, AValue) then
  begin
    FEndValue := AValue;
    Changed(False);
  end;
end;

procedure TGaugeRange.SetStartValue(AValue: Double);
begin
  if not SameValue(FStartValue, AValue) then
  begin
    FStartValue := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TGaugeRanges'}
constructor TGaugeRanges.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGaugeRange);
end;

function TGaugeRanges.Add(AStart, AEnd: Double; AColor: TColor): TGaugeRange;
begin
  Result := TGaugeRange(inherited Add);

  BeginUpdate;
  try
    Result.StartValue := AStart;
    Result.EndValue := AEnd;
    Result.Color := AColor;
  finally
    EndUpdate;
  end;
end;

function TGaugeRanges.GetItem(AIndex: Integer): TGaugeRange;
begin
  Result := TGaugeRange(inherited Items[AIndex]);
end;

procedure TGaugeRanges.SetItem(AIndex: Integer; AValue: TGaugeRange);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TGaugeRanges.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 구간은 정면의 일부다 — 바뀌면 눈금판을 다시 구워야 한다. }
  if Owner is TGauge then
  begin
    TGauge(Owner).InvalidateFace;
  end;
end;
{$ENDREGION}

{$REGION 'TGauge'}
function TGauge.IsValueFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FValueFormat = '%.0f');
end;

function TGauge.IsTickLabelFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FTickLabelFormat = '%g');
end;

function TGauge.IsMaximumStored: Boolean;
begin
  Result := Abs(FMaximum - 100) > 1E-9;
end;

function TGauge.IsRangesStored: Boolean;
begin
  Result := Ranges.Count > 0;
end;

constructor TGauge.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FAnimateValue := True;
  FAnimationMs := 450;
  FCapColor := clNone;
  FCapRadius := 7;
  FFace := gfBuiltin;
  FFaceDirty := True;
  FMajorTicks := 8;
  FMaximum := 100;
  FMinimum := 0;
  FMinorTicks := 4;
  FNeedle := gnTaper;
  FNeedleColor := clNone;
  FNeedleLength := 78;
  FNeedleWidth := 6;
  FRangeThickness := 8;
  FShowTrack := False;
  FTrackColor := clNone;
  FRoundCaps := False;
  FGlowIntensity := 0;
  FShowBezel := True;
  FShowTickLabels := True;
  FShowValue := True;
  FStartAngle := 135;
  FSweepAngle := 270;
  FTickLabelFormat := '%g';
  FValueColor := clNone;
  FValueFormat := '%.0f';

  FRanges := TGaugeRanges.Create(Self);

  var LSvg := TStringList.Create;
  LSvg.OnChange := FaceSvgChanged;
  FFaceSvg := LSvg;

  Width := 200;
  Height := 200;
end;

destructor TGauge.Destroy;
begin
  FFaceBitmap := nil;
  FreeAndNil(FRanges);
  FreeAndNil(FFaceSvg);

  inherited Destroy;
end;

function TGauge.ScF(AValue: Single): Single;
begin
  // 주의: Sc 와 같은 식이어야 한다 — 앱 줌이 빠지면 글자 배치(Sc)와 캡·눈금 그림(ScF)이 어긋난다.
  Result := Sc(AValue);
end;

procedure TGauge.DefineProperties(AFiler: TFiler);
begin
  inherited DefineProperties(AFiler);

  { 주의: 실수 속성은 0 이면 쓰지 않는다 — 생성자가 100 을 주므로 -60..0 dB 눈금이 읽을 때 -60..100 이 됐다. }
  AFiler.DefineProperty('MaximumIsZero', ReadMaximumIsZero, WriteMaximumIsZero, FMaximum = 0);
end;

procedure TGauge.ReadMaximumIsZero(AReader: TReader);
begin
  if AReader.ReadBoolean then
  begin
    SetMaximum(0);
  end;
end;

procedure TGauge.WriteMaximumIsZero(AWriter: TWriter);
begin
  AWriter.WriteBoolean(True);
end;

procedure TGauge.MetricsChanged;
begin
  inherited;

  // 눈금 글자는 눈금판 비트맵에 구워져 있다 — 글꼴이 바뀌면 다시 굽는다.
  InvalidateFace;
end;

procedure TGauge.InvalidateFace;
begin
  FFaceDirty := True;
  Invalidate;
end;

procedure TGauge.FaceSvgChanged(ASender: TObject);
begin
  InvalidateFace;
end;

procedure TGauge.ApplyTheme;
begin
  inherited ApplyTheme;

  { 정면은 테마 색으로 구워져 있다 — 테마가 바뀌면 다시 구워야 한다. }
  InvalidateFace;
end;

procedure TGauge.Resize;
begin
  inherited Resize;

  InvalidateFace;
end;

{ --- IAccessibleControl ---------------------------------------------------------

  주의: 눈금판은 값·최소·최대를 가진 계기다 — RangeValue 패턴이 그대로 들어맞는다.
  값이 바늘 그림 안에만 있으면 자동화·화면 리더가 읽을 수 없다.
  구간(Ranges)은 읽기 전용 텍스트 요소로 함께 낸다. }

function TGauge.UIARole: TUIARole;
begin
  { 읽기 전용 계기 — 진행률 표시기가 UIA 에서 가장 가까운 역할이다. }
  Result := urProgressBar;
end;

function TGauge.UIAName: string;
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

function TGauge.UIAValue: string;
begin
  { 화면에 적히는 것과 같은 문구로 — 단위까지 붙여 준다. }
  Result := Format(FValueFormat, [FValue]);

  if FUnits <> '' then
  begin
    Result := Result + ' ' + FUnits;
  end;
end;

function TGauge.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue, upRangeValue];
end;

function TGauge.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TGauge.UIAInvoke;
begin
  { 계기는 Invoke 대상이 아니다. }
end;

function TGauge.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TGauge.UIAToggle;
begin
  { 토글 없음. }
end;

function TGauge.UIAReadOnly: Boolean;
begin
  { 주의: 표시용 계기다 — 자동화가 값을 밀어 넣지 못하게 한다. }
  Result := True;
end;

procedure TGauge.UIASetValue(const AValue: string);
begin
  { 읽기 전용 — 값 쓰기 미지원. }
end;

function TGauge.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TGauge.UIASelectSelf;
begin
  { 선택 항목이 아니다. }
end;

function TGauge.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
  Result.Value := FValue;
  Result.Min := FMinimum;
  Result.Max := FMaximum;
  Result.ReadOnly := True;

  { 눈금 한 칸을 작은 변화량으로 삼는다. }
  var LSpan := FMaximum - FMinimum;

  if (LSpan > 0) and (FMajorTicks > 0) then
  begin
    Result.LargeChange := LSpan / FMajorTicks;

    if FMinorTicks > 0 then
    begin
      Result.SmallChange := Result.LargeChange / (FMinorTicks + 1);
    end
    else
    begin
      Result.SmallChange := Result.LargeChange;
    end;
  end;
end;

procedure TGauge.UIARangeSetValue(const AValue: Double);
begin
  { 읽기 전용 — 무시한다. }
end;

function TGauge.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TGauge.UIAExpandSelf(const AExpand: Boolean);
begin
  { 확장/축소 없음. }
end;

function TGauge.UIACanSelectMultiple: Boolean;
begin
  Result := False;
end;

function TGauge.UIAElements: TUIAElements;
begin
  { 색 구간을 읽기 전용 텍스트로 낸다 — '정상/주의/위험' 같은 띠가 그림으로만
    있으면 지금 값이 어느 구간인지 자동화가 알 수 없다. }
  Result := nil;

  if FRanges.Count = 0 then
  begin
    Exit;
  end;

  var LTopLeft := ClientToScreen(Point(0, 0));
  var LBotRight := ClientToScreen(Point(Width, Height));
  var LRect := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

  SetLength(Result, FRanges.Count);

  for var I := 0 to FRanges.Count - 1 do
  begin
    var LRng := FRanges[I];

    var LE := Default(TUIAElement);
    LE.Id := I;
    LE.Role := urText;
    LE.Name := Format('%s~%s',
      [Format(FValueFormat, [LRng.StartValue]),
       Format(FValueFormat, [LRng.EndValue])]);
    LE.Value := LE.Name;
    LE.Bounds := LRect;
    LE.Patterns := [upValue];
    LE.Row := -1;
    LE.Col := -1;
    LE.Level := -1;
    LE.ParentId := -1;
    LE.Editable := False;
    LE.Enabled := Enabled;

    { 지금 값이 들어 있는 구간을 '선택된' 것으로 표시한다. }
    LE.Selected := (FValue >= LRng.StartValue) and (FValue <= LRng.EndValue);

    Result[I] := LE;
  end;
end;

procedure TGauge.UIAElementInvoke(const AId: Integer);
begin
  { 구간은 읽기 전용 — Invoke 없음. }
end;

procedure TGauge.UIAElementSelect(const AId: Integer);
begin
  { 선택 없음. }
end;

procedure TGauge.UIAElementToggle(const AId: Integer);
begin
  { 토글 없음. }
end;

procedure TGauge.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  { 확장/축소 없음. }
end;

function TGauge.DialRect: TRect;
begin
  var LPad := Sc(CPAD);
  var LSize := Min(Width, Height) - LPad * 2;

  if LSize < 1 then
  begin
    LSize := 1;
  end;

  Result := Rect(
    (Width - LSize) div 2,
    (Height - LSize) div 2,
    (Width - LSize) div 2 + LSize,
    (Height - LSize) div 2 + LSize);
end;

function TGauge.ValueToAngle(AValue: Double): Double;
begin
  var LRange := FMaximum - FMinimum;

  if IsZero(LRange) then
  begin
    Result := FStartAngle;
    Exit;
  end;

  var LNorm := EnsureRange((AValue - FMinimum) / LRange, 0, 1);
  Result := FStartAngle + LNorm * FSweepAngle;
end;

procedure TGauge.PaintFace;
begin
  var LDial: TRect := DialRect;
  var LCX := (LDial.Left + LDial.Right) / 2;
  var LCY := (LDial.Top + LDial.Bottom) / 2;
  var LR := LDial.Width / 2;

  { --- SVG 아트워크 --- }
  if FFace = gfSvg then
  begin
    if Trim(FFaceSvg.Text) <> '' then
    begin
      D2D.DrawSvg(FFaceSvg.Text, LDial);
    end;

    Exit;
  end;

  { --- 내장 렌더 --- }
  var LOuter := LR;

  if FShowBezel then
  begin
    D2D.DrawEllipse(LDial, Theme('chart.border'), 1.0, ScF(CBEZEL_W));
    LOuter := LOuter - ScF(CBEZEL_W) - ScF(2);
  end;

  { 구간 띠 — 눈금보다 바깥쪽에 둔다. }
  if (FRanges.Count > 0) or FShowTrack then
  begin
    var LBandOuter := LOuter;
    var LBandInner := LOuter - ScF(FRangeThickness);
    // 스트로크로 그릴 때는 <띠의 한가운데>를 반지름으로 삼아야 같은 자리에 놓인다.
    var LMidR := (LBandOuter + LBandInner) / 2;
    var LWidth := ScF(FRangeThickness);

    var LStroke := SolidStroke;
    LStroke.StartCap := csRound;
    LStroke.EndCap := csRound;

    { 트랙 — 값과 무관하게 Min~Max 전체를 흐리게 깐다. }
    if FShowTrack then
    begin
      var LTrackC := FTrackColor;
      if LTrackC = clNone then
      begin
        LTrackC := Theme('chart.border');
      end;

      var LT0 := ValueToAngle(FMinimum);
      var LT1 := ValueToAngle(FMaximum);
      D2D.BeginPath;
      D2D.PathArc(LCX, LCY, LMidR, DegToRad(LT0), DegToRad(LT1 - LT0));
      if FRoundCaps then
      begin
        D2D.StrokePathEx(ToArgb(LTrackC, 0.22), LWidth, LStroke);
      end
      else
      begin
        D2D.StrokePath(ToArgb(LTrackC, 0.22), LWidth);
      end;
    end;

    for var I := 0 to FRanges.Count - 1 do
    begin
      var LRng := FRanges[I];
      if LRng.Color = clNone then
      begin
        Continue;
      end;

      var LA0 := ValueToAngle(Min(LRng.StartValue, LRng.EndValue));
      var LA1 := ValueToAngle(Max(LRng.StartValue, LRng.EndValue));

      if SameValue(LA0, LA1) then
      begin
        Continue;
      end;

      if FRoundCaps or (FGlowIntensity > 0) then
      begin
        { 형광 — 같은 호를 굵기를 키워 옅게 두 번 덧그린 뒤 본선을 얹는다. }
        if FGlowIntensity > 0 then
        begin
          D2D.BeginPath;
          D2D.PathArc(LCX, LCY, LMidR, DegToRad(LA0), DegToRad(LA1 - LA0));
          D2D.StrokePathEx(ToArgb(LRng.Color, 0.15 * FGlowIntensity),
            LWidth + ScF(8), LStroke);

          D2D.BeginPath;
          D2D.PathArc(LCX, LCY, LMidR, DegToRad(LA0), DegToRad(LA1 - LA0));
          D2D.StrokePathEx(ToArgb(LRng.Color, 0.28 * FGlowIntensity),
            LWidth + ScF(4), LStroke);
        end;

        D2D.BeginPath;
        D2D.PathArc(LCX, LCY, LMidR, DegToRad(LA0), DegToRad(LA1 - LA0));
        D2D.StrokePathEx(ToArgb(LRng.Color, 1.0), LWidth, LStroke);
      end
      else
      begin
        D2D.BeginPath;
        D2D.PathArcBand(LCX, LCY, LBandOuter, LBandInner,
          DegToRad(LA0), DegToRad(LA1 - LA0));
        D2D.FillPath(ToArgb(LRng.Color, 1.0));
      end;
    end;

    LOuter := LBandInner - ScF(2);
  end;

  { 눈금 }
  var LTickColor := Theme('chart.axis');
  var LMajor := Max(1, FMajorTicks);

  { 주의: MajorTicks 를 0 으로 두면 <눈금을 그리지 말라>는 뜻이다. LMajor(Max(1, …))는
    각도를 나누는 데만 쓰고, 몇 개를 그릴지는 따로 센다 — LMajor 로 세면 0 을 줘도
    시작·끝 두 개가 남는다. }
  var LTickLast := -1;
  if FMajorTicks > 0 then
  begin
    LTickLast := LMajor;
  end;

  for var I := 0 to LTickLast do
  begin
    var LA := DegToRad(FStartAngle + FSweepAngle * I / LMajor);
    var LIn := LOuter - ScF(CTICK_MAJOR);

    D2D.BeginPath;
    D2D.MoveTo(LCX + LOuter * Cos(LA), LCY + LOuter * Sin(LA));
    D2D.LineTo(LCX + LIn * Cos(LA), LCY + LIn * Sin(LA));
    D2D.StrokePath(ToArgb(LTickColor, 1.0), ScF(CTICK_MAJOR_W));

    { 작은 눈금은 큰 눈금 사이에 넣는다 — 마지막 큰 눈금 뒤에는 없다. }
    if (FMinorTicks > 0) and (I < LMajor) then
    begin
      for var M := 1 to FMinorTicks do
      begin
        var LMa := DegToRad(FStartAngle +
          FSweepAngle * (I + M / (FMinorTicks + 1)) / LMajor);
        var LMi := LOuter - ScF(CTICK_MINOR);

        D2D.BeginPath;
        D2D.MoveTo(LCX + LOuter * Cos(LMa), LCY + LOuter * Sin(LMa));
        D2D.LineTo(LCX + LMi * Cos(LMa), LCY + LMi * Sin(LMa));
        D2D.StrokePath(ToArgb(LTickColor, 0.55), ScF(CTICK_MINOR_W));
      end;
    end;
  end;

  { 눈금 숫자 }
  if FShowTickLabels then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    var LLabelColor := Theme('chart.label');
    var LLabelR := LOuter - ScF(CTICK_MAJOR) - ScF(CLABEL_GAP);

    for var I := 0 to LTickLast do
    begin
      var LA := DegToRad(FStartAngle + FSweepAngle * I / LMajor);
      var LVal := FMinimum + (FMaximum - FMinimum) * I / LMajor;
      var LTxt := Format(FTickLabelFormat, [LVal]);
      var LTs := D2D.MeasureText(LTxt);

      { 글자는 눈금선 안쪽 끝을 중심으로 놓는다 — 반지름 방향으로 밀면 원을 따라 돈다. }
      D2D.DrawText(LTxt,
        Round(LCX + LLabelR * Cos(LA) - LTs.cx / 2),
        Round(LCY + LLabelR * Sin(LA) - LTs.cy / 2),
        LLabelColor);
    end;
  end;
end;

procedure TGauge.PaintNeedle;
begin
  if FNeedle = gnNone then
  begin
    Exit;
  end;

  var LDial: TRect := DialRect;
  var LCX := (LDial.Left + LDial.Right) / 2;
  var LCY := (LDial.Top + LDial.Bottom) / 2;
  var LR := LDial.Width / 2;

  var LColor := FNeedleColor;
  if LColor = clNone then
  begin
    LColor := Theme('accent');
  end;

  var LA := DegToRad(ValueToAngle(FDisplayValue));
  var LLen := LR * EnsureRange(FNeedleLength, 5, 100) / 100;
  var LTail := LR * CNEEDLE_TAIL / 100;

  var LCos := Cos(LA);
  var LSin := Sin(LA);

  { 바늘에 수직인 방향 — 뿌리 폭을 벌릴 때 쓴다. }
  var LPX := -LSin;
  var LPY := LCos;
  var LHalf := ScF(FNeedleWidth) / 2;

  case FNeedle of
    gnLine:
      begin
        D2D.BeginPath;
        D2D.MoveTo(LCX - LTail * LCos, LCY - LTail * LSin);
        D2D.LineTo(LCX + LLen * LCos, LCY + LLen * LSin);
        D2D.StrokePath(ToArgb(LColor, 1.0), ScF(Max(1, FNeedleWidth div 2)));
      end;

    gnArrow:
      begin
        var LHeadLen := LLen * 0.22;

        { 자루 }
        D2D.BeginPath;
        D2D.MoveTo(LCX - LTail * LCos, LCY - LTail * LSin);
        D2D.LineTo(LCX + (LLen - LHeadLen) * LCos, LCY + (LLen - LHeadLen) * LSin);
        D2D.StrokePath(ToArgb(LColor, 1.0), ScF(Max(1, FNeedleWidth div 2)));

        { 화살촉 }
        D2D.BeginPath;
        D2D.MoveTo(LCX + LLen * LCos, LCY + LLen * LSin);
        D2D.LineTo(
          LCX + (LLen - LHeadLen) * LCos + LHalf * 2 * LPX,
          LCY + (LLen - LHeadLen) * LSin + LHalf * 2 * LPY);
        D2D.LineTo(
          LCX + (LLen - LHeadLen) * LCos - LHalf * 2 * LPX,
          LCY + (LLen - LHeadLen) * LSin - LHalf * 2 * LPY);
        D2D.ClosePath;
        D2D.FillPath(ToArgb(LColor, 1.0));
      end;
  else
    { gnTaper — 뿌리가 넓고 끝이 뾰족하다. 꼬리는 반대쪽으로 조금 나온다. }
    D2D.BeginPath;
    D2D.MoveTo(LCX + LLen * LCos, LCY + LLen * LSin);
    D2D.LineTo(LCX + LHalf * LPX, LCY + LHalf * LPY);
    D2D.LineTo(LCX - LTail * LCos + LHalf * 0.6 * LPX,
      LCY - LTail * LSin + LHalf * 0.6 * LPY);
    D2D.LineTo(LCX - LTail * LCos - LHalf * 0.6 * LPX,
      LCY - LTail * LSin - LHalf * 0.6 * LPY);
    D2D.LineTo(LCX - LHalf * LPX, LCY - LHalf * LPY);
    D2D.ClosePath;
    D2D.FillPath(ToArgb(LColor, 1.0));
  end;

  { 중심 캡 }
  if FCapRadius > 0 then
  begin
    var LCap := FCapColor;
    if LCap = clNone then
    begin
      LCap := LColor;
    end;

    D2D.FillCircle(LCX, LCY, ScF(FCapRadius), ToArgb(LCap, 1.0));
    D2D.FillCircle(LCX, LCY, ScF(FCapRadius) * 0.45, ToArgb(Theme('bg.card'), 1.0));
  end;
end;

function TGauge.ResolveTextPos(APos: TGaugeTextPos; AIsValue: Boolean): TGaugeTextPos;
begin
  Result := APos;

  if Result <> gtpAuto then
  begin
    Exit;
  end;

  { 주의: 바늘도 중심 캡도 없으면 한가운데가 통째로 비어 있다 — 수치를 굳이 아래로
    밀어 둘 이유가 없다. 구간 띠만 쓰는 도넛형 게이지가 이 경우다. }
  if AIsValue and (FNeedle = gnNone) and (FCapRadius = 0) then
  begin
    Result := gtpCenter;
    Exit;
  end;

  if AIsValue then
  begin
    Result := gtpBelow;
  end
  else
  begin
    Result := gtpAbove;
  end;
end;

function TGauge.TextBlockTop(const ADial: TRect; APos: TGaugeTextPos;
  AOffsetPct: Integer; AHeight: Single): Integer;
begin
  var LCY := (ADial.Top + ADial.Bottom) / 2;
  var LR := ADial.Width / 2;

  { 글자 블록의 '중심' 을 먼저 정하고, 마지막에 높이 절반을 빼 위쪽 좌표로 만든다. }
  var LMid: Double;

  case APos of
    gtpCenter:
      LMid := LCY;

    gtpAbove:
      LMid := LCY - LR * 0.32;

    gtpBottom:
      LMid := ADial.Bottom - AHeight / 2 - Sc(4);
  else
    { gtpBelow — 온전한 원은 아래쪽 빈자리가 없어 중심에 더 가깝게 둔다. }
    if FSweepAngle >= 330 then
    begin
      LMid := LCY + LR * 0.24;
    end
    else
    begin
      LMid := LCY + LR * 0.32;
    end;
  end;

  LMid := LMid + LR * AOffsetPct / 100;

  Result := Round(LMid - AHeight / 2);

  { 다이얼 밖으로 나가지 않게 가둔다. }
  Result := EnsureRange(Result,
    ADial.Top + Sc(2),
    Max(ADial.Top + Sc(2), ADial.Bottom - Round(AHeight) - Sc(2)));
end;

procedure TGauge.PaintTexts;
begin
  if not FShowValue and (Caption = '') then
  begin
    Exit;
  end;

  var LDial: TRect := DialRect;
  var LCX := (LDial.Left + LDial.Right) div 2;
  var LCY := (LDial.Top + LDial.Bottom) div 2;
  var LR := LDial.Width / 2;

  if FShowValue then
  begin
    { ValueText 는 단위까지 포함한 완성된 문구로 본다 — Units 를 덧붙이지 않는다. }
    var LTxt := FValueText;
    if LTxt = '' then
    begin
      LTxt := Format(FValueFormat, [FDisplayValue]);
      if FUnits <> '' then
      begin
        LTxt := LTxt + ' ' + FUnits;
      end;
    end;

    { 자동 크기는 반지름에 비례시킨다. pt 로 넘겨야 하므로 96DPI 기준으로 되돌린다. }
    var LSize := FValueFontSize;
    if LSize <= 0 then
    begin
      LSize := Max(8, Round(LR * 0.17 * 96 / CurrentPPI));
    end;

    { 주의: 단위까지 붙으면 문구가 길어져 눈금판 밖으로 나간다. 다이얼 폭의 62% 안에
      들어올 때까지 줄인다 — 아래쪽은 원이 좁아지므로 폭을 넉넉히 잡지 않는다. }
    var LMaxW := LR * 2 * 0.62;
    { 주의: 한 번은 반드시 재고 시작한다 — 8 보다 작은 크기를 주면 줄이는 고리가 한 번도 돌지 않아 글꼴도 크기도
      정해지지 않은 채(눈금 글꼴, 폭 0) 가운데에서 벗어나 그려졌다. }
    D2D.SetFont(Font.Name, LSize, True);
    var LTs := D2D.MeasureText(LTxt);

    while (LTs.cx > LMaxW) and (LSize > 7) do
    begin
      Dec(LSize);
      D2D.SetFont(Font.Name, LSize, True);
      LTs := D2D.MeasureText(LTxt);
    end;

    var LPos := ResolveTextPos(FValuePosition, True);
    var LBaseY := TextBlockTop(LDial, LPos, FValueOffset, LTs.cy);

    { 주의: 가운데로 보내지 않은 경우에는 중심 캡을 피한다 — 캡 위에 글자가 얹히면
      둘 다 읽기 어려워진다. 사용자가 명시적으로 가운데를 고르면 그 뜻을 따른다. }
    if (LPos = gtpBelow) and (FCapRadius > 0) then
    begin
      LBaseY := Max(LBaseY, LCY + Sc(FCapRadius) + Sc(3));
      LBaseY := Min(LBaseY, LDial.Bottom - Round(LTs.cy) - Sc(2));
    end;

    var LValueC := FValueColor;
    if LValueC = clNone then
    begin
      LValueC := Theme('text');
    end;

    D2D.DrawText(LTxt, LCX - Round(LTs.cx / 2), LBaseY, LValueC);
  end;

  if Caption <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    var LCs := D2D.MeasureText(Caption);

    D2D.DrawText(Caption, LCX - Round(LCs.cx / 2),
      TextBlockTop(LDial, ResolveTextPos(FCaptionPosition, False), FCaptionOffset, LCs.cy),
      Theme('chart.label'));
  end;
end;

procedure TGauge.EnsureFaceBitmap;
begin
  if not Assigned(D2D) then
  begin
    Exit;
  end;

  { 주의: 캐시한 비트맵은 디바이스 소속이다. 디바이스가 재생성되면 죽은 포인터가 되므로
    세대 번호로 감지해 버린다(Vcl.Shell.ShellCtrls 아이콘 캐시와 같은 규칙). }
  if D2D.DeviceGeneration <> FLastDeviceGen then
  begin
    FLastDeviceGen := D2D.DeviceGeneration;
    FFaceBitmap := nil;
  end;

  { 크기·배율이 바뀌면 구워 둔 그림의 해상도가 맞지 않는다. }
  var LKey := Format('%dx%d@%d', [Width, Height, CurrentPPI]);
  if LKey <> FFaceKey then
  begin
    FFaceKey := LKey;
    FFaceBitmap := nil;
  end;

  if Assigned(FFaceBitmap) and not FFaceDirty then
  begin
    Exit;
  end;

  FFaceBitmap := nil;

  if not D2D.BeginOffscreen(Width, Height) then
  begin
    Exit;
  end;

  try
    PaintFace;
  finally
    FFaceBitmap := D2D.EndOffscreen;
  end;

  FFaceDirty := False;
end;

function TGauge.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TGauge.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: 계기판 그림은 둥글어 네 귀퉁이가 비어 있다 — 바탕을 먼저 칠한다. 창 렌더타깃은 칠하지 않은 자리를 투명으로
    내보내 <b>검게</b> 보인다. 앱이 Color 를 바꿨으면 그 색, 아니면 테마 바탕이다. }
  var LBg := PlainColor;
  if (LBg = clWindow) or (LBg = clDefault) or (LBg = clNone) then
  begin
    LBg := Theme('bg');
  end;

  D2D.Clear(BackgroundColor(LBg));

  EnsureFaceBitmap;

  if Assigned(FFaceBitmap) then
  begin
    D2D.DrawBitmap(FFaceBitmap, Rect(0, 0, Width, Height));
  end
  else
  begin
    { 오프스크린을 못 얻었을 때도 계기판은 보여야 한다 — 캐시 없이 직접 그린다. }
    PaintFace;
  end;

  PaintNeedle;
  PaintTexts;

  { 주의: BeginD2DPaint 로 연 배치는 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 나오지 않는다. }
end;

procedure TGauge.SetValueNow(AValue: Double);
begin
  var LClamped := EnsureRange(AValue, Min(FMinimum, FMaximum), Max(FMinimum, FMaximum));

  { 돌던 애니메이션을 세운다 — 게이지는 바늘 하나만 움직이므로 전부 세워도 안전하다. }
  TAnimate.Stop(Self);

  FValue := LClamped;
  FDisplayValue := LClamped;
  Invalidate;

  if Assigned(FOnValueChanged) then
  begin
    FOnValueChanged(Self);
  end;
end;

procedure TGauge.SetValue(AValue: Double);
{ 주의: 익명 메서드가 캡처할 변수는 반드시 var 블록에 둔다 — 인라인 변수를 클로저가
  캡처하면 컴파일되지 않는다. 값을 복사해 두는 이유는 따로 있다: 애니메이션이
  도는 도중에 Value 가 또 바뀌어도 이번 구간의 시작·끝이 흔들리지 않게 하려는 것. }
var
  LFrom: Double;
  LTo: Double;
begin
  var LClamped := EnsureRange(AValue, Min(FMinimum, FMaximum), Max(FMinimum, FMaximum));

  if SameValue(FValue, LClamped) then
  begin
    Exit;
  end;

  { 이전 애니메이션이 남아 있으면 두 개가 겹쳐 바늘이 떤다. }
  TAnimate.Stop(Self);

  LFrom := FDisplayValue;
  LTo := LClamped;
  { 주의: 값이 바뀐 것을 보조기술에 알린다 — 애니메이션은 FDisplayValue 만 움직이므로
    여기서 한 번만 간다. UIARange.Value 가 FValue 이므로 같은 값을 보낸다. }
  var LUIAOld := FValue;
  FValue := LClamped;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LUIAOld, FValue);

  if not FAnimateValue or (csDesigning in ComponentState) or
     not HandleAllocated or (FAnimationMs <= 0) then
  begin
    FDisplayValue := LClamped;
    Invalidate;
  end
  else
  begin
    TAnimate.Run(Self, FAnimationMs, ekOutCubic,
      procedure(AProgress: Single)
      begin
        FDisplayValue := LFrom + (LTo - LFrom) * AProgress;
        Invalidate;
      end,
      procedure
      begin
        FDisplayValue := LTo;
        Invalidate;
      end);
  end;

  if Assigned(FOnValueChanged) then
  begin
    FOnValueChanged(Self);
  end;
end;

procedure TGauge.SetAnimationMs(AValue: Integer);
begin
  FAnimationMs := Max(0, AValue);
end;

procedure TGauge.SetCapColor(AValue: TColor);
begin
  if FCapColor <> AValue then
  begin
    FCapColor := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetCapRadius(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FCapRadius <> LClamped then
  begin
    FCapRadius := LClamped;
    Invalidate;
  end;
end;

function TGauge.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TGauge.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TGauge.SetFace(AValue: TGaugeFace);
begin
  if FFace <> AValue then
  begin
    FFace := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetFaceSvg(AValue: TStrings);
begin
  FFaceSvg.Assign(AValue);
end;

procedure TGauge.SetMajorTicks(AValue: Integer);
begin
  // 0 은 「눈금 없음」이다(PaintFace 가 그렇게 그린다).
  var LClamped := EnsureRange(AValue, 0, 100);

  if FMajorTicks <> LClamped then
  begin
    FMajorTicks := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetMaximum(AValue: Double);
begin
  if not SameValue(FMaximum, AValue) then
  begin
    FMaximum := AValue;
    // 도는 바늘 애니메이션을 멈춘다 — 그대로 두면 잘린 값 대신 옛 목표값까지 가서 범위 밖을 가리켰다.
    TAnimate.Stop(Self);
    FValue := EnsureRange(FValue, Min(FMinimum, FMaximum), Max(FMinimum, FMaximum));
    FDisplayValue := FValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetMinimum(AValue: Double);
begin
  if not SameValue(FMinimum, AValue) then
  begin
    FMinimum := AValue;
    // 도는 바늘 애니메이션을 멈춘다 — 그대로 두면 잘린 값 대신 옛 목표값까지 가서 범위 밖을 가리켰다.
    TAnimate.Stop(Self);
    FValue := EnsureRange(FValue, Min(FMinimum, FMaximum), Max(FMinimum, FMaximum));
    FDisplayValue := FValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetMinorTicks(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 0, 20);

  if FMinorTicks <> LClamped then
  begin
    FMinorTicks := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetNeedle(AValue: TGaugeNeedle);
begin
  if FNeedle <> AValue then
  begin
    FNeedle := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetNeedleColor(AValue: TColor);
begin
  if FNeedleColor <> AValue then
  begin
    FNeedleColor := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetNeedleLength(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 5, 100);

  if FNeedleLength <> LClamped then
  begin
    FNeedleLength := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetNeedleWidth(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 1, 40);

  if FNeedleWidth <> LClamped then
  begin
    FNeedleWidth := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetRanges(AValue: TGaugeRanges);
begin
  FRanges.Assign(AValue);
end;

procedure TGauge.SetRangeThickness(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FRangeThickness <> LClamped then
  begin
    FRangeThickness := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetShowTrack(AValue: Boolean);
begin
  if FShowTrack <> AValue then
  begin
    FShowTrack := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetTrackColor(AValue: TColor);
begin
  if FTrackColor <> AValue then
  begin
    FTrackColor := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetRoundCaps(AValue: Boolean);
begin
  if FRoundCaps <> AValue then
  begin
    FRoundCaps := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetGlowIntensity(AValue: Single);
begin
  var LClamped := AValue;
  if LClamped < 0 then
  begin
    LClamped := 0;
  end;

  if LClamped > 1 then
  begin
    LClamped := 1;
  end;

  if not SameValue(FGlowIntensity, LClamped) then
  begin
    FGlowIntensity := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetShowBezel(AValue: Boolean);
begin
  if FShowBezel <> AValue then
  begin
    FShowBezel := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetShowTickLabels(AValue: Boolean);
begin
  if FShowTickLabels <> AValue then
  begin
    FShowTickLabels := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetShowValue(AValue: Boolean);
begin
  if FShowValue <> AValue then
  begin
    FShowValue := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetStartAngle(AValue: Integer);
begin
  if FStartAngle <> AValue then
  begin
    FStartAngle := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetSweepAngle(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 10, 360);

  if FSweepAngle <> LClamped then
  begin
    FSweepAngle := LClamped;
    InvalidateFace;
  end;
end;

procedure TGauge.SetTickLabelFormat(const AValue: string);
begin
  if FTickLabelFormat <> AValue then
  begin
    FTickLabelFormat := AValue;
    InvalidateFace;
  end;
end;

procedure TGauge.SetUnits(const AValue: string);
begin
  if FUnits <> AValue then
  begin
    FUnits := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetCaptionOffset(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, -100, 100);

  if FCaptionOffset <> LClamped then
  begin
    FCaptionOffset := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetCaptionPosition(AValue: TGaugeTextPos);
begin
  if FCaptionPosition <> AValue then
  begin
    FCaptionPosition := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetValueOffset(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, -100, 100);

  if FValueOffset <> LClamped then
  begin
    FValueOffset := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetValuePosition(AValue: TGaugeTextPos);
begin
  if FValuePosition <> AValue then
  begin
    FValuePosition := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetValueColor(AValue: TColor);
begin
  if FValueColor <> AValue then
  begin
    FValueColor := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetValueText(const AValue: string);
begin
  if FValueText <> AValue then
  begin
    FValueText := AValue;
    Invalidate;
  end;
end;

procedure TGauge.SetValueFontSize(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 0, 200);

  if FValueFontSize <> LClamped then
  begin
    FValueFontSize := LClamped;
    Invalidate;
  end;
end;

procedure TGauge.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    Invalidate;
  end;
end;
{$ENDREGION}

end.
