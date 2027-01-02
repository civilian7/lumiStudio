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
  bin (ABin): what RuntimeModules finds, for the program and for the modules beside it }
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
    { loaded when it is used, not as the program starts: named in the code, delay-loaded, in ALoaded, or a package
      only the requires of another names }
    OnDemand: Boolean;
    { names its importers want that this package does not export: built from other sources (0xC0000139 at the start) }
    MissingNames: Integer;
    NeededBy: TArray<string>;
    { those of NeededBy whose import tables name it: Windows does not load them without it }
    ImportedBy: TArray<string>;
  end;

{ the packages and libraries a program runs on, theirs after them, looked for beside the program, in ABin, then in
  Windows - the ones not found too (DeploymentFiles has only files). Windows' own are listed, not followed. A module
  needs what it imports, a native library it names in its code (loaded when needed, libssl-3-x64.dll) and, a package,
  every package it requires, by the stamp in it (LumiAbi): one of which it uses only the initialization is not in its
  imports, and a server that loads the package looks for all it requires. ALoaded: the modules it loads while it
  runs, by name }
function RuntimeModules(const AProgram, ABin: string; const ALoaded: TArray<string> = nil): TArray<TRuntimeModule>;

{ RuntimeModules for the program and the packages and libraries beside it: what goes with it to another computer }
function DeploymentModules(const AProgram, ABin: string; const ALoaded: TArray<string> = nil): TArray<TRuntimeModule>;

{ why a program cannot be given to others with AModule as it is, '' when it can: it is not found, or it was built from
  other sources. A native library that is loaded only when it is used may be the computer's own (a database's client,
  OCI.dll). The Visual C++ runtime is not Windows' own, though a computer that builds programs has it in System32: it
  is not found when it is neither beside the program nor in ABin }
function ModuleProblem(const AModule: TRuntimeModule): string;

{ a library of the Visual C++ Redistributable (vcruntime140.dll, msvcp140.dll ...), which a clean Windows does not have }
function IsVisualCppRuntime(const AName: string): Boolean;

{ why the modules that import AModule, a library of Windows, are not loaded by every Windows a program may run on
  (Windows 10 1809 and Windows Server 2019 on, Server Core too: WindowsLibraries.inc), '' when they are. Declared
  "delayed", or loaded by name, it is asked for only when it is used }
function WindowsProblem(const AModule: TRuntimeModule): string;

{ the programs, packages and libraries in AFolder and its subfolders that a clean Windows does not load, one line for each
  library that is neither beside its importer (or in a folder over it) nor on every Windows: what an installation's folder
  is checked with }
function FolderProblems(const AFolder: string): TArray<string>;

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
  LumiAbi, LumiPe, LumiUpx;

const
{$I WindowsLibraries.inc}

  { the names of the Visual C++ Redistributable's libraries begin so (mfc42.dll and msvcrt.dll are Windows' own) }
  VisualCppRuntime: array[0..13] of string = ('vcruntime', 'msvcp1', 'msvcp7', 'msvcp8', 'msvcp9', 'msvcr1', 'msvcr7',
    'msvcr8', 'msvcr9', 'concrt', 'vccorlib', 'vcomp', 'vcamp', 'mfc1');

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

{ the files of the program's own folder: itself, its forms and data (out\dcu is the compiler's) }
function OwnFiles(const AProgram: string): TArray<string>;
begin
  Result := nil;
  var OwnFolder := ExtractFilePath(ExpandFileName(AProgram));
  for var FileName in FilesUnder(OwnFolder) do
    if not InBuildFolder(Copy(FileName, Length(OwnFolder) + 1, MaxInt)) and
      not SameText(ExtractFileExt(FileName), '.dbg') then
      Result := Result + [FileName];
end;

function DeploymentModules(const AProgram, ABin: string; const ALoaded: TArray<string>): TArray<TRuntimeModule>;
begin
  { a package of its own folder runs on bin's too, whether the program is linked with it or loads it }
  var OwnFolder := ExtractFilePath(ExpandFileName(AProgram));
  var Loaded: TArray<string> := nil;
  for var FileName in FilesIn(OwnFolder, '*.fpl') + FilesIn(OwnFolder, '*.dll') do
    Loaded := Loaded + [ExtractFileName(FileName)];
  Result := RuntimeModules(AProgram, ABin, Loaded + ALoaded);
end;

function IsVisualCppRuntime(const AName: string): Boolean;
begin
  Result := False;
  { msvcp110_win.dll is Windows' }
  if AName.EndsWith('_win.dll', True) then
    Exit;
  for var Prefix in VisualCppRuntime do
    if AName.StartsWith(Prefix, True) then
      Exit(True);
end;

{ whether every Windows has the library, and why not }
function OnEveryWindows(const AName: string; out AReason: string): Boolean;
begin
  AReason := '';
  for var Known in AlwaysThere do
    if (if Known.EndsWith('*') then AName.StartsWith(Copy(Known, 1, Length(Known) - 1), True) else SameText(AName, Known)) then
      Exit(True);
  for var Index := 0 to High(NotAlwaysThere) do
    if SameText(AName, NotAlwaysThere[Index, 0]) then
      AReason := NotAlwaysThere[Index, 1];
  if AReason = '' then
    AReason := 'not known to be on every Windows';
  Result := False;
end;

function WindowsProblem(const AModule: TRuntimeModule): string;
begin
  var Reason: string;
  Result := '';
  if (AModule.Kind = rmWindows) and (Length(AModule.ImportedBy) > 0) and not OnEveryWindows(AModule.Name, Reason) then
    Result := Format('%s: %s. Without it Windows does not load %s', [AModule.Name, Reason, string.Join(', ', AModule.ImportedBy)]);
end;

{ AName beside AFileName, or in a folder over that one, AFolder at the top: a package in a subfolder (a service, a component's
  design package) runs on the modules of the program that loads it }
function IsWithin(const AName, AFileName, AFolder: string): Boolean;
begin
  var Folder := ExtractFilePath(AFileName);
  while Length(Folder) >= Length(AFolder) do
  begin
    if FileExists(Folder + AName) then
      Exit(True);
    Folder := ExtractFilePath(ExcludeTrailingPathDelimiter(Folder));
  end;
  Result := False;
end;

function FolderProblems(const AFolder: string): TArray<string>;
begin
  Result := nil;
  var Folder := IncludeTrailingPathDelimiter(ExpandFileName(AFolder));
  for var FileName in FilesUnder(Folder) do
  begin
    var Extension := LowerCase(ExtractFileExt(FileName));
    var Sizes: TPeSizes;
    if ((Extension <> '.exe') and (Extension <> '.dll') and (Extension <> '.fpl')) or not ReadPeSizes(FileName, Sizes) then
      Continue;
    var Delayed: TStringArray;
    for var Name in ReadImportModules(FileName, Delayed) do
    begin
      var Reason: string;
      if IsWithin(Name, FileName, Folder) or OnEveryWindows(Name, Reason) then
        Continue;
      if IsVisualCppRuntime(Name) then
        Reason := 'of the Visual C++ Redistributable, not of Windows'
      else if SameText(ExtractFileExt(Name), '.fpl') then
        Reason := 'a package that is not there';
      Result := Result + [Format('%s imports %s: %s', [FileName, Name, Reason])];
    end;
  end;
end;

function ModuleProblem(const AModule: TRuntimeModule): string;
begin
  Result := '';
  if not AModule.Found then
  begin
    if IsVisualCppRuntime(AModule.Name) then
      Result := AModule.Name + ' is not beside the program: it is of the Visual C++ Redistributable, not of Windows'
    else if (AModule.Kind <> rmNative) or not AModule.OnDemand then
      Result := AModule.Name + ' is not found';
  end
  else if AModule.MissingNames > 0 then
    Result := AModule.Name + ' was built from other sources';
  if Result <> '' then
    Result := Result + ' (needed by ' + string.Join(', ', AModule.NeededBy) + ')';
end;

function DeploymentFiles(const AProgram, ABin: string; const ALoaded: TArray<string>): TArray<string>;
begin
  if not FileExists(AProgram) then
    Exit(nil);
  Result := OwnFiles(AProgram);
  var OwnFolder := ExtractFilePath(ExpandFileName(AProgram));
  for var Module in DeploymentModules(AProgram, ABin, ALoaded) do
    if Module.Found and (Module.Kind <> rmWindows) and not SameText(ExtractFilePath(Module.FileName), OwnFolder) then
      Result := Result + [Module.FileName];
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
      var Importers: TArray<string> := nil;
      if not AOnDemand then
      begin
        AtStart := AtStart + [LowerCase(ABy + '|' + AName)];
        Importers := [ABy];
      end;
      for var Index := 0 to High(Modules) do
        if SameText(Modules[Index].Name, AName) then
        begin
          Modules[Index].ImportedBy := Modules[Index].ImportedBy + Importers;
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
      Module.ImportedBy := Importers;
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
      else if not IsVisualCppRuntime(AName) and FileExists(Windows + AName) then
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
      { a packed program's imports and names are in its unpacked copy }
      var IsCopy := False;
      var Readable := if SameText(FileName, ExpandFileName(AProgram)) then ReadableProgram(FileName, Bin, IsCopy) else FileName;
      try
        var Delayed: TStringArray;
        for var Name in ReadImportModules(Readable, Delayed) do
          Need(Name, By, False);
        for var Name in Delayed do
          Need(Name, By, True);
        var Abi: TPackageAbi;
        if SameText(ExtractFileExt(FileName), '.fpl') and ReadPackageAbi(FileName, Abi) then
          for var Required in Abi.Names do
            Need(Required + '.fpl', By, True);

        { what it wants of each package, against what the package has }
        for var Import in ReadImports(Readable) do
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
        var Content := FileBytesText(Readable);
        for var Native in Natives do
          if not SameText(ExtractFileName(Native), By) and (Pos(LowerCase(ExtractFileName(Native)), Content) > 0) then
            Need(ExtractFileName(Native), By, True);
      finally
        if IsCopy then
          DeleteFile(Readable);
      end;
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
