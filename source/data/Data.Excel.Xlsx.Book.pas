/// <summary>
///   xlsx workbook model — reading, cell writing, saving. The handle functions of <c>Data.Excel.Xlsx.Api</c>
///   wrap it.
/// </summary>
/// <remarks>
///   The archive is read with the RTL's <c>System.Zip</c>, the XML with the sequential reader of
///   <c>Data.Excel.Xlsx.Xml</c>. No external DLL.
///   When saving an opened and edited file, only the edited rows of edited sheets are written anew, and the
///   other parts, rows and cells are carried over with their original bytes (so that formats, formulas,
///   conditional formatting and charts are not lost).
/// </remarks>
unit Data.Excel.Xlsx.Book;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Zip;
{$ENDREGION}

resourcestring
  SXlsxPartMissing = '부품이 없습니다: %s';
  SXlsxNotWorksheet = '워크시트가 아닙니다: %s';
  SXlsxSheetNameInvalid = '시트 이름이 엑셀 규칙에 맞지 않습니다: "%s"';
  SXlsxSheetNameTaken = '같은 이름의 시트가 있습니다: "%s"';
  SXlsxSheetMissing = '시트가 없습니다: "%s"';
  SXlsxLastSheet = '마지막 남은 시트는 지울 수 없습니다';
  SXlsxStructureReadOnly = '열어 온 워크북의 시트 구성은 바꿀 수 없습니다';
  SXlsxBadCellRef = '셀 좌표가 범위 밖입니다: 행 %d, 열 %d';

type
  /// <summary>When reading or writing a workbook fails.</summary>
  EXlsxError = class(Exception);

  TXlsxCellKind = (xckEmpty, xckBool, xckInt, xckFloat, xckShared, xckStr, xckError);

  /// <summary>One cell. The value and its place in the original file.</summary>
  TXlsxCell = record
    Col: Integer;
    Kind: TXlsxCellKind;
    /// <summary>Cell format number (cellXfs index, the s attribute). 0 if none.</summary>
    Style: Integer;
    /// <summary>The xckInt value, 0/1 of xckBool, or the shared string number of xckShared.</summary>
    Int: Int64;
    Num: Double;
    /// <summary>The xckStr text, or the error code of xckError (#N/A etc.).</summary>
    Str: string;
    /// <summary>Byte range of the original &lt;c&gt; element. -1 for a newly made or edited cell.</summary>
    RawStart: Integer;
    RawEnd: Integer;
    /// <summary>Whether the original &lt;c&gt; had an r attribute.</summary>
    HasRef: Boolean;
  end;

  PXlsxCell = ^TXlsxCell;

  TXlsxMerge = record
    R1, C1, R2, C2: Integer;
  end;

  /// <summary>What a number format shows of a serial number: no date or time, a day (with or without a time), a time of
  /// day alone, or hours, minutes or seconds that count on past the day, as [h]:mm.</summary>
  TXlsxTimeStyle = (xtsNone, xtsDate, xtsClock, xtsElapsed);

  TXlsxBook = class;

  /// <summary>One row — cells laid out in column order.</summary>
  TXlsxRow = class
  public
    Row: Integer;
    Cells: TArray<TXlsxCell>;
    Count: Integer;
    /// <summary>Byte range of the whole original &lt;row&gt; element. -1 for a new row.</summary>
    RawStart: Integer;
    RawEnd: Integer;
    /// <summary>Raw attribute text of the original &lt;row&gt; (still escaped).</summary>
    AttrSource: string;
    HasRef: Boolean;
    /// <summary>A cell was edited or added — this row is rewritten on save.</summary>
    Dirty: Boolean;
    /// <summary>Position of the column. If absent, -(insert position)-1.</summary>
    function Find(ACol: Integer): Integer;
    function Insert(AIndex, ACol: Integer): PXlsxCell;
  end;

  /// <summary>One worksheet.</summary>
  TXlsxSheet = class
  strict private
    FBook: TXlsxBook;
    FName: string;
    FPart: string;
    FIsWorksheet: Boolean;
    FLoaded: Boolean;
    FRaw: TBytes;
    FPrefix: string;
    FDataStart: Integer;
    FDataEnd: Integer;
    FDimStart: Integer;
    FDimEnd: Integer;
    FRows: TArray<TXlsxRow>;
    FRowCount: Integer;
    FLastRow: Integer;
    FMaxRow: Integer;
    FMaxCol: Integer;
    FMerges: TArray<TXlsxMerge>;
    FModified: Boolean;
    function FindRow(ARow: Integer): Integer;
    function InsertRow(AIndex, ARow: Integer): TXlsxRow;
    procedure AppendParsedRow(ARow: TXlsxRow);
    procedure ParseCell(AReader: TObject; ARow: TXlsxRow; var ANextCol: Integer);
    procedure WriteCellXml(AOut: TStream; ARowNo: Integer; const ACell: TXlsxCell; AShared: TDictionary<string, Integer>;
      ASharedList: TList<string>);
  public
    constructor Create(ABook: TXlsxBook; const AName, APart: string; AIsWorksheet: Boolean);
    destructor Destroy; override;
    /// <summary>Reads the original part and fills the cells. Does nothing from the second time on.</summary>
    procedure Load;
    /// <summary>The cell. nil if absent.</summary>
    function FindCell(ARow, ACol: Integer): PXlsxCell;
    /// <summary>The cell to write to. Created if absent. Marks the row as edited.</summary>
    function CellForWrite(ARow, ACol: Integer): PXlsxCell;
    /// <summary>Bytes of the original part with the edited sheetData inserted.</summary>
    function BuildEdited: TBytes;
    /// <summary>Bytes of a sheet part of a new workbook (shared strings are collected in AShared).</summary>
    function BuildNew(AShared: TDictionary<string, Integer>; ASharedList: TList<string>): TBytes;

    property Name: string read FName write FName;
    property Part: string read FPart write FPart;
    property IsWorksheet: Boolean read FIsWorksheet;
    /// <summary>Last row number (formatted rows without values are counted too).</summary>
    property MaxRow: Integer read FMaxRow;
    /// <summary>Last column number.</summary>
    property MaxCol: Integer read FMaxCol;
    property Merges: TArray<TXlsxMerge> read FMerges;
    property Modified: Boolean read FModified;
  end;

  /// <summary>A workbook.</summary>
  TXlsxBook = class
  strict private
    FFileName: string;
    FIsNew: Boolean;
    FZip: TZipFile;
    FZipStream: TBytesStream;
    FEntries: TDictionary<string, Integer>;
    FSheets: TObjectList<TXlsxSheet>;
    FShared: TArray<string>;
    FXfNumFmt: TArray<Integer>;
    FNumFmts: TDictionary<Integer, string>;
    FDateXf: TDictionary<Integer, Boolean>;
    FDate1904: Boolean;
    FWorkbookPart: string;
    FCalcChainPart: string;
    procedure LoadPackage;
    procedure LoadSharedStrings(const APart: string);
    procedure LoadStyles(const APart: string);
    procedure SaveNew;
    procedure SaveEdited;
    procedure WriteZip(const AParts: TList<TPair<string, TBytes>>);
    procedure CheckNewSheetName(const AName: string; AExcept: TXlsxSheet);
    procedure NeedNew;
    procedure OpenFile;
  public
    /// <summary>If ANew, a new workbook with an empty Sheet1; otherwise opens AFileName.</summary>
    constructor Create(const AFileName: string; ANew: Boolean);
    destructor Destroy; override;
    /// <summary>A new workbook (empty Sheet1). Only in memory until saved.</summary>
    class function CreateNew(const AFileName: string): TXlsxBook;
    /// <summary>Opens a file. The archive is read into memory, so the file is not locked.</summary>
    /// <exception cref="EXlsxError">When the archive or XML is broken. EFOpenError if the file cannot be
    /// opened.</exception>
    class function Open(const AFileName: string): TXlsxBook;

    /// <summary>Bytes of a part inside the archive (case and a leading '/' ignored). False if absent.</summary>
    function TryReadPart(const APart: string; out AData: TBytes): Boolean;
    /// <summary>Names of the parts inside the archive (in archive order, original spelling). An empty array for a new
/// workbook.</summary>
    function PartNames: TArray<string>;
    /// <summary>Relationships of a part: Id -> (target part, relationship type). External targets are excluded. An
/// empty dictionary if there is no relationship part.</summary>
    /// <remarks>The caller frees the returned dictionary.</remarks>
    function ReadRels(const APart: string): TDictionary<string, TPair<string, string>>;
    function SheetCount: Integer;
    function Sheet(AIndex: Integer): TXlsxSheet;
    /// <summary>Finds by name — the exact characters first, otherwise ignoring case. -1 if absent.</summary>
    function IndexOfSheet(const AName: string): Integer;
    /// <summary>The shared string. An empty string if the number is out of range.</summary>
    function SharedString(AIndex: Int64): string;
    /// <summary>Whether this cell format is a date/time display format.</summary>
    function IsDateStyle(AStyle: Integer): Boolean;
    /// <summary>What a cell format shows of a serial number: see <see cref="TXlsxTimeStyle"/>.</summary>
    function TimeStyle(AStyle: Integer): TXlsxTimeStyle;

    /// <exception cref="EXlsxError">When it is an opened workbook or the name violates Excel's rules.</exception>
    procedure AddSheet(const AName: string);
    /// <exception cref="EXlsxError">For an opened workbook, a nonexistent name, or the last sheet.</exception>
    procedure DeleteSheet(const AName: string);
    /// <exception cref="EXlsxError">For an opened workbook, a nonexistent name, or a new name that violates the
/// rules.</exception>
    procedure RenameSheet(const AOldName, ANewName: string);
    /// <summary>Writes to the path of the created file (new workbook) or to the opened file. Writes nothing if an
/// opened workbook was not edited.</summary>
    /// <remarks>
    ///   Warning: everything is written to a temporary file and then swapped in — even if writing fails, the
    ///   original does not remain half written.
    ///   Warning: saving an opened workbook removes the calculation chain (calcChain.xml). If a formula cell
    ///   overwritten with a value remains in the chain, Excel regards the file as corrupt, and Excel rebuilds the
    ///   chain.
    /// </remarks>
    procedure Save;

    property FileName: string read FFileName;
    property IsNew: Boolean read FIsNew;
    property Date1904: Boolean read FDate1904;
    /// <summary>Path of the workbook part (usually xl/workbook.xml).</summary>
    property WorkbookPart: string read FWorkbookPart;
  end;

const
  /// <summary>Date format of a new workbook (cellXfs 1, built-in 14) — <c>SetCellDate</c> applies it to values
/// without a time.</summary>
  XLSX_XF_DATE = 1;
  /// <summary>Date/time format of a new workbook (cellXfs 2, built-in 22).</summary>
  XLSX_XF_DATETIME = 2;
  XLSX_MAX_ROW = 1048576;
  XLSX_MAX_COL = 16384;

/// <summary>Splits "B12" into column and row (1-based). False if the form is wrong.</summary>
function XlsxParseRef(const ARef: string; out ARow, ACol: Integer): Boolean;
/// <summary>Column and row to "B12".</summary>
function XlsxMakeRef(ARow, ACol: Integer): string;
/// <summary>The same text as C's printf("%.15g") — for reading a numeric cell as text.</summary>
function XlsxFormatG15(AValue: Double): string;
/// <summary>The shortest text that reads back as the same value (15 to 17 digits) — for writing a numeric
/// cell.</summary>
function XlsxFormatRoundTrip(AValue: Double): string;
/// <summary>Whether a user display format is a date/time.</summary>
function XlsxIsDateFormatCode(const ACode: string): Boolean;
/// <summary>Tells of a user display format which date letters (d m y h s, in lower case) its first section has, and
/// whether one of them counts on past the day: [h]:mm shows 26:30.</summary>
/// <returns>False if it is no date/time format.</returns>
function XlsxReadDateFormat(const ACode: string; out ALetters: string; out AIsElapsed: Boolean): Boolean;
/// <summary>Whether a built-in format number is a date/time.</summary>
function XlsxIsBuiltinDateFormat(AId: Integer): Boolean;
/// <summary>Reads decimal real text (xsd:double — sign, decimal point, exponent) with correct rounding. False if
/// the form is wrong or out of range.</summary>
/// <remarks>The value read is the same as TryStrToFloat. What differs is the accepted text — Inf, Nan, "." and
/// "1E+" are not the number of a cell.</remarks>
function XlsxParseDouble(const AText: string; out AValue: Double): Boolean;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Math,
  System.AtomicFile,
  System.Internal.FloatText,
  Data.Excel.Xlsx.Xml,
  System.Lang;
{$ENDREGION}

const
  NS_MAIN = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  NS_REL = 'http://schemas.openxmlformats.org/package/2006/relationships';
  NS_DOCREL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  XML_HEAD = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'#13#10;
  CT_SHEET = 'application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml';

{$REGION 'helpers'}
function NormPart(const APart: string): string;
begin
  Result := StringReplace(APart, '\', '/', [rfReplaceAll]);
  while (Result <> '') and (Result[1] = '/') do
  begin
    Delete(Result, 1, 1);
  end;

  Result := LowerCase(Result);
end;

// 관계 대상(상대·절대)을 부품 경로로. ABasePart 는 관계를 가진 부품(xl/workbook.xml).
function ResolveTarget(const ABasePart, ATarget: string): string;
begin
  var LTarget := StringReplace(ATarget, '\', '/', [rfReplaceAll]);
  if (LTarget <> '') and (LTarget[1] = '/') then
  begin
    Exit(Copy(LTarget, 2, MaxInt));
  end;

  var LDir := '';
  var LSlash := LastDelimiter('/', ABasePart);
  if LSlash > 0 then
  begin
    LDir := Copy(ABasePart, 1, LSlash);
  end;

  var LParts := TList<string>.Create;
  try
    for var LSeg in (LDir + LTarget).Split(['/']) do
    begin
      if (LSeg = '') or (LSeg = '.') then
      begin
        Continue;
      end;

      if LSeg = '..' then
      begin
        if LParts.Count > 0 then
        begin
          LParts.Delete(LParts.Count - 1);
        end;

        Continue;
      end;

      LParts.Add(LSeg);
    end;

    Result := string.Join('/', LParts.ToArray);
  finally
    LParts.Free;
  end;
end;

function RelsPartOf(const APart: string): string;
begin
  var LSlash := LastDelimiter('/', APart);
  Result := Copy(APart, 1, LSlash) + '_rels/' + Copy(APart, LSlash + 1, MaxInt) + '.rels';
end;

function XlsxParseRef(const ARef: string; out ARow, ACol: Integer): Boolean;
begin
  ARow := 0;
  ACol := 0;
  var I := 1;
  var LLen := Length(ARef);
  while (I <= LLen) and (ARef[I] = '$') do
  begin
    Inc(I);
  end;

  while (I <= LLen) and CharInSet(ARef[I], ['A'..'Z', 'a'..'z']) do
  begin
    ACol := ACol * 26 + (Ord(UpCase(ARef[I])) - Ord('A') + 1);
    if ACol > XLSX_MAX_COL then
    begin
      Exit(False);
    end;

    Inc(I);
  end;

  if (I <= LLen) and (ARef[I] = '$') then
  begin
    Inc(I);
  end;

  var LDigitsFrom := I;
  while (I <= LLen) and CharInSet(ARef[I], ['0'..'9']) do
  begin
    ARow := ARow * 10 + (Ord(ARef[I]) - Ord('0'));
    if ARow > XLSX_MAX_ROW then
    begin
      Exit(False);
    end;

    Inc(I);
  end;

  Result := (I > LLen) and (I > LDigitsFrom) and (ACol > 0) and (ARow > 0);
end;

function XlsxMakeRef(ARow, ACol: Integer): string;
begin
  Result := '';
  var C := ACol;
  while C > 0 do
  begin
    var LRem := (C - 1) mod 26;
    Result := Char(Ord('A') + LRem) + Result;
    C := (C - 1) div 26;
  end;

  Result := Result + IntToStr(ARow);
end;

type
  // 정확한 십진 전개 — 가장 긴 것(가장 작은 비정규수)이 767자리다.
  TDigitBuf = record
    D: array[0..799] of Char;
    Len: Integer;
    // 값 = D[0..Len-1] × 10^Exp10
    Exp10: Integer;
  end;

// |AValue| 의 가수(정수)와 2 의 지수 — |AValue| = AMant × 2^AExp2.
procedure SplitDouble(AValue: Double; out AMant: UInt64; out AExp2: Integer);
begin
  var LBits := PUInt64(@AValue)^;
  var LExp := Integer((LBits shr 52) and $7FF);
  AMant := LBits and ((UInt64(1) shl 52) - 1);
  if LExp = 0 then
  begin
    AExp2 := -1074;
  end
  else
  begin
    AMant := AMant or (UInt64(1) shl 52);
    AExp2 := LExp - 1075;
  end;
end;

// AMant × 2^AExp2 를 반올림 없이 십진으로 편다(앞 0 없음).
// 주의: RTL 의 FloatToStrF 는 17자리부터 이미 몇 단위 틀려, 15자리 반올림 경계에 걸린 값을 틀리게 낸다.
procedure ExactDecimal(AMant: UInt64; AExp2: Integer; out ABuf: TDigitBuf);
const
  BASE = 1000000000;
var
  LLimbs: array[0..99] of Cardinal;
begin
  var LMant := AMant;
  var E := AExp2;
  while (LMant <> 0) and (LMant and 1 = 0) and (E < 0) do
  begin
    LMant := LMant shr 1;
    Inc(E);
  end;

  var LCount := 0;
  repeat
    LLimbs[LCount] := LMant mod BASE;
    LMant := LMant div BASE;
    Inc(LCount);
  until LMant = 0;

  ABuf.Exp10 := 0;
  var LMul: Cardinal := 0;
  var LLeft := 0;
  if E >= 0 then
  begin
    LLeft := E;
  end
  else
  begin
    // m / 2^k = m × 5^k / 10^k
    ABuf.Exp10 := E;
    LLeft := -E;
  end;

  while LLeft > 0 do
  begin
    var LStep: Integer;
    if E >= 0 then
    begin
      LStep := Min(LLeft, 29);
      LMul := Cardinal(1) shl LStep;
    end
    else
    begin
      LStep := Min(LLeft, 13);
      LMul := 1;
      for var I := 1 to LStep do
      begin
        LMul := LMul * 5;
      end;
    end;

    Dec(LLeft, LStep);
    var LCarry: UInt64 := 0;
    for var I := 0 to LCount - 1 do
    begin
      var T := UInt64(LLimbs[I]) * LMul + LCarry;
      LLimbs[I] := T mod BASE;
      LCarry := T div BASE;
    end;

    while LCarry > 0 do
    begin
      LLimbs[LCount] := LCarry mod BASE;
      LCarry := LCarry div BASE;
      Inc(LCount);
    end;
  end;

  // 가장 높은 자리는 앞 0 없이, 나머지는 9자리씩.
  var LTmp: array[0..9] of Char;
  var LTop := LLimbs[LCount - 1];
  var N := 0;
  repeat
    LTmp[N] := Char(Ord('0') + LTop mod 10);
    LTop := LTop div 10;
    Inc(N);
  until LTop = 0;

  ABuf.Len := 0;
  for var I := N - 1 downto 0 do
  begin
    ABuf.D[ABuf.Len] := LTmp[I];
    Inc(ABuf.Len);
  end;

  for var L := LCount - 2 downto 0 do
  begin
    var V := LLimbs[L];
    for var I := 8 downto 0 do
    begin
      ABuf.D[ABuf.Len + I] := Char(Ord('0') + V mod 10);
      V := V div 10;
    end;

    Inc(ABuf.Len, 9);
  end;
end;

// 유효 숫자 APrec 개로 반올림한다(꼬리가 딱 절반이면 올린다 — C 런타임 printf 와 같게).
// ADigits 는 길이 APrec, APow 는 첫 자리의 10 지수.
procedure RoundDigits(AValue: Double; APrec: Integer; out ADigits: string; out APow: Integer);
begin
  var LMant: UInt64;
  var LExp2: Integer;
  SplitDouble(AValue, LMant, LExp2);
  var LBuf: TDigitBuf;
  ExactDecimal(LMant, LExp2, LBuf);
  APow := LBuf.Len - 1 + LBuf.Exp10;
  SetLength(ADigits, APrec);
  for var I := 0 to APrec - 1 do
  begin
    if I < LBuf.Len then
    begin
      ADigits[I + 1] := LBuf.D[I];
    end
    else
    begin
      ADigits[I + 1] := '0';
    end;
  end;

  if (LBuf.Len <= APrec) or (LBuf.D[APrec] < '5') then
  begin
    Exit;
  end;

  var I := APrec;
  while (I >= 1) and (ADigits[I] = '9') do
  begin
    ADigits[I] := '0';
    Dec(I);
  end;

  if I >= 1 then
  begin
    ADigits[I] := Char(Ord(ADigits[I]) + 1);
  end
  else
  begin
    ADigits := '1' + Copy(ADigits, 1, APrec - 1);
    Inc(APow);
  end;
end;

// 가수 자리(앞 0 없음)와 지수를 고정소수 또는 지수 꼴로. AExpChar 가 지수 글자, AMinExpDigits 가 지수 최소 자릿수.
function LayoutDigits(const ADigits: string; APow: Integer; ASci: Boolean; const AExpChar: string;
  AMinExpDigits: Integer): string;
begin
  var LDigits := ADigits.TrimRight(['0']);
  if LDigits = '' then
  begin
    LDigits := '0';
  end;

  if ASci then
  begin
    Result := LDigits[1];
    if Length(LDigits) > 1 then
    begin
      Result := Result + '.' + Copy(LDigits, 2, MaxInt);
    end;

    var LExpText := IntToStr(Abs(APow));
    while Length(LExpText) < AMinExpDigits do
    begin
      LExpText := '0' + LExpText;
    end;

    if APow < 0 then
    begin
      Exit(Result + AExpChar + '-' + LExpText);
    end;

    if AMinExpDigits > 0 then
    begin
      Exit(Result + AExpChar + '+' + LExpText);
    end;

    Exit(Result + AExpChar + LExpText);
  end;

  if APow < 0 then
  begin
    Exit('0.' + StringOfChar('0', -APow - 1) + LDigits);
  end;

  if Length(LDigits) <= APow + 1 then
  begin
    Exit(LDigits + StringOfChar('0', APow + 1 - Length(LDigits)));
  end;

  Result := Copy(LDigits, 1, APow + 1) + '.' + Copy(LDigits, APow + 2, MaxInt);
end;

function XlsxFormatG15(AValue: Double): string;
begin
  if IsNan(AValue) then
  begin
    Exit('nan');
  end;

  if IsInfinite(AValue) then
  begin
    if AValue < 0 then
    begin
      Exit('-inf');
    end;

    Exit('inf');
  end;

  if AValue = 0 then
  begin
    Exit('0');
  end;

  var LDigits: string;
  var LPow: Integer;
  RoundDigits(Abs(AValue), 15, LDigits, LPow);
  Result := LayoutDigits(LDigits, LPow, (LPow < -4) or (LPow >= 15), 'e', 2);
  if AValue < 0 then
  begin
    Result := '-' + Result;
  end;
end;

// 숫자 글자(18자리 이하)를 정수로.
function DigitsWhole(const ADigits: string): UInt64;
begin
  Result := 0;
  for var I := 1 to Length(ADigits) do
  begin
    Result := Result * 10 + UInt64(Ord(ADigits[I]) - Ord('0'));
  end;
end;

function XlsxParseDouble(const AText: string; out AValue: Double): Boolean;
begin
  AValue := 0;
  // 셀의 수로 쓸 수 있는 글만 — 숫자가 하나는 있고, 지수를 적었으면 지수에도 있다
  var LText := Trim(AText);
  var I := 1;
  var LLen := Length(LText);
  if (I <= LLen) and CharInSet(LText[I], ['+', '-']) then
  begin
    Inc(I);
  end;

  var LAny := False;
  while (I <= LLen) and CharInSet(LText[I], ['0'..'9']) do
  begin
    LAny := True;
    Inc(I);
  end;

  if (I <= LLen) and (LText[I] = '.') then
  begin
    Inc(I);
    while (I <= LLen) and CharInSet(LText[I], ['0'..'9']) do
    begin
      LAny := True;
      Inc(I);
    end;
  end;

  if not LAny then
  begin
    Exit(False);
  end;

  if (I <= LLen) and CharInSet(LText[I], ['e', 'E']) then
  begin
    Inc(I);
    if (I <= LLen) and CharInSet(LText[I], ['+', '-']) then
    begin
      Inc(I);
    end;

    if (I > LLen) or not CharInSet(LText[LLen], ['0'..'9']) then
    begin
      Exit(False);
    end;
  end
  else
  if I <= LLen then
  begin
    Exit(False);
  end;

  Result := TextToDouble(PChar(LText), LLen, '.', 0, AValue) and not IsInfinite(AValue);
  if not Result then
  begin
    AValue := 0;
  end;
end;

function XlsxFormatRoundTrip(AValue: Double): string;
begin
  if AValue = 0 then
  begin
    Exit('0');
  end;

  // 17자리면 어떤 double 도 되돌아온다. 그보다 짧게 되면 짧은 쪽을 쓴다.
  var LAbs := Abs(AValue);
  for var LPrec := 15 to 17 do
  begin
    var LDigits: string;
    var LPow: Integer;
    RoundDigits(LAbs, LPrec, LDigits, LPow);
    if (LPrec = 17) or (ScaledToDouble(DigitsWhole(LDigits), LPow - (LPrec - 1)) = LAbs) then
    begin
      Result := LayoutDigits(LDigits, LPow, (LPow < -7) or (LPow >= 21), 'E', 0);
      if AValue < 0 then
      begin
        Result := '-' + Result;
      end;

      Exit;
    end;
  end;
end;

function XlsxIsBuiltinDateFormat(AId: Integer): Boolean;
begin
  // ECMA-376 18.8.30 — 27~36·50~58 은 동아시아 로캘의 날짜 서식이다.
  Result := ((AId >= 14) and (AId <= 22)) or ((AId >= 27) and (AId <= 36)) or ((AId >= 45) and (AId <= 47)) or
    ((AId >= 50) and (AId <= 58));
end;

function XlsxIsDateFormatCode(const ACode: string): Boolean;
begin
  var LLetters: string;
  var LIsElapsed: Boolean;
  Result := XlsxReadDateFormat(ACode, LLetters, LIsElapsed);
end;

function XlsxReadDateFormat(const ACode: string; out ALetters: string; out AIsElapsed: Boolean): Boolean;
begin
  ALetters := '';
  AIsElapsed := False;

  // d m y h s of the first section, past "text", [Color], \x, _x and *x
  var I := 1;
  var LLen := Length(ACode);
  while I <= LLen do
  begin
    var LCh := ACode[I];
    if LCh = ';' then
    begin
      Break;
    end;

    if LCh = '"' then
    begin
      var J := I + 1;
      while (J <= LLen) and (ACode[J] <> '"') do
      begin
        Inc(J);
      end;

      if J > LLen then
      begin
        Break;
      end;

      I := J + 1;
      Continue;
    end;

    if (LCh = '\') or (LCh = '_') or (LCh = '*') then
    begin
      Inc(I, 2);
      Continue;
    end;

    if LCh = '[' then
    begin
      var J := I + 1;
      while (J <= LLen) and (ACode[J] <> ']') do
      begin
        Inc(J);
      end;

      if J > LLen then
      begin
        Break;
      end;

      // [h], [mm] and [ss] are elapsed time; [Red] and [$-412] are skipped. Only one letter repeated counts:
      // [Magenta] is a color.
      var LInside := LowerCase(Copy(ACode, I + 1, J - I - 1));
      if (LInside <> '') and CharInSet(LInside[1], ['h', 'm', 's']) and (LInside = StringOfChar(LInside[1], Length(LInside))) then
      begin
        AIsElapsed := True;
        ALetters := ALetters + LInside;
      end;

      I := J + 1;
      Continue;
    end;

    if CharInSet(LCh, ['d', 'D', 'm', 'M', 'y', 'Y', 'h', 'H', 's', 'S']) then
    begin
      ALetters := ALetters + LowerCase(LCh);
    end;

    Inc(I);
  end;

  Result := ALetters <> '';
end;

// 엑셀 시트 이름 규칙 — 1~31자, []:*?/\ 없음, 따옴표로 시작·끝나지 않음.
function IsValidSheetName(const AName: string): Boolean;
begin
  if (AName = '') or (Length(AName) > 31) then
  begin
    Exit(False);
  end;

  if (AName[1] = '''') or (AName[Length(AName)] = '''') then
  begin
    Exit(False);
  end;

  for var LCh in AName do
  begin
    if CharInSet(LCh, ['[', ']', ':', '*', '?', '/', '\']) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

procedure PutStr(AOut: TStream; const AText: string);
begin
  var LBytes := TEncoding.UTF8.GetBytes(AText);
  if Length(LBytes) > 0 then
  begin
    AOut.WriteBuffer(LBytes[0], Length(LBytes));
  end;
end;

procedure PutRaw(AOut: TStream; const AData: TBytes; AStart, AEnd: Integer);
begin
  if AEnd > AStart then
  begin
    AOut.WriteBuffer(AData[AStart], AEnd - AStart);
  end;
end;

function StreamBytes(AStream: TBytesStream): TBytes;
begin
  Result := Copy(AStream.Bytes, 0, AStream.Size);
end;

// <qname 바로 뒤에 r="ref" 를 끼운 원본 요소(원본에 r 이 없던 행·셀을 옮길 때).
procedure PutRawWithRef(AOut: TStream; const AData: TBytes; AStart, AEnd: Integer; const ARef: string);
begin
  var P := AStart + 1;
  while (P < AEnd) and not (AData[P] in [$20, $09, $0A, $0D, Ord('>'), Ord('/')]) do
  begin
    Inc(P);
  end;

  PutRaw(AOut, AData, AStart, P);
  PutStr(AOut, ' r="' + ARef + '"');
  PutRaw(AOut, AData, P, AEnd);
end;

// 정수 꼴(부호·숫자만)인가 — StrToInt64 가 받는 $·0x 를 거른다.
function IsPlainInteger(const AText: string): Boolean;
begin
  var I := 1;
  if (AText <> '') and (AText[1] = '-') then
  begin
    I := 2;
  end;

  if I > Length(AText) then
  begin
    Exit(False);
  end;

  for var J := I to Length(AText) do
  begin
    if not CharInSet(AText[J], ['0'..'9']) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;
{$ENDREGION}

{$REGION 'TXlsxRow'}
function TXlsxRow.Find(ACol: Integer): Integer;
begin
  // 대개 끝에 붙이거나 끝을 찾는다.
  if (Count > 0) and (Cells[Count - 1].Col < ACol) then
  begin
    Exit(-(Count) - 1);
  end;

  var LLo := 0;
  var LHi := Count - 1;
  while LLo <= LHi do
  begin
    var LMid := (LLo + LHi) shr 1;
    var LCol := Cells[LMid].Col;
    if LCol = ACol then
    begin
      Exit(LMid);
    end;

    if LCol < ACol then
    begin
      LLo := LMid + 1;
    end
    else
    begin
      LHi := LMid - 1;
    end;
  end;

  Result := -LLo - 1;
end;

function TXlsxRow.Insert(AIndex, ACol: Integer): PXlsxCell;
begin
  if Count = Length(Cells) then
  begin
    SetLength(Cells, Max(4, Count * 2));
  end;

  for var I := Count downto AIndex + 1 do
  begin
    Cells[I] := Cells[I - 1];
  end;

  Inc(Count);
  Cells[AIndex] := Default(TXlsxCell);
  Cells[AIndex].Col := ACol;
  Cells[AIndex].RawStart := -1;
  Cells[AIndex].RawEnd := -1;
  Cells[AIndex].HasRef := True;
  Result := @Cells[AIndex];
end;
{$ENDREGION}

{$REGION 'TXlsxSheet'}
constructor TXlsxSheet.Create(ABook: TXlsxBook; const AName, APart: string; AIsWorksheet: Boolean);
begin
  inherited Create;
  FBook := ABook;
  FName := AName;
  FPart := APart;
  FIsWorksheet := AIsWorksheet;
  FDataStart := -1;
  FDataEnd := -1;
  FDimStart := -1;
  FDimEnd := -1;
  FLastRow := -1;
  // 새 워크북의 시트는 읽을 원본이 없다.
  FLoaded := ABook.IsNew;
end;

destructor TXlsxSheet.Destroy;
begin
  for var I := 0 to FRowCount - 1 do
  begin
    FRows[I].Free;
  end;

  inherited;
end;

function TXlsxSheet.FindRow(ARow: Integer): Integer;
begin
  if (FLastRow >= 0) and (FLastRow < FRowCount) and (FRows[FLastRow].Row = ARow) then
  begin
    Exit(FLastRow);
  end;

  if (FRowCount > 0) and (FRows[FRowCount - 1].Row < ARow) then
  begin
    Exit(-FRowCount - 1);
  end;

  var LLo := 0;
  var LHi := FRowCount - 1;
  while LLo <= LHi do
  begin
    var LMid := (LLo + LHi) shr 1;
    var LRow := FRows[LMid].Row;
    if LRow = ARow then
    begin
      FLastRow := LMid;
      Exit(LMid);
    end;

    if LRow < ARow then
    begin
      LLo := LMid + 1;
    end
    else
    begin
      LHi := LMid - 1;
    end;
  end;

  Result := -LLo - 1;
end;

function TXlsxSheet.InsertRow(AIndex, ARow: Integer): TXlsxRow;
begin
  if FRowCount = Length(FRows) then
  begin
    SetLength(FRows, Max(16, FRowCount * 2));
  end;

  if AIndex < FRowCount then
  begin
    Move(FRows[AIndex], FRows[AIndex + 1], (FRowCount - AIndex) * SizeOf(TXlsxRow));
  end;

  Result := TXlsxRow.Create;
  Result.Row := ARow;
  Result.RawStart := -1;
  Result.RawEnd := -1;
  Result.HasRef := True;
  FRows[AIndex] := Result;
  Inc(FRowCount);
  FLastRow := AIndex;
end;

procedure TXlsxSheet.AppendParsedRow(ARow: TXlsxRow);
begin
  // 행은 대개 오름차순으로 온다. 아니면 제자리에 끼운다(같은 번호가 또 오면 앞의 것을 둔다).
  var LIdx := FindRow(ARow.Row);
  if LIdx >= 0 then
  begin
    ARow.Free;
    Exit;
  end;

  LIdx := -LIdx - 1;
  if FRowCount = Length(FRows) then
  begin
    SetLength(FRows, Max(16, FRowCount * 2));
  end;

  if LIdx < FRowCount then
  begin
    Move(FRows[LIdx], FRows[LIdx + 1], (FRowCount - LIdx) * SizeOf(TXlsxRow));
  end;

  FRows[LIdx] := ARow;
  Inc(FRowCount);
end;

procedure TXlsxSheet.ParseCell(AReader: TObject; ARow: TXlsxRow; var ANextCol: Integer);
begin
  var R := TXmlReader(AReader);
  var LStart := R.TokenStart;
  var LRef: string;
  var LHasRef := R.TryAttr('r', LRef);
  var LCol := ANextCol;
  if LHasRef then
  begin
    var LRowNo: Integer;
    if not XlsxParseRef(LRef, LRowNo, LCol) then
    begin
      LCol := ANextCol;
    end;
  end;

  ANextCol := LCol + 1;
  var LType := R.Attr('t');
  var LStyle := StrToIntDef(R.Attr('s'), 0);

  var LValue := '';
  var LHasValue := False;
  var LInline := '';
  var LHasInline := False;

  if not R.SelfClosing then
  begin
    var LDepth := R.Depth;
    while R.Next <> xtEof do
    begin
      if (R.Token = xtEnd) and (R.Depth = LDepth) then
      begin
        Break;
      end;

      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if R.NameIs('v') then
      begin
        LValue := R.ElementText;
        LHasValue := True;
        Continue;
      end;

      if R.NameIs('is') then
      begin
        // 서식 있는 글자(r/t)를 잇고 윗주(rPh)는 뺀다.
        var LIsDepth := R.Depth;
        LHasInline := True;
        while R.Next <> xtEof do
        begin
          if (R.Token = xtEnd) and (R.Depth = LIsDepth) then
          begin
            Break;
          end;

          if R.Token <> xtStart then
          begin
            Continue;
          end;

          if R.NameIs('rPh') then
          begin
            R.Skip;
            Continue;
          end;

          if R.NameIs('t') then
          begin
            LInline := LInline + R.ElementText;
          end;
        end;

        Continue;
      end;

      R.Skip;
    end;
  end
  else
  begin
    R.Next;
  end;

  var LIdx := ARow.Find(LCol);
  var LCell: PXlsxCell;
  if LIdx >= 0 then
  begin
    LCell := @ARow.Cells[LIdx];
  end
  else
  begin
    LCell := ARow.Insert(-LIdx - 1, LCol);
  end;

  LCell.Style := LStyle;
  LCell.RawStart := LStart;
  LCell.RawEnd := R.TokenEnd;
  LCell.HasRef := LHasRef;
  LCell.Kind := xckEmpty;

  if LType = 'inlineStr' then
  begin
    if LHasInline then
    begin
      LCell.Kind := xckStr;
      LCell.Str := XmlDecodeOoxml(LInline);
    end;
  end
  else
  begin
    // 주의: 계산한 적 없는 수식(<f>..</f><v/>)도 값이 없는 것으로 본다 — 0 이나 빈 글자로 지어내지 않는다.
    if not LHasValue or ((LType <> 'str') and (Trim(LValue) = '')) then
    begin
      // 값 없는 셀 — 서식만 있다.
    end
    else
    begin
      if LType = 's' then
      begin
        LCell.Kind := xckShared;
        LCell.Int := StrToInt64Def(Trim(LValue), -1);
      end
      else
      begin
        if (LType = 'str') or (LType = 'd') then
        begin
          LCell.Kind := xckStr;
          LCell.Str := XmlDecodeOoxml(LValue);
        end
        else
        begin
          if LType = 'b' then
          begin
            LCell.Kind := xckBool;
            LCell.Int := Ord((Trim(LValue) = '1') or SameText(Trim(LValue), 'true'));
          end
          else
          begin
            if LType = 'e' then
            begin
              LCell.Kind := xckError;
              LCell.Str := LValue;
            end
            else
            begin
              var LText := Trim(LValue);
              var LInt: Int64;
              var LNum: Double;
              if IsPlainInteger(LText) and TryStrToInt64(LText, LInt) then
              begin
                LCell.Kind := xckInt;
                LCell.Int := LInt;
              end
              else
              begin
                if XlsxParseDouble(LText, LNum) then
                begin
                  LCell.Kind := xckFloat;
                  LCell.Num := LNum;
                end
                else
                begin
                  LCell.Kind := xckStr;
                  LCell.Str := LValue;
                end;
              end;
            end;
          end;
        end;
      end;
    end;
  end;

  if LCol > FMaxCol then
  begin
    FMaxCol := LCol;
  end;
end;

procedure TXlsxSheet.Load;
begin
  if FLoaded then
  begin
    Exit;
  end;

  if not FIsWorksheet then
  begin
    raise EXlsxError.CreateResFmt(@SXlsxNotWorksheet, [FName]);
  end;

  if not FBook.TryReadPart(FPart, FRaw) then
  begin
    raise EXlsxError.CreateResFmt(@SXlsxPartMissing, [FPart]);
  end;

  var R := TXmlReader.Create(FRaw);
  try
    FRaw := R.Data;
    var LMerges := TList<TXlsxMerge>.Create;
    try
      var LNextRow := 1;
      while R.Next <> xtEof do
      begin
        if R.Token <> xtStart then
        begin
          Continue;
        end;

        if R.Depth = 1 then
        begin
          Continue;
        end;

        if (R.Depth = 2) and R.NameIs('dimension') then
        begin
          FDimStart := R.TokenStart;
          R.Skip;
          FDimEnd := R.TokenEnd;
          Continue;
        end;

        if (R.Depth = 2) and R.NameIs('sheetData') then
        begin
          FPrefix := R.Prefix;
          FDataStart := R.TokenStart;
          var LDataDepth := R.Depth;
          while R.Next <> xtEof do
          begin
            if (R.Token = xtEnd) and (R.Depth = LDataDepth) then
            begin
              Break;
            end;

            if (R.Token <> xtStart) or not R.NameIs('row') then
            begin
              R.Skip;
              Continue;
            end;

            var LRow := TXlsxRow.Create;
            LRow.RawStart := R.TokenStart;
            LRow.AttrSource := R.AttrSource;
            var LRef: string;
            LRow.HasRef := R.TryAttr('r', LRef);
            LRow.Row := StrToIntDef(LRef, 0);
            if (LRow.Row <= 0) or (LRow.Row > XLSX_MAX_ROW) then
            begin
              LRow.Row := LNextRow;
            end;

            LNextRow := LRow.Row + 1;

            if R.SelfClosing then
            begin
              R.Next;
            end
            else
            begin
              var LRowDepth := R.Depth;
              var LNextCol := 1;
              while R.Next <> xtEof do
              begin
                if (R.Token = xtEnd) and (R.Depth = LRowDepth) then
                begin
                  Break;
                end;

                if R.Token <> xtStart then
                begin
                  Continue;
                end;

                if R.NameIs('c') then
                begin
                  ParseCell(R, LRow, LNextCol);
                end
                else
                begin
                  R.Skip;
                end;
              end;
            end;

            LRow.RawEnd := R.TokenEnd;
            SetLength(LRow.Cells, LRow.Count);
            if LRow.Row > FMaxRow then
            begin
              FMaxRow := LRow.Row;
            end;

            AppendParsedRow(LRow);
          end;

          FDataEnd := R.TokenEnd;
          Continue;
        end;

        if (R.Depth = 3) and R.NameIs('mergeCell') then
        begin
          var LRange := R.Attr('ref');
          var LColon := Pos(':', LRange);
          var LM: TXlsxMerge;
          var LA := LRange;
          var LB := LRange;
          if LColon > 0 then
          begin
            LA := Copy(LRange, 1, LColon - 1);
            LB := Copy(LRange, LColon + 1, MaxInt);
          end;

          if XlsxParseRef(LA, LM.R1, LM.C1) and XlsxParseRef(LB, LM.R2, LM.C2) then
          begin
            LMerges.Add(LM);
          end;
        end;
      end;

      FMerges := LMerges.ToArray;
    finally
      LMerges.Free;
    end;
  finally
    R.Free;
  end;

  FLoaded := True;
end;

function TXlsxSheet.FindCell(ARow, ACol: Integer): PXlsxCell;
begin
  Result := nil;
  var LIdx := FindRow(ARow);
  if LIdx < 0 then
  begin
    Exit;
  end;

  var LRow := FRows[LIdx];
  var LCell := LRow.Find(ACol);
  if LCell >= 0 then
  begin
    Result := @LRow.Cells[LCell];
  end;
end;

function TXlsxSheet.CellForWrite(ARow, ACol: Integer): PXlsxCell;
begin
  if (ARow < 1) or (ARow > XLSX_MAX_ROW) or (ACol < 1) or (ACol > XLSX_MAX_COL) then
  begin
    raise EXlsxError.CreateResFmt(@SXlsxBadCellRef, [ARow, ACol]);
  end;

  var LIdx := FindRow(ARow);
  var LRow: TXlsxRow;
  if LIdx >= 0 then
  begin
    LRow := FRows[LIdx];
  end
  else
  begin
    LRow := InsertRow(-LIdx - 1, ARow);
  end;

  var LCell := LRow.Find(ACol);
  if LCell >= 0 then
  begin
    Result := @LRow.Cells[LCell];
  end
  else
  begin
    Result := LRow.Insert(-LCell - 1, ACol);
  end;

  // 값을 새로 쓰므로 원본 요소(수식·다른 자식)는 버린다. 서식(Style)은 남긴다.
  Result.RawStart := -1;
  Result.RawEnd := -1;
  Result.Str := '';
  LRow.Dirty := True;
  FModified := True;
  if ARow > FMaxRow then
  begin
    FMaxRow := ARow;
  end;

  if ACol > FMaxCol then
  begin
    FMaxCol := ACol;
  end;
end;

procedure TXlsxSheet.WriteCellXml(AOut: TStream; ARowNo: Integer; const ACell: TXlsxCell;
  AShared: TDictionary<string, Integer>; ASharedList: TList<string>);
begin
  var P := FPrefix;
  var LHead := '<' + P + 'c r="' + XlsxMakeRef(ARowNo, ACell.Col) + '"';
  if ACell.Style <> 0 then
  begin
    LHead := LHead + ' s="' + IntToStr(ACell.Style) + '"';
  end;

  case ACell.Kind of
    xckEmpty:
      begin
        PutStr(AOut, LHead + '/>');
      end;
    xckBool:
      begin
        PutStr(AOut, LHead + ' t="b"><' + P + 'v>' + IntToStr(ACell.Int) + '</' + P + 'v></' + P + 'c>');
      end;
    xckInt:
      begin
        PutStr(AOut, LHead + '><' + P + 'v>' + IntToStr(ACell.Int) + '</' + P + 'v></' + P + 'c>');
      end;
    xckFloat:
      begin
        if IsNan(ACell.Num) or IsInfinite(ACell.Num) then
        begin
          PutStr(AOut, LHead + ' t="e"><' + P + 'v>#NUM!</' + P + 'v></' + P + 'c>');
        end
        else
        begin
          PutStr(AOut, LHead + '><' + P + 'v>' + XlsxFormatRoundTrip(ACell.Num) + '</' + P + 'v></' + P + 'c>');
        end;
      end;
    xckShared:
      begin
        PutStr(AOut, LHead + ' t="s"><' + P + 'v>' + IntToStr(ACell.Int) + '</' + P + 'v></' + P + 'c>');
      end;
    xckStr:
      begin
        if AShared <> nil then
        begin
          var LIndex: Integer;
          if not AShared.TryGetValue(ACell.Str, LIndex) then
          begin
            LIndex := ASharedList.Add(ACell.Str);
            AShared.Add(ACell.Str, LIndex);
          end;

          PutStr(AOut, LHead + ' t="s"><' + P + 'v>' + IntToStr(LIndex) + '</' + P + 'v></' + P + 'c>');
        end
        else
        begin
          // 열어 온 워크북은 공유 문자열 부품을 건드리지 않으려고 셀 안에 글자를 둔다.
          PutStr(AOut, LHead + ' t="inlineStr"><' + P + 'is><' + P + 't xml:space="preserve">' + XmlEscape(ACell.Str) +
            '</' + P + 't></' + P + 'is></' + P + 'c>');
        end;
      end;
    xckError:
      begin
        PutStr(AOut, LHead + ' t="e"><' + P + 'v>' + XmlEscape(ACell.Str) + '</' + P + 'v></' + P + 'c>');
      end;
  end;
end;

function TXlsxSheet.BuildEdited: TBytes;
begin
  if FDataStart < 0 then
  begin
    raise EXlsxError.CreateResFmt(@SXlsxPartMissing, [FPart + '#sheetData']);
  end;

  var LOut := TBytesStream.Create;
  try
    var LPos := 0;
    var P := FPrefix;

    if (FDimStart >= 0) and (FDimStart < FDataStart) then
    begin
      PutRaw(LOut, FRaw, 0, FDimStart);
      var LRef := 'A1';
      if (FMaxRow > 0) and (FMaxCol > 0) then
      begin
        LRef := 'A1:' + XlsxMakeRef(FMaxRow, FMaxCol);
      end;

      PutStr(LOut, '<' + P + 'dimension ref="' + LRef + '"/>');
      LPos := FDimEnd;
    end;

    PutRaw(LOut, FRaw, LPos, FDataStart);
    PutStr(LOut, '<' + P + 'sheetData>');

    for var I := 0 to FRowCount - 1 do
    begin
      var LRow := FRows[I];
      if not LRow.Dirty then
      begin
        if LRow.HasRef then
        begin
          PutRaw(LOut, FRaw, LRow.RawStart, LRow.RawEnd);
        end
        else
        begin
          PutRawWithRef(LOut, FRaw, LRow.RawStart, LRow.RawEnd, IntToStr(LRow.Row));
        end;

        Continue;
      end;

      // spans 는 행의 열 범위 힌트라 셀을 더하면 틀린다 — 뺀다.
      var LAttrs := LRow.AttrSource;
      if LRow.RawStart >= 0 then
      begin
        var LSpans := Pos(' spans="', LAttrs);
        if LSpans > 0 then
        begin
          var LClose := Pos('"', LAttrs, LSpans + 8);
          Delete(LAttrs, LSpans, LClose - LSpans + 1);
        end;
      end;

      if not LRow.HasRef or (LRow.RawStart < 0) then
      begin
        LAttrs := ' r="' + IntToStr(LRow.Row) + '"' + LAttrs;
      end;

      PutStr(LOut, '<' + P + 'row' + LAttrs.TrimRight + '>');
      for var J := 0 to LRow.Count - 1 do
      begin
        var LCell := LRow.Cells[J];
        if LCell.RawStart >= 0 then
        begin
          if LCell.HasRef then
          begin
            PutRaw(LOut, FRaw, LCell.RawStart, LCell.RawEnd);
          end
          else
          begin
            PutRawWithRef(LOut, FRaw, LCell.RawStart, LCell.RawEnd, XlsxMakeRef(LRow.Row, LCell.Col));
          end;
        end
        else
        begin
          WriteCellXml(LOut, LRow.Row, LCell, nil, nil);
        end;
      end;

      PutStr(LOut, '</' + P + 'row>');
    end;

    PutStr(LOut, '</' + P + 'sheetData>');
    PutRaw(LOut, FRaw, FDataEnd, Length(FRaw));
    Result := StreamBytes(LOut);
  finally
    LOut.Free;
  end;
end;

function TXlsxSheet.BuildNew(AShared: TDictionary<string, Integer>; ASharedList: TList<string>): TBytes;
begin
  var LOut := TBytesStream.Create;
  try
    var LRef := 'A1';
    if (FMaxRow > 0) and (FMaxCol > 0) then
    begin
      LRef := 'A1:' + XlsxMakeRef(FMaxRow, FMaxCol);
    end;

    PutStr(LOut, XML_HEAD + '<worksheet xmlns="' + NS_MAIN + '" xmlns:r="' + NS_DOCREL + '"><dimension ref="' + LRef +
      '"/><sheetData>');
    for var I := 0 to FRowCount - 1 do
    begin
      var LRow := FRows[I];
      PutStr(LOut, '<row r="' + IntToStr(LRow.Row) + '">');
      for var J := 0 to LRow.Count - 1 do
      begin
        WriteCellXml(LOut, LRow.Row, LRow.Cells[J], AShared, ASharedList);
      end;

      PutStr(LOut, '</row>');
    end;

    PutStr(LOut, '</sheetData></worksheet>');
    Result := StreamBytes(LOut);
  finally
    LOut.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TXlsxBook'}
constructor TXlsxBook.Create(const AFileName: string; ANew: Boolean);
begin
  inherited Create;
  FFileName := AFileName;
  FIsNew := ANew;
  FSheets := TObjectList<TXlsxSheet>.Create(True);
  FNumFmts := TDictionary<Integer, string>.Create;
  FDateXf := TDictionary<Integer, Boolean>.Create;
  if ANew then
  begin
    FXfNumFmt := [0, 14, 22];
    FSheets.Add(TXlsxSheet.Create(Self, 'Sheet1', '', True));
  end
  else
  begin
    OpenFile;
  end;
end;

class function TXlsxBook.CreateNew(const AFileName: string): TXlsxBook;
begin
  Result := TXlsxBook.Create(AFileName, True);
end;

class function TXlsxBook.Open(const AFileName: string): TXlsxBook;
begin
  Result := TXlsxBook.Create(AFileName, False);
end;

procedure TXlsxBook.OpenFile;
begin
  FEntries := TDictionary<string, Integer>.Create;

  // 주의: 엑셀이 열어 둔 파일도 읽히게 공유 모드를 비워 둔다(엑셀은 쓰기만 막는다).
  var LFile := TFileStream.Create(FFileName, fmOpenRead or fmShareDenyNone);
  try
    FZipStream := TBytesStream.Create;
    FZipStream.CopyFrom(LFile, 0);
    FZipStream.Position := 0;
  finally
    LFile.Free;
  end;

  FZip := TZipFile.Create;
  FZip.Open(FZipStream, zmRead);
  for var I := 0 to FZip.FileCount - 1 do
  begin
    FEntries.AddOrSetValue(NormPart(FZip.FileName[I]), I);
  end;

  LoadPackage;
end;

destructor TXlsxBook.Destroy;
begin
  FSheets.Free;
  FNumFmts.Free;
  FDateXf.Free;
  FEntries.Free;
  FZip.Free;
  FZipStream.Free;
  inherited;
end;

function TXlsxBook.TryReadPart(const APart: string; out AData: TBytes): Boolean;
begin
  AData := nil;
  var LIndex: Integer;
  if (FEntries = nil) or not FEntries.TryGetValue(NormPart(APart), LIndex) then
  begin
    Exit(False);
  end;

  FZip.Read(LIndex, AData);
  Result := True;
end;

function TXlsxBook.PartNames: TArray<string>;
begin
  Result := nil;
  if FZip = nil then
  begin
    Exit;
  end;

  SetLength(Result, FZip.FileCount);
  for var I := 0 to FZip.FileCount - 1 do
  begin
    Result[I] := FZip.FileName[I];
  end;
end;

function TXlsxBook.ReadRels(const APart: string): TDictionary<string, TPair<string, string>>;
begin
  // Id → (대상 부품, 종류)
  Result := TDictionary<string, TPair<string, string>>.Create;
  var LData: TBytes;
  if not TryReadPart(RelsPartOf(APart), LData) then
  begin
    Exit;
  end;

  var R := TXmlReader.Create(LData);
  try
    while R.Next <> xtEof do
    begin
      if (R.Token = xtStart) and R.NameIs('Relationship') then
      begin
        if SameText(R.Attr('TargetMode'), 'External') then
        begin
          Continue;
        end;

        Result.AddOrSetValue(R.Attr('Id'), TPair<string, string>.Create(ResolveTarget(APart, R.Attr('Target')),
          R.Attr('Type')));
      end;
    end;
  finally
    R.Free;
  end;
end;

procedure TXlsxBook.LoadPackage;
begin
  FWorkbookPart := 'xl/workbook.xml';
  var LRoot := ReadRels('');
  try
    for var LPair in LRoot.Values do
    begin
      if LPair.Value.EndsWith('/officeDocument') then
      begin
        FWorkbookPart := LPair.Key;
        Break;
      end;
    end;
  finally
    LRoot.Free;
  end;

  var LData: TBytes;
  if not TryReadPart(FWorkbookPart, LData) then
  begin
    raise EXlsxError.CreateResFmt(@SXlsxPartMissing, [FWorkbookPart]);
  end;

  var LRels := ReadRels(FWorkbookPart);
  try
    var R := TXmlReader.Create(LData);
    try
      while R.Next <> xtEof do
      begin
        if R.Token <> xtStart then
        begin
          Continue;
        end;

        if R.NameIs('workbookPr') then
        begin
          var LV := R.Attr('date1904');
          FDate1904 := (LV = '1') or SameText(LV, 'true');
          Continue;
        end;

        if R.NameIs('sheet') then
        begin
          var LRel: TPair<string, string>;
          var LPart := '';
          var LIsWorksheet := False;
          if LRels.TryGetValue(R.Attr('id'), LRel) then
          begin
            LPart := LRel.Key;
            LIsWorksheet := LRel.Value.EndsWith('/worksheet');
          end;

          FSheets.Add(TXlsxSheet.Create(Self, R.Attr('name'), LPart, LIsWorksheet));
        end;
      end;
    finally
      R.Free;
    end;

    for var LPair in LRels.Values do
    begin
      if LPair.Value.EndsWith('/sharedStrings') then
      begin
        LoadSharedStrings(LPair.Key);
      end
      else
      begin
        if LPair.Value.EndsWith('/styles') then
        begin
          LoadStyles(LPair.Key);
        end
        else
        begin
          if LPair.Value.EndsWith('/calcChain') then
          begin
            FCalcChainPart := LPair.Key;
          end;
        end;
      end;
    end;
  finally
    LRels.Free;
  end;
end;

procedure TXlsxBook.LoadSharedStrings(const APart: string);
begin
  var LData: TBytes;
  if not TryReadPart(APart, LData) then
  begin
    Exit;
  end;

  var LList := TList<string>.Create;
  var R := TXmlReader.Create(LData);
  try
    while R.Next <> xtEof do
    begin
      if (R.Token <> xtStart) or not R.NameIs('si') then
      begin
        Continue;
      end;

      // 서식 있는 글자(r/t)를 잇고 윗주(rPh)는 뺀다.
      var LText := '';
      if R.SelfClosing then
      begin
        R.Next;
      end
      else
      begin
        var LDepth := R.Depth;
        while R.Next <> xtEof do
        begin
          if (R.Token = xtEnd) and (R.Depth = LDepth) then
          begin
            Break;
          end;

          if R.Token <> xtStart then
          begin
            Continue;
          end;

          if R.NameIs('rPh') then
          begin
            R.Skip;
            Continue;
          end;

          if R.NameIs('t') then
          begin
            LText := LText + R.ElementText;
          end;
        end;
      end;

      LList.Add(XmlDecodeOoxml(LText));
    end;

    FShared := LList.ToArray;
  finally
    R.Free;
    LList.Free;
  end;
end;

procedure TXlsxBook.LoadStyles(const APart: string);
begin
  var LData: TBytes;
  if not TryReadPart(APart, LData) then
  begin
    Exit;
  end;

  var LXfs := TList<Integer>.Create;
  var R := TXmlReader.Create(LData);
  try
    // 주의: numFmt·xf 는 dxfs·cellStyleXfs 안에도 있다 — numFmts·cellXfs 안의 것만 센다.
    var LInCellXfs := False;
    var LInNumFmts := False;
    while R.Next <> xtEof do
    begin
      if R.Token = xtEnd then
      begin
        if R.NameIs('cellXfs') then
        begin
          LInCellXfs := False;
        end
        else
        begin
          if R.NameIs('numFmts') then
          begin
            LInNumFmts := False;
          end;
        end;

        Continue;
      end;

      if R.Token <> xtStart then
      begin
        Continue;
      end;

      if R.NameIs('numFmts') then
      begin
        LInNumFmts := True;
        Continue;
      end;

      if LInNumFmts and R.NameIs('numFmt') then
      begin
        FNumFmts.AddOrSetValue(StrToIntDef(R.Attr('numFmtId'), -1), R.Attr('formatCode'));
        Continue;
      end;

      if R.NameIs('cellXfs') then
      begin
        LInCellXfs := True;
        Continue;
      end;

      if LInCellXfs and R.NameIs('xf') then
      begin
        LXfs.Add(StrToIntDef(R.Attr('numFmtId'), 0));
      end;
    end;

    FXfNumFmt := LXfs.ToArray;
  finally
    R.Free;
    LXfs.Free;
  end;
end;

function TXlsxBook.SheetCount: Integer;
begin
  Result := FSheets.Count;
end;

function TXlsxBook.Sheet(AIndex: Integer): TXlsxSheet;
begin
  Result := FSheets[AIndex];
end;

function TXlsxBook.IndexOfSheet(const AName: string): Integer;
begin
  for var I := 0 to FSheets.Count - 1 do
  begin
    if FSheets[I].Name = AName then
    begin
      Exit(I);
    end;
  end;

  for var I := 0 to FSheets.Count - 1 do
  begin
    if AnsiSameText(FSheets[I].Name, AName) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TXlsxBook.SharedString(AIndex: Int64): string;
begin
  if (AIndex >= 0) and (AIndex < Length(FShared)) then
  begin
    Result := FShared[AIndex];
  end
  else
  begin
    Result := '';
  end;
end;

function TXlsxBook.TimeStyle(AStyle: Integer): TXlsxTimeStyle;
begin
  Result := xtsNone;
  if not IsDateStyle(AStyle) then
  begin
    Exit;
  end;

  var LFmtId := FXfNumFmt[AStyle];
  var LCode: string;
  if not FNumFmts.TryGetValue(LFmtId, LCode) then
  begin
    { built in: h:mm and its like, [h]:mm:ss, and mm:ss with and without tenths }
    case LFmtId of
      18..21, 32, 33, 45, 47: Result := xtsClock;
      46: Result := xtsElapsed;
    else
      Result := xtsDate;
    end;
    Exit;
  end;

  var LLetters: string;
  var LIsElapsed: Boolean;
  XlsxReadDateFormat(LCode, LLetters, LIsElapsed);
  if LIsElapsed then
  begin
    Result := xtsElapsed;
  end
  else
  { an m is a month, unless there are hours or seconds beside it }
  if LLetters.Contains('y') or LLetters.Contains('d') or not (LLetters.Contains('h') or LLetters.Contains('s')) then
  begin
    Result := xtsDate;
  end
  else
  begin
    Result := xtsClock;
  end;
end;

function TXlsxBook.IsDateStyle(AStyle: Integer): Boolean;
begin
  if FDateXf.TryGetValue(AStyle, Result) then
  begin
    Exit;
  end;

  Result := False;
  if (AStyle >= 0) and (AStyle < Length(FXfNumFmt)) then
  begin
    var LFmtId := FXfNumFmt[AStyle];
    var LCode: string;
    if FNumFmts.TryGetValue(LFmtId, LCode) then
    begin
      Result := XlsxIsDateFormatCode(LCode);
    end
    else
    begin
      Result := XlsxIsBuiltinDateFormat(LFmtId);
    end;
  end;

  FDateXf.Add(AStyle, Result);
end;

procedure TXlsxBook.NeedNew;
begin
  if not FIsNew then
  begin
    raise EXlsxError.CreateRes(@SXlsxStructureReadOnly);
  end;
end;

procedure TXlsxBook.CheckNewSheetName(const AName: string; AExcept: TXlsxSheet);
begin
  if not IsValidSheetName(AName) then
  begin
    raise EXlsxError.CreateResFmt(@SXlsxSheetNameInvalid, [AName]);
  end;

  for var LSheet in FSheets do
  begin
    if (LSheet <> AExcept) and AnsiSameText(LSheet.Name, AName) then
    begin
      raise EXlsxError.CreateResFmt(@SXlsxSheetNameTaken, [AName]);
    end;
  end;
end;

procedure TXlsxBook.AddSheet(const AName: string);
begin
  NeedNew;
  CheckNewSheetName(AName, nil);
  FSheets.Add(TXlsxSheet.Create(Self, AName, '', True));
end;

procedure TXlsxBook.DeleteSheet(const AName: string);
begin
  NeedNew;
  var LIndex := IndexOfSheet(AName);
  if LIndex < 0 then
  begin
    raise EXlsxError.CreateResFmt(@SXlsxSheetMissing, [AName]);
  end;

  if FSheets.Count = 1 then
  begin
    raise EXlsxError.CreateRes(@SXlsxLastSheet);
  end;

  FSheets.Delete(LIndex);
end;

procedure TXlsxBook.RenameSheet(const AOldName, ANewName: string);
begin
  NeedNew;
  var LIndex := IndexOfSheet(AOldName);
  if LIndex < 0 then
  begin
    raise EXlsxError.CreateResFmt(@SXlsxSheetMissing, [AOldName]);
  end;

  CheckNewSheetName(ANewName, FSheets[LIndex]);
  FSheets[LIndex].Name := ANewName;
end;

procedure TXlsxBook.WriteZip(const AParts: TList<TPair<string, TBytes>>);
begin
  var LTemp := FFileName + '.' + IntToHex(GetCurrentThreadId, 1) + '.tmp';
  try
    var LZip := TZipFile.Create;
    try
      LZip.Open(LTemp, zmWrite);
      for var LPart in AParts do
      begin
        LZip.Add(LPart.Value, LPart.Key, zcDeflate);
      end;

      LZip.Close;
    finally
      LZip.Free;
    end;

    TAtomicFile.ReplaceWith(LTemp, FFileName);
  except
    if TFile.Exists(LTemp) then
    begin
      TFile.Delete(LTemp);
    end;

    raise;
  end;
end;

procedure TXlsxBook.SaveNew;

  function Utf8(const AText: string): TBytes;
  begin
    Result := TEncoding.UTF8.GetBytes(AText);
  end;

begin
  var LParts := TList<TPair<string, TBytes>>.Create;
  var LShared := TDictionary<string, Integer>.Create;
  var LSharedList := TList<string>.Create;
  try
    var LSheetParts := TList<TPair<string, TBytes>>.Create;
    try
      for var I := 0 to FSheets.Count - 1 do
      begin
        LSheetParts.Add(TPair<string, TBytes>.Create('xl/worksheets/sheet' + IntToStr(I + 1) + '.xml',
          FSheets[I].BuildNew(LShared, LSharedList)));
      end;

      var LTypes := XML_HEAD + '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
        '<Default Extension="xml" ContentType="application/xml"/>' +
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>' +
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>' +
        '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>';
      var LWbRels := XML_HEAD + '<Relationships xmlns="' + NS_REL + '">';
      var LSheets := '';
      for var I := 0 to FSheets.Count - 1 do
      begin
        var LNo := IntToStr(I + 1);
        LTypes := LTypes + '<Override PartName="/xl/worksheets/sheet' + LNo + '.xml" ContentType="' + CT_SHEET + '"/>';
        LWbRels := LWbRels + '<Relationship Id="rId' + LNo + '" Type="' + NS_DOCREL +
          '/worksheet" Target="worksheets/sheet' + LNo + '.xml"/>';
        LSheets := LSheets + '<sheet name="' + XmlEscape(FSheets[I].Name, True) + '" sheetId="' + LNo + '" r:id="rId' +
          LNo + '"/>';
      end;

      var LNext := IntToStr(FSheets.Count + 1);
      var LNext2 := IntToStr(FSheets.Count + 2);
      LWbRels := LWbRels + '<Relationship Id="rId' + LNext + '" Type="' + NS_DOCREL + '/styles" Target="styles.xml"/>' +
        '<Relationship Id="rId' + LNext2 + '" Type="' + NS_DOCREL +
        '/sharedStrings" Target="sharedStrings.xml"/></Relationships>';
      LTypes := LTypes + '</Types>';

      LParts.Add(TPair<string, TBytes>.Create('[Content_Types].xml', Utf8(LTypes)));
      LParts.Add(TPair<string, TBytes>.Create('_rels/.rels', Utf8(XML_HEAD + '<Relationships xmlns="' + NS_REL + '">' +
        '<Relationship Id="rId1" Type="' + NS_DOCREL + '/officeDocument" Target="xl/workbook.xml"/></Relationships>')));
      LParts.Add(TPair<string, TBytes>.Create('xl/workbook.xml', Utf8(XML_HEAD + '<workbook xmlns="' + NS_MAIN +
        '" xmlns:r="' + NS_DOCREL + '"><bookViews><workbookView/></bookViews><sheets>' + LSheets +
        '</sheets></workbook>')));
      LParts.Add(TPair<string, TBytes>.Create('xl/_rels/workbook.xml.rels', Utf8(LWbRels)));
      // cellXfs 0 일반 · 1 날짜(14) · 2 날짜·시각(22) — SC_XLSX_XF_* 와 맞춘다.
      LParts.Add(TPair<string, TBytes>.Create('xl/styles.xml', Utf8(XML_HEAD + '<styleSheet xmlns="' + NS_MAIN + '">' +
        '<fonts count="1"><font><sz val="11"/><name val="Calibri"/><family val="2"/></font></fonts>' +
        '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>' +
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>' +
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>' +
        '<cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' +
        '<xf numFmtId="14" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>' +
        '<xf numFmtId="22" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>' +
        '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>')));

      var LSst := TBytesStream.Create;
      try
        PutStr(LSst, XML_HEAD + '<sst xmlns="' + NS_MAIN + '" count="' + IntToStr(LSharedList.Count) + '" uniqueCount="' +
          IntToStr(LSharedList.Count) + '">');
        for var LText in LSharedList do
        begin
          PutStr(LSst, '<si><t xml:space="preserve">' + XmlEscape(LText) + '</t></si>');
        end;

        PutStr(LSst, '</sst>');
        LParts.Add(TPair<string, TBytes>.Create('xl/sharedStrings.xml', StreamBytes(LSst)));
      finally
        LSst.Free;
      end;

      LParts.AddRange(LSheetParts);
    finally
      LSheetParts.Free;
    end;

    WriteZip(LParts);
  finally
    LSharedList.Free;
    LShared.Free;
    LParts.Free;
  end;
end;

// 이 이름의 요소 가운데 속성 값이 AValueEnd 로 끝나는 것을 뺀 바이트(관계·콘텐츠 종류에서 calcChain 을 걷을 때).
function RemoveElements(const AData: TBytes; const ALocal, AAttr, AValueEnd: string): TBytes;
begin
  var LOut := TBytesStream.Create;
  var R := TXmlReader.Create(AData);
  try
    var LData := R.Data;
    var LPos := 0;
    while R.Next <> xtEof do
    begin
      if (R.Token = xtStart) and R.NameIs(ALocal) and R.Attr(AAttr).ToLower.EndsWith(AValueEnd.ToLower) then
      begin
        var LStart := R.TokenStart;
        R.Skip;
        PutRaw(LOut, LData, LPos, LStart);
        LPos := R.TokenEnd;
      end;
    end;

    PutRaw(LOut, LData, LPos, Length(LData));
    Result := StreamBytes(LOut);
  finally
    R.Free;
    LOut.Free;
  end;
end;

procedure TXlsxBook.SaveEdited;
begin
  var LParts := TList<TPair<string, TBytes>>.Create;
  try
    var LEdited := TDictionary<string, TXlsxSheet>.Create;
    try
      for var LSheet in FSheets do
      begin
        if LSheet.Modified then
        begin
          LEdited.AddOrSetValue(NormPart(LSheet.Part), LSheet);
        end;
      end;

      var LCalc := NormPart(FCalcChainPart);
      var LWbRels := NormPart(RelsPartOf(FWorkbookPart));

      for var I := 0 to FZip.FileCount - 1 do
      begin
        var LName := FZip.FileName[I];
        var LKey := NormPart(LName);
        if (LCalc <> '') and (LKey = LCalc) then
        begin
          Continue;
        end;

        var LSheet: TXlsxSheet;
        if LEdited.TryGetValue(LKey, LSheet) then
        begin
          LParts.Add(TPair<string, TBytes>.Create(LName, LSheet.BuildEdited));
          Continue;
        end;

        var LData: TBytes;
        FZip.Read(I, LData);
        if LCalc <> '' then
        begin
          if LKey = '[content_types].xml' then
          begin
            LData := RemoveElements(LData, 'Override', 'PartName', '/' + LCalc);
          end
          else
          begin
            if LKey = LWbRels then
            begin
              LData := RemoveElements(LData, 'Relationship', 'Type', '/calcChain');
            end;
          end;
        end;

        LParts.Add(TPair<string, TBytes>.Create(LName, LData));
      end;
    finally
      LEdited.Free;
    end;

    WriteZip(LParts);
  finally
    LParts.Free;
  end;
end;

procedure TXlsxBook.Save;
begin
  if FIsNew then
  begin
    SaveNew;
    Exit;
  end;

  var LAny := False;
  for var LSheet in FSheets do
  begin
    LAny := LAny or LSheet.Modified;
  end;

  if LAny then
  begin
    SaveEdited;
  end;
end;
{$ENDREGION}

var
  BookResStrings: array[0..7] of TResStringItem;

initialization
  BookResStrings[0].Res := @SXlsxPartMissing; BookResStrings[0].Name := 'SXlsxPartMissing';
  BookResStrings[1].Res := @SXlsxNotWorksheet; BookResStrings[1].Name := 'SXlsxNotWorksheet';
  BookResStrings[2].Res := @SXlsxSheetNameInvalid; BookResStrings[2].Name := 'SXlsxSheetNameInvalid';
  BookResStrings[3].Res := @SXlsxSheetNameTaken; BookResStrings[3].Name := 'SXlsxSheetNameTaken';
  BookResStrings[4].Res := @SXlsxSheetMissing; BookResStrings[4].Name := 'SXlsxSheetMissing';
  BookResStrings[5].Res := @SXlsxLastSheet; BookResStrings[5].Name := 'SXlsxLastSheet';
  BookResStrings[6].Res := @SXlsxStructureReadOnly; BookResStrings[6].Name := 'SXlsxStructureReadOnly';
  BookResStrings[7].Res := @SXlsxBadCellRef; BookResStrings[7].Name := 'SXlsxBadCellRef';
  RegisterLangStrings('Data.Excel.Xlsx.Book', BookResStrings);

finalization
  UnregisterLangStrings(BookResStrings);

end.
