/// <summary>
///   Core of communication (messaging) between forms and data modules.
///   An ILink (command envelope) is delivered to a target through TLinkManager, and the target processes the Request
///   with a registered command handler and fills the Response.
/// </summary>
/// <remarks>
/// Concepts:
///   - ILink     : envelope holding Command + Source/Target + Request/Response + Error
///   - ILinkable : a target that can receive links (form/data module). Identified by LinkName
///   - TLinkManager : global registry of linkables. Execute (a specific target) / Broadcast (all or group)
///   - TLinkDispatcher : Command -> handler map. A linkable holds one inside and delegates Execute
///
/// Unlike type-based pub/sub, Link is a model of 1:1 request/response, sending a request to a target named by name and
/// receiving a response, plus group broadcast.
/// </remarks>
unit System.Link;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Value;
{$ENDREGION}

type
  /// <summary>
  ///   Link (command envelope). The sender fills Command/Target/Request, and the receiver fills
  ///   Response/ErrorCode/Handled.
  /// </summary>
  ILink = interface
    ['{3166B154-4307-46FC-83C9-FADC2D7A28AF}']
    {$REGION 'Getter/Setter'}
    /// <summary>Returns the uppercase command name used to find the handler.</summary>
    function  GetCommand: string;
    /// <summary>Returns the link processing error code (initially 0, normal).</summary>
    function  GetErrorCode: Integer;
    /// <summary>Returns a string describing the link processing error.</summary>
    function  GetErrorMessage: string;
    /// <summary>Returns the value recorded as whether the receiver handled the command.</summary>
    function  GetHandled: Boolean;
    /// <summary>Returns the request parameter object that the sender fills and the receiver reads.</summary>
    function  GetRequest: IValue;
    /// <summary>Returns the response parameter object that the receiver fills and the sender reads.</summary>
    function  GetResponse: IValue;
    /// <summary>Returns the name used to exclude the sender in a broadcast when no sender instance is given.</summary>
    function  GetSource: string;
    /// <summary>Returns the registered name used to find the receiving target in a single delivery.</summary>
    function  GetTarget: string;
    /// <summary>Converts the command name used to find the handler to uppercase and stores it.</summary>
    procedure SetCommand(const AValue: string);
    /// <summary>Records an integer code for the link processing result (0 is normal).</summary>
    procedure SetErrorCode(const AValue: Integer);
    /// <summary>Records a string describing the link processing error.</summary>
    procedure SetErrorMessage(const AValue: string);
    /// <summary>Records a value saying whether the receiver handled the command.</summary>
    procedure SetHandled(const AValue: Boolean);
    /// <summary>Sets the name to use to exclude the sender when no sender instance is passed in a broadcast.</summary>
    procedure SetSource(const AValue: string);
    /// <summary>Sets the registered name of the target that receives the link in a single delivery.</summary>
    procedure SetTarget(const AValue: string);
    {$ENDREGION}

    /// <summary>Command name (case-insensitive, normalized to uppercase internally).</summary>
    property Command: string read GetCommand write SetCommand;
    /// <summary>Processing error code (0 = normal). Set by the receiver.</summary>
    property ErrorCode: Integer read GetErrorCode write SetErrorCode;
    /// <summary>Error message. Set by the receiver.</summary>
    property ErrorMessage: string read GetErrorMessage write SetErrorMessage;
    /// <summary>True if the receiver handled the command. Set automatically by the dispatcher.</summary>
    property Handled: Boolean read GetHandled write SetHandled;
    /// <summary>Request parameters (sender → receiver).</summary>
    property Request: IValue read GetRequest;
    /// <summary>Response parameters (receiver → sender).</summary>
    property Response: IValue read GetResponse;
    /// <summary>Sender identification name (optional).</summary>
    property Source: string read GetSource write SetSource;
    /// <summary>LinkName of the receiving target.</summary>
    property Target: string read GetTarget write SetTarget;
  end;

  /// <summary>
  ///   A target that can receive links (form, data module etc.).
  /// </summary>
  ILinkable = interface
    ['{D8557D65-8A91-471E-9A07-1CCAF1D53A8C}']
    {$REGION 'Getter/Setter'}
    /// <summary>Returns the group name used to decide whether to receive a group broadcast.</summary>
    function  GetGroupName: string;
    /// <summary>Returns the name the link manager uses to register and find the receiving target.</summary>
    function  GetLinkName: string;
    /// <summary>Sets the group name compared when deciding whether to receive a group broadcast.</summary>
    procedure SetGroupName(const AValue: string);
    {$ENDREGION}

    /// <summary>Processes a received link.</summary>
    procedure LinkExecute(const ALink: ILink);

    /// <summary>Broadcast group name (optional).</summary>
    property GroupName: string read GetGroupName write SetGroupName;
    /// <summary>Target identification name (usually the class name without the 'T' prefix).</summary>
    property LinkName: string read GetLinkName;
  end;

  /// <summary>Command handler.</summary>
  TLinkProc = reference to procedure(const ALink: ILink);

  /// <summary>
  ///   Default ILink implementation (reference counted). Creating with TLink.New is recommended.
  /// </summary>
  TLink = class(TInterfacedObject, ILink)
  strict private
    FCommand: string;
    FErrorCode: Integer;
    FErrorMessage: string;
    FHandled: Boolean;
    FRequest: IValue;
    FResponse: IValue;
    FSource: string;
    FTarget: string;

    {$REGION 'Getter/Setter'}
    function  GetCommand: string;
    function  GetErrorCode: Integer;
    function  GetErrorMessage: string;
    function  GetHandled: Boolean;
    function  GetRequest: IValue;
    function  GetResponse: IValue;
    function  GetSource: string;
    function  GetTarget: string;
    procedure SetCommand(const AValue: string);
    procedure SetErrorCode(const AValue: Integer);
    procedure SetErrorMessage(const AValue: string);
    procedure SetHandled(const AValue: Boolean);
    procedure SetSource(const AValue: string);
    procedure SetTarget(const AValue: string);
    {$ENDREGION}
  public
    constructor Create(const ACommand: string);

    /// <summary>Creates a new link.</summary>
    class function New(const ACommand: string): ILink; static;
  end;

  /// <summary>
  ///   Command dispatch table. A linkable (form, data module) holds it inside, registers handlers with AddCommand and
  ///   distributes incoming links with Execute.
  /// </summary>
  TLinkDispatcher = class
  strict private
    FCommands: TDictionary<string, TLinkProc>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Registers (or replaces) a command handler.</summary>
    procedure Add(const ACommand: string; const AProc: TLinkProc);
    /// <summary>Removes a command handler.</summary>
    procedure Remove(const ACommand: string);
    /// <summary>Whether there is a handler for the command.</summary>
    function  Contains(const ACommand: string): Boolean;
    /// <summary>
    ///   Calls the handler matching the link's Command.
    ///   If called, marks ALink.Handled := True and returns True.
    /// </summary>
    function  Execute(const ALink: ILink): Boolean;
  end;

  /// <summary>Violation of link delivery rules (depth exceeded, thread policy violated).</summary>
  ELinkError = class(Exception);

  /// <summary>What to do when <c>Execute</c>/<c>Broadcast</c>/<c>Send</c> is called off the main thread.</summary>
  TLinkThreadPolicy = (
    /// <summary>Passes to the main thread and runs there (default). The calling thread waits until it ends.</summary>
    ltpSynchronize,
    /// <summary>Raises <c>ELinkError</c>.</summary>
    ltpRaise,
    /// <summary>Runs as is on the calling thread. Only when receivers are thread safe.</summary>
    ltpCallerThread);

  /// <summary>Notifies when one broadcast receiver raised an exception.</summary>
  TLinkErrorProc = reference to procedure(const ALinkable: ILinkable; const ALink: ILink;
    const AError: Exception);

const
  /// <summary>A broadcast receiver's handler raised an exception (the first one is in <c>ErrorMessage</c>).</summary>
  LINK_E_HANDLER = -1;

type
  /// <summary>
  ///   Global registry of linkables + message router. The registry is thread safe, and receivers are called on the main
  ///   thread (<see cref="ThreadPolicy"/>).
  /// </summary>
  /// <remarks>
  ///   Warning: the traps below really occur with runtime packages (dcc64 37.0). Each is blocked as follows.
  ///   <list type="bullet">
  ///     <item>L-1 A receiver <c>Free</c>ing another receiver during a broadcast would call a freed object → the
  ///       snapshot takes only keys, and registration is rechecked under the lock right before each call.</item>
  ///     <item>L-2 Sending from a worker thread would run form code on the worker thread → passed to the main
  ///       thread.</item>
  ///     <item>L-3 Unloading a BPL while its linkables remain causes an AV on the next broadcast → the owning module is
  ///       recorded at registration and forcibly unregistered on the module unload notification
  ///       (<c>AddModuleUnloadProc</c>).</item>
  ///     <item>L-4 If this unit is finalized before VCL at exit, <c>Unregister</c> of remaining forms would AV →
  ///       calls after the registry is freed do nothing.</item>
  ///     <item>L-5 One receiver's exception could stop the whole broadcast → isolated per receiver.</item>
  ///     <item>L-8 A circular broadcast overflows the stack → the delivery depth is capped by
  ///       <see cref="MaxDepth"/>.</item>
  ///     <item>L-9 <c>LinkName</c> at unregistration may differ from at registration → the registration key is
  ///       remembered.</item>
  ///   </list>
  ///   Test: <c>core/test/TestCore.Link.pas</c>.
  /// </remarks>
  TLinkManager = class sealed
  strict private
    type
      TEntry = record
        Linkable: ILinkable;
        Key: string;
        Module: HMODULE;
      end;
    /// <summary>
    ///   Several per name, because opening several copies of the same form makes names clash.
    /// </summary>
    /// <remarks>
    ///   Warning: it must not be one linkable per name (<c>TDictionary&lt;string, ILinkable&gt;</c>).
    ///   <c>TCustomForm.GetLinkName</c> returns the class name, so opening two of the same form gives the same
    ///   key and <c>AddOrSetValue</c> pushes out the first window. Then ① only the later window is notified,
    ///   and ② closing the later one removes even the registration of the living first window. To the user it
    ///   looks like "the linking works on and off".
    /// </remarks>
    class var FItems: TObjectDictionary<string, TList<ILinkable>>;
    /// <summary>Instance (object address) → registration key and owning module. Used for removal, recheck, cleanup.</summary>
    class var FIndex: TDictionary<Pointer, TEntry>;
    class var FThreadPolicy: TLinkThreadPolicy;
    class var FMaxDepth: Integer;
    class var FOnHandlerError: TLinkErrorProc;

    class constructor Create;
    class destructor Destroy;
    class function  NormKey(const AName: string): string; static;
    class function  InstanceKey(const ALinkable: ILinkable): Pointer; static;
    class function  OwnerModule(const ALinkable: ILinkable): HMODULE; static;
    class function  TryGetLive(AKey: Pointer; out ALinkable: ILinkable): Boolean; static;
    class procedure RemoveLocked(AKey: Pointer); static;
    class function  NeedMarshal: Boolean; static;
    class procedure EnterDepth; static;
    class procedure LeaveDepth; static;
    class procedure ReportHandlerError(const ALinkable: ILinkable; const ALink: ILink;
      const AError: Exception); static;
    class function  DoExecute(const ALink: ILink): Boolean; static;
    class procedure DoBroadcast(const ALink: ILink; const AGroupName: string;
      const ASender: ILinkable); static;
  public
    /// <summary>
    ///   Registers a linkable (keyed by <c>LinkName</c>).
    /// </summary>
    /// <remarks>
    ///   If the name already exists it is appended (not replaced). Registering the same instance twice leaves
    ///   one, so there is no duplicate notification.
    /// </remarks>
    class procedure Register(const ALinkable: ILinkable); static;
    /// <summary>Unregisters a linkable. Only that instance is removed; siblings remain.</summary>
    class procedure Unregister(const ALinkable: ILinkable); static;
    /// <summary>
    ///   Finds a linkable by <c>LinkName</c> (<c>nil</c> if none).
    /// </summary>
    /// <remarks>
    ///   With several of the same name, returns the most recently registered: it is natural that the window just
    ///   opened is the target.
    ///   To point at a specific window, give each instance a different <c>LinkName</c>.
    /// </remarks>
    class function  Find(const ALinkName: string): ILinkable; static;
    /// <summary>All linkables registered under that name. Empty array if none.</summary>
    class function  FindAll(const ALinkName: string): TArray<ILinkable>; static;

    /// <summary>
    ///   Delivers the link to the target named by ALink.Target.
    ///   Returns True if delivered.
    /// </summary>
    class function  Execute(const ALink: ILink): Boolean; static;
    /// <summary>
    ///   Broadcasts a link. To all if <c>AGroupName</c> is empty, otherwise only to that group.
    /// </summary>
    /// <param name="ALink">Link to send.</param>
    /// <param name="AGroupName">Group name. Empty means all.</param>
    /// <param name="ASender">
    ///   The sender itself. If given, only that instance is excluded and all others receive it.
    /// </param>
    /// <remarks>
    ///   Warning: if you open several copies of the same form, pass <c>ASender</c>. Without it the sender is
    ///   excluded by <c>ALink.Source</c> (the name), and since names do not tell instances apart, sibling windows of
    ///   the same name are excluded too: sending from one of three order windows, the other two do not receive
    ///   either. No problem if names differ per instance.
    /// </remarks>
    class procedure Broadcast(const ALink: ILink; const AGroupName: string = '';
      const ASender: ILinkable = nil); static;

    /// <summary>
    ///   Convenience method that makes a link, delivers it to Target and returns it.
    ///   AConfigure can fill the Request and so on; read Response/Error from the returned link.
    /// </summary>
    /// <example>
    ///   var L := TLinkManager.Send('frmOrder', 'GetTotal',
    ///     procedure(ALink: ILink)
    ///     begin
    ///       ALink.Request.I['orderId'] := 42;
    ///     end);
    ///   ShowMessage(L.Response.S['total']);
    /// </example>
    class function  Send(const ATarget, ACommand: string; const AConfigure: TProc<ILink> = nil): ILink; static;

    /// <summary>
    ///   Number of registered linkable instances. 3 if there are three of the same name (not the name count).
    /// </summary>
    class function  Count: Integer; static;
    /// <summary>Number of distinct registered <c>LinkName</c>s.</summary>
    class function  NameCount: Integer; static;

    /// <summary>
    ///   Unregisters all linkables whose class is in that module (exe or BPL) and returns their number.
    /// </summary>
    /// <remarks>
    ///   Called automatically on package unload (<c>AddModuleUnloadProc</c>). If greater than 0, the BPL was unloaded
    ///   without closing its screens and data modules, so it is reported to debug output.
    ///   It can also be called directly before unload to check for leftovers.
    /// </remarks>
    class function  PurgeModule(AModule: HMODULE): Integer; static;

    /// <summary>What to do when sent off the main thread. Default <c>ltpSynchronize</c>.</summary>
    /// <remarks>
    ///   Warning: <c>ltpSynchronize</c> completes only when the main thread pumps messages (or
    ///   <c>CheckSynchronize</c>). If the main thread is waiting for that worker with <c>WaitFor</c>, the RTL handles it,
    ///   but in a service or console without a message loop where worker threads exchange links, set
    ///   <c>ltpCallerThread</c>.
    /// </remarks>
    class property ThreadPolicy: TLinkThreadPolicy read FThreadPolicy write FThreadPolicy;
    /// <summary>
    ///   Nesting limit of <c>Execute</c>/<c>Broadcast</c> (default 16). Beyond it <c>ELinkError</c>:
    ///   exceeded inside a broadcast, it is recorded as that receiver's error and the cycle is broken.
    /// </summary>
    class property MaxDepth: Integer read FMaxDepth write FMaxDepth;
    /// <summary>
    ///   Notifies exceptions of broadcast receivers. If empty, only debug output.
    ///   Exceptions are isolated per receiver, so the other receivers still receive.
    /// </summary>
    class property OnHandlerError: TLinkErrorProc read FOnHandlerError write FOnHandlerError;
  end;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Classes,
  System.Lang;
{$ENDREGION}

resourcestring
  SLink_01 = '모듈 %s 의 링커블 %d 개가 해제되지 않은 채 언로드되어 강제로 등록 해제했다';
  SLink_02 = 'System.Link: 메인 스레드가 아닌 곳에서 링크를 보냈다(ThreadPolicy=ltpRaise)';
  SLink_03 = 'System.Link: 전달 깊이 %d 를 넘었다 — 브로드캐스트 순환이 의심된다';
  SLink_04 = '%s 가 %s 처리 중 예외: %s: %s';

{$REGION 'TLink'}
constructor TLink.Create(const ACommand: string);
begin
  inherited Create;

  FCommand := ACommand.ToUpper;
  FErrorCode := 0;
  FRequest := TValueObject.Create;
  FResponse := TValueObject.Create;
end;

class function TLink.New(const ACommand: string): ILink;
begin
  Result := TLink.Create(ACommand);
end;

function TLink.GetCommand: string;
begin
  Result := FCommand;
end;

function TLink.GetErrorCode: Integer;
begin
  Result := FErrorCode;
end;

function TLink.GetErrorMessage: string;
begin
  Result := FErrorMessage;
end;

function TLink.GetHandled: Boolean;
begin
  Result := FHandled;
end;

function TLink.GetRequest: IValue;
begin
  Result := FRequest;
end;

function TLink.GetResponse: IValue;
begin
  Result := FResponse;
end;

function TLink.GetSource: string;
begin
  Result := FSource;
end;

function TLink.GetTarget: string;
begin
  Result := FTarget;
end;

procedure TLink.SetCommand(const AValue: string);
begin
  FCommand := AValue.ToUpper;
end;

procedure TLink.SetErrorCode(const AValue: Integer);
begin
  FErrorCode := AValue;
end;

procedure TLink.SetErrorMessage(const AValue: string);
begin
  FErrorMessage := AValue;
end;

procedure TLink.SetHandled(const AValue: Boolean);
begin
  FHandled := AValue;
end;

procedure TLink.SetSource(const AValue: string);
begin
  FSource := AValue;
end;

procedure TLink.SetTarget(const AValue: string);
begin
  FTarget := AValue;
end;
{$ENDREGION}

{$REGION 'TLinkDispatcher'}
constructor TLinkDispatcher.Create;
begin
  inherited Create;

  FCommands := TDictionary<string, TLinkProc>.Create;
end;

destructor TLinkDispatcher.Destroy;
begin
  FCommands.Free;

  inherited;
end;

procedure TLinkDispatcher.Add(const ACommand: string; const AProc: TLinkProc);
begin
  FCommands.AddOrSetValue(ACommand.ToUpper, AProc);
end;

procedure TLinkDispatcher.Remove(const ACommand: string);
begin
  FCommands.Remove(ACommand.ToUpper);
end;

function TLinkDispatcher.Contains(const ACommand: string): Boolean;
begin
  Result := FCommands.ContainsKey(ACommand.ToUpper);
end;

function TLinkDispatcher.Execute(const ALink: ILink): Boolean;
var
  LProc: TLinkProc;
begin
  Result := FCommands.TryGetValue(ALink.Command, LProc);
  if Result then
  begin
    LProc(ALink);
    ALink.Handled := True;
  end;
end;
{$ENDREGION}

{$REGION 'TLinkManager'}
threadvar
  /// <summary>현재 스레드의 Execute/Broadcast 중첩 깊이(L-8).</summary>
  GLinkDepth: Integer;

procedure LinkModuleUnload(AInstance: THandle);
begin
  TLinkManager.PurgeModule(HMODULE(AInstance));
end;

procedure LinkDebugOut(const AText: string);
begin
{$IFDEF MSWINDOWS}
  OutputDebugString(PChar('System.Link: ' + AText));
{$ENDIF}
end;

class constructor TLinkManager.Create;
begin
  // doOwnsValues — 목록은 사전이 만들어 주고 사전이 해제한다.
  FItems := TObjectDictionary<string, TList<ILinkable>>.Create([doOwnsValues]);
  FIndex := TDictionary<Pointer, TEntry>.Create;
  FThreadPolicy := ltpSynchronize;
  FMaxDepth := 16;
  AddModuleUnloadProc(LinkModuleUnload);
end;

class destructor TLinkManager.Destroy;
begin
  RemoveModuleUnloadProc(LinkModuleUnload);

  { 주의: L-4: 런타임 패키지 앱에서는 이 유닛(FBSystem)이 VCL 보다 <b>먼저</b> 정리된다. 그 뒤에
    VCL 이 남은 폼을 소멸시키며 Unregister 를 부르므로, 먼저 nil 로 만들어 두고 모든 진입점이
    nil 이면 물러서게 한다(열린 폼 5개 전부 AV 였다). }
  var LItems := FItems;
  var LIndex := FIndex;
  FItems := nil;
  FIndex := nil;
  FOnHandlerError := nil;
  LIndex.Free;
  LItems.Free;
end;

class function TLinkManager.NormKey(const AName: string): string;
begin
  Result := AName.ToLower;
end;

class function TLinkManager.InstanceKey(const ALinkable: ILinkable): Pointer;
begin
  { 객체 주소를 키로 쓴다. 인터페이스 포인터는 같은 객체라도 어느 클래스 문맥에서
    캐스트했느냐(파생 클래스가 인터페이스를 다시 구현한 경우)에 따라 달라질 수 있다. }
  var LObj := ALinkable as TObject;
  if LObj <> nil then
    Result := LObj
  else
    Result := Pointer(ALinkable);
end;

class function TLinkManager.OwnerModule(const ALinkable: ILinkable): HMODULE;
begin
  { 업무 화면은 클래스(VMT)가 업무 BPL 안에 있다 — 인터페이스 구현이 FBControls 에 있더라도
    언로드로 사라지는 것은 VMT 쪽이므로 VMT 주소로 모듈을 정한다. }
  var LObj := ALinkable as TObject;
  if LObj <> nil then
    Result := FindHInstance(PPointer(LObj)^)
  else
    Result := FindHInstance(PPointer(PPointer(ALinkable)^)^);
end;

class procedure TLinkManager.Register(const ALinkable: ILinkable);
var
  LList: TList<ILinkable>;
  LEntry: TEntry;
begin
  if (ALinkable = nil) or (FItems = nil) then
  begin
    Exit;
  end;

  var LInst := InstanceKey(ALinkable);
  var LKey := NormKey(ALinkable.LinkName);
  var LModule := OwnerModule(ALinkable);

  System.TMonitor.Enter(FItems);
  try
    { 같은 인스턴스를 두 번 넣지 않는다 — 넣으면 통지가 두 번 간다.
      이름이 바뀐 채 다시 등록되면 옛 키에서 빼고 새 키로 옮긴다(L-9). }
    if FIndex.TryGetValue(LInst, LEntry) then
    begin
      if LEntry.Key = LKey then
      begin
        Exit;
      end;
      RemoveLocked(LInst);
    end;

    if not FItems.TryGetValue(LKey, LList) then
    begin
      LList := TList<ILinkable>.Create;
      FItems.Add(LKey, LList);
    end;
    LList.Add(ALinkable);

    LEntry.Linkable := ALinkable;
    LEntry.Key := LKey;
    LEntry.Module := LModule;
    FIndex.Add(LInst, LEntry);
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class procedure TLinkManager.RemoveLocked(AKey: Pointer);
var
  LEntry: TEntry;
  LList: TList<ILinkable>;
begin
  { 호출자가 락을 쥐고 있어야 한다. }
  if not FIndex.TryGetValue(AKey, LEntry) then
  begin
    Exit;
  end;

  { 주의: <b>그 인스턴스만</b> 뺀다. 키를 통째로 지우면 창 하나를 닫을 때 같은 이름의
    <b>살아 있는 형제까지</b> 등록이 사라진다.
    주의: 키는 <b>등록 때의 키</b>다 — 해제 시점의 LinkName(가상)으로 찾으면, 이름이 바뀐
    인스턴스는 옛 키에 죽은 항목으로 남는다(L-9). }
  if FItems.TryGetValue(LEntry.Key, LList) then
  begin
    for var I := LList.Count - 1 downto 0 do
    begin
      if InstanceKey(LList[I]) = AKey then
      begin
        LList.Delete(I);
      end;
    end;
    if LList.Count = 0 then
    begin
      FItems.Remove(LEntry.Key);
    end;
  end;
  FIndex.Remove(AKey);
end;

class procedure TLinkManager.Unregister(const ALinkable: ILinkable);
begin
  if (ALinkable = nil) or (FItems = nil) then
  begin
    Exit;
  end;

  var LInst := InstanceKey(ALinkable);
  System.TMonitor.Enter(FItems);
  try
    RemoveLocked(LInst);
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.PurgeModule(AModule: HMODULE): Integer;
var
  LDoomed: TList<Pointer>;
begin
  Result := 0;
  if (FItems = nil) or (AModule = 0) then
  begin
    Exit;
  end;

  LDoomed := TList<Pointer>.Create;
  try
    System.TMonitor.Enter(FItems);
    try
      for var LPair in FIndex do
      begin
        if LPair.Value.Module = AModule then
        begin
          LDoomed.Add(LPair.Key);
        end;
      end;
      for var LInst in LDoomed do
      begin
        RemoveLocked(LInst);
      end;
      Result := LDoomed.Count;
    finally
      System.TMonitor.Exit(FItems);
    end;
  finally
    LDoomed.Free;
  end;

  if Result > 0 then
  begin
    LinkDebugOut(Format(SRes(@SLink_01),
      [GetModuleName(AModule), Result]));
  end;
end;

class function TLinkManager.TryGetLive(AKey: Pointer; out ALinkable: ILinkable): Boolean;
var
  LEntry: TEntry;
begin
  ALinkable := nil;
  if FItems = nil then
  begin
    Exit(False);
  end;

  System.TMonitor.Enter(FItems);
  try
    Result := FIndex.TryGetValue(AKey, LEntry);
    if Result then
    begin
      ALinkable := LEntry.Linkable;
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.Find(const ALinkName: string): ILinkable;
var
  LList: TList<ILinkable>;
begin
  Result := nil;
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    { 여럿이면 <b>가장 최근에 등록된 것</b> — 방금 띄운 창이 대상이 되는 것이 자연스럽다. }
    if FItems.TryGetValue(NormKey(ALinkName), LList) and (LList.Count > 0) then
    begin
      Result := LList[LList.Count - 1];
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.FindAll(const ALinkName: string): TArray<ILinkable>;
var
  LList: TList<ILinkable>;
begin
  Result := nil;
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    if FItems.TryGetValue(NormKey(ALinkName), LList) then
    begin
      Result := LList.ToArray;
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.NeedMarshal: Boolean;
begin
  Result := TThread.CurrentThread.ThreadID <> MainThreadID;
  if Result then
  begin
    case FThreadPolicy of
      ltpRaise:
        raise ELinkError.Create(SRes(@SLink_02));
      ltpCallerThread:
        Result := False;
    end;
  end;
end;

class procedure TLinkManager.EnterDepth;
begin
  if GLinkDepth >= FMaxDepth then
  begin
    raise ELinkError.CreateFmt(SRes(@SLink_03), [FMaxDepth]);
  end;
  Inc(GLinkDepth);
end;

class procedure TLinkManager.LeaveDepth;
begin
  Dec(GLinkDepth);
end;

class procedure TLinkManager.ReportHandlerError(const ALinkable: ILinkable; const ALink: ILink;
  const AError: Exception);
begin
  if ALink.ErrorCode = 0 then
  begin
    ALink.ErrorCode := LINK_E_HANDLER;
    ALink.ErrorMessage := Format('%s: %s: %s', [ALinkable.LinkName, AError.ClassName, AError.Message]);
  end;

  if Assigned(FOnHandlerError) then
  begin
    try
      FOnHandlerError(ALinkable, ALink, AError);
    except
      // 알림 콜백의 실패가 나머지 수신자 전달을 막지 않게 한다.
    end;
  end
  else
  begin
    LinkDebugOut(Format(SRes(@SLink_04),
      [ALinkable.LinkName, ALink.Command, AError.ClassName, AError.Message]));
  end;
end;

class function TLinkManager.Execute(const ALink: ILink): Boolean;
begin
  if NeedMarshal then
  begin
    var LResult := False;
    TThread.Synchronize(nil,
      procedure
      begin
        LResult := DoExecute(ALink);
      end);
    Result := LResult;
  end
  else
  begin
    Result := DoExecute(ALink);
  end;
end;

class function TLinkManager.DoExecute(const ALink: ILink): Boolean;
begin
  var LTarget := Find(ALink.Target);
  Result := LTarget <> nil;
  if Result then
  begin
    EnterDepth;
    try
      LTarget.LinkExecute(ALink);
    finally
      LeaveDepth;
    end;
  end;
end;

class procedure TLinkManager.Broadcast(const ALink: ILink; const AGroupName: string;
  const ASender: ILinkable);
begin
  if NeedMarshal then
  begin
    TThread.Synchronize(nil,
      procedure
      begin
        DoBroadcast(ALink, AGroupName, ASender);
      end);
  end
  else
  begin
    DoBroadcast(ALink, AGroupName, ASender);
  end;
end;

class procedure TLinkManager.DoBroadcast(const ALink: ILink; const AGroupName: string;
  const ASender: ILinkable);
var
  LSnapshot: TArray<Pointer>;
  LLinkable: ILinkable;
begin
  if FItems = nil then
  begin
    Exit;
  end;

  { 주의: L-1: 스냅샷은 <b>객체 주소(키)만</b> 뜬다. 인터페이스 참조로 떠 두면, 앞 수신자의
    핸들러가 뒤 수신자를 Free 했을 때 ①해제된 객체를 호출하고 ②배열이 정리될 때 해제된
    객체에 _Release 까지 부른다(해제된 폼 2개의 LinkExecute 가 그대로 불렸다).
    호출 직전마다 락 안에서 「아직 등록되어 있는가」를 다시 보고, 그때 얻은 참조로 부른다.
    등록 순서는 이름별 목록 순서를 따른다. }
  System.TMonitor.Enter(FItems);
  try
    var LCount := 0;
    for var LList in FItems.Values do
    begin
      Inc(LCount, LList.Count);
    end;

    SetLength(LSnapshot, LCount);
    var LIndex := 0;
    for var LList in FItems.Values do
    begin
      for var LItem in LList do
      begin
        LSnapshot[LIndex] := InstanceKey(LItem);
        Inc(LIndex);
      end;
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;

  var LSenderKey: Pointer := nil;
  if Assigned(ASender) then
  begin
    LSenderKey := InstanceKey(ASender);
  end;

  EnterDepth;
  try
    for var LKey in LSnapshot do
    begin
      { 송신자 자신은 제외.
        주의: 인스턴스를 받았으면 <b>그것으로만</b> 가린다. 이름으로 가리면 같은 폼을 여러 벌
        띄웠을 때 <b>형제 창까지 통째로 빠진다</b> — 이름은 인스턴스를 가리키지 못한다. }
      if (LSenderKey <> nil) and (LKey = LSenderKey) then
      begin
        Continue;
      end;

      if not TryGetLive(LKey, LLinkable) then
      begin
        Continue; // 앞 수신자의 핸들러가 닫았다
      end;

      if (LSenderKey = nil) and (ALink.Source <> '') and SameText(LLinkable.LinkName, ALink.Source) then
      begin
        Continue;
      end;

      if (AGroupName = '') or SameText(LLinkable.GroupName, AGroupName) then
      begin
        { L-5: 수신자 하나의 예외가 나머지 전달을 막지 않게 격리한다. }
        try
          LLinkable.LinkExecute(ALink);
        except
          on E: Exception do
          begin
            ReportHandlerError(LLinkable, ALink, E);
          end;
        end;
      end;
      LLinkable := nil;
    end;
  finally
    LeaveDepth;
  end;
end;

class function TLinkManager.Send(const ATarget, ACommand: string; const AConfigure: TProc<ILink>): ILink;
begin
  Result := TLink.New(ACommand);
  Result.Target := ATarget;

  if Assigned(AConfigure) then
    AConfigure(Result);

  Execute(Result);
end;

class function TLinkManager.Count: Integer;
begin
  Result := 0;
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    { 이름 수가 아니라 <b>인스턴스 수</b>다 — 「지금 몇 개가 듣고 있나」가 알고 싶은 값이다. }
    for var LList in FItems.Values do
    begin
      Inc(Result, LList.Count);
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.NameCount: Integer;
begin
  Result := 0;
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    Result := FItems.Count;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;
{$ENDREGION}

end.
