unit LumiProjectFile;

{ The project file: one <name>.lumiproj (JSON) in a project folder, its name the project's (Delphi's .dproj).
  Every tool finds it here - lumi, lumilsp, the IDE - so the rule is in one place: a folder holds one project; more
  than one .lumiproj is an error lumi build reports, the others take the first by name.
  An application in several packages names the folders of theirs ("packages", "loadedPackages"): LumiProjectPackages. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json;
{$ENDREGION}

const
  ProjectFileExtension = '.lumiproj';
  { a program's and a package's source (Delphi's .dpr and .dpk are read too: Delphi code opened or imported) }
  ProgramFileExtension = '.fpr';
  PackageFileExtension = '.fpk';

{ the folder's project files, sorted by name (more than one: an error of lumi build) }
function ProjectFilesIn(const AFolder: string): TArray<string>;

{ the folder's project file ('' none): its .lumiproj, the first by name when there are more }
function ProjectFileOf(const AFolder: string): string;

{ a new project's file: AName.lumiproj in AFolder (no name: the folder's) }
function NewProjectFileOf(const AFolder: string; const AName: string = ''): string;

{ the project file to read or write: the one there, else a new one named after the folder }
function ProjectFileFor(const AFolder: string): string;

{ the folder holds a project file }
function HasProjectFile(const AFolder: string): Boolean;

{ a project file's name: *.lumiproj }
function IsProjectFileName(const AFileName: string): Boolean;

{ the project's name: its file's, else the folder's }
function ProjectNameOf(const AFolder: string): string;

{ a program's source: .fpr (Delphi's .dpr too) }
function IsProgramFileName(const AFileName: string): Boolean;

{ a package's source: .fpk (Delphi's .dpk too) }
function IsPackageFileName(const AFileName: string): Boolean;

{ a project file's text (UTF-8). One another program is writing at this moment - Git, an editor - is waited for, a second
  at most; then EFOpenError }
function ReadProjectText(const AFileName: string): string;

{ The text of AName in a file people write by hand; '' when it is not there, or a list or an object is in its place.
  TJsonObject.S raises for those two }
function PlainText(ADoc: TJsonObject; const AName: string): string;

{ The folder below a project's out\ that a build in AConfiguration fills - the program and what it is made from - with its
  trailing delimiter: 'debug\', 'release\', 'my config\'. A project without configurations ('') builds into 'debug\'.
  Characters a folder's name cannot hold become '_' }
function BuildFolderOf(const AConfiguration: string): string;

{ The folders with compiled units in them below AOutput (a project's out\), whichever configuration or system they are
  of: full paths, unsorted, empty when nothing is built }
function UnitFoldersIn(const AOutput: string): TArray<string>;

{ The file AName that the latest build left below AOutput (a project's out\), of any configuration: beside the program
  by default. Where no build left one, the path it would have in out\debug; that file is not there }
function LatestBuildFile(const AOutput, AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils;
{$ENDREGION}

function ReadProjectText(const AFileName: string): string;
begin
  Result := '';
  var Until_ := GetTickCount64 + 1000;
  while True do
    try
      Exit(TFile.ReadAllText(AFileName, TEncoding.UTF8));
    except
      on EFOpenError do
      begin
        if not FileExists(AFileName) or (GetTickCount64 > Until_) then
          raise;
        Sleep(20);
      end;
    end;
end;

function PlainText(ADoc: TJsonObject; const AName: string): string;
begin
  Result := if ADoc.Contains(AName) and not (ADoc.Types[AName] in [jdtArray, jdtObject]) then ADoc.S[AName] else '';
end;

function ProjectFilesIn(const AFolder: string): TArray<string>;
begin
  Result := nil;
  if AFolder = '' then
    Exit;

  var Folder := IncludeTrailingPathDelimiter(AFolder);
  var Names := TStringList.Create;
  try
    Names.Sorted := True;
    Names.CaseSensitive := False;
    var Found: TSearchRec;
    if FindFirst(Folder + '*' + ProjectFileExtension, faAnyFile and not faDirectory, Found) = 0 then
      try
        repeat
          { the mask matches longer extensions too (8.3 names): the extension itself }
          if IsProjectFileName(Found.Name) then
            Names.Add(Found.Name);
        until FindNext(Found) <> 0;
      finally
        FindClose(Found);
      end;

    for var Index := 0 to Names.Count - 1 do
      Result := Result + [Folder + Names[Index]];
  finally
    Names.Free;
  end;
end;

function ProjectFileOf(const AFolder: string): string;
begin
  var Files := ProjectFilesIn(AFolder);
  Result := if Length(Files) > 0 then Files[0] else '';
end;

function NewProjectFileOf(const AFolder: string; const AName: string): string;
begin
  var Name := AName;
  if Name = '' then
    Name := ExtractFileName(ExcludeTrailingPathDelimiter(AFolder));
  Result := IncludeTrailingPathDelimiter(AFolder) + Name + ProjectFileExtension;
end;

function ProjectFileFor(const AFolder: string): string;
begin
  Result := ProjectFileOf(AFolder);
  if Result = '' then
    Result := NewProjectFileOf(AFolder);
end;

function HasProjectFile(const AFolder: string): Boolean;
begin
  Result := ProjectFileOf(AFolder) <> '';
end;

function IsProjectFileName(const AFileName: string): Boolean;
begin
  Result := SameText(ExtractFileExt(AFileName), ProjectFileExtension);
end;

function ProjectNameOf(const AFolder: string): string;
begin
  var ProjectFile := ProjectFileOf(AFolder);
  if ProjectFile <> '' then
    Result := ChangeFileExt(ExtractFileName(ProjectFile), '')
  else
    Result := ExtractFileName(ExcludeTrailingPathDelimiter(AFolder));
end;

function IsProgramFileName(const AFileName: string): Boolean;
begin
  var Extension := ExtractFileExt(AFileName);
  Result := SameText(Extension, ProgramFileExtension) or SameText(Extension, '.dpr');
end;

function IsPackageFileName(const AFileName: string): Boolean;
begin
  var Extension := ExtractFileExt(AFileName);
  Result := SameText(Extension, PackageFileExtension) or SameText(Extension, '.dpk');
end;

function BuildFolderOf(const AConfiguration: string): string;
begin
  Result := LowerCase(Trim(AConfiguration));
  for var I := 1 to Length(Result) do
    if (Result[I] < ' ') or (Pos(Result[I], '\/:*?"<>|') > 0) then
      Result[I] := '_';
  { a name of dots is no folder, and a dot at the end is lost }
  while Result.EndsWith('.') do
    SetLength(Result, Length(Result) - 1);
  if Result = '' then
    Result := 'debug';
  Result := Result + PathDelim;
end;

{ out\ itself (the platform's own tests and projects with that outputDir), each configuration's folder, and the folder of
  a build for Linux in either }
function BuildFoldersIn(const AOutput: string): TArray<string>;
begin
  Result := nil;
  var Output := IncludeTrailingPathDelimiter(AOutput);
  if not DirectoryExists(Output) then
    Exit;
  Result := [Output];
  for var Folder in TDirectory.GetDirectories(Output) do
  begin
    Result := Result + [Folder + PathDelim];
    if DirectoryExists(Folder + PathDelim + 'linux64') then
      Result := Result + [Folder + PathDelim + 'linux64' + PathDelim];
  end;
end;

function UnitFoldersIn(const AOutput: string): TArray<string>;
begin
  Result := nil;
  for var Folder in BuildFoldersIn(AOutput) do
    for var Name in ['dcu', 'dcu-debug'] do
      if DirectoryExists(Folder + Name) then
        Result := Result + [Folder + Name];
end;

function LatestBuildFile(const AOutput, AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(AOutput) + BuildFolderOf('') + AName;
  var Latest: TDateTime := 0;
  for var Folder in BuildFoldersIn(AOutput) do
    if FileExists(Folder + AName) then
    begin
      var Written := TFile.GetLastWriteTime(Folder + AName);
      if Written > Latest then
      begin
        Latest := Written;
        Result := Folder + AName;
      end;
    end;
end;

end.
