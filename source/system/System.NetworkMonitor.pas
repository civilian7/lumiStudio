/// <summary>
///   네트워크 감시 컴포넌트. 네트워크가 끊기고 이어진 것과, 이 PC 의 주소가 바뀐 것을 알립니다.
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
///   <para><b>모아서 알린다.</b> 선 하나를 뽑아도 Windows 는 여러 번 알린다. <c>DelayMs</c> 동안 조용해지면 상태를 다시 읽고,
///   앞의 상태와 다를 때만 한 번 알린다. 그 사이에 끊겼다가 그대로 돌아온 것은 알리지 않는다.</para>
///   <para>주의: 네트워크가 있다는 것이 서버에 닿는다는 뜻은 아니다. 서버가 멈췄거나 VPN 이 끊긴 것은 여기서 알 수 없다. 요청의
///   실패를 처리하는 일은 그대로 필요하고, 이 이벤트는 다시 시도할 때를 고르는 데 쓴다. 인터넷이 되는지는 Windows 가 판단한
///   값이고, 사내망처럼 인터넷이 막힌 곳에서는 서버에 닿아도 <c>ncLocal</c> 이다.</para>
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
  /// <summary>네트워크를 감시하지 못했을 때의 예외. <c>ErrorCode</c> 는 Windows 오류 코드.</summary>
  ENetworkMonitor = class(EOSError);

  /// <summary>어디까지 닿는지. Windows 의 판단이다.</summary>
  TNetworkConnectivity = (
    /// <summary>Windows 가 알려 주지 않는다(Windows 10 2004 앞의 판에서는 끊긴 것만 안다).</summary>
    ncUnknown,
    /// <summary>끊겼다.</summary>
    ncNone,
    /// <summary>가까운 네트워크까지만.</summary>
    ncLocal,
    /// <summary>인터넷이 있지만 로그인 화면(카페, 호텔)처럼 막힌 것이 있다.</summary>
    ncLimited,
    ncInternet
  );

  /// <summary>이 PC 의 주소 하나. 루프백과 자동으로 붙은 주소(169.254, fe80)는 들지 않는다.</summary>
  TNetworkAddress = record
    /// <summary>어댑터의 이름(<c>이더넷</c>, <c>Wi-Fi</c>).</summary>
    Adapter: string;
    Address: string;
    /// <summary>밖으로 나가는 길(게이트웨이)이 있는 어댑터인지. 가상 스위치의 어댑터에는 대개 없다.</summary>
    HasGateway: Boolean;
  end;

  /// <summary>한 순간의 네트워크.</summary>
  TNetworkState = record
    Connectivity: TNetworkConnectivity;
    /// <summary>쓴 만큼 내거나 한도가 있는 연결. 큰 내려받기를 미루는 데 쓴다. <c>MeteredKnown</c> 이 False 면 모르는 것이다.</summary>
    Metered: Boolean;
    MeteredKnown: Boolean;
    /// <summary>이어진 어댑터의 주소들.</summary>
    Addresses: TArray<TNetworkAddress>;

    /// <summary>네트워크가 있는지. <c>ncUnknown</c> 이면 주소가 있는지로 본다.</summary>
    function HasNetwork: Boolean;
    function HasInternet: Boolean;
    function SameAddresses(const AOther: TNetworkState): Boolean;
  end;

  /// <summary>바뀐 일 하나.</summary>
  TNetworkChange = record
    Old: TNetworkState;
    State: TNetworkState;
    /// <summary>끊겼다.</summary>
    Lost: Boolean;
    /// <summary>끊겼다가 이어졌다.</summary>
    Restored: Boolean;
    ConnectivityChanged: Boolean;
    MeteredChanged: Boolean;
    AddressesChanged: Boolean;

    class function Between(const AOld, AState: TNetworkState): TNetworkChange; static;
    /// <summary>바뀐 것이 있는지.</summary>
    function Any: Boolean;
  end;

  TNetworkChangeEvent = procedure(Sender: TObject; const AChange: TNetworkChange) of object;
  TNetworkStateReader = reference to function: TNetworkState;

  /// <summary>네트워크 감시.</summary>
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

    /// <summary>지금의 네트워크. 감시를 켜지 않아도 된다. 켤 때의 상태는 이벤트로 오지 않으므로 처음에는 이것으로 본다.</summary>
    class function Current: TNetworkState; static;

    /// <summary>상태를 읽는 함수. 비우면 <see cref="Current"/>. 시험에서 바꾼다. 감시의 스레드에서 부르고, 켤 때의 것을 쓴다.</summary>
    property Reader: TNetworkStateReader read FReader write FReader;
  published
    /// <summary>이만큼 조용해진 뒤에 알린다(ms). 계속 바뀌면 5초마다 본다.</summary>
    property DelayMs: Cardinal read FDelayMs write SetDelayMs default 500;

    /// <summary>끊기거나, 이어지거나, 주소가 바뀌었을 때. 켤 때의 상태는 알리지 않는다.</summary>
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
