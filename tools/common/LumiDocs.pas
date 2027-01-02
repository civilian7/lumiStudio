unit LumiDocs;

{ A project's documents (Markdown): which files they are, and their links that lead nowhere. One place for the IDE's
  project manager (its Documents node) and lumi build (warning LUMI0050), so both see the same set. }

interface

{$REGION 'uses'}
uses
  SysUtils, Classes;
{$ENDREGION}

const
  { the documents when the project names none (.lumiproj "docs"): the Markdown files beside it and docs\ }
  DefaultDocuments: array[0..1] of string = ('*.md', 'docs');

type
  { a link that leads nowhere: the document, its line and column (from 1), the target as written }
  TBrokenLink = record
    FileName: string;
    Line: Integer;
    Column: Integer;
    Target: string;
  end;

{ the project's documents, sorted: ASpecs (.lumiproj "docs"; empty: DefaultDocuments) relative to AFolder - a folder
  (its Markdown files, its subfolders' too), a file, or a pattern (*.md) in a folder. Folders a build or a tool
  makes (out, .git, node_modules) are not looked into. }
function ProjectDocuments(const AFolder: string; const ASpecs: TArray<string>): TArray<string>;

{ the files ASpecs name relative to AFolder, sorted: a file, a folder (its files that match APattern, its subfolders'
  too) or a pattern in a folder; the same folders are not looked into }
function FilesOfSpecs(const AFolder: string; const ASpecs: TArray<string>; const APattern: string): TArray<string>;

{ the file a link in ADocument names ('' a web address, a mail address, a heading of the same document): a relative
  path from the document's folder, '/...' from AFolder (the project's), a wiki link [[Name]] Name.md beside the
  document }
function LinkTarget(const AFolder, ADocument, ATarget: string; AWiki: Boolean): string;

{ ADocument's links and images ([text](target), ![alt](target), [label]: target, [[Name]]) whose file is not there.
  Code (fenced blocks, `spans`) is not read. AMade: files a tool makes beside the documents when it publishes them (the
  manual's pages), by their full names: a link to one of them leads somewhere. }
function BrokenLinks(const AFolder, ADocument: string; const AMade: TArray<string> = nil): TArray<TBrokenLink>;

implementation

const
  SkippedFolders: array[0..5] of string = ('out', '.git', 'node_modules', 'dcu', 'dist', 'installer');

function Skipped(const AName: string): Boolean;
begin
  Result := False;
  for var Name in SkippedFolders do
    if SameText(AName, Name) then
      Exit(True);
end;

function Joined(const AFolder, AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(AFolder) + AName;
end;

{ AFolder's files that match APattern (AFiles) or its folders (not AFiles) }
function Entries(const AFolder, APattern: string; AFiles: Boolean): TArray<string>;
begin
  Result := nil;
  var Found: TSearchRec;
  if FindFirst(Joined(AFolder, APattern), faAnyFile, Found) <> 0 then
    Exit;
  try
    repeat
      if (Found.Name = '.') or (Found.Name = '..') then
        Continue;
      if ((Found.Attr and faDirectory) <> 0) <> AFiles then
        Result := Result + [Joined(AFolder, Found.Name)];
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

{ Pos from AFrom on }
function PosFrom(const ASub, AText: string; AFrom: Integer): Integer;
begin
  Result := Pos(ASub, Copy(AText, AFrom, MaxInt));
  if Result > 0 then
    Result := Result + AFrom - 1;
end;

procedure AddUnder(const AFolder, APattern: string; AList: TStringList);
begin
  if not DirectoryExists(AFolder) then
    Exit;
  for var FileName in Entries(AFolder, APattern, True) do
    AList.Add(ExpandFileName(FileName));
  for var Folder in Entries(AFolder, '*', False) do
    if not Skipped(ExtractFileName(Folder)) then
      AddUnder(Folder, APattern, AList);
end;

function ProjectDocuments(const AFolder: string; const ASpecs: TArray<string>): TArray<string>;
begin
  var Specs := ASpecs;
  if Length(Specs) = 0 then
    for var Default_ in DefaultDocuments do
      Specs := Specs + [Default_];
  Result := FilesOfSpecs(AFolder, Specs, '*.md');
end;

function FilesOfSpecs(const AFolder: string; const ASpecs: TArray<string>; const APattern: string): TArray<string>;
begin
  Result := nil;
  if (AFolder = '') or not DirectoryExists(AFolder) then
    Exit;
  var List := TStringList.Create;
  try
    List.Sorted := True;
    List.Duplicates := dupIgnore;
    List.CaseSensitive := False;
    for var Spec in ASpecs do
    begin
      var Trimmed := Trim(Spec).Replace('/', '\');
      if Trimmed = '' then
        Continue;
      var Path := ExpandFileName(Joined(AFolder, Trimmed));
      if DirectoryExists(Path) then
        AddUnder(Path, APattern, List)
      else if (Pos('*', Trimmed) > 0) or (Pos('?', Trimmed) > 0) then
      begin
        if DirectoryExists(ExtractFileDir(Path)) then
          for var FileName in Entries(ExtractFileDir(Path), ExtractFileName(Path), True) do
            List.Add(ExpandFileName(FileName));
      end
      else if FileExists(Path) then
        List.Add(Path);
    end;
    for var I := 0 to List.Count - 1 do
      Result := Result + [List[I]];
  finally
    List.Free;
  end;
end;

{ %20 and the like as the characters they stand for }
function Unescaped(const AText: string): string;
begin
  Result := AText;
  if Pos('%', Result) = 0 then
    Exit;
  var Bytes: TBytes := nil;
  var Index := 1;
  var Plain := TEncoding.UTF8.GetBytes(Result);
  while Index <= Length(Plain) do
  begin
    if (Plain[Index - 1] = Ord('%')) and (Index + 2 <= Length(Plain)) and
      CharInSet(Char(Plain[Index]), ['0'..'9', 'a'..'f', 'A'..'F']) and CharInSet(Char(Plain[Index + 1]), ['0'..'9', 'a'..'f', 'A'..'F']) then
    begin
      Bytes := Bytes + [Byte(StrToInt('$' + Char(Plain[Index]) + Char(Plain[Index + 1])))];
      Inc(Index, 3);
    end
    else
    begin
      Bytes := Bytes + [Plain[Index - 1]];
      Inc(Index);
    end;
  end;
  Result := TEncoding.UTF8.GetString(Bytes);
end;

function LinkTarget(const AFolder, ADocument, ATarget: string; AWiki: Boolean): string;
begin
  Result := '';
  var Target := Trim(ATarget);
  { [[Name|shown]], [[Name#heading]] }
  if AWiki and (Pos('|', Target) > 0) then
    Target := Copy(Target, 1, Pos('|', Target) - 1);
  { <a target with spaces> }
  if Target.StartsWith('<') and Target.EndsWith('>') then
    Target := Copy(Target, 2, Length(Target) - 2);
  { a title after the target: (file.md "title") }
  if not AWiki and (Pos(' ', Target) > 0) then
    Target := Copy(Target, 1, Pos(' ', Target) - 1);
  if Pos('#', Target) > 0 then
    Target := Copy(Target, 1, Pos('#', Target) - 1);
  if Pos('?', Target) > 0 then
    Target := Copy(Target, 1, Pos('?', Target) - 1);
  Target := Trim(Target);
  if (Target = '') or (Pos('://', Target) > 0) or LowerCase(Target).StartsWith('mailto:') or
    LowerCase(Target).StartsWith('tel:') or LowerCase(Target).StartsWith('data:') then
    Exit;
  Target := Unescaped(Target).Replace('/', '\');
  if AWiki and (ExtractFileExt(Target) = '') then
    Target := Target + '.md';
  if Target.StartsWith('\') then
    Result := ExpandFileName(Joined(AFolder, Copy(Target, 2, MaxInt)))
  else
    Result := ExpandFileName(ExtractFilePath(ADocument) + Target);
end;

function BrokenLinks(const AFolder, ADocument: string; const AMade: TArray<string>): TArray<TBrokenLink>;
begin
  Result := nil;
  if not FileExists(ADocument) then
    Exit;
  var Source := TStringList.Create;
  try
    Source.LoadFromFile(ADocument, TEncoding.UTF8);
  except
    Source.Free;
    Exit;
  end;
  var Lines: TArray<string> := nil;
  for var I := 0 to Source.Count - 1 do
    Lines := Lines + [Source[I]];
  Source.Free;
  var Found: TArray<TBrokenLink> := nil;
  var Fence := '';
  var Report := procedure(ALine, AColumn: Integer; const ATarget: string; AWiki: Boolean)
    begin
      var Target := LinkTarget(AFolder, ADocument, ATarget, AWiki);
      if (Target = '') or FileExists(Target) or DirectoryExists(Target) then
        Exit;
      for var Made in AMade do
        if SameText(Made, Target) then
          Exit;
      var Broken := Default(TBrokenLink);
      Broken.FileName := ADocument;
      Broken.Line := ALine;
      Broken.Column := AColumn;
      Broken.Target := Trim(ATarget);
      Found := Found + [Broken];
    end;
  for var I := 0 to High(Lines) do
  begin
    var Text := Lines[I];
    var Stripped := TrimLeft(Text);
    { a fenced code block: ``` or ~~~ up to the same again }
    if Stripped.StartsWith('```') or Stripped.StartsWith('~~~') then
    begin
      if Fence = '' then
        Fence := Copy(Stripped, 1, 3)
      else if Stripped.StartsWith(Fence) then
        Fence := '';
      Continue;
    end;
    if Fence <> '' then
      Continue;
    { an indented code block }
    if Text.StartsWith('    ') or Text.StartsWith(#9) then
      Continue;
    { a link definition: [label]: target }
    if Stripped.StartsWith('[') and (Pos(']:', Stripped) > 2) and not Stripped.StartsWith('[[') then
    begin
      var Target := Trim(Copy(Stripped, Pos(']:', Stripped) + 2, MaxInt));
      Report(I + 1, Pos(Target, Text), Target, False);
      Continue;
    end;
    var J := 1;
    while J <= Length(Text) do
    begin
      { a code span: up to the same number of backticks }
      if Text[J] = '`' then
      begin
        var Ticks := 0;
        while (J + Ticks <= Length(Text)) and (Text[J + Ticks] = '`') do
          Inc(Ticks);
        var Close := PosFrom(StringOfChar('`', Ticks), Text, J + Ticks);
        if Close = 0 then
          Break;
        J := Close + Ticks;
        Continue;
      end;
      { [[wiki]] }
      if (Text[J] = '[') and (J < Length(Text)) and (Text[J + 1] = '[') then
      begin
        var Close := PosFrom(']]', Text, J + 2);
        if Close = 0 then
          Break;
        Report(I + 1, J + 2, Copy(Text, J + 2, Close - J - 2), True);
        J := Close + 2;
        Continue;
      end;
      { ](target) - the end of [text] or ![alt] }
      if (Text[J] = ']') and (J < Length(Text)) and (Text[J + 1] = '(') then
      begin
        var Depth := 1;
        var K := J + 2;
        while (K <= Length(Text)) and (Depth > 0) do
        begin
          if Text[K] = '(' then
            Inc(Depth)
          else if Text[K] = ')' then
            Dec(Depth);
          if Depth > 0 then
            Inc(K);
        end;
        if Depth > 0 then
          Break;
        Report(I + 1, J + 2, Copy(Text, J + 2, K - J - 2), False);
        J := K + 1;
        Continue;
      end;
      Inc(J);
    end;
  end;
  Result := Found;
end;

end.
