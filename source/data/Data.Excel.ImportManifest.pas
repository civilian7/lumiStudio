/// <summary>
///   Excel Smart Import — Phase 4: persistence of the import manifest.
///   Saves file path/hash/PK mapping in userdata/config/excel_imports.json.
///   When the user imports the same file again, it is matched and triggers diff sync.
/// </summary>
unit Data.Excel.ImportManifest;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  Data.Sql.Provider,
  Data.Excel.SchemaInferrer;
{$ENDREGION}

type
  /// <summary>
  ///   Manifest column information — keeps the mapping as it was at import time.
  /// </summary>
  TManifestColumn = record
    SourceColumnIndex: Integer;
    Name: string;
    DbType: string;
    IsPrimaryKey: Boolean;
  end;

  /// <summary>
  ///   Manifest table (= sheet) information.
  /// </summary>
  TManifestTable = record
    SheetName: string;
    TableName: string;
    HeaderRow: Integer;
    PKColumn: string;            // if empty, diff is not possible (only full replacement)
    Columns: TArray<TManifestColumn>;
    /// <summary>Table name, quoted including the schema, to put into SQL as is. Filled by
/// <see cref="WithActualNames"/>.</summary>
    TableSql: string;
    /// <summary>A copy with table and column names replaced by the actual names in the database (by the rules of
/// <c>TActualNames</c>).</summary>
    function WithActualNames(const AProvider: IDatabaseProvider): TManifestTable;
  end;

  /// <summary>
  ///   Import record of one workbook.
  /// </summary>
  TManifestEntry = record
    Id: string;                  // GUID
    FilePath: string;
    FileHash: string;            // SHA256 — for change detection (optional — on sync, if the hash differs the diff proceeds)
    LastImported: TDateTime;
    TargetDbPath: string;
    TargetDialect: string;
    Tables: TArray<TManifestTable>;
  end;

  /// <summary>Manifest of the Excel import history. Keeps the imported file path, hash and last import
/// information per target DB in excel_imports.json in the settings folder.</summary>
  TExcelImportManifest = class
  strict private
    class var FInstance: TExcelImportManifest;
    class constructor Create;
    class destructor Destroy;
  private
    FFilePath: string;
    FEntries: TList<TManifestEntry>;
    FLoaded: Boolean;
    procedure EnsureLoaded;
    procedure DoLoad;
    procedure DoSave;
    function ToEntry(const APlan: TImportPlan; const ATargetDbPath: string): TManifestEntry;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Single process-wide instance. Created at class initialization and freed at finalization.</summary>
    class property Instance: TExcelImportManifest read FInstance;

    /// <summary>
    ///   Adds or updates the manifest after a successful import (same file path + DB).
    /// </summary>
    procedure SavePlan(const APlan: TImportPlan; const ATargetDbPath: string);
    /// <summary>
    ///   Matches file path + active DB. If there is none, Result.Id = ''.
    /// </summary>
    function FindByFile(const AFilePath, ATargetDbPath: string): TManifestEntry;
    /// <summary>
    ///   Removes a manifest entry.
    /// </summary>
    procedure RemoveEntry(const AId: string);
    /// <summary>
    ///   The full list (for the management dialog).
    /// </summary>
    function List: TArray<TManifestEntry>;
    /// <summary>
    ///   Forced reload.
    /// </summary>
    procedure Reload;
  end;

implementation

{$REGION 'uses'}
uses
  System.Hash.Crypto,
  System.Hash.IO,
  System.IOUtils,
  System.DateUtils,
  System.AppInfo,
  Data.Sql.ActualNames;
{$ENDREGION}

{$REGION 'TManifestTable'}
function TManifestTable.WithActualNames(const AProvider: IDatabaseProvider): TManifestTable;
begin
  Result := Self;
  var Parts := TActualNames.Locate(AProvider, TableName);
  Result.TableName := string.Join('.', Parts);
  Result.TableSql := TActualNames.Reference(AProvider.Dialect, Parts);
  Result.Columns := Copy(Columns);

  var Names: TArray<string> := [PKColumn];
  for var Column in Columns do
    Names := Names + [Column.Name];
  Names := TActualNames.ColumnsAmong(AProvider, TActualNames.KnownColumns(AProvider, Parts), Names);
  Result.PKColumn := Names[0];
  for var I := 0 to High(Columns) do
    Result.Columns[I].Name := Names[I + 1];
end;
{$ENDREGION}

{$REGION 'TExcelImportManifest'}
class constructor TExcelImportManifest.Create;
begin
  FInstance := TExcelImportManifest.Create;
end;

class destructor TExcelImportManifest.Destroy;
begin
  FreeAndNil(FInstance);
end;

constructor TExcelImportManifest.Create;
begin
  inherited;

  FEntries := TList<TManifestEntry>.Create;
  FFilePath := TPath.Combine(TAppInfo.Paths.Config, 'excel_imports.json');
  FLoaded := False;
end;

destructor TExcelImportManifest.Destroy;
begin
  FEntries.Free;

  inherited;
end;

procedure TExcelImportManifest.EnsureLoaded;
begin
  if not FLoaded then
    DoLoad;
end;

procedure TExcelImportManifest.DoLoad;
var
  LRoot: TJsonObject;
  LArr: TJsonArray;
  LObj, LTblObj, LColObj: TJsonObject;
  LEntry: TManifestEntry;
  LTbl: TManifestTable;
  LCol: TManifestColumn;
  LTblArr, LColArr: TJsonArray;
begin
  FEntries.Clear;
  FLoaded := True;
  if not TFile.Exists(FFilePath) then
    Exit;

  try
    LRoot := TJsonObject.Parse(TFile.ReadAllText(FFilePath, TEncoding.UTF8)) as TJsonObject;
  except
    Exit;
  end;

  try
    if not LRoot.Contains('imports') then
      Exit;

    LArr := LRoot.A['imports'];
    for var I := 0 to LArr.Count - 1 do
    begin
      LObj := LArr.O[I];
      LEntry := Default(TManifestEntry);
      LEntry.Id := LObj.S['id'];
      LEntry.FilePath := LObj.S['filePath'];
      LEntry.FileHash := LObj.S['fileHash'];
      try
        LEntry.LastImported := ISO8601ToDate(LObj.S['lastImported']);
      except
        LEntry.LastImported := Now;
      end;

      LEntry.TargetDbPath := LObj.S['targetDbPath'];
      LEntry.TargetDialect := LObj.S['targetDialect'];

      if LObj.Contains('tables') then
      begin
        LTblArr := LObj.A['tables'];
        SetLength(LEntry.Tables, LTblArr.Count);
        for var T := 0 to LTblArr.Count - 1 do
        begin
          LTblObj := LTblArr.O[T];
          LTbl := Default(TManifestTable);
          LTbl.SheetName := LTblObj.S['sheetName'];
          LTbl.TableName := LTblObj.S['tableName'];
          LTbl.HeaderRow := LTblObj.I['headerRow'];
          LTbl.PKColumn := LTblObj.S['pkColumn'];
          if LTblObj.Contains('columns') then
          begin
            LColArr := LTblObj.A['columns'];
            SetLength(LTbl.Columns, LColArr.Count);
            for var C := 0 to LColArr.Count - 1 do
            begin
              LColObj := LColArr.O[C];
              LCol.SourceColumnIndex := LColObj.I['sourceColumnIndex'];
              LCol.Name := LColObj.S['name'];
              LCol.DbType := LColObj.S['dbType'];
              LCol.IsPrimaryKey := LColObj.B['isPrimaryKey'];
              LTbl.Columns[C] := LCol;
            end;
          end;
          LEntry.Tables[T] := LTbl;
        end;
      end;
      FEntries.Add(LEntry);
    end;
  finally
    LRoot.Free;
  end;
end;

procedure TExcelImportManifest.DoSave;
var
  LRoot: TJsonObject;
  LArr, LTblArr, LColArr: TJsonArray;
  LObj, LTblObj, LColObj: TJsonObject;
  LDir: string;
begin
  LRoot := TJsonObject.Create;
  try
    LArr := LRoot.A['imports'];
    for var E in FEntries do
    begin
      LObj := LArr.AddObject;
      LObj.S['id'] := E.Id;
      LObj.S['filePath'] := E.FilePath;
      LObj.S['fileHash'] := E.FileHash;
      LObj.S['lastImported'] := DateToISO8601(E.LastImported);
      LObj.S['targetDbPath'] := E.TargetDbPath;
      LObj.S['targetDialect'] := E.TargetDialect;

      LTblArr := LObj.A['tables'];
      for var T in E.Tables do
      begin
        LTblObj := LTblArr.AddObject;
        LTblObj.S['sheetName'] := T.SheetName;
        LTblObj.S['tableName'] := T.TableName;
        LTblObj.I['headerRow'] := T.HeaderRow;
        LTblObj.S['pkColumn'] := T.PKColumn;
        LColArr := LTblObj.A['columns'];
        for var C in T.Columns do
        begin
          LColObj := LColArr.AddObject;
          LColObj.I['sourceColumnIndex'] := C.SourceColumnIndex;
          LColObj.S['name'] := C.Name;
          LColObj.S['dbType'] := C.DbType;
          LColObj.B['isPrimaryKey'] := C.IsPrimaryKey;
        end;
      end;
    end;

    LDir := TPath.GetDirectoryName(FFilePath);
    if not TDirectory.Exists(LDir) then
      TDirectory.CreateDirectory(LDir);

    TFile.WriteAllText(FFilePath, LRoot.ToJSON(False), TEncoding.UTF8);
  finally
    LRoot.Free;
  end;
end;

function TExcelImportManifest.ToEntry(const APlan: TImportPlan; const ATargetDbPath: string): TManifestEntry;
var
  LBytes: TBytes;
begin
  Result := Default(TManifestEntry);
  Result.Id := TGUID.NewGuid.ToString;
  Result.FilePath := APlan.SourceWorkbook.FilePath;
  Result.LastImported := Now;
  Result.TargetDbPath := ATargetDbPath;
  Result.TargetDialect := APlan.TargetDialect;

  { 파일 해시 — SHA256 (변경 감지) }
  try
    LBytes := TFile.ReadAllBytes(APlan.SourceWorkbook.FilePath);
    Result.FileHash := THashIO.DigestStringHex(daSHA256, TEncoding.UTF8.GetString(LBytes));
  except
    Result.FileHash := '';
  end;

  SetLength(Result.Tables, Length(APlan.Tables));
  for var I := 0 to High(APlan.Tables) do
  begin
    var T := APlan.Tables[I];
    Result.Tables[I].SheetName := T.OriginalSheetName;
    Result.Tables[I].TableName := T.Name;
    Result.Tables[I].HeaderRow := T.HeaderRow;

    SetLength(Result.Tables[I].Columns, Length(T.Columns));
    for var J := 0 to High(T.Columns) do
    begin
      Result.Tables[I].Columns[J].SourceColumnIndex := T.Columns[J].SourceColumnIndex;
      Result.Tables[I].Columns[J].Name := T.Columns[J].Name;
      Result.Tables[I].Columns[J].DbType := T.Columns[J].DbType;
      Result.Tables[I].Columns[J].IsPrimaryKey := T.Columns[J].IsPrimaryKey;
      if T.Columns[J].IsPrimaryKey and (Result.Tables[I].PKColumn = '') then
        Result.Tables[I].PKColumn := T.Columns[J].Name;
    end;
  end;
end;

procedure TExcelImportManifest.SavePlan(const APlan: TImportPlan; const ATargetDbPath: string);
var
  LNew: TManifestEntry;
  LFound: Boolean;
begin
  EnsureLoaded;
  LNew := ToEntry(APlan, ATargetDbPath);
  LFound := False;
  for var I := 0 to FEntries.Count - 1 do
    if SameText(FEntries[I].FilePath, APlan.SourceWorkbook.FilePath) and SameText(FEntries[I].TargetDbPath, ATargetDbPath) then
    begin
      LNew.Id := FEntries[I].Id;  // 기존 ID 유지
      FEntries[I] := LNew;
      LFound := True;
      Break;
    end;

  if not LFound then
    FEntries.Add(LNew);

  DoSave;
end;

function TExcelImportManifest.FindByFile(const AFilePath, ATargetDbPath: string): TManifestEntry;
begin
  Result := Default(TManifestEntry);
  EnsureLoaded;
  for var E in FEntries do
    if SameText(E.FilePath, AFilePath) and SameText(E.TargetDbPath, ATargetDbPath) then
      Exit(E);
end;

procedure TExcelImportManifest.RemoveEntry(const AId: string);
begin
  EnsureLoaded;
  for var I := FEntries.Count - 1 downto 0 do
    if SameText(FEntries[I].Id, AId) then
    begin
      FEntries.Delete(I);
      DoSave;
      Exit;
    end;
end;

function TExcelImportManifest.List: TArray<TManifestEntry>;
begin
  EnsureLoaded;
  Result := FEntries.ToArray;
end;

procedure TExcelImportManifest.Reload;
begin
  FLoaded := False;
  DoLoad;
end;

{$ENDREGION}

end.
