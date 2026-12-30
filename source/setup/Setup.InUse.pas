unit Setup.InUse;

{
  Inno Setup
  Copyright (C) 1997-2026 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  Altered for lumi: the Restart Manager's use (RestartManager.pas by Martijn Laan, and what Setup.MainFunc.pas,
  Setup.WizardForm.pas and Setup.Install.HelperFunc.pas do with it) in one class. New: which files are in use is found
  by opening them, only those are asked about, and a program with a window is asked to close first as its user would. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils;
{$ENDREGION}

type
  { a program that uses files Setup has to replace }
  TFileUser = record
    ProcessId: DWORD;
    StartTime: TFileTime;
    { as the Restart Manager calls it (the program's description), and its file }
    Name, FileName: string;
  end;

  TFileUsers = class
  strict private
    FSession: DWORD;
    FStarted, FCanRestart: Boolean;
    FClosed: TArray<TFileUser>;
    function StillRuns(const AUser: TFileUser): Boolean;
    procedure EndSession;
  public
    destructor Destroy; override;
    { those of AFiles that cannot be replaced now, because a program has them open }
    class function Busy(const AFiles: TArray<string>): TArray<string>; static;
    { the programs that use AFiles }
    function UsersOf(const AFiles: TArray<string>): TArray<TFileUser>;
    { the programs of UsersOf closed: first by closing their windows (they ask about unsaved work themselves, for
      ASeconds at most), then by the Restart Manager; AForce: also those that do not answer }
    procedure Close(const AUsers: TArray<TFileUser>; const AAppDir: string; ASeconds: Integer; AForce: Boolean);
    { the closed programs started again: those Windows knows how to (RegisterApplicationRestart), AAll: also the others
      that lie in AAppDir }
    procedure Restart(AAll: Boolean; const AAppDir: string);
  end;

{ the programs' names, a line each; none known: the first of AFiles }
function UserNames(const AUsers: TArray<TFileUser>; const AFiles: TArray<string>): string;

implementation

{$REGION 'uses'}
uses
  Winapi.Messages, Setup.Common, Setup.Log, Setup.Shell;
{$ENDREGION}

const
  rstrtmgr = 'rstrtmgr.dll';
  RmForceShutdown = 1;
  ProcessQueryLimited = $1000;

type
  TRmUniqueProcess = record
    ProcessId: DWORD;
    StartTime: TFileTime;
  end;
  TRmProcessInfo = record
    Process: TRmUniqueProcess;
    AppName: array[0..255] of WideChar;
    ServiceShortName: array[0..63] of WideChar;
    ApplicationType: DWORD;
    AppStatus: ULONG;
    SessionId: DWORD;
    Restartable: BOOL;
  end;

  TRmStartSession = function(out ASession: DWORD; AFlags: DWORD; AKey: PWideChar): DWORD; stdcall;
  TRmRegisterResources = function(ASession: DWORD; AFileCount: UINT; AFiles: Pointer; AProcessCount: UINT; AProcesses: Pointer;
    AServiceCount: UINT; AServices: Pointer): DWORD; stdcall;
  TRmGetList = function(ASession: DWORD; out ANeeded: UINT; var ACount: UINT; AProcesses: Pointer; out AReasons: DWORD): DWORD; stdcall;
  TRmShutdown = function(ASession: DWORD; AFlags: ULONG; AStatus: Pointer): DWORD; stdcall;
  TRmRestart = function(ASession: DWORD; AFlags: DWORD; AStatus: Pointer): DWORD; stdcall;
  TRmEndSession = function(ASession: DWORD): DWORD; stdcall;

function UserNames(const AUsers: TArray<TFileUser>; const AFiles: TArray<string>): string;
begin
  Result := '';
  for var User in AUsers do
    Result := Result + (if Result = '' then '' else #13#10) + User.Name;
  if (Result = '') and (Length(AFiles) > 0) then
    Result := AFiles[0];
end;

destructor TFileUsers.Destroy;
begin
  EndSession;
  inherited;
end;

procedure TFileUsers.EndSession;
begin
  if FStarted then
    TRmEndSession(SystemRoutine(rstrtmgr, 'RmEndSession'))(FSession);
  FStarted := False;
end;

class function TFileUsers.Busy(const AFiles: TArray<string>): TArray<string>;
begin
  Result := nil;
  for var FileName in AFiles do
  begin
    var Attributes := GetFileAttributes(PChar(LongPath(FileName)));
    if (Attributes = INVALID_FILE_ATTRIBUTES) or (Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0) then
      Continue;
    { to write and to delete: a program that runs refuses the first, a file opened by someone one of the two }
    var Access: DWORD := if Attributes and FILE_ATTRIBUTE_READONLY <> 0 then DeleteAccess else GENERIC_WRITE or DeleteAccess;
    var Handle := CreateFile(PChar(LongPath(FileName)), Access, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
      nil, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, 0);
    if Handle <> INVALID_HANDLE_VALUE then
      CloseHandle(Handle)
    else if GetLastError in [ERROR_SHARING_VIOLATION, ERROR_LOCK_VIOLATION] then
      Result := Result + [FileName]
    else
      raise ESetupError.CreateFmt('%s: %s', [FileName, SysErrorMessage(GetLastError)]);
  end;
end;

function ProcessFileName(AProcess: DWORD): string;
var
  Buffer: array[0..2047] of Char;
begin
  Result := '';
  var Handle := OpenProcess(ProcessQueryLimited, False, AProcess);
  if Handle = 0 then
    Exit;
  var Size: DWORD := Length(Buffer);
  if QueryFullProcessImageName(Handle, 0, Buffer, @Size) then
    SetString(Result, Buffer, Size);
  CloseHandle(Handle);
end;

function TFileUsers.UsersOf(const AFiles: TArray<string>): TArray<TFileUser>;
var
  Key: array[0..32] of Char;
begin
  Result := nil;
  EndSession;
  if Length(AFiles) = 0 then
    Exit;
  FillChar(Key, SizeOf(Key), 0);
  FStarted := TRmStartSession(SystemRoutine(rstrtmgr, 'RmStartSession'))(FSession, 0, Key) = ERROR_SUCCESS;
  if not FStarted then
    Exit;
  var Names: TArray<PChar>;
  SetLength(Names, Length(AFiles));
  for var I := 0 to High(AFiles) do
    Names[I] := PChar(AFiles[I]);
  if TRmRegisterResources(SystemRoutine(rstrtmgr, 'RmRegisterResources'))(FSession, Length(Names), @Names[0], 0, nil, 0, nil) <>
    ERROR_SUCCESS then
  begin
    EndSession;
    Exit;
  end;
  var Found: TArray<TRmProcessInfo>;
  var Needed: UINT := 8;
  var Count: UINT := 0;
  var Reasons: DWORD := 0;
  var Error: DWORD := ERROR_MORE_DATA;
  { more programs may start while it is asked }
  for var I := 1 to 10 do
  begin
    if Error <> ERROR_MORE_DATA then
      Break;
    SetLength(Found, Needed + 4);
    Count := Length(Found);
    Error := TRmGetList(SystemRoutine(rstrtmgr, 'RmGetList'))(FSession, Needed, Count, @Found[0], Reasons);
  end;
  if Error <> ERROR_SUCCESS then
  begin
    LogFmt('RmGetList failed (%d).', [Error]);
    EndSession;
    Exit;
  end;
  for var I := 0 to Integer(Count) - 1 do
  begin
    if Found[I].Process.ProcessId = GetCurrentProcessId then
      Continue;
    var User := Default(TFileUser);
    User.ProcessId := Found[I].Process.ProcessId;
    User.StartTime := Found[I].Process.StartTime;
    User.FileName := ProcessFileName(User.ProcessId);
    User.Name := Found[I].AppName;
    if User.Name = '' then
      User.Name := ExtractFileName(User.FileName);
    LogFmt('In use by: %s (%s, process %d)', [User.Name, User.FileName, User.ProcessId]);
    Result := Result + [User];
  end;
end;

function TFileUsers.StillRuns(const AUser: TFileUser): Boolean;
begin
  Result := False;
  var Handle := OpenProcess(ProcessQueryLimited or SYNCHRONIZE, False, AUser.ProcessId);
  if Handle = 0 then
    Exit;
  var Created, Exited, Kernel, User: TFileTime;
  { the number may be another process' by now }
  Result := (WaitForSingleObject(Handle, 0) = WAIT_TIMEOUT) and
    (not GetProcessTimes(Handle, Created, Exited, Kernel, User) or (CompareFileTime(Created, AUser.StartTime) = 0));
  CloseHandle(Handle);
end;

type
  PCloseRequest = ^TCloseRequest;
  TCloseRequest = record
    ProcessId: DWORD;
    Asked: Integer;
  end;

function CloseMainWindow(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  Result := True;
  var Request := PCloseRequest(AParam);
  var Process: DWORD := 0;
  GetWindowThreadProcessId(AWindow, @Process);
  if (Process <> Request.ProcessId) or not IsWindowVisible(AWindow) or (GetWindow(AWindow, GW_OWNER) <> 0) then
    Exit;
  PostMessage(AWindow, WM_CLOSE, 0, 0);
  Inc(Request.Asked);
end;

procedure TFileUsers.Close(const AUsers: TArray<TFileUser>; const AAppDir: string; ASeconds: Integer; AForce: Boolean);
begin
  FClosed := AUsers;
  var Asked: TArray<TFileUser> := nil;
  for var User in AUsers do
    if PathStartsWith(User.FileName, AddBackslash(AAppDir)) then
    begin
      var Request: TCloseRequest;
      Request.ProcessId := User.ProcessId;
      Request.Asked := 0;
      EnumWindows(@CloseMainWindow, LPARAM(@Request));
      if Request.Asked > 0 then
      begin
        LogFmt('Asked %s to close.', [User.Name]);
        Asked := Asked + [User];
      end;
    end;
  if Length(Asked) > 0 then
  begin
    var Until_ := GetTickCount64 + UInt64(ASeconds) * 1000;
    var Running := True;
    while Running and (GetTickCount64 < Until_) do
    begin
      Sleep(200);
      Running := False;
      for var User in AUsers do
        Running := Running or StillRuns(User);
    end;
    if not Running then
      Exit;
    { its user was asked about unsaved work and did not let it close: it stays }
    for var User in Asked do
      if StillRuns(User) and not AForce then
      begin
        LogFmt('%s stays open.', [User.Name]);
        Exit;
      end;
  end;
  if not FStarted then
    Exit;
  var Error := TRmShutdown(SystemRoutine(rstrtmgr, 'RmShutdown'))(FSession, if AForce then RmForceShutdown else 0, nil);
  LogFmt('RmShutdown: %d', [Error]);
  { also when some did not close: the others are started again }
  FCanRestart := True;
end;

procedure TFileUsers.Restart(AAll: Boolean; const AAppDir: string);
begin
  if FCanRestart and FStarted then
  begin
    var Error := TRmRestart(SystemRoutine(rstrtmgr, 'RmRestart'))(FSession, 0, nil);
    LogFmt('RmRestart: %d', [Error]);
    FCanRestart := False;
  end;
  EndSession;
  if not AAll then
    Exit;
  var Started: TArray<string> := nil;
  for var User in FClosed do
  begin
    var Again := PathStartsWith(User.FileName, AddBackslash(AAppDir)) and FileThere(User.FileName) and not StillRuns(User);
    for var Other in Started do
      Again := Again and not PathSame(Other, User.FileName);
    if Again then
    begin
      Started := Started + [User.FileName];
      LogFmt('Starting again: %s', [User.FileName]);
      StartAsUser(User.FileName, '', AAppDir);
    end;
  end;
  FClosed := nil;
end;

end.
