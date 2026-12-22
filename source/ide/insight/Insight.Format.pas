unit Insight.Format;

{ lumiStudio's source formatter (Delphi's Format Source, Ctrl+D), the cautious part of it: rules that only touch
  white space, never what a line means - trailing white space, tabs in the indentation, runs of blank lines, a
  space after a comma and around := (outside strings and comments), one line break at the end. Then the
  statement blocks' indentation (Reindent): a begin, try, case, match, repeat or asm block's body a step (two spaces) in from the
  line that opens it, moved as a whole (what is inside keeps its own shape - continuation lines, comments), its
  end, until, except or finally under that line. Line breaks are left as they are. }

interface

type
  { how it formats (Tools > Options > Formatter): the indentation's step (a tab in it and a block's body), how many
    blank lines may follow one another, a space after a comma and around :=, reserved words' case }
  TKeywordCase = (kcAsIs, kcLower, kcUpper);
  TFormatOptions = record
    IndentSize: Integer;
    MaxBlankLines: Integer;
    SpaceAfterComma, SpaceAroundAssign: Boolean;
    KeywordCase: TKeywordCase;
    class function Default: TFormatOptions; static;
  end;

{ AText formatted (its line breaks as CRLF), with the default options or AOptions }
{ is AWord one of Pascal's reserved words (not a directive) }
function IsReservedWord(const AWord: string): Boolean;

function FormatPascal(const AText: string): string; overload;
function FormatPascal(const AText: string; const AOptions: TFormatOptions): string; overload;

{ do ABefore and AAfter have the same code: their tokens one by one (words in any case - reserved words' case is
  the formatter's to change; comments and spaces not counted) }
function SameTokens(const ABefore, AAfter: string): Boolean;
{ AText formatted (AFormatted), only when the code stays the same (SameTokens): False - the formatter would have
  changed the code, AFormatted is AText }
function FormatPascalChecked(const AText: string; const AOptions: TFormatOptions; out AFormatted: string): Boolean;

implementation

uses
  SysUtils, Math, Insight.Lexer;

class function TFormatOptions.Default: TFormatOptions;
begin
  Result.IndentSize := 2;
  Result.MaxBlankLines := 1;
  Result.SpaceAfterComma := True;
  Result.SpaceAroundAssign := True;
  Result.KeywordCase := kcAsIs;
end;

type
  TCommentState = (csCode, csBrace, csParen, csBacktick, csQuotes);

{ one line's code parts spaced: AState carries a comment, or a string of several lines, across lines (AQuotes: how
  many ' close it) }
function SpaceLine(const ALine: string; var AState: TCommentState; var AQuotes: Integer; const AOptions: TFormatOptions): string;
begin
  Result := '';
  var At := 1;
  if AState = csQuotes then
  begin
    { the closing quotes are first on their line }
    var Lead := Length(ALine) - Length(ALine.TrimLeft([' ', #9]));
    if QuoteRun(ALine, Lead + 1) <> AQuotes then
      Exit(ALine);
    AState := csCode;
    At := Lead + AQuotes + 1;
    Result := Copy(ALine, 1, At - 1);
  end;
  while At <= Length(ALine) do
  begin
    var Ch := ALine[At];
    case AState of
      csBrace:
        begin
          Result := Result + Ch;
          if Ch = '}' then
            AState := csCode;
          Inc(At);
          Continue;
        end;
      csParen:
        begin
          Result := Result + Ch;
          if (Ch = '*') and (At < Length(ALine)) and (ALine[At + 1] = ')') then
          begin
            Result := Result + ')';
            Inc(At);
            AState := csCode;
          end;
          Inc(At);
          Continue;
        end;
      csBacktick:
        begin
          { `` inside it is a ` }
          var Doubled := (Ch = '`') and (At < Length(ALine)) and (ALine[At + 1] = '`');
          Result := Result + (if Doubled then '``' else Ch);
          if (Ch = '`') and not Doubled then
            AState := csCode;
          Inc(At, if Doubled then 2 else 1);
          Continue;
        end;
    end;
    { code }
    if Ch = '`' then
    begin
      AState := csBacktick;
      Result := Result + Ch;
      Inc(At);
      Continue;
    end;
    if (Ch = '''') and (QuoteRun(ALine, At) >= 3) and Odd(QuoteRun(ALine, At)) and (At + QuoteRun(ALine, At) > Length(ALine)) then
    begin
      AQuotes := QuoteRun(ALine, At);
      AState := csQuotes;
      Exit(Result + Copy(ALine, At, MaxInt));
    end;
    if Ch = '''' then
    begin
      { a string to its end ('' inside it is a quote) }
      var Stop := At + 1;
      while Stop <= Length(ALine) do
      begin
        if ALine[Stop] = '''' then
        begin
          if (Stop < Length(ALine)) and (ALine[Stop + 1] = '''') then
          begin
            Inc(Stop, 2);
            Continue;
          end;
          Break;
        end;
        Inc(Stop);
      end;
      Result := Result + Copy(ALine, At, Stop - At + 1);
      At := Stop + 1;
      Continue;
    end;
    if (Ch = '/') and (At < Length(ALine)) and (ALine[At + 1] = '/') then
    begin
      Result := Result + Copy(ALine, At, MaxInt);
      Break;
    end;
    if Ch = '{' then
    begin
      AState := csBrace;
      Result := Result + Ch;
      Inc(At);
      Continue;
    end;
    if (Ch = '(') and (At < Length(ALine)) and (ALine[At + 1] = '*') then
    begin
      AState := csParen;
      Result := Result + '(*';
      Inc(At, 2);
      Continue;
    end;
    if AOptions.SpaceAroundAssign and (Ch = ':') and (At < Length(ALine)) and (ALine[At + 1] = '=') then
    begin
      { one space on each side }
      { at the line's start the indentation stays }
      Result := (if Trim(Result) = '' then Result else Result.TrimRight + ' ') + ':= ';
      Inc(At, 2);
      while (At <= Length(ALine)) and (ALine[At] = ' ') do
        Inc(At);
      Continue;
    end;
    if AOptions.SpaceAfterComma and (Ch = ',') then
    begin
      Result := (if Trim(Result) = '' then Result else Result.TrimRight) + ',';
      Inc(At);
      { a space before what follows on the line }
      if (At <= Length(ALine)) and (ALine[At] <> ' ') then
        Result := Result + ' ';
      Continue;
    end;
    Result := Result + Ch;
    Inc(At);
  end;
end;

type
  TFrameKind = (fkStatement, fkDeclaration);
  { an open block while reindenting }
  TFrame = record
    Kind: TFrameKind;
    { the opening line's indentation, as it is now }
    OpenIndent: Integer;
    { as it was written (a case's labels at its own column are kept so: a style of its own) }
    WrittenIndent: Integer;
    IsCase: Boolean;
    { the shift of the body's lines (known from its first line with code) }
    Shift: Integer;
    ShiftKnown: Boolean;
    IsRecord: Boolean;
  end;

function IndentOf(const ALine: string): Integer;
begin
  Result := 0;
  while (Result < Length(ALine)) and (ALine[Result + 1] = ' ') do
    Inc(Result);
end;

{ the shift for a body line of the innermost block: a statement block's is decided by its first code line,
  a declaration's body (record, class) moves with what holds it }
function BodyShift(var AFrames: TArray<TFrame>; AIndent: Integer; AHasCode: Boolean; AStep: Integer): Integer;
begin
  if Length(AFrames) = 0 then
    Exit(0);
  var Top := High(AFrames);
  var Outer := if Top > 0 then AFrames[Top - 1].Shift else 0;
  if AFrames[Top].Kind = fkDeclaration then
  begin
    AFrames[Top].Shift := Outer;
    AFrames[Top].ShiftKnown := True;
    Exit(Outer);
  end;
  if not AFrames[Top].ShiftKnown then
  begin
    if not AHasCode then
      Exit(Outer);
    var Inset := if AFrames[Top].IsCase and (AIndent = AFrames[Top].WrittenIndent) then 0 else AStep;
    AFrames[Top].Shift := AFrames[Top].OpenIndent + Inset - AIndent;
    AFrames[Top].ShiftKnown := True;
  end;
  Result := AFrames[Top].Shift;
end;

{ a type with a body from the token at AAt (class, object, interface after "=" or "packed"): not "class of",
  not a forward "class;" or "class(TBase);" }
function TypeHasBody(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  var Ahead := AAt + 1;
  if (Ahead <= High(ATokens)) and ATokens[Ahead].IsWord('(') then
  begin
    var Depth := 0;
    while Ahead <= High(ATokens) do
    begin
      if ATokens[Ahead].IsWord('(') then
        Inc(Depth)
      else if ATokens[Ahead].IsWord(')') then
      begin
        Dec(Depth);
        if Depth = 0 then
          Break;
      end;
      Inc(Ahead);
    end;
    Inc(Ahead);
  end;
  Result := (Ahead <= High(ATokens)) and (ATokens[Ahead].Kind <> tkEnd) and not ATokens[Ahead].IsWord(';') and
    not ATokens[Ahead].IsWord('of');
end;

{ the statement blocks' bodies two spaces in from their opening line, their closing words under it }
function Reindent(const ALines: TArray<string>; AStep: Integer): TArray<string>;
begin
  Result := Copy(ALines);
  var Tokens := Tokenize(string.Join(#10, ALines));
  { each line's first token; the lines inside a multi-line string are left alone }
  var FirstToken: TArray<Integer>;
  var Frozen: TArray<Boolean>;
  SetLength(FirstToken, Length(ALines));
  SetLength(Frozen, Length(ALines));
  for var Index := 0 to High(FirstToken) do
    FirstToken[Index] := -1;
  for var Index := 0 to High(Tokens) do
  begin
    var Token := Tokens[Index];
    if Token.Kind = tkEnd then
      Break;
    var LineIndex := Token.Line - 1;
    if (LineIndex < 0) or (LineIndex > High(FirstToken)) then
      Continue;
    if FirstToken[LineIndex] < 0 then
      FirstToken[LineIndex] := Index;
    if Token.Kind = tkString then
    begin
      var Spans := 0;
      for var Ch in Token.Text do
        if Ch = #10 then
          Inc(Spans);
      for var Inner := LineIndex + 1 to Min(LineIndex + Spans, High(Frozen)) do
        Frozen[Inner] := True;
    end;
  end;
  var Frames: TArray<TFrame> := nil;
  var TokenAt := 0;
  for var LineIndex := 0 to High(ALines) do
  begin
    var Line := ALines[LineIndex];
    var HasCode := (FirstToken[LineIndex] >= 0) and not Frozen[LineIndex];
    var NewIndent := IndentOf(Line);
    var WrittenIndent := NewIndent;
    if not Frozen[LineIndex] and (Trim(Line) <> '') then
    begin
      var Indent := NewIndent;
      var First := if HasCode then Tokens[FirstToken[LineIndex]] else Default(TToken);
      if HasCode and (Length(Frames) > 0) and (Frames[High(Frames)].Kind = fkStatement) and
        (First.IsWord('end') or First.IsWord('until') or First.IsWord('except') or First.IsWord('finally')) then
      begin
        { a closing word: under its block's opening line; after except or finally the body is found again }
        NewIndent := Frames[High(Frames)].OpenIndent;
        if First.IsWord('except') or First.IsWord('finally') then
          Frames[High(Frames)].ShiftKnown := False;
      end
      else if HasCode and (First.Kind = tkDirective) then
        { a compiler directive stays where it is }
        NewIndent := Indent
      else
        NewIndent := Max(0, Indent + BodyShift(Frames, Indent, HasCode, AStep));
      Result[LineIndex] := StringOfChar(' ', NewIndent) + TrimLeft(Line);
    end;
    { the line's tokens open and close blocks }
    while (TokenAt <= High(Tokens)) and (Tokens[TokenAt].Kind <> tkEnd) and (Tokens[TokenAt].Line - 1 <= LineIndex) do
    begin
      var Token := Tokens[TokenAt];
      var Before := if TokenAt > 0 then Tokens[TokenAt - 1] else Default(TToken);
      var Opens := False;
      var Frame := Default(TFrame);
      Frame.Kind := fkStatement;
      Frame.OpenIndent := NewIndent;
      Frame.WrittenIndent := WrittenIndent;
      if Token.IsWord('begin') or Token.IsWord('try') or Token.IsWord('repeat') or Token.IsWord('asm') then
        Opens := True
      else if Token.IsWord('case') or Token.IsWord('match') then
        { a record's variant part has no end of its own }
      begin
        { nor a case expression (X := case ... of ... else ...;) }
        Opens := not ((Length(Frames) > 0) and Frames[High(Frames)].IsRecord) and not (Before.IsWord(':=') or
          Before.IsWord('(') or Before.IsWord(',') or Before.IsWord('=') or Before.IsWord('exit'));
        Frame.IsCase := True;
      end
      else if Token.IsWord('record') then
      begin
        Opens := True;
        Frame.Kind := fkDeclaration;
        Frame.IsRecord := True;
      end
      else if (Token.IsWord('class') or Token.IsWord('object') or Token.IsWord('interface') or
        Token.IsWord('dispinterface')) and (Before.IsWord('=') or Before.IsWord('packed')) then
      begin
        Opens := TypeHasBody(Tokens, TokenAt);
        Frame.Kind := fkDeclaration;
      end
      else if (Token.IsWord('end') or Token.IsWord('until')) and (Length(Frames) > 0) then
        SetLength(Frames, Length(Frames) - 1);
      if Opens then
        Frames := Frames + [Frame];
      Inc(TokenAt);
    end;
  end;
end;

{ the reserved words (not the directives, which are names too: a field may be called Index or Name) }
const
  ReservedWords = '|and|array|as|asm|begin|case|class|const|constructor|destructor|dispinterface|div|do|downto|else|end|' +
    'except|exports|file|finalization|finally|for|function|goto|if|implementation|in|inherited|initialization|inline|' +
    'interface|is|label|library|mod|nil|not|object|of|or|packed|procedure|program|property|raise|record|repeat|' +
    'resourcestring|set|shl|shr|string|then|threadvar|to|try|type|unit|until|uses|var|while|with|xor|';

function IsReservedWord(const AWord: string): Boolean;
begin
  Result := ReservedWords.Contains('|' + LowerCase(AWord) + '|');
end;

{ the reserved words in the case asked: the same length, so the tokens' places stay; not after a dot or & (a name) }
function CasedKeywords(const AText: string; ACase: TKeywordCase): string;
begin
  Result := AText;
  if ACase = kcAsIs then
    Exit;
  var Tokens := Tokenize(AText);
  for var Index := 0 to High(Tokens) do
  begin
    var Token := Tokens[Index];
    if Token.Kind = tkEnd then
      Break;
    if (Token.Kind <> tkIdentifier) or not ReservedWords.Contains('|' + Token.Lower + '|') then
      Continue;
    if (Index > 0) and Tokens[Index - 1].IsWord('.') then
      Continue;
    if (Token.Offset > 0) and (AText[Token.Offset] = '&') then
      Continue;
    var Cased := if ACase = kcLower then LowerCase(Token.Text) else UpperCase(Token.Text);
    for var Ch := 1 to Length(Cased) do
      Result[Token.Offset + Ch] := Cased[Ch];
  end;
end;

function FormatPascal(const AText: string): string;
begin
  Result := FormatPascal(AText, TFormatOptions.Default);
end;

function FormatPascal(const AText: string; const AOptions: TFormatOptions): string;
begin
  var Step := EnsureRange(AOptions.IndentSize, 1, 8);
  var Lines := AText.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  var Output: TArray<string> := nil;
  var State := csCode;
  var Quotes := 0;
  var BlankRun := 0;
  for var Line in Lines do
  begin
    { the indentation's tabs: two spaces each }
    var Indent := 0;
    var Text := Line;
    var Lead := 1;
    if State = csCode then
    begin
      while (Lead <= Length(Text)) and CharInSet(Text[Lead], [' ', #9]) do
      begin
        Inc(Indent, if Text[Lead] = #9 then Step else 1);
        Inc(Lead);
      end;
      Text := StringOfChar(' ', Indent) + Copy(Text, Lead, MaxInt);
    end;
    Text := SpaceLine(Text, State, Quotes, AOptions);
    { the line's end is inside a string: its blanks and an empty line are the string's }
    if State in [csBacktick, csQuotes] then
    begin
      BlankRun := 0;
      Output := Output + [Text];
      Continue;
    end;
    Text := Text.TrimRight;
    { so many blank lines at most }
    if Text = '' then
    begin
      Inc(BlankRun);
      if BlankRun > Max(0, AOptions.MaxBlankLines) then
        Continue;
    end
    else
      BlankRun := 0;
    Output := Output + [Text];
  end;
  { no blank lines at the end }
  while (Length(Output) > 0) and (Output[High(Output)] = '') do
    SetLength(Output, Length(Output) - 1);
  Output := Reindent(Output, Step);
  Result := CasedKeywords(string.Join(#13#10, Output) + #13#10, AOptions.KeywordCase);
end;

function SameTokens(const ABefore, AAfter: string): Boolean;
begin
  { a string's own line ends are written as the file's }
  var SameEnds := function(const AText: string): string begin Result := AText.Replace(#13#10, #10); end;
  var Before := Tokenize(ABefore);
  var After := Tokenize(AAfter);
  if Length(Before) <> Length(After) then
    Exit(False);
  for var Index := 0 to High(Before) do
  begin
    if Before[Index].Kind <> After[Index].Kind then
      Exit(False);
    if Before[Index].Kind = tkIdentifier then
    begin
      if Before[Index].Lower <> After[Index].Lower then
        Exit(False);
    end
    else if SameEnds(Before[Index].Text) <> SameEnds(After[Index].Text) then
      Exit(False);
  end;
  Result := True;
end;

function FormatPascalChecked(const AText: string; const AOptions: TFormatOptions; out AFormatted: string): Boolean;
begin
  AFormatted := FormatPascal(AText, AOptions);
  Result := SameTokens(AText, AFormatted);
  if not Result then
    AFormatted := AText;
end;

end.
