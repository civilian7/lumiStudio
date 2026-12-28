{******************************************************************************}
{                                                                              }
{       SC core library                                                        }
{                                                                              }
{       JSON 자동 매핑(RTTI ↔ System.Json) — 레코드/클래스 ↔ TJsonObject            }
{                                                                              }
{******************************************************************************}
unit System.JsonMapper;

(*
  RTTI 기반 제네릭 JSON 매퍼. System.Json(TJsonObject) 과 레코드/클래스를 자동 매핑한다.

  매핑 규칙:
    - 필드(TRttiField) 기준(레코드/클래스 공통, 기본 RTTI 가시성으로 접근 가능).
    - 키 이름 = 필드명, [JsonName('x')] 로 재지정, [JsonIgnore] 로 제외, [JsonRequired] 면 누락 시 예외.
    - 지원 타입: Integer/Cardinal/enum/Boolean, Int64, Double, string/Char, TDateTime(ISO8601),
      중첩 레코드/클래스, 동적 배열(TArray<T>). 그 외는 무시.

  사용:
    type TUser = record Id: Integer; Name: string; Tags: TArray<string>; end;
    var LJson := TJsonMapper.ToJson<TUser>(LUser);     // TJsonObject(호출자 Free)
    var LStr  := TJsonMapper.ToJsonString<TUser>(LUser);
    var LU    := TJsonMapper.FromJson<TUser>(LJson);   // 또는 FromJson<TUser>(jsonStr)

  주의: 클래스 매핑은 매개변수 없는 생성자를 사용한다. 역직렬화로 생성된 중첩 클래스
        인스턴스의 소유권은 호출자(또는 부모 객체의 소멸자)에게 있다.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Rtti,
  System.TypInfo,
  System.DateUtils,

  System.Json;
{$ENDREGION}

resourcestring
  SJsonSerializeRecursionDepthExceeded = 'JSON 직렬화 재귀 깊이 초과(%d): 순환 참조 그래프 의심';
  SJsonRequiredFieldMissing = '필수 JSON 필드 누락: %s';
  SFromJsonTMustBeRecordOrClass = 'FromJson<T>: T 는 레코드 또는 클래스여야 합니다';
  SFromJsonRootNotObject = 'FromJson<T>: 최상위 JSON 이 객체가 아닙니다';
  SJsonDeserializeDepthExceeded = 'JSON nesting is too deep to map (more than %d levels)';

type
  /// <summary>
  ///   JSON 키 이름 재지정.
  /// </summary>
  JsonNameAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    constructor Create(const AName: string);

    /// <summary>필드의 직렬화와 역직렬화에 사용할 JSON 키.</summary>
    property Name: string read FName;
  end;

  /// <summary>
  ///   매핑에서 제외.
  /// </summary>
  JsonIgnoreAttribute = class(TCustomAttribute);

  /// <summary>
  ///   역직렬화 시 필수(누락 → 예외).
  /// </summary>
  JsonRequiredAttribute = class(TCustomAttribute);

  /// <summary>직렬화 깊이 제한 초과, 역직렬화 대상 타입 오류, 최상위 JSON 객체 형식 오류 또는 필수 필드 누락 시 발생하는 예외.</summary>
  EJsonMap = class(Exception);

  /// <summary>
  ///   RTTI 기반 JSON 자동 매퍼(데이터=System.Json TJsonObject).
  /// </summary>
  TJsonMapper = class
  strict private
    class var FCtx: TRttiContext;
    class constructor Create;
    class destructor Destroy;

    class function  JsonKey(const AField: TRttiField): string; static;
    class function  IsIgnored(const AField: TRttiField): Boolean; static;
    class function  IsRequired(const AField: TRttiField): Boolean; static;
    class function  IsDateTimeType(const ATypeInfo: PTypeInfo): Boolean; static;
    // serialize
    class procedure SerializeInto(const ATarget: TJsonObject; const AValue: TValue); static;
    class procedure PutToObject(const AObj: TJsonObject; const AKey: string; const AValue: TValue); static;
    class procedure PutToArray(const AArr: TJsonArray; const AValue: TValue); static;
    // deserialize
    class function  DeserializeRecord(const ATypeInfo: PTypeInfo; const AJson: TJsonObject): TValue; static;
    class function  DeserializeClass(const ATypeInfo: PTypeInfo; const AJson: TJsonObject): TValue; static;
    /// <summary>깊이를 세고 <see cref="SetFieldsAt"/> 를 부른다. AJson 이 nil 이면 모든 키가 없는 것으로 본다.</summary>
    class procedure SetFields(const ARttiType: TRttiType; const AInstance: Pointer; const AJson: TJsonObject); static;
    /// <summary>AJson 의 키를 AInstance 의 필드에 채운다. 중간에 실패하면 이미 만든 자식 객체를 해제한다.</summary>
    class procedure SetFieldsAt(const ARttiType: TRttiType; const AInstance: Pointer; const AJson: TJsonObject); static;
    class function  ReadValue(const ATypeInfo: PTypeInfo; const AVal: TJsonDataValueHelper): TValue; static;
    class function  ReadArray(const ATypeInfo: PTypeInfo; const AArr: TJsonArray): TValue; static;
    /// <summary>역직렬화가 만든 객체를 해제한다 — 클래스 값이면 그 객체, 배열이면 원소를 차례로.</summary>
    class procedure FreeCreated(const AValue: TValue); static;
  public
    /// <summary>
    ///   레코드/클래스 → TJsonObject(호출자 Free).
    /// </summary>
    class function ToJson<T>(const AValue: T): TJsonObject; static;
    /// <summary>
    ///   레코드/클래스 → JSON 문자열.
    /// </summary>
    class function ToJsonString<T>(const AValue: T; const APretty: Boolean = False): string; static;
    /// <summary>
    ///   객체 → TJsonObject(호출자 Free). 선언된 형이 아니라 <b>실제 클래스</b>의 필드를 읽는다 —
    ///   <c>ToJson&lt;TObject&gt;</c> 는 TObject 의 필드(없음)만 읽는다.
    /// </summary>
    class function ObjectToJson(AObject: TObject): TJsonObject; static;
    /// <summary>
    ///   TJsonObject → 레코드/클래스.
    /// </summary>
    class function FromJson<T>(const AJson: TJsonObject): T; overload; static;
    /// <summary>
    ///   JSON 문자열 → 레코드/클래스.
    /// </summary>
    class function FromJson<T>(const AJsonStr: string): T; overload; static;
  end;

implementation

uses
  System.Lang;


{$REGION 'attributes'}

constructor JsonNameAttribute.Create(const AName: string);
begin
  inherited Create;

  FName := AName;
end;

{$ENDREGION}

{$REGION 'TJsonMapper — lifecycle/util'}

class constructor TJsonMapper.Create;
begin
  FCtx := TRttiContext.Create;
end;

class destructor TJsonMapper.Destroy;
begin
  FCtx.Free;
end;

class function TJsonMapper.JsonKey(const AField: TRttiField): string;
begin
  for var LAttr in AField.GetAttributes do
    if (LAttr is JsonNameAttribute) then
      Exit(JsonNameAttribute(LAttr).Name);

  Result := AField.Name;
end;

class function TJsonMapper.IsIgnored(const AField: TRttiField): Boolean;
begin
  for var LAttr in AField.GetAttributes do
    if (LAttr is JsonIgnoreAttribute) then
      Exit(True);

  Result := False;
end;

class function TJsonMapper.IsRequired(const AField: TRttiField): Boolean;
begin
  for var LAttr in AField.GetAttributes do
    if (LAttr is JsonRequiredAttribute) then
      Exit(True);

  Result := False;
end;

class function TJsonMapper.IsDateTimeType(const ATypeInfo: PTypeInfo): Boolean;
begin
  Result := (ATypeInfo = TypeInfo(TDateTime)) or (ATypeInfo = TypeInfo(TDate)) or (ATypeInfo = TypeInfo(TTime));
end;

{$ENDREGION}

{$REGION 'TJsonMapper — serialize'}

class procedure TJsonMapper.PutToObject(const AObj: TJsonObject; const AKey: string; const AValue: TValue);
begin
  case AValue.Kind of
  tkInteger:
    AObj.L[AKey] := AValue.AsOrdinal;
  tkInt64:
    AObj.L[AKey] := AValue.AsInt64;
  tkFloat:
    if IsDateTimeType(AValue.TypeInfo) then
      AObj.S[AKey] := DateToISO8601(AValue.AsExtended, False)
    else if AValue.IsCurrency then
      AObj.C[AKey] := AValue.AsCurrency
    else
      AObj.F[AKey] := AValue.AsExtended;
  tkEnumeration:
    if (AValue.TypeInfo^.Kind = tkBool) then
      AObj.B[AKey] := AValue.AsOrdinal <> 0
    else
      AObj.S[AKey] := GetEnumName(AValue.TypeInfo, AValue.AsOrdinal);
  tkString, tkUString, tkLString, tkWString, tkChar, tkWChar:
    AObj.S[AKey] := AValue.AsString;
  tkClass:
    if (AValue.AsObject <> nil) then
      SerializeInto(AObj.O[AKey], AValue);
  tkRecord:
    SerializeInto(AObj.O[AKey], AValue);
  tkDynArray:
    begin
      var LArr := AObj.A[AKey];
      for var I := 0 to AValue.GetArrayLength - 1 do
        PutToArray(LArr, AValue.GetArrayElement(I));
    end;
  end;
end;

class procedure TJsonMapper.PutToArray(const AArr: TJsonArray; const AValue: TValue);
begin
  case AValue.Kind of
  tkInteger:
    AArr.Add(AValue.AsOrdinal);
  tkInt64:
    AArr.Add(AValue.AsInt64);
  tkFloat:
    if IsDateTimeType(AValue.TypeInfo) then
      AArr.Add(DateToISO8601(AValue.AsExtended, False))
    else if AValue.IsCurrency then
      AArr.AddCurrency(AValue.AsCurrency)
    else
      AArr.Add(Double(AValue.AsExtended));
  tkEnumeration:
    if (AValue.TypeInfo^.Kind = tkBool) then
      AArr.Add(AValue.AsOrdinal <> 0)
    else
      AArr.Add(GetEnumName(AValue.TypeInfo, AValue.AsOrdinal));
  tkString, tkUString, tkLString, tkWString, tkChar, tkWChar:
    AArr.Add(AValue.AsString);
  tkClass:
    if (AValue.AsObject <> nil) then
      SerializeInto(AArr.AddObject, AValue);
  tkRecord:
    SerializeInto(AArr.AddObject, AValue);
  tkDynArray:
    begin
      var LInner := AArr.AddArray;
      for var I := 0 to AValue.GetArrayLength - 1 do
        PutToArray(LInner, AValue.GetArrayElement(I));
    end;
  end;
end;

const
  { 직렬화 재귀 상한 — 순환 참조 객체 그래프(A→B→A)의 무한 재귀(스택오버플로)를 차단.
    정상 중첩 깊이엔 충분히 크다. SerializeInto 가 모든 중첩(클래스/레코드/배열)의 초크포인트. }
  MAX_SERIALIZE_DEPTH = 64;

threadvar
  GSerializeDepth: Integer;   // 현재 스레드의 직렬화 재귀 깊이(스레드별이라 락 불필요)
  // 주의: 역직렬화도 깊이를 센다. 자기 형을 필드로 가진 클래스(TNode.Child: TNode)는 받은 문서가 깊은 만큼
  //   재귀하고, 파서가 허용하는 512단을 RTTI 호출 프레임으로 내려가면 스택이 먼저 바닥난다.
  GDeserializeDepth: Integer;

class procedure TJsonMapper.SerializeInto(const ATarget: TJsonObject; const AValue: TValue);
var
  LInst: Pointer;
begin
  Inc(GSerializeDepth);
  try
    if GSerializeDepth > MAX_SERIALIZE_DEPTH then
      raise EJsonMap.Create(Format(SJsonSerializeRecursionDepthExceeded, [MAX_SERIALIZE_DEPTH]));

    var LType := FCtx.GetType(AValue.TypeInfo);
    if (AValue.Kind = tkClass) then
      LInst := AValue.AsObject
    else
      LInst := AValue.GetReferenceToRawData;

    for var LField in LType.GetFields do
    begin
      if IsIgnored(LField) then
        Continue;

      PutToObject(ATarget, JsonKey(LField), LField.GetValue(LInst));
    end;
  finally
    Dec(GSerializeDepth);
  end;
end;

{$ENDREGION}

{$REGION 'TJsonMapper — deserialize'}
class function TJsonMapper.ReadValue(const ATypeInfo: PTypeInfo; const AVal: TJsonDataValueHelper): TValue;
var
  LOrd: Integer;
begin
  // null 은 「값 없음」이다 — 타입의 빈 값(0, '', False, nil). 그냥 두면 단순 타입은 변환 예외, 레코드·클래스는 nil 접근이다.
  if AVal.IsNull then
  begin
    TValue.Make(nil, ATypeInfo, Result);
    Exit;
  end;

  case ATypeInfo^.Kind of
  tkInteger:
    Result := TValue.FromOrdinal(ATypeInfo, AVal.LongValue);
  tkInt64:
    Result := TValue.From<Int64>(AVal.LongValue);
  tkFloat:
    if IsDateTimeType(ATypeInfo) then
    begin
      // 빈 글은 「날짜 없음」(0)이다 — ISO8601ToDate('') 가 예외라 객체 하나가 통째로 읽히지 않았다.
      if (AVal.Typ = jdtNone) or ((AVal.Typ = jdtString) and (AVal.Value = '')) then
        Result := TValue.From<TDateTime>(0)
      else
        Result := TValue.From<TDateTime>(ISO8601ToDate(AVal.Value, False));
    end
    else if GetTypeData(ATypeInfo).FloatType = ftCurr then
      Result := TValue.From<Currency>(AVal.CurrencyValue)
    else
      Result := TValue.From<Double>(AVal.FloatValue);
  { (a type's own kind: tkBool for Boolean, ByteBool..; TValue.Kind says tkEnumeration, as Delphi) }
  tkBool:
    Result := TValue.FromOrdinal(ATypeInfo, Ord(AVal.BoolValue));
  tkEnumeration:
    begin
      LOrd := GetEnumValue(ATypeInfo, AVal.Value);
      if (LOrd < 0) then
        LOrd := AVal.IntValue;

      Result := TValue.FromOrdinal(ATypeInfo, LOrd);
    end;
  tkString, tkUString, tkLString, tkWString, tkChar, tkWChar:
    Result := TValue.From<string>(AVal.Value);
  // 주의: JSON null 은 jdtObject(nil) 이다 — 형만 보고 들어가면 nil 객체의 Contains 를 불러 AV 가 난다.
  tkClass:
    if (AVal.Typ = jdtObject) and (AVal.ObjectValue <> nil) then
      Result := DeserializeClass(ATypeInfo, AVal.ObjectValue)
    else
      TValue.Make(nil, ATypeInfo, Result);
  tkRecord:
    if (AVal.Typ = jdtObject) and (AVal.ObjectValue <> nil) then
      Result := DeserializeRecord(ATypeInfo, AVal.ObjectValue)
    else
      TValue.Make(nil, ATypeInfo, Result);
  tkDynArray:
    if (AVal.Typ = jdtArray) then
      Result := ReadArray(ATypeInfo, AVal.ArrayValue)
    else
      Result := TValue.FromArray(ATypeInfo, []);
  else
    Result := TValue.Empty;
  end;
end;

class function TJsonMapper.ReadArray(const ATypeInfo: PTypeInfo; const AArr: TJsonArray): TValue;
var
  LElemType: PTypeInfo;
  LElems: TArray<TValue>;
begin
  LElemType := TRttiDynamicArrayType(FCtx.GetType(ATypeInfo)).ElementType.Handle;
  SetLength(LElems, AArr.Count);
  var LDone := 0;
  try
    for var I := 0 to AArr.Count - 1 do
    begin
      LElems[I] := ReadValue(LElemType, AArr.Values[I]);
      LDone := I + 1;
    end;
  except
    // 주의: 중간 원소에서 예외가 나면 앞서 만든 객체 원소를 해제한다 — 배열이 필드에 닿기 전이라 부모도 SetFields 도
    //   그것들을 모른다.
    for var I := 0 to LDone - 1 do
    begin
      FreeCreated(LElems[I]);
    end;

    raise;
  end;

  Result := TValue.FromArray(ATypeInfo, LElems);
end;

class procedure TJsonMapper.FreeCreated(const AValue: TValue);
begin
  case AValue.Kind of
    tkClass:
      AValue.AsObject.Free;
    tkDynArray:
      for var I := 0 to AValue.GetArrayLength - 1 do
      begin
        FreeCreated(AValue.GetArrayElement(I));
      end;
  end;
end;

class procedure TJsonMapper.SetFields(const ARttiType: TRttiType; const AInstance: Pointer; const AJson: TJsonObject);
begin
  Inc(GDeserializeDepth);
  try
    if GDeserializeDepth > MAX_SERIALIZE_DEPTH then
      raise EJsonMap.Create(SRes(@SJsonDeserializeDepthExceeded, [MAX_SERIALIZE_DEPTH]));
    SetFieldsAt(ARttiType, AInstance, AJson);
  finally
    Dec(GDeserializeDepth);
  end;
end;

class procedure TJsonMapper.SetFieldsAt(const ARttiType: TRttiType; const AInstance: Pointer; const AJson: TJsonObject);
var
  // 부분 역직렬화 중 클래스-타입 필드에 생성·대입한 자식 인스턴스 추적.
  // 이후 필드에서 예외가 나면 부모 소멸자는 이 자식들을 해제하지 않으므로(누수),
  // 여기서 직접 해제하고 필드를 nil 로 되돌려 이중 해제를 방지한다.
  LCreatedFields: TArray<TRttiField>;
begin
  LCreatedFields := nil;
  try
    for var LField in ARttiType.GetFields do
    begin
      if IsIgnored(LField) then
      begin
        Continue;
      end;

      var LKey := JsonKey(LField);
      if (AJson = nil) or not AJson.Contains(LKey) then
      begin
        if IsRequired(LField) then
        begin
          raise EJsonMap.Create(Format(SJsonRequiredFieldMissing, [LKey]));
        end;

        Continue;
      end;

      var LValue := ReadValue(LField.FieldType.Handle, AJson.Values[LKey]);
      LField.SetValue(AInstance, LValue);

      // 새로 생성된 자식 객체와, 객체를 담았을 수 있는 배열을 추적(nil 은 추적 불필요)
      if ((LValue.Kind = tkClass) and (LValue.AsObject <> nil)) or
         ((LValue.Kind = tkDynArray) and (LValue.GetArrayLength > 0)) then
      begin
        LCreatedFields := LCreatedFields + [LField];
      end;
    end;
  except
    for var LDoneField in LCreatedFields do
    begin
      var LDone := LDoneField.GetValue(AInstance);
      if LDone.Kind = tkDynArray then
      begin
        // 주의: 배열 원소의 객체도 해제한다 — 부모 소멸자는 배열 속 객체를 모른다. 필드는 빈 배열로 되돌린다.
        LDoneField.SetValue(AInstance, TValue.FromArray(LDone.TypeInfo, []));
        FreeCreated(LDone);
        Continue;
      end;

      var LObj := LDone.AsObject;
      if Assigned(LObj) then
      begin
        LDoneField.SetValue(AInstance, TValue.From<TObject>(nil));   // 필드 먼저 nil 로 — 부모 해제 시 이중 해제 방지
        LObj.Free;
      end;
    end;

    raise;
  end;
end;

class function TJsonMapper.DeserializeRecord(const ATypeInfo: PTypeInfo; const AJson: TJsonObject): TValue;
begin
  TValue.Make(nil, ATypeInfo, Result);
  SetFields(FCtx.GetType(ATypeInfo), Result.GetReferenceToRawData, AJson);
end;

class function TJsonMapper.DeserializeClass(const ATypeInfo: PTypeInfo; const AJson: TJsonObject): TValue;
var
  LType: TRttiType;
  LObj: TObject;
begin
  LType := FCtx.GetType(ATypeInfo);

  { 주의: 클래스 자신의 매개변수 없는 생성자를 RTTI 로 찾아 부른다 — MetaclassType.Create 는 가상이 아닌
    TObject.Create 라, 생성자가 만드는 목록·기본값이 없는 객체가 나왔다(FItems = nil, Port = 0). 가장 가까운
    조상의 것부터 본다. }
  LObj := nil;
  for var LMethod in LType.GetMethods do
  begin
    if LMethod.IsConstructor and (Length(LMethod.GetParameters) = 0) then
    begin
      LObj := LMethod.Invoke(TRttiInstanceType(LType).MetaclassType, []).AsObject;
      Break;
    end;
  end;

  if LObj = nil then
  begin
    LObj := TRttiInstanceType(LType).MetaclassType.Create;
  end;

  try
    SetFields(LType, LObj, AJson);
  except
    LObj.Free;
    raise;
  end;

  Result := LObj;
end;

{$ENDREGION}

{$REGION 'TJsonMapper — public'}

class function TJsonMapper.ObjectToJson(AObject: TObject): TJsonObject;
var
  LValue: TValue;
begin
  Result := TJsonObject.Create;
  if not Assigned(AObject) then
  begin
    Exit;
  end;

  try
    TValue.Make(@AObject, AObject.ClassInfo, LValue);
    SerializeInto(Result, LValue);
  except
    Result.Free;
    raise;
  end;
end;

class function TJsonMapper.ToJson<T>(const AValue: T): TJsonObject;
begin
  Result := TJsonObject.Create;
  try
    SerializeInto(Result, TValue.From<T>(AValue));
  except
    Result.Free;
    raise;
  end;
end;

class function TJsonMapper.ToJsonString<T>(const AValue: T; const APretty: Boolean): string;
begin
  var LObj := ToJson<T>(AValue);
  try
    Result := LObj.ToJSON(not APretty);
  finally
    LObj.Free;
  end;
end;

class function TJsonMapper.FromJson<T>(const AJson: TJsonObject): T;
var
  LValue: TValue;
begin
  case PTypeInfo(TypeInfo(T))^.Kind of
  tkRecord:
    LValue := DeserializeRecord(TypeInfo(T), AJson);
  tkClass:
    LValue := DeserializeClass(TypeInfo(T), AJson);
  else
    raise EJsonMap.Create(SFromJsonTMustBeRecordOrClass);
  end;

  Result := LValue.AsType<T>;
end;

class function TJsonMapper.FromJson<T>(const AJsonStr: string): T;
begin
  var LBase := TJsonObject.Parse(AJsonStr);
  try
    if not (LBase is TJsonObject) then
      raise EJsonMap.Create(SFromJsonRootNotObject);

    Result := FromJson<T>(TJsonObject(LBase));
  finally
    LBase.Free;
  end;
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  JsonMapperResStrings: array[0..3] of TResStringItem;

initialization
  JsonMapperResStrings[0].Res := @SJsonSerializeRecursionDepthExceeded; JsonMapperResStrings[0].Name := 'SJsonSerializeRecursionDepthExceeded';
  JsonMapperResStrings[1].Res := @SJsonRequiredFieldMissing; JsonMapperResStrings[1].Name := 'SJsonRequiredFieldMissing';
  JsonMapperResStrings[2].Res := @SFromJsonTMustBeRecordOrClass; JsonMapperResStrings[2].Name := 'SFromJsonTMustBeRecordOrClass';
  JsonMapperResStrings[3].Res := @SFromJsonRootNotObject; JsonMapperResStrings[3].Name := 'SFromJsonRootNotObject';
  RegisterLangStrings('System.JsonMapper', JsonMapperResStrings);

finalization
  UnregisterLangStrings(JsonMapperResStrings);

end.
