unit Vcl.Commands;

(* Commands: every feature of an application (and of the IDE) as an id that
  menus, tool bars, shortcuts, a command palette and other programs call.

  RegisterCommand('file.save', ...) gives a command:
  - its title, in the current language (a function: asked each time, so a
    language change needs nothing more)
  - a category, a shortcut text ('Ctrl+S'), an icon name
  - the JSON schema of its arguments (what a caller may pass)
  - its handler, which reads the arguments and sets a result
  - whether it can run now (Enabled, optional)
  - its owner (a package handle, say): UnregisterCommands(Owner) takes all
    of its commands away when the package goes

  ExecuteCommand('file.open', '{"path":"a.pas"}') runs one and gives its
  result as JSON; CommandsJson lists them all (id, title, category,
  shortcut, icon, enabled, schema): the one list menus, documentation, the
  IDE's other processes and AI agents read.

  Commands run on the thread that calls ExecuteCommand: a transport from
  another thread hands the call to the UI thread first. *)

interface

uses
  SysUtils, Classes, Variants, System.Generics.Collections, System.Json,
  System.Async,       { ICancellationToken, IAliveToken, TAsync.Run: long-running commands }
  System.Value;       { IValue: commands with parameters }

resourcestring
  SCommandAsyncOnDisposedFailedFormat = '이미 해제된 명령의 비동기 실행이 실패했습니다 (%s: %s)';
  SCommandExecuteFailedFormat = '명령 실행 실패 — %s (%s: %s)';

type
  ECommandError = class(Exception);

  { one call: its arguments in, its result out }
  TCommandCall = class
  private
    FArgs: TJsonObject;
    FResult: Variant;
    FResultDoc: TJsonBaseObject;
    FFromOutside: Boolean;
    procedure SetResultDoc(AValue: TJsonBaseObject);
  public
    destructor Destroy; override;
    function ArgText(const AName: string; const ADefault: string = ''): string;
    function ArgInt(const AName: string; ADefault: Integer = 0): Integer;
    function HasArg(const AName: string): Boolean;
    { the arguments as a document (nil when none were given) }
    property Args: TJsonObject read FArgs;
    { another program called it (Vcl.CommandServer: a pipe, HTTP, an AI agent's tool), not this one's screen }
    property FromOutside: Boolean read FFromOutside;
    { what the command gives back: a value (a string, a number, a Boolean) ... }
    property Result: Variant read FResult write FResult;
    { ... or a document (JsonObjectOf / JsonArrayOf); the call owns it }
    property ResultDoc: TJsonBaseObject read FResultDoc write SetResultDoc;
  end;

  TCommandHandler = reference to procedure(ACall: TCommandCall);
  TCommandText = reference to function: string;
  TCommand = class;
  TCustomCommandManager = class;

  /// <summary>Callback that informs whoever bound a command just before the command is freed.</summary>
  /// <remarks>The receiver drops the command reference it held. Other members of the command are not read here.
  /// </remarks>
  TCommandFreedEvent = procedure(ACommand: TCommand) of object;

  /// <summary>
  ///   Command state update callback
  /// </summary>
  TCommandUpdateProc = reference to procedure(ACmd: TCommand);

  /// <summary>
  ///   Body of a long-running command. Runs on a worker thread.
  /// </summary>
  /// <remarks>
  ///   Warning: do not touch the UI here: it is a worker thread. Send what must show on screen through
  ///   <paramref name="AProgress"/>, and do the update after it ends in <see cref="TCommand.OnAsyncDone"/> (that one
  ///   is on the main thread).
  ///   <para>Check <paramref name="ACancelled"/> periodically and leave at once if True: without checking, it runs to
  ///   the end even if "Cancel" is pressed.</para>
  /// </remarks>
  /// <param name="AProgress">Target to report 0..100 to. May be <c>nil</c>.</param>
  /// <param name="ACancelled">Function that asks whether it was cancelled.</param>
  TCommandAsyncProc = reference to procedure(const AProgress: TProc<Integer>;
    const ACancelled: TFunc<Boolean>);

  /// <summary>
  ///   Unified command. Shared by menus/toolbars/shortcuts.
  /// </summary>
  TCommand = class
  private
    { the registry's: a title asked each time (the language may change), the JSON handler and schema, the owner }
    FTitle: TCommandText;
    FSchema: string;
    FHandler: TCommandHandler;
    FOwner: Pointer;
    FCaption: string;
    FCategory: string;
    FChecked: Boolean;
    FDescription: string;
    FDisabledHint: string;
    FEnabled: Boolean;
    FFinishesEdit: Boolean;
    FFreeObservers: TList<TCommandFreedEvent>;   { Free notification: created when used }
    FGroupIndex: Integer;
    FHint: string;
    FIconName: string;
    FManager: TCustomCommandManager;   { Manager it is registered in: used to find radio group siblings }
    FDefaultShortcut: string;      { Shortcut Add received: the place to revert to for commands not in the keymap }
    FHotkeyAllowed: Boolean;       { ARegisterHotkey of Add: whether to make a shortcut action for a key received later too }
    FName: string;
    FShim: TObject;  { TActionShim: target of ShortCut update on keymap change }
    FShortcut: string;
    FSecondaryShortcuts: string;
    FUseCount: Integer;
    FRunning: Boolean;
    FProgress: Integer;
    FCancelToken: ICancellationToken;
    FAlive: IAliveToken;   { Mark that keeps asynchronous callbacks from touching a freed command }
    FOnExecuteAsync: TCommandAsyncProc;
    FOnAsyncDone: TCommandUpdateProc;
    FOnProgress: TCommandUpdateProc;
    FLastUsed: TDateTime;
    FTag: NativeInt;
    FVisible: Boolean;

    { Predicates: evaluated again at every update. They are kept apart from OnUpdate so that EnabledIf and VisibleIf do
      not overwrite each other when both are set. }
    FEnabledPredicate: TFunc<Boolean>;
    FContextPredicate: TFunc<Boolean>;
    FVisiblePredicate: TFunc<Boolean>;

    { Caller valid only during execution. For re-entry (a command calling another command), Execute saves it on entry and
      restores it on exit. }
    FInvoker: TObject;

    FOnExecute: TProc;
    FOnExecuteParam: TProc<IValue>;
    FOnExecuteSender: TProc<TObject>;
    FOnUpdate: TCommandUpdateProc;

    procedure SetChecked(AValue: Boolean);
    function GetCaption: string;
    procedure RunAsync(ASender: TObject);
  public
    constructor Create(const AName: string);
    destructor Destroy; override;

    /// <summary>
    ///   Registers a callback to be called when this command is freed. Whoever holds the command object (a menu item
    ///   and so on) calls this when binding.
    /// </summary>
    /// <remarks>
    ///   Warning: the manager owns commands and one <c>Remove</c> makes them disappear: if the holder does not know,
    ///   the next time it draws it reads a freed object. If the receiver goes away first, it must unregister with
    ///   <see cref="RemoveFreeObserver"/>. The same callback is not registered twice.
    /// </remarks>
    /// <param name="AHandler">Callback called just before freeing.</param>
    procedure AddFreeObserver(const AHandler: TCommandFreedEvent);
    /// <summary>
    ///   Unregisters a callback registered with <see cref="AddFreeObserver"/>. Does nothing if not registered.
    /// </summary>
    /// <param name="AHandler">The callback passed at registration.</param>
    procedure RemoveFreeObserver(const AHandler: TCommandFreedEvent);

    /// <summary>
    ///   Runs the command. Works only when Enabled.
    /// </summary>
    procedure Execute; overload;
    /// <summary>
    ///   Runs passing parameters (for example the id of the record to open). Works only when Enabled.
    /// </summary>
    /// <param name="AParam">Name-value parameters. nil is the same as running without arguments.</param>
    /// <remarks>
    ///   Warning: only one handler runs: of <see cref="OnExecuteParam"/> → <see cref="OnExecuteSender"/> →
    ///   <see cref="OnExecute"/> only the first one set, in that order. The "call both" rule of
    ///   <c>Vcl.ControlEvents</c> is not followed here: unlike a notification event, a command running twice is itself
    ///   a bug (a save happens twice).
    /// </remarks>
    procedure Execute(const AParam: IValue); overload;
    /// <summary>
    ///   Runs stating the caller. When the same command is wired in several places such as toolbar buttons and menu
    ///   items, the handler can tell where it was pressed. Works only when Enabled.
    /// </summary>
    /// <param name="AParam">Name-value parameters. nil is the same as running without arguments.</param>
    /// <param name="ASender">
    ///   Object that caused the execution (toolbar item, menu item and so on). While running it can be read through
    ///   <see cref="Invoker"/>, and it is passed as is to <see cref="OnExecuteSender"/>.
    /// </param>
    /// <remarks>
    ///   Warning: the parameters are taken too so as not to confuse it with the argument-less <c>Execute</c> overload:
    ///   call it like <c>Execute(nil, LItem)</c>.
    /// </remarks>
    procedure Execute(const AParam: IValue; ASender: TObject); overload;

    /// <summary>
    ///   Recalculates the state: evaluates the predicates and then calls <c>OnUpdate</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: consumers (toolbar, menu, action) do not call this directly. <see cref="TCommandManager"/> runs them
    ///   all once at idle time, so the drawing side just reads <c>Enabled</c>/<c>Visible</c> (evaluating predicates on
    ///   every paint costs every frame).
    /// </remarks>
    procedure DoUpdate;

    /// <summary>Calculates whether it is enabled every time. If nil, the fixed value (<c>Enabled</c>) is used.</summary>
    property EnabledPredicate: TFunc<Boolean> read FEnabledPredicate write FEnabledPredicate;
    /// <summary>
    ///   Screen context condition (there is an editor in front, the debugger is stopped ...): menus, tool buttons and
    ///   shortcuts look at it.
    /// </summary>
    /// <remarks>
    ///   Warning: it differs from <see cref="EnabledPredicate"/>. A call that gives arguments (the open API gives the
    ///   target file by name) decides its own target, so it does not look at this condition: it runs on that file even
    ///   if another tab is in front.
    /// </remarks>
    property ContextPredicate: TFunc<Boolean> read FContextPredicate write FContextPredicate;
    /// <summary>Calculates whether it is visible every time.</summary>
    property VisiblePredicate: TFunc<Boolean> read FVisiblePredicate write FVisiblePredicate;

    /// <summary>Command category (for example "파일" (File), "편집" (Edit)). The palette and shortcut settings screen
/// group by this.</summary>
    /// <remarks>
    ///   Warning: with more than a few dozen commands, they cannot be found without categories. Left empty, it goes
    ///   into the uncategorized group.
    ///   <para>If names are dotted namespaces (<c>file.save</c>), using the front part as is is natural, but it is for
    ///   display, so a translated name may be used.</para>
    /// </remarks>
    property Category: string read FCategory write FCategory;

    /// <summary>Reason it cannot run now. Tooltips and screen readers read this when disabled.</summary>
    /// <remarks>
    ///   Warning: a grey button with an unknown reason is a common failure. One line written here answers on the spot:
    ///   "Select a row first", "Available after saving the document".
    ///   <para>If empty, only the plain hint is shown as before (no regression).</para>
    ///   <para>If the reason differs by condition, swap it in <see cref="OnUpdate"/>: there is already a place that
    ///   runs at every idle, so no extra predicate is added.</para>
    /// </remarks>
    /// <example>
    ///   <code>
    ///   LCmd.EnabledPredicate := function: Boolean begin Result := Grid.SelectedCount &gt; 0; end;
    ///   LCmd.DisabledHint := 'Select a row first';
    ///   </code>
    /// </example>
    property DisabledHint: string read FDisabledHint write FDisabledHint;

    /// <summary>Command title shown in toolbars, menus and the command palette.</summary>
    property Caption: string read GetCaption write FCaption;
    /// <summary>
    ///   Checked (toggle) state. If <see cref="GroupIndex"/> is not 0 it works as a radio: the moment it becomes True,
    ///   all other commands of the same group are turned off.
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked;
    /// <summary>
    ///   Radio group number. 0 (default) is a simple toggle that is not exclusive.
    /// </summary>
    /// <remarks>
    ///   Used when making commands where only one of several must be on, such as view mode (list/tile/detail) or sort
    ///   direction. Exclusivity applies only within the same manager: a form scope command does not turn off the same
    ///   group number in the global scope (different scopes are strangers).
    /// </remarks>
    property GroupIndex: Integer read FGroupIndex write FGroupIndex;
    /// <summary>
    ///   Detailed description shown below the separator in the tooltip. If empty, a single-line tooltip.
    /// </summary>
    property Description: string read FDescription write FDescription;
    /// <summary>Indicates whether the command can run. If there is an <see cref="EnabledPredicate"/>, it is changed to
/// its result at update.</summary>
    property Enabled: Boolean read FEnabled write FEnabled;
    /// <summary>
    ///   Whether the field being typed in is committed before running by shortcut, toolbar, menu or ribbon. True by
    ///   default. If it cannot become a value, the command does not run.
    ///   Turn it off for commands unrelated to the value (close, help) and commands that work on or discard the text
    ///   being typed (bold, cancel).
    /// </summary>
    property FinishesEdit: Boolean read FFinishesEdit write FFinishesEdit;
    /// <summary>
    ///   Tooltip text. If empty, the combination of Caption + Shortcut.
    /// </summary>
    property Hint: string read FHint write FHint;
    /// <summary>Name used to find the SVG icon shown in linked toolbars and menus.</summary>
    property IconName: string read FIconName write FIconName;
    /// <summary>Unique key the manager uses when registering and finding the command.</summary>
    property Name: string read FName;
    /// <summary>Function that returns the title on demand (nothing extra to do when the language changes). If present,
/// <see cref="Caption"/> uses it.</summary>
    property Title: TCommandText read FTitle write FTitle;
    /// <summary>JSON schema of the arguments (an empty string if it takes none).</summary>
    property Schema: string read FSchema write FSchema;
    /// <summary>
    ///   Body <see cref="ExecuteCommand"/> calls: reads arguments (JSON) and leaves the result. If none,
    ///   <see cref="Execute"/> runs.
    /// </summary>
    property Handler: TCommandHandler read FHandler write FHandler;
    /// <summary>Whoever registered it (a package handle and so on). <see cref="UnregisterCommands"/> removes them all
/// at once by this.</summary>
    property Owner: Pointer read FOwner write FOwner;
    /// <summary>Manager that holds this command (finds radio group siblings and announces before and after execution).
/// nil for registry commands.</summary>
    property Manager: TCustomCommandManager read FManager write FManager;
    /// <summary>VCL action the manager made for the shortcut. Released together when the command is freed.</summary>
    property Shim: TObject read FShim write FShim;
    /// <summary>Shortcut the manager's Add received: the place to revert to for commands not in the keymap.</summary>
    property DefaultShortcut: string read FDefaultShortcut write FDefaultShortcut;
    /// <summary>ARegisterHotkey of the manager's Add: whether to make a shortcut action for a key received later too.
/// </summary>
    property HotkeyAllowed: Boolean read FHotkeyAllowed write FHotkeyAllowed;
    /// <summary>Whether it can run now: <see cref="Enabled"/>, and if there is a predicate, that is true too.</summary>
    function IsEnabled: Boolean;
    /// <summary>Whether it can be chosen on screen now: <see cref="IsEnabled"/> and the context condition is true too
/// (menu, tool button, shortcut).</summary>
    function IsAvailable: Boolean;
    /// <summary>Primary shortcut string shown in tooltips and menus and used for shortcut lookup.</summary>
    /// <remarks>Warning: changing only this value leaves the existing key in the VCL action the manager already
    ///   registered.</remarks>
    property Shortcut: string read FShortcut write FShortcut;

    /// <summary>Secondary shortcuts: write several separated by semicolons (<c>F2;Ctrl+R</c>).</summary>
    /// <remarks>
    ///   Warning: there are places where two keys are wanted on the same command (<c>Ctrl+S</c> and <c>F2</c>). The
    ///   primary shortcut stays the single <see cref="Shortcut"/> so that what is written on screen does not waver, and
    ///   the rest are gathered here: tooltips and menus show only the primary one.
    ///   <para><see cref="TCommandManager.Add"/> does not register them.
    ///   Call <see cref="TCommandManager.RegisterSecondary"/> separately, because it is usual to add them later to an
    ///   already registered command.</para>
    /// </remarks>
    property SecondaryShortcuts: string read FSecondaryShortcuts write FSecondaryShortcuts;

    /// <summary>Number of times this command was run (accumulated in this run of the app).</summary>
    /// <remarks>Warning: used when the command palette raises the often used ones to the top.</remarks>
    property UseCount: Integer read FUseCount;
    /// <summary>Time last run. 0 if never run.</summary>
    property LastUsed: TDateTime read FLastUsed;

    /// <summary>Long-running body. If set, <see cref="Execute"/> runs it on a worker thread.</summary>
    /// <remarks>
    ///   Warning: the moment it is set the command becomes asynchronous: <c>Execute</c> returns at once and the body
    ///   runs behind. It takes precedence over the synchronous handlers (<see cref="OnExecute"/> and so on).
    ///   <para>Warning: it is not run again while running (if <see cref="Running"/> is True, <c>Execute</c> backs off):
    ///   this prevents a double save.</para>
    /// </remarks>
    property OnExecuteAsync: TCommandAsyncProc read FOnExecuteAsync write FOnExecuteAsync;
    /// <summary>Called on the main thread after the asynchronous body ends (called on failure too).</summary>
    property OnAsyncDone: TCommandUpdateProc read FOnAsyncDone write FOnAsyncDone;
    /// <summary>Called on the main thread when progress changes. Read <see cref="Progress"/>.</summary>
    property OnProgress: TCommandUpdateProc read FOnProgress write FOnProgress;

    /// <summary>Whether the asynchronous body is running now.</summary>
    property Running: Boolean read FRunning;
    /// <summary>Last reported progress (0..100).</summary>
    property Progress: Integer read FProgress;

    /// <summary>Requests cancellation of the running asynchronous body.</summary>
    /// <remarks>
    ///   Warning: it does not stop immediately: the body leaves where it checks <c>ACancelled</c>.
    ///   A body that does not check runs to the end.
    /// </remarks>
    procedure Cancel;
    /// <summary>Integer value the calling code can attach to the command.</summary>
    property Tag: NativeInt read FTag write FTag;
    /// <summary>
    ///   Whether it is visible. If False, the toolbar and menu items bound to this command disappear.
    /// </summary>
    /// <remarks>Used to hide, rather than dim, functions without permission (the same role as TAction.Visible).
    /// </remarks>
    property Visible: Boolean read FVisible write FVisible;

    /// <summary>
    ///   Object that caused the execution: valid only while running, nil otherwise.
    /// </summary>
    /// <remarks>
    ///   Used when an existing handler that takes no argument, such as <see cref="OnExecute"/>, needs to know the
    ///   caller (a way to tell the source apart without changing the handler signature). nil when run with an
    ///   <c>Execute</c> that passed no caller.
    /// </remarks>
    property Invoker: TObject read FInvoker;

    /// <summary>No-argument execution body called when the asynchronous, parameter and caller execution handlers are
/// all empty.</summary>
    property OnExecute: TProc read FOnExecute write FOnExecute;
    /// <summary>
    ///   Execution body that receives parameters. If set, it takes priority over <see cref="OnExecute"/>.
    /// </summary>
    property OnExecuteParam: TProc<IValue> read FOnExecuteParam write FOnExecuteParam;
    /// <summary>
    ///   Execution body that receives the caller. It comes after <see cref="OnExecuteParam"/> and before
    ///   <see cref="OnExecute"/>.
    /// </summary>
    /// <remarks>
    ///   Used when the same command is wired to toolbar, menu and context menu and must behave differently by source.
    ///   <c>ASender</c> is the object passed by <see cref="Execute(IValue;TObject)"/>, and nil when run through a path
    ///   that did not state the caller.
    /// </remarks>
    property OnExecuteSender: TProc<TObject> read FOnExecuteSender write FOnExecuteSender;
    /// <summary>Callback that receives the command object to update its state, after the enabled and visible
/// predicates are evaluated.</summary>
    property OnUpdate: TCommandUpdateProc read FOnUpdate write FOnUpdate;
  end;

  /// <summary>
  ///   Base of a collection of commands found by name: it holds only what a command wants from its manager (sibling
  ///   list, notification before and after execution).
  ///   Shortcuts, keymap and idle updates are done by <c>Vcl.CommandManager.TCommandManager</c>.
  /// </summary>
  TCustomCommandManager = class
  protected
    FItems: TObjectDictionary<string, TCommand>;
    FOnBeforeExecute: TCommandUpdateProc;
    FOnAfterExecute: TCommandUpdateProc;
  public
    /// <summary>Name → command. The manager owns them.</summary>
    property Items: TObjectDictionary<string, TCommand> read FItems;
    /// <summary>Called just before a command runs.</summary>
    property OnBeforeExecute: TCommandUpdateProc read FOnBeforeExecute write FOnBeforeExecute;
    /// <summary>Called after a command ends (even when leaving by exception).</summary>
    property OnAfterExecute: TCommandUpdateProc read FOnAfterExecute write FOnAfterExecute;
  end;


{ Register (or replace: the same id again) a command. }
var
  { where a command registered without a schema gets one (an application's API definitions: the IDE's IdeApiDefs,
    generated); nil: none }
  CommandSchemaFor: function(const AId: string): string = nil;

function RegisterCommand(const AId: string; const ATitle: TCommandText; const AHandler: TCommandHandler;
  const ACategory: string = ''; const AShortcut: string = ''; const AIcon: string = '';
  const ASchema: string = ''; AOwner: Pointer = nil): TCommand;
procedure UnregisterCommand(const AId: string);
{ every command AOwner registered }
procedure UnregisterCommands(AOwner: Pointer);
function FindCommand(const AId: string): TCommand;
function CommandIds: TArray<string>;

{ Run a command: AArgsJson an object ('' for none). The result as JSON
  ('null' when it set none). ECommandError: no such command, not enabled (no arguments: not available, its
  ContextPredicate asked too),
  arguments that are not an object, or what the handler raised. }
function ExecuteCommand(const AId: string; const AArgsJson: string = ''; AFromOutside: Boolean = False): string;
{ The message of the last command that failed ('' when the last one ran) - what a plugin cannot read from its exception }
function LastCommandError: string;
{ Told each command's id as ExecuteCommand runs it (after its checks, before its handler) - a menu, a key, a tool
  button and the open API all run commands through it. nil: no one told. }
procedure SetCommandRunObserver(const AObserver: TProc<string>);
{ Asked before a command another program called runs, and before one that such a command runs in its turn: why it may
  not ('' when it may), from its id and arguments (nil: none). The refusal is the ECommandError the caller gets. }
procedure SetOutsideGuard(const AGuard: TFunc<string, TJsonObject, string>);
{ The screen's context of every command by its id (an IDE's table: what each needs, asked of its state): True
  when the command can be picked now. Asked by TCommand.IsAvailable with the command's own ContextPredicate -
  it outlives a command registered again under the same id. nil: no one asked. }
procedure SetCommandContext(const AContext: TFunc<string, Boolean>);

{ The command whose shortcut is AShortcut ('Ctrl+S', any case), or nil. }
function CommandForShortcut(const AShortcut: string): TCommand;
{ A key as menus write it: Shift+Ctrl+Alt+<key> ('' for a key no shortcut uses).
  AKey: a virtual key; the modifiers as they are down. }
function KeyShortcutText(AKey: Word; AShift, ACtrl, AAlt: Boolean): string;
{ Run the command whose shortcut the key is: True when there is one. }
function RunKeyShortcut(AKey: Word; AShift, ACtrl, AAlt: Boolean): Boolean;
{ a menu item's, a button's: the command run when it can run now, else nothing. What shows it is drawn a moment
  later than what it stands for: held down, Ctrl+Z came once more than there was to undo }
procedure RunCommandFromScreen(const AId: string);
{ the command that runs came from outside the application (its API), not from the screen }
function InOutsideCommand: Boolean;

(* every command as JSON: [{"id", "title", "category", "shortcut", "icon",
  "enabled", "schema"}], by id *)
function CommandsJson: string;

type
  TCommandsListener = procedure;
{ Called when commands are registered or taken away (a menu built from them). }
procedure AddCommandsListener(AListener: TCommandsListener);
procedure RemoveCommandsListener(AListener: TCommandsListener);

implementation

uses
  System.Log,
  System.Lang;

var
  GCommands: TStringList;   // id -> TCommand, sorted
  GListeners: array of TCommandsListener;

procedure NotifyListeners;
begin
  for var Listener in Copy(GListeners) do
    Listener();
end;

procedure AddCommandsListener(AListener: TCommandsListener);
begin
  GListeners := GListeners + [AListener];
end;

procedure RemoveCommandsListener(AListener: TCommandsListener);
begin
  for var Index := High(GListeners) downto 0 do
    if @GListeners[Index] = @AListener then
      Delete(GListeners, Index, 1);
end;

{ TCommandCall }

destructor TCommandCall.Destroy;
begin
  FArgs.Free;
  FResultDoc.Free;
  inherited Destroy;
end;

procedure TCommandCall.SetResultDoc(AValue: TJsonBaseObject);
begin
  if AValue = FResultDoc then
    Exit;
  FResultDoc.Free;
  FResultDoc := AValue;
end;

function TCommandCall.HasArg(const AName: string): Boolean;
begin
  Result := Assigned(FArgs) and FArgs.Contains(AName) and not FArgs.Values[AName].IsNull;
end;

function TCommandCall.ArgText(const AName, ADefault: string): string;
begin
  Result := if HasArg(AName) then FArgs.S[AName] else ADefault;
end;

function TCommandCall.ArgInt(const AName: string; ADefault: Integer): Integer;
begin
  if not HasArg(AName) then
    Exit(ADefault);
  { 5 or 5.0: JSON has one kind of number; text that is not one: the default }
  var Number: Double;
  if TryStrToFloat(FArgs.S[AName], Number, TFormatSettings.Invariant) then
    Result := Round(Number)
  else
    Result := ADefault;
end;

{$REGION 'TCommand'}

constructor TCommand.Create(const AName: string);
begin
  inherited Create;

  { 주의: 해제되면 이 표식이 꺼지고, 아직 돌고 있던 비동기 명령의 콜백은 스스로 물러난다. }
  FAlive := TAsync.NewAliveToken;

  FName := AName;
  FEnabled := True;
  FFinishesEdit := True;
  FChecked := False;
  FVisible := True;
end;

function TCommand.GetCaption: string;
begin
  if Assigned(FTitle) then
  begin
    Exit(FTitle());
  end;

  Result := if FCaption <> '' then FCaption else FName;
end;

function TCommand.IsEnabled: Boolean;
begin
  Result := FEnabled and (not Assigned(FEnabledPredicate) or FEnabledPredicate());
end;

var
  GCommandContext: TFunc<string, Boolean>;

procedure SetCommandContext(const AContext: TFunc<string, Boolean>);
begin
  GCommandContext := AContext;
end;

function TCommand.IsAvailable: Boolean;
begin
  Result := IsEnabled and (not Assigned(FContextPredicate) or FContextPredicate()) and
    (not Assigned(GCommandContext) or GCommandContext(Name));
end;

procedure TCommand.SetChecked(AValue: Boolean);
begin
  if FChecked = AValue then
  begin
    Exit;
  end;

  FChecked := AValue;

  { GroupIndex 0 은 배타가 아닌 단순 토글 — 형제를 건드리지 않는다.
    끄는 방향(False)도 마찬가지다. 라디오는 "켜면 나머지가 꺼진다"만 강제하고,
    마지막 하나를 끄는 것은 막지 않는다(호출자가 정할 문제다). }
  if (FGroupIndex = 0) or not AValue or not Assigned(FManager) then
  begin
    Exit;
  end;

  for var LPair in FManager.Items do
  begin
    var LSibling := LPair.Value;
    if (LSibling <> Self) and (LSibling.FGroupIndex = FGroupIndex) then
    begin
      { 주의: 필드에 직접 대입한다 — 세터를 타면 서로를 끄며 재귀한다
        (TMenuItem.SetChecked 이 같은 이유로 같은 방식을 쓴다). }
      LSibling.FChecked := False;
    end;
  end;
end;

procedure TCommand.Cancel;
begin
  if Assigned(FCancelToken) then
  begin
    FCancelToken.Cancel;
  end;
end;

procedure TCommand.RunAsync(ASender: TObject);
begin
  FRunning := True;
  FProgress := 0;
  FCancelToken := TAsync.NewCancellationToken;

  var LBody := FOnExecuteAsync;
  var LToken := FCancelToken;
  var LSelf := Self;

  { 주의: <b>세 콜백이 모두 이 명령을 만진다</b>(진행률·완료·실패). 본문이 도는 동안
    명령 목록이 비워지면 셋 다 해제된 메모리를 건드린다 — 표식을 함께 캡처해
    들어올 때마다 확인한다. }
  var LAlive := FAlive;

  TAsync.Run(
    procedure
    begin
      LBody(
        { 진행률 — 워커에서 부르므로 메인으로 넘겨 알린다. }
        procedure(AValue: Integer)
        begin
          TAsync.Post(
            procedure
            begin
              if not LAlive.Alive then
              begin
                Exit;
              end;

              LSelf.FProgress := AValue;
              if Assigned(LSelf.FOnProgress) then
              begin
                LSelf.FOnProgress(LSelf);
              end;
            end);
        end,
        function: Boolean
        begin
          Result := LToken.IsCancelled;
        end);
    end,
    { 끝났을 때 — TAsync 가 메인 스레드에서 부른다. }
    procedure
    begin
      if not LAlive.Alive then
      begin
        Exit;
      end;

      LSelf.FRunning := False;
      LSelf.FCancelToken := nil;

      if Assigned(LSelf.FOnAsyncDone) then
      begin
        LSelf.FOnAsyncDone(LSelf);
      end;

      if Assigned(LSelf.FManager) and Assigned(LSelf.FManager.OnAfterExecute) then
      begin
        LSelf.FManager.OnAfterExecute(LSelf);
      end;
    end,
    { 실패해도 도는 중 표시는 반드시 걷는다 — 안 그러면 그 명령이 영영 잠긴다. }
    procedure(AError: Exception)
    begin
      { 주의: 실패 경로에서도 확인한다 — 오류 로그는 남기되 해제된 객체의 이름을 읽지 않는다. }
      if not LAlive.Alive then
      begin
        TLog.Instance.Error(SRes(@SCommandAsyncOnDisposedFailedFormat, [AError.ClassName, AError.Message]), 'CMD');
        Exit;
      end;

      LSelf.FRunning := False;
      LSelf.FCancelToken := nil;

      TLog.Instance.Error(SRes(@SCommandExecuteFailedFormat, [LSelf.FName, AError.ClassName, AError.Message]), 'CMD');

      if Assigned(LSelf.FOnAsyncDone) then
      begin
        LSelf.FOnAsyncDone(LSelf);
      end;
    end);
end;

procedure TCommand.DoUpdate;
begin
  if Assigned(FEnabledPredicate) then
  begin
    FEnabled := FEnabledPredicate();
  end;

  if Assigned(FVisiblePredicate) then
  begin
    FVisible := FVisiblePredicate();
  end;

  { 주의: <b>필드에서 바로 부르지 않는다 — 지역 변수로 받아 참조를 붙든 채 부른다.</b>
    핸들러 <b>안에서</b> 이 프로퍼티가 다시 대입되면(예: <c>TCommandItem</c> 의
    <c>Enabled</c> 세터가 <c>Apply</c> 를 불러 콜백을 새로 감싼다) 필드가 가리키던
    익명 메서드의 참조 카운트가 <b>0 이 되어 실행 도중에 해제된다</b>. 지역 변수가
    그 한 참조를 잡아 두면 돌아올 때까지 살아 있다.
    주의: 아래 <c>Execute</c> 도 같은 이유로 같은 모양이다. }
  var LOnUpdate := FOnUpdate;
  if Assigned(LOnUpdate) then
  begin
    LOnUpdate(Self);
  end;
end;

procedure TCommand.Execute;
begin
  Execute(nil);
end;

procedure TCommand.Execute(const AParam: IValue);
begin
  Execute(AParam, nil);
end;

procedure TCommand.Execute(const AParam: IValue; ASender: TObject);
begin
  if not FEnabled then
  begin
    Exit;
  end;

  { 호출자를 실행하는 동안만 노출한다. 명령 본문이 또 다른 명령을 부를 수 있으므로
    이전 값을 저장해 두고 반드시 되돌린다(예외로 빠져나가도 마찬가지). }
  { 주의: 도는 중이면 다시 시작하지 않는다 — 저장이 두 번 걸리는 것을 막는다. }
  if FRunning then
  begin
    Exit;
  end;

  { 주의: 쓰임새 통계 — 팔레트가 자주 쓰는 것을 위로 올린다. 실행이 실패해도 시도는 있었으므로
    본문보다 앞에서 센다. }
  Inc(FUseCount);
  FLastUsed := Now;

  if Assigned(FManager) and Assigned(FManager.OnBeforeExecute) then
  begin
    FManager.OnBeforeExecute(Self);
  end;

  { 주의: 비동기 본문이 있으면 그것이 이긴다 — 지정한 쪽이 의도한 실행 방식이다. }
  if Assigned(FOnExecuteAsync) then
  begin
    RunAsync(ASender);
    Exit;
  end;

  var LPrevInvoker := FInvoker;
  FInvoker := ASender;
  try
    { 주의: 지역 변수로 받아 부른다 — 본문이 이 명령의 핸들러를 갈아 끼우면 필드 참조만으로는
      <b>실행 도중에 해제</b>된다(<see cref="DoUpdate"/> 의 주석 참조). }

    { 파라미터 핸들러가 우선 — 하나만 돈다(중복 실행 방지). }
    var LOnParam := FOnExecuteParam;
    if Assigned(LOnParam) then
    begin
      LOnParam(AParam);

      Exit;
    end;

    var LOnSender := FOnExecuteSender;
    if Assigned(LOnSender) then
    begin
      LOnSender(ASender);

      Exit;
    end;

    var LOnExecute := FOnExecute;
    if Assigned(LOnExecute) then
    begin
      LOnExecute();
    end;
  finally
    FInvoker := LPrevInvoker;

    { 예외로 빠져나가도 불린다 — 관찰자는 시작과 끝의 짝을 셀 수 있어야 한다. }
    if Assigned(FManager) and Assigned(FManager.OnAfterExecute) then
    begin
      FManager.OnAfterExecute(Self);
    end;
  end;
end;

destructor TCommand.Destroy;
begin
  { 주의: 가장 먼저 끈다 — 돌고 있던 비동기 명령이 끝나며 부를 콜백이 이 객체를 만지지
    않게 한다. 취소는 협조적이라(IsCancelled 를 본문이 확인해야 한다) 지금 당장 멈추지
    않는다 — 그래서 "이미 없다"는 표식이 따로 필요하다. }
  if Assigned(FAlive) then
  begin
    FAlive.Alive := False;
  end;

  Cancel;

  // 이 명령을 참조하는 shim 의 링크를 끊고 shim 을 푼다 — 명령이 먼저 해제된 뒤(매니저 Destroy 의 FItems.Free)
  // shim(FOwner 소유라 매니저보다 오래 생존)의 DoExec 가 freed 명령을 Execute 하는 UAF 방지.
  // 주의: 링크만 끊고 두면 Remove 한 명령마다 단축키 액션이 소유자(폼)에 하나씩 쌓인다 — 확장을 싣고 내릴
  //   때마다 자란다. shim 이 먼저 죽었으면 그 소멸자가 FShim 을 비워 두므로 여기서는 산 것만 푼다.
  if Assigned(FShim) then
  begin
    var LShim := FShim;
    FShim := nil;
    LShim.Free;
  end;

  { 묶어 둔 쪽(메뉴 항목 등)에 알린다. 목록을 먼저 떼어 둔다 — 콜백이 해지를 불러도
    순회 중인 목록이 바뀌지 않게. }
  var LObservers := FFreeObservers;
  FFreeObservers := nil;
  if Assigned(LObservers) then
  begin
    try
      for var LHandler in LObservers.ToArray do
      begin
        LHandler(Self);
      end;
    finally
      LObservers.Free;
    end;
  end;

  inherited;
end;

procedure TCommand.AddFreeObserver(const AHandler: TCommandFreedEvent);
begin
  if not Assigned(AHandler) then
  begin
    Exit;
  end;

  if not Assigned(FFreeObservers) then
  begin
    FFreeObservers := TList<TCommandFreedEvent>.Create;
  end;

  FFreeObservers.Add(AHandler);
end;

procedure TCommand.RemoveFreeObserver(const AHandler: TCommandFreedEvent);
begin
  if Assigned(FFreeObservers) then
  begin
    FFreeObservers.Remove(AHandler);
  end;
end;

{$ENDREGION}


function RegisterCommand(const AId: string; const ATitle: TCommandText; const AHandler: TCommandHandler;
  const ACategory, AShortcut, AIcon, ASchema: string; AOwner: Pointer): TCommand;
begin
  if Trim(AId) = '' then
    raise ECommandError.Create('a command needs an id');
  var Index := GCommands.IndexOf(AId);
  if Index >= 0 then
  begin
    GCommands.Objects[Index].Free;
    GCommands.Delete(Index);
  end;
  Result := TCommand.Create(AId);
  Result.Title := ATitle;
  Result.Handler := AHandler;
  Result.Category := ACategory;
  Result.Shortcut := AShortcut;
  Result.IconName := AIcon;
  Result.Schema := if (ASchema = '') and Assigned(CommandSchemaFor) then CommandSchemaFor(AId) else ASchema;
  Result.Owner := AOwner;
  GCommands.AddObject(AId, Result);
  NotifyListeners;
end;

procedure UnregisterCommand(const AId: string);
begin
  var Index := GCommands.IndexOf(AId);
  if Index < 0 then
    Exit;
  GCommands.Objects[Index].Free;
  GCommands.Delete(Index);
  NotifyListeners;
end;

procedure UnregisterCommands(AOwner: Pointer);
begin
  var Removed := False;
  for var Index := GCommands.Count - 1 downto 0 do
    if TCommand(GCommands.Objects[Index]).Owner = AOwner then
    begin
      GCommands.Objects[Index].Free;
      GCommands.Delete(Index);
      Removed := True;
    end;
  if Removed then
    NotifyListeners;
end;

function FindCommand(const AId: string): TCommand;
begin
  var Index := GCommands.IndexOf(AId);
  Result := if Index >= 0 then TCommand(GCommands.Objects[Index]) else nil;
end;

function CommandIds: TArray<string>;
begin
  Result := nil;
  for var Index := 0 to GCommands.Count - 1 do
    Result := Result + [GCommands[Index]];
end;

var
  GCommandRunObserver: TProc<string>;
  GLastCommandError: string;
  GOutsideGuard: TFunc<string, TJsonObject, string>;
  { a command from outside is running: what it runs is from outside too }
  GInOutsideCommand: Boolean;

procedure SetOutsideGuard(const AGuard: TFunc<string, TJsonObject, string>);
begin
  GOutsideGuard := AGuard;
end;

procedure SetCommandRunObserver(const AObserver: TProc<string>);
begin
  GCommandRunObserver := AObserver;
end;

function RunCommand(const AId, AArgsJson: string; AFromOutside: Boolean): string; forward;

function InOutsideCommand: Boolean;
begin
  Result := GInOutsideCommand;
end;

function LastCommandError: string;
begin
  Result := GLastCommandError;
end;

function ExecuteCommand(const AId, AArgsJson: string; AFromOutside: Boolean): string;
begin
  GLastCommandError := '';
  try
    Result := RunCommand(AId, AArgsJson, AFromOutside);
  except
    on E: Exception do
    begin
      { a caller across a COM-rule boundary (a plugin) gets no message from an exception: it asks for this }
      GLastCommandError := if E.Message = '' then E.ClassName else E.Message;
      raise;
    end;
  end;
end;

function RunCommand(const AId, AArgsJson: string; AFromOutside: Boolean): string;
begin
  var Command := FindCommand(AId);
  if Command = nil then
    raise ECommandError.CreateFmt('no command "%s"', [AId]);
  { without arguments the call is the screen's (a menu, a key, a tool button): its context asked too }
  if not (if Trim(AArgsJson) = '' then Command.IsAvailable else Command.IsEnabled) then
    raise ECommandError.CreateFmt('the command "%s" cannot run now', [AId]);
  var WasOutside := GInOutsideCommand;
  var IsOutside := AFromOutside or WasOutside;
  var Call := TCommandCall.Create;
  try
    if Trim(AArgsJson) <> '' then
    begin
      Call.FArgs := ParseJsonObject(AArgsJson);
      if Call.FArgs = nil then
        raise ECommandError.CreateFmt('%s: the arguments are not a JSON object', [AId]);
    end;
    Call.FResult := Null;
    Call.FFromOutside := IsOutside;
    if IsOutside and Assigned(GOutsideGuard) then
    begin
      var Refusal := GOutsideGuard(AId, Call.FArgs);
      if Refusal <> '' then
        raise ECommandError.CreateFmt('%s: %s', [AId, Refusal]);
    end;
    GInOutsideCommand := IsOutside;
    if Assigned(GCommandRunObserver) then
      GCommandRunObserver(AId);
    try
      if Assigned(Command.Handler) then
        Command.Handler(Call)
      else
        Command.Execute;
    except
      on E: ECommandError do
        raise;
      on E: Exception do
        raise ECommandError.CreateFmt('%s: %s', [AId, E.Message]);
    end;
    Result := if Assigned(Call.FResultDoc) then Call.FResultDoc.ToJSON(True) else JsonValueText(Call.FResult);
  finally
    GInOutsideCommand := WasOutside;
    Call.Free;
  end;
end;

function CommandForShortcut(const AShortcut: string): TCommand;
begin
  if Trim(AShortcut) = '' then
    Exit(nil);
  for var Index := 0 to GCommands.Count - 1 do
    if SameText(TCommand(GCommands.Objects[Index]).Shortcut, AShortcut) then
      Exit(TCommand(GCommands.Objects[Index]));
  Result := nil;
end;

function KeyShortcutText(AKey: Word; AShift, ACtrl, AAlt: Boolean): string;
begin
  var Name := '';
  case AKey of
    $70..$7B: Name := 'F' + IntToStr(AKey - $70 + 1);       { VK_F1..VK_F12 }
    $0D: Name := 'Enter';
    $2E: Name := 'Del';
    $23: Name := 'End';
    Ord('0')..Ord('9'), Ord('A')..Ord('Z'): Name := Chr(AKey);
    { the moving and other named keys (Alt+Up, Shift+Ctrl+Space, Ctrl+Tab) }
    $09: Name := 'Tab';
    $1B: Name := 'Esc';
    $20: Name := 'Space';
    $21: Name := 'PgUp';
    $22: Name := 'PgDn';
    $24: Name := 'Home';
    $25: Name := 'Left';
    $26: Name := 'Up';
    $27: Name := 'Right';
    $28: Name := 'Down';
    $2D: Name := 'Ins';
    { the punctuation keys menus name: Ctrl+. (IDE Insight), Ctrl+/ (comment) }
    $BA: Name := ';';
    $BB: Name := '=';
    $BC: Name := ',';
    $BD: Name := '-';
    $BE: Name := '.';
    $BF: Name := '/';
  else
    Exit('');
  end;
  Result := '';
  if AShift then Result := Result + 'Shift+';
  if ACtrl then Result := Result + 'Ctrl+';
  if AAlt then Result := Result + 'Alt+';
  Result := Result + Name;
end;

function RunKeyShortcut(AKey: Word; AShift, ACtrl, AAlt: Boolean): Boolean;
begin
  var Command := CommandForShortcut(KeyShortcutText(AKey, AShift, ACtrl, AAlt));
  { as RunCommand asks of the screen's calls: only enabled, a key with nothing to do (Ctrl+Z on a form not changed)
    raised an error }
  Result := Assigned(Command) and Command.IsAvailable;
  if Result then
    ExecuteCommand(Command.Name);
end;

procedure RunCommandFromScreen(const AId: string);
begin
  var Command := FindCommand(AId);
  if not Assigned(Command) or Command.IsAvailable then
    ExecuteCommand(AId);
end;

function CommandsJson: string;
begin
  var List := TJsonArray.Create;
  try
    for var Index := 0 to GCommands.Count - 1 do
    begin
      var Command := TCommand(GCommands.Objects[Index]);
      List.Add(JsonObjectOf(['id', Command.Name, 'title', Command.Caption, 'category', Command.Category,
        'shortcut', Command.Shortcut, 'icon', Command.IconName, 'enabled', Command.IsEnabled,
        'schema', ParseJsonObject(Command.Schema)]));
    end;
    Result := List.ToJSON(True);
  finally
    List.Free;
  end;
end;

var
  CommandsResStrings: array[0..1] of TResStringItem;

initialization
  CommandsResStrings[0].Res := @SCommandAsyncOnDisposedFailedFormat; CommandsResStrings[0].Name := 'SCommandAsyncOnDisposedFailedFormat';
  CommandsResStrings[1].Res := @SCommandExecuteFailedFormat; CommandsResStrings[1].Name := 'SCommandExecuteFailedFormat';
  RegisterLangStrings('Vcl.Commands', CommandsResStrings);
  GCommands := TStringList.Create;
  GCommands.Sorted := True;
  GCommands.CaseSensitive := False;

finalization
  for var Index := 0 to GCommands.Count - 1 do
    GCommands.Objects[Index].Free;
  GCommands.Free;
  UnregisterLangStrings(CommandsResStrings);

end.
