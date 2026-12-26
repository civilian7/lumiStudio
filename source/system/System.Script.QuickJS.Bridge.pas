unit System.Script.QuickJS.Bridge;

/// <summary>
///   RTTI 기반 Delphi ↔ QuickJS 자동 바인딩 브릿지
/// </summary>
/// <remarks>
///   Delphi 클래스를 JS에서 new ClassName()으로 생성하고,
///   public 메서드 호출 및 published 프로퍼티 접근이 가능하도록 한다.
///   대상 클래스에 {$RTTI EXPLICIT METHODS([vcPublic]) PROPERTIES([vcPublished])} 필요.
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Rtti,
  System.TypInfo,
  System.Script.QuickJS.Api,
  System.Script.QuickJS.Events;
{$ENDREGION}

resourcestring
  SBridgeWrapObjectAutoRegisterFailed = 'WrapObject: %s 클래스 자동 등록 실패';
  SBridgeObjectDestroyed = '이미 해제된 Delphi 객체에 접근했습니다';
  SBridgeUnsupportedDelphiToJSType = '지원하지 않는 Delphi→JS 타입 변환입니다: %s';
  SBridgeJSToIntegerFailed = 'JS 값을 Integer 로 변환할 수 없습니다';
  SBridgeJSToInt64Failed = 'JS 값을 Int64 로 변환할 수 없습니다';
  SBridgeJSToFloatFailed = 'JS 값을 실수로 변환할 수 없습니다';
  SBridgeJSToStringFailed = 'JS 값을 문자열로 변환할 수 없습니다';
  SBridgeJSToEnumFailed = 'JS 값을 열거형으로 변환할 수 없습니다';
  SBridgeEnumValueOutOfRange = '열거형 %s 범위(%d..%d)를 벗어난 값: %d';
  SBridgeUnsupportedJSToDelphiType = '지원하지 않는 JS→Delphi 타입 변환입니다: %s';

type
  /// <summary>래퍼가 가리키는 인스턴스의 소유자. <c>boJSOwned</c> 는 JS 쪽 GC 때 해제되고, <c>boDelphiOwned</c> 는 Delphi 쪽이 해제한다.</summary>
  TBridgeOwnership = (boJSOwned, boDelphiOwned);

  TBridgeClassInfo = class;

  PBridgeOpaqueData = ^TBridgeOpaqueData;
  /// <summary>JS 래퍼 객체가 쥐는 opaque 데이터. 인스턴스·클래스 정보·소유권과 래퍼를 만든 컨텍스트를 담는다.</summary>
  TBridgeOpaqueData = record
    Instance: TObject;
    ClassInfo: TBridgeClassInfo;
    Ownership: TBridgeOwnership;
    { 래퍼를 만든 컨텍스트 — BridgeFinalizer 가 아이덴티티 맵에서 자신을
      제거할 때 필요. 파이널라이저는 PJSRuntime 만 받기 때문에 보관한다. }
    Ctx: PJSContext;
  end;

  /// <summary>공개 메서드 하나의 RTTI 정보와 인자 개수.</summary>
  TBridgeMethodInfo = record
    Name: UTF8String;
    RttiMethod: TRttiMethod;
    ParamCount: Integer;
  end;

  /// <summary>공개 속성 하나의 RTTI 정보와 읽기 전용 여부.</summary>
  TBridgePropertyInfo = record
    Name: UTF8String;
    RttiProperty: TRttiProperty;
    IsReadOnly: Boolean;
  end;

  /// <summary>같은 이름의 메서드 오버로드를 묶는다. <c>MaxParamCount</c> 는 그중 가장 많은 인자 수다.</summary>
  TBridgeMethodGroup = record
    Name: UTF8String;
    MethodIndices: TArray<Integer>;
    MaxParamCount: Integer;
  end;

  /// <summary>
  ///   등록된 클래스 하나의 메타데이터
  /// </summary>
  TBridgeClassInfo = class
    FClassName: UTF8String;
    FClassDef: JSClassDef;
    FClassID: JSClassID;
    FClassIndex: Integer;
    FRttiType: TRttiInstanceType;
    FDelphiClass: TClass;
    FConstructor: TRttiMethod;
    FMethods: TArray<TBridgeMethodInfo>;
    FMethodGroups: TArray<TBridgeMethodGroup>;
    FProperties: TArray<TBridgePropertyInfo>;
  end;

  /// <summary>
  ///   아이덴티티 맵의 키 — (컨텍스트, 인스턴스) 쌍
  /// </summary>
  TBridgeIdentityKey = record
    Ctx: PJSContext;
    Instance: TObject;
  end;

  /// <summary>클래스 정보의 키 — (런타임, Delphi 클래스) 쌍.</summary>
  TBridgeClassKey = record
    Runtime: PJSRuntime;
    DelphiClass: TClass;
  end;

  /// <summary>클래스 정보의 키 — (런타임, JS 클래스 ID) 쌍.</summary>
  /// <remarks>주의: ID 를 포인터 폭으로 담는다. 좁은 필드를 두면 레코드에 채움 바이트가 생겨 해시가 어긋난다.</remarks>
  TBridgeClassIDKey = record
    Runtime: PJSRuntime;
    ClassID: NativeUInt;
  end;

  /// <summary>
  ///   RTTI 기반 Delphi ↔ JS 브릿지 (class procedure API)
  /// </summary>
  TQuickJSBridge = class
  private
    class var FRttiCtx: TRttiContext;
    { 주의: 클래스 등록은 <b>런타임마다</b> 따로다. JS 클래스 ID 는 런타임 안에서만 뜻이 있고
      런타임끼리 번호가 겹친다 — 키에 런타임을 넣지 않으면 두 번째 런타임이 첫 런타임의
      ID 로 객체를 만들다 죽는다. }
    class var FClassMap: TObjectDictionary<TBridgeClassKey, TBridgeClassInfo>;
    class var FClassIDMap: TDictionary<TBridgeClassIDKey, TBridgeClassInfo>;
    { 생성자 콜백의 magic 이 이 목록의 위치다. 런타임이 사라지면 자리를 nil 로 비운다(위치를 당기지 않는다). }
    class var FClassList: TList<TBridgeClassInfo>;

    class function  FindClassInfo(ARuntime: PJSRuntime; AClass: TClass; out AInfo: TBridgeClassInfo): Boolean;
    class function  FindClassInfoByID(ARuntime: PJSRuntime; AClassID: JSClassID; out AInfo: TBridgeClassInfo): Boolean;
    { 아이덴티티 맵 — 같은 (컨텍스트, Delphi 인스턴스) 조합은 정확히 하나의
      JS 래퍼만 갖는다. 동일 인스턴스가 boJSOwned 로 생성된 뒤 DelphiToJS 를
      통해 다시 반환될 때 두 번째 boDelphiOwned 래퍼가 생기는 것을 방지한다.
      두 래퍼가 생기면 boJSOwned 래퍼의 BridgeFinalizer 가 인스턴스를 Free 하고
      나머지 래퍼가 댕글링 → use-after-free / double-free 가 된다. }
    class var FIdentityMap: TDictionary<TBridgeIdentityKey, JSValue>;

    class procedure BuildMethodGroups(AClassInfo: TBridgeClassInfo);
    class function  FindConstructor(ARttiType: TRttiInstanceType): TRttiMethod;
    class function  ThrowDelphiException(ACtx: PJSContext; E: Exception): JSValue;
  public
    /// <summary>RTTI 컨텍스트와 클래스·래퍼 맵을 만든다.</summary>
    class procedure Initialize;
    /// <summary>맵과 RTTI 컨텍스트를 해제한다. 이미 해제된 맵은 건너뛴다.</summary>
    class procedure Finalize;

    /// <summary>
    ///   아이덴티티 맵에서 (컨텍스트, 인스턴스) 에 등록된 래퍼를 제거한다.
    ///   Delphi 객체를 Free 하기 전에 호출해, 컨텍스트에 남은 래퍼가 해제된
    ///   인스턴스를 가리키는 use-after-free 를 방지한다.
    /// </summary>
    class procedure ForgetWrapper(ACtx: PJSContext; AInstance: TObject);

    /// <summary>
    ///   지정한 컨텍스트에 등록된 모든 래퍼 아이덴티티 엔트리와 이벤트 바인딩을
    ///   제거한다. <b>컨텍스트를 해제하기 직전</b>에 호출하는 것을 계약으로 한다.
    /// </summary>
    /// <remarks>
    ///   컨텍스트가 죽으면 그 컨텍스트에서 만든 JS 래퍼가 (JS_FreeContext/GC 시점에)
    ///   파이널라이즈되는데, 이때 래퍼의 opaque 가 가리키는 Delphi 인스턴스가 이미
    ///   해제됐으면 <c>BridgeFinalizer</c>/<c>BridgeGCMark</c> 가 그 죽은 포인터로
    ///   이벤트 매니저(TObject 키 딕셔너리)를 조회하다가 <c>GetHashCode_Class</c> 에서
    ///   use-after-free 가 된다. 컨텍스트 해제 전에 이 함수로 해당 컨텍스트의 엔트리를
    ///   선제거하고 이벤트 바인딩(컨텍스트가 아직 살아있을 때 JS 참조 해제)을 정리한다.
    ///   아이덴티티 맵의 JSValue 는 '빌린(borrowed)' 참조이므로(WrapObject 가 dup 없이
    ///   저장) 여기서 <c>JS_FreeValue</c> 하지 않는다 — 하면 이중 해제가 된다.
    /// </remarks>
    /// <param name="ACtx">해제 예정인 QuickJS 컨텍스트 핸들.</param>
    class procedure ForgetContext(ACtx: PJSContext);

    /// <summary>
    ///   런타임에 클래스를 등록한다 (1회)
    /// </summary>
    /// <param name="ARuntime">
    ///   QuickJS 런타임 핸들
    /// </param>
    /// <param name="AClass">
    ///   등록할 Delphi 클래스
    /// </param>
    class procedure RegisterClass(ARuntime: PJSRuntime; AClass: TClass);

    /// <summary>
    ///   컨텍스트에 프로토타입과 생성자를 설치한다
    /// </summary>
    /// <param name="ACtx">
    ///   QuickJS 컨텍스트 핸들
    /// </param>
    /// <param name="AClass">
    ///   설치할 Delphi 클래스
    /// </param>
    class procedure InstallClass(ACtx: PJSContext; AClass: TClass);

    /// <summary>
    ///   기존 Delphi 객체를 JS 값으로 래핑한다
    /// </summary>
    /// <param name="ACtx">
    ///   QuickJS 컨텍스트 핸들
    /// </param>
    /// <param name="AInstance">
    ///   래핑할 Delphi 객체
    /// </param>
    /// <param name="AOwnership">
    ///   소유권 모드 (기본: boDelphiOwned)
    /// </param>
    /// <returns>
    ///   JS 객체 값
    /// </returns>
    class function WrapObject(ACtx: PJSContext; AInstance: TObject; AOwnership: TBridgeOwnership = boDelphiOwned): JSValue;

    /// <summary>Delphi 쪽에서 해제하는(해제한) 인스턴스의 JS 래퍼를 모두 무효로 만든다.</summary>
    /// <remarks>
    ///   무효가 된 래퍼의 메서드·프로퍼티를 스크립트가 쓰면 해제된 메모리 대신 JS 예외가 난다.
    ///   TComponent 는 해제될 때 자동으로 불린다. 그 밖의 객체(TStrings 등)는 통지가 없으므로
    ///   스크립트가 래퍼를 쥐고 있을 수 있으면 해제하는 쪽이 직접 부른다.
    ///   주의: 부르지 않으면 같은 주소에 들어선 다른 객체가 옛 래퍼(옛 클래스의 메서드 표)로 불린다.
    /// </remarks>
    class procedure InvalidateInstance(AInstance: TObject);

    /// <summary>런타임에 등록한 클래스 정보를 버린다. 런타임을 해제한 뒤에 부른다.</summary>
    /// <remarks>
    ///   주의: 부르지 않으면 같은 주소에 새 런타임이 생겼을 때 옛 런타임의 클래스 ID 를 그대로 쓴다.
    ///   <c>TQuickJSRuntime</c> 은 소멸자에서 스스로 부른다.
    /// </remarks>
    class procedure ForgetRuntime(ARuntime: PJSRuntime);

    /// <summary>
    ///   Delphi TValue를 JS 값으로 변환한다
    /// </summary>
    class function DelphiToJS(ACtx: PJSContext; const AValue: TValue): JSValue;

    /// <summary>
    ///   JS 값을 Delphi TValue로 변환한다
    /// </summary>
    class function JSToDelphi(ACtx: PJSContext; AValue: JSValue; ARttiType: TRttiType): TValue;
  end;

// ---------------------------------------------------------------------------
//  5개 cdecl 콜백 (unit-level)
// ---------------------------------------------------------------------------

/// <summary>JS 의 <c>new</c> 로 Delphi 클래스 래퍼를 만드는 cdecl 콜백.</summary>
function  BridgeConstructor(ctx: PJSContext; new_target: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;
/// <summary>JS 에서 Delphi 메서드를 호출하는 cdecl 콜백.</summary>
function  BridgeMethodDispatch(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;
/// <summary>JS 에서 Delphi 속성을 읽는 cdecl 콜백.</summary>
function  BridgePropertyGetter(ctx: PJSContext; this_val: JSValueConst; magic: Integer): JSValue; cdecl;
/// <summary>JS 에서 Delphi 속성에 값을 쓰는 cdecl 콜백.</summary>
function  BridgePropertySetter(ctx: PJSContext; this_val: JSValueConst; val: JSValueConst; magic: Integer): JSValue; cdecl;
/// <summary>JS 래퍼가 GC 될 때 호출되는 cdecl 콜백. <c>boJSOwned</c> 인스턴스는 여기서 해제한다.</summary>
procedure BridgeFinalizer(rt: PJSRuntime; val: JSValueConst); cdecl;
/// <summary>래퍼가 이벤트 바인딩을 통해 쥔 JS 값을 GC 에 표시하는 cdecl 콜백.</summary>
procedure BridgeGCMark(rt: PJSRuntime; val: JSValueConst; mark_func: Pointer); cdecl;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Utils,
  System.Lang;
{$ENDREGION}

type
  /// <summary>래핑한 TComponent 의 해제 통지를 받아 래퍼를 무효로 만든다.</summary>
  TBridgeSentinel = class(TComponent)
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  end;

var
  GBridgeSentinel: TBridgeSentinel;

procedure TBridgeSentinel.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  if Operation = opRemove then
    TQuickJSBridge.InvalidateInstance(AComponent);
end;

// ---------------------------------------------------------------------------
//  argv 접근 헬퍼
// ---------------------------------------------------------------------------

function GetArgv(argv: PJSValueConst; AIndex: Integer): JSValue; inline;
begin
  Result := PJSValueArray(argv)^[AIndex];
end;

// ---------------------------------------------------------------------------
//  오버로드 해소 — 인자 타입 적합도 점수
// ---------------------------------------------------------------------------

const
  { 변환 자체가 불가능한 조합에 주는 페널티. 이 값 이하이면 후보에서 제외한다. }
  SCORE_INCOMPATIBLE = -100;

/// <summary>
///   JS 인자 하나가 주어진 Delphi 파라미터 타입에 얼마나 잘 맞는지 점수화한다.
///   정확히 맞으면 2, 변환 가능하면 1/0, 사실상 불가능하면 SCORE_INCOMPATIBLE.
/// </summary>
function ArgTypeScore(AArg: JSValue; AParamType: TRttiType): Integer;
begin
  if AParamType = nil then
    Exit(0);

  case AParamType.TypeKind of
  tkInteger, tkInt64, tkFloat:
    begin
      if JS_IsNumber(AArg) then
        Result := 2
      else
      if JS_IsBool(AArg) then
        Result := 1
      else
      if JS_IsString(AArg) then
        Result := 0
      else
        Result := SCORE_INCOMPATIBLE;
    end;
  tkString, tkLString, tkWString, tkUString, tkChar, tkWChar:
    begin
      if JS_IsString(AArg) then
        Result := 2
      else
      if JS_IsNumber(AArg) or JS_IsBool(AArg) then
        Result := 1
      else
      if JS_IsNull_(AArg) or JS_IsUndefined_(AArg) then
        Result := 0
      else
        Result := SCORE_INCOMPATIBLE;
    end;
  tkEnumeration:
    begin
      if AParamType.Handle = TypeInfo(Boolean) then
      begin
        if JS_IsBool(AArg) then
          Result := 2
        else
          Result := 0;
      end
      else
      if JS_IsNumber(AArg) then
        Result := 2
      else
        Result := SCORE_INCOMPATIBLE;
    end;
  tkClass:
    begin
      if JS_IsObject_(AArg) then
        Result := 2
      else
      if JS_IsNull_(AArg) or JS_IsUndefined_(AArg) then
        Result := 1
      else
        Result := SCORE_INCOMPATIBLE;
    end;
  else
    Result := 0;
  end;
end;

// ---------------------------------------------------------------------------
//  TQuickJSBridge — 초기화/해제
// ---------------------------------------------------------------------------

class procedure TQuickJSBridge.Initialize;
begin
  FRttiCtx := TRttiContext.Create;
  FClassMap := TObjectDictionary<TBridgeClassKey, TBridgeClassInfo>.Create([doOwnsValues]);
  FClassIDMap := TDictionary<TBridgeClassIDKey, TBridgeClassInfo>.Create;
  FClassList := TList<TBridgeClassInfo>.Create;
  FIdentityMap := TDictionary<TBridgeIdentityKey, JSValue>.Create;
  GBridgeSentinel := TBridgeSentinel.Create(nil);
end;

class procedure TQuickJSBridge.Finalize;
begin
  { FreeAndNil은 nil이면 무시 — Shutdown에서 이미 호출했으면 no-op }
  FreeAndNil(GBridgeSentinel);
  FreeAndNil(FIdentityMap);
  FreeAndNil(FClassList);
  FreeAndNil(FClassIDMap);
  FreeAndNil(FClassMap);
  FRttiCtx.Free;
end;

class procedure TQuickJSBridge.ForgetWrapper(ACtx: PJSContext; AInstance: TObject);
var
  LKey: TBridgeIdentityKey;
begin
  if (FIdentityMap = nil) or (AInstance = nil) then
    Exit;

  LKey.Ctx := ACtx;
  LKey.Instance := AInstance;
  FIdentityMap.Remove(LKey);
end;

class function TQuickJSBridge.FindClassInfo(ARuntime: PJSRuntime; AClass: TClass; out AInfo: TBridgeClassInfo): Boolean;
var
  LKey: TBridgeClassKey;
begin
  LKey.Runtime := ARuntime;
  LKey.DelphiClass := AClass;
  Result := FClassMap.TryGetValue(LKey, AInfo);
end;

class function TQuickJSBridge.FindClassInfoByID(ARuntime: PJSRuntime; AClassID: JSClassID; out AInfo: TBridgeClassInfo): Boolean;
var
  LKey: TBridgeClassIDKey;
begin
  LKey.Runtime := ARuntime;
  LKey.ClassID := NativeUInt(AClassID);
  Result := FClassIDMap.TryGetValue(LKey, AInfo);
end;

class procedure TQuickJSBridge.ForgetRuntime(ARuntime: PJSRuntime);
var
  LClassKeys: TArray<TBridgeClassKey>;
  LIDKeys: TArray<TBridgeClassIDKey>;
begin
  if (FClassMap = nil) or (ARuntime = nil) then
    Exit;

  LIDKeys := nil;
  for var LIDKey in FClassIDMap.Keys do
    if LIDKey.Runtime = ARuntime then
      LIDKeys := LIDKeys + [LIDKey];
  for var LIDKey in LIDKeys do
    FClassIDMap.Remove(LIDKey);

  LClassKeys := nil;
  for var LPair in FClassMap do
    if LPair.Key.Runtime = ARuntime then
    begin
      LClassKeys := LClassKeys + [LPair.Key];
      FClassList[LPair.Value.FClassIndex] := nil;
    end;
  for var LClassKey in LClassKeys do
    FClassMap.Remove(LClassKey);   // 값(TBridgeClassInfo)을 함께 해제한다
end;

class procedure TQuickJSBridge.InvalidateInstance(AInstance: TObject);
var
  LKeys: TArray<TBridgeIdentityKey>;
  LOpaque: PBridgeOpaqueData;
begin
  if (FIdentityMap = nil) or (AInstance = nil) then
    Exit;

  LKeys := nil;
  for var LPair in FIdentityMap do
  begin
    if LPair.Key.Instance = AInstance then
    begin
      LOpaque := PBridgeOpaqueData(JS_GetOpaque(LPair.Value, JS_GetClassID(LPair.Value)));
      if LOpaque <> nil then
        LOpaque^.Instance := nil;   // 래퍼는 남고 가리키는 것만 끊는다 — 파이널라이저는 nil 이면 해제하지 않는다

      LKeys := LKeys + [LPair.Key];
    end;
  end;

  if Length(LKeys) = 0 then
    Exit;

  for var LKey in LKeys do
    FIdentityMap.Remove(LKey);

  TQuickJSEventManager.ReleaseBindings(AInstance);
end;

class procedure TQuickJSBridge.ForgetContext(ACtx: PJSContext);
var
  LKeys: TArray<TBridgeIdentityKey>;
  LCount: Integer;
begin
  { 이 컨텍스트에 등록된 모든 아이덴티티 엔트리를 선제거한다. 엔트리의 JSValue 는
    빌린(borrowed) 참조이므로(WrapObject 는 dup 없이 저장하고, 재사용 경로에서만
    JS_DupValue 로 새 소유권을 만든다) 여기서 JS_FreeValue 하지 않는다 — 하면 이중
    해제가 된다. 실제 JS 객체는 컨텍스트 해제 시 정리되고, 그 파이널라이저의
    ForgetWrapper 는 이미 제거된 키에 대해 무해한 no-op 이 된다. }
  if FIdentityMap <> nil then
  begin
    SetLength(LKeys, FIdentityMap.Count);
    LCount := 0;
    for var LPair in FIdentityMap do
    begin
      if LPair.Key.Ctx = ACtx then
      begin
        LKeys[LCount] := LPair.Key;
        Inc(LCount);
      end;
    end;

    for var I := 0 to LCount - 1 do
      FIdentityMap.Remove(LKeys[I]);
  end;

  { 이 컨텍스트에 바인딩된 이벤트도 함께 정리한다 — 컨텍스트가 아직 살아있는 지금
    JS 함수/this 참조를 안전하게 해제한다(TEventBinding.Destroy 계약: FCtx 생존 전제). }
  TQuickJSEventManager.ForgetContext(ACtx);
end;

// ---------------------------------------------------------------------------
//  내부 헬퍼
// ---------------------------------------------------------------------------

class function TQuickJSBridge.FindConstructor(ARttiType: TRttiInstanceType): TRttiMethod;

  { 선언한 클래스가 대상 클래스에서 몇 대 위인가. 0 이면 대상 클래스가 직접 선언한 것. }
  function DeclDepth(AMethod: TRttiMethod): Integer;
  begin
    Result := 0;
    var LDeclaring := (AMethod.Parent as TRttiInstanceType).MetaclassType;
    var LClass := ARttiType.MetaclassType;
    while (LClass <> nil) and (LClass <> LDeclaring) do
    begin
      LClass := LClass.ClassParent;
      Inc(Result);
    end;
  end;

var
  LBestDepth: Integer;
  LBestParamCount: Integer;
begin
  Result := nil;
  LBestDepth := MaxInt;
  LBestParamCount := MaxInt;
  for var LMethod in ARttiType.GetMethods do
  begin
    if (LMethod.MethodKind <> mkConstructor) or not SameText(LMethod.Name, 'Create') then
      Continue;

    { 주의: 가장 <b>파생된</b> 클래스가 선언한 Create 를 고른다. 「파라미터가 가장
      적은 것」을 고르면, GetMethods 가 조상 것까지 돌려주므로 <b>언제나
      TObject.Create(인자 0개)가 이긴다</b> — 파라미터 있는 생성자를 선언한 클래스는 JS 에서
      `new X(인자)` 를 해도 인자가 통째로 버려진다. 던지지도 않아서 「객체는 만들어졌는데
      아무것도 안 하는」 상태가 된다(new TJSWebSocket(url) 로 만든 소켓의 Url 이 비어
      연결이 아예 시작되지 않는 식).
      같은 깊이에 여럿이면 파라미터가 적은 쪽을 고른다(오버로드). }
    var LDepth := DeclDepth(LMethod);
    var LCount := Length(LMethod.GetParameters);
    if (LDepth < LBestDepth) or ((LDepth = LBestDepth) and (LCount < LBestParamCount)) then
    begin
      LBestDepth := LDepth;
      LBestParamCount := LCount;
      Result := LMethod;
    end;
  end;
end;

class procedure TQuickJSBridge.BuildMethodGroups(AClassInfo: TBridgeClassInfo);
var
  LGroupIdx: Integer;
  LName: UTF8String;
  LGroup: TBridgeMethodGroup;
  LIndices: TArray<Integer>;
begin
  var LGroupMap := TDictionary<UTF8String, Integer>.Create;
  try
    for var I := 0 to Length(AClassInfo.FMethods) - 1 do
    begin
      LName := AClassInfo.FMethods[I].Name;
      if LGroupMap.TryGetValue(LName, LGroupIdx) then
      begin
        LIndices := AClassInfo.FMethodGroups[LGroupIdx].MethodIndices;
        SetLength(LIndices, Length(LIndices) + 1);
        LIndices[High(LIndices)] := I;
        AClassInfo.FMethodGroups[LGroupIdx].MethodIndices := LIndices;

        if AClassInfo.FMethods[I].ParamCount >
           AClassInfo.FMethodGroups[LGroupIdx].MaxParamCount then
          AClassInfo.FMethodGroups[LGroupIdx].MaxParamCount :=
            AClassInfo.FMethods[I].ParamCount;
      end
      else
      begin
        LGroup.Name := LName;
        SetLength(LGroup.MethodIndices, 1);
        LGroup.MethodIndices[0] := I;
        LGroup.MaxParamCount := AClassInfo.FMethods[I].ParamCount;

        LGroupIdx := Length(AClassInfo.FMethodGroups);
        SetLength(AClassInfo.FMethodGroups, LGroupIdx + 1);
        AClassInfo.FMethodGroups[LGroupIdx] := LGroup;
        LGroupMap.Add(LName, LGroupIdx);
      end;
    end;
  finally
    LGroupMap.Free;
  end;
end;

class function TQuickJSBridge.ThrowDelphiException(ACtx: PJSContext; E: Exception): JSValue;
var
  LErr: JSValue;
  LMsg: UTF8String;
begin
  LErr := JS_NewError(ACtx);
  { JS_NewError 는 OOM 시 예외 값을 반환한다 — 그 값에 프로퍼티를 설정하거나
    다시 Throw 하면 undefined behavior 이므로 JS_ThrowOutOfMemory 로 폴백한다. }
  if JS_IsException_(LErr) then
  begin
    Result := JS_ThrowOutOfMemory(ACtx);
    Exit;
  end;

  LMsg := UTF8String(E.Message);
  JS_SetPropertyStr(ACtx, LErr, 'message', JS_NewStringLen(ACtx, PAnsiChar(LMsg), NativeUInt(Length(LMsg))));
  Result := JS_Throw(ACtx, LErr);
end;

// ---------------------------------------------------------------------------
//  RegisterClass
// ---------------------------------------------------------------------------

class procedure TQuickJSBridge.RegisterClass(ARuntime: PJSRuntime; AClass: TClass);
var
  LRttiType: TRttiType;
  LInstType: TRttiInstanceType;
  LClassInfo: TBridgeClassInfo;
  LMethodInfo: TBridgeMethodInfo;
  LPropInfo: TBridgePropertyInfo;
  LSeenNames: TDictionary<string, Boolean>;
  LName: string;
  LClassKey: TBridgeClassKey;
  LIDKey: TBridgeClassIDKey;
begin
  if FindClassInfo(ARuntime, AClass, LClassInfo) then
    Exit;

  LRttiType := FRttiCtx.GetType(AClass);
  if not (LRttiType is TRttiInstanceType) then
    raise Exception.CreateFmt('RegisterClass: %s is not a class type', [AClass.ClassName]);

  LInstType := TRttiInstanceType(LRttiType);

  LClassInfo := TBridgeClassInfo.Create;
  LClassInfo.FClassName := UTF8String(AClass.ClassName);
  LClassInfo.FDelphiClass := AClass;
  LClassInfo.FRttiType := LInstType;
  LClassInfo.FClassID := 0;

  JS_NewClassID(ARuntime, @LClassInfo.FClassID);

  LClassInfo.FClassDef.class_name := PAnsiChar(LClassInfo.FClassName);
  LClassInfo.FClassDef.finalizer := @BridgeFinalizer;
  { gc_mark — JS래퍼가 (이벤트 바인딩 경유) 보유한 JS 함수/this 를 GC 에 알려
    순환 참조를 추적·수집하게 한다. nil 이면 순환이 회수되지 않아 누수된다. }
  LClassInfo.FClassDef.gc_mark := @BridgeGCMark;
  LClassInfo.FClassDef.call := nil;
  LClassInfo.FClassDef.exotic := nil;

  JS_NewClass(ARuntime, LClassInfo.FClassID, @LClassInfo.FClassDef);

  // 생성자 탐색
  LClassInfo.FConstructor := FindConstructor(LInstType);

  // public 메서드 스캔 (상속 포함, 자식 클래스 우선)
  LSeenNames := TDictionary<string, Boolean>.Create;
  try
    for var LMethod in LInstType.GetMethods do
    begin
      if (LMethod.Visibility = mvPublic) and (LMethod.MethodKind in [mkFunction, mkProcedure]) then
      begin
        LName := LMethod.Name;

        // 오버로드가 아닌 단순 중복(상속 재선언)은 자식 것만 사용
        if LSeenNames.ContainsKey(LName) then
          Continue;

        LSeenNames.AddOrSetValue(LName, True);

        LMethodInfo.Name := UTF8String(LName);
        LMethodInfo.RttiMethod := LMethod;
        LMethodInfo.ParamCount := Length(LMethod.GetParameters);

        SetLength(LClassInfo.FMethods, Length(LClassInfo.FMethods) + 1);
        LClassInfo.FMethods[High(LClassInfo.FMethods)] := LMethodInfo;
      end;
    end;
  finally
    LSeenNames.Free;
  end;

  // 메서드 그룹 빌드
  BuildMethodGroups(LClassInfo);

  // published 프로퍼티 스캔 (상속 포함, 자식 클래스 우선)
  LSeenNames := TDictionary<string, Boolean>.Create;
  try
    for var LProp in LInstType.GetProperties do
    begin
      { published 만 노출하면 TStrings.Text 같은 public 프로퍼티가 빠져
        JS 대입이 own-property 로 새도잉(조용한 무동작)된다 — public 포함 }
      if LProp.Visibility in [mvPublic, mvPublished] then
      begin
        LName := LProp.Name;

        if LSeenNames.ContainsKey(LName) then
          Continue;

        LSeenNames.AddOrSetValue(LName, True);

        LPropInfo.Name := UTF8String(LName);
        LPropInfo.RttiProperty := LProp;
        LPropInfo.IsReadOnly := not LProp.IsWritable;

        SetLength(LClassInfo.FProperties, Length(LClassInfo.FProperties) + 1);
        LClassInfo.FProperties[High(LClassInfo.FProperties)] := LPropInfo;
      end;
    end;
  finally
    LSeenNames.Free;
  end;

  { 노출할 멤버가 하나도 없으면 대상 클래스에 RTTI 지시어가 빠졌을 가능성이
    높다. 조용히 빈 클래스를 등록하면 JS 에서 메서드/프로퍼티가 사라진 것처럼
    보이므로 경고를 남긴다. }
  if (Length(LClassInfo.FMethods) = 0) and (Length(LClassInfo.FProperties) = 0) then
    ODS('[Bridge] 경고: %s 에 노출할 public 메서드/published 프로퍼티가 없습니다. '
      + '{$RTTI EXPLICIT METHODS([vcPublic]) PROPERTIES([vcPublished])} 지시어를 확인하세요.',
      [AClass.ClassName]);

  LClassInfo.FClassIndex := FClassList.Count;
  LClassKey.Runtime := ARuntime;
  LClassKey.DelphiClass := AClass;
  LIDKey.Runtime := ARuntime;
  LIDKey.ClassID := NativeUInt(LClassInfo.FClassID);
  FClassMap.Add(LClassKey, LClassInfo);
  FClassIDMap.Add(LIDKey, LClassInfo);
  FClassList.Add(LClassInfo);
end;

// ---------------------------------------------------------------------------
//  InstallClass
// ---------------------------------------------------------------------------

/// <summary>
///   첫 글자가 ASCII 대문자면 소문자로 바꾼 이름을 반환 (PascalCase → camelCase).
/// </summary>
function CamelCaseFirst(const AName: UTF8String): UTF8String;
begin
  Result := AName;
  if (Length(Result) > 0) and (Result[1] >= 'A') and (Result[1] <= 'Z') then
    Result[1] := AnsiChar(Ord(Result[1]) + 32);
end;

class procedure TQuickJSBridge.InstallClass(ACtx: PJSContext; AClass: TClass);
var
  LClassInfo: TBridgeClassInfo;
  LProto: JSValue;
  LCtor: JSValue;
  LGlobal: JSValue;
  LAtom: JSAtom;
  LGetter, LSetter: JSValue;
  LCamel: UTF8String;
begin
  if not FindClassInfo(JS_GetRuntime(ACtx), AClass, LClassInfo) then
    raise Exception.CreateFmt('InstallClass: %s is not registered', [AClass.ClassName]);

  LProto := JS_NewObject(ACtx);

  // 메서드 그룹 설치 — 원본 이름 + camelCase 별칭
  for var I := 0 to Length(LClassInfo.FMethodGroups) - 1 do
  begin
    JS_SetPropertyStr(ACtx, LProto,
      PAnsiChar(LClassInfo.FMethodGroups[I].Name),
      JS_NewCFunction2(ACtx, TJSCFunction(@BridgeMethodDispatch),
        PAnsiChar(LClassInfo.FMethodGroups[I].Name),
        LClassInfo.FMethodGroups[I].MaxParamCount,
        JS_CFUNC_generic_magic, I));

    { camelCase 별칭 — JS 관용에 맞춰 첫 글자 소문자 이름으로도 설치.
      원본(PascalCase) 이름도 유지하므로 하위 호환. 동일 magic=I 로 디스패치. }
    LCamel := CamelCaseFirst(LClassInfo.FMethodGroups[I].Name);
    if LCamel <> LClassInfo.FMethodGroups[I].Name then
      JS_SetPropertyStr(ACtx, LProto, PAnsiChar(LCamel),
        JS_NewCFunction2(ACtx, TJSCFunction(@BridgeMethodDispatch),
          PAnsiChar(LCamel),
          LClassInfo.FMethodGroups[I].MaxParamCount,
          JS_CFUNC_generic_magic, I));
  end;

  // 프로퍼티 설치
  for var I := 0 to Length(LClassInfo.FProperties) - 1 do
  begin
    LAtom := JS_NewAtom(ACtx, PAnsiChar(LClassInfo.FProperties[I].Name));

    LGetter := JS_NewCFunction2(ACtx, TJSCFunction(@BridgePropertyGetter), PAnsiChar(LClassInfo.FProperties[I].Name), 0, JS_CFUNC_getter_magic, I);

    if LClassInfo.FProperties[I].IsReadOnly then
      LSetter := JS_UNDEFINED
    else
      LSetter := JS_NewCFunction2(ACtx, TJSCFunction(@BridgePropertySetter), PAnsiChar(LClassInfo.FProperties[I].Name), 1, JS_CFUNC_setter_magic, I);

    JS_DefinePropertyGetSet(ACtx, LProto, LAtom, LGetter, LSetter,
      JS_PROP_CONFIGURABLE);

    JS_FreeAtom(ACtx, LAtom);
  end;

  JS_SetClassProto(ACtx, LClassInfo.FClassID, JS_DupValue(ACtx, LProto));

  // 생성자를 global에 설치
  LCtor := JS_NewCFunction2(ACtx, TJSCFunction(@BridgeConstructor), PAnsiChar(LClassInfo.FClassName), 0, JS_CFUNC_constructor_magic, LClassInfo.FClassIndex);

  // 생성자의 prototype 프로퍼티에 proto 연결
  JS_SetPropertyStr(ACtx, LCtor, 'prototype', LProto);

  LGlobal := JS_GetGlobalObject(ACtx);
  JS_SetPropertyStr(ACtx, LGlobal, PAnsiChar(LClassInfo.FClassName), LCtor);
  JS_FreeValue(ACtx, LGlobal);
end;

// ---------------------------------------------------------------------------
//  WrapObject
// ---------------------------------------------------------------------------

class function TQuickJSBridge.WrapObject(ACtx: PJSContext; AInstance: TObject; AOwnership: TBridgeOwnership): JSValue;
var
  LClassInfo: TBridgeClassInfo;
  LOpaque: PBridgeOpaqueData;
  LProto: JSValue;
  LKey: TBridgeIdentityKey;
  LExisting: JSValue;
begin
  if AInstance = nil then
  begin
    Result := JS_NULL;
    Exit;
  end;

  if not FindClassInfo(JS_GetRuntime(ACtx), AInstance.ClassType, LClassInfo) then
  begin
    { 미등록 클래스는 자동 등록한다 — 프로퍼티 체인(예: Memo1.Lines → TMemoStrings)이
      반환하는 내부/파생 클래스를 호출자가 일일이 수동 등록할 수 없다 }
    RegisterClass(JS_GetRuntime(ACtx), AInstance.ClassType);
    if not FindClassInfo(JS_GetRuntime(ACtx), AInstance.ClassType, LClassInfo) then
      raise Exception.Create(SRes(@SBridgeWrapObjectAutoRegisterFailed, [AInstance.ClassName]));
  end;

  { 아이덴티티 맵 — 이미 이 (컨텍스트, 인스턴스) 에 래퍼가 있으면 그것을
    재사용한다. 기존 래퍼의 소유권(특히 boJSOwned)을 그대로 유지하여, 새
    boDelphiOwned 래퍼가 중복 생성되며 double-free 가 나는 것을 막는다.
    JS_DupValue 로 참조 카운트를 올려 호출자가 안전하게 Free 할 수 있게 한다. }
  LKey.Ctx := ACtx;
  LKey.Instance := AInstance;
  if (FIdentityMap <> nil) and FIdentityMap.TryGetValue(LKey, LExisting) then
  begin
    Result := JS_DupValue(ACtx, LExisting);
    Exit;
  end;

  { 이 컨텍스트에 프로토타입(접근자)이 아직 설치되지 않았다면 자동 설치 —
    없으면 JS 프로퍼티 대입이 own-property 로 새도잉되어 Delphi 객체에 반영되지 않는다 }
  LProto := JS_GetClassProto(ACtx, LClassInfo.FClassID);
  if JS_IsNull_(LProto) or JS_IsUndefined_(LProto) then
  begin
    JS_FreeValue(ACtx, LProto);
    InstallClass(ACtx, AInstance.ClassType);
    LProto := JS_GetClassProto(ACtx, LClassInfo.FClassID);
  end;

  Result := JS_NewObjectProtoClass(ACtx, LProto, LClassInfo.FClassID);
  JS_FreeValue(ACtx, LProto);

  New(LOpaque);
  LOpaque^.Instance := AInstance;
  LOpaque^.ClassInfo := LClassInfo;
  LOpaque^.Ownership := AOwnership;
  LOpaque^.Ctx := ACtx;
  JS_SetOpaque(Result, LOpaque);

  { 래퍼 등록 — BridgeFinalizer 에서 ForgetWrapper 로 제거된다. }
  if FIdentityMap <> nil then
    FIdentityMap.AddOrSetValue(LKey, Result);

  { 주의: Delphi 가 인스턴스를 해제해도 래퍼는 스크립트가 쥔 채 남는다. 해제 통지를 받아
    래퍼를 끊지 않으면 스크립트의 다음 호출이 해제된 메모리로 나간다. }
  if (AInstance is TComponent) and (GBridgeSentinel <> nil) then
    TComponent(AInstance).FreeNotification(GBridgeSentinel);
end;

// ---------------------------------------------------------------------------
//  DelphiToJS — TValue → JSValue
// ---------------------------------------------------------------------------

class function TQuickJSBridge.DelphiToJS(ACtx: PJSContext; const AValue: TValue): JSValue;
var
  LStr: UTF8String;
begin
  if AValue.IsEmpty then
  begin
    Result := JS_UNDEFINED;
    Exit;
  end;

  case AValue.Kind of
  tkInteger:
    Result := JS_NewInt32(ACtx, AValue.AsInteger);
  tkInt64:
    Result := JS_NewInt64_(ACtx, AValue.AsInt64);
  tkFloat:
    Result := JS_NewFloat64_(ACtx, AValue.AsExtended);
  tkString, tkLString, tkWString, tkUString, tkChar, tkWChar:
    begin
      LStr := UTF8String(AValue.AsString);
      Result := JS_NewStringLen(ACtx, PAnsiChar(LStr), NativeUInt(Length(LStr)));
    end;
  tkEnumeration:
    begin
      if AValue.TypeInfo = TypeInfo(Boolean) then
        Result := JS_NewBool(ACtx, AValue.AsBoolean)
      else
        Result := JS_NewInt32(ACtx, AValue.AsOrdinal);
    end;
  tkClass:
    begin
      if AValue.AsObject = nil then
        Result := JS_NULL
      else
        Result := WrapObject(ACtx, AValue.AsObject);
    end;
  else

    { 미지원 타입(set/record/array/interface/variant 등)을 조용히 undefined 로
      떨어뜨리면 데이터 손실이 은폐된다. 명시적 예외로 호출자에게 알린다. }
    raise Exception.Create(SRes(@SBridgeUnsupportedDelphiToJSType, [string(AValue.TypeInfo^.Name)]));
  end;
end;

// ---------------------------------------------------------------------------
//  JSToDelphi — JSValue → TValue
// ---------------------------------------------------------------------------

class function TQuickJSBridge.JSToDelphi(ACtx: PJSContext; AValue: JSValue; ARttiType: TRttiType): TValue;
var
  LInt: Int32;
  LInt64Val: Int64;
  LDouble: Double;
  LStr: PAnsiChar;
  LClassInfo: TBridgeClassInfo;
  LClassID: JSClassID;
  LOpaque: PBridgeOpaqueData;
begin
  if ARttiType = nil then
  begin
    Result := TValue.Empty;
    Exit;
  end;

  case ARttiType.TypeKind of
  tkInteger:
    begin
      if JS_ToInt32(ACtx, @LInt, AValue) < 0 then
        raise Exception.Create(SRes(@SBridgeJSToIntegerFailed));

      Result := TValue.From<Integer>(LInt);
    end;
  tkInt64:
    begin
      if JS_ToInt64(ACtx, @LInt64Val, AValue) < 0 then
        raise Exception.Create(SRes(@SBridgeJSToInt64Failed));

      Result := TValue.From<Int64>(LInt64Val);
    end;
  tkFloat:
    begin
      if JS_ToFloat64(ACtx, @LDouble, AValue) < 0 then
        raise Exception.Create(SRes(@SBridgeJSToFloatFailed));

      if ARttiType.Handle = TypeInfo(Single) then
        Result := TValue.From<Single>(Single(LDouble))
      else
      if ARttiType.Handle = TypeInfo(Currency) then
        Result := TValue.From<Currency>(FloatToCurr(LDouble))
      else
      if ARttiType.Handle = TypeInfo(TDateTime) then
        Result := TValue.From<TDateTime>(LDouble)
      else
        Result := TValue.From<Double>(LDouble);
    end;
  tkString, tkLString, tkWString, tkUString, tkChar, tkWChar:
    begin
      if JS_IsNull_(AValue) or JS_IsUndefined_(AValue) then
        Result := TValue.From<string>('')
      else
      begin
        LStr := JS_ToCString(ACtx, AValue);
        if LStr = nil then
          raise Exception.Create(SRes(@SBridgeJSToStringFailed));

        try
          Result := TValue.From<string>(string(UTF8String(LStr)));
        finally
          JS_FreeCString(ACtx, LStr);
        end;
      end;
    end;
  tkEnumeration:
    begin
      if ARttiType.Handle = TypeInfo(Boolean) then
        Result := TValue.From<Boolean>(JS_ToBool(ACtx, AValue) > 0)
      else
      begin
        if JS_ToInt32(ACtx, @LInt, AValue) < 0 then
          raise Exception.Create(SRes(@SBridgeJSToEnumFailed));

        { 범위 검증 — 범위 밖 정수로 enum 을 만들면 이후 case/배열 인덱스에서
          정의되지 않은 동작이 된다. }
        var LTypeData := GetTypeData(ARttiType.Handle);
        if (LInt < LTypeData.MinValue) or (LInt > LTypeData.MaxValue) then
          raise Exception.Create(SRes(@SBridgeEnumValueOutOfRange,
            [string(ARttiType.Name), LTypeData.MinValue, LTypeData.MaxValue, LInt]));

        Result := TValue.FromOrdinal(ARttiType.Handle, LInt);
      end;
    end;
  tkClass:
    begin
      if JS_IsNull_(AValue) or JS_IsUndefined_(AValue) then
        Result := TValue.From<TObject>(nil)
      else
      begin
        LClassID := JS_GetClassID(AValue);
        if FindClassInfoByID(JS_GetRuntime(ACtx), LClassID, LClassInfo) then
        begin
          LOpaque := PBridgeOpaqueData(JS_GetOpaque2(ACtx, AValue, LClassID));
          if LOpaque <> nil then
          begin
            { 주의: 다른 클래스의 객체를 받지 않는다 — 검사 없이 넘기면 Button1.PopupMenu = Edit1 이 그대로 대입돼,
              뒤에 메뉴로 쓰는 코드가 에디트의 VMT 로 호출한다. }
            if (LOpaque^.Instance <> nil) and (ARttiType is TRttiInstanceType) and
              not LOpaque^.Instance.InheritsFrom(TRttiInstanceType(ARttiType).MetaclassType) then
              raise EInvalidCast.CreateFmt('%s is not a %s', [LOpaque^.Instance.ClassName, ARttiType.Name]);

            Result := TValue.From<TObject>(LOpaque^.Instance);
          end
          else
            Result := TValue.From<TObject>(nil);
        end
        else
          Result := TValue.From<TObject>(nil);
      end;
    end;
  else
    { 미지원 파라미터/프로퍼티 타입을 TValue.Empty 로 떨어뜨리면 Invoke 시
      엉뚱한 EInvalidCast 가 나거나 빈 값으로 호출된다. 명시적으로 알린다. }
    raise Exception.Create(SRes(@SBridgeUnsupportedJSToDelphiType, [string(ARttiType.Name)]));
  end;
end;

// ---------------------------------------------------------------------------
//  BridgeConstructor (cdecl 콜백)
// ---------------------------------------------------------------------------

function BridgeConstructor(ctx: PJSContext; new_target: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;
var
  LClassInfo: TBridgeClassInfo;
  LInstance: TObject;
  LProto: JSValue;
  LObj: JSValue;
  LOpaque: PBridgeOpaqueData;
  LParams: TArray<TRttiParameter>;
  LArgs: TArray<TValue>;
  LKey: TBridgeIdentityKey;
begin
  try
    if (magic < 0) or (magic >= TQuickJSBridge.FClassList.Count) then
    begin
      Result := JS_ThrowOutOfMemory(ctx);
      Exit;
    end;

    LClassInfo := TQuickJSBridge.FClassList[magic];
    if LClassInfo = nil then
    begin
      Result := JS_ThrowOutOfMemory(ctx);
      Exit;
    end;

    if LClassInfo.FConstructor = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx,
        Exception.CreateFmt('No constructor found for %s',
          [string(LClassInfo.FClassName)]));
      Exit;
    end;

    // 생성자 파라미터 변환
    LParams := LClassInfo.FConstructor.GetParameters;
    SetLength(LArgs, Length(LParams));
    for var I := 0 to Length(LParams) - 1 do
    begin
      if I < argc then
        LArgs[I] := TQuickJSBridge.JSToDelphi(ctx, GetArgv(argv, I),
          LParams[I].ParamType)
      else
        LArgs[I] := TValue.Empty;
    end;

    LInstance := LClassInfo.FConstructor.Invoke(LClassInfo.FDelphiClass, LArgs).AsObject;

    { 인스턴스는 살아있으나 아직 JS 래퍼(opaque)에 연결되지 않았다. 이 사이에서
      실패하면 BridgeFinalizer 가 호출되지 않으므로 인스턴스를 직접 해제한다. }
    LProto := JS_GetPropertyStr(ctx, new_target, 'prototype');
    if JS_IsException_(LProto) then
    begin
      LInstance.Free;
      Result := LProto;
      Exit;
    end;

    LObj := JS_NewObjectProtoClass(ctx, LProto, LClassInfo.FClassID);
    JS_FreeValue(ctx, LProto);

    if JS_IsException_(LObj) then
    begin
      LInstance.Free;
      Result := LObj;
      Exit;
    end;

    New(LOpaque);
    LOpaque^.Instance := LInstance;
    LOpaque^.ClassInfo := LClassInfo;
    LOpaque^.Ownership := boJSOwned;
    LOpaque^.Ctx := ctx;
    JS_SetOpaque(LObj, LOpaque);

    { 스크립트가 만든 컴포넌트도 주인이 먼저 해제할 수 있다(new TButton(Panel1) 뒤 Panel1 해제): 통지를 받아
      래퍼를 끊지 않으면 스크립트의 다음 접근이 해제된 메모리로 가고, 래퍼가 걷힐 때 한 번 더 해제한다. }
    if (LInstance is TComponent) and (GBridgeSentinel <> nil) then
      TComponent(LInstance).FreeNotification(GBridgeSentinel);

    { 아이덴티티 맵 등록 — 이 인스턴스가 이후 DelphiToJS 로 다시 반환될 때
      WrapObject 가 이 boJSOwned 래퍼를 재사용하도록 한다. 두 번째
      boDelphiOwned 래퍼 생성 → double-free 를 방지. }
    if TQuickJSBridge.FIdentityMap <> nil then
    begin
      LKey.Ctx := ctx;
      LKey.Instance := LInstance;
      TQuickJSBridge.FIdentityMap.AddOrSetValue(LKey, LObj);
    end;

    Result := LObj;
  except
    on E: Exception do
      Result := TQuickJSBridge.ThrowDelphiException(ctx, E);
  end;
end;

// ---------------------------------------------------------------------------
//  BridgeMethodDispatch (cdecl 콜백)
// ---------------------------------------------------------------------------

function BridgeMethodDispatch(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;
var
  LClassID: JSClassID;
  LClassInfo: TBridgeClassInfo;
  LGroup: TBridgeMethodGroup;
  LMethodInfo: TBridgeMethodInfo;
  LOpaque: PBridgeOpaqueData;
  LParams: TArray<TRttiParameter>;
  LArgs: TArray<TValue>;
  LResult: TValue;
  LFound: Boolean;
  LBestParamCount: Integer;
begin
  try
    LClassID := JS_GetClassID(this_val);
    if not TQuickJSBridge.FindClassInfoByID(JS_GetRuntime(ctx), LClassID, LClassInfo) then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create('Unknown class in method dispatch'));
      Exit;
    end;

    if (magic < 0) or (magic >= Length(LClassInfo.FMethodGroups)) then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create('Invalid method group index'));
      Exit;
    end;

    LGroup := LClassInfo.FMethodGroups[magic];

    { 타입 기반 오버로드 해소 — argc 개 인자를 수용하는 각 후보에 대해 인자
      타입 적합도 점수를 매겨 가장 높은 점수를 선택한다. 같은 argc 의 오버로드
      (예: Foo(Integer) / Foo(string))도 실제 JS 값 타입으로 올바르게 구분된다.
      점수가 같으면 파라미터 수가 적은(=기본값 의존이 적은) 것을 택한다. }
    LFound := False;
    LBestParamCount := MaxInt;
    var LBestScore := Low(Integer);
    for var I := 0 to Length(LGroup.MethodIndices) - 1 do
    begin
      var LCand := LClassInfo.FMethods[LGroup.MethodIndices[I]];
      if LCand.ParamCount < argc then
        Continue;

      var LCandParams := LCand.RttiMethod.GetParameters;
      var LScore := 0;
      var LViable := True;
      for var J := 0 to argc - 1 do
      begin
        var LArgScore := ArgTypeScore(GetArgv(argv, J), LCandParams[J].ParamType);
        if LArgScore <= SCORE_INCOMPATIBLE then
        begin
          LViable := False;
          Break;
        end;

        LScore := LScore + LArgScore;
      end;

      if not LViable then
        Continue;

      { 누락 trailing 인자(기본값으로 채움)는 약한 페널티 — 더 정확히 일치하는
        오버로드를 선호. }
      LScore := LScore - (LCand.ParamCount - argc);

      if (LScore > LBestScore) or ((LScore = LBestScore) and (LCand.ParamCount < LBestParamCount)) then
      begin
        LMethodInfo := LCand;
        LBestScore := LScore;
        LBestParamCount := LCand.ParamCount;
        LFound := True;
      end;
    end;

    if not LFound then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx,
        Exception.CreateFmt('No overload of %s accepts %d arguments',
          [string(LGroup.Name), argc]));
      Exit;
    end;

    LOpaque := PBridgeOpaqueData(JS_GetOpaque2(ctx, this_val, LClassID));
    if LOpaque = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx,
        Exception.Create('Null opaque data in method dispatch'));
      Exit;
    end;

    if LOpaque^.Instance = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create(SRes(@SBridgeObjectDestroyed)));
      Exit;
    end;

    // 인자 변환
    LParams := LMethodInfo.RttiMethod.GetParameters;
    SetLength(LArgs, Length(LParams));
    for var I := 0 to Length(LParams) - 1 do
    begin
      if I < argc then
        LArgs[I] := TQuickJSBridge.JSToDelphi(ctx, GetArgv(argv, I), LParams[I].ParamType)
      else
      if LParams[I].ParamType <> nil then
      begin
        { 기본 파라미터 — JS 가 생략한 trailing 인자는 타입 기본값으로 채운다. }
        case LParams[I].ParamType.TypeKind of
          tkInteger, tkInt64, tkEnumeration:
            LArgs[I] := TValue.FromOrdinal(LParams[I].ParamType.Handle, 0);
          tkFloat:
            LArgs[I] := TValue.From<Double>(0);
          tkString, tkLString, tkWString, tkUString:
            LArgs[I] := TValue.From<string>('');
        else
          LArgs[I] := TValue.Empty;
        end;
      end
      else
        LArgs[I] := TValue.Empty;
    end;

    LResult := LMethodInfo.RttiMethod.Invoke(LOpaque^.Instance, LArgs);

    if LMethodInfo.RttiMethod.MethodKind = mkProcedure then
      Result := JS_UNDEFINED
    else
      Result := TQuickJSBridge.DelphiToJS(ctx, LResult);
  except
    on E: Exception do
      Result := TQuickJSBridge.ThrowDelphiException(ctx, E);
  end;
end;

// ---------------------------------------------------------------------------
//  BridgePropertyGetter (cdecl 콜백)
// ---------------------------------------------------------------------------

function BridgePropertyGetter(ctx: PJSContext; this_val: JSValueConst; magic: Integer): JSValue; cdecl;
var
  LClassID: JSClassID;
  LClassInfo: TBridgeClassInfo;
  LOpaque: PBridgeOpaqueData;
  LValue: TValue;
begin
  try
    LClassID := JS_GetClassID(this_val);
    if not TQuickJSBridge.FindClassInfoByID(JS_GetRuntime(ctx), LClassID, LClassInfo) then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create('Unknown class in property getter'));
      Exit;
    end;

    if (magic < 0) or (magic >= Length(LClassInfo.FProperties)) then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create('Invalid property index'));
      Exit;
    end;

    LOpaque := PBridgeOpaqueData(JS_GetOpaque2(ctx, this_val, LClassID));
    if LOpaque = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create('Null opaque data in property getter'));
      Exit;
    end;

    if LOpaque^.Instance = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create(SRes(@SBridgeObjectDestroyed)));
      Exit;
    end;

    var LGetPropType := LClassInfo.FProperties[magic].RttiProperty.PropertyType;
    if LGetPropType = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.CreateFmt('프로퍼티 %s 의 타입 정보(RTTI)가 없습니다', [string(LClassInfo.FProperties[magic].Name)]));
      Exit;
    end;

    // tkMethod 이벤트 프로퍼티는 바인딩된 JS 함수를 반환
    if LGetPropType.TypeKind = tkMethod then
    begin
      Result := TQuickJSEventManager.GetBoundFunction(LOpaque^.Instance, LClassInfo.FProperties[magic].RttiProperty);
      Exit;
    end;

    LValue := LClassInfo.FProperties[magic].RttiProperty.GetValue(LOpaque^.Instance);
    Result := TQuickJSBridge.DelphiToJS(ctx, LValue);
  except
    on E: Exception do
      Result := TQuickJSBridge.ThrowDelphiException(ctx, E);
  end;
end;

// ---------------------------------------------------------------------------
//  BridgePropertySetter (cdecl 콜백)
// ---------------------------------------------------------------------------

function BridgePropertySetter(ctx: PJSContext; this_val: JSValueConst; val: JSValueConst; magic: Integer): JSValue; cdecl;
var
  LClassID: JSClassID;
  LClassInfo: TBridgeClassInfo;
  LOpaque: PBridgeOpaqueData;
  LPropInfo: TBridgePropertyInfo;
  LValue: TValue;
begin
  try
    LClassID := JS_GetClassID(this_val);
    if not TQuickJSBridge.FindClassInfoByID(JS_GetRuntime(ctx), LClassID, LClassInfo) then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create('Unknown class in property setter'));
      Exit;
    end;

    if (magic < 0) or (magic >= Length(LClassInfo.FProperties)) then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx,
        Exception.Create('Invalid property index'));
      Exit;
    end;

    LPropInfo := LClassInfo.FProperties[magic];

    LOpaque := PBridgeOpaqueData(JS_GetOpaque2(ctx, this_val, LClassID));
    if LOpaque = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx,
        Exception.Create('Null opaque data in property setter'));
      Exit;
    end;

    if LOpaque^.Instance = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx, Exception.Create(SRes(@SBridgeObjectDestroyed)));
      Exit;
    end;

    if LPropInfo.RttiProperty.PropertyType = nil then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx,
        Exception.CreateFmt('프로퍼티 %s 의 타입 정보(RTTI)가 없습니다', [string(LPropInfo.Name)]));
      Exit;
    end;

    // tkMethod 이벤트 프로퍼티는 이벤트 매니저에 위임
    if LPropInfo.RttiProperty.PropertyType.TypeKind = tkMethod then
    begin
      if JS_IsNull_(val) or JS_IsUndefined_(val) then
        TQuickJSEventManager.UnbindEvent(ctx, LOpaque^.Instance, LPropInfo.RttiProperty)
      else
        TQuickJSEventManager.BindEvent(ctx, LOpaque^.Instance, LPropInfo.RttiProperty, val, this_val);
      Result := JS_UNDEFINED;
      Exit;
    end;

    if LPropInfo.IsReadOnly then
    begin
      Result := TQuickJSBridge.ThrowDelphiException(ctx,
        Exception.CreateFmt('Property %s is read-only', [string(LPropInfo.Name)]));
      Exit;
    end;

    LValue := TQuickJSBridge.JSToDelphi(ctx, val, LPropInfo.RttiProperty.PropertyType);
    LPropInfo.RttiProperty.SetValue(LOpaque^.Instance, LValue);

    Result := JS_UNDEFINED;
  except
    on E: Exception do
      Result := TQuickJSBridge.ThrowDelphiException(ctx, E);
  end;
end;

// ---------------------------------------------------------------------------
//  BridgeGCMark (cdecl 콜백)
// ---------------------------------------------------------------------------

procedure BridgeGCMark(rt: PJSRuntime; val: JSValueConst; mark_func: Pointer); cdecl;
var
  LClassID: JSClassID;
  LOpaque: PBridgeOpaqueData;
begin
  { 이 JS 래퍼가 보유한(직접은 아니고 이벤트 바인딩을 통해 간접 보유) JS 함수/
    this 값을 GC 에 마킹한다. 이로써 JS래퍼 ↔ 바인딩 순환을 GC 가 추적할 수 있다. }
  LClassID := JS_GetClassID(val);
  LOpaque := PBridgeOpaqueData(JS_GetOpaque(val, LClassID));
  if (LOpaque <> nil) and (LOpaque^.Instance <> nil) then
    TQuickJSEventManager.MarkBindings(rt, LOpaque^.Instance, mark_func);
end;

// ---------------------------------------------------------------------------
//  BridgeFinalizer (cdecl 콜백)
// ---------------------------------------------------------------------------

procedure BridgeFinalizer(rt: PJSRuntime; val: JSValueConst); cdecl;
var
  LClassID: JSClassID;
  LOpaque: PBridgeOpaqueData;
begin
  LClassID := JS_GetClassID(val);
  LOpaque := PBridgeOpaqueData(JS_GetOpaque(val, LClassID));
  if LOpaque <> nil then
  begin
    try
      if LOpaque^.Instance <> nil then
      begin
        { 아이덴티티 맵에서 이 래퍼를 먼저 제거 — 인스턴스를 Free 한 뒤 같은
          인스턴스가 (다른 경로로) 다시 래핑될 수 있고, 맵에 stale JSValue 가
          남아 있으면 WrapObject 가 이미 해제된 JS 객체를 재사용하게 된다. }
        TQuickJSBridge.ForgetWrapper(LOpaque^.Ctx, LOpaque^.Instance);

        TQuickJSEventManager.ReleaseBindings(LOpaque^.Instance);

        if LOpaque^.Ownership = boJSOwned then
          LOpaque^.Instance.Free;
      end;
    except
      on E: Exception do
        ODS('[Bridge] BridgeFinalizer error: %s', [E.Message]);
    end;
    LOpaque^.Instance := nil;
    Dispose(LOpaque);
  end;
end;

// ---------------------------------------------------------------------------
//  initialization / finalization
// ---------------------------------------------------------------------------

initialization
  TQuickJSBridge.Initialize;

finalization
  TQuickJSBridge.Finalize;

end.
