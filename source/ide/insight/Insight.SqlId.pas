unit Insight.SqlId;

{ A SQL statement's id: a comment that names it, /* sql-id: 7w6yg2hj3s8bq */, so that what a server's monitor or log
  shows is found in the source. It goes after the statement's first word: servers and drivers may drop a comment
  before it. What is an optimizer hint stays the first comment. }

interface

{$REGION 'uses'}
uses
  System.RegularExpressions,
  System.SysUtils;
{$ENDREGION}

{ where the SQL at the offset ACaret (1-based) of a Pascal source is: the text of the string literal there, or of one
  that begins on the caret's line; False when none is SQL }
function SqlInPascal(const ASource: string; ACaret: Integer; out AFirst, ALength: Integer): Boolean;

{ where AId goes in the statement at the offset ACaret of ASql: ALength characters at AFirst become AText (0: nothing
  goes). A statement with an id gets the new one in its place. False without a statement }
function SqlIdPlace(const ASql: string; ACaret: Integer; const AId: string; out AFirst, ALength: Integer;
  out AText: string): Boolean;

{ a new id in the form of Oracle's SQL_ID: 64 bits as 13 digits of base 32, without e, i, l and o. It is random, not the
  one Oracle computes from the text }
function NewSqlId: string;

implementation

const
  Mark = 'sql-id:';
  { "Matches" of the SQL in Object Pascal.json: the editor colors by it }
  SqlStart =
    '^(((CREATE|ALTER|DROP)( +(OR REPLACE|UNIQUE|GLOBAL|LOCAL|TEMPORARY|TEMP|UNLOGGED|MATERIALIZED|PUBLIC' +
    '|CLUSTERED|NONCLUSTERED|FULLTEXT|RECURSIVE))* +(TABLE|VIEW|INDEX|SEQUENCE|PROCEDURE|PROC|FUNCTION|TR' +
    'IGGER|USER|ROLE|DATABASE|SCHEMA|PACKAGE|TYPE|SYNONYM|TABLESPACE|EXTENSION|DOMAIN)|MERGE +INTO|REPLAC' +
    'E +INTO|TRUNCATE +TABLE)(\s|$)|((create|alter|drop)( +(or replace|unique|global|local|temporary|temp' +
    '|unlogged|materialized|public|clustered|nonclustered|fulltext|recursive))* +(table|view|index|sequen' +
    'ce|procedure|proc|function|trigger|user|role|database|schema|package|type|synonym|tablespace|extensi' +
    'on|domain)|merge +into|replace +into|truncate +table)(\s|$))';
  Digits = '0123456789abcdfghjkmnpqrstuvwxyz';

function NewSqlId: string;
begin
  { of a GUID's 122 random bits: its fixed ones are left out }
  var Guid := TGUID.NewGuid;
  var Value: UInt64 := (UInt64(Guid.D1) shl 32) or (UInt64(Guid.D4[2]) shl 24) or (UInt64(Guid.D4[3]) shl 16) or
    (UInt64(Guid.D4[4]) shl 8) or Guid.D4[5];

  Result := '';
  for var I := 1 to 13 do
  begin
    Result := Digits[Integer(Value and 31) + 1] + Result;
    Value := Value shr 5;
  end;
end;

{ SQL by its first words, as the editor colors it: all in capitals or all in small letters, and more after them }
function StartsAsSql(const AText: string): Boolean;
begin
  var Text := TrimLeft(AText);

  { the comments before the statement }
  while Text.StartsWith('/*') or Text.StartsWith('--') do
  begin
    var Close: string := if Text.StartsWith('--') then #10 else '*/';
    var Last := Pos(Close, Text, 3);
    if Last = 0 then
      Exit(False);
    Text := TrimLeft(Copy(Text, Last + Length(Close), MaxInt));
  end;

  for var Words in ['SELECT', 'INSERT INTO', 'UPDATE', 'DELETE FROM', 'WITH'] do
  begin
    var Start := Copy(Text, 1, Length(Words));
    if ((Start = Words) or (Start = LowerCase(Words))) and (Length(Text) > Length(Words)) and
      (Text[Length(Words) + 1] <= ' ') and (Trim(Copy(Text, Length(Words) + 1, MaxInt)) <> '') then
      Exit(True);
  end;

  Result := TRegEx.IsMatch(Copy(Text, 1, 400), SqlStart, []);
end;

function SqlInPascal(const ASource: string; ACaret: Integer; out AFirst, ALength: Integer): Boolean;
begin
  AFirst := 0;
  ALength := 0;

  var Count := Length(ASource);
  var LineFirst := ACaret;
  while (LineFirst > 1) and not CharInSet(ASource[LineFirst - 1], [#10, #13]) do
    Dec(LineFirst);
  var LineLast := ACaret;
  while (LineLast <= Count) and not CharInSet(ASource[LineLast], [#10, #13]) do
    Inc(LineLast);

  var Tag := '';
  var Index := 1;

  while (Index <= Count) and (Index <= LineLast) do
  begin
    var Ch := ASource[Index];

    if Copy(ASource, Index, 2) = '//' then
    begin
      while (Index <= Count) and (ASource[Index] <> #10) do
        Inc(Index);
      Continue;
    end;

    if Ch = '{' then
    begin
      var Close := Pos('}', ASource, Index);
      if Close = 0 then
        Exit(False);
      Tag := Trim(Copy(ASource, Index + 1, Close - Index - 1));
      Index := Close + 1;
      Continue;
    end;

    if Copy(ASource, Index, 2) = '(*' then
    begin
      var Close := Pos('*)', ASource, Index + 2);
      if Close = 0 then
        Exit(False);
      Index := Close + 2;
      Continue;
    end;

    if Ch <> '''' then
    begin
      if Ch > ' ' then
        Tag := '';
      Inc(Index);
      Continue;
    end;

    { a literal: from Start to before Index, its text TextFirst..TextLast }
    var Start := Index;
    var Quotes := 0;
    while (Index + Quotes <= Count) and (ASource[Index + Quotes] = '''') do
      Inc(Quotes);
    var TextFirst, TextLast: Integer;

    if (Quotes >= 3) and Odd(Quotes) and
      ((Index + Quotes > Count) or CharInSet(ASource[Index + Quotes], [#10, #13])) then
    begin
      { several lines, to the line that starts with as many quotes }
      var LineStart := Pos(#10, ASource, Index);
      if LineStart = 0 then
        Exit(False);
      TextFirst := LineStart + 1;
      TextLast := Count;
      Index := Count + 1;

      while LineStart > 0 do
      begin
        var At := LineStart + 1;
        while (At <= Count) and CharInSet(ASource[At], [' ', #9]) do
          Inc(At);
        var Closing := 0;
        while (At + Closing <= Count) and (ASource[At + Closing] = '''') do
          Inc(Closing);

        if Closing = Quotes then
        begin
          TextLast := LineStart - 1;
          Index := At + Closing;
          Break;
        end;

        LineStart := Pos(#10, ASource, LineStart + 1);
      end;
    end
    else
    begin
      Inc(Index);
      TextFirst := Index;
      while (Index <= Count) and not CharInSet(ASource[Index], [#10, #13]) do
      begin
        if ASource[Index] = '''' then
        begin
          if (Index < Count) and (ASource[Index + 1] = '''') then
            Inc(Index)
          else
            Break;
        end;
        Inc(Index);
      end;
      TextLast := Index - 1;
      if (Index <= Count) and (ASource[Index] = '''') then
        Inc(Index);
    end;

    var Text := Copy(ASource, TextFirst, TextLast - TextFirst + 1);
    var Inside := (ACaret >= Start) and (ACaret <= Index);

    if (Inside or (Start >= LineFirst) or (Index > LineFirst) and (Index <= LineLast)) and
      (SameText(Tag, 'sql') or not SameText(Tag, 'text') and StartsAsSql(Text)) then
    begin
      AFirst := TextFirst;
      ALength := Length(Text);
      Result := True;
      if Inside then
        Exit;
    end
    else
    if Inside then
      Exit(False);

    Tag := '';
  end;

  Result := ALength > 0;
end;

type
  { what the scan of a statement found, as offsets (0: none) }
  TStatement = record
    WordFirst, WordLast: Integer;
    HintLast: Integer;
    IdFirst, IdLast: Integer;
  end;

function SqlIdPlace(const ASql: string; ACaret: Integer; const AId: string; out AFirst, ALength: Integer;
  out AText: string): Boolean;
begin
  AFirst := 0;
  ALength := 0;
  AText := '';

  var Count := Length(ASql);
  var Found := Default(TStatement);
  var Current := Default(TStatement);
  var Index := 1;

  while Index <= Count do
  begin
    var Ch := ASql[Index];
    var Next := Index + 1;

    if Copy(ASql, Index, 2) = '--' then
    begin
      while (Next <= Count) and not CharInSet(ASql[Next], [#10, #13]) do
        Inc(Next);
    end
    else
    if Copy(ASql, Index, 2) = '/*' then
    begin
      var Close := Pos('*/', ASql, Index + 2);
      Next := if Close > 0 then Close + 2 else Count + 1;
      var Comment := Trim(Copy(ASql, Index + 2, Next - Index - 4));

      if (Current.IdFirst = 0) and Comment.StartsWith(Mark, True) then
      begin
        Current.IdFirst := Index;
        Current.IdLast := Next - 1;
      end
      else
      { a hint is the first thing after the word }
      if (Current.WordLast > 0) and (Current.HintLast = 0) and Comment.StartsWith('+') and
        (Trim(Copy(ASql, Current.WordLast + 1, Index - Current.WordLast - 1)) = '') then
        Current.HintLast := Next - 1;
    end
    else
    if CharInSet(Ch, ['''', '"', '`']) then
    begin
      { a doubled quote is two texts side by side: the same end }
      while (Next <= Count) and (ASql[Next] <> Ch) do
        Inc(Next);
      Inc(Next);
    end
    else
    if Copy(ASql, Index, 2) = '$$' then
    begin
      var Close := Pos('$$', ASql, Index + 2);
      Next := if Close > 0 then Close + 2 else Count + 1;
    end
    else
    if Ch = ';' then
    begin
      if Current.WordFirst > 0 then
        Found := Current;
      Current := Default(TStatement);
      { the caret at the ';' or right after it is in the statement it ends }
      if (ACaret <= Next) and (Found.WordFirst > 0) then
        Break;
    end
    else
    if (Current.WordFirst = 0) and CharInSet(Ch, ['A'..'Z', 'a'..'z']) then
    begin
      while (Next <= Count) and CharInSet(ASql[Next], ['A'..'Z', 'a'..'z', '_']) do
        Inc(Next);
      Current.WordFirst := Index;
      Current.WordLast := Next - 1;
    end;

    Index := Next;
  end;

  { the last one has no ';'; after it only spaces: the one before }
  if Current.WordFirst > 0 then
    Found := Current;
  if Found.WordFirst = 0 then
    Exit(False);

  Result := True;
  AText := '/* ' + Mark + ' ' + AId + ' */';

  if Found.IdFirst > 0 then
  begin
    AFirst := Found.IdFirst;
    ALength := Found.IdLast - Found.IdFirst + 1;
  end
  else
  begin
    AFirst := (if Found.HintLast > 0 then Found.HintLast else Found.WordLast) + 1;
    AText := ' ' + AText;
    { never against what follows }
    if (AFirst <= Count) and (ASql[AFirst] > ' ') and (ASql[AFirst] <> ';') then
      AText := AText + ' ';
  end;
end;

end.
