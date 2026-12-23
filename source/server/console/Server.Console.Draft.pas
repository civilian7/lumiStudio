unit Server.Console.Draft;

{ The changes that are not applied yet: a configuration that differs from the file, and the packages it needs. There is
  one, whoever looks at it. A secret in it is never shown: it goes out as Mask, and Mask coming back means "as it is". }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Json;
{$ENDREGION}

const
  Mask = '***';

type
  { what the pages asked for cannot be done; the text is for them }
  EDraftError = class(Exception);

  TConfigDraft = class
  strict private
    FBefore: string;
    { by service: what the package that is to come says of it }
    FDescribed: TJsonObject;
    { the package files to come, with their paths }
    FPackages: TStringList;
    FRoot: TJsonObject;
    FRootBefore: TJsonObject;
    { the object the last part of APath is in; nil: there is none and AMake is False }
    function FindParent(const APath: TArray<string>; AMake: Boolean): TJsonObject;
    function KeepUriPassword(const APath: TArray<string>; const AUri: string): string;
    function GetText: string;
    procedure RestoreMasked(const APath: string; ANew, AOld: TJsonBaseObject);
  public
    constructor Create;
    destructor Destroy; override;
    { begins anew from the text of the configuration }
    procedure Load(const AText: string);
    function HasChanges: Boolean;
    { AEntry: "value", or "remove": true. A password in a database's address is taken out and kept as a secret }
    procedure SetValue(const APath: TArray<string>; AEntry: TJsonObject);
    { keeps AValue under a name of its own and names it at APath: the secret of before stays for a rollback }
    procedure SetSecret(const APath: TArray<string>; const AValue: string);
    { the secret written at APath in the file itself is kept as SetSecret does }
    procedure HideSecret(const APath: TArray<string>);
    { the services of a package that is to come, as TServerAdmin.LookAtPackage found them }
    procedure AddPackage(const AFiles: TArray<string>; AServices: TJsonArray);
    { the configuration, the changed paths with before and after, the packages; no secrets }
    procedure WriteTo(AAnswer: TJsonObject);
    { the packages the configuration still names, with the shared ones that came along }
    function PackageFiles: TArray<string>;
    property Before: string read FBefore;
    property Text: string read GetText;
  end;

implementation

{$REGION 'uses'}
uses
  Server.Admin.Files,
  Server.Config,
  Server.Secrets;
{$ENDREGION}

const
  Sections: array of string = ['listen', 'databases', 'auth', 'limits', 'cors', 'log', 'services'];

function ParseObject(const AText: string): TJsonObject;
begin
  var Parsed: TJsonBaseObject := nil;
  try
    Parsed := TJsonBaseObject.Parse(AText);
  except
    on E: EJsonParserException do
      raise EDraftError.Create('the configuration is not JSON: ' + E.Message);
  end;
  if not (Parsed is TJsonObject) then
  begin
    Parsed.Free;
    raise EDraftError.Create('the configuration must be a JSON object');
  end;
  Result := TJsonObject(Parsed);
end;

{ AText, or what may be shown of it }
function Shown(const AKey, AText: string): string;
begin
  if (AText = '') or IsSecretReference(AText) then
    Exit(AText);
  if IsSecretName(AKey) then
    Exit(Mask);
  var Password := PasswordInUri(AText);
  Result := if Password = '' then AText else AText.Replace(':' + Password + '@', ':' + Mask + '@');
end;

procedure MaskArray(const AKey: string; AItems: TJsonArray); forward;

procedure MaskObject(AJson: TJsonObject);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var Key := AJson.Names[I];
    case AJson.Types[Key] of
      jdtObject:
        if not AJson.IsNull(Key) then
          MaskObject(AJson.O[Key]);
      jdtArray: MaskArray(Key, AJson.A[Key]);
      jdtString: AJson.S[Key] := Shown(Key, AJson.S[Key]);
    else
      { nothing to hide }
    end;
  end;
end;

procedure MaskArray(const AKey: string; AItems: TJsonArray);
begin
  for var I := 0 to AItems.Count - 1 do
    case AItems.Types[I] of
      jdtObject:
        if not AItems.IsNull(I) then
          MaskObject(AItems.O[I]);
      jdtArray: MaskArray(AKey, AItems.A[I]);
      jdtString: AItems.S[I] := Shown(AKey, AItems.S[I]);
    else
      { nothing to hide }
    end;
end;

{ one value, whatever it is }
procedure CopyValue(AFrom: TJsonObject; const AFromKey: string; ATo: TJsonObject; const AKey: string);
begin
  case AFrom.Types[AFromKey] of
    jdtObject:
      if AFrom.IsNull(AFromKey) then
        ATo.Remove(AKey)
      else
        ATo.O[AKey].Assign(AFrom.O[AFromKey]);
    jdtArray: ATo.A[AKey].Assign(AFrom.A[AFromKey]);
    jdtString: ATo.S[AKey] := AFrom.S[AFromKey];
    jdtBool: ATo.B[AKey] := AFrom.B[AFromKey];
    jdtInt, jdtLong: ATo.L[AKey] := AFrom.L[AFromKey];
    jdtULong: ATo.U[AKey] := AFrom.U[AFromKey];
  else
    ATo.F[AKey] := AFrom.F[AFromKey];
  end;
end;

{ TConfigDraft }

constructor TConfigDraft.Create;
begin
  inherited Create;
  FDescribed := TJsonObject.Create;
  FPackages := TStringList.Create;
  FRoot := TJsonObject.Create;
  FRootBefore := TJsonObject.Create;
end;

destructor TConfigDraft.Destroy;
begin
  FDescribed.Free;
  FPackages.Free;
  FRoot.Free;
  FRootBefore.Free;
  inherited Destroy;
end;

procedure TConfigDraft.Load(const AText: string);
begin
  var Root := autofree ParseObject(AText);
  FBefore := AText;
  FRoot.Assign(Root);
  FRootBefore.Assign(Root);
  FPackages.Clear;
  FDescribed.Clear;
end;

function TConfigDraft.HasChanges: Boolean;
begin
  Result := (FPackages.Count > 0) or (Length(ChangedPaths(FRootBefore, FRoot)) > 0);
end;

function TConfigDraft.GetText: string;
begin
  { nothing changed in it: as a person wrote it }
  Result := if Length(ChangedPaths(FRootBefore, FRoot)) = 0 then FBefore else FRoot.ToJSON(False) + sLineBreak;
end;

function TConfigDraft.FindParent(const APath: TArray<string>; AMake: Boolean): TJsonObject;
begin
  if Length(APath) = 0 then
    raise EDraftError.Create('"path" is empty');
  var IsKnown := False;
  for var Section in Sections do
    IsKnown := IsKnown or (Section = APath[0]);
  if not IsKnown then
    raise EDraftError.CreateFmt('the configuration has no "%s"', [APath[0]]);

  Result := FRoot;
  for var I := 0 to High(APath) - 1 do
  begin
    if APath[I] = '' then
      raise EDraftError.Create('"path" has an empty part');
    if not Result.Contains(APath[I]) and not AMake then
      Exit(nil);
    if Result.Contains(APath[I]) and (Result.Types[APath[I]] <> jdtObject) then
      raise EDraftError.CreateFmt('"%s" has no parts', [APath[I]]);
    Result := Result.O[APath[I]];
  end;
  if APath[High(APath)] = '' then
    raise EDraftError.Create('"path" has an empty part');
end;

{ a masked text gets what is at the same place now }
procedure TConfigDraft.RestoreMasked(const APath: string; ANew, AOld: TJsonBaseObject);

  procedure Lose(const AName: string);
  begin
    raise EDraftError.CreateFmt('%s.%s: the secret of before is not known here; give it again', [APath, AName]);
  end;

begin
  if ANew is TJsonObject then
  begin
    var New := TJsonObject(ANew);
    var Old := if AOld is TJsonObject then TJsonObject(AOld) else nil;
    for var I := 0 to New.Count - 1 do
    begin
      var Key := New.Names[I];
      var IsThere := (Old <> nil) and Old.Contains(Key) and (Old.Types[Key] = New.Types[Key]);
      case New.Types[Key] of
        jdtString:
          if New.S[Key].Contains(Mask) then
            if IsThere and (Shown(Key, Old.S[Key]) = New.S[Key]) then
              New.S[Key] := Old.S[Key]
            else
              Lose(Key);
        jdtObject:
          if not New.IsNull(Key) then
            RestoreMasked(APath + '.' + Key, New.O[Key], if IsThere then Old.O[Key] else nil);
        jdtArray: RestoreMasked(APath + '.' + Key, New.A[Key], if IsThere then Old.A[Key] else nil);
      else
        { no text }
      end;
    end;
    Exit;
  end;

  var NewItems := ANew as TJsonArray;
  var OldItems := if AOld is TJsonArray then TJsonArray(AOld) else nil;
  for var I := 0 to NewItems.Count - 1 do
  begin
    var IsThere := (OldItems <> nil) and (I < OldItems.Count) and (OldItems.Types[I] = NewItems.Types[I]);
    case NewItems.Types[I] of
      jdtString:
        if NewItems.S[I].Contains(Mask) then
          if IsThere then
            NewItems.S[I] := OldItems.S[I]
          else
            Lose(I.ToString);
      jdtObject:
        if not NewItems.IsNull(I) then
          RestoreMasked(APath + '.' + I.ToString, NewItems.O[I], if IsThere then OldItems.O[I] else nil);
      jdtArray: RestoreMasked(APath + '.' + I.ToString, NewItems.A[I], if IsThere then OldItems.A[I] else nil);
    else
      { no text }
    end;
  end;
end;

function TConfigDraft.KeepUriPassword(const APath: TArray<string>; const AUri: string): string;
begin
  Result := AUri;
  var Password := PasswordInUri(AUri);
  if (Password = '') or (Password = Mask) or (APath[0] <> 'databases') or (APath[High(APath)] <> 'uri') then
    Exit;
  SetSecret(Copy(APath, 0, High(APath)) + ['password'], Password);
  Result := AUri.Replace(':' + Password + '@', '@');
end;

procedure TConfigDraft.SetValue(const APath: TArray<string>; AEntry: TJsonObject);
begin
  if AEntry.B['remove'] then
  begin
    var Parent := FindParent(APath, False);
    if Parent <> nil then
      Parent.Remove(APath[High(APath)]);
    Exit;
  end;
  if not AEntry.Contains('value') then
    raise EDraftError.Create('"value" is missing');

  var Key := APath[High(APath)];
  { alone in an object, whatever it is: the masked texts are looked for in one way }
  var New := autofree TJsonObject.Create;
  CopyValue(AEntry, 'value', New, Key);
  var Parent := FindParent(APath, True);
  var Old := autofree TJsonObject.Create;
  if Parent.Contains(Key) then
    CopyValue(Parent, Key, Old, Key);
  RestoreMasked(string.Join('.', Copy(APath, 0, High(APath))), New, Old);
  if New.Contains(Key) and (New.Types[Key] = jdtString) then
    New.S[Key] := KeepUriPassword(APath, New.S[Key]);
  if New.Contains(Key) then
    CopyValue(New, Key, Parent, Key)
  else
    Parent.Remove(Key);
end;

procedure TConfigDraft.SetSecret(const APath: TArray<string>; const AValue: string);
begin
  if AValue = '' then
    raise EDraftError.Create('the secret is empty');
  var Parent := FindParent(APath, True);
  var Name := '';
  for var Letter in string.Join('-', APath).ToLower do
    if CharInSet(Letter, ['a'..'z', '0'..'9', '-']) then
      Name := Name + Letter;
  Name := Name + FormatDateTime('-yyyymmdd-hhnnss-zzz', Now);
  WriteSecret(Name, AValue);
  RememberSecret(AValue);
  Parent.S[APath[High(APath)]] := 'dpapi:' + Name;
end;

procedure TConfigDraft.HideSecret(const APath: TArray<string>);
begin
  var Parent := FindParent(APath, False);
  var Key := APath[High(APath)];
  if (Parent = nil) or not Parent.Contains(Key) or (Parent.Types[Key] <> jdtString) then
    raise EDraftError.CreateFmt('%s: there is no text', [string.Join('.', APath)]);
  var Plain := Parent.S[Key];
  if (Plain = '') or IsSecretReference(Plain) then
    Exit;
  if IsSecretName(Key) then
    SetSecret(APath, Plain)
  else
    Parent.S[Key] := KeepUriPassword(APath, Plain);
end;

procedure TConfigDraft.AddPackage(const AFiles: TArray<string>; AServices: TJsonArray);
begin
  var Package := ExtractFileName(AFiles[0]);
  for var I := 0 to AServices.Count - 1 do
  begin
    var Name := AServices.O[I].S['name'];
    FRoot.O['services'].O[Name].S['package'] := Package;
    FDescribed.O[Name].Assign(AServices.O[I]);
  end;
  for var FileName in AFiles do
    if FPackages.IndexOf(FileName) < 0 then
      FPackages.Add(FileName);
end;

function TConfigDraft.PackageFiles: TArray<string>;
begin
  { a service that was added and taken out again leaves no package: shared ones cannot be told apart and stay }
  Result := nil;
  for var FileName in FPackages do
  begin
    var IsNamed := False;
    var IsService := False;
    for var I := 0 to FDescribed.Count - 1 do
    begin
      var Name := FDescribed.Names[I];
      if not SameText(FDescribed.O[Name].S['package'], ExtractFileName(FileName)) then
        Continue;
      IsService := True;
      IsNamed := IsNamed or FRoot.O['services'].Contains(Name);
    end;
    if IsNamed or not IsService then
      Result := Result + [FileName];
  end;
end;

{ what is at databases.main.maxPool, as text }
function TextAt(ARoot: TJsonObject; const APath: string): string;
begin
  Result := '';
  var Parts := APath.Split(['.']);
  var Place := ARoot;
  for var I := 0 to High(Parts) - 1 do
  begin
    if not Place.Contains(Parts[I]) or (Place.Types[Parts[I]] <> jdtObject) then
      Exit;
    Place := Place.O[Parts[I]];
  end;
  var Key := Parts[High(Parts)];
  if Place.Contains(Key) then
    case Place.Types[Key] of
      jdtObject: Result := if Place.IsNull(Key) then 'null' else Place.O[Key].ToJSON;
      jdtArray: Result := Place.A[Key].ToJSON;
    else
      Result := Place.S[Key];
    end;
end;

procedure TConfigDraft.WriteTo(AAnswer: TJsonObject);
begin
  var ShownBefore := autofree TJsonObject.Create;
  ShownBefore.Assign(FRootBefore);
  MaskObject(ShownBefore);
  var Config := AAnswer.O['config'];
  Config.Assign(FRoot);
  MaskObject(Config);

  AAnswer.A['changes'];
  for var Path in ChangedPaths(FRootBefore, FRoot) do
  begin
    var Entry := AAnswer.A['changes'].AddObject;
    Entry.S['path'] := Path;
    Entry.S['before'] := TextAt(ShownBefore, Path);
    Entry.S['after'] := TextAt(Config, Path);
  end;
  AAnswer.A['packages'];
  for var FileName in PackageFiles do
    AAnswer.A['packages'].Add(ExtractFileName(FileName));
  AAnswer.O['described'].Assign(FDescribed);
end;

end.
