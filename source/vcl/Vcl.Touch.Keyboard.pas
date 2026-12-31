// Virtual keyboard component (ported from the platform infrastructure)
// Composes Korean itself with the two-set composition automaton of System.Hangul, without relying on the OS IME.
// Rendering is D2D (TD2DCanvas), colors are theme tokens, the modal host is TFramelessForm.
// The keyboard is defined as a unit grid key table (TVKeyDef), and the renderer derives the key unit pixels from
// the control size/DPI and converts to device px (no image resources needed, scalable).
// Supports layouts (klCompact/kl87), button styles (TKeyStyle), realistic legends (Korean dual) and options for
// foreign markets.
unit Vcl.Touch.Keyboard;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.PropertyTypes,
  Vcl.UIAProvider,
  System.Hangul,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Input language of the virtual keyboard.</summary>
  TKeyboardLanguage = (
    klEnglish,
    klKorean
  );

  /// <summary>
  ///   Keyboard layout (key arrangement). klCompact=compact, kl87=ANSI TKL 87 keys,
  ///   klNumpad=number pad only (amount entry on POS and kiosks and so on).
  /// </summary>
  /// <remarks>
  ///   Warning: <c>klNumpad</c> has no character keys, so the Korean/English and Shift legend options mean nothing.
  ///   Changing <c>Language</c> does not change what is shown.
  /// </remarks>
  TKeyboardLayout = (
    klCompact,
    kl87,
    klNumpad
  );

  /// <summary>Keycap (button) rendering style. Default ksRealforce (Realforce-like two-tone matte).</summary>
  TKeyStyle = (
    ksFlat,
    ksSoft,
    ksRealforce,
    ks3D,
    ksMinimal
  );

  /// <summary>LED glow effect under the keycaps. A visual effect in the style of an RGB keyboard, unrelated to
  /// hardware. With leReactive the clicked key lights up and slowly fades, leStatic is a constant soft backlight,
  /// and leRainbow is an ambient animation with rainbow colors flowing by key position.</summary>
  TKeyLedEffect = (
    leNone,      // Off (default)
    leReactive,  // The clicked key lights up and slowly fades out
    leStatic,    // Constant soft backlight
    leRainbow    // Rainbow by key position + ambient animation
  );

  /// <summary>Where <c>Execute</c> shows the keyboard window.</summary>
  TKeyboardPosition = (
    kpScreenCenter,    // Screen center (default)
    kpMainFormCenter,  // Center of the main form (screen center if there is no main form)
    kpCustom           // Screen coordinates of WindowLeft and WindowTop
  );

  /// <summary>Key kind (for branching input, action and display).</summary>
  TVKeyKind = (
    vkkChar,
    vkkEsc,
    vkkFunction,
    vkkPrtSc,
    vkkScrLk,
    vkkPause,
    vkkHome,
    vkkEnd,
    vkkInsert,
    vkkDelete,
    vkkPgUp,
    vkkPgDn,
    vkkBack,
    vkkTab,
    vkkCaps,
    vkkEnter,
    vkkShift,
    vkkUp,
    vkkDown,
    vkkLeft,
    vkkRight,
    vkkCtrl,
    vkkAlt,
    vkkWin,
    vkkMenu,
    vkkSpace,
    vkkHanEng
  );

  /// <summary>Logical group of a key (for option filtering).</summary>
  TVKeyGroup = (
    kgAlpha,
    kgFunction,
    kgNav,
    kgArrow,
    kgNumpad,
    kgHangul,
    kgModifier
  );

  /// <summary>Unit grid key definition. X/W are in units of 1u (key pitch), Row is the logical row
  /// (0=function/top). The renderer derives the key unit pixels from the control size/DPI and converts to device
  /// px.</summary>
  TVKeyDef = record
    Row: Integer;        // Logical row (0 = top)
    X: Single;           // Unit coordinate (u)
    W: Single;           // Unit width (u)
    Kind: TVKeyKind;
    Group: TVKeyGroup;
    Cap: string;         // Main legend (label without Shift)
    ShiftCap: string;    // Secondary legend (Shift label) — '' if none
    Kor: string;         // Korean jamo (without Shift) — alphabet keys only
    KorShift: string;    // Korean jamo (Shift)
    Code: Word;          // Reference code (first character of the legend)
  end;

  /// <summary>Event raised when one committed character is entered.</summary>
  /// <param name="ASender">Keyboard control that raised the event.</param>
  /// <param name="AChar">The one character committed.</param>
  TKeyboardKeyEvent = procedure(ASender: TObject; AChar: Char) of object;

  // Forward declaration — the group sub-objects below refer back to the owning control.
  TVirtualKeyboard = class;

  /// <summary>Sub-object that groups the color properties of the virtual keyboard in the Object Inspector.
  /// It keeps no state of its own and delegates to the color fields/setters of the owning keyboard, so the
  /// invalidation and repaint logic stays in the existing setters. Any color that is clNone follows the
  /// corresponding theme token.</summary>
  TVKColors = class(TProperty)
  private
    FKb: TVirtualKeyboard;
    function  GetBackgroundColor: TColor;
    function  GetBorderColor: TColor;
    function  GetHotColor: TColor;
    function  GetKeyColor: TColor;
    function  GetKeyTextColor: TColor;
    function  GetLedColor: TColor;
    function  GetPressedColor: TColor;
    function  GetSpecialKeyColor: TColor;
    function  GetSubTextColor: TColor;
    function  GetToggledColor: TColor;
    procedure SetBackgroundColor(const AValue: TColor);
    procedure SetBorderColor(const AValue: TColor);
    procedure SetHotColor(const AValue: TColor);
    procedure SetKeyColor(const AValue: TColor);
    procedure SetKeyTextColor(const AValue: TColor);
    procedure SetLedColor(const AValue: TColor);
    procedure SetPressedColor(const AValue: TColor);
    procedure SetSpecialKeyColor(const AValue: TColor);
    procedure SetSubTextColor(const AValue: TColor);
    procedure SetToggledColor(const AValue: TColor);
  public
    /// <summary>Created with the owning keyboard, the target of color delegation.</summary>
    /// <param name="AKb">Virtual keyboard control that owns this sub-object.</param>
    constructor Create(AKb: TVirtualKeyboard); reintroduce;
  published
    /// <summary>Keyboard background color. With clNone it follows the theme ('panel.bg').</summary>
    property BackgroundColor: TColor read GetBackgroundColor write SetBackgroundColor default clNone;
    /// <summary>Key border color. With clNone it follows the theme ('border').</summary>
    property BorderColor: TColor read GetBorderColor write SetBorderColor default clNone;
    /// <summary>Key face color when the mouse is over it. With clNone it follows the theme
/// ('button.hover').</summary>
    property HotColor: TColor read GetHotColor write SetHotColor default clNone;
    /// <summary>Face color of ordinary (character) keys. With clNone it follows the theme ('button.bg').</summary>
    property KeyColor: TColor read GetKeyColor write SetKeyColor default clNone;
    /// <summary>Key text color. With clNone it follows the theme ('text').</summary>
    property KeyTextColor: TColor read GetKeyTextColor write SetKeyTextColor default clNone;
    /// <summary>LED glow color (used by leReactive/leStatic). With clNone it follows the theme ('accent').</summary>
    property LedColor: TColor read GetLedColor write SetLedColor default clNone;
    /// <summary>Face color of a pressed key. With clNone it follows the theme ('button.pressed').</summary>
    property PressedColor: TColor read GetPressedColor write SetPressedColor default clNone;
    /// <summary>Face color of special keys (ESC/Enter/Shift and so on). With clNone it follows the theme
/// ('bg.tertiary').</summary>
    property SpecialKeyColor: TColor read GetSpecialKeyColor write SetSpecialKeyColor default clNone;
    /// <summary>Color of the Shift secondary legend. With clNone it follows the theme ('text.secondary').</summary>
    property SubTextColor: TColor read GetSubTextColor write SetSubTextColor default clNone;
    /// <summary>Key face color when a toggle is active (Shift/Caps/Korean-English on). With clNone it follows the theme
/// ('accent').</summary>
    property ToggledColor: TColor read GetToggledColor write SetToggledColor default clNone;
  end;

  /// <summary>Sub-object that groups the display (visibility) properties of the virtual keyboard in the Object
  /// Inspector. It keeps no state of its own and delegates to the display fields/setters of the owning keyboard, so
  /// the layout rebuild logic stays in the existing setters.</summary>
  TVKVisibility = class(TProperty)
  private
    FKb: TVirtualKeyboard;
    function  GetShowArrows: Boolean;
    function  GetShowFunctionKeys: Boolean;
    function  GetShowHangulKey: Boolean;
    function  GetShowInputBox: Boolean;
    function  GetShowKoreanLegend: Boolean;
    function  GetShowNavCluster: Boolean;
    procedure SetShowArrows(const AValue: Boolean);
    procedure SetShowFunctionKeys(const AValue: Boolean);
    procedure SetShowHangulKey(const AValue: Boolean);
    procedure SetShowInputBox(const AValue: Boolean);
    procedure SetShowKoreanLegend(const AValue: Boolean);
    procedure SetShowNavCluster(const AValue: Boolean);
  public
    /// <summary>Created with the owning keyboard, the target of display delegation.</summary>
    /// <param name="AKb">Virtual keyboard control that owns this sub-object.</param>
    constructor Create(AKb: TVirtualKeyboard); reintroduce;
  published
    /// <summary>Whether to show the arrow keys (↑↓←→) (default True).</summary>
    property ShowArrows: Boolean read GetShowArrows write SetShowArrows default True;
    /// <summary>Whether to show the function row (Esc/F1~F12) (default True, kl87 only). If False, the function row is
/// removed and the height shrinks.</summary>
    property ShowFunctionKeys: Boolean read GetShowFunctionKeys write SetShowFunctionKeys default True;
    /// <summary>Whether to show the Korean/English toggle key (default True). If False, that slot becomes an ordinary
/// Alt key (for foreign markets).</summary>
    property ShowHangulKey: Boolean read GetShowHangulKey write SetShowHangulKey default True;
    /// <summary>Whether to draw the internal input display box (default False). Usually False when embedded, True when
/// modal.</summary>
    property ShowInputBox: Boolean read GetShowInputBox write SetShowInputBox default False;
    /// <summary>Whether to print Korean jamo together on the alphabet keys (dual legend) (default True).</summary>
    property ShowKoreanLegend: Boolean read GetShowKoreanLegend write SetShowKoreanLegend default True;
    /// <summary>Whether to show the navigation cluster (Ins/Del/Home/End/PgUp/PgDn/PrtSc column) (default
/// True).</summary>
    property ShowNavCluster: Boolean read GetShowNavCluster write SetShowNavCluster default True;
  end;

  /// <summary>On-screen virtual keyboard control.
  /// Put it on a form or panel to show an inline keyboard, and enter Korean (two-set) and English with mouse clicks
  /// alone. Korean is composed directly by the internal two-set composition automaton (System.Hangul), so it always
  /// composes correctly regardless of the system IME state (Korean/English mode). Supports layouts
  /// (klCompact/kl87), button styles (KeyStyle), realistic legends (Korean dual) and options for foreign markets.
  /// Rendering is D2D and colors are theme tokens (can be overridden). If you need modal input, use the
  /// <c>Execute</c> class function.</summary>
  [ComponentPlatforms(pfidWindows)]
  TVirtualKeyboard = class(TCustomControl, IAccessibleControl)
  private
    FBackgroundColor: TColor;
    FBorderColor: TColor;
    FCapsLock: Boolean;
    FCaret: Integer;
    FClearHot: Boolean;
    FClearRect: TRect;
    FClickSound: Boolean;
    FColors: TVKColors;
    FComposer: THangulComposer;
    FComposing: string;
    FHotColor: TColor;
    FHotIndex: Integer;
    FInputRect: TRect;
    FKeyColor: TColor;
    FKeyGlow: TArray<Single>;
    FKeyLedEffect: TKeyLedEffect;
    FKeyStyle: TKeyStyle;
    FKeyTextColor: TColor;
    FKorean: Boolean;
    FKeysTop: Single;
    FLayout: TKeyboardLayout;
    FLedColor: TColor;
    FLedFadeMs: Integer;
    FLedPhase: Single;
    FLedTimer: TTimer;
    FMaxLength: Integer;
    FOriginX: Single;
    FPasswordChar: Char;
    FPressedColor: TColor;
    FPressedIndex: Integer;
    FShift: Boolean;
    FShowArrows: Boolean;
    FShowFunctionKeys: Boolean;
    FShowHangulKey: Boolean;
    FShowInputBox: Boolean;
    FShowKoreanLegend: Boolean;
    FShowNavCluster: Boolean;
    FSpecialKeyColor: TColor;
    FSubTextColor: TColor;
    FText: string;
    FToggledColor: TColor;
    FUnitPx: Single;
    FVisibility: TVKVisibility;

    // List of visible keys filtered by the current options/layout (rebuilt in EnsureLayout)
    FVisible: TArray<TVKeyDef>;

    // Actual colors resolved from theme tokens on every paint (cache for performance and to avoid duplication)
    FrBg: TColor;
    FrBorder: TColor;
    FrHot: TColor;
    FrInputBg: TColor;
    FrKeyFace: TColor;
    FrKeyText: TColor;
    FrLed: TColor;
    FrPressed: TColor;
    FrSpecial: TColor;
    FrSubText: TColor;
    FrToggled: TColor;

    FOnCancel: TNotifyEvent;
    FOnEnter: TNotifyEvent;
    FOnKey: TKeyboardKeyEvent;
    FOnLanguageChange: TNotifyEvent;
    FOnTextChange: TNotifyEvent;
    function  CaretFromX(AX: Integer): Integer;
    procedure ClearAll;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMVisibleChanged(var AMsg: TMessage); message CM_VISIBLECHANGED;
    procedure CommitComposition;
    procedure DrawInput;
    procedure DrawKey(AIndex: Integer);
    procedure DrawKeyGlow(AIndex: Integer; const ARect: TRect);
    procedure DrawKeyLegend(const ARect: TRect; const ADef: TVKeyDef; AFace: TColor);
    procedure EnsureLayout;
    procedure FireKeys(const AText: string);
    function  GetLanguage: TKeyboardLanguage;
    function  GetText: string;
    procedure HandleBackspace;
    procedure HandleNavKey(const AVk: Word);
    procedure InputChar(const ADef: TVKeyDef);
    procedure InputJamo(const AJamo: Char);
    procedure InsertText(const AText: string);
    function  IsKeyVisible(const ADef: TVKeyDef): Boolean;
    function  KeyAtPos(AX, AY: Integer): Integer;
    function  KeyFace(const ADef: TVKeyDef): TColor;
    function  IsToggledOn(const ADef: TVKeyDef): Boolean;
    function  KeyLabel(AIndex: Integer): string;
    function  KeyRowsUnits: Single;
    function  KeyClientRect(AIndex: Integer): TRect;
    procedure LedTimerTick(ASender: TObject);
    function  MaskText(const AText: string): string;
    procedure PressKey(AIndex: Integer);
    procedure RenderKeyShape(const ARect: TRect; AFace: TColor);
    procedure ResolveColors;
    function  RowTopUnits(ARow: Integer): Single;
    procedure SetBackgroundColor(const AValue: TColor);
    procedure SetBoolProp(var AField: Boolean; const AValue: Boolean);
    procedure SetBorderColor(const AValue: TColor);
    procedure SetCaps(const AValue: Boolean);
    procedure SetColorProp(var AField: TColor; const AValue: TColor);
    procedure SetHotColor(const AValue: TColor);
    procedure SetKeyColor(const AValue: TColor);
    procedure SetKeyLedEffect(const AValue: TKeyLedEffect);
    procedure SetKeyStyle(const AValue: TKeyStyle);
    procedure SetKeyTextColor(const AValue: TColor);
    procedure SetLanguage(const AValue: TKeyboardLanguage);
    procedure SetLayout(const AValue: TKeyboardLayout);
    procedure SetLedColor(const AValue: TColor);
    procedure SetPressedColor(const AValue: TColor);
    procedure SetShowArrows(const AValue: Boolean);
    procedure SetShowFunctionKeys(const AValue: Boolean);
    procedure SetShowHangulKey(const AValue: Boolean);
    procedure SetShowInputBox(const AValue: Boolean);
    procedure SetShowKoreanLegend(const AValue: Boolean);
    procedure SetShowNavCluster(const AValue: Boolean);
    procedure SetSpecialKeyColor(const AValue: TColor);
    procedure SetSubTextColor(const AValue: TColor);
    procedure SetText(const AValue: string);
    procedure SetToggledColor(const AValue: TColor);
    procedure TextChanged;
    function  TotalLength: Integer;
    procedure UpdateLedTimer;
  protected
    procedure DoCancel; virtual;
    procedure DoConfirm; virtual;
    procedure DoKey(const AChar: Char); virtual;
    procedure DoLanguageChange; virtual;
    procedure DoTextChange; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    function  WantKeyDlgCode: Word; override;

    // IAccessibleControl — on-screen keyboard accessibility (root=urGroup, each key=urButton)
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
  strict private
    FWindowPosition: TKeyboardPosition;
    FWindowLeft: Integer;
    FWindowTop: Integer;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Shows the virtual keyboard in a modal window (TFramelessForm host) and takes input.
    /// Rounded corners, theme and DPI are handled automatically by TFramelessForm.</summary>
    /// <param name="AText">Text shown at first. Updated with the input when committed with Enter.</param>
    /// <param name="AWidth">Keyboard width (logical value). 0 or less uses the default 800.</param>
    /// <param name="AHeight">Keyboard height (logical value). 0 or less uses the default 376.</param>
    /// <returns>True if committed with Enter, False if canceled with ESC (AText is not changed).</returns>
    class function Execute(var AText: string; AWidth: Integer = 0; AHeight: Integer = 0): Boolean; overload;

    /// <summary>Makes the <c>Execute</c> window appear at screen coordinates (px)
    /// (<c>WindowPosition := kpCustom</c>). If the window leaves the work area of that monitor, it is pulled
    /// inside.</summary>
    procedure SetWindowPosition(ALeft, ATop: Integer);
    /// <summary>Where <c>Execute</c> shows the window. Set it in the <c>AConfig</c> callback. It means nothing for a
/// keyboard placed on a form.</summary>
    property WindowPosition: TKeyboardPosition read FWindowPosition write FWindowPosition;
    /// <summary>Left of the window (screen px) when <c>kpCustom</c>.</summary>
    property WindowLeft: Integer read FWindowLeft write FWindowLeft;
    /// <summary>Top of the window (screen px) when <c>kpCustom</c>.</summary>
    property WindowTop: Integer read FWindowTop write FWindowTop;

    /// <summary>Shows the virtual keyboard modally, giving a chance to configure the keyboard just before showing
/// it.</summary>
    /// <param name="AText">Text shown at first. Updated with the input when committed with Enter.</param>
    /// <param name="AConfig">Callback that receives the created keyboard and configures it (layout, language,
    ///   MaxLength and so on).
    /// <c>Text</c> is assigned after this call, so anything done to it here is overwritten.</param>
    /// <param name="AWidth">Keyboard width (logical value). 0 or less uses the default.</param>
    /// <param name="AHeight">Keyboard height (logical value). 0 or less uses the default.</param>
    /// <returns>True if committed with Enter, False if canceled with ESC (AText is not changed).</returns>
    /// <remarks>
    ///   This lets the caller carry its own state (digits only, maximum length, password character and so on) over
    ///   to the keyboard as is. Adding an argument per property would grow the signature with every new call site.
    /// </remarks>
    class function Execute(var AText: string; const AConfig: TProc<TVirtualKeyboard>;
      AWidth: Integer = 0; AHeight: Integer = 0): Boolean; overload;

    /// <summary>Currently entered text (including the character being composed).</summary>
    property Text: string read GetText write SetText;
  published
    /// <summary>English upper case lock (Caps Lock) state.</summary>
    property Caps: Boolean read FCapsLock write SetCaps default False;
    /// <summary>Whether to play a click sound on key clicks. The click is a short sound synthesized
/// internally.</summary>
    property ClickSound: Boolean read FClickSound write FClickSound default False;
    /// <summary>Group property of the keyboard colors (background, border, key face, text and so on). Any color that is
    /// clNone follows the corresponding theme token.</summary>
    property Colors: TVKColors read FColors;
    /// <summary>LED glow effect under the keycaps (default leNone=off). leReactive/leStatic use LedColor,
    /// leRainbow uses HSV rainbow colors by key position.</summary>
    property KeyLedEffect: TKeyLedEffect read FKeyLedEffect write SetKeyLedEffect default leNone;
    /// <summary>Keycap (button) rendering style. Default ksRealforce.</summary>
    property KeyStyle: TKeyStyle read FKeyStyle write SetKeyStyle default ksRealforce;
    /// <summary>Input language when the keyboard is first opened (default klKorean).</summary>
    property Language: TKeyboardLanguage read GetLanguage write SetLanguage default klKorean;
    /// <summary>Key arrangement layout (default kl87=ANSI TKL 87 keys).</summary>
    property Layout: TKeyboardLayout read FLayout write SetLayout default kl87;
    /// <summary>Time for the leReactive glow to go out completely after a click (milliseconds, default 350).</summary>
    property LedFadeMs: Integer read FLedFadeMs write FLedFadeMs default 350;
    /// <summary>Maximum number of characters that can be entered (including the one being composed). 0 means unlimited
/// (default).</summary>
    property MaxLength: Integer read FMaxLength write FMaxLength default 0;
    /// <summary>Password character of the input display. #0 means normal display.</summary>
    property PasswordChar: Char read FPasswordChar write FPasswordChar default #0;
    /// <summary>Group property of whether keys/areas are shown (arrow keys, function row, Korean/English key, input
    /// box, Korean legends, navigation cluster).</summary>
    property Visibility: TVKVisibility read FVisibility;

    /// <summary>Occurs when input is canceled with ESC.</summary>
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
    /// <summary>Occurs when input is committed with Enter.</summary>
    property OnEnter: TNotifyEvent read FOnEnter write FOnEnter;
    /// <summary>Occurs when one committed character is entered.</summary>
    property OnKey: TKeyboardKeyEvent read FOnKey write FOnKey;
    /// <summary>Occurs when the input language changes with the Korean/English key.</summary>
    property OnLanguageChange: TNotifyEvent read FOnLanguageChange write FOnLanguageChange;
    /// <summary>Occurs when the internal text changes.</summary>
    property OnTextChange: TNotifyEvent read FOnTextChange write FOnTextChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Edit,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.MMSystem,
  Vcl.WinForms,
  Vcl.Canvas,
  Vcl.Themes,
  Vcl.Style,
  Vcl.Forms;
{$ENDREGION}

const
  // Execute 모달 기본/최소 크기(96DPI 기준 논리값)
  DEF_FORM_W = 800;
  DEF_FORM_H = 376;
  MIN_FORM_W = 400;
  MIN_FORM_H = 188;

  // 유닛 그리드 상수
  FUNC_GAP = 0.25;       // kl87 함수행과 메인 블록 사이 세로 갭(행-피치 단위)
  INPUT_U = 1.5;         // 입력 상자 세로 크기(행-피치 단위)
  MAIN_BLOCK_U = 15.0;   // 메인 블록 폭(유닛) — 입력 상자 폭 정렬 기준

  // 한/영↔Alt 스왑 슬롯 표식. EnsureLayout 에서 ShowHangulKey 에 따라 역할을 바꾼다.
  HANSLOT_MARK = #1'HAN';

// 문자행 데이터(두 레이아웃 공용). 한글 자모는 기존 두벌식 매핑을 이식.
const
  NUM_CAP: array[0..12] of string = (
    '`', '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '-', '=');
  NUM_SHIFT: array[0..12] of string = (
    '~', '!', '@', '#', '$', '%', '^', '&', '*', '(', ')', '_', '+');

  Q_CAP: array[0..9] of string = ('Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P');
  Q_KOR: array[0..9] of string = ('ㅂ', 'ㅈ', 'ㄷ', 'ㄱ', 'ㅅ', 'ㅛ', 'ㅕ', 'ㅑ', 'ㅐ', 'ㅔ');
  Q_KSH: array[0..9] of string = ('ㅃ', 'ㅉ', 'ㄸ', 'ㄲ', 'ㅆ', '', '', '', 'ㅒ', 'ㅖ');

  A_CAP: array[0..8] of string = ('A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L');
  A_KOR: array[0..8] of string = ('ㅁ', 'ㄴ', 'ㅇ', 'ㄹ', 'ㅎ', 'ㅗ', 'ㅓ', 'ㅏ', 'ㅣ');

  Z_CAP: array[0..6] of string = ('Z', 'X', 'C', 'V', 'B', 'N', 'M');
  Z_KOR: array[0..6] of string = ('ㅋ', 'ㅌ', 'ㅊ', 'ㅍ', 'ㅠ', 'ㅜ', 'ㅡ');

  // kl87 함수행 F1~F12 의 유닛 X 좌표(그룹 갭 포함)
  FKEY_X: array[0..11] of Single = (2, 3, 4, 5, 6.5, 7.5, 8.5, 9.5, 11, 12, 13, 14);

// 프로세스 수명 동안 유지되는 두 레이아웃 키 테이블(initialization 에서 1회 구성)
var
  GKl87: TArray<TVKeyDef>;
  GCompact: TArray<TVKeyDef>;
  GNumpad: TArray<TVKeyDef>;

var
  // 합성된 클릭음 PCM 샘플 (프로세스 수명 동안 유지 — 재생 중 해제 방지)
  GClickPcm: TBytes;
  // 한 번만 열어두는 waveOut 디바이스 (기본 오디오 장치 변경 등으로 무효화되면 재오픈)
  GWaveOut: HWAVEOUT;
  // 재생 헤더 풀 — 연타 시 이전 소리를 중단시키지 않고 겹쳐 재생하기 위한 풀
  GWaveHeaders: array[0..7] of TWaveHdr;
  // '전부 사용중'(여유 헤더 없음) 연속 횟수 — 정상 연타면 곧 회수되나, 장치가 멈춰 헤더가
  // 영구 INQUEUE 로 고착되면 계속 증가한다. 임계 초과 시 장치를 재설정해 회복한다.
  GWaveBusySkips: Integer;

// 하나의 키 정의를 목록에 추가한다(유닛 좌표계)
procedure AddKey(AList: TList<TVKeyDef>; ARow: Integer; AX, AW: Single;
  AKind: TVKeyKind; AGroup: TVKeyGroup; const ACap, AShiftCap, AKor, AKorShift: string);
begin
  var LDef := Default(TVKeyDef);
  LDef.Row := ARow;
  LDef.X := AX;
  LDef.W := AW;
  LDef.Kind := AKind;
  LDef.Group := AGroup;
  LDef.Cap := ACap;
  LDef.ShiftCap := AShiftCap;
  LDef.Kor := AKor;
  LDef.KorShift := AKorShift;
  if (ACap <> '') and (ACap <> HANSLOT_MARK) then
  begin
    LDef.Code := Ord(ACap[1]);
  end
  else
  begin
    LDef.Code := 0;
  end;

  AList.Add(LDef);
end;

// kl87(ANSI TKL 87키)를 유닛 그리드로 구성한다
function BuildKl87: TArray<TVKeyDef>;
begin
  var LList := TList<TVKeyDef>.Create;
  try
    // 행0 — 함수행: Esc + F1~F12(그룹 갭) + PrtSc/ScrLk/Pause(내비 열)
    AddKey(LList, 0, 0, 1, vkkEsc, kgFunction, 'Esc', '', '', '');
    for var I := 0 to 11 do
    begin
      AddKey(LList, 0, FKEY_X[I], 1, vkkFunction, kgFunction, 'F' + IntToStr(I + 1), '', '', '');
    end;

    AddKey(LList, 0, 15.5, 1, vkkPrtSc, kgNav, 'PrtSc', '', '', '');
    AddKey(LList, 0, 16.5, 1, vkkScrLk, kgNav, 'ScrLk', '', '', '');
    AddKey(LList, 0, 17.5, 1, vkkPause, kgNav, 'Pause', '', '', '');

    // 행1 — 숫자행
    for var I := 0 to 12 do
    begin
      AddKey(LList, 1, I, 1, vkkChar, kgAlpha, NUM_CAP[I], NUM_SHIFT[I], '', '');
    end;

    AddKey(LList, 1, 13, 2, vkkBack, kgModifier, 'Back', '', '', '');
    AddKey(LList, 1, 15.5, 1, vkkInsert, kgNav, 'Ins', '', '', '');
    AddKey(LList, 1, 16.5, 1, vkkHome, kgNav, 'Home', '', '', '');
    AddKey(LList, 1, 17.5, 1, vkkPgUp, kgNav, 'PgUp', '', '', '');

    // 행2 — Tab + QWERTY + [ ] \
    AddKey(LList, 2, 0, 1.5, vkkTab, kgModifier, 'Tab', '', '', '');
    for var I := 0 to 9 do
    begin
      AddKey(LList, 2, 1.5 + I, 1, vkkChar, kgAlpha, Q_CAP[I], '', Q_KOR[I], Q_KSH[I]);
    end;

    AddKey(LList, 2, 11.5, 1, vkkChar, kgAlpha, '[', '{', '', '');
    AddKey(LList, 2, 12.5, 1, vkkChar, kgAlpha, ']', '}', '', '');
    AddKey(LList, 2, 13.5, 1.5, vkkChar, kgAlpha, '\', '|', '', '');
    AddKey(LList, 2, 15.5, 1, vkkDelete, kgNav, 'Del', '', '', '');
    AddKey(LList, 2, 16.5, 1, vkkEnd, kgNav, 'End', '', '', '');
    AddKey(LList, 2, 17.5, 1, vkkPgDn, kgNav, 'PgDn', '', '', '');

    // 행3 — Caps + ASDF + ; ' + Enter
    AddKey(LList, 3, 0, 1.75, vkkCaps, kgModifier, 'Caps', '', '', '');
    for var I := 0 to 8 do
    begin
      AddKey(LList, 3, 1.75 + I, 1, vkkChar, kgAlpha, A_CAP[I], '', A_KOR[I], '');
    end;

    AddKey(LList, 3, 10.75, 1, vkkChar, kgAlpha, ';', ':', '', '');
    AddKey(LList, 3, 11.75, 1, vkkChar, kgAlpha, '''', '"', '', '');
    AddKey(LList, 3, 12.75, 2.25, vkkEnter, kgModifier, 'Enter', '', '', '');

    // 행4 — Shift + ZXCV + , . / + Shift + ↑
    AddKey(LList, 4, 0, 2.25, vkkShift, kgModifier, 'Shift', '', '', '');
    for var I := 0 to 6 do
    begin
      AddKey(LList, 4, 2.25 + I, 1, vkkChar, kgAlpha, Z_CAP[I], '', Z_KOR[I], '');
    end;

    AddKey(LList, 4, 9.25, 1, vkkChar, kgAlpha, ',', '<', '', '');
    AddKey(LList, 4, 10.25, 1, vkkChar, kgAlpha, '.', '>', '', '');
    AddKey(LList, 4, 11.25, 1, vkkChar, kgAlpha, '/', '?', '', '');
    AddKey(LList, 4, 12.25, 2.75, vkkShift, kgModifier, 'Shift', '', '', '');
    AddKey(LList, 4, 16.5, 1, vkkUp, kgArrow, '↑', '', '', '');

    // 행5 — Ctrl Win Alt Space [Han/Alt] Win Menu Ctrl + ← ↓ →
    AddKey(LList, 5, 0, 1.25, vkkCtrl, kgModifier, 'Ctrl', '', '', '');
    AddKey(LList, 5, 1.25, 1.25, vkkWin, kgModifier, '⊞', '', '', '');
    AddKey(LList, 5, 2.5, 1.25, vkkAlt, kgModifier, 'Alt', '', '', '');
    AddKey(LList, 5, 3.75, 6.25, vkkSpace, kgModifier, '', '', '', '');
    AddKey(LList, 5, 10, 1.25, vkkHanEng, kgModifier, HANSLOT_MARK, '', '', '');
    AddKey(LList, 5, 11.25, 1.25, vkkWin, kgModifier, '⊞', '', '', '');
    AddKey(LList, 5, 12.5, 1.25, vkkMenu, kgModifier, '☰', '', '', '');
    AddKey(LList, 5, 13.75, 1.25, vkkCtrl, kgModifier, 'Ctrl', '', '', '');
    AddKey(LList, 5, 15.5, 1, vkkLeft, kgArrow, '←', '', '', '');
    AddKey(LList, 5, 16.5, 1, vkkDown, kgArrow, '↓', '', '', '');
    AddKey(LList, 5, 17.5, 1, vkkRight, kgArrow, '→', '', '', '');

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

// 컴팩트 레이아웃(기존 66키 상당)을 유닛 그리드로 재표현한다(동작 보존)
{ 숫자패드 — 4열 x 5행. 실제 키패드와 같은 배열(위쪽 NumLock 행, 오른쪽 세로 + 와 Enter).
  주의: 키 정의는 표가 단일 출처다. 렌더·히트테스트·크기 계산이 모두 이 표에서 나온다. }
function BuildNumpad: TArray<TVKeyDef>;
begin
  var LList := TList<TVKeyDef>.Create;
  try
    // 행0 — Esc · Back · / · *  (숫자패드 단독으로 쓰일 때 지우기 수단이 필요하다)
    AddKey(LList, 0, 0, 1, vkkEsc, kgModifier, 'Esc', '', '', '');
    AddKey(LList, 0, 1, 1, vkkBack, kgModifier, '←', '', '', '');
    AddKey(LList, 0, 2, 1, vkkChar, kgNumpad, '/', '', '', '');
    AddKey(LList, 0, 3, 1, vkkChar, kgNumpad, '*', '', '', '');

    // 행1 — 7 8 9 -
    AddKey(LList, 1, 0, 1, vkkChar, kgNumpad, '7', '', '', '');
    AddKey(LList, 1, 1, 1, vkkChar, kgNumpad, '8', '', '', '');
    AddKey(LList, 1, 2, 1, vkkChar, kgNumpad, '9', '', '', '');
    AddKey(LList, 1, 3, 1, vkkChar, kgNumpad, '-', '', '', '');

    // 행2 — 4 5 6 +(2u 세로)
    AddKey(LList, 2, 0, 1, vkkChar, kgNumpad, '4', '', '', '');
    AddKey(LList, 2, 1, 1, vkkChar, kgNumpad, '5', '', '', '');
    AddKey(LList, 2, 2, 1, vkkChar, kgNumpad, '6', '', '', '');
    AddKey(LList, 2, 3, 1, vkkChar, kgNumpad, '+', '', '', '');

    // 행3 — 1 2 3
    AddKey(LList, 3, 0, 1, vkkChar, kgNumpad, '1', '', '', '');
    AddKey(LList, 3, 1, 1, vkkChar, kgNumpad, '2', '', '', '');
    AddKey(LList, 3, 2, 1, vkkChar, kgNumpad, '3', '', '', '');
    AddKey(LList, 3, 3, 1, vkkEnter, kgModifier, 'Enter', '', '', '');

    // 행4 — 0(2u) . 
    AddKey(LList, 4, 0, 2, vkkChar, kgNumpad, '0', '', '', '');
    AddKey(LList, 4, 2, 1, vkkChar, kgNumpad, '.', '', '', '');
    AddKey(LList, 4, 3, 1, vkkChar, kgNumpad, '=', '', '', '');

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function BuildCompact: TArray<TVKeyDef>;
begin
  var LList := TList<TVKeyDef>.Create;
  try
    // 행0 — 내비 스트립(좌측): Home End Ins Del (ESC 는 숫자행으로 내려보냄)
    AddKey(LList, 0, 0, 1, vkkHome, kgNav, 'Home', '', '', '');
    AddKey(LList, 0, 1, 1, vkkEnd, kgNav, 'End', '', '', '');
    AddKey(LList, 0, 2, 1, vkkInsert, kgNav, 'Ins', '', '', '');
    AddKey(LList, 0, 3, 1, vkkDelete, kgNav, 'Del', '', '', '');

    // 행1 — Esc + 숫자행 + ←(Backspace 를 1u '←' 로 축소)
    AddKey(LList, 1, 0, 1, vkkEsc, kgModifier, 'Esc', '', '', '');
    for var I := 0 to 12 do
    begin
      AddKey(LList, 1, 1 + I, 1, vkkChar, kgAlpha, NUM_CAP[I], NUM_SHIFT[I], '', '');
    end;

    AddKey(LList, 1, 14, 1, vkkBack, kgModifier, '←', '', '', '');

    // 행2 — Tab + QWERTY + [ ] \
    AddKey(LList, 2, 0, 1.5, vkkTab, kgModifier, 'Tab', '', '', '');
    for var I := 0 to 9 do
    begin
      AddKey(LList, 2, 1.5 + I, 1, vkkChar, kgAlpha, Q_CAP[I], '', Q_KOR[I], Q_KSH[I]);
    end;

    AddKey(LList, 2, 11.5, 1, vkkChar, kgAlpha, '[', '{', '', '');
    AddKey(LList, 2, 12.5, 1, vkkChar, kgAlpha, ']', '}', '', '');
    AddKey(LList, 2, 13.5, 1.5, vkkChar, kgAlpha, '\', '|', '', '');

    // 행3 — Caps + ASDF + ; ' + Enter
    AddKey(LList, 3, 0, 1.75, vkkCaps, kgModifier, 'Caps', '', '', '');
    for var I := 0 to 8 do
    begin
      AddKey(LList, 3, 1.75 + I, 1, vkkChar, kgAlpha, A_CAP[I], '', A_KOR[I], '');
    end;

    AddKey(LList, 3, 10.75, 1, vkkChar, kgAlpha, ';', ':', '', '');
    AddKey(LList, 3, 11.75, 1, vkkChar, kgAlpha, '''', '"', '', '');
    AddKey(LList, 3, 12.75, 2.25, vkkEnter, kgModifier, 'Enter', '', '', '');

    // 행4 — Shift + ZXCV + , . / + 우측 Shift + ↑
    AddKey(LList, 4, 0, 2.25, vkkShift, kgModifier, 'Shift', '', '', '');
    for var I := 0 to 6 do
    begin
      AddKey(LList, 4, 2.25 + I, 1, vkkChar, kgAlpha, Z_CAP[I], '', Z_KOR[I], '');
    end;

    AddKey(LList, 4, 9.25, 1, vkkChar, kgAlpha, ',', '<', '', '');
    AddKey(LList, 4, 10.25, 1, vkkChar, kgAlpha, '.', '>', '', '');
    AddKey(LList, 4, 11.25, 1, vkkChar, kgAlpha, '/', '?', '', '');
    AddKey(LList, 4, 12.25, 1.75, vkkShift, kgModifier, 'Shift', '', '', '');
    AddKey(LList, 4, 14, 1, vkkUp, kgArrow, '↑', '', '', '');

    // 행5 — Ctrl Alt [Han/Alt] Space Alt Ctrl + ← ↓ → (우측 빈칸 없이 15u 를 채운다)
    AddKey(LList, 5, 0, 1.25, vkkCtrl, kgModifier, 'Ctrl', '', '', '');
    AddKey(LList, 5, 1.25, 1.25, vkkAlt, kgModifier, 'Alt', '', '', '');
    AddKey(LList, 5, 2.5, 1.25, vkkHanEng, kgModifier, HANSLOT_MARK, '', '', '');
    AddKey(LList, 5, 3.75, 5.5, vkkSpace, kgModifier, '', '', '', '');
    AddKey(LList, 5, 9.25, 1.25, vkkAlt, kgModifier, 'Alt', '', '', '');
    AddKey(LList, 5, 10.5, 1.5, vkkCtrl, kgModifier, 'Ctrl', '', '', '');
    AddKey(LList, 5, 12, 1, vkkLeft, kgArrow, '←', '', '', '');
    AddKey(LList, 5, 13, 1, vkkDown, kgArrow, '↓', '', '', '');
    AddKey(LList, 5, 14, 1, vkkRight, kgArrow, '→', '', '', '');

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

// 열어둔 waveOut 디바이스를 정리한다(재생 중단 → 준비된 헤더 해제 → 닫기 순서 준수).
// GWaveOut 을 0 으로 되돌려 다음 PlayClickSound 가 현재 기본 장치로 재오픈하게 한다.
procedure CloseWaveDevice;
begin
  if GWaveOut = 0 then
  begin
    Exit;
  end;

  waveOutReset(GWaveOut);
  for var I := Low(GWaveHeaders) to High(GWaveHeaders) do
  begin
    if (GWaveHeaders[I].dwFlags and WHDR_PREPARED) <> 0 then
    begin
      waveOutUnprepareHeader(GWaveOut, @GWaveHeaders[I], SizeOf(TWaveHdr));
    end;
  end;

  waveOutClose(GWaveOut);
  GWaveOut := 0;
  GWaveBusySkips := 0;
end;

// 짧은 클릭음을 메모리에서 합성해 waveOut 으로 비동기 재생한다 (리소스·파일 불필요)
// PlaySound 는 호출마다 디바이스를 새로 열고 이전 소리를 purge 하므로 연타 시 소리가 유실된다.
// 디바이스를 최초 1회만 열어두고 이후에는 waveOutWrite 로 재생만 큐잉해 유실을 방지한다.
// 기본 오디오 장치 변경 등으로 핸들이 무효화되면(write 실패 또는 헤더 영구 고착) 재오픈해 회복한다.
procedure PlayClickSound;
const
  SAMPLE_RATE = 44100;                              // 샘플레이트 (Hz)
  CLICK_MS = 28;                                    // 클릭음 길이 (밀리초)
begin
  // PCM 샘플 합성 (최초 1회) — 급감쇠 사인파, 기계식 키 클릭과 유사한 톤
  if Length(GClickPcm) = 0 then
  begin
    var LSampleCount := SAMPLE_RATE * CLICK_MS div 1000;
    SetLength(GClickPcm, LSampleCount * SizeOf(SmallInt));
    for var I := 0 to LSampleCount - 1 do
    begin
      var LTime := I / SAMPLE_RATE;
      var LSample := Round(32767 * 0.32 * Sin(2 * Pi * 1750 * LTime) * Exp(-LTime / 0.005));
      PSmallInt(@GClickPcm[I * SizeOf(SmallInt)])^ := SmallInt(LSample);
    end;
  end;

  // 디바이스 오픈 + 헤더 풀 준비 (최초 1회) — 실패하면 조용히 건너뛴다 (다음 호출에서 재시도)
  if GWaveOut = 0 then
  begin
    var LFormat := Default(TWaveFormatEx);
    LFormat.wFormatTag := WAVE_FORMAT_PCM;
    LFormat.nChannels := 1;
    LFormat.nSamplesPerSec := SAMPLE_RATE;
    LFormat.wBitsPerSample := 16;
    LFormat.nBlockAlign := LFormat.nChannels * LFormat.wBitsPerSample div 8;
    LFormat.nAvgBytesPerSec := LFormat.nSamplesPerSec * LFormat.nBlockAlign;
    if waveOutOpen(@GWaveOut, WAVE_MAPPER, @LFormat, 0, 0, CALLBACK_NULL) <> MMSYSERR_NOERROR then
    begin
      GWaveOut := 0;
      Exit;
    end;

    // 모든 헤더가 같은 PCM 버퍼를 가리킨다 (버퍼는 읽기 전용이므로 공유 가능)
    for var I := Low(GWaveHeaders) to High(GWaveHeaders) do
    begin
      GWaveHeaders[I] := Default(TWaveHdr);
      GWaveHeaders[I].lpData := PAnsiChar(@GClickPcm[0]);
      GWaveHeaders[I].dwBufferLength := Length(GClickPcm);
      waveOutPrepareHeader(GWaveOut, @GWaveHeaders[I], SizeOf(TWaveHdr));
    end;
  end;

  // 재생이 끝난(큐에 없는) 헤더를 찾아 큐잉한다.
  for var I := Low(GWaveHeaders) to High(GWaveHeaders) do
  begin
    if (GWaveHeaders[I].dwFlags and WHDR_INQUEUE) = 0 then
    begin
      // write 실패 = 장치 무효화(기본 오디오 장치 변경 등) → 정리 후 다음 클릭에서 재오픈해 회복.
      if waveOutWrite(GWaveOut, @GWaveHeaders[I], SizeOf(TWaveHdr)) <> MMSYSERR_NOERROR then
      begin
        CloseWaveDevice;
      end
      else
      begin
        GWaveBusySkips := 0;
      end;

      Exit;
    end;
  end;

  // 여유 헤더가 하나도 없음(전부 INQUEUE). 정상 연타면 ~28ms 안에 회수되지만, 장치가 멈춰
  // 헤더가 영구 INQUEUE 로 고착되면 계속 무음이 된다. 연속으로 '전부 사용중'이 임계를 넘으면
  // 장치를 재설정해 다음 클릭에서 재오픈되게 한다(정상 연타는 이 임계에 도달하지 않는다).
  Inc(GWaveBusySkips);
  if GWaveBusySkips >= 16 then
  begin
    CloseWaveDevice;
  end;
end;

// 폰트가 그릴 글자의 코드포인트에 한글/기호가 있으면 Malgun Gothic, 아니면 Segoe UI
function PickFont(const AText: string): string;
begin
  Result := 'Segoe UI';

  for var I := Low(AText) to High(AText) do
  begin
    if AText[I] > #127 then
    begin
      Result := 'Malgun Gothic';
      Break;
    end;
  end;
end;

// DrawTextRect/DrawText 는 '&' 를 가속키 접두어로 해석하므로 라벨의 '&' 는 이스케이프한다
function EscapeAmp(const AText: string): string;
begin
  Result := StringReplace(AText, '&', '&&', [rfReplaceAll]);
end;

// device px 를 D2D SetFont 가 받는 point 로 환산(클라이언트가 이미 DPI 반영, 96 기준 왕복)
function FontPt(APx: Single): Single;
begin
  Result := APx * 72 / 96;
end;

type
  // Execute 가 사용하는 모달 호스트 폼. 라운드코너·테마·DPI 는 TFramelessForm 이 담당한다.
  TVKHostForm = class(TFramelessForm)
  strict private
    FKeyboard: TVirtualKeyboard;
    procedure KeyboardCancel(ASender: TObject);
    procedure KeyboardEnter(ASender: TObject);
  public
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
    property Keyboard: TVirtualKeyboard read FKeyboard;
  end;

{$REGION 'TVKHostForm'}

constructor TVKHostForm.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  inherited CreateNew(AOwner, Dummy);

  Caption := SLang('virtualkeyboard.title');

  FKeyboard := TVirtualKeyboard.Create(Self);
  FKeyboard.Parent := ContentPanel;
  FKeyboard.Align := alClient;
  FKeyboard.Visibility.ShowInputBox := True;
  FKeyboard.OnEnter := KeyboardEnter;
  FKeyboard.OnCancel := KeyboardCancel;
end;

procedure TVKHostForm.KeyboardCancel(ASender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TVKHostForm.KeyboardEnter(ASender: TObject);
begin
  ModalResult := mrOk;
end;

{$ENDREGION}

{$REGION 'TVKColors'}

constructor TVKColors.Create(AKb: TVirtualKeyboard);
begin
  inherited Create(AKb);

  FKb := AKb;
end;

function TVKColors.GetBackgroundColor: TColor;
begin
  Result := FKb.FBackgroundColor;
end;

function TVKColors.GetBorderColor: TColor;
begin
  Result := FKb.FBorderColor;
end;

function TVKColors.GetHotColor: TColor;
begin
  Result := FKb.FHotColor;
end;

function TVKColors.GetKeyColor: TColor;
begin
  Result := FKb.FKeyColor;
end;

function TVKColors.GetKeyTextColor: TColor;
begin
  Result := FKb.FKeyTextColor;
end;

function TVKColors.GetLedColor: TColor;
begin
  Result := FKb.FLedColor;
end;

function TVKColors.GetPressedColor: TColor;
begin
  Result := FKb.FPressedColor;
end;

function TVKColors.GetSpecialKeyColor: TColor;
begin
  Result := FKb.FSpecialKeyColor;
end;

function TVKColors.GetSubTextColor: TColor;
begin
  Result := FKb.FSubTextColor;
end;

function TVKColors.GetToggledColor: TColor;
begin
  Result := FKb.FToggledColor;
end;

procedure TVKColors.SetBackgroundColor(const AValue: TColor);
begin
  FKb.SetBackgroundColor(AValue);
end;

procedure TVKColors.SetBorderColor(const AValue: TColor);
begin
  FKb.SetBorderColor(AValue);
end;

procedure TVKColors.SetHotColor(const AValue: TColor);
begin
  FKb.SetHotColor(AValue);
end;

procedure TVKColors.SetKeyColor(const AValue: TColor);
begin
  FKb.SetKeyColor(AValue);
end;

procedure TVKColors.SetKeyTextColor(const AValue: TColor);
begin
  FKb.SetKeyTextColor(AValue);
end;

procedure TVKColors.SetLedColor(const AValue: TColor);
begin
  FKb.SetLedColor(AValue);
end;

procedure TVKColors.SetPressedColor(const AValue: TColor);
begin
  FKb.SetPressedColor(AValue);
end;

procedure TVKColors.SetSpecialKeyColor(const AValue: TColor);
begin
  FKb.SetSpecialKeyColor(AValue);
end;

procedure TVKColors.SetSubTextColor(const AValue: TColor);
begin
  FKb.SetSubTextColor(AValue);
end;

procedure TVKColors.SetToggledColor(const AValue: TColor);
begin
  FKb.SetToggledColor(AValue);
end;

{$ENDREGION}

{$REGION 'TVKVisibility'}

constructor TVKVisibility.Create(AKb: TVirtualKeyboard);
begin
  inherited Create(AKb);

  FKb := AKb;
end;

function TVKVisibility.GetShowArrows: Boolean;
begin
  Result := FKb.FShowArrows;
end;

function TVKVisibility.GetShowFunctionKeys: Boolean;
begin
  Result := FKb.FShowFunctionKeys;
end;

function TVKVisibility.GetShowHangulKey: Boolean;
begin
  Result := FKb.FShowHangulKey;
end;

function TVKVisibility.GetShowInputBox: Boolean;
begin
  Result := FKb.FShowInputBox;
end;

function TVKVisibility.GetShowKoreanLegend: Boolean;
begin
  Result := FKb.FShowKoreanLegend;
end;

function TVKVisibility.GetShowNavCluster: Boolean;
begin
  Result := FKb.FShowNavCluster;
end;

procedure TVKVisibility.SetShowArrows(const AValue: Boolean);
begin
  FKb.SetShowArrows(AValue);
end;

procedure TVKVisibility.SetShowFunctionKeys(const AValue: Boolean);
begin
  FKb.SetShowFunctionKeys(AValue);
end;

procedure TVKVisibility.SetShowHangulKey(const AValue: Boolean);
begin
  FKb.SetShowHangulKey(AValue);
end;

procedure TVKVisibility.SetShowInputBox(const AValue: Boolean);
begin
  FKb.SetShowInputBox(AValue);
end;

procedure TVKVisibility.SetShowKoreanLegend(const AValue: Boolean);
begin
  FKb.SetShowKoreanLegend(AValue);
end;

procedure TVKVisibility.SetShowNavCluster(const AValue: Boolean);
begin
  FKb.SetShowNavCluster(AValue);
end;

{$ENDREGION}

{$REGION 'TVirtualKeyboard'}

constructor TVirtualKeyboard.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True;
  Width := DEF_FORM_W;
  Height := DEF_FORM_H;

  FBackgroundColor := clNone;
  FBorderColor := clNone;
  FCapsLock := False;
  FClickSound := False;
  FComposer := THangulComposer.Create;
  FHotColor := clNone;
  FHotIndex := -1;
  FKeyColor := clNone;
  FKeyLedEffect := leNone;
  FKeyStyle := ksRealforce;
  FKeyTextColor := clNone;
  FKorean := True;
  FLayout := kl87;
  FLedColor := clNone;
  FLedFadeMs := 350;
  FLedPhase := 0;

  // LED 글로우 애니메이션 타이머(reactive 감쇠·rainbow 위상 전진). 필요할 때만 Enabled.
  FLedTimer := TTimer.Create(Self);
  FLedTimer.Enabled := False;
  FLedTimer.Interval := 24;
  FLedTimer.OnTimer := LedTimerTick;

  FMaxLength := 0;
  FPasswordChar := #0;
  FPressedColor := clNone;
  FPressedIndex := -1;
  FShowArrows := True;
  FShowFunctionKeys := True;
  FShowHangulKey := True;
  FShowInputBox := False;
  FShowKoreanLegend := True;
  FShowNavCluster := True;
  FSpecialKeyColor := clNone;
  FSubTextColor := clNone;
  FToggledColor := clNone;

  // 색·표시 그룹 서브객체 — 위 F 필드/세터로 위임한다(자체 상태 없음).
  FColors := TVKColors.Create(Self);
  FVisibility := TVKVisibility.Create(Self);
end;

destructor TVirtualKeyboard.Destroy;
begin
  // 타이머를 먼저 멈추고 해제해 소멸 중 틱(Invalidate/글로우 접근)을 차단한다
  if Assigned(FLedTimer) then
  begin
    FLedTimer.Enabled := False;
  end;

  FreeAndNil(FLedTimer);
  FreeAndNil(FComposer);
  FreeAndNil(FColors);
  FreeAndNil(FVisibility);

  inherited Destroy;
end;

// 입력 상자 안의 클릭 X 좌표에서 가장 가까운 캐럿 위치를 구한다 (렌더 엔진과 같은 측정 사용)
function TVirtualKeyboard.CaretFromX(AX: Integer): Integer;
begin
  var LDisplay := MaskText(FText);
  Result := Length(LDisplay);

  if D2D = nil then
  begin
    Exit;
  end;

  EnsureLayout;

  var LPad := Round(FInputRect.Height * 0.2);
  D2D.SetFont('Malgun Gothic', FontPt(FInputRect.Height * 0.5));

  { 주의: 글자마다 접두 폭을 두 번씩 재던 자리 — 이모지 중간을 갈라 재 캐럿이 어긋났고,
    클릭 한 번에 레이아웃을 2N 개 만들었다. 캔버스가 히트테스트 한 번으로 답한다. }
  var LTarget := AX - (FInputRect.Left + LPad);
  Result := D2D.ColumnFromX(LDisplay, LTarget);
end;

// 입력된 텍스트와 조합 상태를 모두 지운다 (✕ 버튼)
procedure TVirtualKeyboard.ClearAll;
begin
  FComposer.Reset;
  FComposing := '';
  FText := '';
  FCaret := 0;
  TextChanged;
end;

procedure TVirtualKeyboard.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if (FHotIndex <> -1) or FClearHot then
  begin
    FHotIndex := -1;
    FClearHot := False;
    ChangeHotPart(NO_PART);
    Cursor := crDefault;
    Invalidate;
  end;
end;

// 표시/숨김이 바뀌면 LED 애니 타이머 상태를 재평가한다(숨김 시 유휴 CPU 0)
procedure TVirtualKeyboard.CMVisibleChanged(var AMsg: TMessage);
begin
  inherited;

  UpdateLedTimer;
end;

// 조합 중이던 글자를 확정 텍스트로 옮기고 조합 상태를 초기화한다
procedure TVirtualKeyboard.CommitComposition;
begin
  if FComposing <> '' then
  begin
    Insert(FComposing, FText, FCaret + 1);
    Inc(FCaret, Length(FComposing));
    FireKeys(FComposing);
    FComposing := '';
    TextChanged;
  end;

  FComposer.Reset;
end;

procedure TVirtualKeyboard.DoCancel;
begin
  if Assigned(FOnCancel) then
  begin
    FOnCancel(Self);
  end;
end;

procedure TVirtualKeyboard.DoConfirm;
begin
  if Assigned(FOnEnter) then
  begin
    FOnEnter(Self);
  end;
end;

procedure TVirtualKeyboard.DoKey(const AChar: Char);
begin
  if Assigned(FOnKey) then
  begin
    FOnKey(Self, AChar);
  end;
end;

procedure TVirtualKeyboard.DoLanguageChange;
begin
  if Assigned(FOnLanguageChange) then
  begin
    FOnLanguageChange(Self);
  end;
end;

procedure TVirtualKeyboard.DoTextChange;
begin
  if Assigned(FOnTextChange) then
  begin
    FOnTextChange(Self);
  end;
end;

// 입력 표시 상자: 확정 텍스트 + 조합 중 글자(반전) + 캐럿 + 전체 지움(✕) 버튼
procedure TVirtualKeyboard.DrawInput;
begin
  // 상자 배경·테두리
  D2D.FillRect(FInputRect, FrInputBg);
  D2D.DrawRect(FInputRect, FrBorder, 1.0, 1.0);

  var LPad := Round(FInputRect.Height * 0.2);

  // 전체 지움(✕) 버튼 — 상자 우측
  var LClearSize := Max(8, Round(FInputRect.Height * 0.32));
  var LClearLeft := FInputRect.Right - LPad - LClearSize;
  var LClearTop := FInputRect.Top + (FInputRect.Height - LClearSize) div 2;
  FClearRect := TRect.Create(LClearLeft, LClearTop, LClearLeft + LClearSize, LClearTop + LClearSize);

  var LClearColor := FrSubText;
  if FClearHot then
  begin
    LClearColor := FrKeyText;
  end;

  var LGap := LClearSize div 4;
  var LClearWidth: Single := Max(1, Round(FInputRect.Height * 0.03));
  D2D.DrawLine(FClearRect.Left + LGap, FClearRect.Top + LGap,
    FClearRect.Right - LGap, FClearRect.Bottom - LGap, LClearColor, 1.0, LClearWidth);
  D2D.DrawLine(FClearRect.Right - LGap, FClearRect.Top + LGap,
    FClearRect.Left + LGap, FClearRect.Bottom - LGap, LClearColor, 1.0, LClearWidth);

  // 텍스트 (암호 모드면 마스킹). 캐럿이 항상 보이도록 넘치면 왼쪽으로 스크롤
  D2D.SetFont('Malgun Gothic', FontPt(FInputRect.Height * 0.5));

  var LBefore := MaskText(Copy(FText, 1, FCaret));
  var LComp := MaskText(FComposing);
  var LAfter := MaskText(Copy(FText, FCaret + 1, MaxInt));

  var LTextLeft := FInputRect.Left + LPad;
  var LAvail := FClearRect.Left - LPad - LTextLeft;
  var LBeforeW := D2D.TextWidth(LBefore);
  var LCompW := D2D.TextWidth(LComp);
  var LOffset := Max(0, LBeforeW + LCompW - LAvail);

  var LTextH := D2D.TextHeight('가');
  var LTextY := FInputRect.Top + (FInputRect.Height - LTextH) div 2;
  var LX := LTextLeft - LOffset;

  D2D.PushClip(TRect.Create(LTextLeft, FInputRect.Top + 1, LTextLeft + LAvail + 1, FInputRect.Bottom - 1));
  try
    // 캐럿 앞 확정 텍스트
    D2D.DrawText(LBefore, LX, LTextY, FrKeyText);
    Inc(LX, LBeforeW);

    if LComp <> '' then
    begin
      // 조합 중 글자는 반전 블록으로 표시 (블록 자체가 캐럿 역할)
      D2D.FillRect(TRect.Create(LX, LTextY, LX + LCompW, LTextY + LTextH), FrKeyText);
      D2D.DrawText(LComp, LX, LTextY, FrInputBg);
      Inc(LX, LCompW);
    end
    else
    if Focused then
    begin
      { 조합 중이 아니면 세로선 캐럿.
        주의: <c>Focused</c> 로 막는다 — <b>항상</b> 그리면 포커스가 다른 컨트롤에 가 있어도
        캐럿이 남아, 지금 글자가 어디로 들어가는지 화면으로 알 수 없다. }
      var LCaretW := Max(1, Round(FInputRect.Height * 0.03));
      D2D.FillRect(TRect.Create(LX, FInputRect.Top + LPad, LX + LCaretW, FInputRect.Bottom - LPad), FrKeyText);
    end;

    // 캐럿 뒤 확정 텍스트
    D2D.DrawText(LAfter, LX, LTextY, FrKeyText);
  finally
    D2D.PopClip;
  end;
end;

procedure TVirtualKeyboard.DrawKey(AIndex: Integer);
begin
  var LDef := FVisible[AIndex];
  var LRect := KeyClientRect(AIndex);

  { 키 페이스 색 — hover 는 진행률만큼 물든다. "지금 그 키인가"로 보면 마우스가 이미
    옆 키로 옮겨간 키를 그릴 수 없어 빠지는 전환이 사라진다. 눌림은 즉시. }
  var LFace := BlendPartColor(KeyFace(LDef), FrHot, PartHoverAlpha(AIndex));

  if AIndex = FPressedIndex then
  begin
    LFace := FrPressed;
  end;

  // 키 페이스보다 먼저 방사형 글로우를 깔아 키캡 아래에서 빛이 새어나오는 느낌을 낸다
  DrawKeyGlow(AIndex, LRect);
  RenderKeyShape(LRect, LFace);
  DrawKeyLegend(LRect, LDef, LFace);
end;

// 키캡 아래 LED 글로우(중심 진하게 → 가장자리 투명). 효과별로 강도·색을 산출한다.
// 키 페이스를 그리기 전에 호출해야 페이스에 덮이지 않고 가장자리로 빛이 번진다.
procedure TVirtualKeyboard.DrawKeyGlow(AIndex: Integer; const ARect: TRect);
begin
  if FKeyLedEffect = leNone then
  begin
    Exit;
  end;

  var LCenterX := (ARect.Left + ARect.Right) div 2;
  var LCenterY := (ARect.Top + ARect.Bottom) div 2;

  var LIntensity: Single := 0;
  var LColor := FrLed;

  case FKeyLedEffect of
    leReactive:
      begin
        if (AIndex >= 0) and (AIndex < Length(FKeyGlow)) then
        begin
          LIntensity := FKeyGlow[AIndex];
        end;
      end;

    leStatic:
      begin
        LIntensity := 0.30;
      end;

    leRainbow:
      begin
        LIntensity := 0.40;
        // 키 중심 X 위치를 색상환에 매핑하고 위상(FLedPhase)만큼 흘려 무지개가 이동하게 한다
        var LHue := LCenterX / Max(1, ClientWidth) * 360 + FLedPhase;
        LColor := TColorArgb.FromHSV(LHue, 0.9, 1.0).ToColor;
      end;
  end;

  if LIntensity <= 0 then
  begin
    Exit;
  end;

  // 키 rect 를 살짝 부풀린 영역에 방사형 그라데이션(중심=강도, 가장자리=투명)을 채운다
  var LInflate := Max(1, Round(FUnitPx * 0.15));
  var LGlowRect := ARect;
  LGlowRect.Inflate(LInflate, LInflate);

  var LRadius := Min(ARect.Width, ARect.Height) * 0.7 + LInflate;

  var LStops: TArray<TGradientStop>;
  SetLength(LStops, 2);
  LStops[0].Color := LColor;
  LStops[0].Alpha := LIntensity;
  LStops[0].Offset := 0;
  LStops[1].Color := LColor;
  LStops[1].Alpha := 0;
  LStops[1].Offset := 1;

  D2D.FillRadialGradientEx(LGlowRect, LStops, Point(LCenterX, LCenterY), LRadius, LRadius);
end;

// 실제식 각인: 문자키는 4분면(부-Shift 좌상, 주 좌하, 한글주 우하, 한글부 우상),
// 특수/모디파이어는 중앙 라벨.
procedure TVirtualKeyboard.DrawKeyLegend(const ARect: TRect; const ADef: TVKeyDef; AFace: TColor);
begin
  var LPad := Max(2, Round(FUnitPx * 0.09));
  var LMainPx := FUnitPx * 0.28;   // 영문(주) — 좌상단, 한글보다 조금 큼
  var LKorPx := FUnitPx * 0.24;    // 한글 각인 — 시프트/일반 동일 크기
  var LSubPx := FUnitPx * 0.20;    // 숫자·기호 키의 시프트 기호(예 ! 위 / 1 아래)

  if ADef.Kind = vkkChar then
  begin
    var LMain := EscapeAmp(ADef.Cap);
    var LHasSub := ADef.ShiftCap <> '';
    var LHasKor := FShowKoreanLegend and (ADef.Kor <> '');

    // 단일 각인: 중앙 배치
    if (not LHasSub) and (not LHasKor) then
    begin
      D2D.SetFont(PickFont(LMain), FontPt(LMainPx));
      D2D.DrawTextRect(ARect, LMain, taCenter, FrKeyText, 1.0, 0);
      Exit;
    end;

    var LHalfX := ARect.Left + ARect.Width div 2;
    var LMidY := ARect.Top + ARect.Height div 2;

    // 한글 듀얼 각인: 영문(주)=좌상단, 한글 시프트=우상, 한글 일반=우하 (시프트/일반 동일 크기)
    if LHasKor then
    begin
      var LMainRect := TRect.Create(ARect.Left + LPad, ARect.Top + LPad, LHalfX, LMidY);
      D2D.SetFont(PickFont(LMain), FontPt(LMainPx));
      D2D.DrawTextRect(LMainRect, LMain, taLeftJustify, FrKeyText, 1.0, 0);

      if ADef.KorShift <> '' then
      begin
        var LKsRect := TRect.Create(LHalfX, ARect.Top + LPad, ARect.Right - LPad, LMidY);
        D2D.SetFont(PickFont(ADef.KorShift), FontPt(LKorPx));
        D2D.DrawTextRect(LKsRect, ADef.KorShift, taRightJustify, FrSubText, 1.0, 0);
      end;

      var LKorRect := TRect.Create(LHalfX, LMidY, ARect.Right - LPad, ARect.Bottom - LPad);
      D2D.SetFont(PickFont(ADef.Kor), FontPt(LKorPx));
      D2D.DrawTextRect(LKorRect, ADef.Kor, taRightJustify, FrKeyText, 1.0, 0);

      Exit;
    end;

    // 한글 없음(숫자/기호 키): 부 각인(Shift 기호) 상단, 주 각인 하단 — 실제 키보드식(예 ! 위 / 1 아래)
    if LHasSub then
    begin
      var LSubRect := TRect.Create(ARect.Left + LPad, ARect.Top + LPad, ARect.Right - LPad, LMidY);
      D2D.SetFont(PickFont(ADef.ShiftCap), FontPt(LSubPx));
      D2D.DrawTextRect(LSubRect, EscapeAmp(ADef.ShiftCap), taLeftJustify, FrSubText, 1.0, 0);

      var LNumRect := TRect.Create(ARect.Left + LPad, LMidY, ARect.Right - LPad, ARect.Bottom - LPad);
      D2D.SetFont(PickFont(LMain), FontPt(LMainPx));
      D2D.DrawTextRect(LNumRect, LMain, taLeftJustify, FrKeyText, 1.0, 0);
    end;

    Exit;
  end;

  // 특수/모디파이어 라벨 — 중앙
  if ADef.Cap = '' then
  begin
    Exit;
  end;

  var LLabelPx := FUnitPx * 0.26;
  if Length(ADef.Cap) > 3 then
  begin
    LLabelPx := FUnitPx * 0.20;
  end;

  { 켜진 키는 강조색 위에, 누르는 동안은 눌림 색 위에 글자가 놓인다. 글자색을 정해 두었으면 그대로 둔다. }
  var LLabelColor := FrKeyText;
  if IsToggledOn(ADef) and (FrKeyText = Theme('text')) then
  begin
    LLabelColor := TextColorOn(AFace);
  end;

  D2D.SetFont(PickFont(ADef.Cap), FontPt(LLabelPx));
  D2D.DrawTextRect(ARect, EscapeAmp(ADef.Cap), taCenter, LLabelColor, 1.0, 0);
end;

// 현재 옵션/레이아웃에서 가시 키를 필터링하고 유닛→px 스케일 메트릭을 산출한다
procedure TVirtualKeyboard.EnsureLayout;
begin
  var LSrc := GCompact;

  case FLayout of
    kl87:
      begin
        LSrc := GKl87;
      end;

    klNumpad:
      begin
        LSrc := GNumpad;
      end;
  end;

  var LList := TList<TVKeyDef>.Create;
  try
    var LMaxX: Single := 0;
    for var LDef in LSrc do
    begin
      if not IsKeyVisible(LDef) then
      begin
        Continue;
      end;

      var LKey := LDef;
      // 한/영↔Alt 스왑 슬롯: ShowHangulKey 에 따라 역할을 바꾼다(빈칸 방지)
      if LKey.Cap = HANSLOT_MARK then
      begin
        if FShowHangulKey then
        begin
          LKey.Kind := vkkHanEng;
          LKey.Cap := '한/영';
        end
        else
        begin
          LKey.Kind := vkkAlt;
          LKey.Cap := 'Alt';
        end;
      end;

      LList.Add(LKey);
      if LKey.X + LKey.W > LMaxX then
      begin
        LMaxX := LKey.X + LKey.W;
      end;
    end;

    FVisible := LList.ToArray;

    // 글로우 강도 배열을 가시 키 수에 맞춘다. 길이가 같으면(같은 옵션/레이아웃) 기존 강도를
    // 보존해 reactive 페이드가 끊기지 않게 하고, 달라질 때만 리사이즈(새 원소는 0으로 채워짐).
    if Length(FKeyGlow) <> Length(FVisible) then
    begin
      SetLength(FKeyGlow, Length(FVisible));
    end;

    var LTotalWidthU := LMaxX;
    var LInputU: Single := 0;
    if FShowInputBox then
    begin
      LInputU := INPUT_U;
    end;

    var LTotalRowsU := KeyRowsUnits + LInputU;
    if (LTotalWidthU <= 0) or (LTotalRowsU <= 0) then
    begin
      Exit;
    end;

    FUnitPx := Min(ClientWidth / LTotalWidthU, ClientHeight / LTotalRowsU);
    var LGridW := LTotalWidthU * FUnitPx;
    var LGridH := LTotalRowsU * FUnitPx;
    FOriginX := (ClientWidth - LGridW) / 2;
    var LTop := (ClientHeight - LGridH) / 2;
    FKeysTop := LTop + LInputU * FUnitPx;

    var LG := Max(1, Round(FUnitPx * 0.09));
    var LInputW := Min(MAIN_BLOCK_U, LTotalWidthU) * FUnitPx;
    FInputRect := TRect.Create(Round(FOriginX) + LG, Round(LTop) + LG,
      Round(FOriginX + LInputW) - LG, Round(FKeysTop) - LG);
  finally
    LList.Free;
  end;
end;

// 확정된 문자들을 하나씩 OnKey 로 알린다
procedure TVirtualKeyboard.FireKeys(const AText: string);
begin
  for var I := Low(AText) to High(AText) do
  begin
    DoKey(AText[I]);
  end;
end;

function TVirtualKeyboard.GetLanguage: TKeyboardLanguage;
begin
  if FKorean then
  begin
    Result := klKorean;
  end
  else
  begin
    Result := klEnglish;
  end;
end;

function TVirtualKeyboard.GetText: string;
begin
  // 조합 중인 글자도 입력된 것으로 취급한다
  Result := FText;
  Insert(FComposing, Result, FCaret + 1);
end;

procedure TVirtualKeyboard.HandleBackspace;
begin
  if FComposer.IsComposing then
  begin
    // 조합 중이면 자모 단위로 되돌린다
    FComposer.Backspace;
    FComposing := FComposer.Composing;
    TextChanged;
  end
  else
  if FCaret > 0 then
  begin
    Delete(FText, FCaret, 1);
    Dec(FCaret);
    TextChanged;
  end;
end;

// 탐색·삭제 키 처리 (가상 키와 물리 키 공용). 조합 중이던 글자는 먼저 확정된다
procedure TVirtualKeyboard.HandleNavKey(const AVk: Word);
begin
  CommitComposition;

  case AVk of
    VK_LEFT:
      begin
        FCaret := Max(0, FCaret - 1);
      end;

    VK_RIGHT:
      begin
        FCaret := Min(Length(FText), FCaret + 1);
      end;

    VK_HOME:
      begin
        FCaret := 0;
      end;

    VK_END:
      begin
        FCaret := Length(FText);
      end;

    VK_DELETE:
      begin
        if FCaret < Length(FText) then
        begin
          Delete(FText, FCaret + 1, 1);
          TextChanged;
        end;
      end;
  end;

  Invalidate;
end;

procedure TVirtualKeyboard.InputChar(const ADef: TVKeyDef);
begin
  // 한글 모드 + 한글 자모가 있는 키
  if FKorean and (ADef.Kor <> '') then
  begin
    var LJamo := ADef.Kor[1];
    if FShift and (ADef.KorShift <> '') then
    begin
      LJamo := ADef.KorShift[1];
    end;

    if FShift then
    begin
      FShift := False;
      Invalidate;
    end;

    if IsHangulJamo(LJamo) then
    begin
      InputJamo(LJamo);
    end
    else
    begin
      CommitComposition;
      InsertText(LJamo);
    end;

    Exit;
  end;

  // 영문/기호
  if ADef.Cap = '' then
  begin
    Exit;
  end;

  var LCh := ADef.Cap[1];
  // 각인은 대문자 알파벳으로 저장 — 기본 타이핑은 소문자
  if CharInSet(LCh, ['A'..'Z']) then
  begin
    LCh := Chr(Ord(LCh) + 32);
  end;

  var LOut := LCh;
  if FShift and (ADef.ShiftCap <> '') then
  begin
    LOut := ADef.ShiftCap[1];
  end
  else
  if CharInSet(LCh, ['a'..'z']) and (FShift xor FCapsLock) then
  begin
    LOut := UpCase(LCh);
  end;

  if FShift then
  begin
    FShift := False;
    Invalidate;
  end;

  CommitComposition;
  InsertText(LOut);
end;

procedure TVirtualKeyboard.InputJamo(const AJamo: Char);
begin
  // 새 글자를 시작할 자리가 없으면 입력을 무시한다
  if (FMaxLength > 0) and not FComposer.IsComposing and (TotalLength >= FMaxLength) then
  begin
    Exit;
  end;

  var LCommitted: string;
  var LComposing := FComposer.Feed(AJamo, LCommitted);

  // 조합 분리로 글자 수가 한도를 넘으면 새로 시작된 조합만 버린다 (기존 조합 확정분은 유지)
  if (FMaxLength > 0) and (Length(FText) + Length(LCommitted) + Length(LComposing) > FMaxLength) then
  begin
    FComposer.Reset;
    LComposing := '';
  end;

  // 확정분은 캐럿 위치의 확정 텍스트로 옮기고, 조합분은 반전 표시용으로 유지
  Insert(LCommitted, FText, FCaret + 1);
  Inc(FCaret, Length(LCommitted));
  FireKeys(LCommitted);
  FComposing := LComposing;
  TextChanged;
end;

// 캐럿 위치에 텍스트를 삽입한다 (호출 전 조합 확정 필요). MaxLength 초과분은 잘린다
procedure TVirtualKeyboard.InsertText(const AText: string);
begin
  var LText := AText;
  if FMaxLength > 0 then
  begin
    var LAvail := FMaxLength - TotalLength;
    if LAvail <= 0 then
    begin
      Exit;
    end;

    if Length(LText) > LAvail then
    begin
      SetLength(LText, LAvail);
    end;
  end;

  Insert(LText, FText, FCaret + 1);
  Inc(FCaret, Length(LText));
  FireKeys(LText);
  TextChanged;
end;

// 그룹 플래그(옵션)로 키 가시성을 판정. kl87 의 행0(함수행)은 ShowFunctionKeys 에 종속.
function TVirtualKeyboard.IsKeyVisible(const ADef: TVKeyDef): Boolean;
begin
  Result := True;

  if (FLayout = kl87) and (ADef.Row = 0) and (not FShowFunctionKeys) then
  begin
    Result := False;
    Exit;
  end;

  case ADef.Group of
    kgFunction:
      begin
        Result := FShowFunctionKeys;
      end;

    kgNav:
      begin
        Result := FShowNavCluster;
      end;

    kgArrow:
      begin
        Result := FShowArrows;
      end;

    kgHangul:
      begin
        Result := FShowHangulKey;
      end;
  end;
end;

function TVirtualKeyboard.KeyAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to Length(FVisible) - 1 do
  begin
    if KeyClientRect(I).Contains(Point(AX, AY)) then
    begin
      Result := I;
      Break;
    end;
  end;
end;

// 물리 키보드 탐색·삭제 키 (마우스 전용 도구지만 물리 입력도 보조 지원)
procedure TVirtualKeyboard.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);

  case Key of
    VK_LEFT, VK_RIGHT, VK_HOME, VK_END, VK_DELETE:
      begin
        HandleNavKey(Key);
      end;
  end;
end;

// 켜져 있는 Shift·Caps·한영 키인지
function TVirtualKeyboard.IsToggledOn(const ADef: TVKeyDef): Boolean;
begin
  Result := ((ADef.Kind = vkkShift) and FShift) or ((ADef.Kind = vkkCaps) and FCapsLock) or
    ((ADef.Kind = vkkHanEng) and FKorean);
end;

// 키의 현재 면 색상: 문자키=밝은 그레이, 특수/모디파이어=짙은 그레이(투톤), 토글=강조색
function TVirtualKeyboard.KeyFace(const ADef: TVKeyDef): TColor;
begin
  if ADef.Kind = vkkChar then
  begin
    Result := FrKeyFace;
  end
  else
  begin
    Result := FrSpecial;
  end;

  if IsToggledOn(ADef) then
  begin
    Result := FrToggled;
  end;
end;

// 물리 키보드 문자 입력 (조합 오토마타를 거치지 않고 문자 그대로 삽입)
procedure TVirtualKeyboard.KeyPress(var Key: Char);
begin
  inherited KeyPress(Key);

  if Key = #13 then
  begin
    CommitComposition;
    DoConfirm;
  end
  else
  if Key = #27 then
  begin
    DoCancel;
  end
  else
  if Key = #8 then
  begin
    HandleBackspace;
  end
  else
  if Key >= ' ' then
  begin
    CommitComposition;
    InsertText(Key);
  end;

  Key := #0;
end;

// UIA 접근성 이름용 라벨
function TVirtualKeyboard.KeyLabel(AIndex: Integer): string;
begin
  Result := FVisible[AIndex].Cap;
end;

// 현재 옵션에서 키 영역 세로 크기(행-피치 단위)
function TVirtualKeyboard.KeyRowsUnits: Single;
begin
  { 숫자패드는 5행 고정 — 함수행·갭 개념이 없다. }
  if FLayout = klNumpad then
  begin
    Exit(5);
  end;

  if FLayout = kl87 then
  begin
    if FShowFunctionKeys then
    begin
      Result := 6 + FUNC_GAP;
    end
    else
    begin
      Result := 5;
    end;
  end
  else
  begin
    Result := 6;
  end;
end;

// 가시 키 AIndex 의 현재 화면 사각형(컨트롤 클라이언트 좌표계, px). 유닛→px + 키 간 갭 반영.
function TVirtualKeyboard.KeyClientRect(AIndex: Integer): TRect;
begin
  var LDef := FVisible[AIndex];
  var LGap := Max(1, Round(FUnitPx * 0.09));
  var LHalf := LGap div 2;
  var LRowTop := RowTopUnits(LDef.Row);

  Result := TRect.Create(
    Round(FOriginX + LDef.X * FUnitPx) + LHalf,
    Round(FKeysTop + LRowTop * FUnitPx) + LHalf,
    Round(FOriginX + (LDef.X + LDef.W) * FUnitPx) - (LGap - LHalf),
    Round(FKeysTop + (LRowTop + 1) * FUnitPx) - (LGap - LHalf));
end;

// LED 애니메이션 1틱: reactive 는 각 글로우를 감쇠(모두 0 이면 타이머 정지), rainbow 는 위상 전진
procedure TVirtualKeyboard.LedTimerTick(ASender: TObject);
begin
  case FKeyLedEffect of
    leReactive:
      begin
        // 한 틱당 감쇠량 = 틱 간격 / 총 페이드 시간. 모든 글로우가 0 이 되면 타이머를 끈다.
        var LDecay := FLedTimer.Interval / Max(1, FLedFadeMs);
        var LAny := False;
        for var I := 0 to Length(FKeyGlow) - 1 do
        begin
          if FKeyGlow[I] > 0 then
          begin
            FKeyGlow[I] := Max(0, FKeyGlow[I] - LDecay);
            if FKeyGlow[I] > 0 then
            begin
              LAny := True;
            end;
          end;
        end;

        Invalidate;
        if not LAny then
        begin
          FLedTimer.Enabled := False;
        end;
      end;

    leRainbow:
      begin
        // 위상을 전진(약 0.72°/틱 → 24ms 간격에서 약 30°/초, 한 바퀴 ~12초)
        FLedPhase := FLedPhase + FLedTimer.Interval * 0.03;
        if FLedPhase >= 360 then
        begin
          FLedPhase := FLedPhase - 360;
        end;

        Invalidate;
      end;
  end;
end;

// 암호 모드(PasswordChar 지정)면 문자를 마스킹해서 표시한다
function TVirtualKeyboard.MaskText(const AText: string): string;
begin
  if FPasswordChar = #0 then
  begin
    Result := AText;
  end
  else
  begin
    Result := StringOfChar(FPasswordChar, Length(AText));
  end;
end;

procedure TVirtualKeyboard.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseDown(AButton, AShift, AX, AY);

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  EnsureLayout;

  // 전체 지움(✕) 버튼
  if FShowInputBox and FClearRect.Contains(Point(AX, AY)) then
  begin
    if FClickSound then
    begin
      PlayClickSound;
    end;

    ClearAll;
    Exit;
  end;

  // 입력 상자 클릭 → 캐럿 이동 (조합 중이던 글자는 확정)
  if FShowInputBox and FInputRect.Contains(Point(AX, AY)) then
  begin
    CommitComposition;
    FCaret := CaretFromX(AX);
    Invalidate;
    Exit;
  end;

  var LIndex := KeyAtPos(AX, AY);
  if LIndex >= 0 then
  begin
    FPressedIndex := LIndex;
    Invalidate;
    PressKey(LIndex);
  end;
end;

procedure TVirtualKeyboard.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseMove(AShift, AX, AY);

  EnsureLayout;

  var LIndex := KeyAtPos(AX, AY);
  var LClearHot := FShowInputBox and FClearRect.Contains(Point(AX, AY));
  if (LIndex <> FHotIndex) or (LClearHot <> FClearHot) then
  begin
    FHotIndex := LIndex;
    FClearHot := LClearHot;
    ChangeHotPart(LIndex);   { 키 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    if FClearHot then
    begin
      Cursor := crHandPoint;
    end
    else
    begin
      Cursor := crDefault;
    end;

    Invalidate;
  end;
end;

procedure TVirtualKeyboard.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseUp(AButton, AShift, AX, AY);

  if FPressedIndex <> -1 then
  begin
    FPressedIndex := -1;
    Invalidate;
  end;
end;

function TVirtualKeyboard.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·굵기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TVirtualKeyboard.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ResolveColors;
  EnsureLayout;
  D2D.Clear(FrBg);

  if FShowInputBox then
  begin
    DrawInput;
  end;

  for var I := 0 to Length(FVisible) - 1 do
  begin
    DrawKey(I);
  end;
end;

procedure TVirtualKeyboard.PressKey(AIndex: Integer);
begin
  if FClickSound then
  begin
    PlayClickSound;
  end;

  // reactive 효과: 눌린 키의 글로우를 최대로 켜고 감쇠 타이머를 가동한다
  if (FKeyLedEffect = leReactive) and (AIndex >= 0) and (AIndex < Length(FKeyGlow)) then
  begin
    FKeyGlow[AIndex] := 1.0;
    UpdateLedTimer;
    Invalidate;
  end;

  var LDef := FVisible[AIndex];
  case LDef.Kind of
    vkkChar:
      begin
        InputChar(LDef);
      end;

    vkkBack:
      begin
        HandleBackspace;
      end;

    vkkEnter:
      begin
        CommitComposition;
        DoConfirm;
      end;

    vkkEsc:
      begin
        DoCancel;
      end;

    vkkShift:
      begin
        FShift := not FShift;
        Invalidate;
      end;

    vkkCaps:
      begin
        FCapsLock := not FCapsLock;
        Invalidate;
      end;

    vkkHanEng:
      begin
        CommitComposition;
        FKorean := not FKorean;
        DoLanguageChange;
        Invalidate;
      end;

    vkkSpace:
      begin
        CommitComposition;
        InsertText(' ');
      end;

    vkkTab:
      begin
        CommitComposition;
      end;

    vkkHome, vkkEnd, vkkDelete, vkkLeft, vkkRight:
      begin
        var LVk: Word := VK_HOME;
        case LDef.Kind of
          vkkEnd:    LVk := VK_END;
          vkkDelete: LVk := VK_DELETE;
          vkkLeft:   LVk := VK_LEFT;
          vkkRight:  LVk := VK_RIGHT;
        end;

        HandleNavKey(LVk);
      end;

    vkkInsert, vkkUp, vkkDown, vkkPgUp, vkkPgDn:
      begin
        // 한 줄 입력에서는 의미가 없다 — 조합 중이던 글자만 확정
        CommitComposition;
      end;

    vkkCtrl, vkkAlt, vkkWin, vkkMenu, vkkFunction, vkkPrtSc, vkkScrLk, vkkPause:
      begin
        // 단독 입력 도구에서는 의미가 없어 동작하지 않는다 (표시용)
      end;
  end;
end;

// 스타일별 키캡 채움·하이라이트·테두리. AFace 는 이미 상태(hot/pressed/toggled)가 반영된 면 색.
procedure TVirtualKeyboard.RenderKeyShape(const ARect: TRect; AFace: TColor);
begin
  var LR := Max(2, Round(FUnitPx * 0.11));

  case FKeyStyle of
    ksFlat:
      begin
        D2D.FillRoundRect(ARect, LR, AFace);
        D2D.DrawRoundRectOutline(ARect, LR, FrBorder, 1.0, 1.0);
      end;

    ksSoft:
      begin
        D2D.FillRoundRect(ARect, LR, AFace);
        var LTop := TRect.Create(ARect.Left, ARect.Top, ARect.Right, ARect.Top + ARect.Height div 2);
        D2D.FillGradientRoundRect(LTop, LR, AFace.AdjustBrightness(14), AFace, True, 0.55);
      end;

    ksRealforce:
      begin
        // 하단 미세 섀도 림
        var LShadow := TRect.Create(ARect.Left, ARect.Top + Max(1, Round(FUnitPx * 0.04)), ARect.Right, ARect.Bottom);
        D2D.FillRoundRect(LShadow, LR, AFace.AdjustBrightness(-16));

        // 키캡: 상단 곡면 하이라이트(위 밝고 아래 살짝 짙게)
        var LCap := TRect.Create(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom - Max(1, Round(FUnitPx * 0.05)));
        D2D.FillGradientRoundRect(LCap, LR, AFace.AdjustBrightness(10), AFace.AdjustBrightness(-3), True);
      end;

    ks3D:
      begin
        D2D.FillRoundRect(ARect, LR, AFace);
        D2D.DrawLine(ARect.Left + LR, ARect.Top + 1, ARect.Right - LR, ARect.Top + 1,
          AFace.AdjustBrightness(28), 1.0, 1.5);
        D2D.DrawLine(ARect.Left + LR, ARect.Bottom - 1, ARect.Right - LR, ARect.Bottom - 1,
          AFace.AdjustBrightness(-28), 1.0, 1.5);
        D2D.DrawRoundRectOutline(ARect, LR, FrBorder, 1.0, 1.0);
      end;

    ksMinimal:
      begin
        D2D.FillRoundRect(ARect, LR, AFace);
      end;
  end;
end;

// published 색을 테마 토큰으로 해석해 페인트용 캐시 필드에 저장한다
procedure TVirtualKeyboard.ResolveColors;
begin
  { 캐스케이드(본체/::key/::chip/::accessory/::box) > 프로퍼티(기존 escape hatch) > 테마
    리터럴 순. 캐스케이드·프로퍼티 둘 다 미지정이면 기존 렌더와 완전히 동일(회귀 0).
    키캡은 상태별로 같은 ::key 파트를 재사용한다 — 누름=pressed, 호버=hover, 토글=checked
    (MonthCalendar/Scheduler 가 "달성/현재"에 ssChecked 를 쓰는 것과 같은 매핑). }
  var LBodyStyle := ResolvedStyle(ssNormal);
  if not ResolveStyleColor(PickColor(LBodyStyle.Bg, FBackgroundColor), Theme('panel.bg'), FrBg) then
  begin
    FrBg := ParentBgColor;
  end;

  ResolveStyleColor(PickColor(LBodyStyle.BorderColor, FBorderColor), Theme('border'), FrBorder);

  var LKeyNormal := ResolvedPartStyle('key', ssNormal);
  var LKeyHover := ResolvedPartStyle('key', ssHover);
  var LKeyPressed := ResolvedPartStyle('key', ssPressed);
  var LKeyChecked := ResolvedPartStyle('key', ssChecked);

  ResolveStyleColor(PickColor(LKeyHover.Bg, FHotColor), Theme('button.hover'), FrHot);
  ResolveStyleColor(PickColor(LKeyNormal.Bg, FKeyColor), Theme('button.bg'), FrKeyFace);
  ResolveStyleColor(PickColor(LKeyNormal.Fg, FKeyTextColor), Theme('text'), FrKeyText);
  ResolveStyleColor(PickColor(ResolvedPartStyle('chip', ssNormal).Bg, FLedColor), Theme('accent'), FrLed);
  ResolveStyleColor(PickColor(LKeyPressed.Bg, FPressedColor), Theme('button.pressed'), FrPressed);
  { 특수키(Enter/Space 등) 배경은 상태 축이 아니라 키 "종류" 축이라 상태 캐스케이드로
    자연스럽게 표현되지 않는다 — 프로퍼티 폴백만 유지. }
  ResolveStyleColor(FSpecialKeyColor, Theme('bg.tertiary'), FrSpecial);
  ResolveStyleColor(PickColor(ResolvedPartStyle('accessory', ssNormal).Fg, FSubTextColor), Theme('text.secondary'), FrSubText);
  ResolveStyleColor(PickColor(LKeyChecked.Bg, FToggledColor), Theme('accent'), FrToggled);
  ResolveStyleColor(ResolvedPartStyle('box', ssNormal).Bg, Theme('bg.input'), FrInputBg);
end;

// 행 인덱스 → 키 영역 상단 오프셋(행-피치 단위). kl87 함수행 갭·함수행 숨김을 반영.
function TVirtualKeyboard.RowTopUnits(ARow: Integer): Single;
begin
  if FLayout = klNumpad then
  begin
    Exit(ARow);
  end;

  if FLayout = kl87 then
  begin
    if FShowFunctionKeys then
    begin
      if ARow = 0 then
      begin
        Result := 0;
      end
      else
      begin
        Result := ARow + FUNC_GAP;
      end;
    end
    else
    begin
      Result := ARow - 1;
    end;
  end
  else
  begin
    Result := ARow;
  end;
end;

procedure TVirtualKeyboard.SetBackgroundColor(const AValue: TColor);
begin
  SetColorProp(FBackgroundColor, AValue);
end;

procedure TVirtualKeyboard.SetBoolProp(var AField: Boolean; const AValue: Boolean);
begin
  if AField <> AValue then
  begin
    AField := AValue;
    Invalidate;
  end;
end;

procedure TVirtualKeyboard.SetBorderColor(const AValue: TColor);
begin
  SetColorProp(FBorderColor, AValue);
end;

procedure TVirtualKeyboard.SetCaps(const AValue: Boolean);
begin
  SetBoolProp(FCapsLock, AValue);
end;

procedure TVirtualKeyboard.SetColorProp(var AField: TColor; const AValue: TColor);
begin
  if AField <> AValue then
  begin
    AField := AValue;
    Invalidate;
  end;
end;

procedure TVirtualKeyboard.SetHotColor(const AValue: TColor);
begin
  SetColorProp(FHotColor, AValue);
end;

procedure TVirtualKeyboard.SetKeyColor(const AValue: TColor);
begin
  SetColorProp(FKeyColor, AValue);
end;

procedure TVirtualKeyboard.SetKeyLedEffect(const AValue: TKeyLedEffect);
begin
  if FKeyLedEffect <> AValue then
  begin
    FKeyLedEffect := AValue;

    // 효과 전환 시 reactive 잔여 글로우를 초기화하고 타이머 상태를 재평가한다
    for var I := 0 to Length(FKeyGlow) - 1 do
    begin
      FKeyGlow[I] := 0;
    end;

    UpdateLedTimer;
    Invalidate;
  end;
end;

procedure TVirtualKeyboard.SetKeyStyle(const AValue: TKeyStyle);
begin
  if FKeyStyle <> AValue then
  begin
    FKeyStyle := AValue;
    Invalidate;
  end;
end;

procedure TVirtualKeyboard.SetKeyTextColor(const AValue: TColor);
begin
  SetColorProp(FKeyTextColor, AValue);
end;

procedure TVirtualKeyboard.SetLanguage(const AValue: TKeyboardLanguage);
begin
  var LKorean := AValue = klKorean;
  if FKorean <> LKorean then
  begin
    CommitComposition;
    FKorean := LKorean;
    DoLanguageChange;
    Invalidate;
  end;
end;

procedure TVirtualKeyboard.SetLayout(const AValue: TKeyboardLayout);
begin
  if FLayout <> AValue then
  begin
    FLayout := AValue;
    FHotIndex := -1;
    FPressedIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TVirtualKeyboard.SetLedColor(const AValue: TColor);
begin
  SetColorProp(FLedColor, AValue);
end;

procedure TVirtualKeyboard.SetPressedColor(const AValue: TColor);
begin
  SetColorProp(FPressedColor, AValue);
end;

procedure TVirtualKeyboard.SetShowArrows(const AValue: Boolean);
begin
  SetBoolProp(FShowArrows, AValue);
end;

procedure TVirtualKeyboard.SetShowFunctionKeys(const AValue: Boolean);
begin
  SetBoolProp(FShowFunctionKeys, AValue);
end;

procedure TVirtualKeyboard.SetShowHangulKey(const AValue: Boolean);
begin
  SetBoolProp(FShowHangulKey, AValue);
end;

procedure TVirtualKeyboard.SetShowInputBox(const AValue: Boolean);
begin
  SetBoolProp(FShowInputBox, AValue);
end;

procedure TVirtualKeyboard.SetShowKoreanLegend(const AValue: Boolean);
begin
  SetBoolProp(FShowKoreanLegend, AValue);
end;

procedure TVirtualKeyboard.SetShowNavCluster(const AValue: Boolean);
begin
  SetBoolProp(FShowNavCluster, AValue);
end;

procedure TVirtualKeyboard.SetSpecialKeyColor(const AValue: TColor);
begin
  SetColorProp(FSpecialKeyColor, AValue);
end;

procedure TVirtualKeyboard.SetSubTextColor(const AValue: TColor);
begin
  SetColorProp(FSubTextColor, AValue);
end;

procedure TVirtualKeyboard.SetText(const AValue: string);
begin
  FComposer.Reset;
  FComposing := '';
  FText := AValue;
  if (FMaxLength > 0) and (Length(FText) > FMaxLength) then
  begin
    SetLength(FText, FMaxLength);
  end;

  FCaret := Length(FText);
  TextChanged;
end;

procedure TVirtualKeyboard.SetToggledColor(const AValue: TColor);
begin
  SetColorProp(FToggledColor, AValue);
end;

// 텍스트 변경 공통 처리 — 재도색 + OnTextChange
procedure TVirtualKeyboard.TextChanged;
begin
  Invalidate;
  DoTextChange;
end;

// 현재 입력된 총 글자 수 (조합 중인 글자 포함)
function TVirtualKeyboard.TotalLength: Integer;
begin
  Result := Length(FText) + Length(FComposing);
end;

// 현재 효과·상태에 맞춰 LED 애니 타이머를 켜거나 끈다(유휴 시 CPU 0 보장).
// reactive 는 켜진 글로우가 하나라도 있을 때만, rainbow 는 컨트롤이 보일 때만 가동한다.
procedure TVirtualKeyboard.UpdateLedTimer;
begin
  if not Assigned(FLedTimer) then
  begin
    Exit;
  end;

  var LWant := False;

  case FKeyLedEffect of
    leReactive:
      begin
        for var I := 0 to Length(FKeyGlow) - 1 do
        begin
          if FKeyGlow[I] > 0 then
          begin
            LWant := True;
            Break;
          end;
        end;
      end;

    leRainbow:
      begin
        LWant := Visible;
      end;
  end;

  FLedTimer.Enabled := LWant;
end;

function TVirtualKeyboard.WantKeyDlgCode: Word;
begin
  // 화살표/문자/Enter/ESC 를 폼 네비게이션에 빼앗기지 않고 직접 처리한다
  Result := DLGC_WANTARROWS or DLGC_WANTCHARS or DLGC_WANTALLKEYS;
end;

{$REGION 'IAccessibleControl'}

function TVirtualKeyboard.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TVirtualKeyboard.UIAName: string;
begin
  Result := 'Virtual Keyboard';
end;

function TVirtualKeyboard.UIAValue: string;
begin
  Result := GetText;
end;

function TVirtualKeyboard.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TVirtualKeyboard.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TVirtualKeyboard.UIAInvoke;
begin
  // 루트 자체는 호출 동작이 없다
end;

function TVirtualKeyboard.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TVirtualKeyboard.UIAToggle;
begin
  // 루트는 토글 동작이 없다
end;

function TVirtualKeyboard.UIAReadOnly: Boolean;
begin
  Result := False;
end;

procedure TVirtualKeyboard.UIASetValue(const AValue: string);
begin
  Text := AValue;
end;

function TVirtualKeyboard.UIAElements: TUIAElements;
begin
  EnsureLayout;

  SetLength(Result, Length(FVisible));
  for var I := 0 to Length(FVisible) - 1 do
  begin
    Result[I].Id := I;
    { 주의: ParentId 를 반드시 -1 로 준다. 프로바이더는 <c>ParentId &lt; 0</c> 인 요소만 최상위
      자식으로 노출하는데, 레코드를 SetLength 로 만들면 0 으로 초기화돼 <b>키가 하나도
      접근성 트리에 나오지 않는다</b>(스크린 리더·자동화가 키보드를 통째로 못 본다).
      UI 자동화 테스트가 잡아냈다 — 전수 확인 결과 이 유닛만 빠져 있었다. }
    Result[I].ParentId := -1;
    Result[I].Role := urButton;
    Result[I].Name := KeyLabel(I);
    { 주의: 프래그먼트 Bounds 는 <b>스크린</b> 좌표 규약이다(get_BoundingRectangle 참조).
      KeyClientRect 는 클라이언트 좌표다(이름이 KeyScreenRect 였을 때 이 변환이 빠져 있었다) —
      안 하면 자동화·스크린 리더가 창 왼쪽 위 엉뚱한 지점을 키로 지목한다. }
    var LRect := KeyClientRect(I);
    Result[I].Bounds := TRect.Create(ClientToScreen(LRect.TopLeft), ClientToScreen(LRect.BottomRight));
    Result[I].Patterns := [upInvoke];
    Result[I].Enabled := Enabled;
  end;
end;

procedure TVirtualKeyboard.UIAElementInvoke(const AId: Integer);
begin
  if (AId >= 0) and (AId < Length(FVisible)) then
  begin
    FPressedIndex := AId;
    PressKey(AId);
    FPressedIndex := -1;
    Invalidate;
  end;
end;

procedure TVirtualKeyboard.UIAElementSelect(const AId: Integer);
begin
  // 키는 선택 개념이 없다
end;

procedure TVirtualKeyboard.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 키는 확장 개념이 없다
end;

function TVirtualKeyboard.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TVirtualKeyboard.UIASelectSelf;
begin
  // 선택 개념 없음
end;

procedure TVirtualKeyboard.UIAElementToggle(const AId: Integer);
begin
  // 키는 토글 개념이 없다
end;

function TVirtualKeyboard.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TVirtualKeyboard.UIARangeSetValue(const AValue: Double);
begin
  // 범위 개념 없음
end;

function TVirtualKeyboard.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TVirtualKeyboard.UIAExpandSelf(const AExpand: Boolean);
begin
  // 확장 개념 없음
end;

{$ENDREGION}

class function TVirtualKeyboard.Execute(var AText: string; AWidth, AHeight: Integer): Boolean;
begin
  Result := Execute(AText, nil, AWidth, AHeight);
end;

procedure TVirtualKeyboard.SetWindowPosition(ALeft, ATop: Integer);
begin
  FWindowPosition := kpCustom;
  FWindowLeft := ALeft;
  FWindowTop := ATop;
end;

class function TVirtualKeyboard.Execute(var AText: string; const AConfig: TProc<TVirtualKeyboard>;
  AWidth, AHeight: Integer): Boolean;
begin
  Result := False;

  var LWidth := AWidth;
  if LWidth <= 0 then
  begin
    LWidth := DEF_FORM_W;
  end;

  var LHeight := AHeight;
  if LHeight <= 0 then
  begin
    LHeight := DEF_FORM_H;
  end;

  LWidth := Max(MIN_FORM_W, LWidth);
  LHeight := Max(MIN_FORM_H, LHeight);

  var LForm := TVKHostForm.CreateNew(nil);
  try
    // 주의: 폭·높이는 논리값인데 CreateNew 가 이미 폼을 현재 DPI 로 올렸다 — 여기서 올리지 않으면 고배율에서 키보드가 작게 뜬다.
    // CaptionBarHeight 는 폼과 함께 스케일된 화면 px 라 더하기만 한다.
    LForm.ClientWidth := LForm.Sc(LWidth);
    LForm.ClientHeight := LForm.Sc(LHeight) + LForm.CaptionBarHeight;

    { 주의: Text 대입보다 먼저 부른다 — 콜백이 MaxLength 를 줄이면 그 뒤에 들어오는 텍스트가
      제한을 받아야 하기 때문이다. 반대로 하면 초과분이 이미 들어간 채로 시작한다. }
    if Assigned(AConfig) then
    begin
      AConfig(LForm.Keyboard);
    end;

    { 창의 자리: 화면 가운데가 아니면 직접 놓는다. 놓일 모니터의 작업 영역을 벗어나면 안으로 당긴다 }
    var LKeyboard := LForm.Keyboard;
    var LMainForm := Application.MainForm;
    if (LKeyboard.WindowPosition = kpCustom) or
      ((LKeyboard.WindowPosition = kpMainFormCenter) and Assigned(LMainForm)) then
    begin
      var LLeft := LKeyboard.WindowLeft;
      var LTop := LKeyboard.WindowTop;
      if LKeyboard.WindowPosition = kpMainFormCenter then
      begin
        LLeft := LMainForm.Left + (LMainForm.Width - LForm.Width) div 2;
        LTop := LMainForm.Top + (LMainForm.Height - LForm.Height) div 2;
      end;

      var LWork := Screen.MonitorFromPoint(Point(LLeft + LForm.Width div 2, LTop + LForm.Height div 2)).WorkareaRect;
      LLeft := Max(LWork.Left, Min(LLeft, LWork.Right - LForm.Width));
      LTop := Max(LWork.Top, Min(LTop, LWork.Bottom - LForm.Height));

      LForm.Position := poDesigned;
      LForm.SetBounds(LLeft, LTop, LForm.Width, LForm.Height);
    end;

    LForm.Keyboard.Text := AText;
    LForm.ActiveControl := LForm.Keyboard;

    if LForm.ShowModal = mrOk then
    begin
      AText := LForm.Keyboard.Text;
      Result := True;
    end;
  finally
    LForm.Free;
  end;
end;

{$ENDREGION}

{ TEdit 이 부를 어댑터 — 원시 옵션을 키보드 프로퍼티로 옮긴다.
  주의: 에디트는 하위 패키지라 이 유닛의 열거형을 볼 수 없다. 그래서 "숫자만 받는 칸"이라는
  <b>의도</b>만 넘겨받고, 그것을 klNumpad 로 옮기는 판단은 여기서 한다. }
function ShowVirtualKeyboardForEdit(var AText: string;
  const AOptions: TVirtualKeyboardOptions): Boolean;
begin
  Result := TVirtualKeyboard.Execute(AText,
    procedure(AKb: TVirtualKeyboard)
    begin
      AKb.MaxLength := AOptions.MaxLength;
      AKb.PasswordChar := AOptions.PasswordChar;

      { 숫자만 받는 칸에 문자 키를 늘어놓으면 눌러도 안 들어가는 키를 보여 주는 셈이다. }
      if AOptions.NumbersOnly then
      begin
        AKb.Layout := klNumpad;
      end;

      { 모달이 에디트를 가리므로, 무엇을 치고 있는지 키보드 안에서 보여야 한다. }
      AKb.Visibility.ShowInputBox := True;
    end,
    AOptions.Width, AOptions.Height);
end;

initialization
  GKl87 := BuildKl87;
  GCompact := BuildCompact;
  GNumpad := BuildNumpad;

  { 이 유닛이 링크된 앱에서만 TEdit.KeyboardMode 가 실제로 동작한다. }
  RegisterVirtualKeyboard(ShowVirtualKeyboardForEdit);

finalization
  { 등록을 먼저 푼다 — 이 유닛이 내려간 뒤에 에디트가 여기 코드를 부르면 안 된다. }
  RegisterVirtualKeyboard(nil);

  // 열어둔 waveOut 디바이스 정리 (재생 중단 → 준비된 헤더 해제 → 닫기).
  CloseWaveDevice;

end.
