/// <summary>
///   Unified command system. Shared by menus, toolbars and shortcuts.
/// </summary>
unit Vcl.CommandManager;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Actions,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Messages,   { TWMKey: global shortcut hook signature }
  Vcl.ActionList,
  Vcl.ActnList,
  Vcl.WinControls,      { KeyDataToShiftState }
  Vcl.WinForms,
  Vcl.ShortCuts,
  System.Async,   { ICancellationToken, IAliveToken, TAsync.Run: long-running commands }
  Vcl.ControlEvents,  { TNotifyProc: execution body that receives the caller }
  System.Lang,
  System.Link,
  System.Value,   { IValue: commands with parameters }
  System.Log,
  export Vcl.Commands;   { TCommand: whoever uses the manager sees the command too }
{$ENDREGION}

type
  TCommandManager = class;

  /// <summary>
  ///   A container (mainly a form) with its own command scope. Actions walk up the Owner chain to find this interface
  ///   and resolve per-form commands first.
  /// </summary>
  /// <remarks>
  ///   Warning: scope rule: per-form first, then global fallback.
  ///   If the same name is in both, the per-form one wins, because a screen must be able to override an app-wide
  ///   command its own way. If it is not in the per-form one, it is looked up globally
  ///   (<see cref="TCommandManager.Instance"/>).
  ///   <para>This interface is placed here (Vcl.CommandManager) to prevent a circular reference: Vcl.Forms uses
  ///   Vcl.CommandManager, so a reference in the other direction cannot be made.</para>
  /// </remarks>
  ICommandScope = interface
    ['{7B2A1C64-9E3D-4F58-8A11-5C0D2E7F4B93}']
    /// <summary>Command manager this scope holds.</summary>
    function CommandScope: TCommandManager;
  end;

  /// <summary>
  ///   Command registry. TForm owns it.
  /// </summary>
  TCommandManager = class(TCustomCommandManager)
  strict private
    class var FInstance: TCommandManager;
    class var FManagers: TList<TCommandManager>;
    class var FPrevIdle: TIdleEvent;
    class var FIdleHooked: Boolean;
    class var FLastUpdate: UInt64;
    class var FPrevShortCut: TShortCutEvent;
    class var FShortCutHooked: Boolean;
    { Warning: <c>TIdleEvent</c> is <c>of object</c>, so a class method cannot be assigned.
      A small helper is kept to hand out an instance method. }
    class var FHook: TObject;

    /// <summary>Sets the idle hook (ignored if already set). Not set at design time.</summary>
    class procedure HookIdle; static;
    /// <summary>Removes the idle hook and restores the previous handler.</summary>
    class procedure UnhookIdle; static;
    /// <summary>
    ///   Sets the <c>Application.OnShortCut</c> hook: shortcuts of global scope commands are dispatched directly here.
    /// </summary>
    /// <remarks>
    ///   Warning: the VCL scans only the ActionLists of the active form (those the form owns and that form's commands,
    ///   <c>ActionShortCut</c>). The ActionList of the global scope belongs to no form and is not included there.
    /// </remarks>
    class procedure HookShortCut; static;
    /// <summary>Removes the shortcut hook and restores the previous handler.</summary>
    class procedure UnhookShortCut; static;
    class constructor Create;
    class destructor Destroy;
  private
    FActionList: TActionList;
    FOwner: TComponent;
    /// <summary>Matches the command's shortcut action to the current shortcut: created if there is none (there was no
/// key at registration).</summary>
    procedure SyncShim(ACommand: TCommand);
  public
    constructor Create(AOwner: TComponent);
    destructor Destroy; override;

    /// <summary>
    ///   Removes a registered command. Does nothing if there is none.
    /// </summary>
    procedure Remove(const AName: string);

    /// <summary>
    ///   Registers a command.
    /// </summary>
    /// <param name="AName">
    ///   Unique name (for example 'cmd.undo')
    /// </param>
    /// <param name="AShortcut">
    ///   Shortcut string (none if an empty string)
    /// </param>
    /// <param name="AIconName">
    ///   SVG icon name (none if an empty string)
    /// </param>
    /// <param name="AOnExecute">
    ///   Execution handler
    /// </param>
    /// <param name="ARegisterHotkey">
    ///   If True, the hotkey is registered in the ActionList (default True)
    /// </param>
    /// <returns>
    ///   Created command
    /// </returns>
    function Add(const AName, AShortcut, AIconName: string; AOnExecute: TProc; ARegisterHotkey: Boolean = True): TCommand;

    /// <summary>
    ///   Returns all registered command names (independent of registration order, sorted by name).
    /// </summary>
    /// <returns>Array of command names. An empty array if there is none.</returns>
    /// <remarks>
    ///   Warning: it is for those who do not know the names. <see cref="Get"/> and <see cref="Execute"/> need the name,
    ///   so there was no way to ask "what can be done on this screen": the command palette, shortcut settings and
    ///   voice command list all need it.
    ///   <para>It is returned sorted by name. Dictionary order can differ per run, so showing it as it is would make
    ///   the list jitter.</para>
    /// </remarks>
    function Names: TArray<string>;

    /// <summary>Finds every place where two or more hold the same shortcut.</summary>
    /// <remarks>
    ///   Warning: when shortcuts overlap, only one silently takes effect, and which wins depends on registration
    ///   order, so in the app it looks like "a key that sometimes does not work". Calling this once right after
    ///   startup or after changing the keymap and logging it exposes it right there.
    /// </remarks>
    /// <returns>Array of strings of the form <c>shortcut: commandA / commandB</c>. An empty array if none.</returns>
    function Conflicts: TArray<string>;

    /// <summary>Actually registers the secondary shortcuts (so they behave like the primary one).</summary>
    /// <remarks>
    ///   Warning: just writing them in <see cref="TCommand.SecondaryShortcuts"/> does not make them work: shortcuts are
    ///   delivered only if carried in a VCL action list, so each key must be registered one by one.
    ///   Safe to call twice (already registered ones are skipped).
    /// </remarks>
    /// <param name="AName">Command name.</param>
    /// <returns>Number of secondary shortcuts newly registered.</returns>
    function RegisterSecondary(const AName: string): Integer;

    /// <summary>Saves the shortcut the user changed and applies it at once.</summary>
    /// <remarks>
    ///   Warning: it stays in the <c>keybindings</c> section of the settings, so it survives to the next run
    ///   (the <c>custom</c> path of <see cref="ApplyKeymap"/> reads it).
    ///   <para>Passing an empty string removes the override and returns to the command's default shortcut; to tell
    ///   removing apart from "no shortcut", pass <c>'none'</c>.</para>
    ///   <para>Conflicts are not blocked but reported (<see cref="Conflicts"/>): what to discard is for the settings
    ///   screen to ask the user.</para>
    /// </remarks>
    /// <param name="AName">Command name.</param>
    /// <param name="AShortcut">New shortcut (for example <c>Ctrl+Shift+S</c>). An empty string removes the override.
    ///   </param>
    /// <returns>True if a command of that name exists and it was applied.</returns>
    function SetUserShortcut(const AName, AShortcut: string): Boolean;
    /// <summary>Removes all shortcuts the user changed and returns to the default keymap.</summary>
    /// <param name="AKeymapName">Base keymap to return to. If empty, <c>default</c>.</param>
    procedure ResetUserShortcuts(const AKeymapName: string = '');
    /// <summary>Whether that command's shortcut was changed by the user.</summary>
    /// <param name="AName">Command name.</param>
    /// <returns>True if an override remains in the settings.</returns>
    function IsUserShortcut(const AName: string): Boolean;

    /// <summary>
    ///   Applies a keymap preset. Replaces the shortcuts that correspond to the command names.
    /// </summary>
    /// <param name="AKeymapName">
    ///   Keymap name (default, borland, visualstudio, eclipse, vscode)
    /// </param>
    procedure ApplyKeymap(const AKeymapName: string);


    /// <summary>
    ///   Number of registered commands
    /// </summary>
    function Count: Integer;

    /// <summary>
    ///   Runs a command by name.
    /// </summary>
    procedure Execute(const AName: string); overload;
    /// <summary>
    ///   Runs a command by name with parameters. Does nothing if there is no such name.
    /// </summary>
    /// <param name="AName">Command name.</param>
    /// <param name="AParam">Name-value parameters.</param>
    procedure Execute(const AName: string; const AParam: IValue); overload;

    /// <summary>
    ///   Finds a command by name.
    /// </summary>
    function Get(const AName: string): TCommand;

    /// <summary>
    ///   The global command scope. Created on first use.
    /// </summary>
    /// <remarks>
    ///   Warning: the per-form managers and the global one are completely separate. If <c>Create</c> overwrote it with
    ///   <c>FInstance := Self</c>, it would become the manager of the most recently created form: the toolbar of an
    ///   earlier form would look up the later form's command dictionary, and when the last platform form closed the
    ///   remaining toolbars would silently lose captions, icons and enabled state.
    /// </remarks>
    class function Instance: TCommandManager; static;

    /// <summary>Checks whether that manager is still alive.</summary>
    /// <param name="AManager">Manager to check (False if nil).</param>
    /// <returns>True if alive.</returns>
    /// <remarks>
    ///   Warning: <c>TCommandManager</c> is not a <c>TComponent</c>, so <c>FreeNotification</c> cannot be set. Code that
    ///   holds a manager reference and wants to use it at destruction time checks with this function first: live
    ///   managers are registered in <c>FManagers</c>.
    /// </remarks>
    class function IsAlive(AManager: TCommandManager): Boolean; static;

    /// <summary>Shortcut action list of AForm's commands. nil if that form has no manager.</summary>
    class function ActionListOf(AForm: TComponent): TCustomActionList; static;

    /// <summary>
    ///   Recalculates the command state of every live scope (called by the idle hook).
    /// </summary>
    class procedure UpdateAllScopes; static;

    /// <summary>Entry point the idle hook delegates to (internal).</summary>
    class procedure NotifyIdle(ASender: TObject; var ADone: Boolean); static;

    /// <summary>Entry point the shortcut hook delegates to (internal).</summary>
    class procedure NotifyShortCut(var AMsg: TWMKey; var AHandled: Boolean); static;

    /// <summary>
    ///   Finds the command bound to the given shortcut in this scope. nil if none.
    /// </summary>
    /// <param name="AShortCut">Shortcut to find.</param>
    /// <returns>The matching visible and enabled command. nil if none.</returns>
    /// <remarks>
    ///   Hidden (<c>Visible</c>=False) or disabled (<c>Enabled</c>=False) commands are skipped: what cannot be pressed
    ///   on screen must not work from the keyboard.
    /// </remarks>
    function FindByShortcut(AShortCut: TShortCut): TCommand;

    /// <summary>
    ///   Minimum interval (ms) of the idle update. The default is 50; with 0 it runs at every idle.
    /// </summary>
    /// <remarks>
    ///   The interval is there because predicates (<c>EnabledIf</c>) can be heavy. VCL actions run at every idle, but
    ///   here there can be hundreds of commands, so the same approach is a burden.
    /// </remarks>
    class var UpdateIntervalMs: Cardinal;

    /// <summary>
    ///   Reloads the Caption of every command in the current language.
    /// </summary>
    procedure RefreshCaptions;

    /// <summary>
    ///   Calls OnUpdate of every command.
    /// </summary>
    procedure UpdateAll;

  end;

  /// <summary>
  ///   An action bound to a command by name. Put it on the form designer and set only <c>CommandName</c>: it pulls
  ///   Caption, Hint, icon, shortcut, Enabled and Checked from the command, and running it runs the command.
  /// </summary>
  /// <remarks>
  ///   Warning: this is the last piece of "define one command and toolbar, menu, shortcut, palette and action all
  ///   follow". Until then there was no public path to link a command to an action, so designer users had to wire the
  ///   same function to an action again.
  ///   <para>The resolution order is per-form first, then global fallback (<see cref="ICommandScope"/>).</para>
  /// </remarks>
  TCommandAction = class(TCustomAction)
  private
    FCommandName: string;
    procedure SetCommandName(const AValue: string);
  protected
    /// <summary>Resolves the linked command. nil if none.</summary>
    function ResolveCommand: TCommand;
    /// <summary>Reflects the command's display properties (Caption/Hint/Icon/ShortCut) into the action.</summary>
    procedure PullFromCommand;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Finds the linked command and requests execution without parameters.</summary>
    /// <returns>True if the linked command was found (including a disabled command).</returns>
    function  Execute: Boolean; override;
    /// <summary>Recalculates the state of the linked command and reflects it into the action. If there is no command,
/// the action is disabled.</summary>
    /// <returns>Always True.</returns>
    function  Update: Boolean; override;
  published
    /// <summary>Name of the command to link. If empty, this action is always disabled.</summary>
    property CommandName: string read FCommandName write SetCommandName;
    property Caption;
    property Enabled;
    property Hint;
    property ImageIndex;
    property ShortCut;
    property Visible;
    property OnHint;
  end;

  /// <summary>
  ///   Builder that configures one command by chaining. It is a record, so there is nothing to free.
  /// </summary>
  /// <remarks>
  ///   The existing <c>Add(name, shortcut, icon, proc)</c> requires memorizing the argument order, and to add Caption,
  ///   Hint or an Enabled condition the return value had to be taken and assigned separately. The builder makes that
  ///   one statement.
  ///   <code>
  ///   NewCommand('file.save')
  ///     .Caption('Save').Icon('save').Shortcut('Ctrl+S')
  ///     .EnabledIf(function: Boolean begin Result := IsDirty; end)
  ///     .OnExecute(procedure begin DoSave; end);
  ///   </code>
  /// </remarks>
  TCommandBuilder = record
  private
    FCommand: TCommand;
  public
    /// <summary>Display caption.</summary>
    function Caption(const AValue: string): TCommandBuilder;
    /// <summary>Tooltip body.</summary>
    function Hint(const AValue: string): TCommandBuilder;
    /// <summary>Detailed description below the tooltip separator.</summary>
    function Description(const AValue: string): TCommandBuilder;
    /// <summary>SVG icon name.</summary>
    function Icon(const AValue: string): TCommandBuilder;
    /// <summary>Sets the radio group number (0 = not exclusive).</summary>
    /// <param name="AValue">Group number. Only one of those with the same number is on.</param>
    function Group(AValue: Integer): TCommandBuilder;
    /// <summary>Sets the command's primary shortcut string (for example <c>Ctrl+S</c>).</summary>
    /// <remarks>Warning: this call does not register or update the key in the manager's VCL action.</remarks>
    function Shortcut(const AValue: string): TCommandBuilder;
    /// <summary>Fixed enabled value.</summary>
    function Enabled(AValue: Boolean): TCommandBuilder;
    /// <summary>
    ///   Calculates whether it is enabled every time. Connected through <c>OnUpdate</c>, so actions and toolbars follow
    ///   automatically.
    /// </summary>
    function EnabledIf(APredicate: TFunc<Boolean>): TCommandBuilder;
    /// <summary>Fixed visible value.</summary>
    function Visible(AValue: Boolean): TCommandBuilder;
    /// <summary>Calculates whether it is visible every time (permissions and so on).</summary>
    function VisibleIf(APredicate: TFunc<Boolean>): TCommandBuilder;
    /// <summary>Execution body.</summary>
    function OnExecute(AProc: TProc): TCommandBuilder; overload;
    /// <summary>Sets an execution body that receives parameters (takes priority over the no-argument body).</summary>
    /// <param name="AProc">Execution body that receives parameters.</param>
    function OnExecute(AProc: TProc<IValue>): TCommandBuilder; overload;
    /// <summary>
    ///   Sets an execution body that receives the caller (takes priority over the no-argument body, after the
    ///   parameter body).
    /// </summary>
    /// <param name="AProc">Execution body that receives the caller: a toolbar item, menu item and so on is passed.
    ///   </param>
    function OnExecute(AProc: TNotifyProc): TCommandBuilder; overload;
    /// <summary>The configured command itself (when more setup is needed).</summary>
    function Command: TCommand;
  end;

/// <summary>
///   Creates the command in the global scope (if none) or gets it, and returns a builder.
/// </summary>
/// <param name="AName">Command name (a dotted namespace is recommended: <c>file.save</c>).</param>
/// <returns>Builder for chaining.</returns>
function NewCommand(const AName: string): TCommandBuilder; overload;

/// <summary>
///   Creates or gets the command in the specified scope (usually a form's <c>Commands</c>) and returns a builder.
/// </summary>
/// <param name="AManager">Target command manager. If nil, the global one is used.</param>
/// <param name="AName">Command name.</param>
/// <returns>Builder for chaining.</returns>
function NewCommand(AManager: TCommandManager; const AName: string): TCommandBuilder; overload;

/// <summary>
///   Links one link command to a platform command. Requests from remote or script go through the same command as a UI
///   button.
/// </summary>
/// <remarks>
///   Warning: the bridge is placed here (controls) rather than in <c>System.Link</c> (core) because of the dependency
///   direction. controls → core already exists, but the reverse cannot be made. So a function that plugs controls'
///   commands into core's dispatcher is kept on the controls side.
///   <para>The execution result is reported through <c>ALink.Handled</c>: if there is no command it stays False, so
///   the caller can tell "not handled".</para>
///   <code>
///   MapLinkToCommand(Dispatcher, 'Save', 'file.save');
///   </code>
/// </remarks>
/// <param name="ADispatcher">Target dispatcher (usually a form's <c>Dispatcher</c>).</param>
/// <param name="ALinkCommand">Command name coming from the link.</param>
/// <param name="ACommandName">platform command name to run. If empty, the same name as <c>ALinkCommand</c> is used.</param>
/// <param name="AScope">Scope to look for the command in. Global if nil.</param>
procedure MapLinkToCommand(ADispatcher: TLinkDispatcher;
  const ALinkCommand: string; const ACommandName: string = '';
  AScope: TCommandManager = nil);

/// <summary>
///   Resolves a command by walking up the Owner chain: per-form first, then global fallback.
/// </summary>
/// <param name="AOwner">Starting point of resolution (usually the action itself).</param>
/// <param name="AName">Command name.</param>
/// <returns>The command found. nil if none.</returns>
function FindNamedCommand(AOwner: TComponent; const AName: string): TCommand;

resourcestring
  SCommandUnregisteredCommandFormat = '등록되지 않은 명령: %s';
  SCommandAddDuplicateIgnoredFormat = 'Commands.Add 중복 — "%s" 무시';
  SCommandShortcutConflictFormat = '단축키 충돌 — "%s" 가 이미 "%s" 에 걸려 있습니다(새로 등록: "%s")';
  SCommandSecondaryShortcutUnresolvedFormat = '보조 단축키를 해석할 수 없습니다 — "%s" (%s)';

implementation

{$REGION 'uses'}
uses
  Vcl.Keymap,
  System.Settings;
{$ENDREGION}

procedure MapLinkToCommand(ADispatcher: TLinkDispatcher;
  const ALinkCommand: string; const ACommandName: string;
  AScope: TCommandManager);
begin
  if not Assigned(ADispatcher) then
  begin
    Exit;
  end;

  var LName := ACommandName;
  if LName = '' then
  begin
    LName := ALinkCommand;
  end;

  var LScope := AScope;

  ADispatcher.Add(ALinkCommand,
    procedure(const ALink: ILink)
    begin
      var LMgr := LScope;
      if not Assigned(LMgr) then
      begin
        LMgr := TCommandManager.Instance;
      end;

      var LCmd := LMgr.Get(LName);
      if not Assigned(LCmd) then
      begin
        { 명령이 없으면 Handled 를 건드리지 않는다 — 호출자가 "처리되지 않음"을 구분해야 한다. }
        ALink.ErrorCode := 1;
        ALink.ErrorMessage := SRes(@SCommandUnregisteredCommandFormat, [LName]);
        Exit;
      end;

      LCmd.Execute;
      ALink.Handled := True;
    end);
end;

function FindNamedCommand(AOwner: TComponent; const AName: string): TCommand;
begin
  Result := nil;

  if AName = '' then
  begin
    Exit;
  end;

  { ① 폼별 스코프 — Owner 사슬을 거슬러 올라가며 첫 ICommandScope 를 찾는다.
    프레임 안의 액션이 프레임→폼 순으로 올라가므로 가장 가까운 스코프가 이긴다. }
  var LNode := AOwner;
  while Assigned(LNode) do
  begin
    var LScope: ICommandScope;
    if Supports(LNode, ICommandScope, LScope) and Assigned(LScope.CommandScope) then
    begin
      Result := LScope.CommandScope.Get(AName);
      if Assigned(Result) then
      begin
        Exit;
      end;
    end;

    LNode := LNode.Owner;
  end;

  { ② 전역 폴백 }
  Result := TCommandManager.Instance.Get(AName);
end;

{$REGION 'TCommandBuilder'}

function NewCommand(AManager: TCommandManager; const AName: string): TCommandBuilder;
begin
  var LMgr := AManager;
  if not Assigned(LMgr) then
  begin
    LMgr := TCommandManager.Instance;
  end;

  { 이미 있으면 그것을 이어서 구성한다 — 같은 이름을 두 번 부르는 것이 오류가 아니게 한다
    (Add 는 중복 시 경고를 남기고 기존 것을 돌려준다). }
  Result := Default(TCommandBuilder);
  Result.FCommand := LMgr.Get(AName);

  if not Assigned(Result.FCommand) then
  begin
    { 단축키는 Shortcut() 으로 나중에 들어오므로 여기서는 등록하지 않는다. }
    Result.FCommand := LMgr.Add(AName, '', '', nil, False);
  end;
end;

function NewCommand(const AName: string): TCommandBuilder;
begin
  Result := NewCommand(nil, AName);   // 전역 스코프
end;

function TCommandBuilder.Caption(const AValue: string): TCommandBuilder;
begin
  FCommand.Caption := AValue;
  Result := Self;
end;

function TCommandBuilder.Hint(const AValue: string): TCommandBuilder;
begin
  FCommand.Hint := AValue;
  Result := Self;
end;

function TCommandBuilder.Description(const AValue: string): TCommandBuilder;
begin
  FCommand.Description := AValue;
  Result := Self;
end;

function TCommandBuilder.Icon(const AValue: string): TCommandBuilder;
begin
  FCommand.IconName := AValue;
  Result := Self;
end;

function TCommandBuilder.Group(AValue: Integer): TCommandBuilder;
begin
  FCommand.GroupIndex := AValue;
  Result := Self;
end;

function TCommandBuilder.OnExecute(AProc: TProc<IValue>): TCommandBuilder;
begin
  FCommand.OnExecuteParam := AProc;
  Result := Self;
end;

function TCommandBuilder.OnExecute(AProc: TNotifyProc): TCommandBuilder;
begin
  FCommand.OnExecuteSender :=
    procedure(ASender: TObject)
    begin
      AProc(ASender);
    end;
  Result := Self;
end;

function TCommandBuilder.Shortcut(const AValue: string): TCommandBuilder;
begin
  FCommand.Shortcut := AValue;
  Result := Self;
end;

function TCommandBuilder.Enabled(AValue: Boolean): TCommandBuilder;
begin
  FCommand.Enabled := AValue;
  Result := Self;
end;

function TCommandBuilder.EnabledIf(APredicate: TFunc<Boolean>): TCommandBuilder;
begin
  { 주의: <c>OnUpdate</c> 를 가로채지 않는다 — 여기서 OnUpdate 를 통째로 덮어쓰면
    EnabledIf 와 VisibleIf 를 함께 걸 때 뒤에 건 쪽만 살아남는다. }
  FCommand.EnabledPredicate := APredicate;

  Result := Self;
end;

function TCommandBuilder.Visible(AValue: Boolean): TCommandBuilder;
begin
  FCommand.Visible := AValue;
  Result := Self;
end;

function TCommandBuilder.VisibleIf(APredicate: TFunc<Boolean>): TCommandBuilder;
begin
  FCommand.VisiblePredicate := APredicate;

  Result := Self;
end;

function TCommandBuilder.OnExecute(AProc: TProc): TCommandBuilder;
begin
  FCommand.OnExecute := AProc;
  Result := Self;
end;

function TCommandBuilder.Command: TCommand;
begin
  Result := FCommand;
end;

{$ENDREGION}

{$REGION 'TCommandAction'}

constructor TCommandAction.Create(AOwner: TComponent);
begin
  inherited;

  { 명령이 붙기 전에는 눌러도 아무 일이 없다 — 흐리게 시작한다. }
  Enabled := False;
end;

procedure TCommandAction.SetCommandName(const AValue: string);
begin
  if FCommandName = AValue then
  begin
    Exit;
  end;

  FCommandName := AValue;
  PullFromCommand;
end;

function TCommandAction.ResolveCommand: TCommand;
begin
  Result := FindNamedCommand(Self, FCommandName);
end;

procedure TCommandAction.PullFromCommand;
begin
  var LCmd := ResolveCommand;
  if not Assigned(LCmd) then
  begin
    Enabled := False;
    Exit;
  end;

  { 표시 속성은 명령이 소유한다 — 액션에 따로 적지 않아도 되게 하는 것이 목적이다.
    (디자이너에서 사용자가 값을 넣었더라도 명령 쪽이 이긴다 — 단일 출처 유지) }
  Caption := LCmd.Caption;
  Hint := LCmd.Hint;
  Enabled := LCmd.Enabled;
  Checked := LCmd.Checked;

  if (LCmd.Shortcut <> '') and (LCmd.Shortcut <> 'none') then
  begin
    ShortCut := TextToShortCut(LCmd.Shortcut);
  end;
end;

function TCommandAction.Execute: Boolean;
begin
  var LCmd := ResolveCommand;
  Result := Assigned(LCmd);

  if Result then
  begin
    LCmd.Execute;   // Enabled 검사는 TCommand.Execute 안에서 한다
  end;
end;

function TCommandAction.Update: Boolean;
begin
  Result := True;

  var LCmd := ResolveCommand;
  if not Assigned(LCmd) then
  begin
    Enabled := False;
    Exit;
  end;

  { 명령의 조건자·OnUpdate 가 Enabled/Visible/Caption 을 바꿀 수 있으므로 먼저 돌린 뒤 끌어온다. }
  LCmd.DoUpdate;

  PullFromCommand;
end;

{$ENDREGION}

type
  /// <summary>
  ///   TAction 래퍼. TCommand의 단축키를 처리합니다.
  /// </summary>
  TActionShim = class(TAction)
  private
    FCommand: TCommand;
    procedure DoExec(Sender: TObject);
  public
    constructor Create(AOwner: TComponent; AActionList: TActionList; AShortCut: TShortCut; ACommand: TCommand); reintroduce;
    destructor Destroy; override;
  end;

type
  /// <summary>Application.OnIdle 에 걸 인스턴스 메서드를 제공하는 도우미.</summary>
  TCommandIdleHook = class
    procedure Idle(ASender: TObject; var ADone: Boolean);
    { 주의: TShortCutEvent 도 of object 라 클래스 메서드를 대입할 수 없다 — 같은 도우미를 쓴다. }
    procedure ShortCut(var AMsg: TWMKey; var AHandled: Boolean);
  end;

procedure TCommandIdleHook.Idle(ASender: TObject; var ADone: Boolean);
begin
  TCommandManager.NotifyIdle(ASender, ADone);
end;

procedure TCommandIdleHook.ShortCut(var AMsg: TWMKey; var AHandled: Boolean);
begin
  TCommandManager.NotifyShortCut(AMsg, AHandled);
end;

{$REGION 'TActionShim'}

constructor TActionShim.Create(AOwner: TComponent; AActionList: TActionList; AShortCut: TShortCut; ACommand: TCommand);
begin
  inherited Create(AOwner);

  ActionList := AActionList;
  ShortCut := AShortCut;
  FCommand := ACommand;
  OnExecute := DoExec;
end;

procedure TActionShim.DoExec(Sender: TObject);
begin
  if FCommand <> nil then
    FCommand.Execute;
end;

destructor TActionShim.Destroy;
begin
  { 명령의 back-ref 를 끊는다 — shim 은 ActionList 소유라 매니저가 풀릴 때
    명령(매니저 FItems 소유)보다 먼저 해제된다. 여기서 FCommand.Shim 을 nil 로 만들지 않으면
    이후 TCommand.Destroy 가 이미 해제된 shim 을 역참조(UAF)한다. 반대 순서는 TCommand.Destroy 가
    처리하므로, 어느 쪽이 먼저 죽든 안전(순서 무관). }
  if Assigned(FCommand) and (FCommand.Shim = Self) then
    FCommand.Shim := nil;

  inherited;
end;

{$ENDREGION}

{$REGION 'TCommandManager'}

class constructor TCommandManager.Create;
begin
  FManagers := TList<TCommandManager>.Create;
  UpdateIntervalMs := 50;
end;

class destructor TCommandManager.Destroy;
begin
  UnhookIdle;
  { 주의: 단축키 훅도 반드시 푼다 — FHook 을 해제한 뒤에도 Application 이 그 메서드를
    들고 있으면 종료 중 죽은 객체를 부른다. }
  UnhookShortCut;
  FreeAndNil(FHook);
  FreeAndNil(FInstance);
  FreeAndNil(FManagers);
end;

constructor TCommandManager.Create(AOwner: TComponent);
begin
  inherited Create;

  FOwner := AOwner;
  { 주의: 이름은 대소문자를 가리지 않는다 — 키맵(TKeymap.GetShortcut)이 가리지 않고 찾으므로, 여기서만 가리면
    키맵의 'File.Save' 가 명령 'file.save' 에 조용히 적용되지 않았다. }
  FItems := TObjectDictionary<string, TCommand>.Create([doOwnsValues], TIStringComparer.Ordinal);

  { 주의: 폼이 소유하지 않는다 — 폼의 Components 에는 앱이 놓은 것만 있어야 한다(델파이와 같다). 소유하면 옮긴 코드의
    <c>for I := 0 to ComponentCount - 1</c> 에 이름 없는 ActionList 와 단축키 액션이 걸리고, 디자이너는 그것을 폼 파일에
    쓴다. 폼의 단축키는 <c>CommandActionList</c>(Vcl.ActionList)로 이 목록을 찾는다. }
  FActionList := TActionList.Create(nil);

  FManagers.Add(Self);

  { 디자인타임(IDE 안)에서는 유휴 훅을 걸지 않는다 — IDE 의 유휴 처리에 끼어들 이유가 없다. }
  if not Assigned(AOwner) or not (csDesigning in AOwner.ComponentState) then
  begin
    HookIdle;
    HookShortCut;
  end;
end;

destructor TCommandManager.Destroy;
begin
  if Assigned(FManagers) then
  begin
    FManagers.Remove(Self);
  end;

  { 단축키 액션은 ActionList 가 소유해 함께 풀린다. }
  FreeAndNil(FActionList);

  FItems.Free;

  inherited;
end;

procedure TCommandManager.Remove(const AName: string);
begin
  FItems.Remove(AName);
end;

class procedure TCommandManager.HookIdle;
begin
  if FIdleHooked or not Assigned(Application) then
  begin
    Exit;
  end;

  { 주의: 기존 핸들러를 <b>보관해 두고 이어서 부른다</b> — 그냥 대입하면 앱이 이미 걸어 둔
    유휴 처리를 통째로 삼킨다. }
  if not Assigned(FHook) then
  begin
    FHook := TCommandIdleHook.Create;
  end;

  FPrevIdle := Application.OnIdle;
  Application.OnIdle := TCommandIdleHook(FHook).Idle;
  FIdleHooked := True;
end;

class procedure TCommandManager.UnhookIdle;
begin
  if not FIdleHooked then
  begin
    Exit;
  end;

  { 주의: 먼저 무해하게 만든다 — 아래에서 되돌리지 못하고 사슬에 남더라도, 그때부터는
    이어 부르기만 하는 통과 지점이 된다(NotifyIdle 첫 줄 참조). }
  FIdleHooked := False;

  { 주의: <b>내가 아직 걸려 있을 때만 되돌린다.</b>
    무조건 <c>Application.OnIdle := FPrevIdle</c> 로 되돌리면, 그 사이 누가 위에
    얹혔을 때 <b>그 사람의 훅을 덮어쓴다</b>. 그러면 그 사람이 보관해 둔 「이전 핸들러」가
    바로 <b>우리 것</b>이라, 나중에 그가 풀 때 <b>이미 푼 우리가 되살아난다</b>.
    되살아난 훅은 다음 유휴에 죽은 스코프의 컬렉션을 읽어
    <c>TCollection.GetCount</c> 에서 AV 를 낸다.

    <c>TToolBar</c> 의 유휴 훅도 같은 규칙을 지킨다 — 한쪽만 지키면 <b>반대 순서</b>에서
    같은 일이 난다.

    되돌리지 못했으면 <c>FPrevIdle</c> 을 <b>비우지 않는다</b>. 사슬에 남은 채로
    이어 불러야 위에 얹힌 쪽의 유휴 처리가 끊기지 않는다. }
  if Assigned(Application) and Assigned(FHook) then
  begin
    { 주의: <c>TMethod(식)</c> 은 캐스트할 수 없다(E2089) — 메서드 포인터 <b>변수</b>로 받아서 본다. }
    var LCurEvt: TIdleEvent := Application.OnIdle;
    var LOursEvt: TIdleEvent := TCommandIdleHook(FHook).Idle;
    if (TMethod(LCurEvt).Code = TMethod(LOursEvt).Code) and
      (TMethod(LCurEvt).Data = TMethod(LOursEvt).Data) then
    begin
      Application.OnIdle := FPrevIdle;
      FPrevIdle := nil;
    end;
  end;
end;

class procedure TCommandManager.NotifyIdle(ASender: TObject; var ADone: Boolean);
begin
  { 주의: <b>풀린 뒤에는 아무 일도 하지 않는다.</b> 남이 사슬 위에 얹혀 있어 우리가
    빠져나오지 못한 채 남아 있을 수 있고, 그가 나중에 우리 핸들러를 되돌려 놓을 수도
    있다. 그때 스코프를 훑으면 <b>이미 사라진 것</b>을 읽는다 — 이 한 줄이 그 경로를
    통과 지점으로 만든다(UnhookIdle 의 설명 참조). }
  if not FIdleHooked then
  begin
    if Assigned(FPrevIdle) then
    begin
      FPrevIdle(ASender, ADone);
    end;

    Exit;
  end;

  { 먼저 우리 일을 하고, 원래 핸들러를 이어서 부른다. }
  var LNow := TThread.GetTickCount64;
  if (UpdateIntervalMs = 0) or (LNow - FLastUpdate >= UpdateIntervalMs) then
  begin
    FLastUpdate := LNow;
    UpdateAllScopes;
  end;

  if Assigned(FPrevIdle) then
  begin
    FPrevIdle(ASender, ADone);
  end;
end;

class procedure TCommandManager.UpdateAllScopes;
begin
  if not Assigned(FManagers) then
  begin
    Exit;
  end;

  { 주의: 역순으로 돈다 — 갱신 중에 스코프가 사라질 수 있다(폼이 닫히는 순간). }
  for var I := FManagers.Count - 1 downto 0 do
  begin
    if I < FManagers.Count then
    begin
      FManagers[I].UpdateAll;
    end;
  end;
end;

function TCommandManager.Add(const AName, AShortcut, AIconName: string; AOnExecute: TProc; ARegisterHotkey: Boolean): TCommand;
begin
  { 중복 등록 방어 — 두 번째 호출은 무시하고 첫 번째 명령을 반환.
    TDictionary.Add 에 맡기면 EListError 가 RTL 까지 새어 Runtime error 217 로 종료된다.
    진단 정보를 남기고 계속 진행한다. }
  if FItems.TryGetValue(AName, Result) then
  begin
    TLog.Instance.Warn(SRes(@SCommandAddDuplicateIgnoredFormat, [AName]), 'CMD');
    Exit;
  end;

  var LCmd := TCommand.Create(AName);
  LCmd.Manager := Self;   { 라디오 그룹 형제를 이 매니저 안에서만 찾는다 }
  LCmd.Caption := SLang(AName);
  LCmd.Description := SLangDef(AName + '.desc', '');
  LCmd.Shortcut := AShortcut;
  LCmd.DefaultShortcut := AShortcut;
  LCmd.HotkeyAllowed := ARegisterHotkey;
  LCmd.IconName := AIconName;
  LCmd.OnExecute := AOnExecute;

  { 주의: 겹침은 표에 넣기 <b>전에</b> 찾는다 — 넣은 뒤에 찾으면 방금 넣은 자신이 걸려 단축키 있는 명령마다
    자기 자신과 겹친다고 적고, 진짜 겹침은 그 소음에 묻힌다. }
  var LOwner: TCommand := nil;
  if ARegisterHotkey and (AShortcut <> '') and (AShortcut <> 'none') then
  begin
    LOwner := FindByShortcut(TextToShortCut(AShortcut));
  end;

  FItems.Add(AName, LCmd);

  { 단축키가 있고 'none'이 아니며 핫키 등록이 허용된 경우 TActionShim으로 등록.
    Shim 참조를 LCmd.Shim 에 보관 → ApplyKeymap 이 keymap 전환 시 ShortCut 갱신. }
  if ARegisterHotkey and (AShortcut <> '') and (AShortcut <> 'none') then
  begin
    { 주의: 같은 단축키를 둘이 물면 <b>조용히 하나만</b> 먹는다 — 어느 쪽이 이길지는 등록
      순서에 달려 있어 앱에서는 "가끔 안 되는 키" 로 보인다. 등록 시점에 알린다.
      막지는 않는다 — 키맵을 갈아 끼우는 중에는 잠깐 겹칠 수 있고, 무엇을 버릴지는
      앱이 정할 일이다. }
    if Assigned(LOwner) then
    begin
      TLog.Instance.Warn(SRes(@SCommandShortcutConflictFormat, [AShortcut, LOwner.Name, AName]), 'CMD');
    end;

    LCmd.Shim := TActionShim.Create(FActionList, FActionList, TextToShortCut(AShortcut), LCmd);
  end;

  Result := LCmd;
end;

procedure TCommandManager.SyncShim(ACommand: TCommand);
begin
  var LKey: TShortCut := 0;
  if (ACommand.Shortcut <> '') and (ACommand.Shortcut <> 'none') then
  begin
    LKey := TextToShortCut(ACommand.Shortcut);
  end;

  if ACommand.Shim is TActionShim then
  begin
    TActionShim(ACommand.Shim).ShortCut := LKey;
    Exit;
  end;

  { 주의: 등록 때 키가 없던 명령은 단축키 액션이 없다 — 키맵·사용자 설정으로 나중에 받은 키는 메뉴·툴팁에만 보이고
    눌러도 돌지 않았다(폼 단위 매니저. 전역 매니저는 Application.OnShortCut 이 이름으로 찾아 가려져 있었다). }
  if ACommand.HotkeyAllowed and (LKey <> 0) then
  begin
    ACommand.Shim := TActionShim.Create(FActionList, FActionList, LKey, ACommand);
  end;
end;

{ a command's user shortcut in the application's settings: keybindings.<name>, the name's dots as '/' (a dot is a
  group there: 'view' and 'view.zoom' would collide) }
function KeybindingName(const ACommand: string): string;
begin
  Result := 'keybindings.' + ACommand.Replace('.', '/');
end;

function TCommandManager.SetUserShortcut(const AName, AShortcut: string): Boolean;
begin
  Result := False;

  var LCmd: TCommand := nil;
  if not FItems.TryGetValue(AName, LCmd) then
  begin
    Exit;
  end;

  var LSettings := TAppConfig.Default;

  if AShortcut = '' then
  begin
    { 재정의 해제 — 빈 값을 적어 두면 ApplyKeymap 의 custom 경로가 건너뛴다. }
    LSettings.WriteString(KeybindingName(AName), '');

    { 기본 키맵의 값으로 되돌린다.
      주의: 키맵에 없는 명령은 등록할 때 받은 키로 돌아간다 — 키맵 없이 Add('file.save', 'Ctrl+S') 로 쓰는 앱에서
      재정의를 풀면 단축키가 아예 사라졌다. }
    var LDefault := LCmd.DefaultShortcut;
    var LKeymap := Keymaps.Find('default');
    if Assigned(LKeymap) and (LKeymap.GetShortcut(AName) <> '') then
    begin
      LDefault := LKeymap.GetShortcut(AName);
    end;

    LCmd.Shortcut := LDefault;
  end
  else
  begin
    LSettings.WriteString(KeybindingName(AName), AShortcut);

    LCmd.Shortcut := AShortcut;
  end;

  { 주의: 등록된 shim 의 키도 함께 갈아야 실제로 동작한다 — ApplyKeymap 이 하는 것과 같다.
    이것을 빠뜨리면 설정 화면에는 새 키가 보이는데 눌러도 옛 키가 먹는다. }
  SyncShim(LCmd);

  Result := True;
end;

procedure TCommandManager.ResetUserShortcuts(const AKeymapName: string);
begin
  TAppConfig.Default.Delete('keybindings');

  var LName := AKeymapName;
  if LName = '' then
  begin
    LName := 'default';
  end;

  ApplyKeymap(LName);
end;

function TCommandManager.IsUserShortcut(const AName: string): Boolean;
begin
  Result := TAppConfig.Default.ReadString(KeybindingName(AName), '') <> '';
end;

function TCommandManager.RegisterSecondary(const AName: string): Integer;
begin
  Result := 0;

  var LCmd: TCommand := nil;
  if not FItems.TryGetValue(AName, LCmd) or (LCmd.SecondaryShortcuts = '') then
  begin
    Exit;
  end;

  for var LKey in LCmd.SecondaryShortcuts.Split([';']) do
  begin
    var LTrimmed := Trim(LKey);
    if (LTrimmed = '') or SameText(LTrimmed, 'none') then
    begin
      Continue;
    end;

    var LShort := TextToShortCut(LTrimmed);
    if LShort = 0 then
    begin
      { 해석할 수 없는 표기는 조용히 넘기지 않는다 — 오타는 눌러 봐야 드러난다. }
      TLog.Instance.Warn(SRes(@SCommandSecondaryShortcutUnresolvedFormat, [LTrimmed, AName]), 'CMD');
      Continue;
    end;

    { 이미 그 키가 이 명령에 걸려 있으면 건너뛴다(두 번 불러도 안전하게). }
    if Assigned(FindByShortcut(LShort)) then
    begin
      Continue;
    end;

    TActionShim.Create(FActionList, FActionList, LShort, LCmd);
    Inc(Result);
  end;
end;

function TCommandManager.Names: TArray<string>;
begin
  Result := FItems.Keys.ToArray;

  { 주의: 딕셔너리 순서는 해시에 달려 실행마다 달라질 수 있다 — 그대로 내면 명령 팔레트나
    음성 명령 목록이 띄울 때마다 흔들린다. }
  TArray.Sort<string>(Result, TStringComparer.Ordinal);
end;

function TCommandManager.Conflicts: TArray<string>;
var
  LSeen: TDictionary<string, string>;
begin
  Result := nil;

  LSeen := TDictionary<string, string>.Create;
  try
    for var LPair in FItems do
    begin
      var LKey := LPair.Value.Shortcut;
      if (LKey = '') or SameText(LKey, 'none') then
      begin
        Continue;
      end;

      LKey := UpperCase(LKey);

      var LFirst := '';
      if LSeen.TryGetValue(LKey, LFirst) then
      begin
        Result := Result + [Format('%s: %s / %s', [LPair.Value.Shortcut, LFirst, LPair.Value.Name])];
      end
      else
      begin
        LSeen.Add(LKey, LPair.Value.Name);
      end;
    end;
  finally
    LSeen.Free;
  end;
end;

procedure TCommandManager.ApplyKeymap(const AKeymapName: string);
var
  LKeymap: TKeymap;
  LCmd: TCommand;

  procedure ApplyEntry(const ACommand, AShortcut: string);
  begin
    if FItems.TryGetValue(ACommand, LCmd) then
    begin
      LCmd.Shortcut := AShortcut;

      { 등록된 ActionShim 의 단축키도 동기 갱신 → 새 키가 실제로 동작 }
      SyncShim(LCmd);
    end;
  end;

begin
  { 주의: 먼저 모든 명령을 등록할 때의 키로 되돌린다 — 새 키맵에 없는 명령이 앞 키맵의 키를 그대로 들고 있어, 결과가
    키맵을 바꾼 순서에 따라 달라졌다. }
  for var LPair in FItems do
  begin
    if LPair.Value.Shortcut <> LPair.Value.DefaultShortcut then
    begin
      ApplyEntry(LPair.Key, LPair.Value.DefaultShortcut);
    end;
  end;

  if SameText(AKeymapName, 'custom') then
  begin
    { custom: default를 기본으로 적용한 뒤 keybindings 섹션 덮어쓰기 }
    LKeymap := Keymaps.Find('default');
    if LKeymap <> nil then
    begin
      for var I := 0 to LKeymap.Count - 1 do
        ApplyEntry(LKeymap.Entry(I).Command, LKeymap.Entry(I).Shortcut);
    end;

    { keybindings 섹션에서 사용자 정의 덮어쓰기 }
    for var LPair in FItems do
    begin
      var LCustom := TAppConfig.Default.ReadString(KeybindingName(LPair.Key), '');
      if LCustom <> '' then
        ApplyEntry(LPair.Key, LCustom);
    end;

    Exit;
  end;

  LKeymap := Keymaps.Find(AKeymapName);
  if LKeymap = nil then
    LKeymap := Keymaps.Find('default');

  if LKeymap = nil then
    Exit;

  for var I := 0 to LKeymap.Count - 1 do
    ApplyEntry(LKeymap.Entry(I).Command, LKeymap.Entry(I).Shortcut);
end;

function TCommandManager.Count: Integer;
begin
  Result := FItems.Count;
end;

procedure TCommandManager.Execute(const AName: string);
begin
  Execute(AName, nil);
end;

procedure TCommandManager.Execute(const AName: string; const AParam: IValue);
begin
  var LCmd := Get(AName);
  if LCmd <> nil then
  begin
    LCmd.Execute(AParam);
  end;
end;

function TCommandManager.Get(const AName: string): TCommand;
begin
  if not FItems.TryGetValue(AName, Result) then
    Result := nil;
end;

class procedure TCommandManager.HookShortCut;
begin
  if FShortCutHooked or not Assigned(Application) then
  begin
    Exit;
  end;

  if not Assigned(FHook) then
  begin
    FHook := TCommandIdleHook.Create;
  end;

  { 유휴 훅과 같은 이유로 기존 핸들러를 보관해 이어 부른다. }
  FPrevShortCut := Application.OnShortCut;
  Application.OnShortCut := TCommandIdleHook(FHook).ShortCut;
  FShortCutHooked := True;
end;

class procedure TCommandManager.UnhookShortCut;
begin
  if not FShortCutHooked then
  begin
    Exit;
  end;

  if Assigned(Application) then
  begin
    Application.OnShortCut := FPrevShortCut;
  end;

  FPrevShortCut := nil;
  FShortCutHooked := False;
end;

class procedure TCommandManager.NotifyShortCut(var AMsg: TWMKey; var AHandled: Boolean);
begin
  { 앱이 이미 걸어 둔 핸들러가 먼저다 — 그쪽이 처리했으면 손대지 않는다. }
  if Assigned(FPrevShortCut) then
  begin
    FPrevShortCut(AMsg, AHandled);
  end;

  if AHandled or not Assigned(FInstance) then
  begin
    Exit;
  end;

  var LShortCut := Vcl.ShortCuts.ShortCut(AMsg.CharCode, KeyDataToShiftState(AMsg.KeyData));
  if LShortCut = 0 then
  begin
    Exit;
  end;

  { 주의: 폼 스코프가 먼저 이긴다(설계서 6장 4번 결정). 활성 폼이 같은 단축키를 갖고 있으면
    여기서 물러난다 — 그쪽은 폼이 소유한 ActionList 라 VCL 의 정상 경로로 처리된다.
    이 검사를 빼면 전역이 폼의 재정의를 가로채 결정이 뒤집힌다. }
  var LActive := Screen.ActiveWinForm;
  if Assigned(LActive) then
  begin
    var LScope: ICommandScope;
    if Supports(LActive, ICommandScope, LScope) and Assigned(LScope.CommandScope) and
      Assigned(LScope.CommandScope.FindByShortcut(LShortCut)) then
    begin
      Exit;
    end;
  end;

  var LCmd := FInstance.FindByShortcut(LShortCut);
  if not Assigned(LCmd) then
  begin
    Exit;
  end;

  if Vcl.Base.Controls.FinishEditBefore(LCmd) then
  begin
    LCmd.Execute;
  end;
  AHandled := True;
end;

function TCommandManager.FindByShortcut(AShortCut: TShortCut): TCommand;
begin
  Result := nil;
  if AShortCut = 0 then
  begin
    Exit;
  end;

  for var LPair in FItems do
  begin
    var LCmd := LPair.Value;
    if (LCmd.Shortcut = '') or (LCmd.Shortcut = 'none') then
    begin
      Continue;
    end;

    { 화면에서 누를 수 없는 것은 키보드로도 안 되게 한다. }
    if not LCmd.Visible or not LCmd.Enabled then
    begin
      Continue;
    end;

    if TextToShortCut(LCmd.Shortcut) = AShortCut then
    begin
      Exit(LCmd);
    end;
  end;
end;

class function TCommandManager.IsAlive(AManager: TCommandManager): Boolean;
begin
  Result := Assigned(AManager) and Assigned(FManagers) and (FManagers.IndexOf(AManager) >= 0);
end;

class function TCommandManager.ActionListOf(AForm: TComponent): TCustomActionList;
begin
  Result := nil;
  if not Assigned(AForm) or not Assigned(FManagers) then
  begin
    Exit;
  end;

  for var LManager in FManagers do
  begin
    if LManager.FOwner = AForm then
    begin
      Exit(LManager.FActionList);
    end;
  end;
end;

class function TCommandManager.Instance: TCommandManager;
begin
  if not Assigned(FInstance) then
  begin
    { 소유자 없는 전역 스코프 — class destructor 가 해제한다. }
    FInstance := TCommandManager.Create(nil);
  end;

  Result := FInstance;
end;

procedure TCommandManager.RefreshCaptions;
begin
  for var LPair in FItems do
  begin
    LPair.Value.Caption := SLang(LPair.Key);
    LPair.Value.Description := SLangDef(LPair.Key + '.desc', '');
  end;
end;

procedure TCommandManager.UpdateAll;
begin
  for var LPair in FItems do
  begin
    LPair.Value.DoUpdate;
  end;
end;

{$ENDREGION}

var
  CommandManagerResStrings: array[0..3] of TResStringItem;

initialization
  CommandManagerResStrings[0].Res := @SCommandUnregisteredCommandFormat; CommandManagerResStrings[0].Name := 'SCommandUnregisteredCommandFormat';
  CommandManagerResStrings[1].Res := @SCommandAddDuplicateIgnoredFormat; CommandManagerResStrings[1].Name := 'SCommandAddDuplicateIgnoredFormat';
  CommandManagerResStrings[2].Res := @SCommandShortcutConflictFormat; CommandManagerResStrings[2].Name := 'SCommandShortcutConflictFormat';
  CommandManagerResStrings[3].Res := @SCommandSecondaryShortcutUnresolvedFormat; CommandManagerResStrings[3].Name := 'SCommandSecondaryShortcutUnresolvedFormat';
  RegisterLangStrings('Vcl.CommandManager', CommandManagerResStrings);
  CommandActionList := TCommandManager.ActionListOf;

finalization
  CommandActionList := nil;
  UnregisterLangStrings(CommandManagerResStrings);

end.
