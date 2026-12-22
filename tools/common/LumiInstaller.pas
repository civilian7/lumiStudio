unit LumiInstaller;

{ The installer of a program: the Inno Setup script lumi package makes from the project (docs\design\
  project-lifecycle.md 10), the tools it runs (ISCC, signtool) and the lines of their output it reports. The IDE uses
  it too (the script as it will be compiled, the check's errors). }

interface

{$REGION 'uses'}
uses
  SysUtils, Classes, System.Json;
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
// ISCC's defines, so an ejected script keeps working
function InstallerScript(const AInfo: TInstallerInfo; AEjected: Boolean): string;

{ ISCC.exe, Inno Setup 7's: LUMI_ISCC, else beside lumi (..\tools\innosetup, what lumiStudio's installer carries), else
  an installed one; '' none }
function FindIscc(const ALumiBin: string): string;

{ signtool.exe: LUMI_SIGNTOOL, else the newest Windows SDK's (x64); '' none }
function FindSignTool: string;

{ ISCC's errors and warnings in its output, one JSON object on a line (--messages-jsonl) }
type
  TIsccMessage = record
    FileName: string;
    { 0 not known }
    Line, Column: Integer;
    Severity, Text: string;
  end;
function IsccMessages(const AOutput, AScript, AProjectDir: string): TArray<TIsccMessage>;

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
    { Setup itself too: a 64-bit program }
    Add('SetupArchitecture=x64');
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
    GetEnvironmentVariable('LUMI_ISCC'),
    ExpandFileName(IncludeTrailingPathDelimiter(ALumiBin) + '..\tools\innosetup\ISCC.exe'),
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Programs\Inno Setup 7\ISCC.exe',
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('ProgramFiles(x86)')) + 'Inno Setup 7\ISCC.exe',
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('ProgramFiles')) + 'Inno Setup 7\ISCC.exe'];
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

{ 'Column 11:' and a line's end before a message of the preprocessor or of [Code]: the column, taken off AText }
function TakeColumn(var AText: string): Integer;
begin
  Result := 0;
  if not AText.StartsWith('Column ') then
    Exit;
  var Colon := Pos(':', AText);
  Result := StrToIntDef(Copy(AText, Length('Column ') + 1, Colon - Length('Column ') - 1), 0);
  if Result > 0 then
    AText := Copy(AText, Colon + 1, MaxInt);
end;

{ the preprocessor's warnings say their place in the text: '   Line 8: Warning: look here', and of an included file,
  its name without a folder, 'Line 8 of custom.iss: ...' }
procedure TakeWarningPlace(var AMessage: TIsccMessage; const AProjectDir: string);
begin
  var Text := Trim(AMessage.Text);
  var Mark := Pos(': Warning: ', Text);
  if Text.StartsWith('Line ') and (Mark > 0) then
  begin
    var Place := Copy(Text, Length('Line ') + 1, Mark - Length('Line ') - 1);
    var Included := '';
    if Pos(' of ', Place) > 0 then
    begin
      Included := Copy(Place, Pos(' of ', Place) + Length(' of '), MaxInt);
      Place := Copy(Place, 1, Pos(' of ', Place) - 1);
    end;
    if Included <> '' then
      for var Folder in [ExtractFilePath(AMessage.FileName), IncludeTrailingPathDelimiter(AProjectDir)] do
        if FileExists(Folder + Included) then
        begin
          AMessage.FileName := Folder + Included;
          Included := '';
          Break;
        end;
    { a file that is not found keeps its name in the text }
    if Included = '' then
    begin
      AMessage.Line := StrToIntDef(Place, 0);
      Text := Copy(Text, Mark + 2, MaxInt);
    end;
  end;
  if Text.StartsWith('Warning: ') then
    Text := Copy(Text, Length('Warning: ') + 1, MaxInt);
  AMessage.Text := Text;
end;

function IsccMessages(const AOutput, AScript, AProjectDir: string): TArray<TIsccMessage>;
begin
  Result := nil;
  var Lines := autofree TStringList.Create;
  Lines.Text := AOutput;
  for var Line in Lines do
  begin
    if not Line.StartsWith('{"') then
      Continue;
    var Item: TJsonObject := nil;
    try
      Item := ParseJsonObject(Line);
    except
      { a program the script starts wrote it }
      on E: Exception do
        Continue;
    end;
    if Item = nil then
      Continue;
    try
      var Message := Default(TIsccMessage);
      Message.Severity := Item.S['severity'];
      Message.Text := Item.S['message'];
      { the last one, after the error that says why }
      if (Message.Text = 'Compile aborted.') and (Length(Result) > 0) then
        Continue;
      Message.FileName := Item.S['filename'];
      if Message.FileName.StartsWith('\\?\') then
        Message.FileName := Copy(Message.FileName, 5, MaxInt);
      if Message.FileName = '' then
        Message.FileName := AScript;
      Message.Line := Item.I['line'];
      Message.Column := TakeColumn(Message.Text);
      if Message.Severity = 'warning' then
        TakeWarningPlace(Message, AProjectDir);
      { lumiStudio's Inno Setup has no files for a 32-bit installer }
      if (Pos('Setup.e32', Message.Text) > 0) or (Pos('SetupLdr.e32', Message.Text) > 0) then
        Message.Text := 'only 64-bit installers are made: [Setup] needs SetupArchitecture=x64';
      Message.Text := Trim(Message.Text.Replace(#13, '').Replace(#10#10, #10).Replace(#10, ' '));
      Result := Result + [Message];
    finally
      Item.Free;
    end;
  end;
end;

end.
