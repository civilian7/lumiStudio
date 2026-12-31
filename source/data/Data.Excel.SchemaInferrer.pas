/// <summary>
///   Excel Smart Import — infers DDL candidates from sheet metadata.
///   Normalizes column names, infers types (including Korean patterns), suggests PK/FK automatically.
///   The review dialog presents the resulting TImportPlan to the user for editing.
/// </summary>
unit Data.Excel.SchemaInferrer;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.StrUtils,
  System.Math,
  System.Generics.Collections,
  System.RegularExpressions,
  Data.Excel.Analyzer;
{$ENDREGION}

type
  /// <summary>
  ///   Foreign key definition.
  /// </summary>
  TInferredFK = record
    Enabled: Boolean;
    Table: string;       // referenced table (normalized name of the source sheet)
    Column: string;      // referenced column
    Confidence: Single;  // 0.0~1.0 (strength of the name match)
  end;

  /// <summary>
  ///   Inference result of one column.
  /// </summary>
  TInferredColumn = record
    SourceColumnIndex: Integer;  // column index of the Analyzer
    Name: string;                 // DB identifier (normalized)
    OriginalHeader: string;       // traceability for the user
    DbType: string;               // 'INTEGER', 'TEXT', 'REAL', 'DATE', 'BOOLEAN'
    DbTypeMaxLen: Integer;        // N when VARCHAR(N) (0 for TEXT)
    IsNullable: Boolean;
    IsPrimaryKey: Boolean;
    IsAutoIncrement: Boolean;
    IsUnique: Boolean;
    DetectedPattern: string;      // 'date_ko', 'currency_won', 'email', 'phone_kr', 'biznum'
    ForeignKey: TInferredFK;
  end;

  /// <summary>
  ///   Inference of one table (= 1 sheet).
  /// </summary>
  TInferredTable = record
    SourceSheetIndex: Integer;
    Name: string;                  // DB identifier (normalized)
    OriginalSheetName: string;
    Comment: string;               // Korean table description (DB comment)
    Columns: TArray<TInferredColumn>;
    HeaderRow: Integer;            // 1-based
    RowCount: Integer;             // number of data rows
    Issues: TArray<string>;
  end;

  /// <summary>
  ///   The whole import plan.
  /// </summary>
  TImportPlan = record
    SourceWorkbook: TExcelWorkbookMeta;
    TargetDialect: string;         // 'sqlite' / 'postgresql' / 'mysql' / 'mssql' / 'oracle'
    Tables: TArray<TInferredTable>;
  end;

  /// <summary>Helper that builds an import plan of DDL candidates from Excel metadata. Used through class methods
/// only.</summary>
  TSchemaInferrer = class
  private
    const PK_HINT_NAMES: array[0..6] of string = (
      'id', '번호', 'no', '코드', 'code', 'key', 'pk'
    );
  private
    class function NormalizeIdentifier(const ARaw: string; const AFallback: string): string; static;
    class function InferColumnType(const AStats: TExcelTypeStats; const ASampleValues: TArray<string>; out APattern: string): string; static;
    class function DetectKoreanPattern(const ASamples: TArray<string>; out APattern: string): Boolean; static;
    class procedure CollectSampleValues(const ASheetMeta: TExcelSheetMeta; AColIdx: Integer; out ASamples: TArray<string>); static;
    class procedure InferTable(const ASheetMeta: TExcelSheetMeta; out ATable: TInferredTable); static;
    class function PickPKCandidate(const ATable: TInferredTable): Integer; static;
    class procedure InferForeignKeys(var APlan: TImportPlan); static;
  public
    /// <summary>
    ///   Metadata -> DDL candidate plan.
    /// </summary>
    class function Infer(const AMeta: TExcelWorkbookMeta; const ATargetDialect: string = 'sqlite'): TImportPlan; static;
  end;

implementation

{$REGION 'TSchemaInferrer'}
class function TSchemaInferrer.NormalizeIdentifier(const ARaw: string;
  const AFallback: string): string;
const
  RESERVED: array[0..14] of string = (
    'order', 'group', 'user', 'select', 'from', 'where', 'table',
    'index', 'view', 'trigger', 'check', 'desc', 'asc', 'limit', 'offset'
  );
var
  I: Integer;
  C: Char;
  SB: TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    for I := 1 to Length(ARaw) do
    begin
      C := ARaw[I];
      case C of
        'A'..'Z': SB.Append(Char(Ord(C) + 32));  // 소문자화
        'a'..'z', '0'..'9', '_':
          SB.Append(C);
        ' ', '-', '.', '/', '\', '(', ')':
          SB.Append('_');
      else
        if Ord(C) >= 128 then
          SB.Append(C)  // 한글 등 유니코드 보존
        else
          ; // 특수문자 제거
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;

  Result := Result.Trim(['_']);
  while Pos('__', Result) > 0 do
    Result := Result.Replace('__', '_');

  if Result = '' then
    Result := AFallback;

  { 첫 글자가 숫자면 prefix }
  if (Length(Result) > 0) and CharInSet(Result[1], ['0'..'9']) then
    Result := 'col_' + Result;

  { 예약어 충돌 }
  for var W in RESERVED do
    if SameText(Result, W) then
    begin
      Result := Result + '_';
      Break;
    end;
end;

class procedure TSchemaInferrer.CollectSampleValues(
  const ASheetMeta: TExcelSheetMeta; AColIdx: Integer;
  out ASamples: TArray<string>);
begin
  { Analyzer 가 수집 시점에 통계만 모았고 원본 값은 미저장 — 패턴 검사용 표본은
    Phase 1 에서는 단순히 빈 배열. 향후 Analyzer 가 첫 N 개 샘플 값을 보존하도록 확장. }
  SetLength(ASamples, 0);
end;

class function TSchemaInferrer.DetectKoreanPattern(
  const ASamples: TArray<string>; out APattern: string): Boolean;
var
  LDateRe, LWonRe, LEmailRe, LPhoneRe, LBizRe: TRegEx;
  LDateMatch, LWonMatch, LEmailMatch, LPhoneMatch, LBizMatch: Integer;
begin
  Result := False;
  APattern := '';
  if Length(ASamples) = 0 then
  begin
    Exit;
  end;

  { 한국 날짜 — yyyy-mm-dd, yyyy/mm/dd, yyyy.mm.dd, yyyy년 mm월 dd일 }
  LDateRe := TRegEx.Create('^\s*\d{4}[-./년]\s*\d{1,2}[-./월]\s*\d{1,2}일?\s*$');
  { 통화 — 1234원, ₩1,234, $1,234.56 }
  LWonRe := TRegEx.Create('^\s*[₩$]?\s*[\d,]+\.?\d*\s*원?\s*$');
  LEmailRe := TRegEx.Create('^[\w.+-]+@[\w-]+\.[\w.-]+$');
  LPhoneRe := TRegEx.Create('^(0\d{1,2}-\d{3,4}-\d{4})$');
  LBizRe := TRegEx.Create('^\d{3}-\d{2}-\d{5}$');

  LDateMatch := 0; LWonMatch := 0; LEmailMatch := 0;
  LPhoneMatch := 0; LBizMatch := 0;
  for var V in ASamples do
  begin
    if LDateRe.IsMatch(V) then Inc(LDateMatch)
    else if LBizRe.IsMatch(V) then Inc(LBizMatch)
    else if LPhoneRe.IsMatch(V) then Inc(LPhoneMatch)
    else if LEmailRe.IsMatch(V) then Inc(LEmailMatch)
    else if LWonRe.IsMatch(V) and (Pos('원', V) > 0) then Inc(LWonMatch);
  end;

  var LThresh := Max(1, Length(ASamples) * 80 div 100);
  if LDateMatch >= LThresh then begin APattern := 'date_ko'; Exit(True); end;
  if LBizMatch >= LThresh then begin APattern := 'biznum'; Exit(True); end;
  if LPhoneMatch >= LThresh then begin APattern := 'phone_kr'; Exit(True); end;
  if LEmailMatch >= LThresh then begin APattern := 'email'; Exit(True); end;
  if LWonMatch >= LThresh then begin APattern := 'currency_won'; Exit(True); end;
end;

class function TSchemaInferrer.InferColumnType(
  const AStats: TExcelTypeStats;
  const ASampleValues: TArray<string>;
  out APattern: string): string;
var
  LNonNull: Integer;
  LIntPct, LRealPct, LBoolPct, LDatePct, LTextPct: Single;
begin
  APattern := '';
  LNonNull := AStats.SampleSize - AStats.NullCount;
  if LNonNull <= 0 then
  begin
    Result := 'TEXT';
    Exit;
  end;

  LIntPct  := AStats.IntCount  / LNonNull;
  LRealPct := AStats.RealCount / LNonNull;
  LBoolPct := AStats.BoolCount / LNonNull;
  LDatePct := AStats.DateCount / LNonNull;
  LTextPct := AStats.TextCount / LNonNull;

  { 1) 표본의 95%+ 가 정수 → INTEGER }
  if LIntPct >= 0.95 then
  begin
    Exit('INTEGER');
  end;

  { 2) 정수+실수 합산 95%+ → REAL }
  if (LIntPct + LRealPct) >= 0.95 then
  begin
    Exit('REAL');
  end;

  { 3) 날짜 80%+ → DATE (Excel 셀 타입 기반) }
  if LDatePct >= 0.80 then
  begin
    Exit('DATE');
  end;

  { 4) Bool 95%+ → BOOLEAN }
  if LBoolPct >= 0.95 then
  begin
    Exit('BOOLEAN');
  end;

  { 5) 한국 패턴 검사 (텍스트로 분류된 셀) }
  if (LTextPct >= 0.50) and DetectKoreanPattern(ASampleValues, APattern) then
  begin
    case IndexStr(APattern, ['date_ko', 'currency_won']) of
      0: Exit('DATE');
      1: Exit('REAL');
    else
      Exit('TEXT');  // email/phone/biznum 은 TEXT 로 보존
    end;
  end;

  Result := 'TEXT';
end;

class procedure TSchemaInferrer.InferTable(
  const ASheetMeta: TExcelSheetMeta; out ATable: TInferredTable);
var
  LCol: TInferredColumn;
  LSamples: TArray<string>;
begin
  ATable := Default(TInferredTable);
  ATable.SourceSheetIndex := ASheetMeta.SheetIndex;
  ATable.OriginalSheetName := ASheetMeta.Name;
  ATable.Name := NormalizeIdentifier(ASheetMeta.Name,
    Format('sheet_%d', [ASheetMeta.SheetIndex + 1]));
  ATable.HeaderRow := ASheetMeta.HeaderRow;
  ATable.RowCount := ASheetMeta.RowCount;
  ATable.Issues := ASheetMeta.Issues;

  SetLength(ATable.Columns, Length(ASheetMeta.Columns));
  for var I := 0 to High(ASheetMeta.Columns) do
  begin
    LCol := Default(TInferredColumn);
    LCol.SourceColumnIndex := ASheetMeta.Columns[I].Index;
    LCol.OriginalHeader := ASheetMeta.Columns[I].HeaderText;
    LCol.Name := NormalizeIdentifier(ASheetMeta.Columns[I].HeaderText,
      Format('col_%d', [I + 1]));

    CollectSampleValues(ASheetMeta, I, LSamples);
    LCol.DbType := InferColumnType(ASheetMeta.Columns[I].TypeStats,
      LSamples, LCol.DetectedPattern);

    { TEXT 타입은 MaxLen 의 1.5배로 VARCHAR(N) 추정 — Phase 2 에서 dialect 별 }
    if LCol.DbType = 'TEXT' then
      LCol.DbTypeMaxLen := Max(50, ASheetMeta.Columns[I].TypeStats.MaxLen * 3 div 2);

    LCol.IsNullable := ASheetMeta.Columns[I].TypeStats.NullCount > 0;
    LCol.IsUnique := (ASheetMeta.Columns[I].TypeStats.UniqueCount > 0) and
      (ASheetMeta.Columns[I].TypeStats.UniqueCount =
       ASheetMeta.Columns[I].TypeStats.SampleSize -
       ASheetMeta.Columns[I].TypeStats.NullCount);

    ATable.Columns[I] := LCol;
  end;

  { PK 후보 1개 선정 }
  var LPkIdx := PickPKCandidate(ATable);
  if LPkIdx >= 0 then
  begin
    ATable.Columns[LPkIdx].IsPrimaryKey := True;
    ATable.Columns[LPkIdx].IsNullable := False;
    if (ATable.Columns[LPkIdx].DbType = 'INTEGER') and
       SameText(ATable.Columns[LPkIdx].Name, 'id') then
      ATable.Columns[LPkIdx].IsAutoIncrement := True;
  end;
end;

class function TSchemaInferrer.PickPKCandidate(
  const ATable: TInferredTable): Integer;
var
  LBestScore, LScore: Integer;
  LBestIdx: Integer;
  LLowerName: string;
begin
  LBestIdx := -1;
  LBestScore := 0;
  for var I := 0 to High(ATable.Columns) do
  begin
    var C := ATable.Columns[I];
    LScore := 0;
    if not C.IsUnique then
    begin
      Continue;
    end;

    if C.IsNullable then
    begin
      Continue;
    end;

    LLowerName := C.Name.ToLower;
    { 이름 힌트 점수 }
    for var H in PK_HINT_NAMES do
      if (LLowerName = H) or LLowerName.EndsWith('_' + H) then
      begin
        Inc(LScore, 10);
        Break;
      end;

    { 타입 점수 — INTEGER PK 선호 }
    if C.DbType = 'INTEGER' then Inc(LScore, 5)
    else if C.DbType = 'TEXT' then Inc(LScore, 1);

    { 첫 컬럼 보너스 }
    if I = 0 then
    begin
      Inc(LScore, 2);
    end;

    if LScore > LBestScore then
    begin
      LBestScore := LScore;
      LBestIdx := I;
    end;
  end;

  { 최소 점수 5 미만이면 PK 안 잡음 }
  if LBestScore < 5 then
  begin
    Exit(-1);
  end;

  Result := LBestIdx;
end;

class procedure TSchemaInferrer.InferForeignKeys(var APlan: TImportPlan);
begin
  { 시트 A 의 컬럼 X 가 시트 B 의 PK 와:
      1) 정확히 동일 이름 (예: customer_id ↔ customer_id) → confidence 1.0
      2) <table_name>_<pk_name> 형식 (customer_id ↔ customer.id) → 0.9
      3) <table_name> 단순 매칭 (customer_no ↔ customer.no) → 0.7
    PK 가 없는 시트는 참조 대상 아님. }
  for var I := 0 to High(APlan.Tables) do
    for var J := 0 to High(APlan.Tables[I].Columns) do
    begin
      var ColA := APlan.Tables[I].Columns[J];
      if ColA.IsPrimaryKey then
      begin
        Continue;
      end;

      var LBestConf: Single := 0;
      var LBestRefTable := '';
      var LBestRefCol := '';

      for var K := 0 to High(APlan.Tables) do
      begin
        if K = I then
        begin
          Continue;
        end;

        var TblB := APlan.Tables[K];

        { TblB 에서 PK 컬럼 찾기 }
        var LPkIdx := -1;
        for var P := 0 to High(TblB.Columns) do
          if TblB.Columns[P].IsPrimaryKey then
          begin
            LPkIdx := P;
            Break;
          end;
        if LPkIdx < 0 then
        begin
          Continue;
        end;

        var PkCol := TblB.Columns[LPkIdx];
        if PkCol.DbType <> ColA.DbType then
        begin
          Continue;
        end;

        var LConf: Single := 0;
        var LColLow := ColA.Name.ToLower;
        var LTblLow := TblB.Name.ToLower;
        var LPkLow := PkCol.Name.ToLower;

        if SameText(ColA.Name, PkCol.Name) and (TblB.Name <> APlan.Tables[I].Name) then
          LConf := 1.0
        else
        if LColLow = (LTblLow + '_' + LPkLow) then
          LConf := 0.9
        else
        if LColLow = (LTblLow + '_id') then
          LConf := 0.85
        else
        if LColLow.StartsWith(LTblLow + '_') then
          LConf := 0.7;

        if LConf > LBestConf then
        begin
          LBestConf := LConf;
          LBestRefTable := TblB.Name;
          LBestRefCol := PkCol.Name;
        end;
      end;

      if LBestConf >= 0.7 then
      begin
        APlan.Tables[I].Columns[J].ForeignKey.Enabled := True;
        APlan.Tables[I].Columns[J].ForeignKey.Table := LBestRefTable;
        APlan.Tables[I].Columns[J].ForeignKey.Column := LBestRefCol;
        APlan.Tables[I].Columns[J].ForeignKey.Confidence := LBestConf;
      end;
    end;
end;

class function TSchemaInferrer.Infer(
  const AMeta: TExcelWorkbookMeta;
  const ATargetDialect: string): TImportPlan;
begin
  Result := Default(TImportPlan);
  Result.SourceWorkbook := AMeta;
  Result.TargetDialect := ATargetDialect;

  SetLength(Result.Tables, Length(AMeta.Sheets));
  for var I := 0 to High(AMeta.Sheets) do
    InferTable(AMeta.Sheets[I], Result.Tables[I]);

  InferForeignKeys(Result);
end;

{$ENDREGION}

end.
