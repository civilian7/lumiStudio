unit Vcl.TablerIcons.Tree;

{ The places of the Tabler browser: all, the favorites, then the groups with their categories under them. Each row has
  an icon and, at the right, the number of icons in a chip. A group opens and closes at the mark before it. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils, System.Classes, System.Types, System.UITypes, System.Math, System.Generics.Collections,
  Vcl.Graphics, Vcl.Controls, Vcl.RangeControls, Vcl.Direct2D, Vcl.Svg,
  Vcl.TablerIcons;
{$ENDREGION}

type
  { a row: all, the favorites, a group, or a category of it }
  TTablerPlace = class
    Group: string;
    Category: string;
    Favorites: Boolean;
    Caption: string;
    Count: Integer;
    Depth: Integer;
    Icon: TTablerIcon;
    Drawing: TSvgIcon;
    destructor Destroy; override;
  end;

  TTablerTree = class(TCustomControl)
  private
    FPlaces: TObjectList<TTablerPlace>;
    FShown: TList<TTablerPlace>;
    FClosed: TStringList;
    FCurrent: TTablerPlace;
    FScroll: TScrollBar;
    FTop: Integer;
    FHover: Integer;
    FOnChange: TNotifyEvent;
    function RowHeight: Integer;
    function Scaled(AValue: Integer): Integer;
    function IndexAt(AY: Integer): Integer;
    procedure Arrange;
    procedure UpdateScroll;
    procedure ScrollTo(ATop: Integer);
    procedure ScrollChange(Sender: TObject);
  protected
    { in Direct2D: the chips' round ends are smooth }
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Fill(ACatalog: TTablerCatalog; const AAll, AFavoritesCaption: string);
    { the numbers of the chips: what of AFound each row holds, and how many favorites there are }
    procedure Count(const AFound: TArray<TTablerIcon>; AFavorites: Integer);
    { chooses that category, its group opened and the row in sight }
    procedure Choose(const AGroup, ACategory: string);
    property Current: TTablerPlace read FCurrent;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Themes;
{$ENDREGION}

destructor TTablerPlace.Destroy;
begin
  Drawing.Free;
  inherited;
end;

constructor TTablerTree.Create(AOwner: TComponent);
begin
  inherited;
  TabStop := True;
  FPlaces := TObjectList<TTablerPlace>.Create;
  FShown := TList<TTablerPlace>.Create;
  FClosed := TStringList.Create;
  FHover := -1;
  DoubleBuffered := True;
  FScroll := TScrollBar.Create(Self);
  FScroll.Parent := Self;
  FScroll.Kind := sbVertical;
  FScroll.Visible := False;
end;

destructor TTablerTree.Destroy;
begin
  FClosed.Free;
  FShown.Free;
  FPlaces.Free;
  inherited;
end;

function TTablerTree.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

function TTablerTree.RowHeight: Integer;
begin
  Result := Scaled(28);
end;

procedure TTablerTree.Fill(ACatalog: TTablerCatalog; const AAll, AFavoritesCaption: string);

  function Add(const ACaption, AIcon: string; ADepth, ACount: Integer): TTablerPlace;
  begin
    Result := TTablerPlace.Create;
    Result.Caption := ACaption;
    Result.Depth := ADepth;
    Result.Count := ACount;
    Result.Icon := ACatalog.IconByName(AIcon);
    FPlaces.Add(Result);
  end;

begin
  FPlaces.Clear;
  FCurrent := Add(AAll, 'layout-grid', 0, 0);
  Add(AFavoritesCaption, 'star', 0, 0).Favorites := True;
  var Group: TTablerPlace := nil;
  for var Category in ACatalog.Categories do
  begin
    if (Group = nil) or (Group.Group <> Category.Group) then
    begin
      Group := Add(Category.Group, 'folder', 0, 0);
      Group.Group := Category.Group;
    end;
    var Place := Add(Category.Title, Category.Icon, 1, 0);
    Place.Group := Category.Group;
    Place.Category := Category.Title;
  end;
  Arrange;
end;

procedure TTablerTree.Count(const AFound: TArray<TTablerIcon>; AFavorites: Integer);
begin
  var Held := TDictionary<string, Integer>.Create;
  try
    var Number: Integer;
    for var Icon in AFound do
    begin
      if not Held.TryGetValue(Icon.Group, Number) then
        Number := 0;
      Held.AddOrSetValue(Icon.Group, Number + 1);
      var Key := Icon.Group + #9 + Icon.CategoryTitle;
      if not Held.TryGetValue(Key, Number) then
        Number := 0;
      Held.AddOrSetValue(Key, Number + 1);
    end;
    for var Place in FPlaces do
      if Place.Favorites then
        Place.Count := AFavorites
      else if Place.Group = '' then
        Place.Count := Length(AFound)
      else
      begin
        var Key := if Place.Category = '' then Place.Group else Place.Group + #9 + Place.Category;
        if not Held.TryGetValue(Key, Number) then
          Number := 0;
        Place.Count := Number;
      end;
  finally
    Held.Free;
  end;
  Invalidate;
end;

procedure TTablerTree.Choose(const AGroup, ACategory: string);
begin
  for var Place in FPlaces do
    if (Place.Group = AGroup) and (Place.Category = ACategory) then
    begin
      var At := FClosed.IndexOf(AGroup);
      if At >= 0 then
      begin
        FClosed.Delete(At);
        Arrange;
      end;
      FCurrent := Place;
      var Top := FShown.IndexOf(Place) * RowHeight;
      if (Top < FTop) or (Top + RowHeight > FTop + ClientHeight) then
        ScrollTo(Top - ClientHeight div 2);
      Invalidate;
      if Assigned(FOnChange) then
        FOnChange(Self);
      Exit;
    end;
end;

procedure TTablerTree.Arrange;
begin
  FShown.Clear;
  for var Place in FPlaces do
    if (Place.Depth = 0) or (FClosed.IndexOf(Place.Group) < 0) then
      FShown.Add(Place);
  FHover := -1;
  UpdateScroll;
  Invalidate;
end;

procedure TTablerTree.UpdateScroll;
begin
  if FScroll = nil then
    Exit;
  var Height := FShown.Count * RowHeight;
  var Width := Scaled(12);
  FScroll.OnChange := nil;
  FScroll.SetBounds(ClientWidth - Width, 0, Width, ClientHeight);
  FScroll.Visible := Height > ClientHeight;
  FTop := EnsureRange(FTop, 0, Max(0, Height - ClientHeight));
  FScroll.Position := 0;
  FScroll.Max := Max(0, Height - 1);
  FScroll.PageSize := Min(ClientHeight, Max(1, Height));
  FScroll.SmallChange := RowHeight;
  FScroll.LargeChange := Max(RowHeight, ClientHeight - RowHeight);
  FScroll.Position := FTop;
  FScroll.OnChange := ScrollChange;
end;

procedure TTablerTree.ScrollTo(ATop: Integer);
begin
  ATop := EnsureRange(ATop, 0, Max(0, FShown.Count * RowHeight - ClientHeight));
  if ATop = FTop then
    Exit;
  FTop := ATop;
  FScroll.Position := FTop;
  Invalidate;
end;

procedure TTablerTree.ScrollChange(Sender: TObject);
begin
  ScrollTo(FScroll.Position);
end;

procedure TTablerTree.Resize;
begin
  inherited;
  UpdateScroll;
  Invalidate;
end;

function TTablerTree.IndexAt(AY: Integer): Integer;
begin
  Result := (AY + FTop) div RowHeight;
  if (Result < 0) or (Result >= FShown.Count) then
    Result := -1;
end;

procedure TTablerTree.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('bg'));
  var Height := RowHeight;
  var Right := ClientWidth - (if FScroll.Visible then FScroll.Width else 0);
  var Side := Scaled(16);
  for var I := FTop div Height to FShown.Count - 1 do
  begin
    var Y := I * Height - FTop;
    if Y >= ClientHeight then
      Break;
    var Place := FShown[I];
    var Selected := Place = FCurrent;
    if Selected or (I = FHover) then
      ACanvas.FillRoundRect(Rect(Scaled(4), Y + 1, Right - Scaled(4), Y + Height - 1), Scaled(4),
        Theme(if Selected then 'accent' else 'button.hover'));
    var Ink := Theme(if Selected then 'text.inverse' else 'text');
    var IsGroup := (Place.Group <> '') and (Place.Category = '');
    ACanvas.SetFont(Font.Name, Font.Size, False, False);
    var X := Scaled(8) + Place.Depth * Scaled(16);
    if IsGroup then
      ACanvas.DrawTextRect(Rect(X, Y, X + Scaled(14), Y + Height),
        if FClosed.IndexOf(Place.Group) < 0 then '▾' else '▸', taLeftJustify, Ink, 1.0, 0);
    Inc(X, Scaled(14));
    if Place.Icon <> nil then
    begin
      if Place.Drawing = nil then
        Place.Drawing := TSvgIcon.CreateFromSvg(Place.Icon.Svg);
      Place.Drawing.Draw(ACanvas, X, Y + (Height - Side) div 2, Side, Ink);
    end;
    Inc(X, Side + Scaled(8));
    { the chip first: the caption takes what is left }
    var Number := FormatFloat('#,##0', Place.Count);
    ACanvas.Font.Size := Max(7, Font.Size - 1);
    var ChipWidth := Max(Scaled(26), ACanvas.TextWidth(Number) + Scaled(14));
    var ChipHeight := Scaled(18);
    var Chip := Rect(Right - Scaled(10) - ChipWidth, Y + (Height - ChipHeight) div 2,
      Right - Scaled(10), Y + (Height - ChipHeight) div 2 + ChipHeight);
    ACanvas.FillRoundRect(Chip, ChipHeight div 2, Theme(if Selected then 'bg' else 'bg.secondary'));
    if not Selected then
      ACanvas.DrawRoundRectOutline(Chip, ChipHeight div 2, Theme('border'));
    ACanvas.DrawTextRect(Chip, Number, taCenter, Theme('text.secondary'), 1.0, 0);
    ACanvas.SetFont(Font.Name, Font.Size, IsGroup, False);
    ACanvas.DrawTextRect(Rect(X, Y, Chip.Left - Scaled(4), Y + Height), Place.Caption, taLeftJustify, Ink, 1.0, 0);
  end;
end;

procedure TTablerTree.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  { the caret leaves the box that was being typed in }
  if CanFocus then
    SetFocus;
  var Index := IndexAt(Y);
  if (Index < 0) or (Button <> mbLeft) then
    Exit;
  var Place := FShown[Index];
  var IsGroup := (Place.Group <> '') and (Place.Category = '');
  { the mark before a group, or a double click on it }
  if IsGroup and ((X < Scaled(24)) or (ssDouble in Shift)) then
  begin
    var At := FClosed.IndexOf(Place.Group);
    if At < 0 then
      FClosed.Add(Place.Group)
    else
      FClosed.Delete(At);
    Arrange;
    Exit;
  end;
  if Place = FCurrent then
    Exit;
  FCurrent := Place;
  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTablerTree.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  var Index := IndexAt(Y);
  if Index = FHover then
    Exit;
  FHover := Index;
  Invalidate;
end;

function TTablerTree.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  ScrollTo(FTop - WheelDelta * RowHeight div WHEEL_DELTA);
  Result := True;
end;

end.
