/// <summary>
///   Human-friendly formatter: byte sizes (1.5 KB), durations (1d 1h 1m 1s), thousands separators (1,234,567),
///     relative time ('3분 전'/'어제', in Korean). Not in the RTL.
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
  ///   .NET-style composite format error (such as an index out of range).
  /// </summary>
  EFormatSpecError = class(Exception);

  /// <summary>
  ///   Human-friendly formatting utilities (class methods only). Provides byte sizes, durations, thousands grouping,
  ///     relative time and .NET String.Format-style composite formatting. The single entry point for display formats
  ///     the RTL lacks.
  /// </summary>
  TFormat = class
  public
    /// <summary>
    ///   .NET <c>String.Format</c>-style composite formatting. Makes a string with placeholders
    ///     <c>{index[,align][:spec]}</c> replaced by argument values.
    /// </summary>
    /// <param name="AFormat">
    ///   Composite format string.
    ///     <list type="bullet">
    ///       <item><term>Index</term> <c>{0} {1}</c> … zero-based, reusable. Invalid index notation is output literally.</item>
    ///       <item><term>Literal braces</term> <c>{{</c> → <c>{</c>, <c>}}</c> → <c>}</c>.</item>
    ///       <item><term>Alignment</term> <c>{0,10}</c> right-aligned (width 10), <c>{0,-10}</c> left-aligned.
    ///         Longer than the width stays as is.</item>
    ///       <item><term>Number format (spec)</term> <c>N[n]</c> (thousands) <c>F[n]</c> (fixed) <c>C[n]</c> (currency)
    ///         <c>P[n]</c> (percent) <c>E[n]</c> (exponent) <c>D[n]</c> (integer, zero-padded) <c>X[n]</c>/<c>x[n]</c>
    ///         (hex upper/lowercase) <c>G</c> (general), or a custom pattern (<c>#,##0.00</c>). Default digits if n is
    ///         omitted.</item>
    ///       <item><term>Date format (spec)</term> Applied if the argument is Double/TDateTime and the spec is a date
    ///         pattern: <c>yyyy MM dd HH mm ss tt fff</c> (e.g. <c>{0:yyyy-MM-dd HH:mm:ss}</c>).</item>
    ///     </list>
    /// </param>
    /// <param name="AArgs">
    ///   Array of arguments to substitute (<c>array of const</c>), matched in index order.
    ///     Supports Integer/Int64/Double/Currency/string/Boolean/TDateTime and so on.
    /// </param>
    /// <returns>
    ///   The string with substitutions done.
    /// </returns>
    /// <exception cref="EFormatSpecError">An index is outside the argument range (0..High(AArgs)).</exception>
    /// <remarks>
    ///   Numbers, currency and dates follow the system locale (like .NET CurrentCulture).
    ///     Date tokens are converted from .NET notation to Delphi <c>FormatDateTime</c> (case meaning is reflected):
    ///     <c>MM</c> → month, <c>mm</c> → minute, <c>HH</c> → 24-hour, <c>fff</c> → milliseconds, <c>tt</c> → AM/PM.
    ///     <para>⚠️ In <c>array of const</c>, Double and TDateTime are the same type (vtExtended) and cannot be told
    ///     apart. So a value is read as a date only when the spec is a date pattern (standard numeric specifiers are
    ///     always numbers).</para>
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
    ///   Converts a byte size to a human-friendly unit string (e.g. 1536 → '1.5 KB').
    /// </summary>
    /// <param name="AValue">
    ///   Number of bytes (may be negative).
    /// </param>
    /// <param name="ABinary">
    ///   If True, base 1024 (KB=1024); if False, base 1000 (KB=1000).
    /// </param>
    /// <returns>
    ///   String with a unit (B/KB/MB/GB/TB/PB). The fraction is omitted if the value is whole.
    /// </returns>
    /// <remarks>
    ///   The one decimal place (<c>%.1f</c>) is locale independent (<c>TFormatSettings.Invariant</c>, uses '.').
    /// </remarks>
    class function Bytes(AValue: Int64; ABinary: Boolean = True): string; static;

    /// <summary>
    ///   Converts a duration in milliseconds to a human-friendly string (e.g. 90061000 → '1d 1h 1m 1s').
    /// </summary>
    /// <param name="AMs">
    ///   Duration (milliseconds).
    /// </param>
    /// <returns>
    ///   'Nms' below 1000ms, otherwise a combination of days/hours/minutes/seconds (leading units of 0 are omitted).
    ///   0 → '0ms'.
    /// </returns>
    class function Duration(AMs: Int64): string; static;

    /// <summary>
    ///   Inserts thousands separators into an integer (e.g. 1234567 → '1,234,567').
    /// </summary>
    /// <param name="AValue">
    ///   Integer (may be negative).
    /// </param>
    /// <returns>
    ///   String with ',' inserted every 3 digits.
    /// </returns>
    class function ThousandsSep(AValue: Int64): string; static;

    /// <summary>
    ///   Expresses a time relative to a reference time, in Korean (e.g. '3분 전', '어제', '2시간 후').
    /// </summary>
    /// <param name="AWhen">
    ///   Time to express.
    /// </param>
    /// <param name="ANow">
    ///   Reference time. If 0, <c>Now</c> is used.
    /// </param>
    /// <returns>
    ///   The past is '~ 전' and the future '~ 후'. Special expressions: '지금', '잠시 후', '어제', '내일'.
    ///     The unit is the single most suitable of seconds/minutes/hours/days/weeks/months/years.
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
          // 주의: Currency 를 거치지 않는다 — 넷째 자리에서 한 번 더 반올림되어 1.00495 가 1.01 이 된다.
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
  RegisterLangStrings('System.Format', FormatResStrings);

finalization
  UnregisterLangStrings(FormatResStrings);

end.
