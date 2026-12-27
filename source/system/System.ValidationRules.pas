/// <summary>
///   이름 붙은 입력 검증 규칙 — 정규식을 매번 쓰지 않고 <c>Rule := 'bizno'</c> 처럼 이름으로 고른다.
/// </summary>
/// <remarks>
///   규칙 글은 <c>이름</c> 또는 <c>이름:인자</c> 꼴이다. 범위를 받는 규칙은 인자를 <c>최소..최대</c> 로 쓰고
///   한쪽을 비울 수 있다(<c>integer:1..100</c>, <c>number:0..</c>).
///   <para>기본 규칙: <c>email</c>·<c>url</c>·<c>digits</c>·<c>integer</c>·<c>number</c>. 업무 번호(사업자·주민·전화·
///   우편번호)는 <c>SCBusiness.Validate</c> 를 uses 하면 그 위에 더해진다.</para>
///   <para>앱 규칙은 <see cref="TValidationRules.Register"/> 로 더한다 — 같은 이름이면 바꿔 끼운다.</para>
///   주의: 빈 값은 판정하지 않는다(통과). 비어 있으면 안 되는 칸은 <c>Required</c> 를 함께 켠다.
///   주의: 모르는 규칙 이름은 <b>실패</b>로 돌려준다 — 조용히 통과시키면 오타 난 규칙이 죽은 줄 모른다.
/// </remarks>
unit System.ValidationRules;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>값 하나를 판정한다. 실패면 False 와 함께 <paramref name="AError"/> 에 사유(항목 이름 없이)를 채운다.</summary>
  /// <param name="AText">판정할 값(비어 있지 않다).</param>
  /// <param name="AArg">규칙 글의 <c>:</c> 뒤. 없으면 빈 문자열.</param>
  TValueCheck = reference to function(const AText, AArg: string; out AError: string): Boolean;

  /// <summary>이름 붙은 검증 규칙의 등록부.</summary>
  TValidationRules = class
  public
    /// <summary>규칙을 등록한다. 이름은 대소문자를 가리지 않는다.</summary>
    class procedure Register(const AName: string; const ACheck: TValueCheck); static;
    /// <summary>
    ///   <paramref name="ARule"/>(<c>이름</c> 또는 <c>이름:인자</c>)로 <paramref name="AText"/> 를 판정한다.
    ///   빈 값은 통과다.
    /// </summary>
    class function Check(const ARule, AText: string; out AError: string): Boolean; static;
    /// <summary>등록된 규칙 이름 — 속성 창 드롭다운에 쓴다.</summary>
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
