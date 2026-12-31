/// <summary>
///   Keymap system: provides only the mechanism to register and look up shortcut presets (IDE style etc.).
/// </summary>
/// <remarks>
///   <para>Warning: there are no built-in presets. The registry starts empty, and the app decides which
///   keys go to which commands. Registering a particular app's preset in <c>initialization</c> would make every
///   app linking FBControls inherit someone else's keymap that it does not use.</para>
///
///   <para>An app registers like this:</para>
///   <code>
///   Keymaps.Define('default', '내 앱 (기본)', [
///     TKeyChordBinding.Make('file.save', 'Ctrl+S'),
///     TKeyChordBinding.Make('file.open', 'Ctrl+O')
///   ]);
///   </code>
///
///   <para>A registered preset is applied with <c>TCommandManager.ApplyKeymap(name)</c>.
///   Warning: with no preset at all, <c>ApplyKeymap</c> does nothing (no exception) —
///   commands keep the shortcuts they received in <c>Commands.Add</c>.</para>
/// </remarks>
unit Vcl.Keymap;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>
  ///   Keymap entry: command name → shortcut
  /// </summary>
  TKeymapEntry = record
    Command: string;
    Shortcut: string;
  end;

  /// <summary>
  ///   One binding pair for keymap definition. Used to describe a preset at once with an array literal.
  /// </summary>
  TKeyChordBinding = record
    Command: string;
    Shortcut: string;
    /// <summary>Creates one binding.</summary>
    /// <param name="ACommand">Command name (e.g. <c>file.save</c>).</param>
    /// <param name="AShortcut">Shortcut string. An empty string means unassigned.</param>
    class function Make(const ACommand, AShortcut: string): TKeyChordBinding; static;
  end;

  /// <summary>
  ///   Keymap preset
  /// </summary>
  TKeymap = class
  private
    FDisplayName: string;
    FEntries: TList<TKeymapEntry>;
    FName: string;
  public
    constructor Create(const AName, ADisplayName: string);
    destructor Destroy; override;

    /// <summary>Adds a command and shortcut pair at the end of the keymap.</summary>
    /// <param name="AShortcut">Shortcut string. An empty string means unassigned.</param>
    procedure Add(const ACommand, AShortcut: string);
    /// <summary>Adds an array of bindings at once.</summary>
    /// <param name="ABindings">Array of command and shortcut pairs.</param>
    procedure AddRange(const ABindings: array of TKeyChordBinding);
    /// <summary>Returns the number of bindings added to the keymap, including duplicate commands.</summary>
    function  Count: Integer;
    /// <summary>Returns the command and shortcut pair at the 0-based position in adding order.</summary>
    function  Entry(AIndex: Integer): TKeymapEntry;
    /// <summary>Finds the shortcut ignoring command name case.</summary>
    /// <returns>An empty string if there is no matching binding or the shortcut is unassigned.</returns>
    /// <remarks>Warning: if the same command was added several times, only the first binding's shortcut is returned.</remarks>
    function  GetShortcut(const ACommand: string): string;

    /// <summary>Preset name to show on settings screens.</summary>
    property DisplayName: string read FDisplayName;
    /// <summary>Identifier used to find the preset in the registry.</summary>
    property Name: string read FName;
  end;

  /// <summary>
  ///   Keymap registry. Registers and looks up presets.
  /// </summary>
  TKeymapRegistry = class
  private
    FKeymaps: TObjectList<TKeymap>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Removes all registered presets.</summary>
    /// <remarks>Used when swapping the whole keymap set (such as re-reading from settings).</remarks>
    procedure Clear;
    /// <summary>
    ///   Creates a preset, registers it and returns it (create + AddRange + Register at once).
    /// </summary>
    /// <param name="AName">Preset identifier (e.g. <c>vscode</c>).</param>
    /// <param name="ADisplayName">Name to show on settings screens.</param>
    /// <param name="ABindings">Array of command and shortcut pairs.</param>
    /// <returns>The registered preset. The registry owns it.</returns>
    function Define(const AName, ADisplayName: string;
      const ABindings: array of TKeyChordBinding): TKeymap;
    /// <summary>Finds a registered keymap ignoring preset identifier case.</summary>
    /// <returns>The matching preset. <c>nil</c> if none.</returns>
    /// <remarks>Warning: if several presets are registered with the same identifier, the first registered is returned.</remarks>
    function Find(const AName: string): TKeymap;
    /// <summary>Returns the number of keymap presets registered in the registry.</summary>
    function GetCount: Integer;
    /// <summary>Returns the keymap preset at the 0-based position in registration order.</summary>
    function GetKeymap(AIndex: Integer): TKeymap;
    /// <summary>Adds a keymap preset at the end of the registry and takes ownership.</summary>
    procedure Register(AKeymap: TKeymap);
  end;

/// <summary>
///   Global keymap registry
/// </summary>
function Keymaps: TKeymapRegistry;

implementation

var
  GRegistry: TKeymapRegistry;

{$REGION 'Standalone'}
function Keymaps: TKeymapRegistry;
begin
  Result := GRegistry;
end;

class function TKeyChordBinding.Make(const ACommand, AShortcut: string): TKeyChordBinding;
begin
  Result.Command := ACommand;
  Result.Shortcut := AShortcut;
end;
{$ENDREGION}

{$REGION 'TKeymap'}
constructor TKeymap.Create(const AName, ADisplayName: string);
begin
  inherited Create;
  FName := AName;
  FDisplayName := ADisplayName;
  FEntries := TList<TKeymapEntry>.Create;
end;

destructor TKeymap.Destroy;
begin
  FEntries.Free;

  inherited;
end;

procedure TKeymap.Add(const ACommand, AShortcut: string);
begin
  var LE: TKeymapEntry;
  LE.Command := ACommand;
  LE.Shortcut := AShortcut;
  FEntries.Add(LE);
end;

procedure TKeymap.AddRange(const ABindings: array of TKeyChordBinding);
begin
  for var I := Low(ABindings) to High(ABindings) do
  begin
    Add(ABindings[I].Command, ABindings[I].Shortcut);
  end;
end;

function TKeymap.Count: Integer;
begin
  Result := FEntries.Count;
end;

function TKeymap.Entry(AIndex: Integer): TKeymapEntry;
begin
  Result := FEntries[AIndex];
end;

function TKeymap.GetShortcut(const ACommand: string): string;
begin
  Result := '';
  for var I := 0 to FEntries.Count - 1 do
  begin
    if SameText(FEntries[I].Command, ACommand) then
      Exit(FEntries[I].Shortcut);
  end;
end;
{$ENDREGION}

{$REGION 'TKeymapRegistry'}
constructor TKeymapRegistry.Create;
begin
  inherited;
  FKeymaps := TObjectList<TKeymap>.Create(True);
end;

destructor TKeymapRegistry.Destroy;
begin
  FKeymaps.Free;

  inherited;
end;

procedure TKeymapRegistry.Clear;
begin
  FKeymaps.Clear;   { TObjectList — 소유 인스턴스도 함께 해제된다. }
end;

function TKeymapRegistry.Define(const AName, ADisplayName: string;
  const ABindings: array of TKeyChordBinding): TKeymap;
begin
  Result := TKeymap.Create(AName, ADisplayName);
  Result.AddRange(ABindings);
  Register(Result);
end;

function TKeymapRegistry.Find(const AName: string): TKeymap;
begin
  Result := nil;
  for var I := 0 to FKeymaps.Count - 1 do
  begin
    if SameText(FKeymaps[I].Name, AName) then
      Exit(FKeymaps[I]);
  end;
end;

function TKeymapRegistry.GetCount: Integer;
begin
  Result := FKeymaps.Count;
end;

function TKeymapRegistry.GetKeymap(AIndex: Integer): TKeymap;
begin
  Result := FKeymaps[AIndex];
end;

procedure TKeymapRegistry.Register(AKeymap: TKeymap);
begin
  FKeymaps.Add(AKeymap);
end;
{$ENDREGION}

initialization
  { 주의: 내장 프리셋을 등록하지 않는다 — 레지스트리는 <b>비어 있는 채로</b> 시작한다.
    여기서 등록하면 FBControls 를 링크하는 <b>모든 앱</b>이 남의 키맵을 물려받는다. }
  GRegistry := TKeymapRegistry.Create;

finalization
  GRegistry.Free;

end.
