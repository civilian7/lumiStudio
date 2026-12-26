/// <summary>
///   Excel Smart Import — 검토된 Plan 을 실제 DB 에 적용.
///   CREATE TABLE + INSERT (Data.Excel.Xlsx.Api 로 데이터 읽기) + FK 제약 추가.
///   진행률 콜백, 트랜잭션, 오류 시 부분 롤백 지원.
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

  /// <summary>가져오기 결과를 담는다. 실패 사유는 Error 에 든다.</summary>
  TExcelImportResult = record
    Success: Boolean;
    Error: string;
    TablesCreated: Integer;
    RowsInserted: Int64;
  end;

  /// <summary>검토된 가져오기 계획을 DB 에 적용한다(테이블 생성·행 삽입·FK 추가).</summary>
  TExcelImportRunner = class
  private
    class function  BuildCreateTableSQL(const ATable: TInferredTable; ADialect: ISQLDialect): string; static;
    class procedure InsertSheetData(AProvider: IDatabaseProvider; ABook: HXlsxBook; const ATable: TInferredTable; const AOnProgress: TExcelImportProgress; ATableIdx, ATableTotal: Integer; out ARowsInserted: Int64); static;
    class function  MapType(const ADbType: string; AMaxLen: Integer; const ADialectName: string): string; static;
    class function  ReadCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer): string; static;
  public
    /// <summary>계획의 테이블을 한 트랜잭션에서 만들고 행을 채운 뒤 FK 를 붙인다. 실패하면 롤백하고 Error 를 채운다.</summary>
    class function Run(AProvider: IDatabaseProvider; const APlan: TImportPlan; const AOnProgress: TExcelImportProgress = nil): TExcelImportResult; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.StrUtils,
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
    if LDialect = 'postgresql' then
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
      Result := 'BOOLEAN';
  end
  else
  if SameText(ADbType, 'DATE') then
  begin
    if (LDialect = 'mssql') or (LDialect = 'mysql') or (LDialect = 'mariadb') or (LDialect = 'postgresql') then
      Result := 'TIMESTAMP'
    else
    if LDialect = 'oracle' then
      Result := 'TIMESTAMP'
    else
      Result := 'TIMESTAMP';   // SQLite — TEXT 로도 동작하지만 의미 보존
  end
  else // TEXT
  begin
    if AMaxLen > 0 then
    begin
      if (LDialect = 'sqlite') then
        Result := 'TEXT'
      else
      if (LDialect = 'mssql') then
        Result := Format('NVARCHAR(%d)', [AMaxLen])
      else
      if (LDialect = 'oracle') then
        Result := Format('VARCHAR2(%d CHAR)', [AMaxLen])
      else
        Result := Format('VARCHAR(%d)', [AMaxLen]);
    end
    else
      Result := 'TEXT';
  end;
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
        if LowerCase(LDialectName) = 'oracle' then
          LSB.Append(' GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY')
        else
          LSB.Append(' PRIMARY KEY');
      end
      else
      if C.IsPrimaryKey then
        LSB.Append(' PRIMARY KEY')
      else
      if not C.IsNullable then
        LSB.Append(' NOT NULL');

      if C.IsUnique and not C.IsPrimaryKey then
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
  I: Integer;

  procedure FlushBatch;
  begin
    if LRowsInBatch = 0 then
    begin
      Exit;
    end;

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

    LSB.AppendLine(') VALUES');
    LRowsInBatch := 0;
  end;

  function FormatLiteral(const AValue: string; const ADbType: string): string;
  begin
    if AValue = '' then
      Exit('NULL');

    if SameText(ADbType, 'INTEGER') or SameText(ADbType, 'REAL') then
    begin
      var LTrim := AValue.Trim;
      if LTrim = '' then
        Exit('NULL');

      { 주의: <b>숫자 꼴인지 확인한 뒤에만</b> SQL 에 그대로 넣는다. 따옴표 없이 들어가는 자리라, 셀에
        숫자가 아닌 글자가 있으면 그것이 곧 SQL 이 된다 — 깨진 문장이 되거나, 셀 내용이 명령으로 실행된다.
        꼴이 맞으면 글자를 고치지 않고 그대로 쓴다(다시 쓰면 자릿수가 달라질 수 있다). }
      if not TExcelAnalyzer.IsPlainNumber(LTrim) then
        raise EConvertError.Create(SRes(@SExcelImportNotNumber, [Copy(LTrim, 1, 60)]));

      Result := LTrim;
    end
    else
    if SameText(ADbType, 'BOOLEAN') then
    begin
      var LL := AValue.Trim.ToLower;
      if (LL = 'true') or (LL = 'y') or (LL = '1') or (LL = 't') or (LL = 'yes') then
        Result := '1'
      else
        Result := '0';
    end
    else
      Result := AProvider.Dialect.QuoteLiteral(AValue);
  end;

begin
  ARowsInserted := 0;
  LSheet := XLSX_OpenSheet(ABook, ATable.SourceSheetIndex);
  if LSheet = nil then
    Exit;

  try
    LDialect := AProvider.Dialect;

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

      LSB.AppendLine(') VALUES');

      LRowsInBatch := 0;
      LFirstRow := True;
      var LXlRow: Integer;
      for var R := 1 to ATable.RowCount do
      begin
        LXlRow := ATable.HeaderRow + R;

        LValSB.Clear;
        LValSB.Append('(');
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
          LValSB.Append(FormatLiteral(LValue, ATable.Columns[I].DbType));
        end;

        LValSB.Append(')');

        if not LFirstRow then
          LSB.AppendLine(',');

        LFirstRow := False;
        LSB.Append(LValSB.ToString);
        Inc(LRowsInBatch);

        if LRowsInBatch >= BATCH_SIZE then
        begin
          FlushBatch;
          LFirstRow := True;
        end;

        if Assigned(AOnProgress) and (R mod 200 = 0) then
          AOnProgress('insert', ATableIdx, ATableTotal, R, ATable.RowCount);
      end;
      FlushBatch;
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

      { 2) 데이터 INSERT — 시트별 }
      for var I := 0 to High(APlan.Tables) do
      begin
        if Assigned(AOnProgress) then
          AOnProgress('insert', I, Length(APlan.Tables), 0, APlan.Tables[I].RowCount);

        InsertSheetData(AProvider, LBook, APlan.Tables[I], AOnProgress, I, Length(APlan.Tables), LRowsInserted);
        Result.RowsInserted := Result.RowsInserted + LRowsInserted;
      end;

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
              LTarget := TActualNames.Table(AProvider, LTarget);
              LTargetColumn := TActualNames.Columns(AProvider, LTarget, [LTargetColumn])[0];
            end;

            var LFkSql :=
              'ALTER TABLE ' + AProvider.Dialect.QuoteIdentifier(APlan.Tables[I].Name) +
              ' ADD FOREIGN KEY (' + AProvider.Dialect.QuoteIdentifier(C.Name) + ')' +
              ' REFERENCES ' + AProvider.Dialect.QuoteIdentifier(LTarget) +
              '(' + AProvider.Dialect.QuoteIdentifier(LTargetColumn) + ')';
            { 그 문장만 빠지게 — PostgreSQL 은 이 실패로 앞의 표와 행을 모두 잃는다 }
            TConnectionCommon.ExecuteApart(AProvider.Connection, AProvider.Dialect, LFkSql, LInTransaction);
          except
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
        if LInTransaction and not MatchText(AProvider.Dialect.DialectName, ['mysql', 'oracle']) then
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
