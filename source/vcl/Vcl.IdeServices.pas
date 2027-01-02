unit Vcl.IdeServices;

(* The IDE's side of Ide.ToolsApi: the core of IIdeServices (its commands, menus, notifiers) and loading plugins.
  The services themselves (modules, editor, messages, ...) are Vcl.IdeServices.Api, generated from the API's
  definitions: each method is an IDE command.

  The host (the IDE) sets what only it knows - how to add a menu item, its language - and calls LoadIdePlugin for
  each plugin. A plugin built for another IdeApiVersion is not loaded. A plugin's commands and notifiers are owned
  by its module: UnloadIdePlugin takes them away with it.

  A design package adds to the IDE too: its Register procedure hands RegisterIdeExpert an object of its TIdeExpert.
  (A package has no exports of its own: IdePluginRegister is a library's.) *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Ide.ToolsApi, Vcl.Commands;
{$ENDREGION}

type
  TCurrentLanguage = reference to function: string;

var
  { set by the host }
  IdeLanguage: TCurrentLanguage;

{ The services the IDE hands its plugins (one for the process). }
function IdeServices: IIdeServices;
{ Load a plugin (a library exporting IdePluginRegister and IdePluginApiVersion) and let it register. Raises when
  it is not one, or one for another API version. Returns its module handle. }
function LoadIdePlugin(const AFileName: string): THandle;
{ Its IdePluginUnregister, its commands and notifiers taken away, the library freed. }
procedure UnloadIdePlugin(AModule: THandle);

type
  TLoadedIdePlugin = record
    FileName: string;
    Module: THandle;
  end;

{ The plugins loaded, in the order they came. }
function LoadedIdePlugins: TArray<TLoadedIdePlugin>;

type
  { What a design package adds to the IDE: a tool with its commands, menu items and windows. Create one in the package's
    Register procedure and hand it to RegisterIdeExpert; the IDE frees it before the package is unloaded.

      procedure Register;
      begin
        RegisterIdeExpert(TClockExpert.Create);
      end;

    Its texts in other languages: <the package's folder>\lang\<code>.lang, read with the package. A command's title is the
    key command.<id> there. }
  TIdeExpert = class
  strict private
    FOwner: Pointer;
  public
    { Raises outside a design package's Register procedure: what it registers belongs to that package. }
    constructor Create; virtual;
    { Registers a command of the IDE and returns it. ATitleEn and ATitleKo may have an access key (&). AIcon: a name of the
      IDE's icons, '' none. ASchema: the JSON schema of its arguments, '' none. It goes with the package. }
    function AddCommand(const AId, ATitleEn, ATitleKo, AIcon: string; const AHandler: TCommandHandler;
      const ASchema: string = ''; const AShortcut: string = ''): TCommand;
    { The IDE's services (menus, editor, options ...). }
    function Services: IIdeServices;
    { Asked before the IDE closes and before the package is unloaded: False keeps both from happening. Ask about unsaved
      work here. True unless overridden. }
    function CanClose: Boolean; virtual;
  end;

{ Takes over AExpert: freed with its package. Raises outside a design package's Register procedure. }
procedure RegisterIdeExpert(AExpert: TIdeExpert);

{ the host's: ARegister (a package's Register procedures) run, what it registers owned by AModule }
procedure RegisterExpertsOf(AModule: THandle; const ARegister: TProc);
{ the host's: each expert's CanClose - AModule's, or every one's (0) - until one says no }
function ExpertsCanClose(AModule: THandle = 0): Boolean;
{ the host's: AModule's experts freed - every one's with 0 - and what the module registered taken away }
procedure ReleaseExpertsOf(AModule: THandle = 0);
function HasExperts(AModule: THandle): Boolean;

{ for Vcl.IdeServices.Api: the core services, the language, notifiers as event listeners }
function CoreCommandServices: ICommandServices;
function CoreVisualizerServices: IVisualizerServices;
function CoreInsightProviderServices: IInsightProviderServices;
function CoreDesignProviderServices: IDesignProviderServices;
function CurrentLanguage: string;
function AddIdeNotifier(const ANotifier: IIdeNotifier; const AEvents: string): Integer;
procedure RemoveIdeNotifier(AId: Integer);

{ the host's: a plugin's visualizer for the type shows the value (False: none has one, or it said '') }
function PluginVisualizedValue(const ATypeName, AValue: string; out AShown: string): Boolean;

{ the host's: the code insight providers for the file's extension asked - each answer as it came (JSON text);
  late (over 200 ms) and empty ones left out }
function PluginCompletions(const APath: string; ALine, AColumn: Integer; const ALineText: string): TArray<string>;
function PluginHover(const APath: string; ALine, AColumn: Integer; const AWord: string): TArray<string>;
function PluginDiagnostics(const APath, AText: string): TArray<string>;
{ a provider for the file's extension is there }
function HasInsightProvider(const APath: string): Boolean;

type
  { a plugin's verb for a component: its text, and what runs it }
  TPluginVerb = record
    Text: string;
    Provider, Index: Integer;
  end;

{ the host's: the plugins' verbs for a component (AClassChain: its class name, its ancestors' after) }
function PluginVerbs(const AClassChain: TArray<string>; const AComponentName: string): TArray<TPluginVerb>;
procedure RunPluginVerb(const AVerb: TPluginVerb; const AClassName, AComponentName: string);

implementation

{$REGION 'uses'}
uses
  Win32.Foundation, Win32.System.LibraryLoader, Variants, System.Json, System.Lang, Vcl.Events, Vcl.IdeServices.Api;
{$ENDREGION}

type
  TExpertEntry = record
    Expert: TIdeExpert;
    Owner: Pointer;
  end;

var
  GLoadingOwner: Pointer;
  GExperts: TArray<TExpertEntry>;

type
  TCommandServices = class(TInterfacedObject, ICommandServices)
    procedure RegisterCommand(const AId, ATitleEn, ATitleKo, ACategory, AShortcut, ASchema: WideString;
      const AHandler: ICommandHandler); safecall;
    procedure UnregisterCommand(const AId: WideString); safecall;
    function Execute(const AId, AArgsJson: WideString): WideString; safecall;
    function CommandsJson: WideString; safecall;
    function LastError: WideString; safecall;
  end;

  TVisualizerServices = class(TInterfacedObject, IVisualizerServices)
    function RegisterVisualizer(const ATypeNames: WideString; const AVisualizer: IDebugVisualizer): Integer; safecall;
    procedure UnregisterVisualizer(AId: Integer); safecall;
  end;

  TVisualizerEntry = record
    Id: Integer;
    TypeNames: string;
    Visualizer: IDebugVisualizer;
    Owner: Pointer;
  end;

  TInsightProviderServices = class(TInterfacedObject, IInsightProviderServices)
    function RegisterProvider(const AExtensions: WideString; const AProvider: ICodeInsightProvider): Integer; safecall;
    procedure UnregisterProvider(AId: Integer); safecall;
  end;

  TInsightProviderEntry = record
    Id: Integer;
    Extensions: string;
    Provider: ICodeInsightProvider;
    Owner: Pointer;
  end;

  TInsightAsk = reference to function(const AProvider: ICodeInsightProvider): WideString;

  TDesignProviderServices = class(TInterfacedObject, IDesignProviderServices)
    function RegisterVerbProvider(const AClassNames: WideString; const AProvider: IComponentVerbProvider): Integer; safecall;
    procedure UnregisterVerbProvider(AId: Integer); safecall;
  end;

  TVerbProviderEntry = record
    Id: Integer;
    ClassNames: string;
    Provider: IComponentVerbProvider;
    Owner: Pointer;
  end;

var
  GVisualizers: TArray<TVisualizerEntry>;
  GNextVisualizer: Integer;
  GInsightProviders: TArray<TInsightProviderEntry>;
  GNextInsightProvider: Integer;
  GLoadedPlugins: TArray<TLoadedIdePlugin>;
  GVerbProviders: TArray<TVerbProviderEntry>;
  GNextVerbProvider: Integer;

function CurrentLanguage: string;
begin
  Result := if Assigned(IdeLanguage) then IdeLanguage() else 'en';
end;

{ the closures are made in functions of their own (a closure made in a loop
  or a method shares that frame's variables) }
function TitleOf(const AId, AEnglish, AKorean: string): TCommandText;
begin
  Result := function: string
    begin
      { another language's: command.<id> of a language file }
      Result := if (CurrentLanguage = 'ko') and (AKorean <> '') then AKorean else SLangDef('command.' + AId, AEnglish);
    end;
end;

function HandlerOf(const AHandler: ICommandHandler): TCommandHandler;
begin
  Result := procedure(ACall: TCommandCall)
    begin
      var ArgsJson := if Assigned(ACall.Args) then ACall.Args.ToJSON(True) else '';
      var Answer := Trim(string(AHandler.Execute(WideString(ArgsJson))));
      if Answer = '' then
        Exit;
      { the plugin's answer as the call's result: a document as one, a value as one }
      var Wrapper := ParseJsonObject('{"v":' + Answer + '}');
      if Wrapper = nil then
        raise ECommandError.Create('the plugin answered no JSON: ' + Answer);
      try
        case Wrapper.Types['v'] of
          jdtObject: ACall.ResultDoc := Wrapper.O['v'].Clone;
          jdtArray: ACall.ResultDoc := Wrapper.A['v'].Clone;
          jdtInt, jdtLong, jdtULong: ACall.Result := Wrapper.L['v'];
          jdtFloat: ACall.Result := Wrapper.F['v'];
          jdtBool: ACall.Result := Wrapper.B['v'];
          jdtString: ACall.Result := Wrapper.S['v'];
        else
          ACall.Result := Null;
        end;
      finally
        Wrapper.Free;
      end;
    end;
end;

procedure TCommandServices.RegisterCommand(const AId, ATitleEn, ATitleKo, ACategory, AShortcut, ASchema: WideString;
  const AHandler: ICommandHandler);
begin
  if AHandler = nil then
    raise ECommandError.Create('a command needs a handler');
  Vcl.Commands.RegisterCommand(string(AId), TitleOf(string(AId), string(ATitleEn), string(ATitleKo)), HandlerOf(AHandler),
    string(ACategory), string(AShortcut), '', string(ASchema), GLoadingOwner);
end;

procedure TCommandServices.UnregisterCommand(const AId: WideString);
begin
  Vcl.Commands.UnregisterCommand(string(AId));
end;

function TCommandServices.Execute(const AId, AArgsJson: WideString): WideString;
begin
  Result := WideString(ExecuteCommand(string(AId), string(AArgsJson)));
end;

function TCommandServices.LastError: WideString;
begin
  Result := WideString(LastCommandError);
end;

function TCommandServices.CommandsJson: WideString;
begin
  Result := WideString(Vcl.Commands.CommandsJson);
end;

function TVisualizerServices.RegisterVisualizer(const ATypeNames: WideString; const AVisualizer: IDebugVisualizer): Integer;
begin
  if AVisualizer = nil then
    raise ECommandError.Create('a visualizer is needed');
  Inc(GNextVisualizer);
  var Entry: TVisualizerEntry;
  Entry.Id := GNextVisualizer;
  Entry.TypeNames := ',' + LowerCase(string(ATypeNames).Replace(' ', '')) + ',';
  Entry.Visualizer := AVisualizer;
  Entry.Owner := GLoadingOwner;
  GVisualizers := GVisualizers + [Entry];
  Result := Entry.Id;
end;

procedure TVisualizerServices.UnregisterVisualizer(AId: Integer);
begin
  for var Index := High(GVisualizers) downto 0 do
    if GVisualizers[Index].Id = AId then
      Delete(GVisualizers, Index, 1);
end;

function PluginVisualizedValue(const ATypeName, AValue: string; out AShown: string): Boolean;
begin
  AShown := '';
  var Wanted := ',' + LowerCase(ATypeName) + ',';
  for var Entry in GVisualizers do
    if (ATypeName <> '') and (Pos(Wanted, Entry.TypeNames) > 0) then
      try
        AShown := string(Entry.Visualizer.Display(WideString(ATypeName), WideString(AValue)));
        if AShown <> '' then
          Exit(True);
      except
        { a visualizer's failure: the debugger's own text }
      end;
  Result := False;
end;

function TInsightProviderServices.RegisterProvider(const AExtensions: WideString;
  const AProvider: ICodeInsightProvider): Integer;
begin
  if AProvider = nil then
    raise ECommandError.Create('a provider is needed');
  Inc(GNextInsightProvider);
  var Entry: TInsightProviderEntry;
  Entry.Id := GNextInsightProvider;
  Entry.Extensions := ',' + LowerCase(string(AExtensions).Replace(' ', '')) + ',';
  Entry.Provider := AProvider;
  Entry.Owner := GLoadingOwner;
  GInsightProviders := GInsightProviders + [Entry];
  Result := Entry.Id;
end;

procedure TInsightProviderServices.UnregisterProvider(AId: Integer);
begin
  for var Index := High(GInsightProviders) downto 0 do
    if GInsightProviders[Index].Id = AId then
      Delete(GInsightProviders, Index, 1);
end;

function HasInsightProvider(const APath: string): Boolean;
begin
  var Wanted := ',' + LowerCase(ExtractFileExt(APath)) + ',';
  Result := False;
  for var Entry in GInsightProviders do
    if Pos(Wanted, Entry.Extensions) > 0 then
      Exit(True);
end;

{ each provider for the file asked in turn: a failing one is taken away (and said so), a late answer dropped }
function AskInsightProviders(const APath: string; const AAsk: TInsightAsk): TArray<string>;
const
  InsightTimeLimit = 200;
begin
  Result := nil;
  var Wanted := ',' + LowerCase(ExtractFileExt(APath)) + ',';
  if Wanted = ',,' then
    Exit;
  for var Entry in Copy(GInsightProviders) do
  begin
    if Pos(Wanted, Entry.Extensions) = 0 then
      Continue;
    var Started := GetTickCount64;
    try
      var Answer := Trim(string(AAsk(Entry.Provider)));
      if (GetTickCount64 - Started <= InsightTimeLimit) and (Answer <> '') and (Answer <> '[]') then
        Result := Result + [Answer];
    except
      on E: Exception do
      begin
        CoreInsightProviderServices.UnregisterProvider(Entry.Id);
        var Data := JsonObjectOf(['extensions', Entry.Extensions.Trim([',']), 'message', E.Message]);
        try
          PublishEvent('plugin.providerFailed', Data.ToJSON(True));
        finally
          Data.Free;
        end;
      end;
    end;
  end;
end;

function PluginCompletions(const APath: string; ALine, AColumn: Integer; const ALineText: string): TArray<string>;
begin
  var Path := WideString(APath);
  var LineText := WideString(ALineText);
  Result := AskInsightProviders(APath, function(const AProvider: ICodeInsightProvider): WideString
    begin
      Result := AProvider.Completions(Path, ALine, AColumn, LineText);
    end);
end;

function PluginHover(const APath: string; ALine, AColumn: Integer; const AWord: string): TArray<string>;
begin
  var Path := WideString(APath);
  var Word := WideString(AWord);
  Result := AskInsightProviders(APath, function(const AProvider: ICodeInsightProvider): WideString
    begin
      Result := AProvider.Hover(Path, ALine, AColumn, Word);
    end);
end;

function PluginDiagnostics(const APath, AText: string): TArray<string>;
begin
  var Path := WideString(APath);
  var Text := WideString(AText);
  Result := AskInsightProviders(APath, function(const AProvider: ICodeInsightProvider): WideString
    begin
      Result := AProvider.Diagnostics(Path, Text);
    end);
end;

function TDesignProviderServices.RegisterVerbProvider(const AClassNames: WideString;
  const AProvider: IComponentVerbProvider): Integer;
begin
  if AProvider = nil then
    raise ECommandError.Create('a provider is needed');
  Inc(GNextVerbProvider);
  var Entry: TVerbProviderEntry;
  Entry.Id := GNextVerbProvider;
  Entry.ClassNames := ',' + LowerCase(string(AClassNames).Replace(' ', '')) + ',';
  Entry.Provider := AProvider;
  Entry.Owner := GLoadingOwner;
  GVerbProviders := GVerbProviders + [Entry];
  Result := Entry.Id;
end;

procedure TDesignProviderServices.UnregisterVerbProvider(AId: Integer);
begin
  for var Index := High(GVerbProviders) downto 0 do
    if GVerbProviders[Index].Id = AId then
      Delete(GVerbProviders, Index, 1);
end;

function PluginVerbs(const AClassChain: TArray<string>; const AComponentName: string): TArray<TPluginVerb>;
begin
  Result := nil;
  if Length(AClassChain) = 0 then
    Exit;
  for var Entry in Copy(GVerbProviders) do
  begin
    var Matches := False;
    for var ClassName in AClassChain do
      Matches := Matches or (Pos(',' + LowerCase(ClassName) + ',', Entry.ClassNames) > 0);
    if not Matches then
      Continue;
    try
      var Holder := ParseJsonObject('{"a":' + string(Entry.Provider.Verbs(WideString(AClassChain[0]),
        WideString(AComponentName))) + '}');
      if Holder = nil then
        Continue;
      try
        if Holder.Types['a'] = jdtArray then
          for var Index := 0 to Holder.A['a'].Count - 1 do
          begin
            var Verb: TPluginVerb;
            Verb.Text := Holder.A['a'].S[Index];
            Verb.Provider := Entry.Id;
            Verb.Index := Index;
            Result := Result + [Verb];
          end;
      finally
        Holder.Free;
      end;
    except
      { a provider's failure: its verbs left out }
    end;
  end;
end;

procedure RunPluginVerb(const AVerb: TPluginVerb; const AClassName, AComponentName: string);
begin
  for var Entry in Copy(GVerbProviders) do
    if Entry.Id = AVerb.Provider then
      Entry.Provider.ExecuteVerb(WideString(AClassName), WideString(AComponentName), AVerb.Index);
end;

var
  GServices: IIdeServices;
  GCommands: ICommandServices;
  GVisualizerServices: IVisualizerServices;
  GInsightProviderServices: IInsightProviderServices;
  GDesignProviderServices: IDesignProviderServices;

function CoreDesignProviderServices: IDesignProviderServices;
begin
  if GDesignProviderServices = nil then
    GDesignProviderServices := TDesignProviderServices.Create;
  Result := GDesignProviderServices;
end;

function CoreInsightProviderServices: IInsightProviderServices;
begin
  if GInsightProviderServices = nil then
    GInsightProviderServices := TInsightProviderServices.Create;
  Result := GInsightProviderServices;
end;

function CoreVisualizerServices: IVisualizerServices;
begin
  if GVisualizerServices = nil then
    GVisualizerServices := TVisualizerServices.Create;
  Result := GVisualizerServices;
end;

function CoreCommandServices: ICommandServices;
begin
  if GCommands = nil then
    GCommands := TCommandServices.Create;
  Result := GCommands;
end;


{ the listener made in a function of its own (it holds the notifier) }
function NotifierListener(const ANotifier: IIdeNotifier): TEventListener;
begin
  Result := procedure(const AName, ADataJson: string)
    begin
      ANotifier.Event(WideString(AName), WideString(ADataJson));
    end;
end;

function AddIdeNotifier(const ANotifier: IIdeNotifier; const AEvents: string): Integer;
begin
  if ANotifier = nil then
    raise ECommandError.Create('a notifier is needed');
  Result := AddEventListener(AEvents, NotifierListener(ANotifier), GLoadingOwner);
end;

procedure RemoveIdeNotifier(AId: Integer);
begin
  RemoveEventListener(AId);
end;

function IdeServices: IIdeServices;
begin
  if GServices = nil then
    GServices := NewIdeServices;
  Result := GServices;
end;

function LoadIdePlugin(const AFileName: string): THandle;
begin
  Result := LoadLibraryW(PWideChar(UnicodeString(AFileName)));
  if Result = 0 then
    raise Exception.CreateFmt('%s: not loaded (%s)', [ExtractFileName(AFileName), SysErrorMessage(GetLastError)]);

  var Register := TIdePluginRegister(GetProcAddress(Result, IdePluginRegisterName));
  var ApiVersion := TIdePluginApiVersion(GetProcAddress(Result, IdePluginApiVersionName));
  var Refusal := '';
  if not Assigned(Register) then
    Refusal := Format('not an IDE plugin (no %s)', [IdePluginRegisterName])
  else if not Assigned(ApiVersion) then
    Refusal := Format('no %s: built for an older API (this IDE''s is %d)', [IdePluginApiVersionName, IdeApiVersion])
  else if ApiVersion() <> IdeApiVersion then
    Refusal := Format('built for API %d, this IDE''s is %d', [ApiVersion(), IdeApiVersion]);
  if Refusal <> '' then
  begin
    FreeLibrary(Result);
    raise Exception.CreateFmt('%s: %s', [ExtractFileName(AFileName), Refusal]);
  end;

  GLoadingOwner := Pointer(Result);
  try
    Register(IdeServices);
  finally
    GLoadingOwner := nil;
  end;
  var Loaded: TLoadedIdePlugin;
  Loaded.FileName := ExpandFileName(AFileName);
  Loaded.Module := Result;
  GLoadedPlugins := GLoadedPlugins + [Loaded];
end;

{ what the module registered: its commands, listeners and providers }
procedure ReleaseOwned(AOwner: Pointer);
begin
  UnregisterCommands(AOwner);
  RemoveEventListeners(AOwner);
  for var Index := High(GVisualizers) downto 0 do
    if GVisualizers[Index].Owner = AOwner then
      Delete(GVisualizers, Index, 1);
  for var Index := High(GInsightProviders) downto 0 do
    if GInsightProviders[Index].Owner = AOwner then
      Delete(GInsightProviders, Index, 1);
  for var Index := High(GVerbProviders) downto 0 do
    if GVerbProviders[Index].Owner = AOwner then
      Delete(GVerbProviders, Index, 1);
end;

constructor TIdeExpert.Create;
begin
  inherited Create;
  if GLoadingOwner = nil then
    raise ECommandError.Create(ClassName + ': an expert is made in its design package''s Register procedure');
  FOwner := GLoadingOwner;
end;

function TIdeExpert.AddCommand(const AId, ATitleEn, ATitleKo, AIcon: string; const AHandler: TCommandHandler;
  const ASchema, AShortcut: string): TCommand;
begin
  Result := Vcl.Commands.RegisterCommand(AId, TitleOf(AId, ATitleEn, ATitleKo), AHandler, 'plugin', AShortcut, AIcon, ASchema,
    FOwner);
end;

function TIdeExpert.Services: IIdeServices;
begin
  Result := IdeServices;
end;

function TIdeExpert.CanClose: Boolean;
begin
  Result := True;
end;

procedure RegisterIdeExpert(AExpert: TIdeExpert);
begin
  if AExpert = nil then
    raise ECommandError.Create('an expert is needed');
  if GLoadingOwner = nil then
    raise ECommandError.Create('RegisterIdeExpert: outside a design package''s Register procedure');
  var Entry: TExpertEntry;
  Entry.Expert := AExpert;
  Entry.Owner := GLoadingOwner;
  GExperts := GExperts + [Entry];
end;

procedure RegisterExpertsOf(AModule: THandle; const ARegister: TProc);
begin
  var Before := GLoadingOwner;
  GLoadingOwner := Pointer(AModule);
  try
    ARegister();
  finally
    GLoadingOwner := Before;
  end;
end;

function ExpertsCanClose(AModule: THandle): Boolean;
begin
  for var Entry in Copy(GExperts) do
    if ((AModule = 0) or (Entry.Owner = Pointer(AModule))) and not Entry.Expert.CanClose then
      Exit(False);
  Result := True;
end;

function HasExperts(AModule: THandle): Boolean;
begin
  Result := False;
  for var Entry in GExperts do
    if Entry.Owner = Pointer(AModule) then
      Exit(True);
end;

procedure ReleaseExpertsOf(AModule: THandle);
begin
  for var Index := High(GExperts) downto 0 do
  begin
    var Entry := GExperts[Index];
    if (AModule <> 0) and (Entry.Owner <> Pointer(AModule)) then
      Continue;
    Delete(GExperts, Index, 1);
    Entry.Expert.Free;
    ReleaseOwned(Entry.Owner);
  end;
  if AModule <> 0 then
    ReleaseOwned(Pointer(AModule));
end;

function LoadedIdePlugins: TArray<TLoadedIdePlugin>;
begin
  Result := Copy(GLoadedPlugins);
end;

procedure UnloadIdePlugin(AModule: THandle);
begin
  var Unregister := TIdePluginUnregister(GetProcAddress(AModule, IdePluginUnregisterName));
  if Assigned(Unregister) then
    Unregister();
  { its commands and notifiers (their code lives in the library) go first }
  ReleaseOwned(Pointer(AModule));
  for var Index := High(GLoadedPlugins) downto 0 do
    if GLoadedPlugins[Index].Module = AModule then
      Delete(GLoadedPlugins, Index, 1);
  FreeLibrary(AModule);
end;

finalization
  GServices := nil;
  GCommands := nil;
  GVisualizerServices := nil;
  GVisualizers := nil;
  GInsightProviderServices := nil;
  GInsightProviders := nil;
  GLoadedPlugins := nil;
  GDesignProviderServices := nil;
  GVerbProviders := nil;

end.
