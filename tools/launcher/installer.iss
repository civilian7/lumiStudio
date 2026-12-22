; The installer of an application that is updated by its launcher; publish.ps1 compiles it. It installs for the user
; alone (%LOCALAPPDATA%\Programs), without an administrator: the launcher has to write there.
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
PrivilegesRequired=lowest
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
Filename: "{app}\{#ExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

; updates bring files the installer does not know
[UninstallDelete]
Type: filesandordirs; Name: "{app}\app"
Type: filesandordirs; Name: "{app}\update"
Type: files; Name: "{app}\{#ExeName}"
Type: dirifempty; Name: "{app}"

#ifdef Custom
#include Custom
#endif

[Code]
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
  if IsRunning(ExpandConstant('{app}')) then
    Result := '{#AppName}이(가) 실행 중입니다. 프로그램을 닫고 다시 시도하세요.';
end;

function InitializeUninstall: Boolean;
begin
  Result := True;
  while Result and IsRunning(ExpandConstant('{app}')) do
    Result := SuppressibleMsgBox('{#AppName}이(가) 실행 중입니다. 프로그램을 닫고 다시 시도하세요.', mbError,
      MB_RETRYCANCEL, IDCANCEL) = IDRETRY;
end;
