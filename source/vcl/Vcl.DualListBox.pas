/// <summary>
///   TDualListBox — selection control that moves items between a left and a right list.
///   The classic layout with "available" and "picked" side by side, moved with buttons in the middle.
/// </summary>
unit Vcl.DualListBox;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Buttons,
  Vcl.ListBox,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Raised when items move from one side to the other.
  /// </summary>
  /// <param name="ASender">Control raising the event.</param>
  /// <param name="AToSelected">True if moved to the selected list, False if to the available list.</param>
  TDualMoveEvent = procedure(ASender: TObject; AToSelected: Boolean) of object;

  /// <summary>
  ///   Selection control of two lists, left and right, and move buttons in the middle.
  ///
  ///   The left is the items that can be picked (<see cref="Available"/>), the right the picked items
  ///   (<see cref="Selected"/>). Move with the middle buttons (&gt; &lt; &gt;&gt; &lt;&lt;) or by double-clicking an
  ///   item.
  /// </summary>
  /// <remarks>
  ///   Warning: the two lists never hold the same item at once — moving removes it from the original side.
  ///   So the only answer to "what is selected now" is <see cref="Selected"/>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDualListBox = class(TCustomControl, IAccessibleControl)
  private
    FAvailable: TListBox;
    FAvailableCaption: string;
    FBtnAdd: TButton;
    FBtnAddAll: TButton;
    FBtnRemove: TButton;
    FBtnRemoveAll: TButton;
    FSelected: TListBox;
    FSelectedCaption: string;
    FShowCaptions: Boolean;
    FShowCheckBoxes: Boolean;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;

    /// <summary>
    ///   List returned by <see cref="AvailableItems"/> and <see cref="SelectedItems"/>. Refilled with the list box
    ///   texts on every read, and when changed (designer, <c>.dfm</c>) rebuilds the list box.
    /// </summary>
    FAvailableItems: TStringList;
    FSelectedItems: TStringList;
    /// <summary>Copying list box → string list — OnChange during it does not write back.</summary>
    FSyncingItems: Boolean;

    FOnMove: TDualMoveEvent;
    function  GetAvailableItems: TStrings;
    function  GetSelectedItems: TStrings;
    function  IsAvailableItemsStored: Boolean;
    procedure ItemsTextChanged(ASender: TObject);
    procedure SetAvailableItems(AValue: TStrings);
    procedure SetSelectedItems(AValue: TStrings);
    /// <summary>Copies the list box texts into the string list.</summary>
    procedure SnapshotItems(AList: TListBox; ATarget: TStringList);
    procedure SetAvailableCaption(const AValue: string);
    procedure SetSelectedCaption(const AValue: string);

    procedure AddAllClick(ASender: TObject);
    procedure AddClick(ASender: TObject);
    function  CaptionHeight: Integer;
    procedure DoMove(AFrom, ATo: TListBox; AIndex: Integer; AToSelected: Boolean);
    procedure LayoutChildren;
    /// <summary>When a check changes in either list, resets the button enabled state.</summary>
    procedure ListCheckClick(ASender: TObject; AIndex: Integer);
    /// <summary>Moves a double-clicked item to the opposite list.</summary>
    procedure ListDblClickItem(ASender: TObject; AIndex: Integer);
    /// <summary>When selection changes in either list, resets the button enabled state.</summary>
    procedure ListSelect(ASender: TObject; AIndex: Integer);
    procedure RemoveAllClick(ASender: TObject);
    procedure RemoveClick(ASender: TObject);
    procedure SetShowCaptions(AValue: Boolean);
    procedure SetShowCheckBoxes(AValue: Boolean);
    /// <summary>Moves all checked items. False if nothing is checked (the caller falls back to the single selection).</summary>
    function  MoveChecked(AFrom, ATo: TListBox; AToSelected: Boolean): Boolean;
    procedure UpdateButtons;
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoAfterCreateWnd; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;

    // IAccessibleControl — the two lists are their own controls, so only a group (Pane) role is exposed here.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
    /// <summary>Whether to write <see cref="SelectedItems"/> to the <c>.dfm</c>. By default when there are items.</summary>
    /// <returns>True if it is to be written.</returns>
    function  IsSelectedItemsStored: Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Adds a pickable item to the left list.
    /// </summary>
    /// <param name="ACaption">Text to show.</param>
    /// <returns>The added item. To attach user data use <c>Data</c>/<c>Tag</c>.</returns>
    function  AddAvailable(const ACaption: string): TListItem;

    /// <summary>
    ///   Adds an already picked item to the right list (to set up the initial selection).
    /// </summary>
    function  AddSelected(const ACaption: string): TListItem;

    /// <summary>Empties both lists.</summary>
    procedure Clear;

    /// <summary>
    ///   Returns the texts of the right (picked) list in order.
    /// </summary>
    function  SelectedCaptions: TArray<string>;

    /// <summary>
    ///   Shows checkboxes before items of both lists. Default False.
    /// </summary>
    /// <remarks>
    ///   When on, the <c>&gt;</c> and <c>&lt;</c> buttons move all checked items at once.
    ///   With no check, only the one selected item moves — both ways coexist.
    /// </remarks>
    property ShowCheckBoxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes default False;

    /// <summary>Left (before picking) list. Used to fill items by code.</summary>
    /// <remarks>
    ///   Warning: this control uses the list's <c>OnSelect</c>, <c>OnDblClickItem</c> and <c>OnCheckClick</c> —
    ///   overwriting them stops double-click moving and button enable judgment (<see cref="Selected"/> likewise).
    /// </remarks>
    property Available: TListBox read FAvailable;

    /// <summary>Right — picked item list (can be manipulated directly).</summary>
    property Selected: TListBox read FSelected;
  published
    /// <summary>
    ///   Texts of the left (pickable) list — one item per line. Built in the designer, saved with the form.
    /// </summary>
    /// <remarks>
    ///   Warning: assigning rebuilds the list box — only the texts remain and item checks and locks vanish.
    ///   To handle items individually use <see cref="Available"/>.
    /// </remarks>
    property AvailableItems: TStrings read GetAvailableItems write SetAvailableItems stored IsAvailableItemsStored;
    /// <summary>Texts of the right (picked) list — one item per line. Rules as <see cref="AvailableItems"/>.</summary>
    property SelectedItems: TStrings read GetSelectedItems write SetSelectedItems stored IsSelectedItemsStored;
    /// <summary>Title shown above the left list. If empty, <c>'사용 가능'</c> is used.</summary>
    property AvailableCaption: string read FAvailableCaption write SetAvailableCaption;

    /// <summary>Title shown above the right list. If empty, <c>'선택함'</c> is used.</summary>
    property SelectedCaption: string read FSelectedCaption write SetSelectedCaption;

    /// <summary>
    ///   Whether to show the title line above the lists (default True). Turning it off makes the lists that much
    ///   taller.
    /// </summary>
    property ShowCaptions: Boolean read FShowCaptions write SetShowCaptions default True;

    /// <summary>Raised every time items are moved.</summary>
    property OnMove: TDualMoveEvent read FOnMove write FOnMove;

    property Align;
    property Anchors;
    property Enabled;
    property Font;
    property Height;
    property TabOrder;
    property TabStop;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Style,
  Vcl.UIAutomation,   { UIA_ValueValuePropertyId }
  Vcl.Themes;
{$ENDREGION}

const
  { 96DPI 논리값 — 사용 시점에 CurrentPPI 로 스케일한다. }
  { 주의: '>>' 두 글자가 들어갈 폭. 버튼은 안쪽 여백(밀도 스케일)을 뺀 나머지에 글자를 앉히고,
    그 위에 DrawTextRect 가 여백 4 를 <b>또</b> 더한 뒤 넘치면 잘라낸다 — 44 에서는 한 글자만
    남고 '>…' 가 됐다. 한 글자짜리 '>' 는 멀쩡해서 눈에 안 띄던 종류의 결함. }
  DUAL_BTN_W       = 56;
  DUAL_BTN_H       = 26;
  DUAL_BTN_GAP     = 6;
  DUAL_GAP         = 8;
  DUAL_CAPTION_H   = 20;

{$REGION 'TDualListBox'}

procedure TDualListBox.SetAvailableCaption(const AValue: string);
begin
  if FAvailableCaption <> AValue then
  begin
    FAvailableCaption := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TDualListBox.SetSelectedCaption(const AValue: string);
begin
  if FSelectedCaption <> AValue then
  begin
    FSelectedCaption := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TDualListBox.Create(AOwner: TComponent);
begin
  inherited;

  FShowCaptions := True;
  Width := 420;
  Height := 220;

  { 주의: VCL 컨트롤은 Create 직후 Parent 를 먼저 지정한다 — 핸들이 필요한 호출이 그 뒤에 온다. }
  FAvailable := TListBox.Create(Self);
  FAvailable.Parent := Self;

  FSelected := TListBox.Create(Self);
  FSelected.Parent := Self;

  { 더블클릭으로도 옮긴다 — 버튼까지 마우스를 옮기지 않아도 되는 흔한 관례다. }
  FAvailable.OnDblClickItem := ListDblClickItem;
  FSelected.OnDblClickItem := ListDblClickItem;

  { 주의: 버튼의 활성 여부는 목록의 상태에서 나온다 — 그 상태가 바뀔 때마다 다시 물어야 한다.
    이 배선이 없으면 생성 시점(양쪽 다 선택 없음)의 판정이 그대로 굳는다. }
  FAvailable.OnSelect := ListSelect;
  FSelected.OnSelect := ListSelect;

  FAvailable.OnCheckClick := ListCheckClick;
  FSelected.OnCheckClick := ListCheckClick;

  FBtnAdd := TButton.Create(Self);
  FBtnAdd.Parent := Self;
  FBtnAdd.Caption := '>';
  FBtnAdd.Hint := SLang('duallistbox.move.right');
  FBtnAdd.ShowHint := True;
  FBtnAdd.OnClick := AddClick;

  FBtnAddAll := TButton.Create(Self);
  FBtnAddAll.Parent := Self;
  FBtnAddAll.Caption := '>>';
  FBtnAddAll.Hint := SLang('duallistbox.moveall.right');
  FBtnAddAll.ShowHint := True;
  FBtnAddAll.OnClick := AddAllClick;

  FBtnRemove := TButton.Create(Self);
  FBtnRemove.Parent := Self;
  FBtnRemove.Caption := '<';
  FBtnRemove.Hint := SLang('duallistbox.move.left');
  FBtnRemove.ShowHint := True;
  FBtnRemove.OnClick := RemoveClick;

  FBtnRemoveAll := TButton.Create(Self);
  FBtnRemoveAll.Parent := Self;
  FBtnRemoveAll.Caption := '<<';
  FBtnRemoveAll.Hint := SLang('duallistbox.moveall.left');
  FBtnRemoveAll.ShowHint := True;
  FBtnRemoveAll.OnClick := RemoveAllClick;

  { 주의: 여기서 LayoutChildren 을 부르지 않는다 — 그것이 읽는 ClientWidth 가 핸들을 요구하고,
    아직 Parent 가 없으면 VCL 이 거기서 EInvalidOperation('has no parent window')을 던진다.
    배치는 핸들이 서는 DoAfterCreateWnd 에서 한다. }
  FAvailableItems := TStringList.Create;
  FAvailableItems.OnChange := ItemsTextChanged;
  FSelectedItems := TStringList.Create;
  FSelectedItems.OnChange := ItemsTextChanged;

  UpdateButtons;
end;

destructor TDualListBox.Destroy;
begin
  FreeAndNil(FAvailableItems);
  FreeAndNil(FSelectedItems);

  inherited;
end;

procedure TDualListBox.SnapshotItems(AList: TListBox; ATarget: TStringList);
begin
  FSyncingItems := True;
  try
    ATarget.BeginUpdate;
    try
      ATarget.Clear;
      for var I := 0 to AList.Items.Count - 1 do
      begin
        ATarget.Add(AList.Items[I].Caption);
      end;
    finally
      ATarget.EndUpdate;
    end;
  finally
    FSyncingItems := False;
  end;
end;

function TDualListBox.GetAvailableItems: TStrings;
begin
  SnapshotItems(FAvailable, FAvailableItems);
  Result := FAvailableItems;
end;

function TDualListBox.GetSelectedItems: TStrings;
begin
  SnapshotItems(FSelected, FSelectedItems);
  Result := FSelectedItems;
end;

function TDualListBox.IsAvailableItemsStored: Boolean;
begin
  Result := FAvailable.Items.Count > 0;
end;

function TDualListBox.IsSelectedItemsStored: Boolean;
begin
  Result := FSelected.Items.Count > 0;
end;

procedure TDualListBox.SetAvailableItems(AValue: TStrings);
begin
  FAvailableItems.Assign(AValue);
end;

procedure TDualListBox.SetSelectedItems(AValue: TStrings);
begin
  FSelectedItems.Assign(AValue);
end;

procedure TDualListBox.ItemsTextChanged(ASender: TObject);
begin
  if FSyncingItems then
  begin
    Exit;
  end;

  { 주의: .dfm 을 읽을 때는 목록이 getter 로 얻은 객체에 직접 채워진다(TStrings.ReadData) —
    setter 를 거치지 않으므로 바뀐 것은 여기서만 알 수 있다. }
  var LList := FAvailable;
  if ASender = FSelectedItems then
  begin
    LList := FSelected;
  end;

  LList.Items.Clear;
  LList.SelectedIndex := -1;
  for var I := 0 to TStrings(ASender).Count - 1 do
  begin
    LList.Add(TStrings(ASender)[I]);
  end;

  UpdateButtons;
  Invalidate;
end;

procedure TDualListBox.DoAfterCreateWnd;
begin
  inherited;

  { 생성자에서 미뤄 둔 배치를 여기서 적용한다 — 이 시점에는 핸들이 있다. }
  LayoutChildren;
end;

function TDualListBox.CaptionHeight: Integer;
begin
  if FShowCaptions then
  begin
    Result := MulDiv(DUAL_CAPTION_H, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TDualListBox.LayoutChildren;
begin
  if not Assigned(FAvailable) then
  begin
    Exit;
  end;

  { 주의: ClientWidth/ClientHeight 는 <b>핸들을 만든다</b>(TWinControl.GetClientRect → Handle).
    Parent 가 아직 없으면 그 자리에서 'has no parent window' 다 — 코드로 짓는 길
    (AddControl<T>·생성자)이 정확히 그 상태다. .dfm 에서 드러나지 않았던 까닭은,
    스트리밍 중에는 소유 폼이 csReading 이라 VCL 이 폼 핸들을 부모로 대신 붙여 주기
    때문이다(Vcl.WinControls.TWinControl.CreateWnd). 여기서는 물러나고,
    핸들이 서는 DoAfterCreateWnd 가 다시 부른다. }
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LBtnW := MulDiv(DUAL_BTN_W, CurrentPPI, 96);
  var LBtnH := MulDiv(DUAL_BTN_H, CurrentPPI, 96);
  var LBtnGap := MulDiv(DUAL_BTN_GAP, CurrentPPI, 96);
  var LGap := MulDiv(DUAL_GAP, CurrentPPI, 96);
  var LCapH := CaptionHeight;

  { 가운데 버튼 열을 뺀 나머지를 반씩 나눈다. }
  var LListW := (ClientWidth - LBtnW - LGap * 2) div 2;
  if LListW < 1 then
  begin
    LListW := 1;
  end;

  var LListH := ClientHeight - LCapH;
  if LListH < 1 then
  begin
    LListH := 1;
  end;

  FAvailable.SetBounds(0, LCapH, LListW, LListH);
  FSelected.SetBounds(ClientWidth - LListW, LCapH, LListW, LListH);

  { 버튼 4개를 세로로 가운데 정렬 }
  var LTotalH := LBtnH * 4 + LBtnGap * 3;
  var LBtnX := LListW + LGap;
  var LBtnY := LCapH + (LListH - LTotalH) div 2;

  if LBtnY < LCapH then
  begin
    LBtnY := LCapH;
  end;

  FBtnAdd.SetBounds(LBtnX, LBtnY, LBtnW, LBtnH);
  FBtnAddAll.SetBounds(LBtnX, LBtnY + (LBtnH + LBtnGap), LBtnW, LBtnH);
  FBtnRemove.SetBounds(LBtnX, LBtnY + (LBtnH + LBtnGap) * 2, LBtnW, LBtnH);
  FBtnRemoveAll.SetBounds(LBtnX, LBtnY + (LBtnH + LBtnGap) * 3, LBtnW, LBtnH);
end;

procedure TDualListBox.Resize;
begin
  inherited;
  LayoutChildren;
end;

procedure TDualListBox.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  LayoutChildren;
end;

function TDualListBox.MoveChecked(AFrom, ATo: TListBox; AToSelected: Boolean): Boolean;
begin
  Result := False;

  if not FShowCheckBoxes then
  begin
    Exit;
  end;

  { 주의: 뒤에서부터 옮긴다 — 앞에서부터 지우면 남은 항목의 인덱스가 밀려 건너뛴다. }
  for var I := AFrom.Items.Count - 1 downto 0 do
  begin
    if AFrom.Items[I].Checked then
    begin
      AFrom.Items[I].Checked := False;   { 옮긴 뒤에도 체크가 남으면 다음 누름에 또 딸려 간다 }
      DoMove(AFrom, ATo, I, AToSelected);
      Result := True;
    end;
  end;
end;

procedure TDualListBox.SetShowCheckBoxes(AValue: Boolean);
begin
  if FShowCheckBoxes = AValue then
  begin
    Exit;
  end;

  FShowCheckBoxes := AValue;
  FAvailable.ShowCheckBoxes := AValue;
  FSelected.ShowCheckBoxes := AValue;
end;

procedure TDualListBox.SetShowCaptions(AValue: Boolean);
begin
  if FShowCaptions = AValue then
  begin
    Exit;
  end;

  FShowCaptions := AValue;
  LayoutChildren;
  Invalidate;
end;

{ 버튼 활성 상태를 목록 내용에 맞춘다 — 빈 목록에서 누를 수 있는 버튼은 거짓말이다. }
procedure TDualListBox.ListDblClickItem(ASender: TObject; AIndex: Integer);
begin
  if ASender = FAvailable then
  begin
    DoMove(FAvailable, FSelected, AIndex, True);
  end
  else
  begin
    DoMove(FSelected, FAvailable, AIndex, False);
  end;
end;

procedure TDualListBox.ListSelect(ASender: TObject; AIndex: Integer);
begin
  UpdateButtons;
end;

procedure TDualListBox.ListCheckClick(ASender: TObject; AIndex: Integer);
begin
  UpdateButtons;
end;

procedure TDualListBox.UpdateButtons;
begin
  if not Assigned(FBtnAdd) then
  begin
    Exit;
  end;

  { 주의: '>' 가 실제로 옮길 것이 있는지로 판정한다 — 체크한 것이 있거나, 없으면 선택 하나.
    선택만 보던 탓에 여럿을 체크해 놓고도 버튼이 죽어 있었다(체크는 선택을 옮기지 않는다). }
  FBtnAdd.Enabled := (FAvailable.CheckedCount > 0) or (FAvailable.SelectedIndex >= 0);
  FBtnAddAll.Enabled := FAvailable.Items.Count > 0;
  FBtnRemove.Enabled := (FSelected.CheckedCount > 0) or (FSelected.SelectedIndex >= 0);
  FBtnRemoveAll.Enabled := FSelected.Items.Count > 0;

  { 주의: 값이 "선택수 / 전체수" 라 항목이 오갈 때마다 바뀐다. 항목을 옮기고 더하고
    비우는 길이 전부 이 프로시저로 모이므로 여기 하나면 된다. }
  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;
end;

{ 항목 하나를 한쪽에서 떼어 다른 쪽에 붙인다. }
procedure TDualListBox.DoMove(AFrom, ATo: TListBox; AIndex: Integer; AToSelected: Boolean);
begin
  if (AIndex < 0) or (AIndex >= AFrom.Items.Count) then
  begin
    Exit;
  end;

  { 잠긴 항목은 옮기지 않는다 — 목록에는 보이되 반대편으로 넘어가지 못한다. }
  if AFrom.Items[AIndex].Locked then
  begin
    Exit;
  end;

  { 주의: TCollectionItem 은 <c>Collection</c> 을 바꾸면 그대로 옮겨 간다 —
    빼낸 뒤 넣는 2단계가 아니라 한 문장이라 중간에 주인 없는 항목이 생기지 않는다. }
  var LItem := AFrom.Items[AIndex];
  LItem.Collection := ATo.Items;

  { 지운 자리 근처를 계속 가리키게 한다 — 매번 선택이 풀리면 연속으로 옮기기 번거롭다. }
  if AFrom.Items.Count = 0 then
  begin
    AFrom.SelectedIndex := -1;
  end
  else
  if AIndex >= AFrom.Items.Count then
  begin
    AFrom.SelectedIndex := AFrom.Items.Count - 1;
  end
  else
  begin
    AFrom.SelectedIndex := AIndex;
  end;

  AFrom.Invalidate;
  ATo.Invalidate;
  UpdateButtons;

  if Assigned(FOnMove) then
  begin
    FOnMove(Self, AToSelected);
  end;
end;

procedure TDualListBox.AddClick(ASender: TObject);
begin
  { '>' 는 체크한 것들을 옮긴다. 주의: 체크가 하나도 없으면 선택 항목 하나로 물러선다 —
    ShowCheckBoxes 는 기본이 꺼짐이라, 이 폴백이 없으면 체크 상자를 안 쓰는 목록에서
    이 버튼이 아무 일도 하지 않는다. '전부'는 '>>' 가 맡는다(체크와 무관). }
  if MoveChecked(FAvailable, FSelected, True) then
  begin
    Exit;
  end;

  DoMove(FAvailable, FSelected, FAvailable.SelectedIndex, True);
end;

procedure TDualListBox.RemoveClick(ASender: TObject);
begin
  if MoveChecked(FSelected, FAvailable, False) then
  begin
    Exit;
  end;

  DoMove(FSelected, FAvailable, FSelected.SelectedIndex, False);
end;

procedure TDualListBox.AddAllClick(ASender: TObject);
begin
  { 뒤에서부터 옮긴다 — 앞에서부터 빼면 인덱스가 밀려 건너뛴다.
    주의: 「남은 것이 없을 때까지」로 돌면 안 된다. 잠긴 항목은 옮겨지지 않아 개수가 줄지 않으므로 끝나지 않는다. }
  for var I := FAvailable.Items.Count - 1 downto 0 do
  begin
    DoMove(FAvailable, FSelected, I, True);
  end;
end;

procedure TDualListBox.RemoveAllClick(ASender: TObject);
begin
  for var I := FSelected.Items.Count - 1 downto 0 do
  begin
    DoMove(FSelected, FAvailable, I, False);
  end;
end;

function TDualListBox.AddAvailable(const ACaption: string): TListItem;
begin
  Result := FAvailable.Add(ACaption);
  UpdateButtons;
end;

function TDualListBox.AddSelected(const ACaption: string): TListItem;
begin
  Result := FSelected.Add(ACaption);
  UpdateButtons;
end;

procedure TDualListBox.Clear;
begin
  FAvailable.Items.Clear;
  FSelected.Items.Clear;
  FAvailable.SelectedIndex := -1;
  FSelected.SelectedIndex := -1;
  UpdateButtons;
  Invalidate;
end;

function TDualListBox.SelectedCaptions: TArray<string>;
begin
  SetLength(Result, FSelected.Items.Count);
  for var I := 0 to FSelected.Items.Count - 1 do
  begin
    Result[I] := FSelected.Items[I].Caption;
  end;
end;

procedure TDualListBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  D2D.Clear(LBg);

  if not FShowCaptions then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);

  var LCapH := CaptionHeight;
  var LGap := MulDiv(DUAL_GAP, CurrentPPI, 96);
  var LBtnW := MulDiv(DUAL_BTN_W, CurrentPPI, 96);
  var LListW := (ClientWidth - LBtnW - LGap * 2) div 2;

  var LLeft := FAvailableCaption;
  if LLeft = '' then
  begin
    LLeft := SLang('duallistbox.available');
  end;

  var LRight := FSelectedCaption;
  if LRight = '' then
  begin
    LRight := SLang('duallistbox.selected');
  end;

  { 개수를 함께 보인다 — 어느 쪽이 비었는지 목록을 훑지 않아도 안다. }
  D2D.DrawTextRect(Rect(0, 0, LListW, LCapH),
    Format('%s (%d)', [LLeft, FAvailable.Items.Count]), taLeftJustify, Theme('text.secondary'));
  D2D.DrawTextRect(Rect(ClientWidth - LListW, 0, ClientWidth, LCapH),
    Format('%s (%d)', [LRight, FSelected.Items.Count]), taLeftJustify, Theme('text.secondary'));
end;

function TDualListBox.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TDualListBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TDualListBox.UIAValue: string;
begin
  Result := Format('%d / %d', [FSelected.Items.Count,
    FAvailable.Items.Count + FSelected.Items.Count]);
end;

function TDualListBox.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TDualListBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TDualListBox.UIAInvoke;
begin
  // 컨테이너 — Invoke 패턴 미지원(무동작).
end;

function TDualListBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TDualListBox.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TDualListBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TDualListBox.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작.
end;

function TDualListBox.UIAElements: TUIAElements;
begin
  // 두 목록·버튼은 각자 윈도우 컨트롤이라 자체 프래그먼트로 노출된다.
  Result := nil;
end;

procedure TDualListBox.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TDualListBox.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TDualListBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TDualListBox.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TDualListBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TDualListBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TDualListBox.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TDualListBox.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TDualListBox.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TDualListBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
