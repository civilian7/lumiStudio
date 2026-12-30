unit Vcl.Dock.Manager;

{
  SC docking component — orchestrator.

  Builds the screen with the layout tree (Vcl.Dock.Layout) as the single authority.
    tree (leaf)   ⟷  TDockSite   (zone container, tabs if 2 or more panels)
    tree (split)  ⟷  TDockSplitter (handle between children)
    panel ID      ⟷  TDockPanel  (held and owned by the manager via a registry)

  [Placement model — absolute coordinates]
  Placement is not done with VCL Align. The rectangles `Layout.Compute` produced are applied with `SetBounds` as is.
  Reason: using VCL alignment creates two authorities, "tree" and "VCL alignment", which diverge. The tree must be the
  only authority so that the distribution and hit testing unit-tested in T1 (used by T4 drag docking) match the screen.

  Split handles straddle child boundaries, and the children on both sides retreat by half the handle thickness each
  (layout computation stays pure, unaware of handles).

  [Lifetime — the owner is always the one VCL Owner]
  - Panels: freed by the Owner the caller specified (usually a form). The manager only registers and references them.
  - Sites/handles: created with the manager as Owner and freed with the manager.
  - Panel content controls: owned by neither the panel nor the manager (the caller's job).
  Internal lists (FPanels/FSites/FSplitters) are all non-owning indexes. If the lists also owned, they would be freed
  twice with the Owner and EInvalidPointer occurs at shutdown.

  Design: LumiReport/docs/design/25-sc-docking-component.md §2·§3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.PageControl,
  Vcl.Dock.Types,
  Vcl.Dock.Layout,
  Vcl.Dock.Panel,
  Vcl.Dock.Site,
  Vcl.Dock.Splitter,
  Vcl.Dock.Guides,
  Vcl.Dock.DragGhost,
  Vcl.Dock.Float,
  Vcl.Dock.AutoHide,
  System.Json,   { Multi-host layout serialization }
  System.Log;
{$ENDREGION}

resourcestring
  SDockHostNil = '도크 호스트가 nil 입니다.';
  SDockPanelIdEmpty = '패널 ID 가 비어 있습니다.';
  SDockAnchorPanelNotFound = '기준 패널을 레이아웃에서 찾을 수 없습니다: %s';
  SDockLayoutsParseFailed = '도킹 배치 저장값을 읽을 수 없습니다(올바른 JSON 객체가 아닙니다).';

type
  TDockManager = class;

  /// <summary>When the layout changed (docking/removal/collapse/drag end).</summary>
  TDockManagerEvent = procedure(ASender: TDockManager) of object;

  /// <summary>
  ///   The app finally decides whether to allow a drop. Called only after passing all panel and host rules.
  /// </summary>
  /// <param name="ASender">Manager of the target host.</param>
  /// <param name="APanel">Panel being dragged.</param>
  /// <param name="ATargetPanelId">Reference panel ID to attach to (empty string for an empty dock).</param>
  /// <param name="AArea">Direction to attach.</param>
  /// <param name="AAllow">True by default. If set to False that direction does not appear in the guide.</param>
  TDockCanDockEvent = procedure(ASender: TDockManager; APanel: TDockPanel;
    const ATargetPanelId: string; AArea: TDockArea; var AAllow: Boolean) of object;

  /// <summary>
  ///   Dock manager. Oversees the tree, panel registry and site/handle controls.
  /// </summary>
  TDockManager = class(TComponent)
  strict private
    /// <summary>
    ///   All live managers. Needed to move panels between managers.
    /// </summary>
    /// <remarks>
    ///   Warning: a manager knows only its own host — without this list there is no way to ask another host's layout
    ///   even when the cursor is over it, so a panel dropped on another host is judged "no target" and falls to
    ///   floating or stays outside the tree (disappears).
    /// </remarks>
    class var FManagers: TList<TDockManager>;
    /// <summary>Number of drag sessions open now (sum over all managers).</summary>
    /// <remarks>
    ///   Warning: why it is a class variable — the dragged panel belongs to one manager, but the one that must open a
    ///   strip is another, empty host. That host's manager has no way of knowing about another's drag.
    /// </remarks>
    class var FDragSessions: Integer;
    class constructor CreateClass;
    class destructor DestroyClass;
  private
    type
      /// <summary>Handle ↔ the split node it divides and the left (upper) child index.</summary>
      TSplitterLink = record
        Node: TDockNode;
        ChildIndex: Integer;
      end;
  private
    FDragArea: TDockArea;
    FDragFloating: Boolean;      // Whether the current drag is moving a floating window
    FDragOffset: TPoint;         // Floating window top left - cursor (window move offset)
    FDragPanelId: string;
    FDragTargetId: string;
    FFloatOfPanel: TDictionary<string, TDockFloatForm>;
    FFloats: TObjectList<TDockFloatForm>;   // Non-owning (the window's Owner is the manager)
    FGuides: TDockGuides;
    FGhost: TDockDragGhost;    // Translucent ghost following the cursor during a tear-off drag
    FHiddenEdge: TDictionary<string, TDockArea>;   // Auto-hidden panel → edge it is folded on
    FLastDock: TDictionary<string, TPair<string, TDockArea>>;   // Panel → last dock position hint (reference panel, direction)
    FHost: TWinControl;
    FPoppedId: string;                        // Auto-hidden panel currently popped out ('' if none)
    FPopTimer: TTimer;                        // Watches for the cursor leaving while popped out
    FShowAutoHideStrips: Boolean;
    FPopArmed: Boolean;
    FAppliedMinLeaf: Integer;                 // Minimum area size last put in to fit the scale (default at first)                       // whether the cursor or focus has ever entered the popped-out panel — it is not folded before that
    FPreferredHideEdge: TDockArea;          // Outer side of the host — wins when deciding the side to fold to (nearest side if daNone)
    FStrips: TDictionary<TDockArea, TAutoHideStrip>;
    FHostOldResize: TNotifyEvent;
    FLayout: TDockLayout;
    FLayoutLocked: Boolean;
    FPanels: TObjectList<TDockPanel>;          // Owned
    FSiteOfNode: TDictionary<TDockNode, TDockSite>;
    FSites: TObjectList<TDockSite>;            // Owned
    FSplitterLinks: TDictionary<TDockSplitter, TSplitterLink>;
    FSplitters: TObjectList<TDockSplitter>;    // Owned
    FSplitterSize: Integer;
    FTabPosition: TTabPosition;
    FCompactTabs: Boolean;
    FUpdating: Boolean;

    FDockGroup: string;
    /// <summary>
    ///   Whether this drag is being ignored entirely because the panel being dragged cannot move.
    /// </summary>
    /// <remarks>
    ///   Warning: judged only at drag start; move and drop look only at this mark — even if the lock changes during the
    ///   drag, a drag that showed no guide at the start is not suddenly torn off on drop.
    /// </remarks>
    FDragBlocked: Boolean;
    FDragCancelled: Boolean;   // ESC during drag — dropping does nothing
    FInDragSession: Boolean;   // Whether this manager has raised FDragSessions by one (to keep pairs)
    FRescuing: Boolean;   // Prevents reentry of EnsureNoOrphanPanels (blocks an infinite loop when rescue is cancelled)
    /// <summary>
    ///   IDs of panels intentionally closed. Keeps the safety net from dragging them up again.
    /// </summary>
    /// <remarks>
    ///   Warning: "closed" and "lost" are structurally indistinguishable — both are not in the tree and have no parent.
    ///   The only difference is intent, so it must be recorded. So the record does not go stale, the safety net
    ///   releases it: the moment the panel is in the tree, floating or a strip, this mark is cleared (it fits
    ///   automatically whatever path it came back by).
    /// </remarks>
    FUndocked: TDictionary<string, Boolean>;
    /// <summary>
    ///   IDs of panels that have ever been placed. The safety net rescues only panels in this list.
    /// </summary>
    /// <remarks>
    ///   Warning: "registered but not placed yet" is a normal state — apps register several panels and place them one by
    ///   one with AddFirstPanel/DockPanel. If that intermediate stage were seen as "lost" and revived, the placement
    ///   the app meant to build would be turned upside down entirely (what was meant to be splits all became tabs). A
    ///   lost panel is by definition one that was placed before.
    /// </remarks>
    FEverPlaced: TDictionary<string, Boolean>;

    FOnCanDock: TDockCanDockEvent;
    FOnHostSync: TDockManagerEvent;
    FOnLayoutChanged: TDockManagerEvent;
    /// <summary>Opens a drag session — raises the session count and sends OnHostSync to all managers. Calling twice counts once.</summary>
    procedure BeginDragSession;
    /// <summary>Closes the drag session (including cancel) — lowers the session count and sends OnHostSync to all managers.</summary>
    procedure EndDragSession;
    /// <summary>Remeasures the actual visibility of all registered panels (covers paths VCL does not report).</summary>
    procedure CheckShownAll;
    /// <summary>Raises OnHostSync.</summary>
    procedure DoHostSync;
    /// <summary>Raises OnHostSync on all live managers.</summary>
    class procedure HostSyncAll;
    /// <summary>When a person clicks a tab and the site's active panel changes — syncs the tree and remeasures visibility.</summary>
    procedure HandleSiteActivePanelChanged(ASender: TDockSite);
    function  GetPanel(AIndex: Integer): TDockPanel;
    function  GetPanelCount: Integer;
    procedure HandleHostResize(ASender: TObject);
    /// <summary>Close on the panel caption — sends it the same way whether docked or floating.</summary>
    procedure HandlePanelCloseRequest(ASender: TDockPanel);
    procedure HandleSiteDragStart(ASender: TDockSite; APanel: TDockPanel; const AScreenPos: TPoint);
    procedure HandleSiteDragMove(ASender: TDockSite; APanel: TDockPanel; const AScreenPos: TPoint);
    procedure HandleSiteDragEnd(ASender: TDockSite; APanel: TDockPanel; const AScreenPos: TPoint);
    /// <summary>Reflects an order change within the same tab group into the tree.</summary>
    procedure HandleSiteReorder(ASender: TDockSite; APanel: TDockPanel; ANewIndex: Integer);
    procedure HandleSplitDrag(ASender: TDockSplitter; ADelta: Integer);
    procedure HandlePanelDragStart(ASender: TDockPanel; const AScreenPos: TPoint);
    procedure HandlePanelDragMove(ASender: TDockPanel; const AScreenPos: TPoint);
    procedure HandlePanelDragEnd(ASender: TDockPanel; const AScreenPos: TPoint);
    /// <summary>Body of drop handling — decides redock, transfer or float. The drag session is closed by the caller.</summary>
    procedure DropDraggedPanel(const AScreenPos: TPoint);
    procedure HandlePanelPin(ASender: TDockPanel);
    /// <summary>Floating window caption double-click — returns to the last dock position.</summary>
    procedure HandlePanelCaptionDblClick(ASender: TDockPanel);
    /// <summary>Return-to-dock button in the caption — returns to the last dock position.</summary>
    procedure HandlePanelRedock(ASender: TDockPanel);
    /// <summary>Just before a panel leaves the layout, remembers the position hint (reference panel, direction) for return.</summary>
    procedure RememberLocation(const APanelId: string);
    /// <summary>
    ///   Invariant check — every registered panel must be in one of three places: the layout tree, a floating window or
    ///   an auto-hide strip. If in none, it is revived.
    /// </summary>
    /// <remarks>
    ///   Warning: docking has many paths (drag, tab drag, return from floating, transfer, close, pin, layout restore),
    ///   and missing just one makes a panel disappear from the screen. Even if each path is fixed, the next newly added
    ///   path makes the same mistake again. So one sweep at the end of relayout makes "disappearance" structurally
    ///   impossible. On normal paths it does nothing.
    /// </remarks>
    procedure EnsureNoOrphanPanels;
    /// <summary>The actual rescue work. <see cref="EnsureNoOrphanPanels"/> calls it inside the reentry guard.</summary>
    procedure DoRescueOrphans;
    /// <summary>
    ///   Finds another manager containing the screen coordinates (excluding itself). nil if none.
    /// </summary>
    /// <remarks>
    ///   Warning: the dragged panel is received as an argument — <c>HandlePanelDragEnd</c> clears <c>FDragPanelId</c>
    ///   at the very start, so reading it from the field would always give nil and no host could ever become the target.
    /// </remarks>
    function  ManagerAt(APanel: TDockPanel; const AScreenPos: TPoint): TDockManager;
    /// <summary>
    ///   Whether that point is over any dock host at all (regardless of whether it can accept).
    /// </summary>
    function  HostOfAnyManagerAt(const AScreenPos: TPoint): Boolean;
    /// <summary>
    ///   Transfers one panel of this manager to another manager (including registration, layout and event wiring).
    /// </summary>
    /// <remarks>
    ///   If no place to attach is found in the target manager, it is put in as the first panel — so that by no path a
    ///   panel stays outside the tree (that was the only cause of panels disappearing).
    /// </remarks>
    /// <param name="APanelId">ID of the panel to move.</param>
    /// <param name="ATarget">Receiving manager.</param>
    /// <param name="AScreenPos">Drop point (used to judge the target zone).</param>
    procedure TransferPanelTo(const APanelId: string; ATarget: TDockManager;
      const AScreenPos: TPoint);
    /// <summary>
    ///   Whether this host can accept that panel (panel's AllowedGroups ↔ host DockGroup).
    /// </summary>
    function  AcceptsPanel(APanel: TDockPanel): Boolean;
    /// <summary>
    ///   Set of directions actually allowed for that panel in this host. Empty set if it cannot accept.
    /// </summary>
    /// <remarks>
    ///   Starts from the panel's <c>AllowedAreas</c> and narrows by host acceptance and the <c>OnCanDock</c> event.
    ///   The drag guide draws only this set — what is visible on screen and where it actually attaches are always the
    ///   same.
    /// </remarks>
    /// <param name="APanel">Panel being dragged.</param>
    /// <param name="ATargetPanelId">Reference panel ID.</param>
    /// <returns>Set of allowed directions.</returns>
    function  AllowedAreasFor(APanel: TDockPanel; const ATargetPanelId: string): TDockAreas;
    /// <summary>First panel ID under the node (recursive). '' if none.</summary>
    function  FirstPanelOf(ANode: TDockNode): string;
    /// <summary>Makes the panel the active tab in the zone it belongs to.</summary>
    procedure ActivatePanel(const APanelId: string);
    procedure HandleStripTabClick(ASender: TAutoHideStrip; const APanelId: string);
    procedure HandlePopTimer(ASender: TObject);
    /// <summary>Just before a layout node is freed — cleans up mappings made with that node (site, handle link) before
    ///   they dangle.</summary>
    procedure HandleNodeDestroying(ANode: TDockNode);
    /// <summary>Auto-hides a panel — takes it out of the dock and folds it to an edge strip.</summary>
    /// <param name="APanelId">ID of the panel to fold. Must be in the tree.</param>
    /// <param name="AEdge">Edge to fold to. If daNone, the edge nearest the zone.</param>
    procedure HidePanelToEdge(const APanelId: string; AEdge: TDockArea = daNone);
    /// <summary>
    ///   Fits the edge to fold to to the panel's allowed directions. If the wanted edge is blocked, the first allowed
    ///   edge; if none, daNone.
    /// </summary>
    function  ResolveHideEdge(APanel: TDockPanel; AEdge: TDockArea): TDockArea;
    /// <summary>
    ///   Before restoring, collects all floated windows and auto-hidden panels. Collected panels are marked "closed" so
    ///   the safety net does not drag them up during restoring. Does not relayout.
    /// </summary>
    procedure ClearDetachedForLoad;
    /// <summary>
    ///   Removes one panel from all places of this manager (tree, floating window, auto-hide) and from registration —
    ///   used just before moving it to another manager (drag-and-drop transfer, layout restore).
    /// </summary>
    procedure ForgetPanel(const APanelId: string);
    /// <summary>Collects the floating window holding the panel (the panel is detached and left).</summary>
    /// <returns>True if there was a window to collect.</returns>
    function  DiscardFloat(const APanelId: string): Boolean;
    /// <summary>
    ///   Marks again as "closed" registered panels that are in no place (tree, floating window, auto-hide).
    /// </summary>
    /// <remarks>
    ///   Warning: without marking, the safety net sees them as lost panels and forcibly revives them, so the restored
    ///   layout differs from the saved one.
    /// </remarks>
    procedure RecomputeUndocked;
    /// <summary>Pops an auto-hidden panel out from the edge (temporary display).</summary>
    procedure PopOutPanel(const APanelId: string);
    /// <summary>Folds the pop-out (the panel is still auto-hidden, only the strip tab remains).</summary>
    procedure CollapsePopout;
    /// <summary>Removes a vanished panel from the auto-hide list and popped-out panel.</summary>
    procedure ForgetHiddenPanel(const APanelId: string);
    /// <summary>Returns an auto-hidden panel to the dock (pin).</summary>
    procedure RestoreHidden(const APanelId: string);
    /// <summary>Refills the strip tabs of each edge with the current hidden list.</summary>
    procedure RebuildStrips;
    /// <summary>Gets the edge strip (creates it if absent).</summary>
    function  StripFor(AEdge: TDockArea): TAutoHideStrip;
    /// <summary>Edge of the host nearest to the zone rectangle.</summary>
    function  NearestEdge(const AZone: TRect): TDockArea;
    /// <summary>Drop judgment under the cursor (screen) while dragging — gives the reference zone, preview and direction.
    ///   A zone where the dragged panel itself is the only one is excluded (cannot drop onto itself).</summary>
    /// <returns>True if a valid drop target was found.</returns>
    /// <remarks>
    ///   Warning: the dragged panel is received as an argument — when asking another manager (moving between hosts) its
    ///   <c>FDragPanelId</c> is empty, so reading from the field would always give "no target".
    /// </remarks>
    function  DropInfoAt(APanel: TDockPanel; const AScreenPos: TPoint;
      out AZoneScreen, APreviewScreen: TRect; out AArea: TDockArea; out ATargetId: string;
      out AAllowed: TDockAreas): Boolean;
    /// <summary>Zone rectangle + direction → preview rectangle (client coordinates).</summary>
    function  PreviewRectFor(const AZone: TRect; AArea: TDockArea): TRect;
    /// <summary>Picks the reference rectangle to measure the preview by direction (client coordinates).</summary>
    /// <remarks>
    ///   Warning: the four outer directions are relative to the whole dock site — because <c>DockPanel</c> attaches
    ///   that way. Measuring relative to the leaf here would make the place shown differ from the place attached.
    ///   Only the center (join as tab) is relative to the leaf under the cursor.
    /// </remarks>
    function  PreviewBaseClient(const AZoneClient: TRect; AArea: TDockArea): TRect;
    /// <summary>Recomputes only the preview when the direction changes (screen coordinates in and out).</summary>
    procedure RecomputePreview(const AZoneScreen: TRect; AArea: TDockArea;
      var APreviewScreen: TRect);
    /// <summary>If the cursor is over a diamond cell, that cell decides the direction (prior to the edge proximity judgment).</summary>
    /// <param name="AScreenPos">Judgment point — the cursor. Not a corner of the dragged window.</param>
    /// <param name="AZoneOwner">Manager with the zone/preview coordinate system. The other one when moving to another dock.</param>
    /// <remarks>
    ///   Warning: both branches use this judgment — over the same host (end of HandlePanelDragMove) and over another
    ///   host (middle branch, TransferPanelTo). Putting it on only one side would make a drag moving to another dock
    ///   ignore the direction even when a cell is pressed. Same reason as producing the draw and hit places in one
    ///   place, <c>TDockGuides.CellRect</c> — the same judgment in two places diverges.
    /// </remarks>
    procedure ApplyGuideCell(const AScreenPos: TPoint; AZoneOwner: TDockManager;
      const AZoneScreen: TRect; var AArea: TDockArea; var APreviewScreen: TRect;
      const AAllowed: TDockAreas);
    /// <summary>Whether the cursor (screen) is inside the dock host area.</summary>
    function  PointOverHost(const AScreenPos: TPoint): Boolean;
    /// <summary>Tears a panel off and floats it as a floating window near the cursor.</summary>
    procedure FloatPanelAt(const APanelId: string; const AScreenPos: TPoint);
    /// <summary>Returns a floating window's panel to the dock and frees the window.</summary>
    procedure RedockFloating(const APanelId, ATargetId: string; AArea: TDockArea);
    /// <summary>Frees sites/handles no longer used (those with no corresponding node in the tree).</summary>
    procedure PruneControls(AUsedSites: TList<TDockSite>; AUsedSplitters: TList<TDockSplitter>);
    /// <summary>Gets the site corresponding to a node (creates it if absent).</summary>
    function  SiteFor(ANode: TDockNode): TDockSite;
    /// <summary>Gets one handle (reused from the pool or newly created).</summary>
    function  TakeSplitter(AIndex: Integer): TDockSplitter;
    /// <summary>Places a node recursively. Records the controls used this time in AUsed*.</summary>
    procedure PlaceNode(ANode: TDockNode; AUsedSites: TList<TDockSite>;
      AUsedSplitters: TList<TDockSplitter>; var ASplitterIndex: Integer);
    /// <summary>Length along the split axis.</summary>
    function  AxisExtent(const ARect: TRect; AOrientation: TDockOrientation): Integer;
    procedure SetLayoutLocked(AValue: Boolean);
    procedure SetTabPosition(AValue: TTabPosition);
    procedure SetCompactTabs(AValue: Boolean);
    procedure SetShowAutoHideStrips(AValue: Boolean);
    /// <summary>Fits the pin buttons of all registered panels to the current movement permission.</summary>
    /// <remarks>
    ///   Warning: panels in floated windows are always hidden (same rule as Vcl.Dock.Float). Panels folded by auto-hide
    ///   keep it even when locked — the pin is the only button returning to the dock, so hiding it would trap the panel
    ///   at the edge until unlocked.
    ///   Warning: <c>DetachPanel</c> revives the pin unconditionally on return from a floated window to the dock, so it
    ///   is called at the end of <see cref="Relayout"/> too.
    /// </remarks>
    procedure SyncPinButtons;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    /// <summary>Whether it is time to fold the popped-out panel — called by the cursor-leave watch timer.</summary>
    /// <param name="ACursor">Cursor position in screen coordinates.</param>
    /// <returns>True if it should fold.</returns>
    /// <remarks>
    ///   Warning: not only the cursor is looked at — if focus is in the panel, or a drag or press is in progress
    ///   (capture, left button), it is left. Looking only at the cursor, the panel vanished while moving onto a combo
    ///   list dropped outside the panel edge, dragging the title bar to reattach, or drag-selecting text. A panel opened
    ///   by code (<c>ShowPanel</c>, <c>PopOut</c>) has the cursor elsewhere, so it is not folded until the cursor or
    ///   focus has entered once (otherwise it folded on the first tick and just blinked).
    /// </remarks>
    function  ShouldCollapsePopout(const ACursor: TPoint): Boolean;
    /// <summary>Layout change notification.</summary>
    procedure DoLayoutChanged; virtual;
  public
    /// <summary>
    ///   Brings a saved floating window rectangle into the screen — if it overlaps no monitor, to the center of the
    ///   primary monitor work area; if it straddles but the title bar cannot be grabbed, pulls it inside that monitor's
    ///   work area.
    /// </summary>
    /// <param name="ABounds">Saved rectangle (screen coordinates).</param>
    /// <returns>Rectangle within the screen. As is if already fine.</returns>
    /// <remarks>
    ///   The size is kept; if larger than the work area it is shrunk to fit. Prevents a window from appearing in an
    ///   invisible place when opened after a monitor was removed.
    /// </remarks>
    class function OnScreenBounds(const ABounds: TRect): TRect;
    /// <summary>Creates the manager. Uses AHost's whole client area as the dock area.</summary>
    /// <param name="AHost">Container to hold the dock zones. This control is the Owner.</param>
    constructor Create(AHost: TWinControl); reintroduce;
    destructor Destroy; override;

    /// <summary>Registers a panel with the manager. Ownership is not transferred — the panel's lifetime is managed by
    ///   the Owner the caller specified. It is not placed on screen yet.</summary>
    procedure RegisterPanel(APanel: TDockPanel);
    /// <summary>Finds a registered panel by ID (nil if none).</summary>
    function  FindPanel(const APanelId: string): TDockPanel;

    /// <summary>Puts the first panel into an empty layout.</summary>
    procedure AddFirstPanel(const APanelId: string);
    /// <summary>Docks a panel in the zone holding the reference panel.</summary>
    /// <param name="ATargetPanelId">Reference panel ID (the zone holding it is split/joined).</param>
    /// <param name="AArea">Direction to attach. daCenter joins as a tab.</param>
    /// <param name="APanelId">ID of the panel to dock.</param>
    /// <exception cref="EDockError">When the reference panel cannot be found.</exception>
    procedure DockPanel(const ATargetPanelId: string; AArea: TDockArea; const APanelId: string);
    /// <summary>Docks as the result of a person dragging and dropping — outer directions are the site edges.</summary>
    /// <remarks>
    ///   Warning: a deliberately different rule from <c>DockPanel</c>. That one is leaf-based, used when the app builds
    ///   the initial layout; this one is site-based, what the diamond points at.
    ///   Merging them into one method would change the shell's initial tool window layout entirely.
    /// </remarks>
    procedure DockPanelDropped(const ATargetPanelId: string; AArea: TDockArea;
      const APanelId: string);
    /// <summary>
    ///   Saves the layouts of all dock hosts and the panel membership into one string (JSON).
    /// </summary>
    /// <remarks>
    ///   Warning: once panels could move between hosts, SaveLayout per manager became insufficient — which panel was in
    ///   which host is missing. This function distinguishes hosts by name (<c>DockGroup</c>, or else the host
    ///   component <c>Name</c>) and saves them together.
    ///   <see cref="LoadAllLayouts"/> restores with the same keys.
    /// </remarks>
    /// <returns>JSON string. Same as passing all live managers to <see cref="SaveLayouts"/>.</returns>
    class function  SaveAllLayouts: string;
    /// <summary>
    ///   Restores the state saved with <see cref="SaveAllLayouts"/>. If a panel was in another host, it is moved to that
    ///   host first and then each layout restored.
    /// </summary>
    /// <param name="AText">JSON made by SaveAllLayouts.</param>
    /// <exception cref="EDockError">When AText is not a JSON object.</exception>
    class procedure LoadAllLayouts(const AText: string);
    /// <summary>
    ///   Saves the layouts of the given managers into one string (JSON) — tree, member panel list, screen rectangles of
    ///   floated windows, and auto-hidden panels with their edges.
    /// </summary>
    /// <remarks>
    ///   Shape of one host:
    ///   <c>{"key":…,"layout":"{tree}","panels":[…],"floats":[{"id","l","t","w","h"}],"hidden":[{"id","edge"}]}</c>.
    ///   Tree sizes are 96 dpi logical values (converted from the host's current scale). Floating window coordinates
    ///   are screen physical px as is — they restore the monitor placement, so they are not turned into logical values.
    ///   Managers not passed are not saved.
    /// </remarks>
    /// <param name="AManagers">Managers to save. nil entries are skipped.</param>
    /// <returns>JSON string (<c>{"hosts":[…]}</c>).</returns>
    class function  SaveLayouts(const AManagers: TArray<TDockManager>): string;
    /// <summary>
    ///   Restores the layout saved with <see cref="SaveLayouts"/> into the given managers.
    /// </summary>
    /// <remarks>
    ///   Order: collect floated windows and auto-hidden panels of the managers in the saved data → move panel
    ///   membership → read the trees → refloat windows (moved inside the primary monitor work area if overlapping no
    ///   monitor) → restore auto-hide.
    ///   Managers whose key is not in the saved data are untouched. <c>"layout":""</c> means "no tree", so the tree is
    ///   left. Unregistered panel IDs are silently discarded.
    ///   Floating follows the <see cref="FloatPanel"/> rules, so panels that cannot move stay in place.
    ///   Auto-hide is restored with <see cref="AutoHideTo"/>, so it is independent of locking.
    /// </remarks>
    /// <param name="AManagers">Managers to restore. Matched with the saved data by key (<see cref="LayoutKey"/>).</param>
    /// <param name="AText">JSON made by SaveLayouts. Does nothing if empty.</param>
    /// <exception cref="EDockError">When AText is not a JSON object or a tree is broken.</exception>
    class procedure LoadLayouts(const AManagers: TArray<TDockManager>; const AText: string);
    /// <summary>Key identifying this manager (DockGroup → host Name → empty string).</summary>
    function  LayoutKey: string;
    /// <summary>
    ///   Removes a panel from the layout ("closed"). Takes it off the screen from any state: docked, floating or
    ///   auto-hidden. The panel object stays and can be opened again with <see cref="ShowPanel"/>.
    /// </summary>
    /// <param name="APanelId">ID of the panel to close.</param>
    /// <returns>True if it was removed from somewhere.</returns>
    function  UndockPanel(const APanelId: string): Boolean;
    /// <summary>
    ///   Moves a panel's membership to another manager — removes it from all places of this manager (tree, floating
    ///   window, auto-hide) and only registers it with the target.
    /// </summary>
    /// <remarks>
    ///   Does not place it. The caller decides the place with the target's <see cref="AddFirstPanel"/> or
    ///   <see cref="DockPanel"/> (until decided it is "closed" in the target, so the safety net does not drag it up).
    ///   As a path where the program builds the layout, it ignores <see cref="LayoutLocked"/>, <c>Movable</c> and
    ///   <c>AllowedGroups</c> — moves dragged by a person still follow those rules.
    ///   Does nothing if the panel is not in this manager or the target is nil or itself.
    /// </remarks>
    /// <param name="APanelId">ID of the panel to move.</param>
    /// <param name="ATarget">New owning manager.</param>
    procedure MovePanelTo(const APanelId: string; ATarget: TDockManager);
    /// <summary>
    ///   Removes a panel completely from this manager — takes away all places (tree, floating window, auto-hide),
    ///   return memory, registration and event wiring. Use just before freeing a panel.
    /// </summary>
    /// <remarks>
    ///   Warning: the panel object is not freed (its Owner holds the lifetime). Just freeing it would leave the ID in
    ///   the tree and return memory, and the next layout reload would look for a missing panel and go wrong.
    /// </remarks>
    /// <param name="APanelId">ID of the panel to remove.</param>
    /// <returns>True if it was a registered panel.</returns>
    function  UnregisterPanel(const APanelId: string): Boolean;

    /// <summary>Whether the panel is on screen now (docked or floating).</summary>
    function  IsPanelVisible(const APanelId: string): Boolean;
    /// <summary>Returns the panel to its last dock position. If floating, closes the window and docks; if closed (in
    ///   neither layout nor floating), redocks at the remembered position (else fallback).
    ///   If already docked, makes it the active tab.</summary>
    procedure RedockToLast(const APanelId: string);
    /// <summary>
    ///   Makes a panel visible on screen — brings it forward keeping whatever state it is in.
    ///   Docked: the active tab; auto-hidden: unfolds from the edge; floated: brings the window to front; closed:
    ///   reattaches at the last dock position.
    /// </summary>
    /// <param name="APanelId">ID of the panel to show. Does nothing if not registered.</param>
    procedure ShowPanel(const APanelId: string);
    /// <summary>Moves one panel next to a panel of another manager (AArea, a tab if daCenter) — for layouts the program
    ///   builds (drag and drop is TransferPanelTo).</summary>
    procedure MovePanelTo(const APanelId: string; ATarget: TDockManager; const ATargetPanelId: string; AArea: TDockArea);
    /// <summary>
    ///   Floats a panel as a floating window of the given screen rectangle. If docked, remembers the last position and
    ///   removes it from the tree; if auto-hidden, collects it from the edge.
    /// </summary>
    /// <remarks>
    ///   Does nothing if <see cref="IsMovable"/> is False or the panel's <c>AllowFloat</c> is False (the panel stays in
    ///   place). If already floating, left as is.
    ///   Dragging the caption out of the dock also takes this path.
    /// </remarks>
    /// <param name="APanelId">ID of the panel to float.</param>
    /// <param name="AScreenBounds">Screen rectangle (px) where the window goes.</param>
    procedure FloatPanel(const APanelId: string; const AScreenBounds: TRect);
    /// <summary>True if there is no panel in the tree (floating panels and auto-hidden ones are not counted).</summary>
    function  IsEmpty: Boolean;
    /// <summary>
    ///   True if a panel is being dragged in any manager. Used by an empty host to decide whether to open a drop strip.
    /// </summary>
    class function  DragSessionActive: Boolean;

    /// <summary>Sets the collapse state of the zone the panel belongs to.</summary>
    procedure SetCollapsed(const APanelId: string; AValue: Boolean);
    /// <summary>Whether the zone the panel belongs to is collapsed.</summary>
    function  IsCollapsed(const APanelId: string): Boolean;

    /// <summary>Recomputes the tree and places sites/handles.</summary>
    procedure Relayout;

    /// <summary>Saves the layout as a JSON string.</summary>
    function  SaveLayout: string;
    /// <summary>Restores the layout and reattaches registered panels.
    ///   Panel IDs in the JSON but not registered are silently discarded (guard for old-version settings).</summary>
    /// <exception cref="EDockError">When the JSON is invalid.</exception>
    procedure LoadLayout(const AText: string);

    /// <summary>Auto-hides a panel (same path as unpinning) — folds it to the nearest edge strip.
    ///   Can be called programmatically from a view menu toggle and so on.
    ///   Does nothing for a panel whose <see cref="IsMovable"/> is False (movement blocked, layout locked).</summary>
    procedure AutoHide(const APanelId: string);
    /// <summary>
    ///   Folds a panel into auto-hide at the given edge. If docked, removes it from the tree; if closed (outside the
    ///   tree), puts it up as a tab on the edge strip as is.
    /// </summary>
    /// <remarks>
    ///   Warning: this is the restore path — it ignores <see cref="LayoutLocked"/> and the panel's <c>Movable</c>.
    ///   Restoring a saved layout is not a person's operation, and the shell locks after restoring.
    ///   The pin a person presses (<see cref="AutoHide"/>) is still refused.
    ///   If the edge is not in the panel's <c>AllowedAreas</c>, folds to the first allowed edge, and does nothing if no
    ///   edge is allowed. Floating or already hidden panels are left as they are.
    /// </remarks>
    /// <param name="APanelId">ID of the panel to fold. Does nothing if not registered.</param>
    /// <param name="AEdge">Edge to fold to (daLeft/daRight/daTop/daBottom).</param>
    procedure AutoHideTo(const APanelId: string; AEdge: TDockArea);
    /// <summary>True if the panel is in a floating window.</summary>
    /// <param name="APanelId">ID of the panel to ask about.</param>
    function  IsFloating(const APanelId: string): Boolean;
    /// <summary>[For testing] Floating window holding the panel. nil if not floating.</summary>
    /// <param name="APanelId">Panel ID.</param>
    function  FloatFormForTest(const APanelId: string): TDockFloatForm;
    function  StripForTest(AEdge: TDockArea): TAutoHideStrip;
    /// <summary>Pops an auto-hidden panel out from the edge (same path as clicking the strip tab).</summary>
    procedure PopOut(const APanelId: string);
    /// <summary>Returns an auto-hidden panel to the dock (same path as the pin in the popped-out state).</summary>
    procedure Pin(const APanelId: string);

    /// <summary>[For testing] Number of auto-hidden panels.</summary>
    function  HiddenCount: Integer;
    /// <summary>
    ///   Whether to show auto-hidden panels as a vertical tab band at the edge (default True). Turn off if an icon row
    ///   (the shell's rail) already shows the same panels — then no band space is reserved, and panels unfold by icon
    ///   (<see cref="ShowPanel"/>).
    /// </summary>
    property ShowAutoHideStrips: Boolean read FShowAutoHideStrips write SetShowAutoHideStrips;
    /// <summary>[For testing] Whether the panel is auto-hidden.</summary>
    function  IsHidden(const APanelId: string): Boolean;
    /// <summary>[For testing] ID of the auto-hidden panel currently popped out (empty string if none).</summary>
    function  PoppedPanelId: string;

    /// <summary>
    ///   Whether the panel can be moved from its place now — True only when the panel's <c>Movable</c> is on and the
    ///   layout is not locked.
    /// </summary>
    /// <remarks>
    ///   If False, tearing off by dragging, moving to another place or host, floating and auto-hide (pin) are refused.
    ///   Reordering within the same tab row, closing and resizing work regardless of this value.
    ///   The window of an already floated panel can be moved on screen — dropping it does not attach to a dock and it
    ///   stays there.
    /// </remarks>
    /// <param name="APanel">Panel to ask about. False if nil.</param>
    /// <returns>True if it can be moved.</returns>
    function  IsMovable(APanel: TDockPanel): Boolean;

    /// <summary>[For testing] All dock sites on screen now.</summary>
    /// <returns>Site array (copy). The sites themselves are owned by the manager.</returns>
    function  SitesForTest: TArray<TDockSite>;
    /// <summary>
    ///   [For testing] Mimics dragging a panel caption as is — starts at the panel center, moves to
    ///   <c>AScreenDrop</c> and drops.
    /// </summary>
    /// <remarks>
    ///   It calls the path the mouse uses (<c>HandlePanelDragStart</c> → <c>HandlePanelDragMove</c> →
    ///   <c>HandlePanelDragEnd</c>) as is, so lock, movement block and floating judgments are as in reality.
    /// </remarks>
    /// <param name="APanel">Panel to drag. Must be registered with this manager.</param>
    /// <param name="AScreenDrop">Screen coordinates to drop at.</param>
    procedure SimulateDragForTest(APanel: TDockPanel; const AScreenDrop: TPoint);
    /// <summary>[For testing] Issues only the start notification of a drag session (session count up + OnHostSync on all managers).</summary>
    /// <param name="APanel">Dragged panel. Taken to call it in the same shape as a real drag — not used in the notification.</param>
    procedure BeginDragForTest(APanel: TDockPanel);
    /// <summary>[For testing] Issues only the end notification of a drag session (session count down + OnHostSync on all managers).</summary>
    procedure EndDragForTest;

    /// <summary>Layout tree (advanced use and testing).</summary>
    property Layout: TDockLayout read FLayout;
    /// <summary>Returns the number of panels registered with this manager. Includes hidden or floating panels.</summary>
    property PanelCount: Integer read GetPanelCount;
    /// <summary>Gets a panel by 0-based index in this manager's panel registry list.</summary>
    property Panels[AIndex: Integer]: TDockPanel read GetPanel;
    /// <summary>Split handle thickness (logical at 96 DPI). Default DOCK_SPLITTER_SIZE. On screen it grows by the host scale.</summary>
    property SplitterSize: Integer read FSplitterSize write FSplitterSize;

    /// <summary>
    ///   Group name of this dock. Compared with the panel's <c>AllowedGroups</c> to decide acceptance.
    ///   If empty it is a dock without group restriction (accepts all panels).
    /// </summary>
    property DockGroup: string read FDockGroup write FDockGroup;

    /// <summary>
    ///   Layout lock. If True, every panel has <see cref="IsMovable"/> = False, blocking tear-off, pin and moving to
    ///   other hosts. Closing, resizing and reordering within the same tab row work.
    /// </summary>
    /// <remarks>On write, the pin buttons of all registered panels are fitted again (hidden when locked, revived when unlocked).</remarks>
    property LayoutLocked: Boolean read FLayoutLocked write SetLayoutLocked;

    /// <summary>
    ///   Position of the tab row on sites merged into tabs. Default <c>tpTop</c>.
    /// </summary>
    /// <remarks>Changing it pushes down to all existing sites immediately, and sites made later use this value too.</remarks>
    property TabPosition: TTabPosition read FTabPosition write SetTabPosition default tpTop;
    property CompactTabs: Boolean read FCompactTabs write SetCompactTabs default False;

    /// <summary>The app finally decides whether to allow a drop (after passing panel and host rules).</summary>
    property OnCanDock: TDockCanDockEvent read FOnCanDock write FOnCanDock;
    /// <summary>Called with this manager as argument when the layout changes by docking, switching the active tab and so on.</summary>
    /// <remarks>Warning: just resizing with the split handle does not call this event.</remarks>
    property OnLayoutChanged: TDockManagerEvent read FOnLayoutChanged write FOnLayoutChanged;
    /// <summary>
    ///   Notification for <c>TDockHost</c> only — called when placement (<see cref="Relayout"/>) ends and when a drag
    ///   session opens or closes in any manager. The host uses it to collapse and expand empty areas.
    /// </summary>
    /// <remarks>Apps use <see cref="OnLayoutChanged"/>. The host occupies this slot, so do not overwrite it.</remarks>
    property OnHostSync: TDockManagerEvent read FOnHostSync write FOnHostSync;
    /// <summary>
    ///   Side to use when folding a panel to the edge. With <c>daNone</c> the panel folds to the nearest side.
    ///   The dock host fills it with its outer side (<c>DockEdge</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: when one panel fills the host, left and right distances are equal and the "nearest side" is always
    ///   left — without this value, a panel of the right sidebar folds to the inner (left) band.
    /// </remarks>
    property PreferredHideEdge: TDockArea read FPreferredHideEdge write FPreferredHideEdge;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.WinForms,
  System.JsonHelpers,
  System.Lang;
{$ENDREGION}

type
  // TControl.OnResize 는 protected 라 외부에서 대입할 수 없다. 표준 protected 접근 우회
  // (같은 유닛의 파생 선언으로 노출) — 이 코드베이스에서 이미 쓰는 패턴이다.
  THackControl = class(TControl);

/// <summary>JSON 배열에서 객체 원소만 고른다(배열이 nil 이면 빈 배열).</summary>
/// <remarks>저장값이 손상돼 원소가 객체가 아니어도 형변환 예외로 죽지 않게 한다.</remarks>
function DockJsonObjects(AArray: TJsonArray): TArray<TJsonObject>;
begin
  Result := [];
  if not Assigned(AArray) then
  begin
    Exit;
  end;

  for var I := 0 to AArray.Count - 1 do
  begin
    if AArray.Types[I] = jdtObject then
    begin
      Result := Result + [AArray.O[I]];
    end;
  end;
end;

{$REGION 'TDockManager'}

class constructor TDockManager.CreateClass;
begin
  FManagers := TList<TDockManager>.Create;
end;

class destructor TDockManager.DestroyClass;
begin
  FreeAndNil(FManagers);
end;

function TDockManager.AcceptsPanel(APanel: TDockPanel): Boolean;
begin
  Result := True;
  if not Assigned(APanel) then
  begin
    Exit(False);
  end;

  { 패널이 그룹을 지정하지 않았으면 어느 도크든 받는다(기본값 = 제한 없음). }
  var LGroups := Trim(APanel.AllowedGroups);
  if LGroups = '' then
  begin
    Exit;
  end;

  { 그룹을 지정한 패널은 <b>이름 없는 도크</b>에는 못 간다 — 지정의 의미가 사라지기 때문이다. }
  if FDockGroup = '' then
  begin
    Exit(False);
  end;

  { 콤마·세미콜론·공백 아무거나 구분자로 받는다 — 앱이 어떻게 쓸지 강요하지 않는다. }
  var LList := LGroups.Split([',', ';', ' '], TStringSplitOptions.ExcludeEmpty);
  for var LName in LList do
  begin
    if SameText(Trim(LName), FDockGroup) then
    begin
      Exit;
    end;
  end;

  Result := False;
end;

function TDockManager.AllowedAreasFor(APanel: TDockPanel;
  const ATargetPanelId: string): TDockAreas;
begin
  Result := [];
  if not AcceptsPanel(APanel) then
  begin
    Exit;
  end;

  Result := APanel.AllowedAreas * DOCK_ALL_AREAS;
  if Result = [] then
  begin
    Exit;
  end;

  { 앱이 마지막으로 거른다 — 방향마다 물어 가이드와 실제 동작이 어긋나지 않게 한다. }
  if not Assigned(FOnCanDock) then
  begin
    Exit;
  end;

  var LFiltered: TDockAreas := [];
  for var LArea := daLeft to daCenter do
  begin
    if not (LArea in Result) then
    begin
      Continue;
    end;

    var LAllow := True;
    FOnCanDock(Self, APanel, ATargetPanelId, LArea, LAllow);
    if LAllow then
    begin
      Include(LFiltered, LArea);
    end;
  end;

  Result := LFiltered;
end;

function TDockManager.HostOfAnyManagerAt(const AScreenPos: TPoint): Boolean;
begin
  Result := False;
  if FManagers = nil then
  begin
    Exit;
  end;

  for var LManager in FManagers do
  begin
    if (LManager.FHost = nil) or not LManager.FHost.Showing then
    begin
      Continue;
    end;

    if LManager.PointOverHost(AScreenPos) then
    begin
      Exit(True);
    end;
  end;
end;

function TDockManager.ManagerAt(APanel: TDockPanel; const AScreenPos: TPoint): TDockManager;
begin
  Result := nil;
  if FManagers = nil then
  begin
    Exit;
  end;

  for var LManager in FManagers do
  begin
    if (LManager = Self) or (LManager.FHost = nil) then
    begin
      Continue;
    end;

    { 보이지 않는 호스트(다른 탭·닫힌 폼)는 대상이 아니다 — 화면에 없는 곳에 떨굴 수는 없다. }
    if not LManager.FHost.Showing then
    begin
      Continue;
    end;

    if not LManager.PointOverHost(AScreenPos) then
    begin
      Continue;
    end;

    { 주의: 받을 수 없는 도크는 <b>없는 것처럼</b> 취급한다 — 가이드도 안 뜨고 드롭도 안 된다.
      "보이는데 안 붙는다" 가 가장 나쁜 경우다. }
    if not LManager.AcceptsPanel(APanel) then
    begin
      Continue;
    end;

    Exit(LManager);
  end;
end;

constructor TDockManager.Create(AHost: TWinControl);
begin
  if not Assigned(AHost) then
  begin
    raise EDockError.Create(SRes(@SDockHostNil));
  end;

  inherited Create(AHost);
  FHost := AHost;
  FManagers.Add(Self);
  FSplitterSize := DOCK_SPLITTER_SIZE;
  FTabPosition := tpTop;

  FLayout := TDockLayout.Create;
  FAppliedMinLeaf := FLayout.MinLeafSize;
  // 주의: 목록은 전부 **비소유 인덱스**다(OwnsObjects=False). 수명은 VCL Owner 가 관리한다 —
  // 패널은 호출자가 지정한 Owner(보통 폼), 사이트·손잡이는 매니저(Create(Self)).
  // 목록도 소유하게 두면 Owner 와 이중 해제되어 종료 시 EInvalidPointer 가 난다.
  FPanels := TObjectList<TDockPanel>.Create(False);
  FSites := TObjectList<TDockSite>.Create(False);
  FSplitters := TObjectList<TDockSplitter>.Create(False);
  FSiteOfNode := TDictionary<TDockNode, TDockSite>.Create;
  FSplitterLinks := TDictionary<TDockSplitter, TSplitterLink>.Create;
  FFloatOfPanel := TDictionary<string, TDockFloatForm>.Create;
  FFloats := TObjectList<TDockFloatForm>.Create(False);   // 창 Owner 는 매니저
  FHiddenEdge := TDictionary<string, TDockArea>.Create;
  FUndocked := TDictionary<string, Boolean>.Create;
  FEverPlaced := TDictionary<string, Boolean>.Create;
  FLastDock := TDictionary<string, TPair<string, TDockArea>>.Create;
  FStrips := TDictionary<TDockArea, TAutoHideStrip>.Create;

  // 팝아웃 중 커서 이탈 감시 타이머(팝아웃 중에만 활성).
  FShowAutoHideStrips := True;
  FPopTimer := TTimer.Create(Self);
  FPopTimer.Enabled := False;
  FPopTimer.Interval := 120;
  FPopTimer.OnTimer := HandlePopTimer;

  // 드래그 도킹 가이드 오버레이(레이어드 창) — 매니저 소유.
  FGuides := TDockGuides.Create(Self);
  // 떼어내기 드래그 고스트(레이어드 창) — 매니저 소유.
  FGhost := TDockDragGhost.Create(Self);
  FDragArea := daNone;

  // 호스트 크기가 바뀌면 재배치한다. 기존 핸들러가 있으면 이어서 호출한다(가로채지 않음).
  FHostOldResize := THackControl(FHost).OnResize;
  THackControl(FHost).OnResize := HandleHostResize;
end;

destructor TDockManager.Destroy;
begin

  if FManagers <> nil then
  begin
    FManagers.Remove(Self);
  end;

  { 끌기 도중에 사라지면 놓기가 오지 않는다 — 올려 둔 세션 수를 돌려놓지 않으면 다른 빈
    호스트가 띠를 영영 펼친 채 남는다. 통지는 하지 않는다(종료 중인 호스트를 건드릴 수 있다). }
  if FInDragSession then
  begin
    FInDragSession := False;
    Dec(FDragSessions);
  end;

  // 주의: 팝아웃 감시 타이머를 가장 먼저 끈다 — 종료 중 Tick 이 죽어가는 패널/스트립을 참조하면
  // AV 가 난다. 여기서 끄고, HandlePopTimer 도 csDestroying 을 가드한다.
  if Assigned(FPopTimer) then
  begin
    FPopTimer.Enabled := False;
  end;

  FPoppedId := '';

  // 호스트가 살아 있으면 훅을 되돌린다(매니저만 해제되는 경우 방어).
  if Assigned(FHost) and not (csDestroying in FHost.ComponentState) then
  begin
    THackControl(FHost).OnResize := FHostOldResize;
  end;

  // 사이트가 패널을 참조하므로(비소유) 먼저 끊는다 — 패널이 매니저보다 먼저 해제되는
  // 순서(패널 Owner 는 폼)에서 사이트가 죽은 패널을 건드리는 것을 막는다.
  for var LSite in FSites do
  begin
    while LSite.PanelCount > 0 do
    begin
      LSite.RemovePanel(LSite.Panels[0]);
    end;
  end;

  // 플로팅 창도 패널을 참조하므로(비소유) 먼저 떼어낸다.
  for var LFloat in FFloats do
  begin
    LFloat.DetachPanel;
  end;

  // 목록은 인덱스일 뿐이라 여기서는 목록 자체만 해제한다. 사이트·손잡이·플로팅 창·스트립
  // 인스턴스는 inherited(TComponent) 가 Owner 로서 해제하고, 패널은 각자의 Owner 가 해제한다.
  FreeAndNil(FStrips);
  FreeAndNil(FHiddenEdge);
  FreeAndNil(FLastDock);
  FreeAndNil(FEverPlaced);
  FreeAndNil(FUndocked);
  FreeAndNil(FFloatOfPanel);
  FreeAndNil(FFloats);
  FreeAndNil(FSplitterLinks);
  FreeAndNil(FSiteOfNode);
  FreeAndNil(FSplitters);
  FreeAndNil(FSites);
  FreeAndNil(FPanels);
  FreeAndNil(FLayout);
  inherited;
end;

function TDockManager.GetPanel(AIndex: Integer): TDockPanel;
begin
  Result := FPanels[AIndex];
end;

function TDockManager.GetPanelCount: Integer;
begin
  Result := FPanels.Count;
end;

procedure TDockManager.HandleHostResize(ASender: TObject);
begin
  Relayout;

  if Assigned(FHostOldResize) then
  begin
    FHostOldResize(ASender);
  end;
end;

procedure TDockManager.RegisterPanel(APanel: TDockPanel);
begin
  if not Assigned(APanel) then
  begin
    Exit;
  end;

  if APanel.PanelId = '' then
  begin
    raise EDockError.Create(SRes(@SDockPanelIdEmpty));
  end;

  if FPanels.IndexOf(APanel) < 0 then
  begin
    FPanels.Add(APanel);
    // 패널 Owner(보통 폼)가 매니저보다 먼저 파괴될 수 있다 — 통지로 참조를 끊는다.
    APanel.FreeNotification(Self);

    // 캡션 드래그로 재도킹할 수 있게 드래그 이벤트를 배선한다.
    APanel.OnDragStart := HandlePanelDragStart;
    APanel.OnDragMove := HandlePanelDragMove;
    APanel.OnDragEnd := HandlePanelDragEnd;
    // 핀 토글 → 자동숨김/복귀.
    APanel.OnPinToggle := HandlePanelPin;
    // 캡션 더블클릭 → 마지막 도크 위치로 복귀.
    APanel.OnCaptionDblClick := HandlePanelCaptionDblClick;
    // 캡션 도크 복귀 버튼 → 마지막 도크 위치로 복귀.
    APanel.OnRedock := HandlePanelRedock;

    { 주의: 닫기도 <b>패널에</b> 배선한다. 사이트(<c>OnPanelClose</c>)에만 걸면
      도크 안에서는 닫히지만 <b>플로팅 창에서는 눌러도 아무 일이 없다</b> — 플로팅
      패널은 사이트가 아니라 창에 담기기 때문이다.
      주의: 사이트 경로와 <b>같은 곳</b>으로 보낸다(UndockPanel) — 닫는 뜻이 두 갈래로 갈리면
      한쪽만 고쳐지는 날이 온다. }
    APanel.OnClose := HandlePanelCloseRequest;
  end;
end;

procedure TDockManager.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  if Operation <> opRemove then
  begin
    Exit;
  end;

  // 죽어가는 컴포넌트는 절대 건드리지 않고 목록/사전에서 빼기만 한다.
  if (AComponent is TDockPanel) and Assigned(FPanels) then
  begin
    // 레이아웃 트리의 ID 항목은 그대로 두어도 무해하다(다음 Relayout 에서 대응 패널을
    // 못 찾으면 그냥 비워진다).
    var LIndex := FPanels.IndexOf(TDockPanel(AComponent));
    if LIndex >= 0 then
    begin
      FPanels.Delete(LIndex);

      { 주의: 자동 숨김 목록·펼친 판도 거둔다 — 남기면 가장자리 탭이 눌러도 아무 일 없는 채 영영 남고, 펼친 채
        사라졌으면 호스트가 펼친 폭으로 넓혀진 채 감시 타이머가 끝없이 돈다. PanelId 는 문자열 필드라 죽어
        가는 판에서도 읽을 수 있다. }
      ForgetHiddenPanel(TDockPanel(AComponent).PanelId);
    end;
  end
  else
  // 주의: 사이트/손잡이는 호스트(부모 컨트롤)가 자식으로서 먼저 파괴할 수 있다. 매니저는 이들의
  // Owner 라 통지를 받으므로, 여기서 목록을 정리하지 않으면 소멸자가 죽은 사이트를 순회해
  // AV 가 난다.
  if (AComponent is TDockSite) and Assigned(FSites) then
  begin
    var LSite := TDockSite(AComponent);
    FSites.Remove(LSite);

    if Assigned(FSiteOfNode) then
    begin
      var LDeadKeys := TList<TDockNode>.Create;
      try
        for var LPair in FSiteOfNode do
        begin
          if LPair.Value = LSite then
          begin
            LDeadKeys.Add(LPair.Key);
          end;
        end;

        for var LKey in LDeadKeys do
        begin
          FSiteOfNode.Remove(LKey);
        end;
      finally
        LDeadKeys.Free;
      end;
    end;
  end
  else
  if (AComponent is TDockSplitter) and Assigned(FSplitters) then
  begin
    var LSplitter := TDockSplitter(AComponent);
    FSplitters.Remove(LSplitter);
    if Assigned(FSplitterLinks) then
    begin
      FSplitterLinks.Remove(LSplitter);
    end;
  end
  else
  if (AComponent is TAutoHideStrip) and Assigned(FStrips) then
  begin
    var LStrip := TAutoHideStrip(AComponent);
    var LDeadEdges := TList<TDockArea>.Create;
    try
      for var LPair in FStrips do
      begin
        if LPair.Value = LStrip then
        begin
          LDeadEdges.Add(LPair.Key);
        end;
      end;

      for var LKey in LDeadEdges do
      begin
        FStrips.Remove(LKey);
      end;
    finally
      LDeadEdges.Free;
    end;
  end
  else
  if (AComponent is TDockFloatForm) and Assigned(FFloats) then
  begin
    var LFloat := TDockFloatForm(AComponent);
    FFloats.Remove(LFloat);

    if Assigned(FFloatOfPanel) then
    begin
      var LDeadIds := TList<string>.Create;
      try
        for var LPair in FFloatOfPanel do
        begin
          if LPair.Value = LFloat then
          begin
            LDeadIds.Add(LPair.Key);
          end;
        end;

        for var LId in LDeadIds do
        begin
          FFloatOfPanel.Remove(LId);
        end;
      finally
        LDeadIds.Free;
      end;
    end;
  end;
end;

function TDockManager.FindPanel(const APanelId: string): TDockPanel;
begin
  for var LPanel in FPanels do
  begin
    if SameText(LPanel.PanelId, APanelId) then
    begin
      Exit(LPanel);
    end;
  end;

  Result := nil;
end;

procedure TDockManager.AddFirstPanel(const APanelId: string);
begin
  FLayout.AddFirstPanel(APanelId);
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.DockPanel(const ATargetPanelId: string; AArea: TDockArea;
  const APanelId: string);
begin
  { 주의: 이미 트리에 있는 판은 먼저 뺀다 — 그대로 두면 같은 ID 가 두 잎에 들어가 한쪽은 빈 칸으로 보이고, 닫기는
    첫째만 지워 유령이 남았다. 빼고 나면 정리로 기준 잎이 바뀔 수 있으므로 기준은 그 뒤에 다시 찾는다. }
  if SameText(ATargetPanelId, APanelId) then
  begin
    Exit;
  end;

  if Assigned(FLayout.FindLeafOf(APanelId)) and Assigned(FLayout.FindLeafOf(ATargetPanelId)) then
  begin
    FLayout.RemovePanel(APanelId);
  end;

  var LTarget := FLayout.FindLeafOf(ATargetPanelId);
  if not Assigned(LTarget) then
  begin
    raise EDockError.Create(SRes(@SDockAnchorPanelNotFound, [ATargetPanelId]));
  end;

  FLayout.DockPanel(LTarget, AArea, APanelId);
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.DockPanelDropped(const ATargetPanelId: string; AArea: TDockArea;
  const APanelId: string);
begin
  { 주의: <b>다이아몬드의 바깥 네 칸은 도크 사이트 전체가 기준이다.</b> 「이 <b>사이트</b>의 그 쪽
    영역으로 보내라」는 뜻이지, 커서가 얹힌 패널을 쪼개라는 뜻이 아니다. 커서 아래
    <b>잎</b>을 쪼개면 패널이 둘 이상 쌓인 도크에서 「위」가 그 작은 잎만 갈라 — 원하는
    자리로 안 간다고 읽힌다.
    가운데만 잎을 대상으로 한다(그 패널에 <b>탭으로 합류</b>).

    주의: <b>이 규칙을 <c>DockPanel</c> 에 넣지 않는다.</b> 그쪽은 앱이 초기 배치를 짤 때
    「이 패널 <b>아래</b>에 붙여라」로 쓰는 <b>잎 기준</b> API 다 — 뜻을 바꾸면 셸이 만드는
    도구창 배치가 통째로 달라진다. 사이트 기준은 <b>사람이 끌어다 놓은 경우에만</b>이다. }
  if AArea = daCenter then
  begin
    DockPanel(ATargetPanelId, AArea, APanelId);
    Exit;
  end;

  FLayout.DockPanelAtEdge(AArea, APanelId);
  Relayout;
  DoLayoutChanged;
end;

function TDockManager.UndockPanel(const APanelId: string): Boolean;
begin
  // 빼기 전에 복귀용 위치를 기억한다(닫기/토글 후 다시 열 때 원래 자리로).
  RememberLocation(APanelId);

  { 의도적으로 뺀 것이라고 표시한다 — 안전망이 "사라진 패널" 로 오인해 되살리지 않도록. }
  FUndocked.AddOrSetValue(APanelId, True);

  { 주의: <b>자동 숨김 판도 트리에 없다</b> — 아래 RemovePanel 이 False 라 가장자리 탭이 그대로
    남고 「닫힘」 표시만 붙은 어긋난 상태가 됐다. 가장자리에서 거두고 닫는다. }
  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    if SameText(FPoppedId, APanelId) then
    begin
      CollapsePopout;
    end;

    FHiddenEdge.Remove(APanelId);
    var LHiddenPanel := FindPanel(APanelId);
    if Assigned(LHiddenPanel) then
    begin
      LHiddenPanel.Pinned := True;
      LHiddenPanel.Parent := nil;
    end;

    RebuildStrips;
    Relayout;
    DoLayoutChanged;

    Exit(True);
  end;

  { 주의: <b>떠 있는 패널은 레이아웃에 없다.</b> 플로팅으로 나가는 순간 트리에서 빠지므로
    아래 <c>FLayout.RemovePanel</c> 이 False 를 돌려주고 <b>아무 일도 일어나지 않는다</b> —
    플로팅 창의 닫기 단추를 눌러도 창이 그대로 남는다.
    창을 먼저 거둔다. }
  if DiscardFloat(APanelId) then
  begin
    var LFloatPanel := FindPanel(APanelId);
    if Assigned(LFloatPanel) then
    begin
      LFloatPanel.Parent := nil;
    end;

    CheckShownAll;
    DoLayoutChanged;

    Exit(True);
  end;

  Result := FLayout.RemovePanel(APanelId);
  if Result then
  begin
    // 화면에서 떼어낸다 — 패널 객체는 매니저가 계속 소유한다(플로팅 등 재사용).
    var LPanel := FindPanel(APanelId);
    if Assigned(LPanel) then
    begin
      LPanel.Parent := nil;
    end;

    Relayout;
    DoLayoutChanged;
  end;
end;

function TDockManager.UnregisterPanel(const APanelId: string): Boolean;
begin
  var LPanel := FindPanel(APanelId);
  Result := Assigned(LPanel);
  if not Result then
  begin
    Exit;
  end;

  ForgetPanel(APanelId);

  // ForgetPanel 은 소속을 옮기는 길이라 배선을 남긴다 — 풀 판은 이 매니저를 더 부르지 않게 끊는다.
  LPanel.OnDragStart := nil;
  LPanel.OnDragMove := nil;
  LPanel.OnDragEnd := nil;
  LPanel.OnPinToggle := nil;
  LPanel.OnCaptionDblClick := nil;
  LPanel.OnRedock := nil;
  LPanel.OnClose := nil;
  LPanel.RemoveFreeNotification(Self);
  if Assigned(LPanel.Parent) and not (csDestroying in LPanel.ComponentState) then
  begin
    LPanel.Parent := nil;
  end;
end;

procedure TDockManager.MovePanelTo(const APanelId: string; ATarget: TDockManager);
begin
  if not Assigned(ATarget) or (ATarget = Self) then
  begin
    Exit;
  end;

  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  ForgetPanel(APanelId);
  ATarget.RegisterPanel(LPanel);
  ATarget.FUndocked.AddOrSetValue(APanelId, True);   // 자리를 정하기 전까지 안전망이 끌어올리지 않게
  ATarget.DoLayoutChanged;
end;

procedure TDockManager.SetCollapsed(const APanelId: string; AValue: Boolean);
begin
  var LLeaf := FLayout.FindLeafOf(APanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  LLeaf.Collapsed := AValue;
  Relayout;
  DoLayoutChanged;
end;

function TDockManager.IsCollapsed(const APanelId: string): Boolean;
begin
  var LLeaf := FLayout.FindLeafOf(APanelId);
  Result := Assigned(LLeaf) and LLeaf.Collapsed;
end;

function TDockManager.SiteFor(ANode: TDockNode): TDockSite;
begin
  if FSiteOfNode.TryGetValue(ANode, Result) then
  begin
    Exit;
  end;

  Result := TDockSite.Create(Self);
  // Parent 를 가장 먼저 지정한다(윈도우 핸들 확보).
  Result.Parent := FHost;
  Result.Align := alNone;   // 배치 권위는 레이아웃 트리다
  Result.TabPosition := FTabPosition;
  Result.CompactTabs := FCompactTabs;
  // 탭 드래그 → T4 캡션 드래그와 동일한 드래그 세션(가이드 오버레이 + 도킹/플로팅 결정)으로 중계.
  Result.OnPanelDragStart := HandleSiteDragStart;
  Result.OnPanelDragMove := HandleSiteDragMove;
  Result.OnPanelDragEnd := HandleSiteDragEnd;
  Result.OnPanelReorder := HandleSiteReorder;
  Result.OnActivePanelChanged := HandleSiteActivePanelChanged;
  FSites.Add(Result);
  FSiteOfNode.Add(ANode, Result);
end;

function TDockManager.TakeSplitter(AIndex: Integer): TDockSplitter;
begin
  if AIndex < FSplitters.Count then
  begin
    Exit(FSplitters[AIndex]);
  end;

  Result := TDockSplitter.Create(Self);
  Result.Parent := FHost;
  Result.Align := alNone;
  Result.OnSplitDrag := HandleSplitDrag;
  FSplitters.Add(Result);
end;

function TDockManager.AxisExtent(const ARect: TRect; AOrientation: TDockOrientation): Integer;
begin
  if AOrientation = doHorizontal then
  begin
    Result := ARect.Width;
  end
  else
  begin
    Result := ARect.Height;
  end;
end;

procedure TDockManager.PlaceNode(ANode: TDockNode; AUsedSites: TList<TDockSite>;
  AUsedSplitters: TList<TDockSplitter>; var ASplitterIndex: Integer);
begin
  // 배치되는 모든 노드(리프·분할)에 소멸 통지를 건다 — 트리 재구성으로 이 노드가 해제될 때
  // 매니저의 노드→사이트/손잡이 매핑을 dangling 이 되기 전에 정리한다(AV 근본 원인 차단).
  ANode.OnDestroying := HandleNodeDestroying;

  if ANode.IsLeaf then
  begin
    var LSite := SiteFor(ANode);
    AUsedSites.Add(LSite);

    var LRect := ANode.Rect;
    LSite.Visible := (LRect.Width > 0) and (LRect.Height > 0);
    if LSite.Visible then
    begin
      LSite.SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
    end;

    // 이 존이 담아야 할 패널을 맞춘다 — 빠진 것은 넣고, 남는 것은 뺀다.
    for var I := LSite.PanelCount - 1 downto 0 do
    begin
      var LExisting := LSite.Panels[I];
      if ANode.IndexOfPanel(LExisting.PanelId) < 0 then
      begin
        LSite.RemovePanel(LExisting);
      end;
    end;

    for var I := 0 to ANode.PanelCount - 1 do
    begin
      var LPanel := FindPanel(ANode.Panels[I]);
      if Assigned(LPanel) and (LSite.FindPanel(LPanel.PanelId) = nil) then
      begin
        LSite.AddPanel(LPanel);
      end;
    end;

    // 활성 탭을 트리 상태에 맞춘다.
    var LActiveId := ANode.ActivePanel;
    if LActiveId <> '' then
    begin
      var LActive := LSite.FindPanel(LActiveId);
      if Assigned(LActive) then
      begin
        LSite.ActivePanel := LActive;
      end;
    end;

    Exit;
  end;

  // 분할 노드 — 자식들을 배치하고 경계마다 손잡이를 놓는다.
  { 주의: SplitterSize 는 96DPI 논리값이다 — 호스트 배율로 올려야 고배율에서 손잡이가 잡힌다. }
  var LSplitterPx := MulDiv(FSplitterSize, FHost.CurrentPPI, 96);
  var LHalf := LSplitterPx div 2;
  var LHorz := ANode.Orientation = doHorizontal;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    PlaceNode(ANode.Children[I], AUsedSites, AUsedSplitters, ASplitterIndex);
  end;

  // 손잡이는 자식 사이 경계에 걸친다. 접힌 자식(길이 0)의 경계에는 놓지 않는다.
  for var I := 0 to ANode.ChildCount - 2 do
  begin
    var LA := ANode.Children[I];
    var LB := ANode.Children[I + 1];
    if (AxisExtent(LA.Rect, ANode.Orientation) <= 0) or
       (AxisExtent(LB.Rect, ANode.Orientation) <= 0) then
    begin
      Continue;
    end;

    var LSplitter := TakeSplitter(ASplitterIndex);
    Inc(ASplitterIndex);
    AUsedSplitters.Add(LSplitter);

    var LLink: TSplitterLink;
    LLink.Node := ANode;
    LLink.ChildIndex := I;
    FSplitterLinks.AddOrSetValue(LSplitter, LLink);

    LSplitter.Orientation := ANode.Orientation;
    LSplitter.Visible := True;

    if LHorz then
    begin
      var LBoundary := LA.Rect.Right;
      LSplitter.SetBounds(LBoundary - LHalf, ANode.Rect.Top, LSplitterPx, ANode.Rect.Height);
    end
    else
    begin
      var LBoundary := LA.Rect.Bottom;
      LSplitter.SetBounds(ANode.Rect.Left, LBoundary - LHalf, ANode.Rect.Width, LSplitterPx);
    end;

    LSplitter.BringToFront;
  end;
end;

procedure TDockManager.PruneControls(AUsedSites: TList<TDockSite>;
  AUsedSplitters: TList<TDockSplitter>);
begin
  // 이번 배치에 쓰이지 않은 사이트 — 트리에서 사라진 존이다. 패널을 먼저 떼고 해제한다.
  for var I := FSites.Count - 1 downto 0 do
  begin
    var LSite := FSites[I];
    if AUsedSites.IndexOf(LSite) >= 0 then
    begin
      Continue;
    end;

    while LSite.PanelCount > 0 do
    begin
      LSite.RemovePanel(LSite.Panels[0]);
    end;

    // 매핑에서 이 사이트를 가리키는 노드 항목을 지운다.
    var LDeadKeys := TList<TDockNode>.Create;
    try
      for var LPair in FSiteOfNode do
      begin
        if LPair.Value = LSite then
        begin
          LDeadKeys.Add(LPair.Key);
        end;
      end;

      for var LKey in LDeadKeys do
      begin
        FSiteOfNode.Remove(LKey);
      end;
    finally
      LDeadKeys.Free;
    end;

    // 목록은 비소유이므로 목록에서 빼고 인스턴스는 명시적으로 해제한다
    // (Free 가 Owner 인 매니저의 컴포넌트 목록에서도 자동으로 제거한다).
    FSites.Delete(I);
    LSite.Free;
  end;

  // 남는 손잡이는 파괴하지 않고 숨겨 둔다(재배치마다 만들고 부수는 비용 회피 — 풀로 재사용).
  for var LSplitter in FSplitters do
  begin
    if AUsedSplitters.IndexOf(LSplitter) < 0 then
    begin
      LSplitter.Visible := False;
      FSplitterLinks.Remove(LSplitter);
    end;
  end;
end;

procedure TDockManager.Relayout;
begin
  if FUpdating or not Assigned(FHost) then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FUpdating := True;
  try
    // 자동숨김 스트립이 붙은 에지만큼 도크 영역을 안으로 줄인다. 스트립 자신은 에지에 배치.
    var LDock := FHost.ClientRect;
    for var LPair in FStrips do
    begin
      var LStrip := LPair.Value;
      if not LStrip.Visible then
      begin
        Continue;
      end;

      var LThick := LStrip.Thickness;
      case LPair.Key of
        daLeft:
          begin
            LStrip.SetBounds(LDock.Left, LDock.Top, LThick, LDock.Height);
            LDock.Left := LDock.Left + LThick;
          end;
        daRight:
          begin
            LStrip.SetBounds(LDock.Right - LThick, LDock.Top, LThick, LDock.Height);
            LDock.Right := LDock.Right - LThick;
          end;
        daTop:
          begin
            LStrip.SetBounds(LDock.Left, LDock.Top, LDock.Width, LThick);
            LDock.Top := LDock.Top + LThick;
          end;
        daBottom:
          begin
            LStrip.SetBounds(LDock.Left, LDock.Bottom - LThick, LDock.Width, LThick);
            LDock.Bottom := LDock.Bottom - LThick;
          end;
      end;

      LStrip.BringToFront;
    end;

    { 주의: 최소 영역 크기는 물리 픽셀이다 — 배율에 맞춰 키우지 않으면 200% 에서 영역이 제목줄보다 낮게 눌려
      제목이 잘리고 잡기도 어려웠다. 끌기(HandleSplitDrag)도 같은 값을 쓴다. }
    { 앱이 따로 정한 값은 건드리지 않는다 — 우리가 마지막으로 넣은 값 그대로일 때만 배율을 따라간다. }
    if FLayout.MinLeafSize = FAppliedMinLeaf then
    begin
      FAppliedMinLeaf := MulDiv(DOCK_MIN_LEAF_SIZE, FHost.CurrentPPI, 96);
      FLayout.MinLeafSize := FAppliedMinLeaf;
    end;

    FLayout.Compute(LDock);

    var LUsedSites := TList<TDockSite>.Create;
    var LUsedSplitters := TList<TDockSplitter>.Create;
    try
      var LSplitterIndex := 0;
      PlaceNode(FLayout.Root, LUsedSites, LUsedSplitters, LSplitterIndex);
      PruneControls(LUsedSites, LUsedSplitters);
    finally
      LUsedSplitters.Free;
      LUsedSites.Free;
    end;

    // 팝아웃 패널은 도크 영역 위에 겹치므로 마지막에 올린다.
    if FPoppedId <> '' then
    begin
      var LPop := FindPanel(FPoppedId);
      if Assigned(LPop) then
      begin
        LPop.BringToFront;
      end;
    end;
  finally
    FUpdating := False;
  end;

  SyncPinButtons;

  { 마지막 안전망 — 어느 경로로도 패널이 사라지지 않게 한다(위 remarks 참조). }
  EnsureNoOrphanPanels;

  { 호스트가 접고 펼치면 크기가 바뀌어 여기로 한 번 더 들어온다 — 그때는 같은 크기라 멈춘다. }
  DoHostSync;
  CheckShownAll;
end;

procedure TDockManager.CheckShownAll;
begin
  if (FPanels = nil) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  for var LPanel in FPanels.ToArray do
  begin
    LPanel.CheckShown;
  end;
end;

procedure TDockManager.DoHostSync;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnHostSync) then
  begin
    FOnHostSync(Self);
  end;
end;

class procedure TDockManager.HostSyncAll;
begin
  if FManagers = nil then
  begin
    Exit;
  end;

  for var LManager in FManagers.ToArray do
  begin
    LManager.DoHostSync;
  end;
end;

procedure TDockManager.BeginDragSession;
begin
  if FInDragSession then
  begin
    Exit;
  end;

  FInDragSession := True;
  Inc(FDragSessions);
  HostSyncAll;
end;

procedure TDockManager.EndDragSession;
begin
  if not FInDragSession then
  begin
    Exit;
  end;

  FInDragSession := False;
  Dec(FDragSessions);
  HostSyncAll;
end;

class function TDockManager.DragSessionActive: Boolean;
begin
  Result := FDragSessions > 0;
end;

function TDockManager.IsEmpty: Boolean;
begin
  Result := Length(FLayout.AllPanels) = 0;
end;

procedure TDockManager.HandleSiteActivePanelChanged(ASender: TDockSite);
begin
  { 배치 중에는 매니저가 트리 값을 사이트에 내려 주는 중이라 되받을 것이 없다. }
  if FUpdating then
  begin
    Exit;
  end;

  { 주의: 트리도 맞춘다 — 사이트만 바뀌고 트리가 옛 활성 판을 들고 있으면 다음 배치
    (창 크기만 바꿔도 돈다)가 사람이 누른 탭을 옛 탭으로 되돌린다. }
  var LActive := ASender.ActivePanel;
  if Assigned(LActive) then
  begin
    for var LPair in FSiteOfNode do
    begin
      if LPair.Value <> ASender then
      begin
        Continue;
      end;

      var LIndex := LPair.Key.IndexOfPanel(LActive.PanelId);
      if (LIndex >= 0) and (LPair.Key.ActiveIndex <> LIndex) then
      begin
        LPair.Key.ActiveIndex := LIndex;
        DoLayoutChanged;
      end;

      Break;
    end;
  end;

  CheckShownAll;
end;

procedure TDockManager.EnsureNoOrphanPanels;
begin
  if FUpdating or FRescuing or (csDestroying in ComponentState) or (FPanels = nil) then
  begin
    Exit;
  end;

  { 주의: 한 번의 재배치에 <b>한 번만</b> 구조한다. 되살렸는데도 배치가 안 되는 상황이면
    다시 시도해도 같은 결과라 무한 루프가 된다 — 로그만 남기고 멈춘다. }
  FRescuing := True;
  try
    DoRescueOrphans;
  finally
    FRescuing := False;
  end;
end;

procedure TDockManager.DoRescueOrphans;
begin
  { 주의: 호스트가 아직 화면에 없으면 손대지 않는다 — 구성 중에는 패널이 트리에 들어갔어도
    부모가 아직 없을 수 있다. 그 상태를 "사라짐" 으로 보고 다시 넣으면 <b>앱이 짜 둔 배치가
    바뀐다</b>(분할로 만든 존이 탭 합류로 바뀌는 것을 실측했다 — 자동화 테스트가 잡았다). }
  if not Assigned(FHost) or not FHost.HandleAllocated then
  begin
    Exit;
  end;

  var LRescued := False;

  { 목록이 재배치 중 바뀔 수 있으므로 스냅샷으로 순회한다. }
  for var LPanel in FPanels.ToArray do
  begin
    if not Assigned(LPanel) or (LPanel.PanelId = '') then
    begin
      Continue;
    end;

    { 플로팅 창 안 · 자동숨김 스트립에 접힌 상태는 정상이다.
      주의: 어디든 제자리에 있으면 "닫힘" 표시를 지운다 — 어느 경로로 돌아왔든 자동으로 맞는다. }
    if FFloatOfPanel.ContainsKey(LPanel.PanelId) or FHiddenEdge.ContainsKey(LPanel.PanelId) then
    begin
      FUndocked.Remove(LPanel.PanelId);
      FEverPlaced.AddOrSetValue(LPanel.PanelId, True);
      Continue;
    end;

    { 주의: 트리에 있으면 그것으로 충분하다. 부모까지 함께 보면 안 된다 — 배치가 끝나기 전
      (핸들 생성 전·크기 0 등) 부모가 잠깐 비어 있을 수 있고, 그때 "고아" 로 오인해 다시
      넣으면 앱이 짜 둔 구조가 바뀐다. }
    if Assigned(FLayout.FindLeafOf(LPanel.PanelId)) then
    begin
      FUndocked.Remove(LPanel.PanelId);
      FEverPlaced.AddOrSetValue(LPanel.PanelId, True);
      Continue;
    end;

    { 사용자가 닫은 패널은 그대로 둔다 — 되살리면 닫기 버튼이 동작하지 않는 것처럼 보인다. }
    if FUndocked.ContainsKey(LPanel.PanelId) then
    begin
      Continue;
    end;

    { 주의: 한 번도 배치된 적 없으면 아직 앱이 배치하는 중이다 — 손대지 않는다(위 remarks). }
    if not FEverPlaced.ContainsKey(LPanel.PanelId) then
    begin
      Continue;
    end;

    { 여기 오면 어디에도 없다 = 화면에서 사라진 패널. 트리에 다시 넣는다. }
    if FLayout.Root.IsLeaf and (FLayout.Root.PanelCount = 0) then
    begin
      FLayout.AddFirstPanel(LPanel.PanelId);
    end
    else
    begin
      var LAnchor := FirstPanelOf(FLayout.Root);
      if LAnchor = '' then
      begin
        FLayout.AddFirstPanel(LPanel.PanelId);
      end
      else
      begin
        FLayout.DockPanel(FLayout.FindLeafOf(LAnchor), daCenter, LPanel.PanelId);
      end;
    end;

    LRescued := True;
    { 로그는 남긴다 — 안전망이 실제로 도는 경로가 있으면 그 자체가 결함 신호다. }
    TLog.Instance.Warn('도크: 고아 패널을 되살렸습니다 — ' + LPanel.PanelId, 'Dock');
  end;

  if not LRescued then
  begin
    Exit;
  end;

  { 되살린 것이 있으면 한 번 더 배치한다. 이때는 트리에 들어가 있으므로 재귀하지 않는다
    (다음 호출에서 위 Continue 로 빠진다). }
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.HandleSplitDrag(ASender: TDockSplitter; ADelta: Integer);
begin
  var LLink: TSplitterLink;
  if not FSplitterLinks.TryGetValue(ASender, LLink) then
  begin
    Exit;
  end;

  var LNode := LLink.Node;
  if (LLink.ChildIndex < 0) or (LLink.ChildIndex + 1 >= LNode.ChildCount) then
  begin
    Exit;
  end;

  var LA := LNode.Children[LLink.ChildIndex];
  var LB := LNode.Children[LLink.ChildIndex + 1];

  var LExtentA := AxisExtent(LA.Rect, LNode.Orientation);
  var LExtentB := AxisExtent(LB.Rect, LNode.Orientation);

  { 최소 크기 아래로는 밀 수 없다 — 두 이웃 모두 지킨다. 주의: 넘는 변위는 버리지 않고 <b>한계까지 잘라</b> 쓴다 — 통째로
    버리면 지연 모드에서 최소 폭 너머로 끌어 놓았을 때 크기가 전혀 바뀌지 않았고, 빠르게 끈 한 번의 증분이 여유보다 크면
    최소 폭에 못 미친 채 멈췄다. }
  var LMin := FLayout.MinLeafSize;
  var LLo := LMin - LExtentA;
  var LHi := LExtentB - LMin;
  if LLo > LHi then
  begin
    Exit;
  end;

  var LDelta := ADelta;
  if LDelta < LLo then
  begin
    LDelta := LLo;
  end;

  if LDelta > LHi then
  begin
    LDelta := LHi;
  end;

  if LDelta = 0 then
  begin
    Exit;
  end;

  var LNewA := LExtentA + LDelta;
  var LNewB := LExtentB - LDelta;

  // 끌린 쪽은 고정 픽셀로 못박는다(IDE 도크 관례 — 드래그로 정한 폭은 리사이즈에도 유지).
  LA.Size := TDockSize.Pixel(LNewA);

  // 반대쪽이 나머지를 흡수하는 fr 이면 건드리지 않는다. 고정/비율이면 함께 갱신해야
  // 합이 어긋나지 않는다.
  { 주의: 나머지를 흡수하는 fr 이 반대쪽 하나뿐일 때만 그대로 둔다 — 다른 fr 형제가 있으면 남은 자리를 그들과 나눠,
    끌지 않은 옆 분할선까지 움직였다. 그때는 반대쪽도 픽셀로 못박는다. }
  var LOtherFr := False;
  for var I := 0 to LNode.ChildCount - 1 do
  begin
    var LChild := LNode.Children[I];
    if (LChild <> LA) and (LChild <> LB) and (LChild.Size.Kind = dskFraction) then
    begin
      LOtherFr := True;
      Break;
    end;
  end;

  if (LB.Size.Kind <> dskFraction) or LOtherFr then
  begin
    LB.Size := TDockSize.Pixel(LNewB);
  end;

  Relayout;
end;

procedure TDockManager.HandlePanelCloseRequest(ASender: TDockPanel);
begin
  { 주의: 사이트 경로(HandlePanelClose)와 <b>같은 곳</b>으로 보낸다 — 닫는다는 뜻이 두
    갈래로 갈리면 한쪽만 고쳐지는 날이 온다.
    주의: <c>UndockPanel</c> 은 플로팅 창도 함께 정리한다. }
  if Assigned(ASender) then
  begin
    UndockPanel(ASender.PanelId);
  end;
end;

procedure TDockManager.HandleSiteDragStart(ASender: TDockSite; APanel: TDockPanel;
  const AScreenPos: TPoint);
begin
  // 탭 드래그를 캡션 드래그(T4)와 동일한 세션으로 태운다 — 가이드 오버레이(존 크기 프리뷰 +
  // 방향 다이아몬드)가 표시되고, 놓는 위치에 따라 재도킹/플로팅이 결정된다.
  HandlePanelDragStart(APanel, AScreenPos);
end;

procedure TDockManager.HandleSiteDragMove(ASender: TDockSite; APanel: TDockPanel;
  const AScreenPos: TPoint);
begin
  HandlePanelDragMove(APanel, AScreenPos);
end;

procedure TDockManager.HandleSiteDragEnd(ASender: TDockSite; APanel: TDockPanel;
  const AScreenPos: TPoint);
begin
  HandlePanelDragEnd(APanel, AScreenPos);
end;

procedure TDockManager.HandleSiteReorder(ASender: TDockSite; APanel: TDockPanel;
  ANewIndex: Integer);
begin
  { 드래그 세션을 정리한다 — 재정렬로 끝났으므로 도킹 판정은 쓰지 않는다. }
  EndDragSession;
  FGuides.EndSession;
  FGhost.Hide;
  FDragBlocked := False;
  FDragPanelId := '';
  FDragTargetId := '';
  FDragArea := daNone;

  var LLeaf := FLayout.FindLeafOf(APanel.PanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  if not LLeaf.MovePanel(APanel.PanelId, ANewIndex) then
  begin
    Exit;
  end;

  { 사이트의 패널 목록도 같은 순서로 맞춘다 — 트리와 화면이 어긋나면 탭 캡션이 뒤바뀐다. }
  ASender.MovePanel(APanel, ANewIndex);

  Relayout;
  DoLayoutChanged;
end;

function TDockManager.NearestEdge(const AZone: TRect): TDockArea;
begin
  // 호스트가 바깥 변을 알려 줬으면 그쪽이다(PreferredHideEdge 설명).
  if FPreferredHideEdge <> daNone then
  begin
    Exit(FPreferredHideEdge);
  end;

  var LHost := FHost.ClientRect;
  var LZCX := (AZone.Left + AZone.Right) div 2;
  var LZCY := (AZone.Top + AZone.Bottom) div 2;

  // 존 중심에서 각 변까지 거리 — 가장 가까운 변이 접힐 에지.
  var LLeft := LZCX - LHost.Left;
  var LRight := LHost.Right - LZCX;
  var LTop := LZCY - LHost.Top;
  var LBottom := LHost.Bottom - LZCY;

  var LMin := LLeft;
  Result := daLeft;
  if LRight < LMin then
  begin
    LMin := LRight;
    Result := daRight;
  end;

  if LTop < LMin then
  begin
    LMin := LTop;
    Result := daTop;
  end;

  if LBottom < LMin then
  begin
    Result := daBottom;
  end;
end;

function TDockManager.StripFor(AEdge: TDockArea): TAutoHideStrip;
begin
  if FStrips.TryGetValue(AEdge, Result) then
  begin
    Exit;
  end;

  Result := TAutoHideStrip.Create(Self);
  // Parent 를 가장 먼저 지정한다(윈도우 핸들 확보).
  Result.Parent := FHost;
  Result.Align := alNone;
  Result.Edge := AEdge;
  Result.OnTabClick := HandleStripTabClick;
  FStrips.Add(AEdge, Result);
end;

procedure TDockManager.SetShowAutoHideStrips(AValue: Boolean);
begin
  if FShowAutoHideStrips = AValue then
  begin
    Exit;
  end;

  FShowAutoHideStrips := AValue;
  RebuildStrips;
  Relayout;
end;

procedure TDockManager.RebuildStrips;
begin
  // 모든 스트립을 비운다.
  for var LPair in FStrips do
  begin
    LPair.Value.ClearTabs;
  end;

  { 숨김 패널을 에지별 스트립 탭으로 채운다 — 한 존(탭 묶음)에서 접힌 것끼리 붙여 두고, 묶음 사이는
    띠가 간격을 둔다(d7studio). 같은 묶음: 다시 고정할 때 탭으로 합류할 상대(FLastDock 의 daCenter)가
    같은 에지에 숨어 있다. }
  var LGroupOf := TDictionary<string, string>.Create;
  try
    var LRootOf := function(const AId: string): string
      begin
        Result := AId;
        var LNext: string;
        var LSteps := 0;
        while LGroupOf.TryGetValue(Result, LNext) and (LNext <> Result) and (LSteps < 64) do
        begin
          Result := LNext;
          Inc(LSteps);
        end;
      end;
    for var LPair in FHiddenEdge do
    begin
      LGroupOf.AddOrSetValue(LPair.Key, LPair.Key);
    end;
    for var LPair in FHiddenEdge do
    begin
      var LLast: TPair<string, TDockArea>;
      var LOtherEdge: TDockArea;
      if FLastDock.TryGetValue(LPair.Key, LLast) and (LLast.Value = daCenter) and
        FHiddenEdge.TryGetValue(LLast.Key, LOtherEdge) and (LOtherEdge = LPair.Value) then
      begin
        var LMine := LRootOf(LPair.Key);
        var LTheirs := LRootOf(LLast.Key);
        if LMine <> LTheirs then
        begin
          LGroupOf[LMine] := LTheirs;
        end;
      end;
    end;
    { 묶음 순서는 처음 나온 차례, 묶음 안은 숨긴 차례 그대로 }
    var LRoots := TList<string>.Create;
    try
      for var LPair in FHiddenEdge do
      begin
        var LRoot := LRootOf(LPair.Key);
        if not LRoots.Contains(LRoot) then
        begin
          LRoots.Add(LRoot);
        end;
      end;
      for var LRoot in LRoots do
      begin
        var LFirst := True;
        for var LPair in FHiddenEdge do
        begin
          if LRootOf(LPair.Key) <> LRoot then
          begin
            Continue;
          end;
          var LStrip := StripFor(LPair.Value);
          var LPanel := FindPanel(LPair.Key);
          var LTitle := LPair.Key;
          if Assigned(LPanel) and (LPanel.Title <> '') then
          begin
            LTitle := LPanel.Title;
          end;

          LStrip.AddTab(LPair.Key, LTitle, LFirst);
          LFirst := False;
        end;
      end;
    finally
      LRoots.Free;
    end;
  finally
    LGroupOf.Free;
  end;

  // 탭이 하나도 없는 스트립은 숨긴다(도크 영역 회복). 띠를 끈 매니저는 늘 숨긴다.
  for var LPair in FStrips do
  begin
    LPair.Value.Visible := FShowAutoHideStrips and (LPair.Value.TabCount > 0);
  end;
end;

function TDockManager.ResolveHideEdge(APanel: TDockPanel; AEdge: TDockArea): TDockArea;
begin
  { 주의: 접히는 에지도 허용 방향을 따른다 — [daBottom] 만 허용한 패널이 왼쪽 에지로 접히면
    다시 펼 때 그쪽에 붙게 되어 제약이 무너진다. }
  var LAllowedEdges := APanel.AllowedAreas * [daLeft, daRight, daTop, daBottom];
  if AEdge in LAllowedEdges then
  begin
    Exit(AEdge);
  end;

  Result := daNone;
  for var LTry := daLeft to daBottom do
  begin
    if LTry in LAllowedEdges then
    begin
      Exit(LTry);
    end;
  end;
end;

procedure TDockManager.HidePanelToEdge(const APanelId: string; AEdge: TDockArea);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 이미 숨김/플로팅이면 무시.
  if FHiddenEdge.ContainsKey(APanelId) or FFloatOfPanel.ContainsKey(APanelId) then
  begin
    Exit;
  end;

  var LLeaf := FLayout.FindLeafOf(APanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  var LWanted := AEdge;
  if LWanted = daNone then
  begin
    LWanted := NearestEdge(LLeaf.Rect);
  end;

  var LEdge := ResolveHideEdge(LPanel, LWanted);
  if LEdge = daNone then
  begin
    LPanel.Pinned := True;   { 접을 곳이 없다 — 핀을 되돌려 도크에 남긴다 }
    Exit;
  end;

  { 다시 고정할 때 돌아갈 자리를 기억한다(RestoreHidden) — 닫기(UndockPanel)와 같다. 기억하지 않으면 탭으로
    묶여 있던 판이 고정할 때 옆에 나란히 붙는다. }
  RememberLocation(APanelId);
  FLayout.RemovePanel(APanelId);
  FHiddenEdge.Add(APanelId, LEdge);

  { 주의: 핀 모양도 함께 맞춘다 — 프로그램으로 접으면(AutoHide) 판이 Pinned=True 인 채 남아,
    펼친 판의 핀을 한 번 눌러도 「접기」로 읽혀 아무 일도 없고 두 번째에야 도크로 돌아왔다. }
  LPanel.Pinned := False;

  // 화면에서 떼어낸다(스트립 탭으로만 표시).
  LPanel.Parent := nil;

  RebuildStrips;
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.PopOutPanel(const APanelId: string);
begin
  var LEdge: TDockArea;
  if not FHiddenEdge.TryGetValue(APanelId, LEdge) then
  begin
    Exit;
  end;

  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 재클릭이면 접는다(토글).
  if SameText(FPoppedId, APanelId) then
  begin
    CollapsePopout;
    Exit;
  end;

  // 다른 게 팝아웃 중이면 먼저 접는다.
  if FPoppedId <> '' then
  begin
    CollapsePopout;
  end;

  FPoppedId := APanelId;
  FPopArmed := False;

  // 팝아웃 크기·위치 — 에지에서 안쪽으로 고정 폭/높이. 스트립 두께만큼 비켜 놓는다.
  var LStrip := StripFor(LEdge);
  // 펼친 판의 탭을 활성 모양으로(문서 탭과 같은 규칙).
  LStrip.ActiveTabId := APanelId;
  var LThick := 0;
  if LStrip.Visible then
  begin
    LThick := LStrip.Thickness;
  end;

  var LPopSize := MulDiv(DOCK_POPOUT_EXTENT, FHost.CurrentPPI, 96);

  { 주의: <b>호스트 안에 펼치고, 호스트가 띠 두께로 접혀 있으면 펼치는 동안만 넓혀 달라고 한다</b>(OnHostSync →
    TDockHost.HandleHostSync 가 PoppedPanelId 를 본다). 판을 폼 위로 옮겨 겹쳐 띄우지 않는다.
    주의: 펼친 판이 안 그려지면 배치 방식이 아니라 D2D 렌더타깃 세대를 의심한다
    (Vcl.Direct2D TD2DCanvas.AttachTarget).
    넓히기를 위치 계산보다 먼저 해야 LDock 이 넓어진 폭을 본다. }
  DoHostSync;
  var LDock := FHost.ClientRect;

  LPanel.Parent := FHost;
  // 같은 호스트 안이라 보통은 할 일이 없다 — 폼의 기록 배율이 창의 실제 배율과 어긋난 순간만 메운다.
  DockMatchPPI(LPanel);
  LPanel.ShowCaption := True;
  LPanel.Align := alNone;

  case LEdge of
    daLeft:
      begin
        LPanel.SetBounds(LDock.Left + LThick, LDock.Top, LPopSize, LDock.Height);
      end;
    daRight:
      begin
        LPanel.SetBounds(LDock.Right - LThick - LPopSize, LDock.Top, LPopSize, LDock.Height);
      end;
    daTop:
      begin
        LPanel.SetBounds(LDock.Left, LDock.Top + LThick, LDock.Width, LPopSize);
      end;
    daBottom:
      begin
        LPanel.SetBounds(LDock.Left, LDock.Bottom - LThick - LPopSize, LDock.Width, LPopSize);
      end;
  end;

  LPanel.Visible := True;
  LPanel.BringToFront;

  // 커서 이탈 감시 시작.
  FPopTimer.Enabled := True;
  CheckShownAll;
end;

procedure TDockManager.CollapsePopout;
begin
  if FPoppedId = '' then
  begin
    Exit;
  end;

  FPopTimer.Enabled := False;

  // 띠의 활성 탭 표시를 거둔다 — 접힌 판은 모두 비활성 모양이다.
  for var LPair in FStrips do
  begin
    LPair.Value.ActiveTabId := '';
  end;

  var LPanel := FindPanel(FPoppedId);
  FPoppedId := '';

  if Assigned(LPanel) then
  begin
    // 다시 스트립 탭으로만 — 화면에서 뗀다.
    LPanel.Parent := nil;
  end;

  // 펼치는 동안 넓혔던 호스트를 띠 두께로 되돌린다(PopOutPanel 참조).
  DoHostSync;
  CheckShownAll;
end;

procedure TDockManager.ForgetHiddenPanel(const APanelId: string);
begin
  if (APanelId = '') or not Assigned(FHiddenEdge) or not FHiddenEdge.ContainsKey(APanelId) then
  begin
    Exit;
  end;

  if SameText(FPoppedId, APanelId) then
  begin
    CollapsePopout;
  end;

  FHiddenEdge.Remove(APanelId);

  if not (csDestroying in ComponentState) and Assigned(FHost) and not (csDestroying in FHost.ComponentState) then
  begin
    RebuildStrips;
    Relayout;
  end;
end;

procedure TDockManager.RestoreHidden(const APanelId: string);
begin
  var LEdge: TDockArea;
  if not FHiddenEdge.TryGetValue(APanelId, LEdge) then
  begin
    Exit;
  end;

  // 팝아웃 중이면 정리 — 띠의 활성 탭 표시까지 거둬야 다시 접었을 때 탭이 펼친 모양으로 남지 않는다.
  if SameText(FPoppedId, APanelId) then
  begin
    CollapsePopout;
  end;

  FHiddenEdge.Remove(APanelId);

  var LPinned := FindPanel(APanelId);
  if Assigned(LPinned) then
  begin
    LPinned.Pinned := True;   // Pin() 으로 되돌릴 때도 핀 모양이 도크 상태와 맞게(HidePanelToEdge 참조)
  end;

  { 도크에 다시 붙인다(접을 때 HidePanelToEdge 가 RememberLocation 으로 기억해 둔다). 탭 묶음이 먼저다:
    ① 내 기억이 「그 판과 같은 탭」이고 그 판이 도크에 있으면 그 탭에,
    ② 「나와 같은 탭이었다」고 기억하는 판이 도크에 있으면 그 탭에 — 둘 다 접은 뒤 하나씩 고정하면, 나중에
       접힌 판은 그때 혼자라 「이웃 옆」을 기억하므로 ①만으로는 다시 묶이지 않는다,
    ③ 내 기억이 분할이면 그 자리에, ④ 그것도 없으면 접혔던 에지 방향으로. 도크가 비었으면 첫 패널. }
  var LHint: TPair<string, TDockArea>;
  var LHasHint := FLastDock.TryGetValue(APanelId, LHint) and (LHint.Key <> '') and
    Assigned(FLayout.FindLeafOf(LHint.Key));

  var LBackRef := '';
  for var LPair in FLastDock do
  begin
    if SameText(LPair.Value.Key, APanelId) and (LPair.Value.Value = daCenter) and
       Assigned(FLayout.FindLeafOf(LPair.Key)) then
    begin
      LBackRef := LPair.Key;
      Break;
    end;
  end;

  var LPanels := FLayout.AllPanels;
  if LHasHint and (LHint.Value = daCenter) then
  begin
    FLayout.DockPanel(FLayout.FindLeafOf(LHint.Key), daCenter, APanelId);
  end
  else
  if LBackRef <> '' then
  begin
    FLayout.DockPanel(FLayout.FindLeafOf(LBackRef), daCenter, APanelId);
  end
  else
  if LHasHint then
  begin
    FLayout.DockPanel(FLayout.FindLeafOf(LHint.Key), LHint.Value, APanelId);
  end
  else
  if Length(LPanels) = 0 then
  begin
    FLayout.AddFirstPanel(APanelId);
  end
  else
  begin
    // 그 에지 방향으로 대표 패널(첫 리프)을 기준 분할.
    var LLeaves := TList<TDockNode>.Create;
    try
      FLayout.Root.CollectLeaves(LLeaves);
      var LTargetId := '';
      if (LLeaves.Count > 0) and (LLeaves[0].PanelCount > 0) then
      begin
        LTargetId := LLeaves[0].Panels[0];
      end;

      if LTargetId <> '' then
      begin
        var LTarget := FLayout.FindLeafOf(LTargetId);
        FLayout.DockPanel(LTarget, LEdge, APanelId);
      end
      else
      begin
        FLayout.AddFirstPanel(APanelId);
      end;
    finally
      LLeaves.Free;
    end;
  end;

  RebuildStrips;
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.HandlePanelPin(ASender: TDockPanel);
begin
  // Pinned 는 이미 토글된 뒤다(패널 DoPinToggle 이 반전 후 통지).
  if ASender.Pinned then
  begin
    // 핀 = 도크로 복귀(자동숨김 상태였을 때만 의미).
    if FHiddenEdge.ContainsKey(ASender.PanelId) then
    begin
      RestoreHidden(ASender.PanelId);
    end;
  end
  else
  begin
    { 움직일 수 없는 판은 가장자리로 접지 않는다. 판이 이미 Pinned 를 뒤집어 통지했으므로
      되돌려 놓아야 캡션의 핀 모양과 실제 상태가 갈리지 않는다. }
    if not IsMovable(ASender) then
    begin
      ASender.Pinned := True;
      Exit;
    end;

    // 핀 해제 = 자동숨김(도크에 있을 때만; 플로팅은 대상 아님).
    if not FFloatOfPanel.ContainsKey(ASender.PanelId) then
    begin
      HidePanelToEdge(ASender.PanelId);
    end;
  end;
end;

procedure TDockManager.HandleStripTabClick(ASender: TAutoHideStrip; const APanelId: string);
begin
  PopOutPanel(APanelId);
end;

procedure TDockManager.AutoHide(const APanelId: string);
begin
  if not IsMovable(FindPanel(APanelId)) then
  begin
    Exit;
  end;

  HidePanelToEdge(APanelId);
end;

procedure TDockManager.AutoHideTo(const APanelId: string; AEdge: TDockArea);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  if FHiddenEdge.ContainsKey(APanelId) or FFloatOfPanel.ContainsKey(APanelId) then
  begin
    Exit;
  end;

  if Assigned(FLayout.FindLeafOf(APanelId)) then
  begin
    HidePanelToEdge(APanelId, AEdge);
    Exit;
  end;

  var LEdge := ResolveHideEdge(LPanel, AEdge);
  if LEdge = daNone then
  begin
    Exit;
  end;

  FHiddenEdge.Add(APanelId, LEdge);
  LPanel.Pinned := False;
  LPanel.Parent := nil;

  RebuildStrips;
  Relayout;
  DoLayoutChanged;
end;

function TDockManager.IsFloating(const APanelId: string): Boolean;
begin
  Result := FFloatOfPanel.ContainsKey(APanelId);
end;

function TDockManager.StripForTest(AEdge: TDockArea): TAutoHideStrip;
begin
  Result := StripFor(AEdge);
end;

function TDockManager.FloatFormForTest(const APanelId: string): TDockFloatForm;
begin
  if not FFloatOfPanel.TryGetValue(APanelId, Result) then
  begin
    Result := nil;
  end;
end;

procedure TDockManager.PopOut(const APanelId: string);
begin
  PopOutPanel(APanelId);
end;

procedure TDockManager.Pin(const APanelId: string);
begin
  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    RestoreHidden(APanelId);
  end;
end;

procedure TDockManager.HandleNodeDestroying(ANode: TDockNode);
begin
  // 노드는 아직 살아 있다(Destroy 진입 직후) — 포인터 해시가 유효하므로 Remove 가 안전하다.
  if Assigned(FSiteOfNode) then
  begin
    FSiteOfNode.Remove(ANode);
  end;

  // 이 노드를 참조하는 손잡이 링크도 정리한다(분할 노드 해제 시).
  if Assigned(FSplitterLinks) then
  begin
    var LDead := TList<TDockSplitter>.Create;
    try
      for var LPair in FSplitterLinks do
      begin
        if LPair.Value.Node = ANode then
        begin
          LDead.Add(LPair.Key);
        end;
      end;

      for var LKey in LDead do
      begin
        FSplitterLinks.Remove(LKey);
      end;
    finally
      LDead.Free;
    end;
  end;
end;

function TDockManager.HiddenCount: Integer;
begin
  Result := FHiddenEdge.Count;
end;

function TDockManager.IsHidden(const APanelId: string): Boolean;
begin
  Result := FHiddenEdge.ContainsKey(APanelId);
end;

function TDockManager.PoppedPanelId: string;
begin
  Result := FPoppedId;
end;

function TDockManager.IsMovable(APanel: TDockPanel): Boolean;
begin
  Result := Assigned(APanel) and APanel.Movable and not FLayoutLocked;
end;

function TDockManager.SitesForTest: TArray<TDockSite>;
begin
  Result := FSites.ToArray;
end;

procedure TDockManager.SimulateDragForTest(APanel: TDockPanel; const AScreenDrop: TPoint);
begin
  var LStart := APanel.ClientToScreen(TPoint.Create(APanel.Width div 2, APanel.Height div 2));
  HandlePanelDragStart(APanel, LStart);
  HandlePanelDragMove(APanel, AScreenDrop);
  HandlePanelDragEnd(APanel, AScreenDrop);
end;

procedure TDockManager.BeginDragForTest(APanel: TDockPanel);
begin
  BeginDragSession;
end;

procedure TDockManager.EndDragForTest;
begin
  EndDragSession;
end;

procedure TDockManager.SetLayoutLocked(AValue: Boolean);
begin
  FLayoutLocked := AValue;
  SyncPinButtons;
end;

procedure TDockManager.SetTabPosition(AValue: TTabPosition);
begin
  FTabPosition := AValue;
  for var LSite in FSites do
  begin
    LSite.TabPosition := AValue;
  end;
end;

procedure TDockManager.SetCompactTabs(AValue: Boolean);
begin
  if FCompactTabs = AValue then
    Exit;
  FCompactTabs := AValue;
  for var Site in FSites do
    Site.CompactTabs := AValue;
end;

procedure TDockManager.SyncPinButtons;
begin
  for var LPanel in FPanels do
  begin
    if FFloatOfPanel.ContainsKey(LPanel.PanelId) then
    begin
      LPanel.ShowPinButton := False;
    end
    else
    begin
      LPanel.ShowPinButton := IsMovable(LPanel) or FHiddenEdge.ContainsKey(LPanel.PanelId);
    end;
  end;
  for var Site in FSites do
    Site.RefreshTabActions;
end;

procedure TDockManager.HandlePopTimer(ASender: TObject);
begin
  // 종료 중이면 아무 것도 참조하지 않는다.
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if FPoppedId = '' then
  begin
    FPopTimer.Enabled := False;
    Exit;
  end;

  { 앱이 펼친 판을 숨기거나 없앴으면 접는다 — 그냥 나가면 호스트가 넓혀진 채 타이머가 끝없이 돈다. }
  var LPanel := FindPanel(FPoppedId);
  if not Assigned(LPanel) or not LPanel.Visible then
  begin
    CollapsePopout;
    Exit;
  end;

  var LCursor: TPoint;
  if not GetCursorPos(LCursor) then
  begin
    Exit;
  end;

  if ShouldCollapsePopout(LCursor) then
  begin
    CollapsePopout;
  end;
end;

function TDockManager.ShouldCollapsePopout(const ACursor: TPoint): Boolean;
begin
  Result := False;
  var LPanel := FindPanel(FPoppedId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 커서가 팝아웃 패널 위에 있으면 유지. 스트립 위(재-호버)도 유지.
  var LPanelScreen := TRect.Create(
    LPanel.ClientToScreen(TPoint.Create(0, 0)),
    LPanel.ClientToScreen(TPoint.Create(LPanel.Width, LPanel.Height)));
  if LPanelScreen.Contains(ACursor) then
  begin
    FPopArmed := True;
    Exit;
  end;

  var LEdge: TDockArea;
  if FHiddenEdge.TryGetValue(FPoppedId, LEdge) then
  begin
    var LStrip: TAutoHideStrip;
    if FStrips.TryGetValue(LEdge, LStrip) and LStrip.Visible then
    begin
      var LStripScreen := TRect.Create(
        LStrip.ClientToScreen(TPoint.Create(0, 0)),
        LStrip.ClientToScreen(TPoint.Create(LStrip.Width, LStrip.Height)));
      if LStripScreen.Contains(ACursor) then
      begin
        FPopArmed := True;
        Exit;
      end;
    end;
  end;

  // 판 안에서 일하는 중이면 둔다 — 포커스가 판 밖으로 나가면 그때 접힌다.
  var LFocused := Screen.ActiveControl;
  if Assigned(LFocused) and LPanel.ContainsControl(LFocused) then
  begin
    FPopArmed := True;
    Exit;
  end;

  // 끌기·누름 도중(제목줄 끌기, 글 끌어 고르기, 펼친 목록)은 놓을 때까지 둔다.
  if FInDragSession or (GetCapture <> 0) or (GetAsyncKeyState(VK_LBUTTON) < 0) then
  begin
    Exit;
  end;

  Result := FPopArmed;
end;

function TDockManager.PreviewRectFor(const AZone: TRect; AArea: TDockArea): TRect;
begin
  // 방향에 따라 존의 절반을 프리뷰로 삼는다. daCenter(탭 합류)는 존 전체.
  Result := AZone;
  case AArea of
    daLeft:
      begin
        Result.Right := AZone.Left + AZone.Width div 2;
      end;
    daRight:
      begin
        Result.Left := AZone.Left + AZone.Width div 2;
      end;
    daTop:
      begin
        Result.Bottom := AZone.Top + AZone.Height div 2;
      end;
    daBottom:
      begin
        Result.Top := AZone.Top + AZone.Height div 2;
      end;
  end;
end;

function TDockManager.DropInfoAt(APanel: TDockPanel; const AScreenPos: TPoint;
  out AZoneScreen, APreviewScreen: TRect; out AArea: TDockArea; out ATargetId: string;
  out AAllowed: TDockAreas): Boolean;
begin
  Result := False;
  AZoneScreen := TRect.Empty;
  APreviewScreen := TRect.Empty;
  AArea := daNone;
  ATargetId := '';
  AAllowed := [];

  { 끌고 있는 패널의 제약을 먼저 확인한다 — 받을 수 없는 도크면 존 자체를 내놓지 않는다. }
  if not AcceptsPanel(APanel) then
  begin
    Exit;
  end;

  var LClient := FHost.ScreenToClient(AScreenPos);

  var LLeaf: TDockNode;
  var LArea: TDockArea;
  if not FLayout.DropTargetAt(LClient, LLeaf, LArea) then
  begin
    Exit;
  end;

  // 기준 존의 대표 패널(활성, 없으면 첫 패널)을 도킹 기준으로 삼는다.
  ATargetId := LLeaf.ActivePanel;
  if ATargetId = '' then
  begin
    if LLeaf.PanelCount > 0 then
    begin
      ATargetId := LLeaf.Panels[0];
    end
    else
    begin
      // 빈 도크(패널을 모두 떼어냄) — 호스트 전체를 대상 존으로 삼아 첫 패널로 재도킹한다.
      // 대표 패널이 없으므로 ATargetId 는 '' 로 두고(HandlePanelDragEnd/RedockFloating 이
      // '빈 도크' 로 인식해 AddFirstPanel 경로를 탄다), 존·프리뷰는 도크 전체로 한다.
      { 주의: 빈 도크에 <b>첫 패널</b>로 넣는 것은 방향 개념이 아니다 — 나눌 상대가 없다.
        그래서 AllowedAreas 로 거르지 않는다(예: [daBottom] 만 허용한 패널도 빈 도크에는
        들어갈 수 있어야 한다. 아니면 도크를 한 번 비우는 순간 영영 되돌릴 수 없다).
        수용 여부(그룹)만 보고, 표시는 가운데 칸 하나로 한다. }
      if AllowedAreasFor(APanel, '') = [] then
      begin
        Exit;
      end;

      AAllowed := [daCenter];

      AArea := daCenter;
      AZoneScreen := TRect.Create(
        FHost.ClientToScreen(LLeaf.Rect.TopLeft),
        FHost.ClientToScreen(LLeaf.Rect.BottomRight));
      APreviewScreen := AZoneScreen;
      Result := True;
      Exit;
    end;
  end;

  // 드래그 중인 패널만 홀로 있는 존은 대상에서 뺀다(자기 위로 놓아도 의미 없음).
  // 주의: 필드가 아니라 인자를 본다 — 다른 매니저에 물을 때 그쪽 필드는 비어 있다.
  if (LLeaf.PanelCount = 1) and SameText(LLeaf.Panels[0], APanel.PanelId) then
  begin
    Exit;
  end;

  { 주의: 탭으로 묶인 존에서 <b>활성 탭을 끌면</b> 대표 패널이 끄는 패널 자신이 된다 — 그대로 두면 안내선과
    미리보기는 나오는데 놓을 때 「자기 위」로 판정돼 아무 일도 없다(2026-12-07 사용자 보고: 도구 팔레트를
    프로젝트와 묶인 칸의 아래로 끌어도 옮겨지지 않음). 같은 존의 다른 패널을 기준으로 삼는다 — 끄는 패널은
    놓을 때 먼저 빠지므로 그 패널이 남아 기준이 된다. }
  if SameText(ATargetId, APanel.PanelId) then
  begin
    for var LIndex := 0 to LLeaf.PanelCount - 1 do
    begin
      if not SameText(LLeaf.Panels[LIndex], APanel.PanelId) then
      begin
        ATargetId := LLeaf.Panels[LIndex];
        Break;
      end;
    end;
  end;

  { 주의: 허용 집합을 먼저 구한다. 기하로 고른 방향이 그 안에 없으면 <b>방향만</b> 비우고
    존은 그대로 내놓는다 — 다이아몬드에 갈 수 있는 칸이 보여야 사용자가 그리로 옮긴다. }
  AAllowed := AllowedAreasFor(APanel, ATargetId);
  if AAllowed = [] then
  begin
    ATargetId := '';
    Exit;
  end;

  if not (LArea in AAllowed) then
  begin
    LArea := daNone;
  end;

  AArea := LArea;

  // 존/프리뷰를 스크린 좌표로 되돌려 오버레이에 넘긴다.
  var LZoneClient := LLeaf.Rect;
  var LPreviewClient := TRect.Empty;
  if LArea <> daNone then
  begin
    LPreviewClient := PreviewRectFor(PreviewBaseClient(LZoneClient, LArea), LArea);
  end;

  AZoneScreen := TRect.Create(
    FHost.ClientToScreen(LZoneClient.TopLeft),
    FHost.ClientToScreen(LZoneClient.BottomRight));

  if not LPreviewClient.IsEmpty then
  begin
    APreviewScreen := TRect.Create(
      FHost.ClientToScreen(LPreviewClient.TopLeft),
      FHost.ClientToScreen(LPreviewClient.BottomRight));
  end;

  Result := True;
end;

{ 방향이 바뀌었을 때 프리뷰만 다시 잡는다(존은 그대로).

  주의: <c>PreviewRectFor</c> 를 <b>같이 쓴다</b> — 다이아몬드로 고른 방향과 커서 위치로 고른
  방향이 서로 다른 식으로 프리뷰를 그리면, 사용자가 보는 자리와 실제 붙는 자리가 갈린다. }
function TDockManager.PreviewBaseClient(const AZoneClient: TRect; AArea: TDockArea): TRect;
begin
  if AArea = daCenter then
  begin
    Result := AZoneClient;
  end
  else
  begin
    Result := FHost.ClientRect;
  end;
end;

procedure TDockManager.RecomputePreview(const AZoneScreen: TRect;
  AArea: TDockArea; var APreviewScreen: TRect);
begin
  APreviewScreen := TRect.Empty;
  if (AArea = daNone) or AZoneScreen.IsEmpty then
  begin
    Exit;
  end;

  var LZoneClient := TRect.Create(
    FHost.ScreenToClient(AZoneScreen.TopLeft),
    FHost.ScreenToClient(AZoneScreen.BottomRight));

  var LPreviewClient := PreviewRectFor(PreviewBaseClient(LZoneClient, AArea), AArea);
  if LPreviewClient.IsEmpty then
  begin
    Exit;
  end;

  APreviewScreen := TRect.Create(
    FHost.ClientToScreen(LPreviewClient.TopLeft),
    FHost.ClientToScreen(LPreviewClient.BottomRight));
end;

procedure TDockManager.ApplyGuideCell(const AScreenPos: TPoint; AZoneOwner: TDockManager;
  const AZoneScreen: TRect; var AArea: TDockArea; var APreviewScreen: TRect;
  const AAllowed: TDockAreas);
begin
  if not Assigned(FGuides) then
  begin
    Exit;
  end;

  var LCell := FGuides.AreaAt(AScreenPos);
  if (LCell = daNone) or not (LCell in AAllowed) or (LCell = AArea) then
  begin
    Exit;
  end;

  AArea := LCell;

  { 프리뷰는 <b>존을 가진 쪽</b>의 좌표계로 다시 잡는다 — RecomputePreview 가 자기 FHost 로
    화면↔클라이언트를 오간다. 여기서 Self 를 쓰면 다른 도크로 옮길 때 엉뚱한 자리에 그린다. }
  if Assigned(AZoneOwner) then
  begin
    AZoneOwner.RecomputePreview(AZoneScreen, AArea, APreviewScreen);
  end
  else
  begin
    RecomputePreview(AZoneScreen, AArea, APreviewScreen);
  end;
end;

function TDockManager.PointOverHost(const AScreenPos: TPoint): Boolean;
begin
  var LHostScreen := TRect.Create(
    FHost.ClientToScreen(FHost.ClientRect.TopLeft),
    FHost.ClientToScreen(FHost.ClientRect.BottomRight));
  Result := LHostScreen.Contains(AScreenPos);
end;

procedure TDockManager.MovePanelTo(const APanelId: string; ATarget: TDockManager; const ATargetPanelId: string;
  AArea: TDockArea);
begin
  var LPanel := FindPanel(APanelId);
  if (ATarget = nil) or (ATarget = Self) or not Assigned(LPanel) or not Assigned(ATarget.FLayout.FindLeafOf(ATargetPanelId)) then
  begin
    Exit;
  end;

  ForgetPanel(APanelId);
  ATarget.RegisterPanel(LPanel);
  ATarget.DockPanel(ATargetPanelId, AArea, APanelId);
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.TransferPanelTo(const APanelId: string; ATarget: TDockManager;
  const AScreenPos: TPoint);
begin
  if (ATarget = nil) or (ATarget = Self) then
  begin
    Exit;
  end;

  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  { 대상 도크가 이 패널을 받지 않으면 아무 일도 하지 않는다 — 원래 자리에 그대로 남는다. }
  if not ATarget.AcceptsPanel(LPanel) then
  begin
    Exit;
  end;

  { 대상 존을 <b>옮기기 전에</b> 물어본다 — 옮긴 뒤에는 대상 매니저의 트리가 이미 바뀐다. }
  var LZone: TRect;
  var LPreview: TRect;
  var LArea: TDockArea;
  var LTargetId: string;
  var LAllowed: TDockAreas;
  var LHasZone := ATarget.DropInfoAt(LPanel, AScreenPos, LZone, LPreview, LArea, LTargetId, LAllowed);

  { 주의: <b>끌 때 보여 준 것과 같은 판정으로 붙인다.</b> 드래그 중에는 다이아몬드 칸이 방향을
    정해 주는데(ApplyGuideCell), 여기서 <c>DropInfoAt</c> 의 변 근접 판정만 쓰면 <b>미리보기와
    실제로 붙는 자리가 갈린다</b> — 「칸을 골랐는데 다른 데로 간다」가 그 증상이다.
    가이드 오버레이는 보내는 쪽(Self)의 것이라 칸 좌표도 Self 에게 묻는다. }
  if LHasZone then
  begin
    ApplyGuideCell(AScreenPos, ATarget, LZone, LArea, LPreview, LAllowed);
  end;

  { 보내는 쪽에서 뺀다 — 트리·띄운 창·자동 숨김 어디에 있었든. }
  ForgetPanel(APanelId);

  { 받는 쪽에 등록하고 붙인다. 등록이 드래그·핀 이벤트를 대상 매니저로 다시 배선한다. }
  ATarget.RegisterPanel(LPanel);

  if LHasZone and (LTargetId <> '') and Assigned(ATarget.FLayout.FindLeafOf(LTargetId)) then
  begin
    ATarget.DockPanelDropped(LTargetId, LArea, APanelId);
    Exit;
  end;

  { 대상 존을 못 잡았다 — 빈 도크면 첫 패널로, 아니면 아무 리프 옆에 붙인다.
    주의: 어떤 경우에도 트리 밖에 남기지 않는다. 그것이 패널이 사라지던 원인이다. }
  var LAnchor := ATarget.FirstPanelOf(ATarget.FLayout.Root);
  if LAnchor = '' then
  begin
    ATarget.FLayout.AddFirstPanel(APanelId);
    ATarget.Relayout;
    ATarget.DoLayoutChanged;
    Exit;
  end;

  { 폴백 방향도 허용 집합에서 고른다 — 탭 합류를 막은 패널을 탭으로 밀어 넣지 않는다. }
  var LFallbackAreas := ATarget.AllowedAreasFor(LPanel, LAnchor);
  var LFallback := daCenter;
  if not (daCenter in LFallbackAreas) then
  begin
    LFallback := daNone;
    for var LTry := daLeft to daBottom do
    begin
      if LTry in LFallbackAreas then
      begin
        LFallback := LTry;
        Break;
      end;
    end;
  end;

  if LFallback = daNone then
  begin
    { 어느 방향도 허용되지 않는다 — 보내는 쪽으로 되돌린다(유실 방지). }
    ATarget.FPanels.Remove(LPanel);
    RegisterPanel(LPanel);
    var LHomeAnchor := FirstPanelOf(FLayout.Root);
    if LHomeAnchor = '' then
    begin
      FLayout.AddFirstPanel(APanelId);
    end
    else
    begin
      FLayout.DockPanel(FLayout.FindLeafOf(LHomeAnchor), daCenter, APanelId);
    end;

    Relayout;
    DoLayoutChanged;
    Exit;
  end;

  ATarget.DockPanel(LAnchor, LFallback, APanelId);
end;

procedure TDockManager.FloatPanelAt(const APanelId: string; const AScreenPos: TPoint);
begin
  { 커서가 캡션 안쪽에 오도록 살짝 왼쪽/위로 둔다. 치수는 논리값이라 호스트의 배율로 올린다 —
    px 로 두면 150% 화면에서 띄운 창이 기본 크기의 2/3 로 줄어든다. }
  var LPPI := FHost.CurrentPPI;
  var LLeftTop := TPoint.Create(AScreenPos.X - MulDiv(DOCK_FLOAT_GRAB_X, LPPI, 96),
    AScreenPos.Y - MulDiv(DOCK_FLOAT_GRAB_Y, LPPI, 96));
  FloatPanel(APanelId, TRect.Create(LLeftTop, MulDiv(DOCK_FLOAT_DEFAULT_W, LPPI, 96),
    MulDiv(DOCK_FLOAT_DEFAULT_H, LPPI, 96)));
end;

procedure TDockManager.FloatPanel(const APanelId: string; const AScreenBounds: TRect);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  { 주의: 띄우기를 막은 판은 제자리에 남는다 — 레이아웃에서 빼지 않는다.
    (빼고 창을 안 띄우면 그대로 사라진다.) }
  if not IsMovable(LPanel) or not LPanel.AllowFloat then
  begin
    Exit;
  end;

  // 이미 플로팅 중이면 새로 띄우지 않는다.
  if FFloatOfPanel.ContainsKey(APanelId) then
  begin
    Exit;
  end;

  { 자동 숨김으로 접혀 있었으면 가장자리에서 거둔다 — 두 상태에 동시에 있으면 스트립 탭이
    떠 있는 판을 가리키게 된다. }
  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    if SameText(FPoppedId, APanelId) then
    begin
      CollapsePopout;
    end;

    FHiddenEdge.Remove(APanelId);
    LPanel.Pinned := True;
    RebuildStrips;
  end;

  if Assigned(FLayout.FindLeafOf(APanelId)) then
  begin
    // 빼기 전에 복귀용 위치를 기억한다(더블클릭·재도킹으로 원래 자리로 돌아가게).
    RememberLocation(APanelId);
    FLayout.RemovePanel(APanelId);
  end;

  var LFloat := TDockFloatForm.Create(Self);
  FFloats.Add(LFloat);
  FFloatOfPanel.Add(APanelId, LFloat);

  LFloat.Panel := LPanel;
  LFloat.BoundsRect := AScreenBounds;
  LFloat.Show;

  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.RedockFloating(const APanelId, ATargetId: string; AArea: TDockArea);
begin
  if not DiscardFloat(APanelId) then
  begin
    Exit;
  end;

  // 도크 트리에 다시 붙인다.
  if Assigned(FLayout.FindLeafOf(ATargetId)) then
  begin
    DockPanelDropped(ATargetId, AArea, APanelId);
    Exit;
  end;

  { 주의: 대상이 사라졌어도 <b>반드시 어딘가에 붙인다</b>. 창에서 이미 떼어냈으므로 여기서
    되돌리지 않으면 패널은 부모 없는 상태로 남아 화면에서 사라진다.
    "루트가 빈 리프" 가 아닌 경우도 처리한다. }
  if FLayout.Root.IsLeaf and (FLayout.Root.PanelCount = 0) then
  begin
    FLayout.AddFirstPanel(APanelId);
  end
  else
  begin
    var LAnchor := FirstPanelOf(FLayout.Root);
    if LAnchor = '' then
    begin
      FLayout.AddFirstPanel(APanelId);
    end
    else
    begin
      FLayout.DockPanel(FLayout.FindLeafOf(LAnchor), daCenter, APanelId);
    end;
  end;

  Relayout;
  DoLayoutChanged;
end;

function TDockManager.FirstPanelOf(ANode: TDockNode): string;
begin
  Result := '';
  if not Assigned(ANode) then
  begin
    Exit;
  end;

  if ANode.IsLeaf then
  begin
    if ANode.PanelCount > 0 then
    begin
      Result := ANode.Panels[0];
    end;

    Exit;
  end;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    Result := FirstPanelOf(ANode.Children[I]);
    if Result <> '' then
    begin
      Exit;
    end;
  end;
end;

procedure TDockManager.RememberLocation(const APanelId: string);
begin
  var LLeaf := FLayout.FindLeafOf(APanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  var LRefId := '';
  var LArea := daCenter;

  // 1) 같은 존(탭)에 다른 패널이 있으면 그 옆(탭 합류)으로 복귀하도록 기억한다.
  for var I := 0 to LLeaf.PanelCount - 1 do
  begin
    if not SameText(LLeaf.Panels[I], APanelId) then
    begin
      LRefId := LLeaf.Panels[I];
      LArea := daCenter;
      Break;
    end;
  end;

  // 2) 존에 혼자면, 형제 존의 대표 패널과 분할 방향으로 복귀 변을 정한다.
  if LRefId = '' then
  begin
    var LParent := LLeaf.Parent;
    if Assigned(LParent) and not LParent.IsLeaf then
    begin
      var LOurIndex := -1;
      for var I := 0 to LParent.ChildCount - 1 do
      begin
        if LParent.Children[I] = LLeaf then
        begin
          LOurIndex := I;
          Break;
        end;
      end;

      // 바로 뒤(오른쪽/아래) 이웃을 우선, 없으면 바로 앞을 쓴다.
      var LNeighbor: TDockNode := nil;
      var LNeighborAfter := True;
      if (LOurIndex >= 0) and (LOurIndex + 1 < LParent.ChildCount) then
      begin
        LNeighbor := LParent.Children[LOurIndex + 1];
        LNeighborAfter := True;
      end
      else
      if LOurIndex - 1 >= 0 then
      begin
        LNeighbor := LParent.Children[LOurIndex - 1];
        LNeighborAfter := False;
      end;

      if Assigned(LNeighbor) then
      begin
        LRefId := FirstPanelOf(LNeighbor);
        if LRefId <> '' then
        begin
          // 이웃 기준으로 우리가 원래 있던 변을 고른다(수평 분할이면 좌/우, 수직이면 상/하).
          if LParent.Orientation = doHorizontal then
          begin
            if LNeighborAfter then
            begin
              LArea := daLeft;
            end
            else
            begin
              LArea := daRight;
            end;
          end
          else
          begin
            if LNeighborAfter then
            begin
              LArea := daTop;
            end
            else
            begin
              LArea := daBottom;
            end;
          end;
        end;
      end;
    end;
  end;

  FLastDock.AddOrSetValue(APanelId, TPair<string, TDockArea>.Create(LRefId, LArea));
end;

procedure TDockManager.ActivatePanel(const APanelId: string);
begin
  var LLeaf := FLayout.FindLeafOf(APanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  var LIdx := LLeaf.IndexOfPanel(APanelId);
  if LIdx >= 0 then
  begin
    LLeaf.ActiveIndex := LIdx;
    Relayout;
    DoLayoutChanged;
  end;
end;

function TDockManager.IsPanelVisible(const APanelId: string): Boolean;
begin
  Result := Assigned(FLayout.FindLeafOf(APanelId)) or FFloatOfPanel.ContainsKey(APanelId);
end;

procedure TDockManager.RedockToLast(const APanelId: string);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 플로팅 중이면 창을 거둔다(패널 객체는 보존).
  DiscardFloat(APanelId);

  // 이미 도킹돼 있으면 활성 탭으로만 만든다.
  if Assigned(FLayout.FindLeafOf(APanelId)) then
  begin
    ActivatePanel(APanelId);
    Exit;
  end;

  // 기억된 위치가 있고 그 기준 패널이 아직 살아 있으면 그 옆에 복귀한다.
  var LHint: TPair<string, TDockArea>;
  if FLastDock.TryGetValue(APanelId, LHint) and (LHint.Key <> '')
    and Assigned(FLayout.FindLeafOf(LHint.Key)) then
  begin
    FLayout.DockPanel(FLayout.FindLeafOf(LHint.Key), LHint.Value, APanelId);
  end
  else
  if FLayout.Root.IsLeaf and (FLayout.Root.PanelCount = 0) then
  begin
    // 도크가 비어 있으면 첫 패널로 넣는다.
    FLayout.AddFirstPanel(APanelId);
  end
  else
  begin
    // 폴백 — 루트의 첫 패널 존에 탭으로 합류시킨다.
    var LFirst := FirstPanelOf(FLayout.Root);
    if LFirst <> '' then
    begin
      FLayout.DockPanel(FLayout.FindLeafOf(LFirst), daCenter, APanelId);
    end
    else
    begin
      FLayout.AddFirstPanel(APanelId);
    end;
  end;

  Relayout;
  DoLayoutChanged;
  ActivatePanel(APanelId);
end;

procedure TDockManager.ShowPanel(const APanelId: string);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 도킹돼 있으면 활성화만.
  if Assigned(FLayout.FindLeafOf(APanelId)) then
  begin
    ActivatePanel(APanelId);
    Exit;
  end;

  { 자동 숨김이면 가장자리에서 펼친다 — 되붙이면 사람이 고른 「접어 두기」가 풀린다.
    이미 펼쳐져 있으면 그대로 둔다(PopOutPanel 은 같은 판을 다시 부르면 접는다). }
  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    if not SameText(FPoppedId, APanelId) then
    begin
      PopOutPanel(APanelId);
    end;

    Exit;
  end;

  // 플로팅 중이면 창을 앞으로 올린다.
  var LFloat: TDockFloatForm;
  if FFloatOfPanel.TryGetValue(APanelId, LFloat) then
  begin
    LFloat.Show;
    LFloat.BringToFront;
    CheckShownAll;
    Exit;
  end;

  // 닫혀 있으면 마지막 도크 위치로 재도킹한다.
  RedockToLast(APanelId);
end;

procedure TDockManager.HandlePanelCaptionDblClick(ASender: TDockPanel);
begin
  // 플로팅 창 캡션 더블클릭 = 마지막 도크 위치로 복귀(표준 IDE 관례).
  if FFloatOfPanel.ContainsKey(ASender.PanelId) then
  begin
    RedockToLast(ASender.PanelId);
  end;
end;

procedure TDockManager.HandlePanelRedock(ASender: TDockPanel);
begin
  // 캡션의 도크 복귀 버튼 = 마지막 도크 위치로 복귀.
  RedockToLast(ASender.PanelId);
end;

procedure TDockManager.HandlePanelDragStart(ASender: TDockPanel; const AScreenPos: TPoint);
begin
  { 주의: 움직일 수 없는 판은 고스트·가이드를 아예 띄우지 않는다 — 다이아몬드가 보이면
    「붙일 수 있다」로 읽힌다. 같은 탭 줄 안의 순서 바꾸기는 사이트가 놓는 자리를 보고
    OnPanelReorder 로 따로 내므로 여기서 막아도 그대로 된다. }
  { 주의: 단, <b>이미 띄운 판</b>의 창 이동은 막지 않는다 — 잠금은 「배치를 바꾸지 마라」이지
    「창을 화면에서 옮기지 마라」가 아니다. 막으면 잠그기 전에 띄운 창이 그 자리에 박힌다.
    그때는 가이드만 안 띄우고, 놓을 때 도킹·다른 호스트 판정을 건너뛴다(DragEnd). }
  var LFloat: TDockFloatForm;
  var LIsFloating := FFloatOfPanel.TryGetValue(ASender.PanelId, LFloat);
  FDragBlocked := not IsMovable(ASender);
  if FDragBlocked and not LIsFloating then
  begin
    FDragFloating := False;
    Exit;
  end;

  FDragPanelId := ASender.PanelId;
  FDragTargetId := '';
  FDragArea := daNone;
  FDragCancelled := False;

  // 이 패널이 이미 플로팅 창 안에 있으면 = 창 이동 모드.
  FDragFloating := LIsFloating;
  if FDragFloating then
  begin
    // 창 좌상단과 커서의 오프셋을 보관해 이동 중 커서 상대 위치를 유지한다.
    FDragOffset := TPoint.Create(LFloat.Left - AScreenPos.X, LFloat.Top - AScreenPos.Y);
    if FDragBlocked then
    begin
      Exit;
    end;
  end
  else
  begin
    // 도킹된 패널을 떼어내는 중 — 실제 창이 아직 없으므로, 패널(도크 존) 크기의 반투명
    // 고스트를 커서에 띄워 "무엇을 어디로" 끌고 있는지 보여준다.
    FGhost.Show(TSize.Create(ASender.Width, ASender.Height), AScreenPos);
  end;

  { 도크 위 재배치/재도킹 표시용 가이드 오버레이를 띄운다.
    주의: 오버레이 창을 <b>이 패널이 갈 수 있는 모든 호스트를 덮는 사각형</b>으로 만든다.
      자기 호스트 크기로만 만들면 다른 호스트 위에 그린 다이아몬드가 창 밖이라 잘려 안 보인다
      (호스트 간 이동의 함정).
    주의: 세션을 <b>먼저</b> 연다 — 접혀 있던 빈 호스트가 놓일 띠를 펼쳐야 아래 합집합에 든다. }
  BeginDragSession;

  var LHostScreen := TRect.Create(
    FHost.ClientToScreen(FHost.ClientRect.TopLeft),
    FHost.ClientToScreen(FHost.ClientRect.BottomRight));

  if FManagers <> nil then
  begin
    for var LManager in FManagers do
    begin
      if (LManager = Self) or (LManager.FHost = nil) or not LManager.FHost.Showing then
      begin
        Continue;
      end;

      if not LManager.AcceptsPanel(ASender) then
      begin
        Continue;
      end;

      var LOtherRect := TRect.Create(
        LManager.FHost.ClientToScreen(LManager.FHost.ClientRect.TopLeft),
        LManager.FHost.ClientToScreen(LManager.FHost.ClientRect.BottomRight));
      LHostScreen := TRect.Union(LHostScreen, LOtherRect);
    end;
  end;

  FGuides.BeginSession(LHostScreen);
end;

procedure TDockManager.HandlePanelDragMove(ASender: TDockPanel; const AScreenPos: TPoint);
begin
  // 막힌 끌기라도 띄운 창이면 아래 창 이동만 한다(가이드 세션을 열지 않았으므로 판정은 건너뛴다).
  if FDragBlocked and not FDragFloating then
  begin
    Exit;
  end;

  // 플로팅 창 이동 — 커서를 따라 창을 옮긴다.
  if FDragFloating then
  begin
    var LFloat: TDockFloatForm;
    if FFloatOfPanel.TryGetValue(FDragPanelId, LFloat) then
    begin
      LFloat.SetBounds(AScreenPos.X + FDragOffset.X, AScreenPos.Y + FDragOffset.Y,
        LFloat.Width, LFloat.Height);
    end;
  end;

  // 떼어내기 고스트 — 커서를 따라 옮긴다.
  if FGhost.Active then
  begin
    FGhost.MoveTo(AScreenPos);
  end;

  if not FGuides.Active then
  begin
    Exit;
  end;

  var LZone: TRect;
  var LPreview: TRect;
  var LArea: TDockArea;
  var LTargetId: string;
  var LAllowed: TDockAreas;

  var LDragPanel := FindPanel(FDragPanelId);
  if not Assigned(LDragPanel) then
  begin
    Exit;   { 드래그 중인 패널을 못 찾으면 판정할 것이 없다 }
  end;

  { 주의: ESC — 끌던 것을 취소한다. 마우스 캡처는 패널이 쥐고 있어 여기서 놓을 수 없으므로,
    표시를 지우고 취소 표식만 세운다. 실제 드롭(DragEnd)이 그 표식을 보고 아무 일도 하지 않는다.
    GetAsyncKeyState 를 쓰는 이유 — 드래그 중에는 마우스 캡처 탓에 키 메시지가 오지 않는다. }
  if (GetAsyncKeyState(VK_ESCAPE) and $8000) <> 0 then
  begin
    FDragCancelled := True;
    FDragTargetId := '';
    FDragArea := daNone;
    FGuides.Update(TRect.Empty, TRect.Empty, daNone, []);
    FGhost.Hide;
    Exit;
  end;

  { 커서가 <b>다른 호스트</b> 위면 그쪽 레이아웃에 물어 가이드를 그린다 — 존·프리뷰가 화면
    좌표라 오버레이는 그대로 쓸 수 있다. 실제 이관은 DragEnd 가 한다.
    주의: 가이드가 안 보이면 사용자는 "여기엔 못 붙이는구나" 로 읽는다 — 붙는데 표시가 없으면
      그것대로 버그다. }
  var LHit: Boolean;
  if not PointOverHost(AScreenPos) then
  begin
    var LOther := ManagerAt(LDragPanel, AScreenPos);
    if Assigned(LOther) then
    begin
      LHit := LOther.DropInfoAt(LDragPanel, AScreenPos, LZone, LPreview, LArea, LTargetId, LAllowed);
      if LHit then
      begin
        { 주의: <b>여기서도 다이아몬드 칸이 이긴다.</b> <b>다른 도크로 옮기는 드래그는 거의 다
          이 갈래</b>다(팔레트↔왼쪽 도크) — 여기서 칸 판정을 건너뛰면 「칸은 보이는데 고를 수가
          없다」가 된다. }
        ApplyGuideCell(AScreenPos, LOther, LZone, LArea, LPreview, LAllowed);

        { 대상 id 는 저쪽 트리의 것이라 이쪽 DragEnd 의 같은-호스트 경로가 쓰면 안 된다.
          비워 두면 그 경로가 "대상 없음" 으로 보고, 앞선 이관 분기가 먼저 처리한다.
          주의: 방향은 따로 들고 다니지 않는다 — 이관은 <c>TransferPanelTo</c> 가 <b>같은
          헬퍼로 다시 물어</b> 정한다. 상태를 하나 더 두면 그것이 또 갈릴 자리가 된다. }
        FDragTargetId := '';
        FDragArea := daNone;
        FGuides.Update(LZone, LPreview, LArea, LAllowed);
        FGuides.BringToFront;
        Exit;
      end;
    end;
  end;

  if DropInfoAt(LDragPanel, AScreenPos, LZone, LPreview, LArea, LTargetId, LAllowed) then
  begin
    { 주의: <b>다이아몬드 칸을 가리키고 있으면 그 방향이 이긴다.</b>
      <c>DropInfoAt</c> 의 방향은 「커서가 존의 어느 <b>변</b>에 가까운가」로 정해지는데,
      다이아몬드는 존 <b>한가운데</b>에 그려진다 — 칸에 커서를 올리면 어느 변에도 가깝지
      않아 늘 가운데가 잡힌다(「칸은 보이는데 고를 수가 없다」).
      주의: <b>이전 프레임의 칸 좌표</b>로 맞힌다. 그것이 지금 화면에 그려져 있는 것이고,
      사용자가 겨눈 것도 그것이다 — 이번 프레임 값으로 다시 계산하면 존이 바뀌는 순간
      겨눈 칸과 다른 것을 집는다. }
    ApplyGuideCell(AScreenPos, Self, LZone, LArea, LPreview, LAllowed);

    FDragTargetId := LTargetId;
    FDragArea := LArea;
    FGuides.Update(LZone, LPreview, LArea, LAllowed);
    // 플로팅 창·고스트가 가이드를 가리지 않도록 가이드를 앞으로 올린다.
    if FDragFloating or FGhost.Active then
    begin
      FGuides.BringToFront;
    end;
  end
  else
  begin
    // 유효 대상 없음 — 프리뷰/다이아몬드 지운다.
    FDragTargetId := '';
    FDragArea := daNone;
    FGuides.Update(TRect.Empty, TRect.Empty, daNone, []);
  end;
end;

procedure TDockManager.HandlePanelDragEnd(ASender: TDockPanel; const AScreenPos: TPoint);
begin
  { 막힌 끌기는 아무 데도 붙이지 않는다. 띄운 창이었다면 이동 중에 이미 옮겨 두었으므로
    놓인 자리에 그대로 둔다. }
  if FDragBlocked then
  begin
    FDragBlocked := False;
    FDragPanelId := '';
    FDragFloating := False;
    Exit;
  end;

  { 주의: 세션은 놓기를 <b>다 처리한 뒤</b> 닫는다 — 먼저 닫으면 빈 호스트가 띠를 접어,
    방금 그 띠 위에 놓은 판이 「호스트 밖」으로 판정된다. }
  try
    DropDraggedPanel(AScreenPos);
  finally
    EndDragSession;
  end;
end;

procedure TDockManager.DropDraggedPanel(const AScreenPos: TPoint);
begin
  FGuides.EndSession;
  FGhost.Hide;

  { 주의: 놓는 시점에도 ESC 를 확인한다. GetAsyncKeyState 의 <b>최하위 비트</b>는 "지난 호출 이후
    한 번이라도 눌렸는가" 다 — 드래그 중 잠깐 눌렀다 뗀 경우 이동 이벤트가 더 오지 않아
    상위 비트(현재 눌림)만 보면 놓친다(자동화 테스트가 잡았다). }
  if (GetAsyncKeyState(VK_ESCAPE) and 1) <> 0 then
  begin
    FDragCancelled := True;
  end;

  // 판·탭이 캡처를 잃어 끌기를 접었다 — ESC 와 같이 취소로 끝낸다.
  if GDockDragCancel then
  begin
    FDragCancelled := True;
  end;

  { ESC 로 취소한 드래그 — 상태만 정리하고 아무 것도 옮기지 않는다. }
  if FDragCancelled then
  begin
    FDragCancelled := False;
    FDragPanelId := '';
    FDragTargetId := '';
    FDragArea := daNone;
    FDragFloating := False;
    Exit;
  end;

  var LDraggedId := FDragPanelId;
  var LTargetId := FDragTargetId;
  var LArea := FDragArea;
  var LFloating := FDragFloating;

  FDragPanelId := '';
  FDragTargetId := '';
  FDragArea := daNone;
  FDragFloating := False;

  // 유효 드롭 대상 = 방향이 정해졌고(LArea<>daNone) 자기 자신 위가 아님. LTargetId 가 ''
  // 인 경우는 '빈 도크에 첫 패널로 재도킹'(DropInfoAt 의 빈 존 경로)을 의미하므로 대상으로 본다.
  var LHasTarget := (LArea <> daNone) and not SameText(LTargetId, LDraggedId);

  { 주의: 다른 호스트 위에 떨어졌으면 그쪽으로 <b>이관</b>한다 — 자기 레이아웃만 보면
    "대상 없음" 으로 판정돼 패널이 사라진다. 자기 호스트 위가 아닐 때만
    찾으므로 같은 호스트 안 재배치는 아래 경로를 탄다. }
  if not PointOverHost(AScreenPos) then
  begin
    var LOther := ManagerAt(FindPanel(LDraggedId), AScreenPos);
    if Assigned(LOther) then
    begin
      TransferPanelTo(LDraggedId, LOther, AScreenPos);
      Exit;
    end;

    { 주의: 받아 주지 않는 도크 <b>위</b>에 놓았다면 제자리에 둔다 — 플로팅으로 떨어뜨리지 않는다.
      "여기엔 못 놓는다" 는 뜻이지 "떼어내라" 는 뜻이 아니다(자동화 테스트가 잡았다).
      도크가 아닌 빈 화면에 놓았을 때만 아래 FloatPanelAt 경로로 간다. }
    if HostOfAnyManagerAt(AScreenPos) then
    begin
      Exit;
    end;
  end;

  // 플로팅 창을 끌던 경우 — 도크 위 유효 대상이면 재도킹, 아니면 창 위치만 확정(그대로 플로팅).
  if LFloating then
  begin
    if LHasTarget then
    begin
      RedockFloating(LDraggedId, LTargetId, LArea);
    end;

    Exit;
  end;

  // 도크 패널을 끌던 경우 —
  //   유효 대상 있음 → 재배치.
  //   대상 없고 커서가 도크 밖 → 플로팅으로 분리.
  //   대상 없고 도크 안(빈 곳) → 제자리.
  if not LHasTarget then
  begin
    if not PointOverHost(AScreenPos) then
    begin
      FloatPanelAt(LDraggedId, AScreenPos);
    end;

    Exit;
  end;

  // 재도킹 = 원위치에서 뺀 뒤 대상 존에 붙인다. 대상은 패널 ID(문자열)로 참조하므로
  // 제거로 트리가 재구성돼도 유효하다.
  if not FLayout.RemovePanel(LDraggedId) then
  begin
    Exit;
  end;

  if not Assigned(FLayout.FindLeafOf(LTargetId)) then
  begin
    { 대상이 사라졌다 — 원 상태로 되살릴 수는 없지만 <b>반드시 어딘가에 다시 넣는다</b>.
      주의: 루트가 빈 리프가 아니어도 되살린다 — 아니면 패널이 트리 밖에 남아
        사이트가 해제되며 부모를 잃는다 = 화면에서 사라짐. }
    if FLayout.Root.IsLeaf and (FLayout.Root.PanelCount = 0) then
    begin
      FLayout.AddFirstPanel(LDraggedId);
    end
    else
    begin
      var LAnchor := FirstPanelOf(FLayout.Root);
      if LAnchor <> '' then
      begin
        FLayout.DockPanel(FLayout.FindLeafOf(LAnchor), daCenter, LDraggedId);
      end
      else
      begin
        FLayout.AddFirstPanel(LDraggedId);
      end;
    end;

    Relayout;
    DoLayoutChanged;
    Exit;
  end;

  DockPanelDropped(LTargetId, LArea, LDraggedId);
end;

function TDockManager.SaveLayout: string;
begin
  Result := FLayout.SaveToString(FHost.CurrentPPI);
end;

function TDockManager.LayoutKey: string;
begin
  Result := FDockGroup;
  if (Result = '') and Assigned(FHost) then
  begin
    { 그룹 이름이 없으면 호스트 컴포넌트 이름으로 구분한다 — 폼에 놓인 도크는 이름이 있다. }
    Result := FHost.Name;
    if (Result = '') and (FHost.Owner <> nil) then
    begin
      Result := FHost.Owner.Name;
    end;
  end;
end;

class function TDockManager.SaveAllLayouts: string;
begin
  if not Assigned(FManagers) then
  begin
    Exit(SaveLayouts([]));
  end;

  Result := SaveLayouts(FManagers.ToArray);
end;

class procedure TDockManager.LoadAllLayouts(const AText: string);
begin
  if not Assigned(FManagers) then
  begin
    Exit;
  end;

  LoadLayouts(FManagers.ToArray, AText);
end;

class function TDockManager.SaveLayouts(const AManagers: TArray<TDockManager>): string;
begin
  var LRoot := TJsonObject.Create;
  try
    var LHosts := LRoot.A['hosts'];

    for var LManager in AManagers do
    begin
      if not Assigned(LManager) then
      begin
        Continue;
      end;

      var LItem := LHosts.AddObject;
      LItem.S['key'] := LManager.LayoutKey;
      LItem.S['layout'] := LManager.SaveLayout;

      { 이 호스트가 현재 데리고 있는 패널 목록 — 복원 때 소속을 되돌리는 근거다. }
      var LIds := LItem.A['panels'];
      for var LPanel in LManager.FPanels do
      begin
        LIds.Add(LPanel.PanelId);
      end;

      var LFloats := LItem.A['floats'];
      for var LPair in LManager.FFloatOfPanel do
      begin
        var LBounds := LPair.Value.BoundsRect;
        var LFloat := LFloats.AddObject;
        LFloat.S['id'] := LPair.Key;
        LFloat.I['l'] := LBounds.Left;
        LFloat.I['t'] := LBounds.Top;
        LFloat.I['w'] := LBounds.Width;
        LFloat.I['h'] := LBounds.Height;
      end;

      var LHidden := LItem.A['hidden'];
      for var LPair in LManager.FHiddenEdge do
      begin
        var LEntry := LHidden.AddObject;
        LEntry.S['id'] := LPair.Key;
        LEntry.S['edge'] := DockAreaToStr(LPair.Value);
      end;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

class procedure TDockManager.LoadLayouts(const AManagers: TArray<TDockManager>; const AText: string);
begin
  if AText = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AText);
  if not Assigned(LRoot) then
  begin
    raise EDockError.Create(SRes(@SDockLayoutsParseFailed));
  end;

  try
    { 저장본의 각 호스트를 넘겨받은 매니저와 키로 짝짓는다. 짝이 없는 항목은 건너뛴다. }
    var LItems := DockJsonObjects(LRoot.PathArr('hosts'));
    var LMatched: TArray<TDockManager>;
    SetLength(LMatched, Length(LItems));
    for var I := 0 to High(LItems) do
    begin
      LMatched[I] := nil;
      var LKey := LItems[I].Str('key');
      { 주의: 이미 짝지은 매니저는 건너뛴다 — 같은 DockGroup 을 준 호스트들은 키가 같아, 건너뛰지 않으면 모든 항목이
        첫 호스트로 몰린다. 저장은 넘겨받은 순서대로 적으므로 같은 키끼리는 순서로 짝이 맞는다. }
      for var LManager in AManagers do
      begin
        if not (Assigned(LManager) and SameText(LManager.LayoutKey, LKey)) then
        begin
          Continue;
        end;

        var LTaken := False;
        for var J := 0 to I - 1 do
        begin
          LTaken := LTaken or (LMatched[J] = LManager);
        end;

        if not LTaken then
        begin
          LMatched[I] := LManager;
          Break;
        end;
      end;
    end;

    { ⓪ 띄운 창·자동 숨김을 먼저 거둔다 — 남겨 두면 저장 때 트리에 있던 판이 트리와 띄운 창에
      동시에 들어가 같은 판이 두 군데 붙는다. }
    for var LManager in LMatched do
    begin
      if Assigned(LManager) then
      begin
        LManager.ClearDetachedForLoad;
      end;
    end;

    { ① 소속부터 되돌린다 — 레이아웃을 먼저 읽으면 아직 없는 패널 ID 가 걷어내진다. }
    for var I := 0 to High(LItems) do
    begin
      var LTarget := LMatched[I];
      if not Assigned(LTarget) then
      begin
        Continue;
      end;

      var LIds := LItems[I].PathArr('panels');
      if not Assigned(LIds) then
      begin
        Continue;
      end;

      for var J := 0 to LIds.Count - 1 do
      begin
        if LIds.Types[J] <> jdtString then
        begin
          Continue;   { 손상된 원소 — floats/hidden 의 객체 검사와 같은 까닭 }
        end;

        var LId := LIds.S[J];
        if (LId = '') or Assigned(LTarget.FindPanel(LId)) then
        begin
          Continue;   { 이미 제자리 }
        end;

        { 다른 매니저가 데리고 있으면 옮겨 온다. }
        for var LOther in AManagers do
        begin
          if not Assigned(LOther) or (LOther = LTarget) then
          begin
            Continue;
          end;

          var LPanel := LOther.FindPanel(LId);
          if not Assigned(LPanel) then
          begin
            Continue;
          end;

          LOther.ForgetPanel(LId);
          LTarget.RegisterPanel(LPanel);
          LTarget.FUndocked.AddOrSetValue(LId, True);   // 자리를 정하기 전까지 안전망이 끌어올리지 않게
          Break;
        end;
      end;
    end;

    { ② 각 호스트의 트리를 복원한다. 빈 문자열은 「트리 없음」이라 지금 트리를 둔다. }
    for var I := 0 to High(LItems) do
    begin
      var LLayoutText := LItems[I].Str('layout');
      if Assigned(LMatched[I]) and (LLayoutText <> '') then
      begin
        LMatched[I].LoadLayout(LLayoutText);
      end;
    end;

    { ③ 띄운 창을 다시 띄운다. 좌표는 화면 물리 px 그대로이고, 보이지 않는 곳이면 옮긴다. }
    for var I := 0 to High(LItems) do
    begin
      var LManager := LMatched[I];
      if not Assigned(LManager) then
      begin
        Continue;
      end;

      for var LFloat in DockJsonObjects(LItems[I].PathArr('floats')) do
      begin
        var LId := LFloat.Str('id');
        var LWidth := LFloat.Int('w');
        var LHeight := LFloat.Int('h');
        if (LId = '') or (LWidth <= 0) or (LHeight <= 0) then
        begin
          Continue;
        end;

        var LBounds := TRect.Create(
          TPoint.Create(LFloat.Int('l'), LFloat.Int('t')),
          LWidth, LHeight);
        LManager.FloatPanel(LId, OnScreenBounds(LBounds));
      end;
    end;

    { ④ 자동 숨김을 되돌린다. }
    for var I := 0 to High(LItems) do
    begin
      var LManager := LMatched[I];
      if not Assigned(LManager) then
      begin
        Continue;
      end;

      for var LEntry in DockJsonObjects(LItems[I].PathArr('hidden')) do
      begin
        var LId := LEntry.Str('id');
        if LId <> '' then
        begin
          LManager.AutoHideTo(LId, DockStrToArea(LEntry.Str('edge')));
        end;
      end;
    end;

    { ⑤ 어디에도 자리 잡지 못한 판은 「닫힘」으로 맞춘다. }
    for var LManager in LMatched do
    begin
      if Assigned(LManager) then
      begin
        LManager.RecomputeUndocked;
        LManager.Relayout;
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

class function TDockManager.OnScreenBounds(const ABounds: TRect): TRect;
begin
  Result := ABounds;

  { 주의: 겹치기만 하면 되는 것이 아니다 — 제목줄이 잡을 만큼 작업 영역 안에 있어야 한다. 빠진 모니터에 걸쳐 있던 창이
    한 조각만 남은 모니터에 걸치면 제목줄이 화면 밖이라 옮길 수 없었다. 그때는 그 모니터 안으로 당긴다. }
  var LMon := Screen.MonitorFromRect(ABounds, mdNull);
  if Assigned(LMon) then
  begin
    var LWorkArea := LMon.WorkareaRect;
    var LCaption := TRect.Create(ABounds.Left, ABounds.Top, ABounds.Right, ABounds.Top + 24);
    var LSeen: TRect;
    if IntersectRect(LSeen, LCaption, LWorkArea) and (LSeen.Width >= Min(80, ABounds.Width)) and
       (LSeen.Height >= 12) then
    begin
      Exit;
    end;

    var LW := Min(ABounds.Width, LWorkArea.Width);
    var LH := Min(ABounds.Height, LWorkArea.Height);
    Result := TRect.Create(TPoint.Create(EnsureRange(ABounds.Left, LWorkArea.Left, LWorkArea.Right - LW),
      EnsureRange(ABounds.Top, LWorkArea.Top, LWorkArea.Bottom - LH)), LW, LH);
    Exit;
  end;

  var LPrimary := Screen.PrimaryMonitor;
  if not Assigned(LPrimary) then
  begin
    Exit;
  end;

  var LWork := LPrimary.WorkareaRect;
  var LWidth := Min(ABounds.Width, LWork.Width);
  var LHeight := Min(ABounds.Height, LWork.Height);
  var LLeft := LWork.Left + (LWork.Width - LWidth) div 2;
  var LTop := LWork.Top + (LWork.Height - LHeight) div 2;
  Result := TRect.Create(TPoint.Create(LLeft, LTop), LWidth, LHeight);
end;

procedure TDockManager.ClearDetachedForLoad;
begin
  CollapsePopout;

  for var LId in FFloatOfPanel.Keys.ToArray do
  begin
    DiscardFloat(LId);
    FUndocked.AddOrSetValue(LId, True);
  end;

  for var LId in FHiddenEdge.Keys.ToArray do
  begin
    var LPanel := FindPanel(LId);
    if Assigned(LPanel) then
    begin
      LPanel.Pinned := True;
    end;

    FUndocked.AddOrSetValue(LId, True);
  end;

  FHiddenEdge.Clear;
  RebuildStrips;
end;

function TDockManager.DiscardFloat(const APanelId: string): Boolean;
begin
  var LFloat: TDockFloatForm;
  Result := FFloatOfPanel.TryGetValue(APanelId, LFloat);
  if not Result then
  begin
    Exit;
  end;

  { 주의: 판을 먼저 떼어 낸다 — 창은 판을 소유하지 않지만 자식으로 품고 있어, 떼지 않고 해제하면
    판까지 함께 파괴된다.
    주의: Free 가 아니라 Release — 이 호출은 대개 그 창 안 판의 마우스 이벤트(캡션 끌기·닫기·
    더블클릭)에서 올라온 것이라, 즉시 해제하면 반환 경로가 죽은 창을 밟는다. }
  LFloat.DetachPanel;
  FFloatOfPanel.Remove(APanelId);
  FFloats.Remove(LFloat);
  LFloat.Release;
end;

procedure TDockManager.ForgetPanel(const APanelId: string);
begin
  if SameText(FPoppedId, APanelId) then
  begin
    CollapsePopout;
  end;

  DiscardFloat(APanelId);

  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    FHiddenEdge.Remove(APanelId);
    RebuildStrips;
  end;

  FLayout.RemovePanel(APanelId);
  FLastDock.Remove(APanelId);
  FUndocked.Remove(APanelId);
  FEverPlaced.Remove(APanelId);

  var LPanel := FindPanel(APanelId);
  if Assigned(LPanel) then
  begin
    LPanel.Pinned := True;
    FPanels.Remove(LPanel);
  end;

  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.RecomputeUndocked;
begin
  FUndocked.Clear;
  for var LPanel in FPanels do
  begin
    if (LPanel.PanelId <> '') and not Assigned(FLayout.FindLeafOf(LPanel.PanelId))
      and not FFloatOfPanel.ContainsKey(LPanel.PanelId)
      and not FHiddenEdge.ContainsKey(LPanel.PanelId) then
    begin
      FUndocked.AddOrSetValue(LPanel.PanelId, True);
    end;
  end;
end;

procedure TDockManager.LoadLayout(const AText: string);
begin
  FLayout.LoadFromString(AText, FHost.CurrentPPI);

  // 복원된 트리에 등록되지 않은 패널 ID 가 있으면 걷어낸다(구버전 설정·삭제된 툴창 방어).
  for var LId in FLayout.AllPanels do
  begin
    if not Assigned(FindPanel(LId)) then
    begin
      FLayout.RemovePanel(LId);
    end;
  end;

  { 반대 방향도 맞춘다 — 등록돼 있는데 저장된 트리에 없는 패널은 "저장 당시 닫혀 있던" 것이다. }
  RecomputeUndocked;

  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.DoLayoutChanged;
begin
  if Assigned(FOnLayoutChanged) then
  begin
    FOnLayoutChanged(Self);
  end;
end;

{$ENDREGION}

var
  ManagerResStrings: array[0..3] of TResStringItem;

initialization
  ManagerResStrings[0].Res := @SDockHostNil; ManagerResStrings[0].Name := 'SDockHostNil';
  ManagerResStrings[1].Res := @SDockPanelIdEmpty; ManagerResStrings[1].Name := 'SDockPanelIdEmpty';
  ManagerResStrings[2].Res := @SDockAnchorPanelNotFound; ManagerResStrings[2].Name := 'SDockAnchorPanelNotFound';
  ManagerResStrings[3].Res := @SDockLayoutsParseFailed; ManagerResStrings[3].Name := 'SDockLayoutsParseFailed';
  RegisterLangStrings('Vcl.Dock.Manager', ManagerResStrings);

finalization
  UnregisterLangStrings(ManagerResStrings);

end.
