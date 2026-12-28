{ Numbers as texts, correctly rounded: the Double or Single nearest to the decimal number (a half: the even one), and the shortest
  decimal that reads back as the same number. System's Val multiplies by a rounded power of ten and is one bit off now and then
  (a quarter of the texts beside a half of two Doubles), and so is the C library's strtod for exact halves.

  Reading: up to 15 digits by one exact multiplication or division (Clinger, How to Read Floating Point Numbers Accurately, 1990);
  else the product with a 128 bit power of five (Lemire, Number Parsing at a Gigabyte per Second, 2021, algorithm 1, after Eisel);
  what 19 digits do not decide is compared with the half between two numbers in whole numbers.
  Writing: Giulietti, The Schubfach way to render doubles, 2020.
  Written from the papers; no code of another library is in here. }
unit System.Internal.FloatText;

{$mode delphi}

interface

{ AWhole * 10^APower }
function ScaledToDouble(AWhole: UInt64; APower: Integer): Double;
function ScaledToSingle(AWhole: UInt64; APower: Integer): Single;

{ The number a text of ACount characters is, times 10^APower: spaces, a sign, digits with APoint among them, E and an exponent,
  as Val takes them; digits may be missing (. or E5 is 0). Beyond the range it is an infinity. Inf and Nan are numbers too.
  False: AText is no such number and AValue is 0 }
function TextToDouble(AText: PWideChar; ACount: NativeInt; APoint: WideChar; APower: Integer; out AValue: Double): Boolean;
function TextToSingle(AText: PWideChar; ACount: NativeInt; APoint: WideChar; APower: Integer; out AValue: Single): Boolean;

{ The fewest digits that read back as AValue, the nearest to it of those; |AValue| = Result * 10^APower, Result does not end in 0.
  AValue is neither 0 nor Nan nor an infinity }
function ShortestDecimal(const AValue: Double; out APower: Integer): UInt64; overload;
function ShortestDecimal(const AValue: Single; out APower: Integer): UInt64; overload;

{ ADigits significant digits (1 to 17) of what AValue is exactly, a half away from zero: |AValue| is about Result * 10^APower.
  AValue is neither 0 nor Nan nor an infinity }
function RoundedDecimal(const AValue: Double; ADigits: Integer; out APower: Integer): UInt64;

{ The one rule for showing a number: at most ADigits significant digits and at most ADecimals places after the point, whichever
  is fewer; |AValue| is shown as Result * 10^APower, 0 when nothing is left of it.
  Halves of the number as it is written (ShortestDecimal) go away from zero: 1.005 with two places is 1.01, though what is
  stored is 1.00499999999999989. Whoever asks for 15 digits or places, or more, gets the digits of what is stored, 17 at most.
  AIsSingle: AValue came from a Single, whose shortest decimal counts. AValue is neither Nan nor an infinity }
function ShownDecimal(const AValue: Double; AIsSingle: Boolean; ADigits, ADecimals: Integer; out APower: Integer): UInt64;

{ ShownDecimal as the texts of System's Str: -1.23E+004 with ADigits digits (two at least; the exponent has three digits, two
  for a Single), -12300.00 with ADecimals places. A number that is shown as zero has no sign; Nan, +Inf, -Inf.
  A fixed text too long for a ShortString is one with an exponent }
procedure ExponentText(const AValue: Double; AIsSingle: Boolean; ADigits: Integer; out AText: ShortString);
procedure FixedText(const AValue: Double; AIsSingle: Boolean; ADecimals: Integer; out AText: ShortString);

{ The Double that is shown as the Single is: 0.1 for Single(0.1), not 0.100000001490116 }
function ShownSingle(const AValue: Single): Double;

implementation

type
  TPowerOfFive = record
    High: UInt64;
    Low: UInt64;
  end;

{$i System.Internal.FloatText.Powers.inc}

type
  { how a Double or a Single is stored }
  TBinaryKind = record
    { the bits of the mantissa that are stored }
    FractionBits: Integer;
    { of the smallest normal number, 2^LowestExponent }
    LowestExponent: Integer;
    InfinityBits: UInt64;
    { the powers of ten with which a number may lie halfway between two }
    LowestTie: Integer;
    HighestTie: Integer;
  end;

  { a text's digits }
  TScannedNumber = record
    Negative: Boolean;
    { the first 19 digits from the first that is not 0, times 10^Power }
    Whole: UInt64;
    Power: Integer;
    { digits after those that are not all 0: the number lies above Whole * 10^Power, below (Whole + 1) * 10^Power }
    HasMore: Boolean;
    { from the first digit that is not 0 }
    Digits: PWideChar;
    DigitCount: NativeInt;
  end;

  { a whole number }
  TBigNumber = record
    Count: Integer;
    Limbs: array[0..159] of Cardinal;
  end;

const
  DoubleKind: TBinaryKind = (FractionBits: 52; LowestExponent: -1022; InfinityBits: UInt64($7FF0000000000000);
    LowestTie: -4; HighestTie: 23);
  SingleKind: TBinaryKind = (FractionBits: 23; LowestExponent: -126; InfinityBits: $7F800000; LowestTie: -17; HighestTie: 10);
  WHOLE_DIGITS = 19;
  { the digits that can matter: no half between two Doubles has more than 768 }
  DECIDING_DIGITS = 800;
  { more is an infinity or 0 whatever the digits are }
  FAR_POWER = 100000;
  EXACT_WHOLE = UInt64(1) shl 53;
  ExactPowers: array[0..22] of Double = (1E0, 1E1, 1E2, 1E3, 1E4, 1E5, 1E6, 1E7, 1E8, 1E9, 1E10, 1E11, 1E12, 1E13, 1E14,
    1E15, 1E16, 1E17, 1E18, 1E19, 1E20, 1E21, 1E22);

{ ---- whole numbers of any size ---- }

procedure Multiply(var ANumber: TBigNumber; AFactor, AAdd: Cardinal);
var
  Carry: UInt64;
  I: Integer;
begin
  Carry := AAdd;
  for I := 0 to ANumber.Count - 1 do
  begin
    Inc(Carry, UInt64(ANumber.Limbs[I]) * AFactor);
    ANumber.Limbs[I] := Cardinal(Carry);
    Carry := Carry shr 32;
  end;
  if Carry <> 0 then
  begin
    ANumber.Limbs[ANumber.Count] := Cardinal(Carry);
    Inc(ANumber.Count);
  end;
end;

procedure MultiplyByFives(var ANumber: TBigNumber; APower: Integer);
const
  FIVES = 13;
  FIVES_VALUE = 1220703125;
begin
  while APower >= FIVES do
  begin
    Multiply(ANumber, FIVES_VALUE, 0);
    Dec(APower, FIVES);
  end;
  while APower > 0 do
  begin
    Multiply(ANumber, 5, 0);
    Dec(APower);
  end;
end;

procedure ShiftLeft(var ANumber: TBigNumber; ABits: Integer);
var
  Whole, I: Integer;
begin
  if ABits and 31 <> 0 then
    Multiply(ANumber, Cardinal(1) shl (ABits and 31), 0);
  Whole := ABits shr 5;
  if (Whole = 0) or (ANumber.Count = 0) then
    Exit;
  for I := ANumber.Count - 1 downto 0 do
    ANumber.Limbs[I + Whole] := ANumber.Limbs[I];
  for I := 0 to Whole - 1 do
    ANumber.Limbs[I] := 0;
  Inc(ANumber.Count, Whole);
end;

function Compare(const ALeft, ARight: TBigNumber): Integer;
var
  I: Integer;
begin
  Result := ALeft.Count - ARight.Count;
  I := ALeft.Count - 1;
  while (Result = 0) and (I >= 0) do
  begin
    if ALeft.Limbs[I] <> ARight.Limbs[I] then
      if ALeft.Limbs[I] > ARight.Limbs[I] then
        Result := 1
      else
        Result := -1;
    Dec(I);
  end;
end;

{ ADigits * 10^APower against the half between the number ABits and the next one }
function CompareWithHalf(const ADigits: TBigNumber; APower: Integer; ABits: UInt64; const AKind: TBinaryKind): Integer;
var
  Left, Right: TBigNumber;
  Half: UInt64;
  Exponent, Twos: Integer;
begin
  Exponent := Integer(ABits shr AKind.FractionBits);
  Half := ABits and ((UInt64(1) shl AKind.FractionBits) - 1);
  if Exponent > 0 then
  begin
    Half := Half or (UInt64(1) shl AKind.FractionBits);
    Dec(Exponent);
  end;
  { the number is Half * 2^Exponent now }
  Exponent := Exponent + AKind.LowestExponent - AKind.FractionBits;
  Half := Half * 2 + 1;
  Left := ADigits;
  Right.Count := 1;
  Right.Limbs[0] := Cardinal(Half);
  if Half shr 32 <> 0 then
  begin
    Right.Limbs[1] := Cardinal(Half shr 32);
    Right.Count := 2;
  end;
  if APower >= 0 then
    MultiplyByFives(Left, APower)
  else
    MultiplyByFives(Right, -APower);
  Twos := APower - (Exponent - 1);
  if Twos >= 0 then
    ShiftLeft(Left, Twos)
  else
    ShiftLeft(Right, -Twos);
  Result := Compare(Left, Right);
end;

{ the number nearest to ADigits * 10^APower, starting from ABits, which is next to it }
function DecideExactly(const ADigits: TBigNumber; APower: Integer; ABits: UInt64; const AKind: TBinaryKind): UInt64;
var
  Side: Integer;
begin
  Result := ABits;
  while Result < AKind.InfinityBits do
  begin
    Side := CompareWithHalf(ADigits, APower, Result, AKind);
    if (Side < 0) or ((Side = 0) and not Odd(Result)) then
      Break;
    Inc(Result);
  end;
  while Result > 0 do
  begin
    Side := CompareWithHalf(ADigits, APower, Result - 1, AKind);
    if (Side > 0) or ((Side = 0) and not Odd(Result)) then
      Break;
    Dec(Result);
  end;
end;

{ ---- reading ---- }

{ floor(APower * log2(10)) }
function BinaryPower(APower: Integer): Integer; inline;
begin
  Result := SarLongint(217706 * APower, 16);
end;

{ the bits of the number nearest to AWhole * 10^APower. ASure False (never seen for a Double, Mushtak and Lemire, 2023, show
  that it cannot be): it may be off by one }
function Nearest(AWhole: UInt64; APower: Integer; const AKind: TBinaryKind; out ASure: Boolean): UInt64;
var
  Upper, Lower, Carried, Mantissa, Rest: UInt64;
  Zeros, Exponent, Shift, Top: Integer;
begin
  ASure := True;
  if (AWhole = 0) or (APower < LowestPower) then
    Exit(0);
  if APower > 308 then
    Exit(AKind.InfinityBits);
  Zeros := 63 - BsrQWord(AWhole);
  AWhole := AWhole shl Zeros;
  Lower := UMul64x64_128(AWhole, Powers[APower].High, Upper);
  { the bits below the mantissa and the one that rounds it: all set, the rest of the power may carry into them }
  Rest := (UInt64(1) shl (61 - AKind.FractionBits)) - 1;
  if Upper and Rest = Rest then
  begin
    UMul64x64_128(AWhole, Powers[APower].Low, Carried);
    Inc(Lower, Carried);
    if Lower < Carried then
      Inc(Upper);
    if (Lower = not UInt64(0)) and ((APower < -27) or (APower > 55)) then
      ASure := False;
  end;
  Top := Integer(Upper shr 63);
  Shift := 61 - AKind.FractionBits + Top;
  Mantissa := Upper shr Shift;
  Exponent := BinaryPower(APower) + 63 - Zeros + Top;

  if Exponent < AKind.LowestExponent then
  begin
    { subnormal: no halves here }
    Shift := AKind.LowestExponent - Exponent;
    if Shift >= 64 then
      Exit(0);
    Mantissa := Mantissa shr Shift;
    Exit((Mantissa + (Mantissa and 1)) shr 1);
  end;

  { a half exactly, above an even number: down }
  if (Lower <= 1) and (Mantissa and 3 = 1) and (APower >= AKind.LowestTie) and (APower <= AKind.HighestTie) and
    (Mantissa shl Shift = Upper) then
    Dec(Mantissa);
  Mantissa := (Mantissa + (Mantissa and 1)) shr 1;
  { the mantissa's highest bit adds one to the exponent }
  Result := (UInt64(Exponent - AKind.LowestExponent) shl AKind.FractionBits) + Mantissa;
  if Result > AKind.InfinityBits then
    Result := AKind.InfinityBits;
end;

{ apart, for its numbers of 640 bytes }
function DecideWhole(AWhole: UInt64; APower: Integer; ABits: UInt64; const AKind: TBinaryKind): UInt64; noinline;
var
  Digits: TBigNumber;
begin
  Digits.Count := 2;
  Digits.Limbs[0] := Cardinal(AWhole);
  Digits.Limbs[1] := Cardinal(AWhole shr 32);
  if Digits.Limbs[1] = 0 then
    Digits.Count := 1;
  Result := DecideExactly(Digits, APower, ABits, AKind);
end;

function NearestSurely(AWhole: UInt64; APower: Integer; const AKind: TBinaryKind): UInt64;
var
  Sure: Boolean;
begin
  Result := Nearest(AWhole, APower, AKind, Sure);
  if not Sure then
    Result := DecideWhole(AWhole, APower, Result, AKind);
end;

{ with all the digits of the text }
function DecideText(const ANumber: TScannedNumber; ABits: UInt64; const AKind: TBinaryKind): UInt64; noinline;
var
  Digits: TBigNumber;
  Next: PWideChar;
  Taken, Chunk, Scale: Cardinal;
  Power: Integer;
  Left: NativeInt;
begin
  Digits.Count := 0;
  Next := ANumber.Digits;
  Taken := 0;
  Chunk := 0;
  Scale := 1;
  Left := ANumber.DigitCount;
  while (Left > 0) and (Taken < DECIDING_DIGITS) do
  begin
    if (Next^ >= '0') and (Next^ <= '9') then
    begin
      Chunk := Chunk * 10 + Cardinal(Ord(Next^) - Ord('0'));
      Scale := Scale * 10;
      Inc(Taken);
      Dec(Left);
      if Scale = 1000000000 then
      begin
        Multiply(Digits, Scale, Chunk);
        Chunk := 0;
        Scale := 1;
      end;
    end;
    Inc(Next);
  end;
  if Scale > 1 then
    Multiply(Digits, Scale, Chunk);
  Power := ANumber.Power - (Integer(Taken) - WHOLE_DIGITS);
  { of the digits left out it only matters whether one is not 0 }
  while Left > 0 do
  begin
    if (Next^ >= '0') and (Next^ <= '9') then
    begin
      if Next^ <> '0' then
      begin
        Multiply(Digits, 10, 1);
        Dec(Power);
        Break;
      end;
      Dec(Left);
    end;
    Inc(Next);
  end;
  Result := DecideExactly(Digits, Power, ABits, AKind);
end;

function Scan(AText: PWideChar; ACount: NativeInt; APoint: WideChar; APower: Integer; out ANumber: TScannedNumber): Boolean;
var
  Last, Start: PWideChar;
  Digit: Cardinal;
  Whole: UInt64;
  Taken: Integer;
  Count, Behind: NativeInt;
  Exponent: Integer;
  HasPoint, IsBelow: Boolean;
begin
  Result := False;
  Last := AText + ACount;
  while (AText < Last) and (AText^ = ' ') do
    Inc(AText);
  ANumber.Negative := False;
  if (AText < Last) and ((AText^ = '-') or (AText^ = '+')) then
  begin
    ANumber.Negative := AText^ = '-';
    Inc(AText);
  end;
  if AText >= Last then
    Exit;

  Whole := 0;
  Taken := 0;
  Count := 0;
  { the digits after the point }
  Behind := 0;
  HasPoint := False;
  ANumber.HasMore := False;
  ANumber.Digits := AText;
  repeat
    Start := AText;
    while AText < Last do
    begin
      Digit := Cardinal(Ord(AText^) - Ord('0'));
      if Digit > 9 then
        Break;
      if Taken < WHOLE_DIGITS then
      begin
        if (Digit <> 0) or (Taken > 0) then
        begin
          if Taken = 0 then
            ANumber.Digits := AText;
          Whole := Whole * 10 + Digit;
          Inc(Taken);
          Inc(Count);
        end;
      end
      else
      begin
        Inc(Count);
        if Digit <> 0 then
          ANumber.HasMore := True;
      end;
      Inc(AText);
    end;
    if HasPoint then
      Behind := AText - Start;
    if HasPoint or (AText >= Last) or (AText^ <> APoint) then
      Break;
    HasPoint := True;
    Inc(AText);
  until False;

  Exponent := 0;
  if AText < Last then
  begin
    if (AText^ <> 'e') and (AText^ <> 'E') then
      Exit;
    Inc(AText);
    if AText >= Last then
      Exit;
    IsBelow := AText^ = '-';
    if IsBelow or (AText^ = '+') then
      Inc(AText);
    while AText < Last do
    begin
      Digit := Cardinal(Ord(AText^) - Ord('0'));
      if Digit > 9 then
        Exit;
      if Exponent < 100 * FAR_POWER then
        Exponent := Exponent * 10 + Integer(Digit);
      Inc(AText);
    end;
    if IsBelow then
      Exponent := -Exponent;
  end;

  ANumber.Whole := Whole;
  ANumber.DigitCount := Count;
  Behind := Exponent + NativeInt(APower) - Behind + (Count - Taken);
  if Behind > FAR_POWER then
    Behind := FAR_POWER
  else if Behind < -FAR_POWER then
    Behind := -FAR_POWER;
  ANumber.Power := Integer(Behind);
  Result := True;
end;

{ Inf, Nan and SNan, as Val knows them: a Double's bits }
function Special(AText: PWideChar; ACount: NativeInt; out ABits: UInt64): Boolean;
var
  IsNegative: Boolean;

  function Matches(const AWord: UnicodeString): Boolean;
  var
    I: Integer;
  begin
    Result := ACount = Length(AWord);
    for I := 1 to Length(AWord) do
      Result := Result and (Ord(AText[I - 1]) or $20 = Ord(AWord[I]));
  end;

begin
  while (ACount > 0) and (AText^ = ' ') do
  begin
    Inc(AText);
    Dec(ACount);
  end;
  IsNegative := False;
  if (ACount > 0) and ((AText^ = '-') or (AText^ = '+')) then
  begin
    IsNegative := AText^ = '-';
    Inc(AText);
    Dec(ACount);
  end;
  Result := True;
  if (ACount < 3) or (ACount > 4) then
    Result := False
  else if Matches('inf') then
    ABits := $7FF0000000000000
  else if Matches('nan') then
  begin
    { the one the processor makes }
    ABits := $7FF8000000000000;
    IsNegative := True;
  end
  else if Matches('snan') then
    ABits := $7FF4000000000000
  else
    Result := False;
  if not Result then
    ABits := 0
  else if IsNegative then
    ABits := ABits or (UInt64(1) shl 63);
end;

function NearestOf(const ANumber: TScannedNumber; const AKind: TBinaryKind): UInt64;
var
  IsSure: Boolean;
begin
  if not ANumber.HasMore then
    Exit(NearestSurely(ANumber.Whole, ANumber.Power, AKind));
  Result := Nearest(ANumber.Whole, ANumber.Power, AKind, IsSure);
  if not IsSure or (Nearest(ANumber.Whole + 1, ANumber.Power, AKind, IsSure) <> Result) or not IsSure then
    Result := DecideText(ANumber, Result, AKind);
end;

function ScaledToDouble(AWhole: UInt64; APower: Integer): Double;
var
  Bits: UInt64;
begin
  if (AWhole <= EXACT_WHOLE) and (APower >= -High(ExactPowers)) and (APower <= High(ExactPowers)) then
  begin
    Result := Int64(AWhole);
    if APower < 0 then
      Result := Result / ExactPowers[-APower]
    else
      Result := Result * ExactPowers[APower];
    Exit;
  end;
  Bits := NearestSurely(AWhole, APower, DoubleKind);
  Result := PDouble(@Bits)^;
end;

function ScaledToSingle(AWhole: UInt64; APower: Integer): Single;
var
  Bits: Cardinal;
begin
  Bits := Cardinal(NearestSurely(AWhole, APower, SingleKind));
  Result := PSingle(@Bits)^;
end;

function TextToDouble(AText: PWideChar; ACount: NativeInt; APoint: WideChar; APower: Integer; out AValue: Double): Boolean;
var
  Number: TScannedNumber;
  Bits: UInt64;
begin
  Result := Scan(AText, ACount, APoint, APower, Number);
  if not Result then
  begin
    Result := Special(AText, ACount, Bits);
    AValue := PDouble(@Bits)^;
  end
  else
  begin
    if Number.HasMore then
    begin
      Bits := NearestOf(Number, DoubleKind);
      AValue := PDouble(@Bits)^;
    end
    else
      AValue := ScaledToDouble(Number.Whole, Number.Power);
    if Number.Negative then
      AValue := -AValue;
  end;
end;

function TextToSingle(AText: PWideChar; ACount: NativeInt; APoint: WideChar; APower: Integer; out AValue: Single): Boolean;
var
  Number: TScannedNumber;
  Bits: Cardinal;
  SpecialBits: UInt64;
begin
  Result := Scan(AText, ACount, APoint, APower, Number);
  if not Result then
  begin
    { the sign, the exponent and the first bits of the fraction }
    Result := Special(AText, ACount, SpecialBits);
    Bits := Cardinal(SpecialBits shr 32) and $80000000 or Cardinal(SpecialBits shr 29) and $7FFFFFFF;
    AValue := PSingle(@Bits)^;
  end
  else
  begin
    Bits := Cardinal(NearestOf(Number, SingleKind));
    if Number.Negative then
      Bits := Bits or $80000000;
    AValue := PSingle(@Bits)^;
  end;
end;

{ ---- writing ---- }

{ APower's product with AFactor, 2^-128 of it; its last bit is set when anything was cut off }
function RoundedToOdd(const APower: TPowerOfFive; AFactor: UInt64): UInt64; inline;
var
  LowHigh, Middle: UInt64;
begin
  UMul64x64_128(APower.Low, AFactor, LowHigh);
  Middle := UMul64x64_128(APower.High, AFactor, Result);
  Inc(Middle, LowHigh);
  if Middle < LowHigh then
    Inc(Result);
  if Middle > 1 then
    Result := Result or 1;
end;

{ AMantissa * 2^AExponent against the half between AWhole and AWhole + 1, times 10^-APower }
function CompareWithDecimalHalf(AMantissa: UInt64; AExponent: Integer; AWhole: UInt64; APower: Integer): Integer; noinline;
var
  Left, Right: TBigNumber;

  procedure Assign(var ANumber: TBigNumber; AValue: UInt64);
  begin
    ANumber.Limbs[0] := Cardinal(AValue);
    ANumber.Limbs[1] := Cardinal(AValue shr 32);
    ANumber.Count := 1 + Ord(AValue shr 32 <> 0);
  end;

begin
  Assign(Left, AMantissa);
  Assign(Right, 2 * AWhole + 1);
  if APower >= 0 then
    MultiplyByFives(Left, APower)
  else
    MultiplyByFives(Right, -APower);
  Inc(AExponent, APower + 1);
  if AExponent >= 0 then
    ShiftLeft(Left, AExponent)
  else
    ShiftLeft(Right, -AExponent);
  Result := Compare(Left, Right);
end;

function RoundedDecimal(const AValue: Double; ADigits: Integer; out APower: Integer): UInt64;
const
  Tens: array[1..17] of UInt64 = (10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000,
    100000000000, 1000000000000, 10000000000000, 100000000000000, 1000000000000000, 10000000000000000, 100000000000000000);
var
  Bits, Mantissa, Aligned, Upper, Middle, Carried, Half, Rest: UInt64;
  Exponent, Highest, Zeros, Shift, Power: Integer;
  IsUp: Boolean;
begin
  Bits := PUInt64(@AValue)^ and $7FFFFFFFFFFFFFFF;
  Exponent := Integer(Bits shr 52);
  Mantissa := Bits and ((UInt64(1) shl 52) - 1);
  if Exponent > 0 then
  begin
    Mantissa := Mantissa or (UInt64(1) shl 52);
    Dec(Exponent);
  end;
  { the number is Mantissa * 2^Exponent, its highest bit 2^Highest }
  Dec(Exponent, 1074);
  Zeros := 63 - BsrQWord(Mantissa);
  Aligned := Mantissa shl Zeros;
  Highest := Exponent - Zeros + 63;

  { floor(Highest * log10(2)): the decimal place of the first digit or the one below it }
  Power := ADigits - 1 - SarLongint(Highest * 1262611, 22);
  repeat
    { the number times 10^Power, 192 bits of it }
    Middle := UMul64x64_128(Aligned, Powers[Power].High, Upper);
    UMul64x64_128(Aligned, Powers[Power].Low, Carried);
    Inc(Middle, Carried);
    if Middle < Carried then
      Inc(Upper);
    Shift := 62 - Highest - BinaryPower(Power);
    Result := Upper shr Shift;
    if Result < Tens[ADigits] then
      Break;
    Dec(Power);
  until False;

  Rest := Upper and ((UInt64(1) shl Shift) - 1);
  Half := UInt64(1) shl (Shift - 1);
  { the power is off by less than one in its last bit, the product by less than one in Middle }
  if ((Rest = Half) and (Middle <= 1)) or ((Rest = Half - 1) and (Middle >= not UInt64(1))) then
    IsUp := CompareWithDecimalHalf(Mantissa, Exponent, Result, Power) >= 0
  else
    IsUp := Rest >= Half;
  if IsUp then
  begin
    Inc(Result);
    if Result = Tens[ADigits] then
    begin
      Result := Result div 10;
      Dec(Power);
    end;
  end;
  APower := -Power;
end;

{ ABits: of a number above 0 }
function Shortest(ABits: UInt64; const AKind: TBinaryKind; out APower: Integer): UInt64;
var
  Mantissa, Lower, Upper, Middle, Whole, Tens: UInt64;
  Exponent, Shift, Closer: Integer;
  Scale: TPowerOfFive;
  IsUnderIn, IsOverIn: Boolean;
  OddOne: Cardinal;
begin
  Exponent := Integer(ABits shr AKind.FractionBits);
  Mantissa := ABits and ((UInt64(1) shl AKind.FractionBits) - 1);
  Closer := 0;
  if Exponent > 0 then
  begin
    { a power of two: the number below is half as far away }
    if (Mantissa = 0) and (Exponent > 1) then
      Closer := 1;
    Mantissa := Mantissa or (UInt64(1) shl AKind.FractionBits);
    Dec(Exponent);
  end;
  { the number is Mantissa * 2^Exponent now }
  Exponent := Exponent + AKind.LowestExponent - AKind.FractionBits;

  { floor(log10(2^Exponent)), or of three quarters of it }
  APower := SarLongint(Exponent * 1262611 - Closer * 524031, 22);
  Shift := Exponent + BinaryPower(-APower) + 1;
  { 10^-APower from above }
  Scale := Powers[-APower];
  if (-APower < -27) or (-APower > 55) then
  begin
    Inc(Scale.Low);
    if Scale.Low = 0 then
      Inc(Scale.High);
  end;
  { four times the number and the ends of what is read as it }
  Middle := RoundedToOdd(Scale, (4 * Mantissa) shl Shift);
  Lower := RoundedToOdd(Scale, (4 * Mantissa - 2 + UInt64(Closer)) shl Shift);
  Upper := RoundedToOdd(Scale, (4 * Mantissa + 2) shl Shift);
  { the ends themselves are read as the even number }
  OddOne := Cardinal(Mantissa and 1);
  Inc(Lower, OddOne);
  Dec(Upper, OddOne);

  Whole := Middle shr 2;
  if Whole >= 10 then
  begin
    Tens := Whole div 10;
    IsUnderIn := Lower <= 40 * Tens;
    IsOverIn := 40 * Tens + 40 <= Upper;
    if IsUnderIn <> IsOverIn then
    begin
      Inc(APower);
      Result := Tens;
      if IsOverIn then
        Inc(Result);
      while Result mod 10 = 0 do
      begin
        Result := Result div 10;
        Inc(APower);
      end;
      Exit;
    end;
  end;
  Result := Whole;
  IsUnderIn := Lower <= 4 * Whole;
  IsOverIn := 4 * Whole + 4 <= Upper;
  if IsUnderIn <> IsOverIn then
  begin
    if IsOverIn then
      Inc(Result);
  end
  else if (Middle > 4 * Whole + 2) or ((Middle = 4 * Whole + 2) and Odd(Whole)) then
    Inc(Result);
  while Result mod 10 = 0 do
  begin
    Result := Result div 10;
    Inc(APower);
  end;
end;

function ShortestDecimal(const AValue: Double; out APower: Integer): UInt64;
begin
  Result := Shortest(PUInt64(@AValue)^ and $7FFFFFFFFFFFFFFF, DoubleKind, APower);
end;

function ShortestDecimal(const AValue: Single; out APower: Integer): UInt64;
begin
  Result := Shortest(PCardinal(@AValue)^ and $7FFFFFFF, SingleKind, APower);
end;

{ ---- showing ---- }

const
  { from so many digits on, those of what is stored are shown }
  EXACT_DIGITS = 15;
  MOST_DIGITS = 17;
  TensUpTo: array[0..MOST_DIGITS] of UInt64 = (1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000,
    10000000000, 100000000000, 1000000000000, 10000000000000, 100000000000000, 1000000000000000, 10000000000000000,
    100000000000000000);

function CountDigits(AWhole: UInt64): Integer; inline;
begin
  { 1233 / 4096 is log10(2) }
  Result := ((BsrQWord(AWhole) + 1) * 1233) shr 12;
  if AWhole >= TensUpTo[Result] then
    Inc(Result);
end;

function ShownDecimal(const AValue: Double; AIsSingle: Boolean; ADigits, ADecimals: Integer; out APower: Integer): UInt64;
var
  Magnitude: Double;
  Count, Kept, Dropped: Integer;
  IsExact: Boolean;
begin
  APower := 0;
  Magnitude := Abs(AValue);
  if Magnitude = 0 then
    Exit(0);
  { most amounts are whole numbers, and those are their own digits }
  if (Magnitude <= 16777216.0) and (Trunc(Magnitude) = Magnitude) then
    Result := UInt64(Trunc(Magnitude))
  else if AIsSingle then
    Result := ShortestDecimal(Single(Magnitude), APower)
  else
    Result := ShortestDecimal(Magnitude, APower);

  Count := CountDigits(Result);
  Kept := Count + APower + ADecimals;
  IsExact := ADecimals >= EXACT_DIGITS;
  if Kept > ADigits then
  begin
    Kept := ADigits;
    IsExact := ADigits >= EXACT_DIGITS;
  end;

  if IsExact and (Kept > 0) then
  begin
    if Kept > MOST_DIGITS then
      Kept := MOST_DIGITS;
    Result := RoundedDecimal(Magnitude, Kept, APower);
    { 1E-6 is stored as 9.99999999999999955E-7: the first digit is a place lower than that of the shortest text }
    if (APower < -ADecimals) and (Kept > 1) then
      Result := RoundedDecimal(Magnitude, Kept - 1, APower);
  end
  else if Kept < 0 then
    Result := 0
  else if Kept < Count then
  begin
    Dropped := Count - Kept;
    Result := (Result + 5 * TensUpTo[Dropped - 1]) div TensUpTo[Dropped];
    Inc(APower, Dropped);
  end;
  if Result = 0 then
    APower := 0;
end;

function ShownSingle(const AValue: Single): Double;
var
  Bits: Cardinal;
  Power: Integer;
  Whole: UInt64;
begin
  Bits := PCardinal(@AValue)^ and $7FFFFFFF;
  if (Bits = 0) or (Bits >= $7F800000) then
    Exit(AValue);
  Whole := ShortestDecimal(Single(Abs(AValue)), Power);
  Result := ScaledToDouble(Whole, Power);
  if AValue < 0 then
    Result := -Result;
end;

{ Nan and the infinities }
function SpecialText(const AValue: Double; out AText: ShortString): Boolean;
var
  Bits: UInt64;
begin
  Bits := PUInt64(@AValue)^;
  Result := Bits and $7FF0000000000000 = $7FF0000000000000;
  if not Result then
    Exit;
  if Bits and $000FFFFFFFFFFFFF <> 0 then
    AText := 'Nan'
  else if Bits shr 63 <> 0 then
    AText := '-Inf'
  else
    AText := '+Inf';
end;

{ ACount digits of AWhole, the last one at APlace }
procedure PutDigits(var AText: ShortString; APlace: Integer; AWhole: UInt64; ACount: Integer); inline;
var
  Rest: UInt64;
begin
  while ACount > 0 do
  begin
    Rest := AWhole div 10;
    AText[APlace] := AnsiChar(Ord('0') + Integer(AWhole - Rest * 10));
    AWhole := Rest;
    Dec(APlace);
    Dec(ACount);
  end;
end;

procedure ExponentText(const AValue: Double; AIsSingle: Boolean; ADigits: Integer; out AText: ShortString);
var
  Whole: UInt64;
  Power, Count, Place, ExponentDigits: Integer;
begin
  if SpecialText(AValue, AText) then
    Exit;
  if ADigits < 2 then
    ADigits := 2
  else if ADigits > MOST_DIGITS then
    ADigits := MOST_DIGITS;
  Whole := ShownDecimal(AValue, AIsSingle, ADigits, MaxInt div 2, Power);
  if Whole <> 0 then
  begin
    Count := CountDigits(Whole);
    { one digit more when all of them were nines }
    if Count > ADigits then
    begin
      Whole := Whole div 10;
      Inc(Power);
    end
    else
    begin
      Whole := Whole * TensUpTo[ADigits - Count];
      Dec(Power, ADigits - Count);
    end;
    Inc(Power, ADigits - 1);
  end;

  Place := 0;
  if (Whole <> 0) and (AValue < 0) then
  begin
    AText[1] := '-';
    Place := 1;
  end;
  PutDigits(AText, Place + 1 + ADigits, Whole, ADigits - 1);
  AText[Place + 1] := AnsiChar(Ord('0') + Integer(Whole div TensUpTo[ADigits - 1]));
  AText[Place + 2] := '.';
  Inc(Place, ADigits + 2);
  AText[Place] := 'E';
  Inc(Place);
  if Power < 0 then
  begin
    AText[Place] := '-';
    Power := -Power;
  end
  else
    AText[Place] := '+';
  if AIsSingle then
    ExponentDigits := 2
  else
    ExponentDigits := 3;
  Inc(Place, ExponentDigits);
  PutDigits(AText, Place, Power, ExponentDigits);
  AText[0] := AnsiChar(Place);
end;

procedure FixedText(const AValue: Double; AIsSingle: Boolean; ADecimals: Integer; out AText: ShortString);
var
  Whole, Upper: UInt64;
  Power, Count, Before, Zeros, Place, I: Integer;
begin
  if SpecialText(AValue, AText) then
    Exit;
  if ADecimals < 0 then
    ADecimals := 0;
  Whole := ShownDecimal(AValue, AIsSingle, MaxInt div 2, ADecimals, Power);
  if Whole = 0 then
    Count := 1
  else
    Count := CountDigits(Whole);
  Before := Count + Power;
  if Before < 1 then
    Before := 1;
  if Before + ADecimals + 2 > High(AText) then
  begin
    ExponentText(AValue, AIsSingle, 2, AText);
    Exit;
  end;

  Place := 0;
  if (Whole <> 0) and (AValue < 0) then
  begin
    AText[1] := '-';
    Place := 1;
  end;
  if Power >= 0 then
  begin
    { a whole number, and zeros }
    PutDigits(AText, Place + Count, Whole, Count);
    for I := Place + Count + 1 to Place + Before do
      AText[I] := '0';
    Zeros := ADecimals;
  end
  else
  begin
    { the digits of the fraction, those before the point }
    if -Power <= MOST_DIGITS then
      Upper := Whole div TensUpTo[-Power]
    else
      Upper := 0;
    PutDigits(AText, Place + Before, Upper, Before);
    Zeros := ADecimals + Power;
    if -Power <= MOST_DIGITS then
      PutDigits(AText, Place + Before + 1 - Power, Whole - Upper * TensUpTo[-Power], -Power)
    else
      PutDigits(AText, Place + Before + 1 - Power, Whole, -Power);
  end;
  Inc(Place, Before);
  if ADecimals > 0 then
  begin
    AText[Place + 1] := '.';
    Inc(Place, ADecimals + 1);
    for I := Place - Zeros + 1 to Place do
      AText[I] := '0';
  end;
  AText[0] := AnsiChar(Place);
end;

end.
