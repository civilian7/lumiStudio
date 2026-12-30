/// <summary>
///   Check box group control. Several can be turned on within one group box.
///   Rendered directly with D2D without child controls.
/// </summary>
/// <remarks>
///   Warning: the caption band, item layout, hit testing, hover, keyboard navigation and UIA exposure belong to
///   <see cref="TCustomItemGroup"/>. What remains here is only the check-ness: a square glyph, several on at once,
///   arrows only move and Space turns on and off.
///   <c>TRadioGroup</c> uses the same base, so the title, padding and alignment rules of the two controls do not
///   diverge.
///
///   Warning: <c>ItemIndex</c> here is not the "selection" but the focused item (the same as a Windows check list).
///   Read and write on/off with <see cref="Checked"/>.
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
  /// <summary>The three states of a check item.</summary>
  /// <remarks>Warning: the VCL <c>TCheckBoxState</c> is not used: that type is in <c>Vcl.StdCtrls</c>, so using it
  ///   would drag the whole standard control unit into the dependencies of the platform core. The value order is the same,
  ///   so you can go back and forth with <c>Ord</c> if needed.</remarks>
  TCheckState = (
    scsUnchecked,
    scsChecked,
    scsGrayed
  );

  /// <summary>Event raised when the check state of an item changes.</summary>
  /// <param name="ASender">The check group that raised the event.</param>
  /// <param name="AIndex">Index of the item whose state changed.</param>
  TCheckGroupItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>One item of a check group. It holds its on state itself.</summary>
  /// <remarks>
  ///   Warning: if the control kept the state in a parallel array matched by index, the wrong item would turn on when
  ///   the list shifts. The state is attached to the item, so it moves along with sorting and insertion.
  /// </remarks>
  TCheckItem = class(TItem)
  private
    FState: TCheckState;
    procedure SetState(AValue: TCheckState);
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Three-state check value of this item. Off by default.</summary>
    property State: TCheckState read FState write SetState default scsUnchecked;
  end;

  /// <summary>A framed set of check boxes written as <c>Items</c>; several can be on, read as <c>Checked[Index]</c>. <c>OnItemCheck</c> tells of a change.</summary>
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
    /// <summary>Square check glyph. Delegated to the common renderer (TGlyphs).</summary>
    procedure DrawItemGlyph(const AGlyphRect: TRect; AIndex: Integer); override;
    function  IsItemOn(AIndex: Integer): Boolean; override;
    /// <summary>Pressing turns it on and off (toggle).</summary>
    procedure ActivateItem(AIndex: Integer); override;
    function  ItemUIARole: TUIARole; override;
    function  ItemUIAPatterns: TUIAPatterns; override;
    /// <summary>If sorting is on, re-arranges every time the list changes.</summary>
    procedure ItemsCountChanged; override;

    function  UIAValue: string; override;
    function  UIAPatterns: TUIAPatterns; override;
    procedure UIAElementToggle(const AId: Integer); override;
  public
    /// <summary>Turns all items on.</summary>
    procedure CheckAll;
    /// <summary>Turns all items off.</summary>
    procedure UncheckAll;
    /// <summary>Array of display strings of the items that are on.</summary>
    function  CheckedItems: TArray<string>;

    /// <summary>Check state of an item. An out-of-range index is False and assignment is ignored.</summary>
    /// <remarks>Warning: an item in the intermediate state (<c>scsGrayed</c>) reads as False; if the three states
    ///   must be told apart, use <see cref="State"/>.</remarks>
    property Checked[AIndex: Integer]: Boolean read GetChecked write SetChecked;
    /// <summary>Three-state check value of an item (off, on, intermediate). <c>scsUnchecked</c> if out of
/// range.</summary>
    /// <remarks>The intermediate state can be set in code regardless of <see cref="AllowGrayed"/>: that property
    ///   only decides whether the user can produce it by pressing.</remarks>
    property State[AIndex: Integer]: TCheckState read GetState write SetState;
    /// <summary>Number of items that are on.</summary>
    /// <remarks>The intermediate state is not counted.</remarks>
    property CheckedCount: Integer read GetCheckedCount;
    /// <summary>One item. Handles caption, icon, enabled and check state together.</summary>
    /// <param name="AIndex">Item index. <c>nil</c> if out of range.</param>
    property Item[AIndex: Integer]: TCheckItem read GetItem;
  published
    /// <summary>Whether a user press goes through the intermediate state. The default is False.</summary>
    /// <remarks>If True, each press cycles off → intermediate → on → off (the same order as
    ///   <c>TCheckBox.AllowGrayed</c>).</remarks>
    property AllowGrayed: Boolean read FAllowGrayed write FAllowGrayed default False;
    /// <summary>Shows the items sorted in Korean alphabetical order. The default is False.</summary>
    /// <remarks>
    ///   Check state and enabled are attached to the item, so they move along.
    ///   It can be turned on after filling the items.
    ///   Warning: code that remembers items by index will be off after sorting.
    /// </remarks>
    property Sorted: Boolean read FSorted write SetSorted default False;
    /// <summary>Occurs when the check state of an item changes.</summary>
    /// <remarks>
    ///   Warning: <c>OnClick</c> occurs as well: consumers that do not need to know which item (enabling a Save
    ///   button and so on) can look at that one.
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
