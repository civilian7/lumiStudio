unit IdeScriptExpert;

{ The test script window as an expert of the IDE: Run > Test Scripts. An agent needs no window: it writes the files and uses
  test.scripts, test.addScript, test.formParts and test.run. }

interface

procedure Register;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, Vcl.Commands, Vcl.Events, Ide.ToolsApi, Vcl.IdeServices, IdeScriptCode, IdeScriptSite, IdeScriptWindow;
{$ENDREGION}

type
  { the IDE through its services }
  TIdeScriptSite = class(TScriptSite)
  strict private
    FServices: IIdeServices;
  public
    constructor Create(const AServices: IIdeServices);
    function ProjectFolder: string; override;
    function Projects(out AFormClasses: TArray<string>): TArray<TScriptProject>; override;
    function PartsOf(const AFormClass: string): TArray<TScriptNamed>; override;
    function AddScript(const AFormClass: string): string; override;
    function Run(const AOnly: string): TScriptResults; override;
    function LastResults: TScriptResults; override;
    procedure Stop; override;
    function EditorOption(const AKey: string): string; override;
  end;

  TScriptExpert = class(TIdeExpert)
  strict private
    FWindow: TScriptWindow;
    FListener: Integer;
    procedure WindowDestroyed(ASender: TObject);
    procedure ShowWindow;
  public
    constructor Create; override;
    destructor Destroy; override;
    function CanClose: Boolean; override;
  end;

constructor TIdeScriptSite.Create(const AServices: IIdeServices);
begin
  inherited Create;
  FServices := AServices;
end;

function TIdeScriptSite.ProjectFolder: string;
begin
  { project.info raises when none is open }
  try
    var Doc := autofree ParseJsonObject(string(FServices.Project.Info));
    Result := if Doc <> nil then Doc.S['folder'] else '';
  except
    Result := '';
  end;
end;

function TIdeScriptSite.Projects(out AFormClasses: TArray<string>): TArray<TScriptProject>;
begin
  Result := nil;
  AFormClasses := nil;
  var Doc := autofree ParseJsonObject(string(FServices.Tests.Scripts));
  if Doc = nil then
    Exit;
  for var I := 0 to Doc.A['forms'].Count - 1 do
    AFormClasses := AFormClasses + [Doc.A['forms'].O[I].S['class']];
  for var I := 0 to Doc.A['projects'].Count - 1 do
  begin
    var Project := Default(TScriptProject);
    Project.Folder := Doc.A['projects'].O[I].S['folder'];
    var Scripts := Doc.A['projects'].O[I].A['scripts'];
    for var J := 0 to Scripts.Count - 1 do
      Project.Scripts := Project.Scripts + [Scripts.S[J]];
    { one with units alone is none of this window's }
    if Project.Scripts <> nil then
      Result := Result + [Project];
  end;
end;

function TIdeScriptSite.PartsOf(const AFormClass: string): TArray<TScriptNamed>;
begin
  Result := nil;
  { it raises for a form that is not there: a name half typed }
  try
    var Doc := autofree ParseJsonObject(string(FServices.Tests.FormParts(WideString(AFormClass))));
    if Doc <> nil then
      for var I := 0 to Doc.A['parts'].Count - 1 do
      begin
        var Part: TScriptNamed;
        Part.Name := Doc.A['parts'].O[I].S['name'];
        Part.TypeName := Doc.A['parts'].O[I].S['class'];
        Result := Result + [Part];
      end;
  except
    Result := nil;
  end;
end;

function TIdeScriptSite.AddScript(const AFormClass: string): string;
begin
  var Doc := autofree ParseJsonObject(string(FServices.Tests.AddScript(WideString(AFormClass), '')));
  Result := if Doc <> nil then Doc.S['path'] else '';
end;

function TIdeScriptSite.Run(const AOnly: string): TScriptResults;
begin
  Result := ScriptResultsOf(string(FServices.Tests.Run(WideString(AOnly))));
end;

function TIdeScriptSite.LastResults: TScriptResults;
begin
  Result := ScriptResultsOf(string(FServices.Tests.List(False)));
end;

procedure TIdeScriptSite.Stop;
begin
  FServices.Tests.Stop;
end;

function TIdeScriptSite.EditorOption(const AKey: string): string;
begin
  try
    Result := string(FServices.Options.GetOption(WideString(AKey))).DeQuotedString('"');
  except
    Result := '';
  end;
end;

constructor TScriptExpert.Create;
begin
  inherited Create;
  AddCommand('testScripts.show', 'Test Scripts', '테스트 스크립트(&J)', 'play',
    procedure(ACall: TCommandCall)
    begin
      ShowWindow;
    end).ContextPredicate := function: Boolean
    begin
      var Information := FindCommand('project.information');
      Result := (Information = nil) or Information.IsAvailable;
    end;
  Services.Menus.AddItem('run', 'testScripts.show', 'run.goToTest');
  FListener := AddEventListener('project.opened,test.finished', procedure(const AName, ADataJson: string)
    begin
      if FWindow = nil then
        Exit;
      if AName = 'project.opened' then
        FWindow.View.FollowProject
      else
        FWindow.View.ShowLastResults;
    end);
end;

destructor TScriptExpert.Destroy;
begin
  RemoveEventListener(FListener);
  FWindow.Free;
  inherited Destroy;
end;

function TScriptExpert.CanClose: Boolean;
begin
  Result := (FWindow = nil) or FWindow.View.CanClose;
end;

procedure TScriptExpert.WindowDestroyed(ASender: TObject);
begin
  FWindow := nil;
end;

procedure TScriptExpert.ShowWindow;
begin
  if FWindow = nil then
  begin
    FWindow := TScriptWindow.Create(nil, TIdeScriptSite.Create(Services));
    FWindow.OnDestroy := WindowDestroyed;
  end;
  FWindow.Present;
end;

procedure Register;
begin
  RegisterIdeExpert(TScriptExpert.Create);
end;

end.
