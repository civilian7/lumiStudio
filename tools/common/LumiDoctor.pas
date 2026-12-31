unit LumiDoctor;

{ lumi doctor: what a build, a test or a package of this checkout or installation needs, and what is wrong with it,
  said at once rather than by the failure it would cause later. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  { what one check found. Level: 'ok', 'warning' (something does not work) or 'error' (no build) }
  TDoctorCheck = record
    Level: string;
    Name: string;
    Detail: string;
  end;

{ The checks of the platform in APlatform (its folder) with the toolchain in AToolchain; AProject: a project folder to
  check too, '' none }
function DoctorChecks(const APlatform, AToolchain, AProject: string): TArray<TDoctorCheck>;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.Json, System.DateUtils, LumiProjectFile, LumiInstaller;
{$ENDREGION}

function Found(const ALevel, AName, ADetail: string): TDoctorCheck;
begin
  Result.Level := ALevel;
  Result.Name := AName;
  Result.Detail := ADetail;
end;

{ the newest write time of the files AMask names under AFolder, 0 none }
function NewestFile(const AFolder, AMask: string): TDateTime;
begin
  Result := 0;
  if DirectoryExists(AFolder) then
    for var FileName in TDirectory.GetFiles(AFolder, AMask, TSearchOption.soAllDirectories) do
    begin
      var Time := TFile.GetLastWriteTime(FileName);
      if Time > Result then
        Result := Time;
    end;
end;

function DoctorChecks(const APlatform, AToolchain, AProject: string): TArray<TDoctorCheck>;
begin
  Result := nil;
  var Platform_ := IncludeTrailingPathDelimiter(APlatform);
  var Toolchain := IncludeTrailingPathDelimiter(AToolchain);
  var Bin := Platform_ + 'bin\';

  if FileExists(Toolchain + 'bin\x86_64-win64\ppcx64.exe') then
    Result := Result + [Found('ok', 'toolchain', AToolchain)]
  else
    Result := Result + [Found('error', 'toolchain', 'no compiler in ' + AToolchain + ' (LUMI_TOOLCHAIN names the folder)')];

  var Packages := TDirectory.Exists(Platform_ + 'lib\win64') and FileExists(Platform_ + 'lib\win64\base.cfg');
  if not Packages then
    Result := Result + [Found('error', 'libraries', 'not built: lumi lib')]
  else
  begin
    var Built := NewestFile(Platform_ + 'lib\win64', '*.ppu');
    var Source := NewestFile(Platform_ + 'source\vcl', '*.pas');
    var Time := NewestFile(Platform_ + 'source\rtl', '*.pas');
    if Time > Source then
      Source := Time;
    if Source > Built then
      Result := Result + [Found('warning', 'libraries', 'a source is newer than the built units: lumi lib')]
    else
      Result := Result + [Found('ok', 'libraries', 'built ' + FormatDateTime('yyyy-mm-dd hh:nn', Built))];
  end;

  var Missing := '';
  for var Tool in ['lumilsp.exe', 'lumidbg.exe', 'lumidesign.exe'] do
    if not FileExists(Bin + Tool) then
      Missing := Missing + ' ' + Tool;
  if Missing = '' then
    Result := Result + [Found('ok', 'tools', 'language server, debugger and design host are in bin')]
  else
    Result := Result + [Found('warning', 'tools', 'not in bin:' + Missing)];

  { the native libraries are copies of third_party\win64 (build-studio); a copy that differs is an old one }
  var Natives := Platform_ + 'third_party\win64';
  if DirectoryExists(Natives) then
  begin
    var Stale := '';
    for var Native in TDirectory.GetFiles(Natives, '*.dll') do
    begin
      var Placed := Bin + ExtractFileName(Native);
      if not FileExists(Placed) or (TFile.GetLastWriteTime(Placed) < TFile.GetLastWriteTime(Native)) then
        Stale := Stale + ' ' + ExtractFileName(Native);
    end;
    { their sources are newer: third_party itself was not brought up to date }
    var SqliteSource := NewestFile(Platform_ + 'third_party\src\db\sqlite3', '*.c*');
    var Sqlite := Natives + '\lumisqlite.dll';
    if Stale <> '' then
      Result := Result + [Found('warning', 'native libraries', 'missing or older in bin than in third_party\win64:' + Stale)]
    else if FileExists(Sqlite) and (SqliteSource > TFile.GetLastWriteTime(Sqlite)) then
      Result := Result + [Found('warning', 'native libraries',
        'lumisqlite.dll is older than its source: third_party\src\db\build.ps1')]
    else
      Result := Result + [Found('ok', 'native libraries', 'bin has those of third_party\win64')];
  end;

  var Iscc := FindIscc(Bin);
  if Iscc <> '' then
    Result := Result + [Found('ok', 'Inno Setup', Iscc)]
  else
    Result := Result + [Found('warning', 'Inno Setup', 'no ISCC.exe of Inno Setup 7: lumi package makes no installer (LUMI_ISCC)')];

  if AProject = '' then
    Exit;
  if not HasProjectFile(AProject) then
  begin
    Result := Result + [Found('error', 'project', 'no project file in ' + AProject)];
    Exit;
  end;
  var Doc := ParseJsonObject(TFile.ReadAllText(ProjectFileOf(AProject), TEncoding.UTF8));
  if Doc = nil then
  begin
    Result := Result + [Found('error', 'project', ProjectFileOf(AProject) + ' is not a JSON object')];
    Exit;
  end;
  try
    var Problems := '';
    if (Doc.S['main'] = '') or not FileExists(TPath.Combine(AProject, Doc.S['main'].Replace('/', '\'))) then
      Problems := Problems + '; the main file is not there: ' + Doc.S['main'];
    if Doc.Types['paths'] = jdtArray then
      for var I := 0 to Doc.A['paths'].Count - 1 do
      begin
        var Path := Doc.A['paths'].S[I];
        { a path with a variable or a wildcard is the build's to read }
        if (Pos('$', Path) = 0) and (Pos('*', Path) = 0) and
          not DirectoryExists(ExpandFileName(TPath.Combine(AProject, Path.Replace('/', '\')))) then
          Problems := Problems + '; a unit path is not there: ' + Path;
      end;
    if (Doc.S['icon'] <> '') and not FileExists(TPath.Combine(AProject, Doc.S['icon'].Replace('/', '\'))) then
      Problems := Problems + '; the icon is not there: ' + Doc.S['icon'];
    if Problems = '' then
      Result := Result + [Found('ok', 'project', ProjectFileOf(AProject))]
    else
      Result := Result + [Found('error', 'project', Copy(Problems, 3, MaxInt))];
  finally
    Doc.Free;
  end;
end;

end.
