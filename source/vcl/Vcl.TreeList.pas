/// <summary>
///   트리(첫 컬럼) + 다중 컬럼(ListView식)이 결합된 트리 리스트 컨트롤.
///   TGrid 를 가상 모드로 구동하고 내부 노드 트리를 flatten 해 행으로 공급한다.
/// </summary>
unit Vcl.TreeList;

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Math,
  System.Decimals,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.Direct2D,
  Vcl.Glyphs,      // TCheckGlyphState — 노드 CheckState 프로퍼티 타입 + 체크박스 글리프 SSOT
  Vcl.ImgList,   // Images/ImageIndex 연동 — Vcl.TreeView·Vcl.Breadcrumb 와 같은 규칙
  Vcl.UIAProvider,
  Vcl.Grid,
  Vcl.Color;
{$ENDREGION}

resourcestring
  STreeListJsonNodeEmpty = '트리 리스트 JSON 노드가 비어 있습니다.';
  STreeListJsonParseFailed = '트리 리스트 JSON 파싱 실패: %s';
  STreeListJsonParseFailedGeneric = '트리 리스트 JSON 파싱에 실패했습니다.';
  STreeListJsonRootNotArray = '트리 리스트 JSON 최상위가 배열이 아닙니다.';
  STreeListJsonFileNotFound = '트리 리스트 JSON 파일이 없습니다: %s';

type
  /// <summary>트리 리스트 직렬화 오류.</summary>
  ETreeListError = class(Exception);

  TTreeList = class;
  TTreeListNode = class;

  /// <summary>노드 확장/축소 이벤트(취소 가능 버전 포함은 별도 타입).</summary>
  TTreeListNodeEvent = procedure(Sender: TObject; ANode: TTreeListNode) of object;
  /// <summary>노드 확장/축소 직전 취소 가능 이벤트.</summary>
  TTreeListNodeAllowEvent = procedure(Sender: TObject; ANode: TTreeListNode; var AAllow: Boolean) of object;
  /// <summary>가상(대량) 셀 텍스트 제공 이벤트. 지정 시 노드 Cells 대신 이 값을 사용.</summary>
  TTreeListGetTextEvent = procedure(Sender: TObject; ANode: TTreeListNode; ACol: Integer; var AText: string) of object;

  /// <summary>
  ///   노드가 필터를 통과하는지 호스트가 직접 판정합니다.
  /// </summary>
  /// <param name="Sender">트리 리스트.</param>
  /// <param name="ANode">판정할 노드.</param>
  /// <param name="AAccept">통과시키려면 True 로 둡니다(기본값은 텍스트 필터 판정 결과).</param>
  TTreeListFilterEvent = procedure(Sender: TObject; ANode: TTreeListNode;
    var AAccept: Boolean) of object;

  /// <summary>트리 리스트의 한 노드. 자식을 소유하며 컬럼별 셀 값을 보관한다.</summary>
  TTreeListNode = class
  strict private
    FCells: TArray<string>;
    FChecked: Boolean;
    FChildren: TObjectList<TTreeListNode>;
    FData: TObject;
    FExpanded: Boolean;
    FImageColor: TColor;
    FImageIndex: Integer;
    FImageName: string;
    FLevel: Integer;
    FOwnsData: Boolean;
    FParent: TTreeListNode;
    FSelected: Boolean;
    FTag: NativeInt;
    FTree: TTreeList;
    FValues: TArray<TGridCellValue>;

    function  GetCell(AIndex: Integer): string;
    function  GetChecked: Boolean;
    function  GetCheckState: TCheckGlyphState;
    procedure SetCell(AIndex: Integer; const AValue: string);
    procedure SetChecked(const AValue: Boolean);
    procedure SetExpanded(const AValue: Boolean);
  public
    /// <summary>내부용: 트리 정리 중 — 해제될 때 부모 목록에서 빠지거나 트리에 알리지 않게 한다.</summary>
    procedure DetachFromTree;
    constructor Create(ATree: TTreeList; AParent: TTreeListNode);
    destructor Destroy; override;

    /// <summary>자식 노드를 추가하고 컬럼 값을 설정한다.</summary>
    /// <param name="AValues">컬럼 인덱스 순서의 셀 값(트리 컬럼 포함).</param>
    function  AddChild(const AValues: array of string): TTreeListNode;
    /// <summary>자기 자신의 저장된 체크 상태를 자손 전체에 다시 도장 찍는다(지연 채움 대응).</summary>
    procedure ApplyCheckToChildren;
    /// <summary>자식 노드가 하나 이상 있으면 True.</summary>
    function  HasChildren: Boolean;
    /// <summary>
    ///   주의: <b>내부용</b> — 부모를 바꾸고 자기와 <b>모든 자손</b>의 <see cref="Level"/> 을 다시 매긴다.
    /// </summary>
    /// <param name="ANewParent">새 부모. nil 이면 루트가 된다.</param>
    /// <remarks>
    ///   주의: <c>Level</c> 은 계산값이 아니라 <b>필드</b>다(생성 시 한 번 도장을 찍는다). 노드를
    ///   옮기고 이것을 부르지 않으면 <b>들여쓰기만 조용히 어긋난다</b> — 트리 구조는 맞는데
    ///   화면만 틀리므로 눈으로 봐야 겨우 알아챈다.
    ///   <para>노드를 옮길 때는 <see cref="TTreeList.MoveNode"/> 를 쓴다 — 이것은 그 부품이다.</para>
    /// </remarks>
    procedure Reparent(ANewParent: TTreeListNode);

    /// <summary>
    ///   체크박스 상태. <see cref="TTreeList.ShowCheckBoxes"/> 가 True 일 때 표시된다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>쓰면 자손 전체에 전파되고, 읽으면 자손을 집계한다.</b> 자식이 있는 노드에서는
    ///   "자식이 전부 체크됐는가"가 답이므로, 자식 하나를 해제하면 부모도 False 가 되고
    ///   <see cref="CheckState"/> 는 <c>cgsIndeterminate</c> 가 된다.
    /// </remarks>
    property Checked: Boolean read GetChecked write SetChecked;
    /// <summary>체크박스에 그릴 세 가지 상태 — 자손을 집계한 파생값(읽기 전용).</summary>
    property CheckState: TCheckGlyphState read GetCheckState;

    /// <summary>컬럼별 셀 값. 범위를 벗어난 읽기는 빈 문자열, 쓰기는 배열을 확장한다.</summary>
    property Cells[AIndex: Integer]: string read GetCell write SetCell;
    /// <summary>
    ///   컬럼별 필드의 값 — <c>TDBTreeList</c> 가 레코드를 읽을 때 채운다. 정렬과 합계가 <see cref="Cells"/> 의 글 대신 쓴다.
    /// </summary>
    /// <remarks><see cref="Cells"/> 에 쓰면 그 칸의 값은 버린다.</remarks>
    property Values: TArray<TGridCellValue> read FValues write FValues;
    /// <summary>자식 노드 목록(소유).</summary>
    property Children: TObjectList<TTreeListNode> read FChildren;
    /// <summary>사용자 연결 객체.</summary>
    property Data: TObject read FData write FData;
    /// <summary>펼침 여부. 변경 시 가시 목록이 재구성된다.</summary>
    property Expanded: Boolean read FExpanded write SetExpanded;
    /// <summary>
    ///   <see cref="TTreeList.Images"/> 의 아이콘 인덱스(-1=미지정).
    ///   지정하면 <see cref="ImageName"/> 보다 <b>우선</b>한다 — 공용 규칙
    ///   <c>ItemIcon(Images, ImageIndex, IconName)</c> 과 동일.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write FImageIndex;
    /// <summary>SVG 아이콘명(선택). Images/ImageIndex 가 없을 때의 폴백.</summary>
    property ImageName: string read FImageName write FImageName;
    /// <summary>아이콘 색. <c>clNone</c>(기본)이면 그 줄의 <b>글자색</b>을 따른다.</summary>
    /// <remarks>
    ///   주의: <b>글자색을 따르는 것이 기본인 이유</b>는 선택·비활성 상태에서 글자만 색이 바뀌고
    ///   그림은 그대로 남으면 한 줄이 두 가지로 보이기 때문이다.
    ///   주의: 그래도 <b>보조 표식</b>(잎을 가리키는 점 같은 것)은 글자만큼 진하면 눈이 그림을
    ///   먼저 좇는다 — 그럴 때만 흐린 색을 따로 준다.
    /// </remarks>
    property ImageColor: TColor read FImageColor write FImageColor default clNone;
    /// <summary>루트=0 기준 계층 깊이.</summary>
    property Level: Integer read FLevel;
    /// <summary>True 면 노드 해제 시 Data 도 함께 Free.</summary>
    property OwnsData: Boolean read FOwnsData write FOwnsData;
    /// <summary>부모 노드(루트면 nil).</summary>
    property Parent: TTreeListNode read FParent;
    /// <summary>
    ///   다중 선택(<see cref="TTreeList.MultiSelect"/>)에서 이 노드가 선택돼 있는지.
    /// </summary>
    /// <remarks>
    ///   주의: 화면의 진실원본은 그리드의 <b>행</b> 선택 집합이다. 이 값은 펼침·접힘·필터로 행이
    ///   다시 매겨질 때 선택이 <b>노드를 따라가도록</b> 트리가 스스로 옮겨 적는 보관처다 —
    ///   여기에 직접 써도 다음 재구축 때 화면 쪽 값으로 덮인다. 코드로 선택을 바꾸려면
    ///   <see cref="TTreeList.SelectNode"/> 나 <see cref="TCustomGrid.SetRowSelected"/> 를 쓴다.
    /// </remarks>
    property Selected: Boolean read FSelected write FSelected;
    /// <summary>사용자 정수 태그.</summary>
    property Tag: NativeInt read FTag write FTag;
  end;

  /// <summary>루트 노드 컬렉션. 배치 갱신 중에는 재flatten 을 지연한다.</summary>
  TTreeListNodes = class
  strict private
    FRoots: TObjectList<TTreeListNode>;
    FTree: TTreeList;

    function  GetCount: Integer;
    function  GetItem(AIndex: Integer): TTreeListNode;
    procedure DetachRoots;
  public
    constructor Create(ATree: TTreeList);
    destructor Destroy; override;

    /// <summary>루트 노드를 추가하고 컬럼 값을 설정한다.</summary>
    function  Add(const AValues: array of string): TTreeListNode;
    /// <summary>모든 노드를 제거한다.</summary>
    procedure Clear;

    /// <summary>자식 노드 수.</summary>
    property Count: Integer read GetCount;
    /// <summary>인덱스로 자식 노드에 접근합니다.</summary>
    property Items[AIndex: Integer]: TTreeListNode read GetItem; default;
    /// <summary>루트 노드 목록. 코드로 트리를 채울 때 씁니다.</summary>
    property Roots: TObjectList<TTreeListNode> read FRoots;
  end;

  TTreeListNodeDefs = class;

  /// <summary>
  ///   디자인 중 짜는 트리 리스트 노드 하나 — 폼 디자이너의 항목 트리 편집기로 단계별로 편집한다.
  /// </summary>
  /// <remarks>
  ///   주의: 이것은 <b>정의</b>다. 화면의 노드(<see cref="TTreeListNode"/>)는 정의가 바뀔 때마다
  ///   새로 만든 사본이라, 노드를 코드로 고쳐도 정의에는 남지 않는다.
  /// </remarks>
  TTreeListNodeDef = class(TCollectionItem)
  private
    FCells: TStringList;
    FChecked: Boolean;
    FChildren: TTreeListNodeDefs;
    FExpanded: Boolean;
    FImageIndex: Integer;
    FImageName: string;
    FTag: Integer;
    FText: string;
    procedure CellsChanged(ASender: TObject);
    function  IsCellsStored: Boolean;
    function  IsChildrenStored: Boolean;
    procedure SetCells(AValue: TStrings);
    function  GetCells: TStrings;
    procedure SetChecked(AValue: Boolean);
    procedure SetChildren(AValue: TTreeListNodeDefs);
    procedure SetExpanded(AValue: Boolean);
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageName(const AValue: string);
    procedure SetTag(AValue: Integer);
    procedure SetText(const AValue: string);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    /// <summary>같은 형의 정의면 자식까지 깊게 복사한다.</summary>
    /// <param name="ASource">원본.</param>
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>트리 컬럼(0번)의 글자.</summary>
    property Text: string read FText write SetText;
    /// <summary>1번 컬럼부터의 셀 값 — 한 줄에 한 컬럼.</summary>
    property Cells: TStrings read GetCells write SetCells stored IsCellsStored;
    /// <summary>체크 상태.</summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary>처음에 펼쳐 둘지.</summary>
    property Expanded: Boolean read FExpanded write SetExpanded default False;
    /// <summary>트리 리스트 <c>Images</c> 의 아이콘 인덱스(-1 = 쓰지 않음).</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>SVG 아이콘 이름. <see cref="ImageIndex"/> 가 있으면 그쪽이 우선한다.</summary>
    property ImageName: string read FImageName write SetImageName;
    /// <summary>사용자 태그.</summary>
    property Tag: Integer read FTag write SetTag default 0;
    /// <summary>자식 노드 정의.</summary>
    property Children: TTreeListNodeDefs read FChildren write SetChildren stored IsChildrenStored;
  end;

  /// <summary>노드 정의 목록. 바뀌면 그것을 품은 트리 리스트가 노드를 다시 만든다.</summary>
  TTreeListNodeDefs = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TTreeListNodeDef;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>빈 정의를 끝에 더한다.</summary>
    /// <returns>더한 정의.</returns>
    function  Add: TTreeListNodeDef; overload;
    /// <summary>글자를 준 정의를 끝에 더한다.</summary>
    /// <param name="AText">트리 컬럼 글자.</param>
    /// <returns>더한 정의.</returns>
    function  Add(const AText: string): TTreeListNodeDef; overload;
    /// <summary>이 목록을 (거슬러 올라가) 품은 트리 리스트. 없으면 nil.</summary>
    /// <returns>트리 리스트.</returns>
    function  Tree: TTreeList;
    /// <summary>인덱스의 정의.</summary>
    property Items[AIndex: Integer]: TTreeListNodeDef read GetItem; default;
  end;

  /// <summary>트리 리스트 컨트롤(TGrid 확장, 트리 첫 컬럼 + 다중 컬럼).</summary>
  [ComponentPlatforms(pfidWindows)]
  TTreeList = class(TGrid, IViewTarget)
  strict private
    FAnimateCollapse: Boolean;   // 노드 펼침/접힘 시 reveal 애니메이션 사용 여부(기본 True)
    FAnimBlockRow: Integer;      // 애니 대상 자식 블록의 시작 행(FVisible 인덱스 = 그리드 ARow)
    FAnimBlockRowCount: Integer; // 애니 대상 자식 블록의 행 수(자식+손자)
    FAnimExpanding: Boolean;     // True=펼침(progress 0→1), False=접힘(progress 1→0)
    FAnimNode: TTreeListNode;  // 현재 애니메이션 중인 노드(비소유 참조). nil=애니 없음
    FAnimProgress: Single;       // 자식 블록 reveal 진행률(0=완전 접힘, 1=완전 펼침)
    FAllowDragReorder: Boolean;  // 드래그로 노드 순서를 바꿀 수 있는지(기본 False)
    FPressedOffNode: Boolean;  // 화살표·체크박스를 눌렀다
    FDragNode: TTreeListNode;  // 드래그 중인 노드(비소유 참조). nil=드래그 아님
    FDragStartY: Integer;        // 드래그 시작 판정용 기준 Y
    FDropTargetRow: Integer;     // 놓을 자리 행(-1=없음). 그 행 <b>앞</b>에 놓는다
    FIsDragging: Boolean;        // 임계값을 넘겨 실제 드래그로 판정됐는지
    FImagesLink: TImageListLink;
    FIndentWidth: Integer;    // 레벨당 들여쓰기(물리 px, ChangeScale 로 재계산)
    FMultiSelect: Boolean;
    FNodeDefs: TTreeListNodeDefs;
    FNodes: TTreeListNodes;
    FFilterText: string;
    FSelectionSpansRow: Boolean;
    FShowCheckBoxes: Boolean;
    FShowTreeLines: Boolean;
    FTreeColumn: Integer;
    FUpdateCount: Integer;
    FUserGetRowHeight: TGetRowHeightEvent;   // 소비자가 할당한 OnGetRowHeight(재선언 프로퍼티 경유) — HandleGetRowHeight 가 애니 트윈 전에 체이닝 호출
    FVisible: TList<TTreeListNode>;

    FOnCheckClick: TTreeListNodeEvent;
    FOnCollapsed: TTreeListNodeEvent;
    FOnNodeMoved: TTreeListNodeEvent;
    FOnCollapsing: TTreeListNodeAllowEvent;
    FOnExpanded: TTreeListNodeEvent;
    FOnExpanding: TTreeListNodeAllowEvent;
    FOnFilterNode: TTreeListFilterEvent;
    FOnGetCellText: TTreeListGetTextEvent;
    FOnNodeSelected: TTreeListNodeEvent;
    /// <summary>reveal 애니메이션을 실제로 재생할 수 있는 상태인지 — <see cref="AnimateCollapse"/>=True
    ///   이고 핸들이 할당됐고 DFM 스트리밍(csLoading) 중이 아니어야 한다. False 면 즉시(현행) 전환한다.</summary>
    function  CanAnimateCollapse: Boolean;
    /// <summary>토글 대상 노드(<see cref="FVisible"/>[AIndex])의 자식 블록(자식+손자)의 시작 행과 행
    ///   수를 계산한다. 가시 목록이 이미 자식을 포함한(확장) 상태일 때 호출해야 한다.</summary>
    procedure ComputeAnimBlock(AIndex: Integer; out ABlockRow, ABlockRowCount: Integer);
    /// <summary>진행 중인 reveal 애니메이션이 있으면 즉시 최종 상태로 확정한다 — 접힘 애니라면
    ///   <see cref="TTreeListNode.Expanded"/>:=False 까지 반영하고 OnCollapsed 를 발생시킨다.
    ///   <see cref="StartCollapseAnim"/> 의 OnDone(애니 자연 완료)과 <see cref="KeyDown"/> 진입부(키
    ///   입력으로 인한 조기 확정) 양쪽에서 공유한다. 애니가 없으면 아무 동작도 하지 않는다.</summary>
    procedure FinalizeCollapseAnim;
    function  GetImages: TImageList;
    function  GetTreeTextColor: TColor;
    procedure SetImages(AValue: TImageList);
    procedure HandleDrawCell(Sender: TObject; AD2D: TD2DCanvas; ACol, ARow: Integer; ARect: TRect; var AHandled: Boolean);
    procedure HandleGetCellText(Sender: TObject; ACol, ARow: Integer; var AText: string);
    /// <summary>reveal 애니 진행 중인 행 범위(<see cref="FAnimBlockRow"/>/<see cref="FAnimBlockRowCount"/>)의
    ///   행 높이를 현재 <see cref="FAnimProgress"/> 로 트윈해 반환한다 — TGrid 가 이미 지원하는
    ///   가변 행높이(OnGetRowHeight) 를 이용해 Paint/스크롤/히트테스트를 그대로 재사용한다.</summary>
    procedure HandleGetRowHeight(Sender: TObject; ARow: Integer; var AHeight: Integer);
    procedure HandleSetCellText(Sender: TObject; ACol, ARow: Integer; const AText: string);
    procedure SetMultiSelect(const AValue: Boolean);
    procedure SetNodeExpandedDeep(ANode: TTreeListNode; AValue: Boolean);
    procedure SetSelectionSpansRow(const AValue: Boolean);
    procedure SetFilterText(const AValue: string);
    procedure SetShowCheckBoxes(const AValue: Boolean);
    procedure SetShowTreeLines(const AValue: Boolean);
    /// <summary>한 노드(와 그 자손)가 현재 필터를 통과하는지.</summary>
    function  NodePassesFilter(ANode: TTreeListNode): Boolean;
    /// <summary>형제 목록 하나를 지정 컬럼으로 정렬하고 자손까지 재귀한다.</summary>
    procedure SortChildren(AList: TObjectList<TTreeListNode>; ACol: Integer;
      AOrder: TSortOrder);
    procedure SetTreeColumn(const AValue: Integer);
    /// <summary>재선언된 <see cref="OnGetRowHeight"/> 의 setter — <see cref="FUserGetRowHeight"/> 에
    ///   그대로 저장한다(베이스 이벤트는 계속 <see cref="HandleGetRowHeight"/> 가 소유).</summary>
    procedure SetUserGetRowHeight(const AValue: TGetRowHeightEvent);
    /// <summary><see cref="ExpandNode"/>/<see cref="CollapseNode"/> 가 준비한 자식 블록을 대상으로
    ///   reveal 애니메이션을 시작한다. 블록 행 수가 0이면 애니메이션 없이 즉시 확정한다. 진행 중이던
    ///   애니가 있으면 먼저 안전하게 정지(콜백 없음)한 뒤 새로 시작한다.</summary>
    /// <param name="ANode">애니메이션 대상 노드.</param>
    /// <param name="AIndex"><see cref="FVisible"/> 상의 <paramref name="ANode"/> 행 인덱스(호출 직전
    ///   재조회한 최신 값이어야 한다 — OnExpanding/OnCollapsing 콜백이 트리를 바꿀 수 있어서다).</param>
    /// <param name="AExpanding">True=펼침(progress 0→1), False=접힘(progress 1→0).</param>
    procedure StartCollapseAnim(ANode: TTreeListNode; AIndex: Integer; AExpanding: Boolean);
    /// <summary>진행 중인 reveal 애니가 있으면 콜백 없이 안전하게 정지한다. 외부 트리거(FullExpand/
    ///   FullCollapse/노드 추가삭제 등)로 <see cref="FAnimNode"/> 가 가리키던 노드/배치가 무효화될 수
    ///   있는 지점(<see cref="RebuildVisible"/>)마다 호출해 애니 중 dangling 참조·어긋난 행 인덱스를
    ///   방지한다.</summary>
    procedure StopAnimIfActive;
    function  IsNodeDefsStored: Boolean;
    procedure SetNodeDefs(AValue: TTreeListNodeDefs);
    /// <summary>정의 하나(와 자손)로 노드를 만든다.</summary>
    procedure BuildFromDef(ADef: TTreeListNodeDef; AParent: TTreeListNode);
  protected
    procedure Loaded; override;
    procedure CancelPointerTracking; override;
    procedure CustomSort(var AHandled: Boolean); override;
    /// <summary><see cref="SelectionSpansRow"/> 가 False 면 행 전체 강조를 끈다.</summary>
    function  SelectionCoversWholeRow: Boolean; override;
    /// <summary><see cref="SelectionSpansRow"/> 가 False 면 <see cref="TreeColumn"/> 만 강조한다.</summary>
    function  SelectionCoversColumn(ACol: Integer): Boolean; override;
    /// <summary>화면 행 인덱스에 대응하는 가시 노드(범위 밖이면 nil).</summary>
    function  VisibleNode(ARow: Integer): TTreeListNode;
    /// <summary>가시 목록을 재구성하고 상속 RowCount 를 갱신한다.</summary>
    procedure RebuildVisible; virtual;
    /// <summary>가시 목록 재구성용 DFS 헬퍼(펼쳐진 노드만 내려간다).</summary>
    procedure FlattenNode(ANode: TTreeListNode);
    /// <summary>편집 결과를 노드 셀에 기록(DB 파생 클래스가 오버라이드).</summary>
    procedure WriteCell(ANode: TTreeListNode; ACol: Integer; const AText: string); virtual;
    /// <summary>셀 텍스트 조회(DB 파생 클래스가 오버라이드).</summary>
    function  ReadCell(ANode: TTreeListNode; ACol: Integer): string; virtual;
    /// <summary>노드의 칸이 보이는 필드의 값. 수나 날짜의 필드가 아니면 False 이고 칸의 글이 값이다.</summary>
    function  ReadNodeValue(ANode: TTreeListNode; ACol: Integer; out AValue: TGridCellValue): Boolean; virtual;
    function  ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean; override;
    /// <summary>화살표 히트박스 사각형(트리 컬럼, 해당 행의 레벨 기준 — Task 3 히트테스트용).</summary>
    function  ArrowRect(ARow: Integer): TRect;
    /// <summary>
    ///   체크박스 히트박스 사각형(트리 컬럼, 화살표 바로 오른쪽). <see cref="ShowCheckBoxes"/> 가
    ///   False 면 빈 사각형.
    /// </summary>
    /// <remarks>주의: 렌더(<see cref="DrawTreeCell"/>)와 히트테스트(<see cref="MouseDown"/>)가 <b>같은</b>
    ///   식을 쓰도록 한 곳에 둔다 — 따로 적으면 클릭 자리와 그려진 자리가 조용히 어긋난다.</remarks>
    /// <param name="ARow">표시 행 인덱스.</param>
    function  CheckBoxRect(ARow: Integer): TRect;
    /// <summary>체크박스가 트리 컬럼에서 차지하는 가로 폭(0 = 체크박스 없음).</summary>
    function  CheckBoxSpace: Integer;
    /// <summary>트리 컬럼은 들여쓰기·화살표·체크박스·아이콘을 뺀 나머지가 글자 자리다.</summary>
    /// <param name="ACol">컬럼.</param>
    /// <param name="ARow">화면 행.</param>
    /// <returns>글자가 실제로 쓸 수 있는 가로 폭(px).</returns>
    /// <remarks>
    ///   주의: <b>그리는 쪽(<c>PaintTreeCell</c>)과 같은 항을 뺀다.</b> 두 계산이 갈라지면
    ///   잘림 판정이 어긋나 툴팁이 엉뚱하게 뜬다 — 눈으로는 알아채기 어려운 종류의 어긋남이다.
    ///   주의: <b>깊이에 따라 값이 달라진다</b>(들여쓰기가 폭을 먹는다). 그래서 컬럼이 아니라
    ///   <b>행마다</b> 물어야 한다.
    /// </remarks>
    function  CellTextAvailWidth(ACol, ARow: Integer): Integer; override;
    /// <summary>트리 컬럼은 들여쓰기·화살표·체크박스·아이콘 다음이 글자 자리다.</summary>
    /// <param name="ACol">컬럼.</param>
    /// <param name="ARow">화면 행.</param>
    /// <returns>글자가 시작하는 가로 좌표(컨트롤 기준).</returns>
    /// <remarks>주의: <see cref="CellTextAvailWidth"/> 와 <b>같은 항</b>을 더한다 — 둘이 갈라지면
    ///   툴팁이 글자와 어긋난 자리에 뜬다.</remarks>
    function  CellTextLeft(ACol, ARow: Integer): Integer; override;
    /// <summary>사용자가 체크박스를 눌렀을 때 발생 — <see cref="OnCheckClick"/> 를 낸다.</summary>
    procedure DoCheckClick(ANode: TTreeListNode); virtual;
    /// <summary>사용자 조작으로 한 노드의 체크를 뒤집는다(자손 전파 + 이벤트 + 다시 그리기).</summary>
    procedure ToggleNodeCheck(ANode: TTreeListNode); virtual;
    /// <summary>DPI 변경 시 들여쓰기 폭을 재계산한다.</summary>
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>트리 컬럼 셀을 들여쓰기+화살표+아이콘+텍스트로 그린다(HandleDrawCell 에서 호출).</summary>
    procedure DrawTreeCell(AD2D: TD2DCanvas; ARow: Integer; const ARect: TRect);
    /// <summary>노드를 접는다. 취소 가능한 OnCollapsing 을 먼저 발생시킨다.</summary>
    procedure CollapseNode(ANode: TTreeListNode);
    /// <summary>노드를 펼친다. 취소 가능한 OnExpanding 을 먼저 발생시킨다.</summary>
    procedure ExpandNode(ANode: TTreeListNode);
    /// <summary>노드를 현재 상태의 반대로 토글한다.</summary>
    procedure ToggleNode(ANode: TTreeListNode);
    /// <summary>노드 선택 통지 — OnNodeSelected 를 발생시킨다.</summary>
    procedure DoNodeSelected(ANode: TTreeListNode); virtual;
    /// <summary>더블클릭 시 부모 노드는 토글하고, 리프 노드는 상속 동작(셀 편집 등)을 그대로 수행한다.</summary>
    procedure DblClick; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { 키 처리 본문 — KeyDown 이 앞뒤 선택을 견주어 알린다. }
    procedure KeyDownCore(var Key: Word; Shift: TShiftState);
    /// <summary>드래그로 노드가 실제로 옮겨진 뒤 발생 — <see cref="OnNodeMoved"/> 를 낸다.</summary>
    procedure DoNodeMoved(ANode: TTreeListNode); virtual;

    // IAccessibleControl(TGrid) 확장 — UIA 트리 계층 노출. 그리드 셀 스냅샷을 재사용하되 트리 컬럼 셀에
    // 계층 메타(Level/Expandable/Expanded)와 ExpandCollapse 패턴을 보강하고, 확장 동작을 노드 단위로 위임한다.
    /// <summary>트리 리스트의 UIA 역할(트리로 노출).</summary>
    function  UIARole: TUIARole; override;
    /// <summary>그리드 셀 스냅샷에 트리 컬럼의 계층 메타·ExpandCollapse 패턴을 보강한 요소 목록.</summary>
    function  UIAElements: TUIAElements; override;
    /// <summary>지정 셀(Id)이 속한 가시 노드를 확장/축소한다.</summary>
    /// <param name="AId">대상 셀 Id(그리드 인코딩: 가시행*컬럼수 + 컬럼).</param>
    /// <param name="AExpand">True=확장, False=축소.</param>
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   <b>형제끼리</b> 정렬한다 — 그리드의 행 재배치(FSortMap)는 트리에서 쓸 수 없다.
    /// </summary>
    /// <remarks>
    ///   주의: 기반(<c>TGrid</c>)이 public 이라 여기서도 public 이다. protected 로 낮춰도
    ///   <b>실제로 숨겨지지 않는다</b> — <c>TGrid</c> 로 캐스팅하면 그대로 호출되므로
    ///   잘못된 안전감만 준다(H2269).
    /// </remarks>
    procedure SortByColumn(AColIndex: Integer; AOrder: TSortOrder); override;

    /// <summary>배치 갱신 시작 — EndUpdate 까지 재flatten 을 보류한다.</summary>
    procedure BeginUpdate;
    /// <summary>배치 갱신 종료 후 가시 목록을 한 번만 재구성한다.</summary>
    procedure EndUpdate;
    /// <summary>모든 노드를 재귀적으로 펼친다.</summary>
    procedure FullExpand;
    /// <summary>모든 노드를 펼칩니다. <see cref="FullExpand"/> 의 다른 이름입니다.</summary>
    /// <remarks>
    ///   주의: 형제 <c>TTreeView</c> 가 <c>ExpandAll</c> 이라는 이름을 쓴다. 같은 일을
    ///   형제마다 다른 이름으로 부르면 하나를 배워도 다른 것에 못 쓴다 — 양쪽 이름을 다 받는다.
    /// </remarks>
    procedure ExpandAll;
    /// <summary>보기 명령을 할 수 있는가(IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>보기 명령을 수행한다(IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>모든 노드를 접습니다. <see cref="FullCollapse"/> 의 다른 이름입니다.</summary>
    procedure CollapseAll;
    /// <summary>모든 노드를 접는다.</summary>
    procedure FullCollapse;
    /// <summary>내부용: 노드 변경 통지(배치 중이면 무시).</summary>
    procedure NodesChanged;

    /// <summary>트리 전체의 체크를 켜거나 끕니다.</summary>
    /// <param name="AValue">True=모두 체크, False=모두 해제.</param>
    /// <remarks><see cref="OnCheckClick"/> 는 발생하지 않습니다(사용자 조작이 아니므로).</remarks>
    procedure CheckAll(AValue: Boolean);
    /// <summary>
    ///   체크된 노드를 트리 순서대로 돌려줍니다.
    /// </summary>
    /// <returns>체크된 노드 배열. 하나도 없으면 빈 배열.</returns>
    /// <remarks>
    ///   주의: 부분 체크인 부모는 들어가지 않습니다. 접혀서 화면에 없는 노드는 포함합니다
    ///   (체크는 표시 여부와 무관).
    /// </remarks>
    function  CheckedNodes: TArray<TTreeListNode>;
    /// <summary>
    ///   노드를 다른 위치로 옮깁니다. 드래그 재배치가 내부적으로 쓰는 것과 같은 경로입니다.
    /// </summary>
    /// <param name="ANode">옮길 노드.</param>
    /// <param name="ANewParent">새 부모. nil 이면 루트로 옮깁니다.</param>
    /// <param name="AIndex">새 부모 안에서의 위치. -1 이면 맨 뒤.</param>
    /// <returns>옮겼으면 True. 자기 자신이나 자기 후손으로 옮기려 하면 False.</returns>
    /// <remarks>
    ///   주의: <b>자기 후손으로는 옮길 수 없습니다.</b> 허용하면 트리에서 떨어져 나온 고리가 생겨
    ///   순회가 무한 루프에 빠지고, 소유 리스트가 노드를 두 번 해제합니다.
    ///   <para>주의: <see cref="TTreeListNode.Level"/> 은 필드라 옮긴 뒤 다시 매겨야 합니다 —
    ///   이 메서드가 자손까지 함께 처리합니다(<see cref="TTreeListNode.Reparent"/>).</para>
    /// </remarks>
    function  MoveNode(ANode, ANewParent: TTreeListNode; AIndex: Integer = -1): Boolean;
    /// <summary>노드를 더하고 지우고 옮기는 것이 이 컨트롤의 일이면 True. 노드가 레코드면 False.</summary>
    function  OwnsStructure: Boolean; virtual;
    /// <summary>그리드의 명령 앞에 펼치기·접기와 노드 명령을 더한다.</summary>
    procedure ListCommands(AList: TControlCommands); override;
    /// <summary>현재 선택된 노드(없으면 nil).</summary>
    function  Selected: TTreeListNode;
    /// <summary>
    ///   선택된 노드를 표시 순서대로 돌려줍니다.
    /// </summary>
    /// <returns><see cref="MultiSelect"/> 가 True 면 선택 집합 전체, False 면 현재 노드 하나
    ///   (없으면 빈 배열).</returns>
    /// <remarks>주의: 접혀서 화면에 없는 노드는 선택될 수 없으므로 결과는 늘 가시 노드뿐입니다.</remarks>
    function  SelectedNodes: TArray<TTreeListNode>;
    /// <summary>
    ///   지정 노드를 선택하고 화면에 보이도록 합니다. 다중 선택이면 그 하나만 남깁니다.
    /// </summary>
    /// <param name="ANode">선택할 노드. nil 이거나 현재 접혀 있어 화면 목록에 없으면 아무 동작도
    ///   하지 않습니다.</param>
    /// <remarks><see cref="OnNodeSelected"/> 는 발생하지 않습니다(외부 상태 동기화용 — 재귀 방지).</remarks>
    procedure SelectNode(ANode: TTreeListNode);

    /// <summary>
    ///   트리 구조를 JSON 문자열로 직렬화한다.
    ///   각 노드는 <c>cells</c>(컬럼 값 배열)·<c>imageName</c>·<c>imageIndex</c>·
    ///   <c>expanded</c>·<c>tag</c>·<c>children</c> 을 가진다.
    /// </summary>
    /// <returns>루트 노드 배열을 담은 JSON 문자열.</returns>
    /// <remarks>
    ///   주의: <c>TTreeList</c> 는 <c>TGrid</c> 파생이라 <c>TTreeView</c> 의 직렬화를
    ///   <b>물려받지 않는다</b>. 형식도 다르다 — 트리뷰는 text/subText 한 쌍이지만
    ///   여기는 컬럼이 여러 개라 <c>cells</c> 배열이다.
    ///   주의: <c>Data</c>(TObject)는 직렬화하지 않는다. 식별자는 <c>Tag</c> 를 쓴다.
    /// </remarks>
    function  SaveToJson: string;

    /// <summary>JSON 문자열에서 트리를 복원한다. <b>기존 노드는 모두 제거된다.</b></summary>
    /// <param name="AJson">SaveToJson 이 만든 형식의 JSON.</param>
    /// <exception cref="ETreeListError">JSON 이 배열이 아니거나 파싱에 실패한 경우.</exception>
    procedure LoadFromJson(const AJson: string);

    /// <summary>트리 구조를 JSON 파일로 저장한다(UTF-8).</summary>
    /// <param name="AFileName">저장할 파일 경로.</param>
    procedure SaveToFile(const AFileName: string);

    /// <summary>JSON 파일에서 트리를 복원한다(UTF-8).</summary>
    /// <param name="AFileName">읽을 파일 경로.</param>
    /// <exception cref="ETreeListError">파일이 없거나 JSON 이 올바르지 않은 경우.</exception>
    procedure LoadFromFile(const AFileName: string);

    /// <summary>루트 노드 컬렉션.</summary>
    property Nodes: TTreeListNodes read FNodes;
    /// <summary>노드를 <see cref="NodeDefs"/> 로 다시 만든다. 코드로 더한 노드는 사라진다.</summary>
    procedure RebuildFromNodeDefs;
  published
    /// <summary>
    ///   디자인 중 짜는 노드(글자·셀·아이콘·체크·펼침·자식) — 고치면 노드를 이것으로 다시 만든다.
    ///   코드로 짜려면 비워 두고 <see cref="Nodes"/>.
    /// </summary>
    /// <remarks>
    ///   주의: 코드로 더한 노드는 여기에 나타나지 않는다 — 정의를 고치는 순간 그 노드들은 사라진다.
    ///   비어 있으면 아무것도 하지 않으므로, 코드로만 채우는 트리에는 영향이 없다.
    /// </remarks>
    property NodeDefs: TTreeListNodeDefs read FNodeDefs write SetNodeDefs stored IsNodeDefsStored;
    /// <summary>트리는 행을 노드에서 읽으므로 기본이 가상 모드다.</summary>
    property DataMode default gdmVirtual;
    /// <summary>트리의 기본 스위치 — 헤더 정렬은 켜고 행 필터·인디케이터 칸은 끈다(생성자 참조).</summary>
    property Options default [goSorting, goColResize, goAlternateRows, goGridLines, goRowPointer];
    /// <summary>노드 펼침·접힘 전환에 자식 블록 높이 reveal 애니메이션을 사용할지 여부. 기본 True.
    ///   False 면 즉시(가시 목록 재구성만으로) 전환한다.</summary>
    property AnimateCollapse: Boolean read FAnimateCollapse write FAnimateCollapse default True;
    /// <summary>
    ///   Ctrl+클릭·Shift+클릭·Shift+방향키로 <b>여러 노드</b>를 고를 수 있게 한다. 기본 False.
    /// </summary>
    /// <remarks>
    ///   켜면 조상(<c>TGrid</c>)의 행 다중 선택을 그대로 쓴다 — <c>SelectionMode</c> 를
    ///   <c>smRow</c> 로, <c>Options</c> 에 <c>goMultiSelect</c> 를 함께 세운다. 끄면 그 둘을
    ///   되돌린다.
    ///   <para>주의: 선택은 <b>노드를 따라간다</b> — 펼침·접힘·필터로 행 번호가 다시 매겨져도
    ///   고른 노드가 그대로 선택돼 있다(재구성 때 트리가 노드 기준으로 옮겨 적는다).</para>
    ///   <para>주의: 체크박스와는 무관하다 — <see cref="ShowCheckBoxes"/> 는 따로 켠다.</para>
    /// </remarks>
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    /// <summary>
    ///   트리 컬럼의 각 노드 앞에 체크박스를 그린다(들여쓰기 → 펼침 토글 → <b>체크박스</b> →
    ///   아이콘 → 텍스트). 기본 False.
    /// </summary>
    /// <remarks>
    ///   체크는 선택과 <b>완전히 독립</b>이다 — 체크박스 자리를 누르면 체크만 뒤집히고 현재
    ///   행은 그대로다. 상태는 <see cref="TTreeListNode.Checked"/> 에 있고 부모↔자식이 연동된다.
    ///   <para>주의: 조상 그리드의 <c>ekCheckBox</c> <b>컬럼</b>과는 다른 것이다. 이쪽은 계층 안에
    ///   놓이고, 그쪽은 독립된 열이다.</para>
    /// </remarks>
    property ShowCheckBoxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes default False;
    /// <summary>
    ///   드래그로 노드 순서를 바꿀 수 있게 합니다(기본 False).
    /// </summary>
    /// <remarks>
    ///   놓는 자리의 <b>형제로</b> 재배치합니다 — 부모를 바꾸려면 <see cref="MoveNode"/> 를
    ///   직접 부르십시오. <see cref="TTreeView.AllowDragReorder"/> 와 이름·동작이 같습니다.
    ///   <para>주의: 기본값이 False 라 기존 앱의 동작은 달라지지 않습니다.</para>
    /// </remarks>
    property AllowDragReorder: Boolean read FAllowDragReorder write FAllowDragReorder default False;
    /// <summary>트리 연결선(레벨별 세로 안내선) 표시 여부. 기본 False.</summary>
    property ShowTreeLines: Boolean read FShowTreeLines write SetShowTreeLines default False;
    /// <summary>
    ///   행 선택 강조를 <b>행 전체</b>에 칠할지 여부. 기본 <c>False</c> — 강조가
    ///   <see cref="TreeColumn"/>(항목 이름 열)에만 적용된다.
    ///   윈도우 트리뷰의 기본 동작과 같다. 그리드처럼 행 전체를 강조하려면 True 로 둔다.
    /// </summary>
    property SelectionSpansRow: Boolean read FSelectionSpansRow write SetSelectionSpansRow default False;
    /// <summary>
    ///   노드 아이콘을 공급할 이미지 리스트. 지정하면 노드의
    ///   <see cref="TTreeListNode.ImageIndex"/> 로 아이콘을 찾고, 없거나 -1 이면
    ///   <see cref="TTreeListNode.ImageName"/>(전역 SVG 레지스트리)로 폴백한다.
    ///   판정은 공용 <c>ItemIcon</c> 규칙이라 Vcl.TreeView·Vcl.Breadcrumb 와 동작이 같다.
    /// </summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   노드를 걸러 내는 <b>텍스트 필터</b>. 비우면 전체를 표시합니다.
    /// </summary>
    /// <remarks>
    ///   어느 컬럼이든 이 문자열을 포함하면 통과하고, <b>통과한 노드의 조상은 함께 표시</b>된다
    ///   (조상이 사라지면 자식이 트리에서 떨어져 나온다). 조상은 자동으로 펼쳐진다.
    ///   주의: 그리드의 행 필터(<c>goFiltering</c>)는 트리에서 쓸 수 없다 — 가시 행 인덱스가 곧
    ///   평탄화 인덱스라 행을 솎으면 그리기·마우스가 다른 노드를 가리킨다. 그래서 필터는
    ///   <b>평탄화 단계</b>에서 한다.
    /// </remarks>
    property FilterText: string read FFilterText write SetFilterText;
    /// <summary>들여쓰기와 펼침 토글을 그릴 컬럼(기본 0). 나머지 컬럼은 보통 셀로 그립니다.</summary>
    property TreeColumn: Integer read FTreeColumn write SetTreeColumn default 0;

    /// <summary>
    ///   노드별 필터 판정을 직접 합니다. 지정하면 <see cref="FilterText"/> 대신 이 결과를 씁니다.
    /// </summary>
    property OnFilterNode: TTreeListFilterEvent read FOnFilterNode write FOnFilterNode;
    /// <summary>사용자가 체크박스를 눌러 상태가 바뀌었을 때 발생합니다(대상 노드가 인자).
    ///   코드로 <c>Checked</c> 를 바꾼 경우에는 발생하지 않습니다.</summary>
    property OnCheckClick: TTreeListNodeEvent read FOnCheckClick write FOnCheckClick;
    /// <summary>드래그로 노드가 실제로 옮겨진 뒤 발생합니다.</summary>
    property OnNodeMoved: TTreeListNodeEvent read FOnNodeMoved write FOnNodeMoved;
    /// <summary>노드를 접은 <b>뒤</b>에 발생합니다.</summary>
    property OnCollapsed: TTreeListNodeEvent read FOnCollapsed write FOnCollapsed;
    /// <summary>노드가 접히기 직전 발생하는 취소 가능 이벤트. AAllow 를 False 로 설정하면 접기가 취소된다.</summary>
    property OnCollapsing: TTreeListNodeAllowEvent read FOnCollapsing write FOnCollapsing;
    /// <summary>노드가 펼쳐진 직후 발생한다.</summary>
    property OnExpanded: TTreeListNodeEvent read FOnExpanded write FOnExpanded;
    /// <summary>노드가 펼쳐지기 직전 발생하는 취소 가능 이벤트. AAllow 를 False 로 설정하면 펼치기가 취소된다.</summary>
    property OnExpanding: TTreeListNodeAllowEvent read FOnExpanding write FOnExpanding;
    /// <summary>가상(대량) 셀 텍스트 제공 이벤트. 지정 시 노드 Cells 대신 사용.</summary>
    property OnGetCellText: TTreeListGetTextEvent read FOnGetCellText write FOnGetCellText;
    /// <summary>행 높이 조회 이벤트 — 베이스(TGrid)의 published OnGetRowHeight 를 재선언해 은닉한다.
    ///   내부적으로 reveal 애니메이션 행높이 트윈(<see cref="HandleGetRowHeight"/>)과 체이닝된다: 이
    ///   핸들러가 먼저 호출되어 AHeight 를 소비자가 원하는 기본 행높이로 채운 뒤, 애니 진행 중인 행이면
    ///   그 값을 <see cref="FAnimProgress"/> 비율로 트윈한다. 즉 소비자의 커스텀 행높이 로직이 애니와
    ///   함께 안전하게 동작한다(내부 훅을 직접 덮어쓰지 않으므로).</summary>
    property OnGetRowHeight: TGetRowHeightEvent read FUserGetRowHeight write SetUserGetRowHeight;
    /// <summary>행 클릭 등으로 노드가 선택될 때 발생한다.</summary>
    property OnNodeSelected: TTreeListNodeEvent read FOnNodeSelected write FOnNodeSelected;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.TreeListActions,
  System.IOUtils,
  System.StrUtils,
  System.Generics.Defaults,
  Vcl.Container,
  System.Json,     // JSON 저장/불러오기
  System.Lang,
  System.Log,
  Vcl.Svg;
{$ENDREGION}

const
  TL_INDENT_96 = 16;      // 레벨당 들여쓰기(96DPI 논리 px)
  TL_ARROW_BOX_96 = 16;   // 확장/축소 토글 히트박스·원 지름 한 변(96DPI 논리 px, DrawExpandToggle 공유)
  TL_ICON_96 = 16;        // 아이콘 한 변(96DPI 논리 px)
  TL_TEXT_GAP_96 = 4;     // 아이콘/화살표와 텍스트 간격(96DPI 논리 px)
  TL_CHECK_96 = 14;       // 체크박스 한 변(96DPI 논리 px) — Vcl.TreeView/Vcl.ListBox 와 같은 크기
  TL_ANIM_DURATION_MS = 200;  // reveal 애니메이션 지속시간(ms, TreeView/NavView 와 동일)

{$REGION 'TTreeListNode'}

constructor TTreeListNode.Create(ATree: TTreeList; AParent: TTreeListNode);
begin
  inherited Create;
  FImageColor := clNone;   { 미지정 — 그 줄의 글자색을 따른다 }
  FImageIndex := -1;   { 미지정 — ImageName 폴백을 쓴다 }

  FTree := ATree;
  FParent := AParent;
  FChildren := TObjectList<TTreeListNode>.Create(True);
  FExpanded := False;
  FOwnsData := False;

  if AParent <> nil then
  begin
    FLevel := AParent.Level + 1;
  end
  else
  begin
    FLevel := 0;
  end;
end;

destructor TTreeListNode.Destroy;
begin
  { 주의: 앱이 노드를 직접 풀 수 있다(Node.Free, Children.Delete) — 부모 목록에 해제된 노드가 남으면 다음 재구성·
    그리기·체크 상태 계산이 그것을 읽어 AV 가 나고, 보이는 행 목록도 해제된 노드를 든다. 그래서 스스로 부모 목록에서
    빠지고 끝에서 트리에 알린다. 부모와 함께 풀리거나 트리 전체를 정리할 때는 FTree 가 이미 비어 있어 하지 않는다. }
  var LTree := FTree;
  if LTree <> nil then
  begin
    FTree := nil;
    if FParent <> nil then
    begin
      FParent.FChildren.Extract(Self);
    end
    else
    if LTree.Nodes <> nil then
    begin
      LTree.Nodes.Roots.Extract(Self);
    end;
  end;

  if FOwnsData then
  begin
    FData.Free;
  end;

  { 주의: 자손을 <b>재귀로 풀지 않는다</b> — 소유 목록(FChildren)을 그냥 Free 하면 자식의 소멸자가
    다시 제 자식 목록을 Free 해 깊이만큼 호출이 쌓인다. 깊이 1,000 짜리 자기참조 사슬에서
    스택이 넘쳐 프로세스가 액세스 위반으로 죽는다.
    자식들을 목록에서 떼어 명시적 스택으로 옮긴 뒤 하나씩 푼다 — 푸는 순간 그 노드의 자식
    목록은 이미 비어 있어 아무것도 재귀하지 않는다. 소멸자는 트리에 아무것도 알리지 않으므로
    푸는 순서가 바뀌어도 결과는 같다. }
  if FChildren.Count > 0 then
  begin
    var LPending := TList<TTreeListNode>.Create;
    try
      FChildren.OwnsObjects := False;
      LPending.AddRange(FChildren);
      FChildren.Clear;

      while LPending.Count > 0 do
      begin
        var LNode := LPending.Last;
        LPending.Delete(LPending.Count - 1);

        // 부모와 함께 풀린다 — 부모 목록에서 빼거나 트리에 알리지 않는다(부모가 먼저 풀렸을 수 있다).
        LNode.FTree := nil;
        LNode.FParent := nil;
        LNode.FChildren.OwnsObjects := False;
        LPending.AddRange(LNode.FChildren);
        LNode.FChildren.Clear;
        LNode.Free;
      end;
    finally
      LPending.Free;
    end;
  end;

  FChildren.Free;

  if (LTree <> nil) and not (csDestroying in LTree.ComponentState) then
  begin
    LTree.NodesChanged;
  end;

  inherited;
end;

procedure TTreeListNode.DetachFromTree;
begin
  FTree := nil;
end;

function TTreeListNode.AddChild(const AValues: array of string): TTreeListNode;
begin
  Result := TTreeListNode.Create(FTree, Self);
  for var I := 0 to High(AValues) do
  begin
    Result.Cells[I] := AValues[I];
  end;

  FChildren.Add(Result);

  if FTree <> nil then
  begin
    FTree.NodesChanged;
  end;
end;

function TTreeListNode.GetCell(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex <= High(FCells)) then
  begin
    Result := FCells[AIndex];
  end
  else
  begin
    Result := '';
  end;
end;

procedure TTreeListNode.ApplyCheckToChildren;
begin
  for var LChild in FChildren do
  begin
    LChild.FChecked := FChecked;
    LChild.ApplyCheckToChildren;
  end;
end;

function TTreeListNode.GetChecked: Boolean;
begin
  { 자식이 있으면 자손 집계가 답이다 — 하나만 풀려도 부모는 체크가 아니다. }
  if FChildren.Count = 0 then
  begin
    Exit(FChecked);
  end;

  Result := True;
  for var LChild in FChildren do
  begin
    if not LChild.GetChecked then
    begin
      Exit(False);
    end;
  end;
end;

function TTreeListNode.GetCheckState: TCheckGlyphState;
begin
  if FChildren.Count = 0 then
  begin
    if FChecked then
    begin
      Result := cgsChecked;
    end
    else
    begin
      Result := cgsUnchecked;
    end;

    Exit;
  end;

  var LAllChecked := True;
  var LAnyChecked := False;
  for var LChild in FChildren do
  begin
    case LChild.GetCheckState of
      cgsChecked:
        LAnyChecked := True;
      cgsUnchecked:
        LAllChecked := False;
    else
      { 부분 체크인 자식이 하나라도 있으면 부모도 곧바로 부분 체크다. }
      Exit(cgsIndeterminate);
    end;
  end;

  if LAllChecked then
  begin
    Result := cgsChecked;
  end
  else
  if LAnyChecked then
  begin
    Result := cgsIndeterminate;
  end
  else
  begin
    Result := cgsUnchecked;
  end;
end;

function TTreeListNode.HasChildren: Boolean;
begin
  Result := FChildren.Count > 0;
end;

procedure TTreeListNode.Reparent(ANewParent: TTreeListNode);
begin
  FParent := ANewParent;

  if ANewParent = nil then
  begin
    FLevel := 0;
  end
  else
  begin
    FLevel := ANewParent.Level + 1;
  end;

  { 자손도 함께 내려간다 — 하나라도 빠뜨리면 그 가지의 들여쓰기가 어긋난다. }
  for var LChild in FChildren do
  begin
    LChild.Reparent(Self);
  end;
end;

procedure TTreeListNode.SetChecked(const AValue: Boolean);
begin
  { 값이 같아도 전파는 한다 — 게터가 자손 집계라, 자식만 어긋난 상태에서 같은 값을 다시 써
    맞출 수 있어야 한다. }
  FChecked := AValue;
  ApplyCheckToChildren;

  if FTree <> nil then
  begin
    FTree.Invalidate;
  end;
end;

procedure TTreeListNode.SetCell(AIndex: Integer; const AValue: string);
begin
  if AIndex < 0 then
  begin
    Exit;
  end;

  if AIndex > High(FCells) then
  begin
    SetLength(FCells, AIndex + 1);
  end;

  FCells[AIndex] := AValue;
  if AIndex < Length(FValues) then
  begin
    FValues[AIndex] := Default(TGridCellValue);
  end;
end;

procedure TTreeListNode.SetExpanded(const AValue: Boolean);
begin
  if FExpanded = AValue then
  begin
    Exit;
  end;

  FExpanded := AValue;

  if FTree <> nil then
  begin
    FTree.NodesChanged;
  end;
end;

{$ENDREGION}

{$REGION 'TTreeListNodes'}

constructor TTreeListNodes.Create(ATree: TTreeList);
begin
  inherited Create;

  FTree := ATree;
  FRoots := TObjectList<TTreeListNode>.Create(True);
end;

destructor TTreeListNodes.Destroy;
begin
  DetachRoots;
  FRoots.Free;

  inherited;
end;

function TTreeListNodes.Add(const AValues: array of string): TTreeListNode;
begin
  Result := TTreeListNode.Create(FTree, nil);
  for var I := 0 to High(AValues) do
  begin
    Result.Cells[I] := AValues[I];
  end;

  FRoots.Add(Result);

  if FTree <> nil then
  begin
    FTree.NodesChanged;
  end;
end;

procedure TTreeListNodes.DetachRoots;
begin
  // 통째로 풀 때는 노드마다 트리에 알리지 않는다(노드 소멸자 참조) — 끝에서 한 번 알린다.
  for var LRoot in FRoots do
  begin
    LRoot.DetachFromTree;
  end;
end;

procedure TTreeListNodes.Clear;
begin
  DetachRoots;
  FRoots.Clear;

  if FTree <> nil then
  begin
    FTree.NodesChanged;
  end;
end;

function TTreeListNodes.GetCount: Integer;
begin
  Result := FRoots.Count;
end;

function TTreeListNodes.GetItem(AIndex: Integer): TTreeListNode;
begin
  Result := FRoots[AIndex];
end;

{$ENDREGION}

{$REGION 'TTreeListNodeDef'}

constructor TTreeListNodeDef.Create(ACollection: TCollection);
begin
  FCells := TStringList.Create;
  FCells.OnChange := CellsChanged;
  FChildren := TTreeListNodeDefs.Create(Self, TTreeListNodeDef);
  FImageIndex := -1;

  inherited;
end;

destructor TTreeListNodeDef.Destroy;
begin
  FreeAndNil(FChildren);
  FreeAndNil(FCells);

  inherited;
end;

procedure TTreeListNodeDef.Assign(ASource: TPersistent);
begin
  if ASource is TTreeListNodeDef then
  begin
    var LSrc := TTreeListNodeDef(ASource);
    FText := LSrc.FText;
    FCells.OnChange := nil;
    FCells.Assign(LSrc.FCells);
    FCells.OnChange := CellsChanged;
    FChecked := LSrc.FChecked;
    FExpanded := LSrc.FExpanded;
    FImageIndex := LSrc.FImageIndex;
    FImageName := LSrc.FImageName;
    FTag := LSrc.FTag;
    FChildren.Assign(LSrc.FChildren);
    Changed(False);
  end
  else
  begin
    inherited;
  end;
end;

procedure TTreeListNodeDef.CellsChanged(ASender: TObject);
begin
  Changed(False);
end;

function TTreeListNodeDef.GetCells: TStrings;
begin
  Result := FCells;
end;

function TTreeListNodeDef.GetDisplayName: string;
begin
  Result := FText;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TTreeListNodeDef.IsCellsStored: Boolean;
begin
  Result := FCells.Count > 0;
end;

function TTreeListNodeDef.IsChildrenStored: Boolean;
begin
  Result := FChildren.Count > 0;
end;

procedure TTreeListNodeDef.SetCells(AValue: TStrings);
begin
  FCells.Assign(AValue);
end;

procedure TTreeListNodeDef.SetChecked(AValue: Boolean);
begin
  FChecked := AValue;
  Changed(False);
end;

procedure TTreeListNodeDef.SetChildren(AValue: TTreeListNodeDefs);
begin
  FChildren.Assign(AValue);
end;

procedure TTreeListNodeDef.SetExpanded(AValue: Boolean);
begin
  FExpanded := AValue;
  Changed(False);
end;

procedure TTreeListNodeDef.SetImageIndex(AValue: Integer);
begin
  FImageIndex := AValue;
  Changed(False);
end;

procedure TTreeListNodeDef.SetImageName(const AValue: string);
begin
  FImageName := AValue;
  Changed(False);
end;

procedure TTreeListNodeDef.SetTag(AValue: Integer);
begin
  FTag := AValue;
  Changed(False);
end;

procedure TTreeListNodeDef.SetText(const AValue: string);
begin
  FText := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TTreeListNodeDefs'}

function TTreeListNodeDefs.Add: TTreeListNodeDef;
begin
  Result := TTreeListNodeDef(inherited Add);
end;

function TTreeListNodeDefs.Add(const AText: string): TTreeListNodeDef;
begin
  Result := Add;
  Result.Text := AText;
end;

function TTreeListNodeDefs.GetItem(AIndex: Integer): TTreeListNodeDef;
begin
  Result := TTreeListNodeDef(inherited GetItem(AIndex));
end;

function TTreeListNodeDefs.Tree: TTreeList;
begin
  { 자식 목록의 주인은 정의 항목이고, 항목의 주인은 목록이다 — 트리가 나올 때까지 거슬러 오른다. }
  var LOwner := GetOwner;
  while Assigned(LOwner) and not (LOwner is TTreeList) do
  begin
    if LOwner is TCollectionItem then
    begin
      LOwner := TCollectionItem(LOwner).Collection;
    end
    else
    if LOwner is TCollection then
    begin
      LOwner := TCollection(LOwner).Owner;
    end
    else
    begin
      LOwner := nil;
    end;
  end;

  Result := TTreeList(LOwner);
end;

procedure TTreeListNodeDefs.Update(AItem: TCollectionItem);
begin
  inherited;

  { 자식 목록이 바뀌어도 위로 알린다 — 트리는 정의 전체로 노드를 다시 만든다. }
  var LOwner := GetOwner;
  if LOwner is TTreeListNodeDef then
  begin
    TTreeListNodeDef(LOwner).Changed(False);
    Exit;
  end;

  var LTree := Tree;
  if Assigned(LTree) and not (csLoading in LTree.ComponentState)
    and not (csDestroying in LTree.ComponentState) then
  begin
    LTree.RebuildFromNodeDefs;
  end;
end;

{$ENDREGION}

{$REGION 'TTreeList'}

constructor TTreeList.Create(AOwner: TComponent);
begin
  inherited;

  FImagesLink := TImageListLink.Create(Self);
  FNodes := TTreeListNodes.Create(Self);
  FNodeDefs := TTreeListNodeDefs.Create(Self, TTreeListNodeDef);
  FVisible := TList<TTreeListNode>.Create;
  FTreeColumn := 0;
  FUpdateCount := 0;
  FIndentWidth := MulDiv(TL_INDENT_96, CurrentPPI, 96);
  { 트리는 윈도우 트리뷰처럼 이름 열만 강조하는 것이 기본. }
  FSelectionSpansRow := False;
  FShowTreeLines := False;
  FAnimateCollapse := True;
  FAnimNode := nil;
  { 체크박스·다중 선택·드래그 재배치는 모두 옵트인 — 기존 앱의 동작을 바꾸지 않는다. }
  FMultiSelect := False;
  FShowCheckBoxes := False;
  FAllowDragReorder := False;
  FDragNode := nil;
  FDropTargetRow := -1;

  { 트리는 ARow 를 가시(flat) 인덱스로 직접 쓰므로(FVisible[ARow]) 그리드의 FSortMap/
    FFilteredMap 이 재구성되면 데이터행≠화면행이 되어 그리기·마우스·키보드가 어긋난다.
    주의: 그래서 <b>행 필터</b>는 계속 끈다. 대신 정렬은 SortByColumn 을 재정의해 형제끼리
      바꾸므로(맵을 만들지 않는다) 헤더 정렬을 켜 둔다 — 필터는 FilterText 가 대신한다. }
  { 주의: 그리드의 goSorting 기본값은 <b>꺼짐</b>(opt-in)이다.
    트리는 위 주석대로 헤더 정렬을 <b>켜 두는 것이 계약</b>이므로 기본값에 기대지 않고
    여기서 명시적으로 켠다. }
  // 트리는 왼쪽 끝이 펼침 화살표와 들여쓰기 자리다 — 인디케이터 칸은 기본으로 두지 않는다(필요하면 켠다).
  Options := Options - [goFiltering, goIndicator] + [goSorting];

  DataMode := gdmVirtual;
  inherited OnGetCellText := HandleGetCellText;
  inherited OnSetCellText := HandleSetCellText;
  inherited OnDrawCell := HandleDrawCell;
  inherited OnGetRowHeight := HandleGetRowHeight;
end;

destructor TTreeList.Destroy;
begin
  FreeAndNil(FImagesLink);

  // 해제 도중 상속 콜백이 이미 해제된 FNodes/FVisible 을 건드리지 않도록 방어적으로 먼저 해제한다.
  inherited OnGetCellText := nil;
  inherited OnSetCellText := nil;
  inherited OnDrawCell := nil;
  inherited OnGetRowHeight := nil;

  // 진행 중인 reveal 애니를 먼저 해제한다 — FAnimNode 가 곧 해제될 FNodes 의 자손을 가리키므로
  // FVisible/FNodes 를 해제하기 전에 참조를 끊는다.
  { 진행 중인 애니메이션을 끊는다(엔진이 대상 파괴도 감시하지만 명시적으로). }
  TAnimate.Stop(Self);
  FAnimNode := nil;

  FVisible.Free;
  FNodes.Free;
  FreeAndNil(FNodeDefs);

  inherited;
end;

function TTreeList.IsNodeDefsStored: Boolean;
begin
  Result := FNodeDefs.Count > 0;
end;

procedure TTreeList.SetNodeDefs(AValue: TTreeListNodeDefs);
begin
  FNodeDefs.Assign(AValue);
end;

procedure TTreeList.Loaded;
begin
  inherited;

  if FNodeDefs.Count > 0 then
  begin
    RebuildFromNodeDefs;
  end;
end;

procedure TTreeList.BuildFromDef(ADef: TTreeListNodeDef; AParent: TTreeListNode);
begin
  var LValues: TArray<string>;
  SetLength(LValues, 1 + ADef.Cells.Count);
  LValues[0] := ADef.Text;
  for var I := 0 to ADef.Cells.Count - 1 do
  begin
    LValues[I + 1] := ADef.Cells[I];
  end;

  var LNode: TTreeListNode;
  if Assigned(AParent) then
  begin
    LNode := AParent.AddChild(LValues);
  end
  else
  begin
    LNode := FNodes.Add(LValues);
  end;

  LNode.ImageIndex := ADef.ImageIndex;
  LNode.ImageName := ADef.ImageName;
  LNode.Tag := ADef.Tag;
  LNode.Checked := ADef.Checked;
  for var I := 0 to ADef.Children.Count - 1 do
  begin
    BuildFromDef(ADef.Children[I], LNode);
  end;

  // 주의: 펼침은 자식을 다 만든 뒤에 준다 — 자식이 없을 때 켜면 펼칠 것이 없어 무시된다.
  LNode.Expanded := ADef.Expanded;
end;

procedure TTreeList.RebuildFromNodeDefs;
begin
  BeginUpdate;
  try
    FNodes.Clear;
    for var I := 0 to FNodeDefs.Count - 1 do
    begin
      BuildFromDef(FNodeDefs[I], nil);
    end;
  finally
    EndUpdate;
  end;
end;

function TTreeList.ArrowRect(ARow: Integer): TRect;
begin
  var LCell := GetCellBoundingRect(FTreeColumn, ARow);   // CellRect 는 Vcl.Grid.pas 유닛-private 라 외부 접근 불가 — protected 동의어 사용
  var LNode := VisibleNode(ARow);
  var LLevel := 0;
  if LNode <> nil then
  begin
    LLevel := LNode.Level;
  end;

  var LArrowBox := MulDiv(TL_ARROW_BOX_96, CurrentPPI, 96);
  Result.Left := LCell.Left + LLevel * FIndentWidth;
  Result.Top := LCell.Top;
  Result.Right := Result.Left + LArrowBox;
  Result.Bottom := LCell.Bottom;
end;

procedure TTreeList.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

function TTreeList.CheckBoxSpace: Integer;
begin
  if not FShowCheckBoxes then
  begin
    Exit(0);
  end;

  Result := MulDiv(TL_CHECK_96 + TL_TEXT_GAP_96, CurrentPPI, 96);
end;

function TTreeList.CellTextLeft(ACol, ARow: Integer): Integer;
begin
  Result := inherited CellTextLeft(ACol, ARow);

  if ACol <> FTreeColumn then
  begin
    Exit;
  end;

  var LNode := VisibleNode(ARow);
  if LNode = nil then
  begin
    Exit;
  end;

  var LTextGap := MulDiv(TL_TEXT_GAP_96, CurrentPPI, 96);
  var LUsed := (LNode.Level + 1) * FIndentWidth + CheckBoxSpace + LTextGap;

  if ItemIcon(FImagesLink.Images, LNode.ImageIndex, LNode.ImageName) <> nil then
  begin
    LUsed := LUsed + MulDiv(TL_ICON_96, CurrentPPI, 96) + LTextGap;
  end;

  { 기반이 더한 패딩(4)과 트리가 실제로 쓰는 패딩(2)이 다르다 — 되돌려 맞춘다. }
  Result := Result - 4 + MulDiv(2, CurrentPPI, 96) + LUsed;
end;

function TTreeList.CellTextAvailWidth(ACol, ARow: Integer): Integer;
begin
  Result := inherited CellTextAvailWidth(ACol, ARow);

  if ACol <> FTreeColumn then
  begin
    Exit;
  end;

  var LNode := VisibleNode(ARow);
  if LNode = nil then
  begin
    Exit;
  end;

  var LTextGap := MulDiv(TL_TEXT_GAP_96, CurrentPPI, 96);

  { PaintTreeCell 과 같은 항: 들여쓰기(+1 은 화살표 열) · 체크박스 · 글자 앞 간격. }
  var LUsed := (LNode.Level + 1) * FIndentWidth + CheckBoxSpace + LTextGap;

  { 아이콘이 있으면 그만큼 더 먹는다. }
  if ItemIcon(FImagesLink.Images, LNode.ImageIndex, LNode.ImageName) <> nil then
  begin
    LUsed := LUsed + MulDiv(TL_ICON_96, CurrentPPI, 96) + LTextGap;
  end;

  { 주의: 기반 클래스가 뺀 패딩(4씩)과 트리가 실제로 쓰는 패딩(2씩)이 다르다 — 되돌려 맞춘다. }
  Result := Result + 8 - 2 * MulDiv(2, CurrentPPI, 96) - LUsed;
end;

function TTreeList.CheckBoxRect(ARow: Integer): TRect;
begin
  Result := TRect.Empty;
  if not FShowCheckBoxes then
  begin
    Exit;
  end;

  { 화살표(ArrowRect) 바로 오른쪽 — 자식이 없어 화살표를 그리지 않는 행에서도 같은 자리를
    쓴다(체크박스가 형제끼리 세로로 나란해야 목록으로 읽힌다). }
  var LArrow := ArrowRect(ARow);
  var LSize := MulDiv(TL_CHECK_96, CurrentPPI, 96);

  Result.Left := LArrow.Right;
  Result.Top := LArrow.Top + (LArrow.Height - LSize) div 2;
  Result.Right := Result.Left + LSize;
  Result.Bottom := Result.Top + LSize;
end;

procedure TTreeList.CheckAll(AValue: Boolean);
begin
  for var I := 0 to FNodes.Roots.Count - 1 do
  begin
    FNodes.Roots[I].Checked := AValue;
  end;

  Invalidate;
end;

function TTreeList.CheckedNodes: TArray<TTreeListNode>;
var
  LResult: TList<TTreeListNode>;

  procedure Collect(AList: TObjectList<TTreeListNode>);
  begin
    for var LNode in AList do
    begin
      if LNode.CheckState = cgsChecked then
      begin
        LResult.Add(LNode);
      end;

      Collect(LNode.Children);
    end;
  end;

begin
  LResult := TList<TTreeListNode>.Create;
  try
    Collect(FNodes.Roots);
    Result := LResult.ToArray;
  finally
    LResult.Free;
  end;
end;

function TTreeList.CanAnimateCollapse: Boolean;
begin
  // AnimateCollapse=False, 로딩 중(DFM 스트리밍), 핸들 미할당(아직 화면에 붙지 않은 동적 컨트롤)
  // 이면 애니메이션 없이 즉시 전환한다.
  Result := FAnimateCollapse and HandleAllocated and not (csLoading in ComponentState);
end;

procedure TTreeList.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // DPI 변경 중 진행 중이던 reveal 애니를 안전하게 정지한다(RebuildVisible 의 인터럽트 가드와 동일한
  // 이유 — 배율이 바뀌는 도중의 트윈은 다음 틱에서 새 DPI 기준으로 자연히 재계산되므로 정지가 더 안전).
  StopAnimIfActive;

  FIndentWidth := MulDiv(FIndentWidth, M, D);

  inherited;
end;

procedure TTreeList.CollapseNode(ANode: TTreeListNode);
begin
  if (ANode = nil) or (not ANode.Expanded) then
  begin
    Exit;
  end;

  var LAllow := True;
  if Assigned(FOnCollapsing) then
  begin
    FOnCollapsing(Self, ANode, LAllow);
  end;

  if not LAllow then
  begin
    Exit;
  end;

  if CanAnimateCollapse then
  begin
    // OnCollapsing 콜백이 트리를 재구축했을 수 있으므로 인덱스를 다시 조회한다 — 이미 사라졌으면
    // 무시(콜백이 노드를 제거한 경우 등). 여기서는 Expanded/가시 목록을 건드리지 않는다 — 가시
    // 목록은 아직 자식을 포함한 상태 그대로 애니 블록 계산에 쓰고, 실제 접힘 확정
    // (Expanded:=False + OnCollapsed)은 애니 완료 시점에 FinalizeCollapseAnim 이 담당한다.
    var LIndex := FVisible.IndexOf(ANode);
    if LIndex < 0 then
    begin
      Exit;
    end;

    StartCollapseAnim(ANode, LIndex, False);
    Exit;
  end;

  ANode.Expanded := False;   // 세터가 RebuildVisible 통지

  if Assigned(FOnCollapsed) then
  begin
    FOnCollapsed(Self, ANode);
  end;
end;

procedure TTreeList.ComputeAnimBlock(AIndex: Integer; out ABlockRow, ABlockRowCount: Integer);
begin
  // TreeList 도 진짜 트리(자식 Level > 부모 Level)라 Level 비교만으로 자식 블록을 구할 수 있다.
  // 손자까지 포함(부모보다 깊은 연속 행 전부).
  ABlockRow := AIndex + 1;
  ABlockRowCount := 0;

  if (AIndex < 0) or (AIndex >= FVisible.Count) then
  begin
    Exit;
  end;

  var LLevel := FVisible[AIndex].Level;
  for var I := AIndex + 1 to FVisible.Count - 1 do
  begin
    if FVisible[I].Level <= LLevel then
    begin
      Break;
    end;

    Inc(ABlockRowCount);
  end;
end;

procedure TTreeList.DblClick;
begin
  { 화살표·체크박스를 빠르게 두 번 누른 것 — 두 번째 누름은 MouseDown 이 받았다. }
  if FPressedOffNode then
  begin
    Exit;
  end;

  // 부모 노드(자식 보유) 위에서 더블클릭하면 토글만 하고 편집 진입은 막는다.
  // 리프 노드는 inherited 로 넘겨 그리드 기본 동작(셀 편집 등)을 유지한다.
  var LNode := Selected;
  if (LNode <> nil) and LNode.HasChildren then
  begin
    // 진행 중인 reveal 애니가 있으면 먼저 최종 상태로 정착시킨다(KeyDown 과 동일 패턴) — 그렇지 않으면
    // ToggleNode 가 FAnimProgress 를 반대쪽 끝으로 점프시켜 버린다.
    FinalizeCollapseAnim;
    ToggleNode(LNode);
    Exit;
  end;

  inherited;
end;

procedure TTreeList.DoNodeSelected(ANode: TTreeListNode);
begin
  if Assigned(FOnNodeSelected) then
  begin
    FOnNodeSelected(Self, ANode);
  end;
end;

procedure TTreeList.DrawTreeCell(AD2D: TD2DCanvas; ARow: Integer; const ARect: TRect);
begin
  var LNode := VisibleNode(ARow);
  if LNode = nil then
  begin
    Exit;
  end;

  var LIndent := (LNode.Level + 1) * FIndentWidth;   // +1: 화살표 열 확보
  var LIconSize := MulDiv(TL_ICON_96, CurrentPPI, 96);
  var LTextGap := MulDiv(TL_TEXT_GAP_96, CurrentPPI, 96);

  // 선택된 행이면 다른 컬럼(PaintCell)과 동일하게 선택 폰트색을 쓴다(Fix 1 로 FSortMap 이 항등이라
  // ARow = Row 비교가 화면행 기준으로 유효하다).
  var LTextColor: TColor;
  if ARow = Row then
  begin
    LTextColor := Colors.SelectionFont;
  end
  else
  begin
    LTextColor := GetTreeTextColor;
  end;

  // 트리 연결선(옵션) — 루트~현재 레벨까지 각 들여쓰기 위치에 얇은 세로 안내선
  if FShowTreeLines then
  begin
    for var LLv := 0 to LNode.Level do
    begin
      var LLineX := ARect.Left + LLv * FIndentWidth + (FIndentWidth div 2);
      AD2D.DrawVLine(LLineX, ARect.Top, ARect.Bottom, LTextColor, 0.3);
    end;
  end;

  // 확장/축소 토글(자식 있을 때만) — 원형 chevron(공유 헬퍼 DrawExpandToggle)로 통일.
  // 히트박스(ArrowRect, 클릭 판정도 동일 사각형 사용)와 같은 폭의 정사각형을 셀 세로 중앙에 배치.
  if LNode.HasChildren then
  begin
    var LAr := ArrowRect(ARow);
    var LToggleSize := LAr.Right - LAr.Left;
    var LToggleRect := Rect(
      LAr.Left,
      LAr.Top + (LAr.Height - LToggleSize) div 2,
      LAr.Left + LToggleSize,
      LAr.Top + (LAr.Height - LToggleSize) div 2 + LToggleSize
    );
    DrawExpandToggle(AD2D, LToggleRect, LNode.Expanded, False, CurrentPPI, LTextColor);
  end;

  // 체크박스(옵션) — 화살표와 아이콘 사이. 글리프는 SSOT(TGlyphs.DrawCheckBox)에 위임하고,
  // 부분 체크(cgsIndeterminate)는 CheckState 가 자손을 집계해 정해 준다.
  if FShowCheckBoxes then
  begin
    TGlyphs.DrawCheckBox(AD2D, CheckBoxRect(ARow), LNode.CheckState, False, Enabled, CurrentPPI);
  end;

  // 아이콘(ImageName 지정 시) — Vcl.TreeView.pas 와 동일하게 SvgIcons(전역 레지스트리)로 그린다
  var LTextLeft := ARect.Left + LIndent + CheckBoxSpace;
  { 공용 규칙 ItemIcon(Images, ImageIndex, IconName) — Images/ImageIndex 우선, 없으면
    ImageName(전역 SVG 레지스트리) 폴백. Vcl.TreeView·Vcl.Breadcrumb 와 동작이 같다. }
  var LIcon := ItemIcon(FImagesLink.Images, LNode.ImageIndex, LNode.ImageName);
  if LIcon <> nil then
  begin
    { 노드가 색을 정했으면 그것으로 — 안 정했으면 글자색을 따른다(ImageColor 설명 참고). }
    var LIconColor := LTextColor;
    if (LNode.ImageColor <> clNone) and (LNode.ImageColor <> clDefault) then
    begin
      LIconColor := LNode.ImageColor;
    end;

    LIcon.Draw(AD2D, LTextLeft, ARect.Top + (ARect.Height - LIconSize) div 2, LIconSize, LIconColor);
    LTextLeft := LTextLeft + LIconSize + LTextGap;
  end;

  // 텍스트(들여쓰기 + 아이콘 이후 영역)
  var LTextRect := ARect;
  LTextRect.Left := LTextLeft + LTextGap;
  if LTextRect.Left < LTextRect.Right then
  begin
    AD2D.DrawTextRect(LTextRect, LNode.Cells[FTreeColumn], taLeftJustify, LTextColor, 1.0, MulDiv(2, CurrentPPI, 96));
  end;

  { 드래그 재배치 지시선 — 놓으면 이 행 <b>앞</b>에 들어간다. 트리 컬럼 안에만 그린다
    (그리드의 셀 렌더 훅이 컬럼 단위라 행 전체를 가로지르는 선은 여기서 그릴 수 없다). }
  if FIsDragging and (ARow = FDropTargetRow) and (FDropTargetRow >= 0) then
  begin
    var LLineW := System.Math.Max(2, MulDiv(2, CurrentPPI, 96));
    { 색은 그리드 팔레트에서 가져온다 — 이 컨트롤에서 <c>Theme</c> 는 함수가 아니라
      테마 이름 <b>프로퍼티</b>다(함수처럼 부르면 파싱부터 실패한다). }
    AD2D.FillRect(Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + LLineW), Colors.Selection);
  end;
end;

procedure TTreeList.EndUpdate;
begin
  if FUpdateCount > 0 then
  begin
    Dec(FUpdateCount);
  end;

  if FUpdateCount = 0 then
  begin
    RebuildVisible;
  end;
end;

procedure TTreeList.ExpandNode(ANode: TTreeListNode);
begin
  if (ANode = nil) or ANode.Expanded or (not ANode.HasChildren) then
  begin
    Exit;
  end;

  var LAllow := True;
  if Assigned(FOnExpanding) then
  begin
    FOnExpanding(Self, ANode, LAllow);
  end;

  if not LAllow then
  begin
    Exit;
  end;

  ANode.Expanded := True;   // 세터가 RebuildVisible 통지 — 자식이 가시 목록에 즉시 반영된다

  if Assigned(FOnExpanded) then
  begin
    FOnExpanded(Self, ANode);
  end;

  // reveal 높이 애니메이션 — 방금 드러난 자식 블록을 0→full 로 트윈한다. OnExpanded 콜백이 트리를
  // 재구축했을 수 있으므로 인덱스를 다시 조회(이미 사라졌으면 애니 없이 그대로 둔다).
  if CanAnimateCollapse then
  begin
    var LIndex := FVisible.IndexOf(ANode);
    if LIndex >= 0 then
    begin
      StartCollapseAnim(ANode, LIndex, True);
    end;
  end;
end;

procedure TTreeList.FinalizeCollapseAnim;
begin
  if FAnimNode = nil then
  begin
    Exit;
  end;

  var LNode := FAnimNode;
  var LWasCollapsing := not FAnimExpanding;

  FAnimNode := nil;

  { OnDone 콜백 안에서 불린 경우 이미 끝난 상태라 no-op — 그 외(KeyDown 조기 확정) 경로에선
    실제로 트랙을 지워 이후 OnDone 이 중복 호출되지 않게 한다. }
  TAnimate.Stop(Self);

  if LWasCollapsing then
  begin
    LNode.Expanded := False;   // 세터가 RebuildVisible 통지 — 최종 상태(자식 숨김) 확정

    if Assigned(FOnCollapsed) then
    begin
      FOnCollapsed(Self, LNode);
    end;
  end
  else
  begin
    // 펼침 완료 — 가시 목록/RowCount 는 ExpandNode 가 이미 반영했으므로 마지막 프레임(전체 높이)만 그린다.
    Invalidate;
  end;
end;

procedure TTreeList.FlattenNode(ANode: TTreeListNode);
begin
  { 필터를 통과하지 못한 가지는 통째로 건너뛴다 — 자신도 자손도 안 걸렸다는 뜻이다. }
  if not NodePassesFilter(ANode) then
  begin
    Exit;
  end;

  FVisible.Add(ANode);

  { 필터 중에는 걸린 노드가 접힌 조상 안에 숨지 않도록 강제로 펼쳐 보여 준다
    (노드의 Expanded 자체는 건드리지 않는다 — 필터를 지우면 원래 상태로 돌아간다). }
  if ANode.Expanded or (FFilterText <> '') or Assigned(FOnFilterNode) then
  begin
    for var I := 0 to ANode.Children.Count - 1 do
    begin
      FlattenNode(ANode.Children[I]);
    end;
  end;
end;

function TTreeList.NodePassesFilter(ANode: TTreeListNode): Boolean;
begin
  Result := True;
  if (FFilterText = '') and not Assigned(FOnFilterNode) then
  begin
    Exit;
  end;

  { 자신이 걸리면 통과. }
  var LSelf := FFilterText = '';
  if not LSelf then
  begin
    for var C := 0 to Columns.Count - 1 do
    begin
      if ContainsText(ReadCell(ANode, C), FFilterText) then
      begin
        LSelf := True;
        Break;
      end;
    end;
  end;

  if Assigned(FOnFilterNode) then
  begin
    FOnFilterNode(Self, ANode, LSelf);
  end;

  if LSelf then
  begin
    Exit(True);
  end;

  { 자손 중 하나라도 걸리면 조상으로서 남는다 — 조상이 사라지면 자식이 트리에서 떨어져 나온다. }
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    if NodePassesFilter(ANode.Children[I]) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TTreeList.SetFilterText(const AValue: string);
begin
  if FFilterText = AValue then
  begin
    Exit;
  end;

  FFilterText := AValue;
  RebuildVisible;
end;

type
  { 정렬할 노드 하나의 칸. 순서는 그리드와 같다: 빈칸, 수(값 순), 글(글자 순) }
  TNodeSortKey = record
    Rank: Integer;
    Number: Double;
    Exact: TDecimal;
    Text: string;
    { 같은 값이면 있던 순서대로 }
    Place: Integer;
  end;

function CompareNodeKeys(const ALeft, ARight: TNodeSortKey): Integer;
begin
  Result := ALeft.Rank - ARight.Rank;
  if (Result = 0) and (ALeft.Rank = 1) then
  begin
    Result := if ALeft.Number < ARight.Number then -1 else if ALeft.Number > ARight.Number then 1
      else TDecimal.Compare(ALeft.Exact, ARight.Exact);
  end;

  if (Result = 0) and (ALeft.Rank = 2) then
  begin
    Result := AnsiCompareText(ALeft.Text, ARight.Text);
  end;
end;

procedure TTreeList.SortChildren(AList: TObjectList<TTreeListNode>; ACol: Integer;
  AOrder: TSortOrder);
begin
  if AList.Count > 1 then
  begin
    var LKeys := autofree TDictionary<TTreeListNode, TNodeSortKey>.Create;
    for var I := 0 to AList.Count - 1 do
    begin
      var LKey := Default(TNodeSortKey);
      LKey.Rank := 2;
      LKey.Place := I;
      var LValue: TGridCellValue;
      if ReadNodeValue(AList[I], ACol, LValue) then
      begin
        LKey.Rank := if LValue.TryToDouble(LKey.Number) then 1 else 0;
        LKey.Exact := LValue.Exact;
      end
      else
      begin
        LKey.Text := ReadCell(AList[I], ACol);
        if Columns[ACol].ColumnType = ctNumber then
        begin
          if LKey.Text.Trim = '' then
          begin
            LKey.Rank := 0;
          end
          else
          if TryReadNumber(LKey.Text, LKey.Exact) and LKey.Exact.TryToDouble(LKey.Number) then
          begin
            LKey.Rank := 1;
          end;
        end;
      end;

      LKeys.Add(AList[I], LKey);
    end;

    { OwnsObjects 인 목록을 Sort 로 재배열하는 것은 안전하다 — 참조만 바뀐다. }
    AList.Sort(TComparer<TTreeListNode>.Construct(
      function(const A, B: TTreeListNode): Integer
      begin
        var LLeft := LKeys[A];
        var LRight := LKeys[B];
        Result := CompareNodeKeys(LLeft, LRight);
        if AOrder = soDescending then
        begin
          Result := -Result;
        end;

        if Result = 0 then
        begin
          Result := LLeft.Place - LRight.Place;
        end;
      end));
  end;

  for var I := 0 to AList.Count - 1 do
  begin
    SortChildren(AList[I].Children, ACol, AOrder);
  end;
end;

procedure TTreeList.CustomSort(var AHandled: Boolean);
begin
  { 주의: 머리글 정렬 단추가 넣은 정렬 키를 트리 방식(형제끼리 정렬)으로 바꿔 처리한다. 기반에 맡기면 계층을 무시한
    평면 정렬이 돌고, 화면 행과 노드가 어긋나 펼치기·체크가 다른 노드에 걸린다. 키가 여럿이어도 마지막 것 하나만 쓴다. }
  if SortKeys.Count = 0 then
  begin
    Exit;
  end;

  var LKey := SortKeys[SortKeys.Count - 1];
  SortKeys.Clear;
  AHandled := True;
  SortByColumn(LKey.ColIndex, LKey.Order);
end;

procedure TTreeList.SortByColumn(AColIndex: Integer; AOrder: TSortOrder);
begin
  if (AColIndex < 0) or (AColIndex >= Columns.Count) then
  begin
    Exit;
  end;

  { 헤더 표시는 그리드와 같게 유지하고, 실제 정렬만 트리 방식으로 한다.
    주의: inherited 를 부르면 FSortMap 이 만들어져 화면 행과 평탄화 인덱스가 어긋난다. }
  for var I := 0 to Columns.Count - 1 do
  begin
    Columns[I].SortOrder := soNone;
  end;

  Columns[AColIndex].SortOrder := AOrder;

  if AOrder <> soNone then
  begin
    SortChildren(FNodes.Roots, AColIndex, AOrder);
  end;

  RebuildVisible;
end;

procedure TTreeList.FullCollapse;
begin
  BeginUpdate;
  try
    for var LRoot in FNodes.Roots do
    begin
      SetNodeExpandedDeep(LRoot, False);
    end;
  finally
    EndUpdate;
  end;
end;

procedure TTreeList.ExpandAll;
begin
  FullExpand;
end;

procedure TTreeList.CollapseAll;
begin
  FullCollapse;
end;

procedure TTreeList.FullExpand;
begin
  BeginUpdate;
  try
    for var LRoot in FNodes.Roots do
    begin
      SetNodeExpandedDeep(LRoot, True);
    end;
  finally
    EndUpdate;
  end;
end;

function TTreeList.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TTreeList.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
  Invalidate;
end;

function TTreeList.GetTreeTextColor: TColor;
begin
  // 그리드가 일반 셀 텍스트에 쓰는 것과 동일한 테마 색 사용(Vcl.Grid.pas PaintCell 참조)
  Result := Colors.FontColor;
end;

procedure TTreeList.HandleDrawCell(Sender: TObject; AD2D: TD2DCanvas;
  ACol, ARow: Integer; ARect: TRect; var AHandled: Boolean);
begin
  if ACol = FTreeColumn then
  begin
    DrawTreeCell(AD2D, ARow, ARect);
    AHandled := True;
  end
  else
  begin
    AHandled := False;
  end;
end;

procedure TTreeList.HandleGetCellText(Sender: TObject; ACol, ARow: Integer; var AText: string);
begin
  var LNode := VisibleNode(ARow);
  if LNode = nil then
  begin
    AText := '';
    Exit;
  end;

  if Assigned(FOnGetCellText) then
  begin
    FOnGetCellText(Self, LNode, ACol, AText);
    Exit;
  end;

  AText := ReadCell(LNode, ACol);
end;

procedure TTreeList.HandleGetRowHeight(Sender: TObject; ARow: Integer; var AHeight: Integer);
begin
  // 소비자가 재선언 프로퍼티(OnGetRowHeight)에 할당한 핸들러를 먼저 호출해 AHeight 를 소비자가 원하는
  // 기본 행높이로 채운다 — 이 훅이 베이스 OnGetRowHeight 를 대신 소유하므로(생성자에서 inherited 로
  // 연결), 여기서 체이닝하지 않으면 소비자 커스터마이즈가 조용히 무시된다.
  if Assigned(FUserGetRowHeight) then
  begin
    FUserGetRowHeight(Sender, ARow, AHeight);
  end;

  if (FAnimNode = nil) or (ARow < FAnimBlockRow) or (ARow >= FAnimBlockRow + FAnimBlockRowCount) then
  begin
    Exit;
  end;

  // AHeight 는 위 체이닝(또는 GetActualRowHeight)이 채운 기본(전체) 행높이 — 그 값을 기준으로 트윈하면
  // 소비자 커스텀 행높이 위에서도 DPI 배율에 자동으로 맞는다(별도 96DPI 기준값 보관 불필요).
  AHeight := Round(FAnimProgress * AHeight);
end;

procedure TTreeList.HandleSetCellText(Sender: TObject; ACol, ARow: Integer; const AText: string);
begin
  var LNode := VisibleNode(ARow);
  if LNode = nil then
  begin
    Exit;
  end;

  WriteCell(LNode, ACol, AText);
end;

procedure TTreeList.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 키보드로 선택을 옮겨도(위아래·PgUp/PgDn·←로 부모) 마우스와 같이 알린다 — 선택 노드로 상세를 채우는 앱이
    화살표로 옮긴 뒤 옛 노드를 보인다. }
  var LBefore := Selected;
  try
    KeyDownCore(Key, Shift);
  finally
    var LAfter := Selected;
    if (LAfter <> nil) and (LAfter <> LBefore) then
    begin
      DoNodeSelected(LAfter);
    end;
  end;
end;

procedure TTreeList.KeyDownCore(var Key: Word; Shift: TShiftState);
begin
  // reveal 애니 진행 중 방향키 등 탐색이 들어오면 행 높이가 최종 크기로 즉시 확정됐다가 다음
  // OnStep 틱에 트윈값으로 되돌아가며 흔들린다(flash) — 키 처리 전에 애니를 정착시킨다
  // (TreeView Task 6a 에서 잡은 결함을 처음부터 반영).
  FinalizeCollapseAnim;

  var LNode := Selected;

  if (Key = VK_RIGHT) and (LNode <> nil) and LNode.HasChildren then
  begin
    if not LNode.Expanded then
    begin
      ExpandNode(LNode);
      Key := 0;
      Exit;
    end;
  end;

  if (Key = VK_LEFT) and (LNode <> nil) then
  begin
    if LNode.Expanded then
    begin
      CollapseNode(LNode);
      Key := 0;
      Exit;
    end
    else
    if LNode.Parent <> nil then
    begin
      var LIdx := FVisible.IndexOf(LNode.Parent);
      if LIdx >= 0 then
      begin
        Row := LIdx;
      end;

      Key := 0;
      Exit;
    end;
  end;

  if (Key = VK_ADD) and (LNode <> nil) then
  begin
    ExpandNode(LNode);
    Key := 0;
    Exit;
  end;

  if (Key = VK_SUBTRACT) and (LNode <> nil) then
  begin
    CollapseNode(LNode);
    Key := 0;
    Exit;
  end;

  { Space = 현재 노드 체크 토글. 체크박스가 꺼져 있으면 가로채지 않는다(조상 그리드의
    기본 동작 — 편집기 열기 등 — 을 그대로 둔다). }
  if (Key = VK_SPACE) and FShowCheckBoxes and (LNode <> nil) then
  begin
    ToggleNodeCheck(LNode);
    Key := 0;
    Exit;
  end;

  inherited KeyDown(Key, Shift);
end;

procedure TTreeList.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FPressedOffNode := False;
  if Button = mbLeft then
  begin
    var LRow := GetRowAt(Y);
    var LNode := VisibleNode(LRow);
    // reveal 애니 진행 중엔 화살표 재클릭을 무시한다 — 애니는 짧게(TL_ANIM_DURATION_MS) 끝나고,
    // 진행 중 재토글을 허용하면 FAnimBlockRow/FAnimBlockRowCount 가 가리키는 행 범위가 어긋난다.
    if (LNode <> nil) and LNode.HasChildren and (FAnimNode = nil) then
    begin
      var LAr := ArrowRect(LRow);
      if (X >= LAr.Left) and (X < LAr.Right) and (Y >= LAr.Top) and (Y < LAr.Bottom) then
      begin
        FPressedOffNode := True;
        ToggleNode(LNode);
        Exit;
      end;
    end;

    { 체크박스 자리 — 체크만 뒤집고 선택·펼침에는 손대지 않는다(체크와 선택은 독립).
      세로는 행 전체를 받는다 — 글리프 높이로 좁히면 행 위아래 몇 px 에서 클릭이 빗나간다. }
    if FShowCheckBoxes and (LNode <> nil) then
    begin
      var LChk := CheckBoxRect(LRow);
      var LCell := GetCellBoundingRect(FTreeColumn, LRow);
      if (X >= LChk.Left) and (X < LChk.Right) and (Y >= LCell.Top) and (Y < LCell.Bottom) then
      begin
        FPressedOffNode := True;
        ToggleNodeCheck(LNode);
        Exit;
      end;
    end;
  end;

  var LOldSel := Selected;

  inherited;

  { 드래그 재배치 준비 — 실제 드래그는 MouseMove 가 임계값을 넘겨야 시작된다.
    주의: 여기서 바로 시작하지 않는 이유: 셀을 그냥 누르는 조작(선택·편집)이 전부 드래그로
    오인되기 때문이다. }
  if FAllowDragReorder and (Button = mbLeft) and (FAnimNode = nil) then
  begin
    FDragNode := VisibleNode(GetRowAt(Y));
    FDragStartY := Y;
    FIsDragging := False;
    FDropTargetRow := -1;
  end;

  // 헤더/리사이즈/빈 영역 클릭 등 선택이 실제로 바뀌지 않은 경우까지 이벤트를 쏘지 않는다.
  var LNewSel := Selected;
  if (LNewSel <> nil) and (LNewSel <> LOldSel) then
  begin
    DoNodeSelected(LNewSel);
  end;
end;

procedure TTreeList.CancelPointerTracking;
begin
  inherited;

  // 노드를 끄는 도중 캡처를 잃었다 — 놓을 자리 표시를 거두고 끌기를 접는다.
  if Assigned(FDragNode) or FIsDragging then
  begin
    FDragNode := nil;
    FIsDragging := False;
    FDropTargetRow := -1;
    Invalidate;
  end;
end;

procedure TTreeList.MouseMove(Shift: TShiftState; X, Y: Integer);
const
  TL_DRAG_THRESHOLD = 3;   // 이 픽셀을 넘겨 움직여야 드래그로 본다(손떨림 무시)
begin
  inherited;

  if not Assigned(FDragNode) then
  begin
    Exit;
  end;

  if not FIsDragging then
  begin
    if Abs(Y - FDragStartY) <= MulDiv(TL_DRAG_THRESHOLD, CurrentPPI, 96) then
    begin
      Exit;
    end;

    FIsDragging := True;
  end;

  var LRow := GetRowAt(Y);
  if LRow <> FDropTargetRow then
  begin
    FDropTargetRow := LRow;
    Invalidate;
  end;
end;

procedure TTreeList.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  var LDragNode := FDragNode;
  var LWasDragging := FIsDragging;
  var LDropRow := FDropTargetRow;

  { 상태를 먼저 턴다 — 아래에서 MoveNode 가 재구성을 일으키고, 그 과정에서 다시 그리기가
    돌면 FDropTargetRow 가 남아 있는 한 지시선이 계속 그려진다. }
  FDragNode := nil;
  FIsDragging := False;
  FDropTargetRow := -1;

  inherited;

  if not (LWasDragging and Assigned(LDragNode)) then
  begin
    Exit;
  end;

  Invalidate;

  var LTargetNode := VisibleNode(LDropRow);
  if (LTargetNode = nil) or (LTargetNode = LDragNode) then
  begin
    Exit;
  end;

  { 놓은 자리의 <b>형제</b>가 된다 — 부모를 바꾸는 조작은 MoveNode 를 직접 부르는 몫이다. }
  var LNewParent := LTargetNode.Parent;
  var LSiblings: TObjectList<TTreeListNode>;
  if LNewParent = nil then
  begin
    LSiblings := FNodes.Roots;
  end
  else
  begin
    LSiblings := LNewParent.Children;
  end;

  if MoveNode(LDragNode, LNewParent, LSiblings.IndexOf(LTargetNode)) then
  begin
    DoNodeMoved(LDragNode);
  end;
end;

procedure TTreeList.NodesChanged;
begin
  if FUpdateCount = 0 then
  begin
    RebuildVisible;
  end;
end;

function TTreeList.ReadCell(ANode: TTreeListNode; ACol: Integer): string;
begin
  Result := ANode.Cells[ACol];
end;

function TTreeList.ReadNodeValue(ANode: TTreeListNode; ACol: Integer; out AValue: TGridCellValue): Boolean;
begin
  Result := (ANode <> nil) and (ACol >= 0) and (ACol < Length(ANode.Values)) and (ANode.Values[ACol].Kind <> gvkText);
  AValue := if Result then ANode.Values[ACol] else Default(TGridCellValue);
end;

function TTreeList.ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean;
begin
  { 앱이 글을 정하면 보이는 그 글이 값이다 }
  if Assigned(FOnGetCellText) then
  begin
    AValue := Default(TGridCellValue);
    Exit(False);
  end;

  Result := ReadNodeValue(VisibleNode(ADataRow), ACol, AValue);
end;

procedure TTreeList.RebuildVisible;
begin
  // 외부 트리거(FullExpand/FullCollapse/노드 추가삭제 등)로 진행 중이던 reveal 애니가 무효화될 수
  // 있다(FAnimNode 가 가리키던 노드의 행 배치가 옛 상태를 가리킴). 안전하게 정지(콜백 없음)하고
  // 애니 없이 이 RebuildVisible 결과로 확정한다. ExpandNode/FinalizeCollapseAnim 이 스스로 트리거하는
  // 경로는 호출 시점에 이미 FAnimNode 를 갱신/nil 처리해 두므로 여기서는 no-op 이다.
  StopAnimIfActive;

  { 주의: 행 번호로 든 선택은 재구성에서 <b>다른 노드로 옮겨간다</b> — 노드 하나를 펼치면 그
    아래 행이 전부 밀리기 때문이다. 그래서 재구성 전에 "어느 <b>노드</b>가 선택이었나"를
    노드에 적어 두고(capture), 새 행 번호가 정해진 뒤 되돌려 놓는다(restore).
    주의: 캡처는 반드시 FVisible 을 지우기 <b>전에</b> 해야 한다 — 지운 뒤에는 행↔노드 대응이
    사라져 무엇이 선택이었는지 알 방법이 없다. }
  { 주의: 여기서 옛 목록의 노드를 <b>건드리지 않는다</b> — 주소만 적는다. 이 재구성은 노드가 지워진 <b>뒤에도</b>
    불리므로(Nodes.Clear, 노드 삭제) 옛 목록에는 이미 해제된 노드가 섞여 있다. 거기에 선택 표시를 써 넣으면
    해제된 메모리, 흔히는 방금 만든 새 객체의 자리에 쓰게 된다. }
  var LSelected: TDictionary<Pointer, Boolean> := nil;

  { 단일 선택도 같다 — 선택은 행 번호(Row)로 들고 있어, 위쪽 노드를 펴거나 정렬·필터·노드 추가로 행이 밀리면
    <b>다른 노드</b>가 선택으로 보인다(이벤트도 없이). 노드의 주소를 적어 두었다가 새 행 번호로 되돌린다. }
  var LCurrent: Pointer := nil;
  if (Row >= 0) and (Row < FVisible.Count) then
  begin
    LCurrent := Pointer(FVisible[Row]);
  end;

  try
    if FMultiSelect then
    begin
      LSelected := TDictionary<Pointer, Boolean>.Create;
      for var I := 0 to FVisible.Count - 1 do
      begin
        if IsRowSelected(I) then
        begin
          LSelected.AddOrSetValue(Pointer(FVisible[I]), True);
        end;
      end;
    end;

    FVisible.Clear;
    for var I := 0 to FNodes.Roots.Count - 1 do
    begin
      FlattenNode(FNodes.Roots[I]);
    end;

    RowCount := FVisible.Count;

    { 주의: 끄는 중인 노드가 새 목록에 없으면(끄는 도중 앱이 Nodes.Clear·노드 삭제로 트리를 다시 짰다) 끌기를 버린다 —
      그 노드는 해제됐을 수 있고, 놓는 순간 MoveNode 가 해제된 노드의 부모를 읽는다. 주소만 견준다. }
    if (FDragNode <> nil) and (FVisible.IndexOf(FDragNode) < 0) then
    begin
      FDragNode := nil;
      FIsDragging := False;
      FDropTargetRow := -1;
    end;

    if LCurrent <> nil then
    begin
      for var I := 0 to FVisible.Count - 1 do
      begin
        if Pointer(FVisible[I]) = LCurrent then
        begin
          if Row <> I then
          begin
            Row := I;
          end;

          Break;
        end;
      end;
    end;

    if FMultiSelect then
    begin
      for var I := 0 to FVisible.Count - 1 do
      begin
        var LIsSelected := LSelected.ContainsKey(Pointer(FVisible[I]));
        FVisible[I].Selected := LIsSelected;
        SetRowSelected(I, LIsSelected);
      end;
    end;
  finally
    LSelected.Free;
  end;

  Invalidate;
end;

function TTreeList.OwnsStructure: Boolean;
begin
  Result := True;
end;

function TTreeList.MoveNode(ANode, ANewParent: TTreeListNode; AIndex: Integer): Boolean;

  { ANode 가 ACandidate 의 조상인가 — 자기 후손으로 옮기는 것을 막는 판정. }
  function IsDescendantOf(ACandidate, AAncestor: TTreeListNode): Boolean;
  begin
    Result := False;

    var LWalk := ACandidate;
    while LWalk <> nil do
    begin
      if LWalk = AAncestor then
      begin
        Exit(True);
      end;

      LWalk := LWalk.Parent;
    end;
  end;

begin
  Result := False;
  if not Assigned(ANode) then
  begin
    Exit;
  end;

  { 주의: 자기 자신·자기 후손으로는 옮길 수 없다. 허용하면 트리에서 떨어져 나온 고리가 생겨
    순회가 무한 루프에 빠지고, 소유 리스트가 노드를 두 번 해제한다. }
  if IsDescendantOf(ANewParent, ANode) then
  begin
    Exit;
  end;

  { 지금 담겨 있는 목록에서 <b>Extract</b> 로 빼낸다 — Remove 는 OwnsObjects 때문에 해제한다. }
  var LOldList: TObjectList<TTreeListNode>;
  if ANode.Parent = nil then
  begin
    LOldList := FNodes.Roots;
  end
  else
  begin
    LOldList := ANode.Parent.Children;
  end;

  if LOldList.IndexOf(ANode) < 0 then
  begin
    Exit;
  end;

  var LNewList: TObjectList<TTreeListNode>;
  if ANewParent = nil then
  begin
    LNewList := FNodes.Roots;
  end
  else
  begin
    LNewList := ANewParent.Children;
  end;

  { 같은 목록 안에서 뒤로 옮길 때는 자기 자신을 빼낸 만큼 목표 인덱스가 하나 당겨진다. }
  var LTarget := AIndex;
  if (LOldList = LNewList) and (LTarget > LOldList.IndexOf(ANode)) then
  begin
    Dec(LTarget);
  end;

  LOldList.Extract(ANode);

  if (LTarget < 0) or (LTarget > LNewList.Count) then
  begin
    LNewList.Add(ANode);
  end
  else
  begin
    LNewList.Insert(LTarget, ANode);
  end;

  { 주의: Level 은 필드다 — 옮긴 뒤 자손까지 다시 매기지 않으면 들여쓰기만 조용히 어긋난다. }
  ANode.Reparent(ANewParent);

  NodesChanged;
  Result := True;
end;

procedure TTreeList.DoNodeMoved(ANode: TTreeListNode);
begin
  if Assigned(FOnNodeMoved) then
  begin
    FOnNodeMoved(Self, ANode);
  end;
end;

function TTreeList.Selected: TTreeListNode;
begin
  Result := VisibleNode(Row);
end;

function TTreeList.SelectedNodes: TArray<TTreeListNode>;
begin
  if not FMultiSelect then
  begin
    var LNode := Selected;
    if Assigned(LNode) then
    begin
      Exit(TArray<TTreeListNode>.Create(LNode));
    end;

    Exit(nil);
  end;

  var LResult := TList<TTreeListNode>.Create;
  try
    { 진실원본은 그리드의 행 선택 집합이다 — 표시 순서대로 훑어 노드로 옮긴다.
      (SelectedRow[] 는 사용자가 고른 순서라 정렬이 보장되지 않는다.) }
    for var I := 0 to FVisible.Count - 1 do
    begin
      if IsRowSelected(I) then
      begin
        LResult.Add(FVisible[I]);
      end;
    end;

    Result := LResult.ToArray;
  finally
    LResult.Free;
  end;
end;

procedure TTreeList.SelectNode(ANode: TTreeListNode);
begin
  if not Assigned(ANode) then
  begin
    Exit;
  end;

  var LRow := FVisible.IndexOf(ANode);
  if LRow < 0 then
  begin
    Exit;
  end;

  if FMultiSelect then
  begin
    for var I := 0 to FVisible.Count - 1 do
    begin
      SetRowSelected(I, I = LRow);
      FVisible[I].Selected := I = LRow;
    end;
  end;

  Row := LRow;
  Invalidate;
end;

procedure TTreeList.SetMultiSelect(const AValue: Boolean);
begin
  if FMultiSelect = AValue then
  begin
    Exit;
  end;

  FMultiSelect := AValue;

  { 조상 그리드의 행 다중 선택을 그대로 쓴다 — 여기서 필요한 스위치를 함께 세운다.
    주의: smCell 은 goMultiSelect 를 무시하므로 smRow 가 아니면 아무 일도 일어나지 않는다. }
  if FMultiSelect then
  begin
    SelectionMode := smRow;
    Options := Options + [goMultiSelect];
  end
  else
  begin
    Options := Options - [goMultiSelect];

    for var LNode in FVisible do
    begin
      LNode.Selected := False;
    end;
  end;

  Invalidate;
end;

procedure TTreeList.SetShowCheckBoxes(const AValue: Boolean);
begin
  if FShowCheckBoxes = AValue then
  begin
    Exit;
  end;

  FShowCheckBoxes := AValue;
  Invalidate;
end;

procedure TTreeList.DoCheckClick(ANode: TTreeListNode);
begin
  if Assigned(FOnCheckClick) then
  begin
    FOnCheckClick(Self, ANode);
  end;
end;

procedure TTreeList.ToggleNodeCheck(ANode: TTreeListNode);
begin
  if not Assigned(ANode) then
  begin
    Exit;
  end;

  { 부분 체크(자식 일부만)에서 누르면 "전부 체크"로 간다 — 탐색기·설치 마법사의 통상 동작이다. }
  ANode.Checked := ANode.CheckState <> cgsChecked;

  Invalidate;
  DoCheckClick(ANode);
end;

{$REGION 'TTreeList — JSON 직렬화'}

{ 노드 하나를 JSON 객체에 쓴다(자식은 재귀). }
procedure TreeListWriteNode(ANode: TTreeListNode; ATarget: TJsonObject; AColCount: Integer);
begin
  var LCells := ATarget.A['cells'];
  for var I := 0 to AColCount - 1 do
  begin
    LCells.Add(ANode.Cells[I]);
  end;

  // 기본값은 쓰지 않는다 — JSON 이 짧아지고 필드를 늘려도 하위 호환이 쉽다.
  if ANode.ImageName <> '' then
  begin
    ATarget.S['imageName'] := ANode.ImageName;
  end;

  if ANode.ImageIndex >= 0 then
  begin
    ATarget.I['imageIndex'] := ANode.ImageIndex;
  end;

  if ANode.Expanded then
  begin
    ATarget.B['expanded'] := True;
  end;

  if ANode.Tag <> 0 then
  begin
    ATarget.L['tag'] := ANode.Tag;
  end;

  { 체크는 잎에서만 쓴다 — 부모의 Checked 는 자손 집계라 자식들로부터 그대로 복원된다. }
  if not ANode.HasChildren and ANode.Checked then
  begin
    ATarget.B['checked'] := True;
  end;

  if ANode.HasChildren then
  begin
    var LChildren := ATarget.A['children'];
    for var I := 0 to ANode.Children.Count - 1 do
    begin
      // AddObject 가 만든 객체는 배열이 소유한다 — 여기서 Free 하지 않는다.
      TreeListWriteNode(ANode.Children[I], LChildren.AddObject, AColCount);
    end;
  end;
end;

{ JSON 객체에서 노드를 만든다. AParent 가 nil 이면 루트에 추가한다. }
function TreeListReadNode(ATree: TTreeList; ASource: TJsonObject;
  AParent: TTreeListNode): TTreeListNode;
begin
  if not Assigned(ASource) then
  begin
    raise ETreeListError.Create(SRes(@STreeListJsonNodeEmpty));
  end;

  var LValues: TArray<string> := nil;
  if ASource.Contains('cells') then
  begin
    var LCells := ASource.A['cells'];
    SetLength(LValues, LCells.Count);
    for var I := 0 to LCells.Count - 1 do
    begin
      LValues[I] := LCells.S[I];
    end;
  end;

  if Assigned(AParent) then
  begin
    Result := AParent.AddChild(LValues);
  end
  else
  begin
    Result := ATree.Nodes.Add(LValues);
  end;

  Result.ImageName := ASource.S['imageName'];
  Result.Tag := NativeInt(ASource.L['tag']);
  Result.Checked := ASource.B['checked'];

  // ImageIndex 기본값은 -1(미지정)이다. 키가 없을 때 I[] 는 0 을 돌려주므로 존재 여부를
  // 먼저 본다 — 0 으로 두면 이미지 리스트를 붙이는 순간 모든 노드가 첫 아이콘이 된다.
  if ASource.Contains('imageIndex') then
  begin
    Result.ImageIndex := ASource.I['imageIndex'];
  end
  else
  begin
    Result.ImageIndex := -1;
  end;

  if ASource.Contains('children') then
  begin
    var LChildren := ASource.A['children'];
    for var I := 0 to LChildren.Count - 1 do
    begin
      TreeListReadNode(ATree, LChildren.O[I], Result);
    end;
  end;

  // 주의: Expanded 는 자식을 다 만든 <b>뒤에</b> 설정한다. 자식이 없을 때 켜면 세터가
  //   가시 목록을 재구성해도 펼칠 것이 없어 상태가 무시된다.
  Result.Expanded := ASource.B['expanded'];
end;

function TTreeList.SaveToJson: string;
begin
  var LRoot := TJsonArray.Create;
  try
    // 컬럼 수만큼 셀을 쓴다 — 노드마다 셀 배열 길이가 달라도 JSON 은 고르게 만든다.
    var LColCount := Columns.Count;
    if LColCount < 1 then
    begin
      LColCount := 1;
    end;

    for var I := 0 to FNodes.Count - 1 do
    begin
      TreeListWriteNode(FNodes[I], LRoot.AddObject, LColCount);
    end;

    Result := LRoot.ToJSON(False);   // Compact=False — 사람이 읽고 손볼 수 있게
  finally
    LRoot.Free;
  end;
end;

procedure TTreeList.LoadFromJson(const AJson: string);
var
  LValue: TJsonBaseObject;
begin
  try
    LValue := TJsonBaseObject.Parse(AJson);
  except
    on E: EJsonException do
    begin
      raise ETreeListError.Create(SRes(@STreeListJsonParseFailed, [E.Message]));
    end;
  end;

  if not Assigned(LValue) then
  begin
    raise ETreeListError.Create(SRes(@STreeListJsonParseFailedGeneric));
  end;

  try
    if not (LValue is TJsonArray) then
    begin
      raise ETreeListError.Create(SRes(@STreeListJsonRootNotArray));
    end;

    { 주의: 배치 갱신으로 감싼다. 노드마다 재flatten 하면 수천 노드에서 O(n²) 가 된다 —
      "대용량" 요구가 여기서 갈린다. }
    BeginUpdate;
    try
      FNodes.Clear;

      var LArray := TJsonArray(LValue);
      for var I := 0 to LArray.Count - 1 do
      begin
        TreeListReadNode(Self, LArray.O[I], nil);
      end;
    finally
      EndUpdate;
    end;
  finally
    LValue.Free;
  end;
end;

procedure TTreeList.SaveToFile(const AFileName: string);
begin
  TFile.WriteAllText(AFileName, SaveToJson, TEncoding.UTF8);
end;

procedure TTreeList.LoadFromFile(const AFileName: string);
begin
  if not TFile.Exists(AFileName) then
  begin
    raise ETreeListError.Create(SRes(@STreeListJsonFileNotFound, [AFileName]));
  end;

  LoadFromJson(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

{$ENDREGION}

procedure TTreeList.SetNodeExpandedDeep(ANode: TTreeListNode; AValue: Boolean);
begin
  ANode.Expanded := AValue;   // 세터가 NodesChanged 를 부르지만 BeginUpdate 중이라 no-op

  for var I := 0 to ANode.Children.Count - 1 do
  begin
    SetNodeExpandedDeep(ANode.Children[I], AValue);
  end;
end;

function TTreeList.SelectionCoversWholeRow: Boolean;
begin
  Result := FSelectionSpansRow;
end;

function TTreeList.SelectionCoversColumn(ACol: Integer): Boolean;
begin
  { 행 전체 모드면 모든 컬럼, 아니면 트리(이름) 열만 강조한다. }
  Result := FSelectionSpansRow or (ACol = FTreeColumn);
end;

procedure TTreeList.SetSelectionSpansRow(const AValue: Boolean);
begin
  if FSelectionSpansRow = AValue then
  begin
    Exit;
  end;

  FSelectionSpansRow := AValue;
  Invalidate;
end;

procedure TTreeList.SetShowTreeLines(const AValue: Boolean);
begin
  if FShowTreeLines = AValue then
  begin
    Exit;
  end;

  FShowTreeLines := AValue;
  Invalidate;
end;

procedure TTreeList.SetTreeColumn(const AValue: Integer);
begin
  if FTreeColumn = AValue then
  begin
    Exit;
  end;

  FTreeColumn := AValue;
  Invalidate;
end;

procedure TTreeList.SetUserGetRowHeight(const AValue: TGetRowHeightEvent);
begin
  FUserGetRowHeight := AValue;
end;

procedure TTreeList.StartCollapseAnim(ANode: TTreeListNode; AIndex: Integer; AExpanding: Boolean);
begin
  // 진행 중이던 애니를 안전하게 정지(콜백 없음)한 뒤 새로 시작한다(점프는 감수 — MouseDown 이
  // 애니 진행 중 화살표 재클릭을 무시하므로 사용자 재토글로는 사실상 발생하지 않지만, 방어적으로 유지).
  TAnimate.Stop(Self);

  FAnimNode := nil;

  var LBlockRow: Integer;
  var LBlockRowCount: Integer;
  ComputeAnimBlock(AIndex, LBlockRow, LBlockRowCount);

  if LBlockRowCount <= 0 then
  begin
    // 자식 행이 없다(방어적 — HasChildren 이면 정상적으로는 발생하지 않는다) — 애니메이션 없이
    // 즉시 확정한다.
    if not AExpanding then
    begin
      ANode.Expanded := False;   // 세터가 RebuildVisible 통지

      if Assigned(FOnCollapsed) then
      begin
        FOnCollapsed(Self, ANode);
      end;
    end;

    Exit;
  end;

  FAnimNode := ANode;
  FAnimBlockRow := LBlockRow;
  FAnimBlockRowCount := LBlockRowCount;
  FAnimExpanding := AExpanding;

  if AExpanding then
  begin
    FAnimProgress := 0;
  end
  else
  begin
    FAnimProgress := 1;
  end;

  // 첫 타이머 틱을 기다리지 않고 progress=0(펼침)/1(접힘) 상태를 즉시 반영한다.
  Invalidate;

  { 전역 엔진이 굴린다 — 컨트롤마다 타이머를 두지 않는다. }
  TAnimate.Run(Self, TL_ANIM_DURATION_MS, ekOutCubic,
    procedure(AEased: Single)
    begin
      if FAnimExpanding then
      begin
        FAnimProgress := AEased;
      end
      else
      begin
        FAnimProgress := 1 - AEased;
      end;

      Invalidate;
    end,
    procedure
    begin
      FinalizeCollapseAnim;
    end);
end;

procedure TTreeList.StopAnimIfActive;
begin
  if FAnimNode = nil then
  begin
    Exit;
  end;

  TAnimate.Stop(Self);

  FAnimNode := nil;
end;

procedure TTreeList.ToggleNode(ANode: TTreeListNode);
begin
  if ANode = nil then
  begin
    Exit;
  end;

  if ANode.Expanded then
  begin
    CollapseNode(ANode);
  end
  else
  begin
    ExpandNode(ANode);
  end;
end;

function TTreeList.VisibleNode(ARow: Integer): TTreeListNode;
begin
  if (ARow >= 0) and (ARow < FVisible.Count) then
  begin
    Result := FVisible[ARow];
  end
  else
  begin
    Result := nil;
  end;
end;

procedure TTreeList.WriteCell(ANode: TTreeListNode; ACol: Integer; const AText: string);
begin
  ANode.Cells[ACol] := AText;
end;

function TTreeList.UIARole: TUIARole;
begin
  // 트리 리스트는 계층 트리로 노출한다(그리드 셀은 GridItem/Value 패턴을 그대로 유지).
  Result := urTree;
end;

function TTreeList.UIAElements: TUIAElements;
begin
  // 그리드(TGrid) 셀 스냅샷을 그대로 재사용하고, 트리 컬럼 셀에만 계층 메타를 보강한다.
  // ParentId 는 그리드 규약대로 -1(플랫)로 두어 그리드 IGridProvider/셀 네비게이션 무회귀를 보장하고,
  // 트리 시맨틱은 Level 프로퍼티 + ExpandCollapse 패턴으로 노출한다(UIA 스크린리더가 행 펼침/접힘 인지).
  Result := inherited UIAElements;
  for var I := 0 to High(Result) do
  begin
    var LNode := VisibleNode(Result[I].Row);
    if LNode = nil then
    begin
      Continue;
    end;

    // 모든 컬럼 셀에 노드 깊이를 부여(UIA Level 프로퍼티).
    Result[I].Level := LNode.Level;

    // 트리 컬럼(첫 컬럼) 셀만 TreeItem 역할 + 확장 상태 + ExpandCollapse 패턴을 갖는다.
    if Result[I].Col = FTreeColumn then
    begin
      Result[I].Role := urTreeItem;
      Result[I].Expandable := LNode.HasChildren;
      Result[I].Expanded := LNode.Expanded;
      Result[I].Patterns := Result[I].Patterns + [upExpandCollapse];
    end;
  end;
end;

procedure TTreeList.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // Id 는 그리드 셀 인코딩(가시행*컬럼수 + 컬럼) — 행을 역산해 해당 가시 노드를 확장/축소한다.
  var LColCount := Columns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  var LNode := VisibleNode(AId div LColCount);
  if LNode = nil then
  begin
    Exit;
  end;

  // 진행 중인 reveal 애니가 있으면 먼저 최종 상태로 정착시킨다(KeyDown 과 동일 패턴) — 그렇지 않으면
  // ExpandNode/CollapseNode 가 FAnimProgress 를 반대쪽 끝으로 점프시켜 버린다.
  FinalizeCollapseAnim;

  if AExpand then
  begin
    ExpandNode(LNode);
  end
  else
  begin
    CollapseNode(LNode);
  end;
end;

{$ENDREGION}

{$REGION 'TTreeList (IViewTarget)'}
function TTreeList.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand in [vwExpandAll, vwCollapseAll];
end;

procedure TTreeList.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwExpandAll:
      ExpandAll;
    vwCollapseAll:
      CollapseAll;
  end;
end;
{$ENDREGION}

var
  TreeListResStrings: array[0..4] of TResStringItem;

procedure TTreeList.ListCommands(AList: TControlCommands);

  procedure Add(const AId: string; ACommand: TTreeListCommand; APlaces: TCommandPlaces);
  begin
    var Action := TTreeListAction.Create(nil);
    Action.Command := ACommand;
    var Item := AList.Add(AId, Action, APlaces);
    Item.HidesWhenOff := True;
    Item.NeedsUser := ACommand = tlDeleteNode;
  end;

begin
  Add('Expand', tlExpand, [cpMenu]);
  Add('Collapse', tlCollapse, [cpMenu]);
  Add('ExpandAll', tlExpandAll, [cpToolBar, cpMenu]);
  Add('CollapseAll', tlCollapseAll, [cpToolBar, cpMenu]);
  Add('CheckAll', tlCheckAll, [cpMenu]);
  Add('UncheckAll', tlUncheckAll, [cpMenu]);
  Add('AddNode', tlAddNode, []);
  Add('AddChild', tlAddChild, []);
  Add('DeleteNode', tlDeleteNode, []);
  Add('MoveUp', tlMoveUp, []);
  Add('MoveDown', tlMoveDown, []);
  Add('Indent', tlIndent, []);
  Add('Outdent', tlOutdent, []);
  AList.Line;
  inherited;
end;

initialization
  TreeListResStrings[0].Res := @STreeListJsonNodeEmpty; TreeListResStrings[0].Name := 'STreeListJsonNodeEmpty';
  TreeListResStrings[1].Res := @STreeListJsonParseFailed; TreeListResStrings[1].Name := 'STreeListJsonParseFailed';
  TreeListResStrings[2].Res := @STreeListJsonParseFailedGeneric; TreeListResStrings[2].Name := 'STreeListJsonParseFailedGeneric';
  TreeListResStrings[3].Res := @STreeListJsonRootNotArray; TreeListResStrings[3].Name := 'STreeListJsonRootNotArray';
  TreeListResStrings[4].Res := @STreeListJsonFileNotFound; TreeListResStrings[4].Name := 'STreeListJsonFileNotFound';
  RegisterLangStrings('Vcl.TreeList', TreeListResStrings);

finalization
  UnregisterLangStrings(TreeListResStrings);

end.
