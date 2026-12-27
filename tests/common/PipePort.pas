{ A TSerialPort whose device is a named pipe, and the device's end of it: for tests on a PC without a serial port. }
unit PipePort;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SerialPort,
  Winapi.Windows;
{$ENDREGION}

type
  { the port's name is the pipe's }
  TPipePort = class(TSerialPort)
  protected
    function OpenDevice(out AReason: string): THandle; override;
  public
    constructor Create; override;
  end;

  { the scanner: Plug, Send, Unplug }
  TPipeDevice = class
  private
    FName: string;
    FHandle: THandle;
  public
    constructor Create(const AName: string);
    destructor Destroy; override;
    procedure Plug;
    procedure Unplug;
    { the port has opened it }
    function  Met: Boolean;
    procedure Send(const AText: RawByteString);
    function  Receive(ACount: Integer): RawByteString;
  end;

implementation

const
  Retry = 30;

constructor TPipePort.Create;
begin
  inherited;
  RetryDelay := Retry;
end;

function TPipePort.OpenDevice(out AReason: string): THandle;
begin
  AReason := '';
  Result := CreateFileW(PWideChar('\\.\pipe\' + PortName), GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING,
    FILE_FLAG_OVERLAPPED, 0);
  if Result = INVALID_HANDLE_VALUE then
    AReason := SysErrorMessage(GetLastError);
end;

constructor TPipeDevice.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
  FHandle := INVALID_HANDLE_VALUE;
end;

destructor TPipeDevice.Destroy;
begin
  Unplug;
  inherited;
end;

procedure TPipeDevice.Plug;
begin
  FHandle := CreateNamedPipeW(PWideChar('\\.\pipe\' + FName), PIPE_ACCESS_DUPLEX, PIPE_NOWAIT, 1, 4096, 4096, 0, nil);
  if FHandle = INVALID_HANDLE_VALUE then
    RaiseLastOSError;
end;

procedure TPipeDevice.Unplug;
begin
  if FHandle <> INVALID_HANDLE_VALUE then
    CloseHandle(FHandle);
  FHandle := INVALID_HANDLE_VALUE;
end;

function TPipeDevice.Met: Boolean;
begin
  Result := ConnectNamedPipe(FHandle, nil) or (GetLastError = ERROR_PIPE_CONNECTED);
end;

procedure TPipeDevice.Send(const AText: RawByteString);
begin
  var Count: Cardinal := 0;
  if not WriteFile(FHandle, PByte(PAnsiChar(AText)), Length(AText), @Count, nil) then
    RaiseLastOSError;
end;

function TPipeDevice.Receive(ACount: Integer): RawByteString;
begin
  Result := '';
  var Limit := GetTickCount64 + 5000;
  while (Length(Result) < ACount) and (GetTickCount64 < Limit) do
  begin
    var Buffer: array[0..255] of AnsiChar;
    var Count: Cardinal := 0;
    if ReadFile(FHandle, PByte(@Buffer[0]), SizeOf(Buffer), @Count, nil) and (Count > 0) then
      Result := Result + Copy(RawByteString(PAnsiChar(@Buffer[0])), 1, Count)
    else
      Sleep(5);
  end;
end;

end.
