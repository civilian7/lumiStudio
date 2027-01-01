unit LumiSourceFiles;

{ The files a source takes in beside the units it uses - includes ($I), embeds ($embedstr), links ($R, $L) - which the
  compiler does not name. lumi build asks: one of them changed is a reason to build. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Generics.Collections;
{$ENDREGION}

type
  { Reads each source once: what it names is kept in a file with the source's size and time, and read again only when
    those change.
      var Sources := autofree TSourceFiles.Create('out\dcu\sources.txt');
      for var Taken in Sources.FilesOf(UnitFile, UnitFolders) do ...
      Sources.Save; }
  TSourceFiles = class
  private type
    TSource = record
      Stamp: string;
      { the directive's letter (I, E, R, L), then the name as it is written }
      Named: TArray<string>;
    end;
  private
    FCacheFile: string;
    FSources: TDictionary<string, TSource>;
    FChanged: Boolean;
    procedure Load;
    function NamedIn(const AFile: string): TArray<string>;
  public
    { ACacheFile need not be there }
    constructor Create(const ACacheFile: string);
    destructor Destroy; override;
    { The full paths of the files AFile names, those its include files name among them, each once. An include file is
      looked for in the folder of the file that names it, in AFile's and in AFolders, the others in the first two. One
      that is nowhere is given where it would be first. Directives the compiler passes over (under a condition, in a
      comment) count too }
    function FilesOf(const AFile: string; const AFolders: TArray<string>): TArray<string>;
    { Writes the cache file when it is not there or something was read anew }
    procedure Save;
  end;

{ the size and time of a file behind its name, for telling whether it changed; "name|-" when it is not there }
function FileStamp(const AFile: string): string;
{ whether FilesOf reads this file: a Pascal source or an include file, by its extension }
function IsPascalSource(const AFile: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.StrUtils, Winapi.Windows, LumiUses;
{$ENDREGION}

function FileStamp(const AFile: string): string;
begin
  var Attributes: TWin32FileAttributeData;
  if not GetFileAttributesExW(PWideChar(UnicodeString(AFile)), GetFileExInfoStandard, @Attributes) then
    Exit(AFile + '|-');

  var Size := Int64(Attributes.nFileSizeHigh) shl 32 or Attributes.nFileSizeLow;
  var Written := Int64(Attributes.ftLastWriteTime.dwHighDateTime) shl 32 or Attributes.ftLastWriteTime.dwLowDateTime;
  Result := AFile + '|' + IntToStr(Size) + '|' + IntToStr(Written);
end;

function IsPascalSource(const AFile: string): Boolean;
begin
  Result := MatchText(ExtractFileExt(AFile), ['.pas', '.pp', '.p', '.inc', '.fpr', '.fpk', '.lpr', '.dpr', '.dpk']);
end;

{ the texts between quotes in AText }
function QuotedIn(const AText: string): TArray<string>;
begin
  Result := nil;
  var Parts := AText.Split(['''']);
  for var I := 0 to High(Parts) do
    if Odd(I) and (Trim(Parts[I]) <> '') then
      Result := Result + [Trim(Parts[I])];
end;

{ the files the directives of AText name, as TSource.Named }
function NamedFiles(const AText: string): TArray<string>;
begin
  Result := nil;
  var At := Pos('$', AText);
  while At > 0 do
  begin
    var Closing := '';
    if (At > 1) and (AText[At - 1] = '{') then
      Closing := '}'
    else if (At > 2) and (AText[At - 1] = '*') and (AText[At - 2] = '(') then
      Closing := '*)';
    var Next := At + 1;
    if Closing <> '' then
    begin
      while (Next <= Length(AText)) and CharInSet(AText[Next], ['A'..'Z', 'a'..'z']) do
        Inc(Next);
      var Kind := '';
      match UpperCase(Copy(AText, At + 1, Next - At - 1)) of
        'I', 'INCLUDE': Kind := 'I';
        'EMBEDSTR': Kind := 'E';
        'R', 'RESOURCE': Kind := 'R';
        'L', 'LINK': Kind := 'L';
        _: ;
      end;
      var Stop := if Kind <> '' then Pos(Closing, AText, Next) else 0;
      if Stop > 0 then
      begin
        var Rest := Trim(Copy(AText, Next, Stop - Next));
        var Names := QuotedIn(Rest);
        { the switches $I+ and $R- name none, nor does $I %DATE% }
        if (Names = nil) and (Kind <> 'E') and (Rest <> '') and not CharInSet(Rest[1], ['+', '-', '%']) then
          Names := [Rest];
        for var Name in Names do
          Result := Result + [Kind + Name];
        Next := Stop;
      end;
    end;
    At := Pos('$', AText, Next);
  end;
end;

constructor TSourceFiles.Create(const ACacheFile: string);
begin
  inherited Create;
  FCacheFile := ACacheFile;
  FSources := TDictionary<string, TSource>.Create;
  Load;
end;

destructor TSourceFiles.Destroy;
begin
  FSources.Free;
  inherited Destroy;
end;

{ a line for each source: its path, its stamp and the names, a tab between them }
procedure TSourceFiles.Load;
begin
  if not FileExists(FCacheFile) then
    Exit;
  for var Line in TFile.ReadAllLines(FCacheFile, TEncoding.UTF8) do
  begin
    var Parts := Line.Split([#9]);
    if Length(Parts) < 2 then
      Continue;
    var Source: TSource;
    Source.Stamp := Parts[1];
    Source.Named := Copy(Parts, 2, MaxInt);
    FSources.AddOrSetValue(Parts[0], Source);
  end;
end;

procedure TSourceFiles.Save;
begin
  if not FChanged and FileExists(FCacheFile) then
    Exit;
  var Lines := autofree TStringList.Create;
  for var Source in FSources do
    Lines.Add(string.Join(#9, [Source.Key, Source.Value.Stamp] + Source.Value.Named));
  Lines.WriteBOM := False;
  Lines.SaveToFile(FCacheFile, TEncoding.UTF8);
  FChanged := False;
end;

function TSourceFiles.NamedIn(const AFile: string): TArray<string>;
begin
  var Stamp := FileStamp(AFile);
  Stamp := Copy(Stamp, Length(AFile) + 2, MaxInt);
  if Stamp = '-' then
    Exit(nil);
  var Key := LowerCase(AFile);
  var Source: TSource;
  if FSources.TryGetValue(Key, Source) and (Source.Stamp = Stamp) then
    Exit(Source.Named);

  Source.Stamp := Stamp;
  var Bom: Boolean;
  Source.Named := NamedFiles(ReadSource(AFile, Bom));
  FSources.AddOrSetValue(Key, Source);
  FChanged := True;
  Result := Source.Named;
end;

function TSourceFiles.FilesOf(const AFile: string; const AFolders: TArray<string>): TArray<string>;
begin
  Result := nil;
  var Root := ExpandFileName(AFile);
  var Seen := autofree TDictionary<string, Boolean>.Create;
  var Sources: TArray<string> := [Root];
  Seen.Add(LowerCase(Root), True);
  var Next := 0;
  while Next < Length(Sources) do
  begin
    var Source := Sources[Next];
    Inc(Next);
    for var Named in NamedIn(Source) do
    begin
      var Kind := Named[1];
      var Name := Copy(Named, 2, MaxInt).Replace('/', '\');
      if Name.StartsWith('*.') then
        Name := ChangeFileExt(ExtractFileName(Root), Copy(Name, 2, MaxInt));
      if Name.IndexOfAny(['*', '?', '<', '>', '|', '"', #10, #13]) >= 0 then
        Continue;
      var Names: TArray<string> := [Name];
      if (Kind = 'I') and (ExtractFileExt(Name) = '') then
        Names := Names + [Name + '.inc', Name + '.pp', Name + '.pas'];
      var Folders: TArray<string> := [ExtractFilePath(Source), ExtractFilePath(Root)];
      if Kind = 'I' then
        Folders := Folders + AFolders;
      if (ExtractFileDrive(Name) <> '') or Name.StartsWith('\') then
        Folders := [''];

      var Found := '';
      for var Folder in Folders do
        for var Candidate in Names do
          if Found = '' then
          begin
            var Path := ExpandFileName((if Folder = '' then '' else IncludeTrailingPathDelimiter(Folder)) + Candidate);
            if FileExists(Path) then
              Found := Path;
          end;
      if Found = '' then
        Found := ExpandFileName((if Folders[0] = '' then '' else IncludeTrailingPathDelimiter(Folders[0])) + Name);
      if not Seen.TryAdd(LowerCase(Found), True) then
        Continue;
      Result := Result + [Found];
      if Kind = 'I' then
        Sources := Sources + [Found];
    end;
  end;
end;

end.
