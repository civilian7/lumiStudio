/// <summary>
///   폼에 <b>박아 두는</b> 필터 편집기 — 조건 트리를 보이고, 누르면 편집 창을 연다.
/// </summary>
/// <remarks>
///   필터 조건을 고르는 UI 는 이미 <c>EditFilterTree</c>(모달 다이얼로그)로 있었다. 없던 것은
///   그것을 <b>화면 한켠에 상시로 두는</b> 형태다 — 조회 화면에서 "지금 걸린 조건"이 늘 보여야
///   하는 자리가 그것이다.
///   <para>주의: <b>편집 UI 를 다시 만들지 않는다.</b> 이 컨트롤은 조건 트리를 <b>읽어 보여 주고</b>
///   편집은 검증된 다이얼로그에 위임한다 — 같은 편집 화면을 두 벌 두면 한쪽만 고쳐지는 날이 온다.</para>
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
  Vcl.UIAProvider;   { IAccessibleControl — 접근성 계약 }
{$ENDREGION}

type
  /// <summary>필터가 바뀌었을 때 발생하는 이벤트.</summary>
  TFilterChangeEvent = procedure(ASender: TObject) of object;

  /// <summary>
  ///   컬럼 하나의 값 종류(글자·숫자·날짜)를 알려 주는 이벤트.
  /// </summary>
  /// <remarks>
  ///   지정하지 않으면 모든 컬럼을 글자로 보아 숫자·날짜 컬럼에도 글자 연산자가 나온다.
  ///   코드로 람다를 걸 때는 <see cref="MapEvent"/> 로 감싼다.
  /// </remarks>
  TFilterColumnKindEvent = procedure(ASender: TObject; ACol: Integer;
    var AKind: TFilterColumnKind) of object;

  /// <summary><see cref="TFilterColumnKindEvent"/> 와 같은 인자의 익명 메서드 — <see cref="MapEvent"/> 로 건다.</summary>
  TFilterGetColumnKindProc = reference to procedure(ASender: TObject; ACol: Integer;
    var AKind: TFilterColumnKind);

  /// <summary>폼에 두는 필터 편집기.</summary>
  /// <remarks>
  ///   주의: <b>접근성</b>: 조건 트리를 <c>urTree</c> 로, 줄마다 <c>urTreeItem</c> 으로 낸다.
  ///   이 컨트롤은 <b>직접 그리는</b> 것이라 자식 컨트롤이 없다 — 계약을 안 내면 낭독기에는
  ///   <b>빈 사각형 하나</b>로만 보이고, <b>지금 무슨 조건이 걸려 있는지</b>를 알 길이 없다.
  ///   그것이 이 컨트롤의 존재 이유 전부다.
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
    /// <summary>조건 트리를 한 줄씩 그린다(깊이만큼 들여쓴다).</summary>
    procedure PaintNode(ANode: TFilterNode; ADepth: Integer; var AY: Integer);
    /// <summary>트리의 줄 수 — 콘텐츠 높이 계산용.</summary>
    function  NodeLineCount(ANode: TFilterNode): Integer;
    /// <summary>한 줄에 적히는 글 — <b>그리기와 낭독이 같은 것을 쓴다</b>.</summary>
    /// <remarks>주의: 갈라 두면 화면과 낭독기가 <b>다른 조건</b>을 말하는 날이 온다.</remarks>
    function  NodeText(ANode: TFilterNode): string;
    /// <summary>필터가 바뀐 뒤 <see cref="OnFilterChange"/> 를 낸다.</summary>
    procedure DoFilterChange; virtual;

    procedure DblClick; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   편집 창을 연다(더블클릭과 같은 경로).
    /// </summary>
    /// <returns>사용자가 확인을 눌렀으면 True.</returns>
    /// <remarks>주의: <see cref="OnGetColumnKind"/> 를 지정하지 않으면 모든 컬럼을 글자로 봅니다 —
    ///   숫자·날짜 컬럼에 글자 연산자가 나옵니다.</remarks>
    function  EditFilter: Boolean;
    /// <summary>조건을 모두 지운다.</summary>
    procedure ClearFilter;

    { IAccessibleControl — 조건 트리를 줄마다 낸다. }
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
    ///   조건 트리의 뿌리. 컨트롤이 소유하므로 <b>해제하지 않는다</b>.
    /// </summary>
    /// <remarks>그리드의 <c>FilterTree</c> 를 여기에 그대로 넘겨 쓰지 말 것 — 소유가 겹쳐
    ///   이중 해제가 난다. 값을 옮기려면 조건을 다시 만들어 넣는다.</remarks>
    property Root: TFilterNode read FRoot;
  published
    /// <summary>컬럼 이름 — 한 줄에 하나. 조건이 가리키는 컬럼 번호를 이 이름으로 보인다.</summary>
    property ColumnNames: TStringList read FColumnNames write SetColumnNames;
    /// <summary>한 줄 높이(96DPI 논리값). 기본 22.</summary>
    property RowHeight: Integer read FRowHeight write SetRowHeight default 22;

    /// <summary>필터가 바뀌었을 때 발생합니다.</summary>
    property OnFilterChange: TFilterChangeEvent read FOnFilterChange write FOnFilterChange;
    /// <summary>
    ///   컬럼 하나의 값 종류(글자·숫자·날짜)를 알려 줍니다 — 디자이너에서 지정할 수 있습니다.
    /// </summary>
    /// <remarks>지정하지 않으면 모든 컬럼을 글자로 보아 숫자·날짜 컬럼에도 글자 연산자가 나옵니다.
    ///   람다로 주려면 <c>MapEvent</c> 로 감싼다.</remarks>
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

/// <summary>람다를 <see cref="TFilterColumnKindEvent"/>(<c>OnGetColumnKind</c>) 로 바꾼다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인 — 보통 필터 편집기 자신. 주인이 해제될 때 람다도 풀린다.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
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
