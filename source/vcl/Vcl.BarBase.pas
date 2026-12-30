/// <summary>
///   Common data model and layout, paint and hit test engine for toolbars and status bars. Defines
///   TBarItem(TCollectionItem), TBarItems(TOwnedCollection) and TCustomBar(TCustomControl).
/// </summary>
unit Vcl.BarBase;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.CommandManager,
  Vcl.MenuManager,
  Vcl.Direct2D,
  Vcl.ImgList,   // Images/ImageIndex linkage: gained together by toolbar, menu bar and status bar
  System.Log,         // Diagnosis of CommandName that does not resolve
  Vcl.PropertyTypes,
  Vcl.Themes,
  Vcl.UITypes;
{$ENDREGION}

const
  /// <summary>The bar's <c>Images</c> changed: the bar tells child controls (a <c>TToolButton</c> without its own list
  ///   draws from the bar's list).</summary>
  CM_SCBAR_IMAGES = WM_APP + 224;

var
  /// <summary>
  ///   Whether to show items with no means of running as disabled automatically. Default False.
  /// </summary>
  /// <remarks>
  ///   When on, menu and toolbar items with neither a click handler nor a resolvable <c>CommandName</c> are drawn
  ///   grey: items that do nothing when pressed are shown honestly to the user.
  ///   <para>Warning: why the default is False: code that creates items first and wires handlers later is
  ///   common, and turning it on in such an app greys out perfectly good buttons. Use it as a global policy switch the
  ///   app turns on once at start.</para>
  ///   <para>At design time it is not applied regardless of this value: you cannot work if all items in the designer
  ///   are grey.</para>
  /// </remarks>
  AutoDisableDeadItems: Boolean = False;

type
  /// <summary>
  ///   Run-time state flags of bar items
  /// </summary>
  TBarItemState = (
    bisHot,
    bisPressed,
    bisChecked,
    bisDisabled,
    /// <summary>
    ///   Radio item (exclusive selection within the same <c>GroupIndex</c>). When combined with <c>bisChecked</c>
    ///   it draws a center dot instead of a check mark, which is the usual Windows menu notation.
    /// </summary>
    bisRadio,
    /// <summary>
    ///   Default item (matches VCL <c>TMenuItem.Default</c>): the caption is drawn in bold. It is the Windows
    ///   Explorer convention that tells which item runs on a double click.
    /// </summary>
    /// <remarks>Warning: after drawing in bold the font must be restored. The canvas font is shared by the items,
    ///   so without restoring it the following items become bold too.</remarks>
    bisDefault
  );
  { Warning: always add a new state at the end. This is a set type, so inserting in the middle shifts the bits of
  existing values. }

  /// <summary>
  ///   Set of bar item states
  /// </summary>
  TBarItemStates = set of TBarItemState;

  TBarItem = class;
  TBarItems = class;

  /// <summary>
  ///   Common base item class for toolbars and status bars.
  ///   When CommandName is set, TCommandManager resolves Caption/Icon/Enabled.
  /// </summary>
  TBarItem = class(TCollectionItem)
  private
    FAlign: TAlignment;
    FBounds: TRect;
    FCaption: string;
    FAccessibleName: string;
    FCommandName: string;
    FEnabled: Boolean;
    FHint: string;
    FHintKey: string;
    FIconName: string;
    FImageIndex: Integer;
    FMarginY: Integer;
    FMenuId: string;
    FName: string;
    FState: TBarItemStates;
    FTag: NativeInt;
    FVisible: Boolean;
    FWidth: Integer;
    FOverflowed: Boolean;

    procedure SetAlign(AValue: TAlignment);
    procedure SetCaption(const AValue: string);
    procedure SetCommandName(const AValue: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetImageIndex(AValue: Integer);
    procedure SetHintKey(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetMarginY(AValue: Integer);
    procedure SetName(const AValue: string);
    procedure SetVisible(AValue: Boolean);
    procedure SetWidth(AValue: Integer);
  protected
    /// <summary>Icon name of the linked action. An empty string for an item that holds no action.</summary>
    /// <remarks>The last fallback of <see cref="GetDisplayIcon"/>: used only when there is neither an own
    ///   IconName nor a command icon.</remarks>
    function  ActionIconName: string; virtual;
    /// <summary>
    ///   Calculates the item width using the owning D2D canvas.
    /// </summary>
    /// <param name="AD2D">D2D canvas used for rendering</param>
    /// <returns>Calculated width (pixels)</returns>
    function  CalcWidth(AD2D: TD2DCanvas): Integer; virtual; abstract;

    /// <summary>Sets the tooltip string.</summary>
    /// <param name="AValue">Tooltip string.</param>
    /// <remarks>
    ///   Warning: descendants override this. For an item that hosts a control (<c>tisControlHost</c>) the mouse is
    ///   over the child control, so the VCL asks that control for the hint; a hint set only on the item never
    ///   appears. The descendant passes it on to the child.
    /// </remarks>
    procedure SetHint(const AValue: string); virtual;

    /// <summary>
    ///   Renders the item on the D2D canvas.
    /// </summary>
    /// <param name="AD2D">D2D canvas used for rendering</param>
    procedure PaintTo(AD2D: TD2DCanvas); virtual; abstract;
  public
    constructor Create(ACollection: TCollection); override;

    /// <summary>Takes over the values of another item as they are (all <c>published</c> properties).</summary>
    /// <remarks>
    ///   Warning: without this, a collection assignment such as <c>Items := otherList</c> falls to the RTL's
    ///   <c>TPersistent.AssignTo</c> and raises <b>EConvertError</b>: even if the setter says
    ///   "copies with Assign", nothing is actually copied.
    /// </remarks>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   Returns the display caption.
    ///   An own Caption takes priority when set,
    ///   and when CommandName is set the command Caption is returned.
    /// </summary>
    /// <returns>Caption string for display</returns>
    function  GetDisplayCaption: string;

    /// <summary>
    ///   Resolves the <c>CommandName</c> of this item. Returns nil when there is none.
    /// </summary>
    /// <remarks>
    ///   Warning: do the lookup only here. If caption, icon, enabled state and click each keep their own copy of
    ///   the same line, fixing only one place leaves the others out of step.
    /// </remarks>
    function  ResolveCommand: TCommand;

    /// <summary>
    ///   Whether there is anything that actually runs when this item is pressed.
    /// </summary>
    /// <returns>True if the linked command resolves or a click handler is attached</returns>
    /// <remarks>
    ///   Used to decide the enabled state when <see cref="AutoDisableDeadItems"/> is on.
    ///   The base class has no means of clicking, so it only looks at whether <c>CommandName</c> resolves;
    ///   descendants with their own handler (<c>TToolItem</c>) override this and fill it in.
    /// </remarks>
    function  HasExecutableTarget: Boolean; virtual;

    /// <summary>
    ///   If there is a <see cref="MenuId"/>, reports the press to the menu information manager
    ///   (<c>TMenuManager</c>). Call it at the very end of a descendant's click handling.
    /// </summary>
    /// <remarks>
    ///   Warning: if the handler reloads the menu definition, this item may be freed. Do not touch <c>Self</c>
    ///   after calling it.
    /// </remarks>
    procedure NotifyMenuClick;

    /// <summary>Whether the owning bar is inside the designer (for design-time-only exception handling).</summary>
    function  IsDesigning: Boolean;

    /// <summary>
    ///   Whether it is shown. False if its own <c>Visible</c> is False or the linked command is hidden.
    /// </summary>
    function  GetDisplayVisible: Boolean;

    /// <summary>
    ///   Returns the display icon name.
    ///   An own IconName takes priority when set,
    ///   and when CommandName is set the command IconName is returned.
    /// </summary>
    /// <returns>SVG icon name string</returns>
    function  GetDisplayIcon: string;

    /// <summary>
    ///   Returns the enabled state for display.
    ///   False if Enabled is False. When CommandName is set, the command's Enabled is considered as well.
    /// </summary>
    /// <returns>True if the item is enabled</returns>
    function  GetDisplayEnabled: Boolean;

    /// <summary>
    ///   Checked state for display: if there is a linked command, the command is the source of truth;
    ///   otherwise the item's own state is used.
    /// </summary>
    /// <remarks>
    ///   Warning: unlike caption, icon, enabled and visible, the checked state was the only one that did not
    ///   follow the command: a toggle command put on a toolbar did not look pressed.
    ///   <para>Note that the priority is the opposite of the other four: for the caption "an own value wins",
    ///   but checked is a state, so "if there is a command, the command wins". This prevents only one place from
    ///   staying pressed when the same command is on several bars.</para>
    /// </remarks>
    function  GetDisplayChecked: Boolean; virtual;
    /// <summary>
    ///   Changes the checked state: if there is a linked command, the command is changed
    ///   (so that other bars and menus bound to the same command follow).
    /// </summary>
    /// <param name="AValue">New checked state.</param>
    procedure SetDisplayChecked(AValue: Boolean); virtual;

    /// <summary>
    ///   Runtime state flags (Hot/Pressed/Checked/Disabled). Not published, runtime only.
    /// </summary>
    property State: TBarItemStates read FState write FState;

    /// <summary>
    ///   Item bounds rectangle as last rendered. Not published, runtime only.
    /// </summary>
    property Bounds: TRect read FBounds write FBounds;
  published
    /// <summary>
    ///   Horizontal alignment. The default is taLeftJustify.
    /// </summary>
    property Align: TAlignment read FAlign write SetAlign default taLeftJustify;

    /// <summary>
    ///   Caption set directly on the item. When empty, the caption of CommandName is used instead.
    /// </summary>
    property Caption: string read FCaption write SetCaption;

    /// <summary>
    ///   Name of the command to link.
    /// </summary>
    /// <remarks>
    ///   Resolution order is the scope of the form this item belongs to first, then the global fallback
    ///   (<c>FindNamedCommand</c>). Warning: looking only at the global singleton would resolve the same name to
    ///   different commands for an action (<c>TCommandAction</c>) and a toolbar.
    /// </remarks>
    property CommandName: string read FCommandName write SetCommandName;

    /// <summary>
    ///   Menu information identifier. When not empty, pressing this item calls
    ///   <c>TMenuManager.Instance.Click(MenuId, this item)</c>, and the menu information is passed to the handler.
    ///   It is the same value as <c>id</c> in the menu JSON.
    /// </summary>
    property MenuId: string read FMenuId write FMenuId;

    /// <summary>
    ///   Whether the item is enabled. When False it is disabled regardless of CommandName.
    /// </summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;

    /// <summary>
    ///   Accessibility name (UIA Name) that is not drawn on screen. It must be plain text.
    /// </summary>
    /// <remarks>
    ///   Normally the caption is the name, so leave it empty. Fill it when there is no caption, as for an
    ///   icon-only item.
    ///   <para>Warning: why <c>Hint</c> is not used as the name: <c>THintWindow</c> renders hints as HTML, so a
    ///   hint is a presentation string mixed with tags. A name must be plain text, and in UIA the proper place
    ///   for a tooltip is <c>HelpText</c>, not <c>Name</c>.</para>
    ///   <para>Warning: why it is not <c>Name</c>: the <see cref="Name"/> of this class is the identifier for
    ///   <c>Find()</c> searches.</para>
    ///   When empty, the caption, <c>Hint</c> and <c>Name</c> are used instead, in that order (keeps the earlier
    ///   behavior).
    /// </remarks>
    property AccessibleName: string read FAccessibleName write FAccessibleName;

    /// <summary>
    ///   Tooltip text. HTML tags can be used (<c>THintWindow</c> renders them).
    ///   For the accessibility name use <see cref="AccessibleName"/>.
    /// </summary>
    property Hint: string read FHint write SetHint;

    /// <summary>
    ///   Key string for showing the shortcut in the tooltip.
    /// </summary>
    property HintKey: string read FHintKey write SetHintKey;

    /// <summary>
    ///   Icon name set directly on the item. When empty, the icon of CommandName is used instead.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Icon index in the owning bar's <see cref="TCustomBar.Images"/> (-1 = not set).
    ///   When set it takes priority over <see cref="IconName"/>, the same as the common rule
    ///   <c>ItemIcon(Images, ImageIndex, IconName)</c>.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;

    /// <summary>
    ///   Vertical margin (pixels at 96 DPI). The default is 0.
    /// </summary>
    property MarginY: Integer read FMarginY write SetMarginY default 0;

    /// <summary>
    ///   Identifying name of the item. Used by Find().
    /// </summary>
    property Name: string read FName write SetName;

    /// <summary>
    ///   Arbitrary integer tag.
    /// </summary>
    property Tag: NativeInt read FTag write FTag default 0;

    /// <summary>
    ///   Whether it is shown. When False it is excluded from the layout.
    /// </summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>
    ///   Whether the item is folded away because there is not enough room. The bar decides it; users only read it.
    /// </summary>
    /// <remarks>
    ///   Warning: why it is kept apart from <see cref="Visible"/>: folding is a temporary state that the bar
    ///   decides again on every layout. Folding by changing Visible would overwrite the value the user set, so
    ///   widening the window would bring back items that had been hidden on purpose.
    /// </remarks>
    property Overflowed: Boolean read FOverflowed;

    /// <summary>
    ///   Fixed width (pixels at 96 DPI). If 0, it is calculated automatically with CalcWidth().
    /// </summary>
    property Width: Integer read FWidth write SetWidth default 0;
  end;

  /// <summary>
  ///   Collection of TBarItem.
  ///   Descendant classes pass the concrete ItemClass as a constructor argument.
  /// </summary>
  TBarItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TBarItem;
  public
    /// <summary>Returns the owner of the collection if it is a component. Otherwise returns <c>nil</c>.</summary>
    function GetBarOwner: TComponent;
  protected
    procedure Notify(Item: TCollectionItem; Action: TCollectionNotification); override;

    /// <summary>
    ///   Re-lays out and repaints the owning bar when an item property changes (Changed).
    ///   This makes the Changed called by setters such as Caption/Dimmed/Active show on screen at once.
    /// </summary>
    procedure Update(Item: TCollectionItem); override;
  public
    /// <summary>
    ///   Creates the collection.
    /// </summary>
    /// <param name="AOwner">Owning component (bar control)</param>
    /// <param name="AItemClass">Item class actually created</param>
    constructor Create(AOwner: TPersistent; AItemClass: TCollectionItemClass);

    /// <summary>
    ///   Finds an item by its Name property.
    /// </summary>
    /// <param name="AName">Name value of the item to find</param>
    /// <returns>The matching TBarItem. nil if there is none.</returns>
    function Find(const AName: string): TBarItem;

    /// <summary>Reads a bar item from the collection by a zero-based index.</summary>
    property Items[AIndex: Integer]: TBarItem read GetItem; default;
  end;

  /// <summary>
  ///   Bar control orientation
  /// </summary>
  TBarOrientation = (
    boHorizontal,
    boVertical
  );

  TCustomBar = class;

  /// <summary>
  ///   Group property for the bar's inner padding (Left/Top/Right/Bottom).
  ///   The values are delegated to GetPad/SetPad of the owning bar (TCustomBar) with an index (0 to 3).
  /// </summary>
  TBarPadding = class(TProperty)
  private
    FBar: TCustomBar;
    function  GetValue(AIndex: Integer): Integer;
    procedure SetValue(AIndex: Integer; AValue: Integer);
  public
    /// <summary>Creates it with the owning bar.</summary>
    /// <param name="ABar">Bar control that owns this padding group.</param>
    constructor Create(ABar: TCustomBar); reintroduce;
  published
    /// <summary>Left inner padding of the bar (96 DPI logical px, default 4 = the former EDGE_PAD).</summary>
    property Left: Integer index 0 read GetValue write SetValue default 4;
    /// <summary>
    ///   Top inner padding of the bar (96 DPI logical px, default 0).
    ///   Older layouts applied only MarginY on the cross axis, so the default 0 is backward compatible.
    ///   (Cross axis for a horizontal bar; on a vertical bar it becomes the margin at the start of the main axis.)
    /// </summary>
    property Top: Integer index 1 read GetValue write SetValue default 0;
    /// <summary>Right inner padding of the bar (96 DPI logical px, default 4 = the former EDGE_PAD).</summary>
    property Right: Integer index 2 read GetValue write SetValue default 4;
    /// <summary>
    ///   Bottom inner padding of the bar (96 DPI logical px, default 0).
    ///   Older layouts applied only MarginY on the cross axis, so the default 0 is backward compatible.
    ///   (Cross axis for a horizontal bar; on a vertical bar it becomes the margin at the end of the main axis.)
    /// </summary>
    property Bottom: Integer index 3 read GetValue write SetValue default 0;
  end;

  /// <summary>
  ///   Common abstract base control for toolbars and status bars.
  ///   Provides layout, hit testing, mouse state management and D2D painting.
  ///   Subclasses implement CreateItems and CalcWidth/PaintTo of each TBarItem.
  /// </summary>
  /// <summary>Reports the long hint of the item when the pointed item changes.</summary>
  /// <param name="ASender">The reporting bar.</param>
  /// <param name="AHint">The <c>Hint</c> of the pointed item. An empty string when nothing is pointed at.</param>
  /// <remarks>
  ///   Warning: this is for putting one line on a status bar. It is a different path from the tooltip
  ///   (<c>THintWindow</c>). A tooltip appears only when the mouse rests and is drawn as an HTML card, while this
  ///   notification comes immediately when the mouse merely passes, as a single line of text.
  /// </remarks>
  TBarLongHintEvent = procedure(ASender: TObject; const AHint: string) of object;

  /// <summary>Global notification that receives the long hint when a menu item is pointed at.</summary>
  /// <remarks>
  ///   Warning: why menus use a global and not an event: the drop-down window (<c>TPopupWindow</c>) is created on
  ///   demand by a free function (<c>ShowBarPopup</c>), and a submenu creates one of its own again.
  ///   Threading a callback through as an argument would surely miss some path, and the missed spot would show up
  ///   as "only one menu shows no description", which is hard to track down. There is only one menu chain on
  ///   screen anyway, and only one status bar receiving it.
  ///   Warning: an empty string arrives when nothing is pointed at; clear the panel then.
  /// </remarks>
  TBarLongHintNotify = reference to procedure(const AHint: string);


  /// <summary>Common abstract control that handles item layout, D2D drawing and item hit testing by mouse position
    /// for toolbars and status bars.</summary>
  TCustomBar = class(TBorderedControl)
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
  private
    FItems: TBarItems;
    FItemSpacing: Integer;
    FLayoutDirty: Boolean;
    FOrientation: TBarOrientation;
    FHotItem: TBarItem;
    FPadBottom: Integer;
    FImagesLink: TImageListLink;
    FPadding: TBarPadding;
    FPadLeft: Integer;
    FPadRight: Integer;
    FPadTop: Integer;
    FPressedItem: TBarItem;
    FShowFocusRect: Boolean;
    FStretchToParent: Boolean;

    FOnLongHint: TBarLongHintEvent;

    function  GetPad(AIndex: Integer): Integer;
    procedure SetItemSpacing(AValue: Integer);
    procedure SetShowFocusRect(AValue: Boolean);
    procedure SetOrientation(AValue: TBarOrientation);
    procedure SetStretchToParent(AValue: Boolean);
    procedure SetPad(AIndex: Integer; AValue: Integer);
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    { the list, or what is in it, is another: the items' widths and the children that draw from it }
    procedure ImagesLinkChanged(ASender: TObject);
  protected
    { Warning: the item that has keyboard focus. It is protected because a descendant (toolbar) moves it with the
      arrow keys. Its meaning differs from mouse hover (FHotItem): hover means "being pointed at", focus means
      "this runs when Enter is pressed". }
    FFocusItem: TBarItem;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>The item (button or panel) at that point while designing.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    { Warning: the only place that changes the pointed item. MouseMove, MouseUp and CMMouseLeave call this instead
      of touching FHotItem themselves: writing the same logic three times is bound to make them diverge. }
    procedure SetHotItem(AItem: TBarItem);
    /// <summary>Reports that the pointed item has changed (long hint).</summary>
    /// <param name="AItem">The item pointed at now. <c>nil</c> if none.</param>
    procedure DoLongHint(AItem: TBarItem); virtual;
    /// <summary>
    ///   Called when an item is removed from the collection (deleted or extracted). The default implementation
    ///   clears the FHotItem/FPressedItem references. A subclass overrides it to clear its own state that refers to
    ///   the removed item (for example the target of an editing overlay), and must call inherited.
    /// </summary>
    /// <param name="AItem">The item being removed</param>
    procedure ItemRemoved(AItem: TBarItem); virtual;

    /// <summary>
    ///   Collection factory in which a subclass decides the concrete item class.
    /// </summary>
    /// <returns>The created TBarItems instance</returns>
    function  CreateItems: TBarItems; virtual; abstract;

    /// <summary>
    ///   Calculates the item Bounds using the D2D canvas.
    ///   Handles horizontal/vertical orientation, left/right alignment, MarginY and AutoWidth together.
    /// </summary>
    /// <param name="AD2D">D2D canvas used to calculate widths</param>
    function  GetImages: TImageList;
    procedure SetImages(AValue: TImageList);
    procedure DoItemLayout(AD2D: TD2DCanvas); virtual;



    /// <summary>
    ///   Extra margin added at the start of the layout (leading side of the main axis, 96 DPI logical px).
    ///   The default is 0. Toolbars and the like override it to give a margin before the first item (Indent).
    /// </summary>
    function  GetContentIndent: Integer; virtual;

    /// <summary>
    ///   Returns whether an item is an AutoWidth item (fills the remaining space).
    ///   The default is False. The status bar overrides it to handle AutoWidth panels.
    /// </summary>
    /// <param name="AItem">Item to check</param>
    /// <returns>True if AutoWidth</returns>
    function  ItemAutoWidth(const AItem: TBarItem): Boolean; virtual;

    /// <summary>
    ///   Whether an item takes up room on screen. Layout, drawing and hit testing all filter with this.
    /// </summary>
    /// <remarks>
    ///   Items the user hid (<c>Visible</c>=False) and items folded for lack of room (<c>Overflowed</c>) are judged
    ///   in one place: if five separate <c>Visible</c> checks went their own ways, a folded item would drop out of
    ///   the layout but stay in hit testing.
    /// </remarks>
    function  ItemShown(const AItem: TBarItem): Boolean;

    /// <summary>
    ///   Sets the folded state of an item. Only the bar itself calls it.
    /// </summary>
    /// <remarks>
    ///   Warning: the field is private to <c>TBarItem</c>, so a descendant bar in another unit (for example the
    ///   toolbar) cannot touch it directly. This method, in the same unit, sets it on their behalf.
    /// </remarks>
    procedure SetItemOverflowed(const AItem: TBarItem; AValue: Boolean);

    /// <summary>
    ///   Returns the Visible item at the given coordinates.
    /// </summary>
    /// <param name="AX">X coordinate relative to the control</param>
    /// <param name="AY">Y coordinate relative to the control</param>
    /// <returns>The item. nil if there is none.</returns>
    function  FindItemAt(AX, AY: Integer): TBarItem;

    /// <summary>Reports the <c>Hint</c> of the item when the pointed item changes.
    ///   It is for putting one line on a status bar.</summary>
    /// <remarks>
    ///   Warning: it comes even when the mouse merely passes over; it does not wait for a rest as a tooltip does.
    ///   An empty string arrives when nothing is pointed at any more; clear the panel then.
    ///   Warning: always fill <c>Hint</c> for an icon-only button; it is its only description.
    /// </remarks>
    property OnLongHint: TBarLongHintEvent read FOnLongHint write FOnLongHint;

    /// <summary>
    ///   Handles an item click. When CommandName is set, TCommandManager.Execute is called.
    ///   A subclass overrides it and calls inherited to do additional processing.
    /// </summary>
    /// <param name="AItem">The clicked item</param>
    procedure DispatchClick(const AItem: TBarItem); virtual;

    /// <summary>The background color the bar actually paints; transparent children on it use it as their own
    /// background.</summary>
    /// <returns>The color given by the sheet, or <c>tab.bar</c> if none.</returns>
    /// <remarks>Warning: it must use the same expression as <see cref="Paint"/>. If they differ, check boxes and
    ///   labels on the bar show up as squares of another color.</remarks>
    function  PaintedBgColor: TColor; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintBarD2D(ACanvas: TD2DCanvas);
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure Resize; override;

    /// <summary>
    ///   Invalidates the layout when the DPI changes.
    /// </summary>
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Whether to mark the item with keyboard focus with a dotted line. The default is <c>False</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: it is off by default. An item already brightens its background on mouse over, so it is clear what
    ///   is pointed at, and a dotted line on top of that stays after a single use and looks cluttered.
    ///   <para>Turn it on for screens used with the keyboard only.</para>
    ///   <para>Warning: here it is <c>public</c>; the descendant class (<c>TToolBar</c>) raises it to
    ///   <c>published</c>. Raising it in the ancestor would make it appear on every bar that uses this ancestor at
    ///   once, and whether that is right is for each descendant to decide.</para>
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect write SetShowFocusRect default False;

    /// <summary>
    ///   Invalidates the layout. DoItemLayout runs again at the next Paint.
    ///   (public, like the former TToolBar.InvalidateLayout: consumer code calls it directly)
    /// </summary>
    procedure InvalidateLayout;
    /// <summary>Measures the item widths again when the font or scale changes.</summary>
    /// <remarks>
    ///   Warning: an item width is a value cached after measuring the text. If it is left as it is when the font
    ///   later grows, captions are cut off with an ellipsis (…). Short items look fine because the margin absorbs
    ///   the difference, so it shows only on long items.
    /// </remarks>
    procedure MetricsChanged; override;

    /// <summary>
    ///   Collection of bar items
    /// </summary>
    property Items: TBarItems read FItems;

    /// <summary>
    ///   Bar orientation (horizontal/vertical). Changing it recalculates the layout.
    /// </summary>
    property Orientation: TBarOrientation read FOrientation write SetOrientation;

    /// <summary>Default spacing between items (96 DPI logical px, default 2). A uniform spacing separate from
/// spacers.</summary>
    property ItemSpacing: Integer read FItemSpacing write SetItemSpacing default 2;

    /// <summary>
    ///   Stretches the bar to the end of the parent area (width for a horizontal bar, height for a vertical bar).
    ///   The default is False.
    /// </summary>
    /// <remarks>
    ///   <para>The margin at the end is kept the same as the margin at the start: if a horizontal bar is at
    ///   Left=12, 12 remains on the right as well. This keeps the left and right from looking uneven.</para>
    ///
    ///   <para>Warning: <c>Anchors</c> are set too, so that later changes of the parent size are followed.
    ///   Anchors alone do not give the right size at the moment it is turned on (anchors apply only the change),
    ///   so the size is fitted directly once when it is turned on.</para>
    ///
    ///   <para>If there are more items than the bar can hold, the overflowing items are simply cut off:
    ///   this option only widens the room, it does not fold them.</para>
    /// </remarks>
    property StretchToParent: Boolean read FStretchToParent write SetStretchToParent default False;

    /// <summary>
    ///   Image list that supplies item icons. When set, icons are looked up by the item's
    ///   <see cref="TBarItem.ImageIndex"/>; when there is none or it is -1, it falls back to
    ///   <see cref="TBarItem.IconName"/> (global SVG registry).
    ///   Warning: it is on <c>TCustomBar</c>, so toolbars, menu bars and status bars all get it.
    /// </summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>Inner padding on the four sides of the bar applied to item layout (96 DPI logical pixels).
/// Changing the padding recalculates the layout.</summary>
    property Padding: TBarPadding read FPadding;
  end;

/// <summary>Turns a hint into a single line of plain text to put on a status bar.</summary>
/// <param name="AHint">The <c>Hint</c> of an item. Any format is accepted.</param>
/// <returns>One line without tags. An empty string if there is nothing to show.</returns>
/// <remarks>
///   There are two ways of writing hints in the repository, and both are "a short one + a long one":
///   <list type="bullet">
///     <item>VCL convention: <c>'short hint|long hint'</c></item>
///     <item>SC card hint: <c>'&lt;html&gt;title&lt;hr&gt;description'</c> (used by toolbars and palettes)</item>
///   </list>
///   Warning: in both, the latter part is the long description, so they are handled together here. That way
///   card hints already written show up on the status bar without changing their content.
///   Warning: leaving tags would show <c>&lt;br&gt;</c> as text on the status bar. Line break tags are turned into
///   spaces and the rest are removed: a status bar is a single line.
/// </remarks>
function LongHintText(const AHint: string): string;

/// <summary>
///   Copies all published properties of <c>ASource</c> to <c>ADest</c>.
///   Collections (sub-items) are copied recursively with the collection's <c>Assign</c>; for other object
///   properties (actions and the like) only the reference is moved.
/// </summary>
/// <param name="ADest">Receiver.</param>
/// <param name="ASource">Giver. Only properties with the same name and type are picked and moved.</param>
/// <remarks>
///   Warning: fields are not listed by hand. A list silently goes stale as properties are added, and one that is
///   left out shows up as "copied, but just that value differs", which is hard to track down. The published set
///   is the same as the set the <c>.dfm</c> stores, so everything that is saved is copied.
///   Warning: what exists only in <c>public</c> (anonymous method handlers such as <c>OnExecute</c>) is not
///   included; a class that needs it moves it in its own <c>Assign</c>.
/// </remarks>
procedure CopyPublished(ADest, ASource: TPersistent);

var
  /// <summary>Global notification of menu long hints. The app attaches it once (nothing happens if <c>nil</c>).
/// </summary>
  /// <remarks>Warning: keep the <c>var</c> outside the type block. Putting it inside ends the type section there,
  ///   and the forward declaration and the full declaration of <c>TCustomBar</c> end up in different sections
  ///   (E2086/E2004). </remarks>
  BarLongHintNotify: TBarLongHintNotify = nil;

resourcestring
  SBarBaseCommandNotFoundClickIgnoredFormat = '명령 "%s" 를 찾지 못해 항목 "%s" 클릭이 무시되었습니다';

implementation

{$REGION 'uses'}
uses
  Vcl.Style,
  System.Lang;
{$ENDREGION}

{$REGION 'CopyPublished'}
function LongHintText(const AHint: string): string;
begin
  Result := GetLongHint(AHint);

  { 카드 힌트는 <hr> 뒤가 설명이다. 없으면 전체가 설명이다. }
  var LPos := Pos('<hr', LowerCase(Result));
  if LPos > 0 then
  begin
    var LEnd := Pos('>', Result, LPos);
    if LEnd > 0 then
    begin
      Result := Copy(Result, LEnd + 1, MaxInt);
    end;
  end;

  { 줄바꿈 태그는 공백으로 — 상태 표시줄은 한 줄이다. }
  Result := StringReplace(Result, '<br>', ' ', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '<br/>', ' ', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '<br />', ' ', [rfReplaceAll, rfIgnoreCase]);

  { 나머지 태그를 걷는다. }
  var LOut := '';
  var LDepth := 0;
  for var I := 1 to Length(Result) do
  begin
    if Result[I] = '<' then
    begin
      Inc(LDepth);
      Continue;
    end;

    if Result[I] = '>' then
    begin
      if LDepth > 0 then
      begin
        Dec(LDepth);
      end;

      Continue;
    end;

    if LDepth = 0 then
    begin
      LOut := LOut + Result[I];
    end;
  end;

  Result := Trim(LOut);
end;

procedure CopyPublished(ADest, ASource: TPersistent);
begin
  if not (Assigned(ADest) and Assigned(ASource)) then
  begin
    Exit;
  end;

  var LCount := GetTypeData(ASource.ClassInfo)^.PropCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LList: PPropList;
  GetMem(LList, LCount * SizeOf(Pointer));
  try
    GetPropInfos(ASource.ClassInfo, LList);

    for var I := 0 to LCount - 1 do
    begin
      var LSrcProp := LList^[I];

      // 읽을 수 없으면 옮길 것이 없다(읽기 전용 계산 프로퍼티 등).
      if not Assigned(LSrcProp^.GetProc) then
      begin
        Continue;
      end;

      { 주의: <b>stored 지정자를 그대로 따른다.</b> 게터가 늘 자기 값을 돌려주는 것은
        아니다 — 바 항목의 Caption·Enabled·Checked·Shortcut 은 연결된 액션이나 명령의
        값을 대신 돌려주고, stored 는 바로 그 경우를 걸러내려고 있는 것이다. 이것을
        건너뛰고 게터 값을 옮기면 <b>남의 값이 복사본의 자기 값으로 굳어</b> 이후
        원본이 바뀌어도 따라오지 않는다(액션 캡션을 복사한 메뉴의 캡션이 멈춘다).

        결국 이 루틴의 계약은 "<c>.dfm</c> 이 저장하는 것을 그대로 옮긴다" 이고,
        저장 여부를 정하는 것은 stored 다. 같은 판정을 쓰면 둘이 어긋날 수 없다. }
      if not IsStoredProp(ASource, LSrcProp) then
      begin
        Continue;
      end;

      // 받는 쪽에 같은 이름·형이 없으면 건너뛴다 — 클래스가 달라도 겹치는 것만 옮긴다.
      var LDstProp := GetPropInfo(ADest.ClassInfo, string(LSrcProp^.Name), [LSrcProp^.PropType.Kind]);
      if not (Assigned(LDstProp) and Assigned(LDstProp^.SetProc)) then
      begin
        Continue;
      end;

      case LSrcProp^.PropType.Kind of
        tkClass:
          begin
            var LObj := GetObjectProp(ASource, LSrcProp);

            { 컬렉션(하위 항목)은 <b>참조를 옮기면 안 된다</b> — 두 메뉴가 같은 항목
              목록을 가리키게 되어 한쪽을 지우면 다른 쪽이 무너진다. 그 컬렉션의
              Assign 으로 <b>내용</b>을 복사한다(항목마다 다시 이 루틴을 탄다). }
            if LObj is TCollection then
            begin
              var LDstObj := GetObjectProp(ADest, LDstProp);
              if LDstObj is TCollection then
              begin
                TCollection(LDstObj).Assign(TCollection(LObj));
              end;
            end
            else
            begin
              { 액션·컨트롤 같은 외부 객체는 <b>참조만</b> 옮긴다 — 복제하면 원본과
                따로 놀아 상태가 갈린다. }
              SetObjectProp(ADest, LDstProp, LObj);
            end;
          end;

        tkMethod:
          begin
            SetMethodProp(ADest, LDstProp, GetMethodProp(ASource, LSrcProp));
          end;
      else
        SetPropValue(ADest, LDstProp, GetPropValue(ASource, LSrcProp));
      end;
    end;
  finally
    FreeMem(LList);
  end;
end;
{$ENDREGION}

{$REGION 'TBarItem'}
procedure TBarItem.Assign(ASource: TPersistent);
begin
  if ASource is TBarItem then
  begin
    CopyPublished(Self, ASource);
    Exit;
  end;

  inherited;
end;

constructor TBarItem.Create(ACollection: TCollection);
begin
  inherited;

  FAlign := taLeftJustify;
  FEnabled := True;
  FImageIndex := -1;   { 미지정 — IconName 폴백을 쓴다 }
  FVisible := True;
  FWidth := 0;
  FMarginY := 0;
end;

function TBarItem.GetDisplayCaption: string;
begin
  if FCaption <> '' then
  begin
    Exit(FCaption);
  end;

  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Caption);
  end;

  Result := '';
end;

function TBarItem.ResolveCommand: TCommand;
begin
  Result := nil;

  if FCommandName = '' then
  begin
    Exit;
  end;

  { 컬렉션의 소유자(= 바 컨트롤)에서 출발해 Owner 사슬을 거슬러 올라간다.
    주의: 소유자를 못 얻으면 전역만 본다 — 디자인타임·폼 스트리밍 중에는 사슬이 아직 없다. }
  var LOwner: TComponent := nil;
  if Collection is TBarItems then
  begin
    LOwner := TBarItems(Collection).GetBarOwner;
  end;

  Result := FindNamedCommand(LOwner, FCommandName);
end;

function TBarItem.GetDisplayVisible: Boolean;
begin
  if not FVisible then
  begin
    Exit(False);
  end;

  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Visible);
  end;

  Result := True;
end;

function TBarItem.GetDisplayIcon: string;
begin
  if FIconName <> '' then
  begin
    Exit(FIconName);
  end;

  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.IconName);
  end;

  Result := ActionIconName;
end;

function TBarItem.ActionIconName: string;
begin
  Result := '';
end;

function TBarItem.HasExecutableTarget: Boolean;
begin
  { 베이스에는 클릭 핸들러가 없다 — 명령이 해석되는지만 본다.
    (인자 없는 함수는 Assigned 에 직접 넣을 수 없다 — 함수 포인터로 해석된다) }
  var LCmd := ResolveCommand;
  Result := Assigned(LCmd) or (FMenuId <> '');
end;

procedure TBarItem.NotifyMenuClick;
begin
  if FMenuId <> '' then
  begin
    var LId := FMenuId;
    TMenuManager.Instance.Click(LId, Self);
  end;
end;

function TBarItem.GetDisplayEnabled: Boolean;
begin
  if not FEnabled then
  begin
    Exit(False);
  end;

  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Enabled);
  end;

  { 주의: 명령을 못 찾았다 — 그대로 True 를 돌려주면 오타 난 CommandName 이 오히려
    "활성"으로 그려진다(눌러도 아무 일 없는 버튼). 정책이 켜져 있으면 정직하게 회색으로.
    디자인타임은 제외 — 디자이너에서 전부 회색이면 작업할 수 없다. }
  if AutoDisableDeadItems and not IsDesigning and not HasExecutableTarget then
  begin
    Exit(False);
  end;

  Result := True;
end;

function TBarItem.IsDesigning: Boolean;
begin
  Result := False;

  if not (Collection is TBarItems) then
  begin
    Exit;
  end;

  var LOwner := TBarItems(Collection).GetBarOwner;
  Result := Assigned(LOwner) and (csDesigning in LOwner.ComponentState);
end;

function TBarItem.GetDisplayChecked: Boolean;
begin
  { 베이스 아이템에는 체크 개념이 없다 — 명령이 있으면 그것만 본다.
    자체 상태를 가진 파생(TToolItem)이 오버라이드해 폴백을 채운다. }
  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Checked);
  end;

  Result := False;
end;

procedure TBarItem.SetDisplayChecked(AValue: Boolean);
begin
  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    LCmd.Checked := AValue;
  end;
end;

procedure TBarItem.SetAlign(AValue: TAlignment);
begin
  if FAlign <> AValue then
  begin
    FAlign := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetCommandName(const AValue: string);
begin
  if FCommandName <> AValue then
  begin
    FCommandName := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;

    { 주의: 형제(Caption·Enabled·Visible)는 모두 Changed 를 부르는데 이것만 필드 직접이었다 —
      아이콘을 코드로 바꾸면 <b>값만 바뀌고 화면은 그대로</b>였다. }
    Changed(False);
  end;
end;

procedure TBarItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetHint(const AValue: string);
begin
  if FHint <> AValue then
  begin
    FHint := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetHintKey(const AValue: string);
begin
  if FHintKey <> AValue then
  begin
    FHintKey := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetMarginY(AValue: Integer);
begin
  if FMarginY <> AValue then
  begin
    FMarginY := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetName(const AValue: string);
begin
  if FName <> AValue then
  begin
    FName := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetWidth(AValue: Integer);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TBarItems'}

constructor TBarItems.Create(AOwner: TPersistent; AItemClass: TCollectionItemClass);
begin
  inherited Create(AOwner, AItemClass);
end;

function TBarItems.Find(const AName: string): TBarItem;
begin
  Result := nil;

  for var I := 0 to Count - 1 do
  begin
    var LItem := GetItem(I);

    if SameText(LItem.Name, AName) then
    begin
      Exit(LItem);
    end;
  end;
end;

function TBarItems.GetBarOwner: TComponent;
begin
  Result := nil;

  if GetOwner is TComponent then
  begin
    Result := TComponent(GetOwner);
  end;
end;

function TBarItems.GetItem(AIndex: Integer): TBarItem;
begin
  Result := inherited Items[AIndex] as TBarItem;
end;

procedure TBarItems.Notify(Item: TCollectionItem; Action: TCollectionNotification);
begin
  inherited;

  // 아이템 제거/삭제 시 소유 바의 캐시 포인터(FHotItem/FPressedItem)를 무효화한다.
  // (OnClick 핸들러가 자기 아이템을 삭제하는 등으로 이후 stale 포인터 역참조 UAF 방지)
  if Action in [cnExtracting, cnDeleting] then
  begin
    if GetOwner is TCustomBar then
    begin
      TCustomBar(GetOwner).ItemRemoved(TBarItem(Item));
    end;
  end;
end;

procedure TBarItems.Update(Item: TCollectionItem);
begin
  inherited;

  // Caption/Dimmed 등 세터의 Changed 호출을 바 리페인트로 연결. Text 폭 변화 대비
  // 레이아웃도 갱신(고정폭 패널은 사실상 리페인트만 수행).
  if GetOwner is TCustomBar then
  begin
    TCustomBar(GetOwner).InvalidateLayout;
  end;
end;

{$ENDREGION}

{$REGION 'TBarPadding'}

constructor TBarPadding.Create(ABar: TCustomBar);
begin
  inherited Create(ABar);

  FBar := ABar;
end;

function TBarPadding.GetValue(AIndex: Integer): Integer;
begin
  Result := FBar.GetPad(AIndex);
end;

procedure TBarPadding.SetValue(AIndex: Integer; AValue: Integer);
begin
  FBar.SetPad(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TCustomBar'}

function TCustomBar.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TCustomBar.Create(AOwner: TComponent);
begin
  inherited;

  FItems := CreateItems;
  FLayoutDirty := True;
  FOrientation := boHorizontal;
  FFocusItem := nil;
  FHotItem := nil;
  FPressedItem := nil;

  // 기본값 = 구버전 하드코딩값과 하위 호환: 주축(가로 바 기준 Left/Right) = 구 EDGE_PAD(4),
  // 아이템 간격 = 구 ITEM_GAP(2). 교차축(Top/Bottom)은 구버전이 MarginY 만 적용했으므로 0.
  FItemSpacing := 2;
  FPadLeft := 4;
  FPadTop := 0;
  FPadRight := 4;
  FPadBottom := 0;

  FImagesLink := TImageListLink.Create(Self);
  FImagesLink.OnChange := ImagesLinkChanged;
  FPadding := TBarPadding.Create(Self);
end;

procedure TCustomBar.ItemRemoved(AItem: TBarItem);
begin
  if FFocusItem = AItem then
  begin
    { 주의: 해제되는 항목을 포커스로 들고 있으면 다음 그리기에서 해제된 메모리를 읽는다. }
    FFocusItem := nil;
  end;

  if FHotItem = AItem then
  begin
    { 주의: SetHotItem 을 쓰지 않는다 — 그것은 이전 항목의 FState 를 만지는데 여기서는
      그 항목이 사라지는 중이다. 필드만 끊고 <b>알림은 따로</b> 낸다(상태 표시줄에
      없어진 항목의 설명이 남아 있지 않도록). }
    FHotItem := nil;
    DoLongHint(nil);
  end;

  if FPressedItem = AItem then
  begin
    FPressedItem := nil;
  end;
end;

destructor TCustomBar.Destroy;
begin
  FreeAndNil(FImagesLink);
  FreeAndNil(FPadding);
  FreeAndNil(FItems);

  inherited;
end;

procedure TCustomBar.SetOrientation(AValue: TBarOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    InvalidateLayout;
  end;
end;

procedure TCustomBar.SetStretchToParent(AValue: Boolean);
begin
  if FStretchToParent = AValue then
  begin
    Exit;
  end;

  FStretchToParent := AValue;

  if not FStretchToParent then
  begin
    Align := alNone;
    AlignWithMargins := False;

    Exit;
  end;

  { 주의: VCL 의 <c>Align</c> + <c>Margins</c> 를 그대로 쓴다. 앵커로 폭을 따라가게 해 봤더니,
    부모가 아주 잠깐 좁아지는 순간(프레임을 붙이고 레이아웃이 잡히기 전 같은)에 폭이 0 까지
    눌리고 VCL 이 그 0 을 새 기준으로 기억해 <b>부모가 넓어져도 되돌아오지 않았다</b> —
    툴바가 화면에서 통째로 사라졌다. Align 은 매 배치마다 부모 크기에서 다시 계산하므로
    그런 어긋남이 없고, 붙는 시점도 VCL 이 알아서 맞춘다. }
  AlignWithMargins := True;

  { 여백은 <b>지금 놓인 자리</b>에서 가져온다 — 디자인 타임에 잡아 둔 간격을 그대로 지킨다. }
  if FOrientation <> boVertical then
  begin
    Margins.Left := Left;
    Margins.Right := Left;
    Margins.Top := Top;
    Margins.Bottom := 0;
    Align := alTop;
  end
  else
  begin
    Margins.Left := Left;
    Margins.Right := 0;
    Margins.Top := Top;
    Margins.Bottom := Top;
    Align := alLeft;
  end;
end;

procedure TCustomBar.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect <> AValue then
  begin
    FShowFocusRect := AValue;

    Invalidate;
  end;
end;

procedure TCustomBar.SetItemSpacing(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FItemSpacing <> AValue then
  begin
    FItemSpacing := AValue;
    InvalidateLayout;
  end;
end;

function TCustomBar.GetPad(AIndex: Integer): Integer;
begin
  case AIndex of
    0: Result := FPadLeft;
    1: Result := FPadTop;
    2: Result := FPadRight;
  else
    Result := FPadBottom;
  end;
end;

procedure TCustomBar.SetPad(AIndex: Integer; AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  case AIndex of
    0: if FPadLeft <> AValue then
       begin
         FPadLeft := AValue;
         InvalidateLayout;
       end;
    1: if FPadTop <> AValue then
       begin
         FPadTop := AValue;
         InvalidateLayout;
       end;
    2: if FPadRight <> AValue then
       begin
         FPadRight := AValue;
         InvalidateLayout;
       end;
    3: if FPadBottom <> AValue then
       begin
         FPadBottom := AValue;
         InvalidateLayout;
       end;
  end;
end;

procedure TCustomBar.MetricsChanged;
begin
  InvalidateLayout;

  inherited;
end;

procedure TCustomBar.InvalidateLayout;
begin
  FLayoutDirty := True;
  Invalidate;
end;

function TCustomBar.ItemAutoWidth(const AItem: TBarItem): Boolean;
begin
  // 기본값 False — 상태바가 override하여 AutoWidth 패널을 처리함
  Result := False;
end;

function TCustomBar.ItemShown(const AItem: TBarItem): Boolean;
begin
  Result := AItem.GetDisplayVisible and not AItem.FOverflowed;
end;

procedure TCustomBar.SetItemOverflowed(const AItem: TBarItem; AValue: Boolean);
begin
  if Assigned(AItem) then
  begin
    AItem.FOverflowed := AValue;
  end;
end;

function TCustomBar.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := FindItemAt(AX, AY);
end;

function TCustomBar.FindItemAt(AX, AY: Integer): TBarItem;
begin
  Result := nil;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];

    if not ItemShown(LItem) then
    begin
      Continue;
    end;

    if PtInRect(LItem.Bounds, Point(AX, AY)) then
    begin
      Exit(LItem);
    end;
  end;
end;

function TCustomBar.GetContentIndent: Integer;
begin
  Result := 0;
end;

procedure TCustomBar.DoItemLayout(AD2D: TD2DCanvas);
var
  LHorz: Boolean;
  LGap: Integer;
  LPadStart: Integer;
  LPadEnd: Integer;
  LCrossNear: Integer;
  LCrossFar: Integer;
  LMainSize: Integer;
  LCrossSize: Integer;
  LItem: TBarItem;
  LSize: Integer;
  LFixedFwd: Integer;
  LFixedRight: Integer;
  LVisTotal: Integer;
  LSpringCount: Integer;
  LSpringTotal: Integer;
  LSpringSize: Integer;
  LSpringRem: Integer;
  LPos: Integer;
  LEndPos: Integer;

  // 아이템 주축 크기: Width>0 이면 고정(DPI 스케일), 아니면 CalcWidth.
  function ItemMainSize(AItem: TBarItem): Integer;
  begin
    if AItem.FWidth > 0 then
      Result := MulDiv(AItem.FWidth, CurrentPPI, 96)
    else
      Result := AItem.CalcWidth(AD2D);
  end;

  // 주축 위치·크기 + 교차축(패딩+MarginY) 으로 Bounds 를 방향에 맞게 구성.
  procedure PlaceItem(AItem: TBarItem; AMainStart, AMainSize: Integer);
  var
    LMargin: Integer;
    LCrN: Integer;
    LCrF: Integer;
  begin
    LMargin := MulDiv(AItem.FMarginY, CurrentPPI, 96);
    LCrN := LCrossNear + LMargin;
    LCrF := LCrossSize - LCrossFar - LMargin;

    if LHorz then
      AItem.Bounds := Rect(AMainStart, LCrN, AMainStart + AMainSize, LCrF)
    else
      AItem.Bounds := Rect(LCrN, AMainStart, LCrF, AMainStart + AMainSize);
  end;

begin
  FLayoutDirty := False;

  { 주의: <b>재는 폰트를 여기서 세운다 — 부르는 길이 여럿이다.</b> Paint 만 세워 두면
    UpdateLayout(BeginD2DPaint 로 직접 배치) 같은 다른 길이 <b>폰트 없이</b> 재고,
    그렇게 잡힌 폭은 다음 Paint 에서 그대로 쓰인다(FLayoutDirty 가 이미 내려가 있어
    다시 재지 않는다). 그러면 TextWidth 가 0 을 돌려 항목이 패딩 폭으로만 잡히고
    화면에는 빈 칸만 남는다. }
  if Assigned(AD2D) then
  begin
    AD2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  end;

  LHorz := FOrientation <> boVertical;
  LGap := MulDiv(FItemSpacing, CurrentPPI, 96);

  // 패딩을 주축(시작/끝)·교차축(near/far)으로 매핑 — 방향에 따라 회전.
  // 주축 leading 에 추가 여백(Indent) — 첫 아이템 앞을 띄운다. LPadStart 에 포함시켜
  // 스프링 잔여공간·정방향 시작 위치가 일관되게 반영되도록 한다.
  var LIndent := GetContentIndent;
  if LHorz then
  begin
    LMainSize := ClientWidth;
    LCrossSize := ClientHeight;
    LPadStart := MulDiv(FPadLeft + LIndent, CurrentPPI, 96);
    LPadEnd := MulDiv(FPadRight, CurrentPPI, 96);
    LCrossNear := MulDiv(FPadTop, CurrentPPI, 96);
    LCrossFar := MulDiv(FPadBottom, CurrentPPI, 96);
  end
  else
  begin
    LMainSize := ClientHeight;
    LCrossSize := ClientWidth;
    LPadStart := MulDiv(FPadTop + LIndent, CurrentPPI, 96);
    LPadEnd := MulDiv(FPadBottom, CurrentPPI, 96);
    LCrossNear := MulDiv(FPadLeft, CurrentPPI, 96);
    LCrossFar := MulDiv(FPadRight, CurrentPPI, 96);
  end;

  // 1) 측정 — 고정 크기 합(정방향/우측), 스프링(가변 스페이서) 수, 가시 아이템 수.
  LFixedFwd := 0;
  LFixedRight := 0;
  LSpringCount := 0;
  LVisTotal := 0;

  for var I := 0 to FItems.Count - 1 do
  begin
    LItem := FItems[I];
    if not ItemShown(LItem) then
      Continue;

    Inc(LVisTotal);

    if ItemAutoWidth(LItem) then
      Inc(LSpringCount)
    else
    if LItem.Align = taRightJustify then
      Inc(LFixedRight, ItemMainSize(LItem))
    else
      Inc(LFixedFwd, ItemMainSize(LItem));
  end;

  // 스프링에 분배할 잔여 공간 = 전체 - 패딩 - 고정합 - 균일간격. 스프링이 이 공간을 균등 분배.
  LSpringTotal := LMainSize - LPadStart - LPadEnd - LFixedFwd - LFixedRight;
  if LVisTotal > 1 then
    Dec(LSpringTotal, LGap * (LVisTotal - 1));
  if LSpringTotal < 0 then
    LSpringTotal := 0;

  if LSpringCount > 0 then
  begin
    LSpringSize := LSpringTotal div LSpringCount;
    LSpringRem := LSpringTotal mod LSpringCount;   // 나머지 px 는 먼저 배치되는 스프링(우측 그룹 → 정방향 순)부터 1px 씩 분배
  end
  else
  begin
    LSpringSize := 0;
    LSpringRem := 0;
  end;

  // 2) 우측/하단 정렬(taRightJustify) 아이템 — 끝에서 역순 배치.
  //    스프링(AutoWidth)도 Align=taRightJustify 면 구버전과 동일하게 우측 그룹에 배치한다.
  //    우측 그룹의 스프링은 잔여 공간 몫을 받아, 컬렉션 순서상 자기보다 앞의
  //    우측 아이템들을 정방향 그룹 쪽으로 밀어낸다 (그룹 내 분리자 시맨틱).
  LEndPos := LMainSize - LPadEnd;
  for var I := FItems.Count - 1 downto 0 do
  begin
    LItem := FItems[I];
    if (not ItemShown(LItem)) or (LItem.Align <> taRightJustify) then
      Continue;

    if ItemAutoWidth(LItem) then
    begin
      LSize := LSpringSize;

      if LSpringRem > 0 then
      begin
        Inc(LSize);
        Dec(LSpringRem);
      end;
    end
    else
    begin
      LSize := ItemMainSize(LItem);
    end;

    Dec(LEndPos, LSize);
    PlaceItem(LItem, LEndPos, LSize);
    Dec(LEndPos, LGap);
  end;

  // 3) 정방향(기본 정렬 + 스프링) 아이템 — 시작에서 순서대로 배치.
  LPos := LPadStart;
  for var I := 0 to FItems.Count - 1 do
  begin
    LItem := FItems[I];
    if not ItemShown(LItem) then
      Continue;

    if LItem.Align = taRightJustify then
    begin
      Continue;   // 우측 그룹(스프링 포함)은 2)에서 처리
    end;

    if ItemAutoWidth(LItem) then
    begin
      LSize := LSpringSize;
      if LSpringRem > 0 then
      begin
        Inc(LSize);
        Dec(LSpringRem);
      end;
    end
    else
      LSize := ItemMainSize(LItem);

    PlaceItem(LItem, LPos, LSize);
    Inc(LPos, LSize + LGap);
  end;
end;

procedure TCustomBar.DispatchClick(const AItem: TBarItem);
begin
  if AItem.CommandName <> '' then
  begin
    var LCmd := AItem.ResolveCommand;
    if Assigned(LCmd) then
    begin
      { 누른 아이템을 호출자로 밝힌다 — 같은 명령을 여러 바·메뉴에 걸었을 때
        핸들러가 출처를 구분할 수 있다(TCommand.Invoker / OnExecuteSender). }
      LCmd.Execute(nil, AItem);
    end
    else
    begin
      { 주의: 조용히 삼키지 않는다 — 이름 오타·미등록·스코프 밖이면 클릭이 아무 일도 하지
        않는다 — 로그가 없으면 "버튼이 죽었다"로만 보인다. 클릭 시점에만
        남기므로(렌더 경로 아님) 오탐도 로그 폭주도 없다. }
      TLog.Instance.Warn(SRes(@SBarBaseCommandNotFoundClickIgnoredFormat, [AItem.CommandName, AItem.Name]), 'BAR');
    end;

    Exit;
  end;

  // 서브클래스가 OnExecute/토글 등 추가 처리 (override 후 inherited)
end;

function TCustomBar.GetImages: TImageList;
begin
  { the children go after the link when the bar is freed, and may still ask }
  Result := if FImagesLink <> nil then FImagesLink.Images else nil;
end;

procedure TCustomBar.ImagesLinkChanged(ASender: TObject);
begin
  if csDestroying in ComponentState then
    Exit;

  InvalidateLayout;
  for var I := 0 to ControlCount - 1 do
    Controls[I].Perform(CM_SCBAR_IMAGES, 0, 0);
end;

procedure TCustomBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { the list is freed before the bar: without this the link kept pointing at it }
  if (AOperation = opRemove) and (FImagesLink <> nil) and (AComponent = FImagesLink.Images) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
    ImagesLinkChanged(FImagesLink);
  end;
end;

procedure TCustomBar.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
  Invalidate;
end;

function TCustomBar.PaintedBgColor: TColor;
begin
  { 주의: <b><see cref="Paint"/> 가 <u>실제로 칠하는</u> 색을 돌려준다.</b> 조상의 기본은
    <c>Color</c> 인데 바는 그것을 쓰지 않고 <c>tab.bar</c> 를 칠한다 — 그래서 바 위에 얹은
    <b>투명 자식</b>(체크박스·라벨)이 제 배경으로 <c>Color</c> 를 받으면 <b>저만 색이 다른
    네모</b>로 떠오른다.
    주의: 칠하는 식과 <b>같은 식</b>을 쓴다 — 두 곳이 갈리면 시트를 준 앱에서만 다시 어긋난다. }
  if not ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('tab.bar'), Result) then
  begin
    Result := inherited PaintedBgColor;
  end;
end;

procedure TCustomBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps the items' shades square, except where the sheet gives the items a radius (ToolBar::item)
  var LSquare := BeginStyledCorners(ResolvedPartStyle('item', ssNormal).Radius);
  try
    PaintBarD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TCustomBar.PaintBarD2D(ACanvas: TD2DCanvas);
begin
  { 주의: <b>글자를 재는 폰트와 그리는 폰트가 같아야 한다.</b> 여기서 폰트를 세우지 않으면
    캔버스가 만들어질 때의 기본값(system.font 9pt)으로 재고 그린다 — 컨트롤 Font 가 그보다
    크면 항목 폭이 <b>작게</b> 잡히고, 그 좁은 칸에 큰 글자를 그리다 DrawTextRect 의 말줄임이
    글자를 <b>통째로 지운다</b>. 화면에는 빈 칸만 남아 「그림이 빠졌다」로 보인다. }
  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

  // 배경 렌더링 (기존 툴바 배경색 'tab.bar' 사용)
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('tab.bar'), LBg);
  D2D.FillRect(ClientRect, LBg);

  // 레이아웃이 무효화된 경우 재계산 (D2D 캔버스로 CalcWidth 호출 가능)
  if FLayoutDirty then
  begin
    DoItemLayout(D2D);
  end;

  // 화면에 자리를 차지하는 아이템만 렌더링(감춘 것·접힌 것 제외)
  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];

    if not ItemShown(LItem) then
    begin
      Continue;
    end;

    LItem.PaintTo(D2D);

    { 주의: 키보드 포커스 표시 — 마우스 호버(bisHot)와 <b>구분되어야 한다</b>. 호버는
      "가리키는 중", 포커스는 "Enter 를 누르면 이것이 실행된다" 로 뜻이 다르다.
      주의: <b>기본은 <u>안 그린다</u></b>(<c>ShowFocusRect</c> 기본 False) —
        호버 배경만으로 충분한데 점선이 겹치면 지저분하고, 한 번 쓴 뒤로 계속 남는다. }
    if (LItem = FFocusItem) and Focused and FShowFocusRect then
    begin
      D2D.DrawFocusRect(LItem.Bounds, Theme('accent'));
    end;
  end;

  { 전체 테두리 + 개별 가장자리 — 바 계열은 보통 "아래쪽만" 같은 한 변 선을 쓴다.
    Border.Visible 기본 False 라 아무 것도 설정하지 않으면 렌더 결과가 종전과 같다. }
  DrawBorder;   // 기본 인자 ssNormal — Vcl.Style 을 uses 에 끌어들이지 않으려고 생략한다
  DrawBorderEdges;
end;

procedure TCustomBar.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  SetHotItem(FindItemAt(AX, AY));
end;

procedure TCustomBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    var LItem := FindItemAt(AX, AY);

    // 앞서 눌린 단추가 남아 있으면(떼기가 오지 않았다) 놓는다 — 아니면 그 단추가 눌린 모양으로 영영 남는다.
    if Assigned(FPressedItem) and (FPressedItem <> LItem) then
    begin
      Exclude(FPressedItem.FState, bisPressed);
      FPressedItem := nil;
    end;

    if Assigned(LItem) and LItem.GetDisplayEnabled then
    begin
      FPressedItem := LItem;
      Include(FPressedItem.FState, bisPressed);
      { 눌린 항목이 곧 가리키는 항목이다 — bisHot 만 켜 두면 마우스가 지나간 적 없는 항목(터치, 보낸 클릭)에서 끄는 곳이 없다 }
      SetHotItem(LItem);
      Invalidate;
    end;
  end;
end;

procedure TCustomBar.CancelPointerTracking;
begin
  inherited;

  { 주의: 끌거나 누른 채 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 버튼 떼기가 오지 않는다. 그대로 두면 버튼 없이 마우스만 움직여도 단추가 눌린 모양으로 남는다 — 상태를 내린다. }
  if Assigned(FPressedItem) then
  begin
    Exclude(FPressedItem.FState, bisPressed);
    FPressedItem := nil;
    Invalidate;
  end;
end;

procedure TCustomBar.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    var LItem := FindItemAt(AX, AY);

    if Assigned(FPressedItem) then
    begin
      Exclude(FPressedItem.FState, bisPressed);
    end;

    // 마우스업 위치가 누른 아이템과 같으면 클릭으로 처리
    if Assigned(LItem) and (LItem = FPressedItem) and LItem.GetDisplayEnabled then
    begin
      DispatchClick(LItem);
    end;

    FPressedItem := nil;

    { 주의: 클릭을 처리한 <b>뒤</b>라 AX·AY 는 이미 낡았다 — DispatchClick 이 모달 대화상자나
      드롭다운을 띄우면 그 사이에 포인터가 툴바를 떠나고, 옛 좌표로 hot 을 다시 잡으면
      그때 온 CM_MOUSELEAVE 를 되돌려 음영이 계속 남는다. 모달 중에
      CM_MOUSELEAVE 가 오지 않은 경우에도 같은 항목이라 SetHotItem 이 조기 Exit 해
      역시 남는다 — 두 경우 모두 <b>지금 커서 자리</b>를 물어보면 함께 맞는다.
      커서가 아직 그 항목 위면 결과가 같으므로 보통 클릭의 동작은 달라지지 않는다. }
    var LCursor := ScreenToClient(Mouse.CursorPos);
    SetHotItem(FindItemAt(LCursor.X, LCursor.Y));
    Invalidate;
  end;
end;

procedure TCustomBar.SetHotItem(AItem: TBarItem);
begin
  if FHotItem = AItem then
  begin
    Exit;
  end;

  if Assigned(FHotItem) then
  begin
    Exclude(FHotItem.FState, bisHot);
  end;

  FHotItem := AItem;

  { 비활성 항목은 가리켜도 강조하지 않는다 — 다만 <b>가리킨다는 사실</b>은 알린다.
    「왜 눌리지 않는지」를 상태 표시줄이 설명할 수 있어야 하기 때문이다. }
  if Assigned(FHotItem) and FHotItem.GetDisplayEnabled then
  begin
    Include(FHotItem.FState, bisHot);

    if FHotItem = FPressedItem then
    begin
      Include(FHotItem.FState, bisPressed);
    end;
  end;

  DoLongHint(FHotItem);
  Invalidate;
end;

procedure TCustomBar.DoLongHint(AItem: TBarItem);
begin
  if not Assigned(FOnLongHint) then
  begin
    Exit;
  end;

  { 주의: VCL 관례 — <c>Hint</c> 는 '짧은힌트|긴힌트' 한 문자열에 둘을 담는다.
    툴팁은 <c>GetShortHint</c>(앞), 상태 표시줄은 <c>GetLongHint</c>(뒤)를 쓴다.
    구분자가 없으면 둘 다 문자열 전체를 돌려주므로 기존 힌트는 그대로 동작한다. }
  if Assigned(AItem) then
    FOnLongHint(Self, LongHintText(AItem.Hint))
  else
    FOnLongHint(Self, '');
end;

procedure TCustomBar.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  // 모든 아이템 상태 초기화
  SetHotItem(nil);

  if Assigned(FPressedItem) then
  begin
    Exclude(FPressedItem.FState, bisPressed);
    FPressedItem := nil;
  end;

  Invalidate;
end;

procedure TCustomBar.Resize;
begin
  inherited;
  InvalidateLayout;
end;

procedure TCustomBar.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  InvalidateLayout;

  inherited;
end;

{$ENDREGION}

var
  BarBaseResStrings: array[0..0] of TResStringItem;

initialization
  BarBaseResStrings[0].Res := @SBarBaseCommandNotFoundClickIgnoredFormat; BarBaseResStrings[0].Name := 'SBarBaseCommandNotFoundClickIgnoredFormat';
  RegisterLangStrings('Vcl.BarBase', BarBaseResStrings);

finalization
  UnregisterLangStrings(BarBaseResStrings);

end.
