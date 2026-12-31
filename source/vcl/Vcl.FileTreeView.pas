/// <summary>
///   TFileTreeView - extension of TCustomTreeView. Shell D2D tree that shows folders and files together.
/// </summary>
/// <remarks>
///   Warning: why it is separate instead of fixing <see cref="TShellTreeView"/>: that tree is used as a folder
///   picker by several apps and dialogs. Adding file display, filtering and partial refresh there would make apps
///   that do not use them go through new code paths and blur the meaning of "a tree that shows only folders".
///   <para>Warning: the base (shell enumeration, icon cache) is already split out into
///   <see cref="Vcl.Shell.ShellCtrls"/> and is used as is.</para>
///   <para>Warning: special containers such as the desktop root ('') or "My PC" are not handled - the root of this
///   tree is an existing folder (the app's working folder). Picking such places is the folder picker's job.</para>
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
  ///   Raised when <see cref="TFileTreeView.OnFilterItem"/> asks whether to show an item.
  /// </summary>
  /// <param name="ASender">The tree raising the event.</param>
  /// <param name="APath">File system path of the target.</param>
  /// <param name="AIsFolder">True for a folder.</param>
  /// <param name="AVisible">
  ///   On entry the value already reflects the <see cref="TFileTreeView.FileMask"/> check.
  ///   Lower it to <c>False</c> to hide - an already hidden item cannot be made visible again.
  /// </param>
  TFileFilterEvent = procedure(ASender: TObject; const APath: string; AIsFolder: Boolean;
    var AVisible: Boolean) of object;

  /// <summary>
  ///   D2D shell tree that shows folders and files together. Extends <see cref="TCustomTreeView"/> to read the file
  ///   system with <see cref="Vcl.Shell.ShellCtrls"/> and filters with <see cref="FileMask"/> and
  ///   <see cref="OnFilterItem"/>.
  /// </summary>
  /// <remarks>
  ///   Warning: filtering (<see cref="ReapplyFilter"/>) does not use <see cref="TCustomTreeView.FilterText"/> - that
  ///   is on only when there is a search term and judges by substring only, which does not suit permanent structural
  ///   filtering such as file masks and <see cref="OnFilterItem"/>. Instead this control itself keeps the full
  ///   (unfiltered) list read for each folder and picks the children again from that cache whenever the filter
  ///   condition changes - the disk is not read again.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TFileTreeView = class(TCustomTreeView)
  private
    { Life token captured by asynchronous callbacks - lowered in the destructor, so late results touch nothing.
      Warning: it is plain private - strict private is only for class var and class constructors and destructors
      (global rule), and TShellTreeView also keeps the same field as plain private. }
    FAlive: IAliveToken;
    FAsyncLoad: Boolean;
    FFileMask: string;
    FIconCache: TShellIconCache;
    FLastDeviceGen: Cardinal;
    { The last path notified through DoNodeSelect - the same path is not notified again (prevents re-click and
      duplicate hooks). }
    FLastReportedPath: string;
    FLoadGen: Integer;
    FLoading: Boolean;
    { SelectPath request that came in during loading - retried after the root is filled. }
    FPendingSelect: string;
    { Full (unfiltered) child list read per folder. The key is the node representing that folder - thanks to this cache
      ReapplyFilter can filter again without the disk. }
    FRawChildren: TObjectDictionary<TTreeNode, TObjectList<TShellNode>>;
    FRootFolder: string;
    { The full child list of the root itself - the root has no node to hold it, so it is kept separately. }
    FRootRaw: TObjectList<TShellNode>;

    FOnChange: TNotifyEvent;
    FOnFilterItem: TFileFilterEvent;
    FOnLoaded: TNotifyEvent;

    function  Accept(ASn: TShellNode): Boolean;
    procedure FillNodes(ANodes: TTreeNodes; AKids: TObjectList<TShellNode>);
    function  FindNodeForPath(const APath: string): TTreeNode;
    function  GetSelectedPath: string;
    /// <summary>
    ///   Reads the root and fills the tree - shared by <see cref="SetRootFolder"/> and <see cref="RefreshFolder"/>
    ///   (when pointing at the root itself).
    /// </summary>
    /// <param name="AFolder">Root path to read.</param>
    /// <param name="AResetView">
    ///   If True the selection and scroll are reset (<see cref="SetRootFolder"/> - because it moves to another
    ///   folder). If False the current scroll and selection are left alone
    ///   (<see cref="RefreshFolder"/> - "refresh" must keep where you were).
    /// </param>
    /// <remarks>
    ///   Warning: if the two call sites each touched <c>FLoadGen</c> separately, then while one is reading
    ///   asynchronously the other could start a new read and the earlier callback would not know - the late result
    ///   would overwrite the just installed <c>FRootRaw</c> without freeing it (leak), and the screen would revert.
    ///   This one method owns <c>FLoadGen</c> and increments it every time, so there is no such path at all.
    /// </remarks>
    procedure LoadRoot(const AFolder: string; AResetView: Boolean);
    function  MatchesMask(const AName: string): Boolean;
    procedure PurgeChildrenCache(AChildren: TTreeNodes);
    procedure PurgeRawCache(ANode: TTreeNode);
    /// <summary>Raises <see cref="OnChange"/> only when the selected path differs from the last notified value.</summary>
    procedure ReportPathChange;
    procedure SetFileMask(const AValue: string);
    procedure SetRootFolder(const AValue: string);
  protected
    function  GetNodeHasChildren(ANode: TTreeNode): Boolean; override;
    function  NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap; override;
    procedure DoNodeExpand(ANode: TTreeNode); override;
    /// <summary>
    ///   Occurs when the selection changes by user action - includes mouse click, right click and arrow keys
    ///   (contract of the ancestor <see cref="TCustomTreeView.DoNodeSelect"/>: only when the selection index actually
    ///   changes, and it is not called for programmatic <see cref="TCustomTreeView.SelectNode"/>). Raises
    ///   <see cref="OnChange"/> with <see cref="ReportPathChange"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: <see cref="DoNodeClick"/> is not used - it is called only on left click and every time even if the
    ///   selection is unchanged, so <see cref="OnChange"/> fired for nothing when pressing an already selected node
    ///   again. It also missed arrow key movement. <c>DoNodeSelect</c> catches both correctly in one place.
    /// </remarks>
    procedure DoNodeSelect(ANode: TTreeNode); override;
    /// <summary>Raises <see cref="OnLoaded"/> when loading the root finishes.</summary>
    procedure DoLoaded; virtual;
    procedure RestoreSelection(const APath: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Whether the node represents a file rather than a folder.</summary>
    /// <param name="ANode">Node to ask about.</param>
    /// <returns>True if it is a shell node and a file.</returns>
    function  IsFileNode(ANode: TTreeNode): Boolean;
    /// <summary>File system path of the node.</summary>
    /// <param name="ANode">Node to ask about.</param>
    /// <returns>The node's path. Empty string if not a shell node.</returns>
    function  NodePath(ANode: TTreeNode): string;
    /// <summary>Expands the ancestors so the path is visible and selects it. Works for files too.</summary>
    /// <param name="APath">Path of a file or folder under <see cref="RootFolder"/>.</param>
    /// <returns>
    ///   True if the whole path matched exactly and was selected. Always False outside <see cref="RootFolder"/>.
    /// </returns>
    /// <remarks>
    ///   Warning: while loading, it remembers the request and backs off - trying now would come back empty handed
    ///   because there are no nodes (it retries by itself when loading finishes).
    ///   <para>Warning: the selection may have moved even if it returns False - if there is no way further down while
    ///   searching (a nonexistent subpath and so on), it selects the nearest ancestor found so far and returns False.
    ///   If you need the exact result, read <see cref="SelectedPath"/> again even on failure.</para>
    /// </remarks>
    function  SelectPath(const APath: string): Boolean;
    /// <summary>
    ///   Does not read the disk again; only reapplies <see cref="FileMask"/> and <see cref="OnFilterItem"/> filtering
    ///   to each folder already read.
    /// </summary>
    /// <remarks>
    ///   Warning: call it when the criteria of <see cref="FileMask"/> or <see cref="OnFilterItem"/> change (of the
    ///   two setters, <see cref="FileMask"/>'s calls this itself). The expanded state is kept.
    /// </remarks>
    procedure ReapplyFilter;
    /// <summary>Reads just one folder again - expansion and selection are kept.</summary>
    /// <param name="APath"><see cref="RootFolder"/> itself or a subfolder that has been expanded before.</param>
    /// <remarks>
    ///   Call it after creating a new file or folder. Warning: expanded subfolders are not restored (v1) - only the
    ///   direct children of that folder are read again.
    ///   <para>Warning: if <paramref name="APath"/> is <see cref="RootFolder"/> itself, it is read on a worker thread
    ///   according to <see cref="AsyncLoad"/> (the same path as <see cref="SetRootFolder"/>). Subfolders are always
    ///   read synchronously - the cost of reading one folder is that of expanding it, and expanding is always
    ///   synchronous in both this control and <see cref="TShellTreeView"/>. Asynchrony is needed only when the tree
    ///   is entirely empty, as with "the whole root".</para>
    /// </remarks>
    procedure RefreshFolder(const APath: string);

    /// <summary>Whether the root is being read on a worker thread.</summary>
    property Loading: Boolean read FLoading;
    /// <summary>File system path of the currently selected node (read only). Empty string if no selection.</summary>
    property SelectedPath: string read GetSelectedPath;
  published
    /// <summary>Whether to read the root on a worker thread (default True).</summary>
    property AsyncLoad: Boolean read FAsyncLoad write FAsyncLoad default True;
    /// <summary>
    ///   <c>;</c> separated patterns that filter the files to show (for example <c>'*.md;*.txt'</c>). An empty string
    ///   shows everything.
    /// </summary>
    /// <remarks>Warning: folders do not go through this mask - if they were filtered there would be no way down
    /// below them.</remarks>
    property FileMask: string read FFileMask write SetFileMask;
    /// <summary>SVG image list whose icons are drawn by node ImageIndex.</summary>
    property Images;
    /// <summary>A tab stop by default, since nodes are moved with the keyboard.</summary>
    property TabStop default True;
    /// <summary>Root folder path to show in the tree.</summary>
    /// <remarks>
    ///   Warning: only existing folders are accepted - unlike <see cref="TShellTreeView"/>, the desktop root (empty
    ///   string) and virtual containers like "My PC" (<c>'::{GUID}'</c>) are not opened. Given such a value it does
    ///   not enumerate and leaves the tree empty - by design the root of this control is limited to one app working
    ///   folder.
    /// </remarks>
    property RootFolder: string read FRootFolder write SetRootFolder;
    { Warning: promotes here what the ancestor (TCustomTreeView) declared protected - in a file tree a right button menu
      is usually present (open, new, copy path), so users are not left to dig into the ancestor. }
    property OnNodeContextMenu;
    /// <summary>Raised when the selected node changes.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>
    ///   Asks the app whether to show an item. Called only after it passes the <see cref="FileMask"/> check.
    /// </summary>
    property OnFilterItem: TFileFilterEvent read FOnFilterItem write FOnFilterItem;
    /// <summary>Raised when loading the root finishes (both synchronous and asynchronous).</summary>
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
