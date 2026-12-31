/// <summary>
///   D2D value-range controls: the unit for the progress bar (TProgressBar), slider (TSlider) and scroll bar
///   (TScrollBar).
/// </summary>
unit Vcl.RangeControls;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,   { TTimer: repetition while −/+ is held down }
  Vcl.AnimEngine,   // TAnimHandle: holds on to the value movement track
  Vcl.AnimTypes,    // easing; SCLerp*: value interpolation and segmented gradient colors
  Vcl.BalloonTip,   { TBalloonTip: drag balloon of svpDrag (popup outside the control) }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.HintWindow,
  Vcl.ScrollBarRenderer,
  Vcl.ScrollController,
  Vcl.StdCtrls,      { TScrollCode · TScrollEvent — TScrollBar.OnScroll }
  Vcl.SliderDecor,   { Slider decoration vocabulary, shared with TRangeSlider }
  Vcl.UIAProvider,
  Vcl.UIAutomation,
  Vcl.Color;
{$ENDREGION}

type
  { A form unit may get only this unit along with TScrollBar, so make the type of the OnScroll handler visible here too }
  TScrollCode = Vcl.StdCtrls.TScrollCode;
  TScrollEvent = Vcl.StdCtrls.TScrollEvent;
const
  scLineUp = System.UITypes.scLineUp;
  scLineDown = System.UITypes.scLineDown;
  scPageUp = System.UITypes.scPageUp;
  scPageDown = System.UITypes.scPageDown;
  scPosition = System.UITypes.scPosition;
  scTrack = System.UITypes.scTrack;
  scTop = System.UITypes.scTop;
  scBottom = System.UITypes.scBottom;
  scEndScroll = System.UITypes.scEndScroll;

type
  /// <summary>
  ///   Progress bar shape.
  /// </summary>
  TProgressBarKind = (
    /// <summary>Rectangular bar (default, the existing rendering).</summary>
    pbkBar,
    /// <summary>A capsule with round ends.</summary>
    pbkRounded,
    /// <summary>Blocks broken at regular intervals, for stepwise work.</summary>
    pbkSegmented,
    /// <summary>Circular ring (donut). Good for putting a percentage in the middle.</summary>
    pbkRing
  );

  /// <summary>
  ///   Orientation of the progress bar (Delphi's <c>Vcl.ComCtrls.TProgressBarOrientation</c>). <c>pbVertical</c>
  ///   fills from bottom to top.
  /// </summary>
  TProgressBarOrientation = (pbHorizontal, pbVertical);

  /// <summary>Delphi's <c>TProgressBarStyle</c>. With <c>pbstMarquee</c> a bar flows instead of showing the value
/// (<c>Indeterminate</c>).</summary>
  TProgressBarStyle = (pbstNormal, pbstMarquee);

  /// <summary>Progress state, shown by the fill color (Delphi's <c>TProgressBarState</c>, PBM_SETSTATE).</summary>
  TProgressBarState = (
    /// <summary>In progress (default). The color is decided by <c>FillColor</c>, the style and the theme.</summary>
    pbsNormal,
    /// <summary>Stopped by an error. The theme's <c>status.danger</c> (red).</summary>
    pbsError,
    /// <summary>Paused. The theme's <c>status.warning</c> (yellow in dark themes, orange in light themes).</summary>
    pbsPaused
  );

  /// <summary>
  ///   D2D progress bar.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TProgressBar = class(TCustomControl, IAccessibleControl)
  private
    FAnimateValue: Boolean;
    FFillColor: TColor;
    FFillColor2: TColor;
    FGlowColor: TColor;
    FGlowIntensity: Single;
    FIndeterminate: Boolean;
    FKind: TProgressBarKind;
    FOrientation: TProgressBarOrientation;
    FMarqueePos: Single;
    { Progress ratio (0..1) to draw on screen. Kept apart from Position so the value flows instead of jumping.
      Warning: Position itself changes immediately, so readers (UIA, app code) are not affected. }
    FShownFraction: Single;
    FTrackColor: TColor;
    FValueAnim: TAnimHandle;
    FValueAnimMs: Integer;
    FShinePos: Single;      { 0..1: current position of the shine band }
    FShineSpeed: Integer;   { Milliseconds for one sweep }
    FShowShine: Boolean;
    FMax: Integer;
    FMin: Integer;
    FStep: Integer;
    FPosition: Integer;
    FShowText: Boolean;
    FState: TProgressBarState;

    const TIMER_ID = 1;
    const FRAME_INTERVAL = 16;   // about 60 fps

    procedure DrawRing(const ARect: TRect; AFraction: Single; const AText: string);
    procedure DrawTrack(const ARect: TRect; AFraction: Single);
    function  Fraction: Single;
    function  PercentText: string;
    /// <summary>Fill color set by the state. False for <c>pbsNormal</c>, where the color is decided as
/// usual.</summary>
    function  StateColor(out AColor: TColor): Boolean;
    /// <summary>End color of the gradient. clNone if none (solid).</summary>
    function  FillEndColor: TColor;
    procedure SetState(AValue: TProgressBarState);
    function  GetStyle: TProgressBarStyle;
    procedure SetStyle(AValue: TProgressBarStyle);
    procedure SetOrientation(AValue: TProgressBarOrientation);
    procedure SetFillColor(AValue: TColor);
    procedure SetFillColor2(AValue: TColor);
    procedure SetTrackColor(AValue: TColor);
    procedure SetIndeterminate(AValue: Boolean);
    /// <summary>Progress ratio (0..1) that Position indicates. The value drawn on screen is
/// <see cref="Fraction"/>.</summary>
    function  TargetFraction: Single;
    procedure SetKind(AValue: TProgressBarKind);
    /// <summary>Fills the progress, as a horizontal gradient if FillColor2 is set.</summary>
    procedure FillProgress(const ARect: TRect; ARadius: Integer; AAccent: TColor);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure SetGlowColor(AValue: TColor);
    procedure SetGlowIntensity(AValue: Single);
    procedure SetShineSpeed(AValue: Integer);
    procedure SetShowShine(AValue: Boolean);
    procedure SetShowText(AValue: Boolean);
    /// <summary>Lays a glow and a flowing shine band on the progress (additive blending).</summary>
    procedure PaintFillEffects(const AFillRect: TRect; ARadius: Integer; AAccent: TColor);
    procedure UpdateMarqueeTimer;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  protected
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
  public
    /// <summary>Advances by <see cref="Step"/>. Past the end it starts over from the beginning (PBM_STEPIT).</summary>
    procedure StepIt;
    /// <summary>Advances by <c>ADelta</c>. Does not go past the end (PBM_DELTAPOS).</summary>
    procedure StepBy(ADelta: Integer);
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: the progress bar supports only the UIA RangeValue pattern (read-only).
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
    { Domain properties published, so range and value can be set in the designer.
      Position is clamped to Min/Max, so the declaration (= streaming) order matters. }
    /// <summary>
    ///   Shows work whose progress is unknown. When on, a bar flows left and right instead of showing
    ///   <c>Position</c> (for pbkRing an arc goes around the ring). The timer runs only while it is on.
    /// </summary>
    property Indeterminate: Boolean read FIndeterminate write SetIndeterminate default False;

    /// <summary>
    ///   Whether the fill flows when <c>Position</c> changes. Default True.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>Position</c> itself changes immediately; only the progress drawn on screen follows. So readers
    ///   (UIA, app code) always see the latest value regardless of this setting.
    ///   During <see cref="Indeterminate"/> there is no value, so nothing is flowed.
    /// </remarks>
    property AnimateValue: Boolean read FAnimateValue write FAnimateValue default True;
    /// <summary>Time for the value to flow (milliseconds). Default 400.</summary>
    property ValueAnimMs: Integer read FValueAnimMs write FValueAnimMs default 400;
    /// <summary>
    ///   Fill color of the progress. With <c>clNone</c> (default) the accent color set by the style or theme is used.
    /// </summary>
    /// <remarks>
    ///   Used with <see cref="FillColor2"/>, this color is the start of the gradient.
    ///   Use it to change only the color without using a style sheet.
    /// </remarks>
    property FillColor: TColor read FFillColor write SetFillColor default clNone;
    /// <summary>
    ///   The end color of the progress fill. With <c>clNone</c> (default) it is painted solid; when set it
    ///   becomes a horizontal gradient from the start color to this color.
    /// </summary>
    /// <remarks>
    ///   The start color is the progress color set by the style or theme. In segmented mode (pbkSegmented) the
    ///   gradient is not split per block; colors are sampled from the whole band so it looks continuous.
    /// </remarks>
    property FillColor2: TColor read FFillColor2 write SetFillColor2 default clNone;
    /// <summary>Progress bar shape (bar, capsule, segments, ring).</summary>
    property Kind: TProgressBarKind read FKind write SetKind default pbkBar;
    /// <summary>
    ///   Direction of filling. Default <c>pbHorizontal</c> (left to right); <c>pbVertical</c> is bottom to top.
    /// </summary>
    /// <remarks>
    ///   All shapes and the flowing bar, shine and glow follow this direction (the ring has no direction). The size
    ///   is not changed; give a tall place with <c>Width</c> and <c>Height</c>. The percentage text does not lie on
    ///   its side.
    /// </remarks>
    property Orientation: TProgressBarOrientation read FOrientation write SetOrientation default pbHorizontal;
    /// <summary>
    ///   Delphi's name: <c>pbstMarquee</c> is the same as turning on <see cref="Indeterminate"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: it hides the common control <c>Style</c> (CSS text). Give a single progress bar its CSS through
    ///   <c>StyleClass</c> and a style sheet.
    /// </remarks>
    property Style: TProgressBarStyle read GetStyle write SetStyle stored False;
    /// <summary>
    ///   Color of the track (the groove not yet filled). With <c>clNone</c> (default) it follows the style or theme.
    /// </summary>
    /// <remarks>
    ///   The contrast with the fill governs the impression of the progress bar; with a faint groove it is
    ///   less obvious how full it is. On dark screens, making the groove darker than the background is crisper.
    /// </remarks>
    property TrackColor: TColor read FTrackColor write SetTrackColor default clNone;

    /// <summary>The amount <see cref="StepIt"/> advances at once (default 10).</summary>
    property Step: Integer read FStep write FStep default 10;
    /// <summary>The value regarded as completion.</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>The value regarded as the start.</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>
    ///   Current progress value. Stored corrected to the <see cref="Min"/> to <see cref="Max"/> range.
    /// </summary>
    property Position: Integer read FPosition write SetPosition default 0;

    /// <summary>
    ///   Whether to show a percentage in the middle. During <c>Indeterminate</c> there is no value, so it is not
    ///   shown even if on.
    /// </summary>
    property ShowText: Boolean read FShowText write SetShowText default False;
    /// <summary>
    ///   Reports error or pause by the fill color. Default <c>pbsNormal</c>.
    /// </summary>
    /// <remarks>
    ///   Other than <c>pbsNormal</c>, it takes precedence over <see cref="FillColor"/>, <see cref="FillColor2"/> and
    ///   the style colors, so that an error shows even on a progress bar with changed colors. Only the color changes:
    ///   the value and the flowing bar (<see cref="Indeterminate"/>) stay.
    /// </remarks>
    property State: TProgressBarState read FState write SetState default pbsNormal;
    /// <summary>
    ///   Whether to show a shine band flowing over the progress. Default False.
    /// </summary>
    /// <remarks>
    ///   When on, the animation timer runs (shared with Indeterminate).
    /// </remarks>
    property ShowShine: Boolean read FShowShine write SetShowShine default False;
    /// <summary>Time for the shine band to sweep once (ms). Default 1600.</summary>
    property ShineSpeed: Integer read FShineSpeed write SetShineSpeed default 1600;
    /// <summary>
    ///   Glow color at the edge of the progress. With <c>clNone</c> (default) the progress color is used.
    /// </summary>
    property GlowColor: TColor read FGlowColor write SetGlowColor default clNone;
    /// <summary>
    ///   Glow strength (0..1). With 0 (default) no glow is drawn.
    /// </summary>
    property GlowIntensity: Single read FGlowIntensity write SetGlowIntensity;
  end;

  /// <summary>
  ///   Slider handle (thumb) shape.
  /// </summary>
  TSliderThumbShape = (
    stsCircle,      /// Round knob (default, the existing rendering)
    stsSquare,      /// Square
    stsRoundRect,   /// Rounded rectangle (a tall capsule, the standard track bar feel)
    stsTriangle     /// Downward-pointing triangle (marker type used with a ruler)
  );

  /// <summary>How the track (bar) is rendered.</summary>
  /// <remarks>
  ///   Warning: this is rendering, not shape: the track's length and thickness stay and only the way
  ///   it is painted changes. The thumb is split the same way into <c>ThumbShape</c> (shape) and
  ///   <c>ThumbStyle</c> (rendering).
  /// </remarks>
  TSliderTrackStyle = (
    /// <summary>Solid rail + solid fill (default, the existing look).</summary>
    trkFlat,
    /// <summary>A capsule with fully round ends. The difference grows with thickness.</summary>
    trkCapsule,
    /// <summary>A carved groove: one dark line at the top of the rail makes it look recessed.</summary>
    trkGroove,
    /// <summary>The fill as an accent color gradient, giving the feel that it deepens as the value grows.</summary>
    trkGradient
  );

  /// <summary>From where to draw the filled span.</summary>
  /// <remarks>
  ///   Warning: needed for a left/right balance. Always filling from the minimum makes a −100..+100 balance
  ///   look half full at the center (0), so it is impossible to read to which side it leans. Extending from
  ///   a reference point makes the fill's direction and length the lean itself.
  /// </remarks>
  TSliderFillMode = (
    /// <summary>From the minimum to the current value (default, the existing look). For seeing "how full", as with
/// volume or brightness.</summary>
    sfmFromMin,
    /// <summary>
    ///   From <c>FillOrigin</c> to the current value. A value below the reference extends to the opposite
    ///   side. For seeing "how far from the reference", such as balance, pan or correction values.
    /// </summary>
    sfmFromOrigin
  );

  /// <summary>How the thumb is rendered. The shape is set separately by <see cref="TSliderThumbShape"/>.</summary>
  /// <remarks>
  ///   Warning: renderings other than <c>thmFlat</c> apply only to a round thumb; a halo around a square or
  ///   triangle marker smudges the shape. Other shapes are silently drawn like <c>thmFlat</c>.
  /// </remarks>
  TSliderThumbStyle = (
    /// <summary>Solid + 1px border (the existing look).</summary>
    thmFlat,
    /// <summary>Two layers of accent halo: the knob looks raised on dark screens.</summary>
    thmGlow,
    /// <summary>A thick accent ring + bright center. The value position is clearest.</summary>
    thmRing,
    /// <summary>A soft shadow hanging below. Natural on light screens.</summary>
    thmShadow
  );

  /// <summary>
  ///   D2D slider (track bar). Selects a value in a range by dragging.
  ///   The colors, sizes and shapes of track, fill and thumb are controlled by published properties.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TSlider = class(TCustomControl, IAccessibleControl)
  private
    FDragging: Boolean;
    /// <summary>The value when the drag started; Esc canceling the drag returns here.</summary>
    FDragStartPosition: Integer;
    /// <summary>The value balloon shown while dragging (<c>svpDrag</c>). Created on first use.</summary>
    FDragTip: TBalloonTip;
    /// <summary>Whether the cursor is over the handle. Updated only when not dragging.</summary>
    FHoverThumb: Boolean;
    FFillColor: TColor;
    FFillMode: TSliderFillMode;
    FFillOrigin: Integer;
    FMax: Integer;
    FMin: Integer;
    FOrientation: TSliderOrientation;
    FPosition: Integer;
    FThumbColor: TColor;
    FThumbShape: TSliderThumbShape;
    FThumbSize: Integer;      // 96 DPI logical px: the diameter if round, the width if square or rounded
    FTrackColor: TColor;
    FTrackHeight: Integer;    // 96 DPI logical px

    { Decorations (caption, current value, ± buttons, ticks): the same vocabulary as TRangeSlider. Rendered by Vcl.SliderDecor. }
    FCaptionPos: TSliderCaptionPos;
    FLabelMode: TSliderLabelMode;
    FShowFullTrack: Boolean;
    FThumbStyle: TSliderThumbStyle;
    FTrackStyle: TSliderTrackStyle;
    FShowSpinButtons: Boolean;
    /// <summary>Which of −/+ the mouse is over: -1 none, 0 = −, 1 = +.</summary>
    FSpinHot: Integer;
    /// <summary>Which of −/+ is pressed now: -1 none, 0 = −, 1 = +.</summary>
    FSpinPressed: Integer;
    /// <summary>Timer that keeps changing the value while −/+ is held.</summary>
    FSpinTimer: TTimer;
    /// <summary>Amount moved per −/+. Treated as 1 if 0 or less.</summary>
    FSpinStep: Integer;
    FCompactMode: Boolean;
    FShowTickLabels: Boolean;
    FShowTicks: Boolean;
    FShowValue: Boolean;
    FValuePos: TSliderValuePos;
    FValueTipDir: TValueTipDir;
    FSubTickCount: Integer;
    FTickColor: TColor;
    FTickCount: Integer;
    FValueFormat: string;

    FOnChange: TNotifyEvent;

    function  ThumbRect: TRect;
    /// <summary>Shows or hides the drag balloon according to the current state.</summary>
    /// <remarks>
    ///   Warning: call it wherever the value changes: drag start, move, end. Missing one place leaves the
    ///   balloon holding the old value or not disappearing after the drag ends.
    /// </remarks>
    procedure UpdateDragTip;
    /// <summary>The thumb radius actually drawn (device px): <c>ThumbSize</c> shrunk to fit the space.</summary>
    /// <remarks>
    ///   Warning: drawing, hit testing and side margins must all use this value. If even one place reads
    ///   <c>FThumbSize</c> directly, the visible circle and the grab area diverge.
    /// </remarks>
    function  ThumbRadius: Integer;
    /// <summary>Input values passed to the decoration renderer. Gathered in one place so rendering and layout use
/// the same values.</summary>
    function  DecorParams: TSliderDecorParams;
    /// <summary>The track area without the decoration space. Paint, ThumbRect and PosFromPoint all use
/// it.</summary>
    function  TrackBounds: TRect;
    /// <summary>Current value display string (ValueFormat applied).</summary>
    function  ValueText: string;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetCaptionPos(AValue: TSliderCaptionPos);
    procedure SetLabelMode(AValue: TSliderLabelMode);
    procedure SpinTick(ASender: TObject);
    /// <summary>Applies −/+ once. <paramref name="AIndex"/> 0 = down, 1 = up.</summary>
    procedure SpinApply(AIndex: Integer);
    /// <summary>Number of the −/+ button at the position. -1 if none.</summary>
    function  SpinAt(AX, AY: Integer): Integer;
    /// <summary>Stops the repetition and clears the pressed display.</summary>
    procedure SpinStop;
    procedure SetSpinStep(AValue: Integer);
    procedure SetShowSpinButtons(AValue: Boolean);
    procedure SetCompactMode(AValue: Boolean);
    procedure SetShowTickLabels(AValue: Boolean);
    procedure SetShowFullTrack(AValue: Boolean);
    procedure SetThumbStyle(AValue: TSliderThumbStyle);
    procedure SetTrackStyle(AValue: TSliderTrackStyle);
    /// <summary>Margin left at both ends of the track (px): enough that the thumb radius + ring/glow are not
/// clipped.</summary>
    /// <remarks>
    ///   Warning: drawing (Paint) and hit testing (ThumbRect) must see the same value; computed separately
    ///   in two places, a mismatch shows at once now that the glow takes more margin.
    /// </remarks>
    function  TrackMargin: Integer;
    procedure SetShowTicks(AValue: Boolean);
    procedure SetShowValue(AValue: Boolean);
    procedure SetValuePos(AValue: TSliderValuePos);
    procedure SetValueTipDir(AValue: TValueTipDir);
    procedure SetSubTickCount(AValue: Integer);
    procedure SetTickColor(AValue: TColor);
    procedure SetTickCount(AValue: Integer);
    procedure SetValueFormat(const AValue: string);
    /// <summary>Computes the value back from the click point. Uses x or y depending on the orientation.</summary>
    function  PosFromPoint(AX, AY: Integer): Integer;
    /// <summary>Length of the main axis (Width if horizontal, Height if vertical).</summary>
    function  MainExtent: Integer;
    procedure SetOrientation(AValue: TSliderOrientation);
    /// <summary>Common update when only the appearance changed, not the slider value.</summary>
    procedure RepaintSlider;
    procedure SetFillColor(AValue: TColor);
    procedure SetFillMode(AValue: TSliderFillMode);
    procedure SetFillOrigin(AValue: Integer);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure SetThumbColor(AValue: TColor);
    procedure SetThumbShape(AValue: TSliderThumbShape);
    procedure SetThumbSize(AValue: Integer);
    procedure SetTrackColor(AValue: TColor);
    procedure SetTrackHeight(AValue: Integer);
    /// <summary>Starts a transition animation if the state changed.</summary>
    /// <remarks>
    ///   Warning: the state decision is in one place, <c>SliderStateOf</c>; drawing and transition must use the
    ///   same decision. Counting separately in two places would draw a state that did not get a transition,
    ///   or the reverse.
    /// </remarks>
    procedure UpdateVisualState;
    function  IsValueFormatStored: Boolean;
  protected
    procedure CancelPointerTracking; override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DoEnter; override;
    procedure DoExit; override;
    /// <summary>This control receives the arrow keys.</summary>
    /// <remarks>
    ///   Warning: without it <c>KeyDown</c> is never called. With nothing in <c>WM_GETDLGCODE</c>, the
    ///   form's <c>IsDialogMessage</c> takes the arrows as keys that move to the next control: the value
    ///   adjusting code is fine but the keys never get there.
    ///   Warning: <c>DLGC_WANTALLKEYS</c> is not used; it swallows Tab too and blocks tab navigation.
    ///     <c>Home</c>, <c>End</c> and <c>Space</c> are not intercepted by the form, so they arrive as they are.
    /// </remarks>
    function  WantKeyDlgCode: Word; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Wheel: changes the value only when turned while it has focus; merely hovering does not change it }
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Raises <see cref="OnChange"/> when the value changes.</summary>
    /// <remarks>
    ///   A control that contains a slider (the status bar zoom panel and the like) overrides this to get value
    ///   changes; <c>OnChange</c> is left for the app.
    /// </remarks>
    procedure DoChange; virtual;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;

    /// <summary>
    ///   Aligns the left and right ends of the track with those of <paramref name="AControl"/>.
    ///   The slider itself gets wider by that much.
    /// </summary>
    /// <remarks>
    ///   Warning: the slider's bounds differ from the track's bounds. So that the thumb is not clipped at the
    ///   ends, the track leaves both ends free by the thumb radius (+ glow); so even with the same <c>Left</c> and
    ///   <c>Width</c> as the combo boxes above and below, the line starts inward and looks misaligned alone.
    ///   Warning: do not subtract that margin by hand: the value depends on <c>ThumbSize</c> and
    ///     <c>ThumbStyle</c> and is DPI scaled. Hard-coding a constant silently misaligns the day the style changes.
    ///   Warning: only meaningful with the same parent (the coordinate systems must match). Does nothing otherwise.
    /// </remarks>
    procedure AlignTrackTo(const AControl: TControl);

    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into the own caption.</summary>
    /// <param name="AValue">The text to show (the slider's name label).</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: the ancestor <c>TCustomControl</c> answers that it takes no text; without this override
    ///   <c>AddControl</c> raises <c>EControlError</c> saying it does not take text.
    ///   The descendant <c>TDBSlider</c> inherits this.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl: the slider supports the UIA RangeValue pattern (value adjustable).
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
    { Warning: domain properties are exposed as published. Otherwise (public)
      they cannot be edited in the form designer, and writing them in a .dfm
      makes the whole form fail to load with EReadError.
      Warning: the declaration order is the .dfm write order: Position must come after Min/Max for the clamp
        to be right (alphabetically Max -> Min -> Orientation -> Position, so it is naturally met). }

    /// <summary>Color of the filled span. With <c>clNone</c> (default), <c>Theme('accent')</c>.</summary>
    property FillColor: TColor read FFillColor write SetFillColor default clNone;
    /// <summary>From where to draw the fill (default <c>sfmFromMin</c> = the existing look).</summary>
    /// <remarks>
    ///   With <c>sfmFromOrigin</c> it extends from <see cref="FillOrigin"/> toward the current value.
    ///   A left/right balance cannot be made without it; see <see cref="FillOrigin"/> for an example.
    /// </remarks>
    property FillMode: TSliderFillMode read FFillMode write SetFillMode default sfmFromMin;
    /// <summary>Reference value of the fill (default 0). Used only when <c>FillMode = sfmFromOrigin</c>.</summary>
    /// <remarks>
    ///   <para>Clamped to <c>Min</c>/<c>Max</c> if out of range; the reference cannot be off the track.</para>
    ///   <para>A complete left/right balance:</para>
    ///   <example>
    ///   <code>
    ///   sld.Min := -100;
    ///   sld.Max := 100;
    ///   sld.Position := 0;
    ///   sld.FillMode := sfmFromOrigin;   // extends from the center
    ///   sld.FillOrigin := 0;
    ///   sld.LabelMode := slmMinMax;      // -100 / 100 at both ends
    ///   sld.ShowTicks := True;
    ///   sld.TickCount := 4;              // 4 intervals = 5 ticks (-100, -50, 0, 50, 100)
    ///   sld.ShowTickLabels := True;      // Warning: the center 0 is printed as a tick value
    ///   </code>
    ///   </example>
    ///   <para>Warning: for a tick at the reference point, <c>TickCount</c> must be even; if odd the center
    ///   falls between ticks and 0 is not shown.</para>
    /// </remarks>
    property FillOrigin: Integer read FFillOrigin write SetFillOrigin default 0;
    /// <summary>Value at the slider's right end (top if vertical).</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>Value at the slider's left end (bottom if vertical).</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>
    ///   Orientation (default horizontal). If vertical, the bottom is the minimum and the top the
    ///   maximum: the usual direction of a volume slider, where raising it increases the value.
    /// </summary>
    /// <remarks>
    ///   Warning: changing the orientation does not swap <c>Width</c>/<c>Height</c> automatically; the caller
    ///   decides the layout (for vertical use, make it narrow and tall).
    /// </remarks>
    property Orientation: TSliderOrientation read FOrientation write SetOrientation default sldHorizontal;
    /// <summary>
    ///   Current value. Stored corrected to the <see cref="Min"/> to <see cref="Max"/> range.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>.dfm</c> is read in declaration order, so this property must be declared after
    ///   <see cref="Min"/>/<see cref="Max"/> for the clamp to be right.
    /// </remarks>
    property Position: Integer read FPosition write SetPosition default 0;
    /// <summary>Thumb color. With <c>clNone</c> (default), <c>Theme('button.bg')</c>.</summary>
    property ThumbColor: TColor read FThumbColor write SetThumbColor default clNone;
    /// <summary>
    ///   Thumb shape (default round).
    /// </summary>
    property ThumbShape: TSliderThumbShape read FThumbShape write SetThumbShape default stsCircle;
    /// <summary>Thumb size (96 DPI logical px, default 12). Minimum 6.</summary>
    /// <remarks>
    ///   <para>The side margins grow with this value, so it is not clipped even at the end positions.</para>
    ///   <para>Warning: if vertical space is short the control shrinks it by itself; a small circle is better
    ///   than a clipped one. Turning on the caption, current value or ticks lets the decorations take space first,
    ///   so a value chosen by looking at <c>Height</c> alone may not actually fit.
    ///   To see the specified size as is, increase <c>Height</c> by what the decorations use.</para>
    ///   <para>It only shrinks and does not enlarge; enlarging just because there is room would give several
    ///   sliders different thumb sizes.</para>
    /// </remarks>
    property ThumbSize: Integer read FThumbSize write SetThumbSize default 10;
    /// <summary>Track color. With <c>clNone</c> (default), <c>Theme('border')</c>.</summary>
    property TrackColor: TColor read FTrackColor write SetTrackColor default clNone;
    /// <summary>Track thickness (96 DPI logical px, default 4 = the existing SLD_TRACK_H). Minimum 1.</summary>
    property TrackHeight: Integer read FTrackHeight write SetTrackHeight default 4;
    /// <summary>
    ///   Whether to draw the track (rail) over the whole range. Default True.
    /// </summary>
    /// <remarks>
    ///   If True, a rail is laid over the whole span from minimum to maximum and the fill on top of it, showing at a
    ///   glance how far the slider can move.
    ///   If False, only the filled span is drawn (no rail). Use it only where there is no reason to show the
    ///   remaining span, such as a progress display.
    /// </remarks>
    property ShowFullTrack: Boolean read FShowFullTrack write SetShowFullTrack default True;
    /// <summary>How to paint the track (bar). Default <c>trkFlat</c> (the existing look).</summary>
    property TrackStyle: TSliderTrackStyle read FTrackStyle write SetTrackStyle default trkFlat;
    /// <summary>How to paint the thumb. Default <c>thmGlow</c>. <c>ThumbShape</c> sets the shape.</summary>
    /// <remarks>
    ///   Warning: the margins at both track ends depend on the rendering: halo, ring and shadow reach outside the
    ///     radius, so without that space they are clipped at the minimum/maximum positions. So changing the
    ///     rendering makes the track length look slightly different.
    /// </remarks>
    property ThumbStyle: TSliderThumbStyle read FThumbStyle write SetThumbStyle default thmGlow;

    { -- Decorations -- vocabulary named to match TRangeSlider. With the defaults nothing is drawn, so the
      existing appearance stays. }
    /// <summary>Title placed beside or above the track. Not shown if empty.</summary>
    property Caption;
    /// <summary>Title position (none/top/left). Default <c>scpTop</c>.</summary>
    property CaptionPos: TSliderCaptionPos read FCaptionPos write SetCaptionPos default scpTop;
    /// <summary>
    ///   Kind of labels shown at both ends of the track (top/bottom if vertical). Default <c>slmNone</c> (no labels,
    ///   the same as the existing screen).
    /// </summary>
    /// <remarks>
    ///   <c>slmMinMax</c> shows <c>Min</c> and <c>Max</c> fixed at both ends; <c>slmValue</c> shows the current
    ///   value formatted with <see cref="ValueFormat"/> at the end of the track (right if horizontal, bottom if
    ///   vertical). It is independent of <see cref="ShowValue"/> (current value in a separate cell); turning both on
    ///   can show the same value twice.
    /// </remarks>
    property LabelMode: TSliderLabelMode read FLabelMode write SetLabelMode default slmNone;
    /// <summary>Whether to put −/+ buttons at both sides of the track (above and below if vertical). Default
/// False.</summary>
    property ShowSpinButtons: Boolean read FShowSpinButtons write SetShowSpinButtons default False;
    /// <summary>Amount moved per press of −/+. Default 1.</summary>
    /// <remarks>Warning: this differs from the keyboard arrows, which use 1/20 of the range.
    ///   A button is aimed at by eye, so the caller decides what "one notch" is
    ///   (10% for zoom).</remarks>
    property SpinStep: Integer read FSpinStep write SetSpinStep default 1;
    /// <summary>Whether to show ticks. Default False.</summary>
    property ShowTicks: Boolean read FShowTicks write SetShowTicks default False;
    /// <summary>Draws in low form: the same content in a smaller height.</summary>
    /// <remarks>
    ///   Warning: for screens with tight rows. In the default form the tick band and the value balloon each
    ///   take their own band, so one slider row eats the room of two. Where several rows stand side by
    ///   side, as in a settings window, only that row looks tall.
    ///   <para>Turning it on changes three things: (1) tick lines are short and attached to the track,
    ///   (2) the value balloon's tail is removed, and (3) its box is laid over the tick value row.</para>
    ///   Warning: off by default; the height of screens already in use must not change silently.
    ///   Warning: meaningful for horizontal sliders. Vertical ones do not use a balloon.
    /// </remarks>
    property CompactMode: Boolean read FCompactMode write SetCompactMode default False;

    /// <summary>Whether to show tick value labels. Visible only when <see cref="ShowTicks"/> is True.</summary>
    property ShowTickLabels: Boolean read FShowTickLabels write SetShowTickLabels default False;
    /// <summary>Whether to show the current value. Default False. <see cref="ValuePos"/> sets where.</summary>
    property ShowValue: Boolean read FShowValue write SetShowValue default False;
    /// <summary>Number of major tick intervals. The number of ticks is this value + 1. Default 10.</summary>
    property TickCount: Integer read FTickCount write SetTickCount default 10;
    /// <summary>Where the current value goes (default <c>svpRight</c> = fixed cell right of the track).</summary>
    /// <remarks>
    ///   <para><c>svpThumb</c> attaches the value as a balloon under the thumb that moves with it; use it when
    ///   a ruler is made of ticks and end labels and only the current value is shown apart.</para>
    ///   <para>Warning: meaningful only horizontally; a vertical thumb moves up and down, so a box fixed
    ///   below cannot follow. A vertical slider leaves it at <c>svpRight</c> (ignored).</para>
    ///   <para>Warning: it can be used together with <c>ShowTickLabels</c>.
    ///   The balloon goes below the tick text, so the ruler and current value are seen together: ticks
    ///   say roughly where, the balloon says exactly how much.</para>
    ///   <para>Warning: that much height is needed; if short, the balloon is pulled inside the control and
    ///   covers the tick values again. Give about 56px at 96 DPI.</para>
    ///   <para>Warning: the balloon takes no space: after the track is seated it is drawn overlapping
    ///   under the thumb, and pulled in if it spills outside the control. So <c>Height</c> need not be increased. If
    ///   the row is tight it overlaps the tick lines, but the tail points at the thumb, so what it says stays
    ///   clear.</para>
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
    /// <summary>Number of minor ticks between major ticks. Default 0 (none).</summary>
    property SubTickCount: Integer read FSubTickCount write SetSubTickCount default 0;
    /// <summary>Tick color. With <c>clNone</c> (default), follows the theme.</summary>
    property TickColor: TColor read FTickColor write SetTickColor default clNone;
    /// <summary>
    ///   Format of the current value display: a <c>Format</c> string with one integer argument.
    ///   Default <c>'%d'</c>. Example: <c>'%d%%'</c>.
    /// </summary>
    property ValueFormat: string read FValueFormat write SetValueFormat stored IsValueFormatStored;

    /// <summary>
    ///   Occurs when the value changes. Keeps coming while dragging.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    // inherited
    /// <summary>Warning: the default is True: a slider is something laid on a background, not a
    ///   background. Keeping the ancestor's default (False) would leave a differently colored square only where
    ///   the slider is whenever the parent paints with a token other than <c>Theme('bg')</c>
    ///   (the zoom slider of a status bar, etc.).</summary>
    property Transparent default True;
    property TabOrder;
    property TabStop;
  end;

  /// <summary>
  ///   D2D scroll bar. A standalone control for reuse inside other components.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TScrollBar = class(TCustomControl, IAccessibleControl)
  private
    FCause: TScrollCause;
    FDragging: Boolean;
    FDragStartPos: Integer;
    FDragStartValue: Integer;
    FHintWnd: THintWindow;
    FHotArrow: TScrollBarPart;
    FHoverThumb: Boolean;
    FKind: TScrollBarKind;
    FLargeChange: Integer;
    FMarks: TScrollMarks;
    FMax: Integer;
    FMin: Integer;
    FMouseOver: Boolean;
    FPageSize: Integer;
    FPosition: Integer;
    FRepeatPart: TScrollBarPart;
    FRepeater: TScrollRepeater;
    { The user is holding a mouse button or key: scEndScroll is sent on release }
    FScrolling: Boolean;
    FKeyScrolling: Boolean;
    FSmallChange: Integer;

    FOnChange: TNotifyEvent;
    FOnMarkDraw: TScrollMarkDrawEvent;
    FOnScroll: TScrollEvent;
    FOnScrollHint: TScrollHintEvent;
    FOnScrollInfo: TScrollInfoEvent;

    procedure ArrowStep(APart: TScrollBarPart);
    procedure DoScrollInfo;
    procedure EndKeyScroll;
    { Released what was held. AAtThumb: the dragged thumb was released }
    procedure EndUserScroll(AAtThumb: Boolean);
    function  GetThumbRect: TRect;
    function  GetTrackLength: Integer;
    function  GetThumbLength: Integer;
    procedure RepeatStep(ASender: TObject);
    procedure RepeatWhilePressed(APart: TScrollBarPart);
    procedure SetMarks(const AValue: TScrollMarks);
    procedure SetOnMarkDraw(AValue: TScrollMarkDrawEvent);
    procedure StartRepeat(APart: TScrollBarPart);
    procedure StopRepeat;
    procedure UpdateScrollHint;
    { The user wants to move to APosition: ask the handler and move where it decides }
    procedure UserScroll(ACode: TScrollCode; ACause: TScrollCause; APosition: Integer);
    /// <summary>State snapshot passed to the shared renderer (TScrollBarRenderer).
    ///   Converts Min/Max/Position/PageSize into ContentSize/ViewSize/Offset.</summary>
    function  BarState: TScrollBarState;
    procedure SetKind(AValue: TScrollBarKind);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetPageSize(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    procedure CancelPointerTracking; override;
    procedure DoExit; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    /// <summary>This control receives the arrow keys, PageUp/PageDown and Home/End (like a Windows scroll
/// bar).</summary>
    function  WantKeyDlgCode: Word; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    /// <summary>The user moved the scroll bar. <see cref="OnScroll"/> is called here.</summary>
    /// <param name="ScrollCode">What moved it.</param>
    /// <param name="ScrollPos">The position to move to. Changing it goes there instead.</param>
    procedure Scroll(ScrollCode: TScrollCode; var ScrollPos: Integer); virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Sets position and range at once. The position is fitted into the new range
/// (SBM_SETRANGE, SBM_SETPOS).</summary>
    procedure SetParams(APosition, AMin, AMax: Integer);

    // IAccessibleControl: the scroll bar supports the UIA RangeValue pattern (value adjustable).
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

    /// <summary>Bundle of the current scroll state (cause, position, range). Same values as passed to the
/// event.</summary>
    function  ScrollInfo: TScrollEventInfo;

    /// <summary>Moves to the very start (Min).</summary>
    procedure ScrollToHome;
    /// <summary>Moves to the very end (Max).</summary>
    procedure ScrollToEnd;
    /// <summary>Moves to the given position. Clamped automatically if out of range.</summary>
    /// <param name="APos">Target position.</param>
    procedure ScrollToPos(APos: Integer);

    /// <summary>
    ///   Shows the scroll hint window with the given text (placed beside the thumb). Hides it if the string is empty.
    ///   While dragging the thumb it is called automatically through <c>OnScrollHint</c>.
    /// </summary>
    /// <param name="AText">The text to show.</param>
    procedure ShowScrollHint(const AText: string);
    /// <summary>Hides the scroll hint window.</summary>
    procedure HideScrollHint;

  published
    { Warning: Marks (TScrollMarks = TArray<T>) is a dynamic array and cannot be DFM streamed, so it
      stays public. The rest are simple types and of object events, so they can be published.
      Position is clamped by Min/Max/PageSize, so it must be declared (= streamed) after them. }
    /// <summary>Horizontal or vertical direction.</summary>
    property Kind: TScrollBarKind read FKind write SetKind default sbVertical;
    /// <summary>Amount moved on a click in the empty track. With 0 (default), <c>PageSize</c> is used.</summary>
    property LargeChange: Integer read FLargeChange write FLargeChange default 0;
  public
    { Dynamic array: cannot be streamed, runtime only. }
    /// <summary>
    ///   Position markers shown on the track, given in the same coordinate system as <c>Min</c> to <c>Max</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: a dynamic array, so not stored in the form file; fill it from code.
    ///   Used to show search results or error line positions on the scroll bar.
    /// </remarks>
    property Marks: TScrollMarks read FMarks write SetMarks;
  published
    /// <summary>End value of the scroll range.</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>Start value of the scroll range.</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>
    ///   The amount visible on one screen. It determines the thumb's length.
    /// </summary>
    /// <remarks>Warning: the upper limit of <see cref="Position"/> is <c>Max - PageSize</c>, not <c>Max</c>.</remarks>
    property PageSize: Integer read FPageSize write SetPageSize default 10;
    /// <summary>
    ///   Current scroll position. Stored corrected to <see cref="Min"/> to <c>Max - PageSize</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>.dfm</c> is read in declaration order, so this property must be declared after
    ///   <c>Min</c>/<c>Max</c>/<c>PageSize</c> for the clamp to be right.
    /// </remarks>
    property Position: Integer read FPosition write SetPosition default 0;
    /// <summary>Amount moved by one arrow button press (one auto-repeat step). Default 1.</summary>
    property SmallChange: Integer read FSmallChange write FSmallChange default 1;

    /// <summary>
    ///   Occurs when the position changes. Use <see cref="OnScrollInfo"/> if the cause is needed too.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>
    ///   Occurs when the user moves it, before the position changes. <c>Position</c> is still the old
    ///   position and <c>ScrollPos</c> is the one to move to; changing it goes there instead. If the position
    ///   actually changed afterwards, <see cref="OnChange"/> follows.
    /// </summary>
    /// <remarks>
    ///   On release <c>scEndScroll</c> arrives. It occurs even when at the end and the position stays.
    ///   Warning: it does not occur for changes to <see cref="Position"/> made from code.
    /// </remarks>
    property OnScroll: TScrollEvent read FOnScroll write FOnScroll;
    /// <summary>Callback giving a chance to draw on the scroll bar (two stages: before and after the thumb).</summary>
    property OnScrollBarDraw: TScrollMarkDrawEvent read FOnMarkDraw write SetOnMarkDraw;
    /// <summary>Called with the cause and position whenever the position changes.</summary>
    property OnScrollInfo: TScrollInfoEvent read FOnScrollInfo write FOnScrollInfo;
    /// <summary>Asks for the hint text of a scroll position (called automatically while dragging).</summary>
    property OnScrollHint: TScrollHintEvent read FOnScrollHint write FOnScrollHint;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

const
  /// 스크롤 힌트 창과 스크롤바 사이 간격(px).
  SCROLLBAR_HINT_GAP = 6;

{$REGION 'TProgressBar'}

constructor TProgressBar.Create(AOwner: TComponent);
begin
  inherited;

  Width := 200;
  Height := 20;
  FMin := 0;
  FStep := 10;
  FMax := 100;
  FPosition := 0;
  FShownFraction := 0;
  FKind := pbkBar;

  { 값 변경을 흘려보내는 것이 기본 — 진행바는 값이 튀면 눈에 거슬린다. }
  FAnimateValue := True;
  FValueAnimMs := 400;
  FFillColor := clNone;
  FFillColor2 := clNone;
  FTrackColor := clNone;

  { 시각 효과는 꺼진 상태가 기본 — 켜지 않으면 효과 없이 그려지고 타이머도 안 돈다. }
  FGlowColor := clNone;
  FGlowIntensity := 0;
  FShinePos := 0;
  FShineSpeed := 1600;
  FShowShine := False;
end;


procedure TProgressBar.SetMax(AValue: Integer);
begin
  if AValue < FMin then
    AValue := FMin;

  if FMax <> AValue then
  begin
    FMax := AValue;
    if FPosition > FMax then
      FPosition := FMax;

    { 범위가 바뀌면 같은 Position 이라도 진행률이 달라진다 — 흘리지 않고 즉시 맞춘다. }
    TAnimEngine.Cancel(FValueAnim);
    FShownFraction := TargetFraction;
    Invalidate;
  end;
end;

procedure TProgressBar.SetMin(AValue: Integer);
begin
  if AValue > FMax then
    AValue := FMax;

  if FMin <> AValue then
  begin
    FMin := AValue;
    if FPosition < FMin then
      FPosition := FMin;

    { 범위가 바뀌면 같은 Position 이라도 진행률이 달라진다 — 흘리지 않고 즉시 맞춘다. }
    TAnimEngine.Cancel(FValueAnim);
    FShownFraction := TargetFraction;
    Invalidate;
  end;
end;

procedure TProgressBar.StepIt;
begin
  var LNext := FPosition + FStep;
  if (LNext > FMax) and (FMax > FMin) then
  begin
    LNext := FMin + (LNext - FMin) mod (FMax - FMin);
  end;

  Position := LNext;
end;

procedure TProgressBar.StepBy(ADelta: Integer);
begin
  Position := FPosition + ADelta;
end;

procedure TProgressBar.SetPosition(AValue: Integer);
var
  LSelf: TProgressBar;
  LFrom: Single;
  LTo: Single;
begin
  AValue := EnsureRange(AValue, FMin, FMax);
  if FPosition = AValue then
  begin
    Exit;
  end;

  LFrom := FShownFraction;

  { 주의: 진행률은 아무도 포커스를 주지 않는 자리라, 알리지 않으면 스크린리더가
    "얼마나 남았나"에 영원히 답하지 못한다. 값이 실제로 바뀐 이 자리에서만 보낸다
    (애니메이션은 FShownFraction 만 움직이므로 여기로 흘러오지 않는다). }
  var LUIAOld := FPosition;
  FPosition := AValue;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LUIAOld, FPosition);

  LTo := TargetFraction;

  { 값이 없는 동안(불확정)이나 흘리지 않기로 한 경우엔 그 자리에서 맞춘다. }
  if FIndeterminate or not FAnimateValue or (csDesigning in ComponentState) then
  begin
    FShownFraction := LTo;
    Invalidate;

    Exit;
  end;

  { 주의: 진행 중이던 값 이동만 끊는다 — 이 컨트롤은 마퀴·샤인에도 타이머를 쓰므로
    대상 전체를 멈추면 그쪽까지 죽는다. }
  TAnimEngine.Cancel(FValueAnim);

  LSelf := Self;
  FValueAnim := TAnimEngine.Start(Self, FValueAnimMs, ekOutCubic,
    procedure(AProgress: Single)
    begin
      LSelf.FShownFraction := LerpSingle(LFrom, LTo, AProgress);
    end);
end;

function TProgressBar.TargetFraction: Single;
begin
  var LRange := FMax - FMin;
  if LRange <= 0 then
  begin
    Exit(0);
  end;

  Result := EnsureRange((FPosition - FMin) / LRange, 0.0, 1.0);
end;

function TProgressBar.Fraction: Single;
begin
  { 주의: 그리기는 <b>표시값</b>을 쓴다 — Position 을 그대로 쓰면 값이 튄다.
    백분율 글자도 이걸 따라가야 막대와 숫자가 따로 놀지 않는다. }
  Result := EnsureRange(FShownFraction, 0.0, 1.0);
end;

function TProgressBar.PercentText: string;
begin
  Result := Format('%.0f%%', [Fraction * 100]);
end;

procedure TProgressBar.FillProgress(const ARect: TRect; ARadius: Integer; AAccent: TColor);
begin
  if ARect.Width <= 0 then
  begin
    Exit;
  end;

  if FillEndColor = clNone then
  begin
    if ARadius > 0 then
    begin
      D2D.FillRoundRect(ARect, ARadius, AAccent);
    end
    else
    begin
      D2D.FillRect(ARect, AAccent);
    end;

    Exit;
  end;

  { 가로 그라디언트 — AVertical=False. }
  if ARadius > 0 then
  begin
    D2D.FillGradientRoundRect(ARect, ARadius, AAccent, FillEndColor, False);
  end
  else
  begin
    D2D.FillGradientRect(ARect, AAccent, FillEndColor, False);
  end;
end;

function TProgressBar.StateColor(out AColor: TColor): Boolean;
begin
  Result := FState <> pbsNormal;
  if Result then
    AColor := if FState = pbsError then Theme('status.danger') else Theme('status.warning');
end;

function TProgressBar.FillEndColor: TColor;
begin
  Result := if FState = pbsNormal then FFillColor2 else clNone;
end;

procedure TProgressBar.SetState(AValue: TProgressBarState);
begin
  if FState = AValue then
    Exit;

  FState := AValue;
  Invalidate;
end;

procedure TProgressBar.SetFillColor(AValue: TColor);
begin
  if FFillColor = AValue then
  begin
    Exit;
  end;

  FFillColor := AValue;
  Invalidate;
end;

procedure TProgressBar.SetFillColor2(AValue: TColor);
begin
  if FFillColor2 = AValue then
  begin
    Exit;
  end;

  FFillColor2 := AValue;
  Invalidate;
end;

procedure TProgressBar.SetTrackColor(AValue: TColor);
begin
  if FTrackColor = AValue then
  begin
    Exit;
  end;

  FTrackColor := AValue;
  Invalidate;
end;

procedure TProgressBar.SetIndeterminate(AValue: Boolean);
begin
  if FIndeterminate = AValue then
  begin
    Exit;
  end;

  FIndeterminate := AValue;
  FMarqueePos := 0;
  UpdateMarqueeTimer;
  Invalidate;
end;

function TProgressBar.GetStyle: TProgressBarStyle;
begin
  Result := if FIndeterminate then pbstMarquee else pbstNormal;
end;

procedure TProgressBar.SetStyle(AValue: TProgressBarStyle);
begin
  SetIndeterminate(AValue = pbstMarquee);
end;

procedure TProgressBar.SetOrientation(AValue: TProgressBarOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    Invalidate;
  end;
end;

procedure TProgressBar.SetKind(AValue: TProgressBarKind);
begin
  if FKind = AValue then
  begin
    Exit;
  end;

  FKind := AValue;
  Invalidate;
end;

procedure TProgressBar.SetShowText(AValue: Boolean);
begin
  if FShowText = AValue then
  begin
    Exit;
  end;

  FShowText := AValue;
  Invalidate;
end;

{ 주의: 타이머는 Indeterminate 인 동안에만 돈다. 항상 켜 두면 화면에 진행바가 여럿인 폼에서
  아무것도 움직이지 않는데 60fps 로 다시 그린다. }
procedure TProgressBar.UpdateMarqueeTimer;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  { 흐르는 막대(Indeterminate)와 샤인 띠가 같은 타이머를 쓴다 — 둘 중 하나만 켜도 돈다. }
  if FIndeterminate or FShowShine then
  begin
    SetTimer(Handle, TIMER_ID, FRAME_INTERVAL, nil);
  end
  else
  begin
    KillTimer(Handle, TIMER_ID);
  end;
end;

procedure TProgressBar.CreateWnd;
begin
  inherited;
  UpdateMarqueeTimer;
end;

procedure TProgressBar.DestroyWnd;
begin
  KillTimer(Handle, TIMER_ID);
  inherited;
end;

procedure TProgressBar.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID <> TIMER_ID then
  begin
    inherited;
    Exit;
  end;

  { 0 → 1 을 약 1.4초에 한 바퀴. 넘치면 되감는다. }
  FMarqueePos := FMarqueePos + 0.012;
  if FMarqueePos > 1.0 then
  begin
    FMarqueePos := FMarqueePos - 1.0;
  end;

  { 샤인은 ShineSpeed(ms) 에 한 바퀴 — 프레임 간격에서 증분을 역산한다.
    상수 증분으로 두면 속도 프로퍼티가 무의미해진다. }
  if FShowShine and (FShineSpeed > 0) then
  begin
    FShinePos := FShinePos + FRAME_INTERVAL / FShineSpeed;
    if FShinePos > 1.0 then
    begin
      FShinePos := FShinePos - 1.0;
    end;
  end;

  Invalidate;
end;

procedure TProgressBar.PaintFillEffects(const AFillRect: TRect; ARadius: Integer; AAccent: TColor);
begin
  if AFillRect.Width <= 0 then
  begin
    Exit;
  end;

  var LGlowCol := FGlowColor;
  if LGlowCol = clNone then
  begin
    LGlowCol := AAccent;
  end;

  var LWantGlow := FGlowIntensity > 0;
  if not (LWantGlow or FShowShine) then
  begin
    Exit;
  end;

  { 주의: 가산 합성 — 겹치는 부분이 더해져 밝아진다. 이게 없으면 알파만 진해질 뿐
    '빛나는' 느낌이 나지 않는다. D2D 1.1 을 못 얻으면 False 가 오지만 그때도
    형태는 그대로 그려진다(밝기만 덜하다). }
  var LAdditive := D2D.BeginAdditive;
  try
    { 진행분 밖으로 빛이 새지 않게 자른다 — 트랙 모양을 그대로 따른다. }
    D2D.PushClip(AFillRect);
    try
      if LWantGlow then
      begin
        { 진행분 오른쪽 끝(진행이 '살아 있는' 지점)에 가장 밝은 점을 둔다. }
        var LR := System.Math.Max(AFillRect.Height, MulDiv(12, CurrentPPI, 96));
        D2D.FillGlow(AFillRect.Right, AFillRect.Top + AFillRect.Height div 2,
          LR, LGlowCol, FGlowIntensity);
      end;

      if FShowShine then
      begin
        { 샤인 띠 — 좁은 세로 글로우가 왼쪽에서 오른쪽으로 지나간다.
          띠 폭은 높이에 비례시켜 굵기가 컨트롤 크기를 따라간다. }
        var LBandR := System.Math.Max(AFillRect.Height, MulDiv(10, CurrentPPI, 96));
        var LX := AFillRect.Left + Round((AFillRect.Width + LBandR * 2) * FShinePos) - LBandR;
        D2D.FillGlow(LX, AFillRect.Top + AFillRect.Height div 2, LBandR, clWhite, 0.45);
      end;
    finally
      D2D.PopClip;
    end;
  finally
    if LAdditive then
    begin
      D2D.EndAdditive;
    end;
  end;
end;

procedure TProgressBar.SetGlowColor(AValue: TColor);
begin
  if FGlowColor <> AValue then
  begin
    FGlowColor := AValue;
    Invalidate;
  end;
end;

procedure TProgressBar.SetGlowIntensity(AValue: Single);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AValue > 1 then
  begin
    AValue := 1;
  end;

  if FGlowIntensity <> AValue then
  begin
    FGlowIntensity := AValue;
    Invalidate;
  end;
end;

procedure TProgressBar.SetShineSpeed(AValue: Integer);
begin
  if AValue < FRAME_INTERVAL then
  begin
    AValue := FRAME_INTERVAL;   { 프레임보다 빠를 수는 없다 }
  end;

  if FShineSpeed <> AValue then
  begin
    FShineSpeed := AValue;
    Invalidate;
  end;
end;

procedure TProgressBar.SetShowShine(AValue: Boolean);
begin
  if FShowShine <> AValue then
  begin
    FShowShine := AValue;
    UpdateMarqueeTimer;   { 타이머를 켜거나 끈다 }
    Invalidate;
  end;
end;

{ 막대형(사각/캡슐/분절) 공통 렌더. AFraction 은 0~1. }
procedure TProgressBar.DrawTrack(const ARect: TRect; AFraction: Single);
begin
  var LRadius := 0;
  if FKind = pbkRounded then
  begin
    { 캡슐 = 반지름이 높이의 절반 }
    LRadius := ARect.Height div 2;
  end;

  { 상태 산정 — 트랙(일반/비활성). 사각형일 때는 기존처럼 StyleFillBox 를 태워
    스타일 오버라이드가 그대로 먹게 한다(회귀 0). 라운드는 스타일 박스가 없으므로 직접 채운다. }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 라운드(캡슐) 트랙도 StyleFillBox 로 통일 — 이전엔 각진 트랙만 스타일 오버라이드를
    받고 캡슐/분절은 리터럴 Theme 로 직접 채워 스타일시트가 못 먹었다.
    ADefRadius 로 반지름을 넘기면 모서리 삼각형 부모색 처리까지 같이 얻는다(회귀 0 — 오늘
    쓰는 값은 그대로 Theme('control.bg')). }
  { 프로퍼티가 지정돼 있으면 스타일/테마보다 우선한다(프로퍼티 > 시트 > 테마). }
  if FTrackColor <> clNone then
  begin
    if LRadius > 0 then
    begin
      D2D.FillRoundRect(ARect, LRadius, FTrackColor);
    end
    else
    begin
      D2D.FillRect(ARect, FTrackColor);
    end;
  end
  else
  begin
    StyleFillBox(ARect, LStyle, Theme('control.bg'), LRadius);
  end;

  { 진행분 채움 — "달성됨" 의미라 캘린더/스케줄러의 "오늘" 표시와 같은 ssChecked 로 매핑 }
  var LAccent: TColor;
  if StateColor(LAccent) then
  else
  if FFillColor <> clNone then
  begin
    LAccent := FFillColor;
  end
  else
  begin
    ResolveStyleColor(ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), LAccent);
  end;

  if FIndeterminate then
  begin
    { 흐르는 막대 — 폭의 30% 짜리 조각이 왼쪽에서 오른쪽으로 지나간다.
      트랙 밖으로 나가는 부분은 잘라서(클램프) 튀어나오지 않게 한다. }
    var LChunk := System.Math.Max(1, Round(ARect.Width * 0.3));
    var LX := ARect.Left + Round((ARect.Width + LChunk) * FMarqueePos) - LChunk;
    var LFill := Rect(System.Math.Max(ARect.Left, LX), ARect.Top,
      System.Math.Min(ARect.Right, LX + LChunk), ARect.Bottom);

    if LFill.Width > 0 then
    begin
      FillProgress(LFill, LRadius, LAccent);
      PaintFillEffects(LFill, LRadius, LAccent);
    end;
  end
  else
  if FKind = pbkSegmented then
  begin
    { 분절 — 96DPI 기준 블록 10px + 간격 4px }
    var LBlock := MulDiv(10, CurrentPPI, 96);
    var LGap := MulDiv(4, CurrentPPI, 96);
    var LStep := LBlock + LGap;
    var LCount := System.Math.Max(1, ARect.Width div LStep);
    var LOn := Round(LCount * AFraction);

    for var I := 0 to LCount - 1 do
    begin
      if I >= LOn then
      begin
        Break;
      end;

      var LX := ARect.Left + I * LStep;
      var LBlockRect := Rect(LX, ARect.Top, System.Math.Min(LX + LBlock, ARect.Right), ARect.Bottom);

      { 주의: 블록마다 그라디언트를 새로 그리면 칸마다 같은 색이 반복돼 띠가 끊겨 보인다.
        전체 띠에서 이 블록 자리의 색을 뽑아 단색으로 칠해야 이어져 보인다. }
      if FillEndColor = clNone then
      begin
        D2D.FillRect(LBlockRect, LAccent);
      end
      else
      begin
        var LSpan := System.Math.Max(1, ARect.Width);
        D2D.FillRect(LBlockRect,
          LerpColor(LAccent, FillEndColor, (LX - ARect.Left + LBlock / 2) / LSpan));
      end;
    end;
  end
  else
  begin
    var LFillW := Round(ARect.Width * AFraction);
    if LFillW > 0 then
    begin
      var LFill := Rect(ARect.Left, ARect.Top, ARect.Left + LFillW, ARect.Bottom);
      FillProgress(LFill, LRadius, LAccent);
      PaintFillEffects(LFill, LRadius, LAccent);
    end;
  end;

  { 테두리 — 배경과 같은 이유로 StyleDrawBorder 로 통일. 미지정 시 기존 Theme('border')
    폴백 = 회귀 0. }
  StyleDrawBorder(ARect, LStyle, Theme('border'), 1.0, LRadius);
end;

{ 원형 링 — 두께는 짧은 변의 1/6, 12시에서 시계 방향으로 채운다. }
procedure TProgressBar.DrawRing(const ARect: TRect; AFraction: Single; const AText: string);
begin
  var LSize := System.Math.Min(ARect.Width, ARect.Height);
  if LSize <= 0 then
  begin
    Exit;
  end;

  var LThick := System.Math.Max(2, LSize div 6);
  var LCX := ARect.Left + ARect.Width div 2;
  var LCY := ARect.Top + ARect.Height div 2;
  var LR := (LSize - LThick) div 2;

  var LTrackColor: TColor;
  var LFillColor: TColor;
  var LRingTextFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Bg, Theme('control.bg'), LTrackColor);
  if not StateColor(LFillColor) then
    ResolveStyleColor(ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), LFillColor);
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LRingTextFg);

  D2D.DrawArc(LCX, LCY, LR, 0, 360, LTrackColor, 1.0, LThick);

  if FIndeterminate then
  begin
    { 값이 없으므로 90도짜리 호가 돈다. }
    D2D.DrawArc(LCX, LCY, LR, -90 + FMarqueePos * 360, 90, LFillColor, 1.0, LThick);
  end
  else
  if AFraction > 0 then
  begin
    D2D.DrawArc(LCX, LCY, LR, -90, AFraction * 360, LFillColor, 1.0, LThick);
  end;

  if AText <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    D2D.DrawTextRect(ARect, AText, taCenter, LRingTextFg);
  end;
end;

function TProgressBar.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TProgressBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LRect := ClientRect;
  var LFraction := Fraction;

  { Indeterminate 중에는 값이 없으므로 백분율을 쓰지 않는다 — 0% 로 굳어 보이면 거짓말이다. }
  var LText := '';
  if FShowText and not FIndeterminate then
  begin
    LText := PercentText;
  end;

  { 주의: <b>어느 모양이든 <u>먼저 지운다</u>.</b> 안 지우면
    트랙이 클라이언트 영역을 <b>다 덮지 않는 모양</b>에서 안 칠한 자리가 그대로 남는다 —
    D2D 표면의 초기값이라 <b>검게</b> 보인다. <c>pbkRounded</c> 의 둥근 <b>네 귀퉁이</b>,
    <c>pbkSegmented</c> 의 블록 사이 틈이 그 자리다.
    <c>pbkBar</c> 는 트랙이 전부를 덮어 드러나지 않을 뿐이다.
    주의: 비용은 없다시피 하다 — 채우기 한 번이고, 어차피 그 위에 트랙을 덮는다. }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  D2D.Clear(LBg);

  if FKind = pbkRing then
  begin
    DrawRing(LRect, LFraction, LText);
  end
  else
  begin
    if FOrientation = pbVertical then
    begin
      { 가로로 누운 막대를 왼쪽으로 돌려 세운다 — 왼쪽 끝이 바닥이 된다 }
      var LMiddle := LRect.Height / 2;
      D2D.RotateAround(LMiddle, LMiddle, -90);
      try
        DrawTrack(Rect(0, 0, LRect.Height, LRect.Width), LFraction);
      finally
        D2D.PopTransform;
      end;
    end
    else
    begin
      DrawTrack(LRect, LFraction);
    end;

    if LText <> '' then
    begin
      D2D.SetFont(Font.Name, Font.Size);
      var LTrackTextFg: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LTrackTextFg);
      D2D.DrawTextRect(LRect, LText, taCenter, LTrackTextFg);
    end;
  end;
end;

procedure TProgressBar.ThemeChanged;
begin
  Invalidate;
end;

function TProgressBar.UIARole: TUIARole;
begin
  Result := urProgressBar;
end;

function TProgressBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TProgressBar.UIAValue: string;
begin
  // Value 패턴 미지원(RangeValue 만 지원) — 무해.
  Result := '';
end;

function TProgressBar.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue];
end;

function TProgressBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TProgressBar.UIAInvoke;
begin
  // 진행바는 Invoke 패턴 미지원 — 무동작.
end;

function TProgressBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TProgressBar.UIAToggle;
begin
  // 진행바는 Toggle 패턴 미지원 — 무동작.
end;

function TProgressBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TProgressBar.UIASetValue(const AValue: string);
begin
  // 진행바는 Value 패턴 미지원 — 무동작.
end;

function TProgressBar.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TProgressBar.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TProgressBar.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TProgressBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TProgressBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TProgressBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TProgressBar.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TProgressBar.UIARange: TUIARange;
begin
  // 진행바는 사용자가 값을 바꿀 수 없는 읽기 전용 RangeValue.
  Result.Value := FPosition;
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
  Result.ReadOnly := True;
end;

procedure TProgressBar.UIARangeSetValue(const AValue: Double);
begin
  // 진행바는 읽기 전용 — 값 변경 무동작.
end;

function TProgressBar.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TProgressBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

const
  { 썸은 트랙(4px)에 비해 작게(10) 둔다 — 크면 줄이 촘촘한 설정 창에서 혼자 커 보인다.
    주의: <b>썸 크기를 바꿀 때 헤일로(SLD_GLOW_*)도 함께 바꾼다</b> — 헤일로 반경은
      <c>LOuterMax</c>(컨트롤 높이)에 걸려 이미 잘려 있어서, 썸만 줄이면 그 자리를
      헤일로가 그대로 메워 바깥 지름이 달라지지 않는다. }
  SLD_THUMB_W    = 10;
  SLD_THUMB_H    = 18;
  SLD_TRACK_H    = 4;

  { −/+ 를 누르고 있을 때 — 첫 되풀이까지의 뜸(ms)과 그 뒤의 간격(ms).
    주의: 윈도우의 키 반복(기본 250ms/30ms)과 비슷하게 둔다 — 사용자의 손은 그 리듬에 익어 있다. }
  SLD_SPIN_DELAY_MS  = 400;
  SLD_SPIN_REPEAT_MS = 60;
  /// <summary>썸 바깥에 그려지는 링의 최대 두께(96DPI 논리 px).
  ///   테두리 1px, 포커스 링 2px 중 큰 값.</summary>
  SLD_RING_W     = 2;
  { 썸 표현별 바깥 여유(96DPI 논리 px). TrackMargin 이 이만큼 트랙 양끝을 비운다. }
  SLD_GLOW_IN    = 3;   // 헤일로 안쪽 겹
  SLD_GLOW_OUT   = 4;   // 헤일로 바깥 겹 — SLD_THUMB_W 와 함께 내렸다(위 주석)
  SLD_RING_THICK = 3;   // thmRing 의 링 두께
  SLD_SHADOW_R   = 3;   // thmShadow 가 아래로 번지는 거리
  /// <summary>트랙 좌우 여백 — 썸 반지름 + 바깥 링 두께.
  ///   썸 반지름만 반영하면 Position 이 Min/Max 일 때 테두리·포커스 링이
  ///   컨트롤 경계에 잘린다.</summary>
  SLD_MARGIN     = SLD_THUMB_W div 2 + SLD_RING_W;

{$ENDREGION}

{$REGION 'TSlider'}

function TSlider.IsValueFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FValueFormat = '%d');
end;

constructor TSlider.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  TabStop := True;
  Width := 200;
  Height := 24;
  FMin := 0;
  FMax := 100;
  FPosition := 0;

  { 외형 기본값은 기존 상수와 같게 둔다(회귀 0) — 원형 썸 14px, 트랙 4px, 색은 테마 폴백. }
  FFillColor := clNone;
  FFillMode := sfmFromMin;
  FFillOrigin := 0;
  FThumbColor := clNone;
  FThumbShape := stsCircle;
  FThumbSize := SLD_THUMB_W;
  FTrackColor := clNone;
  FTrackHeight := SLD_TRACK_H;

  { 장식은 전부 꺼진 상태가 기본 — 켜지 않으면 트랙+썸만 그린다. }
  FCaptionPos := scpTop;
  FLabelMode := slmNone;
  FShowFullTrack := True;
  FThumbStyle := thmGlow;
  FTrackStyle := trkFlat;
  FShowSpinButtons := False;
  FSpinHot := -1;
  FSpinPressed := -1;
  FSpinStep := 1;
  FCompactMode := False;
  FShowTickLabels := False;
  FShowTicks := False;
  FShowValue := False;
  FValuePos := svpRight;
  FSubTickCount := 0;
  FTickColor := clNone;
  FTickCount := 10;
  FValueFormat := '%d';
end;

function TSlider.ValueText: string;
begin
  if FValueFormat = '' then
  begin
    Result := IntToStr(FPosition);
    Exit;
  end;

  { 서식이 인자와 안 맞아도 슬라이더가 죽으면 안 된다 — 실패하면 숫자만 보여 준다. }
  try
    Result := Format(FValueFormat, [FPosition]);
  except
    on E: EConvertError do
    begin
      Result := IntToStr(FPosition);
    end;
  end;
end;

function TSlider.DecorParams: TSliderDecorParams;
begin
  Result := Default(TSliderDecorParams);
  Result.Caption := Caption;
  Result.CaptionPos := FCaptionPos;
  Result.ShowValue := FShowValue;
  Result.ValueText := ValueText;
  Result.LabelMode := FLabelMode;
  Result.ShowSpinButtons := FShowSpinButtons;
  Result.SpinHot := FSpinHot;
  Result.SpinPressed := FSpinPressed;
  Result.ShowTicks := FShowTicks;
  Result.Compact := FCompactMode;
  Result.ShowTickLabels := FShowTickLabels;
  Result.TickCount := FTickCount;
  Result.SubTickCount := FSubTickCount;
  Result.FontName := Font.Name;
  Result.FontSize := Font.Size;
  Result.PPI := FCurrentPPI;
  Result.Horizontal := FOrientation = sldHorizontal;
  { 주의: 눈금을 썸과 같은 자리에 놓으려면 여백을 알려 줘야 한다 — 안 넘기면 눈금이 띠 전체에
    퍼져 썸 중심이 눈금선을 비껴간다. }
  Result.TrackMargin := TrackMargin;

  { 값 말풍선 — 트랙·채움·썸과 같이 <b>부분 스타일</b>을 먼저 본다. 시트가
    TSlider::value 를 주면 그 색, 없으면 테마의 툴팁 토큰으로 떨어진다.
    주의: Theme() 만 부르면 시트로는 바꿀 수 없는 색이 하나 생긴다 — 같은 컨트롤 안에서
    트랙만 시트를 따르고 말풍선은 안 따르면 테마를 갈아 끼웠을 때 여기만 튄다. }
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

function TSlider.TrackBounds: TRect;
begin
  Result := TSliderDecor.Layout(D2D, ClientRect, DecorParams).Track;
end;

function TSlider.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TSlider.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  RepaintSlider;
end;

procedure TSlider.SetCaptionPos(AValue: TSliderCaptionPos);
begin
  if FCaptionPos <> AValue then
  begin
    FCaptionPos := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetLabelMode(AValue: TSliderLabelMode);
begin
  if FLabelMode <> AValue then
  begin
    FLabelMode := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetShowSpinButtons(AValue: Boolean);
begin
  if FShowSpinButtons <> AValue then
  begin
    FShowSpinButtons := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetCompactMode(AValue: Boolean);
begin
  if FCompactMode = AValue then
  begin
    Exit;
  end;

  FCompactMode := AValue;
  Invalidate;
end;

procedure TSlider.SetShowTickLabels(AValue: Boolean);
begin
  if FShowTickLabels <> AValue then
  begin
    FShowTickLabels := AValue;
    RepaintSlider;
  end;
end;

{ 슬라이더의 상태 판정 — 드래그 > 포커스 > 비활성 > 일반.
  주의: <b>유닛 함수로 둔다</b>: TControlStyleState 는 Vcl.Style 소속인데 이 유닛은 그것을
  implementation 에서만 uses 한다. 클래스 메서드로 두면 선언부(interface)에서
  타입이 보이지 않아 E2003 이 난다. 판정을 한 곳에 모으는 목적에는 이걸로 충분하다. }
function SliderStateOf(const AEnabled, ADragging, AFocused: Boolean;
  const AHover: Boolean = False): TControlStyleState;
begin
  Result := ssNormal;
  if not AEnabled then
  begin
    Result := ssDisabled;
  end
  else
  if ADragging then
  begin
    Result := ssPressed;
  end
  else
  if AFocused then
  begin
    Result := ssFocus;
  end
  else
  if AHover then
  begin
    { 주의: <b>손잡이에도 호버가 있어야 한다</b> — 잡을 수 있는 물건인데 마우스를 올려도
      반응이 없으면, FHoverThumb 로 호버를 그리는 TScrollBar 옆에서 슬라이더만 죽어 보인다.
      주의: 눌림·포커스가 이긴다 — 끄는 중에는 커서가 손잡이를 벗어나도 계속 잡고 있는 것이 맞다. }
    Result := ssHover;
  end;
end;

procedure TSlider.UpdateVisualState;
begin
  { 주의: 같은 상태면 ChangeVisualState 가 바로 빠져나온다 — 중복 호출을 걱정하지 않아도 된다.
    거꾸로, 상태가 바뀌는 자리마다 <b>빠짐없이</b> 불러야 한다. 한 곳이라도 빠지면
    그 경로에서만 전환이 안 걸려 "가끔 안 된다"가 된다. }
  ChangeVisualState(SliderStateOf(Enabled, FDragging, Focused));
end;

procedure TSlider.DoEnter;
begin
  inherited;

  UpdateVisualState;
end;

procedure TSlider.DoExit;
begin
  inherited;

  UpdateVisualState;
end;

function TSlider.TrackMargin: Integer;
begin
  { 표현이 반지름 바깥으로 얼마나 나가는지 — 그만큼 더 비운다. 안 그러면 최소/최대
    위치에서 헤일로·링·그림자가 컨트롤 가장자리에 잘린다. }
  var LReserve := SLD_RING_W;
  if FThumbShape = stsCircle then
  begin
    case FThumbStyle of
      thmGlow:
        begin
          LReserve := SLD_GLOW_OUT;
        end;
      thmRing:
        begin
          LReserve := SLD_RING_THICK;
        end;
      thmShadow:
        begin
          LReserve := SLD_SHADOW_R;
        end;
    end;
  end;

  { 주의: 여기서 ThumbRadius(줄어든 실제 반지름)를 쓰면 <b>무한 재귀</b>가 된다 —
    ThumbRadius → TrackBounds → DecorParams → TrackMargin → ThumbRadius.
    그리고 이 값은 DecorParams 로 넘어가 <b>눈금 위치</b>를 정하므로, 장식 레이아웃이
    확정되기 전에 알 수 있어야 한다. 지정 크기 기준으로 잡는다 — 썸이 줄어들면 양 끝에
    여유가 조금 더 남을 뿐이고, 썸과 눈금이 <b>같은 기준</b>을 쓰는 쪽이 훨씬 중요하다. }
  Result := MulDiv(FThumbSize div 2 + LReserve, FCurrentPPI, 96);
end;

procedure TSlider.SetThumbStyle(AValue: TSliderThumbStyle);
begin
  if FThumbStyle <> AValue then
  begin
    FThumbStyle := AValue;
    Invalidate;
  end;
end;

procedure TSlider.AlignTrackTo(const AControl: TControl);
begin
  if not Assigned(AControl) or (AControl.Parent <> Parent) then
  begin
    Exit;
  end;

  var LMargin := TrackMargin;
  SetBounds(AControl.Left - LMargin, Top, AControl.Width + LMargin * 2, Height);
end;

procedure TSlider.SetTrackStyle(AValue: TSliderTrackStyle);
begin
  if FTrackStyle <> AValue then
  begin
    FTrackStyle := AValue;
    Invalidate;
  end;
end;

procedure TSlider.SetShowFullTrack(AValue: Boolean);
begin
  if FShowFullTrack <> AValue then
  begin
    FShowFullTrack := AValue;
    Invalidate;
  end;
end;

procedure TSlider.SetShowTicks(AValue: Boolean);
begin
  if FShowTicks <> AValue then
  begin
    FShowTicks := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetShowValue(AValue: Boolean);
begin
  if FShowValue <> AValue then
  begin
    FShowValue := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetValueTipDir(AValue: TValueTipDir);
begin
  if FValueTipDir <> AValue then
  begin
    FValueTipDir := AValue;
    { 주의: 뜬 채로 바뀌면 그 자리에서 뒤집는다 — 다음 끌기까지 기다릴 이유가 없다. }
    UpdateDragTip;
  end;
end;

procedure TSlider.SetValuePos(AValue: TSliderValuePos);
begin
  if FValuePos <> AValue then
  begin
    FValuePos := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetSubTickCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FSubTickCount <> AValue then
  begin
    FSubTickCount := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetTickColor(AValue: TColor);
begin
  if FTickColor <> AValue then
  begin
    FTickColor := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetTickCount(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FTickCount <> AValue then
  begin
    FTickCount := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.RepaintSlider;
begin
  Invalidate;
end;

procedure TSlider.SetFillColor(AValue: TColor);
begin
  if FFillColor <> AValue then
  begin
    FFillColor := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetFillMode(AValue: TSliderFillMode);
begin
  if FFillMode <> AValue then
  begin
    FFillMode := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetFillOrigin(AValue: Integer);
begin
  { 주의: 여기서 Min/Max 로 자르지 않는다 — .dfm 스트리밍은 알파벳 순이라 FillOrigin 이
    Min/Max <b>보다 먼저</b> 읽힌다. 그 시점의 범위(기본 0..100)로 자르면 -50 같은
    기준값이 조용히 0 이 된다. 자르는 일은 쓰는 쪽(그리기)에서 한다. }
  if FFillOrigin <> AValue then
  begin
    FFillOrigin := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetThumbColor(AValue: TColor);
begin
  if FThumbColor <> AValue then
  begin
    FThumbColor := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetThumbShape(AValue: TSliderThumbShape);
begin
  if FThumbShape <> AValue then
  begin
    FThumbShape := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetThumbSize(AValue: Integer);
begin
  if AValue < 6 then
  begin
    AValue := 6;
  end;

  if FThumbSize <> AValue then
  begin
    { 주의: 썸 크기는 좌우 여백(LMargin)과 히트 판정(ThumbRect)에도 쓰인다 — 렌더만 갱신하면
      드래그 잡히는 위치가 어긋난다. 둘 다 FThumbSize 를 읽으므로 리페인트로 충분하다. }
    FThumbSize := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetTrackColor(AValue: TColor);
begin
  if FTrackColor <> AValue then
  begin
    FTrackColor := AValue;
    RepaintSlider;
  end;
end;

procedure TSlider.SetTrackHeight(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FTrackHeight <> AValue then
  begin
    FTrackHeight := AValue;
    RepaintSlider;
  end;
end;

function TSlider.MainExtent: Integer;
begin
  { 주의: 장식을 뺀 트랙 영역 기준이다. Width/Height 를 그대로 쓰면 제목·현재값·
    ±버튼이 붙을 때 썸이 그 위로 넘어간다 — 렌더·히트테스트·UIA 가 전부 이 함수를 거치므로
    여기 한 곳이 트랙 기준이면 셋이 같이 맞는다. }
  var LTrack := TrackBounds;
  if FOrientation = sldVertical then
  begin
    Result := LTrack.Height;
  end
  else
  begin
    Result := LTrack.Width;
  end;
end;

procedure TSlider.SetOrientation(AValue: TSliderOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    RepaintSlider;
  end;
end;

function TSlider.PosFromPoint(AX, AY: Integer): Integer;
var
  LMargin, LTrackLen: Integer;
begin
  { 좌표는 클라이언트 기준으로 들어오므로 트랙 원점을 빼고 계산한다. }
  var LTrack := TrackBounds;

  { 주의: 그리기와 <b>같은 자</b>를 써야 한다 — 여기만 상수 SLD_MARGIN 을 쓰고 있어서
    ThumbSize·ThumbStyle 을 바꾸면 잡히는 자리가 보이는 썸에서 어긋났다. }
  LMargin := TrackMargin;
  LTrackLen := MainExtent - LMargin * 2;
  if LTrackLen <= 0 then
  begin
    Exit(FMin);
  end;

  if FOrientation = sldVertical then
  begin
    { 주의: 세로는 아래가 최소다 — 화면 y 는 아래로 증가하므로 거리를 뒤집는다.
      뒤집지 않으면 위로 끌수록 값이 작아져 볼륨 슬라이더의 통념과 반대가 된다. }
    Result := FMin + MulDiv((LTrack.Bottom - LMargin) - AY, FMax - FMin, LTrackLen);
  end
  else
  begin
    Result := FMin + MulDiv(AX - LTrack.Left - LMargin, FMax - FMin, LTrackLen);
  end;

  Result := EnsureRange(Result, FMin, FMax);
end;

function TSlider.ThumbRadius: Integer;
begin
  Result := MulDiv(FThumbSize, FCurrentPPI, 96) div 2;

  { 주의: 들어갈 자리보다 크면 <b>줄인다</b> — 안 그러면 원의 위아래가 그대로 잘린다.
    캡션·현재값·눈금을 켜면 트랙 영역이 그만큼 좁아지는데(장식이 자리를 먼저 가져간다)
    ThumbSize 는 컨트롤 높이만 보고 정해 둔 값이라 그 사실을 모른다. 헤일로만
    클램프하면 <b>썸 본체</b>는 여전히 잘린다.
    주의: 쓰는 쪽이 정한 ThumbSize 를 <b>키우지는 않는다</b> — 줄이기만 한다. 자리가 남는다고
    컨트롤이 멋대로 키우면 여러 슬라이더의 썸 크기가 제각각이 된다. }
  var LTrack := TrackBounds;
  var LRoom := LTrack.Height div 2;
  if FOrientation = sldVertical then
  begin
    LRoom := LTrack.Width div 2;
  end;

  Dec(LRoom, MulDiv(1, FCurrentPPI, 96));   // 테두리 한 겹
  if Result > LRoom then
  begin
    Result := LRoom;
  end;

  { 아무리 좁아도 이보다 작으면 집을 수가 없다. }
  var LMinR := MulDiv(3, FCurrentPPI, 96);
  if Result < LMinR then
  begin
    Result := LMinR;
  end;
end;

function TSlider.ThumbRect: TRect;
var
  LMargin, LThumbW, LThumbH, LTrackLen, LOffset: Integer;
begin
  var LTrack := TrackBounds;

  LMargin := TrackMargin;
  LThumbW := ThumbRadius * 2;
  { 히트 영역의 짧은 쪽 — 트랙 영역을 넘지 않는다(넘으면 이웃 컨트롤 자리를 먹는다). }
  LThumbH := System.Math.Min(MulDiv(SLD_THUMB_H, FCurrentPPI, 96), LTrack.Height);
  if FOrientation = sldVertical then
  begin
    LThumbH := System.Math.Min(MulDiv(SLD_THUMB_H, FCurrentPPI, 96), LTrack.Width);
  end;

  LTrackLen := MainExtent - LMargin * 2;

  if (FMax - FMin) > 0 then
  begin
    LOffset := LMargin + MulDiv(FPosition - FMin, LTrackLen, FMax - FMin);
  end
  else
  begin
    LOffset := LMargin;
  end;

  if FOrientation = sldVertical then
  begin
    { 세로는 아래가 최소 — PosFromPoint 와 <b>같은 뒤집기</b>를 쓴다.
      한쪽만 뒤집으면 드래그가 잡히는 위치와 보이는 위치가 어긋난다. }
    var LY := LTrack.Bottom - LOffset;
    var LX := LTrack.Left + LTrack.Width div 2;
    Result := Rect(LX - LThumbH div 2, LY - LThumbW div 2,
      LX + LThumbH div 2, LY + LThumbW div 2);
    Exit;
  end;

  var LCy := LTrack.Top + LTrack.Height div 2;
  Result := Rect(LTrack.Left + LOffset - LThumbW div 2, LCy - LThumbH div 2,
    LTrack.Left + LOffset + LThumbW div 2, LCy + LThumbH div 2);
end;

procedure TSlider.SetMax(AValue: Integer);
begin
  if FMax <> AValue then
  begin
    FMax := AValue;
    if FPosition > FMax then
    begin
      FPosition := FMax;
    end;

    Invalidate;
  end;
end;

procedure TSlider.SetMin(AValue: Integer);
begin
  if FMin <> AValue then
  begin
    FMin := AValue;
    if FPosition < FMin then
    begin
      FPosition := FMin;
    end;

    Invalidate;
  end;
end;

procedure TSlider.SetPosition(AValue: Integer);
begin
  AValue := EnsureRange(AValue, FMin, FMax);
  if FPosition <> AValue then
  begin
    var LOld := FPosition;

    FPosition := AValue;
    Invalidate;

    { 주의: 화살표로 값을 옮기면 <b>포커스는 그대로다</b> — 보내지 않으면 스크린리더가
      바뀐 값을 읽지 못한다. }
    NotifyUIAProperty(UIA_RangeValueValuePropertyId, LOld, FPosition);

    { 주의: 이 컨트롤은 <b>ValuePattern 도 함께</b> 광고한다(UIAPatterns 참조) — 그쪽만 보는
      소비자가 있어서다. 광고했으면 통지도 양쪽으로 가야 한다. }
    NotifyUIAProperty(UIA_ValueValuePropertyId, IntToStr(LOld), IntToStr(FPosition));

    DoChange;
  end;
end;

procedure TSlider.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TSlider.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LTrackRect, LFillRect, LThumb: TRect;
  LTrackY, LTrackW: Integer;

  { 상태별 강조 세기 — 헤일로·링의 알파에 곱한다. 전환 중에는 두 상태 사이를 오간다. }
  function EmphasisOf(AState: TControlStyleState): Single;
  begin
    if AState in [ssFocus, ssPressed] then
    begin
      Result := 2.0;
    end
    else
    begin
      Result := 1.0;
    end;
  end;

begin
  var LState := SliderStateOf(Enabled, FDragging, Focused, FHoverThumb);
  var LStyle := ResolvedStyle(LState);

  { 컨트롤 배경 — 기존 동작 유지(회귀 0). 스타일 background 는 트랙 box 에 적용.
    주의: Transparent 면 부모가 그 자리에 칠한 색을 쓴다 — 폼이 Theme('bg') 와 다른 토큰으로
      칠할 때 슬라이더 자리에 색이 다른 네모가 남던 것을 없앤다. }
  var LBodyBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBodyBg);
  D2D.Clear(BackgroundColor(LBodyBg));

  var LMargin := TrackMargin;
  var LTrackHPx := MulDiv(FTrackHeight, FCurrentPPI, 96);
  var LThumbR := ThumbRadius;

  { ── 장식(제목·현재값·±버튼·눈금) ── 자리를 먼저 잡고 남은 영역만 트랙으로 쓴다.
    TRangeSlider 와 <b>같은 렌더러</b>를 거치므로 두 컨트롤의 여백·어휘가 어긋나지 않는다. }
  var LDecorP := DecorParams;
  var LDecor := TSliderDecor.Layout(D2D, ClientRect, LDecorP);
  TSliderDecor.Paint(D2D, LDecor, LDecorP, FMin, FMax);

  var LBounds := LDecor.Track;
  LTrackY := LBounds.Top + LBounds.Height div 2;

  LTrackW := MainExtent - LMargin * 2;

  { 트랙 배경 box(radius 2).
    주의: 트랙·채움·썸은 <b>부분(part) 스타일</b>로 분리한다 — 컨트롤 레벨 ResolvedStyle 을
    쓰면 시트가 이 타입에 bg 를 주는 순간 <b>트랙 색이 본체 배경과 같아져 트랙이
    사라진다</b>(바로 위에서 LBodyBg 를 같은 값으로 해석해 Clear 하기 때문). 상태별
    스타일을 쓰면 그 상태에 투명이 정의된 순간 StyleFillBox 가 Exit 해서 또 사라진다.
    부분 이름: track / fill / thumb. 시트가 그 부분을 지정하지 않으면 아래 폴백
    (TrackColor·FillColor·ThumbColor → 테마 토큰)이 그대로 쓰여 렌더가 바뀌지 않는다. }
  if FOrientation = sldVertical then
  begin
    var LCx := LBounds.Left + LBounds.Width div 2;
    LTrackRect := Rect(LCx - LTrackHPx div 2, LBounds.Top + LMargin,
      LCx + LTrackHPx div 2, LBounds.Bottom - LMargin);
  end
  else
  begin
    LTrackRect := Rect(LBounds.Left + LMargin, LTrackY - LTrackHPx div 2,
      LBounds.Right - LMargin, LTrackY + LTrackHPx div 2);
  end;
  { 트랙 색 — TrackColor 우선, clNone 이면 테마 폴백.
    주의: 폴백이 'control.bg' 였다. 라이트 테마에서 그 값과 'bg' 가 <b>둘 다 #FFFFFF</b> 라,
      바로 위에서 본체를 흰색으로 지운 뒤 트랙을 같은 흰색으로 칠하고 있었다 — 채워진
      구간만 보이니 "썸 왼쪽에만 바가 그려진다"로 보였다(다크 테마에서는 두 값이 달라
      멀쩡했다). 트랙은 <b>레일</b>이므로 선 색('border')을 폴백으로 쓴다. 다크에서는
      border 와 control.bg 가 같은 값이라 보이던 모습이 그대로다. }
  var LTrackCol := FTrackColor;
  if LTrackCol = clNone then
  begin
    LTrackCol := Theme('border');
  end;

  { 모서리 반지름 — 캡슐이면 두께의 절반이라 양끝이 완전히 둥글어진다. }
  var LTrackRadius := MulDiv(2, FCurrentPPI, 96);
  if FTrackStyle = trkCapsule then
  begin
    LTrackRadius := LTrackHPx div 2;
  end;

  if FShowFullTrack then
  begin
    StyleFillBox(LTrackRect, ResolvedPartStyle('track', ssNormal), LTrackCol, LTrackRadius);

    { 홈 — 레일 위쪽에 어두운 선 한 줄. 안으로 들어가 보이게 하는 가장 값싼 방법이다. }
    if FTrackStyle = trkGroove then
    begin
      var LGrooveRect := LTrackRect;
      LGrooveRect.Bottom := LGrooveRect.Top + MulDiv(1, FCurrentPPI, 96);
      D2D.FillRect(LGrooveRect, Theme('text.secondary'), 0.35);
    end;
  end;

  { 채워진 구간 }
  if (FMax - FMin) > 0 then
  begin
    { 채움의 <b>시작 값</b>. 기본(sfmFromMin)은 최솟값에서 뻗는다.
      sfmFromOrigin 이면 기준값에서 현재값 쪽으로 뻗는다 — 현재값이 기준보다 작으면
      <b>반대쪽</b>으로 자란다. 이것이 좌우 밸런스의 전부다. }
    var LOriginVal := FMin;
    if FFillMode = sfmFromOrigin then
    begin
      LOriginVal := EnsureRange(FFillOrigin, FMin, FMax);
    end;

    var LOriginPx := MulDiv(LOriginVal - FMin, LTrackW, FMax - FMin);
    var LValuePx := MulDiv(FPosition - FMin, LTrackW, FMax - FMin);
    var LNear := System.Math.Min(LOriginPx, LValuePx);
    var LFar := System.Math.Max(LOriginPx, LValuePx);

    if FOrientation = sldVertical then
    begin
      { 세로는 <b>아래에서 위로</b> 채운다 — 값이 클수록 위까지 찬다. }
      var LCx2 := LBounds.Left + LBounds.Width div 2;
      LFillRect := Rect(LCx2 - LTrackHPx div 2, LBounds.Bottom - LMargin - LFar,
        LCx2 + LTrackHPx div 2, LBounds.Bottom - LMargin - LNear);
    end
    else
    begin
      LFillRect := Rect(LBounds.Left + LMargin + LNear, LTrackY - LTrackHPx div 2,
        LBounds.Left + LMargin + LFar, LTrackY + LTrackHPx div 2);
    end;

    var LFillCol := FFillColor;
    if LFillCol = clNone then
    begin
      LFillCol := Theme('accent');
    end;

    { 채움도 부분 스타일 경유 — 시트가 TSlider::fill 을 주면 그 색, 없으면 기존 폴백. }
    ResolveStyleColor(ResolvedPartStyle('fill', LState).Bg, LFillCol, LFillCol);
    if FTrackStyle = trkGradient then
    begin
      { 밝은 쪽 → 본색. 세로 슬라이더는 위아래로, 가로는 좌우로 흐른다 — 값이 커지는
        방향과 그라디언트 방향이 어긋나면 어색하다. }
      D2D.FillGradientRoundRect(LFillRect, LTrackRadius,
        BlendPartColor(LFillCol, clWhite, 0.45), LFillCol,
        FOrientation = sldVertical);
    end
    else
    begin
      D2D.FillRoundRect(LFillRect, LTrackRadius, LFillCol);
    end;
  end;

  { 썸 — 원형 노브가 기본. 중심/반지름은 ThumbRect 에서 산출(트랙/채움/포커스는 유지). }
  LThumb := ThumbRect;

  var LThumbCX := (LThumb.Left + LThumb.Right) div 2;
  var LThumbCY := (LThumb.Top + LThumb.Bottom) div 2;

  { 썸 색 — ThumbColor 우선, clNone 이면 기존 테마 폴백. }
  var LThumbCol := FThumbColor;
  if LThumbCol = clNone then
  begin
    LThumbCol := Theme('button.bg');
  end;

  var LThumbStyle := ResolvedPartStyle('thumb', LState);
  ResolveStyleColor(LThumbStyle.Bg, LThumbCol, LThumbCol);

  { 모양별 렌더. 테두리는 한 픽셀 큰 도형을 먼저 깔아 표현한다
    (Vcl.Direct2D 에 도형 stroke 가 없어 DrawColorDot 과 같은 패턴).
    색은 맨 위에서 상태(LState)로 이미 해석한 LStyle 을 재사용 — 썸 테두리는 현재
    호버/눌림/포커스 상태를 그대로 반영해야 하므로 본체와 같은 스타일을 쓴다. }
  var LEdge := MulDiv(1, FCurrentPPI, 96);
  var LThumbBorder: TColor;
  ResolveStyleColor(LThumbStyle.BorderColor, Theme('border'), LThumbBorder);

  { 주의: 썸 <b>바깥</b> 표현(헤일로·링·그림자·포커스 링)은 그릴 자리가 있는 만큼만 그린다.
    가로는 TrackMargin 이 양끝을 비워 두지만 <b>세로는 컨트롤 높이가 곧 한계</b>다 —
    기본 높이 24 에 썸 반지름 + 헤일로가 그 절반을 넘으면 위아래가 잘린다.
    평소에는 알파가 0.12/0.22 로 옅어 눈에 안 띄다가, 포커스에서 두 배가 되는 순간
    잘린 자리가 드러난다.
    주의: <b>높이를 늘리지 않고 반경을 줄여</b> 맞춘다 — 쓰는 쪽이 잡아 둔 크기를 컨트롤이
    말없이 바꾸면 폼 배치가 어긋난다. 장식(눈금·값)이 있으면 LBounds 가 그만큼
    좁으므로 헤일로가 눈금 위로 번지지도 않는다. }
  var LOuterMax := System.Math.Min(
    System.Math.Min(LThumbCX - LBounds.Left, LBounds.Right - LThumbCX),
    System.Math.Min(LThumbCY - LBounds.Top, LBounds.Bottom - LThumbCY)) - LEdge;
  if LOuterMax < LThumbR + LEdge then
  begin
    LOuterMax := LThumbR + LEdge;   // 자리가 없어도 썸 자신과 테두리는 그린다
  end;

  case FThumbShape of
    stsSquare:
      begin
        D2D.FillRect(Rect(LThumbCX - LThumbR - LEdge, LThumbCY - LThumbR - LEdge,
          LThumbCX + LThumbR + LEdge, LThumbCY + LThumbR + LEdge), LThumbBorder);
        D2D.FillRect(Rect(LThumbCX - LThumbR, LThumbCY - LThumbR,
          LThumbCX + LThumbR, LThumbCY + LThumbR), LThumbCol);
      end;

    stsRoundRect:
      begin
        { 세로로 긴 캡슐 — 폭은 ThumbSize, 높이는 SLD_THUMB_H(표준 트랙바 비율). }
        var LHalfH := MulDiv(SLD_THUMB_H, FCurrentPPI, 96) div 2;
        var LRad := LThumbR div 2;
        D2D.FillRoundRect(Rect(LThumbCX - LThumbR - LEdge, LThumbCY - LHalfH - LEdge,
          LThumbCX + LThumbR + LEdge, LThumbCY + LHalfH + LEdge), LRad, LThumbBorder);
        D2D.FillRoundRect(Rect(LThumbCX - LThumbR, LThumbCY - LHalfH,
          LThumbCX + LThumbR, LThumbCY + LHalfH), LRad, LThumbCol);
      end;

    stsTriangle:
      begin
        { 아래를 가리키는 삼각 — 폴리곤으로 채운다(선 조합은 이음매가 벌어진다). }
        var LTop := LThumbCY - LThumbR;
        var LBot := LThumbCY + LThumbR;
        D2D.FillPolygon([
          TPoint.Create(LThumbCX - LThumbR - LEdge, LTop - LEdge),
          TPoint.Create(LThumbCX + LThumbR + LEdge, LTop - LEdge),
          TPoint.Create(LThumbCX, LBot + LEdge)], LThumbBorder);
        D2D.FillPolygon([
          TPoint.Create(LThumbCX - LThumbR, LTop),
          TPoint.Create(LThumbCX + LThumbR, LTop),
          TPoint.Create(LThumbCX, LBot)], LThumbCol);
      end;
  else
    begin
      { 강조색 — 헤일로·링이 쓴다. 채움색을 따라가야 트랙과 한 벌로 보인다.
        주의: 썸 색을 그대로 쓰면 안 된다. LumiCamera 는 <b>어두운 패널 위의 밝은 노브</b>라
          성립하던 것이고, 라이트 테마에서는 흰 위에 흰색이라 아무것도 안 보인다 —
          트랙에서 겪은 것과 같은 실수를 썸에서 한 번 더 했다. }
      var LAccent := FFillColor;
      if LAccent = clNone then
      begin
        LAccent := Theme('accent');
      end;

      { 포커스·드래그는 <b>표현을 진하게</b> 해서 알린다. 단색 원을 r+2 에
        덧그리면 작은 반경에서 각져 보인다.
        주의: 계단식으로 뛰지 않고 <b>StateBlend 로 건너간다</b> — 이전 상태의 세기에서
        지금 상태의 세기로 흐른다. 전환을 끈 환경(AnimateStateChanges=False,
        Windows "애니메이션 효과 표시" 꺼짐, 디자이너)에서는 엔진이 진행률 1 을
        즉시 주므로 딱 바뀐다. }
      var LEmph := EmphasisOf(PrevVisualState) +
        (EmphasisOf(VisualState) - EmphasisOf(PrevVisualState)) * StateBlend;

      case FThumbStyle of
        thmGlow:
          begin
            D2D.FillCircle(LThumbCX, LThumbCY,
              System.Math.Min(LThumbR + MulDiv(SLD_GLOW_OUT, FCurrentPPI, 96), LOuterMax),
              LAccent, 0.12 * LEmph);
            D2D.FillCircle(LThumbCX, LThumbCY,
              System.Math.Min(LThumbR + MulDiv(SLD_GLOW_IN, FCurrentPPI, 96), LOuterMax),
              LAccent, 0.22 * LEmph);
            { 헤일로만으로는 밝은 배경에서 노브 경계가 흐릿하다. }
            D2D.FillCircle(LThumbCX, LThumbCY, LThumbR + LEdge, LThumbBorder);
          end;

        thmRing:
          begin
            D2D.FillCircle(LThumbCX, LThumbCY,
              System.Math.Min(LThumbR + MulDiv(SLD_RING_THICK, FCurrentPPI, 96), LOuterMax), LAccent);
          end;

        thmShadow:
          begin
            { 아래로 한 칸씩 내리며 옅게 — 부드러운 드리움을 겹으로 흉내 낸다.
              주의: 한 겹마다 중심이 1 내려가고 반경도 1 커지므로 <b>아래로 2배</b>가 필요하다. }
            var LShR := System.Math.Min(MulDiv(SLD_SHADOW_R, FCurrentPPI, 96),
              (LOuterMax - LThumbR) div 2);
            for var LStep := LShR downto 1 do
            begin
              D2D.FillCircle(LThumbCX, LThumbCY + LStep, LThumbR + LStep,
                Theme('border'), 0.10);
            end;

            D2D.FillCircle(LThumbCX, LThumbCY, LThumbR + LEdge, LThumbBorder);
          end;
      else
        D2D.FillCircle(LThumbCX, LThumbCY, LThumbR + LEdge, LThumbBorder);
      end;

      D2D.FillCircle(LThumbCX, LThumbCY, LThumbR, LThumbCol);
    end;
  end;

  { 포커스 — 원형 썸은 위에서 <b>표현을 진하게</b> 하는 것으로 이미 알렸다(LEmph).
    주의: 여기서 단색 링을 한 번 더 덧그리면 헤일로 위에 각진 원이 얹혀 모양이 무너진다.
      다른 모양(사각·삼각)은 그 강조가 없으므로 링을 그린다. }
  if Focused and (FThumbShape <> stsCircle) then
  begin
    var LFocusRing: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssFocus).Bg, Theme('accent'), LFocusRing);
    D2D.FillCircle(LThumbCX, LThumbCY,
      System.Math.Min(LThumbR + MulDiv(2, FCurrentPPI, 96), LOuterMax), LFocusRing);
    D2D.FillCircle(LThumbCX, LThumbCY, LThumbR, LThumbCol);
  end;

  { 주의: 값 말풍선은 <b>썸을 그린 뒤</b> — 자리는 장식 레이아웃이 잡아 두지만 가로 위치는
    썸 중심이라 여기서만 알 수 있다. }
  TSliderDecor.PaintValueBubble(D2D, LDecor.ValueBubble, LThumbCX, ValueText, LDecorP);
end;

{ 주의: <b>팝업을 여기서 반드시 없앤다.</b> 최상위 창이라 <b>부모가 사라져도 화면에
  남는다</b> — 폼을 닫는 순간 값 상자만 덩그러니 떠 있게 된다. }
destructor TSlider.Destroy;
begin
  FreeAndNil(FDragTip);

  inherited;
end;

{ 끌기 말풍선 — 끄는 동안에만, <c>svpDrag</c> 일 때만.

  주의: <b>앵커는 썸이다</b>(트랙이 아니다). 상자는 썸 <b>바로 위</b>에 뜨고 꼭지점이
    썸을 내려다본다 — 어느 자리의 값인지가 그 삼각으로만 드러난다.
  주의: <b>세로 슬라이더에서는 안 쓴다</b> — 컨트롤 안 말풍선과 같은 이유로, 값 자리가
    썸을 따라 위아래로 움직이면 읽는 눈이 계속 따라다녀야 한다. }
procedure TSlider.UpdateDragTip;
begin
  if not (FDragging and FShowValue and (FValuePos = svpDrag) and
          (FOrientation = sldHorizontal)) then
  begin
    TSliderDecor.HideDragValue(FDragTip);

    Exit;
  end;

  var LThumb := ThumbRect;
  var LTopLeft := ClientToScreen(LThumb.TopLeft);
  var LBottomRight := ClientToScreen(LThumb.BottomRight);

  TSliderDecor.ShowDragValue(FDragTip,
    Rect(LTopLeft.X, LTopLeft.Y, LBottomRight.X, LBottomRight.Y),
    ValueText, DecorParams);
end;

procedure TSlider.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  { ±버튼을 먼저 본다 — 버튼 영역은 트랙 밖이라 PosFromPoint 로 넘기면 값이 양 끝으로
    튄다(그리기만 하고 클릭을 안 받으면 '버튼이 안 눌린다'가 된다). }
  var LSpin := SpinAt(AX, AY);

  if LSpin >= 0 then
  begin
    { 주의: <b>누르는 즉시 한 번, 그리고 누르고 있으면 되풀이한다.</b> 스크롤바·스핀에디트가
      다 그렇게 동작하고, 사용자는 그 동작을 <b>이미 알고</b> 있다 — 한 번에 한 눈금만
      움직이면 100% 에서 200% 로 가는 데 열 번을 눌러야 한다. }
    FSpinPressed := LSpin;
    Invalidate;

    SpinApply(LSpin);

    if not Assigned(FSpinTimer) then
    begin
      FSpinTimer := TTimer.Create(Self);
      FSpinTimer.OnTimer := SpinTick;
    end;

    { 첫 되풀이는 <b>뜸을 들인다</b> — 그러지 않으면 한 번 누르려던 것이 두세 번이 된다. }
    FSpinTimer.Interval := SLD_SPIN_DELAY_MS;
    FSpinTimer.Enabled := True;

    Exit;
  end;

  FDragging := True;
  FDragStartPosition := FPosition;
  UpdateVisualState;
  Position := PosFromPoint(AX, AY);
  UpdateDragTip;
end;

procedure TSlider.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  { 되풀이도 함께 멈춘다 — 누른 채 컨트롤 밖으로 나가면 MouseUp 이 여기 오지 않을 수 있다. }
  SpinStop;

  if FSpinHot >= 0 then
  begin
    FSpinHot := -1;
    Invalidate;
  end;

  if FHoverThumb then
  begin
    FHoverThumb := False;
    Invalidate;
  end;
end;

procedure TSlider.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FDragging then
  begin
    Position := PosFromPoint(AX, AY);
    UpdateDragTip;

    Exit;
  end;

  { −/+ 위에 올라갔는지 — 눌림 표시와 <b>같은 사각형</b>으로 판정한다(SpinAt). }
  var LNewSpin := SpinAt(AX, AY);

  if LNewSpin <> FSpinHot then
  begin
    FSpinHot := LNewSpin;
    Invalidate;
  end;

  { 잡히는 자리와 <b>같은</b> 사각형으로 판정한다 — 보이는 반응과 실제로 잡히는 자리가
    어긋나면 "여기 잡히는 줄 알았는데" 가 된다. }
  var LNewHover := ThumbRect.Contains(Point(AX, AY));
  if LNewHover <> FHoverThumb then
  begin
    FHoverThumb := LNewHover;
    Invalidate;
  end;
end;

function TSlider.SpinAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if not FShowSpinButtons then
  begin
    Exit;
  end;

  var LDecor := TSliderDecor.Layout(D2D, ClientRect, DecorParams);
  var LPt := Point(AX, AY);

  if LDecor.SpinDown.Contains(LPt) then
  begin
    Exit(0);
  end;

  if LDecor.SpinUp.Contains(LPt) then
  begin
    Exit(1);
  end;
end;

procedure TSlider.SpinApply(AIndex: Integer);
begin
  var LStep := FSpinStep;

  if LStep <= 0 then
  begin
    LStep := 1;
  end;

  if AIndex = 0 then
  begin
    Position := FPosition - LStep;
  end
  else
  begin
    Position := FPosition + LStep;
  end;
end;

procedure TSlider.SpinTick(ASender: TObject);
begin
  { 첫 뜸 뒤부터는 <b>빠르게</b> 되풀이한다 — 이 줄이 없으면 계속 느린 간격으로 돈다. }
  FSpinTimer.Interval := SLD_SPIN_REPEAT_MS;

  if FSpinPressed < 0 then
  begin
    SpinStop;

    Exit;
  end;

  { 주의: <b>단추를 벗어나면 멈춘다</b> — 누른 채로 마우스를 옮겼는데 값이 계속 오르면
    「멈출 방법이 없는」 컨트롤이 된다(버튼의 관례와도 어긋난다). }
  var LPt := ScreenToClient(Mouse.CursorPos);

  if SpinAt(LPt.X, LPt.Y) <> FSpinPressed then
  begin
    Exit;
  end;

  SpinApply(FSpinPressed);
end;

procedure TSlider.SpinStop;
begin
  if Assigned(FSpinTimer) then
  begin
    FSpinTimer.Enabled := False;
  end;

  if FSpinPressed >= 0 then
  begin
    FSpinPressed := -1;
    Invalidate;
  end;
end;

procedure TSlider.SetSpinStep(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  FSpinStep := AValue;
end;

procedure TSlider.CancelPointerTracking;
begin
  inherited;

  FDragging := False;
end;

procedure TSlider.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  SpinStop;

  if FDragging then
  begin
    FDragging := False;
    UpdateVisualState;
    UpdateDragTip;   { 끌기가 끝났으니 숨긴다 — 이 줄이 빠지면 말풍선이 떠 있는 채로 남는다 }
    Invalidate;   // ssPressed → ssNormal/ssFocus 전환을 화면에 반영(안 하면 잔상이 남는다)
  end;

  inherited;
end;

function TSlider.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TSlider.KeyDown(var Key: Word; Shift: TShiftState);
var
  LStep: Integer;
begin
  inherited;

  { Esc: 끌고 있던 것을 취소하고 끌기 전 값으로 돌아간다(윈도우 슬라이더·스크롤바와 같다) }
  if (Key = VK_ESCAPE) and FDragging then
  begin
    FDragging := False;
    Position := FDragStartPosition;
    UpdateVisualState;
    UpdateDragTip;
    Invalidate;
    Key := 0;

    Exit;
  end;

  LStep := System.Math.Max(1, (FMax - FMin) div 20);

  case Key of
    VK_LEFT, VK_DOWN:
      Position := FPosition - LStep;
    VK_RIGHT, VK_UP:
      Position := FPosition + LStep;
    VK_HOME:
      Position := FMin;
    VK_END:
      Position := FMax;
    { 주의: PgUp 은 <b>위쪽 화살표와 같은 방향</b>이어야 한다 — ↑ 는 늘고
      PgUp 은 주면 모순이다(스핀·스테퍼는 둘 다 는다). }
    VK_PRIOR:
      Position := FPosition + LStep * 5;
    VK_NEXT:
      Position := FPosition - LStep * 5;
  end;
end;

function TSlider.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if (not Focused) or (not Enabled) then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  var LStep := System.Math.Max(1, (FMax - FMin) div 20);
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

procedure TSlider.ThemeChanged;
begin
  Invalidate;
end;

function TSlider.UIARole: TUIARole;
begin
  Result := urSlider;
end;

function TSlider.UIAName: string;
begin
  Result := Caption;
  if Result = '' then
    Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSlider.UIAValue: string;
begin
  // RangeValue 와 같은 값을 문자열로도 노출한다 — Win32 트랙바와 동일한 방식.
  Result := IntToStr(FPosition);
end;

function TSlider.UIAPatterns: TUIAPatterns;
begin
  // 주의: RangeValue 만 노출하면 값을 읽을 수 없는 소비자가 많다. 스크린 리더 일부와
  //  UIA 자동화의 GetValue 경로는 ValuePattern 만 보므로, 같은 값을 양쪽으로 준다.
  //  Win32 트랙바도 두 패턴을 함께 노출한다.
  Result := [upRangeValue, upValue];
end;

function TSlider.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSlider.UIAInvoke;
begin
  // 슬라이더는 Invoke 패턴 미지원 — 무동작.
end;

function TSlider.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSlider.UIAToggle;
begin
  // 슬라이더는 Toggle 패턴 미지원 — 무동작.
end;

function TSlider.UIAReadOnly: Boolean;
begin
  // 슬라이더는 값 설정이 가능하다 → RangeValue IsReadOnly=False(AT/자동화가 SetValue 를 허용하도록).
  Result := False;
end;

procedure TSlider.UIASetValue(const AValue: string);
begin
  // 문자열 경로도 RangeValue 와 같은 세터로 보낸다(Position 이 EnsureRange 로 클램프).
  var LValue := 0;
  if TryStrToInt(Trim(AValue), LValue) then
  begin
    Position := LValue;
  end;
end;

function TSlider.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TSlider.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TSlider.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TSlider.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TSlider.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSlider.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSlider.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TSlider.UIARange: TUIARange;
begin
  Result.Value := FPosition;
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

procedure TSlider.UIARangeSetValue(const AValue: Double);
begin
  // SetPosition 이 EnsureRange 로 FMin..FMax 클램프를 수행한다.
  Position := Round(AValue);
end;

function TSlider.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TSlider.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

const
  SCB_MIN_THUMB = 20;

{$ENDREGION}

{$REGION 'TScrollBar'}

constructor TScrollBar.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: upRangeValue 를 광고하므로 탭으로 닿아야 한다 — 아니면 키보드만 쓰는 사용자는
    스크롤바를 조작할 수 없다. 자매인 TSlider 와 규약을 맞춘다. }
  TabStop := True;

  FKind := sbVertical;
  { 폭도 공용 렌더러의 메트릭을 따른다 — 값을 박으면 다른 컨트롤의 스크롤바와
    달라 나란히 놓을 때 눈에 띈다.
    주의: 얇은 폭(BarThickness)이 아니라 확장 폭이다 — 독립 컨트롤은 제 영역 밖으로 넓어져
    겹칠 자리가 없으므로 확장 단계가 들어갈 폭을 처음부터 가져야 한다. }
  Width := TScrollBarRenderer.ExpandedThickness(CurrentPPI);
  Height := 200;
  FMin := 0;
  FMax := 100;
  FPageSize := 10;
  FPosition := 0;
  FSmallChange := 1;
  FLargeChange := 0;   // 0 = PageSize 사용
  FCause := sccProgram;
  FHotArrow := sbpNone;
  FRepeatPart := sbpNone;
end;

destructor TScrollBar.Destroy;
begin
  { 반복 타이머가 살아 있으면 해제된 인스턴스를 콜백이 참조한다 — 반드시 정리. }
  StopRepeat;
  FreeAndNil(FRepeater);
  FreeAndNil(FHintWnd);

  inherited;
end;

function TScrollBar.ScrollInfo: TScrollEventInfo;
begin
  Result.Vertical := FKind = sbVertical;
  Result.Cause := FCause;
  Result.Offset := FPosition;
  Result.MaxOffset := FMax;
  Result.ContentSize := System.Math.Max(FMax - FMin, 0) + System.Math.Max(1, FPageSize);
  Result.ViewSize := System.Math.Max(1, FPageSize);
end;

{ 위치가 바뀔 때마다 원인과 함께 알린다. 원인은 1회성이라 보고 후 기본값으로 되돌린다
  — 그러지 않으면 다음 코드 변경이 직전 원인(휠·드래그 등)을 잘못 물려받는다. }
procedure TScrollBar.DoScrollInfo;
begin
  if Assigned(FOnScrollInfo) then
  begin
    FOnScrollInfo(Self, ScrollInfo);
  end;

  if FCause = sccThumbDrag then
  begin
    UpdateScrollHint;
  end;

  FCause := sccProgram;
end;

procedure TScrollBar.UpdateScrollHint;
begin
  if not Assigned(FOnScrollHint) then
  begin
    Exit;
  end;

  var LText := '';
  FOnScrollHint(Self, ScrollInfo, LText);
  ShowScrollHint(LText);
end;

procedure TScrollBar.ShowScrollHint(const AText: string);
begin
  if (AText = '') or not HandleAllocated then
  begin
    HideScrollHint;
    Exit;
  end;

  if not Assigned(FHintWnd) then
  begin
    FHintWnd := THintWindow.Create(Self);
  end;

  var LRect := FHintWnd.CalcHintRect(Screen.Width div 3, AText, nil);
  var LThumb := GetThumbRect;

  { 세로바는 왼쪽에, 가로바는 위쪽에 붙인다 — 스크롤바와 커서를 가리지 않는 쪽. }
  var LAnchor: TPoint;
  if FKind = sbVertical then
  begin
    LAnchor := Point(-LRect.Width - MulDiv(SCROLLBAR_HINT_GAP, FCurrentPPI, 96),
      (LThumb.Top + LThumb.Bottom) div 2 - LRect.Height div 2);
  end
  else
  begin
    LAnchor := Point((LThumb.Left + LThumb.Right) div 2 - LRect.Width div 2,
      -LRect.Height - MulDiv(SCROLLBAR_HINT_GAP, FCurrentPPI, 96));
  end;

  LAnchor := ClientToScreen(LAnchor);
  LRect.SetLocation(LAnchor);

  FHintWnd.ActivateHint(LRect, AText);
end;

procedure TScrollBar.HideScrollHint;
begin
  if Assigned(FHintWnd) then
  begin
    FHintWnd.ReleaseHandle;
  end;
end;

procedure TScrollBar.ScrollToHome;
begin
  ScrollToPos(FMin);
end;

procedure TScrollBar.ScrollToEnd;
begin
  ScrollToPos(FMax);
end;

procedure TScrollBar.ScrollToPos(APos: Integer);
begin
  Position := APos;   // SetPosition 이 범위를 자른다
end;

procedure TScrollBar.SetMarks(const AValue: TScrollMarks);
begin
  FMarks := AValue;
  Invalidate;
end;

procedure TScrollBar.SetOnMarkDraw(AValue: TScrollMarkDrawEvent);
begin
  FOnMarkDraw := AValue;
  Invalidate;
end;

{ 화살표 1스텝. 자동반복 타이머도 이 경로를 쓴다. }
procedure TScrollBar.ArrowStep(APart: TScrollBarPart);
begin
  var LStep := System.Math.Max(1, FSmallChange);

  if APart = sbpArrowLess then
  begin
    UserScroll(scLineUp, sccArrow, FPosition - LStep);
  end
  else
  if APart = sbpArrowMore then
  begin
    UserScroll(scLineDown, sccArrow, FPosition + LStep);
  end;
end;

procedure TScrollBar.Scroll(ScrollCode: TScrollCode; var ScrollPos: Integer);
begin
  if Assigned(FOnScroll) then
  begin
    FOnScroll(Self, ScrollCode, ScrollPos);
  end;
end;

procedure TScrollBar.UserScroll(ACode: TScrollCode; ACause: TScrollCause; APosition: Integer);
begin
  var LTarget := EnsureRange(APosition, FMin, FMax);
  Scroll(ACode, LTarget);

  { 원인은 처리기 뒤에 적는다 — 처리기가 코드로 자리를 옮기면 그것은 sccProgram 이다 }
  FCause := ACause;
  try
    Position := LTarget;
  finally
    { 자리가 그대로면 DoScrollInfo 가 돌지 않아 원인이 남는다 }
    FCause := sccProgram;
  end;
end;

procedure TScrollBar.EndUserScroll(AAtThumb: Boolean);
begin
  if AAtThumb then
  begin
    UserScroll(scPosition, sccThumbDrag, FPosition);
  end;

  UserScroll(scEndScroll, sccProgram, FPosition);
end;

procedure TScrollBar.RepeatStep(ASender: TObject);
begin
  ArrowStep(FRepeatPart);
end;

procedure TScrollBar.StartRepeat(APart: TScrollBarPart);
begin
  StopRepeat;

  if not (APart in [sbpArrowLess, sbpArrowMore]) then
  begin
    Exit;
  end;

  { 누른 채 컨트롤 밖으로 나가도 MouseUp 을 받으려면 캡처가 필요하다 — 없으면 바깥에서
    버튼을 떼는 순간 StopRepeat 이 불리지 않아 반복이 계속 돈다. }
  MouseCapture := True;

  FRepeatPart := APart;

  if not Assigned(FRepeater) then
  begin
    FRepeater := TScrollRepeater.Create(Self);
    FRepeater.OnRepeat := RepeatStep;
  end;

  { 타이머를 못 걸어도 누른 순간의 1스텝은 이미 처리됐다 — 반복만 포기한다. }
  FRepeater.Start;
end;

procedure TScrollBar.RepeatWhilePressed(APart: TScrollBarPart);
begin
  { OnScroll 처리기가 대화상자를 열었다면 단추는 이미 떨어졌고, 놓은 소식은 다시 오지 않는다 }
  if FScrolling then
  begin
    StartRepeat(APart);
  end;
end;

procedure TScrollBar.StopRepeat;
begin
  if Assigned(FRepeater) then
  begin
    FRepeater.Stop;
  end;

  FRepeatPart := sbpNone;
end;

procedure TScrollBar.SetKind(AValue: TScrollBarKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Invalidate;
  end;
end;

procedure TScrollBar.SetMax(AValue: Integer);
begin
  if FMax <> AValue then
  begin
    FMax := AValue;
    if FPosition > FMax then
    begin
      FPosition := FMax;
    end;

    Invalidate;
  end;
end;

procedure TScrollBar.SetMin(AValue: Integer);
begin
  if FMin <> AValue then
  begin
    FMin := AValue;
    if FPosition < FMin then
    begin
      FPosition := FMin;
    end;

    Invalidate;
  end;
end;

procedure TScrollBar.SetPageSize(AValue: Integer);
begin
  if FPageSize <> AValue then
  begin
    FPageSize := System.Math.Max(1, AValue);
    Invalidate;
  end;
end;

procedure TScrollBar.SetParams(APosition, AMin, AMax: Integer);
begin
  if AMax < AMin then
  begin
    raise EArgumentOutOfRangeException.CreateFmt('%d < %d', [AMax, AMin]);
  end;

  FMin := AMin;
  FMax := AMax;
  { 자리가 그대로여도 새 범위로 다시 그린다 }
  Invalidate;
  Position := APosition;
end;

procedure TScrollBar.SetPosition(AValue: Integer);
begin
  AValue := EnsureRange(AValue, FMin, FMax);
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Invalidate;

    if Assigned(FOnChange) then
    begin
      FOnChange(Self);
    end;

    DoScrollInfo;
  end;
end;

function TScrollBar.GetTrackLength: Integer;
begin
  if FKind = sbVertical then
    Result := Height
  else
    Result := Width;
end;

function TScrollBar.GetThumbLength: Integer;
var
  LRange: Integer;
begin
  LRange := FMax - FMin + FPageSize;
  if LRange <= 0 then
    Exit(GetTrackLength);

  Result := System.Math.Max(SCB_MIN_THUMB, MulDiv(GetTrackLength, FPageSize, LRange));
end;

function TScrollBar.BarState: TScrollBarState;
begin
  Result := Default(TScrollBarState);

  if FKind = sbVertical then
  begin
    Result.Orientation := sboVertical;
  end
  else
  begin
    Result.Orientation := sboHorizontal;
  end;

  Result.Bounds := ClientRect;
  { Min/Max/PageSize → 콘텐츠/뷰 길이로 환산.
    Max-Min 은 "스크롤 가능한 최대 오프셋"이므로 콘텐츠 = 그 값 + 한 페이지. }
  { 주의: System.Math.Max 로 한정 — 이 클래스에 Max 프로퍼티가 있어 그냥 Max 라고 쓰면
    프로퍼티로 해석돼 컴파일 오류(E2066)가 난다. }
  Result.ViewSize    := System.Math.Max(1, FPageSize);
  Result.ContentSize := System.Math.Max(FMax - FMin, 0) + Result.ViewSize;
  Result.Offset      := FPosition - FMin;
  Result.PPI         := CurrentPPI;
  { 독립 컨트롤은 사용자가 명시적으로 배치한 것이므로 항상 보인다.
    확장(트랙+화살표)은 컨트롤 위 호버 또는 드래그 중. }
  Result.Expanded    := FMouseOver or FDragging;
  Result.ThumbHot    := FHoverThumb;
  Result.Dragging    := FDragging;
  Result.HotArrow    := FHotArrow;
  Result.ShowArrows  := True;

  { 마커는 Min~Max 좌표로 받지만 렌더러는 콘텐츠 좌표(0 기준)를 쓴다 — Min 만큼 당긴다. }
  SetLength(Result.Marks, Length(FMarks));
  for var I := 0 to High(FMarks) do
  begin
    Result.Marks[I] := FMarks[I];
    Result.Marks[I].StartPos := FMarks[I].StartPos - FMin;
    Result.Marks[I].EndPos := FMarks[I].EndPos - FMin;
  end;
end;

function TScrollBar.GetThumbRect: TRect;
begin
  // 기하는 TScrollBarRenderer 가 단일 출처 — 컨트롤러/그리드와 같은 모양을 보장한다.
  Result := TScrollBarRenderer.ThumbRect(BarState);
end;

procedure TScrollBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 드래그 > 호버(썸) > 일반 }
  var LState := ssNormal;
  if FDragging then
  begin
    LState := ssPressed;
  end
  else
  if FHoverThumb then
  begin
    LState := ssHover;
  end;

  var LStyle := ResolvedStyle(LState);

  { 트랙 배경 box — 미지정 시 기존 Theme('bg') 폴백 = 회귀 0. }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { 썸/트랙/화살표 — 공용 렌더러에 위임한다. 여기서 직접 칠하면 컨트롤러가 그리는
    스크롤바(scrollbar.thumb 토큰)와 모양·색이 어긋난다. }
  TScrollBarRenderer.Paint(D2D, BarState, Self, FOnMarkDraw);
end;

procedure TScrollBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 구성 요소 판정은 렌더러와 <b>같은 기하</b>를 쓴다. 썸이 아니면 무조건
    "트랙 점프"로 처리하면 그려 놓은 화살표 버튼을 눌러도 엉뚱한 위치로 튄다. }
  var LPage := FLargeChange;
  if LPage <= 0 then
  begin
    LPage := System.Math.Max(1, FPageSize);
  end;

  var LPart := TScrollBarRenderer.HitTest(BarState, AX, AY);
  FScrolling := LPart <> sbpNone;

  case LPart of
    sbpThumb:
      begin
        FDragging := True;

        if FKind = sbVertical then
        begin
          FDragStartPos := AY;
        end
        else
        begin
          FDragStartPos := AX;
        end;

        FDragStartValue := FPosition;
        Invalidate;
      end;

    sbpArrowLess:
      begin
        // 즉시 1스텝 + 누르고 있으면 자동 반복(Windows 동작)
        ArrowStep(sbpArrowLess);
        RepeatWhilePressed(sbpArrowLess);
      end;

    sbpArrowMore:
      begin
        ArrowStep(sbpArrowMore);
        RepeatWhilePressed(sbpArrowMore);
      end;

    sbpTrackBefore:
      begin
        UserScroll(scPageUp, sccTrackPage, FPosition - LPage);
      end;

    sbpTrackAfter:
      begin
        UserScroll(scPageDown, sccTrackPage, FPosition + LPage);
      end;
  end;
end;

procedure TScrollBar.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LDelta, LTrack, LThumb: Integer;
  LNewHover: Boolean;
begin
  inherited;

  if FDragging then
  begin
    LTrack := GetTrackLength;
    LThumb := GetThumbLength;

    if FKind = sbVertical then
      LDelta := AY - FDragStartPos
    else
      LDelta := AX - FDragStartPos;

    if (LTrack - LThumb) > 0 then
    begin
      UserScroll(scTrack, sccThumbDrag, FDragStartValue + MulDiv(LDelta, FMax - FMin, LTrack - LThumb));
    end;
  end
  else
  begin
    var LPart := TScrollBarRenderer.HitTest(BarState, AX, AY);

    LNewHover := LPart = sbpThumb;

    var LNewArrow := sbpNone;
    if LPart in [sbpArrowLess, sbpArrowMore] then
    begin
      LNewArrow := LPart;
    end;

    if (LNewHover <> FHoverThumb) or (LNewArrow <> FHotArrow) then
    begin
      FHoverThumb := LNewHover;
      FHotArrow := LNewArrow;
      Invalidate;
    end;
  end;
end;

procedure TScrollBar.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  CancelPointerTracking;

  inherited;
end;

procedure TScrollBar.CancelPointerTracking;
begin
  inherited;

  StopRepeat;
  HideScrollHint;

  var LAtThumb := FDragging;
  if FDragging then
  begin
    FDragging := False;
    Invalidate;
  end;

  if FScrolling then
  begin
    FScrolling := False;
    EndUserScroll(LAtThumb);
  end;
end;

procedure TScrollBar.DoExit;
begin
  { 글쇠를 누른 채 초점이 떠나면 놓은 소식(KeyUp)이 오지 않는다 }
  EndKeyScroll;

  inherited;
end;

procedure TScrollBar.EndKeyScroll;
begin
  if FKeyScrolling then
  begin
    FKeyScrolling := False;
    EndUserScroll(False);
  end;
end;

procedure TScrollBar.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited;

  EndKeyScroll;
end;

procedure TScrollBar.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  // 컨트롤 위 호버 = 확장 단계(트랙+화살표) 진입 — Windows 11 동작.
  if not FMouseOver then
  begin
    FMouseOver := True;
    Invalidate;
  end;
end;

procedure TScrollBar.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHoverThumb or FMouseOver then
  begin
    FHoverThumb := False;
    FMouseOver := False;
    Invalidate;
  end;
end;

function TScrollBar.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := True;

  if AWheelDelta > 0 then
  begin
    UserScroll(scPageUp, sccWheel, FPosition - FPageSize);
  end
  else
  begin
    UserScroll(scPageDown, sccWheel, FPosition + FPageSize);
  end;

  { 휠은 놓는 때가 따로 없다. 썸을 끄는 중이면 그것을 놓을 때 온다 }
  if not FScrolling then
  begin
    UserScroll(scEndScroll, sccProgram, FPosition);
  end;
end;

function TScrollBar.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TScrollBar.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  var LSmall := System.Math.Max(1, FSmallChange);
  var LPage := FLargeChange;
  if LPage <= 0 then
  begin
    LPage := System.Math.Max(1, FPageSize);
  end;

  case Key of
    VK_UP, VK_LEFT, VK_DOWN, VK_RIGHT, VK_PRIOR, VK_NEXT, VK_HOME, VK_END:
      FKeyScrolling := True;
  else
    Exit;
  end;

  case Key of
    VK_UP, VK_LEFT:
      UserScroll(scLineUp, sccArrow, FPosition - LSmall);
    VK_DOWN, VK_RIGHT:
      UserScroll(scLineDown, sccArrow, FPosition + LSmall);
    VK_PRIOR:
      UserScroll(scPageUp, sccTrackPage, FPosition - LPage);
    VK_NEXT:
      UserScroll(scPageDown, sccTrackPage, FPosition + LPage);
    VK_HOME:
      UserScroll(scTop, sccProgram, FMin);
    VK_END:
      UserScroll(scBottom, sccProgram, FMax);
  end;

  Key := 0;
end;

procedure TScrollBar.ThemeChanged;
begin
  Invalidate;
end;

function TScrollBar.UIARole: TUIARole;
begin
  Result := urScrollBar;
end;

function TScrollBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TScrollBar.UIAValue: string;
begin
  // Value 패턴 미지원(RangeValue 만 지원) — 무해.
  Result := '';
end;

function TScrollBar.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue];
end;

function TScrollBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TScrollBar.UIAInvoke;
begin
  // 스크롤바는 Invoke 패턴 미지원 — 무동작.
end;

function TScrollBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TScrollBar.UIAToggle;
begin
  // 스크롤바는 Toggle 패턴 미지원 — 무동작.
end;

function TScrollBar.UIAReadOnly: Boolean;
begin
  // 스크롤바는 값 설정이 가능하다 → RangeValue IsReadOnly=False.
  Result := False;
end;

procedure TScrollBar.UIASetValue(const AValue: string);
begin
  // 스크롤바는 (문자열) Value 패턴 미지원 — RangeValue 의 SetValue(Double) 로 값을 바꾼다.
end;

function TScrollBar.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TScrollBar.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TScrollBar.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TScrollBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TScrollBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TScrollBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TScrollBar.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TScrollBar.UIARange: TUIARange;
begin
  Result.Value := FPosition;
  Result.Min := FMin;
  Result.Max := FMax;
  if FPageSize > 0 then
  begin
    Result.LargeChange := FPageSize;
  end
  else
  if FMax > FMin then
  begin
    Result.LargeChange := (FMax - FMin) / 10;
  end
  else
  begin
    Result.LargeChange := 0;
  end;
  Result.SmallChange := 1;
  Result.ReadOnly := False;
end;

procedure TScrollBar.UIARangeSetValue(const AValue: Double);
begin
  // SetPosition 이 EnsureRange 로 FMin..FMax 클램프를 수행한다.
  UserScroll(scPosition, sccProgram, Round(AValue));
  UserScroll(scEndScroll, sccProgram, FPosition);
end;

function TScrollBar.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TScrollBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TProgressBar, TSlider, TScrollBar]);

end.
