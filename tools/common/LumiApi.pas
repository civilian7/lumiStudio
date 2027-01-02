unit LumiApi;

{ lumi api: api.lookup without the IDE. The sources are outlined here (Insight.Outline), the platform's units that
  declare a name are read from the library's symbol list (lib\win64\symbols.txt, written by lumi lib). }

interface

{ the answer for AName (TButton, TButton.OnClick, Format) as JSON text; ARoot: the platform's folder; AProject: the
  project's folder ('' none). Raises when there is nothing of the name }
function LookupApi(const ARoot, AProject, AName: string; AExamples: Integer; ABrief: Boolean = False): string;

{ the answer of a search by words (lumi api --search) as JSON text }
function SearchApi(const ARoot, AProject: string; const AWords: TArray<string>): string;

{ what comes from AName, a type or a member of one (lumi hierarchy): a tree to read, or with AAsJson a JSON object. ADepth:
  levels below, 0 as many as have no more than 150 types (with AAsJson all). AHere: the current folder; in the platform's own
  folder its IDE, tools and tests are looked at too }
function HierarchyOf(const ARoot, AProject, AHere, AName: string; ADepth: Integer; AAsJson: Boolean): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, System.IOUtils, System.Generics.Collections, Insight.Outline,
  Insight.Docs, Insight.ApiLookup, Insight.Hierarchy, LumiUses;
{$ENDREGION}

type
  TCliApiLookup = class(THierarchyLookup)
  private
    FIsPlatformWork: Boolean;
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
    function HierarchyFiles: TArray<string>; override;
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

function TCliApiLookup.HierarchyFiles: TArray<string>;
begin
  if not FIsPlatformWork then
    Exit(inherited HierarchyFiles);
  Result := if FProject = '' then nil else SearchFiles('*.pas;*.fpr', FProject);
  for var Folder in ['source', 'tools', 'tests'] do
    if DirectoryExists(FRoot + Folder) then
      Result := Result + SearchFiles('*.pas;*.fpr', FRoot + Folder);
end;

function HierarchyOf(const ARoot, AProject, AHere, AName: string; ADepth: Integer; AAsJson: Boolean): string;
const
  Most = 150;
var
  Text: TStringBuilder;

  function Place(AItem: TJsonObject): string;
  begin
    Result := AItem.S['file'];
    for var Folder in [AProject, ARoot] do
      if (Folder <> '') and Result.StartsWith(IncludeTrailingPathDelimiter(Folder), True) then
      begin
        Delete(Result, 1, Length(IncludeTrailingPathDelimiter(Folder)));
        Break;
      end;
    Result := '  ' + Result + ':' + IntToStr(AItem.I['line']);
  end;

  function Joined(AList: TJsonArray; const AField: string): string;
  begin
    Result := '';
    for var I := 0 to AList.Count - 1 do
      Result := Result + (if I = 0 then '' else ', ') + (if AField = '' then AList.S[I] else AList.O[I].S[AField]);
  end;

  procedure Line(AItem: TJsonObject; const AIndent: string);
  begin
    Text.Append(AIndent + AItem.S['name'] + Place(AItem));
    if AItem.Contains('interfaces') then
      Text.Append('  [' + Joined(AItem.A['interfaces'], '') + ']');
    if AItem.Contains('more') then
      Text.Append('  +' + IntToStr(AItem.I['more']) + ' below');
    Text.Append(sLineBreak);
  end;

  procedure Tree(AItem: TJsonObject; const AIndent: string);
  begin
    if not AItem.Contains('below') then
      Exit;
    for var I := 0 to AItem.A['below'].Count - 1 do
    begin
      Line(AItem.A['below'].O[I], AIndent);
      Tree(AItem.A['below'].O[I], AIndent + '  ');
    end;
  end;

  procedure Members(AList: TJsonArray);
  begin
    for var I := 0 to AList.Count - 1 do
    begin
      var Item := AList.O[I];
      Text.Append('  ' + Item.S['class'] + (if Item.Contains('for') then ' (for ' + Item.S['for'] + ')' else '') + '  ' + Item.S['declaration'] +
        (if Item.S['directives'] = '' then '' else '; ' + Item.S['directives']) +
        (if Item.S['visibility'] = '' then '' else '  ' + Item.S['visibility']) + Place(Item));
      if Item.Contains('callsInherited') then
        Text.Append(if Item.B['callsInherited'] then '  calls inherited' else '  no inherited');
      Text.Append(sLineBreak);
    end;
  end;

begin
  var Lookup := autofree TCliApiLookup.Create(ARoot, AProject);
  Lookup.FIsPlatformWork := IncludeTrailingPathDelimiter(AHere).StartsWith(IncludeTrailingPathDelimiter(ARoot), True);
  var Answer := autofree Lookup.Hierarchy(AName, ADepth, if AAsJson then 0 else Most);
  if AAsJson then
    Exit(Answer.ToJSON(False));
  Text := autofree TStringBuilder.Create;
  Line(Answer, '');
  if Answer.Contains('alsoIn') then
    Text.Append('another of the name: ' + Joined(Answer.A['alsoIn'], '') + sLineBreak);
  if Answer.A['ancestors'].Count > 0 then
    Text.Append('comes from: ' + Joined(Answer.A['ancestors'], 'name') + sLineBreak);
  if Answer.Contains('member') then
  begin
    Text.Append(sLineBreak + Answer.S['member'] + ' here and above:' + sLineBreak);
    Members(Answer.A['above']);
    Text.Append(sLineBreak + Format('%d below, in %d types:', [Answer.A['below'].Count, Answer.I['count']]) + sLineBreak);
    Members(Answer.A['below']);
  end
  else
  begin
    if Answer.Contains('helpers') then
      Text.Append('helpers: ' + Joined(Answer.A['helpers'], 'name') + sLineBreak);
    Text.Append(sLineBreak + Format('%d below', [Answer.I['count']]) + (if Answer.I['shown'] < Answer.I['levels'] then
      Format(', %d of %d levels shown (--depth=n: more)', [Answer.I['shown'], Answer.I['levels']]) else '') + sLineBreak);
    Tree(Answer, '  ');
  end;
  if Answer.Contains('emptyPrivate') and not Answer.Contains('member') then
    Text.Append(Format('not shown: %d without a member, private to a unit', [Answer.I['emptyPrivate']]));
  Result := Text.ToString.TrimRight;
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
