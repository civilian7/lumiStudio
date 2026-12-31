/// <summary>
///   Search autocomplete suggestion popup: a drop-down list appearing right below the anchor control (usually
///   <c>TSearchBox</c>) that does not take focus.
///
///   Warning: shown with <c>WS_EX_NOACTIVATE</c> + <c>SW_SHOWNOACTIVATE</c>. Autocomplete requires that typing
///   continue while the list is shown, so it must not be an activating window.
///   (For the same reason <c>TPopupControl.ShowAt</c> cannot be used: it runs a modal loop.)
///
///   A general control that does not know the anchor, it takes only <c>TWinControl</c>. Thanks to that, using this
///   unit from <c>Vcl.WinXCtrls</c> causes no cycle.
/// </summary>
unit Vcl.SearchSuggest;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.ScrollControl,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color,
  Vcl.Direct2D;
{$ENDREGION}

const
  /// <summary>Height of one suggestion row (96 DPI logical px).</summary>
  SUGGEST_ITEM_HEIGHT = 24;

  /// <summary>Maximum number of items shown at once (more scroll).</summary>
  SUGGEST_MAX_VISIBLE = 8;

type
  /// <summary>Callback when a suggestion is chosen.</summary>
  TSuggestPickEvent = procedure(ASender: TObject; const AText: string) of object;

  /// <summary>
  ///   Autocomplete popup showing a string list. Keyboard operation is delegated by the anchor control through
  ///   <see cref="HandleKey"/> (the popup does not have focus).
  /// </summary>
  TSuggestView = class(TScrollControl, IAccessibleControl)
  private
    FAnchorPPI: Integer;   // DPI of the anchor control: the popup itself has no parent, so its PPI cannot be trusted
    FFooterText: string;
    FHoverIndex: Integer;
    FItems: TStringList;
    FMatchText: string;
    FSelectedIndex: Integer;
    FPickedIndex: Integer;
    FSelectFirst: Boolean;
    FOnFooter: TNotifyEvent;
    FOnPick: TSuggestPickEvent;

    procedure EnsureItemVisible(AIndex: Integer);
    function  FooterIndex: Integer;
    function  ItemHeightPx: Integer;
    function  IndexAt(AY: Integer): Integer;
    procedure PickIndex(AIndex: Integer);
    function  RowCount: Integer;
    procedure UpdateContentSize;
  protected
    // IAccessibleControl: UIA list (items are exposed as fragments).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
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

    procedure CreateParams(var AParams: TCreateParams); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Sets the suggestion list. Hides the popup if empty.
    /// </summary>
    /// <param name="AItems">Strings to show.</param>
    procedure SetItems(const AItems: TArray<string>);

    /// <summary>
    ///   Shows the popup right below the anchor control. Hides it if there are no items.
    /// </summary>
    /// <param name="AAnchor">Reference control (usually the search box). Screen coordinates and width come from
    /// it.</param>
    procedure ShowBelow(AAnchor: TWinControl);

    /// <summary>
    ///   Shows the popup below a point on screen. Used for spots other than a control corner, such as below an editor
    ///   caret. Hides it if there are no items.
    /// </summary>
    /// <param name="AAnchor">Control to get the scale (DPI) from. Also the control that passes keys.</param>
    /// <param name="AScreenPt">Top left of the popup (screen coordinates). Offset a little like
    /// <see cref="ShowBelow"/>.</param>
    /// <param name="AWidth">Popup width (pixels). The minimum width if smaller than it.</param>
    procedure ShowAt(AAnchor: TWinControl; const AScreenPt: TPoint; AWidth: Integer);

    /// <summary>Hides the popup.</summary>
    procedure HidePopup;

    /// <summary>
    ///   Handles keys the anchor received. The popup has no focus, so keys go to the anchor, and the anchor passes
    ///   them here.
    /// </summary>
    /// <param name="AKey">Virtual key code. Changed to 0 if handled.</param>
    /// <returns>True if the popup consumed the key.</returns>
    function  HandleKey(var AKey: Word): Boolean;

    /// <summary>The currently selected suggestion. Empty string if none.</summary>
    function  SelectedText: string;

    /// <summary>Number of suggestions shown.</summary>
    function  Count: Integer;

    /// <summary>
    ///   Search term to highlight in the items (case-insensitive). Usually the text being typed.
    ///   If empty, drawn without highlighting.
    /// </summary>
    /// <remarks>
    ///   Warning: highlight rendering uses <c>TD2DCanvas.DrawHighlightedText</c> as is: the same function and the
    ///   same theme color that the side navigation search uses, so "the matched part" looks one way across the
    ///   whole app.
    /// </remarks>
    property MatchText: string read FMatchText write FMatchText;

    /// <summary>
    ///   Text of the action row at the bottom of the list (e.g. "Clear search history"). If empty, there is no
    ///   row.
    /// </summary>
    /// <remarks>
    ///   Warning: it is an action, not an item, so <see cref="OnFooter"/> fires, not <see cref="OnPick"/>: telling
    ///   it apart from items by text would break the moment it is translated. It is drawn distinct from items with a
    ///   separator above and dimmed text.
    ///   Set it before <see cref="SetItems"/> (the window height is measured there).
    /// </remarks>
    property FooterText: string read FFooterText write FFooterText;

    /// <summary>When the action row (<see cref="FooterText"/>) is pressed (click or Enter). The popup is already
/// closed.</summary>
    property OnFooter: TNotifyEvent read FOnFooter write FOnFooter;

    /// <summary>Occurs when an item is chosen (Enter or click).</summary>
    property OnPick: TSuggestPickEvent read FOnPick write FOnPick;

    /// <summary>
    ///   Selects the first item when the list is filled (default <c>False</c>). Turn on where one Enter should accept
    ///   it, like autocomplete.
    /// </summary>
    /// <remarks>
    ///   Warning: a search box leaves it off; on, Enter picks the first suggestion instead of searching.
    /// </remarks>
    property SelectFirst: Boolean read FSelectFirst write FSelectFirst;

    /// <summary>
    ///   Index of the item last chosen (in <see cref="SetItems"/> order), or -1 if none. Read inside
    ///   <see cref="OnPick"/>, it is the one being chosen. Use it instead of the text when several items have the
    ///   same text.
    /// </summary>
    property PickedIndex: Integer read FPickedIndex;
  end;

resourcestring
  SSearchSuggestPopupShowDebugFormat = '제안 팝업 표시: %d개 @(%d,%d %dx%d) ppi=%d';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Collections,
  Vcl.WinForms,
  Vcl.Style,
  System.Log,
  System.Lang;
{$ENDREGION}

{$REGION 'TSuggestView'}
constructor TSuggestView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FItems := TStringList.Create;
  FSelectedIndex := -1;
  FPickedIndex := -1;
  FHoverIndex := -1;

  Visible := False;
  Width := 240;
  Height := 100;
  ScrollBarVisible := sbvVertical;
end;

destructor TSuggestView.Destroy;
begin
  FreeAndNil(FItems);

  inherited;
end;

function TSuggestView.Count: Integer;
begin
  Result := FItems.Count;
end;

procedure TSuggestView.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  // 주의: NOACTIVATE 가 핵심이다 — 이 창이 활성화되면 검색 상자가 포커스를 잃어 타이핑이 끊긴다.
  // 주의: WS_BORDER 를 쓰지 않는다 — 운영체제가 검은 1px 를 그어 테마와 따로 논다. 테두리는 DoPaintD2D 가 테마 색으로.
  AParams.Style := WS_POPUP;
  AParams.ExStyle := WS_EX_TOPMOST or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
  AParams.WndParent := 0;
end;

// 동작 줄의 인덱스 — 항목 다음 칸. 동작 줄이 없으면 -1.
function TSuggestView.FooterIndex: Integer;
begin
  Result := -1;
  if FFooterText <> '' then
  begin
    Result := FItems.Count;
  end;
end;

// 그리는 줄 수 — 항목 + 동작 줄.
function TSuggestView.RowCount: Integer;
begin
  Result := FItems.Count;
  if FFooterText <> '' then
  begin
    Inc(Result);
  end;
end;

procedure TSuggestView.EnsureItemVisible(AIndex: Integer);
begin
  var LH := ItemHeightPx;
  var LTop := AIndex * LH;
  var LBottom := LTop + LH;

  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
  end
  else
  if LBottom > ScrollTop + ClientHeight then
  begin
    ScrollTop := LBottom - ClientHeight;
  end;
end;

function TSuggestView.HandleKey(var AKey: Word): Boolean;
begin
  Result := False;
  if not Visible or (FItems.Count = 0) then
  begin
    Exit;
  end;

  case AKey of
    VK_DOWN:
      begin
        FSelectedIndex := Min(FSelectedIndex + 1, RowCount - 1);
        EnsureItemVisible(FSelectedIndex);
        Invalidate;
        AKey := 0;
        Result := True;
      end;

    VK_UP:
      begin
        // -1 까지 올라가면 "제안 선택 없음"이 되어 원래 입력값으로 되돌아간다.
        FSelectedIndex := Max(FSelectedIndex - 1, -1);
        if FSelectedIndex >= 0 then
        begin
          EnsureItemVisible(FSelectedIndex);
        end;

        Invalidate;
        AKey := 0;
        Result := True;
      end;

    VK_RETURN:
      begin
        // 선택이 없으면 소비하지 않는다 — 앵커의 기본 확정 동작(검색 실행)이 살아야 한다.
        if FSelectedIndex >= 0 then
        begin
          PickIndex(FSelectedIndex);
          AKey := 0;
          Result := True;
        end;
      end;

    VK_ESCAPE:
      begin
        HidePopup;
        AKey := 0;
        Result := True;
      end;
  end;
end;

procedure TSuggestView.HidePopup;
begin
  if not Visible then
  begin
    Exit;
  end;

  Visible := False;
  if HandleAllocated then
  begin
    ShowWindow(Handle, SW_HIDE);
  end;
end;

function TSuggestView.IndexAt(AY: Integer): Integer;
begin
  Result := (AY + ScrollTop) div ItemHeightPx;
  if (Result < 0) or (Result >= RowCount) then
  begin
    Result := -1;
  end;
end;

function TSuggestView.ItemHeightPx: Integer;
begin
  // 96DPI 논리값을 현재 DPI 로 스케일 — 렌더·히트테스트·스크롤이 모두 이 값을 쓴다.
  //
  // 주의: PPI 를 그대로 믿으면 안 된다. 이 팝업은 <b>부모가 없는 톱레벨 컨트롤</b>이라, 핸들이
  //   생기기 전에는 CurrentPPI 가 신뢰할 수 없는 값(0 포함)일 수 있다. 0 이면 항목 높이가
  //   0 이 되어 <b>창 높이가 0 인 유령 팝업</b>이 만들어진다 — 화면에도 안 보이고 UIA 열거에도
  //   잡히지 않아 "안 뜬다"로만 보인다.
  var LPPI := CurrentPPI;
  if LPPI <= 0 then
  begin
    LPPI := FAnchorPPI;
  end;

  if LPPI <= 0 then
  begin
    LPPI := 96;
  end;

  Result := MulDiv(SUGGEST_ITEM_HEIGHT, LPPI, 96);
  if Result < 1 then
  begin
    Result := SUGGEST_ITEM_HEIGHT;
  end;
end;

procedure TSuggestView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIndex := IndexAt(AY);
  if LIndex >= 0 then
  begin
    PickIndex(LIndex);
  end;
end;

procedure TSuggestView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIndex := IndexAt(AY);
  if LIndex <> FHoverIndex then
  begin
    FHoverIndex := LIndex;
    ChangeHotPart(LIndex);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TSuggestView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  var LFg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), LFg);
  D2D.Clear(LBg);

  var LH := ItemHeightPx;
  var LTextH := D2D.TextHeight('Ag');
  var LPad := MulDiv(8, CurrentPPI, 96);
  var LY := -ScrollTop;

  for var I := 0 to FItems.Count - 1 do
  begin
    // 보이는 영역만 그린다.
    if (LY + LH > 0) and (LY < ClientHeight) then
    begin
      var LRect := Rect(0, LY, ClientWidth, LY + LH);

      if I = FSelectedIndex then
      begin
        D2D.FillRect(LRect, Theme('accent.subtle'));
      end
      else
      begin
        { hover 배경은 진행률만큼 차오르고 빠진다. }
        var LHoverT := PartHoverAlpha(I);
        if LHoverT > 0.001 then
        begin
          D2D.FillRect(LRect, Theme('tab.hover'), LHoverT);
        end;
      end;

      // 일치한 부분만 강조색으로 — 내비 검색과 같은 렌더러·같은 테마 토큰을 쓴다.
      D2D.DrawHighlightedText(FItems[I], FMatchText, LPad, LY + (LH - LTextH) div 2,
        LFg, Theme('nav.search.match'));
    end;

    Inc(LY, LH);
    if LY > ClientHeight then
    begin
      Break;
    end;
  end;

  // 동작 줄 — 위에 구분선, 흐린 글자. 항목이 아니라는 것이 한눈에 보이게.
  if (FFooterText <> '') and (LY < ClientHeight) then
  begin
    var LRect := Rect(0, LY, ClientWidth, LY + LH);
    if FSelectedIndex = FooterIndex then
    begin
      D2D.FillRect(LRect, Theme('accent.subtle'));
    end
    else
    begin
      var LHoverT := PartHoverAlpha(FooterIndex);
      if LHoverT > 0.001 then
      begin
        D2D.FillRect(LRect, Theme('tab.hover'), LHoverT);
      end;
    end;

    D2D.DrawHLine(0, ClientWidth, LY, Theme('border'));
    D2D.DrawText(FFooterText, LPad, LY + (LH - LTextH) div 2, Theme('text.secondary'));
  end;

  // 테두리 — 스크롤과 무관하게 창 가장자리에. 다른 드롭다운과 같은 테마 색.
  D2D.DrawRect(Rect(0, 0, ClientWidth, ClientHeight), Theme('border'));
end;

procedure TSuggestView.PickIndex(AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex = FooterIndex) then
  begin
    HidePopup;
    if Assigned(FOnFooter) then
    begin
      FOnFooter(Self);
    end;

    Exit;
  end;

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  var LText := FItems[AIndex];
  FPickedIndex := AIndex;
  HidePopup;

  if Assigned(FOnPick) then
  begin
    FOnPick(Self, LText);
  end;
end;

function TSuggestView.SelectedText: string;
begin
  if (FSelectedIndex < 0) or (FSelectedIndex >= FItems.Count) then
  begin
    Result := '';
    Exit;
  end;

  Result := FItems[FSelectedIndex];
end;

procedure TSuggestView.SetItems(const AItems: TArray<string>);
begin
  FItems.BeginUpdate;
  try
    FItems.Clear;
    for var LText in AItems do
    begin
      FItems.Add(LText);
    end;
  finally
    FItems.EndUpdate;
  end;

  // 주의: 목록이 바뀌면 선택을 반드시 초기화한다. 남겨 두면 이전 목록의 인덱스가 다른 항목을
  //   가리켜, Enter 를 눌렀을 때 엉뚱한 값이 들어간다.
  FSelectedIndex := -1;
  if FSelectFirst and (FItems.Count > 0) then
  begin
    FSelectedIndex := 0;
  end;

  FHoverIndex := -1;
  ScrollTop := 0;

  UpdateContentSize;
  Invalidate;
end;

procedure TSuggestView.ShowBelow(AAnchor: TWinControl);
begin
  if AAnchor = nil then
  begin
    HidePopup;
    Exit;
  end;

  ShowAt(AAnchor, AAnchor.ClientToScreen(Point(0, AAnchor.Height)), AAnchor.Width);
end;

procedure TSuggestView.ShowAt(AAnchor: TWinControl; const AScreenPt: TPoint; AWidth: Integer);
begin
  if (FItems.Count = 0) or (AAnchor = nil) then
  begin
    HidePopup;
    Exit;
  end;

  // 앵커는 실제 폼 위에 있으므로 DPI 를 신뢰할 수 있다 — 팝업 자신의 PPI 대신 이 값을 쓴다.
  FAnchorPPI := AAnchor.CurrentPPI;

  // 주의: 부모가 없는 팝업은 CurrentPPI 가 96 에 머문다 — 항목 높이·여백·글꼴이 모두 CurrentPPI 로 재므로
  //   앵커 배율로 맞춰 두지 않으면 150% 화면에서 창 폭만 크고 안의 목록은 96DPI 크기로 그려진다.
  if (FAnchorPPI > 0) and (CurrentPPI <> FAnchorPPI) then
  begin
    ScaleForPPI(FAnchorPPI);
  end;

  var LPt := AScreenPt;
  var LH := Min(RowCount, SUGGEST_MAX_VISIBLE) * ItemHeightPx + MulDiv(4, FAnchorPPI, 96);
  var LW := Max(AWidth, MulDiv(160, FAnchorPPI, 96));

  // 핸들을 먼저 확보한 뒤 SetBounds 한다 — 핸들 생성 전에는 필드만 바뀌고 실제 창 위치가
  // 핸들 생성 타이밍에 좌우된다(Vcl.CommandView 에서 같은 함정을 겪었다).
  if not HandleAllocated then
  begin
    HandleNeeded;
  end;

  SetBounds(LPt.X, LPt.Y + MulDiv(2, FAnchorPPI, 96), LW, LH);
  UpdateContentSize;

  // 주의: Visible 을 먼저 세운 뒤 ShowWindow 를 부른다. 순서를 뒤집으면 VCL 의 SetVisible 이
  //   내부적으로 창 상태를 다시 만지며 NOACTIVATE 표시가 덮여, 창이 떴다 사라진 것처럼 된다.
  Visible := True;
  ShowWindow(Handle, SW_SHOWNOACTIVATE);
  Invalidate;

  TLog.Instance.Debug(SRes(@SSearchSuggestPopupShowDebugFormat, [FItems.Count, LPt.X, LPt.Y + MulDiv(2, FAnchorPPI, 96), LW, LH, FAnchorPPI]), 'Suggest');
end;

procedure TSuggestView.UpdateContentSize;
begin
  SetContentSize(0, RowCount * ItemHeightPx);
end;

function TSuggestView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TSuggestView.UIAName: string;
begin
  Result := Name;
end;

function TSuggestView.UIAValue: string;
begin
  Result := SelectedText;
end;

function TSuggestView.UIASelectionKey: NativeInt;
begin
  Result := FSelectedIndex;
end;

function TSuggestView.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TSuggestView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSuggestView.UIAInvoke;
begin
  // 목록 자체는 Invoke 대상이 아니다.
end;

function TSuggestView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSuggestView.UIAToggle;
begin
  // Toggle 패턴 미지원.
end;

function TSuggestView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TSuggestView.UIASetValue(const AValue: string);
begin
  // 읽기 전용.
end;

function TSuggestView.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    var LH := ItemHeightPx;
    for var I := 0 to FItems.Count - 1 do
    begin
      // 주의: 좌표는 렌더·히트테스트와 같은 계산을 쓴다(ItemHeightPx + ScrollTop).
      //   따로 구하면 스크린 리더가 가리키는 위치와 실제 클릭 위치가 어긋난다.
      var LTop := I * LH - ScrollTop;
      var LTopLeft := ClientToScreen(Point(0, LTop));
      var LBotRight := ClientToScreen(Point(ClientWidth, LTop + LH));

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := FItems[I];
      LElement.Value := FItems[I];
      LElement.Enabled := True;
      LElement.Selected := (I = FSelectedIndex);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Level := -1;
      LElement.ParentId := -1;
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TSuggestView.UIAElementInvoke(const AId: Integer);
begin
  PickIndex(AId);
end;

procedure TSuggestView.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  FSelectedIndex := AId;
  EnsureItemVisible(AId);
  Invalidate;
end;

procedure TSuggestView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장 개념 없음.
end;

function TSuggestView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSuggestView.UIASelectSelf;
begin
  // 목록 자체는 선택 대상이 아니다.
end;

procedure TSuggestView.UIAElementToggle(const AId: Integer);
begin
  // 토글 대상 아님.
end;

function TSuggestView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TSuggestView.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 미지원.
end;

function TSuggestView.UIAExpanded: Boolean;
begin
  Result := Visible;
end;

procedure TSuggestView.UIAExpandSelf(const AExpand: Boolean);
begin
  if not AExpand then
  begin
    HidePopup;
  end;
end;
{$ENDREGION}

var
  SearchSuggestResStrings: array[0..0] of TResStringItem;

initialization
  SearchSuggestResStrings[0].Res := @SSearchSuggestPopupShowDebugFormat; SearchSuggestResStrings[0].Name := 'SSearchSuggestPopupShowDebugFormat';
  RegisterLangStrings('Vcl.SearchSuggest', SearchSuggestResStrings);

finalization
  UnregisterLangStrings(SearchSuggestResStrings);

end.
