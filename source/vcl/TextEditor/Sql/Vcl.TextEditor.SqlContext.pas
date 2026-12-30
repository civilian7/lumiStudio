/// <summary>Context judgment for SQL auto completion: splits the one statement where the caret is into words
///   and decides what to offer.</summary>
/// <remarks>
///   A pure function that knows nothing of the editor or schema. Given only the statement section text and the caret
///   position, it returns "table place / column place / after dot / INSERT column list / keyword place" and the
///   tables, aliases and CTEs the statement references.
///   <para>Warning: the old judgment read the whole document before the caret as ASCII only. So a previous
///   statement's <c>FROM</c> made the first word of the next statement a table place, Korean tables had 0 column
///   candidates, and the popup appeared inside strings and comments too. Here strings, comments and quoted
///   identifiers are distinguished, context is cut at <c>;</c>, and Unicode letters are read as
///   identifiers.</para>
/// </remarks>
unit Vcl.TextEditor.SqlContext;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Kind of word.</summary>
  TSQLTokenKind = (
    stkWord,
    stkQuoted,
    stkString,
    stkNumber,
    stkSymbol
  );

  /// <summary>One word. Positions are from 1 relative to the section text, <c>EndPos</c> is the character after the
///   end.</summary>
  TSQLToken = record
    Kind: TSQLTokenKind;
    /// <summary>For identifiers the name with quotes stripped, for symbols the character.</summary>
    Text: string;
    /// <summary>Uppercase of <c>Text</c>: for keyword comparison.</summary>
    Upper: string;
    StartPos: Integer;
    EndPos: Integer;
    /// <summary>Parenthesis depth (an opening parenthesis has the outer depth, a closing one too).</summary>
    Depth: Integer;
  end;

  /// <summary>Kind of candidates to offer at the caret.</summary>
  TSQLCaretPlace = (
    /// <summary>Inside a string or comment, or where an alias is being named: offer nothing.</summary>
    scpNone,
    /// <summary>Start of a statement, after a table, and so on: keywords, functions, snippets.</summary>
    scpKeyword,
    /// <summary>After FROM, JOIN, UPDATE, INTO: tables.</summary>
    scpTable,
    /// <summary>After SELECT, WHERE, ON, SET and so on: columns of the statement tables + functions +
///   keywords.</summary>
    scpColumn,
    /// <summary>After <c>name.</c>: columns of that table (alias, CTE, subquery).</summary>
    scpDot,
    /// <summary>Inside <c>INSERT INTO t (</c>: columns of the target table.</summary>
    scpInsertColumns
  );

  /// <summary>Variety of one table referenced by the statement.</summary>
  TSQLTableRefKind = (
    trkTable,
    trkDerived
  );

  /// <summary>One table (or subquery) referenced by the statement.</summary>
  TSQLTableRef = record
    Kind: TSQLTableRefKind;
    Schema: string;
    Name: string;
    Alias: string;
    /// <summary>Column names the subquery yields. Empty for a table (looked up in the schema).</summary>
    Columns: TArray<string>;
    /// <summary>Target of <c>INSERT INTO</c>: used only for the column list (<c>scpInsertColumns</c>) and is not a
///   source of column candidates.</summary>
    IsInsertTarget: Boolean;
    /// <summary>Position where the reference starts (from 1, relative to the section text): used to tell which JOIN an ON
///   belongs to.</summary>
    Pos: Integer;
    /// <summary>Position and length of the alias word (for rename). 0 if no alias.</summary>
    AliasPos: Integer;
    AliasLen: Integer;
  end;

  /// <summary>One CTE defined by WITH.</summary>
  TSQLCteRef = record
    Name: string;
    Columns: TArray<string>;
    /// <summary>Position and length of the definition name word (for rename).</summary>
    NamePos: Integer;
    NameLen: Integer;
  end;

  /// <summary>How the DB folds unquoted names: used to tell whether names are the same when finding usages.</summary>
  TSQLNameFolding = (
    /// <summary>Case-insensitive (MySQL, SQLite, SQL Server default). Quotes do not matter either.</summary>
    snfIgnoreCase,
    /// <summary>Folds unquoted names to lowercase (PostgreSQL): <c>id</c> equals <c>"id"</c> and differs from
///   <c>"ID"</c>.</summary>
    snfLower,
    /// <summary>Folds unquoted names to uppercase (Oracle): <c>id</c> equals <c>"ID"</c>.</summary>
    snfUpper
  );

  /// <summary>One character span to replace (from 1 relative to the section text).</summary>
  TSQLTextSpan = record
    Start: Integer;
    Length: Integer;
  end;

  /// <summary>One text edit: replaces <c>Length</c> characters from <c>Start</c> with <c>NewText</c> (from 1 relative to
///   the text).</summary>
  TSQLTextEdit = record
    Start: Integer;
    Length: Integer;
    NewText: string;
  end;

  /// <summary>One value group of <c>INSERT … VALUES</c>: used to show which column each value goes into.</summary>
  TSQLInsertTuple = record
    Schema: string;
    Table: string;
    /// <summary>Column list of <c>INSERT INTO t (a, b)</c>. Empty if not written (the schema column order is
///   used).</summary>
    Columns: TArray<string>;
    /// <summary>Start position of each value (from 1 relative to the text).</summary>
    ValueStarts: TArray<Integer>;
    /// <summary>Position of the value group's opening parenthesis and after its closing parenthesis (from 1 relative to
///   the text): the range to mark a problem.</summary>
    OpenPos: Integer;
    CloseEnd: Integer;
  end;

  /// <summary>Judgment result at the caret.</summary>
  TSQLCaretContext = record
    Place: TSQLCaretPlace;
    /// <summary>True if the caret is inside a string or comment (<c>Place = scpNone</c>).</summary>
    InStringOrComment: Boolean;
    /// <summary>The opening character (<c>"</c> <c>`</c> <c>[</c>) if the caret is inside an unclosed quoted identifier,
///   otherwise #0.</summary>
    QuoteOpen: Char;
    /// <summary>The word spanning the caret (characters being typed). For a quoted identifier, quotes stripped.</summary>
    CurrentWord: string;
    /// <summary><c>scpDot</c>: name before the dot, <c>scpInsertColumns</c>: target table name.</summary>
    Qualifier: string;
    /// <summary>For two levels like <c>a.b.</c>, the front piece (schema).</summary>
    QualifierSchema: string;
    Refs: TArray<TSQLTableRef>;
    Ctes: TArray<TSQLCteRef>;
    /// <summary>True if <c>scpTable</c> was set by a JOIN: tables connected to the preceding tables by foreign key are
///   suggested first.</summary>
    AfterJoin: Boolean;
    /// <summary>If <c>ON</c> is right before the caret, its position (from 1), otherwise 0: suggests foreign key join
///   conditions.</summary>
    JoinOnPos: Integer;
    /// <summary>Keyword of the clause holding the caret (uppercase: <c>SELECT</c>, <c>WHERE</c>, <c>ON</c>, <c>ORDER</c>
///   …). Empty string if none.
    ///   What is picked differs per clause even for the same column, so it is used to remember auto completion ranking
    ///   per clause.</summary>
    Clause: string;
  end;

/// <summary>Judges auto completion context from the statement section text and caret position.</summary>
/// <param name="AText">Section text including the statement holding the caret. Other statements around it are cut at
///   <c>;</c>.</param>
/// <param name="ACaret">Caret position: the 1-based position of the character after the caret
///   (<c>Length + 1</c> at the end of the text).</param>
/// <returns>Judgment result. It also holds the table references of the whole statement (including after the
///   caret).</returns>
function SQLAnalyzeCaret(const AText: string; const ACaret: Integer): TSQLCaretContext;

/// <summary>Finds the function call surrounding the caret: for parameter hints.</summary>
/// <param name="AText">Statement section text (same as for <see cref="SQLAnalyzeCaret"/>).</param>
/// <param name="ACaret">Caret position (from 1).</param>
/// <param name="AName">Function name.</param>
/// <param name="AArgIndex">Which argument the caret is in (from 0): the number of commas at the same parenthesis
///   depth.</param>
/// <param name="ACallPos">Position of the opening parenthesis: used to tell whether it is the same call.</param>
/// <returns>True if inside parentheses after a function name. False inside a string or comment, or if what precedes
///   the parenthesis is not a name.</returns>
function SQLCallAtCaret(const AText: string; const ACaret: Integer; out AName: string; out AArgIndex: Integer;
  out ACallPos: Integer): Boolean;

/// <summary>If the caret word is an alias or CTE name, finds every position in the statement that refers to the same
///   thing.</summary>
/// <param name="AText">Statement section text.</param>
/// <param name="ACaret">Caret position (from 1).</param>
/// <param name="AName">The name found (quotes stripped).</param>
/// <param name="ASpans">Positions to replace: the declaration, <c>name.</c> qualifiers, places the CTE is used in
///   FROM. Front to back.</param>
/// <returns>True for an alias or CTE. False for a table or column name (that is a DB object, not replaced
///   here).</returns>
function SQLRenameSpans(const AText: string; const ACaret: Integer; out AName: string;
  out ASpans: TArray<TSQLTextSpan>): Boolean;

/// <summary>Finds every position in the whole text where the same name as the caret word (case ignored) appears:
///   find usages.</summary>
/// <param name="AText">Whole document text (several statements).</param>
/// <param name="ACaret">Caret position (from 1).</param>
/// <param name="AName">Caret word (quotes stripped).</param>
/// <param name="AFolding">Rule for folding unquoted names: whether <c>"ID"</c> equals <c>id</c> differs by
///   dialect.</param>
/// <param name="AQuoted">True if the caret word is a quoted name (cannot be a keyword).</param>
/// <param name="ASpans">Positions of the name words. Inside strings and comments is not counted. Front to
///   back.</param>
/// <returns>True if the caret is on a name word (including right after its end).</returns>
function SQLNameSpans(const AText: string; const ACaret: Integer; const AFolding: TSQLNameFolding; out AName: string;
  out AQuoted: Boolean; out ASpans: TArray<TSQLTextSpan>): Boolean;

/// <summary>Finds every position in the whole text where the given name appears: for finding usages of the same name
///   in another document.</summary>
/// <param name="AText">Text to search.</param>
/// <param name="AName">Name (quotes stripped).</param>
/// <param name="AQuoted">Whether that name is quoted: tells whether it is the same name in dialects with folding
///   rules.</param>
/// <param name="AFolding">Rule for folding unquoted names.</param>
/// <returns>Positions of the name words (excluding strings and comments). Front to back.</returns>
function SQLNameSpansOf(const AText, AName: string; const AQuoted: Boolean;
  const AFolding: TSQLNameFolding): TArray<TSQLTextSpan>;

/// <summary>Pulls the subquery surrounding the caret out into a CTE of the same statement.</summary>
/// <param name="AText">Section text including the statement holding the caret.</param>
/// <param name="ACaret">Caret position (from 1).</param>
/// <param name="AName">New CTE name. If empty, no edits are made and only <paramref name="ADefaultName"/> is
///   reported.</param>
/// <param name="ADefaultName">Suggested name: the derived table alias, or <c>cte1</c> if none.</param>
/// <param name="AEdits">Edits to apply. In back-to-front order, so apply them in sequence as they are.</param>
/// <returns>True if the caret is inside <c>(SELECT …)</c>.</returns>
/// <remarks>
///   A derived table of FROM/JOIN is replaced by the name in place, a subquery in an expression
///   (<c>IN (SELECT …)</c>) by <c>(SELECT * FROM name)</c>. If the statement already starts with WITH, it is appended
///   to the end of the CTE list, and if the subquery to pull out is in some CTE's body, it is put before that CTE (a
///   definition must come before its use).
/// </remarks>
function SQLSubqueryToCte(const AText: string; const ACaret: Integer; const AName: string;
  out ADefaultName: string; out AEdits: TArray<TSQLTextEdit>): Boolean;

/// <summary>Finds every value group of <c>INSERT INTO table [(columns, …)] VALUES (…), (…)</c> in the whole
///   text.</summary>
/// <param name="AText">Whole text (several statements).</param>
/// <returns>One per value group. Inside strings and comments is not looked at.</returns>
function SQLInsertTuples(const AText: string): TArray<TSQLInsertTuple>;

/// <summary>Expands the selection one grammatical step: the smallest among word → qualified name → list item or
///   condition → clause body → clause → inside parentheses
///   → with parentheses → statement → whole text that surrounds the current selection.</summary>
/// <param name="AText">Whole text (several statements).</param>
/// <param name="ASelStart">Start of the current selection (from 1). The caret position if none.</param>
/// <param name="ASelEnd">End of the current selection (from 1, that character not included). If none,
///   <paramref name="ASelStart"/>.</param>
/// <returns>The expanded span. <c>Length = 0</c> if there is nothing more to expand.</returns>
function SQLExpandSelection(const AText: string; const ASelStart, ASelEnd: Integer): TSQLTextSpan;

/// <summary>Extracts the tables and subqueries the statement text references (for judging the "current statement" in
///   hover).</summary>
/// <param name="AText">Text of one statement.</param>
/// <returns>Reference list. CTEs are returned separately in <paramref name="ACtes"/>.</returns>
function SQLExtractTableRefs(const AText: string; out ACtes: TArray<TSQLCteRef>): TArray<TSQLTableRef>;

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.Generics.Defaults;
{$ENDREGION}

const
  // 이 낱말 뒤는 테이블 자리.
  TABLE_KEYWORDS: array[0..5] of string = ('FROM', 'JOIN', 'UPDATE', 'INTO', 'TABLE', 'TRUNCATE');
  // 이 낱말 뒤는 열(식) 자리.
  COLUMN_KEYWORDS: array[0..20] of string = (
    'SELECT', 'WHERE', 'AND', 'OR', 'ON', 'SET', 'BY', 'HAVING', 'WHEN', 'THEN', 'ELSE', 'CASE', 'NOT',
    'DISTINCT', 'BETWEEN', 'LIKE', 'IN', 'IS', 'USING', 'RETURNING', 'OUTPUT'
  );
  // 괄호 앞에 와도 함수 이름이 아닌 낱말.
  PAREN_KEYWORDS: array[0..9] of string = (
    'IN', 'EXISTS', 'ANY', 'ALL', 'SOME', 'AS', 'ON', 'VALUES', 'USING', 'OVER'
  );
  // 절을 여는 낱말 — 캐럿이 어느 절에 있는지 가른다(자동완성 순위의 문맥).
  CLAUSE_KEYWORDS: array[0..14] of string = (
    'SELECT', 'FROM', 'JOIN', 'ON', 'WHERE', 'GROUP', 'HAVING', 'ORDER', 'SET', 'VALUES', 'INTO', 'UPDATE',
    'RETURNING', 'USING', 'PARTITION'
  );
  // 이 낱말 뒤는 값·수 자리 — 열이 아니라 키워드·함수만 낸다.
  EXPRESSION_KEYWORDS: array[0..6] of string = ('VALUES', 'LIMIT', 'OFFSET', 'TOP', 'FETCH', 'RETURN', 'DEFAULT');
  // 테이블 이름 뒤에 와도 별칭이 아닌 낱말.
  ALIAS_STOP: array[0..39] of string = (
    'WHERE', 'JOIN', 'ON', 'LEFT', 'RIGHT', 'INNER', 'OUTER', 'FULL', 'CROSS', 'NATURAL', 'GROUP', 'ORDER',
    'HAVING', 'LIMIT', 'UNION', 'EXCEPT', 'INTERSECT', 'MINUS', 'SET', 'VALUES', 'SELECT', 'USING', 'WINDOW',
    'OFFSET', 'FETCH', 'FOR', 'RETURNING', 'DEFAULT', 'OUTPUT', 'WITH', 'TABLESAMPLE', 'PARTITION',
    'STRAIGHT_JOIN', 'USE', 'IGNORE', 'FORCE', 'APPLY', 'PIVOT', 'UNPIVOT', 'CONNECT'
  );

function InList(const AUpper: string; const AList: array of string): Boolean;
begin
  for var LItem in AList do
  begin
    if LItem = AUpper then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function IsIdentStart(const AChar: Char): Boolean;
begin
  // 주의: 유니코드 글자를 식별자로 읽는다 — ASCII 만 보면 한글 테이블·열이 통째로 빠진다.
  Result := AChar.IsLetter or CharInSet(AChar, ['_', '@', '#']);
end;

function IsIdentPart(const AChar: Char): Boolean;
begin
  Result := AChar.IsLetterOrDigit or CharInSet(AChar, ['_', '$', '#', '@']);
end;

function IsName(const AToken: TSQLToken): Boolean;
begin
  Result := AToken.Kind in [stkWord, stkQuoted];
end;

function IsSymbol(const AToken: TSQLToken; const AChar: Char): Boolean;
begin
  Result := (AToken.Kind = stkSymbol) and (AToken.Text = AChar);
end;

type
  // 낱말 나누기의 결과 — 캐럿 자리의 상태를 함께 담는다.
  TSQLLexResult = record
    Tokens: TList<TSQLToken>;
    InStringOrComment: Boolean;
    QuoteOpen: Char;
  end;

const
  // Lex 의 ACaret 자리에 주면 문장을 가르지 않고 글 전체를 읽는다(';' 도 기호 낱말로 남긴다) — 사용처 찾기용.
  LEX_WHOLE_TEXT = -1;

// AText 를 낱말로 나눈다. ACaret 앞의 ';' 에서는 목록을 비우고(앞 문장을 버린다), 뒤의 ';' 에서 멈춘다.
// ACaret = 0 이면 캐럿 판정 없이 첫 문장만 읽는다.
procedure Lex(const AText: string; const ACaret: Integer; var AResult: TSQLLexResult);

  procedure Add(const AKind: TSQLTokenKind; const AText: string; const AStart, AEnd, ADepth: Integer);
  begin
    var LToken: TSQLToken;
    LToken.Kind := AKind;
    LToken.Text := AText;
    LToken.Upper := '';
    if AKind = stkWord then
    begin
      LToken.Upper := AText.ToUpper;
    end;

    LToken.StartPos := AStart;
    LToken.EndPos := AEnd;
    LToken.Depth := ADepth;
    AResult.Tokens.Add(LToken);
  end;

  // 캐럿이 (AOpen, AClose] 사이 — 여는 글자 뒤부터 닫는 글자 앞까지 — 에 있는가.
  function CaretInside(const AOpen, AClose: Integer): Boolean;
  begin
    Result := (ACaret > AOpen) and (ACaret <= AClose);
  end;

begin
  var LLen := AText.Length;
  var I := 1;
  var LDepth := 0;
  while I <= LLen do
  begin
    var C := AText[I];

    if C.IsWhiteSpace then
    begin
      Inc(I);
      Continue;
    end;

    // -- 줄 주석
    if (C = '-') and (I < LLen) and (AText[I + 1] = '-') then
    begin
      var J := I;
      while (J <= LLen) and (AText[J] <> #10) do
      begin
        Inc(J);
      end;

      if CaretInside(I + 1, J) then
      begin
        AResult.InStringOrComment := True;
      end;

      I := J;
      Continue;
    end;

    // /* 블록 주석 */
    if (C = '/') and (I < LLen) and (AText[I + 1] = '*') then
    begin
      var J := AText.IndexOf('*/', I + 1) + 1;  // 1부터 센 자리, 없으면 0
      if J = 0 then
      begin
        J := LLen + 1;
      end;

      if CaretInside(I + 1, J) then
      begin
        AResult.InStringOrComment := True;
      end;

      I := J + 2;
      Continue;
    end;

    // '문자열' — '' 는 따옴표 하나
    if C = '''' then
    begin
      var J := I + 1;
      while J <= LLen do
      begin
        if AText[J] = '''' then
        begin
          if (J < LLen) and (AText[J + 1] = '''') then
          begin
            Inc(J, 2);
            Continue;
          end;

          Break;
        end;

        Inc(J);
      end;

      if CaretInside(I, J) then
      begin
        AResult.InStringOrComment := True;
      end;

      Add(stkString, Copy(AText, I + 1, J - I - 1), I, J + 1, LDepth);
      I := J + 1;
      Continue;
    end;

    // "식별자" `식별자` [식별자]
    if CharInSet(C, ['"', '`', '[']) then
    begin
      var LClose := C;
      if C = '[' then
      begin
        LClose := ']';
      end;

      var LName := TStringBuilder.Create;
      try
        var J := I + 1;
        var LClosed := False;
        while J <= LLen do
        begin
          if AText[J] = LClose then
          begin
            if (LClose <> ']') and (J < LLen) and (AText[J + 1] = LClose) then
            begin
              LName.Append(LClose);
              Inc(J, 2);
              Continue;
            end;

            LClosed := True;
            Break;
          end;

          LName.Append(AText[J]);
          Inc(J);
        end;

        var LEnd := J + 1;
        if not LClosed then
        begin
          LEnd := LLen + 1;
        end;

        // 닫는 글자 앞까지가 「안」이다 — 닫힌 뒤(J + 1)는 이미 이름을 다 쓴 자리.
        if CaretInside(I, J) then
        begin
          AResult.QuoteOpen := C;
        end;

        Add(stkQuoted, LName.ToString, I, LEnd, LDepth);
        I := LEnd;
      finally
        LName.Free;
      end;

      Continue;
    end;

    // $tag$ 달러 문자열(PostgreSQL)
    if C = '$' then
    begin
      var J := I + 1;
      while (J <= LLen) and (AText[J].IsLetterOrDigit or (AText[J] = '_')) do
      begin
        Inc(J);
      end;

      if (J <= LLen) and (AText[J] = '$') then
      begin
        var LTag := Copy(AText, I, J - I + 1);
        var K := AText.IndexOf(LTag, J) + 1;  // 1부터, 없으면 0
        var LEnd := LLen + 1;
        if K > 0 then
        begin
          LEnd := K + LTag.Length;
        end;

        if CaretInside(J, LEnd - LTag.Length) then
        begin
          AResult.InStringOrComment := True;
        end;

        Add(stkString, '', I, LEnd, LDepth);
        I := LEnd;
        Continue;
      end;
    end;

    if IsIdentStart(C) then
    begin
      var J := I + 1;
      while (J <= LLen) and IsIdentPart(AText[J]) do
      begin
        Inc(J);
      end;

      Add(stkWord, Copy(AText, I, J - I), I, J, LDepth);
      I := J;
      Continue;
    end;

    if C.IsDigit then
    begin
      var J := I + 1;
      while (J <= LLen) and (AText[J].IsLetterOrDigit or (AText[J] = '.')) do
      begin
        Inc(J);
      end;

      Add(stkNumber, Copy(AText, I, J - I), I, J, LDepth);
      I := J;
      Continue;
    end;

    if C = ';' then
    begin
      if (ACaret > 0) and (I >= ACaret) then
      begin
        Break;
      end;

      if ACaret = LEX_WHOLE_TEXT then
      begin
        Add(stkSymbol, C, I, I + 1, 0);
        LDepth := 0;
        Inc(I);
        Continue;
      end;

      // 캐럿 앞 문장 — 그 문장의 낱말은 버린다. 캐럿 판정이 없으면 첫 문장에서 멈춘다.
      if ACaret <= 0 then
      begin
        Break;
      end;

      AResult.Tokens.Clear;
      AResult.InStringOrComment := False;
      AResult.QuoteOpen := #0;
      LDepth := 0;
      Inc(I);
      Continue;
    end;

    if C = '(' then
    begin
      Add(stkSymbol, C, I, I + 1, LDepth);
      Inc(LDepth);
      Inc(I);
      Continue;
    end;

    if C = ')' then
    begin
      if LDepth > 0 then
      begin
        Dec(LDepth);
      end;

      Add(stkSymbol, C, I, I + 1, LDepth);
      Inc(I);
      Continue;
    end;

    Add(stkSymbol, C, I, I + 1, LDepth);
    Inc(I);
  end;
end;

// AOpen 의 '(' 와 짝인 ')' 의 자리. 없으면 마지막 낱말.
function MatchClose(const ATokens: TList<TSQLToken>; const AOpen: Integer): Integer;
begin
  var LDepth := 0;
  for var I := AOpen to ATokens.Count - 1 do
  begin
    if IsSymbol(ATokens[I], '(') then
    begin
      Inc(LDepth);
    end
    else
    if IsSymbol(ATokens[I], ')') then
    begin
      Dec(LDepth);
      if LDepth = 0 then
      begin
        Exit(I);
      end;
    end;
  end;

  Result := ATokens.Count - 1;
end;

// SELECT 목록의 열 이름 — 하위 질의·CTE 가 내는 열. AFrom..ATo 안에서 첫 SELECT 부터 같은 깊이의 FROM 까지.
function SelectListNames(const ATokens: TList<TSQLToken>; const AFrom, ATo: Integer): TArray<string>;
begin
  Result := nil;
  var LSelect := -1;
  for var I := AFrom to ATo do
  begin
    if ATokens[I].Upper = 'SELECT' then
    begin
      LSelect := I;
      Break;
    end;
  end;

  if LSelect < 0 then
  begin
    Exit;
  end;

  var LDepth := ATokens[LSelect].Depth;
  var LItemStart := LSelect + 1;
  var I := LSelect + 1;
  while I <= ATo + 1 do
  begin
    var LEndOfItem := I > ATo;
    if not LEndOfItem then
    begin
      var LToken := ATokens[I];
      LEndOfItem := (LToken.Depth = LDepth) and
        (IsSymbol(LToken, ',') or (LToken.Upper = 'FROM') or IsSymbol(LToken, ')'));
    end;

    if LEndOfItem then
    begin
      // 항목의 마지막 낱말이 이름이면 그것이 열 이름이다 — AS 별칭·암묵 별칭·t.x 의 x 모두.
      var LLast := I - 1;
      if (LLast >= LItemStart) and IsName(ATokens[LLast]) and (ATokens[LLast].Upper <> 'END') and
        (ATokens[LLast].Upper <> 'DISTINCT') and (ATokens[LLast].Upper <> 'ALL') then
      begin
        Result := Result + [ATokens[LLast].Text];
      end;

      if (I > ATo) or not IsSymbol(ATokens[I], ',') then
      begin
        Break;
      end;

      LItemStart := I + 1;
    end;

    Inc(I);
  end;
end;

// '(' 다음 이름 목록 — CTE·하위 질의 별칭 뒤의 (a, b) 열 목록.
function NameList(const ATokens: TList<TSQLToken>; const AOpen, AClose: Integer): TArray<string>;
begin
  Result := nil;
  for var I := AOpen + 1 to AClose - 1 do
  begin
    if IsName(ATokens[I]) then
    begin
      Result := Result + [ATokens[I].Text];
    end;
  end;
end;

// AIndex 에서 테이블 참조 하나를 읽는다. 읽었으면 True 와 다음 자리.
function ParseRef(const ATokens: TList<TSQLToken>; var AIndex: Integer; out ARef: TSQLTableRef): Boolean;
begin
  ARef := Default(TSQLTableRef);
  var LCount := ATokens.Count;

  while (AIndex < LCount) and ((ATokens[AIndex].Upper = 'ONLY') or (ATokens[AIndex].Upper = 'LATERAL')) do
  begin
    Inc(AIndex);
  end;

  if AIndex >= LCount then
  begin
    Exit(False);
  end;

  ARef.Pos := ATokens[AIndex].StartPos;
  if IsSymbol(ATokens[AIndex], '(') then
  begin
    var LClose := MatchClose(ATokens, AIndex);
    if (AIndex + 1 <= LClose) and ((ATokens[AIndex + 1].Upper = 'SELECT') or (ATokens[AIndex + 1].Upper = 'WITH')) then
    begin
      ARef.Kind := trkDerived;
      ARef.Columns := SelectListNames(ATokens, AIndex + 1, LClose - 1);
      AIndex := LClose + 1;
    end
    else
    begin
      // 괄호로 묶은 조인 — 안쪽 참조는 바깥 루프가 다시 만난다.
      Inc(AIndex);
      Exit(False);
    end;
  end
  else
  if IsName(ATokens[AIndex]) and not InList(ATokens[AIndex].Upper, ALIAS_STOP) then
  begin
    ARef.Kind := trkTable;
    ARef.Name := ATokens[AIndex].Text;
    Inc(AIndex);
    while (AIndex + 1 < LCount) and IsSymbol(ATokens[AIndex], '.') and IsName(ATokens[AIndex + 1]) do
    begin
      if ARef.Schema = '' then
      begin
        ARef.Schema := ARef.Name;
      end
      else
      begin
        ARef.Schema := ARef.Schema + '.' + ARef.Name;
      end;

      ARef.Name := ATokens[AIndex + 1].Text;
      Inc(AIndex, 2);
    end;

    // 테이블 함수 — generate_series(…) 처럼 이름 뒤에 괄호가 붙는다.
    if (AIndex < LCount) and IsSymbol(ATokens[AIndex], '(') then
    begin
      AIndex := MatchClose(ATokens, AIndex) + 1;
    end;
  end
  else
  begin
    Exit(False);
  end;

  // 별칭 — AS 뒤, 또는 끊는 낱말이 아닌 이름.
  if (AIndex < LCount) and (ATokens[AIndex].Upper = 'AS') then
  begin
    Inc(AIndex);
    if (AIndex < LCount) and IsName(ATokens[AIndex]) then
    begin
      ARef.Alias := ATokens[AIndex].Text;
      ARef.AliasPos := ATokens[AIndex].StartPos;
      ARef.AliasLen := ATokens[AIndex].EndPos - ATokens[AIndex].StartPos;
      Inc(AIndex);
    end;
  end
  else
  if (AIndex < LCount) and ((ATokens[AIndex].Kind = stkQuoted) or
    ((ATokens[AIndex].Kind = stkWord) and not InList(ATokens[AIndex].Upper, ALIAS_STOP))) then
  begin
    ARef.Alias := ATokens[AIndex].Text;
    ARef.AliasPos := ATokens[AIndex].StartPos;
    ARef.AliasLen := ATokens[AIndex].EndPos - ATokens[AIndex].StartPos;
    Inc(AIndex);
  end;

  // 별칭 뒤 열 목록 — AS d(a, b)
  if (ARef.Alias <> '') and (AIndex < LCount) and IsSymbol(ATokens[AIndex], '(') then
  begin
    var LClose := MatchClose(ATokens, AIndex);
    ARef.Columns := NameList(ATokens, AIndex, LClose);
    AIndex := LClose + 1;
  end;

  Result := (ARef.Name <> '') or (ARef.Kind = trkDerived);
end;

// WITH 절의 CTE 들 — AIndex 는 WITH 다음.
procedure ParseCtes(const ATokens: TList<TSQLToken>; var AIndex: Integer; var ACtes: TArray<TSQLCteRef>);
begin
  var LCount := ATokens.Count;
  if (AIndex < LCount) and (ATokens[AIndex].Upper = 'RECURSIVE') then
  begin
    Inc(AIndex);
  end;

  // 이름 [(열, …)] AS [NOT] [MATERIALIZED] ( 몸통 ) [, 다음 CTE]
  // 주의: 몸통 안의 FROM 은 여기서 읽지 않는다 — 바깥 루프가 WITH 다음 낱말부터 다시 훑으며 모은다.
  while (AIndex < LCount) and IsName(ATokens[AIndex]) do
  begin
    var LCte: TSQLCteRef;
    LCte.Name := ATokens[AIndex].Text;
    LCte.Columns := nil;
    LCte.NamePos := ATokens[AIndex].StartPos;
    LCte.NameLen := ATokens[AIndex].EndPos - ATokens[AIndex].StartPos;
    Inc(AIndex);

    if (AIndex < LCount) and IsSymbol(ATokens[AIndex], '(') then
    begin
      var LClose := MatchClose(ATokens, AIndex);
      LCte.Columns := NameList(ATokens, AIndex, LClose);
      AIndex := LClose + 1;
    end;

    if (AIndex >= LCount) or (ATokens[AIndex].Upper <> 'AS') then
    begin
      ACtes := ACtes + [LCte];
      Exit;
    end;

    Inc(AIndex);
    while (AIndex < LCount) and ((ATokens[AIndex].Upper = 'NOT') or (ATokens[AIndex].Upper = 'MATERIALIZED')) do
    begin
      Inc(AIndex);
    end;

    if (AIndex >= LCount) or not IsSymbol(ATokens[AIndex], '(') then
    begin
      ACtes := ACtes + [LCte];
      Exit;
    end;

    var LBodyClose := MatchClose(ATokens, AIndex);
    if Length(LCte.Columns) = 0 then
    begin
      LCte.Columns := SelectListNames(ATokens, AIndex + 1, LBodyClose - 1);
    end;

    ACtes := ACtes + [LCte];
    AIndex := LBodyClose + 1;
    if (AIndex < LCount) and IsSymbol(ATokens[AIndex], ',') then
    begin
      Inc(AIndex);
      Continue;
    end;

    Exit;
  end;
end;

function ExtractRefs(const ATokens: TList<TSQLToken>; out ACtes: TArray<TSQLCteRef>): TArray<TSQLTableRef>;
begin
  Result := nil;
  ACtes := nil;
  var K := 0;
  var LCount := ATokens.Count;
  while K < LCount do
  begin
    var LUpper := ATokens[K].Upper;

    if LUpper = 'WITH' then
    begin
      var LIndex := K + 1;
      ParseCtes(ATokens, LIndex, ACtes);
      Inc(K);
      Continue;
    end;

    if InList(LUpper, TABLE_KEYWORDS) then
    begin
      var LInsertTarget := (LUpper = 'INTO') and (K > 0) and
        ((ATokens[K - 1].Upper = 'INSERT') or (ATokens[K - 1].Upper = 'REPLACE'));
      var LIndex := K + 1;
      while LIndex < LCount do
      begin
        var LRef: TSQLTableRef;
        var LBefore := LIndex;
        if not ParseRef(ATokens, LIndex, LRef) then
        begin
          if LIndex = LBefore then
          begin
            Inc(LIndex);
          end;

          Break;
        end;

        LRef.IsInsertTarget := LInsertTarget;
        Result := Result + [LRef];

        // FROM a, b · UPDATE a, b(MySQL) — 쉼표면 다음 참조.
        if ((LUpper = 'FROM') or (LUpper = 'UPDATE')) and (LIndex < LCount) and IsSymbol(ATokens[LIndex], ',') then
        begin
          Inc(LIndex);
          Continue;
        end;

        Break;
      end;

      // 주의: LIndex 까지 건너뛰지 않는다 — 하위 질의 안의 FROM 도 같은 루프가 만나야 한다.
      Inc(K);
      Continue;
    end;

    Inc(K);
  end;
end;

function SQLExtractTableRefs(const AText: string; out ACtes: TArray<TSQLCteRef>): TArray<TSQLTableRef>;
begin
  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, 0, LLex);
    Result := ExtractRefs(LLex.Tokens, ACtes);
  finally
    LLex.Tokens.Free;
  end;
end;

// 캐럿 앞 낱말(ACount 개)을 거꾸로 읽어 자리를 정한다.
function DecidePlace(const ATokens: TList<TSQLToken>; const ACount: Integer; var AContext: TSQLCaretContext): TSQLCaretPlace;
begin
  var I := ACount - 1;
  while I >= 0 do
  begin
    var LToken := ATokens[I];

    if IsSymbol(LToken, ')') then
    begin
      // 닫힌 괄호는 통째로 건너뛴다 — 짝인 '(' 까지.
      var LDepth := 0;
      while I >= 0 do
      begin
        if IsSymbol(ATokens[I], ')') then
        begin
          Inc(LDepth);
        end
        else
        if IsSymbol(ATokens[I], '(') then
        begin
          Dec(LDepth);
          if LDepth = 0 then
          begin
            Break;
          end;
        end;

        Dec(I);
      end;

      Dec(I);
      Continue;
    end;

    if IsSymbol(LToken, '(') then
    begin
      // 캐럿을 감싼 괄호 — INSERT INTO t ( 면 열 목록, CREATE TABLE t ( 면 정의.
      if (I > 0) and IsName(ATokens[I - 1]) then
      begin
        var J := I - 1;
        var LName := ATokens[J].Text;
        var LSchema := '';
        while (J >= 2) and IsSymbol(ATokens[J - 1], '.') and IsName(ATokens[J - 2]) do
        begin
          LSchema := ATokens[J - 2].Text;
          Dec(J, 2);
        end;

        if (J > 0) and (ATokens[J - 1].Upper = 'INTO') then
        begin
          AContext.Qualifier := LName;
          AContext.QualifierSchema := LSchema;
          Exit(scpInsertColumns);
        end;

        if (J > 0) and (ATokens[J - 1].Upper = 'TABLE') then
        begin
          Exit(scpKeyword);
        end;
      end;

      Dec(I);
      Continue;
    end;

    if LToken.Kind = stkWord then
    begin
      var LUpper := LToken.Upper;

      if InList(LUpper, TABLE_KEYWORDS) then
      begin
        // CREATE [TEMP] TABLE 이름 — 새 이름을 짓는 자리라 기존 테이블을 권하지 않는다.
        if LUpper = 'TABLE' then
        begin
          for var K := 0 to I - 1 do
          begin
            if ATokens[K].Upper = 'CREATE' then
            begin
              Exit(scpNone);
            end;
          end;
        end;

        if I = ACount - 1 then
        begin
          AContext.AfterJoin := LUpper = 'JOIN';
          Exit(scpTable);
        end;

        var LLast := ATokens[ACount - 1];
        if IsSymbol(LLast, ',') then
        begin
          Exit(scpTable);
        end;

        // 테이블 이름을 이미 썼다 — AS 뒤면 별칭을 짓는 중이고, 아니면 다음 절(WHERE·JOIN …)이다.
        if LLast.Upper = 'AS' then
        begin
          Exit(scpNone);
        end;

        Exit(scpKeyword);
      end;

      if InList(LUpper, COLUMN_KEYWORDS) then
      begin
        if (LUpper = 'ON') and (I = ACount - 1) then
        begin
          AContext.JoinOnPos := LToken.StartPos;
        end;

        Exit(scpColumn);
      end;

      if InList(LUpper, EXPRESSION_KEYWORDS) then
      begin
        Exit(scpKeyword);
      end;

      if (LUpper = 'AS') and (I = ACount - 1) then
      begin
        Exit(scpNone);
      end;
    end;

    Dec(I);
  end;

  Result := scpKeyword;
end;

function SQLRenameSpans(const AText: string; const ACaret: Integer; out AName: string;
  out ASpans: TArray<TSQLTextSpan>): Boolean;

  procedure AddSpan(const AStart, ALength: Integer);
  begin
    for var LSpan in ASpans do
      if LSpan.Start = AStart then
        Exit;

    var LSpan: TSQLTextSpan;
    LSpan.Start := AStart;
    LSpan.Length := ALength;
    ASpans := ASpans + [LSpan];
  end;

begin
  AName := '';
  ASpans := nil;
  Result := False;

  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, ACaret, LLex);
    var LTokens := LLex.Tokens;

    // 캐럿에 걸친 이름 — 낱말 끝 바로 뒤도 받는다.
    var LAt := -1;
    for var I := 0 to LTokens.Count - 1 do
      if IsName(LTokens[I]) and (LTokens[I].StartPos <= ACaret) and (ACaret <= LTokens[I].EndPos) then
        LAt := I;

    if LAt < 0 then
      Exit;

    AName := LTokens[LAt].Text;
    var LCtes: TArray<TSQLCteRef>;
    var LRefs := ExtractRefs(LTokens, LCtes);

    var LIsAlias := False;
    for var LRef in LRefs do
      if SameText(LRef.Alias, AName) and (LRef.AliasPos > 0) then
      begin
        LIsAlias := True;
        AddSpan(LRef.AliasPos, LRef.AliasLen);
      end;

    var LIsCte := False;
    for var LCte in LCtes do
      if SameText(LCte.Name, AName) then
      begin
        LIsCte := True;
        AddSpan(LCte.NamePos, LCte.NameLen);
      end;

    if not (LIsAlias or LIsCte) then
      Exit;

    // CTE 를 FROM·JOIN 에서 쓴 자리 — 스키마로 한정하지 않은 같은 이름(별칭으로 쓴 것은 위에서 이미 담았다).
    if LIsCte then
      for var LRef in LRefs do
        if (LRef.Kind = trkTable) and (LRef.Schema = '') and SameText(LRef.Name, AName) then
          for var I := 0 to LTokens.Count - 1 do
            if LTokens[I].StartPos = LRef.Pos then
              AddSpan(LTokens[I].StartPos, LTokens[I].EndPos - LTokens[I].StartPos);

    // 「이름.」 한정자 — 별칭·CTE 의 열을 가리키는 자리.
    for var I := 0 to LTokens.Count - 2 do
      if IsName(LTokens[I]) and SameText(LTokens[I].Text, AName) and IsSymbol(LTokens[I + 1], '.') and
        not ((I > 0) and IsSymbol(LTokens[I - 1], '.')) then
        AddSpan(LTokens[I].StartPos, LTokens[I].EndPos - LTokens[I].StartPos);

    TArray.Sort<TSQLTextSpan>(ASpans, TComparer<TSQLTextSpan>.Construct(
      function(const ALeft, ARight: TSQLTextSpan): Integer
      begin
        Result := ALeft.Start - ARight.Start;
      end));

    Result := Length(ASpans) > 0;
  finally
    LLex.Tokens.Free;
  end;
end;

// DB 가 실제로 찾는 이름 — 따옴표 이름은 그대로, 따옴표 없는 이름은 접는다.
function FoldName(const AName: string; const AQuoted: Boolean; const AFolding: TSQLNameFolding): string;
begin
  if AQuoted then
  begin
    Exit(AName);
  end;

  case AFolding of
    snfLower:
      Result := AName.ToLower;
    snfUpper:
      Result := AName.ToUpper;
  else
    Result := AName;
  end;
end;

function SQLNameSpansOf(const AText, AName: string; const AQuoted: Boolean;
  const AFolding: TSQLNameFolding): TArray<TSQLTextSpan>;
begin
  Result := nil;
  var LTarget := FoldName(AName, AQuoted, AFolding);
  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, LEX_WHOLE_TEXT, LLex);
    for var LToken in LLex.Tokens do
    begin
      if not IsName(LToken) then
      begin
        Continue;
      end;

      var LFolded := FoldName(LToken.Text, LToken.Kind = stkQuoted, AFolding);
      var LSame: Boolean;
      if AFolding = snfIgnoreCase then
      begin
        LSame := SameText(LFolded, LTarget);
      end
      else
      begin
        LSame := LFolded = LTarget;
      end;

      if LSame then
      begin
        var LSpan: TSQLTextSpan;
        LSpan.Start := LToken.StartPos;
        LSpan.Length := LToken.EndPos - LToken.StartPos;
        Result := Result + [LSpan];
      end;
    end;
  finally
    LLex.Tokens.Free;
  end;
end;

function SQLNameSpans(const AText: string; const ACaret: Integer; const AFolding: TSQLNameFolding; out AName: string;
  out AQuoted: Boolean; out ASpans: TArray<TSQLTextSpan>): Boolean;
begin
  AName := '';
  AQuoted := False;
  ASpans := nil;

  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, LEX_WHOLE_TEXT, LLex);
    for var LToken in LLex.Tokens do
    begin
      if IsName(LToken) and (LToken.StartPos <= ACaret) and (ACaret <= LToken.EndPos) then
      begin
        AName := LToken.Text;
        AQuoted := LToken.Kind = stkQuoted;
      end;
    end;
  finally
    LLex.Tokens.Free;
  end;

  if AName = '' then
  begin
    Exit(False);
  end;

  ASpans := SQLNameSpansOf(AText, AName, AQuoted, AFolding);
  Result := Length(ASpans) > 0;
end;

function SQLSubqueryToCte(const AText: string; const ACaret: Integer; const AName: string;
  out ADefaultName: string; out AEdits: TArray<TSQLTextEdit>): Boolean;

  function Edit(const AStart, ALength: Integer; const ANewText: string): TSQLTextEdit;
  begin
    Result.Start := AStart;
    Result.Length := ALength;
    Result.NewText := ANewText;
  end;

  // 하위 질의 몸통을 CTE 괄호 안에 두 칸 들여 넣는다. 둘째 줄부터는 원래 첫 글자 열(AIndent)만큼 내어쓴다 —
  // 그러지 않으면 "join (select" 처럼 깊은 자리에 있던 몸통이 그 깊이를 그대로 끌고 온다.
  function Indented(const ABody: string; const AIndent: Integer): string;
  begin
    var LLines := ABody.Replace(#13#10, #10).Split([#10]);
    for var I := 1 to High(LLines) do
    begin
      var LStrip := 0;
      while (LStrip < AIndent) and (LStrip < LLines[I].Length) and (LLines[I].Chars[LStrip] = ' ') do
      begin
        Inc(LStrip);
      end;

      LLines[I] := LLines[I].Substring(LStrip);
    end;

    var LBuilder := TStringBuilder.Create;
    try
      for var I := 0 to High(LLines) do
      begin
        if I > 0 then
        begin
          LBuilder.Append(sLineBreak);
        end;

        LBuilder.Append('  ').Append(LLines[I]);
      end;

      Result := LBuilder.ToString;
    finally
      LBuilder.Free;
    end;
  end;

begin
  ADefaultName := '';
  AEdits := nil;
  Result := False;

  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, ACaret, LLex);
    var LTokens := LLex.Tokens;
    var LCount := LTokens.Count;
    if LCount = 0 then
    begin
      Exit;
    end;

    var LMatch: TArray<Integer>;
    SetLength(LMatch, LCount);
    var LStack := TStack<Integer>.Create;
    try
      for var I := 0 to LCount - 1 do
      begin
        LMatch[I] := -1;
        if IsSymbol(LTokens[I], '(') then
        begin
          LStack.Push(I);
        end
        else
        if IsSymbol(LTokens[I], ')') and (LStack.Count > 0) then
        begin
          var LOpen := LStack.Pop;
          LMatch[LOpen] := I;
          LMatch[I] := LOpen;
        end;
      end;
    finally
      LStack.Free;
    end;

    // 캐럿을 감싼 가장 안쪽 (SELECT …).
    var LOpen := -1;
    for var I := 0 to LCount - 2 do
    begin
      if IsSymbol(LTokens[I], '(') and (LMatch[I] > I) and (LTokens[I + 1].Kind = stkWord) and
        ((LTokens[I + 1].Upper = 'SELECT') or (LTokens[I + 1].Upper = 'WITH')) and
        (LTokens[I].StartPos <= ACaret) and (ACaret <= LTokens[LMatch[I]].EndPos) then
      begin
        LOpen := I;
      end;
    end;

    if LOpen < 0 then
    begin
      Exit;
    end;

    var LClose := LMatch[LOpen];
    // 파생 테이블 — FROM·JOIN·쉼표 뒤.
    var LDerived := (LOpen > 0) and (IsSymbol(LTokens[LOpen - 1], ',') or ((LTokens[LOpen - 1].Kind = stkWord) and
      ((LTokens[LOpen - 1].Upper = 'FROM') or (LTokens[LOpen - 1].Upper = 'JOIN') or
      (LTokens[LOpen - 1].Upper = 'APPLY') or (LTokens[LOpen - 1].Upper = 'LATERAL'))));
    var LAliasIndex := -1;
    var LNext := LClose + 1;
    if (LNext < LCount) and (LTokens[LNext].Kind = stkWord) and (LTokens[LNext].Upper = 'AS') then
    begin
      Inc(LNext);
    end;

    if LDerived and (LNext < LCount) and IsName(LTokens[LNext]) and
      not ((LTokens[LNext].Kind = stkWord) and InList(LTokens[LNext].Upper, ALIAS_STOP)) then
    begin
      LAliasIndex := LNext;
      ADefaultName := LTokens[LNext].Text;
    end
    else
    begin
      ADefaultName := 'cte1';
    end;

    Result := True;
    if AName = '' then
    begin
      Exit;
    end;

    var LBody := Copy(AText, LTokens[LOpen + 1].StartPos, LTokens[LClose].StartPos - LTokens[LOpen + 1].StartPos).Trim;

    // 자리 바꾸기 — 하위 질의(와 별칭)를 이름으로.
    var LReplaceEnd := LTokens[LClose].EndPos;
    var LReplacement: string;
    if LDerived then
    begin
      LReplacement := AName;
      if LAliasIndex >= 0 then
      begin
        LReplaceEnd := LTokens[LAliasIndex].EndPos;
        if not SameText(LTokens[LAliasIndex].Text, AName) then
        begin
          // 별칭은 남긴다 — 바깥 질의가 그 별칭으로 열을 가리킨다.
          LReplacement := AName + ' ' + LTokens[LAliasIndex].Text;
        end;
      end;
    end
    else
    begin
      LReplacement := '(SELECT * FROM ' + AName + ')';
    end;

    var LReplace := Edit(LTokens[LOpen].StartPos, LReplaceEnd - LTokens[LOpen].StartPos, LReplacement);
    var LBodyStart := LTokens[LOpen + 1].StartPos;
    var LLineHead := LBodyStart;
    while (LLineHead > 1) and (AText[LLineHead - 1] <> #10) do
    begin
      Dec(LLineHead);
    end;

    var LDefinition := AName + ' AS (' + sLineBreak + Indented(LBody, LBodyStart - LLineHead) + sLineBreak + ')';

    // CTE 를 둘 자리.
    var LInsert: TSQLTextEdit;
    if (LTokens[0].Kind = stkWord) and (LTokens[0].Upper = 'WITH') then
    begin
      var LIndex := 1;
      if (LIndex < LCount) and (LTokens[LIndex].Kind = stkWord) and (LTokens[LIndex].Upper = 'RECURSIVE') then
      begin
        Inc(LIndex);
      end;

      var LInsertBefore := -1;
      var LLastClose := -1;
      while LIndex < LCount do
      begin
        var LCteStart := LIndex;
        // 이름 [(열…)] AS [NOT] [MATERIALIZED] (몸통)
        while (LIndex < LCount) and not (IsSymbol(LTokens[LIndex], '(') and (LIndex > LCteStart) and
          (LTokens[LIndex - 1].Kind = stkWord) and ((LTokens[LIndex - 1].Upper = 'AS') or
          (LTokens[LIndex - 1].Upper = 'MATERIALIZED'))) do
        begin
          if IsSymbol(LTokens[LIndex], '(') and (LMatch[LIndex] > LIndex) then
          begin
            LIndex := LMatch[LIndex];
          end;

          Inc(LIndex);
        end;

        if (LIndex >= LCount) or (LMatch[LIndex] < LIndex) then
        begin
          Break;
        end;

        var LBodyOpen := LIndex;
        var LBodyClose := LMatch[LIndex];
        if (LOpen > LBodyOpen) and (LOpen < LBodyClose) and (LInsertBefore < 0) then
        begin
          LInsertBefore := LCteStart;
        end;

        LLastClose := LBodyClose;
        LIndex := LBodyClose + 1;
        if (LIndex < LCount) and IsSymbol(LTokens[LIndex], ',') then
        begin
          Inc(LIndex);
        end
        else
        begin
          Break;
        end;
      end;

      if LInsertBefore >= 0 then
      begin
        LInsert := Edit(LTokens[LInsertBefore].StartPos, 0, LDefinition + ',' + sLineBreak);
      end
      else
      if LLastClose >= 0 then
      begin
        LInsert := Edit(LTokens[LLastClose].EndPos, 0, ',' + sLineBreak + LDefinition);
      end
      else
      begin
        Exit(False);
      end;
    end
    else
    begin
      LInsert := Edit(LTokens[0].StartPos, 0, 'WITH ' + LDefinition + sLineBreak);
    end;

    // 뒤에서 앞 차례 — 앞을 먼저 고치면 뒤 자리가 밀린다.
    if LInsert.Start > LReplace.Start then
    begin
      AEdits := [LInsert, LReplace];
    end
    else
    begin
      AEdits := [LReplace, LInsert];
    end;
  finally
    LLex.Tokens.Free;
  end;
end;

function SQLInsertTuples(const AText: string): TArray<TSQLInsertTuple>;
begin
  Result := nil;
  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, LEX_WHOLE_TEXT, LLex);
    var LTokens := LLex.Tokens;
    var LCount := LTokens.Count;
    var I := 0;
    while I < LCount do
    begin
      // INSERT [INTO] 이름[.이름]
      if not ((LTokens[I].Kind = stkWord) and (LTokens[I].Upper = 'INSERT')) then
      begin
        Inc(I);
        Continue;
      end;

      var J := I + 1;
      if (J < LCount) and (LTokens[J].Kind = stkWord) and (LTokens[J].Upper = 'INTO') then
      begin
        Inc(J);
      end;

      if (J >= LCount) or not IsName(LTokens[J]) then
      begin
        I := J;
        Continue;
      end;

      var LTuple := Default(TSQLInsertTuple);
      LTuple.Table := LTokens[J].Text;
      Inc(J);
      if (J + 1 < LCount) and IsSymbol(LTokens[J], '.') and IsName(LTokens[J + 1]) then
      begin
        LTuple.Schema := LTuple.Table;
        LTuple.Table := LTokens[J + 1].Text;
        Inc(J, 2);
      end;

      // (열, …)
      if (J < LCount) and IsSymbol(LTokens[J], '(') then
      begin
        var LDepth := LTokens[J].Depth;
        Inc(J);
        while (J < LCount) and not (IsSymbol(LTokens[J], ')') and (LTokens[J].Depth = LDepth)) do
        begin
          if IsName(LTokens[J]) and (LTokens[J].Depth = LDepth + 1) then
          begin
            LTuple.Columns := LTuple.Columns + [LTokens[J].Text];
          end;

          Inc(J);
        end;

        Inc(J);
      end;

      if (J >= LCount) or not ((LTokens[J].Kind = stkWord) and (LTokens[J].Upper = 'VALUES')) then
      begin
        I := J;
        Continue;
      end;

      Inc(J);
      // (값, …) [, (값, …)]…
      while (J < LCount) and IsSymbol(LTokens[J], '(') do
      begin
        var LDepth := LTokens[J].Depth;
        var LRow := LTuple;
        LRow.ValueStarts := nil;
        LRow.OpenPos := LTokens[J].StartPos;
        LRow.CloseEnd := LTokens[J].EndPos;
        var LExpectValue := True;
        Inc(J);
        while (J < LCount) and not (IsSymbol(LTokens[J], ')') and (LTokens[J].Depth = LDepth)) do
        begin
          if IsSymbol(LTokens[J], ',') and (LTokens[J].Depth = LDepth + 1) then
          begin
            LExpectValue := True;
          end
          else
          if LExpectValue then
          begin
            LRow.ValueStarts := LRow.ValueStarts + [LTokens[J].StartPos];
            LExpectValue := False;
          end;

          Inc(J);
        end;

        if J < LCount then
        begin
          LRow.CloseEnd := LTokens[J].EndPos;
        end;

        Result := Result + [LRow];
        Inc(J);
        if (J < LCount) and IsSymbol(LTokens[J], ',') then
        begin
          Inc(J);
        end;
      end;

      I := J;
    end;
  finally
    LLex.Tokens.Free;
  end;
end;

function SQLExpandSelection(const AText: string; const ASelStart, ASelEnd: Integer): TSQLTextSpan;
var
  LBest: TSQLTextSpan;
  LTokens: TList<TSQLToken>;
  LMatch: TArray<Integer>;

  // 선택을 감싸고 더 큰 구간이면, 지금까지 찾은 것보다 작을 때 고른다.
  procedure Consider(const AStart, AEnd: Integer);
  begin
    if (AStart > ASelStart) or (AEnd < ASelEnd) or (AEnd - AStart <= ASelEnd - ASelStart) then
    begin
      Exit;
    end;

    if (LBest.Length = 0) or (AEnd - AStart < LBest.Length) then
    begin
      LBest.Start := AStart;
      LBest.Length := AEnd - AStart;
    end;
  end;

  // 묶음 끝 낱말 — 여는 괄호면 그 짝인 닫는 괄호.
  function LastOf(const AIndex: Integer): Integer;
  begin
    Result := AIndex;
    if IsSymbol(LTokens[AIndex], '(') and (LMatch[AIndex] > AIndex) then
    begin
      Result := LMatch[AIndex];
    end;
  end;

  function IsClauseWord(const AToken: TSQLToken): Boolean;
  begin
    Result := (AToken.Kind = stkWord) and (InList(AToken.Upper, CLAUSE_KEYWORDS) or (AToken.Upper = 'LIMIT') or
      (AToken.Upper = 'WITH') or (AToken.Upper = 'UNION'));
  end;

  // 한 묶음(문장의 바깥 층이나 괄호 안) [AFrom..ATo] 을 절·몸통·항목·조건으로 나눈다.
  // 안쪽 괄호는 여는 괄호 하나로 셈해 한 덩어리로 건너뛴다.
  procedure Split(const AFrom, ATo: Integer);
  begin
    if AFrom > ATo then
    begin
      Exit;
    end;

    Consider(LTokens[AFrom].StartPos, LTokens[ATo].EndPos);
    var LLevel: TArray<Integer> := nil;
    var I := AFrom;
    while I <= ATo do
    begin
      LLevel := LLevel + [I];
      if IsSymbol(LTokens[I], '(') and (LMatch[I] > I) and (LMatch[I] <= ATo) then
      begin
        I := LMatch[I];
      end;

      Inc(I);
    end;

    var LStarts: TArray<Integer> := nil;
    for var K := 0 to High(LLevel) do
    begin
      if IsClauseWord(LTokens[LLevel[K]]) then
      begin
        LStarts := LStarts + [K];
      end;
    end;

    if (Length(LStarts) = 0) or (LStarts[0] <> 0) then
    begin
      LStarts := [0] + LStarts;
    end;

    LStarts := LStarts + [Length(LLevel)];
    for var C := 0 to High(LStarts) - 1 do
    begin
      var LFirst := LStarts[C];
      var LEndK := LStarts[C + 1] - 1;
      if LEndK < LFirst then
      begin
        Continue;
      end;

      Consider(LTokens[LLevel[LFirst]].StartPos, LTokens[LastOf(LLevel[LEndK])].EndPos);

      // 몸통 — 절 키워드와 뒤따르는 BY·DISTINCT 를 건너뛴다.
      var LBody := LFirst;
      if IsClauseWord(LTokens[LLevel[LBody]]) then
      begin
        Inc(LBody);
        while (LBody <= LEndK) and (LTokens[LLevel[LBody]].Kind = stkWord) and
          ((LTokens[LLevel[LBody]].Upper = 'BY') or (LTokens[LLevel[LBody]].Upper = 'DISTINCT')) do
        begin
          Inc(LBody);
        end;
      end;

      if LBody > LEndK then
      begin
        Continue;
      end;

      Consider(LTokens[LLevel[LBody]].StartPos, LTokens[LastOf(LLevel[LEndK])].EndPos);

      // 목록 항목(쉼표)과 조건(AND·OR).
      var LItemStart := LBody;
      for var K := LBody to LEndK + 1 do
      begin
        var LCut := K > LEndK;
        if not LCut then
        begin
          var LToken := LTokens[LLevel[K]];
          LCut := IsSymbol(LToken, ',') or ((LToken.Kind = stkWord) and ((LToken.Upper = 'AND') or (LToken.Upper = 'OR')));
        end;

        if LCut then
        begin
          if K - 1 >= LItemStart then
          begin
            Consider(LTokens[LLevel[LItemStart]].StartPos, LTokens[LastOf(LLevel[K - 1])].EndPos);
          end;

          LItemStart := K + 1;
        end;
      end;
    end;
  end;

begin
  LBest.Start := 0;
  LBest.Length := 0;

  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, LEX_WHOLE_TEXT, LLex);
    LTokens := LLex.Tokens;
    var LCount := LTokens.Count;
    if LCount = 0 then
    begin
      Exit(LBest);
    end;

    SetLength(LMatch, LCount);
    var LStack := TStack<Integer>.Create;
    try
      for var I := 0 to LCount - 1 do
      begin
        LMatch[I] := -1;
        if IsSymbol(LTokens[I], '(') then
        begin
          LStack.Push(I);
        end
        else
        if IsSymbol(LTokens[I], ')') and (LStack.Count > 0) then
        begin
          var LOpen := LStack.Pop;
          LMatch[LOpen] := I;
          LMatch[I] := LOpen;
        end;
      end;
    finally
      LStack.Free;
    end;

    // 낱말 하나, 그리고 a.b.c 같은 한정 이름.
    for var I := 0 to LCount - 1 do
    begin
      Consider(LTokens[I].StartPos, LTokens[I].EndPos);
      if IsName(LTokens[I]) then
      begin
        var J := I;
        while (J + 2 < LCount) and IsSymbol(LTokens[J + 1], '.') and IsName(LTokens[J + 2]) do
        begin
          Inc(J, 2);
        end;

        if J > I then
        begin
          Consider(LTokens[I].StartPos, LTokens[J].EndPos);
        end;
      end;
    end;

    // 괄호: 안쪽 묶음, 괄호째, 함수 호출째.
    for var I := 0 to LCount - 1 do
    begin
      if IsSymbol(LTokens[I], '(') and (LMatch[I] > I) then
      begin
        Consider(LTokens[I].StartPos, LTokens[LMatch[I]].EndPos);
        // 함수 호출만 — IN·EXISTS 처럼 괄호 앞 키워드는 이름이 아니다.
        if (I > 0) and IsName(LTokens[I - 1]) and not InList(LTokens[I - 1].Upper, PAREN_KEYWORDS) then
        begin
          Consider(LTokens[I - 1].StartPos, LTokens[LMatch[I]].EndPos);
        end;

        Split(I + 1, LMatch[I] - 1);
      end;
    end;

    // 문장(';' 사이) — ';' 까지 넣은 것도. 그리고 글 전체.
    var LStmtStart := 0;
    for var I := 0 to LCount do
    begin
      if (I = LCount) or IsSymbol(LTokens[I], ';') then
      begin
        Split(LStmtStart, I - 1);
        if (I < LCount) and (I > LStmtStart) then
        begin
          Consider(LTokens[LStmtStart].StartPos, LTokens[I].EndPos);
        end;

        LStmtStart := I + 1;
      end;
    end;

    Consider(LTokens[0].StartPos, LTokens[LCount - 1].EndPos);
  finally
    LLex.Tokens.Free;
  end;

  Result := LBest;
end;

function SQLCallAtCaret(const AText: string; const ACaret: Integer; out AName: string; out AArgIndex: Integer;
  out ACallPos: Integer): Boolean;
begin
  AName := '';
  AArgIndex := 0;
  ACallPos := 0;
  Result := False;

  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, ACaret, LLex);
    if LLex.InStringOrComment then
      Exit;

    // 캐럿 앞 낱말만 거꾸로 — 닫힌 괄호는 건너뛰고, 처음 만나는 열린 괄호가 캐럿을 감싼 호출이다.
    var LDepth := 0;
    var LCommas := 0;
    var I := -1;
    for var K := 0 to LLex.Tokens.Count - 1 do
      if LLex.Tokens[K].StartPos < ACaret then
        I := K;

    while I >= 0 do
    begin
      var LToken := LLex.Tokens[I];
      if IsSymbol(LToken, ')') then
        Inc(LDepth)
      else
      if IsSymbol(LToken, '(') then
      begin
        if LDepth = 0 then
        begin
          if (I > 0) and (LLex.Tokens[I - 1].Kind = stkWord) then
          begin
            AName := LLex.Tokens[I - 1].Text;
            AArgIndex := LCommas;
            ACallPos := LToken.StartPos;
            Result := True;
          end;

          Exit;
        end;

        Dec(LDepth);
      end
      else
      if (LDepth = 0) and IsSymbol(LToken, ',') then
        Inc(LCommas);

      Dec(I);
    end;
  finally
    LLex.Tokens.Free;
  end;
end;

function SQLAnalyzeCaret(const AText: string; const ACaret: Integer): TSQLCaretContext;
begin
  Result := Default(TSQLCaretContext);
  Result.QuoteOpen := #0;

  var LLex: TSQLLexResult;
  LLex.Tokens := TList<TSQLToken>.Create;
  try
    LLex.InStringOrComment := False;
    LLex.QuoteOpen := #0;
    Lex(AText, ACaret, LLex);
    var LTokens := LLex.Tokens;

    Result.Refs := ExtractRefs(LTokens, Result.Ctes);
    Result.QuoteOpen := LLex.QuoteOpen;

    if LLex.InStringOrComment then
    begin
      Result.InStringOrComment := True;
      Result.Place := scpNone;
      Exit;
    end;

    // 캐럿 앞 낱말 수 — 캐럿에 걸친 이름은 「치고 있는 낱말」이라 문맥에서 뺀다.
    var LBefore := 0;
    while (LBefore < LTokens.Count) and (LTokens[LBefore].StartPos < ACaret) do
    begin
      Inc(LBefore);
    end;

    if (LBefore > 0) and (LTokens[LBefore - 1].Kind in [stkWord, stkQuoted, stkNumber]) and
      (LTokens[LBefore - 1].EndPos >= ACaret) then
    begin
      Result.CurrentWord := LTokens[LBefore - 1].Text;
      if LTokens[LBefore - 1].Kind = stkWord then
      begin
        Result.CurrentWord := Copy(AText, LTokens[LBefore - 1].StartPos, ACaret - LTokens[LBefore - 1].StartPos);
      end;

      Dec(LBefore);
    end;

    // 캐럿이 든 절 — 앞으로 훑어 처음 만나는 절 키워드. 캐럿 앞에서 이미 닫힌 괄호 안은 건너뛰고,
    // 캐럿을 감싼 괄호는 넘어가 바깥 절을 본다(WHERE f(a, | 는 WHERE).
    var LLevel := 0;
    for var I := LBefore - 1 downto 0 do
    begin
      var LToken := LTokens[I];
      if IsSymbol(LToken, ')') then
      begin
        Inc(LLevel);
      end
      else
      if IsSymbol(LToken, '(') then
      begin
        if LLevel > 0 then
        begin
          Dec(LLevel);
        end;
      end
      else
      if (LLevel = 0) and (LToken.Kind = stkWord) and InList(LToken.Upper, CLAUSE_KEYWORDS) then
      begin
        Result.Clause := LToken.Upper;
        Break;
      end;
    end;

    // 숫자를 치는 중이면 낼 것이 없다.
    if (LBefore < LTokens.Count) and (LTokens[LBefore].Kind = stkNumber) and (LTokens[LBefore].StartPos < ACaret) then
    begin
      Result.Place := scpNone;
      Exit;
    end;

    // 점 뒤
    if (LBefore > 0) and IsSymbol(LTokens[LBefore - 1], '.') then
    begin
      if (LBefore > 1) and IsName(LTokens[LBefore - 2]) then
      begin
        Result.Qualifier := LTokens[LBefore - 2].Text;
        if (LBefore > 3) and IsSymbol(LTokens[LBefore - 3], '.') and IsName(LTokens[LBefore - 4]) then
        begin
          Result.QualifierSchema := LTokens[LBefore - 4].Text;
        end;

        Result.Place := scpDot;
      end
      else
      begin
        Result.Place := scpNone;
      end;

      Exit;
    end;

    Result.Place := DecidePlace(LTokens, LBefore, Result);
  finally
    LLex.Tokens.Free;
  end;
end;

end.
