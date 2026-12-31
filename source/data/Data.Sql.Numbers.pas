/// <summary>Pure functions that change numeric parameters into the shape to send to the server — precision and
///   decimal places of decimal text, the shortest text of a Double, the bytes of an Oracle NUMBER. Used by the
///   drivers (<c>Data.Sql.*.Connection</c>).</summary>
unit Data.Sql.Numbers;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>A decimal number written without an exponent, and its digit counts.</summary>
  /// <remarks>Counted the same as when written as a literal: <c>1234.5678</c> has precision 8 and scale 4,
  /// <c>0.0001</c> 4 and 4, <c>0</c> 1 and 0.</remarks>
  TDecimalNumber = record
    /// <summary>Sign and digits, the decimal point always <c>.</c> — no exponent and no digit group
/// separators.</summary>
    Text: string;
    Precision: Integer;
    Scale: Integer;
  end;

/// <summary>Turns numeric text (decimal point <c>.</c>, exponent allowed) into a decimal number without an
/// exponent. False if not a number or it would grow beyond 1000 digits.</summary>
function TryParseDecimal(const AText: string; out ANumber: TDecimalNumber): Boolean;

/// <summary>The shortest text that reads back as the same value (15 to 17 significant digits). 0.7 is
/// <c>0.7</c>
///   (not <c>0.69999999999999996</c>).</summary>
/// <remarks>Finite numbers only — filter NaN and infinity first with <see cref="IsFiniteNumber"/>.</remarks>
function ShortestDoubleText(const AValue: Double): string;

function IsFiniteNumber(const AValue: Double): Boolean;

/// <summary>Whether sending a Double as a decimal keeps the same value: True if it round-trips within 15 digits
/// and the precision is within <paramref name="AMaxPrecision"/>.</summary>
function TryDoubleAsDecimal(const AValue: Double; AMaxPrecision: Integer; out ANumber: TDecimalNumber): Boolean;

/// <summary>Converts numeric text into the bytes of an Oracle NUMBER (SQLT_NUM: one exponent byte and base-100
///   digits). Does not go through the session's numeric format (NLS_NUMERIC_CHARACTERS).</summary>
/// <remarks>False if outside the range of NUMBER (1E-130 or more, below 1E126). Significant digits go up to 20
/// base-100 digits, and what follows is rounded.</remarks>
function TryEncodeOracleNumber(const AText: string; out ABytes: TBytes): Boolean;

implementation

const
  { the longest plain text an exponent may unfold into }
  MaxPlainDigits = 1000;

{ the parts of a number text: the significant digits (no zeros at either end) and the power of ten of the point before
  the first digit: 0.0012 = 0.12 * 10^-2 -> '12', -2 }
function SplitNumber(const AText: string; out ANegative: Boolean; out ADigits: string; out APointPower: Integer;
  out AWrittenScale: Integer): Boolean;
begin
  Result := False;
  ANegative := False;
  ADigits := '';
  APointPower := 0;
  AWrittenScale := 0;
  var Position := 1;
  var Size := Length(AText);
  if (Position <= Size) and CharInSet(AText[Position], ['-', '+']) then
  begin
    ANegative := AText[Position] = '-';
    Inc(Position);
  end;

  var SeenDigit := False;
  var SeenPoint := False;
  while Position <= Size do
  begin
    var Letter := AText[Position];
    if CharInSet(Letter, ['0'..'9']) then
    begin
      SeenDigit := True;
      if SeenPoint then
        Inc(AWrittenScale)
      else
      if (ADigits <> '') or (Letter <> '0') then
        Inc(APointPower);

      if (ADigits <> '') or (Letter <> '0') then
        ADigits := ADigits + Letter
      else
      if SeenPoint then
        Dec(APointPower);
    end
    else
    if (Letter = '.') and not SeenPoint then
      SeenPoint := True
    else
      Break;
    Inc(Position);
  end;

  if not SeenDigit then
    Exit;

  if Position <= Size then
  begin
    var Exponent: Integer;
    if not CharInSet(AText[Position], ['e', 'E']) or
      not TryStrToInt(Copy(AText, Position + 1, MaxInt).TrimLeft(['+']), Exponent) or (Abs(Exponent) > 100000) then
      Exit;
    Inc(APointPower, Exponent);
    AWrittenScale := AWrittenScale - Exponent;
    if AWrittenScale < 0 then
      AWrittenScale := 0;
  end;

  ADigits := ADigits.TrimRight(['0']);
  if ADigits = '' then
  begin
    APointPower := 0;
    ANegative := False;
  end;
  Result := True;
end;

function TryParseDecimal(const AText: string; out ANumber: TDecimalNumber): Boolean;
begin
  ANumber := Default(TDecimalNumber);
  var Negative: Boolean;
  var Digits: string;
  var PointPower, WrittenScale: Integer;
  if not SplitNumber(AText, Negative, Digits, PointPower, WrittenScale) or
    (Abs(PointPower) > MaxPlainDigits) or (WrittenScale > MaxPlainDigits) then
    Exit(False);

  { the digits before the point and after it; zeros written at the end of a fraction (5.00) stay, as in a literal }
  var Whole := '';
  var Fraction := '';
  if PointPower <= 0 then
    Fraction := StringOfChar('0', -PointPower) + Digits
  else
  if PointPower >= Length(Digits) then
    Whole := Digits + StringOfChar('0', PointPower - Length(Digits))
  else
  begin
    Whole := Copy(Digits, 1, PointPower);
    Fraction := Copy(Digits, PointPower + 1, MaxInt);
  end;
  if Length(Fraction) < WrittenScale then
    Fraction := Fraction + StringOfChar('0', WrittenScale - Length(Fraction));

  ANumber.Precision := Length(Whole) + Length(Fraction);
  ANumber.Scale := Length(Fraction);
  if ANumber.Precision = 0 then
    ANumber.Precision := 1;
  if Whole = '' then
    Whole := '0';
  ANumber.Text := Whole;
  if Fraction <> '' then
    ANumber.Text := ANumber.Text + '.' + Fraction;
  if Negative then
    ANumber.Text := '-' + ANumber.Text;
  Result := True;
end;

function IsFiniteNumber(const AValue: Double): Boolean;
const
  ExponentBits = $7FF0000000000000;
begin
  Result := (PInt64(@AValue)^ and ExponentBits) <> ExponentBits;
end;

{ AValue in ADigits significant digits; whether reading it gives AValue again }
function RoundTrips(const AValue: Double; ADigits: Integer; out AText: string): Boolean;
begin
  AText := FloatToStrF(AValue, ffGeneral, ADigits, 0, TFormatSettings.Invariant);
  var Back: Double;
  Result := TryStrToFloat(AText, Back, TFormatSettings.Invariant) and (Back = AValue);
end;

function ShortestDoubleText(const AValue: Double): string;
begin
  for var I := 15 to 16 do
    if RoundTrips(AValue, I, Result) then
      Exit;
  RoundTrips(AValue, 17, Result);
end;

function TryDoubleAsDecimal(const AValue: Double; AMaxPrecision: Integer; out ANumber: TDecimalNumber): Boolean;
begin
  var Text: string;
  Result := IsFiniteNumber(AValue) and RoundTrips(AValue, 15, Text) and TryParseDecimal(Text, ANumber) and
    (ANumber.Precision <= AMaxPrecision);
end;

function TryEncodeOracleNumber(const AText: string; out ABytes: TBytes): Boolean;
const
  MaxPairs = 20;
begin
  ABytes := nil;
  var Negative: Boolean;
  var Digits: string;
  var PointPower, WrittenScale: Integer;
  if not SplitNumber(AText, Negative, Digits, PointPower, WrittenScale) then
    Exit(False);
  if Digits = '' then
  begin
    ABytes := [$80];
    Exit(True);
  end;

  { base 100: the point must stand between two pairs }
  if Odd(PointPower) then
  begin
    Digits := '0' + Digits;
    Inc(PointPower);
  end;
  if Odd(Length(Digits)) then
    Digits := Digits + '0';

  var Pairs: TArray<Integer>;
  SetLength(Pairs, Length(Digits) div 2);
  for var I := 0 to High(Pairs) do
    Pairs[I] := (Ord(Digits[I * 2 + 1]) - Ord('0')) * 10 + Ord(Digits[I * 2 + 2]) - Ord('0');

  if Length(Pairs) > MaxPairs then
  begin
    var RoundUp := Pairs[MaxPairs] >= 50;
    SetLength(Pairs, MaxPairs);
    var Last := MaxPairs - 1;
    while RoundUp do
    begin
      if Last < 0 then
      begin
        Pairs := [1];
        Inc(PointPower, 2);
        Break;
      end;
      Inc(Pairs[Last]);
      RoundUp := Pairs[Last] = 100;
      if RoundUp then
        Pairs[Last] := 0;
      Dec(Last);
    end;
    while Pairs[High(Pairs)] = 0 do
      SetLength(Pairs, Length(Pairs) - 1);
  end;

  { the exponent of the first pair, -65..62 }
  var Exponent := PointPower div 2 - 1;
  if (Exponent < -65) or (Exponent > 62) then
    Exit(False);

  SetLength(ABytes, Length(Pairs) + 1);
  if Negative then
  begin
    ABytes[0] := Byte(62 - Exponent);
    for var I := 0 to High(Pairs) do
      ABytes[I + 1] := Byte(101 - Pairs[I]);
    { a negative number ends with 102, except one that already fills the 21 bytes }
    if Length(Pairs) < MaxPairs then
      ABytes := ABytes + [102];
  end
  else
  begin
    ABytes[0] := Byte(193 + Exponent);
    for var I := 0 to High(Pairs) do
      ABytes[I + 1] := Byte(Pairs[I] + 1);
  end;
  Result := True;
end;

end.
