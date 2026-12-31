/// <summary>
///   xlsx export writer — wraps FBXlsx (Data.Excel.Xlsx.Api).
///   With the ColumnType hint, string values are written as typed cells (Int/Float/Date/Bool), and on a parse
///   failure it always falls back to a string cell to prevent data loss.
///   File-native (implements WriteFile) — streams are handled by the base bridge (temporary file->copy).
/// </summary>
unit Data.Export.Xlsx;

interface

resourcestring
  SXlsxWorkbookCreateFailed = 'xlsx 워크북 생성 실패';
  SXlsxSheetOpenFailed = 'xlsx 시트 열기 실패';
  SXlsxSaveFailed = 'xlsx 저장 실패';
  SXlsxCellWriteFailed = 'xlsx 셀 쓰기 실패(행 %d, 열 %d) — 시트 한계(1,048,576행·16,384열)를 넘었을 수 있습니다';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DateUtils,
  Data.Excel.Xlsx.Api,
  Data.Export.Types,
  Data.Export.Base,
  Data.Export.Manager,
  System.Lang;
{$ENDREGION}

type
  TXlsxExportFormat = class(TExportFormatBase)
  strict private
    procedure WriteCell(ASheet: HXlsxSheet; AXlsxRow, AXlsxCol: Integer; const ASource: IExportSource; ASrcCol: Integer);
  public
    function  FormatName: string; override;
    function  FileExtension: string; override;
    procedure WriteFile(const ASource: IExportSource; const AFileName: string; const AOptions: TExportOptions); override;
  end;

function TXlsxExportFormat.FormatName: string;
begin
  Result := 'xlsx';
end;

function TXlsxExportFormat.FileExtension: string;
begin
  Result := 'xlsx';
end;

{ 주의: 셀 쓰기 결과를 버리지 않는다 — 시트 한계를 넘은 행이 소리 없이 사라졌다. }
procedure CheckCell(ARc, ARow, ACol: Integer);
begin
  if ARc <> XLSX_OK then
  begin
    raise EExportError.Create(SRes(@SXlsxCellWriteFailed, [ARow, ACol]));
  end;
end;

{ ISO(yyyy-mm-dd[ hh:nn:ss] 또는 T 구분) 를 먼저 로캘과 무관하게 읽고, 아니면 이 PC 로캘로 읽는다 —
  로캘로 먼저 읽으면 en-US 에서 ISO 날짜가 글자 셀이 되거나 일·월이 뒤바뀐다. }
function TryParseDate(const AValue: string; out ADate: TDateTime): Boolean;
begin
  var LFs := TFormatSettings.Invariant;
  LFs.DateSeparator := '-';
  LFs.ShortDateFormat := 'yyyy-mm-dd';
  LFs.TimeSeparator := ':';
  LFs.LongTimeFormat := 'hh:nn:ss';
  LFs.DecimalSeparator := '.';

  if (Length(AValue) >= 10) and (AValue[5] = '-') and (AValue[8] = '-') then
  begin
    if TryStrToDateTime(AValue.Replace('T', ' '), ADate, LFs) then
      Exit(True);

    if TryISO8601ToDate(AValue, ADate, False) then
      Exit(True);
  end;

  Result := TryStrToDateTime(AValue, ADate);
end;

// 지수부를 뺀 숫자 개수에서 앞쪽 0 을 뺀 값 — Excel 숫자 셀이 정확히 담는 한계(15)와 비교한다.
function SignificantDigits(const AValue: string): Integer;
begin
  Result := 0;
  var LLeading := True;
  for var LCh in AValue do
  begin
    if CharInSet(LCh, ['e', 'E']) then
    begin
      Break;
    end;

    if not CharInSet(LCh, ['0'..'9']) then
    begin
      Continue;
    end;

    if LLeading and (LCh = '0') then
    begin
      Continue;
    end;

    LLeading := False;
    Inc(Result);
  end;
end;

procedure TXlsxExportFormat.WriteCell(ASheet: HXlsxSheet; AXlsxRow, AXlsxCol: Integer;
  const ASource: IExportSource; ASrcCol: Integer);
begin
  var LVal := ASource.Value(ASrcCol);

  case ASource.ColumnType(ASrcCol) of
    ectInteger, ectFloat:
      begin
        // 주의: 정규 표기이고 유효 숫자가 15자리 이하일 때만 숫자 셀 — 그 밖은 아래 글자 셀로 내려간다.
        //   '00123' 은 123 이 되고, 16자리 넘는 ID 는 Excel 이 끝자리를 0 으로 바꾼다.
        if ExportIsPlainNumber(LVal) and (SignificantDigits(LVal) <= 15) then
        begin
          var LI: Int64;
          if TryStrToInt64(LVal, LI) then
          begin
            CheckCell(XLSX_SetCellInt(ASheet, AXlsxRow, AXlsxCol, LI), AXlsxRow, AXlsxCol);
            Exit;
          end;

          var LF: Double;
          if TryStrToFloat(LVal, LF, TFormatSettings.Invariant) then
          begin
            CheckCell(XLSX_SetCellFloat(ASheet, AXlsxRow, AXlsxCol, LF), AXlsxRow, AXlsxCol);
            Exit;
          end;
        end;
      end;
    ectBoolean:
      begin
        var LLow := LVal.ToLower;
        if (LLow = 'true') or (LLow = '1') or (LLow = 't') or (LLow = 'yes') then
        begin
          CheckCell(XLSX_SetCellBool(ASheet, AXlsxRow, AXlsxCol, 1), AXlsxRow, AXlsxCol);
          Exit;
        end;

        if (LLow = 'false') or (LLow = '0') or (LLow = 'f') or (LLow = 'no') then
        begin
          CheckCell(XLSX_SetCellBool(ASheet, AXlsxRow, AXlsxCol, 0), AXlsxRow, AXlsxCol);
          Exit;
        end;
      end;
    ectDate, ectDateTime:
      begin
        var LD: TDateTime;
        if TryParseDate(LVal, LD) then
        begin
          CheckCell(XLSX_SetCellDate(ASheet, AXlsxRow, AXlsxCol, LD), AXlsxRow, AXlsxCol);
          Exit;
        end;
      end;
    ectText:
      begin
        { 자동 숫자 감지 — 왕복 일치 시만(선행0·지수·긴ID 문자열 보존) }
        var LNum: Double;
        if (LVal <> '') and TryStrToFloat(LVal, LNum) and (FloatToStr(LNum) = LVal) then
        begin
          CheckCell(XLSX_SetCellFloat(ASheet, AXlsxRow, AXlsxCol, LNum), AXlsxRow, AXlsxCol);
          Exit;
        end;
      end;
  end;

  { 폴백 — 파싱 실패/텍스트는 문자열 셀 }
  CheckCell(XLSX_SetCellString(ASheet, AXlsxRow, AXlsxCol, PWideChar(LVal)), AXlsxRow, AXlsxCol);
end;

procedure TXlsxExportFormat.WriteFile(const ASource: IExportSource; const AFileName: string;
  const AOptions: TExportOptions);
begin
  var LBook := XLSX_Create(PWideChar(AFileName));
  if LBook = nil then
  begin
    raise EExportError.Create(SRes(@SXlsxWorkbookCreateFailed));
  end;

  try
    { 자동 생성된 Sheet1 을 원하는 이름으로 리네임 }
    if (AOptions.Xlsx.SheetName <> '') and not SameText(AOptions.Xlsx.SheetName, 'Sheet1') then
    begin
      if XLSX_RenameSheet(LBook, 'Sheet1', PWideChar(AOptions.Xlsx.SheetName)) <> XLSX_OK then
      begin
        { 시트명 무효(31자 초과·금지문자 등) — 치명 아님, 기본 Sheet1 로 의도적 폴백 }
      end;
    end;

    var LSheet := XLSX_OpenSheet(LBook, 0);
    if LSheet = nil then
    begin
      raise EExportError.Create(SRes(@SXlsxSheetOpenFailed));
    end;

    try
      var LCols := ASource.ColumnCount;
      { 셀 좌표는 1-based(Excel 관행) — 헤더=행1, 데이터=행2+, 열=1+ }
      var LRow := 1;

      if AOptions.IncludeHeader then
      begin
        for var C := 0 to LCols - 1 do
        begin
          var LName := ASource.ColumnName(C);
          CheckCell(XLSX_SetCellString(LSheet, LRow, C + 1, PWideChar(LName)), LRow, C + 1);
        end;

        Inc(LRow);
      end;

      ASource.Reset;
      while ASource.MoveNext do
      begin
        for var C := 0 to LCols - 1 do
        begin
          if ASource.IsNull(C) then
          begin
            Continue;   { NULL → 빈 셀 }
          end;

          WriteCell(LSheet, LRow, C + 1, ASource, C);
        end;

        Inc(LRow);
      end;
    finally
      XLSX_CloseSheet(LSheet);
    end;

    if XLSX_Save(LBook) <> XLSX_OK then
    begin
      raise EExportError.Create(SRes(@SXlsxSaveFailed));
    end;
  finally
    XLSX_Close(LBook);
  end;
end;

var
  XlsxResStrings: array[0..3] of TResStringItem;

initialization
  XlsxResStrings[0].Res := @SXlsxWorkbookCreateFailed; XlsxResStrings[0].Name := 'SXlsxWorkbookCreateFailed';
  XlsxResStrings[1].Res := @SXlsxSheetOpenFailed; XlsxResStrings[1].Name := 'SXlsxSheetOpenFailed';
  XlsxResStrings[2].Res := @SXlsxSaveFailed; XlsxResStrings[2].Name := 'SXlsxSaveFailed';
  XlsxResStrings[3].Res := @SXlsxCellWriteFailed; XlsxResStrings[3].Name := 'SXlsxCellWriteFailed';
  RegisterLangStrings('Data.Export.Xlsx', XlsxResStrings);
  TDataExport.RegisterFormat(TXlsxExportFormat.Create);

finalization
  UnregisterLangStrings(XlsxResStrings);

end.
