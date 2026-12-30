(*****************************************************************************
MIT License

Copyright (c) 2025 Tommi Prami

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*****************************************************************************)

// 원본: https://github.com/TommiPrami/Delphi.EnumHelper (Source/Delphi.EnumHelper.pas, 2026-10-02 기준) {lint:keep}
//   원본과 다른 점 — 이름(TEnumHelper → TEnumHelper), 출력 인자는 out, 오타(AIntegrValue) 정정.
//   동작은 원본과 같다.
unit System.EnumHelper;

interface

{$UNDEF ENUM_ASSERTS}

{$IFDEF DEBUG}
  {$IFOPT C+}
    {$DEFINE ENUM_ASSERTS}
  {$ENDIF}
{$ENDIF}

{$REGION 'uses'}
uses
  System.TypInfo;
{$ENDREGION}

resourcestring
  SEnumHelperNoRtti = 'RTTI 가 없는 타입입니다 — 값을 정해 준 열거형은 지원하지 않습니다.';
  SEnumHelperSetOfEnumOnly = '열거형의 집합만 지원합니다.';
  SEnumHelperBadOrdinalFmt = '%d 은(는) %s 의 올바른 서수가 아닙니다.';
  SEnumHelperBadValueFmt = '"%s" 은(는) %s 의 올바른 값이 아닙니다.';

type
  /// <summary>열거형·집합형을 제네릭으로 다루는 도우미 — 이름↔값, 개수·범위, 다음/이전 값, 집합↔문자열.</summary>
  /// <remarks>
  ///   쓰는 예: <c>TEnumHelper.EnumToString(Align)</c>, <c>TEnumHelper.Count&lt;TAlign&gt;</c>,
  ///   <c>TEnumHelper.Names&lt;TAlignment&gt;(True)</c>,
  ///   <c>TEnumHelper.StringToSet&lt;TFontStyles&gt;('fsBold,fsItalic')</c>.
  ///   주의: 값을 정해 준 열거형(<c>(eA = -1, eB = 5)</c>)은 RTTI 가 없어 지원하지 않는다 — <c>ENotSupportedException</c>.
  ///   이름을 받는 곳은 모두 등록된 별칭도 받는다(<c>csDropDownList</c> = <c>cbsDropDownList</c>,
  ///   <see cref="RegisterAlias"/>). 값 → 이름은 언제나 선언된 이름이다.
  ///   주의: 한 열거형의 문자열 변환만 필요하면 이 클래스 대신 그 타입의 <c>record helper</c> 로 <c>ToString</c> 을 둔다(전역 규칙).
  /// </remarks>
  TEnumHelper = class sealed
  strict private
    class procedure CheckEnumType<T>; static;
    class procedure CheckHasTypeInfo<T>; static;
    class procedure CheckSetType<TSet>; static;
    class function  EnumTypeData<T>: PTypeData; static;
    class function  FromOrdinal<T>(const AOrdinal: Integer): T; static;
    class function  OrdinalOf<T>(const AEnumValue: T): Integer; static;
    class function  StripLowercasePrefix(const AName: string): string; static;
    class function  TryNameToOrdinal<T>(const AEnumString: string; const AAllowStrippedName: Boolean;
      out AOrdinal: Integer): Boolean; static;
    class function  TrySetElementsValid<TSet>(const ASetString: string): Boolean; static;
  public
    /// <summary>열거형 값의 개수.</summary>
    class function  Count<T>: Integer; static;
    /// <summary>열거형 값의 서수.</summary>
    class function  EnumToInt<T>(const AEnumValue: T): Integer; static;
    /// <summary>열거형 값의 이름.</summary>
    /// <param name="AEnumValue">값.</param>
    /// <param name="AStripLowercasePrefix">True 면 앞의 소문자 접두어를 뗀다(<c>alClient</c> → <c>Client</c>).</param>
    /// <returns>이름.</returns>
    class function  EnumToString<T>(const AEnumValue: T; const AStripLowercasePrefix: Boolean = False): string; static;
    /// <summary>열거형의 마지막 값.</summary>
    class function  High<T>: T; overload; static;
    /// <summary>열거형의 마지막 값 — 값으로 타입을 추론하는 판.</summary>
    class function  High<T>(const AEnumValue: T): T; overload; static;
    /// <summary>열거형의 마지막 서수.</summary>
    class function  HighAsInteger<T>: Integer; overload; static;
    /// <summary>열거형의 마지막 서수 — 값으로 타입을 추론하는 판.</summary>
    class function  HighAsInteger<T>(const AEnumValue: T): Integer; overload; static;
    /// <summary>서수 → 선언된 이름 — 타입을 실행 중에 아는 판. 범위 밖이면 빈 글.</summary>
    class function  OrdinalToString(AType: PTypeInfo; const AOrdinal: Integer): string; static;
    /// <summary>정수가 그 열거형의 서수 범위 안인가.</summary>
    class function  IntegerInRange<T>(const AIntegerValue: Integer): Boolean; overload; static;
    /// <summary>정수가 그 열거형의 서수 범위 안인가 — 값으로 타입을 추론하는 판.</summary>
    class function  IntegerInRange<T>(const AEnumValue: T; const AIntegerValue: Integer): Boolean; overload; static;
    /// <summary>서수 → 열거형 값.</summary>
    /// <exception cref="EArgumentOutOfRangeException">범위 밖이면.</exception>
    class function  IntegerToEnum<T>(const AIntegerValue: Integer): T; static;
    /// <summary>변수의 서수가 타입 범위 안인가 — 검사 없이 정수에서 캐스트한 값을 거를 때.</summary>
    class function  IsValid<T>(const AEnumValue: T): Boolean; static;
    /// <summary>열거형의 첫 값.</summary>
    class function  Low<T>: T; overload; static;
    /// <summary>열거형의 첫 값 — 값으로 타입을 추론하는 판.</summary>
    class function  Low<T>(const AEnumValue: T): T; overload; static;
    /// <summary>열거형의 첫 서수.</summary>
    class function  LowAsInteger<T>: Integer; overload; static;
    /// <summary>열거형의 첫 서수 — 값으로 타입을 추론하는 판.</summary>
    class function  LowAsInteger<T>(const AEnumValue: T): Integer; overload; static;
    /// <summary>모든 값의 이름(차례대로).</summary>
    /// <param name="AStripLowercasePrefix">True 면 앞의 소문자 접두어를 뗀다.</param>
    class function  Names<T>(const AStripLowercasePrefix: Boolean = False): TArray<string>; static;
    /// <summary>다음 값. 마지막에서 멈추고, 범위 밖 값은 첫·마지막 사이로 자른다.</summary>
    class function  NextValue<T>(const AEnumValue: T): T; static;
    /// <summary>다음 값. 마지막 다음은 처음(범위 밖 값도 처음부터).</summary>
    class function  NextValueWrap<T>(const AEnumValue: T): T; static;
    /// <summary>이전 값. 처음에서 멈추고, 범위 밖 값은 첫·마지막 사이로 자른다.</summary>
    class function  PreviousValue<T>(const AEnumValue: T): T; static;
    /// <summary>이전 값. 처음 이전은 마지막(범위 밖 값도 마지막부터).</summary>
    class function  PreviousValueWrap<T>(const AEnumValue: T): T; static;
    /// <summary>집합 → 문자열(<c>fsBold,fsItalic</c>, 괄호를 원하면 <c>[fsBold,fsItalic]</c>).</summary>
    /// <param name="ASet">열거형의 집합.</param>
    /// <param name="ABrackets">True 면 대괄호로 감싼다.</param>
    /// <exception cref="ENotSupportedException">열거형의 집합이 아니거나 원소 타입에 RTTI 가 없으면.</exception>
    class function  SetToString<TSet>(const ASet: TSet; const ABrackets: Boolean = False): string; static;
    /// <summary>이름 → 값. 알 수 없으면 기본값.</summary>
    /// <param name="AEnumString">이름이나 별칭(대소문자 무시).</param>
    /// <param name="ADefault">실패 시 돌려줄 값.</param>
    /// <param name="AAllowStrippedName">True 면 접두어를 뗀 이름도 받는다(맞는 값이 정확히 하나일 때만).</param>
    class function  StringToEnumDef<T>(const AEnumString: string; const ADefault: T;
      const AAllowStrippedName: Boolean = False): T; static;
    /// <summary>문자열 → 집합(괄호 있어도 없어도, <c>''</c>·<c>[]</c> 는 빈 집합).</summary>
    /// <exception cref="EArgumentException">원소 이름이 그 타입의 값이 아니면.</exception>
    class function  StringToSet<TSet>(const ASetString: string): TSet; static;
    /// <summary>서수 → 값. 범위 밖이면 False 이고 <paramref name="AEnumValue"/> 는 첫 값.</summary>
    class function  TryIntegerToEnum<T>(const AIntegerValue: Integer; out AEnumValue: T): Boolean; static;
    /// <summary>이름 → 값. 실패하면 False 이고 <paramref name="AEnumValue"/> 는 첫 값.</summary>
    /// <remarks>실패 값이 <c>Default(T)</c> 가 아니라 첫 값인 까닭 — 0 에서 시작하지 않는 부분 범위 타입에서
    ///   <c>Default(T)</c> 는 유효한 값이 아니다.</remarks>
    class function  TryStringToEnum<T>(const AEnumString: string; out AEnumValue: T;
      const AAllowStrippedName: Boolean = False): Boolean; static;
    /// <summary>문자열 → 집합. 실패하면 False 이고 <paramref name="ASet"/> 는 빈 집합.</summary>
    class function  TryStringToSet<TSet>(const ASetString: string; out ASet: TSet): Boolean; static;
    /// <summary>이름이나 별칭 → 서수 — 타입을 실행 중에 아는 판. 대소문자를 가리지 않고, 모르면 False 이고 -1.</summary>
    /// <param name="AType">열거형의 타입 정보. 열거형이 아니면 False.</param>
    class function  TryStringToOrdinal(AType: PTypeInfo; const AEnumString: string; out AOrdinal: Integer): Boolean; static;
    /// <summary>모든 값(차례대로) — <c>for LAlign in TEnumHelper.Values&lt;TAlign&gt; do</c>.</summary>
    class function  Values<T>: TArray<T>; static;
    /// <summary>값의 다른 이름을 등록한다 — <c>TEnumHelper.RegisterAlias&lt;TComboStyle&gt;('csDropDownList', csDropDownList)</c>.</summary>
    /// <remarks>
    ///   별칭 상수를 선언한 유닛의 initialization 에서 부르고 finalization 에서 <see cref="UnregisterAlias"/> 로 뺀다.
    ///   여럿을 한 번에 넣을 때는 <c>System.TypInfo.RegisterEnumAliases</c>.
    /// </remarks>
    /// <exception cref="EArgumentException">같은 별칭이 그 타입의 다른 값에 이미 있으면.</exception>
    class procedure RegisterAlias<T>(const AAlias: string; const AEnumValue: T); static;
    /// <summary>이름 → 값.</summary>
    /// <exception cref="EArgumentException">그 타입의 값 이름이 아니면 — 이때 <paramref name="AEnumValue"/> 는 그대로다.</exception>
    class procedure StringToEnum<T>(const AEnumString: string; var AEnumValue: T;
      const AAllowStrippedName: Boolean = False); static;
    /// <summary><see cref="RegisterAlias"/> 로 넣은 별칭을 뺀다.</summary>
    class procedure UnregisterAlias<T>(const AAlias: string; const AEnumValue: T); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.Math,
  System.SysUtils,
  System.Lang;
{$ENDREGION}

// 값을 정해 준 열거형((eFirst = -1, eSecond = 5))은 RTTI 가 없어 TypeInfo(T) 가 nil 이다 — 이름도 범위도,
//   서수의 부호조차 알 수 없다.
class procedure TEnumHelper.CheckHasTypeInfo<T>;
begin
  if not Assigned(TypeInfo(T)) then
  begin
    raise ENotSupportedException.Create(SRes(@SEnumHelperNoRtti));
  end;
end;

class procedure TEnumHelper.CheckEnumType<T>;
begin
  CheckHasTypeInfo<T>;

{$IFDEF ENUM_ASSERTS}
  Assert(PTypeInfo(TypeInfo(T))^.Kind = tkEnumeration, '열거형만 지원한다');
{$ENDIF}
end;

class procedure TEnumHelper.CheckSetType<TSet>;
begin
  CheckHasTypeInfo<TSet>;

{$IFDEF ENUM_ASSERTS}
  Assert(PTypeInfo(TypeInfo(TSet))^.Kind = tkSet, '집합형만 지원한다');
{$ENDIF}

  // RTTI 없는 열거형의 집합은 집합 자체의 정보는 있지만 원소의 정보가 없다.
  { Delphi's CompType is a PPTypeInfo, FPC's a PTypeInfo }
  var LCompTypeValue: PTypeInfo := GetTypeData(TypeInfo(TSet))^.CompType;
  var LCompType: PPTypeInfo := @LCompTypeValue;

  if not Assigned(LCompType) or not Assigned(LCompType^) then
  begin
    raise ENotSupportedException.Create(SRes(@SEnumHelperNoRtti));
  end;

  if LCompType^^.Kind <> tkEnumeration then
  begin
    raise ENotSupportedException.Create(SRes(@SEnumHelperSetOfEnumOnly));
  end;
end;

class function TEnumHelper.Count<T>: Integer;
begin
  CheckEnumType<T>;

  Result := EnumTypeData<T>.MaxValue - EnumTypeData<T>.MinValue + 1;
end;

class function TEnumHelper.EnumToInt<T>(const AEnumValue: T): Integer;
begin
  CheckEnumType<T>;

  Result := OrdinalOf<T>(AEnumValue);
end;

class function TEnumHelper.EnumToString<T>(const AEnumValue: T; const AStripLowercasePrefix: Boolean): string;
begin
  CheckEnumType<T>;

  Result := GetEnumName(TypeInfo(T), OrdinalOf<T>(AEnumValue));

  if AStripLowercasePrefix then
  begin
    Result := StripLowercasePrefix(Result);
  end;
end;

class function TEnumHelper.EnumTypeData<T>: PTypeData;
begin
  Result := GetTypeData(TypeInfo(T));
end;

// RTTI 가 있는 열거형은 음수가 없다 — 저장된 1·2·4 바이트를 0 으로 늘리면 그대로 서수다.
class function TEnumHelper.FromOrdinal<T>(const AOrdinal: Integer): T;
begin
  Move(AOrdinal, Result, SizeOf(T));
end;

class function TEnumHelper.High<T>: T;
begin
  CheckEnumType<T>;

  Result := FromOrdinal<T>(EnumTypeData<T>.MaxValue);
end;

class function TEnumHelper.High<T>(const AEnumValue: T): T;
begin
  Result := High<T>;
end;

class function TEnumHelper.HighAsInteger<T>: Integer;
begin
  CheckEnumType<T>;

  Result := EnumTypeData<T>.MaxValue;
end;

class function TEnumHelper.HighAsInteger<T>(const AEnumValue: T): Integer;
begin
  Result := HighAsInteger<T>;
end;

class function TEnumHelper.IntegerInRange<T>(const AIntegerValue: Integer): Boolean;
begin
  CheckEnumType<T>;

  Result := InRange(AIntegerValue, EnumTypeData<T>.MinValue, EnumTypeData<T>.MaxValue);
end;

class function TEnumHelper.IntegerInRange<T>(const AEnumValue: T; const AIntegerValue: Integer): Boolean;
begin
  Result := IntegerInRange<T>(AIntegerValue);
end;

class function TEnumHelper.IntegerToEnum<T>(const AIntegerValue: Integer): T;
begin
  if not TryIntegerToEnum<T>(AIntegerValue, Result) then
  begin
    raise EArgumentOutOfRangeException.Create(SRes(@SEnumHelperBadOrdinalFmt,
      [AIntegerValue, GetTypeName(TypeInfo(T))]));
  end;
end;

class function TEnumHelper.IsValid<T>(const AEnumValue: T): Boolean;
begin
  Result := IntegerInRange<T>(OrdinalOf<T>(AEnumValue));
end;

class function TEnumHelper.Low<T>: T;
begin
  CheckEnumType<T>;

  Result := FromOrdinal<T>(EnumTypeData<T>.MinValue);
end;

class function TEnumHelper.Low<T>(const AEnumValue: T): T;
begin
  Result := Low<T>;
end;

class function TEnumHelper.LowAsInteger<T>: Integer;
begin
  CheckEnumType<T>;

  Result := EnumTypeData<T>.MinValue;
end;

class function TEnumHelper.LowAsInteger<T>(const AEnumValue: T): Integer;
begin
  Result := LowAsInteger<T>;
end;

class function TEnumHelper.Names<T>(const AStripLowercasePrefix: Boolean): TArray<string>;
begin
  CheckEnumType<T>;

  var LMinValue := EnumTypeData<T>.MinValue;
  SetLength(Result, Count<T>);

  for var I := 0 to System.High(Result) do
  begin
    Result[I] := GetEnumName(TypeInfo(T), LMinValue + I);

    if AStripLowercasePrefix then
    begin
      Result[I] := StripLowercasePrefix(Result[I]);
    end;

  end;
end;

class function TEnumHelper.NextValue<T>(const AEnumValue: T): T;
begin
  CheckEnumType<T>;

  Result := FromOrdinal<T>(EnsureRange(OrdinalOf<T>(AEnumValue) + 1, EnumTypeData<T>.MinValue,
    EnumTypeData<T>.MaxValue));
end;

class function TEnumHelper.NextValueWrap<T>(const AEnumValue: T): T;
begin
  CheckEnumType<T>;

  var LOrdinal := OrdinalOf<T>(AEnumValue);

  { the bounds in locals: FPC reads "X < F<T>.Y" as a specialization of X }
  var LMin := EnumTypeData<T>.MinValue;
  var LMax := EnumTypeData<T>.MaxValue;
  if (LOrdinal < LMin) or (LOrdinal >= LMax) then
  begin
    Result := FromOrdinal<T>(EnumTypeData<T>.MinValue);
  end
  else
  begin
    Result := FromOrdinal<T>(LOrdinal + 1);
  end;
end;

class function TEnumHelper.OrdinalOf<T>(const AEnumValue: T): Integer;
begin
  Result := 0;
  Move(AEnumValue, Result, SizeOf(AEnumValue));
end;

class function TEnumHelper.OrdinalToString(AType: PTypeInfo; const AOrdinal: Integer): string;
begin
  Result := '';
  if not Assigned(AType) or not (AType^.Kind in [tkEnumeration, tkBool]) then
  begin
    Exit;
  end;

  if InRange(AOrdinal, GetTypeData(AType)^.MinValue, GetTypeData(AType)^.MaxValue) then
  begin
    Result := GetEnumName(AType, AOrdinal);
  end;
end;

class function TEnumHelper.PreviousValue<T>(const AEnumValue: T): T;
begin
  CheckEnumType<T>;

  Result := FromOrdinal<T>(EnsureRange(OrdinalOf<T>(AEnumValue) - 1, EnumTypeData<T>.MinValue,
    EnumTypeData<T>.MaxValue));
end;

class function TEnumHelper.PreviousValueWrap<T>(const AEnumValue: T): T;
begin
  CheckEnumType<T>;

  var LOrdinal := OrdinalOf<T>(AEnumValue);

  var LMin := EnumTypeData<T>.MinValue;
  var LMax := EnumTypeData<T>.MaxValue;
  if (LOrdinal <= LMin) or (LOrdinal > LMax) then
  begin
    Result := FromOrdinal<T>(EnumTypeData<T>.MaxValue);
  end
  else
  begin
    Result := FromOrdinal<T>(LOrdinal - 1);
  end;
end;

class procedure TEnumHelper.RegisterAlias<T>(const AAlias: string; const AEnumValue: T);
var
  LAlias: TEnumAlias;
begin
  CheckEnumType<T>;

  LAlias.Name := AAlias;
  LAlias.Value := OrdinalOf<T>(AEnumValue);
  RegisterEnumAliases(TypeInfo(T), [LAlias]);
end;

class function TEnumHelper.SetToString<TSet>(const ASet: TSet; const ABrackets: Boolean): string;
begin
  CheckSetType<TSet>;

  Result := System.TypInfo.SetToString(PTypeInfo(TypeInfo(TSet)), @ASet, ABrackets);
end;

class procedure TEnumHelper.StringToEnum<T>(const AEnumString: string; var AEnumValue: T;
  const AAllowStrippedName: Boolean);
var
  LOrdinal: Integer;
begin
  CheckEnumType<T>;

  if not TryNameToOrdinal<T>(AEnumString, AAllowStrippedName, LOrdinal) then
  begin
    raise EArgumentException.Create(SRes(@SEnumHelperBadValueFmt,
      [AEnumString, GetTypeName(TypeInfo(T))]));
  end;

  AEnumValue := FromOrdinal<T>(LOrdinal);
end;

class function TEnumHelper.StringToEnumDef<T>(const AEnumString: string; const ADefault: T;
  const AAllowStrippedName: Boolean): T;
begin
  if not TryStringToEnum<T>(AEnumString, Result, AAllowStrippedName) then
  begin
    Result := ADefault;
  end;
end;

class function TEnumHelper.StringToSet<TSet>(const ASetString: string): TSet;
begin
  if not TryStringToSet<TSet>(ASetString, Result) then
  begin
    raise EArgumentException.Create(SRes(@SEnumHelperBadValueFmt,
      [ASetString, GetTypeName(TypeInfo(TSet))]));
  end;
end;

class function TEnumHelper.StripLowercasePrefix(const AName: string): string;
begin
  Result := AName;
  var LIndex := 1;
  var LNameLength := Length(AName);

  while (LIndex <= LNameLength) and AName[LIndex].IsLower do
  begin
    Inc(LIndex);
  end;

  // 전부 소문자인 이름에는 뗄 접두어가 없다.
  if LIndex <= LNameLength then
  begin
    Result := Copy(AName, LIndex, LNameLength);
  end;
end;

class function TEnumHelper.TryIntegerToEnum<T>(const AIntegerValue: Integer; out AEnumValue: T): Boolean;
begin
  Result := IntegerInRange<T>(AIntegerValue);

  if Result then
  begin
    AEnumValue := FromOrdinal<T>(AIntegerValue);
  end
  else
  begin
    AEnumValue := Low<T>;
  end;
end;

// 전체 이름을 먼저 본다(GetEnumValue — 별칭도, 대소문자 무시). 접두어를 뗀 이름은 요청할 때만,
//   그리고 맞는 값이 정확히 하나일 때만 — (abFoo, cdFoo) 에서 "Foo" 는 모호하므로 받지 않는다.
class function TEnumHelper.TryNameToOrdinal<T>(const AEnumString: string; const AAllowStrippedName: Boolean;
  out AOrdinal: Integer): Boolean;
begin
  var LTypeData := EnumTypeData<T>;

  // GetEnumValue 는 모르는 이름에 -1 을, 부분 범위 타입에는 바탕 타입의 이름까지 돌려준다 — 범위로 거른다.
  AOrdinal := GetEnumValue(TypeInfo(T), AEnumString);
  Result := InRange(AOrdinal, LTypeData.MinValue, LTypeData.MaxValue);

  if Result or not AAllowStrippedName or AEnumString.IsEmpty then
  begin
    Exit;
  end;

  var LMatchCount := 0;

  for var LOrdinal := LTypeData.MinValue to LTypeData.MaxValue do
  begin
    if SameText(StripLowercasePrefix(GetEnumName(TypeInfo(T), LOrdinal)), AEnumString) then
    begin
      Inc(LMatchCount);
      AOrdinal := LOrdinal;
    end;

  end;

  Result := LMatchCount = 1;
end;

// System.TypInfo.StringToSet 은 모르는 이름에 EPropertyConvertError 를 내고 부분 범위 밖 이름도 받는다 —
//   원소를 하나씩 먼저 확인한다.
class function TEnumHelper.TrySetElementsValid<TSet>(const ASetString: string): Boolean;
begin
  var LCompType := GetTypeData(TypeInfo(TSet))^.CompType;
  var LCompTypeData := GetTypeData(LCompType);

  for var LElement in ASetString.Trim.Trim(['[', ']']).Split([',']) do
  begin
    if LElement.Trim.IsEmpty then
    begin
      Continue;
    end;

    var LOrdinal := GetEnumValue(LCompType, LElement.Trim);

    if not InRange(LOrdinal, LCompTypeData.MinValue, LCompTypeData.MaxValue) then
    begin
      Exit(False);
    end;

  end;

  Result := True;
end;

class function TEnumHelper.TryStringToEnum<T>(const AEnumString: string; out AEnumValue: T;
  const AAllowStrippedName: Boolean): Boolean;
var
  LOrdinal: Integer;
begin
  CheckEnumType<T>;

  Result := TryNameToOrdinal<T>(AEnumString, AAllowStrippedName, LOrdinal);

  if Result then
  begin
    AEnumValue := FromOrdinal<T>(LOrdinal);
  end
  else
  begin
    AEnumValue := Low<T>;
  end;
end;

class function TEnumHelper.TryStringToSet<TSet>(const ASetString: string; out ASet: TSet): Boolean;
begin
  CheckSetType<TSet>;

  FillChar(ASet, SizeOf(TSet), 0);
  Result := TrySetElementsValid<TSet>(ASetString);

  if Result then
  begin
    System.TypInfo.StringToSet(PTypeInfo(TypeInfo(TSet)), ASetString, @ASet);
  end;
end;

class function TEnumHelper.TryStringToOrdinal(AType: PTypeInfo; const AEnumString: string; out AOrdinal: Integer): Boolean;
begin
  AOrdinal := -1;
  if not Assigned(AType) or not (AType^.Kind in [tkEnumeration, tkBool]) then
  begin
    Exit(False);
  end;

  AOrdinal := GetEnumValue(AType, AEnumString);
  Result := InRange(AOrdinal, GetTypeData(AType)^.MinValue, GetTypeData(AType)^.MaxValue);

  if not Result then
  begin
    AOrdinal := -1;
  end;
end;

class procedure TEnumHelper.UnregisterAlias<T>(const AAlias: string; const AEnumValue: T);
var
  LAlias: TEnumAlias;
begin
  CheckEnumType<T>;

  LAlias.Name := AAlias;
  LAlias.Value := OrdinalOf<T>(AEnumValue);
  UnregisterEnumAliases(TypeInfo(T), [LAlias]);
end;

class function TEnumHelper.Values<T>: TArray<T>;
begin
  CheckEnumType<T>;

  var LMinValue := EnumTypeData<T>.MinValue;
  SetLength(Result, Count<T>);

  for var I := 0 to System.High(Result) do
  begin
    Result[I] := FromOrdinal<T>(LMinValue + I);
  end;
end;

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  EnumHelperResStrings: array[0..3] of TResStringItem;

initialization
  EnumHelperResStrings[0].Res := @SEnumHelperNoRtti; EnumHelperResStrings[0].Name := 'SEnumHelperNoRtti';
  EnumHelperResStrings[1].Res := @SEnumHelperSetOfEnumOnly; EnumHelperResStrings[1].Name := 'SEnumHelperSetOfEnumOnly';
  EnumHelperResStrings[2].Res := @SEnumHelperBadOrdinalFmt; EnumHelperResStrings[2].Name := 'SEnumHelperBadOrdinalFmt';
  EnumHelperResStrings[3].Res := @SEnumHelperBadValueFmt; EnumHelperResStrings[3].Name := 'SEnumHelperBadValueFmt';
  RegisterLangStrings('System.EnumHelper', EnumHelperResStrings);

finalization
  UnregisterLangStrings(EnumHelperResStrings);

end.
