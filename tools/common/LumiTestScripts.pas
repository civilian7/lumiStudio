unit LumiTestScripts;

{ A test project's scripts (*.test.js: Testing.Scripts), which are the project's own: .lumiproj "testScripts" lists them
  as files, folders or patterns. One place for lumi and the IDE, so both see the same set. }

interface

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

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Json, LumiDocs, LumiProjectFile;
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

end.
