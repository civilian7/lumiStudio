/// <summary>
///   Reads the list of programs that start at login. There is no function to change it.
/// </summary>
/// <remarks>
///   <code>
///   for var Item in TStartupPrograms.List do
///     Memo1.Lines.Add(Item.Name + ' ' + Item.FileName);
///   </code>
///
///   <para>What appears here: the <c>Run</c> keys of the registry and the startup folders, that is, most of what
///   Task Manager shows under "Startup apps". Scheduled tasks (<c>System.ScheduledTasks</c>), services
///   (<c>System.Services</c>), Store apps, the run-once <c>RunOnce</c> and what Group Policy starts do not
///   appear.</para>
///   <para>Reads the current user's entries and those for all users. Does not read other users'. Administrator
///   rights are not needed.</para>
/// </remarks>
unit System.Startup;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Where it is registered.</summary>
  TStartupPlace = (
    /// <summary>The current user's <c>Run</c> key.</summary>
    spUserRun,
    /// <summary>The <c>Run</c> key for all users.</summary>
    spMachineRun,
    /// <summary>The 32-bit <c>Run</c> key for all users (<c>WOW6432Node</c>).</summary>
    spMachineRun32,
    /// <summary>The current user's startup folder.</summary>
    spUserFolder,
    /// <summary>The startup folder for all users.</summary>
    spMachineFolder
  );

  /// <summary>One program that starts.</summary>
  TStartupProgram = record
    /// <summary>Name of the registry value or file (without extension).</summary>
    Name: string;
    Place: TStartupPlace;
    /// <summary>The registered command as it is. For a startup folder, the path of the file in it.</summary>
    Command: string;
    /// <summary>The executable: environment variables expanded and arguments removed; for a shortcut, the file it points
/// to. Empty if unknown.</summary>
    FileName: string;
    /// <summary>Whether it has not been turned off in Task Manager or Settings.</summary>
    /// <remarks>Reads where Windows records it (<c>StartupApproved</c>). The format is not in Microsoft's
    /// documentation.</remarks>
    Enabled: Boolean;

    /// <summary>Whether it starts for all users.</summary>
    function ForAllUsers: Boolean;
    /// <summary>Whether <c>FileName</c> exists now. Use it to find registrations left by removed programs.</summary>
    function FileExists: Boolean;
  end;

  /// <summary>Startup program query.</summary>
  TStartupPrograms = class
  public
    /// <summary>All of them. Raises an exception (<c>EOSError</c>) if some place could not be read.</summary>
    class function List: TArray<TStartupProgram>; static;

    /// <summary>Only the executable from a command: expands environment variables and removes quotes and
/// arguments.</summary>
    /// <remarks>For a path with spaces and no quotes, it checks, like Windows, whether such a file exists, starting
    /// from the shortest.</remarks>
    class function FileOf(const ACommand: string): string; static;
  end;

resourcestring
  SStartupFailed = '시작 프로그램을 읽지 못했습니다(%s): %s';

implementation

{$REGION 'uses'}
uses
  System.ComCalls,
  System.IOUtils,
  System.Lang,
  Winapi.Windows,
  Win32.Foundation,
  Win32.Storage.FileSystem,
  Win32.System.Com,
  Win32.System.Registry,
  Win32.UI.Shell;
{$ENDREGION}

const
  RUN_KEY = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RUN32_KEY = 'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run';
  APPROVED_KEY = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\';
  CLSID_SHELL_LINK: TGUID = '{00021401-0000-0000-C000-000000000046}';

type
  TRegValue = record
    Name: string;
    Kind: Cardinal;
    Data: TBytes;

    function Text: string;
  end;

function TRegValue.Text: string;
begin
  { 끝의 0 은 있을 수도 없을 수도 있다 }
  SetString(Result, PWideChar(Pointer(Data)), Length(Data) div SizeOf(WideChar));
  var Stop := Result.IndexOf(#0);
  if Stop >= 0 then
    Result := Result.Substring(0, Stop);
end;

procedure RaiseCode(const APlace: string; ACode: Cardinal);
begin
  var Error := EOSError.Create(SRes(@SStartupFailed, [APlace, SysErrorMessage(Integer(ACode)).Trim]));
  Error.ErrorCode := ACode;
  raise Error;
end;

{ 키가 없으면 빈 배열이다: 등록한 것이 없다는 뜻이다. 읽지 못한 것은 예외다. }
function ValuesOf(ARoot: HKEY; const AKey: string): TArray<TRegValue>;
begin
  Result := nil;
  var Key: HKEY := 0;
  var Code: Cardinal := RegOpenKeyExW(ARoot, PWideChar(AKey), 0, KEY_READ or KEY_WOW64_64KEY, Key);
  if (Code = ERROR_FILE_NOT_FOUND) or (Code = ERROR_PATH_NOT_FOUND) then
    Exit;
  if Code <> ERROR_SUCCESS then
    RaiseCode(AKey, Code);

  try
    var Position: Cardinal := 0;
    var Data: TBytes;
    SetLength(Data, 4096);
    while True do
    begin
      { 레지스트리 값 이름은 16383 자까지다 }
      var Name: array[0..16383] of WideChar;
      var NameLength: Cardinal := Length(Name);
      var Size: Cardinal := Length(Data);
      var Item: TRegValue;
      Code := RegEnumValueW(Key, Position, @Name[0], @NameLength, nil, @Item.Kind, PByte(Data), @Size);
      if Code = ERROR_NO_MORE_ITEMS then
        Break;
      if Code = ERROR_MORE_DATA then
      begin
        SetLength(Data, Length(Data) * 2);
        Continue;
      end;
      if Code <> ERROR_SUCCESS then
        RaiseCode(AKey, Code);

      SetString(Item.Name, PWideChar(@Name[0]), NameLength);
      Item.Data := Copy(Data, 0, Size);
      Result := Result + [Item];
      Inc(Position);
    end;
  finally
    RegCloseKey(Key);
  end;
end;

{ 작업 관리자가 꺼 둔 것은 첫 바이트가 홀수다. 적힌 것이 없으면 켜져 있다. }
function IsEnabled(const AApproved: TArray<TRegValue>; const AName: string): Boolean;
begin
  for var Item in AApproved do
  begin
    if SameText(Item.Name, AName) and (Length(Item.Data) > 0) then
      Exit(not Odd(Item.Data[0]));
  end;
  Result := True;
end;

function Expanded(const AText: string): string;
begin
  Result := AText;
  var Count := ExpandEnvironmentStringsW(PWideChar(AText), nil, 0);
  if Count = 0 then
    Exit;
  var Buffer: TArray<WideChar>;
  SetLength(Buffer, Count);
  if ExpandEnvironmentStringsW(PWideChar(AText), PWideChar(Pointer(Buffer)), Count) > 0 then
    Result := PWideChar(Pointer(Buffer));
end;

function ProgramFileOf(const ACommand: string): string;
begin
  var Command := Expanded(ACommand).Trim;
  if Command.StartsWith('"') then
  begin
    var Stop := Command.IndexOf('"', 1);
    Exit(if Stop > 0 then Command.Substring(1, Stop - 1) else Command.Substring(1));
  end;

  var Position := Command.IndexOf(' ');
  while Position > 0 do
  begin
    var Candidate := Command.Substring(0, Position);
    if System.SysUtils.FileExists(Candidate) then
      Exit(Candidate);
    if System.SysUtils.FileExists(Candidate + '.exe') then
      Exit(Candidate + '.exe');
    Position := Command.IndexOf(' ', Position + 1);
  end;
  if System.SysUtils.FileExists(Command) then
    Exit(Command);
  { 있는 파일이 없다: 첫 .exe 까지가 등록한 사람이 뜻한 것이다 }
  Position := Command.ToLower.IndexOf('.exe');
  if Position > 0 then
    Exit(Command.Substring(0, Position + 4));
  Position := Command.IndexOf(' ');
  Result := if Position > 0 then Command.Substring(0, Position) else Command;
end;

procedure AddRun(var AItems: TArray<TStartupProgram>; ARoot: HKEY; const AKey, AApprovedKey: string; APlace: TStartupPlace);
begin
  var Approved := ValuesOf(ARoot, APPROVED_KEY + AApprovedKey);
  for var Value in ValuesOf(ARoot, AKey) do
  begin
    if not (Value.Kind in [REG_SZ, REG_EXPAND_SZ]) or (Value.Text.Trim = '') then
      Continue;
    var Item: TStartupProgram;
    Item.Name := Value.Name;
    Item.Place := APlace;
    Item.Command := Value.Text;
    Item.FileName := ProgramFileOf(Item.Command);
    Item.Enabled := IsEnabled(Approved, Value.Name);
    AItems := AItems + [Item];
  end;
end;

{ 바로 가기가 가리키는 파일. 없어진 파일을 찾아 나서지는 않는다(IShellLink.Resolve 를 부르지 않음). }
function TargetOf(const ALink: string): string;
begin
  var Target := '';
  InCom(
    procedure
    begin
      var Link: IShellLinkW := nil;
      if CoCreateInstance(CLSID_SHELL_LINK, nil, CLSCTX_INPROC_SERVER, IShellLinkW, Link) < 0 then
        Exit;
      if (Link as IPersistFile).Load(PWideChar(ALink), STGM_READ) < 0 then
        Exit;
      var Buffer: array[0..MAX_PATH] of WideChar;
      var Found: WIN32_FIND_DATAW;
      Buffer[0] := #0;
      if Link.GetPath(@Buffer[0], Length(Buffer), Found, 0) = S_OK then
        Target := PWideChar(@Buffer[0]);
    end);
  Result := Target;
end;

procedure AddFolder(var AItems: TArray<TStartupProgram>; ARoot: HKEY; const AFolderId: TGUID; APlace: TStartupPlace);
begin
  var Raw: PWideChar := nil;
  var Code := SHGetKnownFolderPath(AFolderId, 0, 0, Raw);
  var Folder := string(Raw);
  CoTaskMemFree(Raw);
  if Code < 0 then
    RaiseCode('Startup', Cardinal(Code));
  if not TDirectory.Exists(Folder) then
    Exit;

  var Approved := ValuesOf(ARoot, APPROVED_KEY + 'StartupFolder');
  for var Path in TDirectory.GetFiles(Folder) do
  begin
    var Name := ExtractFileName(Path);
    if SameText(Name, 'desktop.ini') then
      Continue;
    var Item: TStartupProgram;
    Item.Name := ChangeFileExt(Name, '');
    Item.Place := APlace;
    Item.Command := Path;
    Item.FileName := if SameText(ExtractFileExt(Name), '.lnk') then TargetOf(Path) else Path;
    Item.Enabled := IsEnabled(Approved, Name);
    AItems := AItems + [Item];
  end;
end;

{$REGION 'TStartupProgram'}
function TStartupProgram.ForAllUsers: Boolean;
begin
  Result := Place in [spMachineRun, spMachineRun32, spMachineFolder];
end;

function TStartupProgram.FileExists: Boolean;
begin
  if FileName = '' then
    Exit(False);
  if FileName.Contains('\') then
    Exit(System.SysUtils.FileExists(FileName));

  { 폴더 없이 적은 것(rundll32.exe)은 Windows 처럼 PATH 에서 찾는다 }
  var FilePart: PWideChar := nil;
  Result := SearchPathW(nil, PWideChar(FileName), '.exe', 0, nil, @FilePart) > 0;
end;
{$ENDREGION}

{$REGION 'TStartupPrograms'}
class function TStartupPrograms.List: TArray<TStartupProgram>;
begin
  Result := nil;
  AddRun(Result, HKEY_CURRENT_USER, RUN_KEY, 'Run', spUserRun);
  AddRun(Result, HKEY_LOCAL_MACHINE, RUN_KEY, 'Run', spMachineRun);
  AddRun(Result, HKEY_LOCAL_MACHINE, RUN32_KEY, 'Run32', spMachineRun32);
  AddFolder(Result, HKEY_CURRENT_USER, FOLDERID_Startup, spUserFolder);
  AddFolder(Result, HKEY_LOCAL_MACHINE, FOLDERID_CommonStartup, spMachineFolder);
end;

class function TStartupPrograms.FileOf(const ACommand: string): string;
begin
  Result := ProgramFileOf(ACommand);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  StartupResStrings: array[0..0] of TResStringItem;

initialization
  StartupResStrings[0].Res := @SStartupFailed; StartupResStrings[0].Name := 'SStartupFailed';
  RegisterLangStrings('System.Startup', StartupResStrings);

finalization
  UnregisterLangStrings(StartupResStrings);

end.
