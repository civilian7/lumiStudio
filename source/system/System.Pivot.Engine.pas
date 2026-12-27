/// <summary>
///   피벗 엔진 — 인메모리 큐브와 축 레이아웃.
/// </summary>
/// <remarks>
///   자료구조 전제 4가지:
///   1) leaf 셀 = (행 leaf, 열 leaf) 조합. 원본 행 하나는 정확히 하나의 leaf 셀에 속한다.
///   2) 슬롯은 희소 저장한다 — 첫 접촉 시에만 할당한다. 조합 폭발로 메모리가 터지는 것을 막는다.
///   3) 누적기는 측정별 typed 병렬 배열이다. Variant 셀을 쓰지 않는다.
///      측정 필드가 pfkCurrency 면 Currency, 그 외에는 Double 로 누적한다.
///   4) 행 leaf 마다 자기 슬롯 목록을 갖는다. 셀 집계는 행 leaf 집합을 훑으며
///      열 마스크로 거른다 — 전체 슬롯을 훑지 않는다.
///
///   구현 메모: 누적기(TMeasureStore)와 슬롯 참조(TSlotRef)는 TPivotEngine 의
///   nested private type(class 선언부의 private type 섹션)으로 둔다. Delphi 는
///   interface 섹션에서 forward 선언(TFoo = class;) 하고 implementation 섹션에서
///   완성하는 것을 허용하지 않는다(forward class 는 선언된 섹션 안에서만 완성
///   가능) — 그래서 별도 top-level 타입으로 분리하면서 "엔진 밖으로 나가지 않는다"
///   는 요구를 지키려면 nested private type 이 유일한 방법이다. 이 방식은 외부
///   유닛에서 타입 이름 자체를 아예 참조할 수 없어(진짜 캡슐화) 배열 필드를
///   그대로 노출해도 "프로퍼티 경유 접근" 규칙과 충돌하지 않는다.
///
///   축 트리(TPivotAxisNode)는 반대로 뷰가 읽어야 하므로 유닛 최상위 public
///   타입이다. 루트는 항상 Level = -1 인 보이지 않는 컨테이너이며, 평탄화 대상이
///   아니다 — RowLine/ColLine 으로 나오는 줄은 leaf 노드·접힌 노드·소계·총합계
///   뿐이다(자식을 펼쳐서 보여주는 중간 그룹 노드 자신은 줄이 되지 않고, 대신
///   Span 으로 하위 leaf 줄 수를 알려줘 헤더 병합에 쓰인다).
/// </remarks>
unit System.Pivot.Engine;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  System.Pivot.Types;
{$ENDREGION}

resourcestring
  /// <summary>축 값이 NULL(또는 빈 값)일 때 표시할 캡션. 번역을 받으려면 <c>SRes(@SPivotBlankCaption)</c> 로 읽는다.</summary>
  SPivotBlankCaption = '(비어 있음)';

const
  /// <summary>ProfileField 가 모으는 표본 값 최대 개수.</summary>
  PIVOT_PROFILE_SAMPLE_LIMIT = 8;

type
  /// <summary>축 트리의 노드 하나. 소계·총합계도 정식 노드다.</summary>
  TPivotAxisNode = class
  private
    FCaption: string;
    FChildren: TObjectList<TPivotAxisNode>;
    FExpanded: Boolean;
    FIsGrandTotal: Boolean;
    FIsTotal: Boolean;
    FLeaves: TArray<Integer>;
    FLevel: Integer;
    FMeasureIndex: Integer;
    FParent: TPivotAxisNode;
    FSpan: Integer;
  public
    /// <summary>빈 노드를 만든다. Expanded 는 기본 True(전부 펼쳐짐), MeasureIndex 는 기본 -1(측정 레벨이 아님).</summary>
    constructor Create;
    /// <summary>자식 노드 목록을 재귀적으로 해제한다.</summary>
    destructor Destroy; override;
    /// <summary>표시 캡션. 축 값이 NULL 이면 SPivotBlankCaption.</summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>하위 노드 목록. 그룹핑된(첫 등장) 순서를 유지하며, 이 노드가 소유·해제한다.</summary>
    property Children: TObjectList<TPivotAxisNode> read FChildren;
    /// <summary>펼쳐진 상태인지. False 면 평탄화에서 자식이 빠지고 이 노드 자신이 한 줄이 된다.</summary>
    property Expanded: Boolean read FExpanded write FExpanded;
    /// <summary>축 전체의 총합계 노드인지.</summary>
    property IsGrandTotal: Boolean read FIsGrandTotal write FIsGrandTotal;
    /// <summary>소계 또는 총합계 노드인지.</summary>
    property IsTotal: Boolean read FIsTotal write FIsTotal;
    /// <summary>이 노드가 포함하는 leaf 인덱스. 집계 범위가 된다.</summary>
    property Leaves: TArray<Integer> read FLeaves write FLeaves;
    /// <summary>축에서의 필드 레벨(0 부터). 소계 노드는 자신이 속한 형제들과 같은 레벨 값을 갖는다.</summary>
    property Level: Integer read FLevel write FLevel;
    /// <summary>측정 레벨 노드면 측정 인덱스, 아니면 -1.</summary>
    property MeasureIndex: Integer read FMeasureIndex write FMeasureIndex;
    /// <summary>부모 노드. 최상위 노드의 부모는 평탄화 대상이 아닌 내부 루트(Level = -1)다.</summary>
    property Parent: TPivotAxisNode read FParent write FParent;
    /// <summary>표시 중인 하위 leaf 라인 수. 헤더 병합 폭이 된다. RebuildLayout 이후에만 유효하다.</summary>
    property Span: Integer read FSpan write FSpan;
  end;

  /// <summary>평탄화된 축 한 줄. 그리드에서 실제로 그릴 행/열 하나에 대응한다.</summary>
  TPivotAxisLine = record
    /// <summary>이 줄이 가리키는 축 노드.</summary>
    Node: TPivotAxisNode;
    /// <summary>트리에서의 깊이(Node.Level 과 같다). 들여쓰기 등 표시에 쓴다.</summary>
    Depth: Integer;
  end;

  /// <summary>
  ///   RebuildCube 의 원본 순회 진행률을 알린다. 1% 단위로 호출된다.
  ///   ACancel 을 True 로 설정하면 그 시점에서 순회를 멈추고 큐브를 빈 상태로 되돌린다
  ///   (예외를 던지지 않는다 — 사용자 취소는 오류가 아니다).
  /// </summary>
  /// <param name="ASender">이벤트를 발생시킨 TPivotEngine</param>
  /// <param name="APercent">진행률(0~100)</param>
  /// <param name="ACancel">True 로 설정하면 재구성을 취소한다</param>
  TPivotProgressEvent = procedure(ASender: TObject; APercent: Integer; var ACancel: Boolean) of object;

  /// <summary>
  ///   피벗 엔진. 원본을 한 번 순회해 희소 큐브를 만들고(RebuildCube),
  ///   임의의 행 leaf 집합·열 마스크에 대해 재집계한다(Aggregate). 그 위에
  ///   축 트리를 구성하고 화면에 그릴 줄로 평탄화한다(RebuildLayout).
  /// </summary>
  TPivotEngine = class(TPersistent)
  private type
    /// <summary>측정 하나의 누적기. 값 종류에 따라 Currency, Variant(십진수), Double 가운데 한 계열만 쓴다.</summary>
    TMeasureStore = class
    private
      FKind: TPivotFieldKind;
    public
      /// <summary>슬롯별 기여 개수(non-null 값 개수). 0 이면 그 슬롯은 아직 값이 없다.</summary>
      Counts: TArray<Integer>;
      /// <summary>슬롯별 합계 — Double 계열.</summary>
      SumF: TArray<Double>;
      /// <summary>슬롯별 최솟값 — Double 계열.</summary>
      MinF: TArray<Double>;
      /// <summary>슬롯별 최댓값 — Double 계열.</summary>
      MaxF: TArray<Double>;
      /// <summary>슬롯별 정수인 값의 개수와 그 합·최솟값·최댓값 — Double 계열. 값이 모두 정수면 이것이 끝자리까지 맞다.</summary>
      WholeCounts: TArray<Integer>;
      SumI: TArray<Int64>;
      MinI: TArray<Int64>;
      MaxI: TArray<Int64>;
      /// <summary>슬롯별 합계 — Currency 계열.</summary>
      SumC: TArray<Currency>;
      /// <summary>슬롯별 최솟값 — Currency 계열.</summary>
      MinC: TArray<Currency>;
      /// <summary>슬롯별 최댓값 — Currency 계열.</summary>
      MaxC: TArray<Currency>;
      /// <summary>슬롯별 합계 — 십진 계열. 십진 Variant 끼리의 계산은 정확하다.</summary>
      SumD: TArray<Variant>;
      /// <summary>슬롯별 최솟값 — 십진 계열.</summary>
      MinD: TArray<Variant>;
      /// <summary>슬롯별 최댓값 — 십진 계열.</summary>
      MaxD: TArray<Variant>;
      /// <summary>슬롯별 <b>숫자로 읽힌</b> 값의 개수 — 합계·평균·최솟값·최댓값은 이것을 기준으로 한다.</summary>
      NumCounts: TArray<Integer>;
      /// <summary>측정 값 종류를 받아 빈 누적기를 만든다.</summary>
      /// <param name="AKind">측정 필드의 값 종류. pfkCurrency 면 Currency 계열, pfkDecimal 이면 Variant 계열, 그 외는
      ///   Double 계열로 누적한다</param>
      constructor Create(AKind: TPivotFieldKind);
      /// <summary>슬롯에 값 하나를 누적한다. NULL 은 호출 전에 걸러야 한다.</summary>
      /// <param name="ASlot">누적 대상 슬롯 인덱스</param>
      /// <param name="AValue">누적할 값(non-null 이어야 한다)</param>
      procedure Accumulate(ASlot: Integer; const AValue: Variant);
      /// <summary>슬롯 수에 맞춰 배열을 늘린다. 새 슬롯은 0 으로 채운다.</summary>
      /// <param name="ACount">늘릴 슬롯 총 개수</param>
      procedure Grow(ACount: Integer);
      /// <summary>이 측정이 Currency 로 누적되는지.</summary>
      /// <returns>Currency 계열이면 True, Double 계열이면 False</returns>
      function  IsCurrency: Boolean;
      /// <summary>이 측정이 십진 Variant 로 누적되는지.</summary>
      function  IsDecimal: Boolean;
    end;

    /// <summary>행 leaf 하나에 속한 (열 leaf, 슬롯) 쌍.</summary>
    TSlotRef = record
      /// <summary>이 슬롯이 속한 열 leaf 인덱스.</summary>
      ColLeaf: Integer;
      /// <summary>측정 누적기 병렬 배열에서의 슬롯 인덱스.</summary>
      Slot: Integer;
    end;

    /// <summary>
    ///   보고서 필터 하나를 큐브 재구성 동안 쓸 수 있게 미리 풀어 둔 것. 원본 필드 인덱스는
    ///   한 번만 찾고, 캡션별 판정은 <c>Memo</c> 에 남겨 같은 캡션의 목록 검색을 되풀이하지 않는다.
    /// </summary>
    TReportFilter = record
      /// <summary>원본 필드 인덱스.</summary>
      FieldIndex: Integer;
      /// <summary>허용 값 목록(필드의 FilterValues — 소유하지 않는다).</summary>
      Values: TStringList;
      /// <summary>캡션 → 허용 여부. 재구성이 끝나면 해제한다.</summary>
      Memo: TDictionary<string, Boolean>;
    end;

    /// <summary>
    ///   Top N 정렬용 항목. 집계값이 Null 이면 HasValue 를 False 로 두어 정렬에서 맨 뒤로
    ///   보내고, 백분율/합 누적에는 0 으로 취급한다.
    /// </summary>
    TTopEntry = record
      /// <summary>필터 대상 목록(형제 노드) 안에서의 원래 인덱스.</summary>
      Index: Integer;
      /// <summary>집계값. HasValue 가 False 면 0.</summary>
      Value: Double;
      /// <summary>집계값 그대로. 정렬은 이것으로 한다.</summary>
      Raw: Variant;
      /// <summary>집계값이 Null 이 아니었는지.</summary>
      HasValue: Boolean;
    end;
  private
    FCellCache: TDictionary<Int64, Variant>;
    FCollapsedColPaths: TStringList;
    FCollapsedRowPaths: TStringList;
    { 사용자가 편 노드의 경로 — 기본이 접힘(DefaultExpanded = False)일 때 편 것을 기억한다. }
    FExpandedColPaths: TStringList;
    FExpandedRowPaths: TStringList;
    FColLeafCount: Integer;
    FColLeafMap: TDictionary<string, Integer>;
    FColLeafValues: TArray<TArray<Variant>>;
    FColLines: TArray<TPivotAxisLine>;
    FColMasks: TArray<TArray<Boolean>>;
    FColRoot: TPivotAxisNode;
    FColTotalCache: TDictionary<Int64, Variant>;
    FDefaultExpanded: Boolean;
    FDrillThroughEnabled: Boolean;
    FFieldProfiles: TDictionary<Integer, TPivotFieldProfile>;
    FFields: TPivotFields;
    FGrandTotalCache: TDictionary<Int64, Variant>;
    FInRebuild: Boolean;
    FMaxAxisItems: Integer;
    FMeasureFields: TArray<TPivotField>;
    { 큐브를 만들 때의 행·열 필드 — 그 뒤 필드 구성이 달라졌는지 가리는 데 쓴다(CubeMatchesFields). }
    FCubeRowFields: TArray<TPivotField>;
    FCubeColFields: TArray<TPivotField>;
    FCubeBuilt: Boolean;
    FDestroying: Boolean;
    FPendingCube: Boolean;
    FPendingLayout: Boolean;
    FProfileDistinctLimit: Integer;
    FProfileRowLimit: Integer;
    FRebuildCubeCount: Integer;
    FRowLeafCount: Integer;
    FRowLeafMap: TDictionary<string, Integer>;
    FRowLeafSlots: TObjectList<TList<TSlotRef>>;
    FRowLeafValues: TArray<TArray<Variant>>;
    FRowLines: TArray<TPivotAxisLine>;
    FRowRoot: TPivotAxisNode;
    FRowTotalCache: TDictionary<Int64, Variant>;
    FShowAsCache: TDictionary<Int64, Variant>;
    FSlotCount: Integer;
    FSlotMap: TDictionary<UInt64, Integer>;
    FSlotRows: TObjectList<TList<Integer>>;
    FSource: IPivotDataSource;
    FStores: TObjectList<TMeasureStore>;
    FSuppressChanged: Boolean;
    FUpdateCount: Integer;

    FOnChanged: TNotifyEvent;
    FOnProgress: TPivotProgressEvent;
    /// <summary>
    ///   축 트리를 새로 만든 뒤(RebuildLayout) 접힘 목록에 따라 각 노드의 Expanded 를
    ///   되살린다. 목록에 없는 노드는 DefaultExpanded 값을 따른다.
    /// </summary>
    /// <param name="ANode">재귀 대상 노드(자식부터 적용한다)</param>
    /// <param name="ACollapsedPaths">이 축의 접힌 노드 경로 목록</param>
    procedure ApplyCollapsedState(ANode: TPivotAxisNode; ACollapsedPaths, AExpandedPaths: TStringList);
    function  CubeMatchesFields: Boolean;
    procedure FieldRemoving(ASender: TObject);
    /// <summary>레이블 필터 — 자식 노드의 Caption 이 조건을 통과하지 못하면 제거한다. Enabled=False 면 아무것도 하지 않는다.</summary>
    /// <param name="AChildren">형제 노드 목록(필터링 대상, 이 자리에서 직접 제거한다)</param>
    /// <param name="AFilter">필드의 레이블 필터 설정</param>
    procedure ApplyLabelFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotLabelFilter);
    /// <summary>
    ///   Top N 필터 — 집계값 기준으로 세운 뒤 상위/하위 N개(또는 백분율·합 누적 기준)만
    ///   남기고 나머지 형제 노드를 제거한다. Kind=ptkNone 이거나 Measure 가 범위를 벗어나면
    ///   아무것도 하지 않는다.
    /// </summary>
    /// <param name="AChildren">형제 노드 목록(필터링 대상, 이 자리에서 직접 제거한다)</param>
    /// <param name="AFilter">필드의 Top N 필터 설정</param>
    /// <param name="AIsRowAxis">행 축이면 True, 열 축이면 False — 집계 시 반대축을 무엇으로 채울지 결정한다</param>
    procedure ApplyTopFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotTopFilter; AIsRowAxis: Boolean);
    /// <summary>값 필터 — 집계값이 조건을 통과하지 못하면 제거한다. Enabled=False 이거나 Measure 가 범위를 벗어나면 아무것도 하지 않는다.</summary>
    /// <param name="AChildren">형제 노드 목록(필터링 대상, 이 자리에서 직접 제거한다)</param>
    /// <param name="AFilter">필드의 값 필터 설정</param>
    /// <param name="AIsRowAxis">행 축이면 True, 열 축이면 False — 집계 시 반대축을 무엇으로 채울지 결정한다</param>
    procedure ApplyValueFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotValueFilter; AIsRowAxis: Boolean);
    /// <summary>열 축 트리의 leaf 노드마다 측정별 자식 노드를 붙인다(MeasureCount > 1 일 때만 호출).</summary>
    /// <param name="ANode">재귀 대상 노드. 자식이 없으면 이 노드 아래에 측정 레벨을 붙인다</param>
    procedure AttachMeasureLevel(ANode: TPivotAxisNode);
    /// <summary>
    ///   축 노드 하나의 측정값을 구한다. 값 필터·Top N 판정 기준이며, 그 노드의 Leaves 와
    ///   전체 반대축(필터 적용 전)으로 Aggregate 한다.
    /// </summary>
    /// <param name="ANode">값을 구할 축 노드</param>
    /// <param name="AMeasure">측정 인덱스</param>
    /// <param name="AIsRowAxis">ANode 가 행 축 노드면 True, 열 축 노드면 False</param>
    /// <returns>집계값. 기여한 값이 없으면 Null</returns>
    function  AxisNodeMeasureValue(ANode: TPivotAxisNode; AMeasure: Integer; AIsRowAxis: Boolean): Variant;
    /// <summary>
    ///   ALeaves 를 AFields[AParent.Level + 1] 값으로 그룹핑해 AParent 의 자식으로 만들고,
    ///   재귀로 다음 레벨까지 채운다. 자식이 2개 이상이면 AParent 자신을 만든 필드의
    ///   TotalPosition 에 따라 소계 노드도 삽입한다.
    /// </summary>
    /// <param name="AParent">자식을 채울 노드. Leaves 도 이 호출에서 채워진다</param>
    /// <param name="AFields">축에 배치된 필드(레벨 순)</param>
    /// <param name="ALeafValues">leaf 인덱스별 필드값 배열(AFields 순서)</param>
    /// <param name="ALeaves">AParent 범위의 leaf 인덱스 목록</param>
    /// <param name="AIsRowAxis">행 축이면 True, 열 축이면 False — 값/Top N 필터의 반대축 판정에 쓴다</param>
    procedure BuildAxisChildren(AParent: TPivotAxisNode; const AFields: TArray<TPivotField>;
      const ALeafValues: TArray<TArray<Variant>>; const ALeaves: TArray<Integer>; AIsRowAxis: Boolean);
    /// <summary>
    ///   축 하나(행 또는 열)의 트리 전체를 만든다. 필드가 없으면 전체 leaf 를 담는 노드
    ///   하나만 두고 끝낸다(이미 총합이므로 총합계 노드는 만들지 않는다). 필드가 있으면
    ///   첫 필드의 TotalPosition 에 따라 루트 레벨에 총합계 노드를 추가한다. 레이블·값·Top N
    ///   필터로 형제가 전부 걸러져 자식이 하나도 남지 않으면 총합계도 만들지 않는다.
    /// </summary>
    /// <param name="ARoot">축의 내부 루트(Level = -1, 평탄화 대상 아님)</param>
    /// <param name="AFields">축에 배치된 필드(레벨 순)</param>
    /// <param name="ALeafValues">leaf 인덱스별 필드값 배열(AFields 순서)</param>
    /// <param name="ALeafCount">이 축의 전체 leaf 개수</param>
    /// <param name="AIsRowAxis">행 축이면 True, 열 축이면 False</param>
    procedure BuildAxisTree(ARoot: TPivotAxisNode; const AFields: TArray<TPivotField>;
      const ALeafValues: TArray<TArray<Variant>>; ALeafCount: Integer; AIsRowAxis: Boolean);
    /// <summary>축 값 하나를 표시 캡션으로 바꾼다.</summary>
    /// <param name="AValue">축 필드 값</param>
    /// <returns>NULL/빈 값이면 SPivotBlankCaption, 아니면 VarToStr</returns>
    function  CaptionOfValue(const AValue: Variant): string;
    /// <summary>큐브·레이아웃 자료구조를 모두 비운다. Source 교체 시와 RebuildCube 시작 시 호출한다.</summary>
    procedure ClearCube;
    /// <summary>자식이 있는 노드의 경로를 전부 수집한다. CollapseAll 이 현재 트리를 훑는 데 쓴다.</summary>
    /// <param name="ANode">재귀 대상 노드</param>
    /// <param name="ACollapsedPaths">경로를 채워 넣을 목록</param>
    procedure CollectCollapsiblePaths(ANode: TPivotAxisNode; ACollapsedPaths: TStringList);
    /// <summary>
    ///   지정한 열 라인의 총합 — 전체 행 leaf 와 그 열 라인의 마스크로 집계한다(그 열의 총합이지,
    ///   부모 소계가 아니다). psPercentOfColumnTotal 의 분모로 쓴다. (AColLine, AMeasure) 키로
    ///   FColTotalCache 에 캐시한다 — 넓은 행 구성에서 같은 열의 총합을 행마다 반복 집계하지
    ///   않기 위함이다.
    /// </summary>
    /// <param name="AColLine">열 라인 인덱스</param>
    /// <param name="AMeasure">측정 인덱스</param>
    /// <returns>집계값. 범위를 벗어나면 Null</returns>
    function  ColTotalValue(AColLine, AMeasure: Integer): Variant;
    /// <summary>분자·분모를 나눈다. 분자가 Null 이거나 분모가 Null·0 이면 0 대신 Null 을 돌려준다.</summary>
    /// <param name="ANumer">분자</param>
    /// <param name="ADenom">분모</param>
    /// <returns>ANumer / ADenom, 계산할 수 없으면 Null</returns>
    function  DivideOrNull(const ANumer, ADenom: Variant): Variant;
    /// <summary>지정한 맵에서 키에 대응하는 leaf 인덱스를 찾거나, 없으면 새로 만들어 돌려준다.</summary>
    function  EnsureLeaf(const AMap: TDictionary<string, Integer>; const AKey: string;
      var ACount: Integer): Integer;
    /// <summary>축 트리를 전위 순회로 평탄화해 라인 배열을 만든다.</summary>
    /// <param name="ARoot">축의 내부 루트. ARoot 자신은 줄이 되지 않고 자식부터 평탄화한다</param>
    /// <param name="ALines">결과를 채워 넣을 배열</param>
    procedure FlattenAxis(ARoot: TPivotAxisNode; var ALines: TArray<TPivotAxisLine>);
    /// <summary>
    ///   노드 하나를 평탄화한다. leaf 이거나 접혀 있으면 자신이 한 줄이 되고(Span := 1),
    ///   그렇지 않으면 자식을 재귀로 펼친 뒤 실제로 나온 leaf 줄 수를 Span 에 채운다.
    /// </summary>
    /// <param name="ANode">평탄화할 노드</param>
    /// <param name="AList">줄을 누적할 목록</param>
    procedure FlattenNode(ANode: TPivotAxisNode; AList: TList<TPivotAxisLine>);
    function  GetColLeafCount: Integer;
    function  GetColLineCount: Integer;
    function  GetMeasureCount: Integer;
    function  GetRowLeafCount: Integer;
    function  GetRowLineCount: Integer;
    /// <summary>
    ///   축 전체의 총합 — 전체 행 leaf 와 전체 열 마스크로 집계한다. psPercentOfGrandTotal 의
    ///   분모로 쓴다. AMeasure 키로 FGrandTotalCache 에 캐시한다 — 값 하나가 셀마다 반복
    ///   재집계되지 않게 한다.
    /// </summary>
    /// <param name="AMeasure">측정 인덱스</param>
    /// <returns>집계값</returns>
    function  GrandTotalValue(AMeasure: Integer): Variant;
    /// <summary>레이블 필터 연산자 하나를 캡션 문자열에 적용한다. 비교는 전부 대소문자 무시다.</summary>
    /// <param name="ACaption">축 항목의 표시 캡션</param>
    /// <param name="AFilter">레이블 필터 설정</param>
    /// <returns>조건을 통과하면 True</returns>
    function  LabelFilterPasses(const ACaption: string; AFilter: TPivotLabelFilter): Boolean;
    function  LeafKeyOf(const AValues: TArray<Variant>): string;
    /// <summary>
    ///   보고서 필터(pvaFilter 영역) 조건을 원본 행 하나에 적용한다. FilterValues 가 빈
    ///   필드는 전체 허용으로 취급한다.
    /// </summary>
    /// <param name="ARow">원본 행 인덱스</param>
    /// <param name="AFilters">PrepareReportFilters 로 미리 풀어 둔 필터</param>
    /// <returns>모든 보고서 필터 필드를 통과하면 True</returns>
    function  PassesReportFilters(ARow: Integer; const AFilters: TArray<TReportFilter>): Boolean;
    /// <summary>노드의 경로 문자열을 만든다. 레벨0 캡션부터 이 노드 캡션까지 #1 로 이어붙인다.</summary>
    /// <param name="ANode">경로를 만들 노드</param>
    /// <returns>접힘 목록의 키로 쓰는 경로 문자열. 루트(Level &lt; 0)면 빈 문자열</returns>
    function  PathOfNode(ANode: TPivotAxisNode): string;
    /// <summary>
    ///   보고서 필터 필드 중 FilterValues 가 있고 원본에 존재하는 것만 골라, 원본 필드 인덱스와
    ///   판정 메모를 준비한다. 결과의 Memo 는 호출자가 <c>ReleaseReportFilters</c> 로 해제한다.
    /// </summary>
    /// <returns>행마다 적용할 필터 목록</returns>
    function  PrepareReportFilters: TArray<TReportFilter>;
    /// <summary>
    ///   psRank 값을 계산한다. 지정한 열의 leaf 행 라인 값을 내림차순으로 세워 1부터 순위를
    ///   매긴다(동점은 같은 순위, 다음 순위는 건너뛴다). Null 값과 소계·총합계 라인은 Null.
    ///   한 번 호출되면 그 열의 모든 행 라인 순위를 FShowAsCache 에 한꺼번에 채워 넣는다 —
    ///   행마다 따로 부르면 O(N^2) 이 되는 것을 막는다.
    /// </summary>
    /// <param name="ARowLine">행 라인 인덱스</param>
    /// <param name="AColLine">열 라인 인덱스</param>
    /// <returns>1부터 시작하는 순위. 대상이 아니면 Null</returns>
    function  RankAt(ARowLine, AColLine: Integer): Variant;
    /// <summary>
    ///   노드의 Leaves 를 살아남은 자식들의 합집합으로 다시 계산한다. 레이블·값·Top N 필터가
    ///   자식을 제거한 뒤 반드시 호출해야 한다 — 그렇지 않으면 총합계·소계가 숨긴 항목까지
    ///   포함한다. BuildAxisChildren 의 재귀가 돌아오면서 이 갱신이 루트까지 전파된다.
    /// </summary>
    /// <param name="ANode">Leaves 를 다시 계산할 노드(그 시점의 Children 을 기준으로 삼는다)</param>
    procedure RecomputeLeaves(ANode: TPivotAxisNode);
    /// <summary>PrepareReportFilters 가 만든 메모 사전을 해제한다.</summary>
    /// <param name="AFilters">해제할 필터 목록</param>
    procedure ReleaseReportFilters(var AFilters: TArray<TReportFilter>);
    /// <summary>필드마다 원본 필드 인덱스를 찾는다. 원본에 없는 필드는 -1.</summary>
    /// <param name="AFields">찾을 필드</param>
    /// <returns>AFields 와 같은 순서의 원본 인덱스</returns>
    function  ResolveFieldIndexes(const AFields: TArray<TPivotField>): TArray<Integer>;
    /// <summary>
    ///   지정한 행 라인의 총합 — 그 행 라인의 Leaves 와 전체 열 마스크로 집계한다(그 행의
    ///   총합이지, 부모 소계가 아니다). psPercentOfRowTotal 의 분모로 쓴다. (ARowLine, AMeasure)
    ///   키로 FRowTotalCache 에 캐시한다 — 소계·총합계처럼 Leaves 가 넓은 행 라인을 여러
    ///   열에 걸쳐 그릴 때, 열 수만큼 같은 전체 집계를 반복하지 않기 위함이다.
    /// </summary>
    /// <param name="ARowLine">행 라인 인덱스</param>
    /// <param name="AMeasure">측정 인덱스</param>
    /// <returns>집계값. 범위를 벗어나면 Null</returns>
    function  RowTotalValue(ARowLine, AMeasure: Integer): Variant;
    /// <summary>
    ///   psRunningTotal 값을 계산한다. 지정한 열의 leaf 행 라인만 축 순서대로 훑어 현재
    ///   라인까지 누적한다. 소계·총합계 라인은 누계 대상에서 빼고 원값을 그대로 둔다.
    ///   한 번 호출되면 그 열의 모든 행 라인 누계를 FShowAsCache 에 한꺼번에 채워 넣는다 —
    ///   행마다 따로 부르면 O(N^2) 이 되는 것을 막는다.
    /// </summary>
    /// <param name="ARowLine">행 라인 인덱스</param>
    /// <param name="AColLine">열 라인 인덱스</param>
    /// <returns>누계값(측정이 Currency 면 Currency, 아니면 Double). 대상이 아니면 Null</returns>
    function  RunningTotalAt(ARowLine, AColLine: Integer): Variant;
    /// <summary>지정한 축 라인의 토글 대상 노드를 찾아 Expanded 를 바꾸고 접힘 목록을 갱신한 뒤 RebuildLayout 한다.</summary>
    /// <param name="ALines">대상 축의 평탄화된 라인 배열(FRowLines 또는 FColLines)</param>
    /// <param name="ACollapsedPaths">대상 축의 접힘 경로 목록</param>
    /// <param name="ALine">라인 인덱스. 범위를 벗어나면 무시한다</param>
    /// <param name="AExpanded">True 면 펼치고, False 면 접는다</param>
    procedure SetDrillThroughEnabled(const AValue: Boolean);
    procedure SetLineExpanded(const ALines: TArray<TPivotAxisLine>; ACollapsedPaths: TStringList;
      ALine: Integer; AExpanded: Boolean);
    procedure SetSource(const AValue: IPivotDataSource);
    function  SlotOf(ARowLeaf, AColLeaf: Integer): Integer;
    /// <summary>
    ///   AField.SortKind 에 따라 형제 노드(AChildren)를 정렬한다. pskNone 이면 기존 등장
    ///   순서를 그대로 유지한다. pskLabelAsc/pskLabelDesc 는 Caption 을 대소문자 무시로
    ///   비교하고, pskValueAsc/pskValueDesc 는 AField.SortMeasure 기준 집계값으로 비교한다
    ///   (SortMeasure 가 범위를 벗어나면 정렬을 무시한다). 집계값이 Null 인 항목은 오름차순·
    ///   내림차순 관계없이 항상 맨 뒤로 보낸다. TList.Sort 는 안정 정렬이 아니므로 원래
    ///   인덱스를 tie-breaker 로 써서 동점 항목의 순서가 호출마다 흔들리지 않게 한다.
    /// </summary>
    /// <param name="AChildren">정렬할 형제 노드 목록(소계·총합계가 붙기 전이어야 한다)</param>
    /// <param name="AField">이 레벨의 필드. SortKind/SortMeasure 를 읽는다</param>
    /// <param name="AIsRowAxis">행 축이면 True, 열 축이면 False — 값 정렬의 집계 기준축 판정에 쓴다</param>
    procedure SortAxisChildren(AChildren: TObjectList<TPivotAxisNode>; AField: TPivotField; AIsRowAxis: Boolean);
    /// <summary>토글 대상 노드를 찾는다. 자식이 없는 노드(leaf)는 부모로 한 단계 올라간다.</summary>
    /// <param name="ANode">축 라인이 가리키는 노드</param>
    /// <returns>접고 펼 수 있는 노드. 없으면(루트에 닿거나 자식이 없으면) nil</returns>
    function  ToggleTargetOf(ANode: TPivotAxisNode): TPivotAxisNode;
    /// <summary>값 필터 연산자 하나를 집계값에 적용한다. 집계값이 Null 이면 항상 False.</summary>
    /// <param name="AValue">노드의 집계값(AxisNodeMeasureValue 결과)</param>
    /// <param name="AFilter">값 필터 설정</param>
    /// <returns>조건을 통과하면 True</returns>
    function  ValueFilterPasses(const AValue: Variant; AFilter: TPivotValueFilter): Boolean;
    /// <summary>원본 행 하나에서 지정한 필드들의 값을 꺼낸다. 인덱스가 음수면 Null.</summary>
    /// <param name="ARow">원본 행 인덱스</param>
    /// <param name="AFieldIndexes">ResolveFieldIndexes 로 미리 찾아 둔 원본 필드 인덱스</param>
    /// <returns>필드 순서대로의 값</returns>
    function  ValuesOf(ARow: Integer; const AFieldIndexes: TArray<Integer>): TArray<Variant>;
  protected
    /// <summary>
    ///   OnChanged 이벤트를 발생시키는 보호된 가상 디스패처. RebuildCube/RebuildLayout 이
    ///   실제로 재계산을 수행한 뒤(지연된 요청이 EndUpdate 에서 풀린 경우 포함) 한 번만 호출된다.
    ///   EndUpdate 가 큐브+레이아웃을 연달아 수행하는 동안은 FSuppressChanged 로 개별 호출을
    ///   억제하고, 두 단계가 모두 끝난 뒤 스스로 한 번만 호출한다.
    /// </summary>
    procedure DoChanged; virtual;
    /// <summary>
    ///   OnProgress 이벤트를 발생시키는 보호된 가상 디스패처. RebuildCube 의 원본 순회에서
    ///   1% 단위로 호출된다. 핸들러가 없으면(Assigned 검사만 하고 곧바로 돌아오므로)
    ///   아무 비용도 들지 않는다.
    /// </summary>
    /// <param name="APercent">진행률(0~100)</param>
    /// <returns>핸들러가 ACancel 을 True 로 설정했으면 True(재구성을 취소해야 한다)</returns>
    function  DoProgress(APercent: Integer): Boolean; virtual;
  public
    /// <summary>엔진을 만든다. AOwner 는 Fields 컬렉션의 소유자로 그대로 전달된다.</summary>
    /// <param name="AOwner">Fields 컬렉션 소유자. 없으면 nil 가능</param>
    constructor Create(AOwner: TPersistent);
    /// <summary>Fields 컬렉션과 큐브·레이아웃 자료구조를 해제한다.</summary>
    destructor Destroy; override;
    /// <summary>
    ///   행 leaf 집합과 열 마스크에 해당하는 슬롯을 재집계한다.
    ///   소계·총합계도 이 함수로 얻는다(하위 집계값을 다시 합치지 않는다).
    /// </summary>
    /// <param name="AMeasure">측정 인덱스</param>
    /// <param name="ARowLeaves">포함할 행 leaf 인덱스</param>
    /// <param name="AColMask">열 leaf 포함 여부 마스크. 길이는 ColLeafCount</param>
    /// <returns>집계값. 기여한 값이 하나도 없으면 Null</returns>
    function  Aggregate(AMeasure: Integer; const ARowLeaves: TArray<Integer>;
      const AColMask: TArray<Boolean>): Variant;
    /// <summary>
    ///   재계산을 미루기 시작한다. 중첩 호출을 허용하는 카운터이며, EndUpdate 가 카운터를
    ///   0 으로 내릴 때만 밀린 요청을 수행한다.
    /// </summary>
    procedure BeginUpdate;
    /// <summary>
    ///   행·열 축 전체를 접는다. 자식이 있는 모든 노드(모든 레벨)를 접힘 목록에 넣은 뒤
    ///   RebuildLayout 한다.
    /// </summary>
    procedure CollapseAll;
    /// <summary>지정한 열 라인의 토글 대상 노드를 접는다. RebuildLayout 만 호출한다.</summary>
    /// <param name="ALine">열 라인 인덱스. 범위를 벗어나거나 대상이 없으면 무시한다</param>
    procedure CollapseCol(ALine: Integer);
    /// <summary>지정한 행 라인의 토글 대상 노드를 접는다. RebuildLayout 만 호출한다.</summary>
    /// <param name="ALine">행 라인 인덱스. 범위를 벗어나거나 대상이 없으면 무시한다</param>
    procedure CollapseRow(ALine: Integer);
    /// <summary>지정한 인덱스의 열 라인을 돌려준다. RebuildLayout 이후에만 유효하다.</summary>
    /// <param name="AIndex">0 이상 ColLineCount 미만의 인덱스</param>
    /// <returns>해당 열 라인</returns>
    function  ColLine(AIndex: Integer): TPivotAxisLine;
    /// <summary>
    ///   지정한 원본 행 인덱스들만 담은 새 소스를 만든다. 필드 구성(이름·캡션·종류)은
    ///   Source 와 동일하게 맞추고, 지정한 행만 그 순서대로 값을 복사한다.
    ///   DrillThrough 가 돌려준 행 인덱스를 그대로 넘겨 쓰는 용도다.
    /// </summary>
    /// <param name="ARowIndexes">복사할 원본 행 인덱스 목록. 순서대로 복사된다</param>
    /// <returns>
    ///   필드 구성이 원본과 같은 새 소스. Source 가 nil 이거나 ARowIndexes 가 비어 있으면
    ///   행이 0 개인 소스를 돌려준다(nil 이 아니다). ARowIndexes 에 범위를 벗어난 값이
    ///   섞여 있으면 그 항목만 건너뛴다
    /// </returns>
    function  CreateDrillSource(const ARowIndexes: TArray<Integer>): IPivotDataSource;
    /// <summary>
    ///   지정한 셀(행 라인·열 라인 교차점)에 기여한 원본 행 인덱스를 되짚는다. 소계·
    ///   총합계 셀은 하위 leaf 들의 합집합이다. 행 라인의 Leaves 와 열 라인의 마스크로
    ///   슬롯을 골라 슬롯별로 모아 둔 원본 행 인덱스를 합친다.
    /// </summary>
    /// <param name="ARowLine">행 라인 인덱스</param>
    /// <param name="AColLine">열 라인 인덱스</param>
    /// <returns>
    ///   기여한 원본 행 인덱스(오름차순, 중복 없음). DrillThroughEnabled 가 False 이거나
    ///   라인 인덱스가 범위를 벗어나면 빈 배열
    /// </returns>
    function  DrillThrough(ARowLine, AColLine: Integer): TArray<Integer>;
    /// <summary>
    ///   BeginUpdate 로 미룬 재계산을 끝낸다. 카운터가 0 이 되면 밀린 요청을 수행한다 —
    ///   큐브 요청이 있으면 RebuildCube 에 이어 RebuildLayout 까지 순서대로 수행하고
    ///   (큐브와 레이아웃은 대체 관계가 아니라 순차 단계이므로, 큐브만 다시 만들고
    ///   라인을 만들지 않으면 축이 표시 불가능한 상태로 남는다), 레이아웃 요청만 있으면
    ///   RebuildLayout 만 수행한다. 아무 요청도 없으면 아무 일도 하지 않는다. 재계산이
    ///   실제로 일어난 경우에 한해 OnChanged 를 한 번만 발생시킨다. 카운터가 이미 0 이면
    ///   아무 일도 하지 않는다(음수로 내려가지 않는다).
    /// </summary>
    procedure EndUpdate;
    /// <summary>
    ///   행·열 축 전체를 펼친다. 접힘 목록을 모두 비운 뒤 RebuildLayout 한다.
    /// </summary>
    procedure ExpandAll;
    /// <summary>지정한 열 라인의 토글 대상 노드를 펼친다. RebuildLayout 만 호출한다.</summary>
    /// <param name="ALine">열 라인 인덱스. 범위를 벗어나거나 대상이 없으면 무시한다</param>
    procedure ExpandCol(ALine: Integer);
    /// <summary>지정한 행 라인의 토글 대상 노드를 펼친다. RebuildLayout 만 호출한다.</summary>
    /// <param name="ALine">행 라인 인덱스. 범위를 벗어나거나 대상이 없으면 무시한다</param>
    procedure ExpandRow(ALine: Integer);
    /// <summary>
    ///   축 노드 하나를 접거나 편다. 줄 번호로 접는 <see cref="CollapseRow"/> 와 달리 <b>어느 단계의 그룹인지</b>
    ///   를 정확히 가리킨다 — 한 줄에 여러 단계의 글리프가 나란히 있을 때 쓴다.
    /// </summary>
    /// <param name="ANode">접거나 펼 노드(자식이 있어야 한다).</param>
    /// <param name="AIsRowAxis">행 축의 노드면 True, 열 축이면 False.</param>
    /// <param name="AExpanded">펼치면 True.</param>
    procedure SetNodeExpanded(ANode: TPivotAxisNode; AIsRowAxis, AExpanded: Boolean);
    /// <summary>GetDisplayValue 의 별칭. 기존 호출부와의 호환을 위해 남겨 둔다.</summary>
    /// <param name="ARowLine">행 라인 인덱스</param>
    /// <param name="AColLine">열 라인 인덱스</param>
    /// <returns>GetDisplayValue(ARowLine, AColLine) 과 같다</returns>
    /// <remarks>새 코드는 GetDisplayValue 를 직접 쓴다. ShowAs 가 psNormal 이면 GetRawValue 와 값이 같다.</remarks>
    function  GetCell(ARowLine, AColLine: Integer): Variant;
    /// <summary>
    ///   지정한 행·열 라인이 만나는 셀의 표시값을 얻는다. 원값(GetRawValue)에 그 셀이 속한
    ///   측정의 ShowAs 를 적용한다 — 백분율·누계·순위 등. 소계·총합계 셀에도 같은 규칙이
    ///   그대로 적용된다(예: 총합계 셀의 psPercentOfGrandTotal 은 1.0).
    /// </summary>
    /// <param name="ARowLine">행 라인 인덱스</param>
    /// <param name="AColLine">열 라인 인덱스</param>
    /// <returns>ShowAs 가 적용된 값. 범위를 벗어나면 Null. ShowAs = psNormal 이면 GetRawValue 와 같다</returns>
    /// <remarks>
    ///   결과는 FShowAsCache 에 캐시되며 RebuildCube/RebuildLayout 에서 비워진다. 내부에서
    ///   집계·소계를 계산할 때는 이 함수가 아니라 GetRawValue 를 써야 한다 — 그렇지 않으면
    ///   백분율이 백분율 위에 겹쳐 계산된다.
    /// </remarks>
    function  GetDisplayValue(ARowLine, AColLine: Integer): Variant;
    /// <summary>
    ///   지정한 행·열 라인이 만나는 셀의 원래 집계값을 얻는다(ShowAs 미적용). 측정 인덱스는
    ///   열 라인에서 MeasureOfColLine 으로 얻는다. 결과는 다음 RebuildCube/RebuildLayout
    ///   전까지 FCellCache 에 캐시된다.
    /// </summary>
    /// <param name="ARowLine">행 라인 인덱스</param>
    /// <param name="AColLine">열 라인 인덱스</param>
    /// <returns>집계값. 범위를 벗어나거나 기여한 값이 없으면 Null</returns>
    function  GetRawValue(ARowLine, AColLine: Integer): Variant;
    /// <summary>
    ///   지정한 열 라인이 속한 측정 인덱스를 찾는다. 그 라인의 노드에서 시작해
    ///   조상으로 거슬러 올라가며 MeasureIndex 가 0 이상인 노드를 찾는다.
    /// </summary>
    /// <param name="AColLine">열 라인 인덱스</param>
    /// <returns>측정 인덱스. 측정 레벨이 없으면 0</returns>
    function  MeasureOfColLine(AColLine: Integer): Integer;
    /// <summary>금액이나 십진 필드를 세는 측정인지. 그 평균은 <c>Double</c> 이어도 십진수로 서식한다.</summary>
    /// <param name="AMeasure">측정 번호.</param>
    function IsExactMeasure(AMeasure: Integer): Boolean;
    /// <summary>
    ///   지정한 원본 필드의 내용을 요약한다(고유값 수·NULL 수·표본 값). 필드 목록 UI 가
    ///   행/열 배치를 판단하는 데 쓴다. 온디맨드로 계산하며 결과를 캐시한다 — 같은
    ///   필드를 다시 물으면 재스캔하지 않는다. RebuildCube 를 무겁게 만들지 않으려고
    ///   이 경로를 따로 뒀다(큐브 재구성에 자동으로 끼어들지 않는다).
    /// </summary>
    /// <param name="AFieldIndex">Source 의 필드 인덱스(0 이상 Source.FieldCount 미만)</param>
    /// <returns>
    ///   필드 프로파일. AFieldIndex 가 범위를 벗어나거나 Source 가 nil 이면 Valid=False 인
    ///   빈 레코드(예외를 던지지 않는다). ProfileRowLimit·ProfileDistinctLimit 중 하나라도
    ///   걸리면 Truncated=True 이고 DistinctCount 는 하한이다
    /// </returns>
    function  ProfileField(AFieldIndex: Integer): TPivotFieldProfile;
    /// <summary>
    ///   원본을 재순회해 큐브를 다시 만든다. 영역 변경·측정 변경·보고서 필터 변경에만 호출한다.
    ///   BeginUpdate 구간 안에서는 실제 계산을 미루고 요청만 표시한다.
    /// </summary>
    /// <summary>
    ///   원본을 훑어보고 <b>그럴듯한 피벗을 스스로 구성</b>합니다. 이미 배치된 필드가
    ///   있으면 아무 일도 하지 않습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>이것이 초보자의 출발선이다.</b> <c>select * from sales</c> 같은 원시
    ///   결과셋을 물렸을 때 <b>빈 표</b>가 뜨면, 사용자가 필드 목록에서 무엇을
    ///   어디에 넣어야 하는지 스스로 알아내야 한다. 피벗용 쿼리를 쓸 줄 아는 사람이면
    ///   애초에 이 컨트롤이 덜 필요하다.
    ///   <para>판단은 <see cref="ProfileField"/> 의 실제 내용을 본다 — 타입만 보면
    ///   '연도'·'우편번호'·'사번' 같은 <b>숫자 코드가 합계로</b> 들어간다(2025+2025+…).</para>
    ///   <para>규칙: ①고유값이 행 수에 가까우면 식별자로 보고 <b>빼 둔다</b>
    ///   ②날짜는 열 ③숫자인데 고유값이 적으면 차원(코드)으로 보고 값에 넣지 않는다
    ///   ④숫자이고 고유값이 많으면 값(합계) ⑤나머지는 고유값이 적은 순으로 행 → 열
    ///   ⑥값이 하나도 없으면 첫 차원의 <b>개수</b>를 넣는다(빈 표보다 낫다).</para>
    ///   <para>주의: 어디까지나 <b>출발점</b>이다. 사용자가 끌어 옮기면 그것이 이긴다.</para>
    /// </remarks>
    procedure AutoLayout;
    /// <summary>원본을 한 번 순회해 보고서 필터를 통과한 행의 측정값을 행·열 leaf 조합별로 누적한다.</summary>
    /// <remarks>직접 호출한 뒤 화면에 그릴 축 라인이 필요하면 RebuildLayout 을 호출한다.</remarks>
    procedure RebuildCube;
    /// <summary>
    ///   행/열 축 트리를 구성하고 화면에 그릴 줄로 평탄화한다. RebuildCube 가 만든
    ///   leaf 자료구조만 읽으며 Source 는 절대 건드리지 않는다. 축 구성·소계 위치·
    ///   펼침 상태가 바뀌면 호출한다. RebuildCube 안에서 자동으로 불리지 않는다.
    ///   BeginUpdate 구간 안에서는 실제 계산을 미루고 요청만 표시한다.
    /// </summary>
    procedure RebuildLayout;
    /// <summary>지정한 인덱스의 행 라인을 돌려준다. RebuildLayout 이후에만 유효하다.</summary>
    /// <param name="AIndex">0 이상 RowLineCount 미만의 인덱스</param>
    /// <returns>해당 행 라인</returns>
    function  RowLine(AIndex: Integer): TPivotAxisLine;
    /// <summary>열 leaf 개수. RebuildCube 이후에만 유효하다.</summary>
    property ColLeafCount: Integer read GetColLeafCount;
    /// <summary>평탄화된 열 라인 개수. RebuildLayout 이후에만 유효하다.</summary>
    property ColLineCount: Integer read GetColLineCount;
    /// <summary>
    ///   접힘 목록에 없는 노드의 초기 펼침 상태. 기본 True(전부 펼쳐짐). False 로 두면
    ///   목록에 없는 노드가 접힌 채로 시작한다 — "전체 접힘 시작" 용도로만 쓴다.
    /// </summary>
    property DefaultExpanded: Boolean read FDefaultExpanded write FDefaultExpanded;
    /// <summary>
    ///   드릴스루용으로 슬롯별 원본 행 인덱스를 모을지 여부. 기본 True. 원본 행 하나는
    ///   정확히 하나의 leaf 슬롯에 속하므로 전체 저장량은 원본 행 수만큼의 Integer 뿐이라
    ///   기본으로 켜 둘 수 있다. False 로 바꾸면 그 자리에서 이미 모아 둔 인덱스를 즉시
    ///   해제한다. 이 프로퍼티를 바꿔도 자동으로 RebuildCube 하지 않는다 — 호출부가
    ///   명시적으로 불러야 한다.
    /// </summary>
    property DrillThroughEnabled: Boolean read FDrillThroughEnabled write SetDrillThroughEnabled;
    /// <summary>피벗에 배치된 필드 컬렉션. 디자인타임/런타임에 구성한다.</summary>
    property Fields: TPivotFields read FFields;
    /// <summary>
    ///   행 축·열 축 각각의 leaf 개수 상한(둘의 곱이 아니다). 기본 10000. RebuildCube 끝에서
    ///   행 leaf 수 또는 열 leaf 수가 이 값을 넘으면 EPivotError 를 던진다 — 조용히 잘라내지
    ///   않는다. 0 이하면 상한 없음으로 취급한다.
    /// </summary>
    property MaxAxisItems: Integer read FMaxAxisItems write FMaxAxisItems;
    /// <summary>값 영역에 배치된 측정 필드 개수. RebuildCube 이후에만 유효하다.</summary>
    property MeasureCount: Integer read GetMeasureCount;
    /// <summary>
    ///   ProfileField 가 모을 고유값 개수 상한. 기본 200. 모은 고유값이 이 값에 도달하면
    ///   그 이상은 모으지 않고 Truncated := True 로 표시한다. 0 이하면 상한 없음으로 취급한다.
    /// </summary>
    property ProfileDistinctLimit: Integer read FProfileDistinctLimit write FProfileDistinctLimit;
    /// <summary>
    ///   ProfileField 가 훑을 원본 행 수 상한. 기본 5000. 원본 행 수가 이보다 많으면
    ///   앞에서부터 이 개수만 보고 Truncated := True 로 표시한다. 0 이하면 상한 없음으로 취급한다.
    /// </summary>
    property ProfileRowLimit: Integer read FProfileRowLimit write FProfileRowLimit;
    /// <summary>RebuildCube 가 실행된 횟수. 재계산 범위 계약을 검증하는 데 쓴다.</summary>
    property RebuildCubeCount: Integer read FRebuildCubeCount;
    /// <summary>행 leaf 개수. RebuildCube 이후에만 유효하다.</summary>
    property RowLeafCount: Integer read GetRowLeafCount;
    /// <summary>평탄화된 행 라인 개수. RebuildLayout 이후에만 유효하다.</summary>
    property RowLineCount: Integer read GetRowLineCount;
    /// <summary>
    ///   큐브가 읽을 원본. 값이 바뀌면 큐브를 무효화만 한다 — RebuildCube 를
    ///   자동으로 부르지 않는다. 호출부가 명시적으로 RebuildCube 를 불러야 한다.
    /// </summary>
    property Source: IPivotDataSource read FSource write SetSource;

    /// <summary>큐브·레이아웃 재계산이 실제로 일어난 뒤 한 번 발생한다.</summary>
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
    /// <summary>
    ///   RebuildCube 의 원본 순회 진행률을 1% 단위로 알린다. 핸들러에서 ACancel 을 True 로
    ///   설정하면 큐브를 빈 상태로 되돌리고 조용히 빠져나온다(예외 없음).
    /// </summary>
    property OnProgress: TPivotProgressEvent read FOnProgress write FOnProgress;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  System.Variants,
  System.Decimals,
  System.Log,
  System.Lang;
{$ENDREGION}

{$REGION 'TPivotAxisNode'}
constructor TPivotAxisNode.Create;
begin
  inherited Create;

  FChildren := TObjectList<TPivotAxisNode>.Create(True);
  FExpanded := True;
  FMeasureIndex := -1;
end;

destructor TPivotAxisNode.Destroy;
begin
  FreeAndNil(FChildren);

  inherited Destroy;
end;
{$ENDREGION}

{ 정수의 합. 넘치면 한 바퀴 돈 값이 된다 — 넘쳤는지는 실수의 합으로 가린다(WholeOr). }
{$PUSH}{$Q-}{$R-}
function AddWhole(ALeft, ARight: Int64): Int64;
begin
  Result := ALeft + ARight;
end;
{$POP}

const
  { 15자리까지는 Double 도, Double 을 적은 글도 정수를 끝자리까지 담는다 }
  CLongWhole = 1E15;
  { 여기부터 Double 에는 소수가 없다 }
  CNoFraction = 9007199254740992.0;
  { Int64 에 담기는 크기(9.22E18)에서 실수의 합이 틀어질 수 있는 만큼을 뺀 것 }
  CLargestWhole = 9.2E18;

{ 정수만 센 결과. 15자리를 넘으면 정수로, 그 안이면 하던 대로 Double 로 준다. Int64 를 넘치면 15자리까지
  맞는 실수다. }
function WholeOr(const ARough: Double; AWhole: Int64; AIsWhole: Boolean): Variant;
begin
  if AIsWhole and (System.Abs(ARough) >= CLongWhole) and (System.Abs(ARough) < CLargestWhole) then
  begin
    Result := AWhole;
  end
  else
  begin
    Result := ARough;
  end;
end;

{$REGION 'TPivotEngine.TMeasureStore'}
constructor TPivotEngine.TMeasureStore.Create(AKind: TPivotFieldKind);
begin
  inherited Create;

  FKind := AKind;
end;

procedure TPivotEngine.TMeasureStore.Accumulate(ASlot: Integer; const AValue: Variant);
begin
  // 개수는 값이 있기만 하면 센다(글자 필드를 「개수」로 집계하는 경우).
  Inc(Counts[ASlot]);

  { 주의: 숫자로 읽히지 않는 값(글자, 빈 문자열)은 합계·평균·최솟값·최댓값에 넣지 않고 건너뛴다. 그대로 변환하면
    값 하나 때문에 큐브 재계산 전체가 예외로 끝난다 — 글자 필드를 값 영역에 둔 순간, 숫자 열에 빈 문자열이
    섞인 순간이다. }
  var LNumber: Double;
  if VarIsNumeric(AValue) or VarIsType(AValue, varBoolean) or VarIsType(AValue, varDate) then
  begin
    LNumber := AValue;
  end
  else
  if not TryReadNumber(VarToStr(AValue), LNumber) then
  begin
    Exit;
  end;

  var LFirst := NumCounts[ASlot] = 0;
  Inc(NumCounts[ASlot]);

  if FKind = pfkDecimal then
  begin
    // 십진 Variant 가 아닌 값(다른 원본이 준 글자·날짜)은 수로 바꾼 것을 보탠다. 글자끼리 더하면 이어 붙는다.
    var LDecimal: Variant := LNumber;
    if VarIsNumeric(AValue) then
    begin
      LDecimal := AValue;
    end;

    if LFirst then
    begin
      SumD[ASlot] := LDecimal;
      MinD[ASlot] := LDecimal;
      MaxD[ASlot] := LDecimal;
    end
    else
    begin
      SumD[ASlot] := SumD[ASlot] + LDecimal;
      if LDecimal < MinD[ASlot] then
      begin
        MinD[ASlot] := LDecimal;
      end;

      if LDecimal > MaxD[ASlot] then
      begin
        MaxD[ASlot] := LDecimal;
      end;
    end;
  end
  else
  if FKind = pfkCurrency then
  begin
    var LValue: Currency;
    if VarIsNumeric(AValue) then
    begin
      // 통화는 변환 오차가 없게 값 그대로 받는다.
      LValue := AValue;
    end
    else
    begin
      { 글자는 적힌 금액 그대로 — Double 을 거치면 큰 금액의 소수가 틀어진다 }
      var LExact: TDecimal;
      if not (TryReadNumber(VarToStr(AValue), LExact) and LExact.TryToCurrency(LValue)) then
        LValue := FloatToCurr(LNumber);
    end;

    SumC[ASlot] := SumC[ASlot] + LValue;
    // 금액의 합이 Currency 에 담기는지 가늠한다(CurrencySum).
    SumF[ASlot] := SumF[ASlot] + LNumber;

    if LFirst then
    begin
      MinC[ASlot] := LValue;
      MaxC[ASlot] := LValue;
    end
    else
    begin
      if LValue < MinC[ASlot] then
      begin
        MinC[ASlot] := LValue;
      end;

      if LValue > MaxC[ASlot] then
      begin
        MaxC[ASlot] := LValue;
      end;
    end;
  end
  else
  begin
    SumF[ASlot] := SumF[ASlot] + LNumber;

    if VarIsType(AValue, varInt64) or VarIsType(AValue, varInteger) or VarIsType(AValue, varSmallint) or
      VarIsType(AValue, varShortInt) or VarIsType(AValue, varByte) or VarIsType(AValue, varWord) or
      VarIsType(AValue, varLongWord) then
    begin
      var LWhole: Int64 := AValue;
      if (WholeCounts[ASlot] = 0) or (LWhole < MinI[ASlot]) then
      begin
        MinI[ASlot] := LWhole;
      end;

      if (WholeCounts[ASlot] = 0) or (LWhole > MaxI[ASlot]) then
      begin
        MaxI[ASlot] := LWhole;
      end;

      SumI[ASlot] := AddWhole(SumI[ASlot], LWhole);
      Inc(WholeCounts[ASlot]);
    end;

    if LFirst then
    begin
      MinF[ASlot] := LNumber;
      MaxF[ASlot] := LNumber;
    end
    else
    begin
      if LNumber < MinF[ASlot] then
      begin
        MinF[ASlot] := LNumber;
      end;

      if LNumber > MaxF[ASlot] then
      begin
        MaxF[ASlot] := LNumber;
      end;
    end;
  end;
end;

procedure TPivotEngine.TMeasureStore.Grow(ACount: Integer);
begin
  if ACount <= Length(Counts) then
  begin
    Exit;
  end;

  { 동적 배열은 SetLength 로 늘어난 새 슬롯을 0 으로 채워준다 }
  SetLength(Counts, ACount);
  SetLength(NumCounts, ACount);

  if IsDecimal then
  begin
    SetLength(SumD, ACount);
    SetLength(MinD, ACount);
    SetLength(MaxD, ACount);
    Exit;
  end;

  SetLength(SumF, ACount);
  SetLength(MinF, ACount);
  SetLength(MaxF, ACount);
  SetLength(SumC, ACount);
  SetLength(MinC, ACount);
  SetLength(MaxC, ACount);

  if not IsCurrency then
  begin
    SetLength(WholeCounts, ACount);
    SetLength(SumI, ACount);
    SetLength(MinI, ACount);
    SetLength(MaxI, ACount);
  end;
end;

function TPivotEngine.TMeasureStore.IsCurrency: Boolean;
begin
  Result := FKind = pfkCurrency;
end;

function TPivotEngine.TMeasureStore.IsDecimal: Boolean;
begin
  Result := FKind = pfkDecimal;
end;
{$ENDREGION}

{ 집계값 둘을 견준다. 십진 Variant 끼리는 끝자리까지, 그 밖은 Double 로. }
function ComparePivotNumbers(const ALeft, ARight: Variant): Integer;
begin
  if (VarIsCustom(ALeft) and VarIsCustom(ARight)) or (VarIsType(ALeft, varInt64) and VarIsType(ARight, varInt64)) then
  begin
    Exit(if ALeft < ARight then -1 else if ALeft > ARight then 1 else 0);
  end;

  Result := System.Math.CompareValue(Double(ALeft), Double(ARight));
end;

{ 금액의 합. Currency 는 922조까지라 그보다 크면 넘쳐 음수가 되기도 한다 — 그때는 15자리까지 맞는 실수의 합 ARough 를 준다. }
function CurrencySum(const ASum: Currency; const ARough: Double): Variant;
const
  CLargest = 922337203000000.0;
begin
  if System.Abs(ARough) > CLargest then
  begin
    Result := ARough;
  end
  else
  begin
    Result := ASum;
  end;
end;

{ 금액의 평균. 합이 15자리를 넘으면 실수로 나눈 몫의 끝이 틀어지므로 소수 넷째 자리까지의 금액으로 준다. }
function CurrencyAverage(const ASum: Currency; const ARough: Double; ACount: Integer): Variant;
const
  CExact = 99999999999.0;
begin
  var LSum := CurrencySum(ASum, ARough);
  if VarIsType(LSum, varCurrency) and (System.Abs(ARough) > CExact) then
  begin
    Result := (TDecimal(ASum) / TDecimal(ACount)).Round(4).ToCurrency;
  end
  else
  begin
    Result := Double(LSum) / ACount;
  end;
end;

{ 십진 합계의 평균. 나눗셈은 끝없이 이어질 수 있으므로 15자리까지, 합계의 소수가 더 길면 그 자리까지 남긴다. }
function AverageOf(const ASum: Variant; ACount: Integer): Variant;
begin
  Result := ASum / ACount;

  var LSum, LAverage: TDecimal;
  if not (VarIsCustom(ASum) and TryReadNumber(VarToStr(ASum), LSum) and TryReadNumber(VarToStr(Result), LAverage)) then
  begin
    Exit;
  end;

  LAverage := LAverage.Round(Max(LSum.Decimals, 15 - LAverage.IntegerDigits));
  // 십진 Variant 를 만드는 유닛은 dbrtl 에 있다 — 여기서는 같은 형의 0 에 글을 더해 만든다.
  Result := (ASum - ASum) + LAverage.ToText(0, FormatSettings.DecimalSeparator);
end;

{$REGION 'TPivotEngine'}
constructor TPivotEngine.Create(AOwner: TPersistent);
begin
  inherited Create;

  FFields := TPivotFields.Create(AOwner);
  FFields.OnRemoving := FieldRemoving;
  FFieldProfiles := TDictionary<Integer, TPivotFieldProfile>.Create;
  FCellCache := TDictionary<Int64, Variant>.Create;
  FShowAsCache := TDictionary<Int64, Variant>.Create;
  FRowTotalCache := TDictionary<Int64, Variant>.Create;
  FColTotalCache := TDictionary<Int64, Variant>.Create;
  FGrandTotalCache := TDictionary<Int64, Variant>.Create;
  FColLeafMap := TDictionary<string, Integer>.Create;
  FRowLeafMap := TDictionary<string, Integer>.Create;
  FRowLeafSlots := TObjectList<TList<TSlotRef>>.Create(True);
  FSlotMap := TDictionary<UInt64, Integer>.Create;
  FSlotRows := TObjectList<TList<Integer>>.Create(True);
  FStores := TObjectList<TMeasureStore>.Create(True);
  FCollapsedColPaths := TStringList.Create;
  FCollapsedColPaths.Sorted := True;
  FCollapsedColPaths.Duplicates := dupIgnore;
  FCollapsedRowPaths := TStringList.Create;
  FCollapsedRowPaths.Sorted := True;
  FCollapsedRowPaths.Duplicates := dupIgnore;
  FExpandedColPaths := TStringList.Create;
  FExpandedColPaths.Sorted := True;
  FExpandedColPaths.Duplicates := dupIgnore;
  FExpandedRowPaths := TStringList.Create;
  FExpandedRowPaths.Sorted := True;
  FExpandedRowPaths.Duplicates := dupIgnore;
  FDefaultExpanded := True;
  FDrillThroughEnabled := True;
  FMaxAxisItems := 10000;
  FProfileRowLimit := 5000;
  FProfileDistinctLimit := 200;
end;

destructor TPivotEngine.Destroy;
begin
  // 필드 컬렉션이 해제되며 보내는 통지에 반응하지 않는다(FieldRemoving).
  FDestroying := True;

  FSource := nil;
  FreeAndNil(FRowRoot);
  FreeAndNil(FColRoot);
  FreeAndNil(FFieldProfiles);
  FreeAndNil(FCellCache);
  FreeAndNil(FShowAsCache);
  FreeAndNil(FRowTotalCache);
  FreeAndNil(FColTotalCache);
  FreeAndNil(FGrandTotalCache);
  FreeAndNil(FStores);
  FreeAndNil(FSlotMap);
  FreeAndNil(FSlotRows);
  FreeAndNil(FRowLeafSlots);
  FreeAndNil(FRowLeafMap);
  FreeAndNil(FColLeafMap);
  FreeAndNil(FCollapsedColPaths);
  FreeAndNil(FCollapsedRowPaths);
  FreeAndNil(FExpandedColPaths);
  FreeAndNil(FExpandedRowPaths);
  FreeAndNil(FFields);

  inherited Destroy;
end;

function TPivotEngine.Aggregate(AMeasure: Integer; const ARowLeaves: TArray<Integer>;
  const AColMask: TArray<Boolean>): Variant;
begin
  Result := Null;

  if (AMeasure < 0) or (AMeasure >= FStores.Count) then
  begin
    Exit;
  end;

  var LStore := FStores[AMeasure];
  var LAggregate := FMeasureFields[AMeasure].Aggregate;
  var LCount := 0;
  var LNumCount := 0;
  var LSumF: Double := 0;
  var LMinF: Double := 0;
  var LMaxF: Double := 0;
  var LWholeCount := 0;
  var LSumI: Int64 := 0;
  var LMinI: Int64 := 0;
  var LMaxI: Int64 := 0;
  var LSumC: Currency := 0;
  var LMinC: Currency := 0;
  var LMaxC: Currency := 0;
  var LSumD: Variant := Null;
  var LMinD: Variant := Null;
  var LMaxD: Variant := Null;
  var LHasValue := False;

  for var LRowLeaf in ARowLeaves do
  begin
    if (LRowLeaf < 0) or (LRowLeaf >= FRowLeafSlots.Count) then
    begin
      Continue;
    end;

    for var LRef in FRowLeafSlots[LRowLeaf] do
    begin
      if (LRef.ColLeaf < 0) or (LRef.ColLeaf >= Length(AColMask)) then
      begin
        Continue;
      end;

      if not AColMask[LRef.ColLeaf] then
      begin
        Continue;
      end;

      if LStore.Counts[LRef.Slot] = 0 then
      begin
        Continue;
      end;

      Inc(LCount, LStore.Counts[LRef.Slot]);

      // 이 슬롯에 숫자로 읽힌 값이 없으면 합계·최솟값·최댓값에 보탤 것이 없다.
      if LStore.NumCounts[LRef.Slot] = 0 then
      begin
        Continue;
      end;

      Inc(LNumCount, LStore.NumCounts[LRef.Slot]);

      if LStore.IsDecimal then
      begin
        if not LHasValue then
        begin
          LSumD := LStore.SumD[LRef.Slot];
          LMinD := LStore.MinD[LRef.Slot];
          LMaxD := LStore.MaxD[LRef.Slot];
        end
        else
        begin
          LSumD := LSumD + LStore.SumD[LRef.Slot];
          if LStore.MinD[LRef.Slot] < LMinD then
          begin
            LMinD := LStore.MinD[LRef.Slot];
          end;

          if LStore.MaxD[LRef.Slot] > LMaxD then
          begin
            LMaxD := LStore.MaxD[LRef.Slot];
          end;
        end;
      end
      else
      if LStore.IsCurrency then
      begin
        LSumC := LSumC + LStore.SumC[LRef.Slot];
        LSumF := LSumF + LStore.SumF[LRef.Slot];

        if not LHasValue then
        begin
          LMinC := LStore.MinC[LRef.Slot];
          LMaxC := LStore.MaxC[LRef.Slot];
        end
        else
        begin
          if LStore.MinC[LRef.Slot] < LMinC then
          begin
            LMinC := LStore.MinC[LRef.Slot];
          end;

          if LStore.MaxC[LRef.Slot] > LMaxC then
          begin
            LMaxC := LStore.MaxC[LRef.Slot];
          end;
        end;
      end
      else
      begin
        LSumF := LSumF + LStore.SumF[LRef.Slot];

        if LStore.WholeCounts[LRef.Slot] > 0 then
        begin
          LSumI := AddWhole(LSumI, LStore.SumI[LRef.Slot]);
          LMinI := if LWholeCount = 0 then LStore.MinI[LRef.Slot] else Min(LMinI, LStore.MinI[LRef.Slot]);
          LMaxI := if LWholeCount = 0 then LStore.MaxI[LRef.Slot] else Max(LMaxI, LStore.MaxI[LRef.Slot]);
          Inc(LWholeCount, LStore.WholeCounts[LRef.Slot]);
        end;

        if not LHasValue then
        begin
          LMinF := LStore.MinF[LRef.Slot];
          LMaxF := LStore.MaxF[LRef.Slot];
        end
        else
        begin
          if LStore.MinF[LRef.Slot] < LMinF then
          begin
            LMinF := LStore.MinF[LRef.Slot];
          end;

          if LStore.MaxF[LRef.Slot] > LMaxF then
          begin
            LMaxF := LStore.MaxF[LRef.Slot];
          end;
        end;
      end;

      LHasValue := True;
    end;
  end;

  if LCount = 0 then
  begin
    Result := Null;
    Exit;
  end;

  // 개수가 아닌 집계는 숫자로 읽힌 값이 하나도 없으면 값이 없는 것이다.
  if (LAggregate <> pvgCount) and (LNumCount = 0) then
  begin
    Result := Null;
    Exit;
  end;

  case LAggregate of
    pvgCount:
      begin
        Result := LCount;
      end;
    pvgSum:
      begin
        if LStore.IsDecimal then
        begin
          Result := LSumD;
        end
        else
        if LStore.IsCurrency then
        begin
          Result := CurrencySum(LSumC, LSumF);
        end
        else
        begin
          Result := WholeOr(LSumF, LSumI, LWholeCount = LNumCount);
        end;
      end;
    pvgAverage:
      begin
        if LStore.IsDecimal then
        begin
          Result := AverageOf(LSumD, LNumCount);
        end
        else
        if LStore.IsCurrency then
        begin
          Result := CurrencyAverage(LSumC, LSumF, LNumCount);
        end
        else
        begin
          Result := LSumF / LNumCount;
          var LSum := WholeOr(LSumF, LSumI, LWholeCount = LNumCount);
          if VarIsType(LSum, varInt64) then
          begin
            { 합이 길면 십진수로 나눈다. 평균도 길어 소수를 담지 못하면 정수로 준다 }
            var LAverage := TDecimal(LSumI) / TDecimal(Int64(LNumCount));
            var LRough := LAverage.ToDouble;
            Result := WholeOr(LRough, LAverage.Round(0).ToInt64, (Frac(LRough) = 0) or (System.Abs(LRough) >= CNoFraction));
          end;
        end;
      end;
    pvgMin:
      begin
        if LStore.IsDecimal then
        begin
          Result := LMinD;
        end
        else
        if LStore.IsCurrency then
        begin
          Result := LMinC;
        end
        else
        begin
          Result := WholeOr(LMinF, LMinI, LWholeCount = LNumCount);
        end;
      end;
    pvgMax:
      begin
        if LStore.IsDecimal then
        begin
          Result := LMaxD;
        end
        else
        if LStore.IsCurrency then
        begin
          Result := LMaxC;
        end
        else
        begin
          Result := WholeOr(LMaxF, LMaxI, LWholeCount = LNumCount);
        end;
      end;
  end;
end;

procedure TPivotEngine.ApplyCollapsedState(ANode: TPivotAxisNode; ACollapsedPaths, AExpandedPaths: TStringList);
begin
  { 주의: 배치를 다시 짤 때마다 트리가 새로 만들어진다. 접은 것만 기억하면 기본이 접힘일 때 사용자가 편 노드가
    매번 기본값으로 돌아가 어떤 노드도 펼 수 없다 — 편 것도 따로 기억한다. }
  for var LChild in ANode.Children do
  begin
    var LPath := PathOfNode(LChild);
    if ACollapsedPaths.IndexOf(LPath) >= 0 then
    begin
      LChild.Expanded := False;
    end
    else
    if AExpandedPaths.IndexOf(LPath) >= 0 then
    begin
      LChild.Expanded := True;
    end
    else
    begin
      LChild.Expanded := FDefaultExpanded;
    end;

    ApplyCollapsedState(LChild, ACollapsedPaths, AExpandedPaths);
  end;
end;

procedure TPivotEngine.ApplyLabelFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotLabelFilter);
begin
  if not AFilter.Enabled then
  begin
    Exit;
  end;

  for var I := AChildren.Count - 1 downto 0 do
  begin
    if not LabelFilterPasses(AChildren[I].Caption, AFilter) then
    begin
      AChildren.Delete(I);
    end;
  end;
end;

procedure TPivotEngine.ApplyTopFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotTopFilter;
  AIsRowAxis: Boolean);
var
  { 익명 메서드(정렬 비교자)가 캡처하므로 인라인이 아닌 var 블록으로 선언해야 한다 }
  LDescending: Boolean;
begin
  if AFilter.Kind = ptkNone then
  begin
    Exit;
  end;

  if (AFilter.Measure < 0) or (AFilter.Measure >= MeasureCount) then
  begin
    Exit;
  end;

  if (AFilter.Basis = ptbItems) and (AFilter.Count <= 0) then
  begin
    Exit;
  end;

  { (형제 인덱스, 집계값) 목록을 모은다. Null 은 HasValue=False 로 표시해 정렬에서
    맨 뒤로 보내고, 누적에는 0 으로 취급한다 }
  var LEntries := TList<TTopEntry>.Create;
  try
    for var I := 0 to AChildren.Count - 1 do
    begin
      var LRaw := AxisNodeMeasureValue(AChildren[I], AFilter.Measure, AIsRowAxis);
      var LEntry: TTopEntry;
      LEntry.Index := I;
      LEntry.HasValue := not (VarIsNull(LRaw) or VarIsEmpty(LRaw));
      LEntry.Raw := LRaw;

      if LEntry.HasValue then
      begin
        LEntry.Value := LRaw;
      end
      else
      begin
        LEntry.Value := 0;
      end;

      LEntries.Add(LEntry);
    end;

    LDescending := AFilter.Kind = ptkTop;

    LEntries.Sort(TComparer<TTopEntry>.Construct(
      function(const ALeft, ARight: TTopEntry): Integer
      begin
        if ALeft.HasValue <> ARight.HasValue then
        begin
          if ALeft.HasValue then
          begin
            Result := -1;
          end
          else
          begin
            Result := 1;
          end;

          Exit;
        end;

        if not ALeft.HasValue then
        begin
          Result := 0;
          Exit;
        end;

        if LDescending then
        begin
          Result := ComparePivotNumbers(ARight.Raw, ALeft.Raw);
        end
        else
        begin
          Result := ComparePivotNumbers(ALeft.Raw, ARight.Raw);
        end;
      end));

    var LKeep: TArray<Boolean>;
    SetLength(LKeep, AChildren.Count);

    case AFilter.Basis of
      ptbItems:
        begin
          var LKeepCount := Round(AFilter.Count);

          for var I := 0 to LEntries.Count - 1 do
          begin
            LKeep[LEntries[I].Index] := I < LKeepCount;
          end;
        end;
      ptbPercent:
        begin
          var LTotal: Double := 0;

          for var LEntry in LEntries do
          begin
            LTotal := LTotal + LEntry.Value;
          end;

          var LThreshold := LTotal * (AFilter.Count / 100);
          var LRunning: Double := 0;

          for var I := 0 to LEntries.Count - 1 do
          begin
            LRunning := LRunning + LEntries[I].Value;
            LKeep[LEntries[I].Index] := True;

            if LRunning >= LThreshold then
            begin
              Break;
            end;
          end;
        end;
      ptbSum:
        begin
          var LRunning: Double := 0;

          for var I := 0 to LEntries.Count - 1 do
          begin
            LRunning := LRunning + LEntries[I].Value;
            LKeep[LEntries[I].Index] := True;

            if LRunning >= AFilter.Count then
            begin
              Break;
            end;
          end;
        end;
    end;

    for var I := AChildren.Count - 1 downto 0 do
    begin
      if not LKeep[I] then
      begin
        AChildren.Delete(I);
      end;
    end;
  finally
    LEntries.Free;
  end;
end;

procedure TPivotEngine.ApplyValueFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotValueFilter;
  AIsRowAxis: Boolean);
begin
  if not AFilter.Enabled then
  begin
    Exit;
  end;

  if (AFilter.Measure < 0) or (AFilter.Measure >= MeasureCount) then
  begin
    Exit;
  end;

  for var I := AChildren.Count - 1 downto 0 do
  begin
    var LValue := AxisNodeMeasureValue(AChildren[I], AFilter.Measure, AIsRowAxis);

    if not ValueFilterPasses(LValue, AFilter) then
    begin
      AChildren.Delete(I);
    end;
  end;
end;

procedure TPivotEngine.AttachMeasureLevel(ANode: TPivotAxisNode);
begin
  if ANode.Children.Count = 0 then
  begin
    for var M := 0 to MeasureCount - 1 do
    begin
      var LChild := TPivotAxisNode.Create;
      LChild.Level := ANode.Level + 1;
      LChild.Parent := ANode;
      LChild.Caption := FMeasureFields[M].DisplayCaption;
      LChild.MeasureIndex := M;
      LChild.Leaves := ANode.Leaves;
      LChild.IsTotal := ANode.IsTotal;
      LChild.IsGrandTotal := ANode.IsGrandTotal;
      ANode.Children.Add(LChild);
    end;

    Exit;
  end;

  for var LChild in ANode.Children do
  begin
    AttachMeasureLevel(LChild);
  end;
end;

function TPivotEngine.AxisNodeMeasureValue(ANode: TPivotAxisNode; AMeasure: Integer; AIsRowAxis: Boolean): Variant;
begin
  if AIsRowAxis then
  begin
    { 행 축 노드 — 그 노드의 (행) Leaves 와 전체 열 마스크로 집계한다 }
    var LColMask: TArray<Boolean>;
    SetLength(LColMask, FColLeafCount);

    for var I := 0 to FColLeafCount - 1 do
    begin
      LColMask[I] := True;
    end;

    Result := Aggregate(AMeasure, ANode.Leaves, LColMask);
    Exit;
  end;

  { 열 축 노드 — 전체 행과, 그 노드의 (열) Leaves 로 만든 열 마스크로 집계한다 }
  var LAllRows: TArray<Integer>;
  SetLength(LAllRows, FRowLeafCount);

  for var I := 0 to FRowLeafCount - 1 do
  begin
    LAllRows[I] := I;
  end;

  var LColMask: TArray<Boolean>;
  SetLength(LColMask, FColLeafCount);

  for var LLeaf in ANode.Leaves do
  begin
    if (LLeaf >= 0) and (LLeaf < FColLeafCount) then
    begin
      LColMask[LLeaf] := True;
    end;
  end;

  Result := Aggregate(AMeasure, LAllRows, LColMask);
end;

procedure TPivotEngine.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TPivotEngine.BuildAxisChildren(AParent: TPivotAxisNode; const AFields: TArray<TPivotField>;
  const ALeafValues: TArray<TArray<Variant>>; const ALeaves: TArray<Integer>; AIsRowAxis: Boolean);
begin
  AParent.Leaves := ALeaves;
  var LLevel := AParent.Level + 1;

  if LLevel >= Length(AFields) then
  begin
    Exit;
  end;

  { ALeaves 를 AFields[LLevel] 값으로 그룹핑한다 — 첫 등장 순서를 유지한다 }
  var LOrder := TList<string>.Create;
  var LGroups := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
  try
    for var LLeaf in ALeaves do
    begin
      var LValue := ALeafValues[LLeaf][LLevel];
      var LKey := LeafKeyOf([LValue]);
      var LList: TList<Integer>;

      if not LGroups.TryGetValue(LKey, LList) then
      begin
        LList := TList<Integer>.Create;
        LGroups.Add(LKey, LList);
        LOrder.Add(LKey);
      end;

      LList.Add(LLeaf);
    end;

    for var LKey in LOrder do
    begin
      var LChild := TPivotAxisNode.Create;
      LChild.Level := LLevel;
      LChild.Parent := AParent;
      var LFirstLeaf := LGroups[LKey][0];
      LChild.Caption := CaptionOfValue(ALeafValues[LFirstLeaf][LLevel]);
      AParent.Children.Add(LChild);
      BuildAxisChildren(LChild, AFields, ALeafValues, LGroups[LKey].ToArray, AIsRowAxis);

      { 가지치기 — LChild 가 "더 내려갈 필드가 있어 원래 자식을 가질 예정이었던 그룹 노드"
        (LLevel + 1 < Length(AFields))인데도 하위 레벨 필터로 자식이 하나도 남지 않았으면
        LChild 자신을 제거한다. 진짜 leaf(더 내려갈 필드가 없어 애초에 자식이 없는 노드,
        LLevel + 1 >= Length(AFields))는 Children.Count = 0 이 정상 상태이므로 대상이
        아니다 — 이 Level 기준으로 둘을 구분한다. 재귀가 부모 방향으로 되돌아가며 이
        판정이 자연스럽게 반복되므로, 손자가 지워져 자식이 텅 빈 노드도 다음 단계에서
        연쇄적으로 가지치기된다 }
      if (LLevel + 1 < Length(AFields)) and (LChild.Children.Count = 0) then
      begin
        AParent.Children.Remove(LChild);
      end;
    end;
  finally
    FreeAndNil(LGroups);
    FreeAndNil(LOrder);
  end;

  { 항목 숨김 필터 — 레이블 → 값 → Top N 순으로 이 레벨의 형제 노드(AFields[LLevel] 값으로
    그룹핑된 노드들)를 걸러낸다. 보고서 필터(RebuildCube)와 달리 원본 행이 아니라 축
    항목 자체를 감춘다. 소계·총합계를 붙이기 전에 반드시 적용해야 숨긴 항목이 소계에
    남지 않는다 }
  ApplyLabelFilter(AParent.Children, AFields[LLevel].LabelFilter);
  ApplyValueFilter(AParent.Children, AFields[LLevel].ValueFilter, AIsRowAxis);
  ApplyTopFilter(AParent.Children, AFields[LLevel].TopFilter, AIsRowAxis);

  { 필터로 살아남은 자식이 바뀌었으므로 AParent.Leaves 를 그 합집합으로 다시 계산한다.
    재귀 호출이 부모 방향으로 되돌아가며 이 갱신이 루트까지 전파되므로, 숨긴 항목은
    모든 상위 소계·총합계에서도 함께 빠진다 }
  RecomputeLeaves(AParent);

  { 정렬 — 필터·가지치기가 끝나고 소계·총합계가 붙기 전에 이 레벨의 형제 노드를 정렬한다.
    소계·총합계는 정렬 대상이 아니며 TotalPosition 이 정한 자리에 그대로 놓인다 }
  SortAxisChildren(AParent.Children, AFields[LLevel], AIsRowAxis);

  { 소계 — AParent 자신을 만든 필드의 TotalPosition 이 기준이다. 자식이 2개 이상일 때만 의미가 있다 }
  if (AParent.Level >= 0) and (AParent.Children.Count >= 2) then
  begin
    var LOwnField := AFields[AParent.Level];

    if LOwnField.TotalPosition <> ptpHidden then
    begin
      var LSub := TPivotAxisNode.Create;
      LSub.Level := LLevel;
      LSub.Parent := AParent;
      LSub.IsTotal := True;
      LSub.Leaves := AParent.Leaves;
      LSub.Caption := AParent.Caption + ' 소계';

      if LOwnField.TotalPosition = ptpTop then
      begin
        AParent.Children.Insert(0, LSub);
      end
      else
      begin
        AParent.Children.Add(LSub);
      end;
    end;
  end;
end;

procedure TPivotEngine.BuildAxisTree(ARoot: TPivotAxisNode; const AFields: TArray<TPivotField>;
  const ALeafValues: TArray<TArray<Variant>>; ALeafCount: Integer; AIsRowAxis: Boolean);
begin
  var LAllLeaves: TArray<Integer>;
  SetLength(LAllLeaves, ALeafCount);
  for var I := 0 to ALeafCount - 1 do
  begin
    LAllLeaves[I] := I;
  end;

  if Length(AFields) = 0 then
  begin
    { 필드가 없으면 leaf 전체를 담는 노드 하나 — 이미 총합이므로 총합계는 만들지 않는다 }
    var LNode := TPivotAxisNode.Create;
    LNode.Level := 0;
    LNode.Parent := ARoot;
    LNode.Leaves := LAllLeaves;
    ARoot.Children.Add(LNode);
    Exit;
  end;

  BuildAxisChildren(ARoot, AFields, ALeafValues, LAllLeaves, AIsRowAxis);

  { 총합계 — 축의 첫 번째 필드의 TotalPosition 을 따른다. 레이블·값·Top N 필터로 형제가
    전부 걸러져 자식이 하나도 남지 않았으면(더할 것이 없으므로) 총합계도 만들지 않는다.
    Leaves 는 ARoot.Leaves — BuildAxisChildren 이 필터 적용 후 다시 계산해 둔 값이라
    숨긴 항목이 빠져 있다 }
  if (AFields[0].TotalPosition <> ptpHidden) and (ARoot.Children.Count > 0) then
  begin
    var LGrand := TPivotAxisNode.Create;
    LGrand.Level := 0;
    LGrand.Parent := ARoot;
    LGrand.IsGrandTotal := True;
    LGrand.IsTotal := True;
    LGrand.Leaves := ARoot.Leaves;
    LGrand.Caption := '총합계';

    if AFields[0].TotalPosition = ptpTop then
    begin
      ARoot.Children.Insert(0, LGrand);
    end
    else
    begin
      ARoot.Children.Add(LGrand);
    end;
  end;
end;

function TPivotEngine.CaptionOfValue(const AValue: Variant): string;
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Result := SRes(@SPivotBlankCaption);
  end
  else
  begin
    Result := VarToStr(AValue);
  end;
end;

procedure TPivotEngine.ClearCube;
begin
  FCellCache.Clear;
  FShowAsCache.Clear;
  FRowTotalCache.Clear;
  FColTotalCache.Clear;
  FGrandTotalCache.Clear;
  FColLeafCount := 0;
  FColLeafMap.Clear;
  SetLength(FColLeafValues, 0);
  SetLength(FColLines, 0);
  SetLength(FColMasks, 0);
  FreeAndNil(FColRoot);
  SetLength(FMeasureFields, 0);
  SetLength(FCubeRowFields, 0);
  SetLength(FCubeColFields, 0);
  FCubeBuilt := False;
  FRowLeafCount := 0;
  FRowLeafMap.Clear;
  FRowLeafSlots.Clear;
  SetLength(FRowLeafValues, 0);
  SetLength(FRowLines, 0);
  FreeAndNil(FRowRoot);
  FSlotCount := 0;
  FSlotMap.Clear;
  FSlotRows.Clear;
  FStores.Clear;
end;

procedure TPivotEngine.FieldRemoving(ASender: TObject);
begin
  { 주의: 계산 결과는 필드 개체를 가리키고 있다(측정 필드 목록, 축 노드). 필드가 해제되면 그것들을 그대로 읽는
    그리기·집계가 해제된 개체를 건드린다 — 다시 계산할 때까지 빈 상태로 둔다. }
  if not FDestroying then
  begin
    ClearCube;
  end;
end;

function TPivotEngine.CubeMatchesFields: Boolean;

  function Same(const ALeft, ARight: TArray<TPivotField>): Boolean;
  begin
    Result := Length(ALeft) = Length(ARight);
    if Result then
    begin
      for var I := 0 to High(ALeft) do
      begin
        if ALeft[I] <> ARight[I] then
        begin
          Exit(False);
        end;
      end;
    end;
  end;

begin
  Result := Same(FCubeRowFields, FFields.FieldsInArea(pvaRow)) and
    Same(FCubeColFields, FFields.FieldsInArea(pvaColumn)) and
    Same(FMeasureFields, FFields.FieldsInArea(pvaValue));
end;

procedure TPivotEngine.CollapseAll;
begin
  FCollapsedRowPaths.Clear;
  FCollapsedColPaths.Clear;
  FExpandedRowPaths.Clear;
  FExpandedColPaths.Clear;

  if Assigned(FRowRoot) then
  begin
    CollectCollapsiblePaths(FRowRoot, FCollapsedRowPaths);
  end;

  if Assigned(FColRoot) then
  begin
    CollectCollapsiblePaths(FColRoot, FCollapsedColPaths);
  end;

  RebuildLayout;
end;

procedure TPivotEngine.CollapseCol(ALine: Integer);
begin
  SetLineExpanded(FColLines, FCollapsedColPaths, ALine, False);
end;

procedure TPivotEngine.CollapseRow(ALine: Integer);
begin
  SetLineExpanded(FRowLines, FCollapsedRowPaths, ALine, False);
end;

procedure TPivotEngine.CollectCollapsiblePaths(ANode: TPivotAxisNode; ACollapsedPaths: TStringList);
begin
  for var LChild in ANode.Children do
  begin
    if LChild.Children.Count > 0 then
    begin
      ACollapsedPaths.Add(PathOfNode(LChild));
    end;

    CollectCollapsiblePaths(LChild, ACollapsedPaths);
  end;
end;

function TPivotEngine.ColLine(AIndex: Integer): TPivotAxisLine;
begin
  Result := FColLines[AIndex];
end;

function TPivotEngine.ColTotalValue(AColLine, AMeasure: Integer): Variant;
begin
  Result := Null;

  if (AColLine < 0) or (AColLine >= Length(FColMasks)) then
  begin
    Exit;
  end;

  { ARowLine 은 이 캐시 키에 넣지 않는다 — 열 총합은 행과 무관하므로, 키를
    (AColLine, AMeasure) 로 잡아야 넓은 행 구성(총합계·소계 등)에서 행마다 반복
    집계되지 않고 그 열의 모든 행이 결과를 공유한다 }
  var LKey := (Int64(AColLine) shl 32) or Int64(AMeasure);

  if FColTotalCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LAllRowLeaves: TArray<Integer>;
  SetLength(LAllRowLeaves, FRowLeafCount);

  for var I := 0 to FRowLeafCount - 1 do
  begin
    LAllRowLeaves[I] := I;
  end;

  Result := Aggregate(AMeasure, LAllRowLeaves, FColMasks[AColLine]);
  FColTotalCache.AddOrSetValue(LKey, Result);
end;

function TPivotEngine.CreateDrillSource(const ARowIndexes: TArray<Integer>): IPivotDataSource;
begin
  var LFieldCount := 0;

  if Assigned(FSource) then
  begin
    LFieldCount := FSource.FieldCount;
  end;

  { 필드 구성(이름·캡션·종류)을 원본과 동일하게 맞춘다 }
  var LFields: TArray<TPivotSourceField>;
  SetLength(LFields, LFieldCount);

  for var I := 0 to LFieldCount - 1 do
  begin
    LFields[I] := FSource.Field(I);
  end;

  { NewPivotArraySource 가 인터페이스를 돌려주므로 인터페이스 변수 하나만 들고 다닌다 —
    객체 참조와 인터페이스 참조를 섞지 않는다 }
  var LDrill := NewPivotArraySource(LFields);

  if Assigned(FSource) then
  begin
    for var LRow in ARowIndexes do
    begin
      { 범위를 벗어난 인덱스는 예외 없이 건너뛴다 }
      if (LRow < 0) or (LRow >= FSource.RowCount) then
      begin
        Continue;
      end;

      var LValues: TArray<Variant>;
      SetLength(LValues, LFieldCount);

      for var I := 0 to LFieldCount - 1 do
      begin
        LValues[I] := FSource.GetValue(LRow, I);
      end;

      LDrill.AddRow(LValues);
    end;
  end;

  Result := LDrill;
end;

function TPivotEngine.DivideOrNull(const ANumer, ADenom: Variant): Variant;
begin
  Result := Null;

  if VarIsNull(ANumer) or VarIsEmpty(ANumer) then
  begin
    Exit;
  end;

  if VarIsNull(ADenom) or VarIsEmpty(ADenom) then
  begin
    Exit;
  end;

  var LDenom: Double := ADenom;

  { 부동소수 오차를 감안해 정확히 0 비교 대신 IsZero 를 쓴다. 0 이면 Null — "비중 0%"는
    거짓말이므로 0 을 돌려주지 않는다 }
  if System.Math.IsZero(LDenom) then
  begin
    Exit;
  end;

  var LNumer: Double := ANumer;
  Result := LNumer / LDenom;
end;

procedure TPivotEngine.DoChanged;
begin
  if FSuppressChanged then
  begin
    Exit;
  end;

  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self);
  end;
end;

function TPivotEngine.DoProgress(APercent: Integer): Boolean;
begin
  Result := False;

  if not Assigned(FOnProgress) then
  begin
    Exit;
  end;

  FOnProgress(Self, APercent, Result);
end;

function TPivotEngine.DrillThrough(ARowLine, AColLine: Integer): TArray<Integer>;
begin
  SetLength(Result, 0);

  if not FDrillThroughEnabled then
  begin
    Exit;
  end;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColMasks)) then
  begin
    Exit;
  end;

  var LColMask := FColMasks[AColLine];

  { Aggregate 와 같은 순회 — 행 라인의 Leaves 를 훑으며 그 leaf 의 슬롯 목록을
    열 마스크로 걸러, 살아남은 슬롯의 원본 행 인덱스를 모두 합친다. 소계·총합계는
    Leaves 자체가 하위 leaf 들의 합집합이므로 자연스럽게 합집합이 된다 }
  var LRows := TList<Integer>.Create;
  try
    for var LRowLeaf in FRowLines[ARowLine].Node.Leaves do
    begin
      if (LRowLeaf < 0) or (LRowLeaf >= FRowLeafSlots.Count) then
      begin
        Continue;
      end;

      for var LRef in FRowLeafSlots[LRowLeaf] do
      begin
        if (LRef.ColLeaf < 0) or (LRef.ColLeaf >= Length(LColMask)) then
        begin
          Continue;
        end;

        if not LColMask[LRef.ColLeaf] then
        begin
          Continue;
        end;

        if (LRef.Slot < 0) or (LRef.Slot >= FSlotRows.Count) then
        begin
          Continue;
        end;

        LRows.AddRange(FSlotRows[LRef.Slot]);
      end;
    end;

    LRows.Sort;

    { 성질상 중복이 없어야 하지만(원본 행 하나는 정확히 하나의 슬롯에 속한다) 방어적으로
      중복을 제거한다 }
    var LUnique := TList<Integer>.Create;
    try
      var LPrevRow := -1;
      var LHasPrev := False;

      for var LRow in LRows do
      begin
        if LHasPrev and (LRow = LPrevRow) then
        begin
          Continue;
        end;

        LUnique.Add(LRow);
        LPrevRow := LRow;
        LHasPrev := True;
      end;

      Result := LUnique.ToArray;
    finally
      LUnique.Free;
    end;
  finally
    LRows.Free;
  end;
end;

procedure TPivotEngine.EndUpdate;
begin
  if FUpdateCount <= 0 then
  begin
    Exit;
  end;

  Dec(FUpdateCount);

  if FUpdateCount = 0 then
  begin
    if FPendingCube then
    begin
      { 큐브와 레이아웃은 대체 관계가 아니라 순차 단계다 — RebuildCube 는 leaf 셀과
        누적기만 만들 뿐 축 라인을 만들지 않으므로, 큐브를 다시 만들면 레이아웃도
        반드시 뒤따라야 한다("가장 무거운 것만 수행"은 결함이었다). 두 호출이 각자
        발생시키는 OnChanged 는 억제해 두었다가 끝난 뒤 한 번만 발생시킨다 }
      FSuppressChanged := True;
      try
        RebuildCube;
        RebuildLayout;
      finally
        FSuppressChanged := False;
      end;

      DoChanged;
    end
    else
    if FPendingLayout then
    begin
      RebuildLayout;
    end;
  end;
end;

function TPivotEngine.EnsureLeaf(const AMap: TDictionary<string, Integer>; const AKey: string;
  var ACount: Integer): Integer;
begin
  if AMap.TryGetValue(AKey, Result) then
  begin
    Exit;
  end;

  Result := ACount;
  Inc(ACount);
  AMap.Add(AKey, Result);
end;

procedure TPivotEngine.ExpandAll;
begin
  FCollapsedRowPaths.Clear;
  FCollapsedColPaths.Clear;
  FExpandedRowPaths.Clear;
  FExpandedColPaths.Clear;

  // 기본이 접힘이면 「전부 폄」 을 편 목록으로 남겨야 배치를 다시 짠 뒤에도 유지된다.
  if not FDefaultExpanded then
  begin
    if Assigned(FRowRoot) then
    begin
      CollectCollapsiblePaths(FRowRoot, FExpandedRowPaths);
    end;

    if Assigned(FColRoot) then
    begin
      CollectCollapsiblePaths(FColRoot, FExpandedColPaths);
    end;
  end;

  RebuildLayout;
end;

procedure TPivotEngine.ExpandCol(ALine: Integer);
begin
  SetLineExpanded(FColLines, FCollapsedColPaths, ALine, True);
end;

procedure TPivotEngine.ExpandRow(ALine: Integer);
begin
  SetLineExpanded(FRowLines, FCollapsedRowPaths, ALine, True);
end;

procedure TPivotEngine.FlattenAxis(ARoot: TPivotAxisNode; var ALines: TArray<TPivotAxisLine>);
begin
  var LList := TList<TPivotAxisLine>.Create;
  try
    for var LChild in ARoot.Children do
    begin
      FlattenNode(LChild, LList);
    end;

    ALines := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TPivotEngine.FlattenNode(ANode: TPivotAxisNode; AList: TList<TPivotAxisLine>);
begin
  if (ANode.Children.Count = 0) or (not ANode.Expanded) then
  begin
    var LLine: TPivotAxisLine;
    LLine.Node := ANode;
    LLine.Depth := ANode.Level;
    AList.Add(LLine);
    ANode.Span := 1;
    Exit;
  end;

  var LStartCount := AList.Count;

  for var LChild in ANode.Children do
  begin
    FlattenNode(LChild, AList);
  end;

  ANode.Span := AList.Count - LStartCount;
end;

function TPivotEngine.GetCell(ARowLine, AColLine: Integer): Variant;
begin
  Result := GetDisplayValue(ARowLine, AColLine);
end;

function TPivotEngine.GetColLeafCount: Integer;
begin
  Result := FColLeafCount;
end;

function TPivotEngine.GetColLineCount: Integer;
begin
  Result := Length(FColLines);
end;

function TPivotEngine.GetDisplayValue(ARowLine, AColLine: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  var LKey := (Int64(ARowLine) shl 32) or Int64(AColLine);

  if FShowAsCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  Result := GetRawValue(ARowLine, AColLine);
  var LMeasure := MeasureOfColLine(AColLine);

  if (LMeasure >= 0) and (LMeasure <= High(FMeasureFields)) then
  begin
    { 내부 계산(Row/Col/GrandTotalValue, RunningTotalAt, RankAt)은 반드시 GetRawValue 를
      써야 한다 — 여기서 GetDisplayValue 를 재귀 호출하면 백분율이 백분율 위에 겹친다 }
    case FMeasureFields[LMeasure].ShowAs of
      psPercentOfGrandTotal:
        begin
          Result := DivideOrNull(Result, GrandTotalValue(LMeasure));
        end;
      psPercentOfRowTotal:
        begin
          Result := DivideOrNull(Result, RowTotalValue(ARowLine, LMeasure));
        end;
      psPercentOfColumnTotal:
        begin
          Result := DivideOrNull(Result, ColTotalValue(AColLine, LMeasure));
        end;
      psRunningTotal:
        begin
          Result := RunningTotalAt(ARowLine, AColLine);
        end;
      psRank:
        begin
          Result := RankAt(ARowLine, AColLine);
        end;
    end;
  end;

  { RunningTotalAt/RankAt 은 같은 열의 다른 라인 값도 함께 캐시해 두므로, 여기서 한 번 더
    써도 값이 바뀌지 않는다(이미 채워진 키를 덮어쓸 뿐) }
  FShowAsCache.AddOrSetValue(LKey, Result);
end;

function TPivotEngine.GetMeasureCount: Integer;
begin
  Result := Length(FMeasureFields);
end;

function TPivotEngine.GetRawValue(ARowLine, AColLine: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  var LKey := (Int64(ARowLine) shl 32) or Int64(AColLine);

  if FCellCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LMeasure := MeasureOfColLine(AColLine);
  Result := Aggregate(LMeasure, FRowLines[ARowLine].Node.Leaves, FColMasks[AColLine]);
  FCellCache.Add(LKey, Result);
end;

function TPivotEngine.GetRowLeafCount: Integer;
begin
  Result := FRowLeafCount;
end;

function TPivotEngine.GetRowLineCount: Integer;
begin
  Result := Length(FRowLines);
end;

function TPivotEngine.GrandTotalValue(AMeasure: Integer): Variant;
begin
  { 측정 하나에 값 하나뿐이므로 AMeasure 만으로 캐시한다 — 셀마다(행·열 조합마다)
    전체 leaf 를 다시 훑지 않는다 }
  var LKey := Int64(AMeasure);

  if FGrandTotalCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LAllRowLeaves: TArray<Integer>;
  SetLength(LAllRowLeaves, FRowLeafCount);

  for var I := 0 to FRowLeafCount - 1 do
  begin
    LAllRowLeaves[I] := I;
  end;

  var LAllColMask: TArray<Boolean>;
  SetLength(LAllColMask, FColLeafCount);

  for var I := 0 to FColLeafCount - 1 do
  begin
    LAllColMask[I] := True;
  end;

  Result := Aggregate(AMeasure, LAllRowLeaves, LAllColMask);
  FGrandTotalCache.AddOrSetValue(LKey, Result);
end;

function TPivotEngine.LabelFilterPasses(const ACaption: string; AFilter: TPivotLabelFilter): Boolean;
begin
  case AFilter.Op of
    ploEquals:
      begin
        Result := SameText(ACaption, AFilter.Value1);
      end;
    ploNotEquals:
      begin
        Result := not SameText(ACaption, AFilter.Value1);
      end;
    ploContains:
      begin
        Result := ContainsText(ACaption, AFilter.Value1);
      end;
    ploNotContains:
      begin
        Result := not ContainsText(ACaption, AFilter.Value1);
      end;
    ploBeginsWith:
      begin
        Result := StartsText(AFilter.Value1, ACaption);
      end;
    ploEndsWith:
      begin
        Result := EndsText(AFilter.Value1, ACaption);
      end;
    ploGreater:
      begin
        Result := CompareText(ACaption, AFilter.Value1) > 0;
      end;
    ploGreaterEqual:
      begin
        Result := CompareText(ACaption, AFilter.Value1) >= 0;
      end;
    ploLess:
      begin
        Result := CompareText(ACaption, AFilter.Value1) < 0;
      end;
    ploLessEqual:
      begin
        Result := CompareText(ACaption, AFilter.Value1) <= 0;
      end;
    ploBetween:
      begin
        Result := (CompareText(ACaption, AFilter.Value1) >= 0) and (CompareText(ACaption, AFilter.Value2) <= 0);
      end;
  else
    Result := True;
  end;
end;

function TPivotEngine.LeafKeyOf(const AValues: TArray<Variant>): string;
begin
  var LBuilder := TStringBuilder.Create;
  try
    for var I := 0 to High(AValues) do
    begin
      if I > 0 then
      begin
        LBuilder.Append(#1);
      end;

      { NULL 은 #0 한 글자로 표기해 빈 문자열과 구분한다 }
      if VarIsNull(AValues[I]) or VarIsEmpty(AValues[I]) then
      begin
        LBuilder.Append(#0);
      end
      else
      begin
        LBuilder.Append(VarToStr(AValues[I]));
      end;
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

function TPivotEngine.IsExactMeasure(AMeasure: Integer): Boolean;
begin
  Result := (AMeasure >= 0) and (AMeasure < FStores.Count) and (FStores[AMeasure].IsCurrency or FStores[AMeasure].IsDecimal);
end;

function TPivotEngine.MeasureOfColLine(AColLine: Integer): Integer;
begin
  Result := 0;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  var LNode := FColLines[AColLine].Node;

  while Assigned(LNode) do
  begin
    if LNode.MeasureIndex >= 0 then
    begin
      Result := LNode.MeasureIndex;
      Exit;
    end;

    LNode := LNode.Parent;
  end;
end;

function TPivotEngine.PassesReportFilters(ARow: Integer; const AFilters: TArray<TReportFilter>): Boolean;
begin
  Result := True;

  for var I := 0 to High(AFilters) do
  begin
    var LText := CaptionOfValue(FSource.GetValue(ARow, AFilters[I].FieldIndex));

    // 주의: 판정은 여전히 TStringList.IndexOf 가 한다(대소문자 무시·CaseSensitive 설정을 그대로
    //   따르도록). 해시로 바꾼 것은 「같은 캡션을 또 묻지 않는 것」뿐이다 — 필터 필드의
    //   서로 다른 값은 행 수보다 훨씬 적다.
    var LPass: Boolean;
    if not AFilters[I].Memo.TryGetValue(LText, LPass) then
    begin
      LPass := AFilters[I].Values.IndexOf(LText) >= 0;
      AFilters[I].Memo.Add(LText, LPass);
    end;

    if not LPass then
    begin
      Result := False;
      Exit;
    end;
  end;
end;

function TPivotEngine.PathOfNode(ANode: TPivotAxisNode): string;
begin
  if (not Assigned(ANode)) or (ANode.Level < 0) then
  begin
    Result := '';
    Exit;
  end;

  if (not Assigned(ANode.Parent)) or (ANode.Parent.Level < 0) then
  begin
    Result := ANode.Caption;
    Exit;
  end;

  Result := PathOfNode(ANode.Parent) + #1 + ANode.Caption;
end;

function TPivotEngine.PrepareReportFilters: TArray<TReportFilter>;
begin
  Result := nil;

  for var LField in FFields.FieldsInArea(pvaFilter) do
  begin
    { FilterValues 가 비어 있으면 전체 허용 }
    if LField.FilterValues.Count = 0 then
    begin
      Continue;
    end;

    var LIdx := FSource.IndexOfField(LField.FieldName);
    if LIdx < 0 then
    begin
      Continue;
    end;

    var LFilter: TReportFilter;
    LFilter.FieldIndex := LIdx;
    LFilter.Values := LField.FilterValues;
    LFilter.Memo := TDictionary<string, Boolean>.Create;
    Result := Result + [LFilter];
  end;
end;
function TPivotEngine.ProfileField(AFieldIndex: Integer): TPivotFieldProfile;
begin
  Result := Default(TPivotFieldProfile);

  if (not Assigned(FSource)) or (AFieldIndex < 0) or (AFieldIndex >= FSource.FieldCount) then
  begin
    Exit;
  end;

  if FFieldProfiles.TryGetValue(AFieldIndex, Result) then
  begin
    Exit;
  end;

  { 순수 메모리 스캔이다 — 세 소스(배열·데이터셋·SQL) 모두 자체 버퍼를 갖고 있어
    이 스캔이 DB 나 외부로 추가 질의를 내보내지 않는다. }
  var LDistinctSeen := TDictionary<string, Boolean>.Create;
  try
    var LSamples: TArray<string>;
    var LNullCount := 0;
    var LTruncated := False;
    var LRowLimit := FSource.RowCount;

    if (FProfileRowLimit > 0) and (LRowLimit > FProfileRowLimit) then
    begin
      LRowLimit := FProfileRowLimit;
      { 행 상한에 걸리면 나머지 행은 보지 못했으므로 조사 자체가 불완전하다 —
        고유값 상한과 무관하게 하한으로 취급한다 }
      LTruncated := True;
    end;

    for var I := 0 to LRowLimit - 1 do
    begin
      var LValue := FSource.GetValue(I, AFieldIndex);

      if VarIsNull(LValue) or VarIsEmpty(LValue) then
      begin
        { NULL 은 고유값으로 세지 않는다 — NullCount 로만 집계한다 }
        Inc(LNullCount);
        Continue;
      end;

      { 캡션 변환은 축 캡션과 같은 규칙을 쓴다 — CaptionOfValue 재사용 }
      var LCaption := CaptionOfValue(LValue);

      if LDistinctSeen.ContainsKey(LCaption) then
      begin
        Continue;
      end;

      if (FProfileDistinctLimit > 0) and (LDistinctSeen.Count >= FProfileDistinctLimit) then
      begin
        LTruncated := True;
        Break;
      end;

      LDistinctSeen.Add(LCaption, True);

      if Length(LSamples) < PIVOT_PROFILE_SAMPLE_LIMIT then
      begin
        { 표본은 등장 순서대로 앞에서 채운다 }
        LSamples := LSamples + [LCaption];
      end;
    end;

    Result.DistinctCount := LDistinctSeen.Count;
    Result.NullCount := LNullCount;
    Result.Samples := LSamples;
    Result.Truncated := LTruncated;
    Result.Valid := True;
  finally
    LDistinctSeen.Free;
  end;

  FFieldProfiles.AddOrSetValue(AFieldIndex, Result);
end;

function TPivotEngine.RankAt(ARowLine, AColLine: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  { (라인 인덱스, 원값) 쌍을 모은다 — 소계·총합계·Null 라인은 곧바로 Null 로 캐시해 두고
    순위 대상에서 뺀다 }
  var LEntries := TList<TPair<Integer, Variant>>.Create;
  try
    for var I := 0 to High(FRowLines) do
    begin
      var LKey := (Int64(I) shl 32) or Int64(AColLine);

      if FRowLines[I].Node.IsTotal then
      begin
        FShowAsCache.AddOrSetValue(LKey, Null);
        Continue;
      end;

      var LRaw := GetRawValue(I, AColLine);

      if VarIsNull(LRaw) or VarIsEmpty(LRaw) then
      begin
        FShowAsCache.AddOrSetValue(LKey, Null);
        Continue;
      end;

      LEntries.Add(TPair<Integer, Variant>.Create(I, LRaw));
    end;

    { 값 내림차순 정렬 — 동점은 같은 순위, 다음 순위는 건너뛴다(1, 1, 3) }
    LEntries.Sort(TComparer<TPair<Integer, Variant>>.Construct(
      function(const ALeft, ARight: TPair<Integer, Variant>): Integer
      begin
        Result := ComparePivotNumbers(ARight.Value, ALeft.Value);
      end));

    var LRank := 0;
    var LPrevValue: Variant := 0;
    var LHasPrev := False;

    for var I := 0 to LEntries.Count - 1 do
    begin
      var LEntry := LEntries[I];

      var LTie := LHasPrev;
      if LTie then
      begin
        LTie := if VarIsCustom(LEntry.Value) then LEntry.Value = LPrevValue
          else System.Math.SameValue(Double(LEntry.Value), Double(LPrevValue));
      end;

      if not LTie then
      begin
        LRank := I + 1;
      end;

      var LKey := (Int64(LEntry.Key) shl 32) or Int64(AColLine);
      FShowAsCache.AddOrSetValue(LKey, LRank);
      LPrevValue := LEntry.Value;
      LHasPrev := True;
    end;
  finally
    LEntries.Free;
  end;

  var LResultKey := (Int64(ARowLine) shl 32) or Int64(AColLine);
  FShowAsCache.TryGetValue(LResultKey, Result);
end;

procedure TPivotEngine.AutoLayout;
type
  TCandidate = record
    Index: Integer;
    Kind: TPivotFieldKind;
    Distinct: Integer;
  end;
begin
  if not Assigned(FSource) then
  begin
    Exit;
  end;

  { 이미 사람이(또는 코드가) 배치해 두었으면 건드리지 않는다. }
  for var I := 0 to FFields.Count - 1 do
  begin
    if FFields[I].Area <> pvaNone then
    begin
      Exit;
    end;
  end;

  var LRows := FSource.RowCount;
  if LRows = 0 then
  begin
    Exit;
  end;

  var LDims: TArray<TCandidate>;
  var LDates: TArray<TCandidate>;
  var LMeasures: TArray<TCandidate>;

  for var I := 0 to FSource.FieldCount - 1 do
  begin
    var LProfile := ProfileField(I);
    if not LProfile.Valid then
    begin
      Continue;
    end;

    var LCand: TCandidate;
    LCand.Index := I;
    LCand.Kind := FSource.Field(I).Kind;
    LCand.Distinct := LProfile.DistinctCount;

    { ①식별자 — 고유값이 행 수의 8할을 넘으면 묶어도 한 줄씩이라 표가 되지 않는다.
      주의: Truncated 면 DistinctCount 는 하한이므로 그것만으로도 판정에 충분하다. }
    if (not LProfile.Truncated) and (LRows > 4) and (LCand.Distinct > (LRows * 4) div 5) then
    begin
      { 숫자면 값으로는 여전히 쓸 만하다(금액·수량이 대개 여기 든다). }
      if LCand.Kind in [pfkNumber, pfkCurrency, pfkDecimal] then
      begin
        LMeasures := LMeasures + [LCand];
      end;

      Continue;
    end;

    case LCand.Kind of
      pfkDate:
        begin
          LDates := LDates + [LCand];
        end;
      pfkNumber, pfkCurrency:
        begin
          { ③고유값이 적은 숫자는 코드다 — 합계를 내면 뜻이 없다. }
          if LCand.Distinct <= 24 then
          begin
            LDims := LDims + [LCand];
          end
          else
          begin
            LMeasures := LMeasures + [LCand];
          end;
        end;
    else
      begin
        LDims := LDims + [LCand];
      end;
    end;
  end;

  { 고유값이 적은 것부터 — 축에는 값이 적은 쪽이 읽기 쉽다. }
  for var I := 0 to High(LDims) - 1 do
  begin
    for var J := 0 to High(LDims) - 1 - I do
    begin
      if LDims[J].Distinct > LDims[J + 1].Distinct then
      begin
        var LTmp := LDims[J];
        LDims[J] := LDims[J + 1];
        LDims[J + 1] := LTmp;
      end;
    end;
  end;

  BeginUpdate;
  try
    { ⑤행에 최대 2개. }
    var LRowsUsed := 0;
    for var I := 0 to High(LDims) do
    begin
      if LRowsUsed >= 2 then
      begin
        Break;
      end;

      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LDims[I].Index).Name;
      LField.Area := pvaRow;
      Inc(LRowsUsed);
    end;

    { ②날짜가 있으면 열, 없으면 남은 차원 하나를 열로. }
    if Length(LDates) > 0 then
    begin
      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LDates[0].Index).Name;
      LField.Area := pvaColumn;
    end
    else
    if High(LDims) >= LRowsUsed then
    begin
      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LDims[LRowsUsed].Index).Name;
      LField.Area := pvaColumn;
    end;

    { ④값 — 최대 2개까지. }
    var LValuesUsed := 0;
    for var I := 0 to High(LMeasures) do
    begin
      if LValuesUsed >= 2 then
      begin
        Break;
      end;

      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LMeasures[I].Index).Name;
      LField.Area := pvaValue;
      LField.Aggregate := pvgSum;
      Inc(LValuesUsed);
    end;

    { ⑥값이 없으면 개수라도 낸다 — 빈 칸만 있는 표보다 낫다. }
    if (LValuesUsed = 0) and (LRowsUsed > 0) then
    begin
      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LDims[0].Index).Name;
      LField.Area := pvaValue;
      LField.Aggregate := pvgCount;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TPivotEngine.RebuildCube;
begin
  { 재진입 가드 — RebuildLayout 과 플래그를 공유한다. 이 함수 안에서 RebuildLayout 을
    부르는 경로는 없으므로 문제되지 않는다. EndUpdate 가 두 함수를 연달아 부를 때는
    각 호출이 자신의 finally 에서 플래그를 풀고 돌아오므로 다음 호출이 정상 진입한다.
    가드가 트립되면(주로 OnChanged 핸들러가 동기적으로 재계산을 다시 요청하는 경우)
    호출부가 알 수 있도록 로그를 남긴다 — 아무 흔적 없이 사라지지 않게 한다 }
  if FInRebuild then
  begin
    TLog.Instance.Debug('재계산 재진입 차단 — 호출이 무시됨(RebuildCube)', 'PIVOT');
    Exit;
  end;

  { DoChanged 는 FInRebuild 가 풀린 뒤(가드 밖)에서 발생시킨다 — OnChanged 핸들러가
    동기적으로 RebuildCube/RebuildLayout 을 다시 호출하는 흔한 패턴(변경을 보고 다시
    계산)을 이 가드가 삼켜버리지 않게 하기 위함이다. 실제로 재계산이 수행된 경우에만
    아래에서 LDidWork 를 True 로 남긴다. 지연(BeginUpdate)·취소·상한 예외 경로는 try
    안에서 곧바로 Exit/raise 하므로 이 값을 결코 읽지 않는다(초기값을 미리 지정하면
    "쓰고 안 읽는 대입"으로 힌트가 나므로 선언만 해 둔다) }
  var LDidWork: Boolean;
  var LFilters: TArray<TReportFilter> := nil;
  FInRebuild := True;
  try
    if FUpdateCount > 0 then
    begin
      FPendingCube := True;
      Exit;
    end;

    FPendingCube := False;
    ClearCube;
    Inc(FRebuildCubeCount);

    if Assigned(FSource) then
    begin
      FMeasureFields := FFields.FieldsInArea(pvaValue);
      FCubeRowFields := FFields.FieldsInArea(pvaRow);
      FCubeColFields := FFields.FieldsInArea(pvaColumn);
      FCubeBuilt := True;

      // 주의: 필드 이름 → 원본 인덱스는 루프 밖에서 한 번만 푼다. IndexOfField 는 이름 선형 비교라
      //   행마다 부르면 (행 수 × 필드 수 × 원본 필드 수) 번 SameText 가 돈다.
      var LRowIndexes := ResolveFieldIndexes(FFields.FieldsInArea(pvaRow));
      var LColIndexes := ResolveFieldIndexes(FFields.FieldsInArea(pvaColumn));
      var LMeasureIndexes := ResolveFieldIndexes(FMeasureFields);
      LFilters := PrepareReportFilters;

      { 측정별 누적기 준비 — 값 종류는 원본 필드에서 가져온다 }
      for var I := 0 to High(FMeasureFields) do
      begin
        var LIdx := LMeasureIndexes[I];
        var LKind := pfkNumber;
        if LIdx >= 0 then
        begin
          LKind := FSource.Field(LIdx).Kind;
        end;

        FStores.Add(TMeasureStore.Create(LKind));
      end;

      var LTotalRows := FSource.RowCount;
      var LLastPercent := -1;
      var LCancelled := False;

      { 원본을 한 번만 순회 }
      for var LRow := 0 to LTotalRows - 1 do
      begin
        if Assigned(FOnProgress) then
        begin
          { 1% 단위로만 알린다 — 매 행마다 부르면 그 자체가 병목이 된다.
            행 수가 100 미만이면 매 행이 1% 이상이라 자연스럽게 매 행 호출된다 }
          var LPercent := (LRow + 1) * 100 div LTotalRows;

          if LPercent <> LLastPercent then
          begin
            LLastPercent := LPercent;

            if DoProgress(LPercent) then
            begin
              LCancelled := True;
              Break;
            end;
          end;
        end;

        if not PassesReportFilters(LRow, LFilters) then
        begin
          Continue;
        end;

        var LRowValues := ValuesOf(LRow, LRowIndexes);
        var LColValues := ValuesOf(LRow, LColIndexes);
        var LRowKey := LeafKeyOf(LRowValues);
        var LColKey := LeafKeyOf(LColValues);
        var LPrevRowCount := FRowLeafCount;
        var LPrevColCount := FColLeafCount;
        var LRowLeaf := EnsureLeaf(FRowLeafMap, LRowKey, FRowLeafCount);
        var LColLeaf := EnsureLeaf(FColLeafMap, LColKey, FColLeafCount);

        if LRowLeaf = LPrevRowCount then
        begin
          { 새로 생긴 행 leaf — 축 트리 구성에 쓸 값 배열을 보관한다.
            배로 늘리고 루프가 끝난 뒤 개수에 맞춰 자른다(leaf 마다 +1 재할당 방지) }
          if FRowLeafCount > Length(FRowLeafValues) then
          begin
            SetLength(FRowLeafValues, Max(16, Length(FRowLeafValues) * 2));
          end;

          FRowLeafValues[LRowLeaf] := LRowValues;
        end;

        if LColLeaf = LPrevColCount then
        begin
          if FColLeafCount > Length(FColLeafValues) then
          begin
            SetLength(FColLeafValues, Max(16, Length(FColLeafValues) * 2));
          end;

          FColLeafValues[LColLeaf] := LColValues;
        end;

        var LSlot := SlotOf(LRowLeaf, LColLeaf);

        if FDrillThroughEnabled then
        begin
          { 슬롯당 기여 원본 행 인덱스를 모은다. 원본 행 하나는 정확히 하나의 슬롯에
            속하므로(슬롯 안에서는 여러 행이 모일 수 있다), 전체 저장량은 원본 행
            수만큼의 Integer 뿐이다 }
          while FSlotRows.Count <= LSlot do
          begin
            FSlotRows.Add(TList<Integer>.Create);
          end;

          FSlotRows[LSlot].Add(LRow);
        end;

        for var M := 0 to High(FMeasureFields) do
        begin
          var LIdx := LMeasureIndexes[M];
          if LIdx < 0 then
          begin
            Continue;
          end;

          var LValue := FSource.GetValue(LRow, LIdx);
          if VarIsNull(LValue) or VarIsEmpty(LValue) then
          begin
            Continue;
          end;

          FStores[M].Accumulate(LSlot, LValue);
        end;
      end;

      SetLength(FRowLeafValues, FRowLeafCount);
      SetLength(FColLeafValues, FColLeafCount);

      if LCancelled then
      begin
        { 사용자 취소는 오류가 아니다 — 큐브를 빈 상태로 되돌리고 조용히 빠져나온다 }
        ClearCube;
        TLog.Instance.Debug('큐브 재구성이 사용자 요청으로 취소되었습니다', 'PIVOT');
        Exit;
      end;
    end;

    { 축 항목 상한 — 행 축·열 축 각각의 leaf 수에 대한 상한이지 둘의 곱이 아니다.
      조용히 잘라내지 않고 예외를 던지되, 던지기 전에 큐브를 정리된 상태로 되돌려
      반쯤 만들어진 큐브가 남지 않게 한다. 0 이하면 상한 없음이다 }
    if (FMaxAxisItems > 0) and (FRowLeafCount > FMaxAxisItems) then
    begin
      var LCount := FRowLeafCount;
      var LMax := FMaxAxisItems;
      ClearCube;
      TLog.Instance.Warn(Format('행 축 leaf 수 상한 초과 — %d개(상한 %d)', [LCount, LMax]), 'PIVOT');
      raise EPivotError.CreateFmt(
        '행 축의 항목이 너무 많습니다(%d개, 상한 %d). 필드를 줄이거나 필터를 추가하세요.',
        [LCount, LMax]);
    end;

    if (FMaxAxisItems > 0) and (FColLeafCount > FMaxAxisItems) then
    begin
      var LCount := FColLeafCount;
      var LMax := FMaxAxisItems;
      ClearCube;
      TLog.Instance.Warn(Format('열 축 leaf 수 상한 초과 — %d개(상한 %d)', [LCount, LMax]), 'PIVOT');
      raise EPivotError.CreateFmt(
        '열 축의 항목이 너무 많습니다(%d개, 상한 %d). 필드를 줄이거나 필터를 추가하세요.',
        [LCount, LMax]);
    end;

    TLog.Instance.Debug(Format('큐브 재구성 — 행 leaf %d, 열 leaf %d, 슬롯 %d',
      [FRowLeafCount, FColLeafCount, FSlotCount]), 'PIVOT');

    LDidWork := True;
  finally
    ReleaseReportFilters(LFilters);
    FInRebuild := False;
  end;

  if LDidWork then
  begin
    DoChanged;
  end;
end;

procedure TPivotEngine.RebuildLayout;
begin
  { 주의: 배치는 큐브를 만들 때의 필드 구성을 전제로 한다(leaf 값 배열의 길이가 그때의 필드 수다). 그 뒤에 행·열·
    값 필드를 더하거나 옮겼는데 배치만 다시 짜면 배열을 범위 밖으로 읽는다 — 구성이 달라졌으면 큐브부터 다시 만든다. }
  if FCubeBuilt and (not FInRebuild) and (FUpdateCount = 0) and not CubeMatchesFields then
  begin
    RebuildCube;
  end;

  { 재진입 가드 — RebuildCube 와 플래그를 공유한다(자세한 내용은 RebuildCube 주석 참조).
    가드가 트립되면 호출부가 알 수 있도록 로그를 남긴다 }
  if FInRebuild then
  begin
    TLog.Instance.Debug('재계산 재진입 차단 — 호출이 무시됨(RebuildLayout)', 'PIVOT');
    Exit;
  end;

  { DoChanged 를 가드 밖(FInRebuild 해제 이후)에서 발생시키는 이유·LDidWork 를 초기값
    없이 선언하는 이유는 RebuildCube 의 동일한 주석을 참조 }
  var LDidWork: Boolean;
  FInRebuild := True;
  try
    if FUpdateCount > 0 then
    begin
      FPendingLayout := True;
      Exit;
    end;

    FPendingLayout := False;
    FreeAndNil(FRowRoot);
    FreeAndNil(FColRoot);
    FCellCache.Clear;
    FShowAsCache.Clear;
    FRowTotalCache.Clear;
    FColTotalCache.Clear;
    FGrandTotalCache.Clear;
    SetLength(FColMasks, 0);
    SetLength(FRowLines, 0);
    SetLength(FColLines, 0);

    FRowRoot := TPivotAxisNode.Create;
    FRowRoot.Level := -1;
    FColRoot := TPivotAxisNode.Create;
    FColRoot.Level := -1;

    var LRowFields := FFields.FieldsInArea(pvaRow);
    var LColFields := FFields.FieldsInArea(pvaColumn);

    BuildAxisTree(FRowRoot, LRowFields, FRowLeafValues, FRowLeafCount, True);
    BuildAxisTree(FColRoot, LColFields, FColLeafValues, FColLeafCount, False);

    if MeasureCount > 1 then
    begin
      AttachMeasureLevel(FColRoot);
    end;

    { RebuildLayout 이 트리를 새로 만들면 노드 객체가 통째로 바뀌므로, 경로 기반
      접힘 목록으로 이전 Expanded 상태를 되살린다(목록에 없으면 DefaultExpanded) }
    ApplyCollapsedState(FRowRoot, FCollapsedRowPaths, FExpandedRowPaths);
    ApplyCollapsedState(FColRoot, FCollapsedColPaths, FExpandedColPaths);

    FlattenAxis(FRowRoot, FRowLines);
    FlattenAxis(FColRoot, FColLines);

    { 열 라인마다 열 마스크를 한 번만 만들어 보관한다 — 셀마다 새로 만들지 않는다 }
    SetLength(FColMasks, Length(FColLines));

    for var I := 0 to High(FColLines) do
    begin
      var LMask: TArray<Boolean>;
      SetLength(LMask, FColLeafCount);

      for var LLeaf in FColLines[I].Node.Leaves do
      begin
        LMask[LLeaf] := True;
      end;

      FColMasks[I] := LMask;
    end;

    LDidWork := True;
  finally
    FInRebuild := False;
  end;

  if LDidWork then
  begin
    DoChanged;
  end;
end;

procedure TPivotEngine.RecomputeLeaves(ANode: TPivotAxisNode);
begin
  var LLeaves := TList<Integer>.Create;
  try
    for var LChild in ANode.Children do
    begin
      LLeaves.AddRange(LChild.Leaves);
    end;

    ANode.Leaves := LLeaves.ToArray;
  finally
    LLeaves.Free;
  end;
end;

procedure TPivotEngine.ReleaseReportFilters(var AFilters: TArray<TReportFilter>);
begin
  for var I := 0 to High(AFilters) do
  begin
    FreeAndNil(AFilters[I].Memo);
  end;

  AFilters := nil;
end;

function TPivotEngine.ResolveFieldIndexes(const AFields: TArray<TPivotField>): TArray<Integer>;
begin
  SetLength(Result, Length(AFields));

  for var I := 0 to High(AFields) do
  begin
    Result[I] := FSource.IndexOfField(AFields[I].FieldName);
  end;
end;

function TPivotEngine.RowLine(AIndex: Integer): TPivotAxisLine;
begin
  Result := FRowLines[AIndex];
end;

function TPivotEngine.RowTotalValue(ARowLine, AMeasure: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  { AColLine 은 이 캐시 키에 넣지 않는다 — 행 총합은 열과 무관하므로, 키를
    (ARowLine, AMeasure) 로 잡아야 넓은 열 구성에서 같은 행(특히 Leaves 가 전체 leaf 인
    총합계·소계 행)을 열마다 반복 집계하지 않고 그 행의 모든 열이 결과를 공유한다 }
  var LKey := (Int64(ARowLine) shl 32) or Int64(AMeasure);

  if FRowTotalCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LAllColMask: TArray<Boolean>;
  SetLength(LAllColMask, FColLeafCount);

  for var I := 0 to FColLeafCount - 1 do
  begin
    LAllColMask[I] := True;
  end;

  Result := Aggregate(AMeasure, FRowLines[ARowLine].Node.Leaves, LAllColMask);
  FRowTotalCache.AddOrSetValue(LKey, Result);
end;

function TPivotEngine.RunningTotalAt(ARowLine, AColLine: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  var LMeasure := MeasureOfColLine(AColLine);

  if (LMeasure < 0) or (LMeasure >= FStores.Count) then
  begin
    Exit;
  end;

  var LIsCurrency := FStores[LMeasure].IsCurrency;
  var LIsDecimal := FStores[LMeasure].IsDecimal;
  var LSumC: Currency := 0;
  var LSumD: Variant := 0;
  var LSumF: Double := 0;
  var LSumI: Int64 := 0;
  var LIsWhole := True;

  { 같은 열의 leaf 행 라인만 축 순서대로 훑어 누적한다. 소계·총합계 라인은 누계 대상에서
    빼고 원값을 그대로 캐시해 둔다. 한 번의 호출로 그 열 전체를 채우므로, 행마다 따로
    호출하면 O(N^2) 이 되는 것을 막는다 }
  for var I := 0 to High(FRowLines) do
  begin
    var LKey := (Int64(I) shl 32) or Int64(AColLine);

    if FRowLines[I].Node.IsTotal then
    begin
      FShowAsCache.AddOrSetValue(LKey, GetRawValue(I, AColLine));
      Continue;
    end;

    var LRaw := GetRawValue(I, AColLine);

    if not (VarIsNull(LRaw) or VarIsEmpty(LRaw)) then
    begin
      if LIsDecimal then
      begin
        LSumD := LSumD + LRaw;
      end
      else
      if LIsCurrency then
      begin
        LSumF := LSumF + Double(LRaw);
        // 넘친 합은 실수로 온다(CurrencySum) — 그러면 누계도 실수다.
        if VarIsType(LRaw, varCurrency) or (System.Abs(LSumF) < 900000000000000.0) then
        begin
          var LValue: Currency := LRaw;
          LSumC := LSumC + LValue;
        end;
      end
      else
      begin
        var LValue: Double := LRaw;
        LSumF := LSumF + LValue;
        // 15자리까지의 정수는 Double 로, 그보다 긴 정수는 Int64 로 온다(WholeOr).
        LIsWhole := LIsWhole and (VarIsType(LRaw, varInt64) or ((System.Abs(LValue) < CLongWhole) and (Frac(LValue) = 0)));
        if LIsWhole then
        begin
          LSumI := AddWhole(LSumI, if VarIsType(LRaw, varInt64) then Int64(LRaw) else Trunc(LValue));
        end;
      end;
    end;

    var LRunning: Variant;

    if LIsDecimal then
    begin
      LRunning := LSumD;
    end
    else
    if LIsCurrency then
    begin
      LRunning := CurrencySum(LSumC, LSumF);
    end
    else
    begin
      LRunning := WholeOr(LSumF, LSumI, LIsWhole);
    end;

    FShowAsCache.AddOrSetValue(LKey, LRunning);
  end;

  var LResultKey := (Int64(ARowLine) shl 32) or Int64(AColLine);
  FShowAsCache.TryGetValue(LResultKey, Result);
end;

procedure TPivotEngine.SetDrillThroughEnabled(const AValue: Boolean);
begin
  if FDrillThroughEnabled = AValue then
  begin
    Exit;
  end;

  FDrillThroughEnabled := AValue;

  if not FDrillThroughEnabled then
  begin
    { 끄는 순간 이미 모아 둔 슬롯별 원본 행 인덱스를 즉시 해제해 메모리를 돌려준다 }
    FSlotRows.Clear;
  end;
end;

procedure TPivotEngine.SetLineExpanded(const ALines: TArray<TPivotAxisLine>; ACollapsedPaths: TStringList;
  ALine: Integer; AExpanded: Boolean);
begin
  if (ALine < 0) or (ALine >= Length(ALines)) then
  begin
    Exit;
  end;

  var LTarget := ToggleTargetOf(ALines[ALine].Node);

  if not Assigned(LTarget) then
  begin
    Exit;
  end;

  SetNodeExpanded(LTarget, ACollapsedPaths = FCollapsedRowPaths, AExpanded);
end;

procedure TPivotEngine.SetNodeExpanded(ANode: TPivotAxisNode; AIsRowAxis, AExpanded: Boolean);
begin
  // 접고 펼 수 있는 것은 자식이 있는 진짜 그룹뿐이다(축의 내부 루트는 아니다).
  if (not Assigned(ANode)) or (ANode.Level < 0) or (ANode.Children.Count = 0) then
  begin
    Exit;
  end;

  var LTarget := ANode;
  LTarget.Expanded := AExpanded;
  var LPath := PathOfNode(LTarget);

  var ACollapsedPaths := FCollapsedColPaths;
  var LExpandedPaths := FExpandedColPaths;
  if AIsRowAxis then
  begin
    ACollapsedPaths := FCollapsedRowPaths;
    LExpandedPaths := FExpandedRowPaths;
  end;

  if AExpanded then
  begin
    var LIndex := ACollapsedPaths.IndexOf(LPath);

    if LIndex >= 0 then
    begin
      ACollapsedPaths.Delete(LIndex);
    end;

    LExpandedPaths.Add(LPath);
  end
  else
  begin
    var LIndex := LExpandedPaths.IndexOf(LPath);

    if LIndex >= 0 then
    begin
      LExpandedPaths.Delete(LIndex);
    end;

    ACollapsedPaths.Add(LPath);
  end;

  RebuildLayout;
end;

procedure TPivotEngine.SetSource(const AValue: IPivotDataSource);
begin
  if FSource = AValue then
  begin
    Exit;
  end;

  FSource := AValue;
  ClearCube;

  { 필드 프로파일 캐시는 원본이 바뀔 때만 무효화한다. ClearCube 는 RebuildCube 시작
    시에도 호출되는데, RebuildCube/RebuildLayout 은 이미 배치된 필드만 재계산할 뿐
    Source 자체를 다시 읽지 않으므로(원본이 그대로다) 그 안에서 프로파일 캐시까지
    비우면 매 RebuildCube 마다 헛되이 재스캔하게 된다 — 그래서 ClearCube 안이 아니라
    여기서만 비운다. }
  FFieldProfiles.Clear;
end;

function TPivotEngine.SlotOf(ARowLeaf, AColLeaf: Integer): Integer;
begin
  var LKey := (UInt64(ARowLeaf) shl 32) or UInt64(AColLeaf);

  if FSlotMap.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  Result := FSlotCount;
  Inc(FSlotCount);
  FSlotMap.Add(LKey, Result);

  for var LStore in FStores do
  begin
    LStore.Grow(FSlotCount);
  end;

  while FRowLeafSlots.Count <= ARowLeaf do
  begin
    FRowLeafSlots.Add(TList<TSlotRef>.Create);
  end;

  var LRef: TSlotRef;
  LRef.ColLeaf := AColLeaf;
  LRef.Slot := Result;
  FRowLeafSlots[ARowLeaf].Add(LRef);
end;

{ 축 레이블 둘을 견준다. 둘 다 숫자로 읽히면 수로, 둘 다 날짜로 읽히면 날짜로, 아니면 글자로 견준다.
  주의: 글자로만 견주면 숫자 축이 1, 10, 11, 12, 2 … 로, 날짜 축이 지역 날짜 표기의 글자 순으로 선다. }
function ComparePivotLabels(const ALeft, ARight: string): Integer;
begin
  var LLeftNumber, LRightNumber: Double;
  if TryReadNumber(ALeft, LLeftNumber) and TryReadNumber(ARight, LRightNumber) then
  begin
    // 15자리를 넘는 수 둘은 Double 로 같아 보일 수 있다 — 그때만 끝자리까지 견준다.
    Result := System.Math.CompareValue(LLeftNumber, LRightNumber);
    var LLeftExact, LRightExact: TDecimal;
    if (Result = 0) and TryReadNumber(ALeft, LLeftExact) and TryReadNumber(ARight, LRightExact) then
    begin
      Result := TDecimal.Compare(LLeftExact, LRightExact);
    end;

    Exit;
  end;

  var LLeftDate, LRightDate: TDateTime;
  if TryStrToDateTime(ALeft, LLeftDate) and TryStrToDateTime(ARight, LRightDate) then
  begin
    Exit(System.Math.CompareValue(Double(LLeftDate), Double(LRightDate)));
  end;

  Result := CompareText(ALeft, ARight);
end;

procedure TPivotEngine.SortAxisChildren(AChildren: TObjectList<TPivotAxisNode>; AField: TPivotField;
  AIsRowAxis: Boolean);
var
  { 정렬 비교자(익명 메서드)가 캡처하므로 var 블록으로 선언한다 }
  LDescending: Boolean;
  LUseValue: Boolean;
  LKeys: TArray<string>;
  LValues: TArray<Variant>;
  LHasValues: TArray<Boolean>;
begin
  if AField.SortKind = pskNone then
  begin
    { 정렬하지 않는다 — 원본 등장 순서를 그대로 유지한다 }
    Exit;
  end;

  if AChildren.Count < 2 then
  begin
    Exit;
  end;

  LUseValue := (AField.SortKind = pskValueAsc) or (AField.SortKind = pskValueDesc);

  if LUseValue and ((AField.SortMeasure < 0) or (AField.SortMeasure >= MeasureCount)) then
  begin
    { SortMeasure 가 범위를 벗어나면 정렬을 무시하고 기존 순서를 유지한다(예외가 아니다) }
    Exit;
  end;

  LDescending := (AField.SortKind = pskLabelDesc) or (AField.SortKind = pskValueDesc);

  SetLength(LKeys, AChildren.Count);
  SetLength(LValues, AChildren.Count);
  SetLength(LHasValues, AChildren.Count);

  for var I := 0 to AChildren.Count - 1 do
  begin
    if LUseValue then
    begin
      var LRaw := AxisNodeMeasureValue(AChildren[I], AField.SortMeasure, AIsRowAxis);
      LHasValues[I] := not (VarIsNull(LRaw) or VarIsEmpty(LRaw));

      if LHasValues[I] then
      begin
        LValues[I] := LRaw;
      end
      else
      begin
        LValues[I] := 0;
      end;
    end
    else
    begin
      LKeys[I] := AChildren[I].Caption;
      LHasValues[I] := True;
    end;
  end;

  var LOrder: TArray<Integer>;
  SetLength(LOrder, AChildren.Count);

  for var I := 0 to AChildren.Count - 1 do
  begin
    LOrder[I] := I;
  end;

  TArray.Sort<Integer>(LOrder, TComparer<Integer>.Construct(
    function(const ALeft, ARight: Integer): Integer
    begin
      if LUseValue then
      begin
        { Null 집계값은 오름차순·내림차순 관계없이 항상 맨 뒤로 보낸다 }
        if LHasValues[ALeft] <> LHasValues[ARight] then
        begin
          if LHasValues[ALeft] then
          begin
            Result := -1;
          end
          else
          begin
            Result := 1;
          end;

          Exit;
        end;

        if LHasValues[ALeft] then
        begin
          if LDescending then
          begin
            Result := ComparePivotNumbers(LValues[ARight], LValues[ALeft]);
          end
          else
          begin
            Result := ComparePivotNumbers(LValues[ALeft], LValues[ARight]);
          end;
        end
        else
        begin
          Result := 0;
        end;
      end
      else
      begin
        if LDescending then
        begin
          Result := ComparePivotLabels(LKeys[ARight], LKeys[ALeft]);
        end
        else
        begin
          Result := ComparePivotLabels(LKeys[ALeft], LKeys[ARight]);
        end;
      end;

      { 동점이면 원래 인덱스로 승부한다 — TList.Sort/TArray.Sort 는 안정 정렬이 아니므로
        이 tie-breaker 가 없으면 동점 항목의 순서가 호출마다 흔들릴 수 있다 }
      if Result = 0 then
      begin
        Result := ALeft - ARight;
      end;
    end));

  { 정렬된 순서대로 다시 채운다. Extract 대신 OwnsObjects 를 잠시 꺼서 Clear 가 노드를
    해제하지 않게 한다 — 노드 소유권은 그대로 AChildren 이 유지한다 }
  var LOriginal := AChildren.ToArray;
  var LOwnsObjects := AChildren.OwnsObjects;
  AChildren.OwnsObjects := False;
  try
    AChildren.Clear;

    for var LIndex in LOrder do
    begin
      AChildren.Add(LOriginal[LIndex]);
    end;
  finally
    AChildren.OwnsObjects := LOwnsObjects;
  end;
end;

function TPivotEngine.ToggleTargetOf(ANode: TPivotAxisNode): TPivotAxisNode;
begin
  Result := ANode;

  { 진짜 leaf(자식 없음)는 접고 펼 대상이 될 수 없다 — 부모로 한 단계 올라간다.
    이미 접혀 있는 노드는 자식이 있으므로(Children.Count > 0) 그대로 자기 자신이 대상이다 }
  if Assigned(Result) and (Result.Children.Count = 0) then
  begin
    Result := Result.Parent;
  end;

  { 축의 내부 루트(Level < 0)에 닿았거나 여전히 자식이 없으면 접고 펼 대상이 없다 }
  if Assigned(Result) and ((Result.Level < 0) or (Result.Children.Count = 0)) then
  begin
    Result := nil;
  end;
end;

function TPivotEngine.ValueFilterPasses(const AValue: Variant; AFilter: TPivotValueFilter): Boolean;
begin
  Result := False;

  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Exit;
  end;

  var LValue: Double := AValue;

  case AFilter.Op of
    pvoEquals:
      begin
        Result := System.Math.SameValue(LValue, AFilter.Value1);
      end;
    pvoNotEquals:
      begin
        Result := not System.Math.SameValue(LValue, AFilter.Value1);
      end;
    pvoGreater:
      begin
        Result := LValue > AFilter.Value1;
      end;
    pvoGreaterEqual:
      begin
        Result := LValue >= AFilter.Value1;
      end;
    pvoLess:
      begin
        Result := LValue < AFilter.Value1;
      end;
    pvoLessEqual:
      begin
        Result := LValue <= AFilter.Value1;
      end;
    pvoBetween:
      begin
        Result := (LValue >= AFilter.Value1) and (LValue <= AFilter.Value2);
      end;
  end;
end;

function TPivotEngine.ValuesOf(ARow: Integer; const AFieldIndexes: TArray<Integer>): TArray<Variant>;
begin
  SetLength(Result, Length(AFieldIndexes));

  for var I := 0 to High(AFieldIndexes) do
  begin
    var LIdx := AFieldIndexes[I];
    if LIdx >= 0 then
    begin
      Result[I] := FSource.GetValue(ARow, LIdx);
    end
    else
    begin
      Result[I] := Null;
    end;
  end;
end;
{$ENDREGION}

var
  PivotEngineResStrings: array[0..0] of TResStringItem;

initialization
  PivotEngineResStrings[0].Res := @SPivotBlankCaption; PivotEngineResStrings[0].Name := 'SPivotBlankCaption';
  RegisterLangStrings('System.Pivot.Engine', PivotEngineResStrings);

finalization
  UnregisterLangStrings(PivotEngineResStrings);

end.
