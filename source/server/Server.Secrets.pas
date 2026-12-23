unit Server.Secrets;

{ Secrets of the configuration. A value names where the secret is - "env:DB_PASSWORD" an environment variable,
  "file:db.txt" a file beside the configuration, "dpapi:db" a file of the folder secrets\ beside it that only this
  machine can read (Windows encrypts it) - so the configuration itself can be shown and kept anywhere.
  Every secret read is remembered: HideSecrets takes them out of a text on its way to the log or the console. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json;
{$ENDREGION}

type
  { a secret that cannot be read; says its key's place, never a value }
  ESecretError = class(Exception);

{ AText names a secret ("env:", "file:", "dpapi:") }
function IsSecretReference(const AText: string): Boolean;
{ the secret AText names, or AText itself when it names none }
function ReadSecret(const AText: string): string;
{ every text of AJson, however deep, that names a secret becomes the secret }
procedure ResolveSecrets(AJson: TJsonObject);

{ keeps AValue as "dpapi:<AName>". The key is the machine's: whoever reads the file here can decrypt it, so the folder
  is for the server's account and the administrators alone }
procedure WriteSecret(const AName, AValue: string);
{ where that is; raises for a name that is none }
function SecretFile(const AName: string): string;
{ a setting of this name holds a secret (password, apiToken ...) }
function IsSecretName(const AName: string): Boolean;

{ the folder a relative "file:" and "secrets" are under }
procedure SetSecretFolder(const AFolder: string);
{ takes ASecret out of what HideSecrets is given from now on }
procedure RememberSecret(const ASecret: string);
{ AText with every secret read so far as *** }
function HideSecrets(const AText: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
  System.Crypt;
{$ENDREGION}

const
  EnvironmentPrefix = 'env:';
  FilePrefix = 'file:';
  ProtectedPrefix = 'dpapi:';
  ProtectedFolder = 'secrets';
  SecretWords: array of string = ['password', 'passwd', 'secret', 'token', 'apikey', 'api_key', 'privatekey'];
  { a shorter one would blot out half of every text }
  ShortestHidden = 4;

var
  Guard: TCriticalSection;
  Known: TArray<string>;
  { the console's requests set it and read it at the same time }
  SecretFolder: string;

function IsSecretReference(const AText: string): Boolean;
begin
  Result := AText.StartsWith(EnvironmentPrefix) or AText.StartsWith(FilePrefix) or
    AText.StartsWith(ProtectedPrefix);
end;

function IsSecretName(const AName: string): Boolean;
begin
  Result := False;
  for var SecretWord in SecretWords do
    Result := Result or AName.ToLower.EndsWith(SecretWord);
end;

procedure SetSecretFolder(const AFolder: string);
begin
  Guard.Enter;
  try
    SecretFolder := AFolder;
  finally
    Guard.Leave;
  end;
end;

function InSecretFolder(const AName: string): string;
begin
  Guard.Enter;
  try
    Result := TPath.Combine(SecretFolder, AName);
  finally
    Guard.Leave;
  end;
end;

{ of letters, digits, - and _: nothing that leads out of the folder }
function SecretFile(const AName: string): string;
begin
  var IsGood := AName <> '';
  for var Character in AName do
    IsGood := IsGood and CharInSet(Character, ['0'..'9', 'a'..'z', 'A'..'Z', '-', '_']);
  if not IsGood then
    raise ESecretError.CreateFmt('"%s" is no name of a secret: letters, digits, - and _', [AName]);
  Result := TPath.Combine(InSecretFolder(ProtectedFolder), AName);
end;

procedure WriteSecret(const AName, AValue: string);
begin
  if AValue = '' then
    raise ESecretError.CreateFmt('the secret %s is empty', [AName]);
  var FileName := SecretFile(AName);
  ForceDirectories(ExtractFilePath(FileName));
  TFile.WriteAllBytes(FileName, TCrypt.ProtectData(TEncoding.UTF8.GetBytes(AValue), dsMachine));
  RememberSecret(AValue);
end;

function ReadProtected(const AName: string): string;
begin
  var FileName := SecretFile(AName);
  if not FileExists(FileName) then
    raise ESecretError.CreateFmt('the secret %s is not in %s', [AName, ExtractFilePath(FileName)]);
  try
    Result := TEncoding.UTF8.GetString(TCrypt.UnprotectData(TFile.ReadAllBytes(FileName)));
  except
    on E: ECryptError do
      raise ESecretError.CreateFmt('the secret %s cannot be read on this machine: set it again', [AName]);
  end;
end;

procedure RememberSecret(const ASecret: string);
begin
  if Length(ASecret) < ShortestHidden then
    Exit;

  Guard.Enter;
  try
    for var Secret in Known do
      if Secret = ASecret then
        Exit;

    { the longest first: one may hold another }
    var Place := 0;
    while (Place < Length(Known)) and (Length(Known[Place]) >= Length(ASecret)) do
      Inc(Place);
    Known := Copy(Known, 0, Place) + [ASecret] + Copy(Known, Place, MaxInt);
  finally
    Guard.Leave;
  end;
end;

function HideSecrets(const AText: string): string;
begin
  Guard.Enter;
  try
    { the array itself is never changed in place }
    var Secrets := Known;
    Result := AText;
    for var Secret in Secrets do
      Result := Result.Replace(Secret, '***');
  finally
    Guard.Leave;
  end;
end;

function ReadSecret(const AText: string): string;
begin
  Result := AText;
  if AText.StartsWith(EnvironmentPrefix) then
  begin
    var Variable := AText.Substring(Length(EnvironmentPrefix));
    Result := GetEnvironmentVariable(Variable);
    if Result = '' then
      raise ESecretError.CreateFmt('the environment variable %s is not set', [Variable]);
  end
  else if AText.StartsWith(FilePrefix) then
  begin
    var FileName := AText.Substring(Length(FilePrefix));
    if TPath.IsRelativePath(FileName) then
      FileName := InSecretFolder(FileName);
    if not FileExists(FileName) then
      raise ESecretError.CreateFmt('the file %s is not there', [FileName]);
    { an editor ends a file with a line break: not the secret's }
    Result := TFile.ReadAllText(FileName, TEncoding.UTF8).TrimRight([#13, #10]);
    if Result = '' then
      raise ESecretError.CreateFmt('the file %s is empty', [FileName]);
  end
  else if AText.StartsWith(ProtectedPrefix) then
    Result := ReadProtected(AText.Substring(Length(ProtectedPrefix)))
  else
    Exit;

  RememberSecret(Result);
end;

procedure ResolveArray(AItems: TJsonArray); forward;

procedure ResolveSecrets(AJson: TJsonObject);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var Key := AJson.Names[I];
    case AJson.Types[Key] of
      jdtString:
        try
          AJson.S[Key] := ReadSecret(AJson.S[Key]);
        except
          on E: ESecretError do
            raise ESecretError.Create(Key + ': ' + E.Message);
        end;
      jdtObject:
        if not AJson.IsNull(Key) then
          ResolveSecrets(AJson.O[Key]);
      jdtArray:
        ResolveArray(AJson.A[Key]);
    else
      { a number, a truth value: no secret }
    end;
  end;
end;

procedure ResolveArray(AItems: TJsonArray);
begin
  for var I := 0 to AItems.Count - 1 do
    case AItems.Types[I] of
      jdtString:
        AItems.S[I] := ReadSecret(AItems.S[I]);
      jdtObject:
        if not AItems.IsNull(I) then
          ResolveSecrets(AItems.O[I]);
      jdtArray:
        ResolveArray(AItems.A[I]);
    else
      { as above }
    end;
end;

initialization
  Guard := TCriticalSection.Create;

finalization
  Guard.Free;

end.
