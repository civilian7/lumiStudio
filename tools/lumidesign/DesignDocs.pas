unit DesignDocs;

{ What a class and its published properties are for, in the words of its source: the comment over the property where it
  is declared, else over the same property of the nearest ancestor that has one (a class that only publishes an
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
    { unit file name (lower case) -> its path }
    FFiles: TDictionary<string, string>;
    FSources: TObjectDictionary<string, TSource>;
    { nil: no source of it here }
    function SourceOf(const AUnitName: string): TSource;
    function OwnWords(AClass: TClass; const AProperty: string): string;
  public
    { ASourceDir: the folder with the units, its subfolders too }
    constructor Create(const ASourceDir: string);
    destructor Destroy; override;
    { one line of text, '' when no source says anything }
    function Description(AClass: TClass; const AProperty: string): string;
    { the first paragraph of the class's comment, else of its TCustom one's (TCustomGrid for TGrid, where Delphi's way
      puts it); '' when neither has one }
    function ClassDescription(AClass: TClass): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.RegularExpressions,
  Insight.Docs;
{$ENDREGION}

{ what the property is for, without what is said to those who work on the control: the notes from "Warning:" on, the
  comment's markup, the ruler over a group of properties }
function UserWords(const AComment: string): string;
begin
  Result := AComment;
  if Result.StartsWith('--') or Result.StartsWith('==') then
    Exit('');
  for var Mark in ['Warning:', 'Note:', '주의:'] do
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
  if TDirectory.Exists(ASourceDir) then
    for var FileName in TDirectory.GetFiles(ASourceDir, '*.pas', TSearchOption.soAllDirectories) do
      FFiles.TryAdd(LowerCase(ExtractFileName(FileName)), FileName);
end;

destructor TPropertyDocs.Destroy;
begin
  FSources.Free;
  FFiles.Free;
  inherited;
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
    var Lines := autofree TStringList.Create;
    Lines.LoadFromFile(FileName, TEncoding.UTF8);
    Result.Lines := Lines.ToStringArray;
    Result.Outline := ParseOutline(string.Join(sLineBreak, Result.Lines));
  end
  else
    FSources.Add(FileKey, nil);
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
  if Assigned(Node) then
    Result := UserWords(DeclarationComment(Source.Lines, Node.Line));
end;

function TPropertyDocs.ClassDescription(AClass: TClass): string;
begin
  Result := '';
  var Current := AClass;
  while Assigned(Current) and (Result = '') do
  begin
    var Source := SourceOf(string(Current.UnitName));
    var Declared: TOutlineNode := nil;
    if Source <> nil then
      Declared := Source.Outline.FindType(string(Current.ClassName));
    if Declared <> nil then
    begin
      var Comment := DeclarationComment(Source.Lines, Declared.Line).Replace(#13, '').Trim;
      var Blank := Pos(#10#10, Comment);
      if Blank > 0 then
        Comment := Copy(Comment, 1, Blank - 1);
      Result := UserWords(Comment);
    end;
    { TCustomGrid speaks for TGrid; TCustomControl, say, does not speak for the classes below it }
    var Own := 'TCustom' + Copy(string(AClass.ClassName), 2);
    repeat
      Current := Current.ClassParent;
    until (Current = nil) or SameText(string(Current.ClassName), Own);
  end;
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
