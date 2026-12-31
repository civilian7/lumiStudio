/// <summary>
///   Network monitoring component. Reports the network being lost and restored and this PC's addresses changing.
/// </summary>
/// <remarks>
///   <code>
///   procedure TMainForm.NetworkMonitor1Change(Sender: TObject; const AChange: TNetworkChange);
///   begin
///     OfflineLabel.Visible := not AChange.State.HasNetwork;
///     if AChange.Restored then
///       SendPendingRows;
///   end;
///   </code>
///
///   <para>Reports in batches. Pulling one cable makes Windows report several times. After <c>DelayMs</c> of
///   quiet the state is reread and reported once only if it differs from the previous state. Being lost and returning
///   as before in between is not reported.</para>
///   <para>Warning: having a network does not mean the server is reachable. A stopped server or a dropped VPN cannot be
///   known here. Handling request failures is still needed, and this event is used to choose when to retry. Whether the
///   internet works is the judgment of Windows, and where the internet is blocked, as on a company network, it is
///   <c>ncLocal</c> even though the server is reachable.</para>
/// </remarks>
unit System.NetworkMonitor;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring;
{$ENDREGION}

type
  /// <summary>Exception when the network cannot be monitored. <c>ErrorCode</c> is the Windows error code.</summary>
  ENetworkMonitor = class(EOSError);

  /// <summary>How far it reaches. The judgment of Windows.</summary>
  TNetworkConnectivity = (
    /// <summary>Windows does not tell (on versions before Windows 10 2004 only loss is known).</summary>
    ncUnknown,
    /// <summary>Lost.</summary>
    ncNone,
    /// <summary>Only up to the nearby network.</summary>
    ncLocal,
    /// <summary>There is internet but something blocks it, like a login page (cafe, hotel).</summary>
    ncLimited,
    ncInternet
  );

  /// <summary>One address of this PC. Loopback and automatically assigned addresses (169.254, fe80) are not included.</summary>
  TNetworkAddress = record
    /// <summary>Adapter name (<c>'이더넷'</c>, <c>Wi-Fi</c>).</summary>
    Adapter: string;
    Address: string;
    /// <summary>Whether the adapter has a way out (gateway). Virtual switch adapters usually do not.</summary>
    HasGateway: Boolean;
  end;

  /// <summary>The network at one moment.</summary>
  TNetworkState = record
    Connectivity: TNetworkConnectivity;
    /// <summary>A pay-per-use or capped connection. Used to postpone large downloads. Unknown if <c>MeteredKnown</c> is False.</summary>
    Metered: Boolean;
    MeteredKnown: Boolean;
    /// <summary>Addresses of the connected adapters.</summary>
    Addresses: TArray<TNetworkAddress>;

    /// <summary>Whether there is a network. If <c>ncUnknown</c>, judged by whether there is an address.</summary>
    function HasNetwork: Boolean;
    function HasInternet: Boolean;
    function SameAddresses(const AOther: TNetworkState): Boolean;
  end;

  /// <summary>One change.</summary>
  TNetworkChange = record
    Old: TNetworkState;
    State: TNetworkState;
    /// <summary>Lost.</summary>
    Lost: Boolean;
    /// <summary>Was lost and restored.</summary>
    Restored: Boolean;
    ConnectivityChanged: Boolean;
    MeteredChanged: Boolean;
    AddressesChanged: Boolean;

    class function Between(const AOld, AState: TNetworkState): TNetworkChange; static;
    /// <summary>Whether there is a change.</summary>
    function Any: Boolean;
  end;

  TNetworkChangeEvent = procedure(Sender: TObject; const AChange: TNetworkChange) of object;
  TNetworkStateReader = reference to function: TNetworkState;

  /// <summary>Network monitoring.</summary>
  TNetworkMonitor = class(TSystemMonitor)
  strict private
    FDelayMs: Cardinal;
    FReader: TNetworkStateReader;

    FOnChange: TNetworkChangeEvent;
    procedure SetDelayMs(AValue: Cardinal);
  protected
    function  CreateSession: IMonitorSession; override;
    procedure DoChange(const AChange: TNetworkChange);
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>The current network. Monitoring need not be on. The state at turn-on does not arrive as an event, so look here.</summary>
    class function Current: TNetworkState; static;

    /// <summary>Function reading the state. <see cref="Current"/> if empty. Replaced in tests. Called on the monitor thread; the one at turn-on is used.</summary>
    property Reader: TNetworkStateReader read FReader write FReader;
  published
    /// <summary>Reports after this much quiet (ms). If it keeps changing, it looks every 5 seconds.</summary>
    property DelayMs: Cardinal read FDelayMs write SetDelayMs default 500;

    /// <summary>When lost, restored or addresses changed. The state at turn-on is not reported.</summary>
    property OnChange: TNetworkChangeEvent read FOnChange write FOnChange;
  end;

resourcestring
  SNetworkReadFailed = '네트워크의 상태를 읽지 못했습니다.';
  SNetworkWatchFailed = '네트워크를 감시하지 못했습니다: %s';

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Lang,
  System.SysInfo,
  Winapi.Windows,
  Win32.Foundation,
  Win32.Networking.WinSock,
  Win32.NetworkManagement.IpHelper;
{$ENDREGION}

const
  DEFAULT_DELAY_MS = 500;
  MAX_SETTLE_MS = 5000;

type
  { Windows 10 2004 부터 있다. 정적으로 부르면 그 앞의 Windows 에서 앱이 뜨지 않는다. }
  TGetConnectivityHint = function(out AHint: NL_NETWORK_CONNECTIVITY_HINT): Cardinal; stdcall;
  TNotifyConnectivityHint = function(ACallback, AContext: Pointer; AInitial: ByteBool; out AHandle: THandle): Cardinal; stdcall;

  TNetworkSession = class(TMonitorSession)
  strict private
    FAddressNotice: THandle;
    FDelayMs: Cardinal;
    FHintNotice: THandle;
    FInterfaceNotice: THandle;
    FLast: TNetworkState;
    FMonitor: TNetworkMonitor;
    FReader: TNetworkStateReader;
    FSignal: THandle;
    procedure Compare;
    { 조용해질 때까지 기다린다. 멈추라고 했으면 False. }
    function  Settle: Boolean;
  protected
    procedure Close; override;
    procedure Open; override;
    procedure Run; override;
  public
    constructor Create(AMonitor: TNetworkMonitor);
    destructor Destroy; override;
  end;

function IpHelperRoutine(const AName: string): Pointer;
begin
  Result := GetProcAddress(GetModuleHandleW('iphlpapi.dll'), PAnsiChar(AnsiString(AName)));
end;

{ Windows 의 스레드에서 온다: 깨우기만 한다 }
procedure InterfaceNotice(AContext, ARow: Pointer; ANotice: Integer); stdcall;
begin
  SetEvent(THandle(AContext));
end;

{ 12바이트 구조체는 x64 에서 주소로 온다 }
procedure HintNotice(AContext, AHint: Pointer); stdcall;
begin
  SetEvent(THandle(AContext));
end;

procedure ReadHint(var AState: TNetworkState);
begin
  AState.Connectivity := ncUnknown;
  var Hint: TGetConnectivityHint;
  @Hint := IpHelperRoutine('GetNetworkConnectivityHint');
  var Native := Default(NL_NETWORK_CONNECTIVITY_HINT);
  if not Assigned(Hint) or (Hint(Native) <> ERROR_SUCCESS) then
  begin
    if AState.Addresses = nil then
      AState.Connectivity := ncNone;
    Exit;
  end;

  case Native.ConnectivityLevel of
    NetworkConnectivityLevelHintNone: AState.Connectivity := ncNone;
    NetworkConnectivityLevelHintLocalAccess: AState.Connectivity := ncLocal;
    NetworkConnectivityLevelHintConstrainedInternetAccess: AState.Connectivity := ncLimited;
    NetworkConnectivityLevelHintInternetAccess: AState.Connectivity := ncInternet;
  else
    AState.Connectivity := ncUnknown;
  end;
  AState.MeteredKnown := Native.ConnectivityCost <> NetworkConnectivityCostHintUnknown;
  AState.Metered := AState.MeteredKnown and (Native.ConnectivityCost <> NetworkConnectivityCostHintUnrestricted);
end;

{$REGION 'TNetworkState'}
function TNetworkState.HasInternet: Boolean;
begin
  Result := Connectivity = ncInternet;
end;

function TNetworkState.HasNetwork: Boolean;
begin
  if Connectivity = ncUnknown then
    Exit(Addresses <> nil);
  Result := Connectivity <> ncNone;
end;

function TNetworkState.SameAddresses(const AOther: TNetworkState): Boolean;
begin
  Result := Length(Addresses) = Length(AOther.Addresses);
  if not Result then
    Exit;

  for var I := 0 to High(Addresses) do
  begin
    if (Addresses[I].Adapter <> AOther.Addresses[I].Adapter) or (Addresses[I].Address <> AOther.Addresses[I].Address)
      or (Addresses[I].HasGateway <> AOther.Addresses[I].HasGateway) then
      Exit(False);
  end;
end;
{$ENDREGION}

{$REGION 'TNetworkChange'}
function TNetworkChange.Any: Boolean;
begin
  Result := Lost or Restored or ConnectivityChanged or MeteredChanged or AddressesChanged;
end;

class function TNetworkChange.Between(const AOld, AState: TNetworkState): TNetworkChange;
begin
  Result.Old := AOld;
  Result.State := AState;
  Result.Lost := AOld.HasNetwork and not AState.HasNetwork;
  Result.Restored := not AOld.HasNetwork and AState.HasNetwork;
  Result.ConnectivityChanged := AOld.Connectivity <> AState.Connectivity;
  Result.MeteredChanged := (AOld.Metered <> AState.Metered) or (AOld.MeteredKnown <> AState.MeteredKnown);
  Result.AddressesChanged := not AOld.SameAddresses(AState);
end;
{$ENDREGION}

{$REGION 'TNetworkSession'}
constructor TNetworkSession.Create(AMonitor: TNetworkMonitor);
begin
  inherited Create(AMonitor);
  FMonitor := AMonitor;
  FDelayMs := AMonitor.DelayMs;
  FReader := AMonitor.Reader;
  FSignal := CreateEvent(nil, False, False, nil);
  if FSignal = 0 then
    RaiseLastOSError;
end;

destructor TNetworkSession.Destroy;
begin
  if FSignal <> 0 then
    CloseHandle(FSignal);
  inherited;
end;

procedure TNetworkSession.Close;
begin
  { 도는 콜백이 끝날 때까지 기다린다. 콜백은 깨우기만 한다. }
  var Notices: TArray<THandle> := [FInterfaceNotice, FAddressNotice, FHintNotice];
  for var Notice in Notices do
  begin
    if Notice <> 0 then
      CancelMibChangeNotify2(Notice);
  end;
  FInterfaceNotice := 0;
  FAddressNotice := 0;
  FHintNotice := 0;
end;

procedure TNetworkSession.Compare;
begin
  var Now: TNetworkState;
  try
    Now := FReader();
  except
    { 다음 알림에 다시 읽는다 }
    on E: Exception do
    begin
      PostError(0, E.Message);
      Exit;
    end;
  end;

  var Change := TNetworkChange.Between(FLast, Now);
  FLast := Now;
  if not Change.Any then
    Exit;

  var Monitor := FMonitor;
  Post(
    procedure
    begin
      Monitor.DoChange(Change);
    end);
end;

procedure TNetworkSession.Open;

  procedure Check(ACode: Cardinal);
  begin
    if ACode = ERROR_SUCCESS then
      Exit;
    var Error := ENetworkMonitor.Create(SRes(@SNetworkWatchFailed, [SysErrorMessage(Integer(ACode))]));
    Error.ErrorCode := Integer(ACode);
    raise Error;
  end;

begin
  if not Assigned(FReader) then
    FReader :=
      function: TNetworkState
      begin
        Result := TNetworkMonitor.Current;
      end;

  { 등록하고 나서 읽는다: 그 사이에 바뀐 것을 놓치지 않는다 }
  Check(NotifyIpInterfaceChange(AF_UNSPEC, @InterfaceNotice, Pointer(FSignal), False, FInterfaceNotice));
  Check(NotifyUnicastIpAddressChange(AF_UNSPEC, @InterfaceNotice, Pointer(FSignal), False, FAddressNotice));

  { 인터넷이 되고 안 되는 것은 어댑터와 주소가 그대로인 채 바뀐다 }
  var NotifyHint: TNotifyConnectivityHint;
  @NotifyHint := IpHelperRoutine('NotifyNetworkConnectivityHintChange');
  if Assigned(NotifyHint) then
    Check(NotifyHint(@HintNotice, Pointer(FSignal), False, FHintNotice));

  FLast := FReader();
  { 읽는 동안 바뀌었을 수 있으니 한 번 더 견준다 }
  SetEvent(FSignal);
end;

procedure TNetworkSession.Run;
begin
  var Ignored: Integer;
  while Wait([FSignal], INFINITE, Ignored) <> mwStopped do
  begin
    if not Settle then
      Exit;
    Compare;
  end;
end;

function TNetworkSession.Settle: Boolean;
begin
  var Started := GetTickCount64;
  var Ignored: Integer;
  var Reason := mwSignaled;
  while (Reason = mwSignaled) and (GetTickCount64 - Started < MAX_SETTLE_MS) do
    Reason := Wait([FSignal], FDelayMs, Ignored);
  Result := Reason <> mwStopped;
end;
{$ENDREGION}

{$REGION 'TNetworkMonitor'}
constructor TNetworkMonitor.Create(AOwner: TComponent);
begin
  inherited;
  FDelayMs := DEFAULT_DELAY_MS;
end;

function TNetworkMonitor.CreateSession: IMonitorSession;
begin
  Result := TNetworkSession.Create(Self);
end;

class function TNetworkMonitor.Current: TNetworkState;
begin
  Result := Default(TNetworkState);

  var Adapters := TSysInfo.NetAdapters;
  { 선이 하나도 없어도 루프백은 있다: 비었으면 읽지 못한 것이다 }
  if Adapters = nil then
    raise ENetworkMonitor.Create(SRes(@SNetworkReadFailed));

  for var Adapter in Adapters do
  begin
    if not Adapter.IsUp or Adapter.IsLoopback then
      Continue;
    for var Text in Adapter.IpAddresses do
    begin
      if Text.StartsWith('169.254.') or Text.StartsWith('fe80:', True) then
        Continue;
      var Item: TNetworkAddress;
      Item.Adapter := Adapter.FriendlyName;
      Item.Address := Text;
      Item.HasGateway := Adapter.Gateways <> nil;
      Result.Addresses := Result.Addresses + [Item];
    end;
  end;

  { Windows 가 주는 차례는 바뀐다: 같은 주소들이 바뀐 것으로 보이지 않게 한다 }
  TArray.Sort<TNetworkAddress>(Result.Addresses, TComparer<TNetworkAddress>.Construct(
    function(const ALeft, ARight: TNetworkAddress): Integer
    begin
      Result := CompareStr(ALeft.Adapter, ARight.Adapter);
      if Result = 0 then
        Result := CompareStr(ALeft.Address, ARight.Address);
    end));
  ReadHint(Result);
end;

procedure TNetworkMonitor.DoChange(const AChange: TNetworkChange);
begin
  if Assigned(FOnChange) then
    FOnChange(Self, AChange);
end;

procedure TNetworkMonitor.SetDelayMs(AValue: Cardinal);
begin
  if FDelayMs = AValue then
    Exit;

  FDelayMs := AValue;
  Restart;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  NetworkMonitorResStrings: array[0..1] of TResStringItem;

initialization
  NetworkMonitorResStrings[0].Res := @SNetworkReadFailed; NetworkMonitorResStrings[0].Name := 'SNetworkReadFailed';
  NetworkMonitorResStrings[1].Res := @SNetworkWatchFailed; NetworkMonitorResStrings[1].Name := 'SNetworkWatchFailed';
  RegisterLangStrings('System.NetworkMonitor', NetworkMonitorResStrings);

finalization
  UnregisterLangStrings(NetworkMonitorResStrings);

end.
