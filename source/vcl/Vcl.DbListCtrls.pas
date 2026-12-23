/// <summary>
///   레코드 한 건을 항목 하나로 보이는 DB 연동 목록 컨트롤 — 리스트 뷰·카드 뷰·썸네일·타임라인·간이 차트.
/// </summary>
/// <remarks>
///   다섯 컨트롤이 같은 계약을 쓴다: <c>DataSource</c> 에 이으면 데이터셋의 모든 레코드를 읽어 항목으로 만들고,
///   데이터셋이 열리거나 닫히거나 내용이 바뀔 때마다 다시 읽는다. 고른 항목과 데이터셋의 현재 레코드는
///   서로를 따라간다. 레코드를 고치는 길은 두지 않는다 — 읽기 전용 보기다.
///   <para>주의: 전 레코드를 <b>읽으려면 커서를 옮겨야 한다.</b> 옮기는 동안 같은 데이터 소스의 다른 컨트롤이
///   따라오지 않게 막고 끝나면 제자리로 되돌리는 일은 <c>TDataSetCursor</c> 의 스캔 구간이 맡는다.
///   데이터셋의 <c>AfterScroll</c> 은 그 사이에도 레코드마다 발생한다.</para>
///   <para>주의: 편집·삽입 중에는 다시 읽지 않는다 — 커서를 옮기면 미완성 편집이 조기에 확정된다.
///   편집이 끝난 뒤의 통지에서 읽는다.</para>
///   <para>주의: 항목 수는 데이터셋의 <c>RecordCount</c> 다. 나눠 가져오는 데이터셋은 지금까지 가져온
///   레코드만 항목이 된다.</para>
/// </remarks>
unit Vcl.DbListCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vcl.WinControls,
  Data.DB,
  Vcl.ListView,
  Vcl.CardView,
  Vcl.ThumbView,
  Vcl.TimeLine,
  Vcl.MiniChart,
  System.DataBinding;
{$ENDREGION}

type
  /// <summary>레코드를 읽어 항목을 다시 만들라는 요청.</summary>
  /// <param name="ACursor">스캔 구간이 열린 커서. 데이터셋이 닫혀 있으면 nil.</param>
  /// <param name="ACount">읽을 레코드 수. 닫혀 있으면 0.</param>
  TDbListLoadEvent = procedure(const ACursor: IDataCursor; ACount: Integer) of object;

  /// <summary>컨트롤의 선택을 그 레코드로 옮기라는 요청.</summary>
  /// <param name="ARow">레코드 순번(0부터). 가리킬 레코드가 없으면 -1.</param>
  TDbListRowEvent = procedure(ARow: Integer) of object;

  /// <summary>
  ///   레코드 목록 컨트롤 다섯이 함께 쓰는 데이터 링크 — 언제 다시 읽고 언제 선택을 맞출지를 한 곳에서 정한다.
  /// </summary>
  /// <remarks>
  ///   주의: 스캔이 끝나며 나가는 「데이터셋이 바뀌었다」 통지는 메아리다. 그것에 다시 읽으면 읽기가 읽기를
  ///   불러 끝나지 않는다 — <c>IsScanEcho</c> 와 읽는 중 표시 둘로 걸러 낸다.
  /// </remarks>
  TDbListLink = class(TDataLink)
  strict private
    FControl: TWinControl;
    FCursor: IDataCursor;
    FCursorDataSet: TDataSet;
    { 미뤄 둔 다시 읽기가 대기열에 있는가 — 소멸할 때 걷어 낼지를 이것으로 안다. }
    FDeferred: Boolean;
    FOnLoad: TDbListLoadEvent;
    FOnSelectRow: TDbListRowEvent;
    { 지금 레코드를 읽는 중인가 — 그동안 오는 통지는 우리가 낸 것이다. }
    FReading: Boolean;
    { 읽어 둔 행의 지문(행 번호 → 지문), 마지막으로 읽었을 때의 레코드 수, 편집이 막 끝났다는 표시 —
      DataSetChanged 가 「내용이 바뀌었는가」를 가리는 데 쓴다. }
    FRowHashes: TDictionary<Integer, Cardinal>;
    FLoadedCount: Integer;
    FEditEnded: Boolean;
    FRebuildCount: Integer;
    { 읽지 못하고 넘긴 변경이 있는가(편집 중이었다). }
    FStale: Boolean;
    { 선택과 현재 레코드를 맞추는 중인가 — 맞추다 생긴 통지가 반대쪽을 다시 움직이지 않게 한다. }
    FSyncing: Boolean;
    function  Cursor: IDataCursor;
    procedure DeferredRebuild;
    procedure RowEntered(ARow: Integer);
    function  Usable: Boolean;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
  public
    /// <summary>링크를 만든다.</summary>
    /// <param name="AControl">이 링크를 가진 컨트롤.</param>
    /// <param name="AOnLoad">항목을 다시 만드는 메서드.</param>
    /// <param name="AOnSelectRow">선택을 옮기는 메서드. 선택 개념이 없는 컨트롤은 nil.</param>
    constructor Create(AControl: TWinControl; AOnLoad: TDbListLoadEvent; AOnSelectRow: TDbListRowEvent);
    /// <summary>대기열에 남은 다시 읽기를 걷어 내고 링크를 끊는다. 데이터셋은 건드리지 않는다.</summary>
    destructor Destroy; override;

    /// <summary>현재 레코드의 필드 값을 날짜·시각으로 읽는다.</summary>
    /// <param name="AFieldIndex">필드 순번. 범위 밖이면 0 을 돌려준다.</param>
    /// <returns>값. Null 이거나 날짜로 바꿀 수 없으면 0.</returns>
    function  CurrentDateTime(AFieldIndex: Integer): TDateTime;
    /// <summary>현재 레코드의 필드 값을 실수로 읽는다.</summary>
    /// <param name="AFieldIndex">필드 순번. 범위 밖이면 0 을 돌려준다.</param>
    /// <returns>값. Null 이거나 숫자로 바꿀 수 없으면 0.</returns>
    function  CurrentFloat(AFieldIndex: Integer): Double;
    /// <summary>필드 이름들을 필드 순번으로 바꾼다.</summary>
    /// <param name="ANames">필드 이름들.</param>
    /// <returns>같은 길이의 순번 배열. 없는 필드는 -1.</returns>
    function  FieldIndices(const ANames: TArray<string>): TArray<Integer>;
    /// <summary>필드의 표시 이름. 없는 필드면 적어 준 이름을 그대로 돌려준다.</summary>
    /// <param name="AFieldIndex">필드 순번.</param>
    /// <param name="AName">필드가 없을 때 쓸 이름.</param>
    /// <returns>표시 이름.</returns>
    function  FieldLabel(AFieldIndex: Integer; const AName: string): string;
    /// <summary>한 레코드의 BLOB 필드를 바이트로 읽는다. 읽은 뒤 커서를 제자리로 되돌린다.</summary>
    /// <param name="ARow">레코드 순번(0부터).</param>
    /// <param name="AFieldName">필드 이름.</param>
    /// <returns>바이트. 필드가 없거나 그 레코드로 갈 수 없으면(편집 중) nil.</returns>
    function  ReadBytes(ARow: Integer; const AFieldName: string): TBytes;
    /// <summary>레코드를 전부 읽어 항목을 다시 만들고 선택을 현재 레코드에 맞춘다.</summary>
    /// <remarks>주의: 편집·삽입 중에는 읽지 않고 표시만 해 둔다 — 편집이 끝난 뒤의 통지가 읽는다.</remarks>
    procedure Rebuild;
    /// <summary>스캔 구간 안에서 커서를 그 레코드로 옮긴다.</summary>
    /// <param name="ARow">레코드 순번(0부터).</param>
    /// <returns>그 레코드 위에 있으면 True.</returns>
    function  SeekRow(ARow: Integer): Boolean;
    /// <summary>컨트롤의 선택을 데이터셋의 현재 레코드로 옮긴다.</summary>
    procedure SyncSelection;
    /// <summary>사용자가 항목을 골랐다 — 데이터셋을 그 레코드로 옮긴다.</summary>
    /// <param name="ARow">고른 레코드 순번(0부터). 음수면 아무 일도 하지 않는다.</param>
    /// <remarks>주의: 편집·삽입 중에는 옮기지 않고 선택을 현재 레코드로 되돌린다 — 옮기면 편집이 확정된다.</remarks>
    procedure UserSelected(ARow: Integer);
    /// <summary>화면에 보이도록 설정된 필드의 이름들(필드 매핑을 비워 둔 컨트롤의 기본값).</summary>
    /// <returns>필드 이름 배열. 데이터셋이 닫혀 있으면 빈 배열.</returns>
    function  VisibleFieldNames: TArray<string>;

    /// <summary>항목을 다시 만든 횟수 — 다시 그리기가 다시 읽기를 부르지 않는지 재는 데 쓴다.</summary>
    property RebuildCount: Integer read FRebuildCount;
  end;

  /// <summary>레코드 한 건이 항목 한 줄인 리스트 뷰.</summary>
  /// <remarks>
  ///   첫 컬럼은 <see cref="CaptionField"/>, 둘째 컬럼부터는 <see cref="SubItemFields"/> 에 적은 차례다.
  ///   둘 다 비우면 화면에 보이는 필드 전부를 필드 차례대로 쓴다.
  ///   컬럼을 하나도 만들어 두지 않았으면 필드의 표시 이름으로 컬럼을 만든다.
  ///   <para>주의: 머리글 정렬은 항목 순서만 바꾼다. 항목과 레코드의 짝은 <see cref="RecordOfItem"/> 이 안다 —
  ///   항목 번호를 레코드 번호로 쓰면 정렬한 뒤 다른 레코드를 가리킨다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbListView = class(TListView)
  strict private
    { 컬럼을 우리가 만들었을 때의 필드 구성. 비어 있으면 컬럼은 앱의 것이라 손대지 않는다. }
    FAutoColumnKey: string;
    FCaptionField: string;
    FLink: TDbListLink;
    FSubItemFields: string;
    FUserOnSelect: TNotifyEvent;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    procedure HandleSelect(ASender: TObject);
    function  ItemOfRecord(ARow: Integer): Integer;
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SelectRow(ARow: Integer);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetSubItemFields(const AValue: string);
    procedure SyncColumns(const ANames: TArray<string>; const AIndices: TArray<Integer>);
  protected
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 컨트롤을 없앤다.</summary>
    destructor Destroy; override;

    /// <summary>항목이 보이는 레코드의 순번(0부터).</summary>
    /// <param name="AItemIndex">항목 인덱스.</param>
    /// <returns>레코드 순번. 범위 밖이면 -1.</returns>
    function  RecordOfItem(AItemIndex: Integer): Integer;
    /// <summary>레코드를 지금 다시 읽는다 — 통지 없이 바뀐 내용을 반영할 때 부른다.</summary>
    procedure ReloadRecords;

    /// <summary>항목을 다시 만든 횟수.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>첫 컬럼(항목 캡션)에 보일 필드.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>레코드를 가져올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>둘째 컬럼부터 보일 필드 이름들. <c>;</c> 로 구분해 컬럼 차례대로 적는다.</summary>
    property SubItemFields: string read FSubItemFields write SetSubItemFields;

    /// <summary>선택이 바뀐 뒤 발생한다. 그 전에 데이터셋이 고른 레코드로 옮겨져 있다.</summary>
    property OnSelect: TNotifyEvent read FUserOnSelect write FUserOnSelect;
  end;

  /// <summary>레코드 한 건이 카드 한 장인 카드 뷰.</summary>
  /// <remarks>
  ///   카드의 제목은 <see cref="CaptionField"/>, 그 아래 줄들은 <see cref="DataFields"/> 에 적은 차례다.
  ///   둘 다 비우면 화면에 보이는 필드 전부를 제목 없이 쌓는다.
  ///   <para>주의: 조상의 <c>Fields</c>(줄 이름)와 <c>TitleField</c> 는 이 컨트롤이 필드의 표시 이름으로
  ///   채운다 — 직접 적은 값은 필드 구성이 바뀔 때 덮인다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbCardView = class(TCardView)
  strict private
    FCaptionField: string;
    FDataFields: string;
    { 줄 이름을 채웠을 때의 필드 구성 — 같으면 줄 이름을 다시 쓰지 않는다. }
    FLineKey: string;
    FLink: TDbListLink;
    FUserOnGetValue: TCardGetValueEvent;
    FValues: TArray<TArray<string>>;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    function  GetSelectedIndex: Integer;
    procedure HandleGetValue(ASender: TObject; ACardIndex, AFieldIndex: Integer; var AValue: string);
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SelectRow(ARow: Integer);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataFields(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetSelectedIndex(AValue: Integer);
  protected
    procedure CreateWnd; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 컨트롤을 없앤다.</summary>
    destructor Destroy; override;

    /// <summary>레코드를 지금 다시 읽는다 — 통지 없이 바뀐 내용을 반영할 때 부른다.</summary>
    procedure ReloadRecords;

    /// <summary>카드를 다시 만든 횟수.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>카드 제목으로 보일 필드. 비우면 제목 없이 모든 줄을 이름과 함께 보인다.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>제목 아래에 쌓을 필드 이름들. <c>;</c> 로 구분해 줄 차례대로 적는다.</summary>
    property DataFields: string read FDataFields write SetDataFields;
    /// <summary>레코드를 가져올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>고른 카드 번호(-1 = 없음). 바꾸면 데이터셋이 그 레코드로 옮겨진다.</summary>
    /// <remarks>주의: 현재 레코드가 정하는 값이라 폼 파일에 저장하지 않는다.</remarks>
    property SelectedIndex: Integer read GetSelectedIndex write SetSelectedIndex stored False;

    /// <summary>카드의 한 줄에 보일 값을 손볼 기회. <c>AValue</c> 에 필드의 표시 글자가 들어 있다.</summary>
    property OnGetValue: TCardGetValueEvent read FUserOnGetValue write FUserOnGetValue;
  end;

  /// <summary>레코드 한 건이 썸네일 하나인 썸네일 뷰.</summary>
  /// <remarks>
  ///   그림은 <see cref="PathField"/>(파일 경로)나 <see cref="ImageField"/>(BLOB)에서 온다. 둘 다 적으면
  ///   경로가 이긴다.
  ///   <para>주의: BLOB 은 <b>셀이 화면에 들어올 때</b> 그 레코드로 가서 읽는다 — 전 레코드의 그림을 미리
  ///   메모리에 올리지 않는다. 편집 중에는 다른 레코드로 갈 수 없어 그 셀은 편집이 끝날 때까지 비어 있다.</para>
  ///   <para>주의: BLOB 을 쓸 때는 다시 읽을 때마다 썸네일 캐시를 비운다 — 캐시의 열쇠가 레코드 순번이라
  ///   내용이 바뀐 것을 달리 알 길이 없다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbThumbView = class(TThumbView)
  strict private
    FCaptionField: string;
    FImageField: string;
    FItems: TArray<TThumbItem>;
    FLink: TDbListLink;
    FPathField: string;
    FSubCaptionField: string;
    FUserOnGetItem: TThumbGetItemEvent;
    FUserOnGetThumbnailData: TThumbDataEvent;
    FUserOnSelectionChange: TNotifyEvent;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    procedure HandleGetItem(ASender: TObject; AIndex: Integer; var AItem: TThumbItem);
    procedure HandleGetThumbnailData(ASender: TObject; const AKey: string; var AData: TBytes);
    procedure HandleSelectionChange(ASender: TObject);
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SelectRow(ARow: Integer);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetImageField(const AValue: string);
    procedure SetPathField(const AValue: string);
    procedure SetSubCaptionField(const AValue: string);
  protected
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 컨트롤을 없앤다.</summary>
    destructor Destroy; override;

    /// <summary>레코드를 지금 다시 읽는다 — 통지 없이 바뀐 내용을 반영할 때 부른다.</summary>
    procedure ReloadRecords;

    /// <summary>항목을 다시 만든 횟수.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>셀 아래 캡션으로 보일 필드. 비우고 <see cref="PathField"/> 를 쓰면 파일 이름이 캡션이다.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>레코드를 가져올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>그림 바이트가 든 BLOB 필드.</summary>
    property ImageField: string read FImageField write SetImageField;
    /// <summary>그림 파일의 경로가 든 필드.</summary>
    property PathField: string read FPathField write SetPathField;
    /// <summary>캡션 아래 부제목으로 보일 필드. <c>SubCaptionHeight</c> 가 0 보다 커야 화면에 나온다.</summary>
    property SubCaptionField: string read FSubCaptionField write SetSubCaptionField;

    /// <summary>항목을 손볼 기회. <c>AItem</c> 에 레코드에서 읽은 값이 들어 있다.</summary>
    property OnGetItem: TThumbGetItemEvent read FUserOnGetItem write FUserOnGetItem;
    /// <summary>그림 바이트를 손볼 기회. <c>AData</c> 에 <see cref="ImageField"/> 에서 읽은 바이트가 들어 있다.</summary>
    property OnGetThumbnailData: TThumbDataEvent read FUserOnGetThumbnailData write FUserOnGetThumbnailData;
    /// <summary>선택이 바뀐 뒤 발생한다. 그 전에 데이터셋이 고른 레코드로 옮겨져 있다.</summary>
    property OnSelectionChange: TNotifyEvent read FUserOnSelectionChange write FUserOnSelectionChange;
  end;

  /// <summary>레코드 한 건이 항목 하나인 타임라인.</summary>
  /// <remarks>
  ///   <see cref="TimeField"/> 가 시각, <see cref="TitleField"/> 가 제목, <see cref="DescriptionField"/> 가 설명이다.
  ///   <see cref="EndTimeField"/> 에 값이 있는 레코드는 기간 항목이 된다.
  ///   항목은 데이터셋의 레코드 차례대로 놓인다 — 시각 순으로 보이려면 데이터셋을 그렇게 정렬한다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbTimeLine = class(TTimeLine)
  strict private
    FDescriptionField: string;
    FEndTimeField: string;
    FItems: TArray<TTimelineItem>;
    FLink: TDbListLink;
    FTimeField: string;
    FTitleField: string;
    FUserOnGetItem: TTimelineGetItemEvent;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    function  GetSelectedIndex: Integer;
    procedure HandleGetItem(ASender: TObject; AIndex: Integer; var AItem: TTimelineItem);
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SelectRow(ARow: Integer);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDescriptionField(const AValue: string);
    procedure SetEndTimeField(const AValue: string);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetTimeField(const AValue: string);
    procedure SetTitleField(const AValue: string);
  protected
    procedure CreateWnd; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 컨트롤을 없앤다.</summary>
    destructor Destroy; override;

    /// <summary>레코드를 지금 다시 읽는다 — 통지 없이 바뀐 내용을 반영할 때 부른다.</summary>
    procedure ReloadRecords;

    /// <summary>항목을 다시 만든 횟수.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>레코드를 가져올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>설명으로 보일 필드.</summary>
    property DescriptionField: string read FDescriptionField write SetDescriptionField;
    /// <summary>기간의 끝 시각이 든 필드. 비우거나 값이 Null 인 레코드는 시점 항목이다.</summary>
    property EndTimeField: string read FEndTimeField write SetEndTimeField;
    /// <summary>선택 항목 인덱스(-1 = 없음). 바꾸면 데이터셋이 그 레코드로 옮겨진다.</summary>
    /// <remarks>주의: 현재 레코드가 정하는 값이라 폼 파일에 저장하지 않는다.</remarks>
    property SelectedIndex: Integer read GetSelectedIndex write SetSelectedIndex stored False;
    /// <summary>항목의 시각이 든 날짜·시각 필드.</summary>
    property TimeField: string read FTimeField write SetTimeField;
    /// <summary>제목으로 보일 필드.</summary>
    property TitleField: string read FTitleField write SetTitleField;

    /// <summary>항목을 손볼 기회(색·아이콘 등). <c>AItem</c> 에 레코드에서 읽은 값이 들어 있다.</summary>
    property OnGetItem: TTimelineGetItemEvent read FUserOnGetItem write FUserOnGetItem;
  end;

  /// <summary>한 숫자 필드의 값을 레코드 차례대로 계열 하나에 싣는 간이 차트.</summary>
  /// <remarks>
  ///   값은 <b>첫 계열</b>(<c>Series[0]</c>)에 들어간다. 계열이 없으면 하나 만든다 — 종류와 색은 그 계열의
  ///   프로퍼티로 정한다. <see cref="CategoryField"/> 를 적으면 범주 라벨도 레코드에서 채운다.
  ///   <para>주의: 차트에는 선택 표시가 없다. 첫 계열의 지점을 누르면 데이터셋이 그 레코드로 옮겨지지만,
  ///   데이터셋이 옮겨졌다고 차트에 표시되는 것은 없다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbMiniChart = class(TMiniChart)
  strict private
    FCategoryField: string;
    FLink: TDbListLink;
    FValueField: string;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    procedure SelectRow(ARow: Integer);
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SetCategoryField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetValueField(const AValue: string);
  protected
    procedure Click; override;
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 컨트롤을 없앤다.</summary>
    destructor Destroy; override;

    /// <summary>레코드를 지금 다시 읽는다 — 통지 없이 바뀐 내용을 반영할 때 부른다.</summary>
    procedure ReloadRecords;

    /// <summary>계열 값을 다시 만든 횟수.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>범주 라벨로 쓸 필드. 비우면 <c>Categories</c> 를 건드리지 않는다.</summary>
    property CategoryField: string read FCategoryField write SetCategoryField;
    /// <summary>레코드를 가져올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>계열 값이 든 숫자 필드. Null 이거나 숫자가 아닌 값은 0 으로 싣는다.</summary>
    property ValueField: string read FValueField write SetValueField;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.DataSetBinding;
{$ENDREGION}

const
  { BLOB 썸네일의 캐시 열쇠 머리말 — 뒤에 레코드 순번이 붙는다. }
  CBlobKeyPrefix = 'rec:';

{$REGION 'helpers'}

{ ';' 로 구분한 필드 이름 목록을 나눈다. 빈 조각은 버린다 — 끝에 붙은 ';' 가 빈 컬럼을 만들지 않게 한다. }
function SplitFieldNames(const AText: string): TArray<string>;
begin
  Result := nil;

  for var LPart in AText.Split([';']) do
  begin
    var LName := Trim(LPart);
    if LName <> '' then
    begin
      Result := Result + [LName];
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TDbListLink'}

constructor TDbListLink.Create(AControl: TWinControl; AOnLoad: TDbListLoadEvent;
  AOnSelectRow: TDbListRowEvent);
begin
  inherited Create;

  FControl := AControl;
  FOnLoad := AOnLoad;
  FOnSelectRow := AOnSelectRow;
  FRowHashes := TDictionary<Integer, Cardinal>.Create;
end;

destructor TDbListLink.Destroy;
begin
  { 주의: 대기열에 남은 호출은 해제된 링크를 부른다 — 걷어 내고 간다. }
  if FDeferred then
  begin
    TThread.RemoveQueuedEvents(DeferredRebuild);
  end;

  FCursor := nil;
  FreeAndNil(FRowHashes);

  inherited;
end;

function TDbListLink.Usable: Boolean;
begin
  Result := not (csDestroying in FControl.ComponentState);
end;

function TDbListLink.Cursor: IDataCursor;
begin
  { 데이터셋이 바뀌면 커서도 새로 만든다 — 옛 데이터셋을 쥔 커서로 읽으면 닫힌 것을 훑는다. }
  if (FCursor = nil) or (FCursorDataSet <> DataSet) then
  begin
    var LCursor := TDataSetCursor.Create(DataSet);
    LCursor.OnRowEntered := RowEntered;
    FCursor := LCursor;
    FCursorDataSet := DataSet;
  end;

  Result := FCursor;
end;

procedure TDbListLink.ActiveChanged;
begin
  Rebuild;
end;

procedure TDbListLink.DataSetChanged;
begin
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  if FReading or FSyncing then
  begin
    Exit;
  end;

  { 주의: 내용이 바뀐 것과 커서만 옮겨진 것(First·Last·Locate)이 같은 통지로 온다. 가리는 법 —
    레코드 수가 달라졌거나 편집이 막 끝났으면 내용이 바뀐 것이다. 그 밖에는 <b>지금 놓인 레코드의 지문</b>을
    그 자리에서 읽어 둔 지문과 견준다(커서를 옮기지 않고 볼 수 있다). 같으면 커서만 옮겨진 것으로 보고
    선택만 지금 맞춘 뒤 다시 읽기는 메시지 루프로 미뤄 한 번으로 합친다 — 앱이 연달아 옮겨 다녀도 옮길 때마다
    전 레코드를 읽지 않는다. 다르면(다시 정렬·다시 조회) 곧바로 다시 읽는다. 읽어 둔 지문이 없는 행
    (보일 때만 읽는 컨트롤)은 가릴 수 없으므로 곧바로 다시 읽는다.
    미뤄 둔 다시 읽기는 생략하지 않는다 — 지금 놓인 레코드는 그대로인데 다른 레코드만 달라진 경우를 그것이 맞춘다. }
  var LEditEnded := FEditEnded;
  FEditEnded := False;

  var LOnlyMoved := False;
  if not LEditEnded and Active and (DataSet <> nil) and (DataSet.State = dsBrowse) and
     (DataSet.RecordCount = FLoadedCount) then
  begin
    var LKnown: Cardinal;
    LOnlyMoved := FRowHashes.TryGetValue(DataSetCurrentRow(DataSet), LKnown) and
      (LKnown = RecordFingerprint(DataSet));
  end;

  if not LOnlyMoved then
  begin
    Rebuild;

    Exit;
  end;

  FStale := True;
  if not FDeferred then
  begin
    FDeferred := True;
    TThread.ForceQueue(nil, DeferredRebuild);
  end;

  SyncSelection;
end;

procedure TDbListLink.RowEntered(ARow: Integer);
begin
  // 목록을 채우며 읽는 행의 지문을 적어 둔다(DataSetChanged 참조).
  if FReading and (DataSet <> nil) then
  begin
    FRowHashes.AddOrSetValue(ARow, RecordFingerprint(DataSet));
  end;
end;

procedure TDbListLink.DataSetScrolled(ADistance: Integer);
begin
  // 주의: 조상은 스크롤을 DataSetChanged 로 넘긴다 — 한 칸 옮길 때마다 전 레코드를 다시 읽게 된다.
  SyncSelection;
end;

procedure TDbListLink.EditingChanged;
begin
  // 편집이 끝났다(Post·Cancel) — 곧이어 오는 「바뀌었다」는 내용이 바뀐 것이다.
  if not Editing then
  begin
    FEditEnded := True;
  end;

  if Editing or not FStale or FDeferred or not Usable then
  begin
    Exit;
  end;

  { 주의: 여기서 바로 읽지 않는다. 이 통지는 Post·Cancel 의 한가운데(상태만 바뀌고 버퍼는 아직 맞춰지지 않은
    때)에 온다 — 그 틈에 커서를 옮기면 방금 넣은 레코드의 자리를 잃는다. 보통은 곧이어 오는
    DataSetChanged 가 읽고, 그것이 오지 않는 데이터셋을 위해 메시지 루프로 한 번 미뤄 둔다. }
  FDeferred := True;
  TThread.ForceQueue(nil, DeferredRebuild);
end;

procedure TDbListLink.DeferredRebuild;
begin
  FDeferred := False;

  if FStale then
  begin
    Rebuild;
  end;
end;

procedure TDbListLink.LayoutChanged;
begin
  if FReading or FSyncing then
  begin
    Exit;
  end;

  Rebuild;
end;

procedure TDbListLink.RecordChanged(AField: TField);
begin
  if FReading or FSyncing then
  begin
    Exit;
  end;

  Rebuild;
end;

procedure TDbListLink.Rebuild;
begin
  if FReading or not Usable or (csLoading in FControl.ComponentState) then
  begin
    Exit;
  end;

  var LActive := Active and (DataSet <> nil);

  { 주의: 훑을 수 있는 것은 탐색 상태뿐이다. 편집·삽입 중에 커서를 옮기면 미완성 편집이 확정되고,
    키 설정 같은 중간 상태에서는 옮기는 것 자체가 그 상태를 깬다. }
  if LActive and (DataSet.State <> dsBrowse) then
  begin
    FStale := True;
    Exit;
  end;

  FStale := False;
  FRowHashes.Clear;
  FReading := True;
  try
    Inc(FRebuildCount);

    if not LActive then
    begin
      FCursor := nil;
      FCursorDataSet := nil;
      FOnLoad(nil, 0);
    end
    else
    begin
      // 목록은 전 레코드를 한 번에 보인다 — 나눠 가져오는 데이터셋이면 남은 행을 마저 가져온 뒤에 센다.
      FetchAllRows(DataSet);

      var LCursor := Cursor;
      LCursor.BeginScan;
      try
        FOnLoad(LCursor, Max(0, LCursor.RecordCount));

        { 주의: 보일 때만 읽는 컨트롤(섬네일·타임라인)은 채울 때 행을 읽지 않는다 — 지문이 없으면 커서 이동과
          내용 변경을 가릴 수 없어 옮길 때마다 다시 읽게 된다. 읽지 않은 행은 여기서 한 번 훑어 지문만 적는다
          (같은 스캔 안이라 앱에는 보이지 않는다). }
        for var LRow := 0 to LCursor.RecordCount - 1 do
        begin
          if not FRowHashes.ContainsKey(LRow) then
          begin
            LCursor.MoveTo(LRow);
            if LCursor.RecNo = LRow then
            begin
              FRowHashes.AddOrSetValue(LRow, RecordFingerprint(DataSet));
            end;
          end;
        end;
      finally
        LCursor.EndScan;
      end;
    end;
  finally
    FReading := False;
  end;

  FLoadedCount := -1;
  if LActive then
  begin
    FLoadedCount := DataSet.RecordCount;
  end;

  SyncSelection;
end;

function TDbListLink.SeekRow(ARow: Integer): Boolean;
begin
  var LCursor := Cursor;
  LCursor.MoveTo(ARow);
  Result := LCursor.RecNo = ARow;
end;

procedure TDbListLink.SyncSelection;
begin
  if FReading or FSyncing or not Usable or not Assigned(FOnSelectRow) then
  begin
    Exit;
  end;

  { 주의: 창이 생기기 전에는 맞추지 않는다 — 선택을 옮기면 컨트롤이 「보이게 스크롤」하려고 클라이언트 크기를
    묻고, 부모가 아직 없으면 그 물음이 예외다. 창이 생길 때 컨트롤이 다시 부른다. }
  if not FControl.HandleAllocated then
  begin
    Exit;
  end;

  var LRow := -1;
  if Active and (DataSet <> nil) then
  begin
    LRow := DataSetCurrentRow(DataSet);
  end;

  FSyncing := True;
  try
    FOnSelectRow(LRow);
  finally
    FSyncing := False;
  end;
end;

procedure TDbListLink.UserSelected(ARow: Integer);
begin
  if FReading or FSyncing or (ARow < 0) or not Usable then
  begin
    Exit;
  end;

  if not Active or (DataSet = nil) then
  begin
    Exit;
  end;

  if DataSet.State <> dsBrowse then
  begin
    SyncSelection;
    Exit;
  end;

  if DataSetCurrentRow(DataSet) = ARow then
  begin
    Exit;
  end;

  FSyncing := True;
  try
    DataSet.RecNo := ARow + 1;
  finally
    FSyncing := False;

    // 옮기지 못했으면(BeforeScroll 이 막았다) 선택이 실제 현재 레코드로 돌아간다.
    SyncSelection;
  end;
end;

function TDbListLink.FieldIndices(const ANames: TArray<string>): TArray<Integer>;
begin
  SetLength(Result, Length(ANames));

  var LCursor := Cursor;
  for var I := 0 to High(ANames) do
  begin
    Result[I] := LCursor.IndexOfField(ANames[I]);
  end;
end;

function TDbListLink.FieldLabel(AFieldIndex: Integer; const AName: string): string;
begin
  Result := AName;

  if (DataSet <> nil) and (AFieldIndex >= 0) and (AFieldIndex < DataSet.FieldCount) then
  begin
    Result := DataSet.Fields[AFieldIndex].DisplayLabel;
  end;
end;

function TDbListLink.VisibleFieldNames: TArray<string>;
begin
  Result := nil;

  if DataSet = nil then
  begin
    Exit;
  end;

  for var I := 0 to DataSet.FieldCount - 1 do
  begin
    if DataSet.Fields[I].Visible then
    begin
      Result := Result + [DataSet.Fields[I].FieldName];
    end;
  end;
end;

function TDbListLink.CurrentDateTime(AFieldIndex: Integer): TDateTime;
begin
  Result := 0;

  if (DataSet = nil) or (AFieldIndex < 0) or (AFieldIndex >= DataSet.FieldCount) then
  begin
    Exit;
  end;

  var LField := DataSet.Fields[AFieldIndex];
  if LField.IsNull then
  begin
    Exit;
  end;

  { 주의: 글자 필드에 날짜가 아닌 값이 들어 있으면 변환이 예외다. 이 호출은 데이터셋 통지 안에서 돌므로
    예외를 올리면 Post·Open 이 실패한 것으로 보인다 — 그 레코드만 0 으로 둔다. }
  try
    Result := FieldAsDateTime(LField);
  except
    on EConvertError do
    begin
      Result := 0;
    end;

    on EDatabaseError do
    begin
      Result := 0;
    end;
  end;
end;

function TDbListLink.CurrentFloat(AFieldIndex: Integer): Double;
begin
  Result := 0;

  if (DataSet = nil) or (AFieldIndex < 0) or (AFieldIndex >= DataSet.FieldCount) then
  begin
    Exit;
  end;

  var LField := DataSet.Fields[AFieldIndex];
  if LField.IsNull then
  begin
    Exit;
  end;

  // 주의: CurrentDateTime 과 같은 까닭으로 변환 실패를 올리지 않는다.
  try
    Result := LField.AsFloat;
  except
    on EConvertError do
    begin
      Result := 0;
    end;

    on EDatabaseError do
    begin
      Result := 0;
    end;
  end;
end;

function TDbListLink.ReadBytes(ARow: Integer; const AFieldName: string): TBytes;
begin
  Result := nil;

  if not Usable or not Active or (DataSet = nil) or (ARow < 0) then
  begin
    Exit;
  end;

  var LField := DataSet.FindField(AFieldName);
  if LField = nil then
  begin
    Exit;
  end;

  { 그리는 중에 불린다 — 스캔이 끝나며 나가는 통지를 다시 읽기로 받지 않게 읽는 중 표시를 세운다.
    다시 읽기 안에서 불려도 바깥의 표시를 지우지 않도록 이전 값을 되돌린다. }
  var LPrev := FReading;
  FReading := True;
  try
    var LCursor := Cursor;
    LCursor.BeginScan;
    try
      if SeekRow(ARow) then
      begin
        Result := LField.AsBytes;
      end;
    finally
      LCursor.EndScan;
    end;
  finally
    FReading := LPrev;
  end;
end;

{$ENDREGION}

{$REGION 'TDbListView'}

constructor TDbListView.Create(AOwner: TComponent);
begin
  inherited;

  FLink := TDbListLink.Create(Self, LoadRecords, SelectRow);

  { 조상에는 선택이 바뀔 때 불리는 가상 메서드가 없다 — 이벤트 자리를 우리가 쓰고 앱의 핸들러는 뒤에 부른다. }
  inherited OnSelect := HandleSelect;
end;

destructor TDbListView.Destroy;
begin
  { 주의: 조상보다 먼저 끊는다 — 해체 도중에 데이터셋 통지가 들어오면 반쯤 없어진 항목을 다시 만든다. }
  FreeAndNil(FLink);

  inherited;
end;

procedure TDbListView.CreateWnd;
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDbListView.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDbListView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDbListView.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbListView.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

procedure TDbListView.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDbListView.SetCaptionField(const AValue: string);
begin
  if FCaptionField = AValue then
  begin
    Exit;
  end;

  FCaptionField := AValue;
  FLink.Rebuild;
end;

procedure TDbListView.SetSubItemFields(const AValue: string);
begin
  if FSubItemFields = AValue then
  begin
    Exit;
  end;

  FSubItemFields := AValue;
  FLink.Rebuild;
end;

procedure TDbListView.ReloadRecords;
begin
  FLink.Rebuild;
end;

function TDbListView.RecordOfItem(AItemIndex: Integer): Integer;
begin
  Result := -1;

  { 항목은 레코드 차례대로 넣으므로 「넣은 순서」가 곧 레코드 순번이다 — 정렬·끌어 옮기기로 자리가 바뀌어도 남는다. }
  if (AItemIndex >= 0) and (AItemIndex < Items.Count) then
  begin
    Result := Items[AItemIndex].Seq;
  end;
end;

function TDbListView.ItemOfRecord(ARow: Integer): Integer;
begin
  Result := -1;

  if (ARow < 0) or (ARow >= Items.Count) then
  begin
    Exit;
  end;

  // 정렬하지 않았으면 제자리에 있다 — 대부분은 여기서 끝난다.
  if Items[ARow].Seq = ARow then
  begin
    Exit(ARow);
  end;

  for var I := 0 to Items.Count - 1 do
  begin
    if Items[I].Seq = ARow then
    begin
      Exit(I);
    end;
  end;
end;

procedure TDbListView.HandleSelect(ASender: TObject);
begin
  if FLink <> nil then
  begin
    FLink.UserSelected(RecordOfItem(SelectedIndex));
  end;

  if Assigned(FUserOnSelect) then
  begin
    FUserOnSelect(Self);
  end;
end;

procedure TDbListView.SelectRow(ARow: Integer);
begin
  SelectedIndex := ItemOfRecord(ARow);
end;

procedure TDbListView.SyncColumns(const ANames: TArray<string>; const AIndices: TArray<Integer>);
begin
  // 앱이 만든 컬럼이 있으면 그대로 둔다.
  if (Columns.Count > 0) and (FAutoColumnKey = '') then
  begin
    Exit;
  end;

  { 필드 구성이 그대로면 다시 만들지 않는다 — 다시 읽을 때마다 사용자가 끌어 맞춘 컬럼 폭이 처음으로 돌아간다. }
  var LKey := string.Join(';', ANames);
  if (LKey = FAutoColumnKey) and (Columns.Count = Length(ANames)) then
  begin
    Exit;
  end;

  Columns.BeginUpdate;
  try
    Columns.Clear;

    for var I := 0 to High(ANames) do
    begin
      var LWidth := 80;
      if AIndices[I] >= 0 then
      begin
        LWidth := EnsureRange(FLink.DataSet.Fields[AIndices[I]].DisplayWidth * 8 + 16, 60, 240);
      end;

      Columns.Add(FLink.FieldLabel(AIndices[I], ANames[I]), LWidth);
    end;
  finally
    Columns.EndUpdate;
  end;

  FAutoColumnKey := LKey;
end;

procedure TDbListView.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  // 항목을 새로 넣으면 정렬이 풀린 순서가 된다 — 걸려 있던 정렬을 끝에서 다시 건다.
  var LSort := SortLevels;

  BeginUpdate;
  try
    Items.BeginUpdate;
    try
      Items.Clear;

      if ACursor <> nil then
      begin
        var LNames: TArray<string>;
        if (FCaptionField = '') and (FSubItemFields = '') then
        begin
          LNames := FLink.VisibleFieldNames;
        end
        else
        begin
          LNames := [FCaptionField] + SplitFieldNames(FSubItemFields);
        end;

        var LIndices := FLink.FieldIndices(LNames);
        SyncColumns(LNames, LIndices);

        for var LRow := 0 to ACount - 1 do
        begin
          var LCaption := '';
          if Length(LIndices) > 0 then
          begin
            LCaption := ACursor.GetAsStringAt(LRow, LIndices[0]);
          end;

          var LItem := Items.Add(LCaption);
          for var I := 1 to High(LIndices) do
          begin
            LItem.SubItems.Add(ACursor.GetAsStringAt(LRow, LIndices[I]));
          end;
        end;
      end;
    finally
      Items.EndUpdate;
    end;

    if Length(LSort) > 0 then
    begin
      SetSortLevels(LSort);
    end;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

{$REGION 'TDbCardView'}

constructor TDbCardView.Create(AOwner: TComponent);
begin
  inherited;

  FLink := TDbListLink.Create(Self, LoadRecords, SelectRow);

  // 카드의 값은 조상이 이벤트로만 묻는다 — 그 자리를 우리가 쓰고 앱의 핸들러는 뒤에 부른다.
  inherited OnGetValue := HandleGetValue;
end;

destructor TDbCardView.Destroy;
begin
  // 주의: 조상보다 먼저 끊는다 — 해체 도중의 데이터셋 통지가 카드를 다시 만들지 않게 한다.
  FreeAndNil(FLink);

  inherited;
end;

procedure TDbCardView.CreateWnd;
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDbCardView.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDbCardView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDbCardView.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbCardView.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

function TDbCardView.GetSelectedIndex: Integer;
begin
  Result := inherited SelectedIndex;
end;

procedure TDbCardView.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDbCardView.SetCaptionField(const AValue: string);
begin
  if FCaptionField = AValue then
  begin
    Exit;
  end;

  FCaptionField := AValue;
  FLink.Rebuild;
end;

procedure TDbCardView.SetDataFields(const AValue: string);
begin
  if FDataFields = AValue then
  begin
    Exit;
  end;

  FDataFields := AValue;
  FLink.Rebuild;
end;

procedure TDbCardView.SetSelectedIndex(AValue: Integer);
begin
  inherited SelectedIndex := AValue;

  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbCardView.ReloadRecords;
begin
  FLink.Rebuild;
end;

procedure TDbCardView.UIAElementInvoke(const AId: Integer);
begin
  inherited;

  // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbCardView.UIAElementSelect(const AId: Integer);
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbCardView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 조상의 선택 세터는 가상이 아니다 — 키와 마우스로 바뀐 선택은 입력이 끝난 자리에서 데이터셋에 알린다. }
  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbCardView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton = mbLeft) and (FLink <> nil) then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbCardView.HandleGetValue(ASender: TObject; ACardIndex, AFieldIndex: Integer; var AValue: string);
begin
  if (ACardIndex >= 0) and (ACardIndex < Length(FValues)) and
     (AFieldIndex >= 0) and (AFieldIndex < Length(FValues[ACardIndex])) then
  begin
    AValue := FValues[ACardIndex][AFieldIndex];
  end;

  if Assigned(FUserOnGetValue) then
  begin
    FUserOnGetValue(Self, ACardIndex, AFieldIndex, AValue);
  end;
end;

procedure TDbCardView.SelectRow(ARow: Integer);
begin
  inherited SelectedIndex := ARow;
end;

procedure TDbCardView.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  var LValues: TArray<TArray<string>> := nil;

  BeginUpdate;
  try
    if ACursor <> nil then
    begin
      var LNames: TArray<string>;
      var LTitle := -1;
      if (FCaptionField = '') and (FDataFields = '') then
      begin
        LNames := FLink.VisibleFieldNames;
      end
      else
      if FCaptionField <> '' then
      begin
        LNames := [FCaptionField] + SplitFieldNames(FDataFields);
        LTitle := 0;
      end
      else
      begin
        LNames := SplitFieldNames(FDataFields);
      end;

      var LIndices := FLink.FieldIndices(LNames);

      { 필드 구성이 그대로면 줄 이름을 다시 쓰지 않는다 — 쓸 때마다 조상이 다시 그린다. }
      var LKey := string.Join(';', LNames) + '|' + IntToStr(LTitle);
      if (LKey <> FLineKey) or (Fields.Count <> Length(LNames)) then
      begin
        Fields.BeginUpdate;
        try
          Fields.Clear;
          for var I := 0 to High(LNames) do
          begin
            Fields.Add(FLink.FieldLabel(LIndices[I], LNames[I]));
          end;
        finally
          Fields.EndUpdate;
        end;

        TitleField := LTitle;
        FLineKey := LKey;
      end;

      SetLength(LValues, ACount);
      for var LRow := 0 to ACount - 1 do
      begin
        SetLength(LValues[LRow], Length(LIndices));
        for var I := 0 to High(LIndices) do
        begin
          LValues[LRow][I] := ACursor.GetAsStringAt(LRow, LIndices[I]);
        end;
      end;
    end;

    FValues := LValues;
    CardCount := Length(FValues);
    Invalidate;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

{$REGION 'TDbThumbView'}

constructor TDbThumbView.Create(AOwner: TComponent);
begin
  inherited;

  FLink := TDbListLink.Create(Self, LoadRecords, SelectRow);

  { 주의: 조상의 가상 모드로 항목을 공급한다. 항목을 조상에 넣어 두는 길은 통째로 비우는 것 말고는 고칠 방법이
    없어, 레코드 하나가 바뀔 때마다 스크롤이 맨 위로 가고 썸네일을 전부 다시 만든다. }
  inherited OnGetItem := HandleGetItem;
  inherited OnGetThumbnailData := HandleGetThumbnailData;
  inherited OnSelectionChange := HandleSelectionChange;
end;

destructor TDbThumbView.Destroy;
begin
  // 주의: 조상보다 먼저 끊는다 — 해체 도중의 데이터셋 통지가 항목을 다시 만들지 않게 한다.
  FreeAndNil(FLink);

  inherited;
end;

procedure TDbThumbView.CreateWnd;
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDbThumbView.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDbThumbView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDbThumbView.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbThumbView.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

procedure TDbThumbView.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDbThumbView.SetCaptionField(const AValue: string);
begin
  if FCaptionField = AValue then
  begin
    Exit;
  end;

  FCaptionField := AValue;
  FLink.Rebuild;
end;

procedure TDbThumbView.SetImageField(const AValue: string);
begin
  if FImageField = AValue then
  begin
    Exit;
  end;

  FImageField := AValue;
  FLink.Rebuild;
end;

procedure TDbThumbView.SetPathField(const AValue: string);
begin
  if FPathField = AValue then
  begin
    Exit;
  end;

  FPathField := AValue;
  FLink.Rebuild;
end;

procedure TDbThumbView.SetSubCaptionField(const AValue: string);
begin
  if FSubCaptionField = AValue then
  begin
    Exit;
  end;

  FSubCaptionField := AValue;
  FLink.Rebuild;
end;

procedure TDbThumbView.ReloadRecords;
begin
  FLink.Rebuild;
end;

procedure TDbThumbView.HandleGetItem(ASender: TObject; AIndex: Integer; var AItem: TThumbItem);
begin
  if (AIndex >= 0) and (AIndex < Length(FItems)) then
  begin
    AItem := FItems[AIndex];
  end;

  if Assigned(FUserOnGetItem) then
  begin
    FUserOnGetItem(Self, AIndex, AItem);
  end;
end;

procedure TDbThumbView.HandleGetThumbnailData(ASender: TObject; const AKey: string; var AData: TBytes);
begin
  if (FLink <> nil) and (FImageField <> '') and AKey.StartsWith(CBlobKeyPrefix) then
  begin
    var LRow := StrToIntDef(AKey.Substring(Length(CBlobKeyPrefix)), -1);
    AData := FLink.ReadBytes(LRow, FImageField);
  end;

  if Assigned(FUserOnGetThumbnailData) then
  begin
    FUserOnGetThumbnailData(Self, AKey, AData);
  end;
end;

procedure TDbThumbView.HandleSelectionChange(ASender: TObject);
begin
  if FLink <> nil then
  begin
    FLink.UserSelected(SelectedIndex);
  end;

  if Assigned(FUserOnSelectionChange) then
  begin
    FUserOnSelectionChange(Self);
  end;
end;

procedure TDbThumbView.SelectRow(ARow: Integer);
begin
  if ARow >= Count then
  begin
    ARow := -1;
  end;

  // 같은 자리면 건드리지 않는다 — 조상의 세터는 같은 값에도 선택 이벤트를 낸다.
  if SelectedIndex <> ARow then
  begin
    SelectedIndex := ARow;
  end;
end;

procedure TDbThumbView.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  var LItems: TArray<TThumbItem> := nil;
  var LBlob := False;

  if ACursor <> nil then
  begin
    var LCaption := ACursor.IndexOfField(FCaptionField);
    var LSubCaption := ACursor.IndexOfField(FSubCaptionField);
    var LPath := ACursor.IndexOfField(FPathField);
    LBlob := (LPath < 0) and (ACursor.IndexOfField(FImageField) >= 0);

    SetLength(LItems, ACount);
    for var LRow := 0 to ACount - 1 do
    begin
      var LItem := Default(TThumbItem);
      LItem.Tag := LRow;
      LItem.Caption := ACursor.GetAsStringAt(LRow, LCaption);
      LItem.SubCaption := ACursor.GetAsStringAt(LRow, LSubCaption);

      if LPath >= 0 then
      begin
        LItem.Source := tsFile;
        LItem.Key := ACursor.GetAsStringAt(LRow, LPath);
        if LCaption < 0 then
        begin
          LItem.Caption := ExtractFileName(LItem.Key);
        end;
      end
      else
      if LBlob then
      begin
        LItem.Source := tsData;
        LItem.Key := CBlobKeyPrefix + IntToStr(LRow);
      end;

      LItems[LRow] := LItem;
    end;
  end;

  BeginUpdate;
  try
    FItems := LItems;
    VirtualCount := Length(FItems);

    if LBlob then
    begin
      Refresh;
    end
    else
    begin
      Invalidate;
    end;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

{$REGION 'TDbTimeLine'}

constructor TDbTimeLine.Create(AOwner: TComponent);
begin
  inherited;

  FLink := TDbListLink.Create(Self, LoadRecords, SelectRow);

  { 주의: 조상의 가상 모드로 항목을 공급한다 — 항목을 조상에 넣어 두면 다시 읽을 때마다 비워야 하고,
    비우면 스크롤이 맨 위로 돌아간다. }
  inherited OnGetItem := HandleGetItem;
end;

destructor TDbTimeLine.Destroy;
begin
  // 주의: 조상보다 먼저 끊는다 — 해체 도중의 데이터셋 통지가 항목을 다시 만들지 않게 한다.
  FreeAndNil(FLink);

  inherited;
end;

procedure TDbTimeLine.CreateWnd;
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDbTimeLine.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDbTimeLine.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDbTimeLine.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbTimeLine.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

function TDbTimeLine.GetSelectedIndex: Integer;
begin
  Result := inherited SelectedIndex;
end;

procedure TDbTimeLine.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDbTimeLine.SetDescriptionField(const AValue: string);
begin
  if FDescriptionField = AValue then
  begin
    Exit;
  end;

  FDescriptionField := AValue;
  FLink.Rebuild;
end;

procedure TDbTimeLine.SetEndTimeField(const AValue: string);
begin
  if FEndTimeField = AValue then
  begin
    Exit;
  end;

  FEndTimeField := AValue;
  FLink.Rebuild;
end;

procedure TDbTimeLine.SetTimeField(const AValue: string);
begin
  if FTimeField = AValue then
  begin
    Exit;
  end;

  FTimeField := AValue;
  FLink.Rebuild;
end;

procedure TDbTimeLine.SetTitleField(const AValue: string);
begin
  if FTitleField = AValue then
  begin
    Exit;
  end;

  FTitleField := AValue;
  FLink.Rebuild;
end;

procedure TDbTimeLine.SetSelectedIndex(AValue: Integer);
begin
  // 조상의 세터는 위쪽 범위를 보지 않는다 — 없는 항목을 고른 채로 두지 않는다.
  if AValue >= Count then
  begin
    AValue := -1;
  end;

  inherited SelectedIndex := AValue;

  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbTimeLine.ReloadRecords;
begin
  FLink.Rebuild;
end;

procedure TDbTimeLine.UIAElementInvoke(const AId: Integer);
begin
  inherited;

  // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbTimeLine.UIAElementSelect(const AId: Integer);
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbTimeLine.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 조상의 선택 세터는 가상이 아니다 — 키와 마우스로 바뀐 선택은 입력이 끝난 자리에서 데이터셋에 알린다. }
  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbTimeLine.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton = mbLeft) and (FLink <> nil) then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDbTimeLine.HandleGetItem(ASender: TObject; AIndex: Integer; var AItem: TTimelineItem);
begin
  if (AIndex >= 0) and (AIndex < Length(FItems)) then
  begin
    AItem := FItems[AIndex];
  end;

  if Assigned(FUserOnGetItem) then
  begin
    FUserOnGetItem(Self, AIndex, AItem);
  end;
end;

procedure TDbTimeLine.SelectRow(ARow: Integer);
begin
  if ARow >= Count then
  begin
    ARow := -1;
  end;

  inherited SelectedIndex := ARow;
end;

procedure TDbTimeLine.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  var LItems: TArray<TTimelineItem> := nil;

  if ACursor <> nil then
  begin
    var LTime := ACursor.IndexOfField(FTimeField);
    var LEndTime := ACursor.IndexOfField(FEndTimeField);
    var LTitle := ACursor.IndexOfField(FTitleField);
    var LDescription := ACursor.IndexOfField(FDescriptionField);

    SetLength(LItems, ACount);
    for var LRow := 0 to ACount - 1 do
    begin
      var LItem := Default(TTimelineItem);
      LItem.Tag := LRow;

      if FLink.SeekRow(LRow) then
      begin
        LItem.Time := FLink.CurrentDateTime(LTime);
        LItem.EndTime := FLink.CurrentDateTime(LEndTime);
        if LItem.EndTime <> 0 then
        begin
          LItem.Kind := tikRange;
        end;

        LItem.Title := ACursor.GetAsString(LTitle);
        LItem.Description := ACursor.GetAsString(LDescription);
      end;

      LItems[LRow] := LItem;
    end;
  end;

  BeginUpdate;
  try
    FItems := LItems;
    VirtualCount := Length(FItems);
    Invalidate;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

{$REGION 'TDbMiniChart'}

constructor TDbMiniChart.Create(AOwner: TComponent);
begin
  inherited;

  // 데이터셋의 현재 레코드를 차트에서 강조한다.
  FLink := TDbListLink.Create(Self, LoadRecords, SelectRow);
end;

destructor TDbMiniChart.Destroy;
begin
  // 주의: 조상보다 먼저 끊는다 — 해체 도중의 데이터셋 통지가 계열을 다시 채우지 않게 한다.
  FreeAndNil(FLink);

  inherited;
end;

procedure TDbMiniChart.SelectRow(ARow: Integer);
begin
  MarkedPoint := ARow;
end;

procedure TDbMiniChart.CreateWnd;
begin
  inherited;

  // 창이 생기기 전에 묶였으면 강조를 맞출 기회가 없었다 — 여기서 맞춘다.
  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDbMiniChart.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDbMiniChart.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDbMiniChart.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbMiniChart.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

procedure TDbMiniChart.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDbMiniChart.SetCategoryField(const AValue: string);
begin
  if FCategoryField = AValue then
  begin
    Exit;
  end;

  FCategoryField := AValue;
  FLink.Rebuild;
end;

procedure TDbMiniChart.SetValueField(const AValue: string);
begin
  if FValueField = AValue then
  begin
    Exit;
  end;

  FValueField := AValue;
  FLink.Rebuild;
end;

procedure TDbMiniChart.ReloadRecords;
begin
  FLink.Rebuild;
end;

procedure TDbMiniChart.Click;
begin
  inherited;

  // 레코드에서 온 것은 첫 계열뿐이다 — 다른 계열의 지점은 레코드와 짝이 없다.
  if (FLink <> nil) and (HoverSeries = 0) and (HoverPoint >= 0) then
  begin
    FLink.UserSelected(HoverPoint);
  end;
end;

procedure TDbMiniChart.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  var LValues: TArray<Double> := nil;
  var LCategories: TArray<string> := nil;

  if ACursor <> nil then
  begin
    var LValue := ACursor.IndexOfField(FValueField);
    var LCategory := ACursor.IndexOfField(FCategoryField);

    if LValue >= 0 then
    begin
      SetLength(LValues, ACount);
      SetLength(LCategories, ACount);

      for var LRow := 0 to ACount - 1 do
      begin
        if FLink.SeekRow(LRow) then
        begin
          LValues[LRow] := FLink.CurrentFloat(LValue);
          LCategories[LRow] := ACursor.GetAsString(LCategory);
        end;
      end;
    end;
  end;

  BeginUpdate;
  try
    // 계열이 없고 실을 값도 없으면 만들지 않는다 — 빈 계열이 범례에 이름 없는 칸으로 나온다.
    if (Series.Count = 0) and (Length(LValues) > 0) then
    begin
      Series.Add;
    end;

    if Series.Count > 0 then
    begin
      Series[0].SetValues(LValues);
    end;

    if FCategoryField <> '' then
    begin
      Categories.BeginUpdate;
      try
        Categories.Clear;
        for var LText in LCategories do
        begin
          Categories.Add(LText);
        end;
      finally
        Categories.EndUpdate;
      end;
    end;

    Invalidate;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

end.
