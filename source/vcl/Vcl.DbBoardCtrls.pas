/// <summary>
///   레코드 목록을 통째로 그리는 DB 연동 컨트롤 — 트리·조직도·칸반·간트·일정표 (피벗은 Vcl.DbPivotLink).
/// </summary>
/// <remarks>
///   레코드 하나가 항목 하나(노드·상자·카드·작업·일정)다. 데이터셋이 열리거나 내용이 바뀌면 항목을 다시 만들고,
///   항목을 고르면 데이터셋이 그 레코드로 가며, 데이터셋이 움직이면 그 레코드의 항목이 골라진다.
///   <para>주의: 항목은 <b>키 값</b>으로 레코드를 찾는다(<c>KeyField</c>). 레코드 번호는 정렬·재조회 뒤에 다른
///   레코드를 가리키므로, <c>KeyField</c> 를 비워 두면 다시 만들기 전까지의 번호에 기대게 된다 — 쓰기(칸반 이동·
///   일정 끌기)를 쓸 화면이면 반드시 지정한다.</para>
///   <para>주의: <c>First</c>·<c>Last</c>·<c>Locate</c> 는 「전부 바뀌었다」로 통지되므로 그때마다 전 레코드를 다시
///   읽는다. 코드에서 레코드를 많이 오갈 때는 <c>DisableControls</c> 로 감싼다.</para>
/// </remarks>
unit Vcl.DbBoardCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Variants,
  System.Generics.Collections,
  Vcl.WinControls,
  Data.DB,
  Vcl.TreeView,
  Vcl.OrgChart,
  Vcl.Kanban,
  Vcl.Gantt,
  Vcl.Scheduler,
  System.DataBinding;
{$ENDREGION}

type
  TDbBoardBinder = class;

  /// <summary>항목 하나가 가리키는 레코드.</summary>
  TDbBoardRecord = record
    /// <summary>식별 문자열 — 키 필드 값의 글자꼴. 키가 없거나 NULL 이면 <c>#레코드번호</c>.</summary>
    Id: string;
    /// <summary>키 필드 값 원본(<c>Locate</c> 에 그대로 넘긴다). 키가 없으면 Null.</summary>
    Key: Variant;
    /// <summary>항목을 만들 때의 레코드 번호(1부터).</summary>
    RecNo: Integer;
    /// <summary>항목을 만들 때 읽은 레코드의 지문(<c>SCRecordFingerprint</c>).</summary>
    Hash: Cardinal;
  end;

  /// <summary>항목을 다시 만들라는 요청. 커서가 nil 이면 데이터셋이 닫힌 것이라 비우기만 한다.</summary>
  /// <param name="ACursor">스캔 구간이 열린 커서, 또는 nil.</param>
  TDbBoardBuildEvent = procedure(const ACursor: IDataCursor) of object;

  /// <summary>현재 레코드의 항목을 고르라는 요청.</summary>
  /// <param name="AId">현재 레코드의 식별 문자열. 레코드가 없으면 빈 문자열.</param>
  TDbBoardSelectEvent = procedure(const AId: string) of object;

  /// <summary>편집 상태에 올린 레코드에 값을 쓰는 본문.</summary>
  /// <param name="ADataSet">대상 레코드 위에서 편집 상태인 데이터셋.</param>
  TDbBoardWriteProc = reference to procedure(ADataSet: TDataSet);

  /// <summary>데이터셋 통지를 <see cref="TDbBoardBinder"/> 로 넘기는 링크.</summary>
  TDbBoardDataLink = class(TDataLink)
  strict private
    FBinder: TDbBoardBinder;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
  public
    /// <summary>링크를 만든다.</summary>
    /// <param name="ABinder">통지를 받을 바인더. 소유하지 않는다.</param>
    constructor Create(ABinder: TDbBoardBinder);
  end;

  /// <summary>
  ///   이 유닛의 컨트롤들이 함께 쓰는 데이터셋 연결 — 언제 다시 만들지, 어느 레코드가 어느 항목인지, 쓰기를 맡는다.
  /// </summary>
  /// <remarks>
  ///   조상이 저마다 달라 공통 조상을 둘 수 없으므로 컨트롤이 하나씩 들고 일을 넘긴다.
  ///   <para>주의: 다시 만들기는 <b>탐색 상태에서만</b> 한다. 편집·삽입 중에 레코드를 훑으면 커서 이동이 미완성 편집을
  ///   저장시킨다. 편집이 끝나면(<c>Post</c>·<c>Cancel</c>) 데이터셋이 다시 맞추면서 「바뀌었다」를 보내고, 그때 만든다.</para>
  ///   <para>주의: 입력 처리(마우스·키) 도중에 온 요청은 <b>처리가 끝난 뒤</b>로 미룬다. 조상의 처리기가 항목 포인터를
  ///   쥔 채 이벤트를 내므로, 그 안에서 항목을 지우면 돌아가서 해제된 항목을 읽는다.</para>
  /// </remarks>
  TDbBoardBinder = class
  strict private
    FBuildCount: Integer;
    FInputDepth: Integer;
    FItems: TDictionary<TObject, TDbBoardRecord>;
    FKeyField: string;
    FKeyIndex: Integer;
    FLink: TDbBoardDataLink;
    FOnBuild: TDbBoardBuildEvent;
    FOnSelect: TDbBoardSelectEvent;
    FOwner: TComponent;
    FPending: Boolean;
    FReading: Boolean;
    { 읽어 둔 행의 지문(행 번호 → 지문), 마지막으로 읽었을 때의 레코드 수, 편집이 막 끝났다는 표시,
      미뤄 둔 다시 읽기가 있는지 — LinkDataChanged 참조. }
    FRowHashes: TDictionary<Integer, Cardinal>;
    FLoadedCount: Integer;
    FEditEnded: Boolean;
    FQueued: Boolean;
    FSyncing: Boolean;
    function  CurrentId(ADataSet: TDataSet): string;
    function  GetDataSet: TDataSet;
    function  GetDataSource: TDataSource;
    /// <summary>데이터셋 커서를 그 레코드로 옮긴다. 키로 찾고, 키가 없으면 레코드 번호로 간다.</summary>
    function  Seek(ADataSet: TDataSet; const ARecord: TDbBoardRecord): Boolean;
    procedure QueuedRebuild;
    procedure SetDataSource(AValue: TDataSource);
    procedure SetKeyField(const AValue: string);
  public
    /// <summary>바인더를 만든다.</summary>
    /// <param name="AOwner">이 바인더를 든 컨트롤. 해제 통지와 해제 중 판정에 쓴다.</param>
    /// <param name="AOnBuild">항목을 다시 만드는 처리기.</param>
    /// <param name="AOnSelect">현재 레코드의 항목을 고르는 처리기.</param>
    constructor Create(AOwner: TComponent; AOnBuild: TDbBoardBuildEvent; AOnSelect: TDbBoardSelectEvent);
    /// <summary>링크를 끊고 해제한다. 데이터셋은 건드리지 않는다.</summary>
    destructor Destroy; override;

    /// <summary>입력 처리 구간을 연다. 이 안에서 온 다시 만들기 요청은 <see cref="EndInput"/> 까지 미뤄진다.</summary>
    procedure BeginInput;
    /// <summary>입력 처리 구간을 닫고, 미뤄 둔 다시 만들기가 있으면 한다.</summary>
    procedure EndInput;
    /// <summary>지금 레코드에 쓸 수 있는가 — 열려 있고, 수정할 수 있고, 탐색 상태다.</summary>
    /// <returns>쓸 수 있으면 True.</returns>
    function  CanWrite: Boolean;
    /// <summary>항목 ↔ 레코드 대응을 비운다. 다시 만들기 처리기가 옛 항목을 지우기 전에 부른다.</summary>
    procedure ClearRecords;
    /// <summary>항목이 가리키는 레코드를 찾는다.</summary>
    /// <param name="AItem">항목 객체.</param>
    /// <param name="ARecord">찾은 레코드.</param>
    /// <returns>이 바인더가 만든 항목이면 True.</returns>
    function  Find(AItem: TObject; out ARecord: TDbBoardRecord): Boolean;
    /// <summary>항목의 식별 문자열.</summary>
    /// <param name="AItem">항목 객체.</param>
    /// <returns>식별 문자열. 이 바인더가 만든 항목이 아니면 빈 문자열.</returns>
    function  IdOf(AItem: TObject): string;
    /// <summary>데이터셋을 그 항목의 레코드로 옮긴다. 편집 중이거나 다시 만드는 중이면 하지 않는다.</summary>
    /// <param name="AItem">사용자가 고른 항목.</param>
    /// <remarks>레코드를 찾지 못하면(그 사이 지워졌다) 항목을 다시 만든다.</remarks>
    procedure GotoRecord(AItem: TObject);
    /// <summary>링크가 「열림·닫힘」을 알릴 때 부른다.</summary>
    procedure LinkActiveChanged;
    /// <summary>링크가 「내용이 바뀌었다」를 알릴 때 부른다.</summary>
    procedure LinkDataChanged;
    /// <summary>링크가 「커서가 움직였다」를 알릴 때 부른다.</summary>
    procedure LinkScrolled;
    /// <summary>링크가 편집 상태의 변화를 알린다.</summary>
    procedure LinkEditingChanged;
    /// <summary>컨트롤의 <c>Notification</c> 에서 부른다 — 데이터 소스가 해제되면 연결을 끊는다.</summary>
    /// <param name="AComponent">해제되는 컴포넌트.</param>
    procedure SourceRemoved(AComponent: TComponent);
    /// <summary>커서를 그 행으로 옮기고 레코드 식별 정보를 읽는다.</summary>
    /// <param name="ACursor">스캔 중인 커서.</param>
    /// <param name="ARow">0부터 센 행.</param>
    /// <param name="ARecord">읽은 식별 정보.</param>
    /// <returns>그 행으로 옮겼으면 True. False 면 스캔을 그만둔다.</returns>
    function  ReadRecord(const ACursor: IDataCursor; ARow: Integer; out ARecord: TDbBoardRecord): Boolean;
    /// <summary>항목을 다시 만든다. 편집 중이면 하지 않고, 입력 처리 중이면 미룬다.</summary>
    procedure Rebuild;
    /// <summary>항목이 가리키는 레코드를 적어 둔다.</summary>
    /// <param name="AItem">방금 만든 항목.</param>
    /// <param name="ARecord">그 레코드의 식별 정보.</param>
    procedure Remember(AItem: TObject; const ARecord: TDbBoardRecord);
    /// <summary>현재 레코드의 항목을 고르게 한다.</summary>
    procedure SyncSelection;
    /// <summary>항목의 레코드를 찾아 편집 → 쓰기 → 저장한다.</summary>
    /// <param name="AItem">대상 항목.</param>
    /// <param name="AWrite">필드에 값을 쓰는 본문.</param>
    /// <returns>저장했으면 True.</returns>
    /// <exception cref="EDatabaseError">저장이 거부되면 편집을 취소한 뒤 그대로 올린다.</exception>
    /// <remarks>성공하든 실패하든 끝에 항목을 다시 만든다 — 화면이 저장된 상태를 보이게 한다.</remarks>
    function  WriteRecord(AItem: TObject; const AWrite: TDbBoardWriteProc): Boolean;

    /// <summary>항목을 다시 만든 횟수.</summary>
    property BuildCount: Integer read FBuildCount;
    /// <summary>연결된 데이터셋. 없으면 nil.</summary>
    property DataSet: TDataSet read GetDataSet;
    /// <summary>연결된 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>레코드를 식별하는 필드 이름.</summary>
    property KeyField: string read FKeyField write SetKeyField;
    /// <summary>지금 항목을 다시 만드는 중인가.</summary>
    property Reading: Boolean read FReading;
  end;

  /// <summary>레코드 하나를 노드 하나로 그리는 트리. <c>KeyField</c>·<c>ParentField</c> 로 계층을 만든다.</summary>
  /// <remarks>
  ///   부모 값이 NULL 이거나 그 키의 레코드가 없으면 뿌리가 된다. 서로를 부모로 가리키는 레코드도 뿌리로 올린다.
  ///   펼침 상태는 다시 만들어도 키로 이어진다.
  ///   <para>주의: <c>KeyField</c> 가 없으면 계층을 만들 수 없어 전부 뿌리가 되고, 선택 동기화는 레코드 번호에 기댄다.</para>
  ///   <para>주의: 노드 이름을 그 자리에서 고치거나 끌어 옮긴 것은 데이터셋에 쓰지 않는다 — 다음에 다시 만들 때 사라진다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbTreeView = class(TTreeView)
  strict private
    FAutoExpand: Boolean;
    FBinder: TDbBoardBinder;
    FCaptionField: string;
    FParentField: string;
    FSubTextField: string;
    function  AllNodes: TArray<TTreeNode>;
    procedure BuildNodes(const ACursor: IDataCursor);
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    procedure SelectId(const AId: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetKeyField(const AValue: string);
    procedure SetParentField(const AValue: string);
    procedure SetSubTextField(const AValue: string);
  protected
    procedure DblClick; override;
    procedure DoNodeSelect(ANode: TTreeNode); override;
    procedure DoNodeDrop(ADragNode: TTreeNode; ADropIndex: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>노드가 가리키는 레코드의 식별 문자열(키 값).</summary>
    /// <param name="ANode">노드.</param>
    /// <returns>키 값의 글자꼴. 데이터에서 온 노드가 아니면 빈 문자열.</returns>
    function  NodeId(ANode: TTreeNode): string;
    /// <summary>노드를 다시 만든 횟수.</summary>
    /// <returns>지금까지의 횟수.</returns>
    function  RebuildCount: Integer;
    /// <summary>데이터셋을 다시 읽어 노드를 새로 만든다.</summary>
    procedure RefreshData;
  published
    /// <summary>처음 보는 노드를 펼친 채로 만들지. 기본 True.</summary>
    property AutoExpand: Boolean read FAutoExpand write FAutoExpand default True;
    /// <summary>노드 글자가 될 필드.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>레코드를 읽어 올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>레코드를 식별하는 필드.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>부모 레코드의 키를 담은 필드.</summary>
    property ParentField: string read FParentField write SetParentField;
    /// <summary>노드의 보조 글자가 될 필드(선택).</summary>
    property SubTextField: string read FSubTextField write SetSubTextField;
  end;

  /// <summary>레코드 하나를 상자 하나로 그리는 조직도. <c>KeyField</c>·<c>ParentField</c> 로 계층을 만든다.</summary>
  /// <remarks>
  ///   계층 규칙은 <see cref="TDbTreeView"/> 와 같다.
  ///   <para>주의: <c>KeyField</c> 가 없으면 전부 최상위 상자가 되고, 선택 동기화는 레코드 번호에 기댄다.</para>
  ///   <para>주의: 접근성(UIA) 경로로 고른 상자는 데이터셋을 옮기지 않는다 — 조상이 그 길에 끼어들 자리를 주지 않는다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbOrgChart = class(TOrgChart)
  strict private
    FBinder: TDbBoardBinder;
    FCaptionField: string;
    FParentField: string;
    FSubTextField: string;
    function  AllNodes: TArray<TOrgNode>;
    procedure BuildNodes(const ACursor: IDataCursor);
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    procedure SelectId(const AId: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetKeyField(const AValue: string);
    procedure SetParentField(const AValue: string);
    procedure SetSubTextField(const AValue: string);
  protected
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>상자가 가리키는 레코드의 식별 문자열(키 값).</summary>
    /// <param name="ANode">상자.</param>
    /// <returns>키 값의 글자꼴. 데이터에서 온 상자가 아니면 빈 문자열.</returns>
    function  NodeId(ANode: TOrgNode): string;
    /// <summary>상자를 다시 만든 횟수.</summary>
    /// <returns>지금까지의 횟수.</returns>
    function  RebuildCount: Integer;
    /// <summary>데이터셋을 다시 읽어 상자를 새로 만든다.</summary>
    procedure RefreshData;
  published
    /// <summary>상자의 이름이 될 필드.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>레코드를 읽어 올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>레코드를 식별하는 필드.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>부모 레코드의 키를 담은 필드.</summary>
    property ParentField: string read FParentField write SetParentField;
    /// <summary>이름 아래 작은 글자(직책 등)가 될 필드(선택).</summary>
    property SubTextField: string read FSubTextField write SetSubTextField;
  end;

  /// <summary>레코드 하나를 카드 하나로 그리는 칸반. <c>StatusField</c> 값이 카드가 놓일 열을 정한다.</summary>
  /// <remarks>
  ///   열은 <see cref="TKanbanColumn.Key"/> 로 맞춘다. 키를 비워 둔 열은 머리글(<c>Caption</c>)로 맞춘다.
  ///   대소문자는 가리지 않는다. 카드를 다른 열로 끌면 그 열의 키(없으면 머리글)를 <c>StatusField</c> 에 쓰고 저장한다.
  ///   <para>주의: 어느 열과도 맞지 않는 상태 값의 레코드는 <b>카드가 없다</b>. <see cref="AutoColumns"/> 를 켜면
  ///   그런 값마다 열을 만들어 붙인다.</para>
  ///   <para>주의: 열 안의 카드 순서는 데이터셋 순서다. 같은 열 안에서 자리를 바꾼 것은 저장할 곳이 없어 다음에 다시
  ///   만들 때 데이터셋 순서로 돌아간다.</para>
  ///   <para>주의: 다시 만들 때 카드를 전부 지우고 새로 놓으므로 <c>OnCardRemoved</c> 가 카드마다 온다 —
  ///   「사용자가 지웠다」가 아니다. <see cref="IsRebuilding"/> 으로 가른다.</para>
  ///   <para>주의: 카드 추가·삭제·제목 고치기는 데이터셋에 쓰지 않으므로 기본값을 꺼 두었다. 켜려면
  ///   <c>OnAddRequest</c>·<c>OnDeleteRequest</c>·<c>OnEditRequest</c> 에서 데이터셋을 직접 고친다.</para>
  ///   <para>주의: <c>KeyField</c> 가 없으면 카드는 다시 만든 시점의 레코드 번호로 레코드를 찾는다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbKanban = class(TKanban)
  strict private
    FAutoColumns: Boolean;
    FBinder: TDbBoardBinder;
    FCaptionField: string;
    FLaneField: string;
    FStatusField: string;
    FTextField: string;
    procedure BuildCards(const ACursor: IDataCursor);
    function  ColumnOfStatus(const AStatus: string): TKanbanColumn;
    function  FindCardById(const AId: string): TKanbanCard;
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    function  MoveNeedsWrite(const AInfo: TKanbanMoveInfo): Boolean;
    procedure SelectId(const AId: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetKeyField(const AValue: string);
    procedure SetLaneField(const AValue: string);
    procedure SetStatusField(const AValue: string);
    procedure SetTextField(const AValue: string);
  protected
    procedure DblClick; override;
    procedure DoCardClick(ACard: TKanbanCard); override;
    procedure DoCardMoved(const AInfo: TKanbanMoveInfo); override;
    function  DoCardMoving(const AInfo: TKanbanMoveInfo): Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>열이 뜻하는 상태 값 — 열의 키, 키가 비었으면 머리글.</summary>
    /// <param name="AColumn">열.</param>
    /// <returns><c>StatusField</c> 와 견주고, 카드를 옮겼을 때 쓰는 값.</returns>
    function  ColumnStatus(AColumn: TKanbanColumn): string;
    /// <summary>지금 카드를 다시 만드는 중인가. <c>OnCardRemoved</c> 에서 사용자 삭제와 가를 때 본다.</summary>
    /// <returns>다시 만드는 중이면 True.</returns>
    function  IsRebuilding: Boolean;
    /// <summary>카드를 다시 만든 횟수.</summary>
    /// <returns>지금까지의 횟수.</returns>
    function  RebuildCount: Integer;
    /// <summary>데이터셋을 다시 읽어 카드를 새로 놓는다.</summary>
    procedure RefreshData;
  published
    /// <summary>열과 맞지 않는 상태 값을 만나면 그 값으로 열을 만들어 붙일지. 기본 False.</summary>
    property AutoColumns: Boolean read FAutoColumns write FAutoColumns default False;
    /// <summary>카드 제목이 될 필드.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>레코드를 읽어 올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>레코드를 식별하는 필드. 카드의 <c>Key</c> 에도 이 값이 들어간다.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>카드가 놓일 레인의 키를 담은 필드(선택). 레인을 옮기면 이 필드에 쓴다.</summary>
    property LaneField: string read FLaneField write SetLaneField;
    /// <summary>카드가 놓일 열을 정하는 필드. 카드를 다른 열로 옮기면 이 필드에 쓴다.</summary>
    property StatusField: string read FStatusField write SetStatusField;
    /// <summary>카드 본문(제목 아래 작은 글자)이 될 필드(선택).</summary>
    property TextField: string read FTextField write SetTextField;

    /// <summary>Delete 키로 카드를 지울 수 있는지. 데이터셋에 쓰지 않으므로 기본 False.</summary>
    property AllowCardDelete default False;
    /// <summary>카드 제목을 그 자리에서 고칠 수 있는지. 데이터셋에 쓰지 않으므로 기본 False.</summary>
    property AllowCardEdit default False;
    /// <summary>카드에 그릴 단추. 데이터셋에 쓰지 않으므로 기본은 없음.</summary>
    property CardButtons default [];
    /// <summary>열 머리글에 카드 추가 단추를 그릴지. 데이터셋에 쓰지 않으므로 기본 False.</summary>
    property ShowAddButton default False;
  end;

  /// <summary>레코드 하나를 작업 한 줄로 그리는 간트.</summary>
  /// <remarks>
  ///   작업 순서는 데이터셋 순서다. 시작이 NULL 이면 끝 날짜를, 둘 다 NULL 이면 오늘을 쓴다 — 줄 수가 레코드 수와
  ///   같아야 줄과 레코드가 어긋나지 않는다.
  ///   <para><c>DependsOnField</c> 에는 선행 작업 레코드의 <b>키 값</b>을 넣는다. <c>KeyField</c> 가 없으면
  ///   레코드 번호(1부터)로 읽는다.</para>
  ///   <para>주의: 조상에 막대를 끄는 동작이 없어 <b>읽기 전용</b>이다.</para>
  ///   <para>주의: <c>OnTaskClick</c> 은 데이터셋이 그 레코드로 가기 <b>전에</b> 온다 — 조상이 이벤트를 직접 쏘아
  ///   끼어들 수 없다. 처리기에서는 넘어온 작업을 쓴다.</para>
  ///   <para>주의: <c>KeyField</c> 가 없으면 선택 동기화는 레코드 번호에 기댄다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbGantt = class(TGantt)
  strict private
    FBinder: TDbBoardBinder;
    FCaptionField: string;
    FDependsOnField: string;
    FFinishField: string;
    FProgressField: string;
    FProgressPercent: Boolean;
    FStartField: string;
    procedure BuildTasks(const ACursor: IDataCursor);
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    procedure SelectId(const AId: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDependsOnField(const AValue: string);
    procedure SetFinishField(const AValue: string);
    procedure SetKeyField(const AValue: string);
    procedure SetProgressField(const AValue: string);
    procedure SetProgressPercent(AValue: Boolean);
    procedure SetStartField(const AValue: string);
  protected
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure DoTaskChanged(ATask: TGanttTask); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>작업을 다시 만든 횟수.</summary>
    /// <returns>지금까지의 횟수.</returns>
    function  RebuildCount: Integer;
    /// <summary>데이터셋을 다시 읽어 작업을 새로 만든다.</summary>
    procedure RefreshData;
    /// <summary>작업이 가리키는 레코드의 식별 문자열(키 값).</summary>
    /// <param name="ATask">작업.</param>
    /// <returns>키 값의 글자꼴. 데이터에서 온 작업이 아니면 빈 문자열.</returns>
    function  TaskId(ATask: TGanttTask): string;
  published
    /// <summary>작업 이름이 될 필드.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>레코드를 읽어 올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>선행 작업 레코드의 키를 담은 필드(선택).</summary>
    property DependsOnField: string read FDependsOnField write SetDependsOnField;
    /// <summary>끝 날짜 필드. NULL 이면 시작과 같게 둔다.</summary>
    property FinishField: string read FFinishField write SetFinishField;
    /// <summary>레코드를 식별하는 필드.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>진행률 필드(선택).</summary>
    property ProgressField: string read FProgressField write SetProgressField;
    /// <summary>진행률 필드가 0~100 인지. False(기본)면 0~1 로 읽는다.</summary>
    property ProgressPercent: Boolean read FProgressPercent write SetProgressPercent default False;
    /// <summary>시작 날짜 필드.</summary>
    property StartField: string read FStartField write SetStartField;
  end;

  /// <summary>레코드 하나를 일정 하나로 그리는 일정표.</summary>
  /// <remarks>
  ///   시작이 NULL 인 레코드는 일정을 만들지 않는다(달력에 놓을 자리가 없다). 끝이 NULL 이면 시작과 같게 둔다.
  ///   일정을 끌어 옮기거나 길이를 바꾸면 <c>StartField</c>·<c>FinishField</c> 에 쓰고 저장한다.
  ///   <para>주의: 일정을 누르면 데이터셋이 그 레코드로 가지만, <b>데이터셋이 움직여도 일정이 골라지지는 않는다</b> —
  ///   조상의 <c>SelectedEvent</c> 에 세터가 없다.</para>
  ///   <para>주의: <c>OnEventClick</c>·<c>OnEventChanged</c> 는 데이터셋이 움직이거나 저장되기 <b>전에</b> 온다 —
  ///   조상이 이벤트를 직접 쏘아 끼어들 수 없다.</para>
  ///   <para>주의: <c>KeyField</c> 가 없으면 일정은 다시 만든 시점의 레코드 번호로 레코드를 찾는다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbScheduler = class(TScheduler)
  strict private
    FAllDayField: string;
    FBinder: TDbBoardBinder;
    FCaptionField: string;
    FFinishField: string;
    FPressed: TSchedulerEvent;
    FPressedFinish: TDateTime;
    FPressedStart: TDateTime;
    FResourceField: string;
    FStartField: string;
    procedure BuildEvents(const ACursor: IDataCursor);
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    function  HasEvent(AEvent: TSchedulerEvent): Boolean;
    procedure SelectId(const AId: string);
    procedure SetAllDayField(const AValue: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetFinishField(const AValue: string);
    procedure SetKeyField(const AValue: string);
    procedure SetResourceField(const AValue: string);
    procedure SetStartField(const AValue: string);
  protected
    /// <summary>
    ///   데이터 소스가 있으면 일정을 <c>.dfm</c> 에 쓰지 않는다 — 일정은 레코드에서 다시 만들어진다.
    /// </summary>
    /// <remarks>
    ///   주의: 디자이너에서 데이터셋이 열려 있으면 <c>Events</c> 가 레코드로 차 있다. 그것을 쓰면 폼을 열 때마다
    ///   같은 일정이 .dfm 에서 한 번, 데이터셋에서 한 번 들어온다.
    /// </remarks>
    /// <returns>쓸 것이면 True.</returns>
    function  IsEventsStored: Boolean; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>일정이 가리키는 레코드의 식별 문자열(키 값).</summary>
    /// <param name="AEvent">일정.</param>
    /// <returns>키 값의 글자꼴. 데이터에서 온 일정이 아니면 빈 문자열.</returns>
    function  EventId(AEvent: TSchedulerEvent): string;
    /// <summary>일정의 지금 시작·끝을 그 레코드에 쓰고 저장한다. 끌기가 끝나면 스스로 부른다.</summary>
    /// <param name="AEvent">코드로 시각을 바꾼 일정.</param>
    /// <returns>저장했으면 True. 쓸 수 없는 데이터셋이면 False 이고 일정은 저장된 값으로 돌아간다.</returns>
    /// <exception cref="EDatabaseError">저장이 거부되면 편집을 취소하고 일정을 되돌린 뒤 그대로 올린다.</exception>
    function  PostEvent(AEvent: TSchedulerEvent): Boolean;
    /// <summary>일정을 다시 만든 횟수.</summary>
    /// <returns>지금까지의 횟수.</returns>
    function  RebuildCount: Integer;
    /// <summary>데이터셋을 다시 읽어 일정을 새로 만든다.</summary>
    procedure RefreshData;
  published
    /// <summary>종일 일정 여부를 담은 불리언 필드(선택).</summary>
    property AllDayField: string read FAllDayField write SetAllDayField;
    /// <summary>일정 제목이 될 필드.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>레코드를 읽어 올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>끝 시각 필드. 일정의 길이를 바꾸면 이 필드에 쓴다.</summary>
    property FinishField: string read FFinishField write SetFinishField;
    /// <summary>레코드를 식별하는 필드.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>일정 주인의 <c>Resources</c> 인덱스를 담은 정수 필드(선택).</summary>
    property ResourceField: string read FResourceField write SetResourceField;
    /// <summary>시작 시각 필드. 일정을 옮기면 이 필드에 쓴다.</summary>
    property StartField: string read FStartField write SetStartField;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.DataSetBinding;
{$ENDREGION}

{$REGION 'cursor helpers'}

const
  { 키가 없는 레코드의 식별 문자열 머리 — 뒤에 레코드 번호가 붙는다. }
  CRecNoPrefix = '#';

{ 현재 행의 표시 글자. 필드가 없으면 빈 문자열. }
function CursorText(const ACursor: IDataCursor; AIndex: Integer): string;
begin
  if AIndex < 0 then
  begin
    Exit('');
  end;

  Result := ACursor.GetAsString(AIndex);
end;

{ 현재 행의 저장 값을 글자로. 표시 서식(DisplayFormat·OnGetText)을 거치지 않아야 키·상태 값끼리 견줄 수 있다. }
function CursorRaw(const ACursor: IDataCursor; AIndex: Integer): string;
begin
  if AIndex < 0 then
  begin
    Exit('');
  end;

  Result := VarToStr(ACursor.GetValue(AIndex));
end;

function CursorDate(const ACursor: IDataCursor; AIndex: Integer; out AValue: TDateTime): Boolean;
begin
  AValue := 0;
  if (AIndex < 0) or ACursor.IsNull(AIndex) then
  begin
    Exit(False);
  end;

  try
    AValue := VarToDateTime(ACursor.GetValue(AIndex));
    Result := True;
  except
    on EVariantError do
    begin
      Result := False;
    end;
    on EConvertError do
    begin
      Result := False;
    end;
  end;
end;

function CursorFloat(const ACursor: IDataCursor; AIndex: Integer; out AValue: Double): Boolean;
begin
  AValue := 0;
  if (AIndex < 0) or ACursor.IsNull(AIndex) then
  begin
    Exit(False);
  end;

  AValue := ACursor.GetAsFloat(AIndex);
  Result := True;
end;

function CursorBool(const ACursor: IDataCursor; AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or ACursor.IsNull(AIndex) then
  begin
    Exit(False);
  end;

  try
    Result := ACursor.GetValue(AIndex);
  except
    on EVariantError do
    begin
      Result := False;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'hierarchy'}

type
  TDbHierRow = record
    Rec: TDbBoardRecord;
    ParentId: string;
    Caption: string;
    SubText: string;
  end;

  { 항목 하나를 만든다. AParent 는 부모 항목(뿌리면 nil), ARow 는 행 배열의 인덱스. }
  TDbHierAddFunc = reference to function(AParent: TObject; ARow: Integer): TObject;

function SCDbReadHierarchy(ABinder: TDbBoardBinder; const ACursor: IDataCursor;
  const AParentField, ACaptionField, ASubTextField: string): TArray<TDbHierRow>;
begin
  var LParentIdx := ACursor.IndexOfField(AParentField);
  var LCaptionIdx := ACursor.IndexOfField(ACaptionField);
  var LSubIdx := ACursor.IndexOfField(ASubTextField);

  var LCount := ACursor.RecordCount;
  if LCount < 0 then
  begin
    LCount := 0;
  end;

  SetLength(Result, LCount);
  var LUsed := 0;
  for var LRow := 0 to LCount - 1 do
  begin
    if not ABinder.ReadRecord(ACursor, LRow, Result[LUsed].Rec) then
    begin
      Break;
    end;

    Result[LUsed].ParentId := CursorRaw(ACursor, LParentIdx);
    Result[LUsed].Caption := CursorText(ACursor, LCaptionIdx);
    Result[LUsed].SubText := CursorText(ACursor, LSubIdx);
    Inc(LUsed);
  end;

  SetLength(Result, LUsed);
end;

{ 부모가 먼저 만들어지도록 너비 우선으로 항목을 만든다. 형제 순서는 데이터셋 순서다.
  주의: 재귀하지 않는다 — 깊은 사슬에서도 스택이 넘치지 않는다.
  주의: 뿌리에서 닿지 않는 레코드(서로를 부모로 가리키는 고리)는 뿌리로 올린다. 버리면 레코드가 화면에서 사라진다. }
procedure SCDbBuildHierarchy(const ARows: TArray<TDbHierRow>; const AAdd: TDbHierAddFunc);
begin
  var LCount := Length(ARows);
  if LCount = 0 then
  begin
    Exit;
  end;

  var LFirstChild: TArray<Integer>;
  var LLastChild: TArray<Integer>;
  var LNextSibling: TArray<Integer>;
  var LBuilt: TArray<Boolean>;
  var LItems: TArray<TObject>;
  SetLength(LFirstChild, LCount);
  SetLength(LLastChild, LCount);
  SetLength(LNextSibling, LCount);
  SetLength(LBuilt, LCount);
  SetLength(LItems, LCount);

  var LIndexOfId := TDictionary<string, Integer>.Create;
  var LSeeds := TList<Integer>.Create;
  var LQueue := TList<Integer>.Create;
  var LParents := TList<Integer>.Create;
  try
    for var I := 0 to LCount - 1 do
    begin
      LFirstChild[I] := -1;
      LLastChild[I] := -1;
      LNextSibling[I] := -1;
      LIndexOfId.AddOrSetValue(ARows[I].Rec.Id, I);
    end;

    for var I := 0 to LCount - 1 do
    begin
      var LParent := -1;
      if (ARows[I].ParentId = '') or not LIndexOfId.TryGetValue(ARows[I].ParentId, LParent) or (LParent = I) then
      begin
        LSeeds.Add(I);
        Continue;
      end;

      if LLastChild[LParent] < 0 then
      begin
        LFirstChild[LParent] := I;
      end
      else
      begin
        LNextSibling[LLastChild[LParent]] := I;
      end;

      LLastChild[LParent] := I;
    end;

    { 고리에 갇힌 레코드가 뒤에서 뿌리로 올라오게 전체를 한 번 더 씨앗으로 넣는다(이미 만든 것은 건너뛴다). }
    for var I := 0 to LCount - 1 do
    begin
      LSeeds.Add(I);
    end;

    for var LSeed in LSeeds do
    begin
      if LBuilt[LSeed] then
      begin
        Continue;
      end;

      LQueue.Clear;
      LParents.Clear;
      LBuilt[LSeed] := True;
      LQueue.Add(LSeed);
      LParents.Add(-1);

      var LHead := 0;
      while LHead < LQueue.Count do
      begin
        var LIndex := LQueue[LHead];
        var LParentItem: TObject := nil;
        if LParents[LHead] >= 0 then
        begin
          LParentItem := LItems[LParents[LHead]];
        end;

        Inc(LHead);
        LItems[LIndex] := AAdd(LParentItem, LIndex);

        var LChild := LFirstChild[LIndex];
        while LChild >= 0 do
        begin
          if not LBuilt[LChild] then
          begin
            LBuilt[LChild] := True;
            LQueue.Add(LChild);
            LParents.Add(LIndex);
          end;

          LChild := LNextSibling[LChild];
        end;
      end;
    end;
  finally
    LParents.Free;
    LQueue.Free;
    LSeeds.Free;
    LIndexOfId.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TDbBoardDataLink'}

constructor TDbBoardDataLink.Create(ABinder: TDbBoardBinder);
begin
  inherited Create;

  FBinder := ABinder;
end;

procedure TDbBoardDataLink.ActiveChanged;
begin
  FBinder.LinkActiveChanged;
end;

procedure TDbBoardDataLink.DataSetChanged;
begin
  { 주의: 읽기 스캔이 끝나며 나가는 EnableControls 의 메아리다 — 내용은 그대로다. 이것을 믿으면 다시 만들기가
    스캔을 부르고 스캔이 다시 만들기를 불러 끝나지 않는다. }
  if SCIsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FBinder.LinkDataChanged;
end;

procedure TDbBoardDataLink.DataSetScrolled(ADistance: Integer);
begin
  { 조상은 스크롤을 DataSetChanged 로 넘긴다 — 커서만 움직였으니 선택만 맞추면 된다. }
  FBinder.LinkScrolled;
end;

procedure TDbBoardDataLink.EditingChanged;
begin
  FBinder.LinkEditingChanged;
end;

procedure TDbBoardDataLink.LayoutChanged;
begin
  FBinder.LinkDataChanged;
end;

procedure TDbBoardDataLink.RecordChanged(AField: TField);
begin
  { 편집 중의 필드 변화는 Rebuild 가 걸러 낸다. 탐색 상태에서 오는 것(레코드 하나만 새로 읽힌 경우)만 반영된다. }
  FBinder.LinkDataChanged;
end;

{$ENDREGION}

{$REGION 'TDbBoardBinder'}

constructor TDbBoardBinder.Create(AOwner: TComponent; AOnBuild: TDbBoardBuildEvent;
  AOnSelect: TDbBoardSelectEvent);
begin
  inherited Create;
  FRowHashes := TDictionary<Integer, Cardinal>.Create;

  FOwner := AOwner;
  FOnBuild := AOnBuild;
  FOnSelect := AOnSelect;
  FKeyIndex := -1;
  FItems := TDictionary<TObject, TDbBoardRecord>.Create;
  FLink := TDbBoardDataLink.Create(Self);
end;

destructor TDbBoardBinder.Destroy;
begin
  // 미뤄 둔 다시 읽기가 사라진 바인더로 돌아오지 않게 거둔다.
  TThread.RemoveQueuedEvents(QueuedRebuild);
  FreeAndNil(FRowHashes);
  FreeAndNil(FLink);
  FreeAndNil(FItems);

  inherited;
end;

procedure TDbBoardBinder.BeginInput;
begin
  Inc(FInputDepth);
end;

procedure TDbBoardBinder.EndInput;
begin
  if FInputDepth > 0 then
  begin
    Dec(FInputDepth);
  end;

  if (FInputDepth = 0) and FPending then
  begin
    FPending := False;
    Rebuild;
  end;
end;

function TDbBoardBinder.CanWrite: Boolean;
begin
  var LDs := GetDataSet;
  Result := not FReading and FLink.Active and (LDs <> nil) and LDs.Active and LDs.CanModify and
    (LDs.State = dsBrowse);
end;

procedure TDbBoardBinder.ClearRecords;
begin
  FItems.Clear;
end;

function TDbBoardBinder.CurrentId(ADataSet: TDataSet): string;
begin
  Result := '';

  if FKeyField <> '' then
  begin
    var LKeyField := ADataSet.FindField(FKeyField);
    if (LKeyField <> nil) and not LKeyField.IsNull then
    begin
      Result := VarToStr(LKeyField.Value);
    end;
  end;

  if Result = '' then
  begin
    Result := CRecNoPrefix + IntToStr(ADataSet.RecNo);
  end;
end;

function TDbBoardBinder.Find(AItem: TObject; out ARecord: TDbBoardRecord): Boolean;
begin
  Result := (AItem <> nil) and FItems.TryGetValue(AItem, ARecord);
end;

function TDbBoardBinder.GetDataSet: TDataSet;
begin
  Result := FLink.DataSet;
end;

function TDbBoardBinder.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

procedure TDbBoardBinder.GotoRecord(AItem: TObject);
begin
  var LRecord: TDbBoardRecord;
  if FReading or FSyncing or not Find(AItem, LRecord) then
  begin
    Exit;
  end;

  { 주의: 편집·삽입 중에는 옮기지 않는다 — 커서 이동이 미완성 편집을 저장시킨다. }
  var LDs := GetDataSet;
  if not FLink.Active or (LDs = nil) or not LDs.Active or (LDs.State <> dsBrowse) then
  begin
    Exit;
  end;

  var LFound: Boolean;
  FSyncing := True;
  try
    LFound := Seek(LDs, LRecord);
  finally
    FSyncing := False;
  end;

  if not LFound then
  begin
    Rebuild;
  end;
end;

function TDbBoardBinder.IdOf(AItem: TObject): string;
begin
  var LRecord: TDbBoardRecord;
  if Find(AItem, LRecord) then
  begin
    Result := LRecord.Id;
  end
  else
  begin
    Result := '';
  end;
end;

procedure TDbBoardBinder.LinkActiveChanged;
begin
  Rebuild;
end;

procedure TDbBoardBinder.LinkDataChanged;
begin
  { 내가 훑거나(FReading) 내가 옮기고 저장하는(FSyncing) 동안의 통지는 내 것이다 — 뒤처리는 그 자리에서 한다. }
  if FReading or FSyncing then
  begin
    Exit;
  end;

  { 주의: 내용이 바뀐 것과 커서만 옮겨진 것(First·Last·Locate)이 같은 통지로 온다. 가리는 법 —
    레코드 수가 달라졌거나 편집이 막 끝났으면 내용이 바뀐 것이다. 그 밖에는 <b>지금 놓인 레코드의 지문</b>을
    그 자리에서 읽어 둔 지문과 견준다(커서를 옮기지 않고 볼 수 있다). 같으면 커서만 옮겨진 것으로 보고
    선택만 지금 맞춘 뒤 다시 읽기는 메시지 루프로 미뤄 한 번으로 합친다 — 앱이 연달아 옮겨 다녀도 옮길 때마다
    전 레코드를 읽지 않는다. 다르면(다시 정렬·다시 조회) 곧바로 다시 읽는다.
    미뤄 둔 다시 읽기는 생략하지 않는다 — 지금 놓인 레코드는 그대로인데 다른 레코드만 달라진 경우를 그것이 맞춘다. }
  var LDs := GetDataSet;
  var LEditEnded := FEditEnded;
  FEditEnded := False;

  var LOnlyMoved := False;
  if not LEditEnded and FLink.Active and (LDs <> nil) and LDs.Active and (LDs.State = dsBrowse) and
     (LDs.RecordCount = FLoadedCount) then
  begin
    var LKnown: Cardinal;
    LOnlyMoved := FRowHashes.TryGetValue(SCCurrentRow(LDs), LKnown) and (LKnown = SCRecordFingerprint(LDs));
  end;

  if not LOnlyMoved then
  begin
    Rebuild;

    Exit;
  end;

  if not FQueued then
  begin
    FQueued := True;
    TThread.ForceQueue(nil, QueuedRebuild);
  end;

  SyncSelection;
end;

procedure TDbBoardBinder.QueuedRebuild;
begin
  FQueued := False;
  Rebuild;
end;

procedure TDbBoardBinder.LinkEditingChanged;
begin
  // 편집이 끝났다(Post·Cancel) — 곧이어 오는 「바뀌었다」는 내용이 바뀐 것이다.
  if not FLink.Editing then
  begin
    FEditEnded := True;
  end;
end;

procedure TDbBoardBinder.LinkScrolled;
begin
  if FReading or FSyncing then
  begin
    Exit;
  end;

  SyncSelection;
end;

function TDbBoardBinder.ReadRecord(const ACursor: IDataCursor; ARow: Integer;
  out ARecord: TDbBoardRecord): Boolean;
begin
  ARecord.Id := '';
  ARecord.Key := Null;
  ARecord.RecNo := ARow + 1;

  ACursor.MoveTo(ARow);
  if ACursor.RecNo <> ARow then
  begin
    Exit(False);
  end;

  // 그 자리의 지문을 적어 둔다 — LinkDataChanged 와 Seek 가 「아직 그 레코드인가」를 본다.
  ARecord.Hash := SCRecordFingerprint(GetDataSet);
  FRowHashes.AddOrSetValue(ARow, ARecord.Hash);

  if (FKeyIndex >= 0) and not ACursor.IsNull(FKeyIndex) then
  begin
    ARecord.Key := ACursor.GetValue(FKeyIndex);
    ARecord.Id := VarToStr(ARecord.Key);
  end;

  { 키가 없거나 비었으면 레코드 번호로 가른다 — 빈 식별 문자열은 「레코드 없음」과 구별되지 않는다. }
  if ARecord.Id = '' then
  begin
    ARecord.Key := Null;
    ARecord.Id := CRecNoPrefix + IntToStr(ARecord.RecNo);
  end;

  Result := True;
end;

procedure TDbBoardBinder.Rebuild;
begin
  if (csDestroying in FOwner.ComponentState) or FReading then
  begin
    Exit;
  end;

  if FInputDepth > 0 then
  begin
    FPending := True;
    Exit;
  end;

  var LDs := GetDataSet;
  var LActive := FLink.Active and (LDs <> nil) and LDs.Active;

  { 주의: 편집·삽입 중에는 만들지 않는다. Post·Cancel 은 상태를 탐색으로 돌린 뒤 반드시 다시 맞추며
    「바뀌었다」를 보내므로 그때 만든다. 상태가 바뀌는 순간(EditingChanged)에 훑으면 저장이 아직 끝나지 않은
    데이터셋의 커서를 옮기게 된다. }
  if LActive and (LDs.State <> dsBrowse) then
  begin
    Exit;
  end;

  FReading := True;
  try
    Inc(FBuildCount);
    FKeyIndex := -1;
    FRowHashes.Clear;

    if LActive then
    begin
      // 전 레코드를 한 번에 보인다 — 나눠 가져오는 데이터셋이면 남은 행을 마저 가져온 뒤에 읽는다.
      SCFetchAllRows(LDs);

      var LCursor: IDataCursor := TDataSetCursor.Create(LDs);
      if FKeyField <> '' then
      begin
        FKeyIndex := LCursor.IndexOfField(FKeyField);
      end;

      LCursor.BeginScan;
      try
        FOnBuild(LCursor);
      finally
        LCursor.EndScan;
      end;
    end
    else
    begin
      FOnBuild(nil);
    end;
  finally
    FReading := False;
  end;

  FLoadedCount := -1;
  if LActive then
  begin
    FLoadedCount := LDs.RecordCount;
  end;

  SyncSelection;
end;

procedure TDbBoardBinder.Remember(AItem: TObject; const ARecord: TDbBoardRecord);
begin
  FItems.AddOrSetValue(AItem, ARecord);
end;

function TDbBoardBinder.Seek(ADataSet: TDataSet; const ARecord: TDbBoardRecord): Boolean;
begin
  var LKeyField: TField := nil;
  if (FKeyField <> '') and not VarIsNull(ARecord.Key) then
  begin
    LKeyField := ADataSet.FindField(FKeyField);
  end;

  try
    if LKeyField = nil then
    begin
      { 주의: 키가 없으면 만들 때의 레코드 번호뿐이다 — 그 뒤로 순서가 달라졌으면 다른 레코드다.
        그래서 옮긴 뒤에 지문을 견준다. 다르면 그 자리에 다른 레코드가 와 있는 것이므로 실패로 답한다 —
        엉뚱한 레코드에 쓰느니 쓰지 않는다. }
      if ADataSet.RecNo <> ARecord.RecNo then
      begin
        ADataSet.RecNo := ARecord.RecNo;
      end;

      Exit((ADataSet.RecNo = ARecord.RecNo) and (SCRecordFingerprint(ADataSet) = ARecord.Hash));
    end;

    { 이미 그 레코드 위면 움직이지 않는다. 아니면 키로 찾고, 찾은 것이 정말 그 키인지 확인한다. }
    if not ADataSet.IsEmpty and (VarToStr(LKeyField.Value) = ARecord.Id) then
    begin
      Exit(True);
    end;

    Result := ADataSet.Locate(FKeyField, ARecord.Key, []) and (VarToStr(LKeyField.Value) = ARecord.Id);
  except
    on EDatabaseError do
    begin
      Result := False;
    end;
    on EVariantError do
    begin
      Result := False;
    end;
  end;
end;

procedure TDbBoardBinder.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(FOwner);
  end;
end;

procedure TDbBoardBinder.SetKeyField(const AValue: string);
begin
  if FKeyField = AValue then
  begin
    Exit;
  end;

  FKeyField := AValue;
  Rebuild;
end;

procedure TDbBoardBinder.SourceRemoved(AComponent: TComponent);
begin
  if (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    SetDataSource(nil);
  end;
end;

procedure TDbBoardBinder.SyncSelection;
begin
  if (csDestroying in FOwner.ComponentState) or FReading or FSyncing then
  begin
    Exit;
  end;

  var LId := '';
  var LDs := GetDataSet;
  if FLink.Active and (LDs <> nil) and LDs.Active then
  begin
    { 편집·삽입 중의 레코드는 아직 자리가 없다 — 선택을 그대로 둔다. }
    if LDs.State <> dsBrowse then
    begin
      Exit;
    end;

    if not LDs.IsEmpty then
    begin
      LId := CurrentId(LDs);
    end;
  end;

  { 컨트롤이 선택을 바꾸며 내는 통지가 데이터셋을 다시 옮기지 않게 막는다. }
  FSyncing := True;
  try
    FOnSelect(LId);
  finally
    FSyncing := False;
  end;
end;

function TDbBoardBinder.WriteRecord(AItem: TObject; const AWrite: TDbBoardWriteProc): Boolean;
begin
  Result := False;

  var LRecord: TDbBoardRecord;
  if not CanWrite or not Find(AItem, LRecord) then
  begin
    Rebuild;
    Exit;
  end;

  var LDs := GetDataSet;

  { 내 Locate·Post 가 내는 통지로 중간에 다시 만들지 않는다 — 끝에 한 번만 만든다. }
  FSyncing := True;
  try
    try
      if Seek(LDs, LRecord) then
      begin
        LDs.Edit;
        AWrite(LDs);
        LDs.Post;
        Result := True;
      end;
    except
      if LDs.State in [dsEdit, dsInsert] then
      begin
        LDs.Cancel;
      end;

      raise;
    end;
  finally
    FSyncing := False;
    Rebuild;
  end;
end;

{$ENDREGION}

{$REGION 'TDbTreeView'}

constructor TDbTreeView.Create(AOwner: TComponent);
begin
  inherited;

  FAutoExpand := True;
  FBinder := TDbBoardBinder.Create(Self, BuildNodes, SelectId);
end;

destructor TDbTreeView.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

function TDbTreeView.AllNodes: TArray<TTreeNode>;
begin
  var LList := TList<TTreeNode>.Create;
  try
    for var I := 0 to RootNodes.Count - 1 do
    begin
      LList.Add(RootNodes[I]);
    end;

    { 목록을 걸으며 뒤에 자식을 붙인다 — 재귀 없이 전체를 돈다. }
    var LHead := 0;
    while LHead < LList.Count do
    begin
      var LNode := LList[LHead];
      Inc(LHead);

      for var I := 0 to LNode.Children.Count - 1 do
      begin
        LList.Add(LNode.Children[I]);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TDbTreeView.BuildNodes(const ACursor: IDataCursor);
begin
  var LExpanded := TDictionary<string, Boolean>.Create;
  try
    for var LNode in AllNodes do
    begin
      var LId := FBinder.IdOf(LNode);
      if (LId <> '') and LNode.HasChildren then
      begin
        LExpanded.AddOrSetValue(LId, LNode.Expanded);
      end;
    end;

    FBinder.ClearRecords;

    { 끌던 노드가 지워진다 — 조상이 쥔 포인터를 먼저 놓게 한다. }
    CancelNodeDrag;

    BeginUpdate;
    RootNodes.BeginUpdate;
    try
      RootNodes.Clear;

      if ACursor <> nil then
      begin
        var LRows := SCDbReadHierarchy(FBinder, ACursor, FParentField, FCaptionField, FSubTextField);

        SCDbBuildHierarchy(LRows,
          function(AParent: TObject; ARow: Integer): TObject
          begin
            var LNode: TTreeNode;
            if AParent = nil then
            begin
              LNode := RootNodes.Add(LRows[ARow].Caption, LRows[ARow].SubText);
            end
            else
            begin
              LNode := TTreeNode(AParent).AddChild(LRows[ARow].Caption, LRows[ARow].SubText);
            end;

            FBinder.Remember(LNode, LRows[ARow].Rec);
            Result := LNode;
          end);

        for var LNode in AllNodes do
        begin
          if not LNode.HasChildren then
          begin
            Continue;
          end;

          var LOpen := FAutoExpand;
          if not LExpanded.TryGetValue(FBinder.IdOf(LNode), LOpen) then
          begin
            LOpen := FAutoExpand;
          end;

          LNode.Expanded := LOpen;
        end;
      end;
    finally
      RootNodes.EndUpdate;
      EndUpdate;
    end;

    BuildFlatList;
    Invalidate;
  finally
    LExpanded.Free;
  end;
end;

procedure TDbTreeView.DblClick;
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbTreeView.DoNodeSelect(ANode: TTreeNode);
begin
  { 이벤트보다 먼저 옮긴다 — OnNodeSelected 처리기가 데이터셋에서 그 레코드를 읽을 수 있다. }
  if FBinder <> nil then
  begin
    FBinder.GotoRecord(ANode);
  end;

  inherited;
end;

function TDbTreeView.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDbTreeView.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

procedure TDbTreeView.DoNodeDrop(ADragNode: TTreeNode; ADropIndex: Integer);
begin
  if not Assigned(ADragNode) then
  begin
    inherited;

    Exit;
  end;

  var LOldParent := ADragNode.Parent;

  inherited;

  { 주의: 끌어 옮긴 결과로 <b>부모가 달라졌으면</b> 그 레코드의 ParentField 에 쓴다. 쓰지 않으면 화면에서만 옮겨지고
    다음에 다시 읽을 때 제자리로 돌아간다. 같은 부모 안의 순서는 데이터셋의 순서가 정하므로 쓰지 않는다.
    쓸 수 없는 데이터셋이거나 저장이 거부되면 바인더가 다시 읽어 저장된 자리로 되돌린다. }
  if (ADragNode.Parent = LOldParent) or (FParentField = '') then
  begin
    Exit;
  end;

  if not FBinder.CanWrite then
  begin
    RefreshData;

    Exit;
  end;

  var LParentKey: Variant := Null;
  if ADragNode.Parent <> nil then
  begin
    var LRecord: TDbBoardRecord;
    if FBinder.Find(ADragNode.Parent, LRecord) then
    begin
      LParentKey := LRecord.Key;
    end;
  end;

  var LField := FParentField;
  FBinder.WriteRecord(ADragNode,
    procedure(ADataSet: TDataSet)
    begin
      ADataSet.FieldByName(LField).Value := LParentKey;
    end);
end;

procedure TDbTreeView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbTreeView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbTreeView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

function TDbTreeView.NodeId(ANode: TTreeNode): string;
begin
  Result := FBinder.IdOf(ANode);
end;

procedure TDbTreeView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDbTreeView.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDbTreeView.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDbTreeView.SelectId(const AId: string);
begin
  var LTarget: TTreeNode := nil;
  if AId <> '' then
  begin
    for var LNode in AllNodes do
    begin
      if FBinder.IdOf(LNode) = AId then
      begin
        LTarget := LNode;
        Break;
      end;
    end;
  end;

  if LTarget = nil then
  begin
    SelectedIndex := -1;
    Exit;
  end;

  if SelectedNode = LTarget then
  begin
    Exit;
  end;

  { 접힌 가지 안의 노드는 표시 목록에 없어 고를 수 없다 — 조상을 펼친다. }
  var LOpened := False;
  var LParent := LTarget.Parent;
  while LParent <> nil do
  begin
    if not LParent.Expanded then
    begin
      LParent.Expanded := True;
      LOpened := True;
    end;

    LParent := LParent.Parent;
  end;

  if LOpened then
  begin
    BuildFlatList;
  end;

  SelectNode(LTarget);

  { 검색 필터에 걸러진 노드는 고를 수 없다 — 다른 레코드의 노드가 골라진 채 남지 않게 지운다. }
  if SelectedNode <> LTarget then
  begin
    SelectedIndex := -1;
  end;
end;

procedure TDbTreeView.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbTreeView.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDbTreeView.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDbTreeView.SetParentField(const AValue: string);
begin
  if FParentField <> AValue then
  begin
    FParentField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbTreeView.SetSubTextField(const AValue: string);
begin
  if FSubTextField <> AValue then
  begin
    FSubTextField := AValue;
    FBinder.Rebuild;
  end;
end;

{$ENDREGION}

{$REGION 'TDbOrgChart'}

constructor TDbOrgChart.Create(AOwner: TComponent);
begin
  inherited;

  FBinder := TDbBoardBinder.Create(Self, BuildNodes, SelectId);
end;

destructor TDbOrgChart.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

function TDbOrgChart.AllNodes: TArray<TOrgNode>;
begin
  var LList := TList<TOrgNode>.Create;
  try
    for var I := 0 to Roots.Count - 1 do
    begin
      LList.Add(Roots[I]);
    end;

    var LHead := 0;
    while LHead < LList.Count do
    begin
      var LNode := LList[LHead];
      Inc(LHead);

      for var I := 0 to LNode.Children.Count - 1 do
      begin
        LList.Add(LNode.Children[I]);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TDbOrgChart.BuildNodes(const ACursor: IDataCursor);
begin
  FBinder.ClearRecords;

  BeginUpdate;
  Roots.BeginUpdate;
  try
    { 컬렉션으로 지운다 — 조상이 그 길에서 선택 포인터를 끊는다. }
    Roots.Clear;

    if ACursor <> nil then
    begin
      var LRows := SCDbReadHierarchy(FBinder, ACursor, FParentField, FCaptionField, FSubTextField);

      SCDbBuildHierarchy(LRows,
        function(AParent: TObject; ARow: Integer): TObject
        begin
          var LNode: TOrgNode;
          if AParent = nil then
          begin
            LNode := Roots.Add(LRows[ARow].Caption, LRows[ARow].SubText);
          end
          else
          begin
            LNode := TOrgNode(AParent).AddChild(LRows[ARow].Caption, LRows[ARow].SubText);
          end;

          FBinder.Remember(LNode, LRows[ARow].Rec);
          Result := LNode;
        end);
    end;
  finally
    Roots.EndUpdate;
    EndUpdate;
  end;

  Invalidate;
end;

function TDbOrgChart.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDbOrgChart.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

procedure TDbOrgChart.UIAElementInvoke(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
    if SelectedNode <> nil then
    begin
      FBinder.GotoRecord(SelectedNode);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbOrgChart.UIAElementSelect(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    if SelectedNode <> nil then
    begin
      FBinder.GotoRecord(SelectedNode);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbOrgChart.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    var LBefore := SelectedNode;

    inherited;

    if (SelectedNode <> nil) and (SelectedNode <> LBefore) then
    begin
      FBinder.GotoRecord(SelectedNode);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbOrgChart.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    { 조상이 고르기 전에 먼저 옮긴다 — OnNodeClick 처리기가 데이터셋에서 그 레코드를 읽을 수 있다. }
    if AButton = mbLeft then
    begin
      var LNode := NodeAt(AX, AY);
      if (LNode <> nil) and (LNode <> SelectedNode) then
      begin
        FBinder.GotoRecord(LNode);
      end;
    end;

    inherited;
  finally
    FBinder.EndInput;
  end;
end;

function TDbOrgChart.NodeId(ANode: TOrgNode): string;
begin
  Result := FBinder.IdOf(ANode);
end;

procedure TDbOrgChart.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDbOrgChart.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDbOrgChart.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDbOrgChart.SelectId(const AId: string);
begin
  if AId = '' then
  begin
    Exit;
  end;

  for var LNode in AllNodes do
  begin
    if FBinder.IdOf(LNode) = AId then
    begin
      SelectNode(LNode);
      Exit;
    end;
  end;
end;

procedure TDbOrgChart.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbOrgChart.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDbOrgChart.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDbOrgChart.SetParentField(const AValue: string);
begin
  if FParentField <> AValue then
  begin
    FParentField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbOrgChart.SetSubTextField(const AValue: string);
begin
  if FSubTextField <> AValue then
  begin
    FSubTextField := AValue;
    FBinder.Rebuild;
  end;
end;

{$ENDREGION}

{$REGION 'TDbKanban'}

constructor TDbKanban.Create(AOwner: TComponent);
begin
  inherited;

  AllowCardDelete := False;
  AllowCardEdit := False;
  CardButtons := [];
  ShowAddButton := False;

  FBinder := TDbBoardBinder.Create(Self, BuildCards, SelectId);
end;

destructor TDbKanban.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

procedure TDbKanban.BuildCards(const ACursor: IDataCursor);
begin
  FBinder.ClearRecords;

  BeginUpdate;
  try
    { 카드마다 배치를 다시 재지 않게 열의 카드 목록을 잠근다. 도중에 붙는 열(AutoColumns)은 잠그지 않는다. }
    var LLocked := Columns.Count;
    for var I := 0 to LLocked - 1 do
    begin
      Columns[I].Cards.BeginUpdate;
    end;

    try
      { 컬렉션으로 지운다 — 조상이 그 길에서 선택·끌기·편집 포인터를 끊는다. }
      for var I := 0 to LLocked - 1 do
      begin
        Columns[I].Cards.Clear;
      end;

      if ACursor <> nil then
      begin
        var LStatusIdx := ACursor.IndexOfField(FStatusField);
        var LCaptionIdx := ACursor.IndexOfField(FCaptionField);
        var LTextIdx := ACursor.IndexOfField(FTextField);
        var LLaneIdx := ACursor.IndexOfField(FLaneField);

        for var LRow := 0 to ACursor.RecordCount - 1 do
        begin
          var LRecord: TDbBoardRecord;
          if not FBinder.ReadRecord(ACursor, LRow, LRecord) then
          begin
            Break;
          end;

          var LStatus := CursorRaw(ACursor, LStatusIdx);
          var LColumn := ColumnOfStatus(LStatus);
          if (LColumn = nil) and FAutoColumns and (LStatus <> '') then
          begin
            LColumn := Columns.Add(LStatus, LStatus);
          end;

          if LColumn = nil then
          begin
            Continue;
          end;

          var LCard := LColumn.Cards.Add(CursorText(ACursor, LCaptionIdx), CursorText(ACursor, LTextIdx),
            CursorRaw(ACursor, LLaneIdx));
          LCard.Key := LRecord.Id;
          FBinder.Remember(LCard, LRecord);
        end;
      end;
    finally
      for var I := 0 to LLocked - 1 do
      begin
        Columns[I].Cards.EndUpdate;
      end;
    end;
  finally
    EndUpdate;
  end;

  BoardChanged;
end;

function TDbKanban.ColumnOfStatus(const AStatus: string): TKanbanColumn;
begin
  for var I := 0 to Columns.Count - 1 do
  begin
    if SameText(ColumnStatus(Columns[I]), AStatus) then
    begin
      Exit(Columns[I]);
    end;
  end;

  Result := nil;
end;

function TDbKanban.ColumnStatus(AColumn: TKanbanColumn): string;
begin
  if AColumn = nil then
  begin
    Exit('');
  end;

  Result := AColumn.Key;
  if Result = '' then
  begin
    Result := AColumn.Caption;
  end;
end;

procedure TDbKanban.DblClick;
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbKanban.DoCardClick(ACard: TKanbanCard);
begin
  { 이벤트보다 먼저 옮긴다 — OnCardClick 처리기가 데이터셋에서 그 레코드를 읽을 수 있다. }
  if FBinder <> nil then
  begin
    FBinder.GotoRecord(ACard);
  end;

  inherited;
end;

procedure TDbKanban.DoCardMoved(const AInfo: TKanbanMoveInfo);
begin
  if (FBinder <> nil) and MoveNeedsWrite(AInfo) then
  begin
    var LColumnChanged := AInfo.FromColumn <> AInfo.ToColumn;
    var LStatus := ColumnStatus(AInfo.ToColumn);
    var LLaneChanged := (FLaneField <> '') and (Lanes.Count > 0) and (AInfo.FromLane <> AInfo.ToLane);
    var LLane := AInfo.ToLane;

    { 주의: 저장이 거부되면 여기서 예외가 올라가고 OnCardMoved 는 나가지 않는다 — 옮겨지지 않은 것이다.
      카드는 바인더가 다시 만들어 저장된 열로 돌려놓는다. }
    FBinder.WriteRecord(AInfo.Card,
      procedure(ADataSet: TDataSet)
      begin
        if LColumnChanged then
        begin
          ADataSet.FieldByName(FStatusField).AsString := LStatus;
        end;

        if LLaneChanged then
        begin
          ADataSet.FieldByName(FLaneField).AsString := LLane;
        end;
      end);
  end;

  inherited;
end;

function TDbKanban.DoCardMoving(const AInfo: TKanbanMoveInfo): Boolean;
begin
  Result := inherited DoCardMoving(AInfo);

  { 쓸 수 없는 데이터셋이면 옮기기 자체를 받지 않는다 — 카드가 제자리로 돌아가는 것이 곧 설명이다. }
  if Result and (FBinder <> nil) and MoveNeedsWrite(AInfo) then
  begin
    var LDs := FBinder.DataSet;
    Result := FBinder.CanWrite;

    if Result and (AInfo.FromColumn <> AInfo.ToColumn) then
    begin
      Result := LDs.FindField(FStatusField) <> nil;
    end;
  end;
end;

function TDbKanban.FindCardById(const AId: string): TKanbanCard;
begin
  for var I := 0 to Columns.Count - 1 do
  begin
    var LCards := Columns[I].Cards;
    for var J := 0 to LCards.Count - 1 do
    begin
      if (LCards[J].Key = AId) and (FBinder.IdOf(LCards[J]) = AId) then
      begin
        Exit(LCards[J]);
      end;
    end;
  end;

  Result := nil;
end;

function TDbKanban.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDbKanban.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

function TDbKanban.IsRebuilding: Boolean;
begin
  Result := (FBinder <> nil) and FBinder.Reading;
end;

procedure TDbKanban.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    var LBefore := SelectedCard;

    inherited;

    if (SelectedCard <> nil) and (SelectedCard <> LBefore) then
    begin
      FBinder.GotoRecord(SelectedCard);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbKanban.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbKanban.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 주의: 조상은 카드를 옮긴 뒤에도 그 카드 포인터로 날아가는 자리를 잰다. 저장 뒤의 다시 만들기가 그 사이에
    카드를 지우지 않게, 조상의 처리가 끝날 때까지 미룬다. }
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

function TDbKanban.MoveNeedsWrite(const AInfo: TKanbanMoveInfo): Boolean;
begin
  Result := (AInfo.FromColumn <> AInfo.ToColumn) or
    ((FLaneField <> '') and (Lanes.Count > 0) and (AInfo.FromLane <> AInfo.ToLane));
end;

procedure TDbKanban.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDbKanban.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDbKanban.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDbKanban.SelectId(const AId: string);
begin
  if AId = '' then
  begin
    SetSelectedCard(nil);
  end
  else
  begin
    SetSelectedCard(FindCardById(AId));
  end;
end;

procedure TDbKanban.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbKanban.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDbKanban.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDbKanban.SetLaneField(const AValue: string);
begin
  if FLaneField <> AValue then
  begin
    FLaneField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbKanban.SetStatusField(const AValue: string);
begin
  if FStatusField <> AValue then
  begin
    FStatusField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbKanban.SetTextField(const AValue: string);
begin
  if FTextField <> AValue then
  begin
    FTextField := AValue;
    FBinder.Rebuild;
  end;
end;

{$ENDREGION}

{$REGION 'TDbGantt'}

constructor TDbGantt.Create(AOwner: TComponent);
begin
  inherited;

  FBinder := TDbBoardBinder.Create(Self, BuildTasks, SelectId);
end;

destructor TDbGantt.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

procedure TDbGantt.BuildTasks(const ACursor: IDataCursor);
begin
  FBinder.ClearRecords;

  BeginUpdate;
  Tasks.BeginUpdate;
  try
    Tasks.Clear;

    if ACursor <> nil then
    begin
      var LCaptionIdx := ACursor.IndexOfField(FCaptionField);
      var LStartIdx := ACursor.IndexOfField(FStartField);
      var LFinishIdx := ACursor.IndexOfField(FFinishField);
      var LProgressIdx := ACursor.IndexOfField(FProgressField);
      var LDependsIdx := ACursor.IndexOfField(FDependsOnField);

      var LIndexOfId := TDictionary<string, Integer>.Create;
      var LDepends := TList<string>.Create;
      try
        for var LRow := 0 to ACursor.RecordCount - 1 do
        begin
          var LRecord: TDbBoardRecord;
          if not FBinder.ReadRecord(ACursor, LRow, LRecord) then
          begin
            Break;
          end;

          var LStart: TDateTime;
          var LFinish: TDateTime;
          var LHasStart := CursorDate(ACursor, LStartIdx, LStart);
          var LHasFinish := CursorDate(ACursor, LFinishIdx, LFinish);

          { 날짜가 없는 레코드도 줄은 차지한다 — 빼면 그 아래 줄부터 레코드와 한 칸씩 어긋난다. }
          if not LHasStart then
          begin
            if LHasFinish then
            begin
              LStart := LFinish;
            end
            else
            begin
              LStart := Date;
            end;
          end;

          if not LHasFinish then
          begin
            LFinish := LStart;
          end;

          var LTask := Tasks.Add(CursorText(ACursor, LCaptionIdx), LStart, LFinish);

          var LProgress: Double;
          if CursorFloat(ACursor, LProgressIdx, LProgress) then
          begin
            if FProgressPercent then
            begin
              LProgress := LProgress / 100;
            end;

            LTask.Progress := LProgress;
          end;

          FBinder.Remember(LTask, LRecord);
          LIndexOfId.AddOrSetValue(LRecord.Id, LTask.Index);
          LDepends.Add(CursorRaw(ACursor, LDependsIdx));
        end;

        { 선행 작업은 키로 적혀 있고 조상은 인덱스를 받는다 — 전부 만든 뒤에야 바꿀 수 있다. }
        for var I := 0 to LDepends.Count - 1 do
        begin
          if LDepends[I] = '' then
          begin
            Continue;
          end;

          var LIndex := -1;
          if not LIndexOfId.TryGetValue(LDepends[I], LIndex) then
          begin
            if not LIndexOfId.TryGetValue(CRecNoPrefix + LDepends[I], LIndex) then
            begin
              LIndex := -1;
            end;
          end;

          if (LIndex >= 0) and (LIndex <> I) then
          begin
            Tasks[I].DependsOn := LIndex;
          end;
        end;
      finally
        LDepends.Free;
        LIndexOfId.Free;
      end;
    end;
  finally
    Tasks.EndUpdate;
    EndUpdate;
  end;

  Invalidate;
end;

function TDbGantt.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDbGantt.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

procedure TDbGantt.UIAElementInvoke(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
    if SelectedTask <> nil then
    begin
      FBinder.GotoRecord(SelectedTask);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbGantt.UIAElementSelect(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    if SelectedTask <> nil then
    begin
      FBinder.GotoRecord(SelectedTask);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbGantt.DoTaskChanged(ATask: TGanttTask);
begin
  { 주의: 끌어 옮긴 기간을 그 레코드의 시작·끝 필드에 쓴다. 쓰지 않으면 화면에서만 옮겨지고 다시 읽을 때
    제자리로 돌아간다. 쓸 수 없는 데이터셋이거나 저장이 거부되면 다시 읽어 저장된 기간으로 되돌린다. }
  if (FStartField = '') or not FBinder.CanWrite then
  begin
    RefreshData;

    Exit;
  end;

  var LStart := ATask.Start;
  var LFinish := ATask.Finish;
  var LStartField := FStartField;
  var LFinishField := FFinishField;

  FBinder.WriteRecord(ATask,
    procedure(ADataSet: TDataSet)
    begin
      SCFieldSetDateTime(ADataSet.FieldByName(LStartField), LStart);

      if LFinishField <> '' then
      begin
        SCFieldSetDateTime(ADataSet.FieldByName(LFinishField), LFinish);
      end;
    end);

  inherited;
end;

procedure TDbGantt.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    var LBefore := SelectedTask;

    inherited;

    if (SelectedTask <> nil) and (SelectedTask <> LBefore) then
    begin
      FBinder.GotoRecord(SelectedTask);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbGantt.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    var LBefore := SelectedTask;

    inherited;

    if (SelectedTask <> nil) and (SelectedTask <> LBefore) then
    begin
      FBinder.GotoRecord(SelectedTask);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbGantt.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDbGantt.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDbGantt.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDbGantt.SelectId(const AId: string);
begin
  if AId = '' then
  begin
    Exit;
  end;

  for var I := 0 to Tasks.Count - 1 do
  begin
    if FBinder.IdOf(Tasks[I]) <> AId then
    begin
      Continue;
    end;

    { 주의: 조상의 선택 인덱스에는 세터가 없다. 접근성 경로의 「고르기」가 같은 일(인덱스 대입 + 보이게 스크롤)을
      이벤트 없이 하므로 그것을 쓴다. }
    if SelectedTask <> Tasks[I] then
    begin
      UIAElementSelect(I);
    end;

    Exit;
  end;
end;

procedure TDbGantt.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbGantt.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDbGantt.SetDependsOnField(const AValue: string);
begin
  if FDependsOnField <> AValue then
  begin
    FDependsOnField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbGantt.SetFinishField(const AValue: string);
begin
  if FFinishField <> AValue then
  begin
    FFinishField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbGantt.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDbGantt.SetProgressField(const AValue: string);
begin
  if FProgressField <> AValue then
  begin
    FProgressField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbGantt.SetProgressPercent(AValue: Boolean);
begin
  if FProgressPercent <> AValue then
  begin
    FProgressPercent := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbGantt.SetStartField(const AValue: string);
begin
  if FStartField <> AValue then
  begin
    FStartField := AValue;
    FBinder.Rebuild;
  end;
end;

function TDbGantt.TaskId(ATask: TGanttTask): string;
begin
  Result := FBinder.IdOf(ATask);
end;

{$ENDREGION}

{$REGION 'TDbScheduler'}

constructor TDbScheduler.Create(AOwner: TComponent);
begin
  inherited;

  FBinder := TDbBoardBinder.Create(Self, BuildEvents, SelectId);
end;

destructor TDbScheduler.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

procedure TDbScheduler.BuildEvents(const ACursor: IDataCursor);
begin
  FBinder.ClearRecords;

  { 누르고 있던 일정이 지워진다 — 놓을 때 해제된 일정을 읽지 않게 한다. }
  FPressed := nil;

  BeginUpdate;
  Events.BeginUpdate;
  try
    { 컬렉션으로 지운다 — 조상이 그 길에서 선택·끌기·판정 목록의 포인터를 끊는다. }
    Events.Clear;

    if ACursor <> nil then
    begin
      var LCaptionIdx := ACursor.IndexOfField(FCaptionField);
      var LStartIdx := ACursor.IndexOfField(FStartField);
      var LFinishIdx := ACursor.IndexOfField(FFinishField);
      var LAllDayIdx := ACursor.IndexOfField(FAllDayField);
      var LResourceIdx := ACursor.IndexOfField(FResourceField);

      for var LRow := 0 to ACursor.RecordCount - 1 do
      begin
        var LRecord: TDbBoardRecord;
        if not FBinder.ReadRecord(ACursor, LRow, LRecord) then
        begin
          Break;
        end;

        var LStart: TDateTime;
        var LFinish: TDateTime;
        if not CursorDate(ACursor, LStartIdx, LStart) then
        begin
          Continue;
        end;

        if not CursorDate(ACursor, LFinishIdx, LFinish) then
        begin
          LFinish := LStart;
        end;

        var LEvent := Events.Add(CursorText(ACursor, LCaptionIdx), LStart, LFinish);
        LEvent.AllDay := CursorBool(ACursor, LAllDayIdx);

        if (LResourceIdx >= 0) and not ACursor.IsNull(LResourceIdx) then
        begin
          LEvent.ResourceIndex := Integer(ACursor.GetAsInteger(LResourceIdx));
        end;

        FBinder.Remember(LEvent, LRecord);
      end;
    end;
  finally
    Events.EndUpdate;
    EndUpdate;
  end;

  Invalidate;
end;

function TDbScheduler.EventId(AEvent: TSchedulerEvent): string;
begin
  Result := FBinder.IdOf(AEvent);
end;

function TDbScheduler.IsEventsStored: Boolean;
begin
  Result := inherited IsEventsStored and (DataSource = nil);
end;

function TDbScheduler.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDbScheduler.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

function TDbScheduler.HasEvent(AEvent: TSchedulerEvent): Boolean;
begin
  for var I := 0 to Events.Count - 1 do
  begin
    if Events[I] = AEvent then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TDbScheduler.UIAElementInvoke(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
    if SelectedEvent <> nil then
    begin
      FBinder.GotoRecord(SelectedEvent);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbScheduler.UIAElementSelect(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    if SelectedEvent <> nil then
    begin
      FBinder.GotoRecord(SelectedEvent);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbScheduler.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbScheduler.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    FPressed := nil;

    { 조상은 끄는 일정과 끌기 전 시각을 내놓지 않는다. 누른 일정(= 방금 골라진 것)의 시각을 따로 적어 두고
      놓을 때 견준다. }
    var LEvent := SelectedEvent;
    if (AButton = mbLeft) and (LEvent <> nil) and HasEvent(LEvent) then
    begin
      FPressed := LEvent;
      FPressedStart := LEvent.Start;
      FPressedFinish := LEvent.Finish;

      FBinder.GotoRecord(LEvent);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbScheduler.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    var LEvent := FPressed;
    FPressed := nil;

    { OnEventChanged 처리기가 일정을 지웠을 수 있다 — 아직 있는지 보고 쓴다. }
    if (LEvent <> nil) and HasEvent(LEvent) and
       ((LEvent.Start <> FPressedStart) or (LEvent.Finish <> FPressedFinish)) then
    begin
      PostEvent(LEvent);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDbScheduler.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDbScheduler.PostEvent(AEvent: TSchedulerEvent): Boolean;
begin
  if AEvent = nil then
  begin
    Exit(False);
  end;

  var LStart := AEvent.Start;
  var LFinish := AEvent.Finish;

  Result := FBinder.WriteRecord(AEvent,
    procedure(ADataSet: TDataSet)
    begin
      SCFieldSetDateTime(ADataSet.FieldByName(FStartField), LStart);

      if FFinishField <> '' then
      begin
        SCFieldSetDateTime(ADataSet.FieldByName(FFinishField), LFinish);
      end;
    end);
end;

function TDbScheduler.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDbScheduler.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDbScheduler.SelectId(const AId: string);
begin
  // 데이터셋의 현재 레코드에 해당하는 일정을 강조한다. 일정이 없는 레코드(시작이 NULL)면 강조를 지운다.
  var LFound: TSchedulerEvent := nil;
  if AId <> '' then
  begin
    for var I := 0 to Events.Count - 1 do
    begin
      if FBinder.IdOf(Events[I]) = AId then
      begin
        LFound := Events[I];
        Break;
      end;
    end;
  end;

  SelectedEvent := LFound;
end;

procedure TDbScheduler.SetAllDayField(const AValue: string);
begin
  if FAllDayField <> AValue then
  begin
    FAllDayField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbScheduler.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbScheduler.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDbScheduler.SetFinishField(const AValue: string);
begin
  if FFinishField <> AValue then
  begin
    FFinishField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbScheduler.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDbScheduler.SetResourceField(const AValue: string);
begin
  if FResourceField <> AValue then
  begin
    FResourceField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDbScheduler.SetStartField(const AValue: string);
begin
  if FStartField <> AValue then
  begin
    FStartField := AValue;
    FBinder.Rebuild;
  end;
end;

{$ENDREGION}



end.
