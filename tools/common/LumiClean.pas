unit LumiClean;

{ What a clean of a project removes - lumi clean and the IDE's Project > Clean. The rules are narrow on purpose:
  nothing removed here can be got back.

  - the build output, out\ (its archive\ folder stays: Archive Project's backups). A project with an "outputDir" of
    its own loses only its program there: the folder may hold other things.
  - an editor's and a compiler's leftovers beside the sources: *.~* backups; *.bak and *.tmp named after a source
    that is there; *.ppu and *.o of a unit whose source is there
  - __history and __recovery folders, only when asked (AAll): they are older versions of the sources

  Hidden folders, folders with a repository of their own and reparse points (junctions) are not entered; a junction
  inside what is removed goes itself, not what it points at. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes;
{$ENDREGION}

type
  TCleanItem = record
    { full path }
    Path: string;
    IsFolder: Boolean;
    { bytes, a folder's with all in it }
    Size: Int64;
    { why it could not be removed ('' removed, or not tried yet) }
    Error: string;
  end;

{ What a clean of the project in AFolder would remove; nothing is touched. AAll: __history and __recovery too. Raises
  when AFolder holds no project file (out\ of another folder is not a build's) or the file is not JSON. }
function CleanPlan(const AFolder: string; AAll: Boolean): TArray<TCleanItem>;

{ Removes the items; one that cannot be removed (a program still running) keeps its reason in Error and the others
  go on. }
procedure CleanRemove(var AItems: TArray<TCleanItem>);

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.JSON, Winapi.Windows, LumiProjectFile;
{$ENDREGION}

const
  SourceExtensions: array[0..6] of string = ('.pas', '.inc', '.fpr', '.fpk', '.dpr', '.form', ProjectFileExtension);

function IsLink(const APath: string): Boolean;
begin
  var Attributes := GetFileAttributesW(PWideChar(UnicodeString(APath)));
  Result := (Attributes <> INVALID_FILE_ATTRIBUTES) and (Attributes and FILE_ATTRIBUTE_REPARSE_POINT <> 0);
end;

function IsHidden(const APath: string): Boolean;
begin
  var Attributes := GetFileAttributesW(PWideChar(UnicodeString(APath)));
  Result := (Attributes <> INVALID_FILE_ATTRIBUTES) and (Attributes and FILE_ATTRIBUTE_HIDDEN <> 0);
end;

function SizeOfFile(const AFileName: string): Int64;
begin
  var Found: TSearchRec;
  Result := 0;
  if FindFirst(AFileName, faAnyFile, Found) = 0 then
  begin
    Result := Found.Size;
    FindClose(Found);
  end;
end;

function SizeOfFolder(const AFolder: string): Int64;
begin
  Result := 0;
  if IsLink(AFolder) then
    Exit;
  for var FileName in TDirectory.GetFiles(AFolder) do
    Inc(Result, SizeOfFile(FileName));
  for var Folder in TDirectory.GetDirectories(AFolder) do
    Inc(Result, SizeOfFolder(Folder));
end;

procedure Add(var AItems: TArray<TCleanItem>; const APath: string; AIsFolder: Boolean);
begin
  var Item := Default(TCleanItem);
  Item.Path := APath;
  Item.IsFolder := AIsFolder;
  Item.Size := if AIsFolder then SizeOfFolder(APath) else SizeOfFile(APath);
  AItems := AItems + [Item];
end;

{ X.pas.bak and X.bak beside X.pas }
function NamedAfterSource(const AFileName: string): Boolean;
begin
  var Stem := ChangeFileExt(AFileName, '');
  for var Extension in SourceExtensions do
    if SameText(ExtractFileExt(Stem), Extension) then
      Exit(FileExists(Stem))
    else if FileExists(Stem + Extension) then
      Exit(True);
  Result := False;
end;

function IsLeftover(const AFileName: string): Boolean;
begin
  var Extension := LowerCase(ExtractFileExt(AFileName));
  if Extension.StartsWith('.~') then
    Exit(True);
  if (Extension = '.bak') or (Extension = '.tmp') then
    Exit(NamedAfterSource(AFileName));
  { a .o alone may be a library the project links: only beside the unit's own .ppu and source }
  if (Extension = '.ppu') or (Extension = '.o') then
    Exit(FileExists(ChangeFileExt(AFileName, '.pas')) and FileExists(ChangeFileExt(AFileName, '.ppu')));
  Result := False;
end;

procedure PlanSources(const AFolder: string; AIsRoot, AAll: Boolean; var AItems: TArray<TCleanItem>);
begin
  for var FileName in TDirectory.GetFiles(AFolder) do
    if IsLeftover(FileName) then
      Add(AItems, FileName, False);
  for var Folder in TDirectory.GetDirectories(AFolder) do
  begin
    var Name := LowerCase(ExtractFileName(Folder));
    if IsLink(Folder) or IsHidden(Folder) or Name.StartsWith('.') or (AIsRoot and (Name = 'out')) or
      DirectoryExists(TPath.Combine(Folder, '.git')) then
      Continue;
    if (Name = '__history') or (Name = '__recovery') then
    begin
      if AAll then
        Add(AItems, Folder, True);
      Continue;
    end;
    PlanSources(Folder, False, AAll, AItems);
  end;
end;

{ the project's program in an "outputDir" of its own: the project's, or a configuration's; $(CONFIG) is each
  configuration's name }
procedure PlanProgram(const AFolder: string; AProject: TJsonObject; var AItems: TArray<TCleanItem>);
begin
  var Name := ChangeFileExt(ExtractFileName(PlainText(AProject, 'main')), '');
  if Name = '' then
    Exit;
  var Configs: TArray<string> := ['Debug', 'Release'];
  var Settings: TArray<string> := [AProject.S['outputDir']];
  if AProject.Types['configurations'] = jdtObject then
  begin
    var All := AProject.O['configurations'];
    for var I := 0 to All.Count - 1 do
    begin
      Configs := Configs + [All.Names[I]];
      if All.Types[All.Names[I]] = jdtObject then
        Settings := Settings + [All.O[All.Names[I]].S['outputDir']];
    end;
  end;
  var Output := IncludeTrailingPathDelimiter(TPath.Combine(AFolder, 'out')).ToLower;
  var Listed := autofree TStringList.Create;
  Listed.CaseSensitive := False;
  for var Setting in Settings do
    if Trim(Setting) <> '' then
      for var Config in Configs do
      begin
        var Dir := Setting.Replace('$(CONFIG)', Config, [rfReplaceAll, rfIgnoreCase]);
        if TPath.IsRelativePath(Dir) then
          Dir := TPath.Combine(AFolder, Dir);
        Dir := ExpandFileName(Dir);
        { out\ is taken whole }
        if IncludeTrailingPathDelimiter(Dir).ToLower.StartsWith(Output) then
          Continue;
        for var Extension in ['.exe', '.dll', '.fpl', '.dbg', '.map'] do
        begin
          var FileName := TPath.Combine(Dir, Name + Extension);
          if (Listed.IndexOf(FileName) < 0) and FileExists(FileName) then
          begin
            Listed.Add(FileName);
            Add(AItems, FileName, False);
          end;
        end;
        { a build for Linux is in a folder of its own there (LumiTarget) }
        for var LinuxName in [Name, 'lib' + Name + '.so'] do
        begin
          var FileName := TPath.Combine(TPath.Combine(Dir, 'linux64'), LinuxName);
          if (Listed.IndexOf(FileName) < 0) and FileExists(FileName) then
          begin
            Listed.Add(FileName);
            Add(AItems, FileName, False);
          end;
        end;
      end;
end;

procedure PlanOutput(const AFolder: string; var AItems: TArray<TCleanItem>);
begin
  var Output := TPath.Combine(AFolder, 'out');
  if DirectoryExists(Output) then
    if IsLink(Output) or not DirectoryExists(TPath.Combine(Output, 'archive')) then
      Add(AItems, Output, True)
    else
    begin
      for var Folder in TDirectory.GetDirectories(Output) do
        if not SameText(ExtractFileName(Folder), 'archive') then
          Add(AItems, Folder, True);
      for var FileName in TDirectory.GetFiles(Output) do
        Add(AItems, FileName, False);
    end;
  var Project := ParseJsonObject(TFile.ReadAllText(ProjectFileOf(AFolder), TEncoding.UTF8));
  if Project = nil then
    raise Exception.Create(ProjectFileOf(AFolder) + ' is not a JSON object');
  try
    PlanProgram(AFolder, Project, AItems);
  finally
    Project.Free;
  end;
end;

function CleanPlan(const AFolder: string; AAll: Boolean): TArray<TCleanItem>;
begin
  Result := nil;
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  if not HasProjectFile(Folder) then
    raise Exception.Create('no project file (*' + ProjectFileExtension + ') in ' + Folder);
  PlanOutput(Folder, Result);
  PlanSources(Folder, True, AAll, Result);
end;

procedure RemoveTree(const AFolder: string);
begin
  if not IsLink(AFolder) then
  begin
    for var FileName in TDirectory.GetFiles(AFolder) do
      TFile.Delete(FileName);
    for var Folder in TDirectory.GetDirectories(AFolder) do
      RemoveTree(Folder);
  end;
  if not RemoveDir(AFolder) then
    RaiseLastOSError;
end;

procedure CleanRemove(var AItems: TArray<TCleanItem>);
begin
  for var I := 0 to High(AItems) do
    try
      if AItems[I].IsFolder then
        RemoveTree(AItems[I].Path)
      else
        TFile.Delete(AItems[I].Path);
    except
      on E: Exception do
        AItems[I].Error := E.Message;
    end;
end;

end.
