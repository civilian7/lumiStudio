/// <summary>
///   lumi-api 환경과 변수 — <c>environments.json</c>(공유)·<c>environments.private.json</c>(비밀), <c>{{변수}}</c> 치환,
///   비밀 경고.
/// </summary>
/// <remarks>
///   <para>값 찾는 순서: 동적 변수(<c>$guid</c> 등) → 환경(비밀 파일이 공유 파일을 덮음) → 컬렉션 변수.</para>
///   <para>값이 <c>env:이름</c> 이면 그 환경 변수를 쓴다 — 비밀을 파일에 적지 않는 길이다.</para>
/// </remarks>
unit Net.ApiClient.Env;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  Net.ApiClient.Model;

const
  /// <summary>공유 환경 파일 이름(git 에 넣는다).</summary>
  API_ENV_FILE = 'environments.json';
  /// <summary>비밀 환경 파일 이름(git 에 넣지 않는다).</summary>
  API_ENV_PRIVATE_FILE = 'environments.private.json';

type
  /// <summary>환경 묶음 — 이름 → (변수 → 값).</summary>
  TApiEnvironments = class
  strict private
    FShared: TObjectDictionary<string, TDictionary<string, string>>;
    FPrivate: TObjectDictionary<string, TDictionary<string, string>>;
    FOrder: TList<string>;
    procedure LoadInto(const AFile: string; const ATarget: TObjectDictionary<string, TDictionary<string, string>>);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>폴더의 두 파일을 읽는다(없으면 건너뜀).</summary>
    procedure LoadFromFolder(const AFolder: string);
    /// <summary>공유 값을 넣는다(시험·화면 편집).</summary>
    procedure SetShared(const AEnv, AName, AValue: string);
    /// <summary>비밀 값을 넣는다.</summary>
    procedure SetPrivate(const AEnv, AName, AValue: string);
    /// <summary>환경 이름들(파일에 나온 순서).</summary>
    function Names: TArray<string>;
    /// <summary>한 환경의 값 — 비밀이 공유를 덮고, <c>env:</c> 는 풀린다. 없으면 빈 값과 False.</summary>
    function TryGet(const AEnv, AName: string; out AValue: string): Boolean;
    /// <summary>공유 파일에 비밀처럼 보이는 값이 적혀 있으면 경고 문장들.</summary>
    function SharedSecretWarnings: TArray<string>;
  end;

  /// <summary>치환 결과.</summary>
  TApiExpandResult = record
    Text: string;
    /// <summary>값을 찾지 못한 변수 이름(그대로 <c>{{이름}}</c> 로 남는다).</summary>
    Missing: TArray<string>;
  end;

  /// <summary>변수 값을 찾는 함수. 찾으면 True.</summary>
  TApiLookup = reference to function(const AName: string; out AValue: string): Boolean;

/// <summary>
///   <c>{{이름}}</c> 를 값으로 바꾼다. 값 안의 <c>{{...}}</c> 도 다시 바꾼다(최대 5단).
///   동적 변수: <c>$guid</c>, <c>$timestamp</c>(유닉스 초), <c>$isoTimestamp</c>, <c>$randomInt</c>.
/// </summary>
function ApiExpand(const AText: string; const ALookup: TApiLookup): TApiExpandResult;

/// <summary>환경 + 컬렉션 변수로 찾는 함수를 만든다. <c>AEnv</c> 가 비면 컬렉션 변수만.</summary>
function ApiLookupOf(const AEnvs: TApiEnvironments; const AEnv: string;
  const ACollection: TApiCollection): TApiLookup;

/// <summary><c>env:이름</c> 이면 환경 변수 값, 아니면 그대로.</summary>
function ApiResolveEnvRef(const AValue: string): string;

/// <summary>이름이 비밀처럼 보이는가(password·secret·token·apikey…).</summary>
function ApiLooksSecret(const AName: string): Boolean;

/// <summary>컬렉션에 비밀이 그대로 적혀 있으면 경고 문장들(변수·인증).</summary>
function ApiCollectionSecretWarnings(const ACollection: TApiCollection): TArray<string>;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.DateUtils,
  System.Json;

resourcestring
  SApiSecretInFile = '%s: «%s» 에 비밀이 그대로 적혀 있습니다 — environments.private.json 이나 env:이름 을 쓰십시오.';
  SApiSecretInCollection = '컬렉션: «%s» 에 비밀이 그대로 적혀 있습니다 — 변수({{이름}})로 바꾸고 값은 비밀 환경 파일에 두십시오.';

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

/// <summary>값이 비밀을 직접 담았는가 — 비었거나 변수·env: 참조면 아니다.</summary>
function IsLiteralSecret(const AValue: string): Boolean;
begin
  var LValue := Trim(AValue);
  Result := (LValue <> '') and not LValue.StartsWith('env:', True) and not LValue.Contains('{{');
end;

function DynamicValue(const AName: string; out AValue: string): Boolean;
begin
  Result := True;
  if SameText(AName, '$guid') then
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
    if ApiLooksSecret(LPair.Name) and IsLiteralSecret(LPair.Value) then
    begin
      Result := Result + [Format(SApiSecretInCollection, [LPair.Name])];
    end;
  end;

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
      if IsLiteralSecret(LField.Value) then
      begin
        var LText := Format(SApiSecretInCollection, [LField.Key]);
        if not TArray.Contains<string>(Result, LText) then
        begin
          Result := Result + [LText];
        end;
      end;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TApiEnvironments'}
constructor TApiEnvironments.Create;
begin
  inherited Create;
  FShared := TObjectDictionary<string, TDictionary<string, string>>.Create([doOwnsValues]);
  FPrivate := TObjectDictionary<string, TDictionary<string, string>>.Create([doOwnsValues]);
  FOrder := TList<string>.Create;
end;

destructor TApiEnvironments.Destroy;
begin
  FOrder.Free;
  FPrivate.Free;
  FShared.Free;
  inherited;
end;

procedure TApiEnvironments.LoadInto(const AFile: string;
  const ATarget: TObjectDictionary<string, TDictionary<string, string>>);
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
      var LEnv := LRoot.Names[I];
      var LVars := LRoot.O[LEnv];
      for var K := 0 to LVars.Count - 1 do
      begin
        if ATarget = FShared then
        begin
          SetShared(LEnv, LVars.Names[K], LVars.S[LVars.Names[K]]);
        end
        else
        begin
          SetPrivate(LEnv, LVars.Names[K], LVars.S[LVars.Names[K]]);
        end;
      end;
    end;
  finally
    LValue.Free;
  end;
end;

procedure TApiEnvironments.LoadFromFolder(const AFolder: string);
begin
  LoadInto(TPath.Combine(AFolder, API_ENV_FILE), FShared);
  LoadInto(TPath.Combine(AFolder, API_ENV_PRIVATE_FILE), FPrivate);
end;

procedure SetIn(const ATarget: TObjectDictionary<string, TDictionary<string, string>>; const AOrder: TList<string>;
  const AEnv, AName, AValue: string);
begin
  var LVars: TDictionary<string, string>;
  if not ATarget.TryGetValue(AEnv, LVars) then
  begin
    LVars := TDictionary<string, string>.Create;
    ATarget.Add(AEnv, LVars);
  end;

  if not AOrder.Contains(AEnv) then
  begin
    AOrder.Add(AEnv);
  end;

  LVars.AddOrSetValue(LowerCase(AName), AValue);
end;

procedure TApiEnvironments.SetShared(const AEnv, AName, AValue: string);
begin
  SetIn(FShared, FOrder, AEnv, AName, AValue);
end;

procedure TApiEnvironments.SetPrivate(const AEnv, AName, AValue: string);
begin
  SetIn(FPrivate, FOrder, AEnv, AName, AValue);
end;

function TApiEnvironments.Names: TArray<string>;
begin
  Result := FOrder.ToArray;
end;

function TApiEnvironments.TryGet(const AEnv, AName: string; out AValue: string): Boolean;
begin
  var LVars: TDictionary<string, string>;
  var LKey := LowerCase(AName);
  if FPrivate.TryGetValue(AEnv, LVars) and LVars.TryGetValue(LKey, AValue) then
  begin
    AValue := ApiResolveEnvRef(AValue);
    Exit(True);
  end;

  if FShared.TryGetValue(AEnv, LVars) and LVars.TryGetValue(LKey, AValue) then
  begin
    AValue := ApiResolveEnvRef(AValue);
    Exit(True);
  end;

  AValue := '';
  Result := False;
end;

function TApiEnvironments.SharedSecretWarnings: TArray<string>;
begin
  Result := nil;
  for var LEnv in FOrder do
  begin
    var LVars: TDictionary<string, string>;
    if not FShared.TryGetValue(LEnv, LVars) then
    begin
      Continue;
    end;

    for var LPair in LVars do
    begin
      if ApiLooksSecret(LPair.Key) and IsLiteralSecret(LPair.Value) then
      begin
        Result := Result + [Format(SApiSecretInFile, [API_ENV_FILE, LEnv + '.' + LPair.Key])];
      end;
    end;
  end;
end;
{$ENDREGION}

end.
