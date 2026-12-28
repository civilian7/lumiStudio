unit Launcher.Install;

{ The folder a program is installed in, and the change from one version to the next:

    Name.exe            the launcher
    app\                the program, with release.json (its version)
    update\ready\       a downloaded version, whole: it is put in place at the next start
    update\old\         the version before, kept to go back to
    update\state.json   the last check, a version not to take again
    update\newest.json  the newest release, for the user (TNewestRelease)
    update\result.json  what became of the last update, until the application has told the user

  A version is put in place by renaming folders, and what a stop half way leaves is finished or undone at the next start
  (Recover). A folder only an administrator may write to (Program Files) has update\ for the renaming alone: the rest is
  in each user's %LOCALAPPDATA%\lumi-launcher, and the launcher asks for the rights when it changes the version.

  Windows renames the folder of a running program too, which would then load the new version's files: InUse
  is asked first. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Launcher.Releases;
{$ENDREGION}

type
  EInstall = class(Exception);

  { urInUse: a program of the folder was running. urFailed: the new version did not run. urNotApplied: anything else }
  TUpdateResult = (urNone, urDone, urInUse, urFailed, urNotApplied);

  TInstallation = class
  private
    FRoot: string;
    FExeName: string;
    FLauncherName: string;
    FUpdateFolder: string;
    function StateFile: string;
    { where versions are renamed: always beside app }
    function PlaceFolder: string;
    function ReadyFolder: string;
    function OldFolder: string;
    function ReadState(const AName: string): string;
    procedure WriteState(const AName, AValue: string);
    procedure ReplaceLauncher;
  public
    { ALauncher: the launcher's full path; its folder is the installation's }
    constructor Create(const ALauncher, AExeName: string);
    function ProgramFile: string;
    function Installed: Boolean;
    { '' when there is none }
    function InstalledVersion: string;
    function ReadyVersion: string;
    function DownloadFile: string;
    { this user cannot write to the installation: the version is changed by a launcher with an administrator's rights }
    function NeedsRights: Boolean;
    { the downloaded archive in ready, for that launcher; '' none }
    function PackageFile: string;
    procedure KeepPackage;
    { ready was put in place by it }
    procedure Placed;
    { AVersion did not run: it is not taken again }
    procedure Skip(const AVersion: string);
    { where downloads and notes are }
    property UpdateFolder: string read FUpdateFolder;

    procedure Recover;
    { unpacks a downloaded release of AVersion into ready }
    procedure Prepare(const AZipFile, AVersion: string);
    { puts ready in place; False when it could not (the program is running) }
    function Apply: Boolean;
    { back to the version before; the present one is not taken again }
    function GoBack: Boolean;
    { ready is not wanted after all }
    procedure Discard;

    { the newest release, kept for the application; Version '' when there is none }
    procedure WriteNewest(const ARelease: TRelease);
    function ReadNewest: TRelease;
    { ARelease is newer than what is installed, and is not one that did not run }
    function IsNewer(const ARelease: TRelease): Boolean;
    procedure WriteResult(AResult: TUpdateResult; const AFrom, ATo: string);
    { and forgets it }
    function TakeResult(out AFrom, ATo: string): TUpdateResult;

    { the present version was put in place and has not yet been seen to run }
    function OnTrial: Boolean;
    procedure TrialPassed;
    function SkippedVersion: string;
    function CheckDue(AMinutes: Integer): Boolean;
    procedure CheckDone;
    { for Launcher.Client }
    procedure NameLauncher;
  end;

const
  AppFolderName = 'app';
  UpdateFolderName = 'update';
  ReleaseFileName = 'release.json';
  NewestFileName = 'newest.json';
  ResultFileName = 'result.json';

{ the version in a folder's release.json, '' none }
function FolderVersion(const AFolder: string): string;
{ of the installation in ARoot, for this user; both end with '\' }
function UpdateFolderOf(const ARoot: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.DateUtils,
  System.Hash,
  System.IOUtils,
  System.Json,
  System.Zip,
  Winapi.Windows;
{$ENDREGION}

function FolderVersion(const AFolder: string): string;
begin
  Result := '';
  var FileName := TPath.Combine(AFolder, ReleaseFileName);
  if not FileExists(FileName) then
    Exit;
  try
    var Release := ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
    if Release <> nil then
      try
        Result := Release.S['version'];
      finally
        Release.Free;
      end;
  except
    { an unreadable file: as if there were none }
  end;
end;

var
  { of UpdateFolderOf: the answer does not change while a program runs }
  GRoot, GUpdateFolder: string;

function CanWrite(const ARoot: string): Boolean;
begin
  {$IFDEF LAUNCHER_TEST}
  if (GetEnvironmentVariable('LAUNCHER_TEST_READONLY') <> '') and not ParamStr(1).StartsWith('--launcher-raised=') then
    Exit(False);
  {$ENDIF}
  { app is renamed in the installation's own folder: that is the one to try }
  var Probe := Format('%swrite-%d.tmp', [ARoot, GetCurrentProcessId]);
  var Handle := CreateFile(PChar(Probe), GENERIC_WRITE, 0, nil, CREATE_ALWAYS,
    FILE_ATTRIBUTE_TEMPORARY or FILE_FLAG_DELETE_ON_CLOSE, 0);
  Result := Handle <> INVALID_HANDLE_VALUE;
  if Result then
    CloseHandle(Handle);
end;

function UpdateFolderOf(const ARoot: string): string;
begin
  if GRoot <> ARoot then
  begin
    GUpdateFolder := if CanWrite(ARoot) then ARoot + UpdateFolderName + '\'
      else Format('%s\lumi-launcher\%s-%s\', [GetEnvironmentVariable('LOCALAPPDATA'),
        ExtractFileName(ExcludeTrailingPathDelimiter(ARoot)), THashSHA2.GetHashString(ARoot.ToLower).Substring(0, 16)]);
    GRoot := ARoot;
  end;
  Result := GUpdateFolder;
end;

{ a virus scanner or the indexer may hold a new file for a moment }
function RenamePath(const AFrom, ATo: string): Boolean;
begin
  for var Attempt := 1 to 5 do
  begin
    if MoveFileEx(PChar(AFrom), PChar(ATo), 0) then
      Exit(True);
    if not (GetLastError in [ERROR_ACCESS_DENIED, ERROR_SHARING_VIOLATION]) then
      Exit(False);
    Sleep(100);
  end;
  Result := False;
end;

{ whole or not at all, for a reader may come at any time. Not written: the next one is }
procedure WriteText(const AFileName, AText: string);
begin
  var Temporary := Format('%s.%d', [AFileName, GetCurrentProcessId]);
  try
    TFile.WriteAllText(Temporary, AText, TEncoding.UTF8);
    for var Attempt := 1 to 10 do
    begin
      if MoveFileEx(PChar(Temporary), PChar(AFileName), MOVEFILE_REPLACE_EXISTING) then
        Exit;
      Sleep(20);
    end;
  except
    { a full disk: the program is started all the same }
  end;
  System.SysUtils.DeleteFile(Temporary);
end;

procedure RemoveFolder(const AFolder: string);
begin
  try
    if DirectoryExists(AFolder) then
      TDirectory.Delete(AFolder, True);
  except
    { a file in use: the next start tries again }
  end;
end;

constructor TInstallation.Create(const ALauncher, AExeName: string);
begin
  inherited Create;
  FRoot := ExtractFilePath(ALauncher);
  FLauncherName := ExtractFileName(ALauncher);
  FExeName := AExeName;
  FUpdateFolder := UpdateFolderOf(FRoot);
end;

function TInstallation.ProgramFile: string;
begin
  Result := FRoot + AppFolderName + '\' + FExeName;
end;

function TInstallation.PlaceFolder: string;
begin
  Result := FRoot + UpdateFolderName + '\';
end;

function TInstallation.ReadyFolder: string;
begin
  Result := UpdateFolder + 'ready';
end;

function TInstallation.OldFolder: string;
begin
  Result := PlaceFolder + 'old';
end;

function TInstallation.StateFile: string;
begin
  Result := UpdateFolder + 'state.json';
end;

function TInstallation.DownloadFile: string;
begin
  Result := UpdateFolder + 'download.zip';
end;

function TInstallation.Installed: Boolean;
begin
  Result := FileExists(ProgramFile);
end;

function TInstallation.InstalledVersion: string;
begin
  Result := FolderVersion(FRoot + AppFolderName);
end;

function TInstallation.ReadyVersion: string;
begin
  Result := FolderVersion(ReadyFolder + '\' + AppFolderName);
end;

function TInstallation.NeedsRights: Boolean;
begin
  Result := FUpdateFolder <> PlaceFolder;
end;

function TInstallation.PackageFile: string;
begin
  Result := ReadyFolder + '\package.zip';
  if not FileExists(Result) then
    Result := '';
end;

procedure TInstallation.KeepPackage;
begin
  if not RenamePath(DownloadFile, ReadyFolder + '\package.zip') then
    raise EInstall.Create('the archive could not be kept');
end;

procedure TInstallation.Placed;
begin
  WriteState('trial', InstalledVersion);
  Discard;
end;

procedure TInstallation.Skip(const AVersion: string);
begin
  WriteState('skip', AVersion);
end;

function TInstallation.ReadState(const AName: string): string;
begin
  Result := '';
  if not FileExists(StateFile) then
    Exit;
  try
    var State := ParseJsonObject(TFile.ReadAllText(StateFile, TEncoding.UTF8));
    if State <> nil then
      try
        Result := State.S[AName];
      finally
        State.Free;
      end;
  except
    { damaged: written anew }
  end;
end;

procedure TInstallation.WriteState(const AName, AValue: string);
begin
  { several launchers may run at once, and each writes the whole file }
  var Name := 'Local\lumi-launcher-state-' + THashSHA2.GetHashString(FRoot.ToLower).Substring(0, 32);
  var Mutex := CreateMutex(nil, False, PChar(Name));
  if Mutex <> 0 then
    WaitForSingleObject(Mutex, 5000);
  var State: TJsonObject := nil;
  try
    if FileExists(StateFile) then
      State := ParseJsonObject(TFile.ReadAllText(StateFile, TEncoding.UTF8));
  except
    State := nil;
  end;
  if State = nil then
    State := TJsonObject.Create;
  try
    if State.S[AName] = AValue then
      Exit;
    State.S[AName] := AValue;
    ForceDirectories(UpdateFolder);
    WriteText(StateFile, State.ToJson);
  finally
    State.Free;
    if Mutex <> 0 then
    begin
      ReleaseMutex(Mutex);
      CloseHandle(Mutex);
    end;
  end;
end;

procedure TInstallation.Recover;
begin
  RemoveFolder(UpdateFolder + 'bad');
  RemoveFolder(UpdateFolder + 'unpacked');
  System.SysUtils.DeleteFile(UpdateFolder + 'launcher.old');
  if DirectoryExists(FRoot + AppFolderName) then
  begin
    { the launcher in ready may still be to come: app was already moved out of it }
    if DirectoryExists(ReadyFolder) and not DirectoryExists(ReadyFolder + '\' + AppFolderName) then
      ReplaceLauncher;
    Exit;
  end;
  { stopped between the two renames of Apply }
  if (ReadyVersion <> '') and RenamePath(ReadyFolder + '\' + AppFolderName, FRoot + AppFolderName) then
    ReplaceLauncher
  else if DirectoryExists(OldFolder) then
    RenamePath(OldFolder, FRoot + AppFolderName);
end;

procedure TInstallation.Prepare(const AZipFile, AVersion: string);
begin
  var Unpacked := UpdateFolder + 'unpacked';
  RemoveFolder(Unpacked);
  var Archive := TZipFile.Create;
  try
    Archive.Open(AZipFile, zmRead);
    for var Name in Archive.FileNames do
    begin
      var Path := Name.Replace('/', '\');
      if Path.StartsWith('\') or Path.Contains(':') or ('\' + Path + '\').Contains('\..\') then
        raise EInstall.Create('a name in the archive leads out of it: ' + Name);
    end;
    Archive.ExtractAll(Unpacked);
  finally
    Archive.Free;
  end;
  if not FileExists(Unpacked + '\' + AppFolderName + '\' + FExeName) then
    raise EInstall.Create('the archive has no ' + AppFolderName + '\' + FExeName);
  if FolderVersion(Unpacked + '\' + AppFolderName) <> AVersion then
    raise EInstall.Create('the archive is of another version');
  RemoveFolder(ReadyFolder);
  { whole only now: ready is never seen half written }
  if not RenamePath(Unpacked, ReadyFolder) then
    raise EInstall.Create('the new version could not be put aside');
end;

procedure TInstallation.ReplaceLauncher;
begin
  var Present := FRoot + FLauncherName;
  { it may have been renamed after the download: it is the only program at the archive's top }
  var Found := TDirectory.GetFiles(ReadyFolder, '*.exe');
  if (Length(Found) = 1) and (FileDigest(Found[0]) <> FileDigest(Present)) then
  begin
    { a running program can be renamed, not overwritten }
    var Old := UpdateFolder + 'launcher.old';
    System.SysUtils.DeleteFile(Old);
    if RenamePath(Present, Old) and not RenamePath(Found[0], Present) then
      RenamePath(Old, Present);
  end;
  RemoveFolder(ReadyFolder);
end;

{ whether a program or library of the folder is running: such a file cannot be opened for writing }
function InUse(const AFolder: string): Boolean;
begin
  for var Mask in ['*.exe', '*.dll', '*.fpl'] do
    for var FileName in TDirectory.GetFiles(AFolder, Mask, TSearchOption.soAllDirectories) do
    begin
      var Handle := CreateFile(PChar(FileName), GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
        nil, OPEN_EXISTING, 0, 0);
      if Handle <> INVALID_HANDLE_VALUE then
        CloseHandle(Handle)
      else if GetLastError = ERROR_SHARING_VIOLATION then
        Exit(True);
    end;
  Result := False;
end;

function TInstallation.Apply: Boolean;
begin
  Result := False;
  if ReadyVersion = '' then
    Exit;
  var App := FRoot + AppFolderName;
  if DirectoryExists(App) and InUse(App) then
    Exit;
  RemoveFolder(OldFolder);
  if DirectoryExists(OldFolder) then
    Exit;
  ForceDirectories(PlaceFolder);
  WriteState('trial', ReadyVersion);
  if DirectoryExists(App) and not RenamePath(App, OldFolder) then
    Exit;
  if not RenamePath(ReadyFolder + '\' + AppFolderName, App) then
  begin
    RenamePath(OldFolder, App);
    Exit;
  end;
  ReplaceLauncher;
  Result := True;
end;

function TInstallation.GoBack: Boolean;
begin
  Result := False;
  if not DirectoryExists(OldFolder) then
    Exit;
  var App := FRoot + AppFolderName;
  var Bad := UpdateFolder + 'bad';
  RemoveFolder(Bad);
  Skip(InstalledVersion);
  if not RenamePath(App, Bad) then
    Exit;
  Result := RenamePath(OldFolder, App);
  if not Result then
    RenamePath(Bad, App);
end;

procedure TInstallation.Discard;
begin
  { away at once: a ready that is half deleted would be put in place }
  RemoveFolder(UpdateFolder + 'unpacked');
  if RenamePath(ReadyFolder, UpdateFolder + 'unpacked') then
    RemoveFolder(UpdateFolder + 'unpacked');
end;

procedure TInstallation.WriteNewest(const ARelease: TRelease);
begin
  var Json := JsonObjectOf(['version', ARelease.Version, 'name', ARelease.AssetName, 'size', ARelease.AssetSize,
    'notes', ARelease.Notes, 'published', ARelease.PublishedAt, 'page', ARelease.PageUrl]);
  try
    WriteText(UpdateFolder + NewestFileName, Json.ToJson);
  finally
    Json.Free;
  end;
end;

function TInstallation.ReadNewest: TRelease;
begin
  Result := Default(TRelease);
  var FileName := UpdateFolder + NewestFileName;
  if not FileExists(FileName) then
    Exit;
  try
    var Json := ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
    if Json <> nil then
      try
        Result.Version := Json.S['version'];
        Result.AssetName := Json.S['name'];
        Result.AssetSize := Json.L['size'];
        Result.Notes := Json.S['notes'];
        Result.PublishedAt := Json.S['published'];
        Result.PageUrl := Json.S['page'];
      finally
        Json.Free;
      end;
  except
    { damaged: until the next check }
  end;
end;

function TInstallation.IsNewer(const ARelease: TRelease): Boolean;
begin
  var Newest, Present: TReleaseVersion;
  Result := TReleaseVersion.TryParse(ARelease.Version, Newest) and (ARelease.Version <> SkippedVersion) and
    { never back to an older one, whatever the repository says }
    not (TReleaseVersion.TryParse(InstalledVersion, Present) and (Newest.CompareTo(Present) <= 0));
end;

procedure TInstallation.WriteResult(AResult: TUpdateResult; const AFrom, ATo: string);
begin
  var Json := JsonObjectOf(['result', Ord(AResult), 'from', AFrom, 'to', ATo]);
  try
    WriteText(UpdateFolder + ResultFileName, Json.ToJson);
  finally
    Json.Free;
  end;
end;

function TInstallation.TakeResult(out AFrom, ATo: string): TUpdateResult;
begin
  Result := urNone;
  AFrom := '';
  ATo := '';
  var FileName := UpdateFolder + ResultFileName;
  if not FileExists(FileName) then
    Exit;
  try
    var Json := ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
    if Json <> nil then
      try
        var Number := Json.I['result'];
        if (Number >= Ord(Low(TUpdateResult))) and (Number <= Ord(High(TUpdateResult))) then
          Result := TUpdateResult(Number);
        AFrom := Json.S['from'];
        ATo := Json.S['to'];
      finally
        Json.Free;
      end;
  except
    { nothing to tell then }
  end;
  System.SysUtils.DeleteFile(FileName);
end;

function TInstallation.OnTrial: Boolean;
begin
  var Version := InstalledVersion;
  Result := (Version <> '') and (ReadState('trial') = Version) and DirectoryExists(OldFolder);
end;

procedure TInstallation.TrialPassed;
begin
  WriteState('trial', '');
end;

function TInstallation.SkippedVersion: string;
begin
  Result := ReadState('skip');
end;

function TInstallation.CheckDue(AMinutes: Integer): Boolean;
begin
  var Last := StrToInt64Def(ReadState('checked'), 0);
  var Now := DateTimeToUnix(System.SysUtils.Now, False);
  { a clock that was set back does not stop the checks }
  Result := (Last > Now) or (Now - Last >= Int64(AMinutes) * 60);
end;

procedure TInstallation.CheckDone;
begin
  WriteState('checked', IntToStr(DateTimeToUnix(System.SysUtils.Now, False)));
end;

procedure TInstallation.NameLauncher;
begin
  WriteState('launcher', FLauncherName);
end;

end.
