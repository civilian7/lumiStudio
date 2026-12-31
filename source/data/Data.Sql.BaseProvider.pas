/// <summary>
///   Common implementation base of IDatabaseProvider. The providers of 5 DB engines inherit it.
/// </summary>
unit Data.Sql.BaseProvider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  System.Router;
{$ENDREGION}

resourcestring
  SProviderCommentsFailed = '주석 일괄 조회 실패: %s';
  SProviderOtherSchemaFailed = '다른 스키마 열 조회 실패: %s';

const
  /// <summary>Row limit of the query for other schemas' columns — so that a server with a large catalog (Oracle,
/// large PG) does not hold up the editor.</summary>
  OTHER_SCHEMA_ROW_LIMIT = 20000;

type
  /// <summary>
  ///   Provider extension command handler. A type shared by the 5 engines.
  /// </summary>
  TProviderCommandFunc = reference to function(const AParams: string): string;

  /// <summary>
  ///   Common implementation base of IDatabaseProvider.
  ///   The base implements field accessors / command router dispatch / SQL generation (Generate*), and delegates
  ///   engine-specific behavior (schema browsing, catalog SQL etc.) to subclasses through abstract methods. The
  ///   IDatabaseProvider interface is not changed; the base merely implements it — callers notice no difference.
  /// </summary>
  TBaseProvider = class(TInterfacedObject, IDatabaseProvider)
  protected
    FColor: TDBColor;
    FCommandRouter: TRouter<TProviderCommandFunc>;
    FConnection: IDatabaseConnection;
    /// <summary>
    ///   Concrete database object. Only the subclass knows the actual type; the base keeps it as TObject for nil
    ///   checks and Free.
    /// </summary>
    FDatabase: TObject;
    FDialect: ISQLDialect;
    FOwnsDatabase: Boolean;
    FReadOnly: Boolean;

    /// <summary>Executes a statement that asks the catalog, such as the list of functions, procedures and
/// sequences.</summary>
    /// <exception cref="EDatabaseError">When the statement fails or stops while reading rows. It does not show as
    /// an empty list.</exception>
    function ListOf(const ASQL: string): IQueryResult;

    { ---- abstract hooks — the subclass implements them with the concrete FDatabase ---- }

    /// <summary>
    ///   Whether the concrete database is connected. (The base does the FDatabase &lt;&gt; nil check)
    /// </summary>
    function DatabaseConnected: Boolean; virtual; abstract;
    /// <summary>
    ///   Closes the concrete database. (The base does the FDatabase &lt;&gt; nil check)
    /// </summary>
    procedure CloseDatabase; virtual; abstract;
    /// <summary>
    ///   Array of the table's column names. For Generate* SQL generation.
    ///   SQLite must keep the order of FDatabase.GetColumns as is.
    /// </summary>
    function GetColumnNames(const ATable: string): TArray<string>; virtual; abstract;
    /// <summary>
    ///   Array of the table's PK column names. For Generate* SQL generation.
    /// </summary>
    function GetPKColumnNames(const ATable: string): TArray<string>; virtual; abstract;
    /// <summary>
    ///   Registers engine-specific extension commands in the router.
    /// </summary>
    procedure RegisterCommands; virtual; abstract;
    /// <summary>
    ///   Invalidates the schema metadata cache of the concrete database.
    /// </summary>
    procedure InvalidateSchemaCache; virtual; abstract;

    /// <summary>
    ///   Registers the commands common to the 5 engines (invalidate_schema_cache etc.).
    /// </summary>
    procedure RegisterCommonCommands; virtual;

    /// <summary>
    ///   Creates the command router and registers the common + engine-specific commands.
    /// </summary>
    procedure InitCommandRouter;

    /// <summary>
    ///   Body SQL of <see cref="GetDistinctValues"/> (before the count limit). If ASampleRows is positive, DISTINCT
    ///   is computed from a derived table holding only that many leading rows.
    /// </summary>
    /// <remarks>
    ///   <c>AS</c> is not used for the derived table alias — Oracle does not accept <c>AS</c> for a table alias.
    /// </remarks>
    function  BuildDistinctSql(const ATable, AColumn: string; ASampleRows: Integer): string;
    /// <summary>
    ///   Query that reads table and column comments at once. The result is (table, column — blank for the table
    ///   itself, comment[, schema]).
    ///   The fourth column, schema, is given only by engines that have the concept of schemas.
    ///   An empty string means an engine that does not support comments (default).
    /// </summary>
    /// <remarks>
    ///   Warning: calling <c>GetComment</c> per table and column makes as many round trips as there are columns —
    ///   places that need everything, such as editor auto-completion, get it with this one call (the
    ///   <c>comments</c> command).
    /// </remarks>
    function  CommentsSql: string; virtual;
    /// <summary>
    ///   Query giving the default schema name of the current connection (one row, one column). An empty string
    ///   means an engine without the concept of schemas (default).
    /// </summary>
    /// <remarks>
    ///   Warning: metadata (GetTables, GetColumns) looks only at this schema — the editor suggests its tables after
    ///   <c>schema.</c>.
    /// </remarks>
    function  CurrentSchemaSql: string; virtual;
    /// <summary>
    ///   Query that reads at once the table columns outside the default schema. The result has four columns
    ///   (schema, table, column, type) and must be sorted by schema, table and column. An empty string means
    ///   unsupported (default).
    /// </summary>
    /// <remarks>
    ///   Warning: GetTables and GetColumns look only at the default schema — this is needed for the editor to
    ///   suggest names of other schemas such as <c>sales.orders</c>. System schemas are excluded, and the row count
    ///   is cut for large catalogs (OTHER_SCHEMA_ROW_LIMIT).
    /// </remarks>
    function  OtherSchemaColumnsSql: string; virtual;
  public
    destructor Destroy; override;

    { ---- IDatabaseProvider — base implementation ---- }

    /// <summary>Returns the display color used to distinguish the connection on screen.</summary>
    function  GetColor: TDBColor;
    /// <summary>Stores the display color used to distinguish the connection on screen.</summary>
    procedure SetColor(AValue: TDBColor);
    /// <summary>Returns the read-only flag stored in the provider.</summary>
    function  GetReadOnly: Boolean;
    /// <summary>Stores the read-only flag in the provider.</summary>
    /// <remarks>Warning: setting this flag does not block write SQL executed through the connection.</remarks>
    procedure SetReadOnly(AValue: Boolean);
    /// <summary>Returns the connection interface used for SQL execution and transaction control.</summary>
    function  GetConnection: IDatabaseConnection;
    /// <summary>Returns the dialect interface used for SQL statement generation and identifier quoting.</summary>
    function  GetDialect: ISQLDialect;
    /// <summary>Returns True if there is a database object and the connection is open.</summary>
    function  GetConnected: Boolean;
    /// <summary>Closes the connection if there is a database object.</summary>
    procedure Close;
    /// <summary>If the connection is open, passes AParams to the command handler registered under the name.</summary>
    /// <returns>The handler's return string. An empty string if not connected or the command is not
    /// registered.</returns>
    function  SendCommand(const ACommand: string; const AParams: string = ''): string;
    /// <summary>Generates a SELECT statement listing the table's columns, limiting the row count if ALimit is
/// positive.</summary>
    function  GenerateSelect(const ATable: string; ALimit: Integer = 0): string;
    /// <summary>Generates a SELECT statement that uses column comments as aliases; without a comment, the column name
/// is the alias.</summary>
    function  GenerateSelectAlias(const ATable: string): string;
    /// <summary>Generates an INSERT statement that puts values into all columns of the table with named
/// parameters.</summary>
    function  GenerateInsert(const ATable: string): string;
    /// <summary>Columns that identify one row. The primary key, or else a unique index whose columns are all NOT NULL.
/// An empty array if there is neither.</summary>
    function  GetRowKeyNames(const ATable: string): TArray<string>;
    /// <summary>Generates an UPDATE statement that uses <see cref="GetRowKeyNames"/> as the WHERE condition and
/// updates the remaining columns.</summary>
    /// <exception cref="EDatabaseError">When there are no columns that identify a row.</exception>
    function  GenerateUpdate(const ATable: string): string;
    /// <summary>Generates a DELETE statement that uses <see cref="GetRowKeyNames"/> as the WHERE condition.</summary>
    /// <exception cref="EDatabaseError">When there are no columns that identify a row.</exception>
    function  GenerateDelete(const ATable: string): string;
    /// <summary>Queries the total row count of the given table with COUNT(*).</summary>
    /// <returns>The row count. -1 if not connected or it cannot be counted.</returns>
    function  GetRowCount(const ATable: string): Int64; virtual;
    /// <summary>Returns the distinct values of the given column, excluding NULL, as a string array.</summary>
    /// <param name="ALimit">If positive, the maximum number of values to return. 0 or less means no limit.</param>
    /// <param name="ASampleRows">If positive, the maximum number of leading non-NULL rows to read. 0 or less means
    /// the whole table.</param>
    /// <returns>List of distinct values. An empty array if not connected or the query fails.</returns>
    /// <remarks>Warning: the sample has no sort condition, and values that exist only outside the sample are
    /// missing from the result.</remarks>
    function  GetDistinctValues(const ATable, AColumn: string; ALimit: Integer = 10;
      ASampleRows: Integer = 0): TArray<string>; virtual;

    { ---- IDatabaseProvider — implemented by subclasses ---- }
    function  GetDisplayName: string; virtual; abstract;
    /// <summary>Returns the database's file path or connection URI.</summary>
    function  GetFilePath: string; virtual; abstract;
    /// <summary>Returns the name used to find the display icon for the DB engine.</summary>
    function  GetIconName: string; virtual; abstract;
    /// <summary>Returns the HTML to show in the navigator's connection tooltip.</summary>
    function  GetHintText: string; virtual; abstract;
    /// <summary>Returns the names and kinds of tables and views that can be browsed in the current
/// connection.</summary>
    function  GetTables: TArray<TNavTableInfo>; virtual; abstract;
    /// <summary>Returns metadata such as column name, type, key and default value of the given table.</summary>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; virtual; abstract;
    /// <summary>Returns the index names, member columns and uniqueness of the given table.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; virtual; abstract;
    /// <summary>Returns the trigger names attached to the given table.</summary>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; virtual; abstract;
    /// <summary>Returns engine settings or server information as a list of names and values.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; virtual; abstract;
    /// <summary>Returns information on the sequences that can be queried in the current connection. An empty array if
/// unsupported.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; virtual; abstract;
    /// <summary>Returns information on the database functions that can be queried in the current connection. An empty
/// array if unsupported.</summary>
    function  GetFunctions: TArray<TNavRoutineInfo>; virtual; abstract;
    /// <summary>Returns information on the stored procedures that can be queried in the current connection. An empty
/// array if unsupported.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; virtual; abstract;
    /// <summary>Returns the definition SQL of the given table or view. An empty string if querying it is
/// unsupported.</summary>
    function  GetDDL(const ATable: string): string; virtual; abstract;
    /// <summary>Generates, in the engine's dialect, SQL that updates if the key matches and inserts otherwise. An
/// empty string if unsupported.</summary>
    /// <remarks>Warning: without a primary key, some engines generate a plain INSERT statement.</remarks>
    function  GenerateUpsert(const ATable: string): string; virtual; abstract;
    /// <summary>Returns the column definitions, constraints and engine-specific table options of the given table in
/// structured form.</summary>
    function  GetTableDetail(const ATable: string): TNavTableDetail; virtual; abstract;
    /// <summary>Returns, for each foreign key of the given table, the referenced table and columns and the actions on
/// update and delete.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; virtual; abstract;
    /// <summary>Reads the comment stored on the given table or column. An empty string if there is none or it is
/// unsupported.</summary>
    function  GetComment(const AType, AName, ASubName: string): string; virtual; abstract;
    /// <summary>Stores the comment of the given table or column.</summary>
    /// <param name="AType">Target kind (<c>table</c> or <c>column</c>).</param>
    /// <param name="AName">Table name.</param>
    /// <param name="ASubName">Column name. An empty string for a table comment.</param>
    /// <remarks>Warning: in the general ODBC provider a request to save a comment is not applied.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string); virtual; abstract;
    /// <summary>Returns whether comments can be queried in the current connection. SQLite checks whether the comment
/// storage table exists.</summary>
    function  HasCommentTable: Boolean; virtual; abstract;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Json,
  System.Log,
  Data.DB,
  Data.Sql.Connection.Common,
  Data.Sql.QueryResult;
{$ENDREGION}

{ TBaseProvider }

{$REGION 'TBaseProvider'}
destructor TBaseProvider.Destroy;
begin
  FCommandRouter.Free;

  // FConnection(인터페이스)은 FDatabase 와 같은 인스턴스를 AOwnsDatabase=False 로
  // 참조한다. FDatabase.Free 전에 RC 를 떨궈 connection destructor 가 FDatabase 가
  // 살아있는 동안 실행되게 한다(파괴 순서 역전으로 인한 use-after-free 방지).
  // 주의: 바깥에서 아직 이 연결을 붙든 참조가 있으면(식 안의 숨은 임시 등) 위에서 놓아도 연결은 살아 있다 —
  //   데이터베이스를 해제하기 전에 떼어 내 그 연결이 나중에 해제될 때 없는 데이터베이스를 건드리지 않게 한다.
  var LDetach: IDbDetachable;
  if Supports(FConnection, IDbDetachable, LDetach) then
  begin
    LDetach.DetachDatabase;
    LDetach := nil;
  end;

  FConnection := nil;
  if FOwnsDatabase then
    FDatabase.Free;

  inherited;
end;

function TBaseProvider.CommentsSql: string;
begin
  Result := '';
end;

function TBaseProvider.CurrentSchemaSql: string;
begin
  Result := '';
end;

function TBaseProvider.OtherSchemaColumnsSql: string;
begin
  Result := '';
end;

procedure TBaseProvider.RegisterCommonCommands;
begin
  // 다른 스키마의 열 — [{"s":스키마,"t":테이블,"c":열,"d":형}, …] JSON 배열. 지원하지 않으면 "[]".
  FCommandRouter.Add('other_schema_columns',
    function(const AParams: string): string
    begin
      Result := '[]';
      var LSql := OtherSchemaColumnsSql;
      if LSql = '' then
        Exit;

      var LResult := FConnection.QueryResult(LSql);
      try
        if not LResult.Success then
        begin
          TLog.Instance.Warn(Format(SProviderOtherSchemaFailed, [LResult.ErrorMessage]), 'DB');
          Exit;
        end;

        var LArray := TJsonArray.Create;
        try
          for var LRow in LResult.Rows do
          begin
            if (Length(LRow) < 4) or (LRow[0] = NULL_MARKER) or (LRow[1] = NULL_MARKER) or
              (LRow[2] = NULL_MARKER) then
              Continue;

            var LItem := LArray.AddObject;
            LItem.S['s'] := LRow[0];
            LItem.S['t'] := LRow[1];
            LItem.S['c'] := LRow[2];
            if LRow[3] <> NULL_MARKER then
              LItem.S['d'] := LRow[3];
          end;

          Result := LArray.ToJSON;
        finally
          LArray.Free;
        end;
      finally
        LResult.Free;
      end;
    end);

  // 기본 스키마 이름 — 없거나 못 읽으면 빈 문자열.
  FCommandRouter.Add('current_schema',
    function(const AParams: string): string
    begin
      Result := '';
      var LSql := CurrentSchemaSql;
      if LSql = '' then
        Exit;

      TConnectionCommon.TryQueryStr(FConnection, LSql, Result);
      if Result = NULL_MARKER then
        Result := '';
    end);

  // 주석 일괄 조회 — [{"t":테이블,"c":열(테이블 자신이면 ""),"v":주석,"s":스키마(있으면)}, …]. 지원하지 않으면 "[]".
  FCommandRouter.Add('comments',
    function(const AParams: string): string
    begin
      Result := '[]';
      var LSql := CommentsSql;
      if LSql = '' then
        Exit;

      var LResult := FConnection.QueryResult(LSql);
      try
        if not LResult.Success then
        begin
          TLog.Instance.Warn(Format(SProviderCommentsFailed, [LResult.ErrorMessage]), 'DB');
          Exit;
        end;

        var LArray := TJsonArray.Create;
        try
          for var LRow in LResult.Rows do
          begin
            if Length(LRow) < 3 then
              Continue;

            // NULL 은 표식(NULL_MARKER)으로 온다 — 테이블 주석 행의 열 칸이 NULL 인 엔진이 있다.
            var LCells: TArray<string> := [LRow[0], LRow[1], LRow[2]];
            for var I := 0 to High(LCells) do
              if LCells[I] = NULL_MARKER then
                LCells[I] := '';

            if LCells[2] = '' then
              Continue;

            var LItem := LArray.AddObject;
            LItem.S['t'] := LCells[0];
            LItem.S['c'] := LCells[1];
            LItem.S['v'] := LCells[2];
            // 넷째 열(스키마)은 엔진이 주면 싣는다 — 두 스키마에 같은 이름의 테이블이 있을 때 가른다.
            if (Length(LRow) >= 4) and (LRow[3] <> NULL_MARKER) then
              LItem.S['s'] := LRow[3];
          end;

          Result := LArray.ToJSON;
        finally
          LArray.Free;
        end;
      finally
        LResult.Free;
      end;
    end);

  { 명시적 새로고침(F5 등) 경로 — 외부 프로세스의 스키마 변경 반영을 위해
    스키마 메타데이터 캐시를 강제 무효화한다. }
  FCommandRouter.Add('invalidate_schema_cache',
    function(const AParams: string): string
    begin
      InvalidateSchemaCache;
      Result := 'ok';
    end);
end;

function TBaseProvider.ListOf(const ASQL: string): IQueryResult;
begin
  Result := FConnection.Query(ASQL);
  if Result = nil then
    raise MetaError('');
  if not Result.Success then
    raise MetaError(Result.ErrorMessage);
end;

procedure TBaseProvider.InitCommandRouter;
begin
  FCommandRouter := TRouter<TProviderCommandFunc>.Create;
  RegisterCommonCommands;
  RegisterCommands;
end;

function TBaseProvider.GetColor: TDBColor;
begin
  Result := FColor;
end;

procedure TBaseProvider.SetColor(AValue: TDBColor);
begin
  FColor := AValue;
end;

function TBaseProvider.GetReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TBaseProvider.SetReadOnly(AValue: Boolean);
begin
  FReadOnly := AValue;
end;

function TBaseProvider.GetConnection: IDatabaseConnection;
begin
  Result := FConnection;
end;

function TBaseProvider.GetDialect: ISQLDialect;
begin
  Result := FDialect;
end;

function TBaseProvider.GetConnected: Boolean;
begin
  Result := (FDatabase <> nil) and DatabaseConnected;
end;

procedure TBaseProvider.Close;
begin
  if FDatabase <> nil then
    CloseDatabase;
end;

function TBaseProvider.SendCommand(const ACommand: string; const AParams: string): string;
var
  LHandler: TProviderCommandFunc;
begin
  Result := '';
  if (FDatabase = nil) or not DatabaseConnected then
    Exit;

  if FCommandRouter.TryGet(ACommand, LHandler) then
    Result := LHandler(AParams);
end;

function TBaseProvider.GenerateSelect(const ATable: string; ALimit: Integer): string;
begin
  Result := BuildSelectSQL(FDialect, ATable, GetColumnNames(ATable), ALimit);
end;

function TBaseProvider.GenerateSelectAlias(const ATable: string): string;
var
  LHasComment: Boolean;
begin
  LHasComment := HasCommentTable;

  Result := BuildSelectAliasSQL(FDialect, ATable, GetColumnNames(ATable),
    function(ACol: string): string
    begin
      if LHasComment then
        Result := GetComment('column', ATable, ACol)
      else
        Result := '';
    end
  );
end;

function TBaseProvider.GenerateInsert(const ATable: string): string;
begin
  Result := BuildInsertSQL(FDialect, ATable, GetColumnNames(ATable));
end;

function TBaseProvider.GetRowKeyNames(const ATable: string): TArray<string>;
begin
  { another connection may have made the table anew: with a key of before, a statement changes several rows }
  InvalidateSchemaCache;

  { a deferrable key is checked at the commit: until then two rows may have the same one }
  var LDeferrable := False;
  for var LColumn in GetColumns(ATable) do
    LDeferrable := LDeferrable or LColumn.PKDeferrable;
  if not LDeferrable then
    Result := GetPKColumnNames(ATable);
  if Length(Result) > 0 then
    Exit;

  { rows with NULL in a unique column may be many: every column of the index must refuse it }
  var LRequired := TStringList.Create;
  try
    LRequired.UseLocale := False;
    LRequired.CaseSensitive := True;
    for var LColumn in GetColumns(ATable) do
      if LColumn.NotNull then
        LRequired.Add(LColumn.Name);

    for var LEntry in GetIndexes(ATable) do
    begin
      if not LEntry.IsUnique or LEntry.IsPartial or (Length(LEntry.Columns) = 0) then
        Continue;
      if (Length(Result) > 0) and (Length(Result) <= Length(LEntry.Columns)) then
        Continue;

      var LAllRequired := True;
      for var LName in LEntry.Columns do
        LAllRequired := LAllRequired and (LRequired.IndexOf(LName) >= 0);
      if LAllRequired then
        Result := LEntry.Columns;
    end;
  finally
    LRequired.Free;
  end;
end;

function TBaseProvider.GenerateUpdate(const ATable: string): string;
begin
  { first: it reads the table anew }
  var Keys := GetRowKeyNames(ATable);
  Result := BuildUpdateSQL(FDialect, ATable, GetColumnNames(ATable), Keys);
end;

function TBaseProvider.GenerateDelete(const ATable: string): string;
begin
  Result := BuildDeleteSQL(FDialect, ATable, GetRowKeyNames(ATable));
end;

function TBaseProvider.GetRowCount(const ATable: string): Int64;
begin
  Result := -1;
  if (FDatabase = nil) or not DatabaseConnected then
    Exit;

  { 셀 수 없는 표(권한, 사라진 표)는 모름(-1)이다: QueryInt 는 실패를 알린다 }
  try
    Result := FConnection.QueryInt(
      'SELECT COUNT(*) FROM ' + FDialect.QuoteIdentifier(ATable));
  except
    on EDatabaseError do
      Result := -1;
  end;
end;

function TBaseProvider.BuildDistinctSql(const ATable, AColumn: string; ASampleRows: Integer): string;
begin
  var LCol := FDialect.QuoteIdentifier(AColumn);
  var LFrom := FDialect.QuoteIdentifier(ATable);

  if ASampleRows <= 0 then
  begin
    Exit('SELECT DISTINCT ' + LCol + ' FROM ' + LFrom + ' WHERE ' + LCol + ' IS NOT NULL');
  end;

  var LSample := FDialect.BuildSelectLimit(
    'SELECT ' + LCol + ' FROM ' + LFrom + ' WHERE ' + LCol + ' IS NOT NULL', ASampleRows);
  Result := 'SELECT DISTINCT ' + LCol + ' FROM (' + LSample + ') lumi_sample';
end;

function TBaseProvider.GetDistinctValues(const ATable, AColumn: string; ALimit: Integer;
  ASampleRows: Integer): TArray<string>;
var
  LSQL: string;
  LQR: IQueryResult;
begin
  Result := [];
  if (FDatabase = nil) or not DatabaseConnected then
    Exit;

  LSQL := BuildDistinctSql(ATable, AColumn, ASampleRows);

  LQR := FConnection.Query(FDialect.BuildSelectLimit(LSQL, ALimit));
  if (LQR <> nil) and LQR.Success and LQR.IsSelect then
  begin
    SetLength(Result, LQR.RowCount);
    for var I := 0 to LQR.RowCount - 1 do
      Result[I] := LQR.GetCell(0, I);
  end;
end;

{$ENDREGION}

end.
