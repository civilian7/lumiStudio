/// <summary>
///   Common item collection. Shared by list boxes, combo boxes, radio groups and so on.
/// </summary>
unit Vcl.Items;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  Vcl.Controls,
  Vcl.Color;   { TControlOwnedCollection: notifies the owning control of structure changes when items come and go }
{$ENDREGION}

type
  /// <summary>
  ///   General-purpose item
  /// </summary>
  TItem = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FEnabled: Boolean;
    FHasValue: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FTag: NativeInt;
    FValue: string;

    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetEnabled(AValue: Boolean);
    function  IsEmptyValueGiven: Boolean;
    procedure SetHasValue(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetValue(const AValue: string);
  protected
    procedure SetCollection(AValue: TCollection); override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;

    /// <summary>The value written to and compared with the field: the given <c>Value</c>, or <c>Caption</c> if none was given.</summary>
    function  StoredValue: string;

    /// <summary>A value the user side uses freely. May also hold an object.</summary>
    /// <remarks>
    ///   Warning: deliberately not published — some uses put an object pointer here, and if streamed, a
    ///   dead pointer is restored on the next run. It is not a value to set in the designer.
    /// </remarks>
    property Tag: NativeInt read FTag write FTag;
  published
    { Warning: the properties here must be published. TCollectionItem streams only published ones, so with public
      nothing is stored in the .dfm — items filled in the designer vanish when the form is reopened. Neither the
      compiler nor the gate catches it. }
    /// <summary>Text of the item shown in the control.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Item color. Unused if clNone.
    /// </summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Whether the item can be selected or operated in the control. Default True.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>Name to look up in the SVG icon registry when there is no valid image list index.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Icon index in the connected image list. -1 (default) uses IconName.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>Stored value used by DB binding and so on. If not given, <c>Caption</c> is the stored value (<see cref="StoredValue"/>).</summary>
    property Value: string read FValue write SetValue;
    /// <summary>
    ///   Whether <see cref="Value"/> was given. Assigning anything to <c>Value</c> turns it on — an empty string counts.
    /// </summary>
    /// <remarks>
    ///   Separates items whose stored value is an empty string ("전체", "없음") from items given no stored value.
    ///   Turning it off also empties <c>Value</c>.
    ///   Saved in the form only when <c>Value</c> is empty — a non-empty value tells it by itself.
    /// </remarks>
    property HasValue: Boolean read FHasValue write SetHasValue stored IsEmptyValueGiven default False;
  end;

  TItemsChangeEvent = procedure(Sender: TObject; AItem: TCollectionItem) of object;

  /// <summary>
  ///   General-purpose item collection
  /// </summary>
  TItems = class(TControlOwnedCollection)
  private
    { the item followed (compared by its address only) and where it was last; nil: a number alone, for items yet to come }
    FFollowed: TItem;
    FFollowedNumber: Integer;
    FOnChange: TItemsChangeEvent;

    function  GetFollowedIndex: Integer;
    procedure SetFollowedIndex(AValue: Integer);
    procedure ItemLeaves(AItem: TItem);
    function GetItem(AIndex: Integer): TItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent; AItemClass: TCollectionItemClass);
    /// <summary>Copies another collection. Given a <c>TStrings</c>, each line becomes one item (objects into <c>Tag</c>).</summary>
    procedure Assign(ASource: TPersistent); override;
    /// <summary>Adds an item with the given display text and optional icon name at the end of the collection and returns it.</summary>
    function Add(const ACaption: string; const AIconName: string = ''): TItem;
    /// <summary>Returns the index of the first item whose display text matches case-insensitively. -1 if none.</summary>
    function IndexOf(const ACaption: string): Integer;
    /// <summary>Finds an item by stored value (<c>TItem.StoredValue</c>). An identical one comes first, then one differing in trailing blanks, then one differing only in case. -1 if none.</summary>
    function IndexOfValue(const AValue: string): Integer;
    /// <summary>The item to show as selected when the field is NULL: the item given an empty string as stored value ("없음"). -1 if none.</summary>
    /// <remarks>Items not given a stored value (<c>HasValue = False</c>) do not qualify even if the caption is empty.</remarks>
    function IndexOfNullValue: Integer;

    /// <summary>Re-orders items alphabetically by <c>Caption</c> (case-insensitive).</summary>
    /// <remarks>
    ///   Warning: unlike <c>TStringList.Sorted</c>, what belongs to the items moves with them —
    ///   check state and enabled state are attached to the item, not the index. In the days of keeping state in
    ///   parallel arrays, sorting fell out of step with the arrays and the wrong items were checked.
    /// </remarks>
    procedure SortByCaption;

    /// <summary>Gets an item of the collection by 0-based index.</summary>
    property Items[AIndex: Integer]: TItem read GetItem; default;

    /// <summary>
    ///   Number of the item the control selected. It keeps pointing to that item through inserting, deleting,
    ///   moving and sorting, and is -1 if that item is deleted.
    /// </summary>
    /// <remarks>
    ///   Radio groups and check groups keep <c>ItemIndex</c> here. A number given while there is no item yet points to
    ///   the item at that place once items arrive.
    /// </remarks>
    property FollowedIndex: Integer read GetFollowedIndex write SetFollowedIndex;

    /// <summary>Called when the collection is updated. <c>AItem</c> is nil for a whole update.</summary>
    property OnChange: TItemsChangeEvent read FOnChange write FOnChange;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.ItemSearch;
{$ENDREGION}

{$REGION 'TItem'}
constructor TItem.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FEnabled := True;
  FImageIndex := -1;
end;

procedure TItem.Assign(ASource: TPersistent);
begin
  if ASource is TItem then
  begin
    FCaption := TItem(ASource).FCaption;
    FColor := TItem(ASource).FColor;
    FEnabled := TItem(ASource).FEnabled;
    FIconName := TItem(ASource).FIconName;
    FImageIndex := TItem(ASource).FImageIndex;
    FTag := TItem(ASource).FTag;
    FValue := TItem(ASource).FValue;
    FHasValue := TItem(ASource).FHasValue;

    // 필드를 바로 옮기므로 세터의 통지가 없다 — 알리지 않으면 컨트롤이 옛 캡션을 그대로 그린다.
    Changed(False);
  end
  else
    inherited;
end;

{ freed, cleared or moved to another collection: all of them come through here }
procedure TItem.SetCollection(AValue: TCollection);
begin
  if Collection is TItems then
    TItems(Collection).ItemLeaves(Self);
  inherited;
end;

procedure TItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TItem.SetValue(const AValue: string);
begin
  if (FValue <> AValue) or not FHasValue then
  begin
    FValue := AValue;
    FHasValue := True;
    Changed(False);
  end;
end;

function TItem.StoredValue: string;
begin
  Result := if FHasValue then FValue else FCaption;
end;

function TItem.IsEmptyValueGiven: Boolean;
begin
  Result := FHasValue and (FValue = '');
end;

procedure TItem.SetHasValue(AValue: Boolean);
begin
  if FHasValue = AValue then
    Exit;

  FHasValue := AValue;
  if not AValue then
    FValue := '';
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TItems'}

constructor TItems.Create(AOwner: TPersistent; AItemClass: TCollectionItemClass);
begin
  inherited Create(AOwner, AItemClass);

  FFollowedNumber := -1;
end;

function TItems.GetFollowedIndex: Integer;
begin
  if (FFollowed <> nil) and
     ((FFollowedNumber >= Count) or (Pointer(GetItem(FFollowedNumber)) <> Pointer(FFollowed))) then
    FFollowedNumber := FFollowed.Index;
  Result := FFollowedNumber;
end;

procedure TItems.SetFollowedIndex(AValue: Integer);
begin
  FFollowedNumber := AValue;
  FFollowed := if (AValue >= 0) and (AValue < Count) then GetItem(AValue) else nil;
end;

procedure TItems.ItemLeaves(AItem: TItem);
begin
  if FFollowed = AItem then
    SetFollowedIndex(-1);
end;

procedure TItems.Assign(ASource: TPersistent);
begin
  if not (ASource is TStrings) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  { 델파이에서 라디오 그룹·탭의 목록은 TStrings 다 — 옮겨 온 Items.Assign(목록) 이 그대로 된다. }
  var LLines := TStrings(ASource);
  BeginUpdate;
  try
    Clear;
    for var I := 0 to LLines.Count - 1 do
    begin
      Add(LLines[I]).Tag := NativeInt(LLines.Objects[I]);
    end;
  finally
    EndUpdate;
  end;
end;

function TItems.Add(const ACaption: string; const AIconName: string): TItem;
begin
  { inherited Add 가 Update(OnChange) 를 캡션 설정 전에 트리거하면 소비측(예: 라디오
    그룹)이 빈 캡션으로 버튼을 만든다. BeginUpdate/EndUpdate 로 알림을 캡션·아이콘
    설정 이후로 지연해 아이템을 원자적으로 추가한다. }
  BeginUpdate;
  try
    Result := TItem(inherited Add);
    Result.FCaption := ACaption;
    Result.FIconName := AIconName;
  finally
    EndUpdate;
  end;
end;

function TItems.GetItem(AIndex: Integer): TItem;
begin
  Result := TItem(inherited Items[AIndex]);
end;

function TItems.IndexOf(const ACaption: string): Integer;
begin
  for var I := 0 to Count - 1 do
  begin
    if SameText(Items[I].Caption, ACaption) then
      Exit(I);
  end;

  Result := -1;
end;

function TItems.IndexOfValue(const AValue: string): Integer;
begin
  Result := FindItemValue(Count, AValue,
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      AItemValue := Items[AIndex].StoredValue;
      Result := True;
    end);
end;

function TItems.IndexOfNullValue: Integer;
begin
  Result := FindItemValue(Count, '',
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      AItemValue := Items[AIndex].Value;
      Result := Items[AIndex].HasValue;
    end);
end;

procedure TItems.SortByCaption;
begin
  { 주의: 이미 정렬돼 있으면 아무것도 하지 않는다 — EndUpdate 는 옮긴 것이 없어도 변경을 알리고, 정렬한 체크 그룹은
    그 알림에서 다시 정렬을 불러 끝없이 되돌아 스택이 넘쳤다. }
  var LSorted := True;
  for var I := 1 to Count - 1 do
  begin
    if CompareText(GetItem(I - 1).Caption, GetItem(I).Caption) > 0 then
    begin
      LSorted := False;
      Break;
    end;
  end;

  if LSorted then
  begin
    Exit;
  end;

  BeginUpdate;
  try
    { 항목 수가 많지 않은 컬렉션이라 삽입 정렬로 충분하다.
      TCollectionItem.Index 에 대입하면 컬렉션 안에서 자리를 옮긴다. }
    for var I := 1 to Count - 1 do
    begin
      var LJ := I;
      while (LJ > 0) and (CompareText(GetItem(LJ - 1).Caption, GetItem(LJ).Caption) > 0) do
      begin
        GetItem(LJ).Index := LJ - 1;
        Dec(LJ);
      end;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TItems.Update(AItem: TCollectionItem);
begin
  inherited;

  { a number given before there were items: now its item, or none }
  if (FFollowed = nil) and (FFollowedNumber >= 0) then
    SetFollowedIndex(if FFollowedNumber < Count then FFollowedNumber else -1);

  if Assigned(FOnChange) then
    FOnChange(Self, AItem);
end;

{$ENDREGION}

end.
