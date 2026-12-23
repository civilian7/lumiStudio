/// <summary>범용 JSON DOM 추출 헬퍼 — 배열/객체 키를 숫자·문자열·2D 배열로 관용 변환.
/// Charting.Json 과 ECharts 쪽이 함께 쓴다. 비정형 입력은 nil/NaN 으로 방어(파싱 중단 금지).</summary>
/// <remarks>
///   주의: <b>읽기가 키를 만들어서는 안 된다.</b> System.Json 의 <c>O['k']</c>·<c>A['k']</c> 는
///   <b>없으면 만들어 붙인다</b> — 읽기처럼 생겼는데 부작용이 있다. 그대로 쓰면
///   「없음」이 「빈 객체」가 되어 <b>호출부의 오류 처리가 통째로 사라진다</b>.
///   그래서 <c>JObjOrNil</c>·<c>JArrOrNil</c> 은 <c>Types[]</c> 로 먼저 갈라 확인된
///   뒤에만 꺼낸다 — 어댑터는 <b>반드시 이 둘을 거쳐</b> 객체·배열을 얻는다.
///
///   주의: <b>키는 점 표기 경로일 수 있다.</b> RTL 의 <c>GetValue&lt;T&gt;('progress.show', 기본값)</c>
///   은 중첩 객체를 타고 들어간다 — 평평한 키로 옮기면 그 값이 <b>영영 기본값으로
///   읽혀</b> 기능이 조용히 꺼진다(게이지 progress 아크가 실제로 그렇게 사라졌다).
///
///   주의: <c>J*OrDef</c> 가 따로 있는 까닭: <c>I[]</c>·<c>S[]</c>·<c>F[]</c> 는 키가 없으면
///   <b>0/''</b> 을 주는데, ECharts 옵션에는 <b>0 이 뜻을 가진</b> 자리가 많다
///   (<c>0</c>번 축·<c>0</c>도 각도). 「지정 안 함」이 「0」이 되면 배치가 무너진다.
/// </remarks>
unit Charting.JsonUtils;

interface

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

const
  /// <summary>System.Json 이 「숫자」로 가르는 갈래 전부.</summary>
  /// <remarks>
  ///   주의: <b>넷을 다 적어야 한다.</b> RTL 시절의 <c>is TJSONNumber</c> 하나가 여기서는
  ///   정수·롱·언사인드롱·실수로 갈린다 — <c>jdtFloat</c> 만 보면 <b>정수로 파싱된
  ///   값이 통째로 결측(NaN)</b>이 되고, 증상은 「어떤 차트만 비어 보인다」다.
  /// </remarks>
  CP_JSON_NUMERIC = [jdtInt, jdtLong, jdtULong, jdtFloat];

/// <summary>숫자 배열 읽기. null 등 비숫자 원소는 NaN(결측). AArr=nil 이면 nil.</summary>
function ReadNumArray(AArr: TJsonArray): TArray<Double>;
/// <summary>숫자 배열 → JSON 배열. NaN 은 null 로 기록.</summary>
function NumArrayToJson(const AValues: TArray<Double>): TJsonArray;
/// <summary>문자열 배열 읽기. AArr=nil 이면 nil.</summary>
function ReadStrArray(AArr: TJsonArray): TArray<string>;
/// <summary>2D 숫자 배열 읽기. 배열이 아닌 행은 빈 행(nil) — 관용 처리.</summary>
function Read2DArray(AArr: TJsonArray): TArray<TArray<Double>>;
/// <summary>경로 끝이 배열이면 그 배열, 아니면 nil. 점 표기 허용. 키를 만들지 않는다.</summary>
function JArrOrNil(AObj: TJsonObject; const APath: string): TJsonArray;
/// <summary>경로 끝이 객체면 그 객체, 아니면 nil. 점 표기 허용. 키를 만들지 않는다.</summary>
function JObjOrNil(AObj: TJsonObject; const APath: string): TJsonObject;
/// <summary>값이 <b>진짜 객체</b>인가 — JSON <c>null</c> 은 False.</summary>
/// <remarks>
///   주의: <b>System.Json 은 <c>null</c> 을 「ObjectValue 가 nil 인 jdtObject」로 저장한다</b>
///   (<c>SetNullValue → InternSetObjectValue(nil)</c>). 그래서 <c>Typ = jdtObject</c> 는
///   <b>null 에도 참</b>이고, 이어서 <c>.ObjectValue.Values[…]</c> 를 부르면 <b>접근 위반</b>이다.
///
///   주의: RTL 에서는 <c>TJSONNull</c> 이 별도 클래스라 <c>is TJSONObject</c> 가 False 였다 —
///   즉 이 함수가 <b>옛 의미를 그대로 되살린다</b>. 옮길 때 <c>Typ = jdtObject</c> 로
///   그대로 바꾸면 <b>data 에 null 이 섞인 표본이 통째로 빈 차트</b>가 되고, 관용 파싱의
///   except 가 예외를 삼켜 <b>오류조차 보이지 않는다</b>(스택 막대 표본 둘).
/// </remarks>
function JIsObj(const AVal: TJsonDataValueHelper): Boolean;
/// <summary>경로 끝의 값. 중간이 없거나 객체가 아니면 <b>빈 값</b>(<c>Typ = jdtNone</c>).</summary>
/// <remarks>
///   주의: <b>중간 마디를 건너뛰는 연쇄가 이 함수의 존재 이유다.</b>
///   <c>JValOf(X, 'a.b')</c> 는 <c>a</c> 가 없으면 <c>ObjectValue</c> 가
///   <b>nil 을 돌려주고</b> 거기에 <c>.Values[]</c> 를 부르는 순간 <b>접근 위반</b>이다 —
///   실제로 그렇게 표본 두 개가 통째로 빈 차트가 됐다(예외는 관용 파싱 계약이 삼켜서
///   <b>오류도 안 보였다</b>). 이 함수는 어느 마디가 없어도 빈 값을 돌려준다.
/// </remarks>
function JValOf(AObj: TJsonObject; const APath: string): TJsonDataValueHelper;
/// <summary>값이 숫자면 그 값, 아니면 ADefault. 점 표기 경로 허용. 키를 만들지 않는다.</summary>
function JNumOrDef(AObj: TJsonObject; const APath: string; const ADefault: Double): Double;
/// <summary>값이 있으면(배열·객체 제외) 문자열로, 없으면 ADefault. 점 표기 경로 허용.</summary>
function JStrOrDef(AObj: TJsonObject; const APath: string; const ADefault: string): string;
/// <summary>값이 참거짓이면 그 값, 아니면 ADefault. 점 표기 경로 허용.</summary>
function JBoolOrDef(AObj: TJsonObject; const APath: string; const ADefault: Boolean): Boolean;
/// <summary>값이 숫자면 반올림한 정수, 아니면 ADefault. Integer 범위 밖이면 범위 끝값. 점 표기 경로 허용.</summary>
function JIntOrDef(AObj: TJsonObject; const APath: string; const ADefault: Integer): Integer;
/// <summary>값이 문자열이면 AValue 에 넣고 True. 아니면 AValue 를 <b>건드리지 않는다</b>.</summary>
/// <remarks>
///   주의: RTL 의 <c>TryGetValue&lt;T&gt;</c> 를 그대로 옮긴 것이다 — 「있으면 덮고 없으면
///   전에 넣어 둔 값을 그대로 둔다」가 이 관용구의 요점이라, <c>J*OrDef</c> 로 바꾸면
///   기본값을 부르는 쪽에서 <b>다시 적어야 해</b> 조용히 어긋난다.
/// </remarks>
function JTryStr(AObj: TJsonObject; const APath: string; var AValue: string): Boolean;
/// <summary>값이 숫자면 AValue 에 넣고 True. 아니면 AValue 를 건드리지 않는다.</summary>
function JTryNum(AObj: TJsonObject; const APath: string; var AValue: Double): Boolean;
/// <summary>값이 참거짓이면 AValue 에 넣고 True. 아니면 AValue 를 건드리지 않는다.</summary>
function JTryBool(AObj: TJsonObject; const APath: string; var AValue: Boolean): Boolean;
/// <summary>obj 의 key 를 숫자 배열로(비배열/결측은 nil, null 원소는 NaN).</summary>
function JNum(AObj: TJsonObject; const AKey: string): TArray<Double>;
/// <summary>obj 의 key 를 문자열 배열로(비배열/결측은 nil).</summary>
function JStr(AObj: TJsonObject; const AKey: string): TArray<string>;
/// <summary>obj 의 key 를 2D 숫자 배열로(비배열 행은 빈 행 — 관용 처리).</summary>
function J2D(AObj: TJsonObject; const AKey: string): TArray<TArray<Double>>;
/// <summary>obj 의 key 를 2D 문자열 배열로(비배열 행은 빈 행 — 관용 처리).</summary>
function JStr2D(AObj: TJsonObject; const AKey: string): TArray<TArray<string>>;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  System.Variants;
{$ENDREGION}

function JObjOf(AObj: TJsonObject; const AKey: string): TJsonObject;
begin
  Result := nil;
  if AObj = nil then
  begin
    Exit;
  end;

  { 주의: Types[] 로 먼저 가른다 — O[] 를 바로 부르면 없는 키를 <b>만들어 붙인다</b>. }
  if AObj.Types[AKey] = jdtObject then
  begin
    Result := AObj.O[AKey];
  end;
end;

/// <summary>점 표기 경로를 마지막 마디의 <b>부모 객체 + 키</b>로 푼다. 없으면 False.</summary>
/// <remarks>
///   주의: System.Json 의 <c>Path[]</c> 를 쓰지 않는 까닭: 그것은 <b>중간 객체를 만들어 붙인다</b>
///   (SCJson.pas 의 "auto create object"). 읽기가 DOM 을 바꾸면 뒤이은 <c>Types[]</c>
///   판정이 달라진다. 여기서는 한 마디씩 걸어 내려가 <b>아무것도 만들지 않는다</b>.
/// </remarks>
function JResolve(AObj: TJsonObject; const APath: string;
  out AParent: TJsonObject; out AKey: string): Boolean;
begin
  AParent := AObj;
  AKey := APath;
  Result := False;
  if AObj = nil then
  begin
    Exit;
  end;

  var LDot := Pos('.', AKey);
  while LDot > 0 do
  begin
    AParent := JObjOf(AParent, Copy(AKey, 1, LDot - 1));
    if AParent = nil then
    begin
      Exit;
    end;

    AKey := Copy(AKey, LDot + 1);
    LDot := Pos('.', AKey);
  end;

  Result := AKey <> '';
end;

function JObjOrNil(AObj: TJsonObject; const APath: string): TJsonObject;
begin
  Result := nil;

  var LParent: TJsonObject;
  var LKey: string;
  if JResolve(AObj, APath, LParent, LKey) then
  begin
    Result := JObjOf(LParent, LKey);
  end;
end;

function JIsObj(const AVal: TJsonDataValueHelper): Boolean;
begin
  Result := (AVal.Typ = jdtObject) and (AVal.ObjectValue <> nil);
end;

function JValOf(AObj: TJsonObject; const APath: string): TJsonDataValueHelper;
begin
  Result := Default(TJsonDataValueHelper);   // Typ = jdtNone

  var LParent: TJsonObject;
  var LKey: string;
  if JResolve(AObj, APath, LParent, LKey) and LParent.Contains(LKey) then
  begin
    Result := LParent.Values[LKey];
  end;
end;

function ReadNumArray(AArr: TJsonArray): TArray<Double>;
begin
  Result := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  SetLength(Result, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    if AArr.Types[I] in CP_JSON_NUMERIC then
    begin
      Result[I] := AArr.F[I];
    end
    else
    begin
      Result[I] := NaN;   // null 등은 결측
    end;
  end;
end;

function NumArrayToJson(const AValues: TArray<Double>): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var LV in AValues do
  begin
    if LV <> LV then   // NaN → null
    begin
      { 주의: System.Json 에는 AddNull 이 없다 — Null 배리언트가 그 자리를 한다. }
      Result.Add(Variant(Null));
    end
    else
    begin
      Result.Add(LV);
    end;
  end;
end;

function ReadStrArray(AArr: TJsonArray): TArray<string>;
begin
  Result := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  SetLength(Result, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    { 주의: 배열·객체 원소에 S[] 를 쓰면 캐스트 예외가 나 파싱 전체가 멎는다. RTL 의
      <c>.Value</c> 도 그 자리에 빈 문자열을 주었으므로 같은 뜻으로 맞춘다. }
    if AArr.Types[I] in [jdtArray, jdtObject] then
    begin
      Result[I] := '';
    end
    else
    begin
      Result[I] := AArr.S[I];
    end;
  end;
end;

function Read2DArray(AArr: TJsonArray): TArray<TArray<Double>>;
begin
  Result := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  SetLength(Result, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    // 행이 배열이 아닌 비정형 입력 관용 처리(빈 행) — 캐스트는 예외로 파싱 전체 중단.
    if AArr.Types[I] = jdtArray then
    begin
      Result[I] := ReadNumArray(AArr.A[I]);
    end
    else
    begin
      Result[I] := nil;
    end;
  end;
end;

function JArrOrNil(AObj: TJsonObject; const APath: string): TJsonArray;
begin
  Result := nil;

  var LParent: TJsonObject;
  var LKey: string;
  if not JResolve(AObj, APath, LParent, LKey) then
  begin
    Exit;
  end;

  if LParent.Types[LKey] = jdtArray then
  begin
    Result := LParent.A[LKey];
  end;
end;

function JNumOrDef(AObj: TJsonObject; const APath: string; const ADefault: Double): Double;
begin
  Result := ADefault;

  var LParent: TJsonObject;
  var LKey: string;
  if not JResolve(AObj, APath, LParent, LKey) then
  begin
    Exit;
  end;

  if LParent.Types[LKey] in CP_JSON_NUMERIC then
  begin
    Result := LParent.F[LKey];
  end;
end;

function JStrOrDef(AObj: TJsonObject; const APath: string; const ADefault: string): string;
begin
  Result := ADefault;

  var LParent: TJsonObject;
  var LKey: string;
  if not JResolve(AObj, APath, LParent, LKey) then
  begin
    Exit;
  end;

  var LTyp := LParent.Types[LKey];
  if (LTyp = jdtNone) or (LTyp = jdtArray) or (LTyp = jdtObject) then
  begin
    Exit;
  end;

  Result := LParent.S[LKey];
end;

function JBoolOrDef(AObj: TJsonObject; const APath: string; const ADefault: Boolean): Boolean;
begin
  Result := ADefault;

  var LParent: TJsonObject;
  var LKey: string;
  if not JResolve(AObj, APath, LParent, LKey) then
  begin
    Exit;
  end;

  { 주의: 참거짓만 받는다. ECharts 가 0/1 이나 'true' 를 보내는 자리가 있지만 RTL 의
    GetValue&lt;Boolean&gt; 도 그것들을 <b>기본값으로 흘려보냈다</b> — 옮기는 김에
    넓히면 동작이 달라진다. 넓힐 거면 별건으로 한다. }
  if LParent.Types[LKey] = jdtBool then
  begin
    Result := LParent.B[LKey];
  end;
end;

function JIntOrDef(AObj: TJsonObject; const APath: string; const ADefault: Integer): Integer;
begin
  Result := ADefault;

  var LParent: TJsonObject;
  var LKey: string;
  if not JResolve(AObj, APath, LParent, LKey) then
  begin
    Exit;
  end;

  if LParent.Types[LKey] in CP_JSON_NUMERIC then
  begin
    { 주의: 바깥 입력이라 Integer 범위 밖 수(1e30 등)가 온다. 그대로 Round 하면 엉뚱한 정수가
      되고, 부동소수 예외를 켠 호스트에서는 EInvalidOp 를 관용 파싱의 except 가 삼켜
      <b>차트 전체가 빈 figure</b> 가 된다. 범위 끝으로 자른다. }
    var LValue := LParent.F[LKey];
    if IsNan(LValue) then
    begin
      Exit;
    end;

    Result := Round(EnsureRange(LValue, Integer.MinValue, Integer.MaxValue));
  end;
end;

function JTryStr(AObj: TJsonObject; const APath: string; var AValue: string): Boolean;
begin
  var LParent: TJsonObject;
  var LKey: string;
  Result := JResolve(AObj, APath, LParent, LKey) and (LParent.Types[LKey] = jdtString);
  if Result then
  begin
    AValue := LParent.S[LKey];
  end;
end;

function JTryNum(AObj: TJsonObject; const APath: string; var AValue: Double): Boolean;
begin
  var LParent: TJsonObject;
  var LKey: string;
  Result := JResolve(AObj, APath, LParent, LKey) and (LParent.Types[LKey] in CP_JSON_NUMERIC);
  if Result then
  begin
    AValue := LParent.F[LKey];
  end;
end;

function JTryBool(AObj: TJsonObject; const APath: string; var AValue: Boolean): Boolean;
begin
  var LParent: TJsonObject;
  var LKey: string;
  Result := JResolve(AObj, APath, LParent, LKey) and (LParent.Types[LKey] = jdtBool);
  if Result then
  begin
    AValue := LParent.B[LKey];
  end;
end;

function JNum(AObj: TJsonObject; const AKey: string): TArray<Double>;
begin
  Result := ReadNumArray(JArrOrNil(AObj, AKey));
end;

function JStr(AObj: TJsonObject; const AKey: string): TArray<string>;
begin
  Result := ReadStrArray(JArrOrNil(AObj, AKey));
end;

function J2D(AObj: TJsonObject; const AKey: string): TArray<TArray<Double>>;
begin
  Result := Read2DArray(JArrOrNil(AObj, AKey));
end;

function JStr2D(AObj: TJsonObject; const AKey: string): TArray<TArray<string>>;
begin
  Result := nil;
  var LRows := JArrOrNil(AObj, AKey);
  if LRows = nil then
  begin
    Exit;
  end;

  SetLength(Result, LRows.Count);
  for var I := 0 to LRows.Count - 1 do
  begin
    if LRows.Types[I] = jdtArray then
    begin
      Result[I] := ReadStrArray(LRows.Values[I].ArrayValue);
    end;
  end;
end;

end.
