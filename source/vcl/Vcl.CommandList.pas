/// <summary>
///   <b>디자이너에서 명령을 정의</b>하는 논비주얼 컴포넌트. <c>TActionList</c> 와 같은 자리에
///   놓고 쓰면 됩니다.
/// </summary>
/// <remarks>
///   <para>지금까지 명령은 코드로만 만들 수 있었습니다(<c>NewCommand('file.save')...</c>).
///   <c>TCommandAction</c> 은 <b>이미 있는</b> 명령에 연결만 하므로, 디자이너만 쓰는 사람은
///   결국 코드를 열어야 했습니다. 이 컴포넌트가 그 구멍을 메웁니다 — 폼에 놓고 컬렉션에
///   항목을 추가하면 그것이 곧 명령이고, 툴바·메뉴는 <c>CommandName</c> 만 적으면 됩니다.</para>
///
///   <para>주의: <b>등록 대상 스코프</b>는 <see cref="TCommandList.Scope"/> 로 정합니다. 기본은
///   <c>cskForm</c> — Owner 사슬에서 가장 가까운 <c>ICommandScope</c>(보통 <c>TForm</c>)를
///   찾아 거기에 넣습니다. 폼이 없으면 전역으로 폴백합니다.</para>
///
///   <para>주의: <b>수명</b>: 이 컴포넌트가 사라지면 등록했던 명령도 <b>지웁니다</b>. 그러지 않으면
///   매니저가 이미 해제된 항목의 이벤트를 붙든 채 남습니다.</para>
/// </remarks>
unit Vcl.CommandList;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.Controls,
  Vcl.CommandManager;
{$ENDREGION}

type
  TCommandList = class;

  /// <summary>
  ///   명령 하나를 디자이너에서 기술하는 컬렉션 항목.
  /// </summary>
  TCommandItem = class(TCollectionItem)
  private
    FCaption: string;
    FCategory: string;
    FChecked: Boolean;
    FCommandName: string;
    FDescription: string;
    FDisabledHint: string;
    FEnabled: Boolean;
    FGroupIndex: Integer;
    FHint: string;
    FIconName: string;
    FSecondaryShortcuts: string;
    FShortcut: string;
    FTag: NativeInt;
    FVisible: Boolean;

    FOnExecute: TNotifyEvent;
    FOnUpdate: TNotifyEvent;
    function  GetList: TCommandList;
    procedure SetCaption(const AValue: string);
    procedure SetCategory(const AValue: string);
    procedure SetChecked(AValue: Boolean);
    procedure SetCommandName(const AValue: string);
    procedure SetDescription(const AValue: string);
    procedure SetDisabledHint(const AValue: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetGroupIndex(AValue: Integer);
    procedure SetHint(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetSecondaryShortcuts(const AValue: string);
    procedure SetShortcut(const AValue: string);
    procedure SetVisible(AValue: Boolean);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>이 항목이 등록한 명령(아직 등록 전이면 nil).</summary>
    function  Command: TCommand;

    /// <summary>이 항목을 명령으로 만들고 속성을 밀어 넣습니다.</summary>
    procedure Apply;
  published
    /// <summary>명령 이름. 도트 네임스페이스를 권장합니다(<c>file.save</c>).</summary>
    property CommandName: string read FCommandName write SetCommandName;
    /// <summary>표시 캡션.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   분류. 단축키 설정 화면과 명령 팔레트가 이것으로 묶습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 비워 두면 <c>TKeymapEditor</c> 에서 <b>분류 없음으로 한 덩어리</b>가 됩니다 —
    ///   명령이 열 개를 넘으면 그 화면이 쓸모없어집니다.
    /// </remarks>
    property Category: string read FCategory write SetCategory;
    /// <summary>툴팁 본문.</summary>
    property Hint: string read FHint write SetHint;
    /// <summary>툴팁 구분선 아래 상세 설명.</summary>
    property Description: string read FDescription write SetDescription;
    /// <summary>SVG 아이콘 이름.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>단축키 문자열(예: <c>Ctrl+S</c>). 비우면 등록하지 않습니다.</summary>
    property Shortcut: string read FShortcut write SetShortcut;
    /// <summary>
    ///   보조 단축키 — 쉼표로 구분합니다(예: <c>Ctrl+Ins, Shift+Del</c>).
    /// </summary>
    property SecondaryShortcuts: string read FSecondaryShortcuts write SetSecondaryShortcuts;
    /// <summary>활성 여부.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   왜 못 쓰는지 한 줄. 비활성일 때만 툴팁과 낭독기에 나갑니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>단추가 회색인데 이유를 모르는 것</b>이 흔한 실패다. 「먼저 행을 선택하세요」
    ///   한 줄이 그 자리에서 답한다.
    /// </remarks>
    property DisabledHint: string read FDisabledHint write SetDisabledHint;
    /// <summary>표시 여부. False 면 연결된 툴바·메뉴 항목이 사라집니다.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>체크 상태(토글 명령).</summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary>
    ///   라디오 묶음 번호. 0 이 아니면 같은 번호끼리 <b>하나만</b> 체크됩니다.
    /// </summary>
    property GroupIndex: Integer read FGroupIndex write SetGroupIndex default 0;
    /// <summary>사용자 값.</summary>
    property Tag: NativeInt read FTag write FTag default 0;

    /// <summary>실행 본문. 디자이너에서 더블클릭하면 핸들러가 만들어집니다.</summary>
    property OnExecute: TNotifyEvent read FOnExecute write FOnExecute;
    /// <summary>
    ///   상태를 갱신할 때 불립니다 — 여기서 <c>Enabled</c>·<c>Checked</c> 를 바꿉니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>디자이너에서 상황에 따라 켜고 끄는 유일한 길</b>이다. 코드의
    ///   <c>EnabledPredicate</c> 에 해당하는 자리로, <c>TCommandManager</c> 가 유휴
    ///   시점에 불러 준다 — 이것이 없으면 「선택이 있을 때만 활성」 같은 가장 흔한
    ///   요구가 곧바로 코드로 내려간다.
    ///   <para>여기서 오래 걸리는 일을 하지 말 것 — 유휴마다 돈다.</para>
    /// </remarks>
    property OnUpdate: TNotifyEvent read FOnUpdate write FOnUpdate;
  end;

  /// <summary>명령 항목 컬렉션.</summary>
  TCommandItems = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TCommandItem;
    procedure SetItem(AIndex: Integer; const AValue: TCommandItem);
  protected
    /// <summary>항목이 사라지기 전에 그 항목이 심어 둔 명령을 걷는다.</summary>
    /// <remarks>
    ///   주의: <b>항목은 <c>Apply</c> 에서 자기 자신을 캡처한 클로저를 명령 매니저에 심는다.</b>
    ///   목록 전체가 파괴될 때는 <c>TCommandList.Destroy</c> 가 그것을 걷었지만,
    ///   <b>항목 하나만 지우면</b> 아무도 걷지 않아 <b>해제된 항목을 캡처한 클로저가
    ///   명령에 남았다</b> — 그 명령을 실행하는 순간 해제된 메모리를 읽는다.
    ///   <para>소멸자의 주석이 위험을 정확히 적고 있었는데 <b>항목 단위 삭제</b>만
    ///   빠져 있었다.</para>
    /// </remarks>
    /// <param name="AItem">사라지는 항목.</param>
    /// <param name="AAction">동작. 삭제 계열만 본다.</param>
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  public
    /// <summary>빈 항목을 추가합니다.</summary>
    function  Add: TCommandItem; overload;
    /// <summary>
    ///   명령을 한 줄로 정의해 추가합니다 — 코드로 명령 세트를 조립할 때 쓴다.
    /// </summary>
    /// <param name="ACommandName">명령 이름. 도트 네임스페이스를 권장(<c>file.save</c>).</param>
    /// <param name="ACaption">표시 캡션.</param>
    /// <param name="AOnExecute">실행 본문. nil 이면 나중에 붙인다.</param>
    /// <param name="AShortcut">단축키 문자열(예: <c>Ctrl+S</c>). 비우면 등록하지 않는다.</param>
    /// <param name="AIconName">SVG 아이콘 이름.</param>
    /// <returns>추가된 항목. 나머지 속성은 반환값에 이어서 설정하면 된다.</returns>
    /// <remarks>
    ///   주의: <see cref="TCommandItem.Apply"/> 는 부르지 않는다 — 로드/일괄 설정이 끝난 뒤
    ///   <see cref="TCommandList.ApplyAll"/> 이 한 번에 등록하는 흐름을 깨지 않기 위해서다.
    ///   런타임에 즉시 살리려면 반환된 항목의 <c>Apply</c> 를 직접 부른다.
    /// </remarks>
    function  Add(const ACommandName, ACaption: string; AOnExecute: TNotifyEvent = nil;
      const AShortcut: string = ''; const AIconName: string = ''): TCommandItem; overload;
    /// <summary>이름으로 항목을 찾습니다. 없으면 nil.</summary>
    function  Find(const AName: string): TCommandItem;

    /// <summary>인덱스로 명령에 접근합니다.</summary>
    property Items[AIndex: Integer]: TCommandItem read GetItem write SetItem; default;
  end;

  /// <summary>명령을 등록할 스코프.</summary>
  TCommandScopeKind = (
    /// <summary>Owner 사슬에서 찾은 폼 스코프(없으면 전역).</summary>
    cskForm,
    /// <summary>전역 스코프.</summary>
    cskGlobal
  );

  /// <summary>
  ///   디자이너에 놓는 명령 목록. <c>TActionList</c> 자리를 대신합니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TCommandList = class(TComponent)
  private
    FItems: TCommandItems;
    FScope: TCommandScopeKind;
    FRegistered: TStringList;   { 우리가 <b>만든</b> 명령 — 해제할 때 매니저에서 지운다 }
    { 주의: 우리가 <b>핸들러를 심은</b> 명령. FRegistered 의 상위집합이다.
      명령이 이미 있으면(남이 만들었으면) 그것을 지울 수는 없지만, 거기에 심은
      OnExecute/OnUpdate 는 <b>항목을 캡처</b>하므로 반드시 걷어야 한다 — 안 걷으면
      항목이 해제된 뒤 유휴마다 그 클로저가 불려 해제된 메모리를 읽는다. }
    FHooked: TStringList;
    { 주의: <b>등록에 실제로 쓴 매니저</b>. 해제할 때 사슬을 다시 타면 안 되기 때문이다.
      <c>TComponent.DestroyComponents</c> 는 자식을 해제하기 <b>전에</b> <c>Remove</c> 로
      <c>FOwner</c> 를 nil 로 만든다 — 그래서 우리 소멸자가 도는 시점엔 <c>Owner</c> 가
      이미 없고, <see cref="TargetManager"/> 의 사슬 탐색이 한 번도 돌지 못해 <b>전역</b>
      매니저로 폴백한다. 등록은 폼 스코프에, 해제는 전역에서 시도하니 찾지 못한다.
      주의: 쓰기 전에 <see cref="Vcl.CommandManager.TCommandManager.IsAlive"/> 로 살아 있는지 묻는다 —
      매니저는 <c>TComponent</c> 가 아니라 해제 통지를 받을 수 없다. }
    FUsedManager: TCommandManager;
    procedure SetItems(const AValue: TCommandItems);
    procedure SetScope(AValue: TCommandScopeKind);
    function  IsItemsStored: Boolean;
  protected
    /// <summary>항목이 심어 둔 명령을 매니저에서 걷는다(항목이 사라질 때).</summary>
    /// <param name="AItem">사라지는 항목.</param>
    /// <summary>명령에 심어 둔 핸들러를 걷는다(명령 자체는 남긴다).</summary>
    /// <summary>해제할 때 쓸 매니저 — 등록에 쓴 것을 우선한다(사슬을 다시 타지 않는다).</summary>
    function  EffectiveManager: TCommandManager;
    procedure UnhookCommand(const AName: string);
    procedure UnregisterItem(AItem: TCommandItem); virtual;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   등록 대상 매니저를 돌려줍니다.
    /// </summary>
    /// <remarks>
    ///   <c>cskForm</c> 이면 Owner 사슬에서 가장 가까운 <c>ICommandScope</c> 를 찾고,
    ///   없으면 전역으로 폴백합니다.
    /// </remarks>
    function  TargetManager: TCommandManager;

    /// <summary>모든 항목을 명령으로 등록·갱신합니다.</summary>
    procedure ApplyAll;

    /// <summary>이름으로 명령을 실행합니다(없으면 아무 일도 하지 않습니다).</summary>
    procedure Execute(const AName: string);
  published
    /// <summary>명령 목록.</summary>
    property Items: TCommandItems read FItems write SetItems stored IsItemsStored;
    /// <summary>등록할 스코프. 기본 <c>cskForm</c>.</summary>
    property Scope: TCommandScopeKind read FScope write SetScope default cskForm;
  end;

implementation

{$REGION 'TCommandItem'}

constructor TCommandItem.Create(ACollection: TCollection);
begin
  inherited;

  FEnabled := True;
  FVisible := True;
  FChecked := False;
  FGroupIndex := 0;
end;

function TCommandItem.GetList: TCommandList;
begin
  Result := nil;

  if Assigned(Collection) and (Collection.Owner is TCommandList) then
  begin
    Result := TCommandList(Collection.Owner);
  end;
end;

function TCommandItem.GetDisplayName: string;
begin
  if FCommandName <> '' then
  begin
    Exit(FCommandName);
  end;

  Result := inherited GetDisplayName;
end;

function TCommandItem.Command: TCommand;
begin
  Result := nil;

  var LList := GetList;
  if not Assigned(LList) or (FCommandName = '') then
  begin
    Exit;
  end;

  var LMgr := LList.TargetManager;
  if not Assigned(LMgr) then
  begin
    Exit;
  end;

  Result := LMgr.Get(FCommandName);
end;

procedure TCommandItem.Apply;
begin
  var LList := GetList;
  if not Assigned(LList) or (FCommandName = '') then
  begin
    Exit;
  end;

  { 주의: 디자인타임에는 등록하지 않는다 — IDE 안에서 명령 사전을 오염시키지 않기 위해서다.
    디자이너는 값만 저장하고, 실제 등록은 실행 시 Loaded 에서 한다. }
  if csDesigning in LList.ComponentState then
  begin
    Exit;
  end;

  { 주의: 폼을 읽는 동안에는 등록하지 않는다 — .dfm 은 선언 차례로 읽어 CommandName 이 Shortcut 보다 먼저 온다. 그때 등록하면
    단축키 없이 명령이 만들어지고, 뒤에 들어온 단축키는 이미 있는 명령이라 반영되지 않는다(Ctrl+S 가 듣지 않았다).
    다 읽은 뒤 Loaded 가 ApplyAll 로 한 번 등록한다. }
  if csLoading in LList.ComponentState then
  begin
    Exit;
  end;

  var LMgr := LList.TargetManager;
  if not Assigned(LMgr) then
  begin
    Exit;
  end;

  var LCmd := LMgr.Get(FCommandName);
  if not Assigned(LCmd) then
  begin
    { Add 는 중복이면 기존 것을 돌려주므로 그대로 이어서 설정한다. }
    LCmd := LMgr.Add(FCommandName, FShortcut, FIconName, nil, FShortcut <> '');

    if LList.FRegistered.IndexOf(FCommandName) < 0 then
    begin
      LList.FRegistered.Add(FCommandName);
    end;
  end;

  if not Assigned(LCmd) then
  begin
    Exit;
  end;

  { 주의: <b>여기부터 이 항목을 캡처한 클로저를 심는다</b> — 그러니 이 명령은 우리가 만든
    것이 아니더라도 <b>걷을 대상</b>으로 기록해야 한다. FRegistered(우리가 만든 것)만
    기록하면 이미 있던 명령에 심은 클로저가 <b>아무도 걷지 않은 채 남아</b>, 항목이
    해제된 뒤 유휴마다 불려 해제된 메모리를 읽는다. }
  if LList.FHooked.IndexOf(FCommandName) < 0 then
  begin
    LList.FHooked.Add(FCommandName);
  end;

  { 주의: 소멸자에서 사슬을 다시 탈 수 없으므로(Owner 가 이미 nil) 지금 기억해 둔다. }
  LList.FUsedManager := LMgr;

  { 캡션은 비워 두면 명령이 언어 리소스에서 가져온 값을 유지한다 — 디자이너에서
    적은 값이 있을 때만 덮어쓴다. }
  if FCaption <> '' then
  begin
    LCmd.Caption := FCaption;
  end;

  if FHint <> '' then
  begin
    LCmd.Hint := FHint;
  end;

  if FDescription <> '' then
  begin
    LCmd.Description := FDescription;
  end;

  if FIconName <> '' then
  begin
    LCmd.IconName := FIconName;
  end;

  { 캡션과 같은 규칙 — 비워 두면 명령이 이미 들고 있던 값을 지킨다. }
  if FCategory <> '' then
  begin
    LCmd.Category := FCategory;
  end;

  if FDisabledHint <> '' then
  begin
    LCmd.DisabledHint := FDisabledHint;
  end;

  if FSecondaryShortcuts <> '' then
  begin
    LCmd.SecondaryShortcuts := FSecondaryShortcuts;
  end;

  LCmd.Enabled := FEnabled;
  LCmd.Visible := FVisible;
  LCmd.Checked := FChecked;
  LCmd.GroupIndex := FGroupIndex;
  LCmd.Tag := FTag;

  { 주의: 이벤트는 매번 다시 감싼다 — 디자이너가 핸들러를 바꿔 달았을 수 있다.
    Self 를 캡처하므로 이 항목이 사라지면 명령도 지워야 한다(TCommandList.Destroy). }
  var LItem := Self;
  LCmd.OnExecute :=
    procedure
    begin
      if Assigned(LItem.FOnExecute) then
      begin
        LItem.FOnExecute(LItem);
      end;
    end;

  { 주의: 핸들러가 <c>Enabled</c>·<c>Checked</c> 를 바꾸면 <b>항목에도 되돌려 적는다</b> —
    안 그러면 다음 <c>Apply</c> 가 디자이너에 저장된 옛 값으로 덮어써, 유휴마다
    켜졌다 꺼졌다 한다. }
  LCmd.OnUpdate :=
    procedure(ACmd: TCommand)
    begin
      if not Assigned(LItem.FOnUpdate) then
      begin
        Exit;
      end;

      LItem.FOnUpdate(LItem);

      ACmd.Enabled := LItem.FEnabled;
      ACmd.Visible := LItem.FVisible;
      ACmd.Checked := LItem.FChecked;
    end;
end;

procedure TCommandItem.Assign(ASource: TPersistent);
begin
  if ASource is TCommandItem then
  begin
    var LSrc := TCommandItem(ASource);
    FCommandName := LSrc.FCommandName;
    FCaption := LSrc.FCaption;
    FCategory := LSrc.FCategory;
    FHint := LSrc.FHint;
    FDescription := LSrc.FDescription;
    FDisabledHint := LSrc.FDisabledHint;
    FIconName := LSrc.FIconName;
    FShortcut := LSrc.FShortcut;
    FSecondaryShortcuts := LSrc.FSecondaryShortcuts;
    FEnabled := LSrc.FEnabled;
    FVisible := LSrc.FVisible;
    FChecked := LSrc.FChecked;
    FGroupIndex := LSrc.FGroupIndex;
    FTag := LSrc.FTag;
    FOnExecute := LSrc.FOnExecute;
    FOnUpdate := LSrc.FOnUpdate;
    Changed(False);

    Exit;
  end;

  inherited;
end;

procedure TCommandItem.SetCommandName(const AValue: string);
begin
  if FCommandName = AValue then
  begin
    Exit;
  end;

  FCommandName := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetCaption(const AValue: string);
begin
  if FCaption = AValue then
  begin
    Exit;
  end;

  FCaption := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetCategory(const AValue: string);
begin
  if FCategory = AValue then
  begin
    Exit;
  end;

  FCategory := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetDisabledHint(const AValue: string);
begin
  if FDisabledHint = AValue then
  begin
    Exit;
  end;

  FDisabledHint := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetGroupIndex(AValue: Integer);
begin
  if FGroupIndex = AValue then
  begin
    Exit;
  end;

  FGroupIndex := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetSecondaryShortcuts(const AValue: string);
begin
  if FSecondaryShortcuts = AValue then
  begin
    Exit;
  end;

  FSecondaryShortcuts := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetHint(const AValue: string);
begin
  if FHint = AValue then
  begin
    Exit;
  end;

  FHint := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetDescription(const AValue: string);
begin
  if FDescription = AValue then
  begin
    Exit;
  end;

  FDescription := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetIconName(const AValue: string);
begin
  if FIconName = AValue then
  begin
    Exit;
  end;

  FIconName := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetShortcut(const AValue: string);
begin
  if FShortcut = AValue then
  begin
    Exit;
  end;

  FShortcut := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then
  begin
    Exit;
  end;

  FEnabled := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;
  Apply;
  Changed(False);
end;

procedure TCommandItem.SetChecked(AValue: Boolean);
begin
  if FChecked = AValue then
  begin
    Exit;
  end;

  FChecked := AValue;
  Apply;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TCommandItems'}

function TCommandItems.Add: TCommandItem;
begin
  Result := TCommandItem(inherited Add);
end;

function TCommandItems.Add(const ACommandName, ACaption: string; AOnExecute: TNotifyEvent;
  const AShortcut, AIconName: string): TCommandItem;
begin
  Result := Add;
  { 주의: CommandName 을 <b>맨 나중에</b> 넣는다 — 그 순간 명령이 등록되므로, 앞서 넣으면 단축키·아이콘 없이 만들어진다. }
  Result.Caption := ACaption;
  Result.OnExecute := AOnExecute;
  Result.Shortcut := AShortcut;
  Result.IconName := AIconName;
  Result.CommandName := ACommandName;
end;

function TCommandItems.Find(const AName: string): TCommandItem;
begin
  Result := nil;

  for var I := 0 to Count - 1 do
  begin
    if SameText(Items[I].CommandName, AName) then
    begin
      Exit(Items[I]);
    end;
  end;
end;

procedure TCommandItems.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { RTL 은 삭제 경로로 cnExtracting 을, 소유 해제에서 cnDeleting 을 보내므로 둘 다 본다. }
  if AAction in [cnDeleting, cnExtracting] then
  begin
    var LOwner := GetOwner;
    if LOwner is TCommandList then
    begin
      TCommandList(LOwner).UnregisterItem(TCommandItem(AItem));
    end;
  end;

  inherited Notify(AItem, AAction);
end;

function TCommandItems.GetItem(AIndex: Integer): TCommandItem;
begin
  Result := TCommandItem(inherited Items[AIndex]);
end;

procedure TCommandItems.SetItem(AIndex: Integer; const AValue: TCommandItem);
begin
  inherited Items[AIndex] := AValue;
end;

{$ENDREGION}

{$REGION 'TCommandList'}

function TCommandList.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

constructor TCommandList.Create(AOwner: TComponent);
begin
  inherited;

  FItems := TCommandItems.Create(Self, TCommandItem);
  FRegistered := TStringList.Create;
  FHooked := TStringList.Create;
  FScope := cskForm;
end;

function TCommandList.EffectiveManager: TCommandManager;
begin
  { 주의: 등록에 쓴 매니저를 우선한다. 소멸자에서는 Owner 가 이미 nil 이라(위 FUsedManager
    주석 참조) TargetManager 가 전역으로 폴백해 엉뚱한 곳에서 명령을 찾는다. }
  if Assigned(FUsedManager) then
  begin
    Result := FUsedManager;
    Exit;
  end;

  Result := TargetManager;
end;

procedure TCommandList.UnhookCommand(const AName: string);
begin
  if AName = '' then
  begin
    Exit;
  end;

  var LMgr := EffectiveManager;
  if not Assigned(LMgr) then
  begin
    Exit;
  end;

  var LCmd := LMgr.Get(AName);
  if not Assigned(LCmd) then
  begin
    Exit;
  end;

  { 주의: 핸들러만 걷는다 — 명령 자체는 남의 것일 수 있다. 클로저가 이 목록의 항목을
    캡처하고 있으므로, 항목보다 오래 살면 해제된 메모리를 읽는다. }
  LCmd.OnExecute := nil;
  LCmd.OnUpdate := nil;
end;

procedure TCommandList.UnregisterItem(AItem: TCommandItem);
begin
  if not Assigned(AItem) or (AItem.CommandName = '') then
  begin
    Exit;
  end;

  { 주의: 우리가 <b>심은</b> 것은 만들었든 아니든 걷는다. 여기가 빠져 있어서, 이미 있던
    명령에 심은 클로저가 항목보다 오래 살아남았다. }
  if Assigned(FHooked) then
  begin
    var LHook := FHooked.IndexOf(AItem.CommandName);
    if LHook >= 0 then
    begin
      UnhookCommand(AItem.CommandName);
      FHooked.Delete(LHook);
    end;
  end;

  if not Assigned(FRegistered) then
  begin
    Exit;
  end;

  var LIndex := FRegistered.IndexOf(AItem.CommandName);
  if LIndex < 0 then
  begin
    { 우리가 만든 것이 아니면 지우지 않는다 — 남이 만든 명령을 없애면 안 된다.
      (핸들러는 위에서 이미 걷었다.) }
    Exit;
  end;

  var LMgr := EffectiveManager;
  if Assigned(LMgr) then
  begin
    LMgr.Remove(AItem.CommandName);
  end;

  FRegistered.Delete(LIndex);
end;

destructor TCommandList.Destroy;
begin
  { 주의: <b>심은 것을 먼저 걷는다</b> — 순서가 중요하다. 아래에서 우리가 만든 명령은
    통째로 지우지만, <b>이미 있던 명령에 심은 핸들러</b>는 그 명령이 살아남으므로
    여기서 걷지 않으면 항목보다 오래 산다. 그 클로저가 항목을 캡처하고 있어, 유휴마다
    해제된 메모리를 읽는다. }
  if Assigned(FHooked) then
  begin
    for var I := 0 to FHooked.Count - 1 do
    begin
      UnhookCommand(FHooked[I]);
    end;
  end;

  { 우리가 만든 명령은 지운다. 남의 것은 위에서 핸들러만 걷고 그대로 둔다. }
  var LMgr := EffectiveManager;
  if Assigned(LMgr) and Assigned(FRegistered) then
  begin
    for var I := 0 to FRegistered.Count - 1 do
    begin
      LMgr.Remove(FRegistered[I]);
    end;
  end;

  FreeAndNil(FHooked);
  FreeAndNil(FRegistered);
  FreeAndNil(FItems);

  inherited;
end;

procedure TCommandList.Loaded;
begin
  inherited;

  { .dfm 로드가 끝난 뒤에야 Owner 사슬이 완성된다 — 스코프 해석은 여기서 한다. }
  ApplyAll;
end;

function TCommandList.TargetManager: TCommandManager;
begin
  if FScope = cskGlobal then
  begin
    Exit(TCommandManager.Instance);
  end;

  { Owner 사슬에서 가장 가까운 스코프를 찾는다. }
  var LOwner: TComponent := Owner;
  while Assigned(LOwner) do
  begin
    var LScope: ICommandScope;
    if Supports(LOwner, ICommandScope, LScope) then
    begin
      var LMgr := LScope.CommandScope;
      if Assigned(LMgr) then
      begin
        Exit(LMgr);
      end;
    end;

    LOwner := LOwner.Owner;
  end;

  Result := TCommandManager.Instance;
end;

procedure TCommandList.ApplyAll;
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Apply;
  end;
end;

procedure TCommandList.Execute(const AName: string);
begin
  var LMgr := TargetManager;
  if not Assigned(LMgr) then
  begin
    Exit;
  end;

  LMgr.Execute(AName);
end;

procedure TCommandList.SetItems(const AValue: TCommandItems);
begin
  FItems.Assign(AValue);
end;

procedure TCommandList.SetScope(AValue: TCommandScopeKind);
begin
  if FScope = AValue then
  begin
    Exit;
  end;

  FScope := AValue;
  ApplyAll;
end;

{$ENDREGION}

end.
