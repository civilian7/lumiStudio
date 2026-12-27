unit System.SerialPort;

{ A serial port (COM) that is listened to: a barcode scanner, a scale, a card terminal.

    var Port := TSerialPort.Create;
    Port.PortName := 'COM3';
    Port.OnReceive := procedure(const AData: TBytes) begin ... end;
    Port.Open;

  The port is opened and read on a thread of its own. A device that is not there, or is pulled out, is no error: the
  thread tries again every other second until Close, and OnStateChange tells of it (State, StateText). Data comes as it
  arrives, in pieces of any length; what a message is the device's manual says.

  The events come on the port's thread. In an application with forms they go to the main thread by TThread.Queue; what a
  closed port had queued there must not reach an object that is gone, which is why Vcl.BarcodeScanner has its own window
  for it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Winapi.Windows;
{$ENDREGION}

type
  ESerialPortError = class(Exception);

  TSerialParity = (spNone, spOdd, spEven);
  TSerialStopBits = (ssbOne, ssbTwo);
  { spsClosed: Open was not called. spsWaiting: the port is not there, or another program has it }
  TSerialPortState = (spsClosed, spsWaiting, spsOpen);

  TSerialDataEvent = reference to procedure(const AData: TBytes);

  TSerialPort = class
  private
    FPortName: string;
    FBaudRate: Cardinal;
    FDataBits: Byte;
    FParity: TSerialParity;
    FStopBits: TSerialStopBits;
    FRetryDelay: Cardinal;
    FOnReceive: TSerialDataEvent;
    FOnStateChange: TProc;
    FLock: TCriticalSection;
    FWriteLock: TCriticalSection;
    FThread: TThread;
    FStop: THandle;
    FHandle: THandle;
    FState: TSerialPortState;
    FStateText: string;
    procedure CheckClosed;
    procedure SetPortName(const AValue: string);
    procedure SetBaudRate(AValue: Cardinal);
    procedure SetDataBits(AValue: Byte);
    procedure SetParity(AValue: TSerialParity);
    procedure SetStopBits(AValue: TSerialStopBits);
    function  GetState: TSerialPortState;
    function  GetStateText: string;
    procedure SetState(AState: TSerialPortState; const AText: string);
    procedure Listen;
    procedure ReadUntilGone(AHandle: THandle);
  protected
    { the open device, for overlapped reading; INVALID_HANDLE_VALUE and why when it cannot be opened. A test gives a
      pipe }
    function OpenDevice(out AReason: string): THandle; virtual;
  public
    constructor Create; virtual;
    destructor Destroy; override;
    { returns at once: the port opens on the thread }
    procedure Open;
    procedure Close;
    function  Active: Boolean;
    { waits until it is written, ATimeoutMs at most. An error when the port is not open }
    procedure Write(const AData: TBytes; ATimeoutMs: Cardinal = 2000);

    { the ports of this PC now, 'COM3', by number }
    class function PortNames: TArray<string>; static;

    { these cannot be changed while it is open }
    property PortName: string read FPortName write SetPortName;
    property BaudRate: Cardinal read FBaudRate write SetBaudRate;
    property DataBits: Byte read FDataBits write SetDataBits;
    property Parity: TSerialParity read FParity write SetParity;
    property StopBits: TSerialStopBits read FStopBits write SetStopBits;
    { milliseconds between two tries }
    property RetryDelay: Cardinal read FRetryDelay write FRetryDelay;

    property State: TSerialPortState read GetState;
    { why it is waiting, in Windows' words }
    property StateText: string read GetStateText;
    property OnReceive: TSerialDataEvent read FOnReceive write FOnReceive;
    property OnStateChange: TProc read FOnStateChange write FOnStateChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Win.Registry,
  Win32.Devices.Communication;
{$ENDREGION}

resourcestring
  SSerialPortNoName = '직렬 포트의 이름(COM3 등)이 비어 있습니다.';
  SSerialPortIsOpen = '열려 있는 직렬 포트의 설정은 바꿀 수 없습니다. 먼저 닫으세요.';
  SSerialPortNotOpen = '직렬 포트 %s 이(가) 열려 있지 않습니다.';
  SSerialPortWrite = '직렬 포트 %s 에 쓰지 못했습니다: %s';

var
  SerialResStrings: array[0..3] of TResStringItem;

const
  ReadSize = 4096;

type
  TListener = class(TThread)
  private
    FPort: TSerialPort;
  protected
    procedure Execute; override;
  public
    constructor Create(APort: TSerialPort);
  end;

constructor TListener.Create(APort: TSerialPort);
begin
  FPort := APort;
  inherited Create(False);
end;

procedure TListener.Execute;
begin
  FPort.Listen;
end;

{$REGION 'TSerialPort'}

constructor TSerialPort.Create;
begin
  inherited;
  FBaudRate := 9600;
  FDataBits := 8;
  FRetryDelay := 2000;
  FHandle := INVALID_HANDLE_VALUE;
  FLock := TCriticalSection.Create;
  FWriteLock := TCriticalSection.Create;
  FStop := CreateEventW(nil, True, False, nil);
end;

destructor TSerialPort.Destroy;
begin
  Close;
  if FStop <> 0 then
    CloseHandle(FStop);
  FWriteLock.Free;
  FLock.Free;
  inherited;
end;

procedure TSerialPort.CheckClosed;
begin
  if Assigned(FThread) then
    raise ESerialPortError.Create(SRes(@SSerialPortIsOpen));
end;

procedure TSerialPort.SetPortName(const AValue: string);
begin
  CheckClosed;
  FPortName := Trim(AValue);
end;

procedure TSerialPort.SetBaudRate(AValue: Cardinal);
begin
  CheckClosed;
  FBaudRate := AValue;
end;

procedure TSerialPort.SetDataBits(AValue: Byte);
begin
  CheckClosed;
  FDataBits := AValue;
end;

procedure TSerialPort.SetParity(AValue: TSerialParity);
begin
  CheckClosed;
  FParity := AValue;
end;

procedure TSerialPort.SetStopBits(AValue: TSerialStopBits);
begin
  CheckClosed;
  FStopBits := AValue;
end;

function TSerialPort.GetState: TSerialPortState;
begin
  FLock.Enter;
  try
    Result := FState;
  finally
    FLock.Leave;
  end;
end;

function TSerialPort.GetStateText: string;
begin
  FLock.Enter;
  try
    Result := FStateText;
  finally
    FLock.Leave;
  end;
end;

procedure TSerialPort.SetState(AState: TSerialPortState; const AText: string);
begin
  FLock.Enter;
  try
    var Same := (FState = AState) and (FStateText = AText);
    FState := AState;
    FStateText := AText;
    if Same then
      Exit;
  finally
    FLock.Leave;
  end;
  if Assigned(FOnStateChange) then
    FOnStateChange();
end;

function TSerialPort.Active: Boolean;
begin
  Result := Assigned(FThread);
end;

procedure TSerialPort.Open;
begin
  if Active then
    Exit;
  if FPortName = '' then
    raise ESerialPortError.Create(SRes(@SSerialPortNoName));
  ResetEvent(FStop);
  FThread := TListener.Create(Self);
end;

procedure TSerialPort.Close;
begin
  if not Active then
    Exit;
  SetEvent(FStop);
  FThread.WaitFor;
  FreeAndNil(FThread);
  SetState(spsClosed, '');
end;

function TSerialPort.OpenDevice(out AReason: string): THandle;
begin
  AReason := '';
  { COM10 and up open by this form of the name only }
  Result := CreateFileW(PWideChar('\\.\' + FPortName), GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING,
    FILE_FLAG_OVERLAPPED, 0);
  if Result = INVALID_HANDLE_VALUE then
  begin
    AReason := SysErrorMessage(GetLastError);
    Exit;
  end;

  var Settings := Default(DCB);
  Settings.DCBlength := SizeOf(Settings);
  var Fine := GetCommState(Result, Settings);
  if Fine then
  begin
    Settings.BaudRate := FBaudRate;
    Settings.ByteSize := FDataBits;
    Settings.Parity := DCB_PARITY(Ord(FParity));
    Settings.StopBits := if FStopBits = ssbTwo then TWOSTOPBITS else ONESTOPBIT;
    { fBinary, and DTR and RTS on: many a scanner sends only to a PC that shows it is there. No flow control }
    Settings._bitfield := $0001 or (1 shl 4) or (1 shl 12);
    Fine := SetCommState(Result, Settings);
  end;
  { a read returns with what has come, or waits for the first byte }
  var Timeouts := Default(COMMTIMEOUTS);
  Timeouts.ReadIntervalTimeout := MAXDWORD;
  Timeouts.ReadTotalTimeoutMultiplier := MAXDWORD;
  Timeouts.ReadTotalTimeoutConstant := MAXDWORD - 1;
  Fine := Fine and SetCommTimeouts(Result, Timeouts);
  if not Fine then
  begin
    AReason := SysErrorMessage(GetLastError);
    CloseHandle(Result);
    Result := INVALID_HANDLE_VALUE;
  end;
end;

procedure TSerialPort.Listen;
begin
  repeat
    var Reason: string;
    var Device := OpenDevice(Reason);
    if Device = INVALID_HANDLE_VALUE then
      SetState(spsWaiting, Reason)
    else
    begin
      FWriteLock.Enter;
      FHandle := Device;
      FWriteLock.Leave;
      SetState(spsOpen, '');
      try
        ReadUntilGone(Device);
      finally
        FWriteLock.Enter;
        FHandle := INVALID_HANDLE_VALUE;
        FWriteLock.Leave;
        CloseHandle(Device);
      end;
    end;
  until WaitForSingleObject(FStop, FRetryDelay) = WAIT_OBJECT_0;
end;

{ returns when the device is gone or Close was called }
procedure TSerialPort.ReadUntilGone(AHandle: THandle);
begin
  var Buffer: TBytes;
  SetLength(Buffer, ReadSize);
  var Reason: Cardinal := ERROR_DEVICE_NOT_CONNECTED;
  var Arrived := CreateEventW(nil, True, False, nil);
  try
    while WaitForSingleObject(FStop, 0) <> WAIT_OBJECT_0 do
    begin
      var Pending := Default(OVERLAPPED);
      Pending.hEvent := Arrived;
      var Count: Cardinal := 0;
      if not ReadFile(AHandle, @Buffer[0], ReadSize, nil, @Pending) and (GetLastError <> ERROR_IO_PENDING) then
      begin
        Reason := GetLastError;
        Break;
      end;
      var Waited: array[0..1] of THandle;
      Waited[0] := FStop;
      Waited[1] := Arrived;
      if WaitForMultipleObjects(2, @Waited[0], False, INFINITE) <> WAIT_OBJECT_0 + 1 then
      begin
        { the read writes into Buffer until it is known to have ended }
        CancelIoEx(AHandle, @Pending);
        GetOverlappedResult(AHandle, Pending, Count, True);
        Break;
      end;
      if not GetOverlappedResult(AHandle, Pending, Count, True) then
      begin
        Reason := GetLastError;
        Break;
      end;
      { some drivers answer at once with nothing when the device is gone: not a loop at full speed }
      if Count = 0 then
        WaitForSingleObject(FStop, 50)
      else if Assigned(FOnReceive) then
        FOnReceive(Copy(Buffer, 0, Integer(Count)));
    end;
  finally
    CloseHandle(Arrived);
  end;
  if WaitForSingleObject(FStop, 0) <> WAIT_OBJECT_0 then
    SetState(spsWaiting, SysErrorMessage(Reason));
end;

procedure TSerialPort.Write(const AData: TBytes; ATimeoutMs: Cardinal);
begin
  if Length(AData) = 0 then
    Exit;
  FWriteLock.Enter;
  try
    if FHandle = INVALID_HANDLE_VALUE then
      raise ESerialPortError.Create(SRes(@SSerialPortNotOpen, [FPortName]));
    var Pending := Default(OVERLAPPED);
    Pending.hEvent := CreateEventW(nil, True, False, nil);
    try
      var Count: Cardinal := 0;
      var Error: Cardinal := 0;
      if not WriteFile(FHandle, @AData[0], Length(AData), nil, @Pending) and (GetLastError <> ERROR_IO_PENDING) then
        Error := GetLastError
      else
      begin
        if WaitForSingleObject(Pending.hEvent, ATimeoutMs) <> WAIT_OBJECT_0 then
        begin
          Error := ERROR_TIMEOUT;
          CancelIoEx(FHandle, @Pending);
        end;
        if not GetOverlappedResult(FHandle, Pending, Count, True) and (Error = 0) then
          Error := GetLastError;
      end;
      if Error <> 0 then
        raise ESerialPortError.Create(SRes(@SSerialPortWrite, [FPortName, SysErrorMessage(Error)]));
    finally
      CloseHandle(Pending.hEvent);
    end;
  finally
    FWriteLock.Leave;
  end;
end;

class function TSerialPort.PortNames: TArray<string>;
begin
  Result := nil;
  var Registry := TRegistry.Create(KEY_READ);
  var Names := TStringList.Create;
  try
    Registry.RootKey := HKEY_LOCAL_MACHINE;
    if not Registry.OpenKeyReadOnly('HARDWARE\DEVICEMAP\SERIALCOMM') then
      Exit;
    Registry.GetValueNames(Names);
    for var I := 0 to Names.Count - 1 do
      Result := Result + [Registry.ReadString(Names[I])];
  finally
    Names.Free;
    Registry.Free;
  end;
  { COM3 before COM12 }
  for var I := 1 to High(Result) do
  begin
    var Moved := Result[I];
    var Place := I - 1;
    while (Place >= 0) and ((Length(Result[Place]) > Length(Moved)) or
      (Length(Result[Place]) = Length(Moved)) and (CompareText(Result[Place], Moved) > 0)) do
    begin
      Result[Place + 1] := Result[Place];
      Dec(Place);
    end;
    Result[Place + 1] := Moved;
  end;
end;

{$ENDREGION}

initialization
  SerialResStrings[0].Res := @SSerialPortNoName; SerialResStrings[0].Name := 'SSerialPortNoName';
  SerialResStrings[1].Res := @SSerialPortIsOpen; SerialResStrings[1].Name := 'SSerialPortIsOpen';
  SerialResStrings[2].Res := @SSerialPortNotOpen; SerialResStrings[2].Name := 'SSerialPortNotOpen';
  SerialResStrings[3].Res := @SSerialPortWrite; SerialResStrings[3].Name := 'SSerialPortWrite';
  RegisterLangStrings('System.SerialPort', SerialResStrings);

finalization
  UnregisterLangStrings(SerialResStrings);

end.
