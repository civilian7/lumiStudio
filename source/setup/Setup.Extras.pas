unit Setup.Extras;

{ What an installation adds to Windows for all programs, and what an uninstallation takes away without touching what
  became another's since: an entry of PATH, and a file type (as TFileAssoc.Register and Unregister of System.FileAssoc
  write it: the program's own "File types" option and the installer undo each other's work). In the uninstall log they
  are records of lumi's own. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, Setup.Undo;
{$ENDREGION}

const
  PathRecord = 'Lumi.PathEntry';
  FileTypeRecord = 'Lumi.FileType';

type
  TFileType = record
    { '.md', 'LumiMD.Document.1' }
    Extension, ProgId: string;
    { as Explorer shows it }
    Name: string;
    { the program that opens it, its command ("program" "%1") and its icon ("program",0) }
    ProgramFile, Command, Icon: string;
  end;

{ ADir at the end of PATH (the user's or the machine's); False: it is there already }
function AddToPath(AUndo: TUndo; ARoot: HKEY; const ADir: string): Boolean;
procedure RegisterFileType(AUndo: TUndo; ARoot: HKEY; const AType: TFileType);
{ a record of these undone: its strings. False: not one of these }
function UndoExtra(const ATexts: TArray<string>): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Setup.Common, Setup.Log;
{$ENDREGION}

const
  Classes = 'Software\Classes\';
  Applications = Classes + 'Applications\';
  ReplacedValue = 'ReplacedProgId';

{ LUMI_SETUP_TEST: beside an installed program its keys are not touched }
function ApplicationKey(const AProgram: string): string;
begin
  Result := Applications + {$IFDEF LUMI_SETUP_TEST}'lumiUpdateTest.exe'{$ELSE}ExtractFileName(AProgram){$ENDIF};
end;

function EnvironmentKey(ARoot: HKEY): string;
begin
  {$IFDEF LUMI_SETUP_TEST}
  Result := 'Software\LumiUpdateTest\Environment';
  {$ELSE}
  Result := if ARoot = HKEY_LOCAL_MACHINE then 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment' else 'Environment';
  {$ENDIF}
end;

function AddToPath(AUndo: TUndo; ARoot: HKEY; const ADir: string): Boolean;
begin
  var Paths: string;
  var Kind: DWORD;
  var Data: TBytes;
  { a PATH that is there but is no text is left alone }
  if not RegReadText(ARoot, EnvironmentKey(ARoot), 'Path', Paths) and
    RegReadRaw(ARoot, EnvironmentKey(ARoot), 'Path', Kind, Data) then
    Exit(False);
  for var Entry in Paths.Split([';']) do
    if PathSame(RemoveBackslash(Entry), RemoveBackslash(ADir)) then
      Exit(False);
  AUndo.SetValue(ARoot, EnvironmentKey(ARoot), 'Path', REG_EXPAND_SZ,
    TextData(if Paths = '' then ADir else if Paths.EndsWith(';') then Paths + ADir else Paths + ';' + ADir));
  LogFmt('Added to PATH: %s', [ADir]);
  Result := True;
end;

procedure RemoveFromPath(ARoot: HKEY; const ADir: string);
begin
  var Kind: DWORD;
  var Data: TBytes;
  var Paths: string;
  if not RegReadRaw(ARoot, EnvironmentKey(ARoot), 'Path', Kind, Data) or
    not RegReadText(ARoot, EnvironmentKey(ARoot), 'Path', Paths) then
    Exit;
  var Kept: TArray<string> := nil;
  var Found := False;
  { the other entries as they are, empty ones too; one entry of ours }
  for var Entry in Paths.Split([';']) do
    if not Found and PathSame(RemoveBackslash(Entry), RemoveBackslash(ADir)) then
      Found := True
    else
      Kept := Kept + [Entry];
  if Found then
  begin
    if string.Join(';', Kept) = '' then
      RegDeleteValueOf(ARoot, EnvironmentKey(ARoot), 'Path')
    else
      RegWriteRaw(ARoot, EnvironmentKey(ARoot), 'Path', Kind, TextData(string.Join(';', Kept)));
    LogFmt('Removed from PATH: %s', [ADir]);
  end;
end;

procedure RegisterFileType(AUndo: TUndo; ARoot: HKEY; const AType: TFileType);
begin
  var ExtensionKey := Classes + AType.Extension;
  var ProgIdKey := Classes + AType.ProgId;
  { the app whose type this takes is noted in ours: removing ours gives it back }
  var Current: string;
  RegReadText(ARoot, ExtensionKey, '', Current);
  if not SameText(Current, AType.ProgId) then
    if Current <> '' then
      AUndo.SetText(ARoot, ProgIdKey, ReplacedValue, Current)
    else
      AUndo.DeleteValue(ARoot, ProgIdKey, ReplacedValue);
  AUndo.SetText(ARoot, ExtensionKey, '', AType.ProgId);
  AUndo.SetText(ARoot, ExtensionKey + '\OpenWithProgids', AType.ProgId, '');
  AUndo.SetText(ARoot, ProgIdKey, '', AType.Name);
  AUndo.SetText(ARoot, ProgIdKey + '\DefaultIcon', '', AType.Icon);
  AUndo.SetText(ARoot, ProgIdKey + '\shell\open\command', '', AType.Command);
  AUndo.SetText(ARoot, ApplicationKey(AType.ProgramFile) + '\SupportedTypes', AType.Extension, '');
end;

procedure RemoveFileType(ARoot: HKEY; const AExtension, AProgId, AProgram: string);
begin
  var ProgIdKey := Classes + AProgId;
  var Command: string;
  { another installation of the program took it over: its own }
  if (AProgId = '') or (AExtension = '') or not RegReadText(ARoot, ProgIdKey + '\shell\open\command', '', Command) or
    not PathStartsWith(Command, '"' + AProgram + '"') then
    Exit;
  var ExtensionKey := Classes + AExtension;
  var Current: string;
  if RegReadText(ARoot, ExtensionKey, '', Current) and SameText(Current, AProgId) then
  begin
    var Replaced: string;
    if RegReadText(ARoot, ProgIdKey, ReplacedValue, Replaced) and (Replaced <> '') and RegKeyThere(HKEY_CLASSES_ROOT, Replaced) then
      RegWriteRaw(ARoot, ExtensionKey, '', REG_SZ, TextData(Replaced))
    else
      RegDeleteValueOf(ARoot, ExtensionKey, '');
  end;
  RegDeleteValueOf(ARoot, ExtensionKey + '\OpenWithProgids', AProgId);
  RegDeleteKeyIfEmpty(ARoot, ExtensionKey + '\OpenWithProgids');
  RegDeleteKeyIfEmpty(ARoot, ExtensionKey);
  var AppKey := ApplicationKey(AProgram);
  RegDeleteValueOf(ARoot, AppKey + '\SupportedTypes', AExtension);
  RegDeleteKeyIfEmpty(ARoot, AppKey + '\SupportedTypes');
  RegDeleteKeyIfEmpty(ARoot, AppKey);
  RegDeleteTreeOf(ARoot, ProgIdKey);
  LogFmt('Removed file type: %s (%s)', [AExtension, AProgId]);
end;

function UndoExtra(const ATexts: TArray<string>): Boolean;
begin
  Result := True;
  if (Length(ATexts) >= 3) and (ATexts[0] = PathRecord) then
    RemoveFromPath(RootOf(ATexts[1]), ATexts[2])
  else if (Length(ATexts) >= 5) and (ATexts[0] = FileTypeRecord) then
  begin
    { a user's own registration (the program's options) too, when the installation was for all users }
    RemoveFileType(HKEY_CURRENT_USER, ATexts[2], ATexts[3], ATexts[4]);
    if RootOf(ATexts[1]) <> HKEY_CURRENT_USER then
      RemoveFileType(RootOf(ATexts[1]), ATexts[2], ATexts[3], ATexts[4]);
  end
  else
    Result := False;
end;

end.
