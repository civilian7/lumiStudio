unit System.Script.QuickJS.Events;

/// <summary>
///   Manager that dynamically binds JS functions to Delphi events (tkMethod)
/// </summary>
/// <remarks>
///   Uses TRttiInvokableType.CreateImplementation to support arbitrary event signatures at run time.
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Rtti,
  System.TypInfo,
  System.Classes,
  System.Script.QuickJS.Api;
{$ENDREGION}

type
  /// <summary>
  ///   Information of one event binding
  /// </summary>
  TEventBinding = class
  private
    FCtx: PJSContext;
    FInstance: TObject;
    FJSFunc: JSValue;
    FJSThis: JSValue;
    FMethodImpl: TMethodImplementation;
    FRttiProperty: TRttiProperty;
    { how many calls of the JS function are running through this binding }
    FCalling: Integer;
  public
    destructor Destroy; override;
  end;

  /// <summary>
  ///   What a host does around a call of a JS function set on an event: ACall makes the call (a time limit set
  ///   before it and taken off after, for one).
  /// </summary>
  TEventCallRunner = reference to procedure(const ACall: TProc);

  /// <summary>
  ///   JS function → Delphi event binding manager
  /// </summary>
  TQuickJSEventManager = class
  private
    class var FBindings: TObjectDictionary<TObject, TObjectList<TEventBinding>>;
    class var FRunners: TDictionary<PJSContext, TEventCallRunner>;
    { bindings taken off while their own handler was running: freed once it has returned }
    class var FRetired: TList<TEventBinding>;
    { takes AList[AIndex] off: freed now, or retired when its handler is running (the handler set its own event to
      another function or to null, or freed its control - the call is still inside the binding's stub) }
    class procedure Discard(AList: TObjectList<TEventBinding>; AIndex: Integer);
    class procedure FlushRetired(ACtx: PJSContext);

    class procedure EventCallback(AUserData: Pointer;  const AArgs: TArray<TValue>; out AResult: TValue);
  public
    /// <summary>
    ///   Binds a JS function to a Delphi event property
    /// </summary>
    /// <param name="ACtx">
    ///   QuickJS context
    /// </param>
    /// <param name="AInstance">
    ///   Delphi object owning the event
    /// </param>
    /// <param name="ARttiProperty">
    ///   RTTI information of the event property
    /// </param>
    /// <param name="AJSFunc">
    ///   JS function to bind
    /// </param>
    /// <param name="AJSThis">
    ///   JS this object
    /// </param>
    class procedure BindEvent(ACtx: PJSContext; AInstance: TObject; ARttiProperty: TRttiProperty; AJSFunc, AJSThis: JSValue);

    /// <summary>Invalidates the contexts of bindings left at unit finalization.</summary>
    /// <remarks>
    ///   Warning: for unit finalization only. Called at other times, JS values of later bindings are never released and
    ///   leak, with no error.
    /// </remarks>
    class procedure Finalize;

    /// <summary>
    ///   Returns the bound JS function (DupValue)
    /// </summary>
    /// <param name="AInstance">
    ///   Delphi object owning the event
    /// </param>
    /// <param name="ARttiProperty">
    ///   RTTI information of the event property
    /// </param>
    /// <returns>
    ///   The bound JS function (DupValue'd), JS_NULL if none
    /// </returns>
    class function GetBoundFunction(AInstance: TObject; ARttiProperty: TRttiProperty): JSValue;

    /// <summary>
    ///   Removes all event bindings made in the given context. Call right before freeing the context so that no bindings
    ///   hang on a dead context (the JS function/this references are released now, while the context is alive).
    ///   <c>TQuickJSBridge.ForgetContext</c> delegates to it.
    /// </summary>
    /// <param name="ACtx">Handle of the QuickJS context about to be freed.</param>
    class procedure ForgetContext(ACtx: PJSContext);

    /// <summary>
    ///   The host's runner for the event calls into ACtx (nil: none, the calls are made as they are). ForgetContext
    ///   takes it off with the context's bindings.
    /// </summary>
    /// <remarks>
    ///   Note: an event's function runs whenever the control fires it, outside the host's own Run or Eval: without a
    ///   runner nothing limits its time, and a loop that does not end hangs the program.
    /// </remarks>
    class procedure SetCallRunner(ACtx: PJSContext; const ARunner: TEventCallRunner);

    /// <summary>Creates the binding dictionary. Keys compare by object pointer value.</summary>
    class procedure Initialize;

    /// <summary>
    ///   Called in the GC mark phase. Marks the JS function/this values held by all bindings of the instance so that
    ///   QuickJS GC can trace and collect JS wrapper ↔ event binding cycles (preventing cycle leaks). Called from the
    ///   gc_mark callback of the Bridge.
    /// </summary>
    /// <param name="rt">
    ///   Runtime handle
    /// </param>
    /// <param name="AInstance">
    ///   Target Delphi object
    /// </param>
    /// <param name="AMarkFunc">
    ///   Mark function pointer the gc_mark callback received
    /// </param>
    class procedure MarkBindings(rt: PJSRuntime; AInstance: TObject; AMarkFunc: Pointer);

    /// <summary>
    ///   Removes all event bindings of a given instance
    /// </summary>
    /// <param name="AInstance">
    ///   Target Delphi object
    /// </param>
    class procedure ReleaseBindings(AInstance: TObject);

    /// <summary>
    ///   Removes an event binding
    /// </summary>
    /// <param name="ACtx">
    ///   QuickJS context
    /// </param>
    /// <param name="AInstance">
    ///   Delphi object owning the event
    /// </param>
    /// <param name="ARttiProperty">
    ///   RTTI information of the event property
    /// </param>
    class procedure UnbindEvent(ACtx: PJSContext; AInstance: TObject; ARttiProperty: TRttiProperty);

    /// <summary>
    ///   Host hook notified of exceptions raised while running event handlers (JS). On the VCL event path exceptions
    ///   cannot propagate and are silently swallowed, so the host (IDE etc.) should receive them through this hook and
    ///   show them to the user.
    /// </summary>
    class var OnEventError: TProc<string>;
  end;

implementation

{$REGION 'uses'}
uses
  System.Script.QuickJS.Bridge,
  System.Utils;
{$ENDREGION}

/// <summary>
///   TMethod 를 이벤트 프로퍼티의 실제 메서드 타입 TValue 로 만들어 대입한다.
///   TValue.From&lt;TMethod&gt; 는 레코드 타입 TValue 가 되어 tkMethod 프로퍼티에
///   SetValue 시 EInvalidCast 가 발생하므로 반드시 TValue.Make 를 사용해야 한다.
/// </summary>
procedure SetMethodPropValue(AInstance: TObject; AProp: TRttiProperty; const AMethod: TMethod);
var
  LValue: TValue;
begin
  TValue.Make(@AMethod, AProp.PropertyType.Handle, LValue);
  AProp.SetValue(AInstance, LValue);
end;

{$REGION 'TEventBinding'}
destructor TEventBinding.Destroy;
begin
  // 댕글링 포인터 방지: 이벤트를 nil로 초기화
  if (FRttiProperty <> nil) and (FInstance <> nil) then
  begin
    var LEmptyMethod: TMethod;
    LEmptyMethod.Code := nil;
    LEmptyMethod.Data := nil;
    try
      SetMethodPropValue(FInstance, FRttiProperty, LEmptyMethod);
    except
      on E: Exception do
        ODS('[Events] Unbind SetValue error: %s', [E.Message]);
    end;
  end;

  FreeAndNil(FMethodImpl);

  { 주의: 이 Destroy 는 BridgeFinalizer(객체 GC) 또는 명시적 Unbind 경로에서
    호출되며, 두 경우 모두 FCtx 가 가리키는 컨텍스트가 아직 살아있다는 계약에
    의존한다. 컨텍스트/런타임을 먼저 통째로 해제하면 여기의 JS_FreeValue 가
    use-after-free 가 되므로, 컨텍스트 해제 전에 반드시 ReleaseBindings 로
    바인딩을 비워야 한다. }
  if FCtx <> nil then
  begin
    JS_FreeValue(FCtx, FJSFunc);
    JS_FreeValue(FCtx, FJSThis);
  end;

  inherited;
end;
{$ENDREGION}

{$REGION 'TQuickJSEventManager'}
class procedure TQuickJSEventManager.BindEvent(ACtx: PJSContext; AInstance: TObject; ARttiProperty: TRttiProperty; AJSFunc, AJSThis: JSValue);
begin
  // 기존 바인딩 제거
  UnbindEvent(ACtx, AInstance, ARttiProperty);

  // JS 함수가 아니면 이벤트를 nil로 초기화
  // (외부 JS_IsFunction 은 Win64 에서 undefined 를 함수로 오판하므로 태그 기반
  //  JS_IsObject_ 로 먼저 걸러 미정의 값이 바인딩되지 않게 한다 — 함수는 항상 객체)
  if not (JS_IsObject_(AJSFunc) and JS_IsFunction(ACtx, AJSFunc)) then
  begin
    var LNilMethod: TMethod;
    LNilMethod.Code := nil;
    LNilMethod.Data := nil;
    SetMethodPropValue(AInstance, ARttiProperty, LNilMethod);
    Exit;
  end;

  var LInvokableType := ARttiProperty.PropertyType as TRttiInvokableType;

  var LBinding := TEventBinding.Create;
  LBinding.FCtx := ACtx;
  LBinding.FInstance := AInstance;
  LBinding.FJSFunc := JS_DupValue(ACtx, AJSFunc);
  LBinding.FJSThis := JS_DupValue(ACtx, AJSThis);
  LBinding.FRttiProperty := ARttiProperty;

  // TMethodImplementation 생성
  LBinding.FMethodImpl := LInvokableType.CreateImplementation(LBinding, EventCallback);

  // TMethod 구성 및 이벤트 할당
  var LMethod: TMethod;
  LMethod.Code := LBinding.FMethodImpl.CodeAddress;
  LMethod.Data := LBinding;
  SetMethodPropValue(AInstance, ARttiProperty, LMethod);

  // 바인딩 목록에 추가
  var LBindingList: TObjectList<TEventBinding>;
  if not FBindings.TryGetValue(AInstance, LBindingList) then
  begin
    LBindingList := TObjectList<TEventBinding>.Create(True);
    FBindings.Add(AInstance, LBindingList);
  end;
  LBindingList.Add(LBinding);
end;

class procedure TQuickJSEventManager.EventCallback(AUserData: Pointer; const AArgs: TArray<TValue>; out AResult: TValue);
var
  LBinding: TEventBinding;
  LInvokableType: TRttiInvokableType;
  LParams: TArray<TRttiParameter>;
  LJSArgs: array of JSValue;
  LCallResult: JSValue;
  LBuilt: Integer;
begin
  LBinding := TEventBinding(AUserData);
  AResult := TValue.Empty;
  { what the event was called for, kept for the message: the handler may take the binding off its control }
  var LOwnerName := if LBinding.FInstance <> nil then LBinding.FInstance.ClassName else '';
  Inc(LBinding.FCalling);

  LInvokableType := LBinding.FRttiProperty.PropertyType as TRttiInvokableType;
  LParams := LInvokableType.GetParameters;

  // AArgs[0]은 Self(hidden param)이므로, 실제 파라미터는 AArgs[1..N]
  // TMethodImplementation은 Self를 AArgs[0]에 넣어주므로 스킵
  SetLength(LJSArgs, Length(LParams));
  LBuilt := 0;
  try
    try
      for var I := 0 to Length(LParams) - 1 do
      begin
        if (I + 1) < Length(AArgs) then
          LJSArgs[I] := TQuickJSBridge.DelphiToJS(LBinding.FCtx, AArgs[I + 1])
        else
          LJSArgs[I] := JS_UNDEFINED;

        LBuilt := I + 1;
      end;

      var LInvoke: TProc :=
        procedure
        begin
          if Length(LJSArgs) > 0 then
            LCallResult := JS_Call(LBinding.FCtx, LBinding.FJSFunc, LBinding.FJSThis, Length(LJSArgs), @LJSArgs[0])
          else
            LCallResult := JS_Call(LBinding.FCtx, LBinding.FJSFunc, LBinding.FJSThis, 0, nil);
        end;
      { the host's runner around the call (its time limit), when the context has one }
      var LRunner: TEventCallRunner := nil;
      if (FRunners <> nil) and FRunners.TryGetValue(LBinding.FCtx, LRunner) and Assigned(LRunner) then
        LRunner(LInvoke)
      else
        LInvoke();

      if JS_IsException_(LCallResult) then
      begin
        { 콜백이 throw — 예외를 비워 다음 JS 실행으로 누출되지 않게 하되,
          버리기 전에 메시지를 추출해 호스트에 알린다 (조용한 삼킴 금지) }
        var LExc := JS_GetException(LBinding.FCtx);
        var LMessage := '';
        var LCStr := JS_ToCString(LBinding.FCtx, LExc);
        if LCStr <> nil then
        begin
          LMessage := string(UTF8String(LCStr));
          JS_FreeCString(LBinding.FCtx, LCStr);
        end;
        JS_FreeValue(LBinding.FCtx, LExc);

        LMessage := Format('[Events] %s.%s 핸들러 실행 오류: %s',
          [LOwnerName, LBinding.FRttiProperty.Name, LMessage]);
        ODS('%s', [LMessage]);
        if Assigned(OnEventError) then
          OnEventError(LMessage);
      end
      else
      begin
        try
          if LInvokableType.ReturnType <> nil then
            AResult := TQuickJSBridge.JSToDelphi(LBinding.FCtx, LCallResult, LInvokableType.ReturnType);
        finally
          JS_FreeValue(LBinding.FCtx, LCallResult);
        end;
      end;
    except
      { DelphiToJS/JSToDelphi 변환 실패 등 — Delphi 예외가 QuickJS C 스택을
        가로질러 전파되면 안 되므로 여기서 차단하고 호스트에 알린다. }
      on E: Exception do
      begin
        var LErrorText := Format('[Events] EventCallback 오류: %s (%s)', [E.Message, E.ClassName]);
        ODS('%s', [LErrorText]);
        if Assigned(OnEventError) then
          OnEventError(LErrorText);
      end;
    end;
  finally
    // 만들어진 인자만 정리
    if LBinding.FCtx <> nil then
      for var I := 0 to LBuilt - 1 do
        JS_FreeValue(LBinding.FCtx, LJSArgs[I]);

    Dec(LBinding.FCalling);
    { taken off during its own call: freed when this call has gone back through the binding's stub }
    if (LBinding.FCalling = 0) and (FRetired <> nil) and FRetired.Contains(LBinding) then
      TThread.ForceQueue(nil,
        procedure
        begin
          FlushRetired(nil);
        end);
  end;
end;

class procedure TQuickJSEventManager.Finalize;
begin
  { 유닛 종료(finalization) 시점에는 런타임/컨텍스트가 이미 해제됐을 수 있다.
    남은 바인딩의 FCtx 를 무효화해, TEventBinding.Destroy 가 죽은 컨텍스트에
    JS_FreeValue 를 호출(use-after-free)하지 않게 한다. 프로세스 종료 중이므로
    JS 값 누수는 무해하다(정상 경로에서는 BridgeFinalizer→ReleaseBindings 가
    런타임 생존 중에 이미 정리한다). }
  if FBindings <> nil then
  begin
    for var LList in FBindings.Values do
    begin
      for var LBinding in LList do
        LBinding.FCtx := nil;
    end;
  end;

  if FRetired <> nil then
  begin
    for var LBinding in FRetired do
    begin
      LBinding.FCtx := nil;
      LBinding.Free;
    end;
  end;

  FreeAndNil(FRetired);
  FreeAndNil(FBindings);
  FreeAndNil(FRunners);
end;

class procedure TQuickJSEventManager.SetCallRunner(ACtx: PJSContext; const ARunner: TEventCallRunner);
begin
  if not Assigned(ARunner) then
  begin
    if FRunners <> nil then
      FRunners.Remove(ACtx);
    Exit;
  end;
  if FRunners = nil then
    FRunners := TDictionary<PJSContext, TEventCallRunner>.Create;
  FRunners.AddOrSetValue(ACtx, ARunner);
end;

class procedure TQuickJSEventManager.MarkBindings(rt: PJSRuntime; AInstance: TObject; AMarkFunc: Pointer);
begin
  if FBindings = nil then
    Exit;

  var LBindingList: TObjectList<TEventBinding>;
  if FBindings.TryGetValue(AInstance, LBindingList) then
  begin
    for var LBinding in LBindingList do
    begin
      JS_MarkValue(rt, LBinding.FJSFunc, AMarkFunc);
      JS_MarkValue(rt, LBinding.FJSThis, AMarkFunc);
    end;
  end;
end;

class function TQuickJSEventManager.GetBoundFunction(AInstance: TObject; ARttiProperty: TRttiProperty): JSValue;
begin
  var LBindingList: TObjectList<TEventBinding>;
  if FBindings.TryGetValue(AInstance, LBindingList) then
  begin
    for var LBinding in LBindingList do
    begin
      if LBinding.FRttiProperty = ARttiProperty then
      begin
        Result := JS_DupValue(LBinding.FCtx, LBinding.FJSFunc);
        Exit;
      end;
    end;
  end;

  Result := JS_NULL;
end;

class procedure TQuickJSEventManager.Initialize;
begin
  { 키 비교기를 '포인터 아이덴티티' 로 명시 지정한다. 기본 TObject 키 비교기는
    GetHashCode_Class → 가상 TObject.GetHashCode 를 호출해 인스턴스를 역참조하는데,
    컨텍스트/래퍼 teardown 시점에 대상 인스턴스가 이미 해제됐으면(ReleaseBindings/
    MarkBindings 가 죽은 포인터로 조회) use-after-free(GetHashCode_Class AV)가 된다.
    포인터 값 기반 해시/비교는 살아있는 객체에 대해 기본 비교기와 동작이 동일하면서도
    (기본 GetHashCode·Equals 도 포인터 아이덴티티) 죽은 포인터를 역참조하지 않는다. }
  FBindings := TObjectDictionary<TObject, TObjectList<TEventBinding>>.Create([doOwnsValues],
    TEqualityComparer<TObject>.Construct(
      function(const L, R: TObject): Boolean
      begin
        Result := Pointer(L) = Pointer(R);
      end,
      function(const V: TObject): Integer
      var
        LPtr: NativeUInt;
      begin
        LPtr := NativeUInt(Pointer(V));
        Result := Integer(LPtr xor (LPtr shr 32));
      end));
end;

class procedure TQuickJSEventManager.Discard(AList: TObjectList<TEventBinding>; AIndex: Integer);
begin
  var LBinding := AList[AIndex];
  if LBinding.FCalling = 0 then
  begin
    AList.Delete(AIndex);
    Exit;
  end;

  { the event is let go now (a new binding may take it at once); the stub and the JS function stay until the call is over }
  if (LBinding.FRttiProperty <> nil) and (LBinding.FInstance <> nil) then
  begin
    var LEmptyMethod: TMethod;
    LEmptyMethod.Code := nil;
    LEmptyMethod.Data := nil;
    try
      SetMethodPropValue(LBinding.FInstance, LBinding.FRttiProperty, LEmptyMethod);
    except
      on E: Exception do
        ODS('[Events] Unbind SetValue error: %s', [E.Message]);
    end;
  end;

  LBinding.FInstance := nil;
  AList.Extract(LBinding);
  if FRetired = nil then
    FRetired := TList<TEventBinding>.Create;
  FRetired.Add(LBinding);
end;

class procedure TQuickJSEventManager.FlushRetired(ACtx: PJSContext);
begin
  if FRetired = nil then
    Exit;

  for var I := FRetired.Count - 1 downto 0 do
  begin
    var LBinding := FRetired[I];
    if (ACtx <> nil) and (LBinding.FCtx <> ACtx) then
      Continue;

    if LBinding.FCalling > 0 then
    begin
      { its context is going while the call runs: nothing of the context is touched later }
      if ACtx <> nil then
        LBinding.FCtx := nil;
      Continue;
    end;

    FRetired.Delete(I);
    LBinding.Free;
  end;
end;

class procedure TQuickJSEventManager.ForgetContext(ACtx: PJSContext);
var
  LDeadInstances: TArray<TObject>;
  LDeadCount: Integer;
begin
  if FRunners <> nil then
    FRunners.Remove(ACtx);
  FlushRetired(ACtx);
  if FBindings = nil then
    Exit;

  SetLength(LDeadInstances, FBindings.Count);
  LDeadCount := 0;

  { 이 컨텍스트에 속한 바인딩만 제거한다(FBindings 는 프로세스 전역 — stockchart/automation
    등 다른 컨텍스트의 바인딩과 공존). TObjectList(OwnsObjects)이므로 Delete 가
    TEventBinding.Destroy 를 부르고, FCtx(=ACtx)가 살아있는 지금 JS 참조를 해제한다.
    딕셔너리 구조 변경(키 제거)은 열거가 끝난 뒤에 수행한다. }
  for var LPair in FBindings do
  begin
    var LList := LPair.Value;
    for var I := LList.Count - 1 downto 0 do
    begin
      if LList[I].FCtx = ACtx then
      begin
        Discard(LList, I);
      end;
    end;

    if LList.Count = 0 then
    begin
      LDeadInstances[LDeadCount] := LPair.Key;
      Inc(LDeadCount);
    end;
  end;

  for var I := 0 to LDeadCount - 1 do
  begin
    FBindings.Remove(LDeadInstances[I]);
  end;
end;

class procedure TQuickJSEventManager.ReleaseBindings(AInstance: TObject);
begin
  if FBindings = nil then
    Exit;

  var LBindingList: TObjectList<TEventBinding>;
  if FBindings.TryGetValue(AInstance, LBindingList) then
  begin
    // 댕글링 방지: 인스턴스가 해제될 예정이므로 이벤트 초기화 스킵
    for var I := LBindingList.Count - 1 downto 0 do
    begin
      LBindingList[I].FInstance := nil;
      { a handler that frees its own control is still running in this binding }
      if LBindingList[I].FCalling > 0 then
        Discard(LBindingList, I);
    end;

    FBindings.Remove(AInstance);
  end;
end;

class procedure TQuickJSEventManager.UnbindEvent(ACtx: PJSContext; AInstance: TObject; ARttiProperty: TRttiProperty);
begin
  var LBindingList: TObjectList<TEventBinding>;
  if not FBindings.TryGetValue(AInstance, LBindingList) then
    Exit;

  for var I := LBindingList.Count - 1 downto 0 do
  begin
    if LBindingList[I].FRttiProperty = ARttiProperty then
    begin
      Discard(LBindingList, I);
      Break;
    end;
  end;

  if LBindingList.Count = 0 then
    FBindings.Remove(AInstance);
end;
{$ENDREGION}

initialization
  TQuickJSEventManager.Initialize;

finalization
  TQuickJSEventManager.Finalize;

end.
