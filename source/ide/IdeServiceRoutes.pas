unit IdeServiceRoutes;

{ Tools > Service Routes: what the open service project answers to (docs\design\server-architecture.md), in a tab of the
  editor area - each route with its input, answer and roles, as the last build found them (lumi writes openapi.json
  beside the package). A double click goes to where the route is registered; the routes become a collection of the API
  client. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, Vcl.WinForms, Vcl.WinControls, Vcl.PageControl, Vcl.ListView,
  Net.ApiClient.Model;
{$ENDREGION}

type
  TServiceRouteInfo = record
    Method, Path: string;
    { the names of the records; '' none }
    Input, Answer: string;
    Roles, Description: string;
  end;

  TIdeServiceRoutes = class
  strict private
    FRoutes: TArray<TServiceRouteInfo>;
    procedure Fill;
    procedure ListDblClick(ASender: TObject; AIndex: Integer);
    { the document of the last build; '' when there is none }
    function DocumentFile: string;
    function LoadDocument: TJsonObject;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    Tab: TPageTabSheet;
    List: TListView;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { the tab shown, the project built first when it has not been }
    procedure Show;
    { after a build: the tab, when it is there, says what is so now }
    procedure Refresh;
    procedure GoToSource;
    procedure OpenInApiClient;
    function Owns(APage: TPageTabSheet): Boolean;
    procedure Closed;
    property Routes: TArray<TServiceRouteInfo> read FRoutes;
  end;

function ReadServiceRoutes(ADocument: TJsonObject): TArray<TServiceRouteInfo>;

{ where a route is registered: ARoutes.Get<...>('/find', ...), or the Table that made it. AFiles: the project's units }
function FindRouteSource(const AFiles: TArray<string>; const ARoute: TServiceRouteInfo; out AFileName: string;
  out ALine: Integer): Boolean;

{ the routes as requests of the API client, a folder a service; the caller's to free }
function RouteCollection(ADocument: TJsonObject; const AServer: string): TApiCollection;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.RegularExpressions, System.Lang, Vcl.Base.Forms, Vcl.Base.Dialogs, Vcl.Controls, Vcl.Buttons,
  Vcl.Panel, LumiProjectFile, Vcl.Commands, IdeShell, IdeStrings, IdeTypes;
{$ENDREGION}

const
  Methods: array of string = ('get', 'post', 'put', 'patch', 'delete');

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeServiceRoutesShell = class helper for TIdeServiceRoutes
    function Shell: TIdeShell; inline;
  end;

function TIdeServiceRoutesShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

{ the object AName of AParent; nil when there is none (O[] would make one) }
function Child(AParent: TJsonObject; const AName: string): TJsonObject;
begin
  Result := nil;
  if (AParent <> nil) and (AParent.Types[AName] = jdtObject) then
    Result := AParent.O[AName];
end;

function BodySchema(AHolder: TJsonObject): TJsonObject;
begin
  Result := Child(Child(Child(AHolder, 'content'), 'application/json'), 'schema');
end;

function SchemaName(ASchema: TJsonObject): string;
begin
  if ASchema = nil then
    Exit('');
  if ASchema.Contains('$ref') then
    Exit(ASchema.S['$ref'].Substring(ASchema.S['$ref'].LastIndexOf('/') + 1));
  if ASchema.S['type'] = 'array' then
    Exit('TArray<' + SchemaName(Child(ASchema, 'items')) + '>');
  Result := ASchema.S['type'];
end;

function ReadServiceRoutes(ADocument: TJsonObject): TArray<TServiceRouteInfo>;
begin
  Result := nil;
  var Paths := Child(ADocument, 'paths');
  if Paths = nil then
    Exit;
  for var I := 0 to Paths.Count - 1 do
    for var Method in Methods do
    begin
      var Operation := Child(Paths.O[Paths.Names[I]], Method);
      if Operation = nil then
        Continue;
      var Route := Default(TServiceRouteInfo);
      Route.Method := UpperCase(Method);
      Route.Path := Paths.Names[I];
      Route.Description := Operation.S['summary'];
      Route.Input := SchemaName(BodySchema(Child(Operation, 'requestBody')));
      if Operation.Types['parameters'] = jdtArray then
        for var J := 0 to Operation.A['parameters'].Count - 1 do
          if Operation.A['parameters'].O[J].S['in'] = 'query' then
            Route.Input := Route.Input + (if Route.Input = '' then '?' else ', ') + Operation.A['parameters'].O[J].S['name'];

      var Answers := Child(Operation, 'responses');
      if Answers <> nil then
        for var J := 0 to Answers.Count - 1 do
          if Answers.Names[J].StartsWith('2') then
            Route.Answer := SchemaName(BodySchema(Answers.O[Answers.Names[J]]));

      if Operation.Types['x-lumi-roles'] = jdtArray then
        for var J := 0 to Operation.A['x-lumi-roles'].Count - 1 do
          Route.Roles := Route.Roles + (if Route.Roles = '' then '' else ' + ') + Operation.A['x-lumi-roles'].S[J];
      if (Operation.Types['security'] = jdtArray) and (Operation.A['security'].Count = 0) then
        Route.Roles := SRes(@SServiceRoutesAnyone);
      Result := Result + [Route];
    end;
end;

{ /orders/:id and the same with braces are one address }
function ShapeOf(const APath: string): string;
begin
  Result := '';
  for var Part in APath.Split(['/'], TStringSplitOptions.ExcludeEmpty) do
    Result := Result + '/' + (if Part.StartsWith('{') or Part.StartsWith(':') then '*' else LowerCase(Part));
end;

function FindRouteSource(const AFiles: TArray<string>; const ARoute: TServiceRouteInfo; out AFileName: string;
  out ALine: Integer): Boolean;
begin
  { /stock/find: the service stock, its route /find }
  var Rest := ARoute.Path.Substring(1);
  var Slash := Rest.IndexOf('/');
  var Service := if Slash < 0 then Rest else Rest.Substring(0, Slash);
  var Wanted := ShapeOf(if Slash < 0 then '' else Rest.Substring(Slash));

  { how sure a place is: the route itself, then the table it is one of; the unit that registers the service first }
  var Best := 0;
  for var FileName in AFiles do
  begin
    var Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
    var IsOfService := TRegEx.IsMatch(Text, 'RegisterService\s*\(\s*''' + TRegEx.Escape(Service) + '''', [roIgnoreCase]);
    for var Found in TRegEx.Matches(Text,
      '\.\s*(Get|Post|Put|Patch|Delete|Table)\s*(?:<[^()]*>)?\s*\(\s*''([^'']*)''(?:\s*,\s*''([^'']*)'')?', [roIgnoreCase]) do
    begin
      var Called := Found.Groups[1].Value;
      var Sureness := 0;
      if SameText(Called, 'Table') then
      begin
        var Base := ShapeOf(if Found.Groups.Count > 3 then Found.Groups[3].Value else '');
        if (Wanted = Base) or (Wanted = Base + '/*') then
          Sureness := 2;
      end
      else if SameText(Called, ARoute.Method) and (ShapeOf(Found.Groups[2].Value) = Wanted) then
        Sureness := 3;
      if (Sureness > 0) and IsOfService then
        Inc(Sureness, 2);
      if Sureness <= Best then
        Continue;
      Best := Sureness;
      AFileName := FileName;
      ALine := 1 + Text.Substring(0, Found.Index - 1).CountChar(#10);
    end;
  end;
  Result := Best > 0;
end;

{ an example of a schema, to fill in }
procedure WriteExample(ADocument, ASchema: TJsonObject; AInto: TJsonObject; const AName: string; ADepth: Integer);
begin
  if (ASchema <> nil) and ASchema.Contains('$ref') then
    ASchema := Child(Child(Child(ADocument, 'components'), 'schemas'), SchemaName(ASchema));
  if ASchema = nil then
    Exit;
  var Kind := ASchema.S['type'];
  if Kind = 'object' then
  begin
    var Inner := if AName = '' then AInto else AInto.O[AName];
    var Fields := Child(ASchema, 'properties');
    { a record may hold an array of itself }
    if (Fields <> nil) and (ADepth < 4) then
      for var I := 0 to Fields.Count - 1 do
        WriteExample(ADocument, Fields.O[Fields.Names[I]], Inner, Fields.Names[I], ADepth + 1);
  end
  else if Kind = 'array' then
    AInto.A[AName].Clear
  else if (Kind = 'integer') or (Kind = 'number') then
    AInto.I[AName] := 0
  else if Kind = 'boolean' then
    AInto.B[AName] := False
  else if ASchema.Types['enum'] = jdtArray then
    AInto.S[AName] := ASchema.A['enum'].S[0]
  else
    AInto.S[AName] := if ASchema.S['format'] = 'date-time' then FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Date) else '';
end;

function RouteCollection(ADocument: TJsonObject; const AServer: string): TApiCollection;
begin
  Result := TApiCollection.Create;
  Result.Name := Child(ADocument, 'info').S['title'];
  Result.Variables := [TApiKeyValue.Create('base', AServer), TApiKeyValue.Create('id', '1')];
  var Paths := Child(ADocument, 'paths');
  for var Route in ReadServiceRoutes(ADocument) do
  begin
    var Service := Route.Path.Split(['/'])[1];
    var Folder: TApiItem := nil;
    for var Item in Result.Items do
      if Item.Name = Service then
        Folder := Item;
    if Folder = nil then
      Folder := Result.Root.AddFolder(Service);

    { a value in the address is one of the collection }
    var Address := Route.Path;
    for var Part in Route.Path.Split(['/']) do
      if Part.StartsWith('{') then
      begin
        Address := Address.Replace(Part, '{' + Part + '}');
        var Name := Part.Substring(1, Length(Part) - 2);
        var IsKnown := False;
        for var Variable in Result.Variables do
          IsKnown := IsKnown or (Variable.Name = Name);
        if not IsKnown then
          Result.Variables := Result.Variables + [TApiKeyValue.Create(Name, '1')];
      end;
    var Request := Folder.AddRequest(Route.Method + ' ' + Route.Path, Route.Method, '{{base}}' + Address);

    var Operation := Paths.O[Route.Path].O[LowerCase(Route.Method)];
    if Operation.Types['parameters'] = jdtArray then
      for var I := 0 to Operation.A['parameters'].Count - 1 do
        if Operation.A['parameters'].O[I].S['in'] = 'query' then
          Request.Query := Request.Query + [TApiKeyValue.Create(Operation.A['parameters'].O[I].S['name'], '',
            Operation.A['parameters'].O[I].B['required'])];
    var Input := BodySchema(Child(Operation, 'requestBody'));
    if Input <> nil then
    begin
      var Example := autofree TJsonObject.Create;
      WriteExample(ADocument, Input, Example, '', 0);
      Request.Body.Kind := abkJson;
      Request.Body.Text := Example.ToJSON(False);
    end;
  end;
end;

constructor TIdeServiceRoutes.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function TIdeServiceRoutes.DocumentFile: string;
begin
  { beside the package; the last output is another project's when this one has not been built }
  Result := TPath.Combine(ExtractFilePath(Shell.LastOutput), 'openapi.json');
  if (Shell.LastOutput <> '') and Shell.LastOutput.StartsWith(Shell.FFolder, True) and FileExists(Result) then
    Exit;
  Result := LatestBuildFile(TPath.Combine(Shell.FFolder, 'out'), 'openapi.json');
  if not FileExists(Result) then
    Result := '';
end;

function TIdeServiceRoutes.LoadDocument: TJsonObject;
begin
  Result := nil;
  if DocumentFile <> '' then
    Result := ParseJsonObject(TFile.ReadAllText(DocumentFile, TEncoding.UTF8));
end;

procedure TIdeServiceRoutes.Show;
begin
  if (Shell.FFolder = '') or (Shell.Runner.ServerConfig = '') then
  begin
    Shell.Log(SRes(@SServiceRoutesNoService));
    if not Application.Unattended then
      ShowMessageBox(SRes(@SServiceRoutesNoService));
    Exit;
  end;
  if DocumentFile = '' then
    Shell.ProjectArea.BuildWithDependencies('build');

  if Tab = nil then
  begin
    Tab := Shell.Tabs.AddTab(SRes(@SServiceRoutesTab));
    var Bar := TPanel.Create(Shell);
    Bar.Parent := Tab;
    Bar.Align := alTop;
    Bar.Height := 40;
    var SourceButton := TButton.Create(Shell);
    SourceButton.Parent := Bar;
    SourceButton.Caption := SRes(@SServiceRoutesSource);
    SourceButton.SetBounds(8, 6, 130, 28);
    SourceButton.OnClick := ToolButtonHandler(GoToSource);
    var ClientButton := TButton.Create(Shell);
    ClientButton.Parent := Bar;
    ClientButton.Caption := SRes(@SServiceRoutesClient);
    ClientButton.SetBounds(146, 6, 190, 28);
    ClientButton.OnClick := ToolButtonHandler(OpenInApiClient);

    List := TListView.Create(Shell);
    List.Parent := Tab;
    List.Align := alClient;
    List.ViewStyle := lvsReport;
    List.Columns.Add(SRes(@SServiceRoutesMethod), 80);
    List.Columns.Add(SRes(@SServiceRoutesPath), 240);
    List.Columns.Add(SRes(@SServiceRoutesInput), 200);
    List.Columns.Add(SRes(@SServiceRoutesAnswer), 200);
    List.Columns.Add(SRes(@SServiceRoutesRoles), 150);
    List.Columns.Add(SRes(@SServiceRoutesDescription), 360);
    List.OnItemDblClick := ListDblClick;
  end;
  Fill;
  Shell.Tabs.ActivePage := Tab;
  Shell.FormDesigner.PlaceDesigns;
  Shell.UpdateChrome;
end;

procedure TIdeServiceRoutes.Fill;
begin
  FRoutes := nil;
  var Document := LoadDocument;
  try
    if Document <> nil then
      FRoutes := ReadServiceRoutes(Document);
  finally
    Document.Free;
  end;
  List.Items.Clear;
  for var Route in FRoutes do
  begin
    var Row := List.Items.Add(Route.Method);
    Row.SubItems.Add(Route.Path);
    Row.SubItems.Add(Route.Input);
    Row.SubItems.Add(Route.Answer);
    Row.SubItems.Add(Route.Roles);
    Row.SubItems.Add(Route.Description);
  end;
  if List.Items.Count > 0 then
    List.SelectedIndex := 0;
end;

procedure TIdeServiceRoutes.Refresh;
begin
  if Tab <> nil then
    Fill;
end;

procedure TIdeServiceRoutes.ListDblClick(ASender: TObject; AIndex: Integer);
begin
  GoToSource;
end;

procedure TIdeServiceRoutes.GoToSource;
begin
  if (List = nil) or (List.SelectedIndex < 0) or (List.SelectedIndex > High(FRoutes)) then
    Exit;
  var Route := FRoutes[List.SelectedIndex];
  var Files: TArray<string> := nil;
  var Output := LowerCase(TPath.Combine(Shell.FFolder, 'out') + '\');
  for var FileName in Shell.SearchFiles('*.pas', Shell.FFolder) do
    if not LowerCase(FileName).StartsWith(Output) then
      Files := Files + [FileName];
  var Place: TCodePlace;
  Place.Column := 1;
  if FindRouteSource(Files, Route, Place.FileName, Place.Line) then
    Shell.GoToPlace(Place)
  else
    Shell.Log(SRes(@SServiceRoutesNotFound, [Route.Method + ' ' + Route.Path]));
end;

procedure TIdeServiceRoutes.OpenInApiClient;
const
  NewCollectionCommand = 'tools.apiClient.new';
begin
  var Document := LoadDocument;
  if Document = nil then
    Exit;
  try
    { the address the development server listens on }
    var Port := 8080;
    var Config := ParseJsonObject(TFile.ReadAllText(Shell.Runner.ServerConfig, TEncoding.UTF8));
    if Config <> nil then
    try
      var Listen := Child(Config, 'listen');
      if (Listen <> nil) and (Listen.I['port'] > 0) then
        Port := Listen.I['port'];
    finally
      Config.Free;
    end;
    { the client is an expert: turned off, it is not there }
    if FindCommand(NewCollectionCommand) = nil then
    begin
      Shell.Notify(SRes(@SServiceRoutesNoClient));
      Exit;
    end;
    var Requests := autofree RouteCollection(Document, 'http://127.0.0.1:' + IntToStr(Port));
    ExecuteCommand(NewCollectionCommand, '{"collection":' + Requests.ToJson + '}');
  finally
    Document.Free;
  end;
end;

function TIdeServiceRoutes.Owns(APage: TPageTabSheet): Boolean;
begin
  Result := (Tab <> nil) and (APage = Tab);
end;

procedure TIdeServiceRoutes.Closed;
begin
  Tab := nil;
  List := nil;
  FRoutes := nil;
end;

end.
