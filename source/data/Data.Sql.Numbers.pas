/// <summary>숫자 파라미터를 서버에 보낼 모양으로 바꾸는 순수 함수들 — 십진 글자의 정밀도·소수 자릿수, Double 의 가장 짧은
///   글자, Oracle NUMBER 의 바이트. 드라이버(<c>Data.Sql.*.Connection</c>)가 씁니다.</summary>
unit Data.Sql.Numbers;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>지수 없이 적은 십진수와 그 자릿수.</summary>
  /// <remarks>리터럴을 적었을 때와 같게 셉니다: <c>1234.5678</c> 은 정밀도 8·소수 4, <c>0.0001</c> 은 4·4, <c>0</c> 은 1·0.</remarks>
  TDecimalNumber = record
    /// <summary>부호와 숫자, 소수점은 언제나 <c>.</c> — 지수도 자리 구분 기호도 없습니다.</summary>
    Text: string;
    Precision: Integer;
    Scale: Integer;
  end;

/// <summary>숫자 글자(소수점 <c>.</c>, 지수 허용)를 지수 없는 십진수로 풉니다. 숫자가 아니거나 1000 자리를 넘게 늘어나면 False.</summary>
function TryParseDecimal(const AText: string; out ANumber: TDecimalNumber): Boolean;

/// <summary>다시 읽으면 같은 값이 되는 가장 짧은 글자(유효 숫자 15~17 자리). 0.7 은 <c>0.7</c> 입니다
///   (<c>0.69999999999999996</c> 이 아니라).</summary>
/// <remarks>유한한 수만 — NaN·무한대는 <see cref="IsFiniteNumber"/> 로 먼저 거릅니다.</remarks>
function ShortestDoubleText(const AValue: Double): string;

function IsFiniteNumber(const AValue: Double): Boolean;

/// <summary>Double 을 십진수로 보내도 같은 값인지: 15 자리 안에서 왕복되고 정밀도가 <paramref name="AMaxPrecision"/> 안이면 True.</summary>
function TryDoubleAsDecimal(const AValue: Double; AMaxPrecision: Integer; out ANumber: TDecimalNumber): Boolean;

/// <summary>숫자 글자를 Oracle NUMBER 의 바이트(SQLT_NUM: 지수 한 바이트와 100 진 숫자들)로 바꿉니다. 세션의 숫자 형식
///   (NLS_NUMERIC_CHARACTERS)을 거치지 않습니다.</summary>
/// <remarks>NUMBER 의 범위(1E-130 이상 1E126 미만)를 벗어나면 False. 유효 숫자는 100 진 20 자리까지이고 그 뒤는 반올림합니다.</remarks>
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
