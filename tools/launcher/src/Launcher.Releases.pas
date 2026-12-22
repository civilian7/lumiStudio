unit Launcher.Releases;

{ The releases of a GitHub repository: the newest version of a program, its asset, and whether a downloaded asset is
  the one that was published. Shared by the launcher and launchertool. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Launcher.Http;
{$ENDREGION}

type
  ERelease = class(Exception);

  TReleaseVersion = record
    Numbers: array[0..3] of Integer;
    { '1.2.3' or '1.2.3.4'; False for anything else, a pre-release ('1.2.0-beta') too }
    class function TryParse(const AText: string; out AVersion: TReleaseVersion): Boolean; static;
    function CompareTo(const AOther: TReleaseVersion): Integer;
  end;

  TRelease = record
    Version: string;
    AssetName: string;
    AssetUrl: string;
    AssetSize: Int64;
    { sha256, lower case, as GitHub computed it; '' when it did not }
    Digest: string;
    { the asset's signature file; '' none }
    SignatureUrl: string;
    { what the user is shown: the text of the release (Markdown), its time (ISO 8601) and its page }
    Notes: string;
    PublishedAt: string;
    PageUrl: string;
    function Found: Boolean;
  end;

{ the newest release that is neither a draft nor a pre-release, whose tag is ATagPrefix and a version, and that has the
  asset <AAssetPrefix>-<version>.zip }
function NewestRelease(const ARepository, ATagPrefix, AAssetPrefix: string): TRelease;
function PickRelease(const AJson, ATagPrefix, AAssetPrefix: string): TRelease;

{ downloads the asset and checks its size, digest and, when there is a public key, its signature }
procedure DownloadRelease(const ARelease: TRelease; const AFileName, APublicKey: string;
  const AProgress: TDownloadProgress);

{ raises when the file is not the asset }
procedure CheckAsset(const ARelease: TRelease; const AFileName, APublicKey: string);

{ what is signed: the asset's name, which holds the version, and its digest }
function SignedText(const AAssetName, ADigest: string): TBytes;
function FileDigest(const AFileName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Hash,
  System.Json,
  System.NetEncoding,
  System.Crypt.Ed25519;
{$ENDREGION}

const
  ListLimit = 16 * 1024 * 1024;
  AssetLimit = Int64(2) * 1024 * 1024 * 1024;

function ApiBase: string;
begin
  Result := 'https://api.github.com';
  {$IFDEF LAUNCHER_TEST}
  Result := GetEnvironmentVariable('LAUNCHER_TEST_API');
  {$ENDIF}
end;

class function TReleaseVersion.TryParse(const AText: string; out AVersion: TReleaseVersion): Boolean;
begin
  AVersion := Default(TReleaseVersion);
  var Parts := AText.Split(['.']);
  if (Length(Parts) < 1) or (Length(Parts) > 4) then
    Exit(False);
  for var I := 0 to High(Parts) do
  begin
    for var Letter in Parts[I] do
      if not CharInSet(Letter, ['0'..'9']) then
        Exit(False);
    if not TryStrToInt(Parts[I], AVersion.Numbers[I]) then
      Exit(False);
  end;
  Result := True;
end;

function TReleaseVersion.CompareTo(const AOther: TReleaseVersion): Integer;
begin
  Result := 0;
  for var I := 0 to 3 do
    if Numbers[I] <> AOther.Numbers[I] then
      Exit(if Numbers[I] > AOther.Numbers[I] then 1 else -1);
end;

function TRelease.Found: Boolean;
begin
  Result := Version <> '';
end;

{ '' for null too: a release without a text }
function TextOf(AObject: TJsonObject; const AName: string): string;
begin
  Result := if AObject.Types[AName] = jdtString then AObject.S[AName] else '';
end;

function PickRelease(const AJson, ATagPrefix, AAssetPrefix: string): TRelease;
begin
  Result := Default(TRelease);
  var Best := Default(TReleaseVersion);
  var List := ParseJsonArray(AJson);
  if List = nil then
    raise ERelease.Create('not a list of releases');
  try
    for var I := 0 to List.Count - 1 do
    begin
      var Item := List.O[I];
      var Tag := Item.S['tag_name'];
      if Item.B['draft'] or Item.B['prerelease'] or not Tag.StartsWith(ATagPrefix) then
        Continue;
      var Text := Tag.Substring(Length(ATagPrefix));
      var Version: TReleaseVersion;
      if not TReleaseVersion.TryParse(Text, Version) or (Result.Found and (Version.CompareTo(Best) <= 0)) then
        Continue;

      var Release := Default(TRelease);
      Release.AssetName := AAssetPrefix + '-' + Text + '.zip';
      var Assets := Item.A['assets'];
      for var J := 0 to Assets.Count - 1 do
      begin
        var Asset := Assets.O[J];
        if Asset.S['name'] = Release.AssetName then
        begin
          Release.Version := Text;
          Release.AssetUrl := Asset.S['browser_download_url'];
          Release.AssetSize := Asset.L['size'];
          { null for an asset from before GitHub computed them }
          if TextOf(Asset, 'digest').StartsWith('sha256:') then
            Release.Digest := Asset.S['digest'].Substring(7).ToLower;
        end
        else if Asset.S['name'] = Release.AssetName + '.sig' then
          Release.SignatureUrl := Asset.S['browser_download_url'];
      end;
      if Release.Found then
      begin
        Release.Notes := TextOf(Item, 'body');
        Release.PublishedAt := TextOf(Item, 'published_at');
        Release.PageUrl := TextOf(Item, 'html_url');
        Result := Release;
        Best := Version;
      end;
    end;
  finally
    List.Free;
  end;
end;

function GetText(const AUrl: string; ALimit: Int64): string;
begin
  var Body := TBytesStream.Create;
  try
    HttpGet(AUrl, Body, ALimit);
    Result := TEncoding.UTF8.GetString(Body.Bytes, 0, Body.Size);
  finally
    Body.Free;
  end;
end;

function NewestRelease(const ARepository, ATagPrefix, AAssetPrefix: string): TRelease;
begin
  Result := PickRelease(GetText(ApiBase + '/repos/' + ARepository + '/releases?per_page=100', ListLimit), ATagPrefix,
    AAssetPrefix);
end;

function FileDigest(const AFileName: string): string;
begin
  Result := string(THashSHA2.GetHashStringFromFile(AFileName, THashSHA2.TSHA2Version.SHA256)).ToLower;
end;

function SignedText(const AAssetName, ADigest: string): TBytes;
begin
  Result := TEncoding.UTF8.GetBytes(AAssetName + #10 + ADigest);
end;

{ before the download: what cannot be checked is not fetched }
procedure NeedCheckable(const ARelease: TRelease; const APublicKey: string);
begin
  if (ARelease.Digest = '') and (APublicKey = '') then
    raise ERelease.Create('the asset has no digest to check');
  if (APublicKey <> '') and (ARelease.SignatureUrl = '') then
    raise ERelease.Create('the asset is not signed');
end;

procedure CheckAsset(const ARelease: TRelease; const AFileName, APublicKey: string);
begin
  NeedCheckable(ARelease, APublicKey);
  var Digest := FileDigest(AFileName);
  if (ARelease.Digest <> '') and (Digest <> ARelease.Digest) then
    raise ERelease.Create('the asset has another digest');
  if APublicKey <> '' then
  begin
    var Signature := TNetEncoding.Base64.DecodeStringToBytes(GetText(ARelease.SignatureUrl, 4096).Trim);
    if not Ed25519Verify(SignedText(ARelease.AssetName, Digest), Signature,
      TNetEncoding.Base64.DecodeStringToBytes(APublicKey)) then
      raise ERelease.Create('the signature is not that of the publisher');
  end;
end;

procedure DownloadRelease(const ARelease: TRelease; const AFileName, APublicKey: string;
  const AProgress: TDownloadProgress);
begin
  NeedCheckable(ARelease, APublicKey);
  var Target := TFileStream.Create(AFileName, fmCreate);
  try
    HttpGet(ARelease.AssetUrl, Target, AssetLimit, AProgress);
    if Target.Size <> ARelease.AssetSize then
      raise ERelease.Create('the asset has another size');
  finally
    Target.Free;
  end;
  CheckAsset(ARelease, AFileName, APublicKey);
end;

end.
