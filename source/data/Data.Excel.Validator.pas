/// <summary>
///   Data quality validation for Excel loading. 8 rules: email/phone_kr/biznum_kr/date_range/
///   not_null/regex/range/enum. Violating rows are isolated in the _quarantine table.
/// </summary>
unit Data.Excel.Validator;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.RegularExpressions,
  System.Json;
{$ENDREGION}

type
  /// <summary>Validation result of one rule. If <c>Valid</c> is False, <c>Reason</c> holds the reason for the
/// violation.</summary>
  TValidationResult = record
    Valid: Boolean;
    Reason: string;       { reason for the violation (in Korean) }
  end;

  /// <summary>Static validator that checks Excel cell values against rule JSON.</summary>
  TExcelValidator = class
  private
    class function ValidateOne(const AValue, ARule: string; const ARuleObj: TJsonObject): TValidationResult; static;
  public
    /// <summary>
    ///   Validates one cell value with rule JSON.
    ///   Rule JSON: {"kind":"email"} or {"kind":"regex","pattern":"^\\d+$"}, etc.
    ///   An empty string = passes (the NOT NULL rule is separate).
    /// </summary>
    class function Validate(const AValue, ARuleJson: string): TValidationResult; static;

    /// <summary>
    ///   Chain of several rules (JSON array) — valid only if all pass.
    /// </summary>
    class function ValidateChain(const AValue, ARulesJson: string): TValidationResult; static;

    { ---- individual validators ---- }
    /// <summary>Checks with a regular expression whether it is in email form.</summary>
    class function IsEmail(const AValue: string): Boolean; static;
    /// <summary>Treats it as a Korean phone number if, keeping only digits, there are 9 to 11 and it starts with
/// 0.</summary>
    class function IsKoreanPhone(const AValue: string): Boolean; static;
    /// <summary>Keeps only digits and, with 10 of them, checks that the business registration number checksum
/// matches.</summary>
    class function IsKoreanBizNum(const AValue: string): Boolean; static;
    /// <summary>Reads the value as a real number and checks it is within [AMin, AMax]. False if it is not a
/// number.</summary>
    class function IsInRange(const AValue: string; AMin, AMax: Double): Boolean; static;
    /// <summary>Checks whether it equals one of the items of AAllowed, ignoring case.</summary>
    class function IsInEnum(const AValue: string; const AAllowed: TArray<string>): Boolean; static;
    /// <summary>Checks whether it matches the APattern regular expression.</summary>
    /// <remarks>Warning: a wrong pattern gives False without an exception, so every value using that rule is
    /// caught as a violation.</remarks>
    class function MatchesRegex(const AValue, APattern: string): Boolean; static;
    /// <summary>Checks that the value reads as a date and is within the boundary dates. An empty boundary is
/// ignored.</summary>
    class function IsDateInRange(const AValue, AMinDate, AMaxDate: string): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils;
{$ENDREGION}

{$REGION 'TExcelValidator'}
class function TExcelValidator.IsEmail(const AValue: string): Boolean;
const
  CPattern = '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$';
begin
  Result := TRegEx.IsMatch(AValue, CPattern);
end;

class function TExcelValidator.IsKoreanPhone(const AValue: string): Boolean;
var
  LDigits: string;
  C: Char;
begin
  LDigits := '';
  for C in AValue do
    if CharInSet(C, ['0'..'9']) then
    begin
      LDigits := LDigits + C;
    end;

  Result := (Length(LDigits) >= 9) and (Length(LDigits) <= 11) and
            (LDigits.StartsWith('01') or LDigits.StartsWith('02') or
             LDigits.StartsWith('0'));
end;

class function TExcelValidator.IsKoreanBizNum(const AValue: string): Boolean;
var
  LDigits: string;
  C: Char;
  LSum, LCheck: Integer;
const
  CWeights: array[0..8] of Integer = (1, 3, 7, 1, 3, 7, 1, 3, 5);
begin
  LDigits := '';
  for C in AValue do
    if CharInSet(C, ['0'..'9']) then
    begin
      LDigits := LDigits + C;
    end;

  Result := False;
  if Length(LDigits) <> 10 then
  begin
    Exit;
  end;

  { 사업자등록번호 체크섬 알고리즘 }
  LSum := 0;
  for var I := 0 to 8 do
    LSum := LSum + StrToInt(LDigits[I+1]) * CWeights[I];
  LSum := LSum + (StrToInt(LDigits[9]) * 5) div 10;
  LCheck := (10 - (LSum mod 10)) mod 10;
  Result := LCheck = StrToInt(LDigits[10]);
end;

class function TExcelValidator.IsInRange(const AValue: string;
  AMin, AMax: Double): Boolean;
var
  LVal: Double;
begin
  Result := TryStrToFloat(AValue, LVal) and (LVal >= AMin) and (LVal <= AMax);
end;

class function TExcelValidator.IsInEnum(const AValue: string;
  const AAllowed: TArray<string>): Boolean;
var
  S: string;
begin
  for S in AAllowed do
    if SameText(S, AValue) then
    begin
      Exit(True);
    end;

  Result := False;
end;

class function TExcelValidator.MatchesRegex(const AValue, APattern: string): Boolean;
begin
  try
    Result := TRegEx.IsMatch(AValue, APattern);
  except
    Result := False;
  end;
end;

class function TExcelValidator.IsDateInRange(const AValue, AMinDate,
  AMaxDate: string): Boolean;
var
  LVal, LMin, LMax: TDateTime;
begin
  Result := False;
  if not TryStrToDateTime(AValue, LVal) then
  begin
    Exit;
  end;

  if (AMinDate <> '') and TryStrToDateTime(AMinDate, LMin) and (LVal < LMin) then
  begin
    Exit;
  end;

  if (AMaxDate <> '') and TryStrToDateTime(AMaxDate, LMax) and (LVal > LMax) then
  begin
    Exit;
  end;

  Result := True;
end;

class function TExcelValidator.ValidateOne(const AValue, ARule: string;
  const ARuleObj: TJsonObject): TValidationResult;
var
  LKind: string;
begin
  Result.Valid := True;
  Result.Reason := '';

  LKind := ARuleObj.S['kind'];

  if LKind = 'not_null' then
  begin
    if AValue = '' then
    begin
      Result.Valid := False;
      Result.Reason := 'NULL 불가';
    end;
    Exit;
  end;

  { 빈 값은 통과 (not_null 외 규칙은 빈 값 검사 안 함) }
  if AValue = '' then
  begin
    Exit;
  end;

  if LKind = 'email' then
  begin
    if not IsEmail(AValue) then
    begin
      Result.Valid := False;
      Result.Reason := '이메일 형식 오류';
    end;
  end
  else
  if LKind = 'phone_kr' then
  begin
    if not IsKoreanPhone(AValue) then
    begin
      Result.Valid := False;
      Result.Reason := '전화번호 형식 오류';
    end;
  end
  else
  if LKind = 'biznum_kr' then
  begin
    if not IsKoreanBizNum(AValue) then
    begin
      Result.Valid := False;
      Result.Reason := '사업자등록번호 형식/체크섬 오류';
    end;
  end
  else
  if LKind = 'regex' then
  begin
    if not MatchesRegex(AValue, ARuleObj.S['pattern']) then
    begin
      Result.Valid := False;
      Result.Reason := '정규식 불일치';
    end;
  end
  else
  if LKind = 'range' then
  begin
    var LMin: Double := -1.0e18;
    var LMax: Double := 1.0e18;
    if ARuleObj.Contains('min') then
    begin
      LMin := ARuleObj.F['min'];
    end;

    if ARuleObj.Contains('max') then
    begin
      LMax := ARuleObj.F['max'];
    end;

    if not IsInRange(AValue, LMin, LMax) then
    begin
      Result.Valid := False;
      Result.Reason := '범위를 벗어남';
    end;
  end
  else
  if LKind = 'date_range' then
  begin
    if not IsDateInRange(AValue, ARuleObj.S['min'], ARuleObj.S['max']) then
    begin
      Result.Valid := False;
      Result.Reason := '날짜 범위 오류';
    end;
  end
  else
  if LKind = 'enum' then
  begin
    var LArr := ARuleObj.A['values'];
    var LValues: TArray<string>;
    SetLength(LValues, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
      LValues[I] := LArr.S[I];
    if not IsInEnum(AValue, LValues) then
    begin
      Result.Valid := False;
      Result.Reason := '허용값 외';
    end;
  end;
  { unique 는 단일 셀에서 검증 불가 (전체 컬럼 필요) — Runner 측에서 처리 }
end;

class function TExcelValidator.Validate(const AValue,
  ARuleJson: string): TValidationResult;
var
  LObj: TJsonObject;
begin
  Result.Valid := True;
  Result.Reason := '';
  if Trim(ARuleJson) = '' then
  begin
    Exit;
  end;

  try
    LObj := TJsonObject.Parse(ARuleJson) as TJsonObject;
    try
      Result := ValidateOne(AValue, ARuleJson, LObj);
    finally
      LObj.Free;
    end;
  except
    on E: Exception do
    begin
      Result.Valid := False;
      Result.Reason := '검증 규칙 파싱 오류';
    end;
  end;
end;

class function TExcelValidator.ValidateChain(const AValue,
  ARulesJson: string): TValidationResult;
var
  LArr: TJsonArray;
  LRuleObj: TJsonObject;
  I: Integer;
  LRes: TValidationResult;
begin
  Result.Valid := True;
  Result.Reason := '';
  if Trim(ARulesJson) = '' then
  begin
    Exit;
  end;

  try
    LArr := TJsonArray.Parse(ARulesJson) as TJsonArray;
    try
      for I := 0 to LArr.Count - 1 do
      begin
        LRuleObj := LArr.O[I];
        LRes := ValidateOne(AValue, LRuleObj.ToJSON, LRuleObj);
        if not LRes.Valid then
        begin
          Result := LRes;
          Exit;
        end;
      end;
    finally
      LArr.Free;
    end;
  except
    { 단일 객체일 수도 있음 — 단일 규칙으로 처리 }
    Result := Validate(AValue, ARulesJson);
  end;
end;

{$ENDREGION}

end.
