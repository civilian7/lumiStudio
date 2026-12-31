/// <summary>
///   SQLite database dump utility.
/// </summary>
unit Data.Sql.SQLite.Export;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.Sql.SQLite.Api;
{$ENDREGION}

resourcestring
  SSqliteExportDdlPrepare = '테이블 DDL 조회 Prepare(%s)';
  SSqliteExportDdlStep = '테이블 DDL 조회 Step(%s)';
  SSqliteExportDataPrepare = '테이블 데이터 조회 Prepare(%s)';
  SSqliteExportDataStep = '테이블 데이터 조회 Step(%s)';
  SSqliteExportObjPrepare = '기타 객체 조회 Prepare';
  SSqliteExportObjStep = '기타 객체 조회 Step';
  SSqliteExportListPrepare = '테이블 목록 조회 Prepare';
  SSqliteExportListStep = '테이블 목록 조회 Step';

type
  /// <summary>
  ///   SQLite DB dump utility
  /// </summary>
  TSQLiteDump = class
  public
    /// <summary>
    ///   SQL-dumps the whole database (CREATE TABLE + INSERT).
    /// </summary>
    /// <remarks>
    ///   Warning: the result is unencrypted text, even for an encrypted DB. While writing, it is in
    ///   <c>AFileName + '.tmp'</c> in the same folder, and it is deleted on failure. If you need an encrypted copy,
    ///   use <c>TSQLiteDatabase.BackupToFile</c>.
    /// </remarks>
    class procedure DumpDatabase(ADB: HSQLiteDB; const AFileName: string; const ATables: TArray<string> = nil);
  end;

  { alias for backward compatibility }
  TSQLiteExport = TSQLiteDump;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.IOUtils,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ELSE}
  BaseUnix,
  Unix,
  System.Internal.LinuxIo,
  {$ENDIF}
  System.AppInfo,
  System.Log,
  System.Utils;
{$ENDREGION}

{$IFDEF LINUX}
{ ATarget is ASource from here on, whole on the disk before it takes the name; False: errno }
function ReplaceWithFile(const ASource, ATarget: string): Boolean;
begin
  var Descriptor := fpOpen(LinuxPath(ASource), O_RDONLY or O_CLOEXEC);
  if Descriptor < 0 then
    Exit(False);
  Result := fpFSync(Descriptor) = 0;
  var Error := fpgeterrno;
  fpClose(Descriptor);
  fpseterrno(Error);
  if Result then
    Result := fpRename(LinuxPath(ASource), LinuxPath(ATarget)) = 0;
end;
{$ENDIF}

type
  /// <summary>SQLite 덤프 처리 중 발생하는 오류.</summary>
  ESQLiteDumpError = class(Exception);

// SQLite 식별자(테이블/컬럼명)를 큰따옴표로 안전하게 인용한다.
// 내부의 큰따옴표는 두 개로 이스케이프하여 식별자 컨텍스트 탈출을 막는다.
function QuoteIdent(const AIdent: string): string;
begin
  Result := '"' + AIdent.Replace('"', '""') + '"';
end;

// SQLite 문자열 리터럴을 작은따옴표로 안전하게 인용한다.
function QuoteLiteral(const AValue: string): string;
begin
  Result := '''' + AValue.Replace('''', '''''') + '''';
end;

// 현재 DB 의 오류 코드/메시지를 포함한 예외를 발생시킨다.
procedure RaiseSQLiteError(ADB: HSQLiteDB; const AContext: string);
begin
  var LMsg := string(LumiSqlite_GetErrorMessage(ADB));
  var LCode := LumiSqlite_GetErrorCode(ADB);
  var LText := Format('%s 실패 (code=%d): %s', [AContext, LCode, LMsg]);
  TLog.Instance.Error(LText, 'DB');

  raise ESQLiteDumpError.Create(LText);
end;

// REAL 을 되읽어 같은 값이 나오게 적는다(유효 17자리). 무한대는 SQLite 가 읽는 9e999 로, 정수처럼 보이면 .0 을 붙여 REAL 로 남긴다.
function RealLiteral(AValue: Double): string;
begin
  if AValue.IsPositiveInfinity then
    Exit('9e999');

  if AValue.IsNegativeInfinity then
    Exit('-9e999');

  Result := FloatToStrF(AValue, ffGeneral, 17, 0, TFormatSettings.Invariant);
  if (Pos('.', Result) = 0) and (Pos('E', UpperCase(Result)) = 0) then
    Result := Result + '.0';
end;

function BlobToHex(APtr: Pointer; ASize: Integer): string;
var
  LSB: TStringBuilder;
begin
  if (APtr = nil) or (ASize = 0) then
    Exit('');

  LSB := TStringBuilder.Create(ASize * 2);
  try
    for var I := 0 to ASize - 1 do
      LSB.Append(IntToHex(PByte(NativeUInt(APtr) + NativeUInt(I))^, 2));
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{$REGION 'TSQLiteDump'}

class procedure TSQLiteDump.DumpDatabase(ADB: HSQLiteDB; const AFileName: string; const ATables: TArray<string>);
var
  LWriter: TStreamWriter;

  // 한 테이블의 DDL 과 INSERT 문을 덤프한다.
  procedure DumpTable(const ATableName: string);
  begin
    var LQuotedName := QuoteIdent(ATableName);

    { CREATE TABLE DDL }
    var LDdlStmt: HSQLiteStmt := nil;
    if LumiSqlite_Prepare(ADB,
         PWideChar('SELECT sql FROM sqlite_master WHERE type=''table'' AND name=' +
           QuoteLiteral(ATableName)), LDdlStmt, nil) <> LumiSqlite_OK then
    begin
      RaiseSQLiteError(ADB, SRes(@SSqliteExportDdlPrepare, [ATableName]));
    end;

    try
      var LStepRC := LumiSqlite_Step(LDdlStmt);
      if LStepRC = LumiSqlite_ROW then
      begin
        var LDDL := LumiSqlite_ColumnText(LDdlStmt, 0);
        if LDDL <> nil then
        begin
          LWriter.WriteLine('');
          LWriter.WriteLine('-- Table: ' + ATableName);
          LWriter.WriteLine(string(LDDL) + ';');
        end;

        LStepRC := LumiSqlite_Step(LDdlStmt);
      end;

      if (LStepRC <> LumiSqlite_DONE) and (LStepRC <> LumiSqlite_ROW) then
      begin
        RaiseSQLiteError(ADB, SRes(@SSqliteExportDdlStep, [ATableName]));
      end;
    finally
      LumiSqlite_Finalize(LDdlStmt);
    end;

    { INSERT 문 }
    // 주의: 생성 열(GENERATED ALWAYS AS …, hidden 2·3)은 빼고 고른다 — SELECT * 로 담으면 INSERT 에 그 열이 들어가
    //   「cannot INSERT into generated column」 으로 복원이 멈췄다. 목록을 못 얻으면(오래된 SQLite) * 로 돌아간다.
    var LSelectCols: string := '*';
    var LInfoStmt: HSQLiteStmt := nil;
    if LumiSqlite_Prepare(ADB, PWideChar('SELECT name FROM pragma_table_xinfo(''' +
      StringReplace(ATableName, '''', '''''', [rfReplaceAll]) + ''') WHERE hidden = 0 ORDER BY cid'),
      LInfoStmt, nil) = LumiSqlite_OK then
    begin
      try
        var LNames := '';
        while LumiSqlite_Step(LInfoStmt) = LumiSqlite_ROW do
        begin
          if LNames <> '' then
          begin
            LNames := LNames + ', ';
          end;

          LNames := LNames + QuoteIdent(string(LumiSqlite_ColumnText(LInfoStmt, 0)));
        end;

        if LNames <> '' then
        begin
          LSelectCols := LNames;
        end;
      finally
        LumiSqlite_Finalize(LInfoStmt);
      end;
    end;

    var LRowStmt: HSQLiteStmt := nil;
    if LumiSqlite_Prepare(ADB, PWideChar('SELECT ' + LSelectCols + ' FROM ' + LQuotedName), LRowStmt, nil) <> LumiSqlite_OK then
    begin
      RaiseSQLiteError(ADB, SRes(@SSqliteExportDataPrepare, [ATableName]));
    end;

    try
      var LColCount := LumiSqlite_ColumnCount(LRowStmt);

      var LColBuilder := TStringBuilder.Create;
      try
        for var J := 0 to LColCount - 1 do
        begin
          if J > 0 then
          begin
            LColBuilder.Append(', ');
          end;

          LColBuilder.Append(QuoteIdent(string(LumiSqlite_ColumnName(LRowStmt, J))));
        end;

        var LColNames := LColBuilder.ToString;

        var LValBuilder := TStringBuilder.Create;
        try
          var LStepRC := LumiSqlite_Step(LRowStmt);
          while LStepRC = LumiSqlite_ROW do
          begin
            LValBuilder.Clear;
            for var J := 0 to LColCount - 1 do
            begin
              if J > 0 then
              begin
                LValBuilder.Append(', ');
              end;

              var LColType := LumiSqlite_ColumnType(LRowStmt, J);
              if LColType = LumiSqlite_NULL then
              begin
                LValBuilder.Append('NULL');
              end
              else
              if LColType = LumiSqlite_BLOB then
              begin
                LValBuilder.Append('X''');
                LValBuilder.Append(BlobToHex(LumiSqlite_ColumnBlob(LRowStmt, J),
                  LumiSqlite_ColumnBytes(LRowStmt, J)));
                LValBuilder.Append('''');
              end
              else
              begin
                var LVal := string(LumiSqlite_ColumnText(LRowStmt, J));
                if LColType = LumiSqlite_FLOAT then
                begin
                  // 주의: 글자로 받으면 SQLite 가 유효 15자리로 줄여 값이 바뀌고, 무한대는 되읽지 못하는 'Inf' 가 된다.
                  LValBuilder.Append(RealLiteral(LumiSqlite_ColumnDouble(LRowStmt, J)));
                end
                else
                if LColType = LumiSqlite_INTEGER then
                begin
                  LValBuilder.Append(LVal);
                end
                else
                begin
                  LValBuilder.Append(QuoteLiteral(LVal));
                end;
              end;
            end;

            LWriter.WriteLine(Format('INSERT INTO %s (%s) VALUES (%s);',
              [LQuotedName, LColNames, LValBuilder.ToString]));

            LStepRC := LumiSqlite_Step(LRowStmt);
          end;

          if LStepRC <> LumiSqlite_DONE then
          begin
            RaiseSQLiteError(ADB, SRes(@SSqliteExportDataStep, [ATableName]));
          end;
        finally
          LValBuilder.Free;
        end;
      finally
        LColBuilder.Free;
      end;
    finally
      LumiSqlite_Finalize(LRowStmt);
    end;
  end;

  // 인덱스/뷰/트리거 등 기타 객체의 DDL 을 덤프한다.
  // 주의: 뷰 → 인덱스 → 트리거 순으로, 같은 종류 안에서는 만든 순서(rowid)로 적는다 — INSTEAD OF 트리거는 뷰에 걸리고
  //   뷰는 다른 뷰를 읽는다. 이름순으로 적으면 트리거가 뷰보다 먼저 나와 복원이 「no such table」 로 멈췄다.
  //   테이블을 골라 덤프할 때는 그 테이블에 딸린 것만 적는다(뷰는 이름을 골랐을 때만) — 빠진 테이블을 가리켜 복원이 멈췄다.
  procedure DumpOtherObjects(const ASubset: TArray<string>);
  begin
    var LFilter := '';
    if Length(ASubset) > 0 then
    begin
      var LList := '';
      for var LName in ASubset do
      begin
        if LList <> '' then
          LList := LList + ',';
        LList := LList + QuoteLiteral(LName);
      end;

      LFilter := ' AND tbl_name IN (' + LList + ')';
    end;

    var LStmt: HSQLiteStmt := nil;
    if LumiSqlite_Prepare(ADB,
         PWideChar('SELECT type, name, sql FROM sqlite_master ' +
           'WHERE type IN (''index'',''view'',''trigger'') AND sql IS NOT NULL' + LFilter + ' ' +
           'ORDER BY CASE type WHEN ''view'' THEN 0 WHEN ''index'' THEN 1 ELSE 2 END, rowid'), LStmt, nil) <> LumiSqlite_OK then
    begin
      RaiseSQLiteError(ADB, SRes(@SSqliteExportObjPrepare));
    end;

    try
      var LStepRC := LumiSqlite_Step(LStmt);
      while LStepRC = LumiSqlite_ROW do
      begin
        var LType := string(LumiSqlite_ColumnText(LStmt, 0));
        var LName := string(LumiSqlite_ColumnText(LStmt, 1));
        var LSQL := string(LumiSqlite_ColumnText(LStmt, 2));
        LWriter.WriteLine('');
        LWriter.WriteLine(Format('-- %s: %s', [LType, LName]));
        LWriter.WriteLine(LSQL + ';');

        LStepRC := LumiSqlite_Step(LStmt);
      end;

      if LStepRC <> LumiSqlite_DONE then
      begin
        RaiseSQLiteError(ADB, SRes(@SSqliteExportObjStep));
      end;
    finally
      LumiSqlite_Finalize(LStmt);
    end;
  end;

  // AUTOINCREMENT 카운터(sqlite_sequence)를 sqlite3 셸의 .dump 처럼 되살린다 — 빼면 복원 뒤 번호가 처음부터 다시 나가
  //   지운 행의 번호를 다시 쓴다. AUTOINCREMENT 테이블이 없으면 sqlite_sequence 도 없으니 조용히 건너뛴다.
  procedure DumpSequence(const ATables: TArray<string>);
  begin
    var LStmt: HSQLiteStmt := nil;
    if LumiSqlite_Prepare(ADB, 'SELECT name, seq FROM sqlite_sequence ORDER BY name', LStmt, nil) <> LumiSqlite_OK then
      Exit;

    try
      var LHeader := False;
      while LumiSqlite_Step(LStmt) = LumiSqlite_ROW do
      begin
        var LName := string(LumiSqlite_ColumnText(LStmt, 0));
        var LFound := False;
        for var LTable in ATables do
        begin
          if SameText(LTable, LName) then
          begin
            LFound := True;
            Break;
          end;
        end;

        if not LFound then
          Continue;

        if not LHeader then
        begin
          LWriter.WriteLine('');
          LWriter.WriteLine('DELETE FROM sqlite_sequence;');
          LHeader := True;
        end;

        LWriter.WriteLine(Format('INSERT INTO sqlite_sequence(name, seq) VALUES (%s, %d);',
          [QuoteLiteral(LName), LumiSqlite_ColumnInt64(LStmt, 1)]));
      end;
    finally
      LumiSqlite_Finalize(LStmt);
    end;
  end;

  // 덤프 대상 테이블 목록을 조회한다.
  // 주의: 가상 테이블(FTS 등)의 그림자 테이블(x_data·x_idx…)은 뺀다 — CREATE VIRTUAL TABLE 이 스스로 만들므로 따로 적으면
  //   복원이 「already exists」 로 멈추고, 내용도 가상 테이블과 그림자 테이블에 두 번 들어갔다. pragma_table_list 가 없는
  //   오래된 SQLite 에서는 sqlite_master 로 물러선다.
  function QueryTableNames: TArray<string>;
  begin
    var LStmt: HSQLiteStmt := nil;
    if LumiSqlite_Prepare(ADB,
         PWideChar('SELECT name FROM pragma_table_list WHERE schema=''main'' AND type IN (''table'',''virtual'') ' +
           'AND name NOT LIKE ''sqlite_%'' ORDER BY name'), LStmt, nil) <> LumiSqlite_OK then
    begin
      LStmt := nil;
      if LumiSqlite_Prepare(ADB,
           PWideChar('SELECT name FROM sqlite_master WHERE type=''table'' ' +
             'AND name NOT LIKE ''sqlite_%'' ORDER BY name'), LStmt, nil) <> LumiSqlite_OK then
      begin
        RaiseSQLiteError(ADB, SRes(@SSqliteExportListPrepare));
      end;
    end;

    try
      var LStepRC := LumiSqlite_Step(LStmt);
      while LStepRC = LumiSqlite_ROW do
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := string(LumiSqlite_ColumnText(LStmt, 0));

        LStepRC := LumiSqlite_Step(LStmt);
      end;

      if LStepRC <> LumiSqlite_DONE then
      begin
        RaiseSQLiteError(ADB, SRes(@SSqliteExportListStep));
      end;
    finally
      LumiSqlite_Finalize(LStmt);
    end;
  end;

var
  LTableNames: TArray<string>;
  LTempFile: string;
begin
  { 임시 파일에 스트리밍으로 기록한 뒤 성공 시에만 원자적으로 교체한다.
    - Prepare/Step 등 이른 단계에서 예외가 나도 기존 정상 파일을 건드리지 않는다.
    - 대용량 DB 도 전체를 메모리에 적재하지 않고 행 단위로 흘려보낸다.
    TStreamWriter(파일명) 생성자는 BOM 없는 UTF-8 로 기록한다(구 WriteBOM:=False 동작 유지). }
  LTempFile := AFileName + '.tmp';
  try
    LWriter := TStreamWriter.Create(LTempFile, False);
    try
      // 머리말은 주석일 뿐이라 읽는 쪽이 없다 — 한 앱 이름(DataChat) 대신 만든 앱의 이름을 적는다.
      LWriter.WriteLine('-- ' + TAppInfo.Title + ' SQL Dump');
      LWriter.WriteLine('-- Generated: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
      LWriter.WriteLine('PRAGMA foreign_keys=OFF;');
      LWriter.WriteLine('BEGIN TRANSACTION;');

      if Length(ATables) > 0 then
      begin
        LTableNames := ATables;
      end
      else
      begin
        LTableNames := QueryTableNames;
      end;

      for var LTable in LTableNames do
      begin
        DumpTable(LTable);
      end;

      DumpSequence(LTableNames);
      DumpOtherObjects(ATables);

      LWriter.WriteLine('');
      LWriter.WriteLine('COMMIT;');
    finally
      LWriter.Free;
    end;

    { 여기까지 왔으면 임시 파일이 온전하다 — MoveFileEx(MOVEFILE_REPLACE_EXISTING)
      로 원자적 교체(덮어쓰기). NTFS 에서 OS 가 단일 트랜잭션으로 처리한다. }
{$IFDEF LINUX}
    if not ReplaceWithFile(LTempFile, AFileName) then
{$ELSE}
    if not MoveFileExW(PWideChar(LTempFile), PWideChar(AFileName),
         MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
{$ENDIF}
    begin
      RaiseLastOSError;
    end;
  except
    // 실패 시 불완전한 임시 파일만 제거하고 기존 대상 파일은 보존한다.
    if TFile.Exists(LTempFile) then
    begin
      TFile.Delete(LTempFile);
    end;

    raise;
  end;
end;

{$ENDREGION}

var
  SQLiteExportTexts: array[0..7] of TResStringItem;

initialization
  SQLiteExportTexts[0].Res := @SSqliteExportDdlPrepare; SQLiteExportTexts[0].Name := 'SSqliteExportDdlPrepare';
  SQLiteExportTexts[1].Res := @SSqliteExportDdlStep; SQLiteExportTexts[1].Name := 'SSqliteExportDdlStep';
  SQLiteExportTexts[2].Res := @SSqliteExportDataPrepare; SQLiteExportTexts[2].Name := 'SSqliteExportDataPrepare';
  SQLiteExportTexts[3].Res := @SSqliteExportDataStep; SQLiteExportTexts[3].Name := 'SSqliteExportDataStep';
  SQLiteExportTexts[4].Res := @SSqliteExportObjPrepare; SQLiteExportTexts[4].Name := 'SSqliteExportObjPrepare';
  SQLiteExportTexts[5].Res := @SSqliteExportObjStep; SQLiteExportTexts[5].Name := 'SSqliteExportObjStep';
  SQLiteExportTexts[6].Res := @SSqliteExportListPrepare; SQLiteExportTexts[6].Name := 'SSqliteExportListPrepare';
  SQLiteExportTexts[7].Res := @SSqliteExportListStep; SQLiteExportTexts[7].Name := 'SSqliteExportListStep';
  RegisterLangStrings('Data.Sql.SQLite.Export', SQLiteExportTexts);

finalization
  UnregisterLangStrings(SQLiteExportTexts);

end.
