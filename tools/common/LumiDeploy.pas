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
  BuildFolders: array[0..4] of string = ('dcu', 'dcu-debug', 'dist', 'installer', 'installtest');

{ the program's own folder (itself, its forms and data: not BuildFolders, not .dbg) and what it runs on from the platform's
  bin (ABin): the packages and libraries it imports, theirs after them, a native library a module names in its code
  (loaded when needed, libssl-3-x64.dll), and ALoaded's (the modules it loads while it runs, by name) }
function DeploymentFiles(const AProgram, ABin: string; const ALoaded: TArray<string> = nil): TArray<string>;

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
