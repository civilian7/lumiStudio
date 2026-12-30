/// <summary>
///   Excel Smart Import — XLSX 워크북 구조 분석.
///   Data.Excel.Xlsx.Api 로 읽는다. 시트별 메타데이터(데이터 영역, 헤더, 컬럼 통계, PK/FK 후보)
///   추출. TSchemaInferrer 가 이 결과로 DDL 후보 설계.
/// </summary>
unit Data.Excel.Analyzer;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Excel.Xlsx.Api;
{$ENDREGION}

type
  /// <summary>
  ///   셀 타입 통계 — 컬럼별 표본 검사 결과.
  /// </summary>
  TExcelTypeStats = record
    IntCount: Integer;       // 정수로 파싱 가능
    RealCount: Integer;      // 실수로 파싱 가능
    DateCount: Integer;      // 날짜 패턴 (Excel serial 또는 한국어 날짜 문자열)
    BoolCount: Integer;      // T/F, Y/N, 0/1, true/false
    TextCount: Integer;      // 텍스트만
    NullCount: Integer;      // 빈 셀
    MaxLen: Integer;         // 텍스트 최대 길이
    UniqueCount: Integer;    // 표본 내 distinct 값 (PK 후보 판정)
    SampleSize: Integer;     // 검사한 행 수
  end;

  /// <summary>
  ///   한 컬럼의 메타데이터.
  /// </summary>
  TExcelColumnMeta = record
    Index: Integer;          // 0-based 컬럼 인덱스 (헤더 행 기준)
    Letter: string;          // 'A', 'B', ..., 'AA' — 디버그용
    HeaderText: string;      // 헤더 셀의 텍스트
    TypeStats: TExcelTypeStats;
    HasMergedCells: Boolean; // 데이터 영역에 병합 셀 영향
  end;

  /// <summary>
  ///   한 시트의 메타데이터.
  /// </summary>
  TExcelSheetMeta = record
    Name: string;            // 시트 이름
    SheetIndex: Integer;     // 0-based
    RowCount: Integer;       // 데이터 행 (헤더 제외)
    HeaderRow: Integer;      // 헤더 행 번호 (1-based) — 보통 1
    ColumnCount: Integer;
    Columns: TArray<TExcelColumnMeta>;
    Issues: TArray<string>;  // 'merged_cells', 'multiple_tables', 'no_header' 등
  end;

  /// <summary>
  ///   전체 워크북 분석 결과.
  /// </summary>
  TExcelWorkbookMeta = record
    FilePath: string;
    Sheets: TArray<TExcelSheetMeta>;
    LoadError: string;       // 비어있지 않으면 분석 실패
  end;

  /// <summary>
  ///   Excel 워크북 분석기. 단일 진입점 Analyze() — 모든 메타데이터 추출.
  /// </summary>
  TExcelAnalyzer = class
  private
    const MAX_SAMPLE_ROWS = 1000;  // 컬럼 통계용 표본 한도
    class function ColumnLetter(AIndex: Integer): string; static;
    class procedure AnalyzeSheet(ASheet: HXlsxSheet; const ASheetName: string; ASheetIndex: Integer; out AMeta: TExcelSheetMeta); static;
    class procedure AnalyzeColumn(ASheet: HXlsxSheet; AColIdx: Integer; AHeaderRow: Integer; ADataRowCount: Integer; var ACol: TExcelColumnMeta); static;
  public
    /// <summary>
    ///   한 셀 값을 문자열로 읽음 (외부 사용 가능).
    /// </summary>
    /// <remarks>주의: 긴 셀(4095자 초과)은 큰 버퍼로 다시 읽는다 — 빈 값으로 돌려주면 NULL 로 세어 MaxLen 이 작게 나온다.</remarks>
    class function ReadCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer): string; static;
    /// <summary>
    ///   텍스트 셀을 정수 열로 셀 만한지 — 부호와 10진 숫자만, 앞자리 0 없음.
    /// </summary>
    /// <remarks>주의: TryStrToInt64 는 "$1F"(16진)도 받는다. "00123" 같은 코드는 앞의 0 이 뜻을 가지므로 텍스트로 둔다.</remarks>
    class function IsPlainInteger(const AValue: string): Boolean; static;
    /// <summary>부호·숫자·소수점·지수만으로 된 십진수 표기인지 — SQL 에 따옴표 없이 넣어도 되는 글자.</summary>
    class function IsPlainNumber(const AText: string): Boolean; static;
    /// <summary>
    ///   XLSX 파일 분석. LoadError 가 비어있으면 성공.
    /// </summary>
    class function Analyze(const AFilePath: string): TExcelWorkbookMeta; static;
  end;

implementation

{$REGION 'TExcelAnalyzer'}
class function TExcelAnalyzer.ColumnLetter(AIndex: Integer): string;
begin
  Result := '';
  Inc(AIndex);  // 1-based 변환
  while AIndex > 0 do
  begin
    Dec(AIndex);
    Result := Chr(Ord('A') + (AIndex mod 26)) + Result;
    AIndex := AIndex div 26;
  end;
end;

class function TExcelAnalyzer.ReadCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer): string;
const
  { Excel 셀 한 칸의 최대 글자 수 32767 + 종료 널. }
  BIG_LEN = 32768;
var
  LBuf: array[0..4095] of WideChar;
  LResult: Integer;
begin
  { 주의: 날짜 셀은 저장된 값이 일련번호다 — 그대로 읽으면 46021.5 가 날짜 열에 들어간다. }
  if XLSX_GetCellType(ASheet, ARow, ACol) = XLSX_CELL_DATE then
  begin
    var LSerial := XLSX_GetCellAsDate(ASheet, ARow, ACol);
    if LSerial >= 1 then
    begin
      { 초에 가장 가까운 때로: 일련번호는 이진 실수라 21:05:07 이 21:05:06.999 로 온다 }
      var LMoment := Round(LSerial * 86400) / 86400 + 1 / 864000;
      Exit(FormatDateTime(if Frac(LMoment) < 1 / 86400 then 'yyyy"-"mm"-"dd' else 'yyyy"-"mm"-"dd hh":"nn":"ss', LMoment));
    end;
  end;

  LResult := XLSX_GetCellAsString(ASheet, ARow, ACol, LBuf, Length(LBuf));
  if LResult = XLSX_OK then
    Exit(string(PWideChar(@LBuf[0])));

  if LResult <> XLSX_BUFFER_TOO_SMALL then
    Exit('');

  var LBig: TArray<WideChar>;
  SetLength(LBig, BIG_LEN);
  if XLSX_GetCellAsString(ASheet, ARow, ACol, @LBig[0], BIG_LEN) = XLSX_OK then
    Result := string(PWideChar(@LBig[0]))
  else
    Result := '';
end;

class function TExcelAnalyzer.IsPlainNumber(const AText: string): Boolean;
begin
  var LPos := 1;
  var LLen := Length(AText);
  if (LPos <= LLen) and CharInSet(AText[LPos], ['+', '-']) then
    Inc(LPos);

  var LDigits := 0;
  while (LPos <= LLen) and CharInSet(AText[LPos], ['0'..'9']) do
  begin
    Inc(LPos);
    Inc(LDigits);
  end;

  if (LPos <= LLen) and (AText[LPos] = '.') then
  begin
    Inc(LPos);
    while (LPos <= LLen) and CharInSet(AText[LPos], ['0'..'9']) do
    begin
      Inc(LPos);
      Inc(LDigits);
    end;
  end;

  if LDigits = 0 then
    Exit(False);

  if (LPos <= LLen) and CharInSet(AText[LPos], ['e', 'E']) then
  begin
    Inc(LPos);
    if (LPos <= LLen) and CharInSet(AText[LPos], ['+', '-']) then
      Inc(LPos);

    var LExpDigits := 0;
    while (LPos <= LLen) and CharInSet(AText[LPos], ['0'..'9']) do
    begin
      Inc(LPos);
      Inc(LExpDigits);
    end;

    if LExpDigits = 0 then
      Exit(False);
  end;

  Result := LPos > LLen;
end;

class function TExcelAnalyzer.IsPlainInteger(const AValue: string): Boolean;
begin
  var LStart := 1;
  if (AValue <> '') and (AValue[1] = '-') then
    LStart := 2;

  var LDigits := Length(AValue) - LStart + 1;
  if (LDigits <= 0) or (LDigits > 18) then
    Exit(False);

  if (LDigits > 1) and (AValue[LStart] = '0') then
    Exit(False);

  for var I := LStart to Length(AValue) do
    if not CharInSet(AValue[I], ['0'..'9']) then
      Exit(False);

  Result := True;
end;

class procedure TExcelAnalyzer.AnalyzeColumn(ASheet: HXlsxSheet; AColIdx: Integer; AHeaderRow: Integer; ADataRowCount: Integer; var ACol: TExcelColumnMeta);
var
  LSampleRows, LRow: Integer;
  LValue: string;
  LFloatVal: Double;
  LUnique: TDictionary<string, Boolean>;
  LCellType: Integer;
  LLowerVal: string;
begin
  ACol.TypeStats := Default(TExcelTypeStats);
  if ADataRowCount <= 0 then
  begin
    ACol.TypeStats.SampleSize := 0;
    Exit;
  end;

  if ADataRowCount > MAX_SAMPLE_ROWS then
    LSampleRows := MAX_SAMPLE_ROWS
  else
    LSampleRows := ADataRowCount;

  LUnique := TDictionary<string, Boolean>.Create;
  try
    for var I := 1 to LSampleRows do
    begin
      LRow := AHeaderRow + I;  // 1-based
      LCellType := XLSX_GetCellType(ASheet, LRow, AColIdx + 1);

      if LCellType = XLSX_CELL_EMPTY then
      begin
        Inc(ACol.TypeStats.NullCount);
        Continue;
      end;

      LValue := ReadCellAsString(ASheet, LRow, AColIdx + 1);
      if LValue = '' then
      begin
        Inc(ACol.TypeStats.NullCount);
        Continue;
      end;

      LUnique.AddOrSetValue(LValue, True);
      if Length(LValue) > ACol.TypeStats.MaxLen then
        ACol.TypeStats.MaxLen := Length(LValue);

      { 타입 분류 — 엔진의 셀 타입 우선, 텍스트는 패턴 검사 }
      case LCellType of
        XLSX_CELL_INTEGER:
          Inc(ACol.TypeStats.IntCount);
        XLSX_CELL_FLOAT:
          Inc(ACol.TypeStats.RealCount);
        XLSX_CELL_BOOLEAN:
          Inc(ACol.TypeStats.BoolCount);
        XLSX_CELL_DATE:
          Inc(ACol.TypeStats.DateCount);
        XLSX_CELL_STRING, XLSX_CELL_FORMULA:
          begin
            { 텍스트 셀이지만 숫자/Bool/날짜 패턴인지 추가 검사 }
            if IsPlainInteger(LValue) then
              Inc(ACol.TypeStats.IntCount)
            else
            if (not LValue.StartsWith('0') or LValue.StartsWith('0.') or (LValue = '0'))
              and TryStrToFloat(LValue, LFloatVal) then
              Inc(ACol.TypeStats.RealCount)
            else
            begin
              LLowerVal := LValue.ToLower.Trim;
              if (LLowerVal = 'true') or (LLowerVal = 'false') or
                 (LLowerVal = 'y') or (LLowerVal = 'n') or
                 (LLowerVal = 'yes') or (LLowerVal = 'no') or
                 (LLowerVal = 't') or (LLowerVal = 'f') then
                Inc(ACol.TypeStats.BoolCount)
              else
                Inc(ACol.TypeStats.TextCount);
              { 한국어 날짜 패턴은 Data.Excel.SchemaInferrer 에서 문자열 패턴으로 감지 }
            end;
          end;
      else
        Inc(ACol.TypeStats.TextCount);
      end;
    end;

    ACol.TypeStats.UniqueCount := LUnique.Count;
    ACol.TypeStats.SampleSize := LSampleRows;
  finally
    LUnique.Free;
  end;
end;

class procedure TExcelAnalyzer.AnalyzeSheet(ASheet: HXlsxSheet; const ASheetName: string; ASheetIndex: Integer; out AMeta: TExcelSheetMeta);
var
  LRowCount, LColCount: Integer;
  LHeaderRow: Integer;
  LHeader: string;
begin
  AMeta := Default(TExcelSheetMeta);
  AMeta.Name := ASheetName;
  AMeta.SheetIndex := ASheetIndex;

  if XLSX_GetSheetDimension(ASheet, LRowCount, LColCount) <> XLSX_OK then
  begin
    AMeta.Issues := AMeta.Issues + ['empty'];
    Exit;
  end;

  AMeta.ColumnCount := LColCount;

  { 헤더 행 감지 — 단순 정책: 첫 번째 비어있지 않은 행을 헤더로 가정.
    멀티 표 / 빈 헤더 / 병합 셀 처리는 사용자 수동 영역 선택 몫.
    주의: A 열만 보지 않고 행 전체를 본다 — B 열부터 시작하는 표가 「빈 시트」가 되거나 첫 데이터 행이 헤더로 잡혔다. }
  LHeaderRow := 1;
  while LHeaderRow <= LRowCount do
  begin
    var LAny := False;
    for var C := 1 to LColCount do
      if XLSX_GetCellType(ASheet, LHeaderRow, C) <> XLSX_CELL_EMPTY then
      begin
        LAny := True;
        Break;
      end;

    if LAny then
      Break;

    Inc(LHeaderRow);
  end;

  if LHeaderRow > LRowCount then
  begin
    AMeta.Issues := AMeta.Issues + ['empty'];
    Exit;
  end;

  AMeta.HeaderRow := LHeaderRow;
  AMeta.RowCount := LRowCount - LHeaderRow;  // 데이터 행 수 (헤더 제외)

  { 헤더 컬럼 추출 + 컬럼별 메타 분석 }
  SetLength(AMeta.Columns, LColCount);
  for var I := 0 to LColCount - 1 do
  begin
    LHeader := ReadCellAsString(ASheet, LHeaderRow, I + 1);
    AMeta.Columns[I].Index := I;
    AMeta.Columns[I].Letter := ColumnLetter(I);
    AMeta.Columns[I].HeaderText := LHeader;
    AnalyzeColumn(ASheet, I, LHeaderRow, AMeta.RowCount, AMeta.Columns[I]);
  end;

  if AMeta.RowCount = 0 then
    AMeta.Issues := AMeta.Issues + ['header_only'];
end;

class function TExcelAnalyzer.Analyze(const AFilePath: string): TExcelWorkbookMeta;
var
  LBook: HXlsxBook;
  LSheet: HXlsxSheet;
  LSheetCount: Integer;
  LNameBuf: array[0..255] of WideChar;
  LSheetName: string;
  LErrBuf: array[0..1023] of WideChar;
begin
  Result := Default(TExcelWorkbookMeta);
  Result.FilePath := AFilePath;

  if not FileExists(AFilePath) then
  begin
    Result.LoadError := 'File not found: ' + AFilePath;
    Exit;
  end;

  LBook := XLSX_Open(PWideChar(AFilePath));
  if LBook = nil then
  begin
    Result.LoadError := 'Failed to open XLSX file';
    Exit;
  end;

  try
    LSheetCount := XLSX_GetSheetCount(LBook);
    if LSheetCount <= 0 then
    begin
      XLSX_GetLastError(LBook, LErrBuf, Length(LErrBuf));
      Result.LoadError := 'No sheets in workbook: ' +
        WideString(PWideChar(@LErrBuf[0]));
      Exit;
    end;

    SetLength(Result.Sheets, LSheetCount);
    for var I := 0 to LSheetCount - 1 do
    begin
      if XLSX_GetSheetName(LBook, I, LNameBuf, Length(LNameBuf)) <> XLSX_OK then
      begin
        Result.Sheets[I].Name := Format('Sheet%d', [I + 1]);
        Continue;
      end;
      LSheetName := WideString(PWideChar(@LNameBuf[0]));

      LSheet := XLSX_OpenSheet(LBook, I);
      if LSheet = nil then
      begin
        Result.Sheets[I].Name := LSheetName;
        Result.Sheets[I].Issues := ['cannot_open'];
        Continue;
      end;
      try
        AnalyzeSheet(LSheet, LSheetName, I, Result.Sheets[I]);
      finally
        XLSX_CloseSheet(LSheet);
      end;
    end;
  finally
    XLSX_Close(LBook);
  end;
end;

{$ENDREGION}

end.
