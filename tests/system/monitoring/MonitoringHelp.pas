unit MonitoringHelp;

{ What the monitors' tests share: the log their events write, waiting for it, and the process's handles and threads. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs;
{$ENDREGION}

type
  { events of any thread, one line each }
  TEventTrace = class
  strict private
    FLines: TStringList;
    FLock: TCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;

    procedure Add(const ALine: string);
    procedure Clear;
    function  Count: Integer;
    function  Has(const ALine: string): Boolean;
    function  Text: string;
  end;

{ True when ACondition holds in time. The main thread's events run while it waits, unless APump is False (a program
  without a message loop). }
function WaitUntil(const ACondition: TFunc<Boolean>; ATimeoutMs: Cardinal = 5000; APump: Boolean = True): Boolean;
procedure Pause(AMs: Cardinal);

function HandleCount: Integer;
function ThreadCount: Integer;

{ out\scratch\monitoring-test of this checkout }
function ScratchFolder: string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Winapi.Windows,
  Win32.System.Diagnostics.ToolHelp,
  Win32.System.Threading;
{$ENDREGION}

function WaitUntil(const ACondition: TFunc<Boolean>; ATimeoutMs: Cardinal; APump: Boolean): Boolean;
begin
  var Started := GetTickCount64;
  while not ACondition() do
  begin
    if GetTickCount64 - Started > ATimeoutMs then
      Exit(False);
    if APump then
      CheckSynchronize(5)
    else
      Sleep(5);
  end;
  Result := True;
end;

procedure Pause(AMs: Cardinal);
begin
  WaitUntil(
    function: Boolean
    begin
      Result := False;
    end, AMs);
end;

function HandleCount: Integer;
begin
  var Count: Cardinal := 0;
  GetProcessHandleCount(GetCurrentProcess, Count);
  Result := Integer(Count);
end;

function ThreadCount: Integer;
begin
  Result := 0;
  var Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
  try
    var Entry := Default(THREADENTRY32);
    Entry.dwSize := SizeOf(Entry);
    var More: Boolean := Thread32First(Snapshot, Entry);
    while More do
    begin
      if Entry.th32OwnerProcessID = GetCurrentProcessId then
        Inc(Result);
      More := Thread32Next(Snapshot, Entry);
    end;
  finally
    CloseHandle(Snapshot);
  end;
end;

function ScratchFolder: string;
begin
  Result := ExtractFileDir(ParamStr(0));
  while not FileExists(Result + '\platform.cfg') do
  begin
    if ExtractFileDir(Result) = Result then
      raise Exception.Create('platform.cfg is not above ' + ParamStr(0));
    Result := ExtractFileDir(Result);
  end;
  Result := Result + '\out\scratch\monitoring-test';
end;

{$REGION 'TEventTrace'}
constructor TEventTrace.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FLines := TStringList.Create;
end;

destructor TEventTrace.Destroy;
begin
  FLines.Free;
  FLock.Free;
  inherited;
end;

procedure TEventTrace.Add(const ALine: string);
begin
  FLock.Enter;
  try
    FLines.Add(ALine);
  finally
    FLock.Leave;
  end;
end;

procedure TEventTrace.Clear;
begin
  FLock.Enter;
  try
    FLines.Clear;
  finally
    FLock.Leave;
  end;
end;

function TEventTrace.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FLines.Count;
  finally
    FLock.Leave;
  end;
end;

function TEventTrace.Has(const ALine: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FLines.IndexOf(ALine) >= 0;
  finally
    FLock.Leave;
  end;
end;

function TEventTrace.Text: string;
begin
  FLock.Enter;
  try
    Result := string.Join('|', FLines.ToStringArray);
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

end.
