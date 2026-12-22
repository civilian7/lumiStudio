; The installer of an application that is updated by its launcher; publish.ps1 compiles it. It installs for the user
; alone (%LOCALAPPDATA%\Programs), without an administrator. For a folder that needs one (Program Files) it starts itself
; again with those rights and installs for all users.
;
; Given as defines: AppName, AppId, AppVersion, Publisher, ExeName, StageDir, OutputDir, OutputName, IconFile (may be
; missing) and Custom, the application's own launcher\installer.iss (may be missing).
; Trial: an installer for tests. It copies the files and leaves nothing in the registry or the Start menu.

[Setup]
AppId={#AppId}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#Publisher}
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\{#AppName}
DisableProgramGroupPage=yes
; also over an earlier version: the page is where the rights are asked for
DisableDirPage=no
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=commandline
; the launcher's notes of the user who installs
UsedUserAreasWarning=no
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
Compression=lzma2/max
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
WizardStyle=modern
UninstallDisplayIcon={app}\{#ExeName}
#ifdef IconFile
SetupIconFile={#IconFile}
#endif
#ifdef Trial
Uninstallable=no
UsePreviousAppDir=no
#endif

[Languages]
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

; what an earlier version or an update that is ready left there
[InstallDelete]
Type: filesandordirs; Name: "{app}\app"
Type: filesandordirs; Name: "{app}\update"

[Files]
Source: "{#StageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

#ifndef Trial
[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#ExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#ExeName}"; Tasks: desktopicon
#endif

[Run]
Filename: "{app}\{#ExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent; Check: not IsAdmin
; through Explorer: a program with an administrator's rights takes no files dragged from there
Filename: "{win}\explorer.exe"; Parameters: """{app}\{#ExeName}"""; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent; Check: IsAdmin

; updates bring files the installer does not know
[UninstallDelete]
Type: filesandordirs; Name: "{app}\app"
Type: filesandordirs; Name: "{app}\update"
Type: files; Name: "{app}\{#ExeName}"
Type: dirifempty; Name: "{app}"
Type: filesandordirs; Name: "{localappdata}\lumi-launcher\{code:AppFolderName}-*"
Type: dirifempty; Name: "{localappdata}\lumi-launcher"

#ifdef Custom
#include Custom
#endif

[Code]
var
  { the setup with an administrator's rights goes on instead of this one }
  HandedOver: Boolean;

function AppFolderName(Param: String): String;
begin
  Result := ExtractFileName(RemoveBackslashUnlessRoot(ExpandConstant('{app}')));
end;

{ whether AFolder, which need not exist, can be made and written to }
function CanWrite(const AFolder: String): Boolean;
var
  Folder, Probe: String;
begin
  Folder := RemoveBackslashUnlessRoot(AFolder);
  if DirExists(Folder) then
  begin
    Probe := AddBackslash(Folder) + 'setup-probe.tmp';
    Result := SaveStringToFile(Probe, '', False);
    DeleteFile(Probe);
    Exit;
  end;
  while not DirExists(Folder) and (ExtractFileDir(Folder) <> Folder) do
    Folder := ExtractFileDir(Folder);
  Probe := AddBackslash(Folder) + 'setup-probe.tmp';
  Result := CreateDir(Probe);
  RemoveDir(Probe);
end;

function ShellExecuteW(AWindow: HWND; AVerb, AFile, AParameters, AFolder: String; AShow: Integer): Integer;
  external 'ShellExecuteW@shell32.dll stdcall';

{ Setup asks for the rights itself then, and still knows the user it was started by. Exec and ShellExec refuse to run
  the setup they are in (access denied), so Windows is asked directly }
function StartForAllUsers(const AParameters: String): Boolean;
var
  Code: Integer;
begin
  Code := ShellExecuteW(0, 'open', ExpandConstant('{srcexe}'), Trim('/ALLUSERS ' + AParameters), '', SW_SHOWNORMAL);
  Result := Code > 32;
  Log(Format('started for all users: %d', [Code]));
  if not Result then
    SuppressibleMsgBox('관리자 권한으로 설치 프로그램을 시작하지 못했습니다.' + #13#10 + SysErrorMessage(Code), mbError,
      MB_OK, IDOK);
end;

{ the user's own parameters, without those Setup hands to itself }
function OwnParameters: String;
var
  I: Integer;
  Text: String;
begin
  Result := '';
  for I := 1 to ParamCount do
  begin
    Text := ParamStr(I);
    if (Pos('/SL5=', Uppercase(Text)) <> 1) and (Pos('/SPAWNWND=', Uppercase(Text)) <> 1) and
      (Pos('/NOTIFYWND=', Uppercase(Text)) <> 1) then
      Result := Result + ' "' + Text + '"';
  end;
end;

const
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#AppId}_is1';

function InitializeSetup: Boolean;
begin
  Result := True;
#ifndef Trial
  if IsAdminInstallMode or (Pos('/CURRENTUSER', Uppercase(GetCmdTail)) > 0) then
    Exit;
  { started as administrator: what it installs has to be entered for all users, or the user could not remove it.
    Or a version for all users is there: this one takes its place, not one beside it }
  if IsAdmin or (RegKeyExists(HKLM64, UninstallKey) and not RegKeyExists(HKCU, UninstallKey)) then
    Result := not StartForAllUsers(OwnParameters);
#endif
end;

{ an earlier setup that was started as administrator entered this folder for the user alone }
procedure CurStepChanged(CurStep: TSetupStep);
#ifndef Trial
var
  Folder: String;
#endif
begin
#ifndef Trial
  if (CurStep = ssPostInstall) and IsAdminInstallMode and
    RegQueryStringValue(HKCU, UninstallKey, 'InstallLocation', Folder) and
    (CompareText(RemoveBackslash(Folder), RemoveBackslash(ExpandConstant('{app}'))) = 0) then
  begin
    RegDeleteKeyIncludingSubkeys(HKCU, UninstallKey);
    DeleteFile(ExpandConstant('{userprograms}\{#AppName}.lnk'));
  end;
#endif
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID <> wpSelectDir) or IsAdminInstallMode or CanWrite(WizardDirValue) then
    Exit;
  Result := False;
  if WizardSilent then
    Exit;
  if SuppressibleMsgBox('이 폴더에 설치하려면 관리자 권한이 필요합니다. 관리자 권한으로 계속할까요?', mbConfirmation,
    MB_YESNO, IDNO) <> IDYES then
    Exit;
  HandedOver := StartForAllUsers('/DIR="' + WizardDirValue + '"');
  if HandedOver then
    WizardForm.Close;
end;

procedure CancelButtonClick(CurPageID: Integer; var Cancel, Confirm: Boolean);
begin
  if HandedOver then
    Confirm := False;
end;

{ a running program cannot be deleted, nor its folder }
function IsRunning(const AFolder: string): Boolean;
var
  Stream: TFileStream;
begin
  Result := False;
  if not FileExists(AFolder + '\app\{#ExeName}') then
    Exit;
  try
    Stream := TFileStream.Create(AFolder + '\app\{#ExeName}', fmOpenReadWrite);
    Stream.Free;
  except
    Result := True;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if not CanWrite(ExpandConstant('{app}')) then
    Result := '이 폴더에 설치하려면 관리자 권한이 필요합니다.'
  else if IsRunning(ExpandConstant('{app}')) then
    Result := '{#AppName}이(가) 실행 중입니다. 프로그램을 닫고 다시 시도하세요.';
end;

function InitializeUninstall: Boolean;
begin
  Result := True;
  while Result and IsRunning(ExpandConstant('{app}')) do
    Result := SuppressibleMsgBox('{#AppName}이(가) 실행 중입니다. 프로그램을 닫고 다시 시도하세요.', mbError,
      MB_RETRYCANCEL, IDCANCEL) = IDRETRY;
end;
