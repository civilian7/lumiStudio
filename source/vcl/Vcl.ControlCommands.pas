/// <summary>
///   Contract by which a control offers its own list of commands. A dedicated toolbar (<c>TControlToolBar</c>) and
///   the default context menu only show this list and do not know the kind of control.
/// </summary>
unit Vcl.ControlCommands;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.Json,
  Vcl.ActionList,
  Vcl.WinControls,
  Vcl.Bar,
  Vcl.ActionTargets,
  Vcl.StdActns;
{$ENDREGION}

type
  /// <summary>Where a command appears by itself. If empty, it is only in the list and appears only if written in
/// <c>TControlToolBar.Commands</c>.</summary>
  TCommandPlace = (cpToolBar, cpMenu);
  TCommandPlaces = set of TCommandPlace;

  /// <summary>Question: can it be done, is it on.</summary>
  TCommandAsk = reference to function: Boolean;

  /// <summary>Kind of value received when called with JSON.</summary>
  TCommandParamKind = (pkText, pkNumber, pkSwitch);

  /// <summary>Description of one value received when called with JSON.</summary>
  TCommandParam = record
    Name: string;
    Kind: TCommandParamKind;
    Description: string;
    IsRequired: Boolean;
    { Values that can be chosen. Any value if empty }
    Choices: TArray<string>;
  end;

  /// <summary>What happens when called with JSON. Values are passed after their names and kinds are checked. Put what
/// is to be returned in <c>AResult</c>.</summary>
  TControlCall = reference to procedure(AParams, AResult: TJsonObject);

  /// <summary>Lambda that fills the values for a command or reads the command's result. The object lives only during
/// the call.</summary>
  TCommandJson = reference to procedure(AJson: TJsonObject);

  /// <summary>One command of the list.</summary>
  TControlCommand = class
  private
    FAction: TCustomAction;
    FFolder: string;
    FFolderCaption: string;
    FFolderIcon: string;
    FId: string;
    FKeys: string;
    FPlaces: TCommandPlaces;
    FStartsGroup: Boolean;
    FHidesWhenOff: Boolean;
    FNeedsUser: Boolean;
    FIsCallOnly: Boolean;
    FParams: TArray<TCommandParam>;
    FCall: TControlCall;
  public
    /// <summary>Adds a value to be received when called with JSON.</summary>
    /// <returns>Itself, for chaining.</returns>
    function Param(const AName: string; AKind: TCommandParamKind; const ADescription: string; AIsRequired: Boolean = True;
      const AChoices: TArray<string> = nil): TControlCommand;
    /// <summary>Action with caption, icon, state and execution. The list owns it.</summary>
    property Action: TCustomAction read FAction;
    /// <summary>Unchanging name. It is the name written in <c>TControlToolBar.Commands</c>.</summary>
    property Id: string read FId;
    /// <summary>Name of the group (drop-down, submenu) it is in. An empty string if none.</summary>
    property Folder: string read FFolder;
    property FolderCaption: string read FFolderCaption;
    property FolderIcon: string read FFolderIcon;
    /// <summary>Shortcut text shown in the menu and hint. Display only: the control handles the keys itself.</summary>
    property Keys: string read FKeys write FKeys;
    /// <summary>Where it appears by itself.</summary>
    property Places: TCommandPlaces read FPlaces write FPlaces;
    /// <summary>Puts a separator before it.</summary>
    property StartsGroup: Boolean read FStartsGroup;
    /// <summary>In menus, removed rather than left dimmed when it cannot be done.</summary>
    property HidesWhenOff: Boolean read FHidesWhenOff write FHidesWhenOff;
    /// <summary>A command a person must do on screen (it asks, opens a window, or deletes). It is not run through JSON.
/// </summary>
    property NeedsUser: Boolean read FNeedsUser write FNeedsUser;
    /// <summary>Command called only through JSON: it needs values, so it cannot be a button.</summary>
    property IsCallOnly: Boolean read FIsCallOnly;
  end;

  /// <summary>Command list of one control. Appears in the order added.</summary>
  TControlCommands = class
  private
    FControl: TControl;
    FItems: TObjectList<TControlCommand>;
    FFolder: string;
    FFolderCaption: string;
    FFolderIcon: string;
    FLine: Boolean;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TControlCommand;
    procedure AddProbe(const AId: string; AAction: TControlAction; const AKeys: string = '');
  public
    /// <param name="AControl">Control that receives the commands.</param>
    constructor Create(AControl: TControl);
    destructor Destroy; override;
    /// <summary>Adds an action. This list owns the action, and its target is fixed to this control.</summary>
    /// <param name="AId">Unchanging name. An exception if it already exists.</param>
    /// <param name="AAction">Action with the command set up.</param>
    /// <param name="APlaces">Where it appears by itself.</param>
    /// <param name="AKeys">Shortcut text to show.</param>
    /// <returns>The added command.</returns>
    function Add(const AId: string; AAction: TControlAction; APlaces: TCommandPlaces = [cpToolBar, cpMenu];
      const AKeys: string = ''): TControlCommand; overload;
    /// <summary>Adds a command in code without an action class.</summary>
    /// <param name="ACan">Whether it can be done. Always if nil.</param>
    /// <param name="AIsOn">Whether it is on (check mark). If nil, it is not a command that toggles.</param>
    function Add(const AId, ACaption, AIconName: string; const ARun: TProc; const ACan: TCommandAsk = nil;
      const AIsOn: TCommandAsk = nil; APlaces: TCommandPlaces = [cpToolBar, cpMenu]; const AKeys: string = ''): TControlCommand; overload;
    /// <summary>Adds a command called only through JSON. It does not appear in toolbars or menus. Chain the values to
/// receive with <c>Param</c>.</summary>
    function AddCall(const AId, ACaption: string; const ACall: TControlCall; const ACan: TCommandAsk = nil): TControlCommand;
    /// <summary>Puts a separator before the next command.</summary>
    procedure Line;
    /// <summary>Puts the commands from the next one up to <see cref="CloseFolder"/> into one drop-down (a submenu in
/// menus).</summary>
    procedure OpenFolder(const AId, ACaption, AIconName: string);
    procedure CloseFolder;
    /// <summary>Adds the "export" group.</summary>
    /// <param name="AFormats">Formats to include.</param>
    procedure AddExport(const AFormats: array of TExportFormat);
    /// <summary>
    ///   Makes and adds commands from the contracts the control implements (edit, undo, find, view, navigation,
    ///   content, export, print).
    ///   Commands that were never once possible are not shown.
    /// </summary>
    procedure AddStandard;
    /// <summary>Adds a command (<c>ExportFile</c>) that takes a file name and format and exports without opening a
/// window. An existing file is overwritten only when <c>overwrite</c> is true.</summary>
    procedure AddExportCall(const AFormats: array of TExportFormat);
    /// <summary>Describes all commands as JSON: name, caption, whether it can be done now, values it receives
/// (JSON Schema).</summary>
    function Describe: string;
    /// <summary>Runs a command by name. Raises no exception and returns the result as JSON.</summary>
    /// <param name="AId">Command name.</param>
    /// <param name="AParams">JSON object holding the values. Leave empty if there is nothing to receive.</param>
    /// <returns><c>{"ok":true, …}</c> or <c>{"ok":false,"error":"reason"}</c>.</returns>
    /// <remarks>Warning: call only on the main thread. Called from another thread, it does not run and returns an
    ///   error.</remarks>
    function Execute(const AId: string; const AParams: string = ''): string; overload;
    /// <summary>Fills the values with a lambda, runs, and receives the result with a lambda too.</summary>
    /// <param name="AFill">Fills the values. nil if the command receives none.</param>
    /// <param name="ADone">Reads the result. Called even on failure, with <c>ok</c> false and the reason in
    ///   <c>error</c>. Called on the same thread after execution ends.</param>
    /// <returns>True if it was run.</returns>
    function Execute(const AId: string; const AFill: TCommandJson; const ADone: TCommandJson = nil): Boolean; overload;
    /// <summary>Runs with JSON text and receives the result with a lambda.</summary>
    /// <returns>True if it was run.</returns>
    function Execute(const AId, AParams: string; const ADone: TCommandJson): Boolean; overload;
    /// <summary>Finds by name. nil if none.</summary>
    function Find(const AId: string): TControlCommand;
    property Control: TControl read FControl;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TControlCommand read GetItem; default;
  end;

  /// <summary>
  ///   Contract of a control that offers its own command list. Implementing it, just assigning it to the
  ///   <c>Control</c> of a <c>TControlToolBar</c> fills the buttons, and the default context menu appears when there
  ///   is no <c>PopupMenu</c>.
  /// </summary>
  ICommandProvider = interface
    ['{C2D4B6A8-3E51-4F7C-9B20-6A8E1D5F7C93}']
    /// <summary>Fills the list.</summary>
    procedure ListCommands(AList: TControlCommands);
    /// <summary>Whether this list's menu is shown on right click. A control that shows its own menu is False.</summary>
    function ShowsDefaultMenu: Boolean;
  end;

/// <summary>Makes the command list of a control. If it is not an <see cref="ICommandProvider"/>, it is made from
/// the contracts it implements.</summary>
/// <param name="AControl">Control. An empty list if nil.</param>
/// <returns>List. The caller frees it.</returns>
function CommandsOf(AControl: TControl): TControlCommands;

/// <summary>Describes the commands of a control as JSON. See <see cref="TControlCommands.Describe"/>.</summary>
function DescribeControlCommands(AControl: TControl): string;

/// <summary>
///   Runs a command of a control by name and JSON values: the entry for scripts, AI and remote calls. Example:
///   <c>ExecuteControlCommand(Grid1, 'Sort', '{"column":"금액"}')</c>.
/// </summary>
/// <returns>See <see cref="TControlCommands.Execute"/>.</returns>
function ExecuteControlCommand(AControl: TControl; const AId: string; const AParams: string = ''): string; overload;

/// <summary>Fills the values with a lambda, runs, and receives the result with a lambda too.</summary>
/// <returns>True if it was run. The reason is in <c>error</c> of <c>ADone</c>.</returns>
/// <example>
///   <code>
///   ExecuteControlCommand(Grid1, 'Sort',
///     procedure(P: TJsonObject) begin P.S['column'] := 'Amount'; end);
///   </code>
/// </example>
function ExecuteControlCommand(AControl: TControl; const AId: string; const AFill: TCommandJson;
  const ADone: TCommandJson = nil): Boolean; overload;

/// <summary>Runs with JSON text and receives the result with a lambda.</summary>
/// <returns>True if it was run.</returns>
function ExecuteControlCommand(AControl: TControl; const AId, AParams: string; const ADone: TCommandJson): Boolean; overload;

/// <summary>
///   Opens a control's commands as app commands (<c>Vcl.Commands</c>). When the app turns on
///   <c>Vcl.CommandServer</c>, AI (MCP) and other programs call them with <c>control.list</c> (opened controls),
///   <c>control.commands</c> (commands that can be done and the values they receive) and <c>control.run</c> (run).
/// </summary>
/// <param name="AControl">Control to open. Closed by itself when freed.</param>
/// <param name="AName">Name to call it by. If empty, the control's <c>Name</c>.</param>
/// <remarks>Warning: only controls opened this way are visible from outside. A grid's contents become readable too,
/// so open only what may be opened.</remarks>
/// <exception cref="EArgumentException">When there is no name or another control already uses the name.</exception>
procedure PublishControl(AControl: TControl; const AName: string = '');

/// <summary>Closes a control opened with <see cref="PublishControl"/>.</summary>
procedure UnpublishControl(AControl: TControl);

/// <summary>Adds the commands of the list that appear in menus to the menu. The list must outlive the items.
/// </summary>
procedure FillCommandMenu(AMenu: TPopupMenu; AList: TControlCommands);

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Winapi.Windows,
  Vcl.Commands,
  Vcl.Controls,
  Vcl.EditTarget,
  Vcl.WinForms,
  Vcl.Printers;
{$ENDREGION}

type
  { a command that is code, not a class of its own }
  TRunAction = class(TControlAction)
  private
    FRun: TProc;
    FCan: TCommandAsk;
    FIsOn: TCommandAsk;
  protected
    function TargetClass: TControlClass; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

  { a command of a contract: whether the control knows it at all shows only when it can be done for the first time }
  TProbeAction = class(TControlAction)
  private
    FInner: TControlAction;
    FWasOn: Boolean;
  protected
    function TargetClass: TControlClass; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

function TRunAction.TargetClass: TControlClass;
begin
  Result := TControl;
end;

procedure TRunAction.UpdateTarget(Target: TObject);
begin
  Enabled := not Assigned(FCan) or FCan();
  if Assigned(FIsOn) then
    Checked := FIsOn();
end;

procedure TRunAction.ExecuteTarget(Target: TObject);
begin
  FRun();
end;

function TProbeAction.TargetClass: TControlClass;
begin
  Result := TControl;
end;

procedure TProbeAction.UpdateTarget(Target: TObject);
begin
  FInner.UpdateTarget(Target);
  Enabled := FInner.Enabled;
  FWasOn := FWasOn or Enabled;
  Visible := FWasOn or (csDesigning in Control.ComponentState);
end;

procedure TProbeAction.ExecuteTarget(Target: TObject);
begin
  FInner.ExecuteTarget(Target);
end;

{ ---- TControlCommand ---- }

function TControlCommand.Param(const AName: string; AKind: TCommandParamKind; const ADescription: string;
  AIsRequired: Boolean; const AChoices: TArray<string>): TControlCommand;
begin
  var Item: TCommandParam;
  Item.Name := AName;
  Item.Kind := AKind;
  Item.Description := ADescription;
  Item.IsRequired := AIsRequired;
  Item.Choices := AChoices;
  FParams := FParams + [Item];
  Result := Self;
end;

{ ---- TControlCommands ---- }

constructor TControlCommands.Create(AControl: TControl);
begin
  inherited Create;
  FControl := AControl;
  FItems := TObjectList<TControlCommand>.Create(True);
end;

destructor TControlCommands.Destroy;
begin
  if Assigned(FItems) then
    for var I := 0 to FItems.Count - 1 do
      FItems[I].FAction.Free;
  FItems.Free;
  inherited;
end;

function TControlCommands.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TControlCommands.GetItem(AIndex: Integer): TControlCommand;
begin
  Result := FItems[AIndex];
end;

function TControlCommands.Find(const AId: string): TControlCommand;
begin
  for var I := 0 to FItems.Count - 1 do
    if SameText(FItems[I].FId, AId) then
      Exit(FItems[I]);
  Result := nil;
end;

function TControlCommands.Add(const AId: string; AAction: TControlAction; APlaces: TCommandPlaces;
  const AKeys: string): TControlCommand;
begin
  if (AId = '') or Assigned(Find(AId)) then
  begin
    AAction.Free;
    raise EArgumentException.CreateFmt(SLangDef('action.commands.twice', '명령 이름이 비었거나 이미 있습니다: %s'), [AId]);
  end;
  AAction.Control := FControl;
  Result := TControlCommand.Create;
  Result.FId := AId;
  Result.FAction := AAction;
  Result.FPlaces := APlaces;
  Result.FKeys := AKeys;
  Result.FStartsGroup := FLine;
  Result.FFolder := FFolder;
  Result.FFolderCaption := FFolderCaption;
  Result.FFolderIcon := FFolderIcon;
  FLine := False;
  FItems.Add(Result);
end;

function TControlCommands.Add(const AId, ACaption, AIconName: string; const ARun: TProc; const ACan, AIsOn: TCommandAsk;
  APlaces: TCommandPlaces; const AKeys: string): TControlCommand;
begin
  var Action := TRunAction.Create(nil);
  Action.FRun := ARun;
  Action.FCan := ACan;
  Action.FIsOn := AIsOn;
  ApplyDefaultCaption(Action, '', ACaption);
  ApplyDefaultIcon(Action, '', AIconName);
  Result := Add(AId, Action, APlaces, AKeys);
end;

function TControlCommands.AddCall(const AId, ACaption: string; const ACall: TControlCall;
  const ACan: TCommandAsk): TControlCommand;
begin
  Result := Add(AId, ACaption, '',
    procedure
    begin
    end, ACan, nil, []);
  Result.FCall := ACall;
  Result.FIsCallOnly := True;
end;

procedure TControlCommands.Line;
begin
  FLine := FItems.Count > 0;
end;

procedure TControlCommands.OpenFolder(const AId, ACaption, AIconName: string);
begin
  FFolder := AId;
  FFolderCaption := ACaption;
  FFolderIcon := AIconName;
end;

procedure TControlCommands.CloseFolder;
begin
  OpenFolder('', '', '');
end;

const
  ExportNames: array[TExportFormat] of string = ('', 'Csv', 'Xlsx', 'Html', 'Png', 'Svg', 'Json', 'Markdown');

procedure TControlCommands.AddExport(const AFormats: array of TExportFormat);
begin
  OpenFolder('Export', SLangDef('action.commands.export', '내보내기'), 'export');
  for var I := Low(AFormats) to High(AFormats) do
  begin
    var Action := TExportAction.Create(nil);
    Action.Command := AFormats[I];
    Add('Export' + ExportNames[AFormats[I]], Action).NeedsUser := True;
  end;
  CloseFolder;
  AddExportCall(AFormats);
end;

procedure SaveControl(AControl: TControl; AParams, AResult: TJsonObject);
begin
  var Target: IExportTarget;
  if not Supports(AControl, IExportTarget, Target) then
    Exit;
  for var Format := Succ(Low(TExportFormat)) to High(TExportFormat) do
    if SameText(ExportNames[Format], AParams.S['format']) then
    begin
      var FileName := AParams.S['file'];
      if not Target.CanExport(Format) then
        raise EInvalidOperation.Create(SLangDef('action.commands.cannotnow', '지금은 할 수 없습니다'));
      if FileExists(FileName) and not AParams.B['overwrite'] then
        raise EInvalidOperation.CreateFmt(SLangDef('action.commands.exists', '파일이 이미 있습니다: %s'), [FileName]);
      Target.ExportFile(Format, FileName);
      AResult.S['file'] := FileName;
    end;
end;

procedure TControlCommands.AddExportCall(const AFormats: array of TExportFormat);
begin
  var Choices: TArray<string> := nil;
  for var I := Low(AFormats) to High(AFormats) do
    Choices := Choices + [ExportNames[AFormats[I]].ToLower];
  AddCall('ExportFile', SLangDef('action.commands.export', '내보내기'),
    procedure(AParams, AResult: TJsonObject)
    begin
      SaveControl(FControl, AParams, AResult);
    end).
    Param('format', pkText, 'File format', True, Choices).
    Param('file', pkText, 'Full path of the file to write').
    Param('overwrite', pkSwitch, 'Replace a file that is already there', False);
end;

{ ---- by name and JSON ---- }

function TControlCommands.Describe: string;
const
  Kinds: array[TCommandParamKind] of string = ('string', 'number', 'boolean');
begin
  var Root := TJsonObject.Create;
  try
    Root.S['control'] := FControl.Name;
    Root.S['class'] := FControl.ClassName;
    for var I := 0 to FItems.Count - 1 do
    begin
      var Command := FItems[I];
      Command.FAction.UpdateTarget(FControl);
      var Item := Root.A['commands'].AddObject;
      Item.S['name'] := Command.FId;
      Item.S['caption'] := Command.FAction.Caption;
      Item.B['enabled'] := Command.FAction.Enabled;
      if Command.FAction.Checked then
        Item.B['checked'] := True;
      if Command.FNeedsUser then
        Item.B['needsUser'] := True;
      { as MCP and JSON Schema write it }
      var Schema := Item.O['inputSchema'];
      Schema.S['type'] := 'object';
      Schema.B['additionalProperties'] := False;
      for var J := 0 to High(Command.FParams) do
      begin
        var One := Command.FParams[J];
        var Shape := Schema.O['properties'].O[One.Name];
        Shape.S['type'] := Kinds[One.Kind];
        Shape.S['description'] := One.Description;
        for var K := 0 to High(One.Choices) do
          Shape.A['enum'].Add(One.Choices[K]);
        if One.IsRequired then
          Schema.A['required'].Add(One.Name);
      end;
    end;
    Result := Root.ToJSON(True);
  finally
    Root.Free;
  end;
end;

{ '' or what is wrong with the values }
function ProblemOf(ACommand: TControlCommand; AParams: TJsonObject): string;
begin
  for var I := 0 to AParams.Count - 1 do
  begin
    var IsKnown := False;
    for var J := 0 to High(ACommand.FParams) do
      IsKnown := IsKnown or (ACommand.FParams[J].Name = AParams.Names[I]);
    if not IsKnown then
      Exit(Format(SLangDef('action.commands.unknownparam', '모르는 파라미터입니다: %s'), [AParams.Names[I]]));
  end;
  for var J := 0 to High(ACommand.FParams) do
  begin
    var One := ACommand.FParams[J];
    if not AParams.Contains(One.Name) then
    begin
      if One.IsRequired then
        Exit(Format(SLangDef('action.commands.missingparam', '파라미터가 없습니다: %s'), [One.Name]));
      Continue;
    end;
    var Kind := AParams.Types[One.Name];
    var Fits := False;
    case One.Kind of
      pkText: Fits := Kind = jdtString;
      pkNumber: Fits := Kind in [jdtInt, jdtLong, jdtULong, jdtFloat];
      pkSwitch: Fits := Kind = jdtBool;
    end;
    if Fits and (Length(One.Choices) > 0) then
    begin
      Fits := False;
      for var K := 0 to High(One.Choices) do
        Fits := Fits or SameText(One.Choices[K], AParams.S[One.Name]);
    end;
    if not Fits then
      Exit(Format(SLangDef('action.commands.wrongparam', '파라미터 값이 맞지 않습니다: %s'), [One.Name]));
  end;
  Result := '';
end;

function TControlCommands.Execute(const AId, AParams: string): string;

  procedure Run(AResult: TJsonObject);
  begin
    if GetCurrentThreadId <> MainThreadID then
      raise EInvalidOperation.Create(SLangDef('action.commands.thread', '주 스레드에서만 실행할 수 있습니다'));
    var Command := Find(AId);
    if Command = nil then
      raise EInvalidOperation.CreateFmt(SLangDef('action.commands.unknown', '없는 명령입니다: %s'), [AId]);
    if Command.FNeedsUser then
      raise EInvalidOperation.CreateFmt(SLangDef('action.commands.needsuser', '사용자가 화면에서 직접 해야 하는 명령입니다: %s'), [AId]);
    var Text := AParams.Trim;
    if Text = '' then
      Text := '{}';
    var Parsed := TJsonBaseObject.Parse(Text);
    try
      if not (Parsed is TJsonObject) then
        raise EInvalidOperation.Create(SLangDef('action.commands.notobject', '파라미터는 JSON 객체여야 합니다'));
      var Problem := ProblemOf(Command, TJsonObject(Parsed));
      if Problem <> '' then
        raise EInvalidOperation.Create(Problem);
      Command.FAction.UpdateTarget(FControl);
      if not Command.FAction.Enabled then
        raise EInvalidOperation.Create(SLangDef('action.commands.cannotnow', '지금은 할 수 없습니다'));
      if Assigned(Command.FCall) then
        Command.FCall(TJsonObject(Parsed), AResult)
      else if not Command.FAction.Execute then
        raise EInvalidOperation.Create(SLangDef('action.commands.cannotnow', '지금은 할 수 없습니다'));
    finally
      Parsed.Free;
    end;
  end;

begin
  var Answer := TJsonObject.Create;
  try
    try
      Answer.B['ok'] := True;
      Run(Answer);
    except
      on E: Exception do
      begin
        Answer.Clear;
        Answer.B['ok'] := False;
        Answer.S['error'] := E.Message;
      end;
    end;
    Result := Answer.ToJSON(True);
  finally
    Answer.Free;
  end;
end;

function TControlCommands.Execute(const AId, AParams: string; const ADone: TCommandJson): Boolean;
begin
  var Answer := TJsonBaseObject.Parse(Execute(AId, AParams)) as TJsonObject;
  try
    Result := Answer.B['ok'];
    if Assigned(ADone) then
      ADone(Answer);
  finally
    Answer.Free;
  end;
end;

function TControlCommands.Execute(const AId: string; const AFill, ADone: TCommandJson): Boolean;
begin
  var Params := TJsonObject.Create;
  try
    if Assigned(AFill) then
      AFill(Params);
    Result := Execute(AId, Params.ToJSON(True), ADone);
  finally
    Params.Free;
  end;
end;

function DescribeControlCommands(AControl: TControl): string;
begin
  var List := CommandsOf(AControl);
  try
    Result := List.Describe;
  finally
    List.Free;
  end;
end;

function ExecuteControlCommand(AControl: TControl; const AId, AParams: string): string;
begin
  var List := CommandsOf(AControl);
  try
    Result := List.Execute(AId, AParams);
  finally
    List.Free;
  end;
end;

procedure TControlCommands.AddProbe(const AId: string; AAction: TControlAction; const AKeys: string);
begin
  if Assigned(Find(AId)) then
  begin
    AAction.Free;
    Exit;
  end;
  var Probe := TProbeAction.Create(nil);
  Probe.FInner := AAction;
  { goes with the one that wraps it }
  Probe.InsertComponent(AAction);
  AAction.Control := FControl;
  Probe.Caption := AAction.Caption;
  Probe.Hint := AAction.Hint;
  Probe.ImageName := AAction.ImageName;
  var Command := Add(AId, Probe, [cpToolBar, cpMenu], AKeys);
  Command.HidesWhenOff := True;
  { these ask, open a window or take something away }
  Command.NeedsUser := (AAction is TExportAction) or (AAction is TPrintAction) or (AAction is TFindAction) or
    (AId = 'Clear') or (AId = 'Delete');
end;

procedure TControlCommands.AddStandard;

  procedure Edit(const AId: string; ACommand: TEditCommand; const AKeys: string);
  begin
    var Action := TEditAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action, AKeys);
  end;

  procedure View(const AId: string; ACommand: TViewCommand);
  begin
    var Action := TViewAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action);
  end;

  procedure Navigate(const AId: string; ACommand: TNavigateCommand);
  begin
    var Action := TNavigateAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action);
  end;

  procedure Search(const AId: string; ACommand: TFindCommand; const AKeys: string);
  begin
    var Action := TFindAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action, AKeys);
  end;

  procedure Content(const AId: string; ACommand: TContentCommand);
  begin
    var Action := TContentAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action);
  end;

  procedure Save(const AId: string; AFormat: TExportFormat);
  begin
    var Action := TExportAction.Create(nil);
    Action.Command := AFormat;
    AddProbe(AId, Action);
  end;

  procedure Print(const AId: string; ACommand: TPrintCommand);
  begin
    var Action := TPrintAction.Create(nil);
    Action.Command := ACommand;
    AddProbe(AId, Action);
  end;

begin
  if Supports(FControl, IUndoTarget) then
  begin
    Edit('Undo', ecUndo, 'Ctrl+Z');
    Edit('Redo', ecRedo, 'Ctrl+Y');
  end;
  if Supports(FControl, IEditTarget) then
  begin
    Edit('Cut', ecCut, 'Ctrl+X');
    Edit('Copy', ecCopy, 'Ctrl+C');
    Edit('Paste', ecPaste, 'Ctrl+V');
    Edit('Delete', ecDelete, 'Del');
    Edit('SelectAll', ecSelectAll, 'Ctrl+A');
  end;
  if Supports(FControl, IFindTarget) then
  begin
    Search('Find', fdFind, 'Ctrl+F');
    Search('FindPrevious', fdFindPrev, 'Shift+F3');
    Search('FindNext', fdFindNext, 'F3');
    Search('Replace', fdReplace, 'Ctrl+H');
  end;
  if Supports(FControl, INavigateTarget) then
  begin
    Navigate('Back', nvBack);
    Navigate('Forward', nvForward);
    Navigate('First', nvFirst);
    Navigate('Prior', nvPrior);
    Navigate('Next', nvNext);
    Navigate('Last', nvLast);
    Navigate('Today', nvToday);
  end;
  if Supports(FControl, IViewTarget) then
  begin
    View('ExpandAll', vwExpandAll);
    View('CollapseAll', vwCollapseAll);
    View('ZoomIn', vwZoomIn);
    View('ZoomOut', vwZoomOut);
    View('ZoomReset', vwZoomReset);
    View('ZoomFit', vwZoomFit);
    View('Refresh', vwRefresh);
  end;
  if Supports(FControl, IContentTarget) then
  begin
    Content('RotateLeft', ccRotateLeft);
    Content('RotateRight', ccRotateRight);
    Content('FlipHorizontal', ccFlipHorizontal);
    Content('FlipVertical', ccFlipVertical);
    Content('Clear', ccClear);
  end;
  if Supports(FControl, IExportTarget) then
  begin
    Save('ExportCsv', exCsv);
    Save('ExportXlsx', exXlsx);
    Save('ExportHtml', exHtml);
    Save('ExportPng', exPng);
    Save('ExportSvg', exSvg);
    Save('ExportJson', exJson);
    Save('ExportMarkdown', exMarkdown);
  end;
  if Supports(FControl, IPrintable) then
  begin
    Print('Print', prPrint);
    Print('PrintPreview', prPreview);
  end;
end;

function CommandsOf(AControl: TControl): TControlCommands;
begin
  Result := TControlCommands.Create(AControl);
  if AControl = nil then
    Exit;
  try
    var Provider: ICommandProvider;
    if Supports(AControl, ICommandProvider, Provider) then
      Provider.ListCommands(Result)
    else
      Result.AddStandard;
  except
    Result.Free;
    raise;
  end;
end;

{ ---- the default menu ---- }

procedure FillCommandMenu(AMenu: TPopupMenu; AList: TControlCommands);
begin
  var FolderItem: TMenuItem := nil;
  var FolderName := '';
  var NeedsLine := False;
  var IsFirst := True;
  for var I := 0 to AList.Count - 1 do
  begin
    var Command := AList[I];
    NeedsLine := NeedsLine or Command.StartsGroup;
    if not (cpMenu in Command.Places) then
      Continue;
    Command.Action.UpdateTarget(AList.Control);
    if Command.HidesWhenOff and not Command.Action.Enabled then
      Continue;
    if (Command.Folder = '') or (Command.Folder <> FolderName) then
    begin
      if NeedsLine and not IsFirst then
        AMenu.AddSeparator;
      FolderItem := nil;
      if Command.Folder <> '' then
      begin
        FolderItem := AMenu.AddSubmenu(Command.FolderCaption);
        FolderItem.IconName := Command.FolderIcon;
      end;
      FolderName := Command.Folder;
    end
    else if NeedsLine then
      FolderItem.AddSeparator;
    NeedsLine := False;
    IsFirst := False;
    var Item: TMenuItem;
    if Assigned(FolderItem) then
      Item := FolderItem.AddItem('', nil, Command.Keys)
    else
      Item := AMenu.AddItem('', nil, Command.Keys);
    Item.Action := Command.Action;
  end;
end;

function FillDefaultItems(AControl: TControl; AMenu: TPopupMenu; const ASpot: TPoint): TObject;
begin
  Result := nil;
  var Own: IDefaultMenu;
  if Supports(AControl, IDefaultMenu, Own) then
    Exit(Own.FillDefaultMenu(AMenu, ASpot));
  if not Supports(AControl, ICommandProvider) then
    Exit;
  var List := CommandsOf(AControl);
  FillCommandMenu(AMenu, List);
  Result := List;
end;

type
  TWindowAccess = class(TCustomWinControl);

{ a panel or a form that has a menu of its own comes first: the menu goes up to it }
function AncestorHasMenu(AControl: TControl): Boolean;
begin
  var Up := AControl.Parent;
  while Assigned(Up) do
  begin
    if (Up is TCustomWinControl) and ((TWindowAccess(Up).PopupMenu <> nil) or
      Assigned(TWindowAccess(Up).OnContextPopup)) then
      Exit(True);
    if (Up is TCustomWinForm) and Assigned(TCustomWinForm(Up).OnContextPopup) then
      Exit(True);
    Up := Up.Parent;
  end;
  Result := False;
end;

function ShowDefaultMenu(AControl: TControl; const AMousePos: TPoint): Boolean;
begin
  Result := False;
  var Provider: ICommandProvider;
  if not Supports(AControl, ICommandProvider, Provider) or not Provider.ShowsDefaultMenu or AncestorHasMenu(AControl) then
    Exit;
  var Menu := TPopupMenu.Create(nil);
  var Kept: TObject := nil;
  try
    Kept := FillDefaultItems(AControl, Menu, AMousePos);
    if Menu.Items.Count > 0 then
      Result := PopupContextMenu(AControl, Menu, AMousePos);
  finally
    Menu.Free;
    Kept.Free;
  end;
end;

function ExecuteControlCommand(AControl: TControl; const AId: string; const AFill, ADone: TCommandJson): Boolean;
begin
  var List := CommandsOf(AControl);
  try
    Result := List.Execute(AId, AFill, ADone);
  finally
    List.Free;
  end;
end;

function ExecuteControlCommand(AControl: TControl; const AId, AParams: string; const ADone: TCommandJson): Boolean;
begin
  var List := CommandsOf(AControl);
  try
    Result := List.Execute(AId, AParams, ADone);
  finally
    List.Free;
  end;
end;

{ ---- open to the application's commands ---- }

type
  TPublished = class(TComponent)
  private
    FNames: TStringList;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function Called(ACall: TCommandCall): TControl;
    procedure Remove(AControl: TObject);
  end;

var
  Published: TPublished;

constructor TPublished.Create(AOwner: TComponent);
begin
  inherited;
  FNames := TStringList.Create;
end;

destructor TPublished.Destroy;
begin
  FreeAndNil(FNames);
  inherited;
end;

procedure TPublished.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if AOperation = opRemove then
    Remove(AComponent);
end;

procedure TPublished.Remove(AControl: TObject);
begin
  if Assigned(FNames) then
    for var I := FNames.Count - 1 downto 0 do
      if FNames.Objects[I] = AControl then
        FNames.Delete(I);
end;

function TPublished.Called(ACall: TCommandCall): TControl;
begin
  var Index := FNames.IndexOf(ACall.ArgText('control'));
  if Index < 0 then
    raise ECommandError.CreateFmt(SLangDef('action.commands.nocontrol', '열려 있지 않은 컨트롤입니다: %s'),
      [ACall.ArgText('control')]);
  Result := TControl(FNames.Objects[Index]);
end;

procedure RegisterControlCommands;
const
  NameSchema = '"control":{"type":"string","description":"Name of the control, from control.list"}';
begin
  RegisterCommand('control.list',
    function: string
    begin
      Result := SLangDef('action.commands.controls', '컨트롤 목록');
    end,
    procedure(ACall: TCommandCall)
    begin
      var List := TJsonArray.Create;
      ACall.ResultDoc := List;
      for var I := 0 to Published.FNames.Count - 1 do
      begin
        var Item := List.AddObject;
        Item.S['name'] := Published.FNames[I];
        Item.S['class'] := Published.FNames.Objects[I].ClassName;
      end;
    end);
  RegisterCommand('control.commands',
    function: string
    begin
      Result := SLangDef('action.commands.ofcontrol', '컨트롤의 명령');
    end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := TJsonBaseObject.Parse(DescribeControlCommands(Published.Called(ACall)));
    end, '', '', '', '{"type":"object","properties":{' + NameSchema + '},"required":["control"]}');
  RegisterCommand('control.run',
    function: string
    begin
      Result := SLangDef('action.commands.runcontrol', '컨트롤의 명령 실행');
    end,
    procedure(ACall: TCommandCall)
    begin
      var Params := '';
      if ACall.HasArg('params') then
      begin
        if ACall.Args.Types['params'] <> jdtObject then
          raise ECommandError.Create(SLangDef('action.commands.notobject', '파라미터는 JSON 객체여야 합니다'));
        Params := ACall.Args.O['params'].ToJSON(True);
      end;
      ACall.ResultDoc := TJsonBaseObject.Parse(
        ExecuteControlCommand(Published.Called(ACall), ACall.ArgText('command'), Params));
    end, '', '', '', '{"type":"object","properties":{' + NameSchema +
      ',"command":{"type":"string","description":"Name of the command, from control.commands"}' +
      ',"params":{"type":"object","description":"Its parameters, by its inputSchema"}},"required":["control","command"]}');
end;

procedure PublishControl(AControl: TControl; const AName: string);
begin
  var Name := if AName = '' then AControl.Name else AName;
  if Name = '' then
    raise EArgumentException.Create(SLangDef('action.commands.noname', '컨트롤을 부를 이름이 없습니다'));
  if Published = nil then
  begin
    Published := TPublished.Create(nil);
    RegisterControlCommands;
  end;
  var Index := Published.FNames.IndexOf(Name);
  if (Index >= 0) and (Published.FNames.Objects[Index] <> AControl) then
    raise EArgumentException.CreateFmt(SLangDef('action.commands.nametwice', '다른 컨트롤이 이미 쓰는 이름입니다: %s'), [Name]);
  Published.Remove(AControl);
  Published.FNames.AddObject(Name, AControl);
  AControl.FreeNotification(Published);
end;

procedure UnpublishControl(AControl: TControl);
begin
  if Assigned(Published) then
    Published.Remove(AControl);
end;

initialization
  DefaultMenuFiller := FillDefaultItems;
  DefaultMenuHook := ShowDefaultMenu;


finalization
  FreeAndNil(Published);

end.
