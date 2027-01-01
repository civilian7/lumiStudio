/// <summary>
///   lumi-api screen — the collection tree and history on the left, tabs for request, folder, collection,
///   environment and run results on the right.
///   IdeApiClientWindow is its window.
/// </summary>
/// <remarks>
///   <para>What is picked in the tree opens in a temporary tab — until you edit, send or double-click it, the next
///   pick uses that place.</para>
///   <para>Sending is done on a worker thread (including getting a token) — the screen does not freeze, and the
///   same button or Esc cancels.</para>
///   <para>Warning: it does not open dialogs (save confirmation and file picking are done by the host) — so that
///   the same panel is used inside the IDE too, and automated tests are not blocked by dialogs.</para>
/// </remarks>
unit IdeApiClientView;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Base.Forms,
  Vcl.Panel,
  Vcl.Bar,
  Vcl.ComboBox,
  Vcl.Buttons,
  Vcl.Labels,
  Vcl.TreeView,
  Vcl.Splitter,
  Vcl.PageControl,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner,
  Net.ApiClient.History,
  IdeApiClientPages;

type
  /// <summary>Status notification (the host shows it in the status bar etc.).</summary>
  TApiStatusEvent = reference to procedure(const AText: string);

  /// <summary>Request to see the log by trace id (the host opens the log viewer).</summary>
  TApiTraceEvent = reference to procedure(const ATraceId: string);

  /// <summary>Asks yes or no. If the host did not set it, it counts as yes.</summary>
  TApiConfirmEvent = reference to function(const AText: string): Boolean;

  /// <summary>Picks one file. False means it was cancelled.</summary>
  TApiChooseFileEvent = reference to function(ASave: Boolean; const ATitle: string; var AFileName: string): Boolean;

  /// <summary>REST API test client panel.</summary>
  TApiClientView = class(TApiWorkspace)
  strict private
    FFileName: string;
    { the folder the environments were read from, or written to }
    FEnvFolder: string;
    FModified: Boolean;
    FBuilding: Boolean;
    FIsClosing: Boolean;
    FCollapsed: TList<TApiItem>;
    FOnStatus: TApiStatusEvent;
    FOnShowTrace: TApiTraceEvent;
    FOnConfirm: TApiConfirmEvent;
    FOnChooseFile: TApiChooseFileEvent;
    FOnModifiedChange: TNotifyEvent;

    FTop: TPanel;
    FNoVerify: TLabel;
    FEnvCombo: TComboBox;
    FLeftTabs: TPageControl;
    FTree: TTreeView;
    FTreeMenu: TPopupMenu;
    FHistoryTree: TTreeView;
    FPages: TPageControl;
    { the tab the next selection takes over; nil when every tab was put to use }
    FPreview: TPageTabSheet;

    procedure BuildTop;
    procedure BuildLeft;
    procedure BuildPages;
    procedure RebuildTree;
    procedure RebuildHistory;
    procedure RebuildEnvironments(const ACurrent: string);
    function CurrentEnvironment: string;
    procedure TreeSelected(ANode: TTreeNode);
    procedure TreeKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure TreeDblClick(ANode: TTreeNode);
    procedure TreeEdited(ANode: TTreeNode);
    procedure TreeMoved(ANode: TTreeNode);
    procedure TreeCanDrop(ADragNode, ANewParent: TTreeNode; AIndex: Integer; var AAllow: Boolean);
    procedure TreeContextMenu(ANode: TTreeNode; AX, AY: Integer);
    procedure FillMoveMenu(AMenu: TMenuItem; const AItem: TApiItem);
    procedure HistoryDblClick(ANode: TTreeNode);
    procedure EnvironmentChanged(ASender: TObject);
    procedure LeftTabChanged(ASender: TObject; ATabIndex: Integer);
    procedure PageChanged(ASender: TObject; ATabIndex: Integer);
    procedure PageClosing(ASender: TObject; ATabIndex: Integer; var AAllow: Boolean);
    function PageOf(ASheet: TPageTabSheet): TApiPage;
    function FindPage(AClass: TApiPageClass; const AItem: TApiItem): TApiPage;
    function OpenPage(AClass: TApiPageClass; const AItem: TApiItem; AKeep: Boolean): TApiPage;
    procedure KeepPage(const APage: TApiPage);
    procedure ShowTitles;
    procedure CommitPages;
    procedure ClosePages(const AItem: TApiItem = nil);
    procedure ItemsChanged(const ASelected: TApiItem);
    procedure Replace(const ACollection: TApiCollection; const AFileName: string);
    procedure SetModified(AValue: Boolean);
    function SelectedItem: TApiItem;
    function SelectedFolder: TApiItem;
    function FindNode(const ANodes: TTreeNodes; const AItem: TApiItem): TTreeNode;
    function GetLastResponse: TApiResponse;
    function GetPageCount: Integer;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // TApiWorkspace
    function NewContext: TApiContext; override;
    procedure Status(const AText: string); override;
    procedure Changed(ASender: TObject); override;
    procedure Answered; override;
    procedure EnvironmentsChanged(const ACurrent: string); override;
    procedure RunFolder(const AItem: TApiItem); override;
    procedure PasteCurl(const ACommand: string); override;
    function Confirm(const AText: string): Boolean; override;
    function ChooseFile(ASave: Boolean; const ATitle: string; var AFileName: string): Boolean; override;
    procedure ShowTrace(const ATraceId: string); override;
    function CanShowTrace: Boolean; override;

    /// <summary>New empty collection (one request).</summary>
    procedure NewCollection;
    /// <summary>Opens a file — also reads the environment files of the same folder.</summary>
    procedure OpenFile(const AFileName: string);
    /// <summary>Opens a collection made elsewhere (no file). Takes over ownership.</summary>
    procedure TakeCollection(const ACollection: TApiCollection);
    /// <summary>Imports a Postman collection or environment, or an OpenAPI file. A collection replaces the current
    ///   one, an environment is added.
    ///   On failure, reports the reason as status and returns False.</summary>
    function ImportFile(const AFileName: string): Boolean;
    /// <summary>Saves. If <c>AFileName</c> is empty, into the current file.</summary>
    procedure SaveFile(const AFileName: string = '');
    /// <summary>Sends the request of the current tab (cancels if sending). On a folder or collection tab, runs
/// it.</summary>
    procedure SendOrCancel;
    /// <summary>New request in the selected folder (the top level if none).</summary>
    procedure AddRequest;
    /// <summary>New folder in the selected folder (the top level if none).</summary>
    procedure AddFolder;
    /// <summary>Deletes the selected item.</summary>
    procedure DeleteSelected;
    /// <summary>Makes a copy of the selected item right below it.</summary>
    procedure DuplicateSelected;
    /// <summary>Moves the selected item one position within the same folder.</summary>
    procedure MoveSelected(ADown: Boolean);
    /// <summary>Runs the selected folder (only that one if a request, the collection if none).</summary>
    procedure RunSelected;
    /// <summary>Selects an item in the tree and opens it in a tab.</summary>
    procedure SelectItem(const AItem: TApiItem; AKeep: Boolean = False);
    /// <summary>Opens the environment tab.</summary>
    procedure EditEnvironments;
    /// <summary>Imports a curl command as a request (into the selected folder). On failure, reports the reason as
/// status.</summary>
    procedure ImportCurl(const ACommand: string);
    /// <summary>The current request as a curl command (with variables resolved and including authentication headers).
/// Made on a worker thread and given to <c>ADone</c>.</summary>
    procedure ExportCurl(const ADone: TProc<string>);
    /// <summary>Current tab (nil if none).</summary>
    function ActivePage: TApiPage;
    /// <summary>Open file (an empty value for a new collection).</summary>
    property FileName: string read FFileName;
    /// <summary>Whether there are unsaved changes.</summary>
    property Modified: Boolean read FModified;
    /// <summary>Last response of the current tab (nil if none).</summary>
    property LastResponse: TApiResponse read GetLastResponse;
    /// <summary>The line above, with the environment at its right: the host's buttons go to its left.</summary>
    property TopPanel: TPanel read FTop;
    property Tree: TTreeView read FTree;
    property HistoryTree: TTreeView read FHistoryTree;
    property LeftTabs: TPageControl read FLeftTabs;
    property PageCount: Integer read GetPageCount;
    property Pages: TPageControl read FPages;
    property OnStatus: TApiStatusEvent read FOnStatus write FOnStatus;
    property OnShowTrace: TApiTraceEvent read FOnShowTrace write FOnShowTrace;
    property OnConfirm: TApiConfirmEvent read FOnConfirm write FOnConfirm;
    property OnChooseFile: TApiChooseFileEvent read FOnChooseFile write FOnChooseFile;
    property OnModifiedChange: TNotifyEvent read FOnModifiedChange write FOnModifiedChange;
  end;

implementation

uses
  Winapi.Windows,
  System.Lang,
  Vcl.Graphics,
  Vcl.Themes,
  Net.ApiClient.Curl,
  Net.ApiClient.Import,
  IdeApiClientStrings;

{$REGION 'TApiClientView'}
constructor TApiClientView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCollapsed := TList<TApiItem>.Create;
  BuildTop;
  BuildLeft;
  BuildPages;
  NewCollection;
end;

destructor TApiClientView.Destroy;
begin
  { the tabs first: each cancels what it sends, and its threads are waited for before the engine goes }
  FIsClosing := True;
  FPreview := nil;
  FreeAndNil(FPages);
  EndThreads;
  FCollapsed.Free;
  inherited;
end;

{$REGION '화면 만들기'}
procedure TApiClientView.BuildTop;
begin
  var LTop := TPanel.Create(Self);
  LTop.Parent := Self;
  LTop.Align := alTop;
  LTop.Height := ScaleValue(36);
  LTop.Padding.SetBounds(ScaleValue(8), ScaleValue(4), ScaleValue(8), ScaleValue(4));
  LTop.TabOrder := 0;
  FTop := LTop;

  var LEdit := TButton.Create(Self);
  LEdit.Parent := LTop;
  LEdit.Align := alRight;
  LEdit.Width := ScaleValue(100);
  LEdit.Caption := SRes(@SApiViewEditEnvironments);
  LEdit.TabOrder := 1;
  LEdit.OnClick := procedure(ASender: TObject)
    begin
      EditEnvironments;
    end;

  FEnvCombo := TComboBox.Create(Self);
  FEnvCombo.Parent := LTop;
  FEnvCombo.Align := alRight;
  FEnvCombo.AlignWithMargins := True;
  FEnvCombo.Margins.SetBounds(0, 0, ScaleValue(4), 0);
  FEnvCombo.Width := ScaleValue(180);
  FEnvCombo.Hint := SRes(@SApiViewEnv);
  FEnvCombo.ShowHint := True;
  FEnvCombo.TabOrder := 0;
  FEnvCombo.OnChange := EnvironmentChanged;

  FNoVerify := TLabel.Create(Self);
  FNoVerify.Parent := LTop;
  FNoVerify.Align := alClient;
  FNoVerify.Caption := SRes(@SApiViewNoVerify);
  FNoVerify.TextColor := ThemeColorOr('status.danger', clRed);
  FNoVerify.Visible := False;
end;

procedure TApiClientView.BuildLeft;
begin
  var LLeft := TPanel.Create(Self);
  LLeft.Parent := Self;
  LLeft.Align := alLeft;
  LLeft.Width := ScaleValue(220);
  LLeft.TabOrder := 1;

  FLeftTabs := ApiNewTabs(Self, LLeft);
  FLeftTabs.Align := alClient;
  var LCollections := FLeftTabs.AddTab(SRes(@SApiViewCollections));
  var LHistory := FLeftTabs.AddTab(SRes(@SApiViewHistory));

  var LBar := TToolBar.Create(Self);
  LBar.Parent := LCollections;
  LBar.Align := alTop;
  LBar.AddButton('add', procedure begin AddRequest; end).Hint := SRes(@SApiViewNewRequest);
  LBar.AddButton('folder-new', procedure begin AddFolder; end).Hint := SRes(@SApiViewNewFolder);
  LBar.AddButton('copy', procedure begin DuplicateSelected; end).Hint := SRes(@SApiViewDuplicate);
  LBar.AddButton('trash', procedure begin DeleteSelected; end).Hint := SRes(@SApiViewDelete);
  LBar.AddSeparator;
  LBar.AddButton('play', procedure begin RunSelected; end).Hint := SRes(@SApiViewRunAll);

  FTree := TTreeView.Create(Self);
  FTree.Parent := LCollections;
  FTree.Align := alClient;
  FTree.ToggleOnNodeClick := False;
  FTree.ShowHeader := True;
  FTree.ShowSearch := True;
  FTree.AllowNodeEdit := True;
  FTree.AllowDragReorder := True;
  FTree.OnNodeSelected := TreeSelected;
  FTree.OnKeyDown := TreeKeyDown;
  FTree.OnNodeDblClick := TreeDblClick;
  FTree.OnNodeEdited := TreeEdited;
  FTree.OnNodeMoved := TreeMoved;
  FTree.OnNodeCanDrop := TreeCanDrop;
  FTree.OnNodeContextMenu := TreeContextMenu;

  var LHistoryBar := TToolBar.Create(Self);
  LHistoryBar.Parent := LHistory;
  LHistoryBar.Align := alTop;
  LHistoryBar.AddButton('trash',
    procedure
    begin
      if Confirm(SRes(@SApiViewAskClearHistory)) then
      begin
        History.Clear;
        RebuildHistory;
      end;
    end).Hint := SRes(@SApiViewClearHistory);
  FHistoryTree := TTreeView.Create(Self);
  FHistoryTree.ToggleOnNodeClick := False;
  FHistoryTree.Parent := LHistory;
  FHistoryTree.Align := alClient;
  FHistoryTree.OnNodeDblClick := HistoryDblClick;

  { AddTab makes its tab the active one }
  FLeftTabs.TabIndex := 0;
  FLeftTabs.OnTabChange := LeftTabChanged;

  var LSplitter := TSplitter.Create(Self);
  LSplitter.Parent := Self;
  LSplitter.Align := alLeft;
  LSplitter.Left := LLeft.Left + LLeft.Width + 1;
end;

procedure TApiClientView.BuildPages;
begin
  FPages := ApiNewTabs(Self, Self);
  FPages.Align := alClient;
  FPages.TabOrder := 2;
  FPages.TabCloseStyle := tcsActiveOrHover;
  FPages.OnBeforeTabClose := PageClosing;
  FPages.OnTabChange := PageChanged;
end;
{$ENDREGION}

{$REGION '탭'}
function TApiClientView.PageOf(ASheet: TPageTabSheet): TApiPage;
begin
  Result := nil;
  if ASheet = nil then
  begin
    Exit;
  end;

  for var I := 0 to ASheet.ControlCount - 1 do
  begin
    if ASheet.Controls[I] is TApiPage then
    begin
      Exit(TApiPage(ASheet.Controls[I]));
    end;
  end;
end;

function TApiClientView.ActivePage: TApiPage;
begin
  Result := if FPages = nil then nil else PageOf(FPages.ActivePage);
end;

function TApiClientView.GetPageCount: Integer;
begin
  Result := FPages.PageCount;
end;

function TApiClientView.FindPage(AClass: TApiPageClass; const AItem: TApiItem): TApiPage;
begin
  for var I := 0 to FPages.PageCount - 1 do
  begin
    var LPage := PageOf(FPages.Pages[I]);
    if (LPage <> nil) and (LPage.ClassType = AClass) and (LPage.Item = AItem) then
    begin
      Exit(LPage);
    end;
  end;

  Result := nil;
end;

function TApiClientView.OpenPage(AClass: TApiPageClass; const AItem: TApiItem; AKeep: Boolean): TApiPage;
begin
  CommitPages;
  Result := FindPage(AClass, AItem);
  if Result <> nil then
  begin
    FPages.ActivePage := Result.Parent as TPageTabSheet;
    if AKeep then
    begin
      KeepPage(Result);
    end;

    Exit;
  end;

  var LPreview := PageOf(FPreview);
  if (LPreview is TApiRequestPage) and (LPreview.IsSending or (TApiRequestPage(LPreview).Outcome <> nil)) then
  begin
    { sent by its own button: it has an answer to keep }
    KeepPage(LPreview);
    LPreview := nil;
  end;

  if (LPreview <> nil) and (LPreview.ClassType = AClass) then
  begin
    LPreview.Item := AItem;
    FPages.ActivePage := FPreview;
    Result := LPreview;
  end
  else
  begin
    var LOld := FPreview;
    var LSheet := FPages.AddTab('');
    Result := AClass.CreateFor(LSheet, Self);
    Result.Parent := LSheet;
    Result.Item := AItem;
    if LOld <> nil then
    begin
      FPages.CloseTab(FPages.IndexOfTab(LOld));
      FPages.ActivePage := LSheet;
    end;

    FPreview := LSheet;
  end;

  if AKeep then
  begin
    KeepPage(Result);
  end;

  Result.ValuesChanged;
  ShowTitles;
end;

procedure TApiClientView.KeepPage(const APage: TApiPage);
begin
  if (FPreview <> nil) and (APage <> nil) and (APage.Parent = FPreview) then
  begin
    FPreview := nil;
  end;
end;

procedure TApiClientView.ShowTitles;
begin
  for var I := 0 to FPages.PageCount - 1 do
  begin
    var LPage := PageOf(FPages.Pages[I]);
    if LPage <> nil then
    begin
      FPages.Pages[I].Caption := LPage.Title;
      FPages.Pages[I].IconName := LPage.Icon;
      FPages.Pages[I].TabHint := if LPage.Item <> nil then LPage.Item.Path else '';
    end;
  end;
end;

procedure TApiClientView.CommitPages;
begin
  for var I := 0 to FPages.PageCount - 1 do
  begin
    var LPage := PageOf(FPages.Pages[I]);
    if LPage <> nil then
    begin
      LPage.Commit;
    end;
  end;
end;

procedure TApiClientView.ClosePages(const AItem: TApiItem);
begin
  for var I := FPages.PageCount - 1 downto 0 do
  begin
    var LPage := PageOf(FPages.Pages[I]);
    if (AItem = nil) or ((LPage <> nil) and (LPage.Item <> nil) and ((LPage.Item = AItem) or
      AItem.Holds(LPage.Item))) then
    begin
      FPages.CloseTab(I);
    end;
  end;
end;

procedure TApiClientView.PageClosing(ASender: TObject; ATabIndex: Integer; var AAllow: Boolean);
begin
  var LPage := PageOf(FPages.Pages[ATabIndex]);
  if LPage <> nil then
  begin
    LPage.Commit;
  end;

  if FPages.Pages[ATabIndex] = FPreview then
  begin
    FPreview := nil;
  end;
end;

procedure TApiClientView.PageChanged(ASender: TObject; ATabIndex: Integer);
begin
  if FIsClosing or FBuilding then
  begin
    Exit;
  end;

  CommitPages;
  var LPage := ActivePage;
  if LPage = nil then
  begin
    Exit;
  end;

  LPage.ValuesChanged;
  if LPage.Item <> nil then
  begin
    FBuilding := True;
    try
      FTree.SelectNode(FindNode(FTree.RootNodes, LPage.Item));
    finally
      FBuilding := False;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TApiWorkspace'}
function TApiClientView.NewContext: TApiContext;
begin
  { what another tab has just been given counts as well: the environment, the options }
  for var LClass in TArray<TApiPageClass>([TApiCollectionPage, TApiEnvironmentPage]) do
  begin
    var LPage := FindPage(LClass, if LClass = TApiCollectionPage then Collection.Root else nil);
    if LPage <> nil then
    begin
      LPage.Commit;
    end;
  end;

  Result := TApiContext.Create(Collection, Envs, CurrentEnvironment, Session,
    if FFileName = '' then '' else ExtractFilePath(FFileName));
end;

procedure TApiClientView.Status(const AText: string);
begin
  if Assigned(FOnStatus) then
  begin
    FOnStatus(AText);
  end;
end;

procedure TApiClientView.SetModified(AValue: Boolean);
begin
  if FModified = AValue then
  begin
    Exit;
  end;

  FModified := AValue;
  if Assigned(FOnModifiedChange) then
  begin
    FOnModifiedChange(Self);
  end;
end;

procedure TApiClientView.Changed(ASender: TObject);
begin
  FNoVerify.Visible := not Runner.VerifyCert;
  if ASender = nil then
  begin
    Exit;
  end;

  if ASender is TApiPage then
  begin
    KeepPage(TApiPage(ASender));
    var LItem := TApiPage(ASender).Item;
    var LNode := if LItem = nil then nil else FindNode(FTree.RootNodes, LItem);
    if (LNode <> nil) and not LItem.IsFolder and (LNode.Badge <> LItem.Method) then
    begin
      LNode.Badge := LItem.Method;
      FTree.Invalidate;
    end;
  end;

  SetModified(True);
end;

procedure TApiClientView.Answered;
begin
  if FLeftTabs.TabIndex = 1 then
  begin
    RebuildHistory;
  end;

  if ActivePage <> nil then
  begin
    ActivePage.ValuesChanged;
  end;
end;

procedure TApiClientView.EnvironmentsChanged(const ACurrent: string);
begin
  RebuildEnvironments(ACurrent);
end;

function TApiClientView.Confirm(const AText: string): Boolean;
begin
  Result := not Assigned(FOnConfirm) or FOnConfirm(AText);
end;

function TApiClientView.ChooseFile(ASave: Boolean; const ATitle: string; var AFileName: string): Boolean;
begin
  Result := Assigned(FOnChooseFile) and FOnChooseFile(ASave, ATitle, AFileName);
end;

procedure TApiClientView.ShowTrace(const ATraceId: string);
begin
  if Assigned(FOnShowTrace) then
  begin
    FOnShowTrace(ATraceId);
  end;
end;

function TApiClientView.CanShowTrace: Boolean;
begin
  Result := Assigned(FOnShowTrace);
end;

procedure TApiClientView.RunFolder(const AItem: TApiItem);
begin
  var LPage := OpenPage(TApiRunPage, AItem, True);
  if not LPage.IsSending then
  begin
    LPage.Send;
  end;
end;
{$ENDREGION}

{$REGION '환경'}
function TApiClientView.CurrentEnvironment: string;
begin
  { the first line is none }
  Result := if FEnvCombo.ItemIndex > 0 then FEnvCombo.Items[FEnvCombo.ItemIndex] else '';
end;

procedure TApiClientView.RebuildEnvironments(const ACurrent: string);
begin
  FEnvCombo.Items.Clear;
  FEnvCombo.Items.Add(SRes(@SApiViewNoEnv));
  for var LName in Envs.Names do
  begin
    FEnvCombo.Items.Add(LName);
  end;

  var LIndex := if ACurrent = '' then -1 else FEnvCombo.Items.IndexOf(ACurrent);
  if LIndex < 0 then
  begin
    // 처음 여는 컬렉션은 첫 환경(보통 dev)을 고른다 — 환경 없이 보내면 {{base}} 가 비어 실패한다.
    LIndex := if FEnvCombo.Items.Count > 1 then 1 else 0;
  end;

  FEnvCombo.ItemIndex := LIndex;
end;

procedure TApiClientView.EnvironmentChanged(ASender: TObject);
begin
  if ActivePage <> nil then
  begin
    ActivePage.ValuesChanged;
  end;
end;

procedure TApiClientView.EditEnvironments;
begin
  var LPage := OpenPage(TApiEnvironmentPage, nil, True) as TApiEnvironmentPage;
  if CurrentEnvironment <> '' then
  begin
    LPage.ShowEnvironment(CurrentEnvironment);
  end;
end;
{$ENDREGION}

{$REGION '트리'}
procedure TApiClientView.RebuildTree;

  procedure AddNodes(const AParentNodes: TTreeNodes; const AItem: TApiItem);
  begin
    for var LChild in AItem.Items do
    begin
      var LNode := AParentNodes.Add(LChild.Name);
      LNode.Data := LChild;
      if LChild.IsFolder then
      begin
        LNode.IconName := 'folder';
        AddNodes(LNode.Children, LChild);
        // 주의: 자식을 더한 뒤에 편다 — 빈 노드를 펴면 펼침이 남지 않는다.
        LNode.Expanded := not FCollapsed.Contains(LChild);
      end
      else
      begin
        LNode.IconName := '';
        LNode.Badge := LChild.Method;
      end;
    end;
  end;

  procedure KeepCollapsed(const ANodes: TTreeNodes);
  begin
    for var LNode in ANodes do
    begin
      if LNode.HasChildren and not LNode.Expanded then
      begin
        FCollapsed.Add(TApiItem(LNode.Data));
      end;

      KeepCollapsed(LNode.Children);
    end;
  end;

begin
  { a filter hides nodes, it does not close them }
  FCollapsed.Clear;
  KeepCollapsed(FTree.RootNodes);
  FBuilding := True;
  try
    FTree.Clear;
    var LRoot := FTree.RootNodes.Add(Collection.Name);
    LRoot.Data := Collection.Root;
    LRoot.IconName := 'globe';
    LRoot.Bold := True;
    AddNodes(LRoot.Children, Collection.Root);
    LRoot.Expanded := True;
  finally
    FBuilding := False;
  end;
end;

function TApiClientView.FindNode(const ANodes: TTreeNodes; const AItem: TApiItem): TTreeNode;
begin
  for var LNode in ANodes do
  begin
    if LNode.Data = AItem then
    begin
      Exit(LNode);
    end;

    var LFound := FindNode(LNode.Children, AItem);
    if LFound <> nil then
    begin
      Exit(LFound);
    end;
  end;

  Result := nil;
end;

function TApiClientView.SelectedItem: TApiItem;
begin
  var LNode := FTree.SelectedNode;
  Result := if LNode = nil then nil else TApiItem(LNode.Data);
end;

function TApiClientView.SelectedFolder: TApiItem;
begin
  Result := SelectedItem;
  if (Result <> nil) and not Result.IsFolder then
  begin
    Result := Result.Parent;
  end;

  if Result = nil then
  begin
    Result := Collection.Root;
  end;
end;

procedure TApiClientView.SelectItem(const AItem: TApiItem; AKeep: Boolean);
begin
  { an item in a closed folder has no line to select }
  var LFolder := AItem.Parent;
  while LFolder <> nil do
  begin
    var LNode := FindNode(FTree.RootNodes, LFolder);
    if (LNode <> nil) and not LNode.Expanded then
    begin
      LNode.Expanded := True;
    end;

    LFolder := LFolder.Parent;
  end;

  FBuilding := True;
  try
    FTree.SelectNode(FindNode(FTree.RootNodes, AItem));
  finally
    FBuilding := False;
  end;

  var LClass: TApiPageClass := TApiRequestPage;
  if AItem = Collection.Root then
  begin
    LClass := TApiCollectionPage;
  end
  else if AItem.IsFolder then
  begin
    LClass := TApiFolderPage;
  end;

  OpenPage(LClass, AItem, AKeep);
end;

procedure TApiClientView.TreeSelected(ANode: TTreeNode);
begin
  var LItem := SelectedItem;
  if not FBuilding and not FIsClosing and (LItem <> nil) then
  begin
    SelectItem(LItem);
  end;
end;

procedure TApiClientView.TreeDblClick(ANode: TTreeNode);
begin
  if (ANode <> nil) and (ANode.Data <> nil) then
  begin
    SelectItem(TApiItem(ANode.Data), True);
  end;
end;

procedure TApiClientView.TreeKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  var LItem := SelectedItem;
  if LItem = nil then
  begin
    Exit;
  end;

  if (AKey = VK_RETURN) and (AShift = []) then
  begin
    AKey := 0;
    SelectItem(LItem, True);
    ActivePage.FocusFirst;
  end
  else if (AKey = VK_RETURN) and (AShift = [ssCtrl]) then
  begin
    AKey := 0;
    SendOrCancel;
  end
  else if (AKey = VK_DELETE) and (AShift = []) then
  begin
    { not by the tree's own event: the nodes are made anew here, and the tree goes on with the old ones after it }
    AKey := 0;
    DeleteSelected;
  end
  else if (AKey = Ord('D')) and (AShift = [ssCtrl]) then
  begin
    AKey := 0;
    DuplicateSelected;
  end
  else if (AKey in [VK_UP, VK_DOWN]) and (AShift = [ssAlt]) then
  begin
    var LDown := AKey = VK_DOWN;
    AKey := 0;
    MoveSelected(LDown);
  end;
end;

procedure TApiClientView.TreeEdited(ANode: TTreeNode);
begin
  var LItem := TApiItem(ANode.Data);
  var LName := Trim(ANode.Text);
  if LName = '' then
  begin
    ANode.Text := if LItem = Collection.Root then Collection.Name else LItem.Name;
    Exit;
  end;

  ANode.Text := LName;
  if LItem = Collection.Root then
  begin
    Collection.Name := LName;
  end
  else
  begin
    LItem.Name := LName;
  end;

  ShowTitles;
  SetModified(True);
end;

procedure TApiClientView.TreeCanDrop(ADragNode, ANewParent: TTreeNode; AIndex: Integer; var AAllow: Boolean);
begin
  { the collection stays at the top, alone }
  AAllow := (ANewParent <> nil) and (TApiItem(ADragNode.Data) <> Collection.Root) and
    TApiItem(ANewParent.Data).IsFolder;
end;

procedure TApiClientView.TreeMoved(ANode: TTreeNode);
begin
  CommitPages;
  var LItem := TApiItem(ANode.Data);
  if LItem.MoveTo(TApiItem(ANode.Parent.Data), ANode.Index) then
  begin
    SetModified(True);
    ShowTitles;
    if ActivePage <> nil then
    begin
      { another folder can mean another authentication }
      ActivePage.ValuesChanged;
    end;
  end;
end;

procedure TApiClientView.FillMoveMenu(AMenu: TMenuItem; const AItem: TApiItem);

  procedure Add(const AFolder: TApiItem; const ACaption: string);
  begin
    if (AFolder <> AItem) and not AItem.Holds(AFolder) and (AFolder <> AItem.Parent) then
    begin
      AMenu.AddItem(ACaption, procedure(ASender: TObject)
        begin
          CommitPages;
          if AItem.MoveTo(AFolder, -1) then
          begin
            ItemsChanged(AItem);
          end;
        end, '', 'folder');
    end;

    for var LChild in AFolder.Items do
    begin
      if LChild.IsFolder then
      begin
        Add(LChild, LChild.Path);
      end;
    end;
  end;

begin
  Add(Collection.Root, Collection.Name);
end;

procedure TApiClientView.TreeContextMenu(ANode: TTreeNode; AX, AY: Integer);
begin
  if (ANode = nil) or (ANode.Data = nil) then
  begin
    Exit;
  end;

  var LItem := TApiItem(ANode.Data);
  var LIsRoot := LItem = Collection.Root;
  FTreeMenu.Free;
  FTreeMenu := TPopupMenu.Create(Self);
  FTreeMenu.AddItem(SRes(@SApiViewOpenItem), procedure(ASender: TObject) begin SelectItem(LItem, True); end, 'Enter');
  FTreeMenu.AddItem(SRes(@SApiViewRunAll), procedure(ASender: TObject) begin RunFolder(LItem); end, '', 'play');
  FTreeMenu.AddSeparator;
  FTreeMenu.AddItem(SRes(@SApiViewNewRequest), procedure(ASender: TObject) begin AddRequest; end, '', 'add');
  FTreeMenu.AddItem(SRes(@SApiViewNewFolder), procedure(ASender: TObject) begin AddFolder; end, '', 'folder-new');
  FTreeMenu.AddSeparator;
  FTreeMenu.AddItem(SRes(@SApiViewRename), procedure(ASender: TObject)
    begin
      FTree.BeginNodeEdit(FTree.SelectedNode);
    end, 'F2');
  if not LIsRoot then
  begin
    FTreeMenu.AddItem(SRes(@SApiViewDuplicate), procedure(ASender: TObject) begin DuplicateSelected; end, 'Ctrl+D',
      'copy');
    var LMove := FTreeMenu.AddSubmenu(SRes(@SApiViewMoveTo));
    FillMoveMenu(LMove, LItem);
    LMove.Enabled := LMove.Count > 0;
    FTreeMenu.AddSeparator;
    FTreeMenu.AddItem(SRes(@SApiViewDelete), procedure(ASender: TObject) begin DeleteSelected; end, 'Del', 'trash');
  end;

  FTreeMenu.Popup(AX, AY);
end;

procedure TApiClientView.ItemsChanged(const ASelected: TApiItem);
begin
  RebuildTree;
  if ASelected <> nil then
  begin
    SelectItem(ASelected);
  end;

  ShowTitles;
  SetModified(True);
end;

procedure TApiClientView.AddRequest;
begin
  CommitPages;
  var LItem := SelectedFolder.AddRequest(SRes(@SApiViewNewRequest), 'GET', '{{base}}/');
  ItemsChanged(LItem);
  { it was made to be filled in }
  SelectItem(LItem, True);
end;

procedure TApiClientView.AddFolder;
begin
  CommitPages;
  ItemsChanged(SelectedFolder.AddFolder(SRes(@SApiViewNewFolder)));
  if FTree.CanFocus then
  begin
    FTree.SetFocus;
    FTree.BeginNodeEdit(FTree.SelectedNode);
  end;
end;

procedure TApiClientView.DuplicateSelected;
begin
  var LItem := SelectedItem;
  if (LItem = nil) or (LItem = Collection.Root) then
  begin
    Exit;
  end;

  CommitPages;
  var LCopy := LItem.Duplicate;
  LCopy.Name := Format(SRes(@SApiViewCopyOf), [LItem.Name]);
  ItemsChanged(LCopy);
end;

procedure TApiClientView.DeleteSelected;
begin
  var LItem := SelectedItem;
  if (LItem = nil) or (LItem = Collection.Root) or
    not Confirm(Format(SRes(@SApiViewAskDelete), [LItem.Name])) then
  begin
    Exit;
  end;

  ClosePages(LItem);
  var LFolder := LItem.Parent;
  var LIndex := LFolder.Items.IndexOf(LItem);
  { the run of it has its own copies, but shows it by this item }
  LFolder.Items.Delete(LIndex);
  if LIndex >= LFolder.Items.Count then
  begin
    LIndex := LFolder.Items.Count - 1;
  end;

  ItemsChanged(if LIndex >= 0 then LFolder.Items[LIndex] else LFolder);
end;

procedure TApiClientView.MoveSelected(ADown: Boolean);
begin
  var LItem := SelectedItem;
  if (LItem = nil) or (LItem = Collection.Root) then
  begin
    Exit;
  end;

  var LIndex := LItem.Parent.Items.IndexOf(LItem) + (if ADown then 1 else -1);
  if (LIndex >= 0) and (LIndex < LItem.Parent.Items.Count) then
  begin
    CommitPages;
    LItem.MoveTo(LItem.Parent, LIndex);
    ItemsChanged(LItem);
  end;
end;

procedure TApiClientView.RunSelected;
begin
  var LItem := SelectedItem;
  RunFolder(if LItem = nil then Collection.Root else LItem);
end;
{$ENDREGION}

{$REGION '기록'}
procedure TApiClientView.LeftTabChanged(ASender: TObject; ATabIndex: Integer);
begin
  if FLeftTabs.TabIndex = 1 then
  begin
    RebuildHistory;
  end;
end;

procedure TApiClientView.RebuildHistory;
begin
  FHistoryTree.Clear;
  for var LEntry in History.Recent(200) do
  begin
    var LStatus := if LEntry.Error <> '' then '×' else IntToStr(LEntry.StatusCode);
    var LNode := FHistoryTree.RootNodes.Add(Format('%s %s %s', [LStatus, LEntry.Method, LEntry.Url]),
      FormatDateTime(if Trunc(LEntry.At) = Trunc(Now) then 'hh:nn:ss' else 'mm-dd hh:nn', LEntry.At));
    LNode.Hint := LEntry.RequestJson;
  end;
end;

procedure TApiClientView.HistoryDblClick(ANode: TTreeNode);
begin
  if (ANode = nil) or (ANode.Hint = '') then
  begin
    Exit;
  end;

  // 기록의 요청을 지금 폴더에 새 요청으로 되살린다.
  var LItem := ApiItemFromJson(ANode.Hint);
  var LNew: TApiItem := nil;
  try
    CommitPages;
    LNew := SelectedFolder.AddRequest(LItem.Name + ' (' + SRes(@SApiViewHistory) + ')', LItem.Method, LItem.Url);
    LNew.Query := LItem.Query;
    LNew.Headers := LItem.Headers;
    LNew.Body := LItem.Body;
    LNew.Checks := LItem.Checks;
    LNew.Captures := LItem.Captures;
  finally
    LItem.Free;
  end;

  ItemsChanged(LNew);
  SelectItem(LNew, True);
end;
{$ENDREGION}

{$REGION '열기와 저장'}
procedure TApiClientView.Replace(const ACollection: TApiCollection; const AFileName: string);
begin
  ClosePages;
  FBuilding := True;
  try
    FTree.Clear;
  finally
    FBuilding := False;
  end;

  FCollection.Free;
  FCollection := ACollection;
  FFileName := AFileName;
  FEnvFolder := '';
  Envs.Clear;
  Session.Clear;
  Runner.ClearCookies;
  { what was turned off for the last one is not for this one }
  Runner.VerifyCert := True;
  FNoVerify.Visible := False;
  if AFileName <> '' then
  begin
    FEnvFolder := ExtractFilePath(AFileName);
    Envs.LoadFromFolder(FEnvFolder);
    Envs.RestoreSecrets(Collection, AFileName);
  end;

  RebuildEnvironments('');
  RebuildTree;
  var LRequests := Collection.AllRequests;
  SelectItem(if Length(LRequests) > 0 then LRequests[0] else Collection.Root);
  SetModified(False);
end;

procedure TApiClientView.NewCollection;
begin
  var LCollection := TApiCollection.Create;
  LCollection.Name := SRes(@SApiViewNewCollection);
  LCollection.Variables := [TApiKeyValue.Create('base', 'http://127.0.0.1:8101')];
  LCollection.Root.AddRequest(SRes(@SApiViewNewRequest), 'GET', '{{base}}/health/ready');
  Replace(LCollection, '');
end;

procedure TApiClientView.TakeCollection(const ACollection: TApiCollection);
begin
  Replace(ACollection, '');
end;

procedure TApiClientView.OpenFile(const AFileName: string);
begin
  var LCollection := TApiCollection.LoadFromFile(AFileName);
  { what the shared file itself holds, before the kept secrets join it }
  var LWarnings := ApiCollectionSecretWarnings(LCollection);
  Replace(LCollection, AFileName);
  Status(Format(SRes(@SApiViewOpened), [ExtractFileName(AFileName), Length(Envs.Names)]));
  for var LWarning in Envs.SharedSecretWarnings + LWarnings do
  begin
    Status(Format(SRes(@SApiViewSecret), [LWarning]));
  end;
end;

function TApiClientView.ImportFile(const AFileName: string): Boolean;
begin
  Result := True;
  try
    var LImported := ApiImportFile(AFileName);
    if LImported.Collection <> nil then
    begin
      TakeCollection(LImported.Collection);
      Status(Format(SRes(@SApiViewImported), [Collection.Name, Length(Collection.AllRequests)]));
    end;

    if LImported.EnvironmentName <> '' then
    begin
      CommitPages;
      { one of that name may hold what was typed here }
      var LName := LImported.EnvironmentName;
      var LNumber := 2;
      while not Envs.Add(LName) do
      begin
        LName := Format('%s %d', [LImported.EnvironmentName, LNumber]);
        Inc(LNumber);
      end;

      Envs.SetVariables(LName, LImported.Environment);
      RebuildEnvironments(LName);
      EditEnvironments;
      ActivePage.Reload;
      Status(Format(SRes(@SApiViewEnvImported), [LName]));
    end;

    for var LWarning in LImported.Warnings do
    begin
      Status(Format(SRes(@SApiViewSecret), [LWarning]));
    end;

    SetModified(True);
  except
    { a file of another kind, or one that cannot be read }
    on E: Exception do
    begin
      Result := False;
      Status(Format(SRes(@SApiViewImportFailed), [E.Message]));
    end;
  end;
end;

procedure TApiClientView.SaveFile(const AFileName: string);
begin
  CommitPages;
  var LFileName := if AFileName <> '' then AFileName else FFileName;
  if LFileName = '' then
  begin
    Exit;
  end;

  if Collection.Name = SRes(@SApiViewNewCollection) then
  begin
    Collection.Name := ExtractFileName(LFileName).Replace(API_EXT, '');
  end;

  var LFolder := ExtractFilePath(LFileName);
  if not SameText(LFolder, FEnvFolder) then
  begin
    { the folder can have environments of its own, for the collections beside }
    Envs.MoveToFolder(LFolder);
    FEnvFolder := LFolder;
    RebuildEnvironments(CurrentEnvironment);
  end;

  { the secrets first: they are not in the collection's file }
  Envs.KeepSecrets(Collection, LFileName);
  Envs.SaveToFolder(LFolder);
  Collection.SaveToFile(LFileName);
  FFileName := LFileName;
  SetModified(False);

  var LRoot := FindNode(FTree.RootNodes, Collection.Root);
  if LRoot <> nil then
  begin
    LRoot.Text := Collection.Name;
    FTree.Invalidate;
  end;

  ShowTitles;
  Status(Format(SRes(@SApiViewSaved), [FFileName]));
  { as the file has it: a token typed here is not in it }
  var LShared := autofree TApiCollection.FromJson(Collection.ToJson);
  for var LWarning in ApiCollectionSecretWarnings(LShared) do
  begin
    Status(Format(SRes(@SApiViewSecret), [LWarning]));
  end;

  if ApiPrivateFileExposed(LFolder) then
  begin
    Status(Format(SRes(@SApiViewExposed), [API_ENV_PRIVATE_FILE]));
  end;
end;
{$ENDREGION}

{$REGION '보내기와 curl'}
procedure TApiClientView.SendOrCancel;
begin
  var LPage := ActivePage;
  if LPage = nil then
  begin
    Status(SRes(@SApiViewNoRequest));
    Exit;
  end;

  { an answer is kept with its tab }
  KeepPage(LPage);
  LPage.Send;
end;

procedure TApiClientView.PasteCurl(const ACommand: string);
begin
  ImportCurl(ACommand);
end;

procedure TApiClientView.ImportCurl(const ACommand: string);
begin
  try
    var LItem := ApiFromCurl(ACommand);
    var LNew: TApiItem := nil;
    try
      CommitPages;
      LNew := SelectedFolder.AddRequest(LItem.Name, LItem.Method, LItem.Url);
      LNew.Query := LItem.Query;
      LNew.Headers := LItem.Headers;
      LNew.Body := LItem.Body;
      LNew.Auth := LItem.Auth;
    finally
      LItem.Free;
    end;

    ItemsChanged(LNew);
    SelectItem(LNew, True);
    Status(Format(SRes(@SApiViewCurlImported), [LNew.Name]));
  except
    on E: EApiCurl do
    begin
      Status(Format(SRes(@SApiViewCurlFailed), [E.Message]));
    end;
  end;
end;

procedure TApiClientView.ExportCurl(const ADone: TProc<string>);
begin
  if ActivePage is TApiRequestPage then
  begin
    TApiRequestPage(ActivePage).ExportCurl(ADone);
  end
  else
  begin
    Status(SRes(@SApiViewNoRequest));
  end;
end;

function TApiClientView.GetLastResponse: TApiResponse;
begin
  Result := nil;
  if (ActivePage is TApiRequestPage) and (TApiRequestPage(ActivePage).Outcome <> nil) then
  begin
    Result := TApiRequestPage(ActivePage).Outcome.Response;
  end;
end;
{$ENDREGION}
{$ENDREGION}

end.
