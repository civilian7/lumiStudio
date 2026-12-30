unit Server.Releases;

(* An installation that keeps each version of the server in a folder of its own:

    current.txt            the name of the release that runs
    config\server.json     stays when the release changes
    releases\<name>\       lumiserver.exe with its packages and libraries, services\, manifest.json

  manifest.json has the SHA-256 of every file: {"release": "1.2.0", "files": {"services/orders.fpl": "<hex>", ...}}. A
  release is compared with it before it runs. That finds a copy that broke off and a file somebody exchanged; it is no
  protection from who may write to the folder, since they may write the manifest as well. *)

interface

const
  CurrentReleaseFile = 'current.txt';
  ReleasesFolder = 'releases';
  ReleaseManifest = 'manifest.json';
  ReleaseServices = 'services';

function IsInstallation(const AFolder: string): Boolean;

{ the name in current.txt; raises when it is none }
function CurrentRelease(const AInstallation: string): string;

{ where a release is; raises when AName is more than a name: it must not lead out of the installation }
function ReleaseFolder(const AInstallation, AName: string): string;

{ '' when the folder is what its manifest says, else what is not }
function FindReleaseFault(const AFolder: string): string;

{ the last thing done to a release: signing a file afterwards changes it }
procedure WriteReleaseManifest(const AFolder, AName: string; const ACommit: string = ''; AModified: Boolean = False);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  {$IFDEF LINUX}System.Classes,{$ENDIF}
  System.IOUtils,
  System.Hash,
  System.Json;
{$ENDREGION}

function IsInstallation(const AFolder: string): Boolean;
begin
  Result := FileExists(TPath.Combine(AFolder, CurrentReleaseFile));
end;

function CurrentRelease(const AInstallation: string): string;
begin
  Result := TFile.ReadAllText(TPath.Combine(AInstallation, CurrentReleaseFile), TEncoding.UTF8).Trim;
  if Result = '' then
    raise EArgumentException.CreateFmt('%s names no release', [CurrentReleaseFile]);
end;

function ReleaseFolder(const AInstallation, AName: string): string;
begin
  if (AName = '') or (AName = '.') or (AName = '..') or (AName.IndexOfAny(['\', '/', ':', '*', '?']) >= 0) then
    raise EArgumentException.CreateFmt('"%s" is no name of a release', [AName]);
  Result := TPath.Combine(TPath.Combine(AInstallation, ReleasesFolder), AName);
end;

{ AFileName: with its folder }
function IsProgramCode(const AFileName: string): Boolean;
begin
{$IFDEF LINUX}
  { a program has no extension there, and a library may have more after it (.so.3): by the first bytes, #127'ELF' }
  var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  var Mark: Cardinal := 0;
  if (Stream.Read(Mark, 4) = 4) and (Mark = $464C457F) then
    Exit(True);
{$ENDIF}
  var Extension := ExtractFileExt(AFileName);
  Result := SameText(Extension, '.exe') or SameText(Extension, '.dll') or SameText(Extension, '.fpl');
end;

{ code the manifest does not know: the system would load it all the same }
function FindUnlisted(const ARoot, AFolder: string; AFiles: TJsonObject): string;
begin
  Result := '';
  for var FileName in TDirectory.GetFiles(AFolder) do
  begin
    var Name := FileName.Substring(Length(ARoot)).Replace('\', '/');
    if IsProgramCode(FileName) and not AFiles.Contains(Name) then
      Exit(Name + ' is not in the manifest');
  end;
  for var Folder in TDirectory.GetDirectories(AFolder) do
  begin
    Result := FindUnlisted(ARoot, Folder, AFiles);
    if Result <> '' then
      Exit;
  end;
end;

function FindFault(const AFolder: string): string;
begin
  var Root := IncludeTrailingPathDelimiter(AFolder);
  var Parsed := autofree TJsonBaseObject.Parse(TFile.ReadAllText(Root + ReleaseManifest, TEncoding.UTF8));
  if not (Parsed is TJsonObject) or not TJsonObject(Parsed).Contains('files') then
    Exit(ReleaseManifest + ' has no "files"');

  var Files := TJsonObject(Parsed).O['files'];
  for var I := 0 to Files.Count - 1 do
  begin
    var Name := Files.Names[I];
    if not FileExists(Root + Name) then
      Exit(Name + ' is missing');
    if not SameText(THashSHA2.GetHashStringFromFile(Root + Name), Files.S[Name]) then
      Exit(Name + ' is not the file of the manifest');
  end;
  Result := FindUnlisted(Root, AFolder, Files);
end;

function FindReleaseFault(const AFolder: string): string;
begin
  if not DirectoryExists(AFolder) then
    Exit(AFolder + ' is not there');
  if not FileExists(TPath.Combine(AFolder, ReleaseManifest)) then
    Exit(AFolder + ' has no ' + ReleaseManifest);
  try
    Result := FindFault(ExcludeTrailingPathDelimiter(AFolder));
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

procedure AddHashes(const ARoot, AFolder: string; AFiles: TJsonObject);
begin
  for var FileName in TDirectory.GetFiles(AFolder) do
  begin
    var Name := FileName.Substring(Length(ARoot)).Replace('\', '/');
    if not SameText(Name, ReleaseManifest) then
      AFiles.S[Name] := THashSHA2.GetHashStringFromFile(FileName).ToLower;
  end;
  for var Folder in TDirectory.GetDirectories(AFolder) do
    AddHashes(ARoot, Folder, AFiles);
end;

procedure WriteReleaseManifest(const AFolder, AName: string; const ACommit: string; AModified: Boolean);
begin
  var Root := IncludeTrailingPathDelimiter(AFolder);
  var Manifest := autofree TJsonObject.Create;
  Manifest.S['release'] := AName;
  if ACommit <> '' then
  begin
    Manifest.S['commit'] := ACommit;
    Manifest.B['modified'] := AModified;
  end;
  AddHashes(Root, ExcludeTrailingPathDelimiter(AFolder), Manifest.O['files']);
  TFile.WriteAllBytes(Root + ReleaseManifest, TEncoding.UTF8.GetBytes(Manifest.ToJSON(False)));
end;

end.
