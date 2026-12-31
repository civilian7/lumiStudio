unit Vcl.WinForms;

{ The VCL's form layer on the platform's Vcl.Base.Forms: what the units - written
  for the VCL - use from Delphi's Vcl.Forms. Vcl.Forms (the themed TCustomForm,
  TForm) sits on it and re-exports it, so code uses Vcl.Forms as in Delphi; this
  unit is the layer under it. See Vcl.WinControls.

  - TCustomWinForm: the platform's TForm with the VCL form's members SC's forms
    override and set (CreateNew, InitializeNewForm, CreateParams, CreateWnd,
    message handlers through WndProc / Dispatch, Position, KeyPreview,
    OnCloseQuery ...); TWinForm is TCustomWinForm; GetParentForm;
  - the VCL's form enumerations (modal results, border styles, positions,
    window states, form styles, close actions);
  - Mouse (cursor position), Screen (monitors, the override cursor, the
    forms, fonts) and TMonitor;
  - Application is the platform's; what SC also asks of it (CancelHint,
    HandleMessage) is a helper. }

interface

uses
  Winapi.Windows, Winapi.Messages, SysUtils, Classes, Types,
  Win32.Graphics.Direct2D.Common, Win32.Graphics.Direct2D, Win32.Graphics.Dxgi.Common, Vcl.Base.Graphics, Vcl.Base.Controls,
  { after Vcl.Base.Graphics: TColor is Delphi's }
  System.UITypes, Vcl.Graphics, Vcl.CanvasWalk, Vcl.CanvasFrame, Vcl.ActnList,
  Win32.Foundation, Vcl.WinControls, export Vcl.Base.Forms;

type
  TModalResult = System.UITypes.TModalResult;
  { TFormBorderStyle and TFormStyle are the platform's (Vcl.Base.Forms) }
  TBorderStyle = bsNone..bsSingle;
  TPosition = (poDesigned, poDefault, poDefaultPosOnly, poDefaultSizeOnly, poScreenCenter,
    poDesktopCenter, poMainFormCenter, poOwnerFormCenter);
  { Delphi's: how Tile lays the MDI children out - tbHorizontal one above the other, tbVertical side by side }
  TTileMode = (tbHorizontal, tbVertical);
  TWindowState = System.UITypes.TWindowState;
const
  wsNormal = System.UITypes.wsNormal;
  wsMinimized = System.UITypes.wsMinimized;
  wsMaximized = System.UITypes.wsMaximized;
  wsFullScreen = System.UITypes.wsFullScreen;
type
  TCloseAction = System.UITypes.TCloseAction;
const
  caNone = System.UITypes.caNone;
  caHide = System.UITypes.caHide;
  caFree = System.UITypes.caFree;
  caMinimize = System.UITypes.caMinimize;
type
  TBorderIcon = System.UITypes.TBorderIcon;
  TBorderIcons = System.UITypes.TBorderIcons;
const
  biSystemMenu = System.UITypes.biSystemMenu;
  biMinimize = System.UITypes.biMinimize;
  biMaximize = System.UITypes.biMaximize;
  biHelp = System.UITypes.biHelp;
type
  TPopupMode = (pmNone, pmAuto, pmExplicit);
  { Delphi declares it in Vcl.WinForms; the adapter's is in Vcl.WinControls }
  TScrollBarKind = Vcl.WinControls.TScrollBarKind;
  TDefaultMonitor = (dmDesktop, dmPrimary, dmMainForm, dmActiveForm);
  TScalingFlag = (sfLeft, sfTop, sfWidth, sfHeight, sfFont, sfDesignSize);
  TScalingFlags = set of TScalingFlag;
  TFormStateFlag = (fsCreating, fsVisible, fsShowing, fsModal, fsCreatedMDIChild, fsActivated);
  TFormState = set of TFormStateFlag;
  TCloseQueryEvent = Vcl.Base.Forms.TCloseQueryEvent;
  TCloseEvent = procedure(Sender: TObject; var Action: TCloseAction) of object;
  { Delphi's: the key message as a TWMKey (the platform's gives key and shift) }
  TShortCutEvent = procedure(var Msg: TWMKey; var Handled: Boolean) of object;
  { Delphi's Application.OnShowHint: change the text, the place or the width of a hint about to show, or
    refuse it }
  TShowHintEvent = procedure(var HintStr: string; var CanShow: Boolean; var HintInfo: THintInfo) of object;
  { Delphi's Application.OnHelp: help is asked for - Command a HELP_ command (HELP_CONTEXT), Data its argument
    (the context number). The result: help was shown. CallHelp is Delphi's "and then the help system": the platform
    has no help file viewer, so nothing follows it }
  THelpEventData = NativeInt;
  THelpEvent = function(Command: Word; Data: THelpEventData; var CallHelp: Boolean): Boolean of object;

  TCustomWinForm = class(Vcl.Base.Forms.TForm)
  private
    { WindowProc set to another's method (a hook); nil: the form's own }
    FWindowProc: TWndMethod;
    { a message-only window for a form shown inside another (no Handle): SetTimer, PostMessage }
    FMessageWindow: HWND;
    { destroyed, and that window with it: no other is made }
    FMessageWindowGone: Boolean;
    FPosition: TPosition;
    FKeyPreview: Boolean;
    FWindowState: TWindowState;
    FBorderIcons: TBorderIcons;
    FPopupMode: TPopupMode;
    FPopupParent: TCustomWinForm;
    FWindowCreating: Boolean;
    FDefaultResult: LRESULT;
    FDefaultHandled: Boolean;
    FOnHide: TNotifyEvent;
    { it became active before OnShow: OnActivate comes after it }
    FActivatedEarly: Boolean;
    FOnActivate: TNotifyEvent;
    FOnDeactivate: TNotifyEvent;
    FOnDestroy: TNotifyEvent;
    FIcon: TIcon;
    FDefaultMonitor: TDefaultMonitor;
    FScalingFlags: TScalingFlags;
    FPopupChildren: TList;
    { Release asked for and not yet done }
    FReleasePending: Boolean;
    FHelpFile: string;
    FAutoScroll: Boolean;
    FScaled: Boolean;
    FOnVclClose: TCloseEvent;
    FOnShortCut: TShortCutEvent;
    FAlphaBlend: Boolean;
    FAlphaBlendValue: Byte;
    procedure SetAlphaBlend(AValue: Boolean);
    procedure SetAlphaBlendValue(AValue: Byte);
    { the window's layered style, opacity and color key, as AlphaBlend, AlphaBlendValue, TransparentColor and
      TransparentColorValue say (a window that exists) }
    procedure ApplyAlphaBlend;
  private
    FTransparentColor: Boolean;
    FTransparentColorValue: TColor;
    procedure SetTransparentColor(AValue: Boolean);
    procedure SetTransparentColorValue(AValue: TColor);
    { neither blended nor with a color key any more }
    procedure RemoveLayer;
    function GetPixelsPerInch: Integer;
    procedure SetPixelsPerInch(AValue: Integer);
  private
    function GetLeftI: Integer;
    procedure SetLeftI(AValue: Integer);
    function GetTopI: Integer;
    procedure SetTopI(AValue: Integer);
    procedure SetPopupParent(AValue: TCustomWinForm);
    procedure SetIcon(AValue: TIcon);
    procedure IconChanged(Sender: TObject);
    procedure PlaceOnShow;
    { Perform(WM_NEXTDLGCTL, 0, 0): the focus to the next field, as Tab moves it; a first 1: to the one before; a last 1:
      the first is the handle of the control to go to }
    procedure WMNextDlgCtl(var Message: TMessage); message WM_NEXTDLGCTL;
    { where DefaultMonitor says to open; 0: as it comes }
    function MonitorToOpenOn: HMONITOR;
    procedure MoveToMonitor(AMonitor: HMONITOR);
    { what WindowProc is before anyone sets it: the message handled, by Windows too when nothing else does }
    procedure OwnWindowProc(var Message: TMessage);
    { the form's part of a window message }
    function HandleWindowMessage(AMsg: Cardinal; AWParam: Win32.Foundation.WPARAM; ALParam: Win32.Foundation.LPARAM;
      out AHandled: Boolean): Win32.Foundation.LRESULT;
  protected
    function GetWindowProc: TWndMethod; override;
    procedure SetWindowProc(AValue: TWndMethod); override;
    { the theme's text color stays the theme's }
    function FontSettled: Boolean; override;
    { The form's background. Set, it goes over the style sheet and the form's Style, and stays when the theme changes; a
      system color (clBtnFace, clWindow) is the theme's. clDefault (clNone too) gives it back to the style sheet. Read,
      it is what was set, or the color the form is painted with }
    property Color;
    { CM_TEXTCHANGED, as the VCL sends it }
    procedure CaptionChanged; override;
    { ---- the platform's form, in VCL's terms ---- }
    procedure CreateWindowParams(var AParams: TWindowParams); override;
    procedure HandleCreated; override;
    function WndProc(AMsg: Cardinal; AWParam: Win32.Foundation.WPARAM; ALParam: Win32.Foundation.LPARAM;
      out AHandled: Boolean): Win32.Foundation.LRESULT; overload; override;
    procedure DoShow; override;
    procedure ShowInactive; override;
    procedure ShowEnded; override;
    procedure DoHide; override;
    { WndProc has asked (CloseQuery), before OnClose }
    function CloseMessageAllowed: Boolean; override;

    { the base fires OnConstrainedResize and OnCanResize }
    procedure ConstrainedResize(var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer); override;
    function CanResize(var NewWidth, NewHeight: Integer): Boolean; override;

    { ---- VCL's virtual methods the platform's forms override ---- }
    procedure InitializeNewForm; virtual;
    procedure SetAutoScroll(AValue: Boolean); virtual;
    { what both constructors do after the platform's own }
    procedure PrepareNewForm;
    { virtual: a form in a frame inside another window (an MDI child) has that frame's state }
    function GetWindowState: TWindowState; virtual;
    procedure SetWindowState(AValue: TWindowState); virtual;
    procedure SetBorderIcons(AValue: TBorderIcons); virtual;
    procedure CreateParams(var Params: TCreateParams); virtual;
    { the window exists: the base makes sure of it (Handle) }
    procedure CreateWnd; virtual;
    procedure WndProc(var Message: TMessage); overload; virtual;
    { a message no handler took: the platform's form, then Windows }
    procedure DefaultHandler(var Message); override;
    procedure Activate; virtual;
    procedure Deactivate; virtual;
    { VCL: the form is closing - OnClose decides what happens (Action) }
    procedure DoClose(var Action: TCloseAction); virtual;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { Delphi's: the actions of the controls showing on the form updated, whenever the application is idle (the form's
      window visible and enabled). Tool bars and menus update theirs themselves }
    procedure UpdateActions; virtual;
  published
    { whole units, as in Delphi, and published: the inspector and the form file see them, a descendant can republish them
      (property Width;) }
    { the distance from the parent's left edge }
    property Left: Integer read GetLeftI write SetLeftI;
    property Top: Integer read GetTopI write SetTopI;
    property Width: Integer read GetWidthI write SetWidthI;
    property Height: Integer read GetHeightI write SetHeightI;
  public
    function OwnBackground(out AColor: Vcl.Styles.TStyleColor): Boolean; override;
    { the window SetTimer and PostMessage take: Handle, or for a form shown inside another (ShowInside, no window
      of its own) a message-only one, its messages to this form's WndProc }
    function MessageHandle: HWND;
    function EdgeWidth: Integer; override;
    function EdgeSpace: TRectF; override;
    { whether the form may close: OnCloseQuery's answer. The event is the platform form's: with one of its own here, a
      handler a .form file names went to the other one, and a dialog's buttons and Esc did not ask it (2026-12-24) }
    function CloseQuery: Boolean; virtual;
    function ModalCloseQuery: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    { a form without a form file (Delphi: without a .dfm) }
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); virtual;
    destructor Destroy; override;
    function ShowModal: Integer; override;
    function DialogKey(AKey: Word): Boolean; override;
    function IsKeyForm: Boolean; override;
    procedure FormKey(AStage: TKeyStage; var AKey: Word; AShift: TShiftState; APreview: Boolean); override;
    function LooksAtEscape: Boolean; override;
    { FinishEdit of the focused control and of those around it, up to this form: what is being typed is the value then,
      though the focus stays. A default button asks for it before its OnClick; a Save on a toolbar or a shortcut may ask
      too. False: something typed is not a value - do nothing with the form yet }
    function FinishFocusedEdit: Boolean;
    { What is in the focused field was just saved: Esc goes back to this and not to what was there before
      (TControl.KeepEdit) }
    procedure KeepFocusedEdit;
    procedure Release;
    { what Release queued }
    procedure ReleaseNow;
    property Position: TPosition read FPosition write FPosition default poDefaultPosOnly;
    { Delphi's: OnKeyDown, OnKeyPress and OnKeyUp of the form before those of the control focused in it, a key they
      make 0 (#0) not coming to it. Tab, and Enter and Esc a default or cancel button or KeyEntry takes, are no keys of
      either. A form inside another sees them after the outer one; an MDI child and a dialog are forms of their own.
      With no control focused the form gets the keys whatever this says }
    { the entry of the window's messages, as Delphi's: a hook set here sees each before the form, and calls the one it
      replaced for those it does not keep }
    property WindowProc: TWndMethod read GetWindowProc write SetWindowProc;
    { True: the form gets the key events before the focused control }
    property KeyPreview: Boolean read FKeyPreview write FKeyPreview default False;
    { a shown window's own state, changed by its user too; before it is shown, how it will be }
    property WindowState: TWindowState read GetWindowState write SetWindowState default wsNormal;
    property BorderIcons: TBorderIcons read FBorderIcons write SetBorderIcons default [biSystemMenu, biMinimize, biMaximize];
    { Delphi's: the whole window drawn see-through, AlphaBlendValue of 255 its opacity (a layered window). Kept until
      the window exists, so a form file may set them; a form shown inside another (no window of its own) is not blended }
    property AlphaBlend: Boolean read FAlphaBlend write SetAlphaBlend default False;
    { how opaque the window is with AlphaBlend: 0 to 255 }
    property AlphaBlendValue: Byte read FAlphaBlendValue write SetAlphaBlendValue default 255;
    { Delphi's: what the form paints in TransparentColorValue is not there - what is behind the window shows, and gets
      the mouse. Only that very color: the edges of a curve or of text are blended with it and stay as a fringe. Not
      for a form shown inside another }
    property TransparentColor: Boolean read FTransparentColor write SetTransparentColor default False;
    { the color that is not drawn with TransparentColor }
    property TransparentColorValue: TColor read FTransparentColorValue write SetTransparentColorValue default clBlack;
    { Controls measure in 96ths of an inch whatever the monitor (it is scaled when it is drawn): always 96. A value
      written changes nothing, as in Delphi once the form is made }
    property PixelsPerInch: Integer read GetPixelsPerInch write SetPixelsPerInch stored False;
    property PopupMode: TPopupMode read FPopupMode write FPopupMode default pmNone;
    property PopupParent: TCustomWinForm read FPopupParent write SetPopupParent;
    { the window's own icon (empty: the application's) }
    property Icon: TIcon read FIcon write SetIcon;
    { The monitor the form opens on, in the middle of it (poScreenCenter) or where Windows put it on the other: the
      active form's, the main form's, the primary one, or as it comes (dmDesktop). Nothing is moved that has a place of
      its own - Left and Top, a remembered place - or that Position puts over another form }
    property DefaultMonitor: TDefaultMonitor read FDefaultMonitor write FDefaultMonitor default dmActiveForm;
    { Delphi's OnClose: Action caHide (the default) hides it, caFree frees it,
      caMinimize minimizes it, caNone keeps it open }
    property OnClose: TCloseEvent read FOnVclClose write FOnVclClose;
    { a key down in the form, before the focused control sees it (Delphi's): Handled takes it }
    property OnShortCut: TShortCutEvent read FOnShortCut write FOnShortCut;
    { the focused control; setting it focuses that control }
    function GetActiveControl: Vcl.Base.Controls.TControl;
    procedure SetActiveControl(AValue: Vcl.Base.Controls.TControl);
    property ActiveControl: Vcl.Base.Controls.TControl read GetActiveControl write SetActiveControl;
    { Delphi's: when Control, or a control in it, has the form's focus the form has no focused control afterwards.
      Removing says that the control is going away: that is no different here }
    procedure DefocusControl(Control: Vcl.Base.Controls.TControl; Removing: Boolean);
    { the form's window is the active one (an MDI child: the active child) }
    function Active: Boolean; virtual;
    { apply CreateParams again: the window's styles and owner (VCL makes a new window) }
    procedure RecreateWnd;
    { focus the first control in tab order }
    procedure SelectFirst;
    { VCL's DPI scaling: controls live in DIPs and the target scales, so these
      are kept as data and ScaleBy does nothing }
    procedure ScaleBy(M, D: Integer);
    { the forms whose PopupParent this one is (VCL keeps them to restack) }
    function PopupChildren: TList;
    { the help file of this form's help contexts (data) }
    property HelpFile: string read FHelpFile write FHelpFile;
    { VCL: the window is about to go (the form is freed) }
    procedure DestroyWnd; virtual;
    { what the form is doing now: shown, modal, active }
    function FormState: TFormState;
    property ScalingFlags: TScalingFlags read FScalingFlags write FScalingFlags;
    property Scaled: Boolean read FScaled write FScaled default True;
    { the form scrolls what does not fit in it: Vcl.Forms' forms do, the others keep the value }
    property AutoScroll: Boolean read FAutoScroll write SetAutoScroll default False;
    property OnHide: TNotifyEvent read FOnHide write FOnHide;
    property OnActivate: TNotifyEvent read FOnActivate write FOnActivate;
    property OnDeactivate: TNotifyEvent read FOnDeactivate write FOnDeactivate;
    property OnDestroy: TNotifyEvent read FOnDestroy write FOnDestroy;
  end;
  TWinForm = class(TCustomWinForm);

  { Delphi's frame: a reusable group of controls placed on forms or made in code; its class's .form file, if there
    is one, is applied in its constructor (what follows inherited in a constructor of the application's finds the
    controls) }
  TCustomFrame = class(TCustomWinControl)
  protected
    { what a frame class of the library sets up, before the form file is read }
    procedure InitializeNewFrame; virtual;
    { what Color was set to; a class with a color of its own from the start (Vcl.Frame) says False for that one }
    function ColorGoesOverStyle: Boolean; override;
    function PaintsColor: Boolean; virtual;
    procedure Paint(ACanvas: Vcl.Base.Graphics.TCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    { the color set, else what shows through the frame }
    function ColorForChildren: System.UITypes.TColor; override;
  end;
  TWinFrame = class(TCustomFrame)
  published
    { what holds the frame may show it: a shell's tab }
    property Caption;
    property Padding;
  end;
  TCustomFrameClass = class of TCustomFrame;
  TCustomWinFormClass = class of TCustomWinForm;
  TWinFormClass = class of TWinForm;

const
  mrNone = 0;
  mrOk = IDOK;
  mrCancel = IDCANCEL;
  mrAbort = IDABORT;
  mrRetry = IDRETRY;
  mrIgnore = IDIGNORE;
  mrYes = IDYES;
  mrNo = IDNO;
  mrClose = IDCLOSE;
  mrHelp = IDHELP;
  mrTryAgain = 10;  { IDTRYAGAIN }
  mrContinue = 11;  { IDCONTINUE }
  mrAll = mrContinue + 1;
  mrNoToAll = mrAll + 1;
  mrYesToAll = mrNoToAll + 1;

type
  { a display (Delphi's Vcl.Forms.TMonitor) }
  TMonitor = class
  private
    FHandle: HMONITOR;
    function GetInfo: TMonitorInfo;
    function GetBoundsRect: TRect;
    function GetWorkareaRect: TRect;
    function GetPrimary: Boolean;
    function GetPixelsPerInch: Integer;
    function GetLeft: Integer;
    function GetTop: Integer;
    function GetWidth: Integer;
    function GetHeight: Integer;
    function GetMonitorNum: Integer;
  public
    constructor Create(AHandle: HMONITOR);
    { its number in Screen.Monitors (Delphi) }
    property MonitorNum: Integer read GetMonitorNum;
    property Handle: HMONITOR read FHandle;
    property BoundsRect: TRect read GetBoundsRect;
    property WorkareaRect: TRect read GetWorkareaRect;
    property Primary: Boolean read GetPrimary;
    property PixelsPerInch: Integer read GetPixelsPerInch;
    property Left: Integer read GetLeft;
    property Top: Integer read GetTop;
    property Width: Integer read GetWidth;
    property Height: Integer read GetHeight;
  end;

  TMonitorDefaultTo = (mdNearest, mdNull, mdPrimary);

  { the fonts Windows has for its own parts }
  TScreenFontKind = (sfnMenu, sfnHint, sfnIcon, sfnMessage, sfnCaption);

  TScreen = class
  private
    FSystemFonts: array[TScreenFontKind] of TFont;
    FMonitors: TList;
    FCursor: TCursor;
    FFonts: TStringList;
    FCursors: array of record Cursor: TCursor; Handle: HCURSOR; end;
    FOnActiveFormChange: TNotifyEvent;
    { the form it was told for; compared only }
    FFormToldActive: Pointer;
    function GetSystemFont(AIndex: Integer): TFont;
    procedure ReadSystemFont(AKind: TScreenFontKind);
    { Windows' settings changed: the fonts that were asked for are read again, the same objects }
    procedure ReadSystemFonts;
    function GetCursorHandle(ACursor: TCursor): HCURSOR;
    procedure SetCursorHandle(ACursor: TCursor; AHandle: HCURSOR);
    function GetMonitor(AIndex: Integer): TMonitor;
    function GetMonitorCount: Integer;
    function GetPrimaryMonitor: TMonitor;
    function MonitorFor(AHandle: HMONITOR): TMonitor;
    procedure SetCursor(AValue: TCursor);
    function GetFonts: TStrings;
    function GetWidth: Integer;
    function GetHeight: Integer;
    function GetWorkAreaRect: TRect;
    function GetDesktopRect: TRect;
    function GetFormCount: Integer;
    function GetForm(AIndex: Integer): TCustomWinForm;
    function GetActiveForm: TCustomWinForm;
    function GetActiveControl: Vcl.Base.Controls.TControl;
  public
    constructor Create;
    destructor Destroy; override;
    function MonitorFromPoint(const APoint: TPoint; ADefault: TMonitorDefaultTo = mdNearest): TMonitor;
    function MonitorFromRect(const ARect: TRect; ADefault: TMonitorDefaultTo = mdNearest): TMonitor;
    function MonitorFromWindow(AWindow: HWND; ADefault: TMonitorDefaultTo = mdNearest): TMonitor;
    { controls measure in DIPs: 96, whatever the monitor (the target scales) }
    function PixelsPerInch: Integer;
    { Delphi's: another form of the application became the active one, after its OnActivate; so does an MDI child in its
      main form, and the main form when the last child is gone. Not when the application itself comes back }
    property OnActiveFormChange: TNotifyEvent read FOnActiveFormChange write FOnActiveFormChange;
    { AForm is the active one now: OnActiveFormChange, if it was not told for it }
    procedure ActiveFormChanged(AForm: TCustomWinForm);
    property Cursor: TCursor read FCursor write SetCursor;
    { the shape of a cursor value: the system's, or one an application registered }
    property Cursors[ACursor: TCursor]: HCURSOR read GetCursorHandle write SetCursorHandle;
    property Monitors[AIndex: Integer]: TMonitor read GetMonitor;
    property MonitorCount: Integer read GetMonitorCount;
    property PrimaryMonitor: TMonitor read GetPrimaryMonitor;
    property Fonts: TStrings read GetFonts;
    { Windows' fonts for menus, tooltips and the status bar, the names of icons, message boxes and captions, as large
      as they are at 96 to the inch: controls measure so, the monitor's scale comes when they are drawn. They follow
      Windows' settings. To read, or Assign from: what is written to one of them changes nothing Windows or a
      control draws }
    property MenuFont: TFont index Ord(sfnMenu) read GetSystemFont;
    property HintFont: TFont index Ord(sfnHint) read GetSystemFont;
    property IconFont: TFont index Ord(sfnIcon) read GetSystemFont;
    property MessageFont: TFont index Ord(sfnMessage) read GetSystemFont;
    property CaptionFont: TFont index Ord(sfnCaption) read GetSystemFont;
    property Width: Integer read GetWidth;
    property Height: Integer read GetHeight;
    property WorkAreaRect: TRect read GetWorkAreaRect;
    function WorkAreaLeft: Integer;
    function WorkAreaTop: Integer;
    function WorkAreaWidth: Integer;
    function WorkAreaHeight: Integer;
    property DesktopRect: TRect read GetDesktopRect;
    { Delphi's: the virtual screen (all monitors) }
    function DesktopLeft: Integer;
    function DesktopTop: Integer;
    function DesktopWidth: Integer;
    function DesktopHeight: Integer;
    { the application's forms (those Application owns), every one of them whatever its class: what the platform's
      own code asks. Delphi's names below give the same here; in a unit that uses Vcl.Forms they are Delphi's
      (Vcl.Forms.TScreenHelper: Forms and ActiveForm a TForm, CustomForms and ActiveCustomForm a TCustomForm) }
    property WinFormCount: Integer read GetFormCount;
    property WinForms[AIndex: Integer]: TCustomWinForm read GetForm;
    { the form whose window is active }
    property ActiveWinForm: TCustomWinForm read GetActiveForm;
    property FormCount: Integer read GetFormCount;
    property Forms[AIndex: Integer]: TCustomWinForm read GetForm;
    property CustomFormCount: Integer read GetFormCount;
    property CustomForms[AIndex: Integer]: TCustomWinForm read GetForm;
    { the form whose window is active, and its focused control }
    property ActiveForm: TCustomWinForm read GetActiveForm;
    property ActiveCustomForm: TCustomWinForm read GetActiveForm;
    property ActiveControl: Vcl.Base.Controls.TControl read GetActiveControl;
    { the application's data modules (TDataModule components Application owns) }
    function DataModuleCount: Integer;
    function GetDataModule(AIndex: Integer): TDataModule;
    property DataModules[AIndex: Integer]: TDataModule read GetDataModule;
  end;



  { The control helper, for a unit that uses this one and not Vcl.WinControls: a form's Controls, ClientToScreen, Repaint.
    For TControl and not for TForm: a helper comes before the members of its own class, and a form's own are to win. }
  TFormControlHelper = class helper(TControlHelper) for Vcl.Base.Controls.TControl
  end;

  { Delphi's form translucency (a layered window) }
  { Left, Top and Handle are the control helper's: TForm's own of these names (Single; 0 for a form shown inside another)
    would come before it }
  TFormHelper = class helper for Vcl.Base.Forms.TForm
  private
    function GetLeftI: Integer;
    procedure SetLeftI(AValue: Integer);
    function GetTopI: Integer;
    procedure SetTopI(AValue: Integer);
    function GetAlphaBlend: Boolean;
    procedure SetAlphaBlend(AValue: Boolean);
    function GetAlphaBlendValue: Byte;
    procedure SetAlphaBlendValue(AValue: Byte);
  public
    function Handle: HWND;
    property Left: Integer read GetLeftI write SetLeftI;
    property Top: Integer read GetTopI write SetTopI;
    property AlphaBlend: Boolean read GetAlphaBlend write SetAlphaBlend;
    property AlphaBlendValue: Byte read GetAlphaBlendValue write SetAlphaBlendValue;
  end;
  TApplicationHelper = class helper for Vcl.Base.Forms.TApplication
  private
    function GetVclShortCut: TShortCutEvent;
    procedure SetVclShortCut(AValue: TShortCutEvent);
    function GetIcon: TIcon;
    procedure SetIcon(AValue: TIcon);
    function GetHint: string;
    procedure SetHint(const AValue: string);
    function GetOnHint: TNotifyEvent;
    procedure SetOnHint(AValue: TNotifyEvent);
    function GetOnShowHint: TShowHintEvent;
    procedure SetOnShowHint(AValue: TShowHintEvent);
    function GetHintPause: Integer;
    procedure SetHintPause(AValue: Integer);
    function GetHintHidePause: Integer;
    procedure SetHintHidePause(AValue: Integer);
    function GetMainFormOnTaskBar: Boolean;
    procedure SetMainFormOnTaskBar(AValue: Boolean);
    function GetOnHelp: THelpEvent;
    procedure SetOnHelp(AValue: THelpEvent);
    function GetHelpFile: string;
    procedure SetHelpFile(const AValue: string);
    function GetHintColor: TColor;
    procedure SetHintColor(AValue: TColor);
    function GetShowHint: Boolean;
    procedure SetShowHint(AValue: Boolean);
    function GetBiDiMode: TBiDiMode;
    procedure SetBiDiMode(AValue: TBiDiMode);
  public
    { the main form as a VCL-shaped form (nil when it is a plain platform form) }
    function MainForm: TWinForm;
    { VCL: show the exception being handled (Sender: where it was caught; an
      Exception passed itself is shown) }
    procedure HandleException(Sender: TObject);
    { the VCL's hidden application window: none on the platform (0) }
    function Handle: HWND;
    { the application's icon: the executable's main icon unless set }
    property Icon: TIcon read GetIcon write SetIcon;
    { the hint of what the mouse is over (status bars listen: OnHint) }
    property Hint: string read GetHint write SetHint;
    property OnHint: TNotifyEvent read GetOnHint write SetOnHint;
    { the back of the hints; clInfoBk (the default): the theme's. The text is black or white, what is read on it }
    property HintColor: TColor read GetHintColor write SetHintColor;
    { False: no control's hint shows in the whole application. True by default }
    property ShowHint: Boolean read GetShowHint write SetShowHint;
    { data: controls are laid out from left to right whatever it says }
    property BiDiMode: TBiDiMode read GetBiDiMode write SetBiDiMode;
    { the window of the main form in front of the other programs', or the dialog or popup open over it (Windows may only
      flash its button in the task bar when another program is being used) }
    procedure BringToFront;
    { before the hover hint shows (ActivateHint): HintStr, CanShow, and HintInfo's HintPos, HintMaxWidth and HintColor
      are followed }
    property OnShowHint: TShowHintEvent read GetOnShowHint write SetOnShowHint;
    { milliseconds: before a hint shows / how long it stays }
    property HintPause: Integer read GetHintPause write SetHintPause;
    property HintHidePause: Integer read GetHintHidePause write SetHintHidePause;
    { the platform's main form is always the taskbar's window }
    property MainFormOnTaskBar: Boolean read GetMainFormOnTaskBar write SetMainFormOnTaskBar;
    { show the hint of the control under ACursorPos now / hide the hint showing }
    procedure ActivateHint(const ACursorPos: TPoint);
    { the text a hover at a screen point would show ('' none) }
    function HintAt(const ACursorPos: TPoint): string;
    procedure HideHint;
    procedure Minimize;
    procedure Restore;
    procedure NormalizeTopMosts;
    procedure UpdateVisible;
    function MessageBox(Text, Caption: PChar; Flags: Longint = MB_OK): Integer;
    { Delphi's OnShortCut, over the platform's }
    property OnShortCut: TShortCutEvent read GetVclShortCut write SetVclShortCut;
    { hints: none showing yet (the platform has no hint window) }
    procedure CancelHint;
    { Delphi's: show the help of a context number. OnHelp is asked (HELP_CONTEXT, the number) and its answer is the
      result; without a handler False - the platform opens no help file of its own (.hlp and .chm viewers are not
      part of it; its help is Vcl.Help's, by control) }
    function HelpContext(Context: THelpContext): Boolean;
    property OnHelp: THelpEvent read GetOnHelp write SetOnHelp;
    { the application's help file (data: OnHelp's handler reads it) }
    property HelpFile: string read GetHelpFile write SetHelpFile;
  end;

{ the form a control sits on, or nil }
{ the mouse key flags of a message (MK_SHIFT ...) and the Alt key as a shift state }
function KeysToShiftState(AKeys: Word): TShiftState;
{ the shift state of a key message: Shift and Ctrl now, Alt from its lParam }
function KeyDataToShiftState(AKeyData: NativeInt): TShiftState;
{ the shift state in a GetKeyboardState array }
function KeyboardStateToShiftState(const AKeyboardState: TKeyboardState): TShiftState; overload;
{ the shift state now }
function KeyboardStateToShiftState: TShiftState; overload;
function GetParentForm(AControl: Vcl.Base.Controls.TControl; ATopForm: Boolean = True): TCustomWinForm;
function ValidParentForm(AControl: Vcl.Base.Controls.TControl; ATopForm: Boolean = True): TCustomWinForm;

var
  Screen: TScreen;

{ the platform's (Vcl.Base.Forms): a form keeps its active look while a popup of the program's is open }
procedure RegisterPopupOpenQuery(AQuery: Vcl.Base.Forms.TPopupOpenQuery);

{ an action's update raised, and it worked: a failure is told once, and again when it says something else or the update
  has worked in between. ASource (an action, or an item with an OnUpdate) is compared only, never read }
procedure UpdateFailed(ASource: Pointer; E: Exception);
procedure UpdateWorked(ASource: Pointer);

{ AControl is on AForm (or is AForm) and nothing up to it is hidden; a form shown inside another answers for itself }
function IsShownOn(AControl: Vcl.Base.Controls.TControl; AForm: TCustomWinForm): Boolean;

var
  { the actions of items that are no controls (a ribbon's, a status bar's): Vcl.ItemAction. AForm may be gone after it }
  ItemActionsHook: procedure(AForm: TCustomWinForm) = nil;

implementation

uses
  Math, System.Lang, Vcl.Styles,
  Vcl.ActionList, Winapi.Imm,
  Win32.UI.WindowsAndMessaging,
  { the tooltip window (themed, simple HTML) registers itself as HintWindowClass: a unit of a package starts only
    when something uses it }
  Vcl.HintWindow,
  Vcl.Ime,
  Vcl.FormFile,
  { SC's theme follows the platform's style sheets (linked with every SC form program) }
  Vcl.Themes;

procedure RegisterPopupOpenQuery(AQuery: Vcl.Base.Forms.TPopupOpenQuery);
begin
  Vcl.Base.Forms.RegisterPopupOpenQuery(AQuery);
end;

{ ---- TCustomFrame ---- }

function TCustomFrame.ColorGoesOverStyle: Boolean;
begin
  Result := True;
end;

constructor TCustomFrame.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  InitializeNewFrame;
  LoadRegisteredForm(Self);
end;

procedure TCustomFrame.InitializeNewFrame;
begin
end;

function TCustomFrame.PaintsColor: Boolean;
begin
  Result := False;
end;

procedure TCustomFrame.Paint(ACanvas: Vcl.Base.Graphics.TCanvas);
begin
  if PaintsColor and not OwnStyleHasBackground then
    ACanvas.FillRect(0, 0, Width, Height, StyleColorOfColor(Color));
  inherited Paint(ACanvas);
end;

function TCustomFrame.ColorForChildren: System.UITypes.TColor;
begin
  if PaintsColor then
    Result := ThemedColor(Color)
  else if Assigned(Parent) then
    Result := Parent.ColorForChildren
  else
    Result := inherited ColorForChildren;
end;

{ ---- TCustomWinForm ---- }

{ its own (in a designer's area the typed place, not where it is drawn) }
function TCustomWinForm.GetLeftI: Integer;
begin
  Result := Round(GetFormLeft);
end;

procedure TCustomWinForm.SetLeftI(AValue: Integer);
begin
  SetFormLeft(AValue);
end;

function TCustomWinForm.GetTopI: Integer;
begin
  Result := Round(GetFormTop);
end;

procedure TCustomWinForm.SetTopI(AValue: Integer);
begin
  SetFormTop(AValue);
end;

function TCustomWinForm.FontSettled: Boolean;
begin
  { the theme's text color stays the theme's: it is not a color the program chose, and is not saved }
  Result := IsFontOwn and (FGivenFontColor <> clNone) and (FFont.Color = FGivenFontColor);
  if Result then
    GiveFontColor(clWindowText);
end;

function TCustomWinForm.OwnBackground(out AColor: Vcl.Styles.TStyleColor): Boolean;
begin
  { its own Style goes over Color, the style sheets do not }
  Result := (FColorSet or (FFollowsColor and Assigned(Parent))) and not OwnStyleHasBackground;
  if Result then
    AColor := StyleColorOfColor(FColor)
  else
    AColor := Default(Vcl.Styles.TStyleColor);
end;

procedure TCustomWinForm.CaptionChanged;
begin
  inherited;
  Perform(CM_TEXTCHANGED, 0, 0);
end;

constructor TCustomWinForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  PrepareNewForm;
  ReadFormFile;
end;

var
  { every TCustomWinForm there is, under UILock }
  LiveForms: TList;

procedure TCustomWinForm.PrepareNewForm;
begin
  UILock;
  try
    if not Assigned(LiveForms) then
      LiveForms := TList.Create;
    LiveForms.Add(Self);
  finally
    UIUnlock;
  end;
  FDefaultMonitor := dmActiveForm;
  FScaled := True;
  FPosition := poDefaultPosOnly;
  FBorderIcons := [biSystemMenu, biMinimize, biMaximize];
  FAlphaBlendValue := 255;
  FTransparentColorValue := clBlack;
  FIcon := TIcon.Create;
  FIcon.OnChange := IconChanged;
  InitializeNewForm;
end;

constructor TCustomWinForm.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  { not through the virtual Create, as in Delphi: a form whose Create calls inherited CreateNew came back here for ever }
  inherited Create(AOwner);
  PrepareNewForm;
  SkipFormFile;
end;

const
  FormMessageWindowClass = 'SC.FormMessageWindow';

var
  FormMessageClassRegistered: Boolean;

function FormMessageWindowProc(AWindow: HWND; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
var
  Message: TMessage;
begin
  var Form := TCustomWinForm(GetWindowLongPtrW(AWindow, GWLP_USERDATA));
  if Assigned(Form) then
  begin
    Message := Default(TMessage);
    Message.Msg := AMsg;
    Message.WParam := AWParam;
    Message.LParam := ALParam;
    Form.WndProc(Message);
    Result := Message.Result;
  end
  else
    Result := DefWindowProcW(AWindow, AMsg, AWParam, ALParam);
end;

function TCustomWinForm.MessageHandle: HWND;
begin
  { 주의: <c>Handle</c> 이 아니라 <c>FHandle</c> 이다 — 이 유닛에서 <c>Handle</c> 은 Vcl.WinControls 의 도우미라,
    창 안에 뜬 폼(제 창 없음)에는 주인 창의 핸들을 돌려준다. 그러면 그 폼에 보낸 메시지가 주인 창으로 간다. }
  if FHandle <> 0 then
    Exit(FHandle);
  if (FMessageWindow = 0) and not FMessageWindowGone then
  begin
    if not FormMessageClassRegistered then
    begin
      var WindowClass := Default(TWndClassExW);
      WindowClass.cbSize := SizeOf(WindowClass);
      WindowClass.lpfnWndProc := @FormMessageWindowProc;
      WindowClass.hInstance := ProgramInstance;
      WindowClass.lpszClassName := FormMessageWindowClass;
      RegisterClassExW(WindowClass);
      FormMessageClassRegistered := True;
    end;
    FMessageWindow := CreateWindowExW(0, FormMessageWindowClass, nil, 0, 0, 0, 0, 0, HWND_MESSAGE, 0, ProgramInstance, nil);
    SetWindowLongPtrW(FMessageWindow, GWLP_USERDATA, LONG_PTR(Self));
  end;
  Result := FMessageWindow;
end;

destructor TCustomWinForm.Destroy;
begin
  UILock;
  try
    if Assigned(LiveForms) then
      LiveForms.Remove(Self);
  finally
    UIUnlock;
  end;
  if Assigned(Screen) and (Screen.FFormToldActive = Pointer(Self)) then
    Screen.FFormToldActive := nil;
  if FReleasePending then
  begin
    FReleasePending := False;
    TThread.RemoveQueuedEvents(ReleaseNow);
  end;
  if Assigned(FOnDestroy) then
    FOnDestroy(Self);
  if Handle <> 0 then
    DestroyWnd;
  { after the handlers: they may still ask for it }
  if FMessageWindow <> 0 then
  begin
    SetWindowLongPtrW(FMessageWindow, GWLP_USERDATA, 0);
    DestroyWindow(FMessageWindow);
    FMessageWindow := 0;
  end;
  FMessageWindowGone := True;
  { while the window is there }
  LetGo;
  inherited Destroy;
  FIcon.Free;
  FPopupChildren.Free;
end;

procedure TCustomWinForm.SetIcon(AValue: TIcon);
begin
  FIcon.Assign(AValue);
  IconChanged(FIcon);
end;

procedure TCustomWinForm.IconChanged(Sender: TObject);
begin
  if Handle <> 0 then
  begin
    SendMessageW(Handle, WM_SETICON, ICON_BIG, LPARAM(FIcon.Handle));
    SendMessageW(Handle, WM_SETICON, ICON_SMALL, LPARAM(FIcon.Handle));
  end;
end;

function TCustomWinForm.GetActiveControl: Vcl.Base.Controls.TControl;
begin
  Result := FocusedControl;
  { 주의: 창 안에 뜬 폼(제 창 없음)의 포커스는 그 폼을 그리는 창이 적어 둔다(TControl.SetFocus) — 그쪽의 포커스가
    이 폼 안이면 그것이 이 폼의 ActiveControl 이다. 아니면 늘 nil 이라, 입력칸에 건 첫 포커스를 대화상자가
    「아직 없다」며 첫 단추로 옮겼다(TDialog.WMStartUp 의 SelectFirst). }
  if (FHandle <> 0) or Assigned(Result) then
    Exit;
  var Window := WindowControl;
  if not Assigned(Window) or (Window = Self) then
    Exit;
  var Inside: Vcl.Base.Controls.TControl := Window.FocusedControl;
  while Assigned(Inside) and (Inside <> Self) do
    Inside := Inside.Parent;
  if Assigned(Inside) then
    Result := Window.FocusedControl;
end;

procedure TCustomWinForm.SetActiveControl(AValue: Vcl.Base.Controls.TControl);
begin
  if Assigned(AValue) then
  begin
    AValue.SetFocus;
    Exit;
  end;

  { 델파이의 ActiveControl := nil — 폼에 포커스 가진 컨트롤이 없는 상태. 뜨기 전에 주면 첫 탭 정지 칸으로
    가지 않고, 뜬 뒤에 주면 지금 포커스를 거둔다. 단축키는 그대로 듣고 Tab 은 첫 칸으로 간다. }
  NoFirstFocus := True;

  var LWindow := WindowControl;
  if Assigned(LWindow) and Assigned(GetActiveControl) then
  begin
    LWindow.ClearFocus;
  end;
end;

procedure TCustomWinForm.DefocusControl(Control: Vcl.Base.Controls.TControl; Removing: Boolean);
begin
  if not Assigned(Control) then
    Exit;
  var Inside := GetActiveControl;
  while Assigned(Inside) and (Inside <> Control) and (Inside <> Self) do
    Inside := Inside.Parent;
  if Inside = Control then
    SetActiveControl(nil);
end;

function TCustomWinForm.Active: Boolean;
begin
  Result := (Handle <> 0) and (GetActiveWindow = Handle);
end;

procedure TCustomWinForm.RecreateWnd;
var
  Params: TWindowParams;
begin
  if Handle = 0 then
    Exit;
  Params := Default(TWindowParams);
  CreateWindowParams(Params);
  var Visible := IsWindowVisible(Handle);
  SetWindowLongPtrW(Handle, GWL_STYLE, NativeInt(Params.Style or (if Visible then WS_VISIBLE else 0)));
  SetWindowLongPtrW(Handle, GWL_EXSTYLE, NativeInt(Params.ExStyle));
  SetWindowLongPtrW(Handle, GWLP_HWNDPARENT, NativeInt(Params.Owner));
  SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
end;

function TCustomWinForm.FormState: TFormState;
begin
  Result := [];
  if (Handle <> 0) and IsWindowVisible(Handle) then
    Result := Result + [fsVisible, fsShowing];
  if Modal then
    Include(Result, fsModal);
  if Active then
    Include(Result, fsActivated);
end;

function TCustomWinForm.PopupChildren: TList;
begin
  if not Assigned(FPopupChildren) then
    FPopupChildren := TList.Create;
  Result := FPopupChildren;
end;

procedure TCustomWinForm.DestroyWnd;
begin
end;

procedure TCustomWinForm.ScaleBy(M, D: Integer);
begin
end;

procedure TCustomWinForm.SelectFirst;
begin
  var First := FindNextControl(nil, True, True, False);
  if Assigned(First) then
    First.SetFocus;
end;

procedure TCustomWinForm.InitializeNewForm;
begin
end;

procedure TCustomWinForm.SetAutoScroll(AValue: Boolean);
begin
  FAutoScroll := AValue;
end;

procedure TCustomWinForm.SetPopupParent(AValue: TCustomWinForm);
begin
  { a borrowed form: let go when it is freed (a dialog kept and shown again used its freed parent) }
  if Assigned(FPopupParent) and (FPopupParent <> AValue) then
    FPopupParent.RemoveFreeNotification(Self);
  FPopupParent := AValue;
  if Assigned(AValue) then
    AValue.FreeNotification(Self);
  if Assigned(AValue) then
    FPopupMode := pmExplicit;
end;

{ VCL's CreateParams over the platform's window parameters }
procedure TCustomWinForm.CreateWindowParams(var AParams: TWindowParams);
var
  Params: TCreateParams;
begin
  inherited CreateWindowParams(AParams);
  if biSystemMenu in FBorderIcons then
    AParams.Style := AParams.Style or WS_SYSMENU
  else
    AParams.Style := AParams.Style and not (WS_SYSMENU or WS_MINIMIZEBOX or WS_MAXIMIZEBOX);
  if not (biMinimize in FBorderIcons) then
    AParams.Style := AParams.Style and not WS_MINIMIZEBOX;
  if not (biMaximize in FBorderIcons) then
    AParams.Style := AParams.Style and not WS_MAXIMIZEBOX;
  if (FPopupMode = pmExplicit) and Assigned(FPopupParent) then
    AParams.Owner := FPopupParent.Handle
  else if FPopupMode = pmAuto then
  begin
    AParams.Owner := DialogOwnerWindow;
    if HWND(AParams.Owner) = Handle then
      AParams.Owner := 0;
  end;
  Params := Default(TCreateParams);
  Params.Style := AParams.Style;
  Params.ExStyle := AParams.ExStyle;
  Params.WndParent := AParams.Owner;
  Params.Width := Round(Width);
  Params.Height := Round(Height);
  CreateParams(Params);
  AParams.Style := Params.Style;
  AParams.ExStyle := Params.ExStyle;
  AParams.Owner := Params.WndParent;
end;

procedure TCustomWinForm.CreateParams(var Params: TCreateParams);
begin
end;

procedure TCustomWinForm.SetAlphaBlend(AValue: Boolean);
begin
  if FAlphaBlend <> AValue then
  begin
    FAlphaBlend := AValue;
    if AValue or FTransparentColor then
      ApplyAlphaBlend
    else
      RemoveLayer;
  end;
end;

procedure TCustomWinForm.RemoveLayer;
begin
  if (Handle <> 0) and not (csDesigning in ComponentState) then
    SetWindowLongW(Handle, GWL_EXSTYLE, GetWindowLongW(Handle, GWL_EXSTYLE) and not WS_EX_LAYERED);
end;

procedure TCustomWinForm.SetTransparentColor(AValue: Boolean);
begin
  if FTransparentColor <> AValue then
  begin
    FTransparentColor := AValue;
    if AValue or FAlphaBlend then
      ApplyAlphaBlend
    else
      RemoveLayer;
    Invalidate;
  end;
end;

procedure TCustomWinForm.SetTransparentColorValue(AValue: TColor);
begin
  if FTransparentColorValue <> AValue then
  begin
    FTransparentColorValue := AValue;
    if FTransparentColor then
    begin
      ApplyAlphaBlend;
      Invalidate;
    end;
  end;
end;

function TCustomWinForm.GetPixelsPerInch: Integer;
begin
  Result := USER_DEFAULT_SCREEN_DPI;
end;

procedure TCustomWinForm.SetPixelsPerInch(AValue: Integer);
begin
end;

procedure TCustomWinForm.SetAlphaBlendValue(AValue: Byte);
begin
  if FAlphaBlendValue <> AValue then
  begin
    FAlphaBlendValue := AValue;
    ApplyAlphaBlend;
  end;
end;

procedure TCustomWinForm.ApplyAlphaBlend;
begin
  { not blended: the window is left as it is (it may be layered for another reason) }
  if not (FAlphaBlend or FTransparentColor) or (Handle = 0) or (csDesigning in ComponentState) then
    Exit;
  var ExStyle := GetWindowLongW(Handle, GWL_EXSTYLE);
  if ExStyle and WS_EX_LAYERED = 0 then
    SetWindowLongW(Handle, GWL_EXSTYLE, ExStyle or WS_EX_LAYERED);
  { the key as the form paints it: a system color is the theme's }
  SetLayeredWindowAttributes(Handle, ColorToRGB(ThemedColor(FTransparentColorValue)),
    if FAlphaBlend then FAlphaBlendValue else 255,
    (if FAlphaBlend then LWA_ALPHA else 0) or (if FTransparentColor then LWA_COLORKEY else 0));
end;

procedure TCustomWinForm.HandleCreated;
begin
  inherited HandleCreated;
  ApplyAlphaBlend;
  if not FWindowCreating then
  begin
    FWindowCreating := True;
    try
      CreateWnd;
    finally
      FWindowCreating := False;
    end;
  end;
end;

procedure TCustomWinForm.CreateWnd;
begin
  if Handle = 0 then
    HandleNeeded;
end;

function TCustomWinForm.EdgeWidth: Integer;
begin
  Result := BorderWidth;
end;

function TCustomWinForm.EdgeSpace: TRectF;
begin
  Result := inherited EdgeSpace;
  if Assigned(FPadding) then
    Result := TRectF.Create(Result.Left + FPadding.Left, Result.Top + FPadding.Top, Result.Right + FPadding.Right,
      Result.Bottom + FPadding.Bottom);
end;

procedure TCustomWinForm.ConstrainedResize(var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer);
begin
  inherited;
  if Assigned(OnConstrainedResize) then
    OnConstrainedResize(Self, MinWidth, MinHeight, MaxWidth, MaxHeight);
end;

function TCustomWinForm.CanResize(var NewWidth, NewHeight: Integer): Boolean;
begin
  Result := inherited CanResize(NewWidth, NewHeight);
  if Result and Assigned(OnCanResize) then
    OnCanResize(Self, NewWidth, NewHeight, Result);
end;

procedure TCustomWinForm.SetBorderIcons(AValue: TBorderIcons);
begin
  if FBorderIcons = AValue then
    Exit;
  FBorderIcons := AValue;
  { designed it is kept: the design window has a frame of its own, or none }
  if (Handle = 0) or (csDesigning in ComponentState) or (EmbeddedIn <> 0) then
    Exit;

  { the window's own buttons only: its other bits say too that it is maximized, or shown }
  const Buttons = NativeInt(WS_SYSMENU or WS_MINIMIZEBOX or WS_MAXIMIZEBOX);
  var Params := Default(TWindowParams);
  CreateWindowParams(Params);
  var Style := GetWindowLongPtrW(Handle, GWL_STYLE);
  SetWindowLongPtrW(Handle, GWL_STYLE, (Style and not Buttons) or (NativeInt(Params.Style) and Buttons));
  SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
end;

function TCustomWinForm.MonitorToOpenOn: HMONITOR;
begin
  Result := 0;
  var Form: Vcl.Base.Forms.TForm := nil;
  case FDefaultMonitor of
    dmDesktop: Exit;
    dmPrimary: Exit(Screen.PrimaryMonitor.Handle);
    dmMainForm: Form := Vcl.Base.Forms.TForm(PlatformMainForm);
    dmActiveForm: Form := Screen.ActiveCustomForm;
  end;
  if Assigned(Form) and (Form <> Self) and Form.HandleAllocated and IsWindowVisible(Form.Handle) then
    Result := Screen.MonitorFromWindow(Form.Handle).Handle;
end;

{ to the same place on AMonitor as it has on its own; all of it on the work area when it fits }
procedure TCustomWinForm.MoveToMonitor(AMonitor: HMONITOR);
begin
  { twice: on a monitor of another scale the window changes its size as it comes there }
  for var I := 1 to 2 do
  begin
    var Current := Screen.MonitorFromWindow(Handle);
    if (I = 1) and (Current.Handle = AMonitor) then
      Exit;
    var From := Current.WorkareaRect;
    var Area := Screen.MonitorFor(AMonitor).WorkareaRect;
    var Place: TRect;
    GetWindowRect(Handle, Place);
    var NewLeft := Area.Left + Place.Left - From.Left;
    var NewTop := Area.Top + Place.Top - From.Top;
    if StartPosition = spScreenCenter then
    begin
      NewLeft := Area.Left + (Area.Width - Place.Width) div 2;
      NewTop := Area.Top + (Area.Height - Place.Height) div 2;
    end;
    SetWindowPos(Handle, 0, Max(Area.Left, Min(NewLeft, Area.Right - Place.Width)),
      Max(Area.Top, Min(NewTop, Area.Bottom - Place.Height)), 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
end;

{ where Position puts the form before it shows (screen pixels) }
procedure TCustomWinForm.PlaceOnShow;
var
  WindowRect, Area: TRect;
begin
  if (FHandle <> 0) and not IsWindowVisible(FHandle) and PlacedByWindows and not (FPosition in [poScreenCenter,
    poDesktopCenter, poMainFormCenter, poOwnerFormCenter]) then
  begin
    var OpenOn := MonitorToOpenOn;
    if OpenOn <> 0 then
      MoveToMonitor(OpenOn);
    Exit;
  end;
  if (Handle = 0) or IsWindowVisible(Handle) or not (FPosition in [poScreenCenter, poDesktopCenter,
    poMainFormCenter, poOwnerFormCenter]) then
    Exit;
  { with the height it will show with }
  SettleLayouts;
  var Reference: HWND := 0;
  case FPosition of
    poMainFormCenter:
      if Assigned(PlatformMainForm) and (PlatformMainForm <> Self) then
        Reference := Vcl.Base.Forms.TForm(PlatformMainForm).Handle;
    poOwnerFormCenter:
      if Owner is Vcl.Base.Forms.TForm then
        Reference := Vcl.Base.Forms.TForm(Owner).Handle
      else
        Reference := GetWindow(Handle, GW_OWNER);
  end;
  if Reference <> 0 then
    GetWindowRect(Reference, Area)
  else if FPosition = poDesktopCenter then
    Area := Screen.DesktopRect
  else
  begin
    var OpenOn := MonitorToOpenOn;
    if OpenOn = 0 then
      OpenOn := Screen.MonitorFromWindow(Handle).Handle;
    Area := Screen.MonitorFor(OpenOn).WorkareaRect;
  end;
  { twice: coming to a monitor of another scale the window changes its size }
  for var I := 1 to 2 do
  begin
    GetWindowRect(Handle, WindowRect);
    SetWindowPos(Handle, 0, Area.Left + (Area.Width - WindowRect.Width) div 2,
      Area.Top + (Area.Height - WindowRect.Height) div 2, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
end;

{ first where Position and DefaultMonitor say: a move made in WM_SHOWWINDOW, inside the SetWindowPos that shows it, is
  undone by that call }
procedure TCustomWinForm.ShowInactive;
begin
  PlaceOnShow;
  inherited ShowInactive;
end;

procedure TCustomWinForm.ShowEnded;
begin
  var WasActivated := FActivatedEarly;
  FActivatedEarly := False;
  if WasActivated then
    Activate;
  inherited ShowEnded;
end;

procedure TCustomWinForm.DoShow;
begin
  inherited DoShow;
  { FHandle, not Handle: for a form shown inside another, Handle is its host's - that window was maximized }
  { while designed the state is only a value: the form on the design surface stays as it is }
  if (FHandle <> 0) and not (csDesigning in ComponentState) then
    case FWindowState of
      wsMaximized: ShowWindow(FHandle, SW_MAXIMIZE);
      wsMinimized: ShowWindow(FHandle, if ShowActivated then SW_MINIMIZE else SW_SHOWMINNOACTIVE);
    end;
end;

{ FHandle, not Handle: a form shown inside another has no window of its own, and Handle is its host's }
function TCustomWinForm.GetWindowState: TWindowState;
begin
  if (FHandle = 0) or (csDesigning in ComponentState) or not IsWindowVisible(FHandle) then
    Exit(FWindowState);
  Result := if IsIconic(FHandle) then wsMinimized else if IsZoomed(FHandle) then wsMaximized else wsNormal;
end;

procedure TCustomWinForm.SetWindowState(AValue: TWindowState);
begin
  FWindowState := AValue;
  if (FHandle = 0) or (csDesigning in ComponentState) or not IsWindowVisible(FHandle) or (GetWindowState = AValue) then
    Exit;
  case AValue of
    wsNormal: ShowWindow(FHandle, SW_RESTORE);
    wsMinimized: ShowWindow(FHandle, SW_MINIMIZE);
    wsMaximized: ShowWindow(FHandle, SW_MAXIMIZE);
  end;
end;

procedure TCustomWinForm.DoHide;
begin
  { hidden maximized, shown again maximized }
  if (FHandle <> 0) and not (csDesigning in ComponentState) then
    FWindowState := if IsZoomed(FHandle) then wsMaximized else wsNormal;
  inherited DoHide;
  if Assigned(FOnHide) then
    FOnHide(Self);
end;

procedure TCustomWinForm.Activate;
begin
  if Assigned(FOnActivate) then
    FOnActivate(Self);
end;

procedure TCustomWinForm.Deactivate;
begin
  if Assigned(FOnDeactivate) then
    FOnDeactivate(Self);
end;

procedure TCustomWinForm.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FPopupMenu) then
    FPopupMenu := nil;
  if (Operation = opRemove) and (AComponent = FPopupParent) then
    FPopupParent := nil;
end;

procedure TCustomWinForm.DoClose(var Action: TCloseAction);
begin
  if Assigned(FOnVclClose) then
    FOnVclClose(Self, Action);
end;

function TCustomWinForm.CloseQuery: Boolean;
begin
  Result := CloseAllowed;
end;

function TCustomWinForm.CloseMessageAllowed: Boolean;
begin
  Result := True;
end;

{ a modal form a button ends closes too: OnClose is asked, as by its x }
function TCustomWinForm.ModalCloseQuery: Boolean;
begin
  Result := CloseQuery;
  if not Result then
    Exit;
  var Action := caHide;
  DoClose(Action);
  Result := Action <> caNone;
  if Action = caFree then
    Release;
end;

function TCustomWinForm.ShowModal: Integer;
begin
  { a small dialog inside the active window: no window of its own to make or place }
  if Assigned(ModalHost) then
    Exit(inherited ShowModal);
  { the bar first: the place is worked out from the size with it }
  EnsureDialogTitleBar;
  HandleNeeded;
  PlaceOnShow;
  Result := inherited ShowModal;
end;

function TCustomWinForm.DialogKey(AKey: Word): Boolean;

  { VCL's CM_DIALOGKEY to every visible control under AControl: the default button takes Enter, the cancel
    button Esc (SC's buttons answer it) }
  function Broadcast(AControl: Vcl.Base.Controls.TControl): Boolean;
  begin
    Result := False;
    for var Index := 0 to AControl.ChildCount - 1 do
    begin
      var Child := AControl.Children[Index];
      if not Child.Visible then
        Continue;
      if (Child.Perform(CM_DIALOGKEY, AKey, 0) <> 0) or Broadcast(Child) then
        Exit(True);
    end;
  end;

begin
  { the form first (SC's dialogs answer Esc themselves), then the focused control (a focused button takes Enter
    before the default one - VCL makes only the focused button active), then every control under it, then the
    platform's (Esc ends a modal form) }
  var Window := WindowControl;
  var Focused := if Assigned(Window) then Window.FocusedControl else nil;
  if Assigned(Focused) and (GetParentForm(Focused) <> Self) then
    Focused := nil;
  Result := (Perform(CM_DIALOGKEY, AKey, 0) <> 0) or (Assigned(Focused) and (Focused.Perform(CM_DIALOGKEY, AKey, 0) <> 0)) or
    Broadcast(Self) or inherited DialogKey(AKey);
end;

procedure TCustomWinForm.WMNextDlgCtl(var Message: TMessage);
begin
  Message.Result := 0;
  if LOWORD(Message.LParam) <> 0 then
  begin
    var Named := FindControl(HWND(Message.WParam));
    if Assigned(Named) and Named.CanFocus then
      Named.SetFocus;
  end
  else
  begin
    { as with Tab: a field whose text is no value for it (12-5 as a number) is not left }
    var Leaving := GetActiveControl;
    if not Assigned(Leaving) or Leaving.LeaveByKey then
      SelectNext(GetActiveControl, Message.WParam = 0, True);
  end;
end;

function TCustomWinForm.IsKeyForm: Boolean;
begin
  Result := True;
end;

procedure TCustomWinForm.FormKey(AStage: TKeyStage; var AKey: Word; AShift: TShiftState; APreview: Boolean);
begin
  if (APreview and not FKeyPreview) or (csDesigning in ComponentState) then
    Exit;
  case AStage of
    ksDown:
      KeyDown(AKey, AShift);
    ksUp:
      KeyUp(AKey, AShift);
    ksPress:
      begin
        var Character := Char(AKey);
        KeyPress(Character);
        AKey := Ord(Character);
      end;
  end;
end;

function TCustomWinForm.LooksAtEscape: Boolean;
begin
  Result := FKeyPreview;
end;

function TCustomWinForm.FinishFocusedEdit: Boolean;
begin
  var Around := GetActiveControl;
  while Assigned(Around) and (Around <> Self) do
  begin
    { a change it tells of may take the control away }
    var Next := Around.Parent;
    if not Around.FinishEdit then
      Exit(False);
    Around := Next;
  end;
  Result := True;
end;

procedure TCustomWinForm.KeepFocusedEdit;
begin
  var Around := GetActiveControl;
  while Assigned(Around) and (Around <> Self) do
  begin
    Around.KeepEdit;
    Around := Around.Parent;
  end;
end;

{ free after the messages being handled now (Delphi's Release) }
{ Once however often it is asked for, and not at all when the form is freed first: Close twice with caFree, or
  "try ShowModal finally Free" with caFree, freed the form a second time from the queue (in Delphi the message goes
  with the window). }
procedure TCustomWinForm.Release;
begin
  if FReleasePending or (csDestroying in ComponentState) then
    Exit;
  FReleasePending := True;
  TThread.ForceQueue(nil, ReleaseNow);
end;

procedure TCustomWinForm.ReleaseNow;
begin
  Free;
end;

function TCustomWinForm.GetWindowProc: TWndMethod;
begin
  Result := if Assigned(FWindowProc) then FWindowProc else OwnWindowProc;
end;

procedure TCustomWinForm.SetWindowProc(AValue: TWndMethod);
begin
  FWindowProc := AValue;
end;

procedure TCustomWinForm.OwnWindowProc(var Message: TMessage);
begin
  var Handled := False;
  Message.Result := HandleWindowMessage(Message.Msg, Message.WParam, Message.LParam, Handled);
  if not Handled and (Handle <> 0) then
    Message.Result := DefWindowProcW(Handle, Message.Msg, Message.WParam, Message.LParam);
end;

function TCustomWinForm.WndProc(AMsg: Cardinal; AWParam: Win32.Foundation.WPARAM; ALParam: Win32.Foundation.LPARAM;
  out AHandled: Boolean): Win32.Foundation.LRESULT;
begin
  { while CreateWindowEx runs the form has no Handle yet: the platform's form
    (and DefWindowProc with the real window) takes those messages }
  if Handle = 0 then
    Exit(inherited WndProc(AMsg, AWParam, ALParam, AHandled));
  if not Assigned(FWindowProc) then
    Exit(HandleWindowMessage(AMsg, AWParam, ALParam, AHandled));
  { a hook sees every message before the form does, and passes on what it does not keep }
  var Message := Default(TMessage);
  Message.Msg := AMsg;
  Message.WParam := AWParam;
  Message.LParam := ALParam;
  FWindowProc(Message);
  AHandled := True;
  Result := Message.Result;
end;

{ every window message goes through VCL's WndProc (SC's handlers, by
  Dispatch); what reaches DefaultHandler goes on to the platform's form }
function TCustomWinForm.HandleWindowMessage(AMsg: Cardinal; AWParam: Win32.Foundation.WPARAM; ALParam: Win32.Foundation.LPARAM;
  out AHandled: Boolean): Win32.Foundation.LRESULT;
var
  Message: TMessage;
begin
  case AMsg of
    WM_SYSCHAR:
      { OnKeyDown took Alt and its key: no accelerator then, and no beep }
      if SystemCharacterTaken(ALParam) then
      begin
        AHandled := True;
        Exit(0);
      end;
    WM_CLOSE:
      begin
        { a modal one: what it ends with is there to see for OnCloseQuery, and gone again when it stays }
        if Modal and (ModalResult = 0) then
          ModalResult := mrCancel;
        { a data control is not checked nor written for a handler that moves the focus: this form is not being accepted }
        var Allowed := False;
        var Action := caHide;
        var GivingUp := BeginGiveUp(WindowControl);
        try
          Allowed := CloseQuery;
          if Allowed then
            DoClose(Action);
        finally
          EndGiveUp(GivingUp);
        end;
        if not Allowed then
        begin
          if Modal then
            ModalResult := 0;
          AHandled := True;
          Exit(0);
        end;
        case Action of
          caNone:
            begin
              if Modal then
                ModalResult := 0;
              AHandled := True;
              Exit(0);
            end;
          caMinimize:
            begin
              if Modal then
                ModalResult := 0;
              ShowWindow(Handle, SW_MINIMIZE);
              AHandled := True;
              Exit(0);
            end;
          caFree:
            Release;
        end;
      end;
    WM_KEYDOWN, WM_SYSKEYDOWN:
    begin
      { not while a dialog is shown inside this window: its keys are the dialog's (a dialog in a window of its own
        disabled this one) }
      if Assigned(FOnShortCut) and not Assigned(ModalScope) then
      begin
        var Key := Default(TWMKey);
        Key.Msg := AMsg;
        Key.CharCode := Word(AWParam);
        Key.KeyData := Longint(ALParam);
        var Handled := False;
        FOnShortCut(Key, Handled);
        if Handled then
        begin
          AHandled := True;
          Exit(0);
        end;
      end;
    end;
    WM_SHOWWINDOW:
      if AWParam <> 0 then
        PlaceOnShow;
    WM_ACTIVATE:
      if LOWORD(AWParam) = WA_INACTIVE then
      begin
        if not FActivatedEarly then
          Deactivate;
        FActivatedEarly := False;
      end
      else
      begin
        FActivatedEarly := IsBeforeShow;
        if not FActivatedEarly then
          Activate;
        Screen.ActiveFormChanged(Self);
      end;
  end;
  Message := Default(TMessage);
  Message.Msg := AMsg;
  Message.WParam := AWParam;
  Message.LParam := ALParam;
  WndProc(Message);
  AHandled := True;
  Result := Message.Result;
end;

procedure TCustomWinForm.WndProc(var Message: TMessage);
begin
  Dispatch(Message);
end;

procedure TCustomWinForm.DefaultHandler(var Message);
var
  Handled: Boolean;
begin
  with TMessage(Message) do
  begin
    if Msg >= CM_BASE then
      Exit;
    Handled := False;
    Result := inherited WndProc(Msg, WParam, LParam, Handled);
    if not Handled and (Handle <> 0) then
      Result := DefWindowProcW(Handle, Msg, WParam, LParam);
  end;
end;
{ ---- TMonitor ---- }

constructor TMonitor.Create(AHandle: HMONITOR);
begin
  inherited Create;
  FHandle := AHandle;
end;

function TMonitor.GetInfo: TMonitorInfo;
begin
  Result := Default(TMonitorInfo);
  Result.cbSize := SizeOf(Result);
  GetMonitorInfo(FHandle, @Result);
end;

function TMonitor.GetBoundsRect: TRect;
begin
  Result := GetInfo.rcMonitor;
end;

function TMonitor.GetWorkareaRect: TRect;
begin
  Result := GetInfo.rcWork;
end;

function TMonitor.GetPrimary: Boolean;
begin
  Result := GetInfo.dwFlags and MONITORINFOF_PRIMARY <> 0;
end;

function GetDpiForMonitor(hmonitor: HMONITOR; dpiType: Integer; out dpiX, dpiY: Cardinal): HRESULT; stdcall;
  external 'shcore.dll' name 'GetDpiForMonitor';

function TMonitor.GetPixelsPerInch: Integer;
var
  X, Y: Cardinal;
begin
  if GetDpiForMonitor(FHandle, 0 { MDT_EFFECTIVE_DPI }, X, Y) = S_OK then
    Result := X
  else
    Result := USER_DEFAULT_SCREEN_DPI;
end;

function TMonitor.GetLeft: Integer;
begin
  Result := GetBoundsRect.Left;
end;

function TMonitor.GetTop: Integer;
begin
  Result := GetBoundsRect.Top;
end;

function TMonitor.GetWidth: Integer;
begin
  Result := GetBoundsRect.Width;
end;

function TMonitor.GetHeight: Integer;
begin
  Result := GetBoundsRect.Height;
end;

function TMonitor.GetMonitorNum: Integer;
begin
  Result := -1;
  if Assigned(Screen) then
  begin
    Screen.GetMonitorCount;
    Result := Screen.FMonitors.IndexOf(Self);
  end;
end;

{ ---- TScreen ---- }

constructor TScreen.Create;
begin
  inherited Create;
  FMonitors := TList.Create;
end;

destructor TScreen.Destroy;
begin
  for var I := 0 to FMonitors.Count - 1 do
    TObject(FMonitors[I]).Free;
  FMonitors.Free;
  FFonts.Free;
  for var SystemFont in FSystemFonts do
    SystemFont.Free;
  inherited Destroy;
end;

function TScreen.MonitorFor(AHandle: HMONITOR): TMonitor;
begin
  for var I := 0 to FMonitors.Count - 1 do
    if TMonitor(FMonitors[I]).Handle = AHandle then
      Exit(TMonitor(FMonitors[I]));
  Result := TMonitor.Create(AHandle);
  FMonitors.Add(Result);
end;

function EnumMonitorProc(AMonitor: HMONITOR; ADC: HDC; ARect: PRect; AData: LPARAM): BOOL; stdcall;
begin
  TScreen(AData).MonitorFor(AMonitor);
  Result := True;
end;

function TScreen.GetMonitorCount: Integer;
begin
  EnumDisplayMonitors(0, nil, @EnumMonitorProc, LPARAM(Self));
  Result := GetSystemMetrics(SM_CMONITORS);
end;

function TScreen.GetMonitor(AIndex: Integer): TMonitor;
begin
  GetMonitorCount;
  Result := TMonitor(FMonitors[AIndex]);
end;

function TScreen.GetPrimaryMonitor: TMonitor;
begin
  Result := MonitorFor(MonitorFromPoint(Point(0, 0), mdPrimary).Handle);
end;

const
  MonitorFlags: array[TMonitorDefaultTo] of DWORD = (MONITOR_DEFAULTTONEAREST, MONITOR_DEFAULTTONULL,
    MONITOR_DEFAULTTOPRIMARY);

function TScreen.MonitorFromPoint(const APoint: TPoint; ADefault: TMonitorDefaultTo): TMonitor;
begin
  var Handle := Winapi.Windows.MonitorFromPoint(APoint, MonitorFlags[ADefault]);
  Result := nil;
  if Handle <> 0 then
    Result := MonitorFor(Handle);
end;

function TScreen.MonitorFromRect(const ARect: TRect; ADefault: TMonitorDefaultTo): TMonitor;
begin
  var Handle := Winapi.Windows.MonitorFromRect(@ARect, MonitorFlags[ADefault]);
  Result := nil;
  if Handle <> 0 then
    Result := MonitorFor(Handle);
end;

function TScreen.MonitorFromWindow(AWindow: HWND; ADefault: TMonitorDefaultTo): TMonitor;
begin
  var Handle := Winapi.Windows.MonitorFromWindow(AWindow, MonitorFlags[ADefault]);
  Result := nil;
  if Handle <> 0 then
    Result := MonitorFor(Handle);
end;

function TScreen.PixelsPerInch: Integer;
begin
  Result := USER_DEFAULT_SCREEN_DPI;
end;

procedure TScreen.SetCursor(AValue: TCursor);
begin
  FCursor := AValue;
  var Shape := CursorHandle(AValue);
  if Shape <> 0 then
    Winapi.Windows.SetCursor(Shape)
  else
    Winapi.Windows.SetCursor(LoadCursorW(0, PWideChar(IDC_ARROW)));
end;

function EnumFontProc(const ALogFont: TLogFontW; const AMetric: TTextMetricW; AType: DWORD; AData: LPARAM): Integer; stdcall;
begin
  var Name := string(ALogFont.lfFaceName);
  var List := TStringList(AData);
  if (Name <> '') and (Name[1] <> '@') and (List.IndexOf(Name) < 0) then
    List.Add(Name);
  Result := 1;
end;

function TScreen.GetSystemFont(AIndex: Integer): TFont;
begin
  var Kind := TScreenFontKind(AIndex);
  if not Assigned(FSystemFonts[Kind]) then
  begin
    FSystemFonts[Kind] := TFont.Create;
    ReadSystemFont(Kind);
  end;
  Result := FSystemFonts[Kind];
end;

procedure TScreen.ReadSystemFont(AKind: TScreenFontKind);
begin
  var LogFont := Default(TLogFontW);
  if AKind = sfnIcon then
  begin
    if not SystemParametersInfoForDpi(Cardinal(SPI_GETICONTITLELOGFONT), SizeOf(LogFont), @LogFont, 0,
      USER_DEFAULT_SCREEN_DPI) then
      Exit;
  end
  else
  begin
    var Metrics := Default(NONCLIENTMETRICSW);
    Metrics.cbSize := SizeOf(Metrics);
    if not SystemParametersInfoForDpi(Cardinal(SPI_GETNONCLIENTMETRICS), SizeOf(Metrics), @Metrics, 0,
      USER_DEFAULT_SCREEN_DPI) then
      Exit;
    case AKind of
      sfnMenu: LogFont := Metrics.lfMenuFont;
      sfnHint: LogFont := Metrics.lfStatusFont;
      sfnMessage: LogFont := Metrics.lfMessageFont;
      sfnCaption: LogFont := Metrics.lfCaptionFont;
    end;
  end;
  var SystemFont := FSystemFonts[AKind];
  SystemFont.Name := string(PWideChar(@LogFont.lfFaceName[0]));
  SystemFont.Height := LogFont.lfHeight;
  SystemFont.Charset := TFontCharset(LogFont.lfCharSet);
  var Style: TFontStyles := [];
  if LogFont.lfWeight >= FW_SEMIBOLD then
    Include(Style, fsBold);
  if LogFont.lfItalic <> 0 then
    Include(Style, fsItalic);
  if LogFont.lfUnderline <> 0 then
    Include(Style, fsUnderline);
  if LogFont.lfStrikeOut <> 0 then
    Include(Style, fsStrikeOut);
  SystemFont.Style := Style;
end;

procedure TScreen.ReadSystemFonts;
begin
  for var Kind := Low(TScreenFontKind) to High(TScreenFontKind) do
    if Assigned(FSystemFonts[Kind]) then
      ReadSystemFont(Kind);
end;

{ Vcl.Styles' listener: a form got WM_SETTINGCHANGE }
procedure ReadScreenFonts;
begin
  if Assigned(Screen) then
    Screen.ReadSystemFonts;
end;

function TScreen.GetFonts: TStrings;
begin
  if not Assigned(FFonts) then
  begin
    FFonts := TStringList.Create;
    var LogFont := Default(TLogFontW);
    LogFont.lfCharSet := DEFAULT_CHARSET;
    var DC := GetDC(0);
    try
      EnumFontFamiliesExW(DC, @LogFont, @EnumFontProc, LPARAM(FFonts), 0);
    finally
      ReleaseDC(0, DC);
    end;
    FFonts.Sort;
  end;
  Result := FFonts;
end;

function TScreen.GetWidth: Integer;
begin
  Result := GetSystemMetrics(SM_CXSCREEN);
end;

function TScreen.GetHeight: Integer;
begin
  Result := GetSystemMetrics(SM_CYSCREEN);
end;

function TScreen.GetWorkAreaRect: TRect;
begin
  SystemParametersInfoW(SPI_GETWORKAREA, 0, @Result, 0);
end;

function TScreen.WorkAreaLeft: Integer;
begin
  Result := GetWorkAreaRect.Left;
end;

function TScreen.WorkAreaTop: Integer;
begin
  Result := GetWorkAreaRect.Top;
end;

function TScreen.WorkAreaWidth: Integer;
begin
  Result := GetWorkAreaRect.Width;
end;

function TScreen.WorkAreaHeight: Integer;
begin
  Result := GetWorkAreaRect.Height;
end;

function TScreen.DesktopLeft: Integer;
begin
  Result := GetSystemMetrics(SM_XVIRTUALSCREEN);
end;

function TScreen.DesktopTop: Integer;
begin
  Result := GetSystemMetrics(SM_YVIRTUALSCREEN);
end;

function TScreen.DesktopWidth: Integer;
begin
  Result := GetSystemMetrics(SM_CXVIRTUALSCREEN);
end;

function TScreen.DesktopHeight: Integer;
begin
  Result := GetSystemMetrics(SM_CYVIRTUALSCREEN);
end;

function TScreen.GetDesktopRect: TRect;
begin
  Result := Bounds(GetSystemMetrics(SM_XVIRTUALSCREEN), GetSystemMetrics(SM_YVIRTUALSCREEN),
    GetSystemMetrics(SM_CXVIRTUALSCREEN), GetSystemMetrics(SM_CYVIRTUALSCREEN));
end;

function TScreen.GetFormCount: Integer;
begin
  Result := 0;
  if Assigned(Application) then
    for var I := 0 to Application.ComponentCount - 1 do
      if Application.Components[I] is TCustomWinForm then
        Inc(Result);
end;

function TScreen.GetForm(AIndex: Integer): TCustomWinForm;
begin
  Result := nil;
  var Seen := -1;
  for var I := 0 to Application.ComponentCount - 1 do
    if Application.Components[I] is TCustomWinForm then
    begin
      Inc(Seen);
      if Seen = AIndex then
        Exit(TCustomWinForm(Application.Components[I]));
    end;
  raise EListError.CreateFmt('Form index %d out of bounds', [AIndex]);
end;

function TScreen.GetActiveForm: TCustomWinForm;
begin
  { by the window, not from Application's components: a form made without an owner (Create(nil), as most dialogs are) is
    the active one all the same, and a dialog opened over it took the main form for its owner and brought it in front }
  var Active := FormOfWindow(GetActiveWindow);
  Result := if Active is TCustomWinForm then TCustomWinForm(Active) else nil;
end;

procedure TScreen.ActiveFormChanged(AForm: TCustomWinForm);
begin
  if FFormToldActive = Pointer(AForm) then
    Exit;
  FFormToldActive := Pointer(AForm);
  if Assigned(FOnActiveFormChange) then
    FOnActiveFormChange(Self);
end;

function TScreen.DataModuleCount: Integer;
begin
  Result := 0;
  if Assigned(Application) then
    for var Index := 0 to Application.ComponentCount - 1 do
      if Application.Components[Index] is TDataModule then
        Inc(Result);
end;

function TScreen.GetDataModule(AIndex: Integer): TDataModule;
begin
  var Seen := -1;
  for var Index := 0 to Application.ComponentCount - 1 do
    if Application.Components[Index] is TDataModule then
    begin
      Inc(Seen);
      if Seen = AIndex then
        Exit(TDataModule(Application.Components[Index]));
    end;
  raise EListError.CreateFmt('Data module index %d out of bounds', [AIndex]);
end;

function TScreen.GetActiveControl: Vcl.Base.Controls.TControl;
begin
  var Form := GetActiveForm;
  Result := if Assigned(Form) then Form.FocusedControl else nil;
end;

function TScreen.GetCursorHandle(ACursor: TCursor): HCURSOR;
begin
  for var Entry in FCursors do
    if Entry.Cursor = ACursor then
      Exit(Entry.Handle);
  Result := CursorHandle(ACursor);
  if Result = 0 then
    Result := LoadCursorW(0, PWideChar(IDC_ARROW));
end;

procedure TScreen.SetCursorHandle(ACursor: TCursor; AHandle: HCURSOR);
begin
  for var I := 0 to High(FCursors) do
    if FCursors[I].Cursor = ACursor then
    begin
      FCursors[I].Handle := AHandle;
      Exit;
    end;
  SetLength(FCursors, Length(FCursors) + 1);
  FCursors[High(FCursors)].Cursor := ACursor;
  FCursors[High(FCursors)].Handle := AHandle;
end;
{ ---- TApplicationHelper ---- }

type
  { turns the platform's shortcut (key, shift) into Delphi's TWMKey }
  TShortCutBridge = class
    Handler: TShortCutEvent;
    { the platform's listener: Application.OnShortCut itself is the helper's here }
    Events: Vcl.Base.Forms.TApplicationEvents;
    destructor Destroy; override;
    procedure ShortCut(AKey: Word; AShift: TShiftState; var AHandled: Boolean);
  end;

var
  ShortCutBridge: TShortCutBridge;

function KeyMessage(AKey: Word; AShift: TShiftState): TWMKey;
begin
  Result := Default(TWMKey);
  Result.Msg := if ssAlt in AShift then WM_SYSKEYDOWN else WM_KEYDOWN;
  Result.CharCode := AKey;
  { lParam bit 29: Alt is down (Delphi's KeyDataToShiftState reads it) }
  if ssAlt in AShift then
    Result.KeyData := $20000000;
end;

destructor TShortCutBridge.Destroy;
begin
  Events.Free;
  inherited Destroy;
end;

procedure TShortCutBridge.ShortCut(AKey: Word; AShift: TShiftState; var AHandled: Boolean);
begin
  var Message := KeyMessage(AKey, AShift);
  if Assigned(Handler) then
    Handler(Message, AHandled);
end;

var
  AppIcon: TIcon;
  AppHint: string;
  AppOnHint: TNotifyEvent;
  AppOnShowHint: TShowHintEvent;
  AppHintPause: Integer = 500;
  AppHintHidePause: Integer = 2500;
  AppMainFormOnTaskBar: Boolean = True;
  AppOnHelp: THelpEvent;
  AppHelpFile: string;
  { the hint window ActivateHint shows }
  AppHintWindow: TCustomHintWindow;
  AppHintColor: TColor = clInfoBk;
  AppShowsHints: Boolean = True;
  AppBiDiMode: TBiDiMode = bdLeftToRight;

function TApplicationHelper.GetHintColor: TColor;
begin
  Result := AppHintColor;
end;

procedure TApplicationHelper.SetHintColor(AValue: TColor);
begin
  AppHintColor := AValue;
end;

function TApplicationHelper.GetShowHint: Boolean;
begin
  Result := AppShowsHints;
end;

procedure TApplicationHelper.SetShowHint(AValue: Boolean);
begin
  if AppShowsHints <> AValue then
  begin
    AppShowsHints := AValue;
    if not AValue then
      HideHint;
  end;
end;

function TApplicationHelper.GetBiDiMode: TBiDiMode;
begin
  Result := AppBiDiMode;
end;

procedure TApplicationHelper.SetBiDiMode(AValue: TBiDiMode);
begin
  AppBiDiMode := AValue;
end;

procedure TApplicationHelper.BringToFront;
begin
  var Main := Vcl.Base.Forms.TForm(PlatformMainForm);
  if Assigned(Main) and (Main.Handle <> 0) then
    SetForegroundWindow(GetLastActivePopup(Main.Handle));
end;

function TApplicationHelper.Handle: HWND;
begin
  Result := 0;
end;

procedure TApplicationHelper.HandleException(Sender: TObject);
begin
  if Sender is Exception then
    inherited HandleException(Exception(Sender))
  else if ExceptObject is Exception then
    inherited HandleException(Exception(ExceptObject));
end;

function TApplicationHelper.MainForm: TWinForm;
begin
  { Delphi's is a TWinForm; an SC main form derives from TCustomWinForm - same layout }
  var Form := PlatformMainForm;
  Result := if Form is TCustomWinForm then TWinForm(Form) else nil;
end;

function TApplicationHelper.GetIcon: TIcon;
begin
  if not Assigned(AppIcon) then
  begin
    AppIcon := TIcon.Create;
    AppIcon.Handle := LoadIconW(ProgramInstance, 'MAINICON');
  end;
  Result := AppIcon;
end;

procedure TApplicationHelper.SetIcon(AValue: TIcon);
begin
  GetIcon.Assign(AValue);
end;

function TApplicationHelper.GetHint: string;
begin
  Result := AppHint;
end;

procedure TApplicationHelper.SetHint(const AValue: string);
begin
  AppHint := AValue;
  if Assigned(AppOnHint) then
    AppOnHint(Self);
end;

function TApplicationHelper.GetOnHint: TNotifyEvent;
begin
  Result := AppOnHint;
end;

procedure TApplicationHelper.SetOnHint(AValue: TNotifyEvent);
begin
  AppOnHint := AValue;
end;

function TApplicationHelper.GetOnShowHint: TShowHintEvent;
begin
  Result := AppOnShowHint;
end;

procedure TApplicationHelper.SetOnShowHint(AValue: TShowHintEvent);
begin
  AppOnShowHint := AValue;
end;

function TApplicationHelper.GetHintPause: Integer;
begin
  Result := AppHintPause;
end;

procedure TApplicationHelper.SetHintPause(AValue: Integer);
begin
  AppHintPause := AValue;
end;

function TApplicationHelper.GetHintHidePause: Integer;
begin
  Result := AppHintHidePause;
end;

procedure TApplicationHelper.SetHintHidePause(AValue: Integer);
begin
  AppHintHidePause := AValue;
end;

function TApplicationHelper.GetMainFormOnTaskBar: Boolean;
begin
  Result := AppMainFormOnTaskBar;
end;

procedure TApplicationHelper.SetMainFormOnTaskBar(AValue: Boolean);
begin
  AppMainFormOnTaskBar := AValue;
end;

{ the deepest control at a screen point on the active form, or nil; nil too where another window covers the form
  there (an open menu, a popup, a dialog): what is under that window is not under the pointer }
function ControlAtScreen(const APoint: TPoint; out ALocal: TPoint): Vcl.Base.Controls.TControl; overload;
begin
  Result := nil;
  ALocal := Point(0, 0);
  var Form := Screen.ActiveWinForm;
  if not Assigned(Form) or not Form.HandleAllocated then
    Exit;
  var Under := WindowFromPoint(APoint);
  if (Under = 0) or (GetAncestor(Under, GA_ROOT) <> GetAncestor(Form.Handle, GA_ROOT)) then
    Exit;
  var Local := Form.ScreenToClient(APoint);
  var Control: Vcl.Base.Controls.TControl := Form;
  repeat
    var Found: Vcl.Base.Controls.TControl := nil;
    for var Index := Control.ControlCount - 1 downto 0 do
    begin
      var Child := Control.Controls[Index];
      if Child.Visible and Child.BoundsRect.Contains(Local) then
      begin
        Found := Child;
        Local := Point(Local.X - Child.Left, Local.Y - Child.Top);
        Break;
      end;
    end;
    if Assigned(Found) then
      Control := Found;
  until not Assigned(Found);
  if Control <> Form then
  begin
    Result := Control;
    ALocal := Local;
  end;
end;

function ControlAtScreen(const APoint: TPoint): Vcl.Base.Controls.TControl; overload;
begin
  var Local: TPoint;
  Result := ControlAtScreen(APoint, Local);
end;

{ the hint of what is at a screen point: a control that answers CM_HINTSHOW (a bar's item, a tree's node) gives its
  own, else the Hint of the control or the nearest parent that has one, when it has ShowHint }
function HintAtScreen(const APoint: TPoint): string;
begin
  Result := '';
  var Local: TPoint;
  var Control := ControlAtScreen(APoint, Local);
  while Assigned(Control) do
  begin
    begin
      var Info := Default(THintInfo);
      Info.HintControl := Control;
      Info.CursorPos := Local;
      var Answer := Control.Perform(CM_HINTSHOW, 0, LPARAM(@Info));
      if Info.HintStr <> '' then
        Exit(Info.HintStr);
      { it answered and has none here: no hint }
      if Answer <> 0 then
        Exit;
    end;
    if (Control.Hint <> '') and Control.ShowHint then
      Exit(GetShortHint(Control.Hint));
    Local := Point(Local.X + Control.Left, Local.Y + Control.Top);
    Control := Control.Parent;
  end;
end;

procedure TApplicationHelper.ActivateHint(const ACursorPos: TPoint);
begin
  var Text := if AppShowsHints then HintAtScreen(ACursorPos) else '';
  if Text = '' then
  begin
    HideHint;
    Exit;
  end;
  var BackColor := AppHintColor;
  var Place := Point(ACursorPos.X, ACursorPos.Y + 20);
  var MaxWidth := Screen.Width div 3;
  if Assigned(AppOnShowHint) then
  begin
    var Info := Default(THintInfo);
    var Local: TPoint;
    Info.HintControl := ControlAtScreen(ACursorPos, Local);
    Info.HintWindowClass := HintWindowClass;
    Info.HintPos := Place;
    Info.HintMaxWidth := MaxWidth;
    Info.HintColor := AppHintColor;
    Info.CursorPos := Local;
    Info.HideTimeout := AppHintHidePause;
    Info.HintStr := Text;
    var CanShow := True;
    AppOnShowHint(Text, CanShow, Info);
    if not CanShow or (Text = '') then
    begin
      HideHint;
      Exit;
    end;
    Place := Info.HintPos;
    BackColor := Info.HintColor;
    if Info.HintMaxWidth > 0 then
      MaxWidth := Info.HintMaxWidth;
  end;
  if not Assigned(AppHintWindow) then
    AppHintWindow := HintWindowClass.Create(nil);
  if AppHintWindow.BackColor <> BackColor then
  begin
    AppHintWindow.BackColor := BackColor;
    AppHintWindow.Color := BackColor;
  end;
  var Area := AppHintWindow.CalcHintRect(MaxWidth, Text, nil);
  Area.Offset(Place.X, Place.Y);
  AppHintWindow.ActivateHint(Area, Text);
end;

function TApplicationHelper.HintAt(const ACursorPos: TPoint): string;
begin
  Result := HintAtScreen(ACursorPos);
end;

procedure TApplicationHelper.HideHint;
begin
  if Assigned(AppHintWindow) then
    AppHintWindow.ReleaseHandle;
end;

procedure TApplicationHelper.Minimize;
begin
  var Main := Vcl.Base.Forms.TForm(PlatformMainForm);
  if Assigned(Main) and (Main.Handle <> 0) then
    ShowWindow(Main.Handle, SW_MINIMIZE);
end;

procedure TApplicationHelper.Restore;
begin
  var Main := Vcl.Base.Forms.TForm(PlatformMainForm);
  if Assigned(Main) and (Main.Handle <> 0) then
    ShowWindow(Main.Handle, SW_RESTORE);
end;

{ the VCL's work-around for owned top-most windows: nothing to do here }
procedure TApplicationHelper.NormalizeTopMosts;
begin
end;

procedure TApplicationHelper.UpdateVisible;
begin
end;

function TApplicationHelper.MessageBox(Text, Caption: PChar; Flags: Longint): Integer;
begin
  var Owner := DialogOwnerWindow;
  ModalStarted;
  try
    Result := MessageBoxW(Owner, Text, Caption, Flags);
  finally
    ModalFinished;
  end;
end;

function TApplicationHelper.GetVclShortCut: TShortCutEvent;
begin
  Result := if Assigned(ShortCutBridge) then ShortCutBridge.Handler else nil;
end;

procedure TApplicationHelper.SetVclShortCut(AValue: TShortCutEvent);
begin
  if not Assigned(ShortCutBridge) then
  begin
    ShortCutBridge := TShortCutBridge.Create;
    ShortCutBridge.Events := Vcl.Base.Forms.TApplicationEvents.Create(nil);
    ShortCutBridge.Events.OnShortCut := ShortCutBridge.ShortCut;
  end;
  ShortCutBridge.Handler := AValue;
end;

function TApplicationHelper.GetOnHelp: THelpEvent;
begin
  Result := AppOnHelp;
end;

procedure TApplicationHelper.SetOnHelp(AValue: THelpEvent);
begin
  AppOnHelp := AValue;
end;

function TApplicationHelper.GetHelpFile: string;
begin
  Result := AppHelpFile;
end;

procedure TApplicationHelper.SetHelpFile(const AValue: string);
begin
  AppHelpFile := AValue;
end;

function TApplicationHelper.HelpContext(Context: THelpContext): Boolean;
begin
  Result := False;
  if Assigned(AppOnHelp) then
  begin
    var CallHelp := True;
    Result := AppOnHelp(HELP_CONTEXT, Context, CallHelp);
  end;
end;

procedure TApplicationHelper.CancelHint;
begin
  HideHint;
end;

{ ---- TFormHelper ---- }

function TFormHelper.Handle: HWND;
begin
  Result := Vcl.Base.Controls.TControl(Self).Handle;
end;

function TFormHelper.GetLeftI: Integer;
begin
  Result := Vcl.Base.Controls.TControl(Self).Left;
end;

procedure TFormHelper.SetLeftI(AValue: Integer);
begin
  Vcl.Base.Controls.TControl(Self).Left := AValue;
end;

function TFormHelper.GetTopI: Integer;
begin
  Result := Vcl.Base.Controls.TControl(Self).Top;
end;

procedure TFormHelper.SetTopI(AValue: Integer);
begin
  Vcl.Base.Controls.TControl(Self).Top := AValue;
end;

function TFormHelper.GetAlphaBlend: Boolean;
begin
  Result := (Handle <> 0) and (GetWindowLongW(Handle, GWL_EXSTYLE) and WS_EX_LAYERED <> 0);
end;

procedure TFormHelper.SetAlphaBlend(AValue: Boolean);
begin
  if Handle = 0 then
    Exit;
  var ExStyle := GetWindowLongW(Handle, GWL_EXSTYLE);
  if AValue then
    ExStyle := ExStyle or WS_EX_LAYERED
  else
    ExStyle := ExStyle and not WS_EX_LAYERED;
  SetWindowLongW(Handle, GWL_EXSTYLE, ExStyle);
  if AValue then
    SetLayeredWindowAttributes(Handle, 0, 255, LWA_ALPHA);
end;

function TFormHelper.GetAlphaBlendValue: Byte;
var
  Key: COLORREF;
  Alpha: Byte;
  Flags: DWORD;
begin
  Result := 255;
  if GetAlphaBlend and GetLayeredWindowAttributes(Handle, Key, Alpha, Flags) and (Flags and LWA_ALPHA <> 0) then
    Result := Alpha;
end;

procedure TFormHelper.SetAlphaBlendValue(AValue: Byte);
begin
  if not GetAlphaBlend then
    SetAlphaBlend(True);
  if Handle <> 0 then
    SetLayeredWindowAttributes(Handle, 0, AValue, LWA_ALPHA);
end;

function KeysToShiftState(AKeys: Word): TShiftState;
begin
  Result := Vcl.WinControls.KeysToShiftState(AKeys);
end;

function KeyboardStateToShiftState(const AKeyboardState: TKeyboardState): TShiftState;
begin
  Result := [];
  if AKeyboardState[VK_SHIFT] and $80 <> 0 then Include(Result, ssShift);
  if AKeyboardState[VK_CONTROL] and $80 <> 0 then Include(Result, ssCtrl);
  if AKeyboardState[VK_MENU] and $80 <> 0 then Include(Result, ssAlt);
  if AKeyboardState[VK_LBUTTON] and $80 <> 0 then Include(Result, ssLeft);
  if AKeyboardState[VK_RBUTTON] and $80 <> 0 then Include(Result, ssRight);
  if AKeyboardState[VK_MBUTTON] and $80 <> 0 then Include(Result, ssMiddle);
end;

function KeyboardStateToShiftState: TShiftState;
var
  State: TKeyboardState;
begin
  Result := if GetKeyboardState(State) then KeyboardStateToShiftState(State) else [];
end;

function KeyDataToShiftState(AKeyData: NativeInt): TShiftState;
begin
  Result := Vcl.WinControls.KeyDataToShiftState(AKeyData);
end;
{ ---- forms ---- }

{ ---- the actions' updates ---- }

type
  { an action whose update raised, and what it said }
  TFailedUpdate = record
    Source: Pointer;
    Text: string;
  end;

var
  FailedUpdates: TArray<TFailedUpdate>;

{ an update that raises raises again on every idle: said once, and again when it says something else or has worked
  in between }
procedure UpdateFailed(ASource: Pointer; E: Exception);
begin
  var Text := string(E.ClassName) + ': ' + E.Message;
  for var I := 0 to High(FailedUpdates) do
    if FailedUpdates[I].Source = ASource then
    begin
      if FailedUpdates[I].Text = Text then
        Exit;
      FailedUpdates[I].Text := Text;
      Vcl.Base.Forms.Application.HandleException(E);
      Exit;
    end;
  var Failed: TFailedUpdate;
  Failed.Source := ASource;
  Failed.Text := Text;
  FailedUpdates := FailedUpdates + [Failed];
  Vcl.ActionList.ActionFreedHook := UpdateWorked;
  Vcl.Base.Forms.Application.HandleException(E);
end;

procedure UpdateWorked(ASource: Pointer);
begin
  for var I := High(FailedUpdates) downto 0 do
    if FailedUpdates[I].Source = ASource then
      Delete(FailedUpdates, I, 1);
end;

{ on AForm and showing there. A control its action has hidden is asked too, as a tool bar's items are: its OnUpdate is
  what shows it again }
function IsAskedOn(AControl: TCustomWinControl; AForm: TCustomWinForm): Boolean;
begin
  if [csDestroying, csDesigning] * AControl.ComponentState <> [] then
    Exit(False);
  var Control: Vcl.Base.Controls.TControl := AControl;
  if not Control.OwnVisible then
  begin
    if not (AControl.Action is TCustomAction) or TCustomAction(AControl.Action).Visible then
      Exit(False);
    Control := Control.Parent;
  end;
  Result := IsShownOn(Control, AForm);
end;

function IsShownOn(AControl: Vcl.Base.Controls.TControl; AForm: TCustomWinForm): Boolean;
begin
  Result := False;
  var Control := AControl;
  while Assigned(Control) do
  begin
    if Control = Vcl.Base.Controls.TControl(AForm) then
      Exit(True);
    { of a form shown inside this one: that form's }
    if (Control is Vcl.Base.Forms.TForm) or not Control.OwnVisible then
      Exit;
    Control := Control.Parent;
  end;
end;

procedure TCustomWinForm.UpdateActions;
begin
  if (csDesigning in ComponentState) or not Showing then
    Exit;
  if Assigned(ItemActionsHook) then
    ItemActionsHook(Self);
  { an update may free controls, and this form: the list is asked again each time, and the form's own fields are not }
  for var I := ActionClientCount - 1 downto 0 do
  begin
    var Client := ActionClientAt(I);
    if not Assigned(Client) or not IsAskedOn(Client, Self) then
      Continue;
    var Source := Pointer(Client.Action);
    if Source = nil then
      Source := Client;
    try
      Client.InitiateAction;
      UpdateWorked(Source);
    except
      on E: Exception do
        UpdateFailed(Source, E);
    end;
  end;
end;

procedure UpdateActionsOnIdle;
begin
  if not Assigned(LiveForms) then
    Exit;
  for var I := LiveForms.Count - 1 downto 0 do
  begin
    var Form: TCustomWinForm := nil;
    UILock;
    try
      if I < LiveForms.Count then
        Form := TCustomWinForm(LiveForms[I]);
    finally
      UIUnlock;
    end;
    if not Assigned(Form) or (csDestroying in Form.ComponentState) then
      Continue;
    { a form shown inside another: its host's window }
    var Host := Form.WindowControl;
    if not Assigned(Host) or (Host.Handle = 0) or not IsWindowVisible(Host.Handle) or not IsWindowEnabled(Host.Handle) or
      (GetWindowThreadProcessId(Host.Handle, nil) <> GetCurrentThreadId) then
      Continue;
    try
      Form.UpdateActions;
    except
      on E: Exception do
        UpdateFailed(Form, E);
    end;
  end;
end;

function GetParentForm(AControl: Vcl.Base.Controls.TControl; ATopForm: Boolean): TCustomWinForm;
begin
  var Control := AControl;
  while Assigned(Control) and not (Control is Vcl.Base.Forms.TForm) do
    Control := Control.Parent;
  { a platform form that is not a VCL-shaped one: none }
  Result := if Control is TCustomWinForm then TCustomWinForm(Control) else nil;
end;

function ValidParentForm(AControl: Vcl.Base.Controls.TControl; ATopForm: Boolean): TCustomWinForm;
begin
  Result := GetParentForm(AControl, ATopForm);
  if not Assigned(Result) then
    raise EInvalidOperation.CreateFmt('Control ''%s'' has no parent window', [AControl.Name]);
end;

{ the hover tip: the pointer still for HintPause shows the hint of what is under it; a move, a button or the wheel
  takes it away (a thread's mouse hook, a timer of the thread: the main one) }
var
  HoverHook: HHOOK = 0;
  HoverTimer: UINT_PTR = 0;
  HoverShowing: Boolean = False;
  HoverPoint: TPoint;

procedure HoverTimerProc(AWindow: HWND; AMsg: UINT; AId: UINT_PTR; ATime: DWORD); stdcall;
begin
  KillTimer(0, HoverTimer);
  HoverTimer := 0;
  if HoverShowing then
  begin
    { shown long enough }
    Application.HideHint;
    HoverShowing := False;
    Exit;
  end;
  var Cursor: TPoint;
  if not GetCursorPos(Cursor) or (Cursor <> HoverPoint) then
    Exit;
  { over a window of this thread (the IDE's), not another program's }
  var Under := WindowFromPoint(Cursor);
  if (Under = 0) or (GetWindowThreadProcessId(Under, nil) <> GetCurrentThreadId) then
    Exit;
  Application.ActivateHint(Cursor);
  HoverShowing := True;
  HoverTimer := SetTimer(0, 0, AppHintHidePause, @HoverTimerProc);
end;

function HoverHookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  if ACode >= 0 then
    case AWParam of
      WM_MOUSEMOVE, WM_NCMOUSEMOVE:
        begin
          var Moved := PMouseHookStruct(ALParam)^.pt;
          if Moved <> HoverPoint then
          begin
            HoverPoint := Moved;
            if HoverTimer <> 0 then
              KillTimer(0, HoverTimer);
            if HoverShowing then
            begin
              Application.HideHint;
              HoverShowing := False;
            end;
            HoverTimer := SetTimer(0, 0, AppHintPause, @HoverTimerProc);
          end;
        end;
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN, WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_MOUSEWHEEL:
        begin
          if HoverTimer <> 0 then
            KillTimer(0, HoverTimer);
          HoverTimer := 0;
          if HoverShowing then
            Application.HideHint;
          HoverShowing := False;
        end;
    end;
  Result := CallNextHookEx(HoverHook, ACode, AWParam, ALParam);
end;

{ ---- the target of an action ---- }

type
  { the control that had the focus before a button or a ribbon took it, for as long as it lives }
  TFocusMemory = class(TComponent)
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    Control: Vcl.Base.Controls.TControl;
    procedure Remember(AControl: Vcl.Base.Controls.TControl);
  end;
  TShortCutFormAccess = class(Vcl.Base.Forms.TForm);

var
  FocusMemory: TFocusMemory;

procedure TFocusMemory.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = Control) then
    Control := nil;
end;

procedure TFocusMemory.Remember(AControl: Vcl.Base.Controls.TControl);
begin
  if AControl = Control then
    Exit;
  if Assigned(Control) then
    Control.RemoveFreeNotification(Self);
  Control := AControl;
  if Assigned(Control) then
    Control.FreeNotification(Self);
end;

function IsInside(AControl, AAround: Vcl.Base.Controls.TControl): Boolean;
begin
  while Assigned(AControl) and (AControl <> AAround) do
    AControl := AControl.Parent;
  Result := Assigned(AControl);
end;

{ visible and enabled, and so is everything around it }
function IsUsable(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  while Assigned(AControl) and ((AControl is Vcl.Base.Forms.TForm) or AControl.OwnVisible) and AControl.Enabled do
    AControl := AControl.Parent;
  Result := AControl = nil;
end;

{ the only control in AAround that can be the target (of several with one subject, the first); ASeveral: there are more. ASkip and what is in it is not asked }
function OnlyTarget(AAction: TContainedAction; AAround, ASkip: Vcl.Base.Controls.TControl;
  var ASeveral: Boolean): Vcl.Base.Controls.TControl;
begin
  Result := nil;
  for var I := 0 to AAround.ChildCount - 1 do
  begin
    var Child := AAround.Children[I];
    if (Child = ASkip) or not Child.OwnVisible or not Child.Enabled then
      Continue;
    var Found := if AAction.HandlesTarget(Child) then Child else OnlyTarget(AAction, Child, ASkip, ASeveral);
    if Assigned(Found) and Assigned(Result) and (AAction.SubjectOf(Found) <> AAction.SubjectOf(Result)) then
      ASeveral := True;
    if ASeveral then
      Exit(nil);
    if Assigned(Found) and (Result = nil) then
      Result := Found;
  end;
end;

{ What an action is for: its fixed target; else the focused control or what is around it; else the only control of the
  active form that takes it (Delphi: the first one it finds - it may be the wrong grid whose row goes). In an MDI main
  form the active child first. AUnknown: no window of the program is active, nothing can be said }
function FindTargetOf(AAction: TContainedAction; out AUnknown: Boolean): TComponent;
begin
  AUnknown := False;
  Result := AAction.FixedTarget;
  if Assigned(Result) then
    Exit(if AAction.HandlesTarget(Result) then Result else nil);

  var Window := FormOfWindow(GetActiveWindow);
  { a popup with a window of its own: the one it was opened from }
  while Assigned(Window) and Window.KeepsTab do
    Window := FormOfWindow(GetWindow(Window.Handle, GW_OWNER));
  if Window = nil then
  begin
    AUnknown := True;
    Exit;
  end;

  var Child: Vcl.Base.Controls.TControl := TShortCutFormAccess(Window).ShortCutForm;
  var Children: Vcl.Base.Controls.TControl := nil;
  if Assigned(Child) and Assigned(Child.Parent) then
    Children := Child.Parent.Parent;

  if FocusMemory = nil then
    FocusMemory := TFocusMemory.Create(nil);
  var Control: Vcl.Base.Controls.TControl := Window.FocusedControl;
  if Assigned(Control) and not Control.GivesCommands then
    FocusMemory.Remember(Control)
  else if Assigned(FocusMemory.Control) and IsInside(FocusMemory.Control, Window) and IsUsable(FocusMemory.Control) and
    (not Assigned(Children) or not IsInside(FocusMemory.Control, Children) or IsInside(FocusMemory.Control, Child)) then
    Control := FocusMemory.Control;

  var Several := False;
  if Assigned(Child) then
  begin
    if IsInside(Control, Child) then
    begin
      while Control <> Child do
      begin
        if AAction.HandlesTarget(Control) then
          Exit(Control);
        Control := Control.Parent;
      end;
      if AAction.HandlesTarget(Child) then
        Exit(Child);
      Control := Child.Parent;
    end;
    if not AAction.NeedsChosenTarget then
    begin
      Result := OnlyTarget(AAction, Child, nil, Several);
      if Assigned(Result) or Several then
        Exit;
    end;
  end;

  while Assigned(Control) do
  begin
    if AAction.HandlesTarget(Control) then
      Exit(Control);
    Control := Control.Parent;
  end;
  if not AAction.NeedsChosenTarget then
  begin
    Result := OnlyTarget(AAction, Window, Children, Several);
    if Assigned(Result) or Several then
      Exit;
  end;
  if AAction.HandlesTarget(Vcl.Base.Forms.Application) then
    Result := Vcl.Base.Forms.Application;
end;

function TellTarget(AAction: TContainedAction; AExecute: Boolean): Boolean;
begin
  var Unknown: Boolean;
  var Target := FindTargetOf(AAction, Unknown);
  if Target = nil then
    { the program is not in front: its actions stay as they are }
    Exit(Unknown and not AExecute);
  Result := if AExecute then Target.ExecuteAction(AAction) else Target.UpdateAction(AAction);
end;

initialization
  ActionTargetHook := TellTarget;
  FormFileSets := @IsSetByFormFile;
  RegisterFrameBase(TCustomFrame);
  HoverHook := SetWindowsHookEx(WH_MOUSE, @HoverHookProc, 0, GetCurrentThreadId);
  Screen := TScreen.Create;
  AddStyleListener(ReadScreenFonts);
  ActionIdleHook := UpdateActionsOnIdle;

finalization
  RemoveStyleListener(ReadScreenFonts);
  ActionIdleHook := nil;
  ActionTargetHook := nil;
  FreeAndNil(FocusMemory);
  FreeAndNil(LiveForms);
  if HoverTimer <> 0 then
    KillTimer(0, HoverTimer);
  if HoverHook <> 0 then
    UnhookWindowsHookEx(HoverHook);
  FreeAndNil(AppHintWindow);
  FreeAndNil(AppIcon);
  FreeAndNil(ShortCutBridge);
  FreeAndNil(Screen);

end.
