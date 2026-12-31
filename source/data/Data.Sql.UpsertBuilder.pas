/// <summary>
///   SQL Upsert builder — the common logic of GenerateUpsert of the 5 Providers, extracted.
///   PK/non-PK classification + column list helpers + 5 per-dialect Upsert builders.
/// </summary>
unit Data.Sql.UpsertBuilder;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.Sql.Provider,
  System.Utils;
{$ENDREGION}

type
  /// <summary>Holds all column names used for insert and the PK and non-PK column names, each in input
/// order.</summary>
  TUpsertCols = record
    All: TArray<string>;
    PKs: TArray<string>;
    NonPKs: TArray<string>;
  end;

  /// <summary>
  ///   Upsert builder — dialect-independent helpers + 5 per-dialect builders.
  /// </summary>
  TSQLUpsertBuilder = class
  strict private
    /// <summary>
    ///   Column index (0-based) → safe positional bind name (:p1, :p2, ...).
    ///   Guarantees a valid parameter name even if the column name contains spaces, punctuation, Korean and so on.
    /// </summary>
    class function BindName(const AIndex: Integer): string; static;
  public
    /// <summary>
    ///   Column information → PK/non-PK classification.
    /// </summary>
    class function SplitColumns(const ACols: TArray<TNavColumnInfo>): TUpsertCols; static;

    /// <summary>
    ///   Joins a list of identifiers with commas. If ATableAlias is not empty, in the form 'alias.col'.
    /// </summary>
    class function JoinIdents(ADialect: ISQLDialect; const ACols: TArray<string>; const ASep: string = ', '; const APrefix: string = ''): string; static;

    /// <summary>
    ///   Common prefix INSERT INTO table (cols) VALUES (:p1, :p2, ...).
    /// </summary>
    class function BuildInsertValues(ADialect: ISQLDialect; const ATable: string; const AAllCols: TArray<string>): string; static;

    { ── full Upsert builds per dialect ── }

    /// <summary>
    ///   MySQL: INSERT ... ON DUPLICATE KEY UPDATE col = VALUES(col).
    /// </summary>
    class function BuildMySQL(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols): string; static;

    /// <summary>
    ///   Common to SQLite/PG: INSERT ... ON CONFLICT (pk) DO UPDATE SET col = excluded.col.
    ///   AExcludedKeyword is 'excluded' (SQLite lowercase) / 'EXCLUDED' (PG uppercase).
    /// </summary>
    class function BuildOnConflict(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols; const AExcludedKeyword: string): string; static;

    /// <summary>
    ///   MSSQL: MERGE target USING (VALUES (:cols)) AS source(cols) ON ... .
    /// </summary>
    class function BuildMSSQLMerge(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols): string; static;

    /// <summary>
    ///   Oracle: MERGE INTO t USING (SELECT :col AS col FROM DUAL) s ON ... .
    /// </summary>
    class function BuildOracleMerge(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols): string; static;

    /// <summary>
    ///   Firebird: UPDATE OR INSERT INTO t (cols) VALUES (...) MATCHING (pk).
    /// </summary>
    class function BuildFirebird(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols): string; static;
  end;

implementation

{$REGION 'TSQLUpsertBuilder'}

class function TSQLUpsertBuilder.BindName(const AIndex: Integer): string;
begin
  // 위치 기반 바인드명: 컬럼명을 그대로 쓰면 공백/특수문자에서 무효 파라미터가 되므로
  // 항상 유효한 :p1, :p2 ... 토큰을 사용한다.
  Result := ':p' + IntToStr(AIndex + 1);
end;

class function TSQLUpsertBuilder.SplitColumns(const ACols: TArray<TNavColumnInfo>): TUpsertCols;
begin
  Result.All := nil;
  Result.PKs := nil;
  Result.NonPKs := nil;
  for var I := 0 to High(ACols) do
  begin
    Result.All := Result.All + [ACols[I].Name];
    if ACols[I].PK > 0 then
      Result.PKs := Result.PKs + [ACols[I].Name]
    else
      Result.NonPKs := Result.NonPKs + [ACols[I].Name];
  end;
end;

class function TSQLUpsertBuilder.JoinIdents(ADialect: ISQLDialect; const ACols: TArray<string>; const ASep, APrefix: string): string;
begin
  Result := BuildString(
    procedure(LSB: TStringBuilder)
    begin
      for var I := 0 to High(ACols) do
      begin
        if I > 0 then
          LSB.Append(ASep);
        if APrefix <> '' then
          LSB.Append(APrefix);
        LSB.Append(ADialect.QuoteIdentifier(ACols[I]));
      end;
    end
  );
end;

class function TSQLUpsertBuilder.BuildInsertValues(ADialect: ISQLDialect; const ATable: string; const AAllCols: TArray<string>): string;
begin
  Result := BuildString(
    procedure(LSB: TStringBuilder)
    begin
      LSB.Append(FmtKeyword('insert into'));
      LSB.Append(' ');
      LSB.Append(ADialect.QuoteIdentifier(ATable));
      LSB.AppendLine(' (');
      for var I := 0 to High(AAllCols) do
      begin
        if I = 0 then
          LSB.Append('  ' + ADialect.QuoteIdentifier(AAllCols[I]))
        else
          LSB.Append('  , ' + ADialect.QuoteIdentifier(AAllCols[I]));
        LSB.AppendLine;
      end;

      LSB.AppendLine(')');
      LSB.AppendLine(FmtKeyword('values') + ' (');
      for var I := 0 to High(AAllCols) do
      begin
        if I = 0 then
          LSB.Append('  ' + BindName(I))
        else
          LSB.Append('  , ' + BindName(I));
        LSB.AppendLine;
      end;
      LSB.AppendLine(')');
    end
  );
end;

class function TSQLUpsertBuilder.BuildMySQL(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols): string;
begin
  Result := BuildString(
    procedure(LSB: TStringBuilder)
    begin
      LSB.Append(BuildInsertValues(ADialect, ATable, ACols.All));
      if Length(ACols.NonPKs) > 0 then
      begin
        LSB.AppendLine(FmtKeyword('on duplicate key update'));
        for var I := 0 to High(ACols.NonPKs) do
        begin
          var LQ := ADialect.QuoteIdentifier(ACols.NonPKs[I]);
          if I = 0 then
            LSB.Append('  ' + LQ + ' = ' + FmtKeyword('values') + '(' + LQ + ')')
          else
            LSB.Append('  , ' + LQ + ' = ' + FmtKeyword('values') + '(' + LQ + ')');
          LSB.AppendLine;
        end;
      end
      else
      if Length(ACols.PKs) > 0 then
      begin
        // 갱신 대상(non-PK)이 없는 테이블: no-op 갱신으로 중복키 시 멱등성 보장.
        var LQ := ADialect.QuoteIdentifier(ACols.PKs[0]);
        LSB.AppendLine(FmtKeyword('on duplicate key update'));
        LSB.AppendLine('  ' + LQ + ' = ' + LQ);
      end;

      LSB.Append(';');
    end
  );
end;

class function TSQLUpsertBuilder.BuildOnConflict(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols; const AExcludedKeyword: string): string;
begin
  Result := BuildString(
    procedure(LSB: TStringBuilder)
    begin
      LSB.Append(BuildInsertValues(ADialect, ATable, ACols.All));
      if (Length(ACols.PKs) > 0) and (Length(ACols.NonPKs) > 0) then
      begin
        LSB.Append(FmtKeyword('on conflict') + ' (');
        LSB.Append(JoinIdents(ADialect, ACols.PKs));
        LSB.AppendLine(') ' + FmtKeyword('do update set'));
        for var I := 0 to High(ACols.NonPKs) do
        begin
          var LQ := ADialect.QuoteIdentifier(ACols.NonPKs[I]);
          if I = 0 then
            LSB.Append('  ' + LQ + ' = ' + AExcludedKeyword + '.' + LQ)
          else
            LSB.Append('  , ' + LQ + ' = ' + AExcludedKeyword + '.' + LQ);
          LSB.AppendLine;
        end;
      end
      else
      if Length(ACols.PKs) > 0 then
      begin
        // 갱신 대상(non-PK)이 없는 테이블: 충돌 시 DO NOTHING 으로 멱등성 보장.
        LSB.Append(FmtKeyword('on conflict') + ' (');
        LSB.Append(JoinIdents(ADialect, ACols.PKs));
        LSB.AppendLine(') ' + FmtKeyword('do nothing'));
      end;

      LSB.Append(';');
    end
  );
end;

class function TSQLUpsertBuilder.BuildMSSQLMerge(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols): string;
begin
  // PK 가 없으면 MERGE 의 ON 조인 조건을 만들 수 없으므로(빈 'ON ()' → 구문 오류)
  // upsert 불가. 안내 주석과 함께 단순 INSERT 로 폴백한다.
  if Length(ACols.PKs) = 0 then
  begin
    Result := '-- 이 테이블은 PK 가 없어 upsert(MERGE) 를 생성할 수 없습니다. 단순 INSERT 로 대체합니다.' + sLineBreak +
      BuildInsertValues(ADialect, ATable, ACols.All) + ';';
    Exit;
  end;

  Result := BuildString(
    procedure(LSB: TStringBuilder)
    begin
      LSB.AppendLine(FmtKeyword('merge') + ' ' + ADialect.QuoteIdentifier(ATable) +
        ' ' + FmtKeyword('as') + ' target');
      LSB.AppendLine(FmtKeyword('using') + ' (' + FmtKeyword('values') + ' (');
      for var I := 0 to High(ACols.All) do
      begin
        if I = 0 then
          LSB.Append('  ' + BindName(I))
        else
          LSB.Append('  , ' + BindName(I));
        LSB.AppendLine;
      end;
      LSB.Append(')) ' + FmtKeyword('as') + ' source (');
      LSB.Append(JoinIdents(ADialect, ACols.All));
      LSB.AppendLine(')');

      LSB.Append(FmtKeyword('on') + ' (');
      for var I := 0 to High(ACols.PKs) do
      begin
        if I > 0 then
          LSB.Append(' ' + FmtKeyword('and') + ' ');
        var LQ := ADialect.QuoteIdentifier(ACols.PKs[I]);
        LSB.Append('target.' + LQ + ' = source.' + LQ);
      end;
      LSB.AppendLine(')');

      if Length(ACols.NonPKs) > 0 then
      begin
        LSB.AppendLine(FmtKeyword('when matched then'));
        LSB.AppendLine('  ' + FmtKeyword('update set'));
        for var I := 0 to High(ACols.NonPKs) do
        begin
          var LQ := ADialect.QuoteIdentifier(ACols.NonPKs[I]);
          if I = 0 then
            LSB.Append('    ' + LQ + ' = source.' + LQ)
          else
            LSB.Append('    , ' + LQ + ' = source.' + LQ);
          LSB.AppendLine;
        end;
      end;

      LSB.AppendLine(FmtKeyword('when not matched then'));
      LSB.Append('  ' + FmtKeyword('insert') + ' (');
      LSB.Append(JoinIdents(ADialect, ACols.All));
      LSB.AppendLine(')');
      LSB.Append('  ' + FmtKeyword('values') + ' (');
      LSB.Append(JoinIdents(ADialect, ACols.All, ', ', 'source.'));
      LSB.AppendLine(')');
      LSB.Append(';');
    end
  );
end;

class function TSQLUpsertBuilder.BuildFirebird(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols): string;
begin
  Result := BuildInsertValues(ADialect, ATable, ACols.All);
  { without a key there is nothing to match }
  if ACols.PKs <> nil then
    Result := FmtKeyword('update or') + ' ' + Result + FmtKeyword('matching') + ' (' + JoinIdents(ADialect, ACols.PKs) + ')';
  Result := Result.TrimRight + ';';
end;

class function TSQLUpsertBuilder.BuildOracleMerge(ADialect: ISQLDialect; const ATable: string; const ACols: TUpsertCols): string;
begin
  // PK 가 없으면 MERGE 의 ON 조인 조건을 만들 수 없으므로(빈 'ON ()' → 구문 오류)
  // upsert 불가. 안내 주석과 함께 단순 INSERT 로 폴백한다.
  if Length(ACols.PKs) = 0 then
  begin
    Result := '-- 이 테이블은 PK 가 없어 upsert(MERGE) 를 생성할 수 없습니다. 단순 INSERT 로 대체합니다.' + sLineBreak +
      BuildInsertValues(ADialect, ATable, ACols.All) + ';';
    Exit;
  end;

  Result := BuildString(
    procedure(LSB: TStringBuilder)
    begin
      LSB.AppendLine(FmtKeyword('merge into') + ' ' + ADialect.QuoteIdentifier(ATable) + ' t');
      LSB.AppendLine(FmtKeyword('using') + ' (');
      LSB.Append('  ' + FmtKeyword('select'));
      for var I := 0 to High(ACols.All) do
      begin
        if I > 0 then
          LSB.Append(',');
        LSB.Append(' ' + BindName(I) + ' ' + FmtKeyword('as') + ' ' +
          ADialect.QuoteIdentifier(ACols.All[I]));
      end;
      LSB.AppendLine;
      LSB.AppendLine('  ' + FmtKeyword('from') + ' DUAL');
      LSB.AppendLine(') s');

      LSB.Append(FmtKeyword('on') + ' (');
      for var I := 0 to High(ACols.PKs) do
      begin
        if I > 0 then
          LSB.Append(' ' + FmtKeyword('and') + ' ');
        var LQ := ADialect.QuoteIdentifier(ACols.PKs[I]);
        LSB.Append('t.' + LQ + ' = s.' + LQ);
      end;
      LSB.AppendLine(')');

      if Length(ACols.NonPKs) > 0 then
      begin
        LSB.AppendLine(FmtKeyword('when matched then'));
        LSB.AppendLine('  ' + FmtKeyword('update set'));
        for var I := 0 to High(ACols.NonPKs) do
        begin
          var LQ := ADialect.QuoteIdentifier(ACols.NonPKs[I]);
          if I = 0 then
            LSB.Append('    t.' + LQ + ' = s.' + LQ)
          else
            LSB.Append('    , t.' + LQ + ' = s.' + LQ);
          LSB.AppendLine;
        end;
      end;

      LSB.AppendLine(FmtKeyword('when not matched then'));
      LSB.Append('  ' + FmtKeyword('insert') + ' (');
      LSB.Append(JoinIdents(ADialect, ACols.All));
      LSB.AppendLine(')');
      LSB.Append('  ' + FmtKeyword('values') + ' (');
      LSB.Append(JoinIdents(ADialect, ACols.All, ', ', 's.'));
      LSB.AppendLine(')');
      LSB.Append(';');
    end
  );
end;
{$ENDREGION}

end.
