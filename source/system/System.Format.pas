/// <summary>
///   사람친화 포맷터 — 바이트 크기(1.5 KB), 기간(1d 1h 1m 1s), 천단위 구분(1,234,567),
///     상대시간(3분 전/어제, 한국어). RTL 엔 없음.
/// </summary>
unit System.Format;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SFormatStrIndexOutOfRange = 'Str: 인덱스 {%d} 가 인자 범위(0..%d)를 벗어남.';

type
  /// <summary>
  ///   .NET 스타일 합성 포맷 오류(인덱스 범위 초과 등).
  /// </summary>
  EFormatSpecError = class(Exception);

  /// <summary>
  ///   사람친화 포맷 유틸리티(클래스 메서드 전용). 바이트 크기·기간·천단위·상대시간 및
  ///     .NET String.Format 스타일 합성 포맷을 제공한다. RTL 에 없는 표시용 포맷의 단일 진입점.
  /// </summary>
  TFormat = class
  public
    /// <summary>
    ///   .NET <c>String.Format</c> 스타일 합성 포맷. 자리표시자 <c>{index[,align][:spec]}</c> 를
    ///     인자 값으로 치환한 문자열을 만든다.
    /// </summary>
    /// <param name="AFormat">
    ///   합성 포맷 문자열.
    ///     <list type="bullet">
    ///       <item><term>인덱스</term> <c>{0} {1}</c> … 0-기반, 재사용 가능. 잘못된 인덱스 표기는 리터럴로 출력.</item>
    ///       <item><term>리터럴 중괄호</term> <c>{{</c> → <c>{</c>, <c>}}</c> → <c>}</c>.</item>
    ///       <item><term>정렬</term> <c>{0,10}</c> 우측정렬(폭 10), <c>{0,-10}</c> 좌측정렬. 폭보다 길면 그대로.</item>
    ///       <item><term>숫자 서식(spec)</term> <c>N[n]</c>(천단위) <c>F[n]</c>(고정) <c>C[n]</c>(통화)
    ///         <c>P[n]</c>(백분율) <c>E[n]</c>(지수) <c>D[n]</c>(정수·0 채움) <c>X[n]</c>/<c>x[n]</c>(16진 대/소문자)
    ///         <c>G</c>(일반), 또는 커스텀 패턴(<c>#,##0.00</c>). n 생략 시 기본 자릿수.</item>
    ///       <item><term>날짜 서식(spec)</term> 인자가 Double/TDateTime 이고 spec 이 날짜 패턴이면 적용:
    ///         <c>yyyy MM dd HH mm ss tt fff</c> (예 <c>{0:yyyy-MM-dd HH:mm:ss}</c>).</item>
    ///     </list>
    /// </param>
    /// <param name="AArgs">
    ///   치환할 인자 배열(<c>array of const</c>). 인덱스 순서대로 대응.
    ///     Integer/Int64/Double/Currency/string/Boolean/TDateTime 등 지원.
    /// </param>
    /// <returns>
    ///   치환이 완료된 문자열.
    /// </returns>
    /// <exception cref="EFormatSpecError">인덱스가 인자 범위(0..High(AArgs))를 벗어난 경우.</exception>
    /// <remarks>
    ///   숫자·통화·날짜는 <b>시스템 로케일</b>을 따른다(.NET CurrentCulture 동작에 대응).
    ///     날짜 토큰은 .NET 표기를 Delphi <c>FormatDateTime</c> 으로 변환한다(대소문자 의미 반영):
    ///     <c>MM</c>→월, <c>mm</c>→분, <c>HH</c>→24시, <c>fff</c>→밀리초, <c>tt</c>→오전/오후.
    ///     <para>⚠️ <c>array of const</c> 에서는 Double 과 TDateTime 이 동일 타입(vtExtended)이라 구분되지 않는다.
    ///     따라서 spec 이 날짜 패턴일 때만 날짜로 해석한다(표준 숫자 지정자는 항상 숫자).</para>
    /// </remarks>
    /// <example>
    /// <code>
    /// TFormat.Str('{0} 잔액 {1:N0}원 ({2:P1})', ['홍길동', 1234567, 0.1234]); {lint:keep}
    /// // → '홍길동 잔액 1,234,567원 (12.3 %)'
    /// TFormat.Str('[{0,8:N2}] {1:yyyy-MM-dd}', [3.5, Now]);
    /// // → '[    3.50] 2026-05-26' {lint:keep}
    /// </code>
    /// </example>
    class function Str(const AFormat: string; const AArgs: array of const): string; static;

    /// <summary>
    ///   바이트 크기를 사람친화 단위 문자열로 변환한다(예 1536 → '1.5 KB').
    /// </summary>
    /// <param name="AValue">
    ///   바이트 수(음수 가능).
    /// </param>
    /// <param name="ABinary">
    ///   True 면 1024 기수(KB=1024), False 면 1000 기수(KB=1000).
    /// </param>
    /// <returns>
    ///   단위가 붙은 문자열(B/KB/MB/GB/TB/PB). 값이 정수로 떨어지면 소수부 생략.
    /// </returns>
    /// <remarks>
    ///   소수 한 자리(<c>%.1f</c>)는 로케일 무관(<c>TFormatSettings.Invariant</c>, '.' 사용).
    /// </remarks>
    class function Bytes(AValue: Int64; ABinary: Boolean = True): string; static;

    /// <summary>
    ///   밀리초 기간을 사람친화 문자열로 변환한다(예 90061000 → '1d 1h 1m 1s').
    /// </summary>
    /// <param name="AMs">
    ///   기간(밀리초).
    /// </param>
    /// <returns>
    ///   1000ms 미만은 'Nms', 그 이상은 일/시/분/초 조합(값이 0 인 상위 단위는 생략). 0 → '0ms'.
    /// </returns>
    class function Duration(AMs: Int64): string; static;

    /// <summary>
    ///   정수에 천단위 구분 기호를 넣는다(예 1234567 → '1,234,567').
    /// </summary>
    /// <param name="AValue">
    ///   대상 정수(음수 가능).
    /// </param>
    /// <returns>
    ///   3자리마다 ',' 가 삽입된 문자열.
    /// </returns>
    class function ThousandsSep(AValue: Int64): string; static;

    /// <summary>
    ///   기준 시각 대비 상대 시간을 한국어로 표현한다(예 '3분 전', '어제', '2시간 후').
    /// </summary>
    /// <param name="AWhen">
    ///   표현 대상 시각.
    /// </param>
    /// <param name="ANow">
    ///   기준 시각. 0 이면 <c>Now</c> 사용.
    /// </param>
    /// <returns>
    ///   과거는 '~ 전', 미래는 '~ 후'. 특수 표현: 지금/잠시 후/어제/내일.
    ///     단위는 초/분/시간/일/주/개월/년 중 가장 적절한 것 하나.
    /// </returns>
    class function RelativeTime(AWhen: TDateTime; ANow: TDateTime = 0): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Variants,
  System.Lang;
{$ENDREGION}

{$REGION '.NET 합성 포맷 헬퍼'}
/// <summary>
///   소수부 패턴 생성('.' + '0'×n). n&lt;=0 이면 빈 문자열.
/// </summary>
function DecPart(ADigits: Integer): string;
begin
  if ADigits > 0 then
    Result := '.' + StringOfChar('0', ADigits)
  else
    Result := '';
end;

/// <summary>
///   spec 이 날짜 패턴인지(표준 숫자 지정자가 아니고 날짜 문자/구분자 포함).
/// </summary>
function IsDateSpec(const ASpec: string): Boolean;
var
  C: Char;
begin
  if ASpec = '' then
    Exit(False);

  // 표준 숫자 지정자(N2, F0, X4 …)는 날짜 아님
  if (Length(ASpec) >= 1) and CharInSet(ASpec[1], ['N','n','F','f','C','c','P','p','E','e','G','g','D','d','X','x','R','r']) then
  begin
    var LRest := Copy(ASpec, 2, MaxInt);
    var LN: Integer;
    if (LRest = '') or TryStrToInt(LRest, LN) then
      Exit(False);
  end;

  Result := False;
  for C in ASpec do
    if CharInSet(C, ['y','M','d','H','h','m','s','f','t']) or (C = ':') or (C = '/') then
      Exit(True);
end;

/// <summary>
///   .NET 날짜 패턴 → Delphi FormatDateTime 패턴(대소문자 의미 반영).
/// </summary>
/// <remarks>
///   주의: 시와 소수초는 값을 받아 글자로 박는다 — FormatDateTime 은 패턴에 ampm 이 있으면 h·hh 를 모두 12시간으로,
///   없으면 모두 24시간으로 읽어 .NET 의 h(12시간)·H(24시간) 구분을 나타내지 못하고, 소수초는 zzz(세 자리) 하나뿐이다.
/// </remarks>
function NetDateToDelphi(const ANet: string; const AValue: TDateTime): string;
var
  LSb: TStringBuilder;
  I, N: Integer;
  LRun: Char;
  LCnt: Integer;
  LHour, LMin, LSec, LMSec: Word;

  procedure AppendNum(AValue, ADigits: Integer);
  begin
    var LText := IntToStr(AValue);
    if Length(LText) < ADigits then
      LText := StringOfChar('0', ADigits - Length(LText)) + LText;
    LSb.Append('"').Append(LText).Append('"');
  end;

  procedure Flush;
  begin
    if LCnt = 0 then
      Exit;

    case LRun of
      'y': LSb.Append(StringOfChar('y', LCnt));   // 연
      'M': LSb.Append(StringOfChar('m', LCnt));   // 월 → delphi m
      'd': LSb.Append(StringOfChar('d', LCnt));   // 일
      'H': AppendNum(LHour, Min(LCnt, 2));         // 시(24시간)
      'h':                                         // 시(12시간, 0 시는 12)
        begin
          var LH12 := LHour mod 12;
          if LH12 = 0 then
            LH12 := 12;
          AppendNum(LH12, Min(LCnt, 2));
        end;
      'm': LSb.Append(StringOfChar('n', LCnt));   // 분 → delphi n
      's': LSb.Append(StringOfChar('s', LCnt));   // 초
      'f':                                         // 소수초 — f 는 1/10, ff 는 1/100, fff 이상은 ms 뒤를 0 으로
        case LCnt of
          1: AppendNum(LMSec div 100, 1);
          2: AppendNum(LMSec div 10, 2);
        else
          begin
            AppendNum(LMSec, 3);
            if LCnt > 3 then
              LSb.Append('"').Append(StringOfChar('0', LCnt - 3)).Append('"');
          end;
        end;
      't': LSb.Append('ampm');                     // AM/PM
    else
      // 주의: 토큰이 아닌 글자는 따옴표로 감싼다 — FormatDateTime 은 지정자를 대소문자 없이 읽어, .NET 에서 글자인
      //   'T'(ISO 구분)가 짧은 시각으로, 'Z' 가 밀리초로 바뀌었다. 구분자(- : / 공백 등)는 그대로 둔다.
      if CharInSet(LRun, ['A'..'Z', 'a'..'z']) then
        LSb.Append('"').Append(StringOfChar(LRun, LCnt)).Append('"')
      else
        LSb.Append(StringOfChar(LRun, LCnt));
    end;
    LCnt := 0;
  end;

begin
  DecodeTime(AValue, LHour, LMin, LSec, LMSec);
  LSb := TStringBuilder.Create;
  try
    N := Length(ANet);
    LRun := #0;
    LCnt := 0;
    I := 1;
    while I <= N do
    begin
      // .NET 리터럴: '...'·"..." 은 그 안을, \x 는 다음 한 글자를 그대로 낸다.
      if CharInSet(ANet[I], ['''', '"']) then
      begin
        Flush;
        LRun := #0;
        var LQuote := ANet[I];
        var LEnd := I + 1;
        while (LEnd <= N) and (ANet[LEnd] <> LQuote) do
          Inc(LEnd);
        if LEnd > I + 1 then
          LSb.Append('"').Append(Copy(ANet, I + 1, LEnd - I - 1)).Append('"');
        I := LEnd + 1;
        Continue;
      end;

      if (ANet[I] = '\') and (I < N) then
      begin
        Flush;
        LRun := #0;
        LSb.Append('"').Append(ANet[I + 1]).Append('"');
        Inc(I, 2);
        Continue;
      end;

      if ANet[I] = LRun then
        Inc(LCnt)
      else
      begin
        Flush;
        LRun := ANet[I];
        LCnt := 1;
      end;
      Inc(I);
    end;
    Flush;
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

/// <summary>
///   실수에 .NET 숫자 spec(N/F/C/P/E/G) 또는 커스텀 패턴을 적용한다.
/// </summary>
function FmtNumber(const AValue: Double; const ASpec: string): string;
var
  LKind: Char;
  LDigits: Integer;
  LHasDigits: Boolean;
begin
  if ASpec = '' then
    Exit(FloatToStr(AValue));

  LKind := UpCase(ASpec[1]);
  LHasDigits := TryStrToInt(Copy(ASpec, 2, MaxInt), LDigits);

  if CharInSet(ASpec[1], ['N','n','F','f','C','c','P','p','E','e','G','g'])
     and ((Length(ASpec) = 1) or LHasDigits) then
  begin
    case LKind of
      'N': begin if not LHasDigits then LDigits := 2; Result := FormatFloat('#,##0' + DecPart(LDigits), AValue); end;
      'F': begin if not LHasDigits then LDigits := 2; Result := FormatFloat('0' + DecPart(LDigits), AValue); end;
      'C':
        begin
          if not LHasDigits then LDigits := 2;
          // 주의: Currency 범위(약 ±9.2e14)를 넘으면 FormatCurr 가 변환에서 EInvalidOp 를 낸다 — 그때는 FormatFloat 로.
          if Abs(AValue) < 9.0e14 then
            Result := FormatCurr('#,##0' + DecPart(LDigits), AValue)
          else
            Result := FormatFloat('#,##0' + DecPart(LDigits), AValue);
        end;
      'P': begin if not LHasDigits then LDigits := 2; Result := FormatFloat('#,##0' + DecPart(LDigits), AValue * 100) + ' %'; end;
      'E': begin if not LHasDigits then LDigits := 6; Result := FormatFloat('0' + DecPart(LDigits) + 'E+00', AValue); end;
    else
      Result := FloatToStr(AValue); // G
    end;
  end
  else
    Result := FormatFloat(ASpec, AValue); // 커스텀 패턴(#,##0.00 등)
end;

/// <summary>
///   정수의 N/F/C/P 를 Double 을 거치지 않고 만든다 — 2^53 을 넘는 Int64 의 끝자리가 뭉개지지 않는다.
/// </summary>
function FmtIntExact(const AValue: Int64; AKind: Char; ADigits: Integer): string;
begin
  var LMag: UInt64;
  if AValue < 0 then
    LMag := UInt64(0) - UInt64(AValue)
  else
    LMag := UInt64(AValue);

  var LInt := UIntToStr(LMag);
  // P 는 100 을 곱한 값 — 0 이 아니면 두 자리를 붙인다(UInt64 곱셈은 넘칠 수 있어 글자로 한다).
  if (AKind = 'P') and (LMag <> 0) then
    LInt := LInt + '00';

  if AKind <> 'F' then
  begin
    var I := Length(LInt) - 3;
    while I >= 1 do
    begin
      Insert(FormatSettings.ThousandSeparator, LInt, I + 1);
      Dec(I, 3);
    end;
  end;

  Result := LInt;
  if ADigits > 0 then
    Result := Result + FormatSettings.DecimalSeparator + StringOfChar('0', ADigits);
  if AValue < 0 then
    Result := '-' + Result;
  if AKind = 'P' then
    Result := Result + ' %';
end;

/// <summary>
///   정수에 .NET 정수 spec(D/X/x/N…) 또는 커스텀 패턴을 적용한다.
/// </summary>
function FmtInteger(const AValue: Int64; const ASpec: string; ABits: Integer = 64): string;
var
  LKind: Char;
  LDigits: Integer;
  LHasDigits: Boolean;
begin
  if ASpec = '' then
    Exit(IntToStr(AValue));

  LKind := UpCase(ASpec[1]);
  LHasDigits := TryStrToInt(Copy(ASpec, 2, MaxInt), LDigits);

  case LKind of
    'D':
      begin
        if not LHasDigits then
        begin
          LDigits := 0;
        end;

        // 주의: Abs(Low(Int64)) 는 넘친다 — 크기를 부호 없는 수로 구한다(ThousandsSep 과 같다).
        if AValue < 0 then
          Result := UIntToStr(UInt64(0) - UInt64(AValue))
        else
          Result := UIntToStr(UInt64(AValue));
        if Length(Result) < LDigits then
          Result := StringOfChar('0', LDigits - Length(Result)) + Result;
        if AValue < 0 then
          Result := '-' + Result;
      end;
    'X':
      begin
        if not LHasDigits then
        begin
          LDigits := 0;
        end;

        // 주의: 32비트 정수의 음수는 32비트 보수로 낸다(.NET 의 (-1).ToString("X") = FFFFFFFF). Int64 로 넓힌 채
        //   내면 16자리가 됐다.
        if (ABits = 32) and (AValue < 0) then
          Result := IntToHex(Cardinal(AValue), LDigits)
        else
          Result := IntToHex(AValue, LDigits);
        if ASpec[1] = 'x' then
          Result := LowerCase(Result);
      end;
    'N', 'C', 'P', 'F':
      if (Length(ASpec) = 1) or LHasDigits then
      begin
        if not LHasDigits then
          LDigits := 2;
        Result := FmtIntExact(AValue, LKind, Max(LDigits, 0));
      end
      else
        Result := FmtNumber(AValue, ASpec);
    'E':
      Result := FmtNumber(AValue, ASpec);
    'G':
      Result := IntToStr(AValue);
  else
    if (Pos('0', ASpec) > 0) or (Pos('#', ASpec) > 0) then
      Result := FormatFloat(ASpec, AValue)
    else
      Result := IntToStr(AValue);
  end;
end;

/// <summary>
///   TVarRec(array of const 원소) 하나를 spec 에 따라 문자열화(타입별 분기).
/// </summary>
function VarRecToStr(const V: TVarRec; const ASpec: string): string;
begin
  case V.VType of
    vtInteger:       Result := FmtInteger(V.VInteger, ASpec, 32);
    vtInt64:         Result := FmtInteger(V.VInt64^, ASpec);
    vtBoolean:       Result := BoolToStr(V.VBoolean, True);
    vtExtended:      if IsDateSpec(ASpec) then
                       Result := FormatDateTime(NetDateToDelphi(ASpec, V.VExtended^), V.VExtended^)
                     else
                       Result := FmtNumber(V.VExtended^, ASpec);
    vtCurrency:      Result := FmtNumber(V.VCurrency^, ASpec);
    vtString:        Result := string(V.VString^);
    vtAnsiString:    Result := string(AnsiString(V.VAnsiString));
    vtUnicodeString: Result := string(V.VUnicodeString);
    vtWideString:    Result := string(WideString(V.VWideString));
    vtChar:          Result := Char(Ord(V.VChar));  { by its ordinal value, as Delphi's Format }
    vtWideChar:      Result := V.VWideChar;
    vtPChar:         Result := string(AnsiString(V.VPChar));
    vtPWideChar:     Result := string(V.VPWideChar);
    vtVariant:       Result := VarToStr(V.VVariant^);
    vtObject:        if V.VObject <> nil then
    begin
      Result := V.VObject.ClassName;
    end
    else
    begin
      Result := '(nil)';
    end;

    vtClass:         if V.VClass <> nil then
    begin
      Result := V.VClass.ClassName;
    end
    else
    begin
      Result := '(nil)';
    end;

    vtPointer:       Result := Format('$%p', [V.VPointer]);
  else
    Result := '';
  end;
end;

/// <summary>
///   중괄호 내부('index[,align][:spec]')를 파싱해 해당 인자를 서식·정렬하여 렌더한다.
/// </summary>
function RenderPlaceholder(const AInner: string; const AArgs: array of const): string;
var
  LIdxPart: string;
  LAlignPart: string;
  LSpec: string;
  LColon: Integer;
  LComma: Integer;
  LIndex: Integer;
  LAlign: Integer;
  LWidth: Integer;
begin
  LSpec := '';
  LAlignPart := '';
  LColon := Pos(':', AInner);
  if LColon > 0 then
  begin
    LSpec := Copy(AInner, LColon + 1, MaxInt);
    LIdxPart := Copy(AInner, 1, LColon - 1);
  end
  else
    LIdxPart := AInner;

  LComma := Pos(',', LIdxPart);
  if LComma > 0 then
  begin
    LAlignPart := Copy(LIdxPart, LComma + 1, MaxInt);
    LIdxPart := Copy(LIdxPart, 1, LComma - 1);
  end;

  if not TryStrToInt(Trim(LIdxPart), LIndex) then
    Exit('{' + AInner + '}'); // 인덱스가 아니면 리터럴로 둠

  if (LIndex < 0) or (LIndex > High(AArgs)) then
    raise EFormatSpecError.Create(SRes(@SFormatStrIndexOutOfRange, [LIndex, High(AArgs)]));

  Result := VarRecToStr(AArgs[LIndex], Trim(LSpec));

  if (LAlignPart <> '') and TryStrToInt(Trim(LAlignPart), LAlign) then
  begin
    LWidth := System.Abs(LAlign);
    if Length(Result) < LWidth then
    begin
      if LAlign > 0 then
        Result := StringOfChar(' ', LWidth - Length(Result)) + Result
      else
        Result := Result + StringOfChar(' ', LWidth - Length(Result));
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TFormat'}
class function TFormat.Str(const AFormat: string; const AArgs: array of const): string;
var
  LSb: TStringBuilder;
  I: Integer;
  N: Integer;
  LClose: Integer;
begin
  LSb := TStringBuilder.Create(Length(AFormat) + 32);
  try
    I := 1;
    N := Length(AFormat);
    while I <= N do
    begin
      case AFormat[I] of
        '{':
          begin
            if (I < N) and (AFormat[I + 1] = '{') then
            begin
              LSb.Append('{');
              Inc(I, 2);
            end
            else
            begin
              LClose := I + 1;
              while (LClose <= N) and (AFormat[LClose] <> '}') do
                Inc(LClose);

              if LClose > N then
              begin
                LSb.Append('{'); // 짝 없는 '{' → 리터럴
                Inc(I);
              end
              else
              begin
                LSb.Append(RenderPlaceholder(Copy(AFormat, I + 1, LClose - I - 1), AArgs));
                I := LClose + 1;
              end;
            end;
          end;
        '}':
          begin
            if (I < N) and (AFormat[I + 1] = '}') then
            begin
              LSb.Append('}');
              Inc(I, 2);
            end
            else
            begin
              LSb.Append('}');
              Inc(I);
            end;
          end;
      else
        LSb.Append(AFormat[I]);
        Inc(I);
      end;
    end;
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

class function TFormat.Bytes(AValue: Int64; ABinary: Boolean): string;
const
  CUnits: array[0..5] of string = ('B', 'KB', 'MB', 'GB', 'TB', 'PB');
var
  LBase: Double;
  LVal: Double;
  LIdx: Integer;
  LNeg: Boolean;
begin
  LNeg := AValue < 0;
  // Double 로 절대값 계산 — System.Abs(Low(Int64)) 의 Int64 오버플로 방지.
  LVal := System.Abs(Double(AValue));
  if ABinary then
    LBase := 1024
  else
    LBase := 1000;
  LIdx := 0;
  while (LVal >= LBase) and (LIdx < High(CUnits)) do
  begin
    LVal := LVal / LBase;
    Inc(LIdx);
  end;
  if LIdx = 0 then
    Result := Format('%d %s', [Trunc(LVal), CUnits[0]])
  else
    Result := Format('%.1f %s', [LVal, CUnits[LIdx]], TFormatSettings.Invariant);
  Result := Result.Replace('.0 ', ' ');   // '1.0 MB' → '1 MB'
  if LNeg then
    Result := '-' + Result;
end;

class function TFormat.Duration(AMs: Int64): string;
var
  LNeg: Boolean;
  LMs: Int64;
  LSec: Int64;
  LD, LH, LM, LS: Int64;
begin
  LNeg := AMs < 0;
  // Low(Int64) 은 절대값이 Int64 범위를 벗어나므로 특수 처리(High(Int64)로 클램프, 1ms 오차는 무의미).
  if AMs = Low(Int64) then
    LMs := High(Int64)
  else
    LMs := System.Abs(AMs);

  if LMs < 1000 then
  begin
    Result := Format('%dms', [LMs]);
    if LNeg then
      Result := '-' + Result;
    Exit;
  end;
  LSec := LMs div 1000;
  LD := LSec div 86400; LSec := LSec mod 86400;
  LH := LSec div 3600;  LSec := LSec mod 3600;
  LM := LSec div 60;    LS := LSec mod 60;
  Result := '';
  if LD > 0 then
  begin
    Result := Result + Format('%dd ', [LD]);
  end;

  if LH > 0 then
  begin
    Result := Result + Format('%dh ', [LH]);
  end;

  if LM > 0 then
  begin
    Result := Result + Format('%dm ', [LM]);
  end;

  if LS > 0 then
  begin
    Result := Result + Format('%ds ', [LS]);
  end;

  Result := Trim(Result);
  if Result = '' then
    Result := '0s';
  if LNeg then
    Result := '-' + Result;
end;

class function TFormat.ThousandsSep(AValue: Int64): string;
var
  LS: string;
  LNeg: Boolean;
  I: Integer;
begin
  LNeg := AValue < 0;
  // 절대값을 UInt64 로 계산 — System.Abs(Low(Int64)) 오버플로 방지(Low 의 크기는 Int64 양수범위 초과).
  var LMag: UInt64;
  if AValue < 0 then
    LMag := UInt64(0) - UInt64(AValue)
  else
    LMag := UInt64(AValue);

  LS := UIntToStr(LMag);
  I := System.Length(LS) - 3;
  while I >= 1 do
  begin
    Insert(',', LS, I + 1);
    Dec(I, 3);
  end;
  if LNeg then
    LS := '-' + LS;
  Result := LS;
end;

class function TFormat.RelativeTime(AWhen: TDateTime; ANow: TDateTime): string;
var
  LNow: TDateTime;
  LDiffSec: Int64;
  LFuture: Boolean;
  LAbs: Int64;
  LSuffix: string;
  LMin, LHour, LDay: Int64;
begin
  if ANow = 0 then
    LNow := Now
  else
    LNow := ANow;
  LDiffSec := Round((LNow - AWhen) * 86400);   // 과거면 양수
  LFuture := LDiffSec < 0;
  LAbs := System.Abs(LDiffSec);
  { core 유틸 i18n 패턴: SLangDef(key, '한글기본값') — .lang 미로드/미등록 시 한글 기본값(현 동작),
    앱이 data/lang 에 time.* 키를 추가하면 자동 지역화. 하드 의존 없음. }
  if LFuture then
    LSuffix := SLangDef('time.future_suffix', '후')
  else
    LSuffix := SLangDef('time.past_suffix', '전');

  if LAbs < 10 then
  begin
    if LFuture then
      Exit(SLangDef('time.moment_future', '잠시 후'))
    else
      Exit(SLangDef('time.moment_past', '지금'));
  end;
  if LAbs < 60 then
    Exit(SLangDef('time.seconds', '%d초 %s', [LAbs, LSuffix]));
  LMin := LAbs div 60;
  if LMin < 60 then
    Exit(SLangDef('time.minutes', '%d분 %s', [LMin, LSuffix]));
  LHour := LAbs div 3600;
  if LHour < 24 then
    Exit(SLangDef('time.hours', '%d시간 %s', [LHour, LSuffix]));
  LDay := LAbs div 86400;
  if LDay = 1 then
  begin
    if LFuture then
      Exit(SLangDef('time.tomorrow', '내일'))
    else
      Exit(SLangDef('time.yesterday', '어제'));
  end;
  if LDay < 7 then
    Exit(SLangDef('time.days', '%d일 %s', [LDay, LSuffix]));
  if LDay < 30 then
    Exit(SLangDef('time.weeks', '%d주 %s', [LDay div 7, LSuffix]));
  if LDay < 365 then
    Exit(SLangDef('time.months', '%d개월 %s', [LDay div 30, LSuffix]));
  Result := SLangDef('time.years', '%d년 %s', [LDay div 365, LSuffix]);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  FormatResStrings: array[0..0] of TResStringItem;

initialization
  FormatResStrings[0].Res := @SFormatStrIndexOutOfRange; FormatResStrings[0].Name := 'SFormatStrIndexOutOfRange';
  SCRegisterResStrings('System.Format', FormatResStrings);

finalization
  SCUnregisterResStrings(FormatResStrings);

end.
