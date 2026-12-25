/// <summary>
///   High-level Oracle wrapper. DLL 호출을 Delphi 타입으로 래핑합니다.
/// </summary>
unit Data.Sql.Oracle.Database;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Sql.Provider,
  System.Json,
  System.Utils,
  Data.Sql.SchemaCache,
  Data.Sql.Oracle.Api,
  Data.Sql.Oracle.Types;
{$ENDREGION}

type
  /// <summary>
  ///   High-level Oracle database wrapper
  /// </summary>
  TOracleDatabase = class
  private
    { 스키마 메타데이터 캐시 — DLL 호출 + JSON 파싱 중복 제거.
      DDL 실행/Close 시 InvalidateSchemaCache 로 전체 무효화된다.
      세대 카운터/락/딕셔너리 스캐폴딩은 TSchemaCache 로 추출됨. }
    FCache: TSchemaCache;
    FConnectionURI: string;
    FHandle: HOracleDB;
    { 명령 하나의 답을 기다리는 최대 시간(ms, 0 = 제한 없음). 다시 열어도 유지된다. }
    FCommandTimeoutMs: Integer;
    { Interrupt(타 스레드) 와 Close 가 FHandle 수명을 두고 경합하는 것을 직렬화.
      cross-thread 안전한 LumiOracle_Cancel 호출 중 Close 가 핸들을 free 하지 못하도록 보호. }
    FHandleLock: TObject;
    FMetaHandle: HOracleDB;
    FServerMajor: Integer;

    procedure ApplyCommandTimeout;
    function GetConnected: Boolean;
    function GetMetaHandle: HOracleDB;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   스키마 메타데이터 캐시를 전체 무효화합니다 (모든 테이블).
    ///   DDL 실행 후 / 연결 종료 시 / 명시적 새로고침 시 호출.
    /// </summary>
    procedure InvalidateSchemaCache;
    /// <summary>
    ///   특정 테이블의 스키마 메타데이터 캐시만 무효화합니다.
    ///   테이블 목록 캐시도 함께 무효화 (테이블 추가/삭제 가능성).
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    procedure InvalidateTableSchemaCache(const ATable: string);

    /// <summary>
    ///   Oracle 서버에 URI로 연결합니다.
    /// </summary>
    /// <param name="AURI">
    ///   oracle://user:password@host:port/service_name?sysdba=1 형식 URI
    /// </param>
    procedure Open(const AURI: string);

    /// <summary>
    ///   연결을 닫습니다.
    /// </summary>
    procedure Close;

    /// <summary>
    ///   SQL 실행 (SELECT 없는 DML/DDL)
    /// </summary>
    /// <param name="ASQL">
    ///   SQL 문
    /// </param>
    procedure Execute(const ASQL: string);

    /// <summary>
    ///   PL/SQL 블록 실행 (BEGIN...END;)
    /// </summary>
    /// <param name="ASQL">
    ///   PL/SQL 블록
    /// </param>
    procedure ExecuteBlock(const ASQL: string);

    /// <summary>
    ///   DBMS_OUTPUT 버퍼를 읽습니다.
    /// </summary>
    function ReadDbmsOutput: string;

    /// <summary>
    ///   마지막 에러 메시지
    /// </summary>
    function ErrorMessage: string;

    /// <summary>
    ///   테이블/뷰 목록 조회
    /// </summary>
    function GetTables: TArray<TNavTableInfo>;

    /// <summary>
    ///   테이블 컬럼 목록 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>;

    /// <summary>
    ///   테이블 인덱스 목록 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>;

    /// <summary>
    ///   테이블 외래 키 목록 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;

    /// <summary>
    ///   테이블 트리거 목록 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;

    /// <summary>
    ///   시퀀스 목록 조회
    /// </summary>
    function GetSequences: TArray<string>;

    /// <summary>
    ///   CREATE TABLE/VIEW SQL 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블/뷰명
    /// </param>
    function GetTableSQL(const ATable: string): string;

    /// <summary>
    ///   테이블 통합 상세 정보 조회
    /// </summary>
    /// <param name="ATable">
    ///   테이블명
    /// </param>
    function GetTableInfo(const ATable: string): TNavTableDetail;

    /// <summary>
    ///   실행 중인 쿼리를 중단합니다 (thread-safe).
    /// </summary>
    procedure Interrupt;
    /// <summary>
    ///   명령 하나의 답을 기다리는 최대 시간(ms)을 정합니다. 0 은 제한 없음(기본).
    ///   그 시간 동안 서버가 답하지 않으면 그 호출은 예외로 끝나고 연결은 망가진 것으로 표시됩니다(<see cref="Broken"/>).
    /// </summary>
    /// <param name="ATimeoutMs">
    ///   제한 시간(ms). 0 이하는 제한 없음
    /// </param>
    procedure SetCommandTimeout(ATimeoutMs: Integer);
    /// <summary>
    ///   답이 없어 버린 연결인지. True 면 닫는 것 말고는 쓸 수 없습니다(이후의 호출은 서버에 가지 않고 바로 실패).
    /// </summary>
    function Broken: Boolean;
    /// <summary>
    ///   <see cref="SetCommandTimeout"/> 으로 정한 제한 시간(ms). 0 은 제한 없음.
    /// </summary>
    property CommandTimeoutMs: Integer read FCommandTimeoutMs;

    /// <summary>주 Oracle 연결 핸들이 할당되어 있으면 True를 반환합니다.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>비밀번호를 제거하거나 마스킹한 표시용 Oracle 접속 URI를 반환합니다.</summary>
    property ConnectionURI: string read FConnectionURI;
    /// <summary>SQL 실행에 사용하는 주 Oracle 연결 핸들을 반환합니다. 연결을 열기 전과 닫은 후에는 nil입니다.</summary>
    property Handle: HOracleDB read FHandle;
    /// <summary>접속한 서버의 주 버전(11·12·19·23…). 접속 전이거나 배너를 못 읽었으면 0.</summary>
    /// <remarks>방언·메타 SQL 이 12c 이상 문법(FETCH FIRST·ORACLE_MAINTAINED 등)을 쓸지 고르는 데 쓴다.</remarks>
    property ServerMajor: Integer read FServerMajor;
    /// <summary>메타데이터 조회용 연결 핸들을 반환합니다. 별도 연결이 없으면 주 연결 핸들을 반환합니다.</summary>
    property MetaHandle: HOracleDB read GetMetaHandle;
    /// <summary>구 이름 — <see cref="MetaHandle"/> 를 쓰십시오(당분간 유지).</summary>
    /// <remarks>
    ///   주의: 두 번째 연결은 <b>메타데이터 조회 전용</b>인데 이름이 worker 라, 실제로 일을
    ///   하는 primary 와 주객이 뒤바뀌어 읽혔다. 바깥 코드가 깨지지 않도록 구 이름을
    ///   당분간 남겨 둔다.
    /// </remarks>
    property WorkerHandle: HOracleDB read GetMetaHandle;
  end;

implementation

{$REGION 'uses'}
uses
  System.RegularExpressions,
  Data.Sql.Connection.Common,
  Data.Sql.DialectVersion;
{$ENDREGION}

{ URI 의 password 부분을 마스킹한 안전 문자열을 반환한다.
  oracle://user:password@host... 형식에서 첫 '@' 앞 user:password 의 password 만 '***' 로 치환.
  password 가 없거나 '@' 가 없으면 원본 그대로 반환. 표시/로그용으로만 사용. }
function MaskOracleURIPassword(const AURI: string): string;
begin
  Result := AURI;

  var LSchemeEnd := 0;
  if AURI.StartsWith('oracle://', True) then
  begin
    LSchemeEnd := Length('oracle://');
  end;

  var LAtPos := AURI.IndexOf('@', LSchemeEnd);
  if LAtPos < 0 then
  begin
    Exit;
  end;

  { user:password 영역(스킴 이후 ~ '@' 직전)에서 password 구분자 ':' 탐색. }
  var LColonPos := AURI.IndexOf(':', LSchemeEnd);
  if (LColonPos < 0) or (LColonPos >= LAtPos) then
  begin
    Exit;
  end;

  { IndexOf 는 0-based, Substring 도 0-based — [0..LColonPos] 유지 + '***' + ['@'..] }
  Result := AURI.Substring(0, LColonPos + 1) + '***' + AURI.Substring(LAtPos);
end;

{$REGION 'TOracleDatabase'}

constructor TOracleDatabase.Create;
begin
  inherited;

  FHandle := nil;
  FMetaHandle := nil;
  FHandleLock := TObject.Create;
  FCache := TSchemaCache.Create;
end;

// 배너의 주 버전 — 「Release 11.2.0.2.0」(11g·12c 는 Version 이 없다) · 「Version 19.3.0.0.0」.
//   주의: 첫 숫자만 보면 「11g」 의 11 처럼 맞기도 하지만, 26ai 배너는 「26ai … Release 23.26」 이라 26 을 잡는다.
function OracleMajorFromBanner(const ABanner: string): Integer;
begin
  Result := 0;
  var LMatch := TRegEx.Match(ABanner, '\b(?:Release|Version)\s+(\d+)\.', [roIgnoreCase]);
  if LMatch.Success then
  begin
    Result := StrToIntDef(LMatch.Groups[1].Value, 0);
  end;
end;

destructor TOracleDatabase.Destroy;
begin
  Close;
  FCache.Free;
  FHandleLock.Free;

  inherited;
end;

procedure TOracleDatabase.InvalidateSchemaCache;
begin
  FCache.InvalidateAll;
end;

procedure TOracleDatabase.InvalidateTableSchemaCache(const ATable: string);
begin
  FCache.InvalidateTable(ATable);
end;

function TOracleDatabase.GetConnected: Boolean;
begin
  Result := FHandle <> nil;
end;

function TOracleDatabase.GetMetaHandle: HOracleDB;
begin
  { 핸들 필드 read 를 Open(게시)/Close(nil 대입+native close) 와 직렬화.
    락 안에서 스냅샷만 읽고 즉시 반환 — 메타 조회 본문은 이 스냅샷으로 락 밖에서 수행. }
  TMonitor.Enter(FHandleLock);
  try
    if FMetaHandle <> nil then
    begin
      Result := FMetaHandle;
    end
    else
    begin
      Result := FHandle;
    end;
  finally
    TMonitor.Exit(FHandleLock);
  end;
end;

procedure TOracleDatabase.Open(const AURI: string);
var
  LRC: Integer;
  LMsg: string;
  LParams: TOracleConnectionParams;
  LHandle: HOracleDB;
  LMeta: HOracleDB;
begin
  Close;

  { 핸들은 로컬에 먼저 열고, 게시(FHandle/FMetaHandle 대입)는 락 안에서 한 번에 수행.
    native open 자체는 시간이 걸릴 수 있어 락 밖에서 — 게시만 짧게 직렬화. }
  LHandle := nil;
  LMeta := nil;

  LRC := LumiOracle_Open(PWideChar(AURI), LHandle);
  if LRC <> LumiOracle_OK then
  begin
    LMsg := '';
    if LHandle <> nil then
    begin
      LMsg := LumiOracle_GetErrorMessage(LHandle);
      LumiOracle_Close(LHandle);
      LHandle := nil;
    end;

    if LMsg = '' then
    begin
      LMsg := 'Failed to connect to Oracle: ' + AURI;
    end;

    raise EOracleError.Create(LRC, LMsg);
  end;

  { 표시용 URI 저장 (password 제거) }
  if ParseOracleURI(AURI, LParams) then
  begin
    FConnectionURI := BuildOracleURI(LParams.Host, LParams.Port, LParams.User, LParams.ServiceName);
  end
  else
  begin
    { 파싱 실패 시에도 password 가 노출되지 않도록 마스킹한 URI 를 보관. }
    FConnectionURI := MaskOracleURIPassword(AURI);
  end;

  { Meta handle for metadata queries — failure is non-fatal }
  { 주의: 메타 연결은 URI 에 meta=1 일 때만 연다(DbUriWantsMeta) — 기본은 연결 하나다.
    없으면 메타데이터 조회가 주 연결로 간다(GetMetaHandle 폴백). }
  if DbUriWantsMeta(AURI) and (LumiOracle_Open(PWideChar(AURI), LMeta) <> LumiOracle_OK) then
  begin
    if LMeta <> nil then
    begin
      LumiOracle_Close(LMeta);
      LMeta := nil;
    end;

    ODS('[Oracle] Meta open failed: ' + MaskOracleURIPassword(AURI));
  end;

  { 핸들 게시 — read(GetMetaHandle)/Close(nil 대입+native close)/Interrupt 와 직렬화. }
  TMonitor.Enter(FHandleLock);
  try
    FHandle := LHandle;
    FMetaHandle := LMeta;
  finally
    TMonitor.Exit(FHandleLock);
  end;

  { 다시 여는 연결에도 앞서 정한 제한 시간을 건다. 걸지 못하면 연 것을 닫고 알린다. }
  if FCommandTimeoutMs > 0 then
  begin
    try
      ApplyCommandTimeout;
    except
      Close;
      raise;
    end;
  end;

  var LBanner := string(LumiOracle_ServerVersion(LHandle));
  FServerMajor := OracleMajorFromBanner(LBanner);

  { 최소 지원 버전 검증 — 등록된 콜백으로 토스트 (30일 throttle). }
  TDialectVersionPolicy.NotifyIfBelowMin('oracle', LBanner);
end;

procedure TOracleDatabase.Close;
var
  LHandle: HOracleDB;
  LMeta: HOracleDB;
begin
  { 연결 종료 — 캐시는 다음 연결과 무관하므로 전체 무효화. }
  InvalidateSchemaCache;

  { 핸들 read/write/native-close 를 한 락으로 직렬화 — Interrupt(타 스레드)/GetMetaHandle 와 경합 방지.
    락 안에서 핸들을 로컬로 떼어내고 즉시 nil 게시한 뒤 native close 도 락 안에서 호출
    → 취소(LumiOracle_Cancel) 진행 중 핸들이 free 되는 TOCTOU/UAF 방지. }
  TMonitor.Enter(FHandleLock);
  try
    LMeta := FMetaHandle;
    FMetaHandle := nil;
    if LMeta <> nil then
    begin
      LumiOracle_Close(LMeta);
    end;

    LHandle := FHandle;
    FHandle := nil;
    if LHandle <> nil then
    begin
      LumiOracle_Close(LHandle);
      FConnectionURI := '';
    end;

    FServerMajor := 0;
  finally
    TMonitor.Exit(FHandleLock);
  end;
end;

procedure TOracleDatabase.Execute(const ASQL: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise EOracleError.Create(LumiOracle_MISUSE, 'Database not connected');

  LRC := LumiOracle_Execute(FHandle, PWideChar(ASQL));
  if LRC <> LumiOracle_OK then
    raise EOracleError.Create(LRC, LumiOracle_GetErrorMessage(FHandle));

  { DDL 이면 스키마 캐시 무효화 — Connection 계층에서도 별도 검사한다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    InvalidateSchemaCache;
end;

procedure TOracleDatabase.ExecuteBlock(const ASQL: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise EOracleError.Create(LumiOracle_MISUSE, 'Database not connected');

  LRC := LumiOracle_ExecuteBlock(FHandle, PWideChar(ASQL));
  if LRC <> LumiOracle_OK then
    raise EOracleError.Create(LRC, LumiOracle_GetErrorMessage(FHandle));

  { PL/SQL 블록은 EXECUTE IMMEDIATE 등으로 임의의 DDL 을 수행할 수 있어
    내용을 토큰 검사로 판별할 수 없다 — 보수적으로 무조건 스키마 캐시 무효화. }
  InvalidateSchemaCache;
end;

function TOracleDatabase.ReadDbmsOutput: string;
var
  LBuf: TArray<WideChar>;
  LNeeded: Integer;
begin
  if FHandle = nil then
    Exit('');

  SetLength(LBuf, META_BUF_SIZE);
  LNeeded := LumiOracle_ReadDbmsOutput(FHandle, @LBuf[0], META_BUF_SIZE);

  if LNeeded >= META_BUF_SIZE then
  begin
    SetLength(LBuf, LNeeded + 1);
    LumiOracle_ReadDbmsOutput(FHandle, @LBuf[0], LNeeded + 1);
  end;

  { DLL 이 NUL 종단을 빠뜨려도 PChar 변환이 버퍼를 넘어 스캔하지 않도록 보장. }
  LBuf[High(LBuf)] := #0;
  Result := PChar(@LBuf[0]);
end;

function TOracleDatabase.ErrorMessage: string;
begin
  if FHandle = nil then
    Exit('');

  Result := LumiOracle_GetErrorMessage(FHandle);
end;

function TOracleDatabase.GetTables: TArray<TNavTableInfo>;
begin
  Result := nil;
  if FHandle = nil then
  begin
    Exit;
  end;

  Result := FCache.GetOrLoadTables(
    function(var AResult: TArray<TNavTableInfo>): Boolean
    begin
      Result := False;
      AResult := nil;
      try
        { Parse 결과를 base 변수로 받아 무조건 Free 보장 — 하드캐스트 누수 방지. }
        var LBase := TJsonBaseObject.Parse(CallMetaAPI(MetaHandle, @LumiOracle_GetTables));
        if LBase = nil then
        begin
          Exit;
        end;

        try
          if not (LBase is TJsonArray) then
          begin
            Exit;
          end;

          var LArr := TJsonArray(LBase);
          SetLength(AResult, LArr.Count);
          for var I := 0 to LArr.Count - 1 do
          begin
            var LObj := LArr.O[I];
            AResult[I].Name := LObj.S['name'];
            AResult[I].TableType := LObj.S['type'];
          end;

          { 정상 파싱 완료 — 캐시 적재 지시. }
          Result := True;
        finally
          LBase.Free;
        end;
      except
        on E: Exception do
          ODS('[Oracle] GetTables: %s', [E.Message]);
      end;
    end);
end;

function TOracleDatabase.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TArray<TNavColumnInfo>>(FCache.Columns,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavColumnInfo>): Boolean
    begin
      Result := False;
      AResult := nil;
      try
        { Parse 결과를 base 변수로 받아 무조건 Free 보장 — 하드캐스트 누수 방지. }
        var LBase := TJsonBaseObject.Parse(CallMetaAPI(MetaHandle, @LumiOracle_GetColumns, ATable));
        if LBase = nil then
        begin
          Exit;
        end;

        try
          if not (LBase is TJsonArray) then
          begin
            Exit;
          end;

          var LArr := TJsonArray(LBase);
          SetLength(AResult, LArr.Count);
          for var I := 0 to LArr.Count - 1 do
          begin
            var LObj := LArr.O[I];
            AResult[I].Name := LObj.S['name'];
            AResult[I].ColType := LObj.S['type'];
            AResult[I].NotNull := LObj.B['notnull'];
            AResult[I].PK := LObj.I['pk'];
            AResult[I].HasDefault := not LObj.IsNull('dflt_value');
            if AResult[I].HasDefault then
              AResult[I].DefaultValue := LObj.S['dflt_value'];
            AResult[I].AutoIncrement := LObj.B['auto_increment'];
            AResult[I].Generated := LObj.I['generated'];
          end;

          { 정상 파싱 완료 — 캐시 적재 지시. }
          Result := True;
        finally
          LBase.Free;
        end;
      except
        on E: Exception do
          ODS('[Oracle] GetColumns: %s', [E.Message]);
      end;
    end);
end;

function TOracleDatabase.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TArray<TNavIndexInfo>>(FCache.Indexes,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavIndexInfo>): Boolean
    begin
      Result := False;
      AResult := nil;
      try
        { Parse 결과를 base 변수로 받아 무조건 Free 보장 — 하드캐스트 누수 방지. }
        var LBase := TJsonBaseObject.Parse(
          CallMetaAPI(MetaHandle, @LumiOracle_GetIndexes, ATable));
        if LBase = nil then
        begin
          Exit;
        end;

        try
          if not (LBase is TJsonArray) then
          begin
            Exit;
          end;

          var LArr := TJsonArray(LBase);
          SetLength(AResult, LArr.Count);
          for var I := 0 to LArr.Count - 1 do
          begin
            var LObj := LArr.O[I];
            AResult[I].Name := LObj.S['name'];
            AResult[I].IsUnique := LObj.B['unique'];

            var LCols := LObj.A['columns'];
            if LCols = nil then
              Continue;

            SetLength(AResult[I].Columns, LCols.Count);
            for var J := 0 to LCols.Count - 1 do
              AResult[I].Columns[J] := LCols.S[J];
          end;

          { 정상 파싱 완료 — 캐시 적재 지시. }
          Result := True;
        finally
          LBase.Free;
        end;
      except
        on E: Exception do
          ODS('[Oracle] GetIndexes: %s', [E.Message]);
      end;
    end);
end;

function TOracleDatabase.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TArray<TNavForeignKeyInfo>>(FCache.ForeignKeys,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavForeignKeyInfo>): Boolean
    begin
      Result := False;
      AResult := nil;
      try
        { Parse 결과를 base 변수로 받아 무조건 Free 보장 — 하드캐스트 누수 방지. }
        var LBase := TJsonBaseObject.Parse(
          CallMetaAPI(MetaHandle, @LumiOracle_GetForeignKeys, ATable));
        if LBase = nil then
        begin
          Exit;
        end;

        try
          if not (LBase is TJsonArray) then
          begin
            Exit;
          end;

          var LArr := TJsonArray(LBase);
          SetLength(AResult, LArr.Count);
          for var I := 0 to LArr.Count - 1 do
          begin
            var LObj := LArr.O[I];
            AResult[I].FromColumn := LObj.S['from'];
            AResult[I].ToTable := LObj.S['table'];
            AResult[I].ToColumn := LObj.S['to'];
            AResult[I].OnUpdate := LObj.S['on_update'];
            AResult[I].OnDelete := LObj.S['on_delete'];
          end;

          { 정상 파싱 완료 — 캐시 적재 지시. }
          Result := True;
        finally
          LBase.Free;
        end;
      except
        on E: Exception do
          ODS('[Oracle] GetForeignKeys: %s', [E.Message]);
      end;
    end);
end;

function TOracleDatabase.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TArray<TNavTriggerInfo>>(FCache.Triggers,
    FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavTriggerInfo>): Boolean
    begin
      Result := False;
      AResult := nil;
      try
        { Parse 결과를 base 변수로 받아 무조건 Free 보장 — 하드캐스트 누수 방지. }
        var LBase := TJsonBaseObject.Parse(
          CallMetaAPI(MetaHandle, @LumiOracle_GetTriggers, ATable));
        if LBase = nil then
        begin
          Exit;
        end;

        try
          if not (LBase is TJsonArray) then
          begin
            Exit;
          end;

          var LArr := TJsonArray(LBase);
          SetLength(AResult, LArr.Count);
          for var I := 0 to LArr.Count - 1 do
          begin
            var LObj := LArr.O[I];
            AResult[I].Name := LObj.S['name'];
          end;

          { 정상 파싱 완료 — 캐시 적재 지시. }
          Result := True;
        finally
          LBase.Free;
        end;
      except
        on E: Exception do
          ODS('[Oracle] GetTriggers: %s', [E.Message]);
      end;
    end);
end;

function TOracleDatabase.GetSequences: TArray<string>;
begin
  Result := nil;
  if FHandle = nil then
    Exit;

  { 다른 메타데이터 getter 와 동일하게 예외를 삼켜 빈 배열을 반환한다.
    Parse 결과를 base 변수로 받아 무조건 Free 보장 — 하드캐스트 누수 방지. }
  try
    var LBase := TJsonBaseObject.Parse(CallMetaAPI(MetaHandle, @LumiOracle_GetSequences));
    if LBase = nil then
    begin
      Exit;
    end;

    try
      if not (LBase is TJsonArray) then
      begin
        Exit;
      end;

      var LArr := TJsonArray(LBase);
      SetLength(Result, LArr.Count);
      for var I := 0 to LArr.Count - 1 do
        Result[I] := LArr.S[I];
    finally
      LBase.Free;
    end;
  except
    on E: Exception do
      ODS('[Oracle] GetSequences: %s', [E.Message]);
  end;
end;

function TOracleDatabase.GetTableSQL(const ATable: string): string;
begin
  if FHandle = nil then
    Exit('');

  Result := CallMetaAPI(MetaHandle, @LumiOracle_GetTableSQL, ATable);
end;

function TOracleDatabase.GetTableInfo(const ATable: string): TNavTableDetail;
begin
  Result := Default(TNavTableDetail);
  if FHandle = nil then
    Exit;

  Result := FCache.GetOrLoad<TNavTableDetail>(FCache.TableInfo,
    FCache.KeyOf(ATable),
    function(var AResult: TNavTableDetail): Boolean
    begin
      Result := False;
      AResult := Default(TNavTableDetail);
      try
        var LJSON := CallMetaAPI(MetaHandle, @LumiOracle_GetTableInfo, ATable, META_BUF_LARGE);
        if LJSON = '' then
        begin
          Exit;
        end;

        { Parse 결과를 base 변수로 받아 무조건 Free 보장 — 하드캐스트 누수 방지. }
        var LBase := TJsonBaseObject.Parse(LJSON);
        if LBase = nil then
        begin
          Exit;
        end;

        try
          if not (LBase is TJsonObject) then
          begin
            Exit;
          end;

          var LRoot := TJsonObject(LBase);
          AResult.Name := LRoot.S['name'];
          AResult.WithoutRowId := False; { Oracle은 ROWID 있음 (내부 관리) }
          AResult.IsStrict := False;

          { Columns }
          var LCols := LRoot.A['columns'];
          if LCols <> nil then
          begin
            SetLength(AResult.Columns, LCols.Count);
            for var I := 0 to LCols.Count - 1 do
            begin
              var LObj := LCols.O[I];
              var LCol: TNavColumnDetail;
              LCol := Default(TNavColumnDetail);
              LCol.Cid := LObj.I['cid'];
              LCol.Name := LObj.S['name'];
              LCol.ColType := LObj.S['type'];
              LCol.PK := LObj.I['pk'];
              LCol.NotNull := LObj.B['notnull'];
              LCol.IsUnique := LObj.B['unique'];
              LCol.HasDefault := not LObj.IsNull('dflt_value');
              if LCol.HasDefault then
                LCol.DefaultValue := LObj.S['dflt_value'];
              LCol.FKTable := LObj.S['fk_table'];
              LCol.FKColumn := LObj.S['fk_column'];
              LCol.FKOnUpdate := LObj.S['fk_on_update'];
              LCol.FKOnDelete := LObj.S['fk_on_delete'];
              LCol.CheckExpr := LObj.S['check'];
              LCol.Collation := LObj.S['collate'];
              LCol.Generated := LObj.I['generated'];
              AResult.Columns[I] := LCol;
            end;
          end;

          { Table-level checks }
          var LChecks := LRoot.A['checks'];
          if (LChecks <> nil) and (LChecks.Count > 0) then
          begin
            SetLength(AResult.TableChecks, LChecks.Count);
            for var I := 0 to LChecks.Count - 1 do
              AResult.TableChecks[I] := LChecks.S[I];
          end;

          { 정상 파싱 완료 — 캐시 적재 지시. }
          Result := True;
        finally
          LBase.Free;
        end;
      except
        on E: Exception do
          ODS('[Oracle] GetTableInfo: %s', [E.Message]);
      end;
    end);
end;

procedure TOracleDatabase.ApplyCommandTimeout;
begin
  { 주의: 핸들은 이 객체를 쓰는 스레드만 바꾼다(Interrupt 는 읽기만) — 여기서는 락 없이 읽는다. }
  var LHandle := FHandle;
  if LHandle = nil then
    Exit;

  if LumiOracle_SetCommandTimeout(LHandle, FCommandTimeoutMs) <> LumiOracle_OK then
    raise EOracleError.Create(LumiOracle_ERROR, 'The command timeout could not be set: ' + string(LumiOracle_GetErrorMessage(LHandle)));

  var LMeta := FMetaHandle;
  if (LMeta <> nil) and (LMeta <> LHandle) then
    LumiOracle_SetCommandTimeout(LMeta, FCommandTimeoutMs);
end;

procedure TOracleDatabase.SetCommandTimeout(ATimeoutMs: Integer);
begin
  if ATimeoutMs < 0 then
    ATimeoutMs := 0;

  var LPrevious := FCommandTimeoutMs;
  FCommandTimeoutMs := ATimeoutMs;
  try
    ApplyCommandTimeout;
  except
    FCommandTimeoutMs := LPrevious;
    raise;
  end;
end;

function TOracleDatabase.Broken: Boolean;
begin
  var LHandle := FHandle;
  Result := (LHandle <> nil) and (LumiOracle_IsBroken(LHandle) <> 0);
end;

procedure TOracleDatabase.Interrupt;
begin
  { Close 와 직렬화 — nil 검사~LumiOracle_Cancel 사이에 핸들이 free 되는 TOCTOU/UAF 방지.
    LumiOracle_Cancel(OCIBreak) 은 cross-thread 안전하므로 락 보유 중 호출해도 무방. }
  TMonitor.Enter(FHandleLock);
  try
    if FHandle <> nil then
    begin
      LumiOracle_Cancel(FHandle);
    end;
  finally
    TMonitor.Exit(FHandleLock);
  end;
end;

{$ENDREGION}

end.
