unit LumiStudioInstaller;

{ lumiStudio's own Setup: what its installer does beyond copying files. The uninstaller undoes all of it from the log.

  LUMI_SETUP_TEST (build-installer.ps1 -Test): every name it registers is another, so that it can be tried beside an
  installed lumi; the script gives it another AppId. }

interface

{$REGION 'uses'}
uses
  Setup.Install;
{$ENDREGION}

type
  TLumiStudioInstaller = class(TInstaller)
  strict private
    { the update of a running lumiStudio: FinishUpdate (IdeShell.pas) starts Setup with /VERYSILENT and
      /RESTARTAPPLICATIONS }
    function AskedByTheIde: Boolean;
  strict protected
    procedure DefineTasks; override;
    procedure AfterFiles; override;
    function KeepsOldFile(const ARelative: string): Boolean; override;
  public
    procedure Finish(AStart: Boolean); override;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils, Setup.Common, Setup.Dialogs, Setup.Extras, Setup.InUse, Setup.Shell, Setup.Texts;
{$ENDREGION}

const
  {$IFDEF LUMI_SETUP_TEST}
  ShortcutName = 'lumiStudio update test';
  ProgIds = 'LumiUpdateTest.';
  ExtensionPrefix = '.ltest';
  {$ELSE}
  ShortcutName = 'lumiStudio';
  ProgIds = 'LumiStudio.';
  ExtensionPrefix = '.';
  {$ENDIF}
  FilesTask = 'lumifiles';
  UnitsTask = 'pasfiles';
  DesktopTask = 'desktopicon';
  PathTask = 'addpath';

type
  TStudioFileType = record
    Extension, ProgId: string;
    { a resource of lumiStudio.exe }
    Icon: Integer;
    Korean, English, Task: string;
  end;

const
  { the types lumiStudio opens: the same as FileAssociations (source\ide\IdeSettings.pas), which Tools > Options
    registers - tests\installer\filetypes.py compares the two }
  FileTypes: array[0..5] of TStudioFileType = (
    (Extension: 'lumiproj'; ProgId: 'Project.1'; Icon: -101; Korean: 'lumiStudio 프로젝트'; English: 'lumiStudio Project'; Task: FilesTask),
    (Extension: 'lumigroup'; ProgId: 'ProjectGroup.1'; Icon: -102; Korean: 'lumiStudio 프로젝트 그룹'; English: 'lumiStudio Project Group'; Task: FilesTask),
    (Extension: 'fpr'; ProgId: 'Program.1'; Icon: -103; Korean: '프로그램 소스'; English: 'Program Source'; Task: FilesTask),
    (Extension: 'fpk'; ProgId: 'Package.1'; Icon: -104; Korean: '패키지 소스'; English: 'Package Source'; Task: FilesTask),
    (Extension: 'pas'; ProgId: 'Unit.1'; Icon: -105; Korean: '파스칼 유닛'; English: 'Pascal Unit'; Task: UnitsTask),
    (Extension: 'form'; ProgId: 'Form.1'; Icon: -106; Korean: '폼'; English: 'Form'; Task: FilesTask));

function AssocQueryStringW(AFlags: DWORD; AWhat: Integer; AAssoc, AExtra, AAnswer: PWideChar; var ASize: DWORD): HRESULT; stdcall;
  external 'shlwapi.dll';

{ another app is offered for the type }
function OthersIn(ARoot: HKEY; const AKey, AOwn: string): Boolean;
begin
  Result := False;
  for var Name in RegValueNames(ARoot, AKey) do
    Result := Result or ((Name <> '') and not SameText(Name, AOwn));
end;

{ no app has .pas, or this one has it already. Windows names none when it has several to ask about: they are looked for
  too }
function UnitsAreFree: Boolean;
const
  AssocIgnoreUnknown = $400;
  AssocProgId = 20;
var
  Answer: array[0..259] of Char;
begin
  var Extension := ExtensionPrefix + 'pas';
  var Own := ProgIds + 'Unit.1';
  var Size: DWORD := Length(Answer);
  if AssocQueryStringW(AssocIgnoreUnknown, AssocProgId, PChar(Extension), nil, Answer, Size) = S_OK then
    Exit(SameText(Answer, Own));
  var Current: string;
  Result := (not RegReadText(HKEY_CLASSES_ROOT, Extension, '', Current) or (Current = '') or SameText(Current, Own)) and
    not OthersIn(HKEY_CLASSES_ROOT, Extension + '\OpenWithProgids', Own) and
    not OthersIn(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\' + Extension +
      '\OpenWithProgids', Own);
end;

procedure TLumiStudioInstaller.DefineTasks;
begin
  var Shortcuts := SetupText(txShortcuts);
  var Types := InLanguage('파일 연결:', 'File associations:');
  AddTask(PathTask, InLanguage('lumi 를 PATH 에 추가(&P)', 'Add lumi to the &PATH'), Shortcuts, True);
  AddTask(DesktopTask, SetupText(txDesktopIcon), Shortcuts, True);
  { an update shows no tasks: a type its user never saw offered does not come by itself }
  AddTask(FilesTask, InLanguage('lumiStudio 파일을 lumiStudio로 열기(.lumiproj, .lumigroup, .fpr, .fpk, .form)(&O)',
    '&Open lumiStudio files with lumiStudio (.lumiproj, .lumigroup, .fpr, .fpk, .form)'), Types, True, True);
  { .pas is Delphi's too: selected only where no app has it }
  AddTask(UnitsTask, InLanguage('파스칼 유닛을 lumiStudio로 열기(.pas)(&U)', 'Open Pascal &units with lumiStudio (.pas)'), Types,
    not Options.Silent and UnitsAreFree, True);
end;

procedure TLumiStudioInstaller.AfterFiles;
begin
  AddShortcut(GroupDir, ShortcutName, ProgramFile, AppDir);
  AddShortcut(GroupDir, 'lumiIcons', AppDir + '\bin\lumiIcons.exe', AppDir);
  AddShortcut(GroupDir, Format(SetupText(txUninstallShortcut), [AppName]), Uninstaller, AppDir);
  if HasTask(DesktopTask) then
    AddShortcut(DesktopDir, ShortcutName, ProgramFile, AppDir);
  { lumi from any prompt }
  AddPath(AppDir + '\bin', PathTask);
  for var Item in FileTypes do
  begin
    var FileType: TFileType;
    FileType.Extension := ExtensionPrefix + Item.Extension;
    FileType.ProgId := ProgIds + Item.ProgId;
    FileType.Name := InLanguage(Item.Korean, Item.English);
    FileType.ProgramFile := ProgramFile;
    FileType.Command := Format('"%s" "%%1"', [ProgramFile]);
    FileType.Icon := Format('"%s",%d', [ProgramFile, Item.Icon]);
    { an update does not write them again: what the user changed since (Tools > Options) stays }
    AddFileType(FileType, HasTask(Item.Task) and (not Options.Silent or IsNamed(Item.Task)));
  end;
end;

{ a sample may be its user's work by now }
function TLumiStudioInstaller.KeepsOldFile(const ARelative: string): Boolean;
begin
  Result := PathStartsWith(ARelative, 'samples\');
end;

function TLumiStudioInstaller.AskedByTheIde: Boolean;
begin
  Result := Options.Silent and (Options.RestartApplications = chYes);
end;

procedure TLumiStudioInstaller.Finish(AStart: Boolean);
begin
  inherited;
  { also when the IDE had ended by itself, and when the update failed: the version before is there again. Not when it still
    runs, or runs again }
  if AskedByTheIde and FileThere(ProgramFile) and (Length(TFileUsers.Busy([ProgramFile])) = 0) then
    StartAsUser(ProgramFile, '', AppDir);
  { its user asked for the update in the IDE, and waits for it }
  if AskedByTheIde and (Problem <> '') then
    ShowText('lumiStudio', InLanguage('lumiStudio를 업데이트하지 못했습니다.', 'lumiStudio was not updated.') + sLineBreak + sLineBreak +
      Problem, diError);
end;

initialization
  InstallerClass := TLumiStudioInstaller;
end.
