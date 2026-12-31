/// <summary>
///   Grid that groups columns in bands. Bands can form a hierarchy.
/// </summary>
/// <remarks>
///   Warning: it inherits <c>TGrid</c> but overrides only the layout hooks: <c>BuildCellSlots</c>,
///   <c>HeaderTotalHeight</c>, <c>HeaderBandsHeight</c>, <c>PaintHeaderBandArea</c>. Rendering, hit testing and
///   coordinate computation are handled by the base grid from the slot list alone, so no long render function is
///   duplicated here.
///
///   <para>Warning: band information is kept separately by this class instead of in <c>TGridColumn</c> so that
///   properties meaningless to users of a flat grid are not exposed in the Object Inspector and the form file.</para>
///
///   <para>It can also stack columns in several lines: each band has <c>LineCount</c> and <c>ColumnLine</c>
///   decides which line a column goes on. The row height is decided by the maximum of all bands' <c>LineCount</c> and
///   per-line height is divided by <c>LineWeight</c>.
///   Warning: this paragraph long said "next stage": after the feature came in only the document remained. A
///   unit header comment is the first source for judging what exists, so left as is, nobody uses a feature that
///   exists.</para>
/// </remarks>
unit Vcl.BandGrid;

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  System.UITypes,
  System.Classes,
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Winapi.Messages,   { TMessage, CM_MOUSELEAVE: clears hover when leaving the band header }
  Vcl.WinControls,
  System.Json,
  System.JsonHelpers,
  System.Generics.Collections,
  Vcl.Glyphs,
  Vcl.Controls,
  Vcl.Grid,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>Side of the band collapse glyph (96 DPI logical value).</summary>
  BAND_GLYPH_SIZE_96 = 12;
  /// <summary>Margin between the glyph and the band edge (96 DPI logical value).</summary>
  BAND_GLYPH_PAD_96 = 3;

type
  /// <summary>Which side the band is fixed to.</summary>
  TBandFixKind = (
    bfkNone,
    bfkLeft,
    bfkRight
  );

  TBandGrid = class;

  /// <summary>One band grouping columns. Can be a child of another band.</summary>
  TGridBand = class(TCollectionItem)
  private
    FCaption: string;
    FCollapsed: Boolean;
    FFixed: TBandFixKind;
    FLineCount: Integer;
    FParentIndex: Integer;
    FVisible: Boolean;
    procedure SetCaption(const AValue: string);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetFixed(AValue: TBandFixKind);
    procedure SetLineCount(AValue: Integer);
    procedure SetParentIndex(AValue: Integer);
    procedure SetVisible(AValue: Boolean);
    /// <summary>Notifies the owning grid of a change.</summary>
    procedure NotifyGrid;
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Text shown in the band header.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Collapsed state. When collapsed, only the first column of its columns remains and the rest disappear.
    /// </summary>
    /// <remarks>
    ///   Warning: one column is left: with width 0 the band itself would vanish from the screen and could not be
    ///   expanded again. If there are child bands, the columns under them collapse too.
    /// </remarks>
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    /// <summary>
    ///   Which side, left or right, to fix this band to. Its columns are taken out of scrolling as a whole.
    /// </summary>
    /// <remarks>
    ///   Warning: band fixing takes precedence over the grid's <c>FixedCols</c> (the first several) rule. If
    ///   the two rules overlap on one column, the band wins: the point is that you fix a band and need not adjust
    ///   <c>FixedCols</c> each time the column count changes. Child bands follow the parent's fixing.
    /// </remarks>
    property Fixed: TBandFixKind read FFixed write SetFixed default bfkNone;
    /// <summary>Number of lines this band takes (default 1). With 2 or more, one row is stacked in several
///   lines.</summary>
    property LineCount: Integer read FLineCount write SetLineCount default 1;
    /// <summary>Parent band index. -1 is top level.</summary>
    property ParentIndex: Integer read FParentIndex write SetParentIndex default -1;
    /// <summary>Whether shown. Turning off hides its columns too.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>Band collection.</summary>
  TGridBands = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGridBand;
    procedure SetItem(AIndex: Integer; AValue: TGridBand);
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Creates the collection.</summary>
    /// <param name="AOwner">Owning grid.</param>
    constructor Create(AOwner: TBandGrid);

    /// <summary>Adds an empty band.</summary>
    function Add: TGridBand;
    /// <summary>Adds a band.</summary>
    /// <param name="ACaption">Text shown in the header.</param>
    /// <param name="AParentIndex">Parent band index. -1 is top level.</param>
    /// <returns>The added band.</returns>
    function AddBand(const ACaption: string; AParentIndex: Integer = -1): TGridBand;

    /// <summary>Accesses a band by index.</summary>
    property Items[AIndex: Integer]: TGridBand read GetItem write SetItem; default;
  end;

  /// <summary>Which band and which line a column is in.</summary>
  TBandColumnInfo = record
    /// <summary>Index of the owning band. -1 means no band.</summary>
    BandIndex: Integer;
    /// <summary>Which line within the band. Default 0.</summary>
    LineIndex: Integer;
  end;

  /// <summary>Grid that groups columns in bands.</summary>
  [ComponentPlatforms(pfidWindows)]
  TBandGrid = class(TGrid)
  strict private
    FBands: TGridBands;
    FBandRowHeight: Integer;
    /// <summary>Band membership per column index. Grows with the column count.</summary>
    FColumnInfo: TArray<TBandColumnInfo>;
    /// <summary>Whether the bands were converted automatically from <c>HeaderGroup</c> (distinguished from user-defined
///   ones).</summary>
    FAutoBands: Boolean;

    /// <summary>Height weight per line. Empty or 0 is taken as 1.</summary>
    FLineWeights: TArray<Integer>;

    { Reordering by dragging band headers }
    /// Band being dragged. -1 means not dragging.
    FBandDrag: Integer;
    /// Band at the drop position currently pointed at. -1 if none.
    FBandDropTarget: Integer;
    /// Band under the mouse. -1 if none (for hover display only).
    FBandHot: Integer;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  GetColumnBand(ACol: Integer): Integer;
    function  GetLineWeight(ALine: Integer): Integer;
    procedure SetLineWeight(ALine, AValue: Integer);
    /// <summary>Sum of weights of lines 0..ACount-1. 0 if ACount is 0 (for computing accumulated offsets).</summary>
    function  LineWeightSum(ACount: Integer): Integer;
    function  GetColumnLine(ACol: Integer): Integer;
    procedure SetBandRowHeight(AValue: Integer);
    procedure SetBands(AValue: TGridBands);
    procedure SetColumnBand(ACol: Integer; AValue: Integer);
    procedure SetColumnLine(ACol: Integer; AValue: Integer);
    /// <summary>Grows the mapping arrays to the column count (new slots have no band).</summary>
    procedure EnsureColumnInfo;
    /// <summary>
    ///   If <c>HeaderGroup</c> is filled and there is no band at all, moves it into one-level bands.
    /// </summary>
    /// <remarks>
    ///   A bridge so the screen comes out as before when switching from a flat grid to a band grid. Warning: it does
    ///   not work once the user makes even one band: mixing the two models, you could not tell from the screen which
    ///   one won.
    /// </remarks>
    procedure AutoConvertHeaderGroups;
    /// <summary>Hierarchy depth of the bands (top level = 1). 0 if there are no bands.</summary>
    function  BandDepth: Integer;
    /// <summary>How many levels down the band is (top level = 0). -1 for a missing band.</summary>
    function  BandLevel(ABandIndex: Integer): Integer;
    /// <summary>True if this band or any ancestor is hidden.</summary>
    function  IsBandHidden(ABandIndex: Integer): Boolean;
    /// <summary>The outermost band that makes this band collapsed. -1 if not collapsed.</summary>
    /// <remarks>
    ///   Warning: it must be the outermost. If the parent is collapsed, only the parent's first column should remain
    ///   on screen even if the child is expanded, so the parent is the reference for choosing the surviving column.
    /// </remarks>
    /// <param name="ABandIndex">Target band.</param>
    function  OuterCollapsedBand(ABandIndex: Integer): Integer;
    /// <summary>First visible column belonging to the band. -1 if none.</summary>
    /// <param name="ABandIndex">Target band (including columns of child bands).</param>
    function  FirstBandColumn(ABandIndex: Integer): Integer;
    /// <summary>Whether collapsing takes this column off the screen.</summary>
    /// <param name="ACol">Column index.</param>
    function  IsColumnCollapsedAway(ACol: Integer): Boolean;
    /// <summary>Fixing direction applied to this band. The outermost setting among ancestors wins.</summary>
    /// <param name="ABandIndex">Target band.</param>
    function  BandFixKind(ABandIndex: Integer): TBandFixKind;
    /// <summary>Fixing direction applied to the column (by band). <c>bfkNone</c> if no band fixing.</summary>
    /// <param name="ACol">Column index.</param>
    function  ColumnFixKind(ACol: Integer): TBandFixKind;
    /// <summary>Whether any band uses band fixing.</summary>
    function  HasBandFixing: Boolean;
    /// <summary>
    ///   Band covering the column at that level. If the column's band is deeper, walks up the ancestors.
    /// </summary>
    /// <remarks>Warning: drawing and hit testing must use the same rule: a mismatch makes a glyph that cannot be
    ///   pressed.</remarks>
    /// <param name="ACol">Column index.</param>
    /// <param name="ALevel">Band level (0 = top).</param>
    /// <returns>Band index. -1 if there is no band at that level.</returns>
    function  BandAtLevel(ACol, ALevel: Integer): Integer;
    /// <summary>Column range belonging to the band. False if there is none.</summary>
    /// <param name="ABandIndex">Target band.</param>
    /// <param name="AFirst">First column index.</param>
    /// <param name="ALast">Last column index.</param>
    function  BandColumnRange(ABandIndex: Integer; out AFirst, ALast: Integer): Boolean;
    /// <summary>Band at the coordinate (including the level). -1 if not in the band area.</summary>
    /// <param name="AX">Control coordinate X.</param>
    /// <param name="AY">Control coordinate Y.</param>
    function  BandAtPos(AX, AY: Integer): Integer;
    /// <summary>Rectangle the collapse glyph occupies within a band caption cell.</summary>
    /// <param name="ABandRect">Rectangle of the whole band block.</param>
    function  BandGlyphRect(const ABandRect: TRect): TRect;
    /// <summary>Finds the collapse glyph of the band at the coordinate.</summary>
    /// <param name="AX">Control coordinate X.</param>
    /// <param name="AY">Control coordinate Y.</param>
    /// <returns>Band index if over the glyph, otherwise -1.</returns>
    function  BandGlyphAt(AX, AY: Integer): Integer;
    /// <summary>Whether there is any visible band with this band as parent.</summary>
    /// <param name="ABandIndex">Target band.</param>
    function  BandHasChildren(ABandIndex: Integer): Boolean;
    /// <summary>Height of one column header line (device pixels).</summary>
    function  LineHeight: Integer;
    /// <summary>
    ///   Range of lines a column takes within a row.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>LineCount</c> can differ per band. The row height is decided by the maximum, so a column of a
    ///   band with few lines must stretch vertically so nothing is empty below (1-line band + 2-line band → the
    ///   column of the 1-line band takes 2 lines).
    /// </remarks>
    /// <param name="ACol">Column index.</param>
    /// <param name="AStart">Start line (0-based).</param>
    /// <param name="ASpan">Number of lines taken.</param>
    procedure ColumnLineMetrics(ACol: Integer; out AStart, ASpan: Integer);
    /// <summary>Builds a multi-line layout (used only when <c>RowLineCount &gt; 1</c>).</summary>
    /// <param name="ASlots">List to fill.</param>
    procedure BuildMultiLineSlots(var ASlots: TArray<TGridCellSlot>);
    function  IsBandsStored: Boolean;
  protected
    /// <summary>
    ///   Keeps each column's band and line membership (<c>ColumnBand</c>, <c>ColumnLine</c>) in the DFM as
    ///   <c>ColumnBands</c> ("band:line" per column, joined with ;). So band headers show at design time too.
    /// </summary>
    procedure DefineProperties(AFiler: TFiler); override;
    procedure ReadColumnBands(AReader: TReader);
    procedure WriteColumnBands(AWriter: TWriter);
    function  HasColumnBands: Boolean;
    /// <summary>Band header at design time → that band, otherwise the column header (inherited).</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    procedure BuildCellSlots(var ASlots: TArray<TGridCellSlot>); override;
    /// <summary>Maximum of all bands' <c>LineCount</c>. 1 if there are no bands.</summary>
    function  RowLineCount: Integer; override;
    function  HeaderTotalHeight: Integer; override;
    function  HeaderBandsHeight: Integer; override;
    function  ColumnHeaderTop(ACol, ABandTop, AColTop: Integer): Integer; override;
    function  ColumnHeaderBottom(ACol, AColTop, AColBot: Integer): Integer; override;
    procedure PaintHeaderBandArea(ATop, ABottom: Integer;
      AKind: TGridFixedKind; ABaseX, AClipLeft, AClipRight: Integer); override;
  protected
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MoveColumn(AFromIndex, AToIndex: Integer); override;
    /// <summary>
    ///   When a column comes in or goes out, inserts and removes in the band membership arrays at the same
    ///   place.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>EnsureColumnInfo</c> only grows. So deleting a middle column left the array as is and
    ///   the memberships of the later columns all shifted by one: deleting just one column moved other columns
    ///   under the wrong band.
    ///   <para><c>MoveColumn</c> knew the same danger and handled it, but only add and delete were missing:
    ///   because no notification came there was no place to touch.</para>
    /// </remarks>
    procedure ColumnNotify(AColumn: TGridColumn; AAction: TCollectionNotification); override;
    /// <summary>
    ///   A column removed from the screen by a collapsed or hidden band is treated as not present.
    /// </summary>
    /// <remarks>
    ///   Warning: without this override columns not on screen were mixed into copy and export, and paste
    ///   wrote values into collapsed columns too: the user thinks of pasting into 3 columns while 9 collapsed
    ///   columns are overwritten with them.
    /// </remarks>
    function  IsColumnDisplayed(ACol: Integer): Boolean; override;
    procedure LineBounds(ARowHeight, ALine, ASpan: Integer; out AOffset, AHeight: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Stores the base layout (column width, order, visibility, sort, grouping) plus band state.
    /// </summary>
    /// <remarks>
    ///   Warning: it stores band collapsed, visible and fixed state together with column membership and line.
    ///   Without this, column width and order come back but only bands are restored expanded, which is even more
    ///   confusing.
    ///   <para>Warning: bands have no name, so they are matched by index: a layout from after the band
    ///   composition itself changed is not restored (if the counts differ, the band part is skipped entirely).
    ///   Matching by caption would break the moment it is translated.</para>
    /// </remarks>
    function  SaveLayout: string; override;
    /// <summary>After restoring the base layout, restores band collapsed, visible and fixed state and the columns' band
///   membership and line.</summary>
    /// <remarks>Warning: if the band count or column count differs from when saved, that part is skipped entirely
    ///   (matched by index).</remarks>
    procedure LoadLayout(const AJson: string); override;

    /// <summary>Recalculates layout and headers (call after changing bands or membership in code).</summary>
    procedure BandsChanged;

    /// <summary>
    ///   Height weight of line <c>ALine</c> within a row. Default 1.
    /// </summary>
    /// <remarks>
    ///   Warning: it is a ratio, not absolute pixels. The row height is shared by the weight ratio. Row height
    ///   can differ per row via <c>OnGetRowHeight</c>, so absolute values would not add up to the row height. Example:
    ///   2 lines with weights 2,1 give 2/3 on top and 1/3 below.
    /// </remarks>
    /// <param name="ALine">Line index (0-based).</param>
    property LineWeight[ALine: Integer]: Integer read GetLineWeight write SetLineWeight;
    /// <summary>Moves a band to a sibling band position. Its columns follow as a whole.</summary>
    /// <remarks>Bands with different parents are not moved: the hierarchy would break.</remarks>
    /// <param name="ASource">Band to move.</param>
    /// <param name="ATarget">Band at the drop position.</param>
    procedure MoveBand(ASource, ATarget: Integer);
    /// <summary>Collapses or expands a band.</summary>
    /// <param name="ABandIndex">Target band.</param>
    /// <param name="ACollapsed">True collapses it.</param>
    procedure SetBandCollapsed(ABandIndex: Integer; ACollapsed: Boolean);
    /// <summary>Whether the band is worth collapsing: the glyph is shown only if there is something to hide besides the
///   remaining column.</summary>
    /// <param name="ABandIndex">Target band.</param>
    function  BandCanCollapse(ABandIndex: Integer): Boolean;
    /// <summary>Adds band commands to the grid's commands.</summary>
    procedure ListCommands(AList: TControlCommands); override;

    /// <summary>Index of the band the column belongs to. -1 means no band.</summary>
    /// <param name="ACol">Column index.</param>
    property ColumnBand[ACol: Integer]: Integer read GetColumnBand write SetColumnBand;
    /// <summary>A band is about to be deleted: fixes the band number of the columns. Called by the band
///   collection.</summary>
    /// <param name="ABandIndex">Band to be deleted.</param>
    procedure BandRemoving(ABandIndex: Integer);
    /// <summary>Which line within the band the column is on.</summary>
    /// <param name="ACol">Column index.</param>
    property ColumnLine[ACol: Integer]: Integer read GetColumnLine write SetColumnLine;
  published
    /// <summary>Band definitions.</summary>
    property Bands: TGridBands read FBands write SetBands stored IsBandsStored;
    /// <summary>
    ///   Height of one band line (96 DPI logical value).
    /// </summary>
    /// <remarks>
    ///   Kept separate from the column header (<c>HeaderHeight</c>) because band lines must be low for the hierarchy
    ///   to read and the header would eat up the screen as it gets deeper.
    /// </remarks>
    property BandRowHeight: Integer read FBandRowHeight write SetBandRowHeight default 24;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.BandGridActions;
{$ENDREGION}

{$REGION 'TGridBand'}

constructor TGridBand.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FLineCount := 1;
  FParentIndex := -1;
  FVisible := True;
end;

procedure TGridBand.Assign(ASource: TPersistent);
begin
  if ASource is TGridBand then
  begin
    var LSrc := TGridBand(ASource);

    FCaption := LSrc.FCaption;
    FLineCount := LSrc.FLineCount;
    FParentIndex := LSrc.FParentIndex;
    FVisible := LSrc.FVisible;

    Changed(False);

    Exit;
  end;

  inherited;
end;

function TGridBand.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Exit(FCaption);
  end;

  Result := inherited GetDisplayName;
end;

procedure TGridBand.NotifyGrid;
begin
  if (Collection <> nil) and (TGridBands(Collection).Owner is TBandGrid) then
  begin
    TBandGrid(TGridBands(Collection).Owner).BandsChanged;
  end;
end;

procedure TGridBand.SetFixed(AValue: TBandFixKind);
begin
  if FFixed = AValue then
  begin
    Exit;
  end;

  FFixed := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed = AValue then
  begin
    Exit;
  end;

  FCollapsed := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetCaption(const AValue: string);
begin
  if FCaption = AValue then
  begin
    Exit;
  end;

  FCaption := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetLineCount(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FLineCount = AValue then
  begin
    Exit;
  end;

  FLineCount := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetParentIndex(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  { 주의: 자기 자신을 부모로 두면 계층 탐색이 무한 루프에 빠진다. }
  if AValue = Index then
  begin
    AValue := -1;
  end;

  if FParentIndex = AValue then
  begin
    Exit;
  end;

  FParentIndex := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;
  NotifyGrid;
end;

{$ENDREGION}

{$REGION 'TGridBands'}

constructor TGridBands.Create(AOwner: TBandGrid);
begin
  inherited Create(AOwner, TGridBand);
end;

function TGridBands.Add: TGridBand;
begin
  Result := TGridBand(inherited Add);
end;

function TGridBands.AddBand(const ACaption: string; AParentIndex: Integer): TGridBand;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.ParentIndex := AParentIndex;
end;

function TGridBands.GetItem(AIndex: Integer): TGridBand;
begin
  Result := TGridBand(inherited Items[AIndex]);
end;

procedure TGridBands.SetItem(AIndex: Integer; AValue: TGridBand);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TGridBands.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 컬럼의 소속 밴드와 밴드의 부모는 <b>밴드 번호</b>로 적혀 있다. 밴드가 빠질 때 그 번호들을 고치지 않으면
    뒤 밴드의 컬럼이 전부 한 칸 옆 밴드로 가고 자식 밴드가 엉뚱한 부모에 붙는다. 빠지는 밴드를 가리키던 것은
    「없음」(-1)으로, 그 뒤의 번호는 하나씩 당긴다. }
  if (AAction = cnExtracting) and (Owner is TBandGrid) and
     not (csDestroying in TBandGrid(Owner).ComponentState) then
  begin
    var LGone := AItem.Index;

    for var I := 0 to Count - 1 do
    begin
      var LBand := TGridBand(inherited Items[I]);
      if LBand.FParentIndex = LGone then
      begin
        LBand.FParentIndex := -1;
      end
      else
      if LBand.FParentIndex > LGone then
      begin
        Dec(LBand.FParentIndex);
      end;
    end;

    TBandGrid(Owner).BandRemoving(LGone);
  end;

  inherited;
end;

procedure TGridBands.Update(AItem: TCollectionItem);
begin
  inherited;

  if Owner is TBandGrid then
  begin
    TBandGrid(Owner).BandsChanged;
  end;
end;

{$ENDREGION}

{$REGION 'TBandGrid'}

function TBandGrid.IsBandsStored: Boolean;
begin
  Result := Bands.Count > 0;
end;

constructor TBandGrid.Create(AOwner: TComponent);
begin
  FBandDrag := -1;
  FBandDropTarget := -1;
  FBandHot := -1;
  inherited;

  FBandRowHeight := 24;
  FBands := TGridBands.Create(Self);
end;

destructor TBandGrid.Destroy;
begin
  FreeAndNil(FBands);

  inherited;
end;

procedure TBandGrid.BandsChanged;
begin
  { 주의: <b>파괴 중에는 다시 재지 않는다.</b> 이 함수는 컬럼 컬렉션의 <c>Notify</c> 를 타고도
    불리는데, 소멸자가 <c>FreeAndNil(FBands)</c> 를 한 <b>뒤</b> <c>inherited</c> 가 컬럼을
    해제하면서 그 통지가 들어온다 — 그때 <c>UpdateMetrics</c> → <c>ContentTop</c> →
    <c>HeaderTotalHeight</c> → <c>RowLineCount</c> 가 <b>이미 해제된 FBands</b> 의 Count 를
    읽어 AV(Read of address $10)가 난다. UIA 콜백 안에서 나면 <c>RunMain</c> 이 삼켜
    화면에는 아무 일도 없어 보이고 로그 한 줄만 남는다.
    파괴 중에 배치를 다시 잴 이유는 없으므로 그냥 물러난다. }
  if (csDestroying in ComponentState) or not Assigned(FBands) then
  begin
    Exit;
  end;

  InvalidateCellSlots;
  UpdateMetrics;
  Invalidate;
end;

procedure TBandGrid.EnsureColumnInfo;
begin
  var LOld := Length(FColumnInfo);
  if LOld >= Columns.Count then
  begin
    Exit;
  end;

  SetLength(FColumnInfo, Columns.Count);
  for var I := LOld to High(FColumnInfo) do
  begin
    FColumnInfo[I].BandIndex := -1;
    FColumnInfo[I].LineIndex := 0;
  end;
end;

procedure TBandGrid.DefineProperties(AFiler: TFiler);
begin
  inherited;
  AFiler.DefineProperty('ColumnBands', ReadColumnBands, WriteColumnBands, HasColumnBands);
end;

function TBandGrid.HasColumnBands: Boolean;
begin
  for var LInfo in FColumnInfo do
  begin
    if (LInfo.BandIndex >= 0) or (LInfo.LineIndex > 0) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TBandGrid.WriteColumnBands(AWriter: TWriter);
begin
  EnsureColumnInfo;
  var SB := TStringBuilder.Create;
  try
    for var I := 0 to Columns.Count - 1 do
    begin
      if I > 0 then
      begin
        SB.Append(';');
      end;

      SB.Append(FColumnInfo[I].BandIndex).Append(':').Append(FColumnInfo[I].LineIndex);
    end;

    AWriter.WriteString(SB.ToString);
  finally
    SB.Free;
  end;
end;

procedure TBandGrid.ReadColumnBands(AReader: TReader);
begin
  var LParts := string(AReader.ReadString).Split([';']);
  EnsureColumnInfo;
  if Length(FColumnInfo) < Length(LParts) then
  begin
    SetLength(FColumnInfo, Length(LParts));
  end;

  for var I := 0 to High(LParts) do
  begin
    var LPair := LParts[I].Split([':']);
    FColumnInfo[I].BandIndex := StrToIntDef(LPair[0], -1);
    FColumnInfo[I].LineIndex := 0;
    if Length(LPair) > 1 then
    begin
      FColumnInfo[I].LineIndex := StrToIntDef(LPair[1], 0);
    end;
  end;
end;

function TBandGrid.GetColumnBand(ACol: Integer): Integer;
begin
  EnsureColumnInfo;

  if (ACol < 0) or (ACol > High(FColumnInfo)) then
  begin
    Exit(-1);
  end;

  Result := FColumnInfo[ACol].BandIndex;
end;

procedure TBandGrid.SetColumnBand(ACol: Integer; AValue: Integer);
begin
  EnsureColumnInfo;

  if (ACol < 0) or (ACol > High(FColumnInfo)) then
  begin
    Exit;
  end;

  if FColumnInfo[ACol].BandIndex = AValue then
  begin
    Exit;
  end;

  FColumnInfo[ACol].BandIndex := AValue;
  BandsChanged;
end;

function TBandGrid.GetColumnLine(ACol: Integer): Integer;
begin
  EnsureColumnInfo;

  if (ACol < 0) or (ACol > High(FColumnInfo)) then
  begin
    Exit(0);
  end;

  Result := FColumnInfo[ACol].LineIndex;
end;

procedure TBandGrid.SetColumnLine(ACol: Integer; AValue: Integer);
begin
  EnsureColumnInfo;

  if (ACol < 0) or (ACol > High(FColumnInfo)) then
  begin
    Exit;
  end;

  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FColumnInfo[ACol].LineIndex = AValue then
  begin
    Exit;
  end;

  FColumnInfo[ACol].LineIndex := AValue;
  BandsChanged;
end;

procedure TBandGrid.AutoConvertHeaderGroups;
begin
  { 사용자가 밴드를 정의했으면 손대지 않는다. }
  if (FBands.Count > 0) and not FAutoBands then
  begin
    Exit;
  end;

  { 주의: 자동 밴드는 배치를 다시 짤 때마다 새로 만든다. 사용자가 접거나 고정하거나 숨긴 것은 캡션을 열쇠로 들고 넘어간다 —
    그러지 않으면 접자마자(접기가 배치를 무효화한다) 도로 펴진다. }
  var LKeptCaptions: TArray<string>;
  var LKeptCollapsed: TArray<Boolean>;
  var LKeptFixed: TArray<TBandFixKind>;
  var LKeptVisible: TArray<Boolean>;

  if FAutoBands then
  begin
    for var I := 0 to FBands.Count - 1 do
    begin
      LKeptCaptions := LKeptCaptions + [FBands[I].Caption];
      LKeptCollapsed := LKeptCollapsed + [FBands[I].Collapsed];
      LKeptFixed := LKeptFixed + [FBands[I].Fixed];
      LKeptVisible := LKeptVisible + [FBands[I].Visible];
    end;

    FBands.Clear;
    FAutoBands := False;
  end;

  EnsureColumnInfo;

  var LCurrent := '';
  var LBandIndex := -1;
  var LUsed := 0;

  for var I := 0 to Columns.Count - 1 do
  begin
    var LGroup := Columns[I].HeaderGroup;
    if LGroup = '' then
    begin
      FColumnInfo[I].BandIndex := -1;
      LCurrent := '';
      LBandIndex := -1;

      Continue;
    end;

    if (LBandIndex < 0) or not SameText(LGroup, LCurrent) then
    begin
      LCurrent := LGroup;
      var LBand := FBands.AddBand(LGroup);
      LBandIndex := LBand.Index;
      FAutoBands := True;

      // 같은 캡션이 여럿일 수 있어 앞에서부터 차례로 짝짓는다.
      for var K := LUsed to High(LKeptCaptions) do
      begin
        if SameText(LKeptCaptions[K], LGroup) then
        begin
          // 필드에 바로 넣는다 — 설정자는 배치를 다시 무효화한다(지금이 그 배치를 짜는 중이다).
          LBand.FCollapsed := LKeptCollapsed[K];
          LBand.FFixed := LKeptFixed[K];
          LBand.FVisible := LKeptVisible[K];
          LUsed := K + 1;

          Break;
        end;
      end;
    end;

    FColumnInfo[I].BandIndex := LBandIndex;
    FColumnInfo[I].LineIndex := 0;
  end;
end;

procedure TBandGrid.BandRemoving(ABandIndex: Integer);
begin
  for var I := 0 to High(FColumnInfo) do
  begin
    if FColumnInfo[I].BandIndex = ABandIndex then
    begin
      FColumnInfo[I].BandIndex := -1;
    end
    else
    if FColumnInfo[I].BandIndex > ABandIndex then
    begin
      Dec(FColumnInfo[I].BandIndex);
    end;
  end;
end;

function TBandGrid.BandLevel(ABandIndex: Integer): Integer;
begin
  Result := -1;
  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  Result := 0;

  var LIndex := FBands[ABandIndex].ParentIndex;
  var LGuard := 0;

  while (LIndex >= 0) and (LIndex < FBands.Count) do
  begin
    Inc(Result);
    LIndex := FBands[LIndex].ParentIndex;

    { 주의: 부모 사슬이 순환하면 여기서 멈춘다 — SetParentIndex 가 자기 자신은 막지만
      A→B→A 같은 순환은 막지 못한다. }
    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;
end;

function TBandGrid.BandDepth: Integer;
begin
  Result := 0;

  for var I := 0 to FBands.Count - 1 do
  begin
    if IsBandHidden(I) then
    begin
      Continue;
    end;

    var LLevel := BandLevel(I);
    if LLevel + 1 > Result then
    begin
      Result := LLevel + 1;
    end;
  end;
end;

function TBandGrid.BandFixKind(ABandIndex: Integer): TBandFixKind;
begin
  Result := bfkNone;

  var LIndex := ABandIndex;
  var LGuard := 0;

  while (LIndex >= 0) and (LIndex < FBands.Count) do
  begin
    { 계속 올라간다 — 더 바깥에서 지정한 고정이 이긴다. }
    if FBands[LIndex].Fixed <> bfkNone then
    begin
      Result := FBands[LIndex].Fixed;
    end;

    LIndex := FBands[LIndex].ParentIndex;

    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;
end;

function TBandGrid.ColumnFixKind(ACol: Integer): TBandFixKind;
begin
  var LBand := GetColumnBand(ACol);

  if LBand < 0 then
  begin
    Exit(bfkNone);
  end;

  Result := BandFixKind(LBand);
end;

function TBandGrid.HasBandFixing: Boolean;
begin
  for var I := 0 to FBands.Count - 1 do
  begin
    if FBands[I].Fixed <> bfkNone then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TBandGrid.GetLineWeight(ALine: Integer): Integer;
begin
  if (ALine < 0) or (ALine > High(FLineWeights)) or (FLineWeights[ALine] <= 0) then
  begin
    Exit(1);
  end;

  Result := FLineWeights[ALine];
end;

procedure TBandGrid.SetLineWeight(ALine, AValue: Integer);
begin
  if ALine < 0 then
  begin
    Exit;
  end;

  if ALine > High(FLineWeights) then
  begin
    SetLength(FLineWeights, ALine + 1);
  end;

  if FLineWeights[ALine] = AValue then
  begin
    Exit;
  end;

  FLineWeights[ALine] := AValue;
  BandsChanged;
end;

function TBandGrid.LineWeightSum(ACount: Integer): Integer;
begin
  Result := 0;

  for var I := 0 to ACount - 1 do
  begin
    Result := Result + GetLineWeight(I);
  end;
end;

procedure TBandGrid.LineBounds(ARowHeight, ALine, ASpan: Integer;
  out AOffset, AHeight: Integer);
begin
  var LLines := RowLineCount;

  if LLines <= 1 then
  begin
    inherited LineBounds(ARowHeight, ALine, ASpan, AOffset, AHeight);

    Exit;
  end;

  var LStart := EnsureRange(ALine, 0, LLines);
  var LEnd := EnsureRange(ALine + ASpan, LStart, LLines);
  { 주의: 분모만 1 로 클램프한다 — 앞쪽 누적합은 0 이 정상이다(첫 줄 오프셋). }
  var LTotal := System.Math.Max(1, LineWeightSum(LLines));

  { 경계마다 비례식을 다시 쓴다 — 줄 높이를 구해 곱하면 자투리가 남는다. }
  AOffset := MulDiv(ARowHeight, LineWeightSum(LStart), LTotal);
  AHeight := MulDiv(ARowHeight, LineWeightSum(LEnd), LTotal) - AOffset;

  if AHeight < 1 then
  begin
    AHeight := 1;
  end;
end;

function TBandGrid.BandColumnRange(ABandIndex: Integer; out AFirst, ALast: Integer): Boolean;
begin
  AFirst := -1;
  ALast := -1;

  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit(False);
  end;

  EnsureColumnInfo;

  for var I := 0 to Columns.Count - 1 do
  begin
    var LBand := GetColumnBand(I);

    if LBand < 0 then
    begin
      Continue;
    end;

    var LWalk := LBand;
    var LGuard := 0;
    var LBelongs := False;

    // 부모·소속 번호가 범위를 벗어난 밴드(잘못 준 ParentIndex, 낡은 배치 파일)는 사슬의 끝으로 본다.
    while (LWalk >= 0) and (LWalk < FBands.Count) do
    begin
      if LWalk = ABandIndex then
      begin
        LBelongs := True;

        Break;
      end;

      LWalk := FBands[LWalk].ParentIndex;

      Inc(LGuard);
      if LGuard > FBands.Count then
      begin
        Break;
      end;
    end;

    if not LBelongs then
    begin
      Continue;
    end;

    if AFirst < 0 then
    begin
      AFirst := I;
    end;

    ALast := I;
  end;

  Result := AFirst >= 0;
end;

function TBandGrid.BandAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;

  var LDepth := BandDepth;

  if LDepth = 0 then
  begin
    Exit;
  end;

  var LTop := GetExtraTopHeight;
  var LRowH := MulDiv(FBandRowHeight, CurrentPPI, 96);

  if (AY < LTop) or (AY >= LTop + LDepth * LRowH) then
  begin
    Exit;
  end;

  var LLevel := (AY - LTop) div LRowH;

  { 그 X 에 있는 컬럼을 찾아 해당 레벨의 밴드를 묻는다 — 그리기와 같은 규칙이다. }
  for var LSlot in CellSlots do
  begin
    var LX := SlotScreenX(LSlot);

    if (AX >= LX) and (AX < LX + LSlot.Width) then
    begin
      Exit(BandAtLevel(LSlot.Col, LLevel));
    end;
  end;
end;

function TBandGrid.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  var LBand := BandAtPos(AX, AY);
  if (LBand >= 0) and (LBand < FBands.Count) then
  begin
    Exit(FBands[LBand]);
  end;

  Result := inherited DesignItemAt(AX, AY);
end;

function TBandGrid.SaveLayout: string;
begin
  var LRoot := TJsonHelper.TryParseObj(inherited SaveLayout);
  if LRoot = nil then
  begin
    LRoot := TJsonObject.Create;
  end;

  try
    var LBands := LRoot.A['bands'];
    for var I := 0 to FBands.Count - 1 do
    begin
      var LItem := LBands.AddObject;
      LItem.B['collapsed'] := FBands[I].Collapsed;
      LItem.B['visible'] := FBands[I].Visible;
      LItem.I['fixed'] := Ord(FBands[I].Fixed);
    end;

    { 컬럼의 밴드 소속·줄 — 컬럼 순서가 배치에 함께 담기므로 인덱스로 짝이 맞는다. }
    var LMap := LRoot.A['bandmap'];
    EnsureColumnInfo;
    for var I := 0 to Columns.Count - 1 do
    begin
      var LItem := LMap.AddObject;
      LItem.I['band'] := FColumnInfo[I].BandIndex;
      LItem.I['line'] := FColumnInfo[I].LineIndex;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TBandGrid.LoadLayout(const AJson: string);
begin
  inherited LoadLayout(AJson);

  if AJson = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;

  try
    var LBands := LRoot.PathArr('bands');

    { 주의: 개수가 다르면 밴드 구성 자체가 달라진 것이다 — 인덱스로 맞추면 엉뚱한 밴드가
      접힌다. 통째로 건너뛴다. }
    if Assigned(LBands) and (LBands.Count = FBands.Count) then
    begin
      for var I := 0 to FBands.Count - 1 do
      begin
        if (LBands.Types[I] <> jdtObject) then
        begin
          Continue;
        end;

        var LItem := LBands.O[I];
        FBands[I].Collapsed := LItem.Bool('collapsed', FBands[I].Collapsed);
        FBands[I].Visible := LItem.Bool('visible', FBands[I].Visible);
        FBands[I].Fixed := TBandFixKind(LItem.Int('fixed', Ord(FBands[I].Fixed)));
      end;
    end;

    var LMap := LRoot.PathArr('bandmap');
    if Assigned(LMap) and (LMap.Count = Columns.Count) then
    begin
      EnsureColumnInfo;
      for var I := 0 to Columns.Count - 1 do
      begin
        if (LMap.Types[I] <> jdtObject) then
        begin
          Continue;
        end;

        var LItem := LMap.O[I];
        FColumnInfo[I].BandIndex := LItem.Int('band', FColumnInfo[I].BandIndex);
        FColumnInfo[I].LineIndex := LItem.Int('line', FColumnInfo[I].LineIndex);
      end;
    end;

    BandsChanged;
  finally
    LRoot.Free;
  end;
end;

function TBandGrid.IsColumnDisplayed(ACol: Integer): Boolean;
begin
  Result := inherited IsColumnDisplayed(ACol);
  if not Result then
  begin
    Exit;
  end;

  { BuildCellSlots 와 <b>같은 판정</b>이다 — 그리는 규칙과 복사·내보내기 규칙이 어긋나면
    화면과 결과가 달라진다. }
  var LBand := GetColumnBand(ACol);
  if (LBand >= 0) and (IsBandHidden(LBand) or IsColumnCollapsedAway(ACol)) then
  begin
    Result := False;
  end;
end;

procedure TBandGrid.ColumnNotify(AColumn: TGridColumn; AAction: TCollectionNotification);
begin
  inherited ColumnNotify(AColumn, AAction);

  if not Assigned(AColumn) then
  begin
    Exit;
  end;

  var LIndex := AColumn.Index;

  case AAction of
    cnAdded:
      begin
        { 끝에 붙는 경우가 대부분이지만 가운데 삽입도 있다 — 그 자리에 빈 칸을 끼운다. }
        if (LIndex >= 0) and (LIndex < Length(FColumnInfo)) then
        begin
          SetLength(FColumnInfo, Length(FColumnInfo) + 1);
          for var I := High(FColumnInfo) downto LIndex + 1 do
          begin
            FColumnInfo[I] := FColumnInfo[I - 1];
          end;

          FColumnInfo[LIndex].BandIndex := -1;
          FColumnInfo[LIndex].LineIndex := 0;
        end;

        EnsureColumnInfo;
      end;

    { 주의: Columns.Delete 는 통지를 둘 보낸다(cnDeleting 뒤에 cnExtracting). 둘 다에서 빼면 소속 배열이 두 칸
      빠져 뒤 컬럼들의 밴드가 한 칸씩 어긋난다 — 기반 그리드와 같이 cnExtracting 에서만 뺀다. }
    cnExtracting:
      begin
        if (LIndex >= 0) and (LIndex <= High(FColumnInfo)) then
        begin
          for var I := LIndex to High(FColumnInfo) - 1 do
          begin
            FColumnInfo[I] := FColumnInfo[I + 1];
          end;

          SetLength(FColumnInfo, Length(FColumnInfo) - 1);
        end;
      end;
  end;

  BandsChanged;
end;

procedure TBandGrid.MoveColumn(AFromIndex, AToIndex: Integer);
begin
  { 주의: 밴드 소속은 컬럼과 나란한 배열이라 같은 방식으로 섞어야 한다. 그러지 않으면
    컬럼을 옮길 때마다 소속이 엉뚱한 컬럼에 붙는다. }
  EnsureColumnInfo;

  if (AFromIndex >= 0) and (AFromIndex <= High(FColumnInfo)) and
     (AToIndex >= 0) and (AToIndex <= High(FColumnInfo)) and (AFromIndex <> AToIndex) then
  begin
    var LTemp := FColumnInfo[AFromIndex];

    if AFromIndex < AToIndex then
    begin
      for var J := AFromIndex to AToIndex - 1 do
      begin
        FColumnInfo[J] := FColumnInfo[J + 1];
      end;
    end
    else
    begin
      for var J := AFromIndex downto AToIndex + 1 do
      begin
        FColumnInfo[J] := FColumnInfo[J - 1];
      end;
    end;

    FColumnInfo[AToIndex] := LTemp;
  end;

  inherited MoveColumn(AFromIndex, AToIndex);
  BandsChanged;
end;

procedure TBandGrid.MoveBand(ASource, ATarget: Integer);
begin
  if (ASource = ATarget) or (ASource < 0) or (ATarget < 0) then
  begin
    Exit;
  end;

  if (ASource >= FBands.Count) or (ATarget >= FBands.Count) then
  begin
    Exit;
  end;

  { 형제끼리만 옮긴다 — 부모가 다르면 계층이 깨진다. }
  if FBands[ASource].ParentIndex <> FBands[ATarget].ParentIndex then
  begin
    Exit;
  end;

  var LSrcFirst: Integer;
  var LSrcLast: Integer;
  var LTgtFirst: Integer;
  var LTgtLast: Integer;

  if not BandColumnRange(ASource, LSrcFirst, LSrcLast) then
  begin
    Exit;
  end;

  if not BandColumnRange(ATarget, LTgtFirst, LTgtLast) then
  begin
    Exit;
  end;

  var LCount := LSrcLast - LSrcFirst + 1;

  BeginUpdate;
  try
    if LSrcFirst < LTgtFirst then
    begin
      { 오른쪽으로 — 앞 컬럼을 타깃 끝으로 계속 보내면 블록이 통째로 밀린다. }
      for var I := 0 to LCount - 1 do
      begin
        MoveColumn(LSrcFirst, LTgtLast);
      end;
    end
    else
    begin
      { 왼쪽으로 — 순서를 지키려면 앞에서부터 하나씩 제자리에 꽂는다. }
      for var I := 0 to LCount - 1 do
      begin
        MoveColumn(LSrcFirst + I, LTgtFirst + I);
      end;
    end;
  finally
    EndUpdate;
  end;

  BandsChanged;
end;

procedure TBandGrid.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if (FBandDrag >= 0) and (ssLeft in AShift) then
  begin
    var LNew := BandAtPos(AX, AY);

    { 형제가 아니면 놓을 자리로 삼지 않는다. }
    if (LNew >= 0) and (LNew < FBands.Count) and
       (FBands[LNew].ParentIndex <> FBands[FBandDrag].ParentIndex) then
    begin
      LNew := -1;
    end;

    if LNew <> FBandDropTarget then
    begin
      FBandDropTarget := LNew;
      Invalidate;
    end;

    Exit;
  end;

  { 평시 밴드 헤더 호버 — 밴드 머리는 눌러서 접고 끌어서 옮기는 과녁인데, 마우스를
    올려도 아무 반응이 없어 그 사실이 화면에 드러나지 않았다. }
  var LHotBand := BandAtPos(AX, AY);
  if LHotBand <> FBandHot then
  begin
    FBandHot := LHotBand;
    Invalidate;
  end;

  inherited MouseMove(AShift, AX, AY);
end;

procedure TBandGrid.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FBandHot >= 0 then
  begin
    FBandHot := -1;
    Invalidate;
  end;
end;

procedure TBandGrid.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FBandDrag >= 0 then
  begin
    var LSource := FBandDrag;
    var LTarget := FBandDropTarget;

    FBandDrag := -1;
    FBandDropTarget := -1;

    if (LTarget >= 0) and (LTarget <> LSource) then
    begin
      MoveBand(LSource, LTarget);
    end
    else
    begin
      Invalidate;
    end;

    Exit;
  end;

  inherited MouseUp(AButton, AShift, AX, AY);
end;

function TBandGrid.OuterCollapsedBand(ABandIndex: Integer): Integer;
begin
  Result := -1;

  var LIndex := ABandIndex;
  var LGuard := 0;

  while (LIndex >= 0) and (LIndex < FBands.Count) do
  begin
    if FBands[LIndex].Collapsed then
    begin
      { 계속 올라간다 — 더 바깥에 접힌 밴드가 있으면 그쪽이 기준이다. }
      Result := LIndex;
    end;

    LIndex := FBands[LIndex].ParentIndex;

    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;
end;

function TBandGrid.FirstBandColumn(ABandIndex: Integer): Integer;
begin
  Result := -1;

  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  EnsureColumnInfo;

  for var I := 0 to Columns.Count - 1 do
  begin
    if not Columns[I].Visible then
    begin
      Continue;
    end;

    var LBand := GetColumnBand(I);
    if LBand < 0 then
    begin
      Continue;
    end;

    if IsBandHidden(LBand) then
    begin
      Continue;
    end;

    { 이 컬럼의 밴드 사슬에 대상 밴드가 있으면 소속이다. }
    var LWalk := LBand;
    var LGuard := 0;

    // 부모·소속 번호가 범위를 벗어난 밴드(잘못 준 ParentIndex, 낡은 배치 파일)는 사슬의 끝으로 본다.
    while (LWalk >= 0) and (LWalk < FBands.Count) do
    begin
      if LWalk = ABandIndex then
      begin
        Exit(I);
      end;

      LWalk := FBands[LWalk].ParentIndex;

      Inc(LGuard);
      if LGuard > FBands.Count then
      begin
        Break;
      end;
    end;
  end;
end;

function TBandGrid.IsColumnCollapsedAway(ACol: Integer): Boolean;
begin
  var LBand := GetColumnBand(ACol);

  if LBand < 0 then
  begin
    Exit(False);
  end;

  var LOuter := OuterCollapsedBand(LBand);

  if LOuter < 0 then
  begin
    Exit(False);
  end;

  { 접힌 밴드의 첫 컬럼 하나만 남긴다. }
  Result := ACol <> FirstBandColumn(LOuter);
end;

function TBandGrid.BandCanCollapse(ABandIndex: Integer): Boolean;
begin
  Result := False;

  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  { 이미 접혀 있으면 펼 수 있어야 하므로 글리프를 계속 띄운다. }
  if FBands[ABandIndex].Collapsed then
  begin
    Exit(True);
  end;

  { 남길 한 칸 말고 감출 것이 있어야 접는 뜻이 있다. }
  var LFirst := FirstBandColumn(ABandIndex);

  if LFirst < 0 then
  begin
    Exit;
  end;

  for var I := LFirst + 1 to Columns.Count - 1 do
  begin
    if not Columns[I].Visible then
    begin
      Continue;
    end;

    var LBand := GetColumnBand(I);
    if (LBand < 0) or IsBandHidden(LBand) then
    begin
      Continue;
    end;

    var LWalk := LBand;
    var LGuard := 0;

    // 부모·소속 번호가 범위를 벗어난 밴드(잘못 준 ParentIndex, 낡은 배치 파일)는 사슬의 끝으로 본다.
    while (LWalk >= 0) and (LWalk < FBands.Count) do
    begin
      if LWalk = ABandIndex then
      begin
        Exit(True);
      end;

      LWalk := FBands[LWalk].ParentIndex;

      Inc(LGuard);
      if LGuard > FBands.Count then
      begin
        Break;
      end;
    end;
  end;
end;

function TBandGrid.BandAtLevel(ACol, ALevel: Integer): Integer;
begin
  Result := GetColumnBand(ACol);

  var LGuard := 0;

  while (Result >= 0) and (BandLevel(Result) > ALevel) do
  begin
    Result := FBands[Result].ParentIndex;

    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;

  if (Result >= 0) and (BandLevel(Result) <> ALevel) then
  begin
    Result := -1;
  end;
end;

function TBandGrid.BandGlyphRect(const ABandRect: TRect): TRect;
begin
  var LSize := MulDiv(BAND_GLYPH_SIZE_96, CurrentPPI, 96);
  var LPad := MulDiv(BAND_GLYPH_PAD_96, CurrentPPI, 96);

  Result := Rect(ABandRect.Left + LPad, ABandRect.Top + LPad,
    ABandRect.Left + LPad + LSize, ABandRect.Top + LPad + LSize);

  { 밴드가 좁으면 글리프가 캡션을 다 밀어낸다 — 들어갈 자리가 없으면 빈 사각형. }
  if (Result.Right > ABandRect.Right) or (Result.Bottom > ABandRect.Bottom) then
  begin
    Result := TRect.Empty;
  end;
end;

procedure TBandGrid.SetBandCollapsed(ABandIndex: Integer; ACollapsed: Boolean);
begin
  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  FBands[ABandIndex].Collapsed := ACollapsed;
end;

function TBandGrid.BandGlyphAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  var LDepth := BandDepth;

  { 주의: 머리글을 감추면 밴드 줄도 그려지지 않는다 — 판정을 남겨 두면 보이지 않는 글리프가 데이터 첫 줄에서
    눌린다. 표시줄(왼쪽)도 밴드 위에 덮여 그려지므로 그 아래로 굴러 들어간 글리프는 누를 수 없다. }
  if (LDepth = 0) or (not ShowHeader) or (AX < IndicatorOffset) then
  begin
    Exit;
  end;

  { 굴러가는 구간이 보이는 범위 — 고정 영역 아래로 들어간 부분은 가려져 있다. }
  var LScrollLeft := IndicatorOffset;
  var LScrollRight := ClientWidth;
  var LCurFixed := gfkNone;

  for var LSlot in CellSlots do
  begin
    case LSlot.Fixed of
      gfkLeft:
        LScrollLeft := Max(LScrollLeft, SlotScreenX(LSlot) + LSlot.Width);

      gfkRight:
        LScrollRight := Min(LScrollRight, SlotScreenX(LSlot));
    end;
  end;

  var LTop := GetExtraTopHeight;
  var LRowH := MulDiv(FBandRowHeight, CurrentPPI, 96);
  var LLevel := (AY - LTop) div LRowH;

  if (AY < LTop) or (LLevel < 0) or (LLevel >= LDepth) then
  begin
    Exit;
  end;

  var LRowTop := LTop + LLevel * LRowH;
  var LSlots := CellSlots;

  { 주의: 그리기와 같은 규칙으로 묶는다 — BandAtLevel 을 공유하고 구간 누적 방식도 같다.
    한쪽만 고치면 보이는 글리프가 안 눌린다. }
  var LCurBand := -2;
  var LStartX := 0;
  var LEndX := 0;

  for var S := 0 to High(LSlots) do
  begin
    var LBand := BandAtLevel(LSlots[S].Col, LLevel);
    var LX := SlotScreenX(LSlots[S]);

    if LCurBand = -2 then
    begin
      LCurBand := LBand;
      LStartX := LX;
      LCurFixed := LSlots[S].Fixed;
    end
    else
    if (LBand <> LCurBand) or (LX <> LEndX) then
    begin
      { 구간이 끊겼다(밴드가 바뀌었거나 고정 영역 경계) — 여기서 한 덩어리를 판정한다. }
      if (LCurBand >= 0) and BandCanCollapse(LCurBand) and
         ((LCurFixed <> gfkNone) or ((AX >= LScrollLeft) and (AX < LScrollRight))) then
      begin
        var LBotA := LRowTop + LRowH;
        if not BandHasChildren(LCurBand) then
        begin
          LBotA := LTop + LDepth * LRowH;
        end;

        var LGlyphA := BandGlyphRect(Rect(LStartX, LRowTop, LEndX, LBotA));
        if not LGlyphA.IsEmpty and PtInRect(LGlyphA, Point(AX, AY)) then
        begin
          Exit(LCurBand);
        end;
      end;

      LCurBand := LBand;
      LStartX := LX;
      LCurFixed := LSlots[S].Fixed;
    end;

    LEndX := LX + LSlots[S].Width;
  end;

  { 마지막 덩어리 }
  if (LCurBand >= 0) and BandCanCollapse(LCurBand) and
     ((LCurFixed <> gfkNone) or ((AX >= LScrollLeft) and (AX < LScrollRight))) then
  begin
    var LBot := LRowTop + LRowH;
    if not BandHasChildren(LCurBand) then
    begin
      LBot := LTop + LDepth * LRowH;
    end;

    var LGlyph := BandGlyphRect(Rect(LStartX, LRowTop, LEndX, LBot));
    if not LGlyph.IsEmpty and PtInRect(LGlyph, Point(AX, AY)) then
    begin
      Exit(LCurBand);
    end;
  end;
end;

procedure TBandGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    var LBand := BandGlyphAt(AX, AY);

    if LBand >= 0 then
    begin
      SetBandCollapsed(LBand, not FBands[LBand].Collapsed);

      Exit;
    end;

    { 글리프가 아닌 밴드 캡션 — 끌어서 형제 밴드와 순서를 바꾼다. }
    var LDragBand := BandAtPos(AX, AY);

    if LDragBand >= 0 then
    begin
      FBandDrag := LDragBand;
      FBandDropTarget := -1;

      Exit;
    end;
  end;

  inherited MouseDown(AButton, AShift, AX, AY);
end;

function TBandGrid.IsBandHidden(ABandIndex: Integer): Boolean;
begin
  Result := True;
  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  var LIndex := ABandIndex;
  var LGuard := 0;

  while (LIndex >= 0) and (LIndex < FBands.Count) do
  begin
    if not FBands[LIndex].Visible then
    begin
      Exit(True);
    end;

    LIndex := FBands[LIndex].ParentIndex;

    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;

  Result := False;
end;

function TBandGrid.BandHasChildren(ABandIndex: Integer): Boolean;
begin
  Result := False;
  if ABandIndex < 0 then
  begin
    Exit;
  end;

  for var I := 0 to FBands.Count - 1 do
  begin
    if (FBands[I].ParentIndex = ABandIndex) and not IsBandHidden(I) then
    begin
      Exit(True);
    end;
  end;
end;

function TBandGrid.RowLineCount: Integer;
begin
  Result := 1;

  for var I := 0 to FBands.Count - 1 do
  begin
    if IsBandHidden(I) then
    begin
      Continue;
    end;

    { 주의: 행 높이는 <b>모든 밴드의 최댓값</b>을 쓴다 — 밴드마다 높이가 다르면 같은 행이
      세로로 어긋난다. }
    if FBands[I].LineCount > Result then
    begin
      Result := FBands[I].LineCount;
    end;
  end;
end;

function TBandGrid.LineHeight: Integer;
begin
  // HeaderHeight 는 96DPI 논리값이다 — 한 줄 높이는 화면 px 로 쓴다.
  Result := MulDiv(HeaderHeight, CurrentPPI, 96);
end;

function TBandGrid.ColumnHeaderBottom(ACol, AColTop, AColBot: Integer): Integer;
begin
  { 다중 줄이면 자기가 차지하는 줄 수만큼만 쓴다 — 그러지 않으면 위 줄 헤더가 아래를 덮는다. }
  if RowLineCount > 1 then
  begin
    var LStart: Integer;
    var LSpan: Integer;
    ColumnLineMetrics(ACol, LStart, LSpan);

    Exit(Min(AColTop + LSpan * LineHeight, AColBot));
  end;

  Result := AColBot;
end;

procedure TBandGrid.ColumnLineMetrics(ACol: Integer; out AStart, ASpan: Integer);
begin
  var LTotal := RowLineCount;

  AStart := 0;
  ASpan := LTotal;

  var LBand := GetColumnBand(ACol);
  if LBand < 0 then
  begin
    { 밴드 없는 컬럼은 세로로 전부 차지한다. }
    Exit;
  end;

  var LBandLines := FBands[LBand].LineCount;
  if LBandLines < 1 then
  begin
    LBandLines := 1;
  end;

  if LBandLines > LTotal then
  begin
    LBandLines := LTotal;
  end;

  var LUnit := LTotal div LBandLines;
  if LUnit < 1 then
  begin
    LUnit := 1;
  end;

  var LLine := GetColumnLine(ACol);
  if (LLine < 0) or (LLine >= LBandLines) then
  begin
    LLine := 0;
  end;

  AStart := LLine * LUnit;

  { 마지막 줄이 나머지를 흡수한다 — 나누어떨어지지 않아도 바닥이 비지 않는다. }
  if LLine = LBandLines - 1 then
  begin
    ASpan := LTotal - AStart;
  end
  else
  begin
    ASpan := LUnit;
  end;
end;

procedure TBandGrid.BuildMultiLineSlots(var ASlots: TArray<TGridCellSlot>);
begin
  ASlots := nil;

  var LLines := RowLineCount;

  { 고정 종류마다 기준점이 다르므로 X 를 따로 누적한다(기반 구현과 같은 규약). }
  var LOriginX: array[TBandFixKind] of Integer;
  LOriginX[bfkNone] := 0;
  LOriginX[bfkLeft] := 0;
  LOriginX[bfkRight] := 0;

  var I := 0;

  while I < Columns.Count do
  begin
    if not Columns[I].Visible then
    begin
      Inc(I);

      Continue;
    end;

    var LBand := GetColumnBand(I);
    if (LBand >= 0) and (IsBandHidden(LBand) or IsColumnCollapsedAway(I)) then
    begin
      Inc(I);

      Continue;
    end;

    { 밴드 없는 컬럼은 한 칸을 세로로 다 쓴다 — 헤더가 밴드 영역까지 올라오는 것과 같은 취급. }
    if LBand < 0 then
    begin
      var LSolo := Default(TGridCellSlot);
      LSolo.Col := I;
      LSolo.Line := 0;
      LSolo.LineSpan := LLines;
      LSolo.X := LOriginX[bfkNone];
      LSolo.Width := MulDiv(Columns[I].Width, CurrentPPI, 96);
      LSolo.Fixed := gfkNone;

      ASlots := ASlots + [LSolo];
      LOriginX[bfkNone] := LOriginX[bfkNone] + LSolo.Width;
      Inc(I);

      Continue;
    end;

    var LFix := BandFixKind(LBand);

    { 같은 밴드에 속한 연속 컬럼을 모은다. }
    var LGroup: TArray<Integer>;
    var J := I;
    while J < Columns.Count do
    begin
      if not Columns[J].Visible then
      begin
        Inc(J);

        Continue;
      end;

      if GetColumnBand(J) <> LBand then
      begin
        Break;
      end;

      if IsColumnCollapsedAway(J) then
      begin
        Inc(J);

        Continue;
      end;

      LGroup := LGroup + [J];
      Inc(J);
    end;

    { 줄별 폭 합과 줄별 마지막 컬럼을 구한다. }
    var LLineW: TArray<Integer>;
    var LLineLast: TArray<Integer>;
    SetLength(LLineW, LLines);
    SetLength(LLineLast, LLines);

    for var K := 0 to High(LLineLast) do
    begin
      LLineLast[K] := -1;
    end;

    for var K := 0 to High(LGroup) do
    begin
      var LStart: Integer;
      var LSpan: Integer;
      ColumnLineMetrics(LGroup[K], LStart, LSpan);

      LLineW[LStart] := LLineW[LStart] + MulDiv(Columns[LGroup[K]].Width, CurrentPPI, 96);
      LLineLast[LStart] := LGroup[K];
    end;

    { 밴드 폭 = 가장 넓은 줄. }
    var LBandW := 0;
    for var K := 0 to High(LLineW) do
    begin
      if LLineW[K] > LBandW then
      begin
        LBandW := LLineW[K];
      end;
    end;

    { 줄마다 왼쪽부터 배치하고, 주의: 모자란 줄은 마지막 컬럼이 남는 폭을 먹는다 —
      빈칸을 남기면 밴드 오른쪽이 들쭉날쭉해진다. }
    var LLineX: TArray<Integer>;
    SetLength(LLineX, LLines);

    for var K := 0 to High(LGroup) do
    begin
      var LCol := LGroup[K];

      var LStart: Integer;
      var LSpan: Integer;
      ColumnLineMetrics(LCol, LStart, LSpan);

      var LW := MulDiv(Columns[LCol].Width, CurrentPPI, 96);
      if LCol = LLineLast[LStart] then
      begin
        LW := LBandW - LLineX[LStart];
      end;

      var LSlot := Default(TGridCellSlot);
      LSlot.Col := LCol;
      LSlot.Line := LStart;
      LSlot.LineSpan := LSpan;
      LSlot.X := LOriginX[LFix] + LLineX[LStart];
      LSlot.Width := LW;

      case LFix of
        bfkLeft:
          LSlot.Fixed := gfkLeft;

        bfkRight:
          LSlot.Fixed := gfkRight;
      else
        LSlot.Fixed := gfkNone;
      end;

      ASlots := ASlots + [LSlot];
      LLineX[LStart] := LLineX[LStart] + LW;
    end;

    LOriginX[LFix] := LOriginX[LFix] + LBandW;
    I := J;
  end;

  { 주의: 스크롤 영역 오프셋은 좌측 고정 폭을 포함해야 한다(기반 구현과 같은 규칙).
    빠뜨리면 좌측 고정이 있을 때 가운데 컬럼이 통째로 왼쪽으로 밀린다. }
  if LOriginX[bfkLeft] > 0 then
  begin
    for var S := 0 to High(ASlots) do
    begin
      if ASlots[S].Fixed = gfkNone then
      begin
        ASlots[S].X := ASlots[S].X + LOriginX[bfkLeft];
      end;
    end;
  end;
end;

procedure TBandGrid.BuildCellSlots(var ASlots: TArray<TGridCellSlot>);
begin
  AutoConvertHeaderGroups;
  EnsureColumnInfo;

  { 주의: 다중 줄은 배치가 통째로 다르다 — 컬럼 개수로 고정을 가르는 규칙은 줄이 섞이면
    의미를 잃으므로 쓰지 않는다. 대신 밴드 단위 고정(TGridBand.Fixed)을 쓴다. }
  if RowLineCount > 1 then
  begin
    BuildMultiLineSlots(ASlots);

    Exit;
  end;

  { 1단계는 배치를 바꾸지 않는다 — 컬럼은 여전히 한 줄로 나열되고 밴드는 헤더에만 나타난다.
    숨긴 밴드의 컬럼만 빼면 기반 구현과 같다. }
  inherited BuildCellSlots(ASlots);

  var LKept: TArray<TGridCellSlot>;
  for var S := 0 to High(ASlots) do
  begin
    var LBand := GetColumnBand(ASlots[S].Col);
    if (LBand >= 0) and (IsBandHidden(LBand) or IsColumnCollapsedAway(ASlots[S].Col)) then
    begin
      Continue;
    end;

    LKept := LKept + [ASlots[S]];
  end;

  { 주의: 밴드 고정은 그리드의 컬럼 개수 규칙을 덮어쓴다. 두 규칙이 한 컬럼에 겹치면
    밴드 쪽이 이긴다 — 밴드를 고정해 두고 컬럼이 늘 때마다 FixedCols 를 맞추는 일이
    없어야 한다. }
  var LBandFixed := HasBandFixing;

  if LBandFixed then
  begin
    for var S := 0 to High(LKept) do
    begin
      case ColumnFixKind(LKept[S].Col) of
        bfkLeft:
          LKept[S].Fixed := gfkLeft;

        bfkRight:
          LKept[S].Fixed := gfkRight;
      end;
    end;
  end;

  { 숨긴 컬럼이 있었으면 오프셋을 다시 매긴다 — 빼기만 하면 그 자리가 빈칸으로 남는다.
    밴드 고정으로 소속이 바뀌었을 때도 마찬가지다. }
  if LBandFixed or (Length(LKept) <> Length(ASlots)) then
  begin
    var LScrollX := 0;
    var LLeftX := 0;
    var LRightX := 0;

    for var S := 0 to High(LKept) do
    begin
      case LKept[S].Fixed of
        gfkLeft:
          begin
            LKept[S].X := LLeftX;
            LLeftX := LLeftX + LKept[S].Width;
          end;

        gfkRight:
          begin
            LKept[S].X := LRightX;
            LRightX := LRightX + LKept[S].Width;
          end;
      else
        begin
          LKept[S].X := LScrollX;
          LScrollX := LScrollX + LKept[S].Width;
        end;
      end;
    end;

    { 스크롤 영역은 좌측 고정 폭만큼 밀려 있다(기반 구현과 같은 규칙). }
    for var S := 0 to High(LKept) do
    begin
      if LKept[S].Fixed = gfkNone then
      begin
        LKept[S].X := LKept[S].X + LLeftX;
      end;
    end;
  end;

  ASlots := LKept;
end;

function TBandGrid.HeaderBandsHeight: Integer;
begin
  var LDepth := BandDepth;
  if LDepth = 0 then
  begin
    Exit(0);
  end;

  Result := LDepth * MulDiv(FBandRowHeight, CurrentPPI, 96);
end;

function TBandGrid.ColumnHeaderTop(ACol, ABandTop, AColTop: Integer): Integer;
begin
  { 주의: 밴드에 속하지 않은 컬럼은 밴드 영역까지 헤더를 끌어올린다. 그러지 않으면 그 컬럼 위에
    밴드 줄 수만큼 빈칸이 남아, 계층이 깊을수록 표가 비어 보인다. }
  if GetColumnBand(ACol) < 0 then
  begin
    Exit(ABandTop);
  end;

  { 다중 줄이면 자기 줄만큼 내려간다. }
  if RowLineCount > 1 then
  begin
    var LStart: Integer;
    var LSpan: Integer;
    ColumnLineMetrics(ACol, LStart, LSpan);

    Exit(AColTop + LStart * LineHeight);
  end;

  Result := AColTop;
end;

function TBandGrid.HeaderTotalHeight: Integer;
begin
  { 밴드 줄은 컬럼 헤더 <b>위에 더해진다</b> — 평면처럼 헤더 높이를 나눠 쓰지 않는다.
    계층이 깊어질수록 헤더가 그만큼 높아져야 밴드 캡션이 읽힌다.
    주의: 컬럼을 여러 줄로 쌓으면 컬럼 헤더 영역도 그만큼 늘어난다. }
  Result := inherited HeaderTotalHeight * RowLineCount + HeaderBandsHeight;
end;

procedure TBandGrid.PaintHeaderBandArea(ATop, ABottom: Integer;
  AKind: TGridFixedKind; ABaseX, AClipLeft, AClipRight: Integer);
var
  LDepth: Integer;
  LRowH: Integer;

  { 밴드 한 덩어리를 그린다. 주의: 자식이 없는 밴드는 밴드 영역 <b>끝까지</b> 늘린다 —
    그러지 않으면 얕은 밴드 아래에 남은 레벨만큼 빈칸이 생긴다(3단 계층에 1단 밴드를
    섞으면 바로 드러난다). }
  procedure PaintOneBand(ABand, AStartX, AEndX, ARowTop: Integer);
  begin
    if (ABand < 0) or (AEndX <= AClipLeft) or (AStartX >= AClipRight) then
    begin
      Exit;
    end;

    var LCellBot := ARowTop + LRowH;
    if not BandHasChildren(ABand) then
    begin
      LCellBot := ATop + LDepth * LRowH;
    end;

    var LBandRect := Rect(AStartX, ARowTop, AEndX, LCellBot);

    D2D.FillRect(LBandRect, Colors.HeaderBg);

    { 드래그 중 놓을 자리 — 끌고 있는 밴드는 흐리게, 놓을 자리는 강조한다.
      표시가 없으면 어디로 가는지 알 수 없어 끌 수가 없다. }
    if FBandDrag >= 0 then
    begin
      if ABand = FBandDropTarget then
      begin
        D2D.FillRect(LBandRect, Colors.Selection, 0.35);
      end
      else
      if ABand = FBandDrag then
      begin
        D2D.FillRect(LBandRect, Colors.Selection, 0.15);
      end;
    end
    else
    if ABand = FBandHot then
    begin
      { 끄는 중에는 위의 표시가 이미 자리를 말하고 있다 — 덧칠하면 놓을 자리와 헷갈린다. }
      D2D.FillRect(LBandRect, Colors.Selection, 0.12);
    end;

    var LTextLeft := AStartX + MulDiv(4, CurrentPPI, 96);

    { 접을 수 있는 밴드에만 토글을 띄운다 — 눌러도 아무 일이 없는 글리프는 거짓말이다. }
    if BandCanCollapse(ABand) then
    begin
      var LGlyph := BandGlyphRect(LBandRect);

      if not LGlyph.IsEmpty then
      begin
        TGlyphs.DrawExpand(D2D, LGlyph, not FBands[ABand].Collapsed, False, CurrentPPI,
          egkDefault, Colors.HeaderFont);
        LTextLeft := LGlyph.Right + MulDiv(2, CurrentPPI, 96);
      end;
    end;

    D2D.DrawTextRect(Rect(LTextLeft, ARowTop, AEndX - MulDiv(4, CurrentPPI, 96), LCellBot),
      FBands[ABand].Caption, taCenter, Colors.HeaderFont);
    D2D.DrawVLine(AEndX - 1, ARowTop, LCellBot, Colors.HeaderLine);
    D2D.DrawHLine(AStartX, AEndX, LCellBot - 1, Colors.HeaderLine);
  end;

begin
  LDepth := BandDepth;
  if LDepth = 0 then
  begin
    Exit;
  end;

  var LSlots := CellSlots;
  LRowH := MulDiv(FBandRowHeight, CurrentPPI, 96);

  { 레벨마다 한 줄씩 — 위가 최상위다. }
  for var LLevel := 0 to LDepth - 1 do
  begin
    var LRowTop := ATop + LLevel * LRowH;

    var LStartX := 0;
    var LEndX := 0;
    var LCurBand := -2;   // -2 = 아직 시작 안 함(-1 은 "밴드 없음"이라 쓸 수 없다)

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed <> AKind then
      begin
        Continue;
      end;

      var LBand := BandAtLevel(LSlots[S].Col, LLevel);
      var LX := ABaseX + LSlots[S].X;

      if LCurBand = -2 then
      begin
        LCurBand := LBand;
        LStartX := LX;
      end
      else
      if LBand <> LCurBand then
      begin
        PaintOneBand(LCurBand, LStartX, LEndX, LRowTop);

        LCurBand := LBand;
        LStartX := LX;
      end;

      LEndX := LX + LSlots[S].Width;
    end;

    { 마지막 묶음 }
    PaintOneBand(LCurBand, LStartX, LEndX, LRowTop);
  end;
end;

procedure TBandGrid.SetBandRowHeight(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FBandRowHeight = AValue then
  begin
    Exit;
  end;

  FBandRowHeight := AValue;
  BandsChanged;
end;

procedure TBandGrid.SetBands(AValue: TGridBands);
begin
  FBands.Assign(AValue);
end;

{$ENDREGION}

procedure TBandGrid.ListCommands(AList: TControlCommands);

  procedure Add(const AId: string; ACommand: TBandGridCommand);
  begin
    var Action := TBandGridAction.Create(nil);
    Action.Command := ACommand;
    AList.Add(AId, Action, [cpMenu]).HidesWhenOff := True;
  end;

begin
  inherited;
  AList.Line;
  Add('CollapseBand', bnCollapse);
  Add('ExpandBand', bnExpand);
  Add('CollapseAllBands', bnCollapseAll);
  Add('ExpandAllBands', bnExpandAll);
end;

end.
