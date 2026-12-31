/// <summary>
///   lumi-api environments and variables — <c>environments.json</c> (shared), <c>environments.private.json</c>
///   (secret), <c>{{variable}}</c> substitution, secret warnings.
/// </summary>
/// <remarks>
///   <para>Value lookup order: dynamic variables (<c>$guid</c> etc.) → values taken from responses
///   (<c>TApiSession</c>) → environment (the secret file overrides the shared file) → collection variables.</para>
///   <para>The secret file holds the environment's secret variables, and the collection's secret values in the
///   <c>*filename</c> place.</para>
///   <para>If a value is <c>env:name</c>, that environment variable is used — a way to not write secrets in
///   files.</para>
/// </remarks>
unit Net.ApiClient.Env;

interface

uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,
  Net.ApiClient.Model;

const
  /// <summary>Shared environment file name (goes into git).</summary>
  API_ENV_FILE = 'environments.json';
  /// <summary>Secret environment file name (not put into git).</summary>
  API_ENV_PRIVATE_FILE = 'environments.private.json';

type
  /// <summary>Environment set — name → (variable → value).</summary>
  TApiEnvironments = class
  strict private
    type
      TEntry = class
        Name: string;
        /// <summary>Values of the shared file. Secret variables remain only as names with <c>env:</c>.</summary>
        Shared: TApiKeyValues;
        /// <summary>Values of the secret file.</summary>
        Hidden: TApiKeyValues;
      end;
    var
      FItems: TObjectList<TEntry>;
      FSharedChanged: Boolean;
      FHiddenChanged: Boolean;
    function Find(const AEnv: string): TEntry;
    function Need(const AEnv: string): TEntry;
    procedure LoadInto(const AFile: string; AHidden: Boolean);
    function TextOf(AHidden: Boolean): string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    /// <summary>Reads the two files of a folder (skips missing ones).</summary>
    procedure LoadFromFolder(const AFolder: string);
    /// <summary>Writes only the changed files.</summary>
    procedure SaveToFolder(const AFolder: string);
    /// <summary>Call before saving to another folder. Merges the environments already in that folder and the secret
    ///   values of other collections (for the same name, this side's value), and does not move the secret values of
    ///   the collections that were here. The next <c>SaveToFolder</c> writes everything.</summary>
    procedure MoveToFolder(const AFolder: string);
    /// <summary>Whether it changed after reading.</summary>
    function Changed: Boolean;
    /// <summary>A new set with the same content (passed to the sending thread).</summary>
    function Clone: TApiEnvironments;
    /// <summary>Puts a shared value (tests, screen editing).</summary>
    procedure SetShared(const AEnv, AName, AValue: string);
    /// <summary>Puts a secret value.</summary>
    procedure SetPrivate(const AEnv, AName, AValue: string);
    /// <summary>Environment names (in the order they appear in the file).</summary>
    function Names: TArray<string>;
    function Has(const AEnv: string): Boolean;
    /// <summary>Adds an empty environment. False if the name exists.</summary>
    function Add(const AEnv: string): Boolean;
    procedure Remove(const AEnv: string);
    function Rename(const AEnv, ANewName: string): Boolean;
    /// <summary>Variables of one environment — secrets are <c>Secret</c> and their value is that of the secret
/// file.</summary>
    function Variables(const AEnv: string): TApiKeyValues;
    /// <summary>Replaces all variables of one environment. The value of a <c>Secret</c> one goes to the secret
/// file.</summary>
    procedure SetVariables(const AEnv: string; const AVariables: TApiKeyValues);
    /// <summary>A value of one environment — secret overrides shared, and <c>env:</c> is resolved. If absent, an
/// empty value and False.</summary>
    function TryGet(const AEnv, AName: string; out AValue: string): Boolean;
    /// <summary>Warning sentences if a value that looks secret is written in the shared file.</summary>
    function SharedSecretWarnings: TArray<string>;
    /// <summary>Fills the empty places with this collection's secret values kept in the secret file.</summary>
    procedure RestoreSecrets(const ACollection: TApiCollection; const AFileName: string);
    /// <summary>Moves this collection's secret values into the secret file (<c>SaveToFolder</c> writes it).</summary>
    procedure KeepSecrets(const ACollection: TApiCollection; const AFileName: string);
  end;

  /// <summary>Values taken from responses. Not kept in a file. Callable from any thread.</summary>
  TApiSession = class
  strict private
    FLock: TCriticalSection;
    FValues: TApiKeyValues;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Put(const AName, AValue: string; ASecret: Boolean);
    function TryGet(const AName: string; out AValue: string): Boolean;
    function All: TApiKeyValues;
    procedure Clear;
  end;

  /// <summary>Substitution result.</summary>
  TApiExpandResult = record
    Text: string;
    /// <summary>Names of variables whose values were not found (they remain as <c>{{name}}</c>).</summary>
    Missing: TArray<string>;
  end;

  /// <summary>Function that finds a variable value. True if found.</summary>
  TApiLookup = reference to function(const AName: string; out AValue: string): Boolean;

  /// <summary>Where a variable's value came from.</summary>
  TApiOrigin = (aorNone, aorDynamic, aorCaptured, aorEnvironment, aorCollection);

  /// <summary>One variable the request uses.</summary>
  TApiVariable = record
    Name: string;
    Value: string;
    Origin: TApiOrigin;
    Secret: Boolean;
  end;

  /// <summary>A copy of the things that do not change while sending — so that the screen may edit them
/// meanwhile.</summary>
  TApiContext = class
  strict private
    FVariables: TApiKeyValues;
    FOptions: TApiOptions;
    FEnvs: TApiEnvironments;
    FEnvName: string;
    FSession: TApiSession;
    FBaseFolder: string;
  public
    /// <param name="ASession">No copy is made — it must live longer than this object. nil means none.</param>
    /// <param name="ABaseFolder">Base of relative paths (the folder of the collection file).</param>
    constructor Create(const ACollection: TApiCollection; const AEnvs: TApiEnvironments; const AEnvName: string;
      ASession: TApiSession; const ABaseFolder: string);
    destructor Destroy; override;
    function Find(const AName: string; out AVariable: TApiVariable): Boolean;
    function Lookup: TApiLookup;
    function Expand(const AText: string): string;
    /// <summary>All values that are secret at this place (used to hide them).</summary>
    function Secrets: TArray<string>;
    /// <summary>Resolves a relative path from the folder of the collection file.</summary>
    function FullPath(const AFileName: string): string;
    property Options: TApiOptions read FOptions;
    property Session: TApiSession read FSession;
    property BaseFolder: string read FBaseFolder;
  end;

/// <summary>
///   Replaces <c>{{name}}</c> with the value. <c>{{...}}</c> inside a value is replaced again (at most 5 levels).
///   Dynamic variables: <c>$guid</c>, <c>$timestamp</c> (Unix seconds), <c>$isoTimestamp</c>, <c>$randomInt</c>.
/// </summary>
function ApiExpand(const AText: string; const ALookup: TApiLookup): TApiExpandResult;

/// <summary>Makes a function that looks up environment + collection variables. If <c>AEnv</c> is empty, only
/// collection variables.</summary>
function ApiLookupOf(const AEnvs: TApiEnvironments; const AEnv: string;
  const ACollection: TApiCollection): TApiLookup;

/// <summary>The environment variable value if <c>env:name</c>, otherwise as is.</summary>
function ApiResolveEnvRef(const AValue: string): string;

/// <summary>Whether a name looks secret (password, secret, token, apikey…).</summary>
function ApiLooksSecret(const AName: string): Boolean;

/// <summary>Warning sentences if secrets are written as is in the collection (variables, authentication).</summary>
function ApiCollectionSecretWarnings(const ACollection: TApiCollection): TArray<string>;

/// <summary>Secret values in text to <c>***</c> — including the URL-encoded and JSON-escaped forms.</summary>
function ApiMask(const AText: string; const ASecrets: TArray<string>): string;

/// <summary>Variables the request uses (in order of appearance, once each).</summary>
function ApiVariablesOf(const AItem: TApiItem; const AContext: TApiContext): TArray<TApiVariable>;

/// <summary>Whether it is inside a git repository and the secret file is not in <c>.gitignore</c>.</summary>
function ApiPrivateFileExposed(const AFolder: string): Boolean;

implementation

uses
  System.Lang,
  System.Classes,
  System.IOUtils,
  System.DateUtils,
  System.NetEncoding,
  System.Generics.Defaults,
  System.Json;

const
  { a shared file's word for "this variable is in the private one"; an older reader takes it for an empty value }
  SECRET_MARK = 'env:';
  { the private file's part for a collection: this and the collection's file name }
  COLLECTION_MARK = '*';

resourcestring
  SApiSecretInFile = '%s: «%s» 에 비밀이 그대로 적혀 있습니다 — environments.private.json 이나 env:이름 을 쓰십시오.';
  SApiSecretInCollection = '컬렉션: «%s» 에 비밀이 그대로 적혀 있습니다 — 변수({{이름}})로 바꾸고 값은 비밀 환경 파일에 두십시오.';

var
  GResStrings: array[0..1] of TResStringItem;

{$REGION 'functions'}
function ApiResolveEnvRef(const AValue: string): string;
begin
  if AValue.StartsWith('env:', True) then
  begin
    Exit(GetEnvironmentVariable(Copy(AValue, 5, MaxInt)));
  end;

  Result := AValue;
end;

function ApiLooksSecret(const AName: string): Boolean;
begin
  var LName := LowerCase(AName);
  for var LWord in TArray<string>.Create('password', 'passwd', 'secret', 'token', 'apikey', 'api_key', 'privatekey') do
  begin
    if LName.Contains(LWord) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function DynamicValue(const AName: string; out AValue: string): Boolean;
begin
  Result := True;
  if SameText(AName, '$guid') or SameText(AName, '$randomUUID') then
  begin
    AValue := TGUID.NewGuid.ToString.Substring(1, 36).ToLower;
  end
  else
  begin
    if SameText(AName, '$timestamp') then
    begin
      AValue := IntToStr(DateTimeToUnix(Now, False));
    end
    else
    begin
      if SameText(AName, '$isoTimestamp') then
      begin
        AValue := DateToISO8601(Now, False);
      end
      else
      begin
        if SameText(AName, '$randomInt') then
        begin
          AValue := IntToStr(Random(1000));
        end
        else
        begin
          Result := False;
        end;
      end;
    end;
  end;
end;

function ApiExpand(const AText: string; const ALookup: TApiLookup): TApiExpandResult;
const
  MAX_DEPTH = 5;
var
  LMissing: TList<string>;

  function ExpandOnce(const AInput: string; ADepth: Integer): string;
  begin
    var LOut := TStringBuilder.Create;
    try
      var I := 1;
      while I <= Length(AInput) do
      begin
        var LStart := Pos('{{', AInput, I);
        if LStart = 0 then
        begin
          LOut.Append(Copy(AInput, I, MaxInt));
          Break;
        end;

        var LEnd := Pos('}}', AInput, LStart + 2);
        if LEnd = 0 then
        begin
          LOut.Append(Copy(AInput, I, MaxInt));
          Break;
        end;

        LOut.Append(Copy(AInput, I, LStart - I));
        var LName := Trim(Copy(AInput, LStart + 2, LEnd - LStart - 2));
        var LValue: string;
        if DynamicValue(LName, LValue) or (Assigned(ALookup) and ALookup(LName, LValue)) then
        begin
          if (ADepth < MAX_DEPTH) and LValue.Contains('{{') then
          begin
            LValue := ExpandOnce(LValue, ADepth + 1);
          end;

          LOut.Append(LValue);
        end
        else
        begin
          if not LMissing.Contains(LName) then
          begin
            LMissing.Add(LName);
          end;

          LOut.Append(Copy(AInput, LStart, LEnd + 2 - LStart));
        end;

        I := LEnd + 2;
      end;

      Result := LOut.ToString;
    finally
      LOut.Free;
    end;
  end;

begin
  LMissing := TList<string>.Create;
  try
    Result.Text := ExpandOnce(AText, 0);
    Result.Missing := LMissing.ToArray;
  finally
    LMissing.Free;
  end;
end;

function ApiLookupOf(const AEnvs: TApiEnvironments; const AEnv: string;
  const ACollection: TApiCollection): TApiLookup;
begin
  Result :=
    function(const AName: string; out AValue: string): Boolean
    begin
      if Assigned(AEnvs) and (AEnv <> '') and AEnvs.TryGet(AEnv, AName, AValue) then
      begin
        Exit(True);
      end;

      if Assigned(ACollection) then
      begin
        for var LPair in ACollection.Variables do
        begin
          if LPair.Enabled and SameText(LPair.Name, AName) then
          begin
            AValue := ApiResolveEnvRef(LPair.Value);
            Exit(True);
          end;
        end;
      end;

      Result := False;
    end;
end;

function ApiCollectionSecretWarnings(const ACollection: TApiCollection): TArray<string>;
begin
  Result := nil;
  for var LPair in ACollection.Variables do
  begin
    if not LPair.Secret and ApiLooksSecret(LPair.Name) and ApiIsLiteral(LPair.Value) then
    begin
      Result := Result + [Format(SRes(@SApiSecretInCollection), [LPair.Name])];
    end;
  end;

  { a variable marked secret is never in the file }
  var LAuths: TArray<TApiAuth> := [ACollection.Auth];
  for var LItem in ACollection.AllRequests do
  begin
    LAuths := LAuths + [LItem.Auth];
  end;

  for var LAuth in LAuths do
  begin
    for var LField in TArray<TPair<string, string>>.Create(
      TPair<string, string>.Create('auth.token', LAuth.Token),
      TPair<string, string>.Create('auth.password', LAuth.Password),
      TPair<string, string>.Create('auth.clientSecret', LAuth.ClientSecret)) do
    begin
      if ApiIsLiteral(LField.Value) then
      begin
        var LText := Format(SRes(@SApiSecretInCollection), [LField.Key]);
        if not TArray.Contains<string>(Result, LText) then
        begin
          Result := Result + [LText];
        end;
      end;
    end;
  end;
end;
{$ENDREGION}

function ReplaceWord(const AText, AWord, ABy: string): string;
begin
  { a short secret ("1234" is one too) only where it stands alone: inside other words it is not the secret }
  Result := '';
  var LFrom := 1;
  while True do
  begin
    var LAt := Pos(AWord, AText, LFrom);
    if LAt = 0 then
    begin
      Exit(Result + Copy(AText, LFrom, MaxInt));
    end;

    var LAfter := LAt + Length(AWord);
    var LAlone := ((LAt = 1) or not CharInSet(AText[LAt - 1], ['0'..'9', 'A'..'Z', 'a'..'z'])) and
      ((LAfter > Length(AText)) or not CharInSet(AText[LAfter], ['0'..'9', 'A'..'Z', 'a'..'z']));
    Result := Result + Copy(AText, LFrom, LAt - LFrom) + (if LAlone then ABy else AWord);
    LFrom := LAfter;
  end;
end;

function JsonEscaped(const AText: string): string;
begin
  var LObj := autofree TJsonObject.Create;
  LObj.S['v'] := AText;
  var LText := LObj.ToJSON(True);
  Result := Copy(LText, 7, Length(LText) - 8);
end;

function ApiMask(const AText: string; const ASecrets: TArray<string>): string;
const
  WHOLE_WORDS_BELOW = 6;
begin
  var LForms := autofree TList<string>.Create;
  for var LSecret in ASecrets do
  begin
    if Trim(LSecret) = '' then
    begin
      Continue;
    end;

    for var LForm in [LSecret, TNetEncoding.URL.EncodeForm(LSecret), TNetEncoding.URL.Encode(LSecret),
      JsonEscaped(LSecret)] do
    begin
      if not LForms.Contains(LForm) then
      begin
        LForms.Add(LForm);
      end;
    end;
  end;

  { the longest first: a secret that holds another is hidden whole }
  LForms.Sort(TComparer<string>.Construct(
    function(const ALeft, ARight: string): Integer
    begin
      Result := Length(ARight) - Length(ALeft);
    end));
  Result := AText;
  for var LForm in LForms do
  begin
    if Length(LForm) < WHOLE_WORDS_BELOW then
    begin
      Result := ReplaceWord(Result, LForm, '***');
    end
    else
    begin
      Result := Result.Replace(LForm, '***');
    end;
  end;
end;

procedure CollectNames(const AText: string; const ANames: TList<string>);
begin
  var LFrom := 1;
  while True do
  begin
    var LStart := Pos('{{', AText, LFrom);
    if LStart = 0 then
    begin
      Exit;
    end;

    var LEnd := Pos('}}', AText, LStart + 2);
    if LEnd = 0 then
    begin
      Exit;
    end;

    var LName := Trim(Copy(AText, LStart + 2, LEnd - LStart - 2));
    if (LName <> '') and not ANames.Contains(LName) then
    begin
      ANames.Add(LName);
    end;

    LFrom := LEnd + 2;
  end;
end;

function ApiVariablesOf(const AItem: TApiItem; const AContext: TApiContext): TArray<TApiVariable>;

  procedure CollectPairs(const APairs: TApiKeyValues; const ANames: TList<string>);
  begin
    for var LPair in APairs do
    begin
      if LPair.Enabled then
      begin
        CollectNames(LPair.Name, ANames);
        CollectNames(LPair.Value, ANames);
      end;
    end;
  end;

begin
  Result := nil;
  var LNames := autofree TList<string>.Create;
  CollectNames(AItem.Url, LNames);
  CollectPairs(AItem.Query, LNames);
  CollectPairs(AItem.Headers, LNames);
  if AItem.Body.Kind in [abkForm, abkMultipart] then
  begin
    CollectPairs(AItem.Body.Fields, LNames);
  end;

  if AItem.Body.Kind in [abkJson, abkRaw, abkGraphQL] then
  begin
    CollectNames(AItem.Body.Text, LNames);
  end;

  if AItem.Body.Kind = abkGraphQL then
  begin
    CollectNames(AItem.Body.Variables, LNames);
  end;

  if AItem.Body.Kind = abkBinary then
  begin
    CollectNames(AItem.Body.FileName, LNames);
  end;

  for var LText in [AItem.Auth.Token, AItem.Auth.Username, AItem.Auth.Password, AItem.Auth.TokenUrl,
    AItem.Auth.ClientId, AItem.Auth.ClientSecret, AItem.Auth.Scope, AItem.Auth.KeyName] do
  begin
    CollectNames(LText, LNames);
  end;

  { the list grows as the values name others }
  var I := 0;
  while I < LNames.Count do
  begin
    var LVariable: TApiVariable;
    AContext.Find(LNames[I], LVariable);
    CollectNames(LVariable.Value, LNames);
    Result := Result + [LVariable];
    Inc(I);
  end;
end;

function ApiPrivateFileExposed(const AFolder: string): Boolean;
begin
  var LFolder := ExcludeTrailingPathDelimiter(TPath.GetFullPath(AFolder));
  while LFolder <> '' do
  begin
    var LIgnore := TPath.Combine(LFolder, '.gitignore');
    if TFile.Exists(LIgnore) then
    begin
      for var LLine in TFile.ReadAllLines(LIgnore, TEncoding.UTF8) do
      begin
        var LRule := Trim(LLine);
        if not LRule.StartsWith('#') and (LRule.EndsWith(API_ENV_PRIVATE_FILE, True) or
          LRule.EndsWith('*.private.json', True)) then
        begin
          Exit(False);
        end;
      end;
    end;

    { a worktree has a file of this name }
    if TDirectory.Exists(TPath.Combine(LFolder, '.git')) or TFile.Exists(TPath.Combine(LFolder, '.git')) then
    begin
      Exit(True);
    end;

    var LParent := ExtractFileDir(LFolder);
    if SameText(LParent, LFolder) then
    begin
      Break;
    end;

    LFolder := LParent;
  end;

  Result := False;
end;

function IndexOfPair(const APairs: TApiKeyValues; const AName: string): Integer;
begin
  for var I := 0 to High(APairs) do
  begin
    if SameText(APairs[I].Name, AName) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

{ True: the value was another }
function PutPair(var APairs: TApiKeyValues; const AName, AValue: string): Boolean;
begin
  var LIndex := IndexOfPair(APairs, AName);
  if LIndex < 0 then
  begin
    APairs := APairs + [TApiKeyValue.Create(AName, AValue)];
    Exit(True);
  end;

  Result := APairs[LIndex].Value <> AValue;
  APairs[LIndex].Value := AValue;
end;

function SamePairs(const ALeft, ARight: TApiKeyValues): Boolean;
begin
  if Length(ALeft) <> Length(ARight) then
  begin
    Exit(False);
  end;

  for var I := 0 to High(ALeft) do
  begin
    if (ALeft[I].Name <> ARight[I].Name) or (ALeft[I].Value <> ARight[I].Value) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

{$REGION 'TApiEnvironments'}
constructor TApiEnvironments.Create;
begin
  inherited Create;
  FItems := TObjectList<TEntry>.Create(True);
end;

destructor TApiEnvironments.Destroy;
begin
  FItems.Free;
  inherited;
end;

procedure TApiEnvironments.Clear;
begin
  FItems.Clear;
  FSharedChanged := False;
  FHiddenChanged := False;
end;

function TApiEnvironments.Changed: Boolean;
begin
  Result := FSharedChanged or FHiddenChanged;
end;

function TApiEnvironments.Clone: TApiEnvironments;
begin
  Result := TApiEnvironments.Create;
  for var LItem in FItems do
  begin
    var LCopy := Result.Need(LItem.Name);
    LCopy.Shared := Copy(LItem.Shared);
    LCopy.Hidden := Copy(LItem.Hidden);
  end;
end;

function TApiEnvironments.Find(const AEnv: string): TEntry;
begin
  for var LItem in FItems do
  begin
    if LItem.Name = AEnv then
    begin
      Exit(LItem);
    end;
  end;

  Result := nil;
end;

function TApiEnvironments.Need(const AEnv: string): TEntry;
begin
  Result := Find(AEnv);
  if Result = nil then
  begin
    Result := TEntry.Create;
    Result.Name := AEnv;
    FItems.Add(Result);
  end;
end;

procedure TApiEnvironments.LoadInto(const AFile: string; AHidden: Boolean);
begin
  if not TFile.Exists(AFile) then
  begin
    Exit;
  end;

  var LValue := TJsonObject.Parse(TFile.ReadAllText(AFile, TEncoding.UTF8));
  try
    if not (LValue is TJsonObject) then
    begin
      Exit;
    end;

    var LRoot := TJsonObject(LValue);
    for var I := 0 to LRoot.Count - 1 do
    begin
      var LItem := Need(LRoot.Names[I]);
      if LRoot.Types[LRoot.Names[I]] <> jdtObject then
      begin
        Continue;
      end;

      var LVars := LRoot.O[LRoot.Names[I]];
      for var K := 0 to LVars.Count - 1 do
      begin
        if AHidden then
        begin
          PutPair(LItem.Hidden, LVars.Names[K], LVars.S[LVars.Names[K]]);
        end
        else
        begin
          PutPair(LItem.Shared, LVars.Names[K], LVars.S[LVars.Names[K]]);
        end;
      end;
    end;
  finally
    LValue.Free;
  end;
end;

procedure TApiEnvironments.LoadFromFolder(const AFolder: string);
begin
  LoadInto(TPath.Combine(AFolder, API_ENV_FILE), False);
  LoadInto(TPath.Combine(AFolder, API_ENV_PRIVATE_FILE), True);
  FSharedChanged := False;
  FHiddenChanged := False;
end;

function TApiEnvironments.TextOf(AHidden: Boolean): string;
begin
  var LRoot := autofree TJsonObject.Create;
  for var LItem in FItems do
  begin
    var LPairs := if AHidden then LItem.Hidden else LItem.Shared;
    { an empty environment is still one, in the shared file; a collection's part is in the private one alone }
    if (Length(LPairs) = 0) and (AHidden or LItem.Name.StartsWith(COLLECTION_MARK)) then
    begin
      Continue;
    end;

    var LVars := LRoot.O[LItem.Name];
    for var LPair in LPairs do
    begin
      LVars.S[LPair.Name] := LPair.Value;
    end;
  end;

  Result := LRoot.ToJSON(ApiJsonConfig, False);
end;

procedure TApiEnvironments.SaveToFolder(const AFolder: string);
begin
  { the private one first: a value that left the shared file is never in neither }
  if FHiddenChanged then
  begin
    ApiWriteText(TPath.Combine(AFolder, API_ENV_PRIVATE_FILE), TextOf(True));
    FHiddenChanged := False;
  end;

  if FSharedChanged then
  begin
    ApiWriteText(TPath.Combine(AFolder, API_ENV_FILE), TextOf(False));
    FSharedChanged := False;
  end;
end;

procedure TApiEnvironments.MoveToFolder(const AFolder: string);
begin
  for var I := FItems.Count - 1 downto 0 do
  begin
    if FItems[I].Name.StartsWith(COLLECTION_MARK) then
    begin
      FItems.Delete(I);
    end;
  end;

  FSharedChanged := FItems.Count > 0;
  FHiddenChanged := FItems.Count > 0;
  var LThere := autofree TApiEnvironments.Create;
  LThere.LoadFromFolder(AFolder);
  for var LOther in LThere.FItems do
  begin
    var LItem := Need(LOther.Name);
    { a secret is in both lists: ours are the ones from before either was added to }
    var LOurs := LItem.Shared + LItem.Hidden;
    for var LPair in LOther.Shared do
    begin
      if IndexOfPair(LOurs, LPair.Name) < 0 then
      begin
        LItem.Shared := LItem.Shared + [LPair];
      end;
    end;

    for var LPair in LOther.Hidden do
    begin
      if IndexOfPair(LOurs, LPair.Name) < 0 then
      begin
        LItem.Hidden := LItem.Hidden + [LPair];
      end;
    end;
  end;
end;

procedure TApiEnvironments.SetShared(const AEnv, AName, AValue: string);
begin
  if PutPair(Need(AEnv).Shared, AName, AValue) then
  begin
    FSharedChanged := True;
  end;
end;

procedure TApiEnvironments.SetPrivate(const AEnv, AName, AValue: string);
begin
  if PutPair(Need(AEnv).Hidden, AName, AValue) then
  begin
    FHiddenChanged := True;
  end;
end;

function TApiEnvironments.Names: TArray<string>;
begin
  Result := nil;
  for var LItem in FItems do
  begin
    if not LItem.Name.StartsWith(COLLECTION_MARK) then
    begin
      Result := Result + [LItem.Name];
    end;
  end;
end;

function TApiEnvironments.Has(const AEnv: string): Boolean;
begin
  Result := Find(AEnv) <> nil;
end;

function TApiEnvironments.Add(const AEnv: string): Boolean;
begin
  Result := (Trim(AEnv) <> '') and not AEnv.StartsWith(COLLECTION_MARK) and not Has(AEnv);
  if Result then
  begin
    Need(AEnv);
    FSharedChanged := True;
  end;
end;

procedure TApiEnvironments.Remove(const AEnv: string);
begin
  var LItem := Find(AEnv);
  if LItem <> nil then
  begin
    FHiddenChanged := FHiddenChanged or (Length(LItem.Hidden) > 0);
    FSharedChanged := True;
    FItems.Remove(LItem);
  end;
end;

function TApiEnvironments.Rename(const AEnv, ANewName: string): Boolean;
begin
  var LItem := Find(AEnv);
  Result := (LItem <> nil) and (Trim(ANewName) <> '') and not ANewName.StartsWith(COLLECTION_MARK) and
    not Has(ANewName);
  if Result then
  begin
    LItem.Name := ANewName;
    FHiddenChanged := FHiddenChanged or (Length(LItem.Hidden) > 0);
    FSharedChanged := True;
  end;
end;

function TApiEnvironments.Variables(const AEnv: string): TApiKeyValues;
begin
  Result := nil;
  var LItem := Find(AEnv);
  if LItem = nil then
  begin
    Exit;
  end;

  for var LPair in LItem.Shared do
  begin
    var LVariable := LPair;
    var LIndex := IndexOfPair(LItem.Hidden, LPair.Name);
    LVariable.Secret := (LIndex >= 0) or (LPair.Value = SECRET_MARK);
    if LVariable.Secret then
    begin
      LVariable.Value := if LIndex >= 0 then LItem.Hidden[LIndex].Value else '';
    end;

    Result := Result + [LVariable];
  end;

  for var LPair in LItem.Hidden do
  begin
    if IndexOfPair(LItem.Shared, LPair.Name) < 0 then
    begin
      var LVariable := LPair;
      LVariable.Secret := True;
      Result := Result + [LVariable];
    end;
  end;
end;

procedure TApiEnvironments.SetVariables(const AEnv: string; const AVariables: TApiKeyValues);
begin
  var LItem := Need(AEnv);
  var LShared: TApiKeyValues := nil;
  var LHidden: TApiKeyValues := nil;
  for var LPair in AVariables do
  begin
    if (Trim(LPair.Name) = '') or (IndexOfPair(LShared, LPair.Name) >= 0) then
    begin
      Continue;
    end;

    if not LPair.Secret then
    begin
      LShared := LShared + [TApiKeyValue.Create(LPair.Name, LPair.Value)];
      Continue;
    end;

    { a shared default that the private file had overridden already stays as it is; one that becomes secret now goes }
    var LOld := IndexOfPair(LItem.Shared, LPair.Name);
    var LWasHidden := IndexOfPair(LItem.Hidden, LPair.Name) >= 0;
    var LMark := if LWasHidden and (LOld >= 0) then LItem.Shared[LOld].Value else SECRET_MARK;
    LShared := LShared + [TApiKeyValue.Create(LPair.Name, LMark)];
    if LPair.Value <> '' then
    begin
      LHidden := LHidden + [TApiKeyValue.Create(LPair.Name, LPair.Value)];
    end;
  end;

  FSharedChanged := FSharedChanged or not SamePairs(LShared, LItem.Shared);
  FHiddenChanged := FHiddenChanged or not SamePairs(LHidden, LItem.Hidden);
  LItem.Shared := LShared;
  LItem.Hidden := LHidden;
end;

function TApiEnvironments.TryGet(const AEnv, AName: string; out AValue: string): Boolean;
begin
  AValue := '';
  Result := False;
  var LItem := Find(AEnv);
  if LItem = nil then
  begin
    Exit;
  end;

  var LIndex := IndexOfPair(LItem.Hidden, AName);
  if LIndex >= 0 then
  begin
    AValue := ApiResolveEnvRef(LItem.Hidden[LIndex].Value);
    Exit(True);
  end;

  LIndex := IndexOfPair(LItem.Shared, AName);
  { a secret whose value this machine does not have is missing, not empty }
  if (LIndex >= 0) and (LItem.Shared[LIndex].Value <> SECRET_MARK) then
  begin
    AValue := ApiResolveEnvRef(LItem.Shared[LIndex].Value);
    Result := True;
  end;
end;

function TApiEnvironments.SharedSecretWarnings: TArray<string>;
begin
  Result := nil;
  for var LItem in FItems do
  begin
    for var LPair in LItem.Shared do
    begin
      if ApiLooksSecret(LPair.Name) and ApiIsLiteral(LPair.Value) then
      begin
        Result := Result + [Format(SRes(@SApiSecretInFile), [API_ENV_FILE, LItem.Name + '.' + LPair.Name])];
      end;
    end;
  end;
end;

procedure TApiEnvironments.RestoreSecrets(const ACollection: TApiCollection; const AFileName: string);
begin
  var LItem := Find(COLLECTION_MARK + ExtractFileName(AFileName));
  if LItem = nil then
  begin
    Exit;
  end;

  ACollection.VisitSecrets(
    procedure(const AKey: string; var AValue: string)
    begin
      var LIndex := IndexOfPair(LItem.Hidden, AKey);
      if (AValue = '') and (LIndex >= 0) then
      begin
        AValue := LItem.Hidden[LIndex].Value;
      end;
    end);
end;

procedure TApiEnvironments.KeepSecrets(const ACollection: TApiCollection; const AFileName: string);
begin
  var LPairs: TApiKeyValues := nil;
  ACollection.VisitSecrets(
    procedure(const AKey: string; var AValue: string)
    begin
      if ApiIsLiteral(AValue) then
      begin
        PutPair(LPairs, AKey, AValue);
      end;
    end);

  var LName := COLLECTION_MARK + ExtractFileName(AFileName);
  var LItem := Find(LName);
  if LItem = nil then
  begin
    if Length(LPairs) = 0 then
    begin
      Exit;
    end;

    LItem := Need(LName);
  end;

  if not SamePairs(LItem.Hidden, LPairs) then
  begin
    LItem.Hidden := LPairs;
    FHiddenChanged := True;
  end;
end;
{$ENDREGION}

{$REGION 'TApiSession'}
constructor TApiSession.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
end;

destructor TApiSession.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TApiSession.Put(const AName, AValue: string; ASecret: Boolean);
begin
  FLock.Enter;
  try
    PutPair(FValues, AName, AValue);
    FValues[IndexOfPair(FValues, AName)].Secret := ASecret;
  finally
    FLock.Leave;
  end;
end;

function TApiSession.TryGet(const AName: string; out AValue: string): Boolean;
begin
  AValue := '';
  FLock.Enter;
  try
    var LIndex := IndexOfPair(FValues, AName);
    Result := LIndex >= 0;
    if Result then
    begin
      AValue := FValues[LIndex].Value;
    end;
  finally
    FLock.Leave;
  end;
end;

function TApiSession.All: TApiKeyValues;
begin
  FLock.Enter;
  try
    Result := Copy(FValues);
  finally
    FLock.Leave;
  end;
end;

procedure TApiSession.Clear;
begin
  FLock.Enter;
  try
    FValues := nil;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'TApiContext'}
constructor TApiContext.Create(const ACollection: TApiCollection; const AEnvs: TApiEnvironments;
  const AEnvName: string; ASession: TApiSession; const ABaseFolder: string);
begin
  inherited Create;
  if Assigned(ACollection) then
  begin
    FVariables := Copy(ACollection.Variables);
    FOptions := ACollection.Options;
  end;

  FEnvs := if Assigned(AEnvs) then AEnvs.Clone else TApiEnvironments.Create;
  FEnvName := AEnvName;
  FSession := ASession;
  FBaseFolder := ABaseFolder;
end;

destructor TApiContext.Destroy;
begin
  FEnvs.Free;
  inherited;
end;

function TApiContext.Find(const AName: string; out AVariable: TApiVariable): Boolean;
begin
  AVariable := Default(TApiVariable);
  AVariable.Name := AName;
  if DynamicValue(AName, AVariable.Value) then
  begin
    AVariable.Origin := aorDynamic;
    Exit(True);
  end;

  if Assigned(FSession) then
  begin
    for var LPair in FSession.All do
    begin
      if SameText(LPair.Name, AName) then
      begin
        AVariable.Value := LPair.Value;
        AVariable.Secret := LPair.Secret;
        AVariable.Origin := aorCaptured;
        Exit(True);
      end;
    end;
  end;

  if (FEnvName <> '') and FEnvs.TryGet(FEnvName, AName, AVariable.Value) then
  begin
    AVariable.Origin := aorEnvironment;
    for var LPair in FEnvs.Variables(FEnvName) do
    begin
      { the value of an environment variable of the system is not in any file, and is one to hide }
      if SameText(LPair.Name, AName) then
      begin
        AVariable.Secret := LPair.Secret or LPair.Value.StartsWith('env:', True);
      end;
    end;

    Exit(True);
  end;

  for var LPair in FVariables do
  begin
    if LPair.Enabled and SameText(LPair.Name, AName) and not (LPair.Secret and (LPair.Value = '')) then
    begin
      AVariable.Value := ApiResolveEnvRef(LPair.Value);
      AVariable.Secret := LPair.Secret or LPair.Value.StartsWith('env:', True);
      AVariable.Origin := aorCollection;
      Exit(True);
    end;
  end;

  Result := False;
end;

function TApiContext.Lookup: TApiLookup;
begin
  Result :=
    function(const AName: string; out AValue: string): Boolean
    begin
      var LVariable: TApiVariable;
      Result := Self.Find(AName, LVariable);
      AValue := LVariable.Value;
    end;
end;

function TApiContext.Expand(const AText: string): string;
begin
  Result := ApiExpand(AText, Lookup).Text;
end;

function TApiContext.Secrets: TArray<string>;
begin
  var LNames := autofree TList<string>.Create;
  if Assigned(FSession) then
  begin
    for var LPair in FSession.All do
    begin
      LNames.Add(LPair.Name);
    end;
  end;

  for var LPair in FEnvs.Variables(FEnvName) do
  begin
    LNames.Add(LPair.Name);
  end;

  for var LPair in FVariables do
  begin
    LNames.Add(LPair.Name);
  end;

  Result := nil;
  for var LName in LNames do
  begin
    var LVariable: TApiVariable;
    if Find(LName, LVariable) and LVariable.Secret and (LVariable.Value <> '') then
    begin
      Result := Result + [LVariable.Value, Expand(LVariable.Value)];
    end;
  end;
end;

function TApiContext.FullPath(const AFileName: string): string;
begin
  Result := AFileName;
  if (Result <> '') and (FBaseFolder <> '') and not TPath.IsPathRooted(Result) then
  begin
    Result := TPath.GetFullPath(TPath.Combine(FBaseFolder, Result));
  end;
end;
{$ENDREGION}

initialization
  GResStrings[0].Res := @SApiSecretInFile; GResStrings[0].Name := 'SApiSecretInFile';
  GResStrings[1].Res := @SApiSecretInCollection; GResStrings[1].Name := 'SApiSecretInCollection';
  RegisterLangStrings('Net.ApiClient.Env', GResStrings);

finalization
  UnregisterLangStrings(GResStrings);

end.
