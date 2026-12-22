unit Launcher.Client;

{ For the application: what its launcher knows. Without a launcher (a build in the IDE, a copy of the program alone)
  LauncherFile is '' and the rest does nothing. }

interface

type
  TUpdateState = (usNoLauncher, usLatest, usReady, usFailed);
  TUpdateAnswer = reference to procedure(AState: TUpdateState; const AVersion: string);

{ the version in this program's own file (the project's versionInfo), '' none }
function OwnVersion: string;
{ the launcher of this installation: what a shortcut or a file association is to name }
function LauncherFile: string;
{ the version the next start will put in place, '' none }
function ReadyVersion: string;
{ looks at the releases now, in a thread; the answer comes in the main thread }
procedure CheckForUpdate(const AAnswer: TUpdateAnswer);
{ to be called when the program closes: the launcher updates it afterwards. For a program that is mostly started by
  itself (by a file's association) and not by its launcher }
procedure UpdateAfterExit;
{ starts the launcher, which waits for this program to end; then close it. False: no launcher }
function RestartToUpdate: Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Json,
  Winapi.Windows,
  Launcher.Install;
{$ENDREGION}

const
  { Launcher's switches and exit codes, without the launcher in the application }
  SwitchCheck = '--launcher-check';
  SwitchRestart = '--launcher-restart=';
  SwitchAfter = '--launcher-after=';
  CheckNothingNew = 0;
  CheckReady = 10;

var
  { RestartToUpdate has a launcher waiting already }
  GRestarting: Boolean;

function OwnVersion: string;
begin
  Result := '';
  var Handle: DWORD := 0;
  var Size := GetFileVersionInfoSize(PChar(ParamStr(0)), Handle);
  if Size = 0 then
    Exit;
  var Data: TBytes;
  SetLength(Data, Size);
  var Fixed: PVSFixedFileInfo := nil;
  var FixedSize: UINT := 0;
  if not GetFileVersionInfo(PChar(ParamStr(0)), 0, Size, @Data[0]) or
    not VerQueryValue(@Data[0], '\', Pointer(Fixed), FixedSize) then
    Exit;
  Result := Format('%d.%d.%d', [HiWord(Fixed.dwFileVersionMS), LoWord(Fixed.dwFileVersionMS),
    HiWord(Fixed.dwFileVersionLS)]);
end;

function Root: string;
begin
  Result := '';
  var Folder := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  if SameText(ExtractFileName(Folder), AppFolderName) then
    Result := ExtractFilePath(Folder);
end;

function LauncherFile: string;
begin
  Result := '';
  var State := Root + UpdateFolderName + '\state.json';
  if (Root = '') or not FileExists(State) then
    Exit;
  try
    var Json := ParseJsonObject(TFile.ReadAllText(State, TEncoding.UTF8));
    if Json <> nil then
      try
        var Name := ExtractFileName(Json.S['launcher']);
        if (Name <> '') and FileExists(Root + Name) then
          Result := Root + Name;
      finally
        Json.Free;
      end;
  except
    { being written just now, or damaged }
  end;
end;

function ReadyVersion: string;
begin
  Result := if Root = '' then '' else FolderVersion(Root + UpdateFolderName + '\ready\' + AppFolderName);
end;

function StartLauncher(const AParameters: string): THandle;
begin
  Result := 0;
  var FileName := LauncherFile;
  if FileName = '' then
    Exit;
  var Startup := Default(TStartupInfo);
  Startup.cb := SizeOf(Startup);
  var Process := Default(TProcessInformation);
  var Line := '"' + FileName + '" ' + AParameters;
  UniqueString(Line);
  { in the installation's folder: a process whose folder is app keeps app from being renamed }
  if CreateProcess(PChar(FileName), PChar(Line), nil, nil, False, 0, nil, PChar(Root), Startup, Process) then
  begin
    AllowSetForegroundWindow(Process.dwProcessId);
    CloseHandle(Process.hThread);
    Result := Process.hProcess;
  end;
end;

procedure CheckForUpdate(const AAnswer: TUpdateAnswer);
begin
  var Process := StartLauncher(SwitchCheck);
  if Process = 0 then
  begin
    AAnswer(usNoLauncher, '');
    Exit;
  end;
  TThread.CreateAnonymousThread(
    procedure
    begin
      var Code: DWORD := DWORD(-1);
      WaitForSingleObject(Process, INFINITE);
      GetExitCodeProcess(Process, Code);
      CloseHandle(Process);
      TThread.Queue(nil,
        procedure
        begin
          case Code of
            CheckNothingNew: AAnswer(usLatest, '');
            CheckReady: AAnswer(usReady, ReadyVersion);
          else
            AAnswer(usFailed, '');
          end;
        end);
    end).Start;
end;

procedure UpdateAfterExit;
begin
  if GRestarting then
    Exit;
  var Process := StartLauncher(SwitchAfter + IntToStr(GetCurrentProcessId));
  if Process <> 0 then
    CloseHandle(Process);
end;

function RestartToUpdate: Boolean;
begin
  var Process := StartLauncher(SwitchRestart + IntToStr(GetCurrentProcessId));
  Result := Process <> 0;
  GRestarting := Result;
  if Result then
    CloseHandle(Process);
end;

end.
