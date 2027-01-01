unit Insight.Lexer;

{ The code insight's lexer: Pascal source (the platform dialect - Delphi's plus inline var, interpolated
  $'...' strings with expressions in braces, triple-quoted multi-line strings) into tokens with their place (line and column
  from 1, offset from 0). Comments go; compiler directives stay as tokens the parser can skip. It never
  fails: what it does not know is a one-character symbol. }

interface

uses
  SysUtils;

type
  TTokenKind = (tkIdentifier, tkNumber, tkString, tkSymbol, tkDirective, tkEnd);

  TToken = record
    Kind: TTokenKind;
    Text: string;
    Line: Integer;
    Column: Integer;
    Offset: Integer;
    { lower case of an identifier (keywords and directives are compared on it) }
    function Lower: string;
    function IsWord(const AWord: string): Boolean;
    { whether an operand has to follow (+, <>, in, mod, [ ...): a case, match or try after it is an expression, without an end }
    function IsOperator: Boolean;
  end;

{ AText's tokens; the last one is tkEnd at the end of the text }
function Tokenize(const AText: string): TArray<TToken>;
{ how many ' there are from AAt on (1-based) }
function QuoteRun(const AText: string; AAt: Integer): Integer;

implementation

function TToken.Lower: string;
begin
  Result := LowerCase(Text);
end;

{ an identifier or a symbol is AWord (identifiers without regard to case) }
function TToken.IsOperator: Boolean;
begin
  if Kind = tkSymbol then
    Exit((Text <> '') and ('|+|-|*|/|**|=|<|>|<=|>=|<>|:=|+=|-=|*=|/=|[|').Contains('|' + Text + '|'));
  Result := (Kind = tkIdentifier) and ('|and|or|xor|not|in|div|mod|shl|shr|').Contains('|' + LowerCase(Text) + '|');
end;

function TToken.IsWord(const AWord: string): Boolean;
begin
  Result := ((Kind = tkIdentifier) and SameText(Text, AWord)) or ((Kind = tkSymbol) and (Text = AWord));
end;

function QuoteRun(const AText: string; AAt: Integer): Integer;
begin
  Result := 0;
  while (AAt + Result <= Length(AText)) and (AText[AAt + Result] = '''') do
    Inc(Result);
end;

function Tokenize(const AText: string): TArray<TToken>;
var
  Tokens: TArray<TToken>;
  Count: Integer;
  Position: Integer;   { 1-based index into AText }
  Line, LineStart: Integer;

  procedure Add(AKind: TTokenKind; AStart, AStop: Integer; ALine, AColumn: Integer);
  begin
    if Count = Length(Tokens) then
      SetLength(Tokens, Count * 2 + 64);
    Tokens[Count].Kind := AKind;
    Tokens[Count].Text := Copy(AText, AStart, AStop - AStart);
    Tokens[Count].Line := ALine;
    Tokens[Count].Column := AColumn;
    Tokens[Count].Offset := AStart - 1;
    Inc(Count);
  end;

  function Current: Char;
  begin
    Result := if Position <= Length(AText) then AText[Position] else #0;
  end;

  function Next(AAhead: Integer = 1): Char;
  begin
    Result := if Position + AAhead <= Length(AText) then AText[Position + AAhead] else #0;
  end;

  { one character on, counting lines (CR LF, LF, CR) }
  procedure Step;
  begin
    if Current = #10 then
    begin
      Inc(Line);
      LineStart := Position + 1;
    end
    else if (Current = #13) and (Next <> #10) then
    begin
      Inc(Line);
      LineStart := Position + 1;
    end;
    Inc(Position);
  end;

  function IsIdentStart(AChar: Char): Boolean;
  begin
    Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '_']) or (Ord(AChar) > 127);
  end;

  function IsIdentPart(AChar: Char): Boolean;
  begin
    Result := IsIdentStart(AChar) or CharInSet(AChar, ['0'..'9']);
  end;

  { a quoted string from the quote at Position (doubled quotes inside), and #13 / #$0D codes joined to it }
  procedure QuotedTail;
  begin
    while True do
    begin
      if Current = '''' then
      begin
        Step;
        while (Position <= Length(AText)) and not CharInSet(Current, [#10, #13]) do
        begin
          if Current = '''' then
          begin
            if Next = '''' then
            begin
              Step;
              Step;
              Continue;
            end;
            Break;
          end;
          Step;
        end;
        if Current = '''' then
          Step;
      end
      else if Current = '#' then
      begin
        Step;
        if Current = '$' then
          Step;
        while CharInSet(Current, ['0'..'9', 'A'..'F', 'a'..'f']) do
          Step;
      end
      else
        Break;
    end;
  end;

begin
  Tokens := nil;
  Count := 0;
  Position := 1;
  Line := 1;
  LineStart := 1;
  while Position <= Length(AText) do
  begin
    var Ch := Current;
    var Start := Position;
    var StartLine := Line;
    var StartColumn := Position - LineStart + 1;
    { white space }
    if CharInSet(Ch, [' ', #9, #10, #13, #12]) or (Ch = #$FEFF) then
    begin
      Step;
      Continue;
    end;
    { // comment }
    if (Ch = '/') and (Next = '/') then
    begin
      while (Position <= Length(AText)) and not CharInSet(Current, [#10, #13]) do
        Step;
      Continue;
    end;
    // a brace comment, or a directive in braces
    if Ch = '{' then
    begin
      var IsDirective := Next = '$';
      while (Position <= Length(AText)) and (Current <> '}') do
        Step;
      Step;
      if IsDirective then
        Add(tkDirective, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { (* comment *) or (*$directive*) }
    if (Ch = '(') and (Next = '*') then
    begin
      var IsDirective := Next(2) = '$';
      Step;
      Step;
      while (Position <= Length(AText)) and not ((Current = '*') and (Next = ')')) do
        Step;
      Step;
      Step;
      if IsDirective then
        Add(tkDirective, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { ''' multi-line string ''' (the closing quotes first on their line; ''''' and so on: as many close it) }
    var Quotes := QuoteRun(AText, Position);
    if (Quotes >= 3) and Odd(Quotes) and CharInSet(Next(Quotes), [#10, #13]) then
    begin
      for var Quote := 1 to Quotes do
        Step;
      var LineBlank := False;
      while Position <= Length(AText) do
      begin
        if LineBlank and (Current = '''') and (QuoteRun(AText, Position) = Quotes) then
        begin
          for var Quote := 1 to Quotes do
            Step;
          Break;
        end;
        LineBlank := CharInSet(Current, [#10, #13]) or LineBlank and CharInSet(Current, [' ', #9]);
        Step;
      end;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { `a string, over lines too` (`` inside it is a `) }
    if Ch = '`' then
    begin
      Step;
      while Position <= Length(AText) do
      begin
        if Current = '`' then
        begin
          if Next <> '`' then
            Break;
          Step;
        end;
        Step;
      end;
      Step;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { $'interpolated' - a string; the expressions in it are not looked into }
    if (Ch = '$') and (Next = '''') then
    begin
      Step;
      QuotedTail;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { 'string', #13, #$0D and their joins }
    if (Ch = '''') or ((Ch = '#') and CharInSet(Next, ['0'..'9', '$'])) then
    begin
      QuotedTail;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { &keyword as an identifier }
    if (Ch = '&') and IsIdentStart(Next) then
    begin
      Step;
      while IsIdentPart(Current) do
        Step;
      Add(tkIdentifier, Start + 1, Position, StartLine, StartColumn);
      Continue;
    end;
    if IsIdentStart(Ch) then
    begin
      while IsIdentPart(Current) do
        Step;
      Add(tkIdentifier, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { numbers: 12, 1.5e-3, $FF, %1010, &17, 1_000 }
    if CharInSet(Ch, ['0'..'9']) or ((Ch = '$') and CharInSet(Next, ['0'..'9', 'A'..'F', 'a'..'f'])) or
      ((Ch = '%') and CharInSet(Next, ['0', '1'])) or ((Ch = '&') and CharInSet(Next, ['0'..'7'])) then
    begin
      if CharInSet(Ch, ['$', '%', '&']) then
        Step;
      while CharInSet(Current, ['0'..'9', 'A'..'F', 'a'..'f', '_']) do
        Step;
      { a fraction (not the .. of a range) and an exponent }
      if (Current = '.') and CharInSet(Next, ['0'..'9']) then
      begin
        Step;
        while CharInSet(Current, ['0'..'9', '_']) do
          Step;
      end;
      if CharInSet(Current, ['e', 'E']) and (CharInSet(Next, ['0'..'9']) or (CharInSet(Next, ['+', '-']) and
        CharInSet(Next(2), ['0'..'9']))) then
      begin
        Step;
        if CharInSet(Current, ['+', '-']) then
          Step;
        while CharInSet(Current, ['0'..'9']) do
          Step;
      end;
      Add(tkNumber, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { symbols: the two-character ones first }
    var Pair := Ch + Next;
    if (Pair = ':=') or (Pair = '..') or (Pair = '<=') or (Pair = '>=') or (Pair = '<>') or (Pair = '+=') or
      (Pair = '-=') or (Pair = '*=') or (Pair = '/=') or (Pair = '**') or (Pair = '(.') or (Pair = '.)') then
    begin
      Step;
      Step;
      Add(tkSymbol, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    Step;
    Add(tkSymbol, Start, Position, StartLine, StartColumn);
  end;
  Add(tkEnd, Position, Position, Line, Position - LineStart + 1);
  SetLength(Tokens, Count);
  Result := Tokens;
end;

end.
