unit Server.Secrets;

{ Secrets of the configuration. A value names where the secret is - "env:DB_PASSWORD" an environment variable,
  "file:db.txt" a file beside the configuration - so the configuration itself can be shown and kept anywhere.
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

{ AText names a secret ("env:", "file:") }
function IsSecretReference(const AText: string): Boolean;
{ the secret AText names, or AText itself when it names none }
function ReadSecret(const AText: string): string;
{ every text of AJson, however deep, that names a secret becomes the secret }
procedure ResolveSecrets(AJson: TJsonObject);

{ the folder a relative "file:" is under }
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
  System.IOUtils;
{$ENDREGION}

const
  EnvironmentPrefix = 'env:';
  FilePrefix = 'file:';
  { a shorter one would blot out half of every text }
  ShortestHidden = 4;

var
  Guard: TCriticalSection;
  Known: TArray<string>;
  SecretFolder: string;

function IsSecretReference(const AText: string): Boolean;
begin
  Result := AText.StartsWith(EnvironmentPrefix) or AText.StartsWith(FilePrefix);
end;

procedure SetSecretFolder(const AFolder: string);
begin
  SecretFolder := AFolder;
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
      FileName := TPath.Combine(SecretFolder, FileName);
    if not FileExists(FileName) then
      raise ESecretError.CreateFmt('the file %s is not there', [FileName]);
    { an editor ends a file with a line break: not the secret's }
    Result := TFile.ReadAllText(FileName, TEncoding.UTF8).TrimRight([#13, #10]);
    if Result = '' then
      raise ESecretError.CreateFmt('the file %s is empty', [FileName]);
  end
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
