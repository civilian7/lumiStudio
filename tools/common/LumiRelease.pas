unit LumiRelease;

{ A release of a server as lumiserver takes it (Server.Releases): the manifest of its folder. }

interface

const
  ReleaseManifestName = 'manifest.json';

{ manifest.json: the SHA-256 of every file in AFolder and below it. The last thing written into a release: signing a
  file afterwards changes it }
procedure WriteReleaseManifest(const AFolder, AName: string);

implementation

{$REGION 'uses'}
uses
  SysUtils, Classes, System.Hash, System.Json, LumiDeploy;
{$ENDREGION}

procedure WriteReleaseManifest(const AFolder, AName: string);
begin
  var Root := IncludeTrailingPathDelimiter(AFolder);
  var Manifest := autofree TJsonObject.Create;
  Manifest.S['release'] := AName;
  var Files := Manifest.O['files'];
  for var FileName in FilesUnder(Root) do
  begin
    var Name := Copy(FileName, Length(Root) + 1, MaxInt).Replace('\', '/', [rfReplaceAll]);
    if not SameText(Name, ReleaseManifestName) then
      Files.S[Name] := LowerCase(THashSHA2.GetHashStringFromFile(FileName));
  end;

  var Text := autofree TStringList.Create;
  Text.Text := Manifest.ToJSON(False);
  Text.WriteBOM := False;
  Text.SaveToFile(Root + ReleaseManifestName, TEncoding.UTF8);
end;

end.
