unit Vcl.Designer;

{ The form designer: what an IDE puts on a form open in design mode
  (Form.Designer := TFormDesigner.Create(Form, its form file text)).

  - a click selects the component under it (the one the form owns: a
    control's inner parts select the control); a drag moves it, the square
    at its bottom right resizes it, both on a grid (Grid, 4 by default)
  - the arrow keys move the selection by one unit (Shift: resize), Delete
    removes it
  - AddControl puts a new component on the form, named after its class
    (Button1, Button2, ...)
  - a component the form's base forms (or its constructor) make is
    inherited: it is marked, and it cannot be deleted
  - Save gives the form file as the platform writes it (Vcl.FormFile:
    only what differs, deterministic, the original's comments kept): move one
    control and one line changes
  - the controls get no input in design mode: their event handlers do not
    run (Vcl.Base.Controls routes it to the designer)

  Colors are the designer's own marks, not the application's CSS. }

interface

uses
  SysUtils, Classes, Math, TypInfo, Win32.Foundation, Win32.UI.WindowsAndMessaging, Win32.UI.Input.KeyboardAndMouse,
  Win32.Graphics.Gdi, Win32.Macros, Vcl.Styles, Vcl.Base.Graphics, Vcl.Base.Controls, Vcl.FormFile, Vcl.FormFile.Design, Vcl.Commands, Vcl.Clipbrd, Vcl.Base.Forms, Vcl.Svg;

type
  TDesignDrag = (ddNone, ddMove, ddResize, ddPlace, ddBand);
  { the host's answer for an inner element (a toolbar's button) of AControl at X, Y (the control's own units): nil when
    there is none }
  TDesignItemAtEvent = function(ASender: TObject; AControl: TControl; AX, AY: Single): TObject of object;
  { where an inner element is in its control (the control's own units) }
  TDesignItemRectEvent = function(ASender: TObject; AControl: TControl; AItem: TObject; out ALeft, ATop, AWidth,
    AHeight: Single): Boolean of object;
  { the wheel over the designed form: its host scrolls (Shift: across) }
  TDesignWheelEvent = procedure(ADelta: Integer; AShift: Boolean) of object;
  { the right button let go on the form: the host's menu at that screen point }
  TDesignContextEvent = procedure(AScreenX, AScreenY: Integer) of object;
  { Edit | Align: to the first selected one (Delphi) }
  TDesignAlign = (daLefts, daCenters, daRights, daTops, daMiddles, daBottoms,
    { Delphi's Align dialog's others: equal gaps between them, the middle of the parent }
    daSpaceAcross, daSpaceDown, daCenterInWindowAcross, daCenterInWindowDown);
  { Edit | Size: the selection's widths or heights to the smallest or the largest }
  TDesignSize = (dsWidthSmallest, dsWidthLargest, dsHeightSmallest, dsHeightLargest);

  TFormDesigner = class;
  TComponentTile = class;
  { a class the user has put on the form with a click (PlaceClass) }
  TDesignPlacedEvent = procedure(Sender: TObject; AClass: TClass) of object;
  { the data links between non-visual components: none, always, or the ones of the query or table selected }
  TLinkMode = (lmNone, lmAlways, lmSelected);
  TLinkVisit = reference to procedure(AFrom, ATo: TComponentTile; AKind: Integer);

  { the first rows a data component returns, for a look at design time }
  TDataPreview = record
    Columns: TArray<string>;
    Rows: TArray<TArray<string>>;
    { there are rows after these }
    More: Boolean;
  end;

  { AValues: name=text for parameters ('' null), nil the design's; ABaseFolder: where relative files are }
  TDataPreviewProc = function(AComponent: TComponent; const ABaseFolder: string; AValues: TStrings;
    AMaxRows: Integer): TDataPreview;

  { a verb's menu item as PrepareItem sets it (Delphi's TMenuItem there): greyed, checked, with items of its own }
  TVerbItem = class
  private
    FItems: array of TVerbItem;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TVerbItem;
  public
    Caption: string;
    Enabled: Boolean;
    Checked: Boolean;
    { a sub item's action (the verb's own item runs ExecuteVerb) }
    OnClick: TProc;
    constructor Create(const ACaption: string; AOnClick: TProc = nil);
    destructor Destroy; override;
    { a sub item, owned by this one }
    function Add(const ACaption: string; AOnClick: TProc = nil): TVerbItem;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TVerbItem read GetItem; default;
  end;

  { Delphi's TComponentEditor: a designed component's verbs (the top of the designer's menu) and what a
    double click does (Edit: the first verb) }
  TComponentEditor = class
  private
    FComponent: TComponent;
    FDesigner: TFormDesigner;
  public
    constructor Create(AComponent: TComponent; ADesigner: TFormDesigner); virtual;
    function GetVerbCount: Integer; virtual;
    function GetVerb(AIndex: Integer): string; virtual;
    { the icon of the verb's button on the designer's bar (an icon of Vcl.Svg's); the verb's text is its hint }
    function GetVerbIcon(AIndex: Integer): string; virtual;
    procedure ExecuteVerb(AIndex: Integer); virtual;
    { the verb's menu item before the menu shows (Delphi's): AItem.Caption is GetVerb's }
    procedure PrepareItem(AIndex: Integer; AItem: TVerbItem); virtual;
    procedure Edit; virtual;
    { the component was just put on the form (from the palette, by a command, by a design tool): the values a new one
      starts with. It has its name and its place. Not called for one read from a form file, pasted, or made in code }
    procedure InitNewComponent; virtual;
    { Adds to AUnits the units the program needs for what this component holds, beside its class's own: the IDE puts
      them into the form unit's uses (Delphi: ISelectionEditor.RequiresUnits) }
    procedure RequiresUnits(AUnits: TStrings); virtual;
    property Component: TComponent read FComponent;
    property Designer: TFormDesigner read FDesigner;
  end;
  TComponentEditorClass = class of TComponentEditor;

  { Delphi's TDefaultEditor: a double click makes the default event's handler (the verbs stay in the menu). An
    editor with verbs of its own that keeps the double click descends from this one; DefaultEventName picks
    another event }
  TDefaultEditor = class(TComponentEditor)
  public
    { the first of OnClick, OnChange, OnCreate, OnShow the component has as a TNotifyEvent, else its first
      published TNotifyEvent (a timer's OnTimer); '' none }
    function DefaultEventName: string; virtual;
    procedure Edit; override;
  end;

  { the host opens the editor of a component's property (a collection's, a string list's) }
  TEditDesignPropertyEvent = procedure(Sender: TObject; AComponent: TComponent; const APropertyName: string) of object;

  { the host makes (or goes to) a component's event handler }
  TCreateEventHandlerEvent = procedure(Sender: TObject; AComponent: TComponent; const AEventName: string) of object;
  { references of pasted components the form has nothing for ("DataSource = Orders"): they were left out }
  TDroppedReferencesEvent = procedure(ASender: TObject; const AReferences: TArray<string>) of object;

  { a non-visual component on the design surface (Delphi's 28 x 28 icon): the designer's own control, never in
    the form file; where it is goes to the component's DesignInfo (low word left, high word top, as Delphi) }
  TComponentTile = class(TControl)
  private
    FComponent: TComponent;
    { the palette's icon of its class (FormClassIcon: the default picture when none is registered) }
    FIcon: TSvgIcon;
    FDimmed: Boolean;
    FMatched: Boolean;
  protected
    { its component freed by another than the designer (its owner, a component editor): the tile lets go of it }
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor CreateFor(AComponent: TComponent);
    { its size is fixed (the icon's): only where it is can change - by the mouse, the keys, the inspector or the form file }
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Single); override;
    destructor Destroy; override;
    procedure Paint(ACanvas: TCanvas); override;
    property Component: TComponent read FComponent;
    property Icon: TSvgIcon read FIcon;
    { a find is on: this tile does not match (shown faint) / matches (its name emphasized) }
    property Dimmed: Boolean read FDimmed write FDimmed;
    property Matched: Boolean read FMatched write FMatched;
  end;

  { a component and the name its handlers are kept under }
  TNamedComponent = record
    Component: TComponent;
    Name: string;
  end;

  TFormDesigner = class(TDesigner)
  private
    { the components as the last change left them: one with another name now was renamed }
    FNamed: TArray<TNamedComponent>;
    FOnDroppedReferences: TDroppedReferencesEvent;
    FForm: TWinControl;
    FOriginal: string;
    FSelected: TControl;
    FDrag: TDesignDrag;
    FDragMoved: Boolean;
    FDragX, FDragY: Single;
    FPlaceX, FPlaceY: Single;
    { the size handle being dragged: 0 top-left, then clockwise to 7 left }
    FHandle: Integer;
    FGridVisible: Boolean;
    FMarkText: string;
    FLinkMode: TLinkMode;
    FBaseFolder: string;
    FSnapLines: Boolean;
    FLocked: Boolean;
    { the guides to draw while moving or sizing: x1, y1, x2, y2 in the form's units }
    FGuides: TArray<Single>;
    { the text baseline line that holds now (x1, y, x2, y): Delphi's other colour }
    FBaselineGuide: TArray<Single>;
    FOnWheel: TDesignWheelEvent;
    FOnContextMenu: TDesignContextEvent;
    FStartLeft, FStartTop, FStartWidth, FStartHeight: Single;
    FInherited: TStringList;
    FBatch: Integer;
    FBatchChanged: Boolean;
    FGrid: Single;
    FOnChange: TNotifyEvent;
    FDesigned: TDesignedForm;
    FOnSelect: TNotifyEvent;
    FOnDefaultAction: TNotifyEvent;
    FOnCreateEvent: TCreateEventHandlerEvent;
    FOnQuickEdit: TNotifyEvent;
    FOnEditProperty: TEditDesignPropertyEvent;
    FOnItemAt: TDesignItemAtEvent;
    FOnItemRect: TDesignItemRectEvent;
    FMarkedNames: TArray<string>;
    { an inner element selected (a toolbar button): the inspector shows it, Delete takes it out }
    FSelectedItem: TObject;
    FItemOwner: TControl;
    FPlaceClass: TComponentClass;
    FOnPlaceClassChange: TNotifyEvent;
    FOnPlaced: TDesignPlacedEvent;
    FTiles: TList;
    FShowNonVisual: Boolean;
    { the selection beyond FSelected (Shift+click, a band): moved and deleted with it }
    FExtra: TList;
    FExtraStarts: TArray<Single>;
    { the handlers of the components renamed since go under their new names }
    procedure FollowRenames;
    { the handlers of components that are gone: a new one of that name would take them }
    procedure DropLostEvents;
    { a container of it is selected too: it goes where that goes }
    function MovesWithParent(AControl: TControl): Boolean;
    { the components of AOrder in this order, on the places they have among the form's; the others stay }
    procedure ReorderComponents(const AOrder: TArray<TComponent>);
    { the selection before or behind the others beside it, in the form file too (its order is the drawing order); the
      tab order stays as it is }
    procedure RestackSelection(AToFront: Boolean);
    procedure RestackIn(AParent: TControl; AToFront: Boolean);
    procedure SetMarkText(const AValue: string);
    procedure SetLinkMode(AValue: TLinkMode);
    procedure PaintLinks(ACanvas: TCanvas);
    function LinkPoints(AFrom, ATo: TComponentTile): TArray<Single>;
    procedure EnumLinks(const AVisit: TLinkVisit);
    procedure PaintLink(ACanvas: TCanvas; AFrom, ATo: TComponentTile; ADashed: Boolean);
    procedure SetLocked(AValue: Boolean);
    procedure SetShowNonVisual(AValue: Boolean);
    procedure SetMarkedNames(const AValue: TArray<string>);
    procedure SetPlaceClass(AValue: TComponentClass);
    function GetSelectionCount: Integer;
    function GetSelection(AIndex: Integer): TControl;
    { a drag given up (Esc): everything where it started }
    procedure CancelDrag;
    { the innermost container (or the form) at X, Y, the selection and what is inside it left out }
    function ContainerAt(X, Y: Single): TControl;
    { a moved selection dropped over another container: into it, where it was on the screen }
    procedure Reparent(ATarget: TControl);
    { AControl into the cell of its container at X, Y of the form (IDesignCells); False: its container has no cells }
    function PlaceInCell(AControl: TControl; X, Y: Single): Boolean;
    { a control of AClass may go into AContainer (IDesignLayout) }
    function MayHold(AContainer: TControl; AClass: TClass): Boolean;
    { the edges of the selected control a handle may move: its container works out the others }
    function SizeEdges: TAnchors;
    { the size handle AIndex is there: every edge it moves may be moved }
    function HandleShown(AIndex: Integer): Boolean;
    { the selection back into the cells it has: moved or sized by a key, the inspector, an alignment }
    procedure KeepInCells;
    { the edges of the control at ALeft, ATop (in its parent) within SnapDistance of a sibling's edge go
      onto it (Delphi's snap lines); AMoveX/AMoveY: which edges may move (a resize moves one) }
    procedure SnapToSiblings(AControl: TControl; var ALeft, ATop, AWidth, AHeight: Single; AMoveLeft, AMoveTop,
      AMoveRight, AMoveBottom: Boolean);
    function Snap(AValue: Single): Single;
    { the component the form owns that holds AControl (the form itself at last) }
    function DesignedControl(AControl: TControl): TControl;
    { what the controls put in AContainer have for their parent: itself, or its part for them (a TContentPanel's Content) }
    function ChildHolder(AContainer: TControl): TControl;
    function OnHandle(X, Y: Single): Boolean;
    function OnQuickEditButton(X, Y: Single): Boolean;
    { the size handle at X, Y (-1: none): 0 top-left, 1 top, 2 top-right, 3 right, 4 bottom-right,
      5 bottom, 6 bottom-left, 7 left }
    function HandleAt(X, Y: Single): Integer;
    procedure HandlePoint(AIndex: Integer; out X, Y: Single);
    procedure NotifyChange;
    { the first values of a component just put on, from its editor }
    procedure InitPlaced(AComponent: TComponent);
    function ItemSelectedStillThere: Boolean;
  public
    { AOriginal: the form file text the form was loaded from (its comments are kept) }
    constructor Create(AForm: TWinControl; const AOriginal: string = '');
    { a form a design host opened without its class (Vcl.FormFile.TDesignedForm:
      an IDE): its inherited components and its Save }
    constructor CreateDesigned(ADesigned: TDesignedForm);
    destructor Destroy; override;
    function IsDesignMsg(AForm: TWinControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean; override;
    procedure PaintOverlay(AForm: TWinControl; ACanvas: TCanvas); override;
    { Delphi's design grid: dots on the form and in its containers }
    procedure PaintBackground(AControl: TControl; ACanvas: TCanvas); override;
    { a dotted frame }
    procedure PaintDesignFrame(AControl: TControl; ACanvas: TCanvas); override;
    procedure Modified; override;
    { Holds back the change notice until the matching EndChange, so that a command made of several edits is one step
      of Undo. Calls may be nested }
    procedure BeginChange;
    { ends BeginChange; the last one gives the notice if anything changed }
    procedure EndChange;
    function GetRoot: TComponent; override;
    function IsInheritedComponent(AComponent: TComponent): Boolean; override;
    function Dragging: Boolean; override;
    procedure Select(AControl: TControl);
    { a component selected by itself: a control, or a non-visual one's tile }
    procedure SelectComponent(AComponent: TComponent);
    { Shift+click: in or out of the selection (the form itself never joins one) }
    procedure ToggleSelection(AControl: TControl);
    function IsSelected(AControl: TControl): Boolean;
    property SelectionCount: Integer read GetSelectionCount;
    property Selection[AIndex: Integer]: TControl read GetSelection;
    { a new component of AClass on AParent (the form when nil), at X, Y }
    function AddControl(AClass: TControlClass; AParent: TControl; X, Y: Single): TControl;
    { the same with X, Y on the form, not in AParent }
    function AddControlAt(AClass: TControlClass; AParent: TControl; X, Y: Single): TControl;
    { a non-visual component (owned by the form, named as Delphi: Timer1) and its tile at X, Y; the tile selected }
    function AddComponent(AClass: TComponentClass; X, Y: Single): TComponent;
    { the component a selected control stands for: a tile's component, else the control itself }
    function ComponentOf(AControl: TControl): TComponent;
    { the tiles again for the form's non-visual components (after its text was loaded anew) }
    procedure RefreshTiles;
    function TileOf(AComponent: TComponent): TComponentTile;
    { the form's non-visual components in the order they are created (and written), and that order changed
      (Delphi's Creation Order) }
    function NonVisualComponents: TArray<TComponent>;
    { the form's components whose name, or published Description, holds AText (case ignored), in creation order;
      none for '' }
    function FindComponents(const AText: string): TArray<TComponent>;
    { The non-visual components in order: the databases in the first row; then each dataset with its data source
      beside it, its detail datasets (the ones whose MasterSource is its source) under it, a step in; the data
      sources and the components that go with none after. A long list goes on in a second column. The form grows
      to hold them. How many were moved. }
    function ArrangeNonVisual: Integer;
    procedure SetCreationOrder(const AOrder: TArray<TComponent>);
    { False when nothing is selected or it is inherited }
    function DeleteSelected: Boolean;
    { AChange deletes or moves items of ACollection: the handlers, kept by the items' places, stay with their items }
    procedure ChangeCollection(ACollection: TCollection; const AChange: TProc);
    { the container at X, Y that takes a control of AClass, nil the form itself }
    function ContainerFor(X, Y: Single; AClass: TClass): TControl;
    function IsInherited(AComponent: TComponent): Boolean;
    procedure MoveSelected(ADeltaX, ADeltaY: Single);
    { a key in the design window, as Delphi: an arrow selects the neighbour that way, Ctrl+arrow moves
      one pixel, Shift+arrow sizes, Ctrl+Shift+arrow moves a grid step; Esc selects the parent, Tab
      the next component (Shift+Tab the one before), Delete deletes; anything else is a shortcut }
    procedure KeyDown(AKey: Word; AShift, ACtrl, AAlt: Boolean);
    { the nearest component beside the selection in a direction, on the same parent }
    procedure SelectNeighbour(ADeltaX, ADeltaY: Integer);
    procedure SelectNext(AForward: Boolean);
    procedure AlignSelection(AHow: TDesignAlign);
    procedure SizeSelection(AHow: TDesignSize);
    { the selection's width and height set (0: unchanged; Delphi's Size dialog's "Width:"/"Height:") }
    procedure SizeSelectionTo(AWidth, AHeight: Single);
    { the selection's - else the form's controls' - places and sizes by APercent (Delphi's Scale) }
    procedure ScaleSelection(APercent: Integer);
    { mirrored left to right inside their parents: the form's controls (AAll) or the selected ones }
    procedure FlipChildren(AAll: Boolean);
    { Edit | Align to Grid, Bring to Front, Send to Back: the whole selection }
    procedure AlignSelectionToGrid;
    procedure BringSelectionToFront;
    procedure SendSelectionToBack;
    procedure ResizeSelected(ADeltaX, ADeltaY: Single);
    { the form file now }
    function Save: string;
    { Delphi's clipboard, as form text: the selection (with what is inside it) as a form file whose
      components are the copied ones; '' when nothing (or the form) is selected }
    function SelectionText: string;
    procedure CopySelection;
    procedure CutSelection;
    { components from form text (SelectionText's, from any form): into the selected container, else the
      form; names made unique, placed a little lower right when the spot is taken; False: not form text
      (nothing changes) }
    function PasteText(const AText: string): Boolean;
    procedure PasteSelection;
    property Form: TWinControl read FForm;
    property Selected: TControl read FSelected;
    property Grid: Single read FGrid write FGrid;
    { the grid's dots shown (Delphi: Display grid) }
    property GridVisible: Boolean read FGridVisible write FGridVisible;
    { the host's folder for the design's relative file names (a project's); '' none }
    property BaseFolder: string read FBaseFolder write FBaseFolder;
    { Delphi's snap lines: edges meet siblings' edges while moving or sizing (on by default) }
    property SnapLines: Boolean read FSnapLines write FSnapLines;
    { Delphi's Lock Controls: nothing moves or changes size by the mouse, the keys or the Edit menu's commands }
    property Locked: Boolean read FLocked write SetLocked;
    { the non-visual components' tiles shown (Delphi's Hide Non-Visual Components when off) }
    property ShowNonVisual: Boolean read FShowNonVisual write SetShowNonVisual;
    { the text a find is looking for ('' none): the non-visual components that do not contain it are shown faint, the
      ones that do have their name emphasized }
    property MarkText: string read FMarkText write SetMarkText;
    { the data links between the non-visual components: database -> query -> data source, and a master's data source
      -> its detail query (dashed) }
    property LinkMode: TLinkMode read FLinkMode write SetLinkMode;
    { the link at a point of the form (within a few pixels): its kind (0 Database, 1 DataSet, 2 MasterSource: the master
      -> detail) and the components it joins, from the data's source to its receiver }
    function LinkAt(AX, AY: Single; out AKind: Integer; out AFrom, ATo: TComponent): Boolean;
    property OnWheel: TDesignWheelEvent read FOnWheel write FOnWheel;
    { Delphi's designer menu: the right button picks what is under it (keeping a selection it is in) }
    property OnContextMenu: TDesignContextEvent read FOnContextMenu write FOnContextMenu;
    { the form changed (moved, resized, added, deleted) }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { the selection changed (an object inspector follows it) }
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
    { a double click on a component: the host's default action (Delphi: its default event's handler) }
    property OnDefaultAction: TNotifyEvent read FOnDefaultAction write FOnDefaultAction;
    { TDefaultEditor's (or an editor's own) event handler: the host writes it into the form's unit }
    procedure CreateEventHandler(AComponent: TComponent; const AEventName: string);
    property OnCreateEvent: TCreateEventHandlerEvent read FOnCreateEvent write FOnCreateEvent;
    property OnDroppedReferences: TDroppedReferencesEvent read FOnDroppedReferences write FOnDroppedReferences;
    { the quick edit button beside the one selected component (Delphi's Quick Edit): its place in the form's
      units; False when there is none (nothing or the form selected, several, no host for it) }
    function QuickEditRect(out ALeft, ATop, ASize: Single): Boolean;
    property OnQuickEdit: TNotifyEvent read FOnQuickEdit write FOnQuickEdit;
    { the components (the form too) with a small mark at their corner: something is to be said of them }
    property MarkedNames: TArray<string> read FMarkedNames write SetMarkedNames;
    { an editor's verb for a property: the host's collection or string list editor }
    procedure EditProperty(AComponent: TComponent; const APropertyName: string);
    property OnEditProperty: TEditDesignPropertyEvent read FOnEditProperty write FOnEditProperty;
    { a click on an inner element of a control (a toolbar's button, as Delphi's TToolButton): selected by itself }
    property OnItemAt: TDesignItemAtEvent read FOnItemAt write FOnItemAt;
    property OnItemRect: TDesignItemRectEvent read FOnItemRect write FOnItemRect;
    { the inner element selected now (nil: a control or the form is) }
    property SelectedItem: TObject read FSelectedItem;
    procedure SelectItem(AControl: TControl; AItem: TObject);
    { The class the next click on the form places there: a control, or a non-visual component (a tile). nil: a click
      selects. Placing one and Esc set it back to nil. }
    property PlaceClass: TComponentClass read FPlaceClass write SetPlaceClass;
    { PlaceClass changed, by the host or by the designer itself. }
    property OnPlaceClassChange: TNotifyEvent read FOnPlaceClassChange write FOnPlaceClassChange;
    { A click has put PlaceClass on the form. Not called by AddControl and AddComponent. }
    property OnPlaced: TDesignPlacedEvent read FOnPlaced write FOnPlaced;
  end;

{ the properties Quick Edit shows for AClass and its descendants (the closest registration), instead of the
  usual ones }
procedure RegisterQuickEdit(AClass: TComponentClass; const AProperties: array of string);
{ AComponent's: the registered ones, else those of the usual few it publishes }
function QuickEditProperties(AComponent: TComponent): TArray<string>;
{ the editor for AClass and its descendants (a later, closer registration wins) }
procedure RegisterComponentEditor(AClass: TComponentClass; AEditor: TComponentEditorClass);
{ the editor of the closest registered class, or nil; the caller frees it }
function GetComponentEditor(AComponent: TComponent; ADesigner: TFormDesigner): TComponentEditor;

{ where the files of the design AComponent is on are (the designer it belongs to); DesignLoadingFolder when it is on
  none }
function DesignBaseFolderOf(AComponent: TComponent): string;

var
  { set by the IDE while a design is being read: its components have no designer yet }
  DesignLoadingFolder: string;

type
  { a window for one property of a class, the editor verb's "edit this property" (EditProperty) opens: True when it
    changed the component }
  TPropertyDialogFunc = function(AComponent: TComponent): Boolean;

{ the window for AClass's (and its descendants') property APropertyName; a design package's, while it is loaded }
procedure RegisterPropertyDialog(AClass: TClass; const APropertyName: string; ADialog: TPropertyDialogFunc);
procedure UnregisterPropertyDialog(ADialog: TPropertyDialogFunc);
{ False: no window is registered for it; else it was shown, AChanged whether it changed the component }
function ShowPropertyDialog(AComponent: TComponent; const APropertyName: string; out AChanged: Boolean): Boolean;

var
  { who previews data (a design package, while it is loaded) and for which components }
  DataPreviewProvider: TDataPreviewProc;
  DataPreviewClass: TComponentClass;
  { A report template checked, and drawn with its sample rows, for "lumi report" (dclvclreport sets it while it is
    loaded). Adds to AFindings a line "error: place: text", "warning: place: text" or "page: file" each.
    APicturesFolder '': no pictures. False: the template has errors }
  DesignReportTool: function(const AFileName, APicturesFolder: string; AFindings: TStrings): Boolean;

implementation

const
  SelectionColor: TStyleColor = (Rgb: $0067C0; A: 1);
  InheritedColor: TStyleColor = (Rgb: $8A63D2; A: 1);
  HandleColor: TStyleColor = (Rgb: $000000; A: 1);
  MultiColor: TStyleColor = (Rgb: $808080; A: 1);
  GridColor: TStyleColor = (Rgb: $000000; A: 0.45);
  TipBack: TStyleColor = (Rgb: $202020; A: 0.9);
  GuideColor: TStyleColor = (Rgb: $0067C0; A: 1);
  BaselineColor: TStyleColor = (Rgb: $C000C0; A: 1);
  MarkColor: TStyleColor = (Rgb: $D97706; A: 1);
  TipText: TStyleColor = (Rgb: $FFFFFF; A: 1);
  HandleSize = 6;
  { MK_SHIFT in a mouse message's wParam }
  ShiftKeyFlag = $0004;

type
  TPropertyDialogEntry = record
    ComponentClass: TClass;
    PropertyName: string;
    Dialog: TPropertyDialogFunc;
  end;

var
  GDesigners: TList;
  GPropertyDialogs: TArray<TPropertyDialogEntry>;

procedure RegisterPropertyDialog(AClass: TClass; const APropertyName: string; ADialog: TPropertyDialogFunc);
begin
  var Entry := Default(TPropertyDialogEntry);
  Entry.ComponentClass := AClass;
  Entry.PropertyName := APropertyName;
  Entry.Dialog := ADialog;
  GPropertyDialogs := GPropertyDialogs + [Entry];
end;

procedure UnregisterPropertyDialog(ADialog: TPropertyDialogFunc);
begin
  for var I := High(GPropertyDialogs) downto 0 do
    if @GPropertyDialogs[I].Dialog = @ADialog then
      Delete(GPropertyDialogs, I, 1);
end;

function ShowPropertyDialog(AComponent: TComponent; const APropertyName: string; out AChanged: Boolean): Boolean;
begin
  AChanged := False;
  Result := False;
  for var I := High(GPropertyDialogs) downto 0 do
    if AComponent.InheritsFrom(GPropertyDialogs[I].ComponentClass) and
      SameText(GPropertyDialogs[I].PropertyName, APropertyName) then
    begin
      AChanged := GPropertyDialogs[I].Dialog(AComponent);
      Exit(True);
    end;
end;

function DesignBaseFolderOf(AComponent: TComponent): string;
begin
  Result := DesignLoadingFolder;
  if GDesigners = nil then
    Exit;
  for var I := 0 to GDesigners.Count - 1 do
  begin
    var Designer := TFormDesigner(GDesigners[I]);
    var Owner := AComponent;
    while Assigned(Owner) and (Owner <> Designer.FForm) do
      Owner := Owner.Owner;
    if Assigned(Owner) then
      Exit(Designer.FBaseFolder);
  end;
end;

procedure RegisterDesigner(ADesigner: TFormDesigner);
begin
  if GDesigners = nil then
    GDesigners := TList.Create;
  GDesigners.Add(ADesigner);
end;

constructor TFormDesigner.Create(AForm: TWinControl; const AOriginal: string);
begin
  inherited Create;
  RegisterDesigner(Self);
  FForm := AForm;
  FOriginal := AOriginal;
  FGrid := 4;
  FExtra := TList.Create;
  FGridVisible := True;
  FSnapLines := True;
  FInherited := TStringList.Create;
  FInherited.CaseSensitive := False;
  FInherited.Sorted := True;
  for var Name in BaseFormComponentNames(AForm.ClassType) do
    FInherited.Add(Name);
  FTiles := TList.Create;
  FShowNonVisual := True;
  FLinkMode := lmAlways;
  RefreshTiles;
end;

constructor TFormDesigner.CreateDesigned(ADesigned: TDesignedForm);
begin
  inherited Create;
  RegisterDesigner(Self);
  FForm := ADesigned.Root as TWinControl;
  FDesigned := ADesigned;
  FGrid := 4;
  FExtra := TList.Create;
  FGridVisible := True;
  FSnapLines := True;
  FInherited := TStringList.Create;
  FInherited.CaseSensitive := False;
  FInherited.Sorted := True;
  for var Name in ADesigned.InheritedNames do
    FInherited.Add(Name);
  FTiles := TList.Create;
  FShowNonVisual := True;
  FLinkMode := lmAlways;
  RefreshTiles;
  FollowRenames;
end;

destructor TFormDesigner.Destroy;
begin
  if GDesigners <> nil then
    GDesigners.Remove(Self);
  for var Index := 0 to FTiles.Count - 1 do
    TObject(FTiles[Index]).Free;
  FTiles.Free;
  FInherited.Free;
  FExtra.Free;
  inherited Destroy;
end;

function TFormDesigner.Snap(AValue: Single): Single;
begin
  Result := if FGrid > 0 then Round(AValue / FGrid) * FGrid else AValue;
end;

const
  TileSize = 28;
  TileBack: TStyleColor = (Rgb: $FFFFFF; A: 1);
  TileBorder: TStyleColor = (Rgb: $8A8A8A; A: 1);
  TileText: TStyleColor = (Rgb: $404040; A: 1);
  TileDimmed: TStyleColor = (Rgb: $D0D0D0; A: 1);
  LinkColor: TStyleColor = (Rgb: $5B8DEF; A: 1);

constructor TComponentTile.CreateFor(AComponent: TComponent);
begin
  inherited Create(nil);
  FComponent := AComponent;
  var Place := AComponent.DesignInfo;
  SetBounds(Place and $FFFF, (Place shr 16) and $FFFF, TileSize, TileSize);
  FIcon := SvgIconOf(FormClassIcon(AComponent.ClassType));
  AComponent.FreeNotification(Self);
end;

procedure TComponentTile.SetBounds(ALeft, ATop, AWidth, AHeight: Single);
begin
  inherited SetBounds(ALeft, ATop, TileSize, TileSize);
end;

procedure TComponentTile.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);
  if (AOperation = opRemove) and (AComponent = FComponent) then
  begin
    FComponent := nil;
    Visible := False;
  end;
end;

destructor TComponentTile.Destroy;
begin
  FIcon.Free;
  inherited Destroy;
end;

procedure TComponentTile.Paint(ACanvas: TCanvas);
begin
  ACanvas.FillRect(0, 0, Width, Height, TileBack, 3);
  ACanvas.FrameRect(0, 0, Width, Height, if FDimmed then TileDimmed else if FMatched then SelectionColor else TileBorder, 1, 3);
  if not Assigned(FIcon) then
    Exit;

  var Left := ACanvas.OriginX + (Width - 22) / 2;
  var Top := ACanvas.OriginY + (Height - 22) / 2;
  FIcon.DrawOn(ACanvas.Target, RectF(Left, Top, Left + 22, Top + 22), ColorF(if FDimmed then $D0D0D0 else $404040));
end;

function ObjectPropOf(AComponent: TComponent; const AName: string): TObject; forward;

procedure TFormDesigner.SetLinkMode(AValue: TLinkMode);
begin
  if FLinkMode = AValue then
    Exit;
  FLinkMode := AValue;
  FForm.RequestPaint;
end;

{ a link's curve: the four points of a cubic Bezier (x, y, x, y ...). A straight line when the two are in line (its
  controls on its ends), else a curve leaving and entering sideways (across) or up and down }
function TFormDesigner.LinkPoints(AFrom, ATo: TComponentTile): TArray<Single>;
begin
  var FromX := AFrom.Left + AFrom.Width / 2;
  var FromY := AFrom.Top + AFrom.Height / 2;
  var ToX := ATo.Left + ATo.Width / 2;
  var ToY := ATo.Top + ATo.Height / 2;
  var Dx := ToX - FromX;
  var Dy := ToY - FromY;
  var Half := TileSize / 2;
  var P0X, P0Y, P1X, P1Y, P2X, P2Y, P3X, P3Y: Single;
  if (Abs(Dx) < 2) or (Abs(Dy) < 2) then
  begin
    var Dist := Max(Sqrt(Dx * Dx + Dy * Dy), 1);
    var Ux := Dx / Dist;
    var Uy := Dy / Dist;
    P0X := FromX + Ux * Half;
    P0Y := FromY + Uy * Half;
    P3X := ToX - Ux * Half;
    P3Y := ToY - Uy * Half;
    P1X := P0X;
    P1Y := P0Y;
    P2X := P3X;
    P2Y := P3Y;
  end
  else if Abs(Dx) >= Abs(Dy) then
  begin
    var Sign := if Dx > 0 then 1 else -1;
    P0X := FromX + Sign * Half;
    P0Y := FromY;
    P3X := ToX - Sign * Half;
    P3Y := ToY;
    P1X := P0X + (P3X - P0X) / 2;
    P1Y := P0Y;
    P2X := P3X - (P3X - P0X) / 2;
    P2Y := P3Y;
  end
  else
  begin
    var Sign := if Dy > 0 then 1 else -1;
    P0X := FromX;
    P0Y := FromY + Sign * Half;
    P3X := ToX;
    P3Y := ToY - Sign * Half;
    P1X := P0X;
    P1Y := P0Y + (P3Y - P0Y) / 2;
    P2X := P3X;
    P2Y := P3Y - (P3Y - P0Y) / 2;
  end;
  Result := [P0X, P0Y, P1X, P1Y, P2X, P2Y, P3X, P3Y];
end;

{ a point of the curve, T from 0 to 1 }
procedure LinkCurveAt(const APoints: TArray<Single>; T: Single; out AX, AY: Single);
begin
  var U := 1 - T;
  AX := U * U * U * APoints[0] + 3 * U * U * T * APoints[2] + 3 * U * T * T * APoints[4] + T * T * T * APoints[6];
  AY := U * U * U * APoints[1] + 3 * U * U * T * APoints[3] + 3 * U * T * T * APoints[5] + T * T * T * APoints[7];
end;

{ one link, with the data's direction, an arrow head at ATo }
procedure TFormDesigner.PaintLink(ACanvas: TCanvas; AFrom, ATo: TComponentTile; ADashed: Boolean);
begin
  if Sqrt(Sqr(ATo.Left - AFrom.Left) + Sqr(ATo.Top - AFrom.Top)) < TileSize then
    Exit;
  var Points := LinkPoints(AFrom, ATo);
  { the curve as short strokes (every other one when dashed) }
  const Steps = 28;
  var PrevX := Points[0];
  var PrevY := Points[1];
  for var Step := 1 to Steps do
  begin
    var X, Y: Single;
    LinkCurveAt(Points, Step / Steps, X, Y);
    if not ADashed or (Step mod 2 = 1) then
      ACanvas.DrawLine(PrevX, PrevY, X, Y, LinkColor, 1.5);
    PrevX := X;
    PrevY := Y;
  end;
  { the arrow head along the curve's last direction }
  var Tx := Points[6] - Points[4];
  var Ty := Points[7] - Points[5];
  if (Tx = 0) and (Ty = 0) then
  begin
    Tx := Points[6] - Points[0];
    Ty := Points[7] - Points[1];
  end;
  var TLen := Max(Sqrt(Tx * Tx + Ty * Ty), 0.001);
  Tx := Tx / TLen;
  Ty := Ty / TLen;
  for var Side in [-1, 1] do
  begin
    var Angle := Side * 0.44;
    var Hx := -(Tx * Cos(Angle) - Ty * Sin(Angle)) * 8;
    var Hy := -(Tx * Sin(Angle) + Ty * Cos(Angle)) * 8;
    ACanvas.DrawLine(Points[6], Points[7], Points[6] + Hx, Points[7] + Hy, LinkColor, 1.5);
  end;
end;

{ the links to show, each once, with its data's direction: the database to its datasets (kind 0, Database), a dataset
  to its data source (kind 1, the source's DataSet), a master's data source to its detail dataset (kind 2, MasterSource,
  dashed); in the mode "selected" only those of the query, table or data source selected }
procedure TFormDesigner.EnumLinks(const AVisit: TLinkVisit);
begin
  if FLinkMode = lmNone then
    Exit;
  var Chosen: TComponent := nil;
  if FLinkMode = lmSelected then
  begin
    if not (FSelected is TComponentTile) then
      Exit;
    Chosen := TComponentTile(FSelected).Component;
    { a query or table (a Database), or a data source (a DataSet) }
    if (Chosen = nil) or ((GetPropInfo(Chosen, 'Database') = nil) and (GetPropInfo(Chosen, 'DataSet') = nil)) then
      Exit;
  end;
  for var Index := 0 to FTiles.Count - 1 do
  begin
    var Tile := TComponentTile(FTiles[Index]);
    if not Tile.Visible or (Tile.Component = nil) then
      Continue;
    var Kinds := ['Database', 'DataSet', 'MasterSource'];
    for var Kind := 0 to 2 do
    begin
      var Target := ObjectPropOf(Tile.Component, Kinds[Kind]);
      var Other := if Target is TComponent then TileOf(TComponent(Target)) else nil;
      if (Other = nil) or not Other.Visible then
        Continue;
      if (Chosen = nil) or (Tile.Component = Chosen) or (Other.Component = Chosen) then
        AVisit(Other, Tile, Kind);
    end;
  end;
end;

procedure TFormDesigner.PaintLinks(ACanvas: TCanvas);
begin
  EnumLinks(procedure(AFrom, ATo: TComponentTile; AKind: Integer)
    begin
      PaintLink(ACanvas, AFrom, ATo, AKind = 2);
    end);
end;

function TFormDesigner.LinkAt(AX, AY: Single; out AKind: Integer; out AFrom, ATo: TComponent): Boolean;
begin
  var FoundKind := -1;
  var FoundFrom: TComponent := nil;
  var FoundTo: TComponent := nil;
  EnumLinks(procedure(AFromTile, AToTile: TComponentTile; AVisitKind: Integer)
    begin
      if FoundKind >= 0 then
        Exit;
      var Points := LinkPoints(AFromTile, AToTile);
      for var Step := 0 to 28 do
      begin
        var X, Y: Single;
        LinkCurveAt(Points, Step / 28, X, Y);
        if Sqr(X - AX) + Sqr(Y - AY) <= 36 then
        begin
          FoundKind := AVisitKind;
          FoundFrom := AFromTile.Component;
          FoundTo := AToTile.Component;
          Break;
        end;
      end;
    end);
  AKind := FoundKind;
  AFrom := FoundFrom;
  ATo := FoundTo;
  Result := FoundKind >= 0;
end;

procedure TFormDesigner.SetMarkText(const AValue: string);
begin
  FMarkText := AValue;
  var Found := FindComponents(AValue);
  for var Index := 0 to FTiles.Count - 1 do
  begin
    var Tile := TComponentTile(FTiles[Index]);
    Tile.Matched := False;
    for var Hit in Found do
      if Hit = Tile.Component then
        Tile.Matched := True;
    Tile.Dimmed := (AValue <> '') and not Tile.Matched;
  end;
  FForm.RequestPaint;
end;

procedure TFormDesigner.SetShowNonVisual(AValue: Boolean);
begin
  FShowNonVisual := AValue;
  for var Index := 0 to FTiles.Count - 1 do
  begin
    var Tile := TComponentTile(FTiles[Index]);
    Tile.Visible := AValue;
    { a hidden one is not left selected }
    if not AValue and IsSelected(Tile) then
      Select(nil);
  end;
  FForm.RequestPaint;
end;

function TFormDesigner.TileOf(AComponent: TComponent): TComponentTile;
begin
  for var Index := 0 to FTiles.Count - 1 do
    if TComponentTile(FTiles[Index]).Component = AComponent then
      Exit(TComponentTile(FTiles[Index]));
  Result := nil;
end;

procedure TFormDesigner.SetLocked(AValue: Boolean);
begin
  if AValue = FLocked then
    Exit;
  FLocked := AValue;
  { the handles show it }
  FForm.Invalidate;
end;

procedure TFormDesigner.SetMarkedNames(const AValue: TArray<string>);
begin
  if string.Join('|', AValue) = string.Join('|', FMarkedNames) then
    Exit;
  FMarkedNames := AValue;
  FForm.Invalidate;
end;

procedure TFormDesigner.RefreshTiles;
begin
  for var Index := 0 to FTiles.Count - 1 do
    TObject(FTiles[Index]).Free;
  FTiles.Clear;
  for var Index := 0 to FForm.ComponentCount - 1 do
  begin
    var Component := FForm.Components[Index];
    { a non-visual component in another (an action in its list) is that one's: no tile of its own }
    if (Component is TControl) or (Component.Name = '') or Assigned(Component.GetParentComponent) then
      Continue;
    var Tile := TComponentTile.CreateFor(Component);
    Tile.Visible := FShowNonVisual;
    Tile.Parent := FForm;
    FTiles.Add(Tile);
  end;
end;

{ what a published object property holds (nil: none, or no such property) }
function ObjectPropOf(AComponent: TComponent; const AName: string): TObject;
begin
  Result := nil;
  var Info := GetPropInfo(AComponent, AName);
  if Assigned(Info) and (Info^.PropType^.Kind = tkClass) then
    Result := GetObjectProp(AComponent, Info);
end;

function TFormDesigner.ArrangeNonVisual: Integer;
const
  Margin = 16;
  RowPitch = 64;
  LevelStep = 40;
  SourceLeft = 180;
  OtherPitch = 100;
  BlockGap = 20;
type
  TKind = (kOther, kDatabase, kDataSet, kSource);
begin
  Result := 0;
  var All := NonVisualComponents;
  var Kinds: TArray<TKind>;
  SetLength(Kinds, Length(All));

  var KindOf := function(AComponent: TComponent): TKind
    begin
      Result := kOther;
      for var I := 0 to High(All) do
        if All[I] = AComponent then
          Exit(Kinds[I]);
    end;

  { databases are what datasets name in Database; datasets what sources name in DataSet or have a Database or
    a DataSource of their own }
  for var I := 0 to High(All) do
  begin
    var Target := ObjectPropOf(All[I], 'DataSet');
    if Target is TComponent then
    begin
      Kinds[I] := kSource;
      for var J := 0 to High(All) do
        if All[J] = Target then
          Kinds[J] := kDataSet;
    end;
  end;
  for var I := 0 to High(All) do
    if Kinds[I] <> kSource then
    begin
      var DatabaseInfo := GetPropInfo(All[I], 'Database');
      var Target := ObjectPropOf(All[I], 'Database');
      if Assigned(DatabaseInfo) and (DatabaseInfo^.PropType^.Kind = tkClass) then
      begin
        if Kinds[I] = kOther then
          Kinds[I] := kDataSet;
        for var J := 0 to High(All) do
          if (All[J] = Target) and (Kinds[J] = kOther) then
            Kinds[J] := kDatabase;
      end
      else if (Kinds[I] = kOther) and (All[I].ClassName = 'TDatabase') then
        Kinds[I] := kDatabase
      else if (Kinds[I] = kOther) and (ObjectPropOf(All[I], 'MasterSource') <> nil) then
        Kinds[I] := kDataSet;
    end;

  { the rows: left, right, step }
  var Lefts: TArray<TComponent> := nil;
  var Rights: TArray<TComponent> := nil;
  var Steps: TArray<Integer> := nil;
  var Done: TArray<TComponent> := nil;

  var IsDone := function(AComponent: TComponent): Boolean
    begin
      Result := False;
      for var Seen in Done do
        if Seen = AComponent then
          Exit(True);
    end;

  var SourceOfSet := function(ADataSet: TComponent): TComponent
    begin
      Result := nil;
      for var I := 0 to High(All) do
        if (Kinds[I] = kSource) and (ObjectPropOf(All[I], 'DataSet') = ADataSet) and not IsDone(All[I]) then
          Exit(All[I]);
    end;

  var Emit: TProc<TComponent, Integer>;
  Emit := procedure(ADataSet: TComponent; AStep: Integer)
    begin
      var Source := SourceOfSet(ADataSet);
      Lefts := Lefts + [ADataSet];
      Rights := Rights + [Source];
      Steps := Steps + [AStep];
      Done := Done + [ADataSet];
      if Assigned(Source) then
        Done := Done + [Source];
      if AStep >= 6 then
        Exit;
      for var I := 0 to High(All) do
        if (Kinds[I] = kDataSet) and not IsDone(All[I]) and Assigned(Source) and
          (ObjectPropOf(All[I], 'MasterSource') = Source) then
          Emit(All[I], AStep + 1);
    end;

  var Databases: TArray<TComponent> := nil;
  for var I := 0 to High(All) do
    if Kinds[I] = kDatabase then
      Databases := Databases + [All[I]];
  { a dataset whose master is not a source here is a first one; one left in a circle is too }
  for var Pass := 0 to 1 do
    for var I := 0 to High(All) do
      if (Kinds[I] = kDataSet) and not IsDone(All[I]) then
      begin
        var Master := ObjectPropOf(All[I], 'MasterSource');
        if (Pass = 1) or (Master = nil) or (KindOf(TComponent(Master)) <> kSource) then
          Emit(All[I], 0);
      end;
  for var I := 0 to High(All) do
    if (Kinds[I] = kSource) and not IsDone(All[I]) then
    begin
      Lefts := Lefts + [nil];
      Rights := Rights + [All[I]];
      Steps := Steps + [0];
    end;

  var Others: TArray<TComponent> := nil;
  for var I := 0 to High(All) do
    if Kinds[I] = kOther then
      Others := Others + [All[I]];

  var Moved := 0;
  var RightEdge := 0;
  var BottomEdge := 0;
  var Place := procedure(AComponent: TComponent; ALeft, ATop: Integer)
    begin
      if AComponent = nil then
        Exit;
      var Before := AComponent.DesignInfo;
      AComponent.DesignInfo := LongInt((ATop shl 16) or (ALeft and $FFFF));
      if AComponent.DesignInfo <> Before then
        Inc(Moved);
      var Tile := TileOf(AComponent);
      if Assigned(Tile) then
        Tile.SetBounds(ALeft, ATop, TileSize, TileSize);
      RightEdge := Max(RightEdge, ALeft + TileSize + 70);
      BottomEdge := Max(BottomEdge, ATop + TileSize + 30);
    end;

  { the data module's width is the limit: what does not fit in a line goes under it - the databases, then the
    chains of datasets and their sources (each chain a block, blocks side by side), then the others }
  var Available := Max(Round(FForm.Width) - 2 * Margin, OtherPitch);
  var Columns := Max(1, Available div OtherPitch);
  var Top := Margin;

  for var I := 0 to High(Databases) do
    Place(Databases[I], Margin + (I mod Columns) * OtherPitch, Top + (I div Columns) * RowPitch);
  Inc(Top, ((Length(Databases) + Columns - 1) div Columns) * RowPitch);

  var LineTop := Top;
  var LineBottom := Top;
  var BlockLeft := Margin;
  var First := 0;
  while First <= High(Lefts) do
  begin
    { a chain: from a first dataset (step 0) to the next one }
    var Next := First + 1;
    var DeepestStep := Steps[First];
    while (Next <= High(Lefts)) and (Steps[Next] > 0) do
    begin
      DeepestStep := Max(DeepestStep, Steps[Next]);
      Inc(Next);
    end;
    var BlockWidth := SourceLeft - Margin + DeepestStep * LevelStep + OtherPitch;
    { it does not fit the rest of this line: the next line (a block alone in a line stays, the form grows) }
    if (BlockLeft > Margin) and (BlockLeft + BlockWidth > Margin + Available) then
    begin
      BlockLeft := Margin;
      LineTop := LineBottom;
    end;
    for var I := First to Next - 1 do
    begin
      var RowAt := LineTop + (I - First) * RowPitch;
      Place(Lefts[I], BlockLeft + Steps[I] * LevelStep, RowAt);
      Place(Rights[I], BlockLeft + SourceLeft - Margin + DeepestStep * LevelStep, RowAt);
    end;
    LineBottom := Max(LineBottom, LineTop + (Next - First) * RowPitch);
    Inc(BlockLeft, BlockWidth + BlockGap);
    First := Next;
  end;
  Top := LineBottom;

  for var I := 0 to High(Others) do
    Place(Others[I], Margin + (I mod Columns) * OtherPitch, Top + (I div Columns) * RowPitch);

  { the form holds them all }
  if Length(All) > 0 then
  begin
    FForm.Width := Max(FForm.Width, RightEdge + Margin);
    FForm.Height := Max(FForm.Height, BottomEdge + Margin);
  end;
  FForm.RequestPaint;
  Result := Moved;
  if Moved > 0 then
    NotifyChange;
end;

function TFormDesigner.FindComponents(const AText: string): TArray<TComponent>;
begin
  Result := nil;
  var Wanted := AnsiLowerCase(AText);
  if Wanted = '' then
    Exit;
  for var I := 0 to FForm.ComponentCount - 1 do
  begin
    var Component := FForm.Components[I];
    if Component.Name = '' then
      Continue;
    var Texts := Component.Name;
    var Info := GetPropInfo(Component, 'Description');
    if Assigned(Info) and (Info^.PropType^.Kind in [tkSString, tkLString, tkAString, tkWString, tkUString]) then
      Texts := Texts + #10 + GetStrProp(Component, Info);
    if Pos(Wanted, AnsiLowerCase(Texts)) > 0 then
      Result := Result + [Component];
  end;
end;

function TFormDesigner.NonVisualComponents: TArray<TComponent>;
begin
  Result := nil;
  for var Index := 0 to FForm.ComponentCount - 1 do
    if not (FForm.Components[Index] is TControl) and (FForm.Components[Index].Name <> '') then
      Result := Result + [FForm.Components[Index]];
end;

procedure TFormDesigner.SetCreationOrder(const AOrder: TArray<TComponent>);
begin
  ReorderComponents(AOrder);
  NotifyChange;
end;

procedure TFormDesigner.ReorderComponents(const AOrder: TArray<TComponent>);
begin
  var Order := TList.Create;
  var Whole := TList.Create;
  try
    for var Component in AOrder do
      if (Component.Owner = FForm) and (Order.IndexOf(Component) < 0) then
        Order.Add(Component);
    var Next := 0;
    for var I := 0 to FForm.ComponentCount - 1 do
      if Order.IndexOf(FForm.Components[I]) < 0 then
        Whole.Add(FForm.Components[I])
      else
      begin
        Whole.Add(Order[Next]);
        Inc(Next);
      end;
    { by the index: taken out and put in again the others would let go of it (a data source of its query) }
    for var I := 0 to Whole.Count - 1 do
      TComponent(Whole[I]).ComponentIndex := I;
  finally
    Whole.Free;
    Order.Free;
  end;
end;

procedure TFormDesigner.FollowRenames;
begin
  if FDesigned = nil then
    Exit;
  var Named: TArray<TNamedComponent>;
  { the form's own handlers too }
  SetLength(Named, FForm.ComponentCount + 1);
  for var I := 0 to High(Named) do
  begin
    Named[I].Component := if I < FForm.ComponentCount then FForm.Components[I] else FForm;
    Named[I].Name := Named[I].Component.Name;
    for var J := 0 to High(FNamed) do
      if FNamed[J].Component = Named[I].Component then
      begin
        var OldName := FNamed[J].Name;
        if (OldName <> '') and (Named[I].Name <> '') and (OldName <> Named[I].Name) then
          for var K := 0 to FDesigned.Events.Count - 1 do
            if FDesigned.Events[K].StartsWith(OldName + '.', True) then
              FDesigned.Events[K] := Named[I].Name + Copy(FDesigned.Events[K], Length(OldName) + 1, MaxInt);
        Break;
      end;
  end;
  FNamed := Named;
end;

procedure TFormDesigner.DropLostEvents;
begin
  if FDesigned = nil then
    Exit;
  for var I := FDesigned.Events.Count - 1 downto 0 do
  begin
    var Key := FDesigned.Events.Names[I];
    var Head := Copy(Key, 1, Pos('.', Key) - 1);
    { a collection item's: ToolBar1.Items[0].OnClick }
    if (Head <> '') and not SameText(Head, FForm.Name) and (FForm.FindComponent(Head) = nil) and
      (FDesigned.BaseEvents.IndexOfName(Key) < 0) then
      FDesigned.Events.Delete(I);
  end;
end;

procedure TFormDesigner.ChangeCollection(ACollection: TCollection; const AChange: TProc);
begin
  if (FDesigned = nil) or (ACollection = nil) then
  begin
    AChange();
    Exit;
  end;
  var Items: TArray<TCollectionItem> := nil;
  var Paths: TArray<string> := nil;
  for var I := 0 to ACollection.Count - 1 do
  begin
    Items := Items + [ACollection.Items[I]];
    Paths := Paths + [DesignEventPath(ACollection.Items[I]) + '.'];
  end;

  AChange();

  var Kept := TStringList.Create;
  try
    for var I := 0 to FDesigned.Events.Count - 1 do
    begin
      var Line := FDesigned.Events[I];
      var At := -1;
      for var J := 0 to High(Paths) do
        if Line.StartsWith(Paths[J], True) then
          At := J;
      if At >= 0 then
      begin
        var StillThere := False;
        for var J := 0 to ACollection.Count - 1 do
          if ACollection.Items[J] = Items[At] then
            StillThere := True;
        if not StillThere then
          Continue;
        Line := DesignEventPath(Items[At]) + '.' + Copy(Line, Length(Paths[At]) + 1, MaxInt);
      end;
      Kept.Add(Line);
    end;
    FDesigned.Events.Assign(Kept);
  finally
    Kept.Free;
  end;
end;

function TFormDesigner.ContainerFor(X, Y: Single; AClass: TClass): TControl;
begin
  Result := DesignedControl(FForm.ControlAt(X, Y));
  while Assigned(Result) and (Result <> FForm) and not MayHold(Result, AClass) do
    Result := DesignedControl(Result.Parent);
  if Result = FForm then
    Result := nil;
end;

function TFormDesigner.MovesWithParent(AControl: TControl): Boolean;
begin
  Result := False;
  var Walk := AControl.Parent;
  while Assigned(Walk) and (Walk <> FForm) do
  begin
    if IsSelected(Walk) then
      Exit(True);
    Walk := Walk.Parent;
  end;
end;

function TFormDesigner.ComponentOf(AControl: TControl): TComponent;
begin
  Result := if AControl is TComponentTile then TComponentTile(AControl).Component else AControl;
end;

procedure TFormDesigner.InitPlaced(AComponent: TComponent);
begin
  var Editor := GetComponentEditor(AComponent, Self);
  if Editor = nil then
    Exit;
  try
    Editor.InitNewComponent;
  finally
    Editor.Free;
  end;
end;

function TFormDesigner.AddComponent(AClass: TComponentClass; X, Y: Single): TComponent;
begin
  var Base := AClass.ClassName;
  if Base.StartsWith('T') then
    Base := Base.Substring(1);
  var NewName := NumberedName(Base);
  Result := AClass.Create(FForm);
  Result.Name := NewName;
  var Left := Max(0, Round(Snap(X)));
  var Top := Max(0, Round(Snap(Y)));
  Result.DesignInfo := LongInt((Top shl 16) or (Left and $FFFF));
  var Tile := TComponentTile.CreateFor(Result);
  Tile.Parent := FForm;
  FTiles.Add(Tile);
  InitPlaced(Result);
  Select(Tile);
  NotifyChange;
end;

function TFormDesigner.ChildHolder(AContainer: TControl): TControl;
begin
  Result := AContainer;
  if Assigned(AContainer) then
  begin
    var Holder := FormChildParent(AContainer);
    if Holder is TControl then
      Result := TControl(Holder);
  end;
end;

function TFormDesigner.DesignedControl(AControl: TControl): TControl;
begin
  Result := AControl;
  while Assigned(Result) and (Result <> FForm) and (Result.Owner <> FForm) and not (Result is TComponentTile) do
    Result := Result.Parent;
  if Result = nil then
    Result := FForm;
end;

function TFormDesigner.IsInherited(AComponent: TComponent): Boolean;
begin
  if AComponent is TComponentTile then
    AComponent := TComponentTile(AComponent).Component;
  Result := (AComponent <> nil) and (AComponent.Name <> '') and (FInherited.IndexOf(AComponent.Name) >= 0);
end;

procedure TFormDesigner.HandlePoint(AIndex: Integer; out X, Y: Single);
begin
  var Left, Top: Single;
  FSelected.FormOrigin(Left, Top);
  X := case AIndex of 0, 6, 7: Left; 1, 5: Left + FSelected.Width / 2; else Left + FSelected.Width;
  Y := case AIndex of 0, 1, 2: Top; 3, 7: Top + FSelected.Height / 2; else Top + FSelected.Height;
end;

function TFormDesigner.MayHold(AContainer: TControl; AClass: TClass): Boolean;
begin
  var Layout: IDesignLayout;
  Result := AContainer.AcceptsControls and (not Supports(AContainer, IDesignLayout, Layout) or Layout.DesignAccepts(AClass));
end;

function TFormDesigner.SizeEdges: TAnchors;
begin
  Result := [akLeft, akTop, akRight, akBottom];
  if FSelected = nil then
    Exit;
  var Layout: IDesignLayout;
  if Supports(FSelected, IDesignLayout, Layout) then
    Result := Layout.DesignSizeEdges(FSelected);
  if Assigned(FSelected.Parent) and Supports(FSelected.Parent, IDesignLayout, Layout) then
    Result := Result * Layout.DesignSizeEdges(FSelected);
end;

function TFormDesigner.HandleShown(AIndex: Integer): Boolean;
begin
  var Moves: TAnchors := case AIndex of
    0: [akLeft, akTop];
    1: [akTop];
    2: [akTop, akRight];
    3: [akRight];
    4: [akRight, akBottom];
    5: [akBottom];
    6: [akLeft, akBottom];
  else
    [akLeft];
  Result := Moves <= SizeEdges;
end;

function TFormDesigner.IsInheritedComponent(AComponent: TComponent): Boolean;
begin
  Result := IsInherited(AComponent);
end;

function TFormDesigner.Dragging: Boolean;
begin
  Result := FDrag in [ddMove, ddResize];
end;

function TFormDesigner.HandleAt(X, Y: Single): Integer;
begin
  Result := -1;
  { handles only on one selected component (Delphi: several show corner marks, no handles) }
  if FLocked or (FSelected = nil) or (FSelected = FForm) or (FSelected is TComponentTile) or (FExtra.Count > 0) then
    Exit;
  for var Index := 0 to 7 do
  begin
    var HandleX, HandleY: Single;
    HandlePoint(Index, HandleX, HandleY);
    if (Abs(X - HandleX) <= HandleSize / 2 + 1) and (Abs(Y - HandleY) <= HandleSize / 2 + 1) and HandleShown(Index) then
      Exit(Index);
  end;
end;

function TFormDesigner.OnHandle(X, Y: Single): Boolean;
begin
  Result := HandleAt(X, Y) >= 0;
end;

procedure TFormDesigner.SelectNeighbour(ADeltaX, ADeltaY: Integer);
begin
  if (FSelected = nil) or (FSelected = FForm) then
    Exit;
  var CenterX := FSelected.Left + FSelected.Width / 2;
  var CenterY := FSelected.Top + FSelected.Height / 2;
  var Best: TControl := nil;
  var BestScore := 0.0;
  var Parent := FSelected.Parent;
  if Parent = nil then
    Exit;
  for var Index := 0 to Parent.ChildCount - 1 do
  begin
    var Candidate := Parent.Children[Index];
    if (Candidate = FSelected) or (Candidate.Owner <> FForm) then
      Continue;
    var OffsetX := Candidate.Left + Candidate.Width / 2 - CenterX;
    var OffsetY := Candidate.Top + Candidate.Height / 2 - CenterY;
    { only the ones that way; the straighter, the nearer }
    var Along := OffsetX * ADeltaX + OffsetY * ADeltaY;
    if Along <= 0 then
      Continue;
    var Across := Abs(OffsetX * ADeltaY) + Abs(OffsetY * ADeltaX);
    var Score := Along + 2 * Across;
    if (Best = nil) or (Score < BestScore) then
    begin
      Best := Candidate;
      BestScore := Score;
    end;
  end;
  if Assigned(Best) then
    Select(Best);
end;

procedure TFormDesigner.SelectNext(AForward: Boolean);
begin
  { the form's components in their order (the creation order) }
  var Controls := TList.Create;
  try
    for var Index := 0 to FForm.ComponentCount - 1 do
      if FForm.Components[Index] is TControl then
        Controls.Add(FForm.Components[Index]);
    if Controls.Count = 0 then
      Exit;
    var At := Controls.IndexOf(FSelected);
    if At < 0 then
      At := if AForward then -1 else Controls.Count
    ;
    At := if AForward then (At + 1) mod Controls.Count else (At - 1 + Controls.Count) mod Controls.Count;
    Select(TControl(Controls[At]));
  finally
    Controls.Free;
  end;
end;

function TFormDesigner.ContainerAt(X, Y: Single): TControl;

  function InSelection(AControl: TControl): Boolean;
  begin
    Result := False;
    var Walk := AControl;
    while Assigned(Walk) and (Walk <> FForm) do
    begin
      if IsSelected(Walk) then
        Exit(True);
      Walk := Walk.Parent;
    end;
  end;

  function MayHoldSelection(AContainer: TControl): Boolean;
  begin
    Result := AContainer.AcceptsControls;
    for var Index := 0 to SelectionCount - 1 do
      Result := Result and MayHold(AContainer, Selection[Index].ClassType);
  end;

  function Search(AParent: TControl; AX, AY: Single): TControl;
  begin
    Result := nil;
    { the last child is drawn on top: look from the top }
    for var Index := AParent.ChildCount - 1 downto 0 do
    begin
      var Child := AParent.Children[Index];
      if not Child.Visible or InSelection(Child) then
        Continue;
      if (AX >= Child.Left) and (AY >= Child.Top) and (AX < Child.Left + Child.Width) and (AY < Child.Top + Child.Height) then
      begin
        Result := Search(Child, AX - Child.Left, AY - Child.Top);
        { a part of a container (a TContentPanel's Content) is looked into, not dropped on }
        if (Result = nil) and (Child.Owner = FForm) and MayHoldSelection(Child) then
          Result := Child;
        if Assigned(Result) then
          Exit;
      end;
    end;
  end;

begin
  Result := Search(FForm, X, Y);
  if Result = nil then
    Result := FForm;
end;

function TFormDesigner.PlaceInCell(AControl: TControl; X, Y: Single): Boolean;
begin
  var Cells: IDesignCells;
  Result := Assigned(AControl) and Assigned(AControl.Parent) and Supports(AControl.Parent, IDesignCells, Cells);
  if not Result then
    Exit;
  var ParentLeft, ParentTop: Single;
  AControl.Parent.FormOrigin(ParentLeft, ParentTop);
  Cells.DesignPlaceChild(AControl, Round(X - ParentLeft), Round(Y - ParentTop));
end;

procedure TFormDesigner.KeepInCells;
begin
  if FDrag <> ddNone then
    Exit;
  for var Index := 0 to SelectionCount - 1 do
  begin
    var Cells: IDesignCells;
    if Assigned(Selection[Index].Parent) and Supports(Selection[Index].Parent, IDesignCells, Cells) then
      Cells.DesignPlaceChild(Selection[Index], -1, -1);
  end;
end;

procedure TFormDesigner.Reparent(ATarget: TControl);
begin
  if (ATarget = nil) or (FSelected = nil) or (FSelected = FForm) then
    Exit;
  var Holder := ChildHolder(ATarget);
  var TargetLeft, TargetTop: Single;
  if Holder = FForm then
  begin
    TargetLeft := 0;
    TargetTop := 0;
  end
  else
    Holder.FormOrigin(TargetLeft, TargetTop);
  for var Index := 0 to SelectionCount - 1 do
  begin
    var Control := Selection[Index];
    { a non-visual component's tile is the form's }
    if (DesignedControl(Control.Parent) = ATarget) or (Control is TComponentTile) or IsInherited(Control) or MovesWithParent(Control) then
      Continue;
    var Left, Top: Single;
    Control.FormOrigin(Left, Top);
    Control.Parent := Holder;
    Left := Snap(Left - TargetLeft);
    Top := Snap(Top - TargetTop);
    { dropped on the container's title: not under it }
    if Holder <> ATarget then
    begin
      Left := Max(Left, 0);
      Top := Max(Top, 0);
    end;
    Control.SetBounds(Left, Top, Control.Width, Control.Height);
  end;
end;

const
  SnapDistance = 5;
  { Delphi's snap spacing: between siblings and in from the parent's edges }
  SnapSpacing = 8;

procedure TFormDesigner.SnapToSiblings(AControl: TControl; var ALeft, ATop, AWidth, AHeight: Single; AMoveLeft,
  AMoveTop, AMoveRight, AMoveBottom: Boolean);
begin
  FGuides := nil;
  FBaselineGuide := nil;
  var Parent := AControl.Parent;
  if not FSnapLines or (Parent = nil) then
    Exit;
  { a move lines its text up on a sibling's (Delphi's baseline snap) }
  var OwnBaseline := if AMoveTop and AMoveBottom then AControl.TextBaseline else -1;
  var OnBaseline := False;
  { the nearest sibling's text line: it wins over the edges when it is within reach }
  var BaselineDelta: Single := SnapDistance + 1;
  var BaselineGuideY: Single := 0;
  var BaselineSibling: TControl := nil;
  var BestX: Single := SnapDistance + 1;
  var BestY: Single := SnapDistance + 1;
  var GuideX: Single := 0;
  var GuideY: Single := 0;
  var Sibling: TControl := nil;
  var SiblingX, SiblingY: TControl;
  SiblingX := nil;
  SiblingY := nil;
  for var Index := 0 to Parent.ChildCount - 1 do
  begin
    Sibling := Parent.Children[Index];
    if (Sibling = AControl) or IsSelected(Sibling) or not Sibling.Visible then
      Continue;
    for var Theirs in [Sibling.Left, Sibling.Left + Sibling.Width] do
    begin
      if AMoveLeft and (Abs(Theirs - ALeft) < Abs(BestX)) then
      begin
        BestX := Theirs - ALeft;
        GuideX := Theirs;
        SiblingX := Sibling;
      end;
      if AMoveRight and (Abs(Theirs - (ALeft + AWidth)) < Abs(BestX)) then
      begin
        BestX := Theirs - (ALeft + AWidth);
        GuideX := Theirs;
        SiblingX := Sibling;
      end;
    end;
    for var Theirs in [Sibling.Top, Sibling.Top + Sibling.Height] do
    begin
      if AMoveTop and (Abs(Theirs - ATop) < Abs(BestY)) then
      begin
        BestY := Theirs - ATop;
        GuideY := Theirs;
        SiblingY := Sibling;
      end;
      if AMoveBottom and (Abs(Theirs - (ATop + AHeight)) < Abs(BestY)) then
      begin
        BestY := Theirs - (ATop + AHeight);
        GuideY := Theirs;
        SiblingY := Sibling;
      end;
    end;
    if OwnBaseline >= 0 then
    begin
      var Theirs := Sibling.TextBaseline;
      if (Theirs >= 0) and (Abs(Sibling.Top + Theirs - (ATop + OwnBaseline)) < Abs(BaselineDelta)) then
      begin
        BaselineDelta := Sibling.Top + Theirs - (ATop + OwnBaseline);
        BaselineGuideY := Sibling.Top + Theirs;
        BaselineSibling := Sibling;
      end;
    end;
    { Delphi's spacing lines: SnapSpacing apart from a sibling, beside it or under it }
    if AMoveLeft and (Abs(Sibling.Left + Sibling.Width + SnapSpacing - ALeft) < Abs(BestX)) then
    begin
      BestX := Sibling.Left + Sibling.Width + SnapSpacing - ALeft;
      GuideX := Sibling.Left + Sibling.Width + SnapSpacing;
      SiblingX := Sibling;
    end;
    if AMoveRight and (Abs(Sibling.Left - SnapSpacing - (ALeft + AWidth)) < Abs(BestX)) then
    begin
      BestX := Sibling.Left - SnapSpacing - (ALeft + AWidth);
      GuideX := Sibling.Left - SnapSpacing;
      SiblingX := Sibling;
    end;
    if AMoveTop and (Abs(Sibling.Top + Sibling.Height + SnapSpacing - ATop) < Abs(BestY)) then
    begin
      BestY := Sibling.Top + Sibling.Height + SnapSpacing - ATop;
      GuideY := Sibling.Top + Sibling.Height + SnapSpacing;
      SiblingY := Sibling;
    end;
    if AMoveBottom and (Abs(Sibling.Top - SnapSpacing - (ATop + AHeight)) < Abs(BestY)) then
    begin
      BestY := Sibling.Top - SnapSpacing - (ATop + AHeight);
      GuideY := Sibling.Top - SnapSpacing;
      SiblingY := Sibling;
    end;
  end;
  { and the parent's margins: SnapSpacing in from its edges }
  var Margins: array[0..1] of Single;
  Margins[0] := SnapSpacing;
  Margins[1] := Parent.Width - SnapSpacing;
  if AMoveLeft and (Abs(Margins[0] - ALeft) < Abs(BestX)) then
  begin
    BestX := Margins[0] - ALeft;
    GuideX := Margins[0];
    SiblingX := nil;
  end;
  if AMoveRight and (Abs(Margins[1] - (ALeft + AWidth)) < Abs(BestX)) then
  begin
    BestX := Margins[1] - (ALeft + AWidth);
    GuideX := Margins[1];
    SiblingX := nil;
  end;
  Margins[1] := Parent.Height - SnapSpacing;
  if AMoveTop and (Abs(Margins[0] - ATop) < Abs(BestY)) then
  begin
    BestY := Margins[0] - ATop;
    GuideY := Margins[0];
    SiblingY := nil;
  end;
  if AMoveBottom and (Abs(Margins[1] - (ATop + AHeight)) < Abs(BestY)) then
  begin
    BestY := Margins[1] - (ATop + AHeight);
    GuideY := Margins[1];
    SiblingY := nil;
  end;
  if Abs(BaselineDelta) <= SnapDistance then
  begin
    BestY := BaselineDelta;
    GuideY := BaselineGuideY;
    SiblingY := BaselineSibling;
    OnBaseline := True;
  end;
  var OriginX: Single := 0;
  var OriginY: Single := 0;
  if Parent <> FForm then
    Parent.FormOrigin(OriginX, OriginY);
  if Abs(BestX) <= SnapDistance then
  begin
    { a move shifts the control, a resize moves the one edge }
    if AMoveLeft and AMoveRight then
      ALeft := ALeft + BestX
    else if AMoveLeft then
    begin
      ALeft := ALeft + BestX;
      AWidth := AWidth - BestX;
    end
    else
      AWidth := AWidth + BestX;
    var Top := if Assigned(SiblingX) then Min(ATop, SiblingX.Top) else ATop;
    var Bottom := if Assigned(SiblingX) then Max(ATop + AHeight, SiblingX.Top + SiblingX.Height) else ATop + AHeight;
    FGuides := FGuides + [OriginX + GuideX, OriginY + Top, OriginX + GuideX, OriginY + Bottom];
  end;
  if Abs(BestY) <= SnapDistance then
  begin
    if AMoveTop and AMoveBottom then
      ATop := ATop + BestY
    else if AMoveTop then
    begin
      ATop := ATop + BestY;
      AHeight := AHeight - BestY;
    end
    else
      AHeight := AHeight + BestY;
    var Left := if Assigned(SiblingY) then Min(ALeft, SiblingY.Left) else ALeft;
    var Right := if Assigned(SiblingY) then Max(ALeft + AWidth, SiblingY.Left + SiblingY.Width) else ALeft + AWidth;
    if OnBaseline then
      FBaselineGuide := [OriginX + Left, OriginY + GuideY, OriginX + Right, OriginY + GuideY]
    else
      FGuides := FGuides + [OriginX + Left, OriginY + GuideY, OriginX + Right, OriginY + GuideY];
  end;
end;

procedure TFormDesigner.SetPlaceClass(AValue: TComponentClass);
begin
  if FPlaceClass = AValue then
    Exit;
  FPlaceClass := AValue;
  if Assigned(FOnPlaceClassChange) then
    FOnPlaceClassChange(Self);
end;

procedure TFormDesigner.CancelDrag;
begin
  if FDrag in [ddMove, ddResize] then
  begin
    FSelected.SetBounds(FStartLeft, FStartTop, FStartWidth, FStartHeight);
    for var Index := 0 to FExtra.Count - 1 do
      if Index * 2 + 1 < Length(FExtraStarts) then
      begin
        var Other := TControl(FExtra[Index]);
        Other.SetBounds(FExtraStarts[Index * 2], FExtraStarts[Index * 2 + 1], Other.Width, Other.Height);
      end;
  end;
  if FDrag = ddPlace then
    PlaceClass := nil;
  FDrag := ddNone;
  FDragMoved := False;
  FGuides := nil;
  FBaselineGuide := nil;
  ReleaseCapture;
  FForm.RequestPaint;
end;

procedure TFormDesigner.KeyDown(AKey: Word; AShift, ACtrl, AAlt: Boolean);
begin
  var DeltaX := case AKey of VK_LEFT: -1; VK_RIGHT: 1; else 0;
  var DeltaY := case AKey of VK_UP: -1; VK_DOWN: 1; else 0;
  if (DeltaX <> 0) or (DeltaY <> 0) then
  begin
    if FLocked and (ACtrl or AShift) then
      Exit
    else if ACtrl and AShift then
      MoveSelected(DeltaX * FGrid, DeltaY * FGrid)
    else if ACtrl then
      MoveSelected(DeltaX, DeltaY)
    else if AShift then
      ResizeSelected(DeltaX, DeltaY)
    else
      SelectNeighbour(DeltaX, DeltaY);
    Exit;
  end;
  case AKey of
    VK_ESCAPE:
      if FDrag <> ddNone then
        CancelDrag
      else if Assigned(FPlaceClass) then
        PlaceClass := nil
      else if Assigned(FSelected) and (FSelected <> FForm) then
        Select(DesignedControl(FSelected.Parent));
    VK_TAB: SelectNext(not AShift);
    VK_DELETE: DeleteSelected;
    Ord('C'): if ACtrl and not AShift then CopySelection else RunKeyShortcut(AKey, AShift, ACtrl, AAlt);
    Ord('X'): if ACtrl and not AShift then CutSelection else RunKeyShortcut(AKey, AShift, ACtrl, AAlt);
    Ord('V'): if ACtrl and not AShift then PasteSelection else RunKeyShortcut(AKey, AShift, ACtrl, AAlt);
  else
    { the application's (the IDE's) commands work in the design window too }
    RunKeyShortcut(AKey, AShift, ACtrl, AAlt);
  end;
end;

{ the selected inner element is still in its control (an editor may have taken it out): the host knows, no
  dereference here }
function TFormDesigner.ItemSelectedStillThere: Boolean;
begin
  Result := False;
  if (FSelectedItem = nil) or (FItemOwner = nil) or not Assigned(FOnItemRect) then
    Exit;
  var ItemLeft, ItemTop, ItemWidth, ItemHeight: Single;
  Result := FOnItemRect(Self, FItemOwner, FSelectedItem, ItemLeft, ItemTop, ItemWidth, ItemHeight);
end;

procedure TFormDesigner.BeginChange;
begin
  Inc(FBatch);
end;

procedure TFormDesigner.EndChange;
begin
  Dec(FBatch);
  if (FBatch = 0) and FBatchChanged then
  begin
    FBatchChanged := False;
    NotifyChange;
  end;
end;

procedure TFormDesigner.NotifyChange;
begin
  if FBatch > 0 then
  begin
    FBatchChanged := True;
    Exit;
  end;
  FollowRenames;
  KeepInCells;
  if Assigned(FSelectedItem) and not ItemSelectedStillThere then
  begin
    FSelectedItem := nil;
    FItemOwner := nil;
    if Assigned(FOnSelect) then
      FOnSelect(Self);
  end;
  for var Index := 0 to FTiles.Count - 1 do
  begin
    var Tile := TComponentTile(FTiles[Index]);
    if Tile.Component <> nil then
      Tile.Component.DesignInfo := LongInt((Max(0, Round(Tile.Top)) shl 16) or (Max(0, Round(Tile.Left)) and $FFFF));
  end;
  FForm.RequestPaint;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TFormDesigner.Modified;
begin
  NotifyChange;
end;

function TFormDesigner.GetRoot: TComponent;
begin
  Result := FForm;
end;

function TFormDesigner.GetSelectionCount: Integer;
begin
  Result := if (FSelected = nil) or (FSelected = FForm) then 0 else 1 + FExtra.Count;
end;

function TFormDesigner.GetSelection(AIndex: Integer): TControl;
begin
  Result := if AIndex = 0 then FSelected else TControl(FExtra[AIndex - 1]);
end;

function TFormDesigner.IsSelected(AControl: TControl): Boolean;
begin
  Result := Assigned(AControl) and ((AControl = FSelected) or (FExtra.IndexOf(AControl) >= 0));
end;

procedure TFormDesigner.ToggleSelection(AControl: TControl);
begin
  if (AControl = nil) or (AControl = FForm) then
    Exit;
  if (FSelected = nil) or (FSelected = FForm) then
    Select(AControl)
  else if AControl = FSelected then
  begin
    { the first one out: the next becomes the one an inspector shows }
    if FExtra.Count = 0 then
      Select(FForm)
    else
    begin
      FSelected := TControl(FExtra[0]);
      FExtra.Delete(0);
      FForm.RequestPaint;
      if Assigned(FOnSelect) then
        FOnSelect(Self);
    end;
  end
  else if FExtra.IndexOf(AControl) >= 0 then
  begin
    FExtra.Remove(AControl);
    FForm.RequestPaint;
    { an object inspector shows what the selection has in common }
    if Assigned(FOnSelect) then
      FOnSelect(Self);
  end
  else
  begin
    FExtra.Add(AControl);
    FForm.RequestPaint;
    if Assigned(FOnSelect) then
      FOnSelect(Self);
  end;
end;

procedure TFormDesigner.SelectItem(AControl: TControl; AItem: TObject);
begin
  Select(AControl);
  FSelectedItem := AItem;
  FItemOwner := AControl;
  FForm.RequestPaint;
  if Assigned(FOnSelect) then
    FOnSelect(Self);
end;

procedure TFormDesigner.SelectComponent(AComponent: TComponent);
begin
  if AComponent is TControl then
    Select(TControl(AComponent))
  else if Assigned(AComponent) then
  begin
    var Tile := TileOf(AComponent);
    if Assigned(Tile) then
      Select(Tile);
  end;
end;

procedure TFormDesigner.Select(AControl: TControl);
begin
  { Delete or Tab while the mouse still drags: what is dragged goes back, and is dragged no more }
  if Dragging and Assigned(FSelected) then
    CancelDrag;
  FExtra.Clear;
  var Changed := (FSelected <> AControl) or Assigned(FSelectedItem);
  FSelectedItem := nil;
  FItemOwner := nil;
  FSelected := AControl;
  FForm.RequestPaint;
  if Changed and Assigned(FOnSelect) then
    FOnSelect(Self);
end;

function TFormDesigner.IsDesignMsg(AForm: TWinControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean;
begin
  Result := True;
  var X := GET_X_LPARAM(ALParam) / AForm.Scale;
  var Y := GET_Y_LPARAM(ALParam) / AForm.Scale;
  case AMsg of
    WM_LBUTTONDOWN:
      if (FPlaceClass = nil) and OnQuickEditButton(X, Y) then
      begin
        FDrag := ddNone;
        FOnQuickEdit(Self);
      end
      else if Assigned(FPlaceClass) then
      begin
        { the palette's class: a click places it there at its own size, a drag gives it the
          dragged rectangle (Delphi) }
        FDrag := ddPlace;
        FDragX := X;
        FDragY := Y;
        FPlaceX := X;
        FPlaceY := Y;
        if AForm.Handle <> 0 then
          SetCapture(AForm.Handle);
      end
      else
      begin
        var Raw := AForm.ControlAt(X, Y);
        var Hit := DesignedControl(Raw);
        FHandle := HandleAt(X, Y);
        { an inner element (a toolbar's button) under the point: it is what is selected }
        var Inner: TObject := nil;
        if (FHandle < 0) and Assigned(FOnItemAt) and (Raw = Hit) and (Raw <> FForm) and ((AWParam and ShiftKeyFlag) = 0) then
        begin
          var RawLeft, RawTop: Single;
          Raw.FormOrigin(RawLeft, RawTop);
          Inner := FOnItemAt(Self, Raw, X - RawLeft, Y - RawTop);
        end;
        if FHandle >= 0 then
          FDrag := ddResize
        else if Assigned(Inner) then
        begin
          SelectItem(Hit, Inner);
          FDrag := ddNone;
        end
        else if (AWParam and ShiftKeyFlag) <> 0 then
        begin
          ToggleSelection(Hit);
          FDrag := ddNone;
        end
        else if Hit = FForm then
        begin
          { the empty form: a band selects what it touches }
          Select(FForm);
          FDrag := ddBand;
          FDragX := X;
          FDragY := Y;
          FPlaceX := X;
          FPlaceY := Y;
          if AForm.Handle <> 0 then
            SetCapture(AForm.Handle);
        end
        else
        begin
          { on a selected one, the whole selection moves }
          if not IsSelected(Hit) then
            Select(Hit);
          { inside a selected container: that one is dragged, with what is in it }
          if MovesWithParent(FSelected) then
          begin
            var Outer := FSelected.Parent;
            while not IsSelected(Outer) or MovesWithParent(Outer) do
              Outer := Outer.Parent;
            FExtra[FExtra.IndexOf(Outer)] := FSelected;
            FSelected := Outer;
            if Assigned(FOnSelect) then
              FOnSelect(Self);
          end;
          FDrag := if FLocked then ddNone else ddMove;
        end;
        if FDrag in [ddMove, ddResize] then
        begin
          SetLength(FExtraStarts, FExtra.Count * 2);
          for var Index := 0 to FExtra.Count - 1 do
          begin
            FExtraStarts[Index * 2] := TControl(FExtra[Index]).Left;
            FExtraStarts[Index * 2 + 1] := TControl(FExtra[Index]).Top;
          end;
          FDragX := X;
          FDragY := Y;
          FStartLeft := FSelected.Left;
          FStartTop := FSelected.Top;
          FStartWidth := FSelected.Width;
          FStartHeight := FSelected.Height;
          FDragMoved := False;
          if AForm.Handle <> 0 then
            SetCapture(AForm.Handle);
        end;
      end;
    WM_LBUTTONDBLCLK:
      begin
        Select(DesignedControl(AForm.ControlAt(X, Y)));
        FDrag := ddNone;
        if Assigned(FSelected) and Assigned(FOnDefaultAction) then
          FOnDefaultAction(Self);
      end;
    WM_SETCURSOR:
      begin
        { placing: a cross; over the selection's size handle: the size arrows }
        var Point: TPoint;
        GetCursorPos(Point);
        { the form's own pixels: through it, for a form drawn inside another window too }
        Point := AForm.ScreenToPixels(Point);
        if Assigned(FPlaceClass) or (FDrag = ddPlace) then
          SetCursor(LoadCursorW(0, PWideChar(IDC_CROSS)))
        else if (FDrag = ddNone) and OnQuickEditButton(Point.X / AForm.Scale, Point.Y / AForm.Scale) then
          SetCursor(LoadCursorW(0, PWideChar(IDC_HAND)))
        else if (FDrag = ddResize) or OnHandle(Point.X / AForm.Scale, Point.Y / AForm.Scale) then
        begin
          var Handle := if FDrag = ddResize then FHandle else HandleAt(Point.X / AForm.Scale, Point.Y / AForm.Scale);
          var Shape := case Handle of 0, 4: IDC_SIZENWSE; 2, 6: IDC_SIZENESW; 1, 5: IDC_SIZENS; else IDC_SIZEWE;
          SetCursor(LoadCursorW(0, PWideChar(Shape)));
        end
        else
          { anywhere else the arrow, as Delphi's designer: not the controls' own (an edit's I-beam) }
          SetCursor(LoadCursorW(0, PWideChar(IDC_ARROW)));
      end;
    WM_MOUSEMOVE:
      if FDrag in [ddPlace, ddBand] then
      begin
        FPlaceX := X;
        FPlaceY := Y;
        AForm.RequestPaint;
      end
      else if (FDrag <> ddNone) and Assigned(FSelected) then
      begin
        var DeltaX := X - FDragX;
        var DeltaY := Y - FDragY;
        if FDrag = ddMove then
        begin
          var MoveLeft: Single := Snap(FStartLeft + DeltaX);
          var MoveTop: Single := Snap(FStartTop + DeltaY);
          var MoveWidth: Single := FStartWidth;
          var MoveHeight: Single := FStartHeight;
          SnapToSiblings(FSelected, MoveLeft, MoveTop, MoveWidth, MoveHeight, True, True, True, True);
          FSelected.SetBounds(MoveLeft, MoveTop, FStartWidth, FStartHeight);
          { the others by the same distance as the first one went }
          for var Index := 0 to FExtra.Count - 1 do
            if Index * 2 + 1 < Length(FExtraStarts) then
            begin
              var Other := TControl(FExtra[Index]);
              if MovesWithParent(Other) then
                Continue;
              Other.SetBounds(FExtraStarts[Index * 2] + FSelected.Left - FStartLeft,
                FExtraStarts[Index * 2 + 1] + FSelected.Top - FStartTop, Other.Width, Other.Height);
            end;
        end
        else
        begin
          { the dragged handle's edges follow the mouse, on the grid; the others stay }
          var NewLeft := FStartLeft;
          var NewTop := FStartTop;
          var NewRight := FStartLeft + FStartWidth;
          var NewBottom := FStartTop + FStartHeight;
          if FHandle in [0, 6, 7] then
            NewLeft := Snap(FStartLeft + DeltaX);
          if FHandle in [2, 3, 4] then
            NewRight := Snap(NewRight + DeltaX);
          if FHandle in [0, 1, 2] then
            NewTop := Snap(FStartTop + DeltaY);
          if FHandle in [4, 5, 6] then
            NewBottom := Snap(NewBottom + DeltaY);
          if NewRight - NewLeft < FGrid then
            if FHandle in [0, 6, 7] then NewLeft := NewRight - FGrid else NewRight := NewLeft + FGrid;
          if NewBottom - NewTop < FGrid then
            if FHandle in [0, 1, 2] then NewTop := NewBottom - FGrid else NewBottom := NewTop + FGrid;
          var SizeWidth: Single := NewRight - NewLeft;
          var SizeHeight: Single := NewBottom - NewTop;
          SnapToSiblings(FSelected, NewLeft, NewTop, SizeWidth, SizeHeight, FHandle in [0, 6, 7], FHandle in [0, 1, 2],
            FHandle in [2, 3, 4], FHandle in [4, 5, 6]);
          FSelected.SetBounds(NewLeft, NewTop, SizeWidth, SizeHeight);
        end;
        if (FSelected.Width < FGrid) or (FSelected.Height < FGrid) then
          FSelected.SetBounds(FSelected.Left, FSelected.Top, if FSelected.Width < FGrid then FGrid else FSelected.Width,
            if FSelected.Height < FGrid then FGrid else FSelected.Height);
        FDragMoved := FDragMoved or (FSelected.Left <> FStartLeft) or (FSelected.Top <> FStartTop) or
          (FSelected.Width <> FStartWidth) or (FSelected.Height <> FStartHeight);
        AForm.RequestPaint;
      end;
    WM_LBUTTONUP:
      if FDrag = ddPlace then
      begin
        FDrag := ddNone;
        ReleaseCapture;
        var Placed := FPlaceClass;
        PlaceClass := nil;
        var Left := if X < FDragX then X else FDragX;
        var Top := if Y < FDragY then Y else FDragY;
        { into the container under the click (a panel, a group box), else the form - its own coordinates }
        var Into := ContainerFor(FDragX, FDragY, Placed);
        if not Placed.InheritsFrom(TControl) then
        begin
          { a non-visual component: a tile where it was clicked, on the form }
          AddComponent(Placed, if X < FDragX then X else FDragX, if Y < FDragY then Y else FDragY);
          if Assigned(FOnPlaced) then
            FOnPlaced(Self, Placed);
          Exit;
        end;
        var Added := AddControlAt(TControlClass(Placed), Into, Left, Top);
        if (Abs(X - FDragX) >= FGrid) and (Abs(Y - FDragY) >= FGrid) then
        begin
          Added.SetBounds(Added.Left, Added.Top, Snap(Abs(X - FDragX)), Snap(Abs(Y - FDragY)));
          NotifyChange;
        end;
        if Assigned(FOnPlaced) then
          FOnPlaced(Self, Placed);
      end
      else if FDrag = ddBand then
      begin
        FDrag := ddNone;
        ReleaseCapture;
        { the form's own controls the band touches }
        var BandLeft := if X < FDragX then X else FDragX;
        var BandTop := if Y < FDragY then Y else FDragY;
        var BandRight := if X > FDragX then X else FDragX;
        var BandBottom := if Y > FDragY then Y else FDragY;
        for var Index := 0 to FForm.ChildCount - 1 do
        begin
          var Child := FForm.Children[Index];
          if ((Child.Owner = FForm) or ((Child is TComponentTile) and Child.Visible)) and
            (Child.Left < BandRight) and (Child.Left + Child.Width > BandLeft) and
            (Child.Top < BandBottom) and (Child.Top + Child.Height > BandTop) then
            ToggleSelection(Child);
        end;
        AForm.RequestPaint;
      end
      else if FDrag <> ddNone then
      begin
        var WasMove := FDrag = ddMove;
        FDrag := ddNone;
        FGuides := nil;
        FBaselineGuide := nil;
        AForm.RequestPaint;
        ReleaseCapture;
        { dropped over another container (Delphi): the selection goes into it }
        if WasMove and FDragMoved then
        begin
          var Target := ContainerAt(X, Y);
          { a field dropped where there is no panel of fields goes back into its own }
          if Supports(FSelected, IDesignLayout) and Supports(FSelected.Parent, IDesignLayout) and
            not Supports(Target, IDesignLayout) then
            Target := FSelected.Parent;
          if Target <> DesignedControl(FSelected.Parent) then
            Reparent(Target);
          { into the cell under the pointer; the others of the selection keep theirs }
          PlaceInCell(FSelected, X, Y);
        end;
        if FDragMoved then
          NotifyChange;
      end;
    WM_SYSKEYDOWN:
      { Alt+key: a shortcut }
      RunKeyShortcut(Word(AWParam), GetKeyState(VK_SHIFT) < 0, GetKeyState(VK_CONTROL) < 0, True);
    WM_RBUTTONDOWN:
      begin
        var Hit := DesignedControl(AForm.ControlAt(X, Y));
        if not IsSelected(Hit) then
          Select(Hit);
      end;
    WM_RBUTTONUP:
      if Assigned(FOnContextMenu) then
      begin
        var Point: TPoint;
        Point.X := GET_X_LPARAM(ALParam);
        Point.Y := GET_Y_LPARAM(ALParam);
        Point := AForm.PixelsToScreen(Point);
        FOnContextMenu(Point.X, Point.Y);
      end;
    WM_MOUSEWHEEL:
      if (LoWord(AWParam) and $0008) <> 0 then
        { Ctrl+wheel: the design zoomed, a tenth a notch }
        FForm.Zoom := FForm.Zoom * (if SmallInt(HiWord(AWParam)) > 0 then 1.1 else 1 / 1.1)
      else if Assigned(FOnWheel) then
        FOnWheel(SmallInt(HiWord(AWParam)), (LoWord(AWParam) and ShiftKeyFlag) <> 0);
    WM_KEYDOWN:
      KeyDown(Word(AWParam), GetKeyState(VK_SHIFT) < 0, GetKeyState(VK_CONTROL) < 0, GetKeyState(VK_MENU) < 0);
  end;
end;

procedure TFormDesigner.MoveSelected(ADeltaX, ADeltaY: Single);
begin
  if FLocked or (FSelected = nil) or (FSelected = FForm) then
    Exit;
  var Moved := False;
  for var Index := 0 to SelectionCount - 1 do
  begin
    var Control := Selection[Index];
    { its container decides where it is, or takes it along }
    if Supports(Control.Parent, IDesignLayout) or MovesWithParent(Control) then
      Continue;
    Control.SetBounds(Control.Left + ADeltaX, Control.Top + ADeltaY, Control.Width, Control.Height);
    Moved := True;
  end;
  if not Moved then
    Exit;
  NotifyChange;
end;

procedure TFormDesigner.AlignSelection(AHow: TDesignAlign);
begin
  if FLocked then
    Exit;
  if AHow in [daCenterInWindowAcross, daCenterInWindowDown] then
  begin
    { each in the middle of its parent }
    for var Index := 0 to SelectionCount - 1 do
    begin
      var Control := Selection[Index];
      if Control.Parent = nil then
        Continue;
      if AHow = daCenterInWindowAcross then
        Control.SetBounds((Control.Parent.Width - Control.Width) / 2, Control.Top, Control.Width, Control.Height)
      else
        Control.SetBounds(Control.Left, (Control.Parent.Height - Control.Height) / 2, Control.Width, Control.Height);
    end;
    if SelectionCount > 0 then
      NotifyChange;
    Exit;
  end;
  if AHow in [daSpaceAcross, daSpaceDown] then
  begin
    { the first and the last stay, the gaps between them all the same }
    if SelectionCount < 3 then
      Exit;
    var Ordered := TList.Create;
    try
      for var Index := 0 to SelectionCount - 1 do
        Ordered.Add(Selection[Index]);
      { by where they start, across or down }
      for var Outer := 1 to Ordered.Count - 1 do
        for var Inner := Outer downto 1 do
        begin
          var Before := TControl(Ordered[Inner - 1]);
          var After := TControl(Ordered[Inner]);
          if (if AHow = daSpaceAcross then Before.Left <= After.Left else Before.Top <= After.Top) then
            Break;
          Ordered.Exchange(Inner - 1, Inner);
        end;
      var Total: Single := 0;
      for var Index := 0 to Ordered.Count - 1 do
        Total := Total + (if AHow = daSpaceAcross then TControl(Ordered[Index]).Width else TControl(Ordered[Index]).Height);
      var First := TControl(Ordered[0]);
      var Last := TControl(Ordered[Ordered.Count - 1]);
      var Span := if AHow = daSpaceAcross then Last.Left + Last.Width - First.Left else Last.Top + Last.Height - First.Top;
      var Gap := (Span - Total) / (Ordered.Count - 1);
      var At := if AHow = daSpaceAcross then First.Left else First.Top;
      for var Index := 0 to Ordered.Count - 1 do
      begin
        var Control := TControl(Ordered[Index]);
        if AHow = daSpaceAcross then
        begin
          Control.SetBounds(At, Control.Top, Control.Width, Control.Height);
          At := At + Control.Width + Gap;
        end
        else
        begin
          Control.SetBounds(Control.Left, At, Control.Width, Control.Height);
          At := At + Control.Height + Gap;
        end;
      end;
    finally
      Ordered.Free;
    end;
    NotifyChange;
    Exit;
  end;
  if SelectionCount < 2 then
    Exit;
  for var Index := 1 to SelectionCount - 1 do
  begin
    var Control := Selection[Index];
    var Left := Control.Left;
    var Top := Control.Top;
    case AHow of
      daLefts: Left := FSelected.Left;
      daCenters: Left := FSelected.Left + (FSelected.Width - Control.Width) / 2;
      daRights: Left := FSelected.Left + FSelected.Width - Control.Width;
      daTops: Top := FSelected.Top;
      daMiddles: Top := FSelected.Top + (FSelected.Height - Control.Height) / 2;
      daBottoms: Top := FSelected.Top + FSelected.Height - Control.Height;
    end;
    Control.SetBounds(Left, Top, Control.Width, Control.Height);
  end;
  NotifyChange;
end;

procedure TFormDesigner.SizeSelectionTo(AWidth, AHeight: Single);
begin
  if FLocked then
    Exit;
  for var Index := 0 to SelectionCount - 1 do
  begin
    var Control := Selection[Index];
    Control.SetBounds(Control.Left, Control.Top, if AWidth > 0 then AWidth else Control.Width,
      if AHeight > 0 then AHeight else Control.Height);
  end;
  if SelectionCount > 0 then
    NotifyChange;
end;

procedure TFormDesigner.ScaleSelection(APercent: Integer);
begin
  if FLocked or (APercent <= 0) then
    Exit;
  var Targets := TList.Create;
  try
    if SelectionCount > 0 then
      for var Index := 0 to SelectionCount - 1 do
        Targets.Add(Selection[Index])
    else
      for var Index := 0 to FForm.ComponentCount - 1 do
        if (FForm.Components[Index] is TControl) and not IsInherited(FForm.Components[Index]) then
          Targets.Add(FForm.Components[Index]);
    for var Index := 0 to Targets.Count - 1 do
    begin
      var Control := TControl(Targets[Index]);
      Control.SetBounds(Round(Control.Left * APercent / 100), Round(Control.Top * APercent / 100),
        Round(Control.Width * APercent / 100), Round(Control.Height * APercent / 100));
    end;
  finally
    Targets.Free;
  end;
  NotifyChange;
end;

procedure TFormDesigner.FlipChildren(AAll: Boolean);
begin
  if FLocked then
    Exit;
  for var Index := 0 to FForm.ComponentCount - 1 do
    if (FForm.Components[Index] is TControl) and not IsInherited(FForm.Components[Index]) then
    begin
      var Control := TControl(FForm.Components[Index]);
      if Assigned(Control.Parent) and (AAll or IsSelected(Control)) then
        Control.SetBounds(Control.Parent.Width - Control.Left - Control.Width, Control.Top, Control.Width, Control.Height);
    end;
  NotifyChange;
end;

procedure TFormDesigner.SizeSelection(AHow: TDesignSize);
begin
  if FLocked or (SelectionCount < 2) then
    Exit;
  var Target := if AHow in [dsWidthSmallest, dsWidthLargest] then FSelected.Width else FSelected.Height;
  for var Index := 1 to SelectionCount - 1 do
  begin
    var Control := Selection[Index];
    var Value := if AHow in [dsWidthSmallest, dsWidthLargest] then Control.Width else Control.Height;
    if ((AHow in [dsWidthSmallest, dsHeightSmallest]) and (Value < Target)) or
      ((AHow in [dsWidthLargest, dsHeightLargest]) and (Value > Target)) then
      Target := Value;
  end;
  for var Index := 0 to SelectionCount - 1 do
  begin
    var Control := Selection[Index];
    if AHow in [dsWidthSmallest, dsWidthLargest] then
      Control.SetBounds(Control.Left, Control.Top, Target, Control.Height)
    else
      Control.SetBounds(Control.Left, Control.Top, Control.Width, Target);
  end;
  NotifyChange;
end;

procedure TFormDesigner.AlignSelectionToGrid;
begin
  if FLocked then
    Exit;
  for var Index := 0 to SelectionCount - 1 do
  begin
    var Control := Selection[Index];
    Control.SetBounds(Snap(Control.Left), Snap(Control.Top), Control.Width, Control.Height);
  end;
  if SelectionCount > 0 then
    NotifyChange;
end;

procedure TFormDesigner.BringSelectionToFront;
begin
  RestackSelection(True);
end;

procedure TFormDesigner.RestackSelection(AToFront: Boolean);
begin
  var Parents := TList.Create;
  try
    for var I := 0 to SelectionCount - 1 do
    begin
      var Control := Selection[I];
      { an inherited one's place is the base form's; a layout of its own puts its controls by their order }
      if (Control = FForm) or (Control is TComponentTile) or (Control.Parent = nil) or IsInherited(Control) or
        Supports(Control.Parent, IDesignLayout) then
        Continue;
      if Parents.IndexOf(Control.Parent) < 0 then
        Parents.Add(Control.Parent);
    end;
    for var I := 0 to Parents.Count - 1 do
      RestackIn(TControl(Parents[I]), AToFront);
    if Parents.Count > 0 then
      NotifyChange;
  finally
    Parents.Free;
  end;
end;

procedure TFormDesigner.RestackIn(AParent: TControl; AToFront: Boolean);
begin
  { the tab order now: by TabOrder, equal ones as they are stacked }
  var Tabbed: TArray<TControl> := nil;
  var Chosen: TArray<TControl> := nil;
  var Others: TArray<TControl> := nil;
  for var I := 0 to AParent.ChildCount - 1 do
  begin
    var Child := AParent.Children[I];
    if Child.Owner <> FForm then
      Continue;
    if Assigned(GetPropInfo(Child, 'TabOrder')) then
    begin
      var At := Length(Tabbed);
      while (At > 0) and (Tabbed[At - 1].TabOrder > Child.TabOrder) do
        Dec(At);
      Insert(Child, Tabbed, At);
    end;
    { the file has the inherited ones first: they stay under the form's own }
    if IsInherited(Child) then
      Continue;
    if IsSelected(Child) then
      Chosen := Chosen + [Child]
    else
      Others := Others + [Child];
  end;

  var Stack := if AToFront then Others + Chosen else Chosen + Others;
  var Order: TArray<TComponent> := nil;
  for var Control in Stack do
  begin
    Control.BringToFront;
    Order := Order + [Control];
  end;
  ReorderComponents(Order);
  { the non-visual components stay above }
  for var I := 0 to FTiles.Count - 1 do
    TControl(FTiles[I]).BringToFront;

  { equal tab orders go by the new stacking: only what would come out of its turn gets another number }
  for var I := 1 to High(Tabbed) do
  begin
    var Previous := Tabbed[I - 1];
    var Least := if Tabbed[I].ComponentIndex > Previous.ComponentIndex then Previous.TabOrder else Previous.TabOrder + 1;
    if Tabbed[I].TabOrder < Least then
      Tabbed[I].TabOrder := Least;
  end;
end;

procedure TFormDesigner.SendSelectionToBack;
begin
  RestackSelection(False);
end;

procedure TFormDesigner.ResizeSelected(ADeltaX, ADeltaY: Single);
begin
  if FLocked or (FSelected = nil) or (FSelected = FForm) then
    Exit;
  { what its container or its content decides stays }
  var Edges := SizeEdges;
  if Edges * [akLeft, akRight] = [] then
    ADeltaX := 0;
  if Edges * [akTop, akBottom] = [] then
    ADeltaY := 0;
  if (ADeltaX = 0) and (ADeltaY = 0) then
    Exit;
  var NewWidth := FSelected.Width + ADeltaX;
  var NewHeight := FSelected.Height + ADeltaY;
  if (NewWidth < 1) or (NewHeight < 1) then
    Exit;
  FSelected.SetBounds(FSelected.Left, FSelected.Top, NewWidth, NewHeight);
  NotifyChange;
end;

function TFormDesigner.AddControlAt(AClass: TControlClass; AParent: TControl; X, Y: Single): TControl;
begin
  if Assigned(AParent) and (AParent <> FForm) then
  begin
    var OriginX, OriginY: Single;
    var Holder := ChildHolder(AParent);
    Holder.FormOrigin(OriginX, OriginY);
    X := X - OriginX;
    Y := Y - OriginY;
    { on the container's title: not under it }
    if Holder <> AParent then
    begin
      X := Max(X, 0);
      Y := Max(Y, 0);
    end;
  end;
  Result := AddControl(AClass, AParent, X, Y);
end;

type
  { ControlStyle, protected }
  TPlacedControl = class(TSurfaceControl);

function TFormDesigner.AddControl(AClass: TControlClass; AParent: TControl; X, Y: Single): TControl;
begin
  { Button1, Button2, ...: the first free number }
  var Base := AClass.ClassName;
  if Base.StartsWith('T') then
    Base := Base.Substring(1);
  var NewName := NumberedName(Base);
  Result := AClass.Create(FForm);
  Result.Name := NewName;
  { as Delphi: a new control's Caption (or Text) is its name - an empty label draws nothing. One whose text is a number
    or an address has no csSetCaption: a name is not its text }
  for var TextProperty in ['Caption', 'Text'] do
  begin
    if (TextProperty = 'Text') and (Result is TSurfaceControl) and not (csSetCaption in TPlacedControl(Result).ControlStyle) then
      Break;
    var Info := GetPropInfo(Result, TextProperty);
    if Assigned(Info) and (Info^.PropType^.Kind in [tkUString, tkAString, tkLString, tkWString]) and
      (GetStrProp(Result, Info) = '') then
    begin
      SetStrProp(Result, Info, Result.Name);
      Break;
    end;
  end;
  Result.Parent := if Assigned(AParent) then ChildHolder(AParent) else FForm;
  Result.SetBounds(Snap(X), Snap(Y), Result.Width, Result.Height);
  var MenuBarClass := GetClass('TMenuBar');
  if Assigned(MenuBarClass) and Result.InheritsFrom(MenuBarClass) then
    Result.Align := alTop;
  if Assigned(AParent) then
  begin
    var ParentLeft, ParentTop: Single;
    Result.Parent.FormOrigin(ParentLeft, ParentTop);
    PlaceInCell(Result, ParentLeft + X, ParentTop + Y);
  end;
  InitPlaced(Result);
  Select(Result);
  NotifyChange;
end;

function TFormDesigner.DeleteSelected: Boolean;
begin
  { an inner element selected: it goes out of its collection, its control stays selected }
  if ItemSelectedStillThere and (FSelectedItem is TCollectionItem) then
  begin
    var Doomed := TCollectionItem(FSelectedItem);
    var Owner := FItemOwner;
    FSelectedItem := nil;
    FItemOwner := nil;
    ChangeCollection(Doomed.Collection, procedure
      begin
        Doomed.Free;
      end);
    if Assigned(FOnSelect) then
      FOnSelect(Self);
    FForm.RequestPaint;
    NotifyChange;
    Exit(Assigned(Owner));
  end;
  if (FSelected = nil) or (FSelected = FForm) then
    Exit(False);
  { an inherited component in the selection or inside it stays: then nothing goes }
  var Doomed := TList.Create;
  try
    var Pending := TList.Create;
    try
      for var Index := 0 to SelectionCount - 1 do
        Pending.Add(Selection[Index]);
      while Pending.Count > 0 do
      begin
        var Current := TControl(Pending[Pending.Count - 1]);
        Pending.Delete(Pending.Count - 1);
        if (Current is TComponentTile) and (Doomed.IndexOf(Current) < 0) then
        begin
          if IsInherited(Current) then
            Exit(False);
          Doomed.Add(Current);
          Continue;
        end;
        if (Current.Owner = FForm) and (Doomed.IndexOf(Current) < 0) then
        begin
          if IsInherited(Current) then
            Exit(False);
          Doomed.Add(Current);
        end;
        for var Index := 0 to Current.ChildCount - 1 do
          Pending.Add(Current.Children[Index]);
      end;
    finally
      Pending.Free;
    end;
    { nothing selected before it goes: an inspector lets go of it }
    Select(nil);
    { the innermost first: a parent never outlives the children it frees }
    for var Index := Doomed.Count - 1 downto 0 do
      if TObject(Doomed[Index]) is TComponentTile then
      begin
        var Tile := TComponentTile(Doomed[Index]);
        FTiles.Remove(Tile);
        Tile.Component.Free;
        Tile.Free;
      end
      else
        TControl(Doomed[Index]).Free;
  finally
    Doomed.Free;
  end;
  DropLostEvents;
  NotifyChange;
  Result := True;
end;

{ the block of a component in form text: its line ("Name: Class {") to the brace that closes it, braces in
  quoted text not counted; '' when it is not there }
function ComponentBlock(const AText, AName: string): string;
begin
  Result := '';
  var Lines := AText.Split([#10]);
  for var Index := 0 to High(Lines) do
  begin
    var Line := Lines[Index].TrimRight([#13]);
    var Trimmed := Line.Trim;
    if not (Trimmed.StartsWith(AName + ':') and Trimmed.EndsWith('{')) then
      Continue;
    var Depth := 0;
    for var Stop := Index to High(Lines) do
    begin
      var Quoted := False;
      for var Ch in Lines[Stop] do
        if Ch = '"' then
          Quoted := not Quoted
        else if not Quoted and (Ch = '{') then
          Inc(Depth)
        else if not Quoted and (Ch = '}') then
          Dec(Depth);
      Result := Result + Lines[Stop].TrimRight([#13]) + #10;
      if Depth = 0 then
        Exit;
    end;
    Exit('');
  end;
end;

function TFormDesigner.SelectionText: string;
begin
  Result := '';
  if SelectionCount = 0 then
    Exit;
  var Whole := Save;
  var Blocks := '';
  for var Index := 0 to SelectionCount - 1 do
  begin
    { a component inside another selected one comes with it }
    var Control := Selection[Index];
    var Inside := False;
    var Walk := Control.Parent;
    while Assigned(Walk) and (Walk <> FForm) do
    begin
      if IsSelected(Walk) then
        Inside := True;
      Walk := Walk.Parent;
    end;
    if Inside then
      Continue;
    { an inherited one is not whole in the form's text }
    if Assigned(FDesigned) and IsInherited(Control) then
      Blocks := Blocks + FDesigned.ComponentText(ComponentOf(Control))
    else
      Blocks := Blocks + ComponentBlock(Whole, ComponentOf(Control).Name);
  end;
  if Blocks <> '' then
    Result := 'format 1' + #10#10 + 'form Clipboard: TForm {' + #10 + Blocks + '}' + #10;
end;

procedure TFormDesigner.CopySelection;
begin
  var Text := SelectionText;
  if Text <> '' then
    Clipboard.AsText := Text;
end;

procedure TFormDesigner.CutSelection;
begin
  var Text := SelectionText;
  if Text = '' then
    Exit;
  Clipboard.AsText := Text;
  DeleteSelected;
end;

procedure TFormDesigner.PasteSelection;
begin
  PasteText(Clipboard.AsText);
end;

type
  { the form pasted components are made on: they leave it without the others letting go of them (a label of the edit
    it was copied with) }
  TPasteHolder = class(TForm)
  private
    FMoving: Boolean;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  end;

procedure TPasteHolder.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  if not FMoving then
    inherited Notification(AComponent, AOperation);
end;

function TFormDesigner.PasteText(const AText: string): Boolean;
var
  Holder: TPasteHolder;

  function HoldsAll(AContainer: TControl): Boolean;
  begin
    Result := AContainer.AcceptsControls;
    for var Index := 0 to Holder.ChildCount - 1 do
      Result := Result and MayHold(AContainer, Holder.Children[Index].ClassType);
  end;

begin
  Result := False;
  if not AText.TrimLeft.StartsWith('format ') then
    Exit;
  { the text made in a form of its own, its events kept apart (a design load) }
  Holder := TPasteHolder.Create(nil);
  try
    var Loaded: TDesignedForm;
    var Dropped: TArray<string>;
    FormDroppedRefs := nil;
    { what the text names and does not have (a grid copied without its data source) is this form's }
    FormPasteRoot := FForm;
    try
      Loaded := TDesignedForm.Create(Holder, AText, 'clipboard.form', []);
    finally
      FormPasteRoot := nil;
      Dropped := FormDroppedRefs;
      FormDroppedRefs := nil;
    end;
    try
      if Length(Loaded.Diagnostics) > 0 then
        Exit;
      { where: the selected container, else the form }
      var Target: TControl := FForm;
      if Assigned(FSelected) and (FSelected <> FForm) then
        Target := if FSelected.AcceptsControls then FSelected else DesignedControl(FSelected.Parent);
      if Target = nil then
        Target := FForm;
      { a field copied and pasted with the field still selected goes beside it }
      while (Target <> FForm) and not HoldsAll(Target) do
      begin
        Target := DesignedControl(Target.Parent);
        if Target = nil then
          Target := FForm;
      end;
      Target := ChildHolder(Target);
      var Pasted := TList.Create;
      var NonVisual := TList.Create;
      try
        { every component over to the form, with a name of its own there }
        var Copied: TArray<TComponent> := nil;
        for var Index := 0 to Holder.ComponentCount - 1 do
          Copied := Copied + [Holder.Components[Index]];
        FormExternalRefs.MoveRoot(Holder, FForm);
        Holder.FMoving := True;
        for var Component in Copied do
        begin
          var OldName := Component.Name;
          Holder.RemoveComponent(Component);
          if FForm.FindComponent(OldName) <> nil then
          begin
            var Base := OldName;
            while (Length(Base) > 1) and CharInSet(Base[Length(Base)], ['0'..'9']) do
              SetLength(Base, Length(Base) - 1);
            Component.Name := NumberedName(Base);
          end;
          FForm.InsertComponent(Component);
          { its handlers, under its name now }
          if Assigned(FDesigned) then
            for var EventIndex := 0 to Loaded.Events.Count - 1 do
              if Loaded.Events.Names[EventIndex].StartsWith(OldName + '.') then
                FDesigned.Events.Values[Component.Name + Copy(Loaded.Events.Names[EventIndex], Length(OldName) + 1, MaxInt)] :=
                  Loaded.Events.ValueFromIndex[EventIndex];
          if (Component is TControl) and (TControl(Component).Parent = Holder) then
            Pasted.Add(Component)
          else if not (Component is TControl) then
            NonVisual.Add(Component);
        end;
        Holder.FMoving := False;
        { the copied ones into the target, a grid step lower right when that spot is taken }
        for var Index := 0 to Pasted.Count - 1 do
        begin
          var Control := TControl(Pasted[Index]);
          var Left := Control.Left;
          var Top := Control.Top;
          var Taken := True;
          while Taken do
          begin
            Taken := False;
            for var Child := 0 to Target.ChildCount - 1 do
              if (Target.Children[Child].Left = Left) and (Target.Children[Child].Top = Top) then
                Taken := True;
            if Taken then
            begin
              Left := Left + 2 * FGrid;
              Top := Top + 2 * FGrid;
            end;
          end;
          Control.Parent := Target;
          Control.SetBounds(Left, Top, Control.Width, Control.Height);
          { into a cell (a field panel puts a field around it) }
          var Cells: IDesignCells;
          if Supports(Target, IDesignCells, Cells) then
            Cells.DesignPlaceChild(Control, -1, -1);
        end;
        { the non-visual ones: their tiles, a grid step lower right when that spot is taken }
        for var Index := 0 to NonVisual.Count - 1 do
        begin
          var Component := TComponent(NonVisual[Index]);
          var Left := Component.DesignInfo and $FFFF;
          var Top := (Component.DesignInfo shr 16) and $FFFF;
          var Taken := True;
          while Taken do
          begin
            Taken := False;
            for var TileIndex := 0 to FTiles.Count - 1 do
              if (Round(TComponentTile(FTiles[TileIndex]).Left) = Left) and (Round(TComponentTile(FTiles[TileIndex]).Top) = Top) then
                Taken := True;
            if Taken then
            begin
              Left := Left + 2 * Round(FGrid);
              Top := Top + 2 * Round(FGrid);
            end;
          end;
          Component.DesignInfo := LongInt((Top shl 16) or (Left and $FFFF));
          var Tile := TComponentTile.CreateFor(Component);
          Tile.Parent := FForm;
          FTiles.Add(Tile);
          Pasted.Add(Tile);
        end;
        if Pasted.Count > 0 then
        begin
          Select(TControl(Pasted[0]));
          for var Index := 1 to Pasted.Count - 1 do
            ToggleSelection(TControl(Pasted[Index]));
        end;
        Result := Pasted.Count > 0;
        if Result and (Length(Dropped) > 0) and Assigned(FOnDroppedReferences) then
          FOnDroppedReferences(Self, Dropped);
      finally
        NonVisual.Free;
        Pasted.Free;
      end;
    finally
      Loaded.Free;
    end;
  finally
    Holder.Free;
  end;
  if Result then
    NotifyChange;
end;

function TFormDesigner.Save: string;
begin
  Result := if Assigned(FDesigned) then FDesigned.Save else SaveFormFile(FForm, FOriginal);
end;

procedure TFormDesigner.PaintBackground(AControl: TControl; ACanvas: TCanvas);
begin
  { the grid is the form's: a panel or a group box paints its own background over it (Delphi) }
  if not FGridVisible or (FGrid <= 0) or (AControl <> FForm) then
    Exit;
  { a dot every 8 units at least (a 4-unit snap shows every other one), as Delphi's 8 }
  var Step := FGrid;
  while Step < 8 do
    Step := Step + FGrid;
  ACanvas.FillDots(0, 0, AControl.Width, AControl.Height, Round(Step), GridColor);
end;

procedure TFormDesigner.PaintDesignFrame(AControl: TControl; ACanvas: TCanvas);
begin
  const Dash = 3;
  var Right := AControl.Width - 1;
  var Bottom := AControl.Height - 1;
  var X: Single := 0;
  while X <= Right do
  begin
    var Length := Min(Dash, AControl.Width - X);
    ACanvas.FillRect(X, 0, Length, 1, MultiColor);
    ACanvas.FillRect(X, Bottom, Length, 1, MultiColor);
    X := X + 2 * Dash;
  end;
  var Y: Single := 0;
  while Y <= Bottom do
  begin
    var Length := Min(Dash, AControl.Height - Y);
    ACanvas.FillRect(0, Y, 1, Length, MultiColor);
    ACanvas.FillRect(Right, Y, 1, Length, MultiColor);
    Y := Y + 2 * Dash;
  end;
end;

procedure TFormDesigner.PaintOverlay(AForm: TWinControl; ACanvas: TCanvas);

  { a corner folded at the top right }
  procedure PaintMark(AControl: TControl);
  begin
    var Shown: TControl := AControl;
    while Assigned(Shown) and (Shown <> FForm) do
    begin
      if not Shown.Visible then
        Exit;
      Shown := Shown.Parent;
    end;
    var Left, Top: Single;
    AControl.FormOrigin(Left, Top);
    for var I := 0 to 7 do
      ACanvas.FillRect(Left + AControl.Width - 8 + I, Top + I, 8 - I, 1, MarkColor);
  end;

  { a size handle; hollow while the controls are locked }
  procedure PaintHandle(X, Y: Single; const AColor: TStyleColor);
  begin
    if FLocked then
    begin
      ACanvas.FillRect(X - HandleSize / 2, Y - HandleSize / 2, HandleSize, HandleSize, TipText);
      ACanvas.FrameRect(X - HandleSize / 2, Y - HandleSize / 2, HandleSize, HandleSize, MultiColor);
    end
    else
      ACanvas.FillRect(X - HandleSize / 2, Y - HandleSize / 2, HandleSize, HandleSize, AColor);
  end;

  { a padlock over the control's corner (under it at the form's top) }
  procedure PaintLock(AControl: TControl);
  begin
    var Left, Top: Single;
    AControl.FormOrigin(Left, Top);
    var Y := if Top >= 18 then Top - 18 else Top + AControl.Height + 5;
    ACanvas.FrameRect(Left + 2, Y, 6, 9, MarkColor, 1.5, 3);
    ACanvas.FillRect(Left, Y + 5, 10, 8, MarkColor, 1);
    ACanvas.FillRect(Left + 4.5, Y + 7.5, 1, 3, TipText);
  end;

begin
  for var Name in FMarkedNames do
  begin
    var Component := if SameText(Name, FForm.Name) then TComponent(FForm) else FForm.FindComponent(Name);
    if Component is TControl then
      PaintMark(TControl(Component))
    else if Assigned(Component) and Assigned(TileOf(Component)) then
      PaintMark(TileOf(Component));
  end;
  { several selected: grey marks at each one's corners (Delphi) }
  if FExtra.Count > 0 then
    for var Index := 0 to SelectionCount - 1 do
    begin
      var Other := Selection[Index];
      var OtherLeft, OtherTop: Single;
      Other.FormOrigin(OtherLeft, OtherTop);
      for var Corner := 0 to 3 do
        PaintHandle(OtherLeft + (if Corner in [1, 2] then Other.Width else 0),
          OtherTop + (if Corner in [2, 3] then Other.Height else 0), MultiColor);
      if FLocked then
        PaintLock(Other);
    end;
  { the inner element selected: its frame }
  if Assigned(FSelectedItem) and Assigned(FItemOwner) and (FItemOwner = FSelected) and Assigned(FOnItemRect) then
  begin
    var ItemLeft, ItemTop, ItemWidth, ItemHeight, OwnerLeft, OwnerTop: Single;
    if FOnItemRect(Self, FItemOwner, FSelectedItem, ItemLeft, ItemTop, ItemWidth, ItemHeight) then
    begin
      FItemOwner.FormOrigin(OwnerLeft, OwnerTop);
      ACanvas.FrameRect(OwnerLeft + ItemLeft - 1, OwnerTop + ItemTop - 1, ItemWidth + 2, ItemHeight + 2, SelectionColor);
      ACanvas.FrameRect(OwnerLeft + ItemLeft, OwnerTop + ItemTop, ItemWidth, ItemHeight, SelectionColor);
    end;
  end;
  { placing by a drag: the rectangle it will get; a band: what it selects }
  if FDrag in [ddPlace, ddBand] then
  begin
    var Left := if FPlaceX < FDragX then FPlaceX else FDragX;
    var Top := if FPlaceY < FDragY then FPlaceY else FDragY;
    ACanvas.FrameRect(Left, Top, Abs(FPlaceX - FDragX), Abs(FPlaceY - FDragY), SelectionColor);
  end;
  { the inherited components, marked }
  for var Index := 0 to FForm.ComponentCount - 1 do
    if (FForm.Components[Index] is TControl) and IsInherited(FForm.Components[Index]) and
      (FForm.Components[Index] <> FSelected) then
    begin
      var Control := TControl(FForm.Components[Index]);
      var Left, Top: Single;
      Control.FormOrigin(Left, Top);
      ACanvas.FrameRect(Left - 1, Top - 1, Control.Width + 2, Control.Height + 2, InheritedColor);
    end;
  if FLinkMode <> lmNone then
    PaintLinks(ACanvas);
  { the non-visual components' names under their tiles (Delphi's captions) }
  for var Index := 0 to FTiles.Count - 1 do
  begin
    var Tile := TComponentTile(FTiles[Index]);
    if not Tile.Visible or (Tile.Component = nil) then
      Continue;
    var NameStyle := Default(TStyle);
    NameStyle.Color := if Tile.Dimmed then TileDimmed else if Tile.Matched then SelectionColor else TileText;
    NameStyle.FontFamily := 'Segoe UI';
    NameStyle.FontSize := 11;
    NameStyle.FontWeight := if Tile.Matched then 700 else 400;
    NameStyle.TextAlign := txCenter;
    ACanvas.DrawText(Tile.Component.Name, Tile.Left - 40, Tile.Top + Tile.Height, Tile.Width + 80, 16, NameStyle);
  end;
  { the snap lines that hold now }
  var GuideIndex := 0;
  while GuideIndex + 3 <= High(FGuides) do
  begin
    var X1 := FGuides[GuideIndex];
    var Y1 := FGuides[GuideIndex + 1];
    var X2 := FGuides[GuideIndex + 2];
    var Y2 := FGuides[GuideIndex + 3];
    ACanvas.FillRect(Min(X1, X2), Min(Y1, Y2), Max(Abs(X2 - X1), 1), Max(Abs(Y2 - Y1), 1), GuideColor);
    Inc(GuideIndex, 4);
  end;
  if Length(FBaselineGuide) = 4 then
    ACanvas.FillRect(Min(FBaselineGuide[0], FBaselineGuide[2]), FBaselineGuide[1], Max(Abs(FBaselineGuide[2] - FBaselineGuide[0]), 1), 1,
      BaselineColor);
  { while moving or sizing: the new bounds beside the selection (Delphi's hint) }
  if (FDrag in [ddMove, ddResize]) and FDragMoved and Assigned(FSelected) then
  begin
    var TipLeft, TipTop: Single;
    FSelected.FormOrigin(TipLeft, TipTop);
    var Tip := if FDrag = ddMove then Format('%g, %g', [FSelected.Left, FSelected.Top])
      else Format('%g × %g', [FSelected.Width, FSelected.Height]);
    var TipStyle := Default(TStyle);
    TipStyle.Color := TipText;
    TipStyle.FontFamily := 'Segoe UI';
    TipStyle.FontSize := 11;
    TipStyle.TextAlign := txCenter;
    var TipWidth := ACanvas.TextWidth(Tip, TipStyle) + 12;
    var TipY := TipTop + FSelected.Height + 8;
    ACanvas.FillRect(TipLeft, TipY, TipWidth, 20, TipBack, 3);
    ACanvas.DrawText(Tip, TipLeft, TipY, TipWidth, 20, TipStyle);
  end;
  { the quick edit button: three sliders on a small square }
  var ButtonLeft, ButtonTop, ButtonSize: Single;
  if (FDrag = ddNone) and QuickEditRect(ButtonLeft, ButtonTop, ButtonSize) then
  begin
    ACanvas.FillRect(ButtonLeft, ButtonTop, ButtonSize, ButtonSize, HandleColor, 3);
    for var I := 0 to 2 do
    begin
      var LineTop := ButtonTop + 4 + I * 4;
      ACanvas.FillRect(ButtonLeft + 3, LineTop, ButtonSize - 6, 1, TipText);
      ACanvas.FillRect(ButtonLeft + 5 + (I mod 2) * 4, LineTop - 1, 2, 3, TipText);
    end;
  end;
  { a non-visual component: no size handles (its size is fixed), a frame round it shows it is chosen }
  if (FSelected is TComponentTile) and (FExtra.Count = 0) then
  begin
    var TileLeft, TileTop: Single;
    FSelected.FormOrigin(TileLeft, TileTop);
    ACanvas.FrameRect(TileLeft - 3, TileTop - 3, FSelected.Width + 6, FSelected.Height + 6,
      if IsInherited(FSelected) then InheritedColor else HandleColor, 2, 3);
    Exit;
  end;
  if (FSelected = nil) or (FSelected = FForm) or (FExtra.Count > 0) then
    Exit;
  if FLocked then
    PaintLock(FSelected);
  { one selected: eight size handles (Delphi), an inherited one's in its colour }
  var Color := if IsInherited(FSelected) then InheritedColor else HandleColor;
  { none that would do something (a field in its panel): a frame says it is chosen }
  if SizeEdges = [] then
  begin
    var FrameLeft, FrameTop: Single;
    FSelected.FormOrigin(FrameLeft, FrameTop);
    ACanvas.FrameRect(FrameLeft - 3, FrameTop - 3, FSelected.Width + 6, FSelected.Height + 6, Color, 1, 3);
    Exit;
  end;
  for var Index := 0 to 7 do
  begin
    if not HandleShown(Index) then
      Continue;
    var HandleX, HandleY: Single;
    HandlePoint(Index, HandleX, HandleY);
    PaintHandle(HandleX, HandleY, Color);
  end;
end;

type
  TEditorEntry = record
    ComponentClass: TComponentClass;
    EditorClass: TComponentEditorClass;
  end;

var
  GComponentEditors: array of TEditorEntry;

constructor TComponentEditor.Create(AComponent: TComponent; ADesigner: TFormDesigner);
begin
  inherited Create;
  FComponent := AComponent;
  FDesigner := ADesigner;
end;

function TComponentEditor.GetVerbCount: Integer;
begin
  Result := 0;
end;

function TComponentEditor.GetVerb(AIndex: Integer): string;
begin
  Result := '';
end;

function TComponentEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'settings';
end;

procedure TComponentEditor.ExecuteVerb(AIndex: Integer);
begin
end;

procedure TComponentEditor.PrepareItem(AIndex: Integer; AItem: TVerbItem);
begin
end;

procedure TComponentEditor.Edit;
begin
  if GetVerbCount > 0 then
    ExecuteVerb(0);
end;

procedure TComponentEditor.InitNewComponent;
begin
end;

procedure TComponentEditor.RequiresUnits(AUnits: TStrings);
begin
end;

constructor TVerbItem.Create(const ACaption: string; AOnClick: TProc);
begin
  inherited Create;
  Caption := ACaption;
  Enabled := True;
  OnClick := AOnClick;
end;

destructor TVerbItem.Destroy;
begin
  for var Item in FItems do
    Item.Free;
  inherited;
end;

function TVerbItem.Add(const ACaption: string; AOnClick: TProc): TVerbItem;
begin
  Result := TVerbItem.Create(ACaption, AOnClick);
  FItems := FItems + [Result];
end;

function TVerbItem.GetCount: Integer;
begin
  Result := Length(FItems);
end;

function TVerbItem.GetItem(AIndex: Integer): TVerbItem;
begin
  Result := FItems[AIndex];
end;

function TDefaultEditor.DefaultEventName: string;
begin
  for var Candidate in ['OnClick', 'OnChange', 'OnCreate', 'OnShow'] do
  begin
    var Info := GetPropInfo(Component, Candidate);
    if Assigned(Info) and (Info^.PropType^.Kind = tkMethod) and SameText(string(Info^.PropType^.Name), 'TNotifyEvent') then
      Exit(Candidate);
  end;
  Result := '';
  var List: PPropList := nil;
  var Count := GetPropList(Component.ClassInfo, [tkMethod], nil, False);
  if Count = 0 then
    Exit;
  GetMem(List, Count * SizeOf(PPropInfo));
  try
    GetPropList(Component.ClassInfo, [tkMethod], List, False);
    for var I := 0 to Count - 1 do
      if SameText(string(List^[I]^.PropType^.Name), 'TNotifyEvent') then
        Exit(string(List^[I]^.Name));
  finally
    FreeMem(List);
  end;
end;

procedure TDefaultEditor.Edit;
begin
  var EventName := DefaultEventName;
  if EventName <> '' then
    Designer.CreateEventHandler(Component, EventName);
end;

procedure TFormDesigner.CreateEventHandler(AComponent: TComponent; const AEventName: string);
begin
  if Assigned(FOnCreateEvent) then
    FOnCreateEvent(Self, AComponent, AEventName);
end;

procedure TFormDesigner.EditProperty(AComponent: TComponent; const APropertyName: string);
begin
  if Assigned(FOnEditProperty) then
    FOnEditProperty(Self, AComponent, APropertyName);
end;

function TFormDesigner.QuickEditRect(out ALeft, ATop, ASize: Single): Boolean;
const
  ButtonSize = 16;
  Gap = 5;
begin
  ALeft := 0;
  ATop := 0;
  ASize := ButtonSize;
  Result := Assigned(FOnQuickEdit) and Assigned(FSelected) and (FSelected <> FForm) and (FExtra.Count = 0);
  if not Result then
    Exit;
  var Left, Top: Single;
  FSelected.FormOrigin(Left, Top);
  { right of its top corner; no room there: above it, else under it }
  ALeft := Left + FSelected.Width + Gap;
  ATop := Top;
  if ALeft + ButtonSize <= FForm.Width then
    Exit;
  ALeft := Max(Left + FSelected.Width - ButtonSize, 0);
  ATop := Top - ButtonSize - Gap;
  if ATop < 0 then
    ATop := Top + FSelected.Height + Gap;
end;

function TFormDesigner.OnQuickEditButton(X, Y: Single): Boolean;
begin
  var Left, Top, Size: Single;
  Result := QuickEditRect(Left, Top, Size) and (X >= Left) and (X < Left + Size) and (Y >= Top) and (Y < Top + Size);
end;

type
  TQuickEditEntry = record
    ComponentClass: TComponentClass;
    Properties: TArray<string>;
  end;

var
  GQuickEdits: array of TQuickEditEntry;

procedure RegisterQuickEdit(AClass: TComponentClass; const AProperties: array of string);
begin
  var Entry: TQuickEditEntry;
  Entry.ComponentClass := AClass;
  SetLength(Entry.Properties, Length(AProperties));
  for var I := 0 to High(AProperties) do
    Entry.Properties[I] := AProperties[I];
  GQuickEdits := GQuickEdits + [Entry];
end;

function QuickEditProperties(AComponent: TComponent): TArray<string>;
const
  { what is set first on a component, whatever its class: those it has are shown }
  Usual: array[0..34] of string = ('Name', 'Caption', 'Text', 'TextHint', 'Checked', 'ItemIndex', 'Items', 'Lines',
    'Min', 'Max', 'Position', 'Value', 'Interval', 'SQL', 'Database', 'TableName', 'Driver', 'DataSet', 'DataSource', 'MasterSource',
    'DataField', 'ListSource', 'Action', 'ModalResult', 'Default', 'Cancel', 'ReadOnly', 'PasswordChar', 'MaxLength',
    'Picture', 'Stretch', 'Align', 'Enabled', 'Visible', 'Active');
begin
  Result := nil;
  var Best: TComponentClass := nil;
  for var Entry in GQuickEdits do
    if AComponent.InheritsFrom(Entry.ComponentClass) and ((Best = nil) or Entry.ComponentClass.InheritsFrom(Best)) then
    begin
      Best := Entry.ComponentClass;
      Result := Entry.Properties;
    end;
  if Assigned(Best) then
    Exit;
  for var PropertyName in Usual do
    if GetPropInfo(AComponent, PropertyName) <> nil then
      Result := Result + [PropertyName];
end;

{ a package going: the editors registered for its classes, and its editors, forgotten - they point into its
  image }
procedure ComponentEditorsModuleUnload(AModule: HMODULE);
begin
  var Kept: array of TEditorEntry := nil;
  for var Entry in GComponentEditors do
    if not InModule(Entry.ComponentClass, AModule) and not InModule(Entry.EditorClass, AModule) then
      Kept := Kept + [Entry];
  GComponentEditors := Kept;
  var QuickKept: array of TQuickEditEntry := nil;
  for var Entry in GQuickEdits do
    if not InModule(Entry.ComponentClass, AModule) then
      QuickKept := QuickKept + [Entry];
  GQuickEdits := QuickKept;
end;

procedure RegisterComponentEditor(AClass: TComponentClass; AEditor: TComponentEditorClass);
begin
  var Entry: TEditorEntry;
  Entry.ComponentClass := AClass;
  Entry.EditorClass := AEditor;
  GComponentEditors := GComponentEditors + [Entry];
end;

function GetComponentEditor(AComponent: TComponent; ADesigner: TFormDesigner): TComponentEditor;
begin
  Result := nil;
  if AComponent = nil then
    Exit;
  var Best: TComponentEditorClass := nil;
  var BestClass: TClass := nil;
  for var Entry in GComponentEditors do
    if AComponent.InheritsFrom(Entry.ComponentClass) and
      ((BestClass = nil) or Entry.ComponentClass.InheritsFrom(BestClass)) then
    begin
      Best := Entry.EditorClass;
      BestClass := Entry.ComponentClass;
    end;
  if Assigned(Best) then
    Result := Best.Create(AComponent, ADesigner);
end;

initialization
  AddModuleUnloadProc(ComponentEditorsModuleUnload);

finalization
  RemoveModuleUnloadProc(ComponentEditorsModuleUnload);

end.
