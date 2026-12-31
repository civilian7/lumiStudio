/// <summary>
///   Non-visual component that defines commands in the designer. Place it where you would place a <c>TActionList</c>.
/// </summary>
/// <remarks>
///   <para>Until now commands could only be made in code (<c>NewCommand('file.save')...</c>).
///   <c>TCommandAction</c> only links to an existing command, so someone using only the designer still had to open the
///   code. This component fills that hole: put it on a form and add items to the collection, and those are the
///   commands; toolbars and menus just write <c>CommandName</c>.</para>
///
///   <para>Warning: the target scope of registration is decided by <see cref="TCommandList.Scope"/>. The default is
///   <c>cskForm</c>: it finds the nearest <c>ICommandScope</c> in the Owner chain (usually <c>TForm</c>) and puts
///   them there. If there is no form it falls back to global.</para>
///
///   <para>Warning: lifetime: when this component goes away, the commands it registered are removed too. Otherwise the
///   manager would keep holding events of items already freed.</para>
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
  ///   Collection item that describes one command in the designer.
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

    /// <summary>The command this item registered (nil before registration).</summary>
    function  Command: TCommand;

    /// <summary>Makes this item into a command and pushes the properties into it.</summary>
    procedure Apply;
  published
    /// <summary>Command name. A dotted namespace is recommended (<c>file.save</c>).</summary>
    property CommandName: string read FCommandName write SetCommandName;
    /// <summary>Display caption.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Category. The shortcut settings screen and command palette group by this.
    /// </summary>
    /// <remarks>
    ///   Warning: left empty, they form one "uncategorized" lump in <c>TKeymapEditor</c>: once there are more than
    ///   ten commands, that screen is useless.
    /// </remarks>
    property Category: string read FCategory write SetCategory;
    /// <summary>Tooltip body.</summary>
    property Hint: string read FHint write SetHint;
    /// <summary>Detailed description below the tooltip separator.</summary>
    property Description: string read FDescription write SetDescription;
    /// <summary>SVG icon name.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Shortcut string (for example <c>Ctrl+S</c>). If empty, none is registered.</summary>
    property Shortcut: string read FShortcut write SetShortcut;
    /// <summary>
    ///   Secondary shortcuts, separated by commas (for example <c>Ctrl+Ins, Shift+Del</c>).
    /// </summary>
    property SecondaryShortcuts: string read FSecondaryShortcuts write SetSecondaryShortcuts;
    /// <summary>Whether enabled.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   One line saying why it cannot be used. Shown in the tooltip and to screen readers only when disabled.
    /// </summary>
    /// <remarks>
    ///   Warning: a grey button with an unknown reason is a common failure. One line such as "Select a row first"
    ///   answers right there.
    /// </remarks>
    property DisabledHint: string read FDisabledHint write SetDisabledHint;
    /// <summary>Whether it is visible. If False, the linked toolbar and menu items disappear.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>Checked state (toggle command).</summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary>
    ///   Radio group number. If not 0, only one of those with the same number is checked.
    /// </summary>
    property GroupIndex: Integer read FGroupIndex write SetGroupIndex default 0;
    /// <summary>User value.</summary>
    property Tag: NativeInt read FTag write FTag default 0;

    /// <summary>Execution body. Double-clicking in the designer creates the handler.</summary>
    property OnExecute: TNotifyEvent read FOnExecute write FOnExecute;
    /// <summary>
    ///   Called when updating the state: change <c>Enabled</c>/<c>Checked</c> here.
    /// </summary>
    /// <remarks>
    ///   Warning: this is the only way in the designer to turn things on and off by situation. It is the counterpart
    ///   of the code's <c>EnabledPredicate</c> and <c>TCommandManager</c> calls it at idle time; without it the most
    ///   common requirements such as "enabled only when there is a selection" go straight down to code.
    ///   <para>Do not do slow work here: it runs at every idle.</para>
    /// </remarks>
    property OnUpdate: TNotifyEvent read FOnUpdate write FOnUpdate;
  end;

  /// <summary>Collection of command items.</summary>
  TCommandItems = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TCommandItem;
    procedure SetItem(AIndex: Integer; const AValue: TCommandItem);
  protected
    /// <summary>Removes the command an item planted before the item goes away.</summary>
    /// <remarks>
    ///   Warning: in <c>Apply</c> an item plants into the command manager closures that capture itself.
    ///   When the whole list is destroyed <c>TCommandList.Destroy</c> removed them, but deleting a single item had
    ///   nobody removing them, so closures capturing the freed item stayed in the command: the moment that command
    ///   ran, freed memory was read.
    ///   <para>The destructor comment described the danger exactly, but only per-item deletion was missing.</para>
    /// </remarks>
    /// <param name="AItem">Item going away.</param>
    /// <param name="AAction">Action. Only the removal kinds are looked at.</param>
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  public
    /// <summary>Adds an empty item.</summary>
    function  Add: TCommandItem; overload;
    /// <summary>
    ///   Defines a command in one line and adds it: used when assembling a command set in code.
    /// </summary>
    /// <param name="ACommandName">Command name. A dotted namespace is recommended (<c>file.save</c>).</param>
    /// <param name="ACaption">Display caption.</param>
    /// <param name="AOnExecute">Execution body. If nil, attach it later.</param>
    /// <param name="AShortcut">Shortcut string (for example <c>Ctrl+S</c>). If empty, none is registered.</param>
    /// <param name="AIconName">SVG icon name.</param>
    /// <returns>The added item. Set the remaining properties on the return value.</returns>
    /// <remarks>
    ///   Warning: <see cref="TCommandItem.Apply"/> is not called, so as not to break the flow where
    ///   <see cref="TCommandList.ApplyAll"/> registers everything at once after loading or bulk setup is done.
    ///   To bring it to life immediately at runtime, call <c>Apply</c> of the returned item yourself.
    /// </remarks>
    function  Add(const ACommandName, ACaption: string; AOnExecute: TNotifyEvent = nil;
      const AShortcut: string = ''; const AIconName: string = ''): TCommandItem; overload;
    /// <summary>Finds an item by name. nil if none.</summary>
    function  Find(const AName: string): TCommandItem;

    /// <summary>Accesses a command by index.</summary>
    property Items[AIndex: Integer]: TCommandItem read GetItem write SetItem; default;
  end;

  /// <summary>Scope to register commands in.</summary>
  TCommandScopeKind = (
    /// <summary>Form scope found in the Owner chain (global if none).</summary>
    cskForm,
    /// <summary>Global scope.</summary>
    cskGlobal
  );

  /// <summary>
  ///   List of commands placed in the designer. Takes the place of <c>TActionList</c>.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TCommandList = class(TComponent)
  private
    FItems: TCommandItems;
    FScope: TCommandScopeKind;
    FRegistered: TStringList;   { Commands we created: removed from the manager when freeing }
    { Warning: commands into which we planted handlers. A superset of FRegistered.
      If a command already exists (someone else made it), we cannot delete it, but the OnExecute/OnUpdate planted in it
      capture the item, so they must be removed: otherwise after the item is freed the closure is called at every
      idle and reads freed memory. }
    FHooked: TStringList;
    { Warning: the manager actually used for registration. The chain must not be walked again when freeing.
      <c>TComponent.DestroyComponents</c> makes <c>FOwner</c> nil with <c>Remove</c> before freeing a child, so by the
      time our destructor runs <c>Owner</c> is already gone, and the chain search of <see cref="TargetManager"/> does
      not run even once and falls back to the global manager. Registration was in the form scope and removal is tried
      in the global one, so it is not found.
      Warning: before using it, ask with <see cref="Vcl.CommandManager.TCommandManager.IsAlive"/> whether it is alive:
      the manager is not a <c>TComponent</c> and cannot receive a free notification. }
    FUsedManager: TCommandManager;
    procedure SetItems(const AValue: TCommandItems);
    procedure SetScope(AValue: TCommandScopeKind);
    function  IsItemsStored: Boolean;
  protected
    /// <summary>Manager to use when freeing: the one used for registration comes first (the chain is not walked
    /// again).</summary>
    function  EffectiveManager: TCommandManager;
    /// <summary>Removes the handlers planted in a command (the command itself stays).</summary>
    procedure UnhookCommand(const AName: string);
    /// <summary>Removes from the manager the command an item planted (when the item goes away).</summary>
    /// <param name="AItem">Item going away.</param>
    procedure UnregisterItem(AItem: TCommandItem); virtual;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Returns the manager to register in.
    /// </summary>
    /// <remarks>
    ///   With <c>cskForm</c> it looks for the nearest <c>ICommandScope</c> in the Owner chain and falls back to global
    ///   if there is none.
    /// </remarks>
    function  TargetManager: TCommandManager;

    /// <summary>Registers or updates all items as commands.</summary>
    procedure ApplyAll;

    /// <summary>Runs a command by name (does nothing if there is none).</summary>
    procedure Execute(const AName: string);
  published
    /// <summary>List of commands.</summary>
    property Items: TCommandItems read FItems write SetItems stored IsItemsStored;
    /// <summary>Scope to register in. The default is <c>cskForm</c>.</summary>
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
