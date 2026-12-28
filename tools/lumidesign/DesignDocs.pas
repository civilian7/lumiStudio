unit DesignDocs;

{ What a class's published properties are for, in the words of its source: the comment over the property where it is
  declared, else over the same property of the nearest ancestor that has one (a class that only publishes an
  inherited property says nothing about it). "lumi form schema TButton" gives it to those who write form files. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Insight.Outline;
{$ENDREGION}

type
  TPropertyDocs = class
  private
    type
      TSource = class
        Lines: TArray<string>;
        Outline: TOutline;
        destructor Destroy; override;
      end;
  private
    { unit or include file name (lower case) -> its path }
    FFiles: TDictionary<string, string>;
    FSources: TObjectDictionary<string, TSource>;
    FLines: TDictionary<string, TArray<string>>;
    function LinesOf(const AFileName: string): TArray<string>;
    { nil: no source of it here }
    function SourceOf(const AUnitName: string): TSource;
    function OwnWords(AClass: TClass; const AProperty: string): string;
    { the class's declaration goes on in an include file (Vcl.VclSurface.inc) }
    function WordsInIncludes(ASource: TSource; ADeclared: TOutlineNode; const AProperty: string): string;
  public
    { ASourceDir: the folder with the units, its subfolders too }
    constructor Create(const ASourceDir: string);
    destructor Destroy; override;
    { one line of text, '' when no source says anything }
    function Description(AClass: TClass; const AProperty: string): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.RegularExpressions,
  Insight.Docs;
{$ENDREGION}

{ what the property is for, without what is said to those who work on the control: the notes from "주의:" on, the
  comment's markup, the ruler over a group of properties }
function UserWords(const AComment: string): string;
begin
  Result := AComment;
  if Result.StartsWith('--') or Result.StartsWith('==') then
    Exit('');
  for var Mark in ['주의:', 'Note:'] do
  begin
    var At := Pos(Mark, Result);
    if At > 0 then
      Result := Copy(Result, 1, At - 1);
  end;
  Result := TRegEx.Replace(Result, '<see cref="([^"]*)"\s*/>', '$1');
  Result := TRegEx.Replace(Result, '</?[a-z]+( [^>]*)?/?>', '');
  Result := string.Join(' ', Result.Split([#13, #10, #9, ' '], TStringSplitOptions.ExcludeEmpty));
end;

destructor TPropertyDocs.TSource.Destroy;
begin
  Outline.Free;
  inherited;
end;

constructor TPropertyDocs.Create(const ASourceDir: string);
begin
  inherited Create;
  FFiles := TDictionary<string, string>.Create;
  FSources := TObjectDictionary<string, TSource>.Create([doOwnsValues]);
  FLines := TDictionary<string, TArray<string>>.Create;
  if TDirectory.Exists(ASourceDir) then
    for var Mask in ['*.pas', '*.inc'] do
      for var FileName in TDirectory.GetFiles(ASourceDir, Mask, TSearchOption.soAllDirectories) do
        FFiles.TryAdd(LowerCase(ExtractFileName(FileName)), FileName);
end;

destructor TPropertyDocs.Destroy;
begin
  FLines.Free;
  FSources.Free;
  FFiles.Free;
  inherited;
end;

function TPropertyDocs.LinesOf(const AFileName: string): TArray<string>;
begin
  if FLines.TryGetValue(AFileName, Result) then
    Exit;
  var Lines := autofree TStringList.Create;
  Lines.LoadFromFile(AFileName, TEncoding.UTF8);
  Result := Lines.ToStringArray;
  FLines.Add(AFileName, Result);
end;

function TPropertyDocs.SourceOf(const AUnitName: string): TSource;
begin
  var FileKey := LowerCase(AUnitName) + '.pas';
  if FSources.TryGetValue(FileKey, Result) then
    Exit;
  Result := nil;
  var FileName: string;
  if FFiles.TryGetValue(FileKey, FileName) then
  begin
    Result := TSource.Create;
    FSources.Add(FileKey, Result);
    Result.Lines := LinesOf(FileName);
    Result.Outline := ParseOutline(string.Join(sLineBreak, Result.Lines));
  end
  else
    FSources.Add(FileKey, nil);
end;

function TPropertyDocs.WordsInIncludes(ASource: TSource; ADeclared: TOutlineNode; const AProperty: string): string;
begin
  Result := '';
  for var I := ADeclared.Line - 1 to ADeclared.EndLine - 1 do
  begin
    if not ASource.Lines[I].TrimLeft.StartsWith('{$I') then
      Continue;
    var Directive := TRegEx.Match(ASource.Lines[I], '^\s*\{\$I(?:NCLUDE)?\s+''?([\w.]+)''?\s*\}', [roIgnoreCase]);
    var FileName: string;
    if not Directive.Success or not FFiles.TryGetValue(LowerCase(Directive.Groups[1].Value), FileName) then
      Continue;
    var Lines := LinesOf(FileName);
    for var J := 0 to High(Lines) do
      if Lines[J].TrimLeft.StartsWith('property ' + AProperty + ':', True) then
        Exit(UserWords(DeclarationComment(Lines, J + 1)));
  end;
end;

function TPropertyDocs.OwnWords(AClass: TClass; const AProperty: string): string;
begin
  Result := '';
  var Source := SourceOf(string(AClass.UnitName));
  if Source = nil then
    Exit;
  var Declared := Source.Outline.FindType(string(AClass.ClassName));
  if Declared = nil then
    Exit;
  var Node := Declared.Find(AProperty, okProperty);
  Result := if Node = nil then WordsInIncludes(Source, Declared, AProperty)
    else UserWords(DeclarationComment(Source.Lines, Node.Line));
end;

function TPropertyDocs.Description(AClass: TClass; const AProperty: string): string;
begin
  Result := '';
  var Current := AClass;
  while Assigned(Current) and (Result = '') do
  begin
    Result := OwnWords(Current, AProperty);
    Current := Current.ClassParent;
  end;
end;

end.
