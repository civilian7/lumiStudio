/// <summary>
///   Web style search input control. Shows a placeholder when inactive; a click activates editing.
/// </summary>
unit Vcl.WinXCtrls;

{ merged (tools\vclport\merge_units.py): SCSearchBox, SCSpinner, SCSwitch }


interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Types,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.WinForms,
  Vcl.StdCtrls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Direct2D,
  Vcl.Style,
  System.Lang,
  System.Log,
  Vcl.SearchHistory,
  Vcl.SearchSuggest,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color,
  System.Math,
  Winapi.D2D1,
  Vcl.Canvas,
  Vcl.ActnList,
  Vcl.AnimEngine;
{$ENDREGION}

{ ---- SCSearchBox ---- }


type
  /// <summary>Event that passes one search term.</summary>
  TSearchTextEvent = procedure(ASender: TObject; const AText: string) of object;

  /// <summary>Event that fills <paramref name="AItems"/> with candidates matching the typed prefix.</summary>
  TSearchSuggestEvent = procedure(ASender: TObject; const APrefix: string;
    AItems: TStrings) of object;

  /// <summary>Anonymous method with the same arguments as <see cref="TSearchTextEvent"/> — attached with
/// <see cref="MapEvent"/>.</summary>
  TSearchTextProc = reference to procedure(ASender: TObject; const AText: string);

  /// <summary>Anonymous method with the same arguments as <see cref="TSearchSuggestEvent"/> — attached with
/// <see cref="MapEvent"/>.</summary>
  TSearchSuggestProc = reference to procedure(ASender: TObject; const APrefix: string;
    AItems: TStrings);

  /// <summary>
  ///   Search input box. A one-line editor with autocomplete, history and expand animation.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TSearchBox = class(TCustomControl, IAccessibleControl)
  private
    FBorderLine: TBorderLineStyle;   // outline style (default blsSolid)
    FLineBefore: TBorderLineStyle;   // what BorderStyle := bsNone removed
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;
    FFillOnFocusOnly: Boolean;     // True=fill the background only when focused (default True)
    FBackColor: TColor;            // clNone=theme color
    FIconAtRight: Boolean;
    FDebounceTimer: TTimer;
    FEdit: TEdit;
    FEditing: Boolean;
    FEscClears: Boolean;
    FExpandWidth: Integer;
    FFocusTimer: TTimer;
    /// <summary>Whether the mouse is inside this control — used for the hover border.</summary>
    /// <remarks>
    ///   Warning: updated only by <c>CM_MOUSEENTER</c>/<c>CM_MOUSELEAVE</c>. There is no child always present inside
    ///   (the edit box shows only while editing, and then <c>ssFocus</c> wins), so the enter/leave the parent gets is
    ///   right as is.
    /// </remarks>
    FMouseInside: Boolean;
    FHoverClear: Boolean;
    FHoverDrop: Boolean;
    FSearchWhileComposing: Boolean;
    FSuppressChange: Boolean;   // suppresses OnTextChanged during a programmatic set by SetText
    FPlaceholder: string;
    FPlaceholderKey: string;
    FAutoComplete: Boolean;
    FHistoryId: string;
    FImmediateFirstChange: Boolean;
    { Search term last reported — if empty, the next character is the first one. }
    FDelivered: string;
    FMaxSuggestions: Integer;
    FSuggestions: TStringList;
    FSuggestView: TSuggestView;   // lazy — created only when autocomplete is actually used
    FOnActivate: TNotifyEvent;
    FOnDeactivate: TNotifyEvent;
    FOnGetSuggestions: TSearchSuggestEvent;
    FOnKeyDown: TKeyEvent;
    FOnSearch: TSearchTextEvent;
    FOnTextChanged: TSearchTextEvent;

    function  ClearBtnRect: TRect;
    /// <summary>Spot of the history drop-down button (▾) — at the right end. An empty rectangle if there is no
/// button.</summary>
    function  DropBtnRect: TRect;
    /// <summary>Only boxes that use history (HistoryId + AutoComplete) have the drop-down button.</summary>
    function  HasDropButton: Boolean;
    function  CollectSuggestions(const APrefix: string): TArray<string>;
    { Decides when to send the changed text — at once for the first character (ImmediateFirstChange), otherwise after
  ChangeDelay. }
    procedure ScheduleChange;
    function  GetChangeDelay: Integer;
    procedure SetChangeDelay(const AValue: Integer);
    procedure DoDebounceTimer(Sender: TObject);
    procedure DoEditChange(Sender: TObject);
    /// <summary>When characters change during IME composition — updates only the autocomplete candidates and
/// highlight.</summary>
    procedure DoEditCompositionChange(Sender: TObject);
    procedure DoEditExit(Sender: TObject);
    procedure DoEditKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure DoEditKeyPress(Sender: TObject; var AKey: Char);
    procedure DoFocusCheck(Sender: TObject);
    procedure DoSuggestFooter(ASender: TObject);
    procedure DoSuggestPick(ASender: TObject; const AText: string);
    function  HasText: Boolean;
    procedure HideSuggest;
    function  HistoryFooterText: string;
    procedure LayoutEdit;
    function  SuggestView: TSuggestView;
    procedure SetBorderLine(const AValue: TBorderLineStyle);
    function  GetBorderStyle: TBorderStyle;
    procedure SetBorderStyle(const AValue: TBorderStyle);
    procedure SetFillOnFocusOnly(const AValue: Boolean);
    procedure SetBackColor(const AValue: TColor);
    procedure SetIconAtRight(const AValue: Boolean);
    procedure SetEditing(AValue: Boolean);
    procedure SetSuggestions(const AValue: TStringList);
    /// <summary>From an empty box — opens the whole history, most recent first (with "clear search history" at the
/// bottom).</summary>
    procedure ShowHistory;
    procedure UpdateSuggest;
    { If there is a key, the guide text is read from the key again, so it is not written to the form file — the screen text
  would be stored and not follow the language. }
    function  IsPlaceholderKeyStored: Boolean;
    function  IsPlaceholderStored: Boolean;
  protected
    /// <summary>On tabbing in, opens edit mode and passes focus to the inner edit box.</summary>
    procedure DoEnter; override;
    { Event dispatcher: calls the method pointer version first, then the anonymous one (Vcl.ControlEvents
  convention). }
    procedure DoActivate; virtual;
    procedure DoDeactivate; virtual;
    procedure DoGetSuggestions(const APrefix: string; AItems: TStrings); virtual;
    /// <summary>Comes right away whenever the user changes a character. <c>OnTextChanged</c> comes gathered by
/// <c>ChangeDelay</c>.</summary>
    procedure TextTyped; virtual;
    procedure DoSearch(const AText: string); virtual;
    procedure DoTextChanged(const AText: string); virtual;
    { If there is text to search and a listener (OnSearch, OnSearchKeyDown), Enter is this box's job — before the
      form's default button. Enter in an empty box, or in a box that only filters as you type (OnTextChanged), goes
      to the default button. }
    function  TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
    { The up and down arrows of the inner box may move between boxes (if the suggestion list is open, that list uses
      them first) }
    function  ArrowsLeave: Boolean; override;
    procedure ApplyDensity(ADensity: TDensity); override;
    procedure Click; override;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;
    procedure ParentFontChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl — search term input (Value=search text).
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

    /// <summary>
    ///   Activates edit mode (called from F11 and so on).
    /// </summary>
    procedure Activate;
    /// <summary>If already editing, stays in the inner box — if the body took focus, editing would close and typed
/// characters would not go in.</summary>
    procedure SetFocus; override;
    /// <summary>Reads the guide text again with <c>PlaceholderKey</c> when the language changes.</summary>
    procedure ApplyLanguage; override;
    /// <summary>
    ///   Resets the search text and ends edit mode.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   Sets the search text (OnTextChanged is not raised).
    /// </summary>
    procedure SetText(const AValue: string);
    /// <summary>
    ///   Current search text
    /// </summary>
    function Text: string;

    /// <summary>
    ///   Commits the current search term — records it in history and raises <see cref="OnSearch"/>.
    ///   The Enter key does this (when not picking an item in the suggestion list).
    /// </summary>
    /// <remarks>
    ///   If <see cref="HistoryId"/> is empty, recording is skipped and only <see cref="OnSearch"/> is raised.
    ///   An empty search term does nothing.
    /// </remarks>
    procedure CommitSearch;

    /// <summary>
    ///   Whether editing
    /// </summary>
    property Editing: Boolean read FEditing;

    /// <summary>Placeholder text. The same value as <see cref="Placeholder"/>.</summary>
    /// <remarks>Warning: the edit family offers the same thing under the VCL standard name <c>TextHint</c> — if
    ///   siblings use different names, moving code trips on it. For <c>.dfm</c> compatibility only
    ///   <c>Placeholder</c> is published and this alias is code only.</remarks>
    property TextHint: string read FPlaceholder write FPlaceholder;

  published
    /// <summary>
    ///   Whether to use autocomplete (default False). When on, on every input it collects candidates from history,
    ///   <see cref="Suggestions"/> and <see cref="OnGetSuggestions"/> and shows them in a drop-down below.
    /// </summary>
    /// <remarks>
    ///   Warning: the default is False, so existing code behaves no differently.
    ///   The drop-down does not steal focus, so you can keep typing while the list is up.
    /// </remarks>
    property AutoComplete: Boolean read FAutoComplete write FAutoComplete default False;
    /// <summary>
    ///   History group Id. Search boxes using the same Id share the history
    ///   (<see cref="TSearchHistory"/>). If empty (default), history is not used.
    /// </summary>
    property HistoryId: string read FHistoryId write FHistoryId;
    /// <summary>Milliseconds to wait after the text changes before raising <c>OnTextChanged</c> (default 200). 0 raises
/// at once.</summary>
    property ChangeDelay: Integer read GetChangeDelay write SetChangeDelay default 200;
    /// <summary>
    ///   Sends the first character typed in an empty box at once without waiting (default False). Later characters
    ///   follow <see cref="ChangeDelay"/>.
    /// </summary>
    property ImmediateFirstChange: Boolean read FImmediateFirstChange write FImmediateFirstChange default False;
    /// <summary>Maximum number of candidates to show in the drop-down (default 10).</summary>
    property MaxSuggestions: Integer read FMaxSuggestions write FMaxSuggestions default 10;
    /// <summary>
    ///   Static candidate list. Filtered by prefix match together with the history (history comes first).
    /// </summary>
    property Suggestions: TStringList read FSuggestions write SetSuggestions;
    /// <summary>
    ///   ESC key behavior. If True (default), ESC empties the search text.
    ///   If False, ESC is passed to OnSearchKeyDown for the caller to handle
    ///   (for example closing an inline find bar).
    /// </summary>
    property EscClears: Boolean read FEscClears write FEscClears default True;
    /// <summary>
    ///   Expanded width in edit mode (0 means no expansion)
    /// </summary>
    property ExpandWidth: Integer read FExpandWidth write FExpandWidth default 0;
    /// <summary>
    ///   placeholder text (static). To follow language switching automatically, use PlaceholderKey.
    /// </summary>
    property Placeholder: string read FPlaceholder write FPlaceholder stored IsPlaceholderStored;
    /// <summary>
    ///   SLang key of the placeholder. When set, updates Placeholder and sets it again automatically on language
    ///   switching.
    /// </summary>
    property PlaceholderKey: string read FPlaceholderKey write FPlaceholderKey stored IsPlaceholderKeyStored;

    /// <summary>
    ///   Callback when edit mode starts
    /// </summary>
    property OnActivate: TNotifyEvent read FOnActivate write FOnActivate;
    /// <summary>
    ///   Callback when edit mode ends
    /// </summary>
    property OnDeactivate: TNotifyEvent read FOnDeactivate write FOnDeactivate;
    /// <summary>
    ///   Callback supplying dynamic candidates. Receives the current input value and fills candidates into
    ///   <c>AList</c>. Called last, after collecting from history and <see cref="Suggestions"/>, and duplicates are
    ///   removed.
    /// </summary>
    /// <remarks>
    ///   Warning: it is called on the UI thread, so it must return quickly. Cache slow work such as DB queries in
    ///   advance and only walk memory here.
    /// </remarks>
    property OnGetSuggestions: TSearchSuggestEvent read FOnGetSuggestions write FOnGetSuggestions;
    /// <summary>
    ///   Key input callback
    /// </summary>
    property OnSearchKeyDown: TKeyEvent read FOnKeyDown write FOnKeyDown;
    /// <summary>
    ///   Search commit callback (Enter). Raised by <see cref="CommitSearch"/>.
    /// </summary>
    property OnSearch: TSearchTextEvent read FOnSearch write FOnSearch;
    /// <summary>
    ///   Searches with characters still being composed by the IME too. Default True.
    /// </summary>
    /// <remarks>
    ///   Warning: turned off, search looks broken only in Korean. In English a character is committed with each key
    ///   press, but Hangul is not yet in the editor text until a syllable is committed —
    ///   typing '지도' (map), '지' is committed at the moment <c>ㄷ</c> is pressed and '도' stays uncommitted to the
    ///   end. So nothing is filtered even after typing it all.
    ///   Tested only in English, this defect never shows.
    ///   <para>For an immediate filter that narrows a list it is right to leave it on (default). For a search where
    ///   each one is expensive, such as a server query, turn it off and run only on committed characters — even
    ///   then the 200ms debounce still applies.</para>
    /// </remarks>
    property SearchWhileComposing: Boolean read FSearchWhileComposing write FSearchWhileComposing default True;
    /// <summary>Occurs whenever the search term changes.</summary>
    property OnTextChanged: TSearchTextEvent read FOnTextChanged write FOnTextChanged;
    /// <summary>
    ///   Outline style (default blsSolid). Drawn only when not editing and without a search term.
    ///   With blsSolid it renders pixel-identical to the existing solid outline (alpha 0.25).
    /// </summary>
    property BorderLine: TBorderLineStyle read FBorderLine write SetBorderLine default blsSolid;
    /// <summary>
    ///   Delphi's <c>BorderStyle</c> - whether there is an outline (<c>bsSingle</c>, <c>bsNone</c>). It is another
    ///   face of <see cref="BorderLine"/>, so only that one is written to the form file. <c>bsNone</c> becomes
    ///   <c>blsNone</c>, and <c>bsSingle</c> returns to the line there was before.
    /// </summary>
    property BorderStyle: TBorderStyle read GetBorderStyle write SetBorderStyle stored False;
    /// <summary>
    ///   If True (default), the box background is filled only while it has focus; otherwise the host background
    ///   shows through as is (only the outline). Prevents the search box alone from standing out as a rectangle of
    ///   another color when placed on something with a background color, such as a toolbar or navigation header.
    ///   If False, the background is always filled regardless of state (old behavior).
    /// </summary>
    property FillOnFocusOnly: Boolean read FFillOnFocusOnly write SetFillOnFocusOnly default True;
    /// <summary>
    ///   Box color. <c>clNone</c> (default) is the theme (<c>bg.secondary</c>). If set, the fill, input box and
    ///   outer background are all painted this color — for placing it on a header with a background color so that
    ///   it does not stand out as a box of another color even while editing (with <c>BorderLine = blsNone</c>).
    /// </summary>
    property BackColor: TColor read FBackColor write SetBackColor default clNone;
    /// <summary>
    ///   Puts the magnifier at the right end (default False = left). When there is a search term, the clear (×)
    ///   stands in that spot instead — the two do not stand side by side.
    /// </summary>
    property IconAtRight: Boolean read FIconAtRight write SetIconAtRight default False;
  end;

/// <summary>Turns a lambda into a <see cref="TSearchTextEvent"/> (<c>OnSearch</c>, <c>OnTextChanged</c>).</summary>
/// <param name="AOwner">Owner of the adapter holding the lambda — usually the search box itself. The lambda is
///   released when the owner is freed.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TSearchTextProc): TSearchTextEvent; overload;
/// <summary>Turns a lambda into a <see cref="TSearchSuggestEvent"/> (<c>OnGetSuggestions</c>).</summary>
/// <param name="AOwner">Owner of the adapter.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TSearchSuggestProc): TSearchSuggestEvent; overload;

resourcestring
  SSearchBoxAutoCompleteDebugFormat = '자동완성: 입력=''%s'' 후보=%d 정적=%d 히스토리Id=''%s''';
  SSearchBoxAutoCompleteShowFailedFormat = '자동완성 표시 실패 (%s: %s)';


{ ---- SCSpinner ---- }


type
  /// <summary>Spinner shape. All are animated with the same rotation phase (FAngle).</summary>
  TSpinnerKind = (
    sskArc,
    sskRing,
    sskDots,
    sskBars,
    sskPulse,
    sskArcGrow,
    sskDotsBounce,
    sskDotsFade,
    sskBounce,
    sskClock,
    sskWifi,
    sskRipple
  );

  /// <summary>Converts a TSpinnerKind to a lowercase string (for demos and diagnostics).</summary>
  TSpinnerKindHelper = record helper for TSpinnerKind
    /// <summary>Converts to a display string for people to read.</summary>
    function ToString: string;
  end;

  /// <summary>
  /// D2D spinner. Shown in the center of the parent form with a transparent background, and supports several shapes
  /// with <see cref="Kind"/> (rotating arc, track ring, fading dots, spoke bars, spreading pulse).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TSpinner = class(TCustomControl, IAccessibleControl)
  private
    const TIMER_ID = 1;
    const FRAME_INTERVAL = 16;
    const ARC_SWEEP = 270;
    const DEFAULT_CYCLE_MS = 1400;
    function  IsOpacityStored: Boolean;
    function  IsStrokeWidthStored: Boolean;
  private
    FAngle: Single;
    FCycleMs: Integer;
    FKind: TSpinnerKind;
    FColor: TColor;         // clNone = Theme('accent')
    FOpacity: Single;       // 0.0~1.0
    FStrokeWidth: Single;
    procedure SetStrokeWidth(AValue: Single);

    procedure DrawArcGrow(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);
    procedure DrawArcSegment(ACX, ACY, AR, AStartDeg, ASweepDeg: Single; AColor: TColor; AAlpha: Single);
    procedure DrawBars(ACX, ACY, AR: Single; AColor: TColor);
    procedure DrawBounce(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);
    procedure DrawClock(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);
    procedure DrawDots(ACX, ACY, AR: Single; AColor: TColor);
    procedure DrawDotsRow(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single; ABounce: Boolean);
    procedure DrawPulse(ACX, ACY, AR: Single; AColor: TColor);
    procedure DrawRipple(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);
    procedure DrawWifi(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);
    procedure SetKind(const AValue: TSpinnerKind);
    procedure SetOpacity(const AValue: Single);
    procedure SetSpinnerColor(const AValue: TColor);
    /// <summary>Turns the frame timer on and off according to the Visible state.</summary>
    procedure UpdateFrameTimer;
    procedure CMVisibleChanged(var AMsg: TMessage); message CM_VISIBLECHANGED;
    procedure WMNCHitTest(var AMsg: TWMNCHitTest); message WM_NCHITTEST;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  protected
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl — exposes the indeterminate progress spinner as a UIA ProgressBar (no value or pattern).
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
  public
    /// <summary>The mouse goes to the control below (same meaning as HTTRANSPARENT of WM_NCHITTEST, also on a
/// windowless ground).</summary>
    function HitTestVisible: Boolean; override;
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Shows the spinner in the center of the parent form.
    /// </summary>
    /// <param name="AParent">
    ///   Parent control to show the spinner in
    /// </param>
    /// <param name="ASize">
    ///   Spinner size (default 40)
    /// </param>
    class function Show(AParent: TWinControl; ASize: Integer = 40): TSpinner;
  published
    /// <summary>Time (milliseconds) of one animation cycle (360 degree rotation). Default 1400.</summary>
    /// <remarks>
    ///   A smaller value is faster. Too fast looks impatient and too slow looks stopped — 1000 to 1800 is fine.
    ///   0 or less is treated as 1 (to stop it turn off Visible).
    /// </remarks>
    property CycleMs: Integer read FCycleMs write FCycleMs default DEFAULT_CYCLE_MS;
    /// <summary>Spinner shape. Default sskArc (rotating arc). Repaints on change.</summary>
    property Kind: TSpinnerKind read FKind write SetKind default sskArc;
    /// <summary>
    ///   Spinner color. <c>clNone</c> (default) uses <c>Theme('accent')</c>.
    /// </summary>
    property Color: TColor read FColor write SetSpinnerColor default clNone;
    /// <summary>
    ///   Overall opacity (0.0=transparent to 1.0=opaque, default 1.0). Clamped if out of range.
    ///   Warning: for parts that already use alpha, such as ring/track, it is applied by multiplying, so the
    ///   relative density is kept.
    /// </summary>
    property Opacity: Single read FOpacity write SetOpacity stored IsOpacityStored;
    /// <summary>Line thickness of the rotating ring (px).</summary>
    property StrokeWidth: Single read FStrokeWidth write SetStrokeWidth stored IsStrokeWidthStored;
    /// <summary>Hidden is the default because it is shown only when there is something to spin for.</summary>
    property Visible default False;
  end;


{ ---- SCSwitch ---- }


type
  /// <summary>Shape of the track (the groove the thumb slides in).</summary>
  TSwitchTrackShape = (
    /// <summary>Capsule with rounded ends (default).</summary>
    stsPill,
    /// <summary>Rectangle with corners cut by <see cref="TSwitch.CornerRadius"/>.</summary>
    stsRoundRect,
    /// <summary>Square-cornered.</summary>
    stsSquare,
    /// <summary>
    ///   Thin bar — the thumb is larger than the track and straddles it.
    /// </summary>
    /// <remarks>
    ///   Warning: in this shape the thumb sticks out of the track, so no margin (<c>ThumbMargin</c>) is used and it
    ///   goes to both ends. The control height must be sized to the thumb, not the track, to avoid clipping.
    /// </remarks>
    stsSlim
  );

  /// <summary>Thumb (knob) shape.</summary>
  TSwitchThumbShape = (
    /// <summary>Circle (default).</summary>
    sthCircle,
    /// <summary>Rectangle with cut corners.</summary>
    sthRoundRect,
    /// <summary>Square-cornered.</summary>
    sthSquare,
    /// <summary>Donut with a hole in the middle. The track color shows through the hole.</summary>
    sthRing
  );

  /// <summary>on/off toggle switch. Read and write the state with <see cref="Checked"/>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TSwitch = class(TCustomControl, IAccessibleControl)
  strict private
    FAnim: TAnimHandle;
    FAnimateMs: Integer;
    FAnimated: Boolean;
    FBorderColor: TColor;
    FBorderWidth: Integer;
    FChecked: Boolean;
    FCornerRadius: Integer;
    FGlyphColor: TColor;

    /// <summary>Whether the mouse is over it. Used only for hover display.</summary>
    FHovering: Boolean;
    FThumbColor: TColor;
    FThumbGlyphOff: string;
    FThumbGlyphOn: string;
    FThumbMargin: Integer;
    FThumbShape: TSwitchThumbShape;
    FThumbSize: Integer;
    { Thumb position to draw on screen (0=off, 1=on). Kept separate from Checked so that the value does not jump but
      flows — Warning: Checked itself changes at once, so the reading side (UIA, app code) is unaffected. }
    FThumbPos: Single;
    FTrackColorOff: TColor;
    FTrackColorOn: TColor;
    FTrackGlyphOff: string;
    FTrackGlyphOn: string;
    FTrackHeight: Integer;
    FTrackShape: TSwitchTrackShape;

    FOnChange: TNotifyEvent;

    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Decides the thumb, track and icon colors in the order property → style → theme.</summary>
    procedure ResolveColors(AState: TControlStyleState; out ATrack, AThumb, AGlyph: TColor);
    /// <summary>Corner radius (device px) to fit the shape. A capsule is half the height.</summary>
    function  ShapeRadius(AShape: TSwitchTrackShape; AHeight: Integer): Integer;
    /// <summary>Draws the thumb at the current <see cref="FThumbPos"/> spot.</summary>
    procedure DrawThumb(ACX, ACY, ASize: Integer; AThumb, ATrack: TColor);
    /// <summary>If there is a name, draws that SVG icon centered at (ACX, ACY).</summary>
    procedure DrawGlyph(const AName: string; ACX, ACY, ASize: Integer; AColor: TColor);
    /// <summary>Sends the thumb to the spot Checked points to (animated or at once).</summary>
    procedure StartThumbAnim;
    procedure CMEnabledChanged(var AMsg: TMessage); message CM_ENABLEDCHANGED;
    /// <summary>Track height actually used (device px). Derived from the thumb if TrackHeight=0.</summary>
    function  EffectiveTrackHeight: Integer;
    procedure SetBorderColor(AValue: TColor);
    procedure SetBorderWidth(AValue: Integer);
    procedure SetChecked(const AValue: Boolean);
    procedure SetCornerRadius(AValue: Integer);
    procedure SetGlyphColor(AValue: TColor);
    procedure SetThumbColor(AValue: TColor);
    procedure SetThumbGlyphOff(const AValue: string);
    procedure SetThumbGlyphOn(const AValue: string);
    procedure SetThumbMargin(AValue: Integer);
    procedure SetThumbShape(AValue: TSwitchThumbShape);
    procedure SetThumbSize(AValue: Integer);
    procedure SetTrackColorOff(AValue: TColor);
    procedure SetTrackColorOn(AValue: TColor);
    procedure SetTrackGlyphOff(const AValue: string);
    procedure SetTrackGlyphOn(const AValue: string);
    procedure SetTrackHeight(AValue: Integer);
    procedure SetTrackShape(AValue: TSwitchTrackShape);
  protected
    /// <summary>
    ///   Moves the action's values into the display of this control.
    /// </summary>
    /// <param name="Sender">Changed action.</param>
    /// <param name="CheckDefaults">Whether to overwrite only when the value is the default.</param>
    /// <remarks>
    ///   Warning: <c>TControl.ActionChange</c> writes to <c>Self.Caption</c>, but this control draws from its own
    ///   field — without overriding, the caption does not follow.
    /// </remarks>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    procedure Click; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl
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
    /// <summary>Standard action to link. It runs when pressed and the visibility follows the action.</summary>
    property Action;
    /// <summary>on/off state of the switch. <see cref="OnChange"/> is raised on change.</summary>
    property Checked: Boolean read FChecked write SetChecked default False;

    /// <summary>
    ///   Thumb (knob) diameter (96 DPI logical px, default 14). The track height and default width derive from it.
    /// </summary>
    property ThumbSize: Integer read FThumbSize write SetThumbSize default 14;
    /// <summary>
    ///   Margin between the thumb and the track edge (96 DPI logical px, default 2).
    /// </summary>
    property ThumbMargin: Integer read FThumbMargin write SetThumbMargin default 2;
    /// <summary>
    ///   Track height (96 DPI logical px). If 0 (default), <c>ThumbSize + ThumbMargin*2</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: with <c>stsSlim</c>, 0 makes it 1/3 of the thumb diameter — the point of that shape is a thin bar,
    ///   so using the same height as other shapes would not be slim.
    /// </remarks>
    property TrackHeight: Integer read FTrackHeight write SetTrackHeight default 0;

    { ---- shape ---- }

    /// <summary>Track shape.</summary>
    property TrackShape: TSwitchTrackShape read FTrackShape write SetTrackShape default stsPill;
    /// <summary>Thumb shape.</summary>
    property ThumbShape: TSwitchThumbShape read FThumbShape write SetThumbShape default sthCircle;
    /// <summary>
    ///   Corner radius of <c>stsRoundRect</c> and <c>sthRoundRect</c> (96 DPI logical px). Default 4.
    /// </summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 4;

    { ---- Icons ---- }

    /// <summary>
    ///   Name of the icon to draw on the thumb when on (<c>SvgIcons</c> registry). None if empty.
    /// </summary>
    /// <remarks>
    ///   Warning: a name that does not exist silently becomes a blank spot — no error or warning appears.
    ///   Check the existing names with <c>SvgIcons.Names</c> before using.
    /// </remarks>
    property ThumbGlyphOn: string read FThumbGlyphOn write SetThumbGlyphOn;
    /// <summary>Name of the icon to draw on the thumb when off. None if empty.</summary>
    property ThumbGlyphOff: string read FThumbGlyphOff write SetThumbGlyphOff;
    /// <summary>
    ///   Name of the icon to draw on the side of the track opposite the thumb when on. None if empty.
    /// </summary>
    /// <remarks>
    ///   It is placed on the side the thumb does not cover, so it tells what the current state is without text.
    /// </remarks>
    property TrackGlyphOn: string read FTrackGlyphOn write SetTrackGlyphOn;
    /// <summary>Name of the icon to draw on the side of the track opposite the thumb when off. None if empty.</summary>
    property TrackGlyphOff: string read FTrackGlyphOff write SetTrackGlyphOff;

    { ---- colors ---- }

    /// <summary>Track color when on. <c>clNone</c> (default) is the theme's accent color.</summary>
    property TrackColorOn: TColor read FTrackColorOn write SetTrackColorOn default clNone;
    /// <summary>Track color when off. <c>clNone</c> (default) follows the theme.</summary>
    property TrackColorOff: TColor read FTrackColorOff write SetTrackColorOff default clNone;
    /// <summary>Thumb color. <c>clNone</c> (default) follows the theme.</summary>
    property ThumbColor: TColor read FThumbColor write SetThumbColor default clNone;
    /// <summary>
    ///   Icon color. <c>clNone</c> (default) is decided automatically by the ground it lies on.
    /// </summary>
    /// <remarks>
    ///   Warning: an icon on the thumb is drawn in the track color and an icon in the track in the thumb color —
    ///   only then does contrast with the ground remain both on and off. Fixed to one color, it disappears on one
    ///   side.
    /// </remarks>
    property GlyphColor: TColor read FGlyphColor write SetGlyphColor default clNone;
    /// <summary>Track border color. <c>clNone</c> (default) draws no border.</summary>
    property BorderColor: TColor read FBorderColor write SetBorderColor default clNone;
    /// <summary>Track border thickness (96 DPI logical px). Default 1.</summary>
    property BorderWidth: Integer read FBorderWidth write SetBorderWidth default 1;

    { ---- animation ---- }

    /// <summary>Whether the thumb slides. Default True.</summary>
    /// <remarks>
    ///   Warning: <see cref="Checked"/> itself changes at once — only the spot drawn on screen follows.
    ///   So the reading side (UIA, app code, <see cref="OnChange"/>) is unrelated to this setting.
    ///   In the designer it always moves at once.
    /// </remarks>
    property Animated: Boolean read FAnimated write FAnimated default True;
    /// <summary>Time (ms) the thumb takes to reach the other side. Default 140.</summary>
    property AnimateMs: Integer read FAnimateMs write FAnimateMs default 140;

    /// <summary>Occurs when on/off changes. It also comes when changed by code.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    /// <summary>Warning: the default is True: this control is something laid on a background, not a
    ///   background. Keeping the ancestor's default (False) would leave a differently colored square only where
    ///   this control is whenever the parent paints with a token other than <c>Theme('bg')</c>.</summary>
    property Transparent default True;
    /// <summary>It is a pressable control, so the hand cursor is the default.</summary>
    property Cursor default crHandPoint;
  end;


implementation

{$REGION 'uses'}
uses
  Vcl.Forms,             { UsesKeyEntry }
  Vcl.ControlEvents,
  { MapEventCheckOwner }
  Vcl.UIAutomation,
  Vcl.AnimTypes;
{$ENDREGION}

{ ---- SCSearchBox ---- }
   { UIA_ValueValuePropertyId }
{$ENDREGION}

type
  TControlAccess = class(TControl);

  { 람다 하나를 쥐고 검색 상자의 이벤트로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TSearchEventAdapter = class(TComponent)
  public
    TextProc: TSearchTextProc;
    SuggestProc: TSearchSuggestProc;
    procedure Text(ASender: TObject; const AText: string);
    procedure Suggest(ASender: TObject; const APrefix: string; AItems: TStrings);
  end;

{ 주의: 부르는 동안 지역 변수로 붙잡는다 — 람다가 주인을 해제해 어댑터가 함께 사라져도 도는 클로저는 산다. }

procedure TSearchEventAdapter.Text(ASender: TObject; const AText: string);
begin
  var LProc := TextProc;
  LProc(ASender, AText);
end;

procedure TSearchEventAdapter.Suggest(ASender: TObject; const APrefix: string; AItems: TStrings);
begin
  var LProc := SuggestProc;
  LProc(ASender, APrefix, AItems);
end;

function MapEvent(AOwner: TComponent; const AProc: TSearchTextProc): TSearchTextEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TSearchEventAdapter.Create(AOwner);
    LAdapter.TextProc := AProc;
    Result := LAdapter.Text;
  end;
end;

function MapEvent(AOwner: TComponent; const AProc: TSearchSuggestProc): TSearchSuggestEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TSearchEventAdapter.Create(AOwner);
    LAdapter.SuggestProc := AProc;
    Result := LAdapter.Suggest;
  end;
end;

const
  { 생성자가 세우는 안내 글 키 — stored 판정도 이것과 견준다. }
  CDefaultPlaceholderKey = 'nav.filter_hint';
  CPAD_RIGHT = 6;   // 아이콘·지우기 버튼 때문에 생긴 비대칭 — 밀도와 무관, 그대로 유지
  CICON_SIZE = 16;
  CICON_GAP = 4;
  CCLEAR_SIZE = 16;
  CCLEAR_PAD = 6;
  // 히스토리 펼침 단추(▾) — 지우기 단추와 같은 크기·간격.
  CDROP_SIZE = 16;

  { hover 전환용 부분 ID — ChangeHotPart/PartHoverAlpha 참조. }
  CPartClear = 0;
  CPartDrop = 1;

{$REGION 'TSearchBox'}
procedure TSearchBox.DoActivate;
begin
  if Assigned(FOnActivate) then
  begin
    FOnActivate(Self);
  end;
end;

procedure TSearchBox.DoDeactivate;
begin
  if Assigned(FOnDeactivate) then
  begin
    FOnDeactivate(Self);
  end;
end;

procedure TSearchBox.DoGetSuggestions(const APrefix: string; AItems: TStrings);
begin
  if Assigned(FOnGetSuggestions) then
  begin
    FOnGetSuggestions(Self, APrefix, AItems);
  end;
end;

procedure TSearchBox.DoSearch(const AText: string);
begin
  if Assigned(FOnSearch) then
  begin
    FOnSearch(Self, AText);
  end;
end;

procedure TSearchBox.DoTextChanged(const AText: string);
begin
  FDelivered := AText;
  { 주의: 내부 TEdit 가 아니라 <b>이 컨트롤</b>이 UIA 값을 보고하므로 여기서 알린다.
    SetText 는 프로그램 설정 경로라 타이핑을 놓친다.
    주의: 디바운스 뒤에 불리는 것이 오히려 알맞다 — 글자마다 보내면 시끄럽다. }
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, AText);
  FUIAValueLast := AText;

  if Assigned(FOnTextChanged) then
  begin
    FOnTextChanged(Self, AText);
  end;
end;

function TSearchBox.IsPlaceholderKeyStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FPlaceholderKey = CDefaultPlaceholderKey);
end;

function TSearchBox.IsPlaceholderStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FPlaceholderKey <> '');
end;

constructor TSearchBox.Create(AOwner: TComponent);
begin
  inherited;
  { 내부 FEdit 이 TAB 순회에 포함되도록(WS_EX_CONTROLPARENT) }
  ControlStyle := ControlStyle + [csAcceptsControls];
  { 주의: <b>본체가 탭을 받아야 키보드로 글자를 넣을 수 있다.</b> 내부 편집칸은 편집 모드에
    들어가야 Visible 이 되는데(SetEditing), <b>Visible=False 인 자식은 VCL 탭 순회에 들어가지
    않는다</b>. 본체가 탭을 받아 DoEnter 에서 편집을 여는 것이 키보드의 유일한 진입로다. }
  TabStop := True;
  FEditing := False;
  FBorderLine := blsSolid;
  FLineBefore := blsSolid;
  FFillOnFocusOnly := True;
  FBackColor := clNone;
  FEscClears := True;
  FHoverClear := False;
  FAutoComplete := False;   // 기본 꺼짐 — 기존 코드의 동작을 바꾸지 않는다
  FMaxSuggestions := 10;
  FSuggestions := TStringList.Create;
  FPlaceholderKey := CDefaultPlaceholderKey;
  FPlaceholder := SLangDef(FPlaceholderKey, '검색...');
  Height := ControlHeightFor(csMedium, ControlPPI);
  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 폭이 0 이면 폼에서 보이지 않는다. }
  Width := 200;

  FEdit := TEdit.Create(Self);
  FEdit.Parent := Self;
  // TEdit 의 Standalone 모드 OFF — Standalone=True 시 자체 외곽선을 그리며
  // 포커스 시 강조색 테두리(파란색)가 표시됨. Vcl.WinXCtrls 가 자체 둥근 외곽선
  // 책임지므로 내부 FEdit 는 테두리 없이. (D2D 컨트롤은 BorderStyle/Ctl3D 무의미)
  FEdit.Standalone := False;
  FEdit.StyleElements := [];
  // Vcl.WinXCtrls 는 자체 지우기(X) 버튼을 제공하므로 내부 FEdit 의 기본 Clear 버튼은 끈다(중복 X 방지)
  FEdit.ShowClearButton := False;
  FEdit.Font.Assign(Font);
  FEdit.SyncBaseFontSize;   // 부모가 대입한 폰트를 FEdit 의 기준값으로 재씨앗(밀도 오인 방지)
  FEdit.Visible := False;
  FEdit.OnChange := DoEditChange;
  { 주의: 조합 중에도 후보·강조를 갱신한다 — OnChange 는 한글 한 음절이 확정돼야 오므로
    그것만 보면 강조가 한 글자씩 늦는다("맑으" 를 치는 동안 "맑" 까지만 강조됨). }
  FEdit.OnCompositionChange := DoEditCompositionChange;
  FEdit.OnExit := DoEditExit;
  FEdit.OnKeyDown := DoEditKeyDown;
  FEdit.OnKeyPress := DoEditKeyPress;

  FDebounceTimer := TTimer.Create(Self);
  FSearchWhileComposing := True;
  FDebounceTimer.Interval := 200;
  FDebounceTimer.Enabled := False;
  FDebounceTimer.OnTimer := DoDebounceTimer;

  FFocusTimer := TTimer.Create(Self);
  FFocusTimer.Interval := 150;
  FFocusTimer.Enabled := False;
  FFocusTimer.OnTimer := DoFocusCheck;

  ThemeChanged;
end;

destructor TSearchBox.Destroy;
begin
  { 두 타이머 모두 비활성화 — 소멸 직전 큐에 들어간 debounce 콜백이
    teardown 이후 부모를 캡처한 FOnTextChanged 를 호출하는 것을 방지. }
  FFocusTimer.Enabled := False;
  FDebounceTimer.Enabled := False;

  { 제안 팝업은 톱레벨 창이라 Owner=Self 여도 우리보다 먼저 사라지지 않는다.
    남아 있으면 소멸된 검색 상자를 앵커로 잡은 창이 화면에 뜬 채로 남는다. }
  FreeAndNil(FSuggestView);
  FreeAndNil(FSuggestions);

  inherited;
end;

procedure TSearchBox.SetFocus;
begin
  if FEditing and FEdit.CanFocus then
  begin
    FEdit.SetFocus;
  end
  else
  begin
    inherited;
  end;
end;

procedure TSearchBox.Activate;
begin
  if not FEditing then
    SetEditing(True)
  else
  if FEdit.CanFocus then
    FEdit.SetFocus;
end;

procedure TSearchBox.ApplyDensity(ADensity: TDensity);
begin
  inherited;

  var LSize := DensityToSize(ADensity);
  Height := ControlHeightFor(LSize, ControlPPI);

  { 주의: 현재 크기가 라이브러리가 정한 값과 다르면 개발자가 손댄 것이다. 비켜준다. }
  if Font.Size <> BaseFontSize then
  begin
    Exit;
  end;

  { compact 는 caption(12px=9pt), 나머지는 body(14px=10pt). 되돌릴 수도 있어야 하므로
    normal/relaxed 에서도 대입한다 — 기준값을 같이 갱신하므로 불변식은 유지된다. }
  var LScale := tsBody;
  if LSize = csSmall then
  begin
    LScale := tsCaption;
  end;

  { 토큰은 px, VCL Font.Size 는 pt. 96DPI 기준으로 환산한다(DPI 스케일은 VCL 몫). }
  { 주의: 줌만 곱한다 — pt→px 는 캔버스가 PPI 로 하므로 DPI 를 여기서 또 곱하면 두 배다.
    이 곱을 빠뜨리면 ApplyDensity 가 줌으로 커진 글꼴을 <b>원래 크기로 되돌린다</b>. }
  var LPt := Round(MulDiv(TypeScaleSize(LScale, 96), 72, 96) * ZoomFactor);
  if Font.Size <> LPt then
  begin
    GiveFontSize(LPt);
    AdoptFontSizeAsDefault;
  end;
end;

procedure TSearchBox.ApplyLanguage;
begin
  inherited;
  if FPlaceholderKey <> '' then
  begin
    FPlaceholder := SLangDef(FPlaceholderKey, '검색...');
    Invalidate;
  end;
end;

procedure TSearchBox.Clear;
begin
  HideSuggest;
  FSuppressChange := True;
  try
    FEdit.Text := '';
  finally
    FSuppressChange := False;
  end;
  SetEditing(False);
end;

function TSearchBox.CollectSuggestions(const APrefix: string): TArray<string>;
var
  LSeen: TStringList;
  LDynamic: TStringList;
begin
  Result := nil;

  var LPrefix := APrefix.Trim;
  var LLower := LPrefix.ToLower;

  // 중복 제거용 — 히스토리 > 정적 목록 > 동적 콜백 순으로 우선한다.
  LSeen := TStringList.Create;
  try
    LSeen.CaseSensitive := False;
    LSeen.Sorted := True;
    LSeen.Duplicates := dupIgnore;

    { 1) 히스토리 — 최근 사용 순이라 가장 먼저 보여 준다. }
    if FHistoryId <> '' then
    begin
      for var LText in TSearchHistory.Instance.Match(FHistoryId, LPrefix, FMaxSuggestions) do
      begin
        if LSeen.IndexOf(LText) < 0 then
        begin
          LSeen.Add(LText);
          Result := Result + [LText];
        end;
      end;
    end;

    { 2) 정적 후보 목록. }
    for var LText in FSuggestions do
    begin
      if Length(Result) >= FMaxSuggestions then
      begin
        Break;
      end;

      // 입력값과 완전히 같은 항목은 제안할 이유가 없다.
      if (LLower <> '') and (not LText.ToLower.StartsWith(LLower) or SameText(LText, LPrefix)) then
      begin
        Continue;
      end;

      if LSeen.IndexOf(LText) < 0 then
      begin
        LSeen.Add(LText);
        Result := Result + [LText];
      end;
    end;

    { 3) 동적 콜백 — 호출측이 현재 입력값을 보고 채운다. }
    if Assigned(FOnGetSuggestions) then
    begin
      LDynamic := TStringList.Create;
      try
        DoGetSuggestions(LPrefix, LDynamic);

        for var LText in LDynamic do
        begin
          if Length(Result) >= FMaxSuggestions then
          begin
            Break;
          end;

          // 동적 후보는 호출측이 이미 걸렀다고 보고 접두어 검사를 하지 않는다
          // (퍼지 매칭·동의어 등 다른 규칙을 쓸 수 있어야 한다).
          if (LText <> '') and (LSeen.IndexOf(LText) < 0) then
          begin
            LSeen.Add(LText);
            Result := Result + [LText];
          end;
        end;
      finally
        LDynamic.Free;
      end;
    end;
  finally
    LSeen.Free;
  end;
end;

procedure TSearchBox.CommitSearch;
begin
  var LText := FEdit.Text.Trim;
  if LText = '' then
  begin
    Exit;
  end;

  HideSuggest;

  if FHistoryId <> '' then
  begin
    TSearchHistory.Instance.Add(FHistoryId, LText);
  end;

  DoSearch(LText);
end;

function TSearchBox.ClearBtnRect: TRect;
begin
  { DPI 스케일 — 96DPI 논리값을 현재 DPI 로 변환 }
  var LClearSize := MulDiv(CCLEAR_SIZE, CurrentPPI, 96);
  var LRight := Width - MulDiv(CPAD_RIGHT, CurrentPPI, 96);
  // 펼침 단추가 있으면 그 왼쪽 — 지우기(×)는 글에 붙고, 펼치기(▾)는 늘 끝에 있다.
  if HasDropButton then
  begin
    LRight := DropBtnRect.Left - MulDiv(CCLEAR_PAD, CurrentPPI, 96);
  end;

  var LY := (Height - LClearSize) div 2;
  Result := Rect(LRight - LClearSize, LY, LRight, LY + LClearSize);
end;

function TSearchBox.DropBtnRect: TRect;
begin
  Result := TRect.Empty;
  if not HasDropButton then
  begin
    Exit;
  end;

  var LSize := MulDiv(CDROP_SIZE, CurrentPPI, 96);
  var LPadRight := MulDiv(CPAD_RIGHT, CurrentPPI, 96);
  var LY := (Height - LSize) div 2;
  Result := Rect(Width - LPadRight - LSize, LY, Width - LPadRight, LY + LSize);
end;

function TSearchBox.HasDropButton: Boolean;
begin
  Result := FAutoComplete and (FHistoryId <> '');
end;

procedure TSearchBox.Click;
begin
  inherited;
end;

procedure TSearchBox.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  if not FMouseInside then
  begin
    FMouseInside := True;
    Invalidate;
  end;
end;

procedure TSearchBox.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHoverClear or FHoverDrop then
  begin
    FHoverClear := False;
    FHoverDrop := False;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;

  if FMouseInside then
  begin
    FMouseInside := False;
    Invalidate;
  end;
end;

procedure TSearchBox.DoDebounceTimer(Sender: TObject);
begin
  FDebounceTimer.Enabled := False;

  { 주의: 조합 중인 글자를 <b>포함해</b> 넘긴다. 조합이 없으면 Text 와 같은 값이므로
    영어 입력에는 아무 변화가 없다 — 달라지는 것은 한글·일본어·중국어뿐이다. }
  if FSearchWhileComposing then
  begin
    DoTextChanged(FEdit.TextWithComposition);
    Exit;
  end;

  DoTextChanged(FEdit.Text);
end;

procedure TSearchBox.DoEditChange(Sender: TObject);
begin
  { (x) 버튼 공간 확보/해제 }
  LayoutEdit;
  Invalidate;

  if FSuppressChange then
  begin
    Exit;   // SetText 로 프로그램적 설정 — OnTextChanged 발생 안 함(계약)
  end;

  TextTyped;

  { 자동완성은 디바운스하지 않는다 — 목록이 200ms 늦게 뜨면 타이핑을 따라오지 못한 것처럼
    보인다. 후보 수집은 메모리 연산이라 매 입력마다 해도 부담이 없다. }
  UpdateSuggest;

  ScheduleChange;
end;

procedure TSearchBox.TextTyped;
begin
end;

procedure TSearchBox.ScheduleChange;
begin
  FDebounceTimer.Enabled := False;
  var LText := if FSearchWhileComposing then FEdit.TextWithComposition else FEdit.Text;
  if (FDebounceTimer.Interval = 0) or (FImmediateFirstChange and (FDelivered = '') and (LText <> '')) then
  begin
    DoDebounceTimer(nil);
    Exit;
  end;

  FDebounceTimer.Enabled := True;
end;

function TSearchBox.GetChangeDelay: Integer;
begin
  Result := FDebounceTimer.Interval;
end;

procedure TSearchBox.SetChangeDelay(const AValue: Integer);
begin
  { 주의: TTimer.Interval 0 은 타이머를 멈춘다 — 0 은 ScheduleChange 가 「바로」로 읽는다. }
  FDebounceTimer.Interval := Max(AValue, 0);
end;

procedure TSearchBox.DoEditCompositionChange(Sender: TObject);
begin
  if FSuppressChange then
  begin
    Exit;
  end;

  UpdateSuggest;
  Invalidate;

  { 주의: 조합 중에도 검색을 돌린다. 「미확정 글자로 검색하면 안 된다」는 규칙은
    <b>영어 기준</b>이다 — 한글은 한 음절이 통째로 미확정이라 막으면
    그동안 아무 일도 일어나지 않는다. 디바운스가 있으니 비용도 같다. }
  if not FSearchWhileComposing then
  begin
    Exit;
  end;

  ScheduleChange;
end;

function TSearchBox.SuggestView: TSuggestView;
begin
  if not Assigned(FSuggestView) then
  begin
    FSuggestView := TSuggestView.Create(Self);
    FSuggestView.OnPick := DoSuggestPick;
    FSuggestView.OnFooter := DoSuggestFooter;
  end;

  Result := FSuggestView;
end;

procedure TSearchBox.UpdateSuggest;
begin
  if not FAutoComplete then
  begin
    HideSuggest;
    Exit;
  end;

  { 주의: Text 가 아니라 조합 중 글자까지 포함한 값을 본다 — 화면에 보이는 그대로 강조해야 한다. }
  var LText := FEdit.TextWithComposition;
  if LText.Trim = '' then
  begin
    // 빈 입력에서 전체 히스토리를 쏟아 내지 않는다 — 목록이 화면을 덮어 방해가 된다.
    HideSuggest;
    Exit;
  end;

  { 주의: 여기서 난 예외는 반드시 잡아 로그로 남긴다.
    이 경로는 OnChange 안에서 도는데, 그 OnChange 가 UIA SetValue 로 촉발되면 예외가
    COM 경계(Vcl.UIAProvider)에서 조용히 흡수된다 — 드롭다운이 안 뜨는데 아무 데도 기록이
    남지 않아 원인을 찾을 수 없다. 자동완성 실패로 타이핑을 막아서도 안 되므로 삼키되,
    로그는 남긴다. }
  try
    var LItems := CollectSuggestions(LText);
    TLog.Instance.Debug(SRes(@SSearchBoxAutoCompleteDebugFormat, [LText, Length(LItems), FSuggestions.Count, FHistoryId]), 'SearchBox');

    if Length(LItems) = 0 then
    begin
      HideSuggest;
      Exit;
    end;

    var LView := SuggestView;
    LView.FooterText := HistoryFooterText;
    LView.SetItems(LItems);
    LView.MatchText := LText.Trim;   // 입력한 부분을 항목에서 강조
    LView.ShowBelow(Self);
  except
    on E: Exception do
    begin
      TLog.Instance.Error(SRes(@SSearchBoxAutoCompleteShowFailedFormat, [E.ClassName, E.Message]), 'SearchBox');
      HideSuggest;
    end;
  end;
end;

// 히스토리를 쓰고 기록이 있으면 「검색 기록 지우기」 줄의 글, 아니면 빈 값(줄 없음).
function TSearchBox.HistoryFooterText: string;
begin
  Result := '';
  if (FHistoryId <> '') and (Length(TSearchHistory.Instance.Items(FHistoryId)) > 0) then
  begin
    Result := SLangDef('searchbox.history.clear', '검색 기록 지우기');
  end;
end;

procedure TSearchBox.ShowHistory;
begin
  if not FAutoComplete or (FHistoryId = '') then
  begin
    Exit;
  end;

  var LItems := TSearchHistory.Instance.Match(FHistoryId, '', FMaxSuggestions);
  if Length(LItems) = 0 then
  begin
    HideSuggest;
    Exit;
  end;

  var LView := SuggestView;
  LView.FooterText := HistoryFooterText;
  LView.SetItems(LItems);
  LView.MatchText := '';
  LView.ShowBelow(Self);
end;

procedure TSearchBox.DoSuggestFooter(ASender: TObject);
begin
  TSearchHistory.Instance.Clear(FHistoryId);
  HideSuggest;
end;

procedure TSearchBox.DoEditExit(Sender: TObject);
begin
  HideSuggest;
  SetEditing(False);
end;

procedure TSearchBox.DoSuggestPick(ASender: TObject; const AText: string);
begin
  // 제안을 고르면 그 값으로 채우고 곧바로 확정한다 — 한 번 더 Enter 를 치게 하지 않는다.
  SetText(AText);
  CommitSearch;

  // SetText 는 계약상 OnTextChanged 를 발생시키지 않으므로, 고른 값이 검색에 반영되도록
  // 여기서 한 번 알린다(호출측은 보통 OnTextChanged 로 필터링한다).
  DoTextChanged(AText);
end;

procedure TSearchBox.HideSuggest;
begin
  if Assigned(FSuggestView) then
  begin
    FSuggestView.HidePopup;
  end;
end;

function TSearchBox.ArrowsLeave: Boolean;
begin
  Result := True;
end;

function TSearchBox.TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  { 켜진 폼에서는 Esc 가 취소 단추보다 먼저 제안 목록을 닫거나 글자를 지운다. 명령을 막은 글은 지우지 않고 되돌린다(폼) }
  if (AKey = VK_ESCAPE) and (AFrom = FEdit) and (AFrom <> Vcl.Base.Controls.RefusedField) and
    Vcl.Forms.UsesKeyEntry(Self) then
  begin
    Result := (Assigned(FSuggestView) and FSuggestView.Visible) or (FEscClears and (FEdit.TextWithComposition <> ''));
    if Result then
    begin
      var LKey := AKey;
      DoEditKeyDown(FEdit, LKey, AShift);
    end;

    Exit;
  end;

  if (AKey <> VK_RETURN) or (AFrom <> FEdit) then
  begin
    Exit(False);
  end;

  Result := (Assigned(FSuggestView) and FSuggestView.Visible) or
    ((FEdit.Text.Trim <> '') and (Assigned(FOnSearch) or Assigned(FOnKeyDown)));
  if Result then
  begin
    var LKey := AKey;
    DoEditKeyDown(FEdit, LKey, AShift);
  end;
end;

procedure TSearchBox.DoEditKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  // 주의: 제안 팝업이 먼저 키를 본다. 팝업은 포커스가 없어 키를 직접 받지 못하므로
  //   여기서 위임한다. 위/아래·Enter(선택 있을 때)·ESC 만 소비하고 나머지는 흘려보낸다.
  if FAutoComplete and Assigned(FSuggestView) and FSuggestView.Visible then
  begin
    if FSuggestView.HandleKey(AKey) then
    begin
      Exit;
    end;
  end;

  // ↓ — 빈 칸이면 히스토리를 펼친다(치기 전에도 지난 검색어를 고를 수 있게). 칸에 글이 있으면 흘려보낸다.
  if (AKey = VK_DOWN) and FAutoComplete and (FHistoryId <> '') and (FEdit.TextWithComposition.Trim = '') and
    not (Assigned(FSuggestView) and FSuggestView.Visible) and
    (Length(TSearchHistory.Instance.Items(FHistoryId)) > 0) then
  begin
    ShowHistory;
    AKey := 0;
    Exit;
  end;

  // Enter — 제안에서 고르는 중이 아니면 현재 입력값을 확정한다.
  if AKey = VK_RETURN then
  begin
    CommitSearch;
    // 키를 소비하지는 않는다. 기존 코드가 OnSearchKeyDown 으로 Enter 를 처리하고 있을 수 있어
    // 여기서 막으면 회귀가 된다(확정과 기존 처리는 양립한다).
  end;

  // EscClears(기본 True): ESC 시 텍스트를 비운다. False 면 ESC 를 호출부
  // (OnSearchKeyDown)로 넘겨 직접 처리하게 한다(인라인 찾기 바의 닫기 등).
  if (AKey = VK_ESCAPE) and FEscClears then
  begin
    FDebounceTimer.Enabled := False;
    Clear;
    DoTextChanged('');
    AKey := 0;
    Exit;
  end;

  if Assigned(FOnKeyDown) then
    FOnKeyDown(Sender, AKey, AShift);
end;

procedure TSearchBox.DoEditKeyPress(Sender: TObject; var AKey: Char);
begin
  { ESC/Enter Beep 방지 }
  if CharInSet(AKey, [#13, #27]) then
    AKey := #0;
end;

procedure TSearchBox.SetSuggestions(const AValue: TStringList);
begin
  FSuggestions.Assign(AValue);
end;

procedure TSearchBox.DoFocusCheck(Sender: TObject);
begin
  if FEditing and FEdit.HandleAllocated and (GetFocus <> FEdit.Handle) then
    SetEditing(False);
end;

function TSearchBox.HasText: Boolean;
begin
  Result := FEdit.Text <> '';
end;

procedure TSearchBox.LayoutEdit;
begin
  { DPI 스케일 — 96DPI 논리값을 현재 DPI 로 변환. 좌측 여백은 밀도를 따른다
    (ControlPadding 은 이미 device px 를 반환하므로 다시 스케일하지 않는다). }
  var LPadLeft := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);
  var LIconSize := MulDiv(CICON_SIZE, CurrentPPI, 96);
  var LIconGap := MulDiv(CICON_GAP, CurrentPPI, 96);
  var LPadRight := MulDiv(CPAD_RIGHT, CurrentPPI, 96);
  var LClearSize := MulDiv(CCLEAR_SIZE, CurrentPPI, 96);
  var LClearPad := MulDiv(CCLEAR_PAD, CurrentPPI, 96);

  var LEditLeft := LPadLeft + LIconSize + LIconGap;
  var LEditRight := Width - LPadRight;
  // 돋보기가 오른쪽이면 그 자리(검색어가 있으면 ×)를 늘 비워 둔다 — 글을 칠 때 편집칸 폭이 바뀌지 않는다.
  if FIconAtRight then
  begin
    LEditLeft := LPadLeft;
    LEditRight := LEditRight - Max(LIconSize, LClearSize) - LClearPad;
  end;
  // 주의: 편집칸이 단추 자리를 덮으면 그 자리의 클릭이 편집칸으로 가서 단추가 눌리지 않는다.
  if HasDropButton then
    LEditRight := LEditRight - MulDiv(CDROP_SIZE, CurrentPPI, 96) - LClearPad;
  if HasText and not FIconAtRight then
    LEditRight := LEditRight - LClearSize - LClearPad;

  { TEdit의 실제 높이 (폰트 기준) }
  var LEditH := Abs(FEdit.Font.Height) + MulDiv(4, CurrentPPI, 96);
  if LEditH < MulDiv(16, CurrentPPI, 96) then
    LEditH := MulDiv(16, CurrentPPI, 96);

  var LEditTop := (Height - LEditH) div 2;
  FEdit.SetBounds(LEditLeft, LEditTop, LEditRight - LEditLeft, LEditH);

  { D2D TEdit 는 자체 레이아웃 — 편집 영역 재계산만 요청 }
  FEdit.UpdateEditRect;
end;

procedure TSearchBox.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
    Exit;

  { (x) 버튼 클릭 }
  if HasText and PtInRect(ClearBtnRect, Point(AX, AY)) then
  begin
    Clear;
    DoTextChanged('');
    Exit;
  end;

  { ▾ 단추 — 히스토리를 펼치고 접는다. 글이 있어도 전체 히스토리를 보인다. }
  if HasDropButton and PtInRect(DropBtnRect, Point(AX, AY)) then
  begin
    if Assigned(FSuggestView) and FSuggestView.Visible then
    begin
      HideSuggest;
      Exit;
    end;

    // 편집을 먼저 연다 — 목록이 떠 있는 동안 ↑↓·Enter 가 편집칸으로 와야 고를 수 있다.
    if not FEditing then
      SetEditing(True);
    ShowHistory;
    Exit;
  end;

  { 편집 모드 활성화 }
  if not FEditing then
    SetEditing(True);

  // 빈 칸을 누르면 지난 검색어를 보인다(브라우저 주소창처럼).
  if not HasText then
    ShowHistory;
end;

procedure TSearchBox.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  var LNewHover := HasText and PtInRect(ClearBtnRect, Point(AX, AY));
  var LNewDrop := HasDropButton and PtInRect(DropBtnRect, Point(AX, AY));
  if (LNewHover <> FHoverClear) or (LNewDrop <> FHoverDrop) then
  begin
    FHoverClear := LNewHover;
    FHoverDrop := LNewDrop;

    if FHoverClear then
    begin
      Cursor := crArrow;
      ChangeHotPart(CPartClear);
    end
    else
    if FHoverDrop then
    begin
      Cursor := crArrow;
      ChangeHotPart(CPartDrop);
    end
    else
    begin
      Cursor := crDefault;
      ChangeHotPart(NO_PART);
    end;

    Invalidate;
  end;
end;

procedure TSearchBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 비활성 > 편집(포커스) > 호버 > 일반.
    주의: <b>호버 상태를 내야 시트의 <c>:hover</c> 규칙이 걸린다</b>(콤보·날짜칸과 같다).
    주의: 편집 중에는 <c>ssFocus</c> 가 이기므로, 그때 내부 편집칸이
      떠 마우스가 자식 위로 가더라도 호버 여부는 아무 영향이 없다. }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FEditing then
  begin
    LState := ssFocus;
  end
  else
  if FMouseInside then
  begin
    LState := ssHover;
  end;

  var LStyle := ResolvedStyle(LState);

  { backdrop — 둥근 모서리 바깥의 호스트 배경. 검색박스 색과 무관하므로 항상 부모색(회귀 0). }
  if FBackColor <> clNone then
    D2D.Clear(FBackColor)
  else
  if Parent <> nil then
    D2D.Clear(TControlAccess(Parent).Color)
  else
    D2D.Clear(Theme('bg.secondary'));

  { 둥근 배경 채우기. 테두리는 비포커스·텍스트 없음 상태에만 (시각적 정돈).
    편집 중이거나 검색어 있을 때는 배경만. }
  var LR := Rect(1, 1, Width - 1, Height - 1);
  { 코너 반지름은 전역 설정(radius.md)을 따른다 — 다른 에디터와 동일(이전엔 알약형). device px }
  var LRadius := ControlRadius(LStyle.Radius, CurrentPPI);

  { FillOnFocusOnly(기본 True)면 포커스를 가졌을 때만 배경을 채운다. 비포커스에서는
    backdrop(호스트 색)이 그대로 보여, 배경색이 있는 헤더/툴바에 얹어도 검색창만
    다른 색 사각으로 튀지 않는다. }
  if FEditing or (not FFillOnFocusOnly) then
  begin
    var LBoxBg: TColor;
    if FBackColor <> clNone then
    begin
      D2D.FillRoundRect(LR, LRadius, FBackColor);
    end
    else
    if ResolveStyleColor(LStyle.Bg, Theme('bg.secondary'), LBoxBg) then
    begin
      D2D.FillRoundRect(LR, LRadius, LBoxBg);
    end;
  end;

  { 외곽선 — 비포커스에서는 배경이 없으므로 검색어 유무와 무관하게 그려 박스 윤곽을 유지한다.
    (구 동작: 검색어가 있으면 외곽선도 배경도 없어 텍스트만 떠 보였다) }
  // 채움을 늘 하면(FillOnFocusOnly = False) 테두리도 늘 그린다 — 포커스가 오가도 모양이 같다.
  if not FEditing or not FFillOnFocusOnly then
  begin
    var LBorderCol: TColor;
    if ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol) then
    begin
      RenderBorderStyle(D2D, LR, FBorderLine, LBorderCol, 1.0, LRadius,
        CurrentPPI, FEditing, 0.25);
    end;
  end;

  { 검색 아이콘 — DPI 스케일. 좌측 여백은 밀도를 따른다(ControlPadding 은 이미
    device px 를 반환하므로 다시 스케일하지 않는다). 색은 부분(part) 스타일 'icon'. }
  var LIconSize := MulDiv(CICON_SIZE, CurrentPPI, 96);
  var LPadLeft := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);
  var LIconGap := MulDiv(CICON_GAP, CurrentPPI, 96);
  var LIconX := LPadLeft;
  if FIconAtRight then
  begin
    LIconX := ClearBtnRect.Left + (ClearBtnRect.Width - LIconSize) div 2;
  end;

  var LIconY := (Height - LIconSize) div 2;
  var LIconColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('icon', LState).Fg, Theme('text.secondary'), LIconColor);
  if not (FIconAtRight and HasText) then
  begin
    SvgIcons.Draw('search', D2D, LIconX, LIconY, LIconSize, LIconColor);
  end;

  { 비활성 시: placeholder 또는 입력된 텍스트 표시 }
  if not FEditing then
  begin
    { 주의: 편집 중일 때 글자가 놓이는 자리와 <b>같은 x</b> 여야 한다. 편집 중에는 FEdit 이
      자기 안쪽 여백만큼 더 들여서 그리는데, 여기서 그 몫을 빼먹어 포커스가 오갈 때
      글자가 옆으로 튀었다. 여백 값을 여기서 다시 계산하지 않고 <b>에디트에게 묻는다</b>
      — 밀도·DPI 가 바뀌면 그쪽 값도 같이 바뀐다. }
    var LTextX := LPadLeft + LIconSize + LIconGap + FEdit.ContentRect.Left;
    if FIconAtRight then
    begin
      LTextX := LPadLeft + FEdit.ContentRect.Left;
    end;

    D2D.SetFont(Font.Name, Font.Size);
    StyleApplyFont(LStyle);
    var LTextY := (Height - D2D.TextHeight('A')) div 2;
    // 주의: 글은 오른쪽 단추(×·▾) 앞에서 자른다 — 안 그러면 폭이 좁을 때 안내문이 ▾ 위까지 그려진다.
    var LTextRight := Width - MulDiv(CPAD_RIGHT, CurrentPPI, 96);
    if HasText then
    begin
      LTextRight := ClearBtnRect.Left;
    end
    else
    if HasDropButton then
    begin
      LTextRight := DropBtnRect.Left;
    end;

    D2D.PushClip(Rect(LTextX, 0, LTextRight, Height));
    try
      if HasText then
      begin
        var LTextDraw: Boolean;
        var LTextCol := StyleTextColor(LStyle, Theme('text'), LTextDraw);
        if LTextDraw then
        begin
          D2D.DrawText(FEdit.Text, LTextX, LTextY, LTextCol);
        end;
      end
      else
      begin
        { placeholder 색 — 부분(part) 스타일 'placeholder'. }
        var LPlaceholderColor: TColor;
        ResolveStyleColor(ResolvedPartStyle('placeholder', LState).Fg, Theme('text.secondary'), LPlaceholderColor);
        D2D.DrawText(FPlaceholder, LTextX, LTextY, LPlaceholderColor, 0.6);
      end;
    finally
      D2D.PopClip;
    end;
  end;

  { (x) 클리어 버튼 — 텍스트가 있을 때만. 색은 부분(part) 스타일 'clearbutton'.
    ClearBtnRect 와 동일한 DPI 스케일 값을 사용해 그리기/히트테스트 영역 일치 보장. }
  if HasText then
  begin
    var LClearPartStyle := ResolvedPartStyle('clearbutton', LState);
    var LCR := ClearBtnRect;
    { ClearBtnRect 가 이미 스케일된 LClearSize 기준으로 반환하므로 동일 값 재계산 }
    var LClearSize := MulDiv(CCLEAR_SIZE, CurrentPPI, 96);
    var LClearHalf := LClearSize div 2;
    { hover 배경은 진행률만큼 차오르고 빠진다. }
    var LClearAlpha := PartHoverAlpha(CPartClear) * 0.6;
    if LClearAlpha > 0.001 then
    begin
      var LClearBgColor: TColor;
      ResolveStyleColor(LClearPartStyle.Bg, Theme('button.bg'), LClearBgColor);
      D2D.FillCircle(LCR.Left + LClearHalf, LCR.Top + LClearHalf,
        LClearHalf, LClearBgColor, LClearAlpha);
    end;

    { × 아이콘 }
    var LClearFgColor: TColor;
    ResolveStyleColor(LClearPartStyle.Fg, Theme('text.secondary'), LClearFgColor);
    var LCX := LCR.Left + LClearHalf;
    var LCY := LCR.Top + LClearHalf;
    var LS := MulDiv(3, CurrentPPI, 96);
    D2D.DrawLine(LCX - LS, LCY - LS, LCX + LS, LCY + LS, LClearFgColor, 1.0, 1.5);
    D2D.DrawLine(LCX + LS, LCY - LS, LCX - LS, LCY + LS, LClearFgColor, 1.0, 1.5);
  end;

  { ▾ 히스토리 펼침 단추 — 지우기 단추와 같은 부분 스타일·hover 모양. }
  if HasDropButton then
  begin
    var LDropPartStyle := ResolvedPartStyle('clearbutton', LState);
    var LDR := DropBtnRect;
    var LDropHalf := LDR.Width div 2;
    var LDropAlpha := PartHoverAlpha(CPartDrop) * 0.6;
    if LDropAlpha > 0.001 then
    begin
      var LDropBgColor: TColor;
      ResolveStyleColor(LDropPartStyle.Bg, Theme('button.bg'), LDropBgColor);
      D2D.FillCircle(LDR.Left + LDropHalf, LDR.Top + LDropHalf, LDropHalf, LDropBgColor, LDropAlpha);
    end;

    var LDropFgColor: TColor;
    ResolveStyleColor(LDropPartStyle.Fg, Theme('text.secondary'), LDropFgColor);
    var LDX := LDR.Left + LDropHalf;
    var LDY := LDR.Top + LDropHalf;
    var LW := MulDiv(4, CurrentPPI, 96);
    var LH := MulDiv(2, CurrentPPI, 96);
    D2D.DrawLine(LDX - LW, LDY - LH, LDX, LDY + LH, LDropFgColor, 1.0, 1.5);
    D2D.DrawLine(LDX, LDY + LH, LDX + LW, LDY - LH, LDropFgColor, 1.0, 1.5);
  end;
end;

procedure TSearchBox.Resize;
begin
  inherited;
  if FEditing then
    LayoutEdit;
end;

procedure TSearchBox.SetBorderLine(const AValue: TBorderLineStyle);
begin
  if FBorderLine <> AValue then
  begin
    if FBorderLine <> blsNone then
      FLineBefore := FBorderLine;
    FBorderLine := AValue;
    Invalidate;
  end;
end;

function TSearchBox.GetBorderStyle: TBorderStyle;
begin
  Result := if FBorderLine = blsNone then bsNone else bsSingle;
end;

procedure TSearchBox.SetBorderStyle(const AValue: TBorderStyle);
begin
  if AValue <> GetBorderStyle then
    BorderLine := if AValue = bsNone then blsNone else FLineBefore;
end;

procedure TSearchBox.SetIconAtRight(const AValue: Boolean);
begin
  if FIconAtRight = AValue then
  begin
    Exit;
  end;

  FIconAtRight := AValue;
  LayoutEdit;
  Invalidate;
end;

procedure TSearchBox.SetBackColor(const AValue: TColor);
begin
  if FBackColor = AValue then
  begin
    Exit;
  end;

  FBackColor := AValue;
  ThemeChanged;
  Invalidate;
end;

procedure TSearchBox.SetFillOnFocusOnly(const AValue: Boolean);
begin
  if FFillOnFocusOnly <> AValue then
  begin
    FFillOnFocusOnly := AValue;
    Invalidate;
  end;
end;

procedure TSearchBox.DoEnter;
begin
  inherited;

  { 편집 모드가 곧 "글자를 넣을 수 있는 상태" 다 — 여기서 열지 않으면 탭으로 들어와도
    아무것도 할 수 없다. SetEditing 이 내부 편집칸에 포커스를 넘긴다. }
  if not FEditing then
  begin
    SetEditing(True);
  end;
end;

procedure TSearchBox.SetEditing(AValue: Boolean);
begin
  if FEditing = AValue then
    Exit;

  FEditing := AValue;
  FEdit.Visible := FEditing;

  if FEditing then
  begin
    DoActivate;
    LayoutEdit;
    if FEdit.CanFocus then   // 포커스 불가 상태(미표시/비활성 부모)서 SetFocus 는 EInvalidOperation
      FEdit.SetFocus;
    FFocusTimer.Enabled := True;
  end
  else
  begin
    FFocusTimer.Enabled := False;
    DoDeactivate;
  end;

  Invalidate;
end;

procedure TSearchBox.SetText(const AValue: string);
begin
  // 프로그램적 설정은 OnTextChanged 를 발생시키지 않는다(공개 계약). FEdit.Text 대입이 유발하는
  // DoEditChange 의 디바운스 재무장을 억제하고, 대기 중이던 디바운스도 취소한다.
  FSuppressChange := True;
  try
    FEdit.Text := AValue;
  finally
    FSuppressChange := False;
  end;

  FDelivered := AValue;
  FDebounceTimer.Enabled := False;
  Invalidate;
end;

function TSearchBox.Text: string;
begin
  Result := FEdit.Text;
end;

procedure TSearchBox.ParentFontChanged;
begin
  var LTook := FontIsTaken;
  inherited;
  { 안의 편집 칸은 제 글꼴을 가진 것이라 폼의 글꼴을 스스로 받지 않는다 }
  if Assigned(FEdit) and (LTook or FontIsTaken) then
  begin
    ThemeChanged;
  end;
end;

procedure TSearchBox.ThemeChanged;
begin
  GiveColor(Theme('bg.secondary'));
  FEdit.Color := Theme('bg.secondary');
  if FBackColor <> clNone then
  begin
    Color := FBackColor;
    FEdit.Color := FBackColor;
  end;

  FEdit.Font.Color := Theme('text');
  FEdit.Font.Name := if FontIsTaken then Font.Name else SLang('system.font');
  FEdit.Font.Size := Font.Size;
  FEdit.SyncBaseFontSize;   // 부모가 대입한 폰트를 FEdit 의 기준값으로 재씨앗(밀도 오인 방지)
  Invalidate;
end;

function TSearchBox.UIARole: TUIARole;
begin
  Result := urEdit;
end;

function TSearchBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSearchBox.UIAValue: string;
begin
  Result := Text;
end;

function TSearchBox.UIAPatterns: TUIAPatterns;
begin
  // Invoke = "지금 입력된 말로 검색을 실행" — Enter 와 같은 동작.
  // 보조 기술이 값을 채운 뒤 검색을 <b>실행할 방법</b>이 있어야 한다. Value 만 노출하면
  // 값은 넣을 수 있는데 확정할 길이 없어 반쪽짜리가 된다.
  Result := [upValue, upInvoke];
end;

function TSearchBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSearchBox.UIAInvoke;
begin
  // Enter 와 동일 — 현재 입력값을 확정한다(히스토리 기록 + OnSearch).
  CommitSearch;
end;

function TSearchBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSearchBox.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TSearchBox.UIAReadOnly: Boolean;
begin
  Result := False;
end;

procedure TSearchBox.UIASetValue(const AValue: string);
begin
  // SetText(프로그램적 설정, OnTextChanged 억제)가 아니라 실제 타이핑과 동일한 경로를 태운다.
  // FEdit.Text 대입 → DoEditChange → 디바운스 타이머 → OnTextChanged(디바운스 검색 트리거).
  if FEdit.Text = AValue then
  begin
    Exit;
  end;

  FEdit.Text := AValue;
end;

function TSearchBox.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TSearchBox.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TSearchBox.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TSearchBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TSearchBox.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSearchBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSearchBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TSearchBox.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TSearchBox.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TSearchBox.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TSearchBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}


{ ---- SCSpinner ---- }


{$REGION 'TSpinnerKindHelper'}
function TSpinnerKindHelper.ToString: string;
begin
  case Self of
    sskArc:
      Result := 'arc';
    sskRing:
      Result := 'ring';
    sskDots:
      Result := 'dots';
    sskBars:
      Result := 'bars';
    sskPulse:
      Result := 'pulse';
    sskArcGrow:
      Result := 'arcgrow';
    sskDotsBounce:
      Result := 'dotsbounce';
    sskDotsFade:
      Result := 'dotsfade';
    sskBounce:
      Result := 'bounce';
    sskClock:
      Result := 'clock';
    sskWifi:
      Result := 'wifi';
    sskRipple:
      Result := 'ripple';
  else
    Result := 'arc';
  end;
end;
{$ENDREGION}

{$REGION 'TSpinner'}
function TSpinner.IsStrokeWidthStored: Boolean;
begin
  Result := Abs(FStrokeWidth - 3) > 1E-6;
end;

function TSpinner.IsOpacityStored: Boolean;
begin
  Result := Abs(FOpacity - 1) > 1E-6;
end;

procedure TSpinner.SetStrokeWidth(AValue: Single);
begin
  if FStrokeWidth <> AValue then
  begin
    FStrokeWidth := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TSpinner.Create(AOwner: TComponent);
begin
  inherited;
  FAngle := 0;
  FCycleMs := DEFAULT_CYCLE_MS;
  FKind := sskArc;
  FStrokeWidth := 3;
  FColor := clNone;
  FOpacity := 1.0;
  Width := 40;
  Height := 40;
  Visible := False;
end;

procedure TSpinner.SetOpacity(const AValue: Single);
begin
  var LNew := AValue;
  if LNew < 0 then
  begin
    LNew := 0;
  end
  else
  if LNew > 1 then
  begin
    LNew := 1;
  end;

  if not SameValue(FOpacity, LNew) then
  begin
    FOpacity := LNew;
    Invalidate;
  end;
end;

procedure TSpinner.SetSpinnerColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Invalidate;
  end;
end;

procedure TSpinner.SetKind(const AValue: TSpinnerKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Invalidate;
  end;
end;

procedure TSpinner.CMVisibleChanged(var AMsg: TMessage);
begin
  inherited;

  { 주의: 숨은 스피너까지 계속 돌면 안 된다 — 보이지도 않는 것이 매 프레임 Invalidate 해
    부모 영역을 무효화한다(폼에 여러 개 올려 두면 그만큼 배가된다). }
  UpdateFrameTimer;
end;

procedure TSpinner.CreateWnd;
begin
  inherited;
  UpdateFrameTimer;
end;

procedure TSpinner.DestroyWnd;
begin
  KillTimer(Handle, TIMER_ID);
  inherited;
end;

class function TSpinner.Show(AParent: TWinControl; ASize: Integer): TSpinner;
begin
  Result := TSpinner.Create(AParent);
  Result.Parent := AParent;
  Result.Width := ASize;
  Result.Height := ASize;
  Result.Left := (AParent.ClientWidth - ASize) div 2;
  Result.Top := (AParent.ClientHeight - ASize) div 2;
  Result.Visible := True;   // CM_VISIBLECHANGED 가 프레임 타이머를 켠다
  Result.BringToFront;
end;

procedure TSpinner.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 스피너는 단순 박스(비활성/일반) }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 — 부모 배경색을 그대로 깔아 시각적으로 투명하게 보이도록 한다.
    불투명 GDI DC 에서는 $00000000(투명 검정)이 검은 사각형으로 렌더되므로 진짜 투명은 안 된다.
    주의: 부모가 단색이라는 가정이 깔려 있다 — 그라디언트·이미지 배경 위에서는 이음매가 보인다.
    스타일 background 지정 시 그 색으로 교체(미지정 시 기존 동작 = 회귀 0). }
  var LDefBg := Theme('bg');
  if Parent <> nil then
  begin
    LDefBg := Parent.Brush.Color;
  end;

  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, LDefBg, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  var LCX := Width / 2;
  var LCY := Height / 2;
  var LR := (Min(Width, Height) - FStrokeWidth) / 2 - 1;
  if LR < 1 then
  begin
    LR := 1;
  end;

  { 색·투명도 — 프로퍼티 우선, 미지정이면 테마 accent(B 축 프로퍼티 노출). }
  var LAccent := FColor;
  if LAccent = clNone then
  begin
    LAccent := Theme('accent');
  end;

  var LAlpha := FOpacity;

  case FKind of
    sskArc:
      begin
        DrawArcSegment(LCX, LCY, LR, FAngle, ARC_SWEEP, LAccent, LAlpha);
      end;

    sskRing:
      begin
        // 정지 트랙(흐린 전체 링) 위로 짧은 아크가 돈다
        DrawArcSegment(LCX, LCY, LR, 0, 359.9, LAccent, 0.20 * LAlpha);
        DrawArcSegment(LCX, LCY, LR, FAngle, 100, LAccent, LAlpha);
      end;

    sskDots:
      begin
        DrawDots(LCX, LCY, LR, LAccent);
      end;

    sskBars:
      begin
        DrawBars(LCX, LCY, LR, LAccent);
      end;

    sskPulse:
      begin
        DrawPulse(LCX, LCY, LR, LAccent);
      end;

    sskArcGrow:
      begin
        DrawArcGrow(LCX, LCY, LR, LAccent, LAlpha);
      end;

    sskDotsBounce:
      begin
        DrawDotsRow(LCX, LCY, LR, LAccent, LAlpha, True);
      end;

    sskDotsFade:
      begin
        DrawDotsRow(LCX, LCY, LR, LAccent, LAlpha, False);
      end;

    sskBounce:
      begin
        DrawBounce(LCX, LCY, LR, LAccent, LAlpha);
      end;

    sskClock:
      begin
        DrawClock(LCX, LCY, LR, LAccent, LAlpha);
      end;

    sskWifi:
      begin
        DrawWifi(LCX, LCY, LR, LAccent, LAlpha);
      end;

    sskRipple:
      begin
        DrawRipple(LCX, LCY, LR, LAccent, LAlpha);
      end;
  end;
end;

/// <summary>호의 길이가 늘었다 줄었다 하면서 도는 스피너(머티리얼 계열). 회전과 길이 변화의
///   주기가 달라 같은 그림이 반복되지 않는다.</summary>
procedure TSpinner.DrawArcGrow(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);
const
  MIN_SWEEP = 25;
  MAX_SWEEP = 290;
begin
  { 0..1 을 부드럽게 왕복 — 회전(FAngle)의 1.5 배 주기로 길이가 숨쉰다. }
  var LGrow := (1 - Cos(DegToRad(FAngle * 1.5))) / 2;
  var LSweep := MIN_SWEEP + (MAX_SWEEP - MIN_SWEEP) * LGrow;

  { 시작점도 함께 당겨 준다 — 안 그러면 꼬리는 붙박이고 머리만 늘어나 어색하다. }
  var LStart := FAngle * 2 - LSweep / 2;

  DrawArcSegment(ACX, ACY, AR, LStart, LSweep, AColor, AAlpha);
end;

/// <summary>중심(ACX,ACY)·반지름 AR 의 원 위에 AStartDeg 부터 ASweepDeg 만큼의 호를 그린다.
///   FStrokeWidth 두께, AColor·AAlpha 로 스트로크한다. sskArc/sskRing 이 공유한다.</summary>
procedure TSpinner.DrawArcSegment(ACX, ACY, AR, AStartDeg, ASweepDeg: Single; AColor: TColor; AAlpha: Single);
begin
  { 주의: 원호 생성은 TD2DCanvas.DrawArc 가 단일 출처다 — 여기 있던 path geometry 사본은
    진행바 링이 같은 코드를 또 쓰게 되면서 캔버스로 올렸다. }
  D2D.DrawArc(ACX, ACY, AR, AStartDeg, ASweepDeg, AColor, AAlpha, FStrokeWidth);
end;

/// <summary>공 하나가 위아래로 튀는 스피너. 바닥에 닿을 때 살짝 눌린다(스쿼시).</summary>
procedure TSpinner.DrawBounce(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);
begin
  var LBallR := Max(1.5, AR * 0.28);
  var LTravel := AR - LBallR;
  if LTravel < 1 then
  begin
    LTravel := 1;
  end;

  { |sin| 은 바닥에서 꺾이고 꼭대기에서 완만해진다 — 중력에 튀는 느낌이 그대로 나온다. }
  var LPhase := DegToRad(FAngle * 2);
  var LUp := Abs(Sin(LPhase));

  var LCY2 := ACY + LTravel - 2 * LTravel * LUp;

  { 바닥 근처에서만 눌린다 — 가로로 퍼지고 세로로 납작해진다. }
  var LSquash := 1.0;
  if LUp < 0.15 then
  begin
    LSquash := 1.0 - (0.15 - LUp) * 1.6;
  end;

  var LRX := LBallR / LSquash;
  var LRY := LBallR * LSquash;
  D2D.FillEllipse(Rect(Round(ACX - LRX), Round(LCY2 - LRY), Round(ACX + LRX), Round(LCY2 + LRY)),
    AColor, AAlpha);
end;

/// <summary>시계 스피너. 테두리 원 위에서 분침이 빠르게, 시침이 그 1/12 속도로 돈다.</summary>
procedure TSpinner.DrawClock(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);

  procedure LHand(ADeg, ALenRatio, AWidth: Single);
  begin
    var LStroke := DashStroke([]);   // 실선 + 둥근 캡
    LStroke.StartCap := csRound;
    LStroke.EndCap := csRound;

    { 12 시 방향이 0 도가 되도록 90 도 빼 준다 — 삼각함수의 0 도는 3 시 방향이다. }
    var LRad := DegToRad(ADeg - 90);
    var LLen := AR * ALenRatio;
    D2D.DrawLineEx(Round(ACX), Round(ACY),
      Round(ACX + LLen * Cos(LRad)), Round(ACY + LLen * Sin(LRad)),
      AColor, LStroke, AAlpha, AWidth);
  end;

begin
  D2D.DrawEllipse(Rect(Round(ACX - AR), Round(ACY - AR), Round(ACX + AR), Round(ACY + AR)),
    AColor, AAlpha, FStrokeWidth);

  LHand(FAngle * 3, 0.62, FStrokeWidth);          // 분침
  LHand(FAngle * 3 / 12, 0.40, FStrokeWidth * 1.3);   // 시침 — 12 배 느리고 짧고 굵다
end;

/// <summary>원 둘레에 균등 배치한 점들을 그린다. 회전 위상(FAngle)에서 멀어질수록(뒤로 갈수록)
///   투명해져 '혜성 꼬리'처럼 도는 점 스피너.</summary>
procedure TSpinner.DrawDots(ACX, ACY, AR: Single; AColor: TColor);
const
  DOT_COUNT = 8;
begin
  var LDotR := Max(1.0, FStrokeWidth * 1.1);
  var LOrbit := AR - LDotR;
  if LOrbit < 1 then
  begin
    LOrbit := 1;
  end;

  for var I := 0 to DOT_COUNT - 1 do
  begin
    var LDeg := I * (360.0 / DOT_COUNT);
    var LRad := DegToRad(LDeg);
    var LPX := ACX + LOrbit * Cos(LRad);
    var LPY := ACY + LOrbit * Sin(LRad);

    // 회전 head 로부터 얼마나 지났는지(0=head, 1=한 바퀴 뒤) → 뒤로 갈수록 투명
    var LT := Frac(((FAngle - LDeg) / 360.0) + 1.0);
    var LAlpha := 0.20 + 0.80 * (1.0 - LT);
    D2D.FillCircle(Round(LPX), Round(LPY), Round(LDotR), AColor, LAlpha);
  end;
end;

/// <summary>가로로 늘어선 점 3 개를 순차 애니메이션한다 — 흔히 쓰는 "…" 로딩 표시.</summary>
/// <param name="ABounce">True 면 점이 위아래로 튀고, False 면 제자리에서 밝기만 오르내린다.</param>
procedure TSpinner.DrawDotsRow(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single; ABounce: Boolean);
const
  DOT_COUNT = 3;
  PHASE_GAP = 0.7;   // 점 사이 위상차(라디안) — 물결처럼 차례로 움직인다
begin
  var LDotR := Max(1.5, AR * 0.20);
  var LGap := LDotR * 3;

  { 3 개를 가운데 정렬 — 바깥 두 점이 중심에서 LGap 만큼 좌우로 벌어진다. }
  var LStartX := ACX - LGap;

  for var I := 0 to DOT_COUNT - 1 do
  begin
    var LPhase := DegToRad(FAngle * 2) - I * PHASE_GAP;
    var LWave := (1 + Sin(LPhase)) / 2;   // 0..1

    var LX := LStartX + I * LGap;
    var LY := ACY;
    var LDotAlpha := AAlpha;

    if ABounce then
    begin
      LY := ACY - (AR - LDotR) * 0.55 * LWave;
    end
    else
    begin
      LDotAlpha := AAlpha * (0.25 + 0.75 * LWave);
    end;

    D2D.FillCircle(Round(LX), Round(LY), Round(LDotR), AColor, LDotAlpha);
  end;
end;

/// <summary>원 둘레에 방사형 스포크(막대)를 그린다. 점 스피너와 같은 페이드 규칙으로 도는
///   막대 스피너(둥근 캡).</summary>
procedure TSpinner.DrawBars(ACX, ACY, AR: Single; AColor: TColor);
const
  BAR_COUNT = 12;
begin
  var LStroke := DashStroke([]);   // 실선 + 둥근 캡
  LStroke.StartCap := csRound;
  LStroke.EndCap := csRound;

  var LInner := AR * 0.55;
  for var I := 0 to BAR_COUNT - 1 do
  begin
    var LDeg := I * (360.0 / BAR_COUNT);
    var LRad := DegToRad(LDeg);
    var LX1 := ACX + LInner * Cos(LRad);
    var LY1 := ACY + LInner * Sin(LRad);
    var LX2 := ACX + AR * Cos(LRad);
    var LY2 := ACY + AR * Sin(LRad);

    var LT := Frac(((FAngle - LDeg) / 360.0) + 1.0);
    var LAlpha := 0.15 + 0.85 * (1.0 - LT);
    D2D.DrawLineEx(Round(LX1), Round(LY1), Round(LX2), Round(LY2), AColor, LStroke, LAlpha, FStrokeWidth);
  end;
end;

/// <summary>확산 펄스 스피너. 두 개의 링이 위상 반 바퀴 차이로 중심에서 바깥으로 커지며
///   투명해진다(끊김 없이 이어지는 물결).</summary>
procedure TSpinner.DrawPulse(ACX, ACY, AR: Single; AColor: TColor);

  procedure LRing(APhase: Single);
  begin
    var LP := Frac(APhase);
    var LRingR := AR * LP;
    if LRingR < 1 then
    begin
      Exit;
    end;

    var LAlpha := 1.0 - LP;   // 커질수록 사라짐
    var LRect := Rect(Round(ACX - LRingR), Round(ACY - LRingR), Round(ACX + LRingR), Round(ACY + LRingR));
    D2D.DrawEllipse(LRect, AColor, LAlpha, FStrokeWidth);
  end;

begin
  var LBase := FAngle / 360.0;
  LRing(LBase);
  LRing(LBase + 0.5);
end;

/// <summary>중심에서 채워진 원이 퍼져 나가며 옅어지는 스피너(물결). 두 겹이 반 주기 차이로
///   이어져 끊기지 않는다. <see cref="DrawPulse"/> 가 테두리 링인 것과 달리 여기는 <b>채운</b> 원이다.</summary>
procedure TSpinner.DrawRipple(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);

  procedure LWave(APhase: Single);
  begin
    var LP := Frac(APhase);
    var LWaveR := AR * LP;
    if LWaveR < 1 then
    begin
      Exit;
    end;

    D2D.FillCircle(Round(ACX), Round(ACY), Round(LWaveR), AColor, AAlpha * (1.0 - LP));
  end;

begin
  var LBase := FAngle / 360.0;
  LWave(LBase);
  LWave(LBase + 0.5);
end;

/// <summary>와이파이 신호 스피너. 아래 점에서 시작해 호가 바깥으로 차례차례 켜진다.</summary>
procedure TSpinner.DrawWifi(ACX, ACY, AR: Single; AColor: TColor; AAlpha: Single);
const
  ARC_COUNT = 3;
  STEP_COUNT = ARC_COUNT + 1;   // 점 + 호 3 개
begin
  { 아래쪽을 기준점으로 잡는다 — 위로 퍼지는 부채꼴이라 원 중심보다 아래에서 그려야 균형이 맞다. }
  var LBaseY := ACY + AR * 0.55;
  var LDotR := Max(1.5, AR * 0.13);

  { 한 주기를 STEP_COUNT 칸으로 나눠 순서대로 켠다. }
  var LCycle := Frac(FAngle / 360.0) * STEP_COUNT;

  for var I := 0 to STEP_COUNT - 1 do
  begin
    { 자기 차례에 가장 밝고 멀어질수록 어둡다. 마지막에서 처음으로 돌아가는 이음매를
      부드럽게 하려고 거리를 원형으로 잰다. }
    var LDist := Abs(LCycle - I);
    if LDist > STEP_COUNT / 2 then
    begin
      LDist := STEP_COUNT - LDist;
    end;

    var LStepAlpha := AAlpha * (0.15 + 0.85 * Max(0.0, 1.0 - LDist));

    if I = 0 then
    begin
      D2D.FillCircle(Round(ACX), Round(LBaseY), Round(LDotR), AColor, LStepAlpha);
    end
    else
    begin
      { 위쪽으로 벌어진 부채꼴 — 225 도에서 시작해 90 도만큼(=위쪽 반원의 절반) 쓸어 올린다. }
      var LArcR := AR * (0.32 + 0.30 * (I - 1));
      D2D.DrawArc(ACX, LBaseY, LArcR, 225, 90, AColor, LStepAlpha, FStrokeWidth);
    end;
  end;
end;

procedure TSpinner.UpdateFrameTimer;
begin
  if not HandleAllocated then
  begin
    Exit;   // 핸들이 생기면 CreateWnd 가 다시 부른다
  end;

  if Visible then
  begin
    SetTimer(Handle, TIMER_ID, FRAME_INTERVAL, nil);
  end
  else
  begin
    KillTimer(Handle, TIMER_ID);
  end;
end;

function TSpinner.HitTestVisible: Boolean;
begin
  Result := False;
end;

procedure TSpinner.WMNCHitTest(var AMsg: TWMNCHitTest);
begin
  { 마우스는 그대로 통과시킨다 — 스피너는 진행 표시일 뿐 조작 대상이 아니라서
    아래 컨트롤이 계속 마우스를 받아야 한다.
    주의: WS_EX_TRANSPARENT 를 쓰지 않는다 — 그 스타일은 <b>그리기</b>까지
      뒤로 미뤄 스피너가 무효화될 때마다 부모와 아래 형제가 통째로 다시 그려진다
      (16ms 마다 반복돼 심하게 깜빡인다). 히트테스트만 필요하므로 여기서 따로 준다. }
  AMsg.Result := HTTRANSPARENT;
end;

procedure TSpinner.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID = TIMER_ID then
  begin
    { 한 주기(CycleMs) 동안 360 도를 돌도록 프레임당 각도를 구한다 — 속도를 프레임 수가
      아니라 시간으로 두면, 종류마다 다른 배수를 써도 체감 속도가 함께 움직인다. }
    FAngle := FAngle + 360.0 * FRAME_INTERVAL / Max(1, FCycleMs);
    while FAngle >= 360.0 do
    begin
      FAngle := FAngle - 360.0;
    end;

    Invalidate;
  end;
end;

function TSpinner.UIARole: TUIARole;
begin
  // 미확정 진행 표시 → ProgressBar(값 없음, indeterminate).
  Result := urProgressBar;
end;

function TSpinner.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSpinner.UIAValue: string;
begin
  Result := '';
end;

function TSpinner.UIAPatterns: TUIAPatterns;
begin
  // 미확정 스피너 — RangeValue 등 값 패턴 없음.
  Result := [];
end;

function TSpinner.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSpinner.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TSpinner.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSpinner.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TSpinner.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TSpinner.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TSpinner.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TSpinner.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TSpinner.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TSpinner.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TSpinner.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSpinner.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSpinner.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TSpinner.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TSpinner.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TSpinner.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TSpinner.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}


{ ---- SCSwitch ---- }
   { UIA_*PropertyId · ExpandCollapseState_* }
{$ENDREGION}

const
  { 96DPI 기준 논리 상수 — 사용 시점에 MulDiv(x, CurrentPPI, 96) 로 스케일 }
  CKnobD      = 14;  { 노브 지름 기본값(ThumbSize 초기값) }
  CKnobMargin = 2;   { 노브와 트랙 가장자리 사이 여백 기본값(ThumbMargin 초기값) }

{ TSwitch }

constructor TSwitch.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  ControlStyle := ControlStyle + [csOpaque, csClickEvents] - [csDoubleClicks];
  TabStop := True;

  FThumbSize   := CKnobD;
  FThumbMargin := CKnobMargin;
  FTrackHeight := 0;   { 0 = 썸에서 유도 }

  { 모양·색 기본값 — 캡슐 트랙 + 흰 원형 썸, 색은 테마 폴백. }
  FTrackShape := stsPill;
  FThumbShape := sthCircle;
  FCornerRadius := 4;
  FTrackColorOn := clNone;
  FTrackColorOff := clNone;
  FThumbColor := clNone;
  FGlyphColor := clNone;
  FBorderColor := clNone;
  FBorderWidth := 1;

  FAnimated := True;
  FAnimateMs := 140;

  { Width/Height 는 96DPI 기준 논리 크기 — VCL PerMonitorV2 가 ChangeScale 로 자동 스케일.
    주의: 기본 크기는 <b>썸 지름의 2배 + 좌우 여백</b> 규칙으로 잡는다.
    그래야 썸이 정확히 자기 지름만큼 이동하고, ThumbSize 를 키우면 폭도 같이 따라오며,
    여백이 한쪽에 몰리지 않는다. }
  Width  := FThumbSize * 2 + FThumbMargin * 2;
  Height := FThumbSize + FThumbMargin * 2;
  Cursor := crHandPoint;
end;

procedure TSwitch.CMMouseEnter(var AMsg: TMessage);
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

procedure TSwitch.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHovering then
  begin
    FHovering := False;
    Invalidate;
  end;
end;

procedure TSwitch.CMEnabledChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TSwitch.Click;
begin
  if Enabled then
  begin
    SetChecked(not FChecked);
  end;

  inherited;
end;

procedure TSwitch.DoEnter;
begin
  inherited;

  Invalidate;
end;

procedure TSwitch.DoExit;
begin
  inherited;

  Invalidate;
end;

procedure TSwitch.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if Enabled and ((AKey = VK_SPACE) or (AKey = VK_RETURN)) then
  begin
    SetChecked(not FChecked);
    AKey := 0;
  end;
end;

procedure TSwitch.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 비활성 > 체크 > 포커스 > 일반. }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FChecked then
  begin
    LState := ssChecked;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 — 컨트롤 전체 box(미지정 시 Theme('bg') 폴백). }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, BackgroundColor(Theme('bg')), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  var LTrackH := EffectiveTrackHeight;
  var LThumbD := MulDiv(FThumbSize, CurrentPPI, 96);
  var LThumbR := LThumbD div 2;
  var LMargin := MulDiv(FThumbMargin, CurrentPPI, 96);

  var LCY := Height div 2;
  var LTrack := Rect(0, LCY - LTrackH div 2, Width, LCY - LTrackH div 2 + LTrackH);
  var LRadius := ShapeRadius(FTrackShape, LTrackH);

  var LTrackColor: TColor;
  var LThumbColor: TColor;
  var LGlyphColor: TColor;
  ResolveColors(LState, LTrackColor, LThumbColor, LGlyphColor);

  { 트랙. }
  if LRadius > 0 then
  begin
    D2D.FillRoundRect(LTrack, LRadius, LTrackColor);
  end
  else
  begin
    D2D.FillRect(LTrack, LTrackColor);
  end;

  if (FBorderColor <> clNone) and (FBorderWidth > 0) then
  begin
    var LBW: Single := MulDiv(FBorderWidth, CurrentPPI, 96);
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(LTrack, LRadius, FBorderColor, 1.0, LBW);
    end
    else
    begin
      D2D.DrawRect(LTrack, FBorderColor, 1.0, LBW);
    end;
  end;

  { 썸이 오가는 자리 — 주의: 슬림은 썸이 트랙 밖으로 나오므로 여백을 쓰지 않고 끝까지 간다. }
  var LInset := LThumbR + LMargin;
  if FTrackShape = stsSlim then
  begin
    LInset := LThumbR;
  end;

  var LCX := LInset + Round((Width - 2 * LInset) * FThumbPos);

  { 트랙 아이콘 — 썸의 <b>반대편</b>에 놓아 썸이 가리지 않게 한다. }
  var LTrackGlyph := FTrackGlyphOff;
  if FChecked then
  begin
    LTrackGlyph := FTrackGlyphOn;
  end;

  DrawGlyph(LTrackGlyph, Width - LCX, LCY, System.Math.Max(6, (LTrackH * 55) div 100), LGlyphColor);

  DrawThumb(LCX, LCY, LThumbD, LThumbColor, LTrackColor);

  { 썸 아이콘 — 트랙 색으로 그려야 흰 썸 위에서 읽힌다(GlyphColor 미지정 시). }
  var LThumbGlyph := FThumbGlyphOff;
  if FChecked then
  begin
    LThumbGlyph := FThumbGlyphOn;
  end;

  var LThumbGlyphColor := FGlyphColor;
  if LThumbGlyphColor = clNone then
  begin
    LThumbGlyphColor := LTrackColor;
  end;

  DrawGlyph(LThumbGlyph, LCX, LCY, System.Math.Max(6, (LThumbD * 55) div 100), LThumbGlyphColor);

  { 포커스 링: 별도 큰 pill 이 아니라 트랙에 '밀착' 외곽선(가운데 여백 방지).
    OFF(회색 트랙)엔 accent, ON(강조 트랙)엔 흰색으로 그려 양쪽 다 식별. }
  if Focused then
  begin
    var LFocusDefault := Theme('accent');
    if FChecked then
    begin
      LFocusDefault := Theme('text.inverse');
    end;

    var LFocusStyle := ResolvedPartStyle('focus', LState);
    var LFocusCol: TColor;
    ResolveStyleColor(LFocusStyle.BorderColor, LFocusDefault, LFocusCol);

    { 주의: 슬림은 트랙이 가늘어 그 위에 링을 그리면 보이지 않는다 — 썸을 두른다. }
    if FTrackShape = stsSlim then
    begin
      D2D.DrawEllipse(Rect(LCX - LThumbR, LCY - LThumbR, LCX + LThumbR, LCY + LThumbR),
        LFocusCol, 0.9, 1.5);
    end
    else
    begin
      D2D.DrawRoundRectOutline(LTrack, LRadius, LFocusCol, 0.9, 1.5);
    end;
  end;
end;

procedure TSwitch.ResolveColors(AState: TControlStyleState; out ATrack, AThumb, AGlyph: TColor);
begin
  { 트랙: OFF=border.strong(또렷한 회색), ON=accent, 비활성=border.
    주의: 프로퍼티로 지정한 색이 있으면 그쪽이 이긴다(프로퍼티 > 시트 > 테마). }
  var LOff := FTrackColorOff;
  if LOff = clNone then
  begin
    LOff := Theme('border.strong');
  end;

  var LOn := FTrackColorOn;
  if LOn = clNone then
  begin
    LOn := Theme('accent');
  end;

  if not Enabled then
  begin
    LOff := Theme('border');
    LOn := LOff;
  end;

  { 주의: 썸이 흐르는 동안 트랙 색도 함께 건너간다 — 색만 즉시 바뀌면 썸이 도착하기도 전에
    상태가 바뀐 것처럼 보여 애니메이션이 어색해진다. }
  ATrack := LerpColor(LOff, LOn, FThumbPos);

  { 호버 — 트랙을 조금 들어 올린다. 회색 트랙(꺼짐)과 강조색 트랙(켜짐) 어디서나
    같은 방향으로 밝아져야 하므로 흰색 쪽으로 섞는다. }
  if FHovering and Enabled then
  begin
    ATrack := BlendColor(ATrack, clWhite, 0.14);
  end;

  { 트랙 pill 은 본체 배경과 다른 두 번째 배경이라 전용 파트(::box)로 분리한다
    (본체에 bg 규칙을 걸면 트랙까지 같은 색으로 덮이는 함정을 피한다). }
  var LTrackStyle := ResolvedPartStyle('box', AState);
  ResolveStyleColor(LTrackStyle.Bg, ATrack, ATrack);

  { 썸: 항상 흰빛(표준 스위치 thumb). 비활성만 흐리게.
    작은 원형 마커라는 점에서 배지·마커 점을 가리키는 기존 ::chip 부분을 재사용. }
  var LThumbDefault := FThumbColor;
  if LThumbDefault = clNone then
  begin
    LThumbDefault := Theme('text.inverse');
    if not Enabled then
    begin
      LThumbDefault := Theme('text.secondary');
    end;
  end;

  var LThumbStyle := ResolvedPartStyle('chip', AState);
  ResolveStyleColor(LThumbStyle.Bg, LThumbDefault, AThumb);

  { 트랙 안 아이콘은 <b>썸 색</b>으로 — 트랙 위에 놓이므로 그래야 대비가 남는다. }
  AGlyph := FGlyphColor;
  if AGlyph = clNone then
  begin
    AGlyph := AThumb;
  end;
end;

function TSwitch.ShapeRadius(AShape: TSwitchTrackShape; AHeight: Integer): Integer;
begin
  case AShape of
    stsRoundRect:
      begin
        Result := MulDiv(FCornerRadius, CurrentPPI, 96);
      end;
    stsSquare:
      begin
        Result := 0;
      end;
  else
    { stsPill · stsSlim — 양 끝이 둥근 막대 }
    Result := AHeight div 2;
  end;
end;

procedure TSwitch.DrawThumb(ACX, ACY, ASize: Integer; AThumb, ATrack: TColor);
begin
  var LR := ASize div 2;
  var LBox := Rect(ACX - LR, ACY - LR, ACX - LR + ASize, ACY - LR + ASize);

  case FThumbShape of
    sthRoundRect:
      begin
        D2D.FillRoundRect(LBox, MulDiv(FCornerRadius, CurrentPPI, 96), AThumb);
      end;
    sthSquare:
      begin
        D2D.FillRect(LBox, AThumb);
      end;
    sthRing:
      begin
        { 도넛 — 구멍은 트랙 색으로 메워 트랙이 비치는 것처럼 보이게 한다.
          주의: 진짜로 뚫으려면 경로 클립이 필요한데, 트랙 위에만 놓이므로 같은 그림이 된다. }
        D2D.FillCircle(ACX, ACY, LR, AThumb);
        D2D.FillCircle(ACX, ACY, System.Math.Max(1, (LR * 45) div 100), ATrack);
      end;
  else
    { sthCircle }
    D2D.FillCircle(ACX, ACY, LR, AThumb);
  end;

  { 주의: 슬림에서는 흰 썸이 밝은 바탕 위에 그대로 놓여 윤곽이 사라진다 — 트랙 색으로 두른다.
    다른 모양은 썸이 트랙 안에 있어 트랙 자체가 윤곽 노릇을 하므로 필요 없다. }
  if FTrackShape = stsSlim then
  begin
    if FThumbShape in [sthCircle, sthRing] then
    begin
      D2D.DrawEllipse(LBox, ATrack, 1.0, 1.5);
    end
    else
    begin
      D2D.DrawRoundRectOutline(LBox, ShapeRadius(stsRoundRect, ASize), ATrack, 1.0, 1.5);
    end;
  end;
end;

procedure TSwitch.DrawGlyph(const AName: string; ACX, ACY, ASize: Integer; AColor: TColor);
begin
  if (AName = '') or (ASize <= 0) then
  begin
    Exit;
  end;

  SvgIcons.Draw(AName, D2D, ACX - ASize div 2, ACY - ASize div 2, ASize, AColor);
end;

procedure TSwitch.StartThumbAnim;
var
  LSelf: TSwitch;
  LFrom: Single;
  LTo: Single;
begin
  LTo := 0;
  if FChecked then
  begin
    LTo := 1;
  end;

  { 디자이너에서는 늘 즉시 이동한다 — 폼을 여는 동안 썸이 흘러가면 방해만 된다. }
  if not FAnimated or (csDesigning in ComponentState) or not HandleAllocated then
  begin
    TAnimEngine.Cancel(FAnim);
    FThumbPos := LTo;
    Invalidate;

    Exit;
  end;

  LFrom := FThumbPos;
  TAnimEngine.Cancel(FAnim);

  { 주의: 캡처하는 변수는 var 블록에 둔다 — 인라인 변수를 익명 메서드가 캡처하면 컴파일 에러다. }
  LSelf := Self;
  FAnim := TAnimEngine.Start(Self, FAnimateMs, ekOutCubic,
    procedure(AProgress: Single)
    begin
      LSelf.FThumbPos := LerpSingle(LFrom, LTo, AProgress);
    end);
end;


function TSwitch.EffectiveTrackHeight: Integer;
begin
  if FTrackHeight > 0 then
  begin
    Result := MulDiv(FTrackHeight, CurrentPPI, 96);
    Exit;
  end;

  { 주의: 슬림은 <b>가는</b> 막대라는 것이 요점이라 다른 모양과 같은 높이를 쓰면 안 된다. }
  if FTrackShape = stsSlim then
  begin
    Result := System.Math.Max(2, MulDiv(FThumbSize, CurrentPPI, 96) div 3);
    Exit;
  end;

  Result := MulDiv(FThumbSize + FThumbMargin * 2, CurrentPPI, 96);
end;

procedure TSwitch.SetBorderColor(AValue: TColor);
begin
  if FBorderColor <> AValue then
  begin
    FBorderColor := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetGlyphColor(AValue: TColor);
begin
  if FGlyphColor <> AValue then
  begin
    FGlyphColor := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetThumbColor(AValue: TColor);
begin
  if FThumbColor <> AValue then
  begin
    FThumbColor := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetTrackColorOff(AValue: TColor);
begin
  if FTrackColorOff <> AValue then
  begin
    FTrackColorOff := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetTrackColorOn(AValue: TColor);
begin
  if FTrackColorOn <> AValue then
  begin
    FTrackColorOn := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetThumbGlyphOff(const AValue: string);
begin
  if FThumbGlyphOff <> AValue then
  begin
    FThumbGlyphOff := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetThumbGlyphOn(const AValue: string);
begin
  if FThumbGlyphOn <> AValue then
  begin
    FThumbGlyphOn := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetTrackGlyphOff(const AValue: string);
begin
  if FTrackGlyphOff <> AValue then
  begin
    FTrackGlyphOff := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetTrackGlyphOn(const AValue: string);
begin
  if FTrackGlyphOn <> AValue then
  begin
    FTrackGlyphOn := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetBorderWidth(AValue: Integer);
begin
  AValue := System.Math.Max(0, AValue);
  if FBorderWidth <> AValue then
  begin
    FBorderWidth := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetCornerRadius(AValue: Integer);
begin
  AValue := System.Math.Max(0, AValue);
  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetThumbShape(AValue: TSwitchThumbShape);
begin
  if FThumbShape <> AValue then
  begin
    FThumbShape := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetTrackShape(AValue: TSwitchTrackShape);
begin
  if FTrackShape <> AValue then
  begin
    FTrackShape := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetThumbMargin(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FThumbMargin <> AValue then
  begin
    FThumbMargin := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetThumbSize(AValue: Integer);
begin
  if AValue < 4 then
  begin
    AValue := 4;   { 이보다 작으면 원이 사라진다 }
  end;

  if FThumbSize <> AValue then
  begin
    FThumbSize := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.SetTrackHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FTrackHeight <> AValue then
  begin
    FTrackHeight := AValue;
    Invalidate;
  end;
end;

procedure TSwitch.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if Sender is TCustomAction then
  begin
    { 스위치는 글자를 그리지 않는다 — 액션에서 가져올 것은 체크 상태다. }
    Checked := TCustomAction(Sender).Checked;
  end;
end;

procedure TSwitch.SetChecked(const AValue: Boolean);
begin
  if AValue = FChecked then
  begin
    Exit;
  end;

  var LUIAOld := Ord(UIAToggleState);
  FChecked := AValue;
  StartThumbAnim;
  { 주의: 스위치는 켜고 꺼도 포커스가 움직이지 않는다 — 보내지 않으면 조용하다. }
  NotifyUIAProperty(UIA_ToggleToggleStatePropertyId, LUIAOld, Ord(UIAToggleState));

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

function TSwitch.UIARole: TUIARole;
begin
  Result := urCheckBox;
end;

function TSwitch.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSwitch.UIAValue: string;
begin
  Result := '';
end;

function TSwitch.UIAPatterns: TUIAPatterns;
begin
  Result := [upToggle];
end;

function TSwitch.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSwitch.UIAInvoke;
begin
  // 스위치는 Invoke 패턴 미지원 — 무동작.
end;

function TSwitch.UIAToggleState: TUIAToggle;
begin
  if FChecked then
  begin
    Result := utOn;
  end
  else
  begin
    Result := utOff;
  end;
end;

procedure TSwitch.UIAToggle;
begin
  Click;
end;

function TSwitch.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TSwitch.UIASetValue(const AValue: string);
begin
  // 스위치는 Value 패턴 미지원 — 무동작.
end;

function TSwitch.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TSwitch.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TSwitch.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TSwitch.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TSwitch.UIASelected: Boolean;
begin
  // 선택 항목형 컨트롤 아님(토글은 Toggle 패턴으로 노출).
  Result := False;
end;

procedure TSwitch.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSwitch.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TSwitch.UIARange: TUIARange;
begin
  // 스위치는 RangeValue 패턴 미지원(Toggle 패턴만 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TSwitch.UIARangeSetValue(const AValue: Double);
begin
  // 스위치는 RangeValue 패턴 미지원 — 무동작.
end;

function TSwitch.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TSwitch.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;


var
  WinXCtrlsResStrings: array[0..1] of TResStringItem;

initialization
  WinXCtrlsResStrings[0].Res := @SSearchBoxAutoCompleteDebugFormat; WinXCtrlsResStrings[0].Name := 'SSearchBoxAutoCompleteDebugFormat';
  WinXCtrlsResStrings[1].Res := @SSearchBoxAutoCompleteShowFailedFormat; WinXCtrlsResStrings[1].Name := 'SSearchBoxAutoCompleteShowFailedFormat';
  RegisterLangStrings('Vcl.WinXCtrls', WinXCtrlsResStrings);
  { Vcl.WinXCtrls }

  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TSearchBox]);

  { Vcl.WinXCtrls }

  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TSwitch]);

finalization
  UnregisterLangStrings(WinXCtrlsResStrings);

end.
