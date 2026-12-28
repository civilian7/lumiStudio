unit Vcl.Base.Controls;

{ Controls: TControl (windowless) and TWinControl (owns the window that its
  windowless children are drawn into; TForm in Vcl.Base.Forms is the one in use).

  Threading: every control property may be read and written from any thread.
  The whole control tree is guarded by one lock (UILock). A change only marks
  the window dirty and posts a repaint request to it; painting, layout and
  input run on the thread that owns the window. Events (OnClick, OnChange,
  ...) fire on that thread.

  Coordinates are device independent pixels (1/96 inch). The window converts
  to physical pixels with its DPI (per-monitor DPI v2). }

interface

uses
  { first: the names of the units after it win (TColor is Vcl.Base.Graphics') }
  System.UITypes, SysUtils, Classes, Types, Win32.Foundation, Win32.UI.WindowsAndMessaging, Win32.UI.Input.KeyboardAndMouse,
  Win32.Graphics.Gdi, Win32.Graphics.Direct2D.Common, Win32.Graphics.Direct2D, Win32.System.Threading, Win32.System.Diagnostics.Debug,
  Win32.Macros, Vcl.Styles, Vcl.Base.Graphics;


const
  mbLeft = System.UITypes.mbLeft;
  mbRight = System.UITypes.mbRight;
  mbMiddle = System.UITypes.mbMiddle;
  mbExtra1 = System.UITypes.mbExtra1;
  mbExtra2 = System.UITypes.mbExtra2;
  akLeft = System.UITypes.akLeft;
  akTop = System.UITypes.akTop;
  akRight = System.UITypes.akRight;
  akBottom = System.UITypes.akBottom;
type
  TAlign = (alNone, alTop, alBottom, alLeft, alRight, alClient);

  { Delphi's (System.UITypes), so code that names either unit agrees }
  TMouseButton = System.UITypes.TMouseButton;

  { Which edges of its parent a control keeps its distance to when the parent
    is resized (alNone controls; Delphi's). Left and right: it stretches. }
  TAnchorKind = System.UITypes.TAnchorKind;
  TAnchors = System.UITypes.TAnchors;

  { The keys a focused control handles itself instead of the window: with wkTab
    the Tab key reaches KeyDown instead of moving the focus (Delphi's
    WM_GETDLGCODE answers). }
  TWantKey = (wkArrows, wkTab, wkEnter, wkEscape);
  TWantKeys = set of TWantKey;

  { A mouse pointer shape; the values are Delphi's (crDefault: the window's). }
  { Delphi's (System.UITypes), so code naming either unit agrees }
  TCursor = System.UITypes.TCursor;


  { What a control is to UI Automation (screen readers, test and RPA tools):
    Vcl.Automation maps it to a UIA control type. }
  TAutomationKind = (akCustom, akPane, akText, akButton, akEdit, akDataGrid, akWindow, akTitleBar,
    akImage, akGroup, akList, akDocument, akScrollBar, akSeparator,
    { pure decoration (a line, a backdrop, a scrim): no control element, no content element - left out of a
      screen reader's walk }
    akDecoration);

  TControl = class;

  { the size limits a control keeps (Delphi's); 0 = none }
  TSizeConstraints = class(TPersistent)
  private
    FMinWidth, FMinHeight, FMaxWidth, FMaxHeight: Integer;
    FOnChange: TNotifyEvent;
    procedure SetValue(AIndex, AValue: Integer);
  public
    procedure Assign(Source: TPersistent); override;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    { the greatest height; 0: no limit }
    property MaxHeight: Integer index 0 read FMaxHeight write SetValue default 0;
    { the greatest width; 0: no limit }
    property MaxWidth: Integer index 1 read FMaxWidth write SetValue default 0;
    { the least height; 0: no limit }
    property MinHeight: Integer index 2 read FMinHeight write SetValue default 0;
    { the least width; 0: no limit }
    property MinWidth: Integer index 3 read FMinWidth write SetValue default 0;
  end;

  TWinControl = class;
  TDesigner = class;

  { what Vcl.Forms' IDesignerHook of a designer is made on: it may be held longer than the designer lives,
    Designer is nil then }
  TDesignerLink = class(TInterfacedObject)
  private
    FDesigner: TDesigner;
  public
    property Designer: TDesigner read FDesigner;
  end;
  TDesignerLinkClass = class of TDesignerLink;

  { Design-time hook, Delphi's IDesignerHook: while a form has a designer,
    mouse and keyboard input goes to the designer instead of the controls
    (which never see a click or a key, so no event handler runs), and the
    designer paints its marks (selection, grid) over the form. Set by a
    design host (the IDE), never by an application. Delphi's interface itself
    is what TCustomForm.Designer (Vcl.Forms) gives, made on this class. }
  TDesigner = class
  private
    FLink: TDesignerLink;
    { holds FLink }
    FLinkHeld: IInterface;
    FSurface: TWinControl;
  protected
    { ABase with the first number that is free among the root's components: Button1, Button2, ... }
    function NumberedName(const ABase: string): string;
  public
    destructor Destroy; override;
    { the designer's one link, made as ALinkClass the first time }
    function Link(ALinkClass: TDesignerLinkClass): TDesignerLink;
    { the form being designed: the one this is the Designer of }
    function GetRoot: TComponent; virtual;
    { Delphi's: a free name for a new component of the root, from a class name (TButton: Button1) or a name
      (Band: Band1) }
    function UniqueName(const ABaseName: string): string; virtual;
    { A mouse or keyboard message for AForm. True: handled, the controls do
      not get it. Coordinates in lParam are device pixels; divide by
      AForm.Scale for the controls' units. }
    function IsDesignMsg(AForm: TWinControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean; virtual; abstract;
    { After the controls are painted; the canvas origin is the client area. }
    procedure PaintOverlay(AForm: TWinControl; ACanvas: TCanvas); virtual;
    { over a container's own background, under its children (a designer's grid); the canvas origin
      is the container's corner }
    procedure PaintBackground(AControl: TControl; ACanvas: TCanvas); virtual;
    { over a control that has nothing to show yet (TControl.PaintsNothing); the canvas origin is its corner }
    procedure PaintBlank(AControl: TControl; ACanvas: TCanvas); virtual;
    { Something on the form changed outside the designer's own edits (a
      control's in-place editor); the host marks the form modified. }
    procedure Modified; virtual;
    { a component a base form (extends) made }
    function IsInheritedComponent(AComponent: TComponent): Boolean; virtual;
    { a control is being moved or sized with the mouse: its container leaves it there until it is dropped }
    function Dragging: Boolean; virtual;
  end;

  { What scrolls the content of a control (Vcl.ScrollContent.TScrollContent, for a scroll box and a form). The control
    asks it where its children go and tells it what became of them. AContainer is the control asking: one scroll may
    serve two of them, a form and the panel its content is on. }
  TContentScroll = class
  public
    { AChild stays where it is while the content moves: the scroll bars, a form's menu bar and status bar. Those at an
      edge get their place first }
    function StaysPut(AContainer, AChild: TControl): Boolean; virtual; abstract;
    { AArea is what those at the edges left: without the room of the scroll bars }
    procedure TakeBars(AContainer: TControl; var AArea: TRectF); virtual; abstract;
    { the size the anchors of the children follow }
    procedure AnchorSize(AContainer: TControl; var AWidth, AHeight: Single); virtual; abstract;
    { how far the content is moved up and left }
    function ScrolledBy: TPointF; virtual; abstract;
    { True: the content is seen in AView only (AContainer's coordinates), under what stays put }
    function ClipsTo(AContainer: TControl; out AView: TRectF): Boolean; virtual; abstract;
    { the children have been laid out }
    procedure LaidOut(AContainer: TControl); virtual; abstract;
    { AChild was moved or sized by SetBounds }
    procedure ChildMoved(AContainer, AChild: TControl); virtual; abstract;
    { AChild is no longer among the children, and may be half destroyed: only to be compared }
    procedure ChildTaken(AContainer, AChild: TControl); virtual; abstract;
    { the focus came to ATarget, somewhere inside }
    procedure FocusCame(AContainer, ATarget: TControl); virtual; abstract;
    { the wheel turned over something inside, and nothing used it. True: used }
    function WheelLeft(AContainer: TControl; ADelta: Integer; AKeys: Word): Boolean; virtual; abstract;
  end;

  { the application's events (Delphi's shapes; places in the control's units) }
  TMouseEvent = procedure(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single) of object;
  TMouseMoveEvent = procedure(Sender: TObject; Shift: TShiftState; X, Y: Single) of object;
  TMouseWheelEvent = procedure(Sender: TObject; WheelDelta: Integer; var Handled: Boolean) of object;
  TKeyStage = (ksDown, ksPress, ksUp);
  TKeyEvent = procedure(Sender: TObject; var Key: Word; Shift: TShiftState) of object;
  TKeyPressEvent = procedure(Sender: TObject; var Key: Char) of object;
  TContextPopupEvent = procedure(Sender: TObject; MousePos: TPoint; var Handled: Boolean) of object;

  { what happens in a drag, told to the control it began on (dsStart, dsEnd, dsCancel) and to the one under the
    pointer (dsEnter, dsMove, dsLeave, dsDrop) }
  TDragStep = (dsStart, dsEnter, dsMove, dsLeave, dsDrop, dsEnd, dsCancel);

  { AShortCut: a TShortCut; ACaption: what the key does, in a word or two }
  TKeyHintProc = reference to procedure(AShortCut: Word; const ACaption: string);

  TValueRestoreEvent = function(AIsUndone: Boolean): Boolean of object;
  TRefusalEvent = function(out AReason: string): Boolean of object;
  { see TControl.HoldsTyped. tyAsk: may something typed be there that is not kept yet? tyKeepBack .. tyLetGo: leaving the
    control writes nothing, and what was typed stays there. tyDrop: what is kept is shown again }
  TTypedTextStep = (tyAsk, tyKeepBack, tyLetGo, tyDrop);
  TTypedTextEvent = function(AStep: TTypedTextStep): Boolean of object;

  TControl = class(TComponent)
  private
    FParent: TControl;
    { the application's events: run by the window's input dispatch before the control's own handling (a key
      set to 0, a wheel or menu marked handled, goes no further), Click and Resize after it }
    FOnClick, FOnDblClick, FOnMouseEnter, FOnMouseLeave, FOnEnter, FOnExit, FOnResize: TNotifyEvent;
    FValueWriter: TNotifyEvent;
    FValueRestorer: TValueRestoreEvent;
    FRefusalAsker: TRefusalEvent;
    FTypedTextKeeper: TTypedTextEvent;
    FOnMouseDown, FOnMouseUp: TMouseEvent;
    FOnMouseMove: TMouseMoveEvent;
    FOnMouseWheel: TMouseWheelEvent;
    FOnKeyDown, FOnKeyUp: TKeyEvent;
    FOnKeyPress: TKeyPressEvent;
    FOnContextPopup: TContextPopupEvent;
    FChildren: TList;
    { on a window's overlay layer: the mouse goes to it (TWinControl.AddOverlay) }
    FOverlayHitTest: Boolean;
    FKeepsPlace: Boolean;
    { how many events of this control are running, and whether it was freed in one of them }
    FEvents: Integer;
    FFreedInEvent: Boolean;
    FContentScroll: TContentScroll;
    FLeft, FTop, FWidth, FHeight: Single;
    FVisible, FEnabled, FTabStop: Boolean;
    FParentColor, FParentFont: Boolean;
    { it and everything it is in are visible, in a window that is shown - and what ShownChanged told last }
    FShown, FShownTold: Boolean;
    FTabOrder: Integer;
    FAlign: TAlign;
    FAnchors: TAnchors;
    { the size the children were last laid out for (anchors follow the change) }
    FLaidOutWidth, FLaidOutHeight: Single;
    FLaidOut: Boolean;
    FHint: string;
    FCursor: TCursor;
    FAutomationProvider: IInterface;
    FStyleClass, FStyle: string;
    { set by the program after Style: they hold, not what Style says of them }
    FSetAfterStyle: TStyleProps;
    FStyleFromFile: Boolean;
    FStyleCache: array of record Gen: Integer; States: TStyleStates; Part: string; Style: TStyle; end;
    { a transition in progress: from what was shown toward the cascade's style }
    FTransitionKnown: Boolean;
    FTransitionFrom, FTransitionTo: TStyle;
    FTransitionStart: QWord;
    function CascadedStyle(const APart: string): TStyle;
    { AStyle's colors as the transition shows them at ANow; True while it runs }
    function BlendTransition(var AStyle: TStyle; ANow: QWord): Boolean;
    procedure SetStyleClass(const AValue: string);
    procedure SetStyle(const AValue: string);
    function GetLeft: Single;
    function GetTop: Single;
    function GetWidth: Single;
    function GetHeight: Single;
    procedure SetLeft(AValue: Single);
    procedure SetTop(AValue: Single);
    procedure SetWidth(AValue: Single);
    procedure SetHeight(AValue: Single);
    function GetEnabled: Boolean;
    procedure SetAlign(AValue: TAlign);
    function GetMouseCapture: Boolean;
    procedure SetMouseCapture(AValue: Boolean);
    function GetChildCount: Integer;
    function GetChild(AIndex: Integer): TControl;
  protected
    function GetParentColor: Boolean; virtual;
    function GetParentFont: Boolean; virtual;
    procedure SetParentColor(AValue: Boolean); virtual;
    procedure SetParentFont(AValue: Boolean); virtual;
    procedure TellChildrenFont;
    procedure TellChildrenColor;
    { Delphi's, for a control of your own to publish (property ParentFont;): the parent's color and font are followed. A
      control with neither of its own (Vcl.Controls' TCustomControl and TGraphicControl have them) looks as its parent
      and its style sheet say either way, and only keeps the value }
    property ParentColor: Boolean read GetParentColor write SetParentColor default True;
    property ParentFont: Boolean read GetParentFont write SetParentFont default True;
    { a form's is whether it is shown (TForm) }
    function GetVisible: Boolean; virtual;
    procedure SetVisible(AValue: Boolean); virtual;
    procedure SetParentComponent(AParent: TComponent); override;
    { Moves the control under another parent (nil: none). }
    procedure SetParent(AValue: TControl); virtual;
    { The area the aligned children are laid out in (Align); the whole control
      by default. A control with a border or padding returns less. }
    function AlignRect: TRectF; virtual;
    function GetParentComponent: TComponent; override;
    function HasParent: Boolean; override;
    { Call after changing anything that affects the picture. Any thread. }
    procedure Changed;
    procedure Paint(ACanvas: TCanvas); virtual;
    { after its children: what lies over them (a scroll indicator over the content it scrolls) }
    procedure PaintOver(ACanvas: TCanvas); virtual;
    procedure MouseDown(X, Y: Single; AShift: TShiftState); virtual;
    procedure MouseUp(X, Y: Single; AShift: TShiftState); virtual;
    procedure MouseMove(X, Y: Single; AShift: TShiftState); virtual;
    { The pointer came over the control (MouseLeave: it left it, or the window). }
    procedure MouseEnter; virtual;
    procedure MouseLeave; virtual;
    { Any button; the default passes the left one to MouseDown / MouseUp. }
    procedure MouseButtonDown(AButton: TMouseButton; X, Y: Single; AShift: TShiftState); virtual;
    procedure MouseButtonUp(AButton: TMouseButton; X, Y: Single; AShift: TShiftState); virtual;
    procedure MouseWheel(ADelta: Integer); virtual;
    { The wheel as its window got it: AKeys is the message's key flags (MK_CONTROL, MK_SHIFT, the buttons). The
      default is MouseWheel; a control that wants the keys the wheel was turned with keeps them from here. }
    procedure WheelTurned(ADelta: Integer; AKeys: Word); virtual;
    procedure DoubleClick(X, Y: Single); virtual;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); virtual;
    procedure KeyChar(AChar: WideChar); virtual;
    procedure KeyUp(var AKey: Word; AShift: TShiftState); virtual;
    { the raw key message (WM_KEYDOWN, WM_SYSKEYDOWN, WM_KEYUP) before KeyDown /
      KeyUp: True when the control took it (a control that routes messages its
      own way). The base takes nothing. }
    function KeyMessage(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean; virtual;
    { a form (True): the keys come to it while no control in it has the focus, and before that control with KeyPreview }
    function IsKeyForm: Boolean; virtual;
    { a form's own handler of the key: its KeyDown, KeyUp or KeyPress; AKey 0 when it took it. APreview: for the control
      focused in it, so only with KeyPreview }
    procedure FormKey(AStage: TKeyStage; var AKey: Word; AShift: TShiftState; APreview: Boolean); virtual;
    { Esc that neither the program nor any control used: a modal form ends }
    procedure UnusedEscape; virtual;
    { an input method message (WM_IME_STARTCOMPOSITION, _COMPOSITION, _ENDCOMPOSITION) for a control
      that composes in place itself: True when it took it (AResult its answer); the base takes none - the
      window's default composition window shows it }
    function ImeMessage(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AResult: LRESULT): Boolean; virtual;
    function WantKeys: TWantKeys; virtual;
    { Enter or Esc a control inside this one does not want itself, before the form's buttons: a grid ends the editing of
      its cell, whichever control edits it. True: taken. The base takes none }
    function TakesChildKey(AFrom: TControl; AKey: Word; AShift: TShiftState): Boolean; virtual;
    { Style or StyleClass was set: a control sized by its text measures it again }
    procedure StyleTextChanged; virtual;
    { The context menu key or a right click (X, Y in the control; -1, -1 from
      the keyboard). AHandled := True stops it; else the parent is asked. }
    procedure ContextPopup(X, Y: Single; var AHandled: Boolean); virtual;
    { the size changed: Resize, then OnResize }
    procedure SizeChanged;
    { focus came (True) or went: FocusChanged, then OnEnter / OnExit }
    procedure FocusMoved(AFocused: Boolean);
    procedure EnteredMoved(AEntered: Boolean);
    { The pointer shape over (X, Y); the default is Cursor. }
    function CursorAt(X, Y: Single): TCursor; virtual;
    { The color this control fills its whole face with, clNone when it has none to tell (the default). A page
      control draws the tab of a page filled by one control with it, so that the tab and the page look one. }
    function SurfaceColor: System.UITypes.TColor; virtual;
    { The pointer over (X, Y) as the window sets it (0: the window's own); the default is CursorAt's. For a control
      whose shapes are not all TCursor values (loaded ones, an editor's scroll arrows). }
    function CursorHandleAt(X, Y: Single): HCURSOR; virtual;
    procedure FocusChanged(AFocused: Boolean); virtual;
    { The focus came into it or left it, to or from a control inside it (Delphi's CM_ENTER and CM_EXIT of a container):
      not told while it moves about inside. For the focused control itself it is part of FocusChanged }
    procedure EnteredChanged(AEntered: Boolean); virtual;
    { The keys come to it or go, without its being entered or left: between it and a control inside it }
    procedure KeyFocusChanged(AFocused: Boolean); virtual;
    { it takes the focus with TabStop off too (Delphi's windowed controls: TabStop is for Tab, and here for the click) }
    function FocusWithoutTabStop: Boolean; virtual;
    procedure Tick; virtual;
    procedure LayoutChildren; virtual;
    { what scrolls the content; nil: nothing does. Not owned }
    property ContentScroll: TContentScroll read FContentScroll write FContentScroll;
    { A container that lays its children out once for many changes: LayoutChildren only notes that something changed,
      and SettleLayout, asked right before its window is painted or shown, does the work. True: something moved. It
      moves nothing while the window is painted. FollowLayout: ask this one }
    function SettleLayout: Boolean; virtual;
    procedure FollowLayout(AFollow: Boolean);
    { AChild to the place AIndex among the children: drawn, reached with Tab and told to a screen reader in that order }
    procedure MoveChild(AChild: TControl; AIndex: Integer);
    { a child was moved or resized by hand (a designer drag): its container that lays them out by itself may take
      the new place as an order }
    procedure ChildBoundsChanged(AChild: TControl); virtual;
    { a child was put in (its Parent set). Nothing by default. }
    procedure ChildInserted(AChild: TControl); virtual;
    { a child was taken out (Parent changed, or freed): it is no longer among the children, and may be half destroyed -
      only to be compared. Nothing by default. }
    procedure ChildRemoved(AChild: TControl); virtual;
    { After the size changed (SetBounds or the parent's layout); UI thread. }
    procedure Resize; virtual;
    { SetBounds is about to give the control this size: a control may give it another one, or keep its own }
    procedure SizeAsked(var AWidth, AHeight: Single); virtual;
    { SetBounds changed the place or the size: a form moves or sizes its window }
    procedure BoundsChanged(AMoved, AResized: Boolean); virtual;
    { Delphi's: a control overrides it to follow Enabled (EnabledChanged comes after the change) }
    procedure SetEnabled(AValue: Boolean); virtual;
    { After Enabled / Visible changed. }
    procedure EnabledChanged; virtual;
    procedure VisibleChanged; virtual;
    { A mouse button went down on ATarget - this control or one inside it: told from the target outwards, before
      the target gets the press (the frame of an MDI child comes to the front). Nothing by default. }
    procedure PressedInside(ATarget: TControl); virtual;
    { The focus came to ATarget - this control or one inside it: told from the target outwards, after OnEnter (an MDI
      child whose control takes the focus becomes the active one). Nothing by default. }
    procedure FocusedInside(ATarget: TControl); virtual;
    { After Visible changed here or in a control this one is in: what follows whether it shows (a native window
      over the control) hides or shows with it. }
    procedure ShowingChanged; virtual;
    procedure TellShowingChanged;
    { Whether it really shows (it and all it is in are visible, the window shown) has changed: once for each change,
      after it, the controls inside it first (Delphi's CM_SHOWINGCHANGED). A handler may add, move or free controls.
      Nothing is told while it is destroyed. }
    procedure ShownChanged; virtual;
    { a window: shown }
    function WindowShown: Boolean; virtual;
    { After something it depends on changed: it and what is inside it are told. ASilent: only noted }
    procedure UpdateShown(ASilent: Boolean = False);
    { Tell automation clients that the value (AutomationValue) changed. }
    procedure AutomationValueChanged;
  public
    { a key the focused control edits its text with (characters, Del, Ctrl+C ...): it goes to the control before the
      shortcuts of the form's actions and menu bar }
    function EditsWithKey(AKey: Word; AShift: TShiftState): Boolean; virtual;
    { where its text's baseline is, from its top (the designer lines texts up on it); -1: it shows no text line }
    function TextBaseline: Single; virtual;
    { ---- CSS (Vcl.Styles) ---- }
    { The state pseudo-classes that apply now (:hover :active :focus :disabled). }
    function StyleStates: TStyleStates; virtual;
    { What the style sheets say for this control, or for its part APart
      (Grid::header). UI thread (painting). }
    function ComputedStyle(const APart: string = ''): TStyle;
    { A background said in code (a form's Color): it goes over what the style sheets say. False: there is none }
    function OwnBackground(out AColor: TStyleColor): Boolean; virtual;
    { What the application's and the form's sheets and the control's own Style say of it (or of its part APart) in
      the states AStates, and which properties they set (AAuthored) - the default sheet left out. For a control that
      draws with another style system: those properties go over that system's. UI thread. }
    function AuthoredStyle(const APart: string; AStates: TStyleStates; out AAuthored: TStyleProps): TStyle; overload;
    { the control whose mouse press, release or double click is being handled in this window; nil: none is }
    function MouseTarget: TControl;
    { AOverChosen: those of them that go over the program's Color and Font.Color (Vcl.Styles.ComputeAuthoredStyle) }
    function AuthoredStyle(const APart: string; AStates: TStyleStates; out AAuthored, AOverChosen: TStyleProps): TStyle;
      overload;
    { its own Style (not a sheet) gives it a background, and Color was not set after it }
    function OwnStyleHasBackground: Boolean; overload;
    function OwnStyleHasBackground(out AColor: TStyleColor): Boolean; overload;
    { The program set Color (spBackground) or Font.Color (spColor), or gave it back (AIsSet False). Of a color and a Style
      that both say it, the later one holds; when a form file gives both, and in a designer, Style does }
    procedure ColorSetByProgram(AProp: TStyleProp; AIsSet: Boolean);
    { ---- UI Automation: what the control is and does, for Vcl.Automation.
      Called from any thread (UIA calls come from its own threads): read
      thread-safe properties only. The actions run on the UI thread. }
    function AutomationKind: TAutomationKind; virtual;
    { What a child with ParentFont, ParentColor takes: this control's font (Vcl.Graphics' TFont; nil: there is none) and the
      color it shows behind its children (SysNone: none). A control without its own answers with its parent's. }
    function FontForChildren: TPersistent; virtual;
    { The font of the form, or of the frame, that was given one: every child whose own font was not set has it. nil: none }
    function FormFontForChildren: TPersistent; virtual;
    { its font was set here where the form's would be taken else: a form file has the whole of it }
    function KeepsOwnFont: Boolean; virtual;
    function ColorForChildren: System.UITypes.TColor; virtual;
    { the parent's font, color is another one, or the parent is: taken where ParentFont, ParentColor was asked for }
    procedure ParentFontChanged; virtual;
    procedure ParentColorChanged; virtual;
    { whether the control's Hint is shown (a windowed control answers with its ShowHint; one without that property, as its
      parent) }
    function HintShown: Boolean; virtual;
    { The accessible name: a caption, or empty. }
    function AutomationName: string; virtual;
    { A value (the Value pattern): False when the control has none. }
    function AutomationValue(out AValue: string): Boolean; virtual;
    function AutomationReadOnly: Boolean; virtual;
    { As if the user changed the value. UI thread. }
    procedure SetAutomationValue(const AValue: string); virtual;
    { The Invoke pattern: does the control have one, and do it (UI thread). }
    function AutomationCanInvoke: Boolean; virtual;
    procedure AutomationInvoke; virtual;
    { The provider Vcl.Automation keeps for this control (nil until a client asks). }
    property AutomationProvider: IInterface read FAutomationProvider write FAutomationProvider;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { freed by its own event (OnClick, OnKeyDown, OnExit...): the memory stays until the event returns, what overrides
      MouseUp or DoExit goes on with this control after inherited }
    procedure FreeInstance; override;
    { around an event of this control; EventDone comes last: the memory of a control freed in it goes there }
    procedure HoldForEvent;
    procedure EventDone;
    { destroyed in the event that is running: nothing more is to be done with it }
    property FreedInEvent: Boolean read FFreedInEvent;
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Single); virtual;
    { the control whose place this one's Left and Top are for its user: itself - or, for a form that lives in a
      frame inside another window (an MDI child), that frame }
    function PlaceControl: TControl; virtual;
    { it paints nothing with the values it has (a transparent label without a caption, an image without a picture): a
      form designer draws where it is, or it could only be found by clicking }
    function PaintsNothing: Boolean; virtual;
    { Draw over (BringToFront) or under (SendToBack) the parent's other children. }
    procedure BringToFront;
    procedure SendToBack;
    { grows the control by AHeight at its top: its unaligned children move down with it, so their place against its
      bottom (and its anchors' baseline) stays - a title bar put above a form's laid-out content }
    procedure GrowAtTop(AHeight: Single);
    { Mouse input goes to this control until released (also while the
      pointer is outside it); set while a button is down, released on the last up. }
    property MouseCapture: Boolean read GetMouseCapture write SetMouseCapture;
    { Repaint (Delphi's name for Changed). Any thread. }
    procedure Invalidate; virtual;
    { The window this control is drawn into (itself for a TWinControl). }
    function WindowControl: TWinControl;
    { AControl is this control or somewhere inside it }
    function HoldsControl(AControl: TControl): Boolean;
    { What is being typed made into the value, as when the focus leaves - without OnExit, the focus where it is: digits
      waiting for the next one, blanks to trim, a number brought into its range, a data control's text put into its
      field. A default button asks for it before its OnClick (TCustomWinForm.FinishFocusedEdit).
      False: what was typed is no value, or was refused; the person has to see that before anything is done with it. A
      field that refuses the text raises.
      A control that holds typed text back overrides it (and calls the inherited one); so does one that edits inside. }
    function FinishEdit: Boolean; virtual;
    { Text is left in the field that is no value, so its value is another than the one on the screen; AReason tells the
      person why. Asked before a form is accepted, of every field, also of one without the focus: what only waits to be
      finished is finished first. False for a field that is read only. }
    function InputUnread(out AReason: string): Boolean; virtual;
    { The field is full (its AutoTab): finished, and the focus on to the next one. Stays when there is none, or when what
      was typed is no value }
    procedure LeaveFull;
    { The focus is about to leave this control by Tab, Shift+Tab or Alt+letter: what it has open over itself (a list, a
      calculator, a popup it is in) takes what was chosen there, as by Enter, and closes at once.
      False: that was refused, the focus stays. }
    function LeaveByKey: Boolean; virtual;
    { Tab would go round again inside this control, which keeps it (KeepsTab), or inside this window. True: it went on
      somewhere else, or stays. The base goes round. }
    function TabPastEnd(ABackwards: Boolean): Boolean; virtual;
    { For a form whose Enter goes from field to field (TCustomForm.KeyEntry): Enter stops here. False for what is
      pressed or only leads elsewhere - a button, the tabs of a page control, a link; Tab still stops there. }
    function TakesEntry: Boolean; virtual;
    { The keys of its own a person may not know (F4 for the list), told one by one, for Vcl.Forms.FieldKeyHints }
    procedure KeyHints(const AAdd: TKeyHintProc); virtual;
    { AOther is one stop with this one (the radio buttons of a group): Enter passes both }
    function SharesStop(AOther: TControl): Boolean; virtual;
    { On such a form Up and Down go to the field above and below when this control has no use for them. True for one
      line of text and a check box; False where they are its own, a list or a number with its spin buttons }
    function ArrowsLeave: Boolean; virtual;
    { It took Enter or Esc (AKey) before the form's buttons only so that the program could look at it (an edit's
      SpecialKeys). When nobody used it, such a form has it back }
    function GivesKeyBack(AKey: Word): Boolean; virtual;
    { It wants Enter only for what it has open now (a combo's list): that is closed first, then the form hears of it }
    function EnterIsForOpenList: Boolean; virtual;
    { What the user changed since the focus came is put back, as one more change of theirs (OnChange; Ctrl+Z brings
      the typed text again). False: there was nothing to put back. }
    function UndoEdit: Boolean; virtual;
    { What is in it now counts as the value UndoEdit puts back: it was just saved }
    procedure KeepEdit; virtual;
    { A command did not run because of what is typed here, and AHint says how to take it back: shows it with the reason,
      where the control shows one. False: it shows none }
    function TellWayBack(const AHint: string): Boolean; virtual;
    { Puts the control's value where it is kept - a data control's into its field. Set by what binds the control;
      called by FinishEdit and when the focus leaves, before OnExit }
    property ValueWriter: TNotifyEvent read FValueWriter write FValueWriter;
    { The other way round: shows what is kept again. Called by TakeBackEdit, AIsUndone when UndoEdit had something to put back.
      False: there was nothing that waited to be written either }
    property ValueRestorer: TValueRestoreEvent read FValueRestorer write FValueRestorer;
    property RefusalAsker: TRefusalEvent read FRefusalAsker write FRefusalAsker;
    { ValueWriter was refused (a field's OnValidate or CustomConstraint) and would be again: what is shown is not what is
      kept. A button that accepts the form is held back as by InputUnread }
    function ValueRefused(out AReason: string): Boolean;
    { Esc in the control: UndoEdit, and a data control has nothing to write any more. Where the field refused the value the
      focus went and came back, so UndoEdit has nothing to go back to; the field has }
    function TakeBackEdit: Boolean;
    procedure WriteValue;
    { A cancel button and the closing of a window go past a control in which something typed may wait to be written - a data
      control, a grid with a cell being edited: the button does not take the focus from it, nothing is written when the
      focus goes meanwhile (BeginGiveUp), and it is dropped when the window closes }
    function HoldsTyped: Boolean; virtual;
    { AOn: leaving it writes nothing for now }
    procedure KeepBackTyped(AOn: Boolean); virtual;
    procedure DropTyped; virtual;
    { it is about to be gone past: a data grid writes a cell only when it is left, so its record may not be in edit yet,
      and the button's DataSet.Cancel would find nothing to cancel }
    procedure BeforeGiveUp; virtual;
    { DropTyped, of this control and all inside it }
    procedure DropAllTyped;
    property TypedTextKeeper: TTypedTextEvent read FTypedTextKeeper write FTypedTextKeeper;
    { A step of a drag at X, Y (this control's units). AOther: what is dragged, to the control under the pointer
      (dsStart may put another object there); where it was dropped, to the one it began on (nil: nowhere). True
      from dsEnter and dsMove: it can be dropped here. }
    function DragStep(AStep: TDragStep; var AOther: TObject; X, Y: Integer): Boolean; virtual;
    function Focused: Boolean;
    procedure SetFocus; virtual;
    function CanFocus: Boolean;
    { CanFocus, whether its window is on the screen or not yet (again): a focus given before the window is shown is the
      control it opens on }
    function CanFocusOnceShown: Boolean;
    { a mouse press gives it the keyboard focus (when it can take it); a menu bar and a tool bar keep the focus where
      it was, as Windows' do - their keys (F10, Alt, Tab) still reach them (user 2026-12-09: Edit > XML Documentation
      Comment from the menu, the editor did not get what was typed next) }
    function FocusOnClick: Boolean; virtual;
    { Tab goes round inside it only, while the focus is in it (the frame of an MDI child); False by default }
    function KeepsTab: Boolean; virtual;
    { other controls go inside it in a designer (a form, a panel, a group box) }
    function AcceptsControls: Boolean; virtual;
    { position of this control relative to its window's client area }
    procedure FormOrigin(out X, Y: Single);
    { its place in the window that draws it (a form without a window of its own counted in) }
    procedure WindowOrigin(out X, Y: Single);
    function ControlAt(X, Y: Single): TControl;
    { a point on the screen in pixels from this control's corner (at its window's scale), and back - as
      ScreenToClient / ClientToScreen with the window of a form that has one }
    function ScreenToPixels(const APoint: TPoint): TPoint;
    function PixelsToScreen(const APoint: TPoint): TPoint;
    { On a window's overlay layer: the mouse was pressed outside it. True: it closes (a drop-down) and the press
      ends there; False (the default): the press goes on to what is under it. }
    function OverlayOutsidePress: Boolean; virtual;
    { The space kept around it when its parent aligns it (Align not alNone): Left, Top, Right, Bottom. None by
      default; VCL's Margins with AlignWithMargins (the compatibility layer) give theirs. }
    function AlignMargins: TRectF; virtual;
    { On a window's overlay layer with the mouse (a drop-down): a soft shadow under it. True by default; a menu
      says False (the user: no shadow under menus). }
    function OverlayShadow: Boolean; virtual;
    { on the overlay layer: the mouse goes to it (a menu), not through it (a hint) }
    property OverlayHitTest: Boolean read FOverlayHitTest;
    { The mouse is meant for it: False for a mark over others (a drag line, a progress spinner) - the press goes
      to what is under it, as a window that answers WM_NCHITTEST with HTTRANSPARENT had it. }
    function HitTestVisible: Boolean; virtual;
    { The control's own flag: drawn, takes the focus. Visible is the same but for a form, whose Visible is whether
      it is shown - and in a designer only a value. }
    function OwnVisible: Boolean;
    { How far around it the mouse still finds it (each side, in its units): a thin line (a splitter, 1 px) is
      taken from a few pixels beside it, before what lies under that margin. 0 by default. }
    function HitMargin: Single; virtual;
    { Runs OnClick (an enabled control): a left click inside it, or a control's own (a button's Space). }
    procedure Click; virtual;
    property Parent: TControl read FParent write SetParent;
    property ChildCount: Integer read GetChildCount;
    property Children[AIndex: Integer]: TControl read GetChild;
  published
    { the distance from the parent's left edge, in units of 1/96 inch (as Top, Width and Height) }
    property Left: Single read GetLeft write SetLeft;
    { the distance from the parent's top edge }
    property Top: Single read GetTop write SetTop;
    { how wide the control is }
    property Width: Single read GetWidth write SetWidth;
    { how high the control is }
    property Height: Single read GetHeight write SetHeight;
    { False: not shown, and it takes no place in an aligned layout }
    property Visible: Boolean read GetVisible write SetVisible default True;
    { False: drawn gray, and it takes neither the mouse nor the keyboard }
    property Enabled: Boolean read GetEnabled write SetEnabled default True;
    { True: Tab goes to it }
    property TabStop: Boolean read FTabStop write FTabStop default False;
    { its turn when Tab goes around, among the parent's controls: the lowest first }
    property TabOrder: Integer read FTabOrder write FTabOrder default 0;
    { the side of the parent it fills and follows: alTop, alBottom, alLeft, alRight; alClient takes what is left }
    property Align: TAlign read FAlign write SetAlign default alNone;
    { the parent's edges it keeps its distance to when the parent is resized; two opposite ones stretch it }
    property Anchors: TAnchors read FAnchors write FAnchors default [akLeft, akTop];
    { In a form that scrolls (AutoScroll) it stays where it is, and its place does not count for how far the form
      scrolls. True from the start for a menu bar, a caption bar, a ribbon, a status bar and a dialog's row of buttons }
    property KeepsPlace: Boolean read FKeepsPlace write FKeepsPlace;
    { the text of the tip shown while the mouse rests on it, when ShowHint is on }
    property Hint: string read FHint write FHint;
    { the mouse pointer over it (crHandPoint); crDefault: the usual one }
    property Cursor: TCursor read FCursor write FCursor default 0;
    { CSS classes (.primary), separated by spaces }
    property StyleClass: string read FStyleClass write SetStyleClass;
    { the control's own declarations, last in the cascade: 'color: red; border-radius: 0' }
    property Style: string read FStyle write SetStyle;
    { it was clicked, or pressed with the keyboard }
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    { it was double-clicked }
    property OnDblClick: TNotifyEvent read FOnDblClick write FOnDblClick;
    { a mouse button went down over it; X and Y are from its top left corner }
    property OnMouseDown: TMouseEvent read FOnMouseDown write FOnMouseDown;
    { the mouse button that went down over it came up }
    property OnMouseUp: TMouseEvent read FOnMouseUp write FOnMouseUp;
    { the mouse moved over it }
    property OnMouseMove: TMouseMoveEvent read FOnMouseMove write FOnMouseMove;
    { the mouse came over it }
    property OnMouseEnter: TNotifyEvent read FOnMouseEnter write FOnMouseEnter;
    { the mouse left it }
    property OnMouseLeave: TNotifyEvent read FOnMouseLeave write FOnMouseLeave;
    { the wheel was turned over it; Handled := True keeps it from scrolling }
    property OnMouseWheel: TMouseWheelEvent read FOnMouseWheel write FOnMouseWheel;
    { a key went down while it has the focus; Key is a VK_ code, Key := 0 swallows it }
    property OnKeyDown: TKeyEvent read FOnKeyDown write FOnKeyDown;
    { a key came up while it has the focus }
    property OnKeyUp: TKeyEvent read FOnKeyUp write FOnKeyUp;
    { a character was typed while it has the focus; Key := #0 swallows it }
    property OnKeyPress: TKeyPressEvent read FOnKeyPress write FOnKeyPress;
    { it got the focus }
    property OnEnter: TNotifyEvent read FOnEnter write FOnEnter;
    { it lost the focus to another control }
    property OnExit: TNotifyEvent read FOnExit write FOnExit;
    { its size changed }
    property OnResize: TNotifyEvent read FOnResize write FOnResize;
    { its menu is asked for (right click, Shift+F10), before PopupMenu; Handled := True: no PopupMenu }
    property OnContextPopup: TContextPopupEvent read FOnContextPopup write FOnContextPopup;
  end;
  TControlClass = class of TControl;

  { A control with a window: paints its windowless children with Direct2D and
    routes mouse and keyboard input to them. Creating the window is left to
    the descendant (TForm). }
  TWinControl = class(TControl)
  private
    FTarget: ID2D1HwndRenderTarget;
    { FTarget has a whole frame }
    FFramePainted: Boolean;
    FCanvas: TCanvas;
    FFocused: TControl;
    { the innermost control told that the focus came into it (it and those around it are entered); the one told that the
      keys come to it. Behind FFocused while it moves: a handler may move it on }
    FEntered, FKeyTold: TControl;
    { the control the focus is leaving, back to which an exception in its exit gives it }
    FLeaving: TControl;
    FHover: TControl;
    FCapture: TControl;
    { the control an input message is being given to: nil when it is freed meanwhile (by its own handler) }
    FInputTarget: TControl;
    FPaintPosted: Boolean;
    { a paint asked for while this one draws (see RequestPaint) }
    FRendering: Boolean;
    FPaintDeferred: Boolean;
    { SettleLayouts at work: a paint asked for meanwhile comes after it }
    FSettling: Boolean;
    FPaintSkipped: Boolean;
    { the last frame Windows was given was not shown to anybody though the display is on (the screen is locked, the
      window is on another virtual desktop) }
    FOccluded: Boolean;
    { what a window nobody sees is painted into, and the last frame is in. Kept from one frame to the next: the bitmaps
      the controls make for a target are made for it once }
    FHiddenFrame: ID2D1BitmapRenderTarget;
    FShownTriedAt: QWord;
    { the paints asked for one soon after the other while nobody sees them, and when the last one was }
    FUnseenPaints: Integer;
    FUnseenAskedAt: QWord;
    { the device context of the WM_PAINT being answered }
    FPaintDC: HDC;
    FTrackingLeave: Boolean;
    FDesigner: TDesigner;
    { the overlay layer: controls drawn over the tree, outside it (see AddOverlay) }
    FOverlays: TList;
    FModalScope: TControl;
    { the key pressed last, when it was used up (a default button, Tab, KeyEntry), and its message's data: the character
      Windows makes of it, which is in the queue already, is not a second key }
    FTakenKey: Word;
    FTakenData: LPARAM;
    { Enter, Esc and Tab whose press went to the forms and the controls: only their release does too }
    FKeysSeen: set of Byte;
    { the forms' OnKeyPress has had the Enter being pressed (a memo's: see KeyDownCame) }
    FEnterAsked: Boolean;
    { nobody used the Esc being pressed: its character may still be }
    FEscapeWaits: Boolean;
    { a paint of its own accord has to wait: see RequestPaint }
    function PaintWaits: Boolean;
    procedure DeferPaint;
    { FHiddenFrame, at least as large as the window }
    function MakeHiddenFrame: HRESULT;
    { the frame drawn while nobody saw the window, given to Windows; True: it is seen now }
    function TryToShow: Boolean;
    { a control goes away, or to another window (AOutside: what it was in) }
    procedure ForgetEntered(AControl, AOutside: TControl);
    procedure TellFocusMoved;
    procedure TellFocusSteps;
    procedure SetDesigner(AValue: TDesigner);
    function OverlayAt(X, Y: Single): TControl;
    function OverlayPressedOutside(X, Y: Single): Boolean;
    { the windowless designed form (its designer set) C is in, or nil }
    { AKey offered to the windows AFrom is in, the innermost first (DialogKey); True: one took it }
    function DialogKeyFrom(AFrom: TControl; AKey: Word): Boolean;
    { AKey offered to the controls around the focused one, the innermost first (TakesChildKey) }
    function KeyTakenAround(AKey: Word): Boolean;
    function DesignSurfaceOf(C: TControl): TWinControl;
    function DesignSurfaceMessage(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; var AResult: LRESULT): Boolean;
    function ShiftState: TShiftState;
    procedure CollectTabStops(AControl: TControl; AList: TList);
    { where Tab goes round now: a dialog shown in this window, what keeps the Tab, or the window }
    function TabScope: TControl;
    { AList: only what Enter stops at, and the focused control }
    procedure KeepEntryStops(AList: TList);
    function MoveFocus(ABackwards, AEntry: Boolean): Boolean;
    { a key the focused control left, to the form it is in }
    function UnusedKeyFrom(AFrom: TControl; AKey: Word): Boolean;
    { who a key is for: the focused control, else the form the user is in (IsKeyForm); nil: neither }
    function KeyReceiver: TControl;
    { the forms with KeyPreview AReceiver is in get the key first, the outermost before those inside it. True: it goes
      on to AReceiver. False: one took it (AKey 0), or moved the focus and so was done with it }
    function KeyPreviewed(AReceiver: TControl; AStage: TKeyStage; var AKey: Word; AShift: TShiftState): Boolean;
    procedure KeyDownCame(AKey: Word; AData: LPARAM);
    procedure KeyUpCame(AKey: Word; AData: LPARAM);
    procedure CharacterCame(ACharacter: Word; AData: LPARAM);
    { Alt and a key, and F10. True: taken, nothing of Windows' (the menu) follows }
    function SystemKeyCame(AMsg: Cardinal; AKey: Word; AData: LPARAM): Boolean;
  protected
    FHandle: HWND;
    FDpi: Cardinal;
    { a magnification of its own over the DPI (a designer's zoom); 1 normally }
    FZoom: Single;
    procedure Render;
    { every container inside that waits with its layout (TControl.SettleLayout) does it now: before a paint, and before
      a form shows or its place is worked out }
    procedure SettleLayouts;
    procedure RenderInto(AOnly: TControl; ADC: HDC; AX, AY: Integer);
    procedure DiscardTarget;
    { Window messages; AHandled = False passes the message to DefWindowProc. }
    function WndProc(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AHandled: Boolean): LRESULT; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Ask for a repaint. Any thread. }
    procedure RequestPaint;
    { nobody can see what is painted: the display is off, the window is minimized, the screen is locked. It is painted
      all the same (PrintWindow has the picture), but frames that ask for the next one come four times a second }
    function IsUnseen: Boolean;
    { AControl, one of this window's or the window itself, onto a device context now: see the VCL surface's PaintTo }
    procedure PaintControlTo(AControl: TControl; ADC: HDC; X, Y: Integer);
    { the picture under AControl - what the controls it is in paint, from the outermost in, without their children -
      onto a device context, ABounds being AControl's coordinates and the device context's too. Also while the window is
      painted. False: nothing was drawn, the window has not been painted yet }
    function PaintGroundTo(AControl: TControl; ADC: HDC; const ABounds: TRect): Boolean;
    { the target this window is painted on, with its last frame: nil before the first and while it is painted }
    function PaintedTarget: ID2D1RenderTarget;
    { ATarget is this window's own, not a bitmap's (PaintControlTo) }
    function PaintsOn(const ATarget: ID2D1RenderTarget): Boolean;
    { device pixels per control unit (DPI / 96) }
    function Scale: Single;
    { The design host's hook; nil in an application. }
    property Designer: TDesigner read FDesigner write SetDesigner;
    { the control under the mouse (it got CM_MOUSEENTER), nil when none }
    property HoverControl: TControl read FHover;
    property Handle: HWND read FHandle;
    property Dpi: Cardinal read FDpi;
    { drawn and hit at this magnification (5% to 400%): the window grows with it, the units stay }
    procedure SetZoom(AValue: Single);
    property Zoom: Single read FZoom write SetZoom;
    property FocusedControl: TControl read FFocused;
    { The overlay layer (a hint, a drop-down, a menu inside the window, as GPUI does: no window of its own, so
      the window keeps the activation and nothing flickers). AControl is drawn over the whole tree at its
      Left/Top (this window's units) and is not part of it: no layout, not a child. AHitTest: the mouse goes
      to it where it is (a menu), else through it (a hint). Any thread. }
    procedure AddOverlay(AControl: TControl; AHitTest: Boolean);
    procedure RemoveOverlay(AControl: TControl);
    function IsOverlay(AControl: TControl): Boolean;
    { the overlays, the lowest first }
    function OverlayCount: Integer;
    function OverlayItem(AIndex: Integer): TControl;
    { draws into a window of its own: it has one, or it is not inside another (not yet made) }
    function OwnsWindow: Boolean;
    { Move the focus to the next (previous) tab stop - inside ModalScope while that is set. }
    procedure FocusNext(ABackwards: Boolean);
    { Enter's way: Tab's, but only to what TakesEntry, and not round again. False: there is none further on }
    function FocusNextEntry(ABackwards: Boolean): Boolean;
    { the focused control is the last of the tab stops (backwards: the first): a form inside another program's window
      gives the Tab key back there }
    function IsAtTabEnd(ABackwards: Boolean): Boolean;
    { The nearest of the same stops that lies below (above) the focused control and shares some of its width. By place
      and not by the tab order: with two columns the next in order is often the field beside. False: there is none }
    function FocusEntryBeside(ADown: Boolean): Boolean;
    { LeaveByKey of the focused control and of what it is in, the innermost first. False: one refused }
    function LeaveFocusByKey: Boolean;
    { the focused control, or the one around it, that HoldsTyped; nil }
    function TypedHolder: TControl;
    { AData a WM_SYSCHAR's: its key was taken by a form's or a control's OnKeyDown, the letter is not an accelerator too }
    function SystemCharacterTaken(AData: LPARAM): Boolean;
    { No control of this window has the focus any more (the window itself keeps the keyboard: shortcuts work,
      Tab goes to the first tab stop). }
    procedure ClearFocus;
    { A dialog shown inside this window (its overlay): Tab goes round inside it only. }
    property ModalScope: TControl read FModalScope write FModalScope;
    { Enter or Esc the focused control left (its KeyDown kept the key): offered to the windows it is in, the
      innermost first - a dialog's default or cancel button takes it (VCL's CM_DIALOGKEY). True: taken. }
    function DialogKey(AKey: Word): Boolean; virtual;
    { A key (AKey) neither the program nor the focused control used, asked of what it is in from the inside out: Up or
      Down (ArrowsLeave), Enter or Esc (GivesKeyBack). A form with KeyEntry goes on with it as from any other field.
      True: it did }
    function UnusedKey(AKey: Word): Boolean; virtual;
    { the form the keys are for while nothing in the window has the focus: its own; an MDI form's active child }
    function KeyForm: TControl; virtual;
  end;

const
  { the platform's own window messages: WM_APP + 1 .. WM_APP + 15 (WM_UI_PAINT here, WM_UI_CALL and WM_UI_SYNC in
    Vcl.Base.Forms). A library's message to a control's or form's window takes another number - one of these
    taken by a handler of its own never reaches the platform (SC's start-up message on WM_APP + 1 swallowed every
    repaint of an SC form: a dialog's list chose a row and never showed it) }
  WM_UI_PAINT = WM_APP + 1;
  { the timer of a paint asked for while painting (TWinControl.RequestPaint) }
  DeferredPaintTimer = $7F51;
  { asks whether a window nobody saw is seen again (TWinControl.TryToShow) }
  HiddenFrameTimer = $7F52;

  crDefault = TCursor(0); crNone = TCursor(-1); crArrow = TCursor(-2); crCross = TCursor(-3);
  crIBeam = TCursor(-4); crSizeNESW = TCursor(-6); crSizeNS = TCursor(-7); crSizeNWSE = TCursor(-8);
  crSizeWE = TCursor(-9); crUpArrow = TCursor(-10); crHourGlass = TCursor(-11); crNo = TCursor(-18);
  crAppStart = TCursor(-19); crHelp = TCursor(-20); crHandPoint = TCursor(-21); crSizeAll = TCursor(-22);
  crHSplit = TCursor(-14); crVSplit = TCursor(-15); crDrag = TCursor(-12); crNoDrop = TCursor(-13);

{ The system cursor for a TCursor (0 for crDefault and crNone). }
function CursorHandle(ACursor: TCursor): HCURSOR;

var
  { a form file is setting a property of this component now (Vcl.FormFile.IsSetByFormFile) }
  FormFileSets: function(AComponent: TComponent): Boolean;
  { Set by Vcl.Automation: answers WM_GETOBJECT (True = handled, AResult set),
    and hears about focus, value changes and controls going away. }
  AutomationGetObject: function(AWindow: TWinControl; AWParam: WPARAM; ALParam: LPARAM; out AResult: LRESULT): Boolean;
  AutomationNotify: procedure(AControl: TControl; AWhat: Integer);
  { Set by Vcl.WinControls while a control is being dragged: a window's message goes there first (True = taken),
    and it hears about a control going away. }
  DragMessage: function(AWindow: TWinControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AResult: LRESULT): Boolean;
  DragControlGone: procedure(AControl: TControl);
  { where the last mouse message put the pointer (screen pixels) }
  MouseMessagePoint: TPoint;

const
  { AutomationNotify.AWhat }
  anFocus = 1;
  anValue = 2;
  anGone = 3;

procedure UILock;
procedure UIUnlock;
{ A control tells, while the wheel is delivered to it, that it had no use for it: what is around it may scroll }
procedure WheelNotUsed;

var
  { CSS transitions end at once (a test run, which reads colours right after a change: Application.Unattended
    sets it; the system's reduced motion could too) }
  ReduceMotion: Boolean = False;

{ LUMI_INPUT_TRACE=<file>: the mouse presses and releases windows get, and where they go, appended to the file }
procedure InputTrace(const ALine: string);
function InputTracing: Boolean;

{ the WM_KEYDOWN being handled is a repeat of a key held down: a button is not pressed by those }
function KeyIsRepeated: Boolean;

{ a message from the queue is the user at work: a key down (not a held one repeating: the key that opened a dialog is
  not pressed in it), a button down, the wheel - not the pointer passing }
function IsUserPress(const AMsg: MSG): Boolean;

{ the buttons, Shift and Ctrl a mouse message tells of (MK_* in its wParam), and Alt from the keyboard }
function MouseKeysToShiftState(AKeys: Word): TShiftState;

type
  { A container that gives each child a cell of its own (TGridPanel), asked by the form designer: AChild was put at
    AX, AY (the container's units) - it goes into the cell there; -1, -1: back into the cell it has. }
  IDesignCells = interface
    ['{6B0E7D1C-3C57-4B0D-9A43-1D5E0A7C52F8}']
    procedure DesignPlaceChild(AChild: TControl; AX, AY: Integer);
  end;

  { A container that decides itself where its children are and how large (TFieldPanel, TFieldBox), asked by the form
    designer. }
  IDesignLayout = interface
    ['{3F5D2C8A-91B4-4E0C-8D37-5A6E1F90B7C4}']
    { a control of AClass may be put into it }
    function DesignAccepts(AClass: TClass): Boolean;
    { the edges of AControl - a child, or the container itself - that a drag may move }
    function DesignSizeEdges(AControl: TControl): TAnchors;
  end;

  { A container whose Tab goes from cell to cell, a cell to edit no control yet (TGridPanel). }
  ITabCells = interface
    ['{0C9E5B52-7D0B-4A5E-8E7C-2B3B1B0E9D64}']
    { False: it has no cells to edit, Tab goes by the tab order as everywhere }
    function HasTabCells: Boolean;
    { from AFrom inside it (nil: Tab comes in from outside) to the next stop; AStops: the window's stops in order.
      False: there is none that way - Tab goes on past the container }
    function MoveTab(AFrom: TControl; AStops: TList; ABackwards: Boolean): Boolean;
  end;

var
  { the key a control was given by KeyMessage and had no use for, set by a control that handles it there; 0: it was used }
  KeyNotUsed: Word;
  { Vcl.Forms': finishes the field being typed into, see FinishEditBefore }
  EditFinisher: function(ACommand: TObject): Boolean;
  { the field being finished stays in use: what is edited inside a control (a grid's cell) is written and goes on being
    edited, and nothing is touched that the person did not change. Set around FinishEdit for a command on a form without
    KeyEntry }
  FinishingInPlace: Boolean;
  { the control whose refused text kept a command from running: the next Esc takes that back, on every form. Only to be
    compared: the control may be gone meanwhile }
  RefusedField: TControl;
  { the message the program's message loop is handling now; 0 outside it }
  DispatchedMessage: Cardinal;

{ A command is about to run that did not take the focus: a shortcut, a tool button, a menu item. What is being typed is
  made the value first; the focus, the selection and the caret stay. ACommand: the action or command it runs, or nil.
  False: what was typed is no value; do not run it }
function FinishEditBefore(ACommand: TObject = nil): Boolean;

{ Something that cancels runs until EndGiveUp, which takes what this gave: what is being typed in AWindow is left alone.
  When the focus moves away meanwhile it is neither checked nor written; it stays where it was typed, for as long as the
  window does }
function BeginGiveUp(AWindow: TWinControl): Boolean;
procedure EndGiveUp(ABegun: Boolean);

{ Windows has said that the display went off or on (Vcl.Base.Forms); on: every window is painted anew }
procedure DisplayChanged(AIsOn: Boolean);

implementation

uses
  System.Math,
  Win32.Graphics.Dxgi.Common,
  Vcl.CanvasWalk;

function FinishEditBefore(ACommand: TObject): Boolean;
begin
  Result := not Assigned(EditFinisher) or EditFinisher(ACommand);
end;

const
  { the shadow under a menu or drop-down on the overlay layer, in the window's units }
  OverlayShadowSize = 8;

{ ---- TSizeConstraints ---- }

procedure TSizeConstraints.SetValue(AIndex, AValue: Integer);
begin
  case AIndex of
    0: FMaxHeight := AValue;
    1: FMaxWidth := AValue;
    2: FMinHeight := AValue;
    3: FMinWidth := AValue;
  end;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TSizeConstraints.Assign(Source: TPersistent);
begin
  if Source is TSizeConstraints then
  begin
    FMaxHeight := TSizeConstraints(Source).FMaxHeight;
    FMaxWidth := TSizeConstraints(Source).FMaxWidth;
    FMinHeight := TSizeConstraints(Source).FMinHeight;
    FMinWidth := TSizeConstraints(Source).FMinWidth;
    if Assigned(FOnChange) then
      FOnChange(Self);
  end
  else
    inherited Assign(Source);
end;

const
  { in Win32.UI.Controls (commctrl.h), which this unit does not otherwise need }
  WM_MOUSELEAVE = $02A3;
  { in Win32.System.SystemServices (winuser.h): the buttons still down, in a mouse message's wParam }
  MK_LBUTTON = $0001;
  MK_RBUTTON = $0002;
  MK_SHIFT = $0004;
  MK_CONTROL = $0008;
  MK_MBUTTON = $0010;

var
  GLock: CRITICAL_SECTION;
  { what BeginGiveUp goes past, the innermost call last }
  GGivenUp: TList;
  { every TWinControl alive: a control freed while out of any window clears itself from all of them }
  GWinControls: TList;
  { a window is handing a wheel to a control (WM_MOUSEWHEEL): one coming back to a window then goes no further }
  WheelDispatching: Boolean;
  { no control took the wheel being delivered (WheelNotUsed) }
  WheelUnused: Boolean;

procedure WheelNotUsed;
begin
  WheelUnused := True;
end;

procedure UILock;
begin
  EnterCriticalSection(GLock);
end;

procedure UIUnlock;
begin
  LeaveCriticalSection(GLock);
end;

{ TControl }

constructor TControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FParentColor := True;
  FParentFont := True;
  FChildren := TList.Create;
  FVisible := True;
  FAnchors := [akLeft, akTop];
  FEnabled := True;
  FWidth := 100;
  FHeight := 24;
end;

destructor TControl.Destroy;
var
  I: Integer;
  W: TWinControl;
begin
  if Assigned(GGivenUp) then
    for I := GGivenUp.Count - 1 downto 0 do
      if GGivenUp[I] = Pointer(Self) then
        GGivenUp[I] := nil;
  if Assigned(DragControlGone) then
    DragControlGone(Self);
  UILock;
  try
    W := WindowControl;
    if Assigned(W) then
    begin
      if W.FFocused = Self then W.FFocused := nil;
      if W.FHover = Self then W.FHover := nil;
      if W.FCapture = Self then W.FCapture := nil;
      if W.FInputTarget = Self then W.FInputTarget := nil;
      W.ForgetEntered(Self, FParent);
    end
    else if Assigned(GWinControls) then
      { freed out of any window (taken out first, then freed): any window may still name it }
      for I := 0 to GWinControls.Count - 1 do
      begin
        W := TWinControl(GWinControls[I]);
        if W.FFocused = Self then W.FFocused := nil;
        if W.FHover = Self then W.FHover := nil;
        if W.FCapture = Self then W.FCapture := nil;
        if W.FInputTarget = Self then W.FInputTarget := nil;
        W.ForgetEntered(Self, FParent);
      end;
    if Assigned(FAutomationProvider) and Assigned(AutomationNotify) then
      AutomationNotify(Self, anGone);
    FAutomationProvider := nil;
    SetParent(nil);
    for I := 0 to FChildren.Count - 1 do
      TControl(FChildren[I]).FParent := nil;
    FreeAndNil(FChildren);
  finally
    UIUnlock;
  end;
  inherited Destroy;
end;

procedure TControl.FreeInstance;
begin
  if FEvents > 0 then
    FFreedInEvent := True
  else
    inherited FreeInstance;
end;

procedure TControl.HoldForEvent;
begin
  Inc(FEvents);
end;

procedure TControl.EventDone;
begin
  Dec(FEvents);
  if FFreedInEvent and (FEvents = 0) then
    FreeInstance;
end;

procedure TControl.SetParentComponent(AParent: TComponent);
begin
  if AParent is TControl then
    Parent := TControl(AParent);
end;

function TControl.GetParentComponent: TComponent;
begin
  Result := FParent;
end;

function TControl.HasParent: Boolean;
begin
  Result := Assigned(FParent);
end;

procedure TControl.Changed;
var
  W: TWinControl;
begin
  W := WindowControl;
  if Assigned(W) then
    W.RequestPaint;
end;

procedure TControl.SetParent(AValue: TControl);
begin
  var Placed := False;
  var Left_: TControl := nil;
  UILock;
  try
    if FParent = AValue then
      Exit;
    { an overlay of its window (drawn over it, not a child): out of the window's overlays - left there, a control
      freed or moved was still painted and hit-tested from freed memory }
    if (FParent is TWinControl) and TWinControl(FParent).IsOverlay(Self) then
    begin
      TWinControl(FParent).FOverlays.Remove(Self);
      TWinControl(FParent).RequestPaint;
    end;
    Placed := not Assigned(FParent) and Assigned(AValue);
    { leaving its window: the window forgets it and what is inside it as hovered, captured or focused.
      Note: the destructor only clears the window it is in when freed - a control taken out first (Parent := nil,
        then Free: a dock site's tabs when a group splits) left the old window's FHover on freed memory, and the
        next mouse leave called into it (2026-12-07, TPageControl.CMMouseLeave AV). }
    if Assigned(FParent) then
    begin
      var OldWindow := FParent.WindowControl;
      var NewWindow: TWinControl := nil;
      if Assigned(AValue) then
        NewWindow := AValue.WindowControl;
      if Assigned(OldWindow) and (OldWindow <> NewWindow) then
      begin
        var Inside := function(AControl: TControl): Boolean
          begin
            Result := False;
            while Assigned(AControl) do
            begin
              if AControl = Self then
                Exit(True);
              AControl := AControl.FParent;
            end;
          end;
        if Inside(OldWindow.FHover) then
          OldWindow.FHover := nil;
        if Inside(OldWindow.FCapture) then
          OldWindow.FCapture := nil;
        { focus only when it goes to another window: taken out for a moment (a relayout: Parent := nil, then back)
          it keeps the focus - clearing it there left the code editor without its caret (2026-12-07) }
        if Assigned(NewWindow) then
        begin
          if Inside(OldWindow.FFocused) then
            OldWindow.FFocused := nil;
          OldWindow.ForgetEntered(Self, FParent);
        end;
      end;
    end;
    { an overlay leaves the layer (it was never a child) }
    if Assigned(FParent) and (FParent is TWinControl) and TWinControl(FParent).IsOverlay(Self) then
    begin
      TWinControl(FParent).FOverlays.Remove(Self);
      FParent.Changed;
    end
    else if Assigned(FParent) then
    begin
      FParent.FChildren.Remove(Self);
      FParent.Changed;
      Left_ := FParent;
    end;
    FParent := AValue;
    if Assigned(FParent) then
    begin
      FParent.FChildren.Add(Self);
      FParent.LayoutChildren;
    end;
  finally
    UIUnlock;
  end;
  if Assigned(Left_) then
  begin
    Left_.ChildRemoved(Self);
    if Assigned(Left_.FContentScroll) then
      Left_.FContentScroll.ChildTaken(Left_, Self);
  end;
  if Assigned(FParent) then
    FParent.ChildInserted(Self);
  if Assigned(FParent) then
  begin
    ParentFontChanged;
    ParentColorChanged;
  end;
  { first placed in a tree: the size it was given before (see SetBounds) }
  if Placed and ((FWidth > 0) or (FHeight > 0)) then
    SizeChanged;
  Changed;
  UpdateShown;
end;

function TControl.GetLeft: Single;
begin
  UILock; try Result := FLeft; finally UIUnlock; end;
end;

function TControl.GetTop: Single;
begin
  UILock; try Result := FTop; finally UIUnlock; end;
end;

function TControl.GetWidth: Single;
begin
  UILock; try Result := FWidth; finally UIUnlock; end;
end;

function TControl.GetHeight: Single;
begin
  UILock; try Result := FHeight; finally UIUnlock; end;
end;

procedure TControl.SetLeft(AValue: Single);
begin
  SetBounds(AValue, Top, Width, Height);
end;

procedure TControl.SetTop(AValue: Single);
begin
  SetBounds(Left, AValue, Width, Height);
end;

procedure TControl.SetWidth(AValue: Single);
begin
  SetBounds(Left, Top, AValue, Height);
end;

procedure TControl.SetHeight(AValue: Single);
begin
  SetBounds(Left, Top, Width, AValue);
end;

procedure TControl.SetBounds(ALeft, ATop, AWidth, AHeight: Single);
begin
  var Resized := (AWidth <> FWidth) or (AHeight <> FHeight);
  var WasMoved := (ALeft <> FLeft) or (ATop <> FTop);
  { the same place and size: nothing to lay out (Delphi's does nothing either). A layout that sets every control
    to where it already is went through the whole tree under each one - a millisecond a call in a window of
    some thousand controls. }
  if not Resized and not WasMoved then
    Exit;
  if Resized then
  begin
    SizeAsked(AWidth, AHeight);
    Resized := (AWidth <> FWidth) or (AHeight <> FHeight);
    if not Resized and not WasMoved then
      Exit;
  end;
  UILock;
  try
    FLeft := ALeft;
    FTop := ATop;
    FWidth := AWidth;
    FHeight := AHeight;
    LayoutChildren;
    if Assigned(FParent) and (FAlign <> alNone) then
      FParent.LayoutChildren;
  finally
    UIUnlock;
  end;
  { a control outside a tree is told nothing (a constructor that sets its own
    size would hear it before its fields exist); it hears its size when placed }
  if Resized and Assigned(FParent) then
    SizeChanged;
  if WasMoved or Resized then
  begin
    BoundsChanged(WasMoved, Resized);
    if Assigned(FParent) then
      FParent.ChildBoundsChanged(Self);
    if Assigned(FParent) and Assigned(FParent.FContentScroll) then
      FParent.FContentScroll.ChildMoved(FParent, Self);
    { only then: a parent that places its children while it paints would be asked to paint again for ever }
    Changed;
  end;
end;

function TControl.PaintsNothing: Boolean;
begin
  Result := False;
end;

function TControl.PlaceControl: TControl;
begin
  Result := Self;
end;

procedure TControl.SizeAsked(var AWidth, AHeight: Single);
begin
end;

procedure TControl.BoundsChanged(AMoved, AResized: Boolean);
begin
end;

procedure TControl.ChildBoundsChanged(AChild: TControl);
begin
end;

procedure TControl.ChildInserted(AChild: TControl);
begin
end;

procedure TControl.ChildRemoved(AChild: TControl);
begin
end;

function TControl.GetVisible: Boolean;
begin
  UILock; try Result := FVisible; finally UIUnlock; end;
end;

procedure TControl.SetVisible(AValue: Boolean);
begin
  UILock;
  try
    if FVisible = AValue then
      Exit;
    FVisible := AValue;
    if Assigned(FParent) then FParent.LayoutChildren;
  finally
    UIUnlock;
  end;
  VisibleChanged;
  TellShowingChanged;
  Changed;
  UpdateShown;
end;

function TControl.GetEnabled: Boolean;
begin
  UILock; try Result := FEnabled; finally UIUnlock; end;
end;

procedure TControl.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then
    Exit;
  UILock; try FEnabled := AValue; finally UIUnlock; end;
  EnabledChanged;
  Changed;
end;

procedure TControl.SetAlign(AValue: TAlign);
begin
  UILock;
  try
    FAlign := AValue;
    if Assigned(FParent) then FParent.LayoutChildren;
  finally
    UIUnlock;
  end;
  Changed;
end;

function TControl.GetChildCount: Integer;
begin
  UILock; try Result := FChildren.Count; finally UIUnlock; end;
end;

function TControl.GetChild(AIndex: Integer): TControl;
begin
  UILock; try Result := TControl(FChildren[AIndex]); finally UIUnlock; end;
end;

function TControl.WindowControl: TWinControl;
var
  C: TControl;
begin
  C := Self;
  { the window that draws it and gets its input: a form shown inside another (no handle, on its overlay
    layer) is drawn by that one }
  while Assigned(C) and not ((C is TWinControl) and TWinControl(C).OwnsWindow) do
    C := C.FParent;
  Result := TWinControl(C);
end;

function TControl.Focused: Boolean;
var
  W: TWinControl;
begin
  W := WindowControl;
  Result := Assigned(W) and (W.FFocused = Self);
end;

function TControl.AcceptsControls: Boolean;
begin
  Result := Self is TWinControl;
end;

function TControl.FocusOnClick: Boolean;
begin
  Result := True;
end;

function TControl.KeepsTab: Boolean;
begin
  Result := False;
end;

procedure TControl.PressedInside(ATarget: TControl);
begin
end;

procedure TControl.FocusedInside(ATarget: TControl);
begin
end;

function TControl.HoldsControl(AControl: TControl): Boolean;
begin
  var Around := AControl;
  while Assigned(Around) and (Around <> Self) do
    Around := Around.FParent;
  Result := Assigned(Around);
end;

function TControl.CanFocus: Boolean;
var
  C: TControl;
begin
  Result := FTabStop or FocusWithoutTabStop;
  C := Self;
  while Result and Assigned(C) do
  begin
    Result := C.FVisible and C.FEnabled;
    C := C.FParent;
  end;
end;

function TControl.CanFocusOnceShown: Boolean;
begin
  Result := FTabStop or FocusWithoutTabStop;
  var Around := Self;
  while Result and Assigned(Around) do
  begin
    { the window itself: only whether it is enabled }
    var IsWindow := (Around is TWinControl) and not Assigned(Around.FParent);
    Result := Around.FEnabled and (Around.FVisible or IsWindow);
    Around := Around.FParent;
  end;
end;

procedure TControl.SetFocus;
var
  W: TWinControl;
  Old: TControl;
begin
  W := WindowControl;
  if not Assigned(W) then
    Exit;
  Old := W.FFocused;
  if Old = Self then
    Exit;
  W.FFocused := Self;
  W.TellFocusMoved;
  { a handler moved it on, or freed this control }
  if W.FFocused <> Self then
    Exit;
  Changed;
  if Assigned(AutomationNotify) then
    AutomationNotify(Self, anFocus);
  { what it is in hears of it, the innermost first - while the focus is still here (a handler may move it on) }
  var Around: TControl := Self;
  while Assigned(Around) and (W.FFocused = Self) do
  begin
    var Outer := Around.FParent;
    Around.FocusedInside(Self);
    if Assigned(Around.FContentScroll) then
      Around.FContentScroll.FocusCame(Around, Self);
    Around := Outer;
  end;
end;

procedure TControl.FormOrigin(out X, Y: Single);
var
  C: TControl;
begin
  X := 0;
  Y := 0;
  C := Self;
  { the form it is on - a designed form shown inside the IDE's window too (its designer works in its units) }
  while Assigned(C) and not (C is TWinControl) do
  begin
    X := X + C.FLeft;
    Y := Y + C.FTop;
    C := C.FParent;
  end;
end;

procedure TControl.WindowOrigin(out X, Y: Single);
var
  C: TControl;
begin
  X := 0;
  Y := 0;
  C := Self;
  { through a window without a handle of its own (a form shown inside another, on its overlay layer or in its
    tree) to the window that draws it and gets its input }
  while Assigned(C) and not ((C is TWinControl) and TWinControl(C).OwnsWindow) do
  begin
    X := X + C.FLeft;
    Y := Y + C.FTop;
    C := C.FParent;
  end;
end;

function TControl.ScreenToPixels(const APoint: TPoint): TPoint;
begin
  Result := APoint;
  var Window := WindowControl;
  if not Assigned(Window) or (Window.FHandle = 0) then
    Exit;
  ScreenToClient(Window.FHandle, Result);
  { a window's own corner is its client area's }
  if Self = Window then
    Exit;
  var OX, OY: Single;
  WindowOrigin(OX, OY);
  Result.X := Result.X - Round(OX * Window.Scale);
  Result.Y := Result.Y - Round(OY * Window.Scale);
end;

function TControl.PixelsToScreen(const APoint: TPoint): TPoint;
begin
  Result := APoint;
  var Window := WindowControl;
  if not Assigned(Window) or (Window.FHandle = 0) then
    Exit;
  if Self <> Window then
  begin
    var OX, OY: Single;
    WindowOrigin(OX, OY);
    Result.X := Result.X + Round(OX * Window.Scale);
    Result.Y := Result.Y + Round(OY * Window.Scale);
  end;
  ClientToScreen(Window.FHandle, Result);
end;

function TControl.OverlayOutsidePress: Boolean;
begin
  Result := False;
end;

function TControl.GetParentColor: Boolean;
begin
  Result := FParentColor;
end;

function TControl.GetParentFont: Boolean;
begin
  Result := FParentFont;
end;

procedure TControl.SetParentColor(AValue: Boolean);
begin
  FParentColor := AValue;
end;

procedure TControl.SetParentFont(AValue: Boolean);
begin
  FParentFont := AValue;
end;

function TControl.AlignMargins: TRectF;
begin
  Result := Default(TRectF);
end;

function TControl.OverlayShadow: Boolean;
begin
  Result := True;
end;

function TControl.HitMargin: Single;
begin
  Result := 0;
end;

function TControl.OwnVisible: Boolean;
begin
  Result := FVisible;
end;

function TControl.HitTestVisible: Boolean;
begin
  Result := True;
end;

{ the magnification a control's content is drawn at on its parent: a window inside another (a designed form)
  has its own zoom, anything else 1 }
function ContentZoom(C: TControl): Single;
begin
  Result := 1;
  if (C is TWinControl) and not TWinControl(C).OwnsWindow then
    Result := TWinControl(C).FZoom;
end;

function TControl.ControlAt(X, Y: Single): TControl;
var
  I: Integer;
  C: TControl;
begin
  { scrolled content is there only where it is seen }
  var Seen: TRectF;
  var Hidden := Assigned(FContentScroll) and FContentScroll.ClipsTo(Self, Seen) and
    not ((X >= Seen.Left) and (Y >= Seen.Top) and (X < Seen.Right) and (Y < Seen.Bottom));
  { a child with a margin (a thin line) first: beside it, it wins over its neighbours }
  for I := FChildren.Count - 1 downto 0 do
  begin
    C := TControl(FChildren[I]);
    if not C.FVisible or not C.HitTestVisible then
      Continue;
    if Hidden and not FContentScroll.StaysPut(Self, C) then
      Continue;
    var Margin := C.HitMargin;
    if (Margin > 0) and (X >= C.FLeft - Margin) and (Y >= C.FTop - Margin) and (X < C.FLeft + C.FWidth + Margin) and
      (Y < C.FTop + C.FHeight + Margin) then
      Exit(C);
  end;
  for I := FChildren.Count - 1 downto 0 do
  begin
    C := TControl(FChildren[I]);
    if Hidden and not FContentScroll.StaysPut(Self, C) then
      Continue;
    var Zoom := ContentZoom(C);
    if C.FVisible and C.HitTestVisible and (X >= C.FLeft) and (Y >= C.FTop) and
      (X < C.FLeft + C.FWidth * Zoom) and (Y < C.FTop + C.FHeight * Zoom) then
      Exit(C.ControlAt((X - C.FLeft) / Zoom, (Y - C.FTop) / Zoom));
  end;
  Result := Self;
end;

function NonNegative(AValue: Single): Single;
begin
  Result := if AValue < 0 then 0 else AValue;
end;

procedure TControl.GrowAtTop(AHeight: Single);
begin
  for var I := 0 to FChildren.Count - 1 do
    if TControl(FChildren[I]).FAlign = alNone then
      TControl(FChildren[I]).FTop := TControl(FChildren[I]).FTop + AHeight;
  FHeight := FHeight + AHeight;
  { the anchors measure from the last layout: the content moved with the growth, not against it }
  if FLaidOut then
    FLaidOutHeight := FLaidOutHeight + AHeight;
end;

function TControl.SettleLayout: Boolean;
begin
  Result := False;
end;

var
  { the containers that lay out before a paint (FollowLayout) }
  GLayoutFollowers: TList;

procedure TControl.FollowLayout(AFollow: Boolean);
begin
  UILock;
  try
    if not Assigned(GLayoutFollowers) then
      if AFollow then
        GLayoutFollowers := TList.Create
      else
        Exit;
    GLayoutFollowers.Remove(Self);
    if AFollow then
      GLayoutFollowers.Add(Self);
  finally
    UIUnlock;
  end;
end;

procedure TControl.MoveChild(AChild: TControl; AIndex: Integer);
begin
  UILock;
  try
    var From := FChildren.IndexOf(AChild);
    if (From < 0) or (From = AIndex) or (AIndex < 0) or (AIndex >= FChildren.Count) then
      Exit;
    FChildren.Move(From, AIndex);
  finally
    UIUnlock;
  end;
  Changed;
end;

procedure TControl.LayoutChildren;
type
  TWhich = (All, OnlyThoseStaying, OnlyThoseMoving);
var
  I: Integer;
  C: TControl;
  L, T, R, B: Single;

  { the children at the edges: each keeps its margins (AlignMargins) around it, inside the space it takes, and stands
    AMoved up and left of there }
  procedure PlaceEdges(AWhich: TWhich; const AMoved: TPointF);
  begin
    for var Index := 0 to FChildren.Count - 1 do
    begin
      var Child := TControl(FChildren[Index]);
      if not Child.FVisible or (Child.FAlign in [alNone, alClient]) then Continue;
      if (AWhich <> All) and (FContentScroll.StaysPut(Self, Child) <> (AWhich = OnlyThoseStaying)) then Continue;
      var M := Child.AlignMargins;
      case Child.FAlign of
        alTop:
          begin
            Child.FLeft := L + M.Left - AMoved.X; Child.FTop := T + M.Top - AMoved.Y;
            Child.FWidth := NonNegative(R - L - M.Left - M.Right);
            T := T + M.Top + Child.FHeight + M.Bottom;
          end;
        alBottom:
          begin
            Child.FLeft := L + M.Left - AMoved.X; Child.FTop := B - M.Bottom - Child.FHeight - AMoved.Y;
            Child.FWidth := NonNegative(R - L - M.Left - M.Right);
            B := B - M.Top - Child.FHeight - M.Bottom;
          end;
        alLeft:
          begin
            Child.FLeft := L + M.Left - AMoved.X; Child.FTop := T + M.Top - AMoved.Y;
            Child.FHeight := NonNegative(B - T - M.Top - M.Bottom);
            L := L + M.Left + Child.FWidth + M.Right;
          end;
        alRight:
          begin
            Child.FLeft := R - M.Right - Child.FWidth - AMoved.X; Child.FTop := T + M.Top - AMoved.Y;
            Child.FHeight := NonNegative(B - T - M.Top - M.Bottom);
            R := R - M.Left - Child.FWidth - M.Right;
          end;
      else
      end;
    end;
  end;

begin
  { the sizes before, to tell the children whose size this changes }
  var OldSizes: TArray<TPointF>;
  SetLength(OldSizes, FChildren.Count);
  for I := 0 to FChildren.Count - 1 do
    OldSizes[I] := PointF(TControl(FChildren[I]).FWidth, TControl(FChildren[I]).FHeight);
  { anchored (alNone) children follow the change of this control's size }
  var AnchorWidth := FWidth;
  var AnchorHeight := FHeight;
  if Assigned(FContentScroll) then
    FContentScroll.AnchorSize(Self, AnchorWidth, AnchorHeight);
  if FLaidOut then
  begin
    var DW := AnchorWidth - FLaidOutWidth;
    var DH := AnchorHeight - FLaidOutHeight;
    if (DW <> 0) or (DH <> 0) then
      for I := 0 to FChildren.Count - 1 do
      begin
        C := TControl(FChildren[I]);
        if C.FAlign <> alNone then Continue;
        if akRight in C.FAnchors then
          if akLeft in C.FAnchors then C.FWidth := C.FWidth + DW else C.FLeft := C.FLeft + DW;
        if akBottom in C.FAnchors then
          if akTop in C.FAnchors then C.FHeight := C.FHeight + DH else C.FTop := C.FTop + DH;
      end;
  end;
  FLaidOutWidth := AnchorWidth;
  FLaidOutHeight := AnchorHeight;
  FLaidOut := True;
  var Area := AlignRect;
  L := Area.Left;
  T := Area.Top;
  R := Area.Right;
  B := Area.Bottom;
  var Moved := PointF(0, 0);
  var BarRoom := PointF(0, 0);
  if not Assigned(FContentScroll) then
    PlaceEdges(All, Moved)
  else
  begin
    { what stays put has the edges of the window; the rest is laid out in what is left of it, beside the scroll bars }
    PlaceEdges(OnlyThoseStaying, Moved);
    Area := TRectF.Create(L, T, R, B);
    FContentScroll.TakeBars(Self, Area);
    BarRoom := PointF(R - Area.Right, B - Area.Bottom);
    L := Area.Left;
    T := Area.Top;
    R := Area.Right;
    B := Area.Bottom;
    Moved := FContentScroll.ScrolledBy;
    PlaceEdges(OnlyThoseMoving, Moved);
  end;
  for I := 0 to FChildren.Count - 1 do
  begin
    C := TControl(FChildren[I]);
    if C.FVisible and (C.FAlign = alClient) then
    begin
      var M := C.AlignMargins;
      C.FLeft := L + M.Left; C.FTop := T + M.Top;
      C.FWidth := NonNegative(R - L - M.Left - M.Right); C.FHeight := NonNegative(B - T - M.Top - M.Bottom);
      if Assigned(FContentScroll) then
        if FContentScroll.StaysPut(Self, C) then
        begin
          { a panel the content is on: under the scroll bars too }
          C.FWidth := C.FWidth + BarRoom.X;
          C.FHeight := C.FHeight + BarRoom.Y;
        end
        else
        begin
          C.FLeft := C.FLeft - Moved.X;
          C.FTop := C.FTop - Moved.Y;
        end;
    end;
  end;
  for I := 0 to FChildren.Count - 1 do
  begin
    C := TControl(FChildren[I]);
    C.LayoutChildren;
    if (I < Length(OldSizes)) and ((OldSizes[I].X <> C.FWidth) or (OldSizes[I].Y <> C.FHeight)) then
      C.SizeChanged;
  end;
  if Assigned(FContentScroll) then
    FContentScroll.LaidOut(Self);
end;

procedure TControl.Resize; begin end;

procedure TControl.SizeChanged;
begin
  Resize;
  if Assigned(FOnResize) then
    FOnResize(Self);
end;

procedure TControl.EnteredChanged(AEntered: Boolean); begin end;
procedure TControl.KeyFocusChanged(AFocused: Boolean); begin end;
function TControl.FocusWithoutTabStop: Boolean; begin Result := False; end;

procedure TControl.EnteredMoved(AEntered: Boolean);
begin
  HoldForEvent;
  try
    EnteredChanged(AEntered);
    if FFreedInEvent then
      Exit;
    if AEntered and Assigned(FOnEnter) then
      FOnEnter(Self)
    else if not AEntered and Assigned(FOnExit) then
      FOnExit(Self);
  finally
    EventDone;
  end;
end;

procedure TControl.FocusMoved(AFocused: Boolean);
begin
  HoldForEvent;
  try
    FocusChanged(AFocused);
    if FFreedInEvent then
      Exit;
    if AFocused and Assigned(FOnEnter) then
      FOnEnter(Self)
    else if not AFocused and Assigned(FOnExit) then
      FOnExit(Self);
  finally
    EventDone;
  end;
end;

procedure TControl.Click;
begin
  if Assigned(FOnClick) and FEnabled then
    FOnClick(Self);
end;

function TControl.AlignRect: TRectF;
begin
  Result := Types.RectF(0, 0, FWidth, FHeight);
end;
procedure TControl.EnabledChanged; begin end;
procedure TControl.VisibleChanged; begin end;
procedure TControl.ShowingChanged; begin end;
function TControl.SurfaceColor: System.UITypes.TColor; begin Result := TColorRec.SysNone; end;

procedure TControl.TellShowingChanged;
begin
  ShowingChanged;
  if FChildren <> nil then
    for var I := FChildren.Count - 1 downto 0 do
      if I < FChildren.Count then
        TControl(FChildren[I]).TellShowingChanged;
end;

procedure TControl.ShownChanged; begin end;
function TControl.WindowShown: Boolean; begin Result := False; end;

procedure TControl.UpdateShown(ASilent: Boolean);
begin
  if csDestroying in ComponentState then
    ASilent := True;
  { nothing changed here: nothing did inside it either (each change below starts at its own control) }
  var Now := FVisible and (if Assigned(FParent) then FParent.FShown else WindowShown);
  if Now = FShown then
    Exit;
  FShown := Now;
  { a handler may add, move or free the controls here: the list is walked again then, those done already are passed by }
  var I := 0;
  while Assigned(FChildren) and (I < FChildren.Count) do
  begin
    var Child := TControl(FChildren[I]);
    Child.UpdateShown(ASilent);
    if (I < FChildren.Count) and (FChildren[I] = Pointer(Child)) then
      Inc(I)
    else
      I := 0;
  end;
  if Self is TWinControl then
  begin
    I := 0;
    while I < TWinControl(Self).OverlayCount do
    begin
      var Overlay := TWinControl(Self).OverlayItem(I);
      Overlay.UpdateShown(ASilent);
      if (I < TWinControl(Self).OverlayCount) and (TWinControl(Self).OverlayItem(I) = Overlay) then
        Inc(I)
      else
        I := 0;
    end;
  end;
  { a handler inside it may have turned it back already. Last: a handler may free this control }
  if FShownTold = FShown then
    Exit;
  FShownTold := FShown;
  if not ASilent then
    ShownChanged;
end;

procedure TControl.BringToFront;
begin
  UILock;
  try
    if Assigned(FParent) and (FParent.FChildren.Remove(Self) >= 0) then
      FParent.FChildren.Add(Self);
  finally
    UIUnlock;
  end;
  Changed;
end;

procedure TControl.SendToBack;
begin
  UILock;
  try
    if Assigned(FParent) and (FParent.FChildren.Remove(Self) >= 0) then
      FParent.FChildren.Insert(0, Self);
  finally
    UIUnlock;
  end;
  Changed;
end;

function TControl.GetMouseCapture: Boolean;
begin
  var W := WindowControl;
  Result := Assigned(W) and (W.FCapture = Self);
end;

procedure TControl.SetMouseCapture(AValue: Boolean);
begin
  var W := WindowControl;
  if not Assigned(W) then
    Exit;
  if AValue then
  begin
    W.FCapture := Self;
    if W.FHandle <> 0 then
      SetCapture(W.FHandle);
  end
  else if W.FCapture = Self then
  begin
    W.FCapture := nil;
    ReleaseCapture;
  end;
end;

function TControl.TextBaseline: Single;
begin
  Result := -1;
end;

procedure TControl.Paint(ACanvas: TCanvas);
begin
end;

procedure TControl.PaintOver(ACanvas: TCanvas);
begin
end;

procedure TControl.MouseDown(X, Y: Single; AShift: TShiftState); begin end;
{ a left click let go inside it: OnClick (a control with its own MouseUp clicks its own way) }
procedure TControl.MouseUp(X, Y: Single; AShift: TShiftState);
begin
  if (X >= 0) and (Y >= 0) and (X < FWidth) and (Y < FHeight) then
    Click;
end;
procedure TControl.MouseMove(X, Y: Single; AShift: TShiftState); begin end;
procedure TControl.MouseLeave; begin end;
procedure TControl.MouseWheel(ADelta: Integer); begin end;
procedure TControl.WheelTurned(ADelta: Integer; AKeys: Word); begin MouseWheel(ADelta); end;
function TControl.DragStep(AStep: TDragStep; var AOther: TObject; X, Y: Integer): Boolean; begin Result := False; end;
procedure TControl.DoubleClick(X, Y: Single); begin end;
procedure TControl.KeyDown(var AKey: Word; AShift: TShiftState); begin end;
procedure TControl.KeyChar(AChar: WideChar); begin end;
function TControl.IsKeyForm: Boolean; begin Result := False; end;
procedure TControl.FormKey(AStage: TKeyStage; var AKey: Word; AShift: TShiftState; APreview: Boolean); begin end;
procedure TControl.UnusedEscape; begin end;
function TControl.KeyMessage(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean; begin Result := False; end;
function TControl.ImeMessage(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AResult: LRESULT): Boolean;
begin
  AResult := 0;
  Result := False;
end;
procedure TControl.KeyUp(var AKey: Word; AShift: TShiftState); begin end;
procedure TControl.MouseEnter; begin end;
function TControl.WantKeys: TWantKeys; begin Result := []; end;
function TControl.TakesChildKey(AFrom: TControl; AKey: Word; AShift: TShiftState): Boolean; begin Result := False; end;
function TControl.FinishEdit: Boolean; begin WriteValue; Result := True; end;
function TControl.InputUnread(out AReason: string): Boolean; begin AReason := ''; Result := False; end;
function TControl.LeaveByKey: Boolean; begin Result := True; end;

procedure TControl.LeaveFull;
begin
  var Window := WindowControl;
  if Assigned(Window) and (Window.FocusedControl = Self) and LeaveByKey and FinishEdit and
    (Window.FocusedControl = Self) then
    Window.FocusNextEntry(False);
end;
function TControl.TakesEntry: Boolean; begin Result := True; end;
procedure TControl.KeyHints(const AAdd: TKeyHintProc); begin end;
function TControl.SharesStop(AOther: TControl): Boolean; begin Result := False; end;
function TControl.ArrowsLeave: Boolean; begin Result := False; end;
function TControl.GivesKeyBack(AKey: Word): Boolean; begin Result := False; end;
function TControl.EnterIsForOpenList: Boolean; begin Result := False; end;
function TControl.UndoEdit: Boolean; begin Result := False; end;
function TControl.TakeBackEdit: Boolean;
begin
  Result := UndoEdit;
  if Assigned(FValueRestorer) and not (csDestroying in ComponentState) then
    Result := FValueRestorer(Result) or Result;
end;
procedure TControl.KeepEdit; begin end;
function TControl.TellWayBack(const AHint: string): Boolean; begin Result := False; end;

function TControl.ValueRefused(out AReason: string): Boolean;
begin
  AReason := '';
  Result := Assigned(FRefusalAsker) and not (csDestroying in ComponentState) and FRefusalAsker(AReason);
end;

procedure TControl.WriteValue;
begin
  if Assigned(FValueWriter) and not (csDestroying in ComponentState) then
    FValueWriter(Self);
end;

function TControl.HoldsTyped: Boolean;
begin
  Result := Assigned(FTypedTextKeeper) and not (csDestroying in ComponentState) and FTypedTextKeeper(tyAsk);
end;

procedure TControl.KeepBackTyped(AOn: Boolean);
begin
  if Assigned(FTypedTextKeeper) then
    FTypedTextKeeper(if AOn then tyKeepBack else tyLetGo);
end;

procedure TControl.BeforeGiveUp;
begin
end;

procedure TControl.DropTyped;
begin
  if not HoldsTyped then
    Exit;
  UndoEdit;
  FTypedTextKeeper(tyDrop);
end;

procedure TControl.DropAllTyped;
begin
  if csDestroying in ComponentState then
    Exit;
  DropTyped;
  { a grid's editor goes with its cell }
  for var I := ChildCount - 1 downto 0 do
    if I < ChildCount then
      Children[I].DropAllTyped;
end;

function BeginGiveUp(AWindow: TWinControl): Boolean;
begin
  var Holder: TControl := nil;
  if Assigned(AWindow) then
    Holder := AWindow.TypedHolder;
  Result := Assigned(Holder);
  if not Result then
    Exit;
  if not Assigned(GGivenUp) then
    GGivenUp := TList.Create;
  { nil there when it is freed meanwhile }
  GGivenUp.Add(Holder);
  try
    Holder.BeforeGiveUp;
  except
    { a record that cannot be edited has nothing to cancel either: what was typed is refused when it is to be written }
  end;
end;

procedure EndGiveUp(ABegun: Boolean);
begin
  if ABegun then
    GGivenUp.Delete(GGivenUp.Count - 1);
end;

function TControl.TabPastEnd(ABackwards: Boolean): Boolean; begin Result := False; end;
procedure TControl.StyleTextChanged; begin end;
function TControl.EditsWithKey(AKey: Word; AShift: TShiftState): Boolean; begin Result := False; end;
procedure TControl.ContextPopup(X, Y: Single; var AHandled: Boolean); begin end;
function TControl.CursorAt(X, Y: Single): TCursor; begin Result := FCursor; end;
function TControl.CursorHandleAt(X, Y: Single): HCURSOR; begin Result := CursorHandle(CursorAt(X, Y)); end;
procedure TControl.Invalidate; begin Changed; end;

procedure TControl.MouseButtonDown(AButton: TMouseButton; X, Y: Single; AShift: TShiftState);
begin
  if AButton = mbLeft then
    MouseDown(X, Y, AShift);
end;

procedure TControl.MouseButtonUp(AButton: TMouseButton; X, Y: Single; AShift: TShiftState);
begin
  if AButton = mbLeft then
    MouseUp(X, Y, AShift);
end;

function CursorHandle(ACursor: TCursor): HCURSOR;
begin
  var Id: PWideChar := case ACursor of
    crArrow: IDC_ARROW; crCross: IDC_CROSS; crIBeam: IDC_IBEAM; crSizeNESW: IDC_SIZENESW;
    crSizeNS, crVSplit: IDC_SIZENS; crSizeNWSE: IDC_SIZENWSE; crSizeWE, crHSplit: IDC_SIZEWE;
    crUpArrow: IDC_UPARROW; crHourGlass: IDC_WAIT; crNo, crNoDrop: IDC_NO; crAppStart: IDC_APPSTARTING;
    crHelp: IDC_HELP; crHandPoint: IDC_HAND; crSizeAll, crDrag: IDC_SIZEALL;
    else nil;
  Result := if Id = nil then 0 else LoadCursorW(0, Id);
end;
procedure TControl.FocusChanged(AFocused: Boolean); begin end;
procedure TControl.Tick; begin end;

function TControl.AutomationKind: TAutomationKind; begin Result := akCustom; end;
function TControl.OwnBackground(out AColor: TStyleColor): Boolean;
begin
  AColor := Default(TStyleColor);
  Result := False;
end;

function TControl.FontForChildren: TPersistent;
begin
  Result := if Assigned(FParent) then FParent.FontForChildren else nil;
end;

function TControl.FormFontForChildren: TPersistent;
begin
  Result := if Assigned(FParent) then FParent.FormFontForChildren else nil;
end;

function TControl.KeepsOwnFont: Boolean;
begin
  Result := False;
end;

function TControl.ColorForChildren: System.UITypes.TColor;
begin
  var Background := ComputedStyle.Background;
  if Background.A > 0 then
    { $RRGGBB to the VCL's $00BBGGRR }
    Exit(System.UITypes.TColor(((Background.Rgb and $FF) shl 16) or (Background.Rgb and $FF00) or
      ((Background.Rgb shr 16) and $FF)));
  Result := if Assigned(FParent) then FParent.ColorForChildren else TColorRec.SysNone;
end;

{ a control without a font of its own lets its parent's through }
procedure TControl.ParentFontChanged;
begin
  TellChildrenFont;
end;

procedure TControl.ParentColorChanged;
begin
  TellChildrenColor;
end;

{ from the last: a child may leave while it is told }
procedure TControl.TellChildrenFont;
begin
  if not Assigned(FChildren) then
    Exit;
  for var I := FChildren.Count - 1 downto 0 do
    if I < FChildren.Count then
      TControl(FChildren[I]).ParentFontChanged;
end;

procedure TControl.TellChildrenColor;
begin
  if not Assigned(FChildren) then
    Exit;
  for var I := FChildren.Count - 1 downto 0 do
    if I < FChildren.Count then
      TControl(FChildren[I]).ParentColorChanged;
end;

function TControl.HintShown: Boolean; begin Result := Assigned(FParent) and FParent.HintShown; end;
function TControl.AutomationName: string; begin Result := ''; end;
function TControl.AutomationValue(out AValue: string): Boolean; begin AValue := ''; Result := False; end;
function TControl.AutomationReadOnly: Boolean; begin Result := True; end;
procedure TControl.SetAutomationValue(const AValue: string); begin end;
function TControl.AutomationCanInvoke: Boolean; begin Result := False; end;
procedure TControl.AutomationInvoke; begin end;

{ ---- CSS ---- }

procedure TControl.SetStyleClass(const AValue: string);
begin
  FStyleClass := AValue;
  StylesChanged;
  StyleTextChanged;
  Changed;
end;

{ its form file is being read }
function BeingRead(AControl: TControl): Boolean;
begin
  Result := (csLoading in AControl.ComponentState) or (Assigned(FormFileSets) and FormFileSets(AControl));
end;

procedure TControl.SetStyle(const AValue: string);
begin
  FStyle := AValue;
  { the later one holds }
  FSetAfterStyle := [];
  FStyleFromFile := BeingRead(Self);
  StylesChanged;
  StyleTextChanged;
  Changed;
end;

function TControl.StyleStates: TStyleStates;
var
  W: TWinControl;
begin
  Result := [];
  W := WindowControl;
  if Assigned(W) and (W.FHover = Self) then Include(Result, ssHover);
  if Focused then Include(Result, ssFocus);
  if not Enabled then Include(Result, ssDisabled);
end;

{ The element as a selector sees it: its class chain down to Control, its
  name, its classes, its state, its own declarations. }
function StyleNodeOf(AControl: TControl): TStyleNode;
var
  C: TClass;
  N: string;
begin
  Result := Default(TStyleNode);
  C := AControl.ClassType;
  while Assigned(C) do
  begin
    N := string(C.ClassName);
    if (Length(N) > 1) and (N[1] = 'T') then Delete(N, 1, 1);
    SetLength(Result.Types, Length(Result.Types) + 1);
    Result.Types[High(Result.Types)] := N;
    if C = TControl then Break;
    C := C.ClassParent;
  end;
  Result.Id := AControl.Name;
  Result.Classes := AControl.FStyleClass.Split([' '], TStringSplitOptions.ExcludeEmpty);
  Result.States := AControl.StyleStates;
  Result.InlineStyle := AControl.FStyle;
  Result.InlineLeftOut := AControl.FSetAfterStyle;
end;

function TControl.BlendTransition(var AStyle: TStyle; ANow: QWord): Boolean;
begin
  { no motion wanted: the end at once }
  var Elapsed := if ReduceMotion then 1E9 else (ANow - FTransitionStart) / 1000;
  var ColorProgress := if FTransitionTo.TransitionColor > 0 then Elapsed / FTransitionTo.TransitionColor else 1.0;
  var BackgroundProgress := if FTransitionTo.TransitionBackground > 0 then Elapsed / FTransitionTo.TransitionBackground else 1.0;
  var BorderProgress := if FTransitionTo.TransitionBorder > 0 then Elapsed / FTransitionTo.TransitionBorder else 1.0;
  AStyle.Color := MixColor(FTransitionFrom.Color, FTransitionTo.Color, ColorProgress);
  AStyle.Background := MixColor(FTransitionFrom.Background, FTransitionTo.Background, BackgroundProgress);
  AStyle.BorderColor := MixColor(FTransitionFrom.BorderColor, FTransitionTo.BorderColor, BorderProgress);
  Result := (ColorProgress < 1) or (BackgroundProgress < 1) or (BorderProgress < 1);
end;

function SameColor(const A, B: TStyleColor): Boolean;
begin
  Result := (A.Rgb = B.Rgb) and (Abs(A.A - B.A) < 0.001);
end;

{ The cascade's style; for the element itself (no part) with its transitions:
  when the cascade gives new colors they are blended in from what was shown,
  over the transition's time, a frame at a time. The first style is shown at
  once. }
function TControl.ComputedStyle(const APart: string): TStyle;
begin
  Result := CascadedStyle(APart);
  if APart <> '' then
    Exit;
  var Own: TStyleColor;
  if OwnBackground(Own) then
    Result.Background := Own;
  if (Result.TransitionColor <= 0) and (Result.TransitionBackground <= 0) and (Result.TransitionBorder <= 0) then
  begin
    FTransitionKnown := False;
    Exit;
  end;
  var Now := StyleClock();
  if not FTransitionKnown then
  begin
    FTransitionKnown := True;
    FTransitionFrom := Result;
    FTransitionTo := Result;
    FTransitionStart := Now;
    Exit;
  end;
  if not SameColor(Result.Color, FTransitionTo.Color) or not SameColor(Result.Background, FTransitionTo.Background) or
    not SameColor(Result.BorderColor, FTransitionTo.BorderColor) then
  begin
    { from what is shown now (perhaps mid-way) toward the new colors }
    var Shown := FTransitionTo;
    BlendTransition(Shown, Now);
    FTransitionFrom := Shown;
    FTransitionTo := Result;
    FTransitionStart := Now;
  end;
  if BlendTransition(Result, Now) then
    { the next frame }
    Changed;
end;

function TControl.AuthoredStyle(const APart: string; AStates: TStyleStates; out AAuthored: TStyleProps): TStyle;
begin
  var OverChosen: TStyleProps;
  Result := AuthoredStyle(APart, AStates, AAuthored, OverChosen);
end;

function TControl.MouseTarget: TControl;
begin
  var Window := WindowControl;
  Result := if Assigned(Window) then Window.FInputTarget else nil;
end;

function TControl.OwnStyleHasBackground: Boolean;
begin
  var Unused: TStyleColor;
  Result := OwnStyleHasBackground(Unused);
end;

function TControl.OwnStyleHasBackground(out AColor: TStyleColor): Boolean;
begin
  AColor := Default(TStyleColor);
  if FStyle = '' then
    Exit(False);
  var Authored, OverChosen: TStyleProps;
  AColor := AuthoredStyle('', [], Authored, OverChosen).Background;
  Result := (spBackground in OverChosen) and (AColor.A > 0);
end;

procedure TControl.ColorSetByProgram(AProp: TStyleProp; AIsSet: Boolean);
begin
  var Later := AIsSet and not (csDesigning in ComponentState) and not (FStyleFromFile and BeingRead(Self));
  if Later = (AProp in FSetAfterStyle) then
    Exit;
  if Later then
    Include(FSetAfterStyle, AProp)
  else
    Exclude(FSetAfterStyle, AProp);
  if FStyle <> '' then
  begin
    StylesChanged;
    StyleTextChanged;
    Changed;
  end;
end;

function TControl.AuthoredStyle(const APart: string; AStates: TStyleStates; out AAuthored, AOverChosen: TStyleProps): TStyle;
var
  Chain: array of TStyleNode;
  C: TControl;
  I, N: Integer;
begin
  { root (the form) first }
  N := 0;
  C := Self;
  while Assigned(C) do begin Inc(N); C := C.FParent; end;
  SetLength(Chain, N);
  C := Self;
  for I := N - 1 downto 0 do
  begin
    Chain[I] := StyleNodeOf(C);
    C := C.FParent;
  end;
  Chain[N - 1].States := AStates;
  C := Self;
  while Assigned(C.FParent) do C := C.FParent;
  Result := Vcl.Styles.ComputeAuthoredStyle(Chain, APart, C.ClassType, AAuthored, AOverChosen);
end;

function TControl.CascadedStyle(const APart: string): TStyle;
var
  Chain: array of TStyleNode;
  C: TControl;
  States: TStyleStates;
  Gen, I, N: Integer;
begin
  States := StyleStates;
  Gen := StyleGeneration;
  for I := 0 to High(FStyleCache) do
    if (FStyleCache[I].Gen = Gen) and (FStyleCache[I].States = States) and (FStyleCache[I].Part = APart) then
      Exit(FStyleCache[I].Style);
  { root (the form) first }
  N := 0;
  C := Self;
  while Assigned(C) do begin Inc(N); C := C.FParent; end;
  SetLength(Chain, N);
  C := Self;
  for I := N - 1 downto 0 do
  begin
    Chain[I] := StyleNodeOf(C);
    C := C.FParent;
  end;
  C := Self;
  while Assigned(C.FParent) do C := C.FParent;
  Result := Vcl.Styles.ComputeStyle(Chain, APart, C.ClassType);
  { a small cache: drop what an older generation left }
  N := 0;
  for I := 0 to High(FStyleCache) do
    if FStyleCache[I].Gen = Gen then
    begin
      FStyleCache[N] := FStyleCache[I];
      Inc(N);
    end;
  SetLength(FStyleCache, N + 1);
  FStyleCache[N].Gen := Gen;
  FStyleCache[N].States := States;
  FStyleCache[N].Part := APart;
  FStyleCache[N].Style := Result;
end;

procedure TControl.AutomationValueChanged;
begin
  if Assigned(FAutomationProvider) and Assigned(AutomationNotify) then
    AutomationNotify(Self, anValue);
end;

{ TWinControl }

constructor TWinControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  UILock;
  try
    if GWinControls = nil then
      GWinControls := TList.Create;
    GWinControls.Add(Self);
  finally
    UIUnlock;
  end;
  FDpi := 96;
  FZoom := 1;
  FCanvas := TCanvas.Create;
end;

destructor TWinControl.Destroy;
begin
  UILock;
  try
    if Assigned(GWinControls) then
      GWinControls.Remove(Self);
  finally
    UIUnlock;
  end;
  { the overlays outlive the window: no longer drawn here }
  if Assigned(FOverlays) then
  begin
    UILock;
    try
      for var Index := 0 to FOverlays.Count - 1 do
        TControl(FOverlays[Index]).FParent := nil;
      FreeAndNil(FOverlays);
    finally
      UIUnlock;
    end;
  end;
  DiscardTarget;
  FCanvas.Free;
  inherited Destroy;
end;

procedure TWinControl.AddOverlay(AControl: TControl; AHitTest: Boolean);
begin
  UILock;
  try
    if Assigned(AControl.FParent) and (AControl.FParent <> Self) then
      AControl.SetParent(nil);
    if not Assigned(FOverlays) then
      FOverlays := TList.Create;
    FOverlays.Remove(AControl);
    { the last added on top; its parent is this window (its coordinates, its repaints), not as a child }
    FOverlays.Add(AControl);
    AControl.FParent := Self;
    AControl.FOverlayHitTest := AHitTest;
  finally
    UIUnlock;
  end;
  RequestPaint;
  AControl.UpdateShown;
end;

procedure TWinControl.RemoveOverlay(AControl: TControl);
begin
  UILock;
  try
    if not IsOverlay(AControl) then
      Exit;
    FOverlays.Remove(AControl);
    AControl.FParent := nil;
    if FHover = AControl then
      FHover := nil;
    if FCapture = AControl then
      FCapture := nil;
  finally
    UIUnlock;
  end;
  RequestPaint;
  AControl.UpdateShown;
end;

function TWinControl.DialogKey(AKey: Word): Boolean;
begin
  Result := False;
end;

function TWinControl.UnusedKey(AKey: Word): Boolean;
begin
  Result := False;
end;

function TWinControl.UnusedKeyFrom(AFrom: TControl; AKey: Word): Boolean;
begin
  Result := False;
  var Around := AFrom;
  while Assigned(Around) and not Result do
  begin
    var Next := Around.FParent;
    Result := (Around is TWinControl) and TWinControl(Around).UnusedKey(AKey);
    Around := Next;
  end;
end;

function TWinControl.DialogKeyFrom(AFrom: TControl; AKey: Word): Boolean;
begin
  { only the innermost window AFrom is in (a dialog shown inside this one: the dialog, not this window's other
    buttons) - VCL sends CM_DIALOGKEY to the control's own form }
  Result := False;
  var Around := AFrom;
  while Assigned(Around) and not (Around is TWinControl) do
    Around := Around.FParent;
  if Assigned(Around) then
    Result := TWinControl(Around).DialogKey(AKey);
end;

function TWinControl.KeyTakenAround(AKey: Word): Boolean;
begin
  Result := False;
  if not Assigned(FFocused) then
    Exit;
  var From := FFocused;
  var Around := From.FParent;
  while Assigned(Around) and not Result do
  begin
    var Next := Around.FParent;
    Result := Around.TakesChildKey(From, AKey, ShiftState);
    Around := Next;
  end;
end;

{ ---- the keys ----

  In this order: the shortcuts (Application, before the message is dispatched); Tab, and Enter and Esc the focused control
  does not want itself - what it is in (a grid whose cell it edits), KeyEntry, the default and the cancel button; the
  forms with KeyPreview; the control; and what the control left (KeyEntry's arrows, an Enter it gives back, Esc for a
  modal form). A key is used once: what took it takes the character Windows makes of it too }

function TWinControl.KeyReceiver: TControl;

  function FormIn(AControl: TControl): TControl;
  begin
    if AControl.IsKeyForm then
      Exit(AControl);
    Result := nil;
    for var I := 0 to AControl.ChildCount - 1 do
      if AControl.Children[I].OwnVisible then
      begin
        Result := FormIn(AControl.Children[I]);
        if Assigned(Result) then
          Exit;
      end;
  end;

begin
  Result := FFocused;
  var Scope := TabScope;
  if Assigned(Result) and (Result <> Self) and ((Scope = Self) or Scope.HoldsControl(Result)) then
    Exit;
  if Scope <> Self then
    Exit(FormIn(Scope));
  Result := KeyForm;
  if Assigned(Result) and not Result.IsKeyForm then
    Result := FFocused;
end;

function TWinControl.KeyForm: TControl;
begin
  Result := Self;
end;

function TWinControl.KeyPreviewed(AReceiver: TControl; AStage: TKeyStage; var AKey: Word; AShift: TShiftState): Boolean;
begin
  { the form itself, without a focused control: it gets the key once, as the receiver }
  if AReceiver <> FFocused then
    Exit(True);
  var Forms: TArray<TControl> := [];
  var Around := AReceiver;
  repeat
    if (Around <> AReceiver) and Around.IsKeyForm then
      Forms := [Around] + Forms;
    { a dialog shown in this window and an MDI child are windows of their own in this, as for Tab }
    if (Around = FModalScope) or Around.KeepsTab then
      Break;
    Around := Around.FParent;
  until not Assigned(Around);
  for var Form in Forms do
  begin
    Form.FormKey(AStage, AKey, AShift, True);
    if (AKey = 0) or (FFocused <> AReceiver) then
      Exit(False);
  end;
  Result := True;
end;

procedure TWinControl.KeyDownCame(AKey: Word; AData: LPARAM);
begin
  if InputTracing then
    InputTrace('key ' + IntToStr(AKey) + ' at ' + ClassName + '(' + Name + ') focused ' +
      (if Assigned(FFocused) then FFocused.ClassName + '(' + FFocused.Name + ')' else 'none'));
  { set before anything is done with the key: a button's OnClick may show a dialog, whose loop takes the character out of
    the queue; and what takes the key may free this window, so nothing here is touched after it }
  FTakenKey := 0;
  FTakenData := AData;
  FEscapeWaits := False;
  FEnterAsked := False;
  Exclude(FKeysSeen, Byte(AKey));
  var Pressed := AKey;
  var Receiver := KeyReceiver;
  var FocusBefore := FFocused;
  var Wants := if Assigned(FFocused) then FFocused.WantKeys else [];
  var WantedEscape := (AKey = VK_ESCAPE) and (wkEscape in Wants);

  if (AKey = VK_TAB) and not (wkTab in Wants) then
  begin
    { Ctrl+Tab is nobody's Tab: a program may have a use for it }
    if (GetKeyState(VK_CONTROL) < 0) and Assigned(Receiver) and not KeyPreviewed(Receiver, ksDown, AKey, ShiftState) then
      Exit;
    FTakenKey := VK_TAB;
    var Backwards := GetKeyState(VK_SHIFT) < 0;
    if not Assigned(FFocused) or FFocused.LeaveByKey then
      FocusNext(Backwards);
    Exit;
  end;

  if ((AKey = VK_RETURN) and not (wkEnter in Wants)) or ((AKey = VK_ESCAPE) and not (wkEscape in Wants)) then
  begin
    FTakenKey := AKey;
    if KeyTakenAround(AKey) or DialogKeyFrom(if Assigned(Receiver) then Receiver else if Assigned(FModalScope) then FModalScope
      else Self, AKey) then
      Exit;
    FTakenKey := 0;
  end;
  if not Assigned(Receiver) then
    Exit;

  Include(FKeysSeen, Byte(AKey));
  var GoesOn := KeyPreviewed(Receiver, ksDown, AKey, ShiftState);
  if GoesOn and (AKey = VK_RETURN) and (wkEnter in Wants) and (GetKeyState(VK_MENU) >= 0) and
    not Receiver.EnterIsForOpenList and not Receiver.GivesKeyBack(AKey) then
  begin
    { a memo, a code editor and a grid use Enter as it goes down, where Delphi's wait for its character: a form that goes
      to the next field by OnKeyPress is asked now, or the memo had a line more and the grid was a row further }
    var Character: Word := if GetKeyState(VK_CONTROL) < 0 then 10 else 13;
    FEnterAsked := True;
    GoesOn := KeyPreviewed(Receiver, ksPress, Character, []);
    if not GoesOn then
      FTakenKey := VK_RETURN;
  end;
  if GoesOn then
  begin
    { a control that handles the key sets it to 0 }
    { the key belongs to the control that had the focus when it came: a handler that moves the focus on (Enter to
      the next field) or frees the control (an editor closing itself) ends it there - the next control got the same
      key, or nil was called }
    KeyNotUsed := 0;
    if Receiver.IsKeyForm then
      Receiver.FormKey(ksDown, AKey, ShiftState, False)
    else if Receiver.KeyMessage(WM_KEYDOWN, AKey, AData) then
      AKey := KeyNotUsed
    else
    begin
      if Assigned(Receiver.FOnKeyDown) then
        Receiver.FOnKeyDown(Receiver, AKey, ShiftState);
      if (AKey <> 0) and (FFocused = FocusBefore) then
        Receiver.KeyDown(AKey, ShiftState);
    end;
    if (AKey <> 0) and (FFocused = FocusBefore) then
    begin
      var GivenBack := (AKey = VK_RETURN) or (AKey = VK_ESCAPE);
      GivenBack := GivenBack and Assigned(FFocused) and Receiver.GivesKeyBack(AKey);
      { neither the program nor the control used it }
      if GivenBack or (((AKey = VK_UP) or (AKey = VK_DOWN)) and (ShiftState = []) and Assigned(FFocused) and
        Receiver.ArrowsLeave) then
      begin
        if GivenBack then
          FTakenKey := AKey;
        if UnusedKeyFrom(Receiver, AKey) then
          Exit;
        FTakenKey := 0;
      end;
      FEscapeWaits := (AKey = VK_ESCAPE) and (GivenBack or not WantedEscape);
    end;
    { it closed something of the control's (a list): not the form with it }
    if WantedEscape and (FFocused = FocusBefore) and not (wkEscape in Receiver.WantKeys) then
    begin
      FTakenKey := VK_ESCAPE;
      FEscapeWaits := False;
    end;
  end;
  { a key that moved the focus is not the next field's too }
  if FFocused <> FocusBefore then
    FTakenKey := Pressed;
end;

procedure TWinControl.CharacterCame(ACharacter: Word; AData: LPARAM);
begin
  if (FTakenKey <> 0) and (AData = FTakenData) and (((FTakenKey = VK_RETURN) and ((ACharacter = 13) or (ACharacter = 10))) or
    ((FTakenKey = VK_ESCAPE) and (ACharacter = 27)) or ((FTakenKey = VK_TAB) and (ACharacter = 9))) then
    Exit;
  var Receiver := KeyReceiver;
  if not Assigned(Receiver) then
    Exit;
  var FocusBefore := FFocused;
  var Escape := FEscapeWaits and (ACharacter = 27);
  var Asked := FEnterAsked and (AData = FTakenData) and ((ACharacter = 13) or (ACharacter = 10));
  if Asked or KeyPreviewed(Receiver, ksPress, ACharacter, []) then
  begin
    if Receiver.IsKeyForm then
      Receiver.FormKey(ksPress, ACharacter, [], False)
    { a control that takes raw key messages (an SC one) gets every character, the control ones too: its
      KeyPress takes Backspace as #8 (the inspector's value, a search box, a memo) }
    else if not Receiver.KeyMessage(WM_CHAR, ACharacter, AData) and (ACharacter >= 32) then
    begin
      var Pressed := Char(ACharacter);
      if Assigned(Receiver.FOnKeyPress) then
        Receiver.FOnKeyPress(Receiver, Pressed);
      if (Pressed <> #0) and (FFocused = Receiver) then
        Receiver.KeyChar(WideChar(Pressed));
    end;
  end;
  if not Escape then
    Exit;
  FEscapeWaits := False;
  if (ACharacter <> 27) or (FFocused <> FocusBefore) then
    Exit;
  var Form := Receiver;
  while Assigned(Form) and not Form.IsKeyForm do
    Form := Form.FParent;
  if Assigned(Form) then
    Form.UnusedEscape;
end;

procedure TWinControl.KeyUpCame(AKey: Word; AData: LPARAM);
begin
  var Receiver := KeyReceiver;
  if not Assigned(Receiver) then
    Exit;
  { an Enter that pressed a button or went to the next field is over: let go, it is not a second one for a form that
    moves on by it }
  var Seen := not (AKey in [VK_RETURN, VK_ESCAPE, VK_TAB]) or (Byte(AKey) in FKeysSeen);
  Exclude(FKeysSeen, Byte(AKey));
  if Seen and not KeyPreviewed(Receiver, ksUp, AKey, ShiftState) then
    Exit;
  if Receiver.IsKeyForm then
  begin
    if Seen then
      Receiver.FormKey(ksUp, AKey, ShiftState, False);
    Exit;
  end;
  if Receiver.KeyMessage(WM_KEYUP, AKey, AData) then
    Exit;
  if Assigned(Receiver.FOnKeyUp) then
    Receiver.FOnKeyUp(Receiver, AKey, ShiftState);
  if (AKey <> 0) and (FFocused = Receiver) then
    Receiver.KeyUp(AKey, ShiftState);
end;

function TWinControl.SystemKeyCame(AMsg: Cardinal; AKey: Word; AData: LPARAM): Boolean;
begin
  Result := False;
  if AMsg = WM_SYSKEYDOWN then
    FTakenKey := 0;
  var Receiver := KeyReceiver;
  if not Assigned(Receiver) then
    Exit;
  var Shift := ShiftState;
  if AData and (1 shl 29) <> 0 then
    Include(Shift, ssAlt);
  var Stage := if AMsg = WM_SYSKEYDOWN then ksDown else ksUp;
  var Pressed := AKey;
  if not KeyPreviewed(Receiver, Stage, AKey, Shift) then
    Result := True
  else if Receiver.IsKeyForm then
  begin
    Receiver.FormKey(Stage, AKey, Shift, False);
    Result := AKey = 0;
  end
  else
    { only a control that takes raw key messages sees it; else the window's default (menus, Alt+F4) }
    Result := Receiver.KeyMessage(AMsg, AKey, AData);
  if Result and (Stage = ksDown) then
  begin
    FTakenKey := Pressed;
    FTakenData := AData;
  end;
end;

function TWinControl.SystemCharacterTaken(AData: LPARAM): Boolean;
begin
  Result := (FTakenKey <> 0) and (AData = FTakenData) and (AData and (1 shl 29) <> 0);
end;

function TWinControl.OwnsWindow: Boolean;
begin
  Result := (FHandle <> 0) or not Assigned(FParent);
end;

function TWinControl.IsOverlay(AControl: TControl): Boolean;
begin
  Result := Assigned(FOverlays) and (FOverlays.IndexOf(AControl) >= 0);
end;

function TWinControl.OverlayCount: Integer;
begin
  Result := if Assigned(FOverlays) then FOverlays.Count else 0;
end;

function TWinControl.OverlayItem(AIndex: Integer): TControl;
begin
  Result := TControl(FOverlays[AIndex]);
end;

function TWinControl.OverlayAt(X, Y: Single): TControl;
begin
  Result := nil;
  if not Assigned(FOverlays) then
    Exit;
  for var Index := FOverlays.Count - 1 downto 0 do
  begin
    var Overlay := TControl(FOverlays[Index]);
    if Overlay.FVisible and Overlay.FOverlayHitTest and (X >= Overlay.FLeft) and (Y >= Overlay.FTop) and
      (X < Overlay.FLeft + Overlay.FWidth) and (Y < Overlay.FTop + Overlay.FHeight) then
      Exit(Overlay.ControlAt(X - Overlay.FLeft, Y - Overlay.FTop));
  end;
end;

function TWinControl.OverlayPressedOutside(X, Y: Single): Boolean;
begin
  Result := False;
  if not Assigned(FOverlays) then
    Exit;
  for var Index := FOverlays.Count - 1 downto 0 do
  begin
    var Overlay := TControl(FOverlays[Index]);
    if not Overlay.FVisible or not Overlay.FOverlayHitTest then
      Continue;
    { on the top one that takes the mouse: not outside }
    if (X >= Overlay.FLeft) and (Y >= Overlay.FTop) and (X < Overlay.FLeft + Overlay.FWidth) and
      (Y < Overlay.FTop + Overlay.FHeight) then
      Exit;
    if Overlay.OverlayOutsidePress then
      Exit(True);
  end;
end;

function TWinControl.DesignSurfaceOf(C: TControl): TWinControl;
begin
  Result := nil;
  while Assigned(C) and (C <> Self) do
  begin
    if (C is TWinControl) and not TWinControl(C).OwnsWindow and Assigned(TWinControl(C).FDesigner) then
      Exit(TWinControl(C));
    C := C.FParent;
  end;
end;

function TWinControl.DesignSurfaceMessage(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM;
  var AResult: LRESULT): Boolean;

  { the mouse's place in this window's units: from the message, or (no place in it) the cursor's }
  procedure MousePlace(AFromMessage: Boolean; out X, Y: Single);
  begin
    var Point: TPoint;
    if AFromMessage then
    begin
      Point.X := SmallInt(LoWord(ALParam));
      Point.Y := SmallInt(HiWord(ALParam));
    end
    else
    begin
      GetCursorPos(Point);
      ScreenToClient(FHandle, Point);
    end;
    X := Point.X / Scale;
    Y := Point.Y / Scale;
  end;

  { the surface under X, Y - not under an overlay (a menu over it gets the mouse) }
  function SurfaceAt(X, Y: Single): TWinControl;
  begin
    Result := nil;
    if Assigned(OverlayAt(X, Y)) then
      Exit;
    Result := DesignSurfaceOf(ControlAt(X, Y));
  end;

  { X, Y as the surface's own window would have them: pixels from its corner }
  function SurfaceParam(ASurface: TWinControl; X, Y: Single): LPARAM;
  begin
    var OX, OY: Single;
    ASurface.WindowOrigin(OX, OY);
    var S := Scale;
    Result := LPARAM(Cardinal(Word(SmallInt(Round((X - OX) * S)))) or (Cardinal(Word(SmallInt(Round((Y - OY) * S)))) shl 16));
  end;

var
  X, Y: Single;
  Surface: TWinControl;
begin
  Result := False;
  case AMsg of
    WM_MOUSEMOVE, WM_LBUTTONDOWN, WM_LBUTTONUP, WM_LBUTTONDBLCLK, WM_RBUTTONDOWN, WM_RBUTTONUP, WM_MBUTTONDOWN,
    WM_MBUTTONUP:
      begin
        MousePlace(True, X, Y);
        { a press outside an overlay that closes then (a drop-down over the design) only closes it: the surface
          under it does not get it (as the window's own press handling does for any other control) }
        if ((AMsg = WM_LBUTTONDOWN) or (AMsg = WM_RBUTTONDOWN) or (AMsg = WM_MBUTTONDOWN)) and not Assigned(FCapture) and
          OverlayPressedOutside(X, Y) then
        begin
          AResult := 0;
          Exit(True);
        end;
        Surface := if Assigned(FCapture) then DesignSurfaceOf(FCapture) else SurfaceAt(X, Y);
        if not Assigned(Surface) then
          Exit;
        Result := Surface.FDesigner.IsDesignMsg(Surface, AMsg, AWParam, SurfaceParam(Surface, X, Y));
        if not Result then
          Exit;
        case AMsg of
          WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN:
            begin
              { the drag goes on outside it; the keys go to it now }
              FCapture := Surface;
              SetCapture(FHandle);
              FFocused := Surface;
            end;
          WM_LBUTTONUP, WM_RBUTTONUP, WM_MBUTTONUP:
            if AWParam and (MK_LBUTTON or MK_RBUTTON or MK_MBUTTON) = 0 then
            begin
              FCapture := nil;
              ReleaseCapture;
            end;
        end;
      end;
    WM_SETCURSOR:
      if LoWord(ALParam) = HTCLIENT then
      begin
        MousePlace(False, X, Y);
        Surface := if Assigned(FCapture) then DesignSurfaceOf(FCapture) else SurfaceAt(X, Y);
        if Assigned(Surface) and Surface.FDesigner.IsDesignMsg(Surface, AMsg, AWParam, ALParam) then
        begin
          AResult := 1;
          Result := True;
        end;
      end;
    WM_MOUSEWHEEL:
      begin
        MousePlace(False, X, Y);
        Surface := SurfaceAt(X, Y);
        Result := Assigned(Surface) and Surface.FDesigner.IsDesignMsg(Surface, AMsg, AWParam, ALParam);
      end;
    WM_KEYDOWN, WM_SYSKEYDOWN, WM_KEYUP, WM_CHAR:
      begin
        Surface := DesignSurfaceOf(FFocused);
        Result := Assigned(Surface) and Surface.FDesigner.IsDesignMsg(Surface, AMsg, AWParam, ALParam);
      end;
  end;
end;

function TWinControl.Scale: Single;
begin
  { inside another window: drawn at its scale, magnified by its own zoom }
  if not OwnsWindow then
    Exit(FParent.WindowControl.Scale * FZoom);
  Result := FDpi / 96 * FZoom;
end;

procedure TWinControl.SetZoom(AValue: Single);
begin
  if AValue < 0.05 then
    AValue := 0.05
  else if AValue > 4 then
    AValue := 4;
  if AValue = FZoom then
    Exit;
  FZoom := AValue;
  DiscardTarget;
  BoundsChanged(False, True);
  RequestPaint;
end;

const
  { between the frames of a window nobody sees, in ms }
  UnseenInterval = 250;
  { so many paints of such a window, one soon after the other, come at once; only an animation asks for more }
  UnseenBurst = 30;

var
  GDisplayOff: Boolean;

procedure DisplayChanged(AIsOn: Boolean);
begin
  if GDisplayOff <> AIsOn then
    Exit;
  GDisplayOff := not AIsOn;
  if not AIsOn or not Assigned(GWinControls) then
    Exit;
  for var I := 0 to GWinControls.Count - 1 do
  begin
    var Window := TWinControl(GWinControls[I]);
    if Window.OwnsWindow and (Window.FHandle <> 0) then
    begin
      Window.FOccluded := False;
      Window.RequestPaint;
    end;
  end;
end;

function TWinControl.IsUnseen: Boolean;
begin
  if not OwnsWindow then
    Exit(Assigned(FParent) and FParent.WindowControl.IsUnseen);
  Result := GDisplayOff or FOccluded or ((FHandle <> 0) and IsIconic(GetAncestor(FHandle, GA_ROOT)));
end;

function TWinControl.PaintWaits: Boolean;
begin
  if FRendering then
    Exit(True);
  if not IsUnseen then
    Exit(False);
  { an animation with a timer of its own asks as often as the timer ticks }
  var Asked := GetTickCount64;
  if Asked - FUnseenAskedAt > UnseenInterval then
    FUnseenPaints := 0;
  FUnseenAskedAt := Asked;
  Inc(FUnseenPaints);
  Result := FUnseenPaints > UnseenBurst;
end;

procedure TWinControl.DeferPaint;
begin
  if FPaintDeferred then
    Exit;
  FPaintDeferred := True;
  SetTimer(FHandle, DeferredPaintTimer, if IsUnseen then UnseenInterval else 1, nil);
end;

procedure TWinControl.RequestPaint;
begin
  { inside another window: that one paints it }
  if not OwnsWindow then
  begin
    FParent.Changed;
    Exit;
  end;
  UILock;
  try
    if FPaintPosted or (FHandle = 0) then
      Exit;
    { Asked for by the paint itself (a control that animates asks for its next frame as it draws this one; a
      parent that places its children while it paints): on a timer, not posted. A posted message comes before
      input and before every timer, so such a control kept the queue from ever being empty - no key, no click,
      no timer, and Application.ProcessMessages did not return. The timer is the lowest of them: the rest is
      served first, and the frames come as fast as the display shows them.
      With the display off Windows shows none, but keeps each one waiting for 30 ms and more: longer than the timer
      takes. It was due again whenever the queue was looked at: ProcessMessages did not return, and the other timers
      came half as often. So the frames nobody sees go another way (RenderUnseen) and come slowly. }
    if (GetWindowThreadProcessId(FHandle, nil) = GetCurrentThreadId) and PaintWaits then
    begin
      DeferPaint;
      Exit;
    end;
    FPaintPosted := True;
  finally
    UIUnlock;
  end;
  PostMessageW(FHandle, WM_UI_PAINT, 0, 0);
end;

destructor TDesigner.Destroy;
begin
  if Assigned(FLink) then
    FLink.FDesigner := nil;
  inherited Destroy;
end;

function TDesigner.Link(ALinkClass: TDesignerLinkClass): TDesignerLink;
begin
  if FLink = nil then
  begin
    FLink := ALinkClass.Create;
    FLink.FDesigner := Self;
    FLinkHeld := FLink;
  end;
  Result := FLink;
end;

function TDesigner.GetRoot: TComponent;
begin
  Result := FSurface;
end;

function TDesigner.NumberedName(const ABase: string): string;
begin
  var Root := GetRoot;
  var Number := 1;
  while Assigned(Root) and (Root.FindComponent(ABase + IntToStr(Number)) <> nil) do
    Inc(Number);
  Result := ABase + IntToStr(Number);
end;

function TDesigner.UniqueName(const ABaseName: string): string;
begin
  { the T of a class name goes; Table is a name of its own }
  var Base := ABaseName;
  if (Length(Base) > 1) and (Base[1] = 'T') and (CharInSet(Base[2], ['A'..'Z']) or (GetClass(Base) <> nil)) then
    Delete(Base, 1, 1);
  Result := NumberedName(Base);
end;

procedure TDesigner.Modified;
begin
end;

function TDesigner.IsInheritedComponent(AComponent: TComponent): Boolean;
begin
  Result := False;
end;

function TDesigner.Dragging: Boolean;
begin
  Result := False;
end;

procedure TDesigner.PaintBlank(AControl: TControl; ACanvas: TCanvas);
begin
end;

procedure TDesigner.PaintBackground(AControl: TControl; ACanvas: TCanvas);
begin
end;

procedure TDesigner.PaintOverlay(AForm: TWinControl; ACanvas: TCanvas);
begin
end;

procedure TWinControl.SetDesigner(AValue: TDesigner);
begin
  if Assigned(AValue) then
    AValue.FSurface := Self;
  FDesigner := AValue;
  FCapture := nil;
  FHover := nil;
  RequestPaint;
end;

procedure TWinControl.DiscardTarget;
begin
  FHiddenFrame := nil;
  { after the GPU's device was lost (EndDraw: D2DERR_RECREATE_TARGET) a display driver can fail while the old
    target is released (seen: nvwgf2umx.dll, an access violation) - the dead target is let go unreleased then, a
    new one is made at the next paint, the program goes on }
  try
    if Assigned(FCanvas) then
      FCanvas.Detach;
  except
  end;
  try
    FTarget := nil;
  except
    Pointer(FTarget) := nil;
  end;
end;

function TWinControl.MakeHiddenFrame: HRESULT;
begin
  var Wanted, Made: D2D_SIZE_U;
  FTarget.GetPixelSize(Wanted);
  if FHiddenFrame <> nil then
  begin
    FHiddenFrame.GetPixelSize(Made);
    if (Made.width >= Wanted.width) and (Made.height >= Wanted.height) then
      Exit(S_OK);
    FHiddenFrame := nil;
  end;
  { with room, so that a window being sized does not need another one at every step }
  Wanted.width := (Wanted.width div 512 + 1) * 512;
  Wanted.height := (Wanted.height div 512 + 1) * 512;
  var DpiX, DpiY: Single;
  FTarget.GetDpi(DpiX, DpiY);
  var Extent: D2D_SIZE_F;
  Extent.width := Wanted.width * 96 / DpiX;
  Extent.height := Wanted.height * 96 / DpiY;
  var PixelFormat := Default(D2D1_PIXEL_FORMAT);
  PixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  PixelFormat.alphaMode := D2D1_ALPHA_MODE_IGNORE;
  Result := FTarget.CreateCompatibleRenderTarget(@Extent, @Wanted, @PixelFormat,
    D2D1_COMPATIBLE_RENDER_TARGET_OPTIONS_GDI_COMPATIBLE, FHiddenFrame);
end;

function TWinControl.TryToShow: Boolean;
begin
  Result := False;
  if FRendering then
    Exit;
  KillTimer(FHandle, HiddenFrameTimer);
  { with the display off nothing is seen; when it comes on, all is painted }
  if GDisplayOff or not FOccluded or (FHiddenFrame = nil) or (FTarget = nil) then
    Exit;
  FShownTriedAt := GetTickCount64;
  var Frame: ID2D1Bitmap;
  if Failed(FHiddenFrame.GetBitmap(Frame)) then
    Exit;
  FTarget.BeginDraw;
  FTarget.DrawBitmap(Frame, nil);
  var Code := FTarget.EndDraw(nil, nil);
  if Code = D2DERR_RECREATE_TARGET then
  begin
    DiscardTarget;
    FOccluded := False;
    RequestPaint;
    Exit;
  end;
  Result := FTarget.CheckWindowState = D2D1_WINDOW_STATE_NONE;
  if Result then
  begin
    FOccluded := False;
    FHiddenFrame := nil;
  end
  else
    SetTimer(FHandle, HiddenFrameTimer, 2 * UnseenInterval, nil);
end;

{ What waited for a layout inside this window, laid out now. One can move another (a form that grows with its content):
  until nothing moves, four times at most. }
procedure TWinControl.SettleLayouts;

  function Inside(AControl: TControl): Boolean;
  begin
    while Assigned(AControl) and (AControl <> Self) do
      AControl := AControl.FParent;
    Result := Assigned(AControl);
  end;

begin
  if FSettling or FRendering or not Assigned(GLayoutFollowers) or (GLayoutFollowers.Count = 0) then
    Exit;
  FSettling := True;
  try
    for var Pass := 1 to 4 do
    begin
      var Moved := False;
      { a layout may run code of the program (OnResize) that makes or frees one }
      for var Index := GLayoutFollowers.Count - 1 downto 0 do
        if Index < GLayoutFollowers.Count then
        begin
          var Follower := TControl(GLayoutFollowers[Index]);
          if Inside(Follower) and Follower.SettleLayout then
            Moved := True;
        end;
      if not Moved then
        Break;
    end;
  finally
    FSettling := False;
  end;
  if FPaintSkipped then
  begin
    FPaintSkipped := False;
    RequestPaint;
  end;
end;

procedure TWinControl.Render;
begin
  RenderInto(nil, 0, 0, 0);
end;

procedure TWinControl.PaintControlTo(AControl: TControl; ADC: HDC; X, Y: Integer);
begin
  if FRendering then
    raise EInvalidOperation.Create('PaintControlTo while the window is painted');
  RenderInto(AControl, ADC, X, Y);
end;

function TWinControl.PaintGroundTo(AControl: TControl; ADC: HDC; const ABounds: TRect): Boolean;

  { outermost first }
  procedure PaintIn(ACanvas: TCanvas; AAncestor: TControl; ALeft, ATop: Single);
  begin
    if AAncestor <> Self then
      PaintIn(ACanvas, AAncestor.Parent, ALeft, ATop);
    var Left, Top: Single;
    AAncestor.WindowOrigin(Left, Top);
    ACanvas.SetOrigin(Left - ALeft, Top - ATop);
    ACanvas.PushClip(0, 0, AAncestor.FWidth, AAncestor.FHeight);
    try
      AAncestor.Paint(ACanvas);
    finally
      ACanvas.SetOrigin(Left - ALeft, Top - ATop);
      ACanvas.PopClip;
    end;
  end;

begin
  Result := False;
  if (FTarget = nil) or (AControl = nil) or (AControl = Self) or ABounds.IsEmpty then
    Exit;
  var Extent := Default(D2D_SIZE_F);
  Extent.width := ABounds.Width;
  Extent.height := ABounds.Height;
  var Pixels := Default(D2D_SIZE_U);
  Pixels.width := ABounds.Width;
  Pixels.height := ABounds.Height;
  var PixelFormat := Default(D2D1_PIXEL_FORMAT);
  PixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  PixelFormat.alphaMode := D2D1_ALPHA_MODE_IGNORE;
  var Target: ID2D1BitmapRenderTarget := nil;
  if Failed(FTarget.CreateCompatibleRenderTarget(@Extent, @Pixels, @PixelFormat,
    D2D1_COMPATIBLE_RENDER_TARGET_OPTIONS_GDI_COMPATIBLE, Target)) then
    Exit;
  var Interop := Target as ID2D1GdiInteropRenderTarget;
  var Left, Top: Single;
  AControl.WindowOrigin(Left, Top);
  { a canvas of its own: the window's may be in the middle of its frame }
  var GroundCanvas := TCanvas.Create;
  var WasRendering := FRendering;
  UILock;
  try
    FRendering := True;
    GroundCanvas.Attach(Target);
    Target.BeginDraw;
    try
      PaintIn(GroundCanvas, AControl.Parent, Left + ABounds.Left, Top + ABounds.Top);
      var TargetDC: HDC := 0;
      if Succeeded(Interop.GetDC(D2D1_DC_INITIALIZE_MODE_COPY, TargetDC)) then
      begin
        Result := BitBlt(ADC, ABounds.Left, ABounds.Top, ABounds.Width, ABounds.Height, TargetDC, 0, 0, SRCCOPY);
        Interop.ReleaseDC(nil);
      end;
    finally
      Target.EndDraw(nil, nil);
    end;
  finally
    FRendering := WasRendering;
    UIUnlock;
    GroundCanvas.Free;
  end;
end;

function TWinControl.PaintedTarget: ID2D1RenderTarget;
begin
  if FRendering or not FFramePainted then
    Exit(nil);
  { the last frame of a window nobody sees is there }
  if FHiddenFrame <> nil then
    Exit(FHiddenFrame);
  Result := FTarget;
end;

function TWinControl.PaintsOn(const ATarget: ID2D1RenderTarget): Boolean;
begin
  Result := (Pointer(ATarget) = Pointer(FTarget)) or
    (Assigned(ATarget) and (Pointer(ATarget) = Pointer(ID2D1RenderTarget(FHiddenFrame))));
end;

{ the window onto its screen; with AOnly, that control onto ADC instead }
procedure TWinControl.RenderInto(AOnly: TControl; ADC: HDC; AX, AY: Integer);

  { C, or what is painted for it, may have drawn since FrameTouched was set to False }
  procedure TellDrawn(C: TControl; X, Y: Single);
  begin
    if FrameKept and FrameTouched then
      FrameDrawn(FCanvas.PlacingTarget, X, Y, C.FWidth, C.FHeight);
  end;

  procedure PaintTree(C: TControl; X, Y: Single; ADesigner: TDesigner);
  var
    I: Integer;
    K: TControl;
  begin
    { a form designed inside this window (no window of its own): its designer for its controls }
    var Surface := (C is TWinControl) and (C <> Self) and not TWinControl(C).OwnsWindow and
      Assigned(TWinControl(C).FDesigner);
    if Surface then
      ADesigner := TWinControl(C).FDesigner;
    { a windowless window zoomed (the designer's Ctrl+wheel): its subtree drawn magnified about its corner -
      a transform under the canvas's origins, so its controls (SC's too, on the shared frame) follow }
    var Zoom := ContentZoom(C);
    var Before: D2D_MATRIX_3X2_F;
    if Zoom <> 1 then
    begin
      FCanvas.PlacingTarget.GetTransform(Before);
      var Magnify: D2D_MATRIX_3X2_F;
      Magnify._11 := Zoom;
      Magnify._12 := 0;
      Magnify._21 := 0;
      Magnify._22 := Zoom;
      Magnify._31 := X * (1 - Zoom);
      Magnify._32 := Y * (1 - Zoom);
      { Magnify first, then what was there }
      var Combined: D2D_MATRIX_3X2_F;
      Combined._11 := Magnify._11 * Before._11 + Magnify._12 * Before._21;
      Combined._12 := Magnify._11 * Before._12 + Magnify._12 * Before._22;
      Combined._21 := Magnify._21 * Before._11 + Magnify._22 * Before._21;
      Combined._22 := Magnify._21 * Before._12 + Magnify._22 * Before._22;
      Combined._31 := Magnify._31 * Before._11 + Magnify._32 * Before._21 + Before._31;
      Combined._32 := Magnify._31 * Before._12 + Magnify._32 * Before._22 + Before._32;
      FCanvas.PlacingTarget.SetTransform(Combined);
    end;
    FCanvas.SetOrigin(X, Y);
    FCanvas.PushClip(0, 0, C.FWidth, C.FHeight);
    try
      FrameTouched := False;
      C.Paint(FCanvas);
      if Assigned(ADesigner) and C.AcceptsControls then
        ADesigner.PaintBackground(C, FCanvas);
      if Assigned(ADesigner) and C.PaintsNothing then
        ADesigner.PaintBlank(C, FCanvas);
      TellDrawn(C, X, Y);
      var Seen: TRectF;
      var Clipped := Assigned(C.FContentScroll) and C.FContentScroll.ClipsTo(C, Seen);
      for I := 0 to C.FChildren.Count - 1 do
      begin
        K := TControl(C.FChildren[I]);
        { scrolled content does not reach over what stays put, a form's menu bar }
        if Clipped and not C.FContentScroll.StaysPut(C, K) then
        begin
          if K.FVisible and (K.FLeft < Seen.Right) and (K.FTop < Seen.Bottom) and (K.FLeft + K.FWidth > Seen.Left) and
            (K.FTop + K.FHeight > Seen.Top) then
          begin
            FCanvas.SetOrigin(X, Y);
            FCanvas.PushClip(Seen.Left, Seen.Top, Seen.Width, Seen.Height);
            try
              PaintTree(K, X + K.FLeft, Y + K.FTop, ADesigner);
            finally
              FCanvas.SetOrigin(X, Y);
              FCanvas.PopClip;
            end;
          end;
          Continue;
        end;
        { one wholly outside its parent is clipped away to nothing (a long list in a scroll box: most of it) -
          it and what is in it are not walked }
        if K.FVisible and (K.FLeft < C.FWidth) and (K.FTop < C.FHeight) and (K.FLeft + K.FWidth > 0) and
          (K.FTop + K.FHeight > 0) then
          PaintTree(K, X + K.FLeft, Y + K.FTop, ADesigner);
      end;
      if C.FChildren.Count > 0 then
      begin
        FCanvas.SetOrigin(X, Y);
        FrameTouched := False;
        C.PaintOver(FCanvas);
        TellDrawn(C, X, Y);
      end;
      { its selection, handles and guides over it }
      if Surface then
      begin
        FCanvas.SetOrigin(X, Y);
        FrameTouched := False;
        ADesigner.PaintOverlay(TWinControl(C), FCanvas);
        TellDrawn(C, X, Y);
      end;
    finally
      FCanvas.SetOrigin(X, Y);
      FCanvas.PopClip;
      if Zoom <> 1 then
        FCanvas.PlacingTarget.SetTransform(Before);
    end;
  end;

  { AOnly into a bitmap that begins as what ADC has there, and the bitmap back. A target compatible with the window's:
    the bitmaps the controls keep are good for both }
  procedure PaintOnly;

    procedure Succeed(ACode: HRESULT);
    begin
      if Failed(ACode) then
        raise EInvalidOperation.CreateFmt('%s: painted elsewhere: %.8x', [AOnly.Name, Cardinal(ACode)]);
    end;

  begin
    var PixelWidth := Round(AOnly.FWidth);
    var PixelHeight := Round(AOnly.FHeight);
    if (PixelWidth <= 0) or (PixelHeight <= 0) then
      Exit;
    var Extent := Default(D2D_SIZE_F);
    Extent.width := PixelWidth;
    Extent.height := PixelHeight;
    var Pixels := Default(D2D_SIZE_U);
    Pixels.width := PixelWidth;
    Pixels.height := PixelHeight;
    var PixelFormat := Default(D2D1_PIXEL_FORMAT);
    PixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
    PixelFormat.alphaMode := D2D1_ALPHA_MODE_IGNORE;
    var Target: ID2D1BitmapRenderTarget := nil;
    Succeed(FTarget.CreateCompatibleRenderTarget(@Extent, @Pixels, @PixelFormat,
      D2D1_COMPATIBLE_RENDER_TARGET_OPTIONS_GDI_COMPATIBLE, Target));
    var Interop := Target as ID2D1GdiInteropRenderTarget;
    var TargetDC: HDC := 0;
    UILock;
    try
      FRendering := True;
      FCanvas.Attach(Target);
      Target.BeginDraw;
      try
        Succeed(Interop.GetDC(D2D1_DC_INITIALIZE_MODE_COPY, TargetDC));
        BitBlt(TargetDC, 0, 0, PixelWidth, PixelHeight, ADC, AX, AY, SRCCOPY);
        Interop.ReleaseDC(nil);
        var Walk := BeginFrameWalk(Target);
        try
          PaintTree(AOnly, 0, 0, nil);
        finally
          EndFrameWalk(Walk);
        end;
        Succeed(Interop.GetDC(D2D1_DC_INITIALIZE_MODE_COPY, TargetDC));
        BitBlt(ADC, AX, AY, PixelWidth, PixelHeight, TargetDC, 0, 0, SRCCOPY);
        Interop.ReleaseDC(nil);
      finally
        Target.EndDraw(nil, nil);
        FCanvas.SetOrigin(0, 0);
        FCanvas.Attach(FTarget);
        FRendering := False;
      end;
    finally
      UIUnlock;
    end;
  end;

  { the window's controls and what floats over them, onto ATarget }
  procedure PaintAll(const ATarget: ID2D1RenderTarget);
  begin
    var Walk := BeginFrameWalk(ATarget);
    try
      PaintTree(Self, 0, 0, FDesigner);
      if Assigned(FOverlays) then
        for var Index := 0 to FOverlays.Count - 1 do
        begin
          var Overlay := TControl(FOverlays[Index]);
          if not Overlay.FVisible then
            Continue;
          { a dialog or a drop-down floats: a soft shadow on its right and below it only (layers of a faint fill
            moved right and down by the shadow's size, wider and fainter outwards, none reaching past its left or
            top edge). A hint draws its own. }
          if Overlay.FOverlayHitTest and Overlay.OverlayShadow then
          begin
            FCanvas.SetOrigin(0, 0);
            { it reaches past the control }
            if FrameKept then
              ForgetFrame;
            for var Layer := OverlayShadowSize downto 1 do
              FCanvas.FillRect(Overlay.FLeft + OverlayShadowSize - Layer, Overlay.FTop + OverlayShadowSize - Layer,
                Overlay.FWidth + 2 * Layer - OverlayShadowSize, Overlay.FHeight + 2 * Layer - OverlayShadowSize,
                StyleColorOf(0, 0.028), Layer + 2);
          end;
          PaintTree(Overlay, Overlay.FLeft, Overlay.FTop, nil);
        end;
      if Assigned(FDesigner) then
      begin
        FCanvas.SetOrigin(0, 0);
        FDesigner.PaintOverlay(Self, FCanvas);
      end;
    finally
      EndFrameWalk(Walk);
    end;
  end;

  { a frame nobody sees: into a bitmap, and from there onto the window by GDI. Windows throws away what a window's
    Direct2D target presents then, after a wait; what GDI draws PrintWindow finds - it sends WM_PAINT with a device
    context of its own }
  function RenderUnseen: HRESULT;
  begin
    Result := MakeHiddenFrame;
    if Failed(Result) then
      Exit;
    var Target := FHiddenFrame;
    var Interop := Target as ID2D1GdiInteropRenderTarget;
    { left attached: what is made for a target is made again after each Attach }
    if Pointer(FCanvas.Target) <> Pointer(ID2D1RenderTarget(Target)) then
      FCanvas.Attach(Target);
    Target.BeginDraw;
    try
      PaintAll(Target);
      var FrameDC: HDC := 0;
      if Succeeded(Interop.GetDC(D2D1_DC_INITIALIZE_MODE_COPY, FrameDC)) then
      begin
        var Pixels: D2D_SIZE_U;
        FTarget.GetPixelSize(Pixels);
        { WM_PAINT's own shows only what was invalid }
        var WindowDC := GetDC(FHandle);
        BitBlt(WindowDC, 0, 0, Pixels.width, Pixels.height, FrameDC, 0, 0, SRCCOPY);
        ReleaseDC(FHandle, WindowDC);
        if FPaintDC <> 0 then
          BitBlt(FPaintDC, 0, 0, Pixels.width, Pixels.height, FrameDC, 0, 0, SRCCOPY);
        Interop.ReleaseDC(nil);
      end;
    finally
      FCanvas.SetOrigin(0, 0);
      FRendering := False;
      Result := Target.EndDraw(nil, nil);
    end;
  end;

var
  Props: D2D1_RENDER_TARGET_PROPERTIES;
  HProps: D2D1_HWND_RENDER_TARGET_PROPERTIES;
  R: TRect;
  Size: D2D_SIZE_U;
  HR: HRESULT;
begin
  { the size changed while the layouts settle (a form that follows its content): the paint comes after that }
  if FSettling then
  begin
    FPaintSkipped := True;
    Exit;
  end;
  { before anything is drawn: what this moves is in this paint, another one is not asked for }
  if AOnly = nil then
  begin
    var Posted := FPaintPosted;
    FPaintPosted := True;
    SettleLayouts;
    FPaintPosted := Posted;
  end
  else
    SettleLayouts;
  FPaintSkipped := False;
  GetClientRect(FHandle, R);
  { a target made for another window (the handle was made again): drawing there would leave this one blank }
  if (FTarget <> nil) and (FTarget.GetHwnd <> FHandle) then
    DiscardTarget;
  if FTarget = nil then
  begin
    FillChar(Props, SizeOf(Props), 0);
    Props.dpiX := FDpi * FZoom;
    Props.dpiY := FDpi * FZoom;
    HProps.hwnd := FHandle;
    HProps.pixelSize.width := R.Right - R.Left;
    HProps.pixelSize.height := R.Bottom - R.Top;
    HProps.presentOptions := D2D1_PRESENT_OPTIONS_NONE;
    FFramePainted := False;
    HR := D2DFactory.CreateHwndRenderTarget(Props, HProps, FTarget);
    if Failed(HR) then
    begin
      { nothing is drawn - say why where a debugger sees it (lumidbg's output events) }
      OutputDebugStringW(PWideChar(UnicodeString(Format('Vcl.Base.Controls: CreateHwndRenderTarget failed %.8x (%s %dx%d dpi %g)',
        [Cardinal(HR), ClassName, HProps.pixelSize.width, HProps.pixelSize.height, Props.dpiX]))));
      Exit;
    end;
    FCanvas.Attach(FTarget);
  end
  else
  begin
    Size.width := R.Right - R.Left;
    Size.height := R.Bottom - R.Top;
    FTarget.Resize(Size);
  end;
  if Assigned(AOnly) then
  begin
    PaintOnly;
    Exit;
  end;
  UILock;
  try
    FPaintPosted := False;
    { this paint is the one that was waited for (and a window made again lost its timer) }
    if FPaintDeferred then
    begin
      FPaintDeferred := False;
      KillTimer(FHandle, DeferredPaintTimer);
    end;
    FRendering := True;
    if IsUnseen then
      HR := RenderUnseen
    else
    begin
      if Pointer(FCanvas.Target) <> Pointer(ID2D1RenderTarget(FTarget)) then
        FCanvas.Attach(FTarget);
      FTarget.BeginDraw;
      try
        PaintAll(FTarget);
      finally
        FRendering := False;
        HR := FTarget.EndDraw(nil, nil);
      end;
      { asked after each frame: it tells of the last one }
      FOccluded := FTarget.CheckWindowState <> D2D1_WINDOW_STATE_NONE;
      if not FOccluded then
        FHiddenFrame := nil;
      { Windows threw that frame away: the same one at once, the other way. On the timer of an unseen window it came
        250 ms later, and a picture taken before (PrintWindow, a thumbnail) had the bare window. }
      if FOccluded then
      begin
        FRendering := True;
        HR := RenderUnseen;
      end;
    end;
    FFramePainted := Succeeded(HR);
  finally
    UIUnlock;
  end;
  if Failed(HR) then
    OutputDebugStringW(PWideChar(UnicodeString(Format('Vcl.Base.Controls: EndDraw failed %.8x (%s)', [Cardinal(HR), ClassName]))));
  if HR = D2DERR_RECREATE_TARGET then
    DiscardTarget
  else
  { is it seen again? Windows does not say; it waits, so not at every frame }
  if FOccluded and not GDisplayOff and (FHiddenFrame <> nil) then
    if GetTickCount64 - FShownTriedAt >= 2 * UnseenInterval then
      TryToShow
    else
      SetTimer(FHandle, HiddenFrameTimer, 2 * UnseenInterval, nil);
end;

function MouseKeysToShiftState(AKeys: Word): TShiftState;
begin
  Result := [];
  if AKeys and MK_SHIFT <> 0 then Include(Result, ssShift);
  if AKeys and MK_CONTROL <> 0 then Include(Result, ssCtrl);
  if AKeys and MK_LBUTTON <> 0 then Include(Result, ssLeft);
  if AKeys and MK_RBUTTON <> 0 then Include(Result, ssRight);
  if AKeys and MK_MBUTTON <> 0 then Include(Result, ssMiddle);
  { the message does not say it }
  if GetKeyState(VK_MENU) < 0 then Include(Result, ssAlt);
end;

{ the keyboard's state, for a key message (a mouse message says its own: MouseKeysToShiftState). Not the mouse's buttons,
  as in VCL: with one held down "Shift = []" is false in a handler, and an arrow did not go to the next field }
function TWinControl.ShiftState: TShiftState;
begin
  Result := [];
  if GetKeyState(VK_SHIFT) < 0 then Include(Result, ssShift);
  if GetKeyState(VK_CONTROL) < 0 then Include(Result, ssCtrl);
  if GetKeyState(VK_MENU) < 0 then Include(Result, ssAlt);
end;

procedure TWinControl.CollectTabStops(AControl: TControl; AList: TList);
var
  I, J: Integer;
  C: TControl;
  Sorted: TList;
begin
  Sorted := TList.Create;
  try
    for I := 0 to AControl.FChildren.Count - 1 do
    begin
      C := TControl(AControl.FChildren[I]);
      { what keeps the Tab to itself is not part of the round outside it (an MDI child, seen from the main form) }
      if C.KeepsTab then
        Continue;
      J := 0;
      while (J < Sorted.Count) and (TControl(Sorted[J]).FTabOrder <= C.FTabOrder) do
        Inc(J);
      Sorted.Insert(J, C);
    end;
    for I := 0 to Sorted.Count - 1 do
    begin
      C := TControl(Sorted[I]);
      if C.FTabStop and C.CanFocus then
        AList.Add(C);
      CollectTabStops(C, AList);
    end;
  finally
    Sorted.Free;
  end;
end;

procedure TWinControl.ForgetEntered(AControl, AOutside: TControl);
begin
  if FKeyTold = AControl then
    FKeyTold := nil;
  if FLeaving = AControl then
    FLeaving := nil;
  var Around := FEntered;
  while Assigned(Around) and (Around <> AControl) do
    Around := Around.FParent;
  if not Assigned(Around) then
    Exit;
  { those around it stay entered until the focus goes on }
  FEntered := AOutside;
  while FEntered is TWinControl do
    FEntered := FEntered.FParent;
end;

function TWinControl.TypedHolder: TControl;
begin
  Result := FFocused;
  while Assigned(Result) and not Result.HoldsTyped do
    Result := Result.FParent;
end;

{ Tells the controls between where the focus was and FFocused, as Delphi does: the ones left from the inside out, then
  the ones entered from the outside in - the focused control last. A form is not told. Every step looks at FFocused
  again: a handler that moves the focus (an OnExit that takes it back) has told its own way already.
  An exception in an exit (a value that is not accepted) leaves the focus where it was. }
procedure TWinControl.TellFocusMoved;

  { given up, and the focus is about to go }
  function KeptBack: Integer;
  begin
    if Assigned(GGivenUp) and Assigned(FKeyTold) then
      for var I := GGivenUp.Count - 1 downto 0 do
      begin
        var Holder := TControl(GGivenUp[I]);
        if Assigned(Holder) and Holder.HoldsControl(FKeyTold) and not Holder.HoldsControl(FFocused) then
          Exit(I);
      end;
    Result := -1;
  end;

begin
  var Place := KeptBack;
  if Place >= 0 then
    TControl(GGivenUp[Place]).KeepBackTyped(True);
  { a move inside another's handler keeps the first one's }
  var Outermost := FLeaving = nil;
  if Outermost then
    FLeaving := FKeyTold;
  try
    TellFocusSteps;
  finally
    if Outermost then
      FLeaving := nil;
    if (Place >= 0) and Assigned(GGivenUp[Place]) then
      TControl(GGivenUp[Place]).KeepBackTyped(False);
  end;
end;

procedure TWinControl.TellFocusSteps;

  function Holds(AOuter, AInner: TControl): Boolean;
  begin
    while Assigned(AInner) and (AInner <> AOuter) do
      AInner := AInner.FParent;
    Result := Assigned(AInner);
  end;

begin
  while True do
  begin
    if Assigned(FEntered) and not Holds(FEntered, FFocused) then
    begin
      var Leaving := FEntered;
      var Target := FFocused;
      var TargetTook := Assigned(Target) and Target.CanFocus;
      FEntered := Leaving.FParent;
      while FEntered is TWinControl do
        FEntered := FEntered.FParent;
      try
        if Leaving = FKeyTold then
        begin
          FKeyTold := nil;
          Leaving.FocusMoved(False);
        end
        else
          Leaving.EnteredMoved(False);
      except
        { nil when it was freed meanwhile }
        if (FFocused = Target) and Assigned(FLeaving) and (FLeaving <> Target) then
        begin
          FFocused := FLeaving;
          TellFocusSteps;
        end;
        raise;
      end;
      { hidden or disabled by the handler: no control takes the focus }
      if TargetTook and (FFocused = Target) and not Target.CanFocus then
        FFocused := nil;
      Continue;
    end;
    { the outermost one not told yet }
    var Next: TControl := nil;
    var Around := FFocused;
    while Assigned(Around) and (Around <> FEntered) do
    begin
      if not (Around is TWinControl) then
        Next := Around;
      Around := Around.FParent;
    end;
    if not Assigned(Next) then
      Break;
    { the container that had the keys stays entered }
    if Assigned(FKeyTold) then
    begin
      var Container := FKeyTold;
      FKeyTold := nil;
      Container.KeyFocusChanged(False);
      Continue;
    end;
    FEntered := Next;
    if Next = FFocused then
    begin
      FKeyTold := Next;
      Next.FocusMoved(True);
    end
    else
      Next.EnteredMoved(True);
  end;
  { between a container and a control inside it: entered already }
  if FKeyTold = FFocused then
    Exit;
  var Lost := FKeyTold;
  FKeyTold := FFocused;
  if Assigned(Lost) then
    Lost.KeyFocusChanged(False);
  if Assigned(FKeyTold) and (FKeyTold = FFocused) then
    FKeyTold.KeyFocusChanged(True);
end;

procedure TWinControl.ClearFocus;
begin
  var Old := FFocused;
  if not Assigned(Old) then
    Exit;
  FFocused := nil;
  TellFocusMoved;
  Changed;
end;

function TWinControl.LeaveFocusByKey: Boolean;
begin
  Result := True;
  var Around := FFocused;
  while Assigned(Around) and (Around <> Self) and Result do
  begin
    var Outer := Around.FParent;
    Result := Around.LeaveByKey;
    Around := Outer;
  end;
end;

function TWinControl.TabScope: TControl;
begin
  { inside a dialog shown in this window; else inside what keeps the Tab around the focused control (an MDI
    child); else the whole window }
  Result := FModalScope;
  var Holder := FFocused;
  while Assigned(Holder) and (Holder <> Self) and not Holder.KeepsTab do
    Holder := Holder.FParent;
  { a popup opened from the dialog lies over it }
  if Assigned(Holder) and (Holder <> Self) and (not Assigned(Result) or
    (Assigned(FOverlays) and (FOverlays.IndexOf(Holder) > FOverlays.IndexOf(Result)))) then
    Result := Holder;
  if not Assigned(Result) then
    Result := Self;
end;

procedure TWinControl.KeepEntryStops(AList: TList);

  { a control made of others: the one inside takes the keys }
  function HoldsAStop(AControl: TControl): Boolean;
  begin
    Result := False;
    for var I := 0 to AList.Count - 1 do
      if (AList[I] <> Pointer(AControl)) and AControl.HoldsControl(TControl(AList[I])) then
        Exit(True);
  end;

begin
  var Kept := TList.Create;
  try
    for var I := 0 to AList.Count - 1 do
    begin
      var Stop := TControl(AList[I]);
      if (Stop = FFocused) or (Stop.TakesEntry and not HoldsAStop(Stop) and
        not (Assigned(FFocused) and FFocused.SharesStop(Stop))) then
        Kept.Add(Stop);
    end;
    AList.Assign(Kept);
  finally
    Kept.Free;
  end;
end;

procedure TWinControl.FocusNext(ABackwards: Boolean);
begin
  MoveFocus(ABackwards, False);
end;

function TWinControl.FocusNextEntry(ABackwards: Boolean): Boolean;
begin
  Result := MoveFocus(ABackwards, True);
end;

function TWinControl.IsAtTabEnd(ABackwards: Boolean): Boolean;
begin
  var Stops := autofree TList.Create;
  CollectTabStops(TabScope, Stops);
  if Stops.Count = 0 then
    Exit(True);
  Result := Assigned(FFocused) and (Stops.IndexOf(FFocused) = (if ABackwards then 0 else Stops.Count - 1));
end;

function TWinControl.FocusEntryBeside(ADown: Boolean): Boolean;
var
  FromLeft, FromTop, StopLeft, StopTop: Single;
begin
  Result := False;
  if not Assigned(FFocused) then
    Exit;
  var Stops := TList.Create;
  try
    CollectTabStops(TabScope, Stops);
    KeepEntryStops(Stops);
    FFocused.WindowOrigin(FromLeft, FromTop);
    var FromMiddle := FromTop + FFocused.Height / 2;
    var Best: TControl := nil;
    var BestGap := 0.0;
    var BestShared := 0.0;
    for var I := 0 to Stops.Count - 1 do
    begin
      var Stop := TControl(Stops[I]);
      if Stop = FFocused then
        Continue;
      Stop.WindowOrigin(StopLeft, StopTop);
      var Shared := Min(FromLeft + FFocused.Width, StopLeft + Stop.Width) - Max(FromLeft, StopLeft);
      var Gap := if ADown then StopTop - FromMiddle else FromMiddle - (StopTop + Stop.Height);
      if (Shared <= 0) or (Gap <= 0) then
        Continue;
      if not Assigned(Best) or (Gap < BestGap - 1) or ((Gap < BestGap + 1) and (Shared > BestShared)) then
      begin
        Best := Stop;
        BestGap := Gap;
        BestShared := Shared;
      end;
    end;
    Result := Assigned(Best);
    if Result then
      Best.SetFocus;
  finally
    Stops.Free;
  end;
end;

function TWinControl.MoveFocus(ABackwards, AEntry: Boolean): Boolean;
var
  L: TList;
  I: Integer;
begin
  Result := False;
  L := TList.Create;
  try
    var Scope := TabScope;
    CollectTabStops(Scope, L);
    if AEntry then
      KeepEntryStops(L);
    if L.Count = 0 then
      Exit;
    var Cells: ITabCells;
    var From := FFocused;
    I := L.IndexOf(From);
    { from the innermost out: a container without a next stop leaves it to the one around it }
    var Inside: TControl := nil;
    var Around := From;
    while Assigned(Around) do
    begin
      if Supports(Around, ITabCells, Cells) and Cells.HasTabCells then
      begin
        Inside := Around;
        if Cells.MoveTab(From, L, ABackwards) then
          Exit(True);
      end;
      Around := Around.FParent;
    end;
    for var Tried := 1 to L.Count do
    begin
      var AtEnd := if ABackwards then I <= 0 else I >= L.Count - 1;
      if AEntry and AtEnd then
        Exit;
      if (Tried = 1) and Assigned(From) and AtEnd and Scope.TabPastEnd(ABackwards) then
        Exit;
      if ABackwards then
      begin
        if I <= 0 then I := L.Count - 1 else Dec(I);
      end
      else if (I < 0) or (I >= L.Count - 1) then
        I := 0
      else
        Inc(I);
      { past the container it leaves }
      if not Assigned(Inside) or not Inside.HoldsControl(TControl(L[I])) then
        Break;
    end;
    var Target := TControl(L[I]);
    Around := Target;
    while Assigned(Around) do
    begin
      if Supports(Around, ITabCells, Cells) and Cells.HasTabCells and Cells.MoveTab(nil, L, ABackwards) then
        Exit(True);
      Around := Around.FParent;
    end;
    Target.SetFocus;
    Result := True;
  finally
    L.Free;
  end;
end;

{ LUMI_INPUT_TRACE=<file>: every mouse press and release a window gets, and where it goes, appended to the file
  (a click that does nothing on one machine and works on another: what the window saw) }
var
  GInputTrace: string = '';
  GInputTraceRead: Boolean = False;

procedure InputTrace(const ALine: string);
begin
  if not GInputTraceRead then
  begin
    GInputTrace := GetEnvironmentVariable('LUMI_INPUT_TRACE');
    GInputTraceRead := True;
  end;
  if GInputTrace = '' then
    Exit;
  { never in the way of the input it records: a failure to write ends the trace }
  try
    var Stream: TFileStream;
    if FileExists(GInputTrace) then
    begin
      Stream := TFileStream.Create(GInputTrace, fmOpenWrite or fmShareDenyNone);
      Stream.Seek(0, soEnd);
    end
    else
      Stream := TFileStream.Create(GInputTrace, fmCreate);
    try
      var Bytes := TEncoding.UTF8.GetBytes(FormatDateTime('hh:nn:ss.zzz', Now) + ' ' + ALine + sLineBreak);
      if Length(Bytes) > 0 then
        Stream.WriteBuffer(Bytes[0], Length(Bytes));
    finally
      Stream.Free;
    end;
  except
    GInputTrace := '';
  end;
end;

threadvar
  GKeyRepeated: Boolean;

function KeyIsRepeated: Boolean;
begin
  Result := GKeyRepeated;
end;

function InputTracing: Boolean;
begin
  if not GInputTraceRead then
    InputTrace('trace on');
  Result := GInputTrace <> '';
end;

function IsUserPress(const AMsg: MSG): Boolean;
const
  { of a key message's lParam: the key was down before this message }
  WasDown = LPARAM(1) shl 30;
begin
  Result := case AMsg.message of
    { with an input method the key is down as VK_PROCESSKEY }
    WM_KEYDOWN, WM_SYSKEYDOWN, WM_CHAR: AMsg.lParam and WasDown = 0;
    WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN, WM_XBUTTONDOWN,
    WM_LBUTTONDBLCLK, WM_RBUTTONDBLCLK, WM_MBUTTONDBLCLK, WM_XBUTTONDBLCLK,
    WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_NCMBUTTONDOWN, WM_NCXBUTTONDOWN,
    WM_NCLBUTTONDBLCLK, WM_NCRBUTTONDBLCLK, WM_NCMBUTTONDBLCLK, WM_NCXBUTTONDBLCLK,
    WM_MOUSEWHEEL, WM_MOUSEHWHEEL, WM_POINTERDOWN, WM_NCPOINTERDOWN: True;
    else False;
end;

function TWinControl.WndProc(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AHandled: Boolean): LRESULT;

  function MouseX: Single;
  begin
    Result := SmallInt(LoWord(ALParam)) / Scale;
  end;

  function MouseY: Single;
  begin
    Result := SmallInt(HiWord(ALParam)) / Scale;
  end;

  { what the message says, not the state now: one that waited in the queue, or that a program sent }
  function MouseShift: TShiftState;
  begin
    Result := MouseKeysToShiftState(LoWord(AWParam));
  end;

  function Target(X, Y: Single; out LX, LY: Single): TControl;
  var
    OX, OY: Single;
  begin
    if Assigned(FCapture) then
      Result := FCapture
    else
    begin
      Result := OverlayAt(X, Y);
      if not Assigned(Result) then
        Result := ControlAt(X, Y);
    end;
    Result.WindowOrigin(OX, OY);
    LX := X - OX;
    LY := Y - OY;
  end;

  { leaving may free it (a popup that closes) }
  procedure MouseLeft(AControl: TControl);
  begin
    AControl.HoldForEvent;
    try
      AControl.MouseLeave;
      if not AControl.FFreedInEvent then
        AControl.Changed;   { :hover }
      if not AControl.FFreedInEvent and Assigned(AControl.FOnMouseLeave) then
        AControl.FOnMouseLeave(AControl);
    finally
      AControl.EventDone;
    end;
  end;

  procedure KeyCame;
  begin
    { the control the key goes to; there is none in a window without the focus }
    var Receiver := KeyReceiver;
    if Assigned(Receiver) then
      Receiver.HoldForEvent;
    try
      case AMsg of
        WM_KEYDOWN: KeyDownCame(Word(AWParam), ALParam);
        WM_KEYUP: KeyUpCame(Word(AWParam), ALParam);
        WM_CHAR: CharacterCame(Word(AWParam), ALParam);
        else AHandled := SystemKeyCame(AMsg, Word(AWParam), ALParam);
      end;
    finally
      if Assigned(Receiver) then
        Receiver.EventDone;
    end;
  end;

var
  C: TControl;
  LX, LY: Single;
  PS: PAINTSTRUCT;
  Suggested: PRect;
begin
  AHandled := True;
  Result := 0;
  if ((AMsg = WM_LBUTTONDOWN) or (AMsg = WM_LBUTTONUP)) and InputTracing then
    InputTrace((if AMsg = WM_LBUTTONDOWN then 'down ' else 'up ') + ClassName + '(' + Name + ') x=' +
      IntToStr(SmallInt(LoWord(ALParam))) + ' y=' + IntToStr(SmallInt(HiWord(ALParam))) + ' capture=' +
      (if Assigned(FCapture) then FCapture.ClassName + '(' + FCapture.Name + ')' else '-') + ' wincapture=' +
      IntToHex(NativeUInt(GetCapture), 1) + ' self=' + IntToHex(NativeUInt(FHandle), 1) + ' designer=' +
      BoolToStr(Assigned(FDesigner), True));
  if Assigned(FDesigner) and (((AMsg >= WM_MOUSEFIRST) and (AMsg <= WM_MOUSELAST)) or
    ((AMsg >= WM_KEYFIRST) and (AMsg <= WM_KEYLAST)) or (AMsg = WM_SETCURSOR)) and
    FDesigner.IsDesignMsg(Self, AMsg, AWParam, ALParam) then
  begin
    if ((AMsg = WM_LBUTTONDOWN) or (AMsg = WM_LBUTTONUP)) and InputTracing then
      InputTrace('  taken by its designer');
    { the designer set the cursor: stop there }
    if AMsg = WM_SETCURSOR then
      Result := 1;
    Exit;
  end;
  { a form designed inside this window (no window of its own): its designer gets the mouse over it, the cursor,
    the wheel and the keys while it has the focus - as the form's own window had them, at its place }
  if DesignSurfaceMessage(AMsg, AWParam, ALParam, Result) then
  begin
    if ((AMsg = WM_LBUTTONDOWN) or (AMsg = WM_LBUTTONUP)) and InputTracing then
      InputTrace('  taken by a design surface');
    Exit;
  end;
  if (AMsg = WM_MOUSEMOVE) or (AMsg = WM_LBUTTONDOWN) then
  begin
    MouseMessagePoint := Point(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam)));
    ClientToScreen(FHandle, MouseMessagePoint);
  end;
  if Assigned(DragMessage) and DragMessage(Self, AMsg, AWParam, ALParam, Result) then
    Exit;
  if (AMsg = WM_GETOBJECT) and Assigned(AutomationGetObject) and AutomationGetObject(Self, AWParam, ALParam, Result) then
    Exit;
  case AMsg of
    WM_UI_PAINT:
      Render;
    WM_PAINT:
      begin
        BeginPaint(FHandle, PS);
        FPaintDC := PS.hdc;
        try
          Render;
        finally
          FPaintDC := 0;
          EndPaint(FHandle, PS);
        end;
      end;
    WM_ERASEBKGND:
      Result := 1;
    WM_MOVE:
      { a top-level window moved (by the user, by Windows): Left and Top are its
        place on the screen, in pixels (as a VCL form's) }
      if FParent = nil then
      begin
        var WindowRect: TRect;
        if GetWindowRect(FHandle, WindowRect) then
        begin
          { a child window (a form in another window): its place in the parent's client area }
          if (GetWindowLongPtrW(FHandle, GWL_STYLE) and WS_CHILD) <> 0 then
            MapWindowPoints(0, GetParent(FHandle), PPOINT(@WindowRect), 2);
          UILock;
          try
            FLeft := WindowRect.Left;
            FTop := WindowRect.Top;
          finally
            UIUnlock;
          end;
        end;
      end;
    WM_SIZE:
      begin
        UILock;
        try
          FWidth := LoWord(ALParam) / Scale;
          FHeight := HiWord(ALParam) / Scale;
          LayoutChildren;
        finally
          UIUnlock;
        end;
        Render;
      end;
    WM_DPICHANGED:
      begin
        FDpi := HiWord(AWParam);
        DiscardTarget;
        Suggested := PRect(ALParam);
        SetWindowPos(FHandle, 0, Suggested^.Left, Suggested^.Top, Suggested^.Right - Suggested^.Left,
          Suggested^.Bottom - Suggested^.Top, SWP_NOZORDER or SWP_NOACTIVATE);
      end;
    WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN:
      begin
        var Button := case AMsg of WM_RBUTTONDOWN: mbRight; WM_MBUTTONDOWN: mbMiddle; else mbLeft;
        { a press outside an overlay that closes then (a drop-down) only closes it: the control under it does
          not get it - pressing the combo box's button again closes the list, it does not open it anew }
        if not Assigned(FCapture) and OverlayPressedOutside(MouseX, MouseY) then
        begin
          if InputTracing then
            InputTrace('  closed an overlay only');
          Exit;
        end;
        C := Target(MouseX, MouseY, LX, LY);
        if InputTracing then
          InputTrace('  target ' + C.ClassName + '(' + C.Name + ') enabled=' + BoolToStr(C.FEnabled, True) + ' at ' +
            IntToStr(Round(LX)) + ',' + IntToStr(Round(LY)));
        if C.FEnabled then
        begin
          { what the target is in hears of the press first, the innermost first }
          var Pressed := C;
          while Assigned(Pressed) do
          begin
            var Outer := Pressed.FParent;
            Pressed.PressedInside(C);
            Pressed := Outer;
          end;
          { a handler may free the control it is called for (an editor that closes itself): then no more of it }
          FInputTarget := C;
          C.HoldForEvent;
          try
            if (Button = mbLeft) and C.FocusOnClick and C.FTabStop and C.CanFocus then C.SetFocus;
            { the field that lost the focus may have freed it }
            if C.FFreedInEvent then
              Exit;
            FCapture := C;
            SetCapture(FHandle);
            if Assigned(C.FOnMouseDown) then
              C.FOnMouseDown(C, Button, MouseShift, LX, LY);
            if FInputTarget = C then
              C.MouseButtonDown(Button, LX, LY, MouseShift);
          finally
            FInputTarget := nil;
            C.EventDone;
          end;
        end;
      end;
    WM_LBUTTONUP, WM_RBUTTONUP, WM_MBUTTONUP:
      begin
        var Button := case AMsg of WM_RBUTTONUP: mbRight; WM_MBUTTONUP: mbMiddle; else mbLeft;
        C := Target(MouseX, MouseY, LX, LY);
        { the capture ends with the last button released: the message says which are still down (GetKeyState is the
          thread's input state, which can lag the message - a capture left behind took the next press elsewhere) }
        if AWParam and (MK_LBUTTON or MK_RBUTTON or MK_MBUTTON) = 0 then
        begin
          FCapture := nil;
          ReleaseCapture;
        end;
        if C.FEnabled then
        begin
          FInputTarget := C;
          C.HoldForEvent;
          try
            if Assigned(C.FOnMouseUp) then
              C.FOnMouseUp(C, Button, MouseShift, LX, LY);
            if FInputTarget = C then
              C.MouseButtonUp(Button, LX, LY, MouseShift);
          finally
            FInputTarget := nil;
            C.EventDone;
          end;
        end;
        { WM_CONTEXTMENU follows a right button up from DefWindowProc }
        if Button = mbRight then
          AHandled := False;
      end;
    WM_CAPTURECHANGED:
      { the window lost the mouse (another took it, or it was released): no control holds it either }
      if HWND(ALParam) <> FHandle then
        FCapture := nil;
    WM_LBUTTONDBLCLK:
      begin
        C := Target(MouseX, MouseY, LX, LY);
        if InputTracing then
          InputTrace('double ' + ClassName + ' target ' + C.ClassName + '(' + C.Name + ') enabled=' +
            BoolToStr(C.FEnabled, True) + ' at ' + FloatToStr(LX) + ',' + FloatToStr(LY));
        if C.FEnabled then
        begin
          FInputTarget := C;
          C.HoldForEvent;
          try
            if C.FocusOnClick and C.FTabStop and C.CanFocus then C.SetFocus;
            if FInputTarget = C then
              C.DoubleClick(LX, LY);
            if (FInputTarget = C) and Assigned(C.FOnDblClick) then
              C.FOnDblClick(C);
          finally
            FInputTarget := nil;
            C.EventDone;
          end;
        end;
      end;
    WM_MOUSEMOVE:
      begin
        { Track the leave only while the real pointer is over the window: a
          posted WM_MOUSEMOVE (a test, an automation tool) with the pointer
          elsewhere would otherwise get WM_MOUSELEAVE at once and lose :hover. }
        var CursorPos: TPoint;
        if not FTrackingLeave and GetCursorPos(CursorPos) and (WindowFromPoint(CursorPos) = FHandle) then
        begin
          var Track := Default(TRACKMOUSEEVENT_);
          Track.cbSize := SizeOf(Track);
          Track.dwFlags := TME_LEAVE;
          Track.hwndTrack := FHandle;
          FTrackingLeave := TrackMouseEvent(Track);
        end;
        C := Target(MouseX, MouseY, LX, LY);
        { each step only while the control is still there: a handler may free it }
        C.HoldForEvent;
        try
          if C <> FHover then
          begin
            if Assigned(FHover) then
              MouseLeft(FHover);
            if C.FFreedInEvent then
              Exit;
            FHover := C;
            C.MouseEnter;
            if not C.FFreedInEvent then
              C.Changed;
            if not C.FFreedInEvent and Assigned(C.FOnMouseEnter) then
              C.FOnMouseEnter(C);
          end;
          if not C.FFreedInEvent and Assigned(C.FOnMouseMove) then
            C.FOnMouseMove(C, MouseShift, LX, LY);
          if not C.FFreedInEvent then
            C.MouseMove(LX, LY, MouseShift);
        finally
          C.EventDone;
        end;
      end;
    WM_MOUSELEAVE:
      begin
        FTrackingLeave := False;
        if Assigned(FHover) and not Assigned(FCapture) then
        begin
          var LeftOne := FHover;
          FHover := nil;
          MouseLeft(LeftOne);
        end;
      end;
    WM_SETCURSOR:
      begin
        AHandled := False;
        if LoWord(ALParam) = HTCLIENT then
        begin
          var Pt: TPoint;
          GetCursorPos(Pt);
          ScreenToClient(FHandle, Pt);
          C := Target(Pt.X / Scale, Pt.Y / Scale, LX, LY);
          var Shape := C.CursorHandleAt(LX, LY);
          if Shape <> 0 then
          begin
            SetCursor(Shape);
            Result := 1;
            AHandled := True;
          end;
        end;
      end;
    WM_CONTEXTMENU:
      begin
        var Pt: TPoint;
        Pt.X := SmallInt(LoWord(ALParam));
        Pt.Y := SmallInt(HiWord(ALParam));
        var FromKeyboard := (Pt.X = -1) and (Pt.Y = -1);
        if FromKeyboard then
        begin
          C := if Assigned(FFocused) then FFocused else Self;
          LX := -1;
          LY := -1;
        end
        else
        begin
          ScreenToClient(FHandle, Pt);
          C := Target(Pt.X / Scale, Pt.Y / Scale, LX, LY);
        end;
        var Done := False;
        while Assigned(C) and not Done do
        begin
          var Asked := C;
          Asked.HoldForEvent;
          try
            if Assigned(C.FOnContextPopup) then
              C.FOnContextPopup(C, if FromKeyboard then Point(-1, -1) else Point(Round(LX), Round(LY)), Done);
            if not Done and not C.FFreedInEvent then
              C.ContextPopup(LX, LY, Done);
            { a menu item may have taken it away }
            Done := Done or C.FFreedInEvent;
            if not Done and not FromKeyboard and Assigned(C.Parent) then
            begin
              LX += C.Left;
              LY += C.Top;
            end;
            C := C.Parent;
          finally
            Asked.EventDone;
          end;
        end;
        AHandled := Done;
      end;    WM_MOUSEWHEEL:
      begin
        var Wheeled := if Assigned(FHover) then FHover else FFocused;
        { a wheel the hovered control could not use comes back here: a control passes it to its parent's window
          (TCustomControl.WMMouseWheel), and a windowless control's parent window is this one - handing it to the
          hovered control again recursed until the stack overflowed (TMemo in About's Version Info, 2026-12-10).
          Back here, it goes no further. }
        if WheelDispatching then
          Wheeled := nil;
        if Assigned(Wheeled) then
        try
          Wheeled.HoldForEvent;
          WheelDispatching := True;
          WheelUnused := False;
          var WheelDone := False;
          if Assigned(Wheeled.FOnMouseWheel) then
            Wheeled.FOnMouseWheel(Wheeled, SmallInt(HiWord(AWParam)), WheelDone);
          if not WheelDone and not Wheeled.FFreedInEvent then
            Wheeled.WheelTurned(SmallInt(HiWord(AWParam)), LoWord(AWParam));
          { what is around it and scrolls: a form, or a scroll box around a control that does not pass the wheel on }
          var Around: TControl := nil;
          if WheelUnused then
            Around := Wheeled.FParent;
          while WheelUnused and Assigned(Around) do
          begin
            if Assigned(Around.FContentScroll) and
              Around.FContentScroll.WheelLeft(Around, SmallInt(HiWord(AWParam)), LoWord(AWParam)) then
              WheelUnused := False;
            Around := Around.FParent;
          end;
        finally
          WheelDispatching := False;
          Wheeled.EventDone;
        end;
      end;
    WM_KEYDOWN:
    begin
      var RepeatedBefore := GKeyRepeated;
      GKeyRepeated := ALParam and (1 shl 30) <> 0;
      try
        KeyCame;
      finally
        GKeyRepeated := RepeatedBefore;
      end;
    end;
    WM_SYSKEYDOWN, WM_SYSKEYUP, WM_KEYUP, WM_CHAR:
      KeyCame;
    WM_IME_STARTCOMPOSITION, WM_IME_COMPOSITION, WM_IME_ENDCOMPOSITION:
      { the focused control without a window of its own composes in place (SC's edits, the code editor):
        else Windows' composition window at the window's corner. Not WM_IME_CHAR: a control that composes
        takes the result itself (no WM_IME_CHAR follows); one sent alone (an on-screen keyboard) becomes
        WM_CHAR by the window's default }
      AHandled := Assigned(FFocused) and (FFocused <> Self) and FFocused.ImeMessage(AMsg, AWParam, ALParam, Result);
    WM_TIMER:
      if AWParam = DeferredPaintTimer then
      begin
        KillTimer(FHandle, DeferredPaintTimer);
        FPaintDeferred := False;
        { it has waited: not once more }
        if IsUnseen then
          Render
        else
          RequestPaint;
      end
      else
      if AWParam = HiddenFrameTimer then
        TryToShow
      else
      if Assigned(FFocused) then
        FFocused.Tick;
  else
    AHandled := False;
  end;
end;

initialization
  InitializeCriticalSection(GLock);

finalization
  { the forms (and their controls) are freed before (Vcl.Base.Forms ends first); one freed later is not looked
    for (Assigned) }
  FreeAndNil(GWinControls);
  FreeAndNil(GGivenUp);
  FreeAndNil(GLayoutFollowers);
  DeleteCriticalSection(GLock);

end.
