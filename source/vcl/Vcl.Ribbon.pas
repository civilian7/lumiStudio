{ Ribbon: a command surface with three levels, tab > group > item.

  Warning: what separates a ribbon from a toolbar is the 'behavior when width shrinks'. A toolbar clips overflow or
  pushes it into an overflow button, whereas in a ribbon the groups shrink themselves in stages
  (large buttons -> 3 rows of small buttons -> the whole group as one drop-down). This adaptive reduction is the
  core of this unit, and the rest (QAT, File button, contextual tabs, KeyTips) sits on top of it.

  Existing assets are used as they are: TCommand as the command model, ItemIcon/TSvgIcon for icons, TPopupMenu for
  drop-downs. KeyTip badges follow the existing accelerator display state (Vcl.Direct2D.ShowAccelerators: when Alt
  is pressed Windows reports it by WM_UPDATEUISTATE and TCustomForm updates that global). }
unit Vcl.Ribbon;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ControlEvents,
  Vcl.ActnList,
  System.Classes,
  System.Async,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Backstage,     { The screen the File button opens }
  Vcl.Bar,           { TPopupMenu: menu opened by drop-down and split }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Forms,          { Ancestor of TRibbonForm }
  Vcl.ImgList,
  Vcl.UIAProvider,
  Vcl.Themes,         { TDensity: the ribbon's default density }
  Vcl.Ribbon.Theme,   { Colors painted by the ribbon ('ribbon.*' tokens) }
  Vcl.Color;   { IAccessibleControl: screen readers and UI automation }
{$ENDREGION}

type
  /// <summary>Kind of ribbon item.</summary>
  TRibbonItemKind = (
    /// <summary>Ordinary button.</summary>
    rikButton,
    /// <summary>Button that keeps its pressed state.</summary>
    rikToggle,
    /// <summary>Button that opens a menu when pressed.</summary>
    rikDropdown,
    /// <summary>Button split into body and arrow: the body executes, the arrow opens a menu.</summary>
    rikSplit,
    /// <summary>Vertical separator.</summary>
    rikSeparator,
    /// <summary>Holds an arbitrary control (a combo etc.).</summary>
    rikControl,
    /// <summary>
    ///   Gallery that lays choices out horizontally (style list etc.). Fill <c>Choices</c>.
    /// </summary>
    rikGallery
  );

  /// <summary>The size the item wants. The ribbon may shrink it further if width is short.</summary>
  TRibbonItemSize = (
    /// <summary>Large button: icon on top, text below. Uses the whole group height.</summary>
    risLarge,
    /// <summary>Normal: icon and text side by side. One of 3 rows.</summary>
    risMedium,
    /// <summary>Small: icon only. One of 3 rows.</summary>
    risSmall
  );

  /// <summary>Stage to which a group has shrunk.</summary>
  TRibbonGroupState = (
    /// <summary>The specified size as is.</summary>
    rgsNormal,
    /// <summary>Large items are lowered to normal size too and filled into 3 rows.</summary>
    rgsCompact,
    /// <summary>In addition, ordinary buttons with a picture drop the text and keep only the picture.</summary>
    rgsSmall,
    /// <summary>The whole group collapses into one drop-down button.</summary>
    rgsCollapsed
  );

  /// <summary>
  ///   Stage of KeyTips (Alt badges). Office shows only the tab letters when Alt is pressed, and shows that
  ///   tab's item letters only after a tab is chosen.
  /// </summary>
  TRibbonKeyTipStage = (
    /// <summary>State without KeyTips (falls back to the Alt press when the host drives the stages).</summary>
    ktsNone,
    /// <summary>Stage 1: only tab letters are shown.</summary>
    ktsTabs,
    /// <summary>Stage 2: the chosen tab's item letters are shown.</summary>
    ktsItems
  );

  TRibbon = class;
  TRibbonTab = class;
  TRibbonGroup = class;
  TRibbonItem = class;

  /// <summary>When an item is pressed.</summary>
  /// <param name="ASender">The ribbon.</param>
  /// <param name="AItem">The item pressed.</param>
  TRibbonItemEvent = procedure(ASender: TObject; AItem: TRibbonItem) of object;

  /// <summary>When drawing one gallery cell: the app draws the preview of a choice itself.</summary>
  /// <param name="ASender">The ribbon.</param>
  /// <param name="AItem">The gallery item.</param>
  /// <param name="AChoice">Number of the choice to draw (order in <c>Choices</c>).</param>
  /// <param name="ACanvas">Canvas to draw on. The cell's background and border are already drawn.</param>
  /// <param name="ARect">Rectangle of the cell.</param>
  /// <param name="AHandled">Set True and the ribbon does not draw the default picture (stripes and name).</param>
  TRibbonDrawGalleryCellEvent = procedure(ASender: TObject; AItem: TRibbonItem; AChoice: Integer;
    ACanvas: TD2DCanvas; const ARect: TRect; var AHandled: Boolean) of object;

  /// <summary>When a group's dialog launcher is pressed.</summary>
  /// <param name="ASender">The ribbon.</param>
  /// <param name="AGroup">The group.</param>
  TRibbonGroupEvent = procedure(ASender: TObject; AGroup: TRibbonGroup) of object;

  /// <summary>One command in a ribbon group.</summary>
  TRibbonItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FCaption: string;
    FChecked: Boolean;
    FChoiceIndex: Integer;
    FChoices: TStrings;
    FCommandName: string;
    FFinishesEdit: Boolean;
    FControl: TControl;
    FControlWidth: Integer;
    FCellWidth: Integer;
    FDescription: string;
    FDropdownMenu: TPopupMenu;
    FEnabled: Boolean;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FKeyTip: string;
    FKind: TRibbonItemKind;
    FShortcutText: string;
    FSize: TRibbonItemSize;
    FVisible: Boolean;

    FOnClick: TNotifyEvent;

    { Layout result: shared by drawing and hit testing. }
    FBounds: TRect;
    FEffSize: TRibbonItemSize;
    { Index of the leftmost choice visible in the gallery (moved with ▲▼). }
    FGalleryTop: Integer;
    procedure SetShortcutText(const AValue: string);
    procedure SetKeyTip(const AValue: string);
    procedure SetHint(const AValue: string);

    procedure ChoicesChanged(ASender: TObject);
    procedure SetChoiceIndex(AValue: Integer);
    procedure SetChoices(AValue: TStrings);
    procedure SetDescription(const AValue: string);

    function  GetGroup: TRibbonGroup;
    function  GetRibbon: TRibbon;
    procedure SetCaption(const AValue: string);
    procedure SetChecked(AValue: Boolean);
    procedure SetCommandName(const AValue: string);
    procedure SetControl(AValue: TControl);
    procedure SetControlWidth(AValue: Integer);
    procedure SetCellWidth(AValue: Integer);
    procedure SetDropdownMenu(AValue: TPopupMenu);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetKind(AValue: TRibbonItemKind);
    procedure SetSize(AValue: TRibbonItemSize);
    procedure SetVisible(AValue: Boolean);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    function GetDisplayName: string; override;
  public
    /// <summary>Sends the click: the handler if there is a separate one, otherwise executes the linked action.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>The caption actually shown: taken from the linked command if it has no value of its own.</summary>
    /// <returns>Caption string.</returns>
    function DisplayCaption: string;
    /// <summary>The icon name actually drawn: taken from the linked command if it has no value of its own.</summary>
    /// <returns>SVG icon name.</returns>
    function DisplayIcon: string;
    /// <summary>Actual enabled state: if the command is disabled, the item is disabled too.</summary>
    /// <returns>True if enabled.</returns>
    function DisplayEnabled: Boolean;
    /// <summary>Actual checked state: reflects the command's Checked.</summary>
    /// <returns>True if checked.</returns>
    function DisplayChecked: Boolean;

    /// <summary>The group containing this item.</summary>
    property Group: TRibbonGroup read GetGroup;
    /// <summary>The ribbon this item belongs to.</summary>
    property Ribbon: TRibbon read GetRibbon;
    /// <summary>Rectangle this item occupied in the last layout (client coordinates).</summary>
    property Bounds: TRect read FBounds;
    /// <summary>The size actually drawn after reduction.</summary>
    property EffectiveSize: TRibbonItemSize read FEffSize;
  published
    /// <summary>Action to link. Caption, enabled, visible, hint, icon and check follow the action, and pressing executes
///   it.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>Text to show. If empty, the caption of <see cref="CommandName"/> is used.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Pressed state of a toggle item.</summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary>Index of the choice selected in <c>rikGallery</c>.</summary>
    property ChoiceIndex: Integer read FChoiceIndex write SetChoiceIndex default -1;
    /// <summary>The choices <c>rikGallery</c> lays out.</summary>
    property Choices: TStrings read FChoices write SetChoices;
    /// <summary>
    ///   Name of the command to link (in <c>TCommandManager</c>). Caption, icon, enabled and checked are delegated.
    /// </summary>
    /// <remarks>
    ///   Warning: <see cref="OnClick"/> still occurs when a command is linked: the command does not replace
    ///   <c>OnClick</c> but is one more thing placed before it. To avoid doing the same thing twice, fill only one
    ///   (for the detailed contract see <see cref="TRibbon.ExecuteItem"/>).
    /// </remarks>
    property CommandName: string read FCommandName write SetCommandName;
    /// <summary>Whether to commit the field being typed to its value before executing. If it cannot become a value,
/// it does not execute.</summary>
    /// <remarks>Turn it off for items that handle or discard the text being typed. A command also checks its own
    /// <c>FinishesEdit</c>.</remarks>
    property FinishesEdit: Boolean read FFinishesEdit write FFinishesEdit default True;
    /// <summary>Control to host when <c>rikControl</c>.</summary>
    property Control: TControl read FControl write SetControl;
    /// <summary>Width of <c>rikControl</c> (96 DPI logical value). If 0, the control's current width.</summary>
    property ControlWidth: Integer read FControlWidth write SetControlWidth default 0;
    /// <summary>Width of one <c>rikGallery</c> cell (96 DPI logical value). If 0, the default width.</summary>
    /// <remarks>Widen it enough for the preview when drawing cells yourself
    /// (<see cref="TRibbon.OnDrawGalleryCell"/>).</remarks>
    property CellWidth: Integer read FCellWidth write SetCellWidth default 0;
    /// <summary>
    ///   Menu that <c>rikDropdown</c> / <c>rikSplit</c> opens.
    /// </summary>
    /// <remarks>
    ///   If not set, a menu is built from <see cref="Choices"/>, and if that is empty too only the ribbon's
    ///   <c>OnItemDropdown</c> event occurs. With none of the three, nothing happens.
    /// </remarks>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
    /// <summary>
    ///   Body of the large tooltip. If empty, a one-line tooltip with only the title appears.
    /// </summary>
    /// <remarks>
    ///   Warning: an Office tooltip has three lines, 'title + description + shortcut'. A tooltip that only repeats
    ///   the name carries no information; the description should say what the command does.
    /// </remarks>
    property Description: string read FDescription write SetDescription;
    /// <summary>Whether enabled. If the command is disabled, it is disabled regardless of this value.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>Text used as the tooltip title. If empty, the caption.</summary>
    property Hint: string read FHint write SetHint;
    /// <summary>SVG icon name (global registry key).</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Index into the ribbon's <c>Images</c>. If set, takes precedence over <see cref="IconName"/>.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>Letters shown as a badge on this item when navigating with Alt.</summary>
    property KeyTip: string read FKeyTip write SetKeyTip;
    /// <summary>Item kind.</summary>
    property Kind: TRibbonItemKind read FKind write SetKind default rikButton;
    /// <summary>Shortcut notation written at the right of the large tooltip (e.g. <c>'Ctrl+V'</c>).</summary>
    property ShortcutText: string read FShortcutText write SetShortcutText;
    /// <summary>The wanted size. The ribbon may lower it if width is short.</summary>
    property Size: TRibbonItemSize read FSize write SetSize default risMedium;
    /// <summary>Whether visible.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>When pressed. If a command is linked, the command executes first, then this occurs.</summary>
    /// <remarks>
    ///   Warning: it is not skipped even with a <see cref="CommandName"/>: "common action + something extra
    ///   only here" can be used together (for the detailed contract see <see cref="TRibbon.ExecuteItem"/>).
    /// </remarks>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>List of items in a group.</summary>
  TRibbonItems = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TRibbonItem;
    procedure SetItem(AIndex: Integer; AValue: TRibbonItem);
  protected
    /// <summary>The ribbon holding this collection. <c>nil</c> if none.</summary>
    /// <remarks>
    ///   Warning: it asks the owner directly. Going through item 0, as in <c>Items[0].Ribbon</c>, would need
    ///   a <c>Count &gt; 0</c> guard and the screen would not update when the last item is deleted. The
    ///   collection knows its owner, so it can find the ribbon regardless of the item count.
    /// </remarks>
    /// <returns>The owning ribbon. <c>nil</c> if not attached yet.</returns>
    function  OwnerRibbon: TRibbon;
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds one item.</summary>
    /// <returns>The added item.</returns>
    function Add: TRibbonItem;
    /// <summary>Adds a button with the given caption, icon and size.</summary>
    /// <param name="ACaption">Caption.</param>
    /// <param name="AIconName">SVG icon name.</param>
    /// <param name="ASize">Wanted size.</param>
    /// <returns>The added item.</returns>
    function AddButton(const ACaption, AIconName: string;
      ASize: TRibbonItemSize = risMedium): TRibbonItem;
    /// <summary>Adds a separator.</summary>
    /// <returns>The added item.</returns>
    function AddSeparator: TRibbonItem;

    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TRibbonItem read GetItem write SetItem; default;
  end;

  /// <summary>A bundle of commands in a tab. The caption is below, and it shrinks in stages when width is
/// short.</summary>
  TRibbonGroup = class(TCollectionItem)
  private
    FCaption: string;
    FIconName: string;
    FItems: TRibbonItems;
    FKeyTip: string;
    FShowLauncher: Boolean;
    FLauncherKeyTip: string;
    FShrinkPriority: Integer;
    FVisible: Boolean;

    FOnLauncherClick: TNotifyEvent;

    { Layout result. }
    FBounds: TRect;
    FLauncherRect: TRect;
    FState: TRibbonGroupState;
    procedure SetKeyTip(const AValue: string);

    function  GetRibbon: TRibbon;
    function  GetTab: TRibbonTab;
    procedure SetCaption(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetItems(AValue: TRibbonItems);
    procedure SetShowLauncher(AValue: Boolean);
    procedure SetShrinkPriority(AValue: Integer);
    procedure SetVisible(AValue: Boolean);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>The tab containing this group.</summary>
    property Tab: TRibbonTab read GetTab;
    /// <summary>The ribbon this group belongs to.</summary>
    property Ribbon: TRibbon read GetRibbon;
    /// <summary>Rectangle the group occupied in the last layout.</summary>
    property Bounds: TRect read FBounds;
    /// <summary>Reduction stage decided in the last layout.</summary>
    property State: TRibbonGroupState read FState;
  published
    /// <summary>Name written below the group.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Icon shown as representative when collapsed (<c>rgsCollapsed</c>).</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Sub-items. Edited in the form designer's collection editor.</summary>
    property Items: TRibbonItems read FItems write SetItems;
    /// <summary>Badge letters for Alt navigation.</summary>
    property KeyTip: string read FKeyTip write SetKeyTip;
    /// <summary>If True, a dialog launcher (small arrow) is drawn at the bottom right of the group.</summary>
    property ShowLauncher: Boolean read FShowLauncher write SetShowLauncher default False;
    /// <summary>KeyTip of the dialog launcher (such as Office's 'FN', 'PG').</summary>
    property LauncherKeyTip: string read FLauncherKeyTip write FLauncherKeyTip;
    /// <summary>
    ///   Order of shrinking when width is short. Groups with larger values shrink first, and among equals the right
    ///   one first (gives an order like Word's 'Paragraph before Styles').
    /// </summary>
    property ShrinkPriority: Integer read FShrinkPriority write SetShrinkPriority default 0;
    /// <summary>Whether visible.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>When the dialog launcher is pressed.</summary>
    property OnLauncherClick: TNotifyEvent read FOnLauncherClick write FOnLauncherClick;
  end;

  /// <summary>List of groups in a tab.</summary>
  TRibbonGroups = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TRibbonGroup;
    procedure SetItem(AIndex: Integer; AValue: TRibbonGroup);
  protected
    /// <summary>The ribbon holding this collection. <c>nil</c> if none.</summary>
    /// <returns>The owning ribbon. <c>nil</c> if not attached yet.</returns>
    function  OwnerRibbon: TRibbon;
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds one group.</summary>
    /// <param name="ACaption">Group name.</param>
    /// <returns>The added group.</returns>
    function Add(const ACaption: string = ''): TRibbonGroup;

    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TRibbonGroup read GetItem write SetItem; default;
  end;

  /// <summary>One tab of the ribbon.</summary>
  TRibbonTab = class(TCollectionItem)
  private
    FCaption: string;
    FContextColor: TColor;
    FContextName: string;
    FGroups: TRibbonGroups;
    FKeyTip: string;
    FVisible: Boolean;

    { Layout result. }
    FTabRect: TRect;
    procedure SetKeyTip(const AValue: string);

    function  GetRibbon: TRibbon;
    procedure SetCaption(const AValue: string);
    procedure SetContextColor(AValue: TColor);
    procedure SetContextName(const AValue: string);
    procedure SetGroups(AValue: TRibbonGroups);
    procedure SetVisible(AValue: Boolean);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>The ribbon this tab belongs to.</summary>
    property Ribbon: TRibbon read GetRibbon;
    /// <summary>Rectangle the tab header occupied in the last layout.</summary>
    property TabRect: TRect read FTabRect;
  published
    /// <summary>Name written on the tab header.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Name of the contextual tab set. If not empty, it is a contextual tab and a colored band grouping
    ///   those with the same name is laid above the tab headers.
    /// </summary>
    /// <remarks>
    ///   Used like 'Table Tools' appearing when a table is selected: turn <see cref="Visible"/> on and off according
    ///   to the situation.
    /// </remarks>
    property ContextName: string read FContextName write SetContextName;
    /// <summary>Color of the contextual band. <c>clNone</c> means the theme accent color.</summary>
    property ContextColor: TColor read FContextColor write SetContextColor default clNone;
    /// <summary>The groups of this tab.</summary>
    property Groups: TRibbonGroups read FGroups write SetGroups;
    /// <summary>Badge letters for Alt navigation.</summary>
    property KeyTip: string read FKeyTip write SetKeyTip;
    /// <summary>Whether visible. Contextual tabs appear and disappear by this value.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>List of ribbon tabs.</summary>
  TRibbonTabs = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TRibbonTab;
    procedure SetItem(AIndex: Integer; AValue: TRibbonTab);
  protected
    /// <summary>The ribbon holding this collection. <c>nil</c> if none.</summary>
    /// <returns>The owning ribbon. <c>nil</c> if not attached yet.</returns>
    function  OwnerRibbon: TRibbon;
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds one tab.</summary>
    /// <param name="ACaption">Tab name.</param>
    /// <returns>The added tab.</returns>
    function Add(const ACaption: string = ''): TRibbonTab;

    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TRibbonTab read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Ribbon: lays out commands as tabs, groups and items, and groups shrink in stages as width
  ///   decreases.
  /// </summary>
  /// <remarks>
  ///   <code>
  ///   var LTab := Ribbon.Tabs.Add('홈');
  ///   var LGrp := LTab.Groups.Add('클립보드');
  ///   LGrp.Items.AddButton('붙여넣기', 'clipboard', risLarge);
  ///   LGrp.Items.AddButton('잘라내기', 'scissors', risMedium);
  ///   LGrp.ShowLauncher := True;
  ///   </code>
  ///   <para>Warning: set <c>Align</c> to <c>alTop</c> and let the ribbon decide the height; the height needed
  ///   varies as the tab row, group area and contextual band are turned on and off.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TRibbon = class(TCustomControl, IAccessibleControl)
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
    /// <summary>True: standard actions are applied to the control that had focus before the ribbon was
/// pressed.</summary>
    function GivesCommands: Boolean; override;
  private
    FActiveTabIndex: Integer;
    FApplicationCaption: string;
    FApplicationKeyTip: string;
    FBackstage: TBackstage;
    FGroupHeight: Integer;
    FImages: TImageList;
    FMinimized: Boolean;
    FQuickAccess: TRibbonItems;
    FShowApplicationButton: Boolean;
    FShowQuickAccess: Boolean;
    { Puts the quick access toolbar on the title bar (Office). Holds the raised buttons and their original items side by side. }
    FQuickAccessInTitleBar: Boolean;
    FCaptionQatButtons: System.Classes.TList;   { TCaptionButtonItem }
    FCaptionQatItems: System.Classes.TList;     { TRibbonItem }
    FCaptionQatStale: Boolean;
    FTabs: TRibbonTabs;

    FOnApplicationClick: TNotifyEvent;
    FOnGroupLauncherClick: TRibbonGroupEvent;
    FOnItemClick: TRibbonItemEvent;
    FOnItemDropdown: TRibbonItemEvent;
    FOnTabChange: TNotifyEvent;
    FOnDrawGalleryCell: TRibbonDrawGalleryCellEvent;

    { Layout result, shared by drawing and hit testing. }
    FAppRect: TRect;
    FContextBandRect: TRect;
    FGroupAreaRect: TRect;
    FLayoutValid: Boolean;
    FMinButtonRect: TRect;
    FQatCustomRect: TRect;
    FQatRect: TRect;
    FTabStripRect: TRect;

    { Interaction state. }
    FHotGroup: TRibbonGroup;
    { Group whose launcher button the mouse is over }
    FHotLauncher: TRibbonGroup;
    { Whether it was minimized before the tab press: the first press expands temporarily, so double-click is judged by this }
    FTabPressMinimized: Boolean;
    FHotItem: TRibbonItem;
    FHotTab: Integer;
    FPressedItem: TRibbonItem;
    { Warning: item holding the keyboard focus. nil means it is on the tab row (while the ribbon has focus).
      Kept apart from hot (mouse): the keyboard position must not move when the mouse passes. }
    FKeyItem: TRibbonItem;
    { Colors to draw this time: the style sheet's part colors (::tab, ::card, ::item, ::group) laid over the theme's 'ribbon.*' tokens }
    FColors: array[TRibbonColor] of TColor;
    FColorsReady: Boolean;
    { Whether operating by keyboard: no focus rectangle is drawn on a tab pressed with the mouse (like Word) }
    FKeyboardActive: Boolean;
    { Item ExecuteItem is running now. If a callback deletes it, ItemRemoved sets this to nil. }
    FExecutingItem: TRibbonItem;
    { Last mouse position: used to highlight 'which piece within an item', such as gallery buttons. }
    FMouseX: Integer;
    FMouseY: Integer;

    { Whether Alt was pressed alone: canceled if another key intervenes (so badges do not appear on Alt+Tab etc.). }
    FAltAlone: Boolean;

    { Warning: KeyTip stage 2: after Alt -> tab letter it 'enters' that tab and reads the next letters as item KeyTips.
      -1 means stage 1 (tab selection). }
    FKeyTipTab: Integer;
    FKeyTipStage: TRibbonKeyTipStage;
    { State in which a tab was pressed on a minimized ribbon and it is expanded only temporarily. Executing or pressing outside collapses it again. }
    FTempExpanded: Boolean;
    { Whether Align was changed to alNone for the temporary expansion (needed when reverting). }
    FFloatRestore: Boolean;
    { Depth counted while a drop-down popup is open: clicks during it are not 'outside'. }
    FPopupDepth: Integer;

    { Panel shown by pressing a collapsed group (Office: the whole group appears as is). The panel is another instance of
      this class drawing only one group: the panel has FPopupOwner (the original ribbon) and FPopupGroup (the group to
      show) filled, and the original ribbon has FGroupPopup (the floating panel). Groups and items are not copied; the originals are used. }
    FPopupOwner: TRibbon;
    FPopupGroup: TRibbonGroup;
    FPopupBounds: TRect;
    FPopupLauncherRect: TRect;
    FGroupPopup: TRibbon;
    FGroupPopupWindow: TWinControl;
    { Item chosen in the panel: executed after the panel closes (so a handler showing a dialog is not inside the panel's loop). }
    FPendingItem: TRibbonItem;
    { Expanded gallery panel (Office: all choices appear as a grid). The panel is another instance of this class drawing only the grid:
      the panel has FPopupOwner, FPopupGallery (the expanded gallery) and FGalleryHot (cell with mouse or keyboard),
      and the opener has FGalleryWindow (the floating panel) and FPendingChoice (cell chosen in the panel) filled. }
    FPopupGallery: TRibbonItem;
    FGalleryHot: Integer;
    { Row shown at the top when the panel scrolls }
    FGalleryPanelTop: Integer;
    { Owner side: the gallery panel currently open (wheel is passed to it) }
    FGalleryPanel: TRibbon;
    FGalleryWindow: TWinControl;
    FPendingChoice: Integer;
    { Letters typed so far for KeyTips (multi-letter KeyTips: 'ZC', 'JT'). }
    FKeyTipTyped: string;
    { KeyTips of the tab row: collected to lay them on after the panel is drawn }
    FTabKeyTipRects: TArray<TRect>;
    FTabKeyTipTexts: TArray<string>;
    { A minimized ribbon is only the tab row, so there is no room for the lower half of badges. Only then does a layer laid over the form draw them instead }
    FKeyTipLayer: TGraphicControl;
    FKeyTipLayerWanted: Boolean;
    FAlive: IAliveToken;

    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure CMDialogChar(var AMsg: TCMDialogChar); message CM_DIALOGCHAR;

    function  GetActiveTab: TRibbonTab;
    procedure SetActiveTabIndex(AValue: Integer);
    procedure SetApplicationCaption(const AValue: string);
    function  DisplayApplicationCaption: string;
    procedure SetBackstage(AValue: TBackstage);
    procedure SetGroupHeight(AValue: Integer);
    procedure SetImages(AValue: TImageList);
    procedure SetMinimized(AValue: Boolean);
    procedure SetQuickAccess(AValue: TRibbonItems);
    procedure SetShowApplicationButton(AValue: Boolean);
    procedure SetShowQuickAccess(AValue: Boolean);
    procedure SetQuickAccessInTitleBar(AValue: Boolean);
    /// <summary>The form that can draw caption buttons (TFramelessForm); nil during design or for other
/// forms.</summary>
    function  CaptionHost: TFramelessForm;
    /// <summary>Whether the quick access toolbar is on the title bar now.</summary>
    function  QuickAccessMerged: Boolean;
    /// <summary>Whether there is a quick access toolbar row inside the ribbon.</summary>
    function  QuickAccessRowShown: Boolean;
    /// <summary>Matches the title bar buttons to the quick access toolbar (touches only those the ribbon
/// added).</summary>
    procedure SyncCaptionQuickAccess;
    procedure RemoveCaptionQuickAccess;
    procedure CaptionQuickAccessClick(ASender: TObject);
    procedure CaptionCustomizeClick(ASender: TObject);
    /// <summary>The backstage opened or closed: keeps the title bar and hides the quick access buttons on it.</summary>
    procedure BackstageOpenChange(ASender: TObject);
    procedure SetTabs(AValue: TRibbonTabs);

    function  ScF(AValue: Single): Single;

    { --- Deletions reported by the collections --- }
    /// <summary>Called by the collection right before an item is freed; breaks the state pointing at it.</summary>
    /// <remarks>
    ///   Warning: without this notification a freed object was dereferenced. <c>FHotItem</c> and
    ///   <c>FPressedItem</c> were cleared only on the mouse path, but if the item under the mouse was deleted from
    ///   code (removing a gallery entry, rebuilding tabs by a command, deleting itself inside
    ///   <c>OnItemClick</c>), the next <c>MouseMove</c> read <c>FHotItem.Kind</c>. <c>Assigned</c> does not filter
    ///   out a freed pointer.
    /// </remarks>
    /// <param name="AItem">The item being freed.</param>
    procedure ItemRemoved(AItem: TRibbonItem); virtual;
    /// <summary>Called by the collection right before a group is freed; breaks the state pointing at it.</summary>
    /// <param name="AGroup">The group being freed.</param>
    procedure GroupRemoved(AGroup: TRibbonGroup); virtual;
    /// <summary>Brings the active tab number back into range after the tab list changed.</summary>
    /// <remarks>
    ///   Warning: deleting a tab left <c>FActiveTabIndex</c> out of range and <see cref="TRibbon.ActiveTab"/>
    ///   became <c>nil</c>: no AV, but the whole ribbon body was empty. The setter clamps, but the deletion
    ///   path did not go through the setter.
    /// </remarks>
    procedure ValidateActiveTab; virtual;

    { --- Layout --- }
    procedure Relayout;
    procedure LayoutTabStrip;
    procedure LayoutGroups;
    /// <summary>
    ///   Empties the item spots of tabs not visible now (and all tabs when minimized) and hides the hosted
    ///   controls.
    /// </summary>
    procedure HideInactiveItems;
    function  MeasureGroup(AGroup: TRibbonGroup; AState: TRibbonGroupState): Integer;
    procedure PlaceGroupItems(AGroup: TRibbonGroup; const ARect: TRect);
    function  MeasureItem(AItem: TRibbonItem; ASize: TRibbonItemSize): Integer;
    function  HasContextTabs: Boolean;
    /// <summary>Adjusts if a tab appearing or disappearing changed the needed height (contextual band).</summary>
    procedure AdjustHeight;
    /// <summary>Groups that can be drawn and pressed now: those of the visible tab, or that one group in a collapsed
/// group's panel.</summary>
    function  ShownGroups: TArray<TRibbonGroup>;
    function  GroupBounds(AGroup: TRibbonGroup): TRect;
    function  GroupLauncher(AGroup: TRibbonGroup): TRect;
    function  GroupState(AGroup: TRibbonGroup): TRibbonGroupState;
    /// <summary>Size an item takes at that reduction stage.</summary>
    function  SizeInState(AItem: TRibbonItem; AState: TRibbonGroupState): TRibbonItemSize;
    /// <summary>Same as pressing the group's dialog launcher.</summary>
    procedure LauncherClick(AGroup: TRibbonGroup);
    /// <summary>The ribbon that has the events: the original ribbon in a collapsed group's panel.</summary>
    function  EventRibbon: TRibbon;
    function  TabFontSize: Integer;
    function  GalleryCellWidth(AItem: TRibbonItem): Integer;
    /// <summary>Draws one gallery cell (paragraph preview and name); cells in the ribbon and in the expanded panel
/// are the same.</summary>
    procedure PaintGalleryCell(const ACell: TRect; AItem: TRibbonItem; AChoice: Integer; AHot: Boolean);
    /// <summary>Position of that cell in the expanded gallery panel.</summary>
    function  GalleryPanelCell(AChoice: Integer): TRect;
    function  GalleryPanelCellAt(AX, AY: Integer): Integer;
    procedure PaintGalleryPanel;
    function  GalleryPanelRows: Integer;
    /// <summary>Scrolls the panel so that the cell is visible.</summary>
    procedure ShowGalleryPanelCell(AChoice: Integer);
    /// <summary>A cell was chosen in the expanded gallery panel: closes the panel and the opener executes.</summary>
    procedure PickGalleryPanelCell(AChoice: Integer);
    /// <summary>
    ///   Keys the ribbon sees first wherever the focus is in the window (Alt alone = KeyTips, KeyTip letters,
    ///   Ctrl+F1). If True the key ends here.
    /// </summary>
    function  HookKey(AKey: Word; ADown, ARepeat: Boolean): Boolean;
    /// <summary>Closes the floating panel of a collapsed group (nothing happens if there is none).</summary>
    procedure CloseGroupPopup;

    { --- Rendering --- }
    /// <summary>Reads the colors again from the theme and style sheet, once per paint.</summary>
    procedure ResolveColors;
    function  ColorOf(AColor: TRibbonColor): TColor;
    procedure PaintTabStrip;
    procedure PaintMinimizeButton;
    procedure PaintContextBand;
    procedure PaintQuickAccess;
    procedure PaintGroupArea;
    procedure PaintGroup(AGroup: TRibbonGroup);
    procedure PaintItem(AItem: TRibbonItem; AGroup: TRibbonGroup);
    function KeyTipShown(const AText: string; AStage: TRibbonKeyTipStage): Boolean;
    procedure PaintKeyTip(const ARect: TRect; const AText: string;
      AStage: TRibbonKeyTipStage);
    procedure DrawKeyTipBox(ACanvas: TD2DCanvas; const ARect: TRect; const AText: string; AOnBottomEdge: Boolean);
    procedure SyncKeyTipLayer;
    procedure AddTabKeyTip(const ARect: TRect; const AText: string);
    procedure PaintTabKeyTips;

    { --- Actions --- }
    function  BuildItemHint(AItem: TRibbonItem): string;
    /// <summary>Supplementary description for screen readers: only when the large tooltip has more than the name
/// (shortcut, description).</summary>
    function  UIAItemHelp(AItem: TRibbonItem): string;
    /// <summary>
    ///   Temporarily expands a minimized ribbon as a panel floating over the body (Office convention).
    /// </summary>
    procedure BeginTempExpand;
    procedure CollapseTemporary;
    /// <summary>
    ///   Stops the parent's repainting altogether during the transition. Always pair it with
    ///   <see cref="EndLayoutFreeze"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: the reason the ribbon flashed black only when shrinking is that only shrinking creates
    ///   'an area nobody has painted yet' (when growing, the ribbon paints that spot itself).
    ///   Redrawing after the transition is too late: the <c>SetWindowPos</c> during rearrangement already puts that
    ///   intermediate state on screen. Depending on DWM composition timing it may or may not show, so sometimes
    ///   it flickered and sometimes not.
    ///   So intermediate frames are prevented and it draws only once at the end
    ///   (the same idiom <c>TErdViewer</c> and <c>TPageControl</c> use).
    /// </remarks>
    procedure BeginLayoutFreeze;
    /// <summary>Turns repainting back on and synchronously repaints parent and siblings at once.</summary>
    procedure EndLayoutFreeze;
    /// <summary>
    ///   Collapses again if outside the floating ribbon was pressed. Called by the mouse hook.
    /// </summary>
    /// <param name="AScreenPt">Screen coordinates of the press.</param>
    procedure CollapseIfOutside(const AScreenPt: TPoint);
    /// <summary>Collects the items of the current tab that the keyboard can reach, in screen order.</summary>
    /// <remarks>
    ///   Warning: filtered by the same conditions as drawing: items not laid out (empty <c>Bounds</c>),
    ///   hidden or disabled, and separators are excluded. Hosted controls (<c>rikControl</c>) are excluded too:
    ///   the control takes focus itself, so the ribbon holding it would make two layers.
    ///   Focus on something not on screen leaves no way to know where it is.
    /// </remarks>
    /// <returns>Array in screen order (group -> item). Empty if none.</returns>
    function  KeyItems: TArray<TRibbonItem>;
    /// <summary>Moves the keyboard position by <paramref name="ADelta"/>.</summary>
    /// <param name="ADelta">+1 next, -1 previous.</param>
    procedure MoveKeyItem(ADelta: Integer);
    /// <summary>Moves to an item in the row above or below. False if there is no item in that direction.</summary>
    function  MoveKeyItemVertical(ADown: Boolean): Boolean;
    /// <summary>Same as pressing the application button.</summary>
    procedure ApplicationButtonClick;
    function  IsApplicationKeyTipStored: Boolean;
    /// <summary>Moves the keyboard position to the given item and redraws.</summary>
    /// <param name="AItem">Item to seat. <c>nil</c> goes up to the tab row.</param>
    procedure SetKeyItem(AItem: TRibbonItem);
    /// <summary>Activates an item without coordinates: the default action used by keyboard and accessibility.</summary>
    /// <remarks>
    ///   Warning: the mouse branches by where in the item it pressed (gallery cell, split arrow), but the
    ///   keyboard has no such coordinates. Here the primary action is chosen: only kinds whose main job is
    ///   opening a menu are opened, the rest are executed.
    ///   To open explicitly, use Alt+↓ or F4.
    /// </remarks>
    /// <param name="AItem">Item to activate. Nothing happens if <c>nil</c> or disabled.</param>
    procedure ActivateItem(AItem: TRibbonItem);
    /// <summary>Executes one item, calling all of command, item event and ribbon event.</summary>
    /// <remarks>
    ///   <para>Warning: there are three execution paths and they do not block each other. The order:</para>
    ///   <para>1. The command <see cref="TRibbonItem.CommandName"/> points to: an action meaning the same across
    ///   the whole app.<br/>
    ///   2. <see cref="TRibbonItem.OnClick"/>: handling that exists only for this item.<br/>
    ///   3. <see cref="TRibbon.OnItemClick"/>: the place passed whichever item was pressed
    ///   (logging, statistics etc.).</para>
    ///   <para>Warning: <c>OnClick</c> is not skipped even with a command. Skipping it would make
    ///   <c>OnClick</c> silently dead code the moment <c>CommandName</c> is filled: it compiles and the screen
    ///   looks fine but only the work disappears, which is very hard to notice. Filling both is natural during a
    ///   migration, and the combination "common action + something extra only here" is useful itself. If you do
    ///   not want the same thing done twice, fill only one; the control does not judge that for you.</para>
    ///   <para>The checked state of a toggle (<c>rikToggle</c>) belongs to the command if there is one;
    ///   flipping it in the control first would disagree with the command's state.</para>
    /// </remarks>
    /// <param name="AItem">The item to execute. Does nothing if <c>nil</c> or disabled.</param>
    procedure ExecuteItem(AItem: TRibbonItem);
    { a menu item's handler for one item. Made in a routine, not in the loop that fills the menu: the loop's variables,
      inline ones too, are one for all its passes }
    function ExecuteHandler(AItem: TRibbonItem; AChoiceIndex: Integer = -1): TNotifyProc;
    function ToggleHandler(AItem: TRibbonItem): TNotifyProc;
    function  GalleryCellAt(AItem: TRibbonItem; AX: Integer): Integer;
    /// <summary>
    ///   Area taken by the button band (▲▼⌄) at the right of a gallery. Empty rectangle if not a gallery.
    /// </summary>
    function  GalleryButtonStrip(AItem: TRibbonItem): TRect;
    /// <summary>
    ///   Which gallery button the coordinates are on: 0=up, 1=down, 2=expand, -1=none.
    /// </summary>
    function  GalleryButtonAt(AItem: TRibbonItem; AX, AY: Integer): Integer;
    /// <summary>Scrolls a gallery left and right (one cell at a time).</summary>
    /// <param name="AItem">Target gallery item.</param>
    /// <param name="ADelta">-1=left, +1=right.</param>
    procedure ScrollGallery(AItem: TRibbonItem; ADelta: Integer);
    procedure ShowGalleryDropdown(AItem: TRibbonItem);
    procedure ShowGroupDropdown(AGroup: TRibbonGroup; AKeyTips: Boolean = False);
    /// <summary>Opens the 'customize' menu at the right end of the QAT.</summary>
    procedure ShowQuickAccessMenu;
    /// <summary>
    ///   Shows a menu while keeping <c>FPopupDepth</c> raised, so that a floating ribbon does not mistake a menu
    ///   click for an 'outside click' and collapse first.
    /// </summary>
    /// <param name="AMenu">Menu to show.</param>
    /// <param name="AX">Screen X.</param>
    /// <param name="AY">Screen Y.</param>
    procedure PopupMenuAt(AMenu: TPopupMenu; AX, AY: Integer);
    /// <summary>
    ///   Opens an item's drop-down. Looks in the order <c>DropdownMenu</c> → <c>Choices</c> →
    ///   <c>OnItemDropdown</c> and uses the first one present.
    /// </summary>
    procedure ShowItemDropdown(AItem: TRibbonItem);
    /// <summary>
    ///   Area taken by the arrow side of a split button. Empty rectangle if not split.
    /// </summary>
    /// <remarks>
    ///   Warning: a large button has a bottom band, a small or normal one a right band, like Office.
    ///   Body and arrow do different things, so the two areas must be separate.
    /// </remarks>
    function  SplitArrowRect(AItem: TRibbonItem): TRect;

    { --- UIA (accessibility) helpers --- }
    /// <summary>Gets an item back by UIA element Id. nil if not found.</summary>
    function  UIAItemById(AId: Integer): TRibbonItem;
    /// <summary>Gets a (collapsed) group back by UIA element Id. nil if not found.</summary>
    function  UIAGroupById(AId: Integer): TRibbonGroup;
    /// <summary>Converts a client rectangle to screen coordinates (UIA uses screen coordinates).</summary>
    function  UIAScreenRect(const ARect: TRect): TRect;
    function  IsQuickAccessStored: Boolean;
    function  IsTabsStored: Boolean;
  protected
    function  FollowsFormFont: Boolean; override;
    /// <summary>Tab or button at the point during design.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>Clicking a tab during design switches to it.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    procedure DblClick; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
      AMousePos: TPoint): Boolean; override;
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Loaded; override;
    procedure Resize; override;
    /// <summary>Discards the layout when a font or scale change changed text widths.</summary>
    /// <remarks>
    ///   Warning: the ribbon measures and keeps item and group widths with <c>MeasureItem</c>/
    ///   <c>MeasureGroup</c> (<c>FLayoutValid</c>). The ancestor's default implementation only repaints, so without
    ///   this hook widths computed with the old text widths remain after a font change and captions are cut:
    ///   it shows only on long items, leading you to look for the cause outside layout.
    ///   Warning: <c>ChangeScale</c> also goes through this hook, so DPI changes are covered too.
    /// </remarks>
    procedure MetricsChanged; override;
    function  KeepsFontOffsets: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>
    ///   Traverses and executes the ribbon by keyboard: ←/→ move, ↓ enter, ↑/Esc go back, Enter/Space execute.
    /// </summary>
    /// <remarks>
    ///   Warning: the ribbon must be reachable by keyboard: <see cref="UIAElements"/> exposes the quick
    ///   access toolbar, tabs, groups and items, so without key handling screen readers read everything but there
    ///   is no way to operate it (the same rule as the toolbar).
    ///   <para>There are two layers of position, the tab row and the items. ←/→ move within the
    ///   layer, ↓ goes from the tab row down to items and ↑ comes back. If minimized, ↓ expands first
    ///   (Office convention).</para>
    ///   <para>The quick access toolbar is not in this traversal: it is reached by KeyTips (Alt), and putting it in
    ///   the arrow traversal would make a third layer between tabs and items, making it hard to know where you
    ///   are.</para>
    /// </remarks>
    /// <param name="AKey">The virtual key code pressed. Cleared to 0 if handled.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>While KeyTip badges are shown, takes plain letters without Alt as KeyTips.</summary>
    /// <remarks>
    ///   Letters typed while holding Alt arrive separately by <c>CM_DIALOGCHAR</c>; what comes here are the letters
    ///   typed after releasing Alt (the same flow as Office's Alt→H→B).
    /// </remarks>
    /// <param name="AKey">The character pressed. Cleared to <c>#0</c> if handled.</param>
    procedure KeyPress(var AKey: Char); override;
    /// <summary>Pressing and releasing Alt alone toggles the KeyTip badges.</summary>
    /// <remarks>
    ///   Warning: a ribbon on an ordinary <c>TWinForm</c> shows badges too: without badges KeyTips are usable
    ///   only by those who already know the letters and cannot be learned.
    ///   <para>The ribbon takes focus (<see cref="KeyDown"/>), so when it has focus it handles this itself. To catch
    ///   it even when focus is in another control, <see cref="TRibbonForm"/> is still needed: Alt goes only
    ///   to the focused window.</para>
    /// </remarks>
    /// <param name="AKey">The released virtual key code.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyUp(var AKey: Word; AShift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    /// <summary>
    ///   The 'color actually painted' that a hosted control asks for when filling outside its rounded corners.
    /// </summary>
    /// <returns>Background color of the group area.</returns>
    function  PaintedBgColor: TColor; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Reapplies the current theme colors to the whole ribbon.</summary>
    procedure ApplyTheme; override;

    /// <summary>Makes the layout be recalculated (reflected at the next paint).</summary>
    procedure InvalidateLayout;

    /// <summary>The height the ribbon needs. With <c>Align=alTop</c> it is set to this value.</summary>
    /// <returns>Height in pixels.</returns>
    function CalcHeight: Integer;

    /// <summary>Finds the item at the coordinates.</summary>
    /// <param name="AX">Client X.</param>
    /// <param name="AY">Client Y.</param>
    /// <returns>The item found. nil if none.</returns>
    function ItemAt(AX, AY: Integer): TRibbonItem;
    /// <summary>Finds the tab index at the coordinates.</summary>
    /// <param name="AX">Client X.</param>
    /// <param name="AY">Client Y.</param>
    /// <returns>Tab index. -1 if none.</returns>
    function TabAt(AX, AY: Integer): Integer;

    /// <summary>
    ///   Starts KeyTip stage 1: only the tab letter badges are shown. Usually the host form calls it the moment the
    ///   Alt key is released (<see cref="TRibbonForm"/> already does).
    /// </summary>
    procedure BeginKeyTips;
    /// <summary>Ends KeyTips (removes the badges).</summary>
    procedure EndKeyTips;

    /// <summary>
    ///   Puts an item on the quick access toolbar. Does nothing if the same command or caption is already there.
    /// </summary>
    /// <param name="AItem">Original item. Only properties are copied; the original stays.</param>
    /// <returns>The new QAT item, or the existing one if already there.</returns>
    function AddToQuickAccess(AItem: TRibbonItem): TRibbonItem;
    /// <summary>Removes an item from the quick access toolbar.</summary>
    /// <param name="AItem">Item in the QAT. Items from elsewhere are ignored.</param>
    procedure RemoveFromQuickAccess(AItem: TRibbonItem);
    /// <summary>Whether the same as this item is already on the QAT.</summary>
    /// <param name="AItem">Item to check.</param>
    /// <returns>That QAT item if present, else nil.</returns>
    function FindInQuickAccess(AItem: TRibbonItem): TRibbonItem;

    { IAccessibleControl: exposes the three levels tab>group>item to screen readers and UI automation as they are. }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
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
    function  UIACanSelectMultiple: Boolean;
    /// <summary>
    ///   Handles one letter at a KeyTip stage. In stage 1 it chooses a tab and goes to stage 2; in stage 2 it finds
    ///   and executes an item or group of that tab.
    /// </summary>
    /// <param name="AChar">The letter pressed (case-insensitive).</param>
    /// <returns>True if the letter was consumed.</returns>
    function ProcessKeyTip(AChar: Char): Boolean;

    /// <summary>The tab visible now.</summary>
    property ActiveTab: TRibbonTab read GetActiveTab;
    /// <summary>The current KeyTip stage.</summary>
    property KeyTipStage: TRibbonKeyTipStage read FKeyTipStage;
  published
    /// <summary>Index of the visible tab.</summary>
    property ActiveTabIndex: Integer read FActiveTabIndex write SetActiveTabIndex default 0;
    /// <summary>Text of the application button. If empty (default), the translation of the current language is
/// used.</summary>
    /// <remarks>
    ///   Warning: a value here takes precedence over the translation: it is meant for a name the app chose
    ///   (e.g. the product name), so it stays when the language changes. To follow the translation, leave it
    ///   empty.
    /// </remarks>
    property ApplicationCaption: string read FApplicationCaption write SetApplicationCaption;
    /// <summary>KeyTip of the application button (the letter typed after Alt). F by default, like Office.</summary>
    property ApplicationKeyTip: string read FApplicationKeyTip write FApplicationKeyTip stored IsApplicationKeyTipStored;
    /// <summary>
    ///   Backstage opened when the File button is pressed. If not set, only <see cref="OnApplicationClick"/>
    ///   occurs.
    /// </summary>
    property Backstage: TBackstage read FBackstage write SetBackstage;
    /// <summary>Height of the group area (96 DPI logical value). Default 92.</summary>
    property GroupHeight: Integer read FGroupHeight write SetGroupHeight default 106;
    /// <summary>Image list items refer to by <c>ImageIndex</c>.</summary>
    property Images: TImageList read FImages write SetImages;
    /// <summary>If True, only the tab row remains and the group area is minimized.</summary>
    property Minimized: Boolean read FMinimized write SetMinimized default False;
    /// <summary>Items placed on the quick access toolbar.</summary>
    property QuickAccess: TRibbonItems read FQuickAccess write SetQuickAccess stored IsQuickAccessStored;
    /// <summary>If True (default), the application button is drawn at the top left.</summary>
    property ShowApplicationButton: Boolean read FShowApplicationButton
      write SetShowApplicationButton default True;
    /// <summary>If True (default), the quick access toolbar is drawn.</summary>
    property ShowQuickAccess: Boolean read FShowQuickAccess write SetShowQuickAccess default True;
    /// <summary>
    ///   Puts the quick access toolbar on the title bar (Office's default place). It goes there only when the form
    ///   is a <c>TFramelessForm</c>; on other forms it stays in the row inside the ribbon. During design it is
    ///   always shown inside the ribbon.
    /// </summary>
    property QuickAccessInTitleBar: Boolean read FQuickAccessInTitleBar write SetQuickAccessInTitleBar default False;
    /// <summary>List of tabs.</summary>
    property Tabs: TRibbonTabs read FTabs write SetTabs stored IsTabsStored;

    /// <summary>When the application button is pressed (the place to open the backstage).</summary>
    property OnApplicationClick: TNotifyEvent read FOnApplicationClick write FOnApplicationClick;
    /// <summary>When the dialog launcher of any group is pressed.</summary>
    property OnGroupLauncherClick: TRibbonGroupEvent read FOnGroupLauncherClick
      write FOnGroupLauncherClick;
    /// <summary>When any item is pressed: after the item's command and <c>OnClick</c> have all
/// finished.</summary>
    /// <remarks>
    ///   Warning: this is not per-item handling but a place passed through (logging, statistics, status bar
    ///   updates). Put behavior specific to one item in <see cref="TRibbonItem.OnClick"/>.
    /// </remarks>
    property OnItemClick: TRibbonItemEvent read FOnItemClick write FOnItemClick;
    /// <summary>
    ///   When the arrow of a drop-down/split item is pressed. Occurs only when there is neither <c>DropdownMenu</c>
    ///   nor <c>Choices</c>, so it is the place to build and show a menu on the fly.
    /// </summary>
    property OnItemDropdown: TRibbonItemEvent read FOnItemDropdown write FOnItemDropdown;
    /// <summary>Draws a gallery cell yourself (both cells in the ribbon and in the expanded panel).</summary>
    property OnDrawGalleryCell: TRibbonDrawGalleryCellEvent read FOnDrawGalleryCell write FOnDrawGalleryCell;
    /// <summary>When the visible tab changes.</summary>
    property OnTabChange: TNotifyEvent read FOnTabChange write FOnTabChange;

    /// <summary>A ribbon is attached at the top of the form by default.</summary>
    property Align default alTop;
    property Anchors;
    property Color;
    property Font;
    property ParentFont;
    property PopupMenu;
    property ShowHint;
    property Visible;
    /// <summary>A ribbon is compact density by default.</summary>
    property Density default cdCompact;
  end;

  /// <summary>
  ///   Warning: a caption-merged ribbon form: the quick access toolbar goes inside the title bar
  ///   (the same look as Office and DevExpress <c>TdxRibbonForm</c>).
  /// </summary>
  /// <remarks>
  ///   <para>Removing the OS caption and drawing the caption in the client area is already done by
  ///   <see cref="TFramelessForm"/>; it is not rebuilt here. The QAT is moved to the host buttons
  ///   (<c>CaptionButtons</c>) the caption bar already provides and drawn there. The ribbon's own QAT row is turned
  ///   off, getting one row (about 26px) back.</para>
  ///   <para>Warning: this look cannot be produced the <see cref="TForm"/> way of drawing a D2D caption in the NC
  ///   area, since Win11 DWM covers it. So the ancestor is frameless.</para>
  /// </remarks>
  TRibbonCaptionForm = class(TFramelessForm)
  private
    FRibbon: TRibbon;

    /// <summary>Moves the QAT items into caption host buttons.</summary>
    procedure SyncQuickAccessToCaption;
    /// <summary>Executes the original ribbon item when a QAT button on the caption is pressed.</summary>
    procedure CaptionQatClick(ASender: TObject);
  protected
    procedure InitializeNewForm; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
  public
    /// <summary>
    ///   Moves the ribbon's QAT to the title bar and redraws it. Call once after changing
    ///   <c>Ribbon.QuickAccess</c> from code.
    /// </summary>
    procedure RefreshMergedCaption;

    /// <summary>The ribbon this form owns.</summary>
    property Ribbon: TRibbon read FRibbon;
  end;

  /// <summary>
  ///   A form with the ribbon raised up into the caption spot. The ribbon tabs merge with the title bar into one
  ///   row.
  /// </summary>
  TRibbonForm = class(TForm)
  private
    FRibbon: TRibbon;
  public
    /// <summary>
    ///   Creates the form without a <c>.dfm</c>, doing the initialization needed for the ribbon and caption merge.
    /// </summary>
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;

    /// <summary>The ribbon this form owns.</summary>
    property Ribbon: TRibbon read FRibbon;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Canvas,
  Vcl.TitleBarCtrls,    { 병합형 폼이 QAT 를 얹는 캡션 호스트 버튼 }
  Vcl.PopupControl,     { 접힌 그룹을 띄우는 판 }
  Vcl.CommandManager,
  Vcl.Svg,
  Vcl.Style;
{$ENDREGION}


var
  { 주의: 잠시 펼쳐 떠 있는 리본. 마우스 훅이 '어느 리본을 접어야 하는지' 알려면 필요하다.
    떠 있을 수 있는 리본은 한 번에 하나뿐이라 단일 변수로 충분하다. }
  GFloatingRibbon: TRibbon = nil;
  { 훅은 떠 있는 동안에만 건다 — 상시 훅은 비용이 크다(Vcl.HintWindow 와 같은 판단). }
  GRibbonMouseHook: HHOOK = 0;
  { 살아 있는 리본들과 키보드 훅. Office 의 키팁은 포커스가 문서에 있어도 Alt 로 뜬다 —
    폼 종류와 무관하게(TForm 에 리본을 얹기만 해도) 그렇게 되려면 리본이 키를 먼저 봐야 한다.
    훅은 스레드 로컬이다. }
  GRibbons: TList<TRibbon> = nil;
  GRibbonKeyHook: HHOOK = 0;

procedure RegisterRibbon(ARibbon: TRibbon); forward;
procedure UnregisterRibbon(ARibbon: TRibbon); forward;

type
  { 접힌 리본의 탭 키팁. 폼의 오버레이라 리본 아래 본문 위까지 나가고, 마우스는 그대로 지나간다. }
  TRibbonKeyTipLayer = class(TGraphicControl)
  private
    FRects: TArray<TRect>;
    FTexts: TArray<string>;
    FRibbon: TRibbon;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  end;

const
  { 아래 값은 모두 96DPI 기준 논리 픽셀이다. 쓰는 자리에서 CurrentPPI 로 스케일한다. }
  CTAB_H = 31;            // 탭 머리 줄 높이(Word 와 같다)
  CTAB_PAD = 14;          // 탭 머리 좌우 여백
  CQAT_H = 26;            // 빠른 실행 도구 모음 높이
  CQAT_BTN = 24;          // QAT 단추 한 칸
  CCTX_H = 16;            // 컨텍스트 띠 높이
  CGROUP_PAD = 6;         // 그룹 안쪽 여백
  CGROUP_GAP = 2;         // 그룹 사이 간격
  CGROUP_CAPTION_H = 18;  // 그룹 캡션 줄 높이
  CGROUP_MIN_W = 44;      // 접힌 그룹의 최소 폭
  CITEM_GAP = 2;          // 아이템 사이 간격
  CLARGE_ICON = 32;       // 큰 단추 아이콘
  CSMALL_ICON = 16;       // 작은/보통 단추 아이콘
  CROW_H = 26;            // 3행 배치에서 한 행 높이(Word 와 같다)
  CLAUNCHER = 12;         // 대화상자 런처 클릭 영역
  CLAUNCHER_INSET = 2;    // 그 안에서 글리프가 물러나는 여백(글리프 자체는 8)
  CSPLIT_BAND = 14;       // 큰 split 단추에서 화살표가 차지하는 아래 띠 높이
  CSPLIT_ARROW_W = 14;    // 작은 split 단추에서 화살표가 차지하는 오른쪽 띠 폭
  CGALLERY_BTN_W = 14;    // 갤러리 오른쪽 ▲▼⌄ 단추 띠 폭
  CGALLERY_SHOWN = 4;     // 갤러리가 한 번에 보여 주는 칸 수
  CGALLERY_PANEL_ROWS = 5; // 펼친 판이 한 번에 보여 주는 줄 수(넘치면 굴린다)
  CSEP_W = 7;             // 구분선이 차지하는 폭
  CTEXT_PAD = 4;          // 글자 좌우 여백
  CKEYTIP_PAD = 3;        // 키팁 배지 안쪽 여백
  CMIN_BTN = 20;          // 리본 접기 단추
  CGALLERY_CELL = 46;     // 갤러리 한 칸 폭
  CTIP_PAD = 8;           // 큰 툴팁 안쪽 여백
  CTIP_LINE = 3;          // 큰 툴팁 줄 간격
  CTIP_MAXW = 280;        // 큰 툴팁 최대 폭
  CTIP_DELAY = 500;       // 큰 툴팁이 뜨기까지(ms)

  { UIA 요소 Id 대역. 대역이 곧 요소의 종류다(UIAElements 주석 참조). }
  CUIA_APP = 50;          // 애플리케이션 단추('파일')
  CUIA_MINIMIZE = 51;     // 접기 단추
  CUIA_QAT = 100;         // 빠른 실행 도구 모음
  CUIA_TAB = 1000;        // 탭 머리
  CUIA_GROUP = 2000;      // 그룹
  CUIA_LAUNCHER = 5000;   // 그룹의 대화상자 런처(+ 그룹 인덱스)
  CUIA_ITEM = 10000;      // 아이템
  CUIA_ITEM_SPAN = 100;   // 그룹 하나가 쓰는 아이템 Id 폭

{ 마우스 훅 헬퍼 — 구현은 BeginTempExpand 곁에 두었으나 Destroy·SetMinimized 가
  그보다 먼저 나오므로 여기서 미리 알린다. }
procedure InstallRibbonMouseHook(ARibbon: TRibbon); forward;
procedure RemoveRibbonMouseHook(ARibbon: TRibbon); forward;

/// <summary>
///   큰 단추의 캡션을 두 줄로 나눈다. 나눌 자리가 없으면 한 줄로 둔다.
/// </summary>
/// <param name="AText">원래 캡션.</param>
/// <param name="ALine1">첫 줄.</param>
/// <param name="ALine2">둘째 줄. 나누지 않았으면 빈 문자열.</param>
/// <remarks>
///   주의: Office 의 큰 단추는 캡션을 두 줄로 접는다. 한 줄로 두면 '서식 복사' 같은
///   긴 캡션이 단추 폭을 통째로 늘려 리본이 헐렁해 보인다. 가운데에 가장 가까운
///   공백에서 나눠 두 줄의 길이가 비슷해지게 한다.
///   <para>공백이 없는 한국어 캡션('붙여넣기')은 억지로 자르지 않는다 —
///   글자 중간을 끊으면 읽기 더 나빠진다.</para>
/// </remarks>
procedure SplitLargeCaption(const AText: string; out ALine1, ALine2: string);
begin
  ALine1 := AText;
  ALine2 := '';

  var LMid := Length(AText) div 2;
  var LPos := 0;
  var LBest := MaxInt;

  for var I := 1 to Length(AText) do
  begin
    if AText[I] = ' ' then
    begin
      if Abs(I - LMid) < LBest then
      begin
        LBest := Abs(I - LMid);
        LPos := I;
      end;
    end;
  end;

  if LPos > 0 then
  begin
    ALine1 := Copy(AText, 1, LPos - 1);
    ALine2 := Copy(AText, LPos + 1, MaxInt);
  end;
end;

/// <summary>이 컨트롤이 붙은 폼의 명령 관리자에서 명령을 찾는다. 없으면 nil.</summary>
function FindCommand(const AName: string): TCommand;
begin
  Result := nil;

  if AName = '' then
  begin
    Exit;
  end;

  Result := TCommandManager.Instance.Get(AName);
end;

{$REGION 'TRibbonItem'}
procedure TRibbonItem.SetShortcutText(const AValue: string);
begin
  if FShortcutText <> AValue then
  begin
    FShortcutText := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

procedure TRibbonItem.SetKeyTip(const AValue: string);
begin
  if FKeyTip <> AValue then
  begin
    FKeyTip := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

procedure TRibbonItem.SetHint(const AValue: string);
begin
  if FHint <> AValue then
  begin
    FHint := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

constructor TRibbonItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FChoiceIndex := -1;
  FEnabled := True;
  FFinishesEdit := True;
  FImageIndex := -1;
  FKind := rikButton;
  FSize := risMedium;
  FVisible := True;
  FEffSize := risMedium;

  var LChoices := TStringList.Create;
  LChoices.OnChange := ChoicesChanged;
  FChoices := LChoices;
end;

destructor TRibbonItem.Destroy;
begin
  FreeAndNil(FActionLink);
  FreeAndNil(FChoices);

  inherited Destroy;
end;

procedure TRibbonItem.ChoicesChanged(ASender: TObject);
begin
  Changed(False);
end;

procedure TRibbonItem.SetChoiceIndex(AValue: Integer);
begin
  var LClamped := AValue;

  if (LClamped < -1) or (LClamped > FChoices.Count - 1) then
  begin
    LClamped := -1;
  end;

  if FChoiceIndex <> LClamped then
  begin
    FChoiceIndex := LClamped;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetChoices(AValue: TStrings);
begin
  FChoices.Assign(AValue);
end;

procedure TRibbonItem.SetDescription(const AValue: string);
begin
  if FDescription <> AValue then
  begin
    FDescription := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TRibbonItem) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TRibbonItem(ASource);

  FCaption := LSrc.FCaption;
  FChecked := LSrc.FChecked;
  FChoiceIndex := LSrc.FChoiceIndex;
  FCommandName := LSrc.FCommandName;
  FFinishesEdit := LSrc.FFinishesEdit;
  FControlWidth := LSrc.FControlWidth;
  FCellWidth := LSrc.FCellWidth;
  FDescription := LSrc.FDescription;
  FEnabled := LSrc.FEnabled;
  FHint := LSrc.FHint;
  FIconName := LSrc.FIconName;
  FImageIndex := LSrc.FImageIndex;
  FKeyTip := LSrc.FKeyTip;
  FKind := LSrc.FKind;
  FShortcutText := LSrc.FShortcutText;
  FSize := LSrc.FSize;
  FVisible := LSrc.FVisible;
  FChoices.Assign(LSrc.FChoices);

  Changed(False);
end;

function TRibbonItem.GetDisplayName: string;
begin
  Result := DisplayCaption;

  if Result = '' then
  begin
    Result := Format('아이템 %d', [Index]);
  end;
end;

function TRibbonItem.GetGroup: TRibbonGroup;
begin
  Result := nil;

  if (Collection <> nil) and (Collection.Owner is TRibbonGroup) then
  begin
    Result := TRibbonGroup(Collection.Owner);
  end;
end;

function TRibbonItem.GetRibbon: TRibbon;
begin
  { QAT 아이템은 리본이 직접 소유하고, 그룹 아이템은 그룹을 거쳐 올라간다. }
  if (Collection <> nil) and (Collection.Owner is TRibbon) then
  begin
    Result := TRibbon(Collection.Owner);
    Exit;
  end;

  var LGroup := GetGroup;
  if Assigned(LGroup) then
  begin
    Result := LGroup.Ribbon;
  end
  else
  begin
    Result := nil;
  end;
end;

function TRibbonItem.DisplayCaption: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
    Exit;
  end;

  var LCmd := FindCommand(FCommandName);
  if Assigned(LCmd) then
  begin
    Result := LCmd.Caption;
  end
  else
  begin
    Result := '';
  end;
end;

function TRibbonItem.DisplayIcon: string;
begin
  if FIconName <> '' then
  begin
    Result := FIconName;
    Exit;
  end;

  var LCmd := FindCommand(FCommandName);
  if Assigned(LCmd) then
  begin
    Result := LCmd.IconName;
  end
  else
  begin
    Result := '';
  end;
end;

function TRibbonItem.DisplayEnabled: Boolean;
begin
  Result := FEnabled;

  if not Result then
  begin
    Exit;
  end;

  var LCmd := FindCommand(FCommandName);
  if Assigned(LCmd) then
  begin
    Result := LCmd.Enabled;
  end;
end;

function TRibbonItem.DisplayChecked: Boolean;
begin
  var LCmd := FindCommand(FCommandName);

  if Assigned(LCmd) then
  begin
    Result := LCmd.Checked;
  end
  else
  begin
    Result := FChecked;
  end;
end;

procedure TRibbonItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    FChecked := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetCommandName(const AValue: string);
begin
  if FCommandName <> AValue then
  begin
    FCommandName := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetControl(AValue: TControl);
begin
  if FControl = AValue then
  begin
    Exit;
  end;

  FControl := AValue;

  { 얹은 컨트롤은 리본이 부모가 되어야 리본 안에서 움직인다. }
  var LRibbon := GetRibbon;
  if Assigned(FControl) and Assigned(LRibbon) then
  begin
    FControl.Parent := LRibbon;

    { 주의: 방향에 주의 — 사라질 쪽(FControl)에게 '너 죽을 때 나(LRibbon)한테 알려라'
      라고 등록해야 한다. 반대로 쓰면 리본이 죽을 때 컨트롤이 통보받는 꼴이 되어
      정작 필요한 통보가 오지 않는다. }
    FControl.FreeNotification(LRibbon);
  end;

  Changed(False);
end;

procedure TRibbonItem.SetDropdownMenu(AValue: TPopupMenu);
begin
  if FDropdownMenu = AValue then
  begin
    Exit;
  end;

  FDropdownMenu := AValue;

  { 주의: 방향 주의 — 사라질 쪽(메뉴)에게 '너 죽을 때 리본한테 알려라'고 등록한다. }
  var LRibbon := GetRibbon;

  if Assigned(FDropdownMenu) and Assigned(LRibbon) then
  begin
    FDropdownMenu.FreeNotification(LRibbon);
  end;
end;

procedure TRibbonItem.SetControlWidth(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FControlWidth <> LClamped then
  begin
    FControlWidth := LClamped;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetCellWidth(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FCellWidth <> LClamped then
  begin
    FCellWidth := LClamped;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetKind(AValue: TRibbonItemKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetSize(AValue: TRibbonItemSize);
begin
  if FSize <> AValue then
  begin
    FSize := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonItems'}
constructor TRibbonItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TRibbonItem);
end;

function TRibbonItems.Add: TRibbonItem;
begin
  Result := TRibbonItem(inherited Add);
end;

function TRibbonItems.AddButton(const ACaption, AIconName: string;
  ASize: TRibbonItemSize): TRibbonItem;
begin
  Result := Add;

  BeginUpdate;
  try
    Result.Caption := ACaption;
    Result.IconName := AIconName;
    Result.Size := ASize;
  finally
    EndUpdate;
  end;
end;

function TRibbonItems.AddSeparator: TRibbonItem;
begin
  Result := Add;
  Result.Kind := rikSeparator;
end;

function TRibbonItems.GetItem(AIndex: Integer): TRibbonItem;
begin
  Result := TRibbonItem(inherited Items[AIndex]);
end;

procedure TRibbonItems.SetItem(AIndex: Integer; AValue: TRibbonItem);
begin
  inherited Items[AIndex] := AValue;
end;

function TRibbonItems.OwnerRibbon: TRibbon;
begin
  Result := nil;

  { 빠른 실행 도구 모음은 리본이 직접 소유하고, 그룹 아이템은 그룹을 거쳐 올라간다. }
  if Owner is TRibbon then
  begin
    Result := TRibbon(Owner);
  end
  else
  if Owner is TRibbonGroup then
  begin
    Result := TRibbonGroup(Owner).Ribbon;
  end;
end;

procedure TRibbonItems.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 해제되기 <b>전에</b> 알린다 — 그 뒤에는 AItem 이 이미 못 쓸 포인터다.
    RTL 은 삭제 경로에서 cnExtracting 을, 소유 해제에서 cnDeleting 을 보내므로 둘 다 본다. }
  if AAction in [cnDeleting, cnExtracting] then
  begin
    var LRibbon := OwnerRibbon;
    if Assigned(LRibbon) then
    begin
      LRibbon.ItemRemoved(TRibbonItem(AItem));
    end;
  end;

  inherited Notify(AItem, AAction);
end;

procedure TRibbonItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 아이템이 바뀌면 폭이 달라지므로 배치부터 다시 잡아야 한다.
    주의: 소유자에게 직접 묻는다 — 항목이 0개여도(마지막 하나를 지운 직후) 리본을 찾는다. }
  var LRibbon := OwnerRibbon;
  if Assigned(LRibbon) then
  begin
    if Self = LRibbon.FQuickAccess then
    begin
      LRibbon.FCaptionQatStale := True;
    end;

    LRibbon.InvalidateLayout;
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonGroup'}
procedure TRibbonGroup.SetKeyTip(const AValue: string);
begin
  if FKeyTip <> AValue then
  begin
    FKeyTip := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

constructor TRibbonGroup.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FItems := TRibbonItems.Create(Self);
  FVisible := True;
  FState := rgsNormal;
end;

destructor TRibbonGroup.Destroy;
begin
  FreeAndNil(FItems);

  inherited Destroy;
end;

procedure TRibbonGroup.Assign(ASource: TPersistent);
begin
  if not (ASource is TRibbonGroup) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TRibbonGroup(ASource);

  FCaption := LSrc.FCaption;
  FIconName := LSrc.FIconName;
  FKeyTip := LSrc.FKeyTip;
  FShowLauncher := LSrc.FShowLauncher;
  FLauncherKeyTip := LSrc.FLauncherKeyTip;
  FShrinkPriority := LSrc.FShrinkPriority;
  FVisible := LSrc.FVisible;
  FItems.Assign(LSrc.FItems);

  Changed(False);
end;

function TRibbonGroup.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := Format('그룹 %d', [Index]);
  end;
end;

function TRibbonGroup.GetTab: TRibbonTab;
begin
  Result := nil;

  if (Collection <> nil) and (Collection.Owner is TRibbonTab) then
  begin
    Result := TRibbonTab(Collection.Owner);
  end;
end;

function TRibbonGroup.GetRibbon: TRibbon;
begin
  var LTab := GetTab;

  if Assigned(LTab) then
  begin
    Result := LTab.Ribbon;
  end
  else
  begin
    Result := nil;
  end;
end;

procedure TRibbonGroup.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TRibbonGroup.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TRibbonGroup.SetItems(AValue: TRibbonItems);
begin
  FItems.Assign(AValue);
end;

procedure TRibbonGroup.SetShrinkPriority(AValue: Integer);
begin
  if FShrinkPriority <> AValue then
  begin
    FShrinkPriority := AValue;
    Changed(False);
  end;
end;

procedure TRibbonGroup.SetShowLauncher(AValue: Boolean);
begin
  if FShowLauncher <> AValue then
  begin
    FShowLauncher := AValue;
    Changed(False);
  end;
end;

procedure TRibbonGroup.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonGroups'}
constructor TRibbonGroups.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TRibbonGroup);
end;

function TRibbonGroups.Add(const ACaption: string): TRibbonGroup;
begin
  Result := TRibbonGroup(inherited Add);
  Result.Caption := ACaption;
end;

function TRibbonGroups.GetItem(AIndex: Integer): TRibbonGroup;
begin
  Result := TRibbonGroup(inherited Items[AIndex]);
end;

procedure TRibbonGroups.SetItem(AIndex: Integer; AValue: TRibbonGroup);
begin
  inherited Items[AIndex] := AValue;
end;

function TRibbonGroups.OwnerRibbon: TRibbon;
begin
  Result := nil;

  if Owner is TRibbonTab then
  begin
    Result := TRibbonTab(Owner).Ribbon;
  end;
end;

procedure TRibbonGroups.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  if AAction in [cnDeleting, cnExtracting] then
  begin
    var LRibbon := OwnerRibbon;
    if Assigned(LRibbon) then
    begin
      LRibbon.GroupRemoved(TRibbonGroup(AItem));
    end;
  end;

  inherited Notify(AItem, AAction);
end;

procedure TRibbonGroups.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LRibbon := OwnerRibbon;
  if Assigned(LRibbon) then
  begin
    LRibbon.InvalidateLayout;
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonTab'}
procedure TRibbonTab.SetKeyTip(const AValue: string);
begin
  if FKeyTip <> AValue then
  begin
    FKeyTip := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

constructor TRibbonTab.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FContextColor := clNone;
  FGroups := TRibbonGroups.Create(Self);
  FVisible := True;
end;

destructor TRibbonTab.Destroy;
begin
  FreeAndNil(FGroups);

  inherited Destroy;
end;

procedure TRibbonTab.Assign(ASource: TPersistent);
begin
  if not (ASource is TRibbonTab) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TRibbonTab(ASource);

  FCaption := LSrc.FCaption;
  FContextColor := LSrc.FContextColor;
  FContextName := LSrc.FContextName;
  FKeyTip := LSrc.FKeyTip;
  FVisible := LSrc.FVisible;
  FGroups.Assign(LSrc.FGroups);

  Changed(False);
end;

function TRibbonTab.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := Format('탭 %d', [Index]);
  end;
end;

function TRibbonTab.GetRibbon: TRibbon;
begin
  Result := nil;

  if (Collection <> nil) and (Collection.Owner is TRibbon) then
  begin
    Result := TRibbon(Collection.Owner);
  end;
end;

procedure TRibbonTab.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TRibbonTab.SetContextColor(AValue: TColor);
begin
  if FContextColor <> AValue then
  begin
    FContextColor := AValue;
    Changed(False);
  end;
end;

procedure TRibbonTab.SetContextName(const AValue: string);
begin
  if FContextName <> AValue then
  begin
    FContextName := AValue;
    Changed(False);
  end;
end;

procedure TRibbonTab.SetGroups(AValue: TRibbonGroups);
begin
  FGroups.Assign(AValue);
end;

procedure TRibbonTab.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonTabs'}
constructor TRibbonTabs.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TRibbonTab);
end;

function TRibbonTabs.Add(const ACaption: string): TRibbonTab;
begin
  Result := TRibbonTab(inherited Add);
  Result.Caption := ACaption;
end;

function TRibbonTabs.GetItem(AIndex: Integer): TRibbonTab;
begin
  Result := TRibbonTab(inherited Items[AIndex]);
end;

procedure TRibbonTabs.SetItem(AIndex: Integer; AValue: TRibbonTab);
begin
  inherited Items[AIndex] := AValue;
end;

function TRibbonTabs.OwnerRibbon: TRibbon;
begin
  Result := nil;

  if Owner is TRibbon then
  begin
    Result := TRibbon(Owner);
  end;
end;

procedure TRibbonTabs.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  if AAction in [cnDeleting, cnExtracting] then
  begin
    var LRibbon := OwnerRibbon;
    var LTab := TRibbonTab(AItem);

    { 탭이 품은 그룹·아이템이 hot 이었을 수 있다 — 하위 컬렉션의 Notify 는 탭 소멸자가
      FGroups 를 해제할 때 따로 오지만, 그때 이 탭이 이미 컬렉션에서 빠져 있으면
      소유 리본을 찾지 못한다. 여기서 미리 끊어 둔다.

      주의: <b>단, 탭이 이미 자기 것을 놓은 뒤일 수 있다.</b> <c>TRibbonTab.Destroy</c> 는
      <c>FreeAndNil(FGroups)</c> 를 하고 <b>그 다음</b> <c>inherited</c> 로 컬렉션에서
      빠지는데, 그 빠짐이 바로 이 <c>Notify</c> 를 부른다 — 즉 여기 올 때 <c>Groups</c> 가
      <b>이미 nil</b> 이다. 가드가 없으면 리본 폼을 해제할 때 여기서 AV(read of 0x10)가
      나고, 스모크 결과 파일은 그 전에 쓰인 뒤라 <b>PASS 인데 프로세스만 비정상 종료</b>한다.
      그래서 <b>둘 다</b> 둔다 — 소멸자의 <c>FreeAndNil</c> 과 이 가드. }
    if Assigned(LRibbon) and Assigned(LTab.Groups) then
    begin
      for var G := 0 to LTab.Groups.Count - 1 do
      begin
        var LGroup := LTab.Groups[G];
        if not Assigned(LGroup) or not Assigned(LGroup.Items) then
        begin
          Continue;
        end;

        for var I := 0 to LGroup.Items.Count - 1 do
        begin
          LRibbon.ItemRemoved(LGroup.Items[I]);
        end;

        LRibbon.GroupRemoved(LGroup);
      end;
    end;
  end;

  inherited Notify(AItem, AAction);
end;

procedure TRibbonTabs.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LRibbon := OwnerRibbon;
  if Assigned(LRibbon) then
  begin
    { 주의: 탭이 지워졌을 수 있다 — 활성 번호를 먼저 범위 안으로 되돌린 뒤 배치한다.
      순서가 반대면 없는 탭을 기준으로 한 번 배치하게 된다. }
    LRibbon.ValidateActiveTab;
    { 컨텍스트 탭이 나타나거나 사라지면 띠 한 줄만큼 높이가 달라진다 }
    LRibbon.AdjustHeight;
    LRibbon.InvalidateLayout;
  end;
end;
{$ENDREGION}

{$REGION 'TRibbon'}
function TRibbon.FollowsFormFont: Boolean;
begin
  { 크기가 정해진 자리에 그린다 — Office 의 리본처럼 폼의 Font 를 따르지 않는다 }
  Result := False;
end;

function TRibbon.IsTabsStored: Boolean;
begin
  Result := Tabs.Count > 0;
end;

function TRibbon.IsQuickAccessStored: Boolean;
begin
  Result := QuickAccess.Count > 0;
end;

function TRibbon.GivesCommands: Boolean;
begin
  Result := True;
end;

function TRibbon.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TRibbon.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  inherited Create(AOwner);
  KeepsPlace := True;

  FActiveTabIndex := 0;
  { 세 줄(26 x 3) + 캡션 줄 + 여백 — 판이 Word 의 101px 와 같아진다 }
  FGroupHeight := 106;
  FApplicationKeyTip := 'F';
  FGalleryHot := -1;
  FPendingChoice := -1;
  FHotTab := -1;
  FKeyTipTab := -1;
  FShowApplicationButton := True;
  FShowQuickAccess := True;

  FQuickAccess := TRibbonItems.Create(Self);
  RegisterRibbon(Self);
  FTabs := TRibbonTabs.Create(Self);

  { 큰 툴팁은 Hint 를 갈아 끼우며 낸다 — 힌트 표시를 켜 둔다. }
  ShowHint := True;

  { 주의: 키보드로 들어올 수 있어야 한다 — 접근성 트리에는 아이템이 다 나오는데
    조작할 방법이 없으면 두 경로가 서로 다른 리본을 말하게 된다(KeyDown 참조). }
  TabStop := True;

  { 주의: 리본은 compact 밀도 범위다(IDensityScope). 얹은 컨트롤(rikControl)이
    이 범위를 물려받아 24px·9pt 로 줄어든다 — 안 그러면 콤보만 본문 크기(10pt)라
    리본 글자보다 확연히 커 보인다. }
  Density := cdCompact;
  Align := alTop;
  Height := CalcHeight;
end;

destructor TRibbon.Destroy;
begin
  { 주의: 훅을 먼저 거둔다 — 안 거두면 이미 해제된 리본을 훅이 계속 가리켜
    다음 클릭에서 죽는다(전역 변수라 소유자가 사라져도 남는다). }
  if Assigned(FAlive) then
  begin
    FAlive.Alive := False;
  end;

  FreeAndNil(FKeyTipLayer);
  RemoveRibbonMouseHook(Self);
  UnregisterRibbon(Self);
  RemoveCaptionQuickAccess;
  FreeAndNil(FCaptionQatButtons);
  FreeAndNil(FCaptionQatItems);

  { 주의: 이미지 목록에 걸어 둔 통보를 먼저 끊는다 — 안 끊으면 나중에 이미지 목록이
    죽을 때 이미 해제된 리본에게 Notification 을 보낸다. }
  if Assigned(FImages) then
  begin
    FImages.RemoveFreeNotification(Self);
    FImages := nil;
  end;

  if Assigned(FBackstage) then
  begin
    FBackstage.RemoveFreeNotification(Self);
    FBackstage := nil;
  end;

  FreeAndNil(FTabs);
  FreeAndNil(FQuickAccess);

  inherited Destroy;
end;

function TRibbon.ScF(AValue: Single): Single;
begin
  Result := AValue * CurrentPPI / 96;
end;

procedure TRibbon.MetricsChanged;
begin
  // 주의: 항목·그룹 폭이 글자 폭에서 나오므로 글꼴이 바뀌면 통째로 옛 값이다.
  InvalidateLayout;

  inherited;
end;

procedure TRibbon.InvalidateLayout;
begin
  FLayoutValid := False;

  { 주의: 파괴 중에는 다시 그리지 않는다 — 컬렉션이 해제되며 Update 를 부르는 경로가
    여기로 들어온다. }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FGroupPopup) then
  begin
    FGroupPopup.InvalidateLayout;
  end;

  Invalidate;
end;

procedure TRibbon.AdjustHeight;
begin
  if (csDestroying in ComponentState) or Assigned(FPopupGroup) or not Assigned(FTabs) then
  begin
    Exit;
  end;

  var LNeeded := CalcHeight;
  if Height <> LNeeded then
  begin
    Height := LNeeded;
  end;
end;

function TRibbon.ShownGroups: TArray<TRibbonGroup>;
begin
  Result := nil;

  if Assigned(FPopupGroup) then
  begin
    Exit([FPopupGroup]);
  end;

  var LTab := GetActiveTab;
  if not Assigned(LTab) or FMinimized then
  begin
    Exit;
  end;

  SetLength(Result, LTab.Groups.Count);
  for var I := 0 to LTab.Groups.Count - 1 do
  begin
    Result[I] := LTab.Groups[I];
  end;
end;

function TRibbon.GroupBounds(AGroup: TRibbonGroup): TRect;
begin
  Result := if Assigned(FPopupGroup) then FPopupBounds else AGroup.FBounds;
end;

function TRibbon.GroupLauncher(AGroup: TRibbonGroup): TRect;
begin
  Result := if Assigned(FPopupGroup) then FPopupLauncherRect else AGroup.FLauncherRect;
end;

function TRibbon.GroupState(AGroup: TRibbonGroup): TRibbonGroupState;
begin
  Result := if Assigned(FPopupGroup) then rgsNormal else AGroup.FState;
end;

function TRibbon.TabFontSize: Integer;
begin
  { 탭 이름은 단추 글자보다 한 단계 크다(Word) }
  Result := Font.Size + 1;
end;

function TRibbon.GalleryCellWidth(AItem: TRibbonItem): Integer;
begin
  Result := Sc(CGALLERY_CELL);

  if Assigned(AItem) and (AItem.CellWidth > 0) then
  begin
    Result := Sc(AItem.CellWidth);
  end;
end;

function TRibbon.EventRibbon: TRibbon;
begin
  Result := if Assigned(FPopupOwner) then FPopupOwner else Self;
end;

procedure TRibbon.CloseGroupPopup;
begin
  if FGroupPopupWindow is TPopupControl then
  begin
    TPopupControl(FGroupPopupWindow).ClosePopup;
  end;
end;

procedure TRibbon.ApplyTheme;
begin
  inherited ApplyTheme;

  InvalidateLayout;
end;

procedure TRibbon.Resize;
begin
  inherited Resize;

  InvalidateLayout;

  if Assigned(FKeyTipLayer) then
  begin
    SyncKeyTipLayer;
  end;
end;

procedure TRibbon.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FImages then
  begin
    FImages := nil;

    if not (csDestroying in ComponentState) then
    begin
      Invalidate;
    end;
  end;

  if AComponent = FBackstage then
  begin
    FBackstage := nil;
  end;

  { 주의: Destroy 가 FTabs 를 이미 해제한 뒤에도 Notification 은 들어올 수 있다
    (소유 컴포넌트들이 차례로 죽으면서 통보한다). 그때 FTabs.Count 를 읽으면
    nil 참조로 죽는다 — 리본 폼을 닫을 때 나던 AV 가 이것이었다. }
  if not Assigned(FTabs) then
  begin
    Exit;
  end;

  { 얹어 둔 컨트롤이 사라지면 참조를 끊는다(허상 포인터 방지). }
  for var T := 0 to FTabs.Count - 1 do
  begin
    for var G := 0 to FTabs[T].Groups.Count - 1 do
    begin
      var LItems := FTabs[T].Groups[G].Items;
      for var I := 0 to LItems.Count - 1 do
      begin
        if LItems[I].FControl = AComponent then
        begin
          LItems[I].FControl := nil;
        end;

        { 붙여 둔 드롭다운 메뉴가 사라져도 참조를 끊는다. }
        if LItems[I].FDropdownMenu = AComponent then
        begin
          LItems[I].FDropdownMenu := nil;
        end;
      end;
    end;
  end;
end;

function TRibbon.HasContextTabs: Boolean;
begin
  Result := False;

  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Visible and (FTabs[I].ContextName <> '') then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

function TRibbon.CalcHeight: Integer;
begin
  Result := Sc(CTAB_H);

  if QuickAccessRowShown then
  begin
    Inc(Result, Sc(CQAT_H));
  end;

  if HasContextTabs then
  begin
    Inc(Result, Sc(CCTX_H));
  end;

  if not FMinimized then
  begin
    Inc(Result, Sc(FGroupHeight));
  end;
end;

procedure TRibbon.GroupRemoved(AGroup: TRibbonGroup);
begin
  { 떠 있는 판이 보여 주던 그룹이면 판부터 닫는다 }
  if Assigned(FGroupPopup) and (FGroupPopup.FPopupGroup = AGroup) then
  begin
    FGroupPopup.FPopupGroup := nil;
    FGroupPopup.FPopupOwner := nil;
    CloseGroupPopup;
  end;

  if FHotGroup = AGroup then
  begin
    FHotGroup := nil;
  end;

  if FHotLauncher = AGroup then
  begin
    FHotLauncher := nil;
  end;
end;

procedure TRibbon.ItemRemoved(AItem: TRibbonItem);
begin
  if Assigned(FGroupPopup) then
  begin
    FGroupPopup.ItemRemoved(AItem);
  end;

  if FPendingItem = AItem then
  begin
    FPendingItem := nil;
  end;

  if Assigned(FCaptionQatItems) and (FCaptionQatItems.IndexOf(AItem) >= 0) then
  begin
    SyncCaptionQuickAccess;
  end;

  if FHotItem = AItem then
  begin
    FHotItem := nil;
  end;

  if FKeyItem = AItem then
  begin
    FKeyItem := nil;
  end;

  if FPressedItem = AItem then
  begin
    FPressedItem := nil;
  end;

  if FExecutingItem = AItem then
  begin
    FExecutingItem := nil;
  end;
end;

procedure TRibbon.ValidateActiveTab;
begin
  var LClamped := 0;

  if FTabs.Count > 0 then
  begin
    LClamped := EnsureRange(FActiveTabIndex, 0, FTabs.Count - 1);
  end;

  if FActiveTabIndex = LClamped then
  begin
    Exit;
  end;

  FActiveTabIndex := LClamped;

  { 활성 탭이 실제로 바뀌었으므로 알린다 — 앱이 탭에 따라 화면을 맞춘다면 알아야 한다.
    파괴 중에는 쏘지 않는다(컬렉션이 해제되며 이 경로로 들어온다). }
  if not (csDestroying in ComponentState) and Assigned(FOnTabChange) then
  begin
    FOnTabChange(Self);
  end;
end;

function TRibbon.GetActiveTab: TRibbonTab;
begin
  Result := nil;

  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    Result := FTabs[FActiveTabIndex];
  end;
end;

procedure TRibbon.SetActiveTabIndex(AValue: Integer);
begin
  var LClamped := 0;

  if FTabs.Count > 0 then
  begin
    LClamped := EnsureRange(AValue, 0, FTabs.Count - 1);
  end;

  if FActiveTabIndex = LClamped then
  begin
    Exit;
  end;

  FActiveTabIndex := LClamped;
  InvalidateLayout;

  if Assigned(FOnTabChange) then
  begin
    FOnTabChange(Self);
  end;

  { 가려져 있던 동안 묻지 않은 항목 — 첫 그리기 전에 맞춘다 }
  UpdateShownItemActions(Self);
end;

function TRibbon.DisplayApplicationCaption: string;
begin
  Result := FApplicationCaption;

  { 주의: 기본값을 생성자에 <b>박지 않는다</b> — 언어를 바꿔도 갱신되지 않고, 무엇보다
    한글 리터럴이 기본이면 영어 환경에서 '파일' 이 그대로 뜬다. 비어 있을 때만
    그릴 때 번역을 묻는다. }
  if Result = '' then
  begin
    Result := SLang('ribbon.appbutton');
  end;
end;

procedure TRibbon.SetApplicationCaption(const AValue: string);
begin
  if FApplicationCaption <> AValue then
  begin
    FApplicationCaption := AValue;
    InvalidateLayout;
  end;
end;

procedure TRibbon.SetBackstage(AValue: TBackstage);
begin
  if FBackstage = AValue then
  begin
    Exit;
  end;

  if Assigned(FBackstage) then
  begin
    FBackstage.RemoveFreeNotification(Self);
    FBackstage.OnOpenChange := nil;
  end;

  FBackstage := AValue;

  if Assigned(FBackstage) then
  begin
    FBackstage.FreeNotification(Self);
    FBackstage.OnOpenChange := BackstageOpenChange;
  end;
end;

procedure TRibbon.SetGroupHeight(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 48, 200);

  if FGroupHeight <> LClamped then
  begin
    FGroupHeight := LClamped;
    Height := CalcHeight;
    InvalidateLayout;
  end;
end;

procedure TRibbon.SetImages(AValue: TImageList);
begin
  if FImages = AValue then
  begin
    Exit;
  end;

  if Assigned(FImages) then
  begin
    FImages.RemoveFreeNotification(Self);
  end;

  FImages := AValue;

  if Assigned(FImages) then
  begin
    FImages.FreeNotification(Self);
  end;

  InvalidateLayout;
end;

procedure TRibbon.SetMinimized(AValue: Boolean);
begin
  { 주의: 배치를 한 번만 돌린다. Align 복귀와 Height 를 따로 건드리면 부모가 두 번
    재정렬되고, 그 사이 비워진 띠를 아무도 칠하지 않아 검게 번쩍인다.
    떠 있는 동안(alNone)에는 Height 대입이 부모를 건드리지 않으므로 높이를 먼저 정한다. }
  BeginLayoutFreeze;
  try
    if Assigned(Parent) then
    begin
      Parent.DisableAlign;
    end;

    try
      if FTempExpanded then
      begin
        FTempExpanded := False;
        RemoveRibbonMouseHook(Self);
      end;

      FMinimized := AValue;
      Height := CalcHeight;

      if FFloatRestore then
      begin
        FFloatRestore := False;
        Align := alTop;   { 이미 최종 높이 — 배치가 한 번만 돈다 }
      end;
    finally
      if Assigned(Parent) then
      begin
        Parent.EnableAlign;
      end;
    end;

    InvalidateLayout;

    { 얹은 컨트롤 숨김도 얼어 있는 동안 끝낸다 — 자식 창이 사라지는 순간이
      화면에 따로 보이지 않는다. }
    HideInactiveItems;
  finally
    EndLayoutFreeze;
  end;
end;

procedure TRibbon.SetQuickAccess(AValue: TRibbonItems);
begin
  FQuickAccess.Assign(AValue);
end;

procedure TRibbon.SetShowApplicationButton(AValue: Boolean);
begin
  if FShowApplicationButton <> AValue then
  begin
    FShowApplicationButton := AValue;
    InvalidateLayout;
  end;
end;

procedure TRibbon.SetShowQuickAccess(AValue: Boolean);
begin
  if FShowQuickAccess <> AValue then
  begin
    FShowQuickAccess := AValue;
    Height := CalcHeight;
    FCaptionQatStale := True;
    InvalidateLayout;
  end;
end;

procedure TRibbon.SetQuickAccessInTitleBar(AValue: Boolean);
begin
  if FQuickAccessInTitleBar <> AValue then
  begin
    FQuickAccessInTitleBar := AValue;

    if not (csLoading in ComponentState) then
    begin
      SyncCaptionQuickAccess;
      AdjustHeight;
      InvalidateLayout;
    end;
  end;
end;

procedure TRibbon.Loaded;
begin
  inherited Loaded;

  { 폼 파일을 다 읽었다 — 제목 표시줄에 올릴 것이 있으면 올리고 줄 하나만큼 높이를 맞춘다 }
  if FQuickAccessInTitleBar then
  begin
    SyncCaptionQuickAccess;
    AdjustHeight;
    InvalidateLayout;
  end;
end;

function TRibbon.CaptionHost: TFramelessForm;
begin
  Result := nil;

  if (csDesigning in ComponentState) or Assigned(FPopupOwner) or not Assigned(Parent) then
  begin
    Exit;
  end;

  var LForm := TObject(Vcl.WinForms.GetParentForm(Self));
  if LForm is TFramelessForm then
  begin
    Result := TFramelessForm(LForm);
  end;
end;

function TRibbon.QuickAccessMerged: Boolean;
begin
  Result := FQuickAccessInTitleBar and Assigned(CaptionHost);
end;

function TRibbon.QuickAccessRowShown: Boolean;
begin
  Result := FShowQuickAccess and not QuickAccessMerged;
end;

procedure TRibbon.RemoveCaptionQuickAccess;
begin
  if not Assigned(FCaptionQatButtons) then
  begin
    Exit;
  end;

  { 폼의 단추 가운데 리본이 올린 것만 걷는다 — 폼이 먼저 지운 것은 건드리지 않는다 }
  var LHost := CaptionHost;

  if Assigned(LHost) and not (csDestroying in LHost.ComponentState) then
  begin
    LHost.CaptionButtons.BeginUpdate;
    try
      for var I := LHost.CaptionButtons.Count - 1 downto 0 do
      begin
        if FCaptionQatButtons.IndexOf(LHost.CaptionButtons.Items[I]) >= 0 then
        begin
          LHost.CaptionButtons.Delete(I);
        end;
      end;
    finally
      LHost.CaptionButtons.EndUpdate;
    end;
  end;

  FCaptionQatButtons.Clear;
  FCaptionQatItems.Clear;
end;

procedure TRibbon.SyncCaptionQuickAccess;
begin
  FCaptionQatStale := False;
  RemoveCaptionQuickAccess;

  if not QuickAccessMerged or not FShowQuickAccess then
  begin
    Exit;
  end;

  if not Assigned(FCaptionQatButtons) then
  begin
    FCaptionQatButtons := System.Classes.TList.Create;
    FCaptionQatItems := System.Classes.TList.Create;
  end;

  var LHost := CaptionHost;

  LHost.CaptionButtons.BeginUpdate;
  try
    for var I := 0 to FQuickAccess.Count - 1 do
    begin
      var LItem := FQuickAccess[I];

      if not LItem.Visible then
      begin
        Continue;
      end;

      var LButton := TCaptionButtonItem(LHost.CaptionButtons.Add);
      LButton.Align := cbaLeft;   { 앱 아이콘 오른쪽 — Office 의 자리 }
      LButton.IconName := LItem.DisplayIcon;
      LButton.ImageIndex := LItem.ImageIndex;
      LButton.Enabled := LItem.DisplayEnabled;
      LButton.OnClick := CaptionQuickAccessClick;

      { 제목 표시줄에는 그림만 올린다 — 그림이 없는 아이템만 글자를 남긴다(빈 칸이 되지 않게). 이름은 접근성과 툴팁에 남는다. }
      LButton.Caption := if (LItem.DisplayIcon <> '') or (LItem.ImageIndex >= 0) then '' else LItem.DisplayCaption;
      LButton.AccessibleName := LItem.DisplayCaption;
      { 리본 안의 단추와 같은 큰 툴팁(이름·단축키·설명) — 접근성 이름은 위의 평문이다 }
      LButton.Hint := BuildItemHint(LItem);

      FCaptionQatButtons.Add(LButton);
      FCaptionQatItems.Add(LItem);
    end;

    { 맨 끝의 '사용자 지정' 꺾쇠 — 리본 안의 줄에 있던 그 단추(아이템 자리는 nil) }
    var LCustomize := TCaptionButtonItem(LHost.CaptionButtons.Add);
    LCustomize.Align := cbaLeft;
    LCustomize.IconName := 'chevron-down';
    LCustomize.Caption := '';
    LCustomize.AccessibleName := SLang('ribbon.menu.qat.customize');
    LCustomize.Hint := LCustomize.AccessibleName;
    LCustomize.OnClick := CaptionCustomizeClick;
    FCaptionQatButtons.Add(LCustomize);
    FCaptionQatItems.Add(nil);
  finally
    LHost.CaptionButtons.EndUpdate;
  end;
end;

procedure TRibbon.CaptionQuickAccessClick(ASender: TObject);
begin
  if not Assigned(FCaptionQatButtons) or not (ASender is TCaptionButtonItem) then
  begin
    Exit;
  end;

  var LIndex := FCaptionQatButtons.IndexOf(ASender);
  if (LIndex >= 0) and Assigned(FCaptionQatItems[LIndex]) then
  begin
    ExecuteItem(TRibbonItem(FCaptionQatItems[LIndex]));
  end;
end;

procedure TRibbon.CaptionCustomizeClick(ASender: TObject);
begin
  ShowQuickAccessMenu;
end;

procedure TRibbon.BackstageOpenChange(ASender: TObject);
begin
  var LHost := CaptionHost;

  if not Assigned(FBackstage) or not Assigned(LHost) or (FBackstage.Parent <> TWinControl(LHost)) then
  begin
    Exit;
  end;

  { Office 의 백스테이지는 창 단추를 남긴다 — 캡션바 아래부터 덮는다 }
  if FBackstage.Visible and Assigned(LHost.CaptionBar) then
  begin
    var LTop := LHost.CaptionBar.BoundsRect.Bottom;
    FBackstage.SetBounds(0, LTop, LHost.ClientWidth, LHost.ClientHeight - LTop);
  end;

  { 열려 있는 동안 제목 표시줄의 빠른 실행 단추는 보이지 않는다 }
  if Assigned(FCaptionQatButtons) then
  begin
    for var I := 0 to FCaptionQatButtons.Count - 1 do
    begin
      var LButton := TCaptionButtonItem(FCaptionQatButtons[I]);
      var LItem := TRibbonItem(FCaptionQatItems[I]);

      LButton.Visible := not FBackstage.Visible and (not Assigned(LItem) or LItem.Visible);
    end;
  end;
end;

procedure TRibbon.SetTabs(AValue: TRibbonTabs);
begin
  FTabs.Assign(AValue);
end;

function TRibbon.MeasureItem(AItem: TRibbonItem; ASize: TRibbonItemSize): Integer;
begin
  if AItem.Kind = rikSeparator then
  begin
    Result := Sc(CSEP_W);
    Exit;
  end;

  if AItem.Kind = rikGallery then
  begin
    { 갤러리는 선택지를 정해진 칸수까지 보여 주고 오른쪽에 ▲▼⌄ 띠를 둔다. }
    var LShown := Min(CGALLERY_SHOWN, Max(1, AItem.Choices.Count));
    Result := LShown * GalleryCellWidth(AItem) + Sc(CGALLERY_BTN_W);
    Exit;
  end;

  if AItem.Kind = rikControl then
  begin
    if AItem.ControlWidth > 0 then
    begin
      Result := Sc(AItem.ControlWidth);
    end
    else
    if Assigned(AItem.Control) then
    begin
      Result := AItem.Control.Width;
    end
    else
    begin
      Result := Sc(80);
    end;

    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);
  var LTxt := AItem.DisplayCaption;
  var LTw := 0;
  if LTxt <> '' then
  begin
    LTw := Round(D2D.MeasureText(LTxt).cx);
  end;

  case ASize of
    risLarge:
      begin
        { 큰 단추는 글자를 아이콘 아래 두 줄로 두므로, 아이콘과 '가장 긴 줄' 중
          넓은 쪽이 폭을 정한다. }
        var LL1 := '';
        var LL2 := '';
        SplitLargeCaption(LTxt, LL1, LL2);

        var LLineW := 0;
        if LL1 <> '' then
        begin
          LLineW := Round(D2D.MeasureText(LL1).cx);
        end;

        if LL2 <> '' then
        begin
          LLineW := Max(LLineW, Round(D2D.MeasureText(LL2).cx));
        end;

        Result := Max(Sc(CLARGE_ICON) + Sc(CTEXT_PAD) * 2, LLineW + Sc(CTEXT_PAD) * 2);
        Result := Max(Result, Sc(40));
      end;

    risSmall:
      begin
        Result := Sc(CSMALL_ICON) + Sc(CTEXT_PAD) * 2;
      end;
  else
    { risMedium — 아이콘 + 글자를 가로로 }
    Result := Sc(CSMALL_ICON) + Sc(CTEXT_PAD) * 2 + LTw;
    if LTxt <> '' then
    begin
      Inc(Result, Sc(CTEXT_PAD));
    end;
  end;

  { 드롭다운/분할 단추는 화살표 자리가 더 든다.
    주의: split 의 화살표는 '따로 누를 수 있는 영역'이라 드롭다운보다 넓게 잡아야
    본문 글자와 겹치지 않는다. 큰 단추는 화살표가 아래 띠라 폭은 그대로다. }
  if (AItem.Kind = rikSplit) and (ASize <> risLarge) then
  begin
    Inc(Result, Sc(CSPLIT_ARROW_W));
  end
  else
  if AItem.Kind in [rikDropdown, rikSplit] then
  begin
    Inc(Result, Sc(10));
  end;
end;

function TRibbon.SizeInState(AItem: TRibbonItem; AState: TRibbonGroupState): TRibbonItemSize;
begin
  Result := AItem.Size;

  if AState = rgsNormal then
  begin
    Exit;
  end;

  { 압축: 큰 단추가 보통 크기로. 작게: 거기에 더해 보통 단추가 그림만으로 —
    그림이 없는 단추와 얹은 컨트롤·갤러리는 글자(제 모습)를 지킨다, 빈 칸이 되면 안 된다. }
  if Result = risLarge then
  begin
    Result := risMedium;
  end
  else
  if (AState = rgsSmall) and (Result = risMedium) and not (AItem.Kind in [rikControl, rikGallery, rikSeparator]) and
     ((AItem.DisplayIcon <> '') or (AItem.ImageIndex >= 0)) then
  begin
    Result := risSmall;
  end;
end;

procedure TRibbon.LauncherClick(AGroup: TRibbonGroup);
begin
  { 판의 런처면 판을 닫고 알린다 }
  var LEvents := EventRibbon;
  LEvents.CloseGroupPopup;

  if Assigned(AGroup.OnLauncherClick) then
  begin
    AGroup.OnLauncherClick(AGroup);
  end;

  if Assigned(LEvents.FOnGroupLauncherClick) then
  begin
    LEvents.FOnGroupLauncherClick(LEvents, AGroup);
  end;
end;

function TRibbon.MeasureGroup(AGroup: TRibbonGroup; AState: TRibbonGroupState): Integer;
begin
  if AState = rgsCollapsed then
  begin
    { 접힌 그룹은 아이콘 하나 + 캡션 + 화살표. }
    D2D.SetFont(Font.Name, Font.Size);
    var LW := Sc(CGROUP_MIN_W);

    if AGroup.Caption <> '' then
    begin
      LW := Max(LW, Round(D2D.MeasureText(AGroup.Caption).cx) + Sc(CTEXT_PAD) * 2);
    end;

    Result := LW + Sc(CGROUP_PAD) * 2;
    Exit;
  end;

  { 보통/압축 — 큰 아이템은 자기 열을 하나 차지하고,
    나머지는 3행짜리 열에 위에서부터 채운다. }
  var LWidth := 0;
  var LColW := 0;
  var LRow := 0;

  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    var LItem := AGroup.Items[I];
    if not LItem.Visible then
    begin
      Continue;
    end;

    var LSize := SizeInState(LItem, AState);

    if LItem.Kind = rikSeparator then
    begin
      { 구분선은 지금까지 쌓던 열을 끝낸다. }
      if LColW > 0 then
      begin
        Inc(LWidth, LColW + Sc(CITEM_GAP));
        LColW := 0;
        LRow := 0;
      end;

      Inc(LWidth, Sc(CSEP_W));
      Continue;
    end;

    var LIw := MeasureItem(LItem, LSize);

    { 주의: 갤러리는 크기 지정과 무관하게 자기 열을 통째로 쓴다 — 배치와 같은 판정. }
    if (LSize = risLarge) or (LItem.Kind = rikGallery) then
    begin
      { 큰 아이템은 쌓던 열을 끝내고 자기 열을 차지한다. }
      if LColW > 0 then
      begin
        Inc(LWidth, LColW + Sc(CITEM_GAP));
        LColW := 0;
        LRow := 0;
      end;

      Inc(LWidth, LIw + Sc(CITEM_GAP));
      Continue;
    end;

    LColW := Max(LColW, LIw);
    Inc(LRow);

    if LRow >= 3 then
    begin
      Inc(LWidth, LColW + Sc(CITEM_GAP));
      LColW := 0;
      LRow := 0;
    end;
  end;

  if LColW > 0 then
  begin
    Inc(LWidth, LColW + Sc(CITEM_GAP));
  end;

  { 캡션이 아이템보다 넓으면 캡션이 폭을 정한다. }
  if AGroup.Caption <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    LWidth := Max(LWidth, Round(D2D.MeasureText(AGroup.Caption).cx) + Sc(CTEXT_PAD) * 2);
  end;

  Result := LWidth + Sc(CGROUP_PAD) * 2;
end;

procedure TRibbon.PlaceGroupItems(AGroup: TRibbonGroup; const ARect: TRect);
begin
  var LRowH := Sc(CROW_H);
  var LTop := ARect.Top + Sc(CGROUP_PAD);
  var LBodyH := ARect.Height - Sc(CGROUP_PAD) - Sc(CGROUP_CAPTION_H);

  var LX := ARect.Left + Sc(CGROUP_PAD);
  var LColW := 0;
  var LRow := 0;
  var LColStart := LX;

  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    var LItem := AGroup.Items[I];
    LItem.FBounds := TRect.Empty;

    if not LItem.Visible then
    begin
      Continue;
    end;

    var LSize := SizeInState(LItem, GroupState(AGroup));

    LItem.FEffSize := LSize;

    if LItem.Kind = rikSeparator then
    begin
      if LColW > 0 then
      begin
        Inc(LX, LColW + Sc(CITEM_GAP));
        LColW := 0;
        LRow := 0;
      end;

      LItem.FBounds := Rect(LX, LTop, LX + Sc(CSEP_W), LTop + LBodyH);
      Inc(LX, Sc(CSEP_W));
      LColStart := LX;
      Continue;
    end;

    var LIw := MeasureItem(LItem, LSize);

    { 주의: 갤러리는 크기 지정과 무관하게 그룹 높이를 다 쓴다 — 한 행짜리로 두면
      그룹 아래쪽이 통째로 비어 보인다(Office 의 빠른 스타일도 전체 높이다). }
    if (LSize = risLarge) or (LItem.Kind = rikGallery) then
    begin
      if LColW > 0 then
      begin
        Inc(LX, LColW + Sc(CITEM_GAP));
        LColW := 0;
        LRow := 0;
      end;

      LItem.FBounds := Rect(LX, LTop, LX + LIw, LTop + LBodyH);
      Inc(LX, LIw + Sc(CITEM_GAP));
      LColStart := LX;
      Continue;
    end;

    { 작은/보통 — 열 안에서 위에서부터 3행까지 쌓는다. }
    if LRow = 0 then
    begin
      LColStart := LX;
    end;

    LItem.FBounds := Rect(LColStart, LTop + LRow * LRowH, LColStart + LIw,
      LTop + LRow * LRowH + LRowH);

    LColW := Max(LColW, LIw);
    Inc(LRow);

    if LRow >= 3 then
    begin
      Inc(LX, LColW + Sc(CITEM_GAP));
      LColW := 0;
      LRow := 0;
    end;
  end;

  { 주의: 같은 열(같은 Left)의 아이템은 오른쪽 끝을 맞춰 넓힌다.
    안 맞추면 호버 사각형이 글자 길이대로 들쭉날쭉해서 Office 와 확연히 달라 보인다.
    한 번 훑어 열별 최대 오른쪽을 구하고, 두 번째로 훑어 적용한다. }
  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    var LItem := AGroup.Items[I];

    if LItem.FBounds.IsEmpty or (LItem.FEffSize = risLarge) or
       (LItem.Kind = rikSeparator) then
    begin
      Continue;
    end;

    var LRight := LItem.FBounds.Right;

    for var J := 0 to AGroup.Items.Count - 1 do
    begin
      var LOther := AGroup.Items[J];

      if not LOther.FBounds.IsEmpty and (LOther.FEffSize <> risLarge) and
         (LOther.Kind <> rikSeparator) and
         (LOther.FBounds.Left = LItem.FBounds.Left) then
      begin
        LRight := Max(LRight, LOther.FBounds.Right);
      end;
    end;

    LItem.FBounds.Right := LRight;
  end;

  { 얹은 컨트롤은 자리에 맞춰 옮긴다. }
  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    var LItem := AGroup.Items[I];

    if (LItem.Kind = rikControl) and Assigned(LItem.Control) and
       not LItem.FBounds.IsEmpty then
    begin
      { 주의: 컨트롤은 제 높이를 지키고 행 안에서 세로 가운데로 둔다. 행 높이에
        맞춰 눌러 담으면(22-4=18) 글자가 잘린다. 본문 높이는 넘지 않게만 막는다. }
      var LCh := LItem.Control.Height;

      if LCh <= 0 then
      begin
        LCh := LItem.FBounds.Height;
      end;

      LCh := Min(LCh, LBodyH);

      LItem.Control.SetBounds(LItem.FBounds.Left,
        LItem.FBounds.Top + (LItem.FBounds.Height - LCh) div 2,
        LItem.FBounds.Width, LCh);
      LItem.Control.Visible := True;
    end;
  end;
end;

procedure TRibbon.LayoutTabStrip;
begin
  var LTop := 0;

  if QuickAccessRowShown then
  begin
    FQatRect := Rect(0, 0, Width, Sc(CQAT_H));
    LTop := FQatRect.Bottom;
  end
  else
  begin
    FQatRect := TRect.Empty;
  end;

  if HasContextTabs then
  begin
    FContextBandRect := Rect(0, LTop, Width, LTop + Sc(CCTX_H));
    LTop := FContextBandRect.Bottom;
  end
  else
  begin
    FContextBandRect := TRect.Empty;
  end;

  FTabStripRect := Rect(0, LTop, Width, LTop + Sc(CTAB_H));

  { 애플리케이션 단추 }
  var LX := 0;
  if FShowApplicationButton then
  begin
    D2D.SetFont(Font.Name, TabFontSize);
    var LW := Round(D2D.MeasureText(DisplayApplicationCaption).cx) + Sc(CTAB_PAD) * 2;
    FAppRect := Rect(0, FTabStripRect.Top, LW, FTabStripRect.Bottom);
    LX := FAppRect.Right + Sc(4);
  end
  else
  begin
    FAppRect := TRect.Empty;
  end;

  { 탭 머리 }
  D2D.SetFont(Font.Name, TabFontSize);

  for var I := 0 to FTabs.Count - 1 do
  begin
    var LTab := FTabs[I];
    LTab.FTabRect := TRect.Empty;

    if not LTab.Visible then
    begin
      Continue;
    end;

    var LW := Round(D2D.MeasureText(LTab.Caption).cx) + Sc(CTAB_PAD) * 2;
    LTab.FTabRect := Rect(LX, FTabStripRect.Top, LX + LW, FTabStripRect.Bottom);
    Inc(LX, LW);
  end;

  { 접기 단추는 오른쪽 끝에. }
  var LBtn := Sc(CMIN_BTN);
  FMinButtonRect := Rect(Width - LBtn - Sc(6), FTabStripRect.Top + (Sc(CTAB_H) - LBtn) div 2,
    Width - Sc(6), FTabStripRect.Top + (Sc(CTAB_H) - LBtn) div 2 + LBtn);
end;

procedure TRibbon.HideInactiveItems;
begin
  { 주의: 얹은 컨트롤(rikControl)은 진짜 자식 윈도우라, 자리를 안 잡아 준다고 사라지지
    않는다 — 직접 숨겨야 한다. 배치는 '지금 보이는 탭'만 훑으므로 다른 탭의 컨트롤은
    숨길 기회가 아예 없었고, 그래서 홈 탭의 글꼴 콤보가 삽입 탭에서도 떠 있었다.
    접힌 상태에서는 보이는 탭의 컨트롤도 화면에 없으므로 같이 숨긴다. }
  var LActive := GetActiveTab;

  for var T := 0 to FTabs.Count - 1 do
  begin
    var LTab := FTabs[T];

    if (LTab = LActive) and not FMinimized then
    begin
      { 이 탭은 PlaceGroupItems 가 곧 다시 자리를 잡아 준다. }
      Continue;
    end;

    for var G := 0 to LTab.Groups.Count - 1 do
    begin
      var LGrp := LTab.Groups[G];

      for var I := 0 to LGrp.Items.Count - 1 do
      begin
        var LItem := LGrp.Items[I];

        { 화면에 없으면 자리도 없다 — 'FBounds 가 비었다 = 화면에 없다' 를 지킨다. }
        LItem.FBounds := TRect.Empty;

        if (LItem.Kind = rikControl) and Assigned(LItem.Control) then
        begin
          LItem.Control.Visible := False;
        end;
      end;
    end;
  end;
end;

procedure TRibbon.LayoutGroups;
begin
  FGroupAreaRect := Rect(0, FTabStripRect.Bottom, Width,
    FTabStripRect.Bottom + Sc(FGroupHeight));

  { Word 는 펼쳐 있는 동안 접는 꺾쇠를 본문 판의 오른쪽 아래에 둔다. 접혀 있으면 판이 없으니 탭 줄 끝에 남는다. }
  if not FMinimized and not FMinButtonRect.IsEmpty then
  begin
    var LBtn := Sc(CMIN_BTN);

    FMinButtonRect := Rect(Width - Sc(8) - LBtn, FGroupAreaRect.Bottom - Sc(6) - LBtn,
      Width - Sc(8), FGroupAreaRect.Bottom - Sc(6));
  end;

  HideInactiveItems;

  var LTab := GetActiveTab;
  if not Assigned(LTab) or FMinimized then
  begin
    Exit;
  end;

  { 1) 모두 보통 상태로 재 본다. }
  var LStates: TArray<TRibbonGroupState>;
  SetLength(LStates, LTab.Groups.Count);

  var LTotal := Sc(CGROUP_PAD);
  for var I := 0 to LTab.Groups.Count - 1 do
  begin
    LStates[I] := rgsNormal;

    if LTab.Groups[I].Visible then
    begin
      Inc(LTotal, MeasureGroup(LTab.Groups[I], rgsNormal) + Sc(CGROUP_GAP));
    end;
  end;

  var LAvail := Width - Sc(CGROUP_PAD);

  { 접는 꺾쇠의 자리는 그룹이 덮지 않는다 }
  if not FMinButtonRect.IsEmpty then
  begin
    LAvail := FMinButtonRect.Left - Sc(2);
  end;

  { 줄이는 차례 — ShrinkPriority 가 큰 그룹부터, 같으면 오른쪽부터 }
  var LOrder: TArray<Integer>;
  SetLength(LOrder, LTab.Groups.Count);

  for var I := 0 to High(LOrder) do
  begin
    LOrder[I] := High(LOrder) - I;
  end;

  for var I := 1 to High(LOrder) do
  begin
    var LMoved := LOrder[I];
    var J := I - 1;

    while (J >= 0) and (LTab.Groups[LOrder[J]].ShrinkPriority < LTab.Groups[LMoved].ShrinkPriority) do
    begin
      LOrder[J + 1] := LOrder[J];
      Dec(J);
    end;

    LOrder[J + 1] := LMoved;
  end;

  { 2) 넘치면 Word 처럼 <b>오른쪽 그룹부터, 한 그룹을 끝까지</b> 줄인다 — 그 그룹을 압축 → 그림만 → 접힘으로
       낮춰 보고, 그래도 모자라면 그제서야 그 왼쪽 그룹을 건드린다. 왼쪽(가장 자주 쓰는 그룹)은
       오른쪽이 모두 접힐 때까지 제 모습을 지킨다. (Word 를 같은 폭으로 놓고 견준 결과다.) }
  for var LStep := 0 to High(LOrder) do
  begin
    var I := LOrder[LStep];

    if LTotal <= LAvail then
    begin
      Break;
    end;

    if not LTab.Groups[I].Visible then
    begin
      Continue;
    end;

    for var LState := rgsCompact to rgsCollapsed do
    begin
      var LOld := MeasureGroup(LTab.Groups[I], LStates[I]);
      var LNew := MeasureGroup(LTab.Groups[I], LState);

      if LNew < LOld then
      begin
        LStates[I] := LState;
        Dec(LTotal, LOld - LNew);
      end;

      if LTotal <= LAvail then
      begin
        Break;
      end;
    end;
  end;

  { 3) 확정된 상태로 자리를 잡는다. }
  var LX := Sc(CGROUP_PAD);

  for var I := 0 to LTab.Groups.Count - 1 do
  begin
    var LGrp := LTab.Groups[I];
    LGrp.FBounds := TRect.Empty;
    LGrp.FLauncherRect := TRect.Empty;

    if not LGrp.Visible then
    begin
      { 안 보이는 그룹의 아이템은 얹은 컨트롤도 숨긴다. }
      for var K := 0 to LGrp.Items.Count - 1 do
      begin
        LGrp.Items[K].FBounds := TRect.Empty;

        if (LGrp.Items[K].Kind = rikControl) and Assigned(LGrp.Items[K].Control) then
        begin
          LGrp.Items[K].Control.Visible := False;
        end;
      end;

      Continue;
    end;

    LGrp.FState := LStates[I];

    var LW := MeasureGroup(LGrp, LStates[I]);
    LGrp.FBounds := Rect(LX, FGroupAreaRect.Top + Sc(2), LX + LW,
      FGroupAreaRect.Bottom - Sc(2));

    if (LStates[I] = rgsCollapsed) and Assigned(FGroupPopup) and (FGroupPopup.FPopupGroup = LGrp) then
    begin
      { 이 그룹은 지금 판에 떠 있다 — 아이템 자리는 판의 것이니 건드리지 않는다 }
    end
    else
    if LStates[I] = rgsCollapsed then
    begin
      { 접힌 그룹은 아이템 자리를 잡지 않는다 — 눌렀을 때 팝업으로 보여 준다. }
      for var K := 0 to LGrp.Items.Count - 1 do
      begin
        LGrp.Items[K].FBounds := TRect.Empty;

        if (LGrp.Items[K].Kind = rikControl) and Assigned(LGrp.Items[K].Control) then
        begin
          LGrp.Items[K].Control.Visible := False;
        end;
      end;
    end
    else
    begin
      PlaceGroupItems(LGrp, LGrp.FBounds);
    end;

    if LGrp.ShowLauncher and (LStates[I] <> rgsCollapsed) then
    begin
      var LSz := Sc(CLAUNCHER);
      LGrp.FLauncherRect := Rect(LGrp.FBounds.Right - LSz - Sc(3),
        LGrp.FBounds.Bottom - LSz - Sc(1),
        LGrp.FBounds.Right - Sc(3), LGrp.FBounds.Bottom - Sc(1));
    end;

    Inc(LX, LW + Sc(CGROUP_GAP));
  end;
end;

procedure TRibbon.Relayout;
begin
  if Assigned(FPopupGallery) then
  begin
    FQatRect := TRect.Empty;
    FQatCustomRect := TRect.Empty;
    FContextBandRect := TRect.Empty;
    FTabStripRect := TRect.Empty;
    FAppRect := TRect.Empty;
    FMinButtonRect := TRect.Empty;
    FGroupAreaRect := ClientRect;
    FLayoutValid := True;
    Exit;
  end;

  if Assigned(FPopupGroup) then
  begin
    { 접힌 그룹의 판 — 그룹 하나를 줄이지 않은 모습으로 }
    FQatRect := TRect.Empty;
    FQatCustomRect := TRect.Empty;
    FContextBandRect := TRect.Empty;
    FTabStripRect := TRect.Empty;
    FAppRect := TRect.Empty;
    FMinButtonRect := TRect.Empty;
    FGroupAreaRect := ClientRect;
    FPopupBounds := Rect(Sc(CGROUP_PAD), Sc(2), Width - Sc(CGROUP_PAD), Height - Sc(2));
    PlaceGroupItems(FPopupGroup, FPopupBounds);

    FPopupLauncherRect := TRect.Empty;
    if FPopupGroup.ShowLauncher then
    begin
      var LSz := Sc(CLAUNCHER);
      FPopupLauncherRect := Rect(FPopupBounds.Right - LSz - Sc(3), FPopupBounds.Bottom - LSz - Sc(1),
        FPopupBounds.Right - Sc(3), FPopupBounds.Bottom - Sc(1));
    end;

    FLayoutValid := True;
    Exit;
  end;

  { QAT 아이템 자리 — 왼쪽부터 한 칸씩. }
  var LQx := Sc(6);
  var LBtn := Sc(CQAT_BTN);

  for var I := 0 to FQuickAccess.Count - 1 do
  begin
    var LItem := FQuickAccess[I];
    LItem.FBounds := TRect.Empty;
    LItem.FEffSize := risSmall;

    if not LItem.Visible or not QuickAccessRowShown then
    begin
      Continue;
    end;

    LItem.FBounds := Rect(LQx, Sc(1), LQx + LBtn, Sc(1) + LBtn);
    Inc(LQx, LBtn + Sc(1));
  end;

  { 주의: QAT 오른쪽 끝의 '사용자 지정' 꺾쇠 — Office 에 늘 있는 단추다.
    이것이 없으면 QAT 를 손볼 방법이 우클릭뿐이라 발견하기 어렵다. }
  if QuickAccessRowShown then
  begin
    FQatCustomRect := Rect(LQx, Sc(1), LQx + LBtn, Sc(1) + LBtn);
  end
  else
  begin
    FQatCustomRect := TRect.Empty;
  end;

  LayoutTabStrip;
  LayoutGroups;

  FLayoutValid := True;
end;

function TRibbon.TabAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Visible and FTabs[I].FTabRect.Contains(Point(AX, AY)) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TRibbon.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  var LTab := TabAt(AX, AY);
  if (LTab >= 0) and (LTab < FTabs.Count) then
  begin
    Exit(FTabs[LTab]);
  end;

  Result := ItemAt(AX, AY);

  { 아이템이 아닌 그룹 안(캡션 줄·빈 자리)이면 그 그룹. 구분선은 실행 중에는 눌리지 않지만 디자인 중에는 고를 수 있다. }
  if Result = nil then
  begin
    for var LGrp in ShownGroups do
    begin
      for var I := 0 to LGrp.Items.Count - 1 do
      begin
        if (LGrp.Items[I].Kind = rikSeparator) and LGrp.Items[I].FBounds.Contains(Point(AX, AY)) then
        begin
          Exit(LGrp.Items[I]);
        end;
      end;

      if LGrp.FBounds.Contains(Point(AX, AY)) then
      begin
        Exit(LGrp);
      end;
    end;
  end;
end;

procedure TRibbon.DesignItemClick(AItem: TPersistent);
begin
  if (AItem is TRibbonTab) and (TRibbonTab(AItem).Index <> FActiveTabIndex) then
  begin
    ActiveTabIndex := TRibbonTab(AItem).Index;
    DesignModified(Self);
  end;
end;

function TRibbon.ItemAt(AX, AY: Integer): TRibbonItem;
begin
  Result := nil;
  var LPt := Point(AX, AY);

  { QAT 먼저 — 위쪽 줄이라 그룹과 겹치지 않는다. }
  for var I := 0 to FQuickAccess.Count - 1 do
  begin
    if FQuickAccess[I].FBounds.Contains(LPt) then
    begin
      Result := FQuickAccess[I];
      Exit;
    end;
  end;

  for var LGrp in ShownGroups do
  begin
    for var I := 0 to LGrp.Items.Count - 1 do
    begin
      var LItem := LGrp.Items[I];

      if (LItem.Kind <> rikSeparator) and LItem.FBounds.Contains(LPt) then
      begin
        Result := LItem;
        Exit;
      end;
    end;
  end;
end;

function TRibbon.UIAItemHelp(AItem: TRibbonItem): string;
begin
  Result := '';

  { 이름뿐인 툴팁은 내지 않는다 — 화면 리더가 같은 말을 두 번 읽는다 }
  if (AItem.ShortcutText <> '') or (AItem.Description <> '') or
     ((AItem.Hint <> '') and (AItem.DisplayCaption <> '') and not SameText(AItem.Hint, AItem.DisplayCaption)) then
  begin
    Result := BuildItemHint(AItem);
  end;
end;

function TRibbon.BuildItemHint(AItem: TRibbonItem): string;
begin
  { 주의: Office 식 '큰 툴팁' — 제목(굵게) + 단축키 + 설명.
    새 팝업을 만들지 않고 이미 있는 THintWindow 의 HTML 힌트를 쓴다. }
  Result := '';

  if not Assigned(AItem) then
  begin
    Exit;
  end;

  var LTitle := AItem.DisplayCaption;

  if LTitle = '' then
  begin
    LTitle := AItem.Hint;
  end;

  if LTitle = '' then
  begin
    Exit;
  end;

  Result := '<b>' + LTitle + '</b>';

  if AItem.ShortcutText <> '' then
  begin
    Result := Result + ' <kbd>' + AItem.ShortcutText + '</kbd>';
  end;

  var LBody := AItem.Description;

  if LBody = '' then
  begin
    LBody := AItem.Hint;
  end;

  { 제목과 같은 글이면 한 번만 보여 준다. }
  if (LBody <> '') and not SameText(LBody, LTitle) then
  begin
    Result := Result + '<br>' + LBody;
  end;
end;

{ 떠 있는 리본 바깥을 눌렀는지 감시한다. WH_MOUSE 는 <b>스레드 로컬</b> 훅이라
  이 앱의 UI 스레드에만 걸린다(Vcl.HintWindow 와 같은 관용구). }
function RibbonMouseHookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  if (ACode >= 0) and Assigned(GFloatingRibbon) then
  begin
    case AWParam of
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN,
      WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_NCMBUTTONDOWN:
        begin
          GFloatingRibbon.CollapseIfOutside(PMouseHookStruct(ALParam)^.pt);
        end;
    end;
  end;

  Result := CallNextHookEx(GRibbonMouseHook, ACode, AWParam, ALParam);
end;

function RibbonKeyHookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  { 주의: WH_GETMESSAGE 로 본다 — WH_KEYBOARD 는 큐에 부쳐진 키(자동화·접근성 도구)를 보지 못한다.
    꺼낸 메시지일 때만(PM_REMOVE) 다루고, 삼킬 때는 WM_NULL 로 바꾼다. }
  if (ACode = HC_ACTION) and (AWParam = PM_REMOVE) and Assigned(GRibbons) then
  begin
    var LMsg := PMsg(ALParam);

    if (LMsg^.message = WM_KEYDOWN) or (LMsg^.message = WM_SYSKEYDOWN) or
       (LMsg^.message = WM_KEYUP) or (LMsg^.message = WM_SYSKEYUP) then
    begin
      var LRoot := GetAncestor(LMsg^.hwnd, GA_ROOT);

      for var I := 0 to GRibbons.Count - 1 do
      begin
        var LRibbon := GRibbons[I];

        if Assigned(LRibbon.FPopupOwner) or (csDesigning in LRibbon.ComponentState) or
           (csDestroying in LRibbon.ComponentState) or not LRibbon.Showing then
        begin
          Continue;
        end;

        { 주의: 폼의 Handle 이 아니라 리본이 얹힌 <b>실제 창</b>으로 견준다 — 창 없는 컨트롤이라 그 둘은 다르다 }
        var LWindow := LRibbon.WindowControl;

        if not Assigned(LWindow) or not LWindow.HandleAllocated or
           (GetAncestor(LWindow.Handle, GA_ROOT) <> LRoot) then
        begin
          Continue;
        end;

        var LDown := (LMsg^.message = WM_KEYDOWN) or (LMsg^.message = WM_SYSKEYDOWN);

        if LRibbon.HookKey(Word(LMsg^.wParam), LDown, LDown and ((LMsg^.lParam and $40000000) <> 0)) then
        begin
          LMsg^.message := WM_NULL;
        end;

        Break;
      end;
    end;
  end;

  Result := CallNextHookEx(GRibbonKeyHook, ACode, AWParam, ALParam);
end;

procedure RegisterRibbon(ARibbon: TRibbon);
begin
  if not Assigned(GRibbons) then
  begin
    GRibbons := TList<TRibbon>.Create;
  end;

  GRibbons.Add(ARibbon);

  if GRibbonKeyHook = 0 then
  begin
    GRibbonKeyHook := SetWindowsHookEx(WH_GETMESSAGE, @RibbonKeyHookProc, 0, GetCurrentThreadId);
  end;
end;

procedure UnregisterRibbon(ARibbon: TRibbon);
begin
  if not Assigned(GRibbons) then
  begin
    Exit;
  end;

  GRibbons.Remove(ARibbon);

  if GRibbons.Count = 0 then
  begin
    if GRibbonKeyHook <> 0 then
    begin
      UnhookWindowsHookEx(GRibbonKeyHook);
      GRibbonKeyHook := 0;
    end;

    FreeAndNil(GRibbons);
  end;
end;

function TRibbon.HookKey(AKey: Word; ADown, ARepeat: Boolean): Boolean;
begin
  Result := False;

  if ADown then
  begin
    FKeyboardActive := True;
  end;

  { 판·메뉴·백스테이지가 떠 있는 동안은 그쪽이 키를 받는다 }
  if Assigned(FGroupPopup) or (FPopupDepth > 0) or HasActivePopupControl or
     (Assigned(FBackstage) and FBackstage.Visible) then
  begin
    FAltAlone := False;
    Exit;
  end;

  if AKey = VK_MENU then
  begin
    if ADown then
    begin
      if not ARepeat then
      begin
        FAltAlone := True;
      end;

      Exit;
    end;

    { Alt 를 단독으로 눌렀다 떼면 키팁을 켜고 끈다. 키를 삼킨다 — 안 그러면 창의 시스템 메뉴가 함께 열린다. }
    if FAltAlone then
    begin
      FAltAlone := False;

      if FKeyTipStage = ktsNone then
      begin
        BeginKeyTips;
      end
      else
      begin
        EndKeyTips;
        CollapseTemporary;
      end;

      Result := True;
    end;

    Exit;
  end;

  if ADown then
  begin
    FAltAlone := False;
  end;

  if FKeyTipStage = ktsNone then
  begin
    { Office 관례 — Ctrl+F1 로 리본을 접었다 편다(포커스가 어디 있든). }
    if ADown and (AKey = VK_F1) and (GetKeyState(VK_CONTROL) < 0) then
    begin
      if not ARepeat then
      begin
        Minimized := not Minimized;
      end;

      Result := True;
    end;

    Exit;
  end;

  { 키팁이 떠 있다. Alt 를 누른 채 치는 글자는 CM_DIALOGCHAR 로 온다. }
  if (GetKeyState(VK_MENU) < 0) or (AKey in [VK_SHIFT, VK_CONTROL]) then
  begin
    Exit;
  end;

  case AKey of
    VK_ESCAPE:
    begin
      if ADown then
      begin
        { 한 단계 물러난다 — 친 글자 → 탭 선택 → 해제 }
        if FKeyTipTyped <> '' then
        begin
          FKeyTipTyped := '';
          Invalidate;
        end
        else
        if FKeyTipStage = ktsItems then
        begin
          BeginKeyTips;
          CollapseTemporary;
        end
        else
        begin
          EndKeyTips;
        end;
      end;

      Result := True;
    end;

    Ord('A')..Ord('Z'), Ord('0')..Ord('9'):
    begin
      { 맞는 키팁이 없는 글자는 버린다(Office) — 문서에 글자가 들어가면 안 된다 }
      if ADown then
      begin
        ProcessKeyTip(Char(AKey));
      end;

      Result := True;
    end;

    VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_TAB:
    begin
      { 화살표를 누르면 키팁이 꺼지고 리본 안을 키보드로 다닌다 — 포커스를 리본으로 옮기면 이 키부터 리본이 받는다 }
      if ADown then
      begin
        EndKeyTips;

        if CanFocus then
        begin
          SetFocus;
        end;
      end;
    end;
  else
    if ADown then
    begin
      EndKeyTips;
      CollapseTemporary;
    end;
  end;
end;

procedure InstallRibbonMouseHook(ARibbon: TRibbon);
begin
  GFloatingRibbon := ARibbon;

  if GRibbonMouseHook = 0 then
  begin
    GRibbonMouseHook := SetWindowsHookEx(WH_MOUSE, @RibbonMouseHookProc, 0,
      GetCurrentThreadId);
  end;
end;

procedure RemoveRibbonMouseHook(ARibbon: TRibbon);
begin
  { 내가 건 훅일 때만 거둔다 — 남의 것을 끊으면 그쪽이 영영 안 닫힌다. }
  if GFloatingRibbon <> ARibbon then
  begin
    Exit;
  end;

  GFloatingRibbon := nil;

  if GRibbonMouseHook <> 0 then
  begin
    UnhookWindowsHookEx(GRibbonMouseHook);
    GRibbonMouseHook := 0;
  end;
end;

procedure TRibbon.PopupMenuAt(AMenu: TPopupMenu; AX, AY: Integer);
begin
  if not Assigned(AMenu) then
  begin
    Exit;
  end;

  Inc(FPopupDepth);
  try
    AMenu.Popup(AX, AY);
  finally
    Dec(FPopupDepth);
  end;
end;

procedure TRibbon.CollapseIfOutside(const AScreenPt: TPoint);
begin
  if not FTempExpanded then
  begin
    Exit;
  end;

  { 주의: 드롭다운이 떠 있는 동안의 클릭은 '바깥'이 아니다 — 메뉴는 리본과 다른 창이라
    이 검사를 빼면 메뉴 항목을 고르는 순간 리본이 먼저 접혀 자리가 흔들린다. }
  if FPopupDepth > 0 then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  var LPt := ScreenToClient(AScreenPt);

  if ClientRect.Contains(LPt) then
  begin
    Exit;   { 리본 안이면 그대로 둔다 }
  end;

  CollapseTemporary;
end;

procedure TRibbon.BeginLayoutFreeze;
begin
  if not Assigned(Parent) or not Parent.HandleAllocated then
  begin
    Exit;
  end;

  { 이 순간부터 부모와 그 자식들은 화면에 아무것도 올리지 않는다 —
    재배치 중의 SetWindowPos 가 만드는 중간 상태가 아예 보이지 않는다. }
  SendMessage(Parent.Handle, WM_SETREDRAW, 0, 0);
end;

procedure TRibbon.EndLayoutFreeze;
begin
  if not Assigned(Parent) or not Parent.HandleAllocated then
  begin
    Exit;
  end;

  SendMessage(Parent.Handle, WM_SETREDRAW, 1, 0);

  { 주의: 재도색을 끈 동안에는 무효 영역이 쌓이지 않는다 — 켠 뒤 <b>직접</b> 전체를
    무효화해야 한다. RDW_ALLCHILDREN 으로 형제까지, RDW_UPDATENOW 로 지금 당장. }
  RedrawWindow(Parent.Handle, nil, 0,
    RDW_INVALIDATE or RDW_ALLCHILDREN or RDW_UPDATENOW or RDW_ERASE);
end;

procedure TRibbon.BeginTempExpand;
begin
  if FTempExpanded or not FMinimized then
  begin
    Exit;
  end;

  FTempExpanded := True;
  FMinimized := False;   { 그룹 영역을 그리도록 — 프로퍼티를 거치면 Align 처리와 엉킨다 }

  { 주의: 본문을 밀지 않고 <b>덮는다</b>. alTop 인 채로 높이만 키우면 VCL 정렬이 다시 돌아
    아래 본문이 통째로 밀려 내려간다 — Office 의 접힌 리본은 떠 있는 판으로 펼쳐진다.
    백스테이지와 같은 수법: 정렬에서 빠져나와 앞으로 끌어올린다.

    주의: 배치를 한 번만 돌게 묶는다. Align 과 Height 를 따로 건드리면 부모가 두 번
    재정렬되고, 그 사이 잠깐 드러나는 띠가 칠해지지 않아 검게 번쩍인다. }
  BeginLayoutFreeze;
  try
    if Assigned(Parent) then
    begin
      Parent.DisableAlign;
    end;

    try
      if Align = alTop then
      begin
        FFloatRestore := True;
        Align := alNone;
        Anchors := [akLeft, akTop, akRight];
      end;

      Height := CalcHeight;
    finally
      if Assigned(Parent) then
      begin
        Parent.EnableAlign;
      end;
    end;

    BringToFront;

    { 떠 있는 동안에만 훅을 건다 — 바깥을 누르면 도로 접는다. }
    InstallRibbonMouseHook(Self);

    InvalidateLayout;
    HideInactiveItems;   { 보이지 않게 될 탭의 얹은 컨트롤 정리 }
  finally
    EndLayoutFreeze;
  end;

  UpdateShownItemActions(Self);
end;

procedure TRibbon.CollapseTemporary;
begin
  { 잠시 펼친 상태였다면 도로 접는다. }
  if not FTempExpanded then
  begin
    Exit;
  end;

  FTempExpanded := False;
  FMinimized := True;

  RemoveRibbonMouseHook(Self);

  { 주의: 순서가 중요하다. Align 을 먼저 되돌리면 그 순간 리본은 아직 '펼친
    높이' 라 부모가 그 높이로 한 번 배치하고(본문이 리본 높이만큼 통째로 내려감),
    이어서 Height 를 줄이며 다시 배치한다 — 그 사이 드러난 띠가 칠해지지 않아
    검게 번쩍인다. 정렬 밖(alNone)에 있는 동안 높이를 먼저 줄이면 부모 재정렬은
    Align 복귀 때 한 번만 일어난다. }
  BeginLayoutFreeze;
  try
    if Assigned(Parent) then
    begin
      Parent.DisableAlign;
    end;

    try
      Height := CalcHeight;   { alNone 이라 이 대입은 부모를 건드리지 않는다 }

      if FFloatRestore then
      begin
        FFloatRestore := False;
        Align := alTop;   { 이미 최종 높이 — 배치가 한 번만 돈다 }
      end;
    finally
      if Assigned(Parent) then
      begin
        Parent.EnableAlign;
      end;
    end;

    InvalidateLayout;

    { 주의: 접히는 쪽이라 여기가 가장 중요하다. }
    HideInactiveItems;
  finally
    EndLayoutFreeze;
  end;
end;

/// <summary>갤러리의 마지막 줄이 시작하는 선택지 인덱스.</summary>
function GalleryLastRow(AItem: TRibbonItem): Integer;
begin
  Result := 0;
  if AItem.Choices.Count > 0 then
  begin
    Result := ((AItem.Choices.Count - 1) div CGALLERY_SHOWN) * CGALLERY_SHOWN;
  end;
end;

function TRibbon.GalleryButtonStrip(AItem: TRibbonItem): TRect;
begin
  Result := TRect.Empty;

  if not Assigned(AItem) or (AItem.Kind <> rikGallery) or AItem.FBounds.IsEmpty then
  begin
    Exit;
  end;

  var LW := Sc(CGALLERY_BTN_W);

  if AItem.FBounds.Width <= LW * 2 then
  begin
    Exit;
  end;

  Result := Rect(AItem.FBounds.Right - LW, AItem.FBounds.Top,
    AItem.FBounds.Right, AItem.FBounds.Bottom);
end;

function TRibbon.GalleryButtonAt(AItem: TRibbonItem; AX, AY: Integer): Integer;
begin
  Result := -1;

  var LStrip := GalleryButtonStrip(AItem);

  if LStrip.IsEmpty or not LStrip.Contains(Point(AX, AY)) then
  begin
    Exit;
  end;

  { 띠를 위에서부터 3등분 — ▲ / ▼ / ⌄(펼침). Office 와 같은 배치다. }
  var LThird := LStrip.Height div 3;

  if LThird <= 0 then
  begin
    Exit(2);
  end;

  Result := Min(2, (AY - LStrip.Top) div LThird);
end;

procedure TRibbon.ScrollGallery(AItem: TRibbonItem; ADelta: Integer);
begin
  if not Assigned(AItem) or (AItem.Kind <> rikGallery) then
  begin
    Exit;
  end;

  { Office 의 갤러리는 <b>한 줄씩</b> 넘긴다 — 보이는 칸 수가 한 줄이다. 마지막 줄은 덜 찰 수 있다. }
  var LMaxTop := GalleryLastRow(AItem);
  var LNew := Max(0, Min(LMaxTop, AItem.FGalleryTop + ADelta * CGALLERY_SHOWN));

  if LNew = AItem.FGalleryTop then
  begin
    Exit;
  end;

  AItem.FGalleryTop := LNew;
  Invalidate;
end;

function TRibbon.GalleryCellAt(AItem: TRibbonItem; AX: Integer): Integer;
begin
  Result := -1;

  if not Assigned(AItem) or (AItem.Kind <> rikGallery) then
  begin
    Exit;
  end;

  { 오른쪽 단추 띠는 칸이 아니다. }
  var LStrip := GalleryButtonStrip(AItem);

  if not LStrip.IsEmpty and (AX >= LStrip.Left) then
  begin
    Exit;
  end;

  var LCell := GalleryCellWidth(AItem);

  if LCell <= 0 then
  begin
    Exit;
  end;

  var LSlot := (AX - AItem.FBounds.Left - Sc(2)) div LCell;

  if (LSlot < 0) or (LSlot >= CGALLERY_SHOWN) then
  begin
    Exit;
  end;

  { 주의: 슬롯이 아니라 <b>선택지 인덱스</b>를 돌려준다 — 굴려 놓은 만큼 더해야 한다.
    이걸 빠뜨리면 스크롤한 뒤 엉뚱한 항목이 골라진다. }
  var LIdx := AItem.FGalleryTop + LSlot;

  if LIdx < AItem.Choices.Count then
  begin
    Result := LIdx;
  end;
end;

procedure TRibbon.ShowGalleryDropdown(AItem: TRibbonItem);
begin
  { 갤러리 펼침 — Office 처럼 선택지 전부를 <b>격자 판</b>으로 낸다. 판은 리본 안의 갤러리 자리를 덮고 뜬다. }
  if not Assigned(AItem) or (AItem.Choices.Count = 0) or Assigned(FGalleryWindow) or Assigned(FPopupGallery) then
  begin
    Exit;
  end;

  { 갤러리가 아닌 아이템의 선택지(드롭다운 단추)는 메뉴다 }
  if AItem.Kind <> rikGallery then
  begin
    var LMenu := TPopupMenu.Create(Self);
    try
      for var I := 0 to AItem.Choices.Count - 1 do
      begin
        var LMi := LMenu.AddItem(AItem.Choices[I], ExecuteHandler(AItem, I));

        if Assigned(LMi) then
        begin
          { 배타 선택이므로 가운데 점 표기 }
          LMi.GroupIndex := 1;
          LMi.Checked := I = AItem.ChoiceIndex;
        end;
      end;

      var LMenuAt := ClientToScreen(Point(AItem.FBounds.Left, AItem.FBounds.Bottom));
      PopupMenuAt(LMenu, LMenuAt.X, LMenuAt.Y);
    finally
      LMenu.Free;
    end;

    Exit;
  end;

  var LPanel := TRibbon.Create(nil);
  var LPopup: TPopupControl := nil;
  try
    LPanel.FPopupOwner := Self;
    LPanel.FPopupGallery := AItem;
    LPanel.FGalleryHot := Max(0, AItem.ChoiceIndex);
    LPanel.FGroupHeight := FGroupHeight;
    LPanel.Align := alNone;
    LPanel.Font := Font;

    { 보이는 줄 수만큼의 크기 — 줄이 더 있으면 굴린다(막대 자리만큼 넓힌다) }
    var LRows := Min(CGALLERY_PANEL_ROWS, LPanel.GalleryPanelRows);
    var LRowEnd := LPanel.GalleryPanelCell(CGALLERY_SHOWN - 1);
    var LLast := LPanel.GalleryPanelCell((LRows - 1) * CGALLERY_SHOWN);
    var LBarW := if LPanel.GalleryPanelRows > CGALLERY_PANEL_ROWS then Sc(5) else 0;

    LPanel.SetBounds(0, 0, LRowEnd.Right + Sc(5) + LBarW, LLast.Bottom + Sc(4));
    LPanel.ShowGalleryPanelCell(LPanel.FGalleryHot);

    LPopup := TPopupControl.CreatePopup(LPanel);
    FGalleryWindow := LPopup;
    FGalleryPanel := LPanel;
    FPendingChoice := -1;

    var LPt := ClientToScreen(Point(AItem.FBounds.Left, AItem.FBounds.Top));

    Inc(FPopupDepth);
    try
      LPopup.Opener := Self;
      LPopup.ShowAt(LPt.X, LPt.Y);
    finally
      Dec(FPopupDepth);
    end;
  finally
    FGalleryWindow := nil;
    FGalleryPanel := nil;
    LPanel.FPopupGallery := nil;
    LPanel.FPopupOwner := nil;
    LPanel.Parent := nil;
    LPopup.Free;
    LPanel.Free;
    Invalidate;
  end;

  { 판에서 고른 칸을 이제 실행한다 }
  var LChoice := FPendingChoice;
  FPendingChoice := -1;

  if (LChoice >= 0) and (LChoice < AItem.Choices.Count) then
  begin
    AItem.ChoiceIndex := LChoice;
    { 리본 안의 갤러리는 고른 칸이 있는 줄을 보여 준다(Office) }
    AItem.FGalleryTop := (LChoice div CGALLERY_SHOWN) * CGALLERY_SHOWN;
    ExecuteItem(AItem);
  end;
end;

procedure TRibbon.ActivateItem(AItem: TRibbonItem);
begin
  if not Assigned(AItem) or not AItem.DisplayEnabled then
  begin
    Exit;
  end;

  { 메뉴를 여는 것이 본업인 종류만 펼친다 — 나머지는(split 포함) 주 명령을 실행한다.
    split 의 화살표는 좌표가 있어야 가려낼 수 있으므로 키보드에서는 Alt+↓ 로 연다. }
  case AItem.Kind of
    rikDropdown:
    begin
      ShowItemDropdown(AItem);
    end;

    rikGallery:
    begin
      ShowGalleryDropdown(AItem);
    end;
  else
    ExecuteItem(AItem);
  end;
end;

procedure TRibbon.DoEnter;
begin
  inherited DoEnter;

  { 들어오면 탭 줄부터 — 아무 데도 앉지 않은 채로 두면 화살표가 어디서 시작할지 알 수 없다. }
  Invalidate;
end;

procedure TRibbon.DoExit;
begin
  { 나갈 때 키보드 자리를 지운다 — 포커스가 없는데 포커스 사각이 남아 있으면
    지금 어디에 입력이 가는지 잘못 알려 준다. }
  FKeyItem := nil;
  FAltAlone := False;

  { 배지도 걷는다 — 다음 글자를 받을 곳이 없는데 배지만 떠 있으면 안내가 거짓이 된다.
    (호스트가 TRibbonForm 이면 그쪽이 계속 받으므로 그때는 폼이 다시 켠다.) }
  EndKeyTips;

  Invalidate;

  inherited DoExit;
end;

function TRibbon.KeyItems: TArray<TRibbonItem>;
begin
  Result := nil;

  var LList := TList<TRibbonItem>.Create;
  try
    for var LGroup in ShownGroups do
    begin
      if not LGroup.Visible then
      begin
        Continue;
      end;

      { 접힌 그룹은 아이템이 배치되지 않는다 — 그룹 자체가 하나의 단추처럼 동작하므로
        아래 Bounds 검사에서 자연히 걸러진다. }
      for var I := 0 to LGroup.Items.Count - 1 do
      begin
        var LItem := LGroup.Items[I];

        if LItem.FBounds.IsEmpty or not LItem.Visible or not LItem.DisplayEnabled then
        begin
          Continue;
        end;

        if LItem.Kind in [rikSeparator, rikControl] then
        begin
          Continue;
        end;

        LList.Add(LItem);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TRibbon.IsApplicationKeyTipStored: Boolean;
begin
  Result := FApplicationKeyTip <> 'F';
end;

procedure TRibbon.ApplicationButtonClick;
begin
  if Assigned(FBackstage) then
  begin
    FBackstage.Open;
  end;

  if Assigned(FOnApplicationClick) then
  begin
    FOnApplicationClick(Self);
  end;
end;

function TRibbon.MoveKeyItemVertical(ADown: Boolean): Boolean;
begin
  Result := False;

  if not Assigned(FKeyItem) then
  begin
    Exit;
  end;

  { 같은 세로줄(가로로 겹치는 것) 가운데 그 방향으로 가장 가까운 아이템 }
  var LFrom := FKeyItem.FBounds;
  var LBest: TRibbonItem := nil;
  var LBestGap := MaxInt;

  for var LItem in KeyItems do
  begin
    var LTo := LItem.FBounds;

    if (LItem = FKeyItem) or (LTo.Right <= LFrom.Left) or (LTo.Left >= LFrom.Right) then
    begin
      Continue;
    end;

    var LGap := if ADown then LTo.Top - LFrom.Bottom else LFrom.Top - LTo.Bottom;

    if (LGap >= -Sc(1)) and (LGap < LBestGap) then
    begin
      LBestGap := LGap;
      LBest := LItem;
    end;
  end;

  if Assigned(LBest) then
  begin
    SetKeyItem(LBest);
    Result := True;
  end;
end;

procedure TRibbon.MoveKeyItem(ADelta: Integer);
begin
  var LItems := KeyItems;
  if Length(LItems) = 0 then
  begin
    Exit;
  end;

  var LIndex := -1;
  for var I := 0 to High(LItems) do
  begin
    if LItems[I] = FKeyItem then
    begin
      LIndex := I;
      Break;
    end;
  end;

  { 아직 아이템에 앉지 않았으면(탭 줄) 방향에 맞는 끝에서 시작한다. }
  if LIndex < 0 then
  begin
    if ADelta >= 0 then
    begin
      SetKeyItem(LItems[0]);
    end
    else
    begin
      SetKeyItem(LItems[High(LItems)]);
    end;

    Exit;
  end;

  { 끝에서 순환하지 않는다 — 되감기면 지금 어디인지 놓치기 쉽다(트리·칸반과 같은 규칙). }
  LIndex := EnsureRange(LIndex + ADelta, 0, High(LItems));
  SetKeyItem(LItems[LIndex]);
end;

procedure TRibbon.SetKeyItem(AItem: TRibbonItem);
begin
  if FKeyItem = AItem then
  begin
    Exit;
  end;

  FKeyItem := AItem;
  Invalidate;
end;

procedure TRibbon.KeyPress(var AKey: Char);
begin
  { 주의: 키팁 2단계 — Alt 를 뗀 뒤에는 '맨 글자'를 키팁으로 받는다.
    (Alt 를 누른 채 친 글자는 CM_DIALOGCHAR 로 리본이 직접 받는다.) }
  if (FKeyTipStage <> ktsNone) and ProcessKeyTip(AKey) then
  begin
    AKey := #0;
    Exit;
  end;

  inherited KeyPress(AKey);
end;

procedure TRibbon.KeyUp(var AKey: Word; AShift: TShiftState);
begin
  if (AKey = VK_MENU) and FAltAlone then
  begin
    FAltAlone := False;

    if FKeyTipStage = ktsNone then
    begin
      BeginKeyTips;
    end
    else
    begin
      EndKeyTips;
    end;

    { 키를 소비한다 — 안 그러면 창의 시스템 메뉴가 함께 열린다. }
    AKey := 0;
    Exit;
  end;

  inherited KeyUp(AKey, AShift);
end;

procedure TRibbon.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if not FKeyboardActive then
  begin
    FKeyboardActive := True;
    Invalidate;
  end;

  { 펼친 갤러리 판 — 화살표로 칸을 옮기고 Enter 로 고른다 }
  if Assigned(FPopupGallery) then
  begin
    var LCount := FPopupGallery.Choices.Count;
    var LNew := FGalleryHot;

    case AKey of
      VK_LEFT: Dec(LNew);
      VK_RIGHT: Inc(LNew);
      VK_UP: Dec(LNew, CGALLERY_SHOWN);
      VK_DOWN: Inc(LNew, CGALLERY_SHOWN);
      VK_HOME: LNew := 0;
      VK_END: LNew := LCount - 1;
      VK_RETURN, VK_SPACE:
      begin
        PickGalleryPanelCell(FGalleryHot);
        AKey := 0;
        Exit;
      end;
    else
      inherited KeyDown(AKey, AShift);
      Exit;
    end;

    if (LNew >= 0) and (LNew < LCount) then
    begin
      FGalleryHot := LNew;
      ShowGalleryPanelCell(LNew);
      Invalidate;
    end;

    AKey := 0;
    Exit;
  end;

  { Alt 단독 여부 판정 — Alt 가 눌리면 후보로 두고, 다른 키가 오면 취소한다.
    (TRibbonForm 과 같은 규칙. 폼이 있으면 폼이 먼저 소비하므로 겹치지 않는다.) }
  FAltAlone := AKey = VK_MENU;

  { Office 관례 — Ctrl+F1 로 리본을 접었다 편다. }
  if (AKey = VK_F1) and (ssCtrl in AShift) then
  begin
    Minimized := not Minimized;
    AKey := 0;
    Exit;
  end;

  { 키팁이 떠 있는 동안 Esc 는 한 단계 물러난다 — 2단계면 탭 선택으로, 1단계면 해제.
    주의: 아래의 '아이템 → 탭 줄' Esc 보다 <b>먼저</b> 본다. 배지가 떠 있는데 키보드 자리만
    올라가면 배지가 남아 무엇이 켜져 있는지 알 수 없다. }
  if (AKey = VK_ESCAPE) and (FKeyTipStage <> ktsNone) then
  begin
    { 여러 글자 키팁을 치던 중이면 친 글자부터 지운다 }
    if FKeyTipTyped <> '' then
    begin
      FKeyTipTyped := '';
      Invalidate;
    end
    else
    if (FKeyTipStage = ktsItems) and not Assigned(FPopupGroup) then
    begin
      BeginKeyTips;
    end
    else
    begin
      EndKeyTips;

      { 판의 키팁에서 물러나면 판이 닫힌다 }
      if Assigned(FPopupOwner) then
      begin
        FPopupOwner.CloseGroupPopup;
      end;
    end;

    AKey := 0;
    Exit;
  end;

  { Alt+↓ / F4 — 펼칠 수 있는 아이템을 명시적으로 연다(콤보 관례). Alt+F4 는 창의 것이다. }
  if Assigned(FKeyItem) and
     (((AKey = VK_DOWN) and (ssAlt in AShift)) or ((AKey = VK_F4) and not (ssAlt in AShift))) then
  begin
    if FKeyItem.Kind in [rikDropdown, rikSplit, rikGallery] then
    begin
      if FKeyItem.Kind = rikGallery then
      begin
        ShowGalleryDropdown(FKeyItem);
      end
      else
      begin
        ShowItemDropdown(FKeyItem);
      end;

      AKey := 0;
      Exit;
    end;
  end;

  case AKey of
    VK_LEFT:
    begin
      if Assigned(FKeyItem) then
      begin
        MoveKeyItem(-1);
      end
      else
      begin
        ActiveTabIndex := ActiveTabIndex - 1;
      end;

      AKey := 0;
    end;

    VK_RIGHT:
    begin
      if Assigned(FKeyItem) then
      begin
        MoveKeyItem(1);
      end
      else
      begin
        ActiveTabIndex := ActiveTabIndex + 1;
      end;

      AKey := 0;
    end;

    VK_DOWN:
    begin
      if not Assigned(FKeyItem) then
      begin
        { 접혀 있으면 먼저 펼친다 — 아이템이 배치돼 있어야 앉을 자리가 생긴다. }
        if FMinimized and not FTempExpanded then
        begin
          BeginTempExpand;
        end;

        MoveKeyItem(1);
      end
      else
      begin
        { 세 줄로 쌓인 단추 사이를 오르내린다(Office) }
        MoveKeyItemVertical(True);
      end;

      AKey := 0;
    end;

    VK_UP:
    begin
      { 위에 아이템이 없으면 탭 줄로 올라간다 }
      if Assigned(FKeyItem) and not MoveKeyItemVertical(False) and not Assigned(FPopupGroup) then
      begin
        SetKeyItem(nil);
      end;

      AKey := 0;
    end;

    VK_TAB:
    begin
      { 아이템에 앉아 있는 동안 Tab 은 명령을 차례로 돈다(Office). 끝에서는 폼으로 넘긴다. }
      if Assigned(FKeyItem) then
      begin
        var LBefore := FKeyItem;
        MoveKeyItem(if ssShift in AShift then -1 else 1);

        if FKeyItem <> LBefore then
        begin
          AKey := 0;
        end;
      end;
    end;

    VK_HOME, VK_END:
    begin
      if Assigned(FKeyItem) then
      begin
        var LItems := KeyItems;
        if Length(LItems) > 0 then
        begin
          if AKey = VK_HOME then
          begin
            SetKeyItem(LItems[0]);
          end
          else
          begin
            SetKeyItem(LItems[High(LItems)]);
          end;
        end;

        AKey := 0;
      end;
    end;

    VK_RETURN, VK_SPACE:
    begin
      if Assigned(FKeyItem) then
      begin
        ActivateItem(FKeyItem);
        AKey := 0;
      end;
    end;

    VK_ESCAPE:
    begin
      { 잠시 펼친 리본은 키보드 자리가 어디든 Esc 로 도로 접힌다(Office) }
      if (Assigned(FKeyItem) or FTempExpanded) and not Assigned(FPopupGroup) then
      begin
        { 한 단계만 올라간다 — 탭 줄에서 다시 Esc 를 누르면 폼이 받는다(닫기 등). }
        SetKeyItem(nil);
        CollapseTemporary;
        AKey := 0;
      end;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TRibbon.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  { 주의: 이것이 없으면 화살표가 KeyDown 에 닿지 않는다 — 대화상자 관리자가 먼저 가로채
    형제 컨트롤로 포커스를 옮긴다. Tab 은 넘겨 둔다(폼 안을 계속 돌 수 있어야 한다). }
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;

  { 아이템에 앉아 있는 동안은 Tab 도 받는다 — 명령을 차례로 돈다 }
  if Assigned(FKeyItem) then
  begin
    AMessage.Result := AMessage.Result or DLGC_WANTTAB;
  end;
end;

procedure TRibbon.ExecuteItem(AItem: TRibbonItem);
begin
  if not Assigned(AItem) or not AItem.DisplayEnabled then
  begin
    Exit;
  end;

  { 접힌 그룹의 판에서 골랐다 — 판을 닫고, 닫힌 뒤에 원래 리본이 실행한다(Office: 명령을 고르면 판이 닫힌다) }
  if Assigned(FPopupOwner) then
  begin
    FPopupOwner.FPendingItem := AItem;
    FPopupOwner.CloseGroupPopup;
    Exit;
  end;

  { 한 번만 찾아 두고 아래에서 함께 쓴다. }
  var LCmd := FindCommand(AItem.CommandName);

  if AItem.FinishesEdit and not Vcl.Base.Controls.FinishEditBefore(LCmd) then
  begin
    Exit;
  end;

  { 토글은 눌린 상태를 뒤집는다 — 명령이 붙어 있으면 명령 쪽이 상태를 갖는다. }
  if (AItem.Kind = rikToggle) and not Assigned(LCmd) then
  begin
    AItem.Checked := not AItem.Checked;
  end;

  { 주의: <b>콜백이 지금 돌리는 항목을 지울 수 있다</b> — 명령이 리본을 다시 짜거나 탭을 닫는 경우다.
    콜백을 부를 때마다 항목이 살아 있는지 다시 본다. 지워졌으면 <c>ItemRemoved</c> 가
    <c>FExecutingItem</c> 을 내려 두므로, 그 뒤로는 항목을 건드리지 않는다. }
  var LPrevExecuting := FExecutingItem;
  FExecutingItem := AItem;
  try
    { 주의: 셋을 모두 부른다 — 서로를 막지 않는 것이 계약이다(ExecuteItem 의 remarks 참조).
      명령이 있다고 OnClick 을 건너뛰면 CommandName 을 채우는 순간 OnClick 이 조용히
      죽은 코드가 된다. }
    if Assigned(LCmd) then
    begin
      LCmd.Execute;
    end;

    if FExecutingItem = AItem then
    begin
      AItem.InvokeClick;
    end;

    if (FExecutingItem = AItem) and Assigned(FOnItemClick) then
    begin
      FOnItemClick(Self, AItem);
    end;
  finally
    FExecutingItem := LPrevExecuting;
  end;

  { 명령을 하나 고르면 잠시 펼친 리본은 도로 접힌다. }
  CollapseTemporary;

  Invalidate;
end;

function TRibbon.ExecuteHandler(AItem: TRibbonItem; AChoiceIndex: Integer): TNotifyProc;
begin
  Result := procedure(ASender: TObject)
    begin
      if AChoiceIndex >= 0 then
        AItem.ChoiceIndex := AChoiceIndex;
      ExecuteItem(AItem);
    end;
end;

function TRibbon.ToggleHandler(AItem: TRibbonItem): TNotifyProc;
begin
  Result := procedure(ASender: TObject)
    begin
      AItem.Visible := not AItem.Visible;
      FCaptionQatStale := True;
      InvalidateLayout;
      Invalidate;
    end;
end;

procedure TRibbon.ShowQuickAccessMenu;
begin
  { Office 의 '빠른 실행 도구 모음 사용자 지정' — 올려 둔 명령을 켜고 끄고,
    도구 모음·리본 자체를 감추거나 되살린다. }
  var LMenu := TPopupMenu.Create(Self);
  try
    for var I := 0 to FQuickAccess.Count - 1 do
    begin
      var LQ := FQuickAccess[I];

      var LName := LQ.DisplayCaption;

      if LName = '' then
      begin
        LName := LQ.Hint;
      end;

      if LName = '' then
      begin
        LName := Format('명령 %d', [I + 1]);
      end;

      var LMi := LMenu.AddItem(LName, ToggleHandler(LQ));

      if Assigned(LMi) then
      begin
        LMi.Checked := LQ.Visible;
      end;
    end;

    if FQuickAccess.Count > 0 then
    begin
      LMenu.AddSeparator;
    end;

    var LMinMi := LMenu.AddItem(SLang('ribbon.menu.minimize'),
      procedure(Sender: TObject)
      begin
        Minimized := not Minimized;
      end,
      'Ctrl+F1');

    if Assigned(LMinMi) then
    begin
      LMinMi.Checked := FMinimized;
    end;

    LMenu.AddItem(SLang('ribbon.menu.qat.hide'),
      procedure(Sender: TObject)
      begin
        ShowQuickAccess := False;
      end);

    var LPt := ClientToScreen(Point(FQatCustomRect.Left, FQatCustomRect.Bottom));

    { 제목 표시줄에 올라가 있으면 리본 안에 그 단추가 없다 — 누른 자리(마우스) 아래에 띄운다 }
    if FQatCustomRect.IsEmpty then
    begin
      GetCursorPos(LPt);

      var LHost := CaptionHost;

      if Assigned(LHost) and Assigned(LHost.CaptionBar) and Assigned(FCaptionQatButtons) and
         (FCaptionQatButtons.Count > 0) then
      begin
        var LCustomize := TCaptionButtonItem(FCaptionQatButtons[FCaptionQatButtons.Count - 1]);

        if not LCustomize.FRect.IsEmpty then
        begin
          LPt := LHost.CaptionBar.ClientToScreen(Point(LCustomize.FRect.Left, LCustomize.FRect.Bottom));
        end;
      end;
    end;

    PopupMenuAt(LMenu, LPt.X, LPt.Y);
  finally
    LMenu.Free;
  end;
end;

function TRibbon.SplitArrowRect(AItem: TRibbonItem): TRect;
begin
  Result := TRect.Empty;

  if not Assigned(AItem) or (AItem.Kind <> rikSplit) or AItem.FBounds.IsEmpty then
  begin
    Exit;
  end;

  var LR := AItem.FBounds;

  if AItem.FEffSize = risLarge then
  begin
    { 큰 단추 — 캡션 아래 띠가 화살표 몫이다. }
    var LBand := Sc(CSPLIT_BAND);

    if LR.Height <= LBand * 2 then
    begin
      Exit;
    end;

    Result := Rect(LR.Left, LR.Bottom - LBand, LR.Right, LR.Bottom);
  end
  else
  begin
    { 보통/작게 — 오른쪽 띠. }
    var LBand := Sc(CSPLIT_ARROW_W);

    if LR.Width <= LBand * 2 then
    begin
      Exit;
    end;

    Result := Rect(LR.Right - LBand, LR.Top, LR.Right, LR.Bottom);
  end;
end;

procedure TRibbon.ShowItemDropdown(AItem: TRibbonItem);
begin
  if not Assigned(AItem) or not AItem.DisplayEnabled then
  begin
    Exit;
  end;

  var LPt := ClientToScreen(Point(AItem.FBounds.Left, AItem.FBounds.Bottom));

  { 메뉴가 떠 있는 동안 단추는 눌린 모습으로 남는다(Office) }
  FPressedItem := AItem;
  Invalidate;
  try
    { 1) 붙여 둔 메뉴가 최우선이다. }
    if Assigned(AItem.DropdownMenu) then
    begin
      PopupMenuAt(AItem.DropdownMenu, LPt.X, LPt.Y);

      { 판 안의 메뉴에서 골랐으면(또는 닫았으면) 판도 닫는다 }
      if Assigned(FPopupOwner) then
      begin
        FPopupOwner.CloseGroupPopup;
      end;
    end
    else
    { 2) 선택지가 있으면 그것으로 메뉴를 만든다(갤러리와 같은 규칙). }
    if AItem.Choices.Count > 0 then
    begin
      ShowGalleryDropdown(AItem);
    end
    else
    { 3) 둘 다 없으면 앱이 그때그때 띄우도록 이벤트만 낸다. }
    if Assigned(EventRibbon.FOnItemDropdown) then
    begin
      EventRibbon.FOnItemDropdown(EventRibbon, AItem);
    end;
  finally
    { 처리기가 아이템을 지웠으면 ItemRemoved 가 이미 내려 두었다 }
    if FPressedItem = AItem then
    begin
      FPressedItem := nil;
    end;

    Invalidate;
  end;
end;

procedure TRibbon.ShowGroupDropdown(AGroup: TRibbonGroup; AKeyTips: Boolean);
begin
  { 접힌 그룹을 누르면 Office 처럼 <b>그룹 전체가 판으로</b> 뜬다 — 얹은 컨트롤(콤보)과 갤러리까지 그대로.
    판은 리본 한 벌(그룹 하나만 그리는)이고, 그룹과 아이템은 복사하지 않는다: 이벤트와 상태가 원래 것이다. }
  if Assigned(FGroupPopup) or Assigned(FPopupGroup) or not Assigned(AGroup) then
  begin
    Exit;
  end;

  var LPanel := TRibbon.Create(nil);
  var LPopup: TPopupControl := nil;
  var LControls: TArray<TControl> := nil;
  try
    LPanel.FPopupOwner := Self;
    LPanel.FPopupGroup := AGroup;
    LPanel.FGroupHeight := FGroupHeight;
    LPanel.FImages := FImages;
    LPanel.Align := alNone;
    LPanel.Font := Font;
    LPanel.SetBounds(0, 0, MeasureGroup(AGroup, rgsNormal) + Sc(CGROUP_PAD) * 2, Sc(FGroupHeight));

    { 얹은 컨트롤은 판으로 옮겼다가 닫을 때 돌려놓는다 }
    for var I := 0 to AGroup.Items.Count - 1 do
    begin
      var LItem := AGroup.Items[I];
      if (LItem.Kind = rikControl) and Assigned(LItem.Control) then
      begin
        LControls := LControls + [LItem.Control];
        LItem.Control.Parent := LPanel;
      end;
    end;

    if AKeyTips then
    begin
      LPanel.FKeyTipStage := ktsItems;
    end;

    LPopup := TPopupControl.CreatePopup(LPanel);
    FGroupPopup := LPanel;
    FGroupPopupWindow := LPopup;
    FPendingItem := nil;

    var LPt := ClientToScreen(Point(AGroup.FBounds.Left, AGroup.FBounds.Bottom));

    Inc(FPopupDepth);
    try
      LPopup.AnchorHeight := AGroup.FBounds.Height;
      LPopup.Opener := Self;
      LPopup.ShowAt(LPt.X, LPt.Y);
    finally
      Dec(FPopupDepth);
    end;
  finally
    FGroupPopup := nil;
    FGroupPopupWindow := nil;

    for var LControl in LControls do
    begin
      LControl.Visible := False;
      LControl.Parent := Self;
    end;

    { 판이 잡아 둔 아이템 자리를 비운다 — 원래 리본에서 이 그룹은 접혀 있다 }
    if Assigned(LPanel.FPopupGroup) then
    begin
      for var I := 0 to AGroup.Items.Count - 1 do
      begin
        AGroup.Items[I].FBounds := TRect.Empty;
      end;
    end;

    LPanel.FImages := nil;
    LPanel.FPopupGroup := nil;
    LPanel.FPopupOwner := nil;
    LPanel.Parent := nil;
    LPopup.Free;
    LPanel.Free;

    InvalidateLayout;
  end;

  { 판에서 고른 것을 이제 실행한다 }
  var LPending := FPendingItem;
  FPendingItem := nil;

  if Assigned(LPending) then
  begin
    ExecuteItem(LPending);
  end;
end;

procedure TRibbon.DblClick;
begin
  inherited DblClick;

  { Office 관례 — 탭 머리를 두 번 누르면 리본이 접혔다 펴진다. }
  if FHotTab >= 0 then
  begin
    { 주의: 접혀 있었으면 첫 누름이 이미 잠시 펼쳐 놓았다. 지금 상태를 뒤집으면 도로 접힌다. }
    Minimized := not FTabPressMinimized;
  end;
end;

function TRibbon.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);

  if Result then
  begin
    Exit;
  end;

  { 주의: 판이 떠 있어도 휠은 포커스를 쥔 주인에게 온다 — 판으로 넘긴다(탭이 바뀌면 판이 닫힌다). }
  if Assigned(FGalleryPanel) then
  begin
    Exit(FGalleryPanel.DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  { 펼친 갤러리 판은 휠로 한 줄씩 넘긴다 }
  if Assigned(FPopupGallery) then
  begin
    var LTop := FGalleryPanelTop + (if AWheelDelta < 0 then 1 else -1);
    LTop := Max(0, Min(LTop, GalleryPanelRows - CGALLERY_PANEL_ROWS));

    if LTop <> FGalleryPanelTop then
    begin
      FGalleryPanelTop := LTop;
      Invalidate;
    end;

    Exit(True);
  end;

  { 주의: 갤러리 위에서는 휠이 갤러리를 굴린다 — 탭이 바뀌면 보고 있던 목록이 사라진다.
    AMousePos 는 화면 좌표라 클라이언트로 옮겨야 한다. }
  var LPt := ScreenToClient(AMousePos);
  var LOver := ItemAt(LPt.X, LPt.Y);

  if Assigned(LOver) and (LOver.Kind = rikGallery) and LOver.DisplayEnabled then
  begin
    if AWheelDelta < 0 then
    begin
      ScrollGallery(LOver, 1);
    end
    else
    begin
      ScrollGallery(LOver, -1);
    end;

    Exit(True);
  end;

  { 접힌 리본에서는 휠이 탭을 바꾸지 않는다(Office) — 그룹이 보이지 않는데 탭만 바뀌면 알 수 없다 }
  if (FTabs.Count = 0) or (FMinimized and not FTempExpanded) then
  begin
    Exit;
  end;

  { Office 관례 — 리본 위에서 휠을 돌리면 탭이 바뀐다.
    주의: 안 보이는 탭(컨텍스트 꺼짐)은 건너뛴다. }
  var LStep := -1;
  if AWheelDelta < 0 then
  begin
    LStep := 1;
  end;

  var LIdx := FActiveTabIndex;

  for var I := 1 to FTabs.Count do
  begin
    LIdx := LIdx + LStep;

    if (LIdx < 0) or (LIdx > FTabs.Count - 1) then
    begin
      Exit;   { 끝에 닿으면 멈춘다 — 순환하면 어디쯤인지 감을 잃는다 }
    end;

    if FTabs[LIdx].Visible then
    begin
      ActiveTabIndex := LIdx;
      Result := True;
      Exit;
    end;
  end;
end;

procedure TRibbon.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseDown(AButton, AShift, AX, AY);

  if Assigned(FPopupGallery) then
  begin
    if AButton = mbLeft then
    begin
      PickGalleryPanelCell(GalleryPanelCellAt(AX, AY));
    end;

    Exit;
  end;

  { 마우스를 쓰면 키팁은 꺼진다 }
  EndKeyTips;
  FKeyboardActive := False;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LPt := Point(AX, AY);

  { 접기 단추 }
  if FMinButtonRect.Contains(LPt) then
  begin
    Minimized := not Minimized;
    Exit;
  end;

  { QAT 사용자 지정 }
  if not FQatCustomRect.IsEmpty and FQatCustomRect.Contains(LPt) then
  begin
    ShowQuickAccessMenu;
    Exit;
  end;

  { 애플리케이션 단추 — 백스테이지가 붙어 있으면 그것을 펼친다. }
  if FShowApplicationButton and FAppRect.Contains(LPt) then
  begin
    ApplicationButtonClick;
    Exit;
  end;

  { 탭 머리 }
  var LTabIdx := TabAt(AX, AY);
  if LTabIdx >= 0 then
  begin
    { 두 번 누르기의 두 번째 누름 — 접고 펴는 일은 DblClick 이 한다 }
    if ssDouble in AShift then
    begin
      Exit;
    end;

    FTabPressMinimized := FMinimized or FTempExpanded;

    { 주의: 접힌 상태에서 탭을 누르면 '잠시만' 펼친다 — Office 의 관례다.
      명령을 하나 고르거나 리본 밖을 누르면 도로 접힌다. 영구히 펼치면
      접기 상태가 사실상 한 번만 동작한다. }
    if FTempExpanded and (LTabIdx = FActiveTabIndex) then
    begin
      { 잠시 펼친 상태에서 같은 탭을 다시 누르면 도로 접는다. }
      CollapseTemporary;
      Exit;
    end;

    ActiveTabIndex := LTabIdx;
    BeginTempExpand;
    Exit;
  end;

  { 그룹 런처 · 접힌 그룹 }
  for var LGrp in ShownGroups do
  begin
    if not GroupLauncher(LGrp).IsEmpty and GroupLauncher(LGrp).Contains(LPt) then
    begin
      LauncherClick(LGrp);
      Exit;
    end;

    if (GroupState(LGrp) = rgsCollapsed) and GroupBounds(LGrp).Contains(LPt) then
    begin
      ShowGroupDropdown(LGrp);
      Exit;
    end;
  end;

  var LHit := ItemAt(AX, AY);

  { 갤러리 — 오른쪽 띠는 ▲(위로)/▼(아래로)/⌄(펼침), 그 밖은 칸 선택. }
  if Assigned(LHit) and (LHit.Kind = rikGallery) and LHit.DisplayEnabled then
  begin
    var LBtn := GalleryButtonAt(LHit, AX, AY);

    case LBtn of
      0:
        begin
          ScrollGallery(LHit, -1);
        end;

      1:
        begin
          ScrollGallery(LHit, 1);
        end;

      2:
        begin
          ShowGalleryDropdown(LHit);
        end;
    else
      var LCell := GalleryCellAt(LHit, AX);

      if LCell >= 0 then
      begin
        LHit.ChoiceIndex := LCell;
        ExecuteItem(LHit);
      end;
    end;

    Exit;
  end;

  { 주의: 드롭다운은 누르는 즉시 펼친다 — 단추처럼 눌렀다 떼기를 기다리지 않는다.
    split 은 화살표 쪽을 눌렀을 때만 펼치고, 본문 쪽은 주 명령을 실행한다. }
  if Assigned(LHit) and LHit.DisplayEnabled then
  begin
    if LHit.Kind = rikDropdown then
    begin
      ShowItemDropdown(LHit);
      Exit;
    end;

    if LHit.Kind = rikSplit then
    begin
      var LArrow := SplitArrowRect(LHit);

      if not LArrow.IsEmpty and LArrow.Contains(LPt) then
      begin
        ShowItemDropdown(LHit);
        Exit;
      end;
    end;
  end;

  FPressedItem := LHit;
  if Assigned(FPressedItem) then
  begin
    Invalidate;
  end;
end;

procedure TRibbon.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseUp(AButton, AShift, AX, AY);

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LItem := FPressedItem;
  FPressedItem := nil;

  if Assigned(LItem) and (ItemAt(AX, AY) = LItem) then
  begin
    ExecuteItem(LItem);
  end
  else
  begin
    Invalidate;
  end;
end;

procedure TRibbon.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FPopupGallery) then
  begin
    inherited MouseMove(AShift, AX, AY);

    var LCell := GalleryPanelCellAt(AX, AY);
    if (LCell >= 0) and (LCell <> FGalleryHot) then
    begin
      FGalleryHot := LCell;
      Invalidate;
    end;

    Exit;
  end;

  inherited MouseMove(AShift, AX, AY);

  { 주의: 갤러리 ▲▼ 처럼 '아이템 안의 조각'을 강조하려면 아이템만으로는 모자라다.
    자리가 바뀌면 같은 아이템 위여도 다시 그려야 한다. }
  var LOverGallery := Assigned(FHotItem) and (FHotItem.Kind = rikGallery);

  FMouseX := AX;
  FMouseY := AY;

  var LItem := ItemAt(AX, AY);
  var LTab := TabAt(AX, AY);
  var LGroup: TRibbonGroup := nil;

  for var LShown in ShownGroups do
  begin
    if GroupBounds(LShown).Contains(Point(AX, AY)) then
    begin
      LGroup := LShown;
      Break;
    end;
  end;

  var LLauncher: TRibbonGroup := nil;

  if Assigned(LGroup) and GroupLauncher(LGroup).Contains(Point(AX, AY)) then
  begin
    LLauncher := LGroup;
  end;

  if (LItem = FHotItem) and (LTab = FHotTab) and (LGroup = FHotGroup) and (LLauncher = FHotLauncher) then
  begin
    { 갤러리 위에서는 같은 아이템이어도 어느 단추 위인지가 달라질 수 있다. }
    if LOverGallery or (Assigned(LItem) and (LItem.Kind = rikGallery)) then
    begin
      Invalidate;
    end;

    Exit;
  end;

  FHotItem := LItem;
  FHotTab := LTab;
  FHotGroup := LGroup;
  FHotLauncher := LLauncher;

  { 주의: 큰 툴팁 — 제목·단축키·설명을 HTML 힌트로 넘긴다(THintWindow 가 렌더). }
  var LNewHint := BuildItemHint(LItem);

  if LNewHint <> Hint then
  begin
    { 힌트 문자열이 바뀌면 떠 있던 힌트를 거두어야 새 내용으로 다시 뜬다. }
    Application.CancelHint;
    Hint := LNewHint;
  end;

  Invalidate;
end;

procedure TRibbon.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if (FHotItem = nil) and (FHotTab < 0) and (FHotGroup = nil) then
  begin
    Exit;
  end;

  FHotItem := nil;
  FHotTab := -1;
  FHotGroup := nil;
  FHotLauncher := nil;
  Invalidate;
end;

function TRibbon.FindInQuickAccess(AItem: TRibbonItem): TRibbonItem;
begin
  Result := nil;

  if not Assigned(AItem) then
  begin
    Exit;
  end;

  for var I := 0 to FQuickAccess.Count - 1 do
  begin
    var LQ := FQuickAccess[I];

    { 명령 이름이 있으면 그것이 동일성의 기준, 없으면 캡션으로 본다. }
    if AItem.CommandName <> '' then
    begin
      if SameText(LQ.CommandName, AItem.CommandName) then
      begin
        Exit(LQ);
      end;
    end
    else
    if (AItem.Caption <> '') and SameText(LQ.Caption, AItem.Caption) then
    begin
      Exit(LQ);
    end;
  end;
end;

function TRibbon.AddToQuickAccess(AItem: TRibbonItem): TRibbonItem;
begin
  Result := FindInQuickAccess(AItem);

  if Assigned(Result) or not Assigned(AItem) then
  begin
    Exit;
  end;

  Result := FQuickAccess.Add;
  Result.Assign(AItem);
  { Assign 은 액션을 옮기지 않는다 — 두면 눌러도 아무 일이 없고 켜짐·꺼짐도 따르지 않는다 }
  Result.Action := AItem.Action;

  { QAT 는 작은 단추 한 줄이다 — 크기·키팁은 원본을 따르지 않는다. }
  Result.Size := risSmall;
  Result.KeyTip := '';

  InvalidateLayout;
  Invalidate;
end;

procedure TRibbon.RemoveFromQuickAccess(AItem: TRibbonItem);
begin
  if not Assigned(AItem) or (AItem.Collection <> FQuickAccess) then
  begin
    Exit;
  end;

  AItem.Free;

  InvalidateLayout;
  Invalidate;
end;

{ --- IAccessibleControl ---------------------------------------------------------

  Id 대역을 겹치지 않게 나눈다. 대역이 곧 요소의 종류다.
    QAT 아이템 : CUIA_QAT   + 순번
    탭         : CUIA_TAB   + 탭 인덱스
    런처       : CUIA_LAUNCHER + 그룹 인덱스 (그룹 범위 안이지만 그룹 수보다 커서 그룹으로 읽히지 않는다)
    그룹       : CUIA_GROUP + 그룹 인덱스
    아이템     : CUIA_ITEM  + 그룹 인덱스 * CUIA_ITEM_SPAN + 아이템 인덱스
  주의: 탭·QAT 만 ParentId=-1(루트)이고, 그룹은 활성 탭의 자식, 아이템은 그룹의 자식이다.
  화면에 없는 것(다른 탭의 그룹·접혀서 자리를 못 받은 아이템)은 트리에도 내지 않는다. }

function TRibbon.UIAScreenRect(const ARect: TRect): TRect;
begin
  var LTopLeft := ClientToScreen(ARect.TopLeft);
  var LBotRight := ClientToScreen(ARect.BottomRight);
  Result := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
end;

function TRibbon.UIAItemById(AId: Integer): TRibbonItem;
begin
  Result := nil;

  if (AId >= CUIA_QAT) and (AId < CUIA_TAB) then
  begin
    var LIdx := AId - CUIA_QAT;

    if (LIdx >= 0) and (LIdx < FQuickAccess.Count) then
    begin
      Result := FQuickAccess[LIdx];
    end;

    Exit;
  end;

  if AId < CUIA_ITEM then
  begin
    Exit;
  end;

  var LTab := GetActiveTab;

  if not Assigned(LTab) then
  begin
    Exit;
  end;

  var LRel := AId - CUIA_ITEM;
  var LG := LRel div CUIA_ITEM_SPAN;
  var LI := LRel mod CUIA_ITEM_SPAN;

  if (LG < 0) or (LG >= LTab.Groups.Count) then
  begin
    Exit;
  end;

  var LGrp := LTab.Groups[LG];

  if (LI >= 0) and (LI < LGrp.Items.Count) then
  begin
    Result := LGrp.Items[LI];
  end;
end;

function TRibbon.UIAGroupById(AId: Integer): TRibbonGroup;
begin
  Result := nil;

  if (AId < CUIA_GROUP) or (AId >= CUIA_ITEM) then
  begin
    Exit;
  end;

  var LTab := GetActiveTab;

  if not Assigned(LTab) then
  begin
    Exit;
  end;

  var LIdx := AId - CUIA_GROUP;

  if (LIdx >= 0) and (LIdx < LTab.Groups.Count) then
  begin
    Result := LTab.Groups[LIdx];
  end;
end;

function TRibbon.UIARole: TUIARole;
begin
  { 리본 자체는 명령 표면 — 툴바로 보고한다(Office 도 UIA 에서 ToolBar 로 나온다). }
  Result := urToolBar;
end;

function TRibbon.UIAName: string;
begin
  { 주의: Hint 를 쓰지 않는다 — 마우스가 올라간 단추의 큰 툴팁(HTML)으로 갈아 끼우는 값이라
    (HotTrack) 리본의 이름이 '<b>복사</b>…' 로 읽힌다. }
  Result := Name;
end;

function TRibbon.UIAValue: string;
begin
  { 리본은 단일 값을 갖지 않는다 — 지금 탭 이름을 값처럼 알려 준다. }
  var LTab := GetActiveTab;

  if Assigned(LTab) then
  begin
    Result := LTab.Caption;
  end
  else
  begin
    Result := '';
  end;
end;

function TRibbon.UIASelectionKey: NativeInt;
begin
  Result := FActiveTabIndex;
end;

function TRibbon.UIAPatterns: TUIAPatterns;
begin
  { 루트는 컨테이너 — 탭 하나를 고르는 Selection 만 광고한다. }
  Result := [upSelection];
end;

function TRibbon.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TRibbon.UIAInvoke;
begin
  { 루트는 Invoke 대상이 아니다. }
end;

function TRibbon.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TRibbon.UIAToggle;
begin
  { 루트는 토글 대상이 아니다. }
end;

function TRibbon.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TRibbon.UIASetValue(const AValue: string);
begin
  { 값 쓰기 미지원. }
end;

function TRibbon.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TRibbon.UIASelectSelf;
begin
  { 리본 자체는 선택 항목이 아니다. }
end;

function TRibbon.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TRibbon.UIARangeSetValue(const AValue: Double);
begin
  { RangeValue 미지원. }
end;

function TRibbon.UIAExpanded: Boolean;
begin
  { 접힌 리본 = 축소 상태. }
  Result := not FMinimized;
end;

procedure TRibbon.UIAExpandSelf(const AExpand: Boolean);
begin
  Minimized := not AExpand;
end;

function TRibbon.UIACanSelectMultiple: Boolean;
begin
  { 탭은 하나만 고를 수 있다. }
  Result := False;
end;

function TRibbon.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  { 프로바이더가 메인 스레드에서 부른다 — 값 복사 스냅샷을 돌려준다. }
  Result := nil;

  LList := TList<TUIAElement>.Create;
  try
    { --- 빠른 실행 도구 모음(루트) --- }
    if QuickAccessRowShown then
    begin
      for var I := 0 to FQuickAccess.Count - 1 do
      begin
        var LQ := FQuickAccess[I];

        if not LQ.Visible or LQ.FBounds.IsEmpty or (LQ.Kind = rikSeparator) then
        begin
          Continue;
        end;

        var LE := Default(TUIAElement);
        LE.Id := CUIA_QAT + I;
        LE.Role := urButton;
        LE.Name := UIACaptionName(LQ.DisplayCaption);

        if LE.Name = '' then
        begin
          LE.Name := LQ.Hint;
        end;

        LE.HelpText := UIAItemHelp(LQ);
        LE.Bounds := UIAScreenRect(LQ.FBounds);
        LE.Patterns := [upInvoke];
        LE.Row := -1;
        LE.Col := -1;
        LE.Level := 0;
        LE.ParentId := -1;
        LE.Enabled := LQ.DisplayEnabled;
        LList.Add(LE);
      end;
    end;

    { --- 애플리케이션 단추(루트) --- }
    if FShowApplicationButton and not FAppRect.IsEmpty then
    begin
      var LE := Default(TUIAElement);
      LE.Id := CUIA_APP;
      LE.Role := urButton;
      LE.Name := UIACaptionName(DisplayApplicationCaption);
      LE.Bounds := UIAScreenRect(FAppRect);
      LE.Patterns := [upInvoke];
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := 0;
      LE.ParentId := -1;
      LE.Enabled := Enabled;
      LList.Add(LE);
    end;

    { --- 접기 단추(루트) --- }
    if not FMinButtonRect.IsEmpty then
    begin
      var LE := Default(TUIAElement);
      LE.Id := CUIA_MINIMIZE;
      LE.Role := urButton;
      LE.Name := UIACaptionName(SLang('ribbon.menu.minimize'));
      LE.Bounds := UIAScreenRect(FMinButtonRect);
      LE.Patterns := [upInvoke];
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := 0;
      LE.ParentId := -1;
      LE.Enabled := Enabled;
      LList.Add(LE);
    end;

    { --- 탭 머리(루트) --- }
    for var T := 0 to FTabs.Count - 1 do
    begin
      var LTab := FTabs[T];

      if not LTab.Visible or LTab.FTabRect.IsEmpty then
      begin
        Continue;
      end;

      var LE := Default(TUIAElement);
      LE.Id := CUIA_TAB + T;
      LE.Role := urTabItem;
      LE.Name := UIACaptionName(LTab.Caption);
      LE.Bounds := UIAScreenRect(LTab.FTabRect);
      LE.Patterns := [upSelectionItem];
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := 0;
      LE.ParentId := -1;
      LE.Enabled := Enabled;
      LE.Selected := T = FActiveTabIndex;
      LList.Add(LE);
    end;

    { --- 지금 보이는 탭의 그룹·아이템 --- }
    var LActive := GetActiveTab;

    if Assigned(LActive) and not FMinimized then
    begin
      for var G := 0 to LActive.Groups.Count - 1 do
      begin
        var LGrp := LActive.Groups[G];

        if not LGrp.Visible or LGrp.FBounds.IsEmpty then
        begin
          Continue;
        end;

        var LGe := Default(TUIAElement);
        LGe.Id := CUIA_GROUP + G;
        LGe.Role := urGroup;
        LGe.Name := UIACaptionName(LGrp.Caption);
        LGe.Bounds := UIAScreenRect(LGrp.FBounds);
        LGe.Row := -1;
        LGe.Col := -1;
        LGe.Level := 1;
        LGe.ParentId := CUIA_TAB + FActiveTabIndex;
        LGe.Enabled := Enabled;

        { 접힌 그룹은 그 자체가 펼침 단추다 — 아이템을 따로 내지 않는다. }
        if LGrp.State = rgsCollapsed then
        begin
          LGe.Patterns := [upInvoke, upExpandCollapse];
          LGe.Expandable := True;
          LGe.Expanded := False;
          LList.Add(LGe);
          Continue;
        end;

        LGe.Patterns := [];
        LList.Add(LGe);

        for var I := 0 to LGrp.Items.Count - 1 do
        begin
          var LItem := LGrp.Items[I];

          if not LItem.Visible or LItem.FBounds.IsEmpty or
             (LItem.Kind = rikSeparator) then
          begin
            Continue;
          end;

          { 얹은 컨트롤은 그 컨트롤이 자기 프로바이더로 따로 나온다 — 여기서 빼지 않으면
            같은 것이 두 번 보인다. }
          if LItem.Kind = rikControl then
          begin
            Continue;
          end;

          var LE := Default(TUIAElement);
          LE.Id := CUIA_ITEM + G * CUIA_ITEM_SPAN + I;
          LE.Name := UIACaptionName(LItem.DisplayCaption);

          if LE.Name = '' then
          begin
            LE.Name := LItem.Hint;
          end;

          LE.HelpText := UIAItemHelp(LItem);
          LE.Bounds := UIAScreenRect(LItem.FBounds);
          LE.Row := -1;
          LE.Col := -1;
          LE.Level := 2;
          LE.ParentId := CUIA_GROUP + G;
          LE.Enabled := LItem.DisplayEnabled;

          case LItem.Kind of
            rikToggle:
              begin
                LE.Role := urCheckBox;
                LE.Patterns := [upInvoke, upToggle];
                LE.Checked := LItem.DisplayChecked;
              end;

            rikDropdown, rikSplit:
              begin
                LE.Role := urButton;
                LE.Patterns := [upInvoke, upExpandCollapse];
                LE.Expandable := True;
                LE.Expanded := False;
              end;

            rikGallery:
              begin
                { 갤러리는 목록이다 — 고른 선택지를 값으로 알려 준다. }
                LE.Role := urComboBox;
                LE.Patterns := [upValue, upExpandCollapse];
                LE.Expandable := True;
                LE.Expanded := False;

                if (LItem.ChoiceIndex >= 0) and
                   (LItem.ChoiceIndex < LItem.Choices.Count) then
                begin
                  LE.Value := LItem.Choices[LItem.ChoiceIndex];
                end;
              end;
          else
            LE.Role := urButton;
            LE.Patterns := [upInvoke];
          end;

          LList.Add(LE);
        end;

        { 대화상자 런처 — 그룹 아래의 단추. 이름은 그룹 이름이다(여는 것이 그 그룹의 대화상자다). }
        if LGrp.ShowLauncher and not LGrp.FLauncherRect.IsEmpty then
        begin
          var LLauncher := Default(TUIAElement);
          LLauncher.Id := CUIA_LAUNCHER + G;
          LLauncher.Role := urButton;
          LLauncher.Name := UIACaptionName(LGrp.Caption);
          LLauncher.Bounds := UIAScreenRect(LGrp.FLauncherRect);
          LLauncher.Patterns := [upInvoke];
          LLauncher.Row := -1;
          LLauncher.Col := -1;
          LLauncher.Level := 2;
          LLauncher.ParentId := CUIA_GROUP + G;
          LLauncher.Enabled := Enabled;
          LList.Add(LLauncher);
        end;
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TRibbon.UIAElementInvoke(const AId: Integer);
begin
  if AId = CUIA_APP then
  begin
    ApplicationButtonClick;
    Exit;
  end;

  if AId = CUIA_MINIMIZE then
  begin
    Minimized := not Minimized;
    Exit;
  end;

  if (AId >= CUIA_LAUNCHER) and (AId < CUIA_ITEM) then
  begin
    var LTab := GetActiveTab;
    var LGroupIndex := AId - CUIA_LAUNCHER;

    if Assigned(LTab) and (LGroupIndex < LTab.Groups.Count) then
    begin
      LauncherClick(LTab.Groups[LGroupIndex]);
    end;

    Exit;
  end;

  var LGrp := UIAGroupById(AId);

  if Assigned(LGrp) then
  begin
    ShowGroupDropdown(LGrp);
    Exit;
  end;

  ExecuteItem(UIAItemById(AId));
end;

procedure TRibbon.UIAElementSelect(const AId: Integer);
begin
  if (AId >= CUIA_TAB) and (AId < CUIA_GROUP) then
  begin
    var LIdx := AId - CUIA_TAB;

    if (LIdx >= 0) and (LIdx < FTabs.Count) and FTabs[LIdx].Visible then
    begin
      ActiveTabIndex := LIdx;
      BeginTempExpand;
    end;
  end;
end;

procedure TRibbon.UIAElementToggle(const AId: Integer);
begin
  var LItem := UIAItemById(AId);

  if Assigned(LItem) and (LItem.Kind = rikToggle) then
  begin
    { 실제 클릭과 같은 경로로 — 명령이 붙어 있으면 명령이 상태를 갖는다. }
    ExecuteItem(LItem);
  end;
end;

procedure TRibbon.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  if not AExpand then
  begin
    { 팝업은 자체 모달 루프로 닫히므로 프로그램적 축소는 no-op 다. }
    Exit;
  end;

  var LGrp := UIAGroupById(AId);

  if Assigned(LGrp) then
  begin
    ShowGroupDropdown(LGrp);
    Exit;
  end;

  var LItem := UIAItemById(AId);

  if not Assigned(LItem) or not LItem.DisplayEnabled then
  begin
    Exit;
  end;

  if LItem.Kind = rikGallery then
  begin
    ShowGalleryDropdown(LItem);
    Exit;
  end;

  if LItem.Kind in [rikDropdown, rikSplit] then
  begin
    ExecuteItem(LItem);
  end;
end;

procedure TRibbon.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  inherited DoContextPopup(AMousePos, AHandled);

  if AHandled or Assigned(PopupMenu) then
  begin
    Exit;
  end;

  if Assigned(FPopupGroup) or Assigned(FPopupGallery) then
  begin
    AHandled := True;
    Exit;
  end;

  { 주의: 리본 우클릭 — Office 처럼 QAT 넣기/빼기와 리본 접기를 낸다. }
  var LItem := ItemAt(AMousePos.X, AMousePos.Y);

  var LMenu := TPopupMenu.Create(Self);
  try
    if Assigned(LItem) and (LItem.Kind <> rikSeparator) and (LItem.Kind <> rikControl) then
    begin
      { 주의: 클로저가 캡처할 참조는 var 블록 지역 변수로. }
      var LCaptured: TRibbonItem := LItem;

      if LItem.Collection = FQuickAccess then
      begin
        LMenu.AddItem(SLang('ribbon.menu.qat.remove'),
          procedure(Sender: TObject)
          begin
            RemoveFromQuickAccess(LCaptured);
          end);
      end
      else
      begin
        var LExisting := FindInQuickAccess(LItem);
        var LMi := LMenu.AddItem(SLang('ribbon.menu.qat.add'),
          procedure(Sender: TObject)
          begin
            AddToQuickAccess(LCaptured);
          end);

        if Assigned(LMi) and Assigned(LExisting) then
        begin
          LMi.Enabled := False;
        end;
      end;

      LMenu.AddSeparator;
    end;

    var LMinMi := LMenu.AddItem(SLang('ribbon.menu.minimize'),
      procedure(Sender: TObject)
      begin
        Minimized := not Minimized;
      end,
      'Ctrl+F1');

    if Assigned(LMinMi) then
    begin
      LMinMi.Checked := FMinimized;
    end;

    var LPt := ClientToScreen(AMousePos);
    PopupMenuAt(LMenu, LPt.X, LPt.Y);
  finally
    LMenu.Free;
  end;

  AHandled := True;
end;

procedure TRibbon.BeginKeyTips;
begin
  FKeyTipTyped := '';

  if FKeyTipStage = ktsTabs then
  begin
    Exit;
  end;

  FKeyTipStage := ktsTabs;
  FKeyTipTab := -1;
  Invalidate;
end;

procedure TRibbon.EndKeyTips;
begin
  FKeyTipTyped := '';

  if FKeyTipStage = ktsNone then
  begin
    Exit;
  end;

  FKeyTipStage := ktsNone;
  FKeyTipTab := -1;
  Invalidate;
end;

function TRibbon.ProcessKeyTip(AChar: Char): Boolean;
begin
  Result := False;

  if FKeyTipStage = ktsNone then
  begin
    Exit;
  end;

  { 이 단계에서 부를 수 있는 것들 — 키팁은 여러 글자일 수 있다(Office 의 'ZC', 'JT', 'FS').
    대상: TRibbonTab · TRibbonGroup(접힌 그룹) · TRibbonItem · Self(애플리케이션 단추). }
  var LTexts: TArray<string> := nil;
  var LObjects: TArray<TObject> := nil;

  if FKeyTipStage = ktsTabs then
  begin
    { 주의: QAT 는 숫자로 부른다(Alt→1,2,3…) — Office 와 같다. 탭 글자와 겹치지 않는다. }
    if FShowQuickAccess then
    begin
      var LShown := 0;

      for var I := 0 to FQuickAccess.Count - 1 do
      begin
        if FQuickAccess[I].Visible and (LShown < 9) then
        begin
          Inc(LShown);
          LTexts := LTexts + [IntToStr(LShown)];
          LObjects := LObjects + [TObject(FQuickAccess[I])];
        end;
      end;
    end;

    if FShowApplicationButton then
    begin
      LTexts := LTexts + [FApplicationKeyTip];
      LObjects := LObjects + [TObject(Self)];
    end;

    for var I := 0 to FTabs.Count - 1 do
    begin
      if FTabs[I].Visible then
      begin
        LTexts := LTexts + [FTabs[I].KeyTip];
        LObjects := LObjects + [TObject(FTabs[I])];
      end;
    end;
  end
  else
  begin
    for var LGrp in ShownGroups do
    begin
      if not LGrp.Visible then
      begin
        Continue;
      end;

      { 접힌 그룹은 그룹 자체가 하나의 단추다 — 그룹 키팁으로 펼친다. }
      if GroupState(LGrp) = rgsCollapsed then
      begin
        LTexts := LTexts + [LGrp.KeyTip];
        LObjects := LObjects + [TObject(LGrp)];
        Continue;
      end;

      { 런처는 그룹의 아이템(TRibbonItems)으로 가리킨다 — 그룹 자체는 접힌 그룹의 몫이다 }
      if not GroupLauncher(LGrp).IsEmpty then
      begin
        LTexts := LTexts + [LGrp.LauncherKeyTip];
        LObjects := LObjects + [TObject(LGrp.Items)];
      end;

      for var I := 0 to LGrp.Items.Count - 1 do
      begin
        var LItem := LGrp.Items[I];

        if LItem.Visible and LItem.DisplayEnabled and not LItem.FBounds.IsEmpty then
        begin
          LTexts := LTexts + [LItem.KeyTip];
          LObjects := LObjects + [TObject(LItem)];
        end;
      end;
    end;
  end;

  var LTyped := FKeyTipTyped + UpCase(AChar);
  var LHit: TObject := nil;
  var LPartial := False;

  for var I := 0 to High(LTexts) do
  begin
    var LText := UpperCase(LTexts[I]);

    if LText = '' then
    begin
      Continue;
    end;

    if LText = LTyped then
    begin
      LHit := LObjects[I];
      Break;
    end;

    if LText.StartsWith(LTyped) then
    begin
      LPartial := True;
    end;
  end;

  if not Assigned(LHit) then
  begin
    { 더 칠 글자가 남은 키팁이 있으면 기다린다 — 그 글자로 시작하는 배지만 남는다 }
    if LPartial then
    begin
      FKeyTipTyped := LTyped;
      Invalidate;
      Result := True;
    end;

    Exit;
  end;

  Result := True;
  FKeyTipTyped := '';

  if LHit = Self then
  begin
    EndKeyTips;
    ApplicationButtonClick;
  end
  else
  if LHit is TRibbonTab then
  begin
    ActiveTabIndex := TRibbonTab(LHit).Index;
    BeginTempExpand;
    FKeyTipTab := FActiveTabIndex;
    FKeyTipStage := ktsItems;
    Invalidate;
  end
  else
  if LHit is TRibbonGroup then
  begin
    EndKeyTips;
    { 판이 뜨면 그 안의 키팁이 이어진다(Office) }
    ShowGroupDropdown(TRibbonGroup(LHit), True);
  end
  else
  if LHit is TRibbonItems then
  begin
    EndKeyTips;

    for var LGrp in ShownGroups do
    begin
      if LGrp.Items = LHit then
      begin
        LauncherClick(LGrp);
        Break;
      end;
    end;
  end
  else
  begin
    var LItem := TRibbonItem(LHit);
    EndKeyTips;

    if LItem.Kind = rikGallery then
    begin
      ShowGalleryDropdown(LItem);
    end
    else
    if LItem.Kind = rikControl then
    begin
      { 얹은 컨트롤(콤보)은 키팁으로 포커스를 받는다 }
      if (LItem.Control is TWinControl) and TWinControl(LItem.Control).CanFocus then
      begin
        TWinControl(LItem.Control).SetFocus;
      end;
    end
    else
    if LItem.Kind = rikDropdown then
    begin
      ShowItemDropdown(LItem);
    end
    else
    begin
      ExecuteItem(LItem);
    end;
  end;
end;

procedure TRibbon.CMDialogChar(var AMsg: TCMDialogChar);
begin
  { 주의: 키팁 — Alt+글자. VCL 이 Alt 조합을 CM_DIALOGCHAR 로 뿌려 주므로 후킹이 필요 없다.
    Alt 를 누른 채 글자를 치면 단계와 무관하게 바로 먹는다(Office 도 Alt+H+B 로 이어친다).
    호스트가 단계를 몰아 주면(ProcessKeyTip) 두 번째 글자는 Alt 없이도 받는다. }
  var LCh := UpCase(Char(AMsg.CharCode));

  { 아직 단계를 시작하지 않았으면 1단계부터 — 탭을 먼저 맞춰 본다. }
  if FKeyTipStage = ktsNone then
  begin
    FKeyTipStage := ktsTabs;
  end;

  if ProcessKeyTip(LCh) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  { 1단계에서 못 맞췄으면 지금 탭의 아이템으로 한 번 더 시도한다 —
    Alt 를 누른 채로는 탭을 거치지 않고 바로 아이템을 부를 수 있어야 한다. }
  if FKeyTipStage = ktsTabs then
  begin
    FKeyTipStage := ktsItems;
    try
      if ProcessKeyTip(LCh) then
      begin
        AMsg.Result := 1;
        Exit;
      end;
    finally
      { 못 맞췄으면 단계를 되돌린다 — 배지가 엉뚱하게 남지 않도록. }
      if FKeyTipStage = ktsItems then
      begin
        FKeyTipStage := ktsNone;
      end;
    end;
  end;

  inherited;
end;

function TRibbon.KeyTipShown(const AText: string; AStage: TRibbonKeyTipStage): Boolean;
begin
  Result := False;

  if AText = '' then
  begin
    Exit;
  end;

  { 주의: 단계가 돌고 있으면 그 단계의 배지만 낸다 — Office 는 Alt 직후 탭 글자만,
    탭을 고른 뒤에 아이템 글자를 보여 준다.
    단계를 몰아 주는 호스트가 없으면(ktsNone) Alt 눌림으로 판단한다.
    ShowAccelerators 는 WM_UPDATEUISTATE 를 TCustomForm 이 받아 갱신하는 전역 상태다. }
  if FKeyTipStage <> ktsNone then
  begin
    if FKeyTipStage <> AStage then
    begin
      Exit;
    end;
  end
  else
  if not ShowAccelerators then
  begin
    Exit;
  end;

  { 여러 글자 키팁을 치는 중이면 그 글자로 시작하는 것만 남긴다 }
  if (FKeyTipTyped <> '') and not UpperCase(AText).StartsWith(FKeyTipTyped) then
  begin
    Exit;
  end;

  Result := True;
end;

procedure TRibbon.PaintKeyTip(const ARect: TRect; const AText: string;
  AStage: TRibbonKeyTipStage);
begin
  if not KeyTipShown(AText, AStage) then
  begin
    Exit;
  end;

  DrawKeyTipBox(D2D, ARect, AText, False);
end;

procedure TRibbon.AddTabKeyTip(const ARect: TRect; const AText: string);
begin
  if KeyTipShown(AText, ktsTabs) then
  begin
    FTabKeyTipRects := FTabKeyTipRects + [ARect];
    FTabKeyTipTexts := FTabKeyTipTexts + [AText];
  end;
end;

procedure TRibbon.PaintTabKeyTips;
begin
  { 탭은 글자뿐이라 배지를 안에 얹으면 이름이 가려진다. Word 처럼 탭 아래 변에 걸쳐 놓는다 —
    아래 절반이 판 위로 나가므로 판을 다 그린 뒤에 그린다. }
  { 그리는 중에는 폼의 오버레이 목록을 바꿀 수 없다 — 층을 얹고 걷는 일은 그린 뒤로 미룬다. }
  var LWanted := FMinimized and (Length(FTabKeyTipRects) > 0);

  if LWanted <> FKeyTipLayerWanted then
  begin
    FKeyTipLayerWanted := LWanted;
    TAsync.PostAlive(FAlive,
      procedure
      begin
        SyncKeyTipLayer;
      end);
  end;

  if Assigned(FKeyTipLayer) then
  begin
    TRibbonKeyTipLayer(FKeyTipLayer).FRects := FTabKeyTipRects;
    TRibbonKeyTipLayer(FKeyTipLayer).FTexts := FTabKeyTipTexts;
  end
  else
  if not LWanted then
  begin
    for var I := 0 to High(FTabKeyTipRects) do
    begin
      DrawKeyTipBox(D2D, FTabKeyTipRects[I], FTabKeyTipTexts[I], True);
    end;
  end;

  FTabKeyTipRects := nil;
  FTabKeyTipTexts := nil;
  D2D.SetFont(Font.Name, Font.Size);
end;

procedure TRibbon.SyncKeyTipLayer;
begin
  if not FKeyTipLayerWanted then
  begin
    FreeAndNil(FKeyTipLayer);
    Exit;
  end;

  var LForm := Vcl.WinForms.GetParentForm(Self);

  if (LForm = nil) or not LForm.HandleAllocated then
  begin
    Exit;
  end;

  if FKeyTipLayer = nil then
  begin
    var LLayer := TRibbonKeyTipLayer.Create(nil);
    LLayer.FRibbon := Self;
    FKeyTipLayer := LLayer;
    LForm.AddOverlay(LLayer, False);
  end;

  var LCorner := LForm.ScreenToClient(ClientToScreen(Point(0, 0)));
  FKeyTipLayer.SetBounds(LCorner.X, LCorner.Y, Width, Height + Sc(CTAB_H));
  Invalidate;
end;

procedure TRibbonKeyTipLayer.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  for var I := 0 to High(FRects) do
  begin
    FRibbon.DrawKeyTipBox(ACanvas, FRects[I], FTexts[I], True);
  end;
end;

procedure TRibbon.DrawKeyTipBox(ACanvas: TD2DCanvas; const ARect: TRect; const AText: string; AOnBottomEdge: Boolean);
begin
  ACanvas.SetFont(Font.Name, Font.Size - 1, True);
  var LTs := ACanvas.MeasureText(AText);
  var LPad := Sc(CKEYTIP_PAD);

  var LW := Round(LTs.cx) + LPad * 2;
  var LH := Round(LTs.cy) + LPad;

  { 주의: 배지는 대상 사각형 '안' 아래쪽에 얹는다. 아래 변에 가운데를 맞추면
    (ARect.Bottom - LH div 2) 절반이 밖으로 나가 잘려 보인다. 탭 줄만 예외다(PaintTabKeyTips). }
  var LX := ARect.Left + (ARect.Width - LW) div 2;
  var LY := ARect.Bottom - LH - Sc(1);

  if AOnBottomEdge then
  begin
    LY := ARect.Bottom - LH div 2;
  end;

  if LY < ARect.Top then
  begin
    LY := ARect.Top;
  end;

  var LR := Rect(LX, LY, LX + LW, LY + LH);

  ACanvas.FillRoundRect(LR, Sc(2), ColorOf(rcKeyTip));
  ACanvas.DrawRoundRectOutline(LR, Sc(2), ColorOf(rcKeyTipBorder));
  ACanvas.DrawText(AText, LR.Left + LPad, LR.Top + LPad div 2, ColorOf(rcKeyTipText));
end;

procedure TRibbon.PaintQuickAccess;
begin
  if FQatRect.IsEmpty then
  begin
    Exit;
  end;

  D2D.FillRect(FQatRect, ColorOf(rcBackground));

  for var I := 0 to FQuickAccess.Count - 1 do
  begin
    var LItem := FQuickAccess[I];

    if LItem.FBounds.IsEmpty then
    begin
      Continue;
    end;

    var LEnabled := LItem.DisplayEnabled;
    var LFg := ColorOf(rcItemText);

    if not LEnabled then
    begin
      LFg := ColorOf(rcItemDisabledText);
    end;

    if (FHotItem = LItem) and LEnabled then
    begin
      D2D.FillRoundRect(LItem.FBounds, Sc(3), ColorOf(rcItemHover));
    end;

    var LIcon := ItemIcon(FImages, LItem.ImageIndex, LItem.DisplayIcon);
    if Assigned(LIcon) then
    begin
      var LSz := Sc(CSMALL_ICON);
      LIcon.DrawState(D2D,
        LItem.FBounds.Left + (LItem.FBounds.Width - LSz) div 2,
        LItem.FBounds.Top + (LItem.FBounds.Height - LSz) div 2, LSz, LFg, LEnabled);
    end;

    { 주의: QAT 키팁은 Office 에서 숫자다(Alt→1,2,3…). 아이템에 적어 두지 않아도
      자리 순서대로 매긴다 — 순서가 바뀌면 번호도 따라 바뀌는 것이 맞다. }
    if I < 9 then
    begin
      PaintKeyTip(LItem.FBounds, IntToStr(I + 1), ktsTabs);
    end;
  end;

  { 사용자 지정 꺾쇠 }
  if not FQatCustomRect.IsEmpty then
  begin
    D2D.DrawArrow(FQatCustomRect.CenterPoint.X, FQatCustomRect.CenterPoint.Y,
      adDown, ColorOf(rcGlyph), Sc(3));
  end;
end;

procedure TRibbon.PaintContextBand;
begin
  if FContextBandRect.IsEmpty then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);

  { 같은 ContextName 을 가진 연속 탭을 하나의 색 띠로 묶는다. }
  var I := 0;
  while I < FTabs.Count do
  begin
    var LTab := FTabs[I];

    if not LTab.Visible or (LTab.ContextName = '') then
    begin
      Inc(I);
      Continue;
    end;

    var LLeft := LTab.FTabRect.Left;
    var LRight := LTab.FTabRect.Right;
    var LName := LTab.ContextName;

    var LColor := LTab.ContextColor;
    if LColor = clNone then
    begin
      LColor := ColorOf(rcTabActiveLine);
    end;

    var J := I + 1;
    while (J < FTabs.Count) and FTabs[J].Visible and
          SameText(FTabs[J].ContextName, LName) do
    begin
      LRight := FTabs[J].FTabRect.Right;
      Inc(J);
    end;

    var LBand := Rect(LLeft, FContextBandRect.Top, LRight, FContextBandRect.Bottom);
    D2D.FillRect(LBand, LColor, 0.18);
    D2D.DrawHLine(LBand.Left, LBand.Right, LBand.Top, LColor, 1.0, ScF(2));

    var LTs := D2D.MeasureText(LName);
    D2D.DrawText(LName,
      LBand.Left + (LBand.Width - Round(LTs.cx)) div 2,
      LBand.Top + (LBand.Height - Round(LTs.cy)) div 2, LColor);

    I := J;
  end;
end;

procedure TRibbon.PaintTabStrip;
begin
  D2D.FillRect(FTabStripRect, ColorOf(rcBackground));

  { 애플리케이션 단추 }
  if not FAppRect.IsEmpty then
  begin
    { 지금의 Word 는 '파일'도 다른 탭과 같은 글자 탭이다(색을 채운 단추는 2019 까지의 모양). }
    D2D.SetFont(Font.Name, TabFontSize);

    var LCap := DisplayApplicationCaption;
    var LTs := D2D.MeasureText(LCap);
    D2D.DrawText(LCap,
      FAppRect.Left + (FAppRect.Width - Round(LTs.cx)) div 2,
      FAppRect.Top + (FAppRect.Height - Round(LTs.cy)) div 2,
      ColorOf(rcTabText));

    AddTabKeyTip(FAppRect, FApplicationKeyTip);
    D2D.SetFont(Font.Name, TabFontSize);
  end;

  D2D.SetFont(Font.Name, TabFontSize);

  for var I := 0 to FTabs.Count - 1 do
  begin
    var LTab := FTabs[I];

    if LTab.FTabRect.IsEmpty then
    begin
      Continue;
    end;

    var LActive := (I = FActiveTabIndex) and not FMinimized;
    var LFg := ColorOf(rcTabText);

    if LActive then
    begin
      { Word 의 활성 탭은 상자가 아니다 — 글자 아래에 강조색 밑줄만 긋는다(아래에서 글자 폭에 맞춰 그린다). }
      LFg := ColorOf(rcTabActiveText);
    end
    else
    if FHotTab = I then
    begin
      D2D.FillRoundRect(
        Rect(LTab.FTabRect.Left + Sc(2), LTab.FTabRect.Top + Sc(3),
             LTab.FTabRect.Right - Sc(2), LTab.FTabRect.Bottom - Sc(1)),
        Sc(3), ColorOf(rcTabHover), 0.7);
      LFg := ColorOf(rcTabActiveText);
    end;

    { 컨텍스트 탭은 글자색으로도 구분한다 — 띠만으로는 활성 탭에서 표가 안 난다. }
    if LTab.ContextName <> '' then
    begin
      var LC := LTab.ContextColor;
      if LC = clNone then
      begin
        LC := ColorOf(rcTabActiveLine);
      end;

      LFg := LC;
    end;

    var LTs := D2D.MeasureText(LTab.Caption);
    var LTextX := LTab.FTabRect.Left + (LTab.FTabRect.Width - Round(LTs.cx)) div 2;
    var LTextY := LTab.FTabRect.Top + (LTab.FTabRect.Height - Round(LTs.cy)) div 2;

    D2D.DrawText(LTab.Caption, LTextX, LTextY, LFg);

    if LActive then
    begin
      var LLineColor := ColorOf(rcTabActiveLine);

      if (LTab.ContextName <> '') and (LTab.ContextColor <> clNone) then
      begin
        LLineColor := LTab.ContextColor;
      end;

      D2D.FillRoundRect(
        Rect(LTextX, LTab.FTabRect.Bottom - Sc(4), LTextX + Round(LTs.cx), LTab.FTabRect.Bottom - Sc(1)),
        Sc(1), LLineColor);
    end;

    { 키보드가 탭 줄에 있으면(아이템에 앉지 않았으면) 활성 탭에 포커스 사각을 그린다. }
    if Focused and FKeyboardActive and not Assigned(FKeyItem) and (I = FActiveTabIndex) then
    begin
      D2D.DrawFocusRect(LTab.FTabRect, ColorOf(rcFocus));
    end;

    AddTabKeyTip(LTab.FTabRect, LTab.KeyTip);
  end;

end;

procedure TRibbon.PaintMinimizeButton;
begin
  if FMinButtonRect.IsEmpty then
  begin
    Exit;
  end;

  { 접기 단추 — 위/아래 꺾쇠. 펼쳐 있으면 본문 판 위에 놓이므로 판을 그린 다음에 그린다. }
  var LArrowDir := adUp;
  if FMinimized then
  begin
    LArrowDir := adDown;
  end;

  D2D.DrawArrow(FMinButtonRect.CenterPoint.X, FMinButtonRect.CenterPoint.Y,
    LArrowDir, ColorOf(rcGlyph), Sc(4));
end;

procedure TRibbon.PaintItem(AItem: TRibbonItem; AGroup: TRibbonGroup);
begin
  if AItem.FBounds.IsEmpty then
  begin
    Exit;
  end;

  var LR := AItem.FBounds;

  if AItem.Kind = rikSeparator then
  begin
    var LX := LR.CenterPoint.X;
    D2D.DrawLine(LX, LR.Top + Sc(3), LX, LR.Bottom - Sc(3), ColorOf(rcSeparator), 1.0, 1.0);
    Exit;
  end;

  if AItem.Kind = rikControl then
  begin
    Exit;   { 얹은 컨트롤이 스스로 그린다 }
  end;

  if AItem.Kind = rikGallery then
  begin
    { 갤러리 — 칸을 늘어놓고 고른 칸을 강조, 오른쪽 끝에 펼침 화살표.
      칸은 그룹 높이를 다 쓰는 세로로 긴 미리보기다(Office 빠른 스타일과 같다). }
    D2D.FillRoundRect(LR, Sc(3), ColorOf(rcGallery));
    D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcSeparator));

    var LCell := GalleryCellWidth(AItem);
    var LTop := AItem.FGalleryTop;
    var LCount := Min(CGALLERY_SHOWN, Max(0, AItem.Choices.Count - LTop));

    D2D.SetFont(Font.Name, Max(7, Font.Size - 1));

    for var S := 0 to LCount - 1 do
    begin
      var C := LTop + S;   { 슬롯 → 선택지 인덱스 }

      var LCr := Rect(LR.Left + Sc(2) + S * LCell, LR.Top + Sc(2),
        LR.Left + Sc(2) + (S + 1) * LCell - Sc(2), LR.Bottom - Sc(2));

      PaintGalleryCell(LCr, AItem, C, False);
    end;

    { 주의: 오른쪽 단추 띠 — ▲(위로) / ▼(아래로) / ⌄(펼침). Office 갤러리와 같다.
      끝에 닿은 방향은 흐리게 그려 더 굴릴 수 없음을 알린다. }
    var LStrip := GalleryButtonStrip(AItem);

    if not LStrip.IsEmpty then
    begin
      D2D.DrawVLine(LStrip.Left, LStrip.Top + Sc(2), LStrip.Bottom - Sc(2),
        ColorOf(rcSeparator), 0.8, 1.0);

      var LThird := LStrip.Height div 3;
      var LMaxTop := GalleryLastRow(AItem);
      var LCx := LStrip.CenterPoint.X;

      { 눌린 단추 자리를 알 수 있게 마우스가 얹힌 칸은 옅게 칠한다. }
      var LHotBtn := -1;

      if FHotItem = AItem then
      begin
        LHotBtn := GalleryButtonAt(AItem, FMouseX, FMouseY);
      end;

      for var B := 0 to 2 do
      begin
        var LBr := Rect(LStrip.Left, LStrip.Top + B * LThird,
          LStrip.Right, LStrip.Top + (B + 1) * LThird);

        if B = 2 then
        begin
          LBr.Bottom := LStrip.Bottom;   { 나머지 높이는 마지막 칸이 갖는다 }
        end;

        var LEnabledBtn := True;

        if B = 0 then
        begin
          LEnabledBtn := AItem.FGalleryTop > 0;
        end
        else
        if B = 1 then
        begin
          LEnabledBtn := AItem.FGalleryTop < LMaxTop;
        end;

        if (LHotBtn = B) and LEnabledBtn then
        begin
          D2D.FillRect(LBr, ColorOf(rcItemHover), 0.7);
        end;

        { DrawArrow 에는 알파 인자가 없다 — 흐리게 보여야 하면 색을 흐린 토큰으로 바꾼다. }
        var LBtnFg := ColorOf(rcGlyph);

        if not LEnabledBtn then
        begin
          LBtnFg := ColorOf(rcItemDisabledText);
        end;

        var LDir := adUp;

        if B > 0 then
        begin
          LDir := adDown;
        end;

        D2D.DrawArrow(LCx, LBr.CenterPoint.Y, LDir, LBtnFg, Sc(3));
      end;

      { 세 번째는 '펼침' 이라 아래 짧은 선을 덧대 ▼ 와 구분한다. }
      var LMoreY := LStrip.Top + 2 * LThird + (LStrip.Bottom - (LStrip.Top + 2 * LThird)) div 2;
      D2D.DrawHLine(LCx - Sc(3), LCx + Sc(3), LMoreY + Sc(4),
        ColorOf(rcGlyph), 1.0, 1.0);
    end;

    Exit;
  end;

  var LEnabled := AItem.DisplayEnabled;
  var LChecked := AItem.DisplayChecked;

  var LFg := ColorOf(rcItemText);
  if not LEnabled then
  begin
    LFg := ColorOf(rcItemDisabledText);
  end;

  { 배경 — 눌림 > 체크 > 호버.
    주의: 채움만으로는 경계가 흐려 '떠 있는' 느낌이 안 난다. 얇은 테두리를 같이 둔다. }
  if (FPressedItem = AItem) and LEnabled then
  begin
    D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemAccent), 0.30);
    D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.55);
  end
  else
  if LChecked then
  begin
    D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemHover));
    D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.45);
  end
  else
  if (FHotItem = AItem) and LEnabled then
  begin
    D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemHover), 0.60);
    D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.30);
  end;

  var LIcon := ItemIcon(FImages, AItem.ImageIndex, AItem.DisplayIcon);
  var LTxt := AItem.DisplayCaption;

  D2D.SetFont(Font.Name, Font.Size);

  if AItem.FEffSize = risLarge then
  begin
    { 큰 단추 — 아이콘 위, 글자 아래(최대 두 줄). }
    var LSz := Sc(CLARGE_ICON);

    if Assigned(LIcon) then
    begin
      LIcon.DrawState(D2D, LR.Left + (LR.Width - LSz) div 2, LR.Top + Sc(3), LSz, LFg, LEnabled);
    end;

    if LTxt <> '' then
    begin
      var LL1 := '';
      var LL2 := '';
      SplitLargeCaption(LTxt, LL1, LL2);

      var LY := LR.Top + Sc(3) + LSz + Sc(1);
      var LTs := D2D.MeasureText(LL1);

      D2D.DrawText(LL1, LR.Left + (LR.Width - Round(LTs.cx)) div 2, LY, LFg);

      if LL2 <> '' then
      begin
        Inc(LY, Round(LTs.cy));
        var LTs2 := D2D.MeasureText(LL2);
        D2D.DrawText(LL2, LR.Left + (LR.Width - Round(LTs2.cx)) div 2, LY, LFg);
      end;
    end;

    if AItem.Kind in [rikDropdown, rikSplit] then
    begin
      D2D.DrawArrow(LR.CenterPoint.X, LR.Bottom - Sc(4), adDown, LFg, Sc(3));
    end;

    { 주의: split 은 본문과 화살표가 서로 다른 동작을 한다 — 마우스를 얹었을 때만
      경계선을 보여 준다. 늘 그으면 두 줄짜리 캡션과 겹친다. }
    if (FHotItem = AItem) and LEnabled then
    begin
      var LSplitLarge := SplitArrowRect(AItem);

      if not LSplitLarge.IsEmpty then
      begin
        D2D.DrawHLine(LSplitLarge.Left + Sc(4), LSplitLarge.Right - Sc(4),
          LSplitLarge.Top, LFg, 0.35, 1.0);
      end;
    end;
  end
  else
  begin
    { 보통/작게 — 아이콘과 글자를 가로로. }
    var LSz := Sc(CSMALL_ICON);
    var LX := LR.Left + Sc(CTEXT_PAD);

    if Assigned(LIcon) then
    begin
      LIcon.DrawState(D2D, LX, LR.Top + (LR.Height - LSz) div 2, LSz, LFg, LEnabled);
      Inc(LX, LSz + Sc(CTEXT_PAD));
    end;

    if (AItem.FEffSize = risMedium) and (LTxt <> '') then
    begin
      var LTs := D2D.MeasureText(LTxt);
      D2D.DrawText(LTxt, LX, LR.Top + (LR.Height - Round(LTs.cy)) div 2, LFg);
    end;

    if AItem.Kind in [rikDropdown, rikSplit] then
    begin
      D2D.DrawArrow(LR.Right - Sc(6), LR.CenterPoint.Y, adDown, LFg, Sc(3));
    end;

    { split 의 두 영역 경계 — 마우스를 얹었을 때만 세로선을 보여 준다. }
    if (FHotItem = AItem) and LEnabled then
    begin
      var LSplitSmall := SplitArrowRect(AItem);

      if not LSplitSmall.IsEmpty then
      begin
        D2D.DrawVLine(LSplitSmall.Left, LSplitSmall.Top + Sc(3),
          LSplitSmall.Bottom - Sc(3), LFg, 0.35, 1.0);
      end;
    end;
  end;

  { 주의: 키보드 자리는 hot(마우스)과 <b>따로</b> 표시한다 — 마우스를 얹은 것과 지금 입력이
    가는 곳은 다른 뜻이다. 포커스를 잃으면 사라지는 것이 맞다. }
  if Focused and (FKeyItem = AItem) then
  begin
    D2D.DrawFocusRect(LR, ColorOf(rcFocus));
  end;

  PaintKeyTip(LR, AItem.KeyTip, ktsItems);
end;

procedure TRibbon.PaintGalleryCell(const ACell: TRect; AItem: TRibbonItem; AChoice: Integer; AHot: Boolean);
begin
  if AChoice = AItem.ChoiceIndex then
  begin
    D2D.FillRoundRect(ACell, Sc(2), ColorOf(rcItemHover));
    D2D.DrawRoundRectOutline(ACell, Sc(2), ColorOf(rcItemAccent), 0.55);
  end
  else
  begin
    D2D.FillRoundRect(ACell, Sc(2), ColorOf(rcGalleryCell));
    D2D.DrawRoundRectOutline(ACell, Sc(2), ColorOf(rcSeparator), 0.6);
  end;

  { 앱이 미리보기를 직접 그리면 기본 그림은 건너뛴다(Word 의 스타일 갤러리는 이름을 그 서식으로 쓴다) }
  var LHandled := False;

  if Assigned(EventRibbon.FOnDrawGalleryCell) then
  begin
    EventRibbon.FOnDrawGalleryCell(EventRibbon, AItem, AChoice, D2D, ACell, LHandled);
    D2D.SetFont(Font.Name, Font.Size);
  end;

  if LHandled then
  begin
    if AHot then
    begin
      D2D.DrawRoundRectOutline(ACell, Sc(2), ColorOf(rcFocus), 0.9);
    end;

    Exit;
  end;

  { 주의: 칸 안쪽은 '문단 미리보기' — 가로줄 몇 개로 서식을 짐작하게 한다.
    글자만 있으면 칸이 커진 만큼 더 허전해 보인다. }
  var LPad := Sc(5);
  var LLineY := ACell.Top + LPad + Sc(2);
  var LLineGap := Sc(4);
  var LLineH := Max(1, Sc(2));

  for var K := 0 to 2 do
  begin
    if LLineY + LLineH > ACell.Bottom - Sc(16) then
    begin
      Break;
    end;

    { 첫 줄은 제목처럼 굵고 짧게, 나머지는 본문처럼 얇고 길게. }
    var LLineW := ACell.Width - LPad * 2;
    var LThick := LLineH;

    if K = 0 then
    begin
      LLineW := (ACell.Width - LPad * 2) * 2 div 3;
      LThick := LLineH + Sc(1);
    end;

    D2D.FillRect(Rect(ACell.Left + LPad, LLineY,
      ACell.Left + LPad + LLineW, LLineY + LThick), ColorOf(rcGlyph), 0.45);

    Inc(LLineY, LThick + LLineGap);
  end;

  var LTxt := AItem.Choices[AChoice];
  var LTs := D2D.MeasureText(LTxt);

  D2D.DrawText(LTxt,
    ACell.Left + (ACell.Width - Round(LTs.cx)) div 2,
    ACell.Bottom - Round(LTs.cy) - Sc(3), ColorOf(rcItemText));

  { 펼친 판에서 마우스·키보드가 있는 칸 }
  if AHot then
  begin
    D2D.DrawRoundRectOutline(ACell, Sc(2), ColorOf(rcFocus), 0.9);
  end;
end;

function TRibbon.GalleryPanelCell(AChoice: Integer): TRect;
begin
  var LCell := GalleryCellWidth(FPopupGallery);
  var LCellH := Sc(FGroupHeight) - Sc(CGROUP_CAPTION_H) - Sc(12);
  var LCol := AChoice mod CGALLERY_SHOWN;
  var LRow := AChoice div CGALLERY_SHOWN - FGalleryPanelTop;

  { 넘겨져 보이지 않는 줄 }
  if (LRow < 0) or (LRow >= CGALLERY_PANEL_ROWS) then
  begin
    Exit(TRect.Empty);
  end;

  Result := Rect(Sc(3) + LCol * LCell, Sc(3) + LRow * (LCellH + Sc(2)),
    Sc(3) + (LCol + 1) * LCell - Sc(2), Sc(3) + LRow * (LCellH + Sc(2)) + LCellH);
end;

function TRibbon.GalleryPanelCellAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if not Assigned(FPopupGallery) then
  begin
    Exit;
  end;

  for var I := 0 to FPopupGallery.Choices.Count - 1 do
  begin
    if GalleryPanelCell(I).Contains(Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

function TRibbon.GalleryPanelRows: Integer;
begin
  Result := 0;

  if Assigned(FPopupGallery) then
  begin
    Result := (FPopupGallery.Choices.Count + CGALLERY_SHOWN - 1) div CGALLERY_SHOWN;
  end;
end;

procedure TRibbon.ShowGalleryPanelCell(AChoice: Integer);
begin
  var LRow := AChoice div CGALLERY_SHOWN;
  var LTop := FGalleryPanelTop;

  if LRow < LTop then
  begin
    LTop := LRow;
  end
  else
  if LRow >= LTop + CGALLERY_PANEL_ROWS then
  begin
    LTop := LRow - CGALLERY_PANEL_ROWS + 1;
  end;

  LTop := Max(0, Min(LTop, GalleryPanelRows - CGALLERY_PANEL_ROWS));

  if LTop <> FGalleryPanelTop then
  begin
    FGalleryPanelTop := LTop;
    Invalidate;
  end;
end;

procedure TRibbon.PaintGalleryPanel;
begin
  D2D.FillRect(ClientRect, ColorOf(rcGallery));
  D2D.SetFont(Font.Name, Max(7, Font.Size - 1));

  for var I := 0 to FPopupGallery.Choices.Count - 1 do
  begin
    var LCell := GalleryPanelCell(I);

    if not LCell.IsEmpty then
    begin
      PaintGalleryCell(LCell, FPopupGallery, I, I = FGalleryHot);
    end;
  end;

  { 넘칠 때는 오른쪽 가장자리에 지금 자리를 알리는 가는 막대 }
  var LRows := GalleryPanelRows;

  if LRows > CGALLERY_PANEL_ROWS then
  begin
    var LTrack := Rect(Width - Sc(5), Sc(3), Width - Sc(2), Height - Sc(3));
    var LThumbH := Max(Sc(12), LTrack.Height * CGALLERY_PANEL_ROWS div LRows);
    var LThumbY := LTrack.Top + (LTrack.Height - LThumbH) * FGalleryPanelTop div (LRows - CGALLERY_PANEL_ROWS);

    D2D.FillRoundRect(Rect(LTrack.Left, LThumbY, LTrack.Right, LThumbY + LThumbH), Sc(1), ColorOf(rcGlyph), 0.5);
  end;

  D2D.DrawRect(Rect(0, 0, Width - 1, Height - 1), ColorOf(rcPanelBorder));
end;

procedure TRibbon.PickGalleryPanelCell(AChoice: Integer);
begin
  if not Assigned(FPopupOwner) or (AChoice < 0) then
  begin
    Exit;
  end;

  FPopupOwner.FPendingChoice := AChoice;

  if FPopupOwner.FGalleryWindow is TPopupControl then
  begin
    TPopupControl(FPopupOwner.FGalleryWindow).ClosePopup;
  end;
end;

procedure TRibbon.PaintGroup(AGroup: TRibbonGroup);
begin
  if GroupBounds(AGroup).IsEmpty then
  begin
    Exit;
  end;

  var LR := GroupBounds(AGroup);

  { 그룹 사이 구분선 — 그룹과 그룹 '사이 가운데'에 두고 위아래를 넉넉히 띄운다.
    주의: 그룹 경계에 딱 붙이면 아이템과 너무 가까워 답답해 보인다. }
  if not Assigned(FPopupGroup) then
  begin
    D2D.DrawLine(LR.Right + Sc(CGROUP_GAP) div 2, LR.Top + Sc(6),
      LR.Right + Sc(CGROUP_GAP) div 2, LR.Bottom - Sc(6),
      ColorOf(rcSeparator), 1.0, 1.0);
  end;

  D2D.SetFont(Font.Name, Font.Size);

  if GroupState(AGroup) = rgsCollapsed then
  begin
    { 접힌 그룹 — 아이콘 + 캡션 + 아래 화살표를 한 덩어리로. }
    var LFg := ColorOf(rcItemText);

    { 판이 떠 있는 동안은 눌린 모습 }
    if Assigned(FGroupPopup) and (FGroupPopup.FPopupGroup = AGroup) then
    begin
      D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemAccent), 0.30);
      D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.55);
    end
    else
    if FHotGroup = AGroup then
    begin
      D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemHover), 0.60);
      D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.30);
    end;

    { Office 의 접힌 그룹: 아이콘, 그 아래 이름, 맨 아래 화살표 — 서로 겹치지 않게 위에서부터 쌓는다 }
    var LIcon := ItemIcon(FImages, -1, AGroup.IconName);
    var LSz := Sc(CLARGE_ICON);
    var LY := LR.Top + Sc(6);

    if Assigned(LIcon) then
    begin
      LIcon.Draw(D2D, LR.Left + (LR.Width - LSz) div 2, LY, LSz, LFg);
    end;

    Inc(LY, LSz + Sc(4));

    if AGroup.Caption <> '' then
    begin
      var LTs := D2D.MeasureText(AGroup.Caption);
      D2D.DrawText(AGroup.Caption, LR.Left + (LR.Width - Round(LTs.cx)) div 2, LY, LFg);
      Inc(LY, Round(LTs.cy));
    end;

    D2D.DrawArrow(LR.CenterPoint.X, Min(LY + Sc(6), LR.Bottom - Sc(5)), adDown, LFg, Sc(3));
    PaintKeyTip(LR, AGroup.KeyTip, ktsItems);
    Exit;
  end;

  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    PaintItem(AGroup.Items[I], AGroup);
  end;

  { 그룹 캡션 — 아래쪽 가운데. 본문보다 한 단계 작게 둔다(Office 와 같은 위계). }
  if AGroup.Caption <> '' then
  begin
    D2D.SetFont(Font.Name, Max(7, Font.Size - 1));
    var LTs := D2D.MeasureText(AGroup.Caption);
    D2D.DrawText(AGroup.Caption,
      LR.Left + (LR.Width - Round(LTs.cx)) div 2,
      LR.Bottom - Sc(CGROUP_CAPTION_H) + Sc(1), ColorOf(rcGroupCaption));
  end;

  { 대화상자 런처 — 구석의 작은 화살표. }
  if not GroupLauncher(AGroup).IsEmpty then
  begin
    var LLr := GroupLauncher(AGroup);

    if FHotLauncher = AGroup then
    begin
      D2D.FillRoundRect(LLr, Sc(2), ColorOf(rcItemHover), 0.60);
    end;

    { 주의: 글리프는 클릭 영역보다 작다. 사각형을 꽉 채워 그리면 Office 것보다 확연히
      커 보인다 — 누르기 쉬운 넓이는 유지하고 표시만 안쪽으로 물린다. }
    var LGlyph := LLr;
    LGlyph.Inflate(-Sc(CLAUNCHER_INSET), -Sc(CLAUNCHER_INSET));

    D2D.DrawDialogLauncher(LGlyph, ColorOf(rcGlyph));
    PaintKeyTip(LLr, AGroup.LauncherKeyTip, ktsItems);
  end;
end;

function TRibbon.PaintedBgColor: TColor;
begin
  { 주의: 리본은 Color 를 놔둔 채 테마색을 칠한다. 이걸 알려 주지 않으면 얹은 컨트롤
    (rikControl 의 콤보 등)이 둥근 모서리 <b>바깥 삼각형</b>을 엉뚱한 색으로 메워
    네 꼭짓점이 각진 얼룩처럼 보인다 — ParentBgColor 가 Color 만 읽기 때문이다.
    PaintGroupArea 가 칠하는 것과 같은 색을 돌려준다. }
  Result := ColorOf(rcCard);
end;

procedure TRibbon.PaintGroupArea;
begin
  if FMinimized then
  begin
    Exit;
  end;

  { 본문은 Word 처럼 탭 줄 바탕 위에 놓인 둥근 판이다. 접힌 그룹의 판은 창 자체가 판이라 가득 채운다. }
  if Assigned(FPopupGroup) then
  begin
    D2D.FillRect(FGroupAreaRect, ColorOf(rcCard));
  end
  else
  begin
    var LCard := Rect(FGroupAreaRect.Left + Sc(4), FGroupAreaRect.Top,
      FGroupAreaRect.Right - Sc(4), FGroupAreaRect.Bottom - Sc(3));

    D2D.FillRect(FGroupAreaRect, ColorOf(rcBackground));
    { 판은 살짝 떠 있다(Word) — 아래로 옅은 그림자. 판 아래 여백(3)을 넘지 않게 번짐을 작게 둔다. }
    D2D.DrawShadow(LCard, Sc(8), Sc(3), 0, Sc(1), clBlack, 0.16);
    D2D.FillRoundRect(LCard, Sc(8), ColorOf(rcCard));
    D2D.DrawRoundRectOutline(LCard, Sc(8), ColorOf(rcCardBorder));
  end;

  for var LGrp in ShownGroups do
  begin
    PaintGroup(LGrp);
  end;

  if Assigned(FPopupGroup) then
  begin
    D2D.DrawRect(Rect(0, 0, Width - 1, Height - 1), ColorOf(rcPanelBorder));
  end;
end;

function TRibbon.KeepsFontOffsets: Boolean;
begin
  { 보조 글자(Font.Size - 1 등)가 있다 — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

procedure TRibbon.ResolveColors;

  { 스타일시트가 그 색을 정했을 때만 덮는다 }
  procedure Take(AStyleColor: TColor; ATarget: TRibbonColor);
  begin
    if (AStyleColor <> clNone) and (AStyleColor <> STYLE_TRANSPARENT) then
    begin
      FColors[ATarget] := AStyleColor;
    end;
  end;

  procedure TakeState(AStateColor, ANormalColor: TColor; ATarget: TRibbonColor);
  begin
    if AStateColor <> ANormalColor then
    begin
      Take(AStateColor, ATarget);
    end;
  end;

begin
  FColorsReady := True;

  { 판(접힌 그룹·펼친 갤러리)은 스타일시트가 닿지 않는 따로 만든 리본이다 — 주인의 색을 그대로 쓴다 }
  if Assigned(FPopupOwner) then
  begin
    if not FPopupOwner.FColorsReady then
    begin
      FPopupOwner.ResolveColors;
    end;

    FColors := FPopupOwner.FColors;
    Exit;
  end;

  for var LColor := Low(TRibbonColor) to High(TRibbonColor) do
  begin
    FColors[LColor] := RibbonColor(LColor);
  end;

  { 스타일시트의 부분 색 — TRibbon::tab 에 color·background-color 를 정한 규칙 같은 것 }
  var LTab := ResolvedPartStyle('tab', ssNormal);
  Take(LTab.Bg, rcBackground);
  Take(LTab.Fg, rcTabText);

  { 주의: 상태의 스타일은 기본 규칙을 물려받는다 — ::item 에 글자색만 정해도 ::item:disabled 가 같은 색을 돌려준다.
    기본과 <b>다를 때만</b> 그 상태의 색으로 친다. 안 그러면 쓸 수 없는 항목이 흐려지지 않는다. }
  var LTabHover := ResolvedPartStyle('tab', ssHover);
  TakeState(LTabHover.Bg, LTab.Bg, rcTabHover);
  TakeState(LTabHover.Fg, LTab.Fg, rcTabActiveText);

  var LTabSelected := ResolvedPartStyle('tab', ssSelected);
  TakeState(LTabSelected.Fg, LTab.Fg, rcTabActiveText);
  Take(LTabSelected.BorderColor, rcTabActiveLine);

  var LCard := ResolvedPartStyle('card', ssNormal);
  Take(LCard.Bg, rcCard);
  Take(LCard.BorderColor, rcCardBorder);

  var LGroup := ResolvedPartStyle('group', ssNormal);
  Take(LGroup.Fg, rcGroupCaption);
  Take(LGroup.BorderColor, rcSeparator);

  var LItem := ResolvedPartStyle('item', ssNormal);
  Take(LItem.Fg, rcItemText);

  TakeState(ResolvedPartStyle('item', ssHover).Bg, LItem.Bg, rcItemHover);
  TakeState(ResolvedPartStyle('item', ssDisabled).Fg, LItem.Fg, rcItemDisabledText);
  TakeState(ResolvedPartStyle('item', ssPressed).Bg, LItem.Bg, rcItemAccent);
end;

function TRibbon.ColorOf(AColor: TRibbonColor): TColor;
begin
  if not FColorsReady then
  begin
    ResolveColors;
  end;

  Result := FColors[AColor];
end;

procedure TRibbon.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ResolveColors;

  if not FLayoutValid then
  begin
    Relayout;
  end;

  { 제목 표시줄에 올린 단추 — 아이템이 바뀌었으면 다시 올리고, 쓸 수 있는지는 그릴 때마다 맞춘다 }
  if FQuickAccessInTitleBar and not Assigned(FPopupOwner) then
  begin
    if FCaptionQatStale and not (csLoading in ComponentState) then
    begin
      SyncCaptionQuickAccess;
    end;

    if Assigned(FCaptionQatButtons) then
    begin
      for var I := 0 to FCaptionQatButtons.Count - 1 do
      begin
        if not Assigned(FCaptionQatItems[I]) then
        begin
          Continue;
        end;

        var LButton := TCaptionButtonItem(FCaptionQatButtons[I]);
        var LEnabled := TRibbonItem(FCaptionQatItems[I]).DisplayEnabled;

        if LButton.Enabled <> LEnabled then
        begin
          LButton.Enabled := LEnabled;
        end;

        { 키팁 — 제목 표시줄은 다른 컨트롤이라 여기서 그리지 못하고 단추의 배지로 넘긴다. 번호는 자리 순서다. }
        var LBadge := '';

        if (I < 9) and KeyTipShown(IntToStr(I + 1), ktsTabs) then
        begin
          LBadge := IntToStr(I + 1);
        end;

        if LButton.Badge <> LBadge then
        begin
          LButton.Badge := LBadge;
        end;
      end;
    end;
  end;

  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, ColorOf(rcBackground), LBg);
  D2D.FillRect(Rect(0, 0, Width, Height), LBg);

  { 판(접힌 그룹·펼친 갤러리)은 제 몫만 그린다 }
  if Assigned(FPopupGallery) then
  begin
    PaintGalleryPanel;
    Exit;
  end;

  if Assigned(FPopupGroup) then
  begin
    PushPartStyleFont(D2D, ResolvedPartStyle('item', ssNormal), Font.Name, Font.Size);
    PaintGroupArea;
    PopPartStyleFont(D2D, Font.Name, Font.Size);
    Exit;
  end;

  PaintQuickAccess;
  PaintContextBand;
  { 탭 줄은 ::tab, 그룹·항목은 ::item 의 글꼴 }
  PushPartStyleFont(D2D, ResolvedPartStyle('tab', ssNormal), Font.Name, TabFontSize);
  PaintTabStrip;
  PopPartStyleFont(D2D, Font.Name, Font.Size);
  PushPartStyleFont(D2D, ResolvedPartStyle('item', ssNormal), Font.Name, Font.Size);
  PaintGroupArea;
  PopPartStyleFont(D2D, Font.Name, Font.Size);
  PaintMinimizeButton;
  PaintTabKeyTips;

  { 주의: BeginD2DPaint 로 연 배치는 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 나오지 않는다. }
end;
{$ENDREGION}

{$REGION 'TRibbonForm'}
constructor TRibbonForm.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);

  { 주의: 디자이너로 만든 폼은 Create 가 CreateNew 를 부르지 않는다. 그래서 리본을
    여기서만 만들면 .dfm 폼에서는 리본이 없다 — TForm 이 InitializeNewForm 에서
    공통 초기화를 하도록 되어 있으므로 그 경로를 타야 안전하다.
    다만 리본은 '있으면 쓰는' 것이 아니라 이 클래스의 정체라, 두 경로 모두에서
    확실히 생기도록 아래에서 한 번 더 확인한다. }
  if not Assigned(FRibbon) then
  begin
    FRibbon := TRibbon.Create(Self);
    FRibbon.Parent := Self;      { 주의: Parent 를 먼저 — 이후 크기 관련 호출이 안전해진다 }
    FRibbon.Align := alTop;
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonCaptionForm'}
procedure TRibbonCaptionForm.InitializeNewForm;
begin
  inherited InitializeNewForm;

  if not Assigned(FRibbon) then
  begin
    FRibbon := TRibbon.Create(Self);
    FRibbon.Parent := Self;      { 주의: Parent 를 먼저 }
    FRibbon.Align := alTop;

    { 주의: QAT 는 제목 표시줄로 올라가므로 리본 자신의 QAT 줄은 끈다 — 이것이
      '병합형' 이 한 줄을 돌려받는 지점이다. }
    FRibbon.ShowQuickAccess := False;

    { 캡션바가 alTop 으로 먼저 자리를 잡았으므로 리본은 그 아래로 간다.
      Top 을 캡션바 아래로 밀어 정렬 순서를 확정한다(같은 alTop 은 Top 순). }
    if Assigned(CaptionBar) then
    begin
      FRibbon.Top := CaptionBar.BoundsRect.Bottom;
    end;
  end;
end;

procedure TRibbonCaptionForm.CaptionQatClick(ASender: TObject);
begin
  { 호스트 버튼의 Sender 는 TCaptionButtonItem 이다. 같은 자리의 QAT 아이템을 실행한다. }
  if not Assigned(FRibbon) or not (ASender is TCaptionButtonItem) then
  begin
    Exit;
  end;

  var LItem := TCaptionButtonItem(ASender);
  var LIdx := LItem.Index;

  if (LIdx >= 0) and (LIdx < FRibbon.QuickAccess.Count) then
  begin
    FRibbon.ExecuteItem(FRibbon.QuickAccess[LIdx]);
  end;
end;

procedure TRibbonCaptionForm.SyncQuickAccessToCaption;
begin
  if not Assigned(FRibbon) then
  begin
    Exit;
  end;

  CaptionButtons.BeginUpdate;
  try
    CaptionButtons.Clear;

    for var I := 0 to FRibbon.QuickAccess.Count - 1 do
    begin
      var LQ := FRibbon.QuickAccess[I];

      if not LQ.Visible then
      begin
        Continue;
      end;

      var LIcon := LQ.DisplayIcon;
      var LHasIcon := (LIcon <> '') or (LQ.ImageIndex >= 0);

      var LBtn := CaptionButtons.Add;
      LBtn.Align := cbaLeft;   { 앱 아이콘 오른쪽 — Office 의 QAT 자리 }
      LBtn.IconName := LIcon;
      LBtn.ImageIndex := LQ.ImageIndex;
      LBtn.Enabled := LQ.DisplayEnabled;
      LBtn.OnClick := CaptionQatClick;

      { 주의: 캡션에 올리는 QAT 는 <b>이미지만</b> 쓴다 — 글자를 같이 넣으면 제목
        표시줄이 금세 좁아지고 Office 와도 다르다.
        다만 아이콘이 없는 항목은 빈 칸이 되어 버리므로 그때만 글자를 남긴다. }
      if LHasIcon then
      begin
        LBtn.Caption := '';
      end
      else
      begin
        LBtn.Caption := LQ.DisplayCaption;
      end;

      { 주의: 그리지 않더라도 <b>이름은 남긴다</b> — 아이콘만 있는 단추가 화면 리더·자동화에
        '이름 없는 단추' 로 나가지 않도록.
        AccessibleName 은 평문(접근성), Hint 는 툴팁이다 — 툴팁은 HTML(큰 툴팁)이라 이름으로 쓸 수 없다. }
      LBtn.AccessibleName := LQ.DisplayCaption;
      LBtn.Hint := FRibbon.BuildItemHint(LQ);
    end;
  finally
    CaptionButtons.EndUpdate;
  end;
end;

procedure TRibbonCaptionForm.RefreshMergedCaption;
begin
  SyncQuickAccessToCaption;

  if Assigned(CaptionBar) then
  begin
    CaptionBar.Invalidate;
  end;
end;

procedure TRibbonCaptionForm.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { Office 관례 — Ctrl+F1 로 리본을 접었다 편다. }
  if (AKey = VK_F1) and (ssCtrl in AShift) and Assigned(FRibbon) then
  begin
    FRibbon.Minimized := not FRibbon.Minimized;
    AKey := 0;
    Exit;
  end;

  inherited KeyDown(AKey, AShift);
end;
{$ENDREGION}

{$REGION 'TRibbonItem (Action)'}
function TRibbonItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TRibbonItem.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TRibbonItem.ActionShownOn: TControl;
begin
  Result := nil;

  var LRibbon := GetRibbon;
  if (LRibbon = nil) or (Assigned(LRibbon.FBackstage) and LRibbon.FBackstage.Visible) then
    Exit;

  var LGroup := GetGroup;
  if LGroup = nil then
    Exit(if LRibbon.FShowQuickAccess then LRibbon else nil);

  { 접힌 그룹의 항목은 판을 펴면 바로 보인다 — 보이는 것으로 친다 }
  if not LRibbon.FMinimized and LGroup.Visible and (LGroup.GetTab = LRibbon.GetActiveTab) then
    Result := LRibbon;
end;

procedure TRibbonItem.ActionChanged;
begin
  if FActionLink = nil then
  begin
    Exit;
  end;

  { 주의: 액션이 아니라 링크에서 읽는다. 바뀐 값만 옮긴다 — 항목이 따로 정한 캡션이 액션이 꺼질 때 되돌아가지 않게. }
  var LAct := FActionLink;
  if icCaption in LAct.Changes then
    Caption := LAct.Caption;
  if icEnabled in LAct.Changes then
    Enabled := LAct.Enabled;
  if icVisible in LAct.Changes then
    Visible := LAct.Visible;
  if icHint in LAct.Changes then
    Hint := LAct.Hint;
  if icChecked in LAct.Changes then
    Checked := LAct.Checked;
  if (icImage in LAct.Changes) and (LAct.ImageName <> '') then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TRibbonItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;
{$ENDREGION}

end.
