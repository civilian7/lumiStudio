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

{$REGION 'uses'}
uses
  LumiData, LumiTemplates;
{$ENDREGION}

function IssQuoted(const AValue: string): string;
begin
  Result := '"' + AValue.Replace('"', '""', [rfReplaceAll]) + '"';
end;

// a value Inno reads up to the line's end: braces are its constants ({app}), so a literal one is doubled
function IssText(const AValue: string): string;
begin
  Result := AValue.Replace('{', '{{', [rfReplaceAll]);
end;

{ AText with each $(name) that AValues ("name=value") has replaced, once: a value with $( in it stays as it is }
function Filled(const AText: string; AValues: TStrings): string;
begin
  Result := '';
  var At := 1;
  while True do
  begin
    var Start := Pos('$(', AText, At);
    var Stop := if Start > 0 then Pos(')', AText, Start) else 0;
    if Stop = 0 then
      Break;
    var Index := AValues.IndexOfName(Copy(AText, Start + 2, Stop - Start - 2));
    if Index < 0 then
    begin
      Result := Result + Copy(AText, At, Start + 2 - At);
      At := Start + 2;
    end
    else
    begin
      Result := Result + Copy(AText, At, Start - At) + AValues.ValueFromIndex[Index];
      At := Stop + 1;
    end;
  end;
  Result := Result + Copy(AText, At, MaxInt);
end;

{ The script's template: the user's own (%LOCALAPPDATA%\Lumi\lumiStudio\installer.iss), else
  data\installer\installer.iss }
function ScriptTemplate: string;
begin
  Result := ExtractFilePath(UserTemplatesFolder) + 'installer.iss';
  if not FileExists(Result) then
    Result := LumiDataFile('installer\installer.iss');
  if Result = '' then
    raise Exception.Create('no installer script template: data\installer\installer.iss beside the program');
end;

function InstallerScript(const AInfo: TInstallerInfo; AEjected: Boolean): string;
begin
  var Shortcut := AInfo.AppName.Replace('"', '""', [rfReplaceAll]);
  var Korean := False;
  var English := False;
  for var Language in AInfo.Languages do
  begin
    Korean := Korean or SameText(Language, 'ko');
    English := English or SameText(Language, 'en');
  end;

  { a value that is there also turns its ";? name" lines on }
  var Values := autofree TStringList.Create;
  var Conditions := autofree TStringList.Create;
  var Value := procedure(const AName, AValue: string)
    begin
      if AValue = '' then
        Exit;
      Values.Add(AName + '=' + AValue);
      Conditions.Add(AName);
    end;
  var Condition := procedure(const AName: string; AHolds: Boolean)
    begin
      if AHolds then
        Conditions.Add(AName);
    end;
  Value('id', IssText(AInfo.AppId));
  Value('app', IssText(AInfo.AppName));
  Value('publisher', IssText(AInfo.Publisher));
  Value('url', IssText(AInfo.Url));
  Value('exe', AInfo.ExeName);
  Value('output', IssText(AInfo.OutputBase));
  Value('icon', AInfo.IconFile);
  Value('shortcut', Shortcut);
  Value('launch', Shortcut.Replace(',', '%2c', [rfReplaceAll]));
  Value('custom', if AInfo.CustomInclude <> '' then IssQuoted(AInfo.CustomInclude) else '');
  Condition('ejected', AEjected);
  Condition('perMachine', AInfo.PerMachine);
  Condition('korean', Korean);
  Condition('english', English);
  Condition('desktopIcon', AInfo.DesktopIcon);
  Condition('startMenu', AInfo.StartMenu);
  Condition('icons', AInfo.StartMenu or AInfo.DesktopIcon);

  var Source := autofree TStringList.Create;
  Source.LoadFromFile(ScriptTemplate, TEncoding.UTF8);
  var Lines := autofree TStringList.Create;
  var Skipping := False;
  { the template's own first lines say how it is written: up to its first ";? " }
  var Started := False;
  for var Line in Source do
    if Line.StartsWith(';? ') then
    begin
      Started := True;
      var Name := Trim(Copy(Line, 4, MaxInt));
      if Name = 'end' then
        Skipping := False
      else if Name.StartsWith('not ') then
        Skipping := Conditions.IndexOf(Trim(Copy(Name, 5, MaxInt))) >= 0
      else
        Skipping := Conditions.IndexOf(Name) < 0;
    end
    else if Started and not Skipping then
      Lines.Add(Filled(Line, Values));
  Result := Lines.Text;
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
