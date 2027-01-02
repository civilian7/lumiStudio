; The installer script lumi package makes. $(name) is a value of the project; the lines between ";? name" (or
; ";? not name") and ";? end" are written when the project has it (when it has not). These lines are not written.
;? ejected
; installer.iss: made by lumi package --eject, compiled by lumi package as it is. Edit it freely;
; the build gives AppVersion, DistDir (what lumi package gathered), OutputDir and SignTool (when the
; project signs) as defines.
;? end
;? not ejected
; Made by lumi package from the project file: not kept. installer.custom.iss beside the project
; file is added at the end; lumi package --eject makes installer.iss of this to edit as a whole.
;? end

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef DistDir
  #define DistDir "out\dist"
#endif
#ifndef OutputDir
  #define OutputDir "out\installer"
#endif

[Setup]
AppId=$(id)
AppName=$(app)
AppVersion={#AppVersion}
AppVerName=$(app) {#AppVersion}
;? publisher
AppPublisher=$(publisher)
;? end
;? url
AppPublisherURL=$(url)
;? end
DefaultDirName={autopf}\$(app)
DefaultGroupName=$(app)
DisableProgramGroupPage=yes
OutputDir={#OutputDir}
OutputBaseFilename=$(output)-setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
SetupArchitecture=x64
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
;? perMachine
PrivilegesRequired=admin
;? end
;? not perMachine
PrivilegesRequired=lowest
;? end
PrivilegesRequiredOverridesAllowed=dialog
UninstallDisplayIcon={app}\$(exe)
;? icon
SetupIconFile=$(icon)
;? end
WizardStyle=modern
#ifdef SignTool
SignTool={#SignTool}
#endif

[Languages]
;? korean
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"
;? end
;? english
Name: "english"; MessagesFile: "compiler:Default.isl"
;? end
;? desktopIcon

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
;? end

[Files]
Source: "{#DistDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
;? icons

[Icons]
;? end
;? startMenu
Name: "{group}\$(shortcut)"; Filename: "{app}\$(exe)"
;? end
;? desktopIcon
Name: "{autodesktop}\$(shortcut)"; Filename: "{app}\$(exe)"; Tasks: desktopicon
;? end

[Run]
Filename: "{app}\$(exe)"; Description: "{cm:LaunchProgram,$(launch)}"; Flags: nowait postinstall skipifsilent
;? custom

#include $(custom)
;? end
