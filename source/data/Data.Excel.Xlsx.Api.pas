/// <summary>
///   Handle API for reading and writing xlsx. Implemented in Delphi, with no external DLL.
/// </summary>
/// <remarks>
///   Opaque handles + PWideChar. Cell coordinates start at 1 (Excel convention). The model is
///   <c>Data.Excel.Xlsx.Book</c>. Functions that receive text copy it null-terminated into the buffer, and return
///   <c>XLSX_BUFFER_TOO_SMALL</c> if it is too small (the first character of the buffer is #0).
/// </remarks>
unit Data.Excel.Xlsx.Api;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   Opaque workbook handle (owned)
  /// </summary>
  HXlsxBook = type Pointer;
  /// <summary>
  ///   Opaque sheet handle (subsidiary to the workbook)
  /// </summary>
  HXlsxSheet = type Pointer;

const
  { result codes }
  XLSX_OK               =  0;
  XLSX_ERROR            = -1;
  XLSX_FILE_ERROR       = -2;
  XLSX_PARSE_ERROR      = -3;
  XLSX_INVALID_HANDLE   = -4;
  XLSX_OUT_OF_RANGE     = -5;
  XLSX_BUFFER_TOO_SMALL = -6;
  XLSX_NOT_SUPPORTED    = -7;

  { cell kinds }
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
///   Opens an XLSX file. A handle on success, nil on failure (the reason is <c>XLSX_GetLastError(nil, …)</c>).
/// </summary>
/// <remarks>
///   The archive is read into memory, so the file is not locked. <c>XLSX_Save</c> after editing cells writes to the
///   same file.
/// </remarks>
function XLSX_Open(AFilePath: PWideChar): HXlsxBook;

/// <summary>
///   Closes the workbook + automatically invalidates sheet handles + frees memory.
/// </summary>
procedure XLSX_Close(ABook: HXlsxBook);

/// <summary>
///   Gets the last error message. If ABook is nil, the reason of the last failed open or create on this thread.
/// </summary>
function XLSX_GetLastError(ABook: HXlsxBook; ABuf: PWideChar; ABufLen: Integer): Integer;

/// <summary>
///   Engine version (major*1000000 + minor*1000 + patch).
/// </summary>
function XLSX_Version: Integer;

{ ================================================================
   Workbook
  ================================================================ }

/// <summary>Returns the number of sheets in the workbook (chart sheets included). A negative error code on
/// failure.</summary>
function XLSX_GetSheetCount(ABook: HXlsxBook): Integer;
/// <summary>Looks up the name by 0-based sheet index and copies it into the buffer.</summary>
/// <param name="ABufLen">Buffer capacity including the terminating null (UTF-16 code units).</param>
/// <returns>XLSX_OK on success, XLSX_BUFFER_TOO_SMALL if the buffer is too small.</returns>
function XLSX_GetSheetName(ABook: HXlsxBook; AIndex: Integer; ABuf: PWideChar; ABufLen: Integer): Integer;
/// <summary>Opens a worksheet by 0-based sheet index. A handle on success, nil on failure.</summary>
/// <remarks>Warning: a chart sheet has no cells and cannot be opened (nil, the reason is in GetLastError).</remarks>
function XLSX_OpenSheet(ABook: HXlsxBook; AIndex: Integer): HXlsxSheet;
/// <summary>Opens a worksheet by name — the exact characters first, otherwise ignoring case. A handle on success,
/// nil on failure.</summary>
function XLSX_OpenSheetByName(ABook: HXlsxBook; AName: PWideChar): HXlsxSheet;
/// <summary>Releases a sheet handle. Also released automatically when the workbook is closed.</summary>
procedure XLSX_CloseSheet(ASheet: HXlsxSheet);

{ ================================================================
   Sheet info
  ================================================================ }

/// <summary>Gets the last used row and column numbers of the sheet as 1-based coordinates. An empty sheet is
/// 0, 0.</summary>
/// <remarks>Rows and cells with only formatting and no value are counted too.</remarks>
function XLSX_GetSheetDimension(ASheet: HXlsxSheet; out ARowCount, AColCount: Integer): Integer;
/// <summary>Number of merged ranges. XLSX_INVALID_HANDLE for a wrong handle.</summary>
function XLSX_GetMergedCellCount(ASheet: HXlsxSheet): Integer;
/// <summary>Coordinates of one merged range (1-based). XLSX_OUT_OF_RANGE if out of range.</summary>
function XLSX_GetMergedCell(ASheet: HXlsxSheet; AIndex: Integer; out AStartRow, AStartCol, AEndRow, AEndCol: Integer): Integer;

{ ================================================================
   Cell access — 1-based row/col
  ================================================================ }

/// <summary>Returns the kind of value stored in the cell as an XLSX_CELL_* code. A numeric cell with a date format
/// is XLSX_CELL_DATE; a formula gives the kind of its result.</summary>
/// <remarks>Warning: coordinates out of range return XLSX_CELL_EMPTY, the same as an empty cell. A wrong handle
/// gives XLSX_INVALID_HANDLE.</remarks>
function XLSX_GetCellType(ASheet: HXlsxSheet; ARow, ACol: Integer): Integer;
/// <summary>Converts the cell value to a string and copies it into the buffer. An empty cell is an empty string,
/// an error cell is the error code (#N/A etc.).</summary>
/// <remarks>Numbers are in C's "%.15g" form (15 significant digits), logical values true/false.</remarks>
/// <param name="ABufLen">Buffer capacity including the terminating null (UTF-16 code units).</param>
/// <returns>XLSX_OK on success, XLSX_BUFFER_TOO_SMALL if the buffer is too small.</returns>
function XLSX_GetCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer; ABuf: PWideChar; ABufLen: Integer): Integer;
/// <summary>Returns an integer as is, a real with the fraction dropped. For a string, reads and returns the
/// leading integer.</summary>
/// <remarks>Warning: an empty cell, a logical value, an unconvertible value and a read failure all give the same
/// result as the integer value 0.</remarks>
function XLSX_GetCellAsInt(ASheet: HXlsxSheet; ARow, ACol: Integer): Int64;
/// <summary>Returns integers and reals as Double. For a string, reads and returns the leading real.</summary>
/// <remarks>Warning: an empty cell, a logical value, an unconvertible value and a read failure all give the same
/// result as the real value 0.0.</remarks>
function XLSX_GetCellAsFloat(ASheet: HXlsxSheet; ARow, ACol: Integer): Double;
/// <summary>Returns the cell value as a Delphi TDateTime. Adjusts for the leap year defect of the 1900 system
/// (serial below 60) and for the 1904 system.</summary>
/// <remarks>Warning: the date format is not checked. Returns 0.0 if the value is 0 or cannot be read.</remarks>
function XLSX_GetCellAsDate(ASheet: HXlsxSheet; ARow, ACol: Integer): Double;
/// <summary>Returns a date cell that holds a time and no day as text: hh:nn:ss, to the nearest second. In an elapsed
/// format such as [h]:mm the hours go on past 24 (26:30:00). Returns '' for any other cell.</summary>
/// <remarks>A time of day is a serial below 1, which <c>XLSX_GetCellAsDate</c> gives as a day of 1899 or 1904.</remarks>
function XLSX_GetCellAsTimeText(ASheet: HXlsxSheet; ARow, ACol: Integer): string;
/// <summary>Returns 1 if the cell value is empty, 0 if there is a value.</summary>
/// <remarks>Warning: returns 1 even for a wrong sheet handle or coordinates out of range.</remarks>
function XLSX_IsCellEmpty(ASheet: HXlsxSheet; ARow, ACol: Integer): Integer;

{ ================================================================
   Write API
  ================================================================ }

/// <summary>
///   Creates a new workbook (with an empty Sheet1 automatically). In memory only until Save is called.
/// </summary>
function XLSX_Create(AFilePath: PWideChar): HXlsxBook;
/// <summary>Saves the workbook to a file. XLSX_OK on success.</summary>
/// <remarks>
///   A new workbook is written to the path given at creation, an opened workbook to the file it was opened from.
///   An opened workbook rewrites only the edited rows and leaves the rest as in the original. Warning: in that
///   case the calculation chain (calcChain.xml) is removed — Excel rebuilds it.
/// </remarks>
function XLSX_Save(ABook: HXlsxBook): Integer;
/// <summary>Adds an empty worksheet with the given name to the workbook. XLSX_OK on success.</summary>
/// <remarks>Warning: works only on a newly created workbook. An opened workbook gives XLSX_NOT_SUPPORTED.</remarks>
function XLSX_AddSheet(ABook: HXlsxBook; AName: PWideChar): Integer;
/// <summary>Deletes the sheet with the given name from the workbook. XLSX_OK on success.</summary>
/// <remarks>Warning: works only on a newly created workbook. An opened workbook gives XLSX_NOT_SUPPORTED.</remarks>
function XLSX_DeleteSheet(ABook: HXlsxBook; AName: PWideChar): Integer;
/// <summary>Finds a worksheet by its existing name and renames it. XLSX_OK on success.</summary>
/// <remarks>Warning: works only on a newly created workbook. An opened workbook gives XLSX_NOT_SUPPORTED.</remarks>
function XLSX_RenameSheet(ABook: HXlsxBook; AOldName, ANewName: PWideChar): Integer;
/// <summary>Writes a string into the given cell. nil is written as an empty string.</summary>
function XLSX_SetCellString(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: PWideChar): Integer;
/// <summary>Writes a signed 64-bit integer into the given cell.</summary>
function XLSX_SetCellInt(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Int64): Integer;
/// <summary>Writes a double-precision real into the given cell.</summary>
function XLSX_SetCellFloat(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Double): Integer;
/// <summary>Writes a logical value into the given cell. 0 is False, anything else True.</summary>
function XLSX_SetCellBool(ASheet: HXlsxSheet; ARow, ACol: Integer; AValue: Integer): Integer;
/// <summary>Converts a Delphi TDateTime into an Excel date serial number and writes it (the reverse of
/// GetCellAsDate).</summary>
/// <remarks>
///   In a new workbook a date display format is applied (date and time if there is a time). Warning: in an opened
///   workbook the cell's existing format is kept — if the format is not a date, Excel shows a number.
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

function XLSX_GetCellAsTimeText(ASheet: HXlsxSheet; ARow, ACol: Integer): string;
const
  LAST_SECOND = 86399;
begin
  Result := '';
  var LHandle: TSheetHandle;
  var LCell := CellOf(ASheet, ARow, ACol, LHandle);
  if (LCell = nil) or not (LCell.Kind in [xckInt, xckFloat]) then
  begin
    Exit;
  end;

  var LSerial := XLSX_GetCellAsFloat(ASheet, ARow, ACol);
  var LStyle := LHandle.Book.TimeStyle(LCell.Style);
  if (LStyle = xtsNone) or (LSerial < 0) or (LSerial >= 1) and (LStyle <> xtsElapsed) then
  begin
    Exit;
  end;

  { a format with a day shows one: 0 is no value yet, and in the 1904 system the first day is below 1 }
  if (LStyle = xtsDate) and ((LSerial = 0) or LHandle.Book.Date1904) then
  begin
    Exit;
  end;

  var LSeconds: Int64 := Round(LSerial * 86400);
  if (LStyle <> xtsElapsed) and (LSeconds > LAST_SECOND) then
  begin
    LSeconds := LAST_SECOND;
  end;

  Result := Format('%.2d:%.2d:%.2d', [LSeconds div 3600, LSeconds div 60 mod 60, LSeconds mod 60]);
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
