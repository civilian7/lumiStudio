/// <summary>
///   XLSX file reading — a per-sheet reader that wraps <c>Data.Excel.Xlsx.Api</c>.
/// </summary>
/// <remarks>
///   The counterpart of export (<c>Data.Export.Xlsx</c>). If consumers called the handle API directly, each
///   would rewrite 1-based coordinates, buffer size negotiation and handle lifetime, so there is one copy here.
///
///   <para>Warning: why it is in FBXlsx and not FBExport: both the grid
///   (FBControls) and DB loading (FBDatabase) use it, and FBDatabase is a thin
///   package. Putting it in FBExport would make that thin package require the whole export code.</para>
/// </remarks>
unit Data.Excel.Import.Xlsx;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

resourcestring
  SXlsxOpenFailed = 'xlsx 파일을 열지 못했습니다: %s';
  SXlsxOpenFailedReason = 'xlsx 파일을 열지 못했습니다: %s (%s)';
  SXlsxFileNotFound = 'xlsx 파일이 없습니다: %s';
  SXlsxSheetNotFound = 'xlsx 시트를 찾지 못했습니다: %s';
  SXlsxTooManyCells = 'xlsx 시트가 너무 큽니다 — %d행 × %d열은 한 번에 읽을 수 있는 한도를 넘습니다';

type
  /// <summary>An error while reading xlsx.</summary>
  EXlsxImportError = class(Exception);

  /// <summary>One merged cell. Coordinates are 0-based (not Excel's 1-based).</summary>
  TXlsxMergeInfo = record
    Row: Integer;
    Col: Integer;
    /// <summary>Number of merged rows. 1 or more.</summary>
    RowSpan: Integer;
    /// <summary>Number of merged columns. 1 or more.</summary>
    ColSpan: Integer;
  end;

  /// <summary>The result of reading one whole sheet.</summary>
  /// <remarks>
  ///   Warning: values are all strings. The cell kind (number, date) is Excel formatting, not the value
  ///   itself, and receivers (grid, DB) each interpret it differently, so no type is decided here.
  ///   Dates are the only exception: <c>TDateTime</c> is turned into a locale-formatted string — the serial
  ///   number as is would be unreadable to people.
  /// </remarks>
  TXlsxSheetData = record
    Name: string;
    RowCount: Integer;
    ColCount: Integer;
    /// <summary><c>[row][column]</c>, 0-based.</summary>
    Cells: TArray<TArray<string>>;
    Merges: TArray<TXlsxMergeInfo>;

    /// <summary>Out of range gives an empty string instead of an exception.</summary>
    function Cell(ARow, ACol: Integer): string;
  end;

  /// <summary>Entry point for reading xlsx (class methods).</summary>
  TXlsxImport = class
  strict private
    class function CellText(ASheet: Pointer; ARow, ACol: Integer): string; static;
    class function HandleText(AProc: TFunc<PWideChar, Integer, Integer>): string; static;
    class function OpenBook(const AFileName: string): Pointer; static;
  public
    /// <summary>Returns the sheet names of the workbook in order.</summary>
    /// <exception cref="EXlsxImportError">When the file does not exist or cannot be opened.</exception>
    class function SheetNames(const AFileName: string): TArray<string>;
    /// <summary>Reads one sheet by index (0 = first sheet).</summary>
    /// <exception cref="EXlsxImportError">When the file or sheet cannot be opened, or the sheet exceeds the
    /// limit.</exception>
    class function ReadSheet(const AFileName: string; ASheetIndex: Integer = 0): TXlsxSheetData; overload;
    /// <summary>Reads one sheet by name.</summary>
    /// <exception cref="EXlsxImportError">When the file or sheet cannot be opened, or the sheet exceeds the
    /// limit.</exception>
    class function ReadSheet(const AFileName, ASheetName: string): TXlsxSheetData; overload;
  end;

const
  /// <summary>Limit of cells read at once — beyond it, reading fails instead of silently eating memory.</summary>
  XLSX_MAX_CELLS = 4 * 1000 * 1000;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Data.Excel.Xlsx.Api,
  System.Lang;
{$ENDREGION}

{$REGION 'TXlsxSheetData'}
function TXlsxSheetData.Cell(ARow, ACol: Integer): string;
begin
  Result := '';

  if (ARow < 0) or (ARow > High(Cells)) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol > High(Cells[ARow])) then
  begin
    Exit;
  end;

  Result := Cells[ARow][ACol];
end;
{$ENDREGION}

{$REGION 'TXlsxImport'}
class function TXlsxImport.HandleText(AProc: TFunc<PWideChar, Integer, Integer>): string;
begin
  Result := '';

  { 주의: 버퍼는 넉넉히 잡고 <미리 0 으로 채운다>. 이 API 가 성공 시 길이를 돌려주는지
    0(OK)을 돌려주는지 계약이 명시돼 있지 않아, 널 종단으로 읽는 편이 양쪽 모두에서 맞다.
    쓸 수 있는 길이보다 하나 크게 잡아 종단 문자 자리를 남긴다. }
  var LSize := 256;

  while LSize <= 64 * 1024 do
  begin
    var LBuf: TArray<WideChar>;
    SetLength(LBuf, LSize + 1);
    FillChar(LBuf[0], (LSize + 1) * SizeOf(WideChar), 0);

    var LRet := AProc(PWideChar(@LBuf[0]), LSize);

    if LRet = XLSX_BUFFER_TOO_SMALL then
    begin
      LSize := LSize * 4;
      Continue;
    end;

    if LRet < 0 then
    begin
      Exit;   { 빈 셀·오류 — 문자열 없음으로 본다 }
    end;

    Result := PWideChar(@LBuf[0]);
    Exit;
  end;
end;

class function TXlsxImport.CellText(ASheet: Pointer; ARow, ACol: Integer): string;
begin
  Result := '';

  var LKind := XLSX_GetCellType(ASheet, ARow, ACol);
  if LKind = XLSX_CELL_EMPTY then
  begin
    Exit;
  end;

  { only a date is decoded: its serial number, 45678, tells a reader nothing. A time without a day is a time }
  if LKind = XLSX_CELL_DATE then
  begin
    Result := XLSX_GetCellAsTimeText(ASheet, ARow, ACol);
    if Result <> '' then
    begin
      Exit;
    end;

    var LSerial := XLSX_GetCellAsDate(ASheet, ARow, ACol);
    if LSerial > 0 then
    begin
      Result := DateTimeToStr(TDateTime(LSerial));
      Exit;
    end;
  end;

  Result := HandleText(
    function(ABuf: PWideChar; ALen: Integer): Integer
    begin
      Result := XLSX_GetCellAsString(ASheet, ARow, ACol, ABuf, ALen);
    end);
end;

class function TXlsxImport.OpenBook(const AFileName: string): Pointer;
begin
  if not TFile.Exists(AFileName) then
  begin
    raise EXlsxImportError.CreateFmt(SRes(@SXlsxFileNotFound), [AFileName]);
  end;

  Result := XLSX_Open(PWideChar(AFileName));

  if Result = nil then
  begin
    // 엔진이 남긴 사유(손상된 압축·xlsx 가 아닌 파일 등) — 핸들이 없으므로 NULL 로 묻는다.
    var LReason := HandleText(
      function(ABuf: PWideChar; ALen: Integer): Integer
      begin
        Result := XLSX_GetLastError(nil, ABuf, ALen);
      end);

    if LReason <> '' then
    begin
      raise EXlsxImportError.CreateFmt(SRes(@SXlsxOpenFailedReason), [AFileName, LReason]);
    end;

    raise EXlsxImportError.CreateFmt(SRes(@SXlsxOpenFailed), [AFileName]);
  end;
end;

class function TXlsxImport.SheetNames(const AFileName: string): TArray<string>;
begin
  Result := nil;

  var LBook := OpenBook(AFileName);
  try
    var LCount := XLSX_GetSheetCount(LBook);
    if LCount <= 0 then
    begin
      Exit;
    end;

    SetLength(Result, LCount);
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := HandleText(
        function(ABuf: PWideChar; ALen: Integer): Integer
        begin
          Result := XLSX_GetSheetName(LBook, I, ABuf, ALen);
        end);
    end;
  finally
    XLSX_Close(LBook);
  end;
end;

class function TXlsxImport.ReadSheet(const AFileName: string;
  ASheetIndex: Integer = 0): TXlsxSheetData;
begin
  Result := Default(TXlsxSheetData);

  var LBook := OpenBook(AFileName);
  try
    var LSheet := XLSX_OpenSheet(LBook, ASheetIndex);
    if LSheet = nil then
    begin
      raise EXlsxImportError.CreateFmt(SRes(@SXlsxSheetNotFound), [IntToStr(ASheetIndex)]);
    end;

    try
      Result.Name := HandleText(
        function(ABuf: PWideChar; ALen: Integer): Integer
        begin
          Result := XLSX_GetSheetName(LBook, ASheetIndex, ABuf, ALen);
        end);

      var LRows := 0;
      var LCols := 0;
      if XLSX_GetSheetDimension(LSheet, LRows, LCols) <> XLSX_OK then
      begin
        Exit;
      end;

      if (LRows <= 0) or (LCols <= 0) then
      begin
        Exit;
      end;

      if Int64(LRows) * LCols > XLSX_MAX_CELLS then
      begin
        raise EXlsxImportError.CreateFmt(SRes(@SXlsxTooManyCells), [LRows, LCols]);
      end;

      Result.RowCount := LRows;
      Result.ColCount := LCols;
      SetLength(Result.Cells, LRows);

      { 주의: DLL 좌표는 1-based(엑셀 관행)다. 여기서 걷어내 바깥은 0-based 로만 다룬다. }
      for var R := 0 to LRows - 1 do
      begin
        SetLength(Result.Cells[R], LCols);
        for var C := 0 to LCols - 1 do
        begin
          Result.Cells[R][C] := CellText(LSheet, R + 1, C + 1);
        end;
      end;

      var LMerges := XLSX_GetMergedCellCount(LSheet);
      if LMerges > 0 then
      begin
        SetLength(Result.Merges, LMerges);
        var LKept := 0;

        for var I := 0 to LMerges - 1 do
        begin
          var LR1 := 0;
          var LC1 := 0;
          var LR2 := 0;
          var LC2 := 0;

          if XLSX_GetMergedCell(LSheet, I, LR1, LC1, LR2, LC2) <> XLSX_OK then
          begin
            Continue;
          end;

          Result.Merges[LKept].Row := LR1 - 1;
          Result.Merges[LKept].Col := LC1 - 1;
          Result.Merges[LKept].RowSpan := LR2 - LR1 + 1;
          Result.Merges[LKept].ColSpan := LC2 - LC1 + 1;
          Inc(LKept);
        end;

        SetLength(Result.Merges, LKept);
      end;
    finally
      XLSX_CloseSheet(LSheet);
    end;
  finally
    XLSX_Close(LBook);
  end;
end;

class function TXlsxImport.ReadSheet(const AFileName, ASheetName: string): TXlsxSheetData;
begin
  var LNames := SheetNames(AFileName);

  for var I := 0 to High(LNames) do
  begin
    if SameText(LNames[I], ASheetName) then
    begin
      Exit(ReadSheet(AFileName, I));
    end;
  end;

  raise EXlsxImportError.CreateFmt(SRes(@SXlsxSheetNotFound), [ASheetName]);
end;
{$ENDREGION}

var
  XlsxResStrings: array[0..4] of TResStringItem;

initialization
  XlsxResStrings[0].Res := @SXlsxOpenFailed; XlsxResStrings[0].Name := 'SXlsxOpenFailed';
  XlsxResStrings[1].Res := @SXlsxOpenFailedReason; XlsxResStrings[1].Name := 'SXlsxOpenFailedReason';
  XlsxResStrings[2].Res := @SXlsxFileNotFound; XlsxResStrings[2].Name := 'SXlsxFileNotFound';
  XlsxResStrings[3].Res := @SXlsxSheetNotFound; XlsxResStrings[3].Name := 'SXlsxSheetNotFound';
  XlsxResStrings[4].Res := @SXlsxTooManyCells; XlsxResStrings[4].Name := 'SXlsxTooManyCells';
  RegisterLangStrings('Data.Excel.Import.Xlsx', XlsxResStrings);

finalization
  UnregisterLangStrings(XlsxResStrings);

end.
