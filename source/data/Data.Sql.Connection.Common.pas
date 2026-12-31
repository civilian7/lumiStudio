/// <summary>
///   Common helpers of IDatabaseConnection implementations.
///   Extracts the logic that was repeated in the same pattern in 4 DB Connections (MySQL/PostgreSQL/Oracle/
///   ODBC). Each Connection calls these helpers to remove duplication.
///   (SQLite is excluded because it uses the ExecuteMulti-only utility.)
/// </summary>
unit Data.Sql.Connection.Common;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Sql.QueryResult;
{$ENDREGION}

resourcestring
  SQueryNotConnected = '데이터베이스가 연결되어 있지 않습니다';
  SUnknownRowKey = 'BLOB 이 있는 행을 찾을 수 없습니다. 이 서버의 행 식별 값이 아닙니다: %s';
  SBlobRowGone = 'BLOB 을 읽을 행이 없습니다. 그새 지워졌거나 자리나 키가 바뀌었습니다: %s';
  SNotBlobColumn = 'BLOB 열이 아닙니다: %s. 글은 보통 조회로 읽어 주세요';
  SBlobPartWrong = 'BLOB 에서 %d 바이트를 읽어야 하는데 %d 바이트가 왔습니다: %s';

type
  /// <summary>Provides what DB connection implementations share: multi-SQL execution, parameter substitution and
/// binding, SAVEPOINT name validation, DDL detection and result cell decoding.</summary>
  TConnectionCommon = class
  public
    /// <summary>
    ///   Executes semicolon-separated multiple SQL statements in order and returns the array of results.
    ///   Stops on failure. Calls AConnection's QueryResult internally.
    /// </summary>
    class function QueryMultiResult(const AConn: IDatabaseConnection; const ASQL: string): TArray<TQueryResult>; static;

    /// <summary>
    ///   Substitutes :name → ?. Unlike a plain string.Replace, it recognizes identifier boundaries, so the :name
    ///   inside an SQL literal such as 'http://example.com:name' is not touched.
    ///   The insides of string literals (' or ") are skipped, as are line comments and block comments.
    /// </summary>
    class function ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>): string; overload; static;
    /// <summary>
    ///   Same as above but the placeholder is dynamic according to ParamIndex (1-based).
    ///   PG `$1`, Oracle `:1`, etc.
    /// </summary>
    class function ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>; const APlaceholder: TFunc<Integer, string>;
      ABracketNames: Boolean = False): string; overload; static;
    /// <summary>
    ///   For the `?` positional placeholder only. `?` has no index, so the binding order must match the order of
    ///   appearance in the SQL exactly. AOrdered is returned filled with parameters in the order they appear in
    ///   the SQL (duplicates/unused reflected), so the caller binds AOrdered 1:1.
    ///   With ABracketNames, [ ] is treated as a SQL Server name and skipped (in PostgreSQL it is an array
    ///   subscript).
    /// </summary>
    class function ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>; out AOrdered: TArray<TParamValue>;
      ABracketNames: Boolean = False): string; overload; static;
    /// <summary>
    ///   Safe quoting of a SAVEPOINT name — only [A-Za-z0-9_] is allowed. Other characters are refused
    ///   (exception). The standard SAVEPOINT identifier is exposed as is to avoid per-dialect reserved words.
    /// </summary>
    class function QuoteSavepointName(const AName: string): string; static;
    /// <summary>Reports that a statement asking for one value (QueryInt, QueryStr) failed.</summary>
    /// <remarks>Previously it returned 0 or an empty string, so <c>count(*)</c> looked like 0 even if the table was
    /// missing or the syntax was wrong.</remarks>
    /// <exception cref="EDatabaseError">Always.</exception>
    class procedure QueryFailed(const AMessage, ASQL: string); static;
    /// <summary>
    ///   Raises when the identifying value of the row for rereading a BLOB (<c>TSqlBlobData.RowKey</c>) is not in
    ///   this server's form. Changing it to a condition that finds no row would be indistinguishable from an
    ///   empty BLOB.
    /// </summary>
    class procedure UnknownRowKey(const ARowKey: string); static;
    /// <summary>Checks that the query rereading a BLOB found that one row. A row that is gone differs from an empty
/// BLOB.</summary>
    /// <exception cref="EDatabaseError">When the query failed or the number of matching rows is not
    /// one.</exception>
    class procedure CheckBlobRow(AResult: TQueryResult; const ARowKey, ASQL: string); static;
    /// <summary>
    ///   Checks that the length of the chunk read agrees with the size of the BLOB. Passing on a chunk that is
    ///   empty or short when it is not the end makes the receiver take it as the end.
    /// </summary>
    /// <param name="AReceived">Number of bytes received.</param>
    /// <param name="ATotal">Size of the BLOB seen in the same statement.</param>
    /// <param name="ASize">Number of bytes requested. Negative means to the end.</param>
    /// <exception cref="EDatabaseError">When the length differs.</exception>
    class procedure CheckBlobPart(AReceived, ATotal, AOffset, ASize: Int64; const ARowKey: string); static;
    /// <summary>Takes the chunk out of a query that asked for the BLOB chunk and the total size as two columns. nil if
/// NULL.</summary>
    /// <param name="AIsBlob">Whether the column is a column of bytes. If not, it raises even if NULL.</param>
    /// <exception cref="EDatabaseError">
    ///   When the query failed, there is not exactly one row, it is not a BLOB column, or the chunk length does not
    ///   agree with the size.
    /// </exception>
    class function PartOfBlob(AResult: TQueryResult; const AColumn, ARowKey, ASQL: string; AOffset, ASize: Int64;
      AIsBlob: Boolean): TBytes; static;
    /// <summary>Reports that ReadBlobChunk was called on a text or numeric column. Text is divided counting
/// characters, not bytes, so the chunks do not fit.</summary>
    /// <exception cref="EDatabaseError">Always.</exception>
    class procedure NotBlobColumn(const AColumn: string); static;
    /// <summary>Reads the answer of a question that is allowed to fail. The failure is logged and AValue is an empty
/// string.</summary>
    /// <param name="AValue">First column of the first row. Also an empty string if there is no row or it is NULL,
    /// and then the result is True.</param>
    /// <returns>Whether the statement succeeded.</returns>
    /// <remarks>
    ///   Use only where one cell may be empty, such as a server information screen. For the rest,
    ///   <c>QueryStr</c> reports with an exception.
    ///   Warning: do not use inside a transaction. In PostgreSQL one failed statement breaks the transaction.
    /// </remarks>
    class function TryQueryStr(const AConn: IDatabaseConnection; const ASQL: string; out AValue: string): Boolean; static;
    /// <summary>
    ///   Executes so that even if it fails only that statement drops out and the rest of the transaction remains.
    ///   Used by code that swallows the failure and continues.
    ///   In PostgreSQL the failure of one statement breaks the whole transaction, so a savepoint is sent in the
    ///   same round trip.
    ///   On other servers only the failed statement drops out by itself (when the whole transaction was rolled
    ///   back, Commit reports it with an exception).
    /// </summary>
    /// <param name="AInTransaction">Whether a transaction is open. If False, executes as is.</param>
    /// <exception cref="Exception">The statement's error if the statement fails.</exception>
    class procedure ExecuteApart(const AConn: IDatabaseConnection; const ADialect: ISQLDialect; const ASQL: string;
      AInTransaction: Boolean); static;
    /// <summary>
    ///   Determines whether the SQL body is DDL (schema change). After skipping comments and string literals, True
    ///   if the first token is CREATE/DROP/ALTER/RENAME/TRUNCATE.
    /// </summary>
    class function IsDDLStatement(const ASQL: string): Boolean; static;
    /// <summary>Asks the driver DLL and fills <c>HasDecimals</c> and <c>Decimals</c> of the result columns.</summary>
    /// <param name="AEntry">Function name in the DLL. With an old DLL lacking this function, columns are left as
    /// having unknown places.</param>
    class procedure ReadDecimals(const ADll, AEntry: string; AStatement: Pointer; AIndex: Integer; var AColumn: TResultColumn); static;
    /// <summary>Fills <c>RoundedDigits</c> and <c>Precision</c> of the result columns. <c>ReadDecimals</c> calls this
/// too.</summary>
    /// <param name="AEntry">Function name in the DLL. 0 with a DLL lacking this function.</param>
    class procedure ReadRoundedDigits(const ADll, AEntry: string; AStatement: Pointer; AIndex: Integer; var AColumn: TResultColumn); static;

    /// <summary>
    ///   Decodes a single cell in the row fetch of server engines (PG/MySQL/ODBC/Oracle).
    ///   The caller passes (isNull, isBlob, blobPtr, blobSize, text) already read with the engine API — the
    ///   differences of the per-engine SCxx_BLOB constants are absorbed by the AIsBlob boolean.
    ///   Behavior: NULL → NULL_MARKER, BLOB → '(BLOB n)' cell + TSqlBlobData registered (Data copied only up to
    ///   BLOB_EAGER_LIMIT), otherwise → text.
    ///   The non-paging path fills ASourceTable/ASourceColumn/ARowKey to enable lazy reading, and the paging
    ///   cursor path has no rowid metadata and leaves all three empty — the default is an empty string, so
    ///   paging callers just omit the arguments.
    /// </summary>
    /// <param name="AResult">
    ///   The result the cell belongs to — for adding to BlobList and reading Rows.Count (=row index)
    /// </param>
    /// <param name="ACell">
    ///   Cell string that receives the decoded result (var)
    /// </param>
    /// <param name="AColIndex">
    ///   Current column index
    /// </param>
    /// <param name="AIsNull">
    ///   Whether the cell is NULL
    /// </param>
    /// <param name="AIsBlob">
    ///   Whether the cell is of BLOB type (result of comparing with the engine's SCxx_BLOB)
    /// </param>
    /// <param name="ABlobPtr">
    ///   BLOB data pointer (when AIsBlob)
    /// </param>
    /// <param name="ABlobSize">
    ///   BLOB byte count (when AIsBlob)
    /// </param>
    /// <param name="ATextPtr">
    ///   Text pointer (when neither NULL nor BLOB)
    /// </param>
    /// <param name="ASourceTable">
    ///   Source table for lazy reading (omitted for paging)
    /// </param>
    /// <param name="ASourceColumn">
    ///   Source column for lazy reading (omitted for paging)
    /// </param>
    /// <param name="ARowKey">
    ///   Row key for lazy reading (omitted for paging)
    /// </param>
    class procedure DecodeCell(AResult: TQueryResult; var ACell: string;
      AColIndex: Integer; AIsNull, AIsBlob: Boolean;
      ABlobPtr: Pointer; ABlobSize: Integer; ATextPtr: PWideChar;
      const ASourceTable: string = ''; const ASourceColumn: string = '';
      const ARowKey: string = ''); static;

    /// <summary>
    ///   Binds a parameter array all at once with the engine bind API.
    ///   Extracted because the `case Kind of` dispatch of PG/MySQL/ODBC/Oracle is identical — each engine passes
    ///   5 callbacks wrapping SCxx_Bind*.
    ///   Kind mapping: pkNull→ABindNull, pkInteger/pkBoolean→ABindInt64(IntValue),
    ///   pkFloat→ABindFloat, pkBlob→(ABindBlob if there is BlobData, otherwise ABindNull),
    ///   pkDateTime/pkText→ABindText(Value). 1-based placeholder index.
    /// </summary>
    /// <param name="AParams">
    ///   Parameters to bind (array order = placeholder order)
    /// </param>
    /// <param name="ABindNull">
    ///   NULL binding callback — the argument is the 1-based index
    /// </param>
    /// <param name="ABindInt64">
    ///   Int64 binding callback
    /// </param>
    /// <param name="ABindFloat">
    ///   Double binding callback
    /// </param>
    /// <param name="ABindBlob">
    ///   BLOB binding callback — index + data
    /// </param>
    /// <param name="ABindText">
    ///   Text binding callback
    /// </param>
    class procedure BindParams(const AParams: TArray<TParamValue>;
      const ABindNull: TProc<Integer>;
      const ABindInt64: TProc<Integer, Int64>;
      const ABindFloat: TProc<Integer, Double>;
      const ABindDecimal: TProc<Integer, string>;
      const ABindBlob: TProc<Integer, TBytes>;
      const ABindText: TProc<Integer, string>); static;
  end;

/// <summary>Raises if the SAVEPOINT name is empty or has characters other than letters, digits and underscore;
/// if valid, returns the input as is.</summary>
function QuoteSavepointName(const AName: string): string;

/// <summary>Name by which this program can be recognized in the DB server's screens and logs,
/// <c>program/version@PC</c>. <c>program@PC</c> if there is no version information.</summary>
function DefaultClientName: string;
/// <summary>Appends <c>application_name</c> to the connection address. Even if already there, the later one wins.
/// Cut at 128 characters if long.</summary>
function UriWithClientName(const AURI, AName: string): string;
/// <summary>If the address has no <c>application_name</c>, appends <see cref="DefaultClientName"/>. If it has one,
/// returns it as is.</summary>
function UriWithDefaultClientName(const AURI: string; APostgreSQL: Boolean = False): string;
/// <summary>
///   Text to use as PostgreSQL's <c>application_name</c>. Non-ASCII characters are written as their UTF-8 bytes
///   like <c>\xed</c>, and it is cut at 63 bytes.
/// </summary>
/// <remarks>Servers before 16 turn all such characters into <c>?</c> so names cannot be told apart. It is the same
/// form the server writes from 16 on.</remarks>
function PgClientName(const AName: string): string;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Math,
  System.Lang,
  System.Log,
  System.Utils,
  System.Internal.OsApi,
  Data.DB,
  Data.Sql.BlobLazy;
{$ENDREGION}

{$REGION 'client name'}
const
  ClientNameOption = 'application_name';

function DefaultClientName: string;
begin
  var Path := ParamStr(0);
  Result := ChangeFileExt(ExtractFileName(Path), '');
  var Major, Minor, Release, Build: Word;
  if OsFileVersion(Path, Major, Minor, Release, Build) then
    Result := Result + Format('/%d.%d.%d', [Major, Minor, Release]);
  var Computer := OsComputerName;
  if Computer <> '' then
    Result := Result + '@' + Computer;
end;

{ where the options of an address start: after its first '?' behind the host; 0 without one }
function OptionsStart(const AURI: string): Integer;
begin
  Result := 0;
  var Scheme := Pos('://', AURI);
  if Scheme = 0 then
    Exit;
  var Slash := Pos('/', AURI, Scheme + 3);
  if Slash = 0 then
    Exit;
  Result := Pos('?', AURI, Slash);
  if Result > 0 then
    Inc(Result);
end;

function UriWithClientName(const AURI, AName: string): string;
begin
  var Name := '';
  for var Each in Copy(AName, 1, 128) do
    Name := Name + (if Each < ' ' then ' ' else Each);
  { not half a character }
  if (Name <> '') and (Name[Length(Name)] >= #$D800) and (Name[Length(Name)] <= #$DBFF) then
    SetLength(Name, Length(Name) - 1);

  var Value := '';
  for var Each in TEncoding.UTF8.GetBytes(Name) do
    Value := Value + (if AnsiChar(Each) in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'] then Char(Each) else '%' + IntToHex(Each, 2));

  var Scheme := Pos('://', AURI);
  if (Scheme = 0) or (Value = '') then
    Exit(AURI);
  var Joint := if OptionsStart(AURI) > 0 then '&' else if Pos('/', AURI, Scheme + 3) > 0 then '?' else '/?';
  Result := AURI + Joint + ClientNameOption + '=' + Value;
end;

function UriWithDefaultClientName(const AURI: string; APostgreSQL: Boolean): string;
begin
  var Start := OptionsStart(AURI);
  if Start > 0 then
    for var Each in Copy(AURI, Start, MaxInt).Split(['&']) do
      if SameText(Each.Split(['='])[0], ClientNameOption) then
        Exit(AURI);
  { what libpq itself goes by when the address has no name }
  if APostgreSQL and (GetEnvironmentVariable('PGAPPNAME') <> '') then
    Exit(AURI);
  Result := UriWithClientName(AURI, if APostgreSQL then PgClientName(DefaultClientName) else DefaultClientName);
end;

function PgClientName(const AName: string): string;
begin
  Result := '';
  for var Each in TEncoding.UTF8.GetBytes(AName) do
  begin
    var Shown := if (Each >= 32) and (Each < 127) then string(Char(Each)) else '\x' + LowerCase(IntToHex(Each, 2));
    if Length(Result) + Length(Shown) > 63 then
      Break;
    Result := Result + Shown;
  end;
end;
{$ENDREGION}

{$REGION 'TConnectionCommon'}
class procedure TConnectionCommon.QueryFailed(const AMessage, ASQL: string);
begin
  raise EDatabaseError.Create(AMessage + ' (' + ASQL + ')');
end;

class procedure TConnectionCommon.CheckBlobRow(AResult: TQueryResult; const ARowKey, ASQL: string);
begin
  if not AResult.Success then
    QueryFailed(AResult.ErrorMessage, ASQL);
  if AResult.RowCount <> 1 then
    raise EDatabaseError.Create(SRes(@SBlobRowGone, [ARowKey]));
end;

class procedure TConnectionCommon.CheckBlobPart(AReceived, ATotal, AOffset, ASize: Int64; const ARowKey: string);
begin
  var Wanted := Max(Int64(0), ATotal - AOffset);
  if ASize >= 0 then
    Wanted := Min(Wanted, ASize);
  if AReceived <> Wanted then
    raise EDatabaseError.Create(SRes(@SBlobPartWrong, [Wanted, AReceived, ARowKey]));
end;

class procedure TConnectionCommon.NotBlobColumn(const AColumn: string);
begin
  raise EDatabaseError.Create(SRes(@SNotBlobColumn, [AColumn]));
end;

class function TConnectionCommon.PartOfBlob(AResult: TQueryResult; const AColumn, ARowKey, ASQL: string; AOffset, ASize: Int64;
  AIsBlob: Boolean): TBytes;
begin
  CheckBlobRow(AResult, ARowKey, ASQL);
  if not AIsBlob then
    NotBlobColumn(AColumn);
  Result := nil;
  if AResult.Rows[0][1] = NULL_MARKER then
    Exit;

  if AResult.BlobList.Count > 0 then
    Result := AResult.BlobList[0].Data;
  CheckBlobPart(Length(Result), StrToInt64(AResult.Rows[0][1]), AOffset, ASize, ARowKey);
end;

class procedure TConnectionCommon.UnknownRowKey(const ARowKey: string);
begin
  raise EDatabaseError.Create(SRes(@SUnknownRowKey, [ARowKey]));
end;

class function TConnectionCommon.TryQueryStr(const AConn: IDatabaseConnection; const ASQL: string; out AValue: string): Boolean;
begin
  AValue := '';
  try
    AValue := AConn.QueryStr(ASQL);
    Result := True;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(E.Message, 'DB');
      Result := False;
    end;
  end;
end;

class function TConnectionCommon.QueryMultiResult(const AConn: IDatabaseConnection; const ASQL: string): TArray<TQueryResult>;
begin
  var LResults := TList<TQueryResult>.Create;
  try
    try
      var LStmts := SplitSQLStatements(ASQL);

      for var I := 0 to High(LStmts) do
      begin
        var LLine := LStmts[I];
        if LLine = '' then
          Continue;

        var LResult := AConn.QueryResult(LLine);
        LResults.Add(LResult);

        if not LResult.Success then
          Break;
      end;

      Result := LResults.ToArray;
    except
      { QueryResult 가 예외를 던지면 호출자는 결과 배열을 받지 못한다 —
        이미 누적된 결과 객체를 해제 후 재전파해 누수를 막는다. }
      for var R in LResults do
        R.Free;
      raise;
    end;
  finally
    LResults.Free;
  end;
end;

class function TConnectionCommon.ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>): string;
begin
  Result := ReplaceNamedParams(ASQL, AParams,
    function(AIdx: Integer): string
    begin
      Result := '?';
    end
  );
end;

class function TConnectionCommon.ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>; out AOrdered: TArray<TParamValue>;
  ABracketNames: Boolean): string;
var
  LOrdered: TList<TParamValue>;
begin
  LOrdered := TList<TParamValue>.Create;
  try
    Result := ReplaceNamedParams(ASQL, AParams,
      function(AIdx: Integer): string
      begin
        { AIdx 는 매칭된 AParams 의 1-base 인덱스 — `?` 출현마다 그 값을
          순서대로 누적. 미사용 파라미터는 누락, 중복 사용은 중복 추가된다. }
        LOrdered.Add(AParams[AIdx - 1]);
        Result := '?';
      end, ABracketNames);
    AOrdered := LOrdered.ToArray;
  finally
    LOrdered.Free;
  end;
end;

class function TConnectionCommon.ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>; const APlaceholder: TFunc<Integer, string>;
  ABracketNames: Boolean): string;
var
  LSB: TStringBuilder;
  LLen, I, J, K: Integer;
  LCh, LQuote: Char;
  LName: string;
  LFoundIdx: Integer;
begin
  LSB := TStringBuilder.Create(Length(ASQL));
  try
    I := 1;
    LLen := Length(ASQL);
    while I <= LLen do
    begin
      LCh := ASQL[I];

      { 라인 주석 -- ... 줄끝 }
      if (LCh = '-') and (I + 1 <= LLen) and (ASQL[I + 1] = '-') then
      begin
        while (I <= LLen) and (ASQL[I] <> #10) and (ASQL[I] <> #13) do
        begin
          LSB.Append(ASQL[I]);
          Inc(I);
        end;
        Continue;
      end;

      { 블록 주석 /* ... */ }
      if (LCh = '/') and (I + 1 <= LLen) and (ASQL[I + 1] = '*') then
      begin
        LSB.Append(LCh); Inc(I);
        LSB.Append(ASQL[I]); Inc(I);
        while I <= LLen do
        begin
          if (ASQL[I] = '*') and (I + 1 <= LLen) and (ASQL[I + 1] = '/') then
          begin
            LSB.Append('*/');
            Inc(I, 2);
            Break;
          end;
          LSB.Append(ASQL[I]);
          Inc(I);
        end;
        Continue;
      end;

      { 문자열 리터럴 ' 또는 ", 이름 ` 또는 [ — 닫힘 따옴표까지 그대로 }
      if (LCh = '''') or (LCh = '"') or (LCh = '`') or (ABracketNames and (LCh = '[')) then
      begin
        LQuote := if LCh = '[' then ']' else LCh;
        LSB.Append(LCh); Inc(I);
        while I <= LLen do
        begin
          LSB.Append(ASQL[I]);
          { '' 이중 따옴표는 escape — 그대로 두 글자 모두 통과 }
          if (ASQL[I] = LQuote) and (I + 1 <= LLen) and (ASQL[I + 1] = LQuote) then
          begin
            Inc(I);
            LSB.Append(ASQL[I]);
            Inc(I);
            Continue;
          end;

          if ASQL[I] = LQuote then
          begin
            Inc(I);
            Break;
          end;

          Inc(I);
        end;
        Continue;
      end;

      { :name 후보 — 직전 문자가 식별자/숫자/':' 면 스킵 (예: a:name 같은 시퀀스,
        PG 캐스트 x::text 의 두 번째 ':'). 직후가 영문/_ 면 파라미터로 인식. }
      if LCh = ':' then
      begin
        if ((I = 1) or not CharInSet(ASQL[I - 1], ['A'..'Z', 'a'..'z', '0'..'9', '_', ':']))
          and (I + 1 <= LLen) and CharInSet(ASQL[I + 1], ['A'..'Z', 'a'..'z', '_']) then
        begin
          J := I + 1;
          while (J <= LLen) and CharInSet(ASQL[J], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
            Inc(J);

          LName := Copy(ASQL, I + 1, J - I - 1);
          LFoundIdx := -1;
          for K := 0 to High(AParams) do
            if SameText(AParams[K].Name, LName) then
            begin
              LFoundIdx := K;
              Break;
            end;

          if LFoundIdx >= 0 then
          begin
            LSB.Append(APlaceholder(LFoundIdx + 1));
            I := J;
            Continue;
          end;
        end;
      end;

      LSB.Append(LCh);
      Inc(I);
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

class function TConnectionCommon.QuoteSavepointName(const AName: string): string;
begin
  if AName = '' then
    raise Exception.Create('Savepoint name cannot be empty');

  for var I := 1 to Length(AName) do
    if not CharInSet(AName[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      raise Exception.CreateFmt('Invalid savepoint name "%s" — only [A-Za-z0-9_] allowed', [AName]);

  Result := AName;
end;

function QuoteSavepointName(const AName: string): string;
begin
  Result := TConnectionCommon.QuoteSavepointName(AName);
end;

class procedure TConnectionCommon.ExecuteApart(const AConn: IDatabaseConnection; const ADialect: ISQLDialect;
  const ASQL: string; AInTransaction: Boolean);
begin
  if not AInTransaction or not SameText(ADialect.DialectName, 'postgresql') then
  begin
    AConn.Execute(ASQL);
    Exit;
  end;

  try
    AConn.Execute('SAVEPOINT lumi_apart; ' + ASQL + '; RELEASE SAVEPOINT lumi_apart');
  except
    try
      AConn.Execute('ROLLBACK TO SAVEPOINT lumi_apart; RELEASE SAVEPOINT lumi_apart');
    except
      { 의도적 무시 — 연결이 끊겼으면 여기서도 실패한다. 원래 오류를 알리고, 트랜잭션이 깨진 채면 Commit 이 예외를 낸다. }
    end;

    raise;
  end;
end;

{$IFNDEF MSWINDOWS}
function dlopen(AName: PAnsiChar; AFlags: Integer): Pointer; cdecl; external 'c';
function dlsym(AModule: Pointer; AName: PAnsiChar): Pointer; cdecl; external 'c';
function dlclose(AModule: Pointer): Integer; cdecl; external 'c';
{$ENDIF}

{ a function of a driver's library, which is loaded by now; nil when an older one does not have it }
function DriverEntry(const ADll, AEntry: string): Pointer;
{$IFDEF MSWINDOWS}
begin
  Result := GetProcAddress(GetModuleHandle(PChar(ADll)), PAnsiChar(AnsiString(AEntry)));
end;
{$ELSE}
const
  RTLD_LAZY = 1;
  RTLD_NOLOAD = 4;
begin
  Result := nil;
  { counted once more each time, and given back at once: the library stays loaded for its delayed imports }
  var Module := dlopen(PAnsiChar(UTF8Encode(ADll)), RTLD_LAZY or RTLD_NOLOAD);
  if Module = nil then
    Exit;
  Result := dlsym(Module, PAnsiChar(UTF8Encode(AEntry)));
  dlclose(Module);
end;
{$ENDIF}

class procedure TConnectionCommon.ReadDecimals(const ADll, AEntry: string; AStatement: Pointer; AIndex: Integer;
  var AColumn: TResultColumn);
type
  TColumnDecimals = function(AStatement: Pointer; AIndex: Integer): Integer; stdcall;
var
  Count: Integer;
  Ask: TColumnDecimals;
begin
  @Ask := DriverEntry(ADll, AEntry);
  Count := if Assigned(Ask) then Ask(AStatement, AIndex) else -1;
  AColumn.HasDecimals := Count >= 0;
  AColumn.Decimals := Count;
  ReadRoundedDigits(ADll, AEntry.Replace('ColumnDecimals', 'ColumnRoundedDigits'), AStatement, AIndex, AColumn);
end;

class procedure TConnectionCommon.ReadRoundedDigits(const ADll, AEntry: string; AStatement: Pointer; AIndex: Integer;
  var AColumn: TResultColumn);
type
  TRoundedDigits = function(AStatement: Pointer; AIndex: Integer): Integer; stdcall;
var
  Ask: TRoundedDigits;
begin
  @Ask := DriverEntry(ADll, AEntry);
  AColumn.RoundedDigits := if Assigned(Ask) then Ask(AStatement, AIndex) else 0;
  @Ask := DriverEntry(ADll, AEntry.Replace('ColumnRoundedDigits', 'ColumnPrecision'));
  AColumn.Precision := if Assigned(Ask) then Ask(AStatement, AIndex) else 0;
end;

class function TConnectionCommon.IsDDLStatement(const ASQL: string): Boolean;
const
  CDDLKeywords: array[0..4] of string =
    ('CREATE', 'DROP', 'ALTER', 'RENAME', 'TRUNCATE');
var
  I, LLen: Integer;
  LCh: Char;
  LToken: string;
  LK: string;
begin
  Result := False;

  LLen := Length(ASQL);
  I := 1;
  { 선행 공백/주석/문자열 리터럴 스킵 후 첫 식별자 토큰 추출. }
  while I <= LLen do
  begin
    LCh := ASQL[I];
    if CharInSet(LCh, [#9, #10, #13, ' ']) then
    begin
      Inc(I);
      Continue;
    end;

    { 라인 주석 }
    if (LCh = '-') and (I + 1 <= LLen) and (ASQL[I + 1] = '-') then
    begin
      while (I <= LLen) and (ASQL[I] <> #10) and (ASQL[I] <> #13) do
      begin
        Inc(I);
      end;

      Continue;
    end;

    { 블록 주석 }
    if (LCh = '/') and (I + 1 <= LLen) and (ASQL[I + 1] = '*') then
    begin
      Inc(I, 2);
      while I <= LLen do
      begin
        if (ASQL[I] = '*') and (I + 1 <= LLen) and (ASQL[I + 1] = '/') then
        begin
          Inc(I, 2);
          Break;
        end;
        Inc(I);
      end;
      Continue;
    end;

    { 문자열 — DDL 시작 토큰일 수 없음, 즉시 False }
    if (LCh = '''') or (LCh = '"') then
      Exit(False);
    Break;
  end;

  if I > LLen then
    Exit;

  { 식별자 토큰 추출 }
  LToken := '';
  while (I <= LLen) and CharInSet(ASQL[I], ['A'..'Z', 'a'..'z']) do
  begin
    LToken := LToken + ASQL[I];
    Inc(I);
  end;

  if LToken = '' then
    Exit;

  for LK in CDDLKeywords do
    if SameText(LToken, LK) then
      Exit(True);
  { COMMENT ON, GRANT/REVOKE 도 스키마 변경으로 분류. }
  Result := SameText(LToken, 'COMMENT') or SameText(LToken, 'GRANT') or
            SameText(LToken, 'REVOKE');
end;

class procedure TConnectionCommon.DecodeCell(AResult: TQueryResult;
  var ACell: string; AColIndex: Integer; AIsNull, AIsBlob: Boolean;
  ABlobPtr: Pointer; ABlobSize: Integer; ATextPtr: PWideChar;
  const ASourceTable, ASourceColumn, ARowKey: string);
var
  LBlob: TSqlBlobData;
begin
  if AIsNull then
  begin
    ACell := NULL_MARKER;
    Exit;
  end;

  if AIsBlob then
  begin
    if (ABlobPtr <> nil) and (ABlobSize > 0) then
    begin
      ACell := Format('(BLOB %s)', [FormatHumanBytes(ABlobSize)]);
      LBlob := Default(TSqlBlobData);
      LBlob.Row := AResult.Rows.Count;
      LBlob.Col := AColIndex;
      LBlob.Size := ABlobSize;
      LBlob.SourceTable := ASourceTable;
      LBlob.SourceColumn := ASourceColumn;
      LBlob.RowKey := ARowKey;
      if KeepsBlobBytes(ABlobSize) then
      begin
        SetLength(LBlob.Data, ABlobSize);
        Move(ABlobPtr^, LBlob.Data[0], ABlobSize);
      end;
      { 임계값 초과 — Data 빈 채로. 페이징 커서엔 rowid 메타가 없어 lazy 조회는
        불가하지만, 무제한 Move 로 인한 OOM/크래시를 차단한다. }
      AResult.BlobList.Add(LBlob);
    end
    else
      ACell := '(BLOB)';
    Exit;
  end;

  { 일반 텍스트 셀. }
  if ATextPtr <> nil then
    ACell := ATextPtr
  else
    ACell := '';
end;

class procedure TConnectionCommon.BindParams(
  const AParams: TArray<TParamValue>;
  const ABindNull: TProc<Integer>;
  const ABindInt64: TProc<Integer, Int64>;
  const ABindFloat: TProc<Integer, Double>;
  const ABindDecimal: TProc<Integer, string>;
  const ABindBlob: TProc<Integer, TBytes>;
  const ABindText: TProc<Integer, string>);
begin
  { Kind 별 디스패치 — 1-base placeholder 인덱스. }
  for var I := 0 to High(AParams) do
  begin
    case AParams[I].Kind of
      pkNull:
        ABindNull(I + 1);
      pkInteger, pkBoolean:
        ABindInt64(I + 1, AParams[I].IntValue);
      pkFloat:
        // 십진수(Currency·BCD)는 Double 을 거치지 않고 글자 그대로 — 드라이버가 서버의 십진 타입으로 묶는다
        if AParams[I].IsDecimal then
          ABindDecimal(I + 1, AParams[I].Value)
        else
          ABindFloat(I + 1, AParams[I].FloatValue);
      pkBlob:
        if Length(AParams[I].BlobData) > 0 then
          ABindBlob(I + 1, AParams[I].BlobData)
        else
          ABindNull(I + 1);
      pkDateTime, pkText:
        ABindText(I + 1, AParams[I].Value);
    end;
  end;
end;

{$ENDREGION}

var
  ConnectionCommonTexts: array[0..4] of TResStringItem;

initialization
  ConnectionCommonTexts[0].Res := @SQueryNotConnected; ConnectionCommonTexts[0].Name := 'SQueryNotConnected';
  ConnectionCommonTexts[1].Res := @SUnknownRowKey; ConnectionCommonTexts[1].Name := 'SUnknownRowKey';
  ConnectionCommonTexts[2].Res := @SBlobRowGone; ConnectionCommonTexts[2].Name := 'SBlobRowGone';
  ConnectionCommonTexts[3].Res := @SBlobPartWrong; ConnectionCommonTexts[3].Name := 'SBlobPartWrong';
  ConnectionCommonTexts[4].Res := @SNotBlobColumn; ConnectionCommonTexts[4].Name := 'SNotBlobColumn';
  RegisterLangStrings('Data.Sql.Connection.Common', ConnectionCommonTexts);

finalization
  UnregisterLangStrings(ConnectionCommonTexts);

end.
