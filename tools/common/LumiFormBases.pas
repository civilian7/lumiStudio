unit LumiFormBases;

(* The form files a form is built on ("form Child: TChild extends TBase {"): where the base's file is found. The
  designer (the IDE), lumidesign (formcheck, fmt) and whatever else reads a form without its program ask here, so the
  rule is in one place, and it is the build's: a base form is a class the form's unit uses.

  Looked in, in this order:
    1. the form's own folder;
    2. the folders of the project it belongs to - the nearest project file above it, its "paths", the packages of its
       own it names ("packages", "loadedPackages") and their "paths"; then the ones of a project further up, and of the
       project the caller has open.
  A file outside the form's folder is the base only when the form's unit uses the unit beside it: two packages may
  each have a TBaseDialog. A base that is not found is a diagnostic (LUMI1014), never passed over. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.FormText;
{$ENDREGION}

type
  TFormBases = record
    { the base forms' files and their texts, the farthest first }
    Files, Texts: TArray<string>;
    { a base that was not found (one, the chain ends there), or none }
    Problems: TFormDiagnostics;
  end;

{ the base forms of AFormFile, whose text is AText now. AOpenProject: the folder of a project to look in too }
function FindFormBases(const AFormFile, AText: string; const AOpenProject: string = ''): TFormBases;

{ the folders a class of AFormFile may come from: its own, then its projects' (as above); each with its last \ }
function FormFoldersOf(const AFormFile: string; const AOpenProject: string = ''): TArray<string>;

{ the folders the project in AFolder takes its units and forms from: its own, its "paths", its packages'; each with its last \.
  nil when there is no project }
function ProjectFormFolders(const AFolder: string): TArray<string>;

{ True if AClass is declared by a unit of the project: AFormFile's own, or one that its unit uses and that is in one of
  FormFoldersOf. For who reads a form without its program: such a class (a frame, a control of the project's) is not
  registered there, and the program knows it }
function IsClassOfProject(const AFormFile, AClass: string; const AOpenProject: string = ''): Boolean;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.RegularExpressions, System.Json, LumiProjectFile, LumiProjectPackages;
{$ENDREGION}

type
  TFormHeader = record
    TypeName, BaseTypeName: string;
    Line, Col: Integer;
  end;

{ what the file's header says; the rest of the file is not read, and may have errors }
function HeaderOf(const AText: string): TFormHeader;
begin
  Result := Default(TFormHeader);
  var Parser := autofree TFormTextParser.Create;
  var Header := autofree Parser.ParseHeader(AText);
  if Header = nil then
    Exit;
  Result.TypeName := Header.TypeName;
  Result.BaseTypeName := Header.BaseTypeName;
  Result.Line := Header.Line;
  Result.Col := Header.Col;
end;

procedure AddFolder(var AFolders: TArray<string>; const AFolder: string);
begin
  var Folder := IncludeTrailingPathDelimiter(ExpandFileName(AFolder));
  for var Known in AFolders do
    if SameText(Known, Folder) then
      Exit;
  if DirectoryExists(Folder) then
    AFolders := AFolders + [Folder];
end;

{ the folders of the project in AFolder. The platform's folder ($(LUMI) in a path) is above the tool's own }
procedure AddProjectFolders(var AFolders: TArray<string>; const AFolder: string);
begin
  var ProjectFile := ProjectFileOf(AFolder);
  if ProjectFile = '' then
    Exit;
  var Project := autofree ParseJsonObject(ReadProjectText(ProjectFile));
  if Project = nil then
    Exit;

  var ProjectFolder := IncludeTrailingPathDelimiter(AFolder);
  var PlatformFolder := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\');
  AddFolder(AFolders, ProjectFolder);
  if Project.Types['paths'] = jdtArray then
    for var I := 0 to Project.A['paths'].Count - 1 do
      AddFolder(AFolders, PathOfProject(Project.A['paths'].S[I], ProjectFolder, PlatformFolder));
  if Project.Types['main'] = jdtString then
    for var UnitFile in NamedUnitFiles(ProjectFolder + PlainText(Project, 'main'), AFolders) do
      AddFolder(AFolders, ExtractFilePath(UnitFile));
  if not HasProjectPackages(Project) then
    Exit;
  { what is wrong with the list of packages is the build's to say }
  var Ignored: TArray<TPackageProblem>;
  for var Package in ReadProjectPackages(ProjectFolder, Project, PlatformFolder, Ignored) do
    for var Folder in Package.Folders do
      AddFolder(AFolders, Folder);
end;

function ProjectFormFolders(const AFolder: string): TArray<string>;
begin
  Result := nil;
  AddProjectFolders(Result, ExcludeTrailingPathDelimiter(ExpandFileName(AFolder)));
end;

function FormFoldersOf(const AFormFile, AOpenProject: string): TArray<string>;
begin
  Result := nil;
  var Folder := ExtractFileDir(ExpandFileName(AFormFile));
  AddFolder(Result, Folder);
  while Folder <> '' do
  begin
    AddProjectFolders(Result, Folder);
    var Above := ExtractFileDir(Folder);
    if Above = Folder then
      Break;
    Folder := Above;
  end;
  if AOpenProject <> '' then
    AddProjectFolders(Result, ExpandFileName(AOpenProject));
end;

{ the units the form's unit uses in its interface, where its class's parent comes from; IsThere: there is such a unit }
function UsedUnits(const AFormFile: string; out AIsThere: Boolean): TStringArray;
begin
  Result := nil;
  var UnitFile := ChangeFileExt(AFormFile, '.pas');
  AIsThere := FileExists(UnitFile);
  if AIsThere then
    Result := PackageClauseIn(TFile.ReadAllText(UnitFile, TEncoding.UTF8), 'uses');
end;

function IndexOfUnit(const AFormFile: string; const AUnits: TStringArray): Integer;
begin
  for var I := 0 to High(AUnits) do
    if SameText(AUnits[I], ChangeFileExt(ExtractFileName(AFormFile), '')) then
      Exit(I);
  Result := -1;
end;

{ the files in AFolder whose form is an AClass }
function FormFilesOfClass(const AFolder, AClass: string): TArray<string>;
begin
  Result := nil;
  for var Candidate in TDirectory.GetFiles(AFolder, '*.form') do
    if SameText(HeaderOf(TFile.ReadAllText(Candidate, TEncoding.UTF8)).TypeName, AClass) then
      Result := Result + [Candidate];
end;

{ the file of AClass, the base AFormFile's form names; '' with AReason when there is none to take }
function BaseFileOf(const AFormFile, AClass: string; const AFolders: TArray<string>; out AReason: string): string;
begin
  Result := '';
  AReason := '';
  var HasUnit: Boolean;
  var Units := UsedUnits(AFormFile, HasUnit);
  { the last unit used that has the class is the one the compiler takes; of the same unit's files the first folder's }
  var Best := -1;
  var Others: TArray<string> := nil;
  for var I := 0 to High(AFolders) do
  begin
    for var Candidate in FormFilesOfClass(AFolders[I], AClass) do
    begin
      var Used := IndexOfUnit(Candidate, Units);
      if Used > Best then
      begin
        Best := Used;
        Result := Candidate;
      end
      else if Used < 0 then
        Others := Others + [Candidate];
    end;
    { its own folder is asked first, and needs no uses clause }
    if I = 0 then
    begin
      if (Result = '') and (Length(Others) > 0) then
        Result := Others[0];
      if Result <> '' then
        Exit;
    end;
  end;
  if Result <> '' then
    Exit;

  if Length(Others) = 0 then
    AReason := 'no form file of that class is in ' + string.Join(', ', AFolders)
  else if HasUnit then
    AReason := Format('%s does not use the unit of %s', [ExtractFileName(ChangeFileExt(AFormFile, '.pas')),
      string.Join(', ', Others)])
  else if Length(Others) = 1 then
    Result := Others[0]
  else
    AReason := 'more than one form file is of that class: ' + string.Join(', ', Others);
end;

function DeclaresClass(const AUnitFile, AClass: string): Boolean;
begin
  var Code := TRegEx.Replace(TFile.ReadAllText(AUnitFile, TEncoding.UTF8), '\{[^}]*\}|\(\*.*?\*\)|//[^\r\n]*', ' ', [roSingleLine]);
  Result := TRegEx.IsMatch(Code, '\b' + TRegEx.Escape(AClass) + '\s*=\s*class\b(?!\s*of\b)', [roIgnoreCase]);
end;

function IsClassOfProject(const AFormFile, AClass, AOpenProject: string): Boolean;
begin
  var HasUnit: Boolean;
  var Units := UsedUnits(AFormFile, HasUnit);
  if not HasUnit then
    Exit(False);
  if DeclaresClass(ChangeFileExt(AFormFile, '.pas'), AClass) then
    Exit(True);
  for var Folder in FormFoldersOf(AFormFile, AOpenProject) do
    for var Name in Units do
      if FileExists(Folder + Name + '.pas') and DeclaresClass(Folder + Name + '.pas', AClass) then
        Exit(True);
  Result := False;
end;

function FindFormBases(const AFormFile, AText, AOpenProject: string): TFormBases;
begin
  Result := Default(TFormBases);
  var Current := ExpandFileName(AFormFile);
  var Header := HeaderOf(AText);
  var Seen: TArray<string> := [Current];
  while Header.BaseTypeName <> '' do
  begin
    var Reason: string;
    var BaseFile := BaseFileOf(Current, Header.BaseTypeName, FormFoldersOf(Current, AOpenProject), Reason);
    for var Known in Seen do
      if (BaseFile <> '') and SameText(Known, BaseFile) then
      begin
        Reason := 'the forms extend each other in a circle: ' + string.Join(', ', Seen);
        BaseFile := '';
      end;
    if BaseFile = '' then
    begin
      var Problem := Default(TFormDiagnostic);
      Problem.FileName := if Length(Seen) = 1 then AFormFile else Current;
      Problem.Line := Header.Line;
      Problem.Col := Header.Col;
      Problem.Code := 'LUMI1014';
      Problem.Message := Format('the base form "%s" of %s was not found: %s', [Header.BaseTypeName, Header.TypeName, Reason]);
      Result.Problems := [Problem];
      Exit;
    end;
    Current := BaseFile;
    Seen := Seen + [Current];
    var Text := TFile.ReadAllText(Current, TEncoding.UTF8);
    Result.Files := [Current] + Result.Files;
    Result.Texts := [Text] + Result.Texts;
    Header := HeaderOf(Text);
  end;
end;

end.
