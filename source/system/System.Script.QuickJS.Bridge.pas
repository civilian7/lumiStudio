unit System.Script.QuickJS.Bridge;

/// <summary>
///   RTTI based automatic Delphi ↔ QuickJS binding bridge
/// </summary>
/// <remarks>
///   Lets Delphi classes be created in JS with new ClassName(), with public method calls and published property access.
///   The target class needs {$RTTI EXPLICIT METHODS([vcPublic]) PROPERTIES([vcPublished])}.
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
  /// <summary>Owner of the instance a wrapper points to. <c>boJSOwned</c> is freed at JS GC, <c>boDelphiOwned</c> by the Delphi side.</summary>
  TBridgeOwnership = (boJSOwned, boDelphiOwned);

  TBridgeClassInfo = class;

  PBridgeOpaqueData = ^TBridgeOpaqueData;
  /// <summary>Opaque data held by a JS wrapper object: instance, class info, ownership and the context that made it.</summary>
  TBridgeOpaqueData = record
    Instance: TObject;
    ClassInfo: TBridgeClassInfo;
    Ownership: TBridgeOwnership;
    { Context that made the wrapper: needed when BridgeFinalizer removes itself from the identity map. Kept because the
      finalizer only receives a PJSRuntime. }
    Ctx: PJSContext;
  end;

  /// <summary>RTTI information and argument count of one public method.</summary>
  TBridgeMethodInfo = record
    Name: UTF8String;
    RttiMethod: TRttiMethod;
    ParamCount: Integer;
  end;

  /// <summary>RTTI information of one public property and whether it is read-only.</summary>
  TBridgePropertyInfo = record
    Name: UTF8String;
    RttiProperty: TRttiProperty;
    IsReadOnly: Boolean;
  end;

  /// <summary>Groups method overloads of the same name. <c>MaxParamCount</c> is the largest argument count among them.</summary>
  TBridgeMethodGroup = record
    Name: UTF8String;
    MethodIndices: TArray<Integer>;
    MaxParamCount: Integer;
  end;

  /// <summary>
  ///   Metadata of one registered class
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
  ///   Key of the identity map: a (context, instance) pair
  /// </summary>
  TBridgeIdentityKey = record
    Ctx: PJSContext;
    Instance: TObject;
  end;

  /// <summary>Key of class information: a (runtime, Delphi class) pair.</summary>
  TBridgeClassKey = record
    Runtime: PJSRuntime;
    DelphiClass: TClass;
  end;

  /// <summary>Key of class information: a (runtime, JS class ID) pair.</summary>
  /// <remarks>Warning: the ID is stored at pointer width. A narrow field would add padding bytes to the record and
  /// upset the hash.</remarks>
  TBridgeClassIDKey = record
    Runtime: PJSRuntime;
    ClassID: NativeUInt;
  end;

  /// <summary>
  ///   RTTI based Delphi ↔ JS bridge (class procedure API)
  /// </summary>
  TQuickJSBridge = class
  private
    class var FRttiCtx: TRttiContext;
    { Warning: class registration is separate per runtime. JS class IDs mean something only within a runtime, and
      numbers overlap between runtimes: without the runtime in the key, a second runtime dies creating objects with the
      first one's IDs. }
    class var FClassMap: TObjectDictionary<TBridgeClassKey, TBridgeClassInfo>;
    class var FClassIDMap: TDictionary<TBridgeClassIDKey, TBridgeClassInfo>;
    { The magic of the constructor callback is the position in this list. When a runtime goes away its slot is set to nil
  (positions are not shifted). }
    class var FClassList: TList<TBridgeClassInfo>;

    class function  FindClassInfo(ARuntime: PJSRuntime; AClass: TClass; out AInfo: TBridgeClassInfo): Boolean;
    class function  FindClassInfoByID(ARuntime: PJSRuntime; AClassID: JSClassID; out AInfo: TBridgeClassInfo): Boolean;
    { Identity map: the same (context, Delphi instance) combination has exactly one JS wrapper. This prevents a second
      boDelphiOwned wrapper when an instance created as boJSOwned is returned again through DelphiToJS. With two
      wrappers, the BridgeFinalizer of the boJSOwned one Frees the instance and the other dangles → use-after-free /
      double free. }
    class var FIdentityMap: TDictionary<TBridgeIdentityKey, JSValue>;

    class procedure BuildMethodGroups(AClassInfo: TBridgeClassInfo);
    class function  FindConstructor(ARttiType: TRttiInstanceType): TRttiMethod;
    class function  ThrowDelphiException(ACtx: PJSContext; E: Exception): JSValue;
  public
    /// <summary>Creates the RTTI context and the class and wrapper maps.</summary>
    class procedure Initialize;
    /// <summary>Frees the maps and RTTI context. Maps already freed are skipped.</summary>
    class procedure Finalize;

    /// <summary>
    ///   Removes the wrapper registered for (context, instance) from the identity map. Call before Freeing a Delphi
    ///   object, preventing use-after-free by a wrapper left in a context pointing at a freed instance.
    /// </summary>
    class procedure ForgetWrapper(ACtx: PJSContext; AInstance: TObject);

    /// <summary>
    ///   Removes all wrapper identity entries and event bindings registered in the given context. By contract, call it
    ///   right before freeing the context.
    /// </summary>
    /// <remarks>
    ///   When a context dies, the JS wrappers made in it are finalized (at JS_FreeContext/GC), and if the Delphi
    ///   instance the wrapper's opaque points at is already freed, <c>BridgeFinalizer</c>/<c>BridgeGCMark</c> look up
    ///   the event manager (a TObject-keyed dictionary) with that dead pointer and hit use-after-free in
    ///   <c>GetHashCode_Class</c>. Before freeing the context, this removes that context's entries first and cleans up
    ///   event bindings (releasing JS references while the context is still alive). The JSValue in the identity map is a
    ///   'borrowed' reference (WrapObject stores it without dup), so it is not <c>JS_FreeValue</c>d here: doing so would
    ///   double free.
    /// </remarks>
    /// <param name="ACtx">Handle of the QuickJS context about to be freed.</param>
    class procedure ForgetContext(ACtx: PJSContext);

    /// <summary>
    ///   Registers a class in the runtime (once)
    /// </summary>
    /// <param name="ARuntime">
    ///   QuickJS runtime handle
    /// </param>
    /// <param name="AClass">
    ///   Delphi class to register
    /// </param>
    class procedure RegisterClass(ARuntime: PJSRuntime; AClass: TClass);

    /// <summary>
    ///   Installs the prototype and constructor in the context
    /// </summary>
    /// <param name="ACtx">
    ///   QuickJS context handle
    /// </param>
    /// <param name="AClass">
    ///   Delphi class to install
    /// </param>
    class procedure InstallClass(ACtx: PJSContext; AClass: TClass);

    /// <summary>
    ///   Wraps an existing Delphi object as a JS value
    /// </summary>
    /// <param name="ACtx">
    ///   QuickJS context handle
    /// </param>
    /// <param name="AInstance">
    ///   Delphi object to wrap
    /// </param>
    /// <param name="AOwnership">
    ///   Ownership mode (default: boDelphiOwned)
    /// </param>
    /// <returns>
    ///   JS object value
    /// </returns>
    class function WrapObject(ACtx: PJSContext; AInstance: TObject; AOwnership: TBridgeOwnership = boDelphiOwned): JSValue;

    /// <summary>Invalidates all JS wrappers of an instance being (or already) freed on the Delphi side.</summary>
    /// <remarks>
    ///   If a script uses a method or property of an invalidated wrapper, a JS exception occurs instead of access to
    ///   freed memory. Called automatically when a TComponent is freed. Other objects (TStrings etc.) give no
    ///   notification, so whoever frees them calls it directly if a script may hold a wrapper.
    ///   Warning: if not called, another object placed at the same address is called through the old wrapper (the old
    ///   class's method table).
    /// </remarks>
    class procedure InvalidateInstance(AInstance: TObject);

    /// <summary>Discards the class information registered in a runtime. Call after freeing the runtime.</summary>
    /// <remarks>
    ///   Warning: if not called, when a new runtime appears at the same address the old runtime's class IDs are used.
    ///   <c>TQuickJSRuntime</c> calls it itself in its destructor.
    /// </remarks>
    class procedure ForgetRuntime(ARuntime: PJSRuntime);

    /// <summary>
    ///   Converts a Delphi TValue to a JS value
    /// </summary>
    class function DelphiToJS(ACtx: PJSContext; const AValue: TValue): JSValue;

    /// <summary>
    ///   Converts a JS value to a Delphi TValue
    /// </summary>
    class function JSToDelphi(ACtx: PJSContext; AValue: JSValue; ARttiType: TRttiType): TValue;
  end;

// ---------------------------------------------------------------------------
//  5 cdecl callbacks (unit-level)
// ---------------------------------------------------------------------------

/// <summary>cdecl callback that makes a Delphi class wrapper for JS <c>new</c>.</summary>
function  BridgeConstructor(ctx: PJSContext; new_target: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;
/// <summary>cdecl callback that calls a Delphi method from JS.</summary>
function  BridgeMethodDispatch(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;
/// <summary>cdecl callback that reads a Delphi property from JS.</summary>
function  BridgePropertyGetter(ctx: PJSContext; this_val: JSValueConst; magic: Integer): JSValue; cdecl;
/// <summary>cdecl callback that writes a Delphi property from JS.</summary>
function  BridgePropertySetter(ctx: PJSContext; this_val: JSValueConst; val: JSValueConst; magic: Integer): JSValue; cdecl;
/// <summary>cdecl callback called when a JS wrapper is GCed. <c>boJSOwned</c> instances are freed here.</summary>
procedure BridgeFinalizer(rt: PJSRuntime; val: JSValueConst); cdecl;
/// <summary>cdecl callback that marks for GC the JS values a wrapper holds through event bindings.</summary>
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
