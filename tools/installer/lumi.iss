; lumi platform installer (Inno Setup 7)
; built by tools\installer\build-installer.ps1, which passes AppVersion, StageDir and OutputDir

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef StageDir
  #define StageDir "..\..\out\installer\stage"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\out\installer"
#endif

[Setup]
AppId={{4A32C41B-9A85-443D-B94C-AFCC491B5C0E}
AppName=lumi platform
AppVersion={#AppVersion}
AppPublisher=civilian7
AppPublisherURL=https://github.com/civilian7/lumiStudio
AppSupportURL=https://github.com/civilian7/lumiStudio/issues
AppUpdatesURL=https://github.com/civilian7/lumiStudio/releases
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\Lumi
DefaultGroupName=lumi
DisableProgramGroupPage=yes
; per user by default (no administrator rights); the dialog offers all users
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#OutputDir}
OutputBaseFilename=lumi-setup-{#AppVersion}
SetupIconFile={#StageDir}\bin\default.ico
UninstallDisplayIcon={app}\bin\lumiStudio.exe
LicenseFile={#StageDir}\LICENSE
Compression=lzma2/max
SolidCompression=yes
SetupArchitecture=x64
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
; the update check of the IDE runs this installer silently: it closes the running IDE and starts it again
CloseApplications=yes
RestartApplications=yes
ChangesEnvironment=yes

[Languages]
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "addpath"; Description: "{cm:AddToPath}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#StageDir}\bin\*"; DestDir: "{app}\bin"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\lib\*"; DestDir: "{app}\lib"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\redist\*"; DestDir: "{app}\redist"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\toolchain\*"; DestDir: "{app}\toolchain"; Flags: ignoreversion recursesubdirs createallsubdirs
; Inno Setup's compiler, for lumi package (tools\installer\innosetup.lock)
Source: "{#StageDir}\tools\*"; DestDir: "{app}\tools"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\samples\*"; DestDir: "{app}\samples"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\docs\*"; DestDir: "{app}\docs"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\help\*"; DestDir: "{app}\help"; Flags: ignoreversion recursesubdirs createallsubdirs
; the platform's sources, to read, and package.inc, which every package a user makes includes
Source: "{#StageDir}\source\*"; DestDir: "{app}\source"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\README.ko.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\platform.cfg"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\lumiStudio"; Filename: "{app}\bin\lumiStudio.exe"; WorkingDir: "{app}"
Name: "{group}\{cm:UninstallProgram,lumi platform}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\lumiStudio"; Filename: "{app}\bin\lumiStudio.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Registry]
; bin on the user's (or the machine's) PATH: lumi from any prompt
Root: HKA; Subkey: "{code:EnvironmentKey}"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}\bin"; Tasks: addpath; Check: NeedsPath('{app}\bin')

[Run]
Filename: "{app}\bin\lumiStudio.exe"; Description: "{cm:LaunchProgram,lumiStudio}"; Flags: nowait postinstall skipifsilent

[CustomMessages]
english.AddToPath=Add lumi to the PATH
korean.AddToPath=lumi 를 PATH 에 추가

[Code]
function EnvironmentKey(Param: String): String;
begin
  if IsAdminInstallMode then
    Result := 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
  else
    Result := 'Environment';
end;

function NeedsPath(Dir: String): Boolean;
var
  Paths: String;
  Root: Integer;
begin
  if IsAdminInstallMode then Root := HKEY_LOCAL_MACHINE else Root := HKEY_CURRENT_USER;
  if not RegQueryStringValue(Root, EnvironmentKey(''), 'Path', Paths) then
    Paths := '';
  Result := Pos(';' + Uppercase(ExpandConstant(Dir)) + ';', ';' + Uppercase(Paths) + ';') = 0;
end;

procedure RemovePath(Dir: String);
var
  Paths: String;
  Root, At: Integer;
begin
  if IsAdminInstallMode then Root := HKEY_LOCAL_MACHINE else Root := HKEY_CURRENT_USER;
  if not RegQueryStringValue(Root, EnvironmentKey(''), 'Path', Paths) then
    Exit;
  At := Pos(';' + Uppercase(Dir), ';' + Uppercase(Paths));
  if At = 0 then
    Exit;
  Delete(Paths, At, Length(Dir) + 1);
  RegWriteExpandStringValue(Root, EnvironmentKey(''), 'Path', Paths);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
    RemovePath(ExpandConstant('{app}\bin'));
end;
