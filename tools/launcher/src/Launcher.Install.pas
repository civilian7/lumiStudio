unit Launcher.Install;

{ The folder a program is installed in, and the change from one version to the next:

    Name.exe            the launcher
    app\                the program, with release.json (its version)
    update\ready\       a downloaded version, whole: it is put in place at the next start
    update\old\         the version before, kept to go back to
    update\state.json   the last check, a version not to take again

  A version is put in place by renaming folders, and what a stop half way leaves is finished or undone at the next start
  (Recover). Windows renames the folder of a running program too, which would then load the new version's files: InUse
  is asked first. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  EInstall = class(Exception);

  TInstallation = class
  private
    FRoot: string;
    FExeName: string;
    FLauncherName: string;
    function StateFile: string;
    function UpdateFolder: string;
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
    { False for a folder this user cannot write to: no updates then }
    function Writable: Boolean;

    procedure Recover;
    { unpacks a downloaded release of AVersion into ready }
    procedure Prepare(const AZipFile, AVersion: string);
    { puts ready in place; False when it could not (the program is running) }
    function Apply: Boolean;
    { back to the version before; the present one is not taken again }
    function GoBack: Boolean;

    { the present version was put in place and has not yet been seen to run }
    function OnTrial: Boolean;
    procedure TrialPassed;
    function SkippedVersion: string;
    function CheckDue(AHours: Integer): Boolean;
    procedure CheckDone;
    { for Launcher.Client }
    procedure NameLauncher;
  end;

const
  AppFolderName = 'app';
  UpdateFolderName = 'update';
  ReleaseFileName = 'release.json';

{ the version in a folder's release.json, '' none }
function FolderVersion(const AFolder: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.DateUtils,
  System.IOUtils,
  System.Json,
  System.Zip,
  Winapi.Windows,
  Launcher.Releases;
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
end;

function TInstallation.ProgramFile: string;
begin
  Result := FRoot + AppFolderName + '\' + FExeName;
end;

function TInstallation.UpdateFolder: string;
begin
  Result := FRoot + UpdateFolderName + '\';
end;

function TInstallation.ReadyFolder: string;
begin
  Result := UpdateFolder + 'ready';
end;

function TInstallation.OldFolder: string;
begin
  Result := UpdateFolder + 'old';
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

function TInstallation.Writable: Boolean;
begin
  if not ForceDirectories(UpdateFolder) then
    Exit(False);
  { app is renamed in the installation's own folder: that is the one to try }
  var Probe := FRoot + 'write.tmp';
  var Handle := CreateFile(PChar(Probe), GENERIC_WRITE, 0, nil, CREATE_ALWAYS,
    FILE_ATTRIBUTE_TEMPORARY or FILE_FLAG_DELETE_ON_CLOSE, 0);
  Result := Handle <> INVALID_HANDLE_VALUE;
  if Result then
    CloseHandle(Handle);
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
    TFile.WriteAllText(StateFile, State.ToJson, TEncoding.UTF8);
  finally
    State.Free;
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
  WriteState('skip', InstalledVersion);
  if not RenamePath(App, Bad) then
    Exit;
  Result := RenamePath(OldFolder, App);
  if not Result then
    RenamePath(Bad, App);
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

function TInstallation.CheckDue(AHours: Integer): Boolean;
begin
  var Last := StrToInt64Def(ReadState('checked'), 0);
  var Now := DateTimeToUnix(System.SysUtils.Now, False);
  { a clock that was set back does not stop the checks }
  Result := (Last > Now) or (Now - Last >= Int64(AHours) * 3600);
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
