unit LumiTestScripts;

{ A test project's scripts (*.test.js: Testing.Scripts), which are the project's own: .lumiproj "testScripts" lists them
  as files, folders or patterns. One place for lumi and the IDE, so both see the same set. }

interface

type
  { a form a script can be written for }
  TScriptForm = record
    Name, TypeName, FileName: string;
  end;

  { a component a script reaches by its name }
  TScriptPart = record
    Name, TypeName: string;
  end;

const
  TestScriptsKey = 'testScripts';
  TestScriptPattern = '*.test.js';

{ the scripts of the project in AFolder, whole names, sorted; nil when it lists none }
function ProjectTestScripts(const AFolder: string): TArray<string>;
{ what "testScripts" lists and is not there: a file, a folder, a pattern that no file matches }
function MissingTestScripts(const AFolder: string): TArray<string>;
{ the *.test.js files in AFolder and below that the project does not list. What is below a folder with a project file of
  its own is that project's }
function UnlistedTestScripts(const AFolder: string): TArray<string>;
{ the text of the project file AText with ASpec in its "testScripts"; raises when it is no JSON object }
function WithTestScript(const AText, ASpec: string): string;
{ the class its tests have in the results: OrderForm of OrderForm.test.js (as Testing.Scripts names it) }
function ScriptTestClass(const AFileName: string): string;
{ the forms in the folders of the project in AFolder ("paths" too), by class name; no data modules and frames }
function ScriptForms(const AFolder: string): TArray<TScriptForm>;
{ the components of the form in AFormFile, those of its base forms first. Not what is inside a frame: it is not the form's
  by name. A file with errors gives what was read before them }
function ScriptParts(const AFormFile: string): TArray<TScriptPart>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.IOUtils, System.Json, System.RegularExpressions, System.Generics.Collections, System.Generics.Defaults,
  System.FormText, LumiDocs, LumiProjectFile, LumiFormBases;
{$ENDREGION}

function SpecsOf(const AFolder: string): TArray<string>;
begin
  Result := nil;
  if not HasProjectFile(AFolder) then
    Exit;
  var Project := autofree ParseJsonObject(ReadProjectText(ProjectFileFor(AFolder)));
  if Assigned(Project) and (Project.Types[TestScriptsKey] = jdtArray) then
    for var I := 0 to Project.A[TestScriptsKey].Count - 1 do
      Result := Result + [Project.A[TestScriptsKey].S[I]];
end;

function ProjectTestScripts(const AFolder: string): TArray<string>;
begin
  Result := FilesOfSpecs(AFolder, SpecsOf(AFolder), TestScriptPattern);
end;

function MissingTestScripts(const AFolder: string): TArray<string>;
begin
  Result := nil;
  for var Spec in SpecsOf(AFolder) do
    if Length(FilesOfSpecs(AFolder, [Spec], TestScriptPattern)) = 0 then
      Result := Result + [Spec];
end;

function IsAnothers(const AFolder, AFileName: string): Boolean;
begin
  Result := False;
  var Folder := ExtractFileDir(AFileName);
  while (Length(Folder) > Length(AFolder)) and not Result do
  begin
    Result := HasProjectFile(Folder);
    Folder := ExtractFileDir(Folder);
  end;
end;

function UnlistedTestScripts(const AFolder: string): TArray<string>;
begin
  Result := nil;
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  var Listed := #1 + string.Join(#1, ProjectTestScripts(Folder)).ToLower + #1;
  for var FileName in FilesOfSpecs(Folder, ['.'], TestScriptPattern) do
    if not Listed.Contains(#1 + FileName.ToLower + #1) and not IsAnothers(Folder, FileName) then
      Result := Result + [FileName];
end;

function WithTestScript(const AText, ASpec: string): string;
begin
  var Project := autofree ParseJsonObject(AText);
  if Project = nil then
    raise Exception.Create('the project file is not a JSON object');
  Project.A[TestScriptsKey].Add(ASpec);
  Result := Project.ToJSON(False) + sLineBreak;
end;

function ScriptTestClass(const AFileName: string): string;
begin
  Result := ExtractFileName(AFileName);
  if Result.ToLower.EndsWith('.test.js') then
    Result := Copy(Result, 1, Length(Result) - Length('.test.js'));
  Result := Result.Replace('.', '_').Replace(',', '_');
end;

{ the unit beside AFormFile makes AClass a data module or a frame }
function IsNoWindow(const AFormFile, AClass: string): Boolean;
begin
  var UnitFile := ChangeFileExt(AFormFile, '.pas');
  Result := FileExists(UnitFile) and TRegEx.IsMatch(TFile.ReadAllText(UnitFile, TEncoding.UTF8),
    '\b' + TRegEx.Escape(AClass) + '\s*=\s*class\s*\(\s*([\w.]+\.)?(TDataModule|TFrame)\b', [roIgnoreCase]);
end;

function ScriptForms(const AFolder: string): TArray<TScriptForm>;
begin
  Result := nil;
  for var Folder in ProjectFormFolders(AFolder) do
    for var FileName in TDirectory.GetFiles(Folder, '*.form') do
    begin
      var Parser := autofree TFormTextParser.Create;
      var Header := autofree Parser.ParseHeader(TFile.ReadAllText(FileName, TEncoding.UTF8));
      if (Header = nil) or IsNoWindow(FileName, Header.TypeName) then
        Continue;
      var Item: TScriptForm;
      Item.Name := Header.Name;
      Item.TypeName := Header.TypeName;
      Item.FileName := FileName;
      Result := Result + [Item];
    end;
  TArray.Sort<TScriptForm>(Result, TComparer<TScriptForm>.Construct(
    function(const ALeft, ARight: TScriptForm): Integer
    begin
      Result := CompareText(ALeft.TypeName, ARight.TypeName);
    end));
end;

procedure TakeParts(ANode: TFormObjNode; var AParts: TArray<TScriptPart>);
begin
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    var Child := TFormObjNode(ANode.Children[I]);
    { an inherited one is the base form's, or the frame's it stands in }
    if not Child.IsInherited and (Child.Name <> '') then
    begin
      var Part: TScriptPart;
      Part.Name := Child.Name;
      Part.TypeName := Child.TypeName;
      AParts := AParts + [Part];
    end;
    TakeParts(Child, AParts);
  end;
end;

function ScriptParts(const AFormFile: string): TArray<TScriptPart>;
begin
  Result := nil;
  var Text := TFile.ReadAllText(AFormFile, TEncoding.UTF8);
  for var Source in FindFormBases(AFormFile, Text).Texts + [Text] do
  begin
    var Parser := autofree TFormTextParser.Create;
    var Root := autofree Parser.Parse(Source);
    if Root <> nil then
      TakeParts(Root, Result);
  end;
end;

end.
