unit Vcl.OleServer;

{ TOleServer: a COM server without a face (an Automation object) as a component, Delphi's. The unit Delphi's importer
  writes for a type library (X_TLB) derives a class of it for each of the library's classes: that class gives
  ServerData, Connect, ConnectTo and Disconnect, and turns the calls of InvokeEvent into its On... properties. Here is
  what those classes stand on: which object is connected to (ConnectKind), and the events - one IDispatch given to the
  connection point of the class's event interface.

  Apart from Delphi's: an argument by name is put where its id says (Delphi reads one id for every argument, though
  only the named ones have one); an exception of an event's handler goes to the application, not into the server's code;
  Connect with ckAttachToInterface says that ConnectTo is meant. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Win.ComObj,
  Winapi.Windows,
  Winapi.ActiveX;
{$ENDREGION}

type
  TVariantArray = System.Win.ComObj.TOleVariantArray;

  TOleServer = class;

  { ckRunningOrNew: the object registered as running, a new one if there is none; ckNewInstance: always a new one;
    ckRunningInstance: the running one or an error; ckRemote: a new one on RemoteMachineName; ckAttachToInterface: the
    program gives the object (ConnectTo) }
  TConnectKind = (ckRunningOrNew, ckNewInstance, ckRunningInstance, ckRemote, ckAttachToInterface);

  { the events' receiver. The server may hold it longer than the component lives: it goes with its last reference }
  TServerEventDispatch = class(TObject, IUnknown, IDispatch)
  private
    FServer: TOleServer;
    FRefCount: Integer;
  protected
    { IUnknown }
    function QueryInterface(constref IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
    { IDispatch }
    function GetTypeInfoCount(out Count: Integer): HResult; stdcall;
    function GetTypeInfo(Index, LocaleID: Integer; out TypeInfo): HResult; stdcall;
    function GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Integer; DispIDs: Pointer): HResult; stdcall;
    function Invoke(DispID: Integer; const IID: TGUID; LocaleID: Integer; Flags: Word; var Params;
      VarResult, ExcepInfo, ArgErr: Pointer): HResult; stdcall;
    property Server: TOleServer read FServer;
    { the component goes: no event reaches it any more. False: it had gone before }
    function ServerDisconnect: Boolean;
  public
    { with one reference, the maker's }
    constructor Create(Server: TOleServer);
  end;

  { what the importer's class says of its server, a typed constant of InitServerData }
  PServerData = ^TServerData;
  TServerData = record
    ClassID: TGUID;
    { the class's default interface and its default event interface }
    IntfIID: TGUID;
    EventIID: TGUID;
    LicenseKey: Pointer;
    Version: Integer;
    InstanceCount: Integer;
  end;

  TOleServer = class(TComponent, IUnknown)
  private
    FServerData: PServerData;
    FEventDispatch: TServerEventDispatch;
    FEventsConnection: DWORD;
    FAutoConnect: Boolean;
    FRemoteMachineName: string;
    FConnectKind: TConnectKind;
  protected
    procedure Loaded; override;
    { sets ServerData }
    procedure InitServerData; virtual; abstract;
    { the object, as ConnectKind says }
    function GetServer: IUnknown; virtual;
    procedure ConnectEvents(const Obj: IUnknown);
    procedure DisconnectEvents(const Obj: IUnknown);
    { an event: its arguments in the order it declares them; one by reference is the reference (varByRef) }
    procedure InvokeEvent(DispID: TDispID; var Params: TVariantArray); virtual;
    function GetConnectKind: TConnectKind;
    procedure SetConnectKind(cK: TConnectKind);
    function GetAutoConnect: Boolean;
    procedure SetAutoConnect(flag: Boolean);
    property ServerData: PServerData read FServerData write FServerData;
    property EventDispatch: TServerEventDispatch read FEventDispatch write FEventDispatch;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Connect; virtual; abstract;
    procedure Disconnect; virtual; abstract;
  published
    { connected when the form is loaded (not in the designer, nor with ckAttachToInterface) }
    property AutoConnect: Boolean read GetAutoConnect write SetAutoConnect;
    { ckRemote while RemoteMachineName is given }
    property ConnectKind: TConnectKind read GetConnectKind write SetConnectKind;
    property RemoteMachineName: string read FRemoteMachineName write FRemoteMachineName;
  end;

implementation

resourcestring
  SOleServerNotRunning = '실행 중인 OLE 개체가 없습니다: %s %s';
  SOleServerNeedsInterface = '%s: ConnectKind 가 ckAttachToInterface 이면 Connect 대신 ConnectTo 로 연결합니다';

{$REGION 'TServerEventDispatch'}

constructor TServerEventDispatch.Create(Server: TOleServer);
begin
  inherited Create;
  FServer := Server;
  FRefCount := 1;
end;

function TServerEventDispatch.QueryInterface(constref IID: TGUID; out Obj): HResult;
begin
  { a server asks for the event interface by its own id: the dispatch answers for it }
  if GetInterface(IID, Obj) or ((FServer <> nil) and IsEqualGUID(IID, FServer.FServerData^.EventIID) and
    GetInterface(IDispatch, Obj)) then
    Result := S_OK
  else
    Result := E_NOINTERFACE;
end;

function TServerEventDispatch._AddRef: Integer;
begin
  Result := InterlockedIncrement(FRefCount);
end;

function TServerEventDispatch._Release: Integer;
begin
  Result := InterlockedDecrement(FRefCount);
  if Result = 0 then
    Free;
end;

function TServerEventDispatch.GetTypeInfoCount(out Count: Integer): HResult;
begin
  Count := 0;
  Result := S_OK;
end;

function TServerEventDispatch.GetTypeInfo(Index, LocaleID: Integer; out TypeInfo): HResult;
begin
  Pointer(TypeInfo) := nil;
  Result := E_NOTIMPL;
end;

function TServerEventDispatch.GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Integer;
  DispIDs: Pointer): HResult;
begin
  Result := E_NOTIMPL;
end;

function TServerEventDispatch.Invoke(DispID: Integer; const IID: TGUID; LocaleID: Integer; Flags: Word; var Params;
  VarResult, ExcepInfo, ArgErr: Pointer): HResult;
begin
  Result := S_OK;
  if FServer = nil then
    Exit;
  { a handler may free the component, and the server its last reference }
  var Keep: IUnknown := Self;

  var Given := PDISPPARAMS(@Params);
  var Count := Integer(Given^.cArgs);
  var Arguments: TVariantArray := nil;
  SetLength(Arguments, Count);
  for var I := 0 to Count - 1 do
  begin
    { the last argument comes first; those by name, before the others, say their place }
    var Place := Count - 1 - I;
    if I < Integer(Given^.cNamedArgs) then
    begin
      var Named := PInteger(Given^.rgdispidNamedArgs)[I];
      if (Named >= 0) and (Named < Count) then
        Place := Named;
    end;
    var Source := PVarData(Given^.rgvarg) + I;
    { by reference: the reference itself, for the handler to write through }
    if (Source^.VType and varByRef) <> 0 then
      TVarData(Arguments[Place]) := Source^
    else
      Arguments[Place] := POleVariant(Source)^;
  end;

  try
    FServer.InvokeEvent(DispID, Arguments);
  except
    { an exception must not cross into the server's code }
    if Assigned(ApplicationHandleException) then
      ApplicationHandleException(FServer)
    else
      ShowException(ExceptObject, ExceptAddr);
    Result := E_UNEXPECTED;
  end;
end;

function TServerEventDispatch.ServerDisconnect: Boolean;
begin
  Result := FServer <> nil;
  FServer := nil;
end;

{$ENDREGION}

{$REGION 'TOleServer'}

constructor TOleServer.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  InitServerData;
  Assert(FServerData <> nil, ClassName + '.InitServerData: ServerData');
  InterlockedIncrement(FServerData^.InstanceCount);
  FEventDispatch := TServerEventDispatch.Create(Self);
end;

destructor TOleServer.Destroy;
begin
  { a constructor that failed: nothing was connected }
  if FEventDispatch <> nil then
  begin
    Disconnect;
    FEventDispatch.ServerDisconnect;
    FEventDispatch._Release;
    FEventDispatch := nil;
    InterlockedDecrement(FServerData^.InstanceCount);
  end;
  inherited Destroy;
end;

procedure TOleServer.Loaded;
begin
  inherited Loaded;
  if AutoConnect and not (csDesigning in ComponentState) then
    Connect;
end;

function TOleServer.GetServer: IUnknown;

  procedure RaiseNotRunning(AStatus: HResult);
  begin
    { a class need not have a name }
    var ProgId := '';
    try
      ProgId := ClassIDToProgID(FServerData^.ClassID);
    except
      on EOleSysError do;
    end;
    raise EOleSysError.Create(Format(SOleServerNotRunning, [ProgId, GUIDToString(FServerData^.ClassID)]), AStatus, 0);
  end;

begin
  Result := nil;
  case ConnectKind of
    ckNewInstance:
      Result := CreateComObject(FServerData^.ClassID);
    ckRunningInstance:
      begin
        var Status := GetActiveObject(FServerData^.ClassID, nil, Result);
        if Failed(Status) then
          RaiseNotRunning(Status);
      end;
    ckRunningOrNew:
      if Failed(GetActiveObject(FServerData^.ClassID, nil, Result)) then
        Result := CreateComObject(FServerData^.ClassID);
    ckRemote:
      Result := CreateRemoteComObject(RemoteMachineName, FServerData^.ClassID);
    ckAttachToInterface:
      raise EOleError.CreateFmt(SOleServerNeedsInterface, [ClassName]);
  end;
end;

procedure TOleServer.ConnectEvents(const Obj: IUnknown);
begin
  if Obj <> nil then
    InterfaceConnect(Obj, FServerData^.EventIID, FEventDispatch, FEventsConnection);
end;

procedure TOleServer.DisconnectEvents(const Obj: IUnknown);
begin
  if Obj <> nil then
    InterfaceDisconnect(Obj, FServerData^.EventIID, FEventsConnection);
end;

procedure TOleServer.InvokeEvent(DispID: TDispID; var Params: TVariantArray);
begin
  { the importer's class overrides it }
end;

function TOleServer.GetConnectKind: TConnectKind;
begin
  Result := if RemoteMachineName <> '' then ckRemote else FConnectKind;
end;

procedure TOleServer.SetConnectKind(cK: TConnectKind);
begin
  FConnectKind := cK;
end;

function TOleServer.GetAutoConnect: Boolean;
begin
  Result := FAutoConnect and (ConnectKind <> ckAttachToInterface);
end;

procedure TOleServer.SetAutoConnect(flag: Boolean);
begin
  FAutoConnect := flag;
end;

{$ENDREGION}

end.
