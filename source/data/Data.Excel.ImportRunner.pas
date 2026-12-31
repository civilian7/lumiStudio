/// <summary>
///   Excel Smart Import — applies the reviewed Plan to the actual DB.
///   CREATE TABLE + INSERT (data read with Data.Excel.Xlsx.Api) + adds FK constraints.
///   Supports a progress callback, transactions and partial rollback on error.
/// </summary>
unit Data.Excel.ImportRunner;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.Sql.Provider,
  Data.Excel.Analyzer,
  Data.Excel.SchemaInferrer,
  Data.Excel.Xlsx.Api;
{$ENDREGION}

type
  TExcelImportProgress = reference to procedure(const APhase: string; ATableIdx, ATableTotal, ARowIdx, ARowTotal: Integer);

  /// <summary>Holds the import result. The failure reason is in Error.</summary>
  TExcelImportResult = record
    Success: Boolean;
    Error: string;
    TablesCreated: Integer;
    RowsInserted: Int64;
  end;

  /// <summary>Applies the reviewed import plan to the DB (creates tables, inserts rows, adds FKs).</summary>
  TExcelImportRunner = class
  private
    class function  BuildCreateTableSQL(const ATable: TInferredTable; ADialect: ISQLDialect): string; static;
    class procedure InsertSheetData(AProvider: IDatabaseProvider; ABook: HXlsxBook; const ATable: TInferredTable; const AOnProgress: TExcelImportProgress; ATableIdx, ATableTotal: Integer; out ARowsInserted: Int64); static;
    class function  MapType(const ADbType: string; AMaxLen: Integer; const ADialectName: string): string; static;
    class function  IsLongText(AMaxLen: Integer; const ADialectName: string): Boolean; static;
    class function  NumberedColumn(const ATable: TInferredTable): Integer; static;
    class function  OracleNumbers(const ADialect: ISQLDialect): Boolean; static;
    class function  ReadCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer): string; static;
  public
    /// <summary>Turns cell text into the SQL literal to put into a column of that type. Empty text is NULL.</summary>
    /// <param name="ADbType">INTEGER, REAL, BOOLEAN, DATE, TEXT. A date is in the form yyyy-mm-dd or
    /// yyyy-mm-dd hh:nn:ss.</param>
    /// <param name="AMaxLen">Number of characters of a TEXT column; 0 means no limit.</param>
    /// <exception cref="EConvertError">Text that is not in numeric form for a numeric column.</exception>
    class function SqlLiteral(const AValue, ADbType: string; AMaxLen: Integer; const ADialect: ISQLDialect): string; static;
    /// <summary>Creates the tables of the plan in one transaction, fills the rows and then adds the FKs. On failure
/// it rolls back and fills Error.</summary>
    class function Run(AProvider: IDatabaseProvider; const APlan: TImportPlan; const AOnProgress: TExcelImportProgress = nil): TExcelImportResult; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.StrUtils,
  System.Generics.Collections,
  System.Lang,
  Data.Sql.ActualNames,
  Data.Sql.Connection.Common;
{$ENDREGION}

resourcestring
  SExcelImportNotNumber = '숫자 열에 숫자가 아닌 값이 있습니다: "%s"';

{$REGION 'TExcelImportRunner'}

class function TExcelImportRunner.MapType(const ADbType: string; AMaxLen: Integer; const ADialectName: string): string;
var
  LDialect: string;
begin
  LDialect := LowerCase(ADialectName);

  if SameText(ADbType, 'INTEGER') then
  begin
    if (LDialect = 'mysql') or (LDialect = 'mariadb') then
      Result := 'BIGINT'
    else
    if LDialect = 'oracle' then
      Result := 'NUMBER(19)'
    else
    { INTEGER of SQL Server and PostgreSQL ends at 2147483647 }
    if (LDialect = 'mssql') or (LDialect = 'postgresql') or (LDialect = 'firebird') then
      Result := 'BIGINT'
    else
      Result := 'INTEGER';
  end
  else
  if SameText(ADbType, 'REAL') then
  begin
    if (LDialect = 'mysql') or (LDialect = 'mariadb') then
      Result := 'DOUBLE'
    else
    if LDialect = 'mssql' then
      Result := 'FLOAT'
    else
    if LDialect = 'oracle' then
      Result := 'BINARY_DOUBLE'
    else
    if (LDialect = 'postgresql') or (LDialect = 'firebird') then
      Result := 'DOUBLE PRECISION'
    else
      Result := 'REAL';
  end
  else
  if SameText(ADbType, 'BOOLEAN') then
  begin
    if LDialect = 'mssql' then
      Result := 'BIT'
    else
    if LDialect = 'oracle' then
      Result := 'NUMBER(1)'
    else
    if LDialect = 'mysql' then
      Result := 'TINYINT(1)'
    else
    { BOOLEAN came with 3.0 }
    if LDialect = 'firebird' then
      Result := 'SMALLINT'
    else
      Result := 'BOOLEAN';
  end
  else
  if SameText(ADbType, 'DATE') then
  begin
    { TIMESTAMP of SQL Server is no date but a row version, and that of MySQL ends in 2038 }
    if LDialect = 'mssql' then
      Result := 'DATETIME2'
    else
    if (LDialect = 'mysql') or (LDialect = 'mariadb') then
      Result := 'DATETIME'
    else
      Result := 'TIMESTAMP';
  end
  else // TEXT
  begin
    var LIsLong := IsLongText(AMaxLen, LDialect);
    if LDialect = 'mssql' then
      Result := if LIsLong then 'NVARCHAR(MAX)' else Format('NVARCHAR(%d)', [AMaxLen])
    else
    if LDialect = 'oracle' then
      Result := if LIsLong then 'CLOB' else Format('VARCHAR2(%d CHAR)', [AMaxLen])
    else
    if (LDialect = 'mysql') or (LDialect = 'mariadb') then
      Result := if LIsLong then 'LONGTEXT' else Format('VARCHAR(%d)', [AMaxLen])
    else
    if (LDialect = 'firebird') and LIsLong then
      Result := 'BLOB SUB_TYPE TEXT'
    else
    if (LDialect = 'sqlite') or LIsLong then
      Result := 'TEXT'
    else
      Result := Format('VARCHAR(%d)', [AMaxLen]);
  end;
end;

{ a text longer than a VARCHAR of the server holds. That of Oracle is 4000 bytes, three to a Korean letter }
class function TExcelImportRunner.IsLongText(AMaxLen: Integer; const ADialectName: string): Boolean;
begin
  Result := (AMaxLen <= 0) or (AMaxLen > (if SameText(ADialectName, 'oracle') then 1333 else 4000));
end;

class function TExcelImportRunner.SqlLiteral(const AValue, ADbType: string; AMaxLen: Integer; const ADialect: ISQLDialect): string;
begin
  if AValue = '' then
    Exit('NULL');

  var LDialect := if Assigned(ADialect) then LowerCase(ADialect.DialectName) else '';
  if SameText(ADbType, 'INTEGER') or SameText(ADbType, 'REAL') then
  begin
    var LTrim := AValue.Trim;
    if LTrim = '' then
      Exit('NULL');

    { 주의: <b>숫자 꼴인지 확인한 뒤에만</b> SQL 에 그대로 넣는다. 따옴표 없이 들어가는 자리라, 셀에
      숫자가 아닌 글자가 있으면 그것이 곧 SQL 이 된다 — 셀이 "0 --" 이면 UPDATE 의 WHERE 가 주석이 되어 표 전체가 바뀌었다.
      꼴이 맞으면 글자를 고치지 않고 그대로 쓴다(다시 쓰면 자릿수가 달라질 수 있다). }
    if not TExcelAnalyzer.IsPlainNumber(LTrim) then
      raise EConvertError.Create(SRes(@SExcelImportNotNumber, [Copy(LTrim, 1, 60)]));
    Exit(LTrim);
  end;

  if SameText(ADbType, 'BOOLEAN') then
  begin
    Result := if TArray.Contains<string>(['true', 'y', '1', 't', 'yes'], AValue.Trim.ToLower) then '1' else '0';
    { PostgreSQL takes no number for a boolean, but reads a literal as the type of the column }
    if LDialect = 'postgresql' then
      Result := '''' + Result + '''';
    Exit;
  end;

  if not Assigned(ADialect) then
    Exit(QuotedStr(AValue));

  { Oracle reads a plain literal by the date format of the session }
  if SameText(ADbType, 'DATE') and (LDialect = 'oracle') then
  begin
    var LText := AValue.Trim.Replace('T', ' ');
    if (Length(LText) >= 10) and (LText[5] = '-') and (LText[8] = '-') then
      Exit('TO_TIMESTAMP(' + ADialect.QuoteLiteral(LText) + ', ''' +
        (if Length(LText) > 10 then 'YYYY-MM-DD HH24:MI:SS.FF' else 'YYYY-MM-DD') + ''')');
  end;

  { a literal of Oracle ends at 4000 bytes; the rows of one INSERT are to have one type }
  if SameText(ADbType, 'TEXT') and (LDialect = 'oracle') and IsLongText(AMaxLen, LDialect) then
  begin
    Result := '';
    var LStart := 1;
    while LStart <= Length(AValue) do
    begin
      var LCount := 1000;
      { not between the halves of one letter }
      if (LStart + LCount <= Length(AValue)) and (Ord(AValue[LStart + LCount - 1]) and $FC00 = $D800) then
        Dec(LCount);
      Result := Result + (if Result = '' then '' else ' || ') + 'TO_CLOB(' + ADialect.QuoteLiteral(Copy(AValue, LStart, LCount)) + ')';
      Inc(LStart, LCount);
    end;
    Exit;
  end;
  Result := ADialect.QuoteLiteral(AValue);
end;

{ the column whose numbers the server gives when a program adds rows later; -1: none }
class function TExcelImportRunner.NumberedColumn(const ATable: TInferredTable): Integer;
begin
  Result := -1;
  for var I := 0 to High(ATable.Columns) do
    if ATable.Columns[I].IsPrimaryKey and ATable.Columns[I].IsAutoIncrement and SameText(ATable.Columns[I].DbType, 'INTEGER') then
      Exit(I);
end;

{ Oracle numbers columns from 12c on, as it has FETCH FIRST }
class function TExcelImportRunner.OracleNumbers(const ADialect: ISQLDialect): Boolean;
begin
  Result := ADialect.BuildSelectLimit('SELECT 1 FROM DUAL', 1).Contains('FETCH');
end;

class function TExcelImportRunner.BuildCreateTableSQL(const ATable: TInferredTable; ADialect: ISQLDialect): string;
var
  LSB: TStringBuilder;
  LFirst: Boolean;
  LDialectName: string;
begin
  LDialectName := ADialect.DialectName;
  LSB := TStringBuilder.Create;
  try
    LSB.Append('CREATE TABLE ');
    LSB.Append(ADialect.QuoteIdentifier(ATable.Name));
    LSB.AppendLine(' (');

    LFirst := True;
    for var C in ATable.Columns do
    begin
      if not LFirst then
        LSB.AppendLine(',');

      LFirst := False;
      LSB.Append('  ');
      LSB.Append(ADialect.QuoteIdentifier(C.Name));
      LSB.Append(' ');
      LSB.Append(MapType(C.DbType, C.DbTypeMaxLen, LDialectName));
      if C.IsPrimaryKey and C.IsAutoIncrement and SameText(C.DbType, 'INTEGER') then
      begin
        if SameText(LDialectName, 'sqlite') then
          LSB.Append(' PRIMARY KEY AUTOINCREMENT')
        else
        if (LowerCase(LDialectName) = 'mysql') or (LowerCase(LDialectName) = 'mariadb') then
          LSB.Append(' AUTO_INCREMENT PRIMARY KEY')
        else
        if LowerCase(LDialectName) = 'mssql' then
          LSB.Append(' IDENTITY(1,1) PRIMARY KEY')
        else
        if LowerCase(LDialectName) = 'postgresql' then
          LSB.Append(' GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY')
        else
        if (LowerCase(LDialectName) = 'oracle') and OracleNumbers(ADialect) then
          LSB.Append(' GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY')
        else
        { 2.5 numbers no column; it also wants a key to say that it is never NULL }
        if SameText(LDialectName, TDialects.Firebird) then
          LSB.Append(if ADialect.AutoIncrementSQL <> '' then ' ' + ADialect.AutoIncrementSQL + ' PRIMARY KEY' else ' NOT NULL PRIMARY KEY')
        else
          LSB.Append(' PRIMARY KEY');
      end
      else
      if C.IsPrimaryKey then
        LSB.Append(if SameText(LDialectName, TDialects.Firebird) then ' NOT NULL PRIMARY KEY' else ' PRIMARY KEY')
      else
      if not C.IsNullable then
        LSB.Append(' NOT NULL');

      { no server but SQLite and PostgreSQL indexes a long text, and SQL Server takes one NULL only }
      if C.IsUnique and not C.IsPrimaryKey and
        not (SameText(C.DbType, 'TEXT') and ((C.DbTypeMaxLen <= 0) or (C.DbTypeMaxLen > 400)) and
          not MatchText(LDialectName, ['sqlite', 'postgresql'])) and
        not (C.IsNullable and SameText(LDialectName, 'mssql')) then
        LSB.Append(' UNIQUE');
    end;

    LSB.AppendLine;
    LSB.Append(')');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

class function TExcelImportRunner.ReadCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer): string;
begin
  { 주의: 긴 셀은 큰 버퍼로 다시 읽는다 — 4096자 버퍼만 쓰면 긴 셀이 빈 값이 되어 NULL 로 들어가거나, 키 셀이면 그 행이
    "엑셀에 없는 행"이 되어 지워졌다. }
  Result := TExcelAnalyzer.ReadCellAsString(ASheet, ARow, ACol);
end;

class procedure TExcelImportRunner.InsertSheetData(
  AProvider: IDatabaseProvider; ABook: HXlsxBook;
  const ATable: TInferredTable;
  const AOnProgress: TExcelImportProgress;
  ATableIdx, ATableTotal: Integer;
  out ARowsInserted: Int64);
const
  BATCH_SIZE = 500;
var
  LSheet: HXlsxSheet;
  LDialect: ISQLDialect;
  LCols: TArray<string>;
  LSB: TStringBuilder;
  LValSB: TStringBuilder;
  LRowsInBatch: Integer;
  LCellType: Integer;
  LValue: string;
  LFirstRow, LFirstCol: Boolean;
  { Oracle before 23 has no VALUES of several rows: a SELECT for each }
  LSelects, LGivesNumbers: Boolean;
  LOpening: string;
  I: Integer;

  procedure FlushBatch;
  begin
    if LRowsInBatch = 0 then
    begin
      Exit;
    end;

    { the numbers of the file, and not new ones }
    if LGivesNumbers then
      AProvider.Connection.Execute('SET IDENTITY_INSERT ' + LDialect.QuoteIdentifier(ATable.Name) + ' ON; ' + LSB.ToString +
        '; SET IDENTITY_INSERT ' + LDialect.QuoteIdentifier(ATable.Name) + ' OFF')
    else
      AProvider.Connection.Execute(LSB.ToString);
    Inc(ARowsInserted, LRowsInBatch);
    LSB.Clear;
    LSB
      .Append('INSERT INTO ')
      .Append(LDialect.QuoteIdentifier(ATable.Name))
      .Append(' (');

    for var K := 0 to High(LCols) do
    begin
      if K > 0 then
      begin
        LSB.Append(', ');
      end;

      LSB.Append(LDialect.QuoteIdentifier(LCols[K]));
    end;

    LSB.AppendLine(LOpening);
    LRowsInBatch := 0;
  end;

begin
  ARowsInserted := 0;
  LSheet := XLSX_OpenSheet(ABook, ATable.SourceSheetIndex);
  if LSheet = nil then
    Exit;

  try
    LDialect := AProvider.Dialect;
    LSelects := SameText(LDialect.DialectName, 'oracle');
    { Firebird has no VALUES of several rows, and 255 SELECTs at most in one statement }
    var LBatch := if SameText(LDialect.DialectName, TDialects.Firebird) then 1 else if LSelects then 100 else BATCH_SIZE;
    LOpening := if LSelects then ')' else ') VALUES';
    var LNumbered := NumberedColumn(ATable);
    LGivesNumbers := (LNumbered >= 0) and SameText(LDialect.DialectName, 'mssql');

    { 컬럼 이름 배열 — INSERT 컬럼 순서 보존 }
    SetLength(LCols, Length(ATable.Columns));
    for I := 0 to High(ATable.Columns) do
      LCols[I] := ATable.Columns[I].Name;

    LSB := TStringBuilder.Create;
    LValSB := TStringBuilder.Create;
    try
      LSB
        .Append('INSERT INTO ')
        .Append(LDialect.QuoteIdentifier(ATable.Name))
        .Append(' (');

      for I := 0 to High(LCols) do
      begin
        if I > 0 then
          LSB.Append(', ');
        LSB.Append(LDialect.QuoteIdentifier(LCols[I]));
      end;

      LSB.AppendLine(LOpening);

      LRowsInBatch := 0;
      LFirstRow := True;
      var LXlRow: Integer;
      for var R := 1 to ATable.RowCount do
      begin
        LXlRow := ATable.HeaderRow + R;

        LValSB.Clear;
        LValSB.Append(if LSelects then 'SELECT ' else '(');
        LFirstCol := True;
        for I := 0 to High(ATable.Columns) do
        begin
          if not LFirstCol then
            LValSB.Append(', ');

          LFirstCol := False;
          var LSrcCol := ATable.Columns[I].SourceColumnIndex + 1;
          LCellType := XLSX_GetCellType(LSheet, LXlRow, LSrcCol);
          if LCellType = XLSX_CELL_EMPTY then
          begin
            LValSB.Append('NULL');
            Continue;
          end;

          LValue := ReadCellAsString(LSheet, LXlRow, LSrcCol);
          LValSB.Append(SqlLiteral(LValue, ATable.Columns[I].DbType, ATable.Columns[I].DbTypeMaxLen, LDialect));
        end;

        LValSB.Append(if LSelects then ' FROM DUAL' else ')');

        if not LFirstRow then
          LSB.AppendLine(if LSelects then ' UNION ALL' else ',');

        LFirstRow := False;
        LSB.Append(LValSB.ToString);
        Inc(LRowsInBatch);

        if LRowsInBatch >= LBatch then
        begin
          FlushBatch;
          LFirstRow := True;
        end;

        if Assigned(AOnProgress) and (R mod 200 = 0) then
          AOnProgress('insert', ATableIdx, ATableTotal, R, ATable.RowCount);
      end;
      FlushBatch;

      { the next number of the server comes after those of the file. SQL Server, MySQL and SQLite see to it themselves }
      if (LNumbered >= 0) and (ARowsInserted > 0) then
      begin
        var LTableSql := LDialect.QuoteIdentifier(ATable.Name);
        var LColumnSql := LDialect.QuoteIdentifier(LCols[LNumbered]);
        if SameText(LDialect.DialectName, 'postgresql') then
          AProvider.Connection.Execute(Format('SELECT setval(pg_get_serial_sequence(%s, %s), GREATEST((SELECT MAX(%s) FROM %s), 1))',
            [LDialect.QuoteLiteral(LTableSql), LDialect.QuoteLiteral(LCols[LNumbered]), LColumnSql, LTableSql]))
        else
        if SameText(LDialect.DialectName, 'oracle') and OracleNumbers(LDialect) then
          AProvider.Connection.Execute(Format('ALTER TABLE %s MODIFY (%s GENERATED BY DEFAULT AS IDENTITY (START WITH LIMIT VALUE))',
            [LTableSql, LColumnSql]))
        else
        { 3.0 goes on one after the number told here, 4.0 and later with it: a number left out does no harm }
        if SameText(LDialect.DialectName, TDialects.Firebird) and (LDialect.AutoIncrementSQL <> '') then
          AProvider.Connection.Execute(Format('ALTER TABLE %s ALTER COLUMN %s RESTART WITH %d', [LTableSql, LColumnSql,
            AProvider.Connection.QueryInt(Format('SELECT MAX(%s) FROM %s', [LColumnSql, LTableSql])) + 1]));
      end;
    finally
      LSB.Free;
      LValSB.Free;
    end;
  finally
    XLSX_CloseSheet(LSheet);
  end;
end;

class function TExcelImportRunner.Run(AProvider: IDatabaseProvider; const APlan: TImportPlan; const AOnProgress: TExcelImportProgress): TExcelImportResult;
var
  LBook: HXlsxBook;
  LCreateSql: string;
  LRowsInserted: Int64;
  LInTransaction: Boolean;

  { Firebird makes a table when its transaction ends, not before: no row goes into it in the same one }
  procedure StartAnew;
  begin
    if not LInTransaction or not SameText(AProvider.Dialect.DialectName, TDialects.Firebird) then
      Exit;
    AProvider.Connection.Commit;
    AProvider.Connection.BeginTransaction;
  end;

begin
  Result := Default(TExcelImportResult);
  LInTransaction := False;
  if AProvider = nil then
  begin
    Result.Error := 'No active database provider';
    Exit;
  end;

  if not TFile.Exists(APlan.SourceWorkbook.FilePath) then
  begin
    Result.Error := 'Source XLSX not found: ' + APlan.SourceWorkbook.FilePath;
    Exit;
  end;

  LBook := XLSX_Open(PWideChar(APlan.SourceWorkbook.FilePath));
  if LBook = nil then
  begin
    Result.Error := 'Failed to open XLSX file';
    Exit;
  end;

  try
    try
      AProvider.Connection.BeginTransaction;
      LInTransaction := True;
    except
      // 일부 dialect 는 BEGIN 미지원 — 무시하고 계속
    end;

    try
      { 1) DDL — 모든 테이블 생성 (FK 는 테이블 생성 후 ALTER 로 추가) }
      for var I := 0 to High(APlan.Tables) do
      begin
        if Assigned(AOnProgress) then
          AOnProgress('ddl', I, Length(APlan.Tables), 0, 0);

        LCreateSql := BuildCreateTableSQL(APlan.Tables[I], AProvider.Dialect);
        AProvider.Connection.Execute(LCreateSql);
        Inc(Result.TablesCreated);
      end;

      StartAnew;

      { 2) 데이터 INSERT — 시트별 }
      for var I := 0 to High(APlan.Tables) do
      begin
        if Assigned(AOnProgress) then
          AOnProgress('insert', I, Length(APlan.Tables), 0, APlan.Tables[I].RowCount);

        InsertSheetData(AProvider, LBook, APlan.Tables[I], AOnProgress, I, Length(APlan.Tables), LRowsInserted);
        Result.RowsInserted := Result.RowsInserted + LRowsInserted;
      end;

      StartAnew;

      { 3) FK 제약 추가 — 모든 테이블 생성 후 ALTER }
      for var I := 0 to High(APlan.Tables) do
        for var C in APlan.Tables[I].Columns do
        begin
          if not C.ForeignKey.Enabled then
            Continue;

          try
            { 이번에 만든 표는 적은 이름 그대로 만들었다. 이미 있던 표는 실제 이름을 찾는다 }
            var LTarget := C.ForeignKey.Table;
            var LTargetColumn := C.ForeignKey.Column;
            var LMade := False;
            for var LPlanned in APlan.Tables do
              LMade := LMade or (LPlanned.Name = LTarget);
            if not LMade then
            begin
              var LParts := TActualNames.Locate(AProvider, LTarget);
              LTarget := TActualNames.Reference(AProvider.Dialect, LParts);
              LTargetColumn := TActualNames.ColumnsAmong(AProvider, TActualNames.KnownColumns(AProvider, LParts), [LTargetColumn])[0];
            end
            else
              LTarget := AProvider.Dialect.QuoteIdentifier(LTarget);

            var LFkSql :=
              'ALTER TABLE ' + AProvider.Dialect.QuoteIdentifier(APlan.Tables[I].Name) +
              ' ADD FOREIGN KEY (' + AProvider.Dialect.QuoteIdentifier(C.Name) + ')' +
              ' REFERENCES ' + LTarget +
              '(' + AProvider.Dialect.QuoteIdentifier(LTargetColumn) + ')';
            { 그 문장만 빠지게 — PostgreSQL 은 이 실패로 앞의 표와 행을 모두 잃는다 }
            TConnectionCommon.ExecuteApart(AProvider.Connection, AProvider.Dialect, LFkSql, LInTransaction);
            StartAnew;
          except
            { the commit is what fails there: the next one begins afresh }
            if SameText(AProvider.Dialect.DialectName, TDialects.Firebird) then
            begin
              AProvider.Connection.Rollback;
              AProvider.Connection.BeginTransaction;
            end;
            // FK 추가 실패는 fatal 아님 — 로그만 (Phase 2 에서 사용자에게 알림)
          end;
        end;

      { 주의: 커밋 실패를 삼키지 않는다 — 삼키면 한 행도 남지 않았는데 「가져오기 성공」으로 보고한다.
        예외는 아래에서 롤백과 실패 보고로 이어진다. }
      AProvider.Connection.Commit;

      Result.Success := True;
    except
      on E: Exception do
      begin
        try
          AProvider.Connection.Rollback;
        except
        end;

        Result.Error := E.Message;
        Result.Success := False;
        { 되돌렸으니 남은 것이 없다. MySQL·Oracle 은 CREATE TABLE 이 트랜잭션을 끝내 앞의 것이 남는다. }
        if LInTransaction and not MatchText(AProvider.Dialect.DialectName, ['mysql', 'oracle', 'firebird']) then
        begin
          Result.TablesCreated := 0;
          Result.RowsInserted := 0;
        end;
      end;
    end;
  finally
    XLSX_Close(LBook);
  end;
end;

{$ENDREGION}

end.
