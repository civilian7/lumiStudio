/// <summary>
///   Ruler control. Renders ticks, number labels, a current position marker and guide lines in D2D, horizontally or
///   vertically. The designer's (SCReport) ruler promoted to a shared platform control, it shows coordinates following
///   the workspace's zoom (<see cref="Scale"/>) and scroll (<see cref="Offset"/>/<see cref="Origin"/>).
/// </summary>
unit Vcl.Ruler;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.PropertyTypes,     { TProperty: Tick group property }
  Vcl.Controls,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

{ Default tick lengths at 96 DPI: referenced by the default clauses of published properties, so kept in the interface.
  Warning: keep the const block before the type section. Putting it in the middle of types breaks forward declarations. }
const
  CTickMinor = 3;    // minor tick length
  CTickMid   = 6;    // middle tick length
  CTickMajor = 10;   // major tick length (with label)

type
  /// <summary>
  ///   Ruler orientation.
  /// </summary>
  TRulerOrientation = (
    roHorizontal,
    roVertical
  );

  /// <summary>
  ///   Tick unit.
  /// </summary>
  /// <remarks>
  ///   Warning: a new unit must be added at the end: <c>Units</c> is published and saved in the DFM as an
  ///   ordinal, so inserting in the middle would open existing forms with a different unit.
  /// </remarks>
  TRulerUnits = (
    ruPixel,
    ruCm,
    ruInch,
    /// <summary>Millimeters. The unit used by document editors (paper, margins).</summary>
    ruMm
  );

  /// <summary>
  ///   Converts <see cref="TRulerUnits"/> to display strings.
  /// </summary>
  TRulerUnitsHelper = record helper for TRulerUnits
    /// <summary>Returns the unit abbreviation ('px'/'cm'/'in'/'mm').</summary>
    function ToString: string;
    /// <summary>Returns how many logical pixels (96 DPI, without Scale) one of this unit is.</summary>
    function ToPixels: Double;
    /// <summary>Default unit value of one minor tick interval (px=1, cm/inch=0.1, mm=1).</summary>
    function DefaultMinorStep: Double;
    /// <summary>Default middle tick period (number of minor ticks). px=50, otherwise 5.</summary>
    function DefaultMidEvery: Integer;
    /// <summary>Default major tick period (number of minor ticks). px=100, otherwise 10.</summary>
    function DefaultMajorEvery: Integer;
  end;

  /// <summary>
  ///   Marker move event. Occurs when the pointer moves over the ruler; the position is passed in logical pixel
  ///   coordinates (96 DPI, without <see cref="Scale"/>).
  /// </summary>
  TRulerMarkerEvent = procedure(Sender: TObject; APosition: Double) of object;

  /// <summary>
  ///   Guide add/remove event. The position is in logical pixel coordinates.
  /// </summary>
  TRulerGuideEvent = procedure(Sender: TObject; APosition: Double) of object;

  /// <summary>
  ///   Group property bundling the ruler's tick attributes (color, major/middle/minor lengths).
  /// </summary>
  /// <remarks>
  ///   All lengths are 96 DPI logical px; the render scales them to the current DPI when drawing.
  ///   Negative values are clamped to 0 (ticks hidden), with no upper limit (the render clips longer than the
  ///   thickness).
  /// </remarks>
  TRulerTick = class(TProperty)
  strict private
    FColor: TColor;
    FMajorEvery: Integer;
    FMajorLen: Integer;
    FMidEvery: Integer;
    FMidLen: Integer;
    FMinorLen: Integer;
    FMinorStep: Double;
    procedure SetColor(const AValue: TColor);
    procedure SetEvery(var AField: Integer; AValue: Integer);
    procedure SetLen(var AField: Integer; AValue: Integer);
    procedure SetMajorEvery(const AValue: Integer);
    procedure SetMajorLen(const AValue: Integer);
    procedure SetMidEvery(const AValue: Integer);
    procedure SetMidLen(const AValue: Integer);
    procedure SetMinorLen(const AValue: Integer);
    procedure SetMinorStep(const AValue: Double);
    function  IsMajorEveryStored: Boolean;
    function  IsMidEveryStored: Boolean;
    function  IsMinorStepStored: Boolean;
  private
    { Default tick system set by the owner: while the values are unchanged they are not written to the form file (SetBaseline). }
    FBaseMajorEvery: Integer;
    FBaseMidEvery: Integer;
    FBaseMinorStep: Double;
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    /// <summary>
    ///   Sets the owner control's default tick system: assigns the values and uses them as the basis for deciding
    ///   what to save in the form file.
    /// </summary>
    /// <param name="AMinorStep">Minor tick interval (unit value). If 0, the unit's default.</param>
    /// <param name="AMidEvery">Middle tick period.</param>
    /// <param name="AMajorEvery">Major tick period.</param>
    procedure SetBaseline(const AMinorStep: Double; AMidEvery, AMajorEvery: Integer);
    procedure Assign(ASource: TPersistent); override;
    { Warning: ChangeScale is not defined: lengths are kept as 96 DPI logical values and the render draws with
      MulDiv(value, PPI, 96). Scaling again here would apply it twice. }
  published
    /// <summary>Tick line color. With <c>clNone</c> (default), <c>Theme('text.secondary')</c>.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   Major tick (with number label) length (96 DPI logical px, default 10).
    /// </summary>
    property MajorLen: Integer read FMajorLen write SetMajorLen default CTickMajor;
    /// <summary>Middle tick length (96 DPI logical px, default 6).</summary>
    property MidLen: Integer read FMidLen write SetMidLen default CTickMid;
    /// <summary>Minor (sub) tick length (96 DPI logical px, default 3).</summary>
    property MinorLen: Integer read FMinorLen write SetMinorLen default CTickMinor;

    /// <summary>
    ///   Sets one minor tick interval in current unit values. 0 (default) uses the unit's default
    ///   (px=1, cm/inch=0.1, mm=1).
    /// </summary>
    /// <remarks>
    ///   For choosing tick density separately from the unit. For example, a document editor's mm ruler is too
    ///   crowded with a line every 1 mm, so it sets <c>MinorStep=10</c> (1 cm intervals).
    /// </remarks>
    property MinorStep: Double read FMinorStep write SetMinorStep stored IsMinorStepStored;
    /// <summary>
    ///   Middle tick period (number of minor ticks). 0 (default) uses the unit's default (px=50, otherwise
    ///   5). 1 or less draws no middle ticks.
    /// </summary>
    property MidEvery: Integer read FMidEvery write SetMidEvery stored IsMidEveryStored nodefault;
    /// <summary>
    ///   Major tick (with number label) period (number of minor ticks). 0 (default) uses the unit's default
    ///   (px=100, otherwise 10).
    /// </summary>
    /// <remarks>
    ///   With <c>MinorStep</c> a tick system can be carried over as is: for example
    ///   <c>Units=ruMm; MinorStep=10; MidEvery=0; MajorEvery=2</c> gives document-editor ticks with a line every
    ///   1 cm and a number every 2 intervals (= 2 cm).
    /// </remarks>
    property MajorEvery: Integer read FMajorEvery write SetMajorEvery stored IsMajorEveryStored nodefault;
  end;

  /// <summary>
  ///   Themed ruler. Draws ticks (major/minor), number labels, a current position marker and guide lines.
  ///   The coordinate system is logical pixels (96 DPI), and screen placement follows
  ///   <c>screen = Offset - Origin + logical * Scale</c>.
  ///
  ///   It is a graphic control without an HWND, so UIA exposes it as a fragment of the parent platform control
  ///   (<c>TUIAProvider.AppendGraphicChildren</c>); it appears only when the parent is a platform control.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TRuler = class(TGraphicControl, IAccessibleControl)
  private
    FGuides: TStringList;
    FMarkerPosition: Double;
    FTrackControl: TControl;
    FTrackOldProc: TWndMethod;
    FOffset: Integer;
    FOrigin: Integer;
    FOrientation: TRulerOrientation;
    FScale: Double;
    FShowGuides: Boolean;
    FShowMarker: Boolean;
    FTick: TRulerTick;
    FUnits: TRulerUnits;
    FLabelsAbsolute: Boolean;
    FZeroPosition: Double;

    FOnGuideAdded: TRulerGuideEvent;
    FOnGuideRemoved: TRulerGuideEvent;
    FOnMarkerMove: TRulerMarkerEvent;

    procedure SetMarkerPosition(const AValue: Double);
    procedure SetTrackControl(AValue: TControl);
    /// <summary>
    ///   Hook intercepting <see cref="TrackControl"/>'s messages. It must pass them on to the original
    ///   handler, so that the target's app events such as OnMouseMove stay alive.
    /// </summary>
    procedure TrackControlProc(var AMessage: TMessage);
    procedure SetOffset(const AValue: Integer);
    procedure SetOrigin(const AValue: Integer);
    procedure SetTick(const AValue: TRulerTick);
    procedure TickChanged(ASender: TObject);
    procedure SetOrientation(const AValue: TRulerOrientation);
    procedure SetScale(const AValue: Double);
    procedure SetShowGuides(const AValue: Boolean);
    procedure SetShowMarker(const AValue: Boolean);
    procedure SetUnits(const AValue: TRulerUnits);
    procedure SetLabelsAbsolute(const AValue: Boolean);
    procedure SetZeroPosition(const AValue: Double);
    function  IsFontStored: Boolean;
    function  IsMarkerPositionStored: Boolean;
    function  IsScaleStored: Boolean;
    function  IsZeroPositionStored: Boolean;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
  protected
    /// <summary>Current DPI. Uses the parent's CurrentPPI, or its own if there is none.</summary>
    function  GetRulerPPI: Integer;
    /// <summary>Computes the logical pixel position back from a screen coordinate (main axis).</summary>
    function  ScreenToLogical(AScreen: Integer): Double;
    /// <summary>Converts a logical pixel position to a screen coordinate (main axis). The inverse of
/// <see cref="ScreenToLogical"/>.</summary>
    /// <param name="ALogical">Logical pixel position.</param>
    /// <returns>Main axis screen coordinate.</returns>
    function  LogicalToScreen(const ALogical: Double): Integer;
    /// <summary>Effective scale: 1.0 if <see cref="Scale"/> is 0 or less.</summary>
    function  EffectiveScale: Double;

    /// <summary>
    ///   Extension hook called before drawing ticks (above the background, below the ticks).
    /// </summary>
    /// <remarks>
    ///   A descendant draws here things that should be hidden under the ticks, such as paper and margins.
    ///   <c>D2D</c> is already in <c>BeginD2DPaint</c>; do not Begin/End it yourself.
    /// </remarks>
    procedure DrawUnderlay; virtual;
    /// <summary>
    ///   Extension hook called after drawing ticks, guides and marker (topmost).
    /// </summary>
    /// <remarks>A descendant draws here things that should float above the ticks, such as indent markers.</remarks>
    procedure DrawOverlay; virtual;
    procedure DblClick; override;
    procedure DoPaint; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;

    // IAccessibleControl: UIA has no standard role for a ruler, so it is exposed as urCustom, and the value to read is
    // the current marker position as a unit string (PositionToText). There is no pattern: graphic children have no
    // Id delegation path, so advertising a pattern would make a dead pattern.
    /// <summary>UIA role: urCustom, as there is no standard role.</summary>
    function  UIARole: TUIARole;
    /// <summary>UIA Name: Hint (or the component Name if none).</summary>
    function  UIAName: string;
    /// <summary>UIA Value: the unit display string of the current marker position (e.g. '2.50 cm').</summary>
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Adds a guide at the logical pixel position. <see cref="OnGuideAdded"/> occurs.</summary>
    /// <param name="APosition">Guide position (logical pixels).</param>
    procedure AddGuide(const APosition: Double);
    /// <summary>Removes all guides.</summary>
    procedure ClearGuides;
    /// <summary>
    ///   Updates the marker from external coordinates. The app calls it directly in layouts that
    ///   <see cref="TrackControl"/> cannot track automatically (e.g. different parents).
    /// </summary>
    /// <param name="APoint">Position in the ruler's client coordinates.</param>
    procedure TrackPoint(const APoint: TPoint);
    /// <summary>Removes a guide near the position. <see cref="OnGuideRemoved"/> occurs when removed.</summary>
    /// <param name="APosition">Reference position (logical pixels).</param>
    /// <returns>True if a guide was removed.</returns>
    function  RemoveGuideNear(const APosition: Double): Boolean;
    /// <summary>Converts a logical pixel position to the current unit display string (e.g. '2.50 cm').</summary>
    /// <param name="APosition">Position to convert (logical pixels).</param>
    /// <returns>Display string including the unit suffix.</returns>
    function  PositionToText(const APosition: Double): string;

    /// <summary>
    ///   List of guide line positions (logical pixel strings). The workspace fills or reads it directly to draw
    ///   guide lines. Call <see cref="Invalidate"/> after changing the list.
    /// </summary>
    property Guides: TStringList read FGuides;
  published
    /// <summary>Ruler orientation. Changing it sets the cross-axis size (Height if horizontal, Width if vertical) to
/// the default thickness.</summary>
    property Orientation: TRulerOrientation read FOrientation write SetOrientation default roHorizontal;
    /// <summary>Group of tick color and major/middle/minor lengths.</summary>
    property Tick: TRulerTick read FTick write SetTick;
    /// <summary>Tick unit (pixel/cm/inch/mm).</summary>
    property Units: TRulerUnits read FUnits write SetUnits default ruCm;
    /// <summary>
    ///   Logical pixel position where tick 0 lies. Default 0 (coincides with the content origin).
    /// </summary>
    /// <remarks>
    ///   In a document editor ruler, 0 is not the paper's left edge but the end of the left margin, with the
    ///   margin span left of 0 (negative indexes); use this to make that layout.
    ///   With <see cref="LabelsAbsolute"/> the left span is shown as positive too.
    /// </remarks>
    property ZeroPosition: Double read FZeroPosition write SetZeroPosition stored IsZeroPositionStored;
    /// <summary>
    ///   Whether to show labels of the (negative) span left of <see cref="ZeroPosition"/> as absolute
    ///   values. Default False (negative as is).
    /// </summary>
    /// <remarks>
    ///   A document editor ruler shows the margin span as "25", not "-25", since it is where the margin width is
    ///   read and the sign is meaningless.
    /// </remarks>
    property LabelsAbsolute: Boolean read FLabelsAbsolute write SetLabelsAbsolute default False;
    /// <summary>Zoom factor: screen pixels per logical pixel (1.0 = 100%).</summary>
    property Scale: Double read FScale write SetScale stored IsScaleStored;
    /// <summary>Screen pixel offset of the content origin. Usually reflects the width of the corner where the two
/// rulers meet.</summary>
    property Offset: Integer read FOffset write SetOffset default 0;
    /// <summary>Scroll origin (screen pixels). Follows the workspace scroll position.</summary>
    property Origin: Integer read FOrigin write SetOrigin default 0;
    /// <summary>Logical pixel coordinate of the current position marker. Shown when <see cref="ShowMarker"/> is
/// True.</summary>
    property MarkerPosition: Double read FMarkerPosition write SetMarkerPosition stored IsMarkerPositionStored;
    /// <summary>Whether to show the current position marker.</summary>
    property ShowMarker: Boolean read FShowMarker write SetShowMarker default True;
    /// <summary>Whether to show guide lines. If True, double-click adds a guide and right-click removes it.</summary>
    property ShowGuides: Boolean read FShowGuides write SetShowGuides default False;
    /// <summary>Tick number font. Not written to the form file while it is the small font the constructor sets
/// (Segoe UI 7pt).</summary>
    property Font stored IsFontStored;
    /// <summary>
    ///   Target control to follow the mouse on (editor, designer canvas etc.). When set, the ruler marker
    ///   moves along as the mouse moves over that control.
    /// </summary>
    /// <remarks>
    ///   Warning: watching only movement over the ruler itself would not show on the marker the cursor
    ///   position over the content area you actually care about.
    ///
    ///   It chains the target's <c>WindowProc</c> and only peeks at mouse moves, passing them on to the original
    ///   handler, so the app can keep using the target's <c>OnMouseMove</c>.
    ///
    ///   Coordinates assume the same parent (the common layout where ruler and target are siblings).
    ///   For different parents, pass positions directly with <see cref="TrackPoint"/>.
    /// </remarks>
    property TrackControl: TControl read FTrackControl write SetTrackControl;

    /// <summary>Occurs when a guide is added.</summary>
    property OnGuideAdded: TRulerGuideEvent read FOnGuideAdded write FOnGuideAdded;
    /// <summary>Occurs when a guide is removed.</summary>
    property OnGuideRemoved: TRulerGuideEvent read FOnGuideRemoved write FOnGuideRemoved;
    /// <summary>Occurs when the pointer moves over the ruler (position = logical pixels).</summary>
    property OnMarkerMove: TRulerMarkerEvent read FOnMarkerMove write FOnMarkerMove;
  end;

  /// <summary>
  ///   Small square control filling the corner where the horizontal and vertical rulers meet.
  /// </summary>
  /// <remarks>
  ///   With rulers on top and left, as in editors and designers, the top left is empty, and leaving it makes the two
  ///   rulers' backgrounds and borders look misaligned.
  ///   It uses the same background and border tokens as the ruler, so colors need no separate matching.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TRulerCorner = class(TGraphicControl, IAccessibleControl)
  private
    { IAccessibleControl: the ruler corner is decoration, so only its name is announced.
      Without an HWND it cannot be exposed as its own window. The parent control's provider finds this
      interface in AppendGraphicChildren and exposes it as a fragment. }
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
  private
    FBorderColor: TColor;
    FColor: TColor;
    FShowBorder: Boolean;

    procedure SetBorderColor(AValue: TColor);
    procedure SetColor(AValue: TColor);
    procedure SetShowBorder(AValue: Boolean);
  protected
    procedure DoPaint; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Background color. With <c>clNone</c> (default), the same theme background as the ruler.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Border color. With <c>clNone</c> (default), the theme.</summary>
    property BorderColor: TColor read FBorderColor write SetBorderColor default clNone;
    /// <summary>Whether to draw the right and bottom borders. Default True, connecting to the ruler borders.</summary>
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default True;

    property Align;
    property Anchors;
    property Height;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Vcl.WinForms,
  System.Math,
  Vcl.Direct2D;
{$ENDREGION}

{ 96DPI 기준 논리 상수 }
const
  CDefaultThickness = 22;   // 눈금자 교차축 두께
  { CTickMinor/Mid/Major 는 published 프로퍼티의 default 절이 참조하므로 interface 로 올렸다. }
  CDefaultLength = 240;     // 주축 기본 길이

  { 단위별 논리 픽셀 환산(Scale 1.0 기준) }
  CInchPx = 96.0;                     // 1 inch = 96 논리 px
  CCmPx = 96.0 / 2.54;                // 1 cm ≈ 37.7953 논리 px
  CMmPx = 96.0 / 25.4;                // 1 mm ≈ 3.7795 논리 px
  CGuideTolerancePx = 5.0;            // 가이드 제거 히트 허용(논리 px)

{$REGION 'TRulerUnitsHelper'}

function TRulerUnitsHelper.ToString: string;
begin
  case Self of
    ruPixel:
      Result := 'px';
    ruCm:
      Result := 'cm';
    ruInch:
      Result := 'in';
    ruMm:
      Result := 'mm';
  else
    Result := '';
  end;
end;

function TRulerUnitsHelper.ToPixels: Double;
begin
  case Self of
    ruInch:
      Result := CInchPx;
    ruCm:
      Result := CCmPx;
    ruMm:
      Result := CMmPx;
  else
    { ruPixel }
    Result := 1.0;
  end;
end;

function TRulerUnitsHelper.DefaultMinorStep: Double;
begin
  case Self of
    ruCm, ruInch:
      Result := 0.1;   // 1/10 단위(1mm·1/10인치)마다 보조 눈금
  else
    { ruPixel·ruMm — 단위 1 이 이미 충분히 작다 }
    Result := 1.0;
  end;
end;

function TRulerUnitsHelper.DefaultMidEvery: Integer;
begin
  if Self = ruPixel then
  begin
    Exit(50);
  end;

  Result := 5;
end;

function TRulerUnitsHelper.DefaultMajorEvery: Integer;
begin
  if Self = ruPixel then
  begin
    Exit(100);
  end;

  Result := 10;
end;

{$ENDREGION}

{$REGION 'TRulerTick'}

constructor TRulerTick.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  FColor := clNone;
  FMajorLen := CTickMajor;
  FMidLen := CTickMid;
  FMinorLen := CTickMinor;
end;

procedure TRulerTick.Assign(ASource: TPersistent);
begin
  if ASource is TRulerTick then
  begin
    var LSrc := TRulerTick(ASource);
    FColor := LSrc.FColor;
    FMajorEvery := LSrc.FMajorEvery;
    FMajorLen := LSrc.FMajorLen;
    FMidEvery := LSrc.FMidEvery;
    FMidLen := LSrc.FMidLen;
    FMinorLen := LSrc.FMinorLen;
    FMinorStep := LSrc.FMinorStep;
    Change(pcRepaint);

    Exit;
  end;

  inherited;
end;

procedure TRulerTick.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TRulerTick.SetEvery(var AField: Integer; AValue: Integer);
begin
  { 주기 공통 세터 — 음수는 0(=단위 기본값 사용)으로 접는다. }
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AField <> AValue then
  begin
    AField := AValue;
    Change(pcRepaint);
  end;
end;

procedure TRulerTick.SetMajorEvery(const AValue: Integer);
begin
  SetEvery(FMajorEvery, AValue);
end;

procedure TRulerTick.SetMidEvery(const AValue: Integer);
begin
  SetEvery(FMidEvery, AValue);
end;

procedure TRulerTick.SetBaseline(const AMinorStep: Double; AMidEvery, AMajorEvery: Integer);
begin
  FBaseMinorStep := AMinorStep;
  FBaseMidEvery := AMidEvery;
  FBaseMajorEvery := AMajorEvery;
  MinorStep := AMinorStep;
  MidEvery := AMidEvery;
  MajorEvery := AMajorEvery;
end;

function TRulerTick.IsMajorEveryStored: Boolean;
begin
  Result := FMajorEvery <> FBaseMajorEvery;
end;

function TRulerTick.IsMidEveryStored: Boolean;
begin
  Result := FMidEvery <> FBaseMidEvery;
end;

function TRulerTick.IsMinorStepStored: Boolean;
begin
  Result := not SameValue(FMinorStep, FBaseMinorStep);
end;

procedure TRulerTick.SetMinorStep(const AValue: Double);
begin
  { 음수는 0(=단위 기본값)으로. 0 보다 크지만 지나치게 작으면 눈금이 무한히 촘촘해져
    렌더 루프가 길어지므로 렌더 쪽에서 픽셀 간격으로 한 번 더 거른다. }
  var LValue := AValue;
  if LValue < 0 then
  begin
    LValue := 0;
  end;

  if FMinorStep <> LValue then
  begin
    FMinorStep := LValue;
    Change(pcRepaint);
  end;
end;

procedure TRulerTick.SetLen(var AField: Integer; AValue: Integer);
begin
  { 눈금 길이 공통 세터 — 0 미만은 0 으로(눈금 숨김), 상한은 두지 않는다
    (두께보다 길면 렌더가 알아서 잘린다). }
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AField <> AValue then
  begin
    AField := AValue;
    Change(pcRepaint);
  end;
end;

procedure TRulerTick.SetMajorLen(const AValue: Integer);
begin
  SetLen(FMajorLen, AValue);
end;

procedure TRulerTick.SetMidLen(const AValue: Integer);
begin
  SetLen(FMidLen, AValue);
end;

procedure TRulerTick.SetMinorLen(const AValue: Integer);
begin
  SetLen(FMinorLen, AValue);
end;

{$ENDREGION}

{$REGION 'TRuler'}

constructor TRuler.Create(AOwner: TComponent);
begin
  inherited;

  FGuides := TStringList.Create;
  FScale := 1.0;
  FUnits := ruCm;
  FOrientation := roHorizontal;
  FShowMarker := True;
  FShowGuides := False;
  FMarkerPosition := -1;

  { 눈금 기본값은 기존 상수와 같게 둔다(회귀 0). }
  FTick := TRulerTick.Create(Self);
  FTick.OnChanged := TickChanged;

  { 작은 눈금 글꼴 — 상속 Font 를 룰러용으로 조정 }
  Font.Name := 'Segoe UI';
  Font.Size := 7;

  { 기본 크기 — 가로 방향 기준. 주의: 둘 다 <b>96DPI 논리값</b>이다. 배율은 컨트롤이 부모에
    붙을 때 <c>TControl.ChangeScale</c> 이 입힌다 — 여기서 미리 올리면 두 번 곱해진다
    (Width 는 안 올리고 Height 만 올려 한 축만 어긋나 있었다). }
  Width := CDefaultLength;
  Height := CDefaultThickness;
end;

destructor TRuler.Destroy;
begin
  { 주의: 훅을 먼저 걷어낸다 — 남겨 두면 대상이 해제된 우리 메서드를 계속 부른다. }
  SetTrackControl(nil);

  FreeAndNil(FGuides);
  FreeAndNil(FTick);

  inherited;
end;

procedure TRuler.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 대상이 먼저 사라지면 훅을 되돌릴 대상도 없다 — 참조만 끊는다. }
  if (AOperation = opRemove) and (AComponent = FTrackControl) then
  begin
    FTrackControl := nil;
    FTrackOldProc := nil;
  end;
end;

procedure TRuler.AddGuide(const APosition: Double);
begin
  FGuides.Add(FloatToStr(APosition));
  Invalidate;
  if Assigned(FOnGuideAdded) then
  begin
    FOnGuideAdded(Self, APosition);
  end;
end;

procedure TRuler.ClearGuides;
begin
  if FGuides.Count = 0 then
  begin
    Exit;
  end;

  FGuides.Clear;
  Invalidate;
end;

procedure TRuler.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;
  { 포인터가 벗어나면 마커를 숨긴다(음수 = 비표시). }
  if FMarkerPosition >= 0 then
  begin
    FMarkerPosition := -1;
    Invalidate;
  end;
end;

procedure TRuler.DblClick;
begin
  inherited;
  { 가이드 모드에서 더블클릭 → 현재 마커 위치에 가이드 추가 }
  if FShowGuides and (FMarkerPosition >= 0) then
  begin
    AddGuide(FMarkerPosition);
  end;
end;

procedure TRuler.DoPaint;
begin
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  var LPPI := GetRulerPPI;
  var LBg := Theme('bg');
  { 눈금 색 — TickColor 가 지정돼 있으면 그것이 우선(clNone=테마). }
  var LTickColor := FTick.Color;
  if LTickColor = clNone then
  begin
    LTickColor := Theme('text.secondary');
  end;
  var LLabelColor := Theme('text.secondary');
  var LBorderColor := Theme('border');
  var LAccent := Theme('accent');

  D2D.Clear(LBg);

  { 주축(길이) / 교차축(두께) 매핑 }
  var LHorizontal := FOrientation = roHorizontal;
  var LLength: Integer;
  var LThickness: Integer;
  if LHorizontal then
  begin
    LLength := Width;
    LThickness := Height;
  end
  else
  begin
    LLength := Height;
    LThickness := Width;
  end;

  { 눈금 길이 — 96DPI 논리값을 현재 DPI 로 스케일 }
  { 눈금 길이는 프로퍼티(96DPI 논리값)를 현재 DPI 로 스케일한다 — 상수(CTickMinor/Mid/Major)는
    기본값일 뿐이고 밖에서 조절할 수 있다. }
  var LTickMinor := MulDiv(FTick.MinorLen, LPPI, 96);
  var LTickMid := MulDiv(FTick.MidLen, LPPI, 96);
  var LTickMajor := MulDiv(FTick.MajorLen, LPPI, 96);

  { 안쪽 경계선(콘텐츠에 접한 변) }
  if LHorizontal then
  begin
    D2D.DrawHLine(0, LLength, LThickness - 1, LBorderColor, 1.0);
  end
  else
  begin
    D2D.DrawVLine(LThickness - 1, 0, LLength, LBorderColor, 1.0);
  end;

  var LScale := EffectiveScale;

  { 용지·여백처럼 눈금에 가려져야 하는 것 — 파생이 채운다. }
  DrawUnderlay;

  { 눈금 체계 — 단위 기본값을 Tick 프로퍼티가 덮어쓴다.
    LMinorVal = 보조눈금 1칸이 나타내는 단위값, LMinorLog = 그 논리 픽셀 길이. }
  var LMinorVal := FTick.MinorStep;
  if LMinorVal <= 0 then
  begin
    LMinorVal := FUnits.DefaultMinorStep;
  end;

  var LMinorLog := LMinorVal * FUnits.ToPixels;

  var LW5 := FTick.MidEvery;
  if LW5 = 0 then
  begin
    LW5 := FUnits.DefaultMidEvery;
  end;

  var LW10 := FTick.MajorEvery;
  if LW10 = 0 then
  begin
    LW10 := FUnits.DefaultMajorEvery;
  end;

  { 주 눈금 주기가 없으면 레이블을 그릴 자리가 사라진다 — 최소 1 로 올린다.
    중간 눈금은 1 이하면 "중간 없음"이 유효한 설정이라 그대로 둔다(mod 조건이 어긋나
    항상 거짓이 되도록 음수로 접지 않고 아래에서 따로 거른다). }
  if LW10 < 1 then
  begin
    LW10 := 1;
  end;

  var LDx := LMinorLog * LScale;   // 보조눈금 1칸의 화면 픽셀
  if LDx <= 0 then
  begin
    D2D.EndDraw;
    Exit;
  end;

  { 눈금 인덱스 0 의 화면 좌표 — ZeroPosition 만큼 옮긴 자리가 원점이다.
    ZeroPosition 이 0 이 아니면 그 왼쪽(음수 인덱스)에도 눈금이 필요하다. }
  var LOfs := FOffset - FOrigin + Round(FZeroPosition * LScale);

  { 레이블 최대 폭 추정 — 겹침 방지 간격 계산용 }
  var LMaxIdx := Trunc((LLength - LOfs) / LDx);
  if LMaxIdx < 0 then
  begin
    LMaxIdx := 0;
  end;

  var LMaxLabelVal := Round(LMaxIdx * LMinorVal);

  D2D.SetFont(Font.Name, Font.Size);
  var LMaxW := D2D.TextWidth(IntToStr(LMaxLabelVal));
  var LTextH := D2D.TextHeight('0');

  { 시작 인덱스 — 코너(Offset) 이전은 건너뛴다.
    주의: Floor 로 내린다: 원점 왼쪽이면 인덱스가 음수인데 Trunc 는 0 쪽으로 깎아
    첫 눈금 한 칸을 빠뜨린다. }
  var LStartIdx := Floor((FOffset - LOfs) / LDx);

  var LIdx := LStartIdx;
  while True do
  begin
    var LScreen := LOfs + Round(LIdx * LDx);
    if LScreen > LLength then
    begin
      Break;
    end;

    if LScreen >= FOffset then
    begin
      { 눈금 레벨 산정 }
      var LTickLen := 0;
      if LIdx = 0 then
      begin
        LTickLen := 0;
      end
      else
      if LIdx mod LW10 = 0 then
      begin
        LTickLen := LTickMajor;
      end
      else
      if (LW5 > 1) and (LIdx mod LW5 = 0) then
      begin
        { 주의: LW5 가 1 이하면 "중간 눈금 없음" 설정이다 — mod 1 은 늘 0 이라
          그대로 두면 모든 눈금이 중간 눈금이 되어 눈금자가 새까매진다. }
        LTickLen := LTickMid;
      end
      else
      if FUnits <> ruPixel then
      begin
        LTickLen := LTickMinor;
      end;

      { 밀도 억제 — 너무 촘촘하면 보조/중간 눈금 생략 }
      // 밀도 문턱도 화면 px 라 배율을 따른다 — 안 그러면 고배율에서 같은 간격이 더 촘촘히 그려진다.
      if (LTickLen = LTickMinor) and (LDx * LW10 < MulDiv(41, LPPI, 96)) then
      begin
        LTickLen := 0;
      end;

      if (LTickLen = LTickMid) and (LDx * LW10 < MulDiv(21, LPPI, 96)) then
      begin
        LTickLen := 0;
      end;

      { 주 눈금 → 레이블(겹침 방지 간격 적용) }
      var LIsMajor := (LIdx <> 0) and (LIdx mod LW10 = 0);
      var LDrawLabel := False;
      if LIsMajor then
      begin
        var LStride := LW10;
        if LMaxW > LDx * LW10 * 1.5 then
        begin
          LStride := LW10 * 4;
        end
        else
        if LMaxW > LDx * LW10 * 0.7 then
        begin
          LStride := LW10 * 2;
        end;

        LDrawLabel := LIdx mod LStride = 0;
        LTickLen := LTickMajor;
      end;

      { 눈금선(안쪽 변에서 자란다) }
      if LTickLen > 0 then
      begin
        if LHorizontal then
        begin
          D2D.DrawVLine(LScreen, LThickness - LTickLen, LThickness - 1, LTickColor, 1.0);
        end
        else
        begin
          D2D.DrawHLine(LThickness - LTickLen, LThickness - 1, LScreen, LTickColor, 1.0);
        end;
      end;

      { 레이블 — 바깥쪽 변 근처에 배치 }
      if LDrawLabel then
      begin
        { 레이블 = 눈금 인덱스 × 보조눈금 1칸의 단위값. 단위·MinorStep 이 무엇이든
          같은 식으로 나온다(px:100×1=100, cm:10×0.1=1, mm:10×1=10).
          MinorStep 이 소수라 정수로 떨어지지 않으면 소수 한 자리까지 보여준다 —
          반올림해 버리면 이웃 레이블이 같은 숫자로 겹친다. }
        var LVal := LIdx * LMinorVal;
        if FLabelsAbsolute then
        begin
          LVal := Abs(LVal);
        end;

        var LText: string;
        if SameValue(LVal, Round(LVal)) then
        begin
          LText := IntToStr(Round(LVal));
        end
        else
        begin
          LText := FormatFloat('0.#', LVal);
        end;

        var LTextW := D2D.TextWidth(LText);
        if LHorizontal then
        begin
          D2D.DrawText(LText, LScreen - LTextW div 2, 1, LLabelColor, 1.0);
        end
        else
        begin
          D2D.DrawText(LText, Max(1, (LThickness - LTickMajor - LTextW) div 2), LScreen - LTextH div 2, LLabelColor, 1.0);
        end;
      end;
    end;

    Inc(LIdx);
  end;

  { 가이드라인 }
  if FShowGuides then
  begin
    for var I := 0 to FGuides.Count - 1 do
    begin
      var LGuidePos: Double;
      if not TryStrToFloat(FGuides[I], LGuidePos) then
      begin
        Continue;
      end;

      { 마커와 같은 기준 — 가이드 위치도 ScreenToLogical 로 만들어지고
        RemoveGuideNear 가 같은 값으로 비교한다(위 마커 주석 참조). }
      var LScreen := LogicalToScreen(LGuidePos);
      if (LScreen < FOffset) or (LScreen > LLength) then
      begin
        Continue;
      end;

      { 안쪽 변에 삼각형 핸들 }
      var LHandle := MulDiv(4, LPPI, 96);
      if LHorizontal then
      begin
        D2D.DrawVLine(LScreen, 0, LThickness, LAccent, 0.55);
        D2D.FillTriangle(
          Point(LScreen - LHandle, LThickness - 1),
          Point(LScreen + LHandle, LThickness - 1),
          Point(LScreen, LThickness - 1 - LHandle * 2),
          LAccent, 1.0);
      end
      else
      begin
        D2D.DrawHLine(0, LThickness, LScreen, LAccent, 0.55);
        D2D.FillTriangle(
          Point(LThickness - 1, LScreen - LHandle),
          Point(LThickness - 1, LScreen + LHandle),
          Point(LThickness - 1 - LHandle * 2, LScreen),
          LAccent, 1.0);
      end;
    end;
  end;

  { 현재 위치 마커.
    주의: LOfs(눈금 원점)가 아니라 LogicalToScreen 으로 되돌린다 — 마커 값은 마우스 좌표를
    ScreenToLogical 로 바꾼 것이고, 그 기준은 눈금 0 이 아니라 눈금자 시작점이다.
    ZeroPosition 을 쓰는 눈금자(TDocumentRuler 는 왼쪽 여백을 0 으로 잡는다)에서
    LOfs 로 그리면 마커가 딱 ZeroPosition 만큼 어긋나 커서를 따라오지 않는다. }
  if FShowMarker and (FMarkerPosition >= 0) then
  begin
    var LScreen := LogicalToScreen(FMarkerPosition);
    if (LScreen >= FOffset) and (LScreen <= LLength) then
    begin
      if LHorizontal then
      begin
        D2D.DrawVLine(LScreen, 0, LThickness, LAccent, 1.0);
      end
      else
      begin
        D2D.DrawHLine(0, LThickness, LScreen, LAccent, 1.0);
      end;
    end;
  end;

  { 들여쓰기 마커처럼 맨 위에 떠야 하는 것 — 파생이 채운다. }
  DrawOverlay;

  D2D.EndDraw;
end;

procedure TRuler.DrawUnderlay;
begin
  { 베이스는 비워 둔다 — TDocumentRuler 가 용지·여백을 그린다. }
end;

procedure TRuler.DrawOverlay;
begin
  { 베이스는 비워 둔다 — TDocumentRuler 가 들여쓰기 마커를 그린다. }
end;

function TRuler.EffectiveScale: Double;
begin
  Result := FScale;
  if Result <= 0 then
  begin
    Result := 1.0;
  end;
end;

function TRuler.LogicalToScreen(const ALogical: Double): Integer;
begin
  Result := FOffset - FOrigin + Round(ALogical * EffectiveScale);
end;

function TRuler.GetRulerPPI: Integer;
begin
  if (Parent <> nil) and (Parent is TWinControl) then
  begin
    Result := TWinControl(Parent).CurrentPPI;
  end
  else
  begin
    // 주의: Screen.PixelsPerInch 는 주 모니터 값이라 다른 배율 모니터에서 틀린다.
    Result := CurrentPPI;
  end;
end;

procedure TRuler.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  { 가이드 모드 + 우클릭 → 근처 가이드 제거 }
  if FShowGuides and (AButton = mbRight) then
  begin
    var LMain: Integer;
    if FOrientation = roHorizontal then
    begin
      LMain := AX;
    end
    else
    begin
      LMain := AY;
    end;

    RemoveGuideNear(ScreenToLogical(LMain));
  end;
end;

procedure TRuler.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LMain: Integer;
  if FOrientation = roHorizontal then
  begin
    LMain := AX;
  end
  else
  begin
    LMain := AY;
  end;

  var LPos := ScreenToLogical(LMain);
  if FShowMarker then
  begin
    FMarkerPosition := LPos;
    Invalidate;
  end;

  if Assigned(FOnMarkerMove) then
  begin
    FOnMarkerMove(Self, LPos);
  end;
end;

procedure TRuler.TrackPoint(const APoint: TPoint);
begin
  var LMain: Integer;
  if FOrientation = roHorizontal then
  begin
    LMain := APoint.X;
  end
  else
  begin
    LMain := APoint.Y;
  end;

  var LPos := ScreenToLogical(LMain);
  if FShowMarker then
  begin
    FMarkerPosition := LPos;
    Invalidate;
  end;

  if Assigned(FOnMarkerMove) then
  begin
    FOnMarkerMove(Self, LPos);
  end;
end;

procedure TRuler.TrackControlProc(var AMessage: TMessage);
begin
  { 주의: 원래 처리기를 먼저 부른다 — 대상의 정상 동작(그리기·이벤트)이 우선이고,
    우리는 그 뒤에 위치만 엿본다. }
  if Assigned(FTrackOldProc) then
  begin
    FTrackOldProc(AMessage);
  end;

  if (FTrackControl = nil) or not FShowMarker then
  begin
    Exit;
  end;

  case AMessage.Msg of
    WM_MOUSEMOVE:
      begin
        { 대상 클라이언트 좌표 → 눈금자 클라이언트 좌표.
          같은 부모를 전제로 두 컨트롤의 원점 차이만 더한다. }
        { LParam 하위/상위 워드가 곧 클라이언트 x/y 다(부호 있는 16비트). }
        var LPt := Point(
          SmallInt(AMessage.LParamLo) + (FTrackControl.Left - Left),
          SmallInt(AMessage.LParamHi) + (FTrackControl.Top - Top));
        TrackPoint(LPt);
      end;

    CM_MOUSELEAVE:
      begin
        { 대상에서 커서가 나가면 마커를 지운다 — 남아 있으면 없는 위치를 가리킨다. }
        Invalidate;
      end;
  end;
end;

procedure TRuler.SetTrackControl(AValue: TControl);
begin
  if FTrackControl = AValue then
  begin
    Exit;
  end;

  { 이전 대상의 훅을 원상복구한다 — 안 하면 해제된 우리 메서드를 계속 부른다. }
  if (FTrackControl <> nil) and Assigned(FTrackOldProc) then
  begin
    FTrackControl.WindowProc := FTrackOldProc;
    FTrackControl.RemoveFreeNotification(Self);
  end;

  FTrackOldProc := nil;
  FTrackControl := AValue;

  if FTrackControl <> nil then
  begin
    FTrackControl.FreeNotification(Self);
    FTrackOldProc := FTrackControl.WindowProc;
    FTrackControl.WindowProc := TrackControlProc;
  end;
end;

function TRuler.PositionToText(const APosition: Double): string;
begin
  if FUnits = ruPixel then
  begin
    Exit(Format('%.0f px', [APosition]));
  end;

  { mm 는 소수 둘째 자리까지 갈 만큼 잘지 않다 — 한 자리로 충분하다. }
  if FUnits = ruMm then
  begin
    Exit(Format('%.1f mm', [APosition / CMmPx]));
  end;

  Result := Format('%.2f %s', [APosition / FUnits.ToPixels, FUnits.ToString]);
end;

function TRuler.RemoveGuideNear(const APosition: Double): Boolean;
begin
  Result := False;
  for var I := FGuides.Count - 1 downto 0 do
  begin
    var LGuidePos: Double;
    if not TryStrToFloat(FGuides[I], LGuidePos) then
    begin
      Continue;
    end;

    if Abs(LGuidePos - APosition) <= CGuideTolerancePx then
    begin
      FGuides.Delete(I);
      Invalidate;
      if Assigned(FOnGuideRemoved) then
      begin
        FOnGuideRemoved(Self, LGuidePos);
      end;

      Exit(True);
    end;
  end;
end;

function TRuler.ScreenToLogical(AScreen: Integer): Double;
begin
  { LogicalToScreen 의 정확한 역 — 배율 폴백까지 EffectiveScale 한 곳에서 온다. }
  Result := (AScreen - (FOffset - FOrigin)) / EffectiveScale;
end;

procedure TRuler.SetMarkerPosition(const AValue: Double);
begin
  if FMarkerPosition <> AValue then
  begin
    FMarkerPosition := AValue;
    Invalidate;
  end;
end;

procedure TRuler.SetOffset(const AValue: Integer);
begin
  if FOffset <> AValue then
  begin
    FOffset := AValue;
    Invalidate;
  end;
end;

procedure TRuler.SetOrigin(const AValue: Integer);
begin
  if FOrigin <> AValue then
  begin
    FOrigin := AValue;
    Invalidate;
  end;
end;

procedure TRuler.SetTick(const AValue: TRulerTick);
begin
  FTick.Assign(AValue);
end;

procedure TRuler.TickChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TRuler.SetOrientation(const AValue: TRulerOrientation);
begin
  if FOrientation = AValue then
  begin
    Exit;
  end;

  FOrientation := AValue;
  { 교차축 크기를 기본 두께로 맞춘다(주축은 사용자/Align 이 결정). }
  var LThickness := MulDiv(CDefaultThickness, GetRulerPPI, 96);
  if FOrientation = roHorizontal then
  begin
    Height := LThickness;
  end
  else
  begin
    Width := LThickness;
  end;

  Invalidate;
end;

function TRuler.IsFontStored: Boolean;
begin
  Result := not (SameText(Font.Name, 'Segoe UI') and (Font.Size = 7) and (Font.Style = [])
    and (Font.Color = clWindowText) and (Font.Charset = DEFAULT_CHARSET) and (Font.Pitch = TFontPitch.fpDefault));
end;

function TRuler.IsMarkerPositionStored: Boolean;
begin
  Result := not SameValue(FMarkerPosition, -1);
end;

function TRuler.IsScaleStored: Boolean;
begin
  Result := not SameValue(FScale, 1.0);
end;

function TRuler.IsZeroPositionStored: Boolean;
begin
  Result := FZeroPosition <> 0;
end;

procedure TRuler.SetScale(const AValue: Double);
begin
  if FScale <> AValue then
  begin
    FScale := AValue;
    Invalidate;
  end;
end;

procedure TRuler.SetShowGuides(const AValue: Boolean);
begin
  if FShowGuides <> AValue then
  begin
    FShowGuides := AValue;
    Invalidate;
  end;
end;

procedure TRuler.SetShowMarker(const AValue: Boolean);
begin
  if FShowMarker <> AValue then
  begin
    FShowMarker := AValue;
    Invalidate;
  end;
end;

procedure TRuler.SetUnits(const AValue: TRulerUnits);
begin
  if FUnits <> AValue then
  begin
    FUnits := AValue;
    Invalidate;
  end;
end;

procedure TRuler.SetZeroPosition(const AValue: Double);
begin
  if not SameValue(FZeroPosition, AValue) then
  begin
    FZeroPosition := AValue;
    Invalidate;
  end;
end;

procedure TRuler.SetLabelsAbsolute(const AValue: Boolean);
begin
  if FLabelsAbsolute <> AValue then
  begin
    FLabelsAbsolute := AValue;
    Invalidate;
  end;
end;

function TRuler.UIARole: TUIARole;
begin
  Result := urCustom;
end;

function TRuler.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TRuler.UIAValue: string;
begin
  if not FShowMarker then
  begin
    Result := '';
    Exit;
  end;

  Result := PositionToText(FMarkerPosition);
end;

function TRuler.UIAPatterns: TUIAPatterns;
begin
  // 패턴 없음 — 그래픽 자식은 Id 위임 경로가 없다.
  Result := [];
end;

function TRuler.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TRuler.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TRuler.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TRuler.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TRuler.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TRuler.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작.
end;

function TRuler.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TRuler.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음.
end;

procedure TRuler.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음.
end;

procedure TRuler.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음.
end;

function TRuler.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TRuler.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님.
end;

procedure TRuler.UIAElementToggle(const AId: Integer);
begin
  // 내부 요소 없음.
end;

function TRuler.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TRuler.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TRuler.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TRuler.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

{$REGION 'TRulerCorner'}

constructor TRulerCorner.Create(AOwner: TComponent);
begin
  inherited;

  FBorderColor := clNone;
  FColor := clNone;
  FShowBorder := True;

  { 기본 크기는 눈금자 두께와 같은 값으로 둔다 — 대개 그대로 쓰게 된다. }
  Width := CDefaultThickness;
  Height := CDefaultThickness;
end;

procedure TRulerCorner.DoPaint;
begin
  { 주의: D2D 렌더타깃은 BeginD2DPaint 가 첫 호출에서 지연 생성한다 — 이 호출이 빠지면
    FD2DCanvas(D2D 프로퍼티)가 nil 인 채로 D2D.FillRect 등을 불러 AV 가 난다.
    다른 모든 SC 컨트롤(TRuler.DoPaint 포함)과 동일하게 Paint 진입 즉시 호출한다. }
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  var LBg := FColor;
  if LBg = clNone then
  begin
    LBg := Theme('bg');
  end;

  D2D.FillRect(ClientRect, LBg);

  if not FShowBorder then
  begin
    D2D.EndDraw;
    Exit;
  end;

  var LBorder := FBorderColor;
  if LBorder = clNone then
  begin
    LBorder := Theme('border');
  end;

  { 오른쪽·아래만 — 눈금자가 붙는 두 변이다. 네 변을 다 그리면 이어지는 자리에 겹선이 생긴다. }
  D2D.DrawVLine(ClientWidth - 1, 0, ClientHeight, LBorder);
  D2D.DrawHLine(0, ClientWidth, ClientHeight - 1, LBorder);

  D2D.EndDraw;
end;

procedure TRulerCorner.SetBorderColor(AValue: TColor);
begin
  if FBorderColor <> AValue then
  begin
    FBorderColor := AValue;
    Invalidate;
  end;
end;

procedure TRulerCorner.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Invalidate;
  end;
end;

procedure TRulerCorner.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder <> AValue then
  begin
    FShowBorder := AValue;
    Invalidate;
  end;
end;

{$ENDREGION}


function TRulerCorner.UIARole: TUIARole;
begin
  Result := urPane;
end;

function TRulerCorner.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TRulerCorner.UIAValue: string;
begin
  // 값 없음 — 장식 영역이다.
  Result := '';
end;

function TRulerCorner.UIAPatterns: TUIAPatterns;
begin
  { 그래픽 자식 프래그먼트는 위임 경로가 없어 프로바이더가 패턴을 광고하지 않는다
    (AppendGraphicChildren 참조) — 여기서 무엇을 돌려주든 조회되지 않는다. }
  Result := [];
end;

function TRulerCorner.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TRulerCorner.UIAInvoke;
begin
  // Invoke 패턴 미광고 — 무동작.
end;

function TRulerCorner.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TRulerCorner.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TRulerCorner.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TRulerCorner.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작.
end;

function TRulerCorner.UIAElements: TUIAElements;
begin
  // 그래픽 자식은 자기 하위 요소를 낼 수 없다(프래그먼트 한 겹).
  Result := nil;
end;

procedure TRulerCorner.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TRulerCorner.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TRulerCorner.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TRulerCorner.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TRulerCorner.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TRulerCorner.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 요소 없음(no-op).
end;

function TRulerCorner.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TRulerCorner.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 미지원(no-op).
end;

function TRulerCorner.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TRulerCorner.UIAExpandSelf(const AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

end.
