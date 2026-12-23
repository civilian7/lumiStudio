/// <summary>
///   lumi-api 화면 — 컬렉션 트리, 요청 편집(메서드·URL·쿼리·헤더·본문·인증), 응답 보기(상태·본문·헤더)를 한 판에 담는다.
///   단독 실행 파일(<c>TOOLS\ApiClient</c>)과 IDE 도킹 창이 같은 판을 얹는다.
/// </summary>
/// <remarks>
///   <para>쿼리·헤더·폼 필드는 한 줄에 하나 텍스트로 편집한다(<c>이름: 값</c>·<c>이름=값</c>, 줄 앞 <c>#</c> 는 꺼 둠).</para>
///   <para>보내기는 작업 스레드에서 한다(토큰 받기 포함) — 화면이 멈추지 않고, 같은 단추로 취소한다.</para>
///   <para>주의: 대화상자를 띄우지 않는다(저장 확인·파일 고르기는 얹는 쪽이 한다) — IDE 안에서도 같은 판을 쓰고,
///   자동 시험이 대화상자에 막히지 않게.</para>
/// </remarks>
unit IdeApiClientView;

interface

uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Base.Forms,
  Vcl.Panel,
  Vcl.Bar,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.Buttons,
  Vcl.Labels,
  Vcl.TreeView,
  Vcl.Splitter,
  Vcl.PageControl,
  Vcl.TextEditor.CodeEditor,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner,
  Net.ApiClient.History;

type
  /// <summary>상태 알림(얹는 쪽이 상태 표시줄 등에 보인다).</summary>
  TApiStatusEvent = reference to procedure(const AText: string);

  /// <summary>trace id 로 로그를 보라는 요청(얹는 쪽이 로그 뷰어를 연다).</summary>
  TApiTraceEvent = reference to procedure(const ATraceId: string);

  /// <summary>REST API 테스트 클라이언트 판.</summary>
  TApiClientView = class(TPanel)
  strict private
    FCollection: TApiCollection;
    FFileName: string;
    FEnvs: TApiEnvironments;
    FRunner: TApiRunner;
    FHistory: TApiHistory;
    FCurrent: TApiItem;
    FLoading: Boolean;
    FModified: Boolean;
    FSending: Boolean;
    FLastResponse: TApiResponse;
    FOnStatus: TApiStatusEvent;
    FOnShowTrace: TApiTraceEvent;
    FOnModifiedChange: TNotifyEvent;

    FTopBar: TPanel;
    FEnvCombo: TComboBox;
    FTitle: TLabel;
    FLeft: TPanel;
    FLeftTabs: TPageControl;
    FTree: TTreeView;
    FHistoryTree: TTreeView;
    FTreeBar: TToolBar;
    FCenter: TPanel;
    FNameEdit: TEdit;
    FReqLine: TPanel;
    FMethod: TComboBox;
    FUrl: TEdit;
    FSend: TButton;
    FReqTabs: TPageControl;
    FQueryEdit: TCodeEditor;
    FHeaderEdit: TCodeEditor;
    FBodyKind: TComboBox;
    FBodyType: TEdit;
    FBodyEdit: TCodeEditor;
    FAuthKind: TComboBox;
    FAuthFields: array[0..6] of TEdit;
    FRespHost: TPanel;
    FStatus: TLabel;
    FRespBar: TToolBar;
    FRespTabs: TPageControl;
    FRespBody: TCodeEditor;
    FRespHeaders: TCodeEditor;

    procedure BuildUi;
    function  NewEditor(AParent: TWinControl; const ALanguage: string; AReadOnly: Boolean): TCodeEditor;
    procedure RebuildTree;
    procedure RebuildHistory;
    procedure TreeSelectionChange(ASender: TObject);
    procedure HistoryDblClick(ANode: TTreeNode);
    procedure EditorChanged(ASender: TObject);
    procedure MethodChanged(ASender: TObject);
    procedure BodyKindChanged(ASender: TObject);
    procedure AuthKindChanged(ASender: TObject);
    procedure EnvironmentChanged(ASender: TObject);
    procedure SendClick(ASender: TObject);
    procedure LoadEditors(const AItem: TApiItem);
    procedure CommitEditors;
    procedure UpdateAuthFields;
    procedure ShowResponse(const AResponse: TApiResponse);
    procedure SetModified(AValue: Boolean);
    procedure Status(const AText: string);
    function  SelectedFolder: TApiItem;
    function  CurrentLookup: TApiLookup;
    procedure ReloadEnvironments;
    procedure SelectItem(const AItem: TApiItem);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>새 빈 컬렉션(요청 하나).</summary>
    procedure NewCollection;
    /// <summary>파일을 연다 — 같은 폴더의 환경 파일도 읽는다.</summary>
    procedure OpenFile(const AFileName: string);
    /// <summary>다른 곳에서 만든 컬렉션을 연다(파일 없음). 소유권을 넘겨받는다.</summary>
    procedure TakeCollection(const ACollection: TApiCollection);
    /// <summary>저장한다. <c>AFileName</c> 이 비면 지금 파일에.</summary>
    procedure SaveFile(const AFileName: string = '');
    /// <summary>요청을 보낸다(보내는 중이면 취소).</summary>
    procedure SendOrCancel;
    /// <summary>선택한 폴더(없으면 최상위)에 새 요청.</summary>
    procedure AddRequest;
    /// <summary>선택한 폴더(없으면 최상위)에 새 폴더.</summary>
    procedure AddFolder;
    /// <summary>선택한 항목을 지운다.</summary>
    procedure DeleteSelected;
    /// <summary>curl 명령을 요청으로 가져온다(선택한 폴더에). 실패하면 이유를 상태로 알린다.</summary>
    procedure ImportCurl(const ACommand: string);
    /// <summary>지금 요청을 curl 명령으로(변수를 풀고 인증 헤더 포함). 작업 스레드에서 만들어 <c>ADone</c> 에 준다.</summary>
    procedure ExportCurl(const ADone: TProc<string>);
    /// <summary>열린 컬렉션.</summary>
    property Collection: TApiCollection read FCollection;
    /// <summary>열린 파일(새 컬렉션이면 빈 값).</summary>
    property FileName: string read FFileName;
    /// <summary>저장하지 않은 변경이 있는가.</summary>
    property Modified: Boolean read FModified;
    /// <summary>마지막 응답(없으면 nil).</summary>
    property LastResponse: TApiResponse read FLastResponse;
    property Runner: TApiRunner read FRunner;
    property OnStatus: TApiStatusEvent read FOnStatus write FOnStatus;
    property OnShowTrace: TApiTraceEvent read FOnShowTrace write FOnShowTrace;
    property OnModifiedChange: TNotifyEvent read FOnModifiedChange write FOnModifiedChange;
  end;

implementation

uses
  System.IOUtils,
  System.DateUtils,
  System.Math,
  Vcl.Clipbrd,
  System.Lang,
  Net.ApiClient.Curl;

resourcestring
  SApiViewEnv = '환경';
  SApiViewNoEnv = '(환경 없음)';
  SApiViewCollections = '컬렉션';
  SApiViewHistory = '기록';
  SApiViewName = '요청 이름';
  SApiViewUrl = 'URL — {{변수}} 를 쓸 수 있습니다';
  SApiViewSend = '보내기';
  SApiViewCancel = '취소';
  SApiViewQuery = '쿼리';
  SApiViewHeaders = '헤더';
  SApiViewBody = '본문';
  SApiViewAuth = '인증';
  SApiViewResBody = '본문';
  SApiViewResHeaders = '헤더';
  SApiViewContentType = 'Content-Type (원문일 때)';
  SApiViewNewRequest = '새 요청';
  SApiViewNewFolder = '새 폴더';
  SApiViewNewCollection = '새 컬렉션';
  SApiViewHintAddRequest = '새 요청';
  SApiViewHintAddFolder = '새 폴더';
  SApiViewHintDelete = '삭제';
  SApiViewHintCopyBody = '응답 본문 복사';
  SApiViewHintCopyCurl = 'curl 로 복사';
  SApiViewHintLogs = '이 요청의 서버 로그 보기';
  SApiViewSending = '보내는 중… %s %s';
  SApiViewSent = '%d %s · %d ms · %s';
  SApiViewFailed = '보내지 못했습니다: %s';
  SApiViewMissing = '값이 없는 변수: %s';
  SApiViewProblem = '%s — %s';
  SApiViewCurlImported = 'curl 을 가져왔습니다: %s';
  SApiViewCurlFailed = 'curl 을 읽지 못했습니다: %s';
  SApiViewCurlCopied = 'curl 명령을 복사했습니다.';
  SApiViewSaved = '저장했습니다: %s';
  SApiViewOpened = '열었습니다: %s (환경 %d개)';
  SApiViewSecret = '주의: %s';
  SApiViewNoRequest = '요청을 고르십시오.';
  SApiViewAuthToken = '토큰';
  SApiViewAuthUser = '사용자';
  SApiViewAuthPassword = '비밀번호';
  SApiViewAuthTokenUrl = '토큰 주소';
  SApiViewAuthClientId = '클라이언트 ID';
  SApiViewAuthClientSecret = '클라이언트 비밀';
  SApiViewAuthScope = '범위(scope)';
  SApiViewAuthInherit = '위의 것 사용';
  SApiViewAuthNone = '없음';
  SApiViewBodyNone = '없음';
  SApiViewBodyJson = 'JSON';
  SApiViewBodyForm = '폼(이름=값)';
  SApiViewBodyRaw = '원문';

const
  METHODS: array[0..6] of string = ('GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS');
  // 인증 입력 칸 순서 — 종류마다 보이는 칸이 다르다(UpdateAuthFields).
  AF_TOKEN = 0;
  AF_USER = 1;
  AF_PASSWORD = 2;
  AF_TOKENURL = 3;
  AF_CLIENTID = 4;
  AF_CLIENTSECRET = 5;
  AF_SCOPE = 6;

function SizeText(ABytes: Int64): string;
begin
  if ABytes < 1024 then
  begin
    Exit(Format('%d B', [ABytes]));
  end;

  if ABytes < 1024 * 1024 then
  begin
    Exit(Format('%.1f KB', [ABytes / 1024]));
  end;

  Result := Format('%.1f MB', [ABytes / (1024 * 1024)]);
end;

function LanguageOfType(const AContentType: string): string;
begin
  var LType := LowerCase(AContentType);
  if LType.Contains('json') then
  begin
    Exit('JSON');
  end;

  if LType.Contains('xml') then
  begin
    Exit('XML');
  end;

  if LType.Contains('html') then
  begin
    Exit('HTML with Scripts');
  end;

  Result := 'Text';
end;

{$REGION 'TApiClientView'}
constructor TApiClientView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FEnvs := TApiEnvironments.Create;
  FRunner := TApiRunner.Create;
  FHistory := TApiHistory.Create;
  FCollection := TApiCollection.Create;
  BuildUi;
end;

destructor TApiClientView.Destroy;
begin
  if FSending then
  begin
    FRunner.Cancel;
  end;

  FLastResponse.Free;
  FCollection.Free;
  FHistory.Free;
  FRunner.Free;
  FEnvs.Free;
  inherited;
end;

function TApiClientView.NewEditor(AParent: TWinControl; const ALanguage: string; AReadOnly: Boolean): TCodeEditor;
begin
  Result := TCodeEditor.Create(Self);
  Result.Parent := AParent;
  Result.Align := alClient;
  Result.SetLanguage(ALanguage);
  Result.SetReadOnly(AReadOnly);
  Result.SetMinimapVisible(False);
  Result.SetWordWrapActive(False);
  // 주의: 편집기 테두리는 Windows 테두리라 테마를 따르지 않는다 — 판이 테두리를 맡는다.
  Result.Border.Style := bsNone;
  if not AReadOnly then
  begin
    Result.OnChange := EditorChanged;
  end;
end;

procedure TApiClientView.MethodChanged(ASender: TObject);
begin
  EditorChanged(ASender);
end;

procedure TApiClientView.BodyKindChanged(ASender: TObject);
begin
  FBodyType.Visible := FBodyKind.ItemIndex = Ord(abkRaw);
  if FBodyKind.ItemIndex = Ord(abkJson) then
  begin
    FBodyEdit.SetLanguage('JSON');
  end
  else
  begin
    FBodyEdit.SetLanguage('Text');
  end;

  EditorChanged(ASender);
end;

procedure TApiClientView.AuthKindChanged(ASender: TObject);
begin
  UpdateAuthFields;
  EditorChanged(ASender);
end;

procedure TApiClientView.EnvironmentChanged(ASender: TObject);
begin
  Status('');
end;

procedure TApiClientView.BuildUi;
begin
  var LSelf := Self;

  // ── 위: 환경 · 컬렉션 이름 ──
  FTopBar := TPanel.Create(Self);
  FTopBar.Parent := Self;
  FTopBar.Align := alTop;
  FTopBar.Height := ScaleValue(36);
  FTopBar.Padding.SetBounds(ScaleValue(8), ScaleValue(4), ScaleValue(8), ScaleValue(4));

  FEnvCombo := TComboBox.Create(Self);
  FEnvCombo.Parent := FTopBar;
  FEnvCombo.Align := alRight;
  FEnvCombo.Width := ScaleValue(180);
  FEnvCombo.Hint := SRes(@SApiViewEnv);
  FEnvCombo.ShowHint := True;

  FTitle := TLabel.Create(Self);
  FTitle.Parent := FTopBar;
  FTitle.Align := alClient;

  // ── 왼쪽: 컬렉션 트리 · 기록 ──
  FLeft := TPanel.Create(Self);
  FLeft.Parent := Self;
  FLeft.Align := alLeft;
  FLeft.Width := ScaleValue(260);

  FLeftTabs := TPageControl.Create(Self);
  FLeftTabs.Parent := FLeft;
  FLeftTabs.Align := alClient;
  var LCollSheet := FLeftTabs.AddTab(SRes(@SApiViewCollections));
  var LHistSheet := FLeftTabs.AddTab(SRes(@SApiViewHistory));

  FTreeBar := TToolBar.Create(Self);
  FTreeBar.Parent := LCollSheet;
  FTreeBar.Align := alTop;
  FTreeBar.AddButton('add',
    procedure
    begin
      LSelf.AddRequest;
    end).Hint := SRes(@SApiViewHintAddRequest);
  FTreeBar.AddButton('folder-new',
    procedure
    begin
      LSelf.AddFolder;
    end).Hint := SRes(@SApiViewHintAddFolder);
  FTreeBar.AddButton('trash',
    procedure
    begin
      LSelf.DeleteSelected;
    end).Hint := SRes(@SApiViewHintDelete);

  FTree := TTreeView.Create(Self);
  FTree.Parent := LCollSheet;
  FTree.Align := alClient;
  FTree.ToggleOnNodeClick := False;
  FTree.OnSelectionChange := TreeSelectionChange;

  FHistoryTree := TTreeView.Create(Self);
  FHistoryTree.Parent := LHistSheet;
  FHistoryTree.Align := alClient;
  FHistoryTree.OnNodeDblClick := HistoryDblClick;

  var LLeftSplit := TSplitter.Create(Self);
  LLeftSplit.Parent := Self;
  LLeftSplit.Align := alLeft;
  LLeftSplit.Left := FLeft.Left + FLeft.Width + 1;

  // ── 가운데: 요청 ──
  FCenter := TPanel.Create(Self);
  FCenter.Parent := Self;
  FCenter.Align := alClient;

  FNameEdit := TEdit.Create(Self);
  FNameEdit.Parent := FCenter;
  FNameEdit.Align := alTop;
  FNameEdit.AlignWithMargins := True;
  FNameEdit.TextHint := SRes(@SApiViewName);
  FNameEdit.OnChange := EditorChanged;

  FReqLine := TPanel.Create(Self);
  FReqLine.Parent := FCenter;
  FReqLine.Align := alTop;
  FReqLine.Height := ScaleValue(34);
  FReqLine.Top := FNameEdit.Top + FNameEdit.Height + 1;
  FReqLine.Padding.SetBounds(ScaleValue(3), ScaleValue(2), ScaleValue(3), ScaleValue(2));

  FMethod := TComboBox.Create(Self);
  FMethod.Parent := FReqLine;
  FMethod.Align := alLeft;
  FMethod.Width := ScaleValue(100);
  for var LMethod in METHODS do
  begin
    FMethod.Items.Add(LMethod);
  end;

  FMethod.OnChange := MethodChanged;

  FSend := TButton.Create(Self);
  FSend.Parent := FReqLine;
  FSend.Align := alRight;
  FSend.Width := ScaleValue(96);
  FSend.Caption := SRes(@SApiViewSend);
  FSend.IconName := 'play';
  FSend.OnClick := SendClick;

  FUrl := TEdit.Create(Self);
  FUrl.Parent := FReqLine;
  FUrl.Align := alClient;
  FUrl.AlignWithMargins := True;
  FUrl.Margins.SetBounds(ScaleValue(4), 0, ScaleValue(4), 0);
  FUrl.TextHint := SRes(@SApiViewUrl);
  FUrl.OnChange := EditorChanged;

  FReqTabs := TPageControl.Create(Self);
  FReqTabs.Parent := FCenter;
  FReqTabs.Align := alTop;
  FReqTabs.Height := ScaleValue(230);
  FReqTabs.Top := FReqLine.Top + FReqLine.Height + 1;

  FQueryEdit := NewEditor(FReqTabs.AddTab(SRes(@SApiViewQuery)), 'Text', False);
  FHeaderEdit := NewEditor(FReqTabs.AddTab(SRes(@SApiViewHeaders)), 'Text', False);

  var LBodySheet := FReqTabs.AddTab(SRes(@SApiViewBody));
  var LBodyBar := TPanel.Create(Self);
  LBodyBar.Parent := LBodySheet;
  LBodyBar.Align := alTop;
  LBodyBar.Height := ScaleValue(32);
  LBodyBar.Padding.SetBounds(ScaleValue(3), ScaleValue(2), ScaleValue(3), ScaleValue(2));
  FBodyKind := TComboBox.Create(Self);
  FBodyKind.Parent := LBodyBar;
  FBodyKind.Align := alLeft;
  FBodyKind.Width := ScaleValue(140);
  FBodyKind.Items.Add(SRes(@SApiViewBodyNone));
  FBodyKind.Items.Add(SRes(@SApiViewBodyJson));
  FBodyKind.Items.Add(SRes(@SApiViewBodyForm));
  FBodyKind.Items.Add(SRes(@SApiViewBodyRaw));
  FBodyKind.OnChange := BodyKindChanged;

  FBodyType := TEdit.Create(Self);
  FBodyType.Parent := LBodyBar;
  FBodyType.Align := alClient;
  FBodyType.AlignWithMargins := True;
  FBodyType.Margins.SetBounds(ScaleValue(6), 0, 0, 0);
  FBodyType.TextHint := SRes(@SApiViewContentType);
  FBodyType.OnChange := EditorChanged;
  FBodyEdit := NewEditor(LBodySheet, 'JSON', False);

  var LAuthSheet := FReqTabs.AddTab(SRes(@SApiViewAuth));
  LAuthSheet.Padding.SetBounds(ScaleValue(6), ScaleValue(6), ScaleValue(6), ScaleValue(6));
  FAuthKind := TComboBox.Create(Self);
  FAuthKind.Parent := LAuthSheet;
  FAuthKind.Align := alTop;
  FAuthKind.AlignWithMargins := True;
  FAuthKind.Items.Add(SRes(@SApiViewAuthInherit));
  FAuthKind.Items.Add(SRes(@SApiViewAuthNone));
  FAuthKind.Items.Add('Bearer');
  FAuthKind.Items.Add('Basic');
  FAuthKind.Items.Add('OAuth2 password');
  FAuthKind.Items.Add('OAuth2 client credentials');
  FAuthKind.OnChange := AuthKindChanged;

  var LHints: TArray<string> := [SRes(@SApiViewAuthToken), SRes(@SApiViewAuthUser),
    SRes(@SApiViewAuthPassword), SRes(@SApiViewAuthTokenUrl), SRes(@SApiViewAuthClientId),
    SRes(@SApiViewAuthClientSecret), SRes(@SApiViewAuthScope)];
  for var I := Low(FAuthFields) to High(FAuthFields) do
  begin
    FAuthFields[I] := TEdit.Create(Self);
    FAuthFields[I].Parent := LAuthSheet;
    FAuthFields[I].Align := alTop;
    FAuthFields[I].AlignWithMargins := True;
    FAuthFields[I].Top := 1000 + I * 40;
    FAuthFields[I].TextHint := LHints[I];
    FAuthFields[I].OnChange := EditorChanged;
  end;

  var LReqSplit := TSplitter.Create(Self);
  LReqSplit.Parent := FCenter;
  LReqSplit.Align := alTop;
  LReqSplit.Top := FReqTabs.Top + FReqTabs.Height + 1;

  // ── 아래: 응답 ──
  FRespHost := TPanel.Create(Self);
  FRespHost.Parent := FCenter;
  FRespHost.Align := alClient;

  FRespBar := TToolBar.Create(Self);
  FRespBar.Parent := FRespHost;
  FRespBar.Align := alTop;
  FRespBar.AddButton('copy',
    procedure
    begin
      if LSelf.FLastResponse <> nil then
      begin
        Clipboard.AsText := LSelf.FRespBody.Text;
      end;
    end).Hint := SRes(@SApiViewHintCopyBody);
  FRespBar.AddButton('terminal',
    procedure
    begin
      LSelf.ExportCurl(
        procedure(ACurl: string)
        begin
          Clipboard.AsText := ACurl;
          LSelf.Status(SRes(@SApiViewCurlCopied));
        end);
    end).Hint := SRes(@SApiViewHintCopyCurl);
  FRespBar.AddButton('list-bullet',
    procedure
    begin
      if (LSelf.FLastResponse <> nil) and Assigned(LSelf.FOnShowTrace) then
      begin
        LSelf.FOnShowTrace(LSelf.FLastResponse.TraceId);
      end;
    end).Hint := SRes(@SApiViewHintLogs);

  FStatus := TLabel.Create(Self);
  FStatus.Parent := FRespHost;
  FStatus.Align := alTop;
  FStatus.AlignWithMargins := True;
  FStatus.Margins.SetBounds(ScaleValue(8), ScaleValue(4), ScaleValue(8), ScaleValue(4));
  FStatus.Top := FRespBar.Top + FRespBar.Height + 1;
  FStatus.Caption := '';

  FRespTabs := TPageControl.Create(Self);
  FRespTabs.Parent := FRespHost;
  FRespTabs.Align := alClient;
  FRespBody := NewEditor(FRespTabs.AddTab(SRes(@SApiViewResBody)), 'JSON', True);
  FRespHeaders := NewEditor(FRespTabs.AddTab(SRes(@SApiViewResHeaders)), 'Text', True);

  FEnvCombo.OnChange := EnvironmentChanged;

  // 주의: AddTab 은 더한 탭을 활성으로 만든다 — 다 더한 뒤 첫 탭으로 되돌린다.
  FLeftTabs.TabIndex := 0;
  FReqTabs.TabIndex := 0;
  FRespTabs.TabIndex := 0;

  NewCollection;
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

procedure TApiClientView.EditorChanged(ASender: TObject);
begin
  if FLoading then
  begin
    Exit;
  end;

  SetModified(True);
  // 이름은 트리에도 바로 보인다.
  if (ASender = FNameEdit) and (FCurrent <> nil) and (FTree.SelectedNode <> nil) then
  begin
    FTree.SelectedNode.Text := FNameEdit.Text;
  end;
end;

procedure TApiClientView.ReloadEnvironments;
begin
  FEnvs.Free;
  FEnvs := TApiEnvironments.Create;
  if FFileName <> '' then
  begin
    FEnvs.LoadFromFolder(ExtractFilePath(FFileName));
  end;

  var LKeep := '';
  if FEnvCombo.ItemIndex > 0 then
  begin
    LKeep := FEnvCombo.Items[FEnvCombo.ItemIndex];
  end;

  FEnvCombo.Items.Clear;
  FEnvCombo.Items.Add(SRes(@SApiViewNoEnv));
  for var LName in FEnvs.Names do
  begin
    FEnvCombo.Items.Add(LName);
  end;

  var LIndex := -1;
  if LKeep <> '' then
  begin
    LIndex := FEnvCombo.Items.IndexOf(LKeep);
  end;

  if LIndex < 0 then
  begin
    // 처음 여는 컬렉션은 첫 환경(보통 dev)을 고른다 — 환경 없이 보내면 {{base}} 가 비어 실패한다.
    LIndex := IfThen(FEnvCombo.Items.Count > 1, 1, 0);
  end;

  FEnvCombo.ItemIndex := LIndex;
end;

function TApiClientView.CurrentLookup: TApiLookup;
begin
  var LEnv := '';
  if FEnvCombo.ItemIndex > 0 then
  begin
    LEnv := FEnvCombo.Items[FEnvCombo.ItemIndex];
  end;

  Result := ApiLookupOf(FEnvs, LEnv, FCollection);
end;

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
        LNode.Expanded := True;
      end
      else
      begin
        LNode.IconName := '';
        LNode.SubText := LChild.Method;
      end;
    end;
  end;

begin
  FTree.Clear;
  AddNodes(FTree.RootNodes, FCollection.Root);

  var LTitle := FCollection.Name;
  if FFileName <> '' then
  begin
    LTitle := LTitle + '  —  ' + ExtractFileName(FFileName);
  end;

  FTitle.Caption := LTitle;
end;

procedure TApiClientView.RebuildHistory;
begin
  FHistoryTree.Clear;
  for var LEntry in FHistory.Recent(200) do
  begin
    var LStatus := IntToStr(LEntry.StatusCode);
    if LEntry.Error <> '' then
    begin
      LStatus := '×';
    end;

    var LNode := FHistoryTree.RootNodes.Add(Format('%s %s %s', [LStatus, LEntry.Method, LEntry.Url]),
      FormatDateTime('hh:nn:ss', LEntry.At));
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
  var LFolder := SelectedFolder;
  LItem.Name := LItem.Name + ' (' + SRes(@SApiViewHistory) + ')';
  var LNew := LFolder.AddRequest(LItem.Name, LItem.Method, LItem.Url);
  LNew.Query := LItem.Query;
  LNew.Headers := LItem.Headers;
  LNew.Body := LItem.Body;
  LItem.Free;
  SetModified(True);
  RebuildTree;
  FLeftTabs.TabIndex := 0;
end;

procedure TApiClientView.SelectItem(const AItem: TApiItem);

  function Find(const ANodes: TTreeNodes): TTreeNode;
  begin
    for var LNode in ANodes do
    begin
      if LNode.Data = AItem then
      begin
        Exit(LNode);
      end;

      var LFound := Find(LNode.Children);
      if LFound <> nil then
      begin
        Exit(LFound);
      end;
    end;

    Result := nil;
  end;

begin
  var LNode := Find(FTree.RootNodes);
  if LNode = nil then
  begin
    Exit;
  end;

  // 주의: 코드로 고르면 OnSelectionChange 가 오지 않는다 — 편집기를 여기서 직접 채운다.
  CommitEditors;
  FTree.SelectNode(LNode);
  if not AItem.IsFolder and (FCurrent <> AItem) then
  begin
    LoadEditors(AItem);
  end;
end;

function TApiClientView.SelectedFolder: TApiItem;
begin
  Result := FCollection.Root;
  var LNode := FTree.SelectedNode;
  if (LNode = nil) or (LNode.Data = nil) then
  begin
    Exit;
  end;

  var LItem := TApiItem(LNode.Data);
  if LItem.IsFolder then
  begin
    Exit(LItem);
  end;

  if LItem.Parent <> nil then
  begin
    Result := LItem.Parent;
  end;
end;

procedure TApiClientView.TreeSelectionChange(ASender: TObject);
begin
  CommitEditors;
  var LNode := FTree.SelectedNode;
  if (LNode = nil) or (LNode.Data = nil) or TApiItem(LNode.Data).IsFolder then
  begin
    Exit;
  end;

  LoadEditors(TApiItem(LNode.Data));
end;

procedure TApiClientView.LoadEditors(const AItem: TApiItem);
begin
  FLoading := True;
  try
    FCurrent := AItem;
    FNameEdit.Text := AItem.Name;
    FMethod.ItemIndex := FMethod.Items.IndexOf(ApiNormalizeMethod(AItem.Method));
    FUrl.Text := AItem.Url;
    FQueryEdit.Text := ApiPairsToText(AItem.Query, '=');
    FHeaderEdit.Text := ApiPairsToText(AItem.Headers, ': ');
    FBodyKind.ItemIndex := Ord(AItem.Body.Kind);
    FBodyType.Text := AItem.Body.ContentType;
    FBodyType.Visible := AItem.Body.Kind = abkRaw;
    if AItem.Body.Kind = abkForm then
    begin
      FBodyEdit.SetLanguage('Text');
      FBodyEdit.Text := ApiPairsToText(AItem.Body.Fields, '=');
    end
    else
    begin
      if AItem.Body.Kind = abkJson then
      begin
        FBodyEdit.SetLanguage('JSON');
      end
      else
      begin
        FBodyEdit.SetLanguage('Text');
      end;

      FBodyEdit.Text := AItem.Body.Text;
    end;

    FAuthKind.ItemIndex := Ord(AItem.Auth.Kind);
    FAuthFields[AF_TOKEN].Text := AItem.Auth.Token;
    FAuthFields[AF_USER].Text := AItem.Auth.Username;
    FAuthFields[AF_PASSWORD].Text := AItem.Auth.Password;
    FAuthFields[AF_TOKENURL].Text := AItem.Auth.TokenUrl;
    FAuthFields[AF_CLIENTID].Text := AItem.Auth.ClientId;
    FAuthFields[AF_CLIENTSECRET].Text := AItem.Auth.ClientSecret;
    FAuthFields[AF_SCOPE].Text := AItem.Auth.Scope;
    UpdateAuthFields;
  finally
    FLoading := False;
  end;
end;

procedure TApiClientView.CommitEditors;
begin
  if FCurrent = nil then
  begin
    Exit;
  end;

  FCurrent.Name := FNameEdit.Text;
  if FMethod.ItemIndex >= 0 then
  begin
    FCurrent.Method := FMethod.Items[FMethod.ItemIndex];
  end;

  FCurrent.Url := FUrl.Text;
  FCurrent.Query := ApiPairsFromText(FQueryEdit.Text, '=');
  FCurrent.Headers := ApiPairsFromText(FHeaderEdit.Text, ': ');
  FCurrent.Body.Kind := TApiBodyKind(Max(0, FBodyKind.ItemIndex));
  FCurrent.Body.ContentType := FBodyType.Text;
  if FCurrent.Body.Kind = abkForm then
  begin
    FCurrent.Body.Fields := ApiPairsFromText(FBodyEdit.Text, '=');
    FCurrent.Body.Text := '';
  end
  else
  begin
    FCurrent.Body.Fields := nil;
    FCurrent.Body.Text := FBodyEdit.Text;
  end;

  FCurrent.Auth.Kind := TApiAuthKind(Max(0, FAuthKind.ItemIndex));
  FCurrent.Auth.Token := FAuthFields[AF_TOKEN].Text;
  FCurrent.Auth.Username := FAuthFields[AF_USER].Text;
  FCurrent.Auth.Password := FAuthFields[AF_PASSWORD].Text;
  FCurrent.Auth.TokenUrl := FAuthFields[AF_TOKENURL].Text;
  FCurrent.Auth.ClientId := FAuthFields[AF_CLIENTID].Text;
  FCurrent.Auth.ClientSecret := FAuthFields[AF_CLIENTSECRET].Text;
  FCurrent.Auth.Scope := FAuthFields[AF_SCOPE].Text;
end;

procedure TApiClientView.UpdateAuthFields;
begin
  var LKind := TApiAuthKind(Max(0, FAuthKind.ItemIndex));
  FAuthFields[AF_TOKEN].Visible := LKind = aakBearer;
  FAuthFields[AF_USER].Visible := LKind in [aakBasic, aakOAuth2Password];
  FAuthFields[AF_PASSWORD].Visible := LKind in [aakBasic, aakOAuth2Password];
  FAuthFields[AF_TOKENURL].Visible := LKind in [aakOAuth2Password, aakOAuth2Client];
  FAuthFields[AF_CLIENTID].Visible := LKind in [aakOAuth2Password, aakOAuth2Client];
  FAuthFields[AF_CLIENTSECRET].Visible := LKind in [aakOAuth2Password, aakOAuth2Client];
  FAuthFields[AF_SCOPE].Visible := LKind in [aakOAuth2Password, aakOAuth2Client];
end;

procedure TApiClientView.NewCollection;
begin
  FCurrent := nil;
  FCollection.Free;
  FCollection := TApiCollection.Create;
  FCollection.Name := SRes(@SApiViewNewCollection);
  FCollection.Variables := [TApiKeyValue.Create('base', 'http://127.0.0.1:8101')];
  FCollection.Root.AddRequest(SRes(@SApiViewNewRequest), 'GET', '{{base}}/health/ready');
  FFileName := '';
  ReloadEnvironments;
  RebuildTree;
  RebuildHistory;
  var LFirst := FCollection.AllRequests;
  if Length(LFirst) > 0 then
  begin
    SelectItem(LFirst[0]);
  end;

  SetModified(False);
end;

procedure TApiClientView.TakeCollection(const ACollection: TApiCollection);
begin
  FCurrent := nil;
  FCollection.Free;
  FCollection := ACollection;
  FFileName := '';
  ReloadEnvironments;
  RebuildTree;
  RebuildHistory;
  var LFirst := FCollection.AllRequests;
  if Length(LFirst) > 0 then
  begin
    SelectItem(LFirst[0]);
  end;

  SetModified(False);
end;

procedure TApiClientView.OpenFile(const AFileName: string);
begin
  var LColl := TApiCollection.LoadFromFile(AFileName);
  FCurrent := nil;
  FCollection.Free;
  FCollection := LColl;
  FFileName := AFileName;
  ReloadEnvironments;
  RebuildTree;
  RebuildHistory;
  var LFirst := FCollection.AllRequests;
  if Length(LFirst) > 0 then
  begin
    SelectItem(LFirst[0]);
  end;

  SetModified(False);
  Status(Format(SRes(@SApiViewOpened), [ExtractFileName(AFileName), Length(FEnvs.Names)]));
  for var LWarn in FEnvs.SharedSecretWarnings + ApiCollectionSecretWarnings(FCollection) do
  begin
    Status(Format(SRes(@SApiViewSecret), [LWarn]));
  end;
end;

procedure TApiClientView.SaveFile(const AFileName: string);
begin
  CommitEditors;
  if AFileName <> '' then
  begin
    FFileName := AFileName;
  end;

  if FFileName = '' then
  begin
    Exit;
  end;

  if FCollection.Name = SRes(@SApiViewNewCollection) then
  begin
    FCollection.Name := ExtractFileName(FFileName).Replace(API_EXT, '');
  end;

  FCollection.SaveToFile(FFileName);
  SetModified(False);
  RebuildTree;
  Status(Format(SRes(@SApiViewSaved), [FFileName]));
  for var LWarn in ApiCollectionSecretWarnings(FCollection) do
  begin
    Status(Format(SRes(@SApiViewSecret), [LWarn]));
  end;
end;

procedure TApiClientView.AddRequest;
begin
  CommitEditors;
  var LItem := SelectedFolder.AddRequest(SRes(@SApiViewNewRequest), 'GET', '{{base}}/');
  RebuildTree;
  SelectItem(LItem);

  SetModified(True);
end;

procedure TApiClientView.AddFolder;
begin
  CommitEditors;
  SelectedFolder.AddFolder(SRes(@SApiViewNewFolder));
  RebuildTree;
  SetModified(True);
end;

procedure TApiClientView.DeleteSelected;
begin
  var LNode := FTree.SelectedNode;
  if (LNode = nil) or (LNode.Data = nil) then
  begin
    Exit;
  end;

  var LItem := TApiItem(LNode.Data);
  if (FCurrent = LItem) or ((FCurrent <> nil) and LItem.IsFolder) then
  begin
    FCurrent := nil;
  end;

  var LParent := LItem.Parent;
  if LParent = nil then
  begin
    LParent := FCollection.Root;
  end;

  LParent.Items.Remove(LItem);
  RebuildTree;
  SetModified(True);
end;

procedure TApiClientView.ImportCurl(const ACommand: string);
begin
  try
    var LItem := ApiFromCurl(ACommand);
    try
      CommitEditors;
      var LNew := SelectedFolder.AddRequest(LItem.Name, LItem.Method, LItem.Url);
      LNew.Query := LItem.Query;
      LNew.Headers := LItem.Headers;
      LNew.Body := LItem.Body;
      LNew.Auth := LItem.Auth;
      RebuildTree;
      SelectItem(LNew);

      SetModified(True);
      Status(Format(SRes(@SApiViewCurlImported), [LNew.Name]));
    finally
      LItem.Free;
    end;
  except
    on E: EApiCurl do
    begin
      Status(Format(SRes(@SApiViewCurlFailed), [E.Message]));
    end;
  end;
end;

procedure TApiClientView.ExportCurl(const ADone: TProc<string>);
begin
  CommitEditors;
  if FCurrent = nil then
  begin
    Status(SRes(@SApiViewNoRequest));
    Exit;
  end;

  var LItem := FCurrent.Clone;
  var LColl := FCollection;
  var LLookup := CurrentLookup;
  var LRunner := FRunner;
  var LSelf := Self;
  TThread.CreateAnonymousThread(
    procedure
    begin
      var LText := '';
      try
        try
          LText := ApiToCurl(LRunner.Prepare(LItem, LColl, LLookup));
        except
          on E: Exception do
          begin
            LText := '';
            TThread.Queue(nil,
              procedure
              begin
                LSelf.Status(Format(SRes(@SApiViewFailed), [E.Message]));
              end);
          end;
        end;
      finally
        LItem.Free;
      end;

      if LText <> '' then
      begin
        TThread.Queue(nil,
          procedure
          begin
            ADone(LText);
          end);
      end;
    end).Start;
end;

procedure TApiClientView.SendClick(ASender: TObject);
begin
  SendOrCancel;
end;

procedure TApiClientView.SendOrCancel;
begin
  if FSending then
  begin
    FRunner.Cancel;
    Exit;
  end;

  CommitEditors;
  if FCurrent = nil then
  begin
    Status(SRes(@SApiViewNoRequest));
    Exit;
  end;

  var LItem := FCurrent.Clone;
  // 주의: 복제본은 부모가 없다 — 폴더에서 물려받는 인증을 지금 정해 담아 둔다.
  LItem.Auth := FCurrent.EffectiveAuth(FCollection.Auth);
  var LColl := FCollection;
  var LLookup := CurrentLookup;
  var LRunner := FRunner;
  var LHistory := FHistory;
  var LSelf := Self;
  FSending := True;
  FSend.Caption := SRes(@SApiViewCancel);
  FSend.IconName := 'close';
  Status(Format(SRes(@SApiViewSending), [LItem.Method, LItem.Url]));

  TThread.CreateAnonymousThread(
    procedure
    begin
      var LResp := LRunner.Send(LItem, LColl, LLookup);
      try
        LHistory.Append(LItem, LResp);
      except
        // 주의: 기록을 못 남겨도 응답은 보여 준다(파일 잠김 등).
        on E: Exception do
        begin
          LResp.Error := LResp.Error;
        end;
      end;

      var LMissing: TArray<string> := nil;
      try
        LMissing := LRunner.Prepare(LItem, LColl, LLookup, False).Missing;
      except
        on E: Exception do
        begin
          LMissing := nil;
        end;
      end;

      LItem.Free;
      TThread.Queue(nil,
        procedure
        begin
          LSelf.FSending := False;
          LSelf.FSend.Caption := SRes(@SApiViewSend);
          LSelf.FSend.IconName := 'play';
          LSelf.ShowResponse(LResp);
          if Length(LMissing) > 0 then
          begin
            LSelf.Status(Format(SRes(@SApiViewMissing), [string.Join(', ', LMissing)]));
          end;

          LSelf.RebuildHistory;
        end);
    end).Start;
end;

procedure TApiClientView.ShowResponse(const AResponse: TApiResponse);
begin
  FLastResponse.Free;
  FLastResponse := AResponse;
  if AResponse.Error <> '' then
  begin
    FStatus.Caption := Format(SRes(@SApiViewFailed), [AResponse.Error]);
    FRespBody.Text := '';
    FRespHeaders.Text := '';
    Status(FStatus.Caption);
    Exit;
  end;

  var LLine := Format(SRes(@SApiViewSent), [AResponse.StatusCode, AResponse.StatusText, AResponse.ElapsedMs,
    SizeText(Length(AResponse.Body))]);
  var LTitle, LDetail: string;
  if AResponse.TryProblem(LTitle, LDetail) then
  begin
    LLine := LLine + '  ·  ' + Format(SRes(@SApiViewProblem), [LTitle, LDetail]);
  end;

  LLine := LLine + '  ·  trace ' + Copy(AResponse.TraceId, 1, 8);
  FStatus.Caption := LLine;
  FRespBody.SetLanguage(LanguageOfType(AResponse.ContentType));
  FRespBody.Text := AResponse.PrettyBody;
  FRespHeaders.Text := ApiPairsToText(AResponse.Headers, ': ');
  Status(LLine);
end;
{$ENDREGION}

end.
