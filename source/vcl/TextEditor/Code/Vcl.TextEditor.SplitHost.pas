{ TextEditor.SCSplitHost — 편집기 하나를 같은 문서의 두 칸으로 나눠 보이는 그릇.

  주의: <b>왜 그릇인가</b>: 편집기가 스스로 형제를 만들면(부모를 바꾸지 않고 옆에 붙이면) 편집기를 폼에 바로 얹은 앱의
  배치(<c>Align</c>·다른 형제의 차례)를 건드리게 된다. 그릇은 편집기 자리를 통째로 맡고 그 안에서만 나누므로
  바깥 배치는 그릇 하나만 본다. 그릇을 쓰지 않는 앱은 아무것도 바뀌지 않는다.

  주의: <b>두 칸까지다</b> — 나뉜 동안에는 분할 상자를 거둔다. 넷으로 나누면 스플리터가 겹쳐 서고 편집기 넷이 같은 줄을
  나눠 써야 하는데, 같은 문서를 넷으로 보는 일은 드물고 그만큼 보려면 편집 그룹(별도 탭)이 이미 있다. }
unit Vcl.TextEditor.SplitHost;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  Winapi.Messages,
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Splitter,
  Vcl.TextEditor,
  Vcl.TextEditor.SharedEditors;
{$ENDREGION}

const
  /// <summary>나누기·합치기를 메시지 루프로 미루는 그릇 자기 창 메시지(다른 창에는 보내지 않는다).</summary>
  WM_SC_SPLITHOST_UNSPLIT = WM_APP + $2D2;

type
  /// <summary>그릇 사용 규칙을 어겼다(편집기 없이 나눔, 다른 원본의 묶음을 줌 등).</summary>
  ESplitEditorError = class(Exception);

  /// <summary>나눈 칸의 편집기가 생겼거나 사라진다.</summary>
  /// <param name="ASender">그릇(<see cref="TSplitEditorHost"/>).</param>
  /// <param name="APrimary">원본 편집기. 주의: <c>OnDestroySplitEditor</c> 에서는 <b>풀리는 중</b>일 수 있다 —
  ///   <c>csDestroying in APrimary.ComponentState</c> 이면 만지지 않는다.</param>
  /// <param name="AEditor">나눈 칸의 편집기(둘째).</param>
  TSplitEditorEvent = procedure(ASender: TObject; APrimary, AEditor: TCustomTextEditor) of object;

  /// <summary>
  ///   편집기 하나(<see cref="Editor"/>)를 담아, 스크롤바의 분할 상자를 끌면 같은 문서를 두 칸으로 나눠 보인다.
  ///   둘째 칸은 원본과 <b>같은 클래스</b>로 만들고 겉모양을 <c>AssignEditorSettings</c> 로 옮긴 뒤
  ///   <see cref="TSharedEditorGroup"/> 으로 원본의 버퍼에 묶는다. 스크롤·캐럿·선택·접기는 칸마다 따로다.
  /// </summary>
  /// <remarks>
  ///   <para>기본 <see cref="SplitMode"/> 는 <c>esmNone</c> — 상자가 없고 아무 일도 일어나지 않는다. 켜는 앱만 켠다.</para>
  ///   <para>새 칸은 상자가 있던 쪽에 선다 — 위아래면 위, 좌우면 오른쪽. 원본은 그대로 남은 자리를 채운다.</para>
  ///   <para>합치기: 분할선을 한쪽 끝까지 밀거나(남는 칸이 남는다) 분할선을 두 번 누른다(포커스가 있던 칸이 남는다).
  ///   어느 경우든 원본 편집기는 살아 있고 남는 칸의 캐럿·선택·맨 위 줄을 받아 온다.</para>
  ///   <para>주의: 원본 편집기의 부모는 그릇이다 — 그릇을 풀면 원본도 함께 풀린다(VCL 의 부모·자식 규칙).</para>
  /// </remarks>
  /// <example>
  ///   <code>
  ///   FHost := TSplitEditorHost.Create(Self);
  ///   FHost.Parent := Self;
  ///   FHost.Align := alClient;
  ///   FHost.Editor := FSource;            // 부모를 그릇으로 옮기고 alClient 로 세운다
  ///   FHost.SplitMode := esmTopBottom;
  ///   FHost.OnCreateSplitEditor := SplitEditorCreated;
  ///   </code>
  /// </example>
  TSplitEditorHost = class(TCustomControl)
  private
    FDirection: TEditorSplitDirection;
    FEditor: TCustomTextEditor;
    FGroup: TSharedEditorGroup;
    FLastFocused: TCustomTextEditor;
    FOwnGroup: TSharedEditorGroup;
    FSplitEditor: TCustomTextEditor;
    FSplitMode: TEditorSplitMode;
    FSplitter: TSplitter;
    FUnsplitPending: Boolean;

    FOnCreateSplitEditor: TSplitEditorEvent;
    FOnDestroySplitEditor: TSplitEditorEvent;
    FOnSplitChanged: TNotifyEvent;
    procedure CMFocusChanged(var AMessage: TCMFocusChanged); message CM_FOCUSCHANGED;
    procedure DoSplitChanged;
    procedure EditorSplitBoxDrop(ASender: TObject; ADirection: TEditorSplitDirection; APosition: Integer);
    function  GetIsSplit: Boolean;
    procedure PostUnsplit;
    procedure SetEditor(const AValue: TCustomTextEditor);
    procedure SetGroup(const AValue: TSharedEditorGroup);
    procedure SetSplitMode(const AValue: TEditorSplitMode);
    procedure SplitterDoubleClick(ASender: TObject);
    procedure SplitterMoved(ASender: TObject);
    procedure TearDownSplit(const AKeep: TCustomTextEditor);
    procedure UpdateSplitBoxes;
    procedure WMUnsplit(var AMessage: TMessage); message WM_SC_SPLITHOST_UNSPLIT;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>빈 그릇을 만든다. 편집기는 <see cref="Editor"/> 로 준다.</summary>
    /// <param name="AOwner">주인.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>나뉘어 있으면 둘째 칸을 먼저 거둔 뒤 푼다(원본 편집기는 자식이라 VCL 이 함께 푼다).</summary>
    destructor Destroy; override;

    /// <summary>지금 일하는 칸 — 포커스가 있거나 마지막으로 있던 칸. 나뉘지 않았으면 원본.</summary>
    /// <returns>원본 또는 둘째 칸의 편집기. 원본이 없으면 nil.</returns>
    function  ActiveEditor: TCustomTextEditor;
    /// <summary>같은 문서를 두 칸으로 나눈다. 이미 나뉘어 있으면 먼저 합친다(포커스 칸을 남기고).</summary>
    /// <param name="ADirection">위아래로 나누기(새 칸이 위) 또는 좌우로 나누기(새 칸이 오른쪽).</param>
    /// <param name="APosition">분할선 자리 — 그릇 클라이언트 좌표. 음수면 가운데. 새 칸의 크기는 위아래면
    ///   <c>APosition</c>, 좌우면 <c>ClientWidth - APosition</c> 이다.</param>
    /// <remarks>순서: 만들기 → <c>AssignEditorSettings</c> → <see cref="OnCreateSplitEditor"/> → 묶음에 보기로 더함
    ///   (<c>ChainEditor</c>) → 원본의 맨 위 줄·캐럿을 받음 → <see cref="OnSplitChanged"/>. 주의: 앱이 둘째 칸에 건 사건 처리기는
    ///   묶음에 더하기 <b>전</b>에 건다 — 묶음의 <c>OnViewsChanged</c> 로 걸어도 된다.</remarks>
    /// <exception cref="ESplitEditorError">편집기가 없거나, 받은 묶음의 원본이 이 편집기가 아닐 때.</exception>
    procedure Split(const ADirection: TEditorSplitDirection; const APosition: Integer = -1);
    /// <summary>설정을 다시 맞춘다 — 원본의 겉모양이 바뀐 뒤 둘째 칸에 <c>AssignEditorSettings</c> 를 다시 부른다.</summary>
    /// <remarks>나뉘지 않았으면 아무것도 하지 않는다. 앱이 둘째 칸에 따로 입힌 것은 앱이 다시 입힌다.</remarks>
    procedure SyncSettings;
    /// <summary>두 칸을 하나로 합친다. 원본 편집기가 남고 둘째 칸은 풀린다.</summary>
    /// <param name="AKeep">보던 자리(캐럿·선택·맨 위 줄·가로 스크롤)를 남길 칸. nil 이면 <see cref="ActiveEditor"/>.</param>
    /// <remarks>나뉘지 않았으면 아무것도 하지 않는다. 둘째 칸이 포커스를 가졌으면 원본으로 옮긴다.
    ///   <see cref="OnDestroySplitEditor"/> 는 둘째 칸을 묶음에서 빼기 전에 온다.</remarks>
    procedure Unsplit(const AKeep: TCustomTextEditor = nil);

    /// <summary>나뉜 방향. 나뉘지 않았으면 마지막 값.</summary>
    property Direction: TEditorSplitDirection read FDirection;
    /// <summary>원본 편집기. 주면 부모를 그릇으로 옮기고 <c>alClient</c> 로 세운다.</summary>
    /// <remarks>나뉜 채로 바꾸면 먼저 합친다. 편집기의 <c>OnSplitBoxDrop</c>·<c>SplitBoxMode</c> 는 그릇이 쓴다.</remarks>
    property Editor: TCustomTextEditor read FEditor write SetEditor;
    /// <summary>원본이 이미 든 공유 묶음. 주면 둘째 칸을 이 묶음의 보기로 더한다(앱의 <c>OnChanged</c>·
    ///   <c>OnViewsChanged</c> 가 둘째 칸에도 온다). nil 이면 나눌 때 그릇이 제 묶음을 만들고 원본의 <c>OnChange</c> 처리기를
    ///   둘째 칸에도 이어 준다.</summary>
    /// <remarks>주의: 묶음의 <c>Primary</c> 는 <see cref="Editor"/> 여야 한다. 묶음을 그릇보다 먼저 풀지 않는다.</remarks>
    property Group: TSharedEditorGroup read FGroup write SetGroup;
    /// <summary>나뉘어 있는가.</summary>
    property IsSplit: Boolean read GetIsSplit;
    /// <summary>둘째 칸의 편집기. 나뉘지 않았으면 nil.</summary>
    property SplitEditor: TCustomTextEditor read FSplitEditor;
    /// <summary>원본의 스크롤바에 보일 분할 상자. 기본 <c>esmNone</c>.</summary>
    /// <remarks>나뉘어 있는 동안은 상자를 거둔다(두 칸까지). 바꿔도 이미 나뉜 칸은 그대로다.</remarks>
    property SplitMode: TEditorSplitMode read FSplitMode write SetSplitMode;

    /// <summary>둘째 칸을 만들고 겉모양을 옮긴 직후, 묶기 전 — 앱이 자기 설정·도우미를 거는 자리.</summary>
    property OnCreateSplitEditor: TSplitEditorEvent read FOnCreateSplitEditor write FOnCreateSplitEditor;
    /// <summary>둘째 칸을 거두기 직전 — 건 것을 걷는 자리. 둘째 칸이 바깥에서 풀리는 중이면 오지 않는다.</summary>
    property OnDestroySplitEditor: TSplitEditorEvent read FOnDestroySplitEditor write FOnDestroySplitEditor;
    /// <summary>나뉘거나 합쳐진 뒤 한 번.</summary>
    property OnSplitChanged: TNotifyEvent read FOnSplitChanged write FOnSplitChanged;

  public
    function AutomationKind: TAutomationKind; override;
  end;

resourcestring
  STextEditorSplitNoEditor = '나눌 편집기가 없습니다. Editor 를 먼저 정하십시오.';
  STextEditorSplitForeignGroup = '공유 묶음의 원본(Primary)이 이 그릇의 편집기가 아닙니다.';

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Vcl.WinForms,
  System.Lang,
  Vcl.TextEditor.Types,
  Vcl.TextEditor.Utils;
{$ENDREGION}

const
  // 96DPI 기준 논리 px.
  SPLIT_BAR_SIZE = 5;       // 분할선 두께
  SPLIT_JOIN_MARGIN = 40;   // 분할선을 이보다 끝에 가까이 밀면 합친다 — 편집기의 「놓으면 취소」 여백과 같다

type
  TSplitEditorClass = class of TCustomTextEditor;

  /// <summary>두 번 누름을 알리는 분할선 — <c>TSplitter</c> 는 <c>DblClick</c> 을 내놓지 않는다.</summary>
  TSplitHostBar = class(TSplitter)
  private
    FOnDoubleClick: TNotifyEvent;
  protected
    procedure DblClick; override;
  public
    property OnDoubleClick: TNotifyEvent read FOnDoubleClick write FOnDoubleClick;
  end;

{$REGION 'TSplitHostBar'}

procedure TSplitHostBar.DblClick;
begin
  inherited DblClick;

  if Assigned(FOnDoubleClick) then
  begin
    FOnDoubleClick(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TSplitEditorHost'}

constructor TSplitEditorHost.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := False;
  FSplitMode := esmNone;
  FDirection := esdTopBottom;
end;

destructor TSplitEditorHost.Destroy;
begin
  FOnSplitChanged := nil;

  // 주의: 둘째 칸부터 — 원본(자식)이 먼저 풀리면 묶음이 사슬을 떼는 동안 둘째 칸이 빈 글로 한 번 그려진다.
  // 주의: 둘째 칸의 csDestroying 으로 거르지 않는다 — 그릇이 소유하므로 그릇이 풀리기 시작하면(Destroying) 함께 켜진다.
  //   그것으로 거르면 사슬·묶음이 걸린 채 VCL 의 자식 해제 차례로 풀려 이중 해제가 났다. 정말 바깥에서 풀리는 중이면
  //   해제 알림이 이미 FSplitEditor 를 비웠다.
  if Assigned(FSplitEditor) then
  begin
    TearDownSplit(nil);
  end;

  FreeAndNil(FOwnGroup);

  if Assigned(FGroup) then
  begin
    FGroup.RemoveFreeNotification(Self);
    FGroup := nil;
  end;

  if Assigned(FEditor) then
  begin
    FEditor.RemoveFreeNotification(Self);
    FEditor.OnSplitBoxDrop := nil;
    FEditor := nil;
  end;

  inherited Destroy;
end;

function TSplitEditorHost.ActiveEditor: TCustomTextEditor;
begin
  Result := FEditor;

  if not Assigned(FSplitEditor) then
  begin
    Exit;
  end;

  if FSplitEditor.Focused then
  begin
    Exit(FSplitEditor);
  end;

  if Assigned(FEditor) and FEditor.Focused then
  begin
    Exit;
  end;

  if FLastFocused = FSplitEditor then
  begin
    Result := FSplitEditor;
  end;
end;

procedure TSplitEditorHost.CMFocusChanged(var AMessage: TCMFocusChanged);
begin
  // 폼이 포커스가 옮겨 갔다고 자식에게 돌린다 — 마지막으로 일한 칸을 기억해 둔다(포커스가 판·메뉴로 가도 남게).
  if Assigned(AMessage.Sender) and ((AMessage.Sender = FEditor) or (AMessage.Sender = FSplitEditor)) then
  begin
    FLastFocused := TCustomTextEditor(AMessage.Sender);
  end;

  inherited;
end;

procedure TSplitEditorHost.DoSplitChanged;
begin
  UpdateSplitBoxes;

  if Assigned(FOnSplitChanged) then
  begin
    FOnSplitChanged(Self);
  end;
end;

procedure TSplitEditorHost.EditorSplitBoxDrop(ASender: TObject; ADirection: TEditorSplitDirection;
  APosition: Integer);
begin
  if ASender <> FEditor then
  begin
    Exit;
  end;

  // 편집기 좌표 → 그릇 좌표. 나뉘지 않은 원본은 그릇을 채우므로 보통 같다.
  var LPoint := FEditor.ClientToParent(Point(APosition, APosition), Self);
  var LPosition := LPoint.Y;

  if ADirection = esdLeftRight then
  begin
    LPosition := LPoint.X;
  end;

  Split(ADirection, LPosition);
end;

function TSplitEditorHost.GetIsSplit: Boolean;
begin
  Result := Assigned(FSplitEditor);
end;

procedure TSplitEditorHost.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FGroup then
  begin
    FGroup := nil;
  end;

  if AComponent = FSplitEditor then
  begin
    // 바깥에서 둘째 칸을 풀었다 — 자리만 정리한다(묶음은 해제 알림으로 스스로 뺀다).
    FSplitEditor := nil;

    if FLastFocused = AComponent then
    begin
      FLastFocused := nil;
    end;

    FreeAndNil(FSplitter);

    if not (csDestroying in ComponentState) then
    begin
      DoSplitChanged;
    end;

  end;

  if AComponent = FEditor then
  begin
    // 주의: 원본이 풀린다 — 둘째 칸은 빌린 강조 정의·나눈 줄을 잃었으니 곧바로 거둔다(csDestroying 으로 거르지 않는 까닭은 소멸자 참조).
    if Assigned(FSplitEditor) then
    begin
      TearDownSplit(nil);
    end;

    FEditor := nil;
    FLastFocused := nil;
  end;
end;

procedure TSplitEditorHost.PostUnsplit;
begin
  // 주의: 분할선의 사건 안에서 분할선을 풀 수 없다 — 그 메서드가 돌아와 자기 필드를 만진다. 한 박자 미룬다.
  if FUnsplitPending or not HandleAllocated then
  begin
    Exit;
  end;

  FUnsplitPending := True;
  PostMessage(Handle, WM_SC_SPLITHOST_UNSPLIT, 0, 0);
end;

procedure TSplitEditorHost.SetEditor(const AValue: TCustomTextEditor);
begin
  if AValue = FEditor then
  begin
    Exit;
  end;

  if Assigned(FSplitEditor) then
  begin
    TearDownSplit(nil);
  end;

  if Assigned(FEditor) then
  begin
    FEditor.RemoveFreeNotification(Self);
    FEditor.OnSplitBoxDrop := nil;
    FEditor.SplitBoxMode := esmNone;
  end;

  FEditor := AValue;
  FLastFocused := nil;

  if not Assigned(FEditor) then
  begin
    Exit;
  end;

  FEditor.FreeNotification(Self);
  FEditor.Parent := Self;
  FEditor.Align := alClient;
  FEditor.OnSplitBoxDrop := EditorSplitBoxDrop;
  UpdateSplitBoxes;
end;

procedure TSplitEditorHost.SetGroup(const AValue: TSharedEditorGroup);
begin
  if AValue = FGroup then
  begin
    Exit;
  end;

  if Assigned(FGroup) then
  begin
    FGroup.RemoveFreeNotification(Self);
  end;

  FGroup := AValue;

  if Assigned(FGroup) then
  begin
    FGroup.FreeNotification(Self);
  end;
end;

procedure TSplitEditorHost.SetSplitMode(const AValue: TEditorSplitMode);
begin
  if AValue = FSplitMode then
  begin
    Exit;
  end;

  FSplitMode := AValue;
  UpdateSplitBoxes;
end;

procedure TSplitEditorHost.Split(const ADirection: TEditorSplitDirection; const APosition: Integer);
begin
  if not Assigned(FEditor) then
  begin
    raise ESplitEditorError.Create(SRes(@STextEditorSplitNoEditor));
  end;

  if Assigned(FGroup) and Assigned(FGroup.Primary) and (FGroup.Primary <> FEditor) then
  begin
    raise ESplitEditorError.Create(SRes(@STextEditorSplitForeignGroup));
  end;

  if Assigned(FSplitEditor) then
  begin
    TearDownSplit(ActiveEditor);
  end;

  var LBar := Max(MulDiv(SPLIT_BAR_SIZE, CurrentPPI, 96), 2);
  var LPosition := APosition;

  if LPosition < 0 then
  begin
    if ADirection = esdTopBottom then
    begin
      LPosition := ClientHeight div 2;
    end
    else
    begin
      LPosition := ClientWidth div 2;
    end;
  end;

  // 원본이 보던 자리 — 새 칸이 같은 데서 시작한다(맨 위 줄은 화면 행이라 원문 줄로 옮겨 둔다).
  var LTopText := FEditor.ViewToTextPosition(GetViewPosition(1, FEditor.TopLine)).Line;
  var LCaret := FEditor.TextPosition;
  var LAppOnChange := FEditor.OnChange;

  FDirection := ADirection;

  var LEditor := TSplitEditorClass(FEditor.ClassType).Create(Self);
  try
    // 주의: Parent 가 먼저다 — 설정 옮기기가 글꼴 크기를 재며 창 핸들을 찾는다.
    LEditor.Parent := Self;
    LEditor.Name := 'edtSplit';
    LEditor.AssignEditorSettings(FEditor);

    DisableAlign;
    try
      if ADirection = esdTopBottom then
      begin
        var LHeight := EnsureRange(LPosition - LBar div 2, 1, Max(ClientHeight - LBar - 1, 1));
        LEditor.SetBounds(0, 0, ClientWidth, LHeight);
        LEditor.Align := alTop;
      end
      else
      begin
        var LWidth := EnsureRange(ClientWidth - LPosition - LBar div 2, 1, Max(ClientWidth - LBar - 1, 1));
        LEditor.SetBounds(ClientWidth - LWidth, 0, LWidth, ClientHeight);
        LEditor.Align := alRight;
      end;

      FSplitter := TSplitHostBar.Create(Self);
      FSplitter.Parent := Self;
      FSplitter.Name := 'splSplitEditor';

      // 주의: 분할선은 새 칸 <b>안쪽</b>에 둔다 — Align 형제 차례는 좌표를 따른다(위 칸 바로 아래, 오른쪽 칸 바로 왼쪽).
      if ADirection = esdTopBottom then
      begin
        FSplitter.SetBounds(0, LEditor.Height, ClientWidth, LBar);
        FSplitter.Align := alTop;
      end
      else
      begin
        FSplitter.SetBounds(LEditor.Left - LBar, 0, LBar, ClientHeight);
        FSplitter.Align := alRight;
      end;

      // 끝까지 밀어야 합칠 수 있게 최소를 1 로 둔다(0 이면 분할선이 끌린 크기를 버린다).
      FSplitter.MinSize := 1;
      FSplitter.MaxSize := 0;
      FSplitter.LinkedControl := LEditor;
      FSplitter.OnMoved := SplitterMoved;
      TSplitHostBar(FSplitter).OnDoubleClick := SplitterDoubleClick;
    finally
      EnableAlign;
    end;

    if Assigned(FOnCreateSplitEditor) then
    begin
      FOnCreateSplitEditor(Self, FEditor, LEditor);
    end;

    var LGroup := FGroup;

    if not Assigned(LGroup) then
    begin
      // 앱이 묶음을 주지 않았으면 원본의 바뀜 알림을 둘째 칸에도 잇는다 — 어느 칸에서 쳐도 앱이 「고쳤다」를 듣게.
      FOwnGroup := TSharedEditorGroup.Create(nil);
      FOwnGroup.Primary := FEditor;
      LEditor.OnChange := LAppOnChange;
      LGroup := FOwnGroup;
    end;

    LGroup.AddView(LEditor);
    FSplitEditor := LEditor;
    FSplitEditor.FreeNotification(Self);
  except
    FreeAndNil(FSplitter);
    FreeAndNil(FOwnGroup);
    FSplitEditor := nil;
    LEditor.Free;

    raise;
  end;

  if FEditor.Lines.Count > 0 then
  begin
    var LLine := EnsureRange(LTopText, 0, FEditor.Lines.Count - 1);
    FSplitEditor.TextPosition := LCaret;
    // 주의: 캐럿을 세운 뒤에 맨 위 줄을 둔다 — 캐럿 세우기가 캐럿을 보이려고 화면을 굴린다.
    FSplitEditor.TopLine := FSplitEditor.TextToViewPosition(GetPosition(1, LLine)).Row;
  end;

  DoSplitChanged;
end;

procedure TSplitEditorHost.SplitterDoubleClick(ASender: TObject);
begin
  PostUnsplit;
end;

procedure TSplitEditorHost.SplitterMoved(ASender: TObject);
begin
  if not Assigned(FSplitEditor) or not Assigned(FEditor) then
  begin
    Exit;
  end;

  var LMargin := MulDiv(SPLIT_JOIN_MARGIN, CurrentPPI, 96);
  var LNewSize := FSplitEditor.Height;
  var LOldSize := FEditor.Height;

  if FDirection = esdLeftRight then
  begin
    LNewSize := FSplitEditor.Width;
    LOldSize := FEditor.Width;
  end;

  // 끝까지 밀었다 — 밀려 사라지는 칸을 거두고 남는 칸의 보던 자리를 남긴다.
  if LNewSize < LMargin then
  begin
    FLastFocused := FEditor;
    PostUnsplit;
  end
  else
  if LOldSize < LMargin then
  begin
    FLastFocused := FSplitEditor;
    PostUnsplit;
  end;
end;

procedure TSplitEditorHost.SyncSettings;
begin
  if Assigned(FSplitEditor) and Assigned(FEditor) then
  begin
    FSplitEditor.AssignEditorSettings(FEditor);
  end;
end;

procedure TSplitEditorHost.TearDownSplit(const AKeep: TCustomTextEditor);
begin
  var LSplit := FSplitEditor;

  if not Assigned(LSplit) then
  begin
    Exit;
  end;

  var LKeepSplit := Assigned(FEditor) and not (csDestroying in FEditor.ComponentState) and (AKeep = LSplit);
  var LHadFocus := LSplit.Focused;
  var LTopText := 0;
  var LCaret := Default(TTextEditorTextPosition);
  var LSelStart := Default(TTextEditorTextPosition);
  var LSelEnd := Default(TTextEditorTextPosition);
  var LHorz := 0;

  if LKeepSplit then
  begin
    LTopText := LSplit.ViewToTextPosition(GetViewPosition(1, LSplit.TopLine)).Line;
    LCaret := LSplit.TextPosition;
    LSelStart := LSplit.SelectionStartPosition;
    LSelEnd := LSplit.SelectionEndPosition;
    LHorz := LSplit.HorizontalScrollPosition;
  end;

  if Assigned(FOnDestroySplitEditor) then
  begin
    FOnDestroySplitEditor(Self, FEditor, LSplit);
  end;

  FSplitEditor := nil;

  if FLastFocused = LSplit then
  begin
    FLastFocused := nil;
  end;

  LSplit.RemoveFreeNotification(Self);

  if Assigned(FGroup) then
  begin
    FGroup.RemoveView(LSplit);
  end;

  if Assigned(FOwnGroup) then
  begin
    FOwnGroup.RemoveView(LSplit);
  end;

  FreeAndNil(FSplitter);
  LSplit.Free;
  // 주의: 제 묶음은 둘째 칸이 빠진 뒤에 푼다 — 원본의 OnChange 를 앱 처리기로 되돌린다.
  FreeAndNil(FOwnGroup);

  if not Assigned(FEditor) or (csDestroying in FEditor.ComponentState) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  Realign;

  if LKeepSplit and (FEditor.Lines.Count > 0) then
  begin
    FEditor.SetTextPositionAndSelection(LCaret, LSelStart, LSelEnd);
    FEditor.TopLine := FEditor.TextToViewPosition(GetPosition(1, EnsureRange(LTopText, 0, FEditor.Lines.Count - 1))).Row;
    FEditor.HorizontalScrollPosition := LHorz;
  end;

  if LHadFocus and FEditor.CanFocus then
  begin
    FEditor.SetFocus;
  end;
end;

procedure TSplitEditorHost.Unsplit(const AKeep: TCustomTextEditor);
begin
  if not Assigned(FSplitEditor) then
  begin
    Exit;
  end;

  var LKeep := AKeep;

  if not Assigned(LKeep) then
  begin
    LKeep := ActiveEditor;
  end;

  TearDownSplit(LKeep);
  DoSplitChanged;
end;

procedure TSplitEditorHost.UpdateSplitBoxes;
begin
  if not Assigned(FEditor) then
  begin
    Exit;
  end;

  // 두 칸까지 — 나뉜 동안에는 상자를 거둔다.
  if Assigned(FSplitEditor) then
  begin
    FEditor.SplitBoxMode := esmNone;
    FSplitEditor.SplitBoxMode := esmNone;
  end
  else
  begin
    FEditor.SplitBoxMode := FSplitMode;
  end;
end;

procedure TSplitEditorHost.WMUnsplit(var AMessage: TMessage);
begin
  FUnsplitPending := False;
  Unsplit(nil);
end;

{$ENDREGION}

function TSplitEditorHost.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

var
  SplitHostResStrings: array[0..1] of TResStringItem;

initialization
  SplitHostResStrings[0].Res := @STextEditorSplitNoEditor; SplitHostResStrings[0].Name := 'STextEditorSplitNoEditor';
  SplitHostResStrings[1].Res := @STextEditorSplitForeignGroup; SplitHostResStrings[1].Name := 'STextEditorSplitForeignGroup';
  SCRegisterResStrings('Vcl.TextEditor.SplitHost', SplitHostResStrings);

finalization
  SCUnregisterResStrings(SplitHostResStrings);

end.
