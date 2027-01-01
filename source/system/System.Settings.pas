unit System.Settings;

{ Where an application keeps its files, and its settings - one rule for every
  application instead of each inventing its own (INI here, the registry
  there).

  TAppPaths: the folders (System.AppInfo; Application.Paths): Config
  (%APPDATA%\Company\App), Data (%LOCALAPPDATA%\Company\App), Cache, Logs,
  Machine (%PROGRAMDATA%\Company\App), Resources (<exe>\data, shipped); a
  "portable" file next to the executable keeps the writable ones in
  <exe>\userdata, LUMI_APP_ROOT in any folder (tests).

  TSettingsLocations: the user chooses where the settings files are (beside
  the executable, a folder of their own ...), while the application runs.

  Settings: any object. Its published properties are read and written by
  RTTI, nested objects are groups, a TCollection and a TStrings are one value
  (a JSON array: a later layer's replaces the whole list), attributes say the
  rest. [Secret] is for texts; a [Secret] property of a collection's item is
  not saved anywhere:

    [Persistent('settings', 2)]          file settings.json, version 2
    TAppSettings = class(TPersistent)
    published
      [Persistent('server_url')]         the key in the file
      property ServerUrl: string = 'https://localhost';
      property PageSize: Integer = 50;   no attribute: saved as PageSize
      [Transient]                        never saved
      property LastError: string;
      [Secret]                           Windows Credential Manager, not the file
      property ApiToken: string;
    end;

    Application.LoadSettings(Settings); ... Application.SaveSettings(Settings);

  One UTF-8 JSON format, layered like CSS, later wins:
    1. the object's values when it is loaded (its defaults)
    2. name.json next to the executable (shipped with the application)
    3. Machine\name.json (an administrator's policy: read only when it and its folders are an administrator's, the
       system's or this user's own - any user can make them where there are none)
    4. Config\name.json (the user's: the only one Save writes), or where
       the user keeps the settings (Paths.SettingsFile)
    5. environment variables PREFIX_PATH (APPTEST_PAGESIZE,
       APPTEST_WINDOW_WIDTH) and command-line options --set Path=Value;
       never saved
  Save writes only what differs from layers 1-3, atomically (a crash leaves
  the old file or the new one, never half of one), with "$version"; an
  older file goes through the migration given to LoadSettings. Unknown keys
  and values of the wrong type are reported in Problems, not raised. }

interface

uses
  SysUtils, Classes, TypInfo, SyncObjs, System.AppInfo, System.ObjectJson;

type
  { The attributes are System.ObjectJson's (an object's published properties as JSON: the values here are read
    and written by it).

    [Persistent('name')] on a published property: its key in the file
    (default: the property's name). On a class: the file's name (default
    'settings') and the settings' version. }
  PersistentAttribute = System.ObjectJson.PersistentAttribute;

  { [Transient]: a published property that is not a setting }
  TransientAttribute = System.ObjectJson.TransientAttribute;

  { [Secret]: a string property kept in the Windows Credential Manager }
  SecretAttribute = System.ObjectJson.SecretAttribute;

  { the folders: System.AppInfo's (Application.Paths is TAppInfo.Paths) }
  TAppPaths = System.AppInfo.TAppPaths;

  { Values by dotted path ("Window.Width"), each kept as JSON text. }
  TFlatJson = class
  private
    FPaths, FValues: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    function Count: Integer;
    function Path(AIndex: Integer): string;
    function Json(AIndex: Integer): string;
    function IndexOf(const APath: string): Integer;
    function TryGet(const APath: string; out AJson: string): Boolean;
    procedure Put(const APath, AJson: string);
    procedure Remove(const APath: string);
    { for a migration: a setting that was renamed }
    procedure Rename(const AOldPath, ANewPath: string);
    procedure Assign(ASource: TFlatJson);
    procedure LoadJson(const AText: string);
    function ToJson: string;
    { False when the file does not exist; raises on a syntax error }
    function LoadFromFile(const AFileName: string): Boolean;
    { atomic: a temporary file, flushed, then moved over the old one }
    procedure SaveToFile(const AFileName: string);
  end;

  { Passwords and tokens: the Windows Credential Manager, per application. On Linux files of the user's (0600) in
    ~/.config/lumi/secrets, encrypted by TCrypt.ProtectData: its key is a file beside them, so this is weaker (see
    System.Crypt); one that cannot be decrypted is in Problems, and Save leaves it. }
  TSecrets = class
  private
    FPrefix: string;
  public
    constructor Create(const AAppId: string);
    function Read(const AKey: string; out AValue: string): Boolean;
    procedure Write(const AKey, AValue: string);
    procedure Delete(const AKey: string);
  end;

  { Change found other settings where the settings are to go: whose are to be used? }
  TExistingSettings = (
    { ask: ESettingsExist, and nothing is changed }
    esRaise,
    { those: the application reads them; only a file that is missing there is copied. Also the way on when the
      settings in use cannot be reached }
    esUse,
    { the application's own; the files that were there are kept beside them (.bak) }
    esOverwrite);

  { other settings are where the settings were to go (Files) }
  ESettingsExist = class(ESettingsLocation)
  public
    Files: TArray<string>;
  end;

  { what TSettingsLocations.Check found }
  TSettingsLocationCheck = record
    Usable: Boolean;
    { why not }
    Problem: string;
    { the folder it would be }
    Folder: string;
    { settings files there that differ from the ones in use: Change needs to be told what to do with them }
    ExistingFiles: TArray<string>;
  end;

  { Where the settings files are: the application's settings (LoadSettings), its values (TAppConfig.Default) and the
    windows' places. Where they are now: TAppInfo.Paths.SettingsLocation, SettingsFolder.
      if Application.SettingsLocations.Check(slExe).Usable then
        Application.SettingsLocations.Change(slExe);
    Change copies the files, reads the copies back, and only then writes down the new place: until that moment the
    old files are the settings, and whatever stops it - an error, the power - leaves them so. The old files are
    never removed: another user, or another copy of the application, may be using them. What was loaded stays
    loaded, and what is saved from now on goes to the new place. [Secret] properties are in the Windows Credential
    Manager wherever the files are. }
  TSettingsLocations = class sealed
  public
    { can the settings be there? Nothing is changed. AFolder: slCustom's, a full path }
    class function Check(ALocation: TSettingsLocation; const AFolder: string = ''): TSettingsLocationCheck;
    { move there; raises ESettingsLocation, ESettingsExist or the file's error, and then nothing has changed }
    class procedure Change(ALocation: TSettingsLocation; const AFolder: string = '';
      AExisting: TExistingSettings = esRaise);
  end;
  TSettingsLocationsClass = class of TSettingsLocations;

  { What to do for an older settings file: AValues is the file as read
    (version AFromVersion); rename or convert what changed since, e.g.
    AValues.Rename('Size', 'PageSize'). }
  TSettingsMigration = reference to procedure(AFromVersion: Integer; AValues: TFlatJson);

  { The layered settings of one object (Application.LoadSettings makes it). }
  TSettingsStore = class
  private
    FTarget: TObject;
    FPaths: TAppPaths;
    FSecrets: TSecrets;
    FName, FEnvPrefix: string;
    FVersion: Integer;
    FMigration: TSettingsMigration;
    FDefaults, FBase, FUser, FOverrides: TFlatJson;
    FProblems: TStringList;
    { the user's file as last read or written, and its stamp then }
    FUserFile, FUserStamp: string;
    { it was there but could not be read: kept as .bad by the next save }
    FUserUnread: Boolean;
{$IFNDEF MSWINDOWS}
    FSecretsUnread: Boolean;
{$ENDIF}
    FOnChanged: TNotifyEvent;
    function ReadLayer(const AFileName: string; ALayer: TFlatJson; out AMigrated: Boolean): Boolean;
    { Machine\name.json: not another user's }
    function ReadMachineLayer(const AFileName: string; ALayer: TFlatJson): Boolean;
    procedure ApplyLayer(ALayer: TFlatJson; const ASource: string);
    procedure ReadOverrides;
    procedure ReadSecrets;
    procedure WriteSecrets;
    function UserFile: string;
    { the settings are in another place now (TSettingsLocations.Change, here or in another copy of the application):
      go on there. When what is there is not what was read here, True and AReload reads it; else it raises }
    function Follow(AReload: Boolean): Boolean;
    { another copy of the application has saved since: the settings that were not changed here become its, in the target
      too. True when the target changed }
    function TakeOthers: Boolean;
  public
    { the file's name and version come from the target class's
      [Persistent(...)]; AEnvPrefix names the environment variables (APPTEST:
      APPTEST_PAGESIZE); ASecrets keeps [Secret] properties. The target's
      current values are its defaults. }
    constructor Create(ATarget: TObject; APaths: TAppPaths; ASecrets: TSecrets; const AEnvPrefix: string;
      const AMigration: TSettingsMigration = nil);
    destructor Destroy; override;
    procedure Reload;
    { Writes the target's settings to the user's file. What another running copy saved meanwhile is kept where the target
      was not changed: those settings come into the target, and OnChanged runs. }
    procedure Save;
    { the user's file changed outside (another instance, an editor): read it
      again and run OnChanged. True if it had changed. }
    function CheckForChanges: Boolean;
    property Target: TObject read FTarget;
    property Name: string read FName;
    property Version: Integer read FVersion;
    { "source: path: what is wrong" }
    property Problems: TStringList read FProblems;
    property FileName: string read UserFile;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

  { The application's own settings without a class or an .ini: values by name, ready to read and write
      (Application.Config; Config\config.json, the same UTF-8 JSON and atomic write as the object settings).
        Application.Config.WriteString('Server.Url', 'https://x');
        Port := Application.Config.ReadInteger('Server.Port', 8080);
      A dotted name is a group in the file. Reading never fails: a missing key, or a value of another type, gives the
      default. Every Write* saves at once unless AutoSave is off (then Save). A damaged file is not raised: LoadError
      says why, and it is replaced by the next save.
      Several running copies may write the same file: a save takes in what the others wrote and changes only the names
      that were written or deleted here. A name is a value or a group: writing 'A.B' while 'A' has a value raises
      EArgumentException, as writing 'A' does while there is an 'A.B'. }
  TAppConfig = class
  private
    FFileName: string;
    FValues: TFlatJson;
    FAutoSave: Boolean;
    FLoadError: string;
    { Default: the file is where the settings are, wherever that is }
    FFollows: Boolean;
    FStamp: string;
    { the values as the file has them: what differs in FValues was changed here and is not saved yet }
    FFileValues: TFlatJson;
    { every thread may use it (Default is the whole program's): the values and the file under one lock }
    FLock: TCriticalSection;
    { under the lock: before a change, and before the file is written }
    procedure Follow(AReload: Boolean);
    procedure BeforeChange;
    { what another running copy has written since comes in; what was changed here and not saved yet stays }
    procedure TakeOthers;
    { raises when AName cannot have a place in the file }
    procedure CheckName(const AName: string);
    procedure ReadFile;
    procedure Changed;
    function TryGet(const AName: string; out AJson: string): Boolean;
    procedure Put(const AName, AJson: string);
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    function ReadString(const AName, ADefault: string): string;
    function ReadInteger(const AName: string; ADefault: Integer): Integer;
    function ReadInt64(const AName: string; ADefault: Int64): Int64;
    function ReadBool(const AName: string; ADefault: Boolean): Boolean;
    function ReadFloat(const AName: string; ADefault: Double): Double;
    procedure WriteString(const AName, AValue: string);
    procedure WriteInteger(const AName: string; AValue: Integer);
    procedure WriteInt64(const AName: string; AValue: Int64);
    procedure WriteBool(const AName: string; AValue: Boolean);
    procedure WriteFloat(const AName: string; AValue: Double);
    function Has(const AName: string): Boolean;
    { a name, or a group (every name under 'Group.') }
    procedure Delete(const AName: string);
    { the names under a group ('' for all), full dotted names }
    function Names(const AGroup: string = ''): TArray<string>;
    { An object's settings as a group, by RTTI and the same attributes as Application.LoadSettings: its published
      properties, [Persistent('key')] the key, [Transient] left out, nested objects are sub-groups. [Secret]
      properties are not kept here (Application.Secrets is for them). AGroup '' is the class's: its
      [Persistent('name')], else its name without the T.
        Application.Config.WriteObject(Server);   Application.Config.ReadObject(Server);
      ReadObject sets only what the file has (the object's own values stay as defaults); True when the group had any
      value. What could not be set (a wrong type) is added to AProblems. }
    procedure WriteObject(ASource: TObject); overload;
    procedure WriteObject(const AGroup: string; ASource: TObject); overload;
    function ReadObject(ATarget: TObject; AProblems: TStrings = nil): Boolean; overload;
    function ReadObject(const AGroup: string; ATarget: TObject; AProblems: TStrings = nil): Boolean; overload;
    { read the file again (it was changed outside) }
    procedure Reload;
    procedure Save;
    property FileName: string read FFileName;
    property AutoSave: Boolean read FAutoSave write FAutoSave;
    property LoadError: string read FLoadError;
  strict private
    class var FDefault: TAppConfig;
    class function GetDefault: TAppConfig; static;
    class destructor Destroy;
  public
    { The application's own values, for every unit (Application.Config is this one): config.json in Paths.Config, or
      where the user keeps the settings; made on first use. }
    class property Default: TAppConfig read GetDefault;
    { Default was made: its file is fixed (the application's name can no longer change) }
    class function HasDefault: Boolean; static;
  end;

  { A window's place, for TForm.RememberState (Data\state.json, or where the user keeps the settings). }
  TWindowState = record
    Left, Top, Width, Height, Dpi: Integer;
    Maximized: Boolean;
  end;

{ An object as JSON and back, by the same rules as settings (attributes,
  groups). JsonToObject reports what it could not set in AProblems. }
function ObjectToJson(AObject: TObject): string;
function JsonToObject(const AJson: string; AObject: TObject; AProblems: TStrings = nil): Boolean;

function ReadWindowState(APaths: TAppPaths; const AKey: string; out AState: TWindowState): Boolean;
procedure WriteWindowState(APaths: TAppPaths; const AKey: string; const AState: TWindowState);

{ "a" -> "\"a\"" (a JSON string) }
function JsonQuote(const AText: string): string;

{ a UTF-8 text file (a BOM is skipped); False if it does not exist }
function ReadUtf8File(const AFileName: string; out AText: string): Boolean;
{ write UTF-8 through a temporary file moved over the old one }
procedure WriteFileAtomic(const AFileName, AText: string);

implementation

uses
  Variants, System.TypInfoExt, System.CommandLine, System.Json, System.AtomicFile, System.FileOwner, System.IOUtils,
{$IFDEF MSWINDOWS}
  Win32.Foundation, Win32.UI.Shell, Win32.System.Com, Win32.Storage.FileSystem, Win32.Security.Credentials,
  Win32.System.Threading;
{$ELSE}
  BaseUnix, Syscall, System.Crypt, System.Internal.LinuxIo, System.Internal.OsApi;
{$ENDIF}

var
  Invariant: TFormatSettings;
  { the settings objects in use: they follow when the settings move (the main thread's, as they are) }
  Stores: TList;

const
  JsonBool: array[Boolean] of string = ('false', 'true');

{ two names of one file: on Linux A and a are two files }
function SamePath(const AFirst, ASecond: string): Boolean;
begin
  Result := {$IFDEF MSWINDOWS}SameText(AFirst, ASecond){$ELSE}AFirst = ASecond{$ENDIF};
end;

{$IFDEF MSWINDOWS}
{ over ATarget in one step }
function ReplaceWith(const ASource, ATarget: string): Boolean;
begin
  Result := MoveFileExW(PWideChar(UnicodeString(ASource)), PWideChar(UnicodeString(ATarget)),
    MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH);
end;
{$ELSE}
{$I System.Settings.Linux.inc}
{$ENDIF}

function JsonQuote(const AText: string): string;
begin
  Result := JsonValueText(AText);
end;

{ ---- TFlatJson ---- }

constructor TFlatJson.Create;
begin
  inherited Create;
  FPaths := TStringList.Create;
  FPaths.CaseSensitive := False;
  FValues := TStringList.Create;
end;

destructor TFlatJson.Destroy;
begin
  FValues.Free;
  FPaths.Free;
  inherited Destroy;
end;

procedure TFlatJson.Clear;
begin
  FPaths.Clear;
  FValues.Clear;
end;

function TFlatJson.Count: Integer; begin Result := FPaths.Count; end;
function TFlatJson.Path(AIndex: Integer): string; begin Result := FPaths[AIndex]; end;
function TFlatJson.Json(AIndex: Integer): string; begin Result := FValues[AIndex]; end;
function TFlatJson.IndexOf(const APath: string): Integer; begin Result := FPaths.IndexOf(APath); end;

function TFlatJson.TryGet(const APath: string; out AJson: string): Boolean;
begin
  var Index := FPaths.IndexOf(APath);
  Result := Index >= 0;
  AJson := if Result then FValues[Index] else '';
end;

procedure TFlatJson.Put(const APath, AJson: string);
begin
  var Index := FPaths.IndexOf(APath);
  if Index >= 0 then
    FValues[Index] := AJson
  else
  begin
    FPaths.Add(APath);
    FValues.Add(AJson);
  end;
end;

procedure TFlatJson.Remove(const APath: string);
begin
  var Index := FPaths.IndexOf(APath);
  if Index >= 0 then
  begin
    FPaths.Delete(Index);
    FValues.Delete(Index);
  end;
end;

procedure TFlatJson.Rename(const AOldPath, ANewPath: string);
begin
  if TryGet(AOldPath, var Value) then
  begin
    Remove(AOldPath);
    Put(ANewPath, Value);
  end;
end;

procedure TFlatJson.Assign(ASource: TFlatJson);
begin
  FPaths.Assign(ASource.FPaths);
  FValues.Assign(ASource.FValues);
end;

{ JSON has no Nan and no infinities: a text, as System.ObjectJson writes them. -0 as a whole number would lose its sign }
function FloatJson(const AValue: Double): string;
begin
  Result := if AValue.IsNan then '"NaN"'
    else if AValue.IsInfinity then (if AValue > 0 then '"Infinity"' else '"-Infinity"')
    else FloatToStoredStr(AValue, Invariant);
  if Result = '-0' then
    Result := '-0.0';
end;

{ A parsed value back as JSON text. Plain values are written here:
  VariantSaveJson writes a Boolean as 1. }
function ValueToJson(const AValue: Variant): string;
begin
  Result := case VarType(AValue) of
    varBoolean: JsonBool[Boolean(AValue)];
    varNull, varEmpty: 'null';
    varShortInt, varSmallint, varInteger, varInt64, varByte, varWord, varLongWord, varQWord: IntToStr(Int64(AValue));
    varSingle, varDouble: FloatJson(Double(AValue));
    varCurrency: CurrToStr(Currency(AValue), Invariant);
  else
    if VarIsStr(AValue) then JsonQuote(string(AValue))
    else JsonValueText(AValue);
end;

{ One value of a JSON object as the text a TFlatJson keeps (an object is not one value: its members are). What is
  read from a file and what an object's property gives go through here, so that the same value is the same text. }
function MemberJson(AObject: TJsonObject; const AMember: string): string;
begin
  if AObject.Values[AMember].IsNull then
    Exit('null');
  Result := case AObject.Types[AMember] of
    jdtArray: AObject.A[AMember].ToJSON(True);
    jdtString: JsonQuote(AObject.S[AMember]);
    jdtBool: JsonBool[AObject.B[AMember]];
    jdtInt, jdtLong, jdtULong: IntToStr(AObject.L[AMember]);
    jdtFloat: FloatJson(AObject.F[AMember]);
  else
    JsonQuote(AObject.S[AMember]);
end;

procedure TFlatJson.LoadJson(const AText: string);

  procedure Walk(AObject: TJsonObject; const APrefix: string);
  begin
    for var Index := 0 to AObject.Count - 1 do
    begin
      var Name := AObject.Names[Index];
      var ItemPath := APrefix + Name;
      if not AObject.Values[Name].IsNull and (AObject.Types[Name] = jdtObject) then
        Walk(AObject.O[Name], ItemPath + '.')
      else
        Put(ItemPath, MemberJson(AObject, Name));
    end;
  end;

begin
  Clear;
  if SysUtils.Trim(AText) = '' then
    Exit;
  var Doc := ParseJsonObject(AText);
  if Doc = nil then
    raise EConvertError.Create('not a JSON object');
  try
    Walk(Doc, '');
  finally
    Doc.Free;
  end;
end;

function TFlatJson.ToJson: string;
var
  Builder: TStringBuilder;

  { the entries under APrefix; a dotted rest becomes a nested object }
  procedure Emit(const APrefix, AIndent: string);
  begin
    var Written := autofree TStringList.Create;
    Written.CaseSensitive := False;
    for var Index := 0 to FPaths.Count - 1 do
    begin
      if not SameText(Copy(FPaths[Index], 1, Length(APrefix)), APrefix) then
        Continue;
      var Rest := Copy(FPaths[Index], Length(APrefix) + 1, MaxInt);
      var Dot := Pos('.', Rest);
      var Key := if Dot > 0 then Copy(Rest, 1, Dot - 1) else Rest;
      if Written.IndexOf(Key) >= 0 then
        Continue;
      if Written.Count > 0 then
        Builder.Append(',' + LineEnding);
      Written.Add(Key);
      Builder.Append($'{AIndent}{JsonQuote(Key)}: ');
      if Dot = 0 then
        Builder.Append(FValues[Index])
      else
      begin
        Builder.Append('{' + LineEnding);
        Emit(APrefix + Key + '.', AIndent + '  ');
        Builder.Append(LineEnding + AIndent + '}');
      end;
    end;
  end;

begin
  Builder := autofree TStringBuilder.Create;
  Builder.Append('{' + LineEnding);
  Emit('', '  ');
  Builder.Append(LineEnding + '}' + LineEnding);
  Result := Builder.ToString;
end;

function ReadUtf8File(const AFileName: string; out AText: string): Boolean;
var
  Bytes: TBytes;
begin
  AText := '';
  Result := FileExists(AFileName);
  if not Result then
    Exit;
  begin
    var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    SetLength(Bytes, Stream.Size);
    if Length(Bytes) > 0 then
      Stream.ReadBuffer(Bytes[0], Length(Bytes));
  end;
  var BomLength := if (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF) then 3 else 0;
  AText := TEncoding.UTF8.GetString(Bytes, BomLength, Length(Bytes) - BomLength);
end;

procedure WriteFileAtomic(const AFileName, AText: string);
begin
  ForceDirectories(ExtractFileDir(AFileName));
  var TempName := AFileName + '.tmp';
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  begin
    { closed before it is moved }
{$IFDEF MSWINDOWS}
    var Stream := autofree TFileStream.Create(TempName, fmCreate);
{$ELSE}
    { it gets the permissions of the one it replaces, and until then nobody else reads it }
    DeleteFile(TempName);
    var Stream := autofree TFileStream.Create(TempName, fmCreate, if FileExists(AFileName) then &600 else &666);
{$ENDIF}
    if Length(Bytes) > 0 then
      Stream.WriteBuffer(Bytes[0], Length(Bytes));
    {$IFDEF MSWINDOWS}FlushFileBuffers(HANDLE(Stream.Handle)){$ELSE}OsFlushHandle(Stream.Handle){$ENDIF};
  end;
  if not ReplaceWith(TempName, AFileName) then
  begin
    DeleteFile(TempName);
    RaiseLastOSError;
  end;
end;

function TFlatJson.LoadFromFile(const AFileName: string): Boolean;
begin
  Clear;
  Result := ReadUtf8File(AFileName, var Text);
  if Result then
    LoadJson(Text);
end;

procedure TFlatJson.SaveToFile(const AFileName: string);
begin
  WriteFileAtomic(AFileName, ToJson);
end;

{ ---- objects <-> values, by RTTI and attributes ---- }

type
  TPropRole = (prSetting, prSecret);
  TPropVisitor = reference to procedure(AOwner: TObject; AProp: PPropInfo; const APath: string; ARole: TPropRole);

{ published objects that are part of their owner (groups), not references to
  other components }
function IsGroup(AObject: TObject): Boolean;
begin
  Result := (AObject is TPersistent) and not (AObject is TComponent) and not (AObject is TCollection) and
    not (AObject is TStrings);
end;

{ published lists: one value, a JSON array. They have no published properties to go into, and the property needs no
  setter - the list is filled }
function IsList(AOwner: TObject; const AEntry: TJsonPropertyInfo): Boolean;
begin
  if (AEntry.Info^.PropType^.Kind <> tkClass) or (AEntry.Info^.GetProc = nil) or AEntry.Secret then
    Exit(False);
  var Value := GetObjectProp(AOwner, AEntry.Info);
  Result := (Value is TCollection) or (Value is TStrings);
end;

{ every setting and secret of AObject, groups included, with its dotted path (the properties and their keys are
  System.ObjectJson's, kept by class) }
procedure VisitProps(AObject: TObject; const APrefix: string; const AVisit: TPropVisitor);
begin
  for var Entry in TObjectJson.Properties(AObject.ClassType) do
  begin
    if Entry.Transient then
      Continue;
    var PropPath := APrefix + Entry.Key;
    if Entry.Info^.PropType^.Kind = tkClass then
    begin
      var Group := GetObjectProp(AObject, Entry.Info);
      if IsGroup(Group) then
        VisitProps(Group, PropPath + '.', AVisit)
      else if IsList(AObject, Entry) then
        AVisit(AObject, Entry.Info, PropPath, prSetting);
    end
    else if (Entry.Info^.GetProc <> nil) and (Entry.Info^.SetProc <> nil) then
      AVisit(AObject, Entry.Info, PropPath, if Entry.Secret then prSecret else prSetting);
  end;
end;

{ a property's value as JSON text ('' for a kind that is not a value) }
function PropToJson(AObject: TObject; AProp: PPropInfo): string;
begin
  var Holder := autofree TJsonObject.Create;
  { a list's items may have [Secret] properties: those do not go into the file }
  var Options: TObjectJsonOptions := if AProp^.PropType^.Kind = tkClass then [] else [ojIncludeSecrets];
  Result := if TObjectJson.SaveProperty(AObject, AProp, Holder, 'v', Options) then MemberJson(Holder, 'v') else '';
end;

procedure ReadObject(AObject: TObject; AValues: TFlatJson);
begin
  AValues.Clear;
  VisitProps(AObject, '',
    procedure(AOwner: TObject; AProp: PPropInfo; const APath: string; ARole: TPropRole)
    begin
      if ARole = prSetting then
      begin
        var Json := PropToJson(AOwner, AProp);
        if Json <> '' then
          AValues.Put(APath, Json);
      end;
    end);
end;

{ the setting at a dotted path of keys; [Secret] properties only when
  AIncludeSecrets (never from a file) }
function ResolveProp(AObject: TObject; const APath: string; AIncludeSecrets: Boolean; out AOwner: TObject;
  out AProp: PPropInfo): Boolean;
var
  Entry: TJsonPropertyInfo;
begin
  AOwner := nil;
  AProp := nil;
  { the whole path as one key of this object, then group by group }
  if TObjectJson.FindProperty(AObject.ClassType, APath, Entry) and IsList(AObject, Entry) then
  begin
    AOwner := AObject;
    AProp := Entry.Info;
    Exit(True);
  end;
  if TObjectJson.FindProperty(AObject.ClassType, APath, Entry) and (Entry.Info^.PropType^.Kind <> tkClass) then
  begin
    if (Entry.Info^.GetProc = nil) or (Entry.Info^.SetProc = nil) or (Entry.Secret and not AIncludeSecrets) then
      Exit(False);
    AOwner := AObject;
    AProp := Entry.Info;
    Exit(True);
  end;
  var Dot := Pos('.', APath);
  while Dot > 0 do
  begin
    if TObjectJson.FindProperty(AObject.ClassType, Copy(APath, 1, Dot - 1), Entry) and
      (Entry.Info^.PropType^.Kind = tkClass) then
    begin
      var Group := GetObjectProp(AObject, Entry.Info);
      if IsGroup(Group) and ResolveProp(Group, Copy(APath, Dot + 1, MaxInt), AIncludeSecrets, AOwner, AProp) then
        Exit(True);
    end;
    Dot := Pos('.', APath, Dot + 1);
  end;
  Result := False;
end;

{ One JSON value (true, 7, 1.5, "text", null) as a variant; Unassigned when
  it is not valid JSON. A lone value is not a document, so it goes inside an
  array to be parsed. }
function ParseJsonValue(const AJson: string): Variant;
begin
  Result := Unassigned;
  var Holder: TJsonBaseObject := nil;
  try
    Holder := TJsonBaseObject.Parse('[' + AJson + ']');
  except
    on EJsonException do
      Exit;
  end;
  try
    if not (Holder is TJsonArray) or (TJsonArray(Holder).Count <> 1) then
      Exit;
    var Values := TJsonArray(Holder);
    if Values.Values[0].IsNull then
      Exit(Null);
    case Values.Types[0] of
      jdtString: Result := Values.S[0];
      jdtBool: Result := Values.B[0];
      jdtInt, jdtLong, jdtULong: Result := Values.L[0];
      jdtFloat: Result := Values.F[0];
    end;
  finally
    Holder.Free;
  end;
end;

{ set one property from JSON text; AError says why not (System.ObjectJson reads the value: a lone value is not a
  document, so it goes inside an array to be parsed) }
function WriteProp(AOwner: TObject; AProp: PPropInfo; const AJson: string; out AError: string): Boolean;
begin
  AError := '';
  var Holder: TJsonBaseObject := nil;
  try
    Holder := TJsonBaseObject.Parse('[' + AJson + ']');
  except
    on EJsonException do
      Holder := nil;
  end;
  defer Holder.Free;
  if not (Holder is TJsonArray) or (TJsonArray(Holder).Count <> 1) then
  begin
    AError := $'a JSON value was expected, not {AJson}';
    Exit(False);
  end;
  var Problem: TJsonProblem;
  Result := TObjectJson.ApplyProperty(AOwner, AProp, TJsonArray(Holder).Items[0], Problem,
    if AProp^.PropType^.Kind = tkClass then [] else [ojIncludeSecrets]);
  if not Result then
    AError := Problem.Text;
end;

function WriteValue(AObject: TObject; const APath, AJson: string; out AError: string;
  AIncludeSecrets: Boolean = False): Boolean;
begin
  if not ResolveProp(AObject, APath, AIncludeSecrets, var Owner, var Prop) then
  begin
    AError := 'unknown setting';
    Exit(False);
  end;
  Result := WriteProp(Owner, Prop, AJson, AError);
end;

function ObjectToJson(AObject: TObject): string;
begin
  var Values := autofree TFlatJson.Create;
  ReadObject(AObject, Values);
  Result := Values.ToJson;
end;

function JsonToObject(const AJson: string; AObject: TObject; AProblems: TStrings): Boolean;
begin
  var Values := autofree TFlatJson.Create;
  try
    Values.LoadJson(AJson);
  except
    on E: Exception do
    begin
      if Assigned(AProblems) then
        AProblems.Add(E.Message);
      Exit(False);
    end;
  end;
  Result := True;
  for var Index := 0 to Values.Count - 1 do
    if not WriteValue(AObject, Values.Path(Index), Values.Json(Index), var Error, True) then
    begin
      Result := False;
      if Assigned(AProblems) then
        AProblems.Add($'{Values.Path(Index)}: {Error}');
    end;
end;

{$IFDEF MSWINDOWS}
{ Last write time, size and which file it is: another one after anyone has written the file. The time alone is not
  enough: two writes one right after the other have the same. }
function FileStamp(const AFileName: string): string;
var
  Info: BY_HANDLE_FILE_INFORMATION;
begin
  Result := '-';
  { asks for nothing but the attributes: nobody is kept from the file, and nobody keeps it from being looked at }
  var Opened := CreateFileW(PWideChar(UnicodeString(AFileName)), 0,
    FILE_SHARE_MODE(FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE), nil, OPEN_EXISTING, 0, 0);
  if Opened = INVALID_HANDLE_VALUE then
    Exit;
  defer CloseHandle(Opened);
  if GetFileInformationByHandle(Opened, Info) then
    with Info do
      Result := $'{ftLastWriteTime.dwHighDateTime}.{ftLastWriteTime.dwLowDateTime}.{nFileSizeLow}.' +
        $'{nFileIndexHigh}.{nFileIndexLow}';
end;
{$ENDIF}

{ the same bytes, or neither is there }
function SameFiles(const AFirst, ASecond: string): Boolean;
begin
  if not FileExists(AFirst) or not FileExists(ASecond) then
    Exit(FileExists(AFirst) = FileExists(ASecond));
  var First := TFile.ReadAllBytes(AFirst);
  var Second := TFile.ReadAllBytes(ASecond);
  Result := (Length(First) = Length(Second)) and
    ((Length(First) = 0) or CompareMem(@First[0], @Second[0], Length(First)));
end;

{$IFDEF MSWINDOWS}
{ One copy of the application at a time writes the settings or moves them: what one saves while another copies the
  files would stay behind in the old place. 0 when Windows does not let this process have the mutex (another copy
  runs as administrator): then as if it ran alone. }
function EnterSettings: HANDLE;
begin
  var Name := $'{TAppInfo.Company}.{TAppInfo.Title}'.ToLower.Replace('\', '_');
  Result := CreateMutexW(nil, False, PWideChar(UnicodeString($'Local\lumi.settings.{Name}')));
  if Result = 0 then
    Exit;
  var Waited := WaitForSingleObject(Result, 15000);
  { abandoned: the copy that had it is gone; every file it wrote is whole }
  if (Waited <> WAIT_OBJECT_0) and (Waited <> WAIT_ABANDONED) then
  begin
    CloseHandle(Result);
    raise ESettingsLocation.Create('Another copy of the application is using the settings; try again');
  end;
end;

procedure LeaveSettings(AMutex: HANDLE);
begin
  if AMutex = 0 then
    Exit;
  ReleaseMutex(AMutex);
  CloseHandle(AMutex);
end;
{$ENDIF}

{ a file that could not be read is put aside before another takes its place }
procedure KeepUnread(const AFileName, AError: string);
begin
  if not FileExists(AFileName) then
    Exit;
  DeleteFile(AFileName + '.bad');
  if not RenameFile(AFileName, AFileName + '.bad') then
    raise EInOutError.Create(AError);
end;

{ ---- TSettingsStore ---- }

constructor TSettingsStore.Create(ATarget: TObject; APaths: TAppPaths; ASecrets: TSecrets; const AEnvPrefix: string;
  const AMigration: TSettingsMigration);
begin
  inherited Create;
  FTarget := ATarget;
  FPaths := APaths;
  FSecrets := ASecrets;
  FEnvPrefix := AEnvPrefix;
  FMigration := AMigration;
  FName := 'settings';
  FVersion := 1;
  var ClassAttribute := FindAttribute(GetAttributeTable(ATarget.ClassInfo), PersistentAttribute);
  if Assigned(ClassAttribute) then
  begin
    defer ClassAttribute.Free;
    if PersistentAttribute(ClassAttribute).Name <> '' then
      FName := PersistentAttribute(ClassAttribute).Name;
    FVersion := PersistentAttribute(ClassAttribute).Version;
  end;
  FDefaults := TFlatJson.Create;
  FBase := TFlatJson.Create;
  FUser := TFlatJson.Create;
  FOverrides := TFlatJson.Create;
  FProblems := TStringList.Create;
  ReadObject(FTarget, FDefaults);
  if not Assigned(Stores) then
    Stores := TList.Create;
  Stores.Add(Self);
end;

destructor TSettingsStore.Destroy;
begin
  if Assigned(Stores) then
  begin
    Stores.Remove(Self);
    if Stores.Count = 0 then
      FreeAndNil(Stores);
  end;
  FProblems.Free;
  FOverrides.Free;
  FUser.Free;
  FBase.Free;
  FDefaults.Free;
  inherited Destroy;
end;

function TSettingsStore.UserFile: string;
begin
  Result := FPaths.SettingsFile(FName);
end;

function TSettingsStore.Follow(AReload: Boolean): Boolean;
begin
  FPaths.RefreshSettings;
  var NewFile := UserFile;
  Result := False;
  if SamePath(NewFile, FUserFile) then
    Exit;
  { saved without having been loaded: there is nothing it could lose sight of }
  if not AReload and (FUserFile = '') and (FUserStamp = '') then
  begin
    FUserFile := NewFile;
    Exit;
  end;
  { a copy of what was read here (the old files stay): nothing to read }
  if (FileStamp(FUserFile) = FUserStamp) and SameFiles(FUserFile, NewFile) then
  begin
    FUserFile := NewFile;
    FUserStamp := FileStamp(NewFile);
    Exit;
  end;
  if not AReload then
    raise ESettingsLocation.Create($'The settings are in {NewFile} now, and they are not the ones that were loaded: ' +
      'load them again before saving');
  Reload;
  if Assigned(FOnChanged) then
    FOnChanged(Self);
  Result := True;
end;

procedure TSettingsStore.ApplyLayer(ALayer: TFlatJson; const ASource: string);
begin
  for var Index := 0 to ALayer.Count - 1 do
    if not WriteValue(FTarget, ALayer.Path(Index), ALayer.Json(Index), var Error) then
      FProblems.Add($'{ASource}: {ALayer.Path(Index)}: {Error}');
end;

function TSettingsStore.ReadLayer(const AFileName: string; ALayer: TFlatJson; out AMigrated: Boolean): Boolean;
begin
  AMigrated := False;
  try
    Result := ALayer.LoadFromFile(AFileName);
  except
    on E: Exception do
    begin
      FProblems.Add($'{AFileName}: {E.Message}');
      ALayer.Clear;
      Exit(False);
    end;
  end;
  if not Result then
    Exit;
  var FileVersion := FVersion;
  if ALayer.TryGet('$version', var VersionJson) then
  begin
    FileVersion := StrToIntDef(VersionJson, FVersion);
    ALayer.Remove('$version');
  end;
  if FileVersion < FVersion then
  begin
    if Assigned(FMigration) then
      FMigration(FileVersion, ALayer);
    AMigrated := True;
  end;
end;

function TSettingsStore.ReadMachineLayer(const AFileName: string; ALayer: TFlatJson): Boolean;
begin
  Result := False;
  if not FileExists(AFileName) then
    Exit;
  { portable, or a test's LUMI_APP_ROOT: beside the user's own }
  if FPaths.Root <> '' then
    Exit(ReadLayer(AFileName, ALayer, _));
  { held while it is read }
  var Owned := autofree TOwnedFile.Create(AFileName, TPath.GetPublicPath);
  if Owned.Problem <> '' then
  begin
    FProblems.Add($'{AFileName}: not read. {Owned.Problem}');
    Exit;
  end;
  Result := ReadLayer(AFileName, ALayer, _);
end;

procedure TSettingsStore.ReadOverrides;

  { a JSON value as is (7, true, "x"), a list's array too, anything else as a string }
  function AsJson(const APath, AText: string): string;
  begin
    if AText.TrimLeft.StartsWith('[') and ResolveProp(FTarget, APath, False, _, var Prop) and
      (Prop^.PropType^.Kind = tkClass) then
      Exit(AText);
    Result := if VarIsEmpty(ParseJsonValue(AText)) then JsonQuote(AText) else AText;
  end;

begin
  FOverrides.Clear;
  { environment: PREFIX_PATH }
  if FEnvPrefix <> '' then
    for var Index := 0 to FDefaults.Count - 1 do
    begin
      var SettingPath := FDefaults.Path(Index);
      var EnvValue := SysUtils.GetEnvironmentVariable(SysUtils.UpperCase(FEnvPrefix + '_' + SettingPath.Replace('.', '_')));
      if EnvValue <> '' then
        FOverrides.Put(SettingPath, AsJson(SettingPath, EnvValue));
    end;
  { command line: --set Path=Value or --set=Path=Value }
  var Args := TCommandLine.ProcessArgs;
  var ArgIndex := 0;
  while ArgIndex <= High(Args) do
  begin
    var Assignment := '';
    if (Args[ArgIndex] = '--set') and (ArgIndex < High(Args)) then
    begin
      ArgIndex += 1;
      Assignment := Args[ArgIndex];
    end
    else if Args[ArgIndex].StartsWith('--set=') then
      Assignment := Copy(Args[ArgIndex], 7, MaxInt);
    var Equals := Pos('=', Assignment);
    if Equals > 1 then
    begin
      var SettingPath := Copy(Assignment, 1, Equals - 1);
      FOverrides.Put(SettingPath, AsJson(SettingPath, Copy(Assignment, Equals + 1, MaxInt)));
    end;
    ArgIndex += 1;
  end;
end;

procedure TSettingsStore.ReadSecrets;
begin
  if not Assigned(FSecrets) then
    Exit;
{$IFNDEF MSWINDOWS}
  FSecretsUnread := False;
{$ENDIF}
  VisitProps(FTarget, '',
    procedure(AOwner: TObject; AProp: PPropInfo; const APath: string; ARole: TPropRole)
    begin
{$IFNDEF MSWINDOWS}
      try
{$ENDIF}
      if (ARole = prSecret) and FSecrets.Read($'{FName}.{APath}', var Secret) then
        SetTextProp(AOwner, AProp, Secret);
{$IFNDEF MSWINDOWS}
      except
        on E: ECryptError do
        begin
          FSecretsUnread := True;
          FProblems.Add($'{APath}: {E.Message}');
        end;
      end;
{$ENDIF}
    end);
end;

procedure TSettingsStore.WriteSecrets;
begin
  if not Assigned(FSecrets) then
    Exit;
  VisitProps(FTarget, '',
    procedure(AOwner: TObject; AProp: PPropInfo; const APath: string; ARole: TPropRole)
    begin
      if ARole <> prSecret then
        Exit;
      var Secret := GetTextProp(AOwner, AProp);
      if Secret <> '' then
        FSecrets.Write($'{FName}.{APath}', Secret)
      { '' because it could not be read says nothing about what is there }
      else {$IFNDEF MSWINDOWS}if not FSecretsUnread then{$ENDIF}
        FSecrets.Delete($'{FName}.{APath}');
    end);
end;

procedure TSettingsStore.Reload;
begin
  FPaths.RefreshSettings;
  if FUserFile = '' then
    FUserStamp := 'not read';
  { raises when the settings cannot be reached: going on without them would save the defaults in their place }
  var FileToRead := UserFile;
  FProblems.Clear;
  FBase.Assign(FDefaults);
  ApplyLayer(FDefaults, 'defaults');
  { the shipped file, then the administrator's: together the base Save compares with }
  var Layer := autofree TFlatJson.Create;
  var MachineFile := $'{FPaths.Machine}{PathDelim}{FName}.json';
  for var LayerFile in [$'{FPaths.ExeDir}{PathDelim}{FName}.json', MachineFile] do
    { the user's own file is not a layer below itself (LUMI_APP_ROOT above the executable's "config" folder): every
      saved value would equal the base, and the next save would leave it out }
    if not SamePath(ExpandFileName(LayerFile), ExpandFileName(FileToRead)) and
      (if LayerFile = MachineFile then ReadMachineLayer(LayerFile, Layer) else ReadLayer(LayerFile, Layer, _)) then
    begin
      ApplyLayer(Layer, LayerFile);
      for var Index := 0 to Layer.Count - 1 do
        if FDefaults.IndexOf(Layer.Path(Index)) >= 0 then
          FBase.Put(Layer.Path(Index), Layer.Json(Index));
    end;
  { the user's }
  FUserFile := FileToRead;
  FUserStamp := FileStamp(FileToRead);
  FUserUnread := not ReadLayer(FileToRead, FUser, var Migrated) and FileExists(FileToRead);
  ApplyLayer(FUser, FileToRead);
  ReadSecrets;
  ReadOverrides;
  ApplyLayer(FOverrides, 'override');
  if Migrated then
    Save;
end;

procedure TSettingsStore.Save;
begin
  var Mutex := EnterSettings;
  defer LeaveSettings(Mutex);
  Follow(False);
  var Taken := TakeOthers;
  var Current := autofree TFlatJson.Create;
  var ToWrite := autofree TFlatJson.Create;
  ReadObject(FTarget, Current);
  ToWrite.Put('$version', IntToStr(FVersion));
  for var Index := 0 to Current.Count - 1 do
  begin
    var SettingPath := Current.Path(Index);
    var Json := Current.Json(Index);
    { an override still in effect is not the user's choice: keep theirs }
    if FOverrides.TryGet(SettingPath, var OverrideJson) and (OverrideJson = Json) then
    begin
      if FUser.TryGet(SettingPath, var UserJson) then
        ToWrite.Put(SettingPath, UserJson);
      Continue;
    end;
    if not FBase.TryGet(SettingPath, var BaseJson) or (BaseJson <> Json) then
      ToWrite.Put(SettingPath, Json);
  end;
  { keys this version does not know (a newer version wrote them): kept }
  for var Index := 0 to FUser.Count - 1 do
    if FDefaults.IndexOf(FUser.Path(Index)) < 0 then
      ToWrite.Put(FUser.Path(Index), FUser.Json(Index));
  if FUserUnread then
    KeepUnread(FUserFile, $'{FUserFile} could not be read, and is not written over');
  FUserUnread := False;
  ToWrite.SaveToFile(FUserFile);
  ToWrite.Remove('$version');
  FUser.Assign(ToWrite);
  FUserStamp := FileStamp(FUserFile);
  WriteSecrets;
  if Taken and Assigned(FOnChanged) then
    FOnChanged(Self);
end;

function TSettingsStore.TakeOthers: Boolean;
begin
  Result := False;
  var Stamp := FileStamp(FUserFile);
  { never read here, as it was, or taken away: what is here is written }
  if (FUserStamp = '') or (Stamp = FUserStamp) or (Stamp = '-') then
    Exit;
  var Theirs := autofree TFlatJson.Create;
  if not ReadLayer(FUserFile, Theirs, _) then
  begin
    FUserUnread := FileExists(FUserFile);
    Exit;
  end;
  var Current := autofree TFlatJson.Create;
  ReadObject(FTarget, Current);
  for var I := 0 to Current.Count - 1 do
  begin
    var SettingPath := Current.Path(I);
    { the one an override hides is kept by Save }
    if FOverrides.TryGet(SettingPath, var OverrideJson) and (OverrideJson = Current.Json(I)) then
      Continue;
    if not FUser.TryGet(SettingPath, var Known) and not FBase.TryGet(SettingPath, Known) then
      Continue;
    if not Theirs.TryGet(SettingPath, var Their) and not FBase.TryGet(SettingPath, Their) then
      Continue;
    if (Current.Json(I) = Known) and (Their <> Known) and WriteValue(FTarget, SettingPath, Their, _) then
      Result := True;
  end;
  FUser.Assign(Theirs);
  FUserStamp := Stamp;
  FUserUnread := False;
end;

function TSettingsStore.CheckForChanges: Boolean;
begin
  FPaths.RefreshSettings;
  { a drive that was taken out may come back: saving says so, looking does not }
  if FPaths.SettingsProblem <> '' then
    Exit(False);
  if Follow(True) then
    Exit(True);
  Result := FileStamp(FUserFile) <> FUserStamp;
  if Result then
  begin
    Reload;
    if Assigned(FOnChanged) then
      FOnChanged(Self);
  end;
end;
{ ---- TSecrets ---- }

constructor TSecrets.Create(const AAppId: string);
begin
  inherited Create;
  FPrefix := $'lumi:{AAppId}:';
end;

{$IFDEF MSWINDOWS}
function TSecrets.Read(const AKey: string; out AValue: string): Boolean;
var
  Credential: PCREDENTIALW;
  Secret: UnicodeString;
begin
  AValue := '';
  Credential := nil;
  Result := CredReadW(PWideChar(UnicodeString(FPrefix + AKey)), CRED_TYPE_GENERIC, 0, @Credential);
  if not Result then
    Exit;
  defer CredFree(Credential);
  SetString(Secret, PWideChar(Credential^.CredentialBlob), Credential^.CredentialBlobSize div 2);
  AValue := string(Secret);
end;

procedure TSecrets.Write(const AKey, AValue: string);
begin
  var Target := UnicodeString(FPrefix + AKey);
  var UserName := UnicodeString(AKey);
  var Secret := UnicodeString(AValue);
  var Credential: CREDENTIALW;
  { FillChar: a Default() copy of a record this size calls FPC_MOVE, which the rtl package does not export }
  FillChar(Credential, SizeOf(Credential), 0);
  Credential.Type := CRED_TYPE_GENERIC;
  Credential.TargetName := PWideChar(Target);
  Credential.UserName := PWideChar(UserName);
  Credential.CredentialBlobSize := Length(Secret) * 2;
  Credential.CredentialBlob := PByte(PWideChar(Secret));
  Credential.Persist := CRED_PERSIST_LOCAL_MACHINE;
  if not CredWriteW(Credential, 0) then
    RaiseLastOSError;
end;

procedure TSecrets.Delete(const AKey: string);
begin
  CredDeleteW(PWideChar(UnicodeString(FPrefix + AKey)), CRED_TYPE_GENERIC, 0);
end;
{$ENDIF}

{ ---- TAppConfig ---- }

class function TAppConfig.GetDefault: TAppConfig;
begin
  if not Assigned(FDefault) then
  begin
    { two threads asking at once: one is kept }
    var Made := TAppConfig.Create(TAppInfo.Paths.SettingsFile('config'));
    Made.FFollows := True;
    if InterlockedCompareExchange(Pointer(FDefault), Pointer(Made), nil) <> nil then
      Made.Free;
  end;
  Result := FDefault;
end;

class function TAppConfig.HasDefault: Boolean;
begin
  Result := Assigned(FDefault);
end;

class destructor TAppConfig.Destroy;
begin
  FreeAndNil(FDefault);
end;

constructor TAppConfig.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
  FAutoSave := True;
  FValues := TFlatJson.Create;
  FFileValues := TFlatJson.Create;
  FLock := TCriticalSection.Create;
  Reload;
end;

destructor TAppConfig.Destroy;
begin
  FFileValues.Free;
  FValues.Free;
  FLock.Free;
  inherited Destroy;
end;

function TAppConfig.TryGet(const AName: string; out AJson: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FValues.TryGet(AName, AJson);
  finally
    FLock.Leave;
  end;
end;

procedure TAppConfig.Put(const AName, AJson: string);
begin
  FLock.Enter;
  defer FLock.Leave;
  { no other copy of the application writes between the reading and the saving }
  var Mutex: HANDLE := if FAutoSave then EnterSettings else 0;
  defer LeaveSettings(Mutex);
  BeforeChange;
  CheckName(AName);
  FValues.Put(AName, AJson);
  Changed;
end;

{ the value or the group AName cannot be there together with ('' when there is none) }
function InTheWay(AValues: TFlatJson; const AName: string): string;
begin
  for var I := 0 to AValues.Count - 1 do
  begin
    var Path := AValues.Path(I);
    if AName.StartsWith(Path + '.', True) or Path.StartsWith(AName + '.', True) then
      Exit(Path);
  end;
  Result := '';
end;

procedure TAppConfig.CheckName(const AName: string);
begin
  var Other := InTheWay(FValues, AName);
  if Other <> '' then
    raise EArgumentException.Create($'"{AName}" cannot be written: there is "{Other}", and a name is either a value or ' +
      'a group of values. Use another name, or Delete the one that is there');
end;

procedure TAppConfig.TakeOthers;
begin
  var Stamp := FileStamp(FFileName);
  { the file was taken away: what is here is written again }
  if (Stamp = FStamp) or (Stamp = '-') then
    Exit;
  var Theirs := autofree TFlatJson.Create;
  try
    Theirs.LoadFromFile(FFileName);
  except
    { it cannot be opened now: the caller hears of it, and nothing is changed }
    on EStreamError do
      raise;
    on E: Exception do
    begin
      { damaged meanwhile: what is here is whole, and the save puts the damaged one aside }
      FLoadError := E.Message;
      FStamp := Stamp;
      Exit;
    end;
  end;
  var Merged := autofree TFlatJson.Create;
  Merged.Assign(Theirs);
  for var I := 0 to FFileValues.Count - 1 do
    if FValues.IndexOf(FFileValues.Path(I)) < 0 then
      Merged.Remove(FFileValues.Path(I));
  for var I := 0 to FValues.Count - 1 do
  begin
    var Path := FValues.Path(I);
    if FFileValues.TryGet(Path, var Known) and (Known = FValues.Json(I)) then
      Continue;
    var Other := InTheWay(Merged, Path);
    while Other <> '' do
    begin
      Merged.Remove(Other);
      Other := InTheWay(Merged, Path);
    end;
    Merged.Put(Path, FValues.Json(I));
  end;
  FValues.Assign(Merged);
  FFileValues.Assign(Theirs);
  FLoadError := '';
  FStamp := Stamp;
end;

procedure TAppConfig.ReadFile;
begin
  FLoadError := '';
  FStamp := FileStamp(FFileName);
  try
    FValues.LoadFromFile(FFileName);
  except
    on E: Exception do
    begin
      FValues.Clear;
      FLoadError := E.Message;
    end;
  end;
  FFileValues.Assign(FValues);
end;

procedure TAppConfig.Reload;
begin
  FLock.Enter;
  try
    if FFollows then
    begin
      TAppInfo.Paths.RefreshSettings;
      FFileName := TAppInfo.Paths.SettingsFile('config');
    end;
    ReadFile;
  finally
    FLock.Leave;
  end;
end;

{ as TSettingsStore.Follow }
procedure TAppConfig.Follow(AReload: Boolean);
begin
  if not FFollows then
    Exit;
  TAppInfo.Paths.RefreshSettings;
  var NewFile := TAppInfo.Paths.SettingsFile('config');
  if SamePath(NewFile, FFileName) then
    Exit;
  if (FileStamp(FFileName) = FStamp) and SameFiles(FFileName, NewFile) then
  begin
    FFileName := NewFile;
    FStamp := FileStamp(NewFile);
    Exit;
  end;
  if not AReload then
    raise ESettingsLocation.Create($'The settings are in {NewFile} now, and they are not the ones that were read: ' +
      'Reload before saving');
  FFileName := NewFile;
  ReadFile;
end;

{ saved at once: the change is made to what is in the file, wherever that is now. With AutoSave off the values here
  are not the file's, and Save is where it matters }
procedure TAppConfig.BeforeChange;
begin
  if not FAutoSave then
    Exit;
  Follow(True);
  TakeOthers;
end;

procedure TAppConfig.Save;
begin
  FLock.Enter;
  try
    var Mutex := EnterSettings;
    defer LeaveSettings(Mutex);
    Follow(False);
    TakeOthers;
    { a file that could not be read is kept beside the new one (.bad): the store started empty, and saving it over
      the file took every setting the user had for one damaged character }
    if FLoadError <> '' then
    begin
      KeepUnread(FFileName, FLoadError);
      FLoadError := '';
    end;
    FValues.SaveToFile(FFileName);
    FFileValues.Assign(FValues);
    FStamp := FileStamp(FFileName);
  finally
    FLock.Leave;
  end;
end;

procedure TAppConfig.Changed;
begin
  if FAutoSave then
    Save;
end;

function TAppConfig.ReadString(const AName, ADefault: string): string;
begin
  Result := ADefault;
  if not TryGet(AName, var Json) then
    Exit;
  var Value := ParseJsonValue(Json);
  case VarType(Value) of
    varString, varUString, varOleStr: Result := VarToStr(Value);
    varNull, varEmpty: ;
  else
    Result := Json;
  end;
end;

function TAppConfig.ReadInt64(const AName: string; ADefault: Int64): Int64;
begin
  Result := ADefault;
  if TryGet(AName, var Json) and not TryStrToInt64(Json, Result) then
    Result := ADefault;
end;

function TAppConfig.ReadInteger(const AName: string; ADefault: Integer): Integer;
begin
  var Value := ReadInt64(AName, ADefault);
  Result := if (Value >= Low(Integer)) and (Value <= High(Integer)) then Integer(Value) else ADefault;
end;

function TAppConfig.ReadBool(const AName: string; ADefault: Boolean): Boolean;
begin
  Result := ADefault;
  if not TryGet(AName, var Json) then
    Exit;
  if Json = 'true' then
    Result := True
  else if Json = 'false' then
    Result := False;
end;

function TAppConfig.ReadFloat(const AName: string; ADefault: Double): Double;
begin
  Result := ADefault;
  if not TryGet(AName, var Json) then
    Exit;
  Result := case Json of
    '"NaN"': Double.NaN;
    '"Infinity"': Double.PositiveInfinity;
    '"-Infinity"': Double.NegativeInfinity;
  else
    StrToFloatDef(Json, ADefault, Invariant);
end;

procedure TAppConfig.WriteString(const AName, AValue: string);
begin
  Put(AName, JsonQuote(AValue));
end;

procedure TAppConfig.WriteInt64(const AName: string; AValue: Int64);
begin
  Put(AName, IntToStr(AValue));
end;

procedure TAppConfig.WriteInteger(const AName: string; AValue: Integer);
begin
  WriteInt64(AName, AValue);
end;

procedure TAppConfig.WriteBool(const AName: string; AValue: Boolean);
begin
  Put(AName, JsonBool[AValue]);
end;

procedure TAppConfig.WriteFloat(const AName: string; AValue: Double);
begin
  Put(AName, FloatJson(AValue));
end;

function TAppConfig.Has(const AName: string): Boolean;
begin
  Result := TryGet(AName, var Json);
end;

procedure TAppConfig.Delete(const AName: string);
begin
  FLock.Enter;
  defer FLock.Leave;
  var Mutex: HANDLE := if FAutoSave then EnterSettings else 0;
  defer LeaveSettings(Mutex);
  BeforeChange;
  var Prefix := AName + '.';
  var Removed := False;
  for var I := FValues.Count - 1 downto 0 do
  begin
    var Path := FValues.Path(I);
    if SameText(Path, AName) or SameText(Copy(Path, 1, Length(Prefix)), Prefix) then
    begin
      FValues.Remove(Path);
      Removed := True;
    end;
  end;
  if Removed then
    Changed;
end;

function TAppConfig.Names(const AGroup: string): TArray<string>;
begin
  FLock.Enter;
  defer FLock.Leave;
  Result := nil;
  var Prefix := if AGroup = '' then '' else AGroup + '.';
  for var I := 0 to FValues.Count - 1 do
    if SameText(Copy(FValues.Path(I), 1, Length(Prefix)), Prefix) then
      Result := Result + [FValues.Path(I)];
end;

{ the group an object has when none is given: [Persistent('name')] on its class, else its name without the T }
function DefaultGroupOf(AObject: TObject): string;
begin
  Result := AObject.ClassName;
  if (Length(Result) > 1) and (Result[1] = 'T') and (Result[2] = UpCase(Result[2])) and (Result[2] <> 'T') then
    Delete(Result, 1, 1);
  var ClassAttribute := FindAttribute(GetAttributeTable(AObject.ClassInfo), PersistentAttribute);
  if Assigned(ClassAttribute) then
  begin
    defer ClassAttribute.Free;
    if PersistentAttribute(ClassAttribute).Name <> '' then
      Result := PersistentAttribute(ClassAttribute).Name;
  end;
end;

procedure TAppConfig.WriteObject(ASource: TObject);
begin
  WriteObject('', ASource);
end;

procedure TAppConfig.WriteObject(const AGroup: string; ASource: TObject);
begin
  var Group := if AGroup = '' then DefaultGroupOf(ASource) else AGroup;
  FLock.Enter;
  defer FLock.Leave;
  var Mutex: HANDLE := if FAutoSave then EnterSettings else 0;
  defer LeaveSettings(Mutex);
  BeforeChange;
  { a value the group would be in ('A' for 'A.B') }
  for var I := 0 to FValues.Count - 1 do
    if Group.StartsWith(FValues.Path(I) + '.', True) then
      CheckName(Group);
  { the group is written whole: what the object no longer has is not left behind }
  var Saved := FAutoSave;
  FAutoSave := False;
  try
    Delete(Group);
    var Values := autofree TFlatJson.Create;
    System.Settings.ReadObject(ASource, Values);
    for var I := 0 to Values.Count - 1 do
      FValues.Put(Group + '.' + Values.Path(I), Values.Json(I));
  finally
    FAutoSave := Saved;
  end;
  Changed;
end;

function TAppConfig.ReadObject(ATarget: TObject; AProblems: TStrings): Boolean;
begin
  Result := ReadObject('', ATarget, AProblems);
end;

function TAppConfig.ReadObject(const AGroup: string; ATarget: TObject; AProblems: TStrings): Boolean;
begin
  var Group := if AGroup = '' then DefaultGroupOf(ATarget) else AGroup;
  var Own := autofree TFlatJson.Create;
  System.Settings.ReadObject(ATarget, Own);
  Result := False;
  for var I := 0 to Own.Count - 1 do
    if TryGet(Group + '.' + Own.Path(I), var Json) then
    begin
      Result := True;
      if not WriteValue(ATarget, Own.Path(I), Json, var Error) and Assigned(AProblems) then
        AProblems.Add($'{Group}.{Own.Path(I)}: {Error}');
    end;
end;

{ ---- window state ---- }

function ReadWindowState(APaths: TAppPaths; const AKey: string; out AState: TWindowState): Boolean;
var
  Store: TFlatJson;

  function ReadInt(const AName: string; out AValue: Integer): Boolean;
  begin
    Result := Store.TryGet($'{AKey}.{AName}', var Json) and TryStrToInt(Json, AValue);
  end;

begin
  AState := Default(TWindowState);
  Store := autofree TFlatJson.Create;
  if not (try Store.LoadFromFile(APaths.StateFile) except False) then
    Exit(False);
  Result := ReadInt('left', AState.Left) and ReadInt('top', AState.Top) and ReadInt('width', AState.Width) and
    ReadInt('height', AState.Height) and ReadInt('dpi', AState.Dpi) and (AState.Width > 0) and
    (AState.Height > 0) and (AState.Dpi > 0);
  AState.Maximized := Store.TryGet($'{AKey}.maximized', var MaximizedJson) and (MaximizedJson = 'true');
end;

procedure WriteWindowState(APaths: TAppPaths; const AKey: string; const AState: TWindowState);
begin
  var Store := autofree TFlatJson.Create;
  var Mutex := EnterSettings;
  defer LeaveSettings(Mutex);
  { written as the application ends: where the settings are by then }
  APaths.RefreshSettings;
  var FileToWrite := APaths.StateFile;
  try
    Store.LoadFromFile(FileToWrite);
  except
    Store.Clear;  { a damaged file: start again }
  end;
  Store.Put($'{AKey}.left', IntToStr(AState.Left));
  Store.Put($'{AKey}.top', IntToStr(AState.Top));
  Store.Put($'{AKey}.width', IntToStr(AState.Width));
  Store.Put($'{AKey}.height', IntToStr(AState.Height));
  Store.Put($'{AKey}.dpi', IntToStr(AState.Dpi));
  Store.Put($'{AKey}.maximized', JsonBool[AState.Maximized]);
  Store.SaveToFile(FileToWrite);
end;

{ ---- where the settings are ---- }

{$IFDEF MSWINDOWS}
{ why files cannot be made in AFolder ('' when they can). Tried, not asked: the rights of a folder, a share and a
  write-protected disk are not told by one question. The folder itself is not made. }
function FolderProblem(const AFolder: string): string;
begin
  var Existing := AFolder;
  while not DirectoryExists(Existing) do
  begin
    if FileExists(Existing) then
      Exit($'{Existing} is a file, not a folder');
    var Parent := ExtractFileDir(Existing);
    if (Parent = '') or (Parent = Existing) then
      Exit($'{AFolder} cannot be reached');
    Existing := Parent;
  end;
  var Probe := UnicodeString($'{ExcludeTrailingPathDelimiter(Existing)}\~lumi{GetCurrentProcessId}.tmp');
  if Existing <> AFolder then
  begin
    { its first missing folder }
    if not CreateDirectoryW(PWideChar(Probe)) then
      Exit($'{AFolder} cannot be made: {SysErrorMessage(GetLastError)}');
    RemoveDirectoryW(PWideChar(Probe));
    Exit('');
  end;
  var ProbeFile := CreateFileW(PWideChar(Probe), GENERIC_WRITE, FILE_SHARE_MODE(0), nil, CREATE_ALWAYS,
    FILE_FLAG_DELETE_ON_CLOSE, 0);
  if ProbeFile = INVALID_HANDLE_VALUE then
    Exit($'{AFolder} cannot be written to: {SysErrorMessage(GetLastError)}');
  CloseHandle(ProbeFile);
  Result := '';
end;
{$ENDIF}

function PlaceProblem(const APlace: TSettingsPlace): string;
begin
  Result := FolderProblem(APlace.Folder);
  if (Result = '') and (APlace.StateFolder <> APlace.Folder) then
    Result := FolderProblem(APlace.StateFolder);
end;

function SamePlace(const AFirst, ASecond: TSettingsPlace): Boolean;
begin
  Result := SamePath(AFirst.FileOf('settings'), ASecond.FileOf('settings')) and
    SamePath(AFirst.StateFile, ASecond.StateFile);
end;

const
  CannotLeaveRoot = 'The settings are where LUMI_APP_ROOT says; they cannot be moved';

type
  { one settings file, where it is and where it would be }
  TSettingsMove = record
    Source, Target: string;
  end;

{ The settings files of the place in use, with their files in APlace: those of the objects in use, config.json, the
  windows' places, and the settings an earlier run saved (they carry "$version") that this one has not loaded. A
  folder may hold other files too: they are not the settings', and are not touched. }
function MovesTo(const APlace: TSettingsPlace): TArray<TSettingsMove>;
begin
  var Paths := TAppInfo.Paths;
  var Current := Paths.Place;
  var Names := autofree TStringList.Create;
  Names.CaseSensitive := False;
  Names.Add('config');
  if Assigned(Stores) then
    for var I := 0 to Stores.Count - 1 do
    begin
      var Store := TSettingsStore(Stores[I]);
      if (Store.FPaths = Paths) and (Names.IndexOf(Store.Name) < 0) then
        Names.Add(Store.Name);
    end;
  if (Paths.SettingsProblem = '') and DirectoryExists(Current.Folder) then
    for var Found in TDirectory.GetFiles(Current.Folder, Current.Prefix + '*.json') do
    begin
      var FoundName := ChangeFileExt(ExtractFileName(Found), '').Substring(Length(Current.Prefix));
      { a short name lets "*.json" match longer extensions too }
      if (FoundName = '') or not SameText(ExtractFileExt(Found), '.json') or (Names.IndexOf(FoundName) >= 0) or SamePath(Found, Current.StateFile) then
        Continue;
      if ReadUtf8File(Found, var Text) and (Pos('"$version"', Text) > 0) then
        Names.Add(FoundName);
    end;
  Result := nil;
  for var Name in Names do
  begin
    var Item: TSettingsMove;
    Item.Source := Current.FileOf(Name);
    Item.Target := APlace.FileOf(Name);
    if SamePath(Item.Target, APlace.StateFile) then
      raise ESettingsLocation.Create($'The settings called "{Name}" would be the same file as the windows'' places ' +
        $'({Item.Target})');
    Result := Result + [Item];
  end;
  var State: TSettingsMove;
  State.Source := Current.StateFile;
  State.Target := APlace.StateFile;
  Result := Result + [State];
  { nothing can be read there: no source }
  if Paths.SettingsProblem <> '' then
    for var I := 0 to High(Result) do
      Result[I].Source := '';
end;

{ the files in the new place that say something else than the ones in use }
function OtherFiles(const AMoves: TArray<TSettingsMove>): TArray<string>;
begin
  Result := nil;
  for var Item in AMoves do
    if FileExists(Item.Target) and not SameFiles(Item.Source, Item.Target) then
      Result := Result + [Item.Target];
end;

class function TSettingsLocations.Check(ALocation: TSettingsLocation; const AFolder: string): TSettingsLocationCheck;
begin
  Result := Default(TSettingsLocationCheck);
  var Paths := TAppInfo.Paths;
  Paths.RefreshSettings;
  if (Paths.SettingsLocation = slAppRoot) or (ALocation = slAppRoot) then
  begin
    Result.Folder := Paths.SettingsFolder;
    Result.Problem := CannotLeaveRoot;
    Exit;
  end;
  try
    var Place := Paths.PlaceOf(ALocation, AFolder);
    Result.Folder := Place.Folder;
    Result.Problem := PlaceProblem(Place);
    if Result.Problem = '' then
      Result.ExistingFiles := OtherFiles(MovesTo(Place));
  except
    on E: Exception do
      Result.Problem := E.Message;
  end;
  Result.Usable := Result.Problem = '';
end;

type
  { What Change has done to files, to take it back. Until the new place is written down nothing of it counts, so
    what cannot be taken back is only litter. }
  TFileChanges = class
  private
    { each: the file written, and the copy of what it was ('' when it was not there) }
    FWritten, FBefore: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    { keep what AFileName is now, in a file beside it (AMark); its name }
    procedure Keep(const AFileName, AMark: string);
    procedure TakeBack;
  end;

constructor TFileChanges.Create;
begin
  inherited Create;
  FWritten := TStringList.Create;
  FBefore := TStringList.Create;
end;

destructor TFileChanges.Destroy;
begin
  FBefore.Free;
  FWritten.Free;
  inherited Destroy;
end;

procedure WriteChecked(const AFileName: string; const ABytes: TBytes);
begin
  try
    TAtomicFile.WriteAllBytes(AFileName, ABytes);
  except
    on E: Exception do
      raise ESettingsLocation.Create($'{AFileName} could not be written: {E.Message}');
  end;
  var Written := TFile.ReadAllBytes(AFileName);
  if (Length(Written) <> Length(ABytes)) or
    ((Length(ABytes) > 0) and not CompareMem(@Written[0], @ABytes[0], Length(ABytes))) then
    raise ESettingsLocation.Create($'{AFileName} was not written correctly');
end;

procedure TFileChanges.Keep(const AFileName, AMark: string);
begin
  var Before := '';
  if FileExists(AFileName) then
  begin
    Before := $'{AFileName}.{AMark}';
    var Number := 1;
    while FileExists(Before) do
    begin
      Number += 1;
      Before := $'{AFileName}.{Number}.{AMark}';
    end;
    WriteChecked(Before, TFile.ReadAllBytes(AFileName));
  end;
  FWritten.Add(AFileName);
  FBefore.Add(Before);
end;

procedure TFileChanges.TakeBack;
begin
  for var I := FWritten.Count - 1 downto 0 do
  begin
    if FBefore[I] = '' then
      DeleteFile(FWritten[I])
    { the one that could not be written: it is still what it was }
    else if SameFiles(FBefore[I], FWritten[I]) then
      DeleteFile(FBefore[I])
    else
      ReplaceWith(FBefore[I], FWritten[I]);
  end;
end;

{ Write down that the settings are in APlace. What belongs to the program's folder goes beside the executable, for
  everyone who runs it from there; the user's folders and a chosen folder are this user's business. The last file
  written or removed is the one that decides, so there is no moment at which neither place is named. }
procedure RecordPlace(const APlace: TSettingsPlace; AChanges: TFileChanges);

  procedure Put(const AFileName: string; AForThisCopy: Boolean);
  begin
    AChanges.Keep(AFileName, 'old');
    WriteChecked(AFileName, TEncoding.UTF8.GetBytes(TAppInfo.Paths.RecordText(APlace, AForThisCopy)));
  end;

  procedure Remove(const AFileName: string);
  begin
    if not FileExists(AFileName) then
      Exit;
    AChanges.Keep(AFileName, 'old');
    if not DeleteFile(AFileName) then
      RaiseLastOSError;
  end;

begin
  var Paths := TAppInfo.Paths;
  var WithProgram := APlace.Location in [slExe, slExeConfig, slUserData];
  if WithProgram and (FolderProblem(Paths.ExeDir) = '') then
  begin
    Put(Paths.ExeRecordFile, False);
    Remove(Paths.CopyRecordFile);
  end
  { a place beside this executable says nothing about the application's other copies, and a user's choice against
    what is written beside the executable is one for this copy }
  else if WithProgram or Paths.Portable or FileExists(Paths.ExeRecordFile) or FileExists(Paths.CopyRecordFile) then
    Put(Paths.CopyRecordFile, True)
  else if APlace.Location = slUser then
    Remove(Paths.UserRecordFile)
  else
    Put(Paths.UserRecordFile, False);
end;

class procedure TSettingsLocations.Change(ALocation: TSettingsLocation; const AFolder: string;
  AExisting: TExistingSettings);
begin
  var Paths := TAppInfo.Paths;
  { the values first, then the settings: the order in which TAppConfig.Save takes them }
  var Config: TAppConfig := if TAppConfig.HasDefault then TAppConfig.Default else nil;
  if Assigned(Config) then
    Config.FLock.Enter;
  try
    var Mutex := EnterSettings;
    defer LeaveSettings(Mutex);
    Paths.RefreshSettings;
    if (Paths.SettingsLocation = slAppRoot) or (ALocation = slAppRoot) then
      raise ESettingsLocation.Create(CannotLeaveRoot);
    var Place := Paths.PlaceOf(ALocation, AFolder);
    var Lost := Paths.SettingsProblem;
    if (Lost = '') and SamePlace(Place, Paths.Place) then
      Exit;
    if (Lost <> '') and (AExisting <> esUse) then
      raise ESettingsLocation.Create(Lost + '. Nothing can be taken along from there');
    var Problem := PlaceProblem(Place);
    if Problem <> '' then
      raise ESettingsLocation.Create(Problem);
    var Moves := MovesTo(Place);
    var Others := OtherFiles(Moves);
    if (Length(Others) > 0) and (AExisting = esRaise) then
    begin
      var Error := ESettingsExist.Create('Other settings are there already: ' + string.Join(', ', Others));
      Error.Files := Others;
      raise Error;
    end;

    var Changes := autofree TFileChanges.Create;
    var Records := autofree TFileChanges.Create;
    var Mark := FormatDateTime('yyyymmdd-hhnnss', Now) + '.bak';
    try
      ForceDirectories(Place.Folder);
      ForceDirectories(Place.StateFolder);
      for var Item in Moves do
      begin
        var Taken := FileExists(Item.Source);
        if FileExists(Item.Target) then
        begin
          if (AExisting = esUse) or SameFiles(Item.Source, Item.Target) then
            Continue;
        end
        else if not Taken then
          Continue;
        Changes.Keep(Item.Target, Mark);
        if Taken then
          WriteChecked(Item.Target, TFile.ReadAllBytes(Item.Source))
        { only the other settings had it: left there, it would now be read as this application's }
        else if not DeleteFile(Item.Target) then
          RaiseLastOSError;
      end;
      RecordPlace(Place, Records);
      Paths.RefreshSettings;
      if (Paths.SettingsProblem <> '') or not SamePlace(Place, Paths.Place) then
        raise ESettingsLocation.Create($'The settings'' new place could not be written down ({Place.Folder})');
    except
      { the place first: while it names the new one, its files are needed }
      Records.TakeBack;
      Changes.TakeBack;
      Paths.RefreshSettings;
      raise;
    end;
    for var Before in Records.FBefore do
      if Before <> '' then
        DeleteFile(Before);
    if Assigned(Config) then
      Config.Follow(True);
  finally
    if Assigned(Config) then
      Config.FLock.Leave;
  end;
  { the objects in use go on in the new place; other values there are read, and OnChanged runs }
  if Assigned(Stores) then
    for var I := Stores.Count - 1 downto 0 do
      if TSettingsStore(Stores[I]).FPaths = Paths then
        TSettingsStore(Stores[I]).Follow(True);
end;

initialization
  Invariant := DefaultFormatSettings;
  Invariant.DecimalSeparator := '.';
  Invariant.ThousandSeparator := #0;

end.
