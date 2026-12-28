unit Launcher.Client;

{ For the application: asks its launcher. Without one LauncherFile is '' and the rest does nothing. The windows for the
  user are in Launcher.Prompt. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  Launcher.Releases,
  Launcher.Install;
{$ENDREGION}

type
  TUpdateState = (
    { a build in the IDE, a copy of the program alone }
    usNoLauncher,
    usLatest,
    usAvailable,
    { newer, but the user does not want to hear of it (SkipVersion) }
    usSkipped,
    usFailed);
  TUpdateAnswer = reference to procedure(AState: TUpdateState; const ARelease: TRelease);

  { launcher --launcher-get at work: the newest release goes into update\ready }
  TUpdateDownload = class
  private
    FProcess: THandle;
    FSize: Int64;
  public
    constructor Create;
    destructor Destroy; override;
    { of the download; 100 while it is checked and unpacked }
    function Percent: Integer;
    { AReady: it can be put in place }
    function Ended(out AReady: Boolean): Boolean;
    procedure Stop;
  end;

{ the version in this program's own file (the project's versionInfo), '' none }
function OwnVersion: string;
{ the launcher of this installation, '' none }
function LauncherFile: string;
{ the version that waits to be put in place, '' none }
function ReadyVersion: string;
{ looks at the releases in a thread; the answer comes in the main thread. ADue: only when the launcher's CheckMinutes
  have passed since the last look, otherwise what is known from it }
procedure CheckForUpdate(ADue: Boolean; const AAnswer: TUpdateAnswer);
{ '' takes it back }
procedure SkipVersion(const AVersion: string);
{ the launcher waits for this program to end, puts the ready version in place and starts it with AParameters. The
  program is to be closed then. False: no launcher }
function RestartToUpdate(const AParameters: string = ''): Boolean;
{ the ready version is put in place when this program has ended }
procedure UpdateAfterExit;
{ the ready version is not wanted after all }
procedure DiscardReady;
{ the other programs that run from this installation's app\, one name for each process: a second window of this program
  too. While there is one no version can be put in place. Another user's are not seen }
function OthersRunning: TArray<string>;
{ what became of an update since the last call }
function TakeUpdateResult(out AFrom, ATo: string): TUpdateResult;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  System.Json,
  Winapi.TlHelp32;
{$ENDREGION}

const
  { Launcher's switches and exit codes, without the launcher in the application }
  SwitchCheck = '--launcher-check';
  SwitchCheckDue = '--launcher-check=due';
  SwitchGet = '--launcher-get';
  SwitchRestart = '--launcher-restart=';
  SwitchAfter = '--launcher-after=';
  CheckNothingNew = 0;
  CheckFound = 10;
  SkippedFileName = 'skipped.txt';

var
  { a launcher waits for this program to end already }
  GWaiting: Boolean;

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

{ the installation's folder; '' when this program is not in one }
function Root: string;
begin
  Result := '';
  var Folder := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  if SameText(ExtractFileName(Folder), AppFolderName) and (FolderVersion(Folder) <> '') then
    Result := ExtractFilePath(Folder);
end;

function LauncherFile: string;
begin
  Result := '';
  if Root = '' then
    Exit;
  var State := UpdateFolderOf(Root) + 'state.json';
  if FileExists(State) then
    try
      var Json := ParseJsonObject(TFile.ReadAllText(State, TEncoding.UTF8));
      if Json <> nil then
        try
          var Name := ExtractFileName(Json.S['launcher']);
          if (Name <> '') and FileExists(Root + Name) then
            Exit(Root + Name);
        finally
          Json.Free;
        end;
    except
      { being written just now, or damaged }
    end;
  { it has not been asked yet. It has the program's name, or another and is the only one beside app; an installer adds
    its uninstaller }
  if FileExists(Root + ExtractFileName(ParamStr(0))) then
    Exit(Root + ExtractFileName(ParamStr(0)));
  for var FileName in TDirectory.GetFiles(Root, '*.exe') do
    if not ExtractFileName(FileName).ToLower.StartsWith('unins') then
    begin
      if Result <> '' then
        Exit('');
      Result := FileName;
    end;
end;

{ nil without a launcher }
function Installation: TInstallation;
begin
  var FileName := LauncherFile;
  Result := if FileName = '' then nil else TInstallation.Create(FileName, ExtractFileName(ParamStr(0)));
end;

function ReadyVersion: string;
begin
  Result := if Root = '' then '' else FolderVersion(UpdateFolderOf(Root) + 'ready\' + AppFolderName);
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

function SkippedVersion: string;
begin
  Result := '';
  var FileName := UpdateFolderOf(Root) + SkippedFileName;
  if FileExists(FileName) then
    try
      Result := TFile.ReadAllText(FileName, TEncoding.UTF8).Trim;
    except
      { told once more then }
    end;
end;

procedure SkipVersion(const AVersion: string);
begin
  if Root <> '' then
    TFile.WriteAllText(UpdateFolderOf(Root) + SkippedFileName, AVersion, TEncoding.UTF8);
end;

procedure CheckForUpdate(ADue: Boolean; const AAnswer: TUpdateAnswer);
begin
  var Process := StartLauncher(if ADue then SwitchCheckDue else SwitchCheck);
  if Process = 0 then
  begin
    AAnswer(usNoLauncher, Default(TRelease));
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
          var Release := Default(TRelease);
          var State := if Code = CheckNothingNew then usLatest else usFailed;
          var Folder := Installation;
          if (Code = CheckFound) and (Folder <> nil) then
          begin
            Release := Folder.ReadNewest;
            if Release.Found then
              State := if Release.Version = SkippedVersion then usSkipped else usAvailable;
          end;
          Folder.Free;
          AAnswer(State, Release);
        end);
    end).Start;
end;

procedure StartWaiting(const AParameters: string);
begin
  var Process := StartLauncher(AParameters);
  if Process = 0 then
    Exit;
  CloseHandle(Process);
  GWaiting := True;
end;

function RestartToUpdate(const AParameters: string): Boolean;
begin
  { one that waits already (UpdateAfterExit) does no harm: only one of them finds the ready version }
  GWaiting := False;
  StartWaiting((SwitchRestart + IntToStr(GetCurrentProcessId) + ' ' + AParameters).Trim);
  Result := GWaiting;
end;

procedure UpdateAfterExit;
begin
  if not GWaiting then
    StartWaiting(SwitchAfter + IntToStr(GetCurrentProcessId));
end;

procedure DiscardReady;
begin
  var Folder := Installation;
  if Folder <> nil then
    Folder.Discard;
  Folder.Free;
end;

{ '' for a process that this user may not ask }
function ProcessFile(AProcessId: DWORD): string;
begin
  Result := '';
  var Process := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, AProcessId);
  if Process = 0 then
    Exit;
  var Name: array[0..32767] of Char;
  var Size: DWORD := Length(Name);
  if QueryFullProcessImageName(Process, 0, Name, Size) then
    SetString(Result, PChar(@Name[0]), Size);
  CloseHandle(Process);
end;

function OthersRunning: TArray<string>;
begin
  Result := nil;
  if Root = '' then
    Exit;
  { this program's own path as Windows gives the others': ParamStr(0) may be a short name }
  var Folder := ExtractFilePath(ProcessFile(GetCurrentProcessId));
  var Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if (Folder = '') or (Snapshot = INVALID_HANDLE_VALUE) then
    Exit;
  var Entry := Default(TProcessEntry32);
  Entry.dwSize := SizeOf(Entry);
  var Found := Process32First(Snapshot, Entry);
  while Found do
  begin
    if Entry.th32ProcessID <> GetCurrentProcessId then
    begin
      var FileName := ProcessFile(Entry.th32ProcessID);
      if FileName.StartsWith(Folder, True) then
        Result := Result + [ExtractFileName(FileName)];
    end;
    Found := Process32Next(Snapshot, Entry);
  end;
  CloseHandle(Snapshot);
end;

function TakeUpdateResult(out AFrom, ATo: string): TUpdateResult;
begin
  AFrom := '';
  ATo := '';
  var Folder := Installation;
  Result := if Folder = nil then urNone else Folder.TakeResult(AFrom, ATo);
  Folder.Free;
end;

{ ---- TUpdateDownload ---- }

constructor TUpdateDownload.Create;
begin
  inherited;
  FProcess := StartLauncher(SwitchGet);
end;

destructor TUpdateDownload.Destroy;
begin
  if FProcess <> 0 then
    CloseHandle(FProcess);
  inherited;
end;

{ from the file itself. Its folder would only know the size after the launcher has closed it }
function TUpdateDownload.Percent: Integer;
begin
  Result := 0;
  var Handle := CreateFile(PChar(UpdateFolderOf(Root) + 'download.zip'), FILE_READ_ATTRIBUTES,
    FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE, nil, OPEN_EXISTING, 0, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  if FSize = 0 then
  begin
    var Folder := Installation;
    if Folder <> nil then
      FSize := Folder.ReadNewest.AssetSize;
    Folder.Free;
  end;
  var Received: Int64 := 0;
  if GetFileSizeEx(Handle, Received) and (FSize > 0) then
    Result := if Received >= FSize then 100 else Integer(Received * 100 div FSize);
  CloseHandle(Handle);
end;

function TUpdateDownload.Ended(out AReady: Boolean): Boolean;
begin
  AReady := False;
  if FProcess = 0 then
    Exit(True);
  Result := WaitForSingleObject(FProcess, 0) = WAIT_OBJECT_0;
  var Code: DWORD := 0;
  if Result and GetExitCodeProcess(FProcess, Code) then
    AReady := (Code = CheckFound) and (ReadyVersion <> '');
end;

{ whatever it leaves half done is not seen: ready appears by one renaming, and the next download begins anew }
procedure TUpdateDownload.Stop;
begin
  if (FProcess = 0) or not TerminateProcess(FProcess, 1) then
    Exit;
  WaitForSingleObject(FProcess, 5000);
  System.SysUtils.DeleteFile(UpdateFolderOf(Root) + 'download.zip');
end;

end.
