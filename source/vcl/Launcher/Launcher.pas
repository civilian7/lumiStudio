unit Launcher;

{ A small program that keeps an application up to date from the releases of a GitHub repository or from a server of
  the publisher's own, and downloads it when there is none yet. Each application has a launcher of its own, a few lines
  around RunLauncher: docs\launcher.md.

  The application asks its launcher (Launcher.Client): to look for a newer release, to download it into update\ready,
  and to put it in place once the application has ended. It tells the user itself (Launcher.Prompt). With Silent the
  launcher does all that on its own after it has started the application, and nothing is asked. }

interface

type
  TLauncherSettings = record
    { the application's name, for the user }
    Title: string;
    { its program in the folder app: 'LumiZip.exe' }
    ExeName: string;
    { where the releases are: a GitHub repository ('owner/name'), a server, or both.
      Server is the https address of the list of releases there ('https://example.com/myapp/releases.json'), with the
      archives beside it; it needs PublicKey. With both the server is asked first and GitHub when it does not answer }
    Repository: string;
    Server: string;
    { a release's tag is this and the version. A repository of several programs has one for each: 'lumizip-v' }
    TagPrefix: string;
    { a release's asset is <AssetPrefix>-<version>.zip }
    AssetPrefix: string;
    { the publisher's Ed25519 key (launchertool keygen). With it, a release without its signature is not taken.
      A server is not asked without it }
    PublicKey: string;
    { updates without asking, for an application that knows nothing of its launcher }
    Silent: Boolean;
    { at least so many minutes between two looks at the releases. A program may be started for every file that is opened,
      and GitHub answers 60 times an hour }
    CheckMinutes: Integer;
    class operator Initialize(out ASettings: TLauncherSettings);
  end;

procedure RunLauncher(const ASettings: TLauncherSettings);

{ the launcher's own switches, only as its first parameter; anything else is the application's }
const
  { looks whether there is a newer release; the exit code is one of Check... }
  SwitchCheck = '--launcher-check';
  { the same, but not before CheckMinutes have passed: until then what is known already }
  SwitchCheckDue = '--launcher-check=due';
  { downloads the newer release into update\ready; CheckFound when it is there }
  SwitchGet = '--launcher-get';
  { --launcher-restart=<process id> [parameters]: waits for the application to end, puts ready in place and starts it }
  SwitchRestart = '--launcher-restart=';
  { --launcher-after=<process id>: the same without starting it }
  SwitchAfter = '--launcher-after=';
  { --launcher-raised=place <archive> | back | recover: the launcher itself, started with an administrator's rights for a
    folder the user cannot write to. It trusts nothing it is given: the archive is checked against the release again }
  SwitchRaised = '--launcher-raised=';
  { --launcher-info=<file>: writes the settings as JSON (publish.ps1) }
  SwitchInfo = '--launcher-info=';

  CheckNothingNew = 0;
  CheckFound = 10;
  CheckFailed = 11;
  { of SwitchRaised, with CheckFound for done }
  PlaceInUse = 12;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Json,
  System.Hash,
  System.Lang,
  Winapi.Windows,
  Winapi.ShellAPI,
  Launcher.Install,
  Launcher.Texts,
  Launcher.Progress,
  Launcher.Releases;
{$ENDREGION}

const
  { an application that ends this soon with a system error is a bad version }
  TrialTime = 10000;
  { an application may ask about unsaved work before it ends. After that it is not started again by itself }
  RestartTime = 60000;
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
    { AAsked: the user waits for it and is to know when it was not done }
    procedure PutInPlace(AAsked: Boolean);
    { asks for an administrator's rights. False: the user refused }
    function RunRaised(const AWork: string; out ACode: DWORD): Boolean;
    procedure PlaceRaised;
    function Raised(const AWork: string): Integer;
    function Source: TReleaseSource;
    function Fetch(const APackage: string): string;
    function WaitForEnd(const AProcessId: string; ATime: DWORD): Boolean;
    function StartProgram(const AParameters: string): THandle;
    function Look: TRelease;
    procedure Download(const ARelease: TRelease; const AProgress: TInstallProgress);
    function Locked(AWait: DWORD; const AWork: TFunc<Boolean>): Integer;
    function Check(AAlways: Boolean): Integer;
    function Get: Integer;
    procedure UpdateSilently;
    function GoBack: Boolean;
    procedure RunProgram(const AParameters: string);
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
  ASettings.CheckMinutes := 5;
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
    var FileName := FInstallation.UpdateFolder + 'launcher.log';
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

procedure TLauncher.PutInPlace(AAsked: Boolean);
begin
  var Mutex := Keep('place', 10000);
  if Mutex = 0 then
    Exit;
  try
    try
      if FInstallation.NeedsRights then
      begin
        { not at an ordinary start: the user would be asked again and again }
        if AAsked and (FInstallation.ReadyVersion <> '') then
          PlaceRaised;
        Exit;
      end;
      FInstallation.Recover;
      var Version := FInstallation.ReadyVersion;
      if Version <> '' then
      begin
        var Before := FInstallation.InstalledVersion;
        if FInstallation.Apply then
        begin
          Log('updated to ' + Version);
          if Before <> '' then
            FInstallation.WriteResult(urDone, Before, Version);
        end
        else
        begin
          Log(Version + ' waits: the program is in use');
          if AAsked then
            FInstallation.WriteResult(urInUse, Before, Version);
        end;
      end;
    except
      on E: Exception do
        Log('update: ' + E.Message);
    end;
  finally
    LetGo(Mutex);
  end;
end;

function TLauncher.RunRaised(const AWork: string; out ACode: DWORD): Boolean;
begin
  ACode := CheckFailed;
  var Parameters := SwitchRaised + AWork;
  var Info := Default(TShellExecuteInfo);
  Info.cbSize := SizeOf(Info);
  Info.fMask := SEE_MASK_NOCLOSEPROCESS or SEE_MASK_NOASYNC or SEE_MASK_FLAG_NO_UI;
  Info.lpVerb := {$IFDEF LAUNCHER_TEST}'open'{$ELSE}'runas'{$ENDIF};
  Info.lpFile := PChar(ParamStr(0));
  Info.lpParameters := PChar(Parameters);
  Info.lpDirectory := PChar(FRoot);
  Info.nShow := SW_SHOWNORMAL;
  if not ShellExecuteEx(@Info) then
    Exit(GetLastError <> ERROR_CANCELLED);
  Result := True;
  if Info.hProcess = 0 then
    Exit;
  WaitForSingleObject(Info.hProcess, INFINITE);
  GetExitCodeProcess(Info.hProcess, ACode);
  CloseHandle(Info.hProcess);
end;

procedure TLauncher.PlaceRaised;
begin
  var Before := FInstallation.InstalledVersion;
  var Version := FInstallation.ReadyVersion;
  { refused: it stays ready, and the application offers it again when the user asks for updates }
  if not RunRaised('place "' + FInstallation.PackageFile + '"', var Code) then
    Exit;
  if (Code = CheckFound) and (FInstallation.InstalledVersion <> Before) then
  begin
    Version := FInstallation.InstalledVersion;
    FInstallation.Placed;
    Log('updated to ' + Version);
    if Before <> '' then
      FInstallation.WriteResult(urDone, Before, Version);
  end
  else if Code = PlaceInUse then
  begin
    Log(Version + ' waits: the program is in use');
    FInstallation.WriteResult(urInUse, Before, Version);
  end
  else
  begin
    Log(Version + ' could not be put in place');
    FInstallation.Discard;
    FInstallation.WriteResult(urNotApplied, Before, Version);
  end;
end;

function TLauncher.Source: TReleaseSource;
begin
  Result.Repository := FSettings.Repository;
  Result.TagPrefix := FSettings.TagPrefix;
  Result.AssetPrefix := FSettings.AssetPrefix;
  Result.Server := FSettings.Server;
  Result.PublicKey := FSettings.PublicKey;
end;

{ the newest release into ready, from APackage when that is its archive; the version, '' for nothing newer }
function TLauncher.Fetch(const APackage: string): string;
begin
  var Release := NewestRelease(Source);
  if not FInstallation.IsNewer(Release) then
    Exit('');
  { a copy where only an administrator can write: what is checked cannot be changed after that }
  var FileName := FInstallation.DownloadFile;
  try
    var Checked := False;
    if (APackage <> '') and CopyFile(PChar(APackage), PChar(FileName), False) then
      try
        CheckAsset(Release, FileName, FSettings.PublicKey);
        Checked := True;
      except
        { a release came out since, or it is another file }
        on ERelease do;
      end;
    if not Checked then
      DownloadRelease(Release, FileName, FSettings.PublicKey, nil);
    FInstallation.Prepare(FileName, Release.Version);
    Result := Release.Version;
  finally
    System.SysUtils.DeleteFile(FileName);
  end;
end;

function TLauncher.Raised(const AWork: string): Integer;
begin
  Result := CheckFailed;
  { the rights were not enough }
  if FInstallation.NeedsRights or not ForceDirectories(FInstallation.UpdateFolder) then
    Exit;
  var Mutex := Keep('raised', 10000);
  if Mutex = 0 then
    Exit;
  try
    try
      FInstallation.Recover;
      if AWork = 'recover' then
        Result := if FInstallation.Installed then CheckFound else CheckFailed
      else if AWork = 'back' then
        Result := if FInstallation.GoBack then CheckFound else CheckFailed
      else if (AWork = 'place') and (Fetch(ParamStr(2)) <> '') then
        Result := if FInstallation.Apply then CheckFound else PlaceInUse;
      if Result = PlaceInUse then
        FInstallation.Discard;
    except
      on E: Exception do
        Log('update: ' + E.Message);
    end;
  finally
    LetGo(Mutex);
  end;
end;

function TLauncher.WaitForEnd(const AProcessId: string; ATime: DWORD): Boolean;
begin
  var Running := OpenProcess(SYNCHRONIZE, False, StrToIntDef(AProcessId, 0));
  if Running = 0 then
    Exit(True);
  Result := WaitForSingleObject(Running, ATime) = WAIT_OBJECT_0;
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

{ the newest release; not Found when there is nothing newer than what is installed }
function TLauncher.Look: TRelease;
begin
  Result := NewestRelease(Source);
  FInstallation.CheckDone;
  FInstallation.WriteNewest(Result);
  if not FInstallation.IsNewer(Result) then
    Result := Default(TRelease);
end;

procedure TLauncher.Download(const ARelease: TRelease; const AProgress: TInstallProgress);
begin
  if ARelease.Version = FInstallation.ReadyVersion then
    Exit;
  var FileName := FInstallation.DownloadFile;
  try
    DownloadRelease(ARelease, FileName, FSettings.PublicKey,
      function(AReceived, ATotal: Int64): Boolean
      begin
        Result := not Assigned(AProgress) or AProgress(AReceived, ATotal);
      end);
    var Mutex := Keep('place', 10000);
    if Mutex = 0 then
      raise EInstall.Create('another launcher is at work');
    try
      FInstallation.Prepare(FileName, ARelease.Version);
      if FInstallation.NeedsRights then
        FInstallation.KeepPackage;
    finally
      LetGo(Mutex);
    end;
    Log(ARelease.Version + ' is ready');
  finally
    System.SysUtils.DeleteFile(FileName);
  end;
end;

{ one look or download at a time for an installation. The answer is an exit code: AWork's True is CheckFound }
function TLauncher.Locked(AWait: DWORD; const AWork: TFunc<Boolean>): Integer;
begin
  Result := CheckFailed;
  if not ForceDirectories(FInstallation.UpdateFolder) then
    Exit;
  var Mutex := Keep('check', AWait);
  if Mutex = 0 then
    Exit;
  try
    try
      FInstallation.NameLauncher;
      Result := if AWork() then CheckFound else CheckNothingNew;
    except
      on E: Exception do
      begin
        { offline, GitHub's limit of requests, or settings nothing can be taken with: not at every start again }
        FInstallation.CheckDone;
        Log('check: ' + E.Message);
      end;
    end;
  finally
    LetGo(Mutex);
  end;
end;

function TLauncher.Check(AAlways: Boolean): Integer;
begin
  Result := Locked(5000,
    function: Boolean
    begin
      Result := if AAlways or FInstallation.CheckDue(FSettings.CheckMinutes) then Look.Found
        else FInstallation.IsNewer(FInstallation.ReadNewest);
    end);
end;

function TLauncher.Get: Integer;
begin
  Result := Locked(30000,
    function: Boolean
    begin
      var Release := Look;
      Result := Release.Found;
      if Result then
        Download(Release, nil);
    end);
end;

procedure TLauncher.UpdateSilently;
begin
  { nobody is asked, so nobody would give the rights }
  if FInstallation.NeedsRights then
    Exit;
  Locked(0,
    function: Boolean
    begin
      Result := False;
      if not FInstallation.CheckDue(FSettings.CheckMinutes) then
        Exit;
      var Release := Look;
      if Release.Found then
        Download(Release, nil);
    end);
end;

function TLauncher.FirstInstall: Boolean;
begin
  Result := False;
  if FInstallation.NeedsRights then
  begin
    { an update that was cut off is finished or undone }
    if RunRaised('recover', var Code) and FInstallation.Installed then
      Exit(True);
    ShowProblem(FSettings.Title, SRes(@SLauncherFolderReadOnly), FRoot);
    Exit;
  end;
  ForceDirectories(FInstallation.UpdateFolder);
  var Mutex := Keep('check', 0);
  if Mutex = 0 then
    Exit;
  try
    var Problem := '';
    var Stopped := not InstallInView(FSettings.Title,
      procedure(const AProgress: TInstallProgress)
      begin
        var Release := Look;
        if not Release.Found then
          raise EInstall.Create('no release in ' +
            (if FSettings.Server <> '' then FSettings.Server else FSettings.Repository));
        Download(Release, AProgress);
      end, Problem);
    if Stopped then
      Exit;
    if Problem = '' then
      PutInPlace(False);
    Result := FInstallation.Installed;
    if not Result then
    begin
      Log('install: ' + Problem);
      ShowProblem(FSettings.Title, SRes(@SLauncherInstallFailed), Problem);
    end;
  finally
    LetGo(Mutex);
  end;
end;

procedure TLauncher.WriteInfo(const AFileName: string);
begin
  var Info := JsonObjectOf(['title', FSettings.Title, 'exeName', FSettings.ExeName, 'repository', FSettings.Repository,
    'server', FSettings.Server, 'tagPrefix', FSettings.TagPrefix, 'assetPrefix', FSettings.AssetPrefix,
    'publicKey', FSettings.PublicKey, 'problem', Source.Problem]);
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
    WriteInfo(First.Substring(Length(SwitchInfo)))
  else if (First = SwitchCheck) or (First = SwitchCheckDue) then
    ExitCode := Check(First = SwitchCheck)
  else if First = SwitchGet then
    ExitCode := Get
  else if First.StartsWith(SwitchRaised) then
    ExitCode := Raised(First.Substring(Length(SwitchRaised)))
  else if First.StartsWith(SwitchAfter) then
  begin
    WaitForEnd(First.Substring(Length(SwitchAfter)), INFINITE);
    PutInPlace(True);
    if FSettings.Silent then
      UpdateSilently;
  end
  else if First.StartsWith(SwitchRestart) then
  begin
    var Id := First.Substring(Length(SwitchRestart));
    var Ended := WaitForEnd(Id, RestartTime);
    if not Ended then
      WaitForEnd(Id, INFINITE);
    PutInPlace(True);
    if Ended then
      RunProgram(OwnParameters.Substring(Length(First)).TrimLeft);
  end
  else
  begin
    PutInPlace(False);
    RunProgram(OwnParameters);
  end;
end;

function TLauncher.GoBack: Boolean;
begin
  if not FInstallation.NeedsRights then
    Exit(FInstallation.GoBack);
  FInstallation.Skip(FInstallation.InstalledVersion);
  Result := RunRaised('back', var Code) and (Code = CheckFound);
end;

procedure TLauncher.RunProgram(const AParameters: string);
begin
  if not FInstallation.Installed and not FirstInstall then
  begin
    ExitCode := 1;
    Exit;
  end;
  var Process := StartProgram(AParameters);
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
      var Bad := FInstallation.InstalledVersion;
      if (Mutex <> 0) and GoBack then
      begin
        Log('back to ' + FInstallation.InstalledVersion);
        FInstallation.WriteResult(urFailed, FInstallation.InstalledVersion, Bad);
        if Process <> 0 then
          CloseHandle(Process);
        Process := StartProgram(AParameters);
      end;
      LetGo(Mutex);
    end
    else
      FInstallation.TrialPassed;
  end;
  if Process = 0 then
  begin
    ShowProblem(FSettings.Title, SRes(@SLauncherStartFailed), FInstallation.ProgramFile);
    ExitCode := 1;
    Exit;
  end;
  CloseHandle(Process);
  if FSettings.Silent then
    UpdateSilently;
end;

procedure RunLauncher(const ASettings: TLauncherSettings);
begin
  { the launcher does not know the application's language: Windows' }
  ChangeLanguage(ResolveLanguage(''));
  var Launcher := TLauncher.Create(ASettings);
  try
    try
      Launcher.Run;
    except
      on E: Exception do
      begin
        Launcher.Log(string(E.ClassName) + ': ' + E.Message);
        ExitCode := 1;
      end;
    end;
  finally
    Launcher.Free;
  end;
end;

end.
