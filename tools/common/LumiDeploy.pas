unit LumiDeploy;

{ What a built program needs on another computer, and that laid out in a folder: lumi package's dist (out\dist) and
  the IDE's Project > Deployment. One place for both, so the folder an installer carries is the one the IDE copies. }

interface

{$REGION 'uses'}
uses
  SysUtils, Classes;
{$ENDREGION}

const
  { the build's own folders under a program's folder (out\ by default): never deployed }
  BuildFolders: array[0..6] of string = ('dcu', 'dcu-debug', 'dist', 'installer', 'installtest', 'manual', 'shot');

{ the program's own folder (itself, its forms and data: not BuildFolders, not .dbg) and what it runs on from the platform's
  bin (ABin): the packages and libraries it imports, theirs after them, a native library a module names in its code
  (loaded when needed, libssl-3-x64.dll), and ALoaded's (the modules it loads while it runs, by name) }
function DeploymentFiles(const AProgram, ABin: string; const ALoaded: TArray<string> = nil): TArray<string>;

type
  TRuntimeModuleKind = (rmPackage, rmNative, rmWindows);

  { a module a program needs to run }
  TRuntimeModule = record
    Name: string;
    { where it was found ('' nowhere; a Windows API set has no file) }
    FileName: string;
    Kind: TRuntimeModuleKind;
    Found: Boolean;
    { loaded when it is used, not as the program starts: named in the code, delay-loaded, or in ALoaded }
    OnDemand: Boolean;
    { names its importers want that this package does not export: built from other sources (0xC0000139 at the start) }
    MissingNames: Integer;
    NeededBy: TArray<string>;
  end;

{ the packages and libraries a program runs on, theirs after them, looked for beside the program, in ABin, then in
  Windows - the ones not found too (DeploymentFiles has only files). Windows' own are listed, not followed }
function RuntimeModules(const AProgram, ABin: string; const ALoaded: TArray<string> = nil): TArray<TRuntimeModule>;

{ where a deployed file goes under a folder: the program's folder keeps its layout, bin's modules go beside the
  program }
function DeploymentTarget(const AProgram, AFileName, AFolder: string): string;

{ AFiles copied into AFolder (emptied first when AClean) as DeploymentTarget places them; the files written }
function DeployFiles(const AProgram: string; const AFiles: TArray<string>; const AFolder: string;
  AClean: Boolean): TArray<string>;

{ the files under a folder, its subfolders' too }
function FilesUnder(const AFolder: string): TArray<string>;

implementation

uses
  LumiPe;

function FilesUnder(const AFolder: string): TArray<string>;
var
  Found: TSearchRec;
begin
  Result := nil;
  var Folder := IncludeTrailingPathDelimiter(AFolder);
  if FindFirst(Folder + '*', faAnyFile, Found) = 0 then
  try
    repeat
      if (Found.Name = '.') or (Found.Name = '..') then
        Continue;
      if (Found.Attr and faDirectory) <> 0 then
        Result := Result + FilesUnder(Folder + Found.Name)
      else
        Result := Result + [Folder + Found.Name];
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

function FilesIn(const AFolder, AMask: string): TArray<string>;
var
  Found: TSearchRec;
begin
  Result := nil;
  var Folder := IncludeTrailingPathDelimiter(AFolder);
  if FindFirst(Folder + AMask, faAnyFile and not faDirectory, Found) = 0 then
  try
    repeat
      Result := Result + [Folder + Found.Name];
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

function FileBytesText(const AFileName: string): string;
begin
  var Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    var Bytes: TBytes;
    SetLength(Bytes, Stream.Size);
    if Length(Bytes) > 0 then
      Stream.ReadBuffer(Bytes[0], Length(Bytes));
    { a name as the code holds it: ANSI or UTF-16 }
    Result := LowerCase(TEncoding.ANSI.GetString(Bytes)) + LowerCase(TEncoding.Unicode.GetString(Bytes));
  finally
    Stream.Free;
  end;
end;

{ a path under a program's folder that is in one of the build's folders }
function InBuildFolder(const ARelative: string): Boolean;
begin
  Result := False;
  var First := ARelative;
  if Pos('\', First) = 0 then
    Exit;
  First := Copy(First, 1, Pos('\', First) - 1);
  for var Name in BuildFolders do
    if SameText(First, Name) then
      Exit(True);
end;

function DeploymentFiles(const AProgram, ABin: string; const ALoaded: TArray<string>): TArray<string>;
begin
  Result := nil;
  if not FileExists(AProgram) then
    Exit;
  var Bin := IncludeTrailingPathDelimiter(ABin);
  var Seen := TStringList.Create;
  try
    Seen.CaseSensitive := False;
    { the program's own folder: itself, its forms and data (out\dcu is the compiler's) }
    var OwnFolder := ExtractFilePath(ExpandFileName(AProgram));
    for var FileName in FilesUnder(OwnFolder) do
      if not InBuildFolder(Copy(FileName, Length(OwnFolder) + 1, MaxInt)) and
        not SameText(ExtractFileExt(FileName), '.dbg') then
      begin
        Seen.Add(ExtractFileName(FileName));
        Result := Result + [FileName];
      end;
    var Natives := FilesIn(Bin, '*.dll');
    { the program and the modules beside it (a package of its own folder imports from bin too), and the ones it
      loads while it runs }
    var Queue: TArray<string> := [AProgram];
    for var FileName in Result do
      if (SameText(ExtractFileExt(FileName), '.fpl') or SameText(ExtractFileExt(FileName), '.dll')) and
        SameText(ExtractFilePath(FileName), OwnFolder) then
        Queue := Queue + [FileName];
    for var Loaded in ALoaded do
    begin
      var Name := ExtractFileName(Loaded);
      if (Seen.IndexOf(Name) < 0) and FileExists(Bin + Name) then
      begin
        Seen.Add(Name);
        Result := Result + [Bin + Name];
        Queue := Queue + [Bin + Name];
      end;
    end;
    while Length(Queue) > 0 do
    begin
      var Module := Queue[0];
      Delete(Queue, 0, 1);
      var Wanted: TArray<string> := nil;
      for var Import in ReadImports(Module) do
        Wanted := Wanted + [Import.Module];
      var Content := FileBytesText(Module);
      for var Native in Natives do
        if Pos(LowerCase(ExtractFileName(Native)), Content) > 0 then
          Wanted := Wanted + [ExtractFileName(Native)];
      for var Name in Wanted do
        if (Seen.IndexOf(Name) < 0) and FileExists(Bin + Name) then
        begin
          Seen.Add(Name);
          Result := Result + [Bin + Name];
          Queue := Queue + [Bin + Name];
        end;
    end;
  finally
    Seen.Free;
  end;
end;

function RuntimeModules(const AProgram, ABin: string; const ALoaded: TArray<string>): TArray<TRuntimeModule>;
begin
  var Modules: TArray<TRuntimeModule> := nil;
  if not FileExists(AProgram) then
    Exit(nil);
  var OwnFolder := ExtractFilePath(ExpandFileName(AProgram));
  var Bin := IncludeTrailingPathDelimiter(ABin);
  var Windows := IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemRoot')) + 'System32\';
  var Queue: TArray<string> := [ExpandFileName(AProgram)];
  { who loads what as it starts: 'importer|module' }
  var AtStart: TArray<string> := nil;

  { the module's place in Modules: added, and followed, the first time }
  var Need := function(const AName, ABy: string; AOnDemand: Boolean): Integer
    begin
      if not AOnDemand then
        AtStart := AtStart + [LowerCase(ABy + '|' + AName)];
      for var Index := 0 to High(Modules) do
        if SameText(Modules[Index].Name, AName) then
        begin
          for var By in Modules[Index].NeededBy do
            if SameText(By, ABy) then
              Exit(Index);
          Modules[Index].NeededBy := Modules[Index].NeededBy + [ABy];
          Exit(Index);
        end;

      var Module := Default(TRuntimeModule);
      Module.Name := AName;
      Module.OnDemand := True;
      Module.NeededBy := [ABy];
      Module.Kind := if SameText(ExtractFileExt(AName), '.fpl') then rmPackage else rmNative;
      if SameText(Copy(AName, 1, 7), 'api-ms-') or SameText(Copy(AName, 1, 7), 'ext-ms-') then
      begin
        Module.Kind := rmWindows;
        Module.Found := True;
      end
      else if FileExists(OwnFolder + AName) then
        Module.FileName := OwnFolder + AName
      else if FileExists(Bin + AName) then
        Module.FileName := Bin + AName
      else if FileExists(Windows + AName) then
      begin
        Module.Kind := rmWindows;
        Module.FileName := Windows + AName;
      end;
      if Module.FileName <> '' then
      begin
        Module.Found := True;
        if Module.Kind <> rmWindows then
          Queue := Queue + [Module.FileName];
      end;
      Modules := Modules + [Module];
      Result := High(Modules);
    end;

  for var Loaded in ALoaded do
    Need(ExtractFileName(Loaded), ExtractFileName(AProgram), True);
  var Natives := FilesIn(Bin, '*.dll') + FilesIn(OwnFolder, '*.dll');
  var Exported := TStringList.Create(True);
  try
    while Length(Queue) > 0 do
    begin
      var FileName := Queue[0];
      Delete(Queue, 0, 1);
      var By := ExtractFileName(FileName);
      var Delayed: TStringArray;
      for var Name in ReadImportModules(FileName, Delayed) do
        Need(Name, By, False);
      for var Name in Delayed do
        Need(Name, By, True);

      { what it wants of each package, against what the package has }
      for var Import in ReadImports(FileName) do
      begin
        if not SameText(ExtractFileExt(Import.Module), '.fpl') then
          Continue;
        var Index := 0;
        while not SameText(Modules[Index].Name, Import.Module) do
          Inc(Index);
        if not Modules[Index].Found then
          Continue;
        var At := Exported.IndexOf(LowerCase(Import.Module));
        if At < 0 then
        begin
          var Names := ReadExports(Modules[Index].FileName);
          Names.CaseSensitive := True;
          Names.Sorted := True;
          At := Exported.AddObject(LowerCase(Import.Module), Names);
        end;
        if TStringList(Exported.Objects[At]).IndexOf(Import.Name) < 0 then
          Inc(Modules[Index].MissingNames);
      end;

      { a library named in its code: loaded when needed }
      var Content := FileBytesText(FileName);
      for var Native in Natives do
        if not SameText(ExtractFileName(Native), By) and (Pos(LowerCase(ExtractFileName(Native)), Content) > 0) then
          Need(ExtractFileName(Native), By, True);
    end;
  finally
    Exported.Free;
  end;

  { loaded as the program starts: what it imports, and theirs - not what only a library loaded later imports }
  var Starting: TArray<string> := [LowerCase(ExtractFileName(AProgram))];
  while Length(Starting) > 0 do
  begin
    var By := Starting[0];
    Delete(Starting, 0, 1);
    for var Index := 0 to High(Modules) do
      if Modules[Index].OnDemand then
        for var Pair in AtStart do
          if Pair = By + '|' + LowerCase(Modules[Index].Name) then
          begin
            Modules[Index].OnDemand := False;
            Starting := Starting + [LowerCase(Modules[Index].Name)];
            Break;
          end;
  end;
  Result := Modules;
end;

function DeploymentTarget(const AProgram, AFileName, AFolder: string): string;
begin
  var OwnFolder := ExtractFilePath(ExpandFileName(AProgram));
  var Relative := if SameText(Copy(AFileName, 1, Length(OwnFolder)), OwnFolder) then
    Copy(AFileName, Length(OwnFolder) + 1, MaxInt) else ExtractFileName(AFileName);
  Result := IncludeTrailingPathDelimiter(AFolder) + Relative;
end;

procedure EmptyFolder(const AFolder: string);
begin
  for var FileName in FilesUnder(AFolder) do
    DeleteFile(FileName);
end;

function DeployFiles(const AProgram: string; const AFiles: TArray<string>; const AFolder: string;
  AClean: Boolean): TArray<string>;
begin
  Result := nil;
  if AClean then
    EmptyFolder(AFolder);
  for var FileName in AFiles do
  begin
    var Target := DeploymentTarget(AProgram, FileName, AFolder);
    ForceDirectories(ExtractFilePath(Target));
    var Source := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      var Written := TFileStream.Create(Target, fmCreate);
      try
        Written.CopyFrom(Source, 0);
      finally
        Written.Free;
      end;
    finally
      Source.Free;
    end;
    FileSetDate(Target, FileAge(FileName));
    Result := Result + [Target];
  end;
end;

end.
