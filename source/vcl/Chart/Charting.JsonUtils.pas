/// <summary>General JSON DOM extraction helpers: lenient conversion of array/object keys to numbers, strings and 2D
/// arrays. Used by Charting.Json and the ECharts side together. Irregular input is guarded with nil/NaN (never stop
/// parsing).</summary>
/// <remarks>
///   Warning: reading must not create keys. System.Json's <c>O['k']</c> and <c>A['k']</c> create and attach them if
///   missing: they look like reads but have a side effect. Used as they are, "missing" becomes "empty object" and
///   the caller's error handling disappears entirely.
///   So <c>JObjOrNil</c> and <c>JArrOrNil</c> first branch with <c>Types[]</c> and take it out only after checking:
///   the adapter must obtain objects and arrays through these two.
///
///   Warning: a key may be a dot-notation path. The RTL's <c>GetValue&lt;T&gt;('progress.show', default)</c> walks
///   into nested objects: moving to a flat key makes that value always read as the default, so the feature is
///   silently turned off (the gauge progress arc really disappeared that way).
///
///   Warning: why <c>J*OrDef</c> exist separately: <c>I[]</c>, <c>S[]</c> and <c>F[]</c> give 0/'' when the key is
///   missing, while in ECharts options there are many places where 0 has a meaning (axis number <c>0</c>, angle
///   <c>0</c> degrees). If "not specified" becomes "0", the layout breaks.
/// </remarks>
unit Charting.JsonUtils;

interface

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

const
  /// <summary>All the branches that System.Json classifies as "number".</summary>
  /// <remarks>
  ///   Warning: all four must be listed. The single <c>is TJSONNumber</c> of the RTL days is split here into integer,
  ///   long, unsigned long and float: looking only at <c>jdtFloat</c> makes values parsed as integers all missing
  ///   (NaN), and the symptom is "some charts just look empty".
  /// </remarks>
  JSON_NUMERIC = [jdtInt, jdtLong, jdtULong, jdtFloat];

/// <summary>Reads a number array. Non-numeric elements such as null are NaN (missing). nil if AArr=nil.</summary>
function ReadNumArray(AArr: TJsonArray): TArray<Double>;
/// <summary>Number array → JSON array. NaN is written as null.</summary>
function NumArrayToJson(const AValues: TArray<Double>): TJsonArray;
/// <summary>Reads a string array. nil if AArr=nil.</summary>
function ReadStrArray(AArr: TJsonArray): TArray<string>;
/// <summary>Reads a 2D number array. A row that is not an array is an empty row (nil): lenient handling.</summary>
function Read2DArray(AArr: TJsonArray): TArray<TArray<Double>>;
/// <summary>The array if the end of the path is an array, otherwise nil. Dot notation allowed. Does not create
/// keys.</summary>
function JArrOrNil(AObj: TJsonObject; const APath: string): TJsonArray;
/// <summary>The object if the end of the path is an object, otherwise nil. Dot notation allowed. Does not create
/// keys.</summary>
function JObjOrNil(AObj: TJsonObject; const APath: string): TJsonObject;
/// <summary>Whether the value is a real object: JSON <c>null</c> is False.</summary>
/// <remarks>
///   Warning: System.Json stores <c>null</c> as "a jdtObject whose ObjectValue is nil"
///   (<c>SetNullValue → InternSetObjectValue(nil)</c>). So <c>Typ = jdtObject</c> is true for null too, and then
///   calling <c>.ObjectValue.Values[…]</c> is an access violation.
///
///   Warning: in the RTL <c>TJSONNull</c> is a separate class, so <c>is TJSONObject</c> was False: that is, this
///   function restores the old meaning. Changing it straight to <c>Typ = jdtObject</c> when porting makes samples
///   with null mixed into data entirely empty charts, and the except of lenient parsing swallows the exception so
///   that not even an error shows (two stacked bar samples).
/// </remarks>
function JIsObj(const AVal: TJsonDataValueHelper): Boolean;
/// <summary>The value at the end of the path. An empty value (<c>Typ = jdtNone</c>) if something in between is
/// missing or is not an object.</summary>
/// <remarks>
///   Warning: chaining that skips over intermediate segments is why this function exists.
///   In <c>JValOf(X, 'a.b')</c>, if <c>a</c> is missing, <c>ObjectValue</c> returns nil, and calling
///   <c>.Values[]</c> on it is an access violation: two samples really became entirely empty charts that way (the
///   lenient parsing contract swallowed the exception, so no error showed either). This function returns an empty
///   value whichever segment is missing.
/// </remarks>
function JValOf(AObj: TJsonObject; const APath: string): TJsonDataValueHelper;
/// <summary>The value if it is a number, otherwise ADefault. Dot-notation paths allowed. Does not create
/// keys.</summary>
function JNumOrDef(AObj: TJsonObject; const APath: string; const ADefault: Double): Double;
/// <summary>As a string if there is a value (arrays and objects excluded), otherwise ADefault. Dot-notation paths
/// allowed.</summary>
function JStrOrDef(AObj: TJsonObject; const APath: string; const ADefault: string): string;
/// <summary>The value if it is a Boolean, otherwise ADefault. Dot-notation paths allowed.</summary>
function JBoolOrDef(AObj: TJsonObject; const APath: string; const ADefault: Boolean): Boolean;
/// <summary>The rounded integer if the value is a number, otherwise ADefault. Clamped to the range end if outside
/// the Integer range. Dot-notation paths allowed.</summary>
function JIntOrDef(AObj: TJsonObject; const APath: string; const ADefault: Integer): Integer;
/// <summary>If the value is a string, puts it into AValue and returns True. Otherwise does not touch
/// AValue.</summary>
/// <remarks>
///   Warning: a direct port of the RTL's <c>TryGetValue&lt;T&gt;</c>: the point of this idiom is "overwrite if
///   present, keep the previously stored value if not", so changing it to <c>J*OrDef</c> would require writing the
///   default again at the call site and it would silently drift.
/// </remarks>
function JTryStr(AObj: TJsonObject; const APath: string; var AValue: string): Boolean;
/// <summary>If the value is a number, puts it into AValue and returns True. Otherwise does not touch
/// AValue.</summary>
function JTryNum(AObj: TJsonObject; const APath: string; var AValue: Double): Boolean;
/// <summary>If the value is a Boolean, puts it into AValue and returns True. Otherwise does not touch
/// AValue.</summary>
function JTryBool(AObj: TJsonObject; const APath: string; var AValue: Boolean): Boolean;
/// <summary>The key of obj as a number array (nil if not an array or missing, null elements NaN).</summary>
function JNum(AObj: TJsonObject; const AKey: string): TArray<Double>;
/// <summary>The key of obj as a string array (nil if not an array or missing).</summary>
function JStr(AObj: TJsonObject; const AKey: string): TArray<string>;
/// <summary>The key of obj as a 2D number array (non-array rows are empty rows: lenient handling).</summary>
function J2D(AObj: TJsonObject; const AKey: string): TArray<TArray<Double>>;
/// <summary>The key of obj as a 2D string array (non-array rows are empty rows: lenient handling).</summary>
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
    if AArr.Types[I] in JSON_NUMERIC then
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

  if LParent.Types[LKey] in JSON_NUMERIC then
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

  if LParent.Types[LKey] in JSON_NUMERIC then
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
  Result := JResolve(AObj, APath, LParent, LKey) and (LParent.Types[LKey] in JSON_NUMERIC);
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
