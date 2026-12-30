{
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2005 by Florian Klaempfl
    member of the Free Pascal development team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}
{-------------------------------------------------------------------------
 Using functions from AMath/DAMath libraries, which are covered by the
 following license:

 (C) Copyright 2009-2013 Wolfgang Ehrhardt

 This software is provided 'as-is', without any express or implied warranty.
 In no event will the authors be held liable for any damages arising from
 the use of this software.

 Permission is granted to anyone to use this software for any purpose,
 including commercial applications, and to alter it and redistribute it
 freely, subject to the following restrictions:

 1. The origin of this software must not be misrepresented; you must not
    claim that you wrote the original software. If you use this software in
    a product, an acknowledgment in the product documentation would be
    appreciated but is not required.

 2. Altered source versions must be plainly marked as such, and must not be
    misrepresented as being the original software.

 3. This notice may not be removed or altered from any source distribution.
----------------------------------------------------------------------------}
{
  This unit is an equivalent to the Delphi Math unit
  (with some improvements)

  What's to do:
    o some statistical functions
    o optimizations
}

{$MODE objfpc}
{$inline on}
{$GOTO on}
unit System.Math;
interface


    uses
       SysUtils, Types;

{$IFDEF FPDOC_MATH}
Type
  Float = MaxFloatType;

Const
  MinFloat = 0;
  MaxFloat = 0;
{$ENDIF}

    { Ranges of the IEEE floating point types, including denormals }
    const
      { values according to
        https://en.wikipedia.org/wiki/Single-precision_floating-point_format#Single-precision_examples
      }
      MinSingle    =  1.1754943508e-38;
      MaxSingle    =  3.4028234664e+38;
    const
      { values according to
        https://en.wikipedia.org/wiki/Double-precision_floating-point_format#Double-precision_examples
      }
      MinDouble    =  2.2250738585072014e-308;
      MaxDouble    =  1.7976931348623157e+308;
    const
      { the smallest denormals, as Delphi }
      MinSingleDenormal = 1.4012984643248170709e-45;
      MinDoubleDenormal = 4.9406564584124654418e-324;
{$ifdef FPC_HAS_TYPE_EXTENDED}
    const
      MinExtended  =  3.36210314311209350626e-4932;
      MaxExtended  =  1.18973149535723176502e+4932;
{$else}
    const
      { Extended is Double here, as Delphi's Win64 }
      MinExtended = MinDouble;
      MaxExtended = MaxDouble;
      MinExtendedDenormal = MinDoubleDenormal;
{$endif FPC_HAS_TYPE_EXTENDED}
{$ifdef FPC_HAS_TYPE_COMP}
    const
      MinComp      = -9.223372036854775807e+18;
      MaxComp      =  9.223372036854775807e+18;
{$endif FPC_HAS_TYPE_COMP}

       { the original delphi functions use extended as argument, }
       { but I would prefer double, because 8 bytes is a very    }
       { natural size for the processor                          }
       { WARNING : changing float type will                      }
       { break all assembler code  PM                            }
{$if defined(FPC_HAS_TYPE_FLOAT128)}
      type
         Float = Float128;

      const
         MinFloat = MinFloat128;
         MaxFloat = MaxFloat128;
{$else}
      { a Double on every target, also where Extended has 80 bits: the unit's double-double arithmetic and its
        results are Win64's }
      type
         Float = double;

      const
         MinFloat = MinDouble;
         MaxFloat = MaxDouble;
{$endif}

    type
       PFloat = ^Float;
       PInteger = ObjPas.PInteger;

       TPaymentTime = (ptEndOfPeriod,ptStartOfPeriod);

       EInvalidArgument = class(ematherror);

       TValueRelationship = types.TValueRelationship;

    const
       EqualsValue = types.EqualsValue;
       LessThanValue = types.LessThanValue;
       GreaterThanValue = types.GreaterThanValue;


{$push}
{$R-}
{$Q-}
       { Double, as Delphi's (Extended there, Double on Win64): this unit is built without platform.cfg's -CF64,
         and 1.0/0.0 alone is the smallest real that holds it, Single - "var Min := Infinity" was a Single, and the
         largest value compared against it was rounded (the chart's bubble sizes) }
       NaN = Double(0.0/0.0);
       Infinity = Double(1.0/0.0);
       NegInfinity = Double(-1.0/0.0);
{$pop}


{$IFDEF FPDOC_MATH}

// This must be after the above defines.

{$DEFINE FPC_HAS_TYPE_SINGLE}
{$DEFINE FPC_HAS_TYPE_DOUBLE}
{$DEFINE FPC_HAS_TYPE_EXTENDED}
{$DEFINE FPC_HAS_TYPE_COMP}
{$ENDIF}

{ Min/max determination }
function MinIntValue(const Data: array of Integer): Integer;
function MaxIntValue(const Data: array of Integer): Integer;

{ Extra, not present in Delphi, but used frequently  }
function Min(a, b: Integer): Integer;inline; overload;
function Max(a, b: Integer): Integer;inline; overload;
{ this causes more trouble than it solves
function Min(a, b: Cardinal): Cardinal; overload;
function Max(a, b: Cardinal): Cardinal; overload;
}
function Min(a, b: Int64): Int64;inline; overload;
function Max(a, b: Int64): Int64;inline; overload;
function Min(a, b: QWord): QWord;inline; overload;
function Max(a, b: QWord): QWord;inline; overload;
function Min(a, b: Single): Single;inline; overload;
function Max(a, b: Single): Single;inline; overload;
function Min(a, b: Double): Double;inline; overload;
function Max(a, b: Double): Double;inline; overload;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function Min(a, b: Extended): Extended;inline; overload;
function Max(a, b: Extended): Extended;inline; overload;
{$endif FPC_HAS_TYPE_EXTENDED}

function InRange(const AValue, AMin, AMax: Integer): Boolean;inline; overload;
function InRange(const AValue, AMin, AMax: Int64): Boolean;inline; overload;
function InRange(const AValue, AMin, AMax: Double): Boolean;inline;  overload;

function EnsureRange(const AValue, AMin, AMax: Integer): Integer;inline;  overload;
function EnsureRange(const AValue, AMin, AMax: Int64): Int64;inline;  overload;
function EnsureRange(const AValue, AMin, AMax: Double): Double;inline;  overload;


{ Delphi's: unsigned, EIntOverflow when the quotient is past a Word }
procedure DivMod(Dividend: Cardinal; Divisor: Word;  var Result, Remainder: Word);
procedure DivMod(Dividend: LongInt; Divisor: Word; var Result, Remainder: SmallInt); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
procedure DivMod(Dividend: DWord; Divisor: DWord; var Result, Remainder: DWord); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
procedure DivMod(Dividend: QWord; Divisor: QWord; var Result, Remainder: QWord);
procedure DivMod(Dividend: LongInt; Divisor: LongInt; var Result, Remainder: LongInt); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
procedure DivMod(Dividend: Int64; Divisor: Int64; var Result, Remainder: Int64);

{ Floating point modulo}
function FMod(const a, b: Single): Single;inline;overload;

function FMod(const a, b: Double): Double;inline;overload;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function FMod(const a, b: Extended): Extended;inline;overload;
{$endif FPC_HAS_TYPE_EXTENDED}

operator mod(const a,b:float) c:float;inline;

// Sign functions
Type
  TValueSign = -1..1;

const
  NegativeValue = Low(TValueSign);
  ZeroValue = 0;
  PositiveValue = High(TValueSign);

function Sign(const AValue: Integer): TValueSign;inline; overload;
function Sign(const AValue: Int64): TValueSign;inline; overload;
function Sign(const AValue: Single): TValueSign;inline; overload;
function Sign(const AValue: Double): TValueSign;inline; overload;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function Sign(const AValue: Extended): TValueSign;inline; overload;
{$endif}

function IsZero(const A: Single; Epsilon: Single): Boolean; overload;
function IsZero(const A: Single): Boolean;inline; overload;
function IsZero(const A: Double; Epsilon: Double): Boolean; overload;
function IsZero(const A: Double): Boolean;inline; overload;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function IsZero(const A: Extended; Epsilon: Extended): Boolean; overload;
function IsZero(const A: Extended): Boolean;inline; overload;
{$endif FPC_HAS_TYPE_EXTENDED}

function IsNan(const d : Single): Boolean; inline; overload;
function IsNan(const d : Double): Boolean; inline; overload;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function IsNan(const d : Extended): Boolean; overload;
{$endif FPC_HAS_TYPE_EXTENDED}

function IsInfinite(const d : Single): Boolean; inline; overload;
function IsInfinite(const d : Double): Boolean; inline; overload;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function IsInfinite(const d : Extended): Boolean; overload;
{$endif FPC_HAS_TYPE_EXTENDED}

{$ifdef FPC_HAS_TYPE_EXTENDED}
function SameValue(const A, B: Extended): Boolean;inline; overload;
{$endif}
function SameValue(const A, B: Double): Boolean;inline; overload;
function SameValue(const A, B: Single): Boolean;inline; overload;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function SameValue(const A, B: Extended; Epsilon: Extended): Boolean; overload;
{$endif}
function SameValue(const A, B: Double; Epsilon: Double): Boolean; overload;
function SameValue(const A, B: Single; Epsilon: Single): Boolean; overload;

type
  TRoundToRange = -37..37;

{ AValue rounded to the power of ten Digits (-2: hundredths, 2: hundreds) on the decimal value it shows:
  RoundTo(1.005, -2) = 1.01 and RoundTo(2.675, -2) = 2.68 as Excel's ROUND (Delphi: 1 and 2.68, rounding its
  binary form); halves away from zero unless AMode says otherwise (Delphi's RoundTo halves to even: 2.5 -> 2) }
function RoundTo(const AValue: Double; const Digits: TRoundToRange; AMode: TDecimalRounding = drHalfUp): Double; overload;
function RoundTo(const AValue: Single; const Digits: TRoundToRange; AMode: TDecimalRounding = drHalfUp): Single; overload;
{ the binary value rounded exactly, halves to even: RoundTo(1.005, -2) = 1 (1.005 is 1.00499.. in binary) }
function RoundToExact(const AValue: Double; const Digits: TRoundToRange): Double; overload; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$ifdef FPC_HAS_TYPE_EXTENDED}
function RoundToExact(const AVAlue: Extended; const Digits: TRoundToRange): Extended; overload;
{$endif}
function RoundToExact(const AValue: Single; const Digits: TRoundToRange): Single; overload; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
function SimpleRoundTo(const AValue: Single; const Digits: TRoundToRange = -2): Single;
function SimpleRoundTo(const AValue: Double; const Digits: TRoundToRange = -2): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function SimpleRoundTo(const AValue: Extended; const Digits: TRoundToRange = -2): Extended;
{$endif}


{ angle conversion }

function DegToRad(deg : float) : float;inline;
function RadToDeg(rad : float) : float;inline;
function GradToRad(grad : float) : float;inline;
function RadToGrad(rad : float) : float;inline;
function DegToGrad(deg : float) : float;inline;
function GradToDeg(grad : float) : float;inline;
function CycleToDeg(const Cycles: Single): Single;
function CycleToDeg(const Cycles: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CycleToDeg(const Cycles: Extended): Extended;
{$ENDIF}
function DegToCycle(const Degrees: Single): Single;
function DegToCycle(const Degrees: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function DegToCycle(const Degrees: Extended): Extended;
{$ENDIF}
function CycleToGrad(const Cycles: Single): Single;
function CycleToGrad(const Cycles: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CycleToGrad(const Cycles: Extended): Extended;
{$ENDIF}
function GradToCycle(const Grads: Single): Single;
function GradToCycle(const Grads: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function GradToCycle(const Grads: Extended): Extended;
{$ENDIF}
function CycleToRad(const Cycles: Single): Single;
function CycleToRad(const Cycles: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CycleToRad(const Cycles: Extended): Extended;
{$ENDIF}
function RadToCycle(const Rads: Single): Single;
function RadToCycle(const Rads: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function RadToCycle(const Rads: Extended): Extended;
{$ENDIF}

Function DegNormalize(deg : single) : single; inline;
Function DegNormalize(deg : double) : double; inline;
{$ifdef FPC_HAS_TYPE_EXTENDED}
Function DegNormalize(deg : extended) : extended; inline;
{$ENDIF}

{ trigonometric functions }

function Tan(x : float) : float;
function Cotan(x : float) : float;
function Cot(x : float) : float; inline;
procedure SinCos(theta : single;out sinus,cosinus : single);
procedure SinCos(theta : double;out sinus,cosinus : double);
{$ifdef FPC_HAS_TYPE_EXTENDED}
procedure SinCos(theta : extended;out sinus,cosinus : extended);
{$endif}


function Secant(x : float) : float; inline;
function Cosecant(x : float) : float; inline;
function Sec(x : float) : float; inline;
function Csc(x : float) : float; inline;

{ inverse functions }

function ArcCos(x : Single) : Single;
function ArcCos(x : Double) : Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCos(x : Extended) : Extended;
{$ENDIF}

function ArcSin(x : Single) : Single;
function ArcSin(x : Double) : Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcSin(x : Extended) : Extended;
{$ENDIF}

{ calculates arctan(y/x) and returns an angle in the correct quadrant }
function ArcTan2(y,x : float) : float;

{ hyperbolic functions }

function cosh(x : Single) : Single;
function cosh(x : Double) : Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function cosh(x : Extended) : Extended;
{$ENDIF}

function sinh(x : Single) : Single;
function sinh(x : Double) : Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function sinh(x : Extended) : Extended;
{$ENDIF}

function tanh(x : Single) : Single;
function tanh(x : Double) : Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function tanh(x : Extended) : Extended;
{$ENDIF}

function SecH(const X: Single): Single;
function SecH(const X: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function SecH(const X: Extended): Extended;
{$ENDIF}

function CscH(const X: Single): Single;
function CscH(const X: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CscH(const X: Extended): Extended;
{$ENDIF}

function CotH(const X: Single): Single;
function CotH(const X: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CotH(const X: Extended): Extended;
{$ENDIF}

{ area functions }

{ delphi names: }
function ArcCosH(x : float) : float;inline;
function ArcSinH(x : float) : float;inline;
function ArcTanH(x : float) : float;inline;
{ IMHO the function should be called as follows (FK) }
function ArCosH(x : float) : float;
function ArSinH(x : float) : float;
function ArTanH(x : float) : float;

function ArcSec(X: Single): Single;
function ArcSec(X: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcSec(X: Extended): Extended;
{$ENDIF}

function ArcCsc(X: Single): Single;
function ArcCsc(X: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCsc(X: Extended): Extended;
{$ENDIF}

function ArcCot(X: Single): Single;
function ArcCot(X: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCot(X: Extended): Extended;
{$ENDIF}

function ArcSecH(X : Single): Single;
function ArcSecH(X : Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcSecH(X : Extended): Extended;
{$ENDIF}

function ArcCscH(X: Single): Single;
function ArcCscH(X: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCscH(X: Extended): Extended;
{$ENDIF}

function ArcCotH(X: Single): Single;
function ArcCotH(X: Double): Double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCotH(X: Extended): Extended;
{$ENDIF}

{ triangle functions }

{ returns the length of the hypotenuse of a right triangle }
{ if x and y are the other sides                           }
function Hypot(x,y : float) : float;
{ Sqrt(x^2+y^2+z^2) without overflow for large components, as Delphi }
function Hypot(x,y,z : float) : float;
{ Coefficients[0] + Coefficients[1]*x + Coefficients[2]*x^2 + .. (Horner), as Delphi }
function Poly(const X: Single; const Coefficients: array of Single): Single; overload;
function Poly(const X: Double; const Coefficients: array of Double): Double; overload;

{ logarithm functions }

function Log10(x : float) : float;
function Log2(x : float) : float;
function LogN(n,x : float) : float;

{ returns natural logarithm of x+1, accurate for x values near zero }
function LnXP1(x : float) : float;
{ Return exp(x)-1, accurate even for x near 0 }
function ExpM1(x : double) : double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ExpM1(x : extended) : extended;
{$endif}

{ exponential functions }

function Power(base,exponent : float) : float;
{ base^exponent }
function IntPower(base : float;exponent : longint) : float;

operator ** (base,exponent : float) e: float; inline;
operator ** (base,exponent : int64) res: int64;

{ number converting }

{ rounds x towards positive infinity }
function Ceil(x : float) : Integer;
function Ceil64(x: float): Int64;
{ rounds x towards negative infinity }
function Floor(x : float) : Integer;
function Floor64(x: float): Int64;

{ misc. functions }

{ splits x into mantissa and exponent (to base 2) }
procedure Frexp(X: single; out Mantissa: single; out Exponent: integer);
{ returns x*(2^p) }
function Ldexp(X: single; p: Integer) : single;
procedure Frexp(X: double; out Mantissa: double; out Exponent: integer);
function Ldexp(X: double; p: Integer) : double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
procedure Frexp(X: extended; out Mantissa: extended; out Exponent: integer);
function Ldexp(X: extended; p: Integer) : extended;
{$endif}

{ statistical functions }

function Mean(const data : array of Single) : float;
function Sum(const data : array of Single) : float;inline;
function Mean(const data : PSingle; Const N : longint) : float;
function Sum(const data : PSingle; Const N : Longint) : float;

function Mean(const data : array of double) : float;inline;
function Sum(const data : array of double) : float;inline;
function Mean(const data : PDouble; Const N : longint) : float;
function Sum(const data : PDouble; Const N : Longint) : float;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function Mean(const data : array of Extended) : float;
function Sum(const data : array of Extended) : float;inline;
function Mean(const data : PExtended; Const N : longint) : float;
function Sum(const data : PExtended; Const N : Longint) : float;
{$endif FPC_HAS_TYPE_EXTENDED}

function SumInt(const data : PInt64;Const N : longint) : Int64;
function SumInt(const data : array of Int64) : Int64;inline;
function Mean(const data : PInt64; const N : Longint):Float;
function Mean(const data: array of Int64):Float;
function SumInt(const data : PInteger; Const N : longint) : Int64;
function SumInt(const data : array of Integer) : Int64;inline;
function Mean(const data : PInteger; const N : Longint):Float;
function Mean(const data: array of Integer):Float;


function SumOfSquares(const data : array of Single) : float;inline;
function SumOfSquares(const data : PSingle; Const N : Integer) : float;
{ calculates the sum and the sum of squares of data }
procedure SumsAndSquares(const data : array of Single;
  var sum,sumofsquares : float);inline;
procedure SumsAndSquares(const data : PSingle; Const N : Integer;
  var sum,sumofsquares : float);

function SumOfSquares(const data : array of double) : float;inline;
function SumOfSquares(const data : PDouble; Const N : Integer) : float;
{ calculates the sum and the sum of squares of data }
procedure SumsAndSquares(const data : array of Double;
  var sum,sumofsquares : float);inline;
procedure SumsAndSquares(const data : PDouble; Const N : Integer;
  var sum,sumofsquares : float);

{$ifdef FPC_HAS_TYPE_EXTENDED}
function SumOfSquares(const data : array of Extended) : float;inline;
function SumOfSquares(const data : PExtended; Const N : Integer) : float;
{ calculates the sum and the sum of squares of data }
procedure SumsAndSquares(const data : array of Extended;
  var sum,sumofsquares : float);inline;
procedure SumsAndSquares(const data : PExtended; Const N : Integer;
  var sum,sumofsquares : float);
{$endif FPC_HAS_TYPE_EXTENDED}

function MinValue(const data : array of Single) : Single;inline;
function MinValue(const data : PSingle; Const N : Integer) : Single;
function MaxValue(const data : array of Single) : Single;inline;
function MaxValue(const data : PSingle; Const N : Integer) : Single;

function MinValue(const data : array of Double) : Double;inline;
function MinValue(const data : PDouble; Const N : Integer) : Double;
function MaxValue(const data : array of Double) : Double;inline;
function MaxValue(const data : PDouble; Const N : Integer) : Double;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function MinValue(const data : array of Extended) : Extended;inline;
function MinValue(const data : PExtended; Const N : Integer) : Extended;
function MaxValue(const data : array of Extended) : Extended;inline;
function MaxValue(const data : PExtended; Const N : Integer) : Extended;
{$endif FPC_HAS_TYPE_EXTENDED}

function MinValue(const data : array of integer) : Integer;inline;
function MinValue(const Data : PInteger; Const N : Integer): Integer;

function MaxValue(const data : array of integer) : Integer;inline;
function MaxValue(const data : PInteger; Const N : Integer) : Integer;

{ returns random values with gaussian distribution }
function RandG(mean,stddev : float) : float;

function RandomRange(const aFrom, aTo: Integer): Integer;
function RandomRange(const aFrom, aTo: Int64): Int64;

{ calculates the standard deviation }
function StdDev(const data : array of Single) : float;inline;
function StdDev(const data : PSingle; Const N : Integer) : float;
{ calculates the mean and stddev }
procedure MeanAndStdDev(const data : array of Single;
  var mean,stddev : float);inline;
procedure MeanAndStdDev(const data : PSingle;
  Const N : Longint;var mean,stddev : float);
function Variance(const data : array of Single) : float;inline;
function TotalVariance(const data : array of Single) : float;inline;
function Variance(const data : PSingle; Const N : Integer) : float;
function TotalVariance(const data : PSingle; Const N : Integer) : float;

{ Population (aka uncorrected) variance and standard deviation }
function PopnStdDev(const data : array of Single) : float;inline;
function PopnStdDev(const data : PSingle; Const N : Integer) : float;
function PopnVariance(const data : PSingle; Const N : Integer) : float;
function PopnVariance(const data : array of Single) : float;inline;
procedure MomentSkewKurtosis(const data : array of Single;
  out m1,m2,m3,m4,skew,kurtosis : float);inline;
procedure MomentSkewKurtosis(const data : PSingle; Const N : Integer;
  out m1,m2,m3,m4,skew,kurtosis : float);

{ geometrical function }

{ returns the euclidean L2 norm }
function Norm(const data : array of Single) : float;inline;
function Norm(const data : PSingle; Const N : Integer) : float;

{ calculates the standard deviation }
function StdDev(const data : array of Double) : float;inline;
function StdDev(const data : PDouble; Const N : Integer) : float;
{ calculates the mean and stddev }
procedure MeanAndStdDev(const data : array of Double;
  var mean,stddev : float);inline;
procedure MeanAndStdDev(const data : PDouble;
  Const N : Longint;var mean,stddev : float);
function Variance(const data : array of Double) : float;inline;
function TotalVariance(const data : array of Double) : float;inline;
function Variance(const data : PDouble; Const N : Integer) : float;
function TotalVariance(const data : PDouble; Const N : Integer) : float;

{ Population (aka uncorrected) variance and standard deviation }
function PopnStdDev(const data : array of Double) : float;inline;
function PopnStdDev(const data : PDouble; Const N : Integer) : float;
function PopnVariance(const data : PDouble; Const N : Integer) : float;
function PopnVariance(const data : array of Double) : float;inline;
procedure MomentSkewKurtosis(const data : array of Double;
  out m1,m2,m3,m4,skew,kurtosis : float);inline;
procedure MomentSkewKurtosis(const data : PDouble; Const N : Integer;
  out m1,m2,m3,m4,skew,kurtosis : float);

{ geometrical function }

{ returns the euclidean L2 norm }
function Norm(const data : array of double) : float;inline;
function Norm(const data : PDouble; Const N : Integer) : float;

{$ifdef FPC_HAS_TYPE_EXTENDED}
{ calculates the standard deviation }
function StdDev(const data : array of Extended) : float;inline;
function StdDev(const data : PExtended; Const N : Integer) : float;
{ calculates the mean and stddev }
procedure MeanAndStdDev(const data : array of Extended;
  var mean,stddev : float);inline;
procedure MeanAndStdDev(const data : PExtended;
  Const N : Longint;var mean,stddev : float);
function Variance(const data : array of Extended) : float;inline;
function TotalVariance(const data : array of Extended) : float;inline;
function Variance(const data : PExtended; Const N : Integer) : float;
function TotalVariance(const data : PExtended; Const N : Integer) : float;

{ Population (aka uncorrected) variance and standard deviation }
function PopnStdDev(const data : array of Extended) : float;inline;
function PopnStdDev(const data : PExtended; Const N : Integer) : float;
function PopnVariance(const data : PExtended; Const N : Integer) : float;
function PopnVariance(const data : array of Extended) : float;inline;
procedure MomentSkewKurtosis(const data : array of Extended;
  out m1,m2,m3,m4,skew,kurtosis : float);inline;
procedure MomentSkewKurtosis(const data : PExtended; Const N : Integer;
  out m1,m2,m3,m4,skew,kurtosis : float);

{ geometrical function }

{ returns the euclidean L2 norm }
function Norm(const data : array of Extended) : float;inline;
function Norm(const data : PExtended; Const N : Integer) : float;
{$endif FPC_HAS_TYPE_EXTENDED}

{ Financial functions }

function FutureValue(ARate: Float; NPeriods: Integer;
  APayment, APresentValue: Float; APaymentTime: TPaymentTime): Float;

function InterestRate(NPeriods: Integer; APayment, APresentValue, AFutureValue: Float;
  APaymentTime: TPaymentTime): Float;

function NumberOfPeriods(ARate, APayment, APresentValue, AFutureValue: Float;
  APaymentTime: TPaymentTime): Float;

function Payment(ARate: Float; NPeriods: Integer;
  APresentValue, AFutureValue: Float; APaymentTime: TPaymentTime): Float;

function PresentValue(ARate: Float; NPeriods: Integer;
  APayment, AFutureValue: Float; APaymentTime: TPaymentTime): Float;

{ Delphi's (Excel's SLN, SYD, DDB, NPV, IRR, IPMT, PPMT) }
function SLNDepreciation(const Cost, Salvage: Float; Life: Integer): Float;
function SYDDepreciation(const Cost, Salvage: Float; Life, Period: Integer): Float;
function DoubleDecliningBalance(const Cost, Salvage: Float; Life, Period: Integer): Float;
function NetPresentValue(const Rate: Float; const CashFlows: array of Double;
  PaymentTime: TPaymentTime): Float;
function InternalRateOfReturn(const Guess: Float; const CashFlows: array of Double): Float;
function InterestPayment(const Rate: Float; Period, NPeriods: Integer;
  const APresentValue, AFutureValue: Float; PaymentTime: TPaymentTime): Float;
function PeriodPayment(const Rate: Float; Period, NPeriods: Integer;
  const APresentValue, AFutureValue: Float; PaymentTime: TPaymentTime): Float;

{ Misc functions }

function IfThen(val:boolean;const iftrue:integer; const iffalse:integer= 0) :integer; inline; overload;
function IfThen(val:boolean;const iftrue:int64  ; const iffalse:int64 = 0)  :int64;   inline; overload;
function IfThen(val:boolean;const iftrue:double ; const iffalse:double =0.0):double;  inline; overload;

function CompareValue ( const A, B  : Integer) : TValueRelationship; inline;
function CompareValue ( const A, B  : Int64) : TValueRelationship; inline;
function CompareValue ( const A, B  : QWord) : TValueRelationship; inline;

function CompareValue ( const A, B : Single; delta : Single = 0.0 ) : TValueRelationship; inline;
function CompareValue ( const A, B : Double; delta : Double = 0.0) : TValueRelationship; inline;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CompareValue ( const A, B : Extended; delta : Extended = 0.0 ) : TValueRelationship; inline;
{$endif}

function RandomFrom(const AValues: array of Double): Double; overload;
function RandomFrom(const AValues: array of Integer): Integer; overload;
function RandomFrom(const AValues: array of Int64): Int64; overload;
generic function RandomFrom<T>(const AValues:array of T):T;

{ cpu specific stuff }

type
  TFPURoundingMode = system.TFPURoundingMode;
  TFPUPrecisionMode = system.TFPUPrecisionMode;
  TFPUException = system.TFPUException;
  TFPUExceptionMask = system.TFPUExceptionMask;

function GetRoundMode: TFPURoundingMode;
function SetRoundMode(const RoundMode: TFPURoundingMode): TFPURoundingMode;
function GetPrecisionMode: TFPUPrecisionMode;
function SetPrecisionMode(const Precision: TFPUPrecisionMode): TFPUPrecisionMode;
function GetExceptionMask: TFPUExceptionMask;
function SetExceptionMask(const Mask: TFPUExceptionMask): TFPUExceptionMask;
{ both units: the x87 and the SSE (MXCSR, what Win64 float code uses) }
procedure ClearExceptions(RaisePending: Boolean =true);

{ Delphi's per-unit control }
type
  TSSERoundingMode = TFPURoundingMode;
  TArithmeticException = TFPUException;
  TArithmeticExceptionMask = TFPUExceptionMask;
  TSSEException = TFPUException;
  TSSEExceptionMask = TFPUExceptionMask;

const
  exAllArithmeticExceptions = [exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision];

function GetFPURoundMode: TFPURoundingMode;
function SetFPURoundMode(const RoundMode: TFPURoundingMode): TFPURoundingMode;
function GetSSERoundMode: TSSERoundingMode;
function SetSSERoundMode(const RoundMode: TSSERoundingMode): TSSERoundingMode;
function GetFPUExceptionMask: TFPUExceptionMask;
function SetFPUExceptionMask(const Mask: TFPUExceptionMask): TFPUExceptionMask;
function GetSSEExceptionMask: TSSEExceptionMask;
function SetSSEExceptionMask(const Mask: TSSEExceptionMask): TSSEExceptionMask;
{ the exceptions raised since the last clear (sticky flags) }
function GetSSEExceptions: TSSEExceptionMask;
procedure ClearFPUExceptions(RaisePending: Boolean = True);
{ clears the MXCSR flags; with RaisePending, an unmasked one raised since is raised as its exception first }
procedure ClearSSEExceptions(RaisePending: Boolean = True);

type
  { the code System.Math runs: mcpBest takes the FMA paths (IntPower, Hypot) on a CPU that has FMA, mcpBaseline
    the SSE2 code every x64 CPU runs - for tests and comparisons of what older and low-end CPUs compute }
  TMathCodePath = (mcpBest, mcpBaseline);

procedure SetMathCodePath(APath: TMathCodePath);
function GetMathCodePath: TMathCodePath;


implementation

uses
  System.Internal.Cpu;

var
  { FMA3 is there (Haswell, Piledriver and later): IntPower and Hypot take their FMA paths }
  HasFma: Boolean;

function copysign(x,y: float): float; forward;    { returns abs(x)*sign(y) }

{ include cpu specific stuff }
{
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2004 by Florian Klaempfl
    member of the Free Pascal development team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

**********************************************************************}

{$ASMMODE GAS}

{ x87 code for a Float of ten bytes; Float is a Double here on every target, so this is never compiled }
{$if defined(FPC_HAS_TYPE_EXTENDED) and (sizeof(float)>8)}
{$define FPC_MATH_HAS_ARCTAN2}
function arctan2(y,x : float) : float;assembler;nostackframe;
  asm
     fldt 8(%rsp)
     fldt 24(%rsp)
     fpatan
     fwait
  end;

{$define FPC_MATH_HAS_TAN}
function tan(x : float) : float;assembler;nostackframe;
  asm
    fldt 8(%rsp)
    fptan
    fstp %st
    fwait
  end;


{$define FPC_MATH_HAS_COTAN}
function cotan(x : float) : float;assembler;nostackframe;
  asm
    fldt 8(%rsp)
    fptan
    fdivp %st,%st(1)
    fwait
  end;


{$define FPC_MATH_HAS_LOG2}
function log2(x : float) : float;assembler;nostackframe;
  asm
    fld1
    fldt 8(%rsp)
    fyl2x
    fwait
  end;
{$endif FPC_HAS_TYPE_EXTENDED}


{$ifdef FPC_HAS_TYPE_EXTENDED}
{$define FPC_MATH_HAS_SINCOS_EXTENDED}
procedure sincos(theta : extended;out sinus,cosinus : extended);assembler;
asm
    fldt theta
    fsincos
    { an extended is ten bytes where it exists (not on Win64): cosine first, then sine }
    movq cosinus,%rax
    fstpt (%rax)
    movq sinus,%rax
    fstpt (%rax)
    fwait
  end;
{$endif FPC_HAS_TYPE_EXTENDED}


{$define FPC_MATH_HAS_DIVMOD}
{$asmmode intel}
procedure DivMod(Dividend: Cardinal; Divisor: Word; var Result, Remainder: Word);
var
  LQuotient: Cardinal;
begin
  LQuotient:=Dividend div Divisor;
  if LQuotient>High(Word) then
    raise EIntOverflow.Create('DivMod quotient is past a Word');
  Result:=LQuotient;
  Remainder:=Dividend mod Divisor;
end;


procedure DivMod(Dividend: Integer; Divisor: Word; var Result, Remainder: SmallInt);assembler;nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  mov eax, ecx
  movzx ecx, dx
  cdq
  idiv ecx
  mov [r8], ax
  mov [r9], dx
end;


procedure DivMod(Dividend: DWord; Divisor: DWord; var Result, Remainder: DWord);assembler;nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  mov eax, ecx
  mov ecx, edx
  xor edx, edx
  div ecx
  mov [r8], eax
  mov [r9], edx
end;


procedure DivMod(Dividend: Integer; Divisor: Integer; var Result, Remainder: Integer);assembler;nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  mov eax, ecx
  mov ecx, edx
  cdq
  idiv ecx
  mov [r8], eax
  mov [r9], edx
end;


procedure DivMod(Dividend: Int64; Divisor: Int64; var Result, Remainder: Int64);
begin
  Result:=Dividend div Divisor;
  Remainder:=Dividend-Result*Divisor;
end;


{$asmmode gas}
function GetRoundMode: TFPURoundingMode;
begin
{$ifndef FPC_HAS_TYPE_EXTENDED}
  Result:=TFPURoundingMode((GetMXCSR shr 13) and $3);
{$else FPC_HAS_TYPE_EXTENDED}
  Result:=TFPURoundingMode((Get8087CW shr 10) and $3);
{$endif FPC_HAS_TYPE_EXTENDED}
end;

function SetRoundMode(const RoundMode: TFPURoundingMode): TFPURoundingMode;
var
  CtlWord: Word;
  SSECSR: dword;
begin
  CtlWord:=Get8087CW;
  SSECSR:=GetMXCSR;
  softfloat_rounding_mode:=RoundMode;
  Set8087CW((CtlWord and $F3FF) or (Ord(RoundMode) shl 10));
  SetMXCSR((SSECSR and $ffff9fff) or (dword(RoundMode) shl 13));
{$ifdef FPC_HAS_TYPE_EXTENDED}
  Result:=TFPURoundingMode((CtlWord shr 10) and 3);
{$else}
  Result:=TFPURoundingMode((SSECSR shr 13) and 3);
{$endif FPC_HAS_TYPE_EXTENDED}
end;

function GetPrecisionMode: TFPUPrecisionMode;
begin
  Result:=TFPUPrecisionMode((Get8087CW shr 8) and 3);
end;

function SetPrecisionMode(const Precision: TFPUPrecisionMode): TFPUPrecisionMode;
var
  CtlWord: Word;
begin
  CtlWord:=Get8087CW;
  Set8087CW((CtlWord and $FCFF) or (Ord(Precision) shl 8));
  Result:=TFPUPrecisionMode((CtlWord shr 8) and 3);
end;

function GetExceptionMask: TFPUExceptionMask;
begin
{$ifndef FPC_HAS_TYPE_EXTENDED}
  Result:=TFPUExceptionMask(dword((GetMXCSR shr 7) and $3f));
{$else FPC_HAS_TYPE_EXTENDED}
  Result:=TFPUExceptionMask(dword(Get8087CW and $3F));
{$endif FPC_HAS_TYPE_EXTENDED}
end;

function SetExceptionMask(const Mask: TFPUExceptionMask): TFPUExceptionMask;
var
  CtlWord: Word;
  SSECSR: dword;
begin
  CtlWord:=Get8087CW;
  SSECSR:=GetMXCSR;
  Set8087CW((CtlWord and $FFC0) or Byte(Longint(Mask)));
  SetMXCSR((SSECSR and $ffffe07f) or (dword(Mask) shl 7));
{$ifdef FPC_HAS_TYPE_EXTENDED}
  Result:=TFPUExceptionMask(dword(CtlWord and $3F));
{$else}
  Result:=TFPUExceptionMask((SSECSR shr 7) and $3F);
{$endif FPC_HAS_TYPE_EXTENDED}
end;


procedure ClearFPUExceptions(RaisePending: Boolean);assembler;
asm
  cmpb $0,RaisePending
  je .Lclear
  fwait
.Lclear:
  fnclex
end;

function GetSSEExceptions: TSSEExceptionMask;
begin
  Result:=TSSEExceptionMask(dword(GetMXCSR and $3F));
end;

procedure ClearSSEExceptions(RaisePending: Boolean);
var
  LCsr, LPending: dword;
begin
  LCsr:=GetMXCSR;
  SetMXCSR(LCsr and not dword($3F));
  if not RaisePending then
    Exit;
  LPending:=(LCsr and $3F) and not ((LCsr shr 7) and $3F);
  if LPending and (1 or 2)<>0 then
    raise EInvalidOp.Create('Invalid floating point operation')
  else if LPending and 4<>0 then
    raise EZeroDivide.Create('Floating point division by zero')
  else if LPending and 8<>0 then
    raise EOverflow.Create('Floating point overflow')
  else if LPending and 16<>0 then
    raise EUnderflow.Create('Floating point underflow')
  else if LPending and 32<>0 then
    raise EMathError.Create('Inexact floating point result');
end;

{ the x87 one only was cleared before: the MXCSR flags of Win64 float code stayed set }
procedure ClearExceptions(RaisePending: Boolean);
begin
  ClearSSEExceptions(RaisePending);
  ClearFPUExceptions(RaisePending);
end;

function GetFPURoundMode: TFPURoundingMode;
begin
  Result:=TFPURoundingMode((Get8087CW shr 10) and 3);
end;

function SetFPURoundMode(const RoundMode: TFPURoundingMode): TFPURoundingMode;
var
  LWord: Word;
begin
  LWord:=Get8087CW;
  Set8087CW((LWord and $F3FF) or (Ord(RoundMode) shl 10));
  Result:=TFPURoundingMode((LWord shr 10) and 3);
end;

function GetSSERoundMode: TSSERoundingMode;
begin
  Result:=TSSERoundingMode((GetMXCSR shr 13) and 3);
end;

function SetSSERoundMode(const RoundMode: TSSERoundingMode): TSSERoundingMode;
var
  LCsr: dword;
begin
  LCsr:=GetMXCSR;
  softfloat_rounding_mode:=RoundMode;
  SetMXCSR((LCsr and $ffff9fff) or (dword(RoundMode) shl 13));
  Result:=TSSERoundingMode((LCsr shr 13) and 3);
end;

function GetFPUExceptionMask: TFPUExceptionMask;
begin
  Result:=TFPUExceptionMask(dword(Get8087CW and $3F));
end;

function SetFPUExceptionMask(const Mask: TFPUExceptionMask): TFPUExceptionMask;
var
  LWord: Word;
begin
  LWord:=Get8087CW;
  Set8087CW((LWord and $FFC0) or Byte(Longint(Mask)));
  Result:=TFPUExceptionMask(dword(LWord and $3F));
end;

function GetSSEExceptionMask: TSSEExceptionMask;
begin
  Result:=TSSEExceptionMask(dword((GetMXCSR shr 7) and $3F));
end;

function SetSSEExceptionMask(const Mask: TSSEExceptionMask): TSSEExceptionMask;
var
  LCsr: dword;
begin
  LCsr:=GetMXCSR;
  SetMXCSR((LCsr and $ffffe07f) or (dword(Mask) shl 7));
  Result:=TSSEExceptionMask((LCsr shr 7) and $3F);
end;

ResourceString
  SMathError = 'Math Error : %s';
  SInvalidArgument = 'Invalid argument';

Procedure DoMathError(Const S : String);
begin
  Raise EMathError.CreateFmt(SMathError,[S]);
end;

Procedure InvalidArgument;

begin
  Raise EInvalidArgument.Create(SInvalidArgument);
end;


function Sign(const AValue: Integer): TValueSign;inline;

begin
  result:=TValueSign(
    SarLongint(AValue,sizeof(AValue)*8-1) or            { gives -1 for negative values, 0 otherwise }
    (longint(-AValue) shr (sizeof(AValue)*8-1))         { gives 1 for positive values, 0 otherwise }
  );
end;

function Sign(const AValue: Int64): TValueSign;inline;

begin
  result:=TValueSign(
    SarInt64(AValue,sizeof(AValue)*8-1) or
    (-AValue shr (sizeof(AValue)*8-1))
  );
end;

function Sign(const AValue: Single): TValueSign;inline;

begin
  Result:=ord(AValue>0.0)-ord(AValue<0.0);
end;


function Sign(const AValue: Double): TValueSign;inline;

begin
  Result:=ord(AValue>0.0)-ord(AValue<0.0);
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function Sign(const AValue: Extended): TValueSign;inline;

begin
  Result:=ord(AValue>0.0)-ord(AValue<0.0);
end;
{$endif}

function degtorad(deg : float) : float;inline;
  begin
     degtorad:=deg*(pi/180.0);
  end;

function radtodeg(rad : float) : float;inline;
  begin
     radtodeg:=rad*(180.0/pi);
  end;

function gradtorad(grad : float) : float;inline;
  begin
     gradtorad:=grad*(pi/200.0);
  end;

function radtograd(rad : float) : float;inline;
  begin
     radtograd:=rad*(200.0/pi);
  end;

function degtograd(deg : float) : float;inline;
  begin
     degtograd:=deg*(200.0/180.0);
  end;

function gradtodeg(grad : float) : float;inline;
  begin
     gradtodeg:=grad*(180.0/200.0);
  end;

function CycleToDeg(const Cycles: Single): Single;
begin
  CycleToDeg:=Cycles*360.0;
end;
function CycleToDeg(const Cycles: Double): Double;
begin
  CycleToDeg:=Cycles*360.0;
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CycleToDeg(const Cycles: Extended): Extended;
begin
  CycleToDeg:=Cycles*360.0;
end;
{$ENDIF}

function DegToCycle(const Degrees: Single): Single;
begin
  DegToCycle:=Degrees*(1/360.0);
end;
function DegToCycle(const Degrees: Double): Double;
begin
  DegToCycle:=Degrees*(1/360.0);
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function DegToCycle(const Degrees: Extended): Extended;
begin
  DegToCycle:=Degrees*(1/360.0);
end;
{$ENDIF}

function CycleToGrad(const Cycles: Single): Single;
begin
  CycleToGrad:=Cycles*400.0;
end;
function CycleToGrad(const Cycles: Double): Double;
begin
  CycleToGrad:=Cycles*400.0;
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CycleToGrad(const Cycles: Extended): Extended;
begin
  CycleToGrad:=Cycles*400.0;
end;
{$ENDIF}

function GradToCycle(const Grads: Single): Single;
begin
  GradToCycle:=Grads*(1/400.0);
end;
function GradToCycle(const Grads: Double): Double;
begin
  GradToCycle:=Grads*(1/400.0);
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function GradToCycle(const Grads: Extended): Extended;
begin
  GradToCycle:=Grads*(1/400.0);
end;
{$ENDIF}

function CycleToRad(const Cycles: Single): Single;
begin
  CycleToRad:=Cycles*2*pi;
end;
function CycleToRad(const Cycles: Double): Double;
begin
  CycleToRad:=Cycles*2*pi;
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function CycleToRad(const Cycles: Extended): Extended;
begin
  CycleToRad:=Cycles*2*pi;
end;
{$ENDIF}

function RadToCycle(const Rads: Single): Single;
begin
  RadToCycle:=Rads*(1/(2*pi));
end;
function RadToCycle(const Rads: Double): Double;
begin
  RadToCycle:=Rads*(1/(2*pi));
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function RadToCycle(const Rads: Extended): Extended;
begin
  RadToCycle:=Rads*(1/(2*pi));
end;
{$ENDIF}

Function DegNormalize(deg : single) : single;

begin
  Result:=Deg-Int(Deg/360)*360;
  If Result<0 then Result:=Result+360;
end;
Function DegNormalize(deg : double) : double; inline;

begin
  Result:=Deg-Int(Deg/360)*360;
  If (Result<0) then Result:=Result+360;
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
Function DegNormalize(deg : extended) : extended; inline;

begin
  Result:=Deg-Int(Deg/360)*360;
  If Result<0 then Result:=Result+360;
end;
{$ENDIF}

{ ---- SSE kernels for SinCos, Tan, Cotan, Log10, Log2, Hypot and Power (fdlibm / FreeBSD msun; Cephes
  polynomials for SinCos so it gives the same bits as System's Sin and Cos). Measured against decimal
  references in tests\rtl\math\accuracy: below 1 ulp except SinCos (1.5, as Sin/Cos) and Tan/Cotan past
  2^20*pi/2 (2.5, System's Payne-Hanek Sin/Cos) ---- }

{ the high and low 32 bits of a double, and doubles made from them (fdlibm's GET/SET_*_WORD) }

function HighOf(const AValue: Double): Int32; inline;
begin
  Result := Int32(PUInt64(@AValue)^ shr 32);
end;

function LowOf(const AValue: Double): UInt32; inline;
begin
  Result := UInt32(PUInt64(@AValue)^);
end;

function ClearLow(const AValue: Double): Double; inline;
var
  LBits: UInt64;
begin
  LBits := PUInt64(@AValue)^ and UInt64($FFFFFFFF00000000);
  Result := PDouble(@LBits)^;
end;

function WithHigh(const AValue: Double; AHigh: UInt32): Double; inline;
var
  LBits: UInt64;
begin
  LBits := (UInt64(AHigh) shl 32) or (PUInt64(@AValue)^ and $FFFFFFFF);
  Result := PDouble(@LBits)^;
end;

function FromHigh(AHigh: UInt32): Double; inline;
var
  LBits: UInt64;
begin
  LBits := UInt64(AHigh) shl 32;
  Result := PDouble(@LBits)^;
end;

{ ---- sine, cosine, tangent ---- }

const
  { System's Sin/Cos polynomials (Cephes), so SinCos gives the same bits as Sin and Cos }
  SinCoef: array[0..5] of Double = (
    1.58962301576546568060E-10,
    -2.50507477628578072866E-8,
    2.75573136213857245213E-6,
    -1.98412698295895385996E-4,
    8.33333333332211858878E-3,
    -1.66666666666666307295E-1);
  CosCoef: array[0..5] of Double = (
    -1.13585365213876817300E-11,
    2.08757008419747316778E-9,
    -2.75573141792967388112E-7,
    2.48015872888517045348E-5,
    -1.38888888888730564116E-3,
    4.16666666666665929218E-2);

{ x - n*pi/2 by Cody-Waite (pi/4 in three parts) and the quadrant n mod 4; -1 when the argument is too big, too near
  a multiple of pi/2 or not finite - System's Sin/Cos then reduce it exactly (Payne-Hanek) }
function ReducePiOver2(const AValue: Double; out AReduced: Double): Integer; inline;
const
  PiOver4 = 7.85398163397448309616E-1;
  LossThreshold = 1.073741824e9;
  Tolerance = 2.384185791015625E-7;
  DP1 = 7.85398125648498535156E-1;
  DP2 = 3.77489470793079817668E-8;
  DP3 = 2.69515142907905952645E-15;
  InvPiOver2 = 6.36619772367581343076E-1;
var
  LMagnitude, LMultiple: Double;
  LQuadrant: Integer;
begin
  LMagnitude := Abs(AValue);
  if LMagnitude < PiOver4 then
  begin
    AReduced := AValue;
    Exit(0);
  end;

  if LMagnitude < LossThreshold then
  begin
    LQuadrant := Trunc((LMagnitude - PiOver4) * InvPiOver2) + 1;
    if AValue < 0 then
      LQuadrant := -LQuadrant;
    LMultiple := LQuadrant;
    LMultiple := LMultiple + LMultiple;
    AReduced := ((AValue - LMultiple * DP1) - LMultiple * DP2) - LMultiple * DP3;
    if Abs(AReduced) > Tolerance then
      Exit(LQuadrant and 3);
  end;

  Result := -1;
end;

procedure SinCosDouble(const ATheta: Double; out ASin, ACos: Double);
var
  LQuadrant: Integer;
  LReduced, LSquare, LSin, LCos: Double;
begin
  LQuadrant := ReducePiOver2(ATheta, LReduced);
  if LQuadrant < 0 then
  begin
    ASin := System.Sin(ATheta);
    ACos := System.Cos(ATheta);
    Exit;
  end;

  if ATheta = 0 then
  begin
    ASin := ATheta; { keeps -0 }
    ACos := 1;
    Exit;
  end;

  LSquare := LReduced * LReduced;
  LSin := LReduced + LSquare * LReduced * (((((SinCoef[0] * LSquare + SinCoef[1]) * LSquare + SinCoef[2]) * LSquare
    + SinCoef[3]) * LSquare + SinCoef[4]) * LSquare + SinCoef[5]);
  LCos := 1.0 - LSquare * 0.5 + LSquare * LSquare * (((((CosCoef[0] * LSquare + CosCoef[1]) * LSquare
    + CosCoef[2]) * LSquare + CosCoef[3]) * LSquare + CosCoef[4]) * LSquare + CosCoef[5]);

  if LQuadrant and 1 <> 0 then
  begin
    ASin := LCos;
    ACos := LSin;
  end
  else
  begin
    ASin := LSin;
    ACos := LCos;
  end;

  if LQuadrant and 2 <> 0 then
    ASin := -ASin;
  if (LQuadrant + 1) and 2 <> 0 then
    ACos := -ACos;
end;

{ fdlibm __kernel_tan: tan(x+y) for |x| <= pi/4, or -1/tan(x+y) when AOdd = -1 }
function KernelTan(x, y: Double; AOdd: Integer): Double;
const
  T: array[0..12] of Double = (
    3.33333333333334091986e-01,
    1.33333333333201242699e-01,
    5.39682539762260521377e-02,
    2.18694882948595424599e-02,
    8.86323982359930005737e-03,
    3.59207910759131235356e-03,
    1.45620945432529025516e-03,
    5.88041240820264096874e-04,
    2.46463134818469906812e-04,
    7.81794442939557092300e-05,
    7.14072491382608190305e-05,
    -1.85586374855275456654e-05,
    2.59073051863633712884e-05);
  PiOver4 = 7.85398163397448278999e-01;
  PiOver4Low = 3.06161699786838301793e-17;
var
  z, r, v, w, s, a, t1: Double;
  ix, hx: Int32;
begin
  hx := HighOf(x);
  ix := hx and $7FFFFFFF;
  if ix < $3E300000 then { |x| < 2^-28 }
  begin
    if ((UInt32(ix) or LowOf(x)) or UInt32(AOdd + 1)) = 0 then
      Exit(1.0 / Abs(x));
    if AOdd = 1 then
      Exit(x);

    w := x + y;
    z := ClearLow(w);
    v := y - (z - x);
    a := -1.0 / w;
    t1 := ClearLow(a);
    s := 1.0 + t1 * z;
    Exit(t1 + a * (s + t1 * v));
  end;

  if ix >= $3FE59428 then { |x| >= 0.6744 }
  begin
    if hx < 0 then
    begin
      x := -x;
      y := -y;
    end;
    z := PiOver4 - x;
    w := PiOver4Low - y;
    x := z + w;
    y := 0.0;
  end;

  z := x * x;
  w := z * z;
  r := T[1] + w * (T[3] + w * (T[5] + w * (T[7] + w * (T[9] + w * T[11]))));
  v := z * (T[2] + w * (T[4] + w * (T[6] + w * (T[8] + w * (T[10] + w * T[12])))));
  s := z * x;
  r := y + z * (s * (r + v) + y);
  r := r + T[0] * s;
  w := x + r;
  if ix >= $3FE59428 then
  begin
    v := AOdd;
    Exit((1 - Integer((UInt32(hx) shr 30) and 2)) * (v - 2.0 * (x - (w * w / (w + v) - r))));
  end;

  if AOdd = 1 then
    Exit(w);

  { -1/(x+r) accurately }
  z := ClearLow(w);
  v := r - (z - x);
  a := -1.0 / w;
  t1 := ClearLow(a);
  s := 1.0 + t1 * z;
  Result := t1 + a * (s + t1 * v);
end;

{ fdlibm __ieee754_rem_pio2 below 2^20*pi/2: x - n*pi/2 as AHigh + ALow (pi/2 in 33-bit pieces, one more piece
  each time cancellation ate the leading bits) and n mod 4; -1 past that range, Inf and NaN }
function ReducePiOver2Tail(const AValue: Double; out AHigh, ALow: Double): Integer;
const
  InvPiOver2 = 0.6366197723675814;
  PiOver2Part1 = 1.5707963267341256;
  PiOver2Tail1 = 6.077100506506192e-11;
  PiOver2Part2 = 6.077100506303966e-11;
  PiOver2Tail2 = 2.0222662487959506e-21;
  PiOver2Part3 = 2.0222662487111665e-21;
  PiOver2Tail3 = 8.4784276603689e-32;
var
  LMultiple, r, w, t: Double;
  LQuadrant, LExponent, LLost: Integer;
begin
  LExponent := HighOf(AValue) and $7FFFFFFF;
  if LExponent <= $3FE921FB then { |x| <= pi/4 }
  begin
    AHigh := AValue;
    ALow := 0;
    Exit(0);
  end;
  if LExponent >= $413921FB then
    Exit(-1);

  LQuadrant := Round(AValue * InvPiOver2);
  LMultiple := LQuadrant;
  r := AValue - LMultiple * PiOver2Part1; { exact: n has at most 20 bits }
  w := LMultiple * PiOver2Tail1;
  AHigh := r - w;
  LExponent := LExponent shr 20;
  LLost := LExponent - ((HighOf(AHigh) shr 20) and $7FF);
  if LLost > 16 then
  begin
    t := r;
    w := LMultiple * PiOver2Part2;
    r := t - w;
    w := LMultiple * PiOver2Tail2 - ((t - r) - w);
    AHigh := r - w;
    LLost := LExponent - ((HighOf(AHigh) shr 20) and $7FF);
    if LLost > 49 then
    begin
      t := r;
      w := LMultiple * PiOver2Part3;
      r := t - w;
      w := LMultiple * PiOver2Tail3 - ((t - r) - w);
      AHigh := r - w;
    end;
  end;
  ALow := (r - AHigh) - w;
  Result := LQuadrant and 3;
end;

function TanDouble(const AValue: Double): Double;
var
  LQuadrant: Integer;
  LHigh, LLow: Double;
begin
  LQuadrant := ReducePiOver2Tail(AValue, LHigh, LLow);
  if LQuadrant < 0 then
    Exit(System.Sin(AValue) / System.Cos(AValue));

  Result := KernelTan(LHigh, LLow, 1 - ((LQuadrant and 1) shl 1));
end;

function CotanDouble(const AValue: Double): Double;
var
  LQuadrant: Integer;
  LHigh, LLow: Double;
begin
  LQuadrant := ReducePiOver2Tail(AValue, LHigh, LLow);
  if LQuadrant < 0 then
    Exit(System.Cos(AValue) / System.Sin(AValue));

  if LHigh = 0 then
    Exit(1.0 / AValue); { cot(+-0) = +-Inf, with the division's exception as before }

  { a subnormal remainder: KernelTan's careful -1/x clears the low word, which is all of such an x (0 * Inf =
    NaN); cot(x) is 1/x there to far below an ulp, -tan(x) = -x in the odd quadrants }
  if Abs(LHigh) < 1E-300 then
    if LQuadrant and 1 = 0 then
      Exit(1.0 / (LHigh + LLow))
    else
      Exit(-(LHigh + LLow));

  Result := -KernelTan(LHigh, LLow, ((LQuadrant and 1) shl 1) - 1);
end;

{ ---- logarithms (FreeBSD e_log10.c / e_log2.c: the hi part has its low word cleared so k*log10(2) and the
  products stay exact; Log10 of a power of ten and Log2 of a power of two come out exact) ---- }

const
  Two54 = 1.80143985094819840000e+16;
  Lg1 = 6.666666666666735130e-01;
  Lg2 = 3.999999999940941908e-01;
  Lg3 = 2.857142874366239149e-01;
  Lg4 = 2.222219843214978396e-01;
  Lg5 = 1.818357216161805012e-01;
  Lg6 = 1.531383769920937332e-01;
  Lg7 = 1.479819860511658591e-01;

{ log(1+f) - f + f*f/2 for sqrt(2)/2-1 <= f < sqrt(2)-1 }
function KernelLog1p(const f: Double): Double; inline;
var
  s, z, w, R, hfsq: Double;
begin
  s := f / (2.0 + f);
  z := s * s;
  w := z * z;
  R := z * (Lg1 + w * (Lg3 + w * (Lg5 + w * Lg7))) + w * (Lg2 + w * (Lg4 + w * Lg6));
  hfsq := 0.5 * f * f;
  Result := s * (hfsq + R);
end;

{ AValue = 2^k * (1+f) with sqrt(2)/2 <= 1+f < sqrt(2); False for zero, negatives, Inf and NaN }
function SplitLog(var AValue: Double; out k: Integer): Boolean; inline;
var
  hx, i: Int32;
begin
  hx := HighOf(AValue);
  k := 0;
  if hx < $00100000 then
  begin
    if (hx < 0) or ((UInt32(hx) or LowOf(AValue)) = 0) then
      Exit(False);
    k := -54;
    AValue := AValue * Two54; { subnormal }
    hx := HighOf(AValue);
  end;
  if hx >= $7FF00000 then
    Exit(False);

  k := k + (hx shr 20) - 1023;
  hx := hx and $000FFFFF;
  i := (hx + $95F64) and $100000;
  AValue := WithHigh(AValue, UInt32(hx or (i xor $3FF00000)));
  k := k + (i shr 20);
  Result := True;
end;

function Log10Double(AValue: Double): Double;
const
  InvLn10High = 0.4342944818781689;
  InvLn10Low = 2.5082946711645275e-11;
  Log10Of2High = 0.30102999566361177;
  Log10Of2Low = 3.694239077158931e-13;
  InvLn10 = 0.43429448190325182765;
var
  k: Integer;
  f, hfsq, r, hi, lo, y, y2, LHigh, LLow, w: Double;
begin
  if not SplitLog(AValue, k) then
    Exit(Ln(AValue) * InvLn10); { -Inf, NaN or +Inf, with System's exceptions }

  f := AValue - 1.0;
  hfsq := 0.5 * f * f;
  r := KernelLog1p(f);
  hi := ClearLow(f - hfsq);
  lo := (f - hi) - hfsq + r;
  y := k;
  LHigh := hi * InvLn10High;
  y2 := y * Log10Of2High;
  LLow := y * Log10Of2Low + (lo + hi) * InvLn10Low + lo * InvLn10High;
  w := y2 + LHigh;
  LLow := LLow + (y2 - w) + LHigh;
  Result := LLow + w;
end;

function Log2Double(AValue: Double): Double;
const
  InvLn2High = 1.4426950407214463;
  InvLn2Low = 1.6751713164886512e-10;
  InvLn2 = 1.4426950408889634074;
var
  k: Integer;
  f, hfsq, r, hi, lo, y, LHigh, LLow, w: Double;
begin
  if not SplitLog(AValue, k) then
    Exit(Ln(AValue) * InvLn2);

  f := AValue - 1.0;
  hfsq := 0.5 * f * f;
  r := KernelLog1p(f);
  hi := ClearLow(f - hfsq);
  lo := (f - hi) - hfsq + r;
  LHigh := hi * InvLn2High;
  LLow := (lo + hi) * InvLn2Low + lo * InvLn2High;
  y := k;
  w := y + LHigh;
  LLow := LLow + (y - w) + LHigh;
  Result := LLow + w;
end;

{ ---- hypot ---- }

function HypotEdge(X, Y: Double): Double; noinline;
const
  Up = 4.149515568880993e180;    { 2^600 }
  Down = 2.409919865102884e-181; { 2^-600 }
begin
  if IsInfinite(X) or IsInfinite(Y) then
    Exit(Infinity); { even with a NaN on the other side (C99) }
  if IsNan(X) or IsNan(Y) then
    Exit(X + Y);

  if X < Y then
    Exit(HypotEdge(Y, X));
  if Y = 0 then
    Exit(X);
  if X > 3.273390607896142e150 then { 2^500: the squares would overflow }
    Exit(Sqrt(Sqr(X * Down) + Sqr(Y * Down)) * Up);
  if X < 3.5082914001421e-136 then { 2^-450: the squares would lose bits }
    Exit(Sqrt(Sqr(X * Up) + Sqr(Y * Up)) * Down);

  Result := Sqrt(X * X + Y * Y);
end;

function HypotDouble(X, Y: Double): Double;
begin
  X := Abs(X);
  Y := Abs(Y);
  if (X < 3.273390607896142e150) and (Y < 3.273390607896142e150) and (X > 3.5082914001421e-136)
    and (Y > 3.5082914001421e-136) then
    Result := Sqrt(X * X + Y * Y)
  else
    Result := HypotEdge(X, Y);
end;

{$push}{$fputype avx2}
function HypotFmaDouble(X, Y: Double): Double;
begin
  X := Abs(X);
  Y := Abs(Y);
  if (X < 3.273390607896142e150) and (Y < 3.273390607896142e150) and (X > 3.5082914001421e-136)
    and (Y > 3.5082914001421e-136) then
    { the larger squared exactly: FMADouble(X, X, Y*Y) alone made Hypot(x, y) <> Hypot(y, x) in the last bit }
    Result := Sqrt(FMADouble(Max(X, Y), Max(X, Y), Sqr(Min(X, Y))))
  else
    Result := HypotEdge(X, Y);
end;
{$pop}
{$fputype sse64} { $pop leaves the FPU type alone, see HasFma }

{ ---- pow (fdlibm e_pow.c: log2(x) in extra precision, times y, then 2^z) ---- }

function PowDouble(X, Y: Double): Double;
const
  bp: array[0..1] of Double = (1.0, 1.5);
  dp_h: array[0..1] of Double = (0.0, 5.84962487220764160156e-01);
  dp_l: array[0..1] of Double = (0.0, 1.35003920212974897128e-08);
  two53 = 9007199254740992.0;
  huge = 1.0e300;
  tiny = 1.0e-300;
  L1 = 5.99999999999994648725e-01;
  L2 = 4.28571428578550184252e-01;
  L3 = 3.33333329818377432918e-01;
  L4 = 2.72728123808534006489e-01;
  L5 = 2.30660745775561754067e-01;
  L6 = 2.06975017800338417784e-01;
  P1 = 1.66666666666666019037e-01;
  P2 = -2.77777777770155933842e-03;
  P3 = 6.61375632143793436117e-05;
  P4 = -1.65339022054652515390e-06;
  P5 = 4.13813679705723846039e-08;
  lg2 = 6.93147180559945286227e-01;
  lg2_h = 6.93147182464599609375e-01;
  lg2_l = -1.90465429995776804525e-09;
  ovt = 8.0085662595372944372e-17;
  cp = 9.61796693925975554329e-01;
  cp_h = 9.61796700954437255859e-01;
  cp_l = -7.02846165095275826516e-09;
  ivln2 = 1.44269504088896338700e+00;
  ivln2_h = 1.44269502162933349609e+00;
  ivln2_l = 1.92596299112661746887e-08;
  thrd = 3.3333333333333331e-01;
var
  z, ax, z_h, z_l, p_h, p_l, y1, t1, t2, r, s, t, u, v, w: Double;
  ss, s2, s_h, s_l, t_h, t_l: Double;
  i, j, k, yisint, n, LUpper: Int32;
  hx, hy, ix, iy: Int32;
  lx, ly: UInt32;
begin
  hx := HighOf(X);
  lx := LowOf(X);
  hy := HighOf(Y);
  ly := LowOf(Y);
  ix := hx and $7FFFFFFF;
  iy := hy and $7FFFFFFF;

  if (UInt32(iy) or ly) = 0 then
    Exit(1.0);
  if (hx = $3FF00000) and (lx = 0) then
    Exit(1.0);
  if (ix > $7FF00000) or ((ix = $7FF00000) and (lx <> 0)) or (iy > $7FF00000) or ((iy = $7FF00000) and (ly <> 0)) then
    Exit(X + Y);

  { y an odd integer (1), an even one (2) or not an integer (0), needed when x < 0 }
  yisint := 0;
  if hx < 0 then
  begin
    if iy >= $43400000 then
      yisint := 2
    else if iy >= $3FF00000 then
    begin
      k := (iy shr 20) - $3FF;
      if k > 20 then
      begin
        j := Int32(ly shr (52 - k));
        if (UInt32(j) shl (52 - k)) = ly then
          yisint := 2 - (j and 1);
      end
      else if ly = 0 then
      begin
        j := iy shr (20 - k);
        if (j shl (20 - k)) = iy then
          yisint := 2 - (j and 1);
      end;
    end;
  end;

  if ly = 0 then
  begin
    if iy = $7FF00000 then { y = +-Inf }
    begin
      if ((ix - $3FF00000) or Int32(lx)) = 0 then
        Exit(1.0)
      else if ix >= $3FF00000 then
      begin
        if hy >= 0 then
          Exit(Y)
        else
          Exit(0.0);
      end
      else if hy < 0 then
        Exit(-Y)
      else
        Exit(0.0);
    end;
    if iy = $3FF00000 then
    begin
      if hy < 0 then
        Exit(1.0 / X)
      else
        Exit(X);
    end;
    if hy = $40000000 then
      Exit(X * X);
    if (hy = $3FE00000) and (hx >= 0) then
      Exit(Sqrt(X));
  end;

  ax := Abs(X);
  if lx = 0 then
    if (ix = $7FF00000) or (ix = 0) or (ix = $3FF00000) then
    begin
      z := ax;
      if hy < 0 then
        z := 1.0 / z;
      if hx < 0 then
      begin
        if ((ix - $3FF00000) or yisint) = 0 then
          z := (z - z) / (z - z)
        else if yisint = 1 then
          z := -z;
      end;
      Exit(z);
    end;

  n := Int32(UInt32(hx) shr 31) - 1;
  if (n or yisint) = 0 then
    Exit((X - X) / (X - X)); { negative ** non-integer }

  s := 1.0;
  if (n or (yisint - 1)) = 0 then
    s := -1.0;

  if iy > $41E00000 then { |y| > 2^31 }
  begin
    if iy > $43F00000 then
    begin
      if ix <= $3FEFFFFF then
      begin
        if hy < 0 then
          Exit(huge * huge)
        else
          Exit(tiny * tiny);
      end;
      if ix >= $3FF00000 then
      begin
        if hy > 0 then
          Exit(huge * huge)
        else
          Exit(tiny * tiny);
      end;
    end;
    if ix < $3FEFFFFF then
    begin
      if hy < 0 then
        Exit(s * huge * huge)
      else
        Exit(s * tiny * tiny);
    end;
    if ix > $3FF00000 then
    begin
      if hy > 0 then
        Exit(s * huge * huge)
      else
        Exit(s * tiny * tiny);
    end;
    t := ax - 1.0;
    w := (t * t) * (0.5 - t * (thrd - t * 0.25));
    u := ivln2_h * t;
    v := t * ivln2_l - w * ivln2;
    t1 := ClearLow(u + v);
    t2 := v - (t1 - u);
  end
  else
  begin
    n := 0;
    if ix < $00100000 then
    begin
      ax := ax * two53;
      n := n - 53;
      ix := HighOf(ax);
    end;
    n := n + ((ix shr 20) - $3FF);
    j := ix and $000FFFFF;
    ix := j or $3FF00000;
    { |x| < sqrt(3/2): k = 0; < sqrt(3): k = 1 (around 1.5); else k = 0 for x/2 - branchless, the interval is
      random for random input and a mispredicted branch here cost a third of the time }
    LUpper := Ord(j >= $BB67A);
    k := Ord(j > $3988E) - LUpper;
    n := n + LUpper;
    ix := ix - (LUpper shl 20);
    ax := WithHigh(ax, UInt32(ix));

    u := ax - bp[k];
    v := 1.0 / (ax + bp[k]);
    ss := u * v;
    s_h := ClearLow(ss);
    t_h := FromHigh(UInt32(((ix shr 1) or $20000000) + $00080000 + (k shl 18)));
    t_l := ax - (t_h - bp[k]);
    s_l := v * ((u - s_h * t_h) - s_h * t_l);
    s2 := ss * ss;
    r := s2 * s2 * (L1 + s2 * (L2 + s2 * (L3 + s2 * (L4 + s2 * (L5 + s2 * L6)))));
    r := r + s_l * (s_h + ss);
    s2 := s_h * s_h;
    t_h := ClearLow(3.0 + s2 + r);
    t_l := r - ((t_h - 3.0) - s2);
    u := s_h * t_h;
    v := s_l * t_h + t_l * ss;
    p_h := ClearLow(u + v);
    p_l := v - (p_h - u);
    z_h := cp_h * p_h;
    z_l := cp_l * p_h + p_l * cp + dp_l[k];
    t := n;
    t1 := ClearLow(((z_h + z_l) + dp_h[k]) + t);
    t2 := z_l - (((t1 - t) - dp_h[k]) - z_h);
  end;

  { (y1+y2)*(t1+t2) }
  y1 := ClearLow(Y);
  p_l := (Y - y1) * t1 + Y * t2;
  p_h := y1 * t1;
  z := p_l + p_h;
  j := HighOf(z);
  i := Int32(LowOf(z));
  if j >= $40900000 then { z >= 1024 }
  begin
    if ((j - $40900000) or i) <> 0 then
      Exit(s * huge * huge);
    if p_l + ovt > z - p_h then
      Exit(s * huge * huge);
  end
  else if (j and $7FFFFFFF) >= $4090CC00 then { z <= -1075 }
  begin
    if ((j - Int32($C090CC00)) or i) <> 0 then
      Exit(s * tiny * tiny);
    if p_l <= z - p_h then
      Exit(s * tiny * tiny);
  end;

  { 2^(p_h+p_l) }
  i := j and $7FFFFFFF;
  k := (i shr 20) - $3FF;
  n := 0;
  if i > $3FE00000 then
  begin
    n := j + ($00100000 shr (k + 1));
    k := ((n and $7FFFFFFF) shr 20) - $3FF;
    t := FromHigh(UInt32(n and not ($000FFFFF shr k)));
    n := ((n and $000FFFFF) or $00100000) shr (20 - k);
    if j < 0 then
      n := -n;
    p_h := p_h - t;
  end;
  t := ClearLow(p_l + p_h);
  u := t * lg2_h;
  v := (p_l - (t - p_h)) * lg2 + t * lg2_l;
  z := u + v;
  w := v - (z - u);
  t := z * z;
  t1 := z - t * (P1 + t * (P2 + t * (P3 + t * (P4 + t * P5))));
  r := (z * t1) / (t1 - 2.0) - (w + z * w);
  z := 1.0 - (r - z);
  j := HighOf(z);
  j := j + (n shl 20);
  if SarLongint(j, 20) <= 0 then
    z := LdExp(z, n)
  else
    z := WithHigh(z, UInt32(j));
  Result := s * z;
end;


{$ifndef FPC_MATH_HAS_TAN}
function tan(x : float) : float;
  begin
    Result:=TanDouble(x);
  end;
{$endif FPC_MATH_HAS_TAN}


{$ifndef FPC_MATH_HAS_COTAN}
function cotan(x : float) : float;
  begin
    Result:=CotanDouble(x);
  end;
{$endif FPC_MATH_HAS_COTAN}

function cot(x : float) : float; inline;
begin
  cot := cotan(x);
end;


procedure sincos(theta : single;out sinus,cosinus : single);
  var
    LSin, LCos: Double;
  begin
    SinCosDouble(theta,LSin,LCos);
    sinus:=LSin;
    cosinus:=LCos;
  end;


procedure sincos(theta : double;out sinus,cosinus : double);
  begin
    SinCosDouble(theta,sinus,cosinus);
  end;


{$if defined(FPC_HAS_TYPE_EXTENDED) and not defined(FPC_MATH_HAS_SINCOS_EXTENDED)}
procedure sincos(theta : extended;out sinus,cosinus : extended);
  begin
    sinus:=sin(theta);
    cosinus:=cos(theta);
  end;
{$endif}


function secant(x : float) : float; inline;
begin
  secant := 1 / cos(x);
end;


function cosecant(x : float) : float; inline;
begin
  cosecant := 1 / sin(x);
end;


function sec(x : float) : float; inline;
begin
  sec := secant(x);
end;


function csc(x : float) : float; inline;
begin
  csc := cosecant(x);
end;


{ arcsin and arccos functions from AMath library (C) Copyright 2009-2013 Wolfgang Ehrhardt }
function arcsin(x : Single) : Single;
begin
  arcsin:=arctan2(x,sqrt((1.0-x)*(1.0+x)));
end;


function arcsin(x : Double) : Double;
begin
  arcsin:=arctan2(x,sqrt((1.0-x)*(1.0+x)));
end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
function arcsin(x : Extended) : Extended;
begin
  arcsin:=arctan2(x,sqrt((1.0-x)*(1.0+x)));
end;
{$ENDIF}


function Arccos(x : Single) : Single;
begin
  arccos:=arctan2(sqrt((1.0-x)*(1.0+x)),x);
end;


function Arccos(x : Double) : Double;
begin
  arccos:=arctan2(sqrt((1.0-x)*(1.0+x)),x);
end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
function Arccos(x : Extended) : Extended;
begin
  arccos:=arctan2(sqrt((1.0-x)*(1.0+x)),x);
end;
{$ENDIF}


{$ifndef FPC_MATH_HAS_ARCTAN2}
{ C99 / IEEE 754 atan2: the sign of a zero counts (ArcTan2(-0, -1) = -pi, ArcTan2(+0, -1) = pi), the infinities
  give their quarter angles, NaN goes through }
function arctan2(y,x : float) : float;
  var
    LNegativeY, LNegativeX: Boolean;
  begin
    if (x<>x) or (y<>y) then
      Exit(x+y);
    LNegativeY:=PInt64(@y)^<0;
    LNegativeX:=PInt64(@x)^<0;
    if y=0 then
      begin
        if LNegativeX then
          result:=pi
        else
          result:=0.0;
      end
    else if x=0 then
      result:=pi/2
    else if IsInfinite(x) then
      begin
        if IsInfinite(y) then
          begin
            if LNegativeX then
              result:=3*pi/4
            else
              result:=pi/4;
          end
        else if LNegativeX then
          result:=pi
        else
          result:=0.0;
      end
    else if IsInfinite(y) then
      result:=pi/2
    else
      begin
        result:=ArcTan(abs(y/x));
        if LNegativeX then
          result:=pi-result;
      end;
    if LNegativeY then
      result:=-result;
  end;
{$endif FPC_MATH_HAS_ARCTAN2}

{ ---- hyperbolic functions ----

  sinh, tanh and their reciprocals lose digits near 0 as differences of exponentials, all of them for a tiny x: up
  to 1 they are x and a small correction from the series, whose terms have one sign and do not cancel. The
  exponential serves above 1. exp(x) overflows before sinh(x) = exp(x)/2 does, and exp(-x) loses bits before
  2*exp(-x) is subnormal: there the exponent is shifted by an integer (exact) and the factor makes up for it. }

const
  huge_double: double = 1e300;
  HyperbolicOverflow = 7.10475860073943942030E+0002; { above it sinh and cosh are past the largest Double }

{ sinh(x) - x for |x| <= 1 }
function SinhTail(const x: Double): Double; inline;
const
  S1 = 0.16666666666666666; { 1/3! }
  S2 = 0.008333333333333333; { 1/5! }
  S3 = 0.0001984126984126984; { 1/7! }
  S4 = 2.7557319223985893e-06; { 1/9! }
  S5 = 2.505210838544172e-08; { 1/11! }
  S6 = 1.6059043836821613e-10; { 1/13! }
  S7 = 7.647163731819816e-13; { 1/15! }
  S8 = 2.8114572543455206e-15; { 1/17! }
  S9 = 8.22063524662433e-18; { 1/19! }
var
  z: Double;
begin
  z := x * x;
  Result := x * z * (S1 + z * (S2 + z * (S3 + z * (S4 + z * (
    S5 + z * (S6 + z * (S7 + z * (S8 + z * S9))))))));
end;

{ cosh(x) - 1 for |x| <= 1 }
function CoshTail(const x: Double): Double; inline;
const
  C1 = 0.5; { 1/2! }
  C2 = 0.041666666666666664; { 1/4! }
  C3 = 0.001388888888888889; { 1/6! }
  C4 = 2.48015873015873e-05; { 1/8! }
  C5 = 2.755731922398589e-07; { 1/10! }
  C6 = 2.08767569878681e-09; { 1/12! }
  C7 = 1.1470745597729725e-11; { 1/14! }
  C8 = 4.779477332387385e-14; { 1/16! }
  C9 = 1.5619206968586225e-16; { 1/18! }
var
  z: Double;
begin
  z := x * x;
  Result := z * (C1 + z * (C2 + z * (C3 + z * (C4 + z * (
    C5 + z * (C6 + z * (C7 + z * (C8 + z * C9))))))));
end;

{ x*cosh(x) - sinh(x) for |x| <= 1 }
function TanhTail(const x: Double): Double; inline;
const
  T1 = 0.3333333333333333; { 2/3! }
  T2 = 0.03333333333333333; { 4/5! }
  T3 = 0.0011904761904761906; { 6/7! }
  T4 = 2.2045855379188714e-05; { 8/9! }
  T5 = 2.505210838544172e-07; { 10/11! }
  T6 = 1.9270852604185937e-09; { 12/13! }
  T7 = 1.0706029224547743e-11; { 14/15! }
  T8 = 4.498331606952833e-14; { 16/17! }
  T9 = 1.4797143443923793e-16; { 18/19! }
var
  z: Double;
begin
  z := x * x;
  Result := x * z * (T1 + z * (T2 + z * (T3 + z * (T4 + z * (
    T5 + z * (T6 + z * (T7 + z * (T8 + z * T9))))))));
end;

{ exp(a)/2 up to HyperbolicOverflow }
function HalfExp(const a: Double): Double;
const
  HalfExp3 = 10.042768461593834; { exp(3)/2 }
begin
  if a < 708 then
    Result := 0.5 * Exp(a)
  else
    Result := Exp(a - 3.0) * HalfExp3;
end;

{ 2*exp(-a) for a > 1, down to the smallest Double }
function TwiceExpNegated(const a: Double): Double;
const
  TwiceExpMinus64 = 3.207621781097276e-28; { 2*exp(-64) }
begin
  if a < 700 then
    Result := 2.0 / Exp(a)
  else
    Result := TwiceExpMinus64 / Exp(a - 64.0);
end;

function cosh(x : Single) : Single;
  begin
{$push}
{$checkfpuexceptions on}
     cosh:=cosh(Double(x));
{$pop}
  end;


function cosh(x : Double) : Double;
  var
     temp : ValReal;
  begin
     x:=abs(x);
     if x>HyperbolicOverflow then
{$push}
{$checkfpuexceptions on}
       exit(huge_double*huge_double);
{$pop}
     if x>20 then
       exit(HalfExp(x));
     temp:=exp(x);
{$push}
{$safefpuexceptions on}
     cosh:=0.5*(temp+1.0/temp);
{$pop}
  end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
function cosh(x : Extended) : Extended;
  var
     temp : ValReal;
  begin
     temp:=exp(x);
     cosh:=0.5*(temp+1.0/temp);
  end;
{$ENDIF}

function sinh(x : Single) : Single;
  begin
{$push}
{$checkfpuexceptions on}
     sinh:=sinh(Double(x));
{$pop}
  end;


function sinh(x : Double) : Double;
  var
     a,temp : Double;
  begin
     a:=abs(x);
     if a<=1 then
       begin
         if a<1e-9 then
           exit(x); { also -0.0 }
         exit(x+SinhTail(x));
       end;
     if a>HyperbolicOverflow then
{$push}
{$checkfpuexceptions on}
       exit(copysign(huge_double*huge_double,x));
{$pop}
     if a>20 then
       result:=HalfExp(a)
     else
       begin
         temp:=exp(a);
{$push}
{$safefpuexceptions on}
         result:=0.5*(temp-1.0/temp);
{$pop}
       end;
     if x<0 then
       result:=-result;
  end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
function sinh(x : Extended) : Extended;
  var
     temp : ValReal;
  begin
     temp:=exp(x);
     if temp=1 then
       exit(x);
     sinh:=0.5*(temp-1.0/temp);
  end;
{$ENDIF}

function tanh(x : Single) : Single;
  begin
    tanh:=tanh(Double(x));
  end;


function tanh(x : Double) : Double;
  var
    a,tmp : Double;
  begin
    a:=abs(x);
    if a<=1 then
      begin
        if a<1e-9 then
          exit(x);
        exit(x-TanhTail(x)/(1.0+CoshTail(x)));
      end;
    if a>20 then
      exit(sign(x));

    tmp:=exp(-2*a);
{$push}
{$safefpuexceptions on}
    result:=(1-tmp)/(1+tmp);
{$pop}
    if x<0 then
      result:=-result;
  end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
function tanh(x : Extended) : Extended;
  var
    tmp:Extended;
  begin
    if abs(x)>25 then
      begin
        result:=sign(x);
        exit;
      end;

    if x < 0 then
      begin
        tmp:=exp(2*x);
        if tmp=1 then
          exit(x);
        result:=(tmp-1)/(1+tmp)
      end
    else
      begin
        tmp:=exp(-2*x);
        if tmp=1 then
          exit(x);
        result:=(1-tmp)/(1+tmp)
      end;
  end;
{$ENDIF}

function SecH(const X: Single): Single;
begin
  SecH:=SecH(Double(X));
end;


function SecH(const X: Double): Double;
var
  a, Ex: Double;
begin
  //https://en.wikipedia.org/wiki/Hyperbolic_functions#Definitions
  //SecH = 2 / (e^X + e^-X)
  a:=abs(X);
  if a<=1 then
    exit(1/(1+CoshTail(X)));
  if a>20 then
    exit(TwiceExpNegated(a));
  Ex:=Exp(a);
{$push}
{$safefpuexceptions on}
  { = r - r/(e^2a + 1) with r = 2*e^-a: the second part is small }
  result:=2/Ex;
  result:=result-result*(1/(Ex*Ex+1));
{$pop}
end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
function SecH(const X: Extended): Extended;
var
  Ex: ValReal;
begin
  Ex:=Exp(X);
  SecH:=2/(Ex+1/Ex);
end;
{$ENDIF}
function CscH(const X: Single): Single;
begin
{$push}
{$checkfpuexceptions on}
  CscH:=CscH(Double(X));
{$pop}
end;


function CscH(const X: Double): Double;
var
  a, Ex: Double;
begin
  //CscH = 2 / (e^X - e^-X)
  a:=abs(X);
{$push}
{$checkfpuexceptions on}
{$safefpuexceptions on}
  if a<1e-9 then
    exit(1/X);
  if a<=1 then
    exit(1/(X+SinhTail(X)));
  if a>20 then
    result:=TwiceExpNegated(a)
  else
    begin
      Ex:=Exp(a);
      { = r + r/(e^2a - 1) with r = 2*e^-a: the second part is small }
      result:=2/Ex;
      result:=result+result*(1/(Ex*Ex-1));
    end;
  if X<0 then
    result:=-result;
{$pop}
end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
function CscH(const X: Extended): Extended;
var
  Ex: ValReal;
begin
  Ex:=Exp(X);
  CscH:=2/(Ex-1/Ex);
end;
{$ENDIF}
function CotH(const X: Single): Single;
begin
{$push}
{$checkfpuexceptions on}
  CotH:=CotH(Double(X));
{$pop}
end;


function CotH(const X: Double): Double;
var
  a, e2: Double;
begin
  a:=abs(X);
{$push}
{$checkfpuexceptions on}
{$safefpuexceptions on}
  if a<1e-9 then
    exit(1/X);
  if a<=1 then
    exit(1/X+TanhTail(X)/(X*(X+SinhTail(X))));
  e2:=exp(-2*a);
  result:=(1+e2)/(1-e2);
  if X<0 then
    result:=-result;
{$pop}
end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
function CotH(const X: Extended): Extended;
var
  e2: ValReal;
begin
  if x < 0 then begin
    e2:=exp(2*x);
    if e2=1 then
      exit(1/x);
    result:=(1+e2)/(e2-1)
  end
  else begin
    e2:=exp(-2*x);
    if e2=1 then
      exit(1/x);
    result:=(1+e2)/(1-e2)
  end;
end;
{$ENDIF}
function arccosh(x : float) : float; inline;
  begin
     arccosh:=arcosh(x);
  end;

function arcsinh(x : float) : float;inline;
  begin
     arcsinh:=arsinh(x);
  end;

function arctanh(x : float) : float;inline;
  begin
     arctanh:=artanh(x);
  end;

function arcosh(x : float) : float;
  begin
    if x>sqrt(MaxFloat)*0.5 then
      arcosh:=ln(x)+ln(2.0)
    else
      { This form keeps the subtraction accurate near one. }
      arcosh:=lnxp1((x-1.0)+sqrt((x-1.0)*(x+1.0)));
  end;

function arsinh(x : float) : float;
  var
    a,z: float;
  begin
    a:=abs(x);
    if a>sqrt(MaxFloat)*0.5 then
      z:=ln(a)+ln(2.0)
    else
      z:=lnxp1(a+(a/(hypot(1.0,a)+1.0))*a);
    { copysign ensures that arsinh(-Inf)=-Inf and arsinh(-0.0)=-0.0 }
    arsinh:=copysign(z,x);
  end;

function artanh(x : float) : float;
  begin
    artanh:=(lnxp1(x)-lnxp1(-x))*0.5;
  end;

function ArcSec(X: Single): Single;
begin
  ArcSec:=ArcCos(1/X);
end;
function ArcSec(X: Double): Double;
begin
  ArcSec:=ArcCos(1/X);
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcSec(X: Extended): Extended;
begin
  ArcSec:=ArcCos(1/X);
end;
{$ENDIF}

function ArcCsc(X: Single): Single;
begin
  ArcCsc:=ArcSin(1/X);
end;
function ArcCsc(X: Double): Double;
begin
  ArcCsc:=ArcSin(1/X);
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCsc(X: Extended): Extended;
begin
  ArcCsc:=ArcSin(1/X);
end;
{$ENDIF}

function ArcCot(X: Single): Single;
begin
  if x=0 then
    ArcCot:=0.5*pi
  else
    ArcCot:=ArcTan(1/X);
end;
function ArcCot(X: Double): Double;
begin
  begin
    if x=0 then
      ArcCot:=0.5*pi
    else
      ArcCot:=ArcTan(1/X);
  end;
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCot(X: Extended): Extended;
begin
  begin
    if x=0 then
      ArcCot:=0.5*pi
    else
      ArcCot:=ArcTan(1/X);
  end;
end;
{$ENDIF}

function ArcSecH(X : Single): Single;
begin
  ArcSecH:=ArcSecH(Double(X));
end;
function ArcSecH(X : Double): Double;
begin
  ArcSecH:=lnxp1(sqrt((1.0-X)*(1.0+X)))-ln(X);
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcSecH(X : Extended): Extended;
begin
  ArcSecH:=lnxp1(sqrt((1.0-X)*(1.0+X)))-ln(X);
end;
{$ENDIF}

function ArcCscH(X: Single): Single;
begin
  ArcCscH:=ArcCscH(Double(X));
end;
function ArcCscH(X: Double): Double;
var
  R: Float;
begin
  if (X<>0.0) and (abs(X)<=1.0/MaxDouble) then
    ArcCscH:=CopySign(ln(2.0)-ln(abs(X)),X)
  else
    begin
      R:=1.0/X;
      ArcCscH:=arsinh(R);
    end;
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCscH(X: Extended): Extended;
var
  R: Float;
begin
  if (X<>0.0) and (abs(X)<=1.0/MaxExtended) then
    ArcCscH:=CopySign(ln(2.0)-ln(abs(X)),X)
  else
    begin
      R:=1.0/X;
      ArcCscH:=arsinh(R);
    end;
end;
{$ENDIF}

function ArcCotH(X: Single): Single;
begin
  ArcCotH:=ArcCotH(Double(X));
end;
function ArcCotH(X: Double): Double;
begin
  { near 1, where the result grows, 1/X has lost what X-1 is; the subtraction is exact }
  ArcCotH:=copysign(0.5*lnxp1(2.0/(abs(X)-1.0)),X);
end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function ArcCotH(X: Extended): Extended;
begin
  ArcCotH:=artanh(1.0/X);
end;
{$ENDIF}

function hypot(x,y : float) : float;
  begin
    if HasFma then
      Result:=HypotFmaDouble(x,y)
    else
      Result:=HypotDouble(x,y);
  end;

function log10(x : float) : float;
  begin
    Result:=Log10Double(x);
  end;

{$ifndef FPC_MATH_HAS_LOG2}
function log2(x : float) : float;
  begin
    Result:=Log2Double(x);
  end;
{$endif FPC_MATH_HAS_LOG2}

function logn(n,x : float) : float;
  begin
     logn:=ln(x)/ln(n);
  end;

{ lnxp1 function from AMath library (C) Copyright 2009-2013 Wolfgang Ehrhardt }
function lnxp1(x : float) : float;
  var
    y: float;
  begin
    if (x>=4.0) then
      lnxp1:=ln(1.0+x)
    else
      begin
        y:=1.0+x;
        if (y=1.0) then
          lnxp1:=x
        else
          begin
            lnxp1:=ln(y);     { lnxp1(-1) = ln(0) = -Inf }
            if y>0.0 then
              lnxp1:=lnxp1+(x-(y-1.0))/y;
          end;
      end;
  end;

{ Ref: Boost, expm1.hpp }
function PolyEval(x: double; const a: array of double): double;
var
  i : sizeint;
begin
  result:=a[High(a)];
  for i:=High(a)-1 downto 0 do result:=result*x+a[i];
end;

function Hypot(x,y,z : float) : float;
  var
    m: float;
  begin
    x:=abs(x);
    y:=abs(y);
    z:=abs(z);
    if IsInfinite(x) or IsInfinite(y) or IsInfinite(z) then
      Exit(Infinity);
    m:=x;
    if y>m then
      m:=y;
    if z>m then
      m:=z;
    if (m=0) or (m<>m) then
      Exit(x+y+z);
    x:=x/m;
    y:=y/m;
    z:=z/m;
    Result:=m*sqrt(x*x+y*y+z*z);
  end;

function Poly(const X: Single; const Coefficients: array of Single): Single;
  var
    I: Integer;
  begin
    Result:=0;
    for I:=High(Coefficients) downto 0 do
      Result:=Result*X+Coefficients[I];
  end;

function Poly(const X: Double; const Coefficients: array of Double): Double;
  var
    I: Integer;
  begin
    Result:=0;
    for I:=High(Coefficients) downto 0 do
      Result:=Result*X+Coefficients[I];
  end;

function ExpM1(x : double) : double;
const
  P: array[0..5] of double = (
    -2.8127670288085937500E-2,
    +5.1278186299064532072E-1,
    -6.3100290693501981387E-2,
    +1.1638457975729295593E-2,
    -5.2143390687520998431E-4,
    +2.1491399776965686808E-5);
  Q: array[0..5] of double = (
    +1.0000000000000000000,
    -4.5442309511354755935E-1,
    +9.0850389570911710413E-2,
    -1.0088963629815501238E-2,
    +6.3003407478692265934E-4,
    -1.7976570003654402936E-5);
var
  a : double;
begin
  a:=abs(x);
  if a>0.5 then
    result:=exp(x)-1.0
  else if a<3e-16 then
    result:=x
  else
    result:=x*double(0.10281276702880859e1)+x*(PolyEval(x,P)/PolyEval(x,Q));
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function PolyEval(x: extended; const a: array of extended): extended;
var
  i : sizeint;
begin
  result:=a[High(a)];
  for i:=High(a)-1 downto 0 do result:=result*x+a[i];
end;

function ExpM1(x : extended) : extended;
const
  P: array[0..9] of extended = (
    -0.28127670288085937499999999999999999854e-1,
    +0.51278156911210477556524452177540792214e0,
    -0.63263178520747096729500254678819588223e-1,
    +0.14703285606874250425508446801230572252e-1,
    -0.8675686051689527802425310407898459386e-3,
    +0.88126359618291165384647080266133492399e-4,
    -0.25963087867706310844432390015463138953e-5,
    +0.14226691087800461778631773363204081194e-6,
    -0.15995603306536496772374181066765665596e-8,
    +0.45261820069007790520447958280473183582e-10);
  Q: array[0..10] of extended = (
    +1,
    -0.45441264709074310514348137469214538853e0,
    +0.96827131936192217313133611655555298106e-1,
    -0.12745248725908178612540554584374876219e-1,
    +0.11473613871583259821612766907781095472e-2,
    -0.73704168477258911962046591907690764416e-4,
    +0.34087499397791555759285503797256103259e-5,
    -0.11114024704296196166272091230695179724e-6,
    +0.23987051614110848595909588343223896577e-8,
    -0.29477341859111589208776402638429026517e-10,
    +0.13222065991022301420255904060628100924e-12);
var
  a : extended;
begin
  a:=abs(x);
  if a>0.5 then
    result:=exp(x)-1
  else if a<2e-19 then
    result:=x
  else
    result:=x*extended(0.10281276702880859375e1)+x*(PolyEval(x,P)/PolyEval(x,Q));
end;
{$endif}


function power(base,exponent : float) : float;
  begin
    if Exponent=0.0 then
      result:=1.0
    else if (base=0.0) and (exponent>0.0) then
      result:=0.0
    else if (frac(exponent)=0.0) and (abs(exponent)<=maxint) then
      result:=intpower(base,trunc(exponent))
    else if base<0 then
      result:=NaN { a negative base has no real fractional power, as Delphi }
    else
      result:=PowDouble(base,exponent);
  end;


{ 2^AExponent for -1022 <= AExponent <= 1023, exactly }
function PowerOfTwo(AExponent: Integer): Double; inline;
  var
    LBits: UInt64;
  begin
    LBits:=UInt64(AExponent+1023) shl 52;
    Result:=PDouble(@LBits)^;
  end;

{ keeps a double-double inside 2^-400..2^400, where Dekker's split cannot overflow and the low half cannot
  underflow; the power of two taken out goes to AScale }
procedure KeepInRange(var hi, lo: Double; var AScale: Int64); inline;
  var
    LExponent: Integer;
    LFactor: Double;
  begin
    if (abs(hi)>2.5822498780869086e+120) or (abs(hi)<3.8725919148493183e-121) then
      begin
        { hi to [1,2), or [2,4) from the top binade: 2^-1023 is not a normal double (PowerOfTwo gave 0, and
          IntPower(1.7e308, 1) = 0) }
        LExponent:=Min(Integer((PUInt64(@hi)^ shr 52) and $7FF)-1023,1022);
        LFactor:=PowerOfTwo(-LExponent);
        hi:=hi*LFactor;
        lo:=lo*LFactor;
        Inc(AScale,LExponent);
      end;
  end;

{ AValue*2^AScale with one rounding (into the subnormals too) and the overflow/underflow flags of a multiply }
function ScaleByPowerOfTwo(AValue: Double; AScale: Int64): Double;
  var
    LExponent: Integer;
  begin
    if (AValue=0) or (AValue-AValue<>0) then
      exit(AValue);
    { AValue to [1,2) first, so the scaling below is exact until its last multiply }
    LExponent:=Integer((PUInt64(@AValue)^ shr 52) and $7FF)-1023;
    if LExponent=-1023 then
      begin
        AValue:=AValue*PowerOfTwo(600);
        Dec(AScale,600);
        LExponent:=Integer((PUInt64(@AValue)^ shr 52) and $7FF)-1023;
      end;
    AValue:=AValue*PowerOfTwo(-LExponent);
    Inc(AScale,LExponent);
    if AScale>1023 then
      Result:=AValue*PowerOfTwo(1023)*PowerOfTwo(Integer(Min(AScale-1023,Int64(1023))))
    else if AScale>=-1022 then
      Result:=AValue*PowerOfTwo(Integer(AScale))
    else
      Result:=AValue*PowerOfTwo(-1022)*PowerOfTwo(Integer(Max(AScale+1022,Int64(-1022))));
  end;


{ the product a*b as hi+lo exactly (Dekker; no FMA needed) }
procedure TwoProduct(a, b: Double; out hi, lo: Double); inline;
  const
    Split = 134217729.0; { 2^27+1 }
  var
    t, ah, al, bh, bl: Double;
  begin
    hi:=a*b;
    t:=Split*a;
    ah:=t-(t-a);
    al:=a-ah;
    t:=Split*b;
    bh:=t-(t-b);
    bl:=b-bh;
    lo:=((ah*bh-hi)+ah*bl+al*bh)+al*bl;
  end;

{ (ahi+alo)*(bhi+blo) in double-double }
procedure MultiplyDD(ahi, alo, bhi, blo: Double; out rhi, rlo: Double); inline;
  var
    p, e, s: Double;
  begin
    TwoProduct(ahi,bhi,p,e);
    e:=e+(ahi*blo+alo*bhi);
    s:=p+e;
    rlo:=e-(s-p);
    rhi:=s;
  end;

{ MultiplyDD with the exact product from FMA (the same bits as Dekker's) }
{$push}
{$fputype avx2}
procedure MultiplyDDFma(ahi, alo, bhi, blo: Double; out rhi, rlo: Double); inline;
  var
    p, e, s: Double;
  begin
    p:=ahi*bhi;
    e:=FMADouble(ahi,bhi,-p);
    e:=e+(ahi*blo+alo*bhi);
    s:=p+e;
    rlo:=e-(s-p);
    rhi:=s;
  end;
{$pop}
{$fputype sse64}

{ base^magnitude as value*2^AScale: double-double squaring with Dekker's products, kept inside 2^+-400 (the
  power of two goes to AScale), then rounded; a negative exponent takes the reciprocal with its residual, so the
  one division adds no error of its own }
{ base^magnitude when no step can leave 2^+-400 (the caller checks): the loop without the range keeping }
function PowerDDSplitInRange(base: Double; magnitude: cardinal; negative: Boolean): Double;
  var
    rhi, rlo, bhi, blo, q, p, pl: Double;
  begin
    rhi:=1.0;
    rlo:=0.0;
    bhi:=base;
    blo:=0.0;
    while magnitude<>0 do
      begin
        if magnitude and 1<>0 then
          MultiplyDD(rhi,rlo,bhi,blo,rhi,rlo);
        magnitude:=magnitude shr 1;
        if magnitude<>0 then
          MultiplyDD(bhi,blo,bhi,blo,bhi,blo);
      end;
    if negative then
      begin
        q:=1.0/rhi;
        TwoProduct(q,rhi,p,pl);
        Result:=q+q*(((1.0-p)-pl)-q*rlo);
      end
    else
      Result:=rhi+rlo;
  end;

procedure PowerDDSplit(base: Double; magnitude: cardinal; negative: Boolean; out value: Double; out AScale: Int64);
  var
    rhi, rlo, bhi, blo, q, p, pl: Double;
    LBaseScale: Int64;
  begin
    rhi:=1.0;
    rlo:=0.0;
    AScale:=0;
    bhi:=base;
    blo:=0.0;
    LBaseScale:=0;
    KeepInRange(bhi,blo,LBaseScale);
    while magnitude<>0 do
      begin
        if magnitude and 1<>0 then
          begin
            MultiplyDD(rhi,rlo,bhi,blo,rhi,rlo);
            Inc(AScale,LBaseScale);
            KeepInRange(rhi,rlo,AScale);
          end;
        magnitude:=magnitude shr 1;
        if magnitude<>0 then
          begin
            MultiplyDD(bhi,blo,bhi,blo,bhi,blo);
            LBaseScale:=LBaseScale*2;
            KeepInRange(bhi,blo,LBaseScale);
          end;
      end;
    if negative then
      begin
        q:=1.0/rhi;
        TwoProduct(q,rhi,p,pl);
        value:=q+q*(((1.0-p)-pl)-q*rlo);
        AScale:=-AScale;
      end
    else
      value:=rhi+rlo;
  end;

{ the same with FMA (one instruction for the product's low half): Haswell and later. The high half is the plain
  rounded product and the low half gathers the errors, not renormalized (it stays within a few ulps of the
  high one), so the high chain is one multiply a step }
{$push}
{$fputype avx2}
function PowerDDFmaInRange(base: Double; magnitude: cardinal; negative: Boolean): Double;
  var
    rhi, rlo, bhi, blo, p, q: Double;
  begin
    rhi:=1.0;
    rlo:=0.0;
    bhi:=base;
    blo:=0.0;
    while magnitude<>0 do
      begin
        if magnitude and 1<>0 then
          begin
            p:=rhi*bhi;
            rlo:=FMADouble(rhi,bhi,-p)+(rhi*blo+rlo*bhi);
            rhi:=p;
          end;
        magnitude:=magnitude shr 1;
        if magnitude<>0 then
          begin
            p:=bhi*bhi;
            blo:=FMADouble(bhi,bhi,-p)+2*(bhi*blo);
            bhi:=p;
          end;
      end;
    if negative then
      begin
        q:=1.0/rhi;
        Result:=q+q*(FMADouble(-q,rhi,1.0)-q*rlo);
      end
    else
      Result:=rhi+rlo;
  end;

procedure PowerDDFma(base: Double; magnitude: cardinal; negative: Boolean; out value: Double; out AScale: Int64);
  var
    rhi, rlo, bhi, blo, p, q: Double;
    LBaseScale: Int64;
  begin
    rhi:=1.0;
    rlo:=0.0;
    AScale:=0;
    bhi:=base;
    blo:=0.0;
    LBaseScale:=0;
    KeepInRange(bhi,blo,LBaseScale);
    while magnitude<>0 do
      begin
        if magnitude and 1<>0 then
          begin
            p:=rhi*bhi;
            rlo:=FMADouble(rhi,bhi,-p)+(rhi*blo+rlo*bhi);
            rhi:=p;
            Inc(AScale,LBaseScale);
            KeepInRange(rhi,rlo,AScale);
          end;
        magnitude:=magnitude shr 1;
        if magnitude<>0 then
          begin
            p:=bhi*bhi;
            blo:=FMADouble(bhi,bhi,-p)+2*(bhi*blo);
            bhi:=p;
            LBaseScale:=LBaseScale*2;
            KeepInRange(bhi,blo,LBaseScale);
          end;
      end;
    if negative then
      begin
        q:=1.0/rhi;
        value:=q+q*(FMADouble(-q,rhi,1.0)-q*rlo);
        AScale:=-AScale;
      end
    else
      value:=rhi+rlo;
  end;
{$pop}
{ $pop does not restore the FPU type (docs\compiler-backlog.md): back to the default by hand, or every
  function below comes out as AVX code and faults on CPUs without it }
{$fputype sse64}


{ base^exponent with the square-and-multiply loop in double-double (about 106 bits) and the binary exponent kept
  apart, so the error stays near one rounding for any exponent and any result, subnormal ones included:
  1.0045^360 is 5.034760199013601 (a plain loop: ..0134842, 20 ulps off), IntPower(10, -2) = 0.01 }
function intpower(base : float;exponent : longint) : float;
  var
    magnitude: cardinal;
    value, plain: Double;
    LScale: Int64;
    LExponent: Integer;
  begin
    if exponent<0 then
      magnitude:=cardinal(-int64(exponent))
    else
      magnitude:=cardinal(exponent);
    if (base=0) or (base-base<>0) then
      begin
        { zero, Inf, NaN: the plain loop gives their rules (0^-n divides by zero, as before) }
        plain:=1.0;
        while magnitude<>0 do
          begin
            if magnitude and 1<>0 then
              plain:=plain*base;
            magnitude:=magnitude shr 1;
            if magnitude<>0 then
              base:=sqr(base);
          end;
        if exponent<0 then
          plain:=1.0/plain;
        exit(plain);
      end;

    { |base| < 2^(e+1) and >= 2^e: no step leaves 2^+-400 while max(|e|,|e+1|)*magnitude < 400 - nearly every
      call, and the loop without the range keeping is three times faster }
    LExponent:=Integer((PUInt64(@base)^ shr 52) and $7FF)-1023;
    if (LExponent>-1023) and (UInt64(Max(Abs(LExponent),Abs(LExponent+1)))*magnitude<400) then
      begin
        if HasFma then
          Exit(PowerDDFmaInRange(base,magnitude,exponent<0))
        else
          Exit(PowerDDSplitInRange(base,magnitude,exponent<0));
      end;

    if HasFma then
      PowerDDFma(base,magnitude,exponent<0,value,LScale)
    else
      PowerDDSplit(base,magnitude,exponent<0,value,LScale);
    Result:=ScaleByPowerOfTwo(value,LScale);
  end;


operator ** (base,exponent : float) e: float; inline;
  begin
    e:=power(base,exponent);
  end;


operator ** (base,exponent : int64) res: int64;
begin
  if exponent<0 then
    begin
      if base<=0 then
        raise EInvalidArgument.Create('Non-positive base with negative exponent in **');
      if base=1 then
        res:=1
      else
        res:=0;
      exit;
    end;
  res:=1;
  while exponent<>0 do
    begin
      if exponent and 1<>0 then
        res:=res*base;
      exponent:=exponent shr 1;
      base:=base*base;
    end;
end;


procedure RaiseOutOfRange(x: float; const ATypeName: string); noinline;
  begin
    raise ERangeError.CreateFmt('%g is outside the %s range',[x,ATypeName]);
  end;

{ past the result type, ERangeError (Delphi's wraps: Floor(3e9) = -1294967296); NaN too }
function ceil64(x: float): Int64;
  begin
    if not (abs(x)<9.2233720368547758E18) then
      RaiseOutOfRange(x,'Int64');
    Result:=Trunc(x);
    if x>Result then
      Inc(Result);
  end;


function ceil(x : float) : integer;
  var
    r: Int64;
  begin
    r:=ceil64(x);
    if (r<Low(Integer)) or (r>High(Integer)) then
      RaiseOutOfRange(x,'Integer');
    Result:=r;
  end;


function floor64(x: float): Int64;
  begin
    if not (abs(x)<9.2233720368547758E18) then
      RaiseOutOfRange(x,'Int64');
    Result:=Trunc(x);
    if x<Result then
      Dec(Result);
  end;


function floor(x : float) : integer;
  var
    r: Int64;
  begin
    r:=floor64(x);
    if (r<Low(Integer)) or (r>High(Integer)) then
      RaiseOutOfRange(x,'Integer');
    Result:=r;
  end;


{ Divide an unsigned significand by 2**Shift and round the final result to
  nearest, ties to even.  Shift is proven to be in 1..63 by the caller;
  binary80 handles its distinct Shift=64 boundary before calling here. }
function RoundedShiftRightToEven(M: QWord; Shift: Integer): QWord; inline;
var
  Half, Remainder: QWord;
begin
  Result:=M shr Shift;
  Half:=QWord(1) shl (Shift-1);
  Remainder:=M and ((QWord(1) shl Shift)-1);
  if (Remainder>Half) or ((Remainder=Half) and Odd(Result)) then
    Inc(Result);
end;

procedure Frexp(X: single; out Mantissa: single; out Exponent: integer);
  var
    M: uint32;
    E, ExtraE: int32;
  begin
    Mantissa := X;
    E := TSingleRec(X).Exp;
    if (E > 0) and (E < 2 * TSingleRec.Bias + 1) then
    begin
      // Normal.
      TSingleRec(Mantissa).Exp := TSingleRec.Bias - 1;
      Exponent := E - (TSingleRec.Bias - 1);
      exit;
    end;
    if E = 0 then
    begin
      M := TSingleRec(X).Frac;
      if M <> 0 then
      begin
        // Subnormal.
        ExtraE := 23 - BsrDWord(M);
        TSingleRec(Mantissa).Frac := M shl ExtraE; // "and (1 shl 23 - 1)" required to remove starting 1, but .SetFrac already does it.
        TSingleRec(Mantissa).Exp  := TSingleRec.Bias - 1;
        Exponent := -TSingleRec.Bias + 2 - ExtraE;
        exit;
      end;
    end;
    // ±0, ±Inf, NaN.
    Exponent := 0;
  end;


function Ldexp(X: single; p: integer): single;
var
  Bits, SignBits: DWord;
  M: QWord;
  E, ExtraE, Unbiased, Shift: Integer;
begin
  Bits:=TSingleRec(X).Data;
  SignBits:=Bits and $80000000;
  E:=(Bits shr 23) and $ff;
  M:=Bits and $7fffff;
  if E=0 then
    begin
      if M=0 then
        exit(X);
      ExtraE:=23-BsrDWord(DWord(M));
      M:=M shl ExtraE;
      Unbiased:=1-TSingleRec.Bias-ExtraE;
    end
  else
    begin
      if E=$ff then
        exit(X);
      M:=M or QWord(1) shl 23;
      Unbiased:=E-TSingleRec.Bias;
    end;

  if p>TSingleRec.Bias-Unbiased then
    begin
      TSingleRec(Result).Data:=SignBits or $7f800000;
      exit;
    end;
  if p<1-TSingleRec.Bias-24-Unbiased then
    begin
      TSingleRec(Result).Data:=SignBits;
      exit;
    end;
  Inc(Unbiased,p);
  if Unbiased>=1-TSingleRec.Bias then
    TSingleRec(Result).Data:=SignBits or (DWord(Unbiased+TSingleRec.Bias) shl 23) or
      DWord(M and $7fffff)
  else
    begin
      Shift:=1-TSingleRec.Bias-Unbiased;
      M:=RoundedShiftRightToEven(M,Shift);
      if M=QWord(1) shl 23 then
        TSingleRec(Result).Data:=SignBits or $00800000
      else
        TSingleRec(Result).Data:=SignBits or DWord(M);
    end;
end;

procedure Frexp(X: double; out Mantissa: double; out Exponent: integer);
  var
    M: uint64;
    E, ExtraE: int32;
  begin
    Mantissa := X;
    E := TDoubleRec(X).Exp;
    if (E > 0) and (E < 2 * TDoubleRec.Bias + 1) then
    begin
      // Normal.
      TDoubleRec(Mantissa).Exp := TDoubleRec.Bias - 1;
      Exponent := E - (TDoubleRec.Bias - 1);
      exit;
    end;
    if E = 0 then
    begin
      M := TDoubleRec(X).Frac;
      if M <> 0 then
      begin
        // Subnormal.
        ExtraE := 52 - BsrQWord(M);
        TDoubleRec(Mantissa).Frac := M shl ExtraE; // "and (1 shl 52 - 1)" required to remove starting 1, but .SetFrac already does it.
        TDoubleRec(Mantissa).Exp  := TDoubleRec.Bias - 1;
        Exponent := -TDoubleRec.Bias + 2 - ExtraE;
        exit;
      end;
    end;
    // ±0, ±Inf, NaN.
    Exponent := 0;
  end;

function Ldexp(X: double; p: integer): double;
var
  Bits, SignBits, M: QWord;
  E, ExtraE, Unbiased, Shift: Integer;
begin
  Bits:=TDoubleRec(X).Data;
  SignBits:=Bits and QWord($8000000000000000);
  E:=Integer((Bits shr 52) and $7ff);
  M:=Bits and QWord($000fffffffffffff);
  if E=0 then
    begin
      if M=0 then
        exit(X);
      ExtraE:=52-BsrQWord(M);
      M:=M shl ExtraE;
      Unbiased:=1-TDoubleRec.Bias-ExtraE;
    end
  else
    begin
      if E=$7ff then
        exit(X);
      M:=M or QWord(1) shl 52;
      Unbiased:=E-TDoubleRec.Bias;
    end;

  if p>TDoubleRec.Bias-Unbiased then
    begin
      TDoubleRec(Result).Data:=SignBits or QWord($7ff0000000000000);
      exit;
    end;
  if p<1-TDoubleRec.Bias-53-Unbiased then
    begin
      TDoubleRec(Result).Data:=SignBits;
      exit;
    end;
  Inc(Unbiased,p);
  if Unbiased>=1-TDoubleRec.Bias then
    TDoubleRec(Result).Data:=SignBits or (QWord(Unbiased+TDoubleRec.Bias) shl 52) or
      (M and QWord($000fffffffffffff))
  else
    begin
      Shift:=1-TDoubleRec.Bias-Unbiased;
      M:=RoundedShiftRightToEven(M,Shift);
      if M=QWord(1) shl 52 then
        TDoubleRec(Result).Data:=SignBits or QWord($0010000000000000)
      else
        TDoubleRec(Result).Data:=SignBits or M;
    end;
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
procedure Frexp(X: extended; out Mantissa: extended; out Exponent: integer);
  var
    M: uint64;
    E, ExtraE: int32;
  begin
    Mantissa := X;
    E := TExtended80Rec(X).Exp;
    if (E > 0) and (E < 2 * TExtended80Rec.Bias + 1) then
    begin
      // Normal.
      TExtended80Rec(Mantissa).Exp := TExtended80Rec.Bias - 1;
      Exponent := E - (TExtended80Rec.Bias - 1);
      exit;
    end;
    if E = 0 then
    begin
      M := TExtended80Rec(X).Frac;
      if M <> 0 then
      begin
        // Subnormal. Extended has explicit starting 1.
        ExtraE := 63 - BsrQWord(M);
        TExtended80Rec(Mantissa).Frac := M shl ExtraE;
        TExtended80Rec(Mantissa).Exp  := TExtended80Rec.Bias - 1;
        Exponent := -TExtended80Rec.Bias + 2 - ExtraE;
        exit;
      end;
    end;
    // ±0, ±Inf, NaN.
    Exponent := 0;
  end;

function Ldexp(X: extended; p: integer): extended;
var
  Input, Output: TExtended80Rec;
  M: QWord;
  SignBits: Word;
  E, ExtraE, Unbiased, Shift: Integer;
begin
  Input.Value:=X;
  SignBits:=Input._Exp and $8000;
  E:=Input._Exp and $7fff;
  M:=Input.Frac;
  if E=0 then
    begin
      if M=0 then
        exit(X);
      ExtraE:=63-BsrQWord(M);
      M:=M shl ExtraE;
      Unbiased:=1-TExtended80Rec.Bias-ExtraE;
    end
  else
    begin
      if E=$7fff then
        exit(X);
      Unbiased:=E-TExtended80Rec.Bias;
    end;

  if p>TExtended80Rec.Bias-Unbiased then
    begin
      Output._Exp:=SignBits or $7fff;
      Output.Frac:=QWord(1) shl 63;
      exit(Output.Value);
    end;
  if p<1-TExtended80Rec.Bias-64-Unbiased then
    begin
      Output._Exp:=SignBits;
      Output.Frac:=0;
      exit(Output.Value);
    end;
  Inc(Unbiased,p);
  if Unbiased>=1-TExtended80Rec.Bias then
    begin
      Output._Exp:=SignBits or Word(Unbiased+TExtended80Rec.Bias);
      Output.Frac:=M;
    end
  else
    begin
      Shift:=1-TExtended80Rec.Bias-Unbiased;
      if Shift=64 then
        begin
          if M>QWord($8000000000000000) then
            M:=1
          else
            M:=0;
        end
      else
        M:=RoundedShiftRightToEven(M,Shift);
      Output._Exp:=SignBits or Word(M shr 63);
      Output.Frac:=M;
    end;
  Result:=Output.Value;
end;
{$endif}

const
  { Cutoff for https://en.wikipedia.org/wiki/Pairwise_summation; sums of at least this many elements are split in two halves. }
  RecursiveSumThreshold=12;

function FloatExceptionsUnmasked(const Exceptions: TFPUExceptionMask): Boolean; forward;
function NormUnmaskedSingle(const data: PSingle; const N: Integer): Float; forward;
function NormUnmaskedDouble(const data: PDouble; const N: Integer): Float; forward;
{$ifdef FPC_HAS_TYPE_EXTENDED}
function NormUnmaskedExtended(const data: PExtended; const N: Integer): Float; forward;
{$endif}

{ pairwise summation down to blocks of SumBlockSize, a block in four interleaved running sums (independent
  additions, so the adds overlap): numpy's scheme - the error stays O(log n), four times the speed of pairwise
  down to 12 }
const
  SumBlockSize = 128;
  { the variance's squares are all positive, so their rounding errors add up instead of cancelling: within a block
    they go in sub-blocks of this size, added pairwise (whole blocks: 5.8 eps of the sum, sub-blocks: 2.3) }
  SquaresSubBlockSize = 32;

function SumBlock(const data: PDouble; N: SizeInt): Double;
  var
    s0, s1, s2, s3: Double;
    i: SizeInt;
  begin
    s0:=0;
    s1:=0;
    s2:=0;
    s3:=0;
    i:=0;
    while i<=N-4 do
      begin
        s0:=s0+data[i];
        s1:=s1+data[i+1];
        s2:=s2+data[i+2];
        s3:=s3+data[i+3];
        Inc(i,4);
      end;
    while i<N do
      begin
        s0:=s0+data[i];
        Inc(i);
      end;
    Result:=(s0+s1)+(s2+s3);
  end;

function SumBlock(const data: PSingle; N: SizeInt): Double;
  var
    s0, s1, s2, s3: Double;
    i: SizeInt;
  begin
    s0:=0;
    s1:=0;
    s2:=0;
    s3:=0;
    i:=0;
    while i<=N-4 do
      begin
        s0:=s0+data[i];
        s1:=s1+data[i+1];
        s2:=s2+data[i+2];
        s3:=s3+data[i+3];
        Inc(i,4);
      end;
    while i<N do
      begin
        s0:=s0+data[i];
        Inc(i);
      end;
    Result:=(s0+s1)+(s2+s3);
  end;

function SquaresBlock(const data: PDouble; N: SizeInt): Double;
  { positive terms: their errors add up, so sub-blocks added pairwise (as VarianceBlock) }
  var
    s0, s1, s2, s3: Double;
    parts: array[0..SumBlockSize div SquaresSubBlockSize-1] of Double;
    i, stop, part: SizeInt;
  begin
    for part:=0 to High(parts) do
      parts[part]:=0;
    i:=0;
    part:=0;
    while i<N do
      begin
        stop:=i+SquaresSubBlockSize;
        if stop>N then
          stop:=N;
        s0:=0;
        s1:=0;
        s2:=0;
        s3:=0;
        while i<=stop-4 do
          begin
            s0:=s0+sqr(data[i]);
            s1:=s1+sqr(data[i+1]);
            s2:=s2+sqr(data[i+2]);
            s3:=s3+sqr(data[i+3]);
            Inc(i,4);
          end;
        while i<stop do
          begin
            s0:=s0+sqr(data[i]);
            Inc(i);
          end;
        parts[part]:=(s0+s1)+(s2+s3);
        Inc(part);
      end;
    Result:=(parts[0]+parts[1])+(parts[2]+parts[3]);
  end;

function SquaresBlock(const data: PSingle; N: SizeInt): Double;
  { positive terms: their errors add up, so sub-blocks added pairwise (as VarianceBlock) }
  var
    s0, s1, s2, s3: Double;
    parts: array[0..SumBlockSize div SquaresSubBlockSize-1] of Double;
    i, stop, part: SizeInt;
  begin
    for part:=0 to High(parts) do
      parts[part]:=0;
    i:=0;
    part:=0;
    while i<N do
      begin
        stop:=i+SquaresSubBlockSize;
        if stop>N then
          stop:=N;
        s0:=0;
        s1:=0;
        s2:=0;
        s3:=0;
        while i<=stop-4 do
          begin
            s0:=s0+sqr(Double(data[i]));
            s1:=s1+sqr(Double(data[i+1]));
            s2:=s2+sqr(Double(data[i+2]));
            s3:=s3+sqr(Double(data[i+3]));
            Inc(i,4);
          end;
        while i<stop do
          begin
            s0:=s0+sqr(Double(data[i]));
            Inc(i);
          end;
        parts[part]:=(s0+s1)+(s2+s3);
        Inc(part);
      end;
    Result:=(parts[0]+parts[1])+(parts[2]+parts[3]);
  end;

function mean(const data : array of Single) : float;

  begin
     Result:=Mean(PSingle(@data[0]),High(Data)+1);
  end;

{ a block's x-mu in four running sums as SumBlock; VarianceBlock adds them in the same order, so Mean and
  MeanAndStdDev get the same bits }
function DeviationBlock(const data: PSingle; N: SizeInt; mu: Double): Double;
  var
    s0, s1, s2, s3: Double;
    i: SizeInt;
  begin
    s0:=0;
    s1:=0;
    s2:=0;
    s3:=0;
    i:=0;
    while i<=N-4 do
      begin
        s0:=s0+(data[i]-mu);
        s1:=s1+(data[i+1]-mu);
        s2:=s2+(data[i+2]-mu);
        s3:=s3+(data[i+3]-mu);
        Inc(i,4);
      end;
    while i<N do
      begin
        s0:=s0+(data[i]-mu);
        Inc(i);
      end;
    Result:=(s0+s1)+(s2+s3);
  end;

{ the squares and the sum of x-mu: the sums of x-mu exactly as DeviationBlock's, the squares in sub-blocks }
procedure VarianceBlock(const data: PSingle; N: SizeInt; mu: Double; out squares, deviations: Double);
  var
    s0, s1, s2, s3, d0, d1, d2, d3, d: Double;
    parts: array[0..SumBlockSize div SquaresSubBlockSize-1] of Double;
    i, stop, part: SizeInt;
  begin
    d0:=0;
    d1:=0;
    d2:=0;
    d3:=0;
    for part:=0 to High(parts) do
      parts[part]:=0;
    i:=0;
    part:=0;
    while i<N do
      begin
        stop:=i+SquaresSubBlockSize;
        if stop>N then
          stop:=N;
        s0:=0;
        s1:=0;
        s2:=0;
        s3:=0;
        while i<=stop-4 do
          begin
            d:=data[i]-mu;
            s0:=s0+sqr(d);
            d0:=d0+d;
            d:=data[i+1]-mu;
            s1:=s1+sqr(d);
            d1:=d1+d;
            d:=data[i+2]-mu;
            s2:=s2+sqr(d);
            d2:=d2+d;
            d:=data[i+3]-mu;
            s3:=s3+sqr(d);
            d3:=d3+d;
            Inc(i,4);
          end;
        { only the last sub-block has a tail (the size is a multiple of 4): into d0, as DeviationBlock }
        while i<stop do
          begin
            d:=data[i]-mu;
            s0:=s0+sqr(d);
            d0:=d0+d;
            Inc(i);
          end;
        parts[part]:=(s0+s1)+(s2+s3);
        Inc(part);
      end;
    squares:=(parts[0]+parts[1])+(parts[2]+parts[3]);
    deviations:=(d0+d1)+(d2+d3);
  end;

{ the sum of x-mu, pairwise as Sum }
function DeviationSum(data: PSingle; N: SizeInt; mu: float): float;
  begin
    if N>SumBlockSize then
      result:=DeviationSum(data,SizeUint(N) div 2,mu)+DeviationSum(data+SizeUint(N) div 2,N-SizeUint(N) div 2,mu)
    else
      result:=DeviationBlock(data,N,mu);
  end;

{ Sum/N, then corrected by the mean of the deviations from it: the sum's rounding (log2(N) roundings) is gone, so
  the mean of a constant is that constant - 19.99 a thousand times averages to 19.99, not 19.990000000000002 }
function mean(const data : PSingle; Const N : longint) : float;
  begin
     mean:=sum(Data,N)/N;
     mean:=mean+DeviationSum(Data,N,mean)/N;
  end;

function sum(const data : array of Single) : float;inline;
  begin
     Result:=Sum(PSingle(@Data[0]),High(Data)+1);
  end;

function sum(const data : PSingle;Const N : longint) : float;
  begin
    if N>SumBlockSize then
      result:=sum(data,longword(N) div 2)+sum(data+longword(N) div 2,N-longword(N) div 2)
    else
      result:=SumBlock(data,N);
  end;

function mean(const data : array of Double) : float; inline;
  begin
     Result:=Mean(PDouble(@data[0]),High(Data)+1);
  end;

{ a block's x-mu in four running sums as SumBlock; VarianceBlock adds them in the same order, so Mean and
  MeanAndStdDev get the same bits }
function DeviationBlock(const data: PDouble; N: SizeInt; mu: Double): Double;
  var
    s0, s1, s2, s3: Double;
    i: SizeInt;
  begin
    s0:=0;
    s1:=0;
    s2:=0;
    s3:=0;
    i:=0;
    while i<=N-4 do
      begin
        s0:=s0+(data[i]-mu);
        s1:=s1+(data[i+1]-mu);
        s2:=s2+(data[i+2]-mu);
        s3:=s3+(data[i+3]-mu);
        Inc(i,4);
      end;
    while i<N do
      begin
        s0:=s0+(data[i]-mu);
        Inc(i);
      end;
    Result:=(s0+s1)+(s2+s3);
  end;

{ the squares and the sum of x-mu: the sums of x-mu exactly as DeviationBlock's, the squares in sub-blocks }
procedure VarianceBlock(const data: PDouble; N: SizeInt; mu: Double; out squares, deviations: Double);
  var
    s0, s1, s2, s3, d0, d1, d2, d3, d: Double;
    parts: array[0..SumBlockSize div SquaresSubBlockSize-1] of Double;
    i, stop, part: SizeInt;
  begin
    d0:=0;
    d1:=0;
    d2:=0;
    d3:=0;
    for part:=0 to High(parts) do
      parts[part]:=0;
    i:=0;
    part:=0;
    while i<N do
      begin
        stop:=i+SquaresSubBlockSize;
        if stop>N then
          stop:=N;
        s0:=0;
        s1:=0;
        s2:=0;
        s3:=0;
        while i<=stop-4 do
          begin
            d:=data[i]-mu;
            s0:=s0+sqr(d);
            d0:=d0+d;
            d:=data[i+1]-mu;
            s1:=s1+sqr(d);
            d1:=d1+d;
            d:=data[i+2]-mu;
            s2:=s2+sqr(d);
            d2:=d2+d;
            d:=data[i+3]-mu;
            s3:=s3+sqr(d);
            d3:=d3+d;
            Inc(i,4);
          end;
        { only the last sub-block has a tail (the size is a multiple of 4): into d0, as DeviationBlock }
        while i<stop do
          begin
            d:=data[i]-mu;
            s0:=s0+sqr(d);
            d0:=d0+d;
            Inc(i);
          end;
        parts[part]:=(s0+s1)+(s2+s3);
        Inc(part);
      end;
    squares:=(parts[0]+parts[1])+(parts[2]+parts[3]);
    deviations:=(d0+d1)+(d2+d3);
  end;

{ the sum of x-mu, pairwise as Sum }
function DeviationSum(data: PDouble; N: SizeInt; mu: float): float;
  begin
    if N>SumBlockSize then
      result:=DeviationSum(data,SizeUint(N) div 2,mu)+DeviationSum(data+SizeUint(N) div 2,N-SizeUint(N) div 2,mu)
    else
      result:=DeviationBlock(data,N,mu);
  end;

{ Sum/N, then corrected by the mean of the deviations from it: the sum's rounding (log2(N) roundings) is gone, so
  the mean of a constant is that constant - 19.99 a thousand times averages to 19.99, not 19.990000000000002 }
function mean(const data : PDouble; Const N : longint) : float;
  begin
     mean:=sum(Data,N)/N;
     mean:=mean+DeviationSum(Data,N,mean)/N;
  end;

function sum(const data : array of Double) : float; inline;
  begin
     Result:=Sum(PDouble(@Data[0]),High(Data)+1);
  end;

function sum(const data : PDouble;Const N : longint) : float;
  begin
    if N>SumBlockSize then
      result:=sum(data,longword(N) div 2)+sum(data+longword(N) div 2,N-longword(N) div 2)
    else
      result:=SumBlock(data,N);
  end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function mean(const data : array of Extended) : float;
  begin
     Result:=Mean(PExtended(@data[0]),High(Data)+1);
  end;

{ the sum of x-mu, pairwise as the variance's (MeanAndTotalVariance gets the same bits) }
function DeviationSum(data: PExtended; N: SizeInt; mu: float): float;
  var
    i: SizeInt;
  begin
    if N>=RecursiveSumThreshold then
      result:=DeviationSum(data,SizeUint(N) div 2,mu)+DeviationSum(data+SizeUint(N) div 2,N-SizeUint(N) div 2,mu)
    else
      begin
        result:=0;
        for i:=0 to N-1 do
          result:=result+(data[i]-mu);
      end;
  end;

{ Sum/N, then corrected by the mean of the deviations from it: the sum's rounding (log2(N) roundings) is gone, so
  the mean of a constant is that constant - 19.99 a thousand times averages to 19.99, not 19.990000000000002 }
function mean(const data : PExtended; Const N : longint) : float;
  begin
     mean:=sum(Data,N)/N;
     mean:=mean+DeviationSum(Data,N,mean)/N;
  end;

function sum(const data : array of Extended) : float; inline;
  begin
     Result:=Sum(PExtended(@Data[0]),High(Data)+1);
  end;

function sum(const data : PExtended;Const N : longint) : float;
  var
     i : SizeInt;
  begin
    if N>=RecursiveSumThreshold then
      result:=sum(data,longword(N) div 2)+sum(data+longword(N) div 2,N-longword(N) div 2)
    else
      begin
        result:=0;
        for i:=0 to N-1 do
          result:=result+data[i];
      end;
  end;
{$endif FPC_HAS_TYPE_EXTENDED}

function sumInt(const data : PInt64;Const N : longint) : Int64;
  var
     i : SizeInt;
  begin
     sumInt:=0;
     for i:=0 to N-1 do
       sumInt:=sumInt+data[i];
  end;

function sumInt(const data : array of Int64) : Int64; inline;
  begin
     Result:=SumInt(PInt64(@Data[0]),High(Data)+1);
  end;

function mean(const data : PInt64; const N : Longint):Float;
  begin
     mean:=sumInt(Data,N);
     mean:=mean/N;
  end;

function mean(const data: array of Int64):Float;
  begin
     mean:=mean(PInt64(@data[0]),High(Data)+1);
  end;


function sumInt(const data : PInteger; Const N : longint) : Int64;
var
   i : SizeInt;
  begin
     sumInt:=0;
     for i:=0 to N-1 do
       sumInt:=sumInt+data[i];
  end;

function sumInt(const data : array of Integer) : Int64;inline;
  begin
     Result:=sumInt(PInteger(@Data[0]),High(Data)+1);
  end;

function mean(const data : PInteger; const N : Longint):Float;
  begin
     mean:=sumInt(Data,N);
     mean:=mean/N;
  end;

function mean(const data: array of Integer):Float;
  begin
     mean:=mean(PInteger(@data[0]),High(Data)+1);
  end;

 function sumofsquares(const data : array of Single) : float; inline;
 begin
   Result:=sumofsquares(PSingle(@data[0]),High(Data)+1);
 end;

 function sumofsquares(const data : PSingle; Const N : Integer) : float;
  begin
    if N>SumBlockSize then
      result:=sumofsquares(data,cardinal(N) div 2)+sumofsquares(data+cardinal(N) div 2,N-cardinal(N) div 2)
    else
      result:=SquaresBlock(data,N);
  end;

procedure sumsandsquares(const data : array of Single;
  var sum,sumofsquares : float); inline;
begin
  sumsandsquares (PSingle(@Data[0]),High(Data)+1,Sum,sumofsquares);
end;

procedure sumsandsquares(const data : PSingle; Const N : Integer;
  var sum,sumofsquares : float);
  var
     i : SizeInt;
     temp,tsum,tsumofsquares,sum0,sumofsquares0,sum1,sumofsquares1 : float;
  begin
    if N>=RecursiveSumThreshold then
      begin
        sumsandsquares(data,cardinal(N) div 2,sum0,sumofsquares0);
        sumsandsquares(data+cardinal(N) div 2,N-cardinal(N) div 2,sum1,sumofsquares1);
        sum:=sum0+sum1;
        sumofsquares:=sumofsquares0+sumofsquares1;
      end
    else
      begin
        tsum:=0;
        tsumofsquares:=0;
        for i:=0 to N-1 do
          begin
            temp:=data[i];
            tsum:=tsum+temp;
            tsumofsquares:=tsumofsquares+sqr(temp);
          end;
        sum:=tsum;
        sumofsquares:=tsumofsquares;
      end;
  end;

 function sumofsquares(const data : array of Double) : float; inline;
 begin
   Result:=sumofsquares(PDouble(@data[0]),High(Data)+1);
 end;

 function sumofsquares(const data : PDouble; Const N : Integer) : float;
  begin
    if N>SumBlockSize then
      result:=sumofsquares(data,cardinal(N) div 2)+sumofsquares(data+cardinal(N) div 2,N-cardinal(N) div 2)
    else
      result:=SquaresBlock(data,N);
  end;

procedure sumsandsquares(const data : array of Double;
  var sum,sumofsquares : float); inline;
begin
  sumsandsquares (PDouble(@Data[0]),High(Data)+1,Sum,sumofsquares);
end;

procedure sumsandsquares(const data : PDouble; Const N : Integer;
  var sum,sumofsquares : float);
  var
     i : SizeInt;
     temp,tsum,tsumofsquares,sum0,sumofsquares0,sum1,sumofsquares1 : float;
  begin
    if N>=RecursiveSumThreshold then
      begin
        sumsandsquares(data,cardinal(N) div 2,sum0,sumofsquares0);
        sumsandsquares(data+cardinal(N) div 2,N-cardinal(N) div 2,sum1,sumofsquares1);
        sum:=sum0+sum1;
        sumofsquares:=sumofsquares0+sumofsquares1;
      end
    else
      begin
        tsum:=0;
        tsumofsquares:=0;
        for i:=0 to N-1 do
          begin
            temp:=data[i];
            tsum:=tsum+temp;
            tsumofsquares:=tsumofsquares+sqr(temp);
          end;
        sum:=tsum;
        sumofsquares:=tsumofsquares;
      end;
  end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
 function sumofsquares(const data : array of Extended) : float; inline;
 begin
   Result:=sumofsquares(PExtended(@data[0]),High(Data)+1);
 end;

 function sumofsquares(const data : PExtended; Const N : Integer) : float;
  var
     i : SizeInt;
  begin
    if N>=RecursiveSumThreshold then
      result:=sumofsquares(data,cardinal(N) div 2)+sumofsquares(data+cardinal(N) div 2,N-cardinal(N) div 2)
    else
      begin
        result:=0;
        for i:=0 to N-1 do
          result:=result+sqr(data[i]);
      end;
  end;

procedure sumsandsquares(const data : array of Extended;
  var sum,sumofsquares : float); inline;
begin
  sumsandsquares (PExtended(@Data[0]),High(Data)+1,Sum,sumofsquares);
end;

procedure sumsandsquares(const data : PExtended; Const N : Integer;
  var sum,sumofsquares : float);
  var
     i : SizeInt;
     temp,tsum,tsumofsquares,sum0,sumofsquares0,sum1,sumofsquares1 : float;
  begin
    if N>=RecursiveSumThreshold then
      begin
        sumsandsquares(data,cardinal(N) div 2,sum0,sumofsquares0);
        sumsandsquares(data+cardinal(N) div 2,N-cardinal(N) div 2,sum1,sumofsquares1);
        sum:=sum0+sum1;
        sumofsquares:=sumofsquares0+sumofsquares1;
      end
    else
      begin
        tsum:=0;
        tsumofsquares:=0;
        for i:=0 to N-1 do
          begin
            temp:=data[i];
            tsum:=tsum+temp;
            tsumofsquares:=tsumofsquares+sqr(temp);
          end;
        sum:=tsum;
        sumofsquares:=tsumofsquares;
      end;
  end;
{$endif FPC_HAS_TYPE_EXTENDED}

function randg(mean,stddev : float) : float;
  Var U1,S2 : Float;
  begin
     repeat
       u1:= 2*random-1;
       S2:=Sqr(U1)+sqr(2*random-1);
     until s2<1;
     randg:=Sqrt(-2*ln(S2)/S2)*u1*stddev+Mean;
  end;


{ the span in Int64: aFrom-aTo overflowed for spans past MaxInt }
function RandomRange(const aFrom, aTo: Integer): Integer;
begin
  Result:=Integer(Int64(Min(aTo,aFrom))+Random(Abs(Int64(aTo)-aFrom)));
end;


function RandomBelowQWord(Bound: QWord): QWord;
var
  LowProduct, Threshold: QWord;
  RandomValue: QWord;
begin
  repeat
    RandomValue:=(QWord(Random(Int64(QWord(1) shl 32))) shl 32) or
      QWord(Random(Int64(QWord(1) shl 32)));
    LowProduct:=UMul64x64_128(RandomValue,Bound,Result);
    if LowProduct<Bound then
      begin
        Threshold:=QWord(-Bound) mod Bound;
        if LowProduct<Threshold then
          Continue;
      end;
    Exit;
  until False;
end;


function RandomRange(const aFrom, aTo: Int64): Int64;
var
  Lower, Upper: Int64;
  Span: QWord;
begin
  Lower:=Min(aFrom,aTo);
  Upper:=Max(aFrom,aTo);
  Span:=QWord(Upper)-QWord(Lower);
  if Span=0 then
    Exit(Lower);
  if Span<=QWord(High(Int64)) then
    Result:=Random(Int64(Span))+Lower
  else
    Result:=Int64(QWord(Lower)+RandomBelowQWord(Span));
end;

procedure MeanAndTotalVariance
  (const data: PSingle; N: LongInt; var mu, variance: float);

  { the sums of (x-mu)^2 and of x-mu, pairwise }
  procedure CalcVariance(data: PSingle; N: SizeInt; mu: float; out squares, deviations: float);
  var
    rightsquares, rightdeviations: float;
  begin
    if N>SumBlockSize then
      begin
        CalcVariance(data,SizeUint(N) div 2,mu,squares,deviations);
        CalcVariance(data+SizeUint(N) div 2,N-SizeUint(N) div 2,mu,rightsquares,rightdeviations);
        squares:=squares+rightsquares;
        deviations:=deviations+rightdeviations;
      end
    else
      VarianceBlock(data,N,mu,squares,deviations);
  end;

{ the corrected two-pass formula: the mean is rounded (1e15 + data in (-1, 1): by up to 0.06), which adds
  N*error^2 to the squares - as much as the variance itself; the sum of the deviations measures that error and
  takes it back out }
var
  squares, deviations: float;
begin
  mu := Sum( data, N ) / N;
  CalcVariance( data, N, mu, squares, deviations );
  variance := squares - Sqr(deviations) / N;
  if variance < 0 then
    variance := 0;
  mu := mu + deviations / N; { = Mean( data, N ), from the same deviations }
end;

function stddev(const data : array of Single) : float; inline;
begin
  Result:=Stddev(PSingle(@Data[0]),High(Data)+1);
end;

function stddev(const data : PSingle; Const N : Integer) : float;
  begin
     StdDev:=Sqrt(Variance(Data,N));
  end;

procedure meanandstddev(const data : array of Single;
  var mean,stddev : float); inline;
begin
  Meanandstddev(PSingle(@Data[0]),High(Data)+1,Mean,stddev);
end;

procedure meanandstddev
( const data:   PSingle;
  const N:      Longint;
  var   mean,
        stdDev: Float
);
var totalVariance: float;
begin
  MeanAndTotalVariance( data, N, mean, totalVariance );
  if N < 2 then stdDev := 0
  else stdDev := Sqrt( totalVariance / ( N - 1 ) );
end;

function variance(const data : array of Single) : float; inline;
  begin
     Variance:=Variance(PSingle(@Data[0]),High(Data)+1);
  end;

function variance(const data : PSingle; Const N : Integer) : float;
  begin
     If N=1 then
       Result:=0
     else
       Result:=TotalVariance(Data,N)/(N-1);
  end;

function totalvariance(const data : array of Single) : float; inline;
begin
  Result:=TotalVariance(PSingle(@Data[0]),High(Data)+1);
end;

function totalvariance(const data : PSingle; const N : Integer) : float;
var mu: float;
begin
  MeanAndTotalVariance( data, N, mu, result );
end;

function popnstddev(const data : array of Single) : float;
  begin
     PopnStdDev:=Sqrt(PopnVariance(PSingle(@Data[0]),High(Data)+1));
  end;

function popnstddev(const data : PSingle; Const N : Integer) : float;
  begin
     PopnStdDev:=Sqrt(PopnVariance(Data,N));
  end;

function popnvariance(const data : array of Single) : float; inline;

begin
  popnvariance:=popnvariance(PSingle(@data[0]),high(Data)+1);
end;

function popnvariance(const data : PSingle; Const N : Integer) : float;

  begin
     PopnVariance:=TotalVariance(Data,N)/N;
  end;

procedure momentskewkurtosis(const data : array of single;
  out m1,m2,m3,m4,skew,kurtosis : float); inline;
begin
  momentskewkurtosis(PSingle(@Data[0]),High(Data)+1,m1,m2,m3,m4,skew,kurtosis);
end;

type
  TMoments2to4 = array[2 .. 4] of float;

procedure momentskewkurtosis(
  const data: pSingle;
  Const N: integer;
  out m1: float;
  out m2: float;
  out m3: float;
  out m4: float;
  out skew: float;
  out kurtosis: float
);

  procedure CalcDevSums2to4(data: PSingle; N: SizeInt; m1: float; out m2to4: TMoments2to4);
  var
    tm2, tm3, tm4, dev, dev2: float;
    i: SizeInt;
    m2to4Part0, m2to4Part1: TMoments2to4;
  begin
    if N >= RecursiveSumThreshold then
      begin
        CalcDevSums2to4(data, SizeUint(N) div 2, m1, m2to4Part0);
        CalcDevSums2to4(data + SizeUint(N) div 2, N - SizeUint(N) div 2, m1, m2to4Part1);
        for i := Low(TMoments2to4) to High(TMoments2to4) do
          m2to4[i] := m2to4Part0[i] + m2to4Part1[i];
      end
    else
      begin
        tm2 := 0;
        tm3 := 0;
        tm4 := 0;
        for i := 0 to N - 1 do
          begin
            dev := data[i] - m1;
            dev2 := sqr(dev);
            tm2 := tm2 + dev2;
            tm3 := tm3 + dev2 * dev;
            tm4 := tm4 + sqr(dev2);
          end;
        m2to4[2] := tm2;
        m2to4[3] := tm3;
        m2to4[4] := tm4;
      end;
  end;

var
  reciprocalN: float;
  m2to4: TMoments2to4;
begin
  m1 := 0;
  reciprocalN := 1/N;
  m1 := reciprocalN * sum(data, N);
  CalcDevSums2to4(data, N, m1, m2to4);
  m2 := reciprocalN * m2to4[2];
  m3 := reciprocalN * m2to4[3];
  m4 := reciprocalN * m2to4[4];
  skew := m3 / (sqrt(m2)*m2);
  kurtosis := m4 / (m2 * m2);
end;

function norm(const data : array of Single) : float; inline;
  begin
     norm:=Norm(PSingle(@data[0]),High(Data)+1);
  end;

function norm(const data : PSingle; Const N : Integer) : float;
  var
    i: SizeInt;
  begin
     if FloatExceptionsUnmasked([exOverflow,exUnderflow]) then
       exit(NormUnmaskedSingle(Data,N));
     norm:=sumofsquares(data,N);
     if (norm=0.0) or IsInfinite(norm) or IsNan(norm) or (norm<MinSingle) then
       begin
         norm:=0;
         for i:=0 to N-1 do
           norm:=hypot(norm,data[i]);
       end
     else
       norm:=sqrt(norm);
  end;

procedure MeanAndTotalVariance
  (const data: PDouble; N: LongInt; var mu, variance: float);

  { the sums of (x-mu)^2 and of x-mu, pairwise }
  procedure CalcVariance(data: PDouble; N: SizeInt; mu: float; out squares, deviations: float);
  var
    rightsquares, rightdeviations: float;
  begin
    if N>SumBlockSize then
      begin
        CalcVariance(data,SizeUint(N) div 2,mu,squares,deviations);
        CalcVariance(data+SizeUint(N) div 2,N-SizeUint(N) div 2,mu,rightsquares,rightdeviations);
        squares:=squares+rightsquares;
        deviations:=deviations+rightdeviations;
      end
    else
      VarianceBlock(data,N,mu,squares,deviations);
  end;

{ the corrected two-pass formula: the mean is rounded (1e15 + data in (-1, 1): by up to 0.06), which adds
  N*error^2 to the squares - as much as the variance itself; the sum of the deviations measures that error and
  takes it back out }
var
  squares, deviations: float;
begin
  mu := Sum( data, N ) / N;
  CalcVariance( data, N, mu, squares, deviations );
  variance := squares - Sqr(deviations) / N;
  if variance < 0 then
    variance := 0;
  mu := mu + deviations / N; { = Mean( data, N ), from the same deviations }
end;

function stddev(const data : array of Double) : float; inline;
begin
  Result:=Stddev(PDouble(@Data[0]),High(Data)+1)
end;

function stddev(const data : PDouble; Const N : Integer) : float;
  begin
     StdDev:=Sqrt(Variance(Data,N));
  end;

procedure meanandstddev(const data : array of Double;
  var mean,stddev : float);

begin
  Meanandstddev(PDouble(@Data[0]),High(Data)+1,Mean,stddev);
end;

procedure meanandstddev
( const data:   PDouble;
  const N:      Longint;
  var   mean,
        stdDev: Float
);
var totalVariance: float;
begin
  MeanAndTotalVariance( data, N, mean, totalVariance );
  if N < 2 then stdDev := 0
  else stdDev := Sqrt( totalVariance / ( N - 1 ) );
end;

function variance(const data : array of Double) : float; inline;
  begin
     Variance:=Variance(PDouble(@Data[0]),High(Data)+1);
  end;

function variance(const data : PDouble; Const N : Integer) : float;

  begin
     If N=1 then
       Result:=0
     else
       Result:=TotalVariance(Data,N)/(N-1);
  end;

function totalvariance(const data : array of Double) : float; inline;
begin
  Result:=TotalVariance(PDouble(@Data[0]),High(Data)+1);
end;

function totalvariance(const data : PDouble; const N : Integer) : float;
var mu: float;
begin
  MeanAndTotalVariance( data, N, mu, result );
end;

function popnstddev(const data : array of Double) : float;

  begin
     PopnStdDev:=Sqrt(PopnVariance(PDouble(@Data[0]),High(Data)+1));
  end;

function popnstddev(const data : PDouble; Const N : Integer) : float;

  begin
     PopnStdDev:=Sqrt(PopnVariance(Data,N));
  end;

function popnvariance(const data : array of Double) : float; inline;

begin
  popnvariance:=popnvariance(PDouble(@data[0]),high(Data)+1);
end;

function popnvariance(const data : PDouble; Const N : Integer) : float;

  begin
     PopnVariance:=TotalVariance(Data,N)/N;
  end;

procedure momentskewkurtosis(const data : array of Double;
  out m1,m2,m3,m4,skew,kurtosis : float);
begin
  momentskewkurtosis(PDouble(@Data[0]),High(Data)+1,m1,m2,m3,m4,skew,kurtosis);
end;

procedure momentskewkurtosis(
  const data: pdouble;
  Const N: integer;
  out m1: float;
  out m2: float;
  out m3: float;
  out m4: float;
  out skew: float;
  out kurtosis: float
);

  procedure CalcDevSums2to4(data: PDouble; N: SizeInt; m1: float; out m2to4: TMoments2to4);
  var
    tm2, tm3, tm4, dev, dev2: float;
    i: SizeInt;
    m2to4Part0, m2to4Part1: TMoments2to4;
  begin
    if N >= RecursiveSumThreshold then
      begin
        CalcDevSums2to4(data, SizeUint(N) div 2, m1, m2to4Part0);
        CalcDevSums2to4(data + SizeUint(N) div 2, N - SizeUint(N) div 2, m1, m2to4Part1);
        for i := Low(TMoments2to4) to High(TMoments2to4) do
          m2to4[i] := m2to4Part0[i] + m2to4Part1[i];
      end
    else
      begin
        tm2 := 0;
        tm3 := 0;
        tm4 := 0;
        for i := 0 to N - 1 do
          begin
            dev := data[i] - m1;
            dev2 := sqr(dev);
            tm2 := tm2 + dev2;
            tm3 := tm3 + dev2 * dev;
            tm4 := tm4 + sqr(dev2);
          end;
        m2to4[2] := tm2;
        m2to4[3] := tm3;
        m2to4[4] := tm4;
      end;
  end;

var
  reciprocalN: float;
  m2to4: TMoments2to4;
begin
  m1 := 0;
  reciprocalN := 1/N;
  m1 := reciprocalN * sum(data, N);
  CalcDevSums2to4(data, N, m1, m2to4);
  m2 := reciprocalN * m2to4[2];
  m3 := reciprocalN * m2to4[3];
  m4 := reciprocalN * m2to4[4];
  skew := m3 / (sqrt(m2)*m2);
  kurtosis := m4 / (m2 * m2);
end;


function norm(const data : array of Double) : float; inline;
  begin
     norm:=Norm(PDouble(@data[0]),High(Data)+1);
  end;

function norm(const data : PDouble; Const N : Integer) : float;
  var
    i: SizeInt;
  begin
     if FloatExceptionsUnmasked([exOverflow,exUnderflow]) then
       exit(NormUnmaskedDouble(Data,N));
     norm:=sumofsquares(data,N);
     if (norm=0.0) or IsInfinite(norm) or IsNan(norm) or (norm<MinDouble) then
       begin
         norm:=0;
         for i:=0 to N-1 do
           norm:=hypot(norm,data[i]);
       end
     else
       norm:=sqrt(norm);
  end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
procedure MeanAndTotalVariance
  (const data: PExtended; N: LongInt; var mu, variance: float);

  { the sums of (x-mu)^2 and of x-mu, pairwise }
  procedure CalcVariance(data: PExtended; N: SizeInt; mu: float; out squares, deviations: float);
  var
    i: SizeInt;
    d, rightsquares, rightdeviations: float;
  begin
    if N>=RecursiveSumThreshold then
      begin
        CalcVariance(data,SizeUint(N) div 2,mu,squares,deviations);
        CalcVariance(data+SizeUint(N) div 2,N-SizeUint(N) div 2,mu,rightsquares,rightdeviations);
        squares:=squares+rightsquares;
        deviations:=deviations+rightdeviations;
      end
    else
      begin
        squares:=0;
        deviations:=0;
        for i:=0 to N-1 do
          begin
            d:=data[i]-mu;
            squares:=squares+Sqr(d);
            deviations:=deviations+d;
          end;
      end;
  end;

{ the corrected two-pass formula: the mean is rounded (1e15 + data in (-1, 1): by up to 0.06), which adds
  N*error^2 to the squares - as much as the variance itself; the sum of the deviations measures that error and
  takes it back out }
var
  squares, deviations: float;
begin
  mu := Sum( data, N ) / N;
  CalcVariance( data, N, mu, squares, deviations );
  variance := squares - Sqr(deviations) / N;
  if variance < 0 then
    variance := 0;
  mu := mu + deviations / N; { = Mean( data, N ), from the same deviations }
end;

function stddev(const data : array of Extended) : float; inline;
begin
  Result:=Stddev(PExtended(@Data[0]),High(Data)+1)
end;

function stddev(const data : PExtended; Const N : Integer) : float;
  begin
     StdDev:=Sqrt(Variance(Data,N));
  end;

procedure meanandstddev(const data : array of Extended;
  var mean,stddev : float); inline;
begin
  Meanandstddev(PExtended(@Data[0]),High(Data)+1,Mean,stddev);
end;

procedure meanandstddev
( const data:   PExtended;
  const N:      Longint;
  var   mean,
        stdDev: Float
);
var totalVariance: float;
begin
  MeanAndTotalVariance( data, N, mean, totalVariance );
  if N < 2 then stdDev := 0
  else stdDev := Sqrt( totalVariance / ( N - 1 ) );
end;

function variance(const data : array of Extended) : float; inline;
  begin
     Variance:=Variance(PExtended(@Data[0]),High(Data)+1);
  end;

function variance(const data : PExtended; Const N : Integer) : float;

  begin
     If N=1 then
       Result:=0
     else
       Result:=TotalVariance(Data,N)/(N-1);
  end;

function totalvariance(const data : array of Extended) : float; inline;
begin
  Result:=TotalVariance(PExtended(@Data[0]),High(Data)+1);
end;

function totalvariance(const data : PExtended;Const N : Integer) : float;
var mu: float;
begin
  MeanAndTotalVariance( data, N, mu, result );
end;

function popnstddev(const data : array of Extended) : float;

  begin
     PopnStdDev:=Sqrt(PopnVariance(PExtended(@Data[0]),High(Data)+1));
  end;

function popnstddev(const data : PExtended; Const N : Integer) : float;

  begin
     PopnStdDev:=Sqrt(PopnVariance(Data,N));
  end;

function popnvariance(const data : array of Extended) : float; inline;
begin
  popnvariance:=popnvariance(PExtended(@data[0]),high(Data)+1);
end;

function popnvariance(const data : PExtended; Const N : Integer) : float;

  begin
     PopnVariance:=TotalVariance(Data,N)/N;
  end;

procedure momentskewkurtosis(const data : array of Extended;
  out m1,m2,m3,m4,skew,kurtosis : float); inline;
begin
  momentskewkurtosis(PExtended(@Data[0]),High(Data)+1,m1,m2,m3,m4,skew,kurtosis);
end;

procedure momentskewkurtosis(
  const data: pExtended;
  Const N: Integer;
  out m1: float;
  out m2: float;
  out m3: float;
  out m4: float;
  out skew: float;
  out kurtosis: float
);

  procedure CalcDevSums2to4(data: PExtended; N: SizeInt; m1: float; out m2to4: TMoments2to4);
  var
    tm2, tm3, tm4, dev, dev2: float;
    i: SizeInt;
    m2to4Part0, m2to4Part1: TMoments2to4;
  begin
    if N >= RecursiveSumThreshold then
      begin
        CalcDevSums2to4(data, SizeUint(N) div 2, m1, m2to4Part0);
        CalcDevSums2to4(data + SizeUint(N) div 2, N - SizeUint(N) div 2, m1, m2to4Part1);
        for i := Low(TMoments2to4) to High(TMoments2to4) do
          m2to4[i] := m2to4Part0[i] + m2to4Part1[i];
      end
    else
      begin
        tm2 := 0;
        tm3 := 0;
        tm4 := 0;
        for i := 0 to N - 1 do
          begin
            dev := data[i] - m1;
            dev2 := sqr(dev);
            tm2 := tm2 + dev2;
            tm3 := tm3 + dev2 * dev;
            tm4 := tm4 + sqr(dev2);
          end;
        m2to4[2] := tm2;
        m2to4[3] := tm3;
        m2to4[4] := tm4;
      end;
  end;

var
  reciprocalN: float;
  m2to4: TMoments2to4;
begin
  m1 := 0;
  reciprocalN := 1/N;
  m1 := reciprocalN * sum(data, N);
  CalcDevSums2to4(data, N, m1, m2to4);
  m2 := reciprocalN * m2to4[2];
  m3 := reciprocalN * m2to4[3];
  m4 := reciprocalN * m2to4[4];
  skew := m3 / (sqrt(m2)*m2);
  kurtosis := m4 / (m2 * m2);
end;

function norm(const data : array of Extended) : float; inline;
  begin
     norm:=Norm(PExtended(@data[0]),High(Data)+1);
  end;

function norm(const data : PExtended; Const N : Integer) : float;
  var
    i: SizeInt;
  begin
     if FloatExceptionsUnmasked([exOverflow,exUnderflow]) then
       exit(NormUnmaskedExtended(Data,N));
     norm:=sumofsquares(data,N);
     if (norm=0.0) or IsInfinite(norm) or IsNan(norm) or (norm<MinExtended) then
       begin
         norm:=0;
         for i:=0 to N-1 do
           norm:=hypot(norm,data[i]);
       end
     else
       norm:=sqrt(norm);
  end;
{$endif FPC_HAS_TYPE_EXTENDED}



function MinIntValue(const Data: array of Integer): Integer;
var
  I: SizeInt;
begin
  Result := Data[Low(Data)];
  For I := Succ(Low(Data)) To High(Data) Do
    If Data[I] < Result Then Result := Data[I];
end;

function MaxIntValue(const Data: array of Integer): Integer;
var
  I: SizeInt;
begin
  Result := Data[Low(Data)];
  For I := Succ(Low(Data)) To High(Data) Do
    If Data[I] > Result Then Result := Data[I];
end;

function MinValue(const Data: array of Integer): Integer; inline;
begin
  Result:=MinValue(Pinteger(@Data[0]),High(Data)+1)
end;

function MinValue(const Data: PInteger; Const N : Integer): Integer;
var
  I: SizeInt;
begin
  Result := Data[0];
  For I := 1 To N-1 do
    If Data[I] < Result Then Result := Data[I];
end;

function MaxValue(const Data: array of Integer): Integer; inline;
begin
  Result:=MaxValue(PInteger(@Data[0]),High(Data)+1)
end;

function maxvalue(const data : PInteger; Const N : Integer) : Integer;
var
   i : SizeInt;
begin
   { get an initial value }
   maxvalue:=data[0];
   for i:=1 to N-1 do
     if data[i]>maxvalue then
       maxvalue:=data[i];
end;

function minvalue(const data : array of Single) : Single; inline;
begin
   Result:=minvalue(PSingle(@data[0]),High(Data)+1);
end;

function minvalue(const data : PSingle; Const N : Integer) : Single;
var
   i : SizeInt;
begin
   { get an initial value }
   minvalue:=data[0];
   for i:=1 to N-1 do
     if data[i]<minvalue then
       minvalue:=data[i];
end;


function maxvalue(const data : array of Single) : Single; inline;
begin
   Result:=maxvalue(PSingle(@data[0]),High(Data)+1);
end;

function maxvalue(const data : PSingle; Const N : Integer) : Single;
var
   i : SizeInt;
begin
   { get an initial value }
   maxvalue:=data[0];
   for i:=1 to N-1 do
     if data[i]>maxvalue then
       maxvalue:=data[i];
end;

function minvalue(const data : array of Double) : Double; inline;
begin
   Result:=minvalue(PDouble(@data[0]),High(Data)+1);
end;

function minvalue(const data : PDouble; Const N : Integer) : Double;
var
   i : SizeInt;
begin
   { get an initial value }
   minvalue:=data[0];
   for i:=1 to N-1 do
     if data[i]<minvalue then
       minvalue:=data[i];
end;


function maxvalue(const data : array of Double) : Double; inline;
begin
   Result:=maxvalue(PDouble(@data[0]),High(Data)+1);
end;

function maxvalue(const data : PDouble; Const N : Integer) : Double;
var
   i : SizeInt;
begin
   { get an initial value }
   maxvalue:=data[0];
   for i:=1 to N-1 do
     if data[i]>maxvalue then
       maxvalue:=data[i];
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function minvalue(const data : array of Extended) : Extended; inline;
begin
   Result:=minvalue(PExtended(@data[0]),High(Data)+1);
end;

function minvalue(const data : PExtended; Const N : Integer) : Extended;
var
   i : SizeInt;
begin
   { get an initial value }
   minvalue:=data[0];
   for i:=1 to N-1 do
     if data[i]<minvalue then
       minvalue:=data[i];
end;


function maxvalue(const data : array of Extended) : Extended; inline;
begin
   Result:=maxvalue(PExtended(@data[0]),High(Data)+1);
end;

function maxvalue(const data : PExtended; Const N : Integer) : Extended;
var
   i : SizeInt;
begin
   { get an initial value }
   maxvalue:=data[0];
   for i:=1 to N-1 do
     if data[i]>maxvalue then
       maxvalue:=data[i];
end;
{$endif FPC_HAS_TYPE_EXTENDED}


function Min(a, b: Integer): Integer;inline;
begin
  if a < b then
    Result := a
  else
    Result := b;
end;

function Max(a, b: Integer): Integer;inline;
begin
  if a > b then
    Result := a
  else
    Result := b;
end;

{
function Min(a, b: Cardinal): Cardinal;inline;
begin
  if a < b then
    Result := a
  else
    Result := b;
end;

function Max(a, b: Cardinal): Cardinal;inline;
begin
  if a > b then
    Result := a
  else
    Result := b;
end;
}

function Min(a, b: Int64): Int64;inline;
begin
  if a < b then
    Result := a
  else
    Result := b;
end;

function Max(a, b: Int64): Int64;inline;
begin
  if a > b then
    Result := a
  else
    Result := b;
end;

function Min(a, b: QWord): QWord; inline;
begin
  if a < b then
    Result := a
  else
    Result := b;
end;

function Max(a, b: QWord): Qword;inline;
begin
  if a > b then
    Result := a
  else
    Result := b;
end;

{ as Delphi: a NaN in a goes through, -0 is below +0 }
function Min(a, b: Single): Single;inline;
begin
  if a <> b then
  begin
    if a = a then
      if a < b then
        Result := a
      else
        Result := b
    else
      Result := a;
  end
  else if PInt32(@a)^ < 0 then
    Result := a
  else
    Result := b;
end;

function Max(a, b: Single): Single;inline;
begin
  if a <> b then
  begin
    if a = a then
      if a > b then
        Result := a
      else
        Result := b
    else
      Result := a;
  end
  else if PInt32(@a)^ < 0 then
    Result := b
  else
    Result := a;
end;

{ as Delphi: a NaN in a goes through, -0 is below +0 }
function Min(a, b: Double): Double;inline;
begin
  if a <> b then
  begin
    if a = a then
      if a < b then
        Result := a
      else
        Result := b
    else
      Result := a;
  end
  else if PInt64(@a)^ < 0 then
    Result := a
  else
    Result := b;
end;

function Max(a, b: Double): Double;inline;
begin
  if a <> b then
  begin
    if a = a then
      if a > b then
        Result := a
      else
        Result := b
    else
      Result := a;
  end
  else if PInt64(@a)^ < 0 then
    Result := b
  else
    Result := a;
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function Min(a, b: Extended): Extended;inline;
begin
  if a < b then
    Result := a
  else
    Result := b;
end;

function Max(a, b: Extended): Extended;inline;
begin
  if a > b then
    Result := a
  else
    Result := b;
end;
{$endif FPC_HAS_TYPE_EXTENDED}

function InRange(const AValue, AMin, AMax: Integer): Boolean;inline;

begin
  Result:=(AValue>=AMin) and (AValue<=AMax);
end;

function InRange(const AValue, AMin, AMax: Int64): Boolean;inline;
begin
  Result:=(AValue>=AMin) and (AValue<=AMax);
end;

function InRange(const AValue, AMin, AMax: Double): Boolean;inline;

begin
  Result:=(AValue>=AMin) and (AValue<=AMax);
end;

function EnsureRange(const AValue, AMin, AMax: Integer): Integer;inline;

begin
  Result:=AValue;
  If Result<AMin then
    Result:=AMin;
  if Result>AMax then
    Result:=AMax;
end;

function EnsureRange(const AValue, AMin, AMax: Int64): Int64;inline;

begin
  Result:=AValue;
  If Result<AMin then
    Result:=AMin;
  if Result>AMax then
    Result:=AMax;
end;

function EnsureRange(const AValue, AMin, AMax: Double): Double;inline;

begin
  Result:=AValue;
  If Result<AMin then
    Result:=AMin;
  if Result>AMax then
    Result:=AMax;
end;

Const
  EZeroResolution = Extended(1E-16);
  DZeroResolution = Double(1E-12);
  SZeroResolution = Single(1E-4);


function IsZero(const A: Single; Epsilon: Single): Boolean;

begin
  if (Epsilon=0) then
    Epsilon:=SZeroResolution;
  Result:=Abs(A)<=Epsilon;
end;

function IsZero(const A: Single): Boolean;inline;

begin
  Result:=IsZero(A,single(SZeroResolution));
end;

function IsZero(const A: Double; Epsilon: Double): Boolean;

begin
  if (Epsilon=0) then
    Epsilon:=DZeroResolution;
  Result:=Abs(A)<=Epsilon;
end;

function IsZero(const A: Double): Boolean;inline;

begin
  Result:=Abs(A)<=DZeroResolution;
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function IsZero(const A: Extended; Epsilon: Extended): Boolean;

begin
  if (Epsilon=0) then
    Epsilon:=EZeroResolution;
  Result:=Abs(A)<=Epsilon;
end;

function IsZero(const A: Extended): Boolean;inline;

begin
  Result:=IsZero(A,EZeroResolution);
end;
{$endif FPC_HAS_TYPE_EXTENDED}


type
  TSplitDouble = packed record
    cards: Array[0..1] of cardinal;
  end;

  TSplitExtended = packed record
    cards: Array[0..1] of cardinal;
    w: word;
  end;

function IsNan(const d : Single): Boolean; inline; overload;
  begin
    result:=(longword(d) and $7fffffff)>$7f800000;
  end;

function IsNan(const d : Double): Boolean; inline; overload;
  begin
    result:=(PUInt64(@d)^ and $7fffffffffffffff)>$7ff0000000000000;
  end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function IsNan(const d : Extended): Boolean; overload;
  var
    fraczero, expMaximal: boolean;
  begin
    expMaximal := (TSplitExtended(d).w and $7fff) = 32767;
    fraczero := (TSplitExtended(d).cards[0] = 0) and
                    ((TSplitExtended(d).cards[1] and $7fffffff) = 0);
    Result:=expMaximal and not(fraczero);
  end;
{$endif FPC_HAS_TYPE_EXTENDED}

function IsInfinite(const d : Single): Boolean; inline; overload;
  begin
    result:=(longword(d) and $7fffffff)=$7f800000;
  end;

function IsInfinite(const d : Double): Boolean; inline; overload;
  begin
    result:=(PUInt64(@d)^ and $7fffffffffffffff)=$7ff0000000000000;
  end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function IsInfinite(const d : Extended): Boolean; overload;
  var
    fraczero, expMaximal: boolean;
  begin
    expMaximal := (TSplitExtended(d).w and $7fff) = 32767;
    fraczero := (TSplitExtended(d).cards[0] = 0) and
                    ((TSplitExtended(d).cards[1] and $7fffffff) = 0);
    Result:=expMaximal and fraczero;
  end;
{$endif FPC_HAS_TYPE_EXTENDED}

function copysign(x,y: float): float;
begin
{$if defined(FPC_HAS_TYPE_FLOAT128)}
  {$error copysign not yet implemented for float128}
{$else}
  {$if defined(FPC_BIG_ENDIAN) or defined(FPC_DOUBLE_HILO_SWAPPED)}
  TSplitDouble(x).cards[0]:=(TSplitDouble(x).cards[0] and $7fffffff) or (TSplitDouble(y).cards[0] and longword($80000000));
  {$else}
  TSplitDouble(x).cards[1]:=(TSplitDouble(x).cards[1] and $7fffffff) or (TSplitDouble(y).cards[1] and longword($80000000));
  {$endif}
{$endif}
  result:=x;
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function SameValue(const A, B: Extended; Epsilon: Extended): Boolean;

begin
  if (Epsilon=0) then
    Epsilon:=Max(Min(Abs(A),Abs(B))*EZeroResolution,EZeroResolution);
  if (A>B) then
    Result:=((A-B)<=Epsilon)
  else
    Result:=((B-A)<=Epsilon);
end;

function SameValue(const A, B: Extended): Boolean;inline;

begin
  Result:=SameValue(A,B,0.0);
end;
{$endif FPC_HAS_TYPE_EXTENDED}


function SameValue(const A, B: Double): Boolean;inline;

var
  LTolerance: Double;
begin
  { the relative tolerance of SameValue(A,B,0) without the call; NaN anywhere gives False as there }
  LTolerance:=Min(Abs(A),Abs(B))*DZeroResolution;
  if LTolerance<DZeroResolution then
    LTolerance:=DZeroResolution;
  Result:=Abs(A-B)<=LTolerance;
end;

function SameValue(const A, B: Double; Epsilon: Double): Boolean;

begin
  if (Epsilon=0) then
    Epsilon:=Max(Min(Abs(A),Abs(B))*DZeroResolution,DZeroResolution);
  if (A>B) then
    Result:=((A-B)<=Epsilon)
  else
    Result:=((B-A)<=Epsilon);
end;

function SameValue(const A, B: Single): Boolean;inline;

begin
  Result:=SameValue(A,B,0);
end;

function SameValue(const A, B: Single; Epsilon: Single): Boolean;

begin
  if (Epsilon=0) then
    Epsilon:=Max(Min(Abs(A),Abs(B))*SZeroResolution,SZeroResolution);
  if (A>B) then
    Result:=((A-B)<=Epsilon)
  else
    Result:=((B-A)<=Epsilon);
end;

// Some CPUs probably allow a faster way of doing this in a single operation...
// There we should define  FPC_MATH_HAS_CPUDIVMOD in the header mathuh.inc and implement it using asm.
procedure DivMod(Dividend: QWord; Divisor: QWord; var Result, Remainder: QWord);
begin
  Result:=Dividend Div Divisor;
  Remainder:=Dividend-(Result*Divisor);
end;

{ Floating point modulo}
function FMod(const a, b: Single): Single;inline;overload;
begin
  result:= a-b * Int(a/b);
end;

function FMod(const a, b: Double): Double;inline;overload;
begin
  result:= a-b * Int(a/b);
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function FMod(const a, b: Extended): Extended;inline;overload;
begin
  result:= a-b * Int(a/b);
end;
{$endif FPC_HAS_TYPE_EXTENDED}

operator mod(const a,b:float) c:float;inline;
begin
  c:= a-b * Int(a/b);
  if SameValue(abs(c),abs(b)) then
    c:=0.0;
end;

function ifthen(val:boolean;const iftrue:integer; const iffalse:integer= 0) :integer;
begin
  if val then result:=iftrue else result:=iffalse;
end;

function ifthen(val:boolean;const iftrue:int64  ; const iffalse:int64 = 0)  :int64;
begin
  if val then result:=iftrue else result:=iffalse;
end;

function ifthen(val:boolean;const iftrue:double ; const iffalse:double =0.0):double;
begin
  if val then result:=iftrue else result:=iffalse;
end;

// dilemma here. asm can do the two comparisons in one go?
// but pascal is portable and can be inlined. Ah well, we need purepascal's anyway:
function CompareValue(const A, B  : Integer): TValueRelationship;

begin
  result:=GreaterThanValue;
  if a=b then
    result:=EqualsValue
  else
   if a<b then
     result:=LessThanValue;
end;

function CompareValue(const A, B: Int64): TValueRelationship;

begin
  result:=GreaterThanValue;
  if a=b then
    result:=EqualsValue
  else
   if a<b then
     result:=LessThanValue;
end;

function CompareValue(const A, B: QWord): TValueRelationship;

begin
  result:=GreaterThanValue;
  if a=b then
    result:=EqualsValue
  else
   if a<b then
     result:=LessThanValue;
end;

{ equal within SameValue's tolerance (delta 0: the automatic one), as Delphi }
function CompareValue(const A, B: Single; delta: Single = 0.0): TValueRelationship;
begin
  if SameValue(A,B,delta) then
    result:=EqualsValue
  else if A<B then
    result:=LessThanValue
  else
    result:=GreaterThanValue;
end;

{ equal within SameValue's tolerance (delta 0: the automatic one), as Delphi }
function CompareValue(const A, B: Double; delta: Double = 0.0): TValueRelationship;
begin
  if SameValue(A,B,delta) then
    result:=EqualsValue
  else if A<B then
    result:=LessThanValue
  else
    result:=GreaterThanValue;
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function CompareValue (const A, B: Extended; delta: Extended = 0.0): TValueRelationship;
begin
  result:=GreaterThanValue;
  if abs(a-b)<=delta then
    result:=EqualsValue
  else
   if a<b then
     result:=LessThanValue;
end;
{$endif}

{ RoundTo uses the ordinary MoonCompiler FP contract: nearest/even rounding
  with the default exception masks.  Common finite values stay on the
  table-driven hardware path.  Decimal midpoints and values outside its proven
  range use exact fixed-width integer arithmetic. }
{$push}{$Q-}{$R-}

type
  TUInt192 = record
    Limb: array[0..5] of DWord;
  end;

const
  DecimalQuantumExponent: array[TRoundToRange] of ShortInt =
    (-123,-120,-117,-113,-110,-107,-103,-100,-97,-94,-90,-87,-84,-80,-77,-74,-70,-67,-64,
     -60,-57,-54,-50,-47,-44,-40,-37,-34,-30,-27,-24,-20,-17,-14,-10,-7,-4,0,3,6,9,13,16,
     19,23,26,29,33,36,39,43,46,49,53,56,59,63,66,69,73,76,79,83,86,89,93,96,99,102,106,
     109,112,116,119,122);

function BigFromQWord(Value: QWord): TUInt192; inline;
begin
  FillChar(Result,SizeOf(Result),0);
  Result.Limb[0]:=DWord(Value);
  Result.Limb[1]:=DWord(Value shr 32);
end;

function BigBitLength(const Value: TUInt192): Integer; inline;
var
  I: Integer;
begin
  for I:=High(Value.Limb) downto Low(Value.Limb) do
    if Value.Limb[I]<>0 then
      Exit(I*32+BsrDWord(Value.Limb[I])+1);
  Result:=0;
end;

function BigCompare(const Left,Right: TUInt192): Integer; inline;
var
  I: Integer;
begin
  for I:=High(Left.Limb) downto Low(Left.Limb) do
    if Left.Limb[I]<>Right.Limb[I] then
      begin
        if Left.Limb[I]<Right.Limb[I] then
          Exit(-1);
        Exit(1);
      end;
  Result:=0;
end;

procedure BigSubtract(var Left: TUInt192; const Right: TUInt192); inline;
var
  I: Integer;
  OldValue,Subtrahend,Borrow: QWord;
begin
  Borrow:=0;
  for I:=Low(Left.Limb) to High(Left.Limb) do
    begin
      OldValue:=Left.Limb[I];
      Subtrahend:=QWord(Right.Limb[I])+Borrow;
      Left.Limb[I]:=DWord(OldValue-Subtrahend);
      Borrow:=Ord(OldValue<Subtrahend);
    end;
end;

function BigShiftLeft(const Value: TUInt192; Shift: Integer; out Shifted: TUInt192): Boolean;
var
  I,Target,WordShift,BitShift: Integer;
  Part: QWord;
begin
  FillChar(Shifted,SizeOf(Shifted),0);
  if Shift<0 then
    Exit(False);
  WordShift:=Shift div 32;
  BitShift:=Shift and 31;
  for I:=Low(Value.Limb) to High(Value.Limb) do
    if Value.Limb[I]<>0 then
      begin
        Target:=I+WordShift;
        if Target>High(Shifted.Limb) then
          Exit(False);
        Part:=QWord(Value.Limb[I]) shl BitShift;
        Shifted.Limb[Target]:=Shifted.Limb[Target] or DWord(Part);
        if Part shr 32<>0 then
          begin
            if Target=High(Shifted.Limb) then
              Exit(False);
            Shifted.Limb[Target+1]:=Shifted.Limb[Target+1] or DWord(Part shr 32);
          end;
      end;
  Result:=True;
end;

function BigMultiplySmall(var Value: TUInt192; Factor: DWord): Boolean; inline;
var
  I: Integer;
  Product,Carry: QWord;
begin
  Carry:=0;
  for I:=Low(Value.Limb) to High(Value.Limb) do
    begin
      Product:=QWord(Value.Limb[I])*Factor+Carry;
      Value.Limb[I]:=DWord(Product);
      Carry:=Product shr 32;
    end;
  Result:=Carry=0;
end;

function BigPowerOfFive(Power: Integer): TUInt192;
begin
  Result:=BigFromQWord(1);
  while Power>0 do
    begin
      BigMultiplySmall(Result,5);
      Dec(Power);
    end;
end;

function BigRoundRatioPow2(const Numerator,Denominator: TUInt192; BinaryShift: Integer;
  out RoundedPastQWord: Boolean): QWord;
var
  N,D,Aligned,DistanceToDenominator: TUInt192;
  I,QuotientBits: Integer;
  RoundUp: Boolean;
begin
  Result:=0;
  RoundedPastQWord:=False;
  if BigBitLength(Numerator)=0 then
    Exit;
  if BinaryShift>=0 then
    begin
      if not BigShiftLeft(Numerator,BinaryShift,N) then
        begin
          RoundedPastQWord:=True;
          Exit;
        end;
      D:=Denominator;
    end
  else
    begin
      N:=Numerator;
      if not BigShiftLeft(Denominator,-BinaryShift,D) then
        Exit;
    end;

  QuotientBits:=BigBitLength(N)-BigBitLength(D);
  If QuotientBits>=0 then begin
    BigShiftLeft(D,QuotientBits,Aligned);
    If BigCompare(N,Aligned)<0 then Dec(QuotientBits);
  end;
  if QuotientBits>63 then
    begin
      RoundedPastQWord:=True;
      Exit;
    end;
  if QuotientBits>=0 then
    for I:=QuotientBits downto 0 do
      begin
        BigShiftLeft(D,I,Aligned);
        if BigCompare(N,Aligned)>=0 then
          begin
            BigSubtract(N,Aligned);
            Result:=Result or (QWord(1) shl I);
          end;
      end;

  DistanceToDenominator:=D;
  BigSubtract(DistanceToDenominator,N);
  RoundUp:=(BigCompare(N,DistanceToDenominator)>0) or
    ((BigCompare(N,DistanceToDenominator)=0) and Odd(Result));
  if RoundUp then
    if Result=High(QWord) then
      RoundedPastQWord:=True
    else
      Inc(Result);
end;

function BigFloorLog2Ratio(const Numerator,Denominator: TUInt192): Integer;
var
  Shifted: TUInt192;
begin
  Result:=BigBitLength(Numerator)-BigBitLength(Denominator);
  if Result>=0 then
    begin
      BigShiftLeft(Denominator,Result,Shifted);
      if BigCompare(Numerator,Shifted)<0 then
        Dec(Result);
    end
  else
    begin
      BigShiftLeft(Numerator,-Result,Shifted);
      if BigCompare(Shifted,Denominator)<0 then
        Dec(Result);
    end;
end;

function BigRoundRatioWide(const Numerator,Denominator: TUInt192; BinaryShift: Integer): TUInt192;
var
  N,D,Aligned,Distance: TUInt192;
  I,LimbIndex,Cmp: Integer;
begin
  Result:=BigFromQWord(0);
  If BigBitLength(Numerator)=0 then Exit;
  If BinaryShift>=0 then begin
    If not BigShiftLeft(Numerator,BinaryShift,N) then
      raise EOverflow.Create('RoundTo internal precision overflow');
    D:=Denominator;
  end else begin
    N:=Numerator;
    If not BigShiftLeft(Denominator,-BinaryShift,D) then Exit;
  end;
  I:=BigBitLength(N)-BigBitLength(D);
  If I>High(Result.Limb)*32+31 then
    raise EOverflow.Create('RoundTo internal quotient overflow');
  for I:=I downto 0 do begin
    BigShiftLeft(D,I,Aligned);
    If BigCompare(N,Aligned)>=0 then begin
      BigSubtract(N,Aligned);
      Result.Limb[I shr 5]:=Result.Limb[I shr 5] or (DWord(1) shl (I and 31));
    end;
  end;
  Distance:=D;
  BigSubtract(Distance,N);
  Cmp:=BigCompare(N,Distance);
  If (Cmp>0) or ((Cmp=0) and Odd(Result.Limb[0])) then begin
    LimbIndex:=0;
    repeat
      Inc(Result.Limb[LimbIndex]);
      If Result.Limb[LimbIndex]<>0 then Break;
      Inc(LimbIndex);
    until LimbIndex=6;
  end;
end;

procedure BuildRoundedDecimal(Mantissa: QWord; BinaryExponent: Integer; Digits: TRoundToRange;
  out Numerator,Denominator: TUInt192; out BinaryScale: Integer);
var
  Dividend,Divisor,Pow5: TUInt192;
  I,K: Integer;
begin
  K:=Abs(Digits);
  Pow5:=BigPowerOfFive(K);
  Dividend:=BigFromQWord(Mantissa);
  If Digits>=0 then begin
    Numerator:=BigRoundRatioWide(Dividend,Pow5,BinaryExponent-Digits);
    for I:=1 to Digits do BigMultiplySmall(Numerator,5);
    Denominator:=BigFromQWord(1);
    BinaryScale:=Digits;
  end else begin
    for I:=1 to K do BigMultiplySmall(Dividend,5);
    Divisor:=BigFromQWord(1);
    Numerator:=BigRoundRatioWide(Dividend,Divisor,BinaryExponent+K);
    Denominator:=Pow5;
    BinaryScale:=-K;
  end;
end;

function RoundRationalToSingleBits(const Numerator,Denominator: TUInt192;
  BinaryScale: Integer; SignBits: DWord): DWord;
var
  Exponent,RatioExponent,Shift: Integer;
  Significand: QWord;
  Carry: Boolean;
begin
  if BigBitLength(Numerator)=0 then
    Exit(SignBits);
  RatioExponent:=BigFloorLog2Ratio(Numerator,Denominator);
  Exponent:=RatioExponent+BinaryScale;
  if Exponent>127 then
    Exit(SignBits or $7f800000);
  if Exponent>=-126 then
    begin
      Shift:=23-RatioExponent;
      Significand:=BigRoundRatioPow2(Numerator,Denominator,Shift,Carry);
      if Carry or (Significand=QWord(1) shl 24) then
        begin
          Significand:=QWord(1) shl 23;
          Inc(Exponent);
          if Exponent>127 then
            Exit(SignBits or $7f800000);
        end;
      Result:=SignBits or (DWord(Exponent+127) shl 23) or (DWord(Significand) and $7fffff);
    end
  else
    begin
      Shift:=BinaryScale+149;
      Significand:=BigRoundRatioPow2(Numerator,Denominator,Shift,Carry);
      if Significand>=QWord(1) shl 23 then
        Result:=SignBits or $00800000
      else
        Result:=SignBits or DWord(Significand);
    end;
end;

function RoundRationalToDoubleBits(const Numerator,Denominator: TUInt192;
  BinaryScale: Integer; SignBits: QWord): QWord;
var
  Exponent,RatioExponent,Shift: Integer;
  Significand: QWord;
  Carry: Boolean;
begin
  if BigBitLength(Numerator)=0 then
    Exit(SignBits);
  RatioExponent:=BigFloorLog2Ratio(Numerator,Denominator);
  Exponent:=RatioExponent+BinaryScale;
  if Exponent>1023 then
    Exit(SignBits or QWord($7ff0000000000000));
  if Exponent>=-1022 then
    begin
      Shift:=52-RatioExponent;
      Significand:=BigRoundRatioPow2(Numerator,Denominator,Shift,Carry);
      if Carry or (Significand=QWord(1) shl 53) then
        begin
          Significand:=QWord(1) shl 52;
          Inc(Exponent);
          if Exponent>1023 then
            Exit(SignBits or QWord($7ff0000000000000));
        end;
      Result:=SignBits or (QWord(Exponent+1023) shl 52) or
        (Significand and QWord($000fffffffffffff));
    end
  else
    begin
      Shift:=BinaryScale+1074;
      Significand:=BigRoundRatioPow2(Numerator,Denominator,Shift,Carry);
      if Significand>=QWord(1) shl 52 then
        Result:=SignBits or QWord($0010000000000000)
      else
        Result:=SignBits or Significand;
    end;
end;

{$if sizeof(extended)=10}
function RoundRationalToExtended(const Numerator,Denominator: TUInt192;
  BinaryScale: Integer; SignBits: Word): Extended;
var
  Output: TExtended80Rec;
  Exponent,RatioExponent,Shift: Integer;
  Significand: QWord;
  Carry: Boolean;
begin
  if BigBitLength(Numerator)=0 then
    begin
      Output._Exp:=SignBits;
      Output.Frac:=0;
      Exit(Output.Value);
    end;
  RatioExponent:=BigFloorLog2Ratio(Numerator,Denominator);
  Exponent:=RatioExponent+BinaryScale;
  if Exponent>16383 then
    begin
      Output._Exp:=SignBits or $7fff;
      Output.Frac:=QWord(1) shl 63;
      Exit(Output.Value);
    end;
  if Exponent>=-16382 then
    begin
      Shift:=63-RatioExponent;
      Significand:=BigRoundRatioPow2(Numerator,Denominator,Shift,Carry);
      if Carry then
        begin
          Significand:=QWord(1) shl 63;
          Inc(Exponent);
          if Exponent>16383 then
            begin
              Output._Exp:=SignBits or $7fff;
              Output.Frac:=QWord(1) shl 63;
              Exit(Output.Value);
            end;
        end;
      Output._Exp:=SignBits or Word(Exponent+16383);
      Output.Frac:=Significand;
    end
  else
    begin
      Shift:=BinaryScale+16445;
      Significand:=BigRoundRatioPow2(Numerator,Denominator,Shift,Carry);
      if Carry or (Significand=QWord(1) shl 63) then
        Output._Exp:=SignBits or 1
      else
        Output._Exp:=SignBits;
      Output.Frac:=Significand;
    end;
  Result:=Output.Value;
end;
{$endif}

function DecimalQuantumBelowUlp(BinaryExponent: Integer; Digits: TRoundToRange): Boolean; inline;
begin
  Result:=BinaryExponent>DecimalQuantumExponent[Digits]+1;
end;


function ExactRoundToDouble(const AValue: Double; const Digits: TRoundToRange): Double;
var
  Bits,SignBits,Mantissa: QWord;
  RawExponent,BinaryExponent,BinaryScale: Integer;
  Numerator,Denominator: TUInt192;
begin
  Bits:=TDoubleRec(AValue).Data;
  SignBits:=Bits and QWord($8000000000000000);
  RawExponent:=(Bits shr 52) and $7ff;
  Mantissa:=Bits and QWord($000fffffffffffff);
  if RawExponent=0 then
    begin
      if Mantissa=0 then
        Exit(AValue);
      BinaryExponent:=-1074;
    end
  else
    begin
      if RawExponent=$7ff then
        Exit(AValue);
      Mantissa:=Mantissa or QWord(1) shl 52;
      BinaryExponent:=RawExponent-1023-52;
    end;
  if DecimalQuantumBelowUlp(BinaryExponent,Digits) then
    Exit(AValue);
  BuildRoundedDecimal(Mantissa,BinaryExponent,Digits,Numerator,Denominator,BinaryScale);
  TDoubleRec(Result).Data:=RoundRationalToDoubleBits(Numerator,Denominator,BinaryScale,SignBits);
end;

function ExactRoundToSingle(const AValue: Single; const Digits: TRoundToRange): Single; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
var
  Bits,SignBits: DWord;
  Mantissa: QWord;
  RawExponent,BinaryExponent,BinaryScale: Integer;
  Numerator,Denominator: TUInt192;
begin
  Bits:=TSingleRec(AValue).Data;
  SignBits:=Bits and $80000000;
  RawExponent:=(Bits shr 23) and $ff;
  Mantissa:=Bits and $7fffff;
  if RawExponent=0 then
    begin
      if Mantissa=0 then
        Exit(AValue);
      BinaryExponent:=-149;
    end
  else
    begin
      if RawExponent=$ff then
        Exit(AValue);
      Mantissa:=Mantissa or QWord(1) shl 23;
      BinaryExponent:=RawExponent-127-23;
    end;
  if DecimalQuantumBelowUlp(BinaryExponent,Digits) then
    Exit(AValue);
  BuildRoundedDecimal(Mantissa,BinaryExponent,Digits,Numerator,Denominator,BinaryScale);
  TSingleRec(Result).Data:=RoundRationalToSingleBits(Numerator,Denominator,BinaryScale,SignBits);
end;

{$if sizeof(extended)=10}
function ExactRoundToExtended(const AValue: Extended; const Digits: TRoundToRange): Extended;

var
  Input: TExtended80Rec;
  SignBits: Word;
  Mantissa: QWord;
  RawExponent,BinaryExponent,BinaryScale: Integer;
  Numerator,Denominator: TUInt192;
begin
  Input.Value:=AValue;
  SignBits:=Input._Exp and $8000;
  RawExponent:=Input._Exp and $7fff;
  Mantissa:=Input.Frac;
  if RawExponent=0 then
    begin
      if Mantissa=0 then
        Exit(AValue);
      BinaryExponent:=-16445;
    end
  else
    begin
      if RawExponent=$7fff then
        Exit(AValue);
      BinaryExponent:=RawExponent-16383-63;
    end;
  if DecimalQuantumBelowUlp(BinaryExponent,Digits) then
    Exit(AValue);
  BuildRoundedDecimal(Mantissa,BinaryExponent,Digits,Numerator,Denominator,BinaryScale);
  Result:=RoundRationalToExtended(Numerator,Denominator,BinaryScale,SignBits);
end;
{$endif}

{$asmmode intel}

const
  Powers5: array[0..27] of QWord = (
    1,5,25,125,625,3125,15625,78125,390625,1953125,9765625,48828125,
    244140625,1220703125,6103515625,30517578125,152587890625,762939453125,
    3814697265625,19073486328125,95367431640625,476837158203125,
    2384185791015625,11920928955078125,59604644775390625,298023223876953125,
    1490116119384765625,7450580596923828125);

function MulWide(A, B: QWord; out Hi: QWord): QWord; assembler; nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  mov rax,rcx
  mul rdx
  mov [r8],rdx
end;

function DivWide(Lo, Hi, Den: QWord; out Rem: QWord): QWord; assembler; nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  mov rax,rcx
  div r8
  mov [r9],rdx
end;

function RoundShift(Lo, Hi: QWord; Shift: Integer): QWord; inline;
var
  R, Half: QWord;
begin
  If Shift <= 0 then
    Exit(Lo shl (-Shift));
  If Shift < 64 then begin
    Result := (Lo shr Shift) or (Hi shl (64-Shift));
    Half := QWord(1) shl (Shift-1);
    R := Lo and ((Half shl 1)-1);
    If (R > Half) or ((R = Half) and Odd(Result)) then
      Inc(Result);
  end else If Shift = 64 then begin
    Result := Hi;
    Half := QWord(1) shl 63;
    If (Lo > Half) or ((Lo = Half) and Odd(Result)) then
      Inc(Result);
  end else If Shift < 128 then begin
    Dec(Shift,64);
    Result := Hi shr Shift;
    Half := QWord(1) shl (Shift-1);
    R := Hi and ((Half shl 1)-1);
    If (R > Half) or ((R = Half) and ((Lo <> 0) or Odd(Result))) then
      Inc(Result);
  end else begin
    Result := 0;
    If (Shift = 128) and ((Hi > QWord($8000000000000000)) or
      ((Hi = QWord($8000000000000000)) and (Lo <> 0))) then
      Result := 1;
  end;
end;

function RoundDivision(Lo, Hi, Den: QWord): QWord; inline;
var
  Rem: QWord;
begin
  Result := DivWide(Lo,Hi,Den,Rem);
  If (Rem > Den-Rem) or ((Rem = Den-Rem) and Odd(Result)) then
    Inc(Result);
end;

function FractionBits(Num, Den: QWord; BinaryScale: Integer): QWord;
var
  RatioExponent, Shift: Integer;
  Lo, Hi, Sig: QWord;
begin
  If Num = 0 then
    Exit(0);
  RatioExponent := BsrQWord(Num)-BsrQWord(Den);
  If RatioExponent >= 0 then begin
    If Num < (Den shl RatioExponent) then
      Dec(RatioExponent);
  end else If (Num shl (-RatioExponent)) < Den then
    Dec(RatioExponent);
  Shift := 52-RatioExponent;
  If Shift < 64 then begin
    Lo := Num shl Shift;
    If Shift = 0 then
      Hi := 0
    else
      Hi := Num shr (64-Shift);
  end else begin
    Lo := 0;
    Hi := Num shl (Shift-64);
  end;
  Sig := RoundDivision(Lo,Hi,Den);
  If Sig = (QWord(1) shl 53) then begin
    Sig := Sig shr 1;
    Inc(RatioExponent);
  end;
  Result := (QWord(RatioExponent+BinaryScale+1023) shl 52) or (Sig and QWord($fffffffffffff));
end;

function IntegerBits(Lo, Hi: QWord; BinaryScale: Integer): QWord;
var
  Top: Integer;
  Sig: QWord;
begin
  If (Hi or Lo) = 0 then
    Exit(0);
  If Hi = 0 then
    Top := BsrQWord(Lo)
  else
    Top := 64+BsrQWord(Hi);
  Sig := RoundShift(Lo,Hi,Top-52);
  If Sig = (QWord(1) shl 53) then begin
    Sig := Sig shr 1;
    Inc(Top);
  end;
  Result := (QWord(Top+BinaryScale+1023) shl 52) or (Sig and QWord($fffffffffffff));
end;

function RoundToDoubleInteger(Value: Double; Digits: TRoundToRange): Double; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
var
  Bits, Sign, M, P5, Lo, Hi, Q, Den: QWord;
  E, K, Shift, Top: Integer;
begin
  Bits := TDoubleRec(Value).Data;
  Sign := Bits and QWord($8000000000000000);
  E := Integer((Bits shr 52) and $7ff);
  If E = $7ff then
    Exit(Value);
  If E = 0 then begin
    TDoubleRec(Result).Data := Sign;
    Exit;
  end;
  M := (Bits and QWord($fffffffffffff)) or (QWord(1) shl 52);
  Dec(E,1075);
  K := Abs(Digits);
  If K > High(Powers5) then
    Exit(ExactRoundToDouble(Value,Digits));
  If Digits = 0 then begin
    If E >= 0 then
      Exit(Value);
    Q := RoundShift(M,0,-E);
    TDoubleRec(Result).Data := Sign or IntegerBits(Q,0,0);
    Exit;
  end;
  P5 := Powers5[K];
  If Digits < 0 then begin
    Lo := MulWide(M,P5,Hi);
    If Hi = 0 then
      Top := BsrQWord(Lo)
    else
      Top := 64+BsrQWord(Hi);
    Shift := -E-K;
    If Top-Shift > 52 then
      Exit(ExactRoundToDouble(Value,Digits));
    Q := RoundShift(Lo,Hi,Shift);
    TDoubleRec(Result).Data := Sign or FractionBits(Q,P5,-K);
  end else begin
    Shift := E-K;
    If Shift < 0 then begin
      Shift := -Shift;
      If (Shift >= 64) or (BsrQWord(P5)+Shift > 53) then begin
        TDoubleRec(Result).Data := Sign;
        Exit;
      end;
      Den := P5 shl Shift;
      Q := RoundDivision(M,0,Den);
    end else begin
      If (Shift > 63) or (52+Shift-BsrQWord(P5) > 52) then
        Exit(ExactRoundToDouble(Value,Digits));
      Lo := M shl Shift;
      If Shift = 0 then
        Hi := 0
      else
        Hi := M shr (64-Shift);
      Q := RoundDivision(Lo,Hi,P5);
    end;
    Lo := MulWide(Q,P5,Hi);
    TDoubleRec(Result).Data := Sign or IntegerBits(Lo,Hi,K);
  end;
end;

type
  TRoundToDoubleParam = record
    Scale: Double;
    Low, Span: QWord;
  end;
const
  RoundToDoubleParams: array[-22..22] of TRoundToDoubleParam = (
    (Scale:1e22; Low:QWord($3b5e392010175ee7); Span:QWord($33ffffffffffffe)),
    (Scale:1e21; Low:QWord($3b92e3b40a0e9b50); Span:QWord($33ffffffffffffe)),
    (Scale:1e20; Low:QWord($3bc79ca10c924224); Span:QWord($33ffffffffffffe)),
    (Scale:1e19; Low:QWord($3bfd83c94fb6d2ad); Span:QWord($33ffffffffffffe)),
    (Scale:1e18; Low:QWord($3c32725dd1d243ad); Span:QWord($33ffffffffffffe)),
    (Scale:1e17; Low:QWord($3c670ef54646d498); Span:QWord($33ffffffffffffe)),
    (Scale:1e16; Low:QWord($3c9cd2b297d889bd); Span:QWord($33ffffffffffffe)),
    (Scale:1e15; Low:QWord($3cd203af9ee75617); Span:QWord($33ffffffffffffe)),
    (Scale:1e14; Low:QWord($3d06849b86a12b9c); Span:QWord($33ffffffffffffe)),
    (Scale:1e13; Low:QWord($3d3c25c268497683); Span:QWord($33ffffffffffffe)),
    (Scale:1e12; Low:QWord($3d719799812dea12); Span:QWord($33ffffffffffffe)),
    (Scale:1e11; Low:QWord($3da5fd7fe1796496); Span:QWord($33ffffffffffffe)),
    (Scale:1e10; Low:QWord($3ddb7cdfd9d7bdbc); Span:QWord($33ffffffffffffe)),
    (Scale:1e9; Low:QWord($3e112e0be826d696); Span:QWord($33ffffffffffffe)),
    (Scale:1e8; Low:QWord($3e45798ee2308c3b); Span:QWord($33ffffffffffffe)),
    (Scale:1e7; Low:QWord($3e7ad7f29abcaf49); Span:QWord($33ffffffffffffe)),
    (Scale:1e6; Low:QWord($3eb0c6f7a0b5ed8e); Span:QWord($33ffffffffffffe)),
    (Scale:1e5; Low:QWord($3ee4f8b588e368f2); Span:QWord($33ffffffffffffe)),
    (Scale:1e4; Low:QWord($3f1a36e2eb1c432e); Span:QWord($33ffffffffffffe)),
    (Scale:1e3; Low:QWord($3f50624dd2f1a9fd); Span:QWord($33ffffffffffffe)),
    (Scale:1e2; Low:QWord($3f847ae147ae147c); Span:QWord($33ffffffffffffe)),
    (Scale:1e1; Low:QWord($3fb999999999999b); Span:QWord($33ffffffffffffe)),
    (Scale:1e0; Low:QWord($3ff0000000000000); Span:QWord($33fffffffffffff)),
    (Scale:1e1; Low:QWord($4024000000000000); Span:QWord($33fffffffffffff)),
    (Scale:1e2; Low:QWord($4059000000000000); Span:QWord($33fffffffffffff)),
    (Scale:1e3; Low:QWord($408f400000000000); Span:QWord($33fffffffffffff)),
    (Scale:1e4; Low:QWord($40c3880000000000); Span:QWord($33fffffffffffff)),
    (Scale:1e5; Low:QWord($40f86a0000000000); Span:QWord($33fffffffffffff)),
    (Scale:1e6; Low:QWord($412e848000000000); Span:QWord($33fffffffffffff)),
    (Scale:1e7; Low:QWord($416312d000000000); Span:QWord($33fffffffffffff)),
    (Scale:1e8; Low:QWord($4197d78400000000); Span:QWord($33fffffffffffff)),
    (Scale:1e9; Low:QWord($41cdcd6500000000); Span:QWord($33fffffffffffff)),
    (Scale:1e10; Low:QWord($4202a05f20000000); Span:QWord($33fffffffffffff)),
    (Scale:1e11; Low:QWord($42374876e8000000); Span:QWord($33fffffffffffff)),
    (Scale:1e12; Low:QWord($426d1a94a2000000); Span:QWord($33fffffffffffff)),
    (Scale:1e13; Low:QWord($42a2309ce5400000); Span:QWord($33fffffffffffff)),
    (Scale:1e14; Low:QWord($42d6bcc41e900000); Span:QWord($33fffffffffffff)),
    (Scale:1e15; Low:QWord($430c6bf526340000); Span:QWord($33fffffffffffff)),
    (Scale:1e16; Low:QWord($4341c37937e08000); Span:QWord($33fffffffffffff)),
    (Scale:1e17; Low:QWord($4376345785d8a000); Span:QWord($33fffffffffffff)),
    (Scale:1e18; Low:QWord($43abc16d674ec800); Span:QWord($33fffffffffffff)),
    (Scale:1e19; Low:QWord($43e158e460913d00); Span:QWord($33fffffffffffff)),
    (Scale:1e20; Low:QWord($4415af1d78b58c40); Span:QWord($33fffffffffffff)),
    (Scale:1e21; Low:QWord($444b1ae4d6e2ef50); Span:QWord($33fffffffffffff)),
    (Scale:1e22; Low:QWord($4480f0cf064dd592); Span:QWord($33fffffffffffff)));

{ The three RoundTo routines are laid out by hand (doc/ASM_LAYOUT_RULES.md): no jump, fused
  compare+jump pair or return crosses or ends on a 32-byte boundary.  The Win64 spelling of the
  first instruction is a byte shorter than the SysV one; a DS prefix (db $3E: ignored in long
  mode, no uop) makes both ABIs share one layout.  The other prefixes and the dead bytes behind
  a return move a pair off a boundary; edx is zero-extended into rdx by the movsx, so the 64-bit
  address forms give the same eax without the address-size prefix.
  cvtsi2sd/cvtsi2ss write only the low lane of xmm3 and so wait for the value xmm3 held before:
  nothing else in the routine writes xmm3, so that value came from the previous call, and a loop of
  calls became one dependency chain through the divide, both conversions and the midpoint test
  (roundto-minus2: 15 -> 30 core cycles per call against the Pascal RoundTo of the 1.0 release;
  zeroing xmm3 in the caller alone gave 1.76x).  xorps xmm3,xmm3 is a zeroing idiom resolved at
  register rename; it breaks the chain before the conversion, the same fix GCC and LLVM emit. }
function RoundToExact(const AValue: Double; const Digits: TRoundToRange): Double; assembler; nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  db $3E
  movsx edx,dl
  test edx,edx
  jz @integral
  lea eax,[rdx+22]
  cmp eax,44
  ja @fallback
  lea eax,[rax+rax*2]
  lea r11,[rip+RoundToDoubleParams]
  lea r11,[r11+rax*8]
  movq r8,xmm0
  db $3E
  btr r8,63
  sub r8,[r11+8]
  cmp r8,[r11+16]
  ja @fallback
  movsd xmm1,[r11]
  xorps xmm3,xmm3                 { breaks the false dependency of cvtsi2sd below }
  movapd xmm2,xmm0
  test edx,edx
  jg @divide
  mulsd xmm2,xmm1
  jmp @round
@divide:
  divsd xmm2,xmm1
@round:
  cvtsd2si rax,xmm2
  cvtsi2sd xmm3,rax
  test rax,rax
  jne @midpoint
  movq rax,xmm2
  shr rax,63
  shl rax,63
  movq xmm3,rax
@midpoint:
  movq rax,xmm2
  mov rcx,rax
  shr rcx,52
  add ecx,13
  shl rax,cl
  mov r8,$8000000000000000
  cmp rax,r8
  je @fallback
  movapd xmm0,xmm3
  test edx,edx
  jg @multiply
  divsd xmm0,xmm1
  ret
@multiply:
  mulsd xmm0,xmm1
  ret
  { dead bytes: the Digits=0 path is reached by a jump and is 58 bytes up to its last
    compare - inside one line from a line start, across two from byte 46 }
  align 64
@integral:
  movq r8,xmm0
  mov r9,r8
  btr r9,63
  mov r11,$7ff0000000000000
  cmp r9,r11
  jae @unchanged
  mov r11,$4330000000000000
  cmp r9,r11
  jae @unchanged
  mov r11,$0010000000000000
  cmp r9,r11
  jae @round0
  shr r8,63
  shl r8,63
  movq xmm0,r8
@unchanged:
  ret
  { dead bytes: like @integral, @round0 starts a line.  On byte 59 the block lay across the
    line, and RoundTo(x, 0) went from 7.4 to 8.2 ns on the Ryzen }
  align 64
@round0:
  cvtsd2si rax,xmm0
  test rax,rax
  jne @integer_result
  movq rax,xmm0
  shr rax,63
  shl rax,63
  movq xmm0,rax
  ret
@integer_result:
  cvtsi2sd xmm0,rax
  ret
@fallback:
  jmp RoundToDoubleInteger
end;

type
  TRoundToSingleParam = record
    Scale: Single;
    Low,Span,Identity: DWord;
  end;
const
  RoundToSingleParams: array[-10..10] of TRoundToSingleParam = (
    (Scale:1e10; Low:$2edbe700; Span:$b7ffffe; Identity:$3b000000),
    (Scale:1e9; Low:$30897060; Span:$b7ffffe; Identity:$3d000000),
    (Scale:1e8; Low:$322bcc78; Span:$b7ffffe; Identity:$3e800000),
    (Scale:1e7; Low:$33d6bf96; Span:$b7ffffe; Identity:$40000000),
    (Scale:1e6; Low:$358637be; Span:$b7ffffe; Identity:$42000000),
    (Scale:1e5; Low:$3727c5ad; Span:$b7ffffe; Identity:$43800000),
    (Scale:1e4; Low:$38d1b718; Span:$b7ffffe; Identity:$45000000),
    (Scale:1e3; Low:$3a831270; Span:$b7ffffe; Identity:$47000000),
    (Scale:1e2; Low:$3c23d70b; Span:$b7ffffe; Identity:$48800000),
    (Scale:1e1; Low:$3dccccce; Span:$b7ffffe; Identity:$4a000000),
    (Scale:1e0; Low:$3f800000; Span:$b7fffff; Identity:$4b800000),
    (Scale:1e1; Low:$41200000; Span:$b7fffff; Identity:$4d800000),
    (Scale:1e2; Low:$42c80000; Span:$b7fffff; Identity:$4f000000),
    (Scale:1e3; Low:$447a0000; Span:$b7fffff; Identity:$50800000),
    (Scale:1e4; Low:$461c4000; Span:$b7fffff; Identity:$52800000),
    (Scale:1e5; Low:$47c35000; Span:$b7fffff; Identity:$54000000),
    (Scale:1e6; Low:$49742400; Span:$b7fffff; Identity:$55800000),
    (Scale:1e7; Low:$4b189680; Span:$b7fffff; Identity:$57800000),
    (Scale:1e8; Low:$4cbebc20; Span:$b7fffff; Identity:$59000000),
    (Scale:1e9; Low:$4e6e6b28; Span:$b7fffff; Identity:$5a800000),
    (Scale:1e10; Low:$501502f9; Span:$b7fffff; Identity:$5c800000));
{ Laid out by hand like the Double routine above.  The jump to the exact routine stands behind
  the two returns of the fast path, where every jump to it is a short one, and the two early
  "unchanged" exits take the nearest return. }
function RoundToExact(const AValue: Single; const Digits: TRoundToRange): Single; assembler; nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  db $3E
  movsx edx,dl
  test edx,edx
  jz @integral
  lea eax,[rdx+10]
  cmp eax,20
  db $77,$79                      { ja @fallback (rel8 written out, doc/ASM_LAYOUT_RULES.md) }
  shl eax,4
  lea r11,[rip+RoundToSingleParams]
  add r11,rax
  movd eax,xmm0
  db $3E,$3E
  and eax,$7fffffff
  cmp eax,$7f800000
  jae @return_now
  cmp eax,[r11+12]
  jae @return_now
  xorps xmm3,xmm3                 { breaks the false dependency of cvtsi2ss below, in the place
                                    of three DS prefixes: the cmp/ja behind stays on byte 64 }
  sub eax,[r11+4]
  cmp eax,[r11+8]
  ja @fallback
  movss xmm1,[r11]
  movaps xmm2,xmm0
  test edx,edx
  jg @divide
  mulss xmm2,xmm1
  jmp @round
@divide:
  divss xmm2,xmm1
@round:
  cvtss2si eax,xmm2
  cvtsi2ss xmm3,eax
  movd eax,xmm2
  mov ecx,eax
  shr ecx,23
  add ecx,10
  shl eax,cl
  cmp eax,$80000000
  je @fallback
  test edx,edx
  jg @multiply
  movaps xmm0,xmm3
  divss xmm0,xmm1
@return_now:
  ret
@multiply:
  movaps xmm0,xmm3
  mulss xmm0,xmm1
  ret
@fallback:
  jmp ExactRoundToSingle
  db $66,$90                      { dead: the first compare of @integral on byte 32 }
@integral:
  movd eax,xmm0
  mov ecx,eax
  and ecx,$7fffffff
  cmp ecx,$4b000000
  jae @unchanged
  cmp ecx,$00800000
  jb @signedzero
  cvtss2si ecx,xmm0
  test ecx,ecx
  jz @signedzero
  cvtsi2ss xmm0,ecx
@unchanged:
  ret
  align 64                        { dead bytes: the block would lie across the line }
@signedzero:
  and eax,$80000000
  movd xmm0,eax
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
{$if sizeof(extended)=10}
type
  TRoundToBinary80 = packed record
    Mantissa: QWord;
    Exponent: Word;
  end;
const
  { Integer payloads retain all 64 significand bits even when decimal
    floating literals are parsed through binary64. }
  RoundToExtendedPowers10: array[0..27] of TRoundToBinary80 = (
    (Mantissa:QWord($8000000000000000); Exponent:$3fff),
    (Mantissa:QWord($a000000000000000); Exponent:$4002),
    (Mantissa:QWord($c800000000000000); Exponent:$4005),
    (Mantissa:QWord($fa00000000000000); Exponent:$4008),
    (Mantissa:QWord($9c40000000000000); Exponent:$400c),
    (Mantissa:QWord($c350000000000000); Exponent:$400f),
    (Mantissa:QWord($f424000000000000); Exponent:$4012),
    (Mantissa:QWord($9896800000000000); Exponent:$4016),
    (Mantissa:QWord($bebc200000000000); Exponent:$4019),
    (Mantissa:QWord($ee6b280000000000); Exponent:$401c),
    (Mantissa:QWord($9502f90000000000); Exponent:$4020),
    (Mantissa:QWord($ba43b74000000000); Exponent:$4023),
    (Mantissa:QWord($e8d4a51000000000); Exponent:$4026),
    (Mantissa:QWord($9184e72a00000000); Exponent:$402a),
    (Mantissa:QWord($b5e620f480000000); Exponent:$402d),
    (Mantissa:QWord($e35fa931a0000000); Exponent:$4030),
    (Mantissa:QWord($8e1bc9bf04000000); Exponent:$4034),
    (Mantissa:QWord($b1a2bc2ec5000000); Exponent:$4037),
    (Mantissa:QWord($de0b6b3a76400000); Exponent:$403a),
    (Mantissa:QWord($8ac7230489e80000); Exponent:$403e),
    (Mantissa:QWord($ad78ebc5ac620000); Exponent:$4041),
    (Mantissa:QWord($d8d726b7177a8000); Exponent:$4044),
    (Mantissa:QWord($878678326eac9000); Exponent:$4048),
    (Mantissa:QWord($a968163f0a57b400); Exponent:$404b),
    (Mantissa:QWord($d3c21bcecceda100); Exponent:$404e),
    (Mantissa:QWord($84595161401484a0); Exponent:$4052),
    (Mantissa:QWord($a56fa5b99019a5c8); Exponent:$4055),
    (Mantissa:QWord($cecb8f27f4200f3a); Exponent:$4058));
  RoundToExtendedMaxInputExponent: array[-27..27] of Word = (
    16355,16358,16361,16365,16368,16371,16375,16378,16381,16385,16388,
    16391,16395,16398,16401,16405,16408,16411,16415,16418,16421,16425,
    16428,16431,16435,16438,16441,16445,16448,16451,16454,16458,16461,
    16464,16468,16471,16474,16478,16481,16484,16488,16491,16494,16498,
    16501,16504,16508,16511,16514,16518,16521,16524,16528,16531,16534);

{ Linux x86-64 SysV. Value is the native 80-bit stack argument, result ST(0).
  The red zone holds one scaled payload. No floating control state is changed. }
{$push}{$codealign proc=64}       { layout: the entry on a 64-byte line }
function RoundToExact(const AValue: Extended; const Digits: TRoundToRange): Extended; assembler; nostackframe;
asm
  movzx eax,word ptr [rsp+16]
  and eax,$7fff
  cmp eax,$7fff
  je @unchanged
  test eax,eax
  jz @zero
  movsx ecx,dil
  test ecx,ecx
  jz @integral
  lea edx,[ecx+27]
  cmp edx,54
  ja @fallback
  lea r11,[rip+RoundToExtendedMaxInputExponent]
  movzx edx,word ptr [r11+rdx*2]
  cmp eax,edx
  ja @fallback
  mov eax,ecx
  neg eax
  cmovs eax,ecx
  lea eax,[eax+eax*4]
  lea r11,[rip+RoundToExtendedPowers10]
  fld tbyte ptr [r11+rax*2]
  fld tbyte ptr [rsp+8]
  test ecx,ecx
  jg @divide
  fmul st,st(1)
  jmp @midpoint
@divide:
  fdiv st,st(1)
@midpoint:
  fld st
  fstp tbyte ptr [rsp-16]
  movzx ecx,word ptr [rsp-8]
  db $3E                          { the compare and its jump behind the line }
  and ecx,$7fff
  cmp ecx,$3fff
  jb @fallback_pop
  db $3E,$3E,$3E                  { the next compare and its jump behind byte 32 }
  add ecx,2
  mov rax,qword ptr [rsp-16]
  shl rax,cl
  mov rdx,$8000000000000000
  cmp rax,rdx
  je @fallback_pop
  frndint
  test dil,dil
  jg @multiply
  fdiv st,st(1)
  fstp st(1)
  ret
@multiply:
  fmulp st(1),st
  ret
@integral:
  fld tbyte ptr [rsp+8]
  frndint
  ret
  db $0F,$1F,$44,$00,$00          { dead: @zero on a line start, its test+jz inside the line }
@zero:
  fldz
  test word ptr [rsp+16],$8000
  jz @return
  fchs
@return:
  ret
@unchanged:
  fld tbyte ptr [rsp+8]
  ret
@fallback_pop:
  fstp st
  fstp st
@fallback:
  jmp ExactRoundToExtended
end;
{$pop}
{$else}
function RoundToExact(const AValue: Extended; const Digits: TRoundToRange): Extended;
begin
  Result:=RoundToExact(Double(AValue),Digits);
end;
{$endif}
{$endif}

{$asmmode gas}

{$pop}

function RoundTo(const AValue: Double; const Digits: TRoundToRange; AMode: TDecimalRounding): Double;
begin
  Result:=RoundDecimal(AValue,-Digits,AMode);
end;

function RoundTo(const AValue: Single; const Digits: TRoundToRange; AMode: TDecimalRounding): Single;
begin
  Result:=RoundDecimal(AValue,-Digits,AMode);
end;

{ Delphi's "symmetric arithmetic rounding": halves away from zero - now on the shown decimal value, as RoundTo }
function SimpleRoundTo(const AValue: Single; const Digits: TRoundToRange = -2): Single;
begin
  Result:=RoundDecimal(AValue,-Digits,drHalfUp);
end;

function SimpleRoundTo(const AValue: Double; const Digits: TRoundToRange = -2): Double;
begin
  Result:=RoundDecimal(AValue,-Digits,drHalfUp);
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function SimpleRoundTo(const AValue: Extended; const Digits: TRoundToRange = -2): Extended;
begin
  Result:=RoundDecimal(Double(AValue),-Digits,drHalfUp);
end;
{$endif}

function RandomFrom(const AValues: array of Double): Double; overload;
begin
  result:=AValues[random(High(AValues)+1)];
end;

function RandomFrom(const AValues: array of Integer): Integer; overload;
begin
  result:=AValues[random(High(AValues)+1)];
end;

function RandomFrom(const AValues: array of Int64): Int64; overload;
begin
  result:=AValues[random(High(AValues)+1)];
end;

generic function RandomFrom<T>(const AValues:array of T):T;
begin
  result:=AValues[random(High(AValues)+1)];
end;

{ (1+ARate)^NPeriods as AHigh+ALow in double-double: 1+ARate itself split into two doubles, so a rate of 1e-9 keeps
  all its digits (rounding 1+r costs n*eps relative to the result and leaves (q^n-1)/(q-1) only a few digits for
  small rates); Dekker's products whatever the CPU, so every machine gets the same bits. False past the split's
  range or for a negative NPeriods }
function CompoundDD(ARate: Double; NPeriods: Integer; out AHigh, ALow: Double): Boolean;
var
  LBaseHigh, LBaseLow, LCarry: Double;
  LMagnitude: Cardinal;
begin
  AHigh:=1.0;
  ALow:=0.0;
  if NPeriods<0 then
    Exit(False);
  LBaseHigh:=1.0+ARate;
  LCarry:=LBaseHigh-1.0;
  LBaseLow:=(1.0-(LBaseHigh-LCarry))+(ARate-LCarry);
  LMagnitude:=Cardinal(NPeriods);
  while LMagnitude<>0 do
    begin
      if LMagnitude and 1<>0 then
        MultiplyDD(AHigh,ALow,LBaseHigh,LBaseLow,AHigh,ALow);
      LMagnitude:=LMagnitude shr 1;
      if LMagnitude<>0 then
        MultiplyDD(LBaseHigh,LBaseLow,LBaseHigh,LBaseLow,LBaseHigh,LBaseLow);
    end;
  Result:=(AHigh-AHigh=0) and (abs(AHigh)<1e300) and (abs(AHigh)>1e-290);
end;

{ the same with FMA for the products' low halves: exact either way, so the same bits, faster }
{$push}
{$fputype avx2}
function CompoundDDFma(ARate: Double; NPeriods: Integer; out AHigh, ALow: Double): Boolean;
var
  LBaseHigh, LBaseLow, LCarry: Double;
  LMagnitude: Cardinal;
begin
  AHigh:=1.0;
  ALow:=0.0;
  if NPeriods<0 then
    Exit(False);
  LBaseHigh:=1.0+ARate;
  LCarry:=LBaseHigh-1.0;
  LBaseLow:=(1.0-(LBaseHigh-LCarry))+(ARate-LCarry);
  LMagnitude:=Cardinal(NPeriods);
  while LMagnitude<>0 do
    begin
      if LMagnitude and 1<>0 then
        MultiplyDDFma(AHigh,ALow,LBaseHigh,LBaseLow,AHigh,ALow);
      LMagnitude:=LMagnitude shr 1;
      if LMagnitude<>0 then
        MultiplyDDFma(LBaseHigh,LBaseLow,LBaseHigh,LBaseLow,LBaseHigh,LBaseLow);
    end;
  Result:=(AHigh-AHigh=0) and (abs(AHigh)<1e300) and (abs(AHigh)>1e-290);
end;
{$pop}
{$fputype sse64} { $pop leaves the FPU type alone, see HasFma }

function CompoundDDBest(ARate: Double; NPeriods: Integer; out AHigh, ALow: Double): Boolean; inline;
begin
  if HasFma then
    Result:=CompoundDDFma(ARate,NPeriods,AHigh,ALow)
  else
    Result:=CompoundDD(ARate,NPeriods,AHigh,ALow);
end;

{ q^n (AHigh+ALow) and the annuity factor (q^n-1)/r - times q for payments at the start of a period - with
  q = 1+ARate, ARate <> 0 }
procedure Compound(ARate: Float; NPeriods: Integer; APaymentTime: TPaymentTime; out AHigh, ALow, AFactor: Float);
begin
  if CompoundDDBest(ARate,NPeriods,AHigh,ALow) then
    AFactor:=((AHigh-1.0)+ALow)/ARate
  else
    begin
      AHigh:=power(1.0+ARate,NPeriods);
      ALow:=0;
      AFactor:=(AHigh-1.0)/ARate;
    end;
  if APaymentTime=ptStartOfPeriod then
    AFactor:=AFactor+AFactor*ARate;
end;

function FutureValue(ARate: Float; NPeriods: Integer;
  APayment, APresentValue: Float; APaymentTime: TPaymentTime): Float;
var
  qn, qnlow, factor: Float;
begin
  if ARate = 0 then
    Result := -APresentValue - APayment * NPeriods
  else begin
    Compound(ARate, NPeriods, APaymentTime, qn, qnlow, factor);
    Result := -((APresentValue * qn + APayment * factor) + APresentValue * qnlow);
  end;
end;

function InterestRate(NPeriods: Integer; APayment, APresentValue, AFutureValue: Float;
  APaymentTime: TPaymentTime): Float;
{ The interest rate cannot be calculated analytically. We solve the equation
  numerically by means of the Newton method:
  - guess value for the interest reate
  - calculate at which interest rate the tangent of the curve fv(rate)
    (straight line!) has the requested future vale.
  - use this rate for the next iteration. }
const
  DELTA = 0.001;
  EPS = 1E-9;   // required precision of interest rate (after typ. 6 iterations)
  MAXIT = 20;   // max iteration count to protect against non-convergence
var
  r1, r2, dr: Float;
  fv1, fv2: Float;
  iteration: Integer;
begin
  iteration := 0;
  r1 := 0.05;  // initial guess
  repeat
    r2 := r1 + DELTA;
    fv1 := FutureValue(r1, NPeriods, APayment, APresentValue, APaymentTime);
    fv2 := FutureValue(r2, NPeriods, APayment, APresentValue, APaymentTime);
    dr := (AFutureValue - fv1) / (fv2 - fv1) * delta;  // tangent at fv(r)
    r1 := r1 + dr;      // next guess
    inc(iteration);
  until (abs(dr) < EPS) or (iteration >= MAXIT);
  { an unconverged rate was returned as if it were the answer }
  if not (abs(dr) < EPS) then
    raise EInvalidArgument.Create('InterestRate did not converge');
  Result := r1;
end;

function NumberOfPeriods(ARate, APayment, APresentValue, AFutureValue: Float;
  APaymentTime: TPaymentTime): Float;
{ Solve the cash flow equation (1) for q^n and take the logarithm }
var
  q, x1, x2: Float;
begin
  if ARate = 0 then
    Result := -(APresentValue + AFutureValue) / APayment
  else begin
    q := 1.0 + ARate;
    if APaymentTime = ptStartOfPeriod then
      APayment := APayment * q;
    x1 := APayment - AFutureValue * ARate;
    x2 := APayment + APresentValue * ARate;
    if   (x2 = 0)                    // we have to divide by x2
      or (sign(x1) * sign(x2) < 0)   // the argument of the log is negative
    then
      Result := Infinity
    else begin
      Result := ln(x1/x2) / ln(q);
    end;
  end;
end;

function Payment(ARate: Float; NPeriods: Integer;
  APresentValue, AFutureValue: Float; APaymentTime: TPaymentTime): Float;
var
  qn, qnlow, factor, growth, numerator: Float;
begin
  if ARate = 0 then
    Result := -(AFutureValue + APresentValue) / NPeriods
  else begin
    { the numerator FV + PV*q^n is also (PV+FV) + PV*(q^n-1); each form cancels where the other does not - PV
      close to -FV (7.3e6 each for 3000: 2000 eps in the first), q^n near 0 for a negative rate (the second) -
      so the one with the smaller terms }
    Compound(ARate, NPeriods, APaymentTime, qn, qnlow, factor);
    growth := (qn - 1.0) + qnlow;
    if abs(AFutureValue) + abs(APresentValue * qn) <=
      abs(APresentValue + AFutureValue) + abs(APresentValue * growth) then
      numerator := (AFutureValue + APresentValue * qn) + APresentValue * qnlow
    else
      numerator := (APresentValue + AFutureValue) + APresentValue * growth;
    Result := -numerator / factor;
  end;
end;

function PresentValue(ARate: Float; NPeriods: Integer;
  APayment, AFutureValue: Float; APaymentTime: TPaymentTime): Float;
var
  qn, qnlow, factor: Float;
begin
  if ARate = 0.0 then
    Result := -AFutureValue - APayment * NPeriods
  else begin
    Compound(ARate, NPeriods, APaymentTime, qn, qnlow, factor);
    Result := -(AFutureValue + APayment * factor) / (qn + qnlow);
  end;
end;

function FloatExceptionsUnmasked(const Exceptions: TFPUExceptionMask): Boolean;
  nostackframe; assembler;
asm
  { Read the real control register used by Float arithmetic on this target.
    A registry updated only through Math.SetExceptionMask cannot own changes
    made by System, foreign code or direct register APIs.  The register goes
    out through a slot the routine owns without moving rsp - the home area of
    its parameter on Win64, the red zone on SysV -, so the routine stays a
    leaf with nothing to tell the unwinder. }
  {$if sizeof(float)>8}
  {$ifdef MSWINDOWS}
  fnstcw 8(%rsp)
  movzwl 8(%rsp),%eax
  {$else}
  fnstcw -8(%rsp)
  movzwl -8(%rsp),%eax
  {$endif}
  {$else}
  {$ifdef MSWINDOWS}
  stmxcsr 8(%rsp)
  movl 8(%rsp),%eax
  {$else}
  stmxcsr -8(%rsp)
  movl -8(%rsp),%eax
  {$endif}
  shrl $7,%eax
  {$endif}
  notl %eax
  andl Exceptions,%eax
  setne %al
end;

function NormUnmaskedSingle(const data: PSingle; const N: Integer): Float;
var
  i: SizeInt;
begin
  Result:=0;
  for i:=0 to N-1 do
    Result:=hypot(Result,data[i]);
end;

function NormUnmaskedDouble(const data: PDouble; const N: Integer): Float;
var
  i: SizeInt;
begin
  Result:=0;
  for i:=0 to N-1 do
    Result:=hypot(Result,data[i]);
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function NormUnmaskedExtended(const data: PExtended; const N: Integer): Float;
var
  i: SizeInt;
begin
  Result:=0;
  for i:=0 to N-1 do
    Result:=hypot(Result,data[i]);
end;
{$endif FPC_HAS_TYPE_EXTENDED}


{ Delphi's finance functions, as Excel's: a cash paid out is negative }

function SLNDepreciation(const Cost, Salvage: Float; Life: Integer): Float;
begin
  if Life<=0 then
    raise EInvalidArgument.Create('SLNDepreciation: Life must be positive');
  Result:=(Cost-Salvage)/Life;
end;

function SYDDepreciation(const Cost, Salvage: Float; Life, Period: Integer): Float;
begin
  if (Life<=0) or (Period<1) or (Period>Life) then
    raise EInvalidArgument.Create('SYDDepreciation: Period must be in 1..Life');
  Result:=(Cost-Salvage)*(Life-Period+1)*2/(Life*(Life+1.0));
end;

{ factor 2 (Excel's DDB): the book value times 2/Life, never below Salvage }
function DoubleDecliningBalance(const Cost, Salvage: Float; Life, Period: Integer): Float;
var
  LBook, LRate, LDepreciation: Float;
  I: Integer;
begin
  if (Life<=0) or (Period<1) or (Period>Life) or (Cost<0) or (Salvage<0) then
    raise EInvalidArgument.Create('DoubleDecliningBalance: Period must be in 1..Life');
  LRate:=2/Life;
  if LRate>1 then
    LRate:=1;
  LBook:=Cost;
  Result:=0;
  for I:=1 to Period do
    begin
    LDepreciation:=LBook*LRate;
    if LBook-LDepreciation<Salvage then
      LDepreciation:=LBook-Salvage;
    if LDepreciation<0 then
      LDepreciation:=0;
    LBook:=LBook-LDepreciation;
    Result:=LDepreciation;
    end;
end;

procedure CheckRate(const Rate: Float); inline;
begin
  if Rate<=-1 then
    raise EInvalidArgument.Create('the rate must be above -1 (-100%)');
end;

{ the flows' value at ARate in double-double: Horner's rule in 1/(1+ARate), with 1+ARate kept exact (two doubles)
  - in plain doubles the rounding of 1+r alone moves the root by eps*(1+r)/r relative, 20 ulps at 5%, and the
  discount factors add one rounding a period }
function CashFlowsValueDD(ARate: Double; const CashFlows: array of Double; AOnePeriodLater: Boolean = False): Double;
var
  LBaseHigh, LBaseLow, LCarry, LFactorHigh, LFactorLow, LProduct, LProductLow, LHigh, LLow, LSum, LBack: Double;
  I: Integer;
begin
  LBaseHigh:=1.0+ARate;
  LCarry:=LBaseHigh-1.0;
  LBaseLow:=(1.0-(LBaseHigh-LCarry))+(ARate-LCarry);
  LFactorHigh:=1.0/LBaseHigh;
  TwoProduct(LFactorHigh,LBaseHigh,LProduct,LProductLow);
  LFactorLow:=(((1.0-LProduct)-LProductLow)-LFactorHigh*LBaseLow)/LBaseHigh;
  if Length(CashFlows)=0 then
    Exit(0);
  LHigh:=CashFlows[High(CashFlows)];
  LLow:=0.0;
  for I:=High(CashFlows)-1 downto 0 do
    begin
      MultiplyDD(LHigh,LLow,LFactorHigh,LFactorLow,LHigh,LLow);
      { (LHigh+LLow) + CashFlows[I], the sum's error kept (TwoSum) }
      LSum:=LHigh+CashFlows[I];
      LBack:=LSum-LHigh;
      LLow:=LLow+((LHigh-(LSum-LBack))+(CashFlows[I]-LBack));
      LHigh:=LSum+LLow;
      LLow:=LLow-(LHigh-LSum);
    end;
  if AOnePeriodLater then
    MultiplyDD(LHigh,LLow,LFactorHigh,LFactorLow,LHigh,LLow);
  Result:=LHigh+LLow;
end;

{$push}
{$fputype avx2}
function CashFlowsValueDDFma(ARate: Double; const CashFlows: array of Double; AOnePeriodLater: Boolean): Double;
var
  LBaseHigh, LBaseLow, LCarry, LFactorHigh, LFactorLow, LProduct, LProductLow, LHigh, LLow, LSum, LBack: Double;
  I: Integer;
begin
  LBaseHigh:=1.0+ARate;
  LCarry:=LBaseHigh-1.0;
  LBaseLow:=(1.0-(LBaseHigh-LCarry))+(ARate-LCarry);
  LFactorHigh:=1.0/LBaseHigh;
  LProduct:=LFactorHigh*LBaseHigh;
  LProductLow:=FMADouble(LFactorHigh,LBaseHigh,-LProduct);
  LFactorLow:=(((1.0-LProduct)-LProductLow)-LFactorHigh*LBaseLow)/LBaseHigh;
  if Length(CashFlows)=0 then
    Exit(0);
  LHigh:=CashFlows[High(CashFlows)];
  LLow:=0.0;
  for I:=High(CashFlows)-1 downto 0 do
    begin
      MultiplyDDFma(LHigh,LLow,LFactorHigh,LFactorLow,LHigh,LLow);
      { (LHigh+LLow) + CashFlows[I], the sum's error kept (TwoSum) }
      LSum:=LHigh+CashFlows[I];
      LBack:=LSum-LHigh;
      LLow:=LLow+((LHigh-(LSum-LBack))+(CashFlows[I]-LBack));
      LHigh:=LSum+LLow;
      LLow:=LLow-(LHigh-LSum);
    end;
  if AOnePeriodLater then
    MultiplyDDFma(LHigh,LLow,LFactorHigh,LFactorLow,LHigh,LLow);
  Result:=LHigh+LLow;
end;
{$pop}
{$fputype sse64} { $pop leaves the FPU type alone, see HasFma }

function CashFlowsValueBest(ARate: Double; const CashFlows: array of Double; AOnePeriodLater: Boolean = False): Double;
begin
  if HasFma then
    Result:=CashFlowsValueDDFma(ARate,CashFlows,AOnePeriodLater)
  else
    Result:=CashFlowsValueDD(ARate,CashFlows,AOnePeriodLater);
end;

{ CashFlows[0] at the end of the first period (ptStartOfPeriod: at its start, so undiscounted); the sum in
  double-double (a plain loop: up to 30 eps of the terms with 60 flows, one rounding a discount factor) }
function NetPresentValue(const Rate: Float; const CashFlows: array of Double;
  PaymentTime: TPaymentTime): Float;
begin
  CheckRate(Rate);
  Result:=CashFlowsValueBest(Rate,CashFlows,PaymentTime=ptEndOfPeriod);
end;

{ the rate at which the flows (CashFlows[0] now, one per period after) are worth nothing today; Newton from Guess
  with a bisection fallback, EInvalidArgument when no rate is found; the last steps
  take the value in double-double, so the rate is as exact as the flows allow }
function InternalRateOfReturn(const Guess: Float; const CashFlows: array of Double): Float;
const
  Epsilon = 1E-12;
  MaxIterations = 100;

  function ValueAt(ARate: Float; out ADerivative: Float): Float;
  var
    I: Integer;
    LFactor, LDiscount: Float;
  begin
    LFactor:=1/(1+ARate);
    LDiscount:=1;
    Result:=0;
    ADerivative:=0;
    for I:=0 to High(CashFlows) do
      begin
      Result:=Result+CashFlows[I]*LDiscount;
      ADerivative:=ADerivative-I*CashFlows[I]*LDiscount*LFactor;
      LDiscount:=LDiscount*LFactor;
      end;
  end;

  { Newton steps with the exact value until they stop shrinking }
  function Polish(ARate: Float): Float;
  var
    LIndex: Integer;
    LSlope, LPolishStep, LLastStep: Float;
  begin
    Result:=ARate;
    LLastStep:=Infinity;
    for LIndex:=1 to 4 do
      begin
      ValueAt(Result,LSlope);
      if (LSlope=0) or (LSlope-LSlope<>0) then
        Exit;
      LPolishStep:=CashFlowsValueBest(Result,CashFlows)/LSlope;
      if not (abs(LPolishStep)<abs(LLastStep)) then
        Exit;
      Result:=Result-LPolishStep;
      LLastStep:=LPolishStep;
      if LPolishStep=0 then
        Exit;
      end;
  end;

const
  IrrGrid: array[0..20] of Float = (-0.999999, -0.99999, -0.9999, -0.999, -0.99, -0.9, -0.5, -0.2, -0.05, 0, 0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10, 100,
    1E3, 1E6);
var
  LRate, LValue, LDerivative, LStep, LLow, LHigh, LLowValue, LMid, LMidValue, LGridRate: Float;
  I: Integer;
begin
  if Length(CashFlows)<2 then
    raise EInvalidArgument.Create('InternalRateOfReturn needs two cash flows');
  LRate:=Guess;
  for I:=1 to MaxIterations do
    begin
    if LRate<=-1 then
      Break;
    LValue:=ValueAt(LRate,LDerivative);
    if LDerivative=0 then
      Break;
    LStep:=LValue/LDerivative;
    { a step to -100% or below: half way there instead (two flows with the root at -99.95% jumped past -1 and
      gave up) }
    if LRate-LStep<=-1 then
      LStep:=(LRate+1)/2;
    LRate:=LRate-LStep;
    if abs(LStep)<=Epsilon*Max(1.0,abs(LRate)) then
      Exit(Polish(LRate));
    end;
  { bisection between the first two rates of the grid where the value changes sign; rates where the value
    overflows are skipped (at -0.999999 sixty flows reach 1e354: Inf - Inf, and a NaN never changes sign, so the
    bisection ran to the top of its range and returned that as the rate) }
  LLow:=0;
  LLowValue:=NaN;
  LHigh:=NaN;
  for LGridRate in IrrGrid do
    begin
    LMidValue:=ValueAt(LGridRate,LDerivative);
    if LMidValue-LMidValue<>0 then
      continue;
    if LMidValue=0 then
      Exit(LGridRate);
    if (LLowValue=LLowValue) and (LMidValue*LLowValue<0) then
      begin
      LHigh:=LGridRate;
      Break;
      end;
    LLow:=LGridRate;
    LLowValue:=LMidValue;
    end;
  if LHigh<>LHigh then
    raise EInvalidArgument.Create('InternalRateOfReturn found no rate');
  for I:=1 to 400 do
    begin
    LMid:=(LLow+LHigh)/2;
    LMidValue:=ValueAt(LMid,LDerivative);
    if (LMidValue=0) or (LHigh-LLow<=Epsilon*Max(1.0,abs(LMid))) then
      Exit(Polish(LMid));
    if LMidValue*LLowValue<0 then
      LHigh:=LMid
    else
      begin
      LLow:=LMid;
      LLowValue:=LMidValue;
      end;
    end;
  Result:=(LLow+LHigh)/2;
end;

{ (1+ARate)^NPeriods - 1 without the cancellation (to the double-double's precision), and (1+ARate)^NPeriods }
function GrowthMinusOne(ARate: Float; NPeriods: Integer; out AGrowth: Float): Float;
var
  LHigh, LLow: Double;
begin
  if CompoundDDBest(ARate,NPeriods,LHigh,LLow) then
    begin
      AGrowth:=LHigh+LLow;
      Result:=(LHigh-1.0)+LLow;
    end
  else
    begin
      AGrowth:=power(1.0+ARate,NPeriods);
      Result:=AGrowth-1.0;
    end;
end;

procedure CheckPeriod(Period, NPeriods: Integer; const AName: string);
begin
  if (Period<1) or (Period>NPeriods) then
    raise EInvalidArgument.Create(AName+': Period must be in 1..NPeriods');
end;

{ the interest part of payment Period (1..NPeriods), Excel's IPMT: the balance before it, times the rate (payments
  at the start: discounted one period). The balance is written as
    (PV*(q^n - q^k) + FV*(1 - q^k)) / (q^n - 1),  k = Period-1
  with every q^m - 1 from GrowthMinusOne: the textbook PV*q^k + PMT*(q^k-1)/r cancels two terms of size PV*q^k
  (r = 24.6%, n = 470, Period 292: 2.9e34 each, for a balance of 4.3e6 - the interest came out as -2.1e17) }
function InterestPayment(const Rate: Float; Period, NPeriods: Integer;
  const APresentValue, AFutureValue: Float; PaymentTime: TPaymentTime): Float;
var
  LGrowth, LGrowthBefore, LGrowthAfter, LAll, LBefore, LAfter, LBalance: Float;
begin
  CheckRate(Rate);
  CheckPeriod(Period,NPeriods,'InterestPayment');
  if ((PaymentTime=ptStartOfPeriod) and (Period=1)) or (Rate=0) then
    Exit(0);
  LAll:=GrowthMinusOne(Rate,NPeriods,LGrowth);
  LBefore:=GrowthMinusOne(Rate,Period-1,LGrowthBefore);
  LAfter:=GrowthMinusOne(Rate,NPeriods-Period+1,LGrowthAfter);
  LBalance:=(APresentValue*LGrowthBefore*LAfter-AFutureValue*LBefore)/LAll;
  Result:=-LBalance*Rate;
  if PaymentTime=ptStartOfPeriod then
    Result:=Result/(1+Rate);
end;

{ the principal part of payment Period, Excel's PPMT: Payment - InterestPayment, which cancels when the payment is
  nearly all interest; the difference in closed form is -r*(PV+FV)*q^(Period-1) / (q^n - 1), one period less for
  payments at the start (the first of those is all principal: the payment) }
function PeriodPayment(const Rate: Float; Period, NPeriods: Integer;
  const APresentValue, AFutureValue: Float; PaymentTime: TPaymentTime): Float;
var
  LGrowth, LGrowthBefore, LAll: Float;
begin
  CheckRate(Rate);
  CheckPeriod(Period,NPeriods,'PeriodPayment');
  if (Rate=0) or ((PaymentTime=ptStartOfPeriod) and (Period=1)) then
    Exit(Payment(Rate,NPeriods,APresentValue,AFutureValue,PaymentTime));
  LAll:=GrowthMinusOne(Rate,NPeriods,LGrowth);
  if PaymentTime=ptStartOfPeriod then
    GrowthMinusOne(Rate,Period-2,LGrowthBefore)
  else
    GrowthMinusOne(Rate,Period-1,LGrowthBefore);
  Result:=-Rate*(APresentValue+AFutureValue)*LGrowthBefore/LAll;
end;

procedure SetMathCodePath(APath: TMathCodePath);
begin
  HasFma:=(APath=mcpBest) and FMASupport;
end;

function GetMathCodePath: TMathCodePath;
begin
  if HasFma or not FMASupport then
    Result:=mcpBest
  else
    Result:=mcpBaseline;
end;

initialization
  HasFma:=FMASupport;

end.
