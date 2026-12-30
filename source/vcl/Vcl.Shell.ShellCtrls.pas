unit Vcl.Shell.ShellCtrls;

{ merged (tools\vclport\merge_units.py): Vcl.Shell.ShellCtrls, SCShellCore, SCShellListView, SCShellTreeView, SCShellTreeComboBox }
{ Delphi's Vcl.Shell.ShellCtrls names SC uses, for MoonCompiler (FPC):
  TShellFolder, one item of the shell namespace as Delphi models it - its
  item ID relative to the parent and absolute, and the IShellFolder it was
  created with (the parent's: display name and attributes are asked of it).
  The VCL's shell controls themselves are not here; SC has its own. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.ShlObj,
  SysUtils,
  Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.D2D1,
  Winapi.ShellAPI,
  Winapi.CommCtrl,
  System.Async,
  Vcl.Direct2D,
  System.UITypes,
  Vcl.WinControls,
  Vcl.ListView,
  Vcl.PropertyTypes,
  Vcl.TreeView,
  Vcl.ButtonEdit;
{$ENDREGION}

{ ---- Vcl.Shell.ShellCtrls ---- }


type
  TShellFolder = class
  private
    FParent: TShellFolder;
    FPIDL: PItemIDList;
    FFullPIDL: PItemIDList;
    FShellFolder: IShellFolder;
    function GetParentShellFolder: IShellFolder;
    function GetDisplayName: string;
    function GetPathName: string;
    function GetIsFolder: Boolean;
  public
    { ID is relative to AParent (absolute when AParent is nil); it is copied }
    constructor Create(AParent: TShellFolder; ID: PItemIDList; SF: IShellFolder);
    destructor Destroy; override;
    property AbsoluteID: PItemIDList read FFullPIDL;
    property RelativeID: PItemIDList read FPIDL;
    property Parent: TShellFolder read FParent;
    property ShellFolder: IShellFolder read FShellFolder;
    property ParentShellFolder: IShellFolder read GetParentShellFolder;
    property DisplayName: string read GetDisplayName;
    property PathName: string read GetPathName;
    property IsFolder: Boolean read GetIsFolder;
  end;


{ ---- SCShellCore ---- }


type
  /// <summary>
  ///   셸 항목의 특수 분류(탐색기식 트리에서 표시 필터링에 사용).
  ///   바탕화면 루트의 자식만 sikThisPC/sikNetwork 등으로 분류되고,
  ///   일반 파일시스템 폴더·파일은 sikNormal 이다.
  /// </summary>
  TShellItemKind = (
    sikNormal,
    sikThisPC,
    sikNetwork,
    sikLinux,
    sikRecycleBin,
    sikControlPanel,
    sikQuickAccess,
    sikOther
  );

  /// <summary>
  ///   셸 항목 하나를 나타내는 경량 노드.
  ///   DisplayName·PathName·IsFolder·SysIconIndex·Size·Modified·TypeName 과
  ///   AbsoluteID(절대 PIDL — 이 노드가 소유)를 보유한다.
  /// </summary>
  TShellNode = class
  private
    FAbsoluteID: PItemIDList;
    FDisplayName: string;
    FIsFolder: Boolean;
    FModified: TDateTime;
    FPathName: string;
    FSize: Int64;
    FSpecialKind: TShellItemKind;
    FSysIconIndex: Integer;
    FSysIconResolved: Boolean;
    FTypeName: string;

    function GetSysIconIndex: Integer;
  public
    destructor Destroy; override;
    /// <summary>절대 PIDL. 이 노드가 소유하며 소멸 시 CoTaskMemFree 로 해제된다.</summary>
    property AbsoluteID: PItemIDList read FAbsoluteID;
    /// <summary>셸에서 표시되는 이름.</summary>
    property DisplayName: string read FDisplayName;
    /// <summary>폴더 여부.</summary>
    property IsFolder: Boolean read FIsFolder;
    /// <summary>특수 분류(내 PC/네트워크/Linux/휴지통 등). 일반 항목은 sikNormal.</summary>
    property SpecialKind: TShellItemKind read FSpecialKind;
    /// <summary>파일 수정 시각. 폴더이거나 정보 조회 실패 시 0.</summary>
    property Modified: TDateTime read FModified;
    /// <summary>원시 파싱 이름. 파일시스템 항목은 전체 경로("C:\..."), 가상 폴더는 "::{GUID}". ParseDisplayName 으로 재해석 가능.</summary>
    property PathName: string read FPathName;
    /// <summary>파일 크기(바이트). 폴더 또는 조회 실패 시 -1.</summary>
    property Size: Int64 read FSize;
    /// <summary>시스템 이미지 리스트의 아이콘 인덱스.</summary>
    /// <remarks>
    ///   주의: <b>처음 읽을 때</b> 셸에 물어 캐시한다. 아이콘은 화면에 보이는 행에만 필요한데
    ///   열거 시점에 전부 조회하면 폴더 하나 여는 데 그 비용을 다 치른다
    ///   (System32 5184개 기준 1.2초). 목록은 대개 수십 행만 보인다.
    /// </remarks>
    property SysIconIndex: Integer read GetSysIconIndex;
    /// <summary>셸에서 반환하는 파일 형식 이름(예: "텍스트 문서").</summary>
    property TypeName: string read FTypeName;
  end;

/// <summary>APath 경로('' 이면 Desktop 루트)의 자식 셸 항목을 열거한다.</summary>
/// <param name="APath">열거할 폴더 경로. 빈 문자열이면 바탕화면 루트를 사용한다.</param>
/// <param name="AIncludeFiles">True 이면 파일도 포함, False 이면 폴더만 포함.</param>
/// <returns>
///   폴더 우선 · 이름순으로 정렬된 TShellNode 소유 리스트.
///   호출자가 Free 해야 한다.
/// </returns>
function EnumShellChildren(const APath: string; AIncludeFiles: Boolean): TObjectList<TShellNode>;

type
  /// <summary><see cref="EnumShellChildrenAsync"/> 의 결과를 받는 콜백. 메인 스레드에서 불린다.</summary>
  /// <remarks>
  ///   주의: <b>리스트를 <c>Free</c> 하지 않는다</b> — 콜백이 끝나면 호출한 쪽이 해제한다.
  ///   노드를 컨트롤로 넘길 거면 동기 판과 똑같이 <c>OwnsObjects := False</c> 로 내리고 옮긴다.
  /// </remarks>
  TShellEnumDoneProc = reference to procedure(AItems: TObjectList<TShellNode>);

/// <summary>
///   <see cref="EnumShellChildren"/> 을 <b>워커 스레드</b>에서 돌리고, 결과를 메인 스레드의
///   <paramref name="AOnDone"/> 으로 넘깁니다. 폴더를 여는 동안 UI 가 멈추지 않습니다.
/// </summary>
/// <param name="APath">열거할 폴더 경로. 빈 문자열이면 바탕화면 루트.</param>
/// <param name="AIncludeFiles">True 이면 파일도 포함, False 이면 폴더만.</param>
/// <param name="AAlive">
///   요청한 컨트롤의 생존 표식. 컨트롤이 소멸자에서 <c>Alive := False</c> 로 내리면 결과는
///   버려진다(<c>nil</c> 을 주면 검사하지 않는다).
/// </param>
/// <param name="AOnDone">결과를 받을 콜백. 메인 스레드에서 정확히 한 번 불린다.</param>
/// <remarks>
///   주의: <b>왜 「전체 열거」를 통째로 워커에 넣는가</b>: 비싼 것이 우리 코드가 아니라
///   <b>셸 COM 의 항목당 호출</b>이기 때문이다(386개 파일 폴더 216ms 중
///   <c>GetDisplayNameOf</c> 81ms · 형식 이름 79ms · 속성 24ms — 우리 코드는 합쳐서 5ms 미만).
///   더 빠르게 만들 길이 없으니 <b>UI 스레드에서 치우는 것</b>이 유일한 처방이다.
///   <para>주의: <b>PIDL 과 <c>IShellFolder</c> 는 스레드를 넘지 않는다</b> — 워커가 아파트를 열고,
///   바인딩·열거·정렬까지 그 안에서 끝낸 뒤 <see cref="TShellNode"/> 만 넘긴다(문자열과
///   PIDL 복사본뿐이라 넘겨도 안전하다).</para>
///   <para>주의: 결과 리스트는 콜백이 돌아온 뒤 <b>이 함수가</b> 해제한다. 버려질 때(표식이 내려간
///   경우)도 해제하므로 누수가 없다.</para>
/// </remarks>
procedure EnumShellChildrenAsync(const APath: string; AIncludeFiles: Boolean;
  const AAlive: IAliveToken; const AOnDone: TShellEnumDoneProc);

/// <summary>
///   셸 네임스페이스에서 <b>바로 위 부모</b>의 파싱 이름을 돌려줍니다.
///   올라갈 곳이 없으면(바탕화면 루트이거나 그 직속) 빈 문자열입니다.
/// </summary>
/// <param name="APath">지금 폴더의 파싱 이름. 전체 경로 또는 <c>"::{GUID}"</c>.</param>
/// <returns>부모의 파싱 이름. 부모가 바탕화면이거나 해석에 실패하면 빈 문자열.</returns>
/// <remarks>
///   주의: <b>경로 문자열을 자르면 안 된다</b> — <c>"C:\"</c> 의 부모는 상위 경로가 아니라
///   <b>「내 PC」</b>이고 그 부모가 바탕화면이다. <c>TPath.GetDirectoryName</c> 은
///   <c>"C:\"</c> 에서 빈 문자열을 주므로, 그 값으로 올라가면 <b>「내 PC」를 건너뛰고
///   두 단계</b> 올라간다(<c>C:\Users</c> → <c>C:\</c> → <b>바탕화면</b>).
///   <para>그래서 절대 PIDL 의 <b>마지막 SHITEMID 하나</b>만 떼어 부모를 구한다 — 가상 폴더·
///   드라이브·라이브러리에서 탐색기와 같은 한 단계가 된다.</para>
/// </remarks>
function ShellParentOf(const APath: string): string;

/// <summary>
///   셸 항목을 기본 동작으로 엽니다(탐색기에서 더블클릭한 것과 같습니다) —
///   문서는 연결 프로그램으로, 실행 파일은 실행됩니다.
/// </summary>
/// <remarks>
///   주의: <b>실제로 프로그램을 실행</b>합니다. 호출부는 사용자의 명시적 동작(더블클릭·메뉴
///   선택)에서만 부르고, 컨트롤에서는 opt-in 프로퍼티 뒤에 두십시오.
/// </remarks>
/// <param name="APath">파일 또는 폴더의 전체 경로. 가상 폴더("::{GUID}")는 열 수 없습니다.</param>
/// <returns>셸이 실행을 받아들였으면 True.</returns>
function ShellExecuteItem(const APath: string): Boolean;

/// <summary>
///   셸 항목의 <b>윈도우 기본 컨텍스트 메뉴</b>를 화면 좌표에 띄우고, 사용자가 고른
///   명령을 실행합니다(열기·보내기·속성·삭제 등 탐색기와 동일한 목록).
/// </summary>
/// <remarks>
///   주의: 메뉴에는 <b>삭제·이름 바꾸기처럼 되돌리기 어려운 명령</b>이 들어 있습니다.
///   컨트롤에서는 opt-in 프로퍼티 뒤에 두고 기본값은 꺼 두십시오.
/// </remarks>
/// <param name="AOwner">메뉴를 소유할 창 핸들. 0 이면 아무 것도 하지 않습니다.</param>
/// <param name="APath">대상 경로.</param>
/// <param name="AX">화면 X 좌표.</param>
/// <param name="AY">화면 Y 좌표.</param>
/// <returns>메뉴가 떴으면 True(명령을 골랐는지와 무관).</returns>
function ShowShellContextMenu(AOwner: HWND; const APath: string; AX, AY: Integer): Boolean;

/// <summary>
///   시스템 이미지 리스트 핸들을 반환합니다.
///   SHGetFileInfo 의 SHGFI_SYSICONINDEX 플래그를 이용해 Windows 가 관리하는
///   전역 이미지 리스트를 가져옵니다. 반환된 핸들은 시스템 소유이며 해제하지 않습니다.
/// </summary>
/// <param name="ALarge">True 이면 32×32 대형, False 이면 16×16 소형 아이콘 리스트.</param>
/// <returns>시스템 이미지 리스트 핸들. 실패 시 0.</returns>
function SystemImageList(ALarge: Boolean): HIMAGELIST;

/// <summary>
///   이름만으로 정한 시스템 아이콘 인덱스(TShellIconCache.IconBitmap 의 인자)를 반환합니다. 파일이 없어도 됩니다.
///   확장자마다 한 번만 셸에 묻습니다. 메인 스레드에서 부르십시오.
/// </summary>
function FileIconIndex(const AFileName: string; AFolder: Boolean): Integer;

/// <summary>
///   디스크에 있는 파일이나 폴더의 시스템 아이콘 인덱스를 반환합니다. 프로그램과 바로 가기는 제 아이콘입니다.
///   없는 파일은 FileIconIndex 와 같습니다.
/// </summary>
function DiskIconIndex(const AFileName: string): Integer;

type
  /// <summary>
  ///   셸 아이콘 D2D 비트맵 캐시. 트리·리스트 컨트롤이 컨트롤별로 보유한다.
  ///   디바이스 로스 시 Invalidate 로 캐시를 비운 뒤 다음 렌더에서 자동 재생성된다.
  /// </summary>
  TShellIconCache = class
private
  FCache: TDictionary<Int64, ID2D1Bitmap>;
public
  constructor Create;
  destructor Destroy; override;
  /// <summary>
  ///   시스템 아이콘 인덱스와 크기에 해당하는 D2D 비트맵을 반환합니다.
  ///   캐시 히트 시 즉시 반환. 미스 시 ImageList_GetIcon → WIC 변환 후 캐시.
  ///   변환 실패(nil) 도 캐시하여 동일 키의 반복 시도를 방지합니다.
  /// </summary>
  /// <param name="ASysIconIndex">시스템 이미지 리스트의 아이콘 인덱스.</param>
  /// <param name="ASizePx">요청 크기(픽셀). 크기에 맞는 시스템 이미지 리스트(소형 16/대형 32/특대 48/점보 256)를 선택해 고DPI에서도 선명합니다.</param>
  /// <param name="AD2D">비트맵 생성에 사용할 D2D 캔버스.</param>
  /// <returns>D2D 비트맵. 변환 실패 또는 캐시에 nil 저장된 경우 nil.</returns>
  function IconBitmap(ASysIconIndex, ASizePx: Integer; AD2D: TD2DCanvas): ID2D1Bitmap;
  /// <summary>
  ///   캐시를 전부 비웁니다. D2D 디바이스 로스(렌더타깃 재생성) 후 호출하십시오.
  /// </summary>
  procedure Invalidate;
end;

resourcestring
  SShellCoreEnumFailedFormat = '셸 열거 실패: %s (%s: %s)';


{ ---- SCShellListView ---- }


type
  /// <summary>
  ///   셸 폴더 내용을 표시하는 D2D 리스트 컨트롤.
  ///   TListView 를 확장해 시스템 아이콘 표시, 폴더 더블클릭 진입,
  ///   이름/크기/종류/수정일 4컬럼 상세 뷰를 제공한다.
  ///   RootFolder 가 변경되면 EnumShellChildren 으로 자식 항목을 열거한다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TShellListView = class(TListView)
  private
    FIconCache: TShellIconCache;
    FLastDeviceGen: Cardinal;
    FAllowExecute: Boolean;
    FAllowShellMenu: Boolean;
    FFileMask: string;
    FNameFilter: string;
    FRootFolder: string;
    FShowFiles: Boolean;
    FShowFolders: Boolean;
    FShowParentItem: Boolean;
    { <c>..</c> 줄을 실제로 냈는가 — 뿌리에 부모가 없으면 켜 두어도 내지 않는다. }
    FHasParentRow: Boolean;
    { <c>..</c> 줄에 쓸 폴더 아이콘 인덱스. 처음 쓸 때 한 번만 셸에 묻는다(-1 이면 아직). }
    FParentIconIndex: Integer;
    FAsyncLoad: Boolean;
    { 이 컨트롤이 아직 살아 있는가 — 워커의 결과가 돌아올 때 읽는다. }
    FAlive: IAliveToken;
    { 요청 일련번호. 늦게 도착한 옛 결과를 버리는 데 쓴다. }
    FLoadGen: Integer;
    FLoading: Boolean;
    { 마지막으로 열거한 폴더의 항목 전부(걸러 낸 것 포함)와 그 폴더·조건. 필터만 바뀌면 디스크를 다시 읽지 않고
      이것을 다시 거른다. 아이템의 Data 는 여기 든 노드를 가리키기만 한다. }
    FAllNodes: TObjectList<TShellNode>;
    FNodesFolder: string;
    FNodesShowFiles: Boolean;
    FNodesValid: Boolean;

    FOnFolderChanged: TNotifyEvent;
    FOnLoaded: TNotifyEvent;

    /// <summary>열거 결과를 아이템으로 옮긴다(동기·비동기 공통 경로).</summary>
    procedure FillItems(AKids: TObjectList<TShellNode>);
    /// <summary>들고 있는 열거 결과를 지금의 필터로 걸러 아이템으로 낸다.</summary>
    procedure BuildItemsFromNodes;
    /// <summary>필터가 바뀌었다 — 열거 결과가 지금 폴더의 것이면 다시 거르기만 하고, 아니면 다시 읽는다.</summary>
    procedure RefilterItems;
    /// <summary>이름이 FileMask 의 패턴 중 하나에 맞는지.</summary>
    function  MatchesMask(const AName: string): Boolean;
    procedure ReloadItems;
    procedure SetFileMask(const AValue: string);
    procedure SetNameFilter(const AValue: string);
    procedure SetRootFolder(const AValue: string);
    procedure SetShowFiles(AValue: Boolean);
    procedure SetShowFolders(AValue: Boolean);
    procedure SetShowParentItem(AValue: Boolean);
    { 지금 뿌리에 올라갈 부모가 있는가(파일 시스템 폴더이고 드라이브 루트가 아니다). }
    function  HasParentFolder: Boolean;
    /// <summary>생성자가 만든 네 칸(이름·크기·형식·수정한 날) 그대로면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    /// <remarks>주의: 칸 제목은 언어 키에서 오므로 쓰면 화면 문구가 실리고 언어를 바꿔도 따라가지 않는다.</remarks>
    function  IsColumnsStored: Boolean;
  protected
    /// <summary>
    ///   아이템 인덱스에 해당하는 시스템 아이콘 D2D 비트맵을 반환합니다.
    ///   ViewStyle 이 lvsLargeIcon 이면 32px, 그 외는 16px(96DPI 기준)로 요청합니다.
    ///   D2D 인스턴스 변화(디바이스 로스) 감지 시 캐시를 자동 무효화합니다.
    /// </summary>
    /// <param name="AIndex">아이템 인덱스(0-based).</param>
    /// <returns>D2D 아이콘 비트맵. 조회 실패 또는 D2D 미준비 시 nil.</returns>
    function  ItemIconBitmap(AIndex: Integer): ID2D1Bitmap; override;
    /// <summary>
    ///   아이템 더블클릭 처리. 선택 항목이 폴더이면 RootFolder 를 변경해 진입하고,
    ///   파일이면 inherited 를 호출해 OnItemDblClick 이벤트를 정상 발생시킵니다.
    /// </summary>
    procedure DblClick; override;
    /// <summary>
    ///   오른쪽 클릭 처리. <c>AllowShellMenu</c> 가 켜져 있고 선택 항목이 실제 경로이면
    ///   윈도우 기본 컨텍스트 메뉴를 띄웁니다.
    /// </summary>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>목록 적재가 끝났을 때 <see cref="OnLoaded"/> 를 발생시킵니다.</summary>
    procedure DoLoaded; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   선택 항목의 전체 경로. 선택이 없거나 셸 노드가 아니면 빈 문자열입니다.
    /// </summary>
    function  SelectedPath: string;

    /// <summary>
    ///   선택된 모든 항목의 전체 경로. <c>MultiSelect</c> 가 꺼져 있으면 최대 1개입니다.
    /// </summary>
    /// <returns>경로 배열. 폴더도 포함되므로 호출측에서 걸러 씁니다.</returns>
    function  SelectedPaths: TArray<string>;

    /// <summary>
    ///   부모 폴더로 이동합니다. 이미 최상위이면 아무 것도 하지 않습니다.
    /// </summary>
    procedure GoUp;

    /// <summary>
    ///   현재 폴더를 다시 읽습니다(파일이 외부에서 바뀐 뒤 갱신).
    /// </summary>
    procedure RefreshFolder;
    /// <summary>
    ///   지금 폴더를 워커 스레드에서 읽고 있는 중인지(<see cref="AsyncLoad"/> 가 켜졌을 때만
    ///   <c>True</c> 가 될 수 있습니다).
    /// </summary>
    /// <remarks>
    ///   주의: 적재 중에는 목록이 <b>비어 있다</b> — 옛 폴더의 내용을 남겨 두면 이미 딴 폴더로
    ///   옮겨 간 사용자가 그것을 지금 폴더로 읽는다. 「몇 개인가」를 묻기 전에 이 값을 본다.
    /// </remarks>
    property Loading: Boolean read FLoading;
    /// <summary>
    ///   현재 폴더(<see cref="RootFolder"/>)가 바뀐 뒤 발생합니다.
    /// </summary>
    /// <remarks>더블클릭으로 폴더에 들어가거나 <see cref="GoUp"/> 로 올라갈 때도 발생한다.</remarks>
    property OnFolderChanged: TNotifyEvent read FOnFolderChanged write FOnFolderChanged;
    /// <summary>목록 적재가 <b>끝났을 때</b> 발생합니다(동기·비동기 모두).</summary>
    /// <remarks>
    ///   주의: <see cref="AsyncLoad"/> 가 켜져 있으면 <see cref="RootFolder"/> 대입이 돌아온
    ///   <b>시점에는 목록이 비어 있다</b>. 항목을 세거나 고르는 일은 이 이벤트에서 한다.
    /// </remarks>
    property OnLoaded: TNotifyEvent read FOnLoaded write FOnLoaded;
  published
    property Columns stored IsColumnsStored;
    /// <summary>
    ///   표시할 파일 패턴. 세미콜론으로 여러 개(<c>*.txt;*.md</c>). 빈 값이면 모두 표시합니다.
    /// </summary>
    /// <remarks>
    ///   폴더는 이 값과 무관하게 항상 보인다 — 걸러 버리면 탐색을 할 수 없기 때문이다.
    /// </remarks>
    property FileMask: string read FFileMask write SetFileMask;

    /// <summary>
    ///   이름에 이 글자가 들어간 항목만 표시합니다(대소문자 무시). 빈 값이면 모두.
    /// </summary>
    /// <remarks>
    ///   <see cref="FileMask"/> 와 <b>함께(AND)</b> 걸린다 — 형식 필터를 유지한 채 검색하기
    ///   위해서다. 폴더에도 적용된다(탐색기의 검색과 같은 감각).
    /// </remarks>
    property NameFilter: string read FNameFilter write SetNameFilter;

    /// <summary>
    ///   파일을 더블클릭하면 <b>연결 프로그램으로 실행</b>할지 여부(기본 False).
    ///   주의: 켜면 실제로 프로그램이 실행되므로 의도적으로 켜는 화면에서만 사용하십시오.
    ///   폴더 더블클릭 진입은 이 값과 무관하게 항상 동작합니다.
    /// </summary>
    property AllowExecute: Boolean read FAllowExecute write FAllowExecute default False;

    /// <summary>
    ///   오른쪽 클릭 시 <b>윈도우 기본 컨텍스트 메뉴</b>를 띄울지 여부(기본 False).
    ///   주의: 메뉴에 삭제·이름 바꾸기가 들어 있습니다. 기본값이 꺼짐인 이유입니다.
    /// </summary>
    property AllowShellMenu: Boolean read FAllowShellMenu write FAllowShellMenu default False;

    /// <summary>
    ///   폴더를 <b>워커 스레드에서</b> 읽을지 여부(기본 <c>True</c>).
    /// </summary>
    /// <remarks>
    ///   주의: <b>비싼 것은 우리 코드가 아니라 셸 COM 이다</b>(386개 파일 폴더
    ///   216ms 중 <c>GetDisplayNameOf</c> 81ms · 형식 이름 79ms · 속성 24ms, 우리 코드는
    ///   합쳐서 5ms 미만). 더 빠르게 만들 길이 없어 <b>UI 스레드에서 치우는 것</b>이 처방이다.
    ///   네트워크 드라이브에서는 이 값이 초 단위라 켜 두지 않으면 창이 그대로 멈춘다.
    ///   <para>주의: <b>켜면 <see cref="RootFolder"/> 대입이 돌아온 시점에 목록이 비어 있다.</b>
    ///   바로 뒤에서 항목을 세거나 고르는 코드는 <see cref="OnLoaded"/> 로 옮긴다 —
    ///   그러지 않으면 「폴더를 열었는데 아무것도 없다」로 보인다.</para>
    ///   <para>적재 중에 다른 폴더를 요청하면 <b>늦게 도착한 옛 결과는 버린다</b>(일련번호로
    ///   판별). 폴더를 빠르게 연달아 누를 때 이전 폴더의 내용이 나중에 덮어쓰지 않는다.</para>
    /// </remarks>
    property AsyncLoad: Boolean read FAsyncLoad write FAsyncLoad default True;

    /// <summary>
    ///   표시할 셸 폴더 경로. 빈 문자열이면 바탕화면 루트.
    ///   값이 변경되면 아이템 목록을 자동으로 갱신합니다.
    ///   동일 경로를 재설정하면 갱신하지 않습니다(순환 갱신 방지).
    /// </summary>
    property RootFolder: string read FRootFolder write SetRootFolder;
    /// <summary>
    ///   True(기본값)이면 파일도 포함해 표시하고, False 이면 폴더만 표시합니다.
    ///   변경 시 목록을 자동으로 갱신합니다.
    /// </summary>
    property ShowFiles: Boolean read FShowFiles write SetShowFiles default True;
    /// <summary>
    ///   True(기본값)이면 하위 폴더도 함께 표시합니다. 변경 시 목록을 자동으로 갱신합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>끄면 이 컨트롤만으로는 폴더를 옮겨 다닐 수 없다</b> — 더블클릭으로 들어갈 폴더가
    ///   목록에 없기 때문이다. 옆에 폴더 트리를 두고 <b>목록에는 파일만</b> 맡기는 배치를 위한
    ///   것이다(그런 짝이 없는 화면에서 끄면 <see cref="GoUp"/> 말고는 길이 없다).
    /// </remarks>
    property ShowFolders: Boolean read FShowFolders write SetShowFolders default True;
    /// <summary>
    ///   목록 <b>맨 앞</b>에 상위 폴더로 올라가는 <c>..</c> 줄을 낼지. 기본 False.
    /// </summary>
    /// <remarks>
    ///   주의: <b><see cref="ShowFolders"/> 를 끈 화면을 위한 것이다</b> — 폴더가 목록에 없으면
    ///   더블클릭으로 올라갈 곳도 없어져, <see cref="GoUp"/> 을 부를 길이 화면에서 사라진다.
    ///   <para>주의: <b>올라갈 곳이 없으면 켜 두어도 내지 않는다</b> — 드라이브 루트나 가상 폴더에서
    ///   <c>..</c> 만 덩그러니 서면 눌러도 아무 일이 없다.</para>
    ///   <para>주의: 이 줄은 셸 노드가 아니다(<c>Data</c> 가 <c>nil</c>). <see cref="SelectedPath"/>·
    ///   <see cref="SelectedPaths"/> 는 그래서 이 줄을 저절로 건너뛴다.</para>
    /// </remarks>
    property ShowParentItem: Boolean read FShowParentItem write SetShowParentItem default False;
  end;


{ ---- SCShellTreeView ---- }


type
  TShellTreeView = class;

  /// <summary>
  ///   바탕화면 루트 특수 노드(Linux/휴대기기/네트워크) 표시 여부 그룹 프로퍼티.
  ///   값은 소유 트리의 필드/세터에 위임한다.
  /// </summary>
  TShellVisibility = class(TProperty)
  private
    FTree: TShellTreeView;

    function  GetShowLinux: Boolean;
    function  GetShowMobileDevices: Boolean;
    function  GetShowNetwork: Boolean;
    procedure SetShowLinux(const AValue: Boolean);
    procedure SetShowMobileDevices(const AValue: Boolean);
    procedure SetShowNetwork(const AValue: Boolean);
  public
    constructor Create(ATree: TShellTreeView); reintroduce;
  published
    /// <summary>바탕화면 루트에서 Linux(WSL) 노드를 표시할지 여부. 기본 False.</summary>
    property ShowLinux: Boolean read GetShowLinux write SetShowLinux default False;
    /// <summary>바탕화면 루트에서 휴대기기(모바일·포터블 등 가상 항목)를 표시할지 여부. 기본 False.</summary>
    property ShowMobileDevices: Boolean read GetShowMobileDevices write SetShowMobileDevices default False;
    /// <summary>바탕화면 루트에서 네트워크 노드를 표시할지 여부. 기본 False(네트워크 탐색 지연 방지).</summary>
    property ShowNetwork: Boolean read GetShowNetwork write SetShowNetwork default False;
  end;

  /// <summary>
  ///   셸 폴더 D2D 트리. TCustomTreeView 를 확장해 시스템 아이콘 표시와
  ///   폴더 지연 확장을 제공한다. 선택 변경 시 OnChange 이벤트를 발생시키며,
  ///   ShellList(TShellListView)가 연결돼 있으면 해당 리스트의 RootFolder 를
  ///   선택된 경로로 자동 갱신한다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TShellTreeView = class(TCustomTreeView)
  private
    FAllowShellMenu: Boolean;
    FIconCache: TShellIconCache;
    FLastDeviceGen: Cardinal;
    FRootFolder: string;
    FShellList: TShellListView;
    FShowLinux: Boolean;
    FShowMobileDevices: Boolean;
    FShowNetwork: Boolean;
    FVisibility: TShellVisibility;
    FAsyncLoad: Boolean;
    { 이 컨트롤이 아직 살아 있는가 — 워커의 결과가 돌아올 때 읽는다. }
    FAlive: IAliveToken;
    FEnumerated: TDictionary<string, Boolean>;   // 이미 자식을 읽은 폴더(DoNodeExpand 참조)
    { 요청 일련번호. 늦게 도착한 옛 결과를 버리는 데 쓴다. }
    FLoadGen: Integer;
    FLoading: Boolean;
    { 적재 중에 들어온 SelectPath 요청 — 뿌리가 채워진 뒤에 다시 시도한다. }
    FPendingSelect: string;

    FOnChange: TNotifyEvent;
    FOnLoaded: TNotifyEvent;

    function  AcceptDesktopNode(ANode: TShellNode): Boolean;
    procedure FillRootNodes(AKids: TObjectList<TShellNode>);
    function  GetSelectedPath: string;
    procedure SetRootFolder(const AValue: string);
    procedure SetShellList(AValue: TShellListView);
    procedure SetShowLinux(AValue: Boolean);
    procedure SetShowMobileDevices(AValue: Boolean);
    procedure SetShowNetwork(AValue: Boolean);
  protected
    function  GetNodeHasChildren(ANode: TTreeNode): Boolean; override;
    function  NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap; override;
    procedure DoNodeClick(ANode: TTreeNode); override;
    procedure DoNodeExpand(ANode: TTreeNode); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>
    ///   오른쪽 클릭 처리. <c>AllowShellMenu</c> 가 켜져 있고 선택 노드가 실제 경로이면
    ///   윈도우 기본 컨텍스트 메뉴를 띄웁니다.
    /// </summary>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>루트 적재가 끝났을 때 <see cref="OnLoaded"/> 를 발생시킵니다.</summary>
    procedure DoLoaded; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   체크된 노드의 파일 시스템 경로 목록.
    /// </summary>
    /// <returns>경로 배열. 체크된 것이 없으면 빈 배열.</returns>
    /// <remarks>
    ///   주의: <b>펼쳐 본 적 없는 폴더의 내용은 들어가지 않는다.</b> 셸 트리는 펼칠 때 비로소
    ///   자식을 읽으므로, 체크한 폴더를 한 번도 펼치지 않았다면 그 폴더 <b>자신</b>의 경로만
    ///   나온다. 폴더 안을 전개해 파일 단위로 받고 싶으면 호출측이 그 경로를 직접 순회한다.
    /// </remarks>
    function  CheckedPaths: TArray<string>;
    /// <summary>현재 선택된 셸 노드의 파일 시스템 경로(읽기 전용). 선택 없으면 빈 문자열.</summary>
    property SelectedPath: string read GetSelectedPath;
    /// <summary>
    ///   선택된 노드의 파일 시스템 경로 목록. <see cref="TCustomTreeView.MultiSelect"/> 가
    ///   False 면 원소가 최대 하나다(= <see cref="SelectedPath"/>).
    /// </summary>
    function  SelectedPaths: TArray<string>;
    /// <summary>그 폴더가 보이도록 조상을 차례로 펼치고 <b>그 노드를 고른다</b>.</summary>
    /// <param name="APath">고를 폴더의 파일 시스템 경로.</param>
    /// <returns>찾아서 골랐으면 True. 트리에 없는 경로(네트워크·숨김 등)면 False.</returns>
    /// <remarks>
    ///   주의: <b><see cref="SelectedPath"/> 는 읽기 전용이다</b> — 「이 폴더를 골라 둔 채로 열어라」를
    ///   할 방법이 없었다. 폴더 고르개(<c>TShellTreeComboBox</c>)는 열릴 때마다 <b>지금 폴더가
    ///   선택된 상태</b>여야 하므로 그 자리를 이 메서드가 채운다.
    ///   <para>주의: <b>펼치면서 읽는다</b> — 셸 트리는 펼칠 때 비로소 자식을 만드니, 위에서부터 한
    ///   겹씩 채우며 내려가야 다음 조각을 찾을 수 있다.</para>
    ///   <para>주의: 경로가 없는 특별 노드(「내 PC」 따위)는 <b>건너뛸 곳</b>으로 보고 한 겹 펼쳐 그
    ///   안에서 다시 찾는다 — 드라이브가 그 아래 있기 때문이다.</para>
    /// </remarks>
    function  SelectPath(const APath: string): Boolean;
    /// <summary>루트를 워커 스레드에서 읽고 있는 중인지.</summary>
    property Loading: Boolean read FLoading;
    /// <summary>루트 적재가 <b>끝났을 때</b> 발생합니다(동기·비동기 모두).</summary>
    /// <remarks>
    ///   주의: <see cref="AsyncLoad"/> 가 켜져 있으면 <see cref="RootFolder"/> 대입이 돌아온
    ///   시점에 트리가 <b>비어 있다</b>. 노드를 세거나 고르는 일은 이 이벤트에서 한다
    ///   (<see cref="SelectPath"/> 는 예외다 — 적재 중이면 <b>끝난 뒤에 저절로</b> 다시 시도한다).
    /// </remarks>
    property OnLoaded: TNotifyEvent read FOnLoaded write FOnLoaded;
  published
    /// <summary>
    ///   오른쪽 클릭 시 <b>윈도우 기본 컨텍스트 메뉴</b>를 띄울지 여부(기본 False).
    ///   주의: 메뉴에 삭제·이름 바꾸기가 들어 있습니다. 기본값이 꺼짐인 이유입니다.
    /// </summary>
    property AllowShellMenu: Boolean read FAllowShellMenu write FAllowShellMenu default False;
    /// <summary>루트를 <b>워커 스레드에서</b> 읽을지 여부(기본 <c>True</c>).</summary>
    /// <remarks>
    ///   주의: 비싼 것은 우리 코드가 아니라 <b>셸 COM 의 항목당 호출</b>이다(
    ///   114개 폴더 트리 64ms 중 <c>IEnumIDList.Next</c> 가 61ms, 우리 코드는 3ms).
    ///   더 빠르게 만들 길이 없어 UI 스레드에서 치우는 것이 처방이다.
    ///   <para>주의: <b>펼치기(<c>DoNodeExpand</c>)는 동기로 남긴다</b> — <see cref="SelectPath"/> 가
    ///   한 겹씩 펼치며 내려가므로, 그 자리를 비동기로 바꾸면 다음 겹을 찾을 수 없다.
    ///   펼치기는 사용자 동작이고 한 폴더 분량이라 멈춤이 짧다.</para>
    /// </remarks>
    property AsyncLoad: Boolean read FAsyncLoad write FAsyncLoad default True;
    /// <summary>노드 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트.</summary>
    property Images;
    /// <summary>키보드로 노드를 옮기므로 기본으로 탭 정지점이다.</summary>
    property TabStop default True;
    { 주의: 조상(TCustomTreeView)이 protected 로 선언한 것을 여기서 published 로 끌어올린다 —
      protected 는 RTTI 가 없어 디자이너에서 만질 수 없고 .dfm 에 적으면 폼 로드가 실패한다. }
    property MultiSelect;
    /// <summary>트리에 표시할 루트 폴더 경로. 빈 문자열이면 바탕화면 루트(내 PC·네트워크 등).</summary>
    property RootFolder: string read FRootFolder write SetRootFolder;
    property ShowCheckBoxes;
    /// <summary>줄 아무 데나 눌러도 펼칠지(기본 True). 끄면 <b>꺾쇠에서만</b> 펼친다.</summary>
    /// <remarks>주의: <b>누르는 것이 곧 고르는 것인 자리에서 끈다</b> — 폴더 고르개처럼 선택이 곧
    ///   결정인 트리에서는 켜 둔 채로 꺾쇠를 눌러도 <b>선택으로 처리되어</b> 안을 들여다보기
    ///   전에 골라져 버린다.</remarks>
    property ToggleOnNodeClick;
    /// <summary>바탕화면 루트 특수 노드 표시 여부 그룹(ShowLinux/ShowMobileDevices/ShowNetwork).</summary>
    property Visibility: TShellVisibility read FVisibility;
    /// <summary>
    ///   연결된 셸 리스트 컨트롤(TShellListView). 폴더 노드를 클릭하면
    ///   해당 컨트롤의 RootFolder 를 선택된 경로로 갱신한다.
    ///   ShellList 해제 시 FreeNotification 으로 자동 nil 처리된다.
    /// </summary>
    property ShellList: TShellListView read FShellList write SetShellList;
    /// <summary>선택된 노드가 변경될 때 발생합니다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnCheckClick;
    property OnSelectionChange;
  end;


{ ---- SCShellTreeComboBox ---- }


type
  /// <summary>폴더 하나를 고르는 칸. 드롭다운에 셸 폴더 <b>트리</b>가 열린다.</summary>
  /// <remarks>
  ///   주의: 칸은 <b>읽기 전용</b>이다 — 경로는 고르는 것이지 치는 것이 아니다. 손으로 친 경로를
  ///   받으려면 존재·권한·형식을 다 검사해야 하는데, 그 일은 이 칸이 할 일이 아니다.
  ///   <para>주의: <see cref="Path"/> 를 코드로 넣으면 <see cref="OnChange"/> 는 <b>나지 않는다</b> —
  ///   이벤트는 <b>사용자가 고른 것</b>만 알린다(그러지 않으면 값을 되돌려 넣는 쪽이 자기
  ///   이벤트에 되감긴다).</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TShellTreeComboBox = class(TDropdownEdit)
  private
    FPath: string;
    { 트리의 뿌리를 이미 한 번 요청했는가 — 처음 열 때만 채운다. }
    FRootRequested: Boolean;
    FTree: TShellTreeView;

    FOnChange: TNotifyEvent;
    procedure SetPath(const AValue: string);
    procedure TreeChanged(ASender: TObject);
    procedure TreeNodeDblClick(ANode: TTreeNode);
  protected
    /// <summary>언제나 False — 글자는 <c>Path</c> 다.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>드롭다운을 연다 — <b>열기 직전에</b> 지금 폴더를 트리에서 골라 둔다.</summary>
    /// <remarks>주의: <c>OnDropdown</c> 이벤트를 쓰지 않는다 — 그것은 <b>소비자의 자리</b>이고,
    ///   여기서 가로채면 이 칸을 쓰는 쪽이 그 이벤트를 아예 못 쓴다.</remarks>
    procedure ShowDropdown; override;
    /// <summary>True — 폴더는 나무에서 화살표로 찾아 Enter 로 고른다.</summary>
    function  KeysGoToDropdown: Boolean; override;
    /// <summary>드롭다운에 얹힌 트리. 보이기 옵션을 만질 때 쓴다.</summary>
    property Tree: TShellTreeView read FTree;
  published
    /// <summary>고른 폴더의 경로. 코드로 넣어도 <see cref="OnChange"/> 는 나지 않는다.</summary>
    property Path: string read FPath write SetPath;
    /// <summary>읽기 전용. 기본 True — 경로는 트리에서 고른다.</summary>
    property ReadOnly default True;
    /// <summary>드롭다운 높이. 기본 320.</summary>
    property DropdownHeight default 320;
    /// <summary><b>사용자가</b> 폴더를 고쳤을 때.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;


implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Generics.Defaults,
  System.Log,
  System.Utils,
  System.ShellExecute,
  System.Lang,
  Vcl.Controls,
  System.StrUtils;
{$ENDREGION}

{ ---- SCShellCore ---- }


function ILClone(pidl: PItemIDList): PItemIDList; stdcall; external 'shell32.dll' name 'ILClone';
function ILCombine(pidl1, pidl2: PItemIDList): PItemIDList; stdcall; external 'shell32.dll' name 'ILCombine';
procedure ILFree(pidl: PItemIDList); stdcall; external 'shell32.dll' name 'ILFree';
function StrRetToBufW(pstr: Pointer; pidl: PItemIDList; pszBuf: PWideChar; cchBuf: UINT): HRESULT; stdcall;
  external 'shlwapi.dll' name 'StrRetToBufW';

constructor TShellFolder.Create(AParent: TShellFolder; ID: PItemIDList; SF: IShellFolder);
begin
  inherited Create;
  FParent := AParent;
  FShellFolder := SF;
  FPIDL := ILClone(ID);
  if Assigned(AParent) and Assigned(AParent.FFullPIDL) then
    FFullPIDL := ILCombine(AParent.FFullPIDL, ID)
  else
    FFullPIDL := ILClone(ID);
end;

destructor TShellFolder.Destroy;
begin
  if Assigned(FPIDL) then
    ILFree(FPIDL);
  if Assigned(FFullPIDL) then
    ILFree(FFullPIDL);
  inherited Destroy;
end;

function TShellFolder.GetParentShellFolder: IShellFolder;
begin
  if Assigned(FParent) and Assigned(FParent.FShellFolder) then
    Result := FParent.FShellFolder
  else if Assigned(FShellFolder) then
    Result := FShellFolder
  else
    SHGetDesktopFolder(Result);
end;

function NameOf(const AFolder: IShellFolder; APidl: PItemIDList; AFlags: DWORD): string;
var
  Ret: TStrRet;
  Buffer: array[0..MAX_PATH] of WideChar;
begin
  Result := '';
  if Assigned(AFolder) and Succeeded(AFolder.GetDisplayNameOf(APidl, AFlags, Ret)) and
     Succeeded(StrRetToBufW(@Ret, APidl, @Buffer[0], Length(Buffer))) then
    Result := PWideChar(@Buffer[0]);
end;

function TShellFolder.GetDisplayName: string;
begin
  Result := NameOf(GetParentShellFolder, FPIDL, SHGDN_INFOLDER);
end;

function TShellFolder.GetPathName: string;
begin
  Result := NameOf(GetParentShellFolder, FPIDL, SHGDN_FORPARSING);
end;

function TShellFolder.GetIsFolder: Boolean;
var
  Attributes: ULONG;
  Item: PItemIDList;
begin
  { a file the shell opens as a folder (.zip, .cab) is a file: it has a stream }
  Attributes := SFGAO_FOLDER or SFGAO_STREAM;
  Item := FPIDL;
  Result := Succeeded(GetParentShellFolder.GetAttributesOf(1, @Item, @Attributes)) and
    (Attributes and (SFGAO_FOLDER or SFGAO_STREAM) = SFGAO_FOLDER);
end;


{ ---- SCShellListView ---- }


function SystemImageList(ALarge: Boolean): HIMAGELIST;
var
  LInfo: TSHFileInfo;
begin
  var LFlags: UINT := SHGFI_SYSICONINDEX;

  if ALarge then
  begin
    LFlags := LFlags or SHGFI_LARGEICON;
  end
  else
  begin
    LFlags := LFlags or SHGFI_SMALLICON;
  end;

  Result := HIMAGELIST(SHGetFileInfo('C:\', 0, LInfo, SizeOf(LInfo), LFlags));
end;

var
  { by extension; "\": a folder }
  GIconIndices: TDictionary<string, Integer>;

function FileIconIndex(const AFileName: string; AFolder: Boolean): Integer;
var
  Info: TSHFileInfo;
begin
  var Extension := if AFolder then '\' else ExtractFileExt(AFileName).ToLower;
  if GIconIndices = nil then
    GIconIndices := TDictionary<string, Integer>.Create;
  if GIconIndices.TryGetValue(Extension, Result) then
    Exit;
  FillChar(Info, SizeOf(Info), 0);
  SHGetFileInfo(PChar(if AFolder then 'folder' else 'file' + Extension),
    if AFolder then FILE_ATTRIBUTE_DIRECTORY else FILE_ATTRIBUTE_NORMAL, Info, SizeOf(Info),
    SHGFI_SYSICONINDEX or SHGFI_USEFILEATTRIBUTES);
  Result := Info.iIcon;
  GIconIndices.Add(Extension, Result);
end;

function DiskIconIndex(const AFileName: string): Integer;
var
  Info: TSHFileInfo;
begin
  FillChar(Info, SizeOf(Info), 0);
  Result := if SHGetFileInfo(PChar(AFileName), 0, Info, SizeOf(Info), SHGFI_SYSICONINDEX) <> 0 then Info.iIcon
    else FileIconIndex(AFileName, False);
end;

const
  IID_IImageList: TGUID = '{46EB5926-582E-4017-9FDF-E8998DAA0950}';

// 요청 픽셀 크기에 맞는 시스템 이미지 리스트(SMALL/LARGE/EXTRALARGE/JUMBO)에서
// 아이콘 핸들을 추출한다. 고DPI(150/200%)에서 16/32 고정 아이콘 업스케일로 흐려지는
// 문제를 방지 — 타깃보다 같거나 큰 원본 리스트를 골라 다운스케일(선명)하게 한다.
// 반환 HICON 은 호출자가 DestroyIcon 으로 해제. 실패 시 0.
function SizedSystemIcon(ASizePx, AIndex: Integer): HICON;
var
  LShil: Integer;
  LListPtr: Pointer;
begin
  Result := 0;

  if ASizePx <= 16 then
  begin
    LShil := SHIL_SMALL;
  end
  else
  if ASizePx <= 32 then
  begin
    LShil := SHIL_LARGE;
  end
  else
  if ASizePx <= 48 then
  begin
    LShil := SHIL_EXTRALARGE;
  end
  else
  begin
    LShil := SHIL_JUMBO;
  end;

  // SHGetImageList 의 out 은 Pointer 형 — 원시 포인터로 받고 사용 후 _Release.
  // IImageList 인터페이스 포인터는 HIMAGELIST 와 호환되어 ImageList_GetIcon 에 그대로 전달.
  LListPtr := nil;
  if Succeeded(SHGetImageList(LShil, IID_IImageList, LListPtr)) and (LListPtr <> nil) then
  begin
    try
      Result := ImageList_GetIcon(HIMAGELIST(LListPtr), AIndex, ILD_TRANSPARENT);
    finally
      IUnknown(LListPtr)._Release;   // SHGetImageList 가 부여한 참조 해제
    end;
  end;
end;

{$REGION 'TShellIconCache'}
constructor TShellIconCache.Create;
begin
  inherited Create;
  FCache := TDictionary<Int64, ID2D1Bitmap>.Create;
end;

destructor TShellIconCache.Destroy;
begin
  FreeAndNil(FCache);
  inherited Destroy;
end;

function TShellIconCache.IconBitmap(ASysIconIndex, ASizePx: Integer; AD2D: TD2DCanvas): ID2D1Bitmap;
begin
  var LKey := (Int64(ASysIconIndex) shl 16) or ASizePx;

  if FCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LIcon := SizedSystemIcon(ASizePx, ASysIconIndex);

  if LIcon <> 0 then
  begin
    try
      Result := AD2D.CreateBitmapFromHIcon(LIcon);
    finally
      DestroyIcon(LIcon);
    end;
  end;

  FCache.Add(LKey, Result);
end;

procedure TShellIconCache.Invalidate;
begin
  FCache.Clear;
end;
{$ENDREGION}

{$REGION 'TShellNode'}
destructor TShellNode.Destroy;
begin
  if FAbsoluteID <> nil then
  begin
    CoTaskMemFree(FAbsoluteID);
    FAbsoluteID := nil;
  end;

  inherited Destroy;
end;

function TShellNode.GetSysIconIndex: Integer;
begin
  if FSysIconResolved then
  begin
    Result := FSysIconIndex;
    Exit;
  end;

  { 실패해도 다시 묻지 않는다 — 못 얻는 항목을 그릴 때마다 셸을 두드리면
    스크롤이 그만큼 느려진다. }
  FSysIconResolved := True;
  FSysIconIndex := 0;

  var LSfi: TSHFileInfo;
  FillChar(LSfi, SizeOf(LSfi), 0);

  // 가상 항목(::{GUID})은 경로가 없으므로 PIDL 로 묻는다.
  // (중괄호 주석 안에 '}' 가 있으면 거기서 주석이 닫힌다 — 그래서 // 로 쓴다.)
  if (FPathName = '') or FPathName.StartsWith('::') then
  begin
    if FAbsoluteID <> nil then
    begin
      if SHGetFileInfo(PChar(FAbsoluteID), 0, LSfi, SizeOf(LSfi),
           SHGFI_PIDL or SHGFI_SYSICONINDEX or SHGFI_SMALLICON) <> 0 then
      begin
        FSysIconIndex := LSfi.iIcon;
      end;
    end;
  end
  else
  begin
    if SHGetFileInfo(PChar(FPathName), 0, LSfi, SizeOf(LSfi),
         SHGFI_SYSICONINDEX or SHGFI_SMALLICON) <> 0 then
    begin
      FSysIconIndex := LSfi.iIcon;
    end;
  end;

  Result := FSysIconIndex;
end;
{$ENDREGION}

// 파일 크기 · 수정 시각 · 형식 이름을 채운다. 접근 실패는 의도적으로 무시한다.
// 확장자 → 셸 형식 이름 캐시.
// 주의: 한 폴더에 같은 확장자가 수백 개씩 있는 것이 보통이라, 확장자 단위로 한 번만
//   물으면 호출 수가 항목 수에서 확장자 종수로 줄어든다(System32: 4984 -> 수십).
var
  GTypeNameCache: TDictionary<string, string> = nil;
  { 주의: 폴더 열거는 풀 스레드에서 돈다 — 큰 폴더를 읽는 중에 폴더를 또 바꾸면 워커 둘이 동시에 이 캐시를 쓰고,
    트리의 동기 열거(메인)와도 겹친다. 잠그지 않으면 재해시 도중의 접근으로 사전이 깨진다. }
  GTypeNameLock: TObject = nil;

/// <summary>확장자로 셸 형식 이름을 얻는다(캐시).</summary>
/// <remarks>
///   주의: <c>SHGFI_USEFILEATTRIBUTES</c> 를 준다 — 실제 파일을 건드리지 말고 <b>확장자만</b>
///   보고 판단하라는 뜻이다. 이것이 없으면 셸이 파일마다 디스크를 열어 확인한다
///   (System32 4984개 기준 2087ms -> 71ms).
/// </remarks>
function ShellTypeNameOf(const AFileName: string): string;
begin
  var LExt := LowerCase(TPath.GetExtension(AFileName));

  { 확장자가 없는 파일은 이름 자체가 형식을 좌우할 수 있어 캐시하지 않는다. }
  if LExt <> '' then
  begin
    TMonitor.Enter(GTypeNameLock);
    try
      if GTypeNameCache.TryGetValue(LExt, Result) then
      begin
        Exit;
      end;
    finally
      TMonitor.Exit(GTypeNameLock);
    end;
  end;

  Result := '';

  var LSfi: TSHFileInfo;
  FillChar(LSfi, SizeOf(LSfi), 0);   // 미초기화 시 실패하면 szTypeName 이 스택 가비지
  if SHGetFileInfo(PChar(AFileName), FILE_ATTRIBUTE_NORMAL, LSfi, SizeOf(LSfi),
       SHGFI_TYPENAME or SHGFI_USEFILEATTRIBUTES) <> 0 then
  begin
    Result := PChar(@LSfi.szTypeName);
  end;

  // 셸에 묻는 동안은 잠그지 않는다 — 같은 확장자를 두 스레드가 함께 물어도 답이 같다.
  if LExt <> '' then
  begin
    TMonitor.Enter(GTypeNameLock);
    try
      GTypeNameCache.AddOrSetValue(LExt, Result);
    finally
      TMonitor.Exit(GTypeNameLock);
    end;
  end;
end;

procedure FillFileInfo(const ANode: TShellNode);
begin
  ANode.FSize := -1;

  if ANode.FIsFolder then
  begin
    Exit;
  end;

  if ANode.FPathName = '' then
  begin
    Exit;
  end;

  { 크기·수정 시각을 한 번의 호출로 얻는다.
    주의: TFile.GetSize 와 GetLastWriteTime 은 각각 따로 파일을 조회한다 — 같은 정보를
      두 번 묻는 셈이라 GetFileAttributesEx 한 번으로 합친다(612ms -> 136ms). }
  var LAttr: TWin32FileAttributeData;
  if GetFileAttributesEx(PChar(ANode.FPathName), GetFileExInfoStandard, @LAttr) then
  begin
    ANode.FSize := (Int64(LAttr.nFileSizeHigh) shl 32) or LAttr.nFileSizeLow;

    var LLocal: TSystemTime;
    var LFt: TFileTime;
    if FileTimeToLocalFileTime(LAttr.ftLastWriteTime, LFt) and
       FileTimeToSystemTime(LFt, LLocal) then
    begin
      { 날짜가 유효 범위를 벗어나면(손상된 타임스탬프) 0 으로 둔다. }
      try
        ANode.FModified := SystemTimeToDateTime(LLocal);
      except
        on E: EConvertError do
        begin
          ANode.FModified := 0;
        end;
      end;
    end;
  end;

  // 파일 형식 이름
  try
    ANode.FTypeName := ShellTypeNameOf(ANode.FPathName);
  except
    on E: Exception do
    begin
      // 셸 형식 조회 실패 — 의도적 무시
    end;
  end;
end;

// 부모 SF 기준 자식의 '원시 파싱 이름'(SHGDN_FORPARSING)을 반환한다.
// 파일시스템 항목은 전체 경로("C:\..."), 가상 항목은 "::{GUID}" 형태.
// 주의: TShellFolder.PathName 은 RTL 이 "::{...}" 를 표시 이름으로 되돌리므로
// 분류·내비게이션에 쓸 수 없다 → GetDisplayNameOf 를 직접 호출해 원시값을 얻는다.
function ParseNameOf(const ASF: IShellFolder; APidl: PItemIDList): string;
var
  LSr: TStrRet;
begin
  Result := '';
  FillChar(LSr, SizeOf(LSr), 0);

  if ASF.GetDisplayNameOf(APidl, SHGDN_FORPARSING, LSr) <> S_OK then
  begin
    Exit;
  end;

  case LSr.uType of
    STRRET_WSTR:
    begin
      Result := LSr.pOleStr;
      CoTaskMemFree(LSr.pOleStr);
    end;

    STRRET_OFFSET:
    begin
      Result := string(PAnsiChar(PByte(APidl) + LSr.uOffset));
    end;

    STRRET_CSTR:
    begin
      Result := string(PAnsiChar(@LSr.cStr[0]));
    end;
  end;
end;

// 가상 항목의 파싱 이름("::{GUID}...")을 보고 특수 분류를 판정한다.
function ClassifyShellKind(const APathName: string): TShellItemKind;
begin
  Result := sikNormal;

  // 파일시스템 경로("C:\", "::{" 로 시작하지 않음)는 일반 항목
  if (APathName = '') or (Pos('::{', APathName) <> 1) then
  begin
    Exit;
  end;

  var LP := UpperCase(APathName);

  if Pos('20D04FE0-3AEA-1069', LP) > 0 then
  begin
    Result := sikThisPC;
  end
  else
  if (Pos('F02C1A0D-BE21-4350', LP) > 0) or (Pos('208D2C60-3AEA-1069', LP) > 0) then
  begin
    Result := sikNetwork;
  end
  else
  if Pos('B2B4A4D1-2754-4140', LP) > 0 then
  begin
    Result := sikLinux;
  end
  else
  if Pos('645FF040-5081-101B', LP) > 0 then
  begin
    Result := sikRecycleBin;
  end
  else
  if (Pos('26EE0668-A00A-44D7', LP) > 0) or (Pos('21EC2020-3AEA-1069', LP) > 0) then
  begin
    Result := sikControlPanel;
  end
  else
  if (Pos('679F85CB-0220-4080', LP) > 0)   // 즐겨찾기(Quick access)
  or (Pos('F874310E-B6B7-47DC', LP) > 0)   // 홈(Home)
  or (Pos('E88865EA-0E1C-4E20', LP) > 0)   // 갤러리(Gallery)
  or (Pos('031E4825-7B94-4DC3', LP) > 0)   // 라이브러리(Libraries)
  or (Pos('5399E694-6CE5-4D6C', LP) > 0)   // 동영상 등 가상 라이브러리 중복
  or (Pos('2CC5CA98', LP) > 0) then        // "이 컴퓨터 정보" 도움말 링크
  begin
    Result := sikQuickAccess;   // Windows11 셸 의사-루트 — 항상 숨김
  end
  else
  begin
    Result := sikOther;
  end;
end;

// APath 경로('' 이면 바탕화면 루트 — 탐색기처럼 내 PC/네트워크/Linux 등이 최상위)를
// 나타내는 TShellFolder 를 생성한다. 반환값이 nil 이 아니면 호출자가 Free 해야 한다.
function PathToShellFolder(const APath: string): TShellFolder;
var
  LDesktop: IShellFolder;
  LPidl: PItemIDList;
  LEaten: ULONG;
  LAttr: ULONG;
begin
  Result := nil;

  if SHGetDesktopFolder(LDesktop) <> S_OK then
  begin
    Exit;
  end;

  if APath = '' then
  begin
    // 바탕화면 루트 PIDL 획득(탐색기 트리 최상위 = 바탕화면 네임스페이스)
    if SHGetSpecialFolderLocation(0, CSIDL_DESKTOP, LPidl) = S_OK then
    begin
      try
        Result := TShellFolder.Create(nil, LPidl, LDesktop);
      finally
        CoTaskMemFree(LPidl);
      end;
    end;

    Exit;
  end;

  LAttr := 0;

  if LDesktop.ParseDisplayName(0, nil, PWideChar(APath), @LEaten, @LPidl, @LAttr) <> S_OK then
  begin
    Exit;
  end;

  try
    Result := TShellFolder.Create(nil, LPidl, LDesktop);
  finally
    CoTaskMemFree(LPidl);
  end;
end;

function EnumShellChildren(const APath: string; AIncludeFiles: Boolean): TObjectList<TShellNode>;
var
  LFolder: TShellFolder;
  LHolder: TShellFolder;
  LFolderSF: IShellFolder;
  LSortDesktop: IShellFolder;
  LSortSF: IShellFolder;   { 비교자가 캡처한다 — 인라인 변수는 캡처 불가 }
  LEnum: IEnumIDList;
  LChildPidl: PItemIDList;
  LFetched: ULONG;
  LFlags: DWORD;
begin
  Result := TObjectList<TShellNode>.Create(True);
  LFolder := PathToShellFolder(APath);

  if LFolder = nil then
  begin
    Exit;
  end;

  LHolder := nil;
  try
    // 이 폴더 '자신' 의 IShellFolder 를 확보한다.
    // 주의: TShellFolder.ShellFolder 는 '부모' SF 라서 그대로 EnumObjects 하면
    // 부모의 자식(예: Desktop 내용)이 열거된다 → 반드시 이 폴더의 절대 PIDL 로
    // BindToObject 하여 폴더 자신의 SF 를 얻는다("내 PC"·드라이브·일반 폴더 공통).
    // 바탕화면 루트('')는 자기 자신 BindToObject 가 불가하므로 Desktop SF 를 직접 사용.
    LFolderSF := nil;

    if APath = '' then
    begin
      SHGetDesktopFolder(LFolderSF);
    end
    else
    begin
      LFolder.ShellFolder.BindToObject(LFolder.AbsoluteID, nil, IID_IShellFolder, Pointer(LFolderSF));
    end;

    if LFolderSF = nil then
    begin
      Exit;
    end;

    // 자식의 DisplayName/IsFolder 는 RTL 에서 child.ParentShellFolder
    // (= 부모 TShellFolder 의 .ShellFolder)로 해석된다. PathToShellFolder 가 만든
    // LFolder 의 .ShellFolder 는 Desktop 이라 드라이브 등 '가상 항목'의 이름이 빈다.
    // → .ShellFolder 가 LFolderSF 인 홀더를 만들어 자식의 부모로 사용한다.
    LHolder := TShellFolder.Create(nil, LFolder.AbsoluteID, LFolderSF);

    LFlags := SHCONTF_FOLDERS;

    if AIncludeFiles then
    begin
      LFlags := LFlags or SHCONTF_NONFOLDERS;
    end;

    if LFolderSF.EnumObjects(0, LFlags, LEnum) <> S_OK then
    begin
      Exit;
    end;

    // IEnumIDList.Next 가 반환하는 child PIDL 은
    // TShellFolder.Create 내부에서 CopyPIDL 로 복사된다.
    // 자식 TShellFolder 는 '이 폴더의 SF(LFolderSF)' 를 부모로 생성해야
    // DisplayName/PathName/Icon 이 올바르게 해석된다.
    // AbsoluteID(FFullPIDL) 는 TShellFolder 가 소유하므로
    // ILClone 으로 별도 복제본을 노드에 보유한다.
    while LEnum.Next(1, LChildPidl, LFetched) = S_OK do
    begin
      try
        var LChild := TShellFolder.Create(LHolder, LChildPidl, LFolderSF);
        try
          { 폴더만 달라고 해도 셸은 ZIP 을 함께 준다 — 파일이므로 폴더 트리에는 내지 않는다 }
          if not AIncludeFiles and not LChild.IsFolder then
          begin
            Continue;
          end;

          var LNode := TShellNode.Create;
          try
            LNode.FDisplayName  := LChild.DisplayName;
            LNode.FIsFolder     := LChild.IsFolder;
            // 원시 파싱 이름(전체 경로 또는 "::{GUID}") — 분류·내비게이션에 사용
            LNode.FPathName     := ParseNameOf(LFolderSF, LChildPidl);
            { 주의: 아이콘 인덱스는 여기서 묻지 않는다 — SysIconIndex 를 처음 읽을 때
              (즉 화면에 그릴 때) 해석한다. 열거 시점 조회는 System32 에서만 1.2초였다. }
            LNode.FAbsoluteID   := ILClone(LChild.AbsoluteID);
            LNode.FSpecialKind  := ClassifyShellKind(LNode.FPathName);
            FillFileInfo(LNode);
            Result.Add(LNode);   // 성공 시 소유권 리스트로 이전
          except
            LNode.Free;
            raise;
          end;
        finally
          LChild.Free;
        end;
      finally
        { TShellFolder.Create 가 예외를 던져도 IEnumIDList.Next 가 할당한 PIDL 을 반드시 해제한다. }
        CoTaskMemFree(LChildPidl);
        LChildPidl := nil;
      end;
    end;
  finally
    LHolder.Free;   // nil-safe
    LFolder.Free;
  end;

  // 정렬: 폴더 우선 → 셸 네이티브 순서(IShellFolder.CompareIDs) — 탐색기와 동일.
  // CompareIDs 는 드라이브를 문자순(C:→D:→E:)으로, 특수 폴더를 셸 표준 순서로 정렬한다.
  // (단순 DisplayName 알파벳 정렬은 한글 드라이브명 등에서 탐색기와 순서가 어긋난다.)
  //
  // 주의: 비교는 '이 폴더 자신의 SF' 에 '자식(상대) PIDL' 로 묻는다.
  //   CompareIDs 는 원래 자기 폴더 기준 상대 PIDL 을 받는 API 다. 데스크톱 SF 에
  //   절대 PIDL 을 주면 비교 한 번마다 루트부터 폴더 사슬을 다시 풀어 내려간다 —
  //   C:\Windows\System32(5184개) 정렬이 55초에서 61ms 로, 900배 차이가 났다.
  //   ILFindLastID 는 절대 PIDL 안의 마지막 SHITEMID 를 가리키므로 별도 할당이 없다.
  if LFolderSF <> nil then
  begin
    LSortSF := LFolderSF;
  end
  else
  begin
    SHGetDesktopFolder(LSortDesktop);
    LSortSF := LSortDesktop;
  end;

  Result.Sort(TComparer<TShellNode>.Construct(
    function(const A, B: TShellNode): Integer
    begin
      if A.IsFolder <> B.IsFolder then
      begin
        Result := Ord(B.IsFolder) - Ord(A.IsFolder);
        Exit;
      end;

      if (LSortSF <> nil) and (A.AbsoluteID <> nil) and (B.AbsoluteID <> nil) then
      begin
        // CompareIDs 는 HRESULT 의 하위 16비트(부호 있는 SHORT)에 비교 결과를 담는다.
        Result := SmallInt(LSortSF.CompareIDs(0,
          ILFindLastID(A.AbsoluteID), ILFindLastID(B.AbsoluteID)));
      end
      else
      begin
        Result := AnsiCompareText(A.DisplayName, B.DisplayName);
      end;
    end));
end;

procedure EnumShellChildrenAsync(const APath: string; AIncludeFiles: Boolean;
  const AAlive: IAliveToken; const AOnDone: TShellEnumDoneProc);
var
  { 워커·메인 양쪽 클로저가 캡처한다 — 인라인 변수는 캡처할 수 없다. }
  LPath: string;
  LIncludeFiles: Boolean;
  LAlive: IAliveToken;
  LDone: TShellEnumDoneProc;
begin
  if not Assigned(AOnDone) then
  begin
    Exit;
  end;

  LPath := APath;
  LIncludeFiles := AIncludeFiles;
  LAlive := AAlive;
  LDone := AOnDone;

  TAsync.Run(
    procedure
    var
      LItems: TObjectList<TShellNode>;
    begin
      { 주의: 워커 스레드도 <b>제 아파트를 열어야</b> 셸 COM 을 쓸 수 있다 — 안 열면
        SHGetDesktopFolder 부터 CO_E_NOTINITIALIZED 로 실패해 목록이 통째로 빈다.
        주의: 파일시스템 셸 폴더는 인프로세스라 STA 로 열어도 메시지 펌프가 필요 없다. }
      var LCo := CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
      try
        try
          LItems := EnumShellChildren(LPath, LIncludeFiles);
        except
          on E: Exception do
          begin
            { 주의: 실패해도 <b>빈 목록으로 완료를 알린다</b> — 알리지 않으면 요청한 컨트롤이
              「적재 중」에 붙박여 다음 요청까지 함께 막힌다. }
            TLog.Instance.Error(SRes(@SShellCoreEnumFailedFormat, [LPath, E.ClassName, E.Message]), 'Shell');
            LItems := TObjectList<TShellNode>.Create(True);
          end;
        end;
      finally
        { 주의: 성공한 초기화만 되돌린다 — S_FALSE(이미 열려 있음)도 짝을 맞춰야 하고,
          RPC_E_CHANGED_MODE 로 실패했으면 남의 아파트를 닫아서는 안 된다. }
        if Succeeded(LCo) then
        begin
          CoUninitialize;
        end;
      end;

      TAsync.Post(
        procedure
        begin
          { 주의: 표식이 내려갔으면(요청한 컨트롤이 죽었으면) <b>여기서 버린다</b> —
            PostAlive 로 미루면 프로시저가 조용히 지워져 리스트를 해제할 사람이 없어진다. }
          if Assigned(LAlive) and not LAlive.Alive then
          begin
            LItems.Free;

            Exit;
          end;

          try
            LDone(LItems);
          finally
            LItems.Free;
          end;
        end);
    end);
end;

function ShellParentOf(const APath: string): string;
var
  LDesktop: IShellFolder;
  LPidl: PItemIDList;
  LEaten: ULONG;
  LAttr: ULONG;
begin
  Result := '';

  if APath = '' then
  begin
    Exit;   { 바탕화면 루트 — 더 올라갈 곳이 없다 }
  end;

  if SHGetDesktopFolder(LDesktop) <> S_OK then
  begin
    Exit;
  end;

  LPidl := nil;
  LEaten := 0;
  LAttr := 0;

  if LDesktop.ParseDisplayName(0, nil, PChar(APath), @LEaten, @LPidl, @LAttr) <> S_OK then
  begin
    Exit;
  end;

  try
    { 주의: 마지막 SHITEMID <b>하나</b>만 뗀다 — 이것이 「한 단계 위」의 정의다. }
    if not ILRemoveLastID(LPidl) then
    begin
      Exit;   { 이미 바탕화면 자신 }
    end;

    { 떼고 나서 비었으면 부모가 바탕화면이다 — 빈 문자열이 그 뜻이다. }
    if ILIsEmpty(LPidl) then
    begin
      Exit;
    end;

    Result := ParseNameOf(LDesktop, LPidl);
  finally
    CoTaskMemFree(LPidl);
  end;
end;

function ShellExecuteItem(const APath: string): Boolean;
begin
  // 빈 대상·가상 폴더 방어와 「32 이하는 오류」 판정은 전부 ShellOpen 안에 있다.
  Result := System.ShellExecute.ShellOpen(APath);
end;

function ShowShellContextMenu(AOwner: HWND; const APath: string; AX, AY: Integer): Boolean;
var
  LDesktop: IShellFolder;
  LParent: IShellFolder;
  LPidl: PItemIDList;
  LChild: PItemIDList;
  LMenu: IContextMenu;
  LEaten: LongWord;
  LAttrs: LongWord;
  LCmdInfo: TCMInvokeCommandInfo;
begin
  Result := False;
  if (AOwner = 0) or (APath = '') or APath.StartsWith('::') then
  begin
    Exit;
  end;

  if Failed(SHGetDesktopFolder(LDesktop)) then
  begin
    Exit;
  end;

  LEaten := 0;
  LAttrs := 0;
  if Failed(LDesktop.ParseDisplayName(AOwner, nil, PWideChar(APath), @LEaten, @LPidl, @LAttrs)) then
  begin
    Exit;
  end;

  try
    { IContextMenu 는 <b>부모 폴더</b>에서 자식 PIDL 로 얻는다 — 절대 PIDL 을 그대로
      GetUIObjectOf 에 넘기면 실패한다. }
    if Failed(SHBindToParent(LPidl, IShellFolder, Pointer(LParent), @LChild)) then
    begin
      Exit;
    end;

    if Failed(LParent.GetUIObjectOf(AOwner, 1, @LChild, IContextMenu, nil, Pointer(LMenu))) then
    begin
      Exit;
    end;

    var LPopup := CreatePopupMenu;
    if LPopup = 0 then
    begin
      Exit;
    end;

    try
      if Failed(LMenu.QueryContextMenu(LPopup, 0, 1, $7FFF, CMF_NORMAL)) then
      begin
        Exit;
      end;

      Result := True;

      { 주의: TPM_RETURNCMD 로 <b>선택만 받아온다</b>. 셸이 직접 실행하게 두면 어느 명령이
        돌았는지 알 수 없다. }
      var LCmd := Integer(TrackPopupMenu(LPopup,
        TPM_LEFTALIGN or TPM_RETURNCMD or TPM_RIGHTBUTTON, AX, AY, 0, AOwner, nil));

      if LCmd <= 0 then
      begin
        Exit;
      end;

      FillChar(LCmdInfo, SizeOf(LCmdInfo), 0);
      LCmdInfo.cbSize := SizeOf(LCmdInfo);
      LCmdInfo.hwnd := AOwner;
      LCmdInfo.lpVerb := MakeIntResourceA(LCmd - 1);   // QueryContextMenu 의 시작 ID 가 1
      LCmdInfo.nShow := SW_SHOWNORMAL;

      LMenu.InvokeCommand(LCmdInfo);
    finally
      DestroyMenu(LPopup);
    end;
  finally
    CoTaskMemFree(LPidl);
  end;
end;


{ ---- SCShellTreeView ---- }


{ 사람 친화적 파일 크기 문자열 반환. 폴더(ASize < 0)면 빈 문자열. }
function FormatShellSize(ASize: Int64): string;
const
  ONE_KB = Int64(1024);
  ONE_MB = Int64(1024) * 1024;
  ONE_GB = Int64(1024) * 1024 * 1024;
begin
  if ASize < 0 then
  begin
    Result := '';
    Exit;
  end;

  if ASize < ONE_KB then
  begin
    Result := Format('%d B', [ASize]);
  end
  else
  if ASize < ONE_MB then
  begin
    Result := Format('%.1f KB', [ASize / ONE_KB]);
  end
  else
  if ASize < ONE_GB then
  begin
    Result := Format('%.1f MB', [ASize / ONE_MB]);
  end
  else
  begin
    Result := Format('%.1f GB', [ASize / ONE_GB]);
  end;
end;

{$REGION 'TShellListView'}

constructor TShellListView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FShowFiles := True;
  FShowFolders := True;
  FShowParentItem := False;
  FParentIconIndex := -1;
  FAsyncLoad := True;
  FAlive := TAsync.NewAliveToken;
  FIconCache := TShellIconCache.Create;

  { 컬럼 4개 추가 — 96DPI 기준 논리 픽셀, 렌더 시 MulDiv 로 DPI 스케일 }
  var LCol := Columns.Add;
  LCol.Caption := SLang('shelllistview.col.name');
  LCol.Width   := 200;

  LCol := Columns.Add;
  LCol.Caption   := SLang('shelllistview.col.size');
  LCol.Width     := 80;
  LCol.Alignment := taRightJustify;   // 파일 크기는 우측정렬(탐색기식)

  LCol := Columns.Add;
  LCol.Caption := SLang('shelllistview.col.type');
  LCol.Width   := 120;

  LCol := Columns.Add;
  LCol.Caption := SLang('shelllistview.col.modified');
  LCol.Width   := 130;
end;

function TShellListView.IsColumnsStored: Boolean;
const
  CKeys: array[0..3] of string = ('shelllistview.col.name', 'shelllistview.col.size', 'shelllistview.col.type',
    'shelllistview.col.modified');
  CWidths: array[0..3] of Integer = (200, 80, 120, 130);
begin
  var LDefault := Columns.Count = Length(CKeys);
  for var I := 0 to Columns.Count - 1 do
  begin
    if not LDefault then
    begin
      Break;
    end;

    var LCol := Columns[I];
    var LAlign := taLeftJustify;
    if I = 1 then
    begin
      LAlign := taRightJustify;
    end;

    LDefault := (LCol.Caption = SLang(CKeys[I])) and (LCol.Width = CWidths[I]) and (LCol.Alignment = LAlign);
  end;

  Result := StoredUnlessDefault(Self, LDefault);
end;

destructor TShellListView.Destroy;
begin
  { 주의: 표식을 먼저 내린다 — 아직 돌고 있는 워커의 결과가 이 뒤에 도착해도 아무것도 만지지
    않는다. 토큰은 참조 카운트로 살아 있으므로 그 콜백이 안전하게 읽고 물러난다. }
  FAlive.Alive := False;
  FreeAndNil(FIconCache);
  inherited Destroy;

  // 아이템이 가리키던 노드는 아이템이 다 사라진 뒤에 내린다.
  FreeAndNil(FAllNodes);
end;

function TShellListView.MatchesMask(const AName: string): Boolean;
begin
  if FFileMask = '' then
  begin
    Exit(True);
  end;

  for var LPart in FFileMask.Split([';']) do
  begin
    var LPat := LPart.Trim;
    if LPat = '' then
    begin
      Continue;
    end;

    { '*.*' 는 '모두'를 뜻한다 — MatchesMask 규칙으로는 점 없는 이름이 빠진다. }
    if (LPat = '*') or (LPat = '*.*') then
    begin
      Exit(True);
    end;

    if TPath.MatchesPattern(AName, LPat, False) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TShellListView.ReloadItems;
var
  { 완료 콜백이 캡처한다 — 인라인 변수는 캡처할 수 없다. }
  LGen: Integer;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: 목록은 <b>지금</b> 비운다 — 비동기로 읽는 동안 옛 폴더의 내용을 남겨 두면, 이미 딴
    폴더로 옮겨 간 사용자가 그것을 지금 폴더의 내용으로 읽는다. }
  ClearItems;
  FNodesValid := False;
  if FAllNodes <> nil then
  begin
    FAllNodes.Clear;
  end;

  Inc(FLoadGen);
  LGen := FLoadGen;

  if not FAsyncLoad then
  begin
    FLoading := False;

    var LKids := EnumShellChildren(FRootFolder, FShowFiles);
    try
      FillItems(LKids);
    finally
      LKids.Free;
    end;

    DoLoaded;

    Exit;
  end;

  FLoading := True;
  EnumShellChildrenAsync(FRootFolder, FShowFiles, FAlive,
    procedure(AItems: TObjectList<TShellNode>)
    begin
      { 주의: 그 사이 더 새 요청이 있었다 — 늦게 온 옛 결과로 덮으면 화면이 뒤로 간다. }
      if LGen <> FLoadGen then
      begin
        Exit;
      end;

      FLoading := False;
      FillItems(AItems);
      DoLoaded;
    end);
end;

procedure TShellListView.DoLoaded;
begin
  if Assigned(FOnLoaded) then
  begin
    FOnLoaded(Self);
  end;
end;

procedure TShellListView.FillItems(AKids: TObjectList<TShellNode>);
begin
  { 노드를 전부 넘겨받아 든다 — 걸러 낸 것도 버리지 않는다(필터가 바뀌면 다시 쓴다). }
  if FAllNodes = nil then
  begin
    FAllNodes := TObjectList<TShellNode>.Create(True);
  end;

  AKids.OwnsObjects := False;
  for var LNode in AKids do
  begin
    FAllNodes.Add(LNode);
  end;

  AKids.Clear;

  FNodesFolder := FRootFolder;
  FNodesShowFiles := FShowFiles;
  FNodesValid := True;

  BuildItemsFromNodes;
end;

procedure TShellListView.RefilterItems;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: 필터(형식·이름·폴더 표시)는 열거 결과를 거르는 것뿐이다 — 디스크를 다시 읽을 까닭이 없다. 검색 칸에
    한 글자 칠 때마다 다시 열거하면 네트워크 폴더에서는 글자마다 멈춘다. }
  if FLoading then
  begin
    Exit;   // 읽는 중이다 — 도착하면 지금의 필터로 거른다.
  end;

  if not FNodesValid or (FNodesFolder <> FRootFolder) or (FNodesShowFiles <> FShowFiles) then
  begin
    ReloadItems;

    Exit;
  end;

  ClearItems;
  BuildItemsFromNodes;
  DoLoaded;
end;

procedure TShellListView.BuildItemsFromNodes;
begin
  BeginUpdate;   { 대량 추가 — 레이아웃 1회만(O(N²) 방지) }
  try
    { 주의: <c>..</c> 는 <b>맨 앞</b>이다 — 탐색기·명령 프롬프트가 그 자리에 두고, 정렬해도
      맨 위에 남는다. 올라갈 곳이 없으면 내지 않는다(ShowParentItem 의 설명 참조). }
    FHasParentRow := FShowParentItem and HasParentFolder;

    if FHasParentRow then
    begin
      var LUp := AddItem('..');
      LUp.SubItems.Add('');
      LUp.SubItems.Add('');
      LUp.SubItems.Add('');
    end;

    for var LSn in FAllNodes do
    begin
      { 형식 필터는 파일에만 — 폴더를 거르면 탐색 자체가 막힌다.
        이름 검색은 폴더에도 적용한다(탐색기의 검색과 같은 감각). }
      var LDrop := not LSn.IsFolder and not MatchesMask(LSn.DisplayName);

      { 주의: 폴더를 내지 않기로 했으면 여기서 뗀다 — 열거 쪽에는 「파일만」을 부탁할 인자가 없다. }
      if LSn.IsFolder and not FShowFolders then
      begin
        LDrop := True;
      end;

      if not LDrop and (FNameFilter <> '') then
      begin
        LDrop := not ContainsText(LSn.DisplayName, FNameFilter);
      end;

      if LDrop then
      begin
        Continue;
      end;

      var LIt := AddItem(LSn.DisplayName);
      LIt.Data     := LSn;
      LIt.OwnsData := False;   // 노드의 주인은 FAllNodes 다

      { 크기: 폴더는 빈 문자열, 파일은 사람친화 크기 }
      if LSn.IsFolder then
      begin
        LIt.SubItems.Add('');
      end
      else
      begin
        LIt.SubItems.Add(FormatShellSize(LSn.Size));
      end;

      LIt.SubItems.Add(LSn.TypeName);

      { 수정일: 0 이면 빈 문자열 }
      if LSn.Modified = 0 then
      begin
        LIt.SubItems.Add('');
      end
      else
      begin
        LIt.SubItems.Add(FormatDateTime('yyyy-mm-dd hh:nn', LSn.Modified));
      end;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TShellListView.SetRootFolder(const AValue: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 순환 갱신 방지: 동일 경로이면 즉시 반환(트리-리스트 동기 시 무한루프 차단) }
  if FRootFolder = AValue then
  begin
    Exit;
  end;

  FRootFolder := AValue;
  ReloadItems;

  if Assigned(FOnFolderChanged) then
  begin
    FOnFolderChanged(Self);
  end;
end;

procedure TShellListView.SetFileMask(const AValue: string);
begin
  if FFileMask = AValue then
  begin
    Exit;
  end;

  FFileMask := AValue;
  RefilterItems;
end;

procedure TShellListView.SetNameFilter(const AValue: string);
begin
  if FNameFilter = AValue then
  begin
    Exit;
  end;

  FNameFilter := AValue;
  RefilterItems;
end;

procedure TShellListView.SetShowFolders(AValue: Boolean);
begin
  if FShowFolders = AValue then
  begin
    Exit;
  end;

  FShowFolders := AValue;
  RefilterItems;
end;

procedure TShellListView.SetShowParentItem(AValue: Boolean);
begin
  if FShowParentItem = AValue then
  begin
    Exit;
  end;

  FShowParentItem := AValue;
  RefilterItems;
end;

function TShellListView.HasParentFolder: Boolean;
begin
  { 주의: 셸 네임스페이스에 물어야 한다 — 드라이브 루트('C:\')의 부모는 「내 PC」이지 없음이
    아니다. 경로 문자열을 자르는 옛 판정은 거기서 False 를 주어 <c>..</c> 줄을 내지 않았다. }
  Result := (FRootFolder <> '') and (ShellParentOf(FRootFolder) <> '');
end;

procedure TShellListView.SetShowFiles(AValue: Boolean);
begin
  if FShowFiles = AValue then
  begin
    Exit;
  end;

  FShowFiles := AValue;
  ReloadItems;
end;

function TShellListView.ItemIconBitmap(AIndex: Integer): ID2D1Bitmap;
begin
  Result := nil;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 디바이스 세대 변화(디바이스 로스/재생성) 감지 → 아이콘 캐시 무효화.
    RenderTarget in-place 재생성으로 D2D 포인터는 불변 → DeviceGeneration 으로 감지. }
  if Assigned(D2D) and (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    FLastDeviceGen := D2D.DeviceGeneration;
    FIconCache.Invalidate;
  end;

  if not Assigned(D2D) then
  begin
    Exit;
  end;

  { 주의: <c>..</c> 줄은 셸 노드가 없다 — 폴더 아이콘을 속성만으로 물어 쓴다(디스크를 보지 않는다). }
  if FHasParentRow and (AIndex = 0) then
  begin
    if FParentIconIndex < 0 then
    begin
      var LInfo: TSHFileInfo;
      FillChar(LInfo, SizeOf(LInfo), 0);

      if SHGetFileInfo('folder', FILE_ATTRIBUTE_DIRECTORY, LInfo, SizeOf(LInfo),
        SHGFI_SYSICONINDEX or SHGFI_SMALLICON or SHGFI_USEFILEATTRIBUTES) <> 0 then
      begin
        FParentIconIndex := LInfo.iIcon;
      end;
    end;

    if FParentIconIndex >= 0 then
    begin
      Result := FIconCache.IconBitmap(FParentIconIndex, MulDiv(16, CurrentPPI, 96), D2D);
    end;

    Exit;
  end;

  if not (Items[AIndex].Data is TShellNode) then
  begin
    Exit;
  end;

  var LSize := 16;

  if ViewStyle = lvsLargeIcon then
  begin
    LSize := 32;
  end;

  Result := FIconCache.IconBitmap(
    TShellNode(Items[AIndex].Data).SysIconIndex,
    MulDiv(LSize, CurrentPPI, 96),
    D2D);
end;

function TShellListView.SelectedPath: string;
begin
  Result := '';
  if (SelectedIndex < 0) or (SelectedIndex >= Count) then
  begin
    Exit;
  end;

  if Items[SelectedIndex].Data is TShellNode then
  begin
    Result := TShellNode(Items[SelectedIndex].Data).PathName;
  end;
end;

function TShellListView.SelectedPaths: TArray<string>;
begin
  Result := [];

  for var I in SelectedIndices do
  begin
    if Items[I].Data is TShellNode then
    begin
      Result := Result + [TShellNode(Items[I].Data).PathName];
    end;
  end;
end;

procedure TShellListView.GoUp;
begin
  if FRootFolder = '' then
  begin
    Exit;
  end;

  { 주의: <b>한 단계는 셸 네임스페이스가 정한다</b>. 경로 문자열을 자르면
    <c>C:\</c> 에서 「내 PC」를 건너뛰고 바탕화면으로 <b>두 단계</b> 올라간다
    (<c>C:\Users</c> → <c>C:\</c> → <b>바탕화면</b>). 자세한 근거는
    <see cref="ShellParentOf"/> 의 설명에 있다. }
  RootFolder := ShellParentOf(FRootFolder);
end;

procedure TShellListView.RefreshFolder;
begin
  ReloadItems;
end;

procedure TShellListView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 주의: <c>..</c> 를 <b>좌표로</b> 받는다.
    <see cref="DblClick"/> 는 <c>SelectedIndex</c> 에 기대는데, 그 값이 이 줄을 가리키지
    <b>않는</b> 순간이 있다 — 그러면 조용히 아무 일도 일어나지 않는다. 눌린 자리는 어긋날 수
    없으므로 이쪽을 <b>주된 길</b>로 둔다(<c>DblClick</c> 쪽은 키보드 경로를 위해 남긴다). }
  if FHasParentRow and (AButton = mbLeft) and (ssDouble in AShift) and (IndexAt(AX, AY) = 0) then
  begin
    GoUp;

    Exit;
  end;

  if (AButton <> mbRight) or (not FAllowShellMenu) then
  begin
    Exit;
  end;

  { 주의: 오른쪽 클릭은 선택을 옮기지 않는다 — 눌린 항목을 먼저 선택해야 메뉴 대상이 맞는다.
    그대로 두면 A 가 선택된 채 B 를 눌러 「삭제」를 고르면 A 가 지워진다. 빈 곳이면 메뉴를 띄우지 않는다. }
  var LHit := IndexAt(AX, AY);
  if LHit < 0 then
  begin
    Exit;
  end;

  SelectedIndex := LHit;

  var LPath := SelectedPath;
  if LPath = '' then
  begin
    Exit;
  end;

  var LPt := ClientToScreen(Point(AX, AY));
  ShowShellContextMenu(Handle, LPath, LPt.X, LPt.Y);
end;

procedure TShellListView.DblClick;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: <c>..</c> 줄 — 셸 노드가 없으므로 아래 판정에 걸리지 않는다. 여기서 먼저 받는다.
    주의: <b>인덱스가 아니라 <u>내용</u>으로 가른다</b>: 셸 노드가 없는 줄은 이것뿐이다.
    <c>SelectedIndex = 0</c> 으로 보던 판은 선택이 그 줄에 있지 <b>않은</b> 순간(더블클릭의
    두 번째 누름에서 선택이 아직 옮겨지지 않은 경우 등)에 조용히 새어 나갔다. }
  if FHasParentRow and (SelectedIndex >= 0) and (SelectedIndex < Count) and
    not (Items[SelectedIndex].Data is TShellNode) then
  begin
    GoUp;

    Exit;
  end;

  if (SelectedIndex >= 0) and (SelectedIndex < Count) then
  begin
    var LItem := Items[SelectedIndex];

    if LItem.Data is TShellNode then
    begin
      var LNode := TShellNode(LItem.Data);

      if LNode.IsFolder then
      begin
        { 폴더: 진입(RootFolder 변경) — inherited 호출 안 함(OnItemDblClick 억제) }
        RootFolder := LNode.PathName;
        Exit;
      end;

      { 파일 실행은 opt-in 이다. 꺼져 있으면 OnItemDblClick 만 발생시킨다. }
      if FAllowExecute and ShellExecuteItem(LNode.PathName) then
      begin
        Exit;
      end;
    end;
  end;

  { 파일 또는 선택 없음: 기본 동작(OnItemDblClick 발생) }
  inherited;
end;

{$ENDREGION}


{ ---- SCShellTreeComboBox ---- }


{$REGION 'TShellVisibility'}
constructor TShellVisibility.Create(ATree: TShellTreeView);
begin
  inherited Create(ATree);
  FTree := ATree;
end;

function TShellVisibility.GetShowLinux: Boolean;
begin
  Result := FTree.FShowLinux;
end;

function TShellVisibility.GetShowMobileDevices: Boolean;
begin
  Result := FTree.FShowMobileDevices;
end;

function TShellVisibility.GetShowNetwork: Boolean;
begin
  Result := FTree.FShowNetwork;
end;

procedure TShellVisibility.SetShowLinux(const AValue: Boolean);
begin
  FTree.SetShowLinux(AValue);
end;

procedure TShellVisibility.SetShowMobileDevices(const AValue: Boolean);
begin
  FTree.SetShowMobileDevices(AValue);
end;

procedure TShellVisibility.SetShowNetwork(const AValue: Boolean);
begin
  FTree.SetShowNetwork(AValue);
end;
{$ENDREGION}

{$REGION 'TShellTreeView'}
constructor TShellTreeView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAsyncLoad := True;
  FAlive := TAsync.NewAliveToken;
  FIconCache := TShellIconCache.Create;
  ShowHeader := False;

  // 평면 프로퍼티를 OI 에서 그룹핑하는 위임 서브객체. 값은 F필드/사설 세터에 위임한다.
  FVisibility := TShellVisibility.Create(Self);
end;

destructor TShellTreeView.Destroy;
begin
  { 주의: 표식을 먼저 내린다 — 아직 돌고 있는 워커의 결과가 이 뒤에 도착해도 아무것도 만지지
    않는다. 토큰은 참조 카운트로 살아 있으므로 그 콜백이 안전하게 읽고 물러난다. }
  FAlive.Alive := False;

  if Assigned(FShellList) then
  begin
    FShellList.RemoveFreeNotification(Self);
  end;

  FShellList := nil;
  FreeAndNil(FEnumerated);
  FreeAndNil(FVisibility);
  FreeAndNil(FIconCache);
  inherited Destroy;
end;

procedure TShellTreeView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbRight) or (not FAllowShellMenu) then
  begin
    Exit;
  end;

  { inherited 가 이미 눌린 노드를 선택했으므로 SelectedPath 가 대상이 맞다. }
  var LPath := GetSelectedPath;
  if LPath = '' then
  begin
    Exit;
  end;

  var LPt := ClientToScreen(Point(AX, AY));
  ShowShellContextMenu(Handle, LPath, LPt.X, LPt.Y);
end;

function TShellTreeView.CheckedPaths: TArray<string>;
begin
  var LNodes := CheckedNodes;
  SetLength(Result, Length(LNodes));

  var LCount := 0;
  for var LNode in LNodes do
  begin
    if LNode.Data is TShellNode then
    begin
      Result[LCount] := TShellNode(LNode.Data).PathName;
      Inc(LCount);
    end;
  end;

  { 셸 노드가 아닌 항목(가상 루트 등)은 경로가 없어 건너뛰었다 — 실제로 채운 만큼만 남긴다. }
  SetLength(Result, LCount);
end;

function TShellTreeView.SelectedPaths: TArray<string>;
begin
  var LNodes := SelectedNodes;
  SetLength(Result, Length(LNodes));

  var LCount := 0;
  for var LNode in LNodes do
  begin
    if LNode.Data is TShellNode then
    begin
      Result[LCount] := TShellNode(LNode.Data).PathName;
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);
end;

{ APath 가 AFolder 아래(또는 그 자신)인가 — 글자만 견주면 <c>C:\Work</c> 가 <c>C:\Works</c> 에
  걸린다. 경계(구분자)까지 함께 본다. }
function PathIsWithin(const APath, AFolder: string): Boolean;
begin
  if AFolder = '' then
  begin
    Exit(False);
  end;

  var LFolder := ExcludeTrailingPathDelimiter(AFolder);

  if SameText(APath, LFolder) then
  begin
    Exit(True);
  end;

  Result := APath.ToLower.StartsWith(IncludeTrailingPathDelimiter(LFolder).ToLower);
end;

// 파일 시스템 경로가 <b>아닌</b> 셸 통인가 — 「내 PC」·「라이브러리」·「제어판」처럼 안으로는
// 들어갈 수 있지만 자기 경로는 없는 노드.
//
// 주의: <b>빈 문자열만 보면 안 된다</b>. 「내 PC」의 경로는 <c>''</c> 가 아니라
//   <c>::</c> 로 시작하는 CLSID 다. 빈 문자열만 통으로 치면
//   <see cref="TShellTreeView.SelectPath"/> 는 <b>드라이브 안의 어떤 폴더도 찾지 못한다</b> —
//   첫 겹에서 「내 PC」를 열지 못하고 그대로 물러나기 때문이다.
//
// 주의: <b>이 주석을 중괄호로 감싸지 말 것</b> — CLSID 를 그대로 적으면 그 안의 닫는 중괄호가
//   주석을 <b>거기서 끝내</b> 엉뚱한 줄에서 파스 에러가 난다(같은 날 실측).
function IsShellContainer(const APath: string): Boolean;
begin
  Result := (APath = '') or APath.StartsWith('::');
end;

function TShellTreeView.SelectPath(const APath: string): Boolean;
begin
  Result := False;

  if APath = '' then
  begin
    Exit;
  end;

  { 주의: 뿌리를 아직 읽고 있으면 <b>기억해 두고 물러난다</b> — 지금 걸어도 노드가 없어 빈손으로
    돌아가고, 그러면 폴더 고르개가 매번 맨 위에서 열린다. 적재가 끝나는 자리에서 다시 부른다. }
  if FLoading then
  begin
    FPendingSelect := APath;

    Exit;
  end;

  var LTarget := ExcludeTrailingPathDelimiter(APath);
  var LLevel := RootNodes;
  var LFound: TTreeNode := nil;

  { 한 겹씩 내려간다. 각 겹에서 목표를 품은 노드를 찾고, 없으면 경로 없는 특별 노드를 열어 본다. }
  for var LDepth := 0 to 63 do
  begin
    var LNext: TTreeNode := nil;

    for var I := 0 to LLevel.Count - 1 do
    begin
      var LNode := LLevel[I];

      if not (LNode.Data is TShellNode) then
      begin
        Continue;
      end;

      if PathIsWithin(LTarget, TShellNode(LNode.Data).PathName) then
      begin
        LNext := LNode;

        Break;
      end;
    end;

    { 이 겹에 목표로 가는 길이 없다 — 「내 PC」처럼 경로가 없는 통을 열어 그 안에서 다시 본다. }
    if not Assigned(LNext) then
    begin
      var LOpened := False;

      for var I := 0 to LLevel.Count - 1 do
      begin
        var LNode := LLevel[I];

        if (LNode.Data is TShellNode) and IsShellContainer(TShellNode(LNode.Data).PathName) and
          (LNode.Children.Count = 0) then
        begin
          DoNodeExpand(LNode);
          LNode.Expanded := True;
          LOpened := True;
        end;
      end;

      if not LOpened then
      begin
        Break;
      end;

      { 방금 연 통들의 자식을 이 겹에 이어 다시 찾는다 — 통이 하나라는 보장은 없지만
        드라이브를 품은 것은 「내 PC」 하나뿐이라 첫 번째로 찾아지는 것이 답이다. }
      for var I := 0 to LLevel.Count - 1 do
      begin
        var LNode := LLevel[I];

        for var J := 0 to LNode.Children.Count - 1 do
        begin
          var LChild := LNode.Children[J];

          if (LChild.Data is TShellNode) and
            PathIsWithin(LTarget, TShellNode(LChild.Data).PathName) then
          begin
            LNext := LChild;

            Break;
          end;
        end;

        if Assigned(LNext) then
        begin
          Break;
        end;
      end;

      if not Assigned(LNext) then
      begin
        Break;
      end;
    end;

    LFound := LNext;

    if SameText(ExcludeTrailingPathDelimiter(TShellNode(LNext.Data).PathName), LTarget) then
    begin
      Break;
    end;

    { 아직 목표가 아니다 — 한 겹 더 내려가려면 지금 노드를 채워야 한다. }
    DoNodeExpand(LNext);
    LNext.Expanded := True;
    LLevel := LNext.Children;

    if LLevel.Count = 0 then
    begin
      Break;
    end;
  end;

  if not Assigned(LFound) then
  begin
    Exit;
  end;

  { 주의: 목록을 먼저 다시 세운다 — 방금 코드로 펼친 것이 표시 목록에 들어간 뒤라야 고를 수 있다
    (<c>SelectNode</c> 는 목록에 없는 노드를 그냥 무시한다). }
  BuildFlatList;
  SelectNode(LFound);

  Result := SameText(ExcludeTrailingPathDelimiter(TShellNode(LFound.Data).PathName), LTarget);
end;

function TShellTreeView.GetSelectedPath: string;
begin
  Result := '';
  var LNode := GetSelectedNode;

  if (LNode <> nil) and (LNode.Data is TShellNode) then
  begin
    Result := TShellNode(LNode.Data).PathName;
  end;
end;

// 바탕화면 루트의 자식 중 트리에 표시할지 여부(탐색기식 큐레이션).
// 휴지통·제어판·즐겨찾기는 항상 숨기고, 네트워크/Linux/휴대기기는 옵션에 따른다.
function TShellTreeView.AcceptDesktopNode(ANode: TShellNode): Boolean;
begin
  case ANode.SpecialKind of
    sikRecycleBin,
    sikControlPanel,
    sikQuickAccess:
    begin
      Result := False;
    end;

    sikNetwork:
    begin
      Result := FShowNetwork;
    end;

    sikLinux:
    begin
      Result := FShowLinux;
    end;

    sikOther:
    begin
      Result := FShowMobileDevices;
    end;
  else
    Result := True;   // sikThisPC, sikNormal
  end;
end;

procedure TShellTreeView.SetRootFolder(const AValue: string);
var
  { 완료 콜백이 캡처한다 — 인라인 변수는 캡처할 수 없다. }
  LGen: Integer;
begin
  FRootFolder := AValue;
  SelectedIndex := -1;
  ScrollTop := 0;
  RootNodes.Clear;

  if FEnumerated <> nil then
  begin
    FEnumerated.Clear;
  end;

  Inc(FLoadGen);
  LGen := FLoadGen;

  if not FAsyncLoad then
  begin
    FLoading := False;

    var LKids := EnumShellChildren(AValue, False);
    try
      FillRootNodes(LKids);
    finally
      LKids.Free;
    end;

    DoLoaded;

    Exit;
  end;

  { 뿌리를 비운 채로 한 번 그린다 — 옛 폴더의 나무가 남아 있으면 지금 뿌리로 읽힌다. }
  BuildFlatList;
  Invalidate;

  FLoading := True;
  EnumShellChildrenAsync(AValue, False, FAlive,
    procedure(AItems: TObjectList<TShellNode>)
    begin
      { 주의: 그 사이 더 새 요청이 있었다 — 늦게 온 옛 결과로 덮으면 화면이 뒤로 간다. }
      if LGen <> FLoadGen then
      begin
        Exit;
      end;

      FLoading := False;
      FillRootNodes(AItems);
      DoLoaded;

      { 주의: 적재를 기다리다 미뤄 둔 「이 폴더를 골라 둬라」를 이제 처리한다 — 뿌리가 없던
        시점에 부른 SelectPath 는 아무것도 찾지 못하고 False 를 돌려주었을 뿐이다. }
      if FPendingSelect <> '' then
      begin
        var LWanted := FPendingSelect;
        FPendingSelect := '';
        SelectPath(LWanted);
      end;
    end);
end;

procedure TShellTreeView.DoLoaded;
begin
  if Assigned(FOnLoaded) then
  begin
    FOnLoaded(Self);
  end;
end;

procedure TShellTreeView.FillRootNodes(AKids: TObjectList<TShellNode>);
begin
  AKids.OwnsObjects := False;

  for var LSn in AKids do
  begin
    // 바탕화면 루트('')에서만 탐색기식 큐레이션 필터 적용. 일반 폴더는 전부 표시.
    if (FRootFolder = '') and not AcceptDesktopNode(LSn) then
    begin
      LSn.Free;   // 트리로 소유 이전하지 않은 노드는 직접 해제(OwnsObjects=False)
      Continue;
    end;

    var LNode := RootNodes.Add(LSn.DisplayName);
    LNode.Data := LSn;
    LNode.OwnsData := True;
  end;

  BuildFlatList;
  Invalidate;
end;

procedure TShellTreeView.SetShowLinux(AValue: Boolean);
begin
  if FShowLinux = AValue then
  begin
    Exit;
  end;

  FShowLinux := AValue;

  if FRootFolder = '' then
  begin
    SetRootFolder('');
  end;
end;

procedure TShellTreeView.SetShowMobileDevices(AValue: Boolean);
begin
  if FShowMobileDevices = AValue then
  begin
    Exit;
  end;

  FShowMobileDevices := AValue;

  if FRootFolder = '' then
  begin
    SetRootFolder('');
  end;
end;

procedure TShellTreeView.SetShowNetwork(AValue: Boolean);
begin
  if FShowNetwork = AValue then
  begin
    Exit;
  end;

  FShowNetwork := AValue;

  if FRootFolder = '' then
  begin
    SetRootFolder('');
  end;
end;

procedure TShellTreeView.SetShellList(AValue: TShellListView);
begin
  if FShellList = AValue then
  begin
    Exit;
  end;

  if Assigned(FShellList) then
  begin
    FShellList.RemoveFreeNotification(Self);
  end;

  FShellList := AValue;

  if Assigned(FShellList) then
  begin
    FShellList.FreeNotification(Self);
  end;
end;

procedure TShellTreeView.Notification(AComponent: TComponent;
  AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if (AOperation = opRemove) and (AComponent = FShellList) then
  begin
    FShellList := nil;
  end;
end;

function TShellTreeView.GetNodeHasChildren(ANode: TTreeNode): Boolean;
begin
  Result := (ANode.Data is TShellNode) and TShellNode(ANode.Data).IsFolder;
end;

function TShellTreeView.NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap;
begin
  Result := nil;

  { 디바이스 세대 변화(디바이스 로스/재생성) 감지 → 아이콘 캐시 무효화.
    RenderTarget 은 in-place 재생성되어 D2D 포인터는 불변이므로 DeviceGeneration 으로 감지. }
  if Assigned(D2D) and (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    FLastDeviceGen := D2D.DeviceGeneration;
    FIconCache.Invalidate;
  end;

  if (ANode.Data is TShellNode) and Assigned(D2D) then
  begin
    Result := FIconCache.IconBitmap(
      TShellNode(ANode.Data).SysIconIndex,
      MulDiv(16, CurrentPPI, 96),
      D2D);
  end;
end;

procedure TShellTreeView.DoNodeClick(ANode: TTreeNode);
begin
  inherited DoNodeClick(ANode);

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;

  { FShellList 가 있을 때만 SelectedPath(노드 탐색 비용) 계산 }
  if Assigned(FShellList) then
  begin
    FShellList.RootFolder := SelectedPath;
  end;
end;

procedure TShellTreeView.DoNodeExpand(ANode: TTreeNode);
begin
  inherited DoNodeExpand(ANode);

  if (ANode.Children.Count = 0) and (ANode.Data is TShellNode) then
  begin
    { 주의: 하위 폴더가 없는 폴더는 펼칠 때마다 자식이 0 이라 매번 디스크를 다시 읽는다(네트워크 폴더에서는
      펼침 단추를 누를 때마다 멈춘다). 한 번 읽은 폴더는 적어 두고 다시 읽지 않는다. 루트를 다시 채우면 지운다. }
    var LPath := TShellNode(ANode.Data).PathName;
    if FEnumerated = nil then
    begin
      FEnumerated := TDictionary<string, Boolean>.Create;
    end;

    if FEnumerated.ContainsKey(LPath) then
    begin
      Exit;
    end;

    FEnumerated.AddOrSetValue(LPath, True);

    var LKids := EnumShellChildren(LPath, False);
    try
      LKids.OwnsObjects := False;

      for var LSn in LKids do
      begin
        var LChild := ANode.AddChild(LSn.DisplayName);
        LChild.Data := LSn;
        LChild.OwnsData := True;
      end;

      { 주의: 자식은 <b>지금</b> 생겼다 — 부모를 체크한 시점에는 없었으므로 전파가 닿지 않았다.
        채운 직후 다시 도장을 찍지 않으면, 체크된 폴더를 펼쳤을 때 안이 전부 비어 있고
        부모의 체크 표시도 집계 규칙에 따라 조용히 풀린다.
        주의: 조건을 달지 않는다 — Checked 게터는 이미 자식을 집계하므로 방금 채운 자식(전부
        해제 상태)을 보고 False 를 돌려준다. 저장된 값을 도로 찍는 이 호출 자체가 판별이다. }
      ANode.ApplyCheckToChildren;
    finally
      LKids.Free;
    end;
  end;
end;
{$ENDREGION}


{ ---- Vcl.Shell.ShellCtrls ---- }


type
  // 셸 트리는 OnNodeDblClick 을 공개하지 않는다 — 키보드 Enter 를 받으려고 연다.
  TShellTreeAccess = class(TShellTreeView);

{$REGION 'TShellTreeComboBox'}
constructor TShellTreeComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 주의: 경로는 고르는 것이지 치는 것이 아니다 — 손으로 친 값을 받으면 존재·권한·형식 검사가
    이 칸의 일이 된다. }
  ReadOnly := True;

  FTree := TShellTreeView.Create(Self);

  { 주의: <b>Parent 를 여기서 주지 않는다</b> — 드롭다운이 열릴 때 팝업이 데려간다(그 전에 붙이면
    칸 옆에 트리가 그대로 보인다). 수명은 Owner 인 이 컨트롤이 갖는다. }
  FTree.OnChange := TreeChanged;
  { 주의: 키보드로도 고를 수 있어야 한다 — OnChange 는 마우스 클릭에서만 오고, 트리의 Enter 는 두 번 누르기로 간다.
    그것을 받지 않으면 화살표로 폴더를 찾아 Enter 를 눌러도 아무것도 정해지지 않았다. }
  TShellTreeAccess(FTree).OnNodeDblClick := TreeNodeDblClick;

  DropdownControl := FTree;
  DropdownHeight := 320;
end;

function TShellTreeComboBox.IsTextStored: Boolean;
begin
  Result := False;
end;

procedure TShellTreeComboBox.SetPath(const AValue: string);
begin
  if SameText(FPath, AValue) then
  begin
    Exit;
  end;

  FPath := AValue;

  { 칸에는 <b>전체 경로</b>를 적는다 — 폴더 이름만 적으면 같은 이름이 여럿일 때 어디인지 모른다. }
  Text := FPath;
end;

function TShellTreeComboBox.KeysGoToDropdown: Boolean;
begin
  Result := True;
end;

procedure TShellTreeComboBox.ShowDropdown;
begin
  { 주의: <b>뿌리는 여기서 채운다</b> — 아무도 <c>RootFolder</c> 를 넣어 주지 않으면 트리는
    <b>빈 채로 열린다</b>(생성자는 트리를 만들기만 했다). 컴파일도 통과하고 예외도 없이
    드롭다운만 비어 있어 오래 드러나지 않았다.
    주의: 생성자가 아니라 <b>처음 열 때</b>인 까닭: 한 번도 열지 않는 폼에서까지 셸 열거 값을
    치를 이유가 없다. 두 번째부터는 노드가 있으므로 다시 읽지 않는다. }
  if not FRootRequested then
  begin
    FRootRequested := True;
    FTree.RootFolder := '';
  end;

  { 주의: <b>열기 <u>전에</u> 고른다</b> —<c>inherited</c> 는 자체 모달 루프를
    돌아 <b>닫힐 때까지 돌아오지 않는다</b>. 뒤에 두면 사용자가 이미 고르고 닫은 다음에야
    선택이 바뀐다.
    주의: 그러지 않으면 늘 맨 위에서 시작해, 깊은 폴더를 쓰는 사람은 열 때마다 같은 길을 다시
    내려가야 한다.
    주의: 뿌리를 방금 요청했으면 트리는 아직 읽는 중이다 — <c>SelectPath</c> 가 그 경로를
    기억해 두었다가 적재가 끝난 자리에서 스스로 다시 고른다. }
  if (FPath <> '') and TDirectory.Exists(FPath) then
  begin
    FTree.SelectPath(FPath);
  end;

  inherited;
end;

procedure TShellTreeComboBox.TreeNodeDblClick(ANode: TTreeNode);
begin
  TreeChanged(FTree);
end;

procedure TShellTreeComboBox.TreeChanged(ASender: TObject);
begin
  var LPath := FTree.SelectedPath;

  { 폴더가 아닌 것(특별 노드)을 눌렀다 — 고를 값이 아니므로 열어 둔 채로 둔다. }
  if (LPath = '') or not TDirectory.Exists(LPath) then
  begin
    Exit;
  end;

  FPath := LPath;
  Text := FPath;

  { 값을 확정하고 닫는다 — 폴더를 고르는 일에 「확인」을 한 번 더 누를 이유가 없다. }
  AcceptDropdownValue(FPath);

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;
{$ENDREGION}


var
  ShellCtrlsResStrings: array[0..0] of TResStringItem;

initialization
  ShellCtrlsResStrings[0].Res := @SShellCoreEnumFailedFormat; ShellCtrlsResStrings[0].Name := 'SShellCoreEnumFailedFormat';
  RegisterLangStrings('Vcl.Shell.ShellCtrls', ShellCtrlsResStrings);
  { Vcl.Shell.ShellCtrls }

  { 형식 이름 캐시는 처음 쓸 때 만든다(ShellTypeNameOf). 여기서는 할 일이 없지만
    finalization 은 initialization
  { 캐시와 잠금을 여기서 만든다 — 처음 쓸 때 만들면 두 스레드가 동시에 만들 수 있다. }
  GTypeNameLock := TObject.Create;
  GTypeNameCache := TDictionary<string, string>.Create;


finalization
  GIconIndices.Free;
  { Vcl.Shell.ShellCtrls }

  FreeAndNil(GTypeNameCache);
  FreeAndNil(GTypeNameLock);
  UnregisterLangStrings(ShellCtrlsResStrings);

end.
