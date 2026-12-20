unit Vcl.Settings;

{ Where an application keeps its files, and its settings - one rule for every
  application instead of each inventing its own (INI here, the registry
  there).

  TAppPaths: the folders, from Windows' known folders:
    Config   %APPDATA%\Company\App       roaming: settings
    Data     %LOCALAPPDATA%\Company\App  this machine: window positions, data
    Cache    Data\Cache, Logs  Data\Logs
    Machine  %PROGRAMDATA%\Company\App   for every user (administrators)
  A file named "portable" next to the executable keeps everything in a
  "data" folder beside it; LUMI_APP_ROOT does the same for any folder (tests).

  Settings: any object. Its published properties are read and written by
  RTTI, nested objects are groups, attributes say the rest:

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
    3. Machine\name.json (an administrator's policy)
    4. Config\name.json (the user's: the only one Save writes)
    5. environment variables PREFIX_PATH (APPTEST_PAGESIZE,
       APPTEST_WINDOW_WIDTH) and command-line options --set Path=Value;
       never saved
  Save writes only what differs from layers 1-3, atomically (a crash leaves
  the old file or the new one, never half of one), with "$version"; an
  older file goes through the migration given to LoadSettings. Unknown keys
  and values of the wrong type are reported in Problems, not raised. }

interface

uses
  SysUtils, Classes, TypInfo;

type
  { [Persistent('name')] on a published property: its key in the file
    (default: the property's name). On a class: the file's name (default
    'settings') and the settings' version. }
  PersistentAttribute = class(TCustomAttribute)
  private
    FName: string;
    FVersion: Integer;
  public
    constructor Create(const AName: string; AVersion: Integer = 1);
    property Name: string read FName;
    property Version: Integer read FVersion;
  end;

  { [Transient]: a published property that is not a setting }
  TransientAttribute = class(TCustomAttribute);

  { [Secret]: a string property kept in the Windows Credential Manager }
  SecretAttribute = class(TCustomAttribute);

  TAppPaths = class
  private
    FFolder, FExeDir, FRoot: string;
    FPortable: Boolean;
    function KnownFolder(const AFolderId: TGUID): string;
  public
    { ACompany may be empty: then the folders are just AName }
    constructor Create(const ACompany, AName: string);
    function Config: string;
    function Data: string;
    function Cache: string;
    function Logs: string;
    function Machine: string;
    function Documents: string;
    function ExeDir: string;
    { portable (a "portable" file next to the executable) }
    property Portable: Boolean read FPortable;
    { the folder everything is under when portable or LUMI_APP_ROOT is set, else '' }
    property Root: string read FRoot;
  end;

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

  { Passwords and tokens: the Windows Credential Manager, per application. }
  TSecrets = class
  private
    FPrefix: string;
  public
    constructor Create(const AAppId: string);
    function Read(const AKey: string; out AValue: string): Boolean;
    procedure Write(const AKey, AValue: string);
    procedure Delete(const AKey: string);
  end;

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
    FUserStamp: string;
    FOnChanged: TNotifyEvent;
    function ReadLayer(const AFileName: string; ALayer: TFlatJson; out AMigrated: Boolean): Boolean;
    procedure ApplyLayer(ALayer: TFlatJson; const ASource: string);
    procedure ReadOverrides;
    procedure ReadSecrets;
    procedure WriteSecrets;
    function UserFile: string;
  public
    { the file's name and version come from the target class's
      [Persistent(...)]; AEnvPrefix names the environment variables (APPTEST:
      APPTEST_PAGESIZE); ASecrets keeps [Secret] properties. The target's
      current values are its defaults. }
    constructor Create(ATarget: TObject; APaths: TAppPaths; ASecrets: TSecrets; const AEnvPrefix: string;
      const AMigration: TSettingsMigration = nil);
    destructor Destroy; override;
    procedure Reload;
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
      says why, and it is replaced by the next save. }
  TAppConfig = class
  private
    FFileName: string;
    FValues: TFlatJson;
    FAutoSave: Boolean;
    FLoadError: string;
    procedure Changed;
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
  end;

  { A window's place, for TForm.RememberState (Data\state.json). }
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
  Variants, Vcl.Rtti, Vcl.CommandLine, System.JsonDataObjects,
  Win32.Foundation, Win32.UI.Shell, Win32.System.Com, Win32.Storage.FileSystem, Win32.Security.Credentials;

constructor PersistentAttribute.Create(const AName: string; AVersion: Integer);
begin
  inherited Create;
  FName := AName;
  FVersion := AVersion;
end;
var
  Invariant: TFormatSettings;

const
  JsonBool: array[Boolean] of string = ('false', 'true');

function JsonQuote(const AText: string): string;
begin
  Result := JsonValueText(AText);
end;

{ ---- TAppPaths ---- }

constructor TAppPaths.Create(const ACompany, AName: string);
begin
  inherited Create;
  FFolder := if ACompany <> '' then $'{ACompany}\{AName}' else AName;
  FExeDir := ExtractFilePath(ParamStr(0));
  FRoot := GetEnvironmentVariable('LUMI_APP_ROOT');
  if FRoot = '' then
  begin
    FPortable := FileExists(FExeDir + 'portable');
    if FPortable then
      FRoot := FExeDir + 'data';
  end;
  if FRoot <> '' then
    FRoot := ExcludeTrailingPathDelimiter(ExpandFileName(FRoot));
end;

function TAppPaths.KnownFolder(const AFolderId: TGUID): string;
begin
  Result := '';
  if SHGetKnownFolderPath(AFolderId, 0, 0, var FolderPath) >= 0 then
  begin
    defer CoTaskMemFree(FolderPath);
    Result := string(UnicodeString(PWideChar(FolderPath)));
  end;
end;

function TAppPaths.Config: string;
begin
  Result := if FRoot <> '' then FRoot + '\config' else KnownFolder(FOLDERID_RoamingAppData) + '\' + FFolder;
end;

function TAppPaths.Data: string;
begin
  Result := if FRoot <> '' then FRoot + '\data' else KnownFolder(FOLDERID_LocalAppData) + '\' + FFolder;
end;

function TAppPaths.Cache: string;
begin
  Result := if FRoot <> '' then FRoot + '\cache' else Data + '\Cache';
end;

function TAppPaths.Logs: string;
begin
  Result := if FRoot <> '' then FRoot + '\logs' else Data + '\Logs';
end;

function TAppPaths.Machine: string;
begin
  Result := if FRoot <> '' then FRoot + '\machine' else KnownFolder(FOLDERID_ProgramData) + '\' + FFolder;
end;

function TAppPaths.Documents: string;
begin
  Result := KnownFolder(FOLDERID_Documents);
end;

function TAppPaths.ExeDir: string;
begin
  Result := ExcludeTrailingPathDelimiter(FExeDir);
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

{ A parsed value back as JSON text. Plain values are written here:
  VariantSaveJson writes a Boolean as 1. }
function ValueToJson(const AValue: Variant): string;
begin
  Result := case VarType(AValue) of
    varBoolean: JsonBool[Boolean(AValue)];
    varNull, varEmpty: 'null';
    varShortInt, varSmallint, varInteger, varInt64, varByte, varWord, varLongWord, varQWord: IntToStr(Int64(AValue));
    varSingle, varDouble, varCurrency: FloatToStr(Double(AValue), Invariant);
  else
    if VarIsStr(AValue) then JsonQuote(string(AValue))
    else JsonValueText(AValue);
end;

procedure TFlatJson.LoadJson(const AText: string);

  procedure Walk(AObject: TJsonObject; const APrefix: string);
  begin
    for var Index := 0 to AObject.Count - 1 do
    begin
      var Name := AObject.Names[Index];
      var ItemPath := APrefix + Name;
      if AObject.Values[Name].IsNull then
        Put(ItemPath, 'null')
      else
        case AObject.Types[Name] of
          jdtObject: Walk(AObject.O[Name], ItemPath + '.');
          jdtArray: Put(ItemPath, AObject.A[Name].ToJSON(True));
          jdtString: Put(ItemPath, JsonQuote(AObject.S[Name]));
          jdtBool: Put(ItemPath, JsonBool[AObject.B[Name]]);
          jdtInt, jdtLong, jdtULong: Put(ItemPath, IntToStr(AObject.L[Name]));
          jdtFloat: Put(ItemPath, FloatToStr(AObject.F[Name], Invariant));
        else
          Put(ItemPath, JsonQuote(AObject.S[Name]));
        end;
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
    var Stream := autofree TFileStream.Create(TempName, fmCreate);
    if Length(Bytes) > 0 then
      Stream.WriteBuffer(Bytes[0], Length(Bytes));
    FlushFileBuffers(HANDLE(Stream.Handle));
  end;
  if not MoveFileExW(PWideChar(UnicodeString(TempName)), PWideChar(UnicodeString(AFileName)),
    MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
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

{ the property's key: [Persistent('key')] or its name }
function KeyOf(AProp: PPropInfo): string;
begin
  var Attribute := FindAttribute(AProp^.AttributeTable, PersistentAttribute);
  defer Attribute.Free;
  Result := if Assigned(Attribute) and (PersistentAttribute(Attribute).Name <> '') then
    PersistentAttribute(Attribute).Name else string(AProp^.Name);
end;

{ published objects that are part of their owner (groups), not references to
  other components }
function IsGroup(AObject: TObject): Boolean;
begin
  Result := (AObject is TPersistent) and not (AObject is TComponent);
end;

{ every setting and secret of AObject, groups included, with its dotted path }
procedure VisitProps(AObject: TObject; const APrefix: string; const AVisit: TPropVisitor);
var
  PropList: PPropList;
begin
  var PropCount := GetPropList(AObject, PropList);
  defer FreeMem(PropList);
  for var Index := 0 to PropCount - 1 do
  begin
    var Prop := PropList^[Index];
    if HasAttribute(Prop^.AttributeTable, TransientAttribute) then
      Continue;
    var PropPath := APrefix + KeyOf(Prop);
    if Prop^.PropType^.Kind = tkClass then
    begin
      var Group := GetObjectProp(AObject, Prop);
      if IsGroup(Group) then
        VisitProps(Group, PropPath + '.', AVisit);
    end
    else if (Prop^.GetProc <> nil) and (Prop^.SetProc <> nil) then
      AVisit(AObject, Prop, PropPath,
        if HasAttribute(Prop^.AttributeTable, SecretAttribute) then prSecret else prSetting);
  end;
end;

function PropToJson(AObject: TObject; AProp: PPropInfo): string;
begin
  Result := case AProp^.PropType^.Kind of
    tkInteger, tkInt64, tkQWord, tkChar, tkWChar: IntToStr(GetInt64Prop(AObject, AProp));
    tkBool: JsonBool[GetOrdProp(AObject, AProp) <> 0];
    tkEnumeration: JsonQuote(GetEnumProp(AObject, AProp));
    tkSet: JsonQuote(GetSetProp(AObject, AProp, True));
    tkFloat: FloatToStr(GetFloatProp(AObject, AProp), Invariant);
    tkUString, tkAString, tkSString, tkLString, tkWString: JsonQuote(GetTextProp(AObject, AProp));
  else
    '';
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
  Wanted: string;
  FoundOwner: TObject;
  FoundProp: PPropInfo;
begin
  Wanted := APath;
  FoundOwner := nil;
  FoundProp := nil;
  VisitProps(AObject, '',
    procedure(AOwner: TObject; AProp: PPropInfo; const APath: string; ARole: TPropRole)
    begin
      if ((ARole = prSetting) or AIncludeSecrets) and (FoundProp = nil) and SameText(APath, Wanted) then
      begin
        FoundOwner := AOwner;
        FoundProp := AProp;
      end;
    end);
  AOwner := FoundOwner;
  AProp := FoundProp;
  Result := FoundProp <> nil;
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

{ set one property from JSON text; AError says why not }
function WriteProp(AOwner: TObject; AProp: PPropInfo; const AJson: string; out AError: string): Boolean;
begin
  AError := '';
  var Value := ParseJsonValue(AJson);
  var IsText := VarIsStr(Value);
  var Text := if IsText then string(Value) else '';
  var IsNumber := VarIsNumeric(Value) and not VarIsType(Value, varBoolean);
  try
    case AProp^.PropType^.Kind of
      tkInteger, tkInt64, tkQWord, tkChar, tkWChar:
        if IsNumber and VarIsOrdinal(Value) then
          SetInt64Prop(AOwner, AProp, Value)
        else
          AError := 'an integer was expected';
      tkBool:
        if VarIsType(Value, varBoolean) then
          SetOrdProp(AOwner, AProp, Ord(Boolean(Value)))
        else
          AError := 'true or false was expected';
      tkEnumeration:
        begin
          var Ordinal := if IsText then GetEnumValue(AProp^.PropType, Text) else -1;
          if Ordinal >= 0 then
            SetOrdProp(AOwner, AProp, Ordinal)
          else
            AError := 'one of ' + string.Join(', ', EnumNames(AProp^.PropType)) + ' was expected';
        end;
      tkSet:
        if IsText then
          SetSetProp(AOwner, AProp, Text)
        else
          AError := 'a set "[a,b]" was expected';
      tkFloat:
        if IsNumber then
          SetFloatProp(AOwner, AProp, Value)
        else
          AError := 'a number was expected';
      tkUString, tkAString, tkSString, tkLString, tkWString:
        if IsText then
          SetTextProp(AOwner, AProp, Text)
        else
          AError := 'a string was expected';
    else
      AError := 'this kind of property cannot be a setting';
    end;
  except
    on E: Exception do
      AError := E.Message;
  end;
  if AError <> '' then
    AError += $', not {AJson}';
  Result := AError = '';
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
end;

destructor TSettingsStore.Destroy;
begin
  FProblems.Free;
  FOverrides.Free;
  FUser.Free;
  FBase.Free;
  FDefaults.Free;
  inherited Destroy;
end;

function TSettingsStore.UserFile: string;
begin
  Result := $'{FPaths.Config}\{FName}.json';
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

procedure TSettingsStore.ReadOverrides;

  { a JSON value as is (7, true, "x"), anything else as a string }
  function AsJson(const AText: string): string;
  begin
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
        FOverrides.Put(SettingPath, AsJson(EnvValue));
    end;
  { command line: --set Path=Value or --set=Path=Value }
  var Args := CommandLineArgs;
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
      FOverrides.Put(Copy(Assignment, 1, Equals - 1), AsJson(Copy(Assignment, Equals + 1, MaxInt)));
    ArgIndex += 1;
  end;
end;

procedure TSettingsStore.ReadSecrets;
begin
  if not Assigned(FSecrets) then
    Exit;
  VisitProps(FTarget, '',
    procedure(AOwner: TObject; AProp: PPropInfo; const APath: string; ARole: TPropRole)
    begin
      if (ARole = prSecret) and FSecrets.Read($'{FName}.{APath}', var Secret) then
        SetTextProp(AOwner, AProp, Secret);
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
      else
        FSecrets.Delete($'{FName}.{APath}');
    end);
end;

{ last write time and size: changes when anyone writes the file }
function FileStamp(const AFileName: string): string;
var
  Attributes: WIN32_FILE_ATTRIBUTE_DATA;
begin
  Result := '-';
  if GetFileAttributesExW(PWideChar(UnicodeString(AFileName)), GetFileExInfoStandard, @Attributes) then
    with Attributes do
      Result := $'{ftLastWriteTime.dwHighDateTime}.{ftLastWriteTime.dwLowDateTime}.{nFileSizeLow}';
end;

procedure TSettingsStore.Reload;
begin
  FProblems.Clear;
  FBase.Assign(FDefaults);
  ApplyLayer(FDefaults, 'defaults');
  { the shipped file, then the administrator's: together the base Save compares with }
  var Layer := autofree TFlatJson.Create;
  for var LayerFile in [$'{FPaths.ExeDir}\{FName}.json', $'{FPaths.Machine}\{FName}.json'] do
    if ReadLayer(LayerFile, Layer, _) then
    begin
      ApplyLayer(Layer, LayerFile);
      for var Index := 0 to Layer.Count - 1 do
        if FDefaults.IndexOf(Layer.Path(Index)) >= 0 then
          FBase.Put(Layer.Path(Index), Layer.Json(Index));
    end;
  { the user's }
  FUserStamp := FileStamp(UserFile);
  ReadLayer(UserFile, FUser, var Migrated);
  ApplyLayer(FUser, UserFile);
  ReadSecrets;
  ReadOverrides;
  ApplyLayer(FOverrides, 'override');
  if Migrated then
    Save;
end;

procedure TSettingsStore.Save;
begin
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
  ToWrite.SaveToFile(UserFile);
  ToWrite.Remove('$version');
  FUser.Assign(ToWrite);
  FUserStamp := FileStamp(UserFile);
  WriteSecrets;
end;

function TSettingsStore.CheckForChanges: Boolean;
begin
  Result := FileStamp(UserFile) <> FUserStamp;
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

{ ---- TAppConfig ---- }

constructor TAppConfig.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
  FAutoSave := True;
  FValues := TFlatJson.Create;
  Reload;
end;

destructor TAppConfig.Destroy;
begin
  FValues.Free;
  inherited Destroy;
end;

procedure TAppConfig.Reload;
begin
  FLoadError := '';
  try
    FValues.LoadFromFile(FFileName);
  except
    on E: Exception do
    begin
      FValues.Clear;
      FLoadError := E.Message;
    end;
  end;
end;

procedure TAppConfig.Save;
begin
  FValues.SaveToFile(FFileName);
end;

procedure TAppConfig.Changed;
begin
  if FAutoSave then
    Save;
end;

function TAppConfig.ReadString(const AName, ADefault: string): string;
begin
  Result := ADefault;
  if not FValues.TryGet(AName, var Json) then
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
  if FValues.TryGet(AName, var Json) and not TryStrToInt64(Json, Result) then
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
  if not FValues.TryGet(AName, var Json) then
    Exit;
  if Json = 'true' then
    Result := True
  else if Json = 'false' then
    Result := False;
end;

function TAppConfig.ReadFloat(const AName: string; ADefault: Double): Double;
begin
  Result := ADefault;
  if FValues.TryGet(AName, var Json) and not TryStrToFloat(Json, Result, Invariant) then
    Result := ADefault;
end;

procedure TAppConfig.WriteString(const AName, AValue: string);
begin
  FValues.Put(AName, JsonQuote(AValue));
  Changed;
end;

procedure TAppConfig.WriteInt64(const AName: string; AValue: Int64);
begin
  FValues.Put(AName, IntToStr(AValue));
  Changed;
end;

procedure TAppConfig.WriteInteger(const AName: string; AValue: Integer);
begin
  WriteInt64(AName, AValue);
end;

procedure TAppConfig.WriteBool(const AName: string; AValue: Boolean);
begin
  FValues.Put(AName, JsonBool[AValue]);
  Changed;
end;

procedure TAppConfig.WriteFloat(const AName: string; AValue: Double);
begin
  FValues.Put(AName, FloatToStr(AValue, Invariant));
  Changed;
end;

function TAppConfig.Has(const AName: string): Boolean;
begin
  Result := FValues.IndexOf(AName) >= 0;
end;

procedure TAppConfig.Delete(const AName: string);
begin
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
  { the group is written whole: what the object no longer has is not left behind }
  var Saved := FAutoSave;
  FAutoSave := False;
  try
    Delete(Group);
    var Values := autofree TFlatJson.Create;
    Vcl.Settings.ReadObject(ASource, Values);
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
  Vcl.Settings.ReadObject(ATarget, Own);
  Result := False;
  for var I := 0 to Own.Count - 1 do
    if FValues.TryGet(Group + '.' + Own.Path(I), var Json) then
    begin
      Result := True;
      if not WriteValue(ATarget, Own.Path(I), Json, var Error) and Assigned(AProblems) then
        AProblems.Add($'{Group}.{Own.Path(I)}: {Error}');
    end;
end;

{ ---- window state ---- }

function StateFile(APaths: TAppPaths): string;
begin
  Result := APaths.Data + '\state.json';
end;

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
  if not (try Store.LoadFromFile(StateFile(APaths)) except False) then
    Exit(False);
  Result := ReadInt('left', AState.Left) and ReadInt('top', AState.Top) and ReadInt('width', AState.Width) and
    ReadInt('height', AState.Height) and ReadInt('dpi', AState.Dpi) and (AState.Width > 0) and
    (AState.Height > 0) and (AState.Dpi > 0);
  AState.Maximized := Store.TryGet($'{AKey}.maximized', var MaximizedJson) and (MaximizedJson = 'true');
end;

procedure WriteWindowState(APaths: TAppPaths; const AKey: string; const AState: TWindowState);
begin
  var Store := autofree TFlatJson.Create;
  try
    Store.LoadFromFile(StateFile(APaths));
  except
    Store.Clear;  { a damaged file: start again }
  end;
  Store.Put($'{AKey}.left', IntToStr(AState.Left));
  Store.Put($'{AKey}.top', IntToStr(AState.Top));
  Store.Put($'{AKey}.width', IntToStr(AState.Width));
  Store.Put($'{AKey}.height', IntToStr(AState.Height));
  Store.Put($'{AKey}.dpi', IntToStr(AState.Dpi));
  Store.Put($'{AKey}.maximized', JsonBool[AState.Maximized]);
  Store.SaveToFile(StateFile(APaths));
end;

initialization
  Invariant := DefaultFormatSettings;
  Invariant.DecimalSeparator := '.';
  Invariant.ThousandSeparator := #0;

end.
