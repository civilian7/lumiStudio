unit Vcl.WinControls;

{ The VCL's window layer on the platform's windowless Vcl.Base.Controls: what the
  controls - written for the VCL - need from their base. Vcl.Controls (the
  controls' TCustomControl, TGraphicControl) sits on it and re-exports it, so
  code uses Vcl.Controls as in Delphi; this unit is the layer under it.

  Not a VCL. The platform's TControl stays what it is; this unit gives SC's
  units the shape they are written against:

  - integer geometry (Left, Width, ClientRect, BoundsRect, SetBounds) through
    a class helper on the platform's TControl: SC computes in whole DIPs
    (Width div 2), the platform in Single;
  - TCustomWinControl, the class SC's TCustomControl derives from: VCL's
    virtual methods with their signatures (MouseDown(Button, Shift, X, Y),
    KeyPress, Click, DoEnter, DoContextPopup, Paint, WndProc ...), fed from
    the platform's input; VCL's CM_ notifications (mouse enter/leave, text,
    font, enabled, visible) sent through WndProc, so SC's message handlers
    run as they are; Font, Color, Caption and the control style sets;
  - Handle: a message-only window per control (made on first use) whose
    messages go to WndProc - for SetTimer / PostMessage, which SC uses for
    timers and deferred work. Painting and input do not go through it: the
    control has no window of its own.

  Geometry is in DIPs; the render target scales to the monitor. }

{$MACRO ON}
{$DEFINE CONTROL_SURFACE_CLASS := TCustomWinControl}

interface

uses
  Winapi.Windows, Winapi.Messages, SysUtils, Classes, Types, Math, TypInfo,
  System.UIConsts, Win32.Graphics.Direct2D.Common, Win32.Graphics.Direct2D, Win32.Graphics.Dxgi.Common, Vcl.Styles,
  Vcl.Base.Graphics,
  { after Vcl.Base.Graphics: TColor is Delphi's (BGR, system colors), not the platform's $RRGGBB }
  System.UITypes, Vcl.Graphics, Vcl.CanvasWalk, Vcl.CanvasFrame, Vcl.ActnList,
  export Vcl.Base.Controls;

const
  dmManual = System.UITypes.dmManual;
  dmAutomatic = System.UITypes.dmAutomatic;
  dkDrag = System.UITypes.dkDrag;
  dkDock = System.UITypes.dkDock;
  dsDragEnter = System.UITypes.dsDragEnter;
  dsDragLeave = System.UITypes.dsDragLeave;
  dsDragMove = System.UITypes.dsDragMove;
  { Delphi's control messages (Vcl.WinControls) }
  CM_BASE = $B000;
  CM_ACTIVATE = CM_BASE + 0;
  CM_DEACTIVATE = CM_BASE + 1;
  CM_GOTFOCUS = CM_BASE + 2;
  CM_LOSTFOCUS = CM_BASE + 3;
  CM_CANCELMODE = CM_BASE + 4;
  CM_DIALOGKEY = CM_BASE + 5;
  CM_DIALOGCHAR = CM_BASE + 6;
  CM_FOCUSCHANGED = CM_BASE + 7;
  CM_PARENTFONTCHANGED = CM_BASE + 8;
  CM_PARENTCOLORCHANGED = CM_BASE + 9;
  CM_HITTEST = CM_BASE + 10;
  CM_VISIBLECHANGED = CM_BASE + 11;
  CM_ENABLEDCHANGED = CM_BASE + 12;
  CM_COLORCHANGED = CM_BASE + 13;
  CM_FONTCHANGED = CM_BASE + 14;
  CM_CURSORCHANGED = CM_BASE + 15;
  CM_CTL3DCHANGED = CM_BASE + 16;
  CM_PARENTCTL3DCHANGED = CM_BASE + 17;
  CM_TEXTCHANGED = CM_BASE + 18;
  CM_MOUSEENTER = CM_BASE + 19;
  CM_MOUSELEAVE = CM_BASE + 20;
  CM_MENUCHANGED = CM_BASE + 21;
  CM_APPKEYDOWN = CM_BASE + 22;
  CM_APPSYSCOMMAND = CM_BASE + 23;
  CM_BUTTONPRESSED = CM_BASE + 24;
  CM_SHOWINGCHANGED = CM_BASE + 25;
  CM_ENTER = CM_BASE + 26;
  CM_EXIT = CM_BASE + 27;
  CM_DESIGNHITTEST = CM_BASE + 28;
  CM_ICONCHANGED = CM_BASE + 29;
  CM_WANTSPECIALKEY = CM_BASE + 30;
  CM_INVOKEHELP = CM_BASE + 31;
  CM_WINDOWHOOK = CM_BASE + 32;
  CM_RELEASE = CM_BASE + 33;
  CM_SHOWHINTCHANGED = CM_BASE + 34;
  CM_PARENTSHOWHINTCHANGED = CM_BASE + 35;
  CM_SYSCOLORCHANGE = CM_BASE + 36;
  CM_WININICHANGE = CM_BASE + 37;
  CM_FONTCHANGE = CM_BASE + 38;
  CM_TIMECHANGE = CM_BASE + 39;
  CM_TABSTOPCHANGED = CM_BASE + 40;
  CM_UIACTIVATE = CM_BASE + 41;
  CM_UIDEACTIVATE = CM_BASE + 42;
  CM_DOCWINDOWACTIVATE = CM_BASE + 43;
  CM_CONTROLLISTCHANGE = CM_BASE + 44;
  CM_GETDATALINK = CM_BASE + 45;
  CM_CHILDKEY = CM_BASE + 46;
  CM_DRAG = CM_BASE + 47;
  CM_HINTSHOW = CM_BASE + 48;
  CM_DIALOGHANDLE = CM_BASE + 49;
  CM_ISTOOLCONTROL = CM_BASE + 50;
  CM_RECREATEWND = CM_BASE + 51;
  CM_INVALIDATE = CM_BASE + 52;
  CM_SYSFONTCHANGED = CM_BASE + 53;
  CM_CONTROLCHANGE = CM_BASE + 54;
  CM_CHANGED = CM_BASE + 55;
  CM_DOCKCLIENT = CM_BASE + 56;
  CM_UNDOCKCLIENT = CM_BASE + 57;
  CM_FLOAT = CM_BASE + 58;
  CM_BORDERCHANGED = CM_BASE + 59;
  CM_BIDIMODECHANGED = CM_BASE + 60;
  CM_PARENTBIDIMODECHANGED = CM_BASE + 61;
  CM_ALLCHILDRENFLIPPED = CM_BASE + 62;
  CM_ACTIONUPDATE = CM_BASE + 63;
  CM_ACTIONEXECUTE = CM_BASE + 64;
  CM_HINTSHOWPAUSE = CM_BASE + 65;
  CM_DOCKNOTIFICATION = CM_BASE + 66;
  CM_MOUSEWHEEL = CM_BASE + 67;
  CM_ISSHORTCUT = CM_BASE + 68;
  CM_INVALIDATEDOCKHOST = CM_BASE + 70;
  CM_SETACTIVECONTROL = CM_BASE + 71;
  CM_POPUPHWNDDESTROY = CM_BASE + 72;
  CM_CREATEPOPUP = CM_BASE + 73;
  CM_DESTROYHANDLE = CM_BASE + 74;
  CM_MOUSEACTIVATE = CM_BASE + 75;
  CM_CONTROLLISTCHANGING = CM_BASE + 76;
  CM_BUFFEREDPRINTCLIENT = CM_BASE + 77;
  CM_UNTHEMECONTROL = CM_BASE + 78;
  CM_DOUBLEBUFFEREDCHANGED = CM_BASE + 79;
  CM_PARENTDOUBLEBUFFEREDCHANGED = CM_BASE + 80;
  CM_STYLECHANGED = CM_BASE + 81;
  CM_THEMECHANGED = CM_BASE + 82;
  CM_GESTURE = CM_BASE + 83;
  CM_CUSTOMGESTURESCHANGED = CM_BASE + 84;
  CM_GESTUREMANAGERCHANGED = CM_BASE + 85;
  CM_STANDARDGESTURESCHANGED = CM_BASE + 86;
  CM_INPUTLANGCHANGE = CM_BASE + 87;
  CM_TABLETOPTIONSCHANGED = CM_BASE + 88;
  CM_PARENTTABLETOPTIONSCHANGED = CM_BASE + 89;
  CM_CUSTOMSTYLECHANGED = CM_BASE + 90;
  CM_SYSFONTSALLCHANGED = CM_BASE + 91;
  CM_PARENTVISIBLECHANGED = CM_BASE + 92;
  CM_SYSCOMMAND = CM_BASE + 93;
  CM_REMOTESESSIONSTATUSCHANGED = CM_BASE + 94;

  { control notifications (Delphi's reflected messages) }
  CN_BASE = $BC00;
  CN_CHARTOITEM = CN_BASE + WM_CHARTOITEM;
  CN_COMMAND = CN_BASE + WM_COMMAND;
  { Delphi's names: a windowless control has no child edit window to reflect these from, so they are never sent }
  CN_CTLCOLOREDIT = CN_BASE + WM_CTLCOLOREDIT;
  CN_CTLCOLORSTATIC = CN_BASE + WM_CTLCOLORSTATIC;
  CN_KEYDOWN = CN_BASE + WM_KEYDOWN;
  CN_KEYUP = CN_BASE + WM_KEYUP;
  CN_CHAR = CN_BASE + WM_CHAR;
  CN_SYSKEYDOWN = CN_BASE + WM_SYSKEYDOWN;
  CN_SYSCHAR = CN_BASE + WM_SYSCHAR;
  CN_NOTIFY = CN_BASE + WM_NOTIFY;
  CN_DRAWITEM = CN_BASE + WM_DRAWITEM;

  { Delphi's mouse wheel step }
  WHEEL_DELTA = 120;

type
  TCaption = type string;

  TControlStyleFlag = (csAcceptsControls, csCaptureMouse, csDesignInteractive, csClickEvents,
    csFramed, csSetCaption, csOpaque, csDoubleClicks, csFixedWidth, csFixedHeight, csNoDesignVisible,
    csReplicatable, csNoStdEvents, csDisplayDragImage, csReflector, csActionClient, csMenuEvents,
    csNeedsBorderPaint, csParentBackground, csPannable, csAlignWithMargins, csGestures,
    csNeedsDesignDisabledState, csOverrideStylePaint);
  TControlStyle = set of TControlStyleFlag;

  TControlStateFlag = (csLButtonDown, csClicked, csPalette, csReadingState, csAlignmentNeeded,
    csFocusing, csCreating, csPaintCopy, csCustomPaint, csDestroyingHandle, csDocking,
    csDesignerHide, csPanning, csRecreating, csAligning, csGlassPaint, csPrintClient);
  TControlState = set of TControlStateFlag;

  TMouseEvent = procedure(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer) of object;
  TMouseMoveEvent = procedure(Sender: TObject; Shift: TShiftState; X, Y: Integer) of object;
  TKeyEvent = procedure(Sender: TObject; var Key: Word; Shift: TShiftState) of object;
  TKeyPressEvent = procedure(Sender: TObject; var Key: Char) of object;
  TMouseWheelEvent = procedure(Sender: TObject; Shift: TShiftState; WheelDelta: Integer;
    MousePos: TPoint; var Handled: Boolean) of object;
  TContextPopupEvent = procedure(Sender: TObject; MousePos: TPoint; var Handled: Boolean) of object;

  { one type under both names: a unit that uses System.UITypes too had two }
  TDragMode = System.UITypes.TDragMode;
  TDragKind = System.UITypes.TDragKind;
  TDragState = System.UITypes.TDragState;
  { what is being dragged (Delphi's): a class of its own may stand for the control, given in OnStartDrag }
  TDragObject = class
  end;
  TDragDropEvent = procedure(Sender, Source: TObject; X, Y: Integer) of object;
  TDragOverEvent = procedure(Sender, Source: TObject; X, Y: Integer; State: TDragState; var Accept: Boolean) of object;
  TEndDragEvent = procedure(Sender, Target: TObject; X, Y: Integer) of object;
  TStartDragEvent = procedure(Sender: TObject; var DragObject: TDragObject) of object;

  TSizeConstraints = Vcl.Base.Controls.TSizeConstraints;
  { Delphi's spacing around (Margins, used when AlignWithMargins) and inside
    (Padding) a control }
  TMargins = class(TPersistent)
  private
    FLeft, FTop, FRight, FBottom: Integer;
    FOnChange: TNotifyEvent;
    procedure SetValue(AIndex, AValue: Integer);
  protected
    class function DefaultValue: Integer; virtual;
    { Delphi's: the starting values of a new instance (3, Padding 0) }
    class procedure InitDefaults(Margins: TMargins); virtual;
  public
    { Delphi's: the control the margins belong to (kept, not used here) }
    constructor Create(Control: Vcl.Base.Controls.TControl = nil); virtual;
    procedure Assign(Source: TPersistent); override;
    procedure SetBounds(ALeft, ATop, ARight, ABottom: Integer);
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    { the space kept free on the left }
    property Left: Integer index 0 read FLeft write SetValue default 3;
    { the space kept free above }
    property Top: Integer index 1 read FTop write SetValue default 3;
    { the space kept free on the right }
    property Right: Integer index 2 read FRight write SetValue default 3;
    { the space kept free below }
    property Bottom: Integer index 3 read FBottom write SetValue default 3;
  end;

  TPadding = class(TMargins)
  protected
    class function DefaultValue: Integer; override;
  published
    property Left default 0;
    property Top default 0;
    property Right default 0;
    property Bottom default 0;
  end;
  TScrollBarKind = (sbHorizontal, sbVertical);
  TBiDiMode = (bdLeftToRight, bdRightToLeft, bdRightToLeftNoAlign, bdRightToLeftReadingOnly);
  TImeMode = (imDisable, imClose, imOpen, imDontCare, imSAlpha, imAlpha, imHira, imSKata, imKata,
    imChinese, imSHanguel, imHanguel);
  TImeName = type string;
  TInteractiveGesture = (igZoom, igPan, igRotate, igTwoFingerTap, igPressAndTap);
  TInteractiveGestures = set of TInteractiveGesture;
  TInteractiveGestureOption = (igoPanSingleFingerHorizontal, igoPanSingleFingerVertical, igoPanInertia,
    igoPanGutter, igoParentPassthrough);
  TInteractiveGestureOptions = set of TInteractiveGestureOption;

  { a parent in the VCL's sense: on the platform any control can hold children }
  TWinControl = Vcl.Base.Controls.TControl;
  TWinControlClass = class of TWinControl;

  { the window class parameters a VCL control describes itself with; kept so
    SC's CreateParams overrides compile - there is no window to create }
  TCreateParams = record
    Caption: PChar;
    Style: DWORD;
    ExStyle: DWORD;
    X, Y: Integer;
    Width, Height: Integer;
    WndParent: HWND;
    Param: Pointer;
    WindowClass: TWndClass;
    WinClassName: array[0..63] of Char;
  end;

  { VCL message records SC's handlers take }
  TCMCancelMode = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    Unused: WPARAM;
    Sender: Vcl.Base.Controls.TControl;
    Result: LRESULT;
  end;
  TCMDialogKey = TWMKey;
  TCMDialogChar = TWMKey;
  TCMWantSpecialKey = TWMKey;
  TCMDesignHitTest = TWMMouse;
  TCMEnter = TWMNoParams;
  TCMExit = TWMNoParams;
  { Delphi's name: a handler's parameter (CM_GOTFOCUS itself is not sent here) }
  TCMGotFocus = TWMNoParams;
  TCMLostFocus = TWMNoParams;
  TCMFocusChanged = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    Unused: WPARAM;
    Sender: Vcl.Base.Controls.TControl;
    Result: LRESULT;
  end;
  TCMMouseWheel = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    ShiftState: TShiftState;
    Unused: array[1..SizeOf(WPARAM) - SizeOf(Word) - SizeOf(TShiftState)] of Byte;
    WheelDelta: SmallInt;
    case Integer of
      0: (XPos: SmallInt; YPos: SmallInt);
      1: (Pos: TSmallPoint; Result: LRESULT);
  end;

  { the integer view SC's units have of every control: whole DIPs }
  { a control's message entry (Delphi's Classes.TWndMethod) }
  TWndMethod = procedure(var Message: TMessage) of object;

  { VCL styles' parts (the platform has no VCL styles: data only) }
  TStyleElement = (seFont, seClient, seBorder);
  TStyleElements = set of TStyleElement;

  { VCL: a control's touch settings (data: the platform delivers no gestures yet) }
  TTouchManager = class(TPersistent)
  private
    FGestureManager: TComponent;
    FInteractiveGestures: TInteractiveGestures;
    FInteractiveGestureOptions: TInteractiveGestureOptions;
  public
    procedure Assign(Source: TPersistent); override;
  published
    property GestureManager: TComponent read FGestureManager write FGestureManager;
    property InteractiveGestures: TInteractiveGestures read FInteractiveGestures write FInteractiveGestures;
    property InteractiveGestureOptions: TInteractiveGestureOptions read FInteractiveGestureOptions
      write FInteractiveGestureOptions;
  end;

  { VCL: a component that shows hints its own way (data here: Application shows hints) }
  TCustomHint = class(TComponent)
  end;

  TControlHelper = class helper for Vcl.Base.Controls.TControl
  private
    function GetLeftI: Integer;
    function GetTopI: Integer;
    function GetWidthI: Integer;
    function GetHeightI: Integer;
    procedure SetLeftI(AValue: Integer);
    procedure SetTopI(AValue: Integer);
    procedure SetWidthI(AValue: Integer);
    procedure SetHeightI(AValue: Integer);
    function GetClientRect: TRect;
    function GetBoundsRect: TRect;
    procedure SetBoundsRect(const AValue: TRect);
    function GetControl(AIndex: Integer): Vcl.Base.Controls.TControl;
    function GetControlCount: Integer;
    function GetCaption: TCaption;
    procedure SetCaption(const AValue: TCaption);
    function GetColor: TColor;
    procedure SetColor(AValue: TColor);
    function GetShowHint: Boolean;
    procedure SetShowHint(AValue: Boolean);
    function GetControlStyle: TControlStyle;
    procedure SetControlStyle(AValue: TControlStyle);
    function GetFont: TFont;
    procedure SetFont(AValue: TFont);
    function GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    function GetActionLink: TBasicActionLink;
    function GetClientOrigin: TPoint;
  public
    { Delphi's TControl members SC reaches on any control: an SC control's own,
      defaults on the platform's controls }
    property Caption: TCaption read GetCaption write SetCaption;
    property Text: TCaption read GetCaption write SetCaption;
    property Color: TColor read GetColor write SetColor;
    property ShowHint: Boolean read GetShowHint write SetShowHint;
    property ControlStyle: TControlStyle read GetControlStyle write SetControlStyle;
    { the action an SC control is bound to (nil on the platform's controls) }
    property Action: TBasicAction read GetAction write SetAction;
    property ActionLink: TBasicActionLink read GetActionLink;
    { the handle if there is one (Delphi's TWinControl.WindowHandle) }
    function WindowHandle: HWND;
    { lay the children out again }
    procedure Realign;
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); overload;
    { control <-> screen pixels (the window's DPI applied) }
    function ClientToScreen(const APoint: TPoint): TPoint;
    function ScreenToClient(const APoint: TPoint): TPoint;
    { the client area's top left corner on the screen }
    property ClientOrigin: TPoint read GetClientOrigin;
    { VCL: a client point in AParent's client coordinates (nil: the parent's) }
    function ClientToParent(const APoint: TPoint; AParent: Vcl.Base.Controls.TControl = nil): TPoint;
    function ParentToClient(const APoint: TPoint; AParent: Vcl.Base.Controls.TControl = nil): TPoint;
    { this control's parents are all visible, and so is the window }
    function Showing: Boolean;
    { a VCL message to the control: its WndProc (TCustomWinControl), else Dispatch }
    function Perform(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; overload;
    { a window handle for the control: a TCustomWinControl's message window, else
      the form's; 0 before there is one }
    function Handle: HWND;
    function HandleAllocated: Boolean;
    { the scale an SC control measures at: DIPs (96) }
    function CurrentPPI: Integer;
    function GetTextLen: Integer;
    { the caption into ABuffer (at most ASize - 1 characters and a #0); the count copied }
    function GetTextBuf(ABuffer: PChar; ASize: Integer): Integer;
    { the caption, or an edit's text, from a #0 terminated string; nil: none }
    procedure SetTextBuf(ABuffer: PChar);
    { controls measure in DIPs and the target scales: nothing to do }
    procedure ScaleForPPI(ANewPPI: Integer);
    procedure ScaleForCurrentDPI;
    { VCL styles (none here): always all, setting it does nothing }
    function GetStyleElements: TStyleElements;
    procedure SetStyleElements(AValue: TStyleElements);
    property StyleElements: TStyleElements read GetStyleElements write SetStyleElements;
    { VCL's tab order walk: the next (or previous) control inside this one that
      takes the focus; with ACheckTabStop only TabStop ones; wraps around }
    { focus the next control in tab order after ACurrent (VCL's SelectNext) }
    procedure SelectNext(ACurrent: Vcl.Base.Controls.TControl; AGoForward, ACheckTabStop: Boolean);
    { the controls inside this one that can take the focus, in tab order }
    procedure GetTabOrderList(AList: TList);
    { VCL's record of the designed bounds: nothing to record here }
    procedure UpdateExplicitBounds;
    { an SC control's or form's DisableAlign / EnableAlign (nothing on others) }
    procedure DisableAlign;
    procedure EnableAlign;
    { the child control at APos (client coordinates), or nil }
    function ControlAtPos(const APos: TPoint; AAllowDisabled: Boolean; AAllowWinControls: Boolean = False;
      AAllLevels: Boolean = False): Vcl.Base.Controls.TControl;
    { an SC control's help keyword and context ('' / 0 on the platform's) }
    function GetHelpKeyword: string;
    procedure SetHelpKeyword(const AValue: string);
    function GetHelpContext: THelpContext;
    procedure SetHelpContext(AValue: THelpContext);
    property HelpKeyword: string read GetHelpKeyword write SetHelpKeyword;
    property HelpContext: THelpContext read GetHelpContext write SetHelpContext;
    { Delphi's flag: what an SC control or form keeps. Nothing draws from it - Direct2D composes every control off
      screen - so the platform's own controls, which keep none, answer True and ignore a new value. }
    function GetDoubleBuffered: Boolean;
    procedure SetDoubleBuffered(AValue: Boolean);
    property DoubleBuffered: Boolean read GetDoubleBuffered write SetDoubleBuffered;
    { an SC control's or form's reading direction (left to right on the platform's own, which keep none) }
    function GetBiDiMode: TBiDiMode;
    procedure SetBiDiMode(AValue: TBiDiMode);
    property BiDiMode: TBiDiMode read GetBiDiMode write SetBiDiMode;
    { Delphi's: BiDiMode is one of the right to left ones / is bdRightToLeft }
    function IsRightToLeft: Boolean;
    function UseRightToLeftAlignment: Boolean;
    { Delphi's: see the VCL surface's ControlState }
    function GetControlState: TControlState;
    procedure SetControlState(AValue: TControlState);
    property ControlState: TControlState read GetControlState write SetControlState;
    { Delphi's: DrawText's flags for the reading direction }
    function DrawTextBiDiModeFlags(AFlags: Longint): Longint;
    function DrawTextBiDiModeFlagsReadingOnly: Longint;
    { Delphi's: the message to each child control in turn, until one answers (Result <> 0) }
    procedure Broadcast(var Message);
    { Delphi's: the message, without parameters, to every child control }
    procedure NotifyControls(Msg: Word);
    { Delphi's: a control put in this one or taken out of it, as its Parent does; RemoveControl leaves one that is
      elsewhere alone }
    procedure InsertControl(AControl: Vcl.Base.Controls.TControl);
    procedure RemoveControl(AControl: Vcl.Base.Controls.TControl);
    { Delphi's: the focus to the first tab stop in this control }
    procedure SelectFirst;
    { Delphi's: the window of the outermost parent (the form's) }
    function GetTopParentHandle: HWND;
    { VCL: the character message to the control's OnKeyPress (a form's too) }
    function DoKeyPress(var Message: TWMKey): Boolean;
    { a control's or a form's message entry (nil on the platform's own controls) }
    function GetWindowProc: TWndMethod;
    procedure SetWindowProc(AValue: TWndMethod);
    property WindowProc: TWndMethod read GetWindowProc write SetWindowProc;
    function FindNextControl(ACurrent: Vcl.Base.Controls.TControl; AGoForward, ACheckTabStop,
      ACheckParent: Boolean): Vcl.Base.Controls.TControl;
    { the control's click events (an SC control's, or a published OnClick) }
    function GetOnClick: TNotifyEvent;
    procedure SetOnClick(AValue: TNotifyEvent);
    function GetOnDblClick: TNotifyEvent;
    procedure SetOnDblClick(AValue: TNotifyEvent);
    property OnClick: TNotifyEvent read GetOnClick write SetOnClick;
    property OnDblClick: TNotifyEvent read GetOnDblClick write SetOnDblClick;
    { the size-changed event (an SC control's OnResize, or a published one) }
    function GetOnResize: TNotifyEvent;
    procedure SetOnResize(AValue: TNotifyEvent);
    property OnResize: TNotifyEvent read GetOnResize write SetOnResize;
    { an SC control's AlignWithMargins (False on the platform's controls) }
    function GetAlignWithMargins: Boolean;
    procedure SetAlignWithMargins(AValue: Boolean);
    property AlignWithMargins: Boolean read GetAlignWithMargins write SetAlignWithMargins;
    { an SC control's margins; another control's are a scratch object (ignored) }
    function Margins: TMargins;
    { the same for Padding and Constraints }
    function Padding: TPadding;
    function Constraints: TSizeConstraints;
    { an SC control's font, and a form's; another control's is a scratch object (ignored) }
    property Font: TFont read GetFont write SetFont;
    { VCL's background brush: its color is the control's Color }
    function Brush: Vcl.Graphics.TBrush;
    { AControl is this control or sits inside it }
    function ContainsControl(AControl: Vcl.Base.Controls.TControl): Boolean;
    { a VCL control hosted in a foreign window; never, on the platform }
    function ParentWindow: HWND;
    procedure Repaint;
    procedure Refresh;
    procedure Update;
    property Left: Integer read GetLeftI write SetLeftI;
    property Top: Integer read GetTopI write SetTopI;
    property Width: Integer read GetWidthI write SetWidthI;
    property Height: Integer read GetHeightI write SetHeightI;
    property ClientWidth: Integer read GetWidthI write SetWidthI;
    property ClientHeight: Integer read GetHeightI write SetHeightI;
    property ClientRect: TRect read GetClientRect;
    property BoundsRect: TRect read GetBoundsRect write SetBoundsRect;
    property ControlCount: Integer read GetControlCount;
    property Controls[AIndex: Integer]: Vcl.Base.Controls.TControl read GetControl;
  end;

  TCustomWinControl = class;

  TDragDockObject = class(TObject);
  TDockDropEvent = procedure(Sender: TObject; Source: TDragDockObject; X, Y: Integer) of object;
  TDockOverEvent = procedure(Sender: TObject; Source: TDragDockObject; X, Y: Integer; State: TDragState;
    var Accept: Boolean) of object;
  TGetSiteInfoEvent = procedure(Sender: TObject; DockClient: Vcl.Base.Controls.TControl; var InfluenceRect: TRect;
    MousePos: TPoint; var CanDock: Boolean) of object;
  TStartDockEvent = procedure(Sender: TObject; var DragObject: TDragDockObject) of object;
  TUnDockEvent = procedure(Sender: TObject; Client: Vcl.Base.Controls.TControl; NewTarget: Vcl.Base.Controls.TControl;
    var Allow: Boolean) of object;
  { Delphi's docking messages. Nothing docks here, so nothing sends them: the records are for a ported control's
    handlers to compile (they never run). }
  TCMDockClient = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    DockSource: TDragDockObject;
    SmallMousePos: TSmallPoint;
    MousePosFiller: TDWordFiller;
    Result: LRESULT;
  end;
  TCMUnDockClient = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    NewTarget: Vcl.Base.Controls.TControl;
    Client: Vcl.Base.Controls.TControl;
    Result: LRESULT;
  end;
  TCMFloat = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    Reserved: WPARAM;
    DockSource: TDragDockObject;
    Result: LRESULT;
  end;
  TDockNotifyRec = record
    ClientMsg: Cardinal;
    MsgWParam: WPARAM;
    MsgLParam: LPARAM;
  end;
  PDockNotifyRec = ^TDockNotifyRec;
  TCMDockNotification = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    Client: Vcl.Base.Controls.TControl;
    NotifyRec: PDockNotifyRec;
    Result: LRESULT;
  end;
  TCanResizeEvent = procedure(Sender: TObject; var NewWidth, NewHeight: Integer; var Resize: Boolean) of object;
  TConstrainedResizeEvent = procedure(Sender: TObject; var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer) of object;
  TMouseWheelUpDownEvent = procedure(Sender: TObject; Shift: TShiftState; MousePos: TPoint;
    var Handled: Boolean) of object;

  { Delphi's names a ported form or library refers to. The platform lays controls out and draws list items itself:
    where a property of this type is "kept", nothing is fired from it. }
  TAlignInfo = record
    AlignList: TList;
    ControlIndex: Integer;
    Align: TAlign;
    Scratch: Integer;
  end;
  TAlignInsertBeforeEvent = function(Sender: TWinControl; C1, C2: Vcl.Base.Controls.TControl): Boolean of object;
  TAlignPositionEvent = procedure(Sender: TWinControl; Control: Vcl.Base.Controls.TControl; var NewLeft, NewTop,
    NewWidth, NewHeight: Integer; var AlignRect: TRect; AlignInfo: TAlignInfo) of object;
  { Delphi's Winapi.Windows.TOwnerDrawState: what an owner-drawn item is drawn as }
  TOwnerDrawStateKind = (odSelected, odGrayed, odDisabled, odChecked, odFocused, odDefault, odHotLight, odInactive,
    odNoAccel, odNoFocusRect, odReserved1, odReserved2, odComboBoxEdit);
  TOwnerDrawState = set of TOwnerDrawStateKind;
  TMeasureItemEvent = procedure(Control: TWinControl; Index: Integer; var Height: Integer) of object;
  TDrawItemEvent = procedure(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState) of object;
  { Delphi's Vcl.StdCtrls.TEllipsisPosition (a label's EllipsisPosition) }
  TEllipsisPosition = (epNone, epPathEllipsis, epEndEllipsis, epWordEllipsis);
  { Delphi's docking: declared for a ported library that names it. The platform docks with its own panels
    (Vcl.Dock.*), nothing calls a manager of this kind }
  IDockManager = interface
    ['{8619FD79-C281-11D1-AA60-00C04FB16FBC}']
    procedure BeginUpdate;
    procedure EndUpdate;
    procedure GetControlBounds(Control: Vcl.Base.Controls.TControl; out CtlBounds: TRect);
    procedure InsertControl(Control: Vcl.Base.Controls.TControl; InsertAt: TAlign; DropCtl: Vcl.Base.Controls.TControl);
    procedure LoadFromStream(Stream: TStream);
    procedure PaintSite(DC: HDC);
    procedure PositionDockRect(Client, DropCtl: Vcl.Base.Controls.TControl; DropAlign: TAlign; var DockRect: TRect);
    procedure RemoveControl(Control: Vcl.Base.Controls.TControl);
    procedure ResetBounds(Force: Boolean);
    procedure SaveToStream(Stream: TStream);
    procedure SetReplacingControl(Control: Vcl.Base.Controls.TControl);
  end;

  { an SC control's side of its action: the action's caption, enabled state,
    hint, visibility and OnExecute reach the control through it }
  TControlActionLink = class(TActionLink)
  protected
    FClient: TCustomWinControl;
    procedure AssignClient(AClient: TObject); override;
    function IsCaptionLinked: Boolean; override;
    function IsEnabledLinked: Boolean; override;
    function IsHintLinked: Boolean; override;
    function IsVisibleLinked: Boolean; override;
    function IsOnExecuteLinked: Boolean; override;
    procedure SetCaption(const Value: string); override;
    procedure SetEnabled(Value: Boolean); override;
    procedure SetHint(const Value: string); override;
    procedure SetVisible(Value: Boolean); override;
    procedure SetOnExecute(Value: TNotifyEvent); override;
  end;
  TControlActionLinkClass = class of TControlActionLink;

  { the base SC's controls derive from }
  { Delphi's bevel of a windowed control. Kept as values: the platform draws borders from the style sheet. }
  TBevelCut = (bvNone, bvLowered, bvRaised, bvSpace);
  /// <summary>테두리를 개별로 켤 수 있는 가장자리.</summary>
  TBorderEdge = (
    beTop,
    beBottom,
    beLeft,
    beRight
  );

  /// <summary>
  ///   개별 표시할 테두리 가장자리 집합. 빈 집합이면 <see cref="TBorder"/> 의
  ///   전체 테두리만 그린다.
  ///   보더를 갖는 모든 컨트롤(툴바 등 컨테이너가 아닌 것 포함)이 쓰도록
  ///   <see cref="TBorderedControl"/> 에 둔다.
  /// </summary>
  TBorderEdges = set of TBorderEdge;
  { Delphi's names for the same edges }
  TBevelEdge = TBorderEdge;
  TBevelEdges = TBorderEdges;
  TBevelWidth = 1..MaxInt;
  TBorderWidth = 0..MaxInt;
  { Delphi's Vcl.Controls.TBevelKind. Scoped: bkNone is also a TButtonKind (Vcl.Buttons), and Vcl.Bevel has a
    TBevelKind of its own (the shape of a TBevel). A form file names the value as in Delphi (BevelKind = bkFlat). }
  {$SCOPEDENUMS ON}
  TBevelKind = (bkNone, bkTile, bkSoft, bkFlat);
  {$SCOPEDENUMS OFF}

  { Delphi's events a ported form names. The platform does not fire them: a window is activated by its form, and
    touch gestures come as mouse and wheel input. }
  TMouseActivate = (maDefault, maActivate, maActivateAndEat, maNoActivate, maNoActivateAndEat);
  TMouseActivateEvent = procedure(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer;
    HitTest: Integer; var MouseActivate: TMouseActivate) of object;
  TGestureEventInfo = record
    GestureID: Integer;
    Location: TPoint;
    Flags: Cardinal;
    Angle: Double;
    InertiaVector: TSmallPoint;
    Distance: Integer;
    TapLocation: TSmallPoint;
  end;
  TGestureEvent = procedure(Sender: TObject; const EventInfo: TGestureEventInfo; var Handled: Boolean) of object;

  { the common controls of Win32's whose messages ported code sends to the controls here (TCustomWinControl.StandsFor) }
  TCommonControlKind = (cckNone, cckListView, cckTreeView, cckTab);

  TCustomWinControl = class(Vcl.Base.Controls.TControl)
    {$DEFINE CONTROL_SURFACE_DECL}
    {$I Vcl.VclSurface.inc}
    {$UNDEF CONTROL_SURFACE_DECL}
  private
    FActionLink: TControlActionLink;
    { among the controls the idle update asks }
    FActionClient: Boolean;
    FBevelEdges: TBevelEdges;
    FBevelInner: TBevelCut;
    FBevelKind: TBevelKind;
    FOnGesture: TGestureEvent;
    FOnMouseActivate: TMouseActivateEvent;
    FBevelOuter: TBevelCut;
    FBevelWidth: TBevelWidth;
    FCaption: TCaption;
    FUtilityWindow: HWND;
    { destroyed, and its window with it: no other is made }
    FWindowGone: Boolean;
    FFollowingAction: Boolean;
    FWindowCreated: Boolean;
    FWindowProc: TWndMethod;
    procedure SetCaption(const AValue: TCaption);
    function GetHandle: HWND;
    procedure DoActionChange(Sender: TObject);
    procedure TrackActionClient;
    procedure HoldToLimits(var AWidth, AHeight: Integer);
  protected
    { CreateWnd and the first Resize, once: at the first paint, or sooner by a control that opens an editor in itself -
      that Resize would end the editing just begun, typed text and all }
    procedure EnsureWindowCreated;
    { ---- actions (VCL) ---- }
    function GetAction: TBasicAction; virtual;
    procedure SetAction(AValue: TBasicAction); virtual;
    { the action's state copied onto the control; with CheckDefaults only where
      the control still has its default }
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); virtual;
    function GetActionLinkClass: TControlActionLinkClass; virtual;
    { ActionChange comes from a change of the action the control has already, not from a new action: what the
      control's link brings one by one (ImageIndex) is not copied again }
    property FollowingAction: Boolean read FFollowingAction;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    property ActionLink: TControlActionLink read FActionLink write FActionLink;
    { the caption is another one, before CM_TEXTCHANGED tells so: for what is made of it elsewhere (a tab's width, a
      title), also for a descendant that answers the message without inherited }
    procedure CaptionChanged; virtual;
    { ---- the control's window, in VCL's terms ---- }
    procedure WndProc(var Message: TMessage); virtual;
    procedure CreateParams(var Params: TCreateParams); virtual;
    procedure CreateWnd; virtual;
    procedure DestroyWnd; virtual;
    procedure DefaultHandler(var Message); override;
    { the common control of Win32's this one stands for. The messages of such a control are numbers from WM_USER on, an
      application's own in any other control - so only its own control tells that one of them came and was not answered
      (DefaultHandler) }
    function StandsFor: TCommonControlKind; virtual;
    { ---- Delphi's virtual methods a ported control overrides ---- }
    { VCL: the window is made from Params (CreateWnd calls it). Here the control has no window of its own:
      the base does nothing, an override runs when the message window is first asked for. }
    procedure CreateWindowHandle(const Params: TCreateParams); virtual;
    { VCL: how a container lines up its children's text (taLeftJustify) }
    function GetControlsAlignment: TAlignment; virtual;
    { VCL: the control's palette (none: 0) }
    function GetPalette: HPALETTE; virtual;
    { VCL: asks the parent to lay out again }
    procedure RequestAlign; virtual;
    { VCL: sizes the control to its content (AutoSize); the base lays out again }
    procedure AdjustSize; virtual;
    { VCL: the limits a new size is held to, Constraints' to begin with (0: none); the base fires
      OnConstrainedResize. Asked when the size is set (SetBounds, Width, Height) - not when the parent's
      alignment places the control. }
    procedure ConstrainedResize(var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer); virtual;
    { VCL: may the control have this size (within the limits)? The base fires OnCanResize. NewWidth and NewHeight may be
      changed; False leaves the size as it is. Asked as ConstrainedResize is }
    function CanResize(var NewWidth, NewHeight: Integer): Boolean; virtual;
    procedure SizeAsked(var AWidth, AHeight: Single); override;
    procedure BoundsChanged(AMoved, AResized: Boolean); override;
    { VCL's bevel and 3D look: values only (a ported form keeps them, nothing is drawn from them) }
    property BevelEdges: TBevelEdges read FBevelEdges write FBevelEdges default [beLeft, beTop, beRight, beBottom];
    property BevelInner: TBevelCut read FBevelInner write FBevelInner default bvRaised;
    property BevelOuter: TBevelCut read FBevelOuter write FBevelOuter default bvLowered;
    property BevelKind: TBevelKind read FBevelKind write FBevelKind default TBevelKind.bkNone;
    property BevelWidth: TBevelWidth read FBevelWidth write FBevelWidth default 1;
    property OnGesture: TGestureEvent read FOnGesture write FOnGesture;
    property OnMouseActivate: TMouseActivateEvent read FOnMouseActivate write FOnMouseActivate;
    property Caption: TCaption read FCaption write SetCaption;
    property Text: TCaption read FCaption write SetCaption;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the control's message window (SetTimer, PostMessage), made on first use;
      a top-level one when CreateParams asks for WS_POPUP }
    property Handle: HWND read GetHandle;
    function HandleAllocated: Boolean;
    procedure HandleNeeded;
    { give up the window (made again on next use) }
    procedure DestroyHandle;
    { VCL: the window itself goes (DestroyHandle calls it; DestroyWnd comes first) }
    procedure DestroyWindowHandle; virtual;
    { VCL: make the window again (after a change CreateParams must see) }
    procedure RecreateWnd;
    property Action: TBasicAction read GetAction write SetAction;
    { the action's Update, on idle while the control is showing (TCustomWinForm.UpdateActions). Asked are the controls
      with csActionClient in ControlStyle: setting Action puts it there, a control that overrides this does it itself }
    procedure InitiateAction; virtual;
    { VCL's: every integer bounds change of an SC control comes here }
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); overload; virtual;
    { the message entry (VCL): WndProc unless replaced - subclassing saves it
      and puts its own in front }
    property WindowProc: TWndMethod read FWindowProc write FWindowProc;
  end;

  { Delphi's canvas of a control: draws where the control's own Canvas does, with a font, a brush and a pen of its own.
    Until Control is one (or a form) that has a Canvas it is on a device context that shows nothing: text measures
    as on the control. }
  TControlCanvas = class(Vcl.Graphics.TCanvas)
  private
    FControl: Vcl.Base.Controls.TControl;
    FOwnHandle: HDC;
    procedure SetControl(AValue: Vcl.Base.Controls.TControl);
  protected
    procedure CreateHandle; override;
  public
    destructor Destroy; override;
    { let go of the DC the canvas made }
    procedure FreeHandle;
    property Control: Vcl.Base.Controls.TControl read FControl write SetControl;
  end;


  { the mouse (Delphi's Vcl.Controls.TMouse): the cursor position, the wheel's lines }
  TMouse = class
  private
    function GetCursorPos: TPoint;
    procedure SetCursorPos(const AValue: TPoint);
    function GetWheelScrollLines: Integer;
    function GetIsDragging: Boolean;
    function GetDragThreshold: Integer;
    procedure SetDragThreshold(AValue: Integer);
  public
    { VCL: a control is being dragged }
    property IsDragging: Boolean read GetIsDragging;
    { VCL: how far (pixels) the mouse moves before a press becomes a drag }
    property DragThreshold: Integer read GetDragThreshold write SetDragThreshold;
    property CursorPos: TPoint read GetCursorPos write SetCursorPos;
    property WheelScrollLines: Integer read GetWheelScrollLines;
  end;

  TCustomData = Pointer;

  { Delphi's hint window: a top-level popup of its own (CreateParams), shown
    without taking the focus. SC's hint windows draw themselves (a layered
    surface); the base sizes to the text and shows the window. }
  TCustomHintWindow = class(TCustomWinControl)
  private
    FOverlayHost: Vcl.Base.Controls.TWinControl;
    FBackColor: TColor;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure Paint; override;
    { Shown inside the platform form under ARect (screen pixels) when it fits there: on the form's overlay
      layer, drawn with the form (Paint, PaintTarget), no window of its own - as GPUI draws a tooltip. False:
      it does not fit (the form's edge, no platform form there); the caller shows its window. }
    function ShowAsOverlay(const ARect: TRect): Boolean;
    { on a form's overlay layer now }
    function InOverlay: Boolean;
    { taken off the overlay layer (ReleaseHandle): what a hint shown there undoes }
    procedure OverlayHidden; virtual;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    { show AHint at ARect (screen pixels) }
    procedure ActivateHint(ARect: TRect; const AHint: string); virtual;
    procedure ActivateHintData(ARect: TRect; const AHint: string; AData: TCustomData); virtual;
    { the rectangle (at 0, 0) AHint needs, at most AMaxWidth wide }
    function CalcHintRect(AMaxWidth: Integer; const AHint: string; AData: TCustomData): TRect; virtual;
    { the back Application.HintColor or OnShowHint asked for; clInfoBk: none, the theme's }
    property BackColor: TColor read FBackColor write FBackColor;
    { hide it and give up its window }
    procedure ReleaseHandle;
    function IsHintMsg(var Msg: TMsg): Boolean; virtual;
  end;
  THintWindowClass = class of TCustomHintWindow;

  { what CM_HINTSHOW lets a control change before its hint shows }
  THintInfo = record
    HintControl: Vcl.Base.Controls.TControl;
    HintWindowClass: THintWindowClass;
    HintPos: TPoint;
    HintMaxWidth: Integer;
    HintColor: TColor;
    CursorRect: TRect;
    CursorPos: TPoint;
    ReshowTimeout: Integer;
    HideTimeout: Integer;
    HintStr: string;
    HintData: Pointer;
  end;
  PHintInfo = ^THintInfo;

  TCMHintShow = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    Reserved: WPARAM;
    HintInfo: PHintInfo;
    Result: LRESULT;
  end;

  { CM_CONTROLCHANGE: Control is among the children now (Inserting), or no longer - then it may be half destroyed }
  TCMControlChange = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    Control: Vcl.Base.Controls.TControl;
    Inserting: LongBool;
    InsertingFiller: TDWordFiller;
    Result: LRESULT;
  end;

  { CM_CONTROLLISTCHANGE: Control is among the children now (Inserting), or no longer - then it may be half destroyed,
    only to be compared }
  TCMControlListChange = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    Control: Vcl.Base.Controls.TControl;
    Inserting: LongBool;
    InsertingFiller: TDWordFiller;
    Result: LRESULT;
  end;

  TCMHintShowPause = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    WasActive: WPARAM;
    Pause: PInteger;
    Result: LRESULT;
  end;
  TControlClass = class of Vcl.Base.Controls.TControl;

{ the platform application's main form (Vcl.Base.Forms.TForm), for code where a
  helper hides Application.MainForm }
function PlatformMainForm: TObject;

{ Delphi's: the control a drag at a screen point is over - the deepest one, a disabled one only when allowed }
function FindDragTarget(const Pos: TPoint; AllowDisabled: Boolean): Vcl.Base.Controls.TControl;
{ the SC control under a screen point (Delphi's FindVCLWindow), or nil }
function FindVCLWindow(const APos: TPoint): Vcl.Base.Controls.TControl;
{ the SC control or platform form a window belongs to (Delphi's FindControl), or nil }
function FindControl(AWindow: HWND): Vcl.Base.Controls.TControl;

{ ---- dragging a control onto another ---- }

{ the control being dragged, or nil (a press that has not moved far enough is none yet) }
function DragSource: Vcl.Base.Controls.TControl;
{ BeginDrag's work }
procedure StartDrag(AControl: Vcl.Base.Controls.TControl; ACursor: TCursor; AImmediate: Boolean; AThreshold: Integer);
{ the end of the drag: dropped on what is under the pointer when that accepts it, else cancelled }
procedure FinishDrag(ADrop: Boolean);
{ Delphi's: cancel the drag, if there is one }
procedure CancelDrag;

{ the cursor names (crDefault ...) and their values, as Delphi's }
procedure GetCursorValues(AProc: TGetStrProc);
function CursorToString(ACursor: TCursor): string;
function StringToCursor(const S: string): TCursor;
function CursorToIdent(ACursor: Longint; var AIdent: string): Boolean;
function IdentToCursor(const AIdent: string; var ACursor: Longint): Boolean;

{ AKey is the character after a single & in ACaption (a hotkey) }
function IsAccel(AKey: Word; const ACaption: string): Boolean;

{ the mouse key flags of a message (MK_SHIFT ...) and the Alt key as a shift state
  (Vcl.WinForms passes this on under the same name) }
function KeysToShiftState(AKeys: Word): TShiftState;

{ the shift state of a key message: Shift and Ctrl now, Alt from its lParam
  (Vcl.WinForms passes this on under the same name) }
function KeyDataToShiftState(AKeyData: NativeInt): TShiftState;

{ a hint's parts: "short|long" (no bar: both are the whole) }
{ the origin of DC moved by DX, DY: what is drawn next lands that much further }
procedure MoveWindowOrg(DC: HDC; DX, DY: Integer);
function GetShortHint(const Hint: string): string;
function GetLongHint(const Hint: string): string;
{ CM_HINTSHOW answered for a part of a control (a bar's item, a status panel, a tab): the part's hint over the part's
  rectangle, so that the pointer on another part asks again }
procedure AnswerPartHint(var AMsg: TCMHintShow; const AHint: string; const APartRect: TRect);

var
  Mouse: TMouse;
  { VCL: Windows draws its themed (new-style) controls - always so on Windows 10+ }
  NewStyleControls: Boolean = True;
  { DoKeyPress for the controls that are not a TCustomWinControl (Vcl.WinForms' forms) }
  SurfaceKeyPressHook: function(AControl: Vcl.Base.Controls.TControl; var Message: TWMKey): Boolean = nil;
  { a form's HelpContext (AKind 0), DoubleBuffered (1), BiDiMode (2), ControlState (3) and Color (4) for the helper, which cannot
    see Vcl.WinForms: False when AControl is not such a form }
  FormSurfaceValueHook: function(AControl: Vcl.Base.Controls.TControl; AKind: Integer; AStore: Boolean;
    var AValue: Integer): Boolean = nil;
  { the same for a form's Padding and HelpKeyword }
  FormPaddingHook: function(AControl: Vcl.Base.Controls.TControl; out APadding: TPadding): Boolean = nil;
  FormHelpKeywordHook: function(AControl: Vcl.Base.Controls.TControl; AStore: Boolean; var AValue: string): Boolean = nil;
  { the class Application shows hints with }
  HintWindowClass: THintWindowClass = TCustomHintWindow;

{ a control's state as the number FormSurfaceValueHook carries, a bit for each flag }
function BitsOfState(const AState: TControlState): Integer;
function StateOfBits(ABits: Integer): TControlState;

{ the controls with csActionClient, whatever form they are on. AIndex from ActionClientCount - 1 down: nil when they became
  fewer meanwhile (an action's update may free controls) }
function ActionClientCount: Integer;
function ActionClientAt(AIndex: Integer): TCustomWinControl;

{ the window a control without one of its own takes its keys and input method through (the window drawing it),
  APoint (the control's, logical) made that window's pixels; AHandle itself, APoint as it is, for a real window -
  Vcl.Ime's: a windowless control's Handle is a message-only window the input method never talks to }
function KeyWindowOf(AHandle: HWND; var APoint: TPoint): HWND;

{ Delphi's: the input method of a window or a control on or off; what it was before. Off for a control without a window
  of its own is off while it has the focus - the other controls of its window keep theirs }
function Win32NLSEnableIME(AWindow: HWND; AEnable: Boolean): Boolean;

{ the VCL's message helpers over a TMessage }
function SendControlMessage(AControl: Vcl.Base.Controls.TControl; AMsg: Cardinal; AWParam: WPARAM = 0; ALParam: LPARAM = 0): LRESULT;

const
  { BevelKind := bkFlat, as Delphi's sources have it. Not bkNone: the kind of a button (Vcl.Buttons) is meant by it }
  bkTile = TBevelKind.bkTile;
  bkSoft = TBevelKind.bkSoft;
  bkFlat = TBevelKind.bkFlat;

var
  { the ground of a form's Canvas (Vcl.WinForms) }
  FormCanvasGround: function(AForm: Vcl.Base.Controls.TControl): TControlGround = nil;

type
  TFormWindowProcGetter = function(AControl: Vcl.Base.Controls.TControl): TWndMethod;
  TFormWindowProcSetter = procedure(AControl: Vcl.Base.Controls.TControl; AValue: TWndMethod);

var
  { a form's WindowProc through a TControl (Vcl.WinForms: a form is no TWinControl here) }
  FormWindowProcGetter: TFormWindowProcGetter;
  FormWindowProcSetter: TFormWindowProcSetter;

implementation

uses
  Winapi.Imm, System.Lang, System.Log,
  Vcl.Base.Forms, Vcl.Ime;

const
  UtilityWindowClass = 'SC.ControlMessageWindow';

var
  UtilityClassRegistered: Boolean;
  { the class and message pairs TellUnanswered has told }
  UnansweredTold: TStringList;

{ the control a message-only window stands for; nil for a real window }
function WindowlessControlOf(AHandle: HWND): Vcl.Base.Controls.TControl;
begin
  Result := nil;
  if AHandle = 0 then
    Exit;
  var Name: array[0..63] of WideChar;
  if (GetClassNameW(AHandle, @Name[0], Length(Name)) = 0) or (string(PWideChar(@Name[0])) <> UtilityWindowClass) or
    (GetWindowLongPtrW(AHandle, GWL_STYLE) and WS_POPUP <> 0) then
    Exit;
  Result := Vcl.Base.Controls.TControl(GetWindowLongPtrW(AHandle, GWLP_USERDATA));
end;

function Win32NLSEnableIME(AWindow: HWND; AEnable: Boolean): Boolean;
begin
  var Control := WindowlessControlOf(AWindow);
  if Control is TCustomWinControl then
  begin
    Result := not TCustomWinControl(Control).FImeOff;
    if Result <> AEnable then
      TCustomWinControl(Control).TurnImeOff(not AEnable);
    Exit;
  end;

  var Context := ImmGetContext(AWindow);
  Result := Context <> 0;
  if Result then
    ImmReleaseContext(AWindow, Context);
  if Result = AEnable then
    Exit;
  if AEnable then
    ImmAssociateContextEx(AWindow, 0, IACE_DEFAULT)
  else
    ImmAssociateContext(AWindow, 0);
end;

function KeyWindowOf(AHandle: HWND; var APoint: TPoint): HWND;
begin
  Result := AHandle;
  var Control := WindowlessControlOf(AHandle);
  if Control = nil then
    Exit;
  var Window := Control.WindowControl;
  if (Window = nil) or (Window.Handle = 0) then
    Exit;
  var Scale := Window.Scale;
  var OnScreen := Control.PixelsToScreen(Point(Round(APoint.X * Scale), Round(APoint.Y * Scale)));
  ScreenToClient(Window.Handle, OnScreen);
  APoint := OnScreen;
  Result := Window.Handle;
end;

{ ---- TMargins / TPadding ---- }

constructor TMargins.Create(Control: Vcl.Base.Controls.TControl);
begin
  inherited Create;
  InitDefaults(Self);
end;

class procedure TMargins.InitDefaults(Margins: TMargins);
begin
  Margins.FLeft := DefaultValue;
  Margins.FTop := DefaultValue;
  Margins.FRight := DefaultValue;
  Margins.FBottom := DefaultValue;
end;

class function TMargins.DefaultValue: Integer;
begin
  Result := 3;
end;

class function TPadding.DefaultValue: Integer;
begin
  Result := 0;
end;

procedure MoveWindowOrg(DC: HDC; DX, DY: Integer);
begin
  var Origin: TPoint;
  if GetWindowOrgEx(DC, Origin) then
    SetWindowOrgEx(DC, Origin.X - DX, Origin.Y - DY, nil);
end;

procedure TMargins.SetValue(AIndex, AValue: Integer);
begin
  case AIndex of
    0: FLeft := AValue;
    1: FTop := AValue;
    2: FRight := AValue;
    3: FBottom := AValue;
  end;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TMargins.SetBounds(ALeft, ATop, ARight, ABottom: Integer);
begin
  FLeft := ALeft;
  FTop := ATop;
  FRight := ARight;
  FBottom := ABottom;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TMargins.Assign(Source: TPersistent);
begin
  if Source is TMargins then
    SetBounds(TMargins(Source).FLeft, TMargins(Source).FTop, TMargins(Source).FRight, TMargins(Source).FBottom)
  else
    inherited Assign(Source);
end;
{ ---- TControlHelper ---- }

function TControlHelper.GetLeftI: Integer;
begin
  { a form in a frame inside another window (an MDI child): its place is the frame's }
  var Holder := PlaceControl;
  Result := if Holder = Self then Round(inherited Left) else Holder.Left;
end;

function TControlHelper.GetTopI: Integer;
begin
  var Holder := PlaceControl;
  Result := if Holder = Self then Round(inherited Top) else Holder.Top;
end;

function TControlHelper.GetWidthI: Integer;
begin
  Result := Round(inherited Width);
end;

function TControlHelper.GetHeightI: Integer;
begin
  Result := Round(inherited Height);
end;

procedure TControlHelper.SetLeftI(AValue: Integer);
begin
  var Holder := PlaceControl;
  if Holder = Self then
    inherited Left := AValue
  else
    Holder.Left := AValue;
end;

procedure TControlHelper.SetTopI(AValue: Integer);
begin
  var Holder := PlaceControl;
  if Holder = Self then
    inherited Top := AValue
  else
    Holder.Top := AValue;
end;

procedure TControlHelper.SetWidthI(AValue: Integer);
begin
  inherited Width := AValue;
end;

procedure TControlHelper.SetHeightI(AValue: Integer);
begin
  inherited Height := AValue;
end;

function TControlHelper.GetClientRect: TRect;
begin
  Result := Rect(0, 0, GetWidthI, GetHeightI);
end;

function TControlHelper.GetBoundsRect: TRect;
begin
  Result := Bounds(GetLeftI, GetTopI, GetWidthI, GetHeightI);
end;

procedure TControlHelper.SetBoundsRect(const AValue: TRect);
begin
  SetBounds(AValue.Left, AValue.Top, AValue.Right - AValue.Left, AValue.Bottom - AValue.Top);
end;

procedure TControlHelper.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  { a form in a frame inside another window (an MDI child): the place is the frame's, the size the form's own -
    its SetBounds makes the frame follow }
  var Holder := PlaceControl;
  if Holder <> Self then
  begin
    Holder.SetBounds(ALeft, ATop, Holder.Width, Holder.Height);
    inherited SetBounds(inherited Left, inherited Top, Single(AWidth), Single(AHeight));
    Exit;
  end;
  { an SC control: its virtual SetBounds (SC overrides it) }
  if Self is TCustomWinControl then
    TCustomWinControl(Self).SetBounds(ALeft, ATop, AWidth, AHeight)
  else
    inherited SetBounds(Single(ALeft), Single(ATop), Single(AWidth), Single(AHeight));
end;

function TControlHelper.GetControl(AIndex: Integer): Vcl.Base.Controls.TControl;
begin
  Result := Children[AIndex];
end;

function TControlHelper.GetControlCount: Integer;
begin
  Result := ChildCount;
end;

function TControlHelper.ClientToScreen(const APoint: TPoint): TPoint;
var
  X, Y: Single;
begin
  WindowOrigin(X, Y);
  var Window := WindowControl;
  if not Assigned(Window) then
    Exit(APoint);
  var Scale := Window.Scale;
  Result.X := Round((X + APoint.X) * Scale);
  Result.Y := Round((Y + APoint.Y) * Scale);
  if Window.Handle <> 0 then
    Winapi.Windows.ClientToScreen(Window.Handle, Result);
end;

function TControlHelper.GetClientOrigin: TPoint;
begin
  Result := ClientToScreen(Point(0, 0));
end;

function TControlHelper.ClientToParent(const APoint: TPoint; AParent: Vcl.Base.Controls.TControl): TPoint;
begin
  if AParent = nil then
    AParent := Parent;
  Result := if AParent = nil then APoint else AParent.ScreenToClient(ClientToScreen(APoint));
end;

function TControlHelper.ParentToClient(const APoint: TPoint; AParent: Vcl.Base.Controls.TControl): TPoint;
begin
  if AParent = nil then
    AParent := Parent;
  Result := if AParent = nil then APoint else ScreenToClient(AParent.ClientToScreen(APoint));
end;

function TControlHelper.ScreenToClient(const APoint: TPoint): TPoint;
var
  X, Y: Single;
begin
  WindowOrigin(X, Y);
  var Window := WindowControl;
  if not Assigned(Window) then
    Exit(APoint);
  var Pixel := APoint;
  if Window.Handle <> 0 then
    Winapi.Windows.ScreenToClient(Window.Handle, Pixel);
  var Scale := Window.Scale;
  Result.X := Round(Pixel.X / Scale - X);
  Result.Y := Round(Pixel.Y / Scale - Y);
end;

function TControlHelper.Showing: Boolean;
begin
  var Control: Vcl.Base.Controls.TControl := Self;
  while Assigned(Control) do
  begin
    { a form's window is asked below; a designed form's Visible is only a value }
    if not Control.OwnVisible then
      Exit(False);
    Control := Control.Parent;
  end;
  var Window := WindowControl;
  Result := Assigned(Window) and (Window.Handle <> 0) and IsWindowVisible(Window.Handle);
end;

function TControlHelper.Perform(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT;
var
  Message: TMessage;
begin
  Message.Msg := AMsg;
  Message.WParam := AWParam;
  Message.LParam := ALParam;
  Message.Result := 0;
  if Self is TCustomWinControl then
    TCustomWinControl(Self).WindowProc(Message)
  else
    Dispatch(Message);
  Result := Message.Result;
end;

function TControlHelper.Handle: HWND;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).Handle);
  var Window := WindowControl;
  Result := if Assigned(Window) then Window.Handle else 0;
end;

function TControlHelper.CurrentPPI: Integer;
begin
  Result := USER_DEFAULT_SCREEN_DPI;
end;

var
  ScratchMargins: TMargins;
  ScratchBrush: Vcl.Graphics.TBrush;
  ScratchPadding: TPadding;
  ScratchConstraints: TSizeConstraints;
  ScratchFont: TFont;
  { Mouse.DragThreshold (Delphi's default) }
  DragDistance: Integer = 5;

{ ---- TMouse ---- }

function TMouse.GetCursorPos: TPoint;
begin
  if not Winapi.Windows.GetCursorPos(Result) then
    Result := Point(0, 0);
end;

procedure TMouse.SetCursorPos(const AValue: TPoint);
begin
  Winapi.Windows.SetCursorPos(AValue.X, AValue.Y);
end;

function TMouse.GetIsDragging: Boolean;
begin
  Result := Assigned(DragSource);
end;

function TMouse.GetDragThreshold: Integer;
begin
  Result := DragDistance;
end;

procedure TMouse.SetDragThreshold(AValue: Integer);
begin
  DragDistance := AValue;
end;

function TMouse.GetWheelScrollLines: Integer;
begin
  if not SystemParametersInfoW(SPI_GETWHEELSCROLLLINES, 0, @Result, 0) then
    Result := 3;
end;

function TControlHelper.GetTextBuf(ABuffer: PChar; ASize: Integer): Integer;
begin
  Result := 0;
  if (ABuffer = nil) or (ASize <= 0) then
    Exit;
  { an edit answers itself }
  if Perform(WM_GETTEXTLENGTH, 0, 0) > 0 then
    Exit(Integer(Perform(WM_GETTEXT, WPARAM(ASize), LPARAM(ABuffer))));
  var Text := Caption;
  Result := Min(Length(Text), ASize - 1);
  if Result > 0 then
    Move(PChar(Text)^, ABuffer^, Result * SizeOf(Char));
  ABuffer[Result] := #0;
end;

procedure TControlHelper.SetTextBuf(ABuffer: PChar);
begin
  var Text := string(ABuffer);
  { an edit answers the message (1); other controls have a caption }
  if Perform(WM_SETTEXT, 0, LPARAM(PChar(Text))) = 0 then
    Caption := Text;
end;

function TControlHelper.IsRightToLeft: Boolean;
begin
  Result := BiDiMode <> bdLeftToRight;
end;

function TControlHelper.UseRightToLeftAlignment: Boolean;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).UseRightToLeftAlignment);
  Result := BiDiMode = bdRightToLeft;
end;

procedure TControlHelper.ScaleForPPI(ANewPPI: Integer);
begin
end;

procedure TControlHelper.ScaleForCurrentDPI;
begin
end;

function KeysToShiftState(AKeys: Word): TShiftState;
begin
  Result := MouseKeysToShiftState(AKeys);
end;

function KeyDataToShiftState(AKeyData: NativeInt): TShiftState;
begin
  Result := [];
  if GetKeyState(VK_SHIFT) < 0 then Include(Result, ssShift);
  if GetKeyState(VK_CONTROL) < 0 then Include(Result, ssCtrl);
  if AKeyData and $20000000 <> 0 then Include(Result, ssAlt);
end;

procedure TTouchManager.Assign(Source: TPersistent);
begin
  if Source is TTouchManager then
  begin
    var Other := TTouchManager(Source);
    FGestureManager := Other.FGestureManager;
    FInteractiveGestures := Other.FInteractiveGestures;
    FInteractiveGestureOptions := Other.FInteractiveGestureOptions;
  end
  else
    inherited Assign(Source);
end;

function TControlHelper.GetStyleElements: TStyleElements;
begin
  Result := if Self is TCustomWinControl then TCustomWinControl(Self).StyleElements else [seFont, seClient, seBorder];
end;

procedure TControlHelper.SetStyleElements(AValue: TStyleElements);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).StyleElements := AValue;
end;

{ in tab order, as Tab goes }
procedure CollectFocusable(AControl: Vcl.Base.Controls.TControl; AList: TList);
begin
  var Sorted := TList.Create;
  try
    for var I := 0 to AControl.ControlCount - 1 do
    begin
      var Child := AControl.Controls[I];
      { an MDI child's controls are not those of the form around it }
      if not (Child.Visible and Child.Enabled) or Child.KeepsTab then
        Continue;
      var Place := Sorted.Count;
      while (Place > 0) and (Vcl.Base.Controls.TControl(Sorted[Place - 1]).TabOrder > Child.TabOrder) do
        Dec(Place);
      Sorted.Insert(Place, Child);
    end;
    for var I := 0 to Sorted.Count - 1 do
    begin
      var Child := Vcl.Base.Controls.TControl(Sorted[I]);
      if Child.CanFocus then
        AList.Add(Child);
      CollectFocusable(Child, AList);
    end;
  finally
    Sorted.Free;
  end;
end;

function TControlHelper.FindNextControl(ACurrent: Vcl.Base.Controls.TControl; AGoForward, ACheckTabStop,
  ACheckParent: Boolean): Vcl.Base.Controls.TControl;
begin
  Result := nil;
  var List := TList.Create;
  try
    CollectFocusable(Self, List);
    { from ACurrent, though it is no tab stop itself; one that is not in the list is before the first and after the last }
    var Index := List.IndexOf(ACurrent);
    if (Index < 0) and not AGoForward then
      Index := List.Count;
    for var I := 1 to List.Count do
    begin
      Index := if AGoForward then Index + 1 else Index - 1;
      if Index >= List.Count then
        Index := 0
      else if Index < 0 then
        Index := List.Count - 1;
      var Candidate := Vcl.Base.Controls.TControl(List[Index]);
      if (not ACheckTabStop or Candidate.TabStop) and (not ACheckParent or (Candidate.Parent = Self)) then
        Exit(Candidate);
    end;
  finally
    List.Free;
  end;
end;

procedure TControlHelper.SelectNext(ACurrent: Vcl.Base.Controls.TControl; AGoForward, ACheckTabStop: Boolean);
begin
  var Next := FindNextControl(ACurrent, AGoForward, ACheckTabStop, False);
  if Assigned(Next) then
    Next.SetFocus;
end;

function TControlHelper.ControlAtPos(const APos: TPoint; AAllowDisabled: Boolean; AAllowWinControls: Boolean;
  AAllLevels: Boolean): Vcl.Base.Controls.TControl;
begin
  Result := nil;
  for var Index := ControlCount - 1 downto 0 do
  begin
    var Child := Controls[Index];
    if Child.Visible and (AAllowDisabled or Child.Enabled) and Child.BoundsRect.Contains(APos) then
    begin
      Result := Child;
      if AAllLevels then
      begin
        var Deeper := Child.ControlAtPos(Point(APos.X - Child.Left, APos.Y - Child.Top), AAllowDisabled,
          AAllowWinControls, True);
        if Assigned(Deeper) then
          Result := Deeper;
      end;
      Exit;
    end;
  end;
end;

function TControlHelper.GetHelpKeyword: string;
begin
  Result := '';
  if Self is TCustomWinControl then
    Result := TCustomWinControl(Self).HelpKeyword
  else if Assigned(FormHelpKeywordHook) then
    FormHelpKeywordHook(Self, False, Result);
end;

procedure TControlHelper.SetHelpKeyword(const AValue: string);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).HelpKeyword := AValue
  else if Assigned(FormHelpKeywordHook) then
  begin
    var Value := AValue;
    FormHelpKeywordHook(Self, True, Value);
  end;
end;

function TControlHelper.GetHelpContext: THelpContext;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).HelpContext);
  var Value: Integer := 0;
  if Assigned(FormSurfaceValueHook) then
    FormSurfaceValueHook(Self, 0, False, Value);
  Result := Value;
end;

function BitsOfState(const AState: TControlState): Integer;
begin
  Result := 0;
  for var Flag in AState do
    Result := Result or (1 shl Ord(Flag));
end;

function StateOfBits(ABits: Integer): TControlState;
begin
  Result := [];
  for var Flag := Low(TControlStateFlag) to High(TControlStateFlag) do
    if ABits and (1 shl Ord(Flag)) <> 0 then
      Include(Result, Flag);
end;

function TControlHelper.GetDoubleBuffered: Boolean;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).DoubleBuffered);
  var Value: Integer := 1;
  if Assigned(FormSurfaceValueHook) then
    FormSurfaceValueHook(Self, 1, False, Value);
  Result := Value <> 0;
end;

procedure TControlHelper.SetDoubleBuffered(AValue: Boolean);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).DoubleBuffered := AValue
  else if Assigned(FormSurfaceValueHook) then
  begin
    var Value: Integer := Ord(AValue);
    FormSurfaceValueHook(Self, 1, True, Value);
  end;
end;

function TControlHelper.GetBiDiMode: TBiDiMode;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).BiDiMode);
  var Value: Integer := Ord(bdLeftToRight);
  if Assigned(FormSurfaceValueHook) then
    FormSurfaceValueHook(Self, 2, False, Value);
  Result := TBiDiMode(Value);
end;

function TControlHelper.DrawTextBiDiModeFlags(AFlags: Longint): Longint;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).DrawTextBiDiModeFlags(AFlags));
  Result := AFlags;
  if (BiDiMode = bdRightToLeft) and (Result and DT_CENTER = 0) then
    Result := Result xor DT_RIGHT;
  Result := Result or DrawTextBiDiModeFlagsReadingOnly;
end;

function TControlHelper.DrawTextBiDiModeFlagsReadingOnly: Longint;
begin
  Result := if BiDiMode <> bdLeftToRight then DT_RTLREADING else 0;
end;

procedure TControlHelper.SetBiDiMode(AValue: TBiDiMode);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).BiDiMode := AValue
  else if Assigned(FormSurfaceValueHook) then
  begin
    var Value: Integer := Ord(AValue);
    FormSurfaceValueHook(Self, 2, True, Value);
  end;
end;

function TControlHelper.GetControlState: TControlState;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).ControlState);
  var Value: Integer := 0;
  if Assigned(FormSurfaceValueHook) then
    FormSurfaceValueHook(Self, 3, False, Value);
  Result := StateOfBits(Value);
end;

procedure TControlHelper.SetControlState(AValue: TControlState);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).ControlState := AValue
  else if Assigned(FormSurfaceValueHook) then
  begin
    var Value := BitsOfState(AValue);
    FormSurfaceValueHook(Self, 3, True, Value);
  end;
end;

procedure TControlHelper.Broadcast(var Message);
begin
  for var I := 0 to ControlCount - 1 do
  begin
    var Child := Controls[I];
    if Child is TCustomWinControl then
      TCustomWinControl(Child).WindowProc(TMessage(Message))
    else
      Child.Dispatch(Message);
    if TMessage(Message).Result <> 0 then
      Exit;
  end;
end;

procedure TControlHelper.NotifyControls(Msg: Word);
begin
  for var I := ControlCount - 1 downto 0 do
  begin
    { an answer to it may have removed others }
    if I >= ControlCount then
      Continue;
    var Told := Default(TMessage);
    Told.Msg := Msg;
    if Controls[I] is TCustomWinControl then
      TCustomWinControl(Controls[I]).WindowProc(Told)
    else
      Controls[I].Dispatch(Told);
  end;
end;

procedure TControlHelper.InsertControl(AControl: Vcl.Base.Controls.TControl);
begin
  if Assigned(AControl) then
    AControl.Parent := Self;
end;

procedure TControlHelper.RemoveControl(AControl: Vcl.Base.Controls.TControl);
begin
  if Assigned(AControl) and (AControl.Parent = Self) then
    AControl.Parent := nil;
end;

procedure TControlHelper.SelectFirst;
begin
  SelectNext(nil, True, True);
end;

function TControlHelper.GetTopParentHandle: HWND;
begin
  var Top: Vcl.Base.Controls.TControl := Self;
  while Assigned(Top.Parent) do
    Top := Top.Parent;
  Result := Top.Handle;
end;

function TControlHelper.DoKeyPress(var Message: TWMKey): Boolean;
begin
  if Self is TCustomWinControl then
    Result := TCustomWinControl(Self).DoKeyPress(Message)
  else
    Result := Assigned(SurfaceKeyPressHook) and SurfaceKeyPressHook(Self, Message);
end;

procedure TControlHelper.SetHelpContext(AValue: THelpContext);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).HelpContext := AValue
  else if Assigned(FormSurfaceValueHook) then
  begin
    var Value: Integer := AValue;
    FormSurfaceValueHook(Self, 0, True, Value);
  end;
end;

procedure TControlHelper.UpdateExplicitBounds;
begin
end;

procedure TControlHelper.DisableAlign;
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).DisableAlign;
end;

procedure TControlHelper.EnableAlign;
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).EnableAlign;
end;

procedure TControlHelper.GetTabOrderList(AList: TList);
begin
  CollectFocusable(Self, AList);
end;

function TControlHelper.GetWindowProc: TWndMethod;
begin
  if Self is TCustomWinControl then
    Result := TCustomWinControl(Self).WindowProc
  else if Assigned(FormWindowProcGetter) then
    Result := FormWindowProcGetter(Self)
  else
    Result := nil;
end;

procedure TControlHelper.SetWindowProc(AValue: TWndMethod);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).WindowProc := AValue
  else if Assigned(FormWindowProcSetter) then
    FormWindowProcSetter(Self, AValue);
end;

function TControlHelper.GetOnClick: TNotifyEvent;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).OnClick);
  Result := nil;
  if IsPublishedProp(Self, 'OnClick') then
    Result := TNotifyEvent(GetMethodProp(Self, 'OnClick'));
end;

procedure TControlHelper.SetOnClick(AValue: TNotifyEvent);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).OnClick := AValue
  else if IsPublishedProp(Self, 'OnClick') then
    SetMethodProp(Self, 'OnClick', TMethod(AValue));
end;

function TControlHelper.GetOnResize: TNotifyEvent;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).OnResize);
  Result := nil;
  if IsPublishedProp(Self, 'OnResize') then
    Result := TNotifyEvent(GetMethodProp(Self, 'OnResize'));
end;

procedure TControlHelper.SetOnResize(AValue: TNotifyEvent);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).OnResize := AValue
  else if IsPublishedProp(Self, 'OnResize') then
    SetMethodProp(Self, 'OnResize', TMethod(AValue));
end;

function TControlHelper.GetOnDblClick: TNotifyEvent;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).OnDblClick);
  Result := nil;
  if IsPublishedProp(Self, 'OnDblClick') then
    Result := TNotifyEvent(GetMethodProp(Self, 'OnDblClick'));
end;

procedure TControlHelper.SetOnDblClick(AValue: TNotifyEvent);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).OnDblClick := AValue
  else if IsPublishedProp(Self, 'OnDblClick') then
    SetMethodProp(Self, 'OnDblClick', TMethod(AValue));
end;

function TControlHelper.GetAlignWithMargins: Boolean;
begin
  Result := (Self is TCustomWinControl) and TCustomWinControl(Self).AlignWithMargins;
end;

procedure TControlHelper.SetAlignWithMargins(AValue: Boolean);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).AlignWithMargins := AValue;
end;

function TControlHelper.Margins: TMargins;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).Margins);
  if not Assigned(ScratchMargins) then
    ScratchMargins := TMargins.Create;
  Result := ScratchMargins;
end;

function TControlHelper.Padding: TPadding;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).Padding);
  if Assigned(FormPaddingHook) and FormPaddingHook(Self, Result) then
    Exit;
  if not Assigned(ScratchPadding) then
    ScratchPadding := TPadding.Create;
  Result := ScratchPadding;
end;

function TControlHelper.Constraints: TSizeConstraints;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).Constraints);
  { a form's own: the forms' helper (TFormHelper) is found before the form's property }
  if Self is Vcl.Base.Forms.TForm then
    Exit(Vcl.Base.Forms.TForm(Self).Constraints);
  if not Assigned(ScratchConstraints) then
    ScratchConstraints := TSizeConstraints.Create;
  Result := ScratchConstraints;
end;

function TControlHelper.GetFont: TFont;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).Font);
  { a form's own, as above: until 2026-12-27 every form's Font was the one scratch object }
  if Self is Vcl.Base.Forms.TForm then
  begin
    var Own := FontForChildren;
    if Own is TFont then
      Exit(TFont(Own));
  end;
  if not Assigned(ScratchFont) then
    ScratchFont := TFont.Create;
  Result := ScratchFont;
end;

procedure TControlHelper.SetFont(AValue: TFont);
begin
  GetFont.Assign(AValue);
end;

function TControlHelper.Brush: Vcl.Graphics.TBrush;
begin
  if not Assigned(ScratchBrush) then
    ScratchBrush := Vcl.Graphics.TBrush.Create;
  ScratchBrush.Color := Color;
  Result := ScratchBrush;
end;

function TControlHelper.GetTextLen: Integer;
begin
  Result := Integer(Perform(WM_GETTEXTLENGTH, 0, 0));
  if Result <= 0 then
    Result := Length(Caption);
end;

function TControlHelper.ContainsControl(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  var Control := AControl;
  while Assigned(Control) and (Control <> Self) do
    Control := Control.Parent;
  Result := Assigned(Control);
end;

function PlatformMainForm: TObject;
begin
  Result := if Assigned(Vcl.Base.Forms.Application) then Vcl.Base.Forms.Application.MainForm else nil;
end;

{ a window of this process: another program built with this library has windows of the same class, whose
  GWLP_USERDATA is an address there }
function IsOwnWindow(AWindow: HWND): Boolean;
begin
  var ProcessId: DWORD := 0;
  GetWindowThreadProcessId(AWindow, @ProcessId);
  Result := ProcessId = GetCurrentProcessId;
end;

function FindControl(AWindow: HWND): Vcl.Base.Controls.TControl;
var
  ClassName: array[0..63] of WideChar;
begin
  Result := nil;
  if (AWindow = 0) or not IsOwnWindow(AWindow) or (GetClassNameW(AWindow, @ClassName[0], Length(ClassName)) = 0) then
    Exit;
  { only our own windows keep an object in GWLP_USERDATA }
  var Name := string(PWideChar(@ClassName[0]));
  var Owner := TObject(GetWindowLongPtrW(AWindow, GWLP_USERDATA));
  if ((Name = UtilityWindowClass) or (Name = 'UIForm')) and (Owner is Vcl.Base.Controls.TControl) then
    Result := Vcl.Base.Controls.TControl(Owner);
end;

function FindDragTarget(const Pos: TPoint; AllowDisabled: Boolean): Vcl.Base.Controls.TControl;
begin
  Result := FindVCLWindow(Pos);
  if not Assigned(Result) then
    Exit;
  { from the outermost control down again, this time passing over what is disabled }
  while Assigned(Result.Parent) do
    Result := Result.Parent;
  var Deepest := Result.ControlAtPos(Result.ScreenToClient(Pos), AllowDisabled, True, True);
  if Assigned(Deepest) then
    Result := Deepest;
end;

function FindVCLWindow(const APos: TPoint): Vcl.Base.Controls.TControl;
var
  ClassName: array[0..63] of WideChar;
begin
  Result := nil;
  var Window := WindowFromPoint(APos);
  if (Window = 0) or not IsOwnWindow(Window) or (GetClassNameW(Window, @ClassName[0], Length(ClassName)) = 0) then
    Exit;
  { only our own windows keep an object in GWLP_USERDATA }
  var Name := string(PWideChar(@ClassName[0]));
  var Owner := TObject(GetWindowLongPtrW(Window, GWLP_USERDATA));
  if (Name = UtilityWindowClass) and (Owner is TCustomWinControl) then
    Exit(TCustomWinControl(Owner));
  if (Name <> 'UIForm') or not (Owner is Vcl.Base.Controls.TControl) then
    Exit;
  { a platform form: the deepest control under the point }
  var Current := Vcl.Base.Controls.TControl(Owner);
  var Local := Current.ScreenToClient(APos);
  repeat
    var Found: Vcl.Base.Controls.TControl := nil;
    for var Index := Current.ControlCount - 1 downto 0 do
    begin
      var Child := Current.Controls[Index];
      if Child.Visible and Child.BoundsRect.Contains(Local) then
      begin
        Found := Child;
        Local := Point(Local.X - Child.Left, Local.Y - Child.Top);
        Break;
      end;
    end;
    if Assigned(Found) then
      Current := Found;
  until not Assigned(Found);
  Result := Current;
end;

{ ---- dragging ---- }

var
  { the control pressed, its window, where (screen pixels) and how far the mouse has to go }
  DragControl: Vcl.Base.Controls.TControl;
  DragWindow: Vcl.Base.Controls.TWinControl;
  DragFrom, DragAt: TPoint;
  DragNeeds: Integer;
  DragShape: TCursor;
  { it has gone that far }
  DragRuns: Boolean;
  { what the targets are given: DragControl, or OnStartDrag's object }
  DragWhat: TObject;
  DragTarget: Vcl.Base.Controls.TControl;
  DragAccepted: Boolean;
  { the control an ending drag began on, while its target handles the drop (which may free it) }
  DragEnding: Vcl.Base.Controls.TControl;

function DragSource: Vcl.Base.Controls.TControl;
begin
  Result := if DragRuns then DragControl else nil;
end;

{ nothing is dragged any more }
procedure ForgetDrag;
begin
  DragControl := nil;
  DragWindow := nil;
  DragWhat := nil;
  DragTarget := nil;
  DragAccepted := False;
  DragRuns := False;
  DragMessage := nil;
end;

procedure DragGone(AControl: Vcl.Base.Controls.TControl);
begin
  if AControl = DragEnding then
    DragEnding := nil;
  if AControl = DragTarget then
  begin
    DragTarget := nil;
    DragAccepted := False;
  end;
  if (AControl = DragControl) or (AControl = DragWindow) then
    ForgetDrag;
end;

{ ATarget's answer to a step at the pointer. Its handler may free controls and end the drag }
function TellTarget(ATarget: Vcl.Base.Controls.TControl; AStep: TDragStep): Boolean;
begin
  var Place := ATarget.ScreenToClient(DragAt);
  var What := DragWhat;
  Result := ATarget.DragStep(AStep, What, Place.X, Place.Y);
end;

procedure ShowDragCursor;
begin
  var Shape := CursorHandle(if DragAccepted then DragShape else crNoDrop);
  { a cursor of the application's own is not in this table }
  if Shape = 0 then
    Shape := CursorHandle(crDrag);
  Winapi.Windows.SetCursor(Shape);
end;

procedure DragTo(const APoint: TPoint);
begin
  DragAt := APoint;
  var Under := FindVCLWindow(APoint);
  var Step := dsMove;
  if Under <> DragTarget then
  begin
    var Left := DragTarget;
    DragTarget := nil;
    DragAccepted := False;
    if Assigned(Left) then
    begin
      TellTarget(Left, dsLeave);
      if not DragRuns then
        Exit;
      { its handler may have changed what is there }
      Under := FindVCLWindow(APoint);
    end;
    DragTarget := Under;
    Step := dsEnter;
  end;
  if Assigned(DragTarget) then
  begin
    var Accepted := TellTarget(DragTarget, Step);
    if not DragRuns then
      Exit;
    DragAccepted := Accepted and Assigned(DragTarget);
  end;
  ShowDragCursor;
end;

procedure RunDrag;
begin
  DragRuns := True;
  DragWhat := DragControl;
  var Place := DragControl.ScreenToClient(DragFrom);
  var What := DragWhat;
  DragControl.DragStep(dsStart, What, Place.X, Place.Y);
  if not DragRuns then
    Exit;
  DragWhat := What;
  { the control may have let the mouse go when it was told }
  DragControl.MouseCapture := True;
end;

procedure FinishDrag(ADrop: Boolean);
begin
  if not Assigned(DragControl) then
    Exit;
  var Source := DragControl;
  var Target := DragTarget;
  var What := DragWhat;
  var Ran := DragRuns;
  var Dropped := ADrop and Ran and DragAccepted and Assigned(Target);
  { a drop that is none: the target hears that it is over }
  if Assigned(Target) and not Dropped then
  begin
    DragTarget := nil;
    TellTarget(Target, dsLeave);
    if DragControl <> Source then
      Exit;
    Target := nil;
  end;
  { nothing is dragged while the handlers run: they may show a dialog, or begin another drag }
  ForgetDrag;
  DragEnding := Source;
  if Ran then
    Source.MouseCapture := False;
  var Place := Point(0, 0);
  if Dropped then
  begin
    Place := Target.ScreenToClient(DragAt);
    Target.DragStep(dsDrop, What, Place.X, Place.Y);
  end
  else if Assigned(DragEnding) then
  begin
    var Nowhere: TObject := nil;
    Source.DragStep(dsCancel, Nowhere, 0, 0);
  end;
  if Ran and Assigned(DragEnding) then
  begin
    var Where: TObject := if Dropped then Target else nil;
    Source.DragStep(dsEnd, Where, Place.X, Place.Y);
  end;
  DragEnding := nil;
end;

procedure CancelDrag;
begin
  FinishDrag(False);
end;

function MessageOfDrag(AWindow: Vcl.Base.Controls.TWinControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM;
  out AResult: LRESULT): Boolean;

  function PointerPlace: TPoint;
  begin
    Result := Point(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam)));
    Winapi.Windows.ClientToScreen(AWindow.Handle, Result);
  end;

begin
  AResult := 0;
  Result := False;
  case AMsg of
    WM_MOUSEMOVE:
      if AWindow = DragWindow then
      begin
        { the button was released where the window did not hear of it }
        if AWParam and MK_LBUTTON = 0 then
        begin
          FinishDrag(False);
          Exit;
        end;
        var Place := PointerPlace;
        if not DragRuns then
        begin
          if (Abs(Place.X - DragFrom.X) < DragNeeds) and (Abs(Place.Y - DragFrom.Y) < DragNeeds) then
            Exit;
          RunDrag;
        end;
        if DragRuns then
          DragTo(Place);
        Result := True;
      end;
    WM_LBUTTONUP:
      if AWindow = DragWindow then
      begin
        Result := DragRuns;
        if DragRuns then
          DragTo(PointerPlace);
        FinishDrag(True);
      end;
    { another button while dragging is not for the control }
    WM_RBUTTONDOWN, WM_RBUTTONUP, WM_MBUTTONDOWN, WM_MBUTTONUP:
      Result := DragRuns and (AWindow = DragWindow);
    WM_CAPTURECHANGED:
      if (AWindow = DragWindow) and (HWND(ALParam) <> AWindow.Handle) then
        FinishDrag(False);
    WM_KEYDOWN, WM_KEYUP, WM_CHAR:
      if DragRuns then
      begin
        if (AMsg = WM_KEYDOWN) and (AWParam = VK_ESCAPE) then
          FinishDrag(False)
        else if AMsg <> WM_CHAR then
          { Ctrl may mean copy: the target answers again }
          DragTo(DragAt);
        Result := True;
      end;
    WM_SETCURSOR:
      if DragRuns then
      begin
        ShowDragCursor;
        AResult := 1;
        Result := True;
      end;
  end;
end;

procedure StartDrag(AControl: Vcl.Base.Controls.TControl; ACursor: TCursor; AImmediate: Boolean; AThreshold: Integer);
begin
  if Assigned(DragControl) then
    Exit;
  var Window := AControl.WindowControl;
  if not Assigned(Window) or (Window.Handle = 0) then
    Exit;
  DragControl := AControl;
  DragWindow := Window;
  DragShape := ACursor;
  DragNeeds := if AThreshold < 0 then DragDistance else AThreshold;
  DragFrom := MouseMessagePoint;
  DragAt := DragFrom;
  DragControlGone := DragGone;
  DragMessage := MessageOfDrag;
  if AImmediate then
    RunDrag;
end;

procedure GetCursorValues(AProc: TGetStrProc);
begin
  for var I := 0 to VclCursorNameCount - 1 do
    AProc(CursorNames[I].Name);
end;

function CursorToString(ACursor: TCursor): string;
begin
  Result := System.UIConsts.CursorToString(ACursor);
end;

function StringToCursor(const S: string): TCursor;
begin
  var Value: Longint;
  Result := TCursor(if IdentToCursor(S, Value) then Value else StrToInt(S));
end;

function CursorToIdent(ACursor: Longint; var AIdent: string): Boolean;
begin
  Result := System.UIConsts.CursorToIdent(ACursor, AIdent);
end;

function IdentToCursor(const AIdent: string; var ACursor: Longint): Boolean;
begin
  Result := System.UIConsts.IdentToCursor(AIdent, ACursor);
end;

function IsAccel(AKey: Word; const ACaption: string): Boolean;
begin
  Result := False;
  var Index := 1;
  while Index < Length(ACaption) do
  begin
    if ACaption[Index] = '&' then
    begin
      if ACaption[Index + 1] <> '&' then
        Exit(AnsiUpperCase(ACaption[Index + 1]) = AnsiUpperCase(Char(AKey)));
      Inc(Index);
    end;
    Inc(Index);
  end;
end;

function GetShortHint(const Hint: string): string;
begin
  var Bar := Pos('|', Hint);
  Result := if Bar = 0 then Hint else Copy(Hint, 1, Bar - 1);
end;

function GetLongHint(const Hint: string): string;
begin
  var Bar := Pos('|', Hint);
  Result := if Bar = 0 then Hint else Copy(Hint, Bar + 1, MaxInt);
end;

procedure AnswerPartHint(var AMsg: TCMHintShow; const AHint: string; const APartRect: TRect);
begin
  AMsg.HintInfo.HintStr := AHint;
  AMsg.HintInfo.CursorRect := APartRect;
  AMsg.HintInfo.ReshowTimeout := 0;
  AMsg.Result := 0;
end;

function TControlHelper.HandleAllocated: Boolean;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).HandleAllocated);
  var Window := WindowControl;
  Result := Assigned(Window) and (Window.Handle <> 0);
end;

function TControlHelper.ParentWindow: HWND;
begin
  Result := 0;
end;

function TControlHelper.GetCaption: TCaption;
begin
  { a platform control's own Caption (a form, a label, a button) through RTTI: this helper hides it
    in the IDE's code otherwise - an embedded designed form read '' }
  if Self is TCustomWinControl then
    Result := TCustomWinControl(Self).Caption
  else if IsPublishedProp(Self, 'Caption') then
    Result := GetStrProp(Self, 'Caption')
  else
    Result := '';
end;

procedure TControlHelper.SetCaption(const AValue: TCaption);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).Caption := AValue
  else if IsPublishedProp(Self, 'Caption') then
    SetStrProp(Self, 'Caption', AValue);
end;

function TControlHelper.GetColor: TColor;
begin
  if Self is TCustomWinControl then
    Exit(TCustomWinControl(Self).Color);
  var FormColor := 0;
  if Assigned(FormSurfaceValueHook) and FormSurfaceValueHook(Self, 4, False, FormColor) then
    Exit(TColor(FormColor));
  { a platform control: the background its style sheet gives it (CSS), else
    what shows through it - its parent's }
  var Control: Vcl.Base.Controls.TControl := Self;
  while Assigned(Control) and not (Control is TCustomWinControl) do
  begin
    var Background := Control.ComputedStyle.Background;
    if Background.A > 0 then
      { $RRGGBB to the VCL's $00BBGGRR }
      Exit(TColor(((Background.Rgb and $FF) shl 16) or (Background.Rgb and $FF00) or ((Background.Rgb shr 16) and $FF)));
    Control := Control.Parent;
  end;
  Result := if Assigned(Control) then TCustomWinControl(Control).Color else clBtnFace;
end;

procedure TControlHelper.SetColor(AValue: TColor);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).Color := AValue
  else if Assigned(FormSurfaceValueHook) then
  begin
    var FormColor := Integer(AValue);
    FormSurfaceValueHook(Self, 4, True, FormColor);
  end;
end;

function TControlHelper.GetShowHint: Boolean;
begin
  if Self is TCustomWinControl then
    Result := TCustomWinControl(Self).ShowHint
  else
    Result := HintShown;
end;

procedure TControlHelper.SetShowHint(AValue: Boolean);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).ShowHint := AValue;
end;

function TControlHelper.GetControlStyle: TControlStyle;
begin
  Result := if Self is TCustomWinControl then TCustomWinControl(Self).ControlStyle else [];
end;

procedure TControlHelper.SetControlStyle(AValue: TControlStyle);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).ControlStyle := AValue;
end;

function TControlHelper.GetAction: TBasicAction;
begin
  Result := if Self is TCustomWinControl then TCustomWinControl(Self).GetAction else nil;
end;

procedure TControlHelper.SetAction(AValue: TBasicAction);
begin
  if Self is TCustomWinControl then
    TCustomWinControl(Self).SetAction(AValue);
end;

function TControlHelper.GetActionLink: TBasicActionLink;
begin
  Result := if Self is TCustomWinControl then TCustomWinControl(Self).FActionLink else nil;
end;

function TControlHelper.WindowHandle: HWND;
begin
  Result := if HandleAllocated then Handle else 0;
end;

procedure TControlHelper.Realign;
begin
  { VCL: no aligning before the control has its window (a constructor that
    changes the font realigns before its fields exist); the window's creation
    aligns once }
  if (Self is TCustomWinControl) and not TCustomWinControl(Self).HandleAllocated then
    Exit;
  LayoutChildren;
  Invalidate;
end;
procedure TControlHelper.Repaint;
begin
  Invalidate;
end;

procedure TControlHelper.Refresh;
begin
  Invalidate;
end;

procedure TControlHelper.Update;
begin
  { painting is the window's frame; nothing to flush per control }
end;

{ ---- actions ---- }

function TCustomWinControl.GetAction: TBasicAction;
begin
  Result := if Assigned(FActionLink) then FActionLink.Action else nil;
end;

procedure TCustomWinControl.SetAction(AValue: TBasicAction);
begin
  if AValue = nil then
  begin
    FreeAndNil(FActionLink);
    ControlStyle := ControlStyle - [csActionClient];
  end
  else
  begin
    ControlStyle := ControlStyle + [csActionClient];
    if not Assigned(FActionLink) then
      FActionLink := GetActionLinkClass.Create(Self);
    FActionLink.Action := AValue;
    FActionLink.OnChange := DoActionChange;
    ActionChange(AValue, csLoading in AValue.ComponentState);
    AValue.FreeNotification(Self);
  end;
end;

var
  { TCustomWinControls, under UILock: a form may be made on another thread }
  ActionClients: TList;

function ActionClientCount: Integer;
begin
  UILock;
  try
    Result := if Assigned(ActionClients) then ActionClients.Count else 0;
  finally
    UIUnlock;
  end;
end;

function ActionClientAt(AIndex: Integer): TCustomWinControl;
begin
  UILock;
  try
    Result := if Assigned(ActionClients) and (AIndex < ActionClients.Count) then TCustomWinControl(ActionClients[AIndex]) else nil;
  finally
    UIUnlock;
  end;
end;

procedure TCustomWinControl.TrackActionClient;
begin
  var Asked := (csActionClient in ControlStyle) and not (csDestroying in ComponentState);
  if Asked = FActionClient then
    Exit;
  FActionClient := Asked;
  UILock;
  try
    if Asked then
    begin
      if not Assigned(ActionClients) then
        ActionClients := TList.Create;
      ActionClients.Add(Self);
    end
    else if Assigned(ActionClients) then
    begin
      { from the end: a form's controls go last made first }
      var Index := ActionClients.Count - 1;
      while (Index >= 0) and (ActionClients[Index] <> Pointer(Self)) do
        Dec(Index);
      if Index >= 0 then
        ActionClients.Delete(Index);
    end;
  finally
    UIUnlock;
  end;
end;

procedure TCustomWinControl.DoActionChange(Sender: TObject);
begin
  if Sender <> Action then
    Exit;
  FFollowingAction := True;
  try
    ActionChange(Sender, False);
  finally
    FFollowingAction := False;
  end;
end;

procedure TCustomWinControl.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  if Sender is TCustomAction then
  begin
    var Source := TCustomAction(Sender);
    if not CheckDefaults or (Caption = '') or (Caption = Name) then
      Caption := Source.Caption;
    if not CheckDefaults or Enabled then
      Enabled := Source.Enabled;
    if not CheckDefaults or (Hint = '') then
      Hint := Source.Hint;
    if not CheckDefaults or Visible then
      Visible := Source.Visible;
    if not CheckDefaults or not Assigned(FOnClick) then
      FOnClick := Source.OnExecute;
  end;
end;

function TCustomWinControl.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TControlActionLink;
end;

procedure TCustomWinControl.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  inherited SetBounds(Single(ALeft), Single(ATop), Single(AWidth), Single(AHeight));
end;

procedure TCustomWinControl.InitiateAction;
begin
  if Assigned(FActionLink) then
    FActionLink.Update;
end;

procedure TCustomWinControl.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and Assigned(FActionLink) and (AComponent = FActionLink.Action) then
    Action := nil;
  if (Operation = opRemove) and (AComponent = FPopupMenu) then
    FPopupMenu := nil;
end;

{ ---- TControlActionLink ---- }

procedure TControlActionLink.AssignClient(AClient: TObject);
begin
  FClient := AClient as TCustomWinControl;
end;

function TControlActionLink.IsCaptionLinked: Boolean;
begin
  Result := inherited IsCaptionLinked and (Action is TCustomAction) and (FClient.Caption = TCustomAction(Action).Caption);
end;

function TControlActionLink.IsEnabledLinked: Boolean;
begin
  Result := inherited IsEnabledLinked and (Action is TCustomAction) and (FClient.Enabled = TCustomAction(Action).Enabled);
end;

function TControlActionLink.IsHintLinked: Boolean;
begin
  Result := inherited IsHintLinked and (Action is TCustomAction) and (FClient.Hint = TCustomAction(Action).Hint);
end;

function TControlActionLink.IsVisibleLinked: Boolean;
begin
  Result := inherited IsVisibleLinked and (Action is TCustomAction) and (FClient.Visible = TCustomAction(Action).Visible);
end;

function TControlActionLink.IsOnExecuteLinked: Boolean;
begin
  Result := inherited IsOnExecuteLinked and (TMethod(FClient.FOnClick).Code = TMethod(Action.OnExecute).Code)
    and (TMethod(FClient.FOnClick).Data = TMethod(Action.OnExecute).Data);
end;

procedure TControlActionLink.SetCaption(const Value: string);
begin
  if IsCaptionLinked then
    FClient.Caption := Value;
end;

procedure TControlActionLink.SetEnabled(Value: Boolean);
begin
  if IsEnabledLinked then
    FClient.Enabled := Value;
end;

procedure TControlActionLink.SetHint(const Value: string);
begin
  if IsHintLinked then
    FClient.Hint := Value;
end;

procedure TControlActionLink.SetVisible(Value: Boolean);
begin
  if IsVisibleLinked then
    FClient.Visible := Value;
end;

procedure TControlActionLink.SetOnExecute(Value: TNotifyEvent);
begin
  if IsOnExecuteLinked then
    FClient.FOnClick := Value;
end;

function SendControlMessage(AControl: Vcl.Base.Controls.TControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT;
begin
  Result := AControl.Perform(AMsg, AWParam, ALParam);
end;

{ ---- the message window ---- }

var
  { UtilityWindowProc focusing a control: its own SetFocus may call Win32's again }
  RedirectingFocus: Boolean;

function UtilityWindowProc(AWindow: HWND; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
var
  Message: TMessage;
begin
  var Control := TCustomWinControl(GetWindowLongPtrW(AWindow, GWLP_USERDATA));
  { Win32's SetFocus on the Handle of a control drawn in another window (VCL code does it - the code editor's
    SetFocus, the grid's, the terminal's): this hidden window became the active one, the IDE's window losing its
    keys and shortcuts until a click. The keys go to the window drawing the control, the control focused in it }
  if (AMsg = WM_SETFOCUS) and Assigned(Control) and not IsWindowVisible(AWindow) then
  begin
    var Host := Vcl.Base.Controls.TControl(Control).WindowControl;
    if Assigned(Host) and (Host.Handle <> 0) and (Host.Handle <> AWindow) then
    begin
      Winapi.Windows.SetFocus(Host.Handle);
      if not RedirectingFocus and (Host.FocusedControl <> Vcl.Base.Controls.TControl(Control)) then
      begin
        RedirectingFocus := True;
        try
          Vcl.Base.Controls.TControl(Control).SetFocus;
        finally
          RedirectingFocus := False;
        end;
      end;
      Exit(0);
    end;
  end;
  if Assigned(Control) then
  begin
    Message.Msg := AMsg;
    Message.WParam := AWParam;
    Message.LParam := ALParam;
    Message.Result := 0;
    Control.WindowProc(Message);
    Result := Message.Result;
  end
  else
    Result := DefWindowProcW(AWindow, AMsg, AWParam, ALParam);
end;

{ ---- TCustomHintWindow ---- }

constructor TCustomHintWindow.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Color := clInfoBk;
  FBackColor := clInfoBk;
  Font.Color := clInfoText;
end;

procedure TCustomHintWindow.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.Style := WS_POPUP or WS_BORDER;
  Params.ExStyle := WS_EX_TOOLWINDOW or WS_EX_TOPMOST or WS_EX_NOACTIVATE;
end;

procedure TCustomHintWindow.Paint;
begin
end;

procedure TCustomHintWindow.ActivateHint(ARect: TRect; const AHint: string);
begin
  Caption := AHint;
  { inside a form first, at the place asked for (the monitor's edges are for a window of its own) }
  if ShowAsOverlay(ARect) then
    Exit;
  { on the monitor it starts on }
  var Monitor := MonitorFromPoint(ARect.TopLeft, MONITOR_DEFAULTTONEAREST);
  var Info := Default(TMonitorInfo);
  Info.cbSize := SizeOf(Info);
  if GetMonitorInfo(Monitor, @Info) then
  begin
    if ARect.Right > Info.rcWork.Right then
      ARect.Offset(Info.rcWork.Right - ARect.Right, 0);
    if ARect.Bottom > Info.rcWork.Bottom then
      ARect.Offset(0, Info.rcWork.Bottom - ARect.Bottom);
    if ARect.Left < Info.rcWork.Left then
      ARect.Offset(Info.rcWork.Left - ARect.Left, 0);
    if ARect.Top < Info.rcWork.Top then
      ARect.Offset(0, Info.rcWork.Top - ARect.Top);
  end;
  SetBounds(ARect.Left, ARect.Top, ARect.Width, ARect.Height);
  SetWindowPos(Handle, HWND_TOPMOST, ARect.Left, ARect.Top, ARect.Width, ARect.Height,
    SWP_NOACTIVATE or SWP_SHOWWINDOW);
  InvalidateRect(Handle, nil, False);
end;

function TCustomHintWindow.ShowAsOverlay(const ARect: TRect): Boolean;
begin
  Result := False;
  { its own window out of the way first: the form is looked for under the hint's place }
  if FUtilityWindow <> 0 then
    ShowWindow(FUtilityWindow, SW_HIDE);
  { the topmost platform form that holds it whole (not one under the mouse: an unattended run keeps its windows
    out of the mouse's reach) }
  var Form := Vcl.Base.Forms.FormAtRect(ARect);
  if not Assigned(Form) then
  begin
    if Assigned(FOverlayHost) then
      ReleaseHandle;
    Exit;
  end;
  var Origin := Point(0, 0);
  Winapi.Windows.ClientToScreen(Form.Handle, Origin);
  { a child window there (the IDE's designer) would cover it }
  if Vcl.Base.Forms.ChildWindowOver(Form, ARect) then
  begin
    if Assigned(FOverlayHost) then
      ReleaseHandle;
    Exit;
  end;
  if FOverlayHost <> Form then
  begin
    if Assigned(FOverlayHost) then
      FOverlayHost.RemoveOverlay(Self);
    FOverlayHost := Form;
    { the form may go first }
    Form.FreeNotification(Self);
    { the mouse goes through: the control under it keeps its hover }
    Form.AddOverlay(Self, False);
  end;
  var Scale := Form.Scale;
  Vcl.Base.Controls.TControl(Self).SetBounds((ARect.Left - Origin.X) / Scale, (ARect.Top - Origin.Y) / Scale,
    ARect.Width / Scale, ARect.Height / Scale);
  Invalidate;
  Result := True;
end;

function TCustomHintWindow.InOverlay: Boolean;
begin
  Result := Assigned(FOverlayHost);
end;

procedure TCustomHintWindow.OverlayHidden;
begin
end;

procedure TCustomHintWindow.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FOverlayHost) then
  begin
    FOverlayHost := nil;
    OverlayHidden;
  end;
end;

procedure TCustomHintWindow.ActivateHintData(ARect: TRect; const AHint: string; AData: TCustomData);
begin
  ActivateHint(ARect, AHint);
end;

function TCustomHintWindow.CalcHintRect(AMaxWidth: Integer; const AHint: string; AData: TCustomData): TRect;
begin
  Result := Rect(0, 0, AMaxWidth, 0);
  var DC := GetDC(0);
  var Previous := SelectObject(DC, GetStockObject(DEFAULT_GUI_FONT));
  try
    DrawTextW(DC, PWideChar(AHint), Length(AHint), Result, DT_CALCRECT or DT_LEFT or DT_WORDBREAK or DT_NOPREFIX);
  finally
    SelectObject(DC, Previous);
    ReleaseDC(0, DC);
  end;
  Inc(Result.Right, 6);
  Inc(Result.Bottom, 2);
end;

procedure TCustomHintWindow.ReleaseHandle;
begin
  if Assigned(FOverlayHost) then
  begin
    FOverlayHost.RemoveOverlay(Self);
    FOverlayHost := nil;
    OverlayHidden;
  end;
  if HandleAllocated then
  begin
    if FUtilityWindow <> 0 then
      ShowWindow(FUtilityWindow, SW_HIDE);
    DestroyWnd;
    DestroyHandle;
  end;
end;

function TCustomHintWindow.IsHintMsg(var Msg: TMsg): Boolean;
begin
  Result := ((Msg.message >= WM_KEYFIRST) and (Msg.message <= WM_KEYLAST)) or
    ((Msg.message = WM_ACTIVATE) and (Msg.wParam = WA_INACTIVE)) or
    ((Msg.message >= WM_MOUSEFIRST) and (Msg.message <= WM_MOUSELAST) and (Msg.message <> WM_MOUSEMOVE)) or
    (Msg.message = WM_NCMOUSEMOVE);
end;
{ ---- TCustomWinControl ---- }

type
  { Changed is protected }
  TDrawnCanvas = class(Vcl.Graphics.TCanvas);

{$DEFINE CONTROL_SURFACE_IMPL}
{$I Vcl.VclSurface.inc}
{$UNDEF CONTROL_SURFACE_IMPL}


constructor TCustomWinControl.Create(AOwner: TComponent);
begin
  { first: the platform's constructor already lays out (SetBounds) }
  SurfaceCreate;
  inherited Create(AOwner);
  FWindowProc := WndProc;
end;

destructor TCustomWinControl.Destroy;
begin
  { first: the action would tell a control that is gone of its changes }
  FreeAndNil(FActionLink);
  ControlStyle := ControlStyle - [csActionClient];
  if FWindowCreated then
    DestroyWnd;
  if FUtilityWindow <> 0 then
  begin
    SetWindowLongPtrW(FUtilityWindow, GWLP_USERDATA, 0);
    DestroyWindow(FUtilityWindow);
    FUtilityWindow := 0;
  end;
  { what is owned is freed after this and may ask for Handle: a window made then stayed behind with the address of a
    control that is gone, and the next message to it was an access violation }
  FWindowGone := True;
  SurfaceDestroy;
  inherited Destroy;
end;

function TCustomWinControl.GetHandle: HWND;
begin
  if (FUtilityWindow = 0) and not FWindowGone then
  begin
    if not UtilityClassRegistered then
    begin
      var WindowClass := Default(TWndClassExW);
      WindowClass.cbSize := SizeOf(WindowClass);
      WindowClass.lpfnWndProc := @UtilityWindowProc;
      WindowClass.hInstance := ProgramInstance;
      WindowClass.lpszClassName := UtilityWindowClass;
      RegisterClassExW(WindowClass);
      UtilityClassRegistered := True;
    end;
    { a control that asks for a popup (CreateParams: WS_POPUP - a hint, a
      drop-down) gets a top-level window of its own; the others a message-only
      one (SetTimer, PostMessage) }
    var Params: TCreateParams;
    CreateParams(Params);
    if Params.Style and WS_POPUP <> 0 then
      FUtilityWindow := CreateWindowExW(Params.ExStyle, UtilityWindowClass, nil, Params.Style and not WS_VISIBLE,
        Params.X, Params.Y, Params.Width, Params.Height, Params.WndParent, 0, ProgramInstance, nil)
    else
      FUtilityWindow := CreateWindowExW(0, UtilityWindowClass, nil, 0, 0, 0, 0, 0, HWND_MESSAGE, 0, ProgramInstance, nil);
    SetWindowLongPtrW(FUtilityWindow, GWLP_USERDATA, LONG_PTR(Self));
  end;
  Result := FUtilityWindow;
end;

{ VCL's "the control has its window": from its first paint (CreateWnd has run)
  on - the message window itself is made only when Handle is asked for, so a
  windowless control does not cost a USER object just for this test }
function TCustomWinControl.HandleAllocated: Boolean;
begin
  Result := FWindowCreated or (FUtilityWindow <> 0);
end;

procedure TCustomWinControl.HandleNeeded;
begin
  GetHandle;
end;

procedure TCustomWinControl.DestroyHandle;
begin
  DestroyWindowHandle;
  FWindowCreated := False;
end;

procedure TCustomWinControl.RecreateWnd;
begin
  if HandleAllocated then
  begin
    DestroyWnd;
    DestroyHandle;
    HandleNeeded;
  end;
  Invalidate;
end;

procedure TCustomWinControl.DestroyWindowHandle;
begin
  if FUtilityWindow <> 0 then
  begin
    SetWindowLongPtrW(FUtilityWindow, GWLP_USERDATA, 0);
    DestroyWindow(FUtilityWindow);
    FUtilityWindow := 0;
  end;
end;

procedure TCustomWinControl.EnsureWindowCreated;
begin
  if not FWindowCreated then
  begin
    FWindowCreated := True;
    CreateWnd;
    var Params: TCreateParams;
    CreateParams(Params);
    CreateWindowHandle(Params);
    LayoutChildren;
    { VCL: a new window gets WM_SIZE, and the control's Resize with it (the
      grid and the tree measure their rows there); Resize sends the WM_SIZE }
    Resize;
  end;
end;

procedure TCustomWinControl.WndProc(var Message: TMessage);
begin
  Dispatch(Message);
end;

function TCustomWinControl.StandsFor: TCommonControlKind;
begin
  Result := cckNone;
end;

{ AMsg as one of a Win32 control's own messages: the beginning of its name; '' for any other }
function ControlMessagePrefix(AControl: TCustomWinControl; AMsg: Cardinal): string;
const
  { the last are CB_GETCOMBOBOXINFO and LB_GETLISTBOXINFO }
  CB_LAST = $0164;
  LB_LAST = $01B2;
  { LVM_FIRST, TVM_FIRST and TCM_FIRST (CommCtrl.h), 256 numbers for each }
  FIRST_MESSAGES: array[TCommonControlKind] of Cardinal = (0, $1000, $1100, $1300);
  PREFIXES: array[TCommonControlKind] of string = ('', 'LVM_', 'TVM_', 'TCM_');
begin
  Result := '';
  if (AMsg >= CB_GETEDITSEL) and (AMsg <= CB_LAST) then
    Exit('CB_');
  if (AMsg >= LB_ADDSTRING) and (AMsg <= LB_LAST) then
    Exit('LB_');

  var Kind := AControl.StandsFor;
  if (Kind <> cckNone) and (AMsg >= FIRST_MESSAGES[Kind]) and (AMsg <= FIRST_MESSAGES[Kind] + $FF) then
    Result := PREFIXES[Kind];
end;

{ A message of a Win32 control's nobody answered: ported code goes on with a 0 it takes for an answer. For the developer,
  not the person at the screen: a line in the log and one a debugger sees, once for a class and a message. }
procedure TellUnanswered(AControl: TCustomWinControl; AMsg: Cardinal);
begin
  { UnansweredTold is gone: the program is ending }
  if UnansweredTold = nil then
    Exit;
  var Prefix := ControlMessagePrefix(AControl, AMsg);
  if Prefix = '' then
    Exit;

  { Perform may come from any thread }
  TMonitor.Enter(UnansweredTold);
  try
    var Key := AControl.ClassName + ' ' + IntToStr(AMsg);
    if UnansweredTold.IndexOf(Key) >= 0 then
      Exit;
    UnansweredTold.Add(Key);
  finally
    TMonitor.Exit(UnansweredTold);
  end;

  var Line := Format('%s "%s" does not answer the Win32 message %s... $%.4x: use the control''s properties and methods',
    [AControl.ClassName, AControl.Name, Prefix, AMsg]);
  TLog.Instance.Warn(Line, 'Controls');
  OutputDebugStringW(PWideChar(UnicodeString(Line)));
end;

procedure TCustomWinControl.DefaultHandler(var Message);
begin
  { no handler of the control's took it (ImeMessage asks) }
  FDefaultReached := True;
  TellUnanswered(Self, TMessage(Message).Msg);
  with TMessage(Message) do
    if (FUtilityWindow <> 0) and (Msg < CM_BASE) then
      Result := DefWindowProcW(FUtilityWindow, Msg, WParam, LParam);
end;

procedure TCustomWinControl.CaptionChanged;
begin
end;

procedure TCustomWinControl.SetCaption(const AValue: TCaption);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    CaptionChanged;
    Perform(CM_TEXTCHANGED, 0, 0);
    Invalidate;
  end;
end;

{ through the helper (Vcl.Base.Controls.TControl typed): its integer geometry }
procedure TCustomWinControl.CreateParams(var Params: TCreateParams);
begin
  Params := Default(TCreateParams);
end;

procedure TCustomWinControl.CreateWnd;
begin
end;

procedure TCustomWinControl.DestroyWnd;
begin
end;

procedure TCustomWinControl.CreateWindowHandle(const Params: TCreateParams);
begin
end;

function TCustomWinControl.GetControlsAlignment: TAlignment;
begin
  Result := taLeftJustify;
end;

function TCustomWinControl.GetPalette: HPALETTE;
begin
  Result := 0;
end;

procedure TCustomWinControl.ConstrainedResize(var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer);
begin
  if Assigned(OnConstrainedResize) then
    OnConstrainedResize(Self, MinWidth, MinHeight, MaxWidth, MaxHeight);
end;

function TCustomWinControl.CanResize(var NewWidth, NewHeight: Integer): Boolean;
begin
  Result := True;
  if Assigned(OnCanResize) then
    OnCanResize(Self, NewWidth, NewHeight, Result);
end;

procedure TCustomWinControl.HoldToLimits(var AWidth, AHeight: Integer);
begin
  var MinWidth := Constraints.MinWidth;
  var MinHeight := Constraints.MinHeight;
  var MaxWidth := Constraints.MaxWidth;
  var MaxHeight := Constraints.MaxHeight;
  ConstrainedResize(MinWidth, MinHeight, MaxWidth, MaxHeight);
  var AllowedWidth := AWidth;
  var AllowedHeight := AHeight;
  if (MaxWidth > 0) and (AllowedWidth > MaxWidth) then
    AllowedWidth := MaxWidth;
  if (MinWidth > 0) and (AllowedWidth < MinWidth) then
    AllowedWidth := MinWidth;
  if (MaxHeight > 0) and (AllowedHeight > MaxHeight) then
    AllowedHeight := MaxHeight;
  if (MinHeight > 0) and (AllowedHeight < MinHeight) then
    AllowedHeight := MinHeight;
  AWidth := AllowedWidth;
  AHeight := AllowedHeight;
end;

procedure TCustomWinControl.SizeAsked(var AWidth, AHeight: Single);
begin
  inherited;
  { a constructor sets a size before its fields exist }
  if not Assigned(Constraints) or (csDestroying in ComponentState) then
    Exit;

  var AskedWidth: Integer := Round(AWidth);
  var AskedHeight: Integer := Round(AHeight);
  var NewWidth := AskedWidth;
  var NewHeight := AskedHeight;
  HoldToLimits(NewWidth, NewHeight);
  if not CanResize(NewWidth, NewHeight) then
  begin
    AWidth := inherited Width;
    AHeight := inherited Height;
    Exit;
  end;
  if NewWidth <> AskedWidth then
    AWidth := NewWidth;
  if NewHeight <> AskedHeight then
    AHeight := NewHeight;
end;

procedure TCustomWinControl.BoundsChanged(AMoved, AResized: Boolean);
begin
  inherited BoundsChanged(AMoved, AResized);
  { new Constraints, and what an override of SetBounds made of the size }
  if not AResized or not Assigned(Constraints) or (csDestroying in ComponentState) then
    Exit;
  var AllowedWidth := Width;
  var AllowedHeight := Height;
  HoldToLimits(AllowedWidth, AllowedHeight);
  if (AllowedWidth <> Width) or (AllowedHeight <> Height) then
    SetBounds(Left, Top, AllowedWidth, AllowedHeight);
end;

{ ---- TControlCanvas ---- }

destructor TControlCanvas.Destroy;
begin
  FreeHandle;
  inherited Destroy;
end;

procedure TControlCanvas.SetControl(AValue: Vcl.Base.Controls.TControl);
begin
  if FControl <> AValue then
  begin
    FreeHandle;
    FControl := AValue;
  end;
end;

procedure TControlCanvas.CreateHandle;
begin
  var Shared: TControlGround := nil;
  if FControl is TCustomWinControl then
    Shared := TCustomWinControl(FControl).CanvasGround
  else if Assigned(FControl) and Assigned(FormCanvasGround) then
    Shared := FormCanvasGround(FControl);
  if Assigned(Shared) then
  begin
    Shared.Join(Self);
    Exit;
  end;
  if FOwnHandle = 0 then
    FOwnHandle := CreateCompatibleDC(0);
  Handle := FOwnHandle;
end;

procedure TControlCanvas.FreeHandle;
begin
  { a control that went before the canvas has let go of it }
  if Assigned(Ground) then
    TControlGround(Ground).Leave(Self);
  if FOwnHandle = 0 then
    Exit;
  LoseContext;
  if HandleAllocated and (DeviceContext = FOwnHandle) then
    Handle := 0;
  DeleteDC(FOwnHandle);
  FOwnHandle := 0;
end;

procedure TCustomWinControl.RequestAlign;
begin
  if Parent <> nil then
    Parent.Realign;
end;

procedure TCustomWinControl.AdjustSize;
begin
  RequestAlign;
end;


{ nil: no Canvas yet }
function GroundOfControl(AControl: Vcl.Base.Controls.TControl): TControlGround;
begin
  Result := if AControl is TCustomWinControl then TCustomWinControl(AControl).FCanvasGround else nil;
end;

initialization
  { a form may have crHourGlass; it is written with the number, so there is no function for the name of a value }
  RegisterIntegerConsts(TypeInfo(TCursor), IdentToCursor, nil);
  ControlCanvasGround := GroundOfControl;
  Mouse := TMouse.Create;
  UnansweredTold := TStringList.Create;
  UnansweredTold.Sorted := True;

finalization
  FreeAndNil(Mouse);
  FreeAndNil(UnansweredTold);
  FreeAndNil(ActionClients);
  FreeAndNil(ScratchMargins);
  FreeAndNil(ScratchBrush);
  FreeAndNil(ScratchPadding);
  FreeAndNil(ScratchConstraints);
  FreeAndNil(ScratchFont);

end.
