/// <summary>
///   A row and column screen made in code: <see cref="TLayoutForm"/>. The layout is decided by code (<c>Put</c>) or
///   CSS grid properties. Prototype.
/// </summary>
/// <remarks>
///   <para>Recommended way: <c>BuildLayout</c> creates the controls and gives only <c>Name</c> and <c>Parent</c>, and
///   the layout is drawn in the form's sheet (<c>RegisterFormStyle</c>) as
///   <c>:root { grid-template-areas: "NameLabel NameEdit" ". OkButton"; }</c>.
///   Area names are the component <c>Name</c>. Usage: Layout forms in <c>help/platform-reference.md</c>.</para>
///   <para>CSS (form and app sheets, a control's <c>Style</c>): <c>grid-template-columns</c> and
///   <c>grid-template-rows</c> (<c>auto</c>, <c>1fr</c>, <c>120px</c>), <c>gap</c>, <c>padding</c> on the form.
///   <c>grid-column</c>, <c>grid-row</c> (from 1, <c>2 / span 3</c>), <c>justify-self</c>, <c>align-self</c> on
///   children. What CSS says takes precedence over code values.</para>
///   <para>Children with no cell and children with <c>Align</c> behave as usual. The grid is placed in the area
///   <c>Align</c> leaves. Several controls in one cell stand horizontally in the order placed.</para>
/// </remarks>
unit Vcl.LayoutForm;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.Styles,
  Vcl.Forms;
{$ENDREGION}

type
  { a child the grid places: the cell said in code (column -1: none), the size it has of its own, and what the grid
    last gave it (another size means it was resized by itself) }
  TLayoutSlot = record
    Column, Row, ColumnSpan, RowSpan, Order: Integer;
    Want, Given: TPointF;
  end;

  /// <summary>A form placing children in rows and columns. Creates controls in <see cref="BuildLayout"/> without a <c>.form</c>.</summary>
  TLayoutForm = class(TCustomForm)
  private
    FColumns: string;
    FGap: Integer;
    FGeneration: Integer;
    FPlacing: Boolean;
    FRows: string;
    FSlots: TDictionary<TControl, TLayoutSlot>;
    FOrder: Integer;

    function  SlotOf(AControl: TControl): TLayoutSlot;
    procedure PlaceGrid;
    procedure SetColumns(const AValue: string);
    procedure SetGap(AValue: Integer);
    procedure SetRows(const AValue: string);
  protected
    /// <summary>Where controls are created and placed with <see cref="Put"/>. The constructor calls it.</summary>
    procedure BuildLayout; virtual;
    function  UsesNativeFrame: Boolean; override;
    procedure InitializeNewForm; override;
    procedure CheckAreas;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    procedure ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function  SettleLayout: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Places a control in a cell of this form (from 0).</summary>
    procedure Put(AControl: Vcl.Base.Controls.TControl; AColumn, ARow: Integer; AColumnSpan: Integer = 1;
      ARowSpan: Integer = 1);
    /// <summary>Column list (<c>"auto 1fr 120px"</c>, as in CSS). The sheet's <c>grid-template-columns</c> takes precedence.</summary>
    property Columns: string read FColumns write SetColumns;
    property Rows: string read FRows write SetRows;
    property Gap: Integer read FGap write SetGap;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Buttons,
  Vcl.CheckControls;
{$ENDREGION}

type
  { as TFieldPanel: a control this high or lower is a line of input }
  TPlaced = record
    Control: TControl;
    Column, Row, ColumnSpan, RowSpan, Order: Integer;
    Want: TPointF;
    Margins: TRectF;
    Horz, Vert: TGridAlign;
    { said nothing about the height: a line stands on the row's baseline }
    OnBaseline: Boolean;
    Baseline, Before, Together: Single;
    Alone: Boolean;
  end;

  TSpot = record
    Start, Size: Single;
  end;

const
  LINE_HEIGHT = 40;

function TracksOf(const AValue: string): TGridTracks;
begin
  if AValue = '' then
    Exit(nil);
  if not ParseGridTracks(AValue, Result) then
    raise EArgumentException.CreateFmt('"%s" 는 격자 띠 목록이 아닙니다(auto, 1fr, 120px)', [AValue]);
end;

{ the fixed and auto ones have their size; what is left goes to the fractions. A track of no size takes no gap }
function Arrange(const ATracks: TGridTracks; const ASizes: array of Single; AStart, ALength, AGap: Single): TArray<TSpot>;
begin
  SetLength(Result, Length(ATracks));
  var Taken: Single := 0;
  var Weight: Single := 0;
  var Shown := 0;
  for var I := 0 to High(ATracks) do
  begin
    Result[I].Size := 0;
    if ATracks[I].Kind = gtFraction then
      Weight := Weight + ATracks[I].Value
    else
      Result[I].Size := ASizes[I];
    Taken := Taken + Result[I].Size;
    if (Result[I].Size > 0) or (ATracks[I].Kind = gtFraction) then
      Inc(Shown);
  end;
  if Shown > 1 then
    Taken := Taken + AGap * (Shown - 1);

  var Rest: Single := Max(0, ALength - Taken);
  var Place := AStart;
  for var I := 0 to High(ATracks) do
  begin
    if ATracks[I].Kind = gtFraction then
    begin
      var Share: Single := Round(Rest * ATracks[I].Value / Weight);
      Weight := Weight - ATracks[I].Value;
      Rest := Rest - Share;
      Result[I].Size := Share;
    end;
    Result[I].Start := Place;
    if (Result[I].Size > 0) or (ATracks[I].Kind = gtFraction) then
      Place := Place + Result[I].Size + AGap;
  end;
end;

{$REGION 'TLayoutForm'}

constructor TLayoutForm.Create(AOwner: TComponent);
begin
  { no form file: the screen is built in code }
  inherited CreateNew(AOwner);

  FGap := 8;
  Padding.SetBounds(12, 12, 12, 12);
  FSlots := TDictionary<TControl, TLayoutSlot>.Create;
  { a sheet that changes moves things }
  FollowLayout(True);
  BuildLayout;
  CheckAreas;
  LayoutChildren;
end;

{ a name of the areas that no child has is a slip of the pen: told at once, with the names there are }
procedure TLayoutForm.CheckAreas;
begin
  var Areas: TGridAreas;
  ParseGridAreas(ComputedStyle.GridTemplateAreas, Areas);
  for var Area in Areas do
  begin
    var Names := '';
    var Found := False;
    for var I := 0 to ChildCount - 1 do
    begin
      Found := Found or SameText(Children[I].Name, Area.Name);
      if Children[I].Name <> '' then
        Names := Names + ' ' + Children[I].Name;
    end;
    if not Found then
      raise EArgumentException.CreateFmt('%s: grid-template-areas 의 "%s" 이름을 가진 자식 컨트롤이 없습니다. 있는 이름:%s',
        [ClassName, Area.Name, Names]);
  end;
end;

destructor TLayoutForm.Destroy;
begin
  FollowLayout(False);
  FreeAndNil(FSlots);

  inherited;
end;

procedure TLayoutForm.BuildLayout;
begin
end;

function TLayoutForm.UsesNativeFrame: Boolean;
begin
  Result := True;
end;

procedure TLayoutForm.InitializeNewForm;
begin
  inherited;

  Position := poScreenCenter;
end;

function TLayoutForm.SlotOf(AControl: TControl): TLayoutSlot;
begin
  if FSlots.TryGetValue(AControl, Result) then
  begin
    { resized since the grid gave it its size: that is its own now }
    if (AControl.Width <> Result.Given.X) or (AControl.Height <> Result.Given.Y) then
    begin
      if AControl.Width <> Result.Given.X then
        Result.Want.X := AControl.Width;
      if AControl.Height <> Result.Given.Y then
        Result.Want.Y := AControl.Height;
      Result.Given := PointF(AControl.Width, AControl.Height);
      FSlots.AddOrSetValue(AControl, Result);
    end;
    Exit;
  end;

  Result := Default(TLayoutSlot);
  Result.Column := -1;
  Result.Row := -1;
  Result.ColumnSpan := 1;
  Result.RowSpan := 1;
  Inc(FOrder);
  Result.Order := FOrder;
  Result.Want := PointF(AControl.Width, AControl.Height);
  Result.Given := Result.Want;
  FSlots.Add(AControl, Result);
  AControl.FreeNotification(Self);
end;

procedure TLayoutForm.Put(AControl: Vcl.Base.Controls.TControl; AColumn, ARow: Integer; AColumnSpan, ARowSpan: Integer);
begin
  AControl.Parent := Self;
  var Slot := SlotOf(AControl);
  if (AColumn < 0) or (ARow < 0) or (AColumnSpan < 1) or (ARowSpan < 1) then
    raise EArgumentOutOfRangeException.CreateFmt('Put(%s, %d, %d, %d, %d): 열·행은 0 부터, 차지하는 수는 1 부터입니다',
      [AControl.Name, AColumn, ARow, AColumnSpan, ARowSpan]);
  Slot.Column := AColumn;
  Slot.Row := ARow;
  Slot.ColumnSpan := AColumnSpan;
  Slot.RowSpan := ARowSpan;
  { in the order of the Puts }
  Inc(FOrder);
  Slot.Order := FOrder;
  FSlots.AddOrSetValue(AControl, Slot);
  LayoutChildren;
end;

procedure TLayoutForm.SetColumns(const AValue: string);
begin
  TracksOf(AValue);
  FColumns := AValue;
  LayoutChildren;
end;

procedure TLayoutForm.SetRows(const AValue: string);
begin
  TracksOf(AValue);
  FRows := AValue;
  LayoutChildren;
end;

procedure TLayoutForm.SetGap(AValue: Integer);
begin
  FGap := Max(0, AValue);
  LayoutChildren;
end;

procedure TLayoutForm.AlignControls(AControl: TControl; var ARect: TRect);
begin
  inherited;

  PlaceGrid;
end;

procedure TLayoutForm.ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  { a label that sized itself to a new caption }
  if not FPlacing and Assigned(FSlots) and FSlots.ContainsKey(TControl(AChild)) then
    LayoutChildren;
end;

procedure TLayoutForm.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and Assigned(FSlots) and (AComponent is TControl) then
    FSlots.Remove(TControl(AComponent));
end;

function TLayoutForm.SettleLayout: Boolean;
begin
  Result := inherited;

  if FGeneration <> StyleGeneration then
  begin
    FGeneration := StyleGeneration;
    LayoutChildren;
    Result := True;
  end;
end;

{ columns first (the auto ones as wide as the widest cell of one column), then rows, then the controls into their cells.
  A control of one line keeps its height and the texts of a row stand on one baseline; a higher one fills its cell. }
procedure TLayoutForm.PlaceGrid;
begin
  if FPlacing or not Assigned(FSlots) or (csDestroying in ComponentState) then
    Exit;

  var Style := ComputedStyle;
  var Columns := TracksOf(if Style.GridTemplateColumns <> '' then Style.GridTemplateColumns else FColumns);
  var Rows := TracksOf(if Style.GridTemplateRows <> '' then Style.GridTemplateRows else FRows);
  var Space: Single := if Style.Gap >= 0 then Style.Gap else FGap;

  { what the aligned children left }
  var Area := AlignRect;
  if Style.Padding > 0 then
    Area := TRectF.Create(Style.Padding, Style.Padding, ClientWidth - Style.Padding, ClientHeight - Style.Padding);
  for var I := 0 to ChildCount - 1 do
  begin
    var Child := Children[I];
    if not Child.Visible then
      Continue;
    case Child.Align of
      alTop: Area.Top := Max(Area.Top, Child.Top + Child.Height);
      alBottom: Area.Bottom := Min(Area.Bottom, Child.Top);
      alLeft: Area.Left := Max(Area.Left, Child.Left + Child.Width);
      alRight: Area.Right := Min(Area.Right, Child.Left);
    else
    end;
  end;

  var Areas: TGridAreas;
  ParseGridAreas(Style.GridTemplateAreas, Areas);

  FPlacing := True;
  try
    var Items: TArray<TPlaced> := nil;
    for var I := 0 to ChildCount - 1 do
    begin
      var Child := Children[I];
      if not Child.Visible or (Child.Align <> alNone) then
        Continue;

      var Said := Child.ComputedStyle;
      var Slot := SlotOf(Child);
      var Named := High(Areas);
      while (Named >= 0) and not SameText(Areas[Named].Name, Child.Name) do
        Dec(Named);
      if (Named < 0) and (Slot.Column < 0) and (Said.GridColumn = 0) and (Said.GridRow = 0) then
        Continue;

      var Item := Default(TPlaced);
      Item.Control := Child;
      Item.Column := Max(0, Slot.Column);
      Item.Row := Max(0, Slot.Row);
      Item.ColumnSpan := Slot.ColumnSpan;
      Item.RowSpan := Slot.RowSpan;
      Item.Order := Slot.Order;
      { the picture of the areas goes before Put, grid-column / grid-row before the picture }
      if Named >= 0 then
      begin
        Item.Column := Areas[Named].Column;
        Item.Row := Areas[Named].Row;
        Item.ColumnSpan := Areas[Named].ColumnSpan;
        Item.RowSpan := Areas[Named].RowSpan;
      end;
      if Said.GridColumn > 0 then
      begin
        Item.Column := Said.GridColumn - 1;
        Item.ColumnSpan := Said.GridColumnSpan;
      end;
      if Said.GridRow > 0 then
      begin
        Item.Row := Said.GridRow - 1;
        Item.RowSpan := Said.GridRowSpan;
      end;

      Item.Want := Slot.Want;
      { a caption longer than the width it has needs more }
      if Child is TCustomButton then
        Item.Want.X := Max(Item.Want.X, TCustomButton(Child).PreferredWidth)
      else if Child is TCustomCheckBox then
        Item.Want.X := Max(Item.Want.X, TCustomCheckBox(Child).PreferredWidth)
      else if Child is TRadioButton then
        Item.Want.X := Max(Item.Want.X, TRadioButton(Child).PreferredWidth);
      if (Child is TSurfaceControl) and TSurfaceControl(Child).AlignWithMargins then
        Item.Margins := TRectF.Create(TSurfaceControl(Child).Margins.Left, TSurfaceControl(Child).Margins.Top,
          TSurfaceControl(Child).Margins.Right, TSurfaceControl(Child).Margins.Bottom);
      Item.Horz := if Said.JustifySelf = gaUnset then gaStretch else Said.JustifySelf;
      Item.OnBaseline := (Said.AlignSelf = gaUnset) and (Item.Want.Y <= LINE_HEIGHT);
      Item.Vert := if Said.AlignSelf <> gaUnset then Said.AlignSelf
        else if Item.OnBaseline then gaStart else gaStretch;
      Item.Alone := True;
      Item.Baseline := -1;

      { a cell beyond the lists: tracks of their content; no list of columns at all: one }
      if Length(Columns) = 0 then
      begin
        var Whole := Default(TGridTrack);
        Whole.Kind := gtFraction;
        Whole.Value := 1;
        Columns := [Whole];
      end;
      var Fit := Default(TGridTrack);
      Fit.Kind := gtAuto;
      while Item.Column + Item.ColumnSpan > Length(Columns) do
        Columns := Columns + [Fit];
      while Item.Row + Item.RowSpan > Length(Rows) do
        Rows := Rows + [Fit];

      { by the order they were put in }
      var At := Length(Items);
      while (At > 0) and (Items[At - 1].Order > Item.Order) do
        Dec(At);
      Insert([Item], Items, At);
    end;

    { those of one cell stand side by side }
    for var I := 0 to High(Items) do
      for var J := 0 to High(Items) do
        if (Items[J].Column = Items[I].Column) and (Items[J].Row = Items[I].Row) then
        begin
          var Wide := Items[J].Want.X + Items[J].Margins.Left + Items[J].Margins.Right;
          if J < I then
            Items[I].Before := Items[I].Before + Wide + Space;
          if J <> I then
            Items[I].Alone := False;
          Items[I].Together := Items[I].Together + Wide + (if Items[I].Together > 0 then Space else 0);
        end;

    var Sizes: TArray<Single>;
    SetLength(Sizes, Length(Columns));
    for var C := 0 to High(Columns) do
      if Columns[C].Kind = gtFixed then
        Sizes[C] := Columns[C].Value
      else
        for var Item in Items do
          if (Item.Column = C) and (Item.ColumnSpan = 1) then
            Sizes[C] := Max(Sizes[C], Item.Together);
    var Across := Arrange(Columns, Sizes, Area.Left, Area.Width, Space);

    var Baselines: TArray<Single>;
    SetLength(Baselines, Length(Rows));
    for var I := 0 to High(Items) do
      if Items[I].OnBaseline then
      begin
        { the baseline is of the height it will have }
        var Control := Items[I].Control;
        Control.SetBounds(Control.Left, Control.Top, Control.Width, Items[I].Want.Y);
        if Control.TextBaseline >= 0 then
        begin
          Items[I].Baseline := Floor(Control.TextBaseline + 0.5);
          if Items[I].RowSpan = 1 then
            Baselines[Items[I].Row] := Max(Baselines[Items[I].Row], Items[I].Baseline);
        end;
      end;

    Sizes := nil;
    SetLength(Sizes, Length(Rows));
    for var N := 0 to High(Rows) do
      if Rows[N].Kind = gtFixed then
        Sizes[N] := Rows[N].Value
      else
        for var Item in Items do
          if (Item.Row = N) and (Item.RowSpan = 1) then
          begin
            var Lower: Single := 0;
            if Item.Baseline >= 0 then
              Lower := Baselines[N] - Item.Baseline;
            Sizes[N] := Max(Sizes[N], Lower + Item.Want.Y + Item.Margins.Top + Item.Margins.Bottom);
          end;
    var Down := Arrange(Rows, Sizes, Area.Top, Area.Height, Space);

    for var Item in Items do
    begin
      var Margin := Item.Margins;
      var CellLeft := Across[Item.Column].Start;
      var Last := Item.Column + Item.ColumnSpan - 1;
      var CellWidth := Across[Last].Start + Across[Last].Size - CellLeft;
      var CellTop := Down[Item.Row].Start;
      Last := Item.Row + Item.RowSpan - 1;
      var CellHeight := Down[Last].Start + Down[Last].Size - CellTop;

      var Width: Single := Item.Want.X;
      var Left: Single := CellLeft + Margin.Left;
      if Item.Alone then
        case Item.Horz of
          gaStretch: Width := CellWidth - Margin.Left - Margin.Right;
          gaCenter: Left := CellLeft + (CellWidth - Width) / 2;
          gaEnd: Left := CellLeft + CellWidth - Margin.Right - Width;
        else
        end
      else
      begin
        Left := Left + Item.Before;
        if Item.Horz = gaEnd then
          Left := Left + CellWidth - Item.Together
        else if Item.Horz = gaCenter then
          Left := Left + (CellWidth - Item.Together) / 2;
      end;

      var Height: Single := Item.Want.Y;
      var Top: Single := CellTop + Margin.Top;
      case Item.Vert of
        gaStretch: Height := CellHeight - Margin.Top - Margin.Bottom;
        gaCenter: Top := CellTop + (CellHeight - Height) / 2;
        gaEnd: Top := CellTop + CellHeight - Margin.Bottom - Height;
      else
        if (Item.Baseline >= 0) and (Item.RowSpan = 1) then
          Top := Top + Baselines[Item.Row] - Item.Baseline;
      end;

      Item.Control.SetBounds(Round(Left), Round(Top), Max(0, Round(Width)), Max(0, Round(Height)));
      var Slot := FSlots[Item.Control];
      { what it took: a control may keep its own height }
      Slot.Given := PointF(Item.Control.Width, Item.Control.Height);
      FSlots[Item.Control] := Slot;
    end;
  finally
    FPlacing := False;
  end;
end;

{$ENDREGION}

end.
