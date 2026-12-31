/// <summary>
///   Multi-band toolbar container. Arranges several TToolBar (bands) in rows and wraps to the next row when the
///   row width is not enough. Supports showing/hiding each band and serializing the layout (row/order/visibility).
///   Vcl.Bar itself is not touched (to prevent regressions in all apps); the container owns width measurement,
///   row arrangement and serialization of the child bands. A band width is measured with TToolBar.ContentWidth
///   (which includes the width of hosted controls such as combos and color pickers).
///   Band drag rearrangement and floating are out-of-scope features left for stage 2 (opt-in).
/// </summary>
unit Vcl.BarContainer;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Json,
  System.JsonHelpers,
  Winapi.Windows,
  Winapi.Messages,   { TMessage · CM_MOUSELEAVE: clears the grip hover when the mouse leaves the container }
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Container,
  System.Log,
  Vcl.Direct2D,
  Vcl.GhostWindow,
  Vcl.Themes,
  Vcl.Controls,
  Vcl.Bar;
{$ENDREGION}

const
  /// <summary>Internal signal that asks the parent to re-arrange after alignment is done.</summary>
  CM_SCBAR_REALIGN = WM_USER + 811;
  /// <summary>Overall opacity of the drag ghost (~78%).</summary>
  GHOST_OPACITY = 200;

type
  TBarContainer = class;

  /// <summary>
  ///   Toolbar band item. Bundles one TToolBar held in the container with its placement information
  ///   (row/order in row/visibility/caption). Bar is hosted as a child of the container (Parent=container), and
  ///   the serialization identifier (Key) uses the component Name of Bar (or Caption if there is none).
  /// </summary>
  TBarBand = class(TCollectionItem)
  private
    FBar: TToolBar;
    FCaption: string;
    FOrderInRow: Integer;
    FRow: Integer;
    FVisible: Boolean;
    procedure SetCaption(const AValue: string);

    procedure SetBar(AValue: TToolBar);
    procedure SetOrderInRow(AValue: Integer);
    procedure SetRow(AValue: Integer);
    procedure SetVisible(AValue: Boolean);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Serialization identifier. Returns the component Name of Bar (or Caption if there is none).</summary>
    function  Key: string;
  published
    /// <summary>Toolbar this band arranges. Setting it makes it a child of the container and re-arranges.</summary>
    property Bar: TToolBar read FBar write SetBar;
    /// <summary>Caption for showing the band (also used as the fallback serialization identifier).</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Left-to-right order within the same row (smaller comes first).</summary>
    property OrderInRow: Integer read FOrderInRow write SetOrderInRow default 0;
    /// <summary>Logical row this band belongs to (smaller is higher). When the row changes, it snaps to a new visual
/// row.</summary>
    property Row: Integer read FRow write SetRow default 0;
    /// <summary>Whether the band is shown. When False it is excluded from the arrangement and the layout is redone.
/// </summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>
  ///   Collection of TBarBand. Changes re-arrange the owning container.
  /// </summary>
  TBarBands = class(TControlOwnedCollection)
  private
    FContainer: TBarContainer;

    function  GetItem(AIndex: Integer): TBarBand;
    procedure SetItem(AIndex: Integer; AValue: TBarBand);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AContainer: TBarContainer);

    /// <summary>Adds a new band.</summary>
    function Add: TBarBand;
    /// <summary>Finds the band that refers to the given toolbar (nil if none).</summary>
    function FindByBar(ABar: TToolBar): TBarBand;
    /// <summary>Finds a band by its serialization identifier (Key) (nil if none).</summary>
    function FindByKey(const AKey: string): TBarBand;

    /// <summary>Accesses a band by index.</summary>
    property Items[AIndex: Integer]: TBarBand read GetItem write SetItem; default;
  end;

  /// <summary>[Internal] Kind of drag-and-drop target.</summary>
  TBarDropMode = (
    dmNone,       // No drop target
    dmJoin,       // Join an existing logical row (FDropRow/FDropIndex)
    dmNewTop,     // Create a new row above all rows
    dmNewBottom,  // Create a new row below all rows
    /// <summary>Makes a new logical row right below <c>FDropRow</c> and puts it there.</summary>
    /// <remarks>
    ///   Warning: this is for a drop onto a line created by wrapping because the width overflowed.
    ///   The logical row of a wrapped line is the row it had before wrapping, so joining it would wrap it again
    ///   and look as if it went back to where it was: the drop position is effectively ignored.
    ///   <para>Warning: the user put it on that line on purpose, so a line is made for it.
    ///   This differs from narrowing the window and wrapping by itself; nothing is saved then either.</para>
    /// </remarks>
    dmNewAfter
  );

  /// <summary>[Internal] Band placement information produced by Relayout. Used for grip hit testing and drop
/// calculation.</summary>
  TBarPlacement = record
    Band: TBarBand;
    Rect: TRect;        // Band rectangle in device px (container client coordinates)
    Grip: TRect;        // Left grip rectangle of the band in device px (Empty when the grip is disabled)
    VisualRow: Integer; // Visual row index
  end;

  /// <summary>
  ///   Multi-band toolbar container. Arranges bands (TToolBar) in a row grid and wraps to the next row when the
  ///   width is not enough. When DragReorder is True (default), dragging the left grip (⋮⋮) of a band rearranges
  ///   rows and order.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TBarContainer = class(TCustomContainer)
  private
    FAutoSizeHeight: Boolean;
    FBandSpacing: Integer;      // 96 DPI logical px: horizontal gap between bands in the same row
    FBands: TBarBands;
    FContentMargin: Integer;    // 96 DPI logical px: inner padding of the container
    FRowHeight: Integer;        // 96 DPI logical px: 0 = automatic (height of the tallest band)
    FRowSpacing: Integer;       // 96 DPI logical px: vertical gap between rows
    FRowTops: TArray<Integer>;  // top of each visual row (device px), for rendering row separators
    FRowSeparatorColor: TColor;
    FShowRowSeparators: Boolean;
    FBottomLine: Boolean;
    FUpdatingLayout: Boolean;   // Guard against Relayout re-entry (setting Height -> Resize)

    // Drag rearrangement (grip): active when DragReorder=True.
    FDragReorder: Boolean;
    FGripWidth: Integer;             // 96 DPI logical px: width of the left grip area of a band
    FPlacements: TArray<TBarPlacement>;  // Output of Relayout, for grip hit and drop calculation
    FLayoutRowH: Integer;            // device px: content height of the current row (for drop Y calculation)
    FVisualRowLogical: TArray<Integer>;    // Visual row -> logical Row (maps the drop target row)
    /// <summary>Whether that visual row is a line created by wrapping because the width overflowed (False for the
    /// first line).</summary>
    /// <remarks>Warning: see <see cref="dmNewAfter"/>. Dropping onto a wrapped line means "put it on that line",
    ///   not "join the row it had before wrapping".</remarks>
    FVisualRowWrapped: TArray<Boolean>;
    /// <summary>The untouched layout built by the app (<see cref="CaptureDefaultLayout"/>).</summary>
    FDefaultLayout: string;

    FHotGripBand: TBarBand;        // Band of the grip under the mouse (nil if none), only for showing hover

    // Drag progress state.
    FDragBand: TBarBand;           // Band being dragged (nil if none)
    FDragging: Boolean;              // Moved past the threshold and actually dragging
    FDragStart: TPoint;              // MouseDown point (for the threshold check)
    FDropMode: TBarDropMode;       // Kind of the current drop target
    FDropRow: Integer;               // dmJoin: logical Row to join
    FDropIndex: Integer;             // dmJoin: insertion index within the row
    FDropIndicator: TRect;           // device px: rectangle that shows the drop position (Empty = not shown)
    FLastIndicator: TRect;           // Detects indicator changes (avoids unnecessary repaints)

    FGrabOffset: TPoint;             // Offset of the cursor from the band origin at drag start (for placing the ghost)
    FGhost: TGhostWindow;          // Drag ghost (layered popup). nil = none

    FOnBandReordered: TNotifyEvent;

    FOnLayoutChanged: TNotifyEvent;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Resets the drag state (ends without applying).</summary>
    procedure ClearDrag;
    /// <summary>Returns which band's grip the given coordinates are over (nil if none).</summary>
    function  GripBandAt(AX, AY: Integer): TBarBand;
    /// <summary>Finds the current placement information of a band (grip and band rectangles) (False if none).
/// </summary>
    function  FindPlacement(ABand: TBarBand; out APlace: TBarPlacement): Boolean;
    /// <summary>Calculates the drop target (row/insert position) from the mouse coordinates.</summary>
    procedure ComputeDrop(AX, AY: Integer);
    /// <summary>Rearranges the band to the calculated drop target (called live during a drag). Only when the
    ///   arrangement actually changed does it reassign Row/OrderInRow, run Relayout and return True (when nothing
    ///   changed, relayout and repaint are skipped to keep the drag smooth). It does not send the persistence
    ///   notification (OnBandReordered).</summary>
    function  RearrangeForDrop: Boolean;
    /// <summary>Shows a snapshot of the dragged toolbar (including grip and border) as a translucent layered popup
    ///   (topmost window), separate from the layout so there is no jitter.</summary>
    procedure ShowGhost(ABand: TBarBand; const AScreenTopLeft: TPoint);
    /// <summary>Moves the drag ghost to the given screen coordinates.</summary>
    procedure MoveGhost(const AScreenTopLeft: TPoint);
    /// <summary>Destroys the drag ghost (releases the handle and bitmap).</summary>
    procedure DestroyGhost;
    /// <summary>Renders the left grip (⋮⋮) of a band (the dragged band is highlighted).</summary>
    procedure DrawGrips(AD2D: TD2DCanvas);
    function  Scale(AValue: Integer): Integer;
    procedure SetAutoSizeHeight(AValue: Boolean);
    procedure SetBandSpacing(AValue: Integer);
    procedure SetBands(AValue: TBarBands);
    procedure SetContentMargin(AValue: Integer);
    procedure SetRowHeight(AValue: Integer);
    procedure SetRowSpacing(AValue: Integer);
    procedure SetRowSeparatorColor(AValue: TColor);
    procedure SetShowRowSeparators(AValue: Boolean);
    procedure SetBottomLine(AValue: Boolean);
    /// <summary>Returns the visible bands sorted by row, order in row and collection order.</summary>
    function  VisibleBandsSorted: TArray<TBarBand>;
    function  IsBandsStored: Boolean;
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DrawContainerFrame(AD2D: TD2DCanvas); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    { The VCL calls this when the Visible of a child (toolbar) changes: when the app hides or shows a toolbar, the
  band is made to follow. }
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure CreateWnd; override;
    procedure Resize; override;
    /// <summary>Asks the parent once more to re-arrange the siblings after alignment is done.</summary>
    /// <remarks>Warning: the reason is written at the height update in <c>Relayout</c>.</remarks>
    procedure CMBarRealign(var AMsg: TMessage); message CM_SCBAR_REALIGN;
    /// <summary>Sets the background to <c>tab.bar</c> again when the theme changes.</summary>
    /// <remarks>
    ///   Warning: without this, the bands and the background behind them have different colors. A band
    ///   (<c>TToolBar</c>) is painted with <c>Theme('tab.bar')</c>, while the container paints with the VCL
    ///   <c>Color</c> fallback from its ancestor (the <c>clBtnFace</c> family when created at runtime). In a light
    ///   theme the bands are bright and the space between them dark gray, so the toolbar looks blotchy. A holder
    ///   of toolbars having a color different from the toolbars is right in no theme, so the default itself is
    ///   set to the bar color.
    /// </remarks>
    procedure ThemeChanged; override;
    /// <summary>Fires the layout change event.</summary>
    procedure DoLayoutChanged; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Adds a toolbar as a new band. Sets the Parent of ABar to this container and re-arranges.
    /// </summary>
    /// <param name="ABar">Toolbar (band) to add. If nil, nothing is done and nil is returned.</param>
    /// <param name="ARow">Logical row to place it in (default 0).</param>
    /// <returns>The created band (or the existing one if it already exists).</returns>
    function AddBand(ABar: TToolBar; ARow: Integer = 0): TBarBand;
    /// <summary>Re-arranges the bands at once by the row/wrap rules, and updates the container height if
/// AutoSizeHeight is set.</summary>
    procedure Relayout;
    /// <summary>Returns the number of visual rows of the current arrangement (0 if there is no visible band).
/// </summary>
    function  RowCount: Integer;
    /// <summary>Returns whether the band of the given toolbar is currently shown (False if there is no band for that
/// toolbar).</summary>
    /// <remarks>
    ///   Warning: it is the counterpart of <see cref="SetBandVisible"/>. Without a query the caller ends up
    ///   caching "the value I set last", but some paths, such as <see cref="LoadLayout"/>, change bands without
    ///   going through that cache, so the cache disagrees with the truth. A defect of that shape actually occurred
    ///   (LumiReport toolbar: resetting the layout brought a hidden toolbar back while the menu check stayed
    ///   hidden).
    /// </remarks>
    /// <param name="ABar">Toolbar to query. False if nil.</param>
    function  GetBandVisible(ABar: TToolBar): Boolean;
    /// <summary>Sets whether the band of the given toolbar is shown, and re-arranges.</summary>
    procedure SetBandVisible(ABar: TToolBar; AVisible: Boolean);
    /// <summary>
    ///   Serializes the band layout (Key/Row/OrderInRow/Visible of each band) to a JSON string.
    ///   Save it in the registry, an ini file and so on to restore it with LoadLayout after the app restarts.
    /// </summary>
    /// <returns>JSON of the form
    ///   {"version":1,"bands":[{"key":..,"row":..,"order":..,"visible":..}, ...]}.</returns>
    function  SaveLayout: string;
    /// <summary>
    ///   Reads the JSON made by SaveLayout, applies Row/OrderInRow/Visible to the bands whose Key matches, and
    ///   re-arranges. Unknown Keys and malformed JSON are ignored (the default layout is kept), and no exception
    ///   is raised.
    /// </summary>
    /// <param name="AJson">JSON string in the SaveLayout format.</param>
    procedure LoadLayout(const AJson: string);
    /// <summary>Remembers the current appearance as the default layout.</summary>
    /// <remarks>
    ///   Warning: call it once after the app has built all the bands and right before calling <c>LoadLayout</c>.
    ///   That moment is "the appearance before the user touched it". Calling it later freezes the user's layout
    ///   as the default, so <see cref="RestoreDefaultLayout"/> cannot revert anything.
    ///   <para>Warning: if nothing is remembered, "Reset to default" in the customize dialog is disabled: keeping
    ///   the button active without knowing what to revert to would be worse.</para>
    /// </remarks>
    procedure CaptureDefaultLayout;
    /// <summary>Reverts to the appearance remembered by <see cref="CaptureDefaultLayout"/>.</summary>
    /// <remarks>Warning: if nothing was remembered, nothing happens.</remarks>
    procedure RestoreDefaultLayout;
    /// <summary>The layout remembered by <see cref="CaptureDefaultLayout"/>. An empty string if none.</summary>
    property DefaultLayout: string read FDefaultLayout;
  published
    /// <summary>When True (default), the container height is adjusted automatically to the number of visual rows.
/// </summary>
    property AutoSizeHeight: Boolean read FAutoSizeHeight write SetAutoSizeHeight default True;
    /// <summary>Horizontal gap between bands in the same row (96 DPI logical px, default 6).</summary>
    property BandSpacing: Integer read FBandSpacing write SetBandSpacing default 6;
    /// <summary>Band collection.</summary>
    property Bands: TBarBands read FBands write SetBands stored IsBandsStored;
    /// <summary>Inner padding of the container (96 DPI logical px, default 4).</summary>
    property ContentMargin: Integer read FContentMargin write SetContentMargin default 4;
    /// <summary>Row height (96 DPI logical px). When 0 (default), the height of the tallest band is used
/// automatically.</summary>
    property RowHeight: Integer read FRowHeight write SetRowHeight default 0;
    /// <summary>Vertical gap between rows (96 DPI logical px, default 2).</summary>
    property RowSpacing: Integer read FRowSpacing write SetRowSpacing default 2;
    /// <summary>When True, a separator line is drawn between rows (default False).</summary>
    property ShowRowSeparators: Boolean read FShowRowSeparators write SetShowRowSeparators default False;
    /// <summary>
    ///   Color of the row separators. With <c>clNone</c> (default) the theme is followed.
    ///   <c>BottomLine</c> uses this color too.
    /// </summary>
    property RowSeparatorColor: TColor read FRowSeparatorColor write SetRowSeparatorColor default clNone;
    /// <summary>
    ///   When True, one horizontal line is drawn at the bottom edge of the container (default False).
    /// </summary>
    /// <remarks>
    ///   Warning: its purpose differs from the row separators (<c>ShowRowSeparators</c>). A line between rows
    ///   divides bands when there are several rows, while this line divides the whole toolbar from the work area.
    ///   Once the toolbar has two rows, drawing the line between rows too makes two horizontal lines, and it cannot
    ///   be read which one is the boundary. Usually only this one is turned on.
    ///   Warning: it means the same as <c>BottomLine</c> of a single <c>TToolBar</c>. When toolbars are changed to
    ///   a container, that property works per band and cannot be used, so the container draws it instead.
    /// </remarks>
    property BottomLine: Boolean read FBottomLine write SetBottomLine default False;

    { Background, border and padding are already provided by the base classes.
      Border is published by TBorderedControl and Padding by TCustomContainer.
      Here only the alignment and visibility used together in the designer are additionally exposed. }
    property Align;
    property AlignWithMargins;
    property Anchors;
    property Constraints;
    property Enabled;
    property Padding;
    property Visible;

    { Warning: the empty space outside the bands is received by the container. If right click were opened only on the
      bands (toolbars), nothing would happen on the empty area to the right of a row, which users commonly click:
      that spot belongs to no toolbar.
      Warning: by convention the menu that chooses "which toolbars to show" must appear wherever the toolbar area
      is clicked (Office, Visual Studio, Explorer). }
    property OnContextPopup;
    property PopupMenu;

    /// <summary>When True (default), the left grip (⋮⋮) of each band can be dragged to rearrange rows and order.
/// </summary>
    property DragReorder: Boolean read FDragReorder write FDragReorder default True;

    /// <summary>Occurs when the band arrangement is updated (rearrangement, toggle, restore from serialization).
/// </summary>
    property OnLayoutChanged: TNotifyEvent read FOnLayoutChanged write FOnLayoutChanged;
    /// <summary>Occurs only when the user rearranged bands by dragging a grip (drop confirmed).
    ///   It does not occur for ordinary rearrangement (resize/toggle/restore), so it suits as a trigger for
    ///   persisting the layout.</summary>
    property OnBandReordered: TNotifyEvent read FOnBandReordered write FOnBandReordered;
  end;

resourcestring
  SBarContainerToolbarNoNameExcludedFormat = '밴드 배치 저장에서 제외: 툴바에 Name 이 없습니다 (캡션 "%s")';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TBarBand'}

procedure TBarBand.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(True);
  end;
end;

constructor TBarBand.Create(ACollection: TCollection);
begin
  inherited;

  FVisible := True;
  FRow := 0;
  FOrderInRow := 0;
end;

procedure TBarBand.Assign(ASource: TPersistent);
begin
  if ASource is TBarBand then
  begin
    var LSrc := TBarBand(ASource);
    FBar := LSrc.FBar;
    FCaption := LSrc.FCaption;
    FOrderInRow := LSrc.FOrderInRow;
    FRow := LSrc.FRow;
    FVisible := LSrc.FVisible;
    Changed(False);
    Exit;
  end;

  inherited;
end;

function TBarBand.GetDisplayName: string;
begin
  Result := Key;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TBarBand.Key: string;
begin
  { 주의: <b>캡션으로 식별하지 않는다.</b> 캡션은 번역 대상이라 언어를 바꾸는 순간
    저장해 둔 배치와 짝이 깨져 <b>밴드 배치가 조용히 사라진다</b>(한국어에서는 번역문이 원문과 같아 우연히
    통과하므로 빌드도 테스트도 잡지 못한다).
    주의: 식별자가 없으면 <b>빈 문자열</b>을 돌려준다 — SaveLayout·LoadLayout 이 빈 키를
    건너뛰므로 "잘못 복원되는" 대신 "복원하지 않는" 쪽이 된다(TPageControl 의
    GetTabId 와 같은 규칙). }
  if Assigned(FBar) then
  begin
    Result := FBar.Name;
  end
  else
  begin
    Result := '';
  end;
end;

procedure TBarBand.SetBar(AValue: TToolBar);
begin
  if FBar <> AValue then
  begin
    FBar := AValue;
    Changed(False);
  end;
end;

procedure TBarBand.SetOrderInRow(AValue: Integer);
begin
  if FOrderInRow <> AValue then
  begin
    FOrderInRow := AValue;
    Changed(False);
  end;
end;

procedure TBarBand.SetRow(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRow <> AValue then
  begin
    FRow := AValue;
    Changed(False);
  end;
end;

procedure TBarBand.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TBarBands'}

constructor TBarBands.Create(AContainer: TBarContainer);
begin
  inherited Create(AContainer, TBarBand);

  FContainer := AContainer;
end;

function TBarBands.Add: TBarBand;
begin
  Result := TBarBand(inherited Add);
end;

function TBarBands.FindByBar(ABar: TToolBar): TBarBand;
begin
  Result := nil;

  for var I := 0 to Count - 1 do
  begin
    if GetItem(I).Bar = ABar then
    begin
      Exit(GetItem(I));
    end;
  end;
end;

function TBarBands.FindByKey(const AKey: string): TBarBand;
begin
  Result := nil;

  for var I := 0 to Count - 1 do
  begin
    if SameText(GetItem(I).Key, AKey) then
    begin
      Exit(GetItem(I));
    end;
  end;
end;

function TBarBands.GetItem(AIndex: Integer): TBarBand;
begin
  Result := TBarBand(inherited Items[AIndex]);
end;

procedure TBarBands.SetItem(AIndex: Integer; AValue: TBarBand);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TBarBands.Update(AItem: TCollectionItem);
begin
  inherited;

  if Assigned(FContainer) then
  begin
    FContainer.Relayout;
  end;
end;

{$ENDREGION}

{$REGION 'TBarContainer'}

function TBarContainer.IsBandsStored: Boolean;
begin
  Result := Bands.Count > 0;
end;

constructor TBarContainer.Create(AOwner: TComponent);
begin
  inherited;

  FBands := TBarBands.Create(Self);
  FAutoSizeHeight := True;
  FBandSpacing := 6;
  FContentMargin := 4;
  FRowHeight := 0;
  FRowSpacing := 2;
  FShowRowSeparators := False;
  FBottomLine := False;
  FRowSeparatorColor := clNone;   { 테마를 따른다 }
  FDragReorder := True;
  FGripWidth := 10;   // 96DPI 논리 — 밴드 좌측 그립 손잡이 폭
  FDropMode := dmNone;

  { 밴드가 칠하는 색과 같게 둔다 — 선언부 ThemeChanged 의 설명 참조. }
  GiveColor(Theme('tab.bar'));

  Width := 480;
  Height := 60;
end;

procedure TBarContainer.ThemeChanged;
begin
  inherited;

  GiveColor(Theme('tab.bar'));
  Invalidate;
end;

destructor TBarContainer.Destroy;
begin
  DestroyGhost;
  FreeAndNil(FBands);

  inherited;
end;

function TBarContainer.Scale(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

function TBarContainer.AddBand(ABar: TToolBar; ARow: Integer): TBarBand;
begin
  if not Assigned(ABar) then
  begin
    Exit(nil);
  end;

  Result := FBands.FindByBar(ABar);
  if not Assigned(Result) then
  begin
    Result := FBands.Add;
    Result.Bar := ABar;   // FreeNotification 등록은 Notification 경로에서 처리
  end;

  Result.Row := ARow;

  { Parent 를 컨테이너로 — 밴드는 컨테이너 자식으로 호스팅(VCL 규칙: Parent 먼저) }
  ABar.Parent := Self;
  ABar.Align := alNone;
  ABar.FreeNotification(Self);

  Relayout;
end;

function TBarContainer.VisibleBandsSorted: TArray<TBarBand>;
begin
  var LList := TList<TBarBand>.Create;
  try
    for var I := 0 to FBands.Count - 1 do
    begin
      var LBand := FBands[I];
      { 밴드 자체 Visible 이 진실의 원천 — Bar.Visible 은 컨테이너가 배치 시 제어하므로
        여기서 검사하면 재표시 직후(Bar.Visible 아직 False) 밴드가 누락된다. }
      if LBand.Visible and Assigned(LBand.Bar) then
      begin
        LList.Add(LBand);
      end;
    end;

    { 행 → 행내순서 → 컬렉션 인덱스(안정 정렬) 순으로 정렬 }
    LList.Sort(TComparer<TBarBand>.Construct(
      function(const A, B: TBarBand): Integer
      begin
        Result := A.Row - B.Row;
        if Result = 0 then
        begin
          Result := A.OrderInRow - B.OrderInRow;
        end;

        if Result = 0 then
        begin
          Result := A.Index - B.Index;
        end;
      end));

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TBarContainer.Relayout;
begin
  if FUpdatingLayout or (not Assigned(FBands)) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  // 핸들이 아직 없으면 배치하지 않는다. 아래에서 ClientWidth 를 읽는데,
  // TWinControl.GetClientRect 는 Handle 을 강제 생성하므로 Parent 가 없는 시점
  // (예: 폼/프레임 생성자에서 AddBand 호출)에 EInvalidOperation
  // 'Control has no parent window' 가 난다. CreateWnd 에서 다시 배치한다.
  if not HandleAllocated then
  begin
    Exit;
  end;

  { 주의: 배치가 다시 잡히면 그립 사각도 밴드 목록도 달라진다 — 지워 두지 않으면 없어진
    밴드를 가리키는 채로 남는다. 마우스가 아직 그 자리에 있으면 다음 MouseMove 가 되잡는다. }
  FHotGripBand := nil;

  FUpdatingLayout := True;
  try
    { 숨김 밴드의 툴바는 화면에서 감춘다(가시 밴드만 이후 배치) }
    for var I := 0 to FBands.Count - 1 do
    begin
      var LBand := FBands[I];
      if Assigned(LBand.Bar) and (not LBand.Visible) then
      begin
        LBand.Bar.Visible := False;
      end;
    end;

    var LBands := VisibleBandsSorted;

    var LMargin := Scale(FContentMargin);
    var LBandGap := Scale(FBandSpacing);
    var LRowGap := Scale(FRowSpacing);

    { 행 콘텐츠 높이 — 명시값(RowHeight>0) 우선, 아니면 가장 높은 가시 밴드 높이 }
    var LRowH := Scale(FRowHeight);
    if LRowH <= 0 then
    begin
      for var LBand in LBands do
      begin
        LRowH := Max(LRowH, LBand.Bar.Height);
      end;
    end;

    if LRowH <= 0 then
    begin
      LRowH := Scale(24);   // 가시 밴드가 없을 때 최소 행 높이(16+8 논리)
    end;

    var LAvail := ClientWidth - 2 * LMargin;
    var LRowStride := LRowH + LRowGap;

    { 밴드 좌측 그립(드래그 손잡이) 폭 — 컨테이너 소유 표면을 밴드 앞에 예약 }
    var LGripW := 0;
    if FDragReorder then
    begin
      LGripW := Scale(FGripWidth);
    end;

    var LVisualRow := 0;
    var LX := LMargin;
    var LStarted := False;
    var LPrevRowKey := 0;

    var LTops := TList<Integer>.Create;
    var LRowLogical := TList<Integer>.Create;
    var LRowWrapped := TList<Boolean>.Create;
    var LPlace := TList<TBarPlacement>.Create;
    try
      for var LBand in LBands do
      begin
        var LBar := LBand.Bar;
        var LBandW := LBar.ContentWidth;
        if LBandW <= 0 then
        begin
          LBandW := LBar.Width;   // 측정 실패 폴백
        end;

        var LNewLine := False;
        var LWrapped := False;   // 이 줄이 「폭이 넘쳐 접힌」 줄인가(dmNewAfter 판정용)

        if LStarted then
        begin
          if LBand.Row <> LPrevRowKey then
          begin
            LNewLine := True;   // 논리 행 변경 → 행 스냅
          end
          else
          if (LX - LMargin > 0) and (LX + LGripW + LBandW > LMargin + Max(LAvail, 0)) then
          begin
            LNewLine := True;   // 폭 초과 → 다음 행으로 랩(행 첫 밴드는 랩하지 않음)
            LWrapped := True;
          end;
        end;

        if LNewLine then
        begin
          Inc(LVisualRow);
          LX := LMargin;
        end;

        var LRowTop := LMargin + LVisualRow * LRowStride;
        if LTops.Count <= LVisualRow then
        begin
          LTops.Add(LRowTop);
          LRowLogical.Add(LBand.Row);   // 시각 행 → 논리 Row(그 행 첫 밴드 기준)
          LRowWrapped.Add(LWrapped);
        end;

        { 그립 사각(밴드 좌측, 행 높이 전체) — 컨테이너가 그리고 마우스도 처리 }
        var LGripRect := TRect.Empty;
        if LGripW > 0 then
        begin
          LGripRect := Rect(LX, LRowTop, LX + LGripW, LRowTop + LRowH);
        end;

        var LBarX := LX + LGripW;

        { 밴드를 행 안에서 수직 중앙 정렬 — 밴드는 자기 높이 유지 }
        var LBarY := LRowTop + (LRowH - LBar.Height) div 2;
        LBar.SetBounds(LBarX, LBarY, LBandW, LBar.Height);
        LBar.Visible := True;

        var LPl: TBarPlacement;
        LPl.Band := LBand;
        LPl.Rect := Rect(LBarX, LRowTop, LBarX + LBandW, LRowTop + LRowH);
        LPl.Grip := LGripRect;
        LPl.VisualRow := LVisualRow;
        LPlace.Add(LPl);

        Inc(LX, LGripW + LBandW + LBandGap);
        LStarted := True;
        LPrevRowKey := LBand.Row;
      end;

      FRowTops := LTops.ToArray;
      FVisualRowLogical := LRowLogical.ToArray;
      FVisualRowWrapped := LRowWrapped.ToArray;
      FPlacements := LPlace.ToArray;
      FLayoutRowH := LRowH;
    finally
      LPlace.Free;
      LRowWrapped.Free;
      LRowLogical.Free;
      LTops.Free;
    end;

    var LRows := Length(FRowTops);
    if FAutoSizeHeight then
    begin
      var LNewHeight: Integer;
      if LRows > 0 then
      begin
        LNewHeight := 2 * LMargin + LRows * LRowH + (LRows - 1) * LRowGap;
      end
      else
      begin
        LNewHeight := 2 * LMargin + LRowH;
      end;

      if Height <> LNewHeight then
      begin
        Height := LNewHeight;   // Resize 재진입은 FUpdatingLayout 가드로 무시

        { 주의: <b>여기서 부모가 형제를 다시 배치한다는 보장이 없다.</b> 이 함수는 대개 <c>Resize</c>
          안에서 도는데, 그때 우리는 <b>부모의 정렬 한복판</b>에 있다 — VCL 의
          <c>TWinControl.AlignControls</c> 는 재진입을 <c>FAlignLevel</c> 로 막으므로, 그 안에서
          바꾼 높이는 <b>이번 정렬에 반영되지 않고</b> 아래 형제(작업 영역)가 옛 자리에 남는다.
          창을 최대화하듯 <b>폭과 높이가 한꺼번에</b> 바뀔 때만 드러나 재현이 들쭉날쭉하다
          (툴바 아래에 빈 띠가 남고 그 아래가 잘린다).
          주의: 그래서 정렬이 <b>끝난 뒤</b>에 한 번 더 부탁한다. 메시지로 미루는 것이 핵심이다 —
          여기서 <c>Parent.Realign</c> 을 바로 불러도 같은 가드에 걸려 아무 일도 하지 않는다. }
        if HandleAllocated then
        begin
          PostMessage(Handle, CM_SCBAR_REALIGN, 0, 0);
        end;
      end;
    end;
  finally
    FUpdatingLayout := False;
  end;

  Invalidate;
  DoLayoutChanged;
end;

function TBarContainer.RowCount: Integer;
begin
  Result := Length(FRowTops);
end;

function TBarContainer.GetBandVisible(ABar: TToolBar): Boolean;
begin
  var LBand := FBands.FindByBar(ABar);
  Result := Assigned(LBand) and LBand.Visible;
end;

procedure TBarContainer.SetBandVisible(ABar: TToolBar; AVisible: Boolean);
begin
  var LBand := FBands.FindByBar(ABar);
  if Assigned(LBand) then
  begin
    LBand.Visible := AVisible;   // Update → Relayout
  end;
end;

function TBarContainer.SaveLayout: string;
begin
  var LRoot := TJsonObject.Create;
  try
    { 주의: <b>2 판부터 <c>items</c> 를 함께 담는다</b>(단추 하나하나의 보임·차례).
      1 판 파일은 그대로 읽힌다 — <c>items</c> 가 없으면 단추는 <b>건드리지 않는다</b>. }
    LRoot.I['version'] := 2;

    var LArr := LRoot.A['bands'];
    for var I := 0 to FBands.Count - 1 do
    begin
      var LBand := FBands[I];

      { 식별자가 없는 밴드는 담지 않는다 — 되돌릴 때 어느 밴드인지 가릴 수 없다. }
      if LBand.Key = '' then
      begin
        TLog.Instance.Warn(SRes(@SBarContainerToolbarNoNameExcludedFormat, [LBand.Caption]), 'Bar');

        Continue;
      end;

      var LObj := LArr.AddObject;
      LObj.S['key'] := LBand.Key;
      LObj.I['row'] := LBand.Row;
      LObj.I['order'] := LBand.OrderInRow;
      LObj.B['visible'] := LBand.Visible;

      { 단추 하나하나 — <b>이름이 붙은 것만</b> 담는다. 구분선·간격처럼 이름이 없는 것은
        사용자가 고를 대상이 아니고, 되돌릴 때 가릴 수도 없다. }
      if not Assigned(LBand.Bar) then
      begin
        Continue;
      end;

      var LItems := LObj.A['items'];

      for var J := 0 to LBand.Bar.Items.Count - 1 do
      begin
        var LItem := LBand.Bar.Items[J];

        if LItem.Name = '' then
        begin
          Continue;
        end;

        var LIObj := LItems.AddObject;
        LIObj.S['key'] := LItem.Name;
        LIObj.B['visible'] := LItem.Visible;
      end;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TBarContainer.CaptureDefaultLayout;
begin
  FDefaultLayout := SaveLayout;
end;

procedure TBarContainer.RestoreDefaultLayout;
begin
  if FDefaultLayout = '' then
  begin
    Exit;
  end;

  LoadLayout(FDefaultLayout);
end;

procedure TBarContainer.LoadLayout(const AJson: string);
begin
  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  var LVal := TJsonHelper.TryParseObj(AJson);
  if LVal = nil then
  begin
    Exit;
  end;

  try
    var LArr := LVal.PathArr('bands');
    if not Assigned(LArr) then
    begin
      Exit;
    end;

    FBands.BeginUpdate;   // 항목별 Update 억제 — 마지막에 한 번만 Relayout
    try
      for var I := 0 to LArr.Count - 1 do
      begin
        if (LArr.Types[I] <> jdtObject) then
        begin
          Continue;
        end;

        var LObj := LArr.O[I];
        var LKey := LObj.Str('key');
        if LKey = '' then
        begin
          Continue;
        end;

        var LBand := FBands.FindByKey(LKey);
        if not Assigned(LBand) then
        begin
          Continue;   // 알 수 없는 Key 무시(기본 레이아웃 유지)
        end;

        LBand.Row := LObj.Int('row', LBand.Row);
        LBand.OrderInRow := LObj.Int('order', LBand.OrderInRow);
        LBand.Visible := LObj.Bool('visible', LBand.Visible);

        { 주의: <b><c>items</c> 가 없으면 단추는 건드리지 않는다</b> — 1 판 파일이 그 모습이고,
          거기서 「없음 = 전부 숨김」으로 읽으면 <b>툴바가 통째로 비어</b> 버린다. }
        var LItems := LObj.PathArr('items');

        if not Assigned(LItems) or not Assigned(LBand.Bar) then
        begin
          Continue;
        end;

        { 저장된 차례대로 놓는다 — 목록에 없는 단추(새 판에서 늘어난 것)는 <b>그 뒤에</b> 지금 차례대로 남는다.
          주의: 이름 없는 항목(구분선·간격)은 저장되지 않는다 — 이름 있는 단추만 앞으로 끌어다 놓으면 그것들이 모두 끝으로
          밀려, 저장→복원 한 번에 구분선이 툴바 끝에 몰렸다. 이름 없는 항목은 <b>바로 앞의 이름 있는 단추</b>에 붙여 함께
          옮긴다(맨 앞의 것은 맨 앞에 남는다). }
        var LBar := LBand.Bar;
        var LHead: TArray<TToolItem> := nil;
        var LGroups := TDictionary<TToolItem, TArray<TToolItem>>.Create;
        try
          var LNamed: TArray<TToolItem> := nil;
          var LCurrent: TToolItem := nil;
          for var K := 0 to LBar.Items.Count - 1 do
          begin
            var LItem := LBar.Items[K];
            if LItem.Name = '' then
            begin
              if LCurrent = nil then
              begin
                LHead := LHead + [LItem];
              end
              else
              begin
                LGroups[LCurrent] := LGroups[LCurrent] + [LItem];
              end;
            end
            else
            begin
              LCurrent := LItem;
              LNamed := LNamed + [LItem];
              LGroups.Add(LItem, [LItem]);
            end;
          end;

          // 저장된 차례 — 찾은 단추는 표시 여부를 함께 읽는다.
          var LOrder: TArray<TToolItem> := nil;
          for var J := 0 to LItems.Count - 1 do
          begin
            if LItems.Types[J] <> jdtObject then
            begin
              Continue;
            end;

            var LIObj := LItems.O[J];
            var LIKey := LIObj.Str('key');
            if LIKey = '' then
            begin
              Continue;
            end;

            for var LItem in LNamed do
            begin
              if SameText(LItem.Name, LIKey) and not TArray.Contains<TToolItem>(LOrder, LItem) then
              begin
                LItem.Visible := LIObj.Bool('visible', True);
                LOrder := LOrder + [LItem];

                Break;
              end;
            end;
          end;

          for var LItem in LNamed do
          begin
            if not TArray.Contains<TToolItem>(LOrder, LItem) then
            begin
              LOrder := LOrder + [LItem];
            end;
          end;

          var LAt := 0;
          for var LItem in LHead do
          begin
            LItem.Index := LAt;
            Inc(LAt);
          end;

          for var LNamedItem in LOrder do
          begin
            for var LItem in LGroups[LNamedItem] do
            begin
              if LItem.Index <> LAt then
              begin
                LItem.Index := LAt;
              end;

              Inc(LAt);
            end;
          end;
        finally
          LGroups.Free;
        end;
      end;
    finally
      FBands.EndUpdate;
    end;

    Relayout;
  finally
    LVal.Free;
  end;
end;

procedure TBarContainer.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;   // base 는 Invalidate + VCL 자식 스케일 처리

  { DPI 변경 후 밴드 폭·행 높이가 재측정되도록 재배치 }
  Relayout;
end;

procedure TBarContainer.SetBottomLine(AValue: Boolean);
begin
  if FBottomLine <> AValue then
  begin
    FBottomLine := AValue;
    Invalidate;
  end;
end;

procedure TBarContainer.SetRowSeparatorColor(AValue: TColor);
begin
  if FRowSeparatorColor <> AValue then
  begin
    FRowSeparatorColor := AValue;
    Invalidate;
  end;
end;

procedure TBarContainer.DrawContainerFrame(AD2D: TD2DCanvas);
begin
  inherited;   // 배경 + 테두리

  // 아래쪽 경계선 — 툴바 전체와 작업 영역을 가른다.
  if FBottomLine then
  begin
    var LEdge := FRowSeparatorColor;
    if LEdge = clNone then
    begin
      LEdge := Theme('border');
    end;

    // 주의: ClientHeight 가 아니라 그보다 1 위다. 마지막 화소 줄은 잘려 보이지 않는다.
    AD2D.DrawHLine(0, ClientWidth, ClientHeight - 1, LEdge, 1.0, 1.0);
  end;

  if FShowRowSeparators and (Length(FRowTops) > 1) then
  begin
    var LCol := FRowSeparatorColor;
    if LCol = clNone then
    begin
      LCol := Theme('border');
    end;

    for var I := 1 to High(FRowTops) do
    begin
      var LY := FRowTops[I] - Scale(FRowSpacing) div 2;
      AD2D.DrawHLine(0, ClientWidth, LY, LCol, 1.0, 1.0);
    end;
  end;

  DrawGrips(AD2D);
end;

procedure TBarContainer.DrawGrips(AD2D: TD2DCanvas);
begin
  if not FDragReorder then
  begin
    Exit;
  end;

  { 그립 점(⋮⋮) — 밴드 좌측 손잡이(2열 × 3행 점). 드래그 중인 밴드는 강조색으로 표시 }
  var LBorderCol := Theme('border');
  var LAccentCol := Theme('accent');
  var LDot := Max(1, Scale(2));
  var LGap := Max(2, Scale(3));
  for var LPl in FPlacements do
  begin
    if LPl.Grip.IsEmpty then
    begin
      Continue;
    end;

    var LDotCol := LBorderCol;
    if FDragging and (LPl.Band = FDragBand) then
    begin
      LDotCol := LAccentCol;   // 지금 끌고 있는 밴드 강조
    end
    else
    if (not FDragging) and Assigned(FHotGripBand) and (LPl.Band = FHotGripBand) then
    begin
      { 손잡이 바탕을 옅게 깔고 점을 진하게 — 점만 바꾸면 2×3 점이 워낙 작아
        마우스가 「잡히는 자리」에 들어왔는지 알아채기 어렵다. }
      AD2D.FillRoundRect(LPl.Grip, Max(1, Scale(3)), Theme('button.hover'));
      LDotCol := Theme('text.secondary');

      { 주의: <b>손잡이만 반전시키면 무엇이 끌려 나올지 알 수 없다</b> — 손잡이 하나가
        밝아질 뿐이라 「이 작은 칸이 눌린다」로 읽힌다. 손잡이+툴바를 <b>함께</b> 두르면
        어느 툴바를 잡는지가 그대로 보인다.
        주의: <b>안쪽은 칠하지 못한다</b> — 툴바는 자기 배경을 칠하는 자식 창이라 컨테이너가
        그 자리에 그린 것은 덮인다. 그래서 테두리를 <u>바깥으로</u> 두른다(밴드 사이
        간격 6·가장자리 여백 4 안에 들어가는 크기). }
      var LBandRect := LPl.Grip;
      LBandRect.Union(LPl.Rect);
      LBandRect.Inflate(Max(1, Scale(2)), Max(1, Scale(1)));
      AD2D.DrawRoundRectOutline(LBandRect, Max(2, Scale(4)), Theme('accent'), 0.7);
    end;

    var LCx := (LPl.Grip.Left + LPl.Grip.Right) div 2;
    var LCy := (LPl.Grip.Top + LPl.Grip.Bottom) div 2;
    for var C := 0 to 1 do
    begin
      for var R := -1 to 1 do
      begin
        var LDx := LCx - LGap div 2 + C * LGap;
        var LDy := LCy + R * LGap;
        AD2D.FillRect(Rect(LDx, LDy, LDx + LDot, LDy + LDot), LDotCol);
      end;
    end;
  end;

  { 드롭 위치 표시 — 강조색 바(드래그 중에만) }
  if FDragging and (not FDropIndicator.IsEmpty) then
  begin
    AD2D.FillRect(FDropIndicator, LAccentCol);
  end;
end;

procedure TBarContainer.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FDragReorder and (AButton = mbLeft) then
  begin
    var LBand := GripBandAt(AX, AY);
    var LPlace: TBarPlacement;
    if Assigned(LBand) and Assigned(LBand.Bar) and FindPlacement(LBand, LPlace) then
    begin
      FDragBand := LBand;
      FDragging := False;
      FDragStart := Point(AX, AY);
      FDropMode := dmNone;
      FDropIndicator := TRect.Empty;
      FLastIndicator := TRect.Empty;
      // 커서와 그립 좌상단의 오프셋 — 고스트(그립+밴드)가 잡은 지점 기준으로 따라오게 한다.
      FGrabOffset := Point(AX - LPlace.Grip.Left, AY - LPlace.Rect.Top);
      MouseCapture := True;
      // 그립 클릭은 소비 — 기본 처리(포커스/선택) 생략.
      Exit;
    end;
  end;

  inherited;
end;

procedure TBarContainer.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FDragBand) then
  begin
    // 버튼을 놓친 경우(캡처 유실) 방어 — 적용 없이 종료.
    if not (ssLeft in AShift) then
    begin
      ClearDrag;
      Invalidate;
      Exit;
    end;

    if not FDragging then
    begin
      if (Abs(AX - FDragStart.X) > Scale(4)) or (Abs(AY - FDragStart.Y) > Scale(4)) then
      begin
        FDragging := True;
        // 끌고 있는 툴바 스냅샷(그립+테두리) 고스트를 띄운다(밴드 배치는 건드리지 않음 → 떨림 없음).
        ShowGhost(FDragBand, ClientToScreen(Point(AX - FGrabOffset.X, AY - FGrabOffset.Y)));
      end;
    end;

    if FDragging then
    begin
      // 고스트만 커서를 따라 이동한다 — 실제 밴드는 드롭 전까지 그대로 둔다.
      MoveGhost(ClientToScreen(Point(AX - FGrabOffset.X, AY - FGrabOffset.Y)));

      // 드롭될 위치 표시 — 밴드는 고정이라 컨테이너 표면만(변화 시에만) 다시 그린다.
      ComputeDrop(AX, AY);
      if not (FDropIndicator = FLastIndicator) then
      begin
        FLastIndicator := FDropIndicator;
        Invalidate;
      end;
    end;

    Exit;
  end;

  { 평시 그립 호버 — 「여기를 잡으면 옮길 수 있다」는 사실은 마우스를 올려 봐야 알 수 있다.
    드래그 중에는 여기까지 오지 않는다(위에서 Exit). }
  var LHotBand: TBarBand := nil;
  if FDragReorder then
  begin
    LHotBand := GripBandAt(AX, AY);
  end;

  if FHotGripBand <> LHotBand then
  begin
    FHotGripBand := LHotBand;
    Invalidate;
  end;

  inherited;
end;

procedure TBarContainer.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FHotGripBand) then
  begin
    FHotGripBand := nil;
    Invalidate;
  end;
end;

procedure TBarContainer.AlignControls(AControl: TControl; var ARect: TRect);
begin
  inherited;

  { 주의: 컨테이너는 툴바의 표시를 밴드(Band.Visible)로 정하고 배치마다 그 값으로 덮는다 — 앱이 VCL 관례대로
    Toolbar.Visible := False 로 숨기면 다음 배치(창 크기 변경 등)에서 되살아났고, 숨긴 순간에는 자리도 다시 계산되지
    않아 빈칸이 남았다. 배치 밖에서 바뀐 툴바의 표시는 앱의 뜻으로 보고 밴드를 거기 맞춘다(밴드의 세터가 다시 배치한다).
    배치 중(FUpdatingLayout)에 컨테이너가 스스로 바꾼 것은 거른다. }
  if FUpdatingLayout or (not Assigned(FBands)) or (csDestroying in ComponentState) or
    (csLoading in ComponentState) then
  begin
    Exit;
  end;

  for var I := 0 to FBands.Count - 1 do
  begin
    var LBand := FBands[I];
    if Assigned(LBand.Bar) and (LBand.Bar = AControl) and (LBand.Visible <> LBand.Bar.Visible) then
    begin
      LBand.Visible := LBand.Bar.Visible;
    end;
  end;
end;

procedure TBarContainer.CancelPointerTracking;
begin
  inherited;

  { 주의: 끌거나 누른 채 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 버튼 떼기가 오지 않는다. 그대로 두면 버튼 없이 마우스만 움직여도 고스트 창이 화면에 남는다 — 상태를 내린다. }
  if Assigned(FDragBand) then
  begin
    ClearDrag;
    Invalidate;
  end;
end;

procedure TBarContainer.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FDragBand) and (AButton = mbLeft) then
  begin
    var LChanged := False;
    if FDragging then
    begin
      // 드롭 위치로 실제 재배치를 한 번만 수행한다(변화 있을 때만 True).
      ComputeDrop(AX, AY);
      LChanged := RearrangeForDrop;
    end;

    if MouseCapture then
    begin
      MouseCapture := False;
    end;

    ClearDrag;   // 고스트 파괴 포함
    Invalidate;  // 그립 강조 해제 리페인트

    // 드롭 확정 — 실제 배치가 바뀐 경우에만 영속 통지.
    if LChanged and Assigned(FOnBandReordered) then
    begin
      FOnBandReordered(Self);
    end;

    Exit;
  end;

  inherited;
end;

procedure TBarContainer.ClearDrag;
begin
  DestroyGhost;
  FDragBand := nil;
  FDragging := False;
  FDropMode := dmNone;
end;

procedure TBarContainer.ShowGhost(ABand: TBarBand; const AScreenTopLeft: TPoint);
var
  { 주의: 아래 Render 의 익명 메서드가 캡처한다 — 인라인 변수를 캡처하면 컴파일되지 않는다. }
  LBorderW: Integer;
  LH: Integer;
  LSnapshot: Vcl.Graphics.TBitmap;
  LW: Integer;
begin
  DestroyGhost;

  if not Assigned(ABand) or not Assigned(ABand.Bar) then
  begin
    Exit;
  end;

  var LPlace: TBarPlacement;
  if not FindPlacement(ABand, LPlace) then
  begin
    Exit;
  end;

  var LBar := ABand.Bar;
  var LGripW := LPlace.Rect.Left - LPlace.Grip.Left;   // 그립 폭(그립 비활성 시 0)
  if LGripW < 0 then
  begin
    LGripW := 0;
  end;

  LW := LGripW + LBar.Width;
  LH := LBar.Height;
  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  { 1) 스냅샷 — 그립 스트립(컨테이너 표면) + 밴드 본문(바).
    주의: <b>여기는 GDI 가 맞다</b>: 다른 창이 이미 그려 놓은 픽셀을 읽는 일은 BitBlt 말고
    방법이 없다. D2D 는 남의 창 표면을 읽지 못한다. }
  LSnapshot := Vcl.Graphics.TBitmap.Create;
  try
    LSnapshot.PixelFormat := pf32bit;
    LSnapshot.SetSize(LW, LH);

    { 그립 스트립 — 컨테이너 표면에서 복사(그립 점 + 배경) }
    if LGripW > 0 then
    begin
      var LContDC := GetDC(Handle);
      try
        BitBlt(LSnapshot.Canvas.Handle, 0, 0, LGripW, LH,
          LContDC, LPlace.Grip.Left, LPlace.Rect.Top, SRCCOPY);
      finally
        ReleaseDC(Handle, LContDC);
      end;
    end;

    { 밴드 본문 — 바 자체 DC 에서 복사(버튼 이미지) }
    var LBarDC := GetDC(LBar.Handle);
    try
      BitBlt(LSnapshot.Canvas.Handle, LGripW, 0, LBar.Width, LBar.Height,
        LBarDC, 0, 0, SRCCOPY);
    finally
      ReleaseDC(LBar.Handle, LBarDC);
    end;

    { 2) 고스트 창에 스냅샷 + 테두리를 얹는다. 레이어드 창·블렌드·메모리 DC 는
      TGhostWindow 가 전담한다. }
    FGhost := TGhostWindow.Create(Handle);
    FGhost.Opacity := GHOST_OPACITY;

    LBorderW := Max(1, Scale(1));
    if not FGhost.Render(LW, LH,
      procedure(AD2D: TD2DCanvas)
      begin
        AD2D.DrawBitmap(LSnapshot, Rect(0, 0, LW, LH));
        { 주의: 인자 순서는 (사각, 색, 알파, 두께) — 알파와 두께를 바꿔 넣으면 조용히 잘못 그려진다. }
        AD2D.DrawRect(Rect(0, 0, LW, LH), Theme('accent'), 1.0, LBorderW);
      end) then
    begin
      FreeAndNil(FGhost);
      Exit;
    end;
  finally
    LSnapshot.Free;
  end;

  FGhost.MoveTo(AScreenTopLeft);
  FGhost.Show;
end;

procedure TBarContainer.MoveGhost(const AScreenTopLeft: TPoint);
begin
  if Assigned(FGhost) then
  begin
    FGhost.MoveTo(AScreenTopLeft);
  end;
end;

procedure TBarContainer.DestroyGhost;
begin
  FreeAndNil(FGhost);
end;

function TBarContainer.GripBandAt(AX, AY: Integer): TBarBand;
begin
  Result := nil;

  for var LPl in FPlacements do
  begin
    if (not LPl.Grip.IsEmpty) and LPl.Grip.Contains(Point(AX, AY)) then
    begin
      Exit(LPl.Band);
    end;
  end;
end;

function TBarContainer.FindPlacement(ABand: TBarBand; out APlace: TBarPlacement): Boolean;
begin
  Result := False;

  for var LPl in FPlacements do
  begin
    if LPl.Band = ABand then
    begin
      APlace := LPl;
      Exit(True);
    end;
  end;
end;

procedure TBarContainer.ComputeDrop(AX, AY: Integer);
begin
  FDropMode := dmNone;
  FDropIndicator := TRect.Empty;

  if Length(FPlacements) = 0 then
  begin
    Exit;
  end;

  var LMargin := Scale(FContentMargin);
  var LRowGap := Scale(FRowSpacing);
  var LBar := Max(2, Scale(2));   // 인디케이터 두께
  var LFirstTop := FRowTops[0];
  var LLastBot := FRowTops[High(FRowTops)] + FLayoutRowH;

  { 첫 행 위 → 새 상단 행(가로 바) }
  if AY < LFirstTop - LRowGap then
  begin
    FDropMode := dmNewTop;
    var LY := Max(0, LFirstTop - LRowGap);
    FDropIndicator := Rect(LMargin, LY, ClientWidth - LMargin, LY + LBar);
    Exit;
  end;

  { 마지막 행 아래 → 새 하단 행(가로 바) }
  if AY > LLastBot + LRowGap then
  begin
    FDropMode := dmNewBottom;
    FDropIndicator := Rect(LMargin, LLastBot + LRowGap, ClientWidth - LMargin, LLastBot + LRowGap + LBar);
    Exit;
  end;

  { 그 외 — 가장 가까운 시각 행에 합류 }
  var LVRow := 0;
  var LBestDist := MaxInt;
  for var V := 0 to High(FRowTops) do
  begin
    var LCenter := FRowTops[V] + FLayoutRowH div 2;
    var LDist := Abs(AY - LCenter);
    if LDist < LBestDist then
    begin
      LBestDist := LDist;
      LVRow := V;
    end;
  end;

  var LLogicalRow := FVisualRowLogical[LVRow];

  { 주의: <b>자리가 있으면 그 줄에 넣는다 — 새 줄은 <u>들어갈 자리가 없을 때만</u> 만든다</b>.

    주의: <b>가리킨 줄에 남은 폭</b>을 잰다 — 그 줄의 오른쪽 끝에서 컨테이너 오른쪽 여백까지다.
      드래그 중인 밴드가 지금 그 줄에 있으면 <b>빼고</b> 센다(제가 저를 막으면 안 된다).
    주의: 자리가 없으면 그대로 합류시켜 봐야 다시 접혀 <b>제자리로 돌아간 것처럼</b> 보인다 —
      그때만 <see cref="dmNewAfter"/> 로 그 줄 아래에 줄을 하나 내어 준다. }
  var LRight := LMargin;
  var LOthers := 0;

  for var LPl in FPlacements do
  begin
    if (LPl.VisualRow = LVRow) and (LPl.Band <> FDragBand) then
    begin
      Inc(LOthers);

      if LPl.Rect.Right > LRight then
      begin
        LRight := LPl.Rect.Right;
      end;
    end;
  end;

  var LNeed := 0;

  if Assigned(FDragBand) and Assigned(FDragBand.Bar) then
  begin
    LNeed := FDragBand.Bar.ContentWidth;

    if LNeed <= 0 then
    begin
      LNeed := FDragBand.Bar.Width;
    end;

    if FDragReorder then
    begin
      Inc(LNeed, Scale(FGripWidth));
    end;

    Inc(LNeed, Scale(FBandSpacing));
  end;

  var LRoom := (LOthers = 0) or (LRight + LNeed <= ClientWidth - LMargin);

  if not LRoom then
  begin
    FDropMode := dmNewAfter;
    FDropRow := LLogicalRow;
    FDropIndex := 0;
    FDropIndicator := Rect(LMargin, FRowTops[LVRow] + FLayoutRowH,
      ClientWidth - LMargin, FRowTops[LVRow] + FLayoutRowH + LBar);

    Exit;
  end;

  FDropMode := dmJoin;
  FDropRow := LLogicalRow;

  { 대상 논리 행의 밴드(드래그 밴드 제외)를 논리 순서(시각행 → X)로 모은다. 폭 부족으로 행이
    여러 시각 줄로 랩된 경우에도 올바른 논리 순서를 유지하려면 X 만으로 정렬하면 안 된다. }
  var LRowBands := TList<TBarPlacement>.Create;
  try
    for var LPl in FPlacements do
    begin
      if (LPl.Band <> FDragBand) and (LPl.Band.Row = LLogicalRow) then
      begin
        LRowBands.Add(LPl);
      end;
    end;

    LRowBands.Sort(TComparer<TBarPlacement>.Construct(
      function(const A, B: TBarPlacement): Integer
      begin
        Result := A.VisualRow - B.VisualRow;
        if Result = 0 then
        begin
          Result := A.Rect.Left - B.Rect.Left;
        end;
      end));

    { 대상 시각 행(LVRow)보다 앞선 시각 줄에 있는 같은 논리 행 밴드 수 }
    var LBefore := 0;
    for var LPl in LRowBands do
    begin
      if LPl.VisualRow < LVRow then
      begin
        Inc(LBefore);
      end;
    end;

    { 대상 시각 행 안에서 커서 X 기준 로컬 삽입 위치 + 인디케이터 X.
      논리 인덱스 = (앞선 시각 줄 밴드 수) + (이 시각 줄 안에서의 로컬 위치) }
    var LLocal := 0;
    var LIndX := -1;
    var LHadInRow := False;
    for var LPl in LRowBands do
    begin
      if LPl.VisualRow <> LVRow then
      begin
        Continue;
      end;

      LHadInRow := True;
      var LMidX := (LPl.Rect.Left + LPl.Rect.Right) div 2;
      if AX >= LMidX then
      begin
        Inc(LLocal);
        LIndX := LPl.Rect.Right + Scale(FBandSpacing) div 2 - LBar div 2;   // 이 밴드 뒤(잠정)
      end
      else
      begin
        var LEdge := LPl.Grip.Left;   // 이 밴드 앞
        if LPl.Grip.IsEmpty then
        begin
          LEdge := LPl.Rect.Left - Scale(FBandSpacing) div 2;
        end;

        LIndX := LEdge - LBar div 2;
        Break;
      end;
    end;

    FDropIndex := LBefore + LLocal;

    if (not LHadInRow) or (LIndX < 0) then
    begin
      LIndX := LMargin;   // 이 시각 줄에 밴드 없음(이론상 드묾)
    end;

    FDropIndicator := Rect(LIndX, FRowTops[LVRow], LIndX + LBar, FRowTops[LVRow] + FLayoutRowH);
  finally
    LRowBands.Free;
  end;
end;

function TBarContainer.RearrangeForDrop: Boolean;
begin
  Result := False;

  if not Assigned(FDragBand) or (FDropMode = dmNone) then
  begin
    Exit;
  end;

  { 논리 행별 밴드 목록(드래그 밴드 제외)을 현재 배치 순서(FPlacements = 좌→우·상→하)로 수집 }
  var LRows := TList<TList<TBarBand>>.Create;
  var LRowKeys := TList<Integer>.Create;
  try
    for var LPl in FPlacements do
    begin
      if LPl.Band = FDragBand then
      begin
        Continue;
      end;

      var LKeyIdx := LRowKeys.IndexOf(LPl.Band.Row);
      if LKeyIdx < 0 then
      begin
        LRowKeys.Add(LPl.Band.Row);
        LRows.Add(TList<TBarBand>.Create);
        LKeyIdx := LRowKeys.Count - 1;
      end;

      LRows[LKeyIdx].Add(LPl.Band);
    end;

    { 드래그 밴드 삽입 }
    if FDropMode = dmNewTop then
    begin
      var LNew := TList<TBarBand>.Create;
      LNew.Add(FDragBand);
      LRows.Insert(0, LNew);
      LRowKeys.Insert(0, -1);
    end
    else
    if FDropMode = dmNewBottom then
    begin
      var LNew := TList<TBarBand>.Create;
      LNew.Add(FDragBand);
      LRows.Add(LNew);
      LRowKeys.Add(MaxInt);
    end
    else
    if FDropMode = dmNewAfter then
    begin
      { 접힌 줄에 놓았다 — <c>FDropRow</c> <b>바로 뒤</b>에 줄을 하나 만들어 놓는다.
        주의: 행 번호는 아래에서 <b>차례대로 다시 매긴다</b>(0,1,2…)므로 여기서는 자리만 잡는다. }
      var LNew := TList<TBarBand>.Create;
      LNew.Add(FDragBand);

      var LAt := LRowKeys.IndexOf(FDropRow);

      if LAt < 0 then
      begin
        LRows.Add(LNew);
        LRowKeys.Add(FDropRow);
      end
      else
      begin
        LRows.Insert(LAt + 1, LNew);
        LRowKeys.Insert(LAt + 1, FDropRow);
      end;
    end
    else
    begin
      // dmJoin
      var LKeyIdx := LRowKeys.IndexOf(FDropRow);
      if LKeyIdx < 0 then
      begin
        // 대상 행이 드래그 밴드만 있던 행이라 비어 사라진 경우 — 새 행으로 취급.
        var LNew := TList<TBarBand>.Create;
        LNew.Add(FDragBand);
        LRows.Add(LNew);
        LRowKeys.Add(FDropRow);
      end
      else
      begin
        var LTarget := LRows[LKeyIdx];
        var LIns := FDropIndex;
        if LIns < 0 then
        begin
          LIns := 0;
        end;

        if LIns > LTarget.Count then
        begin
          LIns := LTarget.Count;
        end;

        LTarget.Insert(LIns, FDragBand);
      end;
    end;

    { 변화 판정 — 새 (Row,OrderInRow)가 현재와 모두 같으면(같은 슬롯 내 이동) 재배치·리페인트 생략.
      드래그 중 매 픽셀마다 리레이아웃하지 않아 부드럽게 유지된다(슬롯 경계를 넘을 때만 반영). }
    var LChanged := False;
    for var R := 0 to LRows.Count - 1 do
    begin
      for var O := 0 to LRows[R].Count - 1 do
      begin
        if (LRows[R][O].Row <> R) or (LRows[R][O].OrderInRow <> O) then
        begin
          LChanged := True;
          Break;
        end;
      end;

      if LChanged then
      begin
        Break;
      end;
    end;

    if not LChanged then
    begin
      Exit(False);
    end;

    { 재정규화 — 논리 Row 0..k, OrderInRow 0..n(빈 행은 자연 소멸). 항목별 Update 억제 }
    FBands.BeginUpdate;
    try
      for var R := 0 to LRows.Count - 1 do
      begin
        for var O := 0 to LRows[R].Count - 1 do
        begin
          LRows[R][O].Row := R;
          LRows[R][O].OrderInRow := O;
        end;
      end;
    finally
      FBands.EndUpdate;
    end;

    Relayout;
    Result := True;
  finally
    for var R := 0 to LRows.Count - 1 do
    begin
      LRows[R].Free;
    end;

    LRows.Free;
    LRowKeys.Free;
  end;
end;

procedure TBarContainer.Loaded;
begin
  inherited;

  Relayout;
end;

procedure TBarContainer.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent is TToolBar) and Assigned(FBands) then
  begin
    var LBand := FBands.FindByBar(TToolBar(AComponent));
    if Assigned(LBand) then
    begin
      LBand.Bar := nil;   // dangling 방지 — Update → Relayout
    end;
  end;
end;

procedure TBarContainer.CreateWnd;
begin
  inherited;

  // Parent 가 없어 Relayout 이 건너뛰어졌던 배치를 핸들 확보 시점에 복구한다.
  Relayout;
end;

procedure TBarContainer.Resize;
begin
  inherited;

  { 폭 변경 시 랩 경계를 다시 계산. Height 세팅으로 인한 재진입은 FUpdatingLayout 가드로 무시. }
  Relayout;
end;

procedure TBarContainer.CMBarRealign(var AMsg: TMessage);
begin
  if (csDestroying in ComponentState) or not Assigned(Parent) then
  begin
    Exit;
  end;

  Parent.Realign;
end;

procedure TBarContainer.DoLayoutChanged;
begin
  if Assigned(FOnLayoutChanged) then
  begin
    FOnLayoutChanged(Self);
  end;
end;

procedure TBarContainer.SetAutoSizeHeight(AValue: Boolean);
begin
  if FAutoSizeHeight <> AValue then
  begin
    FAutoSizeHeight := AValue;
    Relayout;
  end;
end;

procedure TBarContainer.SetBandSpacing(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FBandSpacing <> AValue then
  begin
    FBandSpacing := AValue;
    Relayout;
  end;
end;

procedure TBarContainer.SetBands(AValue: TBarBands);
begin
  FBands.Assign(AValue);
end;

procedure TBarContainer.SetContentMargin(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FContentMargin <> AValue then
  begin
    FContentMargin := AValue;
    Relayout;
  end;
end;

procedure TBarContainer.SetRowHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRowHeight <> AValue then
  begin
    FRowHeight := AValue;
    Relayout;
  end;
end;

procedure TBarContainer.SetRowSpacing(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRowSpacing <> AValue then
  begin
    FRowSpacing := AValue;
    Relayout;
  end;
end;

procedure TBarContainer.SetShowRowSeparators(AValue: Boolean);
begin
  if FShowRowSeparators <> AValue then
  begin
    FShowRowSeparators := AValue;
    Invalidate;
  end;
end;

{$ENDREGION}

var
  BarContainerResStrings: array[0..0] of TResStringItem;

initialization
  BarContainerResStrings[0].Res := @SBarContainerToolbarNoNameExcludedFormat; BarContainerResStrings[0].Name := 'SBarContainerToolbarNoNameExcludedFormat';
  RegisterLangStrings('Vcl.BarContainer', BarContainerResStrings);

finalization
  UnregisterLangStrings(BarContainerResStrings);

end.
