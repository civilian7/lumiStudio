/// <summary>
///   Process-wide context store looked up by interface GUID. The exe and every BPL see the same values.
/// </summary>
/// <remarks>
///   Warning: why it is kept separately: with runtime packages (dcc64 37.0), a generic class's <c>class var</c>
///   (such as <c>TContextHolder&lt;T&gt;.FInstance</c>) is created separately in each module that uses that
///   specialization. A business BPL does not see the value the exe registered, and declaring an alias
///   (<c>TFooHolder = TContextHolder&lt;IFoo&gt;</c>) in a common package interface is the same.
///   Here the store is a class var of a non-generic class, and this unit is in FBCore, so there is only one in the
///   process. Generics are used only for convenience methods (<c>Get&lt;T&gt;</c>), which convert to a GUID and look at
///   this single store.
///
///   - The key is the interface GUID. Interfaces without a GUID are rejected.
///   - Remembers the module (by VMT) of each registered object and removes it automatically when that module is unloaded
///     (prevents dangling by holding a BPL object after unload).
///   - The registry is thread-safe. The thread safety of the registered objects themselves is theirs.
///   - Shared state for business screens (patient, visit etc.) uses the shell's Context (scope, change notification,
///     reset on logout) rather than this. This is for finding service objects without circular references.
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
  /// <summary>Registration rule violation (interface without GUID, lookup of unregistered).</summary>
  EContextError = class(Exception);

  /// <summary>Interface GUID → instance. One per process.</summary>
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
    ///   Returns the GUID of <c>T</c>. <c>EContextError</c> for an interface without a GUID.
    /// </summary>
    class function  GuidOf<T: IInterface>: TGUID; static;

    /// <summary>Registers. If it exists already, overwrites it.</summary>
    class procedure Register(const AIID: TGUID; const AInstance: IInterface); overload; static;
    /// <summary>Registers (keyed by the GUID of <c>T</c>). If it exists already, overwrites it.</summary>
    class procedure Register<T: IInterface>(const AInstance: T); overload; static;
    /// <summary>Unregisters. Does nothing if absent.</summary>
    class procedure Unregister(const AIID: TGUID); overload; static;
    /// <summary>Unregisters <c>T</c>.</summary>
    class procedure Unregister<T: IInterface>; overload; static;
    /// <summary>
    ///   Unregisters only if registered under that GUID and it is that instance now. If someone else has already
    ///   overwritten it, leaves it: use when an object removes only its own registration while being destroyed.
    /// </summary>
    class procedure UnregisterInstance(const AIID: TGUID; const AInstance: IInterface); static;

    /// <summary>Looks up. <c>False</c> if absent.</summary>
    class function  TryGet<T: IInterface>(out AInstance: T): Boolean; static;
    /// <summary>Looks up. <c>EContextError</c> if absent.</summary>
    class function  Get<T: IInterface>: T; static;
    /// <summary>Whether something is registered under that GUID.</summary>
    class function  Contains(const AIID: TGUID): Boolean; static;
    /// <summary>Number of registrations.</summary>
    class function  Count: Integer; static;

    /// <summary>
    ///   Removes all registrations whose class is in that module (exe, BPL) and returns the count.
    ///   Called automatically on package unload (<c>AddModuleUnloadProc</c>).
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
