unit Vcl.Base.Forms;

{ Forms and the application: TForm (a top-level window holding windowless
  controls), TApplication (one per process) and its instance Application.

  A form's layout comes from its declarative form file (.form, see
  Vcl.FormFile), applied when the form is created; the form class holds the
  business rules only. }

interface

uses
  SysUtils, Classes, Types, System.Internal.SharedTypes, Generics.Collections, Win32.Foundation, Win32.UI.WindowsAndMessaging, Vcl.Styles, Vcl.Base.Graphics, Vcl.Base.Controls,
  System.Settings, System.AppInfo, System.Async, Vcl.FieldKeys, Vcl.UiThread;

type
  { where ShowModal shows a form: a window of its own (the default, Delphi's), or inside the active window }
  TModalInside = (miWindow, miInside);
  TTitleBar = class;
  TCaptionButton = class;

  { A dialog of Windows' that is about to open, for TModalTester.Ask }
  TModalRequest = record
    { what it is: 'MessageBox', 'a file dialog', 'PageSetup', 'PrinterProperties' }
    Kind: string;
    Caption, Text: string;
    { a message box: the IDxxx of its buttons. Empty: a dialog of another kind }
    Buttons: TArray<Integer>;
    { asks for the name of a file or a folder }
    WantsFile: Boolean;
    { what it ends with (IDCANCEL: cancelled), and the files it chose }
    Result: Integer;
    FileNames: TArray<string>;
  end;

  { Takes the place of the user in front of a modal window: of a test (Testing.Modal), so that no test waits for
    somebody. Only the main thread's windows. What the methods raise comes out of ShowModal, which takes the window
    down first }
  TModalTester = class abstract
  public
    { AForm (a TForm or a TInlineDialog) is shown, and its loop begins }
    procedure Opened(AForm: TControl); virtual; abstract;
    { in the place of waiting for the next message, for as long as AForm is open: it has to handle the messages }
    procedure Wait(AForm: TControl); virtual; abstract;
    { a dialog of Windows', which does not open: ARequest's Result is its answer }
    procedure Ask(var ARequest: TModalRequest); virtual; abstract;
  end;

  { the window frame: none (a popup), fixed, sizeable, a dialog's, a tool window's }
  TFormBorderStyle = (bsNone, bsSingle, bsSizeable, bsDialog, bsToolWindow, bsSizeToolWin);
  { fsMDIForm: the main form, whose client area holds the fsMDIChild forms (Delphi's MDI; Vcl.Mdi). The two came
    after the others: their numbers are not Delphi's, a form file names them }
  TFormStyle = (fsNormal, fsStayOnTop, fsMDIChild, fsMDIForm);
  { where the window first appears (Delphi's Position): where Windows puts it, the designed place (DesignedLeft,
    DesignedTop - the IDE's form positioner), the middle of the screen }
  TFormStartPosition = (spDefault, spDesigned, spScreenCenter);

  { the window a form is about to create: its styles (WS_, WS_EX_) and its
    owner (a top-level window's owner keeps it above that one, out of the taskbar) }
  TWindowParams = record
    Style: Cardinal;
    ExStyle: Cardinal;
    Owner: HWND;
  end;

  { closing it may go on (CanClose, True when called) }
  TCloseQueryEvent = procedure(Sender: TObject; var CanClose: Boolean) of object;
  { files dropped on the form from Explorer (or another program): their full paths, the point in the form's units }
  TDropFilesEvent = procedure(Sender: TObject; const AFiles: TArray<string>; X, Y: Single) of object;

  TForm = class(TWinControl)
  private
    FBorderStyle: TFormBorderStyle;
    FParentWindow: HWND;
    FFormStyle: TFormStyle;
    FModalResult: Integer;
    FModal: Boolean;
    { while ShowModal shows it: the window it belongs to unless its class says otherwise (CreateWindowParams) }
    FModalOwner: HWND;
    { the owner it had before, given back when it ends }
    FOwnerBeforeModal: HWND;
    { made topmost for the time it is modal: its owner is }
    FTopmostWithOwner: Boolean;
    procedure SetBorderStyle(AValue: TFormBorderStyle);
    procedure SetFormStyle(AValue: TFormStyle);
  private
    FOwnerThread: TThreadID;
    FUiCalls: TUiCalls;
    FNcHot, FNcPressed: TCaptionButton;
    FConstraints: TSizeConstraints;
    { the window around the client area, as last seen neither minimized nor maximized }
    FFrameWidth, FFrameHeight: Integer;
    { the window takes a size CanResize has seen }
    FSizingWindow: Boolean;
    FCaption: string;
    FOnCreate: TNotifyEvent;
    FOnShow: TNotifyEvent;
    FOnClose: TNotifyEvent;
    FOnCloseQuery: TCloseQueryEvent;
    FOnDestroy, FOnHide, FOnActivate, FOnDeactivate: TNotifyEvent;
    FOnDropFiles: TDropFilesEvent;
    FClosed: Boolean;
    FCloseCount: Cardinal;
    { shown inside another window (ShowInside): on its overlay layer, no window of its own }
    FInsideHost: TWinControl;
    FModalInside: TModalInside;
    FStartPosition: TFormStartPosition;
    { where the window was made, when the form had not said (PlacedByWindows) }
    FFirstPlace: TPoint;
    FPlacedByWindows: Boolean;
    FDesignedLeft, FDesignedTop: Integer;
    { in a designer's area (PlaceInDesign): the Left and Top typed for the form, apart from where it is drawn }
    FInDesign: Boolean;
    FDesignLeft, FDesignTop: Single;
    FRememberState, FStateTried, FRestoreMaximized: Boolean;
    FShowActivated: Boolean;
    { shown without being activated: its first control takes the focus when it is }
    FFocusWhenActive: Boolean;
    { ActiveControl := nil was asked for: the form is shown with no control focused }
    FNoFirstFocus: Boolean;
    { the constructors and the form's file are done (FormBuilt): Visible shows and hides from here on. Before it, and
      while designed or saved, Visible is only a value (FShowWanted) }
    FBuilt: Boolean;
    FIsFormFileRead: Boolean;
    { destroyed, and its window with it: no other is made }
    FWindowGone: Boolean;
    { what Visible was set to (Show and Hide leave it: a form file is written with it) }
    FShowWanted: Boolean;
    { in Show, its window not on the screen yet }
    FShowing: Boolean;
    FBeforeShow: Boolean;
    { in another control, without a window of its own: OnShow has come }
    FShownInParent: Boolean;
    { Windows took it off the screen with its minimized owner, and brings it back with it }
    FHiddenWithOwner: Boolean;
    { hidden by the program meanwhile: it does not come back with its owner }
    FStaysHidden: Boolean;
    { Visible is a value of the design, or not to act on yet }
    function VisibleIsValue: Boolean;
    function HasStyleVisible: Boolean;
    procedure ShowInParent;
    procedure SetOnDropFiles(AValue: TDropFilesEvent);
    procedure AcceptDroppedFiles;
    function ShowModalInside(AHost: TWinControl): Integer;
    procedure BelongToActiveWindow;
    procedure StandOverOwner;
    { off the screen; the active one gives its owner the activation first }
    procedure HideWindow;
    { ShowModal between OnModalBegin and OnModalEnd; AActiveBefore: the window that is active again afterwards }
    function RunModal(AActiveBefore: HWND): Integer;
    procedure ModalLoop;
    procedure GiveOwnerBack;
    { whether a modal loop ends: closed, or ModalResult set and the question answered with yes (else it is 0 again and
      the form stays, as in Delphi) }
    function ModalEnded: Boolean;
    procedure SetNcHot(AButton: TCaptionButton);
    procedure SetNcPressed(AButton: TCaptionButton);
    function NcButton(AHit: WPARAM): TCaptionButton;
    function FrameThickness: Integer;
    function GetCaption: string;
    procedure SetCaption(const AValue: string);
    procedure CreateHandle;
  protected
    { the Caption is another one: a form that draws it itself shows it. UI thread }
    procedure CaptionChanged; virtual;
    { FormStyle has changed at run time (Delphi makes the window again): an MDI child leaves the MDI area }
    procedure FormStyleChanged(AOld: TFormStyle); virtual;
    { BorderStyle is another one: a form that draws its caption itself shows the buttons that go with it }
    procedure BorderStyleChanged; virtual;
    { a dialog draws its own title bar, as the main window does (Windows' caption is lower and its height is the
      system's, the same for every window): a top-level dialog frame (bsDialog). A form that draws a caption of its
      own another way says False }
    function WantsDialogTitleBar: Boolean; virtual;
  public
    { a dialog's own title bar (WantsDialogTitleBar), once, before it is first shown: the main window's (CSS
      TitleBar), the close button only. The form grows by the bar's height so its content keeps the room it was laid
      out in - called at showing, not when the window is made: a dialog may make its window before it sets its size
      (TDialog), and that size would leave the bar out. Show and ShowModal call it; a ShowModal that places the window
      first calls it before that }
    procedure EnsureDialogTitleBar;
    procedure SetConstraints(AValue: TSizeConstraints);
    function Constrained(AValue, AMin, AMax: Single): Single;
    procedure ConstraintsChanged(Sender: TObject);
    procedure GetSizeLimits(out AMinWidth, AMinHeight, AMaxWidth, AMaxHeight: Integer);
    procedure WindowSizeLimits(out AMin, AMax: TPoint);
    procedure LimitTracking(var AInfo: MINMAXINFO);
    procedure LimitPlacing(var APlace: WINDOWPOS);
    procedure AskPlacing(var APlace: WINDOWPOS);
  protected
    function WndProc(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AHandled: Boolean): LRESULT; override;
    { its place; in a designer's area the typed one, not where it is drawn }
    function GetFormLeft: Single;
    function GetFormTop: Single;
    procedure SetFormLeft(AValue: Single);
    procedure SetFormTop(AValue: Single);
    procedure Paint(ACanvas: TCanvas); overload; override;
    { shown or not: False until it is shown, and True shows it as Show does (Delphi) }
    function GetVisible: Boolean; override;
    procedure SetVisible(AValue: Boolean); override;
    procedure SetParent(AValue: TControl); override;
    { shown, though it may be off the screen with its minimized owner }
    function WindowShown: Boolean; override;
    { the last thing AfterConstruction does: a form its file or its constructor made Visible is shown }
    procedure FormBuilt; virtual;
    procedure DoCreate; virtual;
    { called once the form's file (LoadRegisteredForm) is applied, before OnCreate: ASizeFromFile is True when the
      file set the form's Width or Height. A form whose window holds more than the designed surface (an own caption
      bar inside the client) widens its size here, so the designed surface is what it keeps for its content }
    procedure FormFileApplied(ASizeFromFile: Boolean); virtual;
    { reads the form files of its class, once: the library's constructor of a class calls it when what the class makes
      itself is there (Delphi reads the .dfm in TForm.Create, before the lines after inherited of the application's
      constructor); a class that does not has it done after its constructors }
    procedure ReadFormFile;
    { CreateNew: there is no file to read }
    procedure SkipFormFile;
    { the form whose actions' shortcuts work here too, after this one's own (a window torn off a main form); nil: none }
    function ShortCutForm: TForm; virtual;
    { the window's styles and owner, from BorderStyle and FormStyle; override
      to change them (Delphi's CreateParams) }
    procedure CreateWindowParams(var AParams: TWindowParams); virtual;
    function PlacedByWindows: Boolean;
    { shown without taking the activation (ShowActivated = False) }
    procedure ShowInactive; virtual;
    { the window exists now (Handle) - not shown yet }
    procedure HandleCreated; virtual;
    { Delphi's, about the form's inside (Width and Height), as Constraints are: the limits a new size is held to,
      Constraints' to begin with (0: none) }
    procedure ConstrainedResize(var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer); virtual;
    { may the form have this size? NewWidth and NewHeight may be changed; False leaves the size as it is. Asked when the
      size is set and while the user drags an edge of the window - not when it is minimized, maximized or restored }
    function CanResize(var NewWidth, NewHeight: Integer): Boolean; virtual;
    procedure SizeAsked(var AWidth, AHeight: Single); override;
    { Left, Top, Width or Height set on a form with a window: the window moves
      (not unattended: that keeps it out of the mouse's reach) or takes the
      client size }
    procedure BoundsChanged(AMoved, AResized: Boolean); override;
    { the form was shown (OnShow) / hidden }
    procedure DoShow; virtual;
    { from the moment its window is put on the screen until OnShow is over: OnActivate and OnResize wait }
    function IsBeforeShow: Boolean;
    { OnShow is over: what waited for it }
    procedure ShowEnded; virtual;
    procedure TellSize; override;
    procedure SetFocus; override;
    procedure DoHide; virtual;
    { OnCloseQuery's answer (True without a handler) }
    function CloseAllowed: Boolean;
    { WM_CLOSE has come this far: whether the form closes. A form that has asked before it came here says True }
    function CloseMessageAllowed: Boolean; virtual;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { A form that lives inside another window in a frame, without a window of its own (an MDI child): Show, Hide and
      Close ask these first - True: what holds the form did it, the form's own window is left alone. False by
      default. }
    function ShowHosted: Boolean; virtual;
    function HideHosted: Boolean; virtual;
    function CloseHosted: Boolean; virtual;

  public
    { shown with no control focused (ActiveControl := nil sets it) }
    property NoFirstFocus: Boolean read FNoFirstFocus write FNoFirstFocus;
    { UI work from any thread, tied to this form's life (Vcl.UiThread): a value wanted back from the UI -
      RunOnUiAndWait, else RunOnUi; long work - RunInBackground (its AWork may use the form: freed, it waits for it) }
    procedure RunOnUi(const AProc: TProc);
    function RunOnUiAndWait<T>(const AFunc: TFunc<T>; const ADefault: T): T;
    procedure RunInBackground(const AWork: TProc<ICancellationToken>; const ADone: TProc = nil;
      const AError: TProc<Exception> = nil);

    { a window to live in (VCL's ParentWindow; a state, not published): called
      before the window is made, the form is a child window of it - no frame,
      Left and Top in its client area (an IDE's designer in an editor tab) }
    procedure EmbedIn(AWindow: HWND);
    function EmbeddedIn: HWND;
    { the space kept free inside the form's edges, around the aligned children (Delphi's BorderWidth) }
    function EdgeWidth: Integer; virtual;
    { the same for each edge, the form's Padding with it }
    function EdgeSpace: TRectF; virtual;
    { AMargins of a title bar that is one of the aligned children: it stays at the window's edges, and the free space
      begins below it }
    function BarMargins(const AMargins: TRectF): TRectF;
    { controls are put on every form, whatever its ControlStyle says }
    function AcceptsControls: Boolean; override;
    function AutomationKind: TAutomationKind; override;
    function AutomationName: string; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure AfterConstruction; override;
    procedure Show;
    procedure Hide;
    procedure Close;
    { Shown inside AHost - drawn on its overlay layer at ALeft, ATop (AHost's units), the mouse and keys through
      AHost - instead of in a window of its own: a menu, a drop-down, a dialog as GPUI shows them, so the
      activation stays where it is (no flicker, no focus taken). False when it already has a window. Hide
      (or Close) takes it off. }
    function ShowInside(AHost: TWinControl; ALeft, ATop: Single): Boolean;
    function ShownInside: Boolean;
    { Where ShowModal shows it: miWindow (the default) - a window of its own, every dialog alike (its size decided
      nothing: a dialog of 480 x 320 or less used to open inside the window, one a little larger in a window - two
      looks for the same kind of thing, 2026-12-20); miInside - inside the active window, a dimmed window behind it,
      when there is room (the form asks for it). }
    property ModalInside: TModalInside read FModalInside write FModalInside;
    { the window ShowModal would show it inside (ModalInside, its size, the active window's room), or nil }
    function ModalHost: TWinControl;
    { Enter goes to the default button and Esc to the cancel button; Esc nothing took ends a modal form with mrCancel }
    function DialogKey(AKey: Word): Boolean; override;
    { the control in this form that has the focus, or nil; for a form shown inside another window too }
    function FocusedInForm: TControl;
    { FinishEdit of the focused control and of those around it, up to this form: what is being typed is the value then,
      though the focus stays. A default button asks for it before its OnClick; a Save on a toolbar or a shortcut may ask
      too. False: something typed is not a value - do nothing with the form yet }
    function FinishFocusedEdit: Boolean;
    { What is in the focused field was just saved: Esc goes back to this and not to what was there before
      (TControl.KeepEdit) }
    procedure KeepFocusedEdit;
    procedure UnusedEscape; override;
    { Esc is for the program's handlers first, and ends a modal form when they leave it (UnusedEscape); False: at once }
    function LooksAtEscape: Boolean; virtual;
    procedure DropTypedWhenCancelled;
    { it closes, or its modal loop ends, with nothing accepted }
    function Cancelled: Boolean;
    { asked once before a modal form ends, whatever ends it (a button, Esc, its x): OnCloseQuery's answer. ModalResult
      is what it would end with }
    function ModalCloseQuery: Boolean; virtual;
    { show it and wait - the application's other windows disabled - until
      ModalResult is set or the form closes (then mrCancel); the form is hidden
      again, not freed.
      A form that names no owner (PopupMode pmNone) belongs to the window that was active while it is shown: it stays
      above it, and that window is the front one again when it ends. Delphi's pmNone takes the main form, which then
      came in front of the dialog the form was opened from; this is its pmAuto }
    function ShowModal: Integer; virtual;
    { a non-zero value ends ShowModal with it (mrOk ... = IDOK ...) }
    property ModalResult: Integer read FModalResult write FModalResult;
    property Modal: Boolean read FModal;
    { Paint synchronously into a 32-bit BMP file (for tests and documentation). }
    { The form's picture as a file, covered or not. .png: transparent outside the rounded corners Windows 11 cuts the
      window to; another name: a bitmap of the client area, square. AWholeWindow (.png only): the title bar and frame
      too, as the window is seen. Unlike Delphi: no GetFormImage, the picture is saved to a file. }
    procedure SaveScreenshot(const AFileName: string; AWholeWindow: Boolean = False); overload;
    { a part of the client area (client pixels) as a .png file: Form.SaveScreenshot('top.png', Rect(0, 0, 400, 60)) }
    procedure SaveScreenshot(const AFileName: string; const AArea: TRect); overload;
    { one control of the form, where it is on it, as a .png file. Warning: it must be showing (its page the active one):
      the picture is of the screen, not of the control alone }
    procedure SaveScreenshot(const AFileName: string; AControl: Vcl.Base.Controls.TControl); overload;
    { The form's own title bar (a TTitleBar child), or nil: then Windows draws one. }
    function TitleBar: TTitleBar;
    { The window's place (position, size, maximized, at its DPI) in
      Application.Paths.StateFile (state.json) under StateKey. RememberState does it
      on its own: restored before the first Show, saved on close. }
    function StateKey: string; virtual;
    { the window exists (it is not shown) }
    procedure HandleNeeded;
    procedure SaveState;
    function RestoreState: Boolean;
    property Closed: Boolean read FClosed;
    { How many times this form was told to close, whether it did or not. What closes a form after a handler compares it
      with the number from before, so that OnCloseQuery is not asked a second time. }
    property CloseCount: Cardinal read FCloseCount;
    { a designer's area (the IDE's form designer) draws the form at ALeft, ATop of it: its Left and Top (the
      published ones: the inspector's, the form file's) stay what they were - a scrolled area changes nothing }
    procedure PlaceInDesign(ALeft, ATop: Single);
  published
    { the window's place (screen pixels, 0, 0 Windows'); in a designer's area the typed one, not where it is drawn }
    property Left: Single read GetFormLeft write SetFormLeft;
    property Top: Single read GetFormTop write SetFormTop;
    { a form starts hidden: Show, ShowModal, Application.Run - or True here - show it }
    property Visible default False;
    { the text of the title bar, and the taskbar's for the main form }
    property Caption: string read GetCaption write SetCaption;
    { the smallest and largest Width and Height (0 = none): neither dragging nor code goes past them }
    property Constraints: TSizeConstraints read FConstraints write SetConstraints;
    { True: its size and place are kept between runs }
    property RememberState: Boolean read FRememberState write FRememberState default False;
    { the frame: bsSizeable resizes, bsDialog is a fixed dialog frame, bsNone none }
    property BorderStyle: TFormBorderStyle read FBorderStyle write SetBorderStyle default bsSizeable;
    { fsStayOnTop keeps it above other windows; fsMDIForm and fsMDIChild are MDI }
    property FormStyle: TFormStyle read FFormStyle write SetFormStyle default fsNormal;
    { False: Show and ShowModal show it above the other windows without activating it - the window the user types in keeps
      the keys (progress of work started elsewhere). A click activates it as any window, and its first control takes the
      focus then. A form shown maximized is activated all the same (Windows') }
    property ShowActivated: Boolean read FShowActivated write FShowActivated default True;
    { where it first appears (Delphi's Position): spDefault, spDesigned, spScreenCenter }
    property StartPosition: TFormStartPosition read FStartPosition write FStartPosition default spDefault;
    { the screen place (pixels) for spDesigned }
    property DesignedLeft: Integer read FDesignedLeft write FDesignedLeft default 0;
    { the screen place (pixels, the top) for spDesigned }
    property DesignedTop: Integer read FDesignedTop write FDesignedTop default 0;
    { once, when the form is made and its controls are loaded: set the form up here }
    property OnCreate: TNotifyEvent read FOnCreate write FOnCreate;
    { each time the form is about to be shown }
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
    { before closing: set CanClose False to stay open }
    property OnCloseQuery: TCloseQueryEvent read FOnCloseQuery write FOnCloseQuery;
    { as the form is freed: free here what OnCreate made }
    property OnDestroy: TNotifyEvent read FOnDestroy write FOnDestroy;
    { when the form is hidden }
    property OnHide: TNotifyEvent read FOnHide write FOnHide;
    { the window became the active one (OnDeactivate: another window did) }
    property OnActivate: TNotifyEvent read FOnActivate write FOnActivate;
    { another window became the active one }
    property OnDeactivate: TNotifyEvent read FOnDeactivate write FOnDeactivate;
    { files dropped on it (from Explorer): with a handler the window takes drops, without one it does not }
    property OnDropFiles: TDropFilesEvent read FOnDropFiles write SetOnDropFiles;
  end;
  TFormClass = class of TForm;

  TCaptionButtonKind = (cbMinimize, cbMaximize, cbClose);

  { A window button of a TTitleBar: a control like any other - CSS
    (CaptionButton, .minimize .maximize .close, :hover :active), a UI
    Automation button - drawn with the system's icon font. Windows sees it as
    the minimize, maximize (snap layouts on Windows 11) or close button. }
  TCaptionButton = class(TControl)
  private
    FKind: TCaptionButtonKind;
    FHot, FPressed: Boolean;
  protected
    procedure Paint(ACanvas: TCanvas); override;
  public
    constructor CreateKind(AOwner: TComponent; AKind: TCaptionButtonKind);
    function StyleStates: TStyleStates; override;
    function AutomationKind: TAutomationKind; override;
    function AutomationName: string; override;
    function AutomationCanInvoke: Boolean; override;
    procedure AutomationInvoke; override;
    { minimize; maximize or restore; close }
    procedure Perform;
    property Kind: TCaptionButtonKind read FKind;
  end;

  { The form's title bar, drawn by the form: put one on a form (Align top) and
    the form's client area takes the whole window. Controls placed in it sit
    in the caption area (a search box, tabs); where there is none, the bar
    drags the window, a double click maximizes, a right click opens the system
    menu. A control with an Align takes the room between the icon and the side
    controls or window buttons, and nothing under them: a TTabControl with
    Align alClient needs no width. The caption is drawn in what the aligned
    controls leave, not at all beside one that fills the room (alClient, alTop,
    alBottom); Form.Caption stays the window's name on the taskbar. CSS:
    TitleBar (height, background), TitleBar::caption (the form's caption),
    CaptionButton. }
  TTitleBar = class(TControl)
  private
    FButtons: array[TCaptionButtonKind] of TCaptionButton;
    FShowIcon: Boolean;
    FIcon: TPicture;
    FIconDpi: Cardinal;
    { what the application stands before the window's buttons (AddSideControl), the last nearest to them, and the
      order value of each }
    FSideControls: TList<TControl>;
    FSideOrders: TList<Integer>;
    { where they begin: the caption ends before it. The left of the window's buttons without any }
    FContentRight: Single;
    procedure SetShowIcon(AValue: Boolean);
    { the icon read at the window's DPI, again when that changed }
    procedure LoadIcon;
    { narrows the caption's room to what the aligned controls leave; False when one fills it }
    function CaptionRoom(var ALeft, ARight: Single): Boolean;
  protected
    { the room of the aligned controls: after the icon, before the side controls and the window's buttons }
    function AlignRect: TRectF; override;
    { at the window's edge: the form's EdgeWidth is below it }
    function AlignMargins: TRectF; override;
    procedure Paint(ACanvas: TCanvas); override;
    procedure LayoutChildren; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    { the program's icon (MAINICON) at the bar's start, as Windows' title bars have it: where the caption starts }
    function PaintIcon(ACanvas: TCanvas): Single;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the program's icon before the caption (default True; none when the program has no MAINICON) }
    property ShowIcon: Boolean read FShowIcon write SetShowIcon;
    { the icon's place (DIP, bar coordinates): a click there opens the window's menu, as on Windows' own }
    function IconRect: TRectF;
    function AutomationKind: TAutomationKind; override;
    function AutomationName: string; override;
    { what Windows should do at a point of the bar (DIP, bar coordinates):
      HTCAPTION, HTCLIENT (a control that takes input), HTMINBUTTON,
      HTMAXBUTTON, HTCLOSE }
    function HitTest(X, Y: Single): LRESULT;
    function Button(AKind: TCaptionButtonKind): TCaptionButton;
    { stands a control of the application (the buttons of the language and the theme) before the window's buttons,
      at its own size and in the middle of the bar's height; the bar keeps it there, and the caption ends before it.
      One that is not visible takes no room. When the bar is too narrow for the caption's start and them, they are
      all put outside it and come back when it is wider. AOrder: among several the larger stands nearer to the
      window's buttons, equal ones as they were added. After its width was changed call SideControlChanged: the
      bar does not hear of it (it does of Visible) }
    procedure AddSideControl(AControl: TControl; AOrder: Integer = 0);
    procedure SideControlChanged;
    { where the caption has to end (DIP, bar coordinates): the left of the side controls, or of the window's
      buttons }
    function ContentRight: Single;
  end;

  { A button placed on a title bar (a search, a tool, a menu of the application's own): a caption, pressed with the
    mouse or Enter and Space. How it looks is CSS, type selector TitleBarButton (with :hover, :active, classes). }
  TTitleBarButton = class(TControl)
  private
    FCaption: string;
    FHot, FPressed: Boolean;
    function GetCaption: string;
    procedure SetCaption(const AValue: string);
  protected
    procedure Paint(ACanvas: TCanvas); override;
    function TextBaseline: Single; override;
    procedure MouseDown(X, Y: Single; AShift: TShiftState); override;
    procedure MouseUp(X, Y: Single; AShift: TShiftState); override;
    procedure MouseMove(X, Y: Single; AShift: TShiftState); override;
    procedure MouseLeave; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure FocusChanged(AFocused: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    function StyleStates: TStyleStates; override;
    function AutomationKind: TAutomationKind; override;
    function AutomationName: string; override;
    function AutomationCanInvoke: Boolean; override;
    procedure AutomationInvoke; override;
  published
    property Caption: string read GetCaption write SetCaption;
  end;

  TExceptionEvent = procedure(Sender: TObject; E: Exception) of object;
  { another start of the application handed over its command line }
  TInstanceEvent = procedure(Sender: TObject; const AArgs: TStringArray; const ADirectory: string) of object;
  { work that needs administrator rights: runs in an elevated copy of the
    application, gets the arguments RunElevated was given, returns an exit code }
  TElevatedTask = reference to function(const AArgs: TStringArray): Integer;
  EElevationCancelled = class(Exception);
  EElevatedTaskError = class(Exception);

  { The application host: one per process, see Application. }
  { Every message the application loop takes, before it is dispatched: Handled
    := True keeps it from its window (Delphi's Application.OnMessage). }
  TMessageEvent = procedure(var Msg: MSG; var Handled: Boolean) of object;
  { The queue is empty: Done := False to be called again at once (Delphi's OnIdle). }
  TIdleEvent = procedure(Sender: TObject; var Done: Boolean) of object;
  { A key went down (with or without Ctrl, Alt, Shift) before the focused
    control sees it: Handled := True takes it - a command's or menu's shortcut
    (Delphi's OnShortCut). Runs after OnMessage. }
  TShortCutEvent = procedure(AKey: Word; AShift: TShiftState; var AHandled: Boolean) of object;

  { The application's events for any number of listeners (Delphi's
    TApplicationEvents): each instance gets them, in creation order, after
    Application's own. A Handled stops the message or key from going further. }
  TApplicationEvents = class(TComponent)
  private
    FOnMessage: TMessageEvent;
    FOnIdle: TIdleEvent;
    FOnException: TExceptionEvent;
    FOnActivate: TNotifyEvent;
    FOnDeactivate: TNotifyEvent;
    FOnShortCut: TShortCutEvent;
    FOnModalBegin: TNotifyEvent;
    FOnModalEnd: TNotifyEvent;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    { the first modal window is about to open / the last one closed (TApplication.OnModalBegin) }
    property OnModalBegin: TNotifyEvent read FOnModalBegin write FOnModalBegin;
    property OnModalEnd: TNotifyEvent read FOnModalEnd write FOnModalEnd;
    property OnMessage: TMessageEvent read FOnMessage write FOnMessage;
    property OnIdle: TIdleEvent read FOnIdle write FOnIdle;
    property OnException: TExceptionEvent read FOnException write FOnException;
    { the application became the active one / another application did }
    property OnActivate: TNotifyEvent read FOnActivate write FOnActivate;
    property OnDeactivate: TNotifyEvent read FOnDeactivate write FOnDeactivate;
    property OnShortCut: TShortCutEvent read FOnShortCut write FOnShortCut;
  end;

  { Delphi's Application.HookMainWindow: a hook sees the main form's window messages before the form does.
    True: taken - the form does not get the message, and Message.Result is what its sender gets }
  TWindowHook = function(var Message: System.Internal.SharedTypes.TMessage): Boolean of object;

  { Delphi's: what DisableTaskWindows disabled, for EnableTaskWindows }
  TTaskWindowList = Pointer;

  TApplication = class(TComponent)
  private
    FWindowHooks: array of TWindowHook;
    { the main form's message through the hooks, in the order they were added; True: one took it }
    function CallWindowHooks(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AResult: LRESULT): Boolean;
  private
    FOnShortCut: TShortCutEvent;
    FOnActivate: TNotifyEvent;
    FOnDeactivate: TNotifyEvent;
    FActive: Boolean;
    { WM_ACTIVATEAPP reached the main form }
    procedure ActiveChanged(AActive: Boolean);
    { a key down through OnShortCut; True: taken }
    function IsShortCut(const M: MSG): Boolean;
  private
    FModalLevel: Integer;
    FOnModalBegin: TNotifyEvent;
    FOnModalEnd: TNotifyEvent;
    { OnModalBegin or OnModalEnd: the application's own, then the TApplicationEvents' }
    procedure TellModal(ABegins: Boolean);
  private
    FOnMessage: TMessageEvent;
    FOnIdle: TIdleEvent;
    FMainForm: TForm;
    { the class of the main form while CreateForm makes it }
    FMakingMainForm: TClass;
    FTerminated: Boolean;
    FOnException: TExceptionEvent;
    FLastError: string;
    FUnattended: Boolean;
    FKeyEntry: Boolean;
    FFieldKeys: TFieldKeys;
    FCommandsDoNotFinish: Boolean;
    FIgnoredInput: Integer;
    FInitialized: Boolean;
    FAppId: string;
    FSettingsStores: TObjectList<TSettingsStore>;
    FSecrets: TSecrets;
    FMaxInstances: Integer;
    FInstanceMutex: HANDLE;
    FInstanceWindow: HWND;
    FOnSecondInstance: TInstanceEvent;
    FOnColorSchemeChanged: TNotifyEvent;
    FTasks: TStringList;
    function GetColorScheme: TColorScheme;
    procedure SetColorScheme(AValue: TColorScheme);
    procedure WakeMain(Sender: TObject);
    function GetFinishBeforeCommands: Boolean;
    function GetFieldKeys: TFieldKeys;
    procedure SetFinishBeforeCommands(AValue: Boolean);
    procedure SetUnattended(AValue: Boolean);
    function GetTitle: string;
    procedure SetTitle(const AValue: string);
    function GetCompany: string;
    procedure SetCompany(const AValue: string);
    function GetAppId: string;
    procedure SetAppId(const AValue: string);
    function GetPaths: TAppPaths;
    function GetSettingsLocations: TSettingsLocationsClass;
    function GetSecrets: TSecrets;
    function GetConfig: TAppConfig;
    function GetExeName: string;
    function GetExePath: string;
    procedure SetMaxInstances(AValue: Integer);
    procedure CheckIdentityFree;
    procedure EnforceInstances;
    function AcquireInstance: Boolean;
    procedure HandOver;
    function RunElevatedRequest: Boolean;
    function RunTask(const AName: string; const AArgs: TStringArray): Integer;
    { one message through OnMessage, translation and dispatch; False: WM_QUIT }
    function HandleOne(var M: MSG): Boolean;
    function DispatchOne(var M: MSG): Boolean;
    procedure Idle;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    destructor Destroy; override;
    { Before Initialize: Title, Company, AppUserModelID, MaxInstances and the
      elevated tasks. }
    procedure Initialize;
    { a form, or a data module (Delphi's): the first form made is the main form }
    procedure CreateForm(AClass: TComponentClass; out AReference);
    procedure Run;
    procedure Terminate;
    { Pump messages until AUntil returns True or ATimeoutMs passes. Returns AUntil's result. }
    function PumpUntil(const AUntil: TFunc<Boolean>; ATimeoutMs: Cardinal): Boolean;
    procedure ProcessMessages;
    procedure HandleException(E: Exception);
    { Delphi's: the error window for E, whoever listens to OnException - a handler of that calls it after its own work.
      Unattended nobody would see it: E goes to the exception report then }
    procedure ShowException(E: Exception);
    { the form whose closing ends Run: CreateForm's first, or one set with SetMainForm (a form made with CreateNew) }
    property MainForm: TForm read FMainForm;
    procedure SetMainForm(AForm: TForm);
    { Delphi's: AHook sees every message of the main form's window first (Delphi: of the application's hidden
      window - the platform has none, the main form is the application's window). A hook stays until unhooked }
    procedure HookMainWindow(AHook: TWindowHook);
    procedure UnhookMainWindow(AHook: TWindowHook);
    property Terminated: Boolean read FTerminated;
    property LastError: string read FLastError;
    { see TMessageEvent, TIdleEvent }
    property OnMessage: TMessageEvent read FOnMessage write FOnMessage;
    property OnIdle: TIdleEvent read FOnIdle write FOnIdle;
    { Handle one message, or be idle (and wait) when there is none }
    procedure HandleMessage;
    property OnException: TExceptionEvent read FOnException write FOnException;
    property OnShortCut: TShortCutEvent read FOnShortCut write FOnShortCut;
    property OnActivate: TNotifyEvent read FOnActivate write FOnActivate;
    property OnDeactivate: TNotifyEvent read FOnDeactivate write FOnDeactivate;
    { the application is the active one (one of its windows has the focus) }
    property Active: Boolean read FActive;
    { Delphi's: around everything modal the application shows - ShowModal, the message boxes and the Windows dialogs
      here call the two themselves; code that shows a modal window of its own calls ModalStarted before it and
      ModalFinished in a finally. Only the main thread's count }
    procedure ModalStarted;
    procedure ModalFinished;
    { how many are open, one over the other }
    property ModalLevel: Integer read FModalLevel;
    { before the first modal window opens and after the last one closed: one opened over another tells nothing. An
      OnModalEnd follows every OnModalBegin, when ShowModal raises too. A handler may show a modal window itself: it
      counts as opened over the one it was called for }
    property OnModalBegin: TNotifyEvent read FOnModalBegin write FOnModalBegin;
    property OnModalEnd: TNotifyEvent read FOnModalEnd write FOnModalEnd;
    { Unattended runs (self-tests, tools): forms never take the foreground and
      sit outside the visible desktop, so they neither steal the user's focus
      nor receive the user's keyboard and mouse; input that still arrives from
      a device (or SendInput) is dropped and counted in IgnoredInput. Input a
      program posts to the window (PostMessage) is processed as usual. Set it
      before the first form is shown. }
    property Unattended: Boolean read FUnattended write SetUnattended;
    { Data entry by the keyboard, for every form of the program that does not say otherwise itself
      (Vcl.Forms.TCustomForm.KeyEntry): Enter goes to the next field, Up and Down to the one above and below, Esc puts
      back what was typed. Off; a new project's program turns it on.
      Unlike Delphi: when on, Enter does not press the Default button but goes to the next field (the button comes
      after the last one). }
    property KeyEntry: Boolean read FKeyEntry write FKeyEntry;
    { The program's own keys while a field is being filled in, on every form (Vcl.FieldKeys). A form's own come first
      (Vcl.Forms.TCustomForm.FieldKeys), then these, then the shortcuts of actions and the keys of the field }
    property FieldKeys: TFieldKeys read GetFieldKeys;
    { A shortcut, a tool button and a menu item make what is being typed the value before they run, and do not run when
      it is none, on every form: OnClick then sees what is on the screen, not the value before it (Delphi's sees the
      old one). The focus, the selection and the caret stay. True as made; one button, item, action or command is left
      out with its FinishesEdit. Not for a click made by a timer: the person is still typing }
    property FinishBeforeCommands: Boolean read GetFinishBeforeCommands
      write SetFinishBeforeCommands;
    property IgnoredInput: Integer read FIgnoredInput;

    { --- identity and files --- }
    { the application's name (default: the executable's) and its publisher;
      they name its folders (Paths) }
    property Title: string read GetTitle write SetTitle;
    property Company: string read GetCompany write SetCompany;
    { Windows' identity of the application (taskbar grouping, notifications):
      default Company.Title without spaces }
    property AppUserModelID: string read GetAppId write SetAppId;
    property Paths: TAppPaths read GetPaths;
    { let the user choose where the settings files are (Check, Change: System.Settings); Paths.SettingsLocation and
      Paths.SettingsFolder say where they are }
    property SettingsLocations: TSettingsLocationsClass read GetSettingsLocations;
    { the executable: its full file name, and its folder (with the trailing backslash, ExtractFilePath's form) }
    property ExeName: string read GetExeName;
    property ExePath: string read GetExePath;
    { ARelative against the executable's folder (an absolute name is kept): FullPath('data\x.db'), FullPath('..\lib') }
    function FullPath(const ARelative: string): string;
    { the application's own values by name, no class and no .ini: Config.ReadInteger('Window.Width', 800),
      Config.WriteString('Server.Url', ...). Saved at once in Paths.Config\config.json (see TAppConfig). }
    property Config: TAppConfig read GetConfig;
    { Settings are any object: its published properties, read and written
      by RTTI ([Persistent('key')], [Transient], [Secret]; see System.Settings).
      LoadSettings reads the layers into ATarget (its current values are the
      defaults) and keeps watching the user's file; SaveSettings writes what
      the user changed. The application does not own ATarget.
      Warning: call ForgetSettings before ATarget is freed while the application runs on, or the settings watched for
      it are written into freed memory. A component is forgotten by itself. }
    function LoadSettings(ATarget: TObject; const AMigration: TSettingsMigration = nil): TSettingsStore;
    procedure SaveSettings(ATarget: TObject);
    { The settings LoadSettings reads and watches for ATarget; nil for an object that was not loaded. }
    function SettingsOf(ATarget: TObject): TSettingsStore;
    { Ends what LoadSettings began: the settings of ATarget are no longer watched, and its TSettingsStore is freed.
      Saves nothing. Does nothing for an object that was not loaded, and never reads ATarget: it may be freed already. }
    procedure ForgetSettings(ATarget: TObject);
    { a settings file another instance or an editor changed: read again
      (the forms call it when the application becomes active) }
    procedure CheckSettingsChanged;
    { passwords and tokens: the Windows Credential Manager }
    property Secrets: TSecrets read GetSecrets;

    { --- command line --- }
    { Fill AOptions from the command line (System.CommandLine: GNU syntax,
      options declared as published properties with attributes). False when
      the application should end: --help was asked for (the help is printed,
      exit code 0) or the command line is wrong (the errors and a hint are
      printed, exit code 2). Printing goes to the console the application
      was started from, if any. Tool runs (--selftest, --formcheck) keep the
      defaults. }
    function ParseCommandLine(AOptions: TObject): Boolean;

    { --- instances --- }
    { how many copies may run at once in this Windows session: 0 any number,
      1 a single one, N up to N. A start beyond it hands its command line to a
      running copy (OnSecondInstance there, then that copy comes to the front)
      and ends. Tool runs (--formcheck, --selftest) do not count. }
    property MaxInstances: Integer read FMaxInstances write SetMaxInstances;

    { --- light and dark --- }
    { csSystem follows Windows (Settings > Personalization > Colors), csLight
      and csDark force one. CSS picks with light-dark(a, b) and
      @media (prefers-color-scheme: dark); every form is drawn again and its
      frame follows. }
    property ColorScheme: TColorScheme read GetColorScheme write SetColorScheme;
    { the scheme in effect changed: set, or Windows' setting changed under csSystem }
    property OnColorSchemeChanged: TNotifyEvent read FOnColorSchemeChanged write FOnColorSchemeChanged;
    { redraw every form with the current styles (after SetAppStyleText, ...) }
    procedure RestyleForms;
    property OnSecondInstance: TInstanceEvent read FOnSecondInstance write FOnSecondInstance;

    { --- administrator rights --- }
    function IsElevated: Boolean;
    { Register before Initialize: an elevated copy of the application starts
      with the task's name and runs only that task. }
    procedure RegisterElevatedTask(const AName: string; const ATask: TElevatedTask);
    { Run a registered task with administrator rights: Windows asks the user
      (UAC), an elevated copy of the application runs the task, and its result
      comes back; the UI keeps painting meanwhile. Already elevated: runs here.
      EElevationCancelled when the user says no, EElevatedTaskError with the
      task's message when it raised. }
    function RunElevated(const AName: string; const AArgs: array of string): Integer;
  end;

const
  { the string resource of the program's title (lumi build makes it from .lumiproj "title"; TApplication.Title) }
  ApplicationTitleString = TAppInfo.TitleResource;
  WM_UI_CALL = WM_APP + 2;
  { TThread.Synchronize / Queue and the unleashed `sync` statement need the
    main thread to call CheckSynchronize; this message wakes it up. }
  WM_UI_SYNC = WM_APP + 3;

var
  Application: TApplication;
  { the actions' updates, on idle after OnIdle (Done still True): the VCL's forms' (Vcl.WinForms) }
  ActionIdleHook: procedure = nil;
  { the user pressed a key or a button, or turned the wheel, in AWindow (NoticeUserInput); before the window hears of
    it. The dialogs that close by themselves stop counting then (Vcl.Forms) }
  UserInputHook: procedure(AWindow: HWND) = nil;

{ A message a loop took out of the queue: when it is the user at work (IsUserPress), UserInputHook hears of it. Application's loop calls it; a loop
  that takes the messages itself (a menu's) does too. }
procedure NoticeUserInput(const AMsg: MSG);

{ The form whose window AControl is drawn into, or nil. For a form shown inside another it is the outer one: use
  FormAround for the form that holds the control. }
function GetParentForm(AControl: TControl): TForm;

{ The nearest form that holds AControl (or is it), or nil. Any platform form, a Vcl.Base.Forms.TForm too. }
function FormAround(AControl: TControl): TForm;

{ Delphi's: disable this thread's other top-level windows (those visible and enabled now; not AActiveWindow), as
  a modal window does while it is shown - ShowModal itself uses these. The result goes to EnableTaskWindows,
  which enables them again and frees the list }
function DisableTaskWindows(AActiveWindow: HWND): TTaskWindowList;
procedure EnableTaskWindows(AWindowList: TTaskWindowList);

{ The platform form whose window AWnd is (this program's, this thread's), or nil. }
function FormOfWindow(AWnd: HWND): TForm;

var
  { Vcl.Forms': runs the entry of the field keys (TApplication.FieldKeys and the forms' own) for the focused field }
  FieldKeyPresser: function(AForm: TForm; AShortCut: TShortCut; ARepeated: Boolean): Boolean;

{ The innermost form ShowModal shows on this thread in a window of its own, or nil. Known without an active window
  too (another program is in front, or the run is unattended). }
function InnermostModalForm: TForm;

{ The window of this thread the user was last in, while another program is in front (GetActiveWindow is 0 then). 0: it
  is gone or hidden, or there was none. }
function LastActiveWindow: HWND;

{ The window a dialog opened now belongs to, for the ones Windows shows (MessageBoxW, a file dialog) as for a modal form:
  the active one, or the one a popup that is active belongs to; while another program is in front, the innermost modal
  form, else LastActiveWindow, else the main form, else the topmost form that can be used. A minimized one is passed by.
  A dialog that belongs to none goes behind the program's windows, and MessageBoxW leaves them all to be used. 0: there
  is none that is seen. }
function DialogOwnerWindow: HWND;

{ The topmost of this thread's visible platform forms whose client area holds AScreenRect (screen pixels)
  whole, or nil: where something can be shown inside (an overlay). Not by the mouse's place: a window out of
  the mouse's reach (an unattended run) counts too. }
function FormAtRect(const AScreenRect: TRect): TForm;

{ A visible child window of AHost's window (an embedded form: the IDE's designer) over AScreenRect (screen
  pixels): something drawn on AHost's overlay layer there would be under it - show it in a window instead. }
function ChildWindowOver(AHost: TWinControl; const AScreenRect: TRect): Boolean;

{ Run AProc on the UI thread of the main form; returns immediately. }
procedure Queue(const AProc: TProc);

{ An exception told plainly: what went wrong (by its class, in the user's words), then its message }
function ErrorCause(E: TObject; AAddress: Pointer = nil): string;
{ A code address as "File.pas line N (Routine)", from the program's line information; '' without it }
function ErrorPlace(AAddress: CodePointer): string;
{ A code address without line information: its module and the nearest routine the module exports below it -
  "vcl.fpl: UI.CONTROLS$_$TCONTROL_$__$$_GETLEFT$$SINGLE + $12" (a package exports all of them); '' when
  that is not found }
function ErrorSymbol(AAddress: CodePointer): string;
{ The error window (not Delphi's bare address box): the cause, where it happened, the call stack under
  Details, a Copy button. AFatal: only Close (the program ends); else Continue or Quit. True: continue }
function ShowErrorReport(E: TObject; AAddress: CodePointer; AFrameCount: Integer; AFrames: PCodePointer;
  AFatal: Boolean): Boolean;

type
  TErrorReportProc = reference to procedure(const AReport: string);

var
  { one more button on the error window, for a program that takes reports of its errors: what it says, and what it does with
    the window's text. The window stays open. Without them there is no such button }
  ErrorReportCaption: TFunc<string>;
  ErrorReportAction: TErrorReportProc;

{ E keeps a command from running: the field being typed into refuses its value. AHint says how to take that back. The
  error window adds it; E.Message stays as it is. An OnException that shows a window of its own can ask for it with
  RefusalHint: '' for any other error }
procedure SetRefusalHint(E: TObject; const AHint: string);
function RefusalHint(E: TObject): string;

var
  { nil: the user answers }
  ModalTester: TModalTester = nil;

{ ModalTester, or nil in a thread that is not the main one }
function CurrentModalTester: TModalTester;
{ A message box of Windows' goes to ModalTester: True, with the IDxxx in AResult. False: there is none, the box is to
  open. AStyle: MB_xxx }
function TesterAnswersBox(const AText, ACaption: string; AStyle: Cardinal; out AResult: Integer): Boolean;

{ Unattended runs: what happened to the foreground (for self-test reports). }
function UnattendedDiagnostics: string;

type
  { True while a window of the program's own (a menu or a drop-down) has the foreground for the moment }
  TPopupOpenQuery = function: Boolean;

{ A component library's popups: while one is open a form keeps its active look - the popup takes the
  foreground, and the frame turning inactive and back on every menu was a flicker }
procedure RegisterPopupOpenQuery(AQuery: TPopupOpenQuery);

implementation

uses
  System.Math,
  System.Lang,  { the window buttons' names, in the language shown }
  Win32.System.SystemServices, Win32.System.Power, Win32.UI.Shell, Win32.Security, Win32.System.DataExchange, Win32.Graphics.Dwm, Win32.System.Console, Win32.Storage.FileSystem, System.CommandLine,
  Win32.UI.HiDpi, Win32.UI.Input, Win32.UI.Input.KeyboardAndMouse, Win32.UI.Accessibility, Win32.System.Com, Win32.System.Threading, Win32.Graphics.Gdi, Win32.Storage.Xps, Win32.System.LibraryLoader, Win32.System.Registry, Win32.Macros, Vcl.FormFile, Vcl.ActionList,
  Vcl.Automation,  { linked with every form: answers UI Automation clients }
  Win32.UI.Controls, Win32.System.Diagnostics.Debug, Vcl.Clipbrd, System.DialogOwner, System.ExceptionReport, System.StackWalk, Vcl.FormPicture;

resourcestring
  SErrorTitle = '오류';
  SErrorWhere = '위치: %s';
  SErrorNoPlace = '위치: 줄 정보가 없는 코드 (%s)';
  SErrorNoDebugInfo = '디버그 정보 없이 빌드됨: %s';
  SErrorContinue = '계속';
  SErrorQuit = '프로그램 끝내기';
  SErrorClose = '닫기';
  SErrorCopy = '복사';
  SErrorColumnFile = '파일';
  SErrorColumnLine = '줄';
  SErrorColumnRoutine = '메서드';
  SErrorNilObject = '만들지 않았거나(nil) 이미 해제한 객체를 썼습니다.';
  SErrorBadMemory = '해제된 메모리나 잘못된 주소를 읽거나 썼습니다.';
  SErrorDoubleFree = '이미 해제한 객체를 다시 해제했습니다.';
  SErrorBadCast = '객체를 맞지 않는 클래스로 바꾸려 했습니다(as).';
  SErrorConvert = '글자를 숫자나 날짜로 바꾸지 못했습니다.';
  SErrorIndex = '목록의 범위 밖 위치를 썼습니다.';
  SErrorRange = '값이 타입의 범위를 벗어났습니다.';
  SErrorOverflow = '정수 계산이 넘쳤습니다.';
  SErrorDivide = '0으로 나눴습니다.';
  SErrorStack = '재귀가 끝나지 않아 스택이 넘쳤습니다.';
  SErrorMemory = '메모리가 부족합니다.';
  SErrorAbstract = '구현되지 않은 추상 메서드를 불렀습니다.';
  SErrorFile = '파일을 열거나 만들거나 쓰지 못했습니다.';
  SErrorWindows = 'Windows 호출이 실패했습니다.';
  SErrorOther = '처리하지 못한 예외가 났습니다.';

var
  { the TApplicationEvents alive, in creation order }
  ApplicationEventsList: TList<TApplicationEvents>;

{ a copy to walk: a handler may create or free TApplicationEvents }
function ApplicationEventsSnapshot: TArray<TApplicationEvents>;
begin
  Result := if Assigned(ApplicationEventsList) then ApplicationEventsList.ToArray else nil;
end;
{ Input a device produced (keyboard, mouse, pen, SendInput) - not a message a
  program posted to the window. }
function FromDevice: Boolean;
var
  S: INPUT_MESSAGE_SOURCE;
begin
  Result := GetCurrentInputMessageSource(S) and (S.originId <> IMO_UNAVAILABLE);
end;

function IsInputMessage(AMsg: Cardinal): Boolean;
begin
  Result := ((AMsg >= WM_KEYFIRST) and (AMsg <= WM_KEYLAST)) or ((AMsg >= WM_MOUSEFIRST) and (AMsg <= WM_MOUSELAST)) or
    (AMsg = WM_IME_CHAR);
end;

{ Unattended: device input is dropped where it leaves the queue - before
  TranslateMessage could turn a key into a WM_CHAR that no longer looks like
  device input. }
function DropDeviceInput(AMsg: Cardinal): Boolean;
begin
  Result := Assigned(Application) and Application.Unattended and IsInputMessage(AMsg) and FromDevice;
  if Result then
    Inc(Application.FIgnoredInput);
  if ((AMsg = WM_LBUTTONDOWN) or (AMsg = WM_LBUTTONUP)) and InputTracing then
    InputTrace('form: unattended=' + BoolToStr(Assigned(Application) and Application.Unattended, True) +
      ' from device=' + BoolToStr(FromDevice, True) + ' dropped=' + BoolToStr(Result, True));
end;

procedure NoticeUserInput(const AMsg: MSG);
begin
  if not Assigned(UserInputHook) or (AMsg.hwnd = 0) or not IsUserPress(AMsg) then
    Exit;
  { unattended: what a device did is not there }
  if Assigned(Application) and Application.Unattended and FromDevice then
    Exit;
  UserInputHook(AMsg.hwnd);
end;

const
  FormWindowClass = 'UIForm';
  { the platform's own timers on a form's window: ids no other code picks -
    a component library's timer 1 on the same window (SC's menu popup: its
    submenu delay) would take the caret's ticks for its own }
  CaretTimerId = $4C550001;

type
  TQueuedProc = class
    Proc: TProc;
  end;

type
  PNcCalcSize = ^NCCALCSIZE_PARAMS;

const
  GiveBackTimerId = $4C550002;

var
  GClassRegistered: Boolean;
  GUserForeground: HWND;
  GGiveBacks, GGiveBackFailures: Integer;

{ the window frame in the scheme in effect (see light and dark below) }
procedure ApplyFrameScheme(AWnd: HWND); forward;

{ CSS system colors from Windows: the user's accent color, and the system
  colors (they follow high-contrast themes). }
procedure WindowsSystemColor(const AName: string; var ARgb: Cardinal);

  function FromColorRef(C: Cardinal): Cardinal;
  begin
    Result := (C and $FF) shl 16 or (C and $FF00) or ((C shr 16) and $FF);
  end;

var
  V, Size: Cardinal;
  R, G, B: Cardinal;
begin
  if (AName = 'accentcolor') or (AName = 'accentcolortext') then
  begin
    Size := SizeOf(V);
    { $AABBGGRR }
    if RegGetValueW(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\DWM', 'AccentColor', RRF_RT_REG_DWORD, nil,
      @V, @Size) = 0 then
    begin
      R := V and $FF; G := (V shr 8) and $FF; B := (V shr 16) and $FF;
      if AName = 'accentcolor' then
        ARgb := R shl 16 or G shl 8 or B
      else if (R * 299 + G * 587 + B * 114) div 1000 > 140 then   { text on the accent: dark or light }
        ARgb := $000000
      else
        ARgb := $FFFFFF;
    end;
  end
  else if (AName = 'canvas') or (AName = 'field') then ARgb := FromColorRef(GetSysColor(COLOR_WINDOW))
  else if (AName = 'canvastext') or (AName = 'fieldtext') then ARgb := FromColorRef(GetSysColor(COLOR_WINDOWTEXT))
  else if AName = 'buttonface' then ARgb := FromColorRef(GetSysColor(COLOR_BTNFACE))
  else if AName = 'buttontext' then ARgb := FromColorRef(GetSysColor(COLOR_BTNTEXT))
  else if AName = 'buttonborder' then ARgb := FromColorRef(GetSysColor(COLOR_WINDOWFRAME))
  else if AName = 'highlight' then ARgb := FromColorRef(GetSysColor(COLOR_HIGHLIGHT))
  else if AName = 'highlighttext' then ARgb := FromColorRef(GetSysColor(COLOR_HIGHLIGHTTEXT))
  else if AName = 'graytext' then ARgb := FromColorRef(GetSysColor(COLOR_GRAYTEXT))
  else if AName = 'linktext' then ARgb := FromColorRef(GetSysColor(COLOR_HOTLIGHT));
end;

{ Hand the foreground to the user's window. Windows may refuse a plain
  SetForegroundWindow (foreground lock); sharing the input state with that
  window's thread for the call is the documented way around it. }
function GiveForegroundBack: Boolean;
var
  Mine, Theirs: Cardinal;
  Ours: HWND;
begin
  Mine := GetCurrentThreadId;
  Result := False;
  { the user's window, if it is still there }
  if IsWindow(GUserForeground) and IsWindowVisible(GUserForeground) then
  begin
    Result := SetForegroundWindow(GUserForeground);
    if Result then
      Exit;
    Theirs := GetWindowThreadProcessId(GUserForeground, nil);
    if (Theirs <> 0) and (Theirs <> Mine) and AttachThreadInput(Mine, Theirs, True) then
    try
      Result := SetForegroundWindow(GUserForeground);
    finally
      AttachThreadInput(Mine, Theirs, False);
    end;
    if Result then
      Exit;
  end;
  { refused, or that window is gone: hiding the foreground window makes
    Windows activate another one; then it shows again, not activated }
  Ours := GetForegroundWindow;
  if GetWindowThreadProcessId(Ours, nil) <> Mine then
    Exit(True);
  ShowWindow(Ours, SW_HIDE);
  ShowWindow(Ours, SW_SHOWNOACTIVATE);
  Result := GetForegroundWindow <> Ours;
end;

var
  GPopupOpenQueries: array of TPopupOpenQuery;

procedure RegisterPopupOpenQuery(AQuery: TPopupOpenQuery);
begin
  GPopupOpenQueries := GPopupOpenQueries + [AQuery];
end;

function PopupOpen: Boolean;
begin
  for var Query in GPopupOpenQueries do
    if Query() then
      Exit(True);
  Result := False;
end;

function UnattendedDiagnostics: string;
begin
  Result := Format('foreground given back %d times (refused %d)', [GGiveBacks, GGiveBackFailures]);
end;

type
  TChildWindowSearch = record
    Rect: TRect;
    Found: Boolean;
  end;
  PChildWindowSearch = ^TChildWindowSearch;

function FindChildWindowOver(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  var Search := PChildWindowSearch(AParam);
  var WindowRect, Common: TRect;
  if IsWindowVisible(AWindow) and GetWindowRect(AWindow, WindowRect) and
    IntersectRect(Common, WindowRect, Search^.Rect) then
    Search^.Found := True;
  Result := not Search^.Found;
end;

function ChildWindowOver(AHost: TWinControl; const AScreenRect: TRect): Boolean;
begin
  Result := False;
  if not Assigned(AHost) or (AHost.Handle = 0) then
    Exit;
  var Search: TChildWindowSearch;
  Search.Rect := AScreenRect;
  Search.Found := False;
  EnumChildWindows(AHost.Handle, @FindChildWindowOver, LPARAM(@Search));
  Result := Search.Found;
end;

type
  TFormAtRectSearch = record
    Rect: TRect;
    Found: TForm;
  end;
  PFormAtRectSearch = ^TFormAtRectSearch;

{ EnumThreadWindows goes from the top of the z-order down: the first that holds the rectangle }
function FindFormAtRect(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  var Search := PFormAtRectSearch(AParam);
  Result := True;
  if not IsWindowVisible(AWindow) then
    Exit;
  var Form := FormOfWindow(AWindow);
  var Client: TRect;
  if not Assigned(Form) or not Win32.UI.WindowsAndMessaging.GetClientRect(AWindow, Client) then
    Exit;
  var Origin := Default(TPoint);
  ClientToScreen(AWindow, Origin);
  Client.Offset(Origin.X, Origin.Y);
  if (Search^.Rect.Left >= Client.Left) and (Search^.Rect.Top >= Client.Top) and
    (Search^.Rect.Right <= Client.Right) and (Search^.Rect.Bottom <= Client.Bottom) then
  begin
    Search^.Found := Form;
    Result := False;
  end;
end;

function FormAtRect(const AScreenRect: TRect): TForm;
begin
  var Search: TFormAtRectSearch;
  Search.Rect := AScreenRect;
  Search.Found := nil;
  EnumThreadWindows(GetCurrentThreadId, @FindFormAtRect, LPARAM(@Search));
  Result := Search.Found;
end;

function FormOfWindow(AWnd: HWND): TForm;
begin
  Result := nil;
  if (AWnd = 0) or (GetWindowThreadProcessId(AWnd, nil) <> GetCurrentThreadId) then
    Exit;
  var ClassName: array[0..63] of WideChar;
  if (GetClassNameW(AWnd, @ClassName[0], Length(ClassName)) = 0) or (UnicodeString(PWideChar(@ClassName[0])) <> FormWindowClass) then
    Exit;
  Result := TForm(GetWindowLongPtrW(AWnd, GWLP_USERDATA));
end;

var
  { the forms ShowModal shows in windows of their own, the innermost last (each UI thread's among them: under UILock) }
  GModalForms: array of TForm;
  { the forms whose modal loop runs, inside another window too; the UI thread's }
  GModalLoops: TArray<TForm>;

procedure AddModalForm(AForm: TForm);
begin
  UILock;
  try
    SetLength(GModalForms, Length(GModalForms) + 1);
    GModalForms[High(GModalForms)] := AForm;
  finally
    UIUnlock;
  end;
end;

procedure RemoveModalForm(AForm: TForm);
begin
  UILock;
  try
    for var I := High(GModalForms) downto 0 do
      if GModalForms[I] = AForm then
      begin
        for var J := I to High(GModalForms) - 1 do
          GModalForms[J] := GModalForms[J + 1];
        SetLength(GModalForms, Length(GModalForms) - 1);
        Exit;
      end;
  finally
    UIUnlock;
  end;
end;

threadvar
  { see LastActiveWindow }
  GLastActive: HWND;

function OfThisThread(AWindow: HWND): Boolean;
begin
  Result := (AWindow <> 0) and IsWindow(AWindow) and (GetWindowThreadProcessId(AWindow, nil) = GetCurrentThreadId);
end;

function LastActiveWindow: HWND;
begin
  Result := GLastActive;
  if not OfThisThread(Result) then
    Exit(0);
  { a dialog of Windows' own that is open over it }
  var Popup := GetLastActivePopup(Result);
  if (Popup <> Result) and OfThisThread(Popup) and IsWindowVisible(Popup) and IsWindowEnabled(Popup) then
    Result := Popup;
  if not IsWindowVisible(Result) then
    Result := 0;
end;

{ a popup (a dropdown, a menu) goes away: the window it belongs to }
function UnderPopups(AWindow: HWND): HWND;
begin
  Result := AWindow;
  while (Result <> 0) and (GetWindowLongPtrW(Result, GWL_EXSTYLE) and WS_EX_TOOLWINDOW <> 0) and
    (GetWindowLongPtrW(Result, GWL_STYLE) and WS_CAPTION <> WS_CAPTION) do
    Result := GetWindow(Result, GW_OWNER);
end;

{ EnumThreadWindows goes from the top of the z-order down }
function FindUsableForm(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  Result := not IsWindowVisible(AWindow) or not IsWindowEnabled(AWindow) or IsIconic(AWindow) or
    (UnderPopups(AWindow) <> AWindow) or not Assigned(FormOfWindow(AWindow));
  if not Result then
    PHandle(AParam)^ := AWindow;
end;

function DialogOwnerWindow: HWND;

  { AWindow is seen. Not a minimized one: Windows hides its windows with it. Nor one that was hidden while another
    program was in front, which stays the active one }
  function Take(AWindow: HWND): Boolean;
  begin
    Result := (AWindow <> 0) and IsWindowVisible(AWindow) and not IsIconic(AWindow);
    if Result then
      DialogOwnerWindow := AWindow;
  end;

begin
  Result := 0;
  if Take(UnderPopups(GetActiveWindow)) then
    Exit;
  var Outer := InnermostModalForm;
  if Assigned(Outer) and Take(Outer.FHandle) then
    Exit;
  if Take(UnderPopups(LastActiveWindow)) then
    Exit;
  if Assigned(Application) and Assigned(Application.MainForm) and OfThisThread(Application.MainForm.FHandle) and
    Take(Application.MainForm.FHandle) then
    Exit;
  EnumThreadWindows(GetCurrentThreadId, @FindUsableForm, LPARAM(@Result));
end;

function InnermostModalForm: TForm;
begin
  Result := nil;
  UILock;
  try
    for var I := High(GModalForms) downto 0 do
      if (GModalForms[I].FHandle <> 0) and (GetWindowThreadProcessId(GModalForms[I].FHandle, nil) = GetCurrentThreadId) then
        Exit(GModalForms[I]);
  finally
    UIUnlock;
  end;
end;

function CurrentModalTester: TModalTester;
begin
  Result := if GetCurrentThreadId = MainThreadID then ModalTester else nil;
end;

function TesterAnswersBox(const AText, ACaption: string; AStyle: Cardinal; out AResult: Integer): Boolean;
begin
  AResult := 0;
  var Tester := CurrentModalTester;
  if Tester = nil then
    Exit(False);
  var Request := Default(TModalRequest);
  Request.Kind := 'MessageBox';
  Request.Caption := ACaption;
  Request.Text := AText;
  case AStyle and $F of
    1: Request.Buttons := [IDOK, IDCANCEL];
    2: Request.Buttons := [IDABORT, IDRETRY, IDIGNORE];
    3: Request.Buttons := [IDYES, IDNO, IDCANCEL];
    4: Request.Buttons := [IDYES, IDNO];
    5: Request.Buttons := [IDRETRY, IDCANCEL];
    6: Request.Buttons := [IDCANCEL, IDTRYAGAIN, IDCONTINUE];
  else
    Request.Buttons := [IDOK];
  end;
  Request.Result := IDCANCEL;
  Tester.Ask(Request);
  AResult := Request.Result;
  Result := True;
end;

{ every modal loop ends, whatever its form would say to it }
procedure EndModalLoops;
begin
  for var Form in GModalLoops do
  begin
    Form.FModalResult := IDABORT;
    Form.FClosed := True;
  end;
end;

{ AWindow is going: Windows would destroy the modal windows it owns with it }
procedure LeaveModalOwner(AWindow: HWND);
begin
  UILock;
  try
    for var Form in GModalForms do
      if Form.FModalOwner = AWindow then
        Form.GiveOwnerBack;
  finally
    UIUnlock;
  end;
end;

function GetParentForm(AControl: TControl): TForm;
var
  W: TWinControl;
begin
  Result := nil;
  if not Assigned(AControl) then
    Exit;
  W := AControl.WindowControl;
  if W is TForm then
    Result := TForm(W);
end;

function FormAround(AControl: TControl): TForm;
begin
  var Around := AControl;
  while Assigned(Around) and not (Around is TForm) do
    Around := Around.Parent;
  Result := TForm(Around);
end;

var
  { the first top-level form window: Queue's window when the application has no main form (a form
    made with CreateNew, not Application.CreateForm - an IDE shell) }
  GFirstFormWindow: HWND;
  { calls queued before any form window exists (a form file is being read: its properties already change data
    sources): they run once the first window is made }
  GQueuedBeforeWindow: TList<TQueuedProc>;

procedure Queue(const AProc: TProc);
var
  Q: TQueuedProc;
begin
  Q := TQueuedProc.Create;
  Q.Proc := AProc;
  var Target: HWND := 0;
  if Assigned(Application) and Assigned(Application.MainForm) then
    Target := Application.MainForm.Handle;
  if Target = 0 then
    Target := GFirstFormWindow;
  if Target = 0 then
  begin
    UILock;
    try
      if GQueuedBeforeWindow = nil then
        GQueuedBeforeWindow := TList<TQueuedProc>.Create;
      GQueuedBeforeWindow.Add(Q);
    finally
      UIUnlock;
    end;
    Exit;
  end;
  if not PostMessageW(Target, WM_UI_CALL, 0, LPARAM(Q)) then
  begin
    Q.Free;
    raise Exception.Create('Queue: the form window does not take the call');
  end;
end;

{ the first window exists: what was queued before it is posted to it, in order }
procedure FlushQueuedBeforeWindow(AWindow: HWND);
begin
  UILock;
  try
    if GQueuedBeforeWindow = nil then
      Exit;
    for var I := 0 to GQueuedBeforeWindow.Count - 1 do
    begin
      var Q := GQueuedBeforeWindow[I];
      if not PostMessageW(AWindow, WM_UI_CALL, 0, LPARAM(Q)) then
        Q.Free;
    end;
    FreeAndNil(GQueuedBeforeWindow);
  finally
    UIUnlock;
  end;
end;

function FormWndProc(AWnd: HWND; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
var
  F: TForm;
  Handled: Boolean;
begin
  if AMsg = WM_NCCREATE then
    SetWindowLongPtrW(AWnd, GWLP_USERDATA, NativeInt(PCREATESTRUCTW(ALParam)^.lpCreateParams));
  F := TForm(GetWindowLongPtrW(AWnd, GWLP_USERDATA));
  if Assigned(F) then
  begin
    { a form freed by its own button: its memory stays until the message is done }
    F.HoldForEvent;
    try
      try
        { a composition starts: sent, not posted, and without a key down when it comes from the touch keyboard or by voice }
        if (AMsg = WM_IME_STARTCOMPOSITION) and Assigned(UserInputHook) then
          UserInputHook(AWnd);
        { Application.HookMainWindow: the main form's messages go to the hooks first }
        if Assigned(Application) and (F = Application.FMainForm) and (Length(Application.FWindowHooks) > 0) and
          Application.CallWindowHooks(AMsg, AWParam, ALParam, Result) then
          Exit;
        Result := F.WndProc(AMsg, AWParam, ALParam, Handled);
      except
        on E: Exception do
        begin
          if Assigned(Application) then Application.HandleException(E);
          Handled := False;
        end;
      end;
    finally
      F.EventDone;
    end;
    if Handled then
      Exit;
  end;
  Result := DefWindowProcW(AWnd, AMsg, AWParam, ALParam);
end;

{ TForm }

constructor TForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FUiCalls := TUiCalls.Create(ClassName);
  FBorderStyle := bsSizeable;
  FShowActivated := True;
  FConstraints := TSizeConstraints.Create;
  FConstraints.OnChange := ConstraintsChanged;
  SetBounds(0, 0, 640, 420);
end;

procedure TForm.AfterConstruction;
begin
  inherited AfterConstruction;
  ReadFormFile;
  DoCreate;
  FormBuilt;
end;

procedure TForm.SkipFormFile;
begin
  FIsFormFileRead := True;
end;

procedure TForm.ReadFormFile;
begin
  if FIsFormFileRead then
    Exit;
  FIsFormFileRead := True;
  { The declarative part of the form: its .form file, if one is registered for this class }
  var WidthBefore := Width;
  var HeightBefore := Height;
  LoadRegisteredForm(Self);
  { the height a panel of fields gives the form (TFieldPanel.FitForm) is the form file's too }
  SettleLayouts;
  FormFileApplied((Width <> WidthBefore) or (Height <> HeightBefore));
end;

procedure TForm.FormBuilt;
begin
  { one made to be compared with, or in a designer: its Visible stays a value }
  if FormMakingPrototype or FormDesignActive then
    Exit;
  FBuilt := True;
  { the main form waits for Application.Run }
  if FShowWanted and not (csDesigning in ComponentState) and not Visible and
    not (Assigned(Application) and (Application.FMakingMainForm = ClassType)) then
    Show;
end;

function TForm.VisibleIsValue: Boolean;
begin
  Result := not FBuilt or FormDesignActive or FormFileSaving or ([csDesigning, csLoading] * ComponentState <> []);
end;

function TForm.HasStyleVisible: Boolean;
begin
  Result := (FHandle <> 0) and (GetWindowLongPtrW(FHandle, GWL_STYLE) and WS_VISIBLE <> 0);
end;

function TForm.WindowShown: Boolean;
begin
  Result := FHiddenWithOwner or HasStyleVisible;
end;

function TForm.GetVisible: Boolean;
begin
  if VisibleIsValue then
    { a constructor may have shown it }
    Exit(FShowWanted or (not FBuilt and not FormFileSaving and not FormDesignActive and HasStyleVisible));
  { in a frame inside another window (an MDI child): the frame is what is shown }
  var Frame := PlaceControl;
  if Frame <> Self then
    Result := Frame.Visible
  else if Assigned(FInsideHost) then
    Result := ShownInside
  else if FHandle <> 0 then
    Result := FShowing or FHiddenWithOwner or HasStyleVisible
  else if Assigned(Parent) then
    Result := inherited GetVisible
  else
    Result := FShowing;
end;

{ the control's own flag (drawn, takes the focus) goes along: a form that shows its window itself says True after it }
procedure TForm.SetVisible(AValue: Boolean);
begin
  FShowWanted := AValue;
  if VisibleIsValue then
  begin
    if FormDesignActive or (csDesigning in ComponentState) then
      Exit;
    inherited SetVisible(AValue);
    { its constructor showed it already }
    if not AValue then
      Hide;
    Exit;
  end;
  if not AValue then
  begin
    if Visible then
      Hide;
    if PlaceControl = Self then
      inherited SetVisible(False);
    Exit;
  end;
  inherited SetVisible(True);
  if (FHandle = 0) and Assigned(Parent) and (PlaceControl = Self) and not Assigned(FInsideHost) then
  begin
    { an MDI child being put in its frame is shown by the frame }
    if FFormStyle <> fsMDIChild then
      ShowInParent;
  end
  else if not Visible then
    Show;
end;

procedure TForm.SetParent(AValue: TControl);
begin
  if AValue <> Parent then
    FShownInParent := False;
  inherited SetParent(AValue);
end;

{ in another control: drawn there, no window of its own }
procedure TForm.ShowInParent;
begin
  inherited SetVisible(True);
  FClosed := False;
  if FShownInParent then
    Exit;
  FShownInParent := True;
  LayoutChildren;
  DoShow;
end;

function TForm.ShortCutForm: TForm;
begin
  Result := nil;
end;

procedure TForm.FormFileApplied(ASizeFromFile: Boolean);
begin
end;

destructor TForm.Destroy;
begin
  { first: no UI call reaches the form any more, its background work stopped }
  if Assigned(FUiCalls) then
    FUiCalls.Shutdown;
  if Assigned(FOnDestroy) then
    FOnDestroy(Self);
  if FHandle <> 0 then
  begin
    SetWindowLongPtrW(FHandle, GWLP_USERDATA, 0);
    if GFirstFormWindow = FHandle then
      GFirstFormWindow := 0;
    RemoveModalForm(Self);
    LeaveModalOwner(FHandle);
    DestroyWindow(FHandle);
    FHandle := 0;
  end;
  FWindowGone := True;
  { Delphi's: what asks for the main form afterwards does not get one that is gone }
  if Assigned(Application) and (Application.FMainForm = Self) then
    Application.FMainForm := nil;
  FreeAndNil(FUiCalls);
  FreeAndNil(FConstraints);
  inherited Destroy;
end;

procedure TForm.RunOnUi(const AProc: TProc);
begin
  FUiCalls.RunOnUi(AProc);
end;

function TForm.RunOnUiAndWait<T>(const AFunc: TFunc<T>; const ADefault: T): T;
begin
  Result := FUiCalls.RunOnUiAndWait<T>(AFunc, ADefault);
end;

procedure TForm.RunInBackground(const AWork: TProc<ICancellationToken>; const ADone: TProc;
  const AError: TProc<Exception>);
begin
  FUiCalls.RunInBackground(AWork, ADone, AError);
end;

procedure TForm.DoCreate;
begin
  if Assigned(FOnCreate) then
    FOnCreate(Self);
end;

function TForm.GetCaption: string;
begin
  UILock; try Result := FCaption; finally UIUnlock; end;
end;

procedure TForm.SetCaption(const AValue: string);
begin
  UILock; try FCaption := AValue; finally UIUnlock; end;
  if FHandle = 0 then
  begin
    CaptionChanged;
    Exit;
  end;
  { from another thread: later, unless the form is gone by then (a call left in the application's queue read the
    freed form) }
  if GetCurrentThreadId = FOwnerThread then
  begin
    SetWindowTextW(FHandle, PWideChar(UnicodeString(AValue)));
    CaptionChanged;
  end
  else
    FUiCalls.RunOnUi(procedure
      begin
        SetWindowTextW(FHandle, PWideChar(UnicodeString(GetCaption)));
        CaptionChanged;
      end);
end;

procedure TForm.CaptionChanged;
begin
end;

procedure TForm.CreateHandle;
var
  WC: WNDCLASSEXW;
  R: TRect;
  S: Single;
  ExStyle: WINDOW_EX_STYLE;
begin
  if FWindowGone then
    Exit;
  D2DFactory;
  if not GClassRegistered then
  begin
    FillChar(WC, SizeOf(WC), 0);
    WC.cbSize := SizeOf(WC);
    WC.style := CS_DBLCLKS;
    { qualified: inside TForm, WNDPROC would be the method WndProc }
    WC.lpfnWndProc := Win32.UI.WindowsAndMessaging.WNDPROC(@FormWndProc);
    WC.hInstance := ProgramInstance;
    WC.hCursor := LoadCursorW(0, IDC_ARROW);
    { the program's icon (Delphi's MAINICON): the title bar's and the taskbar's; none - Windows' own }
    WC.hIcon := LoadIconW(ProgramInstance, 'MAINICON');
    WC.hIconSm := HICON(LoadImageW(ProgramInstance, 'MAINICON', IMAGE_ICON, GetSystemMetrics(SM_CXSMICON),
      GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
    WC.lpszClassName := FormWindowClass;
    if RegisterClassExW(WC) = 0 then
      RaiseLastOSError;
    GClassRegistered := True;
  end;
  FOwnerThread := GetCurrentThreadId;
  var Params := Default(TWindowParams);
  CreateWindowParams(Params);
  ExStyle := WINDOW_EX_STYLE(Params.ExStyle);
  if Assigned(Application) and Application.Unattended then
    ExStyle := ExStyle or WS_EX_NOACTIVATE;
  { what the program changed since the form file was read }
  SettleLayouts;
  { the size and place asked for: the window gets WM_SIZE and WM_MOVE while it is created, with the creation's
    100 x 100 and Windows' own place, which would overwrite them }
  var WantedLeft := Left;
  var WantedTop := Top;
  var WantedWidth := Width;
  var WantedHeight := Height;
  FHandle := CreateWindowExW(ExStyle, FormWindowClass, PWideChar(UnicodeString(FCaption)),
    WINDOW_STYLE(Params.Style), Integer(CW_USEDEFAULT), Integer(CW_USEDEFAULT), 100, 100, Params.Owner, 0,
    ProgramInstance, Pointer(Self));
  if FHandle = 0 then
    RaiseLastOSError;
  if (FParentWindow = 0) and (GFirstFormWindow = 0) then
  begin
    GFirstFormWindow := FHandle;
    FlushQueuedBeforeWindow(FHandle);
  end;
  FDpi := GetDpiForWindow(FHandle);
  if FDpi = 0 then FDpi := 96;
  S := Scale;
  R := Rect(0, 0, Round(WantedWidth * S), Round(WantedHeight * S));
  AdjustWindowRectEx(R, WINDOW_STYLE(Params.Style), False, WINDOW_EX_STYLE(Params.ExStyle));
  { an own title bar: the client area starts at the top of the window }
  if Assigned(TitleBar) then
  begin
    R.Top := 0;
    SetWindowPos(FHandle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
  { the size only: making the window does not activate it (Show does, by its ShowWindow) - a window that must not
    take the activation (a menu: WS_EX_NOACTIVATE) was made active here }
  SetWindowPos(FHandle, 0, 0, 0, R.Right - R.Left, R.Bottom - R.Top, SWP_NOMOVE or SWP_NOZORDER or SWP_NOACTIVATE);
  { a place set before the window existed (a popup at the item it opens from):
    Left and Top are screen pixels, as a VCL form's; 0, 0 leaves it to Windows }
  if (WantedLeft <> 0) or (WantedTop <> 0) then
    SetWindowPos(FHandle, 0, Round(WantedLeft), Round(WantedTop), 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE)
  { the start position the form asks for (a top-level window) }
  else if (FParentWindow = 0) and (FStartPosition = spDesigned) then
    SetWindowPos(FHandle, 0, FDesignedLeft, FDesignedTop, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE)
  else if (FParentWindow = 0) and (FStartPosition = spScreenCenter) then
  begin
    var Area: TRect;
    SystemParametersInfoW(SPI_GETWORKAREA, 0, @Area, 0);
    SetWindowPos(FHandle, 0, Area.Left + (Area.Width - (R.Right - R.Left)) div 2,
      Area.Top + (Area.Height - (R.Bottom - R.Top)) div 2, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
  { unattended: left of the whole virtual desktop, out of the mouse's reach }
  if Assigned(Application) and Application.Unattended and (FParentWindow = 0) then
    SetWindowPos(FHandle, 0, GetSystemMetrics(SM_XVIRTUALSCREEN) - (R.Right - R.Left) - 200,
      GetSystemMetrics(SM_YVIRTUALSCREEN), 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  FPlacedByWindows := (FParentWindow = 0) and (WantedLeft = 0) and (WantedTop = 0) and (FStartPosition <> spDesigned) and
    not (Assigned(Application) and Application.Unattended);
  if FPlacedByWindows then
  begin
    var Place: TRect;
    GetWindowRect(FHandle, Place);
    FFirstPlace := Place.TopLeft;
  end;
  ApplyFrameScheme(FHandle);
  SetTimer(FHandle, CaretTimerId, 530, nil);
  AcceptDroppedFiles;
  HandleCreated;
end;

procedure TForm.HandleCreated;
begin
end;

{ the window takes dropped files while OnDropFiles has a handler; run as administrator too (Explorer's drop is
  a message from a less trusted process: let it through) }
procedure TForm.AcceptDroppedFiles;
begin
  if FHandle = 0 then
    Exit;
  DragAcceptFiles(FHandle, Assigned(FOnDropFiles));
  if Assigned(FOnDropFiles) then
  begin
    ChangeWindowMessageFilterEx(FHandle, WM_DROPFILES, MSGFLT_ALLOW, nil);
    ChangeWindowMessageFilterEx(FHandle, WM_COPYDATA, MSGFLT_ALLOW, nil);
    { WM_COPYGLOBALDATA: what the drop's data comes with }
    ChangeWindowMessageFilterEx(FHandle, $0049, MSGFLT_ALLOW, nil);
  end;
end;

procedure TForm.SetOnDropFiles(AValue: TDropFilesEvent);
begin
  FOnDropFiles := AValue;
  AcceptDroppedFiles;
end;

procedure TForm.EmbedIn(AWindow: HWND);
begin
  FParentWindow := AWindow;
end;

function TForm.EdgeWidth: Integer;
begin
  Result := 0;
end;

function TForm.BarMargins(const AMargins: TRectF): TRectF;
begin
  var Edge := EdgeSpace;
  Result := TRectF.Create(AMargins.Left - Edge.Left, AMargins.Top - Edge.Top, AMargins.Right - Edge.Right,
    AMargins.Bottom + Edge.Top);
end;

function TForm.EdgeSpace: TRectF;
begin
  Result := TRectF.Create(EdgeWidth, EdgeWidth, EdgeWidth, EdgeWidth);
end;

{ Windows chose where the window is (or spScreenCenter did), and nothing has moved it since }
function TForm.PlacedByWindows: Boolean;
begin
  var Place: TRect;
  Result := FPlacedByWindows and (FHandle <> 0) and GetWindowRect(FHandle, Place) and (Place.TopLeft = FFirstPlace);
end;

function TForm.EmbeddedIn: HWND;
begin
  Result := FParentWindow;
end;

{ ---- the form's size limits (Constraints) ---- }

procedure TForm.SetConstraints(AValue: TSizeConstraints);
begin
  FConstraints.Assign(AValue);
end;

function TForm.Constrained(AValue, AMin, AMax: Single): Single;
begin
  Result := AValue;
  if (AMax > 0) and (Result > AMax) then
    Result := AMax;
  if (AMin > 0) and (Result < AMin) then
    Result := AMin;
end;

procedure TForm.ConstraintsChanged(Sender: TObject);
begin
  if not (csDestroying in ComponentState) then
    BoundsChanged(False, True);
end;

procedure TForm.ConstrainedResize(var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer);
begin
end;

function TForm.CanResize(var NewWidth, NewHeight: Integer): Boolean;
begin
  Result := True;
end;

procedure TForm.GetSizeLimits(out AMinWidth, AMinHeight, AMaxWidth, AMaxHeight: Integer);
begin
  AMinWidth := FConstraints.MinWidth;
  AMinHeight := FConstraints.MinHeight;
  AMaxWidth := FConstraints.MaxWidth;
  AMaxHeight := FConstraints.MaxHeight;
  ConstrainedResize(AMinWidth, AMinHeight, AMaxWidth, AMaxHeight);
end;

{ the window's limits in pixels, its frame included; 0 = none }
procedure TForm.WindowSizeLimits(out AMin, AMax: TPoint);
begin
  if not (IsIconic(FHandle) or IsZoomed(FHandle)) then
  begin
    var Window, Client: TRect;
    GetWindowRect(FHandle, Window);
    Win32.UI.WindowsAndMessaging.GetClientRect(FHandle, Client);
    FFrameWidth := Window.Width - Client.Width;
    FFrameHeight := Window.Height - Client.Height;
  end;
  AMin := Point(0, 0);
  AMax := Point(0, 0);
  var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer;
  GetSizeLimits(MinWidth, MinHeight, MaxWidth, MaxHeight);
  if MinWidth > 0 then
    AMin.X := Ceil(MinWidth * Scale) + FFrameWidth;
  if MinHeight > 0 then
    AMin.Y := Ceil(MinHeight * Scale) + FFrameHeight;
  if MaxWidth > 0 then
    AMax.X := Max(AMin.X, Floor(MaxWidth * Scale) + FFrameWidth);
  if MaxHeight > 0 then
    AMax.Y := Max(AMin.Y, Floor(MaxHeight * Scale) + FFrameHeight);
end;

{ what the user may drag the window to }
procedure TForm.LimitTracking(var AInfo: MINMAXINFO);
begin
  var Smallest, Largest: TPoint;
  WindowSizeLimits(Smallest, Largest);
  if Smallest.X > 0 then
    AInfo.ptMinTrackSize.X := Smallest.X;
  if Smallest.Y > 0 then
    AInfo.ptMinTrackSize.Y := Smallest.Y;
  if Largest.X > 0 then
  begin
    AInfo.ptMaxTrackSize.X := Largest.X;
    AInfo.ptMaxSize.X := Min(AInfo.ptMaxSize.X, Largest.X);
  end;
  if Largest.Y > 0 then
  begin
    AInfo.ptMaxTrackSize.Y := Largest.Y;
    AInfo.ptMaxSize.Y := Min(AInfo.ptMaxSize.Y, Largest.Y);
  end;
end;

{ SetWindowPos, by the program or another: Windows itself asks for the limits only for a sizable window }
procedure TForm.LimitPlacing(var APlace: WINDOWPOS);
const
  StateChanged = $8000;  { SWP_STATECHANGED: minimized, maximized or restored }
begin
  if (Cardinal(APlace.flags) and (Cardinal(SWP_NOSIZE) or StateChanged) <> 0) or IsIconic(FHandle) or IsZoomed(FHandle) then
    Exit;
  var Smallest, Largest: TPoint;
  WindowSizeLimits(Smallest, Largest);
  if Largest.X > 0 then
    APlace.cx := Min(APlace.cx, Largest.X);
  if Largest.Y > 0 then
    APlace.cy := Min(APlace.cy, Largest.Y);
  APlace.cx := Max(APlace.cx, Smallest.X);
  APlace.cy := Max(APlace.cy, Smallest.Y);
  if not FSizingWindow then
    AskPlacing(APlace);
end;

{ CanResize for a size that comes to the window: the user drags an edge, or another program sets it }
procedure TForm.AskPlacing(var APlace: WINDOWPOS);
begin
  var Window: TRect;
  GetWindowRect(FHandle, Window);
  if (APlace.cx = Window.Width) and (APlace.cy = Window.Height) then
    Exit;
  var AskedWidth: Integer := Round((APlace.cx - FFrameWidth) / Scale);
  var AskedHeight: Integer := Round((APlace.cy - FFrameHeight) / Scale);
  { the same size in another resolution, or as the window is made }
  if (AskedWidth = Round(Width)) and (AskedHeight = Round(Height)) then
    Exit;

  var Right := APlace.x + APlace.cx;
  var Bottom := APlace.y + APlace.cy;
  var NewWidth := AskedWidth;
  var NewHeight := AskedHeight;
  if CanResize(NewWidth, NewHeight) then
  begin
    if NewWidth <> AskedWidth then
      APlace.cx := Round(NewWidth * Scale) + FFrameWidth;
    if NewHeight <> AskedHeight then
      APlace.cy := Round(NewHeight * Scale) + FFrameHeight;
  end
  else
  begin
    APlace.cx := Window.Width;
    APlace.cy := Window.Height;
  end;

  { the left or the top edge is dragged: the other one stays where it is }
  if Cardinal(APlace.flags) and Cardinal(SWP_NOMOVE) = 0 then
  begin
    if (APlace.x <> Window.Left) and (Right = Window.Right) then
      APlace.x := Right - APlace.cx;
    if (APlace.y <> Window.Top) and (Bottom = Window.Bottom) then
      APlace.y := Bottom - APlace.cy;
  end;
end;

procedure TForm.SizeAsked(var AWidth, AHeight: Single);
begin
  inherited;
  { a constructor sets a size before the limits exist }
  if not Assigned(FConstraints) or (csDestroying in ComponentState) then
    Exit;

  var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer;
  GetSizeLimits(MinWidth, MinHeight, MaxWidth, MaxHeight);
  AWidth := Constrained(AWidth, MinWidth, MaxWidth);
  AHeight := Constrained(AHeight, MinHeight, MaxHeight);
  var AskedWidth: Integer := Round(AWidth);
  var AskedHeight: Integer := Round(AHeight);
  var NewWidth := AskedWidth;
  var NewHeight := AskedHeight;
  if not CanResize(NewWidth, NewHeight) then
  begin
    AWidth := Width;
    AHeight := Height;
    Exit;
  end;
  if NewWidth <> AskedWidth then
    AWidth := NewWidth;
  if NewHeight <> AskedHeight then
    AHeight := NewHeight;
end;

procedure TForm.BoundsChanged(AMoved, AResized: Boolean);
begin
  { a size set in code: within the limits, whether the form has its window yet or not }
  if AResized and Assigned(FConstraints) then
  begin
    var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer;
    GetSizeLimits(MinWidth, MinHeight, MaxWidth, MaxHeight);
    var AllowedWidth := Constrained(Width, MinWidth, MaxWidth);
    var AllowedHeight := Constrained(Height, MinHeight, MaxHeight);
    if (AllowedWidth <> Width) or (AllowedHeight <> Height) then
    begin
      SetBounds(Left, Top, AllowedWidth, AllowedHeight);
      Exit;
    end;
  end;
  if FHandle = 0 then
    Exit;
  if AResized then
  begin
    { the client area in DIPs, the window around it }
    var Client: TRect;
    Win32.UI.WindowsAndMessaging.GetClientRect(FHandle, Client);
    var S := Scale;
    var WantedWidth := Round(Width * S);
    var WantedHeight := Round(Height * S);
    if (Client.Right <> WantedWidth) or (Client.Bottom <> WantedHeight) then
    begin
      var Window: TRect;
      GetWindowRect(FHandle, Window);
      var WasSizing := FSizingWindow;
      FSizingWindow := True;
      try
        SetWindowPos(FHandle, 0, 0, 0, Window.Right - Window.Left + WantedWidth - Client.Right,
          Window.Bottom - Window.Top + WantedHeight - Client.Bottom, SWP_NOMOVE or SWP_NOZORDER or SWP_NOACTIVATE);
      finally
        FSizingWindow := WasSizing;
      end;
    end;
  end;
  if AMoved and (FParentWindow <> 0) then
    { a child window: Left and Top in the parent's client area }
    SetWindowPos(FHandle, 0, Round(Left), Round(Top), 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE)
  else if AMoved and not (Assigned(Application) and Application.Unattended) then
  begin
    var WindowRect: TRect;
    if not (GetWindowRect(FHandle, WindowRect) and (WindowRect.Left = Round(Left)) and (WindowRect.Top = Round(Top))) then
      SetWindowPos(FHandle, 0, Round(Left), Round(Top), 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
end;

procedure TForm.DoShow;
begin
  if Assigned(FOnShow) then
    FOnShow(Self);
end;

procedure TForm.DoHide;
begin
  if Assigned(FOnHide) then
    FOnHide(Self);
end;

function TForm.CloseAllowed: Boolean;
begin
  Result := True;
  if Assigned(FOnCloseQuery) then
    FOnCloseQuery(Self, Result);
end;

function TForm.CloseMessageAllowed: Boolean;
begin
  Result := CloseAllowed;
end;

function TForm.ModalCloseQuery: Boolean;
begin
  Result := CloseAllowed;
end;

{ closed without being accepted: what was typed and not written is not found by a Post that comes later, through the
  data links of a form no one sees }
procedure TForm.DropTypedWhenCancelled;
begin
  if Cancelled then
    DropAllTyped;
end;

function TForm.Cancelled: Boolean;
begin
  { what it ended with the last time it was modal says nothing about a form that is not }
  Result := not FModal or (FModalResult = 0) or (FModalResult = Integer(IDCANCEL)) or
    (FModalResult = Integer(IDABORT)) or (FModalResult = Integer(IDCLOSE));
end;

function TForm.ModalEnded: Boolean;
begin
  if FClosed then
    Exit(True);
  if FModalResult = 0 then
    Exit(False);
  Result := False;
  try
    { the button's handler is over; one of OnCloseQuery may move the focus too }
    var GivingUp := Cancelled and BeginGiveUp(WindowControl);
    try
      Result := ModalCloseQuery;
    finally
      EndGiveUp(GivingUp);
    end;
  except
    on E: Exception do
      if Assigned(Application) then
        Application.HandleException(E);
  end;
  if not Result then
    FModalResult := 0;
end;

{ in front, though this program may not be the one in front: Windows puts such a window behind the active one unless it
  goes by way of the topmost ones }
procedure TForm.ShowInactive;
const
  Quietly = SWP_NOACTIVATE or SWP_NOMOVE or SWP_NOSIZE;
begin
  SetWindowPos(FHandle, HWND_TOPMOST, 0, 0, 0, 0, Quietly or SWP_SHOWWINDOW);
  if FFormStyle <> fsStayOnTop then
    SetWindowPos(FHandle, HWND_NOTOPMOST, 0, 0, 0, 0, Quietly);
end;

procedure TForm.Show;
var
  H: Single;
begin
  if ShowHosted then
    Exit;
  if Assigned(Parent) and (FHandle = 0) and not Assigned(FInsideHost) then
  begin
    ShowInParent;
    Exit;
  end;
  EnsureDialogTitleBar;
  { the title bar's height is CSS: the height of TitleBar }
  if Assigned(TitleBar) then
  begin
    H := TitleBar.ComputedStyle.Height;
    if H > 0 then
      TitleBar.Height := H;
  end;
  { Modeless dialogs start hidden. Their children need the visible form state to take focus. }
  inherited SetVisible(True);
  FClosed := False;
  FStaysHidden := False;
  FShowing := True;
  FBeforeShow := True;
  try
    if FHandle = 0 then
      CreateHandle;
    LayoutChildren;
    SettleLayouts;
    if FRememberState and not FStateTried and not (Assigned(Application) and Application.Unattended) then
    begin
      FStateTried := True;
      RestoreState;
    end;
    if Assigned(Application) and Application.Unattended then
    begin
      { the user's window: where the foreground goes back to }
      if GUserForeground = 0 then
        GUserForeground := GetForegroundWindow;
      ShowWindow(FHandle, SW_SHOWNOACTIVATE);
      SetTimer(FHandle, GiveBackTimerId, 50, nil);
    end
    else if FRestoreMaximized then
      ShowWindow(FHandle, SW_SHOWMAXIMIZED)
    else if not FShowActivated and (FParentWindow = 0) then
      ShowInactive
    else
      ShowWindow(FHandle, SW_SHOW);
  except
    FBeforeShow := False;
    FShowing := False;
    raise;
  end;
  FShowing := False;
  FHiddenWithOwner := False;
  FRestoreMaximized := False;
  UpdateWindow(FHandle);
  FFocusWhenActive := not FShowActivated and (GetActiveWindow <> FHandle);
  { OnShow first, as in Delphi: a handler of OnEnter, OnActivate or OnResize counts on what OnShow has made }
  try
    DoShow;
  finally
    FBeforeShow := False;
  end;
  { hidden or closed by OnShow }
  if not HasStyleVisible then
    Exit;
  if not FFocusWhenActive and not FNoFirstFocus and not Assigned(FocusedControl) then
    FocusNext(False);
  ShowEnded;
end;

function TForm.IsBeforeShow: Boolean;
begin
  Result := FBeforeShow;
end;

procedure TForm.ShowEnded;
begin
  TellSize;
end;

procedure TForm.TellSize;
begin
  if not FBeforeShow then
    inherited TellSize;
end;

{ a form with a window: that window has the keys, and in it the control that had them }
procedure TForm.SetFocus;
begin
  if (FHandle = 0) or Assigned(Parent) or not Assigned(FocusedControl) then
    inherited SetFocus;
  if (FHandle <> 0) and (GetFocus <> FHandle) and IsWindowVisible(FHandle) and IsWindowEnabled(FHandle) then
    Win32.UI.Input.KeyboardAndMouse.SetFocus(FHandle);
end;

procedure TForm.CreateWindowParams(var AParams: TWindowParams);
begin
  AParams.Style := case FBorderStyle of
    bsNone: WS_POPUP;
    bsSingle: WS_OVERLAPPEDWINDOW and not (WS_THICKFRAME or WS_MAXIMIZEBOX);
    bsDialog: WS_POPUP or WS_CAPTION or WS_SYSMENU;
    bsToolWindow: WS_POPUP or WS_CAPTION or WS_SYSMENU;
    bsSizeToolWin: WS_POPUP or WS_CAPTION or WS_SYSMENU or WS_THICKFRAME;
    else WS_OVERLAPPEDWINDOW;
  { child windows (an embedded form, a designer's host) are not painted over when the form repaints }
  AParams.Style := AParams.Style or WS_CLIPCHILDREN;
  AParams.ExStyle := case FBorderStyle of
    bsDialog: WS_EX_DLGMODALFRAME;
    bsToolWindow, bsSizeToolWin: WS_EX_TOOLWINDOW;
    else 0;
  if FFormStyle = fsStayOnTop then
    AParams.ExStyle := AParams.ExStyle or WS_EX_TOPMOST;
  if FParentWindow <> 0 then
  begin
    AParams.Style := WS_CHILD or WS_CLIPSIBLINGS or WS_CLIPCHILDREN;
    AParams.ExStyle := 0;
    AParams.Owner := FParentWindow;
    Exit;
  end;
  { a dialog, tool window or popup belongs to the main form }
  if (FBorderStyle in [bsNone, bsDialog, bsToolWindow, bsSizeToolWin]) and Assigned(Application) and
    Assigned(Application.MainForm) and (Application.MainForm <> Self) then
    AParams.Owner := Application.MainForm.Handle;
  { any modal form belongs to the window it was opened from }
  if FModalOwner <> 0 then
    AParams.Owner := FModalOwner;
end;

function TForm.ShowHosted: Boolean;
begin
  Result := False;
end;

function TForm.HideHosted: Boolean;
begin
  Result := False;
end;

function TForm.CloseHosted: Boolean;
begin
  Result := False;
end;

function TForm.GetFormLeft: Single;
begin
  { in a frame inside another window (an MDI child): the frame's place }
  var Frame := PlaceControl;
  if FInDesign then
    Result := FDesignLeft
  else if Frame <> Self then
    Result := Frame.Left
  else
    Result := inherited Left;
end;

function TForm.GetFormTop: Single;
begin
  { in a frame inside another window (an MDI child): the frame's place }
  var Frame := PlaceControl;
  if FInDesign then
    Result := FDesignTop
  else if Frame <> Self then
    Result := Frame.Top
  else
    Result := inherited Top;
end;

procedure TForm.SetFormLeft(AValue: Single);
begin
  { in a frame inside another window (an MDI child): the frame's place }
  var Frame := PlaceControl;
  if FInDesign then
  begin
    FDesignLeft := AValue;
    Changed;
  end
  else if Frame <> Self then
    Frame.Left := AValue
  else
    inherited Left := AValue;
end;

procedure TForm.SetFormTop(AValue: Single);
begin
  { in a frame inside another window (an MDI child): the frame's place }
  var Frame := PlaceControl;
  if FInDesign then
  begin
    FDesignTop := AValue;
    Changed;
  end
  else if Frame <> Self then
    Frame.Top := AValue
  else
    inherited Top := AValue;
end;

procedure TForm.PlaceInDesign(ALeft, ATop: Single);
begin
  { the first time: what it had (from its form file) becomes the typed place }
  if not FInDesign then
  begin
    FDesignLeft := inherited Left;
    FDesignTop := inherited Top;
    FInDesign := True;
  end;
  SetBounds(ALeft, ATop, Width, Height);
end;

procedure TForm.SetBorderStyle(AValue: TFormBorderStyle);
begin
  if FBorderStyle = AValue then
    Exit;
  FBorderStyle := AValue;
  if FHandle <> 0 then
  begin
    var Params := Default(TWindowParams);
    CreateWindowParams(Params);
    var Visible := IsWindowVisible(FHandle);
    SetWindowLongPtrW(FHandle, GWL_STYLE, NativeInt(Params.Style or (if Visible then WS_VISIBLE else 0)));
    SetWindowLongPtrW(FHandle, GWL_EXSTYLE, NativeInt(Params.ExStyle));
    SetWindowPos(FHandle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
  BorderStyleChanged;
end;

procedure TForm.BorderStyleChanged;
begin
end;

procedure TForm.SetFormStyle(AValue: TFormStyle);
begin
  if FFormStyle = AValue then
    Exit;
  var Old := FFormStyle;
  FFormStyle := AValue;
  if FHandle <> 0 then
    SetWindowPos(FHandle, if AValue = fsStayOnTop then HWND_TOPMOST else HWND_NOTOPMOST, 0, 0, 0, 0,
      SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
  FormStyleChanged(Old);
end;

procedure TForm.FormStyleChanged(AOld: TFormStyle);
begin
end;

function TForm.ShowInside(AHost: TWinControl; ALeft, ATop: Single): Boolean;
begin
  Result := False;
  if (FHandle <> 0) or not Assigned(AHost) or (AHost = Self) then
    Exit;
  FClosed := False;
  if FInsideHost <> AHost then
  begin
    if Assigned(FInsideHost) then
      FInsideHost.RemoveOverlay(Self);
    FInsideHost := AHost;
    AHost.FreeNotification(Self);
  end;
  SetBounds(ALeft, ATop, Width, Height);
  { shown (a window's Show sets it; drawing skips a hidden control) }
  inherited SetVisible(True);
  AHost.AddOverlay(Self, True);
  LayoutChildren;
  DoShow;
  Result := True;
end;

procedure TForm.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FInsideHost) then
    FInsideHost := nil;
end;

function TForm.ShownInside: Boolean;
begin
  Result := Assigned(FInsideHost) and FInsideHost.IsOverlay(Self);
end;

procedure TForm.Hide;
begin
  { hidden by its constructor: not shown at its end either }
  if not FBuilt then
    FShowWanted := False;
  if HideHosted then
    Exit;
  { in another control (its frame while modal inside a window is the modal loop's) }
  if Assigned(Parent) and (FHandle = 0) and not Assigned(FInsideHost) and not FModal then
  begin
    inherited SetVisible(False);
    if FShownInParent then
    begin
      FShownInParent := False;
      DoHide;
    end;
    Exit;
  end;
  if Assigned(FInsideHost) then
  begin
    var WasShown := FInsideHost.IsOverlay(Self);
    FInsideHost.RemoveOverlay(Self);
    FInsideHost := nil;
    if WasShown then
      DoHide;
    Exit;
  end;
  { its own state, not whether it is seen: one in a hidden window, or hidden with its minimized owner, is hidden too }
  if HasStyleVisible or FHiddenWithOwner then
  begin
    FStaysHidden := FHiddenWithOwner;
    FHiddenWithOwner := False;
    HideWindow;
    { off the screen already: no window message tells it }
    UpdateShown;
    DoHide;
  end;
end;

type
  TModalWindows = record
    Form: HWND;
    Disabled: TList<HWND>;
  end;
  PModalWindows = ^TModalWindows;

{ the thread's other visible, enabled top-level windows: disabled while modal }
function CollectModalWindow(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  var Windows := PModalWindows(AParam);
  if (AWindow <> Windows^.Form) and IsWindowVisible(AWindow) and IsWindowEnabled(AWindow) then
    Windows^.Disabled.Add(AWindow);
  Result := True;
end;

function DisableTaskWindows(AActiveWindow: HWND): TTaskWindowList;
var
  Windows: TModalWindows;
begin
  Windows.Form := AActiveWindow;
  Windows.Disabled := TList<HWND>.Create;
  EnumThreadWindows(GetCurrentThreadId, @CollectModalWindow, LPARAM(@Windows));
  for var Window in Windows.Disabled do
    EnableWindow(Window, False);
  Result := TTaskWindowList(Windows.Disabled);
end;

procedure EnableTaskWindows(AWindowList: TTaskWindowList);
begin
  if AWindowList = nil then
    Exit;
  var Disabled := TList<HWND>(AWindowList);
  try
    { one destroyed meanwhile is skipped }
    for var Window in Disabled do
      if IsWindow(Window) then
        EnableWindow(Window, True);
  finally
    Disabled.Free;
  end;
end;

{ ---- a dialog inside the window ---- }

const
  ModalCaptionHeight = 32;

type
  { the window behind a dialog shown inside it: dimmed, and the mouse stops here }
  TModalScrim = class(TControl)
  protected
    procedure Paint(ACanvas: TCanvas); override;
  public
    function AutomationKind: TAutomationKind; override;
  end;

  { the dialog's frame inside the window: its caption (dragged to move it, x to cancel) and border; the form is
    its child under the caption }
  TModalFrame = class(TControl)
  private
    FForm: TForm;
    FDragging: Boolean;
    FDragX, FDragY: Single;
    function OnClose(X, Y: Single): Boolean;
  protected
    procedure Paint(ACanvas: TCanvas); override;
    procedure MouseDown(X, Y: Single; AShift: TShiftState); override;
    procedure MouseMove(X, Y: Single; AShift: TShiftState); override;
    procedure MouseUp(X, Y: Single; AShift: TShiftState); override;
  end;

procedure TModalScrim.Paint(ACanvas: TCanvas);
begin
  ACanvas.FillRect(0, 0, Width, Height, StyleColorOf(0, if DarkScheme then 0.35 else 0.18));
end;

function TModalFrame.OnClose(X, Y: Single): Boolean;
begin
  Result := (Y < ModalCaptionHeight) and (X >= Width - 44);
end;

procedure TModalFrame.Paint(ACanvas: TCanvas);
begin
  var Style := FForm.ComputedStyle;
  { a solid caption (the form's own background may be see-through: the dimmed window would show) }
  ACanvas.FillRect(0, 0, Width, Height, StyleColorOf(if DarkScheme then $2B2B2B else $FFFFFF));
  ACanvas.FillRect(0, ModalCaptionHeight, Width, 1, StyleColorOf(Style.Color.Rgb, 0.12));
  ACanvas.FrameRect(0, 0, Width, Height, StyleColorOf(Style.Color.Rgb, 0.3));
  var Text := Style;
  Text.TextAlign := txStart;
  Text.FontSize := 12;
  ACanvas.DrawText(FForm.Caption, 12, 0, Width - 60, ModalCaptionHeight, Text);
  var Glyph := Text;
  Glyph.FontFamily := 'Segoe Fluent Icons, Segoe MDL2 Assets';
  Glyph.FontSize := 10;
  Glyph.TextAlign := txCenter;
  ACanvas.DrawText(#$E8BB, Width - 44, 0, 44, ModalCaptionHeight, Glyph);
end;

procedure TModalFrame.MouseDown(X, Y: Single; AShift: TShiftState);
begin
  if Y >= ModalCaptionHeight then
    Exit;
  if OnClose(X, Y) then
  begin
    FForm.ModalResult := IDCANCEL;
    Exit;
  end;
  FDragging := True;
  FDragX := X;
  FDragY := Y;
end;

procedure TModalFrame.MouseMove(X, Y: Single; AShift: TShiftState);
begin
  if not FDragging or not Assigned(Parent) then
    Exit;
  { inside the window: the caption stays where it can be taken again }
  var NewLeft := Left + X - FDragX;
  var NewTop := Top + Y - FDragY;
  if NewLeft > Parent.Width - Width then
    NewLeft := Parent.Width - Width;
  if NewTop > Parent.Height - ModalCaptionHeight then
    NewTop := Parent.Height - ModalCaptionHeight;
  if NewLeft < 0 then
    NewLeft := 0;
  if NewTop < 0 then
    NewTop := 0;
  SetBounds(NewLeft, NewTop, Width, Height);
end;

procedure TModalFrame.MouseUp(X, Y: Single; AShift: TShiftState);
begin
  FDragging := False;
end;

function TForm.ModalHost: TWinControl;
begin
  Result := nil;
  if (FHandle <> 0) or (FModalInside <> miInside) then
    Exit;
  var Host: TWinControl := FormOfWindow(GetActiveWindow);
  if not Assigned(Host) and Assigned(Application) then
    Host := Application.MainForm;
  if not Assigned(Host) or (Host = Self) or (Host.Handle = 0) or not IsWindowVisible(Host.Handle) or
    IsIconic(Host.Handle) then
    Exit;
  { room for it, its caption and a margin }
  var Client: TRect;
  if not Win32.UI.WindowsAndMessaging.GetClientRect(Host.Handle, Client) then
    Exit;
  var Scale := Host.Scale;
  if (Client.Width / Scale < Width + 40) or (Client.Height / Scale < Height + ModalCaptionHeight + 40) then
    Exit;
  Result := Host;
end;

function TForm.DialogKey(AKey: Word): Boolean;

  function Takes(AControl: TControl): Boolean;
  begin
    if AControl is TSurfaceControl then
      Exit(TSurfaceControl(AControl).Perform(CM_DIALOGKEY, AKey, 0) <> 0);
    var Message := Default(TMessage);
    Message.Msg := CM_DIALOGKEY;
    Message.WParam := AKey;
    AControl.Dispatch(Message);
    Result := Message.Result <> 0;
  end;

  { VCL's CM_DIALOGKEY to every visible control under AControl: the default button takes Enter, the cancel button Esc }
  function Broadcast(AControl: TControl): Boolean;
  begin
    Result := False;
    for var Index := 0 to AControl.ChildCount - 1 do
    begin
      var Child := AControl.Children[Index];
      if not Child.Visible then
        Continue;
      if Takes(Child) or Broadcast(Child) then
        Exit(True);
    end;
  end;

begin
  { the form first (some dialogs answer Esc themselves), then the focused control (a focused button takes Enter
    before the default one - VCL makes only the focused button active), then every control under it, then the
    platform's (Esc ends a modal form) }
  var Window := WindowControl;
  var Focused := if Assigned(Window) then Window.FocusedControl else nil;
  if Assigned(Focused) and (FormAround(Focused) <> Self) then
    Focused := nil;
  if Takes(Self) or (Assigned(Focused) and Takes(Focused)) or Broadcast(Self) then
    Exit(True);
  Result := FModal and (AKey = VK_ESCAPE) and not LooksAtEscape;
  if Result then
    FModalResult := IDCANCEL;
end;

function TForm.FocusedInForm: TControl;
begin
  Result := FocusedControl;
  { a form shown inside another window has none of its own: that window keeps the focus, and it counts here when it is on
    something in this form }
  if (FHandle <> 0) or Assigned(Result) then
    Exit;
  var Window := WindowControl;
  if not Assigned(Window) or (Window = Self) then
    Exit;
  var Inside: TControl := Window.FocusedControl;
  while Assigned(Inside) and (Inside <> Self) do
    Inside := Inside.Parent;
  if Assigned(Inside) then
    Result := Window.FocusedControl;
end;

function TForm.FinishFocusedEdit: Boolean;
begin
  var Around := FocusedInForm;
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

procedure TForm.KeepFocusedEdit;
begin
  var Around := FocusedInForm;
  while Assigned(Around) and (Around <> Self) do
  begin
    Around.KeepEdit;
    Around := Around.Parent;
  end;
end;

procedure TForm.UnusedEscape;
begin
  if FModal then
    FModalResult := IDCANCEL;
end;

function TForm.LooksAtEscape: Boolean;
begin
  Result := False;
end;

{ until the form is closed or the application ends }
procedure TForm.ModalLoop;
begin
  var Tester := CurrentModalTester;
  if Assigned(Tester) then
    Tester.Opened(Self);
  while Assigned(Application) and not Application.Terminated and not ModalEnded do
    if Assigned(Tester) and (Tester = ModalTester) then
      Tester.Wait(Self)
    else
      Application.HandleMessage;
end;

function TForm.ShowModalInside(AHost: TWinControl): Integer;
begin
  var Client: TRect;
  Win32.UI.WindowsAndMessaging.GetClientRect(AHost.Handle, Client);
  var HostWidth := Client.Width / AHost.Scale;
  var HostHeight := Client.Height / AHost.Scale;
  var Scrim := TModalScrim.Create(nil);
  var Frame := TModalFrame.Create(nil);
  Frame.FForm := Self;
  Scrim.SetBounds(0, 0, HostWidth, HostHeight);
  Frame.SetBounds(Round((HostWidth - Width - 2) / 2), Round((HostHeight - Height - ModalCaptionHeight - 2) / 2),
    Width + 2, Height + ModalCaptionHeight + 2);
  var FocusBefore := AHost.FocusedControl;
  var ScopeBefore := AHost.ModalScope;
  AHost.AddOverlay(Scrim, True);
  AHost.AddOverlay(Frame, True);
  { the form inside its frame: no window of its own (drawn, its input and focus through AHost) }
  Parent := Frame;
  SetBounds(1, ModalCaptionHeight + 1, Width, Height);
  { shown (a window's Show sets it; drawing skips a hidden control) }
  var WasVisible := inherited GetVisible;
  inherited SetVisible(True);
  FShownInParent := True;
  AHost.ModalScope := Frame;
  FModal := True;
  FModalResult := 0;
  FClosed := False;
  GModalLoops := GModalLoops + [Self];
  try
    LayoutChildren;
    DoShow;
    AHost.FocusNext(False);
    ModalLoop;
    DropTypedWhenCancelled;
  finally
    FModal := False;
    SetLength(GModalLoops, Length(GModalLoops) - 1);
    AHost.ModalScope := ScopeBefore;
    AHost.RemoveOverlay(Frame);
    AHost.RemoveOverlay(Scrim);
    inherited SetVisible(WasVisible);
    Parent := nil;
    Frame.Free;
    Scrim.Free;
    DoHide;
    if Assigned(FocusBefore) and not (csDestroying in FocusBefore.ComponentState) and FocusBefore.CanFocus then
      FocusBefore.SetFocus;
  end;
  if Assigned(Application) and Application.Terminated then
    PostQuitMessage(0);
  if FModalResult = 0 then
    FModalResult := IDCANCEL;
  Result := FModalResult;
end;

{ AUpper is above ALower among the windows }
function IsAbove(AUpper, ALower: HWND): Boolean;
begin
  var Window := ALower;
  while (Window <> 0) and (Window <> AUpper) do
    Window := GetWindow(Window, GW_HWNDPREV);
  Result := Window <> 0;
end;

procedure TForm.BelongToActiveWindow;
begin
  { the main form belongs to no window, and an embedded one is a child }
  if (FParentWindow <> 0) or (Assigned(Application) and (Application.MainForm = Self)) then
    Exit;
  FModalOwner := DialogOwnerWindow;
  if FModalOwner = FHandle then
    FModalOwner := 0;
  if FModalOwner = 0 then
    Exit;
  { the window is there already (its controls needed it): asked again who owns it - PopupParent and the class's own
    CreateParams come before the active window }
  var Params := Default(TWindowParams);
  CreateWindowParams(Params);
  FOwnerBeforeModal := GetWindow(FHandle, GW_OWNER);
  if (HWND(Params.Owner) <> FModalOwner) or (FOwnerBeforeModal = FModalOwner) then
    FModalOwner := 0
  else
    SetWindowLongPtrW(FHandle, GWLP_HWNDPARENT, NativeInt(FModalOwner));
end;

{ Windows keeps a window over its owner only when it makes it for that owner: one that is given its owner later stays
  where it is, and one of an owner that stays on top is under it - seen by nobody, with all else disabled }
{ Windows activates whatever window comes next when the active one hides, and that may be another program's: the owner
  is made active while this window is still there (as Delphi does). A disabled owner is a dialog's in front of it. }
procedure TForm.HideWindow;
begin
  if GetActiveWindow = FHandle then
  begin
    var Above := GetWindow(FHandle, GW_OWNER);
    if (Above <> 0) and IsWindowVisible(Above) and IsWindowEnabled(Above) then
      SetActiveWindow(Above);
  end;
  ShowWindow(FHandle, SW_HIDE);
end;

procedure TForm.StandOverOwner;
const
  Quietly = SWP_NOACTIVATE or SWP_NOMOVE or SWP_NOSIZE;
begin
  var Above := GetWindow(FHandle, GW_OWNER);
  if (Above = 0) or (FParentWindow <> 0) then
    Exit;
  if (GetWindowLongPtrW(Above, GWL_EXSTYLE) and WS_EX_TOPMOST <> 0) and
    (GetWindowLongPtrW(FHandle, GWL_EXSTYLE) and WS_EX_TOPMOST = 0) then
  begin
    FTopmostWithOwner := True;
    SetWindowPos(FHandle, HWND_TOPMOST, 0, 0, 0, 0, Quietly);
  end;
  if IsAbove(FHandle, Above) then
    Exit;
  { under the window that is over the owner now: this program need not be the one in front for that }
  var Upper := GetWindow(Above, GW_HWNDPREV);
  SetWindowPos(FHandle, if Upper <> 0 then Upper else HWND_TOP, 0, 0, 0, 0, Quietly);
end;

{ not left with it: a form kept and shown again would go with a dialog freed meanwhile }
procedure TForm.GiveOwnerBack;
begin
  if FModalOwner <> 0 then
  begin
    FModalOwner := 0;
    if FHandle <> 0 then
      SetWindowLongPtrW(FHandle, GWLP_HWNDPARENT, NativeInt(if IsWindow(FOwnerBeforeModal) then FOwnerBeforeModal else 0));
  end;
  { not while it still has an owner on top: Windows would take that one down with it }
  if FTopmostWithOwner and (FHandle <> 0) and
    (GetWindowLongPtrW(GetWindow(FHandle, GW_OWNER), GWL_EXSTYLE) and WS_EX_TOPMOST = 0) then
    SetWindowPos(FHandle, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOACTIVATE or SWP_NOMOVE or SWP_NOSIZE);
  FTopmostWithOwner := False;
end;

function TForm.ShowModal: Integer;
begin
  AnswerFormCheck;
  if FModal then
    raise EInvalidOperation.Create('The form is already modal');
  { before the handlers of OnModalBegin show a window of theirs: this one is active again afterwards }
  var ActiveBefore := GetActiveWindow;
  if not Assigned(Application) then
    Exit(RunModal(ActiveBefore));
  Application.ModalStarted;
  try
    Result := RunModal(ActiveBefore);
  finally
    Application.ModalFinished;
  end;
end;

function TForm.RunModal(AActiveBefore: HWND): Integer;
begin
  { a small dialog: inside the active window }
  var Host := ModalHost;
  if Assigned(Host) then
    Exit(ShowModalInside(Host));
  EnsureDialogTitleBar;
  HandleNeeded;
  BelongToActiveWindow;
  StandOverOwner;
  AddModalForm(Self);
  var Disabled := DisableTaskWindows(FHandle);
  try
    FModal := True;
    FModalResult := 0;
    { shown, it is visible: a dialog starts with Visible off, and a control on a form that is not visible takes no
      focus (its first focus and a click on it were refused: no typing in a dialog's text) }
    var WasVisible := inherited GetVisible;
    inherited SetVisible(True);
    GModalLoops := GModalLoops + [Self];
    try
      Show;
      StandOverOwner;
      ModalLoop;
      DropTypedWhenCancelled;
    finally
      inherited SetVisible(WasVisible);
      FModal := False;
      SetLength(GModalLoops, Length(GModalLoops) - 1);
      { enabled again before this one hides: Windows activates the next window }
      EnableTaskWindows(Disabled);
      Disabled := nil;
      Hide;
      if (AActiveBefore <> 0) and IsWindowVisible(AActiveBefore) then
        SetActiveWindow(AActiveBefore)
      else if (GetActiveWindow = FHandle) and IsWindowVisible(GetWindow(FHandle, GW_OWNER)) then
        { opened while another program was in front: Windows leaves the hidden one active then }
        SetActiveWindow(GetWindow(FHandle, GW_OWNER));
    end;
  finally
    { not reached above (Show raised before the loop's own finally): the windows are not left disabled }
    EnableTaskWindows(Disabled);
    RemoveModalForm(Self);
    GiveOwnerBack;
  end;
  { a WM_QUIT the loop took belongs to the outer loop }
  if Assigned(Application) and Application.Terminated then
    PostQuitMessage(0);
  if FModalResult = 0 then
    FModalResult := IDCANCEL;
  Result := FModalResult;
end;

procedure TForm.Close;
begin
  Inc(FCloseCount);
  { modal inside a window: its loop asks and ends }
  if FModal and (FHandle = 0) then
  begin
    if FModalResult = 0 then
      FModalResult := IDCANCEL;
    Exit;
  end;
  if CloseHosted then
    Exit;
  if Assigned(FInsideHost) and not ModalCloseQuery then
    Exit;
  { inside another window: no WM_CLOSE to go through }
  if Assigned(FInsideHost) then
  begin
    FClosed := True;
    DropTypedWhenCancelled;
    Hide;
    Exit;
  end;
  if FHandle <> 0 then
    PostMessageW(FHandle, WM_CLOSE, 0, 0);
end;

function TForm.AcceptsControls: Boolean;
begin
  Result := True;
end;

procedure TForm.Paint(ACanvas: TCanvas);
begin
  ACanvas.PaintBox(0, 0, Width, Height, ComputedStyle);
  inherited Paint(ACanvas);
end;

function TForm.WndProc(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AHandled: Boolean): LRESULT;
var
  Q: TQueuedProc;
  Top: Integer;
  P: TPoint;
  X, Y: Single;
  TB: TTitleBar;
  B: TCaptionButton;
  Track: TRACKMOUSEEVENT_;
begin
  AHandled := True;
  Result := 0;
  { input sent straight to the window, past the message loop }
  if DropDeviceInput(AMsg) then
    Exit;
  { unattended: never keep the foreground. A no-activate window can still be
    made the foreground (an automation client focusing an element does it)
    without any activation message, so a timer watches and gives it back. }
  if Assigned(Application) and Application.Unattended then
    case AMsg of
      WM_MOUSEACTIVATE:
        Exit(MA_NOACTIVATE);
      WM_TIMER:
        if AWParam = GiveBackTimerId then
        begin
          if (GUserForeground <> 0) and (GetWindowThreadProcessId(GetForegroundWindow, nil) = GetCurrentThreadId) then
            if GiveForegroundBack then Inc(GGiveBacks) else Inc(GGiveBackFailures);
          Exit;
        end;
    end;
  { an own title bar: the non-client messages }
  if Assigned(TitleBar) then
    case AMsg of
      WM_NCCALCSIZE:
        if AWParam <> 0 then
        begin
          { Windows' frame on three sides; the top belongs to the client area }
          Top := PNcCalcSize(ALParam)^.rgrc[0].Top;
          Result := DefWindowProcW(FHandle, AMsg, AWParam, ALParam);
          PNcCalcSize(ALParam)^.rgrc[0].Top := Top;
          { maximized, the window reaches past the screen by its frame }
          if IsZoomed(FHandle) then
            Inc(PNcCalcSize(ALParam)^.rgrc[0].Top, FrameThickness);
          Exit;
        end;
      WM_NCHITTEST:
        begin
          Result := DefWindowProcW(FHandle, AMsg, AWParam, ALParam);
          if Result <> HTCLIENT then
            Exit;
          P := Point(GET_X_LPARAM(ALParam), GET_Y_LPARAM(ALParam));
          ScreenToClient(FHandle, P);
          { the resize band along the top, which has no frame of its own }
          if not IsZoomed(FHandle) and (FBorderStyle in [bsSizeable, bsSizeToolWin]) and (P.Y < FrameThickness) then
            Exit(HTTOP);
          TB := TitleBar;
          X := P.X / Scale;
          Y := P.Y / Scale;
          if (Y >= TB.Top) and (Y < TB.Top + TB.Height) and (X >= TB.Left) and (X < TB.Left + TB.Width) then
            Result := TB.HitTest(X - TB.Left, Y - TB.Top);
          Exit;
        end;
      WM_NCMOUSEMOVE:
        begin
          SetNcHot(NcButton(AWParam));
          if Assigned(FNcHot) then
          begin
            Track := Default(TRACKMOUSEEVENT_);
            Track.cbSize := SizeOf(Track);
            Track.dwFlags := TME_LEAVE or TME_NONCLIENT;
            Track.hwndTrack := FHandle;
            TrackMouseEvent(Track);
            Exit;
          end;
          AHandled := False;
          Exit;
        end;
      WM_NCMOUSELEAVE:
        begin
          SetNcHot(nil);
          SetNcPressed(nil);
          AHandled := False;
          Exit;
        end;
      WM_NCLBUTTONDOWN, WM_NCLBUTTONDBLCLK:
        if Assigned(NcButton(AWParam)) then
        begin
          { the buttons are ours: not Windows' classic ones }
          SetNcPressed(NcButton(AWParam));
          Exit;
        end;
      WM_NCLBUTTONUP:
        if Assigned(NcButton(AWParam)) then
        begin
          B := NcButton(AWParam);
          if B = FNcPressed then
          begin
            SetNcPressed(nil);
            B.Perform;
          end;
          Exit;
        end;
      WM_MOUSEMOVE:
        SetNcHot(nil);
    end;
  case AMsg of
    WM_GETMINMAXINFO, WM_WINDOWPOSCHANGING:
      if (FHandle <> 0) and Assigned(FConstraints) then
      begin
        Result := DefWindowProcW(FHandle, AMsg, AWParam, ALParam);
        if AMsg = WM_GETMINMAXINFO then
          LimitTracking(MINMAXINFO(Pointer(ALParam)^))
        else
          LimitPlacing(WINDOWPOS(Pointer(ALParam)^));
        Exit;
      end;
    WM_DROPFILES:
      begin
        var Drop := HDROP(AWParam);
        try
          var Files: TArray<string> := nil;
          for var Index := 0 to Integer(DragQueryFileW(Drop, $FFFFFFFF, nil, 0)) - 1 do
          begin
            var Name: UnicodeString;
            SetLength(Name, DragQueryFileW(Drop, Index, nil, 0));
            if Length(Name) > 0 then
              DragQueryFileW(Drop, Index, PWideChar(Name), Length(Name) + 1);
            Files := Files + [string(Name)];
          end;
          var DropPoint: TPoint;
          DragQueryPoint(Drop, DropPoint);
          if Assigned(FOnDropFiles) and (Length(Files) > 0) then
            FOnDropFiles(Self, Files, DropPoint.X / Scale, DropPoint.Y / Scale);
        finally
          DragFinish(Drop);
        end;
        Exit;
      end;
    WM_NCACTIVATE:
      { a popup of the program's taking the foreground: the frame stays as it is (drawn active). Otherwise the
        default (the else below): a branch here that did nothing left the window's activation undone - every
        click on it was taken by the activation (the IDE got no mouse press at all) }
      if (AWParam = 0) and PopupOpen then
        Exit(DefWindowProcW(FHandle, WM_NCACTIVATE, 1, 0))
      else
        Result := inherited WndProc(AMsg, AWParam, ALParam, AHandled);
    WM_SETTINGCHANGE, WM_SYSCOLORCHANGE, WM_THEMECHANGED, WM_DWMCOLORIZATIONCOLORCHANGED:
      begin
        { the accent, a system color, the app theme or the visual styles may have changed }
        var WasDark := DarkScheme;
        StylesChanged;
        ApplyFrameScheme(FHandle);
        RequestPaint;
        if (DarkScheme <> WasDark) and Assigned(Application) and Assigned(Application.FOnColorSchemeChanged) then
          Application.FOnColorSchemeChanged(Application);
        AHandled := False;
      end;
    WM_UI_CALL:
      begin
        Q := TQueuedProc(ALParam);
        try
          Q.Proc();
        finally
          Q.Free;
        end;
      end;
    WM_ACTIVATEAPP:
      begin
        { back to the application: settings another instance or an editor changed }
        if (AWParam <> 0) and Assigned(Application) then
          Application.CheckSettingsChanged;
        { every top-level window gets it: the main form (or the only one) reports it }
        if Assigned(Application) and ((Application.MainForm = nil) or (Application.MainForm = Self)) then
          Application.ActiveChanged(AWParam <> 0);
        Result := inherited WndProc(AMsg, AWParam, ALParam, AHandled);
      end;
    WM_ACTIVATE:
      begin
        if (LoWord(AWParam) <> WA_INACTIVE) and (FParentWindow = 0) then
          GLastActive := FHandle;
        if FFocusWhenActive and (LoWord(AWParam) <> WA_INACTIVE) then
        begin
          FFocusWhenActive := False;
          if not FNoFirstFocus and not Assigned(FocusedControl) then
            FocusNext(False);
        end;
        if (LoWord(AWParam) <> WA_INACTIVE) and Assigned(FOnActivate) then
          FOnActivate(Self)
        else if (LoWord(AWParam) = WA_INACTIVE) and Assigned(FOnDeactivate) then
          FOnDeactivate(Self);
        Result := inherited WndProc(AMsg, AWParam, ALParam, AHandled);
      end;
    WM_SHOWWINDOW:
      begin
        { lParam: its owner is being minimized (SW_PARENTCLOSING) or restored (SW_PARENTOPENING), not the program's own
          ShowWindow - DefWindowProc hides or shows it then, with a second message (lParam 0) }
        const OwnerMinimized = 1;
        const OwnerRestored = 3;
        if (AWParam = 0) and (ALParam = OwnerMinimized) then
          FHiddenWithOwner := True
        else if (AWParam <> 0) and (ALParam = OwnerRestored) and FStaysHidden then
        begin
          FStaysHidden := False;
          Exit;
        end;
        Result := inherited WndProc(AMsg, AWParam, ALParam, AHandled);
      end;
    WM_WINDOWPOSCHANGED:
      begin
        { shown or hidden, whoever did it: its controls hear it, before OnShow }
        var Flags := WINDOWPOS(Pointer(ALParam)^).flags;
        if Flags and SWP_SHOWWINDOW <> 0 then
          FHiddenWithOwner := False;
        if Flags and (SWP_SHOWWINDOW or SWP_HIDEWINDOW) <> 0 then
          UpdateShown;
        Result := inherited WndProc(AMsg, AWParam, ALParam, AHandled);
      end;
    WM_CLOSE:
      begin
        Inc(FCloseCount);
        { OnCloseQuery may keep it open }
        if FModal and (FModalResult = 0) then
          FModalResult := IDCANCEL;
        if not CloseMessageAllowed then
        begin
          if FModal then
            FModalResult := 0;
          Exit(0);
        end;
        if FRememberState and not (Assigned(Application) and Application.Unattended) then
          SaveState;
        FClosed := True;
        if Assigned(FOnClose) then FOnClose(Self);
        DropTypedWhenCancelled;
        var WasShown := HasStyleVisible;
        HideWindow;
        if WasShown then
          DoHide;
        if Assigned(Application) and (Application.MainForm = Self) then
          PostQuitMessage(0);
      end;
  else
    Result := inherited WndProc(AMsg, AWParam, ALParam, AHandled);
  end;
end;

{ ---- the own title bar ---- }

function TForm.TitleBar: TTitleBar;
var
  I: Integer;
begin
  for I := 0 to ChildCount - 1 do
    if Children[I] is TTitleBar then
      Exit(TTitleBar(Children[I]));
  Result := nil;
end;

function TForm.WantsDialogTitleBar: Boolean;
begin
  Result := (FBorderStyle = bsDialog) and (FParentWindow = 0);
end;

procedure TForm.EnsureDialogTitleBar;
begin
  if Assigned(TitleBar) or not WantsDialogTitleBar then
    Exit;
  var Bar := TTitleBar.Create(Self);
  Bar.KeepsPlace := True;
  Bar.Parent := Self;
  { first among the aligned children: above anything else at the top }
  Bar.SendToBack;
  { a dialog is neither minimized nor maximized }
  Bar.Button(cbMinimize).Visible := False;
  Bar.Button(cbMaximize).Visible := False;
  var BarHeight := Bar.ComputedStyle.Height;
  if BarHeight <= 0 then
    BarHeight := Bar.Height;
  Bar.Height := BarHeight;
  GrowAtTop(BarHeight);
  { a window already made: its top becomes client area (WM_NCCALCSIZE with a title bar), and it grows by the bar }
  if FHandle <> 0 then
  begin
    SetWindowPos(FHandle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
    BoundsChanged(False, True);
  end;
end;

{ resize frame plus padding, in device pixels at the window's DPI }
function TForm.FrameThickness: Integer;
begin
  Result := GetSystemMetricsForDpi(SM_CYFRAME, FDpi) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, FDpi);
end;

function TForm.NcButton(AHit: WPARAM): TCaptionButton;
begin
  Result := nil;
  if not Assigned(TitleBar) then
    Exit;
  case AHit of
    HTMINBUTTON: Result := TitleBar.Button(cbMinimize);
    HTMAXBUTTON: Result := TitleBar.Button(cbMaximize);
    HTCLOSE: Result := TitleBar.Button(cbClose);
  end;
end;

procedure TForm.SetNcHot(AButton: TCaptionButton);
begin
  if FNcHot = AButton then
    Exit;
  if Assigned(FNcHot) then
  begin
    FNcHot.FHot := False;
    FNcHot.Changed;
  end;
  FNcHot := AButton;
  if Assigned(FNcHot) then
  begin
    FNcHot.FHot := True;
    FNcHot.Changed;
  end;
end;

procedure TForm.SetNcPressed(AButton: TCaptionButton);
begin
  if FNcPressed = AButton then
    Exit;
  if Assigned(FNcPressed) then
  begin
    FNcPressed.FPressed := False;
    FNcPressed.Changed;
  end;
  FNcPressed := AButton;
  if Assigned(FNcPressed) then
  begin
    FNcPressed.FPressed := True;
    FNcPressed.Changed;
  end;
end;

{ TCaptionButton }

const
  { Segoe Fluent Icons / Segoe MDL2 Assets }
  GlyphMinimize = #$E921;
  GlyphMaximize = #$E922;
  GlyphRestore = #$E923;
  GlyphClose = #$E8BB;
  CaptionButtonWidth = 46;

constructor TCaptionButton.CreateKind(AOwner: TComponent; AKind: TCaptionButtonKind);
const
  Names: array[TCaptionButtonKind] of string = ('MinimizeButton', 'MaximizeButton', 'CloseButton');
  StyleClasses: array[TCaptionButtonKind] of string = ('minimize', 'maximize', 'close');
begin
  inherited Create(AOwner);
  FKind := AKind;
  Name := Names[AKind];
  StyleClass := StyleClasses[AKind];
  Width := CaptionButtonWidth;
end;

function TCaptionButton.StyleStates: TStyleStates;
begin
  Result := inherited StyleStates;
  if FHot then Include(Result, ssHover);
  if FPressed then Include(Result, ssActive);
end;

function Zoomed(AControl: TControl): Boolean;
var
  F: TForm;
begin
  F := GetParentForm(AControl);
  Result := Assigned(F) and (F.Handle <> 0) and IsZoomed(F.Handle);
end;

procedure TCaptionButton.Paint(ACanvas: TCanvas);
var
  S: TStyle;
  G: string;
begin
  S := ComputedStyle;
  ACanvas.PaintBox(0, 0, Width, Height, S);
  case FKind of
    cbMinimize: G := GlyphMinimize;
    cbMaximize: if Zoomed(Self) then G := GlyphRestore else G := GlyphMaximize;
  else
    G := GlyphClose;
  end;
  ACanvas.DrawText(G, 0, 0, Width, Height, S);
end;

procedure TCaptionButton.Perform;
var
  F: TForm;
  Cmd: WPARAM;
begin
  F := GetParentForm(Self);
  if not Assigned(F) or (F.Handle = 0) then
    Exit;
  case FKind of
    cbMinimize: Cmd := SC_MINIMIZE;
    cbMaximize: if IsZoomed(F.Handle) then Cmd := SC_RESTORE else Cmd := SC_MAXIMIZE;
  else
    Cmd := SC_CLOSE;
  end;
  PostMessageW(F.Handle, WM_SYSCOMMAND, Cmd, 0);
end;

function TCaptionButton.AutomationKind: TAutomationKind; begin Result := akButton; end;
function TCaptionButton.AutomationCanInvoke: Boolean; begin Result := True; end;
procedure TCaptionButton.AutomationInvoke; begin Perform; end;

function TCaptionButton.AutomationName: string;
begin
  { in the language shown, under the keys of the other caption bar's buttons (Vcl.CaptionButton): the text was
    Korean whatever the language }
  case FKind of
    cbMinimize: Result := SLangDef('caption.minimize', '최소화');
    cbMaximize:
      if Zoomed(Self) then
        Result := SLangDef('caption.restore', '이전 크기로 복원')
      else
        Result := SLangDef('caption.maximize', '최대화');
  else
    Result := SLangDef('caption.close', '닫기');
  end;
end;

{ TTitleBar }

constructor TTitleBar.Create(AOwner: TComponent);
var
  K: TCaptionButtonKind;
begin
  inherited Create(AOwner);
  Align := alTop;
  Height := 32;
  FShowIcon := True;
  for K := Low(K) to High(K) do
  begin
    FButtons[K] := TCaptionButton.CreateKind(Self, K);
    FButtons[K].Parent := Self;
  end;
end;

function TTitleBar.Button(AKind: TCaptionButtonKind): TCaptionButton;
begin
  Result := FButtons[AKind];
end;

const
  { between a side control and what is right of it }
  SideControlGap = 6;
  { what the caption's start keeps of the bar when side controls ask for room }
  SideControlMinLeft = 80;

procedure TTitleBar.LayoutChildren;
var
  K: TCaptionButtonKind;
  X: Single;
begin
  { not yet made while the constructor sets the bar's size }
  if FButtons[cbClose] = nil then
  begin
    inherited LayoutChildren;
    Exit;
  end;

  { what stands at the right first, without moving it: the aligned controls have the room before it }
  X := Width;
  for K := Low(K) to High(K) do
    if FButtons[K].Visible then
      X := X - FButtons[K].Width;
  var Room: Single := 0;
  if Assigned(FSideControls) then
    for var I := 0 to FSideControls.Count - 1 do
      if FSideControls[I].Visible then
        Room := Room + FSideControls[I].Width + SideControlGap;
  var Fits := X - Room >= SideControlMinLeft;
  FContentRight := if Fits then X - Room else X;
  inherited LayoutChildren;

  { the window buttons on the right, full height }
  X := Width;
  for K := High(K) downto Low(K) do
  begin
    { a hidden one (a dialog's minimize and maximize) takes no room }
    if not FButtons[K].Visible then
      Continue;
    X := X - FButtons[K].Width;
    FButtons[K].SetBounds(X, 0, FButtons[K].Width, Height);
  end;
  if FSideControls = nil then
    Exit;

  { the application's controls before them, the last nearest }
  for var I := FSideControls.Count - 1 downto 0 do
  begin
    var Side := FSideControls[I];
    if not Side.Visible then
      Continue;
    if Fits then
    begin
      X := X - Side.Width - SideControlGap;
      Side.SetBounds(X, (Height - Side.Height) / 2, Side.Width, Side.Height);
    end
    else
      { no room: outside, at its size (for when it comes back) }
      Side.SetBounds(-Side.Width - 1, (Height - Side.Height) / 2, Side.Width, Side.Height);
  end;
end;

const
  TitleIconSize = 16;
  { between the icon and what follows it: the caption, an aligned control }
  TitleIconGap = 8;

function TTitleBar.AlignRect: TRectF;
begin
  Result := inherited AlignRect;
  { the icon is not read for a bar that aligns nothing }
  var Aligned := False;
  for var I := 0 to ChildCount - 1 do
    if Children[I].Visible and (Children[I].Align <> alNone) then
      Aligned := True;
  if not Aligned then
    Exit;

  LoadIcon;
  var Icon := IconRect;
  if Icon.Right > 0 then
    Result.Left := Max(Result.Left, Icon.Right + TitleIconGap);
  Result.Right := Max(Result.Left, Min(Result.Right, FContentRight));
end;

function TTitleBar.CaptionRoom(var ALeft, ARight: Single): Boolean;
begin
  for var I := 0 to ChildCount - 1 do
  begin
    var Child := Children[I];
    if not Child.Visible then
      Continue;
    case Child.Align of
      alNone: ;
      alLeft: ALeft := Max(ALeft, Child.Left + Child.Width + TitleIconGap);
      alRight: ARight := Min(ARight, Child.Left);
    else
      Exit(False);
    end;
  end;
  Result := True;
end;

procedure TTitleBar.SetShowIcon(AValue: Boolean);
begin
  if FShowIcon = AValue then
    Exit;
  FShowIcon := AValue;
  LayoutChildren;
  Invalidate;
end;

procedure TTitleBar.AddSideControl(AControl: TControl; AOrder: Integer);
begin
  if AControl = nil then
    Exit;
  if FSideControls = nil then
  begin
    FSideControls := TList<TControl>.Create;
    FSideOrders := TList<Integer>.Create;
  end;
  if FSideControls.Contains(AControl) then
    Exit;
  { the application's form owns it as a rule, and may free it before the bar }
  AControl.FreeNotification(Self);
  AControl.Parent := Self;
  { before the first of a larger order: equal ones stay as they were added }
  var Place := FSideControls.Count;
  for var I := 0 to FSideOrders.Count - 1 do
    if FSideOrders[I] > AOrder then
    begin
      Place := I;
      Break;
    end;
  FSideControls.Insert(Place, AControl);
  FSideOrders.Insert(Place, AOrder);
  SideControlChanged;
end;

procedure TTitleBar.SideControlChanged;
begin
  LayoutChildren;
  Invalidate;
end;

function TTitleBar.ContentRight: Single;
begin
  Result := FContentRight;
end;

procedure TTitleBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation <> opRemove) or (FSideControls = nil) or not (AComponent is TControl) then
    Exit;
  var Place := FSideControls.IndexOf(TControl(AComponent));
  if Place < 0 then
    Exit;
  FSideControls.Delete(Place);
  FSideOrders.Delete(Place);
end;

function TTitleBar.AlignMargins: TRectF;
begin
  Result := inherited AlignMargins;
  if Parent is TForm then
    Result := TForm(Parent).BarMargins(Result);
end;

destructor TTitleBar.Destroy;
begin
  FreeAndNil(FSideControls);
  FreeAndNil(FSideOrders);
  FIcon.Free;
  inherited;
end;

function TTitleBar.IconRect: TRectF;
begin
  if not FShowIcon or (FIcon = nil) or FIcon.Empty then
    Exit(TRectF.Create(0, 0, 0, 0));
  var Left := ComputedStyle('caption').Padding;
  var Top := (Height - TitleIconSize) / 2;
  Result := TRectF.Create(Left, Top, Left + TitleIconSize, Top + TitleIconSize);
end;

procedure TTitleBar.LoadIcon;
begin
  if not FShowIcon then
    Exit;
  { loaded at the window's DPI (16 DIP sharp at 125 %, 150 % ...), again when it moves to another }
  var W := WindowControl;
  var Dpi: Cardinal := 96;
  if Assigned(W) and (W.Handle <> 0) then
    Dpi := GetDpiForWindow(W.Handle);
  if Dpi = 0 then
    Dpi := 96;
  if (FIcon = nil) or (FIconDpi <> Dpi) then
  begin
    if FIcon = nil then
      FIcon := TPicture.Create;
    FIconDpi := Dpi;
    var Pixels := Integer(TitleIconSize * Dpi div 96);
    var Icon := HICON(LoadImageW(ProgramInstance, 'MAINICON', IMAGE_ICON, Pixels, Pixels, 0));
    FIcon.LoadFromIcon(Icon);
    if Icon <> 0 then
      DestroyIcon(Icon);
  end;
end;

function TTitleBar.PaintIcon(ACanvas: TCanvas): Single;
begin
  Result := ComputedStyle('caption').Padding;
  LoadIcon;
  var Place := IconRect;
  if Place.Right <= Place.Left then
    Exit;
  ACanvas.DrawPicture(FIcon, Place.Left, Place.Top, TitleIconSize, TitleIconSize);
  Result := Place.Right + TitleIconGap;
end;

procedure TTitleBar.Paint(ACanvas: TCanvas);
var
  S, C: TStyle;
  F: TForm;
  W: Single;
begin
  S := ComputedStyle;
  ACanvas.PaintBox(0, 0, Width, Height, S);
  F := GetParentForm(Self);
  if not Assigned(F) then
    Exit;
  var CaptionLeft := PaintIcon(ACanvas);
  C := ComputedStyle('caption');
  { before the window's buttons that are there, and what the application put before them }
  var CaptionRight := ContentRight;
  if not CaptionRoom(CaptionLeft, CaptionRight) then
    Exit;
  W := CaptionRight - CaptionLeft - C.Padding;
  if W > 0 then
    ACanvas.DrawText(F.Caption, CaptionLeft, 0, W, Height, C);
end;

function TTitleBar.HitTest(X, Y: Single): LRESULT;
var
  C: TControl;
begin
  { the icon: the window's menu (a double click closes), as on Windows' own title bars }
  var Place := IconRect;
  if (Place.Right > Place.Left) and (X < Place.Right + 4) then
    Exit(HTSYSMENU);
  C := ControlAt(X, Y);
  if C is TCaptionButton then
    case TCaptionButton(C).Kind of
      cbMinimize: Exit(HTMINBUTTON);
      cbMaximize: Exit(HTMAXBUTTON);
    else
      Exit(HTCLOSE);
    end;
  { a control that takes input (an edit, a button) gets the mouse; the bar
    itself, labels and the empty part of a tab row drag the window }
  if (C = nil) or (C = Self) then
    Exit(HTCAPTION);
  var Above := C;
  while Assigned(Above) and (Above <> Self) do
  begin
    X := X - Above.Left;
    Y := Y - Above.Top;
    Above := Above.Parent;
  end;
  Result := if C.CaptionAt(X, Y) then HTCAPTION else HTCLIENT;
end;

function TTitleBar.AutomationKind: TAutomationKind; begin Result := akTitleBar; end;

function TTitleBar.AutomationName: string;
var
  F: TForm;
begin
  F := GetParentForm(Self);
  if Assigned(F) then Result := F.Caption else Result := '';
end;

{ every pixel of a 32-bit picture the same colour (a capture that caught nothing) }
function BitmapIsOneColour(APixels: PCardinal; ACount: Integer): Boolean;
begin
  Result := True;
  if (APixels = nil) or (ACount <= 1) then
    Exit;
  var First := APixels^;
  for var Index := 1 to ACount - 1 do
    if PCardinal(PByte(APixels) + Index * SizeOf(Cardinal))^ <> First then
      Exit(False);
end;

procedure TForm.SaveScreenshot(const AFileName: string; const AArea: TRect);
begin
  if not SameText(ExtractFileExt(AFileName), '.png') then
    raise Exception.Create('SaveScreenshot: a part of the form is saved as .png');
  if AArea.IsEmpty then
    raise Exception.Create('SaveScreenshot: an empty area');
  var BitmapFile := AFileName + '.bmp';
  try
    SaveScreenshot(BitmapFile);
    SaveClientBitmapAsPng(FHandle, BitmapFile, AFileName, AArea);
  finally
    SysUtils.DeleteFile(BitmapFile);
  end;
end;

procedure TForm.SaveScreenshot(const AFileName: string; AControl: Vcl.Base.Controls.TControl);
begin
  if not Assigned(AControl) or not Assigned(AControl.Parent) then
    raise Exception.Create('SaveScreenshot: no control on the form');
  var Step := AControl;
  while Assigned(Step) and (Step <> Self) do
  begin
    if not Step.Visible then
      raise Exception.Create('SaveScreenshot: ' + AControl.Name + ' is not showing');
    Step := Step.Parent;
  end;
  if Step <> Self then
    raise Exception.Create('SaveScreenshot: ' + AControl.Name + ' is not on this form');
  { its corner in the form's client area, whatever it is in (a scroll box, a page), in pixels }
  var Corner := AControl.PixelsToScreen(Point(0, 0));
  Win32.Graphics.Gdi.ScreenToClient(FHandle, Corner);
  var Zoom := GetDpiForWindow(FHandle) / 96;
  var Area := Rect(Corner.X, Corner.Y, Corner.X + Round(AControl.Width * Zoom), Corner.Y + Round(AControl.Height * Zoom));
  SaveScreenshot(AFileName, Area);
end;

procedure TForm.SaveScreenshot(const AFileName: string; AWholeWindow: Boolean);
var
  Stage: string;
  Module: HMODULE;
  ModName: array[0..260] of WideChar;
  R: TRect;
  W, H: Integer;
  DC, MemDC: HDC;
  Bmp, OldBmp: HBITMAP;
  BI: BITMAPINFO;
  Bits: Pointer;
  FH: BITMAPFILEHEADER;
  S: TFileStream;
  Size: Integer;
begin
  if SameText(ExtractFileExt(AFileName), '.png') then
  begin
    if AWholeWindow then
    begin
      Render;
      DwmFlush;
      var Width, Height: Integer;
      SaveWindowPicture(FHandle, AFileName, Width, Height);
    end
    else
    begin
      { the client area as a bitmap, then its corners }
      var BitmapFile := AFileName + '.bmp';
      try
        SaveScreenshot(BitmapFile);
        SaveClientBitmapAsPng(FHandle, BitmapFile, AFileName);
      finally
        SysUtils.DeleteFile(BitmapFile);
      end;
    end;
    Exit;
  end;
  if AWholeWindow then
    raise Exception.Create('SaveScreenshot: the whole window is saved as .png');
  Stage := 'render';
  try
  Render;
  Stage := 'dib';
  Win32.UI.WindowsAndMessaging.GetClientRect(FHandle, R);
  W := R.Right;
  H := R.Bottom;
  FillChar(BI, SizeOf(BI), 0);
  BI.bmiHeader.biSize := SizeOf(BI.bmiHeader);
  BI.bmiHeader.biWidth := W;
  BI.bmiHeader.biHeight := H;
  BI.bmiHeader.biPlanes := 1;
  BI.bmiHeader.biBitCount := 32;
  DC := GetDC(FHandle);
  MemDC := CreateCompatibleDC(DC);
  Bmp := CreateDIBSection(DC, BI, DIB_RGB_COLORS, Bits, 0, 0);
  OldBmp := SelectObject(MemDC, Bmp);
  try
    { PW_CLIENTONLY or PW_RENDERFULLCONTENT: captures Direct2D content }
    Stage := 'print';
    { Child windows (controls with a window of their own: the SC controls) present their drawing a little later
      (posted paints, timers), and PrintWindow reads the composed surface: taken too early it showed the form's
      own background only - one colour (the IDE on packages, never under a debugger: a race). So: everything
      redrawn now, composed, captured; and while the picture is still a single colour, what is pending is
      handled and it is taken again, for up to about two seconds. }
    var Printed := False;
    for var Attempt := 1 to 40 do
    begin
      RedrawWindow(FHandle, nil, 0, RDW_INVALIDATE or RDW_UPDATENOW or RDW_ALLCHILDREN);
      DwmFlush;
      Printed := PrintWindow(FHandle, MemDC, PW_CLIENTONLY or PW_RENDERFULLCONTENT);
      if not Printed or (W * H = 0) or not BitmapIsOneColour(PCardinal(Bits), W * H) then
        Break;
      var Pending: MSG;
      while PeekMessageW(Pending, 0, 0, 0, PM_REMOVE) do
      begin
        TranslateMessage(Pending);
        DispatchMessageW(Pending);
      end;
      Sleep(50);
    end;
    { what a debugger sees when the picture stays blank (lumidbg's output events) }
    if BitmapIsOneColour(PCardinal(Bits), W * H) then
      OutputDebugStringW(PWideChar(UnicodeString(Format('Vcl.Base.Forms: screenshot of %s is one colour (%dx%d printed=%s)',
        [ClassName, W, H, BoolToStr(Printed, True)]))));
    Stage := 'write';
    Size := W * H * 4;
    FillChar(FH, SizeOf(FH), 0);
    FH.bfType := $4D42;
    FH.bfOffBits := SizeOf(FH) + SizeOf(BI.bmiHeader);
    FH.bfSize := FH.bfOffBits + DWORD(Size);
    S := TFileStream.Create(AFileName, fmCreate);
    try
      S.WriteBuffer(FH, SizeOf(FH));
      S.WriteBuffer(BI.bmiHeader, SizeOf(BI.bmiHeader));
      S.WriteBuffer(Bits^, Size);
    finally
      S.Free;
    end;
  finally
    SelectObject(MemDC, OldBmp);
    DeleteObject(Bmp);
    DeleteDC(MemDC);
    ReleaseDC(FHandle, DC);
  end;
  except
    on E: Exception do
      begin
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, PWideChar(ExceptAddr), Module);
        GetModuleFileNameW(Module, ModName, 260);
        raise Exception.CreateFmt('SaveScreenshot (%s): %s at %p in %s (base %p)',
          [Stage, E.Message, ExceptAddr, string(UnicodeString(PWideChar(@ModName[0]))), Pointer(Module)]);
      end;
  end;
end;

{ TApplication }

procedure TApplication.Initialize;
begin
  { an elevated copy started for one task: run it and end }
  if RunElevatedRequest then
    Halt(ExitCode);
  SetCurrentProcessExplicitAppUserModelID(PWideChar(UnicodeString(AppUserModelID)));
  FInitialized := True;
  StartRunShot;
  EnforceInstances;
  SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
  D2DFactory;
  DWriteFactory;
end;

procedure TApplication.CreateForm(AClass: TComponentClass; out AReference);
begin
  AnswerFormCheck;
  var Made: TComponent;
  if (FMainForm = nil) and AClass.InheritsFrom(TForm) then
    FMakingMainForm := AClass;
  try
    { the variable first, as in Delphi: OnCreate, Loaded and the constructor may use it }
    Made := TComponent(AClass.NewInstance);
    TComponent(AReference) := Made;
    try
      Made.Create(Self);
    except
      TComponent(AReference) := nil;
      raise;
    end;
  finally
    FMakingMainForm := nil;
  end;
  if (FMainForm = nil) and (Made is TForm) then
    FMainForm := TForm(Made);
end;

procedure TApplication.SetMainForm(AForm: TForm);
begin
  FMainForm := AForm;
end;

procedure TApplication.Run;
begin
  AnswerFormCheck;
  if Assigned(FMainForm) then
    FMainForm.Show;
  while not FTerminated do
    HandleMessage;
  FTerminated := True;
end;

{ One message, and what it raises goes to HandleException (Delphi's HandleMessage): only a form's own window
  procedure caught exceptions, so one raised in a timer, in a control's utility window, in OnMessage or in a queued
  procedure went through Run and ended the program (in a modal loop, closed the dialog). }
function TApplication.HandleOne(var M: MSG): Boolean;
begin
  try
    Result := DispatchOne(M);
  except
    on E: Exception do
    begin
      Result := True;
      HandleException(E);
    end;
  end;
end;

function TApplication.DispatchOne(var M: MSG): Boolean;
begin
  Result := M.message <> WM_QUIT;
  if not Result then
    Exit;
  if (M.hwnd = 0) and (M.message = WM_UI_SYNC) then
  begin
    CheckSynchronize;
    Exit;
  end;
  if DropDeviceInput(M.message) then
    Exit;
  NoticeUserInput(M);
  var Handled := False;
  if Assigned(FOnMessage) then
    FOnMessage(M, Handled);
  for var Events in ApplicationEventsSnapshot do
    if not Handled and Assigned(Events.FOnMessage) then
      Events.FOnMessage(M, Handled);
  if Handled then
    Exit;
  if ((M.message = WM_KEYDOWN) or (M.message = WM_SYSKEYDOWN)) and IsShortCut(M) then
  begin
    if Vcl.Base.Controls.InputTracing then
      Vcl.Base.Controls.InputTrace('shortcut ' + IntToStr(M.wParam) + ' taken by the application');
    Exit;
  end;
  if (M.message = WM_SYSKEYDOWN) and Vcl.Base.Controls.InputTracing then
    Vcl.Base.Controls.InputTrace('syskey ' + IntToStr(M.wParam));
  TranslateMessage(M);
  var Outer := DispatchedMessage;
  DispatchedMessage := M.message;
  try
    DispatchMessageW(M);
  finally
    DispatchedMessage := Outer;
  end;
end;

procedure TApplication.Idle;
begin
  var Done := True;
  if Assigned(FOnIdle) then
    FOnIdle(Self, Done);
  for var Events in ApplicationEventsSnapshot do
    if Assigned(Events.FOnIdle) then
      Events.FOnIdle(Self, Done);
  if Done and Assigned(ActionIdleHook) then
    ActionIdleHook();
  if Done and not FTerminated then
    WaitMessage;
end;

procedure TApplication.HandleMessage;
var
  M: MSG;
begin
  if PeekMessageW(M, 0, 0, 0, PM_REMOVE) then
  begin
    if not HandleOne(M) then
      FTerminated := True;
  end
  else
    try
      Idle;
    except
      on E: Exception do
        HandleException(E);
    end;
end;

procedure TApplication.Terminate;
begin
  FTerminated := True;
  PostQuitMessage(0);
end;

procedure TApplication.ProcessMessages;
var
  M: MSG;
begin
  var Started := GetTickCount64;
  while PeekMessageW(M, 0, 0, 0, PM_REMOVE) do
  begin
    if not HandleOne(M) then
    begin
      FTerminated := True;
      Exit;
    end;
    { a timer comes when nothing else waits. One whose work takes longer than its interval (an animation painted
      slowly) is always due again: this would never come back }
    if (M.message = WM_TIMER) and (GetTickCount64 - Started > 100) then
      Break;
  end;
  try
    CheckSynchronize;
  except
    on E: Exception do
      HandleException(E);
  end;
end;

function TApplication.PumpUntil(const AUntil: TFunc<Boolean>; ATimeoutMs: Cardinal): Boolean;
var
  Start: QWord;
begin
  Start := GetTickCount64;
  repeat
    ProcessMessages;
    if AUntil() then
      Exit(True);
    MsgWaitForMultipleObjects(0, nil, False, 10, QS_ALLINPUT);
  until GetTickCount64 - Start > ATimeoutMs;
  Result := AUntil();
end;

const
  SyncWindowClass = 'LumiSync';

var
  { where WakeMain posts: a message-only window of the UI thread }
  GSyncWindow: HWND;

function RegisterPowerSettingNotification(ARecipient: HANDLE; const ASetting: TGUID; AFlags: DWORD): Pointer; stdcall;
  external 'user32.dll';

function SyncWndProc(AWnd: HWND; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
const
  PBT_POWERSETTINGCHANGE = $8013;
begin
  { the display of this session: 0 off, 1 on, 2 dimmed. Also told once at the start }
  if (AMsg = WM_POWERBROADCAST) and (AWParam = PBT_POWERSETTINGCHANGE) then
  begin
    var Setting := PPOWERBROADCAST_SETTING(ALParam);
    if IsEqualGUID(Setting^.PowerSetting, GUID_SESSION_DISPLAY_STATUS) and (Setting^.DataLength >= 1) then
      DisplayChanged(Setting^.Data[0] <> 0);
    Exit(1);
  end;
  if AMsg <> WM_UI_SYNC then
    Exit(DefWindowProcW(AWnd, AMsg, AWParam, ALParam));
  CheckSynchronize;
  Result := 0;
end;

procedure CreateSyncWindow;
var
  WindowClass: WNDCLASSEXW;
begin
  FillChar(WindowClass, SizeOf(WindowClass), 0);
  WindowClass.cbSize := SizeOf(WindowClass);
  WindowClass.lpfnWndProc := Win32.UI.WindowsAndMessaging.WNDPROC(@SyncWndProc);
  WindowClass.hInstance := ProgramInstance;
  WindowClass.lpszClassName := SyncWindowClass;
  RegisterClassExW(WindowClass);
  GSyncWindow := CreateWindowExW(0, SyncWindowClass, nil, 0, 0, 0, 0, 0, HWND_MESSAGE, 0, ProgramInstance, nil);
  { ends with the window }
  RegisterPowerSettingNotification(GSyncWindow, GUID_SESSION_DISPLAY_STATUS, 0);
end;

procedure TApplication.WakeMain(Sender: TObject);
begin
  { 주의: <b>창에 보낸다, 스레드 메시지가 아니라.</b> 창 없는 스레드 메시지는 OS 의 모달 루프(파일 대화상자,
    MessageBox, 끌기)가 디스패치하지 못해 <b>버린다</b> — 그런 창이 떠 있는 동안 다른 스레드의 Synchronize 가
    모두 멈췄다(열린 API 호출, 백그라운드 작업의 보고; 2026-12-08 메뉴 점검). 창 메시지는 어느 루프든 전한다. }
  if GSyncWindow <> 0 then
    PostMessageW(GSyncWindow, WM_UI_SYNC, 0, 0)
  else
    PostThreadMessageW(MainThreadID, WM_UI_SYNC, 0, 0);
end;

{ Unattended: an exception nobody handled ends the process with a message
  on standard error and exit code 217 - no dialog waits for a user. }
procedure UnattendedUnhandled(Obj: TObject; Addr: CodePointer; FrameCount: LongInt; Frame: PCodePointer);
var
  I: Integer;
  Msg: string;
begin
  if Obj is Exception then
    Msg := string(Exception(Obj).ClassName) + ': ' + Exception(Obj).Message
  else
    Msg := 'unhandled exception';
  try
    WriteLn(ErrOutput, 'An unhandled exception occurred at $', HexStr(Addr), ': ', Msg);
    for I := 0 to FrameCount - 1 do
      WriteLn(ErrOutput, '  $', HexStr(Frame[I]));
    Flush(ErrOutput);
  except
  end;
  { a GUI program's ErrOutput goes nowhere: the same in %TEMP%\lumi-unattended-error.txt (with lines when it has them) }
  try
    var Report := TStringList.Create;
    try
      Report.Add(Msg);
      Report.Add(BackTraceStrFunc(ExceptionLineAddress(Obj, Addr)));
      for I := 0 to FrameCount - 1 do
        Report.Add(BackTraceStrFunc(Frame[I]));
      Report.SaveToFile(IncludeTrailingPathDelimiter(GetEnvironmentVariable('TEMP')) + 'lumi-unattended-error.txt');
    finally
      Report.Free;
    end;
  except
  end;
  Halt(217);
end;


function ErrorCause(E: TObject; AAddress: Pointer): string;
begin
  if not (E is Exception) then
    Exit(SErrorOther);
  var Message := Exception(E).Message;
  if E is EAccessViolation then
  begin
    { the address it touched: near nil is a nil object's field }
    var Touched: NativeUInt := 0;
    var At := Pos(' at address ', Message);
    if At = 0 then
      At := Pos('address $', Message);
    if Assigned(AAddress) then
      Touched := NativeUInt(AAddress);
    Result := if (Touched < $10000) then SErrorNilObject else SErrorBadMemory;
  end
  else if E is EInvalidPointer then Result := SErrorDoubleFree
  else if E is EInvalidCast then Result := SErrorBadCast
  else if E is EConvertError then Result := SErrorConvert
  else if (E is EListError) or (E is EArgumentOutOfRangeException) then Result := SErrorIndex
  else if E is ERangeError then Result := SErrorRange
  else if E is EIntOverflow then Result := SErrorOverflow
  else if (E is EDivByZero) or (E is EZeroDivide) then Result := SErrorDivide
  else if E is EStackOverflow then Result := SErrorStack
  else if E is EOutOfMemory then Result := SErrorMemory
  else if E is EAbstractError then Result := SErrorAbstract
  else if (E is EInOutError) or (E is EFileNotFoundException) or (E is EStreamError) then Result := SErrorFile
  else if E is EOSError then Result := SErrorWindows
  else
    Result := '';
  if Result = '' then
    Result := Message
  else if Message <> '' then
    Result := Result + sLineBreak + sLineBreak + string(E.ClassName) + ': ' + Message;
end;

{ FPC's back trace line: "  $0000... Routine,  line 12 of source/x/File.pas" }
function ErrorSymbol(AAddress: CodePointer): string;
begin
  Result := '';
  var Module: HMODULE := 0;
  if (AAddress = nil) or not GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or
    GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, PWSTR(AAddress), Module) or (Module = 0) then
    Exit;
  var Base := PByte(Module);
  var Wanted := NativeUInt(AAddress) - NativeUInt(Module);
  var NameBuffer: array[0..MAX_PATH] of WideChar;
  NameBuffer[0] := #0;
  GetModuleFileNameW(Module, @NameBuffer[0], MAX_PATH);
  var ModuleName := ExtractFileName(string(PWideChar(@NameBuffer[0])));
  Result := ModuleName + Format(' +$%x', [Wanted]);
  try
    { the PE export table (a 64-bit image: its data directories 112 bytes into the optional header) }
    var NtHeaders := Base + PInteger(Base + $3C)^;
    if PCardinal(NtHeaders)^ <> $00004550 then
      Exit;
    var Optional := NtHeaders + 24;
    if PWord(Optional)^ <> $20B then
      Exit;
    var ExportRva := PCardinal(Optional + 112)^;
    var ExportSize := PCardinal(Optional + 116)^;
    if (ExportRva = 0) or (ExportSize = 0) then
      Exit;
    var Directory := Base + ExportRva;
    var NameCount := PCardinal(Directory + 24)^;
    var Functions := Base + PCardinal(Directory + 28)^;
    var Names := Base + PCardinal(Directory + 32)^;
    var Ordinals := Base + PCardinal(Directory + 36)^;
    var BestRva: Cardinal := 0;
    var BestName := '';
    for var Index := 0 to Integer(NameCount) - 1 do
    begin
      var Ordinal := PWord(Ordinals + 2 * Index)^;
      var FunctionRva := PCardinal(Functions + 4 * Ordinal)^;
      { a forwarded export points into the export table: no code }
      if (FunctionRva >= ExportRva) and (FunctionRva < ExportRva + ExportSize) then
        Continue;
      if (FunctionRva <= Wanted) and (FunctionRva > BestRva) then
      begin
        BestRva := FunctionRva;
        BestName := string(PAnsiChar(Base + PCardinal(Names + 4 * Index)^));
      end;
    end;
    if BestName <> '' then
      Result := Format('%s: %s + $%x', [ModuleName, BestName, Wanted - BestRva]);
  except
    { a module read wrongly: its name and offset are still something }
  end;
end;

function ErrorPlace(AAddress: CodePointer): string;
begin
  Result := '';
  if AAddress = nil then
    Exit;
  { FPC writes "Routine,  line N of File" (two spaces): one is enough to look for }
  var Line := Trim(string(BackTraceStrFunc(AAddress)));
  while Pos('  ', Line) > 0 do
    Line := Line.Replace('  ', ' ');
  var LineAt := Pos(', line ', Line);
  var OfAt := Pos(' of ', Line);
  if (LineAt = 0) or (OfAt < LineAt) then
    Exit;
  var Routine := Trim(Copy(Line, 1, LineAt - 1));
  if Routine.StartsWith('$') and (Pos(' ', Routine) > 0) then
    Routine := Trim(Copy(Routine, Pos(' ', Routine) + 1, MaxInt));
  var LineNumber := Trim(Copy(Line, LineAt + Length(', line '), OfAt - LineAt - Length(', line ')));
  var FileName := ExtractFileName(Trim(Copy(Line, OfAt + 4, MaxInt)).Replace('/', '\'));
  Result := Format('%s %s줄 (%s)', [FileName, LineNumber, Routine]);
end;

type
  TTaskDialogIndirectProc = function(constref AConfig: TASKDIALOGCONFIG; AButton: PInteger; ARadio: PInteger;
    AVerify: PBOOL): HRESULT; stdcall;

const
  ErrorCopyButton = 100;
  ErrorReportButton = 101;
  ErrorContinueButton = 101;
  ErrorQuitButton = 102;

var
  GErrorReportText: string;

type
  { kernel32's activation context: Common Controls 6 (the task dialog) for a program without that manifest }
  TActCtxW = record
    cbSize: Cardinal;
    dwFlags: Cardinal;
    lpSource: PWideChar;
    wProcessorArchitecture: Word;
    wLangId: Word;
    lpAssemblyDirectory: PWideChar;
    lpResourceName: PWideChar;
    lpApplicationName: PWideChar;
    hModule: HMODULE;
  end;

function CreateActCtxW(constref AActCtx: TActCtxW): THandle; stdcall; external 'kernel32.dll';
function ActivateActCtx(AActCtx: THandle; out ACookie: NativeUInt): BOOL; stdcall; external 'kernel32.dll';
function DeactivateActCtx(AFlags: Cardinal; ACookie: NativeUInt): BOOL; stdcall; external 'kernel32.dll';
procedure ReleaseActCtx(AActCtx: THandle); stdcall; external 'kernel32.dll';
function GetSystemDirectoryW(ABuffer: PWideChar; ASize: Cardinal): Cardinal; stdcall; external 'kernel32.dll';

{ shell32's manifest (resource 124) asks for Common Controls 6: under it comctl32 is the one with the task
  dialog }
function CommonControls6Context: THandle;
begin
  var SystemDir: array[0..MAX_PATH] of WideChar;
  GetSystemDirectoryW(@SystemDir[0], MAX_PATH);
  var Source := UnicodeString(PWideChar(@SystemDir[0])) + '\shell32.dll';
  var Context := Default(TActCtxW);
  Context.cbSize := SizeOf(Context);
  Context.dwFlags := $8 or $4;   { ACTCTX_FLAG_RESOURCE_NAME_VALID, ACTCTX_FLAG_ASSEMBLY_DIRECTORY_VALID }
  Context.lpSource := PWideChar(Source);
  Context.lpAssemblyDirectory := @SystemDir[0];
  Context.lpResourceName := PWideChar(124);
  Result := CreateActCtxW(Context);
end;

var
  { the call stack the error window shows, in a box of its own that scrolls (a task dialog's own text grows
    with it, past the screen) }
  GErrorFramesText: UnicodeString;
  GErrorFramesBox: HWND;
  GErrorFramesFont: HFONT;

const
  { the empty lines the content ends with: the room the call stack's box takes, above the buttons }
  ErrorFramesLines = 12;

{ a line of the dialog's text at ADpi, a little under the real one (Segoe UI's is about 4/3 of its size): the box
  never reaches the text above it }
function ErrorLineHeight(ADpi: Cardinal): Integer;
begin
  Result := 16 * Integer(ADpi) div 96;
  var Metrics := Default(NONCLIENTMETRICSW);
  Metrics.cbSize := SizeOf(Metrics);
  if SystemParametersInfoForDpi(Cardinal(SPI_GETNONCLIENTMETRICS), SizeOf(Metrics), @Metrics, 0, ADpi) then
    Result := Abs(Metrics.lfMessageFont.lfHeight) * 5 div 4;
end;

{ the top of the task dialog's buttons in AHost's client coordinates, -1 when not found. They are no windows (the
  dialog draws them; on Windows 11 on the content's own background), so the dialog is drawn once and its right half
  read from the bottom up: the first rows with anything on them are the buttons, the empty row above them their top }
function ErrorButtonStripTop(AHost: HWND; const AClient: TRect): Integer;
begin
  Result := -1;
  var Width := AClient.Right - AClient.Left;
  var Height := AClient.Bottom - AClient.Top;
  if (Width <= 0) or (Height <= 0) then
    Exit;
  var ScreenDC := GetDC(0);
  var MemDC := CreateCompatibleDC(ScreenDC);
  var Bitmap := CreateCompatibleBitmap(ScreenDC, Width, Height);
  var OldBitmap := SelectObject(MemDC, HGDIOBJ(Bitmap));
  try
    { PW_CLIENTONLY or PW_RENDERFULLCONTENT }
    if not PrintWindow(AHost, MemDC, PRINT_WINDOW_FLAGS(3)) then
      Exit;
    var Background := GetPixel(MemDC, 4, Height - 2);
    var InButtons := False;
    for var Y := Height - 3 downto 0 do
    begin
      var Empty := True;
      for var X := Width div 2 to Width - 3 do
        if GetPixel(MemDC, X, Y) <> Background then
        begin
          Empty := False;
          Break;
        end;
      if not Empty then
        InButtons := True
      else if InButtons then
        Exit(Y + 1);
    end;
  finally
    SelectObject(MemDC, OldBitmap);
    DeleteObject(HGDIOBJ(Bitmap));
    DeleteDC(MemDC);
    ReleaseDC(0, ScreenDC);
  end;
end;

{ the call stack's box in the room the content's empty lines leave, just above the buttons: the buttons stay at the
  bottom (user) }
procedure PlaceErrorFramesBox(ADialog: HWND);
begin
  var Dpi := GetDpiForWindow(ADialog);
  if Dpi = 0 then
    Dpi := 96;
  var Margin := 12 * Integer(Dpi) div 96;
  { the box is the content's child (the task dialog draws its text there): above the text's background }
  var Host := FindWindowExW(ADialog, 0, 'DirectUIHWND', nil);
  if Host = 0 then
    Host := ADialog;
  var Client: TRect;
  Win32.UI.WindowsAndMessaging.GetClientRect(Host, Client);
  var Bottom := Client.Bottom - Margin;
  var StripTop := ErrorButtonStripTop(Host, Client);
  if StripTop > 0 then
    Bottom := StripTop - Margin;
  var BoxHeight := ErrorFramesLines * ErrorLineHeight(Dpi) - Margin;
  Client.Bottom := Bottom - BoxHeight;
  if GErrorFramesBox = 0 then
  begin
    { a list, a row per frame: file, line, routine (user: the call stack in a list view - in one text the columns
      did not line up and a long routine ran out of the box) }
    GErrorFramesBox := CreateWindowExW(WS_EX_CLIENTEDGE, WC_LISTVIEWW, nil,
      WINDOW_STYLE(Cardinal(WS_CHILD) or Cardinal(WS_VISIBLE) or Cardinal(WS_TABSTOP) or LVS_REPORT or
      LVS_SHOWSELALWAYS or LVS_NOSORTHEADER), Margin, Client.Bottom, Client.Right - 2 * Margin, BoxHeight,
      Host, 0, ProgramInstance, nil);
    SendMessageW(GErrorFramesBox, LVM_SETEXTENDEDLISTVIEWSTYLE, 0, LVS_EX_FULLROWSELECT or LVS_EX_DOUBLEBUFFER);
    var Metrics := Default(NONCLIENTMETRICSW);
    Metrics.cbSize := SizeOf(Metrics);
    if SystemParametersInfoForDpi(Cardinal(SPI_GETNONCLIENTMETRICS), SizeOf(Metrics), @Metrics, 0, Dpi) then
    begin
      GErrorFramesFont := CreateFontIndirectW(Metrics.lfMessageFont);
      SendMessageW(GErrorFramesBox, WM_SETFONT, WPARAM(GErrorFramesFont), 1);
    end;

    var Titles: array[0..2] of UnicodeString := [UnicodeString(SErrorColumnFile), UnicodeString(SErrorColumnLine),
      UnicodeString(SErrorColumnRoutine)];
    var Widths: array[0..2] of Integer := [180, 48, 200];
    for var Column := 0 to 2 do
    begin
      var Info := Default(LVCOLUMNW);
      Info.mask := LVCF_TEXT or LVCF_WIDTH or LVCF_FMT or LVCF_SUBITEM;
      Info.fmt := if Column = 1 then LVCFMT_RIGHT else LVCOLUMNW_FORMAT(0);
      Info.cx := Widths[Column] * Integer(Dpi) div 96;
      Info.pszText := PWideChar(Titles[Column]);
      Info.iSubItem := Column;
      SendMessageW(GErrorFramesBox, LVM_INSERTCOLUMNW, Column, LPARAM(@Info));
    end;

    { a frame ErrorPlace wrote: "File N줄 (Routine)"; a module's: "MODULE.DLL: Symbol + $N" or "module.exe +$N" - the
      module in the file's column, the rest in the routine's (user: in the file's column it was cut off) }
    var Row := 0;
    for var Line in string(GErrorFramesText).Split([sLineBreak]) do
    begin
      if Trim(Line) = '' then
        Continue;
      var Parts: array[0..2] of UnicodeString := [UnicodeString(Trim(Line)), '', ''];
      var Open := Pos(' (', Line);
      var Space := Pos(' ', Line);
      if (Open > 0) and Line.EndsWith(')') and (Space > 0) and (Space < Open) then
      begin
        var Head := Copy(Line, 1, Open - 1);
        var LastSpace := LastDelimiter(' ', Head);
        var Number := Copy(Head, LastSpace + 1, MaxInt);
        var Digits := 0;
        while (Digits < Length(Number)) and CharInSet(Number[Digits + 1], ['0'..'9']) do
          Inc(Digits);
        if (LastSpace > 0) and (Digits > 0) then
        begin
          Parts[0] := UnicodeString(Copy(Head, 1, LastSpace - 1));
          Parts[1] := UnicodeString(Copy(Number, 1, Digits));
          Parts[2] := UnicodeString(Copy(Line, Open + 2, Length(Line) - Open - 2));
        end;
      end;
      if Parts[1] = '' then
      begin
        var Text := Trim(Line);
        var Colon := Pos(': ', Text);
        var Offset := Pos(' +$', Text);
        if Colon > 0 then
        begin
          Parts[0] := UnicodeString(Copy(Text, 1, Colon - 1));
          Parts[2] := UnicodeString(Trim(Copy(Text, Colon + 2, MaxInt)));
        end
        else if Offset > 0 then
        begin
          Parts[0] := UnicodeString(Copy(Text, 1, Offset - 1));
          Parts[2] := UnicodeString(Trim(Copy(Text, Offset + 1, MaxInt)));
        end;
      end;
      var Item := Default(LVITEMW);
      Item.mask := LVIF_TEXT;
      Item.iItem := Row;
      Item.pszText := PWideChar(Parts[0]);
      SendMessageW(GErrorFramesBox, LVM_INSERTITEMW, 0, LPARAM(@Item));
      for var Column := 1 to 2 do
      begin
        Item.iSubItem := Column;
        Item.pszText := PWideChar(Parts[Column]);
        SendMessageW(GErrorFramesBox, LVM_SETITEMTEXTW, Row, LPARAM(@Item));
      end;
      Inc(Row);
    end;
    { the routine's column to the box's right edge }
    SendMessageW(GErrorFramesBox, LVM_SETCOLUMNWIDTH, 2, LPARAM(LVSCW_AUTOSIZE_USEHEADER));
  end
  else
  begin
    SetWindowPos(GErrorFramesBox, 0, Margin, Client.Bottom, Client.Right - 2 * Margin, BoxHeight,
      SWP_NOZORDER or SWP_NOACTIVATE);
    ShowWindow(GErrorFramesBox, SW_SHOW);
  end;
end;


function ErrorDialogCallback(AHwnd: HWND; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; ARefData: NativeInt): HRESULT; stdcall;
begin
  Result := S_OK;
  { the call stack's box: there while the details are open (the dialog sizes itself again on the toggle) }
  { placed at the first tick, once the dialog has been drawn: the box goes above the buttons it draws (at
    TDN_CREATED nothing is drawn yet) }
  if (AMsg = Cardinal(TDN_TIMER)) and (GErrorFramesBox = 0) then
  begin
    PlaceErrorFramesBox(AHwnd);
  end
  else if AMsg = Cardinal(TDN_DESTROYED) then
  begin
    GErrorFramesBox := 0;
    if GErrorFramesFont <> 0 then
      DeleteObject(GErrorFramesFont);
    GErrorFramesFont := 0;
  end;
  if (AMsg = Cardinal(TDN_BUTTON_CLICKED)) and (AWParam = ErrorCopyButton) then
  begin
    try
      Clipboard.AsText := GErrorReportText;
    except
    end;
    { the window stays }
    Result := S_FALSE;
  end
  else if (AMsg = Cardinal(TDN_BUTTON_CLICKED)) and (AWParam = ErrorReportButton) then
  begin
    try
      ErrorReportAction(GErrorReportText);
    except
      { an error in the report of an error: the window with the first one is still there }
    end;
    Result := S_FALSE;
  end;
end;

var
  { the exception is only compared, never used: it is gone after it was handled }
  GRefusal: TObject;
  GRefusalHint: string;

procedure SetRefusalHint(E: TObject; const AHint: string);
begin
  GRefusal := E;
  GRefusalHint := AHint;
end;

function RefusalHint(E: TObject): string;
begin
  Result := if Assigned(E) and (E = GRefusal) then GRefusalHint else '';
end;

function ShowErrorReport(E: TObject; AAddress: CodePointer; AFrameCount: Integer; AFrames: PCodePointer;
  AFatal: Boolean): Boolean;
begin
  Result := not AFatal;
  var Cause := ErrorCause(E, nil);
  if E is EAccessViolation then
  begin
    { the address it touched is in the message: "Access violation ... address $0000000000000010" }
    var Text := Exception(E).Message;
    var Dollar := LastDelimiter('$', Text);
    var Touched: Int64 := -1;
    if (Dollar > 0) and TryStrToInt64('$' + Copy(Text, Dollar + 1, 16), Touched) and (Touched >= $10000) then
      Cause := ErrorCause(E, Pointer(NativeUInt(Touched)))
    else
      Cause := ErrorCause(E, nil);
  end;
  { where: the first frame with line information, the raising one first }
  var RaisedAt := ExceptionLineAddress(E, AAddress);
  var Place := ErrorPlace(RaisedAt);
  var Frames := TStringList.Create;
  try
    { each frame: its file and line when the module has them, else the routine its module exports there }
    var FrameText := function(AFrame: CodePointer): string
      begin
        Result := ErrorPlace(AFrame);
        if Result = '' then
          Result := ErrorSymbol(AFrame);
        if Result = '' then
          Result := Trim(string(BackTraceStrFunc(AFrame)));
      end;
    Frames.Add(FrameText(RaisedAt));
    var Addresses: TArray<CodePointer> := [RaisedAt];
    for var Index := 0 to WithoutStartFrames(AFrames, AFrameCount) - 1 do
    begin
      var Frame := AFrames[Index];
      Addresses := Addresses + [Frame];
      Frames.Add(FrameText(Frame));
      if Place = '' then
        Place := ErrorPlace(Frame);
    end;
    if Place = '' then
      Place := ErrorSymbol(AAddress);
    var Where := if Place <> '' then Format(SErrorWhere, [Place]) else
      Format(SErrorNoPlace, [ExtractFileName(ParamStr(0)) + ' $' + HexStr(AAddress)]);
    var Kind := if E is Exception then string(E.ClassName) + ': ' + Exception(E).Message else string(E.ClassName);
    { why the stack has no lines: said, so that a list of addresses is not taken for the whole truth }
    var Unknown := ModulesWithoutLines(Addresses);
    if Length(Unknown) > 0 then
      Kind := Kind + sLineBreak + Format(SErrorNoDebugInfo, [string.Join(', ', Unknown)]);
    GErrorReportText := Cause + sLineBreak + Where + sLineBreak + sLineBreak + Kind + sLineBreak +
      Frames.Text + sLineBreak + ParamStr(0) + sLineBreak + DateTimeToStr(Now);
    { kept too: errors.log in the application's logs folder (TAppInfo.Paths.Logs), the newest at the end (the last
      200 KB) - what a user can send, what the window showed }
    try
      var LogFolder := IncludeTrailingPathDelimiter(TAppInfo.Paths.Logs);
      ForceDirectories(LogFolder);
      var Log := TStringList.Create;
      try
        if FileExists(LogFolder + 'errors.log') then
          Log.LoadFromFile(LogFolder + 'errors.log', TEncoding.UTF8);
        while (Log.Count > 0) and (Length(Log.Text) > 200000) do
          Log.Delete(0);
        Log.Add('---- ' + DateTimeToStr(Now));
        Log.Add(GErrorReportText);
        Log.SaveToFile(LogFolder + 'errors.log', TEncoding.UTF8);
      finally
        Log.Free;
      end;
    except
      { the log is a help, never a second error }
    end;
    var ActCtx := CommonControls6Context;
    var Cookie: NativeUInt := 0;
    var Activated := (ActCtx <> THandle(-1)) and ActivateActCtx(ActCtx, Cookie);
    var Library_ := LoadLibraryW('comctl32.dll');
    var Indirect: TTaskDialogIndirectProc := nil;
    if Library_ <> 0 then
      Indirect := TTaskDialogIndirectProc(GetProcAddress(Library_, 'TaskDialogIndirect'));
    try
    var Title := ExtractFileName(ChangeFileExt(ParamStr(0), '')) + ' - ' + SErrorTitle;
    if not Assigned(Indirect) then
    begin
      { no task dialog (comctl32 v5): a plain box with the same text }
      MessageBoxW(OwnerForDialog, PWideChar(UnicodeString(GErrorReportText)), PWideChar(UnicodeString(Title)), MB_ICONERROR or MB_OK);
      Exit;
    end;
    var Buttons: array[0..3] of TASKDIALOG_BUTTON;
    var Count := 0;
    var TextCopy := UnicodeString(SErrorCopy);
    var TextContinue := UnicodeString(SErrorContinue);
    var TextQuit := UnicodeString(if AFatal then SErrorClose else SErrorQuit);
    if not AFatal then
    begin
      Buttons[Count].nButtonID := ErrorContinueButton;
      Buttons[Count].pszButtonText := PWideChar(TextContinue);
      Inc(Count);
    end;
    Buttons[Count].nButtonID := ErrorQuitButton;
    Buttons[Count].pszButtonText := PWideChar(TextQuit);
    Inc(Count);
    Buttons[Count].nButtonID := ErrorCopyButton;
    Buttons[Count].pszButtonText := PWideChar(TextCopy);
    Inc(Count);
    var TextReport := UnicodeString('');
    if Assigned(ErrorReportAction) and Assigned(ErrorReportCaption) then
    begin
      TextReport := UnicodeString(ErrorReportCaption());
      Buttons[Count].nButtonID := ErrorReportButton;
      Buttons[Count].pszButtonText := PWideChar(TextReport);
      Inc(Count);
    end;
    var WideTitle := UnicodeString(Title);
    var WideCause := UnicodeString(Cause);
    { where, then the exception; its call stack in the box below, always there - no Details toggle (user: toggled
      over and over the window went wrong; the call stack has to be seen anyway) }
    var WayBack := RefusalHint(E);
    if WayBack <> '' then
      Kind := Kind + sLineBreak + WayBack;
    var WideWhere := UnicodeString(Where + #10 + Kind + StringOfChar(#10, ErrorFramesLines) + #$00A0);  { a last character: trailing empty lines are not dropped }
    GErrorFramesText := UnicodeString(Frames.Text.TrimRight);
    GErrorFramesBox := 0;
    var Config := Default(TASKDIALOGCONFIG);
    Config.cbSize := SizeOf(Config);
    Config.hwndParent := DialogOwnerWindow;
    { the call stack shown at once (the user: when such an error comes, the call stack has to be seen) }
    Config.dwFlags := TDF_ALLOW_DIALOG_CANCELLATION or TDF_SIZE_TO_CONTENT or TDF_CALLBACK_TIMER;
    Config.pszWindowTitle := PWideChar(WideTitle);
    { wide enough for the call stack's three columns, no more (dialog units, about 1.75 pixels each at 100%; user:
      400 was needlessly wide) }
    Config.cxWidth := 290;
    Config.Anonymous1.pszMainIcon := TD_ERROR_ICON;
    Config.pszMainInstruction := PWideChar(WideCause);
    Config.pszContent := PWideChar(WideWhere);
    Config.cButtons := Count;
    Config.pButtons := @Buttons[0];
    Config.nDefaultButton := if AFatal then ErrorQuitButton else ErrorContinueButton;
    Config.pfCallback := ErrorDialogCallback;
    var Pressed := 0;
    if Indirect(Config, @Pressed, nil, nil) >= 0 then
      Result := not AFatal and (Pressed <> ErrorQuitButton);
    finally
      if Activated then
        DeactivateActCtx(0, Cookie);
      if ActCtx <> THandle(-1) then
        ReleaseActCtx(ActCtx);
    end;
  finally
    Frames.Free;
  end;
end;

{ an exception nothing caught (outside the message loop): the error window, then the end }
procedure FriendlyUnhandled(Obj: TObject; Addr: CodePointer; FrameCount: LongInt; Frame: PCodePointer);
begin
  try
    { a test program: told in its output, nobody is there to close a window }
    if not (Obj is Exception) or not Assigned(ApplicationExceptionTaker) or not ApplicationExceptionTaker(Exception(Obj), Addr) then
      ShowErrorReport(Obj, Addr, FrameCount, Frame, True);
  except
  end;
  Halt(217);
end;

procedure TApplication.SetUnattended(AValue: Boolean);
begin
  FUnattended := AValue;
  { a test reads colours right after a change: no transitions }
  Vcl.Base.Controls.ReduceMotion := AValue;
  if AValue then
    ExceptProc := UnattendedUnhandled;
end;

procedure TApplication.HandleException(E: Exception);
var
  Module: HMODULE;
  ModName: array[0..260] of WideChar;
begin
  { Abort: the silent end of what was going on, nobody's error (Delphi) }
  if E is EAbort then
    Exit;
  try
    { where it happened, so that a tool can map it to a symbol }
    ModName[0] := #0;
    if GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, PWideChar(ExceptAddr), Module) then
      GetModuleFileNameW(Module, ModName, 260)
    else
      Module := 0;
    FLastError := Format('%s: %s at %p in %s (base %p)', [string(E.ClassName), E.Message, ExceptAddr,
      ExtractFileName(string(UnicodeString(PWideChar(@ModName[0])))), Pointer(Module)]);
    var Handled := Assigned(FOnException);
    if Assigned(FOnException) then
      FOnException(Self, E);
    for var Events in ApplicationEventsSnapshot do
      if Assigned(Events.FOnException) then
      begin
        Handled := True;
        Events.FOnException(Self, E);
      end;
    if not Handled and Assigned(ApplicationExceptionTaker) and ApplicationExceptionTaker(E, ExceptAddr) then
    begin
      EndModalLoops;
      Exit;
    end;
    { nobody listens: the exception report (the project's option), then the error window, as Delphi's
      Application.ShowException - but saying what and where }
    if not Handled then
      WriteExceptionReport(E, ExceptAddr, ExceptFrameCount, ExceptFrames);
    if not Handled and not FUnattended then
      if not ShowErrorReport(E, ExceptAddr, ExceptFrameCount, ExceptFrames, False) then
        Halt(1);
  finally
    SetRefusalHint(nil, '');
  end;
end;

procedure TApplication.ShowException(E: Exception);
begin
  if E = nil then
    Exit;
  if FUnattended then
    WriteExceptionReport(E, ExceptAddr, ExceptFrameCount, ExceptFrames)
  { a running unit test: an error of it, and no window that waits for somebody }
  else if Assigned(ApplicationExceptionTaker) and ApplicationExceptionTaker(E, ExceptAddr) then
    EndModalLoops
  else if not ShowErrorReport(E, ExceptAddr, ExceptFrameCount, ExceptFrames, False) then
    Halt(1);
end;

procedure TApplication.ActiveChanged(AActive: Boolean);
begin
  if FActive = AActive then
    Exit;
  FActive := AActive;
  var Event := if AActive then FOnActivate else FOnDeactivate;
  if Assigned(Event) then
    Event(Self);
  for var Events in ApplicationEventsSnapshot do
  begin
    Event := if AActive then Events.FOnActivate else Events.FOnDeactivate;
    if Assigned(Event) then
      Event(Self);
  end;
end;

function TApplication.GetFieldKeys: TFieldKeys;
begin
  if not Assigned(FFieldKeys) then
    FFieldKeys := TFieldKeys.Create;
  Result := FFieldKeys;
end;

procedure TApplication.TellModal(ABegins: Boolean);
begin
  var Event := if ABegins then FOnModalBegin else FOnModalEnd;
  if Assigned(Event) then
    Event(Self);
  for var Events in ApplicationEventsSnapshot do
    { one that a handler before it freed is not in the list any more }
    if ApplicationEventsList.Contains(Events) then
    begin
      Event := if ABegins then Events.FOnModalBegin else Events.FOnModalEnd;
      if Assigned(Event) then
        Event(Self);
    end;
end;

procedure TApplication.ModalStarted;
begin
  if GetCurrentThreadId <> MainThreadID then
    Exit;
  Inc(FModalLevel);
  if FModalLevel > 1 then
    Exit;
  try
    TellModal(True);
  except
    { nothing opens: what the handlers did is undone, and the first modal window is still to come }
    ModalFinished;
    raise;
  end;
end;

procedure TApplication.ModalFinished;
begin
  if (GetCurrentThreadId <> MainThreadID) or (FModalLevel = 0) then
    Exit;
  try
    { still counted: a message box a handler shows does not begin it all again }
    if FModalLevel = 1 then
      TellModal(False);
  finally
    Dec(FModalLevel);
  end;
end;

function TApplication.GetFinishBeforeCommands: Boolean;
begin
  Result := not FCommandsDoNotFinish;
end;

procedure TApplication.SetFinishBeforeCommands(AValue: Boolean);
begin
  FCommandsDoNotFinish := not AValue;
end;

function TApplication.IsShortCut(const M: MSG): Boolean;
begin
  var Shift: TShiftState := [];
  if GetKeyState(VK_SHIFT) < 0 then
    Include(Shift, ssShift);
  if GetKeyState(VK_CONTROL) < 0 then
    Include(Shift, ssCtrl);
  if GetKeyState(VK_MENU) < 0 then
    Include(Shift, ssAlt);
  var Key := Word(M.wParam);
  Result := False;
  if Assigned(FOnShortCut) then
    FOnShortCut(Key, Shift, Result);
  for var Events in ApplicationEventsSnapshot do
    if not Result and Assigned(Events.FOnShortCut) then
      Events.FOnShortCut(Key, Shift, Result);
  { then the actions of the active form: the key that is the shortcut of one of them runs it }
  var ActiveForm := FormOfWindow(GetActiveWindow);
  { not the keys the focused control edits its text with: Del and Ctrl+C in an edit are the edit's }
  if not Result and Assigned(ActiveForm) and Assigned(ActiveForm.FocusedControl) and
    ActiveForm.FocusedControl.EditsWithKey(Key, Shift) then
    Exit;
  if not Result then
  begin
    var Code: Integer := Key;
    if ssShift in Shift then
      Code := Code or scShift;
    if ssCtrl in Shift then
      Code := Code or scCtrl;
    if ssAlt in Shift then
      Code := Code or scAlt;
    { what the key means in the field being filled in, before what it means anywhere }
    if Assigned(ActiveForm) and Assigned(FieldKeyPresser) and
      FieldKeyPresser(ActiveForm, TShortCut(Code), M.lParam and (1 shl 30) <> 0) then
      Exit(True);
    Result := ActionShortCut(ActiveForm, TShortCut(Code));
    if not Result and Assigned(ActiveForm) then
    begin
      var FurtherForm := ActiveForm.ShortCutForm;
      if Assigned(FurtherForm) then
        Result := ActionShortCut(FurtherForm, TShortCut(Code));
    end;
  end;
end;

{ ---- TApplicationEvents ---- }

constructor TApplicationEvents.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  if not Assigned(ApplicationEventsList) then
    ApplicationEventsList := TList<TApplicationEvents>.Create;
  ApplicationEventsList.Add(Self);
end;

destructor TApplicationEvents.Destroy;
begin
  if Assigned(ApplicationEventsList) then
    ApplicationEventsList.Remove(Self);
  inherited Destroy;
end;

{ ---- light and dark ---- }

{ Windows' app theme: Settings > Personalization > Colors > app mode }
function WindowsAppsDark: Boolean;
var
  Value, Size: Cardinal;
begin
  Size := SizeOf(Value);
  Result := (RegGetValueW(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize',
    'AppsUseLightTheme', RRF_RT_REG_DWORD, nil, @Value, @Size) = 0) and (Value = 0);
end;

{ the frame Windows draws (border, shadow, the caption of a form without a
  title bar of its own) in the scheme in effect }
procedure ApplyFrameScheme(AWnd: HWND);
var
  Dark: BOOL;
begin
  Dark := DarkScheme;
  DwmSetWindowAttribute(AWnd, Cardinal(DWMWA_USE_IMMERSIVE_DARK_MODE), @Dark, SizeOf(Dark));
end;

function TApplication.GetColorScheme: TColorScheme;
begin
  Result := Vcl.Styles.ColorScheme;
end;

procedure TApplication.SetColorScheme(AValue: TColorScheme);
begin
  var WasDark := DarkScheme;
  Vcl.Styles.SetColorScheme(AValue);
  RestyleForms;
  if (DarkScheme <> WasDark) and Assigned(FOnColorSchemeChanged) then
    FOnColorSchemeChanged(Self);
end;

procedure TApplication.RestyleForms;
begin
  StylesChanged;
  for var Index := 0 to ComponentCount - 1 do
    if Components[Index] is TForm then
    begin
      var Form := TForm(Components[Index]);
      if Form.Handle <> 0 then
      begin
        ApplyFrameScheme(Form.Handle);
        Form.RequestPaint;
      end;
    end;
end;

function TApplication.CallWindowHooks(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AResult: LRESULT): Boolean;
begin
  var Message := Default(System.Internal.SharedTypes.TMessage);
  Message.msg := AMsg;
  Message.wParam := AWParam;
  Message.lParam := ALParam;
  { a copy: a hook may unhook itself (or another) while it runs }
  var Hooks := Copy(FWindowHooks);
  for var I := 0 to High(Hooks) do
    if Hooks[I](Message) then
    begin
      AResult := Message.Result;
      Exit(True);
    end;
  AResult := 0;
  Result := False;
end;

procedure TApplication.HookMainWindow(AHook: TWindowHook);
begin
  if not Assigned(AHook) then
    Exit;
  SetLength(FWindowHooks, Length(FWindowHooks) + 1);
  FWindowHooks[High(FWindowHooks)] := AHook;
end;

procedure TApplication.UnhookMainWindow(AHook: TWindowHook);
begin
  { the first one added of that method, as Delphi takes them off }
  for var I := 0 to High(FWindowHooks) do
    if (TMethod(FWindowHooks[I]).Code = TMethod(AHook).Code) and (TMethod(FWindowHooks[I]).Data = TMethod(AHook).Data) then
    begin
      Delete(FWindowHooks, I, 1);
      Exit;
    end;
end;

destructor TApplication.Destroy;
begin
  { the components it owns go later, and each asks for its settings (Notification) }
  FreeAndNil(FSettingsStores);
  FreeAndNil(FFieldKeys);
  FreeAndNil(FSecrets);
  FreeAndNil(FTasks);
  if FInstanceWindow <> 0 then
    DestroyWindow(FInstanceWindow);
  if FInstanceMutex <> 0 then
  begin
    ReleaseMutex(FInstanceMutex);
    CloseHandle(FInstanceMutex);
  end;
  inherited Destroy;
end;

{ ---- identity, folders, settings ---- }

{ letters, digits, '.' and '-' only (AppUserModelID, mutex names, variables) }
function Plain(const AText: string; AKeepDots: Boolean): string;
begin
  Result := '';
  for var Ch in AText do
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '-']) or (AKeepDots and (Ch = '.')) then
      Result += Ch;
end;

procedure TApplication.CheckIdentityFree;
begin
  if Assigned(FSettingsStores) or TAppConfig.HasDefault then
    raise EInvalidOperation.Create('Application: set Title and Company before settings are used');
end;

function TApplication.GetTitle: string;
begin
  Result := TAppInfo.Title;
end;

procedure TApplication.SetTitle(const AValue: string);
begin
  CheckIdentityFree;
  TAppInfo.Title := AValue;
end;

function TApplication.GetCompany: string;
begin
  Result := TAppInfo.Company;
end;

procedure TApplication.SetCompany(const AValue: string);
begin
  CheckIdentityFree;
  TAppInfo.Company := AValue;
end;
function TApplication.GetAppId: string;
begin
  if FAppId <> '' then
    Exit(FAppId);
  if Plain(Company, False) <> '' then
    Result := Plain(Company, False) + '.' + Plain(Title, False)
  else
    Result := Plain(Title, False);
end;

procedure TApplication.SetAppId(const AValue: string);
begin
  FAppId := Plain(AValue, True);
end;

function TApplication.GetPaths: TAppPaths;
begin
  Result := TAppInfo.Paths;
end;

function TApplication.GetSettingsLocations: TSettingsLocationsClass;
begin
  Result := TSettingsLocations;
end;

function TApplication.GetExeName: string;
begin
  Result := ExpandFileName(ParamStr(0));
end;

function TApplication.GetExePath: string;
begin
  Result := ExtractFilePath(GetExeName);
end;

function TApplication.FullPath(const ARelative: string): string;
begin
  if (ARelative = '') or not (((Length(ARelative) > 1) and (ARelative[2] = ':')) or (ARelative[1] = '\')) then
    Result := ExpandFileName(GetExePath + ARelative)
  else
    Result := ExpandFileName(ARelative);
end;

function TApplication.GetConfig: TAppConfig;
begin
  Result := TAppConfig.Default;
end;

function TApplication.GetSecrets: TSecrets;
begin
  if not Assigned(FSecrets) then
    FSecrets := TSecrets.Create(AppUserModelID);
  Result := FSecrets;
end;

function TApplication.SettingsOf(ATarget: TObject): TSettingsStore;
begin
  if Assigned(FSettingsStores) then
    for var Store in FSettingsStores do
      if Store.Target = ATarget then
        Exit(Store);
  Result := nil;
end;

function TApplication.LoadSettings(ATarget: TObject; const AMigration: TSettingsMigration): TSettingsStore;
begin
  Result := SettingsOf(ATarget);
  if not Assigned(Result) then
  begin
    if not Assigned(FSettingsStores) then
      FSettingsStores := TObjectList<TSettingsStore>.Create;
    Result := TSettingsStore.Create(ATarget, Paths, Secrets, UpperCase(Plain(Title, False)), AMigration);
    FSettingsStores.Add(Result);
    if ATarget is TComponent then
      TComponent(ATarget).FreeNotification(Self);
  end;
  Result.Reload;
end;

procedure TApplication.ForgetSettings(ATarget: TObject);
begin
  var Store := SettingsOf(ATarget);
  if Assigned(Store) then
    FSettingsStores.Remove(Store);
end;

procedure TApplication.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if AOperation = opRemove then
    ForgetSettings(AComponent);
end;

procedure TApplication.SaveSettings(ATarget: TObject);
begin
  var Store := SettingsOf(ATarget);
  if not Assigned(Store) then
    raise EInvalidOperation.Create($'Application.SaveSettings: {ATarget.ClassName} was not loaded with LoadSettings');
  Store.Save;
end;

procedure TApplication.CheckSettingsChanged;
begin
  if not Assigned(FSettingsStores) then
    Exit;
  { an OnChanged may load or forget settings }
  for var Store in FSettingsStores.ToArray do
    if FSettingsStores.Contains(Store) then
      Store.CheckForChanges;
end;

{ ---- instances ---- }

const
  InstanceWindowClass = 'LumiInstance';
  InstanceMagic = $494D554C;  { 'LUMI' }

{ A later start handed over its command line: the current directory, then
  the arguments, separated by #0. }
function InstanceWndProc(AWnd: HWND; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
var
  Message: UnicodeString;
begin
  var CopyData: ^COPYDATASTRUCT := Pointer(ALParam);
  if (AMsg <> WM_COPYDATA) or (CopyData = nil) or (CopyData^.dwData <> InstanceMagic) then
    Exit(DefWindowProcW(AWnd, AMsg, AWParam, ALParam));
  SetString(Message, PWideChar(CopyData^.lpData), CopyData^.cbData div 2);
  { the other start may end now; the handler runs after }
  ReplyMessage(1);
  var Args := string(Message).Split([#0]);
  var Directory := if Length(Args) > 0 then Args[0] else '';
  if Length(Args) > 0 then
    System.Delete(Args, 0, 1);
  if Assigned(Application.FOnSecondInstance) then
    Application.FOnSecondInstance(Application, Args, Directory);
  var MainForm := Application.FMainForm;
  if Assigned(MainForm) and (MainForm.Handle <> 0) and not Application.FUnattended then
  begin
    if IsIconic(MainForm.Handle) then
      ShowWindow(MainForm.Handle, SW_RESTORE);
    SetForegroundWindow(MainForm.Handle);
  end;
  Result := 1;
end;

{ runs of the application that are tools, not the application }
function ToolRun: Boolean;
begin
  for var Arg in TCommandLine.ProcessArgs do
    if (Arg = '--formcheck') or (Arg = '--selftest') or Arg.StartsWith('--lumi-shot=') then
      Exit(True);
  Result := False;
end;

procedure TApplication.SetMaxInstances(AValue: Integer);
begin
  FMaxInstances := if AValue < 0 then 0 else AValue;
  if FInitialized then
    EnforceInstances;
end;

procedure TApplication.EnforceInstances;
begin
  if (FMaxInstances = 0) or (FInstanceMutex <> 0) or ToolRun then
    Exit;
  if not AcquireInstance then
  begin
    HandOver;
    Halt(0);
  end;
end;

{ One named mutex per allowed copy: a copy owns the first free one. A copy
  that ends, even by crashing, frees its mutex with its process. }
function TApplication.AcquireInstance: Boolean;
var
  WindowClass: WNDCLASSEXW;
begin
  for var Slot := 1 to FMaxInstances do
  begin
    var Mutex := CreateMutexW(nil, True, PWideChar(UnicodeString($'Local\lumi.instance.{AppUserModelID}.{Slot}')));
    if Mutex = 0 then
      Continue;
    if GetLastError = ERROR_ALREADY_EXISTS then
    begin
      CloseHandle(Mutex);
      Continue;
    end;
    FInstanceMutex := Mutex;
    { where later starts find this copy }
    FillChar(WindowClass, SizeOf(WindowClass), 0);
    WindowClass.cbSize := SizeOf(WindowClass);
    WindowClass.lpfnWndProc := Win32.UI.WindowsAndMessaging.WNDPROC(@InstanceWndProc);
    WindowClass.hInstance := ProgramInstance;
    WindowClass.lpszClassName := InstanceWindowClass;
    RegisterClassExW(WindowClass);
    FInstanceWindow := CreateWindowExW(0, InstanceWindowClass, PWideChar(UnicodeString(AppUserModelID)), 0,
      0, 0, 0, 0, HWND_MESSAGE, 0, ProgramInstance, nil);
    Exit(True);
  end;
  Result := False;
end;

procedure TApplication.HandOver;
var
  CopyData: COPYDATASTRUCT;
  ProcessId: Cardinal;
begin
  var Running := FindWindowExW(HWND_MESSAGE, 0, InstanceWindowClass, PWideChar(UnicodeString(AppUserModelID)));
  if Running = 0 then
    Exit;
  var Message := UnicodeString(GetCurrentDir);
  for var Arg in TCommandLine.ProcessArgs do
    Message += #0 + UnicodeString(Arg);
  { the running copy may take the foreground: the user started us }
  ProcessId := 0;
  GetWindowThreadProcessId(Running, @ProcessId);
  AllowSetForegroundWindow(ProcessId);
  CopyData.dwData := InstanceMagic;
  CopyData.cbData := Length(Message) * 2;
  CopyData.lpData := PWideChar(Message);
  SendMessageTimeoutW(Running, WM_COPYDATA, 0, LPARAM(@CopyData), SMTO_ABORTIFHUNG, 5000, nil);
end;

{ ---- command line ---- }

{ Text for whoever started the application: its standard output or error
  when they are redirected (a tool, a script), else the console it was
  started from. A GUI application has no console of its own. }
procedure WriteToStartingConsole(const AText: string; AError: Boolean);
begin
  var Output := GetStdHandle(if AError then STD_ERROR_HANDLE else STD_OUTPUT_HANDLE);
  if (Output = 0) or (Output = INVALID_HANDLE_VALUE) then
  begin
    if not AttachConsole(ATTACH_PARENT_PROCESS) then
      Exit;
    Output := CreateFileW('CONOUT$', Cardinal(GENERIC_WRITE), FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
    if Output = INVALID_HANDLE_VALUE then
      Exit;
    SetConsoleOutputCP(CP_UTF8);
  end;
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  if Length(Bytes) > 0 then
    WriteFile(Output, @Bytes[0], Length(Bytes), nil, nil);
end;

function TApplication.ParseCommandLine(AOptions: TObject): Boolean;
begin
  if ToolRun then
    Exit(True);
  var Errors := autofree TStringList.Create;
  var ProgramName := ExtractFileName(ParamStr(0));
  case ParseOptions(AOptions, TCommandLine.ProcessArgs, Errors) of
    poOk:
      Exit(True);
    poHelp:
      begin
        WriteToStartingConsole(OptionsHelp(AOptions, ProgramName), False);
        ExitCode := 0;
      end;
    poErrors:
      begin
        var Text := '';
        for var Line in Errors do
          Text += $'{ProgramName}: {Line}' + LineEnding;
        Text += $'Try "{ProgramName} --help".' + LineEnding;
        WriteToStartingConsole(Text, True);
        ExitCode := 2;
      end;
  end;
  Result := False;
end;

{ ---- administrator rights ---- }

type
  TElevatedTaskHolder = class
    Task: TElevatedTask;
  end;

function TApplication.IsElevated: Boolean;
var
  Elevation: TOKEN_ELEVATION;
begin
  Result := False;
  if OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, var Token) then
  begin
    defer CloseHandle(Token);
    if GetTokenInformation(Token, TokenElevation, @Elevation, SizeOf(Elevation), _) then
      Result := Elevation.TokenIsElevated <> 0;
  end;
end;

procedure TApplication.RegisterElevatedTask(const AName: string; const ATask: TElevatedTask);
begin
  if not Assigned(FTasks) then
  begin
    FTasks := TStringList.Create;
    FTasks.OwnsObjects := True;
    FTasks.CaseSensitive := False;
  end;
  var Holder := TElevatedTaskHolder.Create;
  Holder.Task := ATask;
  FTasks.AddObject(AName, Holder);
end;

function TApplication.RunTask(const AName: string; const AArgs: TStringArray): Integer;
begin
  var Index := if Assigned(FTasks) then FTasks.IndexOf(AName) else -1;
  if Index < 0 then
    raise EElevatedTaskError.Create($'no elevated task "{AName}" is registered');
  Result := TElevatedTaskHolder(FTasks.Objects[Index]).Task(AArgs);
end;

{ The elevated copy: --lumi-elevated <file>. The file holds the task's name
  and arguments (UTF-8, separated by #0); the task's error message goes back
  in the same file, its result is the exit code. }
function TApplication.RunElevatedRequest: Boolean;
begin
  var Args := TCommandLine.ProcessArgs;
  Result := (Length(Args) >= 2) and (Args[0] = '--lumi-elevated');
  if not Result then
    Exit;
  var RequestFile := Args[1];
  var ErrorMessage := '';
  try
    if not ReadUtf8File(RequestFile, var Request) then
      raise EElevatedTaskError.Create('the request file is missing');
    var TaskArgs := Request.Split([#0]);
    if Length(TaskArgs) = 0 then
      raise EElevatedTaskError.Create('the request names no task');
    var TaskName := TaskArgs[0];
    System.Delete(TaskArgs, 0, 1);
    ExitCode := RunTask(TaskName, TaskArgs);
  except
    on E: Exception do
    begin
      ErrorMessage := E.Message;
      ExitCode := 1;
    end;
  end;
  try
    WriteFileAtomic(RequestFile, ErrorMessage);
  except
  end;
end;

function TApplication.RunElevated(const AName: string; const AArgs: array of string): Integer;
var
  Info: SHELLEXECUTEINFOW;
begin
  var TaskArgs: TStringArray := nil;
  for var Arg in AArgs do
    TaskArgs += [Arg];
  if IsElevated then
    Exit(RunTask(AName, TaskArgs));
  var RequestFile := IncludeTrailingPathDelimiter(GetTempDir) + $'lumi-elevated-{GetCurrentProcessId}-{TGUID.NewGuid.ToString(True)}.txt';
  var Request := AName;
  for var Arg in TaskArgs do
    Request += #0 + Arg;
  WriteFileAtomic(RequestFile, Request);
  var ExeName := UnicodeString(ParamStr(0));
  var Parameters := UnicodeString($'--lumi-elevated "{RequestFile}"');
  var Directory := UnicodeString(GetCurrentDir);
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  Info.fMask := SEE_MASK_NOCLOSEPROCESS or SEE_MASK_NOASYNC;
  Info.hwnd := DialogOwnerWindow;
  if (Info.hwnd = 0) and Assigned(FMainForm) then
    Info.hwnd := FMainForm.Handle;
  Info.lpVerb := 'runas';
  Info.lpFile := PWideChar(ExeName);
  Info.lpParameters := PWideChar(Parameters);
  Info.lpDirectory := PWideChar(Directory);
  Info.nShow := Integer(SW_HIDE);
  if not ShellExecuteExW(Info) then
  begin
    var LastError := GetLastError;
    DeleteFile(RequestFile);
    if LastError = ERROR_CANCELLED then
      raise EElevationCancelled.Create($'"{AName}" needs administrator rights, and they were not given');
    RaiseLastOSError(Cardinal(LastError));
  end;
  var Process := Info.hProcess;
  begin
    defer CloseHandle(Process);
    { the UI keeps painting while the elevated copy works }
    PumpUntil(function: Boolean begin Result := WaitForSingleObject(Process, 0) = WAIT_OBJECT_0; end, INFINITE);
    var ProcessExitCode: Cardinal := 1;
    GetExitCodeProcess(Process, ProcessExitCode);
    Result := Integer(ProcessExitCode);
  end;
  ReadUtf8File(RequestFile, var ErrorMessage);
  DeleteFile(RequestFile);
  if ErrorMessage <> '' then
    raise EElevatedTaskError.Create(ErrorMessage);
end;

{ ---- remembered window state ---- }

function TForm.StateKey: string;
begin
  Result := string(ClassName);
end;

procedure TForm.HandleNeeded;
begin
  if FHandle = 0 then
    CreateHandle;
end;

procedure TForm.SaveState;
var
  Placement: WINDOWPLACEMENT;
  State: TWindowState;
begin
  if (FHandle = 0) or not Assigned(Application) then
    Exit;
  FillChar(Placement, SizeOf(Placement), 0);
  Placement.length := SizeOf(Placement);
  if not GetWindowPlacement(FHandle, Placement) then
    Exit;
  with Placement.rcNormalPosition do
  begin
    State.Left := Left;
    State.Top := Top;
    State.Width := Right - Left;
    State.Height := Bottom - Top;
  end;
  State.Dpi := GetDpiForWindow(FHandle);
  if State.Dpi = 0 then
    State.Dpi := 96;
  State.Maximized := (Placement.showCmd = Cardinal(SW_SHOWMAXIMIZED)) or
    ((Placement.showCmd = Cardinal(SW_SHOWMINIMIZED)) and ((Placement.flags and WPF_RESTORETOMAXIMIZED) <> 0));
  try
    WriteWindowState(Application.Paths, StateKey, State);
  except
    { a read-only profile: the window simply opens where Windows puts it }
  end;
end;

function TForm.RestoreState: Boolean;
var
  Placement: WINDOWPLACEMENT;
begin
  Result := False;
  if not Assigned(Application) or not ReadWindowState(Application.Paths, StateKey, var State) then
    Exit;
  var Bounds := Rect(State.Left, State.Top, State.Left + State.Width, State.Top + State.Height);
  { the monitor it was on is gone: Windows places the window }
  var Monitor := MonitorFromRect(Bounds, MONITOR_DEFAULTTONULL);
  if Monitor = 0 then
    Exit;
  if FHandle = 0 then
    CreateHandle;
  { saved at another DPI: the same size in that monitor's pixels }
  if (GetDpiForMonitor(Monitor, MDT_EFFECTIVE_DPI, var MonitorDpi, _) >= 0) and (Integer(MonitorDpi) <> State.Dpi) then
  begin
    Bounds.Right := Bounds.Left + Round(State.Width * MonitorDpi / State.Dpi);
    Bounds.Bottom := Bounds.Top + Round(State.Height * MonitorDpi / State.Dpi);
  end;
  { twice: moving onto a monitor of another DPI rescales the window once }
  for var Pass := 1 to 2 do
  begin
    FillChar(Placement, SizeOf(Placement), 0);
    Placement.length := SizeOf(Placement);
    GetWindowPlacement(FHandle, Placement);
    Placement.flags := 0;
    Placement.rcNormalPosition := Bounds;
    Placement.showCmd := if not IsWindowVisible(FHandle) then Cardinal(SW_HIDE)
      else if State.Maximized then Cardinal(SW_SHOWMAXIMIZED) else Cardinal(SW_SHOWNORMAL);
    SetWindowPlacement(FHandle, Placement);
  end;
  FRestoreMaximized := State.Maximized and not IsWindowVisible(FHandle);
  Result := True;
end;
function TForm.AutomationKind: TAutomationKind; begin Result := akWindow; end;
function TForm.AutomationName: string; begin Result := Caption; end;

{ TTitleBarButton }

constructor TTitleBarButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := True;
  SetBounds(0, 0, 88, 30);
end;

function TTitleBarButton.GetCaption: string;
begin
  UILock;
  try
    Result := FCaption;
  finally
    UIUnlock;
  end;
end;

procedure TTitleBarButton.SetCaption(const AValue: string);
begin
  UILock;
  try
    FCaption := AValue;
  finally
    UIUnlock;
  end;
  Changed;
end;

function TTitleBarButton.StyleStates: TStyleStates;
begin
  Result := inherited StyleStates;
  if FHot then
    Include(Result, ssHover);
  if FPressed then
    Include(Result, ssActive);
end;

function TTitleBarButton.TextBaseline: Single;
begin
  Result := TextBaselineIn(ComputedStyle, Height);
end;

procedure TTitleBarButton.Paint(ACanvas: TCanvas);
begin
  var Style := ComputedStyle;
  ACanvas.PaintBox(0, 0, Width, Height, Style);
  ACanvas.DrawText(FCaption, Style.Padding, 0, Width - 2 * Style.Padding, Height, Style);
end;

procedure TTitleBarButton.MouseDown(X, Y: Single; AShift: TShiftState);
begin
  FPressed := True;
  Changed;
end;

procedure TTitleBarButton.MouseUp(X, Y: Single; AShift: TShiftState);
begin
  var Inside := (X >= 0) and (Y >= 0) and (X < Width) and (Y < Height);
  FPressed := False;
  Changed;
  if Inside then
    Click;
end;

procedure TTitleBarButton.MouseMove(X, Y: Single; AShift: TShiftState);
begin
  if not FHot then
  begin
    FHot := True;
    Changed;
  end;
end;

procedure TTitleBarButton.MouseLeave;
begin
  FHot := False;
  Changed;
end;

procedure TTitleBarButton.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if (AKey in [VK_RETURN, VK_SPACE]) and not KeyIsRepeated then
    Click;
end;

procedure TTitleBarButton.FocusChanged(AFocused: Boolean);
begin
  Changed;
end;

function TTitleBarButton.AutomationKind: TAutomationKind; begin Result := akButton; end;
function TTitleBarButton.AutomationName: string; begin Result := Caption; end;
function TTitleBarButton.AutomationCanInvoke: Boolean; begin Result := True; end;

procedure TTitleBarButton.AutomationInvoke;
begin
  Click;
end;

var
  GComApartment: Boolean;

{ Delphi's DoneApplication: the forms and data modules go while every unit is still there. Left to this unit's
  finalization they went after the units that came later had ended (a database closing into its freed pool).
  Added with AddExitProc: the runtime runs it and takes it off when this package is unloaded - hooked into
  ExitProc by hand it stayed, and the program's end called into the image that was gone. }
procedure DoneApplication;
begin
  if Assigned(Application) then
    Application.DestroyComponents;
end;

function TModalScrim.AutomationKind: TAutomationKind;
begin
  Result := akDecoration;
end;

initialization
  RegisterFormClasses([TTitleBar, TTitleBarButton], 'Win32');
  { the UI thread is a COM single-threaded apartment: UI Automation, the shell
    dialogs, drag and drop and the clipboard's data objects need one }
  SystemColorHook := WindowsSystemColor;
  SystemDarkHook := WindowsAppsDark;
  GComApartment := CoInitializeEx(nil, Cardinal(COINIT_APARTMENTTHREADED) or Cardinal(COINIT_DISABLE_OLE1DDE)) >= 0;
  Application := TApplication.Create(nil);
  CreateSyncWindow;
  WakeMainThread := Application.WakeMain;
  { what the units under the VCL show (a message box, Windows' credentials) belongs to the same window }
  DialogOwnerHook := DialogOwnerWindow;
  { an exception nothing caught: the error window (SetUnattended puts its own back) }
  ExceptProc := FriendlyUnhandled;
  { the frames an exception keeps: the RTL's 16 end inside the VCL, before the application's own code }
  if RaiseMaxFrameCount < 64 then
    RaiseMaxFrameCount := 64;
  AddExitProc(@DoneApplication);

finalization
  WakeMainThread := nil;
  { this package may go while the program stays }
  if @DialogOwnerHook = @DialogOwnerWindow then
    DialogOwnerHook := nil;
  if GSyncWindow <> 0 then
    DestroyWindow(GSyncWindow);

  FreeAndNil(Application);
  FreeAndNil(ApplicationEventsList);
  AutomationShutdown;
  ReleaseImaging;
  if GComApartment then
    CoUninitialize;

end.
