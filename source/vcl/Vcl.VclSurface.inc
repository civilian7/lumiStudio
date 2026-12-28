{ The VCL control surface SC's controls and forms are written against, on the
  platform's TControl: font, color, canvas, the input in VCL's virtual methods,
  painting through Paint, VCL layout, the VCL events and data properties.
  Included twice: by Vcl.WinControls.TCustomWinControl and by
  Vcl.WinForms.TCustomWinForm (CONTROL_SURFACE_FORM), the class name being the
  macro CONTROL_SURFACE_CLASS. Generated from TCustomWinControl by
  sc-probe\split_surface.py; edit here from now on. }

{$IFDEF CONTROL_SURFACE_DECL}
  protected
    { VCL's: the scale the control is measured at (DIPs: 96) }
    FCurrentPPI: Integer;
    { VCL's: the DPI the control was last scaled to }
    FPixelsPerInch: Integer;
    { a WM_MOUSEWHEEL handler has asked DoMouseWheel for the wheel MouseWheel is delivering: not asked again }
    FWheelAsked: Boolean;
    { the key flags of the wheel message being delivered (WheelTurned): what MouseWheel tells the control }
    FWheelKeys: Word;
    FWheelKeysKnown: Boolean;
  private
    { VCL's: what is left of the wheel's turning after the whole notches OnMouseWheelDown / Up were told of }
    FWheelAccumulator: Integer;
    FWindowText: PChar;
    FCustomHint: TCustomHint;
    FParentCustomHint: Boolean;
    FAutoSize: Boolean;
    FBiDiMode: TBiDiMode;
    FBorderWidth: Integer;
    FAlignLevel: Integer;
    FCtl3D: Boolean;
    FParentCtl3D: Boolean;
    FCanvas: Vcl.Graphics.TCanvas;
    { what FCanvas draws on: the form's frame }
    FCanvasGround: TControlGround;
    FParentBiDiMode: Boolean;
    FHelpContext: THelpContext;
    FHelpKeyword: string;
    FImeMode: TImeMode;
    FImeName: TImeName;
    { what SetIme and Win32NLSEnableIME took off the window drawing the control (HIMC), and that window }
    FImeWindow: HWND;
    FImeContext: THandle;
    FImeOffWindow: HWND;
    FImeOffContext: THandle;
    FImeOff: Boolean;
    FStyleElements: TStyleElements;
    FTouch: TTouchManager;
    FHelpType: THelpType;
    FDockSite: Boolean;
    FUseDockManager: Boolean;
    FOnDockDrop: TDockDropEvent;
    FOnDockOver: TDockOverEvent;
    FOnGetSiteInfo: TGetSiteInfoEvent;
    FOnStartDock: TStartDockEvent;
    FOnUnDock: TUnDockEvent;
    FOnEndDock: TEndDragEvent;
    FOnCanResize: TCanResizeEvent;
    FOnConstrainedResize: TConstrainedResizeEvent;
    FOnMouseWheelDown: TMouseWheelUpDownEvent;
    FOnMouseWheelUp: TMouseWheelUpDownEvent;
    FFont: TFont;
    FColor: TColor;
    FParentFont: Boolean;
    FParentColor: Boolean;
    { ParentFont, ParentColor were set to True, not only born so: the parent's is taken, and each time it changes. The
      controls here are born with ParentColor True and the theme's look, which has to stay }
    FFollowsFont: Boolean;
    { the program set Font (or a part of it): the form's font (FormFontForChildren) is not taken. A form's, a frame's:
      its children take it }
    FFontOwn: Boolean;
    { the library fills Font in: that is not the program's }
    FGivingFont: Boolean;
    { the text color the library gave (GiveFontColor) }
    FGivenFontColor: TColor;
{$IFNDEF CONTROL_SURFACE_FORM}
    { Font is the one the form, or a frame, was given; what it was before }
    FTookFormFont: Boolean;
    { its constructors are done, and Font was set after them }
    FIsBuilt: Boolean;
    FFontSetLater: Boolean;
    FBornFont: TFont;
{$ENDIF}
    FFollowsColor: Boolean;
    { Color was set. A form is painted with it; without it the style sheet says what the form is painted with }
    FColorSet: Boolean;
    { clNone was set, and reads as that }
    FColorIsNone: Boolean;
    FTakingFont: Boolean;
    FControlStyle: TControlStyle;
    FControlState: TControlState;
    FShowHint: Boolean;
    FParentShowHint: Boolean;
{$IFDEF CONTROL_SURFACE_FORM}
    FDoubleBuffered: Boolean;
{$ENDIF}
    FParentDoubleBuffered: Boolean;
    FParentBackground: Boolean;
{$IFNDEF CONTROL_SURFACE_FORM}
    { the memory DC a GDI painter is asked to paint on (WM_PAINT), until it did }
    FPaintDC: HDC;
    FConstraints: TSizeConstraints;
{$ENDIF}
    FMargins: TMargins;
    FPadding: TPadding;
    FAlignWithMargins: Boolean;
    FPopupMenu: TComponent;
    FDragCursor: TCursor;
    FDragKind: TDragKind;
    FDragMode: TDragMode;
    FOnDragDrop: TDragDropEvent;
    FOnDragOver: TDragOverEvent;
    FOnEndDrag: TEndDragEvent;
    FOnStartDrag: TStartDragEvent;
    FPaintTarget: ID2D1RenderTarget;
    { the place of the double-click DblClick answers, while it runs }
    FDblClickAt: TPoint;
    FDblClickKnown: Boolean;
    FInAlign: Boolean;
    FOnClick: TNotifyEvent;
    FOnDblClick: TNotifyEvent;
    FOnMouseDown: TMouseEvent;
    FOnMouseUp: TMouseEvent;
    FOnMouseMove: TMouseMoveEvent;
    FOnMouseEnter: TNotifyEvent;
    FOnMouseLeave: TNotifyEvent;
    FOnMouseWheel: TMouseWheelEvent;
    FOnKeyDown: TKeyEvent;
    FOnKeyUp: TKeyEvent;
    FOnKeyPress: TKeyPressEvent;
    { a message Perform sent reached DefaultHandler: no handler of the control's took it (ImeMessage) }
    FDefaultReached: Boolean;
    FOnEnter: TNotifyEvent;
    FOnExit: TNotifyEvent;
    FOnResize: TNotifyEvent;
    FOnContextPopup: TContextPopupEvent;
    procedure FontChanged(Sender: TObject);
    procedure FontColorKept(Sender: TObject);
    procedure SetFont(AValue: TFont);
{$IFNDEF CONTROL_SURFACE_FORM}
    procedure TakeFont(AFont: TFont);
    procedure ForgetBornFont;
{$ENDIF}
    function GetColor: TColor;
{$IFNDEF CONTROL_SURFACE_FORM}
    function IsColorSet: Boolean;
    function SeenColor: TColor;
{$ENDIF}
    procedure SetColor(AValue: TColor);
    procedure SetParentShowHint(AValue: Boolean);
    procedure SetShowHint(AValue: Boolean);
    function IsShowHintStored: Boolean;
    function GetCurrentPPI: Integer;
    procedure SpacingChanged(Sender: TObject);
    procedure AssignMargins(AValue: TMargins);
    procedure AssignPadding(AValue: TPadding);
    procedure SetAlignWithMargins(AValue: Boolean);
    procedure SetImeMode(AValue: TImeMode);
    procedure TurnImeOff(AOff: Boolean);
    procedure TakeImeOff;
    procedure PutImeBack;
    procedure RestoreIme;
    procedure ImeFocusChanged(AFocused: Boolean);
{$IFNDEF CONTROL_SURFACE_FORM}
    procedure SetConstraints(AValue: TSizeConstraints);
{$ENDIF}
    procedure SetControlStyle(AValue: TControlStyle);
    procedure SurfaceCreate;
    procedure SurfaceDestroy;
    function GetClientWidthI: Integer;
    function GetClientHeightI: Integer;
    procedure SetClientWidthI(AValue: Integer);
    procedure SetClientHeightI(AValue: Integer);
  protected
    { VCL: size to the content (a control that can measures in its override) }
    procedure SetAutoSize(AValue: Boolean); virtual;
    procedure SetBorderWidth(AValue: Integer);
    procedure SetPopupMenu(AValue: TComponent);
    function GetLeftI: Integer;
    procedure SetLeftI(AValue: Integer);
    function GetTopI: Integer;
    procedure SetTopI(AValue: Integer);
    function GetWidthI: Integer;
    procedure SetWidthI(AValue: Integer);
    function GetHeightI: Integer;
    procedure SetHeightI(AValue: Integer);
    function GetCanvas: Vcl.Graphics.TCanvas;
    function GetPaintTarget: ID2D1RenderTarget;
    function GetTouch: TTouchManager;
    procedure SetTouch(AValue: TTouchManager);
    { VCL: a drag that began here was not dropped (also a press that never became one) }
    procedure DragCanceled; virtual;
    { DragMode = dmAutomatic: a press at X, Y may begin a drag (not on a scroll bar) }
    function CanDragFrom(X, Y: Integer): Boolean; virtual;
    { VCL touch gestures the control takes part in (data: the platform does not
      deliver gestures yet) }
    procedure DoGetGestureOptions(var Gestures: TInteractiveGestures; var Options: TInteractiveGestureOptions); virtual;
    { Delphi's: the input method made ImeMode when the control gets the keyboard focus (after WM_SETFOCUS), and put
      back when it goes. AWindow: the control's Handle - the window drawing it is the one changed }
    procedure SetIme; overload;
    procedure SetIme(AWindow: HWND); overload; virtual;
    procedure ResetIme; overload;
    procedure ResetIme(AWindow: HWND); overload; virtual;
    { the input method's state while this control has the focus (imDontCare: as the user left it), and its name
      (data: the input method stays the user's) }
    property ImeMode: TImeMode read FImeMode write SetImeMode default imDontCare;
    property ImeName: TImeName read FImeName write FImeName;
    { VCL: the text CreateWnd gives the window (data: owned, freed with the control) }
    property WindowText: PChar read FWindowText write FWindowText;
    { VCL: a hint component that shows this control's hint (data: Application shows hints) }
    property CustomHint: TCustomHint read FCustomHint write FCustomHint;
    property ParentCustomHint: Boolean read FParentCustomHint write FParentCustomHint default True;
    { VCL styles' parts the style draws (data: the platform has no VCL styles) }
    property StyleElements: TStyleElements read FStyleElements write FStyleElements default [seFont, seClient, seBorder];
    { touch and gesture settings (data: no gestures are delivered yet) }
    property Touch: TTouchManager read GetTouch write SetTouch;
    property AutoSize: Boolean read FAutoSize write SetAutoSize default False;
    { VCL: a margin inside the control, around the client area the children use }
    property BorderWidth: Integer read FBorderWidth write SetBorderWidth default 0;
    property ParentBiDiMode: Boolean read FParentBiDiMode write FParentBiDiMode default True;
    property HelpContext: THelpContext read FHelpContext write FHelpContext default 0;
    property HelpKeyword: string read FHelpKeyword write FHelpKeyword;
    { VCL's 3-D border look (data: the platform draws its own borders) }
    property Ctl3D: Boolean read FCtl3D write FCtl3D default True;
    property ParentCtl3D: Boolean read FParentCtl3D write FParentCtl3D default True;
    property HelpType: THelpType read FHelpType write FHelpType default htContext;
    { VCL docking (data: the platform does not dock) }
    property DockSite: Boolean read FDockSite write FDockSite default False;
    property UseDockManager: Boolean read FUseDockManager write FUseDockManager default False;
    property OnDockDrop: TDockDropEvent read FOnDockDrop write FOnDockDrop;
    property OnDockOver: TDockOverEvent read FOnDockOver write FOnDockOver;
    property OnGetSiteInfo: TGetSiteInfoEvent read FOnGetSiteInfo write FOnGetSiteInfo;
    property OnStartDock: TStartDockEvent read FOnStartDock write FOnStartDock;
    property OnUnDock: TUnDockEvent read FOnUnDock write FOnUnDock;
    property OnEndDock: TEndDragEvent read FOnEndDock write FOnEndDock;
    property OnCanResize: TCanResizeEvent read FOnCanResize write FOnCanResize;
    property OnConstrainedResize: TConstrainedResizeEvent read FOnConstrainedResize write FOnConstrainedResize;
    { the wheel was turned towards the user; Handled := True keeps it from scrolling }
    property OnMouseWheelDown: TMouseWheelUpDownEvent read FOnMouseWheelDown write FOnMouseWheelDown;
    { the wheel was turned away from the user; Handled := True keeps it from scrolling }
    property OnMouseWheelUp: TMouseWheelUpDownEvent read FOnMouseWheelUp write FOnMouseWheelUp;
    function UseRightToLeftAlignment: Boolean; virtual;
    function UseRightToLeftReading: Boolean;
    { ---- the platform's input, in VCL's terms ---- }
    procedure MouseButtonDown(AButton: TMouseButton; X, Y: Single; AShift: TShiftState); override;
    procedure MouseButtonUp(AButton: TMouseButton; X, Y: Single; AShift: TShiftState); override;
    procedure MouseMove(X, Y: Single; AShift: TShiftState); override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseWheel(ADelta: Integer); override;
    procedure WheelTurned(ADelta: Integer; AKeys: Word); override;
    procedure DoubleClick(X, Y: Single); override;
    procedure KeyChar(AChar: WideChar); override;
    procedure FocusChanged(AFocused: Boolean); override;
    procedure EnteredChanged(AEntered: Boolean); override;
    procedure KeyFocusChanged(AFocused: Boolean); override;
    function FocusWithoutTabStop: Boolean; override;
    procedure ContextPopup(X, Y: Single; var AHandled: Boolean); override;
    function WantKeys: TWantKeys; override;
    { a designer's container: VCL's csAcceptsControls (a panel, a group box, a scroll box) }
    function AcceptsControls: Boolean; override;
    procedure EnabledChanged; override;
    procedure VisibleChanged; override;
    procedure ShownChanged; override;
    procedure Resize; override;
    procedure Paint(ACanvas: Vcl.Base.Graphics.TCanvas); overload; override;
    { the platform's layout, through VCL's AdjustClientRect / AlignControls }
    function AlignRect: TRectF; override;
    procedure LayoutChildren; override;
    { VCL: Margins keep their space when AlignWithMargins }
    function AlignMargins: TRectF; override;

    { VCL: the client area the children are aligned in (shrink it for a border) }
    procedure AdjustClientRect(var Rect: TRect); virtual;
    { VCL: lay the children out in Rect; the base runs the platform's layout }
    procedure AlignControls(AControl: Vcl.Base.Controls.TControl; var Rect: TRect); virtual;

    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); overload; virtual;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); overload; virtual;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); overload; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); virtual;
{$IFNDEF CONTROL_SURFACE_FORM}
    { VCL: a typed character arrives as WM_CHAR - a control's own handler
      (TextEditor's) comes first; this default one calls KeyPress. Not on a
      form: its window's WM_CHAR goes on to the focused control }
    procedure WMChar(var Message: TWMChar); message WM_CHAR;
    { VCL: keys arrive as WM_KEYDOWN / WM_SYSKEYDOWN / WM_KEYUP - a control's own
      handler (the terminal's) comes first; these defaults call KeyDown / KeyUp }
    function KeyMessage(AMsg: Cardinal; AWParam: NativeUInt; ALParam: NativeInt): Boolean; override;
    { an input method message to the control's own handler (an edit's in-place composition); not taken when
      it has none - the window's default composition goes on }
    function ImeMessage(AMsg: Cardinal; AWParam: NativeUInt; ALParam: NativeInt; out AResult: NativeInt): Boolean; override;
    procedure WMKeyDown(var Message: TWMKeyDown); message WM_KEYDOWN;
    procedure WMSysKeyDown(var Message: TWMKeyDown); message WM_SYSKEYDOWN;
    procedure WMKeyUp(var Message: TWMKeyUp); message WM_KEYUP;
    procedure WMSysKeyUp(var Message: TWMKeyUp); message WM_SYSKEYUP;
    { Delphi's: what the two messages above do with the key - KeyDown, and so OnKeyDown. True: it took the key (made it
      0). A form's KeyPreview, Tab and a dialog's Enter and Esc were asked before the message came here; KeyEntry
      takes what the control left }
    function DoKeyDown(var Message: TWMKey): Boolean; virtual;
{$ENDIF}
    procedure Click; virtual;
    procedure DblClick; virtual;
    { where the double-click DblClick answers was, in client pixels: the message's own place (the cursor may have
      moved since, and posted input - a test, UI Automation - has no cursor there at all); the cursor's place for a
      DblClick called from code }
    function DblClickPos: TPoint;
    procedure DoEnter; virtual;
    procedure DoExit; virtual;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; virtual;
    { VCL: a whole notch of the wheel OnMouseWheel did not take - towards the user (Down) or away (Up); the base
      runs OnMouseWheelDown / OnMouseWheelUp }
    function DoMouseWheelDown(Shift: TShiftState; MousePos: TPoint): Boolean; virtual;
    function DoMouseWheelUp(Shift: TShiftState; MousePos: TPoint): Boolean; virtual;
    procedure DoContextPopup(MousePos: TPoint; var Handled: Boolean); virtual;
    { they send CM_CONTROLLISTCHANGE and CM_CONTROLCHANGE }
    procedure ChildInserted(AChild: Vcl.Base.Controls.TControl); override;
    procedure ChildRemoved(AChild: Vcl.Base.Controls.TControl); override;
    procedure Paint; overload; virtual;
    { Delphi's: the children drawn on DC at their places, from First on (nil, or not a child: all of them). None has a
      window here, so it is every visible child. While the frame paints this control (Paint, a WM_PAINT handler) it does
      nothing: the frame draws the children next, over whatever the control painted }
    procedure PaintControls(DC: HDC; First: Vcl.Base.Controls.TControl);
    { VCL's frame entry: the base calls Paint. DC is 0 on the platform's frame; otherwise Canvas is on DC meanwhile }
    procedure PaintWindow(DC: HDC); virtual;
{$IFNDEF CONTROL_SURFACE_FORM}
    { Delphi's: a control that handles WM_PAINT itself calls it (or inherited) for the painting: Paint, on
      Message.DC. A control has no window that Windows sends WM_PAINT to; one that paints with GDI (PaintsWithGdi) gets
      it from the frame, with the DC of the picture that is shown - what the handler adds to that DC or to Canvas shows
      too. BeginPaint on Handle has nothing to paint on. }
    procedure PaintHandler(var Message: TWMPaint);
    procedure WMPaint(var Message: TWMPaint); message WM_PAINT;
  protected
    { DoubleBuffered's. A value: the frame shows a control's painting at once, whatever it says }
    FDoubleBuffered: Boolean;
{$ENDIF}
    { the control through a bitmap (PaintsWithGdi) }
    procedure PaintGdiOnTarget;
    { Paint may draw on Canvas without it. True: the whole control is painted into a bitmap that begins black and
      hides what is under it, at 96 DPI - and a WM_PAINT handler of the class is asked for the painting }
    function PaintsWithGdi: Boolean; virtual;
    function GetParentColor: Boolean; override;
    function GetParentFont: Boolean; override;
    procedure SetParentFont(AValue: Boolean); override;
    procedure SetParentColor(AValue: Boolean); override;
{$IFDEF CONTROL_SURFACE_FORM}
    function IsColorStored: Boolean;
{$ELSE}
    { Color is set to AValue, which may be what it was: before anything else happens }
    procedure ColorAssigned(AValue: TColor); virtual;
    { Font.Color was set to what it was: nothing changed, but of it and a color in Style it is the later one now }
    procedure FontColorSetAgain; virtual;
    { AValue in Color is a color, not the way back to none }
    function CountsAsColor(AValue: TColor): Boolean; virtual;
    { the control is painted with its Color, so one set after a Style takes the place of the background there. False: that
      background stays, as nothing would be seen instead }
    function ColorGoesOverStyle: Boolean; virtual;
    { Color was set, by the program or as the library's own color of the control }
    function HasColor: Boolean; virtual;
    { a control that has clWindow while Color is not set (an edit, a list); the others have their parent's color }
    function BornWindowColored: Boolean; virtual;
    { ParentColor was set to True, not only born so, and there is a parent }
    function FollowsParentColor: Boolean;
    { the value in Color as it is, for painting: before Color is set it is the one the control was made with }
    property PlainColor: TColor read FColor;
{$ENDIF}
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); overload; virtual;
    { VCL's two-argument form (a ported control overrides it): the three-argument one calls it }
    procedure ChangeScale(M, D: Integer); overload; virtual;
    { VCL: the control's own area (ClientRect reads it; a ported control overrides it) }
    function GetClientRect: TRect; virtual;
    { the render target while Paint runs (nil otherwise); its transform puts
      the control's top left at 0, 0. What Canvas has drawn so far is on it when this is read: who keeps it and draws
      with Canvas in between reads it again }
    property PaintTarget: ID2D1RenderTarget read GetPaintTarget;
    { what Canvas draws in Paint is put onto the frame with it (1: opaque) }
    function CanvasOpacity: Single; virtual;
    property ParentFont: Boolean read FParentFont write SetParentFont default True;
    property ParentColor: Boolean read FParentColor write SetParentColor default True;
    { the ShowHint of its parent, whatever that is now. Setting ShowHint ends it }
    property ParentShowHint: Boolean read FParentShowHint write SetParentShowHint default True;
    property ParentDoubleBuffered: Boolean read FParentDoubleBuffered write FParentDoubleBuffered;
    property ParentBackground: Boolean read FParentBackground write FParentBackground;
{$IFDEF CONTROL_SURFACE_FORM}
    { The form's background. Set, it goes over the style sheet and the form's Style, and stays when the theme changes; a
      system color (clBtnFace, clWindow) is the theme's. clDefault (clNone too) gives it back to the style sheet. Read,
      it is what was set, or the color the form is painted with }
    property Color: TColor read GetColor write SetColor stored IsColorStored;
{$ELSE}
    { Not set, it reads as in Delphi: the color of what the control is on, or clWindow (BornWindowColored). A background in
      the control's own Style is its color too }
    property Color: TColor read GetColor write SetColor stored IsColorSet;
{$ENDIF}
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    property OnDblClick: TNotifyEvent read FOnDblClick write FOnDblClick;
    property OnMouseDown: TMouseEvent read FOnMouseDown write FOnMouseDown;
    property OnMouseUp: TMouseEvent read FOnMouseUp write FOnMouseUp;
    property OnMouseMove: TMouseMoveEvent read FOnMouseMove write FOnMouseMove;
    property OnMouseEnter: TNotifyEvent read FOnMouseEnter write FOnMouseEnter;
    property OnMouseLeave: TNotifyEvent read FOnMouseLeave write FOnMouseLeave;
    property OnMouseWheel: TMouseWheelEvent read FOnMouseWheel write FOnMouseWheel;
    property OnKeyDown: TKeyEvent read FOnKeyDown write FOnKeyDown;
    property OnKeyUp: TKeyEvent read FOnKeyUp write FOnKeyUp;
    property OnKeyPress: TKeyPressEvent read FOnKeyPress write FOnKeyPress;
    property OnEnter: TNotifyEvent read FOnEnter write FOnEnter;
    property OnExit: TNotifyEvent read FOnExit write FOnExit;
    property OnResize: TNotifyEvent read FOnResize write FOnResize;
    property OnContextPopup: TContextPopupEvent read FOnContextPopup write FOnContextPopup;
{$IFNDEF CONTROL_SURFACE_FORM}
    { the least and the greatest width and height it can be given }
    property Constraints: TSizeConstraints read FConstraints write SetConstraints;
{$ENDIF}
    { the space around it, kept free when AlignWithMargins is on }
    property Margins: TMargins read FMargins write AssignMargins;
    { the space along its inner edges that aligned children leave free }
    property Padding: TPadding read FPadding write AssignPadding;
    { True: Align keeps Margins free around it }
    property AlignWithMargins: Boolean read FAlignWithMargins write SetAlignWithMargins default False;
    { the right button's menu, as Delphi's: an SC TPopupMenu (Vcl.Bar), shown by SC's controls; told when
      it goes (FreeNotification) }
    property PopupMenu: TComponent read FPopupMenu write SetPopupMenu;
    { the mouse pointer while it is dragged }
    property DragCursor: TCursor read FDragCursor write FDragCursor default crDrag;
    { dkDrag: dragged to drop something; dkDock: the control itself is moved and docked }
    property DragKind: TDragKind read FDragKind write FDragKind default dkDrag;
    { dmAutomatic: pressing the mouse and moving starts a drag; dmManual: the code calls BeginDrag }
    property DragMode: TDragMode read FDragMode write FDragMode default dmManual;
    { Source was dropped on it }
    property OnDragDrop: TDragDropEvent read FOnDragDrop write FOnDragDrop;
    { Source is dragged over it; Accept := False refuses it }
    property OnDragOver: TDragOverEvent read FOnDragOver write FOnDragOver;
    { the drag of this control ended; Target is where it was dropped, nil when it was given up }
    property OnEndDrag: TEndDragEvent read FOnEndDrag write FOnEndDrag;
    { a drag of this control begins }
    property OnStartDrag: TStartDragEvent read FOnStartDrag write FOnStartDrag;
  public
    procedure Invalidate; override;
    { what Canvas draws on, for another canvas of the control (TControlCanvas) }
    function CanvasGround: TControlGround;
    { the parent was invalidated (Delphi: a control without a window of its own is drawn again with it) }
    procedure ParentInvalidated; virtual;
    { Delphi's: DrawText's flags for the control's reading direction (BiDiMode) - left and right change places when it
      aligns from the right, DT_RTLREADING when it reads so }
    function DrawTextBiDiModeFlags(AFlags: Longint): Longint;
    function DrawTextBiDiModeFlagsReadingOnly: Longint;
    { Delphi's: the control and what is in it drawn onto a canvas or a device context at X, Y, a pixel for each of its
      Width and Height whatever the monitor's scale is; what shows through it is what the target has there. It has to
      be on a form that has its window }
    procedure PaintTo(ADC: HDC; X, Y: Integer); overload;
    procedure PaintTo(ACanvas: Vcl.Graphics.TCanvas; X, Y: Integer); overload;
    { the scale the control is measured at: DIPs (96); the target scales }
    property CurrentPPI: Integer read GetCurrentPPI;
    property ControlStyle: TControlStyle read FControlStyle write SetControlStyle;
    { Delphi's. What changes here: csLButtonDown and csClicked (the left button went down on it; csClicked with
      csClickEvents - taken out before the button comes up there is no Click), csAligning (its children are being laid
      out) and csPaintCopy (PaintTo draws it, with csReplicatable). The others are never set }
    property ControlState: TControlState read FControlState write FControlState;
    property Font: TFont read FFont write SetFont;
    property ShowHint: Boolean read HintShown write SetShowHint stored IsShowHintStored;
    function HintShown: Boolean; override;
    function FontForChildren: TPersistent; override;
    function ColorForChildren: System.UITypes.TColor; override;
{$IFDEF CONTROL_SURFACE_FORM}
    function OwnBackground(out AColor: Vcl.Styles.TStyleColor): Boolean; override;
{$ENDIF}
    { the font of the form, or of the frame, that has one of its own, as it comes to a child of this control; nil: neither
      has. Every child whose own font was not set takes it, ParentFont or not (Delphi's children are born with
      ParentFont True) }
    function FormFontForChildren: TPersistent; override;
{$IFNDEF CONTROL_SURFACE_FORM}
    { its font starts what the children take, when it was set (a frame's) }
    function StartsFormFont: Boolean; virtual;
    { False: a part that has Windows' font, as Delphi's has (caption and menu bars, the status bar) }
    function FollowsFormFont: Boolean; virtual;
    { Font came from the parent: nobody set it here }
    function FontIsTaken: Boolean;
    { Font.Color is one that was set, here or on the form. ParentFont alone, no form font set: it is the theme's }
    function FontColorCounts: Boolean;
    { the font was set here, and a form's font would be taken else: it is saved whole }
    function KeepsOwnFont: Boolean; override;
    procedure AfterConstruction; override;
{$ENDIF}
    { Font as the library wants it: not as the program's }
    procedure GiveFont(const AName: string; ASize: Integer);
    procedure GiveFontSize(ASize: Integer);
    procedure GiveFontColor(AColor: TColor);
    { Font was set, and is not what a new one has }
    function IsFontOwn: Boolean;
    procedure ParentFontChanged; override;
    { the font is another one, before CM_FONTCHANGED tells so: what is measured with it is out of date, also for a
      descendant that answers the message without inherited }
    procedure FontApplied; virtual;
    { Color is another one, before CM_COLORCHANGED tells so (as FontApplied) }
    procedure ColorApplied; virtual;
    procedure ParentColorChanged; override;
    property DoubleBuffered: Boolean read FDoubleBuffered write FDoubleBuffered;
    { right-to-left reading (data: the platform lays out left to right); public, as Delphi's }
    property BiDiMode: TBiDiMode read FBiDiMode write FBiDiMode default bdLeftToRight;
    { VCL's GDI canvas, on a screen-compatible memory DC: SC measures text with it }
    property Canvas: Vcl.Graphics.TCanvas read GetCanvas;
    { integer geometry as the class's own properties, so a descendant that
      republishes them (property Width;) keeps VCL's Integer (the helper's
      cannot be republished); published, as VCL's TControl has them: the
      inspector and the form file see them }
  published
    property Left: Integer read GetLeftI write SetLeftI;
    property Top: Integer read GetTopI write SetTopI;
    property Width: Integer read GetWidthI write SetWidthI;
    property Height: Integer read GetHeightI write SetHeightI;
  public
    { the helper's, as the class's own: Delphi code reaches them unqualified,
      also in units that do not use Vcl.WinControls }
    property ClientRect: TRect read GetClientRect;
    property ClientWidth: Integer read GetClientWidthI write SetClientWidthI;
    property ClientHeight: Integer read GetClientHeightI write SetClientHeightI;
    { VCL: no layout until the matching EnableAlign (nested), then one }
    procedure DisableAlign;
    procedure EnableAlign;
    { VCL: between the two }
    function AlignDisabled: Boolean;
    { VCL: a value at the control's scale - DIPs here, so the value itself }
    function ScaleValue(AValue: Integer): Integer; overload;
    function ScaleValue(AValue: Double): Double; overload;
    { VCL: move every child by the delta (scrolling the content) }
    procedure ScrollBy(DeltaX, DeltaY: Integer);
    { VCL drag and drop: is the dragged object accepted here / it was dropped
      here (the base asks OnDragOver / calls OnDragDrop) }
    procedure DragOver(Source: TObject; X, Y: Integer; State: TDragState; var Accept: Boolean); virtual;
    procedure DragDrop(Source: TObject; X, Y: Integer); virtual;
    { the platform's, told in VCL's methods and events }
    function DragStep(AStep: TDragStep; var AOther: TObject; X, Y: Integer): Boolean; override;
    { VCL: start dragging this control - at once, or when the mouse has moved Threshold pixels with the button
      down (-1: Mouse.DragThreshold). Until then the control gets the mouse as ever. Esc cancels. }
    procedure BeginDrag(Immediate: Boolean; Threshold: Integer = -1);
    { VCL: end the drag that began here, as if the button were released now (Drop) or Esc pressed }
    procedure EndDrag(Drop: Boolean);
    function Dragging: Boolean;
    { VCL: the control can take the focus now (visible, enabled, its parents too) }
    function CanFocus: Boolean; virtual;
    { VCL: the character message to OnKeyPress; True when it took the key (#0) }
    function DoKeyPress(var Message: TWMKey): Boolean;
{$IFNDEF CONTROL_SURFACE_FORM}
    { VCL: Visible := True / False }
    procedure Show;
    procedure Hide;
{$ENDIF}
{$ENDIF}

{$IFDEF CONTROL_SURFACE_IMPL}
procedure CONTROL_SURFACE_CLASS.SurfaceCreate;
begin
  FCurrentPPI := USER_DEFAULT_SCREEN_DPI;
  FParentBiDiMode := True;
  FCtl3D := True;
  FParentCtl3D := True;
  FImeMode := imDontCare;
  FPixelsPerInch := USER_DEFAULT_SCREEN_DPI;
  FParentCustomHint := True;
  FStyleElements := [seFont, seClient, seBorder];
  FFont := TFont.Create;
  FFont.OnChange := FontChanged;
  FFont.OnColorKept := FontColorKept;
  FGivenFontColor := clNone;
  FColor := clBtnFace;
  FParentFont := True;
  FParentColor := True;
  FParentShowHint := True;
  FControlStyle := [csCaptureMouse, csClickEvents, csSetCaption, csDoubleClicks];
{$IFNDEF CONTROL_SURFACE_FORM}
  FConstraints := TSizeConstraints.Create;
{$ENDIF}
  FMargins := TMargins.Create;
  FMargins.OnChange := SpacingChanged;
  FPadding := TPadding.Create;
  FPadding.OnChange := SpacingChanged;
  FDragCursor := crDrag;
end;

function CONTROL_SURFACE_CLASS.GetClientRect: TRect;
begin
  Result := Vcl.Base.Controls.TControl(Self).ClientRect;
end;

function CONTROL_SURFACE_CLASS.GetClientWidthI: Integer;
begin
  Result := Vcl.Base.Controls.TControl(Self).ClientWidth;
end;

function CONTROL_SURFACE_CLASS.GetClientHeightI: Integer;
begin
  Result := Vcl.Base.Controls.TControl(Self).ClientHeight;
end;

procedure CONTROL_SURFACE_CLASS.SetClientWidthI(AValue: Integer);
begin
  Vcl.Base.Controls.TControl(Self).ClientWidth := AValue;
end;

procedure CONTROL_SURFACE_CLASS.SetClientHeightI(AValue: Integer);
begin
  Vcl.Base.Controls.TControl(Self).ClientHeight := AValue;
end;

function CONTROL_SURFACE_CLASS.ScaleValue(AValue: Integer): Integer;
begin
  Result := AValue;
end;

function CONTROL_SURFACE_CLASS.ScaleValue(AValue: Double): Double;
begin
  Result := AValue;
end;

procedure CONTROL_SURFACE_CLASS.ScrollBy(DeltaX, DeltaY: Integer);
begin
  DisableAlign;
  try
    for var Index := 0 to Vcl.Base.Controls.TControl(Self).ControlCount - 1 do
    begin
      var Child := Vcl.Base.Controls.TControl(Self).Controls[Index];
      Child.SetBounds(Child.Left + DeltaX, Child.Top + DeltaY, Child.Width, Child.Height);
    end;
  finally
    Dec(FAlignLevel);
  end;
  Invalidate;
end;

procedure CONTROL_SURFACE_CLASS.DragOver(Source: TObject; X, Y: Integer; State: TDragState; var Accept: Boolean);
begin
  Accept := Assigned(FOnDragOver);
  if Accept then
    FOnDragOver(Self, Source, X, Y, State, Accept);
end;

procedure CONTROL_SURFACE_CLASS.DragDrop(Source: TObject; X, Y: Integer);
begin
  if Assigned(FOnDragDrop) then
    FOnDragDrop(Self, Source, X, Y);
end;

procedure CONTROL_SURFACE_CLASS.BeginDrag(Immediate: Boolean; Threshold: Integer);
begin
  if (FDragKind = dkDrag) and not (csDesigning in ComponentState) then
    StartDrag(Self, FDragCursor, Immediate, Threshold);
end;

procedure CONTROL_SURFACE_CLASS.EndDrag(Drop: Boolean);
begin
  if DragSource = Self then
    FinishDrag(Drop);
end;

function CONTROL_SURFACE_CLASS.CanDragFrom(X, Y: Integer): Boolean;
begin
  Result := True;
end;

function CONTROL_SURFACE_CLASS.DragStep(AStep: TDragStep; var AOther: TObject; X, Y: Integer): Boolean;
begin
  Result := False;
  case AStep of
    dsStart:
      begin
        { the press is a drag now: no click, and what the control does with a moving mouse ends }
        FControlState := FControlState - [csLButtonDown, csClicked];
        Perform(CM_CANCELMODE, 0, 0);
        var DragObject: TDragObject := nil;
        if Assigned(FOnStartDrag) then
          FOnStartDrag(Self, DragObject);
        if Assigned(DragObject) then
          AOther := DragObject;
      end;
    dsEnter, dsMove, dsLeave:
      begin
        var State := case AStep of dsEnter: dsDragEnter; dsLeave: dsDragLeave; else dsDragMove;
        DragOver(AOther, X, Y, State, Result);
      end;
    dsDrop:
      DragDrop(AOther, X, Y);
    dsEnd:
      if Assigned(FOnEndDrag) then
        FOnEndDrag(Self, AOther, X, Y);
    dsCancel:
      DragCanceled;
  end;
end;

function CONTROL_SURFACE_CLASS.Dragging: Boolean;
begin
  Result := DragSource = Self;
end;

function CONTROL_SURFACE_CLASS.GetTouch: TTouchManager;
begin
  if FTouch = nil then
    FTouch := TTouchManager.Create;
  Result := FTouch;
end;

procedure CONTROL_SURFACE_CLASS.SetTouch(AValue: TTouchManager);
begin
  GetTouch.Assign(AValue);
end;

function CONTROL_SURFACE_CLASS.DoKeyPress(var Message: TWMKey): Boolean;
begin
  var Key: Char := Char(Message.CharCode);
  KeyPress(Key);
  Message.CharCode := Ord(Key);
  Result := Key = #0;
end;

{$IFNDEF CONTROL_SURFACE_FORM}
procedure CONTROL_SURFACE_CLASS.Show;
begin
  Visible := True;
end;

procedure CONTROL_SURFACE_CLASS.Hide;
begin
  Visible := False;
end;
{$ENDIF}

procedure CONTROL_SURFACE_CLASS.DragCanceled;
begin
end;

procedure CONTROL_SURFACE_CLASS.DoGetGestureOptions(var Gestures: TInteractiveGestures; var Options: TInteractiveGestureOptions);
begin
end;

function CONTROL_SURFACE_CLASS.CanFocus: Boolean;
begin
  Result := inherited CanFocus;
end;

procedure CONTROL_SURFACE_CLASS.DisableAlign;
begin
  Inc(FAlignLevel);
end;

function CONTROL_SURFACE_CLASS.AlignDisabled: Boolean;
begin
  Result := FAlignLevel > 0;
end;

procedure CONTROL_SURFACE_CLASS.EnableAlign;
begin
  if FAlignLevel > 0 then
  begin
    Dec(FAlignLevel);
    if FAlignLevel = 0 then
      LayoutChildren;
  end;
end;

procedure CONTROL_SURFACE_CLASS.SetControlStyle(AValue: TControlStyle);
begin
  FControlStyle := AValue;
{$IFNDEF CONTROL_SURFACE_FORM}
  TrackActionClient;
{$ENDIF}
end;

procedure CONTROL_SURFACE_CLASS.SurfaceDestroy;
begin
  PutImeBack;
  RestoreIme;
  if Assigned(FCanvas) then
  begin
    { not Handle: a program may have left another one there }
    var DC := FCanvasGround.Context;
    TDrawnCanvas(FCanvas).OwnContext := 0;
    FreeAndNil(FCanvasGround);
    TDrawnCanvas(FCanvas).Ground := nil;
    DeleteDC(DC);
    FreeAndNil(FCanvas);
  end;
  FreeAndNil(FTouch);
  StrDispose(FWindowText);
  FWindowText := nil;
  FreeAndNil(FFont);
{$IFNDEF CONTROL_SURFACE_FORM}
  FreeAndNil(FBornFont);
{$ENDIF}
{$IFNDEF CONTROL_SURFACE_FORM}
  FreeAndNil(FConstraints);
{$ENDIF}
  FreeAndNil(FMargins);
  FreeAndNil(FPadding);
end;

function CONTROL_SURFACE_CLASS.GetCanvas: Vcl.Graphics.TCanvas;
begin
  if not Assigned(FCanvas) then
  begin
    FCanvas := Vcl.Graphics.TCanvas.Create;
    var DC := CreateCompatibleDC(0);
    TDrawnCanvas(FCanvas).OwnContext := DC;
    FCanvas.Font.Assign(FFont);
    FCanvasGround := TControlGround.Create(Self, DC);
    TDrawnCanvas(FCanvas).Ground := FCanvasGround;
  end;
  Result := FCanvas;
end;

function CONTROL_SURFACE_CLASS.GetPaintTarget: ID2D1RenderTarget;
begin
  if CanvasFramesPending <> 0 then
    SettleCanvasFrames(Pointer(FPaintTarget));
  FrameTouched := True;
  Result := FPaintTarget;
end;

function CONTROL_SURFACE_CLASS.CanvasGround: TControlGround;
begin
  GetCanvas;
  Result := FCanvasGround;
end;

function CONTROL_SURFACE_CLASS.CanvasOpacity: Single;
begin
  Result := 1;
end;

procedure CONTROL_SURFACE_CLASS.ParentInvalidated;
begin
end;

procedure CONTROL_SURFACE_CLASS.Invalidate;
begin
  inherited Invalidate;
  { what was drawn on Canvas outside Paint goes with the next painting }
  if Assigned(FCanvasGround) then
    FCanvasGround.Invalidated;
  if CanvasOverlays = 0 then
    Exit;
  for var I := 0 to Vcl.Base.Controls.TControl(Self).ControlCount - 1 do
  begin
    var Child := Vcl.Base.Controls.TControl(Self).Controls[I];
    if Child is TCustomWinControl then
      TCustomWinControl(Child).ParentInvalidated;
  end;
end;

function CONTROL_SURFACE_CLASS.GetCurrentPPI: Integer;
begin
  Result := FCurrentPPI;
end;

function CONTROL_SURFACE_CLASS.UseRightToLeftAlignment: Boolean;
begin
  Result := FBiDiMode = bdRightToLeft;
end;

function CONTROL_SURFACE_CLASS.UseRightToLeftReading: Boolean;
begin
  Result := FBiDiMode <> bdLeftToRight;
end;

function CONTROL_SURFACE_CLASS.DrawTextBiDiModeFlags(AFlags: Longint): Longint;
begin
  Result := AFlags;
  { the middle stays }
  if UseRightToLeftAlignment and (Result and DT_CENTER = 0) then
    Result := Result xor DT_RIGHT;
  Result := Result or DrawTextBiDiModeFlagsReadingOnly;
end;

function CONTROL_SURFACE_CLASS.DrawTextBiDiModeFlagsReadingOnly: Longint;
begin
  Result := if UseRightToLeftReading then DT_RTLREADING else 0;
end;

procedure CONTROL_SURFACE_CLASS.PaintTo(ADC: HDC; X, Y: Integer);
begin
  var Window := WindowControl;
  if (Window = nil) or (Window.Handle = 0) then
    raise EInvalidOperation.CreateFmt('%s: PaintTo needs a control on a form that has its window', [Name]);
  var Before := FControlState;
  if csReplicatable in FControlStyle then
    Include(FControlState, csPaintCopy);
  try
    Window.PaintControlTo(Self, ADC, X, Y);
  finally
    if not (csPaintCopy in Before) then
      Exclude(FControlState, csPaintCopy);
  end;
end;

procedure CONTROL_SURFACE_CLASS.PaintControls(DC: HDC; First: Vcl.Base.Controls.TControl);
begin
  if Assigned(FPaintTarget) then
    Exit;
  var Window := WindowControl;
  if (Window = nil) or (Window.Handle = 0) then
    Exit;
  var Starting := 0;
  if Assigned(First) then
    for var I := 0 to Vcl.Base.Controls.TControl(Self).ControlCount - 1 do
      if Vcl.Base.Controls.TControl(Self).Controls[I] = First then
        Starting := I;
  for var I := Starting to Vcl.Base.Controls.TControl(Self).ControlCount - 1 do
  begin
    var Child := Vcl.Base.Controls.TControl(Self).Controls[I];
    if Child.Visible then
      Window.PaintControlTo(Child, DC, Child.Left, Child.Top);
  end;
end;

procedure CONTROL_SURFACE_CLASS.PaintTo(ACanvas: Vcl.Graphics.TCanvas; X, Y: Integer);
begin
  PaintTo(ACanvas.Handle, X, Y);
  TDrawnCanvas(ACanvas).Changed;
end;

procedure CONTROL_SURFACE_CLASS.SetAutoSize(AValue: Boolean);
begin
  if FAutoSize <> AValue then
  begin
    FAutoSize := AValue;
    Invalidate;
  end;
end;

procedure CONTROL_SURFACE_CLASS.FontChanged(Sender: TObject);
begin
  if not FTakingFont then
  begin
    FParentFont := False;
    FFollowsFont := False;
    if not FGivingFont then
    begin
      FFontOwn := True;
{$IFNDEF CONTROL_SURFACE_FORM}
      FFontSetLater := FIsBuilt;
      ForgetBornFont;
{$ELSE}
      { the theme's text color stays the theme's: it is not a color the program chose, and is not saved }
      if IsFontOwn and (FGivenFontColor <> clNone) and (FFont.Color = FGivenFontColor) then
      begin
        GiveFontColor(clWindowText);
        Exit;
      end;
{$ENDIF}
    end;
  end;
  FontApplied;
  Perform(CM_FONTCHANGED, 0, 0);
  Invalidate;
  TellChildrenFont;
end;

procedure CONTROL_SURFACE_CLASS.FontApplied;
begin
end;

procedure CONTROL_SURFACE_CLASS.GiveFontSize(ASize: Integer);
begin
  var Before := FGivingFont;
  FGivingFont := True;
  try
    FFont.Size := ASize;
  finally
    FGivingFont := Before;
  end;
end;

procedure CONTROL_SURFACE_CLASS.GiveFont(const AName: string; ASize: Integer);
begin
  var Before := FGivingFont;
  FGivingFont := True;
  try
    FFont.Name := AName;
    FFont.Size := ASize;
  finally
    FGivingFont := Before;
  end;
end;

procedure CONTROL_SURFACE_CLASS.GiveFontColor(AColor: TColor);
begin
  FGivenFontColor := AColor;
  var Before := FGivingFont;
  FGivingFont := True;
  try
    FFont.Color := AColor;
  finally
    FGivingFont := Before;
  end;
end;

{ written over with what a new form has, it is as if it was never set }
function CONTROL_SURFACE_CLASS.IsFontOwn: Boolean;
begin
  Result := FFontOwn and not (SameText(FFont.Name, SLang('system.font')) and (FFont.Size = 9) and (FFont.Style = []) and
    ((FFont.Color = clWindowText) or (FFont.Color = FGivenFontColor)) and (FFont.Charset = DEFAULT_CHARSET) and
    (FFont.Pitch = fpDefault) and (FFont.Orientation = 0) and (FFont.Quality = fqDefault));
end;

{$IFDEF CONTROL_SURFACE_FORM}
function CONTROL_SURFACE_CLASS.FormFontForChildren: TPersistent;
begin
  Result := if IsFontOwn then FFont else nil;
end;
{$ELSE}
function CONTROL_SURFACE_CLASS.FormFontForChildren: TPersistent;
begin
  if StartsFormFont then
    Exit(FFont);
  Result := if Assigned(Parent) then Parent.FormFontForChildren else nil;
  if not Assigned(Result) then
    Exit;
  if FFontOwn or FTookFormFont then
    Result := FFont
  else if not FollowsFormFont then
    Result := nil;
end;

function CONTROL_SURFACE_CLASS.StartsFormFont: Boolean;
begin
  Result := False;
end;

function CONTROL_SURFACE_CLASS.FollowsFormFont: Boolean;
begin
  Result := True;
end;

function CONTROL_SURFACE_CLASS.FontIsTaken: Boolean;
begin
  Result := FParentFont or FTookFormFont;
end;

function CONTROL_SURFACE_CLASS.FontColorCounts: Boolean;
begin
  Result := not FParentFont or FTookFormFont;
end;

function CONTROL_SURFACE_CLASS.KeepsOwnFont: Boolean;
begin
  Result := FFontOwn and FFontSetLater and Assigned(Parent) and Assigned(Parent.FormFontForChildren);
end;

procedure CONTROL_SURFACE_CLASS.AfterConstruction;
begin
  inherited;
  FIsBuilt := True;
end;

procedure CONTROL_SURFACE_CLASS.ForgetBornFont;
begin
  FTookFormFont := False;
  FreeAndNil(FBornFont);
end;

procedure CONTROL_SURFACE_CLASS.TakeFont(AFont: TFont);
begin
  FTakingFont := True;
  try
    FFont.Assign(AFont);
  finally
    FTakingFont := False;
  end;
end;
{$ENDIF}

procedure CONTROL_SURFACE_CLASS.ColorApplied;
begin
end;

procedure CONTROL_SURFACE_CLASS.FontColorKept(Sender: TObject);
begin
{$IFNDEF CONTROL_SURFACE_FORM}
  FontColorSetAgain;
{$ENDIF}
end;

procedure CONTROL_SURFACE_CLASS.SetFont(AValue: TFont);
begin
  FFont.Assign(AValue);
end;

{$IFDEF CONTROL_SURFACE_FORM}
function CONTROL_SURFACE_CLASS.IsColorStored: Boolean;
begin
  Result := FColorSet;
end;

function CONTROL_SURFACE_CLASS.GetColor: TColor;
begin
  Result := if FColorSet then FColor else ColorForChildren;
end;

procedure CONTROL_SURFACE_CLASS.SetColor(AValue: TColor);
begin
  FParentColor := False;
  FFollowsColor := False;
  var IsSet := (AValue <> clDefault) and (AValue <> clNone);
  ColorSetByProgram(Vcl.Styles.spBackground, IsSet);
  if (IsSet = FColorSet) and (not IsSet or (AValue = FColor)) then
    Exit;
  FColorSet := IsSet;
  FColor := if IsSet then AValue else clBtnFace;
  ColorApplied;
  Perform(CM_COLORCHANGED, 0, 0);
  Invalidate;
  TellChildrenColor;
end;

function CONTROL_SURFACE_CLASS.OwnBackground(out AColor: Vcl.Styles.TStyleColor): Boolean;
begin
  { its own Style goes over Color, the style sheets do not }
  Result := (FColorSet or (FFollowsColor and Assigned(Parent))) and not OwnStyleHasBackground;
  if Result then
    AColor := StyleColorOfColor(FColor)
  else
    AColor := Default(Vcl.Styles.TStyleColor);
end;
{$ELSE}
procedure CONTROL_SURFACE_CLASS.ColorAssigned(AValue: TColor);
begin
  FColorSet := CountsAsColor(AValue);
  FColorIsNone := AValue = clNone;
  ColorSetByProgram(Vcl.Styles.spBackground, FColorSet and ColorGoesOverStyle);
end;

procedure CONTROL_SURFACE_CLASS.FontColorSetAgain;
begin
end;

function CONTROL_SURFACE_CLASS.CountsAsColor(AValue: TColor): Boolean;
begin
  Result := (AValue <> clNone) and (AValue <> clDefault);
end;

function CONTROL_SURFACE_CLASS.ColorGoesOverStyle: Boolean;
begin
  Result := False;
end;

function CONTROL_SURFACE_CLASS.HasColor: Boolean;
begin
  Result := FColorSet;
end;

function CONTROL_SURFACE_CLASS.BornWindowColored: Boolean;
begin
  Result := False;
end;

function CONTROL_SURFACE_CLASS.FollowsParentColor: Boolean;
begin
  Result := FFollowsColor and Assigned(Parent);
end;

function CONTROL_SURFACE_CLASS.IsColorSet: Boolean;
begin
  Result := FColorSet or FColorIsNone;
end;

function CONTROL_SURFACE_CLASS.GetColor: TColor;
begin
  Result := if FColorIsNone then clNone else SeenColor;
end;

function CONTROL_SURFACE_CLASS.SeenColor: TColor;
begin
  if FColorSet then
    Exit(FColor);
  var Styled: Vcl.Styles.TStyleColor;
  if OwnStyleHasBackground(Styled) then
    Exit(TColor(((Styled.Rgb and $FF) shl 16) or (Styled.Rgb and $FF00) or ((Styled.Rgb shr 16) and $FF)));
  if HasColor then
    Exit(FColor);
  if BornWindowColored and not FFollowsColor then
    Exit(clWindow);
  Result := if Assigned(Parent) then Parent.ColorForChildren else clNone;
  if Result = clNone then
    Result := if (FColor = clNone) or (FColor = clDefault) then clBtnFace else FColor;
end;

procedure CONTROL_SURFACE_CLASS.SetColor(AValue: TColor);
begin
  ColorAssigned(AValue);
  if FColor <> AValue then
  begin
    FColor := AValue;
    FParentColor := False;
    FFollowsColor := False;
    ColorApplied;
    Perform(CM_COLORCHANGED, 0, 0);
    Invalidate;
    TellChildrenColor;
  end;
end;
{$ENDIF}

function CONTROL_SURFACE_CLASS.GetParentColor: Boolean;
begin
  Result := FParentColor;
end;

function CONTROL_SURFACE_CLASS.GetParentFont: Boolean;
begin
  Result := FParentFont;
end;

procedure CONTROL_SURFACE_CLASS.SetParentFont(AValue: Boolean);
begin
  FParentFont := AValue;
  FFollowsFont := AValue;
  FFontOwn := not AValue;
{$IFNDEF CONTROL_SURFACE_FORM}
  FFontSetLater := FFontOwn and FIsBuilt;
  ForgetBornFont;
{$ENDIF}
  if AValue then
    ParentFontChanged;
end;

{ the font itself, not what the style sheet makes of it: that is applied to the control as to its parent }
procedure CONTROL_SURFACE_CLASS.ParentFontChanged;
begin
  if not Assigned(Parent) then
    Exit;
{$IFDEF CONTROL_SURFACE_FORM}
  if not FFollowsFont then
    Exit;
  var Source := Parent.FontForChildren;
  if not (Source is TFont) then
    Exit;
  FTakingFont := True;
  try
    FFont.Assign(Source);
  finally
    FTakingFont := False;
  end;
{$ELSE}
  var FormFont := Parent.FormFontForChildren;
  if FFollowsFont then
  begin
    FTookFormFont := FormFont is TFont;
    var Source := Parent.FontForChildren;
    if Source is TFont then
      TakeFont(TFont(Source));
    Exit;
  end;
  if FFontOwn or not FollowsFormFont then
  begin
    { those on it may have to begin, or to end }
    TellChildrenFont;
    Exit;
  end;
  if FormFont is TFont then
  begin
    if not Assigned(FBornFont) then
    begin
      FBornFont := TFont.Create;
      FBornFont.Assign(FFont);
    end;
    FTookFormFont := True;
    TakeFont(TFont(FormFont));
  end
  else if Assigned(FBornFont) then
  begin
    FTookFormFont := False;
    TakeFont(FBornFont);
    FreeAndNil(FBornFont);
  end;
{$ENDIF}
end;

function CONTROL_SURFACE_CLASS.FontForChildren: TPersistent;
begin
  Result := FFont;
end;

function CONTROL_SURFACE_CLASS.ColorForChildren: System.UITypes.TColor;
begin
{$IFDEF CONTROL_SURFACE_FORM}
  { what the form is painted with: its Color when that was set (OwnBackground), else its style sheet's background }
  Result := inherited ColorForChildren;
  if Result = clNone then
    Result := FColor;
{$ELSE}
  { what is seen where a child is: a control without a color lets its parent's through }
  Result := SeenColor;
{$ENDIF}
end;

procedure CONTROL_SURFACE_CLASS.ParentColorChanged;
begin
  if not FFollowsColor or not Assigned(Parent) then
    Exit;
  var ParentsColor := Parent.ColorForChildren;
  if (ParentsColor = clNone) or (ParentsColor = FColor) then
    Exit;
  FColor := ParentsColor;
  ColorApplied;
  Perform(CM_COLORCHANGED, 0, 0);
  Invalidate;
  TellChildrenColor;
end;

function CONTROL_SURFACE_CLASS.HintShown: Boolean;
begin
  Result := if FParentShowHint and Assigned(Parent) then Parent.HintShown else FShowHint;
end;

procedure CONTROL_SURFACE_CLASS.SetShowHint(AValue: Boolean);
begin
  FShowHint := AValue;
  FParentShowHint := False;
end;

procedure CONTROL_SURFACE_CLASS.SetParentShowHint(AValue: Boolean);
begin
  { what it was following stays }
  if FParentShowHint and not AValue then
    FShowHint := HintShown;
  FParentShowHint := AValue;
end;

function CONTROL_SURFACE_CLASS.IsShowHintStored: Boolean;
begin
  Result := not FParentShowHint;
end;

procedure CONTROL_SURFACE_CLASS.SetParentColor(AValue: Boolean);
begin
  if AValue then
    FColorIsNone := False;
  if AValue and FColorSet then
{$IFDEF CONTROL_SURFACE_FORM}
    SetColor(clDefault);
{$ELSE}
  begin
    FColorSet := False;
    ColorSetByProgram(Vcl.Styles.spBackground, False);
    Invalidate;
  end;
{$ENDIF}
  FParentColor := AValue;
  FFollowsColor := AValue;
  if AValue then
    ParentColorChanged;
end;

procedure CONTROL_SURFACE_CLASS.MouseButtonDown(AButton: TMouseButton; X, Y: Single; AShift: TShiftState);
begin
  if AButton = mbLeft then
  begin
    Include(FControlState, csLButtonDown);
    if csClickEvents in FControlStyle then
      Include(FControlState, csClicked);
  end;
  MouseDown(AButton, AShift, Round(X), Round(Y));
  if FreedInEvent then
    Exit;
  if (AButton = mbLeft) and (FDragMode = dmAutomatic) and not (ssDouble in AShift) and CanDragFrom(Round(X), Round(Y)) then
    BeginDrag(False);
end;

procedure CONTROL_SURFACE_CLASS.MouseButtonUp(AButton: TMouseButton; X, Y: Single; AShift: TShiftState);
begin
  var WasDown := (AButton = mbLeft) and (csClicked in FControlState);
  if AButton = mbLeft then
    FControlState := FControlState - [csLButtonDown, csClicked];
  MouseUp(AButton, AShift, Round(X), Round(Y));
  if WasDown and not FreedInEvent and (csClickEvents in FControlStyle) and (X >= 0) and (Y >= 0) and
    (X < inherited Width) and (Y < inherited Height) then
    Click;
end;

procedure CONTROL_SURFACE_CLASS.MouseMove(X, Y: Single; AShift: TShiftState);
begin
  MouseMove(AShift, Round(X), Round(Y));
end;

procedure CONTROL_SURFACE_CLASS.MouseEnter;
begin
  Perform(CM_MOUSEENTER, 0, LPARAM(Self));
  if Assigned(FOnMouseEnter) then
    FOnMouseEnter(Self);
end;

procedure CONTROL_SURFACE_CLASS.MouseLeave;
begin
  Perform(CM_MOUSELEAVE, 0, LPARAM(Self));
  if Assigned(FOnMouseLeave) then
    FOnMouseLeave(Self);
end;

procedure CONTROL_SURFACE_CLASS.WheelTurned(ADelta: Integer; AKeys: Word);
begin
  var KeysBefore := FWheelKeys;
  var KnownBefore := FWheelKeysKnown;
  FWheelKeys := AKeys;
  FWheelKeysKnown := True;
  try
    inherited WheelTurned(ADelta, AKeys);
  finally
    FWheelKeys := KeysBefore;
    FWheelKeysKnown := KnownBefore;
  end;
end;

procedure CONTROL_SURFACE_CLASS.MouseWheel(ADelta: Integer);
var
  Keys: Word;
  Pos: TPoint;
begin
  { the keys the wheel was turned with are the message's (VCL: KeysToShiftState(Message.Keys)); a wheel that came
    without a message has the keyboard's and the buttons' state now }
  if FWheelKeysKnown then
    Keys := FWheelKeys
  else
  begin
    Keys := 0;
    if GetKeyState(VK_SHIFT) < 0 then Keys := Keys or MK_SHIFT;
    if GetKeyState(VK_CONTROL) < 0 then Keys := Keys or MK_CONTROL;
    if GetKeyState(VK_LBUTTON) < 0 then Keys := Keys or MK_LBUTTON;
    if GetKeyState(VK_RBUTTON) < 0 then Keys := Keys or MK_RBUTTON;
    if GetKeyState(VK_MBUTTON) < 0 then Keys := Keys or MK_MBUTTON;
  end;
  GetCursorPos(Pos);
  { a WM_MOUSEWHEEL handler (SC's) comes first, as for a VCL window: it reads the keys in the low word, as it would
    Windows' own message }
  FWheelAsked := False;
  var Handled := Perform(WM_MOUSEWHEEL, WPARAM(Cardinal(Keys) or (Cardinal(Word(SmallInt(ADelta))) shl 16)),
    LPARAM(MakeLong(Word(Pos.X), Word(Pos.Y)))) <> 0;
  { a handler that asked DoMouseWheel and was told no (TCustomControl's) is not followed by a second asking: the
    events ran twice for one notch }
  if not Handled then
    if FWheelAsked or not DoMouseWheel(KeysToShiftState(Keys), ADelta, Pos) then
      WheelNotUsed;
end;

procedure CONTROL_SURFACE_CLASS.DoubleClick(X, Y: Single);
begin
  if not (csDoubleClicks in FControlStyle) then
    Exit;
  FDblClickAt := Point(Round(X), Round(Y));
  FDblClickKnown := True;
  try
    DblClick;
  finally
    FDblClickKnown := False;
  end;
end;

function CONTROL_SURFACE_CLASS.DblClickPos: TPoint;
begin
  if FDblClickKnown then
    Result := FDblClickAt
  else
    Result := ScreenToClient(Mouse.CursorPos);
end;

procedure CONTROL_SURFACE_CLASS.KeyChar(AChar: WideChar);
begin
  {$IFDEF CONTROL_SURFACE_FORM}
  { the form's window procedure calls this for the WM_CHAR its own handlers have seen: sent again it came back here, and
    a letter typed while the form itself had the focus filled the stack (2026-12-27) }
  var Key: Char := Char(AChar);
  KeyPress(Key);
  {$ELSE}
  Perform(WM_CHAR, WPARAM(Ord(AChar)), 0);
  {$ENDIF}
end;

{$IFNDEF CONTROL_SURFACE_FORM}
procedure CONTROL_SURFACE_CLASS.WMChar(var Message: TWMChar);
begin
  var Key: Char := Char(Message.CharCode);
  KeyPress(Key);
  Message.CharCode := Ord(Key);
end;

function CONTROL_SURFACE_CLASS.KeyMessage(AMsg: Cardinal; AWParam: NativeUInt; ALParam: NativeInt): Boolean;
begin
  var Handled := Perform(AMsg, AWParam, ALParam);
  { Alt and a key a control did not take goes on to the window (Alt+F4, menus) }
  Result := ((AMsg <> WM_SYSKEYDOWN) and (AMsg <> WM_SYSKEYUP)) or (Handled <> 0);
end;

function CONTROL_SURFACE_CLASS.ImeMessage(AMsg: Cardinal; AWParam: NativeUInt; ALParam: NativeInt; out AResult: NativeInt): Boolean;
begin
  FDefaultReached := False;
  AResult := Perform(AMsg, AWParam, ALParam);
  Result := not FDefaultReached;
end;

procedure CONTROL_SURFACE_CLASS.WMKeyDown(var Message: TWMKeyDown);
begin
  DoKeyDown(Message);
  { for the window that sent it here; nothing of this control is touched any more, it may be gone }
  KeyNotUsed := Message.CharCode;
end;

procedure CONTROL_SURFACE_CLASS.WMSysKeyDown(var Message: TWMKeyDown);
begin
  { sent by code its data may not say so: Alt is down }
  var Pressed := TWMKey(Message);
  Pressed.KeyData := Pressed.KeyData or Longint(KF_ALTDOWN shl 16);
  Message.Result := Ord(DoKeyDown(Pressed));
  Message.CharCode := Pressed.CharCode;
end;

function CONTROL_SURFACE_CLASS.DoKeyDown(var Message: TWMKey): Boolean;
begin
  var Key: Word := Message.CharCode;
  KeyDown(Key, KeyDataToShiftState(Message.KeyData));
  Message.CharCode := Key;
  Result := Key = 0;
end;

procedure CONTROL_SURFACE_CLASS.WMKeyUp(var Message: TWMKeyUp);
begin
  var Key: Word := Message.CharCode;
  KeyUp(Key, KeyDataToShiftState(Message.KeyData));
  Message.CharCode := Key;
end;

procedure CONTROL_SURFACE_CLASS.WMSysKeyUp(var Message: TWMKeyUp);
begin
  WMKeyUp(Message);
  Message.Result := Ord(Message.CharCode = 0);
end;
{$ENDIF}

procedure CONTROL_SURFACE_CLASS.SetIme;
begin
  SetIme(Handle);
end;

procedure CONTROL_SURFACE_CLASS.SetIme(AWindow: HWND);
begin
  if FImeMode = imDontCare then
    Exit;
  var Unused := Point(0, 0);
  var KeyWindow := KeyWindowOf(AWindow, Unused);
  if KeyWindow <> FImeWindow then
    RestoreIme;
  FImeWindow := KeyWindow;
  var Context := HIMC(FImeContext);
  ImeApply(KeyWindow, FImeMode, Context);
  FImeContext := THandle(Context);
end;

procedure CONTROL_SURFACE_CLASS.ResetIme;
begin
  ResetIme(WindowHandle);
end;

procedure CONTROL_SURFACE_CLASS.ResetIme(AWindow: HWND);
begin
  RestoreIme;
end;

{ by the window it was taken off: the control may have left it by now }
procedure CONTROL_SURFACE_CLASS.RestoreIme;
begin
  var Context := HIMC(FImeContext);
  ImeRestore(FImeWindow, Context);
  FImeContext := 0;
  FImeWindow := 0;
end;

procedure CONTROL_SURFACE_CLASS.SetImeMode(AValue: TImeMode);
begin
  if FImeMode = AValue then
    Exit;
  RestoreIme;
  FImeMode := AValue;
  if Focused then
    SetIme;
end;

{ Win32NLSEnableIME of a control without a window: the window drawing it has other controls, so the input method is
  off only while this one has the focus }
procedure CONTROL_SURFACE_CLASS.TurnImeOff(AOff: Boolean);
begin
  FImeOff := AOff;
  if not AOff then
    PutImeBack
  else if Focused then
    TakeImeOff;
end;

procedure CONTROL_SURFACE_CLASS.TakeImeOff;
begin
  if FImeOffWindow <> 0 then
    Exit;
  var Unused := Point(0, 0);
  FImeOffWindow := KeyWindowOf(Handle, Unused);
  FImeOffContext := THandle(ImmAssociateContext(FImeOffWindow, 0));
end;

procedure CONTROL_SURFACE_CLASS.PutImeBack;
begin
  if (FImeOffWindow <> 0) and (FImeOffContext <> 0) then
    ImmAssociateContext(FImeOffWindow, HIMC(FImeOffContext));
  FImeOffWindow := 0;
  FImeOffContext := 0;
end;

procedure CONTROL_SURFACE_CLASS.ImeFocusChanged(AFocused: Boolean);
begin
  if AFocused then
  begin
    SetIme;
    if FImeOff then
      TakeImeOff;
  end
  else
  begin
    PutImeBack;
    ResetIme;
  end;
end;

procedure CONTROL_SURFACE_CLASS.FocusChanged(AFocused: Boolean);
begin
  if AFocused then
  begin
    Perform(CM_ENTER, 0, 0);
    Perform(WM_SETFOCUS, 0, 0);
    ImeFocusChanged(True);
    DoEnter;
  end
  else
  begin
    Perform(CM_EXIT, 0, 0);
    Perform(WM_KILLFOCUS, 0, 0);
    ImeFocusChanged(False);
    DoExit;
  end;
  Invalidate;
end;

{ a container: the focus is on a control inside it }
procedure CONTROL_SURFACE_CLASS.EnteredChanged(AEntered: Boolean);
begin
  if AEntered then
  begin
    Perform(CM_ENTER, 0, 0);
    DoEnter;
  end
  else
  begin
    Perform(CM_EXIT, 0, 0);
    DoExit;
  end;
end;

procedure CONTROL_SURFACE_CLASS.KeyFocusChanged(AFocused: Boolean);
begin
  Perform(if AFocused then WM_SETFOCUS else WM_KILLFOCUS, 0, 0);
  ImeFocusChanged(AFocused);
  Invalidate;
end;

function CONTROL_SURFACE_CLASS.FocusWithoutTabStop: Boolean;
begin
  Result := True;
end;

procedure CONTROL_SURFACE_CLASS.ContextPopup(X, Y: Single; var AHandled: Boolean);
var
  Pos: TPoint;
begin
  if (X < 0) and (Y < 0) then
    Pos := Point(-1, -1)
  else
    Pos := Point(Round(X), Round(Y));
  DoContextPopup(Pos, AHandled);
end;

function CONTROL_SURFACE_CLASS.WantKeys: TWantKeys;
begin
  var Code := Perform(WM_GETDLGCODE, 0, 0);
  Result := [];
  if Code and (DLGC_WANTARROWS or DLGC_WANTALLKEYS) <> 0 then Include(Result, wkArrows);
  { Tab for DLGC_WANTTAB alone, as VCL's CNKeyDown: a memo or a grid that wants all keys still lets Tab go on }
  if Code and DLGC_WANTTAB <> 0 then Include(Result, wkTab);
  if Code and DLGC_WANTALLKEYS <> 0 then Result := Result + [wkEnter, wkEscape];
  { VCL's CNKeyDown asks CM_WANTSPECIALKEY before CM_DIALOGKEY: a control answering it takes the key itself (an
    edit's SpecialKeys, a combo with its list open) - not the default or cancel button }
  if Perform(CM_WANTSPECIALKEY, VK_RETURN, 0) <> 0 then Include(Result, wkEnter);
  if Perform(CM_WANTSPECIALKEY, VK_ESCAPE, 0) <> 0 then Include(Result, wkEscape);
  { Tab for the control that has the focus alone (an edit's eskTab): a grid's cell editor goes to the next cell }
  if Perform(CM_WANTSPECIALKEY, VK_TAB, 0) <> 0 then Include(Result, wkTab);
end;

procedure CONTROL_SURFACE_CLASS.EnabledChanged;
begin
  Perform(CM_ENABLEDCHANGED, 0, 0);
end;

procedure CONTROL_SURFACE_CLASS.VisibleChanged;
begin
  Perform(CM_VISIBLECHANGED, Ord(Visible), 0);
end;

procedure CONTROL_SURFACE_CLASS.ShownChanged;
begin
  Perform(CM_SHOWINGCHANGED, 0, 0);
end;

function CONTROL_SURFACE_CLASS.AcceptsControls: Boolean;
begin
  Result := csAcceptsControls in FControlStyle;
end;

procedure CONTROL_SURFACE_CLASS.Resize;
begin
  {$IFNDEF CONTROL_SURFACE_FORM}
  { VCL: a window that changed size gets WM_SIZE first - controls recompute
    their layout there (TextEditor's visible line count). A form's window
    gets the real one from Windows. Not before the control has a parent: a
    VCL control has no window then (a constructor that sets its size would
    get it before its fields exist) }
  if Assigned(Parent) and not (csDestroying in ComponentState) then
    Perform(WM_SIZE, SIZE_RESTORED, LPARAM(MakeLong(Word(ClientWidth), Word(ClientHeight))));
  {$ENDIF}
  if Assigned(FOnResize) then
    FOnResize(Self);
end;

procedure CONTROL_SURFACE_CLASS.Paint(ACanvas: Vcl.Base.Graphics.TCanvas);
var
  Old: D2D_MATRIX_3X2_F;
begin
  {$IFDEF CONTROL_SURFACE_FORM}
  inherited Paint(ACanvas);
  {$ELSE}
  EnsureWindowCreated;
  {$ENDIF}
  var Target := ACanvas.PlacingTarget;
  if not Assigned(Target) then
    Exit;
  Target.GetTransform(Old);
  { this control's top left at 0, 0 (the platform's canvas works in form
    coordinates through its origin) }
  var Moved := Old;
  Moved.dx := Old.dx + ACanvas.OriginX * Old.m11;
  Moved.dy := Old.dy + ACanvas.OriginY * Old.m22;
  Target.SetTransform(Moved);
  var Clip := Default(D2D_RECT_F);
  Clip.right := inherited Width;
  Clip.bottom := inherited Height;
  Target.PushAxisAlignedClip(Clip, D2D1_ANTIALIAS_MODE_ALIASED);
  { a control painted while another paints (the ground DrawParentBackground asks for) gives the frame back }
  var OuterPaint := FPaintTarget;
  var OuterDC: HDC;
  var OuterFrame := Vcl.Graphics.PaintFrameNow(OuterDC);
  FPaintTarget := Target;
  { the control's Canvas.Handle stands for this frame while it paints }
  GetCanvas;
  var FrameDC := FCanvasGround.Context;
  Vcl.Graphics.SetPaintFrame(FrameDC, Target);
  { as in Delphi Paint begins on the painting's device context, whatever Handle was set to before, and leaves none }
  var ContextBefore := TDrawnCanvas(FCanvas).BeginContext(FrameDC);
  { and what is drawn on it goes onto the frame }
  var OuterPainting: TPaintingFrame;
  FCanvasGround.BeginFrame(Target, Moved, inherited Width, inherited Height, CanvasOpacity, OuterPainting);
  try
    PaintWindow(0);
  finally
    FCanvasGround.EndFrame(OuterPainting);
    TDrawnCanvas(FCanvas).EndContext(ContextBefore);
    if OuterPaint = nil then
      FCanvas.Handle := 0;
    Vcl.Graphics.SetPaintFrame(OuterDC, OuterFrame);
    FPaintTarget := OuterPaint;
    Target.PopAxisAlignedClip;
    Target.SetTransform(Old);
  end;
end;

function CONTROL_SURFACE_CLASS.AlignRect: TRectF;
begin
  var R := Rect(0, 0, Round(inherited Width), Round(inherited Height));
  AdjustClientRect(R);
  { Padding: the space kept free inside, around the aligned children }
  Result := Types.RectF(R.Left + FPadding.Left, R.Top + FPadding.Top, R.Right - FPadding.Right,
    R.Bottom - FPadding.Bottom);
end;

function CONTROL_SURFACE_CLASS.AlignMargins: TRectF;
begin
  Result := Default(TRectF);
  if FAlignWithMargins and Assigned(FMargins) then
  begin
    Result.Left := FMargins.Left;
    Result.Top := FMargins.Top;
    Result.Right := FMargins.Right;
    Result.Bottom := FMargins.Bottom;
  end;
end;

procedure CONTROL_SURFACE_CLASS.LayoutChildren;
begin
  if FAlignLevel > 0 then
    Exit;
  if FInAlign then
  begin
    inherited LayoutChildren;
    Exit;
  end;
  FInAlign := True;
  Include(FControlState, csAligning);
  try
    var R := Rect(0, 0, Round(inherited Width), Round(inherited Height));
    AdjustClientRect(R);
    AlignControls(nil, R);
  finally
    Exclude(FControlState, csAligning);
    FInAlign := False;
  end;
end;

procedure CONTROL_SURFACE_CLASS.AssignMargins(AValue: TMargins);
begin
  FMargins.Assign(AValue);
end;

procedure CONTROL_SURFACE_CLASS.AssignPadding(AValue: TPadding);
begin
  FPadding.Assign(AValue);
end;

procedure CONTROL_SURFACE_CLASS.SpacingChanged(Sender: TObject);
begin
  if Assigned(Parent) then
    Parent.Realign;
  Realign;
end;

{$IFNDEF CONTROL_SURFACE_FORM}
procedure CONTROL_SURFACE_CLASS.SetConstraints(AValue: TSizeConstraints);
begin
  FConstraints.Assign(AValue);
end;

{$ENDIF}
procedure CONTROL_SURFACE_CLASS.SetAlignWithMargins(AValue: Boolean);
begin
  if FAlignWithMargins <> AValue then
  begin
    FAlignWithMargins := AValue;
    SpacingChanged(Self);
  end;
end;

procedure CONTROL_SURFACE_CLASS.AdjustClientRect(var Rect: TRect);
begin
  Rect.Inflate(-FBorderWidth, -FBorderWidth);
end;

{ a form's: its own (in a designer's area the typed place, not where it is drawn) }
function CONTROL_SURFACE_CLASS.GetLeftI: Integer;
begin
  Result := Round({$IFDEF CONTROL_SURFACE_FORM}Vcl.Base.Forms.TForm{$ELSE}Vcl.Base.Controls.TControl{$ENDIF}(Self).Left);
end;

procedure CONTROL_SURFACE_CLASS.SetLeftI(AValue: Integer);
begin
  {$IFDEF CONTROL_SURFACE_FORM}Vcl.Base.Forms.TForm{$ELSE}Vcl.Base.Controls.TControl{$ENDIF}(Self).Left := AValue;
end;

{ a form's: its own (in a designer's area the typed place, not where it is drawn) }
function CONTROL_SURFACE_CLASS.GetTopI: Integer;
begin
  Result := Round({$IFDEF CONTROL_SURFACE_FORM}Vcl.Base.Forms.TForm{$ELSE}Vcl.Base.Controls.TControl{$ENDIF}(Self).Top);
end;

procedure CONTROL_SURFACE_CLASS.SetTopI(AValue: Integer);
begin
  {$IFDEF CONTROL_SURFACE_FORM}Vcl.Base.Forms.TForm{$ELSE}Vcl.Base.Controls.TControl{$ENDIF}(Self).Top := AValue;
end;

function CONTROL_SURFACE_CLASS.GetWidthI: Integer;
begin
  Result := Vcl.Base.Controls.TControl(Self).Width;
end;

procedure CONTROL_SURFACE_CLASS.SetWidthI(AValue: Integer);
begin
  Vcl.Base.Controls.TControl(Self).Width := AValue;
end;

function CONTROL_SURFACE_CLASS.GetHeightI: Integer;
begin
  Result := Vcl.Base.Controls.TControl(Self).Height;
end;

procedure CONTROL_SURFACE_CLASS.SetHeightI(AValue: Integer);
begin
  Vcl.Base.Controls.TControl(Self).Height := AValue;
end;

procedure CONTROL_SURFACE_CLASS.SetBorderWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FBorderWidth <> AValue then
  begin
    FBorderWidth := AValue;
    LayoutChildren;
    Invalidate;
  end;
end;

procedure CONTROL_SURFACE_CLASS.SetPopupMenu(AValue: TComponent);
begin
  if FPopupMenu = AValue then
    Exit;

  if Assigned(FPopupMenu) then
    FPopupMenu.RemoveFreeNotification(Self);
  FPopupMenu := AValue;
  if Assigned(FPopupMenu) then
    FPopupMenu.FreeNotification(Self);
end;

procedure CONTROL_SURFACE_CLASS.AlignControls(AControl: Vcl.Base.Controls.TControl; var Rect: TRect);
begin
  { re-enters LayoutChildren, which (FInAlign) runs the platform's layout }
  if FInAlign then
    LayoutChildren
  else
  begin
    FInAlign := True;
    try
      LayoutChildren;
    finally
      FInAlign := False;
    end;
  end;
end;

procedure CONTROL_SURFACE_CLASS.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Assigned(FOnMouseDown) then
    FOnMouseDown(Self, Button, Shift, X, Y);
end;

procedure CONTROL_SURFACE_CLASS.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Assigned(FOnMouseUp) then
    FOnMouseUp(Self, Button, Shift, X, Y);
end;

procedure CONTROL_SURFACE_CLASS.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  if Assigned(FOnMouseMove) then
    FOnMouseMove(Self, Shift, X, Y);
end;

procedure CONTROL_SURFACE_CLASS.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Assigned(FOnKeyDown) then
    FOnKeyDown(Self, Key, Shift);
end;

procedure CONTROL_SURFACE_CLASS.KeyUp(var Key: Word; Shift: TShiftState);
begin
  if Assigned(FOnKeyUp) then
    FOnKeyUp(Self, Key, Shift);
end;

procedure CONTROL_SURFACE_CLASS.KeyPress(var Key: Char);
begin
  if Assigned(FOnKeyPress) then
    FOnKeyPress(Self, Key);
end;

procedure CONTROL_SURFACE_CLASS.Click;
begin
  { the control's own OnClick, unless it is only the action's OnExecute
    copied there: then the action runs (its list, then OnExecute) }
  {$IFNDEF CONTROL_SURFACE_FORM}
  if Assigned(FActionLink) and FActionLink.IsOnExecuteLinked then
    FActionLink.Execute(Self)
  else
  {$ENDIF}
  if Assigned(FOnClick) then
    FOnClick(Self);
end;

procedure CONTROL_SURFACE_CLASS.DblClick;
begin
  if Assigned(FOnDblClick) then
    FOnDblClick(Self);
end;

procedure CONTROL_SURFACE_CLASS.DoEnter;
begin
  if Assigned(FOnEnter) then
    FOnEnter(Self);
end;

procedure CONTROL_SURFACE_CLASS.DoExit;
begin
  WriteValue;
  if Assigned(FOnExit) then
    FOnExit(Self);
end;

function CONTROL_SURFACE_CLASS.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := False;
  if Assigned(FOnMouseWheel) then
    FOnMouseWheel(Self, Shift, WheelDelta, MousePos, Result);
  { VCL: what OnMouseWheel left, a whole notch (WHEEL_DELTA, 120) at a time, to OnMouseWheelDown / OnMouseWheelUp }
  if not Result then
  begin
    Inc(FWheelAccumulator, WheelDelta);
    while Abs(FWheelAccumulator) >= 120 do
    begin
      var TowardsUser := FWheelAccumulator < 0;
      FWheelAccumulator := Abs(FWheelAccumulator) - 120;
      if TowardsUser then
      begin
        if FWheelAccumulator <> 0 then
          FWheelAccumulator := -FWheelAccumulator;
        Result := DoMouseWheelDown(Shift, MousePos);
      end
      else
        Result := DoMouseWheelUp(Shift, MousePos);
    end;
  end;
end;

function CONTROL_SURFACE_CLASS.DoMouseWheelDown(Shift: TShiftState; MousePos: TPoint): Boolean;
begin
  Result := False;
  if Assigned(FOnMouseWheelDown) then
    FOnMouseWheelDown(Self, Shift, MousePos, Result);
end;

function CONTROL_SURFACE_CLASS.DoMouseWheelUp(Shift: TShiftState; MousePos: TPoint): Boolean;
begin
  Result := False;
  if Assigned(FOnMouseWheelUp) then
    FOnMouseWheelUp(Self, Shift, MousePos, Result);
end;

procedure CONTROL_SURFACE_CLASS.DoContextPopup(MousePos: TPoint; var Handled: Boolean);
begin
  if Assigned(FOnContextPopup) then
    FOnContextPopup(Self, MousePos, Handled);
end;

procedure CONTROL_SURFACE_CLASS.ChildInserted(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;
  if not (csDestroying in ComponentState) then
  begin
    Perform(CM_CONTROLLISTCHANGE, WPARAM(AChild), 1);
    Perform(CM_CONTROLCHANGE, WPARAM(AChild), 1);
  end;
end;

procedure CONTROL_SURFACE_CLASS.ChildRemoved(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;
  if not (csDestroying in ComponentState) then
  begin
    Perform(CM_CONTROLCHANGE, WPARAM(AChild), 0);
    Perform(CM_CONTROLLISTCHANGE, WPARAM(AChild), 0);
  end;
end;

procedure CONTROL_SURFACE_CLASS.Paint;
begin
end;

procedure CONTROL_SURFACE_CLASS.PaintWindow(DC: HDC);
begin
  { Direct2D and Canvas in Paint go onto the frame as they come; a class that asks for a bitmap of its own
    (PaintsWithGdi) paints on that }
  if (DC = 0) and Assigned(FPaintTarget) and PaintsWithGdi then
  begin
    PaintGdiOnTarget;
    Exit;
  end;

  if DC = 0 then
  begin
    Paint;
    Exit;
  end;

  var PaintCanvas := GetCanvas;
  var ContextBefore := TDrawnCanvas(PaintCanvas).BeginContext(DC);
  try
    Paint;
  finally
    TDrawnCanvas(PaintCanvas).EndContext(ContextBefore);
  end;
end;

{$IFNDEF CONTROL_SURFACE_FORM}
procedure CONTROL_SURFACE_CLASS.PaintHandler(var Message: TWMPaint);
begin
  if Message.DC <> 0 then
  begin
    { asked for the painting: PaintGdiOnTarget need not do it. Its DC is Canvas's already; another one is the
      handler's own buffer }
    var IsCanvas := Message.DC = FPaintDC;
    FPaintDC := 0;
    if IsCanvas then
      Paint
    else
      PaintWindow(Message.DC);
  end
  else
    { sent by code: the frame paints it }
    Invalidate;
  Message.Result := 0;
end;

procedure CONTROL_SURFACE_CLASS.WMPaint(var Message: TWMPaint);
begin
  PaintHandler(Message);
end;
{$ENDIF}

function CONTROL_SURFACE_CLASS.PaintsWithGdi: Boolean;
begin
  Result := False;
end;

procedure CONTROL_SURFACE_CLASS.PaintGdiOnTarget;
begin
  var PaintWidth := ClientWidth;
  var PaintHeight := ClientHeight;
  if (PaintWidth <= 0) or (PaintHeight <= 0) then
    Exit;
  var Info := Default(TBitmapInfo);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := PaintWidth;
  Info.bmiHeader.biHeight := -PaintHeight;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;
  var Bits: Pointer := nil;
  var Dib := CreateDIBSection(0, Info, DIB_RGB_COLORS, Bits, 0, 0);
  if Dib = 0 then
    Exit;
  var MemoryDC := CreateCompatibleDC(0);
  var OldBitmap := SelectObject(MemoryDC, Dib);
  try
    var PaintCanvas := GetCanvas;
    var ContextBefore := TDrawnCanvas(PaintCanvas).BeginContext(MemoryDC);
    try
{$IFNDEF CONTROL_SURFACE_FORM}
      FPaintDC := MemoryDC;
      Perform(WM_PAINT, WPARAM(MemoryDC), 0);
      { a handler that paints on a window of its own (BeginPaint) reached nothing: the picture is Paint's }
      if FPaintDC <> 0 then
        Paint;
{$ELSE}
      Paint;
{$ENDIF}
    finally
{$IFNDEF CONTROL_SURFACE_FORM}
      FPaintDC := 0;
{$ENDIF}
      TDrawnCanvas(PaintCanvas).EndContext(ContextBefore);
    end;
    GdiFlush;
    { GDI leaves the alpha byte 0: the bitmap ignores it }
    var Properties := Default(D2D1_BITMAP_PROPERTIES);
    Properties.pixelFormat.format := DXGI_FORMAT(87) { DXGI_FORMAT_B8G8R8A8_UNORM };
    Properties.pixelFormat.alphaMode := D2D1_ALPHA_MODE_IGNORE;
    Properties.dpiX := 96;
    Properties.dpiY := 96;
    var Size := Default(D2D_SIZE_U);
    Size.width := PaintWidth;
    Size.height := PaintHeight;
    var Bitmap: ID2D1Bitmap := nil;
    if Succeeded(FPaintTarget.CreateBitmap(Size, Bits, PaintWidth * 4, Properties, Bitmap)) then
    begin
      var Destination := Default(D2D_RECT_F);
      Destination.right := PaintWidth;
      Destination.bottom := PaintHeight;
      FrameTouched := True;
      FPaintTarget.DrawBitmap(Bitmap, @Destination);
    end;
  finally
    SelectObject(MemoryDC, OldBitmap);
    DeleteDC(MemoryDC);
    DeleteObject(Dib);
  end;
end;

procedure CONTROL_SURFACE_CLASS.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  ChangeScale(M, D);
end;

procedure CONTROL_SURFACE_CLASS.ChangeScale(M, D: Integer);
begin
end;

{$ENDIF}
