{ TextEditor.SCSplitHost: a container that shows one editor split into two panes of the same document.

  Warning: why a container: if the editor created a sibling by itself (placing it beside without changing
  the parent), it would disturb the layout (<c>Align</c>, order of other siblings) of an app that put the editor
  directly on a form. The container takes over the editor's whole place and splits only inside it, so the outer
  layout sees just the one container. Nothing changes for apps that do not use the container.

  Warning: two panes at most: while split, the split box is removed. Splitting into four would overlap the
  splitters and make four editors share the same lines, and viewing the same document in four is rare; for that
  much there are already edit groups (separate tabs). }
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
  /// <summary>A window message of the container itself that defers split and merge to the message loop (not sent to
///   other windows).</summary>
  WM_SC_SPLITHOST_UNSPLIT = WM_APP + $2D2;

type
  /// <summary>A rule for using the container was broken (splitting without an editor, giving a group with a
///   different source, and so on).</summary>
  ESplitEditorError = class(Exception);

  /// <summary>The editor of the split pane was created or is going away.</summary>
  /// <param name="ASender">The container (<see cref="TSplitEditorHost"/>).</param>
  /// <param name="APrimary">The source editor. Warning: in <c>OnDestroySplitEditor</c> it may be being
  ///   freed: if <c>csDestroying in APrimary.ComponentState</c>, do not touch it.</param>
  /// <param name="AEditor">The editor of the split pane (the second one).</param>
  TSplitEditorEvent = procedure(ASender: TObject; APrimary, AEditor: TCustomTextEditor) of object;

  /// <summary>
  ///   Holds one editor (<see cref="Editor"/>) and, when the split box of the scroll bar is dragged, shows the same
  ///   document split into two panes. The second pane is created with the same class as the source, its look
  ///   is carried over with <c>AssignEditorSettings</c>, and it is bound to the source buffer through
  ///   <see cref="TSharedEditorGroup"/>. Scrolling, caret, selection and folding are separate per pane.
  /// </summary>
  /// <remarks>
  ///   <para>The default <see cref="SplitMode"/> is <c>esmNone</c>: there is no box and nothing happens. Only apps
  ///   that turn it on get it.</para>
  ///   <para>The new pane stands on the side where the box was: top for a top/bottom split, right for a left/right
  ///   split. The source fills the remaining place as is.</para>
  ///   <para>Merging: drag the split line all the way to one end (the pane left over stays) or double-click the
  ///   split line (the pane that had the focus stays). In either case the source editor stays alive and takes over
  ///   the caret, selection and top line of the pane that stays.</para>
  ///   <para>Warning: the parent of the source editor is the container: freeing the container frees the source too
  ///   (the VCL parent/child rule).</para>
  /// </remarks>
  /// <example>
  ///   <code>
  ///   FHost := TSplitEditorHost.Create(Self);
  ///   FHost.Parent := Self;
  ///   FHost.Align := alClient;
  ///   FHost.Editor := FSource;            // moves the parent to the container and sets alClient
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
    /// <summary>Creates an empty container. The editor is given with <see cref="Editor"/>.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>If split, removes the second pane first and then frees (the source editor is a child, so the VCL frees
    ///   it along).</summary>
    destructor Destroy; override;

    /// <summary>The pane now at work: the one that has or last had the focus. The source if not split.</summary>
    /// <returns>The editor of the source or of the second pane. nil if there is no source.</returns>
    function  ActiveEditor: TCustomTextEditor;
    /// <summary>Splits the same document into two panes. If already split, merges first (keeping the focused
    ///   pane).</summary>
    /// <param name="ADirection">Split top/bottom (new pane on top) or left/right (new pane on the right).</param>
    /// <param name="APosition">Split line position in container client coordinates. Negative means the middle. The
    ///   size of the new pane is <c>APosition</c> for top/bottom and <c>ClientWidth - APosition</c> for
    ///   left/right.</param>
    /// <remarks>Order: create → <c>AssignEditorSettings</c> → <see cref="OnCreateSplitEditor"/> → add to the group
    ///   as a view (<c>ChainEditor</c>) → receive the source's top line and caret → <see cref="OnSplitChanged"/>.
    ///   Warning: event handlers the app hooks on the second pane are hooked before it is added to the group;
    ///   hooking through the group's <c>OnViewsChanged</c> is fine too.</remarks>
    /// <exception cref="ESplitEditorError">There is no editor, or the source of the given group is not this
    ///   editor.</exception>
    procedure Split(const ADirection: TEditorSplitDirection; const APosition: Integer = -1);
    /// <summary>Re-applies the settings: calls <c>AssignEditorSettings</c> on the second pane again after the look of
    ///   the source has changed.</summary>
    /// <remarks>Does nothing if not split. What the app applied separately to the second pane, the app applies
    ///   again.</remarks>
    procedure SyncSettings;
    /// <summary>Merges the two panes into one. The source editor stays and the second pane is freed.</summary>
    /// <param name="AKeep">The pane whose viewed position (caret, selection, top line, horizontal scroll) is kept.
    ///   If nil, <see cref="ActiveEditor"/>.</param>
    /// <remarks>Does nothing if not split. If the second pane had the focus, it moves to the source.
    ///   <see cref="OnDestroySplitEditor"/> comes before the second pane is removed from the group.</remarks>
    procedure Unsplit(const AKeep: TCustomTextEditor = nil);

    /// <summary>The split direction. The last value if not split.</summary>
    property Direction: TEditorSplitDirection read FDirection;
    /// <summary>The source editor. Giving it moves its parent to the container and sets <c>alClient</c>.</summary>
    /// <remarks>Changing it while split merges first. The container uses the editor's <c>OnSplitBoxDrop</c> and
    ///   <c>SplitBoxMode</c>.</remarks>
    property Editor: TCustomTextEditor read FEditor write SetEditor;
    /// <summary>A shared group the source is already in. If given, the second pane is added as a view of this group
    ///   (the app's <c>OnChanged</c> and <c>OnViewsChanged</c> come for the second pane too). If nil, the container
    ///   creates its own group when splitting and passes the source's <c>OnChange</c> handler on to the second pane
    ///   as well.</summary>
    /// <remarks>Warning: the group's <c>Primary</c> must be <see cref="Editor"/>. Do not free the group before the
    ///   container.</remarks>
    property Group: TSharedEditorGroup read FGroup write SetGroup;
    /// <summary>Whether it is split.</summary>
    property IsSplit: Boolean read GetIsSplit;
    /// <summary>The editor of the second pane. nil if not split.</summary>
    property SplitEditor: TCustomTextEditor read FSplitEditor;
    /// <summary>The split box to show on the source's scroll bar. Default <c>esmNone</c>.</summary>
    /// <remarks>While split the box is removed (two panes at most). Changing it leaves already split panes as they
    ///   are.</remarks>
    property SplitMode: TEditorSplitMode read FSplitMode write SetSplitMode;

    /// <summary>Right after the second pane is created and its look carried over, before binding: the place where the
    ///   app attaches its own settings and helpers.</summary>
    property OnCreateSplitEditor: TSplitEditorEvent read FOnCreateSplitEditor write FOnCreateSplitEditor;
    /// <summary>Right before the second pane is removed: the place to detach what was attached. Does not come if the
    ///   second pane is being freed from outside.</summary>
    property OnDestroySplitEditor: TSplitEditorEvent read FOnDestroySplitEditor write FOnDestroySplitEditor;
    /// <summary>Once after splitting or merging.</summary>
    property OnSplitChanged: TNotifyEvent read FOnSplitChanged write FOnSplitChanged;

  public
    function AutomationKind: TAutomationKind; override;
  end;

resourcestring
  STextEditorSplitNoEditor = '나눌 편집기가 없습니다. Editor 를 먼저 정하십시오.';
  STextEditorSplitForeignGroup = '공유 묶음의 원본(Primary)이 이 호스트의 편집기가 아닙니다.';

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
  RegisterLangStrings('Vcl.TextEditor.SplitHost', SplitHostResStrings);

finalization
  UnregisterLangStrings(SplitHostResStrings);

end.
