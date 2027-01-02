/// <summary>
///   High-level SQLite3 wrapper. Wraps DLL calls with Delphi types and JSON parsing.
/// </summary>
unit Data.Sql.SQLite.Database;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Json,

  Data.Sql.SQLite.Api,
  Data.Sql.SQLite.Types;
{$ENDREGION}

type
  /// <summary>
  ///   High-level SQLite database wrapper
  /// </summary>
  TSQLiteDatabase = class
  private
    { Schema metadata cache — removes duplicate DLL calls + JSON parsing.
      Invalidated wholly by InvalidateSchemaCache on DDL execution/Close.
      Protected by FMetaCS (the same lock as metadata queries). }
    FCacheColumns: TDictionary<string, TColumnInfoArray>;
    FCacheForeignKeys: TDictionary<string, TForeignKeyInfoArray>;
    FCacheIndexes: TDictionary<string, TIndexInfoArray>;
    FCacheTableInfo: TDictionary<string, TTableDetail>;
    FCacheTables: TTableInfoArray;
    FCacheTablesValid: Boolean;
    FCacheTriggers: TDictionary<string, TTriggerInfoArray>;
    FFilePath: string;
    FHandle: HSQLiteDB;
    FMetaHandle: HSQLiteDB;
    FMetaCS: TCriticalSection;

    function GetConnected: Boolean;
    function GetMetaHandle: HSQLiteDB;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Invalidates the whole schema metadata cache (all tables).
    ///   Called after DDL execution / at connection end / on explicit refresh.
    /// </summary>
    procedure InvalidateSchemaCache;
    /// <summary>
    ///   Invalidates only the schema metadata cache of a particular table.
    ///   The table list cache is invalidated too (a table may have been added or deleted).
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    procedure InvalidateTableSchemaCache(const ATable: string);

    /// <summary>
    ///   Serializes access to the metadata handle — prevents corruption of lumisqlite.dll's internal stmt shared
    ///   state when metadata queries (GetTables/GetColumns etc.) are called from several threads at once.
    ///   One CS per Database instance.
    /// </summary>
    procedure LockMeta;
    /// <summary>Releases the lock acquired to serialize metadata access.</summary>
    procedure UnlockMeta;

    /// <summary>
    ///   Open a SQLite database file
    /// </summary>
    /// <param name="AFilePath">
    ///   Path to .db file
    /// </param>
    /// <param name="AFlags">
    ///   Open flags (LumiSqlite_OPEN_*)
    /// </param>
    /// <param name="AKey">
    ///   Passphrase of an encrypted file. A new or empty file is encrypted from its first byte.
    /// </param>
    /// <remarks>
    ///   Warning: with a key, <c>LumiSqlite_OPEN_WAL</c> is ignored. The <c>journal_mode</c> of an existing file
    ///   stays as is and a new file is
    ///   <c>delete</c>. If the file is not encrypted, an exception is raised and the file does not change.
    /// </remarks>
    procedure Open(const AFilePath: string; AFlags: Integer = LumiSqlite_OPEN_READWRITE or LumiSqlite_OPEN_CREATE or LumiSqlite_OPEN_WAL; const AKey: string = '');

    /// <summary>
    ///   Close the database connection
    /// </summary>
    procedure Close;

    /// <summary>
    ///   Execute SQL without result set (DML/DDL)
    /// </summary>
    /// <param name="ASQL">
    ///   SQL statement
    /// </param>
    procedure Execute(const ASQL: string);
    /// <summary>Runs every statement of a script in order and stops at the first that fails. SQLite itself finds where one
    /// ends: a <c>;</c> in a string, a comment or the body of a trigger ends nothing.</summary>
    /// <exception cref="ESQLiteError">A statement failed; the message has its number, from 1. Those before it stay done,
    /// unless the script has a transaction of its own.</exception>
    procedure ExecuteScript(const ASQL: string);

    /// <summary>
    ///   Number of rows changed by last DML
    /// </summary>
    function Changes: Integer;

    /// <summary>
    ///   Last INSERT rowid
    /// </summary>
    function LastInsertRowId: Int64;

    /// <summary>
    ///   Last error message from DLL
    /// </summary>
    function ErrorMessage: string;

    /// <summary>Starts an immediate write transaction on the primary connection with <c>BEGIN IMMEDIATE</c>.</summary>
    procedure BeginTransaction;
    /// <summary>Commits the current transaction of the primary connection.</summary>
    procedure Commit;
    /// <summary>Rolls back the changes made in the current transaction of the primary connection.</summary>
    procedure Rollback;
    /// <summary>Checks whether the primary connection is in autocommit mode.</summary>
    /// <remarks>Warning: returns True even if the connection is closed.</remarks>
    function IsAutoCommit: Boolean;

    /// <summary>
    ///   Get PRAGMA value as string
    /// </summary>
    /// <param name="AName">
    ///   PRAGMA name
    /// </param>
    /// <returns>
    ///   PRAGMA value
    /// </returns>
    function GetPragma(const AName: string): string;

    /// <summary>
    ///   Set PRAGMA value
    /// </summary>
    /// <param name="AName">
    ///   PRAGMA name
    /// </param>
    /// <param name="AValue">
    ///   PRAGMA value
    /// </param>
    procedure SetPragma(const AName, AValue: string);

    /// <summary>Returns the name of the current journal mode of the primary connection. An empty string if the
/// connection is closed.</summary>
    function GetJournalMode: string;
    /// <summary>Requests the primary connection to apply the given journal mode.</summary>
    /// <remarks>Warning: the existing mode may be kept even if the call succeeds. Check the applied mode with
    /// <see cref="GetJournalMode"/>.</remarks>
    procedure SetJournalMode(const AMode: string);

    /// <summary>
    ///   Get list of tables and views
    /// </summary>
    function GetTables: TTableInfoArray;

    /// <summary>
    ///   Get columns for a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetColumns(const ATable: string): TColumnInfoArray;

    /// <summary>
    ///   Get indexes for a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetIndexes(const ATable: string): TIndexInfoArray;

    /// <summary>
    ///   Get foreign keys for a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetForeignKeys(const ATable: string): TForeignKeyInfoArray;

    /// <summary>
    ///   Get triggers for a table
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    function GetTriggers(const ATable: string): TTriggerInfoArray;

    /// <summary>
    ///   Get database info (page size, file size, etc.)
    /// </summary>
    function GetDBInfo: TDBInfo;

    /// <summary>
    ///   Get CREATE TABLE/VIEW SQL
    /// </summary>
    /// <param name="ATable">
    ///   Table or view name
    /// </param>
    function GetTableSQL(const ATable: string): string;

    /// <summary>
    ///   Unified table detail information (structure, FK, Unique, Check, Collate, Generated)
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    /// <returns>
    ///   TTableDetail record
    /// </returns>
    function GetTableInfo(const ATable: string): TTableDetail;

    /// <summary>Rebuilds the database on the primary connection to reclaim unused space.</summary>
    procedure Vacuum;
    /// <summary>Collects table and index statistics used for query planning on the primary connection.</summary>
    procedure Analyze;
    /// <summary>Checks database integrity with the metadata query handle and returns the result as a string. An empty
/// string if the connection is closed.</summary>
    function IntegrityCheck: string;

    { ── Comment / Metadata ── }

    /// <summary>
    ///   Checks whether the _sc_metadata table exists.
    /// </summary>
    function CommentTableExists: Boolean;
    /// <summary>
    ///   Creates the _sc_metadata table.
    /// </summary>
    procedure CommentTableEnsure;
    /// <summary>
    ///   Sets a comment. Deletes it if AComment is an empty string.
    /// </summary>
    procedure SetComment(const AType, AName, ASubName, AComment: string);
    /// <summary>
    ///   Queries a comment.
    /// </summary>
    function GetComment(const AType, AName, ASubName: string): string;

    /// <summary>
    ///   Interrupt currently running query (thread-safe)
    /// </summary>
    procedure Interrupt;

    /// <summary>
    ///   Set encryption key. Must be called right after Open.
    /// </summary>
    /// <remarks>
    ///   Warning: cannot be used on a new file. <c>Open</c> without a key has already created a plain-text file,
    ///   so an exception is raised. Give the key with the <c>AKey</c> of <c>Open</c>.
    /// </remarks>
    /// <param name="AKey">
    ///   Passphrase
    /// </param>
    procedure SetKey(const AKey: string);

    /// <summary>
    ///   Change encryption key (re-encrypt entire database)
    /// </summary>
    /// <remarks>
    ///   Warning: only this connection's key changes. Other connections to the same file (including those in a
    ///   pool) keep the old key, and all their later statements fail with "file is not a database". Call it on a
    ///   connection opened alone, and reopen the others with the new password.
    ///   If another connection is using it or inside a transaction, an exception is raised and the file stays as
    ///   is.
    /// </remarks>
    /// <param name="ANewKey">
    ///   New passphrase. Empty string to decrypt.
    /// </param>
    procedure ReKey(const ANewKey: string);

    /// <summary>
    ///   One-shot backup to file. Blocks until complete.
    /// </summary>
    /// <remarks>
    ///   A backup of an encrypted DB is encrypted with the same password. It is written completely under a
    ///   temporary name and then renamed to the real name, so on failure the existing file stays as is. Even while
    ///   other connections are writing, it is the content at one point in time.
    /// </remarks>
    /// <param name="ADestPath">
    ///   Destination file path
    /// </param>
    procedure BackupToFile(const ADestPath: string);

    /// <summary>
    ///   Restore database from a backup file. Blocks until complete.
    /// </summary>
    /// <remarks>
    ///   Warning: only a backup with the same password can be restored into an encrypted DB. If the password
    ///   differs or the backup is unencrypted, an exception is raised and the DB
    ///   stays as is.
    /// </remarks>
    /// <param name="ASrcPath">
    ///   Source backup file path
    /// </param>
    procedure RestoreFromFile(const ASrcPath: string);

    /// <summary>
    ///   Run WAL checkpoint.
    /// </summary>
    /// <param name="AMode">
    ///   Checkpoint mode (LumiSqlite_CHECKPOINT_*)
    /// </param>
    procedure WalCheckpoint(AMode: Integer = LumiSqlite_CHECKPOINT_PASSIVE);

    /// <summary>
    ///   Get column metadata as JSON string.
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    /// <param name="AColumn">
    ///   Column name
    /// </param>
    /// <returns>
    ///   JSON: {"type","collation","notnull","pk","autoinc"}
    /// </returns>
    function GetColumnMetadata(const ATable, AColumn: string): string;

    /// <summary>
    ///   Open a BLOB for incremental I/O
    /// </summary>
    /// <param name="ATable">
    ///   Table name
    /// </param>
    /// <param name="AColumn">
    ///   Column name
    /// </param>
    /// <param name="ARowId">
    ///   Row ID
    /// </param>
    /// <param name="AWritable">
    ///   1 for read/write, 0 for read-only
    /// </param>
    /// <returns>
    ///   BLOB handle
    /// </returns>
    function BlobOpen(const ATable, AColumn: string; ARowId: Int64; AWritable: Integer): HSQLiteBlob;

    /// <summary>
    ///   Read from an open BLOB
    /// </summary>
    procedure BlobRead(ABlob: HSQLiteBlob; ABuf: Pointer; ASize, AOffset: Integer);

    /// <summary>
    ///   Write to an open BLOB
    /// </summary>
    procedure BlobWrite(ABlob: HSQLiteBlob; AData: Pointer; ASize, AOffset: Integer);

    /// <summary>
    ///   Close a BLOB handle
    /// </summary>
    procedure BlobClose(ABlob: HSQLiteBlob);

    /// <summary>
    ///   Get size of an open BLOB in bytes
    /// </summary>
    function BlobBytes(ABlob: HSQLiteBlob): Integer;

    /// <summary>
    ///   Move an open BLOB handle to a different row
    /// </summary>
    procedure BlobReopen(ABlob: HSQLiteBlob; ARowId: Int64);

    /// <summary>
    ///   Register a scalar user-defined function
    /// </summary>
    /// <param name="AName">
    ///   Function name
    /// </param>
    /// <param name="ANArgs">
    ///   Number of arguments (-1 for variadic)
    /// </param>
    /// <param name="AFunc">
    ///   Callback
    /// </param>
    /// <param name="AUserData">
    ///   User data passed to callback
    /// </param>
    procedure CreateScalarFunction(const AName: string; ANArgs: Integer;
      AFunc: TSQLiteScalarFunc; AUserData: Pointer = nil);

    /// <summary>
    ///   Register an aggregate user-defined function
    /// </summary>
    /// <param name="AName">
    ///   Function name
    /// </param>
    /// <param name="ANArgs">
    ///   Number of arguments (-1 for variadic)
    /// </param>
    /// <param name="AStep">
    ///   Step callback
    /// </param>
    /// <param name="AFinal">
    ///   Final callback
    /// </param>
    /// <param name="AUserData">
    ///   User data passed to callbacks
    /// </param>
    procedure CreateAggregateFunction(const AName: string; ANArgs: Integer;
      AStep: TSQLiteAggStepFunc; AFinal: TSQLiteAggFinalFunc; AUserData: Pointer = nil);

    /// <summary>
    ///   Delete a user-defined function
    /// </summary>
    /// <param name="AName">
    ///   Function name
    /// </param>
    /// <param name="ANArgs">
    ///   Number of arguments
    /// </param>
    procedure DeleteFunction(const AName: string; ANArgs: Integer);

    /// <summary>
    ///   Register a custom collation
    /// </summary>
    /// <param name="AName">
    ///   Collation name
    /// </param>
    /// <param name="AFunc">
    ///   Comparison callback
    /// </param>
    /// <param name="AUserData">
    ///   User data passed to callback
    /// </param>
    procedure CreateCollation(const AName: string; AFunc: TSQLiteCollationFunc; AUserData: Pointer = nil);

    /// <summary>
    ///   Set update hook callback
    /// </summary>
    procedure SetUpdateHook(ACb: TSQLiteUpdateCallback; AUserData: Pointer = nil);

    /// <summary>
    ///   Set commit hook callback
    /// </summary>
    procedure SetCommitHook(ACb: TSQLiteCommitCallback; AUserData: Pointer = nil);

    /// <summary>
    ///   Set rollback hook callback
    /// </summary>
    procedure SetRollbackHook(ACb: TSQLiteRollbackCallback; AUserData: Pointer = nil);

    /// <summary>
    ///   Serialize database to memory. Caller must free with LumiSqlite_Free.
    /// </summary>
    /// <param name="AOutSize">
    ///   Receives byte count
    /// </param>
    /// <returns>
    ///   Pointer to serialized data, or nil on failure
    /// </returns>
    function Serialize(out AOutSize: Int64): Pointer;

    /// <summary>
    ///   Deserialize (replace database content from memory buffer)
    /// </summary>
    /// <param name="AData">
    ///   Source data
    /// </param>
    /// <param name="ASize">
    ///   Byte count
    /// </param>
    procedure Deserialize(AData: Pointer; ASize: Int64);

    /// <summary>
    ///   Check if a database file is encrypted (without opening)
    /// </summary>
    /// <param name="AFilePath">
    ///   Path to .db file
    /// </param>
    /// <returns>
    ///   True if encrypted
    /// </returns>
    class function IsEncrypted(const AFilePath: string): Boolean; static;

    /// <summary>
    ///   Get available cipher names
    /// </summary>
    class function GetCipherNames: TArray<string>; static;

    /// <summary>Returns True if the primary connection handle is allocated.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>The database path passed when the connection was opened. An empty string if the connection is
/// closed.</summary>
    property FilePath: string read FFilePath;
    /// <summary>SQLite handle of the primary connection used for SQL execution. nil if the connection is
/// closed.</summary>
    property Handle: HSQLiteDB read FHandle;
    /// <summary>SQLite handle used for metadata queries. Returns the primary connection handle if there is no
/// separate connection.</summary>
    property MetaHandle: HSQLiteDB read GetMetaHandle;
    /// <summary>Old name — use <see cref="MetaHandle"/> (kept for the time being).</summary>
    /// <remarks>
    ///   Warning: the second connection is for metadata queries only but was named worker, so it read as if
    ///   it and the primary, which actually does the work, had swapped roles. The old name is kept for the time
    ///   being so outside code does not break.
    /// </remarks>
    property WorkerHandle: HSQLiteDB read GetMetaHandle;
  end;

type
  /// <summary>Hook called right after an SQLite DB connection — an extension point where the upper layer (app)
  /// registers user-defined SQL functions (e.g. ai_embed). The db layer does not depend on the app.</summary>
  TSQLiteDBPostOpenHook = procedure(ADatabase: TSQLiteDatabase);

var
  /// <summary>Called once right after connecting. The app sets it in initialization (no-op if not set).</summary>
  GSQLiteDBPostOpenHook: TSQLiteDBPostOpenHook = nil;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Connection.Common,
  Data.Sql.Provider,
  Data.Sql.DialectVersion,
  Data.Sql.Redact,
  System.Log,
  System.Utils;
{$ENDREGION}

{ TSQLiteDatabase }

{$REGION 'TSQLiteDatabase'}
constructor TSQLiteDatabase.Create;
begin
  inherited;

  FHandle := nil;
  FMetaHandle := nil;
  FMetaCS := TCriticalSection.Create;
  FCacheTables := nil;
  FCacheTablesValid := False;
  FCacheColumns := TDictionary<string, TColumnInfoArray>.Create;
  FCacheForeignKeys := TDictionary<string, TForeignKeyInfoArray>.Create;
  FCacheIndexes := TDictionary<string, TIndexInfoArray>.Create;
  FCacheTriggers := TDictionary<string, TTriggerInfoArray>.Create;
  FCacheTableInfo := TDictionary<string, TTableDetail>.Create;
end;

destructor TSQLiteDatabase.Destroy;
begin
  Close;
  FCacheColumns.Free;
  FCacheForeignKeys.Free;
  FCacheIndexes.Free;
  FCacheTriggers.Free;
  FCacheTableInfo.Free;
  FMetaCS.Free;

  inherited;
end;

procedure TSQLiteDatabase.InvalidateSchemaCache;
begin
  FMetaCS.Enter;
  try
    FCacheTables := nil;
    FCacheTablesValid := False;
    FCacheColumns.Clear;
    FCacheForeignKeys.Clear;
    FCacheIndexes.Clear;
    FCacheTriggers.Clear;
    FCacheTableInfo.Clear;
  finally
    FMetaCS.Leave;
  end;
end;

procedure TSQLiteDatabase.InvalidateTableSchemaCache(const ATable: string);
var
  LKey: string;
begin
  LKey := UpperCase(ATable);
  FMetaCS.Enter;
  try
    FCacheColumns.Remove(LKey);
    FCacheForeignKeys.Remove(LKey);
    FCacheIndexes.Remove(LKey);
    FCacheTriggers.Remove(LKey);
    FCacheTableInfo.Remove(LKey);
    { 테이블 목록은 단일 테이블 변경으로도 무효해질 수 있음 (RENAME 등). }
    FCacheTables := nil;
    FCacheTablesValid := False;
  finally
    FMetaCS.Leave;
  end;
end;

procedure TSQLiteDatabase.LockMeta;
begin
  FMetaCS.Enter;
end;

procedure TSQLiteDatabase.UnlockMeta;
begin
  FMetaCS.Leave;
end;

function TSQLiteDatabase.GetConnected: Boolean;
begin
  Result := FHandle <> nil;
end;

function TSQLiteDatabase.GetMetaHandle: HSQLiteDB;
begin
  if FMetaHandle <> nil then
    Result := FMetaHandle
  else
    Result := FHandle;
end;

procedure TSQLiteDatabase.Open(const AFilePath: string; AFlags: Integer; const AKey: string);
var
  LRC: Integer;
  LMsg: string;
begin
  Close;

  { nothing is written to the file before its key }
  if AKey <> '' then
    AFlags := AFlags or LumiSqlite_OPEN_KEY;

  LRC := LumiSqlite_Open(PWideChar(AFilePath), AFlags, FHandle);
  if LRC <> LumiSqlite_OK then
  begin
    LMsg := '';
    if FHandle <> nil then
    begin
      LMsg := LumiSqlite_GetErrorMessage(FHandle);
      LumiSqlite_Close(FHandle);
      FHandle := nil;
    end;

    { 주의: 경로에 열쇠가 붙어 있을 수 있다(file:…?key=…) — 가려서 넣는다. }
    if LRC = LumiSqlite_NOTADB then
      LMsg := 'file is not a database: the file is not encrypted, but a password was given'
    else
    if LMsg = '' then
      LMsg := 'Failed to open database: ' + RedactConnectionString(AFilePath)
    else
      LMsg := RedactConnectionError(LMsg, AFilePath);

    raise ESQLiteError.Create(LRC, LMsg);
  end;

  FFilePath := AFilePath;

  { 메타 핸들은 요청한 경우에만 연다.

    ⚠️ 기본은 연결 한 벌이다. worker 는 쿼리 브라우저(DataChat)처럼 UI 스레드와
       백그라운드 메타데이터 조회가 동시에 도는 앱에서만 필요하다. 일반 앱까지
       두 벌을 열면 암호화 DB 에서 두 연결의 키 적용이 엇갈려 재열기가 깨진다.
       worker 가 없으면 GetMetaHandle 이 primary 로 폴백하므로 기능은 그대로다. }
  if (AFlags and LumiSqlite_OPEN_META) = 0 then
  begin
    FMetaHandle := nil;
  end

  { 인메모리 DB(:memory:)는 LumiSqlite_Open 호출마다 독립된 DB 가 생성된다 —
    메타 핸들을 따로 열면 primary 와 다른 DB 가 되어 한 핸들에서 만든
    테이블이 다른 핸들에 보이지 않는다. worker 를 열지 않고 primary 로
    통일한다 (GetMetaHandle 가 FMetaHandle=nil 시 FHandle 로 폴백). }
  else
  if SameText(Trim(AFilePath), ':memory:') or AFilePath.ToLower.Contains('mode=memory') then
  begin
    FMetaHandle := nil;
  end

  { Meta handle for metadata queries — failure is non-fatal }
  else
  if LumiSqlite_Open(PWideChar(AFilePath), AFlags, FMetaHandle) <> LumiSqlite_OK then
  begin
    if FMetaHandle <> nil then
    begin
      LumiSqlite_Close(FMetaHandle);
      FMetaHandle := nil;
    end;

    { 메타 핸들 없음 → 메타데이터 조회가 primary 핸들로 폴백된다. 이 경우
      FMetaCS 가 UI 쿼리와의 stmt 경합을 막지 못하므로 진단 로그를 남긴다. }
    ODS('[SQLite] worker handle open failed — metadata falls back to primary handle');
  end;

  if AKey <> '' then
  begin
    try
      SetKey(AKey);
    except
      Close;
      raise;
    end;
  end;

  { 최소 지원 버전 검증 — 등록된 콜백으로 토스트 (30일 throttle).
    LumiSqlite_VersionString 은 래퍼 DLL 버전("1.0.0")이므로 SQLite 엔진 버전을
    반환하는 LumiSqlite_SQLiteVersionString 을 사용해야 한다 (그렇지 않으면 항상
    "1.0.0 < 최소 3.40.0" 로 오판해 매번 경고). }
  TDialectVersionPolicy.NotifyIfBelowMin('sqlite', string(LumiSqlite_SQLiteVersionString));

  { 초기화 완료 후 hook — 메타 핸들 open·키 적용·버전 검증까지 끝난 뒤에 호출한다.
    (primary open 직후에 부르면 메타 핸들이 아직 없어 반쪽 초기화 상태이고,
    암호화 DB 는 키 적용 전이라 hook 안의 SQL 함수 등록이 실패할 수 있다.)
    상위(app)가 사용자 정의 SQL 함수(ai_embed 등)를 primary 핸들에 등록한다.
    hook 예외가 Open 전체를 깨뜨리지 않도록 격리하고 로깅만 한다. }
  if Assigned(GSQLiteDBPostOpenHook) then
  begin
    try
      GSQLiteDBPostOpenHook(Self);
    except
      on E: Exception do
      begin
        TLog.Instance.Error(Format('post-open hook 실행 실패: %s: %s', [E.ClassName, E.Message]), 'SQLite');
      end;
    end;
  end;
end;

procedure TSQLiteDatabase.Close;
begin
  { 연결 종료 — 캐시는 다음 연결과 무관하므로 전체 무효화. }
  InvalidateSchemaCache;

  { 메타 핸들 파괴는 FMetaCS 안에서 직렬화해야 한다 — 메타 조회(GetTables 등)가
    다른 스레드(AI 스키마 빌드)에서 같은 락으로 MetaHandle 을 DLL 에 넘기므로,
    락 밖에서 닫으면 해제된 sqlite3* 접근(UAF). 락 안에서 nil 화하면 락을 잡은
    getter 가 진입 후 재검사에서 nil 을 보고 안전하게 빠진다. }
  FMetaCS.Enter;
  try
    if FMetaHandle <> nil then
    begin
      LumiSqlite_Close(FMetaHandle);
      FMetaHandle := nil;
    end;
  finally
    FMetaCS.Leave;
  end;

  { primary FHandle 은 단일 스레드 관례(Execute/Query 는 메인 스레드)로 보호된다.
    단, Interrupt(타 스레드 허용)와 Close 사이에는 좁은 경합 창이 존재한다 —
    상위 계층에서 Interrupt 완료 후 Close 순서를 보장해야 한다. }
  if FHandle <> nil then
  begin
    LumiSqlite_Close(FHandle);
    FHandle := nil;
    FFilePath := '';
  end;
end;

type
  TScriptFailure = record
    Statement: Integer;
    Code: Integer;
    Text: string;
  end;
  PScriptFailure = ^TScriptFailure;

function GoOnWithScript(AUserData: Pointer; AStmtIndex: Integer; AStmt: HSQLiteStmt; AChanges: Integer): Integer; stdcall;
begin
  Result := 0;
end;

function StopScript(AUserData: Pointer; AStmtIndex: Integer; AErrorCode: Integer; AErrorMsg: PWideChar): Integer; stdcall;
begin
  PScriptFailure(AUserData).Statement := AStmtIndex + 1;
  PScriptFailure(AUserData).Code := AErrorCode;
  PScriptFailure(AUserData).Text := AErrorMsg;
  Result := 0;
end;

procedure TSQLiteDatabase.ExecuteScript(const ASQL: string);
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  var Failure := Default(TScriptFailure);
  var Answer := LumiSqlite_ExecuteScript(FHandle, PWideChar(ASQL), GoOnWithScript, StopScript, @Failure);
  InvalidateSchemaCache;
  if Failure.Statement > 0 then
    raise ESQLiteError.Create(Failure.Code, Format('statement %d: %s', [Failure.Statement, Failure.Text]));
  if Answer < 0 then
    raise ESQLiteError.Create(LumiSqlite_ERROR, LumiSqlite_GetErrorMessage(FHandle));
end;

procedure TSQLiteDatabase.Execute(const ASQL: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_Execute(FHandle, PWideChar(ASQL));
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));

  { DDL 이면 스키마 캐시 무효화 — provider command router 의 직접 Execute(VACUUM 등)
    경로까지 포함하는 belt-and-suspenders. Connection 계층에서도 별도 검사한다. }
  if TConnectionCommon.IsDDLStatement(ASQL) then
    InvalidateSchemaCache;
end;

function TSQLiteDatabase.Changes: Integer;
begin
  if FHandle = nil then
    Exit(0);

  Result := LumiSqlite_Changes(FHandle);
end;

function TSQLiteDatabase.LastInsertRowId: Int64;
begin
  if FHandle = nil then
    Exit(0);

  Result := LumiSqlite_LastInsertRowId(FHandle);
end;

function TSQLiteDatabase.ErrorMessage: string;
begin
  if FHandle = nil then
    Exit('');

  Result := LumiSqlite_GetErrorMessage(FHandle);
end;

procedure TSQLiteDatabase.BeginTransaction;
begin
  Execute('BEGIN IMMEDIATE');
end;

procedure TSQLiteDatabase.Commit;
begin
  Execute('COMMIT');
end;

procedure TSQLiteDatabase.Rollback;
begin
  Execute('ROLLBACK');
end;

function TSQLiteDatabase.IsAutoCommit: Boolean;
begin
  if FHandle = nil then
    Exit(True);

  Result := LumiSqlite_IsAutoCommit(FHandle) <> 0;
end;

function TSQLiteDatabase.GetPragma(const AName: string): string;
var
  LBuf: array[0..4095] of WideChar;
begin
  if FHandle = nil then
    Exit('');

  LumiSqlite_GetPragma(FHandle, PWideChar(AName), @LBuf[0], Length(LBuf));
  { DLL 이 NUL 종단을 빠뜨려도 버퍼를 넘어 스캔하지 않도록 보장. }
  LBuf[High(LBuf)] := #0;
  Result := LBuf;
end;

procedure TSQLiteDatabase.SetPragma(const AName, AValue: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_SetPragma(FHandle, PWideChar(AName), PWideChar(AValue));
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

function TSQLiteDatabase.GetJournalMode: string;
var
  LBuf: array[0..255] of WideChar;
begin
  if FHandle = nil then
    Exit('');

  LumiSqlite_GetJournalMode(FHandle, @LBuf[0], Length(LBuf));
  { DLL 이 NUL 종단을 빠뜨려도 버퍼를 넘어 스캔하지 않도록 보장. }
  LBuf[High(LBuf)] := #0;
  Result := LBuf;
end;

procedure TSQLiteDatabase.SetJournalMode(const AMode: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_SetJournalMode(FHandle, PWideChar(AMode));
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

function TSQLiteDatabase.GetTables: TTableInfoArray;
begin
  if FHandle = nil then
    Exit(nil);

  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit;
    end;

    { 캐시 적중 — DLL 호출/JSON 파싱 생략. }
    if FCacheTablesValid then
      Exit(FCacheTables);

    var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiSqlite_GetTables));
    try
      SetLength(Result, LArr.Count);

      for var I := 0 to LArr.Count - 1 do
      begin
        var LObj := LArr.O[I];
        Result[I].Name := LObj.S['name'];
        Result[I].TableType := LObj.S['type'];
      end;

      { 정상 파싱 완료 — 캐시 적재. }
      FCacheTables := Result;
      FCacheTablesValid := True;
    finally
      LArr.Free;
    end;
  finally
    FMetaCS.Leave;
  end;
end;

function TSQLiteDatabase.GetColumns(const ATable: string): TColumnInfoArray;
begin
  if FHandle = nil then
    Exit(nil);

  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit;
    end;

    { 캐시 적중 — DLL 호출/JSON 파싱 생략. }
    if FCacheColumns.TryGetValue(UpperCase(ATable), Result) then
      Exit;

    var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiSqlite_GetColumns, ATable));
    try
      SetLength(Result, LArr.Count);

      for var I := 0 to LArr.Count - 1 do
      begin
        var LObj := LArr.O[I];
        Result[I].Name := LObj.S['name'];
        Result[I].ColType := LObj.S['type'];
        Result[I].NotNull := LObj.B['notnull'];
        Result[I].PK := LObj.I['pk'];
        Result[I].HasDefault := not LObj.IsNull('dflt_value');
        if Result[I].HasDefault then
          Result[I].DefaultValue := LObj.S['dflt_value'];
      end;

      { 정상 파싱 완료 — 캐시 적재. }
      FCacheColumns.AddOrSetValue(UpperCase(ATable), Result);
    finally
      LArr.Free;
    end;
  finally
    FMetaCS.Leave;
  end;
end;

function TSQLiteDatabase.GetIndexes(const ATable: string): TIndexInfoArray;
begin
  if FHandle = nil then
    Exit(nil);

  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit;
    end;

    { 캐시 적중 — DLL 호출/JSON 파싱 생략. }
    if FCacheIndexes.TryGetValue(UpperCase(ATable), Result) then
      Exit;

    var LArr := MetaList(CallMetaAPI(MetaHandle, @LumiSqlite_GetIndexes, ATable));
    try
      SetLength(Result, LArr.Count);

      for var I := 0 to LArr.Count - 1 do
      begin
        var LObj := LArr.O[I];
        Result[I].Name := LObj.S['name'];
        Result[I].IsUnique := LObj.B['unique'];
        Result[I].IsPartial := LObj.B['partial'];

        var LCols := LObj.A['columns'];
        if LCols = nil then
          Continue;

        SetLength(Result[I].Columns, LCols.Count);
        for var J := 0 to LCols.Count - 1 do
          Result[I].Columns[J] := LCols.S[J];
      end;

      { 정상 파싱 완료 — 캐시 적재. }
      FCacheIndexes.AddOrSetValue(UpperCase(ATable), Result);
    finally
      LArr.Free;
    end;
  finally
    FMetaCS.Leave;
  end;
end;

function TSQLiteDatabase.GetForeignKeys(const ATable: string): TForeignKeyInfoArray;
begin
  if FHandle = nil then
    Exit(nil);

  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit;
    end;

    { 캐시 적중 — DLL 호출/JSON 파싱 생략. }
    if FCacheForeignKeys.TryGetValue(UpperCase(ATable), Result) then
      Exit;

    var LArr := MetaList(CallMetaAPI(MetaHandle, @Data.Sql.SQLite.Api.LumiSqlite_GetForeignKeys, ATable));
    try
      SetLength(Result, LArr.Count);

      for var I := 0 to LArr.Count - 1 do
      begin
        var LObj := LArr.O[I];
        Result[I].FromColumn := LObj.S['from'];
        Result[I].ToTable := LObj.S['table'];
        Result[I].ToColumn := LObj.S['to'];
        Result[I].OnUpdate := LObj.S['on_update'];
        Result[I].OnDelete := LObj.S['on_delete'];
      end;

      { 정상 파싱 완료 — 캐시 적재. }
      FCacheForeignKeys.AddOrSetValue(UpperCase(ATable), Result);
    finally
      LArr.Free;
    end;
  finally
    FMetaCS.Leave;
  end;
end;

function TSQLiteDatabase.GetTriggers(const ATable: string): TTriggerInfoArray;
begin
  if FHandle = nil then
    Exit(nil);

  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit;
    end;

    { 캐시 적중 — DLL 호출/JSON 파싱 생략. }
    if FCacheTriggers.TryGetValue(UpperCase(ATable), Result) then
      Exit;

    var LArr := MetaList(CallMetaAPI(MetaHandle, @Data.Sql.SQLite.Api.LumiSqlite_GetTriggers, ATable));
    try
      SetLength(Result, LArr.Count);

      for var I := 0 to LArr.Count - 1 do
      begin
        var LObj := LArr.O[I];
        Result[I].Name := LObj.S['name'];
        Result[I].SQL := LObj.S['sql'];
      end;

      { 정상 파싱 완료 — 캐시 적재. }
      FCacheTriggers.AddOrSetValue(UpperCase(ATable), Result);
    finally
      LArr.Free;
    end;
  finally
    FMetaCS.Leave;
  end;
end;

function TSQLiteDatabase.GetDBInfo: TDBInfo;
var
  LBuf: array[0..4095] of WideChar;
begin
  Result := Default(TDBInfo);
  if FHandle = nil then
    Exit;

  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit;
    end;

    LumiSqlite_GetDBInfo(MetaHandle, @LBuf[0], Length(LBuf));
    { DLL 이 NUL 종단을 빠뜨려도 PChar 변환이 버퍼를 넘어 스캔하지 않도록 보장. }
    LBuf[High(LBuf)] := #0;

    try
      var LBase := TJsonBaseObject.Parse(PChar(@LBuf[0]));
      if LBase = nil then
        Exit;

      try
        if not (LBase is TJsonObject) then
          Exit;

        var LObj := TJsonObject(LBase);
        Result.PageSize := LObj.L['page_size'];
        Result.PageCount := LObj.L['page_count'];
        Result.FreelistCount := LObj.L['freelist_count'];
        Result.FileSize := LObj.L['file_size'];
      finally
        LBase.Free;
      end;
    except
      { 파싱 실패를 흡수하고 기본값 반환. }
      on E: Exception do
        ODS('[SQLite] GetDBInfo: %s', [E.Message]);
    end;
  finally
    FMetaCS.Leave;
  end;
end;

function TSQLiteDatabase.GetTableSQL(const ATable: string): string;
begin
  if FHandle = nil then
    Exit('');

  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit('');
    end;

    Result := CallMetaAPI(MetaHandle, @LumiSqlite_GetTableSQL, ATable);
  finally
    FMetaCS.Leave;
  end;
end;

function TSQLiteDatabase.GetTableInfo(const ATable: string): TTableDetail;
var
  LCol: TColumnDetail;
begin
  Result := Default(TTableDetail);

  if FHandle = nil then
    Exit;

  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit;
    end;

    { 캐시 적중 — DLL 호출/JSON 파싱 생략. }
    if FCacheTableInfo.TryGetValue(UpperCase(ATable), Result) then
      Exit;

    var LRoot := MetaObject(CallMetaAPI(MetaHandle, @LumiSqlite_GetTableInfo, ATable, META_BUF_LARGE));
    try
      Result.Name := LRoot.S['name'];
      Result.WithoutRowId := LRoot.B['without_rowid'];
      Result.IsStrict := LRoot.B['strict'];

      { Columns }
      var LCols := LRoot.A['columns'];
      if LCols <> nil then
      begin
        SetLength(Result.Columns, LCols.Count);
        for var I := 0 to LCols.Count - 1 do
        begin
          var LObj := LCols.O[I];
          LCol := Default(TColumnDetail);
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
          Result.Columns[I] := LCol;
        end;
      end;

      { Table-level checks }
      var LChecks := LRoot.A['checks'];
      if (LChecks <> nil) and (LChecks.Count > 0) then
      begin
        SetLength(Result.TableChecks, LChecks.Count);
        for var I := 0 to LChecks.Count - 1 do
          Result.TableChecks[I] := LChecks.S[I];
      end;

      { 정상 파싱 완료 — 캐시 적재. }
      FCacheTableInfo.AddOrSetValue(UpperCase(ATable), Result);
    finally
      LRoot.Free;
    end;
  finally
    FMetaCS.Leave;
  end;
end;

procedure TSQLiteDatabase.Vacuum;
begin
  Execute('VACUUM');
end;

procedure TSQLiteDatabase.Analyze;
begin
  Execute('ANALYZE');
end;

function TSQLiteDatabase.IntegrityCheck: string;
var
  LBuf: TArray<WideChar>;
begin
  if FHandle = nil then
    Exit('');

  { 메타 핸들 접근은 메타데이터 조회와 동일하게 FMetaCS 로 직렬화해야
    lumisqlite.dll 내부 stmt 공유 상태 corruption 을 막는다 (클래스 주석 참조). }
  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit('');
    end;

    SetLength(LBuf, META_BUF_SIZE);
    var LNeeded := LumiSqlite_IntegrityCheck(MetaHandle, @LBuf[0], META_BUF_SIZE);

    { a file that could not be checked is not one without a finding }
    if LNeeded < 0 then
      Exit(string(LumiSqlite_GetErrorMessage(MetaHandle)));
    if LNeeded >= META_BUF_SIZE then
    begin
      SetLength(LBuf, LNeeded + 1);
      LumiSqlite_IntegrityCheck(MetaHandle, @LBuf[0], LNeeded + 1);
    end;

    { DLL 이 NUL 종단을 빠뜨려도 PChar 변환이 버퍼를 넘어 스캔하지 않도록 보장. }
    LBuf[High(LBuf)] := #0;
    Result := PChar(@LBuf[0]);
  finally
    FMetaCS.Leave;
  end;
end;

function TSQLiteDatabase.CommentTableExists: Boolean;
begin
  if FHandle = nil then
    Exit(False);
  Result := LumiSqlite_CommentExists(FHandle) = 1;
end;

procedure TSQLiteDatabase.CommentTableEnsure;
var
  LRC: Integer;
begin
  if FHandle = nil then
    Exit;

  LRC := LumiSqlite_CommentEnsure(FHandle);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

procedure TSQLiteDatabase.SetComment(const AType, AName, ASubName, AComment: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    Exit;

  LRC := LumiSqlite_CommentSet(FHandle, PWideChar(AType), PWideChar(AName), PWideChar(ASubName), PWideChar(AComment));
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

function TSQLiteDatabase.GetComment(const AType, AName, ASubName: string): string;
var
  LBuf: array[0..4095] of WideChar;
begin
  if FHandle = nil then
    Exit('');

  LumiSqlite_CommentGet(FHandle, PWideChar(AType), PWideChar(AName), PWideChar(ASubName), @LBuf[0], Length(LBuf));
  { DLL 이 NUL 종단을 빠뜨려도 버퍼를 넘어 스캔하지 않도록 보장. }
  LBuf[High(LBuf)] := #0;
  Result := LBuf;
end;

procedure TSQLiteDatabase.Interrupt;
begin
  if FHandle <> nil then
    LumiSqlite_Interrupt(FHandle);
end;

procedure TSQLiteDatabase.SetKey(const AKey: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_Key(FHandle, PWideChar(AKey));
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));

  { 메타 핸들 — 새 키 적용, 실패 시 닫기. 메타 핸들 close 는 메타 조회와 같은
    FMetaCS 로 직렬화해야 해제된 sqlite3* 접근(UAF)을 막는다. }
  FMetaCS.Enter;
  try
    if FMetaHandle <> nil then
    begin
      LRC := LumiSqlite_Key(FMetaHandle, PWideChar(AKey));
      if LRC <> LumiSqlite_OK then
      begin
        LumiSqlite_Close(FMetaHandle);
        FMetaHandle := nil;
      end;
    end;
  finally
    FMetaCS.Leave;
  end;
end;

procedure TSQLiteDatabase.ReKey(const ANewKey: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_ReKey(FHandle, PWideChar(ANewKey));
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));

  { 메타 연결도 새 키로 갱신 — 닫고 재연결. 메타 핸들 close/재open 은 메타 조회와
    같은 FMetaCS 로 직렬화해야 해제된 sqlite3* 접근(UAF)을 막는다. }
  FMetaCS.Enter;
  try
    if FMetaHandle <> nil then
    begin
      LumiSqlite_Close(FMetaHandle);
      FMetaHandle := nil;
      LRC := LumiSqlite_Open(PWideChar(FilePath), LumiSqlite_OPEN_READWRITE or
        (if ANewKey <> '' then LumiSqlite_OPEN_KEY else LumiSqlite_OPEN_WAL), FMetaHandle);
      if (LRC = LumiSqlite_OK) and (FMetaHandle <> nil) then
      begin
        LRC := LumiSqlite_Key(FMetaHandle, PWideChar(ANewKey));
        if LRC <> LumiSqlite_OK then
        begin
          LumiSqlite_Close(FMetaHandle);
          FMetaHandle := nil;
        end;
      end
      else
      begin
        { 재연결 실패 — 반열림/쓰레기 핸들을 정리한다 (Open() 과 동일 처리). 남겨두면
          이후 메타 조회가 유효하지 않은 메타 핸들을 DLL 에 넘긴다. worker 없으면
          메타 조회는 primary 로 폴백. }
        if FMetaHandle <> nil then
        begin
          LumiSqlite_Close(FMetaHandle);
        end;

        FMetaHandle := nil;
      end;
    end;
  finally
    FMetaCS.Leave;
  end;
end;

procedure TSQLiteDatabase.BackupToFile(const ADestPath: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_BackupToFile(FHandle, PWideChar(ADestPath));
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

function TSQLiteDatabase.GetColumnMetadata(const ATable, AColumn: string): string;
var
  LBuf: array[0..1023] of WideChar;
begin
  if FHandle = nil then
    Exit('');

  { 메타 핸들 접근은 메타데이터 조회와 동일하게 FMetaCS 로 직렬화 (클래스 주석 참조). }
  FMetaCS.Enter;
  try
    { 락 안에서 핸들 재검사 — Close 가 락 안에서 worker 를 파괴/nil 화하므로,
      진입 전 FHandle 검사(TOCTOU)를 통과했어도 여기서 nil 이면 안전하게 빠진다. }
    if MetaHandle = nil then
    begin
      Exit('');
    end;

    { the length of the text, or an error below zero }
    var TextLength := LumiSqlite_TableColumnMetadata(MetaHandle, PWideChar(ATable), PWideChar(AColumn), @LBuf[0], Length(LBuf));
    if TextLength <= 0 then
      Exit('');

    { DLL 이 NUL 종단을 빠뜨려도 버퍼를 넘어 스캔하지 않도록 보장. }
    LBuf[High(LBuf)] := #0;
    Result := LBuf;
  finally
    FMetaCS.Leave;
  end;
end;

procedure TSQLiteDatabase.RestoreFromFile(const ASrcPath: string);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_RestoreFromFile(FHandle, PWideChar(ASrcPath));
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));

  InvalidateSchemaCache;
end;

procedure TSQLiteDatabase.WalCheckpoint(AMode: Integer);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_WalCheckpoint(FHandle, AMode, nil, nil);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

function TSQLiteDatabase.BlobOpen(const ATable, AColumn: string; ARowId: Int64; AWritable: Integer): HSQLiteBlob;
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_BlobOpen(FHandle, PWideChar(ATable), PWideChar(AColumn), ARowId, AWritable, Result);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

procedure TSQLiteDatabase.BlobRead(ABlob: HSQLiteBlob; ABuf: Pointer; ASize, AOffset: Integer);
var
  LRC: Integer;
begin
  LRC := LumiSqlite_BlobRead(ABlob, ABuf, ASize, AOffset);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, 'BLOB read failed');
end;

procedure TSQLiteDatabase.BlobWrite(ABlob: HSQLiteBlob; AData: Pointer; ASize, AOffset: Integer);
var
  LRC: Integer;
begin
  LRC := LumiSqlite_BlobWrite(ABlob, AData, ASize, AOffset);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, 'BLOB write failed');
end;

procedure TSQLiteDatabase.BlobClose(ABlob: HSQLiteBlob);
begin
  LumiSqlite_BlobClose(ABlob);
end;

function TSQLiteDatabase.BlobBytes(ABlob: HSQLiteBlob): Integer;
begin
  Result := LumiSqlite_BlobBytes(ABlob);
end;

procedure TSQLiteDatabase.BlobReopen(ABlob: HSQLiteBlob; ARowId: Int64);
var
  LRC: Integer;
begin
  LRC := LumiSqlite_BlobReopen(ABlob, ARowId);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, 'BLOB reopen failed');
end;

procedure TSQLiteDatabase.CreateAggregateFunction(const AName: string; ANArgs: Integer; AStep: TSQLiteAggStepFunc; AFinal: TSQLiteAggFinalFunc; AUserData: Pointer);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_CreateAggregateFunction(FHandle, PWideChar(AName), ANArgs, AStep, AFinal, AUserData);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

procedure TSQLiteDatabase.CreateCollation(const AName: string; AFunc: TSQLiteCollationFunc; AUserData: Pointer);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_CreateCollation(FHandle, PWideChar(AName), AFunc, AUserData);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

procedure TSQLiteDatabase.CreateScalarFunction(const AName: string; ANArgs: Integer; AFunc: TSQLiteScalarFunc; AUserData: Pointer);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_CreateScalarFunction(FHandle, PWideChar(AName), ANArgs, AFunc, AUserData);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

procedure TSQLiteDatabase.DeleteFunction(const AName: string; ANArgs: Integer);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_DeleteFunction(FHandle, PWideChar(AName), ANArgs);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

procedure TSQLiteDatabase.Deserialize(AData: Pointer; ASize: Int64);
var
  LRC: Integer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LRC := LumiSqlite_Deserialize(FHandle, AData, ASize);
  if LRC <> LumiSqlite_OK then
    raise ESQLiteError.Create(LRC, LumiSqlite_GetErrorMessage(FHandle));
end;

function TSQLiteDatabase.Serialize(out AOutSize: Int64): Pointer;
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  Result := LumiSqlite_Serialize(FHandle, @AOutSize);
end;

procedure TSQLiteDatabase.SetCommitHook(ACb: TSQLiteCommitCallback; AUserData: Pointer);
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LumiSqlite_SetCommitHook(FHandle, ACb, AUserData);
end;

procedure TSQLiteDatabase.SetRollbackHook(ACb: TSQLiteRollbackCallback; AUserData: Pointer);
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LumiSqlite_SetRollbackHook(FHandle, ACb, AUserData);
end;

procedure TSQLiteDatabase.SetUpdateHook(ACb: TSQLiteUpdateCallback; AUserData: Pointer);
begin
  if FHandle = nil then
    raise ESQLiteError.Create(LumiSqlite_MISUSE, 'Database not open');

  LumiSqlite_SetUpdateHook(FHandle, ACb, AUserData);
end;

class function TSQLiteDatabase.IsEncrypted(const AFilePath: string): Boolean;
begin
  Result := LumiSqlite_IsEncrypted(PWideChar(AFilePath)) = 1;
end;

class function TSQLiteDatabase.GetCipherNames: TArray<string>;
var
  LCount: Integer;
  LBuf: array[0..255] of WideChar;
begin
  LCount := LumiSqlite_CipherCount;
  SetLength(Result, LCount);

  for var I := 0 to LCount - 1 do
  begin
    LumiSqlite_CipherName(I, @LBuf[0], Length(LBuf));
    Result[I] := LBuf;
  end;
end;

{$ENDREGION}

end.
