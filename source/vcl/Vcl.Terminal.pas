{ ============================================================================
  Vcl.Terminal — terminal VCL control that hosts lumishell.dll (ConPTY + alacritty).
  ============================================================================ }
unit Vcl.Terminal;

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.Imm,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.Ime,
  Vcl.Shell,
  Vcl.Shell.Painter,
  Vcl.UIAProvider;
{$ENDREGION}

resourcestring
  STerminalShellDllLoadFailed = 'lumishell.dll 을 로드하지 못했습니다.';
  STerminalSessionCreateFailed = '터미널 세션 생성 실패: ';
  STerminalSessionStartFailed = '터미널 세션 시작 실패: ';

const
  { the shell's callbacks to the terminal's window: not WM_APP + 1 .. 15, the platform's (Vcl.Base.Controls) }
  WM_RATA_RENDER = WM_APP + $7A1;
  WM_RATA_EXIT   = WM_APP + $7A2;
  WM_RATA_TITLE  = WM_APP + $7A3;
  WM_RATA_BELL   = WM_APP + $7A4;
  WM_RATA_CLIP   = WM_APP + $7A5;

type
  /// <summary>Terminal error (DLL load failure, session create/start failure and so on).</summary>
  ETerminalError = class(Exception);

  /// <summary>
  ///   Cursor shape. <c>csShell</c> (default) follows the shape the shell sets with DECSCUSR as is; the others
  ///   ignore the shell's setting and fix that shape.
  /// </summary>
  TRataCursorStyle = (
    csShell,
    csBlock,
    csUnderline,
    csBar
  );

  /// <summary>
  ///   Cursor blink policy. <c>cbShell</c> follows what the shell requests (the blinking bit of DECSCUSR);
  ///   <c>cbOn</c>/<c>cbOff</c> ignore the shell's setting and force it.
  /// </summary>
  TRataCursorBlink = (
    cbShell,
    cbOn,
    cbOff
  );

  TRataExitEvent = procedure(Sender: TObject; AExitCode: Integer) of object;
  TRataTitleEvent = procedure(Sender: TObject; const ATitle: string) of object;

  /// <summary>
  ///   Native (lumishell.dll) terminal emulator control.
  /// </summary>
  /// <remarks>
  ///   UI Automation is always exposed (role <c>urDocument</c> + name). However, it cannot provide the Value
  ///   pattern — rata (lumishell.dll) has no API to read the screen text. So it appears in the accessibility tree,
  ///   but automation cannot verify the terminal output.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TTerminal = class(TCustomWinControl, IAccessibleControl, IFindTarget, IEditTarget)
  strict private
    // UIA root provider — TTerminal inherits directly from TWinControl, not TCustomControl, so it lacks the
    // automatic TCustomControl.WMGetObject infrastructure. The same WM_GETOBJECT handling + lifetime management
    // pattern as Vcl.Controls.TCustomControl is duplicated directly in this unit.
    // UIA root provider hosting (creation, lifetime, release) — handled entirely by TUIAHost.
    FUIAHost: TUIAHost;
    procedure WMGetObject(var AMessage: TMessage); message WM_GETOBJECT;
    function  IsTerminalFontStored: Boolean;
  private
    FSession: TRataSession;
    FPainter: TRataPainter;

    // Parent form WindowProc chain hook for hover wheel scrolling (see the HookParentForm comment below).
    FHookedForm: TCustomWinForm;   // Form this terminal is registered with (one hook per form — TFormWheelHook)
    FShellPath: string;
    FShellArgs: string;
    FWorkingDir: string;
    FEnvironment: TStrings;
    FAutoStart: Boolean;
    FActive: Boolean;
    FScrollbackLines: Integer;
    FCursorStyle: TRataCursorStyle;
    FCursorBlink: TRataCursorBlink;
    FCursorBlinkInterval: Integer;
    FCursorColor: TColor;
    FReadOnly: Boolean;
    FTitle: string;
    FExitCode: Integer;
    FLastCursorX: Integer;
    FLastCursorY: Integer;
    // Warning: snapshot of the HWND used by the callback (Rust worker thread).
    //   TWinControl.Handle is a getter — it calls HandleNeeded and 'creates' the handle if there is none.
    //   If the UI thread does RecreateWnd (parent change, docking, DPI change and so on) between the
    //   HandleAllocated check and the getter, the getter runs CreateWindowHandle on the worker thread → the window
    //   is owned by the worker, its messages are never processed, and VCL data structures are modified without a
    //   lock.
    //   The callback reads only this field (calling the getter is forbidden).
    FHwndForCallbacks: HWND;
    { the shell has ended and WMRataExit has not run yet: 1. Set on the session's thread }
    FEndPending: Integer;
    FEndCode: Integer;
    // High surrogate that arrived by WM_CHAR (waiting for its pair). #0 = nothing pending.
    FPendingHighSurrogate: Char;
    // Whether the cursor was actually drawn in the last render. Blink-off erasing (InvertRect) is valid only when
    // the cursor is in the back buffer — inverting when it is not creates a cursor that did not exist
    // (exactly that happens when the cursor is off screen because of scrolling).
    FLastCursorVisible: Boolean;
    FComposing: Boolean;
    FPendingTitle: string;
    FPendingClipboard: string;
    FTitleLock: TRTLCriticalSection;
    FClipboardLock: TRTLCriticalSection;
    FRenderLock: TRTLCriticalSection;
    FPendingEvent: PRataRenderEvent;
    FPendingBuf: TBytes;
    FOnStarted: TNotifyEvent;
    FOnExit: TRataExitEvent;
    FOnTitleChange: TRataTitleEvent;
    FOnBell: TNotifyEvent;
    { Scrollbar — vertical scroll bar on the right. Synced with display_offset/scrollback. }
    FScrollDraggingThumb: Boolean;
    FScrollThumbDragOffset: Integer;
    FScrollOffset: UInt32;       // Last known display_offset (0=bottom)
    // Number of lines actually accumulated in the scrollback now (= how far up you can go). Not the configured
    // limit (ScrollbackLines) — using the limit would make the scroll bar thumb always extremely small and its
    // position would not match the real content (even with only 100 lines it would be drawn against 10000).
    FScrollMax: UInt32;
    { Selection — text selection by mouse drag (when tracking is inactive). }
    FSelectingDrag: Boolean;
    { Multi-click tracking (Win32 does not report native triple-clicks, so timing is tracked). }
    FLastClickTime: Cardinal;
    FLastClickX: Integer;
    FLastClickY: Integer;
    FConsecutiveClicks: Integer;
    { Edge auto-scroll — scrolls automatically when a selection drag goes outside the viewport. }
    FAutoScrollTimer: TTimer;
    FAutoScrollDir: Integer;        // -1=up, 0=none, +1=down
    FAutoScrollLastX: Integer;
    FAutoScrollLastY: Integer;
    { Cursor blink — timer for handling the VT blinking cursor (style 1/3/5). }
    FBlinkTimer: TTimer;
    FBlinkVisible: Boolean;
    FLastCursorStyle: Byte;
    { Hyperlink hover — keeps the cell array of the last render and tracks the hover position. }
    FLastCells: TArray<TRataCell>;
    FLastCols: Integer;
    FLastRows: Integer;
    FHoverHyperlinkId: UInt32;
    { Search — last pattern + current match position (for F3 next/prev) }
    FLastSearchPattern: string;
    FSearchMatchCol: Integer;
    FSearchMatchRow: Integer;
    FSearchMatchLen: Integer;
    { Inline search bar — top panel + input + buttons. Visible on ShowSearchBar. }
    FSearchBar: TWinControl;
    FSearchEdit: TWinControl;
    FSearchBarPendingFree: TWinControl;   // Search bar kept by HideSearchBar for deferred release (retained until the queue drains)
    procedure HideSearchBar;
    procedure DoFreeSearchBar;
    procedure DoSearchEditChange(ASender: TObject);
    procedure DoSearchNextClick(ASender: TObject);
    procedure DoSearchPrevClick(ASender: TObject);
    procedure DoSearchCloseClick(ASender: TObject);
    procedure DoSearchEditKeyDown(ASender: TObject; var AKey: Word;
      AShift: TShiftState);
    procedure DoAutoScrollTick(ASender: TObject);
    procedure DoBlinkTick(ASender: TObject);
    procedure ApplyBlinkState;
    procedure SetActive(AValue: Boolean);
    procedure SetCursorBlink(AValue: TRataCursorBlink);
    procedure SetCursorBlinkInterval(AValue: Integer);
    procedure SetCursorColor(AValue: TColor);
    procedure SetCursorStyle(AValue: TRataCursorStyle);
    procedure SetScrollbackLines(AValue: Integer);
    /// <summary>
    ///   Cursor style code (DECSCUSR) actually to draw. If CursorStyle is csShell, the value the shell sent as is;
    ///   otherwise forced to the shape the property specifies.
    /// </summary>
    function  EffectiveCursorStyle: Byte;
    /// <summary>
    ///   Decides whether an OSC 8 hyperlink may be opened externally (scheme whitelist).
    /// </summary>
    /// <remarks>
    ///   Warning: the URI is an arbitrary string printed by the shell — a remote log, a file shown with cat, or a
    ///   host connected over ssh can produce it. Passing it to ShellExecute without validation would run
    ///   <c>file://</c>, UNC (<c>\\attacker\share\x.exe</c>), local executable paths and protocol handlers such as
    ///   <c>ms-msdt:</c> with a single Ctrl+click.
    ///   Windows Terminal and VS Code also restrict schemes.
    /// </remarks>
    /// <param name="AUri">Hyperlink URI reported by the shell.</param>
    /// <returns>True only for http/https/mailto.</returns>
    function  IsSafeHyperlink(const AUri: string): Boolean;
    /// <summary>Whether the cursor should be drawn now (visible + blink cycle).</summary>
    function  ShouldDrawCursor: Boolean;
    /// <summary>Draws the cursor on the given DC (inversion or CursorColor).</summary>
    procedure DrawCursor(ADC: HDC);
    procedure SetEnvironment(AValue: TStrings);
    procedure UpdateCellSize;
    function CalcCols: Integer;
    function CalcRows: Integer;
    procedure ApplyResize;
    procedure HandleRenderMessage;
    procedure ConsumePendingEvent(out AEvent: TRataRenderEvent;
      out ACells: TBytes; out AHasEvent: Boolean);
    procedure StoreRenderEvent(const AEvent: PRataRenderEvent);
    /// <summary>Receives the mouse wheel by itself.</summary>
    /// <remarks>
    ///   Warning: the VCL <c>TWinControl</c> has no <c>WM_MOUSEWHEEL</c> handler — the form receives the wheel and
    ///   passes it only to <c>ActiveControl</c>, so without focus not a single line scrolls even with the cursor
    ///   over it (the same trap as <c>TCustomControl</c>).
    ///   Warning: this class does not inherit from <c>TCustomControl</c> — it draws with its own GDI, so changing
    ///     the ancestor makes the paint paths overlap and causes an AV right at startup. That is why only these two
    ///     lines are kept separately.
    /// </remarks>
    procedure WMMouseWheel(var AMessage: TWMMouseWheel); message WM_MOUSEWHEEL;
    procedure WMSize(var AMessage: TWMSize); message WM_SIZE;
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMKeyDown(var AMessage: TWMKeyDown); message WM_KEYDOWN;
    procedure WMSysKeyDown(var AMessage: TWMKeyDown); message WM_SYSKEYDOWN;
    procedure WMChar(var AMessage: TWMChar); message WM_CHAR;
    procedure WMImeChar(var AMessage: TMessage); message WM_IME_CHAR;
    procedure WMImeStartComposition(var AMessage: TMessage); message WM_IME_STARTCOMPOSITION;
    procedure WMImeEndComposition(var AMessage: TMessage); message WM_IME_ENDCOMPOSITION;
    procedure WMImeComposition(var AMessage: TMessage); message WM_IME_COMPOSITION;
    procedure UpdateImeWindow;
    procedure WMSetFocus(var AMessage: TWMSetFocus); message WM_SETFOCUS;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMRataRender(var AMessage: TMessage); message WM_RATA_RENDER;
    procedure WMRataExit(var AMessage: TMessage); message WM_RATA_EXIT;
    procedure WMRataTitle(var AMessage: TMessage); message WM_RATA_TITLE;
    procedure WMRataBell(var AMessage: TMessage); message WM_RATA_BELL;
    procedure WMRataClipboard(var AMessage: TMessage); message WM_RATA_CLIP;
    { Scrollbar helpers }
    function ScrollBarRect: TRect;
    function ScrollThumbRect: TRect;
    procedure UpdateScrollInfo;
    /// <summary>
    ///   Must be called after changing the scroll position — reads the scroll state again, asks the session for a
    ///   new render, and repaints.
    /// </summary>
    /// <remarks>
    ///   Warning: without calling rata_session_request_render the back buffer keeps the old screen. Invalidate only
    ///   blits that old back buffer again, so only the scroll position changes and the screen does not move at all
    ///   (what "scrolling does not work" really is). The back buffer is updated when the session sends a new render
    ///   event through the callback.
    /// </remarks>
    procedure AfterScroll;
    procedure ScrollByLines(ALines: Integer);
    { Mouse tracking — generates VT sequences. If a mode is active (mode_flags), returns True and sends. }
    function IsMouseTrackingActive: Boolean;
    function MouseToCell(AX, AY: Integer; out ACol, ARow: Integer): Boolean;
    procedure SendMouseSequence(ACb, ACol, ARow: Integer; APress: Boolean);
    function MouseModifiersBits(AShift: TShiftState): Integer;

    { --- hover wheel scrolling ---
      Windows sends WM_MOUSEWHEEL to 'the control that has focus'. So while a nearby edit or button has focus, no
      wheel message arrives even with the mouse over the terminal — to the user it looks like "scrolling does not
      work" (after one click it works).

      A control cannot see messages not delivered to it, so interception is unavoidable. But if that code were
      exposed to the app (form), everyone using TTerminal would have to write the routing themselves, so the parent
      form's WindowProc is intercepted and hidden inside the control. App code is zero lines.

      Warning: the hook is 'one per form' (TFormWheelHook). Chaining a hook per terminal always breaks when the
      destruction order is not LIFO — a terminal that dies first and leaves its method in the chain gets called
      with a freed Self (UAF), and restoring the original to avoid that cuts off the hooks added later. One hook
      per form that keeps a list of terminals removes the dilemma. }
    procedure HookParentForm;
    procedure UnhookParentForm;
  protected
    procedure FontApplied; override;
    /// <summary>
    ///   Redirects the wheel to itself if the mouse is over this control. True if handled.
    ///   The form hook (TFormWheelHook) calls it while walking the registered terminals.
    /// </summary>
    function  RouteHoverWheel(var AMessage: TMessage): Boolean;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure CreateWnd; override;
    procedure DestroyWindowHandle; override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState;
      AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState;
      AX, AY: Integer); override;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
      AMousePos: TPoint): Boolean; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Commits the input method composition in progress when focus is lost.</summary>
    procedure DoExit; override;
    { Windowless platform: instead of the window's own WM_PAINT, the base calls it with a bitmap canvas
  (PaintsWithGdi) }
    procedure Paint; override;
    function PaintsWithGdi: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Gives the focus only when it can be given: if it cannot be received, silently moves on.</summary>
    /// <remarks>
    ///   Warning: VCL <c>TWinControl.SetFocus</c> raises <c>EInvalidOperation</c> when hidden, disabled or without
    ///   a parent. Focus is a convenience, so there is no reason for a failure to be an exception.
    /// </remarks>
    procedure SetFocus; override;

    // IAccessibleControl — terminal screen (urDocument). There is no rata API to read the screen text, so the Value
    // pattern cannot be exposed (only role + name).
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
    ///   Launches the shell process from <see cref="ShellPath"/> and starts the terminal session.
    /// </summary>
    /// <remarks>
    ///   Warning: does nothing if already alive — to launch again, use <see cref="Restart"/>.
    /// </remarks>
    procedure Start;
    /// <summary>Ends the shell process and closes the session.</summary>
    /// <param name="ATimeoutMs">
    ///   Time to wait for a normal exit (milliseconds, default 2000). After that it is terminated forcibly.
    /// </param>
    procedure Stop(ATimeoutMs: Cardinal = 2000);
    /// <summary><see cref="Stop"/> followed by <see cref="Start"/> — the screen and scrollback are cleared.</summary>
    procedure Restart;
    /// <summary>Sends text to the shell's standard input as is.</summary>
    /// <param name="AText">String to send. You must add the line ending yourself.</param>
    /// <remarks>Warning: it is sent even when <see cref="ReadOnly"/> — that property blocks only user
    ///   input.</remarks>
    procedure SendText(const AText: string);
    /// <summary>Converts one key input into the terminal convention (escape sequence) and sends it.</summary>
    /// <param name="AVk">Virtual key code (<c>VK_UP</c> and so on).</param>
    /// <param name="AMods">Flags for the Shift, Ctrl and Alt combination.</param>
    procedure SendKey(AVk: Word; AMods: Word);
    /// <summary>Number of horizontal cells (columns) of the current screen. 0 if there is no session.</summary>
    function GetCols: Integer;
    /// <summary>Number of vertical lines (rows) of the current screen. 0 if there is no session.</summary>
    function GetRows: Integer;
    /// <summary>
    ///   Whether the shell process is alive.
    /// </summary>
    /// <remarks>
    ///   Warning: do not decide by the <c>STILL_ACTIVE</c> return value — if a process returns that value as its
    ///   exit code, it looks alive forever. This method uses a different criterion.
    /// </remarks>
    function IsAlive: Boolean;

    /// <summary>
    ///   Current scroll position (number of lines gone back into history). 0 = live edge (bottom).
    ///   Used together with <see cref="ScrollHistoryLines"/> to show or diagnose the scroll state.
    /// </summary>
    function ScrollPosition: Cardinal;
    /// <summary>
    ///   Number of lines now accumulated in the scrollback (= how far up you can go). 0 means nothing to scroll.
    /// </summary>
    function ScrollHistoryLines: Cardinal;

    /// <summary>
    ///   Scrolls — positive = up into history, negative = toward live.
    /// </summary>
    procedure Scroll(ALines: Integer);
    /// <summary>
    ///   Moves to the top (oldest) of the scrollback.
    /// </summary>
    procedure ScrollToTop;
    /// <summary>
    ///   Moves to the live edge (current input position).
    /// </summary>
    procedure ScrollToBottom;
    /// <summary>
    ///   Clears the scrollback (history only, the current viewport is kept).
    /// </summary>
    procedure ClearHistory;
    /// <summary>
    ///   Soft reset (RIS / ESC c). Resets the screen and attributes.
    /// </summary>
    procedure SoftReset;
    /// <summary>
    ///   Current child process PID. 0 = not running.
    /// </summary>
    function ChildPid: UInt32;
    /// <summary>
    ///   Last cached exit code. Can be polled outside the callback.
    /// </summary>
    function CurrentExitCode: Integer;
    /// <summary>
    ///   Current TermMode bits (RATA_MODE_*).
    /// </summary>
    function ModeFlags: UInt32;
    /// <summary>
    ///   Whether the alt screen is active — detects vim/less full screen.
    /// </summary>
    function AltActive: Boolean;
    /// <summary>
    ///   Last working directory the shell reported with OSC 7. An empty string if not reported.
    /// </summary>
    function CurrentCwd: string;
    /// <summary>
    ///   Looks up OSC 8 hyperlink id → URI. An empty string if id=0 or not registered.
    /// </summary>
    function HyperlinkUri(AId: UInt32): string;
    /// <summary>
    ///   Toggles VI navigation mode (alacritty hjkl movement).
    /// </summary>
    procedure ToggleViMode;
    /// <summary>
    ///   Whether VI mode is active.
    /// </summary>
    function ViModeActive: Boolean;
    /// <summary>
    ///   Executes a VI motion directly (RATA_VIM_*).
    /// </summary>
    procedure ViMotion(AKind: Byte);
    /// <summary>
    ///   Regex search — finds the next match and returns (Col, Row, Len).
    ///   All are 0 if there is no match. AForward=True searches down/right.
    /// </summary>
    function SearchNext(const APattern: string; AForward: Boolean;
      out ACol, ARow, ALen: Word): Boolean;
    /// <summary>
    ///   Hyperlink id of the cell at the given viewport coordinates (0 = none).
    /// </summary>
    function HyperlinkAt(ACol, ARow: Integer): UInt32;
    /// <summary>
    ///   Inline search input dialog (Ctrl+Shift+F). Scrolls to the position on a match.
    /// </summary>
    procedure ShowSearchDialog;
    /// <summary>Whether the find command can be done (IFindTarget).</summary>
    function  CanFind(ACommand: TFindCommand): Boolean;
    /// <summary>Performs the find command (IFindTarget).</summary>
    procedure ExecuteFind(ACommand: TFindCommand);
    // IEditTarget: copy only (read-only display). The rest are False, so those actions are grayed out.
    /// <summary>False: cannot cut.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is something to copy.</summary>
    function  CanCopy: Boolean;
    /// <summary>False: cannot paste.</summary>
    function  CanPaste: Boolean;
    /// <summary>False: cannot delete.</summary>
    function  CanDelete: Boolean;
    /// <summary>False: there is no select all.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Does nothing.</summary>
    procedure EditCut;
    /// <summary>Copies.</summary>
    procedure EditCopy;
    /// <summary>Does nothing.</summary>
    procedure EditPaste;
    /// <summary>Does nothing.</summary>
    procedure EditDelete;
    /// <summary>Does nothing.</summary>
    procedure EditSelectAll;
    /// <summary>
    ///   Next/previous match of the last pattern (F3 / Shift+F3).
    /// </summary>
    procedure SearchAgain(AForward: Boolean);
    /// <summary>
    ///   Currently selected text. An empty string if nothing is selected.
    /// </summary>
    function SelectionText: string;
    /// <summary>
    ///   Starts a selection (called when a drag starts). AKind: 0=Simple/1=Block/2=Semantic/3=Lines.
    /// </summary>
    procedure SelectionStart(ACol, ARow: Word; AKind: Byte = 0);
    /// <summary>
    ///   Extends the selection (called during a drag).
    /// </summary>
    procedure SelectionExtend(ACol, ARow: Word);
    /// <summary>
    ///   Clears the selection.
    /// </summary>
    procedure SelectionClear;
    /// <summary>
    ///   Copies the current selection to the system clipboard. Ignored if nothing is selected.
    /// </summary>
    procedure CopySelection;
    /// <summary>
    ///   Window title set by the shell (OSC sequence). <see cref="OnTitleChange"/> fires when it changes.
    /// </summary>
    property Title: string read FTitle;
    /// <summary>Exit code of the shell process. The value means nothing if it has not ended yet.</summary>
    property ExitCode: Integer read FExitCode;
  published
    /// <summary>
    ///   Path of the shell executable to launch. If empty, the system default shell is used.
    /// </summary>
    property ShellPath: string read FShellPath write FShellPath;
    /// <summary>Command line arguments passed to the shell.</summary>
    property ShellArgs: string read FShellArgs write FShellArgs;
    /// <summary>Start directory of the shell. If empty, the working directory of the current process is used.</summary>
    property WorkingDir: string read FWorkingDir write FWorkingDir;
    /// <summary>
    ///   Environment variables passed to the shell (<c>NAME=VALUE</c>, one per line). They are added to the parent
    ///   environment; a name it has already takes the value given here.
    /// </summary>
    property Environment: TStrings read FEnvironment write SetEnvironment;
    /// <summary>If True, <see cref="Start"/> is called automatically when the form appears (default False).</summary>
    property AutoStart: Boolean read FAutoStart write FAutoStart default False;
    /// <summary>
    ///   Whether the session is open. Assigning True calls <see cref="Start"/>, False calls <see cref="Stop"/>.
    /// </summary>
    property Active: Boolean read FActive write SetActive default False;
    /// <summary>
    ///   Number of scrollback lines to keep. It is passed to the engine when a session starts, so changing it while
    ///   running takes effect from the next <c>Start</c> (the buffer size of the current session does not change).
    ///   Values of 0 or less are clamped to 0, excessive values to 1,000,000.
    /// </summary>
    property ScrollbackLines: Integer read FScrollbackLines write SetScrollbackLines default 10000;
    /// <summary>
    ///   Cursor shape. Default <c>csShell</c> — follows the shape the shell sets with DECSCUSR
    ///   (block/underline/bar). Setting <c>csBlock</c>/<c>csUnderline</c>/<c>csBar</c> ignores the shell's request
    ///   and fixes it.
    /// </summary>
    property CursorStyle: TRataCursorStyle read FCursorStyle write SetCursorStyle default csShell;
    /// <summary>
    ///   Cursor blinking. Default <c>cbOn</c> — blinks even if the shell does not request it (PowerShell does not,
    ///   but Windows Terminal and conhost blink by default, so it matches that expectation).
    ///   <c>cbShell</c> blinks only as the shell requests, <c>cbOff</c> is always static.
    /// </summary>
    property CursorBlink: TRataCursorBlink read FCursorBlink write SetCursorBlink default cbOn;
    /// <summary>Cursor blink period (ms). Default 530 — the Windows caret default.</summary>
    property CursorBlinkInterval: Integer read FCursorBlinkInterval write SetCursorBlinkInterval default 530;
    /// <summary>
    ///   Cursor color. With the default <c>clNone</c> it is inverted (terminal custom — visible on any background,
    ///   and the character under a block cursor shows in the background color). If a color is set, it is painted in
    ///   that color, and a block cursor hides the character under it.
    /// </summary>
    property CursorColor: TColor read FCursorColor write SetCursorColor default clNone;
    /// <summary>
    ///   If True, user key input is not sent to the shell (read-only). Default False.
    /// </summary>
    /// <remarks>
    ///   Warning: selection, copy and scrolling still work. Sending from code with <see cref="SendText"/> is not
    ///   blocked either — only user typing is blocked.
    /// </remarks>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;

    property Align;
    property Anchors;
    property TabOrder;
    property TabStop default True;
    property Visible;
    /// <summary>Font. If it is still the fixed-width font set by the constructor (Consolas 10, gray), it is not
/// written to the form file.</summary>
    property Font stored IsTerminalFontStored;
    property PopupMenu;

    /// <summary>Occurs when the shell process has started and the session is open.</summary>
    property OnStarted: TNotifyEvent read FOnStarted write FOnStarted;
    /// <summary>
    ///   Occurs when the shell process ends. The exit code is passed as an argument.
    /// </summary>
    /// <remarks>Warning: it arrives on the main thread, not the worker thread — you may touch the UI
    ///   directly.</remarks>
    property OnExit: TRataExitEvent read FOnExit write FOnExit;
    /// <summary>Occurs when the shell changes the window title. The new title is passed as an argument.</summary>
    property OnTitleChange: TRataTitleEvent read FOnTitleChange write FOnTitleChange;
    /// <summary>Occurs when the shell sends the bell character (<c>BEL</c>).</summary>
    property OnBell: TNotifyEvent read FOnBell write FOnBell;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Collections,
  System.AnsiStrings,
  Vcl.Clipbrd,
  Vcl.StdCtrls,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.Panel,
  System.Log,
  System.Lang,
  System.Utils,
  System.ShellExecute;
{$ENDREGION}

{$REGION 'TFormWheelHook'}
type
  /// <summary>
  ///   폼 하나의 WindowProc 을 가로채, 마우스가 올라간 터미널로 휠 메시지를 돌려주는 훅.
  ///   같은 폼의 터미널들이 <b>이 훅 하나를 공유</b>한다.
  /// </summary>
  /// <remarks>
  ///   터미널마다 체인 훅을 걸면 소멸 순서가 LIFO 가 아닐 때 반드시 깨진다:
  ///   먼저 죽는 터미널이 체인에 자기 메서드를 남기면 <b>해제된 인스턴스로 호출</b>되고(UAF),
  ///   남기지 않으려고 원본을 복원하면 <b>뒤에 걸린 훅이 통째로 끊긴다</b>. 폼당 훅 하나가
  ///   터미널 목록을 들고 돌리면 그 딜레마 자체가 없어진다.
  /// </remarks>
  TFormWheelHook = class(TComponent)
  strict private
    FForm: TCustomWinForm;
    FOldWndProc: TWndMethod;
    FTerminals: TList<TTerminal>;
    procedure FormWndProc(var AMessage: TMessage);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AForm: TCustomWinForm); reintroduce;
    destructor Destroy; override;

    procedure AddTerminal(ATerminal: TTerminal);
    procedure RemoveTerminal(ATerminal: TTerminal);
    function  TerminalCount: Integer;
  end;

var
  // 폼 → 훅. 값 소유(제거 시 자동 해제 → WindowProc 원복).
  GFormWheelHooks: TObjectDictionary<TCustomWinForm, TFormWheelHook> = nil;

constructor TFormWheelHook.Create(AForm: TCustomWinForm);
begin
  inherited Create(nil);

  FTerminals := TList<TTerminal>.Create;
  FForm := AForm;
  FForm.FreeNotification(Self);   // 폼이 먼저 죽으면 알림을 받는다.

  FOldWndProc := AForm.WindowProc;
  AForm.WindowProc := FormWndProc;
end;

destructor TFormWheelHook.Destroy;
begin
  // FForm 이 nil 이면 폼이 이미 죽었다 — 복원할 대상이 없다(그리고 복원하면 안 된다).
  if Assigned(FForm) then
  begin
    FForm.WindowProc := FOldWndProc;
  end;

  FreeAndNil(FTerminals);
  inherited;
end;

procedure TFormWheelHook.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FForm) then
  begin
    // 폼이 소멸한다 — WindowProc 복원은 의미도 없고 위험하다. 참조만 끊는다.
    FForm := nil;
    FOldWndProc := nil;
  end;
end;

procedure TFormWheelHook.AddTerminal(ATerminal: TTerminal);
begin
  if FTerminals.IndexOf(ATerminal) < 0 then
  begin
    FTerminals.Add(ATerminal);
  end;
end;

procedure TFormWheelHook.RemoveTerminal(ATerminal: TTerminal);
begin
  FTerminals.Remove(ATerminal);
end;

function TFormWheelHook.TerminalCount: Integer;
begin
  Result := FTerminals.Count;
end;

procedure TFormWheelHook.FormWndProc(var AMessage: TMessage);
begin
  if AMessage.Msg = WM_MOUSEWHEEL then
  begin
    for var I := 0 to FTerminals.Count - 1 do
    begin
      if FTerminals[I].RouteHoverWheel(AMessage) then
      begin
        Exit;   // 마우스가 올라간 터미널이 처리했다 — 폼으로 넘기지 않는다.
      end;
    end;
  end;

  if Assigned(FOldWndProc) then
  begin
    FOldWndProc(AMessage);
  end;
end;
{$ENDREGION}

{ ---- 모듈 수준 콜백 (cdecl) ------------------------------------------- }

procedure RataRenderProc(AUser: Pointer; const AEvent: PRataRenderEvent); cdecl;
var
  LCtrl: TTerminal;
begin
  if AUser = nil then
    Exit;
  LCtrl := TTerminal(AUser);
  LCtrl.StoreRenderEvent(AEvent);
  if LCtrl.FHwndForCallbacks <> 0 then
    PostMessage(LCtrl.FHwndForCallbacks, WM_RATA_RENDER, 0, 0);
end;

procedure RataExitProc(AUser: Pointer; AExitCode: Integer); cdecl;
var
  LCtrl: TTerminal;
begin
  if AUser = nil then
    Exit;
  LCtrl := TTerminal(AUser);
  { kept first: a shell that ends while the control has no window is told by CreateWnd }
  LCtrl.FEndCode := AExitCode;
  InterlockedExchange(LCtrl.FEndPending, 1);
  if LCtrl.FHwndForCallbacks <> 0 then
    PostMessage(LCtrl.FHwndForCallbacks, WM_RATA_EXIT, 0, AExitCode);
end;

procedure RataBellProc(AUser: Pointer); cdecl;
var
  LCtrl: TTerminal;
begin
  if AUser = nil then
    Exit;
  LCtrl := TTerminal(AUser);
  if LCtrl.FHwndForCallbacks <> 0 then
    PostMessage(LCtrl.FHwndForCallbacks, WM_RATA_BELL, 0, 0);
end;

procedure RataTitleProc(AUser: Pointer; AUtf8: PByte; ALen: NativeUInt); cdecl;
var
  LCtrl: TTerminal;
  LBuf: TBytes;
  LTitle: string;
begin
  if (AUser = nil) or (AUtf8 = nil) or (ALen = 0) then
    Exit;
  LCtrl := TTerminal(AUser);
  SetLength(LBuf, ALen);
  Move(AUtf8^, LBuf[0], ALen);
  LTitle := TEncoding.UTF8.GetString(LBuf);

  EnterCriticalSection(LCtrl.FTitleLock);
  try
    LCtrl.FPendingTitle := LTitle;
  finally
    LeaveCriticalSection(LCtrl.FTitleLock);
  end;

  if LCtrl.FHwndForCallbacks <> 0 then
    PostMessage(LCtrl.FHwndForCallbacks, WM_RATA_TITLE, 0, 0);
end;

procedure RataClipboardProc(AUser: Pointer; AUtf8: PByte; ALen: NativeUInt); cdecl;
var
  LCtrl: TTerminal;
  LBuf: TBytes;
  LText: string;
begin
  { OSC 52 — 셸이 호스트 클립보드에 텍스트를 적재 요청. 이 콜백은 Rust 리더 워커 스레드에서
    호출된다. Vcl.Clipbrd.Clipboard 는 thread-safe 가 아니므로(전역 lazy 생성·TClipboard.Open
    전역상태 경합) 워커 스레드에서 직접 접근하지 않는다. UTF-8 텍스트 복사본을 보관하고
    WM_RATA_CLIP 으로 메인 스레드에 위임해 거기서 Clipboard 에 접근한다(Title 콜백과 동일 마샬링). }
  if (AUser = nil) or (AUtf8 = nil) or (ALen = 0) then
    Exit;
  LCtrl := TTerminal(AUser);
  SetLength(LBuf, ALen);
  Move(AUtf8^, LBuf[0], ALen);
  LText := TEncoding.UTF8.GetString(LBuf);

  EnterCriticalSection(LCtrl.FClipboardLock);
  try
    LCtrl.FPendingClipboard := LText;
  finally
    LeaveCriticalSection(LCtrl.FClipboardLock);
  end;

  if LCtrl.FHwndForCallbacks <> 0 then
    PostMessage(LCtrl.FHwndForCallbacks, WM_RATA_CLIP, 0, 0);
end;

{ TTerminal }

{$REGION 'TTerminal'}
function TTerminal.IsTerminalFontStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or not (ParentFont or (SameText(Font.Name, 'Consolas') and (Font.Size = 10) and (Font.Style = []) and (Font.Color = $CCCCCC) and (Font.Charset = DEFAULT_CHARSET) and (Font.Pitch = fpFixed) and (Font.Orientation = 0) and (Font.Quality = fqDefault)));
end;

constructor TTerminal.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls, csOpaque, csCaptureMouse,
    csClickEvents, csDoubleClicks];
  Width := 640;
  Height := 384;
  TabStop := True;
  FEnvironment := TStringList.Create;
  FScrollbackLines := 10000;
  FCursorStyle := csShell;
  FCursorBlink := cbOn;
  FCursorBlinkInterval := 530;
  FCursorColor := clNone;
  FBlinkVisible := True;
  FLastCursorStyle := 0;
  FShellPath := '';
  FPainter := TRataPainter.Create;
  InitializeCriticalSection(FRenderLock);
  InitializeCriticalSection(FTitleLock);
  InitializeCriticalSection(FClipboardLock);

  { 530ms cursor blink — VT 표준. blink-style cursor 일 때만 활성. }
  FBlinkTimer := TTimer.Create(Self);
  FBlinkTimer.Interval := FCursorBlinkInterval;
  FBlinkTimer.Enabled := False;
  FBlinkTimer.OnTimer := DoBlinkTick;

  { 50ms edge auto-scroll — 선택 드래그가 viewport 밖일 때만 활성. }
  FAutoScrollTimer := TTimer.Create(Self);
  FAutoScrollTimer.Interval := 50;
  FAutoScrollTimer.Enabled := False;
  FAutoScrollTimer.OnTimer := DoAutoScrollTick;

  FSearchMatchLen := 0;

  Font.Name := 'Consolas';
  Font.Size := 10;
  Font.Color := $CCCCCC;
  // 고정폭 pitch 를 강제해, 지정한 폰트가 없으면 GDI 가 고정폭 대체 폰트를 고르게 한다.
  // 이게 없으면 lpDx 로 advance 를 강제해도 비례폭 대체 폰트가 잡혀 글자 사이가 벌어져 보인다.
  Font.Pitch := fpFixed;
end;

destructor TTerminal.Destroy;
begin
  UnhookParentForm;   // 주의: 폼 WindowProc 체인에서 먼저 뗀다 — 남겨 두면 해제된 Self 로 호출된다.

  // 검색바 지연 Free 정리 — 큐에 예약된 DoFreeSearchBar 를 먼저 제거해 소멸 후 실행을 막고,
  // 아직 배수되지 않은 대기 검색바와 열려 있는 검색바를 여기서 즉시 해제한다(이벤트 프레임은
  // 이미 되돌아온 소멸자 경로이므로 동기 Free 가 안전 — 큐 배수와의 double-free 도 차단).
  TThread.RemoveQueuedEvents(DoFreeSearchBar);
  if Assigned(FSearchBarPendingFree) then
  begin
    FreeAndNil(FSearchBarPendingFree);
  end;

  if Assigned(FSearchBar) then
  begin
    FreeAndNil(FSearchBar);
  end;
  FSearchEdit := nil;

  // UIA 프로바이더 정리 — 무효화·연결 해제·SendMessage 컨텍스트 예외 처리까지
  // TUIAHost.Release 안에 있다.
  FUIAHost.Release;

  { 충분한 timeout 으로 종료 — Rust 측 reader/writer 스레드 join 보장.
    timeout 0 으로 종료하면 콜백 스레드가 아직 살아있는 상태에서
    DeleteCriticalSection 이 실행되어 217 오류. }
  Stop(2000);
  DeleteCriticalSection(FTitleLock);
  DeleteCriticalSection(FClipboardLock);
  DeleteCriticalSection(FRenderLock);
  // 주의: FPainter 는 반드시 inherited(= 윈도우 핸들 파괴) '뒤'에 해제한다.
  //   inherited 전까지 HWND 와 WndProc 이 살아 있어, 그 사이 도착하는 동기 메시지
  //   (WM_ERASEBKGND/WM_SIZE/WM_PAINT 등)가 Paint/ApplyResize/CalcCols 를 타고 해제된
  //   FPainter 를 만진다. FreeAndNil 이어야 남은 경로의 nil 가드도 실제로 동작한다.
  FreeAndNil(FEnvironment);
  inherited;
  FreeAndNil(FPainter);
end;

procedure TTerminal.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TTerminal.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);
  AParams.Style := AParams.Style or WS_CLIPCHILDREN;
  AParams.WindowClass.style := AParams.WindowClass.style or CS_OWNDC;
end;

procedure TTerminal.CreateWnd;
begin
  inherited;
  FHwndForCallbacks := Handle;   // 콜백이 읽을 스냅샷(게터는 UI 스레드에서만 호출한다).
  { the shell ended while there was no window to tell }
  if InterlockedCompareExchange(FEndPending, 0, 0) <> 0 then
    PostMessage(FHwndForCallbacks, WM_RATA_EXIT, 0, FEndCode);
  UpdateCellSize;
  HookParentForm;   // 핸들 재생성(RecreateWnd) 후에도 훅을 유지한다.

  // 주의: 깜빡임 타이머를 여기서 한 번 세운다.
  //   종전에는 ApplyBlinkState 가 HandleRenderMessage 의 "CursorStyle 이 바뀌었을 때"에만
  //   호출됐다. 셸이 첫 렌더에서 FLastCursorStyle 초기값(0)과 같은 값을 보내면 조건이 거짓이라
  //   타이머가 영영 켜지지 않는다 — CursorBlink=cbOn 인데 커서가 안 깜빡이는 상태로 남는다.
  ApplyBlinkState;
end;

procedure TTerminal.HookParentForm;
var
  LHook: TFormWheelHook;
begin
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  var LForm := GetParentForm(Self);
  if (LForm = nil) or (LForm = FHookedForm) then
  begin
    Exit;   // 폼이 없거나 이미 같은 폼에 등록돼 있다.
  end;

  UnhookParentForm;   // 부모가 바뀌었으면 이전 폼에서 뺀다.

  if not GFormWheelHooks.TryGetValue(LForm, LHook) then
  begin
    LHook := TFormWheelHook.Create(LForm);   // 이 폼의 첫 터미널 — 훅을 설치한다.
    GFormWheelHooks.Add(LForm, LHook);
  end;

  LHook.AddTerminal(Self);
  FHookedForm := LForm;
  LForm.FreeNotification(Self);   // 폼이 먼저 죽으면 FHookedForm 을 끊는다.
end;

procedure TTerminal.UnhookParentForm;
var
  LHook: TFormWheelHook;
begin
  if FHookedForm = nil then
  begin
    Exit;
  end;

  if GFormWheelHooks.TryGetValue(FHookedForm, LHook) then
  begin
    LHook.RemoveTerminal(Self);

    if LHook.TerminalCount = 0 then
    begin
      // 이 폼의 마지막 터미널이었다 — 훅을 제거한다(doOwnsValues 가 Free → WindowProc 원복).
      GFormWheelHooks.Remove(FHookedForm);
    end;
  end;

  FHookedForm := nil;
end;

procedure TTerminal.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  // 훅을 건 폼이 먼저 소멸하는 경우(터미널의 Owner 가 그 폼이 아닐 때 생긴다).
  // 훅 객체도 같은 알림으로 자기 참조를 끊으므로, 여기서는 우리 참조만 비운다.
  if (Operation = opRemove) and (AComponent = FHookedForm) then
  begin
    FHookedForm := nil;
  end;
end;

function TTerminal.RouteHoverWheel(var AMessage: TMessage): Boolean;
begin
  Result := False;

  if not HandleAllocated or not Visible or not Enabled then
  begin
    Exit;
  end;

  // 이미 포커스를 갖고 있으면 메시지가 우리에게 직접 배달됐을 것이다 — 여기서 또 보내면 두 번 스크롤된다.
  if Focused then
  begin
    Exit;
  end;

  // WM_MOUSEWHEEL 의 lParam 은 스크린 좌표다.
  var LPt := Point(SmallInt(AMessage.LParamLo), SmallInt(AMessage.LParamHi));
  if not PtInRect(ClientRect, ScreenToClient(LPt)) then
  begin
    Exit;   // 마우스가 우리 위에 없다.
  end;

  Perform(WM_MOUSEWHEEL, AMessage.WParam, AMessage.LParam);
  AMessage.Result := 1;
  Result := True;
end;

procedure TTerminal.DestroyWindowHandle;
begin
  // 세션 수명은 HWND 와 독립이다. RecreateWnd/조상 핸들 재생성(폼 BorderStyle 변경·도킹 등)에서도
  // 이 메서드가 호출되므로, 여기서 Stop 하면 속성 변경만으로 PTY 세션과 자식 프로세스가 죽는다.
  // 실제 세션 종료는 소멸자(Stop)에서만 수행한다. CreateWnd 가 재생성 후 ApplyResize 로 세션을 재부착한다.
  //
  // 콜백용 HWND 스냅샷을 먼저 지운다 — 파괴 중인 핸들로 PostMessage 하지 않도록.
  // CreateWnd 가 재생성 후 다시 채운다(그 사이 콜백은 조용히 드롭된다 — 어차피 그릴 창이 없다).
  FHwndForCallbacks := 0;
  inherited;
end;

procedure TTerminal.Loaded;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;   // 디자이너에서는 절대 셸을 띄우지 않는다.
  end;

  // AutoStart, 또는 DFM 에서 Active=True 로 스트리밍된 경우(SetActive 가 값만 기억해 뒀다).
  if FAutoStart or FActive then
  begin
    FActive := False;   // Start 의 'if FActive then Exit' 가드를 통과시킨다.
    Start;
  end;
end;

procedure TTerminal.SetActive(AValue: Boolean);
begin
  if AValue = FActive then
  begin
    Exit;
  end;

  // 주의: 디자인타임/스트리밍 중에는 실제로 셸을 띄우지 않는다.
  //   DFM 에 Active=True 가 저장된 폼을 디자이너에서 열면 IDE 프로세스 안에서 ConPTY 자식이
  //   spawn 되고, 실패하면 스트리밍 도중에 예외가 튄다. AutoStart 경로(Loaded)는 csDesigning 을
  //   검사하는데 이 setter 만 빠져 있었다. 값만 기억하고 Loaded 에서 적용한다.
  if [csDesigning, csLoading] * ComponentState <> [] then
  begin
    FActive := AValue;
    Exit;
  end;

  if AValue then
  begin
    Start;
  end
  else
  begin
    Stop;
  end;
end;

procedure TTerminal.SetEnvironment(AValue: TStrings);
begin
  FEnvironment.Assign(AValue);
end;

procedure TTerminal.UpdateCellSize;
begin
  FPainter.SetFont(Font);
  ApplyResize;
end;

function TTerminal.CalcCols: Integer;
const
  CScrollBarW = 12;  { 스크롤바 영역 — 텍스트 영역에서 제외 }
begin
  Result := Max(1, (ClientWidth - MulDiv(CScrollBarW, CurrentPPI, 96)) div FPainter.CellW);
end;

function TTerminal.CalcRows: Integer;
begin
  Result := Max(1, ClientHeight div FPainter.CellH);
end;

procedure TTerminal.ApplyResize;
var
  LCols: Integer;
  LRows: Integer;
begin
  if not HandleAllocated then
    Exit;
  LCols := CalcCols;
  LRows := CalcRows;
  FPainter.Resize(LCols, LRows);
  if (FSession <> nil) and Assigned(rata_session_resize) then
    rata_session_resize(FSession, LCols, LRows);
end;

procedure TTerminal.FontApplied;
begin
  inherited;
  UpdateCellSize;
  Invalidate;
end;

procedure TTerminal.WMSize(var AMessage: TWMSize);
begin
  inherited;
  ApplyResize;
end;

procedure TTerminal.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
begin
  AMessage.Result := 1;
end;

procedure TTerminal.WMSetFocus(var AMessage: TWMSetFocus);
begin
  inherited;
  // 향후: 커서 깜빡임 타이머 / 포커스 표시
end;

procedure TTerminal.WMGetObject(var AMessage: TMessage);
begin
  // 소멸 중 가드·루트 판별·프로바이더 생성은 전부 TUIAHost 안에 있다.
  if not FUIAHost.HandleGetObject(Self, AMessage) then
  begin
    inherited;
  end;
end;

procedure TTerminal.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
var
  LSBR: TRect;
  LThumb: TRect;
  LCb: Integer;
  LCol: Integer;
  LRow: Integer;
begin
  { 클릭 시 즉시 포커스 — TWinControl 기본은 자동 포커스 안 됨. TabStop 만으로
    탭 키 이동은 가능하지만 마우스 클릭으로는 별도 SetFocus 필요. }
  if not Focused and CanFocus then
    SetFocus;

  { Ctrl+좌클릭 hyperlink 위 → ShellExecute 로 외부 열기. }
  if (AButton = mbLeft) and (ssCtrl in AShift) and (AX < ScrollBarRect.Left) then
  begin
    if MouseToCell(AX, AY, LCol, LRow) then
    begin
      var LHl := HyperlinkAt(LCol - 1, LRow - 1);
      if LHl <> 0 then
      begin
        var LUri := HyperlinkUri(LHl);
        if IsSafeHyperlink(LUri) then
        begin
          System.ShellExecute.ShellOpen(LUri);
          Exit;
        end;
      end;
    end;
  end;

  { 마우스 트래킹 활성 시 스크롤바/드래그 우회하고 VT 시퀀스 송신. }
  if IsMouseTrackingActive and (AX < ScrollBarRect.Left) then
  begin
    if MouseToCell(AX, AY, LCol, LRow) then
    begin
      case AButton of
        mbLeft:   LCb := 0;
        mbMiddle: LCb := 1;
        mbRight:  LCb := 2;
      else
      begin
        LCb := 0;
      end;

      end;
      LCb := LCb or MouseModifiersBits(AShift);
      SendMouseSequence(LCb, LCol, LRow, True);
      MouseCapture := True;
      Exit;
    end;
  end;

  { 트래킹 비활성 + 좌클릭 + 캔버스 영역 → 텍스트 선택 시작.
    싱글=Simple, 더블=Semantic(단어), 트리플=Lines(행), Alt=Block.
    Win32 는 native triple-click 을 알리지 않으므로 timing+위치 직접 추적. }
  if (AButton = mbLeft) and not IsMouseTrackingActive
     and (AX < ScrollBarRect.Left) then
  begin
    if MouseToCell(AX, AY, LCol, LRow) then
    begin
      { 멀티클릭 감지 — GetDoubleClickTime() ms 안에 ±5px 이내 클릭 누적. }
      var LDClick := Integer(GetDoubleClickTime);
      var LNow := GetTickCount;
      if (Integer(LNow - FLastClickTime) < LDClick) and
         (Abs(AX - FLastClickX) < 5) and (Abs(AY - FLastClickY) < 5) then
        Inc(FConsecutiveClicks)
      else
        FConsecutiveClicks := 1;
      FLastClickTime := LNow;
      FLastClickX := AX;
      FLastClickY := AY;

      var LKind: Byte;
      case FConsecutiveClicks of
        2: LKind := 2;   { Semantic — 단어 }
        3: begin LKind := 3; FConsecutiveClicks := 0; end;  { Lines — 행, 카운터 리셋 }
      else
        if ssAlt in AShift then LKind := 1   { Alt = block }
        else
        begin
          LKind := 0;                     { Simple }
        end;

      end;
      SelectionStart(LCol - 1, LRow - 1, LKind);
      FSelectingDrag := True;
      MouseCapture := True;
      Exit;
    end;
  end;

  { 스크롤바 영역 클릭 처리 — 좌클릭만. }
  if AButton = mbLeft then
  begin
    LSBR := ScrollBarRect;
    if (AX >= LSBR.Left) and (AX <= LSBR.Right) then
    begin
      if FScrollMax = 0 then
      begin
        Exit;
      end;

      LThumb := ScrollThumbRect;
      if (AY >= LThumb.Top) and (AY <= LThumb.Bottom) then
      begin
        { 썸 드래그 시작 }
        FScrollDraggingThumb := True;
        FScrollThumbDragOffset := AY - LThumb.Top;
        MouseCapture := True;
        Invalidate;
      end
      else
      begin
        { 트랙 위/아래 클릭 — 페이지 스크롤 }
        if AY < LThumb.Top then
          ScrollByLines(FPainter.Rows)
        else
          ScrollByLines(-FPainter.Rows);
      end;
      Exit;
    end;
  end;

  inherited;
end;

{ 휠을 스스로 받는다 — 선언부 주석 참조. }
procedure TTerminal.WMMouseWheel(var AMessage: TWMMouseWheel);
begin
  if DoMouseWheel(KeysToShiftState(AMessage.Keys), AMessage.WheelDelta,
    SmallPointToPoint(AMessage.Pos)) then
  begin
    AMessage.Result := 1;

    Exit;
  end;

  inherited;
end;

procedure TTerminal.Paint;
var
  LPS: TPaintStruct;
  LDC: HDC;
  LRect: TRect;
begin
  if not HandleAllocated then
    Exit;

  LDC := Canvas.Handle;
  try
    LRect := ClientRect;
    if (FPainter.BackBuffer.Width = 0) or (FPainter.BackBuffer.Height = 0) then
    begin
      var LBrush := CreateSolidBrush(ColorToRGB(FPainter.Colors.DefaultBg));
      try
        FillRect(LDC, LRect, LBrush);
      finally
        DeleteObject(LBrush);
      end;
    end
    else
    begin
      FPainter.BlitTo(LDC, LRect);
      // 셀 격자가 덮지 못한 자투리 영역을 채운다.
      var LBufW := FPainter.BackBuffer.Width;
      var LBufH := FPainter.BackBuffer.Height;
      if (LRect.Right > LBufW) or (LRect.Bottom > LBufH) then
      begin
        var LBrush := CreateSolidBrush(ColorToRGB(FPainter.Colors.DefaultBg));
        try
          if LRect.Right > LBufW then
            FillRect(LDC, Rect(LBufW, 0, LRect.Right, LRect.Bottom), LBrush);
          if LRect.Bottom > LBufH then
            FillRect(LDC, Rect(0, LBufH, LRect.Right, LRect.Bottom), LBrush);
        finally
          DeleteObject(LBrush);
        end;
      end;
    end;

    { Hyperlink underline overlay — hyperlink_id != 0 인 셀에 옅은 색 underline.
      hover 중이면 강조 색. cells 배열 row-major. }
    if (Length(FLastCells) > 0) and (FLastCols > 0) then
    begin
      var LPenNormal := CreatePen(PS_SOLID, 1, RGB($60, $A0, $E0));
      var LPenHover := CreatePen(PS_SOLID, 2, RGB($00, $80, $FF));
      try
        var LOldPen := SelectObject(LDC, LPenNormal);
        try
          for var LRowI := 0 to FLastRows - 1 do
          begin
            var LRunStart := -1;
            var LRunHl: UInt32 := 0;
            for var LColI := 0 to FLastCols - 1 do
            begin
              var LIdx := LRowI * FLastCols + LColI;
              if LIdx > High(FLastCells) then
              begin
                Break;
              end;

              var LHl := FLastCells[LIdx].HyperlinkId;
              if LHl <> 0 then
              begin
                if LRunStart < 0 then
                begin
                  LRunStart := LColI;
                  LRunHl := LHl;
                end;
              end
              else
              if LRunStart >= 0 then
              begin
                var LY := (LRowI + 1) * FPainter.CellH - 1;
                if LRunHl = FHoverHyperlinkId then
                  SelectObject(LDC, LPenHover)
                else
                  SelectObject(LDC, LPenNormal);
                MoveToEx(LDC, LRunStart * FPainter.CellW, LY, nil);
                LineTo(LDC, LColI * FPainter.CellW, LY);
                LRunStart := -1;
                LRunHl := 0;
              end;
            end;
            if LRunStart >= 0 then
            begin
              var LY := (LRowI + 1) * FPainter.CellH - 1;
              if LRunHl = FHoverHyperlinkId then
                SelectObject(LDC, LPenHover)
              else
                SelectObject(LDC, LPenNormal);
              MoveToEx(LDC, LRunStart * FPainter.CellW, LY, nil);
              LineTo(LDC, FLastCols * FPainter.CellW, LY);
            end;
          end;
        finally
          SelectObject(LDC, LOldPen);
        end;
      finally
        DeleteObject(LPenNormal);
        DeleteObject(LPenHover);
      end;
    end;

    { Search match highlight — 노란 박스로 매치 영역 강조. }
    if FSearchMatchLen > 0 then
    begin
      var LMRect := Rect(
        FSearchMatchCol * FPainter.CellW,
        FSearchMatchRow * FPainter.CellH,
        (FSearchMatchCol + FSearchMatchLen) * FPainter.CellW,
        (FSearchMatchRow + 1) * FPainter.CellH);
      var LOldROP := SetROP2(LDC, R2_NOTXORPEN);
      var LMatchPen := CreatePen(PS_SOLID, 2, RGB($FF, $D0, $00));
      var LOldPen := SelectObject(LDC, LMatchPen);
      try
        var LNullBrush := GetStockObject(NULL_BRUSH);
        var LOldBrush := SelectObject(LDC, LNullBrush);
        try
          Rectangle(LDC, LMRect.Left, LMRect.Top, LMRect.Right, LMRect.Bottom);
        finally
          SelectObject(LDC, LOldBrush);
        end;
      finally
        SelectObject(LDC, LOldPen);
        DeleteObject(LMatchPen);
        SetROP2(LDC, LOldROP);
      end;
    end;

    { 커서 — 백버퍼가 아니라 여기서 화면에 직접 얹는다.

      주의: 종전에는 백버퍼에 커서를 그려 두고 blink-off 사이클에 "한 번 더 invert 해서 지우는"
      식이었다. 그 구조로는 커서 색을 지정할 수 없고(색을 칠하면 원래 픽셀로 되돌릴 수 없다),
      커서가 화면 밖일 때 없는 커서를 만들어내는 버그도 있었다. blink-off 면 아예 안 그린다. }
    DrawCursor(LDC);

    { 우측 세로 스크롤바 페인트 — 트랙 + 썸. display_offset 기반. }
    var LSBR := ScrollBarRect;
    if (LSBR.Right > LSBR.Left) and (LSBR.Bottom > LSBR.Top) then
    begin
      var LTrackBrush := CreateSolidBrush(ColorToRGB(FPainter.Colors.DefaultBg));
      try
        FillRect(LDC, LSBR, LTrackBrush);
      finally
        DeleteObject(LTrackBrush);
      end;
      if FScrollMax > 0 then
      begin
        var LThumb := ScrollThumbRect;
        if (LThumb.Bottom > LThumb.Top) then
        begin
          var LThumbColor: COLORREF;
          if FScrollDraggingThumb then
            LThumbColor := RGB(160, 160, 160)
          else
            LThumbColor := RGB(96, 96, 96);
          var LThumbBrush := CreateSolidBrush(LThumbColor);
          try
            FillRect(LDC, LThumb, LThumbBrush);
          finally
            DeleteObject(LThumbBrush);
          end;
        end;
      end;
    end;
  finally
  end;
end;

function TTerminal.PaintsWithGdi: Boolean;
begin
  Result := True;
end;

procedure TTerminal.StoreRenderEvent(const AEvent: PRataRenderEvent);
var
  LCellsBytes: NativeUInt;
  LRectsBytes: NativeUInt;
  LTotal: NativeUInt;
  LBuf: TBytes;
  LDest: PByte;
  LEvCopy: TRataRenderEvent;
begin
  if AEvent = nil then
    Exit;

  LCellsBytes := AEvent.CellsLen * SizeOf(TRataCell);
  LRectsBytes := AEvent.DirtyCount * SizeOf(TRataRect);
  LTotal := SizeOf(TRataRenderEvent) + LCellsBytes + LRectsBytes;

  SetLength(LBuf, LTotal);
  LDest := PByte(@LBuf[0]);
  LEvCopy := AEvent^;

  // 이벤트 헤더 바로 뒤에 셀을 복사한다.
  if LCellsBytes > 0 then
    Move(AEvent.Cells^, (LDest + SizeOf(TRataRenderEvent))^, LCellsBytes);
  if LRectsBytes > 0 then
    Move(AEvent.DirtyRects^,
      (LDest + SizeOf(TRataRenderEvent) + LCellsBytes)^, LRectsBytes);

  LEvCopy.Cells := PRataCell(LDest + SizeOf(TRataRenderEvent));
  LEvCopy.DirtyRects := PRataRect(LDest + SizeOf(TRataRenderEvent) + LCellsBytes);
  PRataRenderEvent(LDest)^ := LEvCopy;

  EnterCriticalSection(FRenderLock);
  try
    FPendingBuf := LBuf;
    FPendingEvent := PRataRenderEvent(LDest);
  finally
    LeaveCriticalSection(FRenderLock);
  end;
end;

procedure TTerminal.ConsumePendingEvent(out AEvent: TRataRenderEvent;
  out ACells: TBytes; out AHasEvent: Boolean);
begin
  AHasEvent := False;
  EnterCriticalSection(FRenderLock);
  try
    if FPendingEvent <> nil then
    begin
      ACells := FPendingBuf;
      AEvent := FPendingEvent^;
      // 포인터를 로컬 사본 쪽으로 옮긴다.
      AEvent.Cells := PRataCell(@ACells[SizeOf(TRataRenderEvent)]);

      // 주의: DirtyCount = 0 이면 인덱스가 정확히 Length(ACells) 가 되어 범위를 벗어난다.
      //   포인터를 역참조하지는 않지만(DirtyCount=0 이므로) DEBUG 빌드는 범위 검사가 켜져 있어
      //   ERangeError 가 난다. dirty 가 빈 프레임은 실제로 나온다(변화 없는 request_render).
      if AEvent.DirtyCount > 0 then
      begin
        AEvent.DirtyRects := PRataRect(
          @ACells[SizeOf(TRataRenderEvent) + AEvent.CellsLen * SizeOf(TRataCell)]);
      end
      else
      begin
        AEvent.DirtyRects := nil;
      end;

      AHasEvent := True;
      FPendingEvent := nil;
      FPendingBuf := nil;
    end;
  finally
    LeaveCriticalSection(FRenderLock);
  end;
end;

procedure TTerminal.HandleRenderMessage;
var
  LEvent: TRataRenderEvent;
  LBuf: TBytes;
  LHas: Boolean;
begin
  ConsumePendingEvent(LEvent, LBuf, LHas);
  if not LHas then
    Exit;

  { blink-style 변경 시 타이머 재구성. style 1/3/5 = blinking. }
  if LEvent.CursorStyle <> FLastCursorStyle then
  begin
    FLastCursorStyle := LEvent.CursorStyle;
    ApplyBlinkState;
  end;

  FPainter.DrawEvent(@LEvent);
  FLastCursorX := LEvent.CursorX;
  FLastCursorY := LEvent.CursorY;
  FLastCursorVisible := LEvent.CursorVisible <> 0;
  { hyperlink hit-test 위해 마지막 셀 배열 보관. }
  FLastCols := LEvent.Cols;
  FLastRows := LEvent.Rows;
  if (LEvent.Cells <> nil) and (LEvent.CellsLen > 0) then
  begin
    SetLength(FLastCells, LEvent.CellsLen);
    Move(LEvent.Cells^, FLastCells[0], LEvent.CellsLen * SizeOf(TRataCell));
  end
  else
    SetLength(FLastCells, 0);
  UpdateScrollInfo;
  Invalidate;
end;

function TTerminal.HyperlinkAt(ACol, ARow: Integer): UInt32;
var
  LIdx: Integer;
begin
  Result := 0;
  if (ACol < 0) or (ARow < 0) then
  begin
    Exit;
  end;

  if (ACol >= FLastCols) or (ARow >= FLastRows) then
  begin
    Exit;
  end;

  LIdx := ARow * FLastCols + ACol;
  if (LIdx < 0) or (LIdx > High(FLastCells)) then
  begin
    Exit;
  end;

  Result := FLastCells[LIdx].HyperlinkId;
end;

procedure TTerminal.SetCursorBlink(AValue: TRataCursorBlink);
begin
  if FCursorBlink = AValue then
  begin
    Exit;
  end;

  FCursorBlink := AValue;
  ApplyBlinkState;   // 타이머 즉시 재구성(끄면 커서가 상시 표시로 남는다).
  Invalidate;
end;

procedure TTerminal.SetCursorBlinkInterval(AValue: Integer);
begin
  if AValue < 50 then
  begin
    AValue := 50;   // 너무 짧으면 깜빡임이 아니라 떨림이 된다.
  end;

  if FCursorBlinkInterval = AValue then
  begin
    Exit;
  end;

  FCursorBlinkInterval := AValue;
  FBlinkTimer.Interval := AValue;
end;

procedure TTerminal.SetCursorColor(AValue: TColor);
begin
  if FCursorColor = AValue then
  begin
    Exit;
  end;

  FCursorColor := AValue;
  Invalidate;
end;

procedure TTerminal.SetCursorStyle(AValue: TRataCursorStyle);
begin
  if FCursorStyle = AValue then
  begin
    Exit;
  end;

  FCursorStyle := AValue;
  ApplyBlinkState;   // csShell 이면 셸 스타일의 blinking 비트를 다시 본다.
  Invalidate;
end;

procedure TTerminal.SetScrollbackLines(AValue: Integer);
begin
  // 스크롤백 크기는 세션 생성 시점에 엔진으로 넘어간다 — 실행 중 변경은 다음 Start 부터.
  // 종전에는 필드에 직접 쓰게 두어, 실행 중 대입이 아무 일도 하지 않는데도 아무 흔적이
  // 남지 않았다(값만 바뀌고 동작은 그대로 → 조용한 오해).
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AValue > 1000000 then
  begin
    AValue := 1000000;
  end;

  if FScrollbackLines = AValue then
  begin
    Exit;
  end;

  FScrollbackLines := AValue;

  if FSession <> nil then
  begin
    TLog.Instance.Info(Format('ScrollbackLines 를 %d 로 변경 — 현재 세션에는 적용되지 않고 다음 Start 부터 반영된다.',
      [AValue]), 'Terminal');
  end;
end;

function TTerminal.EffectiveCursorStyle: Byte;
begin
  // DECSCUSR: 0/1=blink block, 2=steady block, 3=blink underline, 4=steady underline,
  //           5=blink bar, 6=steady bar.
  case FCursorStyle of
    csBlock:     Result := 2;
    csUnderline: Result := 4;
    csBar:       Result := 6;
  else
    Result := FLastCursorStyle;   // csShell — 셸이 보낸 값 그대로.
  end;
end;

procedure TTerminal.ApplyBlinkState;
begin
  FBlinkVisible := True;

  case FCursorBlink of
    cbOn:
      begin
        // 셸이 blinking 을 요청하지 않아도 깜빡인다. PowerShell 은 요청하지 않는데
        // (스타일 2 = steady block), Windows Terminal·conhost 는 기본으로 깜빡이므로
        // 그 기대에 맞춘다 — 이것이 기본값이다.
        FBlinkTimer.Enabled := True;
      end;
    cbOff:
      begin
        FBlinkTimer.Enabled := False;
      end;
  else
    // cbShell — DECSCUSR 스타일의 LSB 가 blinking 비트다(1/3/5 = blinking).
    FBlinkTimer.Enabled := (EffectiveCursorStyle and 1) <> 0;
  end;
end;

function TTerminal.IsSafeHyperlink(const AUri: string): Boolean;
const
  // 화이트리스트. 여기에 없는 스킴(file/UNC/프로토콜 핸들러)은 열지 않는다.
  SAFE_SCHEMES: array[0..2] of string = ('http://', 'https://', 'mailto:');
begin
  Result := False;

  if AUri = '' then
  begin
    Exit;
  end;

  // 제어문자가 섞인 URI 는 신뢰하지 않는다(터미널 출력이라 얼마든지 들어올 수 있다).
  for var I := Low(AUri) to High(AUri) do
  begin
    if AUri[I] < ' ' then
    begin
      Exit;
    end;
  end;

  for var LScheme in SAFE_SCHEMES do
  begin
    if AUri.StartsWith(LScheme, True) then
    begin
      Exit(True);
    end;
  end;
end;

function TTerminal.ShouldDrawCursor: Boolean;
begin
  Result := FLastCursorVisible
    and (not FBlinkTimer.Enabled or FBlinkVisible);
end;

procedure TTerminal.DrawCursor(ADC: HDC);
begin
  if (FPainter = nil) or not ShouldDrawCursor then
  begin
    Exit;
  end;

  var LRect := RataCursorRect(EffectiveCursorStyle, FLastCursorX, FLastCursorY,
    FPainter.CellW, FPainter.CellH);

  if FCursorColor = clNone then
  begin
    // 반전 — 터미널 관행. 어떤 배경에서도 보이고, 블록 커서 아래 글자가 배경색으로 드러난다.
    InvertRect(ADC, LRect);
    Exit;
  end;

  var LBrush := CreateSolidBrush(ColorToRGB(FCursorColor));
  try
    Winapi.Windows.FillRect(ADC, LRect, LBrush);
  finally
    DeleteObject(LBrush);
  end;
end;

procedure TTerminal.DoBlinkTick(ASender: TObject);
begin
  FBlinkVisible := not FBlinkVisible;

  // 주의: 커서 사각형만 무효화한다.
  //   종전에는 Invalidate(전체)라, 530ms 마다 백버퍼 전체 BitBlt + 하이퍼링크 스캔 루프 +
  //   스크롤바 재도색을 돌렸다. 세션이 죽어 있어도, 포커스가 없어도, 앱이 유휴여도 계속.
  if not HandleAllocated or (FPainter = nil) or not FLastCursorVisible then
  begin
    Exit;
  end;

  var LRect := RataCursorRect(EffectiveCursorStyle, FLastCursorX, FLastCursorY,
    FPainter.CellW, FPainter.CellH);

  Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TTerminal.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  AMessage.Result := DLGC_WANTALLKEYS or DLGC_WANTARROWS or
    DLGC_WANTCHARS or DLGC_WANTTAB;
end;

procedure TTerminal.WMRataRender(var AMessage: TMessage);
begin
  HandleRenderMessage;
end;

procedure TTerminal.WMRataExit(var AMessage: TMessage);
begin
  { told already, or a shell before the one that runs now }
  if InterlockedExchange(FEndPending, 0) = 0 then
    Exit;
  FActive := False;
  FExitCode := AMessage.LParam;
  if Assigned(FOnExit) then
    FOnExit(Self, FExitCode);
end;

procedure TTerminal.WMRataTitle(var AMessage: TMessage);
begin
  EnterCriticalSection(FTitleLock);
  try
    FTitle := FPendingTitle;
  finally
    LeaveCriticalSection(FTitleLock);
  end;
  if Assigned(FOnTitleChange) then
    FOnTitleChange(Self, FTitle);
end;

procedure TTerminal.WMRataBell(var AMessage: TMessage);
begin
  if Assigned(FOnBell) then
    FOnBell(Self);
end;

procedure TTerminal.WMRataClipboard(var AMessage: TMessage);
var
  LText: string;
begin
  // OSC 52 클립보드 적재 — 워커 스레드가 마샬링한 텍스트를 메인 스레드에서 Clipboard 에 반영.
  EnterCriticalSection(FClipboardLock);
  try
    LText := FPendingClipboard;
  finally
    LeaveCriticalSection(FClipboardLock);
  end;

  if LText = '' then
    Exit;

  try
    Vcl.Clipbrd.Clipboard.AsText := LText;
  except
    // 클립보드 lock 실패는 무시 — 다른 앱이 점유 중일 수 있음(사용자가 다시 시도 가능).
  end;
end;

{ ---- 입력 ---- }

procedure TTerminal.WMKeyDown(var AMessage: TWMKeyDown);
var
  LMods: UInt32;
begin
  if FReadOnly or (FSession = nil) then
    Exit;

  // IME 조합 중에는 키를 가로채지 않는다 — IME 가 Backspace 로 자모를 지우고, Enter 로 확정하고,
  // Escape 로 취소해야 한다.
  if FComposing then
  begin
    inherited;
    Exit;
  end;

  LMods := 0;
  if GetKeyState(VK_SHIFT) and $8000 <> 0 then
  begin
    LMods := LMods or RATA_MOD_SHIFT;
  end;

  if GetKeyState(VK_CONTROL) and $8000 <> 0 then
  begin
    LMods := LMods or RATA_MOD_CTRL;
  end;

  if GetKeyState(VK_MENU) and $8000 <> 0 then
  begin
    LMods := LMods or RATA_MOD_ALT;
  end;

  // Ctrl+Shift+C — 선택 영역 복사 (셸로 보내지 않음).
  if (AMessage.CharCode = Ord('C')) and
     (LMods and RATA_MOD_CTRL <> 0) and (LMods and RATA_MOD_SHIFT <> 0) then
  begin
    CopySelection;
    AMessage.Result := 0;
    Exit;
  end;
  // Ctrl+Shift+F — 인라인 검색 다이얼로그.
  if (AMessage.CharCode = Ord('F')) and
     (LMods and RATA_MOD_CTRL <> 0) and (LMods and RATA_MOD_SHIFT <> 0) then
  begin
    ShowSearchDialog;
    AMessage.Result := 0;
    Exit;
  end;
  // F3 / Shift+F3 — 다음 / 이전 매치.
  if (AMessage.CharCode = VK_F3) and (FLastSearchPattern <> '') then
  begin
    if (LMods and RATA_MOD_SHIFT <> 0) then
      SearchAgain(False)
    else
      SearchAgain(True);
    AMessage.Result := 0;
    Exit;
  end;
  // Ctrl+Shift+Space — VI navigation mode 토글.
  if (AMessage.CharCode = VK_SPACE) and
     (LMods and RATA_MOD_CTRL <> 0) and (LMods and RATA_MOD_SHIFT <> 0) then
  begin
    ToggleViMode;
    AMessage.Result := 0;
    Exit;
  end;

  // VI mode 활성 — 키를 motion 으로 해석. PTY 송신 차단.
  if ViModeActive then
  begin
    case AMessage.CharCode of
      VK_ESCAPE:  ToggleViMode;  // Esc 로 VI 모드 종료
      VK_LEFT:    ViMotion(RATA_VIM_LEFT);
      VK_RIGHT:   ViMotion(RATA_VIM_RIGHT);
      VK_UP:      ViMotion(RATA_VIM_UP);
      VK_DOWN:    ViMotion(RATA_VIM_DOWN);
      VK_HOME:    ViMotion(RATA_VIM_FIRST);
      VK_END:     ViMotion(RATA_VIM_LAST);
      // PageUp/PageDown — Scroll 이 AfterScroll(렌더 요청 + 다시 그리기)까지 수행한다.
      VK_PRIOR:   Scroll(FPainter.Rows);
      VK_NEXT:    Scroll(-FPainter.Rows);
    end;
    AMessage.Result := 0;
    Exit;
  end;
  // Ctrl+Shift+V — 클립보드 붙여넣기 (시스템 텍스트 → send_text).
  // Shift+Insert too, as in every terminal: an input program that pastes what it made (UniKey) sends it
  if ((AMessage.CharCode = Ord('V')) and
      (LMods and RATA_MOD_CTRL <> 0) and (LMods and RATA_MOD_SHIFT <> 0)) or
     ((AMessage.CharCode = VK_INSERT) and (LMods = RATA_MOD_SHIFT)) then
  begin
    var LText := Vcl.Clipbrd.Clipboard.AsText;
    if LText <> '' then
    begin
      SendText(LText);
    end;

    AMessage.Result := 0;
    Exit;
  end;

  // 여기서는 특수키/조합키만 넘긴다. 출력 가능한 문자는 WM_CHAR 로 온다.
  case AMessage.CharCode of
    VK_BACK, VK_TAB, VK_RETURN, VK_ESCAPE,
    VK_PRIOR, VK_NEXT, VK_END, VK_HOME,
    VK_LEFT, VK_UP, VK_RIGHT, VK_DOWN,
    VK_INSERT, VK_DELETE,
    VK_F1..VK_F12:
      begin
        if Assigned(rata_session_send_key) then
        begin
          { 입력 시 scroll-to-bottom + 선택 해제 (xterm 표준). }
          if FScrollOffset > 0 then
            rata_session_scroll_to_bottom(FSession);
          SelectionClear;
          rata_session_send_key(FSession, AMessage.CharCode, LMods);
        end;
        AMessage.Result := 0;
        Exit;
      end;
  else
    if (LMods and RATA_MOD_CTRL <> 0)
       and (AMessage.CharCode >= Ord('A')) and (AMessage.CharCode <= Ord('Z')) then
    begin
      if Assigned(rata_session_send_key) then
      begin
        if FScrollOffset > 0 then
          rata_session_scroll_to_bottom(FSession);
        SelectionClear;
        rata_session_send_key(FSession, AMessage.CharCode, LMods);
      end;
      AMessage.Result := 0;
      Exit;
    end;
  end;

  inherited;
end;

procedure TTerminal.WMSysKeyDown(var AMessage: TWMKeyDown);
begin
  // Alt 조합은 터미널에서 Meta 키로 쓰이므로 대부분 WMKeyDown 으로 넘겨 PTY 로 보낸다.
  // 다만 시스템 창 명령키는 OS 에게 돌려줘야 한다 — 그러지 않으면 터미널이 포커스를 쥔
  // 동안 Alt+F4 로 창을 닫을 수 없다(VK_F4 가 아래 VK_F1..VK_F12 케이스에 먹힌다).
  if (AMessage.CharCode = VK_F4)      // Alt+F4    — 창 닫기
    or (AMessage.CharCode = VK_SPACE) // Alt+Space — 시스템 메뉴
    or (AMessage.CharCode = VK_TAB)   // Alt+Tab   — 창 전환
    or (AMessage.CharCode = VK_ESCAPE) then
  begin
    inherited;
    Exit;
  end;

  WMKeyDown(AMessage);
end;

procedure TTerminal.WMChar(var AMessage: TWMChar);
begin
  if FReadOnly or (FSession = nil) then
    Exit;

  // WM_CHAR 로 들어오는 제어 코드는 거른다(WM_KEYDOWN 에서 이미 처리했다).
  if AMessage.CharCode < $20 then
    Exit;

  // VI mode 활성 — letter 키를 motion 으로 해석, PTY 송신 차단.
  if ViModeActive then
  begin
    case Char(AMessage.CharCode) of
      'h': ViMotion(RATA_VIM_LEFT);
      'j': ViMotion(RATA_VIM_DOWN);
      'k': ViMotion(RATA_VIM_UP);
      'l': ViMotion(RATA_VIM_RIGHT);
      '0': ViMotion(RATA_VIM_FIRST);
      '^': ViMotion(RATA_VIM_FIRST_OCCUPIED);
      '$': ViMotion(RATA_VIM_LAST);
      'w': ViMotion(RATA_VIM_WORD_RIGHT);
      'b': ViMotion(RATA_VIM_WORD_LEFT);
      'e': ViMotion(RATA_VIM_WORD_RIGHT_END);
      'W': ViMotion(RATA_VIM_SEMANTIC_RIGHT);
      'B': ViMotion(RATA_VIM_SEMANTIC_LEFT);
      'E': ViMotion(RATA_VIM_SEMANTIC_RIGHT_END);
      'H': ViMotion(RATA_VIM_HIGH);
      'M': ViMotion(RATA_VIM_MIDDLE);
      'L': ViMotion(RATA_VIM_LOW);
      '{': ViMotion(RATA_VIM_PARAGRAPH_UP);
      '}': ViMotion(RATA_VIM_PARAGRAPH_DOWN);
      '%': ViMotion(RATA_VIM_BRACKET);
      'y': CopySelection;  // yank — 현재 선택을 클립보드 복사
      'i': ToggleViMode;   // i = insert mode (VI 종료)
    end;
    Exit;
  end;

  { 주의: BMP 밖 문자(이모지 등)는 WM_CHAR 가 서로게이트 페어를 '두 번'에 나눠 보낸다.
    각각을 단독으로 UTF8Encode 하면 유효하지 않은 UTF-8(단독 서로게이트)이 PTY 로 나가
    셸이 깨진 바이트를 받는다. high 를 보관했다가 low 가 오면 합쳐서 보낸다. }
  var LCh := Char(AMessage.CharCode);

  if (LCh >= #$D800) and (LCh <= #$DBFF) then
  begin
    FPendingHighSurrogate := LCh;   // high — 짝을 기다린다.
    Exit;
  end;

  if (LCh >= #$DC00) and (LCh <= #$DFFF) then
  begin
    if FPendingHighSurrogate <> #0 then
    begin
      SendText(FPendingHighSurrogate + LCh);
      FPendingHighSurrogate := #0;
    end;

    // 짝 없는 low 는 버린다 — 단독으로는 유효한 문자가 아니다.
    Exit;
  end;

  // 일반 문자. 앞서 온 high 가 짝을 못 만났다면 버린다(깨진 시퀀스를 흘려보내지 않는다).
  FPendingHighSurrogate := #0;
  SendText(LCh);
end;

procedure TTerminal.WMImeChar(var AMessage: TMessage);
begin
  // 확정 문자열은 WMImeComposition 에서 GCS_RESULTSTR 로 직접 읽는다. 중복 입력을 막으려고
  // WM_IME_CHAR 는 삼킨다. 이 메시지는 핸들러가 GCS_RESULTSTR 를 걷어내지 않을 때
  // DefWindowProc 이 만들어 낸다 — 우리는 걷어내므로 거의 오지 않지만, 방어적으로 무력화한다.
  AMessage.Result := 0;
end;

procedure TTerminal.UpdateImeWindow;
begin
  if FPainter = nil then
    Exit;

  var LPos := Point(FLastCursorX * FPainter.CellW, FLastCursorY * FPainter.CellH);

  { 주의: ImeSetCompositionPos 로 조합창과 후보창 제외 영역을 함께 준다 — 조합창만 잡으면
    일본어·중국어에서 후보 목록이 입력 지점을 덮는다. }
  ImeSetCompositionPos(Handle, LPos, FPainter.CellH, ClientRect);

  // 조합 폰트를 터미널 폰트에 맞춘다. 이게 없으면 IME 가 조합 중인 글자를 기본 UI 폰트
  // (보통 12pt Segoe UI)로 그려, 주변 셀보다 눈에 띄게 크게 보인다.
  ImeSetCompositionFont(Handle, Font.Name, FPainter.CellH,
    TFontStyle.fsBold in Font.Style, TFontStyle.fsItalic in Font.Style);
end;

function HangulCellWidth(const AText: string): Integer;
var
  LCh: Cardinal;
begin
  // 동아시아 전각 폭 근사. IME 창 배치용으로는 충분하다 — 어긋나더라도 셸이 보내는
  // 다음 렌더 스냅샷이 바로잡는다.
  Result := 0;
  for var I := 1 to Length(AText) do
  begin
    LCh := Ord(AText[I]);
    if ((LCh >= $1100) and (LCh <= $115F)) or
       ((LCh >= $2E80) and (LCh <= $303E)) or
       ((LCh >= $3041) and (LCh <= $33FF)) or
       ((LCh >= $3400) and (LCh <= $4DBF)) or
       ((LCh >= $4E00) and (LCh <= $9FFF)) or
       ((LCh >= $A000) and (LCh <= $A4CF)) or
       ((LCh >= $A960) and (LCh <= $A97F)) or
       ((LCh >= $AC00) and (LCh <= $D7A3)) or
       ((LCh >= $F900) and (LCh <= $FAFF)) or
       ((LCh >= $FE30) and (LCh <= $FE4F)) or
       ((LCh >= $FF00) and (LCh <= $FF60)) or
       ((LCh >= $FFE0) and (LCh <= $FFE6)) then
      Inc(Result, 2)
    else
      Inc(Result, 1);
  end;
end;

procedure TTerminal.DoExit;
begin
  { 주의: <b>떠나기 전에 조합을 확정한다.</b> 입력기는 창이 포커스를 잃어도 조합을 알아서
    끝내 주지 않는다 — 조합 중이던 글자는 셸에 닿지 못한 채 <b>사라진다</b>.
    확정 문자열은 WM_IME_COMPOSITION 으로 <b>동기로</b> 되돌아오므로, 이 줄이 끝난
    시점에는 이미 SendText 로 셸에 흘러가 있다. }
  if FComposing and HandleAllocated then
  begin
    ImeComplete(Handle);
  end;

  inherited;
end;

procedure TTerminal.WMImeStartComposition(var AMessage: TMessage);
begin
  FComposing := True;
  UpdateImeWindow;
  inherited;
end;

procedure TTerminal.WMImeEndComposition(var AMessage: TMessage);
begin
  FComposing := False;
  inherited;
end;

procedure TTerminal.WMImeComposition(var AMessage: TMessage);
var
  LText: string;
begin
  // 1) 확정 결과를 먼저 처리한다 — 그래야 FLastCursorX 가 전진해서, 2) 에서 설정할 조합
  //    윈도우가 올바른 셀에 놓인다.
  if (AMessage.LParam and GCS_RESULTSTR) <> 0 then
  begin
    LText := ImeGetString(Handle, GCS_RESULTSTR);
    if (LText <> '') and (not FReadOnly) and (FSession <> nil) then
    begin
      SendText(LText);
      // 커서 전진을 미리 반영한다. TUI 호스트(예: claude)는 입력을 에코 없이 소비하므로
      // 셸 커서가 전진하지 않아 다음 조합이 겹쳐 그려진다. 셸이 실제로 에코하면 다음
      // 렌더 스냅샷이 FLastCursorX 를 바로잡는다.
      Inc(FLastCursorX, HangulCellWidth(LText));
      if (FPainter <> nil) and (FLastCursorX >= FPainter.Cols) then
      begin
        Inc(FLastCursorY);
        FLastCursorX := 0;
      end;
    end;

    // GCS_RESULTSTR 를 걷어내, DefWindowProc 이 WM_IME_CHAR 까지 보내지 않게 한다
    // (그러면 입력이 중복된다).
    AMessage.LParam := AMessage.LParam and not GCS_RESULTSTR;
  end;

  // 2) (새로 시작됐을 수도 있는) 조합 문자열을 위해 조합 윈도우 위치를 고정한다.
  if (AMessage.LParam and GCS_COMPSTR) <> 0 then
    UpdateImeWindow;

  inherited;
end;

{ ---- Operations ---- }

{ This process's environment with AAdded's NAME=VALUE lines put in, each entry ended by #0; a name both have (in any
  case) takes AAdded's value. TERM and COLORTERM are set when neither has them, as for a shell started without AAdded. }
function MergedEnvironment(AAdded: TStrings): string;
begin
  var Entries := autofree TStringList.Create;
  var Block := GetEnvironmentStringsW;
  if Block = nil then
    RaiseLastOSError;
  try
    var Entry := Block;
    while Entry^ <> #0 do
    begin
      var Text: string := Entry;
      Entries.Add(Text);
      Inc(Entry, Length(Text) + 1);
    end;
  finally
    FreeEnvironmentStringsW(Block);
  end;
  { from 2: a drive's current directory is kept as =C:=C:\folder }
  var Put := procedure(const AText: string; AReplaces: Boolean)
    begin
      var Name := Copy(AText, 1, Pos('=', AText, 2));
      if Name = '' then
        Exit;
      for var I := 0 to Entries.Count - 1 do
        if Entries[I].StartsWith(Name, True) then
        begin
          if AReplaces then
            Entries[I] := AText;
          Exit;
        end;
      Entries.Add(AText);
    end;
  for var I := 0 to AAdded.Count - 1 do
    Put(AAdded[I], True);
  Put('TERM=xterm-256color', False);
  Put('COLORTERM=truecolor', False);
  Result := '';
  for var I := 0 to Entries.Count - 1 do
    Result := Result + Entries[I] + #0;
end;

procedure TTerminal.Start;
var
  LOpts: TRataSpawnOptions;
  LShellPath: UTF8String;
  LShellArgs: UTF8String;
  LCwd: UTF8String;
  LEnvBlock: UTF8String;
  LRes: TRataResult;
begin
  if FActive then
  begin
    Exit;
  end;

  // 주의: 셸이 스스로 종료하면 WMRataExit 은 FActive 만 False 로 내리고 FSession 은 남긴다
  //   (OnExit 핸들러가 마지막 화면·선택을 조회할 수 있어야 하므로 의도적이다).
  //   그 상태에서 다시 Start 하면 아래 rata_session_create 가 FSession 을 덮어써, 이전 세션이
  //   영영 회수되지 않는다 — Rust 측 ConPTY·스레드·스크롤백까지 통째로 누수된다.
  //   'exit 치고 [시작] 다시 누르기'라는 가장 자연스러운 조작에서 매번 새는 경로였다.
  if FSession <> nil then
  begin
    Stop(0);   // 이미 죽은 프로세스라 즉시 반환한다.
  end;

  if not RataIsLoaded then
  begin
    if not RataLoadLibrary then
    begin
      raise ETerminalError.Create(SRes(@STerminalShellDllLoadFailed));
    end;
  end;

  FEndPending := 0;
  FillChar(LOpts, SizeOf(LOpts), 0);
  LShellPath := UTF8Encode(FShellPath);
  LShellArgs := UTF8Encode(FShellArgs);
  LCwd := UTF8Encode(FWorkingDir);

  if Length(LShellPath) > 0 then
  begin
    LOpts.ShellPathUtf8 := PByte(@LShellPath[1]);
    LOpts.ShellPathLen := Length(LShellPath);
  end;
  if Length(LShellArgs) > 0 then
  begin
    LOpts.ShellArgsUtf8 := PByte(@LShellArgs[1]);
    LOpts.ShellArgsLen := Length(LShellArgs);
  end;
  if Length(LCwd) > 0 then
  begin
    LOpts.CwdUtf8 := PByte(@LCwd[1]);
    LOpts.CwdLen := Length(LCwd);
  end;
  if FEnvironment.Count > 0 then
  begin
    LEnvBlock := UTF8Encode(MergedEnvironment(FEnvironment));
    LOpts.EnvUtf8 := PByte(@LEnvBlock[1]);
    LOpts.EnvLen := Length(LEnvBlock);
  end;

  HandleNeeded;

  LOpts.Cols := CalcCols;
  LOpts.Rows := CalcRows;
  LOpts.Scrollback := UInt32(FScrollbackLines);
  FPainter.Resize(LOpts.Cols, LOpts.Rows);

  LRes := rata_session_create(@LOpts, FSession);
  if LRes <> RATA_OK then
    raise ETerminalError.Create(SRes(@STerminalSessionCreateFailed) + RataResultText(LRes));

  rata_session_set_callbacks(FSession,
    @RataRenderProc, @RataExitProc, @RataBellProc, @RataTitleProc, Self);
  if Assigned(rata_session_set_clipboard_callback) then
    rata_session_set_clipboard_callback(FSession, @RataClipboardProc, Self);

  // 주의: lumishell.dll 은 셸을 띄울 때 표준 핸들을 지정하지 않는다. 이 프로그램을 콘솔(Git Bash 등)에서
  //   띄웠으면 셸이 그 표준 입출력을 물려받아, 출력이 띄운 콘솔로 가고 입력은 터미널에 오지 않는다.
  //   셸을 띄우는 동안만 표준 핸들을 비워 둔다(GUI 프로그램이라 그사이 표준 출력을 쓰는 곳이 없다).
  var LStdIn := GetStdHandle(STD_INPUT_HANDLE);
  var LStdOut := GetStdHandle(STD_OUTPUT_HANDLE);
  var LStdErr := GetStdHandle(STD_ERROR_HANDLE);
  SetStdHandle(STD_INPUT_HANDLE, 0);
  SetStdHandle(STD_OUTPUT_HANDLE, 0);
  SetStdHandle(STD_ERROR_HANDLE, 0);
  try
    LRes := rata_session_start(FSession);
  finally
    SetStdHandle(STD_INPUT_HANDLE, LStdIn);
    SetStdHandle(STD_OUTPUT_HANDLE, LStdOut);
    SetStdHandle(STD_ERROR_HANDLE, LStdErr);
  end;

  if LRes <> RATA_OK then
  begin
    rata_session_destroy(FSession);
    FSession := nil;
    raise ETerminalError.Create(SRes(@STerminalSessionStartFailed) + RataResultText(LRes));
  end;

  FActive := True;
  if Assigned(FOnStarted) then
    FOnStarted(Self);
end;

procedure TTerminal.Stop(ATimeoutMs: Cardinal);
begin
  if FSession = nil then
  begin
    FActive := False;
    Exit;
  end;
  { 콜백을 먼저 nil 로 끊는다 — terminate/destroy 사이 in-flight 콜백이 destroyed
    인스턴스로 PostMessage 하는 것을 막음. Stop(0) 으로 빠르게 종료할 때 특히 중요. }
  if Assigned(rata_session_set_callbacks) then
    rata_session_set_callbacks(FSession, nil, nil, nil, nil, nil);
  if Assigned(rata_session_set_clipboard_callback) then
    rata_session_set_clipboard_callback(FSession, nil, nil);
  if Assigned(rata_session_terminate) then
    rata_session_terminate(FSession, ATimeoutMs);
  if Assigned(rata_session_destroy) then
    rata_session_destroy(FSession);
  FSession := nil;
  FActive := False;
end;

procedure TTerminal.Restart;
begin
  Stop;
  Start;
end;

procedure TTerminal.SendText(const AText: string);
var
  LBytes: UTF8String;
  LWrapped: string;
begin
  if (FSession = nil) or (AText = '') then
    Exit;

  { 입력 시 자동 처리:
    1) 스크롤백 위로 올라가 있으면 live edge 로 복귀 (xterm 표준)
    2) 텍스트 선택 자동 해제 (선택은 시각적 — 실제 텍스트 흐름과 분리)
    3) 셸이 bracketed paste mode advertise 했고 multi-char 입력이면 paste wrap }
  if FScrollOffset > 0 then
    if Assigned(rata_session_scroll_to_bottom) then
      rata_session_scroll_to_bottom(FSession);
  SelectionClear;

  if ((ModeFlags and RATA_MODE_BRACKETED_PASTE) <> 0) and
     (Length(AText) > 1) then
    LWrapped := #27'[200~' + AText + #27'[201~'
  else
    LWrapped := AText;

  LBytes := UTF8Encode(LWrapped);
  rata_session_send_text(FSession, PByte(@LBytes[1]), Length(LBytes));
end;

procedure TTerminal.SendKey(AVk, AMods: Word);
begin
  if FSession = nil then
    Exit;
  rata_session_send_key(FSession, AVk, AMods);
end;

function TTerminal.GetCols: Integer;
var
  LC: UInt16;
  LR: UInt16;
begin
  if (FSession = nil) or not Assigned(rata_session_get_size) then
    Exit(0);
  rata_session_get_size(FSession, LC, LR);
  Result := LC;
end;

function TTerminal.GetRows: Integer;
var
  LC: UInt16;
  LR: UInt16;
begin
  if (FSession = nil) or not Assigned(rata_session_get_size) then
    Exit(0);
  rata_session_get_size(FSession, LC, LR);
  Result := LR;
end;

function TTerminal.IsAlive: Boolean;
begin
  Result := (FSession <> nil)
    and Assigned(rata_session_is_alive)
    and (rata_session_is_alive(FSession) <> 0);
end;

function TTerminal.ScrollPosition: Cardinal;
begin
  UpdateScrollInfo;   // 세션이 진실의 원천 — 캐시된 값이 낡았을 수 있다.
  Result := FScrollOffset;
end;

function TTerminal.ScrollHistoryLines: Cardinal;
begin
  UpdateScrollInfo;
  Result := FScrollMax;
end;

procedure TTerminal.Scroll(ALines: Integer);
begin
  if (FSession <> nil) and Assigned(rata_session_scroll) then
  begin
    rata_session_scroll(FSession, ALines);
    AfterScroll;
  end;
end;

procedure TTerminal.ScrollToTop;
begin
  if (FSession <> nil) and Assigned(rata_session_scroll_to_top) then
  begin
    rata_session_scroll_to_top(FSession);
    AfterScroll;
  end;
end;

procedure TTerminal.ScrollToBottom;
begin
  if (FSession <> nil) and Assigned(rata_session_scroll_to_bottom) then
  begin
    rata_session_scroll_to_bottom(FSession);
    AfterScroll;
  end;
end;

procedure TTerminal.ClearHistory;
begin
  if (FSession <> nil) and Assigned(rata_session_clear_history) then
  begin
    rata_session_clear_history(FSession);
    UpdateScrollInfo;
    Invalidate;
  end;
end;

procedure TTerminal.SoftReset;
begin
  if (FSession <> nil) and Assigned(rata_session_reset) then
  begin
    rata_session_reset(FSession);
    Invalidate;
  end;
end;

function TTerminal.ChildPid: UInt32;
begin
  if (FSession = nil) or not Assigned(rata_session_get_child_pid) then
    Exit(0);
  Result := rata_session_get_child_pid(FSession);
end;

function TTerminal.CurrentExitCode: Integer;
begin
  if (FSession = nil) or not Assigned(rata_session_get_exit_code) then
    Exit(0);
  Result := rata_session_get_exit_code(FSession);
end;

function TTerminal.ModeFlags: UInt32;
begin
  if (FSession = nil) or not Assigned(rata_session_get_mode_flags) then
    Exit(0);
  Result := rata_session_get_mode_flags(FSession);
end;

function TTerminal.AltActive: Boolean;
begin
  Result := (ModeFlags and RATA_MODE_ALT_SCREEN) <> 0;
end;

function TTerminal.CurrentCwd: string;
var
  LBuf: TBytes;
  LLen: NativeUInt;
begin
  Result := '';
  if (FSession = nil) or not Assigned(rata_session_get_cwd) then
  begin
    Exit;
  end;

  LLen := rata_session_get_cwd(FSession, nil, 0);
  if LLen = 0 then
  begin
    Exit;
  end;

  SetLength(LBuf, LLen + 1);
  LLen := rata_session_get_cwd(FSession, @LBuf[0], Length(LBuf));
  if LLen > 0 then
    Result := TEncoding.UTF8.GetString(LBuf, 0, LLen);
end;

function TTerminal.HyperlinkUri(AId: UInt32): string;
var
  LBuf: TBytes;
  LLen: NativeUInt;
begin
  Result := '';
  if (FSession = nil) or (AId = 0) or not Assigned(rata_session_get_hyperlink) then
    Exit;
  LLen := rata_session_get_hyperlink(FSession, AId, nil, 0);
  if LLen = 0 then
  begin
    Exit;
  end;

  SetLength(LBuf, LLen + 1);
  LLen := rata_session_get_hyperlink(FSession, AId, @LBuf[0], Length(LBuf));
  if LLen > 0 then
    Result := TEncoding.UTF8.GetString(LBuf, 0, LLen);
end;

procedure TTerminal.ToggleViMode;
begin
  if (FSession <> nil) and Assigned(rata_session_toggle_vi_mode) then
    rata_session_toggle_vi_mode(FSession);
end;

function TTerminal.ViModeActive: Boolean;
begin
  Result := (FSession <> nil) and Assigned(rata_session_vi_mode_active)
    and (rata_session_vi_mode_active(FSession) <> 0);
end;

procedure TTerminal.ViMotion(AKind: Byte);
begin
  if (FSession <> nil) and Assigned(rata_session_vi_motion) then
    rata_session_vi_motion(FSession, AKind);
end;

procedure TTerminal.ShowSearchDialog;
const
  C_BAR_H = 28;
  C_BTN_W = 60;
  C_CLOSE_W = 24;
  C_MARGIN = 4;
var
  LPanel: TPanel;
  LEdit: TEdit;
  LNextBtn: TButton;
  LPrevBtn: TButton;
  LCloseBtn: TButton;
  LX: Integer;
begin
  if FSearchBar <> nil then
  begin
    if FSearchEdit <> nil then
      Winapi.Windows.SetFocus(FSearchEdit.Handle);
    Exit;
  end;
  { 검색바는 실행 중에 붙으므로 VCL 이 올려 주지 않는다 — 치수를 여기서 현재 DPI 로 올린다. }
  var LBarH := MulDiv(C_BAR_H, CurrentPPI, 96);
  var LBtnW := MulDiv(C_BTN_W, CurrentPPI, 96);
  var LCloseW := MulDiv(C_CLOSE_W, CurrentPPI, 96);
  var LMargin := MulDiv(C_MARGIN, CurrentPPI, 96);
  var LCtlH := MulDiv(22, CurrentPPI, 96);

  LPanel := TPanel.Create(Self);
  LPanel.Parent := Self;
  LPanel.Align := alTop;
  LPanel.Height := LBarH;
  { SC 패널은 Color 를 직접 칠한다 — VCL 시절의 BevelOuter/ParentBackground 는 없다. }
  LPanel.Color := RGB($30, $30, $30);
  FSearchBar := LPanel;

  LX := LMargin;
  LCloseBtn := TButton.Create(LPanel);
  LCloseBtn.Parent := LPanel;
  LCloseBtn.SetBounds(LX, (LBarH - LCtlH) div 2, LCloseW, LCtlH);
  LCloseBtn.Caption := 'X';
  LCloseBtn.OnClick := DoSearchCloseClick;
  Inc(LX, LCloseW + LMargin);

  LEdit := TEdit.Create(LPanel);
  LEdit.Parent := LPanel;
  LEdit.SetBounds(LX, (LBarH - LCtlH) div 2,
    LPanel.Width - LX - (LBtnW + LMargin) * 2 - LMargin, LCtlH);
  LEdit.Anchors := [akLeft, akTop, akRight];
  LEdit.Text := FLastSearchPattern;
  LEdit.OnChange := DoSearchEditChange;
  LEdit.OnKeyDown := DoSearchEditKeyDown;
  FSearchEdit := LEdit;

  LPrevBtn := TButton.Create(LPanel);
  LPrevBtn.Parent := LPanel;
  LPrevBtn.SetBounds(LPanel.Width - (LBtnW + LMargin) * 2,
    (LBarH - LCtlH) div 2, LBtnW, LCtlH);
  LPrevBtn.Anchors := [akTop, akRight];
  LPrevBtn.Caption := '< Prev';
  LPrevBtn.OnClick := DoSearchPrevClick;

  LNextBtn := TButton.Create(LPanel);
  LNextBtn.Parent := LPanel;
  LNextBtn.SetBounds(LPanel.Width - LBtnW - LMargin,
    (LBarH - LCtlH) div 2, LBtnW, LCtlH);
  LNextBtn.Anchors := [akTop, akRight];
  LNextBtn.Caption := 'Next >';
  LNextBtn.OnClick := DoSearchNextClick;

  Winapi.Windows.SetFocus(LEdit.Handle);
end;

procedure TTerminal.HideSearchBar;
begin
  if FSearchBar = nil then
  begin
    Exit;
  end;

  { 지연 Free — HideSearchBar 는 검색바 자식(에디트 ESC/닫기 버튼 X)의 이벤트 핸들러 내부에서
    호출된다. 여기서 패널+자식을 동기 Free 하면 핸들러 리턴 후 VCL 이 이미 해제된 컨트롤의
    WndProc/Click 프레임을 계속 실행하여 dangling(UAF) 이 된다. 필드를 먼저 nil 로 끊고 실제
    해제는 TThread.Queue 로 메인 스레드 메시지 큐에 미뤄, 이벤트 프레임이 완전히 되돌아온 뒤
    수행한다(Vcl.ButtonEdit / SCThumbList 의 procedure-of-object 큐잉 + RemoveQueuedEvents 패턴). }
  var LBar := FSearchBar;
  FSearchBar := nil;
  FSearchEdit := nil;
  FSearchMatchLen := 0;
  Invalidate;
  if CanFocus then
  begin
    SetFocus;
  end;

  { 앞서 예약한 검색바가 아직 배수되지 않았다면(재-오픈 후 재-Hide 의 드문 경우) 여기서 즉시
    해제한다 — 그 검색바의 이벤트 프레임은 이미 되돌아왔으므로 동기 Free 가 안전하고, 대기
    슬롯을 비워 누수를 막는다. }
  if Assigned(FSearchBarPendingFree) then
  begin
    FreeAndNil(FSearchBarPendingFree);
  end;

  FSearchBarPendingFree := LBar;
  TThread.Queue(nil, DoFreeSearchBar);
end;

procedure TTerminal.DoFreeSearchBar;
begin
  // HideSearchBar 가 예약한 지연 해제 — 메인 스레드 큐에서 실제 Free 수행.
  // 소멸자가 RemoveQueuedEvents(DoFreeSearchBar) 로 이 콜백을 먼저 제거하므로 소멸 후 실행되지 않는다.
  if Assigned(FSearchBarPendingFree) then
  begin
    FreeAndNil(FSearchBarPendingFree);
  end;
end;

procedure TTerminal.DoSearchEditChange(ASender: TObject);
begin
  if FSearchEdit = nil then
  begin
    Exit;
  end;

  FLastSearchPattern := TEdit(FSearchEdit).Text;
  if FLastSearchPattern = '' then
  begin
    FSearchMatchLen := 0;
    Invalidate;
    Exit;
  end;
  SearchAgain(True);
end;

procedure TTerminal.DoSearchNextClick(ASender: TObject);
begin
  SearchAgain(True);
end;

procedure TTerminal.DoSearchPrevClick(ASender: TObject);
begin
  SearchAgain(False);
end;

procedure TTerminal.DoSearchCloseClick(ASender: TObject);
begin
  HideSearchBar;
end;

procedure TTerminal.DoSearchEditKeyDown(ASender: TObject; var AKey: Word;
  AShift: TShiftState);
begin
  case AKey of
    VK_ESCAPE:
      begin
        HideSearchBar;
        AKey := 0;
      end;
    VK_RETURN:
      begin
        if ssShift in AShift then SearchAgain(False)
        else
        begin
          SearchAgain(True);
        end;

        AKey := 0;
      end;
    VK_F3:
      begin
        if ssShift in AShift then SearchAgain(False)
        else
        begin
          SearchAgain(True);
        end;

        AKey := 0;
      end;
  end;
end;

procedure TTerminal.SearchAgain(AForward: Boolean);
var
  LCol: Word;
  LRow: Word;
  LLen: Word;
begin
  if FLastSearchPattern = '' then
  begin
    Exit;
  end;

  if SearchNext(FLastSearchPattern, AForward, LCol, LRow, LLen) then
  begin
    FSearchMatchCol := LCol;
    FSearchMatchRow := LRow;
    FSearchMatchLen := LLen;
    Invalidate;
  end
  else
  begin
    FSearchMatchLen := 0;
    MessageBeep(MB_ICONINFORMATION);
    Invalidate;
  end;
end;

function TTerminal.SearchNext(const APattern: string; AForward: Boolean;
  out ACol, ARow, ALen: Word): Boolean;
var
  LBytes: UTF8String;
  LFwd: Integer;
  LResCol: UInt16;
  LResRow: UInt16;
  LResLen: UInt16;
begin
  ACol := 0;
  ARow := 0;
  ALen := 0;
  Result := False;

  if (FSession = nil) or (APattern = '')
     or not Assigned(rata_session_search_next) then
  begin
    Exit;
  end;

  LBytes := UTF8Encode(APattern);
  if AForward then
  begin
    LFwd := 1;
  end
  else
  begin
    LFwd := 0;
  end;

  if rata_session_search_next(FSession, PByte(@LBytes[1]), Length(LBytes),
       LFwd, LResCol, LResRow, LResLen) = RATA_OK then
  begin
    ACol := LResCol;
    ARow := LResRow;
    ALen := LResLen;
    Result := LResLen > 0;
  end;
end;

function TTerminal.SelectionText: string;
var
  LBuf: TBytes;
  LLen: NativeUInt;
begin
  Result := '';
  if (FSession = nil) or not Assigned(rata_session_selection_get_text) then
  begin
    Exit;
  end;

  LLen := rata_session_selection_get_text(FSession, nil, 0);
  if LLen = 0 then
  begin
    Exit;
  end;

  SetLength(LBuf, LLen + 1);
  LLen := rata_session_selection_get_text(FSession, @LBuf[0], Length(LBuf));
  if LLen > 0 then
    Result := TEncoding.UTF8.GetString(LBuf, 0, LLen);
end;

procedure TTerminal.SelectionStart(ACol, ARow: Word; AKind: Byte);
begin
  if (FSession <> nil) and Assigned(rata_session_selection_start) then
    rata_session_selection_start(FSession, ACol, ARow, AKind);
end;

procedure TTerminal.SelectionExtend(ACol, ARow: Word);
begin
  if (FSession <> nil) and Assigned(rata_session_selection_extend) then
    rata_session_selection_extend(FSession, ACol, ARow);
end;

procedure TTerminal.SelectionClear;
begin
  if (FSession <> nil) and Assigned(rata_session_selection_clear) then
    rata_session_selection_clear(FSession);
end;

procedure TTerminal.CopySelection;
var
  LText: string;
begin
  LText := SelectionText;

  if LText = '' then
  begin
    Exit;
  end;

  try
    Vcl.Clipbrd.Clipboard.AsText := LText;
  except
    on E: Exception do
    begin
      // 클립보드는 다른 앱이 잠그면 실패한다(OpenClipboard 경합) — 흔하고 무해하므로 삼킨다.
      // 다만 조용히 넘기지 않고 남긴다: 사용자가 "복사가 안 된다"고 할 때 근거가 필요하다.
      TLog.Instance.Warn(
        Format('클립보드 복사 실패: %s: %s', [E.ClassName, E.Message]), 'Terminal');
    end;
  end;
end;

{ ---- Scrollbar ---- }

function TTerminal.ScrollBarRect: TRect;
const
  CScrollBarW = 12;
begin
  Result := Rect(ClientWidth - MulDiv(CScrollBarW, CurrentPPI, 96), 0, ClientWidth, ClientHeight);
end;

function TTerminal.ScrollThumbRect: TRect;
var
  LTrack: TRect;
  LTrackH: Integer;
  LThumbH: Integer;
  LThumbY: Integer;
  LRange: Integer;
  LPos: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if FScrollMax = 0 then
  begin
    Exit;
  end;

  LTrack := ScrollBarRect;
  LTrackH := LTrack.Bottom - LTrack.Top;
  if LTrackH <= 0 then
  begin
    Exit;
  end;

  { 썸 길이 — viewport / total 비율. 최소 24px. }
  LThumbH := Max(MulDiv(24, CurrentPPI, 96), MulDiv(LTrackH, FPainter.Rows, Integer(FScrollMax) + FPainter.Rows));
  if LThumbH > LTrackH then
  begin
    LThumbH := LTrackH;
  end;

  { 위치 — display_offset 0 (live) 일 때 썸은 하단. offset 증가 시 위로 이동. }
  LRange := LTrackH - LThumbH;
  if FScrollMax = 0 then
    LPos := 0
  else
    LPos := MulDiv(LRange, Integer(FScrollMax) - Integer(FScrollOffset),
                  Integer(FScrollMax));
  LThumbY := LTrack.Top + LPos;
  Result := Rect(LTrack.Left, LThumbY, LTrack.Right, LThumbY + LThumbH);
end;

procedure TTerminal.UpdateScrollInfo;
var
  LOffset: UInt32;
  LMax: UInt32;
begin
  if (FSession = nil) or not Assigned(rata_session_get_scroll_info) then
  begin
    Exit;
  end;

  LOffset := 0;
  LMax := 0;
  if rata_session_get_scroll_info(FSession, LOffset, LMax) = RATA_OK then
  begin
    FScrollOffset := LOffset;
    FScrollMax := LMax;
  end;
end;

procedure TTerminal.AfterScroll;
begin
  if FSession = nil then
  begin
    Exit;
  end;

  UpdateScrollInfo;

  // 주의: 새 렌더를 요청해야 백버퍼가 갱신된다 — 이게 없으면 Invalidate 가 옛 화면을 다시 그릴 뿐이다.
  if Assigned(rata_session_request_render) then
  begin
    rata_session_request_render(FSession);
  end;

  Invalidate;
end;

procedure TTerminal.ScrollByLines(ALines: Integer);
begin
  if (FSession = nil) or not Assigned(rata_session_scroll) then
  begin
    Exit;
  end;

  if ALines = 0 then
  begin
    Exit;
  end;

  rata_session_scroll(FSession, ALines);
  AfterScroll;
end;

procedure TTerminal.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LTrack: TRect;
  LTrackH: Integer;
  LThumbH: Integer;
  LRange: Integer;
  LNewPos: Integer;
  LNewOffset: Integer;
  LCb: Integer;
  LCol: Integer;
  LRow: Integer;
  LMode: UInt32;
begin
  { 마우스 트래킹 — drag(1002) 또는 motion(1003) 활성 시 위치 변경 송신. }
  if IsMouseTrackingActive and (AX < ScrollBarRect.Left) then
  begin
    LMode := ModeFlags;
    var LSendMotion := False;
    if (LMode and RATA_MODE_MOUSE_DRAG) <> 0 then
      LSendMotion := (ssLeft in AShift) or (ssRight in AShift) or (ssMiddle in AShift)
    else
    if (LMode and RATA_MODE_MOUSE_MOTION) <> 0 then
      LSendMotion := True;
    if LSendMotion and MouseToCell(AX, AY, LCol, LRow) then
    begin
      LCb := 32 { motion bit };
      if ssLeft in AShift then LCb := LCb or 0
      else if ssMiddle in AShift then LCb := LCb or 1
      else if ssRight in AShift then LCb := LCb or 2
      else
      begin
        LCb := LCb or 3;  { no button }
      end;

      LCb := LCb or MouseModifiersBits(AShift);
      SendMouseSequence(LCb, LCol, LRow, True);
      Exit;
    end;
  end;

  { Hyperlink hover — 캔버스 영역 + 비-드래그 + 트래킹 비활성. }
  if (not IsMouseTrackingActive) and (not FSelectingDrag)
     and (not FScrollDraggingThumb)
     and (AX >= 0) and (AX < ScrollBarRect.Left)
     and (AY >= 0) and (AY < ClientHeight) then
  begin
    if MouseToCell(AX, AY, LCol, LRow) then
    begin
      var LHl := HyperlinkAt(LCol - 1, LRow - 1);
      if LHl <> FHoverHyperlinkId then
      begin
        FHoverHyperlinkId := LHl;

        { 주의: <b>Hint 를 갈아 끼우는 것만으로는 새 글이 뜨지 않는다.</b> 이미 떠 있는
          풍선은 VCL 이 제 시간표대로 들고 있어서, 옆 링크로 옮겨 가면 <b>앞 URL 이
          그대로</b> 보이거나 아무것도 안 뜬다. 내려야 다음 것이 새로 뜬다. }
        Application.CancelHint;
        Invalidate;
      end;
      if LHl <> 0 then
      begin
        Cursor := crHandPoint;
        Hint := HyperlinkUri(LHl);
        ShowHint := True;
        inherited;
        Exit;
      end;
    end;
  end;
  if FHoverHyperlinkId <> 0 then
  begin
    FHoverHyperlinkId := 0;
    Cursor := crDefault;
    { 주의: 링크를 벗어났으면 <b>글도 지운다</b> — 남겨 두면 링크가 아닌 자리에서 옛 URL 이
      뜬다(ShowHint 는 켜진 채로 남는다). }
    Hint := '';
    Application.CancelHint;
    Invalidate;
  end;

  if FSelectingDrag then
  begin
    { Viewport 경계 밖 — auto-scroll 활성. }
    if AY < 0 then
    begin
      FAutoScrollDir := -1;
      FAutoScrollLastX := AX;
      FAutoScrollLastY := AY;
      FAutoScrollTimer.Enabled := True;
    end
    else
    if AY > ClientHeight then
    begin
      FAutoScrollDir := 1;
      FAutoScrollLastX := AX;
      FAutoScrollLastY := AY;
      FAutoScrollTimer.Enabled := True;
    end
    else
    begin
      FAutoScrollTimer.Enabled := False;
      FAutoScrollDir := 0;
    end;
    if MouseToCell(AX, AY, LCol, LRow) then
      SelectionExtend(LCol - 1, LRow - 1);
    Exit;
  end;

  if FScrollDraggingThumb then
  begin
    LTrack := ScrollBarRect;
    LTrackH := LTrack.Bottom - LTrack.Top;
    LThumbH := Max(MulDiv(24, CurrentPPI, 96), MulDiv(LTrackH, FPainter.Rows, Integer(FScrollMax) + FPainter.Rows));
    LRange := LTrackH - LThumbH;
    if LRange <= 0 then
    begin
      Exit;
    end;

    LNewPos := AY - LTrack.Top - FScrollThumbDragOffset;
    if LNewPos < 0 then
    begin
      LNewPos := 0;
    end;

    if LNewPos > LRange then
    begin
      LNewPos := LRange;
    end;

    { LNewPos 0 = top (max offset), LRange = bottom (offset 0) }
    LNewOffset := MulDiv(LRange - LNewPos, Integer(FScrollMax), LRange);
    if LNewOffset < 0 then
    begin
      LNewOffset := 0;
    end;

    if LNewOffset > Integer(FScrollMax) then
    begin
      LNewOffset := Integer(FScrollMax);
    end;

    var LDelta := LNewOffset - Integer(FScrollOffset);
    if LDelta <> 0 then
    begin
      ScrollByLines(LDelta);
    end;

    Exit;
  end;
  inherited;
end;

procedure TTerminal.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
var
  LCb: Integer;
  LCol: Integer;
  LRow: Integer;
begin
  if IsMouseTrackingActive and (AX < ScrollBarRect.Left) then
  begin
    if MouseToCell(AX, AY, LCol, LRow) then
    begin
      case AButton of
        mbLeft:   LCb := 0;
        mbMiddle: LCb := 1;
        mbRight:  LCb := 2;
      else
      begin
        LCb := 0;
      end;

      end;
      LCb := LCb or MouseModifiersBits(AShift);
      SendMouseSequence(LCb, LCol, LRow, False);
      MouseCapture := False;
      Exit;
    end;
  end;

  if FSelectingDrag then
  begin
    FSelectingDrag := False;
    FAutoScrollTimer.Enabled := False;
    FAutoScrollDir := 0;
    MouseCapture := False;
    Exit;
  end;

  if FScrollDraggingThumb then
  begin
    FScrollDraggingThumb := False;
    MouseCapture := False;
    Invalidate;
    Exit;
  end;
  inherited;
end;

function TTerminal.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
const
  CWheelLines = 3;
var
  LCb: Integer;
  LCol: Integer;
  LRow: Integer;
  LPt: TPoint;
begin
  Result := True;
  { 마우스 트래킹 활성 시 휠 이벤트도 전송 (button 64=wheel up, 65=wheel down). }
  if IsMouseTrackingActive then
  begin
    LPt := ScreenToClient(AMousePos);
    if not MouseToCell(LPt.X, LPt.Y, LCol, LRow) then
    begin
      Exit;
    end;

    if AWheelDelta > 0 then
    begin
      LCb := 64;
    end
    else
    begin
      LCb := 65;
    end;

    LCb := LCb or MouseModifiersBits(AShift);
    SendMouseSequence(LCb, LCol, LRow, True);
    Exit;
  end;

  if AWheelDelta > 0 then
    ScrollByLines(CWheelLines)
  else
    ScrollByLines(-CWheelLines);
end;

{ ---- Mouse tracking VT sequences ---- }

function TTerminal.IsMouseTrackingActive: Boolean;
begin
  Result := (ModeFlags and (RATA_MODE_MOUSE_REPORT_CLICK or RATA_MODE_MOUSE_DRAG or
    RATA_MODE_MOUSE_MOTION)) <> 0;
end;

function TTerminal.MouseToCell(AX, AY: Integer; out ACol, ARow: Integer): Boolean;
begin
  Result := False;
  ACol := 0;
  ARow := 0;

  if (FPainter.CellW <= 0) or (FPainter.CellH <= 0) then
  begin
    Exit;
  end;

  if AX < 0 then
  begin
    AX := 0;
  end;

  if AY < 0 then
  begin
    AY := 0;
  end;

  ACol := (AX div FPainter.CellW) + 1;  { 1-based }
  ARow := (AY div FPainter.CellH) + 1;
  if ACol < 1 then
  begin
    ACol := 1;
  end;

  if ARow < 1 then
  begin
    ARow := 1;
  end;

  Result := True;
end;

function TTerminal.MouseModifiersBits(AShift: TShiftState): Integer;
begin
  Result := 0;
  if ssShift in AShift then
  begin
    Result := Result or 4;
  end;

  if ssAlt   in AShift then
  begin
    Result := Result or 8;
  end;

  if ssCtrl  in AShift then
  begin
    Result := Result or 16;
  end;
end;

procedure TTerminal.SendMouseSequence(ACb, ACol, ARow: Integer; APress: Boolean);

  { UTF-8 인코딩 — 코드 포인트(0..0x10FFFF) → 1~4 byte. mouse 좌표용 한정. }
  function EncodeUtf8Cp(ACodePoint: Integer): TBytes;
  begin
    if ACodePoint < $80 then
    begin
      SetLength(Result, 1);
      Result[0] := Byte(ACodePoint);
    end
    else
    if ACodePoint < $800 then
    begin
      SetLength(Result, 2);
      Result[0] := $C0 or Byte(ACodePoint shr 6);
      Result[1] := $80 or Byte(ACodePoint and $3F);
    end
    else
    begin
      SetLength(Result, 3);
      Result[0] := $E0 or Byte(ACodePoint shr 12);
      Result[1] := $80 or Byte((ACodePoint shr 6) and $3F);
      Result[2] := $80 or Byte(ACodePoint and $3F);
    end;
  end;

var
  LMode: UInt32;
  LSeqBytes: TBytes;
  LCb: Integer;
  LStr: AnsiString;
  I: Integer;
begin
  if FSession = nil then
  begin
    Exit;
  end;

  LMode := ModeFlags;
  if (LMode and RATA_MODE_SGR_MOUSE) <> 0 then
  begin
    { SGR (1006): ESC[<Cb;Cx;Cy;M (press) / m (release) }
    if APress then
      LStr := AnsiString(Format(#27'[<%d;%d;%d;M', [ACb, ACol, ARow]))
    else
      LStr := AnsiString(Format(#27'[<%d;%d;%d;m', [ACb, ACol, ARow]));
    SetLength(LSeqBytes, Length(LStr));
    if Length(LStr) > 0 then
      Move(LStr[1], LSeqBytes[0], Length(LStr));
  end
  else
  if (LMode and RATA_MODE_UTF8_MOUSE) <> 0 then
  begin
    { UTF-8 (1005): X10 과 같지만 좌표 byte 는 UTF-8 멀티바이트 (>127 시).
      col/row up to 2015 (값+32 가 0x7FF 한계). }
    if not APress then
    begin
    end;

    if ACol > 2015 then
    begin
      ACol := 2015;
    end;

    if ARow > 2015 then
    begin
      ARow := 2015;
    end;

    LStr := AnsiString(#27'[M') + AnsiChar(Chr(ACb + 32));
    SetLength(LSeqBytes, Length(LStr));
    if Length(LStr) > 0 then
      Move(LStr[1], LSeqBytes[0], Length(LStr));
    var LX := EncodeUtf8Cp(ACol + 32);
    var LY := EncodeUtf8Cp(ARow + 32);
    var LOldLen := Length(LSeqBytes);
    SetLength(LSeqBytes, LOldLen + Length(LX) + Length(LY));
    for I := 0 to High(LX) do
    begin
      LSeqBytes[LOldLen + I] := LX[I];
    end;

    for I := 0 to High(LY) do
    begin
      LSeqBytes[LOldLen + Length(LX) + I] := LY[I];
    end;

  end
  else
  begin
    { X10 legacy: ESC[M Cb Cx Cy — 각 byte = value+32. col/row 222 max. }
    LCb := ACb;
    if not APress then
    begin
      LCb := 3;
    end;

    if ACol > 222 then
    begin
      ACol := 222;
    end;

    if ARow > 222 then
    begin
      ARow := 222;
    end;

    LStr := AnsiString(#27'[M') + AnsiChar(Chr(LCb + 32)) +
            AnsiChar(Chr(ACol + 32)) + AnsiChar(Chr(ARow + 32));
    SetLength(LSeqBytes, Length(LStr));
    if Length(LStr) > 0 then
      Move(LStr[1], LSeqBytes[0], Length(LStr));
  end;
  if Length(LSeqBytes) > 0 then
    rata_session_send_text(FSession, @LSeqBytes[0], Length(LSeqBytes));
end;

procedure TTerminal.DoAutoScrollTick(ASender: TObject);
var
  LCol: Integer;
  LRow: Integer;
  LClampedY: Integer;
begin
  if not FSelectingDrag or (FAutoScrollDir = 0) then
  begin
    FAutoScrollTimer.Enabled := False;
    Exit;
  end;
  { 1 라인씩 스크롤 + selection extend. }
  ScrollByLines(-FAutoScrollDir);  { dir=-1(up): scroll into history (positive lines); dir=+1(down): scroll back }
  { 마지막 마우스 위치를 viewport 경계로 clamp 하여 selection 확장 }
  if FAutoScrollDir < 0 then LClampedY := 0
  else
  begin
    LClampedY := ClientHeight - 1;
  end;

  if MouseToCell(FAutoScrollLastX, LClampedY, LCol, LRow) then
    SelectionExtend(LCol - 1, LRow - 1);
end;

procedure TTerminal.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  { DPI 변경 — VCL 이 Font 를 자동 scale 한 후 호출. Painter 의 cell 크기 재계산
    + Term resize 가 필요. isDpiChange=False (메뉴얼 ScaleBy) 도 동일 처리. }
  if isDpiChange then
  begin
    UpdateCellSize;
    Invalidate;
  end;
end;

{ ---- IAccessibleControl — 터미널 화면(urDocument).
  Value 패턴은 노출하지 못한다: rata(lumishell.dll)에 화면 텍스트를 읽는 API 가 없다.
  있는 것은 selection_get_text 뿐인데 그것을 쓰려면 사용자의 실제 선택을 파괴해야 한다.
  따라서 역할 + 이름만 노출된다 — 자동화로 터미널 출력을 검증할 수는 없다. }

function TTerminal.UIARole: TUIARole;
begin
  Result := urDocument;
end;

function TTerminal.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TTerminal.UIAValue: string;
begin
  // 화면 전체 텍스트 노출은 생략(비용) — 역할/이름만 노출.
  Result := '';
end;

function TTerminal.UIAPatterns: TUIAPatterns;
begin
  // Value 패턴 미광고 — 화면 텍스트 스냅샷 비용 회피.
  Result := [];
end;

function TTerminal.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TTerminal.UIAInvoke;
begin
  // Invoke 패턴 미지원(no-op).
end;

function TTerminal.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TTerminal.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TTerminal.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TTerminal.UIASetValue(const AValue: string);
begin
  // Value 패턴 미광고 — 설정 요청 무시(no-op).
end;

function TTerminal.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TTerminal.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TTerminal.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TTerminal.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TTerminal.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TTerminal.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TTerminal.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TTerminal.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TTerminal.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TTerminal.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TTerminal.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TTerminal (찾기·복사)'}
function TTerminal.CanFind(ACommand: TFindCommand): Boolean;
begin
  Result := ACommand = fdFind;
end;

procedure TTerminal.ExecuteFind(ACommand: TFindCommand);
begin
  if ACommand = fdFind then
  begin
    ShowSearchDialog;
  end;
end;

function TTerminal.CanCut: Boolean;
begin
  Result := False;
end;

function TTerminal.CanCopy: Boolean;
begin
  Result := True;
end;

function TTerminal.CanPaste: Boolean;
begin
  Result := False;
end;

function TTerminal.CanDelete: Boolean;
begin
  Result := False;
end;

function TTerminal.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TTerminal.EditCut;
begin
end;

procedure TTerminal.EditCopy;
begin
  CopySelection;
end;

procedure TTerminal.EditPaste;
begin
end;

procedure TTerminal.EditDelete;
begin
end;

procedure TTerminal.EditSelectAll;
begin
end;
{$ENDREGION}

{$REGION 'resource strings'}

{ in vclterminal, a package of its own: it registers its strings itself }
var
  GResStrings: array[0..2] of TResStringItem;

procedure RegisterResStrings;
begin
  GResStrings[0].Res := @STerminalShellDllLoadFailed; GResStrings[0].Name := 'STerminalShellDllLoadFailed';
  GResStrings[1].Res := @STerminalSessionCreateFailed; GResStrings[1].Name := 'STerminalSessionCreateFailed';
  GResStrings[2].Res := @STerminalSessionStartFailed; GResStrings[2].Name := 'STerminalSessionStartFailed';
  RegisterLangStrings('Vcl.Terminal', GResStrings);
end;

{$ENDREGION}

initialization
  RegisterResStrings;

  { 주의: lumishell.dll 의 콜백(RataRenderProc·RataExitProc·RataBellProc·RataTitleProc·
    RataClipboardProc)은 <b>러스트 리더 워커 스레드</b>에서 온다(RataClipboardProc 의
    주석 참조). 그 스레드는 BeginThread/TThread 를 거치지 않으므로 RTL 이 IsMultiThread 를
    세워 주지 않는다 — 그런데 Title·Clipboard 콜백은 SetLength(TBytes) + UTF8.GetString 으로
    <b>델파이 힙에서</b> 버퍼와 문자열을 만들고, StoreRenderEvent 는 <b>렌더마다</b>
    SetLength 로 TBytes 를 새로 잡는다(가장 잦은 경로다).
    IsMultiThread 가 False 면 FastMM 이 잠금을 통째로 건너뛰므로, 메인 스레드와 이 워커가
    같은 블록을 동시에 받아 힙이 깨진다. 증상은 원인에서 멀리 떨어져 나온다
    (SysGetMem 안의 AV · CheckSynchronize 의 EInvalidPointer · VMT 가 0 인 갓 만든 객체).
    이 유닛이 링크됐다는 것은 그 콜백을 쓸 수 있다는 뜻이므로 여기서 세운다
    (SCUia.Events·System.ThreadPoolExt 이 같은 까닭으로 같은 일을 한다). }
  System.IsMultiThread := True;

  GFormWheelHooks := TObjectDictionary<TCustomWinForm, TFormWheelHook>.Create([doOwnsValues]);

finalization
  UnregisterLangStrings(GResStrings);
  // 정상 경로에서는 마지막 터미널이 빠질 때 훅이 이미 제거된다. 여기 남아 있다면 폼이 먼저
  // 소멸해 참조가 끊긴 훅들이다(FForm=nil 이라 WindowProc 복원 없이 그냥 해제된다).
  FreeAndNil(GFormWheelHooks);

end.
