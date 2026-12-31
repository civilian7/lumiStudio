/// <summary>
///   Excel ↔ DB link manifest. Saved with SQLite in userdata/db/excel-links.db.
///   A link, once registered, is permanent — change detection, accumulation, validation rules and mappings are
///   all kept.
/// </summary>
unit Data.Excel.LinkRegistry;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Generics.Collections,
  Data.Sql.SQLite.Api,
  Data.Sql.SQLite.Database;
{$ENDREGION}

type
  /// <summary>Sync direction of a link.</summary>
  TExcelLinkMode = (
    elmExcelToNew,         { Excel sheet -> create a new table }
    elmExcelToExisting,    { Excel sheet -> load into an existing table }
    elmDbToExcel,          { DB query/table -> Excel output }
    elmTwoWay              { Excel ↔ DB both ways (3-way diff + conflict resolution) }
  );

  /// <summary>Policy when writing to the DB (accumulate, replace all, update by PK).</summary>
  TExcelLinkPolicy = (
    elpAppend,             { always INSERT (for accumulation) }
    elpReplace,            { TRUNCATE + INSERT }
    elpUpsert              { PK-based INSERT or UPDATE }
  );

  /// <summary>Mapping of one pair: an Excel column of the sheet and a DB column.</summary>
  TExcelLinkColumn = record
    Id: Integer;
    SheetId: Integer;
    ExcelHeader: string;
    DbColumn: string;
    DbType: string;
    IsPK: Boolean;
    IsNullable: Boolean;
    TransformRule: string;     { JSON: chain of transform rules }
    ValidationRule: string;    { JSON: validation rules }
    Ordinal: Integer;
  end;

  /// <summary>One sheet of a link and its mapping.</summary>
  TExcelLinkSheet = record
    Id: Integer;
    LinkId: Integer;
    SheetName: string;
    TableName: string;
    HeaderRow: Integer;
    DataStartRow: Integer;
    QuerySql: string;          { when mode=db_to_excel }
    TemplatePath: string;      { when mode=db_to_excel + a form is used }
    OutputFolder: string;      { mode=db_to_excel — output folder }
    OutputPattern: string;     { mode=db_to_excel — file name pattern (tokens allowed) }
    Columns: TArray<TExcelLinkColumn>;
  end;

  /// <summary>One Excel ↔ DB link. An Id of 0 means a new link that has not been saved yet.</summary>
  TExcelLink = record
    Id: Integer;
    DisplayName: string;
    ExcelPath: string;
    ExcelMtime: Int64;
    ExcelSize: Int64;
    DbUri: string;
    Mode: TExcelLinkMode;
    Policy: TExcelLinkPolicy;
    PkColumns: TArray<string>;
    WatchEnabled: Boolean;
    AutoSync: Boolean;          { sync automatically when a change is detected (without asking the user) }
    ValidationRules: string;   { JSON of all validation rules }
    CumulativeMode: Boolean;   { automatic accumulation mode }
    SourceTag: string;         { value of the _source_tag column when accumulating }
    Sheets: TArray<TExcelLinkSheet>;
  end;

  /// <summary>Record of the result of one sync of a link.</summary>
  TExcelLinkHistory = record
    Id: Integer;
    LinkId: Integer;
    Ts: string;
    Direction: string;         { 'excel_to_db' | 'db_to_excel' | 'merge' }
    RowsInserted: Integer;
    RowsUpdated: Integer;
    RowsDeleted: Integer;
    RowsRejected: Integer;
    Status: string;            { 'success' | 'partial' | 'error' }
    Message: string;
  end;

  /// <summary>Registry that reads and writes the link list of excel-links.db. The process-wide instance is used
/// through Instance.</summary>
  TExcelLinkRegistry = class
  strict private
    class var FInstance: TExcelLinkRegistry;

    class constructor Create;
    class destructor Destroy;
  private
    FDB: TSQLiteDatabase;

    procedure EnsureSchema;
    function  ModeToStr(AMode: TExcelLinkMode): string;
    function  StrToMode(const AStr: string): TExcelLinkMode;
    function  PolicyToStr(APolicy: TExcelLinkPolicy): string;
    function  StrToPolicy(const AStr: string): TExcelLinkPolicy;
    function  LoadLinkFromHandle(LinkId: Integer): TExcelLink;
    procedure LoadSheetsFor(var ALink: TExcelLink);
    procedure LoadColumnsFor(var ASheet: TExcelLinkSheet);
    procedure SaveSheets(ALinkId: Integer; const ASheets: TArray<TExcelLinkSheet>);
    procedure SaveColumns(ASheetId: Integer; const ACols: TArray<TExcelLinkColumn>);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Returns all links, most recently updated first.</summary>
    function ListAll: TArray<TExcelLink>;
    /// <summary>Returns the links with the same DB address (db_uri), most recently updated first.</summary>
    function ListByDb(const ADbUri: string): TArray<TExcelLink>;
    /// <summary>Returns the link with the id. If there is none, a default value with Id 0.</summary>
    function GetById(AId: Integer): TExcelLink;
    /// <summary>Finds all links with the same Excel path.</summary>
    function FindByExcelPath(const APath: string): TArray<TExcelLink>;

    /// <summary>
    ///   Saves (INSERT if Id=0, UPDATE if > 0). Returns the Id.
    /// </summary>
    function  Save(const ALink: TExcelLink): Integer;
    /// <summary>Deletes a link. Sheets, columns and history are deleted with it by CASCADE.</summary>
    procedure Delete(AId: Integer);

    /// <summary>
    ///   Updates mtime/size for change detection.
    /// </summary>
    procedure UpdateMtime(AId: Integer; AMtime, ASize: Int64);

    /// <summary>
    ///   Records a sync result.
    /// </summary>
    procedure RecordHistory(ALinkId: Integer; const ADirection: string; AInserted: Integer; AUpdated: Integer; ADeleted: Integer; ARejected: Integer; const AStatus, AMessage: string);

    /// <summary>
    ///   The latest N history entries.
    /// </summary>
    function GetRecentHistory(ALinkId: Integer; ALimit: Integer = 20): TArray<TExcelLinkHistory>;

    /// <summary>
    ///   One-time migration of the existing Data.Excel.ImportManifest mappings. The number of successful items.
    /// </summary>
    function MigrateFromLegacy: Integer;

    /// <summary>Process-wide registry instance. Created at class initialization and freed at finalization.</summary>
    class property Instance: TExcelLinkRegistry read FInstance;
  end;

implementation

{$REGION 'uses'}
uses
  System.Hash,
  System.DateUtils,
  System.AppInfo,
  System.Log,
  Data.Sql.SQLite.Query,
  Data.Sql.QueryResult,
  System.Json;
{$ENDREGION}

{ ---- 헬퍼 ---- }

function Q(const AValue: string): string;
begin
  Result := QuotedStr(AValue);
end;

{$REGION 'TExcelLinkRegistry'}
class constructor TExcelLinkRegistry.Create;
begin
  FInstance := TExcelLinkRegistry.Create;
end;

class destructor TExcelLinkRegistry.Destroy;
begin
  FreeAndNil(FInstance);
end;

constructor TExcelLinkRegistry.Create;
var
  LDir: string;
  LPath: string;
begin
  inherited;
  LDir := TPath.Combine(TAppInfo.Paths.Data, 'db');
  ForceDirectories(LDir);
  LPath := TPath.Combine(LDir, 'excel-links.db');

  FDB := TSQLiteDatabase.Create;
  FDB.Open(LPath);
  EnsureSchema;
end;

destructor TExcelLinkRegistry.Destroy;
begin
  if FInstance = Self then
    FInstance := nil;
  FDB.Free;
  inherited;
end;

procedure TExcelLinkRegistry.EnsureSchema;
begin
  FDB.Execute(
    'CREATE TABLE IF NOT EXISTS excel_links (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  display_name TEXT NOT NULL,' +
    '  excel_path TEXT NOT NULL,' +
    '  excel_mtime INTEGER NOT NULL DEFAULT 0,' +
    '  excel_size INTEGER NOT NULL DEFAULT 0,' +
    '  db_uri TEXT NOT NULL,' +
    '  mode TEXT NOT NULL,' +
    '  policy TEXT NOT NULL,' +
    '  pk_columns TEXT,' +
    '  watch_enabled INTEGER NOT NULL DEFAULT 1,' +
    '  validation_rules TEXT,' +
    '  cumulative_mode INTEGER NOT NULL DEFAULT 0,' +
    '  auto_sync INTEGER NOT NULL DEFAULT 0,' +
    '  source_tag TEXT,' +
    '  created_at TEXT NOT NULL DEFAULT (datetime(''now'',''localtime'')),' +
    '  updated_at TEXT NOT NULL DEFAULT (datetime(''now'',''localtime''))' +
    ')');

  FDB.Execute(
    'CREATE TABLE IF NOT EXISTS excel_link_sheets (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  link_id INTEGER NOT NULL REFERENCES excel_links(id) ON DELETE CASCADE,' +
    '  sheet_name TEXT NOT NULL,' +
    '  table_name TEXT NOT NULL,' +
    '  header_row INTEGER NOT NULL DEFAULT 1,' +
    '  data_start_row INTEGER NOT NULL DEFAULT 2,' +
    '  query_sql TEXT,' +
    '  template_path TEXT,' +
    '  output_folder TEXT,' +
    '  output_pattern TEXT' +
    ')');

  { 기존 스키마 마이그레이션 — 컬럼이 없으면 추가.
    fail-safe: 이미 존재하면 실패 정상 (멱등) }
  try
    FDB.Execute('ALTER TABLE excel_link_sheets ADD COLUMN output_folder TEXT');
  except
    { 의도적 무시 — 컬럼이 이미 있으면 SQLite 가 실패한다. 그것이 정상 경로다(멱등). }
  end;

  try
    FDB.Execute('ALTER TABLE excel_link_sheets ADD COLUMN output_pattern TEXT');
  except
    { 의도적 무시 — 위와 같다. }
  end;

  FDB.Execute(
    'CREATE TABLE IF NOT EXISTS excel_link_columns (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  sheet_id INTEGER NOT NULL REFERENCES excel_link_sheets(id) ON DELETE CASCADE,' +
    '  excel_header TEXT NOT NULL,' +
    '  db_column TEXT NOT NULL,' +
    '  db_type TEXT,' +
    '  is_pk INTEGER NOT NULL DEFAULT 0,' +
    '  is_nullable INTEGER NOT NULL DEFAULT 1,' +
    '  transform_rule TEXT,' +
    '  validation_rule TEXT,' +
    '  ordinal INTEGER NOT NULL DEFAULT 0' +
    ')');

  FDB.Execute(
    'CREATE TABLE IF NOT EXISTS excel_link_history (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  link_id INTEGER NOT NULL REFERENCES excel_links(id) ON DELETE CASCADE,' +
    '  ts TEXT NOT NULL DEFAULT (datetime(''now'',''localtime'')),' +
    '  direction TEXT NOT NULL,' +
    '  rows_inserted INTEGER NOT NULL DEFAULT 0,' +
    '  rows_updated INTEGER NOT NULL DEFAULT 0,' +
    '  rows_deleted INTEGER NOT NULL DEFAULT 0,' +
    '  rows_rejected INTEGER NOT NULL DEFAULT 0,' +
    '  status TEXT NOT NULL,' +
    '  message TEXT' +
    ')');

  { 마이그레이션 — 기존 DB 에 컬럼 추가. fail-safe: 이미 존재하면 멱등 }
  try
    FDB.Execute('ALTER TABLE excel_links ADD COLUMN auto_sync INTEGER NOT NULL DEFAULT 0');
  except
    { 의도적 무시 — 컬럼이 이미 있으면 실패한다. 그것이 정상 경로다(멱등). }
  end;

  FDB.Execute('CREATE INDEX IF NOT EXISTS idx_links_excel ON excel_links(excel_path)');
  FDB.Execute('CREATE INDEX IF NOT EXISTS idx_links_db ON excel_links(db_uri)');
  FDB.Execute('CREATE INDEX IF NOT EXISTS idx_history_link ON excel_link_history(link_id)');
end;

function TExcelLinkRegistry.ModeToStr(AMode: TExcelLinkMode): string;
begin
  case AMode of
    elmExcelToNew:
      Result := 'excel_to_new';
    elmExcelToExisting:
      Result := 'excel_to_existing';
    elmDbToExcel:
      Result := 'db_to_excel';
    elmTwoWay:
      Result := 'two_way';
  else
    Result := 'excel_to_existing';
  end;
end;

function TExcelLinkRegistry.StrToMode(const AStr: string): TExcelLinkMode;
begin
  if AStr = 'excel_to_new' then
    Result := elmExcelToNew
  else
  if AStr = 'db_to_excel' then
    Result := elmDbToExcel
  else
  if AStr = 'two_way' then
    Result := elmTwoWay
  else
    Result := elmExcelToExisting;
end;

function TExcelLinkRegistry.PolicyToStr(APolicy: TExcelLinkPolicy): string;
begin
  case APolicy of
    elpAppend:
      Result := 'append';
    elpReplace:
      Result := 'replace';
    elpUpsert:
      Result := 'upsert';
  else
    Result := 'replace';
  end;
end;

function TExcelLinkRegistry.StrToPolicy(const AStr: string): TExcelLinkPolicy;
begin
  if AStr = 'append' then
    Result := elpAppend
  else
  if AStr = 'upsert' then
    Result := elpUpsert
  else
    Result := elpReplace;
end;

procedure TExcelLinkRegistry.LoadColumnsFor(var ASheet: TExcelLinkSheet);
var
  LRes: TQueryResult;
  LCols: TList<TExcelLinkColumn>;
  LCol: TExcelLinkColumn;
begin
  LRes := TSQLiteQuery.Execute(FDB.Handle,
    'SELECT id, sheet_id, excel_header, db_column, db_type, is_pk, is_nullable,' +
    '       transform_rule, validation_rule, ordinal' +
    ' FROM excel_link_columns WHERE sheet_id=' + IntToStr(ASheet.Id) +
    ' ORDER BY ordinal');
  try
    LCols := TList<TExcelLinkColumn>.Create;
    try
      for var I := 0 to LRes.RowCount - 1 do
      begin
        LCol := Default(TExcelLinkColumn);
        LCol.Id := StrToIntDef(LRes.Rows[I][0], 0);
        LCol.SheetId := StrToIntDef(LRes.Rows[I][1], 0);
        LCol.ExcelHeader := LRes.Rows[I][2];
        LCol.DbColumn := LRes.Rows[I][3];
        LCol.DbType := LRes.Rows[I][4];
        LCol.IsPK := LRes.Rows[I][5] = '1';
        LCol.IsNullable := LRes.Rows[I][6] = '1';
        LCol.TransformRule := LRes.Rows[I][7];
        LCol.ValidationRule := LRes.Rows[I][8];
        LCol.Ordinal := StrToIntDef(LRes.Rows[I][9], 0);
        LCols.Add(LCol);
      end;
      ASheet.Columns := LCols.ToArray;
    finally
      LCols.Free;
    end;
  finally
    LRes.Free;
  end;
end;

procedure TExcelLinkRegistry.LoadSheetsFor(var ALink: TExcelLink);
var
  LRes: TQueryResult;
  LSheets: TList<TExcelLinkSheet>;
  LSh: TExcelLinkSheet;
begin
  LRes := TSQLiteQuery.Execute(FDB.Handle,
    'SELECT id, link_id, sheet_name, table_name, header_row, data_start_row,' +
    '       query_sql, template_path, output_folder, output_pattern' +
    ' FROM excel_link_sheets WHERE link_id=' + IntToStr(ALink.Id) +
    ' ORDER BY id');
  try
    LSheets := TList<TExcelLinkSheet>.Create;
    try
      for var I := 0 to LRes.RowCount - 1 do
      begin
        LSh := Default(TExcelLinkSheet);
        LSh.Id := StrToIntDef(LRes.Rows[I][0], 0);
        LSh.LinkId := StrToIntDef(LRes.Rows[I][1], 0);
        LSh.SheetName := LRes.Rows[I][2];
        LSh.TableName := LRes.Rows[I][3];
        LSh.HeaderRow := StrToIntDef(LRes.Rows[I][4], 1);
        LSh.DataStartRow := StrToIntDef(LRes.Rows[I][5], 2);
        LSh.QuerySql := LRes.Rows[I][6];
        LSh.TemplatePath := LRes.Rows[I][7];
        LSh.OutputFolder := LRes.Rows[I][8];
        LSh.OutputPattern := LRes.Rows[I][9];
        LoadColumnsFor(LSh);
        LSheets.Add(LSh);
      end;
      ALink.Sheets := LSheets.ToArray;
    finally
      LSheets.Free;
    end;
  finally
    LRes.Free;
  end;
end;

function TExcelLinkRegistry.LoadLinkFromHandle(LinkId: Integer): TExcelLink;
var
  LRes: TQueryResult;
  LPkArr: TJsonArray;
  LPkList: TList<string>;
begin
  Result := Default(TExcelLink);
  LRes := TSQLiteQuery.Execute(FDB.Handle,
    'SELECT id, display_name, excel_path, excel_mtime, excel_size, db_uri,' +
    '       mode, policy, pk_columns, watch_enabled, validation_rules,' +
    '       cumulative_mode, source_tag, COALESCE(auto_sync,0)' +
    ' FROM excel_links WHERE id=' + IntToStr(LinkId));
  try
    if LRes.RowCount = 0 then
    begin
      Exit;
    end;

    Result.Id := StrToIntDef(LRes.Rows[0][0], 0);
    Result.DisplayName := LRes.Rows[0][1];
    Result.ExcelPath := LRes.Rows[0][2];
    Result.ExcelMtime := StrToInt64Def(LRes.Rows[0][3], 0);
    Result.ExcelSize := StrToInt64Def(LRes.Rows[0][4], 0);
    Result.DbUri := LRes.Rows[0][5];
    Result.Mode := StrToMode(LRes.Rows[0][6]);
    Result.Policy := StrToPolicy(LRes.Rows[0][7]);
    Result.WatchEnabled := LRes.Rows[0][9] = '1';
    Result.ValidationRules := LRes.Rows[0][10];
    Result.CumulativeMode := LRes.Rows[0][11] = '1';
    Result.SourceTag := LRes.Rows[0][12];
    Result.AutoSync := LRes.Rows[0][13] = '1';

    if LRes.Rows[0][8] <> '' then
    begin
      try
        LPkArr := TJsonArray.Parse(LRes.Rows[0][8]) as TJsonArray;
        try
          LPkList := TList<string>.Create;
          try
            for var I := 0 to LPkArr.Count - 1 do
              LPkList.Add(LPkArr.S[I]);
            Result.PkColumns := LPkList.ToArray;
          finally
            LPkList.Free;
          end;
        finally
          LPkArr.Free;
        end;
      except
        on E: Exception do
          ODS(llError, '[ExcelLinkRegistry] PK JSON parse failed for link_id=%d: %s',
            [Result.Id, E.Message]);
      end;
    end;

    LoadSheetsFor(Result);
  finally
    LRes.Free;
  end;
end;

function TExcelLinkRegistry.ListAll: TArray<TExcelLink>;
var
  LRes: TQueryResult;
  LList: TList<TExcelLink>;
  LId: Integer;
begin
  Result := nil;
  LRes := TSQLiteQuery.Execute(FDB.Handle,
    'SELECT id FROM excel_links ORDER BY updated_at DESC');
  try
    LList := TList<TExcelLink>.Create;
    try
      for var I := 0 to LRes.RowCount - 1 do
      begin
        LId := StrToIntDef(LRes.Rows[I][0], 0);
        if LId > 0 then
          LList.Add(LoadLinkFromHandle(LId));
      end;
      Result := LList.ToArray;
    finally
      LList.Free;
    end;
  finally
    LRes.Free;
  end;
end;

function TExcelLinkRegistry.ListByDb(const ADbUri: string): TArray<TExcelLink>;
var
  LRes: TQueryResult;
  LList: TList<TExcelLink>;
  LId: Integer;
begin
  Result := nil;
  LRes := TSQLiteQuery.Execute(FDB.Handle,
    'SELECT id FROM excel_links WHERE db_uri=' + Q(ADbUri) +
    ' ORDER BY updated_at DESC');
  try
    LList := TList<TExcelLink>.Create;
    try
      for var I := 0 to LRes.RowCount - 1 do
      begin
        LId := StrToIntDef(LRes.Rows[I][0], 0);
        if LId > 0 then
          LList.Add(LoadLinkFromHandle(LId));
      end;
      Result := LList.ToArray;
    finally
      LList.Free;
    end;
  finally
    LRes.Free;
  end;
end;

function TExcelLinkRegistry.GetById(AId: Integer): TExcelLink;
begin
  Result := LoadLinkFromHandle(AId);
end;

function TExcelLinkRegistry.FindByExcelPath(const APath: string): TArray<TExcelLink>;
var
  LRes: TQueryResult;
  LList: TList<TExcelLink>;
  LId: Integer;
begin
  Result := nil;
  LRes := TSQLiteQuery.Execute(FDB.Handle,
    'SELECT id FROM excel_links WHERE excel_path=' + Q(APath));
  try
    LList := TList<TExcelLink>.Create;
    try
      for var I := 0 to LRes.RowCount - 1 do
      begin
        LId := StrToIntDef(LRes.Rows[I][0], 0);
        if LId > 0 then
          LList.Add(LoadLinkFromHandle(LId));
      end;
      Result := LList.ToArray;
    finally
      LList.Free;
    end;
  finally
    LRes.Free;
  end;
end;

procedure TExcelLinkRegistry.SaveColumns(ASheetId: Integer; const ACols: TArray<TExcelLinkColumn>);
var
  C: TExcelLinkColumn;
  LSQL: string;
begin
  FDB.Execute('DELETE FROM excel_link_columns WHERE sheet_id=' + IntToStr(ASheetId));
  for C in ACols do
  begin
    LSQL :=
      'INSERT INTO excel_link_columns (sheet_id, excel_header, db_column, db_type,' +
      ' is_pk, is_nullable, transform_rule, validation_rule, ordinal) VALUES (' +
      IntToStr(ASheetId) + ',' +
      Q(C.ExcelHeader) + ',' + Q(C.DbColumn) + ',' + Q(C.DbType) + ',' +
      IntToStr(Ord(C.IsPK)) + ',' + IntToStr(Ord(C.IsNullable)) + ',' +
      Q(C.TransformRule) + ',' + Q(C.ValidationRule) + ',' +
      IntToStr(C.Ordinal) + ')';
    FDB.Execute(LSQL);
  end;
end;

procedure TExcelLinkRegistry.SaveSheets(ALinkId: Integer; const ASheets: TArray<TExcelLinkSheet>);
var
  LSh: TExcelLinkSheet;
  LSQL: string;
  LSheetId: Integer;
begin
  FDB.Execute('DELETE FROM excel_link_sheets WHERE link_id=' + IntToStr(ALinkId));
  for LSh in ASheets do
  begin
    LSQL :=
      'INSERT INTO excel_link_sheets (link_id, sheet_name, table_name,' +
      ' header_row, data_start_row, query_sql, template_path,' +
      ' output_folder, output_pattern) VALUES (' +
      IntToStr(ALinkId) + ',' + Q(LSh.SheetName) + ',' + Q(LSh.TableName) + ',' +
      IntToStr(LSh.HeaderRow) + ',' + IntToStr(LSh.DataStartRow) + ',' +
      Q(LSh.QuerySql) + ',' + Q(LSh.TemplatePath) + ',' +
      Q(LSh.OutputFolder) + ',' + Q(LSh.OutputPattern) + ')';
    FDB.Execute(LSQL);
    LSheetId := FDB.LastInsertRowId;
    if Length(LSh.Columns) > 0 then
      SaveColumns(LSheetId, LSh.Columns);
  end;
end;

function TExcelLinkRegistry.Save(const ALink: TExcelLink): Integer;
var
  LSQL: string;
  LPkJson: string;
  LPkArr: TJsonArray;
  S: string;
  LInTransaction: Boolean;
begin
  { 주의: Result 초기화를 두지 않는다 — 아래 INSERT/UPDATE 두 갈래가 모두 Result 를 정한다
    (컴파일러도 그렇게 판정해 H2077 을 냈다). }

  { PK 컬럼을 JSON 배열로 직렬화 }
  LPkJson := '';
  if Length(ALink.PkColumns) > 0 then
  begin
    LPkArr := TJsonArray.Create;
    try
      for S in ALink.PkColumns do
        LPkArr.Add(S);
      LPkJson := LPkArr.ToJSON;
    finally
      LPkArr.Free;
    end;
  end;

  { INSERT/UPDATE + SaveSheets + SaveColumns 를 한 트랜잭션으로 묶음. 중간 실패 시
    부분 저장 (link 있고 sheet 없거나 column 일부만) 방지. }
  LInTransaction := False;
  try
    FDB.Execute('BEGIN');
    LInTransaction := True;

    if ALink.Id = 0 then
    begin
      LSQL :=
        'INSERT INTO excel_links (display_name, excel_path, excel_mtime, excel_size,' +
        ' db_uri, mode, policy, pk_columns, watch_enabled, validation_rules,' +
        ' cumulative_mode, source_tag, auto_sync) VALUES (' +
        Q(ALink.DisplayName) + ',' + Q(ALink.ExcelPath) + ',' +
        IntToStr(ALink.ExcelMtime) + ',' + IntToStr(ALink.ExcelSize) + ',' +
        Q(ALink.DbUri) + ',' + Q(ModeToStr(ALink.Mode)) + ',' +
        Q(PolicyToStr(ALink.Policy)) + ',' + Q(LPkJson) + ',' +
        IntToStr(Ord(ALink.WatchEnabled)) + ',' + Q(ALink.ValidationRules) + ',' +
        IntToStr(Ord(ALink.CumulativeMode)) + ',' + Q(ALink.SourceTag) + ',' +
        IntToStr(Ord(ALink.AutoSync)) + ')';
      FDB.Execute(LSQL);
      Result := FDB.LastInsertRowId;
    end
    else
    begin
      LSQL :=
        'UPDATE excel_links SET ' +
        'display_name=' + Q(ALink.DisplayName) + ',' +
        'excel_path=' + Q(ALink.ExcelPath) + ',' +
        'excel_mtime=' + IntToStr(ALink.ExcelMtime) + ',' +
        'excel_size=' + IntToStr(ALink.ExcelSize) + ',' +
        'db_uri=' + Q(ALink.DbUri) + ',' +
        'mode=' + Q(ModeToStr(ALink.Mode)) + ',' +
        'policy=' + Q(PolicyToStr(ALink.Policy)) + ',' +
        'pk_columns=' + Q(LPkJson) + ',' +
        'watch_enabled=' + IntToStr(Ord(ALink.WatchEnabled)) + ',' +
        'validation_rules=' + Q(ALink.ValidationRules) + ',' +
        'cumulative_mode=' + IntToStr(Ord(ALink.CumulativeMode)) + ',' +
        'source_tag=' + Q(ALink.SourceTag) + ',' +
        'auto_sync=' + IntToStr(Ord(ALink.AutoSync)) + ',' +
        'updated_at=datetime(''now'',''localtime'')' +
        ' WHERE id=' + IntToStr(ALink.Id);
      FDB.Execute(LSQL);
      Result := ALink.Id;
    end;

    if Length(ALink.Sheets) > 0 then
      SaveSheets(Result, ALink.Sheets);

    FDB.Execute('COMMIT');
    LInTransaction := False;
  except
    if LInTransaction then
    begin
      { fail-safe: ROLLBACK 자체 실패해도 connection 상태 정리는 시도 }
      try
        FDB.Execute('ROLLBACK');
      except
        { 의도적 무시 — SQLite 가 이미 auto-abort 했으면 여기서 실패하는 것이 정상이고,
          여기서 예외가 새면 아래로 이어질 원본 예외가 가려진다. }
      end;
    end;
    raise;
  end;
end;

procedure TExcelLinkRegistry.Delete(AId: Integer);
begin
  { CASCADE 가 시트/컬럼/히스토리도 삭제 }
  FDB.Execute('DELETE FROM excel_links WHERE id=' + IntToStr(AId));
end;

procedure TExcelLinkRegistry.UpdateMtime(AId: Integer; AMtime, ASize: Int64);
begin
  FDB.Execute(
    'UPDATE excel_links SET excel_mtime=' + IntToStr(AMtime) +
    ', excel_size=' + IntToStr(ASize) +
    ', updated_at=datetime(''now'',''localtime'')' +
    ' WHERE id=' + IntToStr(AId));
end;

procedure TExcelLinkRegistry.RecordHistory(ALinkId: Integer; const ADirection: string;
  AInserted: Integer;
  AUpdated: Integer;
  ADeleted: Integer;
  ARejected: Integer;
  const AStatus, AMessage: string);
begin
  FDB.Execute(
    'INSERT INTO excel_link_history (link_id, direction, rows_inserted,' +
    ' rows_updated, rows_deleted, rows_rejected, status, message) VALUES (' +
    IntToStr(ALinkId) + ',' + Q(ADirection) + ',' +
    IntToStr(AInserted) + ',' + IntToStr(AUpdated) + ',' +
    IntToStr(ADeleted) + ',' + IntToStr(ARejected) + ',' +
    Q(AStatus) + ',' + Q(AMessage) + ')');
end;

function TExcelLinkRegistry.GetRecentHistory(ALinkId: Integer; ALimit: Integer): TArray<TExcelLinkHistory>;
var
  LRes: TQueryResult;
  LList: TList<TExcelLinkHistory>;
  H: TExcelLinkHistory;
begin
  Result := nil;
  LRes := TSQLiteQuery.Execute(FDB.Handle,
    'SELECT id, link_id, ts, direction, rows_inserted, rows_updated,' +
    ' rows_deleted, rows_rejected, status, message' +
    ' FROM excel_link_history WHERE link_id=' + IntToStr(ALinkId) +
    ' ORDER BY ts DESC LIMIT ' + IntToStr(ALimit));
  try
    LList := TList<TExcelLinkHistory>.Create;
    try
      for var I := 0 to LRes.RowCount - 1 do
      begin
        H := Default(TExcelLinkHistory);
        H.Id := StrToIntDef(LRes.Rows[I][0], 0);
        H.LinkId := StrToIntDef(LRes.Rows[I][1], 0);
        H.Ts := LRes.Rows[I][2];
        H.Direction := LRes.Rows[I][3];
        H.RowsInserted := StrToIntDef(LRes.Rows[I][4], 0);
        H.RowsUpdated := StrToIntDef(LRes.Rows[I][5], 0);
        H.RowsDeleted := StrToIntDef(LRes.Rows[I][6], 0);
        H.RowsRejected := StrToIntDef(LRes.Rows[I][7], 0);
        H.Status := LRes.Rows[I][8];
        H.Message := LRes.Rows[I][9];
        LList.Add(H);
      end;
      Result := LList.ToArray;
    finally
      LList.Free;
    end;
  finally
    LRes.Free;
  end;
end;

function TExcelLinkRegistry.MigrateFromLegacy: Integer;
begin
  { 기존 Data.Excel.ImportManifest (json) → excel-links.db 마이그레이션.
    구현은 후속 — 현재는 placeholder. 사용자가 처음 허브 사용 시 안내 메시지로
    "기존 매핑은 그대로 작동, 새 가져오기는 허브 통해 진행하세요" 표시.
    필요 시 Data.Excel.ImportManifest.Instance.List 순회하며 Save() 호출. }
  Result := 0;
end;

{$ENDREGION}

end.
