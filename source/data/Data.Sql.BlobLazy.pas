/// <summary>
///   BLOB Phase 2 — 공통 Lazy 로드 헬퍼.
///   각 dialect 의 Query/Connection 이 단일 테이블 SELECT 를 감지하고
///   row 식별자 컬럼 (rowid / ctid / ROWID / %physloc%) 을 자동 부가하기 위한
///   공통 보수적 정규식 + SQL 재작성.
/// </summary>
unit Data.Sql.BlobLazy;

interface

{$REGION 'uses'}
uses
  Data.Sql.QueryResult;
{$ENDREGION}

type
  /// <summary>따옴표 없이 쓴 이름을 서버가 어떤 글자로 기억하는지.</summary>
  TNameCase = (ncKept, ncLower, ncUpper);

const
  /// <summary>
  ///   BLOB 즉시 캐싱 임계값. 초과 시 Connection.ReadBlobChunk 로 Lazy 조회.
  ///   모든 dialect 공통.
  /// </summary>
  BLOB_EAGER_LIMIT = 5 * 1024 * 1024;

/// <summary>
///   이 스레드가 지금부터 읽는 결과는 크기와 상관없이 BLOB 바이트를 모두 담습니다(데이터셋이 쓴다 — 필드 값은 온전해야 한다).
///   <see cref="EndFullBlobs"/> 와 짝을 맞추며, 겹쳐 부를 수 있습니다.
/// </summary>
procedure BeginFullBlobs;
/// <summary><see cref="BeginFullBlobs"/> 를 끝냅니다.</summary>
procedure EndFullBlobs;
/// <summary>이 크기의 BLOB 을 결과에 바로 담을지: 임계값 이하이거나 BeginFullBlobs 안이면 True.</summary>
function KeepsBlobBytes(ASize: Int64): Boolean; overload;
/// <summary>
///   한 번에 다 읽는 결과의 BLOB 을 담을지. 행을 다시 찾을 키가 없으면(JOIN, GROUP BY, 뷰 등) 나중에 읽을 길이 없으므로
///   크기와 상관없이 담습니다.
/// </summary>
function KeepsBlobBytes(ASize: Int64; const ARowKey: string): Boolean; overload;

/// <summary>
///   행 식별 열을 덧붙여도 결과가 달라지지 않는 SELECT 인지 — 아래 꼴만 True 이고, 모르는 것이 하나라도 있으면 False 입니다.
/// </summary>
/// <remarks>
///   <c>SELECT [ALL] [TOP n] 열, … FROM 표 [[AS] 별칭] [WHERE …] [ORDER BY …] [LIMIT·OFFSET·FETCH …] [;]</c>
///   <list type="bullet">
///     <item>선택 목록에는 괄호(함수·집계·하위 질의)와 @변수가 없어야 하고, 표는 스키마 없는 이름 하나여야 합니다.</item>
///     <item>DISTINCT·UNIQUE·INTO·JOIN·GROUP BY·HAVING·UNION·FOR(JSON, XML, BROWSE, UPDATE)·OPTION·WITH·CTE 와
///       뒤따르는 다른 문장은 모두 False 입니다.</item>
///     <item>서버마다 다르게 읽는 글자(역슬래시, <c>#</c>, 빈칸 없는 <c>--</c>, <c>$$</c>)가 있어도 False 입니다.</item>
///   </list>
/// </remarks>
function IsSingleTableSelect(const ASQL: string; out ATableName: string): Boolean;

/// <summary>
///   선택 목록의 끝(FROM 앞)에 컬럼 표현식을 별칭과 함께 덧붙인다 — 위치 참조(ORDER BY 2)를 밀지 않게.
///   <see cref="IsSingleTableSelect"/> 가 False 인 문장은 그대로 돌려줍니다.
/// </summary>
/// <param name="ASQL">
///   원본 SQL
/// </param>
/// <param name="AColumnExpr">
///   삽입할 컬럼 표현식 (예: 'rowid', 'ctid', 'ROWID', '%%physloc%%')
/// </param>
/// <param name="AAlias">
///   결과 컬럼 별칭 (보통 ROWID_HIDDEN_COL)
/// </param>
function InjectColumnAfterSelect(const ASQL, AColumnExpr, AAlias: string): string;

/// <summary>결과의 열마다 표의 어느 열인지. 별칭을 붙인 열은 표의 이름을, 식은 빈 문자열을 줍니다.</summary>
/// <param name="ASQL">식별 열을 덧붙이기 전의 문장. <see cref="IsSingleTableSelect"/> 가 True 여야 합니다.</param>
/// <param name="AColumns">결과의 열. 덧붙인 식별 열을 포함합니다.</param>
/// <param name="AHidden">덧붙인 식별 열의 자리. 마지막 열이 아니면(없으면) 모두 빈 문자열입니다.</param>
/// <param name="ACase">별칭을 붙인 열의 이름을 따옴표 없이 썼을 때 이 서버에서의 글자.</param>
/// <remarks>주의: 빈 문자열인 열은 나중에 다시 읽을 수 없다. 행의 키를 주지 말고 바이트를 결과에 담는다.</remarks>
function SourceColumns(const ASQL: string; const AColumns: TArray<TResultColumn>; AHidden: Integer; ACase: TNameCase): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

threadvar
  { 0 에서 시작한다 — 이 유닛에는 초기화가 없다. }
  FullBlobDepth: Integer;

procedure BeginFullBlobs;
begin
  Inc(FullBlobDepth);
end;

procedure EndFullBlobs;
begin
  Dec(FullBlobDepth);
end;

function KeepsBlobBytes(ASize: Int64): Boolean;
begin
  Result := (ASize <= BLOB_EAGER_LIMIT) or (FullBlobDepth > 0);
end;

function KeepsBlobBytes(ASize: Int64; const ARowKey: string): Boolean;
begin
  Result := (ARowKey = '') or KeepsBlobBytes(ASize);
end;

type
  /// <summary>토큰의 종류. Unsure 는 서버마다 다르게 읽어 확실하지 않은 글자입니다.</summary>
  TSqlTokenKind = (tkFinish, tkWord, tkName, tkValue, tkMark, tkUnsure);

  /// <summary>SQL 을 토큰 하나씩 읽습니다. 빈칸과 주석은 건너뜁니다.</summary>
  TSqlReader = record
  strict private
    FText: string;
    FNext: Integer;
    function CharAt(AIndex: Integer): Char;
    procedure SkipBlank;
    procedure Take(AKind: TSqlTokenKind; ALast: Integer);
    procedure TakeQuoted(AClosing: Char; AKind: TSqlTokenKind);
  public
    Kind: TSqlTokenKind;
    /// <summary>낱말은 대문자, 따옴표로 묶은 이름은 따옴표 안의 글.</summary>
    Token: string;
    /// <summary>토큰의 마지막 글자 자리.</summary>
    Last: Integer;
    constructor Create(const AText: string);
    procedure Next;
    function IsWord(const AWords: array of string): Boolean;
    function IsMark(AMark: Char): Boolean;
  end;

constructor TSqlReader.Create(const AText: string);
begin
  FText := AText;
  FNext := 1;
  Next;
end;

function TSqlReader.CharAt(AIndex: Integer): Char;
begin
  Result := if AIndex <= Length(FText) then FText[AIndex] else #0;
end;

function IsBlank(AChar: Char): Boolean;
begin
  Result := (AChar <= ' ') and (AChar <> #0);
end;

function StartsWord(AChar: Char): Boolean;
begin
  Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '_']) or (AChar > #127);
end;

function InWord(AChar: Char): Boolean;
begin
  Result := StartsWord(AChar) or CharInSet(AChar, ['0'..'9', '$']);
end;

{ stays before a comment that not every server reads alike: -- without a blank is no comment in MySQL, a comment in a
  comment ends elsewhere in PostgreSQL and SQL Server, and MySQL runs what stands in the one with an exclamation mark }
procedure TSqlReader.SkipBlank;
begin
  while True do
  begin
    while IsBlank(CharAt(FNext)) do
      Inc(FNext);
    if (CharAt(FNext) = '-') and (CharAt(FNext + 1) = '-') and
      (IsBlank(CharAt(FNext + 2)) or (FNext + 2 > Length(FText))) then
    begin
      while (FNext <= Length(FText)) and not CharInSet(FText[FNext], [#10, #13]) do
        Inc(FNext);
    end
    else
    if (CharAt(FNext) = '/') and (CharAt(FNext + 1) = '*') then
    begin
      var Closing := Pos('*/', FText, FNext + 2);
      var Inner := Pos('/*', FText, FNext + 2);
      if (Closing = 0) or ((Inner > 0) and (Inner < Closing)) or CharInSet(CharAt(FNext + 2), ['!', 'M']) then
        Exit;
      FNext := Closing + 2;
    end
    else
      Exit;
  end;
end;

procedure TSqlReader.Take(AKind: TSqlTokenKind; ALast: Integer);
begin
  Kind := AKind;
  Token := Copy(FText, FNext, ALast - FNext + 1);
  Last := ALast;
  FNext := ALast + 1;
end;

{ a doubled closing quote and a backslash are left to the servers }
procedure TSqlReader.TakeQuoted(AClosing: Char; AKind: TSqlTokenKind);
begin
  var Closing := Pos(AClosing, FText, FNext + 1);
  while (AKind = tkValue) and (Closing > 0) and (CharAt(Closing + 1) = AClosing) do
    Closing := Pos(AClosing, FText, Closing + 2);
  if (Closing = 0) or (CharAt(Closing + 1) = AClosing) then
  begin
    Take(tkUnsure, Length(FText));
    Exit;
  end;

  Take(AKind, Closing);
  Token := Copy(Token, 2, Length(Token) - 2);
  if Token.Contains('\') or ((AClosing = ']') and (Token.IndexOfAny(['''', '"']) >= 0)) then
    Kind := tkUnsure;
end;

procedure TSqlReader.Next;
begin
  SkipBlank;
  if FNext > Length(FText) then
  begin
    Kind := tkFinish;
    Token := '';
    Exit;
  end;

  var First := FText[FNext];
  var Second := CharAt(FNext + 1);
  var Finish := FNext;
  if StartsWord(First) then
  begin
    while InWord(CharAt(Finish + 1)) do
      Inc(Finish);
    Take(tkWord, Finish);
    Token := Token.ToUpper;
    { Oracle: q'[ ... ]' }
    if ((Token = 'Q') or (Token = 'NQ')) and (CharAt(FNext) = '''') then
      Kind := tkUnsure;
  end
  else
  if CharInSet(First, ['0'..'9']) or (CharInSet(First, ['$', ':']) and CharInSet(Second, ['0'..'9'])) or
    ((First = ':') and StartsWord(Second)) or ((First = '@') and (StartsWord(Second) or (Second = '@'))) then
  begin
    while InWord(CharAt(Finish + 1)) or CharInSet(CharAt(Finish + 1), ['.', '@']) do
      Inc(Finish);
    Take(tkValue, Finish);
  end
  else
    case First of
      '''': TakeQuoted('''', tkValue);
      '"': TakeQuoted('"', tkName);
      '`': TakeQuoted('`', tkName);
      '[': TakeQuoted(']', tkName);
      '?': Take(tkValue, FNext);
      ':':
        if Second = ':' then
          Take(tkMark, FNext + 1)
        else
          Take(tkUnsure, FNext);
      '-':
        Take(if Second = '-' then tkUnsure else tkMark, FNext);
      '/':
        Take(if Second = '*' then tkUnsure else tkMark, FNext);
      '#', '$', '@', '\': Take(tkUnsure, FNext);
    else
      Take(tkMark, FNext);
    end;
end;

function TSqlReader.IsWord(const AWords: array of string): Boolean;
begin
  Result := False;
  if Kind = tkWord then
    for var Word in AWords do
      if Token = Word then
        Exit(True);
end;

function TSqlReader.IsMark(AMark: Char): Boolean;
begin
  Result := (Kind = tkMark) and (Token = AMark);
end;

{ a word after which a value comes }
function IsOperator(const AReader: TSqlReader): Boolean;
begin
  Result := AReader.IsWord(['AND', 'OR', 'NOT', 'IN', 'IS', 'LIKE', 'ILIKE', 'BETWEEN', 'ESCAPE', 'CASE', 'WHEN', 'THEN',
    'ELSE', 'COLLATE', 'REGEXP', 'RLIKE', 'GLOB', 'DIV', 'MOD', 'XOR', 'NULLS', 'PRIOR']);
end;

{ the list after SELECT, up to FROM; AListEnd is where its last token ends }
function ReadList(var AReader: TSqlReader; out AListEnd: Integer): Boolean;
begin
  Result := False;
  AListEnd := 0;
  { a value is complete, and only an operator, a name for it, a comma or FROM may follow }
  var Complete := False;
  var Named := False;
  while not (Complete and AReader.IsWord(['FROM'])) do
  begin
    if Named and not AReader.IsMark(',') then
      Exit;
    case AReader.Kind of
      tkWord:
        if AReader.IsWord(['DISTINCT', 'DISTINCTROW', 'UNIQUE', 'INTO', 'FROM', 'SELECT']) then
          Exit
        else
        if IsOperator(AReader) then
          Complete := False
        else
        if AReader.IsWord(['AS']) then
        begin
          AReader.Next;
          if not Complete or not (AReader.Kind in [tkWord, tkName, tkValue]) then
            Exit;
          Named := True;
        end
        else
        begin
          Named := Complete and not AReader.IsWord(['END']);
          Complete := True;
        end;
      tkName:
        begin
          Named := Complete;
          Complete := True;
        end;
      tkValue:
        begin
          if AReader.Token.StartsWith('@') then
            Exit;
          Complete := True;
        end;
      tkMark:
        begin
          if CharInSet(AReader.Token[1], ['(', ')', '{', '}', ';']) then
            Exit;
          { all columns, not a product }
          Complete := AReader.IsMark('*') and not Complete;
          Named := False;
        end;
    else
      Exit;
    end;
    AListEnd := AReader.Last;
    AReader.Next;
  end;
  AReader.Next;
  Result := True;
end;

{ an expression, or a list of them, up to one of AEnds, a semicolon or the end of the text. Whatever stands in brackets is
  a matter of its own. }
function ReadExpression(var AReader: TSqlReader; const AEnds: array of string): Boolean;
begin
  Result := False;
  var Depth := 0;
  var Complete := False;
  while True do
  begin
    if AReader.Kind = tkUnsure then
      Exit;
    if (AReader.Kind = tkFinish) or ((Depth = 0) and (AReader.IsMark(';') or AReader.IsWord(AEnds))) then
      Exit(Complete and (Depth = 0));

    if AReader.IsMark('(') then
      Inc(Depth)
    else
    if AReader.IsMark(')') then
    begin
      Dec(Depth);
      if Depth < 0 then
        Exit;
      Complete := True;
    end
    else
    if Depth = 0 then
    begin
      if (AReader.Kind = tkMark) or IsOperator(AReader) then
        Complete := False
      else
      { FOR, UNION, GROUP, OPTION, the next statement: a word where none can stand in an expression }
      if Complete and (AReader.Kind = tkWord) and not AReader.IsWord(['ASC', 'DESC', 'END']) then
        Exit
      else
        Complete := True;
    end;
    AReader.Next;
  end;
end;

{ AList is where the reader stands at the first token of the list }
function ReadSingleTable(const ASQL: string; out ATableName: string; out AList: TSqlReader; out AListEnd: Integer): Boolean;
begin
  Result := False;
  ATableName := '';
  AListEnd := 0;
  var Reader := TSqlReader.Create(ASQL);
  AList := Reader;
  if not Reader.IsWord(['SELECT']) then
    Exit;
  Reader.Next;
  if Reader.IsWord(['ALL']) then
    Reader.Next;
  if Reader.IsWord(['TOP']) then
  begin
    var AfterTop := Reader;
    AfterTop.Next;
    if AfterTop.Kind = tkValue then
    begin
      Reader := AfterTop;
      Reader.Next;
      if Reader.IsWord(['PERCENT']) then
        Reader.Next;
    end;
  end;
  AList := Reader;
  if not ReadList(Reader, AListEnd) then
    Exit;

  if not (Reader.Kind in [tkWord, tkName]) or Reader.IsWord(['ONLY', 'LATERAL', 'TABLE']) then
    Exit;
  { as it is written: the servers do not agree on the case of a name }
  var TableName := if Reader.Kind = tkName then Reader.Token else Copy(ASQL, Reader.Last - Length(Reader.Token) + 1, Length(Reader.Token));
  Reader.Next;
  if Reader.IsWord(['AS']) then
  begin
    Reader.Next;
    if not (Reader.Kind in [tkWord, tkName]) then
      Exit;
    Reader.Next;
  end
  else
  if (Reader.Kind = tkName) or
    ((Reader.Kind = tkWord) and not Reader.IsWord(['WHERE', 'ORDER', 'LIMIT', 'OFFSET', 'FETCH'])) then
    Reader.Next;

  if Reader.IsWord(['WHERE']) then
  begin
    Reader.Next;
    if not ReadExpression(Reader, ['ORDER', 'LIMIT', 'OFFSET', 'FETCH']) then
      Exit;
  end;
  if Reader.IsWord(['ORDER']) then
  begin
    Reader.Next;
    if not Reader.IsWord(['BY']) then
      Exit;
    Reader.Next;
    if not ReadExpression(Reader, ['LIMIT', 'OFFSET', 'FETCH']) then
      Exit;
  end;
  if Reader.IsWord(['LIMIT', 'OFFSET', 'FETCH']) then
    while (Reader.Kind = tkValue) or ((Reader.Kind = tkMark) and not Reader.IsMark(';')) or
      Reader.IsWord(['LIMIT', 'OFFSET', 'FETCH', 'FIRST', 'NEXT', 'ROW', 'ROWS', 'ONLY', 'ALL']) do
      Reader.Next;
  if Reader.IsMark(';') then
    Reader.Next;
  if Reader.Kind <> tkFinish then
    Exit;

  ATableName := TableName;
  Result := True;
end;

function IsSingleTableSelect(const ASQL: string; out ATableName: string): Boolean;
begin
  var List: TSqlReader;
  var ListEnd: Integer;
  Result := ReadSingleTable(ASQL, ATableName, List, ListEnd);
end;

function InjectColumnAfterSelect(const ASQL, AColumnExpr, AAlias: string): string;
begin
  // 주의: 선택 목록의 <b>끝</b>에 붙인다 — 앞에 붙이면 ORDER BY 2 같은 위치 참조가 한 칸씩 밀려 오류 없이 엉뚱하게
  //   정렬되었다. 받는 쪽은 열을 이름(ROWID_HIDDEN_COL)으로 찾으므로 자리는 상관없다. 뒤의 빈칸은 「*from」 때문이다.
  var TableName: string;
  var List: TSqlReader;
  var ListEnd: Integer;
  if not ReadSingleTable(ASQL, TableName, List, ListEnd) then
    Exit(ASQL);
  Result := Copy(ASQL, 1, ListEnd) + ', ' + AColumnExpr + ' AS ' + AAlias + ' ' + Copy(ASQL, ListEnd + 1, MaxInt);
end;

type
  { siOther: an expression. siColumn: a column under its own name, which the result tells. }
  TSelectItemKind = (siOther, siColumn, siRenamed, siAll);

{ one item of the list after SELECT; the reader stands at the comma behind it, or behind the list }
function ReadItem(const ASQL: string; var AReader: TSqlReader; AListEnd: Integer; ACase: TNameCase; out AName: string): TSelectItemKind;

  function AtEnd: Boolean;
  begin
    Result := (AReader.Kind = tkFinish) or (AReader.Last > AListEnd) or AReader.IsMark(',');
  end;

  function ReadKind: TSelectItemKind;
  begin
    Result := siOther;
    if AReader.IsMark('*') then
    begin
      AReader.Next;
      Exit(if AtEnd then siAll else siOther);
    end;

    { words that take the next one for their operand, not for a name }
    if IsOperator(AReader) or AReader.IsWord(['BINARY', 'CONNECT_BY_ROOT']) then
      Exit;
    while True do
    begin
      case AReader.Kind of
        tkName: AName := AReader.Token;
        tkWord:
          begin
            AName := Copy(ASQL, AReader.Last - Length(AReader.Token) + 1, Length(AReader.Token));
            case ACase of
              ncLower: AName := AName.ToLowerInvariant;
              ncUpper: AName := AName.ToUpperInvariant;
            end;
          end;
      else
        Exit;
      end;
      AReader.Next;
      if AtEnd then
        Exit(siColumn);
      if not AReader.IsMark('.') then
        Break;
      AReader.Next;
      if AReader.IsMark('*') then
      begin
        AReader.Next;
        Exit(if AtEnd then siAll else siOther);
      end;
    end;

    if AReader.IsWord(['AS']) then
    begin
      AReader.Next;
      if AtEnd or not (AReader.Kind in [tkWord, tkName, tkValue]) then
        Exit;
    end
    else
    { a text without AS may belong to the word before it: x'0102', _binary'..' }
    if not (AReader.Kind in [tkWord, tkName]) or IsOperator(AReader) then
      Exit;
    AReader.Next;
    if AtEnd then
      Result := siRenamed;
  end;

begin
  AName := '';
  Result := ReadKind;
  while not AtEnd do
    AReader.Next;
end;

function SourceColumns(const ASQL: string; const AColumns: TArray<TResultColumn>; AHidden: Integer; ACase: TNameCase): TArray<string>;
begin
  SetLength(Result, Length(AColumns));
  for var I := 0 to High(Result) do
    Result[I] := '';
  var TableName: string;
  var Reader: TSqlReader;
  var ListEnd: Integer;
  if (AHidden < 0) or (AHidden <> High(AColumns)) or not ReadSingleTable(ASQL, TableName, Reader, ListEnd) then
    Exit;

  var Kinds: TArray<TSelectItemKind> := nil;
  var Names: TArray<string> := nil;
  var AllAt := -1;
  while (Reader.Kind <> tkFinish) and (Reader.Last <= ListEnd) do
  begin
    var Name: string;
    var Kind := ReadItem(ASQL, Reader, ListEnd, ACase, Name);
    if Kind = siAll then
    begin
      { how many columns are of the first one cannot be told }
      if AllAt >= 0 then
        Exit;
      AllAt := Length(Kinds);
    end;
    Kinds := Kinds + [Kind];
    Names := Names + [Name];
    if Reader.IsMark(',') and (Reader.Last <= ListEnd) then
      Reader.Next;
  end;

  { the columns of the asterisk are as many as the other items leave }
  var AllCount := AHidden - Length(Kinds) + 1;
  if (AllAt < 0) and (AllCount <> 1) or (AllCount < 0) then
    Exit;
  var Position := 0;
  for var I := 0 to High(Kinds) do
  begin
    var Count := if Kinds[I] = siAll then AllCount else 1;
    for var J := 1 to Count do
    begin
      case Kinds[I] of
        siAll, siColumn: Result[Position] := AColumns[Position].Name;
        siRenamed: Result[Position] := Names[I];
      end;
      Inc(Position);
    end;
  end;
end;

end.
