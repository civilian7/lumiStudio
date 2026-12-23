/// <summary>
///   TFileTreeView — TCustomTreeView 확장. 폴더와 파일을 함께 내는 셸 D2D 트리.
/// </summary>
/// <remarks>
///   주의: <see cref="TShellTreeView"/> 를 고치지 않고 따로 둔 까닭: 그 트리는 여러 앱과
///   대화상자가 <b>폴더 고르개</b>로 쓴다. 거기에 파일 표시·거르기·부분 새로 고침을 얹으면
///   쓰지도 않는 앱이 새 코드 경로를 지나고, 「폴더만 보이는 트리」라는 뜻이 흐려진다.
///   <para>주의: 바탕(셸 열거·아이콘 캐시)은 <see cref="Vcl.Shell.ShellCtrls"/> 에 이미 갈라져 있어
///   그대로 쓴다.</para>
///   <para>주의: 바탕화면 루트('')·「내 PC」 같은 특수 통은 다루지 않는다 — 이 트리의 뿌리는
///   <b>실재하는 폴더</b>다(앱의 작업 폴더). 그런 자리를 고르는 일은 폴더 고르개의 몫이다.</para>
/// </remarks>
unit Vcl.FileTreeView;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Winapi.D2D1,
  System.Async,
  Vcl.Shell.ShellCtrls,
  Vcl.TreeView;
{$ENDREGION}

type
  /// <summary>
  ///   <see cref="TFileTreeView.OnFilterItem"/> 가 항목 하나를 보일지 물을 때 발생합니다.
  /// </summary>
  /// <param name="ASender">이벤트를 낸 트리.</param>
  /// <param name="APath">대상의 파일 시스템 경로.</param>
  /// <param name="AIsFolder">폴더면 True.</param>
  /// <param name="AVisible">
  ///   들어올 때는 <see cref="TFileTreeView.FileMask"/> 판정까지 반영된 값이다.
  ///   <c>False</c> 로 내리면 숨긴다 — 이미 숨겨진 것을 다시 보이게 되돌릴 수는 없다.
  /// </param>
  TFileFilterEvent = procedure(ASender: TObject; const APath: string; AIsFolder: Boolean;
    var AVisible: Boolean) of object;

  /// <summary>
  ///   폴더와 파일을 함께 내는 D2D 셸 트리. <see cref="TCustomTreeView"/> 를 확장해
  ///   <see cref="Vcl.Shell.ShellCtrls"/> 로 파일 시스템을 읽고, <see cref="FileMask"/>·
  ///   <see cref="OnFilterItem"/> 으로 거른다.
  /// </summary>
  /// <remarks>
  ///   주의: 거르기(<see cref="ReapplyFilter"/>)는 <see cref="TCustomTreeView.FilterText"/> 를
  ///   쓰지 않는다 — 그것은 검색어가 있을 때만 켜지고 판정이 부분일치 하나뿐이라, 파일
  ///   마스크·<see cref="OnFilterItem"/> 같은 상시 구조적 거르기에 맞지 않는다. 대신 폴더마다
  ///   읽어 둔 <b>전체</b>(거르기 전) 목록을 이 컨트롤이 직접 들고 있다가, 거르기 조건이 바뀔
  ///   때마다 그 캐시에서 자식을 다시 골라낸다 — 디스크를 다시 읽지 않는다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TFileTreeView = class(TCustomTreeView)
  private
    { 비동기 콜백이 잡는 생존 표식 — 소멸자에서 내리면 늦게 도착한 결과가 아무것도 만지지 않는다.
      주의: 일반 private 다 — strict private 는 class var/class 생성자·소멸자 전용(전역 규칙)이고,
      TShellTreeView 도 같은 필드를 일반 private 에 둔다. }
    FAlive: IAliveToken;
    FAsyncLoad: Boolean;
    FFileMask: string;
    FIconCache: TShellIconCache;
    FLastDeviceGen: Cardinal;
    { DoNodeSelect 로 마지막으로 알린 경로 — 같은 경로를 다시 알리지 않는다(재클릭·중복 훅 방지). }
    FLastReportedPath: string;
    FLoadGen: Integer;
    FLoading: Boolean;
    { 적재 중에 들어온 SelectPath 요청 — 뿌리가 채워진 뒤에 다시 시도한다. }
    FPendingSelect: string;
    { 폴더별로 읽어 둔 <b>전체</b>(거르기 전) 자식 목록. 키는 그 폴더를 나타내는 노드 —
      ReapplyFilter 가 디스크 없이 다시 거를 수 있는 것은 이 캐시 덕분이다. }
    FRawChildren: TObjectDictionary<TTreeNode, TObjectList<TShellNode>>;
    FRootFolder: string;
    { 루트 자신의 전체 자식 목록 — 루트에는 그것을 담을 노드가 없어 따로 둔다. }
    FRootRaw: TObjectList<TShellNode>;

    FOnChange: TNotifyEvent;
    FOnFilterItem: TFileFilterEvent;
    FOnLoaded: TNotifyEvent;

    function  Accept(ASn: TShellNode): Boolean;
    procedure FillNodes(ANodes: TTreeNodes; AKids: TObjectList<TShellNode>);
    function  FindNodeForPath(const APath: string): TTreeNode;
    function  GetSelectedPath: string;
    /// <summary>
    ///   루트를 읽어 트리를 채운다 — <see cref="SetRootFolder"/> 와 <see cref="RefreshFolder"/>
    ///   (루트 자신을 가리킬 때)가 공유한다.
    /// </summary>
    /// <param name="AFolder">읽을 루트 경로.</param>
    /// <param name="AResetView">
    ///   True 면 선택·스크롤을 처음으로 되돌린다(<see cref="SetRootFolder"/> — 다른 폴더로
    ///   옮겨 가는 것이므로). False 면 지금 스크롤·선택 위치를 건드리지 않는다
    ///   (<see cref="RefreshFolder"/> — 「새로 고침」은 보던 자리를 지켜야 한다).
    /// </param>
    /// <remarks>
    ///   주의: 두 호출부가 각자 <c>FLoadGen</c> 을 따로 손대면, 한쪽이 비동기로 읽는 도중 다른
    ///   쪽이 새로 읽기 시작해도 <b>먼저 걸린 콜백이 그 사실을 모른다</b> — 늦게 온 결과가
    ///   방금 설치한 <c>FRootRaw</c> 를 해제 없이 덮어써 새고, 화면도 되돌아간다. 이 메서드
    ///   하나가 <c>FLoadGen</c> 을 도맡아 매번 새로 증가시키므로 그런 경로가 아예 없다.
    /// </remarks>
    procedure LoadRoot(const AFolder: string; AResetView: Boolean);
    function  MatchesMask(const AName: string): Boolean;
    procedure PurgeChildrenCache(AChildren: TTreeNodes);
    procedure PurgeRawCache(ANode: TTreeNode);
    /// <summary>선택 경로가 지난번 알린 값과 다를 때만 <see cref="OnChange"/> 를 낸다.</summary>
    procedure ReportPathChange;
    procedure SetFileMask(const AValue: string);
    procedure SetRootFolder(const AValue: string);
  protected
    function  GetNodeHasChildren(ANode: TTreeNode): Boolean; override;
    function  NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap; override;
    procedure DoNodeExpand(ANode: TTreeNode); override;
    /// <summary>
    ///   선택이 <b>사용자 조작으로</b> 바뀔 때 발생 — 마우스 클릭·우클릭·방향키를 모두 포함한다
    ///   (조상 <see cref="TCustomTreeView.DoNodeSelect"/> 의 계약: 실제로 선택 인덱스가
    ///   바뀐 경우에만, 프로그램적 <see cref="TCustomTreeView.SelectNode"/> 에서는 부르지
    ///   않는다). <see cref="ReportPathChange"/> 로 <see cref="OnChange"/> 를 낸다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="DoNodeClick"/> 을 쓰지 않는다 — 그것은 왼쪽 클릭에서만 불리고 <b>선택이
    ///   그대로여도</b> 매번 불려, 이미 고른 노드를 다시 눌러도 <see cref="OnChange"/> 가 헛
    ///   발생했다. 방향키 이동도 잡지 못했다(Vcl.TreeView.pas 의 MouseDown/KeyDown 두 호출부를
    ///   비교해 확인함). <c>DoNodeSelect</c> 가 이 둘을 한 곳에서 바르게 잡는다.
    /// </remarks>
    procedure DoNodeSelect(ANode: TTreeNode); override;
    /// <summary>루트 적재가 끝났을 때 <see cref="OnLoaded"/> 를 발생시킵니다.</summary>
    procedure DoLoaded; virtual;
    procedure RestoreSelection(const APath: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>그 노드가 폴더가 아니라 파일을 나타내는지.</summary>
    /// <param name="ANode">물어볼 노드.</param>
    /// <returns>셸 노드이면서 파일이면 True.</returns>
    function  IsFileNode(ANode: TTreeNode): Boolean;
    /// <summary>그 노드의 파일 시스템 경로.</summary>
    /// <param name="ANode">물어볼 노드.</param>
    /// <returns>노드의 경로. 셸 노드가 아니면 빈 문자열.</returns>
    function  NodePath(ANode: TTreeNode): string;
    /// <summary>그 경로가 보이도록 조상을 펼치고 고릅니다. 파일에도 됩니다.</summary>
    /// <param name="APath"><see cref="RootFolder"/> 아래의 파일 또는 폴더 경로.</param>
    /// <returns>
    ///   경로 전체가 정확히 일치해 골랐으면 True. <see cref="RootFolder"/> 밖이면 무조건 False.
    /// </returns>
    /// <remarks>
    ///   주의: 적재 중이면 기억해 두고 물러납니다 — 지금 걸어도 노드가 없어 빈손으로 돌아갑니다
    ///   (적재가 끝나면 저절로 다시 시도합니다).
    ///   <para>주의: <b>False 를 돌려줘도 선택이 옮겨졌을 수 있습니다</b> — 찾는 도중 더 내려갈
    ///   길이 없으면(존재하지 않는 하위 경로 등) <b>거기까지 찾은 가장 가까운 조상</b>을 고른
    ///   채로 False 를 돌려줍니다. 정확한 결과가 필요하면 실패해도 <see cref="SelectedPath"/> 를
    ///   다시 읽으십시오.</para>
    /// </remarks>
    function  SelectPath(const APath: string): Boolean;
    /// <summary>
    ///   디스크를 다시 읽지 않고, 이미 읽어 둔 폴더마다 <see cref="FileMask"/>·
    ///   <see cref="OnFilterItem"/> 거르기만 다시 적용합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="FileMask"/>·<see cref="OnFilterItem"/> 의 판정 기준이 바뀌었을 때
    ///   부릅니다(두 세터 중 <see cref="FileMask"/> 쪽은 스스로 이것을 부릅니다). 펼쳐진
    ///   상태는 그대로 유지됩니다.
    /// </remarks>
    procedure ReapplyFilter;
    /// <summary>폴더 하나만 다시 읽습니다 — 펼침·선택은 유지됩니다.</summary>
    /// <param name="APath"><see cref="RootFolder"/> 자신이거나 이미 펼쳐 본 적 있는 하위 폴더.</param>
    /// <remarks>
    ///   새 파일·폴더를 만든 뒤 부르십시오. 주의: 펼쳐져 있던 하위 폴더까지 되살리지 않습니다
    ///   (v1) — 그 폴더의 바로 아래만 다시 읽습니다.
    ///   <para>주의: <paramref name="APath"/> 가 <see cref="RootFolder"/> 자신이면 <see cref="AsyncLoad"/>
    ///   를 따라 워커 스레드에서 읽습니다(<see cref="SetRootFolder"/> 와 같은 경로). 하위 폴더는
    ///   <b>항상 동기</b>로 읽습니다 — 폴더 하나를 읽는 비용은 그 폴더를 펼치는 비용과 같고,
    ///   펼치기는 이 컨트롤도 <see cref="TShellTreeView"/> 도 늘 동기이기 때문입니다. 비동기가
    ///   필요한 것은 「뿌리 전체」처럼 트리가 통째로 빌 때뿐입니다.</para>
    /// </remarks>
    procedure RefreshFolder(const APath: string);

    /// <summary>루트를 워커 스레드에서 읽고 있는 중인지.</summary>
    property Loading: Boolean read FLoading;
    /// <summary>현재 선택된 노드의 파일 시스템 경로(읽기 전용). 선택 없으면 빈 문자열.</summary>
    property SelectedPath: string read GetSelectedPath;
  published
    /// <summary>루트를 <b>워커 스레드에서</b> 읽을지 여부(기본 True).</summary>
    property AsyncLoad: Boolean read FAsyncLoad write FAsyncLoad default True;
    /// <summary>
    ///   보일 <b>파일</b>을 거르는 <c>;</c> 구분 패턴(예: <c>'*.md;*.txt'</c>). 빈 문자열이면
    ///   전부 표시합니다.
    /// </summary>
    /// <remarks>주의: 폴더는 이 마스크를 타지 않습니다 — 걸리면 그 아래로 내려갈 길이 막힙니다.</remarks>
    property FileMask: string read FFileMask write SetFileMask;
    /// <summary>노드 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트.</summary>
    property Images;
    /// <summary>키보드로 노드를 옮기므로 기본으로 탭 정지점이다.</summary>
    property TabStop default True;
    /// <summary>트리에 표시할 루트 폴더 경로.</summary>
    /// <remarks>
    ///   주의: <b>실재하는 폴더</b>만 받는다 — <see cref="TShellTreeView"/> 와 달리 바탕화면
    ///   루트(빈 문자열)나 「내 PC」류의 가상 통(<c>'::{GUID}'</c>)은 열지 않는다. 그런 값을
    ///   주면 나열하지 않고 트리를 <b>비운 채로</b> 둔다 — 이 컨트롤의 뿌리는 앱의 작업
    ///   폴더 하나로 한정한다는 설계다.
    /// </remarks>
    property RootFolder: string read FRootFolder write SetRootFolder;
    { 주의: 조상(TCustomTreeView)이 protected 로 선언한 것을 여기서 끌어올린다 — 파일 판에서
      오른쪽 단추 메뉴는 <b>있는 것이 보통</b>이라(열기·새로 만들기·경로 복사), 쓰는 쪽이
      조상을 파고들게 두지 않는다. }
    property OnNodeContextMenu;
    /// <summary>선택된 노드가 변경될 때 발생합니다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>
    ///   항목 하나를 보일지 앱에 묻습니다. <see cref="FileMask"/> 판정을 <b>통과한 뒤</b>에만
    ///   불립니다.
    /// </summary>
    property OnFilterItem: TFileFilterEvent read FOnFilterItem write FOnFilterItem;
    /// <summary>루트 적재가 <b>끝났을 때</b> 발생합니다(동기·비동기 모두).</summary>
    property OnLoaded: TNotifyEvent read FOnLoaded write FOnLoaded;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Winapi.Windows,
  Vcl.Direct2D;
{$ENDREGION}

{$REGION 'TFileTreeView'}
constructor TFileTreeView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAsyncLoad := True;
  FAlive := TAsync.NewAliveToken;
  FIconCache := TShellIconCache.Create;
  FRawChildren := TObjectDictionary<TTreeNode, TObjectList<TShellNode>>.Create([doOwnsValues]);
  ShowHeader := False;
end;

destructor TFileTreeView.Destroy;
begin
  { 주의: 표식을 먼저 내린다 — 아직 돌고 있는 워커의 결과가 이 뒤에 도착해도 아무것도 만지지
    않는다. 토큰은 참조 카운트로 살아 있으므로 그 콜백이 안전하게 읽고 물러난다. }
  FAlive.Alive := False;

  FreeAndNil(FRawChildren);
  FreeAndNil(FRootRaw);
  FreeAndNil(FIconCache);
  inherited Destroy;
end;

function TFileTreeView.Accept(ASn: TShellNode): Boolean;
begin
  Result := True;

  if not ASn.IsFolder and (FFileMask <> '') then
  begin
    Result := MatchesMask(ASn.DisplayName);
  end;

  if Result and Assigned(FOnFilterItem) then
  begin
    FOnFilterItem(Self, ASn.PathName, ASn.IsFolder, Result);
  end;
end;

procedure TFileTreeView.DoLoaded;
begin
  if Assigned(FOnLoaded) then
  begin
    FOnLoaded(Self);
  end;
end;

procedure TFileTreeView.DoNodeExpand(ANode: TTreeNode);
begin
  inherited DoNodeExpand(ANode);

  { 주의: Children.Count 로 「이미 열었는가」를 재지 않는다 — 마스크로 자식이 전부 걸러지면
    Count 는 늘 0 이라 펼 때마다 디스크를 다시 읽게 된다. 캐시 유무로 재야 한 번만 읽는다. }
  if not (ANode.Data is TShellNode) or FRawChildren.ContainsKey(ANode) then
  begin
    Exit;
  end;

  var LKids := EnumShellChildren(TShellNode(ANode.Data).PathName, True);
  FRawChildren.Add(ANode, LKids);
  FillNodes(ANode.Children, LKids);
end;

procedure TFileTreeView.DoNodeSelect(ANode: TTreeNode);
begin
  inherited DoNodeSelect(ANode);

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  ReportPathChange;
end;

{ ANodes 를 AKids(캐시가 들고 있는 전체 목록)로 다시 채운다 — 이미 있는 자식은 그대로 두어
  펼침·캐시를 보존하고, 지금 목록에 없거나(디스크에서 사라짐) 거르기를 더는 통과 못 하는
  자식만 지운다(그 아래 캐시도 함께). 새로 거르기를 통과한 항목만 뒤에 덧붙인다.
  주의: 초기 적재(ANodes 가 비어 있음)에서는 「모두 새로 추가」로 자연히 좁혀진다.
  주의: Accept 는 AKids 항목마다 <b>딱 한 번</b>만 부른다(LAccepted 에 결과를 담아 재사용) —
  ReapplyFilter 는 검색창 키 입력마다 이 함수를 돌리므로, 이미 보이는 항목마다 두 번씩
  부르면 그 배가 그대로 타이핑 지연이 된다. }
procedure TFileTreeView.FillNodes(ANodes: TTreeNodes; AKids: TObjectList<TShellNode>);
begin
  var LAccepted := TDictionary<TShellNode, Boolean>.Create;
  try
    for var LSn in AKids do
    begin
      LAccepted.AddOrSetValue(LSn, Accept(LSn));
    end;

    for var I := ANodes.Count - 1 downto 0 do
    begin
      var LNode := ANodes[I];
      var LOk := False;
      var LKeep := (LNode.Data is TShellNode) and
        LAccepted.TryGetValue(TShellNode(LNode.Data), LOk) and LOk;

      if not LKeep then
      begin
        PurgeRawCache(LNode);
        ANodes.Delete(I);
      end;
    end;

    var LExisting := TDictionary<TShellNode, Boolean>.Create;
    try
      for var LNode in ANodes do
      begin
        if LNode.Data is TShellNode then
        begin
          LExisting.AddOrSetValue(TShellNode(LNode.Data), True);
        end;
      end;

      for var LSn in AKids do
      begin
        if LExisting.ContainsKey(LSn) or not LAccepted[LSn] then
        begin
          Continue;
        end;

        var LNode := ANodes.Add(LSn.DisplayName);
        LNode.Data := LSn;
        LNode.OwnsData := False;
      end;
    finally
      LExisting.Free;
    end;
  finally
    LAccepted.Free;
  end;
end;

function TFileTreeView.FindNodeForPath(const APath: string): TTreeNode;

  function Search(ANodes: TTreeNodes): TTreeNode;
  begin
    Result := nil;

    for var LNode in ANodes do
    begin
      if (LNode.Data is TShellNode) and
        SameText(ExcludeTrailingPathDelimiter(TShellNode(LNode.Data).PathName),
          ExcludeTrailingPathDelimiter(APath)) then
      begin
        Exit(LNode);
      end;

      Result := Search(LNode.Children);

      if Assigned(Result) then
      begin
        Exit;
      end;
    end;
  end;

begin
  Result := Search(RootNodes);
end;

function TFileTreeView.GetNodeHasChildren(ANode: TTreeNode): Boolean;
begin
  Result := (ANode.Data is TShellNode) and TShellNode(ANode.Data).IsFolder;
end;

function TFileTreeView.GetSelectedPath: string;
begin
  Result := '';
  var LNode := GetSelectedNode;

  if Assigned(LNode) and (LNode.Data is TShellNode) then
  begin
    Result := TShellNode(LNode.Data).PathName;
  end;
end;

function TFileTreeView.IsFileNode(ANode: TTreeNode): Boolean;
begin
  Result := Assigned(ANode) and (ANode.Data is TShellNode) and not TShellNode(ANode.Data).IsFolder;
end;

{ APath 가 실재하는 폴더 경로인가 — 바탕화면 루트('')·「내 PC」류의 가상 통(파싱 이름이
  '::' 로 시작)은 아니다. 이 컨트롤의 뿌리는 앱의 작업 폴더 하나로 한정한다
  (TShellTreeView 와 다른 점 — 그 트리는 바탕화면 루트까지 다룬다). }
function IsRealFolderPath(const APath: string): Boolean;
begin
  Result := (APath <> '') and not APath.StartsWith('::');
end;

procedure TFileTreeView.LoadRoot(const AFolder: string; AResetView: Boolean);
var
  { 완료 콜백이 캡처한다 — 인라인 변수는 캡처할 수 없다. }
  LGen: Integer;
begin
  // 보던 자리를 지킬 때는 고른 경로를 적어 두고, 다 읽은 뒤(비동기면 적재가 끝난 뒤 — SelectPath 가 기억한다) 다시 고른다.
  var LKeep := '';
  if not AResetView then
  begin
    LKeep := GetSelectedPath;
  end;

  SelectedIndex := -1;
  if AResetView then
  begin
    ScrollTop := 0;
  end;

  PurgeChildrenCache(RootNodes);
  RootNodes.Clear;
  FreeAndNil(FRootRaw);

  { 주의: 한 곳에서만 증가시킨다 — SetRootFolder 와 RefreshFolder(루트 branch)가 각자 증가시키면
    한쪽이 비동기로 읽는 도중 다른 쪽이 새로 읽어도 먼저 걸린 콜백이 그 사실을 모른 채
    FRootRaw 를 덮어써 새고 화면도 되돌아간다. }
  Inc(FLoadGen);

  if not IsRealFolderPath(AFolder) then
  begin
    { 바탕화면 루트·가상 통 — 나열하지 않고 트리를 비운 채로 끝낸다. }
    FLoading := False;
    BuildFlatList;
    Invalidate;
    DoLoaded;

    Exit;
  end;

  LGen := FLoadGen;

  if not FAsyncLoad then
  begin
    FLoading := False;
    FRootRaw := EnumShellChildren(AFolder, True);
    FillNodes(RootNodes, FRootRaw);
    BuildFlatList;
    if not AResetView then
    begin
      RestoreSelection(LKeep);
    end;

    Invalidate;
    DoLoaded;

    Exit;
  end;

  { 뿌리를 비운 채로 한 번 그린다 — 옛 폴더의 나무가 남아 있으면 지금 뿌리로 읽힌다. }
  BuildFlatList;
  Invalidate;

  FLoading := True;
  EnumShellChildrenAsync(AFolder, True, FAlive,
    procedure(AItems: TObjectList<TShellNode>)
    begin
      { 주의: 그 사이 더 새 요청이 있었다 — 늦게 온 옛 결과로 덮으면 화면이 뒤로 간다.
        주의: 이 검사 덕분에 RefreshFolder 가 도중에 뿌리를 다시 읽어도(LoadRoot 를 다시 불러
        FLoadGen 을 다시 증가시키므로) 이 콜백은 여기서 그냥 물러난다 — FRootRaw 를
        해제 없이 덮어쓰는 일이 없다. }
      if LGen <> FLoadGen then
      begin
        Exit;
      end;

      FLoading := False;

      { 주의: AItems 는 콜백이 끝나면 EnumShellChildrenAsync 가 해제한다 — 오래 들고 있을
        캐시는 소유권을 옮겨 받아야 한다. }
      FRootRaw := TObjectList<TShellNode>.Create(True);
      AItems.OwnsObjects := False;
      FRootRaw.AddRange(AItems);

      FillNodes(RootNodes, FRootRaw);
      BuildFlatList;
      Invalidate;
      DoLoaded;

      { 주의: 적재를 기다리다 미뤄 둔 「이 폴더를 골라 둬라」를 이제 처리한다. }
      if FPendingSelect <> '' then
      begin
        var LWanted := FPendingSelect;
        FPendingSelect := '';
        SelectPath(LWanted);
      end;
    end);

  if (not AResetView) and (LKeep <> '') then
  begin
    SelectPath(LKeep);
  end;
end;

function TFileTreeView.MatchesMask(const AName: string): Boolean;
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

    { '*.*' 는 '모두'를 뜻한다 — MatchesPattern 규칙으로는 점 없는 이름이 빠진다. }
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

function TFileTreeView.NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap;
begin
  Result := nil;

  if Assigned(D2D) and (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    FLastDeviceGen := D2D.DeviceGeneration;
    FIconCache.Invalidate;
  end;

  { 셸 아이콘을 DPI 크기로 굽는다. }
  if (ANode.Data is TShellNode) and Assigned(D2D) then
  begin
    Result := FIconCache.IconBitmap(
      TShellNode(ANode.Data).SysIconIndex,
      MulDiv(16, CurrentPPI, 96),
      D2D);
  end;
end;

function TFileTreeView.NodePath(ANode: TTreeNode): string;
begin
  Result := '';

  if Assigned(ANode) and (ANode.Data is TShellNode) then
  begin
    Result := TShellNode(ANode.Data).PathName;
  end;
end;

procedure TFileTreeView.PurgeChildrenCache(AChildren: TTreeNodes);
begin
  for var LChild in AChildren do
  begin
    PurgeRawCache(LChild);
  end;
end;

{ ANode 이하(자신 포함)의 캐시를 지운다 — 그 노드가 트리에서 사라지기 직전에 부른다.
  안 부르면 이미 해제된 노드를 키로 캐시가 계속 들고 있게 된다. }
procedure TFileTreeView.PurgeRawCache(ANode: TTreeNode);
begin
  for var LChild in ANode.Children do
  begin
    PurgeRawCache(LChild);
  end;

  FRawChildren.Remove(ANode);
end;

{ 다시 읽지 않고, 이미 읽어 둔 노드에 거르기만 다시 적용한다.

  주의: 지운 노드는 돌아오지 않는다 — 그래서 거른 노드를 버리지 않고 숨긴다. 이름 칸에
  한 글자 칠 때마다 디스크를 다시 읽을 수는 없다.
  주의: TCustomTreeView 의 FilterText/FilteredNodes 는 검색어가 있을 때만 켜지고(빈 문자열이면
  거르기 자체가 꺼진다) 판정도 MatchesFilter(문자열 부분일치) 하나뿐이라, 파일 마스크·
  OnFilterItem 같은 상시 구조적 거르기에는 맞지 않는다 — 그래서 그 길 대신, 폴더마다 읽어
  둔 전체 목록(FRawChildren/FRootRaw)을 이 컨트롤이 직접 들고 있다가 그 캐시에서 자식을
  다시 골라내는 쪽을 택했다.
  주의: 위에서 아래로(부모 먼저) 훑는다 — FillNodes 가 거르기에서 떨어진 자식의 캐시를 그
  자리에서 지우므로(PurgeRawCache), 부모를 먼저 정리해야 이미 사라진 자손을 다시 만지지
  않는다. }
procedure TFileTreeView.ReapplyFilter;

  procedure Walk(ANodes: TTreeNodes);
  begin
    for var LNode in ANodes do
    begin
      var LRaw: TObjectList<TShellNode>;

      if FRawChildren.TryGetValue(LNode, LRaw) then
      begin
        FillNodes(LNode.Children, LRaw);
      end;

      Walk(LNode.Children);
    end;
  end;

begin
  { 주의: 선택은 평면 목록의 <b>번호</b>다 — 노드를 지우거나 끼우면 같은 번호가 다른 항목을 가리켜, 새로 고침·거르기 뒤 엉뚱한
    파일이 선택된 채 OnChange 도 나지 않았다. 고친 뒤 같은 경로로 다시 고르고, 없어졌으면 그 변경을 알린다. }
  var LKeep := GetSelectedPath;
  SelectedIndex := -1;

  if Assigned(FRootRaw) then
  begin
    FillNodes(RootNodes, FRootRaw);
  end;

  Walk(RootNodes);

  BuildFlatList;
  RestoreSelection(LKeep);
  Invalidate;
end;

procedure TFileTreeView.RefreshFolder(const APath: string);
begin
  if SameText(ExcludeTrailingPathDelimiter(APath), ExcludeTrailingPathDelimiter(FRootFolder)) then
  begin
    { 뿌리 자신 — SetRootFolder 와 같은 비동기 경로를 탄다(AsyncLoad 존중). 뿌리 전체를 통째로
      다시 읽는 비용은 트리를 비웠다 채우는 것과 같아서, 처음 적재와 다르게 취급할 이유가
      없다. 보던 자리를 지켜야 하므로 선택·스크롤은 건드리지 않는다(AResetView=False). }
    LoadRoot(FRootFolder, False);

    Exit;
  end;

  { 하위 폴더는 늘 동기다 — 폴더 하나를 읽는 비용은 그 폴더를 펼치는 비용과 같고, 펼치기
    (DoNodeExpand)는 이 컨트롤도 TShellTreeView 도 항상 동기다. 비동기가 필요한 것은
    「뿌리 전체」처럼 트리가 통째로 비는 경우뿐이다. }
  var LNode := FindNodeForPath(APath);

  if not Assigned(LNode) then
  begin
    Exit;
  end;

  // 선택을 지킨다(ReapplyFilter 참조).
  var LKeep := GetSelectedPath;
  SelectedIndex := -1;

  PurgeChildrenCache(LNode.Children);
  LNode.Children.Clear;
  FRawChildren.Remove(LNode);

  var LKids := EnumShellChildren(APath, True);
  FRawChildren.Add(LNode, LKids);
  FillNodes(LNode.Children, LKids);
  BuildFlatList;
  RestoreSelection(LKeep);
  Invalidate;
end;

procedure TFileTreeView.RestoreSelection(const APath: string);
begin
  if APath <> '' then
  begin
    SelectPath(APath);
  end;

  ReportPathChange;
end;

procedure TFileTreeView.ReportPathChange;
begin
  var LPath := GetSelectedPath;

  if LPath = FLastReportedPath then
  begin
    Exit;
  end;

  FLastReportedPath := LPath;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

{ APath 가 AFolder 아래(또는 그 자신)인가 — 글자만 견주면 C:\Work 가 C:\Works 에 걸린다.
  경계(구분자)까지 함께 본다. TShellTreeView 의 같은 이름 함수와 같은 규칙이다. }
function PathIsWithin(const APath, AFolder: string): Boolean;
begin
  var LFolder := ExcludeTrailingPathDelimiter(AFolder);

  if SameText(APath, LFolder) then
  begin
    Exit(True);
  end;

  Result := APath.ToLower.StartsWith(IncludeTrailingPathDelimiter(LFolder).ToLower);
end;

function TFileTreeView.SelectPath(const APath: string): Boolean;
begin
  Result := False;

  if (APath = '') or (FRootFolder = '') then
  begin
    Exit;
  end;

  { 주의: 뿌리를 아직 읽고 있으면 기억해 두고 물러난다 — 지금 걸어도 노드가 없어 빈손으로
    돌아간다. 적재가 끝나는 자리에서 다시 부른다. }
  if FLoading then
  begin
    FPendingSelect := APath;

    Exit;
  end;

  var LTarget := ExcludeTrailingPathDelimiter(APath);

  if not PathIsWithin(LTarget, FRootFolder) then
  begin
    Exit;
  end;

  var LLevel := RootNodes;
  var LFound: TTreeNode := nil;

  for var LDepth := 0 to 63 do
  begin
    var LNext: TTreeNode := nil;

    for var I := 0 to LLevel.Count - 1 do
    begin
      var LNode := LLevel[I];

      if (LNode.Data is TShellNode) and PathIsWithin(LTarget, TShellNode(LNode.Data).PathName) then
      begin
        LNext := LNode;

        Break;
      end;
    end;

    if not Assigned(LNext) then
    begin
      Break;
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

  { 주의: 목록을 먼저 다시 세운다 — 방금 코드로 펼친 것이 표시 목록에 들어간 뒤라야 고를 수 있다. }
  BuildFlatList;
  SelectNode(LFound);

  Result := SameText(ExcludeTrailingPathDelimiter(TShellNode(LFound.Data).PathName), LTarget);
end;

procedure TFileTreeView.SetFileMask(const AValue: string);
begin
  if FFileMask = AValue then
  begin
    Exit;
  end;

  FFileMask := AValue;
  ReapplyFilter;
end;

procedure TFileTreeView.SetRootFolder(const AValue: string);
begin
  FRootFolder := AValue;
  { 다른 폴더로 옮겨 가는 것이므로 선택·스크롤을 처음으로 되돌린다(AResetView=True) —
    RefreshFolder(=같은 폴더를 「새로 고침」)와 다른 점이다. }
  LoadRoot(AValue, True);
end;
{$ENDREGION}

end.
