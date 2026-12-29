/// <summary>
///   컬럼을 <b>밴드</b>로 묶는 그리드. 밴드는 계층을 이룰 수 있다.
/// </summary>
/// <remarks>
///   주의: <c>TGrid</c> 를 상속하되 <b>배치 훅만 재정의</b>한다 — <c>BuildCellSlots</c> ·
///   <c>HeaderTotalHeight</c> · <c>HeaderBandsHeight</c> · <c>PaintHeaderBandArea</c>.
///   렌더·히트테스트·좌표 계산은 기반 그리드가 슬롯 목록만 보고 처리하므로, 여기서 긴 렌더
///   함수를 복제하지 않는다.
///
///   <para>주의: 밴드 정보를 <c>TGridColumn</c> 에 넣지 않고 이 클래스가 따로 들고 있는 이유는,
///   평면 그리드를 쓰는 사람에게 아무 의미 없는 속성이 오브젝트 인스펙터와 <c>.dfm</c> 에
///   노출되지 않게 하기 위해서다.</para>
///
///   <para>컬럼을 여러 <b>줄</b>로 쌓는 기능도 있다 — 밴드마다 <c>LineCount</c> 를 두고
///   <c>ColumnLine</c> 으로 컬럼을 어느 줄에 놓을지 정한다. 행 높이는 모든 밴드의
///   <c>LineCount</c> 중 최댓값으로 정해지며, 줄별 높이는 <c>LineWeight</c> 로 나눈다.
///   <b>주의: 이 문단은 오래 "다음 단계다" 라고 적혀 있었다</b> — 기능이 들어온 뒤 문서만
///   남아 있었다. 유닛 머리 주석은 무엇이 있는지 판단하는 첫 자료라 그대로 두면
///   있는 기능을 아무도 쓰지 않는다.</para>
/// </remarks>
unit Vcl.BandGrid;

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  System.UITypes,
  System.Classes,
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Winapi.Messages,   { TMessage · CM_MOUSELEAVE — 밴드 헤더를 떠날 때 호버를 지운다 }
  Vcl.WinControls,
  System.Json,
  System.JsonHelpers,
  System.Generics.Collections,
  Vcl.Glyphs,
  Vcl.Controls,
  Vcl.Grid,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>밴드 접기 글리프 한 변(96DPI 논리값).</summary>
  BAND_GLYPH_SIZE_96 = 12;
  /// <summary>글리프와 밴드 모서리 사이 여백(96DPI 논리값).</summary>
  BAND_GLYPH_PAD_96 = 3;

type
  /// <summary>밴드를 어느 쪽에 고정할지.</summary>
  TBandFixKind = (
    bfkNone,
    bfkLeft,
    bfkRight
  );

  TBandGrid = class;

  /// <summary>컬럼을 묶는 밴드 하나. 다른 밴드의 자식이 될 수 있다.</summary>
  TGridBand = class(TCollectionItem)
  private
    FCaption: string;
    FCollapsed: Boolean;
    FFixed: TBandFixKind;
    FLineCount: Integer;
    FParentIndex: Integer;
    FVisible: Boolean;
    procedure SetCaption(const AValue: string);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetFixed(AValue: TBandFixKind);
    procedure SetLineCount(AValue: Integer);
    procedure SetParentIndex(AValue: Integer);
    procedure SetVisible(AValue: Boolean);
    /// <summary>변경을 소유 그리드에 알린다.</summary>
    procedure NotifyGrid;
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>밴드 헤더에 표시할 텍스트.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   접힘 상태. 접으면 소속 컬럼 중 <b>첫 컬럼 하나만</b> 남고 나머지는 사라집니다.
    /// </summary>
    /// <remarks>
    ///   주의: 한 칸은 남겨 둔다 — 폭이 0 이 되면 밴드 자체가 화면에서 사라져 다시 펼 수가 없다.
    ///   하위 밴드가 있으면 그 아래 컬럼까지 함께 접힙니다.
    /// </remarks>
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    /// <summary>
    ///   이 밴드를 좌·우 어느 쪽에 고정할지. 소속 컬럼이 통째로 스크롤에서 빠집니다.
    /// </summary>
    /// <remarks>
    ///   주의: 밴드 고정은 그리드의 <c>FixedCols</c>(앞에서 몇 개) 규칙보다 <b>우선</b>합니다.
    ///   두 규칙이 한 컬럼에 겹치면 밴드 쪽이 이깁니다 — 밴드를 고정해 두고 컬럼 개수가
    ///   바뀔 때마다 <c>FixedCols</c> 를 맞추는 일이 없도록 하려는 것입니다.
    ///   하위 밴드는 부모의 고정을 따릅니다.
    /// </remarks>
    property Fixed: TBandFixKind read FFixed write SetFixed default bfkNone;
    /// <summary>이 밴드가 차지할 줄 수(기본 1). 2 이상이면 한 행이 여러 줄로 쌓입니다.</summary>
    property LineCount: Integer read FLineCount write SetLineCount default 1;
    /// <summary>부모 밴드 인덱스. -1 이면 최상위.</summary>
    property ParentIndex: Integer read FParentIndex write SetParentIndex default -1;
    /// <summary>표시 여부. 끄면 소속 컬럼도 함께 숨는다.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>밴드 컬렉션.</summary>
  TGridBands = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGridBand;
    procedure SetItem(AIndex: Integer; AValue: TGridBand);
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>컬렉션을 만든다.</summary>
    /// <param name="AOwner">소유 그리드.</param>
    constructor Create(AOwner: TBandGrid);

    /// <summary>빈 밴드를 추가한다.</summary>
    function Add: TGridBand;
    /// <summary>밴드를 추가한다.</summary>
    /// <param name="ACaption">헤더에 표시할 텍스트.</param>
    /// <param name="AParentIndex">부모 밴드 인덱스. -1 이면 최상위.</param>
    /// <returns>추가된 밴드.</returns>
    function AddBand(const ACaption: string; AParentIndex: Integer = -1): TGridBand;

    /// <summary>인덱스로 밴드에 접근합니다.</summary>
    property Items[AIndex: Integer]: TGridBand read GetItem write SetItem; default;
  end;

  /// <summary>컬럼이 어느 밴드의 몇 번째 줄에 있는지.</summary>
  TBandColumnInfo = record
    /// <summary>소속 밴드 인덱스. -1 이면 밴드 없음.</summary>
    BandIndex: Integer;
    /// <summary>밴드 안에서 몇 번째 줄인지. 기본 0.</summary>
    LineIndex: Integer;
  end;

  /// <summary>컬럼을 밴드로 묶는 그리드.</summary>
  [ComponentPlatforms(pfidWindows)]
  TBandGrid = class(TGrid)
  strict private
    FBands: TGridBands;
    FBandRowHeight: Integer;
    /// <summary>컬럼 인덱스별 밴드 소속. 컬럼 수만큼 늘어난다.</summary>
    FColumnInfo: TArray<TBandColumnInfo>;
    /// <summary><c>HeaderGroup</c> 에서 자동 변환한 밴드인지(사용자 정의와 구분).</summary>
    FAutoBands: Boolean;

    /// <summary>줄별 높이 가중치. 비어 있거나 0 이면 1 로 본다.</summary>
    FLineWeights: TArray<Integer>;

    { 밴드 헤더 드래그로 순서 바꾸기 }
    /// 끌고 있는 밴드. -1 이면 드래그 중이 아니다.
    FBandDrag: Integer;
    /// 지금 가리키는 놓을 자리 밴드. -1 이면 없음.
    FBandDropTarget: Integer;
    /// 마우스가 얹힌 밴드. -1 이면 없음(호버 표시 전용).
    FBandHot: Integer;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  GetColumnBand(ACol: Integer): Integer;
    function  GetLineWeight(ALine: Integer): Integer;
    procedure SetLineWeight(ALine, AValue: Integer);
    /// <summary>0..ACount-1 줄의 가중치 합. ACount 가 0 이면 0(누적 오프셋 계산용).</summary>
    function  LineWeightSum(ACount: Integer): Integer;
    function  GetColumnLine(ACol: Integer): Integer;
    procedure SetBandRowHeight(AValue: Integer);
    procedure SetBands(AValue: TGridBands);
    procedure SetColumnBand(ACol: Integer; AValue: Integer);
    procedure SetColumnLine(ACol: Integer; AValue: Integer);
    /// <summary>컬럼 수에 맞춰 매핑 배열을 늘린다(새 칸은 밴드 없음).</summary>
    procedure EnsureColumnInfo;
    /// <summary>
    ///   <c>HeaderGroup</c> 이 채워져 있고 밴드가 하나도 없으면 1단 밴드로 옮긴다.
    /// </summary>
    /// <remarks>
    ///   평면 그리드에서 밴드 그리드로 갈아탈 때 화면이 그대로 나오게 하는 다리다.
    ///   주의: 사용자가 밴드를 하나라도 만들면 동작하지 않는다 — 두 모델을 섞으면 어느 쪽이
    ///   이겼는지 화면만 보고 알 수 없다.
    /// </remarks>
    procedure AutoConvertHeaderGroups;
    /// <summary>밴드의 계층 깊이(최상위 = 1). 밴드가 없으면 0.</summary>
    function  BandDepth: Integer;
    /// <summary>밴드가 몇 단계 아래인지(최상위 = 0). 없는 밴드면 -1.</summary>
    function  BandLevel(ABandIndex: Integer): Integer;
    /// <summary>이 밴드나 조상 중 하나라도 숨겨져 있으면 True.</summary>
    function  IsBandHidden(ABandIndex: Integer): Boolean;
    /// <summary>이 밴드를 접히게 만드는 가장 <b>바깥쪽</b> 밴드. 접힘이 없으면 -1.</summary>
    /// <remarks>
    ///   주의: 가장 바깥이어야 한다. 부모가 접혀 있으면 자식이 펼쳐져 있어도 화면에는 부모의
    ///   첫 컬럼 하나만 남아야 하므로, 살아남을 칸을 정하는 기준도 부모다.
    /// </remarks>
    /// <param name="ABandIndex">대상 밴드.</param>
    function  OuterCollapsedBand(ABandIndex: Integer): Integer;
    /// <summary>밴드에 속한 첫 번째 보이는 컬럼. 없으면 -1.</summary>
    /// <param name="ABandIndex">대상 밴드(하위 밴드 소속 컬럼도 포함).</param>
    function  FirstBandColumn(ABandIndex: Integer): Integer;
    /// <summary>접힘 때문에 이 컬럼이 화면에서 빠지는지.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    function  IsColumnCollapsedAway(ACol: Integer): Boolean;
    /// <summary>이 밴드에 적용되는 고정 방향. 조상 중 가장 바깥쪽 지정이 이긴다.</summary>
    /// <param name="ABandIndex">대상 밴드.</param>
    function  BandFixKind(ABandIndex: Integer): TBandFixKind;
    /// <summary>컬럼에 적용되는 고정 방향(밴드 기준). 밴드 고정이 없으면 <c>bfkNone</c>.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    function  ColumnFixKind(ACol: Integer): TBandFixKind;
    /// <summary>밴드 고정을 쓰는 밴드가 하나라도 있는지.</summary>
    function  HasBandFixing: Boolean;
    /// <summary>
    ///   해당 레벨에서 컬럼을 덮는 밴드. 컬럼의 밴드가 더 깊으면 조상을 거슬러 올라간다.
    /// </summary>
    /// <remarks>주의: 그리기와 히트테스트가 같은 규칙을 써야 한다 — 어긋나면 안 눌리는 글리프가 된다.</remarks>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ALevel">밴드 레벨(0 = 최상위).</param>
    /// <returns>밴드 인덱스. 그 레벨에 밴드가 없으면 -1.</returns>
    function  BandAtLevel(ACol, ALevel: Integer): Integer;
    /// <summary>밴드에 속한 컬럼 구간. 소속 컬럼이 없으면 False.</summary>
    /// <param name="ABandIndex">대상 밴드.</param>
    /// <param name="AFirst">첫 컬럼 인덱스.</param>
    /// <param name="ALast">마지막 컬럼 인덱스.</param>
    function  BandColumnRange(ABandIndex: Integer; out AFirst, ALast: Integer): Boolean;
    /// <summary>좌표에 있는 밴드(레벨 포함). 밴드 영역이 아니면 -1.</summary>
    /// <param name="AX">컨트롤 좌표 X.</param>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    function  BandAtPos(AX, AY: Integer): Integer;
    /// <summary>밴드 캡션 칸 안에서 접기 글리프가 차지하는 사각형.</summary>
    /// <param name="ABandRect">밴드 한 덩어리의 사각형.</param>
    function  BandGlyphRect(const ABandRect: TRect): TRect;
    /// <summary>좌표에 있는 밴드의 접기 글리프를 찾는다.</summary>
    /// <param name="AX">컨트롤 좌표 X.</param>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    /// <returns>글리프 위이면 밴드 인덱스, 아니면 -1.</returns>
    function  BandGlyphAt(AX, AY: Integer): Integer;
    /// <summary>이 밴드를 부모로 삼는 <b>보이는</b> 밴드가 하나라도 있는지.</summary>
    /// <param name="ABandIndex">대상 밴드.</param>
    function  BandHasChildren(ABandIndex: Integer): Boolean;
    /// <summary>컬럼 헤더 한 줄의 높이(디바이스 픽셀).</summary>
    function  LineHeight: Integer;
    /// <summary>
    ///   컬럼이 행 안에서 차지하는 줄 범위.
    /// </summary>
    /// <remarks>
    ///   주의: 밴드마다 <c>LineCount</c> 가 다를 수 있다. 행 높이는 최댓값으로 정해지므로,
    ///   줄이 적은 밴드의 컬럼은 <b>세로로 늘어나야</b> 아래가 비지 않는다
    ///   (1줄 밴드 + 2줄 밴드 → 1줄 밴드의 컬럼이 2줄을 차지).
    /// </remarks>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="AStart">시작 줄(0-based).</param>
    /// <param name="ASpan">차지하는 줄 수.</param>
    procedure ColumnLineMetrics(ACol: Integer; out AStart, ASpan: Integer);
    /// <summary>다중 줄 배치를 만든다(<c>RowLineCount &gt; 1</c> 일 때만 쓴다).</summary>
    /// <param name="ASlots">채울 목록.</param>
    procedure BuildMultiLineSlots(var ASlots: TArray<TGridCellSlot>);
    function  IsBandsStored: Boolean;
  protected
    /// <summary>
    ///   열의 밴드·줄 소속(<c>ColumnBand</c>·<c>ColumnLine</c>)을 DFM 에 <c>ColumnBands</c>(열마다 「밴드:줄」, ; 로 잇는다)로 남긴다.
    ///   그래서 디자인 중에도 밴드 머리가 보인다.
    /// </summary>
    procedure DefineProperties(AFiler: TFiler); override;
    procedure ReadColumnBands(AReader: TReader);
    procedure WriteColumnBands(AWriter: TWriter);
    function  HasColumnBands: Boolean;
    /// <summary>디자인 중 밴드 머리 → 그 밴드, 나머지는 열 머리글(상속).</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    procedure BuildCellSlots(var ASlots: TArray<TGridCellSlot>); override;
    /// <summary>모든 밴드의 <c>LineCount</c> 중 최댓값. 밴드가 없으면 1.</summary>
    function  RowLineCount: Integer; override;
    function  HeaderTotalHeight: Integer; override;
    function  HeaderBandsHeight: Integer; override;
    function  ColumnHeaderTop(ACol, ABandTop, AColTop: Integer): Integer; override;
    function  ColumnHeaderBottom(ACol, AColTop, AColBot: Integer): Integer; override;
    procedure PaintHeaderBandArea(ATop, ABottom: Integer;
      AKind: TGridFixedKind; ABaseX, AClipLeft, AClipRight: Integer); override;
  protected
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MoveColumn(AFromIndex, AToIndex: Integer); override;
    /// <summary>
    ///   컬럼이 들어오거나 빠지면 <b>밴드 소속 배열을 같은 자리에서</b> 넣고 뺀다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>EnsureColumnInfo</c> 는 <b>늘리기만</b> 한다. 그래서 가운데 컬럼을 지우면
    ///   배열은 그대로 남고 <b>뒤쪽 컬럼의 소속이 통째로 한 칸씩 밀렸다</b> — 컬럼 하나를
    ///   지웠을 뿐인데 다른 컬럼들이 엉뚱한 밴드 아래로 옮겨 간다.
    ///   <para><c>MoveColumn</c> 은 같은 위험을 알고 처리하고 있었는데 <b>추가·삭제만
    ///   빠져 있었다</b> — 통지가 오지 않아 손댈 자리조차 없었기 때문이다.</para>
    /// </remarks>
    procedure ColumnNotify(AColumn: TGridColumn; AAction: TCollectionNotification); override;
    /// <summary>
    ///   밴드가 접혔거나 숨겨져 <b>화면에서 빠진 컬럼</b>은 나오지 않는 것으로 본다.
    /// </summary>
    /// <remarks>
    ///   주의: 이 재정의가 없어서 복사·내보내기에 <b>화면에 없는 열이 섞였고</b>, 붙여넣기는
    ///   <b>접힌 열에도 값을 썼다</b> — 사용자는 3열에 붙인다고 생각하는데 접혀 있는 9열이
    ///   함께 덮어써졌다.
    /// </remarks>
    function  IsColumnDisplayed(ACol: Integer): Boolean; override;
    procedure LineBounds(ARowHeight, ALine, ASpan: Integer; out AOffset, AHeight: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   기반의 배치(컬럼 폭·순서·표시·정렬·그룹)에 <b>밴드 상태</b>를 더해 담는다.
    /// </summary>
    /// <remarks>
    ///   주의: 밴드의 접힘·표시·고정과 <b>컬럼의 소속·줄</b>을 함께 담는다. 이것이 빠지면
    ///   컬럼 폭·순서는 돌아오는데 밴드만 펼쳐진 채 복원돼 오히려 더 헷갈린다.
    ///   <para>주의: 밴드는 <b>이름이 없어</b> 인덱스로 짝을 맞춘다 — 밴드 구성 자체가 달라진
    ///   뒤의 배치는 되돌리지 않는다(개수가 다르면 밴드 부분을 통째로 건너뛴다).
    ///   캡션으로 맞추면 번역된 순간 짝이 깨진다.</para>
    /// </remarks>
    function  SaveLayout: string; override;
    /// <summary>기반 배치를 복원한 뒤 밴드의 접힘·표시·고정과 컬럼의 밴드 소속·줄을 되돌린다.</summary>
    /// <remarks>주의: 저장 때와 밴드 수·컬럼 수가 다르면 해당 부분을 통째로 건너뛴다(인덱스로 짝을 맞추므로).</remarks>
    procedure LoadLayout(const AJson: string); override;

    /// <summary>배치·헤더를 다시 계산한다(밴드나 소속을 코드로 바꾼 뒤 호출).</summary>
    procedure BandsChanged;

    /// <summary>
    ///   행 안 <c>ALine</c> 번째 줄의 높이 가중치. 기본 1.
    /// </summary>
    /// <remarks>
    ///   주의: 절대 픽셀이 아니라 <b>비율</b>입니다. 행 전체 높이를 가중치 비로 나눠 갖습니다.
    ///   행 높이는 <c>OnGetRowHeight</c> 로 행마다 달라질 수 있으므로, 절대값으로 두면
    ///   합이 행 높이와 어긋납니다. 예: 2줄에 가중치 2,1 이면 위가 2/3, 아래가 1/3.
    /// </remarks>
    /// <param name="ALine">줄 인덱스(0-based).</param>
    property LineWeight[ALine: Integer]: Integer read GetLineWeight write SetLineWeight;
    /// <summary>밴드를 형제 밴드 자리로 옮깁니다. 소속 컬럼이 통째로 따라갑니다.</summary>
    /// <remarks>부모가 다른 밴드끼리는 옮기지 않습니다 — 계층이 깨집니다.</remarks>
    /// <param name="ASource">옮길 밴드.</param>
    /// <param name="ATarget">놓을 자리 밴드.</param>
    procedure MoveBand(ASource, ATarget: Integer);
    /// <summary>밴드를 접거나 편다.</summary>
    /// <param name="ABandIndex">대상 밴드.</param>
    /// <param name="ACollapsed">True 면 접는다.</param>
    procedure SetBandCollapsed(ABandIndex: Integer; ACollapsed: Boolean);
    /// <summary>접을 만한 밴드인지 — 남는 칸 외에 감출 것이 있어야 글리프를 띄운다.</summary>
    /// <param name="ABandIndex">대상 밴드.</param>
    function  BandCanCollapse(ABandIndex: Integer): Boolean;
    /// <summary>그리드의 명령에 밴드 명령을 더한다.</summary>
    procedure ListCommands(AList: TControlCommands); override;

    /// <summary>컬럼이 속한 밴드 인덱스. -1 이면 밴드 없음.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    property ColumnBand[ACol: Integer]: Integer read GetColumnBand write SetColumnBand;
    /// <summary>밴드가 지워지려 한다 — 컬럼의 소속 밴드 번호를 고친다. 밴드 컬렉션이 부른다.</summary>
    /// <param name="ABandIndex">지워질 밴드.</param>
    procedure BandRemoving(ABandIndex: Integer);
    /// <summary>컬럼이 밴드 안에서 몇 번째 줄인지.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    property ColumnLine[ACol: Integer]: Integer read GetColumnLine write SetColumnLine;
  published
    /// <summary>밴드 정의.</summary>
    property Bands: TGridBands read FBands write SetBands stored IsBandsStored;
    /// <summary>
    ///   밴드 줄 하나의 높이(96DPI 논리값).
    /// </summary>
    /// <remarks>
    ///   컬럼 헤더(<c>HeaderHeight</c>)와 따로 두는 이유는, 밴드 줄이 낮아야 계층이 읽히고
    ///   깊어질수록 헤더가 화면을 잡아먹기 때문이다.
    /// </remarks>
    property BandRowHeight: Integer read FBandRowHeight write SetBandRowHeight default 24;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.BandGridActions;
{$ENDREGION}

{$REGION 'TGridBand'}

constructor TGridBand.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FLineCount := 1;
  FParentIndex := -1;
  FVisible := True;
end;

procedure TGridBand.Assign(ASource: TPersistent);
begin
  if ASource is TGridBand then
  begin
    var LSrc := TGridBand(ASource);

    FCaption := LSrc.FCaption;
    FLineCount := LSrc.FLineCount;
    FParentIndex := LSrc.FParentIndex;
    FVisible := LSrc.FVisible;

    Changed(False);

    Exit;
  end;

  inherited;
end;

function TGridBand.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Exit(FCaption);
  end;

  Result := inherited GetDisplayName;
end;

procedure TGridBand.NotifyGrid;
begin
  if (Collection <> nil) and (TGridBands(Collection).Owner is TBandGrid) then
  begin
    TBandGrid(TGridBands(Collection).Owner).BandsChanged;
  end;
end;

procedure TGridBand.SetFixed(AValue: TBandFixKind);
begin
  if FFixed = AValue then
  begin
    Exit;
  end;

  FFixed := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed = AValue then
  begin
    Exit;
  end;

  FCollapsed := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetCaption(const AValue: string);
begin
  if FCaption = AValue then
  begin
    Exit;
  end;

  FCaption := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetLineCount(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FLineCount = AValue then
  begin
    Exit;
  end;

  FLineCount := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetParentIndex(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  { 주의: 자기 자신을 부모로 두면 계층 탐색이 무한 루프에 빠진다. }
  if AValue = Index then
  begin
    AValue := -1;
  end;

  if FParentIndex = AValue then
  begin
    Exit;
  end;

  FParentIndex := AValue;
  NotifyGrid;
end;

procedure TGridBand.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;
  NotifyGrid;
end;

{$ENDREGION}

{$REGION 'TGridBands'}

constructor TGridBands.Create(AOwner: TBandGrid);
begin
  inherited Create(AOwner, TGridBand);
end;

function TGridBands.Add: TGridBand;
begin
  Result := TGridBand(inherited Add);
end;

function TGridBands.AddBand(const ACaption: string; AParentIndex: Integer): TGridBand;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.ParentIndex := AParentIndex;
end;

function TGridBands.GetItem(AIndex: Integer): TGridBand;
begin
  Result := TGridBand(inherited Items[AIndex]);
end;

procedure TGridBands.SetItem(AIndex: Integer; AValue: TGridBand);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TGridBands.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 컬럼의 소속 밴드와 밴드의 부모는 <b>밴드 번호</b>로 적혀 있다. 밴드가 빠질 때 그 번호들을 고치지 않으면
    뒤 밴드의 컬럼이 전부 한 칸 옆 밴드로 가고 자식 밴드가 엉뚱한 부모에 붙는다. 빠지는 밴드를 가리키던 것은
    「없음」(-1)으로, 그 뒤의 번호는 하나씩 당긴다. }
  if (AAction = cnExtracting) and (Owner is TBandGrid) and
     not (csDestroying in TBandGrid(Owner).ComponentState) then
  begin
    var LGone := AItem.Index;

    for var I := 0 to Count - 1 do
    begin
      var LBand := TGridBand(inherited Items[I]);
      if LBand.FParentIndex = LGone then
      begin
        LBand.FParentIndex := -1;
      end
      else
      if LBand.FParentIndex > LGone then
      begin
        Dec(LBand.FParentIndex);
      end;
    end;

    TBandGrid(Owner).BandRemoving(LGone);
  end;

  inherited;
end;

procedure TGridBands.Update(AItem: TCollectionItem);
begin
  inherited;

  if Owner is TBandGrid then
  begin
    TBandGrid(Owner).BandsChanged;
  end;
end;

{$ENDREGION}

{$REGION 'TBandGrid'}

function TBandGrid.IsBandsStored: Boolean;
begin
  Result := Bands.Count > 0;
end;

constructor TBandGrid.Create(AOwner: TComponent);
begin
  FBandDrag := -1;
  FBandDropTarget := -1;
  FBandHot := -1;
  inherited;

  FBandRowHeight := 24;
  FBands := TGridBands.Create(Self);
end;

destructor TBandGrid.Destroy;
begin
  FreeAndNil(FBands);

  inherited;
end;

procedure TBandGrid.BandsChanged;
begin
  { 주의: <b>파괴 중에는 다시 재지 않는다.</b> 이 함수는 컬럼 컬렉션의 <c>Notify</c> 를 타고도
    불리는데, 소멸자가 <c>FreeAndNil(FBands)</c> 를 한 <b>뒤</b> <c>inherited</c> 가 컬럼을
    해제하면서 그 통지가 들어온다 — 그때 <c>UpdateMetrics</c> → <c>ContentTop</c> →
    <c>HeaderTotalHeight</c> → <c>RowLineCount</c> 가 <b>이미 해제된 FBands</b> 의 Count 를
    읽어 AV(Read of address $10)가 난다. UIA 콜백 안에서 나면 <c>RunMain</c> 이 삼켜
    화면에는 아무 일도 없어 보이고 로그 한 줄만 남는다.
    파괴 중에 배치를 다시 잴 이유는 없으므로 그냥 물러난다. }
  if (csDestroying in ComponentState) or not Assigned(FBands) then
  begin
    Exit;
  end;

  InvalidateCellSlots;
  UpdateMetrics;
  Invalidate;
end;

procedure TBandGrid.EnsureColumnInfo;
begin
  var LOld := Length(FColumnInfo);
  if LOld >= Columns.Count then
  begin
    Exit;
  end;

  SetLength(FColumnInfo, Columns.Count);
  for var I := LOld to High(FColumnInfo) do
  begin
    FColumnInfo[I].BandIndex := -1;
    FColumnInfo[I].LineIndex := 0;
  end;
end;

procedure TBandGrid.DefineProperties(AFiler: TFiler);
begin
  inherited;
  AFiler.DefineProperty('ColumnBands', ReadColumnBands, WriteColumnBands, HasColumnBands);
end;

function TBandGrid.HasColumnBands: Boolean;
begin
  for var LInfo in FColumnInfo do
  begin
    if (LInfo.BandIndex >= 0) or (LInfo.LineIndex > 0) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TBandGrid.WriteColumnBands(AWriter: TWriter);
begin
  EnsureColumnInfo;
  var SB := TStringBuilder.Create;
  try
    for var I := 0 to Columns.Count - 1 do
    begin
      if I > 0 then
      begin
        SB.Append(';');
      end;

      SB.Append(FColumnInfo[I].BandIndex).Append(':').Append(FColumnInfo[I].LineIndex);
    end;

    AWriter.WriteString(SB.ToString);
  finally
    SB.Free;
  end;
end;

procedure TBandGrid.ReadColumnBands(AReader: TReader);
begin
  var LParts := string(AReader.ReadString).Split([';']);
  EnsureColumnInfo;
  if Length(FColumnInfo) < Length(LParts) then
  begin
    SetLength(FColumnInfo, Length(LParts));
  end;

  for var I := 0 to High(LParts) do
  begin
    var LPair := LParts[I].Split([':']);
    FColumnInfo[I].BandIndex := StrToIntDef(LPair[0], -1);
    FColumnInfo[I].LineIndex := 0;
    if Length(LPair) > 1 then
    begin
      FColumnInfo[I].LineIndex := StrToIntDef(LPair[1], 0);
    end;
  end;
end;

function TBandGrid.GetColumnBand(ACol: Integer): Integer;
begin
  EnsureColumnInfo;

  if (ACol < 0) or (ACol > High(FColumnInfo)) then
  begin
    Exit(-1);
  end;

  Result := FColumnInfo[ACol].BandIndex;
end;

procedure TBandGrid.SetColumnBand(ACol: Integer; AValue: Integer);
begin
  EnsureColumnInfo;

  if (ACol < 0) or (ACol > High(FColumnInfo)) then
  begin
    Exit;
  end;

  if FColumnInfo[ACol].BandIndex = AValue then
  begin
    Exit;
  end;

  FColumnInfo[ACol].BandIndex := AValue;
  BandsChanged;
end;

function TBandGrid.GetColumnLine(ACol: Integer): Integer;
begin
  EnsureColumnInfo;

  if (ACol < 0) or (ACol > High(FColumnInfo)) then
  begin
    Exit(0);
  end;

  Result := FColumnInfo[ACol].LineIndex;
end;

procedure TBandGrid.SetColumnLine(ACol: Integer; AValue: Integer);
begin
  EnsureColumnInfo;

  if (ACol < 0) or (ACol > High(FColumnInfo)) then
  begin
    Exit;
  end;

  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FColumnInfo[ACol].LineIndex = AValue then
  begin
    Exit;
  end;

  FColumnInfo[ACol].LineIndex := AValue;
  BandsChanged;
end;

procedure TBandGrid.AutoConvertHeaderGroups;
begin
  { 사용자가 밴드를 정의했으면 손대지 않는다. }
  if (FBands.Count > 0) and not FAutoBands then
  begin
    Exit;
  end;

  { 주의: 자동 밴드는 배치를 다시 짤 때마다 새로 만든다. 사용자가 접거나 고정하거나 숨긴 것은 캡션을 열쇠로 들고 넘어간다 —
    그러지 않으면 접자마자(접기가 배치를 무효화한다) 도로 펴진다. }
  var LKeptCaptions: TArray<string>;
  var LKeptCollapsed: TArray<Boolean>;
  var LKeptFixed: TArray<TBandFixKind>;
  var LKeptVisible: TArray<Boolean>;

  if FAutoBands then
  begin
    for var I := 0 to FBands.Count - 1 do
    begin
      LKeptCaptions := LKeptCaptions + [FBands[I].Caption];
      LKeptCollapsed := LKeptCollapsed + [FBands[I].Collapsed];
      LKeptFixed := LKeptFixed + [FBands[I].Fixed];
      LKeptVisible := LKeptVisible + [FBands[I].Visible];
    end;

    FBands.Clear;
    FAutoBands := False;
  end;

  EnsureColumnInfo;

  var LCurrent := '';
  var LBandIndex := -1;
  var LUsed := 0;

  for var I := 0 to Columns.Count - 1 do
  begin
    var LGroup := Columns[I].HeaderGroup;
    if LGroup = '' then
    begin
      FColumnInfo[I].BandIndex := -1;
      LCurrent := '';
      LBandIndex := -1;

      Continue;
    end;

    if (LBandIndex < 0) or not SameText(LGroup, LCurrent) then
    begin
      LCurrent := LGroup;
      var LBand := FBands.AddBand(LGroup);
      LBandIndex := LBand.Index;
      FAutoBands := True;

      // 같은 캡션이 여럿일 수 있어 앞에서부터 차례로 짝짓는다.
      for var K := LUsed to High(LKeptCaptions) do
      begin
        if SameText(LKeptCaptions[K], LGroup) then
        begin
          // 필드에 바로 넣는다 — 설정자는 배치를 다시 무효화한다(지금이 그 배치를 짜는 중이다).
          LBand.FCollapsed := LKeptCollapsed[K];
          LBand.FFixed := LKeptFixed[K];
          LBand.FVisible := LKeptVisible[K];
          LUsed := K + 1;

          Break;
        end;
      end;
    end;

    FColumnInfo[I].BandIndex := LBandIndex;
    FColumnInfo[I].LineIndex := 0;
  end;
end;

procedure TBandGrid.BandRemoving(ABandIndex: Integer);
begin
  for var I := 0 to High(FColumnInfo) do
  begin
    if FColumnInfo[I].BandIndex = ABandIndex then
    begin
      FColumnInfo[I].BandIndex := -1;
    end
    else
    if FColumnInfo[I].BandIndex > ABandIndex then
    begin
      Dec(FColumnInfo[I].BandIndex);
    end;
  end;
end;

function TBandGrid.BandLevel(ABandIndex: Integer): Integer;
begin
  Result := -1;
  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  Result := 0;

  var LIndex := FBands[ABandIndex].ParentIndex;
  var LGuard := 0;

  while (LIndex >= 0) and (LIndex < FBands.Count) do
  begin
    Inc(Result);
    LIndex := FBands[LIndex].ParentIndex;

    { 주의: 부모 사슬이 순환하면 여기서 멈춘다 — SetParentIndex 가 자기 자신은 막지만
      A→B→A 같은 순환은 막지 못한다. }
    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;
end;

function TBandGrid.BandDepth: Integer;
begin
  Result := 0;

  for var I := 0 to FBands.Count - 1 do
  begin
    if IsBandHidden(I) then
    begin
      Continue;
    end;

    var LLevel := BandLevel(I);
    if LLevel + 1 > Result then
    begin
      Result := LLevel + 1;
    end;
  end;
end;

function TBandGrid.BandFixKind(ABandIndex: Integer): TBandFixKind;
begin
  Result := bfkNone;

  var LIndex := ABandIndex;
  var LGuard := 0;

  while (LIndex >= 0) and (LIndex < FBands.Count) do
  begin
    { 계속 올라간다 — 더 바깥에서 지정한 고정이 이긴다. }
    if FBands[LIndex].Fixed <> bfkNone then
    begin
      Result := FBands[LIndex].Fixed;
    end;

    LIndex := FBands[LIndex].ParentIndex;

    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;
end;

function TBandGrid.ColumnFixKind(ACol: Integer): TBandFixKind;
begin
  var LBand := GetColumnBand(ACol);

  if LBand < 0 then
  begin
    Exit(bfkNone);
  end;

  Result := BandFixKind(LBand);
end;

function TBandGrid.HasBandFixing: Boolean;
begin
  for var I := 0 to FBands.Count - 1 do
  begin
    if FBands[I].Fixed <> bfkNone then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TBandGrid.GetLineWeight(ALine: Integer): Integer;
begin
  if (ALine < 0) or (ALine > High(FLineWeights)) or (FLineWeights[ALine] <= 0) then
  begin
    Exit(1);
  end;

  Result := FLineWeights[ALine];
end;

procedure TBandGrid.SetLineWeight(ALine, AValue: Integer);
begin
  if ALine < 0 then
  begin
    Exit;
  end;

  if ALine > High(FLineWeights) then
  begin
    SetLength(FLineWeights, ALine + 1);
  end;

  if FLineWeights[ALine] = AValue then
  begin
    Exit;
  end;

  FLineWeights[ALine] := AValue;
  BandsChanged;
end;

function TBandGrid.LineWeightSum(ACount: Integer): Integer;
begin
  Result := 0;

  for var I := 0 to ACount - 1 do
  begin
    Result := Result + GetLineWeight(I);
  end;
end;

procedure TBandGrid.LineBounds(ARowHeight, ALine, ASpan: Integer;
  out AOffset, AHeight: Integer);
begin
  var LLines := RowLineCount;

  if LLines <= 1 then
  begin
    inherited LineBounds(ARowHeight, ALine, ASpan, AOffset, AHeight);

    Exit;
  end;

  var LStart := EnsureRange(ALine, 0, LLines);
  var LEnd := EnsureRange(ALine + ASpan, LStart, LLines);
  { 주의: 분모만 1 로 클램프한다 — 앞쪽 누적합은 0 이 정상이다(첫 줄 오프셋). }
  var LTotal := System.Math.Max(1, LineWeightSum(LLines));

  { 경계마다 비례식을 다시 쓴다 — 줄 높이를 구해 곱하면 자투리가 남는다. }
  AOffset := MulDiv(ARowHeight, LineWeightSum(LStart), LTotal);
  AHeight := MulDiv(ARowHeight, LineWeightSum(LEnd), LTotal) - AOffset;

  if AHeight < 1 then
  begin
    AHeight := 1;
  end;
end;

function TBandGrid.BandColumnRange(ABandIndex: Integer; out AFirst, ALast: Integer): Boolean;
begin
  AFirst := -1;
  ALast := -1;

  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit(False);
  end;

  EnsureColumnInfo;

  for var I := 0 to Columns.Count - 1 do
  begin
    var LBand := GetColumnBand(I);

    if LBand < 0 then
    begin
      Continue;
    end;

    var LWalk := LBand;
    var LGuard := 0;
    var LBelongs := False;

    // 부모·소속 번호가 범위를 벗어난 밴드(잘못 준 ParentIndex, 낡은 배치 파일)는 사슬의 끝으로 본다.
    while (LWalk >= 0) and (LWalk < FBands.Count) do
    begin
      if LWalk = ABandIndex then
      begin
        LBelongs := True;

        Break;
      end;

      LWalk := FBands[LWalk].ParentIndex;

      Inc(LGuard);
      if LGuard > FBands.Count then
      begin
        Break;
      end;
    end;

    if not LBelongs then
    begin
      Continue;
    end;

    if AFirst < 0 then
    begin
      AFirst := I;
    end;

    ALast := I;
  end;

  Result := AFirst >= 0;
end;

function TBandGrid.BandAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;

  var LDepth := BandDepth;

  if LDepth = 0 then
  begin
    Exit;
  end;

  var LTop := GetExtraTopHeight;
  var LRowH := MulDiv(FBandRowHeight, CurrentPPI, 96);

  if (AY < LTop) or (AY >= LTop + LDepth * LRowH) then
  begin
    Exit;
  end;

  var LLevel := (AY - LTop) div LRowH;

  { 그 X 에 있는 컬럼을 찾아 해당 레벨의 밴드를 묻는다 — 그리기와 같은 규칙이다. }
  for var LSlot in CellSlots do
  begin
    var LX := SlotScreenX(LSlot);

    if (AX >= LX) and (AX < LX + LSlot.Width) then
    begin
      Exit(BandAtLevel(LSlot.Col, LLevel));
    end;
  end;
end;

function TBandGrid.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  var LBand := BandAtPos(AX, AY);
  if (LBand >= 0) and (LBand < FBands.Count) then
  begin
    Exit(FBands[LBand]);
  end;

  Result := inherited DesignItemAt(AX, AY);
end;

function TBandGrid.SaveLayout: string;
begin
  var LRoot := TJsonHelper.TryParseObj(inherited SaveLayout);
  if LRoot = nil then
  begin
    LRoot := TJsonObject.Create;
  end;

  try
    var LBands := LRoot.A['bands'];
    for var I := 0 to FBands.Count - 1 do
    begin
      var LItem := LBands.AddObject;
      LItem.B['collapsed'] := FBands[I].Collapsed;
      LItem.B['visible'] := FBands[I].Visible;
      LItem.I['fixed'] := Ord(FBands[I].Fixed);
    end;

    { 컬럼의 밴드 소속·줄 — 컬럼 순서가 배치에 함께 담기므로 인덱스로 짝이 맞는다. }
    var LMap := LRoot.A['bandmap'];
    EnsureColumnInfo;
    for var I := 0 to Columns.Count - 1 do
    begin
      var LItem := LMap.AddObject;
      LItem.I['band'] := FColumnInfo[I].BandIndex;
      LItem.I['line'] := FColumnInfo[I].LineIndex;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TBandGrid.LoadLayout(const AJson: string);
begin
  inherited LoadLayout(AJson);

  if AJson = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;

  try
    var LBands := LRoot.PathArr('bands');

    { 주의: 개수가 다르면 밴드 구성 자체가 달라진 것이다 — 인덱스로 맞추면 엉뚱한 밴드가
      접힌다. 통째로 건너뛴다. }
    if Assigned(LBands) and (LBands.Count = FBands.Count) then
    begin
      for var I := 0 to FBands.Count - 1 do
      begin
        if (LBands.Types[I] <> jdtObject) then
        begin
          Continue;
        end;

        var LItem := LBands.O[I];
        FBands[I].Collapsed := LItem.Bool('collapsed', FBands[I].Collapsed);
        FBands[I].Visible := LItem.Bool('visible', FBands[I].Visible);
        FBands[I].Fixed := TBandFixKind(LItem.Int('fixed', Ord(FBands[I].Fixed)));
      end;
    end;

    var LMap := LRoot.PathArr('bandmap');
    if Assigned(LMap) and (LMap.Count = Columns.Count) then
    begin
      EnsureColumnInfo;
      for var I := 0 to Columns.Count - 1 do
      begin
        if (LMap.Types[I] <> jdtObject) then
        begin
          Continue;
        end;

        var LItem := LMap.O[I];
        FColumnInfo[I].BandIndex := LItem.Int('band', FColumnInfo[I].BandIndex);
        FColumnInfo[I].LineIndex := LItem.Int('line', FColumnInfo[I].LineIndex);
      end;
    end;

    BandsChanged;
  finally
    LRoot.Free;
  end;
end;

function TBandGrid.IsColumnDisplayed(ACol: Integer): Boolean;
begin
  Result := inherited IsColumnDisplayed(ACol);
  if not Result then
  begin
    Exit;
  end;

  { BuildCellSlots 와 <b>같은 판정</b>이다 — 그리는 규칙과 복사·내보내기 규칙이 어긋나면
    화면과 결과가 달라진다. }
  var LBand := GetColumnBand(ACol);
  if (LBand >= 0) and (IsBandHidden(LBand) or IsColumnCollapsedAway(ACol)) then
  begin
    Result := False;
  end;
end;

procedure TBandGrid.ColumnNotify(AColumn: TGridColumn; AAction: TCollectionNotification);
begin
  inherited ColumnNotify(AColumn, AAction);

  if not Assigned(AColumn) then
  begin
    Exit;
  end;

  var LIndex := AColumn.Index;

  case AAction of
    cnAdded:
      begin
        { 끝에 붙는 경우가 대부분이지만 가운데 삽입도 있다 — 그 자리에 빈 칸을 끼운다. }
        if (LIndex >= 0) and (LIndex < Length(FColumnInfo)) then
        begin
          SetLength(FColumnInfo, Length(FColumnInfo) + 1);
          for var I := High(FColumnInfo) downto LIndex + 1 do
          begin
            FColumnInfo[I] := FColumnInfo[I - 1];
          end;

          FColumnInfo[LIndex].BandIndex := -1;
          FColumnInfo[LIndex].LineIndex := 0;
        end;

        EnsureColumnInfo;
      end;

    { 주의: Columns.Delete 는 통지를 둘 보낸다(cnDeleting 뒤에 cnExtracting). 둘 다에서 빼면 소속 배열이 두 칸
      빠져 뒤 컬럼들의 밴드가 한 칸씩 어긋난다 — 기반 그리드와 같이 cnExtracting 에서만 뺀다. }
    cnExtracting:
      begin
        if (LIndex >= 0) and (LIndex <= High(FColumnInfo)) then
        begin
          for var I := LIndex to High(FColumnInfo) - 1 do
          begin
            FColumnInfo[I] := FColumnInfo[I + 1];
          end;

          SetLength(FColumnInfo, Length(FColumnInfo) - 1);
        end;
      end;
  end;

  BandsChanged;
end;

procedure TBandGrid.MoveColumn(AFromIndex, AToIndex: Integer);
begin
  { 주의: 밴드 소속은 컬럼과 나란한 배열이라 같은 방식으로 섞어야 한다. 그러지 않으면
    컬럼을 옮길 때마다 소속이 엉뚱한 컬럼에 붙는다. }
  EnsureColumnInfo;

  if (AFromIndex >= 0) and (AFromIndex <= High(FColumnInfo)) and
     (AToIndex >= 0) and (AToIndex <= High(FColumnInfo)) and (AFromIndex <> AToIndex) then
  begin
    var LTemp := FColumnInfo[AFromIndex];

    if AFromIndex < AToIndex then
    begin
      for var J := AFromIndex to AToIndex - 1 do
      begin
        FColumnInfo[J] := FColumnInfo[J + 1];
      end;
    end
    else
    begin
      for var J := AFromIndex downto AToIndex + 1 do
      begin
        FColumnInfo[J] := FColumnInfo[J - 1];
      end;
    end;

    FColumnInfo[AToIndex] := LTemp;
  end;

  inherited MoveColumn(AFromIndex, AToIndex);
  BandsChanged;
end;

procedure TBandGrid.MoveBand(ASource, ATarget: Integer);
begin
  if (ASource = ATarget) or (ASource < 0) or (ATarget < 0) then
  begin
    Exit;
  end;

  if (ASource >= FBands.Count) or (ATarget >= FBands.Count) then
  begin
    Exit;
  end;

  { 형제끼리만 옮긴다 — 부모가 다르면 계층이 깨진다. }
  if FBands[ASource].ParentIndex <> FBands[ATarget].ParentIndex then
  begin
    Exit;
  end;

  var LSrcFirst: Integer;
  var LSrcLast: Integer;
  var LTgtFirst: Integer;
  var LTgtLast: Integer;

  if not BandColumnRange(ASource, LSrcFirst, LSrcLast) then
  begin
    Exit;
  end;

  if not BandColumnRange(ATarget, LTgtFirst, LTgtLast) then
  begin
    Exit;
  end;

  var LCount := LSrcLast - LSrcFirst + 1;

  BeginUpdate;
  try
    if LSrcFirst < LTgtFirst then
    begin
      { 오른쪽으로 — 앞 컬럼을 타깃 끝으로 계속 보내면 블록이 통째로 밀린다. }
      for var I := 0 to LCount - 1 do
      begin
        MoveColumn(LSrcFirst, LTgtLast);
      end;
    end
    else
    begin
      { 왼쪽으로 — 순서를 지키려면 앞에서부터 하나씩 제자리에 꽂는다. }
      for var I := 0 to LCount - 1 do
      begin
        MoveColumn(LSrcFirst + I, LTgtFirst + I);
      end;
    end;
  finally
    EndUpdate;
  end;

  BandsChanged;
end;

procedure TBandGrid.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if (FBandDrag >= 0) and (ssLeft in AShift) then
  begin
    var LNew := BandAtPos(AX, AY);

    { 형제가 아니면 놓을 자리로 삼지 않는다. }
    if (LNew >= 0) and (LNew < FBands.Count) and
       (FBands[LNew].ParentIndex <> FBands[FBandDrag].ParentIndex) then
    begin
      LNew := -1;
    end;

    if LNew <> FBandDropTarget then
    begin
      FBandDropTarget := LNew;
      Invalidate;
    end;

    Exit;
  end;

  { 평시 밴드 헤더 호버 — 밴드 머리는 눌러서 접고 끌어서 옮기는 과녁인데, 마우스를
    올려도 아무 반응이 없어 그 사실이 화면에 드러나지 않았다. }
  var LHotBand := BandAtPos(AX, AY);
  if LHotBand <> FBandHot then
  begin
    FBandHot := LHotBand;
    Invalidate;
  end;

  inherited MouseMove(AShift, AX, AY);
end;

procedure TBandGrid.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FBandHot >= 0 then
  begin
    FBandHot := -1;
    Invalidate;
  end;
end;

procedure TBandGrid.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FBandDrag >= 0 then
  begin
    var LSource := FBandDrag;
    var LTarget := FBandDropTarget;

    FBandDrag := -1;
    FBandDropTarget := -1;

    if (LTarget >= 0) and (LTarget <> LSource) then
    begin
      MoveBand(LSource, LTarget);
    end
    else
    begin
      Invalidate;
    end;

    Exit;
  end;

  inherited MouseUp(AButton, AShift, AX, AY);
end;

function TBandGrid.OuterCollapsedBand(ABandIndex: Integer): Integer;
begin
  Result := -1;

  var LIndex := ABandIndex;
  var LGuard := 0;

  while (LIndex >= 0) and (LIndex < FBands.Count) do
  begin
    if FBands[LIndex].Collapsed then
    begin
      { 계속 올라간다 — 더 바깥에 접힌 밴드가 있으면 그쪽이 기준이다. }
      Result := LIndex;
    end;

    LIndex := FBands[LIndex].ParentIndex;

    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;
end;

function TBandGrid.FirstBandColumn(ABandIndex: Integer): Integer;
begin
  Result := -1;

  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  EnsureColumnInfo;

  for var I := 0 to Columns.Count - 1 do
  begin
    if not Columns[I].Visible then
    begin
      Continue;
    end;

    var LBand := GetColumnBand(I);
    if LBand < 0 then
    begin
      Continue;
    end;

    if IsBandHidden(LBand) then
    begin
      Continue;
    end;

    { 이 컬럼의 밴드 사슬에 대상 밴드가 있으면 소속이다. }
    var LWalk := LBand;
    var LGuard := 0;

    // 부모·소속 번호가 범위를 벗어난 밴드(잘못 준 ParentIndex, 낡은 배치 파일)는 사슬의 끝으로 본다.
    while (LWalk >= 0) and (LWalk < FBands.Count) do
    begin
      if LWalk = ABandIndex then
      begin
        Exit(I);
      end;

      LWalk := FBands[LWalk].ParentIndex;

      Inc(LGuard);
      if LGuard > FBands.Count then
      begin
        Break;
      end;
    end;
  end;
end;

function TBandGrid.IsColumnCollapsedAway(ACol: Integer): Boolean;
begin
  var LBand := GetColumnBand(ACol);

  if LBand < 0 then
  begin
    Exit(False);
  end;

  var LOuter := OuterCollapsedBand(LBand);

  if LOuter < 0 then
  begin
    Exit(False);
  end;

  { 접힌 밴드의 첫 컬럼 하나만 남긴다. }
  Result := ACol <> FirstBandColumn(LOuter);
end;

function TBandGrid.BandCanCollapse(ABandIndex: Integer): Boolean;
begin
  Result := False;

  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  { 이미 접혀 있으면 펼 수 있어야 하므로 글리프를 계속 띄운다. }
  if FBands[ABandIndex].Collapsed then
  begin
    Exit(True);
  end;

  { 남길 한 칸 말고 감출 것이 있어야 접는 뜻이 있다. }
  var LFirst := FirstBandColumn(ABandIndex);

  if LFirst < 0 then
  begin
    Exit;
  end;

  for var I := LFirst + 1 to Columns.Count - 1 do
  begin
    if not Columns[I].Visible then
    begin
      Continue;
    end;

    var LBand := GetColumnBand(I);
    if (LBand < 0) or IsBandHidden(LBand) then
    begin
      Continue;
    end;

    var LWalk := LBand;
    var LGuard := 0;

    // 부모·소속 번호가 범위를 벗어난 밴드(잘못 준 ParentIndex, 낡은 배치 파일)는 사슬의 끝으로 본다.
    while (LWalk >= 0) and (LWalk < FBands.Count) do
    begin
      if LWalk = ABandIndex then
      begin
        Exit(True);
      end;

      LWalk := FBands[LWalk].ParentIndex;

      Inc(LGuard);
      if LGuard > FBands.Count then
      begin
        Break;
      end;
    end;
  end;
end;

function TBandGrid.BandAtLevel(ACol, ALevel: Integer): Integer;
begin
  Result := GetColumnBand(ACol);

  var LGuard := 0;

  while (Result >= 0) and (BandLevel(Result) > ALevel) do
  begin
    Result := FBands[Result].ParentIndex;

    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;

  if (Result >= 0) and (BandLevel(Result) <> ALevel) then
  begin
    Result := -1;
  end;
end;

function TBandGrid.BandGlyphRect(const ABandRect: TRect): TRect;
begin
  var LSize := MulDiv(BAND_GLYPH_SIZE_96, CurrentPPI, 96);
  var LPad := MulDiv(BAND_GLYPH_PAD_96, CurrentPPI, 96);

  Result := Rect(ABandRect.Left + LPad, ABandRect.Top + LPad,
    ABandRect.Left + LPad + LSize, ABandRect.Top + LPad + LSize);

  { 밴드가 좁으면 글리프가 캡션을 다 밀어낸다 — 들어갈 자리가 없으면 빈 사각형. }
  if (Result.Right > ABandRect.Right) or (Result.Bottom > ABandRect.Bottom) then
  begin
    Result := TRect.Empty;
  end;
end;

procedure TBandGrid.SetBandCollapsed(ABandIndex: Integer; ACollapsed: Boolean);
begin
  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  FBands[ABandIndex].Collapsed := ACollapsed;
end;

function TBandGrid.BandGlyphAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  var LDepth := BandDepth;

  { 주의: 머리글을 감추면 밴드 줄도 그려지지 않는다 — 판정을 남겨 두면 보이지 않는 글리프가 데이터 첫 줄에서
    눌린다. 표시줄(왼쪽)도 밴드 위에 덮여 그려지므로 그 아래로 굴러 들어간 글리프는 누를 수 없다. }
  if (LDepth = 0) or (not ShowHeader) or (AX < IndicatorOffset) then
  begin
    Exit;
  end;

  { 굴러가는 구간이 보이는 범위 — 고정 영역 아래로 들어간 부분은 가려져 있다. }
  var LScrollLeft := IndicatorOffset;
  var LScrollRight := ClientWidth;
  var LCurFixed := gfkNone;

  for var LSlot in CellSlots do
  begin
    case LSlot.Fixed of
      gfkLeft:
        LScrollLeft := Max(LScrollLeft, SlotScreenX(LSlot) + LSlot.Width);

      gfkRight:
        LScrollRight := Min(LScrollRight, SlotScreenX(LSlot));
    end;
  end;

  var LTop := GetExtraTopHeight;
  var LRowH := MulDiv(FBandRowHeight, CurrentPPI, 96);
  var LLevel := (AY - LTop) div LRowH;

  if (AY < LTop) or (LLevel < 0) or (LLevel >= LDepth) then
  begin
    Exit;
  end;

  var LRowTop := LTop + LLevel * LRowH;
  var LSlots := CellSlots;

  { 주의: 그리기와 같은 규칙으로 묶는다 — BandAtLevel 을 공유하고 구간 누적 방식도 같다.
    한쪽만 고치면 보이는 글리프가 안 눌린다. }
  var LCurBand := -2;
  var LStartX := 0;
  var LEndX := 0;

  for var S := 0 to High(LSlots) do
  begin
    var LBand := BandAtLevel(LSlots[S].Col, LLevel);
    var LX := SlotScreenX(LSlots[S]);

    if LCurBand = -2 then
    begin
      LCurBand := LBand;
      LStartX := LX;
      LCurFixed := LSlots[S].Fixed;
    end
    else
    if (LBand <> LCurBand) or (LX <> LEndX) then
    begin
      { 구간이 끊겼다(밴드가 바뀌었거나 고정 영역 경계) — 여기서 한 덩어리를 판정한다. }
      if (LCurBand >= 0) and BandCanCollapse(LCurBand) and
         ((LCurFixed <> gfkNone) or ((AX >= LScrollLeft) and (AX < LScrollRight))) then
      begin
        var LBotA := LRowTop + LRowH;
        if not BandHasChildren(LCurBand) then
        begin
          LBotA := LTop + LDepth * LRowH;
        end;

        var LGlyphA := BandGlyphRect(Rect(LStartX, LRowTop, LEndX, LBotA));
        if not LGlyphA.IsEmpty and PtInRect(LGlyphA, Point(AX, AY)) then
        begin
          Exit(LCurBand);
        end;
      end;

      LCurBand := LBand;
      LStartX := LX;
      LCurFixed := LSlots[S].Fixed;
    end;

    LEndX := LX + LSlots[S].Width;
  end;

  { 마지막 덩어리 }
  if (LCurBand >= 0) and BandCanCollapse(LCurBand) and
     ((LCurFixed <> gfkNone) or ((AX >= LScrollLeft) and (AX < LScrollRight))) then
  begin
    var LBot := LRowTop + LRowH;
    if not BandHasChildren(LCurBand) then
    begin
      LBot := LTop + LDepth * LRowH;
    end;

    var LGlyph := BandGlyphRect(Rect(LStartX, LRowTop, LEndX, LBot));
    if not LGlyph.IsEmpty and PtInRect(LGlyph, Point(AX, AY)) then
    begin
      Exit(LCurBand);
    end;
  end;
end;

procedure TBandGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    var LBand := BandGlyphAt(AX, AY);

    if LBand >= 0 then
    begin
      SetBandCollapsed(LBand, not FBands[LBand].Collapsed);

      Exit;
    end;

    { 글리프가 아닌 밴드 캡션 — 끌어서 형제 밴드와 순서를 바꾼다. }
    var LDragBand := BandAtPos(AX, AY);

    if LDragBand >= 0 then
    begin
      FBandDrag := LDragBand;
      FBandDropTarget := -1;

      Exit;
    end;
  end;

  inherited MouseDown(AButton, AShift, AX, AY);
end;

function TBandGrid.IsBandHidden(ABandIndex: Integer): Boolean;
begin
  Result := True;
  if (ABandIndex < 0) or (ABandIndex >= FBands.Count) then
  begin
    Exit;
  end;

  var LIndex := ABandIndex;
  var LGuard := 0;

  while (LIndex >= 0) and (LIndex < FBands.Count) do
  begin
    if not FBands[LIndex].Visible then
    begin
      Exit(True);
    end;

    LIndex := FBands[LIndex].ParentIndex;

    Inc(LGuard);
    if LGuard > FBands.Count then
    begin
      Break;
    end;
  end;

  Result := False;
end;

function TBandGrid.BandHasChildren(ABandIndex: Integer): Boolean;
begin
  Result := False;
  if ABandIndex < 0 then
  begin
    Exit;
  end;

  for var I := 0 to FBands.Count - 1 do
  begin
    if (FBands[I].ParentIndex = ABandIndex) and not IsBandHidden(I) then
    begin
      Exit(True);
    end;
  end;
end;

function TBandGrid.RowLineCount: Integer;
begin
  Result := 1;

  for var I := 0 to FBands.Count - 1 do
  begin
    if IsBandHidden(I) then
    begin
      Continue;
    end;

    { 주의: 행 높이는 <b>모든 밴드의 최댓값</b>을 쓴다 — 밴드마다 높이가 다르면 같은 행이
      세로로 어긋난다. }
    if FBands[I].LineCount > Result then
    begin
      Result := FBands[I].LineCount;
    end;
  end;
end;

function TBandGrid.LineHeight: Integer;
begin
  // HeaderHeight 는 96DPI 논리값이다 — 한 줄 높이는 화면 px 로 쓴다.
  Result := MulDiv(HeaderHeight, CurrentPPI, 96);
end;

function TBandGrid.ColumnHeaderBottom(ACol, AColTop, AColBot: Integer): Integer;
begin
  { 다중 줄이면 자기가 차지하는 줄 수만큼만 쓴다 — 그러지 않으면 위 줄 헤더가 아래를 덮는다. }
  if RowLineCount > 1 then
  begin
    var LStart: Integer;
    var LSpan: Integer;
    ColumnLineMetrics(ACol, LStart, LSpan);

    Exit(Min(AColTop + LSpan * LineHeight, AColBot));
  end;

  Result := AColBot;
end;

procedure TBandGrid.ColumnLineMetrics(ACol: Integer; out AStart, ASpan: Integer);
begin
  var LTotal := RowLineCount;

  AStart := 0;
  ASpan := LTotal;

  var LBand := GetColumnBand(ACol);
  if LBand < 0 then
  begin
    { 밴드 없는 컬럼은 세로로 전부 차지한다. }
    Exit;
  end;

  var LBandLines := FBands[LBand].LineCount;
  if LBandLines < 1 then
  begin
    LBandLines := 1;
  end;

  if LBandLines > LTotal then
  begin
    LBandLines := LTotal;
  end;

  var LUnit := LTotal div LBandLines;
  if LUnit < 1 then
  begin
    LUnit := 1;
  end;

  var LLine := GetColumnLine(ACol);
  if (LLine < 0) or (LLine >= LBandLines) then
  begin
    LLine := 0;
  end;

  AStart := LLine * LUnit;

  { 마지막 줄이 나머지를 흡수한다 — 나누어떨어지지 않아도 바닥이 비지 않는다. }
  if LLine = LBandLines - 1 then
  begin
    ASpan := LTotal - AStart;
  end
  else
  begin
    ASpan := LUnit;
  end;
end;

procedure TBandGrid.BuildMultiLineSlots(var ASlots: TArray<TGridCellSlot>);
begin
  ASlots := nil;

  var LLines := RowLineCount;

  { 고정 종류마다 기준점이 다르므로 X 를 따로 누적한다(기반 구현과 같은 규약). }
  var LOriginX: array[TBandFixKind] of Integer;
  LOriginX[bfkNone] := 0;
  LOriginX[bfkLeft] := 0;
  LOriginX[bfkRight] := 0;

  var I := 0;

  while I < Columns.Count do
  begin
    if not Columns[I].Visible then
    begin
      Inc(I);

      Continue;
    end;

    var LBand := GetColumnBand(I);
    if (LBand >= 0) and (IsBandHidden(LBand) or IsColumnCollapsedAway(I)) then
    begin
      Inc(I);

      Continue;
    end;

    { 밴드 없는 컬럼은 한 칸을 세로로 다 쓴다 — 헤더가 밴드 영역까지 올라오는 것과 같은 취급. }
    if LBand < 0 then
    begin
      var LSolo := Default(TGridCellSlot);
      LSolo.Col := I;
      LSolo.Line := 0;
      LSolo.LineSpan := LLines;
      LSolo.X := LOriginX[bfkNone];
      LSolo.Width := MulDiv(Columns[I].Width, CurrentPPI, 96);
      LSolo.Fixed := gfkNone;

      ASlots := ASlots + [LSolo];
      LOriginX[bfkNone] := LOriginX[bfkNone] + LSolo.Width;
      Inc(I);

      Continue;
    end;

    var LFix := BandFixKind(LBand);

    { 같은 밴드에 속한 연속 컬럼을 모은다. }
    var LGroup: TArray<Integer>;
    var J := I;
    while J < Columns.Count do
    begin
      if not Columns[J].Visible then
      begin
        Inc(J);

        Continue;
      end;

      if GetColumnBand(J) <> LBand then
      begin
        Break;
      end;

      if IsColumnCollapsedAway(J) then
      begin
        Inc(J);

        Continue;
      end;

      LGroup := LGroup + [J];
      Inc(J);
    end;

    { 줄별 폭 합과 줄별 마지막 컬럼을 구한다. }
    var LLineW: TArray<Integer>;
    var LLineLast: TArray<Integer>;
    SetLength(LLineW, LLines);
    SetLength(LLineLast, LLines);

    for var K := 0 to High(LLineLast) do
    begin
      LLineLast[K] := -1;
    end;

    for var K := 0 to High(LGroup) do
    begin
      var LStart: Integer;
      var LSpan: Integer;
      ColumnLineMetrics(LGroup[K], LStart, LSpan);

      LLineW[LStart] := LLineW[LStart] + MulDiv(Columns[LGroup[K]].Width, CurrentPPI, 96);
      LLineLast[LStart] := LGroup[K];
    end;

    { 밴드 폭 = 가장 넓은 줄. }
    var LBandW := 0;
    for var K := 0 to High(LLineW) do
    begin
      if LLineW[K] > LBandW then
      begin
        LBandW := LLineW[K];
      end;
    end;

    { 줄마다 왼쪽부터 배치하고, 주의: 모자란 줄은 마지막 컬럼이 남는 폭을 먹는다 —
      빈칸을 남기면 밴드 오른쪽이 들쭉날쭉해진다. }
    var LLineX: TArray<Integer>;
    SetLength(LLineX, LLines);

    for var K := 0 to High(LGroup) do
    begin
      var LCol := LGroup[K];

      var LStart: Integer;
      var LSpan: Integer;
      ColumnLineMetrics(LCol, LStart, LSpan);

      var LW := MulDiv(Columns[LCol].Width, CurrentPPI, 96);
      if LCol = LLineLast[LStart] then
      begin
        LW := LBandW - LLineX[LStart];
      end;

      var LSlot := Default(TGridCellSlot);
      LSlot.Col := LCol;
      LSlot.Line := LStart;
      LSlot.LineSpan := LSpan;
      LSlot.X := LOriginX[LFix] + LLineX[LStart];
      LSlot.Width := LW;

      case LFix of
        bfkLeft:
          LSlot.Fixed := gfkLeft;

        bfkRight:
          LSlot.Fixed := gfkRight;
      else
        LSlot.Fixed := gfkNone;
      end;

      ASlots := ASlots + [LSlot];
      LLineX[LStart] := LLineX[LStart] + LW;
    end;

    LOriginX[LFix] := LOriginX[LFix] + LBandW;
    I := J;
  end;

  { 주의: 스크롤 영역 오프셋은 좌측 고정 폭을 포함해야 한다(기반 구현과 같은 규칙).
    빠뜨리면 좌측 고정이 있을 때 가운데 컬럼이 통째로 왼쪽으로 밀린다. }
  if LOriginX[bfkLeft] > 0 then
  begin
    for var S := 0 to High(ASlots) do
    begin
      if ASlots[S].Fixed = gfkNone then
      begin
        ASlots[S].X := ASlots[S].X + LOriginX[bfkLeft];
      end;
    end;
  end;
end;

procedure TBandGrid.BuildCellSlots(var ASlots: TArray<TGridCellSlot>);
begin
  AutoConvertHeaderGroups;
  EnsureColumnInfo;

  { 주의: 다중 줄은 배치가 통째로 다르다 — 컬럼 개수로 고정을 가르는 규칙은 줄이 섞이면
    의미를 잃으므로 쓰지 않는다. 대신 밴드 단위 고정(TGridBand.Fixed)을 쓴다. }
  if RowLineCount > 1 then
  begin
    BuildMultiLineSlots(ASlots);

    Exit;
  end;

  { 1단계는 배치를 바꾸지 않는다 — 컬럼은 여전히 한 줄로 나열되고 밴드는 헤더에만 나타난다.
    숨긴 밴드의 컬럼만 빼면 기반 구현과 같다. }
  inherited BuildCellSlots(ASlots);

  var LKept: TArray<TGridCellSlot>;
  for var S := 0 to High(ASlots) do
  begin
    var LBand := GetColumnBand(ASlots[S].Col);
    if (LBand >= 0) and (IsBandHidden(LBand) or IsColumnCollapsedAway(ASlots[S].Col)) then
    begin
      Continue;
    end;

    LKept := LKept + [ASlots[S]];
  end;

  { 주의: 밴드 고정은 그리드의 컬럼 개수 규칙을 덮어쓴다. 두 규칙이 한 컬럼에 겹치면
    밴드 쪽이 이긴다 — 밴드를 고정해 두고 컬럼이 늘 때마다 FixedCols 를 맞추는 일이
    없어야 한다. }
  var LBandFixed := HasBandFixing;

  if LBandFixed then
  begin
    for var S := 0 to High(LKept) do
    begin
      case ColumnFixKind(LKept[S].Col) of
        bfkLeft:
          LKept[S].Fixed := gfkLeft;

        bfkRight:
          LKept[S].Fixed := gfkRight;
      end;
    end;
  end;

  { 숨긴 컬럼이 있었으면 오프셋을 다시 매긴다 — 빼기만 하면 그 자리가 빈칸으로 남는다.
    밴드 고정으로 소속이 바뀌었을 때도 마찬가지다. }
  if LBandFixed or (Length(LKept) <> Length(ASlots)) then
  begin
    var LScrollX := 0;
    var LLeftX := 0;
    var LRightX := 0;

    for var S := 0 to High(LKept) do
    begin
      case LKept[S].Fixed of
        gfkLeft:
          begin
            LKept[S].X := LLeftX;
            LLeftX := LLeftX + LKept[S].Width;
          end;

        gfkRight:
          begin
            LKept[S].X := LRightX;
            LRightX := LRightX + LKept[S].Width;
          end;
      else
        begin
          LKept[S].X := LScrollX;
          LScrollX := LScrollX + LKept[S].Width;
        end;
      end;
    end;

    { 스크롤 영역은 좌측 고정 폭만큼 밀려 있다(기반 구현과 같은 규칙). }
    for var S := 0 to High(LKept) do
    begin
      if LKept[S].Fixed = gfkNone then
      begin
        LKept[S].X := LKept[S].X + LLeftX;
      end;
    end;
  end;

  ASlots := LKept;
end;

function TBandGrid.HeaderBandsHeight: Integer;
begin
  var LDepth := BandDepth;
  if LDepth = 0 then
  begin
    Exit(0);
  end;

  Result := LDepth * MulDiv(FBandRowHeight, CurrentPPI, 96);
end;

function TBandGrid.ColumnHeaderTop(ACol, ABandTop, AColTop: Integer): Integer;
begin
  { 주의: 밴드에 속하지 않은 컬럼은 밴드 영역까지 헤더를 끌어올린다. 그러지 않으면 그 컬럼 위에
    밴드 줄 수만큼 빈칸이 남아, 계층이 깊을수록 표가 비어 보인다. }
  if GetColumnBand(ACol) < 0 then
  begin
    Exit(ABandTop);
  end;

  { 다중 줄이면 자기 줄만큼 내려간다. }
  if RowLineCount > 1 then
  begin
    var LStart: Integer;
    var LSpan: Integer;
    ColumnLineMetrics(ACol, LStart, LSpan);

    Exit(AColTop + LStart * LineHeight);
  end;

  Result := AColTop;
end;

function TBandGrid.HeaderTotalHeight: Integer;
begin
  { 밴드 줄은 컬럼 헤더 <b>위에 더해진다</b> — 평면처럼 헤더 높이를 나눠 쓰지 않는다.
    계층이 깊어질수록 헤더가 그만큼 높아져야 밴드 캡션이 읽힌다.
    주의: 컬럼을 여러 줄로 쌓으면 컬럼 헤더 영역도 그만큼 늘어난다. }
  Result := inherited HeaderTotalHeight * RowLineCount + HeaderBandsHeight;
end;

procedure TBandGrid.PaintHeaderBandArea(ATop, ABottom: Integer;
  AKind: TGridFixedKind; ABaseX, AClipLeft, AClipRight: Integer);
var
  LDepth: Integer;
  LRowH: Integer;

  { 밴드 한 덩어리를 그린다. 주의: 자식이 없는 밴드는 밴드 영역 <b>끝까지</b> 늘린다 —
    그러지 않으면 얕은 밴드 아래에 남은 레벨만큼 빈칸이 생긴다(3단 계층에 1단 밴드를
    섞으면 바로 드러난다). }
  procedure PaintOneBand(ABand, AStartX, AEndX, ARowTop: Integer);
  begin
    if (ABand < 0) or (AEndX <= AClipLeft) or (AStartX >= AClipRight) then
    begin
      Exit;
    end;

    var LCellBot := ARowTop + LRowH;
    if not BandHasChildren(ABand) then
    begin
      LCellBot := ATop + LDepth * LRowH;
    end;

    var LBandRect := Rect(AStartX, ARowTop, AEndX, LCellBot);

    D2D.FillRect(LBandRect, Colors.HeaderBg);

    { 드래그 중 놓을 자리 — 끌고 있는 밴드는 흐리게, 놓을 자리는 강조한다.
      표시가 없으면 어디로 가는지 알 수 없어 끌 수가 없다. }
    if FBandDrag >= 0 then
    begin
      if ABand = FBandDropTarget then
      begin
        D2D.FillRect(LBandRect, Colors.Selection, 0.35);
      end
      else
      if ABand = FBandDrag then
      begin
        D2D.FillRect(LBandRect, Colors.Selection, 0.15);
      end;
    end
    else
    if ABand = FBandHot then
    begin
      { 끄는 중에는 위의 표시가 이미 자리를 말하고 있다 — 덧칠하면 놓을 자리와 헷갈린다. }
      D2D.FillRect(LBandRect, Colors.Selection, 0.12);
    end;

    var LTextLeft := AStartX + MulDiv(4, CurrentPPI, 96);

    { 접을 수 있는 밴드에만 토글을 띄운다 — 눌러도 아무 일이 없는 글리프는 거짓말이다. }
    if BandCanCollapse(ABand) then
    begin
      var LGlyph := BandGlyphRect(LBandRect);

      if not LGlyph.IsEmpty then
      begin
        TGlyphs.DrawExpand(D2D, LGlyph, not FBands[ABand].Collapsed, False, CurrentPPI,
          egkDefault, Colors.HeaderFont);
        LTextLeft := LGlyph.Right + MulDiv(2, CurrentPPI, 96);
      end;
    end;

    D2D.DrawTextRect(Rect(LTextLeft, ARowTop, AEndX - MulDiv(4, CurrentPPI, 96), LCellBot),
      FBands[ABand].Caption, taCenter, Colors.HeaderFont);
    D2D.DrawVLine(AEndX - 1, ARowTop, LCellBot, Colors.HeaderLine);
    D2D.DrawHLine(AStartX, AEndX, LCellBot - 1, Colors.HeaderLine);
  end;

begin
  LDepth := BandDepth;
  if LDepth = 0 then
  begin
    Exit;
  end;

  var LSlots := CellSlots;
  LRowH := MulDiv(FBandRowHeight, CurrentPPI, 96);

  { 레벨마다 한 줄씩 — 위가 최상위다. }
  for var LLevel := 0 to LDepth - 1 do
  begin
    var LRowTop := ATop + LLevel * LRowH;

    var LStartX := 0;
    var LEndX := 0;
    var LCurBand := -2;   // -2 = 아직 시작 안 함(-1 은 "밴드 없음"이라 쓸 수 없다)

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed <> AKind then
      begin
        Continue;
      end;

      var LBand := BandAtLevel(LSlots[S].Col, LLevel);
      var LX := ABaseX + LSlots[S].X;

      if LCurBand = -2 then
      begin
        LCurBand := LBand;
        LStartX := LX;
      end
      else
      if LBand <> LCurBand then
      begin
        PaintOneBand(LCurBand, LStartX, LEndX, LRowTop);

        LCurBand := LBand;
        LStartX := LX;
      end;

      LEndX := LX + LSlots[S].Width;
    end;

    { 마지막 묶음 }
    PaintOneBand(LCurBand, LStartX, LEndX, LRowTop);
  end;
end;

procedure TBandGrid.SetBandRowHeight(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FBandRowHeight = AValue then
  begin
    Exit;
  end;

  FBandRowHeight := AValue;
  BandsChanged;
end;

procedure TBandGrid.SetBands(AValue: TGridBands);
begin
  FBands.Assign(AValue);
end;

{$ENDREGION}

procedure TBandGrid.ListCommands(AList: TControlCommands);

  procedure Add(const AId: string; ACommand: TBandGridCommand);
  begin
    var Action := TBandGridAction.Create(nil);
    Action.Command := ACommand;
    AList.Add(AId, Action, [cpMenu]).HidesWhenOff := True;
  end;

begin
  inherited;
  AList.Line;
  Add('CollapseBand', bnCollapse);
  Add('ExpandBand', bnExpand);
  Add('CollapseAllBands', bnCollapseAll);
  Add('ExpandAllBands', bnExpandAll);
end;

end.
