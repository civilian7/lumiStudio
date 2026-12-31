/// <summary>
///   Grid column filter popup. Checklist-based value filtering. D2D rendering.
/// </summary>
unit Vcl.GridFilter;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  System.Lang,
  Vcl.UIAProvider,
  Vcl.PopupControl,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Record holding a filter checklist item's original value, display text, check state and whether it shows in search results.</summary>
  TFilterItem = record
    Value: string;
    DisplayText: string;
    Checked: Boolean;
    /// <summary>The check state when opened. Clearing the search returns to this state.</summary>
    WasChecked: Boolean;
    Visible: Boolean;
    /// <summary>Depth of the branch. All 0 for a list not grouped into branches.</summary>
    Level: Integer;
    /// <summary>A branch grouping the lines below: not a value, so <c>Value</c> is empty.</summary>
    IsGroup: Boolean;
    IsOpen: Boolean;
    /// <summary>The branch has both checked and unchecked items below it.</summary>
    IsMixed: Boolean;
    /// <summary>Inside a collapsed branch, so not listed. It still takes part in search and apply.</summary>
    IsFolded: Boolean;
    /// <summary>Also found by this text (the names of the branches above and the text shown in the cell).</summary>
    SearchText: string;
  end;

  /// <summary>The place where one value of the list goes.</summary>
  TFilterPlace = record
    /// <summary>Names of the branches above, outermost first. Empty means it is not put in a branch.</summary>
    Branches: TArray<string>;
    /// <summary>Name to show in the list. Empty means the value as is.</summary>
    Caption: string;
    /// <summary>Also found by this text.</summary>
    SearchText: string;
  end;

  TFilterApplyEvent = reference to procedure(ACol: Integer; const AExcluded: TArray<string>);
  TFilterClearEvent = reference to procedure(ACol: Integer);
  TFilterCommandEvent = reference to procedure(ACommand: Integer);

  /// <summary>
  ///   List area of the grid column filter popup (D2D rendering).
  /// </summary>
  TGridFilterContent = class(TCustomControl, IAccessibleControl)
  private
    const
      { Warning: logical values at 96 DPI; scale them up with Sc when used (the _96 in the name is that promise).
        Drawn as they are, at 150% only the text grows and the row height stays 22px. }
      ITEM_H_96     = 22;
      CHECK_SIZE_96 = 12;
      PAD_96        = 8;
      SEARCH_H_96   = 28;
      GAP_96        = 4;
      { Positions ItemAtY returns: items from 0, commands from here downward }
      ALL_ITEMS     = -2;
      FIRST_COMMAND = -10;
    var
      FCommands: TArray<string>;
      FMenuCommand: Integer;    // number of the command that has a submenu, -1 if none
      FIsMenuChecked: Boolean;
      FPlaces: TArray<TFilterPlace>;
      FEmptyText: string;
      FIsKeyed: Boolean;     // FHoverItem was moved with the arrow keys
      FSearchChooses: Boolean;
      FOnCommand: TFilterCommandEvent;
      FAllChecked: Boolean;
      FColIndex: Integer;
      FHoverItem: Integer;
      FItems: TList<TFilterItem>;
      FSearchText: string;
      FTruncated: Boolean;   // too many values, so only some were loaded
      FTopItem: Integer;
      FOnApply: TFilterApplyEvent;
      FOnClear: TFilterClearEvent;

    { Height of the commands placed above. 0 if there are no commands }
    function  HeadHeight: Integer;
    procedure DoCommand(ACommand: Integer);
    procedure StepItem(AStep: Integer);
    function  IsListed(AIndex: Integer): Boolean;
    /// <summary>Left edge of the check box in an item line. In a list grouped into branches it is indented by depth.</summary>
    function  CheckLeft(AIndex: Integer): Integer;
    procedure AddBranches(const APlace: TFilterPlace; var AOpen: TArray<string>);
    procedure FoldItems;
    procedure UpdateGroups;
    procedure OpenGroup(AIndex: Integer; AIsOpen: Boolean);
    { left and right arrow keys }
    procedure StepLevel(AIsInto: Boolean);
    procedure PaintArrow(ACanvas: TD2DCanvas; AX, AY: Integer; AIsDown: Boolean; AColor: TColor);
    procedure ClosePopup;
    function  ItemAtY(AY: Integer): Integer;
    /// <summary>Y where the item list starts (below the search box and the '(전체)' line).</summary>
    /// <remarks>
    ///   Warning: painting, click testing, height calculation and UIA must all start from this value —
    ///   computed separately, they drift by one item and a different item gets checked.
    /// </remarks>
    /// <returns>List start Y (pixels).</returns>
    function  ListTopY: Integer;
    function  ListHeight: Integer;
    function  MaxVisibleItems: Integer;
    procedure PaintCheck(AD2D: TD2DCanvas; AX, AY: Integer; AChecked: Boolean; AAccent, ABorder: TColor);
    procedure ToggleAll;
    procedure ToggleItem(AIndex: Integer);
    procedure UpdateAllCheckedState;
    procedure UpdateFilter;
    function  VisibleItemCount: Integer;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure WMChar(var AMsg: TWMChar); message WM_CHAR;
  public
    /// <summary>List height needed to show up to <paramref name="AMaxItems"/> items.</summary>
    /// <remarks>
    ///   Warning: the outside does not need to know this control's pixel constants. If the popup added the
    ///   constants itself to get the height, those constants are inside this class and out of scope, and DPI scaling
    ///   would also have to be done in two places.
    /// </remarks>
    /// <param name="AMaxItems">Maximum number of lines to show.</param>
    /// <returns>Height of the search bar + 'select all' + the items (pixels).</returns>
    function  PreferredListHeight(AMaxItems: Integer): Integer;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function WantKeys: TWantKeys; override;

    /// <summary>Collects the unchecked values, including items hidden by search, passes them with the target column to the registered apply handler, and closes the linked popup.</summary>
    procedure DoApply;
    /// <summary>Asks the registered reset handler to clear the target column's filter and closes the linked popup.</summary>
    procedure DoClear;
    /// <summary>Resets search and scroll, and fills the target column's value list with only the excluded values unchecked.</summary>
    procedure LoadValues(ACol: Integer; const AValues: TArray<string>; const AExcluded: TArray<string>);

    // IAccessibleControl: UIA checklist (urList + value items urCheckBox). Item Toggle = switch the check.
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

    /// <summary>Target grid column index of the filter value list loaded last.</summary>
    property ColIndex: Integer read FColIndex;

    /// <summary>Apply event that receives the target column index and the array of original values to exclude before the popup closes.</summary>
    property OnApply: TFilterApplyEvent read FOnApply write FOnApply;
    /// <summary>Reset event that receives the index of the column to clear the filter of before the popup closes.</summary>
    property OnClear: TFilterClearEvent read FOnClear write FOnClear;
    /// <summary>Commands placed above the search box (sort etc.). Not shown if empty.</summary>
    property Commands: TArray<string> read FCommands write FCommands;
    /// <summary>Receives the number of the picked command after the popup closes.</summary>
    property OnCommand: TFilterCommandEvent read FOnCommand write FOnCommand;
    /// <summary>Number of the command that has a submenu (arrow at the right end). Default -1: none.</summary>
    property MenuCommand: Integer read FMenuCommand write FMenuCommand;
    /// <summary>Something from the submenu is in use now (a check mark before the command).</summary>
    property IsMenuChecked: Boolean read FIsMenuChecked write FIsMenuChecked;
    /// <summary>The branch each value goes in. In the order of the values, and values of the same branch must be contiguous. If empty (default), the list has no branches.</summary>
    property Places: TArray<TFilterPlace> read FPlaces write FPlaces;
    /// <summary>Display text for an empty value. If empty, '(empty)'.</summary>
    property EmptyText: string read FEmptyText write FEmptyText;
    /// <summary>If True, only what was found by searching counts as selected (Excel style). Not applied if nothing is selected.</summary>
    property SearchChooses: Boolean read FSearchChooses write FSearchChooses;
  end;

  /// <summary>
  ///   Filter popup footer (alBottom, button area).
  /// </summary>
  TGridFilterFooter = class(TCustomControl, IAccessibleControl)
  private
    const
      { Logical values at 96 DPI: scale up with Sc when used. }
      BTN_W_96 = 56;
      BTN_H_96 = 24;
      PAD_96   = 8;
      GAP_96   = 4;
    var
      FContent: TGridFilterContent;
      FHoverBtn: Integer; // 0=none, 1=clear, 2=apply, 3=cancel

    /// <summary>Button caption (1=reset, 2=apply, 3=cancel).</summary>
    /// <param name="ABtn">Button number.</param>
    /// <returns>Translated caption.</returns>
    function BtnCaption(ABtn: Integer): string;
    /// <summary>Button width: derived from the caption, with the default width as the floor.</summary>
    /// <remarks>
    ///   Warning: with a fixed width, captions are cut with an ellipsis when a translation gets longer. In
    ///   Korean, '적용' and '취소' are short and look fine, so it shows only in the other language, and neither
    ///   the build nor the tests catch it. The same happens when the font grows (DPI, app zoom).
    /// </remarks>
    /// <param name="ABtn">Button number.</param>
    /// <returns>Width (pixels).</returns>
    function BtnWidth(ABtn: Integer): Integer;
    function BtnAtX(AX: Integer): Integer;
    function BtnRect(ABtn: Integer): TRect;
    procedure DoCancel;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;

    // IAccessibleControl: the footer itself is urPane (button group); the 3 buttons are directly rendered, so they are
    // exposed through UIAElements (urButton/[upInvoke]). Same Id scheme as the BtnAtX hit test (1=reset, 2=apply, 3=cancel).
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
  public
    constructor Create(AOwner: TComponent); override;
  end;

  /// <summary>
  ///   Grid column filter popup.
  /// </summary>
  TGridFilterPopup = class
  private
    FContent: TGridFilterContent;
    FFooter: TGridFilterFooter;
    FPopup: TPopupControl;
    FCommand: Integer;
    FCommandSpot: TPoint;
    FOnCommand: TFilterCommandEvent;

    /// <summary>Scales a logical value at 96 DPI up to the current screen scale.</summary>
    /// <param name="AValue">Value at 96 DPI.</param>
    /// <returns>Pixel value at the current DPI.</returns>
    function  Sc(AValue: Integer): Integer;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Shows the filter popup.</summary>
    /// <remarks>
    ///   Warning: if <c>ATruncated</c> is True, the list was cut at the upper limit — the search hint text is
    ///   changed to say so. If it were cut silently, the user would look for a missing value and think "the filter
    ///   is broken".
    /// </remarks>
    procedure Show(ACol: Integer; const AValues, AExcluded: TArray<string>;
      AScreenX, AScreenY: Integer;
      AOnApply: TFilterApplyEvent; AOnClear: TFilterClearEvent;
      ATruncated: Boolean = False);

    /// <summary>The list. Set commands, the empty-value text and the search mode here before showing.</summary>
    property Content: TGridFilterContent read FContent;
    /// <summary>Top left (screen coordinates) of the line the picked command was on.</summary>
    property CommandSpot: TPoint read FCommandSpot;
    /// <summary>Receives the number of the picked command after the popup closes.</summary>
    property OnCommand: TFilterCommandEvent read FOnCommand write FOnCommand;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Style;
{$ENDREGION}

const
  { 96DPI 기준 논리값. }
  FOOTER_H_96 = 36;
  POPUP_W_96  = 250;

{$REGION 'TGridFilterContent'}


function TGridFilterContent.PreferredListHeight(AMaxItems: Integer): Integer;
begin
  { 검색바 + '모두 선택' 한 줄 + 항목들. 전부 같은 Sc 를 지나므로 배율이 어긋나지 않는다. }
  Result := ListTopY +
    Min(VisibleItemCount, AMaxItems) * Sc(ITEM_H_96);
  { 가지를 펼칠 자리 }
  if FPlaces <> nil then
    Result := ListTopY + AMaxItems * Sc(ITEM_H_96);
end;

constructor TGridFilterContent.Create(AOwner: TComponent);
begin
  inherited;

  FItems := TList<TFilterItem>.Create;
  FTopItem := 0;
  FHoverItem := -1;
  FSearchText := '';
  FAllChecked := True;
  FMenuCommand := -1;
  Width := Sc(POPUP_W_96);
  Height := 300;
  TabStop := True;
end;

destructor TGridFilterContent.Destroy;
begin
  FItems.Free;

  inherited;
end;

function TGridFilterContent.WantKeys: TWantKeys;
begin
  Result := inherited WantKeys + [wkArrows, wkEnter, wkEscape];
end;

function TGridFilterContent.HeadHeight: Integer;
begin
  Result := if FCommands = nil then 0 else Length(FCommands) * Sc(ITEM_H_96) + Sc(GAP_96);
end;

procedure TGridFilterContent.ClosePopup;
begin
  if Parent is TPopupControl then
    TPopupControl(Parent).ClosePopup
  else
  if (Parent <> nil) and (Parent.Parent is TPopupControl) then
    TPopupControl(Parent.Parent).ClosePopup;
end;

procedure TGridFilterContent.DoCommand(ACommand: Integer);
begin
  if Assigned(FOnCommand) then
    FOnCommand(ACommand);
  ClosePopup;
end;

procedure TGridFilterContent.StepItem(AStep: Integer);
begin
  { 위에서 아래로: 명령, "모두 선택", 보이는 항목 }
  var Places: TArray<Integer> := nil;
  for var I := 0 to High(FCommands) do
    Places := Places + [FIRST_COMMAND - I];
  Places := Places + [ALL_ITEMS];
  var FirstItem := Length(Places);
  for var I := 0 to FItems.Count - 1 do
    if IsListed(I) then
      Places := Places + [I];

  var At := -1;
  if FIsKeyed then
    for var I := 0 to High(Places) do
      if Places[I] = FHoverItem then
        At := I;
  At := if At < 0 then (if AStep > 0 then 0 else High(Places)) else EnsureRange(At + AStep, 0, High(Places));
  FIsKeyed := True;
  FHoverItem := Places[At];
  ChangeHotPart(if FHoverItem >= 0 then FHoverItem else -1);
  if At >= FirstItem then
    FTopItem := EnsureRange(FTopItem, At - FirstItem - Max(1, MaxVisibleItems) + 1, At - FirstItem);
  Invalidate;
end;

procedure TGridFilterContent.DoApply;
begin
  if FSearchChooses then
  begin
    { 찾은 것만 고른 것이다 }
    var HasAny := False;
    for var I := 0 to FItems.Count - 1 do
    begin
      var Item := FItems[I];
      Item.Checked := Item.Checked and Item.Visible;
      HasAny := HasAny or Item.Checked and not Item.IsGroup;
      FItems[I] := Item;
    end;
    if not HasAny then
    begin
      Invalidate;
      Exit;
    end;
  end;

  var LExcluded := TList<string>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      if not FItems[I].Checked and not FItems[I].IsGroup then
        LExcluded.Add(FItems[I].Value);
    end;

    if Assigned(FOnApply) then
      FOnApply(FColIndex, LExcluded.ToArray);
  finally
    LExcluded.Free;
  end;

  if Parent is TPopupControl then
    TPopupControl(Parent).ClosePopup
  else
  if (Parent <> nil) and (Parent.Parent is TPopupControl) then
    TPopupControl(Parent.Parent).ClosePopup;
end;

procedure TGridFilterContent.DoClear;
begin
  if Assigned(FOnClear) then
    FOnClear(FColIndex);

  if Parent is TPopupControl then
    TPopupControl(Parent).ClosePopup
  else
  if (Parent <> nil) and (Parent.Parent is TPopupControl) then
    TPopupControl(Parent.Parent).ClosePopup;
end;

function TGridFilterContent.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := True;
  var LMaxTop := Max(0, VisibleItemCount - MaxVisibleItems);
  if AWheelDelta > 0 then
    FTopItem := Max(0, FTopItem - 3)
  else
    FTopItem := Min(LMaxTop, FTopItem + 3);

  Invalidate;
end;

function TGridFilterContent.ListTopY: Integer;
begin
  Result := HeadHeight + Sc(SEARCH_H_96) + Sc(ITEM_H_96);
end;

function TGridFilterContent.ItemAtY(AY: Integer): Integer;
begin
  Result := -1;

  if AY < Length(FCommands) * Sc(ITEM_H_96) then
    Exit(if AY < 0 then -1 else FIRST_COMMAND - AY div Sc(ITEM_H_96));

  if (AY >= HeadHeight + Sc(SEARCH_H_96)) and (AY < ListTopY) then
    Exit(ALL_ITEMS);

  var LY := ListTopY;
  var LIdx := 0;
  for var I := 0 to FItems.Count - 1 do
  begin
    if not IsListed(I) then
      Continue;

    if LIdx >= FTopItem then
    begin
      if (AY >= LY) and (AY < LY + Sc(ITEM_H_96)) then
        Exit(I);
      Inc(LY, Sc(ITEM_H_96));
      if LY >= ClientHeight then
        Break;
    end;
    Inc(LIdx);
  end;
end;

procedure TGridFilterContent.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if AKey = VK_ESCAPE then
  begin
    if Parent is TPopupControl then
      TPopupControl(Parent).ClosePopup
    else
    if (Parent <> nil) and (Parent.Parent is TPopupControl) then
      TPopupControl(Parent.Parent).ClosePopup;
  end
  else
  if AKey = VK_RETURN then
  begin
    if FIsKeyed and (FHoverItem <= FIRST_COMMAND) then
      DoCommand(FIRST_COMMAND - FHoverItem)
    else
      DoApply;
  end
  else
  if (AKey = VK_DOWN) or (AKey = VK_UP) then
    StepItem(if AKey = VK_DOWN then 1 else -1)
  else
  if (FPlaces <> nil) and ((AKey = VK_LEFT) or (AKey = VK_RIGHT)) then
    StepLevel(AKey = VK_RIGHT);
end;

function TGridFilterContent.ListHeight: Integer;
begin
  Result := ClientHeight - ListTopY;
end;

procedure TGridFilterContent.LoadValues(ACol: Integer; const AValues: TArray<string>; const AExcluded: TArray<string>);
begin
  FColIndex := ACol;
  FItems.Clear;
  FTopItem := 0;
  FSearchText := '';
  FIsKeyed := False;
  FHoverItem := -1;

  var LBranches: TArray<string> := nil;
  var LExSet := TDictionary<string, Boolean>.Create;
  try
    for var I := 0 to High(AExcluded) do
      LExSet.AddOrSetValue(AExcluded[I], True);

    for var I := 0 to High(AValues) do
    begin
      var LItem := Default(TFilterItem);
      LItem.Value := AValues[I];
      if LItem.Value = '' then
        LItem.DisplayText := if FEmptyText = '' then '(empty)' else FEmptyText
      else
        LItem.DisplayText := LItem.Value;
      LItem.Checked := not LExSet.ContainsKey(LItem.Value);
      LItem.WasChecked := LItem.Checked;
      LItem.Visible := True;
      if I < Length(FPlaces) then
      begin
        AddBranches(FPlaces[I], LBranches);
        LItem.Level := Length(FPlaces[I].Branches);
        LItem.SearchText := FPlaces[I].SearchText;
        for var LBranch in FPlaces[I].Branches do
          LItem.SearchText := LItem.SearchText + #10 + LBranch;
        if FPlaces[I].Caption <> '' then
          LItem.DisplayText := FPlaces[I].Caption;
      end;
      FItems.Add(LItem);
    end;
  finally
    LExSet.Free;
  end;

  FoldItems;
  UpdateGroups;
  UpdateAllCheckedState;
  Invalidate;
end;

function TGridFilterContent.MaxVisibleItems: Integer;
begin
  Result := ListHeight div Sc(ITEM_H_96);
end;

procedure TGridFilterContent.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
    Exit;

  var LIdx := ItemAtY(AY);
  if LIdx <= FIRST_COMMAND then
    DoCommand(FIRST_COMMAND - LIdx)
  else
  if LIdx = ALL_ITEMS then
    ToggleAll
  else
  if LIdx >= 0 then
  begin
    { 체크 상자 왼쪽은 펼치는 자리다 }
    if FItems[LIdx].IsGroup and (AX < CheckLeft(LIdx) - Sc(2)) then
      OpenGroup(LIdx, not FItems[LIdx].IsOpen)
    else
      ToggleItem(LIdx);
  end;
end;

procedure TGridFilterContent.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIdx := ItemAtY(AY);
  if LIdx <> FHoverItem then
  begin
    FHoverItem := LIdx;
    FIsKeyed := False;
    ChangeHotPart(if LIdx <= FIRST_COMMAND then -1 else LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TGridFilterContent.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LD := ACanvas;

  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. 부분(part) 스타일은 항목 루프
    밖에서 1회만 해석(핫패스). 외곽 테두리는 3변(좌/상/우) 분할선이라 box 정책 밖 — 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    LD.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    LD.Clear(Theme('bg'));
  end;

  var LTextColor: TColor;
  ResolveStyleColor(LStyle.Fg, Theme('text'), LTextColor);
  var LBorderColor: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderColor);

  var LPlaceholderStyle := ResolvedPartStyle('placeholder', ssNormal);
  var LDimColor: TColor;
  ResolveStyleColor(LPlaceholderStyle.Fg, Theme('text.secondary'), LDimColor);

  var LCheckStyle := ResolvedPartStyle('check', ssNormal);
  var LAccent: TColor;
  ResolveStyleColor(LCheckStyle.Bg, Theme('accent'), LAccent);

  var LItemHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LItemHoverStyle.Bg, Theme('bg.tertiary'), LHoverBg);

  var LSearchStyle := ResolvedPartStyle('search', ssNormal);
  var LSearchBg: TColor;
  ResolveStyleColor(LSearchStyle.Bg, Theme('bg.input'), LSearchBg);

  { 명령 }
  if FCommands <> nil then
  begin
    LD.SetFont(Font.Name, Font.Size);
    for var I := 0 to High(FCommands) do
    begin
      var LRow := Rect(0, I * Sc(ITEM_H_96), Width, (I + 1) * Sc(ITEM_H_96));
      if FHoverItem = FIRST_COMMAND - I then
        LD.FillRect(LRow, LHoverBg);
      { 하위 메뉴가 있으면 모두 체크 표시 자리만큼 들인다 }
      var LLeft := Sc(PAD_96) + (if FMenuCommand < 0 then 0 else Sc(CHECK_SIZE_96) + 6);
      LD.DrawText(FCommands[I], LLeft, LRow.Top + 4, LTextColor);
      if I = FMenuCommand then
      begin
        var LMiddle := LRow.Top + Sc(ITEM_H_96) div 2;
        PaintArrow(LD, Width - Sc(PAD_96) - Sc(4), LMiddle, False, LTextColor);
        if FIsMenuChecked then
        begin
          var LMark := Sc(PAD_96);
          LD.DrawLine(LMark + Sc(1), LMiddle, LMark + Sc(4), LMiddle + Sc(3), LTextColor, 1.0, 2);
          LD.DrawLine(LMark + Sc(4), LMiddle + Sc(3), LMark + Sc(10), LMiddle - Sc(4), LTextColor, 1.0, 2);
        end;
      end;
    end;
    LD.DrawHLine(0, Width, HeadHeight - Sc(GAP_96) div 2, LBorderColor, 0.5);
  end;

  { 검색바 }
  LD.FillRoundRect(Rect(Sc(PAD_96), HeadHeight + 4, Width - Sc(PAD_96), HeadHeight + Sc(SEARCH_H_96) - 2), 3, LSearchBg);
  LD.DrawRoundRectOutline(Rect(Sc(PAD_96), HeadHeight + 4, Width - Sc(PAD_96), HeadHeight + Sc(SEARCH_H_96) - 2), 3, LBorderColor, 1.0, 1);

  LD.SetFont(Font.Name, Font.Size);
  if FSearchText <> '' then
    LD.DrawText(FSearchText, Sc(PAD_96) + 6, HeadHeight + 7, LTextColor)
  else
  if FTruncated then
    { 주의: 잘렸다는 사실을 <b>손이 가는 자리</b>에 적는다 — 목록만 짧게 보여 주면
      사용자는 없는 값을 찾다가 필터가 고장났다고 여긴다. }
    LD.DrawText(SLangDef('grid.filter.toomany', '값이 너무 많습니다 — 검색하세요'),
      Sc(PAD_96) + 6, HeadHeight + 7, LDimColor)
  else
    LD.DrawText(SLangDef('grid.filter.search', '검색...'), Sc(PAD_96) + 6, HeadHeight + 7, LDimColor);

  { 구분선 }
  LD.DrawHLine(0, Width, HeadHeight + Sc(SEARCH_H_96), LBorderColor, 0.5);

  { "모두 선택" 행 }
  var LY := HeadHeight + Sc(SEARCH_H_96);
  if FHoverItem = ALL_ITEMS then
    LD.FillRect(Rect(0, LY, Width, LY + Sc(ITEM_H_96)), LHoverBg);

  var LCheckX := Sc(PAD_96);
  var LCheckY := LY + (Sc(ITEM_H_96) - Sc(CHECK_SIZE_96)) div 2;
  PaintCheck(LD, LCheckX, LCheckY, FAllChecked, LAccent, LBorderColor);

  LD.SetFont(Font.Name, Font.Size);
  LD.DrawText(SLangDef('grid.filter.select_all', '(모두 선택)'), LCheckX + Sc(CHECK_SIZE_96) + 6, LY + 4, LTextColor);

  LD.DrawHLine(0, Width, LY + Sc(ITEM_H_96), LBorderColor, 0.3);

  { 값 목록 }
  LY := ListTopY;
  var LVisIdx := 0;

  for var I := 0 to FItems.Count - 1 do
  begin
    if not IsListed(I) then
      Continue;

    if LVisIdx >= FTopItem then
    begin
      if LY + Sc(ITEM_H_96) > ClientHeight then
        Break;

      { hover 배경은 진행률만큼 차오르고 빠진다. }
      var LHoverT := PartHoverAlpha(I);
      if LHoverT > 0.001 then
      begin
        LD.FillRect(Rect(0, LY, Width, LY + Sc(ITEM_H_96)), LHoverBg, LHoverT);
      end;

      LCheckY := LY + (Sc(ITEM_H_96) - Sc(CHECK_SIZE_96)) div 2;
      LCheckX := CheckLeft(I);
      PaintCheck(LD, LCheckX, LCheckY, FItems[I].Checked, LAccent, LBorderColor);
      if FItems[I].IsGroup then
      begin
        PaintArrow(LD, LCheckX - Sc(9), LY + Sc(ITEM_H_96) div 2, FItems[I].IsOpen, LDimColor);
        if FItems[I].IsMixed then
          LD.FillRect(Rect(LCheckX + Sc(3), LCheckY + Sc(3), LCheckX + Sc(CHECK_SIZE_96 - 3), LCheckY + Sc(CHECK_SIZE_96 - 3)), LAccent);
      end;

      var LDisplayText := FItems[I].DisplayText;
      if Length(LDisplayText) > 35 then
        LDisplayText := Copy(LDisplayText, 1, 35) + '...';

      LD.SetFont(Font.Name, Font.Size);
      if (FItems[I].Value = '') and not FItems[I].IsGroup then
        LD.DrawText(LDisplayText, LCheckX + Sc(CHECK_SIZE_96) + 6, LY + 4, LDimColor)
      else
        LD.DrawText(LDisplayText, LCheckX + Sc(CHECK_SIZE_96) + 6, LY + 4, LTextColor);

      Inc(LY, Sc(ITEM_H_96));
    end;

    Inc(LVisIdx);
  end;

  { 테두리 (좌/상/우만 — 하단은 푸터가 담당) }
  LD.DrawLine(0, 0, Width - 1, 0, LBorderColor, 1.0, 1);
  LD.DrawLine(0, 0, 0, ClientHeight, LBorderColor, 1.0, 1);
  LD.DrawLine(Width - 1, 0, Width - 1, ClientHeight, LBorderColor, 1.0, 1);
end;

procedure TGridFilterContent.PaintCheck(AD2D: TD2DCanvas; AX, AY: Integer; AChecked: Boolean; AAccent, ABorder: TColor);
begin
  if AChecked then
  begin
    AD2D.FillRoundRect(Rect(AX, AY, AX + Sc(CHECK_SIZE_96), AY + Sc(CHECK_SIZE_96)), 2, AAccent);
    { 체크마크 — V }
    AD2D.DrawLine(AX + 2, AY + Sc(CHECK_SIZE_96) div 2,
                  AX + Sc(CHECK_SIZE_96) div 2 - 1, AY + Sc(CHECK_SIZE_96) - 3, $FFFFFF, 1.0, 2);
    AD2D.DrawLine(AX + Sc(CHECK_SIZE_96) div 2 - 1, AY + Sc(CHECK_SIZE_96) - 3,
                  AX + Sc(CHECK_SIZE_96) - 2, AY + 2, $FFFFFF, 1.0, 2);
  end
  else
  begin
    AD2D.DrawRoundRectOutline(Rect(AX, AY, AX + Sc(CHECK_SIZE_96), AY + Sc(CHECK_SIZE_96)), 2, ABorder, 1.0, 1);
  end;
end;

function TGridFilterContent.IsListed(AIndex: Integer): Boolean;
begin
  Result := FItems[AIndex].Visible and not FItems[AIndex].IsFolded;
end;

function TGridFilterContent.CheckLeft(AIndex: Integer): Integer;
const
  LEVEL_W_96 = 16;
begin
  Result := Sc(PAD_96);
  if FPlaces <> nil then
    Inc(Result, (FItems[AIndex].Level + 1) * Sc(LEVEL_W_96));
end;

procedure TGridFilterContent.PaintArrow(ACanvas: TD2DCanvas; AX, AY: Integer; AIsDown: Boolean; AColor: TColor);
begin
  var LHalf := Sc(3);
  var LDeep := Sc(2);
  if AIsDown then
  begin
    ACanvas.DrawLine(AX - LHalf, AY - LDeep, AX, AY + LDeep, AColor, 1.0, 1);
    ACanvas.DrawLine(AX, AY + LDeep, AX + LHalf, AY - LDeep, AColor, 1.0, 1);
  end
  else
  begin
    ACanvas.DrawLine(AX - LDeep, AY - LHalf, AX + LDeep, AY, AColor, 1.0, 1);
    ACanvas.DrawLine(AX + LDeep, AY, AX - LDeep, AY + LHalf, AColor, 1.0, 1);
  end;
end;

{ 앞 값과 달라지는 데부터 가지를 새로 놓는다 }
procedure TGridFilterContent.AddBranches(const APlace: TFilterPlace; var AOpen: TArray<string>);
begin
  var LSame := 0;
  while (LSame < Length(AOpen)) and (LSame < Length(APlace.Branches)) and (AOpen[LSame] = APlace.Branches[LSame]) do
    Inc(LSame);
  for var I := LSame to High(APlace.Branches) do
  begin
    var LGroup := Default(TFilterItem);
    LGroup.DisplayText := APlace.Branches[I];
    LGroup.Level := I;
    LGroup.IsGroup := True;
    LGroup.Visible := True;
    FItems.Add(LGroup);
  end;
  AOpen := APlace.Branches;
end;

procedure TGridFilterContent.FoldItems;
begin
  if FPlaces = nil then
    Exit;
  { 이 깊이보다 깊은 것은 접혀 있다 }
  var LClosed := MaxInt;
  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];
    if LItem.Level <= LClosed then
      LClosed := MaxInt;
    LItem.IsFolded := LItem.Level > LClosed;
    if LItem.IsGroup and not LItem.IsOpen and not LItem.IsFolded then
      LClosed := LItem.Level;
    FItems[I] := LItem;
  end;
  FTopItem := EnsureRange(FTopItem, 0, Max(0, VisibleItemCount - Max(1, MaxVisibleItems)));
end;

{ 가지의 체크와 검색 결과는 그 아래 값들에서 나온다 }
procedure TGridFilterContent.UpdateGroups;
begin
  if FPlaces = nil then
    Exit;
  { 깊이마다 아래에서 모은 것: 찾아진 것, 켜진 것, 꺼진 것 }
  var LFound: TArray<Integer>;
  var LOn: TArray<Integer>;
  SetLength(LFound, 16);
  SetLength(LOn, 16);
  for var I := FItems.Count - 1 downto 0 do
  begin
    var LItem := FItems[I];
    if not LItem.IsGroup then
    begin
      if LItem.Visible then
        for var J := 0 to LItem.Level - 1 do
        begin
          Inc(LFound[J]);
          Inc(LOn[J], Ord(LItem.Checked));
        end;
      Continue;
    end;
    var LCount := LFound[LItem.Level];
    LItem.Visible := LCount > 0;
    LItem.Checked := (LCount > 0) and (LOn[LItem.Level] = LCount);
    LItem.IsMixed := (LOn[LItem.Level] > 0) and not LItem.Checked;
    LFound[LItem.Level] := 0;
    LOn[LItem.Level] := 0;
    FItems[I] := LItem;
  end;
end;

procedure TGridFilterContent.OpenGroup(AIndex: Integer; AIsOpen: Boolean);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) or not FItems[AIndex].IsGroup or (FItems[AIndex].IsOpen = AIsOpen) then
    Exit;
  var LItem := FItems[AIndex];
  LItem.IsOpen := AIsOpen;
  FItems[AIndex] := LItem;
  FoldItems;
  Invalidate;
end;

procedure TGridFilterContent.StepLevel(AIsInto: Boolean);
begin
  if not FIsKeyed or (FHoverItem < 0) or (FHoverItem >= FItems.Count) then
    Exit;
  var LItem := FItems[FHoverItem];
  if AIsInto then
  begin
    if LItem.IsGroup and LItem.IsOpen then
      StepItem(1)
    else
      OpenGroup(FHoverItem, True);
    Exit;
  end;
  if LItem.IsGroup and LItem.IsOpen then
  begin
    OpenGroup(FHoverItem, False);
    Exit;
  end;
  { 위 가지로 }
  var LSteps := 0;
  for var I := FHoverItem - 1 downto 0 do
  begin
    if IsListed(I) then
      Inc(LSteps);
    if FItems[I].Level < LItem.Level then
    begin
      StepItem(-LSteps);
      Exit;
    end;
  end;
end;

procedure TGridFilterContent.ToggleAll;
begin
  FAllChecked := not FAllChecked;
  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];
    if LItem.Visible then
      LItem.Checked := FAllChecked;
    if FSearchText = '' then
      LItem.WasChecked := LItem.Checked;
    FItems[I] := LItem;
  end;

  UpdateGroups;
  Invalidate;
end;

procedure TGridFilterContent.ToggleItem(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
    Exit;

  var LItem := FItems[AIndex];
  LItem.Checked := not LItem.Checked;
  if FSearchText = '' then
    LItem.WasChecked := LItem.Checked;
  FItems[AIndex] := LItem;
  if LItem.IsGroup then
    for var I := AIndex + 1 to FItems.Count - 1 do
    begin
      var LInside := FItems[I];
      if LInside.Level <= LItem.Level then
        Break;
      if not LInside.Visible then
        Continue;
      LInside.Checked := LItem.Checked;
      if FSearchText = '' then
        LInside.WasChecked := LInside.Checked;
      FItems[I] := LInside;
    end;
  UpdateGroups;
  UpdateAllCheckedState;
  Invalidate;
end;

procedure TGridFilterContent.UpdateAllCheckedState;
begin
  FAllChecked := True;
  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Visible and not FItems[I].Checked then
    begin
      FAllChecked := False;
      Break;
    end;
  end;
end;

procedure TGridFilterContent.UpdateFilter;
begin
  var LLower := LowerCase(FSearchText);
  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];
    if LLower = '' then
      LItem.Visible := True
    else
      LItem.Visible := (Pos(LLower, LowerCase(LItem.DisplayText)) > 0) or (LItem.SearchText <> '') and (Pos(LLower, LowerCase(LItem.SearchText)) > 0);
    { 찾은 것은 펼쳐 보인다 }
    if LItem.IsGroup then
      LItem.IsOpen := LLower <> '';
    if FSearchChooses then
      LItem.Checked := if LLower = '' then LItem.WasChecked else LItem.Visible;
    FItems[I] := LItem;
  end;

  FTopItem := 0;
  UpdateGroups;
  FoldItems;
  UpdateAllCheckedState;
  Invalidate;
end;

function TGridFilterContent.VisibleItemCount: Integer;
begin
  Result := 0;

  for var I := 0 to FItems.Count - 1 do
    if IsListed(I) then
      Inc(Result);
end;

procedure TGridFilterContent.WMChar(var AMsg: TWMChar);
begin
  var LCh := Char(AMsg.CharCode);
  if LCh = #8 then
  begin
    if FSearchText <> '' then
    begin
      Delete(FSearchText, Length(FSearchText), 1);
      UpdateFilter;
    end;
  end
  else
  if FIsKeyed and (LCh = ' ') then
  begin
    if FHoverItem <= FIRST_COMMAND then
      DoCommand(FIRST_COMMAND - FHoverItem)
    else
    if FHoverItem = ALL_ITEMS then
      ToggleAll
    else
      ToggleItem(FHoverItem);
  end
  else
  if LCh >= ' ' then
  begin
    FSearchText := FSearchText + LCh;
    UpdateFilter;
  end;
end;

function TGridFilterContent.UIARole: TUIARole;
begin
  Result := urList;
end;

function TGridFilterContent.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TGridFilterContent.UIAValue: string;
begin
  Result := '';
end;

function TGridFilterContent.UIAPatterns: TUIAPatterns;
begin
  // 체크리스트 컨테이너 — 체크된 항목이 곧 선택으로 노출된다.
  Result := [upSelection];
end;

function TGridFilterContent.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TGridFilterContent.UIAInvoke;
begin
  // 리스트 루트는 Invoke 대상 아님(no-op).
end;

function TGridFilterContent.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TGridFilterContent.UIAToggle;
begin
  // no-op.
end;

function TGridFilterContent.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TGridFilterContent.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TGridFilterContent.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  // Paint 의 뷰포트 레이아웃(검색바 + "모두 선택" 행 아래에서 시작, FTopItem 스크롤)과
  // 동일하게 화면상 보이는 필터 값 항목만 노출한다.
  Result := nil;
  if (FItems.Count = 0) and (FCommands = nil) then
  begin
    Exit;
  end;

  { 주의: 값이 적으면 <b>전부</b> 낸다 — 필터 목록에서 스크롤 밖을 빼면 스크린리더
    사용자가 <b>화면에 걸친 몇 개만</b> 고를 수 있고, 에이전트가 "○○ 를 체크해"
    하면 스크롤 위치에 따라 성공/실패한다. 검색으로 걸러진 것(Visible=False)은
    수와 무관하게 언제나 뺀다 — 그건 뷰포트가 아니라 <b>논리적 가시성</b>이다. }
  var LEmitAll := UIAEmitAll(FItems.Count);

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to High(FCommands) do
    begin
      var LCommand := Default(TUIAElement);
      LCommand.Id := FIRST_COMMAND - I;
      LCommand.Role := urButton;
      LCommand.Name := FCommands[I];
      LCommand.Bounds := TRect.Create(ClientToScreen(Point(0, I * Sc(ITEM_H_96))), ClientToScreen(Point(Width, (I + 1) * Sc(ITEM_H_96))));
      LCommand.Patterns := [upInvoke];
      LCommand.Row := -1;
      LCommand.Col := -1;
      LCommand.Enabled := True;
      LCommand.Level := -1;
      LCommand.ParentId := -1;
      LList.Add(LCommand);
    end;

    var LY := ListTopY;
    var LVisIdx := 0;
    for var I := 0 to FItems.Count - 1 do
    begin
      if not IsListed(I) then
      begin
        Continue;
      end;

      if LEmitAll or (LVisIdx >= FTopItem) then
      begin
        if not LEmitAll and (LY + Sc(ITEM_H_96) > ClientHeight) then
        begin
          Break;
        end;

        var LClientRect := Rect(0, LY, Width, LY + Sc(ITEM_H_96));
        var LTopLeft := ClientToScreen(LClientRect.TopLeft);
        var LBotRight := ClientToScreen(LClientRect.BottomRight);

        var LElement := Default(TUIAElement);
        LElement.Id := I;
        LElement.Role := urCheckBox;
        LElement.Name := FItems[I].DisplayText;
        LElement.Value := '';
        LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
        LElement.Patterns := [upSelectionItem, upToggle];
        LElement.Row := -1;
        LElement.Col := -1;
        LElement.Selected := FItems[I].Checked;
        LElement.Checked := FItems[I].Checked;
        LElement.Enabled := True;
        LElement.Level := -1;
        LElement.ParentId := -1;
        if FPlaces <> nil then
          LElement.Level := FItems[I].Level + 1;
        if FItems[I].IsGroup then
        begin
          LElement.Patterns := LElement.Patterns + [upExpandCollapse];
          LElement.Expandable := True;
          LElement.Expanded := FItems[I].IsOpen;
        end;

        LList.Add(LElement);

        Inc(LY, Sc(ITEM_H_96));
      end;

      Inc(LVisIdx);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TGridFilterContent.UIAElementInvoke(const AId: Integer);
begin
  if AId <= FIRST_COMMAND then
  begin
    DoCommand(FIRST_COMMAND - AId);
    Exit;
  end;

  // 항목 활성화 = 체크 전환(체크박스 항목).
  ToggleItem(AId);
end;

procedure TGridFilterContent.UIAElementSelect(const AId: Integer);
begin
  // 항목 선택 = 체크 전환.
  ToggleItem(AId);
end;

procedure TGridFilterContent.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 가지만 펼치고 접는다.
  OpenGroup(AId, AExpand);
end;

function TGridFilterContent.UIASelected: Boolean;
begin
  // 리스트 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TGridFilterContent.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TGridFilterContent.UIAElementToggle(const AId: Integer);
begin
  // 항목 체크 전환(마우스 클릭과 동일 경로).
  ToggleItem(AId);
end;

function TGridFilterContent.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TGridFilterContent.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TGridFilterContent.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TGridFilterContent.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TGridFilterFooter'}


constructor TGridFilterFooter.Create(AOwner: TComponent);
begin
  inherited;

  FHoverBtn := 0;
  Height := Sc(FOOTER_H_96);
  Align := alBottom;
end;

function TGridFilterFooter.BtnCaption(ABtn: Integer): string;
begin
  case ABtn of
    1:
      Result := SLangDef('grid.filter.clear', '초기화');
    2:
      Result := SLangDef('grid.filter.apply', '적용');
    3:
      Result := SLangDef('grid.filter.cancel', '취소');
  else
    Result := '';
  end;
end;

function TGridFilterFooter.BtnWidth(ABtn: Integer): Integer;
begin
  Result := MeasureTextWidth(BtnCaption(ABtn)) + Sc(PAD_96) * 2;

  var LMin := Sc(BTN_W_96);
  if Result < LMin then
  begin
    Result := LMin;
  end;
end;

function TGridFilterFooter.BtnAtX(AX: Integer): Integer;
begin
  Result := 0;
  for var I := 1 to 3 do
  begin
    var LR := BtnRect(I);
    if (AX >= LR.Left) and (AX < LR.Right) then
    begin
      Exit(I);
    end;
  end;
end;

function TGridFilterFooter.BtnRect(ABtn: Integer): TRect;
begin
  { 주의: <b>단추 자리를 여기 하나로 모은다.</b> 같은 산식을 맞히기·그리기에 따로 두면
    하나라도 어긋날 때 <b>보이는 자리와 눌리는 자리가 달라진다</b>.
    배치는 대화상자 단추 줄(TDialogFooter)과 같은 규칙이다 — 닫지 않는 보조 동작(초기화)은 왼쪽 끝,
    닫는 단추는 오른쪽에 「적용 · 취소」 차례로 두고 취소가 맨 끝이다. }
  var LBtnY := (Sc(FOOTER_H_96) - Sc(BTN_H_96)) div 2;
  var LBottom := LBtnY + Sc(BTN_H_96);
  var LPad := Sc(PAD_96);
  case ABtn of
    1:
      begin
        Result := Rect(LPad, LBtnY, LPad + BtnWidth(1), LBottom);
      end;

    3:
      begin
        Result := Rect(Width - LPad - BtnWidth(3), LBtnY, Width - LPad, LBottom);
      end;

    2:
      begin
        var LRight := Width - LPad - BtnWidth(3) - Sc(GAP_96);
        Result := Rect(LRight - BtnWidth(2), LBtnY, LRight, LBottom);
      end;
  else
    Result := TRect.Empty;
  end;
end;

procedure TGridFilterFooter.DoCancel;
begin
  { 취소: 아무것도 안 하고 닫기 }
  if Parent is TPopupControl then
    TPopupControl(Parent).ClosePopup
  else
  if (Parent <> nil) and (Parent.Parent is TPopupControl) then
    TPopupControl(Parent.Parent).ClosePopup;
end;

procedure TGridFilterFooter.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
    Exit;

  if FContent <> nil then
  begin
    var LBtn := BtnAtX(AX);
    if LBtn = 2 then
      FContent.DoApply
    else
    if LBtn = 1 then
      FContent.DoClear
    else
    if LBtn = 3 then
      DoCancel;
  end;
end;

procedure TGridFilterFooter.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LBtn := BtnAtX(AX);
  if LBtn <> FHoverBtn then
  begin
    FHoverBtn := LBtn;
    Invalidate;
  end;
end;

procedure TGridFilterFooter.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LD := ACanvas;

  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. 버튼(부분) 스타일은 1회만
    해석한다(핫패스 아님 — 버튼 3개 고정). 외곽 테두리는 3변 분할선이라 box 정책 밖 — 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    LD.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    LD.Clear(Theme('bg'));
  end;

  var LBorderColor: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderColor);
  var LTextColor: TColor;
  ResolveStyleColor(LStyle.Fg, Theme('text'), LTextColor);

  var LPrimaryStyle := ResolvedPartStyle('primary', ssNormal);
  var LAccent: TColor;
  ResolveStyleColor(LPrimaryStyle.Bg, Theme('accent'), LAccent);
  var LPrimaryHoverStyle := ResolvedPartStyle('primary', ssHover);
  var LAccentHover: TColor;
  ResolveStyleColor(LPrimaryHoverStyle.Bg, Theme('accent.hover'), LAccentHover);

  var LSecondaryStyle := ResolvedPartStyle('secondary', ssNormal);
  var LButtonBg: TColor;
  ResolveStyleColor(LSecondaryStyle.Bg, Theme('button.bg'), LButtonBg);
  var LSecondaryHoverStyle := ResolvedPartStyle('secondary', ssHover);
  var LButtonHoverBg: TColor;
  ResolveStyleColor(LSecondaryHoverStyle.Bg, Theme('button.hover'), LButtonHoverBg);

  { 상단 구분선 }
  LD.DrawHLine(0, Width, 0, LBorderColor, 0.5);

  { 주의: 자리는 BtnRect 하나에서 나온다 — 맞히기와 같은 값을 쓴다. }
  LD.SetFont(Font.Name, Font.Size);

  for var LBtn := 1 to 3 do
  begin
    var LR := BtnRect(LBtn);

    var LBg := LButtonBg;
    var LFg := LTextColor;
    if LBtn = 2 then
    begin
      LBg := LAccent;
      LFg := Theme('text.inverse');   { 강조면 위 글자 — 흰색을 박지 않는다 }
    end;

    if FHoverBtn = LBtn then
    begin
      if LBtn = 2 then
      begin
        LBg := LAccentHover;
      end
      else
      begin
        LBg := LButtonHoverBg;
      end;
    end;

    LD.FillRoundRect(LR, Sc(3), LBg);
    LD.DrawTextRect(LR, BtnCaption(LBtn), taCenter, LFg);
  end;

  { 테두리 (좌/하/우) 와 위 구분선 — 구분선이 없으면 단추 줄이 바로 위 목록 항목에 붙어 보인다. }
  LD.DrawLine(0, 0, Width, 0, LBorderColor, 1.0, 1);
  LD.DrawLine(0, 0, 0, Sc(FOOTER_H_96), LBorderColor, 1.0, 1);
  LD.DrawLine(Width - 1, 0, Width - 1, Sc(FOOTER_H_96), LBorderColor, 1.0, 1);
  LD.DrawLine(0, Sc(FOOTER_H_96) - 1, Width, Sc(FOOTER_H_96) - 1, LBorderColor, 1.0, 1);
end;

function TGridFilterFooter.UIARole: TUIARole;
begin
  Result := urPane;
end;

function TGridFilterFooter.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TGridFilterFooter.UIAValue: string;
begin
  Result := '';
end;

function TGridFilterFooter.UIAPatterns: TUIAPatterns;
begin
  // 버튼 3종은 UIAElements 로 개별 노출(Invoke) — 루트 자체는 패턴 없음.
  Result := [];
end;

function TGridFilterFooter.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TGridFilterFooter.UIAInvoke;
begin
  // 루트(푸터)는 Invoke 대상 아님(no-op) — 버튼은 UIAElementInvoke 경유.
end;

function TGridFilterFooter.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TGridFilterFooter.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TGridFilterFooter.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TGridFilterFooter.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function TGridFilterFooter.UIAElements: TUIAElements;
begin
  // 버튼 3종을 직접렌더 논리 요소로 노출(Id 는 BtnAtX/BtnRect 와 동일 체계: 1=초기화, 2=적용, 3=취소).
  SetLength(Result, 3);

  var LNames: TArray<string> := [
    SLangDef('grid.filter.clear', '초기화'),
    SLangDef('grid.filter.apply', '적용'),
    SLangDef('grid.filter.cancel', '취소')
  ];

  for var I := 1 to 3 do
  begin
    var LClientRect := BtnRect(I);
    var LTopLeft := ClientToScreen(LClientRect.TopLeft);
    var LBotRight := ClientToScreen(LClientRect.BottomRight);

    var LElement := Default(TUIAElement);
    LElement.Id := I;
    LElement.Role := urButton;
    LElement.Name := LNames[I - 1];
    LElement.Value := '';
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
    LElement.Patterns := [upInvoke];
    LElement.Row := -1;
    LElement.Col := -1;
    LElement.Selected := False;
    LElement.Checked := False;
    LElement.Enabled := True;
    LElement.Level := -1;
    LElement.ParentId := -1;

    Result[I - 1] := LElement;
  end;
end;

procedure TGridFilterFooter.UIAElementInvoke(const AId: Integer);
begin
  // 버튼 활성화 — MouseDown 과 동일 경로(초기화/적용/취소).
  if FContent = nil then
  begin
    Exit;
  end;

  case AId of
    1:
      FContent.DoClear;
    2:
      FContent.DoApply;
    3:
      DoCancel;
  end;
end;

procedure TGridFilterFooter.UIAElementSelect(const AId: Integer);
begin
  // 버튼은 선택 항목 아님(no-op).
end;

procedure TGridFilterFooter.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TGridFilterFooter.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TGridFilterFooter.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TGridFilterFooter.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 버튼 없음(no-op).
end;

function TGridFilterFooter.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TGridFilterFooter.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TGridFilterFooter.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TGridFilterFooter.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원(no-op).
end;

{$ENDREGION}

{$REGION 'TGridFilterPopup'}

function TGridFilterPopup.Sc(AValue: Integer): Integer;
begin
  // 주의: Screen.PixelsPerInch 는 주 모니터(시스템) 배율이다. 팝업 창은 CreatePopup 에서 자기 배율을
  //   잡고 ShowAt 이 뜰 모니터로 다시 스케일하므로, 그 창의 배율로 올려야 두 번 곱해지지 않는다.
  if Assigned(FPopup) then
  begin
    Result := MulDiv(AValue, FPopup.CurrentPPI, 96);
  end
  else
  begin
    Result := MulDiv(AValue, Screen.PixelsPerInch, 96);
  end;
end;

constructor TGridFilterPopup.Create;
begin
  inherited;

  FContent := TGridFilterContent.Create(nil);
  FFooter := TGridFilterFooter.Create(nil);
  FFooter.FContent := FContent;
end;

destructor TGridFilterPopup.Destroy;
begin
  FFooter.Free;
  FContent.Free;

  inherited;
end;

procedure TGridFilterPopup.Show(ACol: Integer; const AValues, AExcluded: TArray<string>;
  AScreenX, AScreenY: Integer;
  AOnApply: TFilterApplyEvent; AOnClear: TFilterClearEvent;
  ATruncated: Boolean);
begin
  FContent.FTruncated := ATruncated;
  FContent.LoadValues(ACol, AValues, AExcluded);
  FCommand := -1;
  FContent.OnCommand :=
    procedure(ACommand: Integer)
    begin
      FCommand := ACommand;
    end;
  FContent.OnApply := AOnApply;
  FContent.OnClear := AOnClear;

  { 팝업 높이 계산: 검색바 + "모두 선택" + 아이템(최대 15) + 푸터 }
  var LListH := FContent.PreferredListHeight(15);
  LListH := Min(LListH, FContent.Sc(400));

  FPopup := TPopupControl.CreatePopup(nil);
  try
    // 주의: 콘텐츠는 재사용되어 지난번에 붙었던 창의 배율을 들고 있다 — 잰 높이를 이 팝업의 배율로 옮긴다.
    LListH := MulDiv(LListH, FPopup.CurrentPPI, FContent.CurrentPPI);
    FPopup.Width := Sc(POPUP_W_96);
    FPopup.Height := LListH + Sc(FOOTER_H_96);

    { alBottom 먼저 → alClient 나중 (VCL 생성 순서 규칙) }
    FFooter.Parent := FPopup;
    FContent.Parent := FPopup;
    FContent.Align := alClient;

    { SetFocus는 ShowAt 내부에서 Show 이후 처리됨 — 여기서 호출 금지 }
    FPopup.ShowAt(AScreenX, AScreenY);
    if FCommand >= 0 then
      FCommandSpot := FContent.ClientToScreen(Point(0, FCommand * FContent.Sc(TGridFilterContent.ITEM_H_96)));
  finally
    FContent.Parent := nil;
    FContent.Align := alNone;
    FFooter.Parent := nil;
    FreeAndNil(FPopup);
  end;
  { 명령은 대화상자를 띄울 수도 있어 팝업이 닫힌 뒤에 한다 }
  if (FCommand >= 0) and Assigned(FOnCommand) then
    FOnCommand(FCommand);
end;

{$ENDREGION}

end.
