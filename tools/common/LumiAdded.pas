unit LumiAdded;

(* Packages of another repository in the platform's library (lumi lib add <folder>). The folder says in packages.json
  what it has, in the order it is built:

    { "paths": ["$(LUMI)/tools/common"],
      "packages": [ { "source": "source/server.fpk", "imageBase": "146000000" } ],
      "programs": [ "source/host" ],
      "templates": [ "templates/service" ] }

  A package is built as the platform's own are, against the library alone (and units in paths; $(LUMI) is the
  platform's folder); "targets": ["win64", "linux64"] says for which systems all of it is
  built (without: Windows); a program is a project folder, built after the packages; a template is a folder for the IDE's
  File > New > Project (bin\data\projects). The folders are kept in lib\added.txt, which lumi lib does not empty: it builds
  them again at its end. *)

interface

{$REGION 'uses'}
uses
  LumiTarget;
{$ENDREGION}

type
  TAddedPackage = record
    Name, Source, ImageBase: string;
  end;

  TAddedFolder = record
    Folder: string;
    Packages: TArray<TAddedPackage>;
    Paths, Programs, Templates: TArray<string>;
    { what it is built for ("targets"); Windows when the file does not say }
    Targets: set of TBuildTarget;
  end;

{ raises when packages.json is not there or not as above }
function ReadAddedFolder(const AFolder, APlatformDir: string): TAddedFolder;

{ a list kept in a file, a line an entry: the folders, or the names of the packages }
function KnownLines(const AListFile: string): TArray<string>;
procedure KeepLine(const AListFile, ALine: string);

{ where Windows puts a module when nothing is in the way: AFirst up to, not with, ABehind }
function ImageRange(const AModule: string; out AFirst, ABehind: UInt64): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Json;
{$ENDREGION}

function ReadAddedFolder(const AFolder, APlatformDir: string): TAddedFolder;
begin
  Result := Default(TAddedFolder);
  Result.Folder := IncludeTrailingPathDelimiter(ExpandFileName(AFolder));
  var FileName := Result.Folder + 'packages.json';
  if not FileExists(FileName) then
    raise Exception.Create('there is no ' + FileName);
  var Root := autofree ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
  if Root = nil then
    raise Exception.Create(FileName + ' is not a JSON object');

  Result.Targets := [btWin64];
  if Root.Types['targets'] = jdtArray then
  begin
    Result.Targets := [];
    for var I := 0 to Root.A['targets'].Count - 1 do
    begin
      var Target: TBuildTarget;
      if not TryTarget(Root.A['targets'].S[I], Target) then
        raise Exception.CreateFmt('%s: there is no target "%s"', [FileName, Root.A['targets'].S[I]]);
      Include(Result.Targets, Target);
    end;
  end;

  for var I := 0 to Root.A['packages'].Count - 1 do
  begin
    var Entry := Root.A['packages'].O[I];
    var Package := Default(TAddedPackage);
    Package.Source := ExpandFileName(Result.Folder + Entry.S['source']);
    Package.Name := ChangeFileExt(ExtractFileName(Package.Source), '');
    Package.ImageBase := Entry.S['imageBase'];
    var Base: Int64;
    if not FileExists(Package.Source) or not TryStrToInt64('$' + Package.ImageBase, Base) then
      raise Exception.CreateFmt('%s: package %d has no source that is there, or no hexadecimal imageBase', [FileName, I + 1]);
    Result.Packages := Result.Packages + [Package];
  end;
  for var I := 0 to Root.A['paths'].Count - 1 do
  begin
    var Path := Root.A['paths'].S[I].Replace('$(LUMI)', ExcludeTrailingPathDelimiter(APlatformDir));
    Result.Paths := Result.Paths + [ExpandFileName(if TPath.IsPathRooted(Path) then Path else Result.Folder + Path)];
  end;
  for var I := 0 to Root.A['programs'].Count - 1 do
    Result.Programs := Result.Programs + [ExpandFileName(Result.Folder + Root.A['programs'].S[I])];
  for var I := 0 to Root.A['templates'].Count - 1 do
  begin
    var Template := ExcludeTrailingPathDelimiter(ExpandFileName(Result.Folder + Root.A['templates'].S[I]));
    if not FileExists(TPath.Combine(Template, 'template.json')) then
      raise Exception.CreateFmt('%s: there is no template.json in %s', [FileName, Template]);
    Result.Templates := Result.Templates + [Template];
  end;
end;

function KnownLines(const AListFile: string): TArray<string>;
begin
  Result := nil;
  if not FileExists(AListFile) then
    Exit;
  for var Line in TFile.ReadAllLines(AListFile, TEncoding.UTF8) do
    if Trim(Line) <> '' then
      Result := Result + [Trim(Line)];
end;

procedure KeepLine(const AListFile, ALine: string);
begin
  var Known := KnownLines(AListFile);
  for var Line in Known do
    if SameText(Line, ALine) then
      Exit;
  var Lines := autofree TStringList.Create;
  Lines.AddStrings(Known);
  Lines.Add(ALine);
  Lines.WriteBOM := False;
  Lines.SaveToFile(AListFile, TEncoding.UTF8);
end;

function ImageRange(const AModule: string; out AFirst, ABehind: UInt64): Boolean;
begin
  AFirst := 0;
  ABehind := 0;
  var Stream := autofree TFileStream.Create(AModule, fmOpenRead or fmShareDenyNone);
  var HeaderAt: Cardinal := 0;
  Stream.Position := $3C;
  Stream.ReadBuffer(HeaderAt, SizeOf(HeaderAt));
  { the optional header of a PE32+ file is 24 behind its signature: ImageBase at 24, SizeOfImage at 56 }
  var Magic: Word := 0;
  Stream.Position := HeaderAt + 24;
  Stream.ReadBuffer(Magic, SizeOf(Magic));
  if Magic <> $20B then
    Exit(False);
  Stream.Position := HeaderAt + 24 + 24;
  Stream.ReadBuffer(AFirst, SizeOf(AFirst));
  var Size: Cardinal := 0;
  Stream.Position := HeaderAt + 24 + 56;
  Stream.ReadBuffer(Size, SizeOf(Size));
  ABehind := AFirst + Size;
  Result := True;
end;

end.
