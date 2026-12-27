unit System.Barcode.PosScanner;

{ Scanners that Windows knows as such: those set to USB HID POS (usage page 8C), some of Bluetooth, and those whose
  maker's driver joins in (Windows.Devices.PointOfService). They are found by themselves, say which kind of barcode it
  was, and nothing is typed anywhere.

  A scanner belongs to one program at a time. It is asked for while this program is in front, kept while it is, and left
  to another program that asks once this one is not. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Barcode.Reader,
  System.Barcode.Channel;
{$ENDREGION}

type
  TPosScannerName = record
    Id, Name: string;
  end;

  { all the scanners of this kind; the device of a scan is its Id }
  TPosScannerChannel = class(TThreadedChannel)
  protected
    procedure Listen; override;
  public
    procedure Deliver(const ADevice: string; const AData: TBytes; ASymbology: Cardinal);
    { those there are now. Waits for Windows' answer, some tenths of a second }
    class function Scanners: TArray<TPosScannerName>; static;
  end;

  TPosScannerChannelClass = class of TPosScannerChannel;

{ of Windows.Devices.PointOfService.BarcodeSymbologies }
function KindOfSymbology(ASymbology: Cardinal): TBarcodeKind;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  System.Lang,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.CommonTypes,
  Winapi.WinRT,
  System.Win.WinRT;
{$ENDREGION}

resourcestring
  SPosScannerNone = 'POS 방식의 바코드 스캐너가 없습니다.';
  SPosScannerInUse = '다른 프로그램이 바코드 스캐너를 쓰고 있습니다.';

var
  PosResStrings: array[0..1] of TResStringItem;

const
  { how often is looked for scanners that have come or gone }
  LookDelay = 3000;
  { The drivers' interface for scanners (GUID_DEVINTERFACE_POS_SCANNER). BarcodeScanner.GetDeviceSelector is not used: it
    looks for Bluetooth scanners that are not paired, which takes 30 seconds, and gives the PC's cameras as scanners,
    which would be switched on by being claimed }
  ScannerSelector = 'System.Devices.InterfaceClassGuid:="{C243FFBD-3AFC-45E9-B3D3-2BA18BC7EBC5}" AND ' +
    'System.Devices.InterfaceEnabled:=System.StructuredQueryType.Boolean#True';
  { Windows' answers }
  AnswerTime = 10000;

{ The interfaces, from Windows.Devices.winmd. Only what is called here has its parameters; the others keep their places
  in the table. The ids of the two handlers are the ones Windows computes for the generic types (name-based UUIDs) }
type
  IAsyncInfoRaw = interface(IInspectable)
    ['{00000036-0000-0000-C000-000000000046}']
    function get_Id(out AValue: Cardinal): HRESULT; stdcall;
    function get_Status(out AValue: AsyncStatus): HRESULT; stdcall;
    function get_ErrorCode(out AValue: HRESULT): HRESULT; stdcall;
    function Cancel: HRESULT; stdcall;
    function Close: HRESULT; stdcall;
  end;

  { any IAsyncOperation<> of an object }
  IAsyncObject = interface(IInspectable)
    function put_Completed(AHandler: Pointer): HRESULT; stdcall;
    function get_Completed(out AHandler: Pointer): HRESULT; stdcall;
    function GetResults(out AResult: IInspectable): HRESULT; stdcall;
  end;

  { any IVectorView<> of objects }
  IObjectList = interface(IInspectable)
    function GetAt(AIndex: Cardinal; out AItem: IInspectable): HRESULT; stdcall;
    function get_Size(out AValue: Cardinal): HRESULT; stdcall;
  end;

  IDeviceInformation = interface(IInspectable)
    ['{ABA0FB95-4398-489D-8E44-E6130927011F}']
    function get_Id(out AValue: HSTRING): HRESULT; stdcall;
    function get_Name(out AValue: HSTRING): HRESULT; stdcall;
  end;

  IDeviceInformationStatics = interface(IInspectable)
    ['{C17F100E-3A46-4A78-8013-769DC9B97390}']
    procedure CreateFromIdAsync; stdcall;
    procedure CreateFromIdAsyncWithProperties; stdcall;
    procedure FindAllAsync; stdcall;
    procedure FindAllAsyncOfClass; stdcall;
    function FindAllAsyncBy(AFilter: HSTRING; out AOperation: IAsyncObject): HRESULT; stdcall;
  end;

  IBarcodeScannerStatics = interface(IInspectable)
    ['{5D115F6F-DA49-41E8-8C8C-F0CB62A9C4FC}']
    procedure GetDefaultAsync; stdcall;
    function FromIdAsync(AId: HSTRING; out AOperation: IAsyncObject): HRESULT; stdcall;
    function GetDeviceSelector(out AValue: HSTRING): HRESULT; stdcall;
  end;

  IBarcodeScanner = interface(IInspectable)
    ['{BEA33E06-B264-4F03-A9C1-45B20F01134F}']
    function get_DeviceId(out AValue: HSTRING): HRESULT; stdcall;
    procedure get_Capabilities; stdcall;
    function ClaimScannerAsync(out AOperation: IAsyncObject): HRESULT; stdcall;
  end;

  IClaimedBarcodeScanner = interface(IInspectable)
    ['{4A63B49C-8FA4-4332-BB26-945D11D81E0F}']
    function get_DeviceId(out AValue: HSTRING): HRESULT; stdcall;
    function get_IsEnabled(out AValue: Boolean): HRESULT; stdcall;
    function put_IsDisabledOnDataReceived(AValue: Boolean): HRESULT; stdcall;
    function get_IsDisabledOnDataReceived(out AValue: Boolean): HRESULT; stdcall;
    function put_IsDecodeDataEnabled(AValue: Boolean): HRESULT; stdcall;
    function get_IsDecodeDataEnabled(out AValue: Boolean): HRESULT; stdcall;
    function EnableAsync(out AAction: IInspectable): HRESULT; stdcall;
    function DisableAsync(out AAction: IInspectable): HRESULT; stdcall;
    function RetainDevice: HRESULT; stdcall;
    procedure SetActiveSymbologiesAsync; stdcall;
    procedure ResetStatisticsAsync; stdcall;
    procedure UpdateStatisticsAsync; stdcall;
    procedure SetActiveProfileAsync; stdcall;
    function add_DataReceived(const AHandler: IUnknown; out AToken: Int64): HRESULT; stdcall;
    function remove_DataReceived(AToken: Int64): HRESULT; stdcall;
    procedure add_TriggerPressed; stdcall;
    procedure remove_TriggerPressed; stdcall;
    procedure add_TriggerReleased; stdcall;
    procedure remove_TriggerReleased; stdcall;
    function add_ReleaseDeviceRequested(const AHandler: IUnknown; out AToken: Int64): HRESULT; stdcall;
    function remove_ReleaseDeviceRequested(AToken: Int64): HRESULT; stdcall;
  end;

  IBarcodeScannerDataReceivedEventArgs = interface(IInspectable)
    ['{4234A7E2-ED97-467D-AD2B-01E44313A929}']
    function get_Report(out AValue: IInspectable): HRESULT; stdcall;
  end;

  IBarcodeScannerReport = interface(IInspectable)
    ['{5CE4D8B0-A489-4B96-86C4-F0BF8A37753D}']
    function get_ScanDataType(out AValue: Cardinal): HRESULT; stdcall;
    function get_ScanData(out AValue: IInspectable): HRESULT; stdcall;
    function get_ScanDataLabel(out AValue: IInspectable): HRESULT; stdcall;
  end;

  IBuffer = interface(IInspectable)
    ['{905A0FE0-BC53-11DF-8C49-001E4FC686DA}']
    function get_Capacity(out AValue: Cardinal): HRESULT; stdcall;
    function get_Length(out AValue: Cardinal): HRESULT; stdcall;
  end;

  IBufferByteAccess = interface(IUnknown)
    ['{905A0FEF-BC53-11DF-8C49-001E4FC686DA}']
    function Buffer(out AValue: PByte): HRESULT; stdcall;
  end;

  IClosable = interface(IInspectable)
    ['{30D5A829-7FA4-4026-83BB-D75BAE4EA99E}']
    function Close: HRESULT; stdcall;
  end;

  { may be called on any thread }
  IAgileObject = interface(IUnknown)
    ['{94EA2B94-E9CC-49E0-C0FF-EE64CA8F5B90}']
  end;

  { TypedEventHandler<ClaimedBarcodeScanner, BarcodeScannerDataReceivedEventArgs> }
  IDataReceivedHandler = interface(IUnknown)
    ['{4F64E49A-BD8C-549D-970C-A5A250BD27CA}']
    function Invoke(const ASender: IInspectable; const AArgs: IBarcodeScannerDataReceivedEventArgs): HRESULT; stdcall;
  end;

  { EventHandler<ClaimedBarcodeScanner> }
  IReleaseRequestedHandler = interface(IUnknown)
    ['{C0ACD2AE-5B55-588D-811B-BE33A4FDDA57}']
    function Invoke(const ASender: IInspectable; const AClaimed: IClaimedBarcodeScanner): HRESULT; stdcall;
  end;

  { Windows may be calling while the channel closes: Detach waits for that }
  TDataHandler = class(TInterfacedObject, IDataReceivedHandler, IAgileObject)
  private
    FLock: TCriticalSection;
    FChannel: TPosScannerChannel;
    FDevice: string;
  public
    constructor Create(AChannel: TPosScannerChannel; const ADevice: string);
    destructor Destroy; override;
    procedure Detach;
    function Invoke(const ASender: IInspectable; const AArgs: IBarcodeScannerDataReceivedEventArgs): HRESULT; stdcall;
  end;

  TReleaseHandler = class(TInterfacedObject, IReleaseRequestedHandler, IAgileObject)
  private
    FReleased: Integer;
  public
    function Invoke(const ASender: IInspectable; const AClaimed: IClaimedBarcodeScanner): HRESULT; stdcall;
  end;

  { one that is this program's now }
  THeldScanner = class
  private
    FScanner: IBarcodeScanner;
    FClaimed: IClaimedBarcodeScanner;
    FData: TDataHandler;
    FDataRef: IUnknown;
    FRelease: TReleaseHandler;
    FReleaseRef: IUnknown;
    FDataToken, FReleaseToken: Int64;
  public
    destructor Destroy; override;
  end;

function KindOfSymbology(ASymbology: Cardinal): TBarcodeKind;
begin
  Result := bkUnknown;
  case ASymbology of
    101..103: Result := bkEan8;
    { EAN-13, and ISBN, ISMN, ISSN, EAN-99, which are EAN-13 }
    107..120: Result := bkEan13;
    121..123: Result := bkUpcA;
    124..126: Result := bkUpcE;
    130: Result := bkItf;
    137, 138: Result := bkCode39;
    142, 143: Result := bkCode93;
    144..147: Result := bkCode128;
    150: Result := bkCodabar;
    160: Result := bkAztec;
    162: Result := bkDataMatrix;
    167: Result := bkPdf417;
    168: Result := bkQRCode;
  end;
end;

{$REGION 'WinRT'}

procedure Check(AResult: HRESULT);
begin
  if AResult < 0 then
    raise EOSError.Create(SysErrorMessage(Cardinal(AResult)));
end;

{ and lets the HSTRING go }
function TextOf(AString: HSTRING): string;
begin
  var Count: Cardinal := 0;
  var Chars := WindowsGetStringRawBuffer(AString, @Count);
  SetString(Result, Chars, Count);
  WindowsDeleteString(AString);
end;

function BytesOf(const ABuffer: IInspectable): TBytes;
begin
  Result := nil;
  var Buffer: IBuffer;
  var Access: IBufferByteAccess;
  var Count: Cardinal := 0;
  var Data: PByte := nil;
  if Supports(ABuffer, IBuffer, Buffer) and Supports(ABuffer, IBufferByteAccess, Access) and
    (Buffer.get_Length(Count) >= 0) and (Count > 0) and (Access.Buffer(Data) >= 0) then
  begin
    SetLength(Result, Count);
    Move(Data^, Result[0], Count);
  end;
end;

{ AStop: 0 or an event that ends the waiting. False: it was not completed }
function Answered(const AOperation: IInspectable; AStop: THandle): Boolean;
begin
  Result := False;
  var Info: IAsyncInfoRaw;
  if not Supports(AOperation, IAsyncInfoRaw, Info) then
    Exit;
  var EndTime := GetTickCount64 + AnswerTime;
  var Status := AsyncStatus.Started;
  while (Info.get_Status(Status) >= 0) and (Status = AsyncStatus.Started) do
  begin
    if AStop = 0 then
      Sleep(10);
    if (AStop <> 0) and (WaitForSingleObject(AStop, 10) = WAIT_OBJECT_0) or (GetTickCount64 > EndTime) then
    begin
      Info.Cancel;
      Exit;
    end;
  end;
  Result := Status = AsyncStatus.Completed;
end;

function ResultOf(const AOperation: IAsyncObject; AStop: THandle): IInspectable;
begin
  Result := nil;
  if Answered(AOperation, AStop) and (AOperation.GetResults(Result) < 0) then
    Result := nil;
end;

procedure GetStatics(const AClass: string; const AId: TGUID; out AStatics);
begin
  Check(RoGetActivationFactory(TWindowsString.Create(AClass), AId, AStatics));
end;

function FindScanners(AStop: THandle): TArray<TPosScannerName>;
begin
  Result := nil;
  var Devices: IDeviceInformationStatics;
  var Operation: IAsyncObject;
  GetStatics('Windows.Devices.Enumeration.DeviceInformation', IDeviceInformationStatics, Devices);
  Check(Devices.FindAllAsyncBy(TWindowsString.Create(ScannerSelector), Operation));

  var Found := ResultOf(Operation, AStop);
  if not Assigned(Found) then
    Exit;
  { what an operation gives is the interface it is of }
  var List := IObjectList(Pointer(Found));
  var Count: Cardinal := 0;
  Check(List.get_Size(Count));
  for var I := 0 to Integer(Count) - 1 do
  begin
    var Item: IInspectable;
    var Device: IDeviceInformation;
    var Text: HSTRING := 0;
    if (List.GetAt(I, Item) < 0) or not Supports(Item, IDeviceInformation, Device) then
      Continue;
    var Scanner: TPosScannerName;
    Check(Device.get_Id(Text));
    Scanner.Id := TextOf(Text);
    Check(Device.get_Name(Text));
    Scanner.Name := TextOf(Text);
    Result := Result + [Scanner];
  end;
end;

{$ENDREGION}

{$REGION 'handlers'}

constructor TDataHandler.Create(AChannel: TPosScannerChannel; const ADevice: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FChannel := AChannel;
  FDevice := ADevice;
end;

destructor TDataHandler.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TDataHandler.Detach;
begin
  FLock.Enter;
  FChannel := nil;
  FLock.Leave;
end;

function TDataHandler.Invoke(const ASender: IInspectable; const AArgs: IBarcodeScannerDataReceivedEventArgs): HRESULT;
begin
  Result := S_OK;
  try
    var Inner: IInspectable;
    var Report: IBarcodeScannerReport;
    if (AArgs.get_Report(Inner) < 0) or not Supports(Inner, IBarcodeScannerReport, Report) then
      Exit;
    var Symbology: Cardinal := 0;
    Report.get_ScanDataType(Symbology);
    var Data: IInspectable;
    var Bytes: TBytes := nil;
    { the text alone; ScanData is with all the scanner sends around it }
    if Report.get_ScanDataLabel(Data) >= 0 then
      Bytes := BytesOf(Data);
    if (Bytes = nil) and (Report.get_ScanData(Data) >= 0) then
      Bytes := BytesOf(Data);
    FLock.Enter;
    try
      if Assigned(FChannel) and (Bytes <> nil) then
        FChannel.Deliver(FDevice, Bytes, Symbology);
    finally
      FLock.Leave;
    end;
  except
    { not through Windows' frames }
    Result := E_FAIL;
  end;
end;

function IsInFront: Boolean;
begin
  var Process: Cardinal := 0;
  GetWindowThreadProcessId(GetForegroundWindow, @Process);
  Result := Process = GetCurrentProcessId;
end;

{ another program wants it }
function TReleaseHandler.Invoke(const ASender: IInspectable; const AClaimed: IClaimedBarcodeScanner): HRESULT;
begin
  if IsInFront then
    Result := AClaimed.RetainDevice
  else
  begin
    InterlockedExchange(FReleased, 1);
    Result := S_OK;
  end;
end;

destructor THeldScanner.Destroy;
begin
  if Assigned(FData) then
    FData.Detach;
  if Assigned(FClaimed) then
  begin
    FClaimed.remove_DataReceived(FDataToken);
    FClaimed.remove_ReleaseDeviceRequested(FReleaseToken);
    { gives it back }
    var Closable: IClosable;
    if Supports(FClaimed, IClosable, Closable) then
      Closable.Close;
  end;
  inherited;
end;

{$ENDREGION}

{$REGION 'TPosScannerChannel'}

procedure TPosScannerChannel.Deliver(const ADevice: string; const AData: TBytes; ASymbology: Cardinal);
begin
  Arrived(ADevice, AData, True, KindOfSymbology(ASymbology));
end;

{ nil: another program has it and does not let go, or it is gone }
function Claim(AChannel: TPosScannerChannel; const AId: string; AStop: THandle): THeldScanner;
begin
  Result := nil;
  var Statics: IBarcodeScannerStatics;
  GetStatics('Windows.Devices.PointOfService.BarcodeScanner', IBarcodeScannerStatics, Statics);
  var Operation: IAsyncObject;
  var Scanner: IBarcodeScanner;
  var Claimed: IClaimedBarcodeScanner;
  if (Statics.FromIdAsync(TWindowsString.Create(AId), Operation) < 0) or
    not Supports(ResultOf(Operation, AStop), IBarcodeScanner, Scanner) then
    Exit;
  Operation := nil;
  if (Scanner.ClaimScannerAsync(Operation) < 0) or
    not Supports(ResultOf(Operation, AStop), IClaimedBarcodeScanner, Claimed) then
    Exit;

  var Held := THeldScanner.Create;
  try
    Held.FScanner := Scanner;
    Held.FClaimed := Claimed;
    Held.FData := TDataHandler.Create(AChannel, AId);
    Held.FDataRef := IDataReceivedHandler(Held.FData);
    Held.FRelease := TReleaseHandler.Create;
    Held.FReleaseRef := IReleaseRequestedHandler(Held.FRelease);
    Check(Claimed.add_DataReceived(Held.FDataRef, Held.FDataToken));
    Check(Claimed.add_ReleaseDeviceRequested(Held.FReleaseRef, Held.FReleaseToken));
    { the text without what is around it, and the kind }
    Check(Claimed.put_IsDecodeDataEnabled(True));
    Check(Claimed.put_IsDisabledOnDataReceived(False));
    var Action: IInspectable;
    Check(Claimed.EnableAsync(Action));
    if Answered(Action, AStop) then
    begin
      Result := Held;
      Held := nil;
    end;
  finally
    Held.Free;
  end;
end;

procedure TPosScannerChannel.Listen;
begin
  RoInitialize(RO_INIT_MULTITHREADED);
  var Delay: Cardinal := LookDelay;
  var Held := TObjectDictionary<string, THeldScanner>.Create([doOwnsValues]);
  try
    repeat
      Delay := LookDelay;
      try
        var Names := FindScanners(StopEvent);
        for var Id in Held.Keys.ToArray do
        begin
          var IsThere := Held[Id].FRelease.FReleased = 0;
          if IsThere then
          begin
            IsThere := False;
            for var Name in Names do
              IsThere := IsThere or (Name.Id = Id);
          end;
          if not IsThere then
            Held.Remove(Id);
        end;
        for var Name in Names do
          if not Held.ContainsKey(Name.Id) and IsInFront and not Stopped then
          begin
            var Mine := Claim(Self, Name.Id, StopEvent);
            if Assigned(Mine) then
              Held.Add(Name.Id, Mine);
          end;
        if Held.Count > 0 then
          SetState(ccsReady)
        else if Names = nil then
          SetState(ccsWaiting, SRes(@SPosScannerNone))
        else if IsInFront then
          SetState(ccsWaiting, SRes(@SPosScannerInUse))
        else
          { it is asked for as soon as this program comes to the front }
          Delay := 300;
      except
        on E: Exception do
          SetState(ccsWaiting, E.Message);
      end;
    until Stopped(Delay);
  finally
    Held.Free;
    RoUninitialize;
  end;
end;

class function TPosScannerChannel.Scanners: TArray<TPosScannerName>;
begin
  var Found: TArray<TPosScannerName> := nil;
  { a thread of its own: the answer to one with windows could need its messages }
  var Asking := TThread.CreateAnonymousThread(
    procedure
    begin
      RoInitialize(RO_INIT_MULTITHREADED);
      try
        try
          Found := FindScanners(0);
        except
          { a Windows without it (Server Core): there are none }
          on EOSError do ;
        end;
      finally
        RoUninitialize;
      end;
    end);
  Asking.FreeOnTerminate := False;
  Asking.Start;
  Asking.WaitFor;
  Asking.Free;
  Result := Found;
end;

{$ENDREGION}

initialization
  PosResStrings[0].Res := @SPosScannerNone; PosResStrings[0].Name := 'SPosScannerNone';
  PosResStrings[1].Res := @SPosScannerInUse; PosResStrings[1].Name := 'SPosScannerInUse';
  RegisterLangStrings('System.Barcode.PosScanner', PosResStrings);

finalization
  UnregisterLangStrings(PosResStrings);

end.
