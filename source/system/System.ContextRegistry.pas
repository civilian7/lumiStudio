/// <summary>
///   인터페이스 GUID 로 찾는 프로세스 전역 컨텍스트 저장소. exe 와 모든 BPL 이 <b>같은 값</b>을 본다.
/// </summary>
/// <remarks>
///   주의: 왜 따로 두는가 — 런타임 패키지(dcc64 37.0)에서 제네릭 클래스의
///   <c>class var</c>(<c>TContextHolder&lt;T&gt;.FInstance</c> 같은 것)는 <b>그 특수화를 쓰는
///   모듈마다 따로</b> 생긴다. exe 가 등록한 값을 업무 BPL 이 보지 못하고, 공용 패키지
///   interface 에 별칭(<c>TFooHolder = TContextHolder&lt;IFoo&gt;</c>)을 선언해도 같다.
///   여기는 저장소가 <b>제네릭이 아닌 클래스</b>의 class var 이고 이 유닛이 FBCore 에 들어
///   있으므로 프로세스에 하나뿐이다. 제네릭은 편의 메서드(<c>Get&lt;T&gt;</c>)에만 쓰고,
///   그것들은 GUID 로 바꿔 이 하나뿐인 저장소를 본다.
///
///   - 키는 인터페이스 GUID 다. GUID 없는 인터페이스는 거부한다.
///   - 등록한 객체가 든 모듈(VMT 기준)을 기억하고, 그 모듈이 언로드되면 자동으로 뺀다
///     (BPL 객체를 붙든 채 언로드되어 댕글링이 되는 것을 막는다).
///   - 레지스트리는 스레드 안전하다. 등록된 객체 자체의 스레드 안전성은 그 객체의 몫이다.
///   - 업무 화면용 공유 상태(환자·내원 등)는 이것이 아니라 셸의 Context(범위·변경 통지·
///     로그아웃 초기화)를 쓴다. 이것은 서비스 객체를 순환 참조 없이 찾는 용도다.
/// </remarks>
unit System.ContextRegistry;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>등록 규칙 위반(GUID 없는 인터페이스, 미등록 조회).</summary>
  EContextError = class(Exception);

  /// <summary>인터페이스 GUID → 인스턴스. 프로세스에 하나.</summary>
  TContextRegistry = class sealed
  strict private
    type
      TEntry = record
        Instance: IInterface;
        Module: HMODULE;
      end;
    class var FItems: TDictionary<TGUID, TEntry>;

    class constructor Create;
    class destructor Destroy;
    class function  OwnerModule(const AInstance: IInterface): HMODULE; static;
  public
    /// <summary>
    ///   <c>T</c> 의 GUID 를 돌려줍니다. GUID 없는 인터페이스면 <c>EContextError</c>.
    /// </summary>
    class function  GuidOf<T: IInterface>: TGUID; static;

    /// <summary>등록합니다. 이미 있으면 <b>덮어씁니다</b>.</summary>
    class procedure Register(const AIID: TGUID; const AInstance: IInterface); overload; static;
    /// <summary>등록합니다(<c>T</c> 의 GUID 키). 이미 있으면 <b>덮어씁니다</b>.</summary>
    class procedure Register<T: IInterface>(const AInstance: T); overload; static;
    /// <summary>등록을 해제합니다. 없으면 아무 일도 하지 않습니다.</summary>
    class procedure Unregister(const AIID: TGUID); overload; static;
    /// <summary><c>T</c> 의 등록을 해제합니다.</summary>
    class procedure Unregister<T: IInterface>; overload; static;
    /// <summary>
    ///   그 GUID 로 등록되어 있고 <b>지금 그 인스턴스일 때만</b> 해제합니다. 다른 쪽이 이미
    ///   덮어썼으면 그대로 둡니다 — 객체가 소멸하며 자기 등록만 지울 때 씁니다.
    /// </summary>
    class procedure UnregisterInstance(const AIID: TGUID; const AInstance: IInterface); static;

    /// <summary>조회합니다. 없으면 <c>False</c>.</summary>
    class function  TryGet<T: IInterface>(out AInstance: T): Boolean; static;
    /// <summary>조회합니다. 없으면 <c>EContextError</c>.</summary>
    class function  Get<T: IInterface>: T; static;
    /// <summary>그 GUID 로 등록된 것이 있는지.</summary>
    class function  Contains(const AIID: TGUID): Boolean; static;
    /// <summary>등록 수.</summary>
    class function  Count: Integer; static;

    /// <summary>
    ///   그 모듈(exe·BPL)에 클래스가 있는 등록을 모두 빼고 그 수를 돌려줍니다.
    ///   패키지 언로드 때 자동으로 불립니다(<c>AddModuleUnloadProc</c>).
    /// </summary>
    class function  PurgeModule(AModule: HMODULE): Integer; static;
  end;

resourcestring
  SContextRegistry_01 = 'System.ContextRegistry: 인터페이스 형식이 아니다';
  SContextRegistry_02 = 'System.ContextRegistry: %s 에 GUID 가 없다 — 인터페이스 선언에 [''{...}''] 를 붙인다';
  SContextRegistry_03 = 'System.ContextRegistry: %s 이(가) 등록되지 않았다';
  SContextRegistry_04 = 'System.ContextRegistry: 모듈 %s 의 등록 %d 개가 해제되지 않은 채 언로드되어 강제로 뺐다';

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Lang;
{$ENDREGION}


procedure ContextModuleUnload(AInstance: HMODULE);
begin
  TContextRegistry.PurgeModule(AInstance);
end;

class constructor TContextRegistry.Create;
begin
  FItems := TDictionary<TGUID, TEntry>.Create;
  AddModuleUnloadProc(ContextModuleUnload);
end;

class destructor TContextRegistry.Destroy;
begin
  RemoveModuleUnloadProc(ContextModuleUnload);

  { 런타임 패키지 앱에서는 FBCore 가 다른 패키지보다 먼저 정리될 수 있다(System.Link L-4 와 같은
    순서 문제). 먼저 nil 로 만들어 두고, 모든 진입점은 nil 이면 물러선다. }
  var LItems := FItems;
  FItems := nil;
  LItems.Free;
end;

class function TContextRegistry.OwnerModule(const AInstance: IInterface): HMODULE;
begin
  var LObj := AInstance as TObject;
  if LObj <> nil then
    Result := FindHInstance(PPointer(LObj)^)
  else
    Result := FindHInstance(PPointer(PPointer(AInstance)^)^);
end;

class function TContextRegistry.GuidOf<T>: TGUID;
var
  LInfo: PTypeInfo;
  LData: PTypeData;
begin
  LInfo := TypeInfo(T);
  if (LInfo = nil) or (LInfo^.Kind <> tkInterface) then
  begin
    raise EContextError.Create(SRes(@SContextRegistry_01));
  end;
  LData := GetTypeData(LInfo);
  { a zero GUID identifies nothing: every interface declared without one would share it (the compiler marks such an
    interface ifHasGuid with a zero GUID - docs\compiler-backlog.md) }
  if not (ifHasGuid in LData^.IntfFlags) or IsEqualGUID(LData^.GUID, Default(TGUID)) then
  begin
    raise EContextError.CreateFmt(SRes(@SContextRegistry_02),
      [string(LInfo^.Name)]);
  end;
  Result := LData^.GUID;
end;

class procedure TContextRegistry.Register(const AIID: TGUID; const AInstance: IInterface);
var
  LEntry: TEntry;
begin
  if FItems = nil then
  begin
    Exit;
  end;
  if AInstance = nil then
  begin
    Unregister(AIID);
    Exit;
  end;

  LEntry.Instance := AInstance;
  LEntry.Module := OwnerModule(AInstance);
  System.TMonitor.Enter(FItems);
  try
    FItems.AddOrSetValue(AIID, LEntry);
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class procedure TContextRegistry.Register<T>(const AInstance: T);
begin
  Register(GuidOf<T>, IInterface(AInstance));
end;

class procedure TContextRegistry.Unregister(const AIID: TGUID);
var
  LEntry: TEntry;
begin
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    if FItems.TryGetValue(AIID, LEntry) then
    begin
      FItems.Remove(AIID);
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
  // LEntry.Instance 의 마지막 참조는 락 밖에서 놓인다(소멸자가 다시 이 레지스트리를 불러도 교착 없음).
end;

class procedure TContextRegistry.Unregister<T>;
begin
  Unregister(GuidOf<T>);
end;

class procedure TContextRegistry.UnregisterInstance(const AIID: TGUID; const AInstance: IInterface);
var
  LEntry: TEntry;
begin
  if (FItems = nil) or (AInstance = nil) then
  begin
    Exit;
  end;

  var LObj := AInstance as TObject;
  System.TMonitor.Enter(FItems);
  try
    if FItems.TryGetValue(AIID, LEntry) and ((LEntry.Instance as TObject) = LObj) then
    begin
      FItems.Remove(AIID);
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TContextRegistry.TryGet<T>(out AInstance: T): Boolean;
var
  LEntry: TEntry;
  LIID: TGUID;
begin
  AInstance := Default(T);
  if FItems = nil then
  begin
    Exit(False);
  end;

  LIID := GuidOf<T>;
  System.TMonitor.Enter(FItems);
  try
    Result := FItems.TryGetValue(LIID, LEntry);
  finally
    System.TMonitor.Exit(FItems);
  end;

  if Result then
  begin
    Result := Supports(LEntry.Instance, LIID, AInstance);
  end;
end;

class function TContextRegistry.Get<T>: T;
begin
  if not TryGet<T>(Result) then
  begin
    raise EContextError.CreateFmt(SRes(@SContextRegistry_03),
      [string(PTypeInfo(TypeInfo(T))^.Name)]);
  end;
end;

class function TContextRegistry.Contains(const AIID: TGUID): Boolean;
begin
  if FItems = nil then
  begin
    Exit(False);
  end;

  System.TMonitor.Enter(FItems);
  try
    Result := FItems.ContainsKey(AIID);
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TContextRegistry.Count: Integer;
begin
  if FItems = nil then
  begin
    Exit(0);
  end;

  System.TMonitor.Enter(FItems);
  try
    Result := FItems.Count;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TContextRegistry.PurgeModule(AModule: HMODULE): Integer;
var
  LDoomed: TList<TEntry>;
begin
  Result := 0;
  { on Linux a program that is not made of packages is module 0 }
  if (FItems = nil) or ((AModule = 0) {$IFNDEF MSWINDOWS}and (HInstance <> 0){$ENDIF}) then
  begin
    Exit;
  end;

  LDoomed := TList<TEntry>.Create;
  try
    System.TMonitor.Enter(FItems);
    try
      for var LPair in FItems.ToArray do
      begin
        if LPair.Value.Module = AModule then
        begin
          LDoomed.Add(LPair.Value);
          FItems.Remove(LPair.Key);
        end;
      end;
    finally
      System.TMonitor.Exit(FItems);
    end;
    Result := LDoomed.Count;
    // 인스턴스 참조는 LDoomed 가 해제될 때(락 밖) 놓인다.
  finally
    LDoomed.Free;
  end;

{$IFDEF MSWINDOWS}
  if Result > 0 then
  begin
    OutputDebugString(PChar(Format(SRes(@SContextRegistry_04),
      [GetModuleName(AModule), Result])));
  end;
{$ENDIF}
end;

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ContextRegistryResStrings: array[0..3] of TResStringItem;

initialization
  ContextRegistryResStrings[0].Res := @SContextRegistry_01; ContextRegistryResStrings[0].Name := 'SContextRegistry_01';
  ContextRegistryResStrings[1].Res := @SContextRegistry_02; ContextRegistryResStrings[1].Name := 'SContextRegistry_02';
  ContextRegistryResStrings[2].Res := @SContextRegistry_03; ContextRegistryResStrings[2].Name := 'SContextRegistry_03';
  ContextRegistryResStrings[3].Res := @SContextRegistry_04; ContextRegistryResStrings[3].Name := 'SContextRegistry_04';
  RegisterLangStrings('System.ContextRegistry', ContextRegistryResStrings);

finalization
  UnregisterLangStrings(ContextRegistryResStrings);

end.
