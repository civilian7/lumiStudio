unit IdeStructSearch;

{ Search > Structural Search and Structural Replace (d7studio's): Pascal code found by its structure - a pattern of
  tokens with placeholders: $X$ an expression, $X:ident$ a name, $X:stmt$ a statement, $X:stmts$ statements (none or
  more) - whatever its spacing, line breaks, comments and case; the same placeholder twice is the same code. A
  replacement names the placeholders the same way ($X$.Free; $X$ := nil; to FreeAndNil($X$);). Nothing here knows
  the screen: the shell lists the matches and previews the replacements as line edits. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Math, System.RegularExpressions, Insight.Lexer, IdeFormSearch;
{$ENDREGION}

type
  EStructPattern = class(Exception);

  TStructKind = (skExpression, skIdent, skStatement, skStatements);

  TStructBinding = record
    Name: string;
    { the source tokens it took (First > Last: none) }
    First, Last: Integer;
  end;

  TStructMatch = record
    { where it is in the text: offsets from 0 (the end not in it), its first line and column from 1 }
    StartOffset, EndOffset: Integer;
    Line, Column: Integer;
    Bindings: TArray<TStructBinding>;
  end;

  TStructPattern = class
  private type
    TItem = record
      IsPlaceholder: Boolean;
      Token: TToken;
      Name: string;
      Kind: TStructKind;
    end;
  private
    FItems: TArray<TItem>;
    FText: string;
    FTokens: TArray<TToken>;
    function SameToken(const A, B: TToken): Boolean;
    function SameSpan(AFirst, ALast, AOtherFirst, AOtherLast: Integer): Boolean;
    function MatchFrom(AItem, AToken: Integer; var ABindings: TArray<TStructBinding>): Integer;
  public
    { APattern's tokens and placeholders; EStructPattern when it has none or a placeholder is malformed }
    constructor Create(const APattern: string);
    { the matches in a source's text, one after another (none overlapping) }
    function Find(const AText: string): TArray<TStructMatch>;
    { a match's code: the text it covers }
    function MatchedText(const AMatch: TStructMatch): string;
    { the replacement for a match: ATemplate with each $X$ the code it bound (of the last Find's text) }
    function Replacement(const AMatch: TStructMatch; const ATemplate: string): string;
  end;

  { a saved pattern: its replacement, and whether it is a code inspection (a warning at each match in the editor, its
    replacement the quick fix) }
  TStructSaved = record
    Pattern, Replacement: string;
    Inspection: Boolean;
  end;

{ the saved patterns as JSON (the options' and a .lumipatterns file's text): an array of objects with "pattern",
  "replacement" and "inspection" }
function StructSavedToJson(const ASaved: TArray<TStructSaved>): string;
{ the patterns of such a text (none when it is not one) }
function StructSavedFromJson(const AText: string): TArray<TStructSaved>;
{ the line and column (from 1) of an offset (from 0) of a text whose lines end with one #10 }
procedure StructPlaceOf(const AText: string; AOffset: Integer; out ALine, AColumn: Integer);

{ the edits of a file's replacements: the lines the matches cover changed in ABuffer }
procedure StructReplaceInFile(ABuffer: TFormEditBuffer; const AFileName: string; APattern: TStructPattern;
  const ATemplate: string);

implementation

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

const
  PlaceholderExpression = '\$([A-Za-z_]\w*)(?::(ident|stmt|stmts|expr))?\$';
  { a statement's or an expression's end at its own level }
  Closers: array[0..5] of string = ('end', 'until', 'except', 'finally', 'else', 'do');
  Openers: array[0..4] of string = ('begin', 'case', 'try', 'asm', 'record');
  { the most tokens a placeholder takes (an expression's, statements') }
  MaxExpression = 400;
  MaxStatements = 4000;

function IsWordIn(const AToken: TToken; const AWords: array of string): Boolean;
begin
  Result := False;
  if AToken.Kind <> tkIdentifier then
    Exit;
  for var Word in AWords do
    if SameText(AToken.Text, Word) then
      Exit(True);
end;

{ the code's tokens: no directives, no end token }
function CodeTokens(const AText: string): TArray<TToken>;
begin
  Result := nil;
  for var Token in Tokenize(AText) do
    if not (Token.Kind in [tkDirective, tkEnd]) then
      Result := Result + [Token];
end;

{ TStructPattern }

constructor TStructPattern.Create(const APattern: string);
begin
  inherited Create;
  { the placeholders as names the lexer takes whole (a $ would be a number's), their names and kinds kept }
  var Names: TArray<string> := nil;
  var Kinds: TArray<TStructKind> := nil;
  var Marked := '';
  var Done := 1;
  for var Found in TRegEx.Matches(APattern, PlaceholderExpression) do
  begin
    var Kind := if Found.Groups.Count > 2 then Found.Groups[2].Value else '';
    Names := Names + [Found.Groups[1].Value];
    Kinds := Kinds + [if Kind = 'ident' then skIdent else if Kind = 'stmt' then skStatement
      else if Kind = 'stmts' then skStatements else skExpression];
    Marked := Marked + Copy(APattern, Done, Found.Index - Done) + ' __struct' + IntToStr(High(Names)) + '__ ';
    Done := Found.Index + Found.Length;
  end;
  Marked := Marked + Copy(APattern, Done, MaxInt);
  { what is left of a placeholder: a $ before a name and a kind, or a name between two }
  if TRegEx.IsMatch(Marked, '\$\w*:|\$[A-Za-z_]\w*\$') then
    raise EStructPattern.Create('malformed placeholder');
  for var Token in CodeTokens(Marked) do
  begin
    var Item := Default(TItem);
    Item.Token := Token;
    if (Token.Kind = tkIdentifier) and Token.Text.StartsWith('__struct') and Token.Text.EndsWith('__') then
    begin
      var Index := StrToIntDef(Copy(Token.Text, 9, Length(Token.Text) - 10), -1);
      if (Index >= 0) and (Index <= High(Names)) then
      begin
        Item.IsPlaceholder := True;
        Item.Name := LowerCase(Names[Index]);
        Item.Kind := Kinds[Index];
      end;
    end;
    FItems := FItems + [Item];
  end;
  if Length(FItems) = 0 then
    raise EStructPattern.Create('empty pattern');
end;

function TStructPattern.SameToken(const A, B: TToken): Boolean;
begin
  if A.Kind = tkString then
    Result := (B.Kind = tkString) and (A.Text = B.Text)
  else
    Result := (A.Kind = B.Kind) and SameText(A.Text, B.Text);
end;

function TStructPattern.SameSpan(AFirst, ALast, AOtherFirst, AOtherLast: Integer): Boolean;
begin
  Result := ALast - AFirst = AOtherLast - AOtherFirst;
  if not Result then
    Exit;
  for var Step := 0 to ALast - AFirst do
    if not SameToken(FTokens[AFirst + Step], FTokens[AOtherFirst + Step]) then
      Exit(False);
end;

function TStructPattern.MatchFrom(AItem, AToken: Integer; var ABindings: TArray<TStructBinding>): Integer;
begin
  if AItem > High(FItems) then
    Exit(AToken);
  Result := -1;
  var Item := FItems[AItem];
  if not Item.IsPlaceholder then
  begin
    if (AToken <= High(FTokens)) and SameToken(Item.Token, FTokens[AToken]) then
      Result := MatchFrom(AItem + 1, AToken + 1, ABindings);
    Exit;
  end;
  { bound before: the same code again }
  for var Bound in ABindings do
    if Bound.Name = Item.Name then
    begin
      var Count := Bound.Last - Bound.First + 1;
      if (AToken + Count - 1 <= High(FTokens)) and ((Count = 0) or SameSpan(Bound.First, Bound.Last, AToken, AToken + Count - 1)) then
        Result := MatchFrom(AItem + 1, AToken + Count, ABindings);
      Exit;
    end;
  var Binding := Default(TStructBinding);
  Binding.Name := Item.Name;
  Binding.First := AToken;
  var Saved := Length(ABindings);
  { the spans the placeholder can take, the shortest first }
  case Item.Kind of
    skIdent:
      begin
        if (AToken > High(FTokens)) or (FTokens[AToken].Kind <> tkIdentifier) or IsWordIn(FTokens[AToken], Closers) or
          IsWordIn(FTokens[AToken], Openers) then
          Exit;
        Binding.Last := AToken;
        ABindings := ABindings + [Binding];
        Result := MatchFrom(AItem + 1, AToken + 1, ABindings);
        if Result < 0 then
          SetLength(ABindings, Saved);
      end;
  else
    begin
      var Depth := 0;
      var Limit := if Item.Kind = skExpression then MaxExpression else MaxStatements;
      { statements may be none }
      if Item.Kind = skStatements then
      begin
        Binding.Last := AToken - 1;
        ABindings := ABindings + [Binding];
        Result := MatchFrom(AItem + 1, AToken, ABindings);
        if Result >= 0 then
          Exit;
        SetLength(ABindings, Saved);
      end;
      var Index := AToken;
      while (Index <= High(FTokens)) and (Index - AToken < Limit) do
      begin
        var Token := FTokens[Index];
        var Text := Token.Text;
        if Token.Kind = tkSymbol then
        begin
          if (Text = '(') or (Text = '[') then
            Inc(Depth)
          else if (Text = ')') or (Text = ']') then
          begin
            if Depth = 0 then
              Exit;
            Dec(Depth);
          end
          else if Depth = 0 then
          begin
            { an expression stops at what follows one; a statement at its semicolon }
            if (Item.Kind = skExpression) and ((Text = ';') or (Text = ',') or (Text = ':=') or (Text = ':')) then
              Exit;
            if (Item.Kind = skStatement) and (Text = ';') then
              Exit;
          end;
        end
        else if IsWordIn(Token, Openers) then
        begin
          if Item.Kind = skExpression then
            Exit;
          Inc(Depth);
        end
        else if SameText(Text, 'end') and (Token.Kind = tkIdentifier) then
        begin
          if Depth = 0 then
            Exit;
          Dec(Depth);
        end
        else if (Depth = 0) and IsWordIn(Token, Closers) then
          Exit
        else if (Depth = 0) and (Item.Kind = skExpression) and IsWordIn(Token, ['then', 'of', 'to', 'downto']) then
          Exit;
        { a span that ends at its own level: the rest tried after it }
        if Depth = 0 then
        begin
          Binding.Last := Index;
          ABindings := ABindings + [Binding];
          Result := MatchFrom(AItem + 1, Index + 1, ABindings);
          if Result >= 0 then
            Exit;
          SetLength(ABindings, Saved);
        end;
        Inc(Index);
      end;
    end;
  end;
end;

function TStructPattern.Find(const AText: string): TArray<TStructMatch>;
begin
  Result := nil;
  FText := AText;
  FTokens := CodeTokens(AText);
  var Start := 0;
  while Start <= High(FTokens) do
  begin
    var Bindings: TArray<TStructBinding> := nil;
    var Stop := MatchFrom(0, Start, Bindings);
    if Stop > Start then
    begin
      var Found := Default(TStructMatch);
      Found.StartOffset := FTokens[Start].Offset;
      Found.EndOffset := FTokens[Stop - 1].Offset + Length(FTokens[Stop - 1].Text);
      Found.Line := FTokens[Start].Line;
      Found.Column := FTokens[Start].Column;
      Found.Bindings := Bindings;
      Result := Result + [Found];
      Start := Stop;
    end
    else
      Inc(Start);
  end;
end;

function TStructPattern.MatchedText(const AMatch: TStructMatch): string;
begin
  Result := Copy(FText, AMatch.StartOffset + 1, AMatch.EndOffset - AMatch.StartOffset);
end;

function TStructPattern.Replacement(const AMatch: TStructMatch; const ATemplate: string): string;
begin
  Result := '';
  var Done := 1;
  for var Placeholder in TRegEx.Matches(ATemplate, PlaceholderExpression) do
  begin
    var Code := Placeholder.Value;
    for var Bound in AMatch.Bindings do
      if Bound.Name = LowerCase(Placeholder.Groups[1].Value) then
      begin
        Code := '';
        if Bound.Last >= Bound.First then
        begin
          var First := FTokens[Bound.First];
          var Last := FTokens[Bound.Last];
          Code := Copy(FText, First.Offset + 1, Last.Offset + Length(Last.Text) - First.Offset);
        end;
        Break;
      end;
    Result := Result + Copy(ATemplate, Done, Placeholder.Index - Done) + Code;
    Done := Placeholder.Index + Placeholder.Length;
  end;
  Result := Result + Copy(ATemplate, Done, MaxInt);
end;

function StructSavedToJson(const ASaved: TArray<TStructSaved>): string;
begin
  var List := TJsonArray.Create;
  try
    for var Saved in ASaved do
      List.Add(JsonObjectOf(['pattern', Saved.Pattern, 'replacement', Saved.Replacement, 'inspection', Saved.Inspection]));
    Result := List.ToJSON(False);
  finally
    List.Free;
  end;
end;

function StructSavedFromJson(const AText: string): TArray<TStructSaved>;
begin
  Result := nil;
  if Trim(AText) = '' then
    Exit;
  var List: TJsonArray := nil;
  try
    List := ParseJsonArray(AText);
  except
    Exit;
  end;
  if List = nil then
    Exit;
  try
    for var Index := 0 to List.Count - 1 do
    begin
      var Item := List.O[Index];
      if (Item = nil) or (Trim(Item.S['pattern']) = '') then
        Continue;
      var Saved := Default(TStructSaved);
      Saved.Pattern := Item.S['pattern'];
      Saved.Replacement := Item.S['replacement'];
      Saved.Inspection := Item.B['inspection'];
      Result := Result + [Saved];
    end;
  finally
    List.Free;
  end;
end;

procedure StructPlaceOf(const AText: string; AOffset: Integer; out ALine, AColumn: Integer);
begin
  ALine := 1;
  var LineStart := 0;
  for var Index := 1 to Min(AOffset, Length(AText)) do
    if AText[Index] = #10 then
    begin
      Inc(ALine);
      LineStart := Index;
    end;
  AColumn := AOffset - LineStart + 1;
end;

procedure StructReplaceInFile(ABuffer: TFormEditBuffer; const AFileName: string; APattern: TStructPattern;
  const ATemplate: string);
begin
  var Lines := ABuffer.Lines(AFileName);
  var Text := string.Join(#10, Lines);
  var Matches := APattern.Find(Text);
  { the line and column of each offset (lines joined by one character) }
  var LineStarts: TArray<Integer> := nil;
  var Offset := 0;
  for var Line in Lines do
  begin
    LineStarts := LineStarts + [Offset];
    Inc(Offset, Length(Line) + 1);
  end;
  var LineOf := function(AOffset: Integer): Integer
    begin
      Result := High(LineStarts);
      while (Result > 0) and (LineStarts[Result] > AOffset) do
        Dec(Result);
    end;
  { the last match first: an earlier one's columns stay where they were }
  for var Index := High(Matches) downto 0 do
  begin
    var Found := Matches[Index];
    var FirstLine := LineOf(Found.StartOffset);
    var LastLine := LineOf(Found.EndOffset - 1);
    var Prefix := Copy(ABuffer.Line(AFileName, FirstLine), 1, Found.StartOffset - LineStarts[FirstLine]);
    var LastText := ABuffer.Line(AFileName, LastLine);
    var Suffix := Copy(LastText, Found.EndOffset - LineStarts[LastLine] + 1, MaxInt);
    var NewText := (Prefix + APattern.Replacement(Found, ATemplate) + Suffix).Replace(#13#10, #10).Replace(#10, sLineBreak);
    for var Covered := FirstLine + 1 to LastLine do
      ABuffer.SetLine(AFileName, Covered, #0);
    ABuffer.SetLine(AFileName, FirstLine, NewText);
  end;
end;

end.
