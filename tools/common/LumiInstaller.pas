unit LumiInstaller;

{ The installer of a program: the Inno Setup script lumi package makes from the project (docs\design\
  project-lifecycle.md 10), the tools it runs (ISCC, signtool) and the lines of their output it reports. The IDE uses
  it too (the script as it will be compiled, the check's errors). }

interface

{$REGION 'uses'}
uses
  SysUtils, Classes;
{$ENDREGION}

type
  { what the generated script says: from the project's "package" section, else its title, icon and versionInfo }
  TInstallerInfo = record
    { the program's name as the installer shows it, its id (Inno's AppId: one per product, never changed) }
    AppName, AppId: string;
    Publisher, Url: string;
    { the program's file name in the folder it installs to }
    ExeName: string;
    { the installer's own icon (an .ico, full path; '' Inno's) }
    IconFile: string;
    { the installer's file name without .exe and its version: Name-setup-1.2.0 }
    OutputBase: string;
    { a shortcut in the Start menu, an offered one on the desktop; per machine (administrator) or per user }
    StartMenu, DesktopIcon, PerMachine: Boolean;
    { the installer's languages: ko, en (Inno's Korean.isl, Default.isl) }
    Languages: TArray<string>;
    { installer.custom.iss: included at the end ('' none) }
    CustomInclude: string;
  end;

const
  { the script a project may own: lumi package --eject makes it, then compiles it as it is }
  OwnScriptName = 'installer.iss';
  { added to the generated script (its end): what the generation does not know }
  CustomScriptName = 'installer.custom.iss';
  // the name ISCC's /S gives the signing command (SignTool={#SignTool} in the script)
  SignToolName = 'lumi';

// the Inno Setup script; the values that change with each build (AppVersion, DistDir, OutputDir, SignTool) are
// ISCC's /D defines, so an ejected script keeps working
function InstallerScript(const AInfo: TInstallerInfo; AEjected: Boolean): string;

{ ISCC.exe: beside lumi (..\tools\innosetup, what lumiStudio's installer carries), LUMI_ISCC, an installed Inno
  Setup 6; '' none }
function FindIscc(const ALumiBin: string): string;

{ signtool.exe: LUMI_SIGNTOOL, else the newest Windows SDK's (x64); '' none }
function FindSignTool: string;

{ ISCC's errors and warnings in its output: 'Error on line 12 in C:\...\x.iss: Unknown directive' }
type
  TIsccMessage = record
    FileName: string;
    Line: Integer;
    Severity, Text: string;
  end;
function IsccMessages(const AOutput, AScript: string): TArray<TIsccMessage>;

{ an Inno string value: in double quotes, a quote doubled }
function IssQuoted(const AValue: string): string;

implementation

function IssQuoted(const AValue: string): string;
begin
  Result := '"' + AValue.Replace('"', '""', [rfReplaceAll]) + '"';
end;

// a value Inno reads up to the line's end: braces are its constants ({app}), so a literal one is doubled
function IssText(const AValue: string): string;
begin
  Result := AValue.Replace('{', '{{', [rfReplaceAll]);
end;

function InstallerScript(const AInfo: TInstallerInfo; AEjected: Boolean): string;
begin
  var Lines := TStringList.Create;
  try
    var Add := procedure(const ALine: string)
      begin
        Lines.Add(ALine);
      end;
    var Name := IssText(AInfo.AppName);
    var Exe := '{app}\' + AInfo.ExeName;
    if AEjected then
    begin
      Add('; ' + OwnScriptName + ': made by lumi package --eject, compiled by lumi package as it is. Edit it freely;');
      Add('; the build gives AppVersion, DistDir (what lumi package gathered), OutputDir and SignTool (when the');
      Add('; project signs) as defines.');
    end
    else
    begin
      Add('; Made by lumi package from the project file: not kept. ' + CustomScriptName + ' beside the project');
      Add('; file is added at the end; lumi package --eject makes ' + OwnScriptName + ' of this to edit as a whole.');
    end;
    Add('');
    Add('#ifndef AppVersion');
    Add('  #define AppVersion "1.0.0"');
    Add('#endif');
    Add('#ifndef DistDir');
    Add('  #define DistDir "out\dist"');
    Add('#endif');
    Add('#ifndef OutputDir');
    Add('  #define OutputDir "out\installer"');
    Add('#endif');
    Add('');
    Add('[Setup]');
    Add('AppId=' + IssText(AInfo.AppId));
    Add('AppName=' + Name);
    Add('AppVersion={#AppVersion}');
    Add('AppVerName=' + Name + ' {#AppVersion}');
    if AInfo.Publisher <> '' then
      Add('AppPublisher=' + IssText(AInfo.Publisher));
    if AInfo.Url <> '' then
      Add('AppPublisherURL=' + IssText(AInfo.Url));
    Add('DefaultDirName={autopf}\' + Name);
    Add('DefaultGroupName=' + Name);
    Add('DisableProgramGroupPage=yes');
    Add('OutputDir={#OutputDir}');
    Add('OutputBaseFilename=' + IssText(AInfo.OutputBase) + '-setup-{#AppVersion}');
    Add('Compression=lzma2');
    Add('SolidCompression=yes');
    Add('ArchitecturesAllowed=x64compatible');
    Add('ArchitecturesInstallIn64BitMode=x64compatible');
    Add('MinVersion=10.0');
    Add('PrivilegesRequired=' + (if AInfo.PerMachine then 'admin' else 'lowest'));
    Add('PrivilegesRequiredOverridesAllowed=dialog');
    Add('UninstallDisplayIcon=' + Exe);
    if AInfo.IconFile <> '' then
      Add('SetupIconFile=' + AInfo.IconFile);
    Add('WizardStyle=modern');
    Add('#ifdef SignTool');
    Add('SignTool={#SignTool}');
    Add('#endif');
    Add('');
    Add('[Languages]');
    for var Language in AInfo.Languages do
      if SameText(Language, 'ko') then
        Add('Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"')
      else if SameText(Language, 'en') then
        Add('Name: "english"; MessagesFile: "compiler:Default.isl"');
    if AInfo.DesktopIcon then
    begin
      Add('');
      Add('[Tasks]');
      Add('Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked');
    end;
    Add('');
    Add('[Files]');
    Add('Source: "{#DistDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs');
    if AInfo.StartMenu or AInfo.DesktopIcon then
    begin
      Add('');
      Add('[Icons]');
      if AInfo.StartMenu then
        Add('Name: "{group}\' + AInfo.AppName.Replace('"', '""', [rfReplaceAll]) + '"; Filename: "' + Exe + '"');
      if AInfo.DesktopIcon then
        Add('Name: "{autodesktop}\' + AInfo.AppName.Replace('"', '""', [rfReplaceAll]) + '"; Filename: "' + Exe +
          '"; Tasks: desktopicon');
    end;
    Add('');
    Add('[Run]');
    Add('Filename: "' + Exe + '"; Description: "{cm:LaunchProgram,' +
      AInfo.AppName.Replace('"', '""', [rfReplaceAll]).Replace(',', '%2c', [rfReplaceAll]) +
      '}"; Flags: nowait postinstall skipifsilent');
    if AInfo.CustomInclude <> '' then
    begin
      Add('');
      Add('#include ' + IssQuoted(AInfo.CustomInclude));
    end;
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

function FindIscc(const ALumiBin: string): string;
begin
  var Candidates: TArray<string> := [
    ExpandFileName(IncludeTrailingPathDelimiter(ALumiBin) + '..\tools\innosetup\ISCC.exe'),
    GetEnvironmentVariable('LUMI_ISCC'),
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Programs\Inno Setup 6\ISCC.exe',
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('ProgramFiles(x86)')) + 'Inno Setup 6\ISCC.exe',
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('ProgramFiles')) + 'Inno Setup 6\ISCC.exe'];
  for var Candidate in Candidates do
    if (Candidate <> '') and FileExists(Candidate) then
      Exit(Candidate);
  Result := '';
end;

function FindSignTool: string;
var
  Found: TSearchRec;
begin
  Result := GetEnvironmentVariable('LUMI_SIGNTOOL');
  if (Result <> '') and FileExists(Result) then
    Exit;
  Result := '';
  { Windows Kits\10\bin\<version>\x64: the newest version that has it }
  var Kits := IncludeTrailingPathDelimiter(GetEnvironmentVariable('ProgramFiles(x86)')) + 'Windows Kits\10\bin\';
  var Versions := TStringList.Create;
  try
    Versions.Sorted := True;
    if FindFirst(Kits + '10.*', faDirectory, Found) = 0 then
    try
      repeat
        if FileExists(Kits + Found.Name + '\x64\signtool.exe') then
          Versions.Add(Found.Name);
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
    if Versions.Count > 0 then
      Result := Kits + Versions[Versions.Count - 1] + '\x64\signtool.exe';
  finally
    Versions.Free;
  end;
end;

function IsccMessages(const AOutput, AScript: string): TArray<TIsccMessage>;
begin
  Result := nil;
  var Lines := TStringList.Create;
  try
    Lines.Text := AOutput;
    for var Raw in Lines do
    begin
      var Line := Trim(Raw);
      var Severity := '';
      if Line.StartsWith('Error on line ', True) then
        Severity := 'error'
      else if Line.StartsWith('Warning: ', True) then
        Severity := 'warning'
      else if Line.StartsWith('Error: ', True) then
        Severity := 'error'
      else
        Continue;
      var Message := Default(TIsccMessage);
      Message.Severity := Severity;
      Message.FileName := AScript;
      { Error on line 12 in C:\x\installer.iss: Unknown directive "Foo". }
      if Line.StartsWith('Error on line ', True) then
      begin
        var Rest := Copy(Line, Length('Error on line ') + 1, MaxInt);
        var Space := Pos(' ', Rest);
        Message.Line := StrToIntDef(Copy(Rest, 1, Space - 1), 0);
        Rest := Copy(Rest, Space + 1, MaxInt);
        if Rest.StartsWith('in ', True) then
        begin
          Rest := Copy(Rest, 4, MaxInt);
          { the file's name ends at ': ' (a drive's colon has no space after it) }
          var Colon := Pos(': ', Rest);
          if Colon > 0 then
          begin
            Message.FileName := Copy(Rest, 1, Colon - 1);
            Rest := Copy(Rest, Colon + 2, MaxInt);
          end;
        end
        else if Rest.StartsWith(': ') then
          Rest := Copy(Rest, 3, MaxInt);
        Message.Text := Rest;
      end
      else
        Message.Text := Copy(Line, Pos(': ', Line) + 2, MaxInt);
      Result := Result + [Message];
    end;
  finally
    Lines.Free;
  end;
end;

end.
