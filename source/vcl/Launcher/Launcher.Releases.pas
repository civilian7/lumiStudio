unit Launcher.Releases;

{ The releases of a program, from a GitHub repository or from a list on a server of the publisher's own: the newest
  version, its asset, and whether a downloaded asset is the one that was published. Shared by the launcher and
  launchertool.

  A server has one file, the list (docs\launcher.md), and the archives beside it: any web server that hands out files
  will do. What it says is not believed: it gives the digest too, so an asset from there is taken only with the
  publisher's signature (TReleaseSource.Problem). }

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
    { the signature itself, as a server's list has it; '' none }
    Signature: string;
    { what the user is shown: the text of the release (Markdown), its time (ISO 8601) and its page }
    Notes: string;
    PublishedAt: string;
    PageUrl: string;
    function Found: Boolean;
  end;

  { where a program's releases are }
  TReleaseSource = record
    { 'owner/name' on GitHub; '' not there }
    Repository: string;
    TagPrefix: string;
    AssetPrefix: string;
    { the address of the list on a server; '' none }
    Server: string;
    PublicKey: string;
    { why nothing can be taken from it, '' when it can }
    function Problem: string;
  end;

{ the newest release. With a server and a repository the server is asked first, and the repository when it does not
  answer or its list cannot be read }
function NewestRelease(const ASource: TReleaseSource): TRelease;
{ of GitHub's list: the newest release that is neither a draft nor a pre-release, whose tag is ATagPrefix and a version,
  and that has the asset <AAssetPrefix>-<version>.zip }
function PickRelease(const AJson, ATagPrefix, AAssetPrefix: string): TRelease;
{ of a server's list at AListUrl: the entry with the highest version. Its file is <AAssetPrefix>-<version>.zip, beside
  the list or anywhere on the same server }
function PickListed(const AJson, AListUrl, AAssetPrefix: string): TRelease;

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
  { a server's list has a few entries, not GitHub's hundred releases with all their assets }
  ServerListLimit = 1024 * 1024;
  AssetLimit = Int64(2) * 1024 * 1024 * 1024;
  ListFormat = 1;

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

{ 'https://host' of an address, the port only when it is not the scheme's own; '' when it is not such an address }
function OriginOf(const AUrl: string): string;
begin
  Result := '';
  var Start := AUrl.IndexOf('://');
  if Start < 1 then
    Exit;
  var Scheme := AUrl.Substring(0, Start).ToLower;
  if (Scheme <> 'https') and (Scheme <> 'http') then
    Exit;
  var Host := AUrl.Substring(Start + 3);
  var Ending := Host.IndexOfAny(['/', '?', '#']);
  if Ending >= 0 then
    Host := Host.Substring(0, Ending);
  Host := Host.ToLower;
  { a name and password before the host: what follows them is the host, which is easily misread }
  if (Host = '') or Host.Contains('@') then
    Exit;
  var Own := if Scheme = 'https' then ':443' else ':80';
  if Host.EndsWith(Own) then
    Host := Host.Substring(0, Length(Host) - Length(Own));
  Result := Scheme + '://' + Host;
end;

{ the address of a file the list names: beside the list ('App-1.2.0.zip', 'files/App-1.2.0.zip'), from the server's root
  ('/files/App-1.2.0.zip') or in full. In full it is to be on the list's own server: the signature would tell a changed
  file from anywhere, but a list is not to send the program's users to servers the publisher never named }
function ListedAddress(const AListUrl, AFile: string): string;
begin
  var Origin := OriginOf(AListUrl);
  if Origin = '' then
    raise ERelease.Create('not the address of a list: ' + AListUrl);
  { '//host/file' is an address in full without its scheme }
  if (AFile = '') or AFile.StartsWith('//') or AFile.Contains('\') or ('/' + AFile + '/').Contains('/../') or
    (AFile.IndexOfAny(['?', '#']) >= 0) then
    raise ERelease.Create('the list names no file of its server: ' + AFile);
  if AFile.Contains('://') then
  begin
    if OriginOf(AFile) <> Origin then
      raise ERelease.Create('the file is on another server: ' + AFile);
    Exit(AFile);
  end;
  if AFile.StartsWith('/') then
    Exit(Origin + AFile);
  var Folder := AListUrl;
  var Ending := Folder.IndexOfAny(['?', '#']);
  if Ending >= 0 then
    Folder := Folder.Substring(0, Ending);
  { the host alone has no folder to cut }
  var Path := Folder.Substring(Folder.IndexOf('://') + 3);
  Folder := if Path.Contains('/') then Folder.Substring(0, Folder.LastIndexOf('/') + 1) else Folder + '/';
  Result := Folder + AFile;
end;

function PickListed(const AJson, AListUrl, AAssetPrefix: string): TRelease;
begin
  Result := Default(TRelease);
  var List := ParseJsonObject(AJson);
  if List = nil then
    raise ERelease.Create('not a list of releases');
  try
    if (List.Types['format'] <> jdtInt) or (List.I['format'] <> ListFormat) or (List.Types['releases'] <> jdtArray) then
      raise ERelease.Create('not a list of releases');
    var Best := Default(TReleaseVersion);
    var Chosen: TJsonObject := nil;
    var Entries := List.A['releases'];
    for var I := 0 to Entries.Count - 1 do
    begin
      if Entries.Types[I] <> jdtObject then
        raise ERelease.Create('not a list of releases');
      var Entry := Entries.O[I];
      var Version: TReleaseVersion;
      { a pre-release ('1.2.0-beta') is passed over, as GitHub's are }
      if not TReleaseVersion.TryParse(TextOf(Entry, 'version'), Version) or
        ((Chosen <> nil) and (Version.CompareTo(Best) <= 0)) then
        Continue;
      Chosen := Entry;
      Best := Version;
    end;
    if Chosen = nil then
      Exit;

    { only the one that would be taken is looked at closely: what is wrong with it is told, not passed over for an
      older one }
    var Text := Chosen.S['version'];
    var Release := Default(TRelease);
    Release.AssetName := AAssetPrefix + '-' + Text + '.zip';
    Release.AssetUrl := ListedAddress(AListUrl, TextOf(Chosen, 'file'));
    { the name is what is signed with the digest: it says the version }
    if Release.AssetUrl.Substring(Release.AssetUrl.LastIndexOf('/') + 1) <> Release.AssetName then
      raise ERelease.Create('the file of ' + Text + ' is not ' + Release.AssetName);
    Release.AssetSize := if Chosen.Types['size'] in [jdtInt, jdtLong] then Chosen.L['size'] else 0;
    if (Release.AssetSize <= 0) or (Release.AssetSize > AssetLimit) then
      raise ERelease.Create('the list has no size the file can have');
    Release.Digest := TextOf(Chosen, 'sha256').ToLower;
    if Length(Release.Digest) <> 64 then
      raise ERelease.Create('the list has no digest of the file');
    for var Letter in Release.Digest do
      if not CharInSet(Letter, ['0'..'9', 'a'..'f']) then
        raise ERelease.Create('the list has no digest of the file');
    Release.Signature := TextOf(Chosen, 'signature').Trim;
    Release.Notes := TextOf(Chosen, 'notes');
    Release.PublishedAt := TextOf(Chosen, 'published');
    Release.PageUrl := TextOf(Chosen, 'page');
    Release.Version := Text;
    Result := Release;
  finally
    List.Free;
  end;
end;

function TReleaseSource.Problem: string;
begin
  Result := '';
  if (Repository = '') and (Server = '') then
    Exit('the launcher has neither a repository nor a server');
  if Server = '' then
    Exit;
  { the server gives the digest with the file: whoever can change one can change the other }
  if PublicKey = '' then
    Exit('a server needs the publisher''s key (PublicKey)');
  {$IFNDEF LAUNCHER_TEST}
  if not Server.ToLower.StartsWith('https://') then
    Exit('the server is to be an https address');
  {$ENDIF}
  if OriginOf(Server) = '' then
    Exit('not the address of a list: ' + Server);
end;

function NewestRelease(const ASource: TReleaseSource): TRelease;
begin
  var Problem := ASource.Problem;
  if Problem <> '' then
    raise ERelease.Create(Problem);
  if ASource.Server <> '' then
    try
      Exit(PickListed(GetText(ASource.Server, ServerListLimit), ASource.Server, ASource.AssetPrefix));
    except
      { that it has nothing newer is an answer; only no answer, or one that cannot be read, is not. The same key is
        asked of what GitHub has }
      on Exception do
        if ASource.Repository = '' then
          raise;
    end;
  Result := PickRelease(GetText(ApiBase + '/repos/' + ASource.Repository + '/releases?per_page=100', ListLimit),
    ASource.TagPrefix, ASource.AssetPrefix);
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
  if (APublicKey <> '') and (ARelease.SignatureUrl = '') and (ARelease.Signature = '') then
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
    var Text := if ARelease.Signature <> '' then ARelease.Signature else GetText(ARelease.SignatureUrl, 4096).Trim;
    var Signature: TBytes := nil;
    try
      Signature := TNetEncoding.Base64.DecodeStringToBytes(Text);
    except
      { not Base64: as good as none }
    end;
    if (Length(Signature) <> 64) or not Ed25519Verify(SignedText(ARelease.AssetName, Digest), Signature,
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
    { no more than the release says it has: the rest would be thrown away }
    HttpGet(ARelease.AssetUrl, Target, if ARelease.AssetSize > 0 then ARelease.AssetSize else AssetLimit, AProgress);
    if Target.Size <> ARelease.AssetSize then
      raise ERelease.Create('the asset has another size');
  finally
    Target.Free;
  end;
  CheckAsset(ARelease, AFileName, APublicKey);
end;

end.
