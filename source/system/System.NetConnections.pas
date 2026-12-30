/// <summary>
///   Reads TCP connections, listening ports and UDP ports of this PC together with the processes using them: "who uses
///   the port".
/// </summary>
/// <remarks>
///   <code>
///   for var Item in TNetConnections.FindPort(8080) do
///     Memo1.Lines.Add(Format('%s %s:%d - %s', [Item.StateText, Item.LocalAddress, Item.LocalPort, Item.ProcessText]));
///   </code>
///   <para>A table as of the moment of the call. All connections and process IDs show even without administrator
///   rights. If the table cannot be read, an exception (<c>EOSError</c>) is raised rather than an empty list.</para>
/// </remarks>
unit System.NetConnections;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Kind of table.</summary>
  TNetTable = (ntTcp4, ntTcp6, ntUdp4, ntUdp6);
  TNetTables = set of TNetTable;

  /// <summary>State of a TCP connection. UDP has no state, so <c>tsNone</c>.</summary>
  TTcpState = (tsNone, tsClosed, tsListening, tsSynSent, tsSynReceived, tsEstablished, tsFinWait1, tsFinWait2,
    tsCloseWait, tsClosing, tsLastAck, tsTimeWait, tsDeleting);

  /// <summary>One connection or port.</summary>
  TNetConnection = record
    Table: TNetTable;
    LocalAddress: string;
    LocalPort: Word;
    /// <summary>Remote address. Listening ports and UDP have no peer, so an empty string.</summary>
    RemoteAddress: string;
    RemotePort: Word;
    State: TTcpState;
    /// <summary>Process using it. 0 if there is no owner, like a connection left after close (<c>tsTimeWait</c>).</summary>
    ProcessId: Cardinal;
    /// <summary>Executable name of the process. Empty string if <c>ProcessKnown</c> is False.</summary>
    ProcessName: string;
    /// <summary>Whether the process name was obtained. A process that ended while the table was read gives no name.</summary>
    ProcessKnown: Boolean;

    function IsIPv6: Boolean;
    function IsTcp: Boolean;
    function IsListening: Boolean;
    /// <summary>Process name to show. Says so if it could not be obtained or there is no owner.</summary>
    function ProcessText: string;
    /// <summary>State name used by netstat (<c>LISTENING</c>, <c>ESTABLISHED</c> …). Empty string for UDP.</summary>
    function StateText: string;
  end;

  /// <summary>Connection and port query.</summary>
  TNetConnections = class
  public const
    AllTables = [ntTcp4, ntTcp6, ntUdp4, ntUdp6];
  strict private
    class procedure AppendTable(ATable: TNetTable; var AItems: TArray<TNetConnection>; var ACount: Integer); static;
    class procedure FillProcessNames(var AItems: TArray<TNetConnection>); static;
    class function  ReadTable(ATable: TNetTable): TBytes; static;
  public
    /// <summary>All connections and ports.</summary>
    class function List(ATables: TNetTables = AllTables): TArray<TNetConnection>; static;
    /// <summary>Those ready to receive: listening TCP ports and open UDP ports.</summary>
    class function Listening(ATables: TNetTables = AllTables): TArray<TNetConnection>; static;
    /// <summary>Finds by a port number of this PC. Both listeners and connections made on that port show.</summary>
    class function FindPort(APort: Word; ATables: TNetTables = AllTables): TArray<TNetConnection>; static;
    /// <summary>Finds by process ID.</summary>
    class function FindProcess(AProcessId: Cardinal; ATables: TNetTables = AllTables): TArray<TNetConnection>; static;
  end;

resourcestring
  SNetConnectionsReadFailed = '네트워크 연결 표를 읽지 못했습니다: %s';
  SNetConnectionsUnknownProcess = '이름을 얻지 못함(PID %d)';
  SNetConnectionsNoProcess = '프로세스 없음';

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Lang,
  System.Process,
  Winapi.Windows,
  Win32.Delphi,
  Win32.NetworkManagement.IpHelper;
{$ENDREGION}

const
  FAMILY_IPV4 = 2;
  FAMILY_IPV6 = 23;

  { 표가 부를 때마다 커지는 PC 에서도 끝나게 한다 }
  MAX_TRIES = 10;

type
  { 표의 첫 줄 앞에 줄 수가 있다 }
  PTableHeader = ^TTableHeader;
  TTableHeader = record
    Count: Cardinal;
  end;

function PortOf(ANetworkOrder: Cardinal): Word;
begin
  { 아래 16비트만 뜻이 있다. 나머지는 채워지지 않을 수 있다. }
  Result := Swap(Word(ANetworkOrder and $FFFF));
end;

function AddressText4(AAddress: Cardinal): string;
begin
  Result := Format('%d.%d.%d.%d', [AAddress and $FF, (AAddress shr 8) and $FF, (AAddress shr 16) and $FF, AAddress shr 24]);
end;

function AddressText6(const AAddress; AScopeId: Cardinal): string;
begin
  var Buffer: array[0..63] of WideChar;
  FillChar(Buffer, SizeOf(Buffer), 0);
  RtlIpv6AddressToStringW(Win32.Delphi.PIN6_ADDR(@AAddress), @Buffer[0]);
  Result := PWideChar(@Buffer[0]);

  if AScopeId <> 0 then
    Result := Result + '%' + AScopeId.ToString;
end;

{$REGION 'TNetConnection'}
function TNetConnection.IsIPv6: Boolean;
begin
  Result := Table in [ntTcp6, ntUdp6];
end;

function TNetConnection.IsListening: Boolean;
begin
  Result := (State = tsListening) or not IsTcp;
end;

function TNetConnection.IsTcp: Boolean;
begin
  Result := Table in [ntTcp4, ntTcp6];
end;

function TNetConnection.ProcessText: string;
begin
  if ProcessKnown then
    Exit(ProcessName);
  if ProcessId = 0 then
    Exit(SRes(@SNetConnectionsNoProcess));
  Result := SRes(@SNetConnectionsUnknownProcess, [ProcessId]);
end;

function TNetConnection.StateText: string;
const
  Texts: array[TTcpState] of string = ('', 'CLOSED', 'LISTENING', 'SYN_SENT', 'SYN_RECEIVED', 'ESTABLISHED',
    'FIN_WAIT_1', 'FIN_WAIT_2', 'CLOSE_WAIT', 'CLOSING', 'LAST_ACK', 'TIME_WAIT', 'DELETE_TCB');
begin
  Result := Texts[State];
end;
{$ENDREGION}

{$REGION 'TNetConnections'}
class procedure TNetConnections.AppendTable(ATable: TNetTable; var AItems: TArray<TNetConnection>; var ACount: Integer);
const
  RowSizes: array[TNetTable] of Integer = (SizeOf(MIB_TCPROW_OWNER_PID), SizeOf(MIB_TCP6ROW_OWNER_PID),
    SizeOf(MIB_UDPROW_OWNER_PID), SizeOf(MIB_UDP6ROW_OWNER_PID));
begin
  var Data := ReadTable(ATable);
  if Length(Data) < SizeOf(TTableHeader) then
    Exit;

  var RowCount := Integer(PTableHeader(@Data[0]).Count);
  if ACount + RowCount > Length(AItems) then
    SetLength(AItems, ACount + RowCount);

  var Row: PByte := @Data[SizeOf(TTableHeader)];
  for var I := 0 to RowCount - 1 do
  begin
    var Item := Default(TNetConnection);
    Item.Table := ATable;
    var NativeState: Cardinal := 0;

    case ATable of
      ntTcp4:
        begin
          var Tcp4: ^MIB_TCPROW_OWNER_PID := Pointer(Row);
          NativeState := Tcp4.dwState;
          Item.LocalAddress := AddressText4(Tcp4.dwLocalAddr);
          Item.LocalPort := PortOf(Tcp4.dwLocalPort);
          Item.RemoteAddress := AddressText4(Tcp4.dwRemoteAddr);
          Item.RemotePort := PortOf(Tcp4.dwRemotePort);
          Item.ProcessId := Tcp4.dwOwningPid;
        end;
      ntTcp6:
        begin
          var Tcp6: ^MIB_TCP6ROW_OWNER_PID := Pointer(Row);
          NativeState := Tcp6.dwState;
          Item.LocalAddress := AddressText6(Tcp6.ucLocalAddr, Tcp6.dwLocalScopeId);
          Item.LocalPort := PortOf(Tcp6.dwLocalPort);
          Item.RemoteAddress := AddressText6(Tcp6.ucRemoteAddr, Tcp6.dwRemoteScopeId);
          Item.RemotePort := PortOf(Tcp6.dwRemotePort);
          Item.ProcessId := Tcp6.dwOwningPid;
        end;
      ntUdp4:
        begin
          var Udp4: ^MIB_UDPROW_OWNER_PID := Pointer(Row);
          Item.LocalAddress := AddressText4(Udp4.dwLocalAddr);
          Item.LocalPort := PortOf(Udp4.dwLocalPort);
          Item.ProcessId := Udp4.dwOwningPid;
        end;
      ntUdp6:
        begin
          var Udp6: ^MIB_UDP6ROW_OWNER_PID := Pointer(Row);
          Item.LocalAddress := AddressText6(Udp6.ucLocalAddr, Udp6.dwLocalScopeId);
          Item.LocalPort := PortOf(Udp6.dwLocalPort);
          Item.ProcessId := Udp6.dwOwningPid;
        end;
    end;

    { MIB_TCP_STATE 는 1(CLOSED)부터 12(DELETE_TCB)까지다 }
    if NativeState <= Cardinal(Ord(High(TTcpState))) then
      Item.State := TTcpState(NativeState);

    { 듣는 포트의 상대 자리에는 뜻 없는 값이 있다 }
    if Item.State = tsListening then
    begin
      Item.RemoteAddress := '';
      Item.RemotePort := 0;
    end;

    AItems[ACount] := Item;
    Inc(ACount);
    Inc(Row, RowSizes[ATable]);
  end;
end;

class procedure TNetConnections.FillProcessNames(var AItems: TArray<TNetConnection>);
begin
  if AItems = nil then
    Exit;

  var Names := TDictionary<Cardinal, string>.Create;
  try
    for var Process in TProcess.ListBasic do
      Names.AddOrSetValue(Process.Pid, Process.Name);

    for var I := 0 to High(AItems) do
    begin
      if AItems[I].ProcessId <> 0 then
        AItems[I].ProcessKnown := Names.TryGetValue(AItems[I].ProcessId, AItems[I].ProcessName);
    end;
  finally
    Names.Free;
  end;
end;

class function TNetConnections.FindPort(APort: Word; ATables: TNetTables): TArray<TNetConnection>;
begin
  Result := nil;
  for var Item in List(ATables) do
  begin
    if Item.LocalPort = APort then
      Result := Result + [Item];
  end;
end;

class function TNetConnections.FindProcess(AProcessId: Cardinal; ATables: TNetTables): TArray<TNetConnection>;
begin
  Result := nil;
  for var Item in List(ATables) do
  begin
    if Item.ProcessId = AProcessId then
      Result := Result + [Item];
  end;
end;

class function TNetConnections.List(ATables: TNetTables): TArray<TNetConnection>;
begin
  Result := nil;
  var Count := 0;
  for var Table := Low(TNetTable) to High(TNetTable) do
  begin
    if Table in ATables then
      AppendTable(Table, Result, Count);
  end;

  SetLength(Result, Count);
  FillProcessNames(Result);
end;

class function TNetConnections.Listening(ATables: TNetTables): TArray<TNetConnection>;
begin
  Result := nil;
  for var Item in List(ATables) do
  begin
    if Item.IsListening then
      Result := Result + [Item];
  end;
end;

class function TNetConnections.ReadTable(ATable: TNetTable): TBytes;
begin
  Result := nil;
  var Size: Cardinal := 32 * 1024;
  var Code: Cardinal := ERROR_INSUFFICIENT_BUFFER;

  for var I := 1 to MAX_TRIES do
  begin
    { 두 호출 사이에 연결이 늘 수 있어 알려 준 크기보다 넉넉히 잡는다 }
    SetLength(Result, Size);
    case ATable of
      ntTcp4: Code := GetExtendedTcpTable(@Result[0], @Size, True, FAMILY_IPV4, TCP_TABLE_OWNER_PID_ALL, 0);
      ntTcp6: Code := GetExtendedTcpTable(@Result[0], @Size, True, FAMILY_IPV6, TCP_TABLE_OWNER_PID_ALL, 0);
      ntUdp4: Code := GetExtendedUdpTable(@Result[0], @Size, True, FAMILY_IPV4, UDP_TABLE_OWNER_PID, 0);
      ntUdp6: Code := GetExtendedUdpTable(@Result[0], @Size, True, FAMILY_IPV6, UDP_TABLE_OWNER_PID, 0);
    end;

    if Code = 0 then
      Exit;
    { 이 PC 에 그 프로토콜이 없다: 연결도 없다 }
    if Code = ERROR_NOT_SUPPORTED then
      Exit(nil);
    if Code <> ERROR_INSUFFICIENT_BUFFER then
      Break;
    Size := Size + Size div 4 + 4096;
  end;

  var Error := EOSError.Create(SRes(@SNetConnectionsReadFailed, [SysErrorMessage(Code)]));
  Error.ErrorCode := Code;
  raise Error;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  NetConnectionsResStrings: array[0..2] of TResStringItem;

initialization
  NetConnectionsResStrings[0].Res := @SNetConnectionsReadFailed; NetConnectionsResStrings[0].Name := 'SNetConnectionsReadFailed';
  NetConnectionsResStrings[1].Res := @SNetConnectionsUnknownProcess; NetConnectionsResStrings[1].Name := 'SNetConnectionsUnknownProcess';
  NetConnectionsResStrings[2].Res := @SNetConnectionsNoProcess; NetConnectionsResStrings[2].Name := 'SNetConnectionsNoProcess';
  RegisterLangStrings('System.NetConnections', NetConnectionsResStrings);

finalization
  UnregisterLangStrings(NetConnectionsResStrings);

end.
