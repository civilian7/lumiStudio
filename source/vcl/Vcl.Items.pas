/// <summary>
///   공통 아이템 컬렉션. 리스트박스, 콤보박스, 라디오그룹 등에서 공유합니다.
/// </summary>
unit Vcl.Items;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  Vcl.Controls,
  Vcl.Color;   { TControlOwnedCollection — 항목이 드나들면 소유 컨트롤에 구조 변경을 알린다 }
{$ENDREGION}

type
  /// <summary>
  ///   범용 아이템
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

    /// <summary>필드에 쓰고 견주는 값: 준 <c>Value</c>, 주지 않았으면 <c>Caption</c>.</summary>
    function  StoredValue: string;

    /// <summary>쓰는 쪽이 자유롭게 쓰는 값. 객체를 담기도 한다.</summary>
    /// <remarks>
    ///   주의: <b>일부러 published 가 아니다</b> — 여기에 객체 포인터를 담는 쓰임이 있는데,
    ///   스트리밍되면 다음 실행에서 <b>죽은 포인터가 복원된다</b>. 디자이너에서 정할
    ///   값이 아니다.
    /// </remarks>
    property Tag: NativeInt read FTag write FTag;
  published
    { 주의: 여기 프로퍼티는 <b>published</b> 여야 한다. TCollectionItem 은 published 만
      스트리밍하므로 public 이면 <b>.dfm 에 아무것도 저장되지 않는다</b> — 디자이너에서
      항목을 채워도 폼을 다시 열면 사라진다. 컴파일러도 게이트도 잡지 못한다. }
    /// <summary>컨트롤에 표시할 항목의 텍스트.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   아이템 색상. clNone이면 미사용.
    /// </summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>컨트롤에서 항목을 선택하거나 조작할 수 있는지 나타낸다. 기본값은 True.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>유효한 이미지 리스트 인덱스가 없을 때 SVG 아이콘 레지스트리에서 찾을 이름.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>연결된 이미지 리스트의 아이콘 인덱스. -1(기본)이면 IconName 을 쓴다.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>DB 바인딩 등에서 사용할 저장값. 주지 않으면 <c>Caption</c> 이 저장값이다(<see cref="StoredValue"/>).</summary>
    property Value: string read FValue write SetValue;
    /// <summary>
    ///   <see cref="Value"/> 를 준 항목인가. <c>Value</c> 에 무엇이든 넣으면 켜진다 — 빈 글도 준 것이다.
    /// </summary>
    /// <remarks>
    ///   저장값이 <b>빈 글</b>인 항목("전체", "없음")과 저장값을 주지 않은 항목을 가른다. 끄면 <c>Value</c> 도 비운다.
    ///   폼에는 <c>Value</c> 가 비었을 때만 저장한다 — 비지 않은 값은 그것으로 안다.
    /// </remarks>
    property HasValue: Boolean read FHasValue write SetHasValue stored IsEmptyValueGiven default False;
  end;

  TItemsChangeEvent = procedure(Sender: TObject; AItem: TCollectionItem) of object;

  /// <summary>
  ///   범용 아이템 컬렉션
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
    /// <summary>다른 컬렉션을 복사한다. <c>TStrings</c> 를 주면 한 줄이 항목 하나가 된다(객체는 <c>Tag</c> 로).</summary>
    procedure Assign(ASource: TPersistent); override;
    /// <summary>표시 텍스트와 선택적 아이콘 이름을 지정해 컬렉션 끝에 항목을 추가하고 반환한다.</summary>
    function Add(const ACaption: string; const AIconName: string = ''): TItem;
    /// <summary>표시 텍스트가 대소문자 구분 없이 일치하는 첫 항목의 인덱스를 반환한다. 없으면 -1.</summary>
    function IndexOf(const ACaption: string): Integer;
    /// <summary>저장값(<c>TItem.StoredValue</c>)으로 아이템을 찾습니다. 똑같은 것이 먼저이고, 없으면 끝의 빈칸, 그다음 대소문자만 다른 것입니다. 없으면 -1.</summary>
    function IndexOfValue(const AValue: string): Integer;
    /// <summary>필드가 NULL 일 때 고른 것으로 보일 항목 — 저장값을 <b>빈 글로 준</b> 항목("없음")이다. 없으면 -1.</summary>
    /// <remarks>저장값을 주지 않은 항목(<c>HasValue = False</c>)은 캡션이 비어 있어도 해당하지 않는다.</remarks>
    function IndexOfNullValue: Integer;

    /// <summary>항목을 <c>Caption</c> 가나다순(대소문자 무시)으로 다시 늘어놓는다.</summary>
    /// <remarks>
    ///   주의: <c>TStringList.Sorted</c> 와 달리 <b>항목에 딸린 것이 함께 움직인다</b> —
    ///   체크 상태·활성 여부가 인덱스가 아니라 항목에 붙어 있기 때문이다. 평행 배열로
    ///   상태를 들고 있던 시절에는 정렬이 그 배열과 어긋나 <b>엉뚱한 항목이 켜져 있었다</b>.
    /// </remarks>
    procedure SortByCaption;

    /// <summary>0부터 시작하는 인덱스로 컬렉션의 항목을 가져온다.</summary>
    property Items[AIndex: Integer]: TItem read GetItem; default;

    /// <summary>
    ///   컨트롤이 고른 항목의 번호. 항목을 넣고 지우고 옮기고 정렬해도 <b>그 항목</b>을 가리키고, 그 항목을 지우면 -1 이다.
    /// </summary>
    /// <remarks>
    ///   라디오 그룹·체크 그룹이 <c>ItemIndex</c> 를 여기에 둔다. 항목이 아직 없을 때 준 번호는 항목이 오면 그 자리의
    ///   항목을 가리킨다.
    /// </remarks>
    property FollowedIndex: Integer read GetFollowedIndex write SetFollowedIndex;

    /// <summary>컬렉션이 갱신될 때 호출된다. 전체 갱신이면 <c>AItem</c> 은 nil.</summary>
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
