/// <summary>
///   체크 박스 그룹 컨트롤. 하나의 그룹 상자 안에서 <b>여러 개</b>를 켤 수 있습니다.
///   자식 컨트롤 없이 D2D 로 직접 렌더링합니다.
/// </summary>
/// <remarks>
///   주의: 캡션 띠·항목 배치·히트테스트·호버·키보드 탐색·UIA 노출은
///   <see cref="TCustomItemGroup"/> 이 갖는다. 여기 남은 것은 <b>체크다움</b>뿐이다 —
///   네모난 글리프, 여러 개가 동시에 켜짐, 화살표는 옮기기만 하고 Space 가 켜고 끈다.
///   같은 베이스를 <c>TRadioGroup</c> 이 쓰므로 두 컨트롤의 제목·여백·정렬 규칙이
///   어긋나지 않는다.
///
///   주의: <c>ItemIndex</c> 는 여기서 "선택"이 아니라 <b>포커스 항목</b>이다(윈도우의
///   체크 목록과 같다). 켜짐 여부는 <see cref="Checked"/> 로 읽고 쓴다.
/// </remarks>
unit Vcl.CheckGroup;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  Vcl.WinControls,
  Vcl.ItemGroup,
  Vcl.Items,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>체크 항목의 세 가지 상태.</summary>
  /// <remarks>주의: VCL <c>TCheckBoxState</c> 를 쓰지 않는다 — 그 타입은 <c>Vcl.StdCtrls</c> 에
  ///   있어서, 쓰려면 표준 컨트롤 유닛 전체를 SC 코어의 의존으로 끌어들이게 된다.
  ///   값 순서는 같으므로 필요하면 <c>Ord</c> 로 오갈 수 있다.</remarks>
  TCheckState = (
    scsUnchecked,
    scsChecked,
    scsGrayed
  );

  /// <summary>항목 하나의 체크 상태가 바뀔 때 발생하는 이벤트.</summary>
  /// <param name="ASender">이벤트를 낸 체크 그룹.</param>
  /// <param name="AIndex">상태가 바뀐 항목의 인덱스.</param>
  TCheckGroupItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>체크 그룹의 항목 하나. 켜짐 상태를 <b>스스로</b> 들고 있다.</summary>
  /// <remarks>
  ///   주의: 상태를 컨트롤이 평행 배열로 들고 인덱스로 짝지으면 <b>목록이 흔들릴 때 엉뚱한
  ///   항목이 켜진다</b>. 상태가 항목에 붙어 있으므로 정렬·삽입에도 함께 움직인다.
  /// </remarks>
  TCheckItem = class(TItem)
  private
    FState: TCheckState;
    procedure SetState(AValue: TCheckState);
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>이 항목의 3상태 체크 값. 기본은 꺼짐.</summary>
    property State: TCheckState read FState write SetState default scsUnchecked;
  end;

  /// <summary>
  ///   테마 지원 체크 박스 그룹. 여러 항목을 동시에 켤 수 있습니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TCheckGroup = class(TCustomItemGroup)
  private
    FAllowGrayed: Boolean;
    FSorted: Boolean;

    FOnItemCheck: TCheckGroupItemEvent;

    function  GetChecked(AIndex: Integer): Boolean;
    procedure SetChecked(AIndex: Integer; AValue: Boolean);
    function  GetItem(AIndex: Integer): TCheckItem;
    function  GetState(AIndex: Integer): TCheckState;
    procedure SetState(AIndex: Integer; AValue: TCheckState);
    procedure SetSorted(AValue: Boolean);
    function  GetCheckedCount: Integer;
  protected
    function  GetItemClass: TCollectionItemClass; override;
    /// <summary>네모난 체크 글리프. 공용 렌더러(TGlyphs)에 위임한다.</summary>
    procedure DrawItemGlyph(const AGlyphRect: TRect; AIndex: Integer); override;
    function  IsItemOn(AIndex: Integer): Boolean; override;
    /// <summary>누르면 켜고 끈다(토글).</summary>
    procedure ActivateItem(AIndex: Integer); override;
    function  ItemUIARole: TUIARole; override;
    function  ItemUIAPatterns: TUIAPatterns; override;
    /// <summary>정렬이 켜져 있으면 목록이 바뀔 때마다 다시 늘어놓는다.</summary>
    procedure ItemsCountChanged; override;

    function  UIAValue: string; override;
    function  UIAPatterns: TUIAPatterns; override;
    procedure UIAElementToggle(const AId: Integer); override;
  public
    /// <summary>모든 항목을 켠다.</summary>
    procedure CheckAll;
    /// <summary>모든 항목을 끈다.</summary>
    procedure UncheckAll;
    /// <summary>켜진 항목의 표시 문자열 배열.</summary>
    function  CheckedItems: TArray<string>;

    /// <summary>항목의 체크 상태. 범위를 벗어난 인덱스는 False 이고 대입은 무시됩니다.</summary>
    /// <remarks>주의: 중간 상태(<c>scsGrayed</c>)인 항목은 <b>False</b> 로 읽힙니다 — 3상태를
    ///   구분해야 하면 <see cref="State"/> 를 쓰십시오.</remarks>
    property Checked[AIndex: Integer]: Boolean read GetChecked write SetChecked;
    /// <summary>항목의 3상태 체크 값(꺼짐·켜짐·중간). 범위를 벗어나면 <c>scsUnchecked</c>.</summary>
    /// <remarks>중간 상태는 <see cref="AllowGrayed"/> 와 무관하게 <b>코드로는</b> 지정할 수
    ///   있습니다 — 그 프로퍼티는 사용자가 눌러서 중간 상태를 만들 수 있는지만 정합니다.</remarks>
    property State[AIndex: Integer]: TCheckState read GetState write SetState;
    /// <summary>켜져 있는 항목 수.</summary>
    /// <remarks>중간 상태는 세지 않습니다.</remarks>
    property CheckedCount: Integer read GetCheckedCount;
    /// <summary>항목 하나. 캡션·아이콘·활성·체크 상태를 함께 다룹니다.</summary>
    /// <param name="AIndex">항목 인덱스. 범위를 벗어나면 <c>nil</c>.</param>
    property Item[AIndex: Integer]: TCheckItem read GetItem;
  published
    /// <summary>사용자가 항목을 눌렀을 때 중간 상태를 거치는지. 기본 False.</summary>
    /// <remarks>True 면 누를 때마다 꺼짐 → 중간 → 켜짐 → 꺼짐 으로 돕니다(
    ///   <c>TCheckBox.AllowGrayed</c> 와 같은 순서).</remarks>
    property AllowGrayed: Boolean read FAllowGrayed write FAllowGrayed default False;
    /// <summary>항목을 가나다순으로 정렬해 보여 줍니다. 기본 False.</summary>
    /// <remarks>
    ///   체크 상태·활성 여부는 항목에 붙어 있으므로 <b>함께 따라 움직입니다</b>.
    ///   항목을 채운 뒤에 켜도 됩니다.
    ///   주의: <b>인덱스로 항목을 기억해 둔 코드</b>는 정렬 뒤에 어긋납니다.
    /// </remarks>
    property Sorted: Boolean read FSorted write SetSorted default False;
    /// <summary>항목 하나의 체크 상태가 바뀔 때 발생합니다.</summary>
    /// <remarks>
    ///   주의: <c>OnClick</c> 도 함께 발생한다 — 어느 항목인지가 필요 없는 소비자(저장 버튼
    ///   활성화 등)는 그쪽만 보면 된다.
    /// </remarks>
    property OnItemCheck: TCheckGroupItemEvent read FOnItemCheck write FOnItemCheck;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Glyphs;
{$ENDREGION}

{$REGION 'TCheckItem'}

procedure TCheckItem.Assign(ASource: TPersistent);
begin
  inherited;

  if ASource is TCheckItem then
  begin
    FState := TCheckItem(ASource).FState;
    Changed(False);
  end;
end;

procedure TCheckItem.SetState(AValue: TCheckState);
begin
  if FState = AValue then
  begin
    Exit;
  end;

  FState := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TCheckGroup'}

function TCheckGroup.GetItemClass: TCollectionItemClass;
begin
  Result := TCheckItem;
end;

function TCheckGroup.GetItem(AIndex: Integer): TCheckItem;
begin
  Result := nil;
  if (AIndex < 0) or (AIndex >= ItemList.Count) then
  begin
    Exit;
  end;

  Result := TCheckItem(ItemList[AIndex]);
end;

procedure TCheckGroup.ItemsCountChanged;
begin
  inherited;

  { 주의: 정렬은 항목이 더해질 때마다 다시 해야 한다 — TStringList.Sorted 처럼
    컬렉션이 스스로 자리를 지켜 주지 않는다. }
  if FSorted then
  begin
    ItemList.SortByCaption;
  end;
end;

function TCheckGroup.GetChecked(AIndex: Integer): Boolean;
begin
  Result := GetState(AIndex) = scsChecked;
end;

procedure TCheckGroup.SetChecked(AIndex: Integer; AValue: Boolean);
begin
  if AValue then
  begin
    SetState(AIndex, scsChecked);
  end
  else
  begin
    SetState(AIndex, scsUnchecked);
  end;
end;

function TCheckGroup.GetState(AIndex: Integer): TCheckState;
begin
  Result := scsUnchecked;

  var LItem := GetItem(AIndex);
  if Assigned(LItem) then
  begin
    Result := LItem.State;
  end;
end;

procedure TCheckGroup.SetSorted(AValue: Boolean);
begin
  if FSorted = AValue then
  begin
    Exit;
  end;

  FSorted := AValue;
  if FSorted then
  begin
    ItemList.SortByCaption;
  end;

  Invalidate;
end;

procedure TCheckGroup.SetState(AIndex: Integer; AValue: TCheckState);
begin
  var LItem := GetItem(AIndex);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  if LItem.State = AValue then
  begin
    Exit;
  end;

  LItem.State := AValue;   { 세터가 Changed 를 부르고 그것이 다시 그리게 한다 }

  if Assigned(FOnItemCheck) then
  begin
    FOnItemCheck(Self, AIndex);
  end;

  DoItemClick;
end;

function TCheckGroup.GetCheckedCount: Integer;
begin
  Result := 0;
  for var I := 0 to ItemList.Count - 1 do
  begin
    if GetState(I) = scsChecked then
    begin
      Inc(Result);
    end;
  end;
end;

function TCheckGroup.CheckedItems: TArray<string>;
begin
  SetLength(Result, GetCheckedCount);

  var LNext := 0;
  for var I := 0 to ItemList.Count - 1 do
  begin
    if GetState(I) = scsChecked then
    begin
      Result[LNext] := ItemList[I].Caption;
      Inc(LNext);
    end;
  end;
end;

procedure TCheckGroup.CheckAll;
begin
  for var I := 0 to ItemList.Count - 1 do
  begin
    Checked[I] := True;
  end;
end;

procedure TCheckGroup.UncheckAll;
begin
  for var I := 0 to ItemList.Count - 1 do
  begin
    Checked[I] := False;
  end;
end;

procedure TCheckGroup.DrawItemGlyph(const AGlyphRect: TRect; AIndex: Integer);
begin
  var LState := cgsUnchecked;
  case GetState(AIndex) of
    scsChecked:
      LState := cgsChecked;
    scsGrayed:
      // 중간 상태 — 렌더러가 가운데 가로 막대로 그린다.
      LState := cgsIndeterminate;
  end;

  TGlyphs.DrawCheckBox(D2D, AGlyphRect, LState,
    AIndex = HoverIndex, Enabled, CurrentPPI);
end;

function TCheckGroup.IsItemOn(AIndex: Integer): Boolean;
begin
  Result := GetChecked(AIndex);
end;

procedure TCheckGroup.ActivateItem(AIndex: Integer);
begin
  { 주의: 같은 항목을 다시 눌러도 넘어온다 — 그때 꺼져야 하기 때문이다(라디오와 다른 점). }
  if not FAllowGrayed then
  begin
    Checked[AIndex] := not GetChecked(AIndex);
    Exit;
  end;

  // 3상태 순환 — TCheckBox.AllowGrayed 와 같은 순서(꺼짐 → 중간 → 켜짐 → 꺼짐).
  case GetState(AIndex) of
    scsUnchecked:
      SetState(AIndex, scsGrayed);
    scsChecked:
      SetState(AIndex, scsUnchecked);
  else
    SetState(AIndex, scsChecked);
  end;
end;

function TCheckGroup.ItemUIARole: TUIARole;
begin
  Result := urCheckBox;
end;

function TCheckGroup.ItemUIAPatterns: TUIAPatterns;
begin
  { 주의: Selection 이 아니라 Toggle 이다 — 스크린 리더가 "선택됨" 대신 "선택 표시됨/해제됨"
    으로 읽어야 여러 개를 켤 수 있는 자리임이 전달된다. }
  Result := [upToggle, upInvoke];
end;

procedure TCheckGroup.UIAElementToggle(const AId: Integer);
begin
  { 주의: 마우스처럼 꺼진 것(그룹·항목)은 막는다 — 보조기술의 토글은 이 길로만 와서, 막지 않으면 꺼진 항목이 바뀌고
    OnItemCheck·OnClick 까지 돌았다. }
  if (AId < 0) or (AId >= ItemList.Count) or not Enabled or not ItemList[AId].Enabled then
  begin
    Exit;
  end;

  Checked[AId] := not GetChecked(AId);
end;

function TCheckGroup.UIAValue: string;
begin
  { 켜진 항목을 이어 읽어 준다 — 그룹만 읽어도 지금 무엇이 켜져 있는지 알 수 있게. }
  Result := '';
  for var I := 0 to ItemList.Count - 1 do
  begin
    if not GetChecked(I) then
    begin
      Continue;
    end;

    if Result <> '' then
    begin
      Result := Result + ', ';
    end;

    Result := Result + ItemList[I].Caption;
  end;
end;

function TCheckGroup.UIAPatterns: TUIAPatterns;
begin
  { 그룹 자체는 선택 컨테이너가 아니다 — 항목마다 독립적인 토글이다. }
  Result := [];
end;
{$ENDREGION}

end.
