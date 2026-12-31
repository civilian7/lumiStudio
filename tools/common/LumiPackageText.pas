unit LumiPackageText;

{ A package's (.fpk) contains and requires sections, read and written as text: the IDE's Package Editor and lumi add. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  PackageContains = 'contains';
  PackageRequires = 'requires';

{ a section's entries as written, comments left out: Unit1, or Unit2 in 'sub\Unit2.pas' }
function PackageEntries(const AText, ASection: string): TArray<string>;
{ an entry's name: its first word }
function PackageEntryName(const AEntry: string): string;
{ the text with the section's entries replaced (no entries: the section taken out; no section yet: put before
  contains for requires, before the final end. for contains) }
function WithPackageEntries(const AText, ASection: string; const AEntries: TArray<string>): string;

{ the text with one entry added at the section's end, or taken out: the rest, comments too, stays as written }
function WithPackageEntry(const AText, ASection, AEntry: string): string;
function WithoutPackageEntry(const AText, ASection, AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{ where a comment or a string starting at AIndex ends (the index of its last character); AIndex - 1 when none
  starts there. Comments: braces, parenthesis-star, double slash }
function SkipCommentOrString(const AText: string; AIndex: Integer): Integer;
begin
  Result := AIndex - 1;
  var Ch := AText[AIndex];
  var Next := if AIndex < Length(AText) then AText[AIndex + 1] else #0;

  var Stop := 0;
  if Ch = '{' then
    Stop := Pos('}', AText, AIndex + 1)
  else if (Ch = '(') and (Next = '*') then
  begin
    Stop := Pos('*)', AText, AIndex + 2);
    if Stop > 0 then
      Inc(Stop);
  end
  else if (Ch = '/') and (Next = '/') then
  begin
    Stop := Pos(#10, AText, AIndex + 2);
    if Stop > 0 then
      Dec(Stop);
  end
  else if Ch = '''' then
    Stop := Pos('''', AText, AIndex + 1)
  else
    Exit;

  Result := if Stop > 0 then Stop else Length(AText);
end;

{ where the section's word is (1-based) and the ';' that ends it (AClose); 0 none }
function FindSection(const AText, ASection: string; out AClose: Integer): Integer;
begin
  Result := 0;
  AClose := 0;
  var Index := 1;
  while Index <= Length(AText) do
  begin
    var Skipped := SkipCommentOrString(AText, Index);
    if Skipped >= Index then
    begin
      Index := Skipped + 1;
      Continue;
    end;

    var Ch := AText[Index];
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '_']) then
    begin
      var Start := Index;
      while (Index <= Length(AText)) and CharInSet(AText[Index], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
        Inc(Index);
      if (Result = 0) and SameText(Copy(AText, Start, Index - Start), ASection) then
        Result := Start;
      Continue;
    end;

    if (Ch = ';') and (Result > 0) then
    begin
      AClose := Index;
      Exit;
    end;
    Inc(Index);
  end;
  Result := 0;
end;

{ the text without its comments (strings kept) }
function WithoutComments(const AText: string): string;
begin
  Result := '';
  var Index := 1;
  while Index <= Length(AText) do
  begin
    var Skipped := SkipCommentOrString(AText, Index);
    if Skipped < Index then
    begin
      Result := Result + AText[Index];
      Inc(Index);
      Continue;
    end;

    if AText[Index] = '''' then
      Result := Result + Copy(AText, Index, Skipped - Index + 1)
    else
      Result := Result + ' ';
    Index := Skipped + 1;
  end;
end;

function PackageEntries(const AText, ASection: string): TArray<string>;
begin
  Result := nil;
  var Close: Integer;
  var At := FindSection(AText, ASection, Close);
  if At = 0 then
    Exit;

  var Body := WithoutComments(Copy(AText, At + Length(ASection), Close - At - Length(ASection)));
  for var Part in Body.Split([',']) do
  begin
    var Entry := Trim(Part.Replace(#13, ' ').Replace(#10, ' ').Replace(#9, ' '));
    if Entry <> '' then
      Result := Result + [Entry];
  end;
end;

function PackageEntryName(const AEntry: string): string;
begin
  Result := Trim(AEntry);
  var Space := Result.IndexOf(' ');
  if Space > 0 then
    Result := Result.Substring(0, Space);
end;

function WithPackageEntries(const AText, ASection: string; const AEntries: TArray<string>): string;
begin
  var Section := '';
  if Length(AEntries) > 0 then
    Section := ASection + sLineBreak + '  ' + string.Join(',' + sLineBreak + '  ', AEntries) + ';';

  Result := AText;
  var Close: Integer;
  var At := FindSection(Result, ASection, Close);
  if At > 0 then
  begin
    { the old section and the line breaks after it }
    var Last := Close;
    while (Last < Length(Result)) and CharInSet(Result[Last + 1], [#13, #10]) do
      Inc(Last);
    Delete(Result, At, Last - At + 1);
    if Section <> '' then
      Insert(Section + sLineBreak + sLineBreak, Result, At);
    Exit;
  end;

  if Section = '' then
    Exit;

  { a new section: requires before contains, contains before the final end. }
  var Before := 0;
  if SameText(ASection, PackageRequires) then
    Before := FindSection(Result, PackageContains, Close);
  if Before = 0 then
    Before := LowerCase(Result).LastIndexOf('end.') + 1;
  if Before > 0 then
    Insert(Section + sLineBreak + sLineBreak, Result, Before);
end;

function WithPackageEntry(const AText, ASection, AEntry: string): string;
begin
  if Length(PackageEntries(AText, ASection)) = 0 then
    Exit(WithPackageEntries(AText, ASection, [AEntry]));
  Result := AText;
  var Close: Integer;
  FindSection(Result, ASection, Close);
  Insert(',' + sLineBreak + '  ' + AEntry, Result, Close);
end;

function WithoutPackageEntry(const AText, ASection, AName: string): string;
begin
  Result := AText;
  var Close: Integer;
  var Index := FindSection(Result, ASection, Close);
  if Index = 0 then
    Exit;
  Index := Index + Length(ASection);

  { the entry's first character, the comma before it and the one after (0: none) }
  var First := 0;
  var CommaBefore := 0;
  var Found := False;
  var CommaAfter := 0;
  while Index <= Close do
  begin
    var Skipped := SkipCommentOrString(Result, Index);
    if (Skipped >= Index) and (Result[Index] <> '''') then
    begin
      Index := Skipped + 1;
      Continue;
    end;
    if CharInSet(Result[Index], [',', ';']) then
    begin
      if (First > 0) and SameText(PackageEntryName(Trim(WithoutComments(Copy(Result, First, Index - First))
        .Replace(#13, ' ').Replace(#10, ' ').Replace(#9, ' '))), AName) then
      begin
        Found := True;
        if Result[Index] = ',' then
          CommaAfter := Index;
        Break;
      end;
      CommaBefore := Index;
      First := 0;
    end
    else if (First = 0) and (Result[Index] > ' ') then
      First := Index;
    Index := Math.Max(Index, Skipped) + 1;
  end;
  if not Found then
    Exit;

  if CommaAfter > 0 then
  begin
    { up to the next entry: what follows on its line, its own comment, goes with it }
    var Last := CommaAfter;
    while (Last < Length(Result)) and CharInSet(Result[Last + 1], [' ', #9]) do
      Inc(Last);
    if Copy(Result, Last + 1, 2) = '//' then
      Last := SkipCommentOrString(Result, Last + 1);
    while (Last < Length(Result)) and CharInSet(Result[Last + 1], [' ', #9, #13, #10]) do
      Inc(Last);
    Delete(Result, First, Last - First + 1);
  end
  else if CommaBefore > 0 then
  begin
    { the last one: the comma before it too }
    Delete(Result, First, Close - First);
    if Trim(Copy(Result, CommaBefore + 1, First - CommaBefore - 1)) = '' then
      Delete(Result, CommaBefore, First - CommaBefore)
    else
      Delete(Result, CommaBefore, 1);
  end
  else
    Result := WithPackageEntries(Result, ASection, nil);
end;

end.
