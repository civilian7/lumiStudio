/// <summary>
///   Column value transform rules for Excel loading. 10 transforms.
///   trim/null_if_empty/currency_strip/date_ko/phone_kr/biznum_format/cast_int/cast_float/cast_date/regex_replace.
/// </summary>
unit Data.Excel.Transform;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.RegularExpressions;
{$ENDREGION}

type
  /// <summary>A set of transformers that change column values by rule during Excel loading.</summary>
  TExcelTransform = class
  public
    /// <summary>
    ///   Applies a single rule. An empty ARule returns the original.
    ///   Rule names: 'trim' | 'null_if_empty' | 'currency_strip' | 'date_ko' |
    ///           'phone_kr' | 'biznum_format' | 'cast_int' | 'cast_float' | 'cast_date'
    /// </summary>
    class function Apply(const AValue, ARule: string): string; static;

    { ---- individual transforms ---- }
    /// <summary>Removes leading and trailing spaces.</summary>
    class function Trim_(const AValue: string): string; static;
    /// <summary>Strips the currency symbol and thousands separators of an amount. "(1,234)" is -1234. With no digits
    /// it returns empty text; if stripping would make a different number (1,5), it returns the original.</summary>
    class function CurrencyStrip(const AValue: string): string; static;
    /// <summary>Turns a Korean date in the form "Y년 M월 D일" into "YYYY-MM-DD". Returns the original if year, month
/// and day are not valid.</summary>
    class function DateKo(const AValue: string): string; static;
    /// <summary>Keeps only digits (removes hyphens and spaces).</summary>
    class function PhoneKr(const AValue: string): string; static;
    /// <summary>Turns 10 digits into the "123-45-67890" form. Returns the original if there are not 10
/// digits.</summary>
    class function BizNumFormat(const AValue: string): string; static;
    /// <summary>Turns an amount into an integer string. Returns the original if it has a fraction (12.50) or cannot
/// be read as a number.</summary>
    class function CastInt(const AValue: string): string; static;
    /// <summary>Turns an amount into a real number (invariant format). Returns the original if it cannot be
/// read.</summary>
    class function CastFloat(const AValue: string): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Decimals;
{$ENDREGION}

{$REGION 'TExcelTransform'}
class function TExcelTransform.Trim_(const AValue: string): string;
begin
  Result := Trim(AValue);
end;

{ 금액이 적힌 글에서 수가 적힌 부분만 뺀다: 「₩1,234.50원」 → 1234.50, 「(1,234)」 → -1234.
  읽을 수 없으면(1,5 · 12-5 · 3층 12호) False — 글자를 지워 다른 수를 만들지 않는다. }
function AmountOf(const AText: string; out APlain: string; out AValue: TDecimal): Boolean;
begin
  APlain := '';
  var LText := AText.Trim;
  var LFirst := 0;
  var LLast := 0;
  for var I := 1 to Length(LText) do
  begin
    if CharInSet(LText[I], ['0'..'9']) then
    begin
      if LFirst = 0 then
      begin
        LFirst := if (I > 1) and (LText[I - 1] = '.') then I - 1 else I;
      end;

      LLast := I;
    end;
  end;

  if LFirst = 0 then
  begin
    Exit(False);
  end;

  var LBefore := Copy(LText, 1, LFirst - 1);
  var LAfter := Copy(LText, LLast + 1, MaxInt);
  { 끝의 부호와 세모(△)는 음수인지 증감인지 쓰는 곳마다 다르다 }
  if (Pos('-', LAfter) > 0) or (Pos('△', LText) > 0) or (Pos('▲', LText) > 0) then
  begin
    Exit(False);
  end;

  var LNegative := (Pos('-', LBefore) > 0) or ((Pos('(', LBefore) > 0) and (Pos(')', LAfter) > 0));
  var LNumber := Copy(LText, LFirst, LLast - LFirst + 1).Replace(' ', '');
  Result := TDecimal.TryParse(LNumber, AValue, TFormatSettings.Invariant);
  if Result then
  begin
    APlain := (if LNegative then '-' else '') + LNumber.Replace(',', '');
    Result := TDecimal.TryParse(APlain, AValue);
  end;
end;

class function TExcelTransform.CurrencyStrip(const AValue: string): string;
var
  LNumber: TDecimal;
begin
  if AmountOf(AValue, Result, LNumber) then
  begin
    Exit;
  end;

  { 숫자가 하나도 없는 글(-, N/A)은 빈 값이다 }
  Result := '';
  for var LChar in AValue do
  begin
    if CharInSet(LChar, ['0'..'9']) then
    begin
      Exit(AValue);
    end;
  end;
end;

class function TExcelTransform.DateKo(const AValue: string): string;
var
  Y, M, D: Integer;
  LMatch: TMatch;
begin
  Result := AValue;
  // "2026년 4월 29일" → "2026-04-29" {lint:keep}
  LMatch := TRegEx.Match(AValue, '(\d{4})\D+(\d{1,2})\D+(\d{1,2})');
  if LMatch.Success then
  begin
    Y := StrToIntDef(LMatch.Groups[1].Value, 0);
    M := StrToIntDef(LMatch.Groups[2].Value, 0);
    D := StrToIntDef(LMatch.Groups[3].Value, 0);
    if (Y > 1900) and (M >= 1) and (M <= 12) and (D >= 1) and (D <= 31) then
      Result := Format('%4d-%2.2d-%2.2d', [Y, M, D]);
  end;
end;

class function TExcelTransform.PhoneKr(const AValue: string): string;
var
  LLen: Integer;
  C: Char;
begin
  SetLength(Result, Length(AValue));
  LLen := 0;
  for C in AValue do
  begin
    if CharInSet(C, ['0'..'9']) then
    begin
      Inc(LLen);
      Result[LLen] := C;
    end;
  end;

  SetLength(Result, LLen);
end;

class function TExcelTransform.BizNumFormat(const AValue: string): string;
var
  LDigits: string;
  LLen: Integer;
  C: Char;
begin
  SetLength(LDigits, Length(AValue));
  LLen := 0;
  for C in AValue do
  begin
    if CharInSet(C, ['0'..'9']) then
    begin
      Inc(LLen);
      LDigits[LLen] := C;
    end;
  end;

  SetLength(LDigits, LLen);
  if LLen = 10 then
    Result := Copy(LDigits, 1, 3) + '-' + Copy(LDigits, 4, 2) + '-' + Copy(LDigits, 6, 5)
  else
    Result := AValue;
end;

class function TExcelTransform.CastInt(const AValue: string): string;
var
  LPlain: string;
  LNumber: TDecimal;
  LWhole: Int64;
begin
  Result := if AmountOf(AValue, LPlain, LNumber) and LNumber.TryToInt64(LWhole) then IntToStr(LWhole) else AValue;
end;

class function TExcelTransform.CastFloat(const AValue: string): string;
var
  LPlain: string;
  LNumber: TDecimal;
begin
  Result := if AmountOf(AValue, LPlain, LNumber) then FloatToStr(LNumber.ToDouble, TFormatSettings.Invariant) else AValue;
end;

class function TExcelTransform.Apply(const AValue, ARule: string): string;
var
  LRule, LParam: string;
  LBar: Integer;
begin
  Result := AValue;
  if ARule = '' then
  begin
    Exit;
  end;

  { 'rule|param' 형식 분리 }
  LBar := Pos('|', ARule);
  if LBar > 0 then
  begin
    LRule := Copy(ARule, 1, LBar - 1);
    LParam := Copy(ARule, LBar + 1, MaxInt);
  end
  else
  begin
    LRule := ARule;
    LParam := '';
  end;

  { default_if_null 은 빈 값일 때만 동작 — 가장 먼저 처리 }
  if LRule = 'default_if_null' then
  begin
    if Trim(AValue) = '' then
    begin
      Result := LParam;
    end
    else
    begin
      Result := AValue;
    end;

    Exit;
  end;

  if AValue = '' then
    Exit;

  if LRule = 'trim' then
    Result := Trim_(AValue)
  else
  if LRule = 'null_if_empty' then
  begin
    if Trim(AValue) = '' then
      Result := ''
    else
      Result := AValue;
  end
  else
  if LRule = 'currency_strip' then
    Result := CurrencyStrip(AValue)
  else
  if LRule = 'date_ko' then
    Result := DateKo(AValue)
  else
  if LRule = 'cast_date' then
    Result := DateKo(AValue)
  else
  if LRule = 'phone_kr' then
    Result := PhoneKr(AValue)
  else
  if LRule = 'biznum_format' then
    Result := BizNumFormat(AValue)
  else
  if LRule = 'cast_int' then
    Result := CastInt(AValue)
  else
  if LRule = 'cast_float' then
    Result := CastFloat(AValue)
  else
  if LRule = 'regex_replace' then
  begin
    { LParam = 'pattern|replacement' }
    var LP2 := Pos('|', LParam);
    if LP2 > 0 then
    begin
      try
        Result := TRegEx.Replace(AValue, Copy(LParam, 1, LP2 - 1), Copy(LParam, LP2 + 1, MaxInt));
      except
        Result := AValue;
      end;
    end;
  end;
end;

{$ENDREGION}

end.
