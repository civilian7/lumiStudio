unit CountingServer;

{ A COM object in the program itself, for TOleServer: an event source whose calls the test chooses (arguments by
  name, by reference), and its class in the form Delphi's importer writes for a type library (InitServerData,
  Connect, ConnectTo, Disconnect, InvokeEvent). Compiles with Delphi too, to compare. }

interface

uses
  System.SysUtils, System.Classes, System.Variants, Winapi.Windows, Winapi.ActiveX, Vcl.OleServer;

const
  { nobody else's: made for this test }
  CLASS_Counting: TGUID = '{8B0D43C5-6E0B-4B8F-9D57-6C1A1F2E7A01}';
  DIID_ICountingEvents: TGUID = '{8B0D43C5-6E0B-4B8F-9D57-6C1A1F2E7A02}';
  DISPID_CHANGED = 1;
  DISPID_CLOSING = 2;

type
  ICounting = interface(IUnknown)
    ['{8B0D43C5-6E0B-4B8F-9D57-6C1A1F2E7A03}']
    function Next: Integer; stdcall;
  end;

  { IConnectionPoint and its container, in the forms both compilers' headers agree on }
  IEventPoint = interface(IUnknown)
    ['{B196B286-BAB4-101A-B69C-00AA00341D07}']
    function GetConnectionInterface(AInterface: PGUID): HResult; stdcall;
    function GetConnectionPointContainer(AContainer: PPointer): HResult; stdcall;
    function Advise(const ASink: IUnknown; ACookie: PInteger): HResult; stdcall;
    function Unadvise(ACookie: Integer): HResult; stdcall;
    function EnumConnections(AConnections: PPointer): HResult; stdcall;
  end;

  IEventPoints = interface(IUnknown)
    ['{B196B284-BAB4-101A-B69C-00AA00341D07}']
    function EnumConnectionPoints(APoints: PPointer): HResult; stdcall;
    function FindConnectionPoint(AInterface: PGUID; out APoint: IEventPoint): HResult; stdcall;
  end;

  TCountingObject = class(TInterfacedObject, ICounting, IEventPoints, IEventPoint)
  private
    FSink: IDispatch;
    FValue: Integer;
  public
    { keeps its reference to the sink when it is unadvised, as a careless server does }
    KeepsSink: Boolean;
    Unadvised: Integer;
    function Next: Integer; stdcall;
    function EnumConnectionPoints(APoints: PPointer): HResult; stdcall;
    function FindConnectionPoint(AInterface: PGUID; out APoint: IEventPoint): HResult; stdcall;
    function GetConnectionInterface(AInterface: PGUID): HResult; stdcall;
    function GetConnectionPointContainer(AContainer: PPointer): HResult; stdcall;
    function Advise(const ASink: IUnknown; ACookie: PInteger): HResult; stdcall;
    function Unadvise(ACookie: Integer): HResult; stdcall;
    function EnumConnections(AConnections: PPointer): HResult; stdcall;
    { an event: the arguments last first, as OLE has them; the first of them by the names' ids }
    function Fire(ADispId: Integer; const AArguments: array of TVarData; const ANamed: array of Integer): HResult;
    property Sink: IDispatch read FSink write FSink;
  end;

  TCountingChanged = procedure(ASender: TObject; AFrom, ATo: OleVariant) of object;
  TCountingClosing = procedure(ASender: TObject; var ACancel: WordBool) of object;

  TCounting = class(TOleServer)
  private
    FOnChanged: TCountingChanged;
    FOnClosing: TCountingClosing;
    FIntf: ICounting;
    function GetDefaultInterface: ICounting;
  protected
    procedure InitServerData; override;
    procedure InvokeEvent(DispID: TDispID; var Params: TVariantArray); override;
  public
    procedure Connect; override;
    procedure ConnectTo(svrIntf: ICounting);
    procedure Disconnect; override;
    function Next: Integer;
    function Instances: Integer;
    property DefaultInterface: ICounting read GetDefaultInterface;
  published
    property OnChanged: TCountingChanged read FOnChanged write FOnChanged;
    property OnClosing: TCountingClosing read FOnClosing write FOnClosing;
  end;

procedure Register;

implementation

function TCountingObject.Next: Integer;
begin
  Inc(FValue);
  Result := FValue;
end;

function TCountingObject.EnumConnectionPoints(APoints: PPointer): HResult;
begin
  APoints^ := nil;
  Result := E_NOTIMPL;
end;

function TCountingObject.FindConnectionPoint(AInterface: PGUID; out APoint: IEventPoint): HResult;
begin
  APoint := nil;
  if not IsEqualGUID(AInterface^, DIID_ICountingEvents) then
    Exit(E_NOINTERFACE);
  APoint := Self;
  Result := S_OK;
end;

function TCountingObject.GetConnectionInterface(AInterface: PGUID): HResult;
begin
  AInterface^ := DIID_ICountingEvents;
  Result := S_OK;
end;

function TCountingObject.GetConnectionPointContainer(AContainer: PPointer): HResult;
begin
  AContainer^ := nil;
  Result := E_NOTIMPL;
end;

function TCountingObject.Advise(const ASink: IUnknown; ACookie: PInteger): HResult;
begin
  ACookie^ := 0;
  { by the event interface's id, as servers do }
  Result := ASink.QueryInterface(DIID_ICountingEvents, FSink);
  if Succeeded(Result) then
    ACookie^ := 77;
end;

function TCountingObject.Unadvise(ACookie: Integer): HResult;
begin
  if ACookie <> 77 then
    Exit(E_UNEXPECTED);
  Inc(Unadvised);
  if not KeepsSink then
    FSink := nil;
  Result := S_OK;
end;

function TCountingObject.EnumConnections(AConnections: PPointer): HResult;
begin
  AConnections^ := nil;
  Result := E_NOTIMPL;
end;

type
  { DISPPARAMS, by its layout }
  TFiredParams = record
    Arguments: Pointer;
    Named: Pointer;
    ArgumentCount: Cardinal;
    NamedCount: Cardinal;
  end;

function TCountingObject.Fire(ADispId: Integer; const AArguments: array of TVarData; const ANamed: array of Integer): HResult;
var
  Given: TFiredParams;
begin
  FillChar(Given, SizeOf(Given), 0);
  Given.ArgumentCount := Length(AArguments);
  Given.NamedCount := Length(ANamed);
  if Length(AArguments) > 0 then
    Given.Arguments := @AArguments[0];
  if Length(ANamed) > 0 then
    Given.Named := @ANamed[0];
  Result := FSink.Invoke(ADispId, GUID_NULL, 0, 1, Given, nil, nil, nil);
end;

procedure TCounting.InitServerData;
const
  CServerData: TServerData = (
    ClassID:   '{8B0D43C5-6E0B-4B8F-9D57-6C1A1F2E7A01}';
    IntfIID:   '{8B0D43C5-6E0B-4B8F-9D57-6C1A1F2E7A03}';
    EventIID:  '{8B0D43C5-6E0B-4B8F-9D57-6C1A1F2E7A02}';
    LicenseKey: nil;
    Version: 500);
begin
  ServerData := @CServerData;
end;

procedure TCounting.Connect;
var
  punk: IUnknown;
begin
  if FIntf = nil then
  begin
    punk := GetServer;
    ConnectEvents(punk);
    Fintf := punk as ICounting;
  end;
end;

procedure TCounting.ConnectTo(svrIntf: ICounting);
begin
  Disconnect;
  FIntf := svrIntf;
  ConnectEvents(FIntf);
end;

procedure TCounting.Disconnect;
begin
  if FIntf <> nil then
  begin
    DisconnectEvents(FIntf);
    FIntf := nil;
  end;
end;

function TCounting.GetDefaultInterface: ICounting;
begin
  if FIntf = nil then
    Connect;
  Assert(FIntf <> nil, 'not connected');
  Result := FIntf;
end;

function TCounting.Next: Integer;
begin
  Result := DefaultInterface.Next;
end;

function TCounting.Instances: Integer;
begin
  Result := ServerData^.InstanceCount;
end;

procedure TCounting.InvokeEvent(DispID: TDispID; var Params: TVariantArray);
begin
  case DispID of
    -1: Exit;
    DISPID_CHANGED:
      if Assigned(FOnChanged) then
        FOnChanged(Self, Params[0], Params[1]);
    DISPID_CLOSING:
      if Assigned(FOnClosing) then
        FOnClosing(Self, WordBool((TVarData(Params[0]).VPointer)^));
  end;
end;

procedure Register;
begin
  RegisterComponents('Servers', [TCounting]);
end;

end.
