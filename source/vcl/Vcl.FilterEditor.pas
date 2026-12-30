/// <summary>
///   Filter editor embedded in a form - shows the condition tree and opens the edit window when pressed.
/// </summary>
/// <remarks>
///   The UI for choosing filter conditions already existed as <c>EditFilterTree</c> (modal dialog). What was missing
///   was the form that keeps it permanently on one side of the screen - the place in a query screen where "the
///   condition currently applied" must always be visible.
///   <para>Warning: the edit UI is not rebuilt. This control reads and shows the condition tree and delegates editing
///   to the proven dialog - with two copies of the same edit screen, one day only one gets fixed.</para>
/// </remarks>
unit Vcl.FilterEditor;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Direct2D,
  Vcl.GridFilterBuilder,
  Vcl.ScrollControl,
  Vcl.UIAProvider;   { IAccessibleControl: accessibility contract }
{$ENDREGION}

type
  /// <summary>Event raised when the filter changed.</summary>
  TFilterChangeEvent = procedure(ASender: TObject) of object;

  /// <summary>
  ///   Event that tells the value kind (text, number, date) of a column.
  /// </summary>
  /// <remarks>
  ///   If not set, every column is treated as text, so number and date columns also get text operators.
  ///   Wrap it with <see cref="MapEvent"/> when hooking a lambda in code.
  /// </remarks>
  TFilterColumnKindEvent = procedure(ASender: TObject; ACol: Integer;
    var AKind: TFilterColumnKind) of object;

  /// <summary>Anonymous method with the same arguments as <see cref="TFilterColumnKindEvent"/> - hook it with
/// <see cref="MapEvent"/>.</summary>
  TFilterGetColumnKindProc = reference to procedure(ASender: TObject; ACol: Integer;
    var AKind: TFilterColumnKind);

  /// <summary>Filter editor placed on a form.</summary>
  /// <remarks>
  ///   Warning: accessibility: the condition tree is exposed as <c>urTree</c> and each line as <c>urTreeItem</c>.
  ///   This control draws itself, so it has no child controls - without the contract a screen reader sees only one
  ///   empty rectangle and there is no way to know what conditions are applied now. That is the whole reason this
  ///   control exists.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TFilterEditor = class(TScrollControl, IAccessibleControl)
  private
    FColumnNames: TStringList;
    FRoot: TFilterNode;
    FRowHeight: Integer;

    FOnFilterChange: TFilterChangeEvent;
    FOnGetColumnKind: TFilterColumnKindEvent;
    procedure ColumnNamesChanged(ASender: TObject);
    procedure SetColumnNames(AValue: TStringList);
    procedure SetRowHeight(AValue: Integer);
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Draws the condition tree line by line (indented by depth).</summary>
    procedure PaintNode(ANode: TFilterNode; ADepth: Integer; var AY: Integer);
    /// <summary>Number of lines in the tree - for computing the content height.</summary>
    function  NodeLineCount(ANode: TFilterNode): Integer;
    /// <summary>The text written on a line - drawing and reading aloud use the same one.</summary>
    /// <remarks>Warning: if they were split, one day the screen and the screen reader would say different
    /// conditions.</remarks>
    function  NodeText(ANode: TFilterNode): string;
    /// <summary>Raises <see cref="OnFilterChange"/> after the filter changes.</summary>
    procedure DoFilterChange; virtual;

    procedure DblClick; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Opens the edit window (the same path as double click).
    /// </summary>
    /// <returns>True if the user pressed OK.</returns>
    /// <remarks>Warning: if <see cref="OnGetColumnKind"/> is not set, every column is treated as text - number and
    ///   date columns get text operators.</remarks>
    function  EditFilter: Boolean;
    /// <summary>Clears all conditions.</summary>
    procedure ClearFilter;

    { IAccessibleControl - exposes the condition tree line by line. }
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

    /// <summary>
    ///   Root of the condition tree. The control owns it, so do not free it.
    /// </summary>
    /// <remarks>Do not pass the grid's <c>FilterTree</c> in here as is - ownership overlaps and it is freed twice.
    ///   To move values, create the conditions again and put them in.</remarks>
    property Root: TFilterNode read FRoot;
  published
    /// <summary>Column names - one per line. The column numbers the conditions point to are shown with these names.</summary>
    property ColumnNames: TStringList read FColumnNames write SetColumnNames;
    /// <summary>Height of one line (96 DPI logical value). Default 22.</summary>
    property RowHeight: Integer read FRowHeight write SetRowHeight default 22;

    /// <summary>Raised when the filter changed.</summary>
    property OnFilterChange: TFilterChangeEvent read FOnFilterChange write FOnFilterChange;
    /// <summary>
    ///   Tells the value kind (text, number, date) of a column - can be set in the designer.
    /// </summary>
    /// <remarks>If not set, every column is treated as text, so number and date columns also get text operators.
    ///   To give a lambda, wrap it with <c>MapEvent</c>.</remarks>
    property OnGetColumnKind: TFilterColumnKindEvent read FOnGetColumnKind write FOnGetColumnKind;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property Height;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property Width;
  end;

/// <summary>Turns a lambda into a <see cref="TFilterColumnKindEvent"/> (<c>OnGetColumnKind</c>).</summary>
/// <param name="AOwner">Owner of the adapter holding the lambda - usually the filter editor itself. The lambda is
/// released when the owner is freed.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TFilterGetColumnKindProc): TFilterColumnKindEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  Vcl.GridFilterBuilderDlg,
  Vcl.Themes,
  Vcl.ControlEvents;
{$ENDREGION}

type
  { 람다 하나를 쥐고 TFilterColumnKindEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TFilterColumnKindAdapter = class(TComponent)
  public
    Proc: TFilterGetColumnKindProc;
    procedure Invoke(ASender: TObject; ACol: Integer; var AKind: TFilterColumnKind);
  end;

procedure TFilterColumnKindAdapter.Invoke(ASender: TObject; ACol: Integer; var AKind: TFilterColumnKind);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(ASender, ACol, AKind);
end;

function MapEvent(AOwner: TComponent; const AProc: TFilterGetColumnKindProc): TFilterColumnKindEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TFilterColumnKindAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

procedure TFilterEditor.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { FRowHeight 는 96DPI 기준 값이다 — 그릴 때 CurrentPPI 로 곱한다.
    주의: 개발자가 지정한 값도 앱 줌의 비율을 지켜 따라간다(상수로 되돌리지 않는다). }
  { 주의: 모니터 배율(isDpiChange)은 그릴 때 CurrentPPI 로 곱하므로 여기서 또 곱하지 않는다 — 둘 다 하면 150% 에서 줄이
    2.25배가 됐다. 앱 줌(ScaleBy)만 값에 반영한다. }
  if not isDpiChange then
  begin
    FRowHeight := MulDiv(FRowHeight, M, D);
  end;

  inherited;
end;

constructor TFilterEditor.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  FColumnNames := TStringList.Create;
  FColumnNames.OnChange := ColumnNamesChanged;

  FRoot := TFilterNode.Create(fnkGroup);
  FRoot.GroupKind := fgkAnd;
  FRowHeight := 22;

  ScrollBarVisible := sbvVertical;
  TabStop := True;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 400;
  Height := 200;
end;

destructor TFilterEditor.Destroy;
begin
  inherited;

  { 주의: inherited 이후 — 소멸 중 Paint 경로가 트리를 만질 수 있다(KI-1 패턴). }
  FreeAndNil(FRoot);
  FreeAndNil(FColumnNames);
end;

procedure TFilterEditor.ColumnNamesChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TFilterEditor.SetColumnNames(AValue: TStringList);
begin
  FColumnNames.Assign(AValue);
end;

procedure TFilterEditor.SetRowHeight(AValue: Integer);
begin
  if AValue < 12 then
  begin
    AValue := 12;
  end;

  if FRowHeight <> AValue then
  begin
    FRowHeight := AValue;
    Invalidate;
  end;
end;

procedure TFilterEditor.DoFilterChange;
begin
  if Assigned(FOnFilterChange) then
  begin
    FOnFilterChange(Self);
  end;
end;

function TFilterEditor.NodeLineCount(ANode: TFilterNode): Integer;
begin
  Result := 0;
  if ANode = nil then
  begin
    Exit;
  end;

  Result := 1;
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    Inc(Result, NodeLineCount(ANode.Children[I]));
  end;
end;

function TFilterEditor.NodeText(ANode: TFilterNode): string;
begin
  Result := '';
  if ANode = nil then
  begin
    Exit;
  end;

  if ANode.Kind = fnkGroup then
  begin
    if ANode.GroupKind = fgkAnd then
    begin
      Result := '모두 만족 (AND)';
    end
    else
    begin
      Result := '하나라도 만족 (OR)';
    end;

    Exit;
  end;

  { 조건 — 대화상자·필터 요약과 같은 문구(DescribeFilterNode)로 보인다. 주의: 따로 짜지 않는다 — 연산자와 무관하게
    Value2 를 붙이면 「사이」 를 「=」 로 바꾼 조건이 「열 = 10 ~ 20」 으로, 「비어 있음」 에 값이 붙어 보여 실제와 달랐다.
    컬럼 이름을 모르면 번호로 보인다. }
  var LNames := FColumnNames;
  Result := DescribeFilterNode(ANode,
    function(ACol: Integer): string
    begin
      if (ACol >= 0) and (ACol < LNames.Count) then
      begin
        Result := LNames[ACol];
      end
      else
      begin
        Result := '열 ' + IntToStr(ACol);
      end;
    end);
end;

procedure TFilterEditor.ClearFilter;
begin
  FreeAndNil(FRoot);
  FRoot := TFilterNode.Create(fnkGroup);
  FRoot.GroupKind := fgkAnd;

  Invalidate;
  DoFilterChange;
end;

function TFilterEditor.EditFilter: Boolean;
var
  { 주의: 익명 함수가 <b>캡처하는 변수는 인라인으로 선언하면 안 된다</b>(E2008) — var 블록에 둔다.
    아래 클로저가 이것을 붙들고 다이얼로그 안에서 불린다. }
  LEvent: TFilterColumnKindEvent;
  LGetKind: TFilterColumnKindProc;
begin
  { 이벤트를 다이얼로그가 받는 함수꼴로 접어 넘긴다. }
  LEvent := FOnGetColumnKind;
  LGetKind := nil;
  if Assigned(LEvent) then
  begin
    LGetKind :=
      function(ACol: Integer): TFilterColumnKind
      begin
        Result := fckText;
        LEvent(Self, ACol, Result);
      end;
  end;

  if not Assigned(LGetKind) then
  begin
    { 지정하지 않았으면 전부 글자로 본다 — 연산자 목록이 글자용으로 나온다. }
    LGetKind :=
      function(ACol: Integer): TFilterColumnKind
      begin
        Result := fckText;
      end;
  end;

  Result := EditFilterTree(FRoot, FColumnNames, LGetKind);

  if Result then
  begin
    Invalidate;
    DoFilterChange;
  end;
end;

procedure TFilterEditor.DblClick;
begin
  inherited;

  EditFilter;
end;

procedure TFilterEditor.PaintNode(ANode: TFilterNode; ADepth: Integer; var AY: Integer);
begin
  if ANode = nil then
  begin
    Exit;
  end;

  var LRowH := MulDiv(FRowHeight, CurrentPPI, 96);
  var LIndent := MulDiv(16, CurrentPPI, 96);
  var LPad := MulDiv(6, CurrentPPI, 96);
  var LX := LPad + ADepth * LIndent;

  { 화면 밖이면 글자는 그리지 않되 Y 는 진행시킨다 — 아래 노드의 자리가 밀리면 안 된다. }
  if (AY + LRowH > 0) and (AY < Height) then
  begin
    var LColor := Theme('text');
    if ANode.Kind = fnkGroup then
    begin
      LColor := Theme('accent');
    end;

    var LText := NodeText(ANode);

    D2D.DrawTextRect(Rect(LX, AY, Width - LPad, AY + LRowH), LText,
      taLeftJustify, LColor, 1.0, 0, True);
  end;

  Inc(AY, LRowH);

  for var I := 0 to ANode.Children.Count - 1 do
  begin
    PaintNode(ANode.Children[I], ADepth + 1, AY);
  end;
end;

procedure TFilterEditor.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.SetFont(Font.Name, Font.Size);

  var LBg := PlainColor;
  if (LBg = clNone) or (LBg = clDefault) then
  begin
    LBg := Theme('bg');
  end;

  D2D.FillRect(ClientRect, LBg);

  var LRowH := MulDiv(FRowHeight, CurrentPPI, 96);
  SetContentSize(Width, NodeLineCount(FRoot) * LRowH);

  var LY := -ScrollTop;
  PaintNode(FRoot, 0, LY);

  { 조건이 없으면 무엇을 해야 하는지 알려 준다 — 빈 칸만 있으면 죽은 화면으로 보인다. }
  if (FRoot <> nil) and (FRoot.Children.Count = 0) then
  begin
    var LPad := MulDiv(6, CurrentPPI, 96);
    D2D.DrawTextRect(Rect(LPad, LRowH, Width - LPad, LRowH * 2),
      '두 번 눌러 조건을 추가하십시오', taLeftJustify, Theme('text.secondary'));
  end;

  PaintScrollBars(D2D);

  { 포커스 링 — 탭이 이 컨트롤에 서 있음을 알린다.
    주의: 이것이 없으면 포커스를 받아도 화면이 전혀 바뀌지 않는다. }
  if Focused and Enabled then
  begin
    D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
  end;
end;

{ IAccessibleControl }

function TFilterEditor.UIARole: TUIARole;
begin
  Result := urTree;
end;

function TFilterEditor.UIAName: string;
begin
  Result := Name;
end;

function TFilterEditor.UIAValue: string;
begin
  { 주의: <b>조건이 없다</b>는 것이 이 컨트롤에서 가장 중요한 한 가지다 — 빈 트리를 요소
    없음으로만 내면 낭독기는 <b>아무 말도 하지 않는다</b>(화면의 안내문과 같은 자리). }
  if (FRoot = nil) or (FRoot.Children.Count = 0) then
  begin
    Result := '조건 없음. 두 번 눌러 조건을 추가하십시오';
    Exit;
  end;

  Result := Format('조건 %d줄', [NodeLineCount(FRoot) - 1]);
end;

function TFilterEditor.UIAPatterns: TUIAPatterns;
begin
  { 조건을 고치는 길은 편집 창 하나뿐이다(더블클릭과 같은 경로). }
  Result := [upInvoke, upScroll];
end;

function TFilterEditor.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TFilterEditor.UIAInvoke;
begin
  EditFilter;
end;

function TFilterEditor.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TFilterEditor.UIAToggle;
begin
  // no-op.
end;

function TFilterEditor.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TFilterEditor.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TFilterEditor.UIAElements: TUIAElements;
var
  LRowH: Integer;
  LIndent: Integer;
  LPad: Integer;
  LLine: Integer;

  { 주의: 차례는 <b>Paint 의 깊이 우선 순회와 같다</b> — 갈리면 낭독기가 읽는 차례와
    화면에 놓인 차례가 어긋난다. Id 가 곧 줄 번호다. }
  procedure Emit(ANode: TFilterNode; ADepth, AParentId: Integer);
  begin
    if ANode = nil then
    begin
      Exit;
    end;

    var LId := LLine;
    Inc(LLine);

    var LY := LId * LRowH - ScrollTop;
    var LX := LPad + ADepth * LIndent;

    var LTopLeft := ClientToScreen(Point(LX, LY));
    var LBotRight := ClientToScreen(Point(Width - LPad, LY + LRowH));

    var LElement := Default(TUIAElement);
    LElement.Id := LId;
    LElement.Role := urTreeItem;
    LElement.Name := NodeText(ANode);
    LElement.Value := '';
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
    LElement.Patterns := [];
    LElement.Row := LId;
    LElement.Col := 0;
    LElement.Selected := False;
    LElement.Enabled := Enabled;
    LElement.Level := ADepth;
    LElement.ParentId := AParentId;

    Result := Result + [LElement];

    for var I := 0 to ANode.Children.Count - 1 do
    begin
      Emit(ANode.Children[I], ADepth + 1, LId);
    end;
  end;

begin
  Result := nil;
  if FRoot = nil then
  begin
    Exit;
  end;

  LRowH := MulDiv(FRowHeight, CurrentPPI, 96);
  LIndent := MulDiv(16, CurrentPPI, 96);
  LPad := MulDiv(6, CurrentPPI, 96);
  LLine := 0;

  Emit(FRoot, 0, -1);
end;

procedure TFilterEditor.UIAElementInvoke(const AId: Integer);
begin
  // 줄 하나만 따로 고치는 길은 없다 — 편집은 컨트롤 수준의 Invoke 다.
end;

procedure TFilterEditor.UIAElementSelect(const AId: Integer);
begin
  // 줄을 고르는 개념이 없다.
end;

procedure TFilterEditor.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 트리는 늘 전부 펼쳐져 있다.
end;

function TFilterEditor.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TFilterEditor.UIASelectSelf;
begin
  // no-op.
end;

procedure TFilterEditor.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TFilterEditor.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TFilterEditor.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TFilterEditor.UIAExpanded: Boolean;
begin
  Result := True;
end;

procedure TFilterEditor.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

end.
