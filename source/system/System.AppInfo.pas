unit System.AppInfo;

{ The application's identity and folders, for every unit of a program: a console tool, a service, the data and
  rtl units below the screen. TApplication (Vcl.Base.Forms) shows the same: Application.Title is TAppInfo.Title,
  Application.Paths is TAppInfo.Paths - one rule for the whole program (2026-12-21; System.Global had a second one,
  portable by default and with "data" both the shipped files and, through TAppPaths, the portable settings).

  TAppPaths, the folders:
    Config     %APPDATA%\Company\App       roaming: settings
    Data       %LOCALAPPDATA%\Company\App  this machine: window positions, the user's data
    Cache      Data\Cache, Logs  Data\Logs
    Machine    %PROGRAMDATA%\Company\App   for every user (administrators)
    Resources  <exe>\data                  what the application ships, read only (themes, highlighters, languages)
  On Linux the folders are XDG's: ~/.config (XDG_CONFIG_HOME), ~/.local/share (XDG_DATA_HOME), ~/.cache for Cache,
  /var/lib for Machine.
  A file named "portable" next to the executable keeps the writable ones in a "userdata" folder beside it (not in
  "data": that is Resources); LUMI_APP_ROOT does the same for any folder (tests).

  The settings files (a settings class's name.json, config.json, state.json) can live elsewhere: the place the user
  chose (TSettingsLocations.Change, System.Settings) is written down in a small file and found again at the next
  start. Only those files go there; the folders above stay what they are, so no other file of the application is
  left behind by a choice. The first of these that is there decides:
    1. LUMI_APP_ROOT                              nothing can be chosen
    2. <LocalAppData>\Company\App\settings.<hash of the executable's folder>.location
                                                  this user's choice for this copy of the application
    3. <exe>\App.location                         for everyone who runs this copy; an application may ship it
    4. <exe>\portable                             userdata, as ever
    5. <LocalAppData>\Company\App\settings.location   this user's choice for the copies that have none of 2-4
    6. the user's folders
  A file that cannot be read, or that names a folder that is not there, is a problem (SettingsProblem) and never
  skipped: going on to the next one would start with empty settings and save them. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  { where the settings files are }
  TSettingsLocation = (
    { the user's folders: Config, and Data for state.json (the default) }
    slUser,
    { beside the executable, as App.settings.json: settings.json there is what the application ships }
    slExe,
    { <exe>\config }
    slExeConfig,
    { <exe>\userdata, as with a "portable" file }
    slUserData,
    { a folder the user chose, as App.settings.json (applications may share it) }
    slCustom,
    { under LUMI_APP_ROOT; it cannot be chosen, or left }
    slAppRoot);

  { the settings' place cannot be used, or cannot be changed }
  ESettingsLocation = class(Exception);

  { one place: its folders and the names of the files in it }
  TSettingsPlace = record
    Location: TSettingsLocation;
    { state.json has its own folder in the user's folders and in userdata }
    Folder, StateFolder: string;
    { before every file's name, in a folder that is not the settings' alone }
    Prefix: string;
    { the file of the settings called AName ("settings", "config") }
    function FileOf(const AName: string): string;
    function StateFile: string;
  end;

  /// <summary>Where the program keeps its files: the data folder, config, cache and log folders of the user.
  ///   <c>Application.Paths.Data</c> is where to save the program's own data.</summary>
  /// <remarks>A folder is not made until something makes it (<c>ForceDirectories</c>). With a <c>portable</c> file
  ///   beside the program, or <c>LUMI_APP_ROOT</c> set, the writable folders are under that one folder.</remarks>
  TAppPaths = class
  strict private
    FFolder, FExeDir, FRoot: string;
    FPortable: Boolean;
    { the settings' place, read on first use and by RefreshSettings; any thread asks for it }
    FPlace: TSettingsPlace;
    FPlaceKnown: Boolean;
    FProblem: string;
    FLock: TRTLCriticalSection;
    procedure ResolveSettings(out APlace: TSettingsPlace; out AProblem: string);
    function GetPlace: TSettingsPlace;
    function GetSettingsFolder: string;
    function GetSettingsLocation: TSettingsLocation;
    function GetSettingsProblem: string;
  public
    { ACompany may be empty: then the folders are just AName }
    constructor Create(const ACompany, AName: string);
    destructor Destroy; override;
    { the folders of another name (TAppInfo when Title or Company changes) }
    procedure Rename(const ACompany, AName: string);
    /// <summary>The folder of the user's settings files (roaming application data).</summary>
    function Config: string;
    /// <summary>The folder to save the program's data in, per user (local application data).</summary>
    function Data: string;
    /// <summary>The folder for files that can be made again (Data\Cache).</summary>
    function Cache: string;
    /// <summary>The folder for log files (Data\Logs).</summary>
    function Logs: string;
    /// <summary>The folder shared by all users of the computer (public application data).</summary>
    function Machine: string;
    /// <summary>The user's Documents folder.</summary>
    function Documents: string;
    /// <summary>The folder of the program file; it may not be writable.</summary>
    function ExeDir: string;
    { the files the application ships beside its executable: <exe>\data }
    function Resources: string;
    { portable (a "portable" file next to the executable) }
    property Portable: Boolean read FPortable;
    { the folder the writable ones are under when portable or LUMI_APP_ROOT is set, else '' }
    property Root: string read FRoot;

    { where the settings files are now, and their folder (for a settings window) }
    property SettingsLocation: TSettingsLocation read GetSettingsLocation;
    property SettingsFolder: string read GetSettingsFolder;
    { why they cannot be reached ('' when they can): the chosen folder is not there (a drive taken out), or the file
      that names it is damaged. SettingsFile and StateFile raise then }
    property SettingsProblem: string read GetSettingsProblem;
    { the file of the settings called AName; raises ESettingsLocation when there is a SettingsProblem }
    function SettingsFile(const AName: string): string;
    { the windows' places }
    function StateFile: string;

    { For TSettingsLocations (System.Settings), which changes the place: }
    { read again where the settings are (another copy of the application may have moved them) }
    procedure RefreshSettings;
    property Place: TSettingsPlace read GetPlace;
    { another place; raises ESettingsLocation for a folder that cannot be one }
    function PlaceOf(ALocation: TSettingsLocation; const AFolder: string): TSettingsPlace;
    { the files that name the place: 3, 2 and 5 of the list above }
    function ExeRecordFile: string;
    function CopyRecordFile: string;
    function UserRecordFile: string;
    { what such a file says for APlace; AForThisCopy: CopyRecordFile's }
    function RecordText(const APlace: TSettingsPlace; AForThisCopy: Boolean): string;
  end;

  { Where this program was built from (lumi build puts it in): the commit of its sources. All empty for a program that
    git did not follow, or that has "buildInfo": false in its project file }
  TAppBuild = record
    { git's name of the commit, 40 digits }
    Commit: string;
    { the sources were not all as in the commit }
    Modified: Boolean;
    { when, UTC; 0 not known }
    Time: TDateTime;
    { the commit's first 8 digits, a + after them when Modified; '' not known }
    function ShortCommit: string;
    { 1a2b3c4d+, 2026-12-27 05:30 UTC; '' not known }
    function ToString: string;
  end;

  { The application's identity and folders. Title and Company name the folders; Paths follows them when they
    change (TApplication refuses the change once settings are loaded from those folders). }
  TAppInfo = class sealed
  strict private
    class var
      FCompany: string;
      FPaths: TAppPaths;
      FShuttingDown: Boolean;
      FTitle: string;

    class destructor Destroy;
    class procedure IdentityChanged; static;
    class function GetPaths: TAppPaths; static;
    class function GetTitle: string; static;
    class procedure SetCompany(const AValue: string); static;
    class procedure SetTitle(const AValue: string); static;
  public
    const
      { the string resource with the title the build put in (.lumiproj "title"; Delphi's Project Options >
        Application > Title) }
      TitleResource = 64000;
      { the one with where it was built from: commit|modified|time }
      BuildResource = 64001;

    { the application's name: set, else the title the build put in, else the executable's name }
    class property Title: string read GetTitle write SetTitle;
    { its publisher; may be empty }
    class property Company: string read FCompany write SetCompany;
    class property Paths: TAppPaths read GetPaths;
    { which sources this program is made of }
    class function Build: TAppBuild; static;
    { the application is ending (TApplication sets it when its message loop is over): work queued for the main
      thread is dropped instead of run on what is being freed }
    class property ShuttingDown: Boolean read FShuttingDown write FShuttingDown;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.IOUtils;
{$ENDREGION}

const
  { what a .location file calls each place (slAppRoot is never written) }
  LocationNames: array[slUser..slCustom] of string = ('user', 'exe', 'config', 'userdata', 'folder');
  MaxRecordSize = 4096;
  { the files' names and a temporary one's tail still fit in MAX_PATH }
  MaxFolderLength = 180;

{$REGION 'TSettingsPlace'}
function TSettingsPlace.FileOf(const AName: string): string;
begin
  Result := $'{Folder}{PathDelim}{Prefix}{AName}.json';
end;

function TSettingsPlace.StateFile: string;
begin
  Result := $'{StateFolder}{PathDelim}{Prefix}state.json';
end;
{$ENDREGION}

{ the folders the application's own are in: its settings', this machine's data }
function ConfigBase: string;
begin
{$IFDEF MSWINDOWS}
  Result := TPath.GetHomePath;
{$ELSE}
  Result := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if not Result.StartsWith('/') then
    Result := TPath.Combine(TPath.GetHomePath, '.config');
{$ENDIF}
end;

function DataBase: string;
begin
{$IFDEF MSWINDOWS}
  Result := TPath.GetCachePath;
{$ELSE}
  Result := GetEnvironmentVariable('XDG_DATA_HOME');
  if not Result.StartsWith('/') then
    Result := TPath.Combine(TPath.GetHomePath, '.local/share');
{$ENDIF}
end;

{ a chosen folder in its one spelling, or why it cannot be one }
function PlainFolder(const AFolder: string; out AResult, AProblem: string): Boolean;
{$IFDEF MSWINDOWS}
begin
  AResult := ExcludeTrailingPathDelimiter(AFolder.Replace('/', '\'));
  AProblem := '';
  var OnDrive := (Length(AResult) >= 2) and CharInSet(AResult[1], ['A'..'Z', 'a'..'z']) and (AResult[2] = ':');
  var OnServer := AResult.StartsWith('\\') and not AResult.StartsWith('\\?') and not AResult.StartsWith('\\.');
  if Length(UnicodeString(AResult)) > MaxFolderLength then
    AProblem := $'the folder''s path is longer than {MaxFolderLength} characters'
  else if OnDrive and (Length(AResult) = 2) then
    AProblem := $'"{AFolder}" is a whole drive, not a folder: any disk put there would be taken for it'
  else if not OnServer and not (OnDrive and (AResult[3] = '\')) then
    AProblem := $'"{AFolder}" is not a full path (C:\Folder or \\server\share)';
  if AProblem = '' then
  begin
    var Parts := Copy(AResult, 3, MaxInt).Split(['\']);
    if OnServer and (Length(Parts) < 2) then
      AProblem := $'"{AFolder}" is not a full path (C:\Folder or \\server\share)';
    { the part before the drive's first backslash is empty }
    for var I := (if OnDrive then 1 else 0) to High(Parts) do
    begin
      { "." and ".." too: a name does not end with a dot or a space }
      if (Parts[I] = '') or Parts[I].EndsWith('.') or Parts[I].EndsWith(' ') then
        AProblem := $'"{AFolder}" is not a plain path';
      for var Ch in Parts[I] do
        if (Ch < ' ') or CharInSet(Ch, [':', '*', '?', '"', '<', '>', '|']) then
          AProblem := $'"{AFolder}" is not a plain path';
    end;
  end;
  Result := AProblem = '';
end;
{$ELSE}
begin
  AResult := ExcludeTrailingPathDelimiter(AFolder);
  AProblem := '';
  if Length(AResult) > MaxFolderLength then
    AProblem := $'the folder''s path is longer than {MaxFolderLength} characters'
  else if not AResult.StartsWith('/') or (AResult = '/') then
    AProblem := $'"{AFolder}" is not a full path (/folder)'
  else
    for var Part in Copy(AResult, 2, MaxInt).Split(['/']) do
      if (Part = '') or (Part = '.') or (Part = '..') or (Part.IndexOfAny([#10, #13, #0]) >= 0) then
        AProblem := $'"{AFolder}" is not a plain path';
  Result := AProblem = '';
end;
{$ENDIF}

{ a small text file whole; another program may be replacing it at this moment }
function ReadRecord(const AFileName: string): string;
begin
  for var Attempt := 1 to 5 do
    try
      var Bytes := TFile.ReadAllBytes(AFileName);
      if Length(Bytes) > MaxRecordSize then
        raise ESettingsLocation.Create('it is too long');
      var BomLength := if (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF) then 3
        else 0;
      Exit(TEncoding.UTF8.GetString(Bytes, BomLength, Length(Bytes) - BomLength));
    except
      on E: ESettingsLocation do
        raise;
      on E: Exception do
        if Attempt = 5 then
          raise
        else
          Sleep(20);
    end;
end;

{ FNV-1a: the same folder gives the same name in every build }
function FolderHash(const AFolder: string): string;
begin
  var Hash: UInt64 := UInt64($CBF29CE484222325);
  for var Value in TEncoding.UTF8.GetBytes(AFolder.ToLower) do
  begin
    Hash := Hash xor Value;
    {$PUSH}{$Q-}{$R-}
    Hash := Hash * UInt64($100000001B3);
    {$POP}
  end;
  Result := IntToHex(Int64(Hash), 16);
end;

{$REGION 'TAppPaths'}
constructor TAppPaths.Create(const ACompany, AName: string);
begin
  inherited Create;
  InitCriticalSection(FLock);
  Rename(ACompany, AName);
  FExeDir := ExtractFilePath(ExpandFileName(ParamStr(0)));
  FRoot := GetEnvironmentVariable('LUMI_APP_ROOT');
  if FRoot = '' then
  begin
    FPortable := FileExists(FExeDir + 'portable');
    if FPortable then
      FRoot := FExeDir + 'userdata';
  end;
  if FRoot <> '' then
    FRoot := ExcludeTrailingPathDelimiter(ExpandFileName(FRoot));
end;

destructor TAppPaths.Destroy;
begin
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

{ AName, a title or a company, as a folder's name: what Windows does not take in one (a colon, a quotation mark) is an
  underscore, and the dots and blanks it would drop at the end are gone. A path separator stays one: "A\B" is a folder in
  another }
function FolderName(const AName: string): string;
begin
{$IFDEF MSWINDOWS}
  var Parts := AName.Split(['\', '/']);
  for var I := 0 to High(Parts) do
  begin
    for var J := 1 to Length(Parts[I]) do
      if (Parts[I][J] < ' ') or CharInSet(Parts[I][J], [':', '*', '?', '"', '<', '>', '|']) then
        Parts[I][J] := '_';
    var Plain := Parts[I].TrimRight(['.', ' ']);
    if (Plain = '') and (Parts[I] <> '') then
      Plain := '_';
    Parts[I] := Plain;
  end;
  Result := string.Join('\', Parts);
{$ELSE}
  Result := AName.Replace(#0, '_');
{$ENDIF}
end;

procedure TAppPaths.Rename(const ACompany, AName: string);
begin
  EnterCriticalSection(FLock);
  try
    FFolder := if ACompany <> '' then TPath.Combine(FolderName(ACompany), FolderName(AName)) else FolderName(AName);
    { the files that name the settings' place are called after the application }
    FPlaceKnown := False;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TAppPaths.PlaceOf(ALocation: TSettingsLocation; const AFolder: string): TSettingsPlace;
begin
  Result := Default(TSettingsPlace);
  Result.Location := ALocation;
  { the application's name, as a file's }
  var FilePrefix := ExtractFileName(FFolder);
  for var I := 1 to Length(FilePrefix) do
    if (FilePrefix[I] < ' ') or CharInSet(FilePrefix[I], ['/', ':', '*', '?', '"', '<', '>', '|']) then
      FilePrefix[I] := '_';
  FilePrefix := FilePrefix + '.';
  case ALocation of
    slUser:
    begin
      Result.Folder := TPath.Combine(ConfigBase, FFolder);
      Result.StateFolder := TPath.Combine(DataBase, FFolder);
    end;
    slExe:
    begin
      Result.Folder := ExeDir;
      Result.Prefix := FilePrefix;
    end;
    slExeConfig:
      Result.Folder := FExeDir + 'config';
    slUserData:
    begin
      Result.Folder := FExeDir + 'userdata' + PathDelim + 'config';
      Result.StateFolder := FExeDir + 'userdata' + PathDelim + 'data';
    end;
    slAppRoot:
    begin
      Result.Folder := FRoot + PathDelim + 'config';
      Result.StateFolder := FRoot + PathDelim + 'data';
    end;
    slCustom:
    begin
      if not PlainFolder(AFolder, Result.Folder, var Problem) then
        raise ESettingsLocation.Create('Settings folder: ' + Problem);
      { one of the known places by its path: that place, so that it is found when the folder with the program moves }
      for var Known in [slUser, slExe, slExeConfig, slUserData] do
      begin
        var KnownPlace := PlaceOf(Known, '');
        if {$IFDEF MSWINDOWS}SameText{$ELSE}SameStr{$ENDIF}(KnownPlace.Folder, Result.Folder) then
          Exit(KnownPlace);
      end;
      Result.Prefix := FilePrefix;
    end;
  end;
  if Result.StateFolder = '' then
    Result.StateFolder := Result.Folder;
end;

function TAppPaths.ExeRecordFile: string;
begin
  Result := PlaceOf(slExe, '').Folder + PathDelim + PlaceOf(slExe, '').Prefix + 'location';
end;

function TAppPaths.CopyRecordFile: string;
begin
  Result := PlaceOf(slUser, '').StateFolder + $'{PathDelim}settings.{FolderHash(ExeDir)}.location';
end;

function TAppPaths.UserRecordFile: string;
begin
  Result := PlaceOf(slUser, '').StateFolder + PathDelim + 'settings.location';
end;

function TAppPaths.RecordText(const APlace: TSettingsPlace; AForThisCopy: Boolean): string;
begin
  Result := 'location=' + LocationNames[APlace.Location] + sLineBreak;
  if APlace.Location = slCustom then
    Result := Result + 'folder=' + APlace.Folder + sLineBreak;
  if AForThisCopy then
    Result := Result + 'exe=' + ExeDir + sLineBreak;
end;

procedure TAppPaths.ResolveSettings(out APlace: TSettingsPlace; out AProblem: string);

  { the place AFileName names; what is wrong with the file is raised }
  function PlaceIn(const AFileName: string): TSettingsPlace;
  begin
    var LocationName := '';
    var ChosenFolder := '';
    for var Line in ReadRecord(AFileName).Split([#13, #10]) do
    begin
      if Trim(Line) = '' then
        Continue;
      var Equals := Pos('=', Line);
      var Key := Trim(Copy(Line, 1, Equals - 1));
      var Value := Trim(Copy(Line, Equals + 1, MaxInt));
      if (Key = 'location') and (LocationName = '') then
        LocationName := Value
      else if (Key = 'folder') and (ChosenFolder = '') then
        ChosenFolder := Value
      else if Key = 'exe' then
      begin
        if not {$IFDEF MSWINDOWS}SameText{$ELSE}SameStr{$ENDIF}(Value, ExeDir) then
          raise ESettingsLocation.Create($'it is for the program in {Value}');
      end
      else
        raise ESettingsLocation.Create('it is damaged');
    end;
    for var Known := Low(LocationNames) to High(LocationNames) do
      if LocationNames[Known] = LocationName then
        Exit(PlaceOf(Known, ChosenFolder));
    raise ESettingsLocation.Create($'it names no place that is known ("{LocationName}")');
  end;

begin
  AProblem := '';
  if (FRoot <> '') and not FPortable then
  begin
    APlace := PlaceOf(slAppRoot, '');
    Exit;
  end;
  for var RecordFile in [CopyRecordFile, ExeRecordFile, FExeDir + 'portable', UserRecordFile] do
  begin
    if not FileExists(RecordFile) then
      Continue;
    { asked when the application started: a file put there since does not move what is running }
    if SameText(RecordFile, FExeDir + 'portable') then
    begin
      if not FPortable then
        Continue;
      APlace := PlaceOf(slUserData, '');
      Exit;
    end;
    try
      APlace := PlaceIn(RecordFile);
      { the other places are made when they are first written; this one was there when it was chosen }
      if (APlace.Location = slCustom) and not DirectoryExists(APlace.Folder) then
        AProblem := $'The settings are in {APlace.Folder}, which cannot be reached ({RecordFile} says so)';
    except
      on E: Exception do
      begin
        APlace := Default(TSettingsPlace);
        AProblem := $'Where the settings are cannot be read from {RecordFile}: {E.Message}';
      end;
    end;
    Exit;
  end;
  APlace := PlaceOf(if FPortable then slUserData else slUser, '');
end;

procedure TAppPaths.RefreshSettings;
begin
  EnterCriticalSection(FLock);
  try
    ResolveSettings(FPlace, FProblem);
    FPlaceKnown := True;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TAppPaths.GetPlace: TSettingsPlace;
begin
  EnterCriticalSection(FLock);
  try
    if not FPlaceKnown then
      RefreshSettings;
    Result := FPlace;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TAppPaths.GetSettingsProblem: string;
begin
  EnterCriticalSection(FLock);
  try
    if not FPlaceKnown then
      RefreshSettings;
    Result := FProblem;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TAppPaths.GetSettingsLocation: TSettingsLocation;
begin
  Result := Place.Location;
end;

function TAppPaths.GetSettingsFolder: string;
begin
  Result := Place.Folder;
end;

function TAppPaths.SettingsFile(const AName: string): string;
begin
  if SettingsProblem <> '' then
    raise ESettingsLocation.Create(SettingsProblem);
  Result := Place.FileOf(AName);
end;

function TAppPaths.StateFile: string;
begin
  if SettingsProblem <> '' then
    raise ESettingsLocation.Create(SettingsProblem);
  Result := Place.StateFile;
end;

function TAppPaths.Config: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'config') else TPath.Combine(ConfigBase, FFolder);
end;

function TAppPaths.Data: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'data') else TPath.Combine(DataBase, FFolder);
end;

function TAppPaths.Cache: string;
begin
{$IFDEF MSWINDOWS}
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'cache') else TPath.Combine(Data, 'Cache');
{$ELSE}
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'cache') else TPath.Combine(TPath.GetCachePath, FFolder);
{$ENDIF}
end;

function TAppPaths.Logs: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'logs') else TPath.Combine(Data, 'Logs');
end;

function TAppPaths.Machine: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'machine') else TPath.Combine(TPath.GetPublicPath, FFolder);
end;

function TAppPaths.Documents: string;
begin
  Result := TPath.GetDocumentsPath;
end;

function TAppPaths.ExeDir: string;
begin
  Result := ExcludeTrailingPathDelimiter(FExeDir);
end;

function TAppPaths.Resources: string;
begin
  Result := TPath.Combine(ExeDir, 'data');
end;
{$ENDREGION}

{$REGION 'TAppInfo'}
class destructor TAppInfo.Destroy;
begin
  FreeAndNil(FPaths);
end;

class procedure TAppInfo.IdentityChanged;
begin
  if Assigned(FPaths) then
    FPaths.Rename(FCompany, Title);
end;

function TAppBuild.ShortCommit: string;
begin
  Result := Copy(Commit, 1, 8) + (if Modified then '+' else '');
end;

function TAppBuild.ToString: string;
begin
  Result := ShortCommit;
  if (Result <> '') and (Time <> 0) then
    Result := Result + ', ' + FormatDateTime('yyyy"-"mm"-"dd hh":"nn "UTC"', Time);
end;

class function TAppInfo.Build: TAppBuild;
begin
  Result := Default(TAppBuild);
  var Parts := LoadStr(BuildResource).Split(['|']);
  if (Length(Parts) < 3) or (Parts[0] = '') then
    Exit;
  Result.Commit := Parts[0];
  Result.Modified := Parts[1] <> '';
  if not TryISO8601ToDate(Parts[2], Result.Time, True) then
    Result.Time := 0;
end;

class function TAppInfo.GetPaths: TAppPaths;
begin
  if not Assigned(FPaths) then
    FPaths := TAppPaths.Create(FCompany, Title);
  Result := FPaths;
end;

class function TAppInfo.GetTitle: string;
begin
  if FTitle = '' then
    FTitle := LoadStr(TitleResource);
  if FTitle = '' then
    FTitle := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  Result := FTitle;
end;

class procedure TAppInfo.SetCompany(const AValue: string);
begin
  FCompany := AValue;
  IdentityChanged;
end;

class procedure TAppInfo.SetTitle(const AValue: string);
begin
  FTitle := AValue;
  IdentityChanged;
end;
{$ENDREGION}

end.
