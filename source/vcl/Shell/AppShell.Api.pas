/// <summary>
///   Root of the app shell extension API: the single entry through which add-on and screen BPLs find shell services.
/// </summary>
/// <remarks>
///   <para>The shell form registers <c>IShellServices</c> (<c>RegisterShellServices</c>), and add-ons get services with
///   <c>ShellServices</c> or <c>TShell.Get&lt;T&gt;</c>.</para>
///   <para>Warning: storage is handled by <c>TContextRegistry</c> in the rtl (one per process, GUID key). Putting a
///   class var here would create a separate one per runtime package, and a BPL would not see the root the exe
///   registered.</para>
///   <para>Warning: <b>version rule: the GUIDs, method order and signatures of published interfaces are not
///   changed.</b> To extend, make <c>I…2</c> with a new GUID inheriting the earlier interface and raise
///   <c>SHELL_API_VERSION</c>. An add-on checks the version it expects with <c>TShell.RequireApi</c>. BPLs already
///   shipped call the old vtable as is, so changing even one order calls the wrong method.</para>
///   <para>Warning: main thread only. Looking up a service from another thread raises <c>EShellError</c>.</para>
///   <para>What an add-on hands to the host is only interfaces: the API has no way to assign a method pointer to an
///   event of a host object. That way, what must be collected when unloading an add-on BPL gathers into contribution
///   tokens (<c>IContribution</c>).</para>
/// </remarks>
unit AppShell.Api;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  System.Generics.Collections,
  System.ContextRegistry,
  AppShell.Intf;
{$ENDREGION}

const
  /// <summary>Version of this API. Raised when a service or <c>I…2</c> is added.</summary>
  SHELL_API_VERSION = 2;

type
  /// <summary>
  ///   Root of the shell services: gives out service interfaces by GUID (the place of BorlandIDEServices in the IDE
  ///   ToolsAPI).
  /// </summary>
  IShellServices = interface
    ['{ABCCE41F-9E75-4C79-98EC-52AC7E07B161}']
    /// <summary>API version the host implements (<c>SHELL_API_VERSION</c>).</summary>
    function  ApiVersion: Integer;
    /// <summary>Version string of the host app (for display and logs).</summary>
    function  HostVersion: string;
    /// <summary>Gives out that service.</summary>
    /// <param name="IID">GUID of the service interface.</param>
    /// <param name="Svc">The interface if found (its reference count is one higher).</param>
    /// <returns>True if the host has that service. False for an unknown GUID.</returns>
    function  Supports(const IID: TGUID; out Svc): Boolean;
  end;

  /// <summary>Helper for finding services: it is here because an interface cannot have generic methods.</summary>
  TShell = record
  strict private
    class procedure RaiseMissing(AInfo: PTypeInfo); static;
  public
    /// <summary>Returns the shell service <c>T</c>. <c>EShellError</c> if there is no shell or no such service.</summary>
    class function  Get<T: IInterface>: T; static;
    /// <summary>Looks for the shell service <c>T</c>. False if there is no shell or no such service.</summary>
    class function  TryGet<T: IInterface>(out AService: T): Boolean; static;
    /// <summary>Whether the shell root is registered.</summary>
    class function  Available: Boolean; static;
    /// <summary>
    ///   Checks that the host has the API of version <c>AVersion</c> or higher. <c>EShellError</c> if not: call it on
    ///   the first line of the add-on's <c>Initialize</c> (only that add-on is isolated).
    /// </summary>
    class procedure RequireApi(AVersion: Integer); static;
  end;

  /// <summary>
  ///   GUID → service table. Default implementation of <c>IShellServices</c> used by the host (shell form) and tests.
  /// </summary>
  /// <remarks>
  ///   Warning: a service put into the table is held until the table goes away. The shell calls
  ///   <c>UnregisterShellServices</c> and <c>Clear</c> <b>after</b> unloading all add-ons.
  /// </remarks>
  TShellServiceTable = class(TInterfacedObject, IShellServices)
  strict private
    FApiVersion: Integer;
    FHostVersion: string;
    FItems: TDictionary<TGUID, IInterface>;
  public
    /// <summary>Creates an empty table.</summary>
    /// <param name="AHostVersion">Version string of the host app.</param>
    /// <param name="AApiVersion">API version to announce. Changed only in tests.</param>
    constructor Create(const AHostVersion: string; AApiVersion: Integer = SHELL_API_VERSION);
    destructor Destroy; override;

    /// <summary>Puts in a service. Overwrites if the same GUID exists.</summary>
    /// <param name="AIID">GUID of the service interface. The service must implement this interface.</param>
    /// <param name="AService">Service implementation.</param>
    procedure Add(const AIID: TGUID; const AService: IInterface);
    /// <summary>Removes the service of that GUID. Does nothing if missing.</summary>
    procedure Remove(const AIID: TGUID);
    /// <summary>Removes all services.</summary>
    procedure Clear;
    /// <summary>Number of services held.</summary>
    function  Count: Integer;

    /// <summary>API version given to the constructor.</summary>
    function  ApiVersion: Integer;
    /// <summary>Host version string given to the constructor.</summary>
    function  HostVersion: string;
    /// <summary>Finds it in the table and gives the result of querying with that GUID. False if missing or not
/// implemented.</summary>
    function  Supports(const IID: TGUID; out Svc): Boolean;
  end;

/// <summary>The registered shell root. <c>EShellError</c> if none.</summary>
function  ShellServices: IShellServices;
/// <summary>Looks for the registered shell root. False if none. <c>EShellError</c> if not on the main
/// thread.</summary>
function  TryShellServices(out AServices: IShellServices): Boolean;
/// <summary>Registers the shell root (only the host calls it). Overwrites if one exists.</summary>
procedure RegisterShellServices(const AServices: IShellServices);
/// <summary>
///   Unregisters the shell root: only when what is registered now is <c>AServices</c>. If another host overwrote it, it
///   is left as is.
/// </summary>
procedure UnregisterShellServices(const AServices: IShellServices);
/// <summary>Version negotiation: whether the host has the version the add-on requires.</summary>
/// <param name="ARequired">Version the add-on requires (the manifest's <c>api</c>). 1 or more.</param>
/// <param name="AAvailable">Version the host has (<c>IShellServices.ApiVersion</c>).</param>
/// <returns>True if 1 ≤ ARequired ≤ AAvailable.</returns>
function  ShellApiCompatible(ARequired, AAvailable: Integer): Boolean;

resourcestring
  SShellApiText1 = 'Shell: 셸 서비스는 메인 스레드에서만 찾는다';
  SShellApiText2 = 'Shell: 셸 서비스가 등록되지 않았다 — 셸 폼이 만들어지기 전이거나 이미 닫혔다';
  SShellApiText3 = 'Shell: 셸에 %s 서비스가 없다';
  SShellApiText4 = 'Shell: API 버전 %d 이 필요한데 호스트는 %d 이다';

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Lang;
{$ENDREGION}

{ 셸 전체의 영어 문구 }
{$embedstr ShellLangEnglish 'lang\en.lang'}

function TryShellServices(out AServices: IShellServices): Boolean;
begin
  AServices := nil;
  if TThread.CurrentThread.ThreadID <> MainThreadID then
  begin
    raise EShellError.Create(SRes(@SShellApiText1));
  end;

  Result := TContextRegistry.TryGet<IShellServices>(AServices);
end;

function ShellServices: IShellServices;
begin
  if not TryShellServices(Result) then
  begin
    raise EShellError.Create(SRes(@SShellApiText2));
  end;
end;

procedure RegisterShellServices(const AServices: IShellServices);
begin
  TContextRegistry.Register<IShellServices>(AServices);
end;

procedure UnregisterShellServices(const AServices: IShellServices);
begin
  TContextRegistry.UnregisterInstance(IShellServices, AServices);
end;

function ShellApiCompatible(ARequired, AAvailable: Integer): Boolean;
begin
  Result := (ARequired >= 1) and (ARequired <= AAvailable);
end;

{$REGION 'TShell'}

class procedure TShell.RaiseMissing(AInfo: PTypeInfo);
begin
  raise EShellError.CreateFmt(SRes(@SShellApiText3), [string(AInfo^.Name)]);
end;

class function TShell.TryGet<T>(out AService: T): Boolean;
var
  LRoot: IShellServices;
begin
  AService := Default(T);
  if not TryShellServices(LRoot) then
  begin
    Exit(False);
  end;

  Result := LRoot.Supports(TContextRegistry.GuidOf<T>, AService);
end;

class function TShell.Get<T>: T;
begin
  if not TryGet<T>(Result) then
  begin
    RaiseMissing(TypeInfo(T));
  end;
end;

class function TShell.Available: Boolean;
var
  LRoot: IShellServices;
begin
  Result := TryShellServices(LRoot);
end;

class procedure TShell.RequireApi(AVersion: Integer);
begin
  var LHas := ShellServices.ApiVersion;
  if not ShellApiCompatible(AVersion, LHas) then
  begin
    raise EShellError.CreateFmt(SRes(@SShellApiText4), [AVersion, LHas]);
  end;
end;

{$ENDREGION}

{$REGION 'TShellServiceTable'}

constructor TShellServiceTable.Create(const AHostVersion: string; AApiVersion: Integer);
begin
  inherited Create;
  FHostVersion := AHostVersion;
  FApiVersion := AApiVersion;
  FItems := TDictionary<TGUID, IInterface>.Create;
end;

destructor TShellServiceTable.Destroy;
begin
  FItems.Free;
  inherited;
end;

procedure TShellServiceTable.Add(const AIID: TGUID; const AService: IInterface);
begin
  if AService = nil then
  begin
    Remove(AIID);
    Exit;
  end;

  FItems.AddOrSetValue(AIID, AService);
end;

procedure TShellServiceTable.Remove(const AIID: TGUID);
begin
  FItems.Remove(AIID);
end;

procedure TShellServiceTable.Clear;
begin
  FItems.Clear;
end;

function TShellServiceTable.Count: Integer;
begin
  Result := FItems.Count;
end;

function TShellServiceTable.ApiVersion: Integer;
begin
  Result := FApiVersion;
end;

function TShellServiceTable.HostVersion: string;
begin
  Result := FHostVersion;
end;

function TShellServiceTable.Supports(const IID: TGUID; out Svc): Boolean;
var
  LService: IInterface;
begin
  Pointer(Svc) := nil;
  Result := FItems.TryGetValue(IID, LService) and (LService.QueryInterface(IID, Svc) = S_OK);
end;

{$ENDREGION}

var
  ApiResStrings: array[0..3] of TResStringItem;

initialization
  ApiResStrings[0].Res := @SShellApiText1; ApiResStrings[0].Name := 'SShellApiText1';
  ApiResStrings[1].Res := @SShellApiText2; ApiResStrings[1].Name := 'SShellApiText2';
  ApiResStrings[2].Res := @SShellApiText3; ApiResStrings[2].Name := 'SShellApiText3';
  ApiResStrings[3].Res := @SShellApiText4; ApiResStrings[3].Name := 'SShellApiText4';
  RegisterLangStrings('AppShell.Api', ApiResStrings);
  RegisterLangText('en', ShellLangEnglish);

finalization
  UnregisterLangStrings(ApiResStrings);

end.
