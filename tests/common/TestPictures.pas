unit TestPictures;

{ Where a test writes the pictures it looks at: a folder of this process, beside the program. The same program may run
  twice at once - two sessions, a loop that looks for a failure - and one must not read what the other is writing.

  The folder goes with the process when its tests passed; after a failure it stays. LUMI_KEEP_SHOTS, set to anything, keeps
  it always. }

interface

{ the folder, made; with a delimiter at its end }
function PictureFolder: string;
{ the full name of a picture in it }
function PictureFile(const AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  Winapi.Windows;
{$ENDREGION}

var
  Folder: string;

function PictureFolder: string;
begin
  if Folder = '' then
  begin
    Folder := IncludeTrailingPathDelimiter(TPath.Combine(ExtractFilePath(ParamStr(0)), 'pictures-' + IntToStr(GetCurrentProcessId)));
    { an earlier process had the same number }
    if TDirectory.Exists(Folder) then
      TDirectory.Delete(Folder, True);
    ForceDirectories(Folder);
  end;
  Result := Folder;
end;

function PictureFile(const AName: string): string;
begin
  Result := PictureFolder + AName;
end;

initialization

finalization
  if (Folder <> '') and (ExitCode = 0) and (GetEnvironmentVariable('LUMI_KEEP_SHOTS') = '') then
    try
      TDirectory.Delete(Folder, True);
    except
      { a picture that is still open somewhere: the next one to look will see it }
      on Exception do;
    end;

end.
