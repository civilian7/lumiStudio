/// <summary>
///   IDatabaseConnection 구현체 공통 헬퍼.
///   4개 DB Connection(MySQL/PostgreSQL/Oracle/ODBC) 에서 동일한 패턴으로
///   반복되던 로직을 추출. 각 Connection 은 이 헬퍼를 호출하여 중복 제거.
///   (SQLite 는 ExecuteMulti 전용 유틸을 사용하므로 제외.)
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
  /// <summary>DB 연결 구현체에서 공통으로 쓰는 다중 SQL 실행, 파라미터 치환·바인딩, SAVEPOINT 이름 검증, DDL 판별, 결과 셀 디코딩을 제공한다.</summary>
  TConnectionCommon = class
  public
    /// <summary>
    ///   세미콜론 분리 다중 SQL을 순차 실행하여 결과 배열 반환.
    ///   실패 시 중단. AConnection 의 QueryResult 를 내부에서 호출.
    /// </summary>
    class function QueryMultiResult(const AConn: IDatabaseConnection; const ASQL: string): TArray<TQueryResult>; static;

    /// <summary>
    ///   :name → ? 치환. 단순 string.Replace 와 달리 식별자 경계를 인식하므로
    ///   'http://example.com:name' 같은 SQL 리터럴 안의 :name 은 건드리지 않는다.
    ///   문자열 리터럴 (' 또는 ") 안은 스킵, 라인 주석/블록 주석도 스킵.
    /// </summary>
    class function ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>): string; overload; static;
    /// <summary>
    ///   위와 동일하나 placeholder 가 ParamIndex(1-base) 에 따라 동적.
    ///   PG `$1`, Oracle `:1` 등.
    /// </summary>
    class function ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>; const APlaceholder: TFunc<Integer, string>;
      ABracketNames: Boolean = False): string; overload; static;
    /// <summary>
    ///   `?` positional placeholder 전용. `?` 는 인덱스가 없으므로 바인딩 순서가
    ///   SQL 출현 순서와 정확히 일치해야 한다. AOrdered 에 SQL 에 나타난 순서대로
    ///   (중복/미사용 반영) 파라미터를 채워 반환하므로, 호출 측은 AOrdered 를 1:1 바인딩한다.
    ///   ABracketNames 면 [ ] 를 SQL Server 의 이름으로 보고 건너뛴다(PostgreSQL 에서는 배열 첨자다).
    /// </summary>
    class function ReplaceNamedParams(const ASQL: string; const AParams: TArray<TParamValue>; out AOrdered: TArray<TParamValue>;
      ABracketNames: Boolean = False): string; overload; static;
    /// <summary>
    ///   SAVEPOINT 이름 안전 인용 — [A-Za-z0-9_] 만 허용. 다른 문자는 거부 (예외).
    ///   SAVEPOINT 표준 식별자는 dialect 별 예약어 회피를 위해 그대로 노출.
    /// </summary>
    class function QuoteSavepointName(const AName: string): string; static;
    /// <summary>값 하나를 묻는 문(QueryInt, QueryStr)이 실패했음을 알립니다.</summary>
    /// <remarks>전에는 0 이나 빈 문자열을 돌려줘, 표가 없거나 문법이 틀려도 <c>count(*)</c> 가 0 으로 보였습니다.</remarks>
    /// <exception cref="EDatabaseError">항상.</exception>
    class procedure QueryFailed(const AMessage, ASQL: string); static;
    /// <summary>
    ///   BLOB 을 다시 읽을 행의 식별 값(<c>TSqlBlobData.RowKey</c>)이 이 서버의 꼴이 아닐 때 예외를 냅니다. 아무 행도 찾지 않는
    ///   조건으로 바꿔 보내면 BLOB 이 비어 있는 것과 구별되지 않습니다.
    /// </summary>
    class procedure UnknownRowKey(const ARowKey: string); static;
    /// <summary>BLOB 을 다시 읽는 조회가 그 행 하나를 찾았는지 봅니다. 없어진 행은 BLOB 이 비어 있는 것과 다릅니다.</summary>
    /// <exception cref="EDatabaseError">조회가 실패했거나, 맞는 행이 하나가 아닐 때.</exception>
    class procedure CheckBlobRow(AResult: TQueryResult; const ARowKey, ASQL: string); static;
    /// <summary>
    ///   읽은 조각의 길이가 BLOB 의 크기와 맞는지 봅니다. 끝이 아닌데 비었거나 모자란 조각을 그대로 주면 받은 쪽은 그것을
    ///   끝으로 압니다.
    /// </summary>
    /// <param name="AReceived">받은 바이트 수.</param>
    /// <param name="ATotal">같은 문장에서 본 BLOB 의 크기.</param>
    /// <param name="ASize">청한 바이트 수. 음수면 끝까지.</param>
    /// <exception cref="EDatabaseError">길이가 다를 때.</exception>
    class procedure CheckBlobPart(AReceived, ATotal, AOffset, ASize: Int64; const ARowKey: string); static;
    /// <summary>BLOB 의 조각과 전체 크기를 두 열로 물은 조회에서 조각을 꺼냅니다. NULL 이면 nil.</summary>
    /// <param name="AIsBlob">그 열이 바이트의 열인지. 아니면 NULL 이어도 예외입니다.</param>
    /// <exception cref="EDatabaseError">
    ///   조회가 실패했거나, 행이 하나가 아니거나, BLOB 열이 아니거나, 조각의 길이가 크기와 맞지 않을 때.
    /// </exception>
    class function PartOfBlob(AResult: TQueryResult; const AColumn, ARowKey, ASQL: string; AOffset, ASize: Int64;
      AIsBlob: Boolean): TBytes; static;
    /// <summary>ReadBlobChunk 를 글이나 수의 열에 불렀음을 알립니다. 글은 바이트가 아니라 글자로 세어 나누므로 조각이 맞지 않습니다.</summary>
    /// <exception cref="EDatabaseError">항상.</exception>
    class procedure NotBlobColumn(const AColumn: string); static;
    /// <summary>실패해도 되는 물음의 답을 읽습니다. 실패는 로그에 적고 AValue 는 빈 문자열입니다.</summary>
    /// <param name="AValue">첫 행의 첫 열. 행이 없거나 NULL 이어도 빈 문자열이고, 이때 결과는 True 입니다.</param>
    /// <returns>문장이 성공했는지.</returns>
    /// <remarks>
    ///   서버 정보 화면처럼 한 칸이 비어도 되는 곳에만 씁니다. 나머지는 <c>QueryStr</c> 이 예외로 알립니다.
    ///   주의: 트랜잭션 안에서 쓰지 마세요. PostgreSQL 은 실패한 문장 하나가 트랜잭션을 깹니다.
    /// </remarks>
    class function TryQueryStr(const AConn: IDatabaseConnection; const ASQL: string; out AValue: string): Boolean; static;
    /// <summary>
    ///   실패해도 그 문장만 빠지고 트랜잭션의 나머지는 남게 실행한다. 실패를 삼키고 계속하는 코드에서 쓴다.
    ///   PostgreSQL 은 문장 하나의 실패가 트랜잭션 전체를 깨므로 저장점을 같은 왕복에 실어 보낸다.
    ///   나머지 서버는 실패한 문장만 스스로 빠진다(트랜잭션을 통째로 되돌린 경우는 Commit 이 예외로 알린다).
    /// </summary>
    /// <param name="AInTransaction">트랜잭션이 열려 있는지. False 면 그대로 실행한다.</param>
    /// <exception cref="Exception">문장이 실패하면 그 문장의 오류.</exception>
    class procedure ExecuteApart(const AConn: IDatabaseConnection; const ADialect: ISQLDialect; const ASQL: string;
      AInTransaction: Boolean); static;
    /// <summary>
    ///   SQL 본문이 DDL(스키마 변경) 인지 판정. 주석/문자열 리터럴 스킵 후
    ///   첫 토큰이 CREATE/DROP/ALTER/RENAME/TRUNCATE 면 True.
    /// </summary>
    class function IsDDLStatement(const ASQL: string): Boolean; static;
    /// <summary>결과 열의 <c>HasDecimals</c> 와 <c>Decimals</c> 를 드라이버 DLL 에 물어 채웁니다.</summary>
    /// <param name="AEntry">DLL 의 함수 이름. 이 함수가 없는 예전 DLL 이면 자리를 모르는 열로 둡니다.</param>
    class procedure ReadDecimals(const ADll, AEntry: string; AStatement: Pointer; AIndex: Integer; var AColumn: TResultColumn); static;
    /// <summary>결과 열의 <c>RoundedDigits</c> 와 <c>Precision</c> 을 채웁니다. <c>ReadDecimals</c> 는 이것도 부릅니다.</summary>
    /// <param name="AEntry">DLL 의 함수 이름. 이 함수가 없는 DLL 이면 0 입니다.</param>
    class procedure ReadRoundedDigits(const ADll, AEntry: string; AStatement: Pointer; AIndex: Integer; var AColumn: TResultColumn); static;

    /// <summary>
    ///   서버 엔진(PG/MySQL/ODBC/Oracle)의 행 페치에서 단일 셀을 디코딩합니다.
    ///   호출자는 이미 (isNull, isBlob, blobPtr, blobSize, text) 를 엔진 API 로
    ///   읽어 둔 상태로 넘긴다 — 엔진별 SCxx_BLOB 상수 차이는 AIsBlob 불리언으로 흡수.
    ///   동작: NULL → NULL_MARKER, BLOB → '(BLOB n)' 셀 + TSqlBlobData 등록
    ///   (BLOB_EAGER_LIMIT 이하만 Data 복사), 그 외 → 텍스트.
    ///   비페이징 경로는 ASourceTable/ASourceColumn/ARowKey 를 채워 lazy 조회를
    ///   가능하게 하고, 페이징 커서 경로는 rowid 메타가 없어 셋 다 비운다 — 기본값이
    ///   빈 문자열이라 페이징 호출자는 인자를 생략하면 된다.
    /// </summary>
    /// <param name="AResult">
    ///   셀이 속한 결과 — BlobList 추가와 Rows.Count(=행 인덱스) 참조
    /// </param>
    /// <param name="ACell">
    ///   디코딩 결과를 받을 셀 문자열 (var)
    /// </param>
    /// <param name="AColIndex">
    ///   현재 컬럼 인덱스
    /// </param>
    /// <param name="AIsNull">
    ///   셀이 NULL 인지
    /// </param>
    /// <param name="AIsBlob">
    ///   셀이 BLOB 타입인지 (엔진 SCxx_BLOB 비교 결과)
    /// </param>
    /// <param name="ABlobPtr">
    ///   BLOB 데이터 포인터 (AIsBlob 시)
    /// </param>
    /// <param name="ABlobSize">
    ///   BLOB 바이트 수 (AIsBlob 시)
    /// </param>
    /// <param name="ATextPtr">
    ///   텍스트 포인터 (NULL/BLOB 가 아닐 때)
    /// </param>
    /// <param name="ASourceTable">
    ///   lazy 조회용 원본 테이블 (페이징은 생략)
    /// </param>
    /// <param name="ASourceColumn">
    ///   lazy 조회용 원본 컬럼 (페이징은 생략)
    /// </param>
    /// <param name="ARowKey">
    ///   lazy 조회용 행 키 (페이징은 생략)
    /// </param>
    class procedure DecodeCell(AResult: TQueryResult; var ACell: string;
      AColIndex: Integer; AIsNull, AIsBlob: Boolean;
      ABlobPtr: Pointer; ABlobSize: Integer; ATextPtr: PWideChar;
      const ASourceTable: string = ''; const ASourceColumn: string = '';
      const ARowKey: string = ''); static;

    /// <summary>
    ///   파라미터 배열을 엔진 bind API 로 일괄 바인딩합니다.
    ///   PG/MySQL/ODBC/Oracle 의 `case Kind of` 디스패치가 동일하므로 추출 —
    ///   각 엔진은 SCxx_Bind* 를 감싼 5개 콜백을 넘긴다.
    ///   Kind 매핑: pkNull→ABindNull, pkInteger/pkBoolean→ABindInt64(IntValue),
    ///   pkFloat→ABindFloat, pkBlob→(BlobData 있으면 ABindBlob, 없으면 ABindNull),
    ///   pkDateTime/pkText→ABindText(Value). 1-base placeholder 인덱스.
    /// </summary>
    /// <param name="AParams">
    ///   바인딩할 파라미터 (배열 순서 = placeholder 순서)
    /// </param>
    /// <param name="ABindNull">
    ///   NULL 바인딩 콜백 — 인자는 1-base 인덱스
    /// </param>
    /// <param name="ABindInt64">
    ///   Int64 바인딩 콜백
    /// </param>
    /// <param name="ABindFloat">
    ///   Double 바인딩 콜백
    /// </param>
    /// <param name="ABindBlob">
    ///   BLOB 바인딩 콜백 — 인덱스 + 데이터
    /// </param>
    /// <param name="ABindText">
    ///   텍스트 바인딩 콜백
    /// </param>
    class procedure BindParams(const AParams: TArray<TParamValue>;
      const ABindNull: TProc<Integer>;
      const ABindInt64: TProc<Integer, Int64>;
      const ABindFloat: TProc<Integer, Double>;
      const ABindDecimal: TProc<Integer, string>;
      const ABindBlob: TProc<Integer, TBytes>;
      const ABindText: TProc<Integer, string>); static;
  end;

/// <summary>SAVEPOINT 이름이 비어 있거나 영문자, 숫자, 밑줄 이외의 문자가 있으면 예외를 발생시키고, 유효하면 입력을 그대로 반환한다.</summary>
function QuoteSavepointName(const AName: string): string;

/// <summary>이 프로그램을 DB 서버의 화면과 로그에서 알아볼 이름, <c>프로그램/버전@PC</c>. 버전 정보가 없으면 <c>프로그램@PC</c>.</summary>
function DefaultClientName: string;
/// <summary>접속 주소에 <c>application_name</c> 을 덧붙인다. 이미 있어도 뒤의 것이 이긴다. 길면 128자에서 자른다.</summary>
function UriWithClientName(const AURI, AName: string): string;
/// <summary>주소에 <c>application_name</c> 이 없으면 <see cref="DefaultClientName"/> 을 덧붙인다. 있으면 그대로 돌려준다.</summary>
function UriWithDefaultClientName(const AURI: string; APostgreSQL: Boolean = False): string;
/// <summary>
///   PostgreSQL 의 <c>application_name</c> 으로 쓸 글. ASCII 가 아닌 글자는 UTF-8 바이트를 <c>\xed</c> 처럼 적고 63바이트에서 자른다.
/// </summary>
/// <remarks>16 전의 서버는 그런 글자를 모두 <c>?</c> 로 바꿔 이름을 가릴 수 없다. 16부터 서버가 적는 모양과 같다.</remarks>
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
