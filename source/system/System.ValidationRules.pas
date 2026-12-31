/// <summary>
///   Named input validation rules: instead of writing a regular expression every time, pick one by name, as in
///   <c>Rule := 'bizno'</c>.
/// </summary>
/// <remarks>
///   The rule text has the form <c>name</c> or <c>name:argument</c>. A rule that takes a range writes the argument as
///   <c>min..max</c> and may leave one side empty (<c>integer:1..100</c>, <c>number:0..</c>).
///   <para>Basic rules: <c>email</c>, <c>url</c>, <c>digits</c>, <c>integer</c>, <c>number</c>. Business numbers
///   (business registration, resident registration, phone, postal code) are added on top if you use
///   <c>SCBusiness.Validate</c>.</para>
///   <para>Add app rules with <see cref="TValidationRules.Register"/>: a rule with the same name is replaced.</para>
///   Warning: empty values are not judged (they pass). For a field that must not be empty, also turn on
///   <c>Required</c>.
///   Warning: an unknown rule name is returned as failure: letting it pass silently would hide that a mistyped rule
///   is dead.
/// </remarks>
unit System.ValidationRules;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Judges one value. On failure returns False and fills <paramref name="AError"/> with the reason (without
/// the field name).</summary>
  /// <param name="AText">Value to judge (not empty).</param>
  /// <param name="AArg">What follows <c>:</c> in the rule text. An empty string if none.</param>
  TValueCheck = reference to function(const AText, AArg: string; out AError: string): Boolean;

  /// <summary>Registry of named validation rules.</summary>
  TValidationRules = class
  public
    /// <summary>Registers a rule. The name is case-insensitive.</summary>
    class procedure Register(const AName: string; const ACheck: TValueCheck); static;
    /// <summary>
    ///   Judges <paramref name="AText"/> with <paramref name="ARule"/> (<c>name</c> or <c>name:argument</c>).
    ///   An empty value passes.
    /// </summary>
    class function Check(const ARule, AText: string; out AError: string): Boolean; static;
    /// <summary>Registered rule names, used for the property window drop-down.</summary>
    class function Names: TArray<string>; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.RegularExpressions,
  System.Decimals,
  System.Lang,
  System.EmailAddress;
{$ENDREGION}

var
  { 주의: 등록은 initialization(메인 스레드)에서, 판정은 UI 스레드에서 한다 — 잠그지 않는다. }
  GRules: TDictionary<string, TValueCheck>;

class procedure TValidationRules.Register(const AName: string; const ACheck: TValueCheck);
begin
  GRules.AddOrSetValue(AName.Trim.ToLower, ACheck);
end;

class function TValidationRules.Check(const ARule, AText: string; out AError: string): Boolean;
begin
  AError := '';
  if (ARule.Trim = '') or (AText.Trim = '') then
  begin
    Exit(True);
  end;

  var LName := ARule.Trim;
  var LArg := '';
  var LColon := LName.IndexOf(':');
  if LColon >= 0 then
  begin
    LArg := LName.Substring(LColon + 1).Trim;
    LName := LName.Substring(0, LColon).Trim;
  end;

  var LCheck: TValueCheck;
  if not GRules.TryGetValue(LName.ToLower, LCheck) then
  begin
    AError := SLangDef('input.rule.unknown', '알 수 없는 검증 규칙입니다 (%s).', [LName]);
    Exit(False);
  end;

  Result := LCheck(AText.Trim, LArg, AError);
  if Result then
  begin
    AError := '';
  end
  else
  if AError = '' then
  begin
    AError := SLangDef('input.pattern', '형식이 맞지 않습니다.');
  end;
end;

class function TValidationRules.Names: TArray<string>;
begin
  Result := GRules.Keys.ToArray;
  TArray.Sort<string>(Result);
end;

{$REGION '기본 규칙'}
{ 숫자 칸은 천 단위 구분자를 허용한다 — 금액 칸이 「1,000」을 보여 준다. 세 자리마다 있지 않은 것(1,5)은 수가 아니다. }
function ReadNumber(const AText: string; out AValue: TDecimal): Boolean;
begin
  Result := TDecimal.TryParse(AText.Replace(' ', ''), AValue, FormatSettings);
end;

{ 「최소..최대」 범위 판정. 인자가 비면 통과. }
function InRange(AValue: Double; const AArg: string; out AError: string): Boolean;
begin
  Result := True;
  AError := '';
  if AArg = '' then
  begin
    Exit;
  end;

  var LParts := AArg.Split(['..']);
  var LMinText := '';
  var LMaxText := '';
  if Length(LParts) > 0 then
  begin
    LMinText := LParts[0].Trim;
  end;

  if Length(LParts) > 1 then
  begin
    LMaxText := LParts[1].Trim;
  end;

  var LMin, LMax: Double;
  var LHasMin := (LMinText <> '') and TryStrToFloat(LMinText, LMin, TFormatSettings.Invariant);
  var LHasMax := (LMaxText <> '') and TryStrToFloat(LMaxText, LMax, TFormatSettings.Invariant);
  if (LHasMin and (AValue < LMin)) or (LHasMax and (AValue > LMax)) then
  begin
    Result := False;
    if LHasMin and LHasMax then
    begin
      AError := SLangDef('input.rule.range', '%s~%s 사이로 입력하십시오.', [LMinText, LMaxText]);
    end
    else
    if LHasMin then
    begin
      AError := SLangDef('input.rule.min', '%s 이상으로 입력하십시오.', [LMinText]);
    end
    else
    begin
      AError := SLangDef('input.rule.max', '%s 이하로 입력하십시오.', [LMaxText]);
    end;
  end;
end;

procedure RegisterBuiltIns;
begin
  TValidationRules.Register('email',
    function(const AText, AArg: string; out AError: string): Boolean
    begin
      Result := IsValidEmail(AText);
      AError := SLangDef('input.rule.email', '이메일 형식이 아닙니다.');
    end);

  TValidationRules.Register('url',
    function(const AText, AArg: string; out AError: string): Boolean
    begin
      Result := TRegEx.IsMatch(AText, '^https?://[^\s/$.?#][^\s]*$', [roIgnoreCase]);
      AError := SLangDef('input.rule.url', '주소(URL) 형식이 아닙니다.');
    end);

  TValidationRules.Register('digits',
    function(const AText, AArg: string; out AError: string): Boolean
    begin
      Result := TRegEx.IsMatch(AText, '^\d+$');
      AError := SLangDef('input.rule.digits', '숫자만 입력하십시오.');
    end);

  TValidationRules.Register('integer',
    function(const AText, AArg: string; out AError: string): Boolean
    begin
      var LValue: TDecimal;
      var LWhole: Int64;
      if not ReadNumber(AText, LValue) or (Pos(FormatSettings.DecimalSeparator, AText) > 0) or not LValue.TryToInt64(LWhole) then
      begin
        AError := SLangDef('input.rule.integer', '정수를 입력하십시오.');
        Exit(False);
      end;

      Result := InRange(LValue.ToDouble, AArg, AError);
    end);

  TValidationRules.Register('number',
    function(const AText, AArg: string; out AError: string): Boolean
    begin
      var LValue: TDecimal;
      if not ReadNumber(AText, LValue) then
      begin
        AError := SLangDef('input.rule.number', '숫자를 입력하십시오.');
        Exit(False);
      end;

      Result := InRange(LValue.ToDouble, AArg, AError);
    end);
end;
{$ENDREGION}

initialization
  GRules := TDictionary<string, TValueCheck>.Create;
  RegisterBuiltIns;

finalization
  FreeAndNil(GRules);

end.
