Class Function TFLOATHELPER.IsNan(const AValue: FLOATTYPE): Boolean; overload; inline; static;

begin
  Result:=TFloatRec(AValue).SpecialType=fsNan;
end;

Class Function TFLOATHELPER.IsInfinity(const AValue: FLOATTYPE): Boolean; overload; inline; static;

begin
  Result:=TFloatRec(AValue).SpecialType in [fsInf,fsNinf];
end;

Class Function TFLOATHELPER.IsNegativeInfinity(const AValue: FLOATTYPE): Boolean; overload; inline; static;

begin
  Result:=TFloatRec(AValue).SpecialType=fsNinf;
end;

Class Function TFLOATHELPER.IsPositiveInfinity(const AValue: FLOATTYPE): Boolean; overload; inline; static;

begin
  Result:=TFloatRec(AValue).SpecialType=fsInf;
end;

Class Function TFLOATHELPER.Parse(const AString: string): FLOATTYPE; overload; inline; static;

begin
  Result:=Parse(AString,DefaultFormatSettings);
end;

Class Function TFLOATHELPER.Parse(const AString: string; const AFormatSettings: TFormatSettings): FLOATTYPE; overload; inline; static;

begin
  if not TryStrToFloat(AString,Result,AFormatSettings) then
    raise EConvertError.CreateFmt(SInvalidFloat,[AString]);
end;

Class Function TFLOATHELPER.Size: Integer; inline; static;

begin
  Result:=SizeOf(FLOATTYPE);
end;

Class Function TFLOATHELPER.ToString(const AValue: FLOATTYPE): string; overload; inline; static;

begin
  Result:=RoundTripText(AValue,DefaultFormatSettings);
end;

Class Function TFLOATHELPER.ToString(const AValue: FLOATTYPE; const AFormatSettings: TFormatSettings): string; overload; inline; static;

begin
  Result:=RoundTripText(AValue,AFormatSettings);
end;

Class Function TFLOATHELPER.ToString(const AValue: FLOATTYPE; const AFormat: TFloatFormat; const APrecision, ADigits: Integer): string; overload; inline; static;

begin
  Result:=FloatToStrF(AValue,AFormat,APrecision,ADigits,DefaultFormatSettings);
end;

Class Function TFLOATHELPER.ToString(const AValue: FLOATTYPE; const AFormat: TFloatFormat; const APrecision, ADigits: Integer;  const AFormatSettings: TFormatSettings): string;
overload; inline; static;

begin
  Result:=FloatToStrF(AValue,AFormat,APrecision,ADigits,AFormatSettings);
end;

Class Function TFLOATHELPER.TryParse(const AString: string; out AValue: FLOATTYPE): Boolean; overload; inline; static;

begin
  Result:=TryStrToFloat(AString,AValue,DefaultFormatSettings);
end;

Class Function TFLOATHELPER.TryParse(const AString: string; out AValue: FLOATTYPE; const AFormatSettings: TFormatSettings): Boolean; overload; inline;
static;

begin
  Result:=TryStrToFloat(AString,AValue,AFormatSettings);
end;


Function TFLOATHELPER.GetB(AIndex: Cardinal): Byte;

begin
  if (AIndex>=SizeOf(FLOATTYPE)) then
    system.Error(reRangeError);
  Result:=PByte(@Self)[AIndex];
end;

Function TFLOATHELPER.GetW(AIndex: Cardinal): Word;

begin
  if (AIndex>=(SizeOf(FLOATTYPE) div SizeOf(Word))) then
    system.Error(reRangeError);
  Result:=PWord(@Self)[AIndex];
end;

Function TFLOATHELPER.GetE: QWord; inline;

begin
  Result:=TFloatRec(Self).Exp;
end;

Function TFLOATHELPER.GetF: QWord; inline;

begin
  Result:=TFloatRec(Self).Frac;
end;

Function TFLOATHELPER.GetS: Boolean; inline;

begin
  Result:=TFloatRec(Self).Sign;
end;

procedure TFLOATHELPER.SetB(AIndex: Cardinal; const AValue: Byte);

begin
  if (AIndex>=SizeOf(FLOATTYPE)) then
    system.Error(reRangeError);
  PByte(@Self)[AIndex]:=AValue;
end;

procedure TFLOATHELPER.SetW(AIndex: Cardinal; const AValue: Word);

begin
  if (AIndex>=(SizeOf(FLOATTYPE) div SizeOf(Word))) then
    system.Error(reRangeError);
  PWord(@Self)[AIndex]:=AValue;
end;

procedure TFLOATHELPER.SetE(AValue: QWord);

begin
  TFloatRec(Self).Exp:=AValue;
end;

procedure TFLOATHELPER.SetF(AValue: QWord);

begin
  TFloatRec(Self).Frac:=AValue;
end;

procedure TFLOATHELPER.SetS(AValue: Boolean);

begin
  TFloatRec(Self).Sign:=AValue;
end;


Procedure TFLOATHELPER.BuildUp(const ASignFlag: Boolean; const AMantissa: QWord; const AExponent: Integer);

begin
  TFloatRec(Self).BuildUp(ASignFlag, AMantissa, AExponent);
end;

Function TFLOATHELPER.Exponent: Integer;

begin
  Result:=TFloatRec(Self).Exponent;
end;

{ the significand with its leading bit, as Delphi: 6.5 = 1.625 * 2^2 (TFloatRec.Fraction is the bits after it) }
Function TFLOATHELPER.Fraction: Extended;

var
  LExp, LFrac, LMaxExp: QWord;
  LScale: Extended;

begin
  LExp:=Self.Exp;
  LFrac:=Self.Frac;
  case SizeOf(Self) of
    4: begin LMaxExp:=$FF; LScale:=8388608.0; end;
    8: begin LMaxExp:=$7FF; LScale:=4503599627370496.0; end;
  else
    LMaxExp:=$7FFF;
    LScale:=9223372036854775808.0;
  end;

  if LExp=LMaxExp then
    begin
    if (LFrac=0) or ((SizeOf(Self)>8) and (LFrac=QWord($8000000000000000))) then
      Result:=Extended.PositiveInfinity
    else
      Result:=Extended.NaN;
    end
  else if (LExp=0) or (SizeOf(Self)>8) then
    Result:=LFrac/LScale
  else
    Result:=1.0+LFrac/LScale;
end;

Function TFLOATHELPER.IsInfinity: Boolean; overload; inline;

begin
  Result:=TFloatRec(Self).SpecialType in [fsInf,fsNinf];
end;

Function TFLOATHELPER.IsNan: Boolean; overload; inline;

begin
  Result:=TFloatRec(Self).SpecialType=fsNan;
end;

Function TFLOATHELPER.IsNegativeInfinity: Boolean; overload; inline;

begin
  Result:=TFloatRec(Self).SpecialType=fsNinf;
end;

Function TFLOATHELPER.IsPositiveInfinity: Boolean; overload; inline;

begin
  Result:=TFloatRec(Self).SpecialType=fsInf;
end;

Function TFLOATHELPER.Mantissa: QWord;

begin
  Result:=TFLoatRec(Self).Mantissa(True);
end;

Function TFLOATHELPER.SpecialType: TFloatSpecial;

begin
  Result:=TFLoatRec(Self).SpecialType;
end;

Function TFLOATHELPER.ToString(const AFormat: TFloatFormat; const APrecision, ADigits: Integer): string; overload; inline;

begin
  Result:=FloatToStrF(Self,AFormat,APrecision,ADigits,DefaultFormatSettings);
end;

Function TFLOATHELPER.ToString(const AFormat: TFloatFormat; const APrecision, ADigits: Integer; const AFormatSettings: TFormatSettings): string; overload; inline;

begin
  Result:=FloatToStrF(Self,AFormat,APrecision,ADigits,AFormatSettings);
end;

Function TFLOATHELPER.ToString(const AFormatSettings: TFormatSettings): string; overload; inline;

begin
  Result:=RoundTripText(Self,AFormatSettings);
end;

Function TFLOATHELPER.ToString: string; overload; inline;

begin
  Result:=RoundTripText(Self,DefaultFormatSettings);
end;

{ the fewest significant digits that read back as the same value, the nearest to it of those (FloatToStrF stops at 15
  digits on Win64). ADigits has no trailing zeros, the value is 0.ADigits * 10^ADecimalPoint; False for NaN and the
  infinities }
Class Function TFLOATHELPER.ShortestDigits(const AValue: FLOATTYPE; out ADigits: ShortString; out ADecimalPoint: Integer): Boolean;

var
  LPower: Integer;

begin
  ADigits:='';
  ADecimalPoint:=0;
  if IsNan(AValue) or IsInfinity(AValue) then
    Exit(False);
  Result:=True;
  if AValue=0 then
    begin
    ADigits:='0';
    ADecimalPoint:=1;
    Exit;
    end;
  Str(ShortestDecimal(AValue,LPower),ADigits);
  ADecimalPoint:=LPower+Length(ADigits);
end;

{ the shortest text that reads back as the same value: Single(0.1) is '0.1' (Delphi: 0.100000001490116),
  0.1+0.2 is '0.30000000000000004' (Delphi: 0.3, which reads back as another number); plain digits for
  1E-4 .. 1E15, 'E' form outside, as FloatToStr }
Class Function TFLOATHELPER.RoundTripText(const AValue: FLOATTYPE; const AFormatSettings: TFormatSettings): string;

var
  LDigits: ShortString;
  LPoint, LExp: Integer;
  LText: string;

begin
  if not ShortestDigits(AValue,LDigits,LPoint) then
    Exit(FloatToStr(AValue,AFormatSettings));
  LText:=string(LDigits);
  if LDigits='0' then
    Exit('0');
  if (LPoint>15) or (LPoint<-3) then
    begin
    LExp:=LPoint-1;
    Result:=LText[1];
    if Length(LText)>1 then
      Result:=Result+AFormatSettings.DecimalSeparator+Copy(LText,2,MaxInt);
    Result:=Result+'E'+IntToStr(LExp);
    end
  else if LPoint<=0 then
    Result:='0'+AFormatSettings.DecimalSeparator+StringOfChar('0',-LPoint)+LText
  else if LPoint>=Length(LText) then
    Result:=LText+StringOfChar('0',LPoint-Length(LText))
  else
    Result:=Copy(LText,1,LPoint)+AFormatSettings.DecimalSeparator+Copy(LText,LPoint+1,MaxInt);
  if AValue<0 then
    Result:='-'+Result;
end;

{ beyond Delphi: Math's IsZero / SameValue (the same default tolerances) without the unit }
Function TFLOATHELPER.IsZero(const AEpsilon: FLOATTYPE): Boolean;

var
  LEpsilon: FLOATTYPE;

begin
  LEpsilon:=AEpsilon;
  if LEpsilon=0 then
    case SizeOf(FLOATTYPE) of
      4: LEpsilon:=1E-4;
      8: LEpsilon:=1E-12;
    else
      LEpsilon:=1E-16;
    end;
  Result:=Abs(Self)<=LEpsilon;
end;

Function TFLOATHELPER.SameValue(const AValue: FLOATTYPE; const AEpsilon: FLOATTYPE): Boolean;

var
  LEpsilon, LResolution, LSmaller: FLOATTYPE;

begin
  LEpsilon:=AEpsilon;
  if LEpsilon=0 then
    begin
    case SizeOf(FLOATTYPE) of
      4: LResolution:=1E-4;
      8: LResolution:=1E-12;
    else
      LResolution:=1E-16;
    end;
    LSmaller:=Abs(Self);
    if Abs(AValue)<LSmaller then
      LSmaller:=Abs(AValue);
    LEpsilon:=LSmaller*LResolution;
    if LEpsilon<LResolution then
      LEpsilon:=LResolution;
    end;
  if Self>AValue then
    Result:=(Self-AValue)<=LEpsilon
  else
    Result:=(AValue-Self)<=LEpsilon;
end;

{ ADecimals places on the decimal value shown, halves away from zero (1.005 -> 1.01, 2.5 -> 3); see RoundDecimal }
Function TFLOATHELPER.Round(ADecimals: Integer): FLOATTYPE;

begin
  Result:=RoundDecimal(Self,ADecimals,drHalfUp);
end;

Function TFLOATHELPER.Round(ADecimals: Integer; AMode: TDecimalRounding): FLOATTYPE;

begin
  Result:=RoundDecimal(Self,ADecimals,AMode);
end;
