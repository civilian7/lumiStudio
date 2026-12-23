/// <summary>
///   xlsx 읽기·쓰기 핸들 API. 델파이로 구현했고 외부 DLL 이 없다.
/// </summary>
/// <remarks>
///   불투명 핸들 + PWideChar. 셀 좌표는 1부터(엑셀 관행). 모델은 <c>Data.Excel.Xlsx.Book</c> 이다.
///   글자를 받는 함수는 버퍼에 널 종단으로 복사하고, 모자라면 <c>XLSX_BUFFER_TOO_SMALL</c> 을 돌려준다(버퍼 첫 글자는 #0).
/// </remarks>
unit Data.Excel.Xlsx.Api;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   불투명 워크북 핸들 (소유)
  /// </summary>
  HXlsxBook = type Pointer;
  /// <summary>
  ///   불투명 시트 핸들 (워크북 보조)
  /// </summary>
  HXlsxSheet = type Pointer;

const
  { 결과 코드 }
  XLSX_OK               =  0;
  XLSX_ERROR            = -1;
  XLSX_FILE_ERROR       = -2;
  XLSX_PARSE_ERROR      = -3;
  XLSX_INVALID_HANDLE   = -4;
  XLSX_OUT_OF_RANGE     = -5;
  XLSX_BUFFER_TOO_SMALL = -6;
  XLSX_NOT_SUPPORTED    = -7;

  { 셀 종류 }
  XLSX_CELL_EMPTY    = 0;
  XLSX_CELL_BOOLEAN  = 1;
  XLSX_CELL_INTEGER  = 2;
  XLSX_CELL_FLOAT    = 3;
  XLSX_CELL_STRING   = 4;
  XLSX_CELL_DATE     = 5;
  XLSX_CELL_FORMULA  = 6;
  XLSX_CELL_ERROR    = 7;

{ ================================================================
   Lifecycle
  ================================================================ }

/// <summary>
///   XLSX 파일 열기. 성공 시 핸들, 실패 시 nil(사유는 <c>XLSX_GetLastError(nil, …)</c>).
/// </summary>
/// <remarks>
///   압축을 메모리로 읽어 들이므로 파일을 잠그지 않는다. 셀을 고친 뒤 <c>XLSX_Save</c> 하면 같은 파일에 쓴다.
/// </remarks>
function XLSX_Open(AFilePath: PWideChar): HXlsxBook;

/// <summary>
///   워크북 닫기 + 시트 핸들 자동 무효화 + 메모리 해제.
/// </summary>
procedure XLSX_Close(ABook: HXlsxBook);

/// <summary>
///   마지막 에러 메시지 조회. ABook 이 nil 이면 이 스레드에서 마지막으로 실패한 열기·만들기의 사유.
/// </summary>
function XLSX_GetLastError(ABook: HXlsxBook; ABuf: PWideChar; ABufLen: Integer): Integer;

/// <summary>
///   엔진 버전 (major*1000000 + minor*1000 + patch).
/// </summary>
function XLSX_Version: Integer;

{ ================================================================
   Workbook
  ================================================================ }

/// <summary>워크북에 포함된 시트 수 반환(차트 시트 포함). 실패 시 음수 오류 코드.</summary>
function XLSX_GetSheetCount(ABook: HXlsxBook): Integer;
/// <summary>0부터 시작하는 시트 인덱스로 이름을 조회해 버퍼에 복사.</summary>
/// <param name="ABufLen">종료 널 문자를 포함한 버퍼 용량(UTF-16 코드 단위).</param>
/// <returns>성공 시 XLSX_OK, 버퍼 부족 시 XLSX_BUFFER_TOO_SMALL.</returns>
function XLSX_GetSheetName(ABook: HXlsxBook; AIndex: Integer; ABuf: PWideChar; ABufLen: Integer): Integer;
/// <summary>0부터 시작하는 시트 인덱스로 워크시트 열기. 성공 시 핸들, 실패 시 nil.</summary>
/// <remarks>주의: 차트 시트는 셀이 없어 열 수 없다(nil, 사유는 GetLastError).</remarks>
function XLSX_OpenSheet(ABook: HXlsxBook; AIndex: Integer): HXlsxSheet;
/// <summary>이름으로 워크시트 열기 — 같은 글자를 먼저, 없으면 대소문자를 가리지 않고. 성공 시 핸들, 실패 시 nil.</summary>
function XLSX_OpenSheetByName(ABook: HXlsxBook; AName: PWideChar): HXlsxSheet;
/// <summary>시트 핸들 해제. 워크북을 닫을 때도 자동 해제.</summary>
procedure XLSX_CloseSheet(ASheet: HXlsxSheet);

{ ================================================================
   Sheet info
  ================================================================ }

/// <summary>시트에서 사용된 마지막 행과 열 번호를 1부터 시작하는 좌표로 조회. 빈 시트는 0, 0.</summary>
/// <remarks>값 없이 서식만 있는 행·셀도 센다.</remarks>
function XLSX_GetSheetDimension(ASheet: HXlsxSheet; out ARowCount, AColCount: Integer): Integer;
/// <summary>병합 범위 수. 잘못된 핸들이면 XLSX_INVALID_HANDLE.</summary>
function XLSX_GetMergedCellCount(ASheet: HXlsxSheet): Integer;
/// <summary>병합 범위 하나의 좌표(1부터). 범위 밖이면 XLSX_OUT_OF_RANGE.</summary>
function XLSX_GetMergedCell(ASheet: HXlsxSheet; AIndex: Integer; out AStartRow, AStartCol, AEndRow, AEndCol: Integer): Integer;

{ ================================================================
   Cell access — 1-based row/col
  ================================================================ }

/// <summary>셀에 저장된 값의 종류를 XLSX_CELL_* 코드로 반환. 날짜 서식이 걸린 숫자 셀은 XLSX_CELL_DATE, 수식은 결과값의 종류.</summary>
/// <remarks>주의: 좌표가 범위 밖이면 빈 셀과 같은 XLSX_CELL_EMPTY 반환. 잘못된 핸들은 XLSX_INVALID_HANDLE.</remarks>
function XLSX_GetCellType(ASheet: HXlsxSheet; ARow, ACol: Integer): Integer;
/// <summary>셀 값을 문자열로 변환해 버퍼에 복사. 빈 셀은 빈 문자열, 오류 셀은 오류 코드(#N/A 등).</summary>
/// <remarks>숫자는 C 의 "%.15g" 꼴(유효 숫자 15자리), 논리값은 true·false.</remarks>
/// <param name="ABufLen">종료 널 문자를 포함한 버퍼 용량(UTF-16 코드 단위).</param>
/// <returns>성공 시 XLSX_OK, 버퍼 부족 시 XLSX_BUFFER_TOO_SMALL.</returns>
function XLSX_GetCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer; ABuf: PWideChar; ABufLen: Integer): Integer;
/// <summary>정수는 그대로, 실수는 소수부를 버려 반환. 문자열은 앞부분의 정수를 읽어 반환.</summary>
/// <remarks>주의: 빈 셀, 논리값, 변환 불가, 읽기 실패도 정수 값 0과 같은 결과.</remarks>
function XLSX_GetCellAsInt(ASheet: HXlsxSheet; ARow, ACol: Integer): Int64;
/// <summary>정수와 실수는 Double로 반환. 문자열은 앞부분의 실수를 읽어 반환.</summary>
/// <remarks>주의: 빈 셀, 논리값, 변환 불가, 읽기 실패도 실수 값 0.0과 같은 결과.</remarks>
function XLSX_GetCellAsFloat(ASheet: HXlsxSheet; ARow, ACol: Integer): Double;
/// <summary>셀 값을 델파이 TDateTime 으로 반환. 1900 체계의 윤년 결함(직렬 60 미만)과 1904 체계를 맞춘다.</summary>
/// <remarks>주의: 날짜 서식 검사는 하지 않는다. 값이 0 이거나 읽을 수 없으면 0.0 반환.</remarks>
function XLSX_GetCellAsDate(ASheet: HXlsxSheet; ARow, ACol: Integer): Double;
/// <summary>셀 값이 비어 있으면 1, 값이 있으면 0 반환.</summary>
/// <remarks>주의: 잘못된 시트 핸들이거나 좌표가 범위 밖이어도 1 반환.</remarks>
function XLSX_IsCellEmpty(ASheet: HXlsxSheet; ARow, ACol: Integer): Integer;

{ ================================================================
   Write API
  ================================================================ }

/// <summary>
///   새 워크북 생성 (빈 Sheet1 자동). Save 호출 전에는 메모리만.
/// </summary>
function XLSX_Create(AFilePath: PWideChar): HXlsxBook;
/// <summary>워크북을 파일에 저장. 성공 시 XLSX_OK.</summary>
/// <remarks>
///   새 워크북은 만들 때 준 경로에, 열어 온 워크북은 연 파일에 쓴다. 열어 온 워크북은 고친 행만 다시 쓰고 나머지는 원본
///   그대로 둔다. 주의: 그때 계산 체인(calcChain.xml)을 뺀다 — 엑셀이 다시 만든다.
/// </remarks>
function XLSX_Save(ABook: HXlsxBook): Integer;
/// <summary>지정한 이름의 빈 워크시트를 워크북에 추가. 성공 시 XLSX_OK.</summary>
/// <remarks>주의: 새로 만든 워크북에서만 된다. 열어 온 워크북은 XLSX_NOT_SUPPORTED.</remarks>
function XLSX_AddSheet(ABook: HXlsxBook; AName: PWideChar): Integer;
/// <summary>워크북에서 지정한 이름의 시트 삭제. 성공 시 XLSX_OK.</summary>
/// <remarks>주의: 새로 만든 워크북에서만 된다. 열어 온 워크북은 XLSX_NOT_SUPPORTED.</remarks>
function XLSX_DeleteSheet(ABook: HXlsxBook; AName: PWideChar): Integer;
/// <summary>기존 이름으로 워크시트를 찾아 새 이름으로 변경. 성공 시 XLSX_OK.</summary>
/// <remarks>주의: 새로 만든 워크북에서만 된다. 열어 온 워크북은 XLSX_NOT_SUPPORTED.</remarks>
function XLSX_RenameSheet(ABook: HXlsxBook; AOldName, ANewName: PWideChar): Integer;
/// <summary>지정한 셀에 문자열 기록. nil은 빈 문자열로 기록.</summary>
function XLSX_SetCellString(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: PWideChar): Integer;
/// <summary>지정한 셀에 부호 있는 64비트 정수 기록.</summary>
function XLSX_SetCellInt(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Int64): Integer;
/// <summary>지정한 셀에 배정밀도 실수 기록.</summary>
function XLSX_SetCellFloat(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Double): Integer;
/// <summary>지정한 셀에 논리값 기록. 0은 False, 그 외 값은 True.</summary>
function XLSX_SetCellBool(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Integer): Integer;
/// <summary>델파이 TDateTime 을 엑셀 날짜 직렬 번호로 바꿔 기록(GetCellAsDate 의 거꾸로).</summary>
/// <remarks>
///   새 워크북에서는 날짜 표시 형식을 건다(시각이 있으면 날짜·시각). 주의: 열어 온 워크북에서는 셀의 기존 서식을 그대로
///   둔다 — 서식이 날짜가 아니면 엑셀에 숫자로 보인다.
/// </remarks>
function XLSX_SetCellDate(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Double): Integer;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Math,
  System.SyncObjs,
  System.Generics.Collections,
  Data.Excel.Xlsx.Book;
{$ENDREGION}

const
  ENGINE_VERSION = 2 * 1000000;

type
  TSheetHandle = class
    Book: TXlsxBook;
    Sheet: TXlsxSheet;
  end;

  TBookEntry = class
    Book: TXlsxBook;
    LastError: string;
  end;

var
  GLock: TCriticalSection;
  GBooks: TObjectDictionary<Pointer, TBookEntry>;
  GSheets: TObjectDictionary<Pointer, TSheetHandle>;

threadvar
  TOpenError: string;

function CopyToBuf(const AText: string; ABuf: PWideChar; ABufLen: Integer): Integer;
begin
  if (ABuf = nil) or (ABufLen < Length(AText) + 1) then
  begin
    if (ABuf <> nil) and (ABufLen > 0) then
    begin
      ABuf^ := #0;
    end;

    Exit(XLSX_BUFFER_TOO_SMALL);
  end;

  if AText <> '' then
  begin
    Move(PChar(AText)^, ABuf^, Length(AText) * SizeOf(Char));
  end;

  ABuf[Length(AText)] := #0;
  Result := XLSX_OK;
end;

function GetBook(ABook: HXlsxBook): TBookEntry;
begin
  GLock.Enter;
  try
    if not GBooks.TryGetValue(ABook, Result) then
    begin
      Result := nil;
    end;
  finally
    GLock.Leave;
  end;
end;

function GetSheet(ASheet: HXlsxSheet): TSheetHandle;
begin
  GLock.Enter;
  try
    if not GSheets.TryGetValue(ASheet, Result) then
    begin
      Result := nil;
    end;
  finally
    GLock.Leave;
  end;
end;

procedure SetError(ABook: TXlsxBook; const AMessage: string);
begin
  GLock.Enter;
  try
    for var LEntry in GBooks.Values do
    begin
      if LEntry.Book = ABook then
      begin
        LEntry.LastError := AMessage;
        Break;
      end;
    end;
  finally
    GLock.Leave;
  end;
end;

function RegisterBook(ABook: TXlsxBook): HXlsxBook;
begin
  var LEntry := TBookEntry.Create;
  LEntry.Book := ABook;
  GLock.Enter;
  try
    GBooks.Add(ABook, LEntry);
  finally
    GLock.Leave;
  end;

  Result := ABook;
end;

function CellOf(ASheet: HXlsxSheet; ARow, ACol: Integer; out AHandle: TSheetHandle): PXlsxCell;
begin
  Result := nil;
  AHandle := GetSheet(ASheet);
  if (AHandle = nil) or (ARow < 1) or (ARow > XLSX_MAX_ROW) or (ACol < 1) or (ACol > XLSX_MAX_COL) then
  begin
    Exit;
  end;

  Result := AHandle.Sheet.FindCell(ARow, ACol);
end;

function CellText(ABook: TXlsxBook; const ACell: TXlsxCell): string;
begin
  case ACell.Kind of
    xckBool:
      begin
        if ACell.Int <> 0 then
        begin
          Result := 'true';
        end
        else
        begin
          Result := 'false';
        end;
      end;
    xckInt:
      begin
        Result := IntToStr(ACell.Int);
      end;
    xckFloat:
      begin
        Result := XlsxFormatG15(ACell.Num);
      end;
    xckShared:
      begin
        Result := ABook.SharedString(ACell.Int);
      end;
    xckStr:
      begin
        Result := ACell.Str;
      end;
    xckError:
      begin
        Result := ACell.Str;
        if Result = '' then
        begin
          Result := '#ERROR!';
        end;
      end;
  else
    Result := '';
  end;
end;

function IsCSpace(ACh: Char): Boolean; inline;
begin
  Result := CharInSet(ACh, [' ', #9, #10, #11, #12, #13]);
end;

// C 의 strtoll 처럼 앞 공백·부호·숫자만 읽는다. 숫자가 없거나 넘치면 0.
function LeadingInt(const AText: string): Int64;
begin
  Result := 0;
  var I := 1;
  while (I <= Length(AText)) and IsCSpace(AText[I]) do
  begin
    Inc(I);
  end;

  var LStart := I;
  if (I <= Length(AText)) and CharInSet(AText[I], ['+', '-']) then
  begin
    Inc(I);
  end;

  var LDigits := I;
  while (I <= Length(AText)) and CharInSet(AText[I], ['0'..'9']) do
  begin
    Inc(I);
  end;

  if I = LDigits then
  begin
    Exit;
  end;

  var LText := Copy(AText, LStart, I - LStart);
  if LText[1] = '+' then
  begin
    Delete(LText, 1, 1);
  end;

  if not TryStrToInt64(LText, Result) then
  begin
    Result := 0;
  end;
end;

// C 의 strtod 처럼 앞 공백 뒤의 가장 긴 십진 실수 꼴을 읽는다. 없으면 0.
function LeadingFloat(const AText: string): Double;
begin
  Result := 0;
  var I := 1;
  var LLen := Length(AText);
  while (I <= LLen) and IsCSpace(AText[I]) do
  begin
    Inc(I);
  end;

  var LStart := I;
  if (I <= LLen) and CharInSet(AText[I], ['+', '-']) then
  begin
    Inc(I);
  end;

  var LMant := 0;
  while (I <= LLen) and CharInSet(AText[I], ['0'..'9']) do
  begin
    Inc(I);
    Inc(LMant);
  end;

  if (I <= LLen) and (AText[I] = '.') then
  begin
    Inc(I);
    while (I <= LLen) and CharInSet(AText[I], ['0'..'9']) do
    begin
      Inc(I);
      Inc(LMant);
    end;
  end;

  if LMant = 0 then
  begin
    Exit;
  end;

  var LEnd := I;
  if (I <= LLen) and CharInSet(AText[I], ['e', 'E']) then
  begin
    var J := I + 1;
    if (J <= LLen) and CharInSet(AText[J], ['+', '-']) then
    begin
      Inc(J);
    end;

    var LExpDigits := J;
    while (J <= LLen) and CharInSet(AText[J], ['0'..'9']) do
    begin
      Inc(J);
    end;

    if J > LExpDigits then
    begin
      LEnd := J;
    end;
  end;

  var LText := Copy(AText, LStart, LEnd - LStart);
  if LText[1] = '+' then
  begin
    Delete(LText, 1, 1);
  end;

  if not XlsxParseDouble(LText, Result) or IsInfinite(Result) then
  begin
    Result := 0;
  end;
end;

// 닫지 않은 워크북도 거둔다.
procedure FreeAll;
begin
  for var LEntry in GBooks.Values do
  begin
    LEntry.Book.Free;
  end;

  GSheets.Free;
  GBooks.Free;
  GLock.Free;
end;

{$REGION 'Lifecycle'}
function XLSX_Open(AFilePath: PWideChar): HXlsxBook;
begin
  Result := nil;
  TOpenError := '';
  if AFilePath = nil then
  begin
    Exit;
  end;

  try
    Result := RegisterBook(TXlsxBook.Open(AFilePath));
  except
    on E: Exception do
    begin
      TOpenError := E.Message;
    end;
  end;
end;

procedure XLSX_Close(ABook: HXlsxBook);
begin
  var LEntry: TBookEntry;
  GLock.Enter;
  try
    if not GBooks.TryGetValue(ABook, LEntry) then
    begin
      Exit;
    end;

    var LDead := TList<Pointer>.Create;
    try
      for var LPair in GSheets do
      begin
        if LPair.Value.Book = LEntry.Book then
        begin
          LDead.Add(LPair.Key);
        end;
      end;

      for var LKey in LDead do
      begin
        GSheets.Remove(LKey);
      end;
    finally
      LDead.Free;
    end;

    GBooks.ExtractPair(ABook);
  finally
    GLock.Leave;
  end;

  LEntry.Book.Free;
  LEntry.Free;
end;

function XLSX_GetLastError(ABook: HXlsxBook; ABuf: PWideChar; ABufLen: Integer): Integer;
begin
  if ABook = nil then
  begin
    Exit(CopyToBuf(TOpenError, ABuf, ABufLen));
  end;

  var LEntry := GetBook(ABook);
  if LEntry = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  Result := CopyToBuf(LEntry.LastError, ABuf, ABufLen);
end;

function XLSX_Version: Integer;
begin
  Result := ENGINE_VERSION;
end;
{$ENDREGION}

{$REGION 'Workbook'}
function XLSX_GetSheetCount(ABook: HXlsxBook): Integer;
begin
  var LEntry := GetBook(ABook);
  if LEntry = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  Result := LEntry.Book.SheetCount;
end;

function XLSX_GetSheetName(ABook: HXlsxBook; AIndex: Integer; ABuf: PWideChar; ABufLen: Integer): Integer;
begin
  var LEntry := GetBook(ABook);
  if LEntry = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  if (AIndex < 0) or (AIndex >= LEntry.Book.SheetCount) then
  begin
    Exit(XLSX_OUT_OF_RANGE);
  end;

  Result := CopyToBuf(LEntry.Book.Sheet(AIndex).Name, ABuf, ABufLen);
end;

function OpenSheetAt(AEntry: TBookEntry; AIndex: Integer): HXlsxSheet;
begin
  Result := nil;
  try
    var LSheet := AEntry.Book.Sheet(AIndex);
    LSheet.Load;
    var LHandle := TSheetHandle.Create;
    LHandle.Book := AEntry.Book;
    LHandle.Sheet := LSheet;
    GLock.Enter;
    try
      GSheets.Add(LHandle, LHandle);
    finally
      GLock.Leave;
    end;

    Result := LHandle;
  except
    on E: Exception do
    begin
      AEntry.LastError := E.Message;
    end;
  end;
end;

function XLSX_OpenSheet(ABook: HXlsxBook; AIndex: Integer): HXlsxSheet;
begin
  var LEntry := GetBook(ABook);
  if (LEntry = nil) or (AIndex < 0) or (AIndex >= LEntry.Book.SheetCount) then
  begin
    Exit(nil);
  end;

  Result := OpenSheetAt(LEntry, AIndex);
end;

function XLSX_OpenSheetByName(ABook: HXlsxBook; AName: PWideChar): HXlsxSheet;
begin
  var LEntry := GetBook(ABook);
  if (LEntry = nil) or (AName = nil) then
  begin
    Exit(nil);
  end;

  var LIndex := LEntry.Book.IndexOfSheet(AName);
  if LIndex < 0 then
  begin
    Exit(nil);
  end;

  Result := OpenSheetAt(LEntry, LIndex);
end;

procedure XLSX_CloseSheet(ASheet: HXlsxSheet);
begin
  GLock.Enter;
  try
    GSheets.Remove(ASheet);
  finally
    GLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'Sheet info'}
function XLSX_GetSheetDimension(ASheet: HXlsxSheet; out ARowCount, AColCount: Integer): Integer;
begin
  ARowCount := 0;
  AColCount := 0;
  var LHandle := GetSheet(ASheet);
  if LHandle = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  ARowCount := LHandle.Sheet.MaxRow;
  AColCount := LHandle.Sheet.MaxCol;
  Result := XLSX_OK;
end;

function XLSX_GetMergedCellCount(ASheet: HXlsxSheet): Integer;
begin
  var LHandle := GetSheet(ASheet);
  if LHandle = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  Result := Length(LHandle.Sheet.Merges);
end;

function XLSX_GetMergedCell(ASheet: HXlsxSheet; AIndex: Integer; out AStartRow, AStartCol, AEndRow, AEndCol: Integer): Integer;
begin
  AStartRow := 0;
  AStartCol := 0;
  AEndRow := 0;
  AEndCol := 0;
  var LHandle := GetSheet(ASheet);
  if LHandle = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  var LMerges := LHandle.Sheet.Merges;
  if (AIndex < 0) or (AIndex >= Length(LMerges)) then
  begin
    Exit(XLSX_OUT_OF_RANGE);
  end;

  AStartRow := LMerges[AIndex].R1;
  AStartCol := LMerges[AIndex].C1;
  AEndRow := LMerges[AIndex].R2;
  AEndCol := LMerges[AIndex].C2;
  Result := XLSX_OK;
end;
{$ENDREGION}

{$REGION 'Cell access'}
function XLSX_GetCellType(ASheet: HXlsxSheet; ARow, ACol: Integer): Integer;
begin
  var LHandle: TSheetHandle;
  var LCell := CellOf(ASheet, ARow, ACol, LHandle);
  if LHandle = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  if LCell = nil then
  begin
    Exit(XLSX_CELL_EMPTY);
  end;

  case LCell.Kind of
    xckBool:
      begin
        Result := XLSX_CELL_BOOLEAN;
      end;
    xckInt, xckFloat:
      begin
        if LHandle.Book.IsDateStyle(LCell.Style) then
        begin
          Result := XLSX_CELL_DATE;
        end
        else
        begin
          if LCell.Kind = xckInt then
          begin
            Result := XLSX_CELL_INTEGER;
          end
          else
          begin
            Result := XLSX_CELL_FLOAT;
          end;
        end;
      end;
    xckShared, xckStr:
      begin
        Result := XLSX_CELL_STRING;
      end;
    xckError:
      begin
        Result := XLSX_CELL_ERROR;
      end;
  else
    Result := XLSX_CELL_EMPTY;
  end;
end;

function XLSX_GetCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer; ABuf: PWideChar; ABufLen: Integer): Integer;
begin
  var LHandle: TSheetHandle;
  var LCell := CellOf(ASheet, ARow, ACol, LHandle);
  if LHandle = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  if (ARow < 1) or (ARow > XLSX_MAX_ROW) or (ACol < 1) or (ACol > XLSX_MAX_COL) then
  begin
    Exit(XLSX_ERROR);
  end;

  var LText := '';
  if LCell <> nil then
  begin
    LText := CellText(LHandle.Book, LCell^);
  end;

  Result := CopyToBuf(LText, ABuf, ABufLen);
end;

function XLSX_GetCellAsInt(ASheet: HXlsxSheet; ARow, ACol: Integer): Int64;
begin
  Result := 0;
  var LHandle: TSheetHandle;
  var LCell := CellOf(ASheet, ARow, ACol, LHandle);
  if LCell = nil then
  begin
    Exit;
  end;

  case LCell.Kind of
    xckInt:
      begin
        Result := LCell.Int;
      end;
    xckFloat:
      begin
        if not IsNan(LCell.Num) and (Abs(LCell.Num) < 9.2e18) then
        begin
          Result := Trunc(LCell.Num);
        end;
      end;
    xckShared, xckStr:
      begin
        Result := LeadingInt(CellText(LHandle.Book, LCell^));
      end;
  end;
end;

function XLSX_GetCellAsFloat(ASheet: HXlsxSheet; ARow, ACol: Integer): Double;
begin
  Result := 0;
  var LHandle: TSheetHandle;
  var LCell := CellOf(ASheet, ARow, ACol, LHandle);
  if LCell = nil then
  begin
    Exit;
  end;

  case LCell.Kind of
    xckInt:
      begin
        Result := LCell.Int;
      end;
    xckFloat:
      begin
        Result := LCell.Num;
      end;
    xckShared, xckStr:
      begin
        Result := LeadingFloat(CellText(LHandle.Book, LCell^));
      end;
  end;
end;

function XLSX_GetCellAsDate(ASheet: HXlsxSheet; ARow, ACol: Integer): Double;
begin
  var LHandle := GetSheet(ASheet);
  if LHandle = nil then
  begin
    Exit(0);
  end;

  // 1900 체계: 엑셀은 1900-02-29(직렬 60)가 있다고 센다(로터스 호환 결함) — 60 보다 작은 값은 하루 어긋난다.
  // 1904 체계: 0 = 1904-01-01 이라 1462 를 더한다.
  var LSerial := XLSX_GetCellAsFloat(ASheet, ARow, ACol);
  if LSerial = 0 then
  begin
    Exit(0);
  end;

  if LHandle.Book.Date1904 then
  begin
    Exit(LSerial + 1462);
  end;

  if LSerial < 60 then
  begin
    Exit(LSerial + 1);
  end;

  Result := LSerial;
end;

function XLSX_IsCellEmpty(ASheet: HXlsxSheet; ARow, ACol: Integer): Integer;
begin
  var LHandle: TSheetHandle;
  var LCell := CellOf(ASheet, ARow, ACol, LHandle);
  if (LCell = nil) or (LCell.Kind = xckEmpty) then
  begin
    Exit(1);
  end;

  Result := 0;
end;
{$ENDREGION}

{$REGION 'Write API'}
function XLSX_Create(AFilePath: PWideChar): HXlsxBook;
begin
  Result := nil;
  TOpenError := '';
  if AFilePath = nil then
  begin
    Exit;
  end;

  try
    Result := RegisterBook(TXlsxBook.CreateNew(AFilePath));
  except
    on E: Exception do
    begin
      TOpenError := E.Message;
    end;
  end;
end;

// 워크북 단위 작업을 감싼다 — 예외는 사유를 남기고 코드로 바꾼다.
function BookCall(ABook: HXlsxBook; const AProc: TProc<TXlsxBook>): Integer;
begin
  var LEntry := GetBook(ABook);
  if LEntry = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  try
    AProc(LEntry.Book);
    Result := XLSX_OK;
  except
    on E: Exception do
    begin
      LEntry.LastError := E.Message;
      if (E is EXlsxError) and not LEntry.Book.IsNew then
      begin
        Result := XLSX_NOT_SUPPORTED;
      end
      else
      begin
        Result := XLSX_ERROR;
      end;
    end;
  end;
end;

function XLSX_Save(ABook: HXlsxBook): Integer;
begin
  var LEntry := GetBook(ABook);
  if LEntry = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  try
    LEntry.Book.Save;
    Result := XLSX_OK;
  except
    on E: Exception do
    begin
      LEntry.LastError := E.Message;
      Result := XLSX_ERROR;
    end;
  end;
end;

function XLSX_AddSheet(ABook: HXlsxBook; AName: PWideChar): Integer;
begin
  if AName = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  var LName: string := AName;
  Result := BookCall(ABook,
    procedure(ABookObj: TXlsxBook)
    begin
      ABookObj.AddSheet(LName);
    end);
end;

function XLSX_DeleteSheet(ABook: HXlsxBook; AName: PWideChar): Integer;
begin
  if AName = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  var LName: string := AName;
  Result := BookCall(ABook,
    procedure(ABookObj: TXlsxBook)
    begin
      // 지운 시트의 핸들은 죽인다.
      var LIndex := ABookObj.IndexOfSheet(LName);
      if LIndex >= 0 then
      begin
        var LSheet := ABookObj.Sheet(LIndex);
        ABookObj.DeleteSheet(LName);
        GLock.Enter;
        try
          var LDead := TList<Pointer>.Create;
          try
            for var LPair in GSheets do
            begin
              if LPair.Value.Sheet = LSheet then
              begin
                LDead.Add(LPair.Key);
              end;
            end;

            for var LKey in LDead do
            begin
              GSheets.Remove(LKey);
            end;
          finally
            LDead.Free;
          end;
        finally
          GLock.Leave;
        end;
      end
      else
      begin
        ABookObj.DeleteSheet(LName);
      end;
    end);
end;

function XLSX_RenameSheet(ABook: HXlsxBook; AOldName, ANewName: PWideChar): Integer;
begin
  if (AOldName = nil) or (ANewName = nil) then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  var LOld: string := AOldName;
  var LNew: string := ANewName;
  Result := BookCall(ABook,
    procedure(ABookObj: TXlsxBook)
    begin
      ABookObj.RenameSheet(LOld, LNew);
    end);
end;

// 쓸 셀을 얻어 AProc 로 채운다. 좌표가 범위 밖이면 XLSX_ERROR.
function WriteCell(ASheet: HXlsxSheet; ARow, ACol: Integer; const AProc: TProc<PXlsxCell, Boolean>): Integer;
begin
  var LHandle := GetSheet(ASheet);
  if LHandle = nil then
  begin
    Exit(XLSX_INVALID_HANDLE);
  end;

  try
    var LCell := LHandle.Sheet.CellForWrite(ARow, ACol);
    AProc(LCell, LHandle.Book.IsNew);
    Result := XLSX_OK;
  except
    on E: Exception do
    begin
      SetError(LHandle.Book, E.Message);
      Result := XLSX_ERROR;
    end;
  end;
end;

function XLSX_SetCellString(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: PWideChar): Integer;
begin
  var LText: string := '';
  if AValue <> nil then
  begin
    LText := AValue;
  end;

  Result := WriteCell(ASheet, ARow, ACol,
    procedure(ACell: PXlsxCell; AIsNew: Boolean)
    begin
      ACell.Kind := xckStr;
      ACell.Str := LText;
    end);
end;

function XLSX_SetCellInt(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Int64): Integer;
begin
  Result := WriteCell(ASheet, ARow, ACol,
    procedure(ACell: PXlsxCell; AIsNew: Boolean)
    begin
      ACell.Kind := xckInt;
      ACell.Int := AValue;
    end);
end;

function XLSX_SetCellFloat(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Double): Integer;
begin
  Result := WriteCell(ASheet, ARow, ACol,
    procedure(ACell: PXlsxCell; AIsNew: Boolean)
    begin
      ACell.Kind := xckFloat;
      ACell.Num := AValue;
    end);
end;

function XLSX_SetCellBool(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Integer): Integer;
begin
  Result := WriteCell(ASheet, ARow, ACol,
    procedure(ACell: PXlsxCell; AIsNew: Boolean)
    begin
      ACell.Kind := xckBool;
      ACell.Int := Ord(AValue <> 0);
    end);
end;

function XLSX_SetCellDate(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Double): Integer;
begin
  // GetCellAsDate 의 거꾸로 — 1900-03-01(TDateTime 61) 앞의 날짜는 엑셀 직렬이 하루 작다.
  var LSerial := AValue;
  if (LSerial >= 1) and (LSerial < 61) then
  begin
    LSerial := LSerial - 1;
  end;

  Result := WriteCell(ASheet, ARow, ACol,
    procedure(ACell: PXlsxCell; AIsNew: Boolean)
    begin
      ACell.Kind := xckFloat;
      ACell.Num := LSerial;
      if AIsNew then
      begin
        if Frac(AValue) = 0 then
        begin
          ACell.Style := XLSX_XF_DATE;
        end
        else
        begin
          ACell.Style := XLSX_XF_DATETIME;
        end;
      end;
    end);
end;
{$ENDREGION}

initialization
  GLock := TCriticalSection.Create;
  GBooks := TObjectDictionary<Pointer, TBookEntry>.Create([doOwnsValues]);
  GSheets := TObjectDictionary<Pointer, TSheetHandle>.Create([doOwnsValues]);

finalization
  FreeAll;

end.
