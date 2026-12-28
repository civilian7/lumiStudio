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

; the file types lumiStudio opens: the same as FileAssociations (source\ide\IdeSettings.pas), which Tools > Options
; registers - tests\installer\filetypes.py compares the two, the names in [CustomMessages] too. An icon is a resource of
; lumiStudio.exe; a task is one of [Tasks]
#define TypeCount 6
#dim TypeExt[6] {".lumiproj", ".lumigroup", ".fpr", ".fpk", ".pas", ".form"}
#dim TypeId[6] {"LumiStudio.Project.1", "LumiStudio.ProjectGroup.1", "LumiStudio.Program.1", "LumiStudio.Package.1", "LumiStudio.Unit.1", "LumiStudio.Form.1"}
#dim TypeName[6] {"FileTypeProject", "FileTypeGroup", "FileTypeProgram", "FileTypePackage", "FileTypeUnit", "FileTypeForm"}
#dim TypeIcon[6] {"-101", "-102", "-103", "-104", "-105", "-106"}
#dim TypeTask[6] {"lumifiles", "lumifiles", "lumifiles", "lumifiles", "pasfiles", "lumifiles"}
#define T 0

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
; the update check of the IDE runs this installer silently: PrepareToInstall closes the IDE, [Run] starts it again
; (Windows' Restart Manager starts only the programs that asked it to, which lumiStudio 0.4.0 does not)
CloseApplications=yes
RestartApplications=yes
ChangesEnvironment=yes
; Explorer is told: the icons change at once
ChangesAssociations=yes

[Languages]
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "addpath"; Description: "{cm:AddToPath}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
; .pas is Delphi's too: selected only where no app has it (CurPageChanged)
Name: "lumifiles"; Description: "{cm:OpenLumiFiles}"; GroupDescription: "{cm:FileTypes}"; Check: OffersFileTypes('lumifiles')
Name: "pasfiles"; Description: "{cm:OpenPasFiles}"; GroupDescription: "{cm:FileTypes}"; Flags: unchecked; Check: OffersFileTypes('pasfiles')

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
Name: "{group}\lumiIcons"; Filename: "{app}\bin\lumiIcons.exe"; WorkingDir: "{app}"
Name: "{group}\{cm:UninstallProgram,lumi platform}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\lumiStudio"; Filename: "{app}\bin\lumiStudio.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Registry]
; bin on the user's (or the machine's) PATH: lumi from any prompt
Root: HKA; Subkey: "{code:EnvironmentKey}"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}\bin"; Tasks: addpath; Check: NeedsPath('{app}\bin')
; what TFileAssoc.Register writes (System.FileAssoc); taken away by RemoveFileTypes, which leaves what became another app's
#sub FileTypeEntries
Root: HKA; Subkey: "Software\Classes\{#TypeExt[T]}"; ValueType: string; ValueName: ""; ValueData: "{#TypeId[T]}"; Tasks: {#TypeTask[T]}; Check: WritesFileTypes('{#TypeTask[T]}'); BeforeInstall: NoteReplacedApp('{#TypeExt[T]}', '{#TypeId[T]}')
Root: HKA; Subkey: "Software\Classes\{#TypeExt[T]}\OpenWithProgids"; ValueType: string; ValueName: "{#TypeId[T]}"; ValueData: ""; Tasks: {#TypeTask[T]}; Check: WritesFileTypes('{#TypeTask[T]}')
Root: HKA; Subkey: "Software\Classes\{#TypeId[T]}"; ValueType: string; ValueName: ""; ValueData: "{cm:{#TypeName[T]}}"; Tasks: {#TypeTask[T]}; Check: WritesFileTypes('{#TypeTask[T]}')
Root: HKA; Subkey: "Software\Classes\{#TypeId[T]}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\bin\lumiStudio.exe"",{#TypeIcon[T]}"; Tasks: {#TypeTask[T]}; Check: WritesFileTypes('{#TypeTask[T]}')
Root: HKA; Subkey: "Software\Classes\{#TypeId[T]}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\bin\lumiStudio.exe"" ""%1"""; Tasks: {#TypeTask[T]}; Check: WritesFileTypes('{#TypeTask[T]}')
Root: HKA; Subkey: "Software\Classes\Applications\lumiStudio.exe\SupportedTypes"; ValueType: string; ValueName: "{#TypeExt[T]}"; ValueData: ""; Tasks: {#TypeTask[T]}; Check: WritesFileTypes('{#TypeTask[T]}')
#endsub
#for {T = 0; T < TypeCount; T++} FileTypeEntries

[Run]
Filename: "{app}\bin\lumiStudio.exe"; Description: "{cm:LaunchProgram,lumiStudio}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\bin\lumiStudio.exe"; WorkingDir: "{app}"; Flags: nowait runasoriginaluser; Check: AskedByTheIde

[CustomMessages]
english.AddToPath=Add lumi to the PATH
korean.AddToPath=lumi 를 PATH 에 추가
english.FileTypes=File associations:
korean.FileTypes=파일 연결:
english.OpenLumiFiles=Open lumiStudio files with lumiStudio (.lumiproj, .lumigroup, .fpr, .fpk, .form)
korean.OpenLumiFiles=lumiStudio 파일을 lumiStudio로 열기(.lumiproj, .lumigroup, .fpr, .fpk, .form)
english.OpenPasFiles=Open Pascal units with lumiStudio (.pas)
korean.OpenPasFiles=파스칼 유닛을 lumiStudio로 열기(.pas)
english.StillInUse=lumiStudio was not updated: %1 is in use.%n%nClose lumiStudio and the programs that use its files, then check for updates again.
korean.StillInUse=%1 파일을 사용 중이라 lumiStudio를 업데이트하지 못했습니다.%n%nlumiStudio와 이 파일을 사용하는 프로그램을 닫은 뒤 업데이트를 다시 확인하세요.
; the names Explorer shows: IdeStrings' SFileType...
english.FileTypeProject=lumiStudio Project
korean.FileTypeProject=lumiStudio 프로젝트
english.FileTypeGroup=lumiStudio Project Group
korean.FileTypeGroup=lumiStudio 프로젝트 그룹
english.FileTypeProgram=Program Source
korean.FileTypeProgram=프로그램 소스
english.FileTypePackage=Package Source
korean.FileTypePackage=패키지 소스
english.FileTypeUnit=Pascal Unit
korean.FileTypeUnit=파스칼 유닛
english.FileTypeForm=Form
korean.FileTypeForm=폼

[Code]
const
  AssocIgnoreUnknown = $400;
  AssocProgId = 20;

var
  UnitTaskSet: Boolean;

function AssocQueryString(Flags: Cardinal; What: Integer; Assoc, Extra, Answer: String; var Size: Cardinal): Integer;
  external 'AssocQueryStringW@shlwapi.dll stdcall setuponly';

function FindWindowEx(Parent, After: HWND; ClassName: String; Title: Integer): HWND;
  external 'FindWindowExW@user32.dll stdcall setuponly';
function GetWindow(Window: HWND; What: Cardinal): HWND;
  external 'GetWindow@user32.dll stdcall setuponly';
function IsWindowVisible(Window: HWND): Boolean;
  external 'IsWindowVisible@user32.dll stdcall setuponly';
function GetWindowThreadProcessId(Window: HWND; var Process: Cardinal): Cardinal;
  external 'GetWindowThreadProcessId@user32.dll stdcall setuponly';
function OpenProcess(Access: Cardinal; Inherit: Boolean; Process: Cardinal): THandle;
  external 'OpenProcess@kernel32.dll stdcall setuponly';
function QueryFullProcessImageName(Process: THandle; Flags: Cardinal; Name: String; var Size: Cardinal): Boolean;
  external 'QueryFullProcessImageNameW@kernel32.dll stdcall setuponly';
function CloseHandle(Handle: THandle): Boolean;
  external 'CloseHandle@kernel32.dll stdcall setuponly';

function InList(const Name, List: String): Boolean;
begin
  Result := Pos(',' + Lowercase(Name) + ',', ',' + Lowercase(List) + ',') > 0;
end;

{ /TASKS= or /MERGETASKS= names the task }
function TaskAskedFor(const Name: String): Boolean;
var
  Asked: String;
begin
  Asked := ExpandConstant('{param:TASKS|}') + ',' + ExpandConstant('{param:MERGETASKS|}');
  StringChangeEx(Asked, '*', '', True);
  StringChangeEx(Asked, ' ', '', True);
  Result := InList(Name, Asked);
end;

{ an installation before this one showed the task (and the user left it on or off) }
function TaskChosenBefore(const Name: String): Boolean;
var
  Key, Selected, Deselected: String;
begin
  Key := ExpandConstant('Software\Microsoft\Windows\CurrentVersion\Uninstall\{#SetupSetting("AppId")}_is1');
  if not RegQueryStringValue(HKA, Key, 'Inno Setup: Selected Tasks', Selected) then
    Selected := '';
  if not RegQueryStringValue(HKA, Key, 'Inno Setup: Deselected Tasks', Deselected) then
    Deselected := '';
  Result := InList(Name, Selected) or InList(Name, Deselected);
end;

{ a silent installation (the IDE's update) shows no tasks: one the user never saw would come on by its default. It is
  left out then, and so not noted as chosen: the next installation with a window offers it afresh }
function OffersFileTypes(Name: String): Boolean;
begin
  Result := not WizardSilent or TaskAskedFor(Name) or TaskChosenBefore(Name);
end;

{ nor does a silent update write the types again: what the user changed since (Tools > Options) stays }
function WritesFileTypes(Name: String): Boolean;
begin
  Result := not WizardSilent or TaskAskedFor(Name);
end;

{ the update of a running lumiStudio (FinishUpdate, IdeShell.pas) }
function AskedByTheIde: Boolean;
var
  I: Integer;
begin
  Result := False;
  if WizardSilent then
    for I := 1 to ParamCount do
      if CompareText(ParamStr(I), '/RESTARTAPPLICATIONS') = 0 then
        Result := True;
end;

{ the main windows of the IDE that runs from here, asked to close: it asks about unsaved files itself }
procedure CloseTheIde(const Program_: String);
var
  Window: HWND;
  Process, Size: Cardinal;
  Handle: THandle;
  Name: String;
begin
  Window := FindWindowEx(0, 0, 'UIForm', 0);
  while Window <> 0 do
  begin
    if IsWindowVisible(Window) and (GetWindow(Window, 4 { GW_OWNER }) = 0) then
    begin
      GetWindowThreadProcessId(Window, Process);
      Handle := OpenProcess($1000 { PROCESS_QUERY_LIMITED_INFORMATION }, False, Process);
      if Handle <> 0 then
      begin
        Size := 1000;
        Name := StringOfChar(#0, 1000);
        if QueryFullProcessImageName(Handle, 0, Name, Size) and (CompareText(Copy(Name, 1, Size), Program_) = 0) then
          PostMessage(Window, $10 { WM_CLOSE }, 0, 0);
        CloseHandle(Handle);
      end;
    end;
    Window := FindWindowEx(0, Window, 'UIForm', 0);
  end;
end;

function Writable(const FileName: String): Boolean;
var
  Stream: TFileStream;
begin
  Result := True;
  try
    Stream := TFileStream.Create(FileName, fmOpenReadWrite or fmShareDenyNone);
    Stream.Free;
  except
    Result := False;
  end;
end;

{ a program or package of the installation that something runs or has loaded: '' when none is; the IDE itself first }
function FileInUse(const Folder: String): String;
var
  Found: TFindRec;
  Extension: String;
begin
  Result := '';
  if FileExists(Folder + '\lumiStudio.exe') and not Writable(Folder + '\lumiStudio.exe') then
  begin
    Result := 'lumiStudio.exe';
    Exit;
  end;
  if not FindFirst(Folder + '\*', Found) then
    Exit;
  try
    repeat
      Extension := Lowercase(ExtractFileExt(Found.Name));
      if ((Extension = '.exe') or (Extension = '.fpl') or (Extension = '.dll')) and not Writable(Folder + '\' + Found.Name) then
        Result := Found.Name;
    until (Result <> '') or not FindNext(Found);
  finally
    FindClose(Found);
  end;
end;

{ an update writes nothing before every file can be written: one stopped half way leaves programs of two versions }
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Folder, Used: String;
  Waited: Integer;
begin
  Result := '';
  if not AskedByTheIde then
    Exit;
  Folder := ExpandConstant('{app}\bin');
  CloseTheIde(Folder + '\lumiStudio.exe');
  Waited := 0;
  Used := FileInUse(Folder);
  while (Used <> '') and (Waited < 120) do
  begin
    Sleep(1000);
    Waited := Waited + 1;
    Used := FileInUse(Folder);
  end;
  if Used = '' then
    Exit;
  Result := FmtMessage(CustomMessage('StillInUse'), [Used]);
  MsgBox(Result, mbError, MB_OK);
end;

function OthersIn(Root: Integer; const Key: String): Boolean;
var
  Names: TArrayOfString;
  I: Integer;
begin
  Result := False;
  if RegGetValueNames(Root, Key, Names) then
    for I := 0 to GetArrayLength(Names) - 1 do
      if (Names[I] <> '') and (CompareText(Names[I], 'LumiStudio.Unit.1') <> 0) then
        Result := True;
end;

{ no app has .pas, or this one has it already. Windows names none when it has several to ask about: they are looked for too }
function UnitsAreFree: Boolean;
var
  Answer: String;
  Size: Cardinal;
begin
  Size := 260;
  Answer := StringOfChar(#0, 260);
  if AssocQueryString(AssocIgnoreUnknown, AssocProgId, '.pas', '', Answer, Size) = 0 then
    Result := CompareText(Copy(Answer, 1, Pos(#0, Answer) - 1), 'LumiStudio.Unit.1') = 0
  else
    Result := (not RegQueryStringValue(HKCR, '.pas', '', Answer) or (Answer = '') or
      (CompareText(Answer, 'LumiStudio.Unit.1') = 0)) and
      not OthersIn(HKCR, '.pas\OpenWithProgids') and
      not OthersIn(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.pas\OpenWithProgids');
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID <> wpSelectTasks) or UnitTaskSet or WizardSilent then
    Exit;
  UnitTaskSet := True;
  { /TASKS= says all the tasks itself }
  if (ExpandConstant('{param:TASKS|?}') = '?') and not TaskAskedFor('!pasfiles') and not TaskChosenBefore('pasfiles') and
    UnitsAreFree then
    WizardSelectTasks('pasfiles');
end;

{ the app whose type this takes is noted in our ProgID, as TFileAssoc.Register does: removing ours gives it back }
procedure NoteReplacedApp(const Extension, ProgId: String);
var
  Current: String;
begin
  if not RegQueryStringValue(HKA, 'Software\Classes\' + Extension, '', Current) then
    Current := '';
  if CompareText(Current, ProgId) = 0 then
    Exit;
  if Current <> '' then
    RegWriteStringValue(HKA, 'Software\Classes\' + ProgId, 'ReplacedProgId', Current)
  else
    RegDeleteValue(HKA, 'Software\Classes\' + ProgId, 'ReplacedProgId');
end;

{ a file type this installation (or its Tools > Options) registered, as TFileAssoc.Unregister does: another app's stays }
procedure RemoveFileType(Root: Integer; const Extension, ProgId: String);
var
  Command, Current, Replaced, ExtensionKey, AppKey: String;
begin
  if not RegQueryStringValue(Root, 'Software\Classes\' + ProgId + '\shell\open\command', '', Command) or
    (Pos(Lowercase(ExpandConstant('"{app}\bin\lumiStudio.exe"')), Lowercase(Command)) <> 1) then
    Exit;
  ExtensionKey := 'Software\Classes\' + Extension;
  if RegQueryStringValue(Root, ExtensionKey, '', Current) and (CompareText(Current, ProgId) = 0) then
  begin
    if RegQueryStringValue(Root, 'Software\Classes\' + ProgId, 'ReplacedProgId', Replaced) and (Replaced <> '') and
      RegKeyExists(HKCR, Replaced) then
      RegWriteStringValue(Root, ExtensionKey, '', Replaced)
    else
      RegDeleteValue(Root, ExtensionKey, '');
  end;
  RegDeleteValue(Root, ExtensionKey + '\OpenWithProgids', ProgId);
  RegDeleteKeyIfEmpty(Root, ExtensionKey + '\OpenWithProgids');
  RegDeleteKeyIfEmpty(Root, ExtensionKey);
  AppKey := 'Software\Classes\Applications\lumiStudio.exe';
  RegDeleteValue(Root, AppKey + '\SupportedTypes', Extension);
  RegDeleteKeyIfEmpty(Root, AppKey + '\SupportedTypes');
  RegDeleteKeyIfEmpty(Root, AppKey);
  RegDeleteKeyIncludingSubkeys(Root, 'Software\Classes\' + ProgId);
end;

#sub FileTypeRemoval
  RemoveFileType(Root, '{#TypeExt[T]}', '{#TypeId[T]}');
#endsub
procedure RemoveFileTypes(Root: Integer);
begin
#for {T = 0; T < TypeCount; T++} FileTypeRemoval
end;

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
  if CurUninstallStep = usUninstall then
  begin
    RemoveFileTypes(HKEY_CURRENT_USER);
    if IsAdminInstallMode then
      RemoveFileTypes(HKEY_LOCAL_MACHINE);
  end;
  if CurUninstallStep = usPostUninstall then
    RemovePath(ExpandConstant('{app}\bin'));
end;
