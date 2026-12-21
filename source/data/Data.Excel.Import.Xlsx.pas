/// <summary>
///   XLSX 파일 읽기 — <c>Data.Excel.Xlsx.Api</c> 를 감싼 시트 단위 리더.
/// </summary>
/// <remarks>
///   내보내기(<c>Data.Export.Xlsx</c>)와 짝이다. 핸들 API 를 소비자가 직접 부르면
///   1-based 좌표·버퍼 크기 협상·핸들 수명을 저마다 다시 짜게 되므로 여기 한 벌만 둔다.
///
///   <para>주의: <b>FBExport 가 아니라 FBXlsx 에 있는 이유</b>: 그리드
///   (FBControls)와 DB 적재(FBDatabase)가 <b>둘 다</b> 이것을 쓰는데, FBDatabase 는 얇은
///   패키지다. FBExport 에 두면 그 얇은 패키지에 내보내기 전체를 물려야 한다.</para>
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
  /// <summary>xlsx 읽기 중의 오류.</summary>
  EXlsxImportError = class(Exception);

  /// <summary>병합된 칸 하나. 좌표는 <b>0-based</b>(엑셀의 1-based 가 아니다).</summary>
  TXlsxMergeInfo = record
    Row: Integer;
    Col: Integer;
    /// <summary>합쳐진 행 수. 1 이상.</summary>
    RowSpan: Integer;
    /// <summary>합쳐진 열 수. 1 이상.</summary>
    ColSpan: Integer;
  end;

  /// <summary>시트 하나를 통째로 읽어 온 결과.</summary>
  /// <remarks>
  ///   주의: 값은 <b>전부 문자열</b>이다. 셀 종류(숫자·날짜)는 엑셀 쪽 서식이지 값 자체가 아니고,
  ///   받는 쪽(그리드·DB)이 저마다 다르게 해석하므로 여기서 타입을 정하지 않는다.
  ///   날짜만은 예외로 <c>TDateTime</c> 을 지역 서식 문자열로 푼다 — 직렬 숫자를 그대로 내면
  ///   사람이 읽을 수 없기 때문이다.
  /// </remarks>
  TXlsxSheetData = record
    Name: string;
    RowCount: Integer;
    ColCount: Integer;
    /// <summary><c>[행][열]</c>, 0-based.</summary>
    Cells: TArray<TArray<string>>;
    Merges: TArray<TXlsxMergeInfo>;

    /// <summary>범위를 벗어나면 예외 대신 빈 문자열을 준다.</summary>
    function Cell(ARow, ACol: Integer): string;
  end;

  /// <summary>xlsx 읽기 진입점(클래스 메서드).</summary>
  TXlsxImport = class
  strict private
    class function CellText(ASheet: Pointer; ARow, ACol: Integer): string; static;
    class function HandleText(AProc: TFunc<PWideChar, Integer, Integer>): string; static;
    class function OpenBook(const AFileName: string): Pointer; static;
  public
    /// <summary>워크북의 시트 이름을 순서대로 돌려줍니다.</summary>
    /// <exception cref="EXlsxImportError">파일이 없거나 열 수 없을 때.</exception>
    class function SheetNames(const AFileName: string): TArray<string>;
    /// <summary>인덱스로 시트 하나를 읽습니다(0 = 첫 시트).</summary>
    /// <exception cref="EXlsxImportError">파일·시트를 열 수 없거나 시트가 한도를 넘을 때.</exception>
    class function ReadSheet(const AFileName: string; ASheetIndex: Integer = 0): TXlsxSheetData; overload;
    /// <summary>이름으로 시트 하나를 읽습니다.</summary>
    /// <exception cref="EXlsxImportError">파일·시트를 열 수 없거나 시트가 한도를 넘을 때.</exception>
    class function ReadSheet(const AFileName, ASheetName: string): TXlsxSheetData; overload;
  end;

const
  /// <summary>한 번에 읽을 셀 수의 한도 — 넘으면 조용히 메모리를 삼키는 대신 실패한다.</summary>
  SC_XLSX_MAX_CELLS = 4 * 1000 * 1000;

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

    if LRet = SCXLSX_BUFFER_TOO_SMALL then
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

  var LKind := SCXLSX_GetCellType(ASheet, ARow, ACol);
  if LKind = SCXLSX_CELL_EMPTY then
  begin
    Exit;
  end;

  { 주의: 날짜만 값으로 푼다. 직렬 숫자를 그대로 내면 '45678' 이 되어 사람이 읽을 수 없다. }
  if LKind = SCXLSX_CELL_DATE then
  begin
    var LSerial := SCXLSX_GetCellAsDate(ASheet, ARow, ACol);
    if LSerial > 0 then
    begin
      Result := DateTimeToStr(TDateTime(LSerial));
      Exit;
    end;
  end;

  Result := HandleText(
    function(ABuf: PWideChar; ALen: Integer): Integer
    begin
      Result := SCXLSX_GetCellAsString(ASheet, ARow, ACol, ABuf, ALen);
    end);
end;

class function TXlsxImport.OpenBook(const AFileName: string): Pointer;
begin
  if not TFile.Exists(AFileName) then
  begin
    raise EXlsxImportError.CreateFmt(SRes(@SXlsxFileNotFound), [AFileName]);
  end;

  Result := SCXLSX_Open(PWideChar(AFileName));

  if Result = nil then
  begin
    // 엔진이 남긴 사유(손상된 압축·xlsx 가 아닌 파일 등) — 핸들이 없으므로 NULL 로 묻는다.
    var LReason := HandleText(
      function(ABuf: PWideChar; ALen: Integer): Integer
      begin
        Result := SCXLSX_GetLastError(nil, ABuf, ALen);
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
    var LCount := SCXLSX_GetSheetCount(LBook);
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
          Result := SCXLSX_GetSheetName(LBook, I, ABuf, ALen);
        end);
    end;
  finally
    SCXLSX_Close(LBook);
  end;
end;

class function TXlsxImport.ReadSheet(const AFileName: string;
  ASheetIndex: Integer = 0): TXlsxSheetData;
begin
  Result := Default(TXlsxSheetData);

  var LBook := OpenBook(AFileName);
  try
    var LSheet := SCXLSX_OpenSheet(LBook, ASheetIndex);
    if LSheet = nil then
    begin
      raise EXlsxImportError.CreateFmt(SRes(@SXlsxSheetNotFound), [IntToStr(ASheetIndex)]);
    end;

    try
      Result.Name := HandleText(
        function(ABuf: PWideChar; ALen: Integer): Integer
        begin
          Result := SCXLSX_GetSheetName(LBook, ASheetIndex, ABuf, ALen);
        end);

      var LRows := 0;
      var LCols := 0;
      if SCXLSX_GetSheetDimension(LSheet, LRows, LCols) <> SCXLSX_OK then
      begin
        Exit;
      end;

      if (LRows <= 0) or (LCols <= 0) then
      begin
        Exit;
      end;

      if Int64(LRows) * LCols > SC_XLSX_MAX_CELLS then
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

      var LMerges := SCXLSX_GetMergedCellCount(LSheet);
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

          if SCXLSX_GetMergedCell(LSheet, I, LR1, LC1, LR2, LC2) <> SCXLSX_OK then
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
      SCXLSX_CloseSheet(LSheet);
    end;
  finally
    SCXLSX_Close(LBook);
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
  SCRegisterResStrings('Data.Excel.Import.Xlsx', XlsxResStrings);

finalization
  SCUnregisterResStrings(XlsxResStrings);

end.
