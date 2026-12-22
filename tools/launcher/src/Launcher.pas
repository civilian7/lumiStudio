unit Launcher;

{ A small program that starts an application and keeps it up to date from the releases of a GitHub repository. Each
  application has a launcher of its own, a few lines around RunLauncher: docs\launcher.md.

  The application is started first, with the launcher's own parameters. Then the releases are looked at, and a newer
  one is downloaded and put aside; the next start puts it in place. Nothing is asked and an error is only written to
  update\launcher.log - except when there is no application yet: then it is downloaded in view. }

interface

type
  TLauncherSettings = record
    { the application's name, for the user }
    Title: string;
    { its program in the folder app: 'LumiZip.exe' }
    ExeName: string;
    { 'owner/name' }
    Repository: string;
    { a release's tag is this and the version. A repository of several programs has one for each: 'lumizip-v' }
    TagPrefix: string;
    { a release's asset is <AssetPrefix>-<version>.zip }
    AssetPrefix: string;
    { the publisher's Ed25519 key (launchertool keygen). With it, a release without its signature is not taken }
    PublicKey: string;
    { hours between two looks at the releases }
    CheckHours: Integer;
    class operator Initialize(out ASettings: TLauncherSettings);
  end;

procedure RunLauncher(const ASettings: TLauncherSettings);

{ the launcher's own switches, only as its first parameter; anything else is the application's }
const
  { looks now, whatever CheckHours says; the exit code is one of Check... }
  SwitchCheck = '--launcher-check';
  { --launcher-restart=<process id>: waits for the application to end, updates and starts it }
  SwitchRestart = '--launcher-restart=';
  { --launcher-after=<process id>: waits for the application to end and updates, without starting it }
  SwitchAfter = '--launcher-after=';
  { --launcher-info=<file>: writes the settings as JSON (publish.ps1) }
  SwitchInfo = '--launcher-info=';

  CheckNothingNew = 0;
  CheckReady = 10;
  CheckFailed = 11;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Json,
  System.Hash,
  Winapi.Windows,
  Launcher.Install,
  Launcher.Progress,
  Launcher.Releases;
{$ENDREGION}

const
  { an application that ends this soon with a system error is a bad version }
  TrialTime = 10000;
  LogLimit = 64 * 1024;

type
  TLauncher = class
  private
    FSettings: TLauncherSettings;
    FInstallation: TInstallation;
    FRoot: string;
    function Keep(const AName: string; AWait: DWORD): THandle;
    procedure LetGo(AMutex: THandle);
    procedure Log(const AText: string);
    procedure PutInPlace;
    procedure WaitForEnd(const AProcessId: string);
    function StartProgram(const AParameters: string): THandle;
    function Update(const AProgress: TInstallProgress): Boolean;
    function UpdateLocked(AAlways: Boolean): Integer;
    function FirstInstall: Boolean;
    procedure WriteInfo(const AFileName: string);
  public
    constructor Create(const ASettings: TLauncherSettings);
    destructor Destroy; override;
    procedure Run;
  end;

class operator TLauncherSettings.Initialize(out ASettings: TLauncherSettings);
begin
  ASettings.TagPrefix := 'v';
  ASettings.CheckHours := 6;
end;

{ the command line after the program's name, as it was typed: quotes are kept }
function OwnParameters: string;
begin
  var Line := string(GetCommandLine);
  var At := 1;
  var Quoted := False;
  while (At <= Length(Line)) and (Quoted or not CharInSet(Line[At], [' ', #9])) do
  begin
    if Line[At] = '"' then
      Quoted := not Quoted;
    Inc(At);
  end;
  Result := Copy(Line, At, MaxInt).TrimLeft;
end;

constructor TLauncher.Create(const ASettings: TLauncherSettings);
begin
  inherited Create;
  FSettings := ASettings;
  FRoot := ExtractFilePath(ParamStr(0));
  FInstallation := TInstallation.Create(ParamStr(0), ASettings.ExeName);
end;

destructor TLauncher.Destroy;
begin
  FInstallation.Free;
  inherited;
end;

procedure TLauncher.Log(const AText: string);
begin
  try
    var FileName := FRoot + UpdateFolderName + '\launcher.log';
    var Before := '';
    if FileExists(FileName) and (TFile.GetSize(FileName) < LogLimit) then
      Before := TFile.ReadAllText(FileName, TEncoding.UTF8);
    TFile.WriteAllText(FileName, Before + FormatDateTime('yyyy-mm-dd hh:nn:ss ', Now) + AText + sLineBreak,
      TEncoding.UTF8);
  except
    { a log that cannot be written stops nothing }
  end;
end;

{ a mutex of this installation; 0 when another launcher keeps it }
function TLauncher.Keep(const AName: string; AWait: DWORD): THandle;
begin
  var Name := 'Local\lumi-launcher-' + AName + '-' + THashSHA2.GetHashString(FRoot.ToLower).Substring(0, 32);
  Result := CreateMutex(nil, False, PChar(Name));
  if (Result <> 0) and not (WaitForSingleObject(Result, AWait) in [WAIT_OBJECT_0, WAIT_ABANDONED]) then
  begin
    CloseHandle(Result);
    Result := 0;
  end;
end;

procedure TLauncher.LetGo(AMutex: THandle);
begin
  if AMutex = 0 then
    Exit;
  ReleaseMutex(AMutex);
  CloseHandle(AMutex);
end;

procedure TLauncher.PutInPlace;
begin
  var Mutex := Keep('place', 10000);
  if Mutex = 0 then
    Exit;
  try
    try
      FInstallation.Recover;
      var Version := FInstallation.ReadyVersion;
      if Version <> '' then
      begin
        Log(if FInstallation.Apply then 'updated to ' + Version else Version + ' waits: the program is in use');
      end;
    except
      on E: Exception do
        Log('update: ' + E.Message);
    end;
  finally
    LetGo(Mutex);
  end;
end;

procedure TLauncher.WaitForEnd(const AProcessId: string);
begin
  var Running := OpenProcess(SYNCHRONIZE, False, StrToIntDef(AProcessId, 0));
  if Running = 0 then
    Exit;
  WaitForSingleObject(Running, 30000);
  CloseHandle(Running);
end;

function TLauncher.StartProgram(const AParameters: string): THandle;
begin
  var Startup := Default(TStartupInfo);
  Startup.cb := SizeOf(Startup);
  GetStartupInfo(Startup);
  var Process := Default(TProcessInformation);
  var Line := '"' + FInstallation.ProgramFile + '" ' + AParameters;
  UniqueString(Line);
  if not CreateProcess(PChar(FInstallation.ProgramFile), PChar(Line), nil, nil, False, 0, nil, nil, Startup, Process) then
    Exit(0);
  { the window of the application may come to the front, as the launcher's own could }
  AllowSetForegroundWindow(Process.dwProcessId);
  CloseHandle(Process.hThread);
  Result := Process.hProcess;
end;

{ True when a newer version was put aside }
function TLauncher.Update(const AProgress: TInstallProgress): Boolean;
begin
  Result := False;
  var Release := NewestRelease(FSettings.Repository, FSettings.TagPrefix, FSettings.AssetPrefix);
  FInstallation.CheckDone;
  if not Release.Found then
    Exit;
  var Newest, Present: TReleaseVersion;
  TReleaseVersion.TryParse(Release.Version, Newest);
  { never back to an older one, whatever the repository says }
  for var Version in [FInstallation.InstalledVersion, FInstallation.ReadyVersion] do
    if TReleaseVersion.TryParse(Version, Present) and (Newest.CompareTo(Present) <= 0) then
      Exit(False);
  if Release.Version = FInstallation.SkippedVersion then
    Exit;

  var FileName := FInstallation.DownloadFile;
  try
    DownloadRelease(Release, FileName, FSettings.PublicKey,
      function(AReceived, ATotal: Int64): Boolean
      begin
        Result := not Assigned(AProgress) or AProgress(AReceived, ATotal);
      end);
    var Mutex := Keep('place', 10000);
    if Mutex = 0 then
      Exit;
    try
      FInstallation.Prepare(FileName, Release.Version);
    finally
      LetGo(Mutex);
    end;
    Log(Release.Version + ' is ready');
    Result := True;
  finally
    System.SysUtils.DeleteFile(FileName);
  end;
end;

{ one look at a time for an installation }
function TLauncher.UpdateLocked(AAlways: Boolean): Integer;
begin
  Result := CheckFailed;
  if not FInstallation.Writable then
    Exit;
  var Mutex := Keep('check', 0);
  if Mutex = 0 then
    Exit;
  try
    try
      FInstallation.NameLauncher;
      if AAlways or FInstallation.CheckDue(FSettings.CheckHours) then
        Update(nil);
      Result := if FInstallation.ReadyVersion <> '' then CheckReady else CheckNothingNew;
    except
      on E: Exception do
      begin
        { offline, or GitHub's limit of requests: not at every start again }
        FInstallation.CheckDone;
        Log('check: ' + E.Message);
      end;
    end;
  finally
    LetGo(Mutex);
  end;
end;

function TLauncher.FirstInstall: Boolean;
begin
  Result := False;
  if not FInstallation.Writable then
  begin
    ShowProblem(FSettings.Title, '이 폴더에 설치할 수 없습니다.', FRoot);
    Exit;
  end;
  var Mutex := Keep('check', 0);
  if Mutex = 0 then
    Exit;
  try
    var Problem := '';
    var Found := False;
    var Stopped := not InstallInView(FSettings.Title,
      procedure(const AProgress: TInstallProgress)
      begin
        Found := Update(AProgress) or (FInstallation.ReadyVersion <> '');
      end, Problem);
    if Stopped then
      Exit;
    if Problem = '' then
    begin
      if Found then
        PutInPlace
      else
        Problem := 'no release in ' + FSettings.Repository;
    end;
    Result := FInstallation.Installed;
    if not Result then
    begin
      Log('install: ' + Problem);
      ShowProblem(FSettings.Title, '설치하지 못했습니다.', Problem);
    end;
  finally
    LetGo(Mutex);
  end;
end;

procedure TLauncher.WriteInfo(const AFileName: string);
begin
  var Info := JsonObjectOf(['title', FSettings.Title, 'exeName', FSettings.ExeName, 'repository', FSettings.Repository,
    'tagPrefix', FSettings.TagPrefix, 'assetPrefix', FSettings.AssetPrefix, 'publicKey', FSettings.PublicKey]);
  try
    TFile.WriteAllText(AFileName, Info.ToJson, TEncoding.UTF8);
  finally
    Info.Free;
  end;
end;

procedure TLauncher.Run;
begin
  var First := ParamStr(1);
  if First.StartsWith(SwitchInfo) then
  begin
    WriteInfo(First.Substring(Length(SwitchInfo)));
    Exit;
  end;
  if First = SwitchCheck then
  begin
    ExitCode := UpdateLocked(True);
    Exit;
  end;
  if First.StartsWith(SwitchAfter) then
  begin
    WaitForEnd(First.Substring(Length(SwitchAfter)));
    PutInPlace;
    if UpdateLocked(False) = CheckReady then
      PutInPlace;
    Exit;
  end;
  var Parameters := OwnParameters;
  if First.StartsWith(SwitchRestart) then
  begin
    Parameters := '';
    WaitForEnd(First.Substring(Length(SwitchRestart)));
  end;

  PutInPlace;
  if not FInstallation.Installed and not FirstInstall then
  begin
    ExitCode := 1;
    Exit;
  end;
  var Process := StartProgram(Parameters);
  if FInstallation.OnTrial then
  begin
    var Code: DWORD := STILL_ACTIVE;
    if (Process <> 0) and (WaitForSingleObject(Process, TrialTime) = WAIT_OBJECT_0) then
      GetExitCodeProcess(Process, Code);
    { an NTSTATUS error: a crash, a missing DLL. The application's own exit codes say nothing about it }
    if (Process = 0) or (Code >= $C0000000) then
    begin
      Log(Format('the new version does not run (%x)', [Code]));
      var Mutex := Keep('place', 10000);
      if (Mutex <> 0) and FInstallation.GoBack then
      begin
        Log('back to ' + FInstallation.InstalledVersion);
        if Process <> 0 then
          CloseHandle(Process);
        Process := StartProgram(Parameters);
      end;
      LetGo(Mutex);
    end
    else
      FInstallation.TrialPassed;
  end;
  if Process = 0 then
  begin
    ShowProblem(FSettings.Title, '프로그램을 시작하지 못했습니다.', FInstallation.ProgramFile);
    ExitCode := 1;
    Exit;
  end;
  CloseHandle(Process);
  UpdateLocked(False);
end;

procedure RunLauncher(const ASettings: TLauncherSettings);
begin
  var Launcher := TLauncher.Create(ASettings);
  try
    Launcher.Run;
  finally
    Launcher.Free;
  end;
end;

end.
