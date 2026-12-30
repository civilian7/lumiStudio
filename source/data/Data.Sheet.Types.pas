unit Data.Sheet.Types;

{ What the parts of a spreadsheet have in common: the value of a cell, its style, the places of cells. Rows and columns
  count from 0; a reference in a formula or a file counts from 1 (A1). Colors are $RRGGBB, NoColor when nothing is said. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  SheetRowLimit = 1048576;
  SheetColLimit = 16384;
  NoColor = -1;

  ErrorNull = '#NULL!';
  ErrorDiv = '#DIV/0!';
  ErrorValue = '#VALUE!';
  ErrorRef = '#REF!';
  ErrorName = '#NAME?';
  ErrorNumber = '#NUM!';
  ErrorMissing = '#N/A';

type
  ESpreadsheet = class(Exception);
  { a file is not written over itself: what of it cannot be kept would be gone (TSheetBook.Losses) }
  ESheetLosses = class(ESpreadsheet);

  TSheetValueKind = (svEmpty, svNumber, svText, svBoolean, svError);

  { a date is a number: the days since 1899-12-30, as in TDateTime }
  PSheetValue = ^TSheetValue;

  TSheetValue = record
    Kind: TSheetValueKind;
    { 1 and 0 of a boolean }
    Number: Double;
    { of an error its name }
    Text: string;
    class function Empty: TSheetValue; static;
    class function OfNumber(AValue: Double): TSheetValue; static;
    class function OfText(const AValue: string): TSheetValue; static;
    class function OfBoolean(AValue: Boolean): TSheetValue; static;
    class function OfError(const ACode: string): TSheetValue; static;
    function IsEmpty: Boolean;
    function IsNumber: Boolean;
    function IsError: Boolean;
    function Same(const AOther: TSheetValue): Boolean;
    { without a format: 0.1, TRUE, #N/A }
    function AsText: string;
  end;

  TSheetBorderStyle = (slNone, slThin, slMedium, slThick, slDashed, slDotted, slDouble, slHair);
  TSheetSide = (sdLeft, sdTop, sdRight, sdBottom);
  { general: numbers at the right, text at the left, the rest in the middle }
  TSheetHAlign = (haGeneral, haLeft, haCenter, haRight, haJustify);
  TSheetVAlign = (vaTop, vaMiddle, vaBottom);

  TSheetBorder = record
    Style: TSheetBorderStyle;
    Color: Integer;
  end;

  TSheetStyle = record
    FontName: string;
    { 'minor' or 'major': FontName came from the theme of the file. Another name set since then parts them }
    FontScheme: string;
    { in points }
    FontSize: Double;
    Bold: Boolean;
    Italic: Boolean;
    Underline: Boolean;
    Strike: Boolean;
    FontColor: Integer;
    Fill: Integer;
    HAlign: TSheetHAlign;
    VAlign: TSheetVAlign;
    Wrap: Boolean;
    Indent: Integer;
    { of Excel, in English: 'General', '#,##0', 'yyyy-mm-dd' }
    NumberFormat: string;
    Borders: array[TSheetSide] of TSheetBorder;
    { the cell style of the file it came with; '' the usual one }
    Named: string;
    class function Standard: TSheetStyle; static;
    { the same for styles that look the same }
    function Key: string;
  end;

  { a rectangle of cells, both ends in it }
  TSheetArea = record
    Top: Integer;
    Left: Integer;
    Bottom: Integer;
    Right: Integer;
    class function Make(ATop, ALeft, ABottom, ARight: Integer): TSheetArea; static;
    class function Cell(ARow, ACol: Integer): TSheetArea; static;
    function Contains(ARow, ACol: Integer): Boolean;
    function Meets(const AOther: TSheetArea): Boolean;
    function RowCount: Integer;
    function ColCount: Integer;
    function IsCell: Boolean;
    { 'B2' or 'B2:C5' }
    function Address: string;
  end;

{ two cells side by side have one line between them: whether it is this one, not that of the other }
function IsStronger(const ABorder, AOther: TSheetBorder): Boolean;
{ 0 is A }
function ColumnName(ACol: Integer): string;
{ -1 when it is none }
function ColumnOf(const AName: string): Integer;
function CellName(ARow, ACol: Integer): string;
{ 'B2', '$B$2' or 'B2:C5' }
function TryArea(const AText: string; out AArea: TSheetArea): Boolean;

{ the days as Excel counts them: 1 is 1900-01-01, and there is a 1900-02-29, which never was; 0 is 1900-01-00 }
procedure DatePartsOf(ASerial: Int64; out AYear, AMonth, ADay: Word);
function SerialOf(ADate: TDateTime): Double;

{ a number in a file or a formula, whatever the settings of the PC }
function TryPlainNumber(const AText: string; out AValue: Double): Boolean;
{ with at most that many digits; 1E+20 when it is long }
function PlainNumber(AValue: Double; ADigits: Integer = 15): string;
{ AValue = 0.Digits * 10^Exponent; Digits has no zeros at its end, and '' is zero }
procedure SplitNumber(AValue: Double; ACount: Integer; out ADigits: string; out AExponent: Integer);

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{ ---- values ---- }

class function TSheetValue.Empty: TSheetValue;
begin
  Result.Kind := svEmpty;
  Result.Number := 0;
  Result.Text := '';
end;

class function TSheetValue.OfNumber(AValue: Double): TSheetValue;
begin
  Result.Kind := svNumber;
  Result.Number := AValue;
  Result.Text := '';
end;

class function TSheetValue.OfText(const AValue: string): TSheetValue;
begin
  Result.Kind := svText;
  Result.Number := 0;
  Result.Text := AValue;
end;

class function TSheetValue.OfBoolean(AValue: Boolean): TSheetValue;
begin
  Result.Kind := svBoolean;
  Result.Number := Ord(AValue);
  Result.Text := '';
end;

class function TSheetValue.OfError(const ACode: string): TSheetValue;
begin
  Result.Kind := svError;
  Result.Number := 0;
  Result.Text := ACode;
end;

function TSheetValue.IsEmpty: Boolean;
begin
  Result := Kind = svEmpty;
end;

function TSheetValue.IsNumber: Boolean;
begin
  Result := Kind = svNumber;
end;

function TSheetValue.IsError: Boolean;
begin
  Result := Kind = svError;
end;

function TSheetValue.Same(const AOther: TSheetValue): Boolean;
begin
  Result := (Kind = AOther.Kind) and (Number = AOther.Number) and (Text = AOther.Text);
end;

function TSheetValue.AsText: string;
begin
  case Kind of
    svNumber: Result := PlainNumber(Number);
    svBoolean: Result := if Number <> 0 then 'TRUE' else 'FALSE';
    svText, svError: Result := Text;
  else
    Result := '';
  end;
end;

{ ---- styles ---- }

class function TSheetStyle.Standard: TSheetStyle;
begin
  Result.FontName := '맑은 고딕';
  Result.FontScheme := '';
  Result.Named := '';
  Result.FontSize := 11;
  Result.Bold := False;
  Result.Italic := False;
  Result.Underline := False;
  Result.Strike := False;
  Result.FontColor := NoColor;
  Result.Fill := NoColor;
  Result.HAlign := haGeneral;
  Result.VAlign := vaMiddle;
  Result.Wrap := False;
  Result.Indent := 0;
  Result.NumberFormat := 'General';
  for var Side := Low(TSheetSide) to High(TSheetSide) do
  begin
    Result.Borders[Side].Style := slNone;
    Result.Borders[Side].Color := NoColor;
  end;
end;

function TSheetStyle.Key: string;
begin
  Result := FontName + '|' + FontScheme + '|' + PlainNumber(FontSize) + '|' + IntToStr(Ord(Bold) + Ord(Italic) * 2 + Ord(Underline) * 4 +
    Ord(Strike) * 8 + Ord(Wrap) * 16) + '|' + IntToStr(FontColor) + '|' + IntToStr(Fill) + '|' +
    IntToStr(Ord(HAlign) * 10 + Ord(VAlign)) + '|' + IntToStr(Indent) + '|' + NumberFormat + '|' + Named;
  for var Side := Low(TSheetSide) to High(TSheetSide) do
    if Borders[Side].Style = slNone then
      Result := Result + '|'
    else
      Result := Result + '|' + IntToStr(Ord(Borders[Side].Style)) + ',' + IntToStr(Borders[Side].Color);
end;

{ as Excel has it: the thicker one, of two alike the darker }
function IsStronger(const ABorder, AOther: TSheetBorder): Boolean;
const
  Ranks: array[TSheetBorderStyle] of Integer = (0, 5, 6, 7, 4, 3, 8, 2);

  function LightOf(AColor: Integer): Integer;
  begin
    Result := if AColor = NoColor then 0 else (AColor shr 16 and $FF) * 299 + (AColor shr 8 and $FF) * 587 + (AColor and $FF) * 114;
  end;

begin
  if ABorder.Style <> AOther.Style then
    Exit(Ranks[ABorder.Style] > Ranks[AOther.Style]);
  Result := LightOf(ABorder.Color) <= LightOf(AOther.Color);
end;

{ ---- places ---- }

class function TSheetArea.Make(ATop, ALeft, ABottom, ARight: Integer): TSheetArea;
begin
  Result.Top := Min(ATop, ABottom);
  Result.Left := Min(ALeft, ARight);
  Result.Bottom := Max(ATop, ABottom);
  Result.Right := Max(ALeft, ARight);
end;

class function TSheetArea.Cell(ARow, ACol: Integer): TSheetArea;
begin
  Result := Make(ARow, ACol, ARow, ACol);
end;

function TSheetArea.Contains(ARow, ACol: Integer): Boolean;
begin
  Result := (ARow >= Top) and (ARow <= Bottom) and (ACol >= Left) and (ACol <= Right);
end;

function TSheetArea.Meets(const AOther: TSheetArea): Boolean;
begin
  Result := (Top <= AOther.Bottom) and (AOther.Top <= Bottom) and (Left <= AOther.Right) and (AOther.Left <= Right);
end;

function TSheetArea.RowCount: Integer;
begin
  Result := Bottom - Top + 1;
end;

function TSheetArea.ColCount: Integer;
begin
  Result := Right - Left + 1;
end;

function TSheetArea.IsCell: Boolean;
begin
  Result := (Top = Bottom) and (Left = Right);
end;

function TSheetArea.Address: string;
begin
  Result := CellName(Top, Left);
  if not IsCell then
    Result := Result + ':' + CellName(Bottom, Right);
end;

function ColumnName(ACol: Integer): string;
begin
  Result := '';
  var Rest := ACol + 1;
  while Rest > 0 do
  begin
    Dec(Rest);
    Result := Chr(Ord('A') + Rest mod 26) + Result;
    Rest := Rest div 26;
  end;
end;

function ColumnOf(const AName: string): Integer;
begin
  Result := 0;
  if (AName = '') or (Length(AName) > 3) then
    Exit(-1);
  for var Letter in UpperCase(AName) do
  begin
    if (Letter < 'A') or (Letter > 'Z') then
      Exit(-1);
    Result := Result * 26 + Ord(Letter) - Ord('A') + 1;
  end;
  Dec(Result);
  if Result >= SheetColLimit then
    Result := -1;
end;

function CellName(ARow, ACol: Integer): string;
begin
  Result := ColumnName(ACol) + IntToStr(ARow + 1);
end;

function TryCell(const AText: string; out ARow, ACol: Integer): Boolean;
begin
  var Text := StringReplace(AText, '$', '', [rfReplaceAll]);
  var Split := 0;
  while (Split < Length(Text)) and CharInSet(Text[Split + 1], ['A'..'Z', 'a'..'z']) do
    Inc(Split);
  ACol := ColumnOf(Copy(Text, 1, Split));
  ARow := StrToIntDef(Copy(Text, Split + 1, MaxInt), 0) - 1;
  Result := (ACol >= 0) and (ARow >= 0) and (ARow < SheetRowLimit);
end;

procedure DatePartsOf(ASerial: Int64; out AYear, AMonth, ADay: Word);
begin
  if (ASerial = 0) or (ASerial = 60) then
  begin
    AYear := 1900;
    AMonth := if ASerial = 0 then 1 else 2;
    ADay := if ASerial = 0 then 0 else 29;
  end
  else
    DecodeDate(if ASerial < 60 then ASerial + 1 else ASerial, AYear, AMonth, ADay);
end;

function SerialOf(ADate: TDateTime): Double;
begin
  Result := ADate;
  if ADate < 61 then
    Result := Result - 1;
end;

function TryArea(const AText: string; out AArea: TSheetArea): Boolean;
var
  Row, Col, LastRow, LastCol: Integer;
begin
  var Colon := Pos(':', AText);
  if Colon = 0 then
  begin
    Result := TryCell(AText, Row, Col);
    AArea := TSheetArea.Cell(Row, Col);
    Exit;
  end;
  Result := TryCell(Copy(AText, 1, Colon - 1), Row, Col) and TryCell(Copy(AText, Colon + 1, MaxInt), LastRow, LastCol);
  AArea := TSheetArea.Make(Row, Col, LastRow, LastCol);
end;

{ ---- numbers ---- }

var
  { set at the first use: a package's units may be used before their initialization }
  PlainSettings: TFormatSettings;

function Plain: TFormatSettings; inline;
begin
  if PlainSettings.DecimalSeparator <> '.' then
    PlainSettings := TFormatSettings.Invariant;
  Result := PlainSettings;
end;

function TryPlainNumber(const AText: string; out AValue: Double): Boolean;
begin
  Result := TryStrToFloat(Trim(AText), AValue, Plain) and not IsNan(AValue) and not IsInfinite(AValue);
end;

procedure SplitNumber(AValue: Double; ACount: Integer; out ADigits: string; out AExponent: Integer);
begin
  ADigits := '';
  AExponent := 0;
  if AValue = 0 then
    Exit;
  { 1.23456789012345E+003 }
  var Text := FloatToStrF(Abs(AValue), ffExponent, EnsureRange(ACount, 1, 17), 3, Plain);
  var Mark := Pos('E', Text);
  ADigits := StringReplace(Copy(Text, 1, Mark - 1), '.', '', []);
  AExponent := StrToInt(StringReplace(Copy(Text, Mark + 1, MaxInt), '+', '', [])) + 1;
  var Count := Length(ADigits);
  while (Count > 0) and (ADigits[Count] = '0') do
    Dec(Count);
  SetLength(ADigits, Count);
end;

function PlainNumber(AValue: Double; ADigits: Integer): string;
var
  Digits: string;
  Exponent: Integer;
begin
  SplitNumber(AValue, ADigits, Digits, Exponent);
  if Digits = '' then
    Exit('0');
  if (Exponent > 21) or (Exponent < -8) then
  begin
    Result := Digits[1];
    if Length(Digits) > 1 then
      Result := Result + '.' + Copy(Digits, 2, MaxInt);
    Result := Result + 'E' + (if Exponent > 0 then '+' else '-') + Format('%.2d', [Abs(Exponent - 1)]);
  end
  else if Exponent <= 0 then
    Result := '0.' + StringOfChar('0', -Exponent) + Digits
  else if Exponent >= Length(Digits) then
    Result := Digits + StringOfChar('0', Exponent - Length(Digits))
  else
    Result := Copy(Digits, 1, Exponent) + '.' + Copy(Digits, Exponent + 1, MaxInt);
  if AValue < 0 then
    Result := '-' + Result;
end;

end.
