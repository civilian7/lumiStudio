/// <summary>
///   표 크기 고르개 — MS Word 식 격자. 칸 위를 지나가면 왼쪽 위부터 그 칸까지가 물들고,
///   누르면 그 크기가 정해집니다. 툴바 단추의 드롭다운이나 메뉴에 얹어 씁니다.
/// </summary>
/// <remarks>
///   주의: <b>「몇 행 몇 열?」을 <u>숫자로 묻지 않는다</u>.</b> 대화상자에 칸 두 개를 두면
///   사용자는 표를 머리로 그려 숫자로 옮겨야 하고, 그 숫자가 맞는지는 넣어 봐야 안다.
///   격자는 <b>결과를 그대로 보여 주므로</b> 옮겨 적을 일이 없다.
///   <para>주의: <b>이 유닛은 특정 편집기를 모른다</b> — 고른 크기를 돌려줄 뿐이다. 마크다운
///   편집기든 리포트 디자이너든 툴바에서 같은 것을 쓴다.</para>
/// </remarks>
unit Vcl.TableSizePicker;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>격자에서 크기를 골랐을 때 불린다.</summary>
  /// <param name="ASender">격자.</param>
  /// <param name="ARows">고른 행 수(1 이상).</param>
  /// <param name="ACols">고른 열 수(1 이상).</param>
  TTableSizePickEvent = procedure(ASender: TObject; ARows, ACols: Integer) of object;

  /// <summary>격자가 커지거나 작아져 컨트롤 크기가 달라졌다.</summary>
  /// <param name="ASender">격자.</param>
  /// <param name="AWidth">새 폭(px).</param>
  /// <param name="AHeight">새 높이(px).</param>
  /// <remarks>주의: <b>팝업에 얹어 쓸 때 필요하다</b> — 끌어서 격자가 자라면 팝업 창도 함께
  ///   커져야 한다. 컨트롤은 자기가 어디에 얹혔는지 모르므로 알리기만 한다.
  ///   주의: 새 크기는 인자로 읽는다 — <c>Align</c> 이 걸려 있으면 컨트롤의 <c>Width</c> 는 이미 되돌려져 있다.</remarks>
  TTableSizeResizeEvent = procedure(ASender: TObject; AWidth, AHeight: Integer) of object;

  /// <summary>
  ///   <see cref="TTableSizePickEvent"/>·<see cref="TTableSizeResizeEvent"/> 와 같은 인자의 익명 메서드 —
  ///   <see cref="MapEvent"/> 로 감싸 <c>OnPick</c>·<c>OnResized</c> 어느 쪽에도 건다(두 이벤트는 인자가 같다).
  /// </summary>
  TTableSizePickProc = reference to procedure(ASender: TObject; ARows, ACols: Integer);

  /// <summary>표 크기를 격자로 고르는 컨트롤.</summary>
  /// <remarks>
  ///   주의: <b>쓰는 법은 두 가지, 둘 다 된다</b>: ①칸을 <b>누르면</b> 그 크기로 정해진다.
  ///   ②<b>누른 채 끌다가 놓으면</b> 놓은 자리의 크기로 정해진다(MS Word 와 같다).
  ///   <para>주의: <b>끄는 동안 격자가 자란다</b> — 오른쪽·아래 끝에 닿으면 열·행이 늘어난다
  ///   (<see cref="GrowCols"/>·<see cref="GrowRows"/> 까지). 되돌아오면 다시 줄어든다.</para>
  ///   <para>주의: 크기(<c>Width</c>·<c>Height</c>)는 <b>스스로 정한다</b> — 밖에서 잡아 놓아도
  ///   다음 변경에서 되돌아가므로, 크기를 바꾸려면 행·열 수나 <see cref="CellSize"/> 를 바꾼다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TTableSizePicker = class(TCustomControl, IAccessibleControl)
  private
    FCellSize: Integer;
    /// <summary>왼쪽 단추를 누른 채 끌고 있다 — 놓을 때 고른 것으로 친다.</summary>
    FDragging: Boolean;
    FGrowCols: Integer;
    FGrowRows: Integer;
    FHoverCol: Integer;
    FHoverRow: Integer;
    FMaxCols: Integer;
    FMaxRows: Integer;
    /// <summary>지금 <b>화면에 그려지는</b> 열 수 — 끄는 동안 <see cref="MaxCols"/> 이상으로 자란다.</summary>
    FShownCols: Integer;
    /// <summary>지금 <b>화면에 그려지는</b> 행 수.</summary>
    FShownRows: Integer;

    FOnPick: TTableSizePickEvent;
    FOnResized: TTableSizeResizeEvent;
    /// <summary>점 (<paramref name="AX"/>, <paramref name="AY"/>)이 가리키는 칸.</summary>
    /// <param name="ARow">가리킨 행(1부터). 격자 밖이면 0.</param>
    /// <param name="ACol">가리킨 열(1부터). 격자 밖이면 0.</param>
    /// <remarks>주의: <b>움직임과 누름이 같은 셈을 쓴다</b> — 두 벌로 두면 「강조된 칸과 실제로
    ///   골라지는 칸이 다르다」가 생긴다.</remarks>
    procedure CellAt(AX, AY: Integer; out ARow, ACol: Integer);
    function  CellRect(ARow, ACol: Integer): TRect;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>격자 왼쪽 위 모서리(안쪽 여백 뒤).</summary>
    function  GridOrigin: TPoint;
    /// <summary>끄는 자리에 맞춰 보이는 격자를 늘리거나 줄인다.</summary>
    /// <param name="ARow">지금 가리키는 행(격자 밖이어도 된다).</param>
    /// <param name="ACol">지금 가리키는 열.</param>
    /// <remarks>주의: <b>가리킨 칸보다 한 칸 더 보여 준다</b> — 끝에 닿았을 때 「더 갈 수 있다」가
    ///   보여야 한다. <see cref="MaxRows"/>·<see cref="MaxCols"/> 아래로는 줄지 않는다.</remarks>
    procedure GrowToCell(ARow, ACol: Integer);
    /// <summary>안내 글이 놓이는 줄.</summary>
    function  LabelRect: TRect;
    /// <summary>점이 가리키는 칸을 <b>격자 밖까지</b> 센다(자라기 판정용). 여백 앞이면 0.</summary>
    procedure RawCellAt(AX, AY: Integer; out ARow, ACol: Integer);
    procedure RecalcSize;
    procedure SetCellSize(AValue: Integer);
    procedure SetGrowCols(AValue: Integer);
    procedure SetGrowRows(AValue: Integer);
    procedure SetMaxCols(AValue: Integer);
    procedure SetMaxRows(AValue: Integer);
    /// <summary>지금 고르고 있는 크기를 사람이 읽는 글로.</summary>
    function  SizeText: string;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure ChangeScale(AM, AD: Integer; AIsDpiChange: Boolean); override;
    /// <summary>고른 크기를 알린다 — 익명 메서드가 있으면 그쪽만 부른다.</summary>
    procedure DoPick(ARows, ACols: Integer); virtual;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    { IAccessibleControl — 칸 하나하나를 요소로 낸다. 낭독기에서 「3 × 4 표」를 골라 실행할 수 있다. }
    function  UIAElements: TUIAElements;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementToggle(const AId: Integer);
    function  UIAEnabled: Boolean;
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
    procedure UIAInvoke;
    function  UIAName: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAReadOnly: Boolean;
    function  UIARole: TUIARole;
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIASetValue(const AValue: string);
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAValue: string;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>마우스·키보드가 지금 가리키는 열(1 이상, 없으면 0).</summary>
    property HoverCol: Integer read FHoverCol;
    /// <summary>마우스·키보드가 지금 가리키는 행(1 이상, 없으면 0).</summary>
    property HoverRow: Integer read FHoverRow;
  published
    /// <summary>칸 하나의 한 변(96DPI 기준 논리값, 기본 18).</summary>
    property CellSize: Integer read FCellSize write SetCellSize default 18;
    /// <summary>끌어서 늘릴 수 있는 <b>최대</b> 열 수(기본 20).</summary>
    /// <remarks>주의: 상한이 필요한 이유는 팝업이 화면을 덮지 않게 하기 위해서다 —
    ///   마크다운 표에 스무 열을 손으로 채울 일은 없다.</remarks>
    property GrowCols: Integer read FGrowCols write SetGrowCols default 20;
    /// <summary>끌어서 늘릴 수 있는 <b>최대</b> 행 수(기본 20).</summary>
    property GrowRows: Integer read FGrowRows write SetGrowRows default 20;
    /// <summary>가만히 있을 때 보이는 열 수(기본 10 — Word 와 같다).</summary>
    property MaxCols: Integer read FMaxCols write SetMaxCols default 10;
    /// <summary>가만히 있을 때 보이는 행 수(기본 8 — Word 와 같다).</summary>
    property MaxRows: Integer read FMaxRows write SetMaxRows default 8;

    /// <summary>크기를 골랐을 때.</summary>
    property OnPick: TTableSizePickEvent read FOnPick write FOnPick;
    /// <summary>격자가 자라거나 줄어 컨트롤 크기가 달라졌을 때 — 팝업이 따라오게 한다.</summary>
    property OnResized: TTableSizeResizeEvent read FOnResized write FOnResized;
  end;

/// <summary>격자를 팝업으로 띄워 표 크기를 고르게 한다.</summary>
/// <param name="AAnchor">팝업을 붙일 자리(<b>화면 좌표</b>). 이 사각형의 <b>왼쪽 아래</b>에 뜬다.</param>
/// <param name="ARows">고른 행 수. 취소하면 건드리지 않는다.</param>
/// <param name="ACols">고른 열 수. 취소하면 건드리지 않는다.</param>
/// <param name="AMaxRows">격자의 행 수(기본 8).</param>
/// <param name="AMaxCols">격자의 열 수(기본 10).</param>
/// <returns>골랐으면 True. 바깥을 누르거나 <c>Esc</c> 로 닫으면 False.</returns>
/// <remarks>
///   주의: <b>팝업이 닫힐 때까지 돌아오지 않는다</b>(<c>TPopupControl.ShowAt</c> 이 자체 모달
///   루프를 돈다). 그래서 부르는 쪽은 「띄우고 기다렸다가 값을 쓴다」로 곧게 적을 수 있다.
///   <para>주의: <b>UIA 패턴 메서드 안에서 직접 부르지 말 것</b> — 모달 루프가 UIA 클라이언트
///   스레드를 붙잡는다. 그 자리에서는 <c>PostMessage</c> 로 메인 스레드에 미룬다
///   (<c>TColorButton</c> 의 <c>CM_SCUIA_INVOKE</c> 와 같은 이유).</para>
/// </remarks>
function PickTableSize(const AAnchor: TRect; out ARows, ACols: Integer;
  AMaxRows: Integer = 8; AMaxCols: Integer = 10): Boolean;

resourcestring
  STableSizePickerTitle = '표 크기';
  STableSizePickerSizeFormat = '%d × %d 표';
  STableSizePickerUIAName = '표 크기 선택';

/// <summary>람다를 <see cref="TTableSizePickEvent"/>(<c>OnPick</c>, 인자가 같은 <c>OnResized</c> 에도) 로 바꾼다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인 — 보통 격자 자신. 주인이 해제될 때 람다도 풀린다.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TTableSizePickProc): TTableSizePickEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  System.UITypes,
  Winapi.Windows,
  Vcl.WinForms,   { Screen — 팝업이 화면 밖으로 나가지 않게 되돌린다 }
  Vcl.PopupControl,
  System.Lang,
  Vcl.ControlEvents;
{$ENDREGION}

type
  { 람다 하나를 쥐고 TTableSizePickEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TTableSizePickAdapter = class(TComponent)
  public
    Proc: TTableSizePickProc;
    procedure Invoke(ASender: TObject; ARows, ACols: Integer);
  end;

procedure TTableSizePickAdapter.Invoke(ASender: TObject; ARows, ACols: Integer);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(ASender, ARows, ACols);
end;

function MapEvent(AOwner: TComponent; const AProc: TTableSizePickProc): TTableSizePickEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TTableSizePickAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

const
  { 96DPI 기준 논리값 }
  TSP_PAD = 8;        { 바깥 여백 }
  TSP_GAP = 2;        { 칸 사이 }
  TSP_LABEL_H = 18;   { 안내 글 줄 높이 }

{$REGION 'TTableSizePicker'}

constructor TTableSizePicker.Create(AOwner: TComponent);
begin
  inherited;

  { 크기를 고르는 컨트롤이다 — 키보드로 닿을 수 있어야 한다. }
  TabStop := True;

  FCellSize := 18;
  FMaxCols := 10;
  FMaxRows := 8;
  FGrowCols := 20;
  FGrowRows := 20;
  FShownCols := FMaxCols;
  FShownRows := FMaxRows;
  FHoverCol := 0;
  FHoverRow := 0;

  RecalcSize;
end;

function TTableSizePicker.CellRect(ARow, ACol: Integer): TRect;
begin
  var LOrigin := GridOrigin;
  var LStep := Sc(FCellSize) + Sc(TSP_GAP);

  Result := Rect(LOrigin.X + (ACol - 1) * LStep, LOrigin.Y + (ARow - 1) * LStep,
    LOrigin.X + (ACol - 1) * LStep + Sc(FCellSize),
    LOrigin.Y + (ARow - 1) * LStep + Sc(FCellSize));
end;

procedure TTableSizePicker.ChangeScale(AM, AD: Integer; AIsDpiChange: Boolean);
begin
  inherited;

  { 칸 크기는 논리값이라 그대로 두고, 그것으로 계산한 <b>전체 크기</b>만 다시 잡는다. }
  RecalcSize;
end;

procedure TTableSizePicker.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  { 주의: 끄는 중에는 지우지 않는다 — 격자 밖으로 잠깐 나갔다 돌아오는 것은 흔한 동작이고,
    거기서 강조가 사라지면 「놓으면 무엇이 만들어지는지」를 알 수 없게 된다. }
  if FDragging then
  begin
    Exit;
  end;

  if (FHoverRow <> 0) or (FHoverCol <> 0) then
  begin
    FHoverRow := 0;
    FHoverCol := 0;
    Invalidate;
  end;
end;

procedure TTableSizePicker.DoPick(ARows, ACols: Integer);
begin
  if Assigned(FOnPick) then
  begin
    FOnPick(Self, ARows, ACols);
  end;
end;

function TTableSizePicker.GridOrigin: TPoint;
begin
  Result := Point(Sc(TSP_PAD), Sc(TSP_PAD));
end;

procedure TTableSizePicker.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 키보드로 처음 들어오면 1×1 부터 시작한다 — 아무것도 안 가리킨 상태에서 방향키를
    누르면 「아무 일도 안 일어난다」가 되기 때문이다. }
  var LRow := Max(1, FHoverRow);
  var LCol := Max(1, FHoverCol);

  case AKey of
    VK_LEFT:
      begin
        LCol := Max(1, LCol - 1);
      end;
    VK_RIGHT:
      begin
        { 주의: 키보드도 마우스와 같은 데까지 갈 수 있어야 한다 — 상한은 자라기 한계다. }
        LCol := Min(FGrowCols, LCol + 1);
      end;
    VK_UP:
      begin
        LRow := Max(1, LRow - 1);
      end;
    VK_DOWN:
      begin
        LRow := Min(FGrowRows, LRow + 1);
      end;
    VK_RETURN,
    VK_SPACE:
      begin
        if (FHoverRow >= 1) and (FHoverCol >= 1) then
        begin
          AKey := 0;

          { DoPick 뒤에는 이 컨트롤이 해제될 수 있다 — 값을 먼저 뜬다. }
          var LPickRow := FHoverRow;
          var LPickCol := FHoverCol;

          DoPick(LPickRow, LPickCol);
        end;

        Exit;
      end;
  else
    Exit;
  end;

  AKey := 0;

  GrowToCell(LRow, LCol);

  if (LRow <> FHoverRow) or (LCol <> FHoverCol) then
  begin
    FHoverRow := LRow;
    FHoverCol := LCol;
    Invalidate;
  end;
end;

function TTableSizePicker.LabelRect: TRect;
begin
  Result := Rect(Sc(TSP_PAD), Height - Sc(TSP_PAD) - Sc(TSP_LABEL_H),
    Width - Sc(TSP_PAD), Height - Sc(TSP_PAD));
end;

procedure TTableSizePicker.RawCellAt(AX, AY: Integer; out ARow, ACol: Integer);
begin
  ARow := 0;
  ACol := 0;

  var LOrigin := GridOrigin;
  var LStep := Sc(FCellSize) + Sc(TSP_GAP);

  if (LStep <= 0) or (AX < LOrigin.X) or (AY < LOrigin.Y) then
  begin
    Exit;
  end;

  { 주의: 칸 사이 틈에서도 <b>앞 칸</b>을 가리킨 것으로 친다 — 틈에 들어갈 때마다 강조가
    사라지면 격자가 깜빡이는 것처럼 보인다. }
  ACol := (AX - LOrigin.X) div LStep + 1;
  ARow := (AY - LOrigin.Y) div LStep + 1;
end;

procedure TTableSizePicker.CellAt(AX, AY: Integer; out ARow, ACol: Integer);
begin
  RawCellAt(AX, AY, ARow, ACol);

  if (ACol < 1) or (ACol > FShownCols) or (ARow < 1) or (ARow > FShownRows) then
  begin
    ARow := 0;
    ACol := 0;
  end;
end;

procedure TTableSizePicker.GrowToCell(ARow, ACol: Integer);
begin
  { 가리킨 칸보다 한 칸 더 보여 준다 — 끝에 닿았을 때 「더 갈 수 있다」가 보여야 한다. }
  { 주의: 늘릴 수 있는 한계(Grow*)가 처음 보이는 수(Max*)보다 작을 수 있다 — 그대로 EnsureRange 에 넣으면 최솟값이 최댓값보다
    커져 Debug 에서는 단언이, Release 에서는 30열 격자가 첫 호버에 20열로 줄었다. 한계는 둘 중 큰 쪽이다. }
  var LCols := EnsureRange(ACol + 1, FMaxCols, Max(FMaxCols, FGrowCols));
  var LRows := EnsureRange(ARow + 1, FMaxRows, Max(FMaxRows, FGrowRows));

  if (LCols = FShownCols) and (LRows = FShownRows) then
  begin
    Exit;
  end;

  FShownCols := LCols;
  FShownRows := LRows;

  RecalcSize;
  Invalidate;
end;

procedure TTableSizePicker.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 주의: <b>누른 자리에서 직접 센다 — 앞선 <c>MouseMove</c> 에 기대지 않는다.</b>
    <c>FHoverRow</c>/<c>FHoverCol</c> 는 마우스가 격자 <b>안으로 들어오는 움직임</b>이 한 번
    있어야 채워진다. 팝업이 커서 바로 아래에 떠서 움직임 없이 곧장 눌리면 둘 다 0 이라
    아무 일도 일어나지 않는다. }
  var LRow := 0;
  var LCol := 0;

  CellAt(AX, AY, LRow, LCol);

  if (LRow < 1) or (LCol < 1) then
  begin
    Exit;
  end;

  { 주의: <b>여기서 정하지 않는다 — 놓을 때 정한다.</b> 누르고 끌어서 크기를 키우는 것이
    이 격자의 주된 사용법이라, 누르는 순간 만들어 버리면 <b>끌
    기회가 없다</b>. 그냥 누르고 놓기(끌지 않기)도 같은 경로로 처리된다. }
  FDragging := True;
  FHoverRow := LRow;
  FHoverCol := LCol;

  Invalidate;
end;

procedure TTableSizePicker.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LRow := 0;
  var LCol := 0;

  if FDragging then
  begin
    { 끄는 동안에는 격자 밖까지 세어 자라게 한다. }
    RawCellAt(AX, AY, LRow, LCol);

    LRow := EnsureRange(LRow, 1, FGrowRows);
    LCol := EnsureRange(LCol, 1, FGrowCols);

    GrowToCell(LRow, LCol);
  end
  else
  begin
    CellAt(AX, AY, LRow, LCol);
  end;

  if (LRow <> FHoverRow) or (LCol <> FHoverCol) then
  begin
    FHoverRow := LRow;
    FHoverCol := LCol;
    Invalidate;
  end;
end;

procedure TTableSizePicker.CancelPointerTracking;
begin
  inherited;

  { 주의: 끌거나 누른 채 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 버튼 떼기가 오지 않는다. 그대로 두면 버튼 없이 마우스만 움직여도 고른 크기가 커서를 따라 바뀐다 — 상태를 내린다. }
  FDragging := False;
end;

procedure TTableSizePicker.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or not FDragging then
  begin
    Exit;
  end;

  FDragging := False;

  { 주의: <c>DoPick</c> 이 팝업을 닫고 <b>이 컨트롤을 해제</b>하는 자리다 — 부른 뒤에는 필드를
    만지지 않는다. 그래서 값을 먼저 지역으로 뜬다. }
  var LRow := FHoverRow;
  var LCol := FHoverCol;

  if (LRow < 1) or (LCol < 1) then
  begin
    Exit;
  end;

  DoPick(LRow, LCol);
end;

procedure TTableSizePicker.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(Theme('bg'));
  D2D.DrawRoundRectOutline(ClientRect, Sc(6), Theme('border'), 0.8);

  var LAccent := Theme('accent');
  var LBorder := Theme('border');
  var LRadius := Sc(2);

  for var LRow := 1 to FShownRows do
  begin
    for var LCol := 1 to FShownCols do
    begin
      var LRect := CellRect(LRow, LCol);
      var LOn := (LRow <= FHoverRow) and (LCol <= FHoverCol);

      if LOn then
      begin
        D2D.FillRoundRect(LRect, LRadius, LAccent, 0.30);
        D2D.DrawRoundRectOutline(LRect, LRadius, LAccent, 1.0);
      end
      else
      begin
        D2D.DrawRoundRectOutline(LRect, LRadius, LBorder, 0.9);
      end;
    end;
  end;

  D2D.SetFont(Font.Name, Font.Size);
  D2D.DrawTextRect(LabelRect, SizeText, taCenter, Theme('text.secondary'), 1.0, 0);

  { 주의: <b>이것을 빠뜨리면 <u>통째로 빈 화면</u>이 된다.</b> D2D 는 모아 둔 그리기를
    <c>EndDraw</c> 에서 화면에 올린다 — 안 부르면 한 픽셀도 나오지 않는데, 컨트롤은 멀쩡히
    살아 있어 마우스도 키보드도 동작한다. 「팝업은 뜨는데 아무것도 안 보인다」가 그 모습이다
    (저장소에서 네 번째 재발 — TRDesignerWorkspace·TRRuler·TAudioWaveform 에 이어). }
end;

procedure TTableSizePicker.RecalcSize;
begin
  var LStep := Sc(FCellSize) + Sc(TSP_GAP);

  { 마지막 칸 뒤의 틈은 여백이 대신하므로 한 번 뺀다. }
  var LWidth := Sc(TSP_PAD) * 2 + FShownCols * LStep - Sc(TSP_GAP);
  var LHeight := Sc(TSP_PAD) * 2 + FShownRows * LStep - Sc(TSP_GAP) + Sc(TSP_LABEL_H) + Sc(TSP_PAD);

  Width := LWidth;
  Height := LHeight;

  { 주의: <c>Align</c> 이 걸려 있으면(팝업의 <c>alClient</c>) 위의 대입은 곧 되돌려진다 —
    <b>담고 있는 쪽</b>이 따라와야 실제로 커진다. 그래서 알린다. }
  if Assigned(FOnResized) then
  begin
    FOnResized(Self, LWidth, LHeight);
  end;
end;

procedure TTableSizePicker.SetCellSize(AValue: Integer);
begin
  if (FCellSize = AValue) or (AValue < 6) then
  begin
    Exit;
  end;

  FCellSize := AValue;

  RecalcSize;
  Invalidate;
end;

procedure TTableSizePicker.SetGrowCols(AValue: Integer);
begin
  if (FGrowCols = AValue) or (AValue < 1) then
  begin
    Exit;
  end;

  FGrowCols := AValue;
end;

procedure TTableSizePicker.SetGrowRows(AValue: Integer);
begin
  if (FGrowRows = AValue) or (AValue < 1) then
  begin
    Exit;
  end;

  FGrowRows := AValue;
end;

procedure TTableSizePicker.SetMaxCols(AValue: Integer);
begin
  if (FMaxCols = AValue) or (AValue < 1) then
  begin
    Exit;
  end;

  FMaxCols := AValue;
  FShownCols := FMaxCols;

  if FHoverCol > FShownCols then
  begin
    FHoverCol := FShownCols;
  end;

  RecalcSize;
  Invalidate;
end;

procedure TTableSizePicker.SetMaxRows(AValue: Integer);
begin
  if (FMaxRows = AValue) or (AValue < 1) then
  begin
    Exit;
  end;

  FMaxRows := AValue;
  FShownRows := FMaxRows;

  if FHoverRow > FShownRows then
  begin
    FHoverRow := FShownRows;
  end;

  RecalcSize;
  Invalidate;
end;

function TTableSizePicker.SizeText: string;
begin
  if (FHoverRow < 1) or (FHoverCol < 1) then
  begin
    { 아직 아무 칸도 안 가리켰다 — 무엇을 하는 격자인지 알려 준다. }
    Exit(SRes(@STableSizePickerTitle));
  end;

  Result := SRes(@STableSizePickerSizeFormat, [FHoverRow, FHoverCol]);
end;

function TTableSizePicker.UIAElements: TUIAElements;
begin
  SetLength(Result, FShownRows * FShownCols);

  for var LRow := 1 to FShownRows do
  begin
    for var LCol := 1 to FShownCols do
    begin
      var LIndex := (LRow - 1) * FShownCols + (LCol - 1);
      var LRect := CellRect(LRow, LCol);
      var LTopLeft := ClientToScreen(LRect.TopLeft);
      var LBotRight := ClientToScreen(LRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := LIndex;
      LElement.Role := urListItem;
      LElement.Name := SRes(@STableSizePickerSizeFormat, [LRow, LCol]);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upInvoke];
      LElement.Row := LRow - 1;
      LElement.Col := LCol - 1;

      Result[LIndex] := LElement;
    end;
  end;
end;

procedure TTableSizePicker.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  { 칸은 펼칠 것이 없다(no-op). }
end;

procedure TTableSizePicker.UIAElementInvoke(const AId: Integer);
begin
  if (AId < 0) or (AId >= FShownRows * FShownCols) or (FShownCols < 1) then
  begin
    Exit;
  end;

  DoPick(AId div FShownCols + 1, AId mod FShownCols + 1);
end;

procedure TTableSizePicker.UIAElementSelect(const AId: Integer);
begin
  { 고르는 것이 곧 실행이다 — 따로 「선택」 상태를 두지 않는다. }
  UIAElementInvoke(AId);
end;

procedure TTableSizePicker.UIAElementToggle(const AId: Integer);
begin
  { 켜고 끄는 것이 아니다(no-op). }
end;

function TTableSizePicker.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

function TTableSizePicker.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TTableSizePicker.UIAExpandSelf(const AExpand: Boolean);
begin
  { no-op. }
end;

procedure TTableSizePicker.UIAInvoke;
begin
  { 격자 자체는 실행 대상이 아니다 — 칸이 대상이다(no-op). }
end;

function TTableSizePicker.UIAName: string;
begin
  Result := Hint;

  if Result = '' then
  begin
    Result := SRes(@STableSizePickerUIAName);
  end;
end;

function TTableSizePicker.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TTableSizePicker.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TTableSizePicker.UIARangeSetValue(const AValue: Double);
begin
  { no-op. }
end;

function TTableSizePicker.UIAReadOnly: Boolean;
begin
  Result := True;
end;

function TTableSizePicker.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TTableSizePicker.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TTableSizePicker.UIASelectSelf;
begin
  { no-op. }
end;

procedure TTableSizePicker.UIASetValue(const AValue: string);
begin
  { no-op. }
end;

function TTableSizePicker.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TTableSizePicker.UIAToggle;
begin
  { no-op. }
end;

function TTableSizePicker.UIAValue: string;
begin
  Result := SizeText;
end;

procedure TTableSizePicker.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  inherited;

  { 방향키·Enter 를 이 컨트롤이 직접 받는다 — 안 그러면 팝업이 먼저 먹는다. }
  AMsg.Result := AMsg.Result or DLGC_WANTARROWS or DLGC_WANTALLKEYS;
end;

{$ENDREGION}

function PickTableSize(const AAnchor: TRect; out ARows, ACols: Integer;
  AMaxRows: Integer = 8; AMaxCols: Integer = 10): Boolean;
var
  { 주의: <b>익명 메서드가 캡처하는 변수는 인라인으로 선언하지 않는다</b>(전역 규칙).
    골라 담을 자리가 클로저 밖으로 이어지지 않으면 격자는 뜨고 닫히는데 <b>고른 값이
    사라진다</b> — 화면만 보면 「격자는 되는데 표가 안 들어간다」로 보인다. }
  LPickedRows: Integer;
  LPickedCols: Integer;
  LPopup: TPopupControl;
  LWork: TRect;
begin
  Result := False;

  LPickedRows := 0;
  LPickedCols := 0;

  var LPicker := TTableSizePicker.Create(nil);
  try
    LPicker.MaxRows := AMaxRows;
    LPicker.MaxCols := AMaxCols;

    LPopup := TPopupControl.CreatePopup(LPicker);
    try
      LPicker.OnPick := MapEvent(LPicker,
        procedure(ASender: TObject; APickRows, APickCols: Integer)
        begin
          LPickedRows := APickRows;
          LPickedCols := APickCols;
          LPopup.ClosePopup;
        end);

      { 주의: <b>끌어서 격자가 자라면 팝업 창도 함께 커져야 한다.</b> 격자는 <c>alClient</c> 라
        스스로 커질 수 없다 — 담고 있는 창이 커져야 그만큼 자리가 난다.
        주의: 커진 뒤 화면 밖으로 나가면 왼쪽·위로 되민다. }
      LPicker.OnResized := MapEvent(LPicker,
        procedure(ASender: TObject; AWidth, AHeight: Integer)
        begin
          LPopup.ClientWidth := AWidth;
          LPopup.ClientHeight := AHeight;

          if LPopup.Left + LPopup.Width > LWork.Right then
          begin
            LPopup.Left := Max(LWork.Left, LWork.Right - LPopup.Width);
          end;

          if LPopup.Top + LPopup.Height > LWork.Bottom then
          begin
            LPopup.Top := Max(LWork.Top, LWork.Bottom - LPopup.Height);
          end;
        end);

      { 주의: 화면 밖으로 나가지 않게 되돌린다 — 상태 표시줄 근처의 툴바나 두 번째 모니터의
        아래쪽에서 격자가 잘려 보이는 것을 막는다. }
      var LX := AAnchor.Left;
      var LY := AAnchor.Bottom + 2;

      LWork := Screen.MonitorFromPoint(Point(AAnchor.Left, AAnchor.Bottom)).WorkareaRect;

      if LX + LPicker.Width > LWork.Right then
      begin
        LX := LWork.Right - LPicker.Width;
      end;

      if LY + LPicker.Height > LWork.Bottom then
      begin
        { 아래에 자리가 없으면 앵커 <b>위</b>로 올린다(가리지 않는다). }
        LY := AAnchor.Top - 2 - LPicker.Height;
      end;

      LPopup.ShowAt(Max(LWork.Left, LX), Max(LWork.Top, LY));
    finally
      { 팝업을 해제하기 <b>전에</b> 콘텐츠를 떼어 낸다 — 바깥 클릭으로 폼이 파괴될 때
        D2D 핸들을 쥔 자식의 해제 순서가 꼬여 AV 가 난다(Vcl.ColorButton 과 같은 규약). }
      LPicker.Parent := nil;
      LPicker.OnPick := nil;
      LPicker.OnResized := nil;
      LPopup.Free;
    end;
  finally
    LPicker.Free;
  end;

  if (LPickedRows >= 1) and (LPickedCols >= 1) then
  begin
    ARows := LPickedRows;
    ACols := LPickedCols;
    Result := True;
  end;
end;

var
  TableSizePickerResStrings: array[0..2] of TResStringItem;

initialization
  TableSizePickerResStrings[0].Res := @STableSizePickerTitle; TableSizePickerResStrings[0].Name := 'STableSizePickerTitle';
  TableSizePickerResStrings[1].Res := @STableSizePickerSizeFormat; TableSizePickerResStrings[1].Name := 'STableSizePickerSizeFormat';
  TableSizePickerResStrings[2].Res := @STableSizePickerUIAName; TableSizePickerResStrings[2].Name := 'STableSizePickerUIAName';
  RegisterLangStrings('Vcl.TableSizePicker', TableSizePickerResStrings);

finalization
  UnregisterLangStrings(TableSizePickerResStrings);

end.
