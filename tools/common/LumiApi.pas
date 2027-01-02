unit LumiApi;

{ lumi api: api.lookup without the IDE. The sources are outlined here (Insight.Outline), the platform's units that
  declare a name are read from the library's symbol list (lib\win64\symbols.txt, written by lumi lib). }

interface

{ the answer for AName (TButton, TButton.OnClick, Format) as JSON text; ARoot: the platform's folder; AProject: the
  project's folder ('' none). Raises when there is nothing of the name }
function LookupApi(const ARoot, AProject, AName: string; AExamples: Integer; ABrief: Boolean = False): string;

{ the answer of a search by words (lumi api --search) as JSON text }
function SearchApi(const ARoot, AProject: string; const AWords: TArray<string>): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, System.IOUtils, System.Generics.Collections, Insight.Outline,
  Insight.Docs, Insight.ApiLookup, LumiUses;
{$ENDREGION}

type
  TCliApiLookup = class(TApiLookup)
  private
    FProject: string;
    FOutlines: TOutlineCache;
    FSymbols: TStringList;
    FDeclaring: TDictionary<string, string>;
  protected
    function UnitsDeclaring(const AName: string): TArray<string>; override;
    function FileOutline(const AFileName: string): TOutline; override;
    function CommentAt(const AFileName: string; ALine: Integer): string; override;
    function UnitText(const AFileName: string): string; override;
    function SearchFiles(const AMask, AFolder: string): TArray<string>; override;
    function ProjectFolder: string; override;
  public
    constructor Create(const ARoot, AProject: string);
    destructor Destroy; override;
  end;

constructor TCliApiLookup.Create(const ARoot, AProject: string);
begin
  inherited Create(ARoot);
  FProject := AProject;
  FOutlines := TOutlineCache.Create;
end;

destructor TCliApiLookup.Destroy;
begin
  FOutlines.Free;
  FSymbols.Free;
  FDeclaring.Free;
  inherited;
end;

function TCliApiLookup.UnitsDeclaring(const AName: string): TArray<string>;

  procedure Add(const AUnit: string);
  begin
    for var Known in Result do
      if SameText(Known, AUnit) then
        Exit;
    Result := Result + [AUnit];
  end;

begin
  Result := nil;
  if FProject <> '' then
    for var FileName in SearchFiles('*.pas', FProject) do
    begin
      var Outline := FileOutline(FileName);
      if (Outline = nil) or (Outline.UnitName = '') then
        Continue;
      var Declares := Assigned(Outline.FindDeclared(AName));
      for var I := 0 to Outline.Root.Count - 1 do
        Declares := Declares or (Outline.Root[I].Kind in [okRoutine, okVar, okConst]) and
          not Outline.Root[I].InImplementation and SameText(Outline.Root[I].Name, AName);
      if Declares then
        Add(Outline.UnitName);
    end;
  if FSymbols = nil then
  begin
    var SymbolsFile := FRoot + 'lib\win64\symbols.txt';
    if not FileExists(SymbolsFile) then
      raise Exception.Create('no symbol list (' + SymbolsFile + '): lumi lib writes it');
    FSymbols := TStringList.Create;
    FSymbols.LoadFromFile(SymbolsFile, TEncoding.UTF8);
    FSymbols.Sorted := True;
  end;
  var Key := UpperCase(AName) + #9;
  var At: Integer;
  FSymbols.Find(Key, At);
  var Library_: TArray<string> := nil;
  while (At < FSymbols.Count) and FSymbols[At].StartsWith(Key) do
  begin
    Library_ := Library_ + [Copy(FSymbols[At], Length(Key) + 1, MaxInt)];
    Inc(At);
  end;
  { the one most likely meant first }
  for var Rank := 0 to 3 do
    for var Each in Library_ do
      if UnitRank(Each) = Rank then
        Add(Each);
end;

function TCliApiLookup.FileOutline(const AFileName: string): TOutline;
begin
  try
    var Time := TFile.GetLastWriteTime(AFileName);
    Result := FOutlines.FileOutline(AFileName, Time);
    if Result = nil then
      Result := FOutlines.KeepFile(AFileName, UnitText(AFileName), Time);
  except
    { gone or held by another program: as if it were not there }
    Result := nil;
  end;
end;

function TCliApiLookup.CommentAt(const AFileName: string; ALine: Integer): string;
begin
  Result := DeclarationComment(UnitText(AFileName).Replace(#13#10, #10).Split([#10]), ALine);
end;

function TCliApiLookup.UnitText(const AFileName: string): string;
begin
  try
    Result := TFile.ReadAllText(AFileName, TEncoding.UTF8);
  except
    Result := '';
  end;
end;

function TCliApiLookup.SearchFiles(const AMask, AFolder: string): TArray<string>;
begin
  Result := nil;
  for var Mask in AMask.Split([';']) do
    for var FileName in TDirectory.GetFiles(AFolder, Mask, TSearchOption.soAllDirectories) do
      { the project's own out folder: the build's }
      if not ('\' + ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder), FileName)).ToLower.Contains('\out\') then
        Result := Result + [FileName];
end;

function TCliApiLookup.ProjectFolder: string;
begin
  Result := FProject;
end;

function LookupApi(const ARoot, AProject, AName: string; AExamples: Integer; ABrief: Boolean): string;
begin
  var Lookup := autofree TCliApiLookup.Create(ARoot, AProject);
  var Answer := autofree Lookup.Lookup(AName, '', if ABrief then 0 else AExamples);
  if ABrief then
  begin
    Answer.Remove('inherited');
    Answer.Remove('examples');
  end;
  Result := Answer.ToJSON(False);
end;

function SearchApi(const ARoot, AProject: string; const AWords: TArray<string>): string;
begin
  var Lookup := autofree TCliApiLookup.Create(ARoot, AProject);
  var Answer := autofree Lookup.Search(AWords);
  Result := Answer.ToJSON(False);
end;

end.
