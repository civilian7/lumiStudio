unit IdeDelphiSettings;

{ Tools > Import Delphi Settings: what of an installed Delphi's settings lumiStudio has too, read from its newest
  key under HKEY_CURRENT_USER\Software\Embarcadero\BDS (Delphi 13: 37.0) - the editor's font, its size and the
  Pascal tab width, the form designer's grid, guidelines and non-visual components, the theme and its font, the
  user's own Tools menu items (not Delphi's own, @(IDE, ...)), the projects closed last }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes;
{$ENDREGION}

type
  { a Tools menu item of Delphi's (Transfer) }
  TDelphiTool = record
    Title, Path, Folder, Params: string;
  end;

  { where the values come from (keys below HKEY_CURRENT_USER, '\' between their parts): the registry, or a test's
    lines }
  TDelphiValues = class
  public
    { a value as text (a number's digits); '' none }
    function Value(const AKey, AName: string): string; virtual; abstract;
    function SubKeys(const AKey: string): TArray<string>; virtual; abstract;
    function ValueNames(const AKey: string): TArray<string>; virtual; abstract;
  end;

  TRegistryValues = class(TDelphiValues)
  public
    function Value(const AKey, AName: string): string; override;
    function SubKeys(const AKey: string): TArray<string>; override;
    function ValueNames(const AKey: string): TArray<string>; override;
  end;

  { lines "key|name=value" (a test's); a key's subkeys: the keys one part longer }
  TListValues = class(TDelphiValues)
  private
    FLines: TStringList;
  public
    constructor Create(const ALines: array of string);
    destructor Destroy; override;
    function Value(const AKey, AName: string): string; override;
    function SubKeys(const AKey: string): TArray<string>; override;
    function ValueNames(const AKey: string): TArray<string>; override;
  end;

  { what was found: Version '' - no Delphi; a text '' or a number 0 - not set there }
  TDelphiSettings = record
    Version: string;
    EditorFont: string;
    EditorFontSize, TabWidth: Integer;
    GridSize: Integer;
    { 'True', 'False', '' }
    ShowGrid, Guidelines, ShowNonVisual: string;
    { 'dark', 'light', '' }
    Theme: string;
    UIFont: string;
    UIFontSize: Integer;
    Tools: TArray<TDelphiTool>;
    { the .dproj files closed last, the latest first }
    Projects: TArray<string>;
  end;

const
  DelphiRoot = 'Software\Embarcadero\BDS';

function ReadDelphiSettings(AValues: TDelphiValues): TDelphiSettings;

implementation

{$REGION 'uses'}
uses
  Win32.System.Registry;
{$ENDREGION}

{ ---- the registry ---- }

function OpenKey(const AKey: string; out AHandle: HKEY): Boolean;
begin
  Result := RegOpenKeyExW(HKEY_CURRENT_USER, PWideChar(UnicodeString(AKey)), 0, KEY_READ, AHandle) = 0;
end;

function TRegistryValues.Value(const AKey, AName: string): string;
begin
  Result := '';
  var Handle: HKEY;
  if not OpenKey(AKey, Handle) then
    Exit;
  try
    var Kind: REG_VALUE_TYPE := REG_VALUE_TYPE(0);
    var Size: Cardinal := 0;
    var Name := UnicodeString(AName);
    if (RegQueryValueExW(Handle, PWideChar(Name), nil, @Kind, nil, @Size) <> 0) or (Size = 0) then
      Exit;
    var Data: TBytes;
    SetLength(Data, Size + 2);
    if RegQueryValueExW(Handle, PWideChar(Name), nil, @Kind, @Data[0], @Size) <> 0 then
      Exit;
    if Kind = REG_DWORD then
      Result := IntToStr(PCardinal(@Data[0])^)
    else if Kind = REG_SZ then
    begin
      var Text: UnicodeString;
      SetLength(Text, Size div 2);
      Move(Data[0], Text[1], (Size div 2) * 2);
      Result := string(Text).TrimRight([#0]);
    end;
  finally
    RegCloseKey(Handle);
  end;
end;

function TRegistryValues.SubKeys(const AKey: string): TArray<string>;
begin
  Result := nil;
  var Handle: HKEY;
  if not OpenKey(AKey, Handle) then
    Exit;
  try
    var Index: Cardinal := 0;
    while True do
    begin
      var Name: array[0..255] of WideChar;
      var Length_: Cardinal := Length(Name);
      if RegEnumKeyExW(Handle, Index, @Name[0], @Length_, nil, nil) <> 0 then
        Break;
      Result := Result + [string(UnicodeString(Copy(Name, 0, Length_)))];
      Inc(Index);
    end;
  finally
    RegCloseKey(Handle);
  end;
end;

function TRegistryValues.ValueNames(const AKey: string): TArray<string>;
begin
  Result := nil;
  var Handle: HKEY;
  if not OpenKey(AKey, Handle) then
    Exit;
  try
    var Index: Cardinal := 0;
    while True do
    begin
      var Name: array[0..16383] of WideChar;
      var Length_: Cardinal := Length(Name);
      if RegEnumValueW(Handle, Index, @Name[0], @Length_) <> 0 then
        Break;
      Result := Result + [string(UnicodeString(Copy(Name, 0, Length_)))];
      Inc(Index);
    end;
  finally
    RegCloseKey(Handle);
  end;
end;

{ ---- a test's lines ---- }

constructor TListValues.Create(const ALines: array of string);
begin
  inherited Create;
  FLines := TStringList.Create;
  for var Line in ALines do
    FLines.Add(Line);
end;

destructor TListValues.Destroy;
begin
  FLines.Free;
  inherited Destroy;
end;

function TListValues.Value(const AKey, AName: string): string;
begin
  Result := '';
  var Wanted := LowerCase(AKey + '|' + AName + '=');
  for var Line in FLines do
    if LowerCase(Copy(Line, 1, Length(Wanted))) = Wanted then
      Exit(Copy(Line, Length(Wanted) + 1, MaxInt));
end;

function TListValues.SubKeys(const AKey: string): TArray<string>;
begin
  Result := nil;
  var Prefix := LowerCase(AKey + '\');
  for var Line in FLines do
  begin
    var Key := Copy(Line, 1, Pos('|', Line) - 1);
    if LowerCase(Copy(Key, 1, Length(Prefix))) <> Prefix then
      Continue;
    var Rest := Copy(Key, Length(Prefix) + 1, MaxInt);
    if Pos('\', Rest) > 0 then
      Rest := Copy(Rest, 1, Pos('\', Rest) - 1);
    var Known := False;
    for var Have in Result do
      Known := Known or SameText(Have, Rest);
    if (Rest <> '') and not Known then
      Result := Result + [Rest];
  end;
end;

function TListValues.ValueNames(const AKey: string): TArray<string>;
begin
  Result := nil;
  var Prefix := LowerCase(AKey + '|');
  for var Line in FLines do
    if LowerCase(Copy(Line, 1, Length(Prefix))) = Prefix then
      Result := Result + [Copy(Line, Length(Prefix) + 1, Pos('=', Line) - Length(Prefix) - 1)];
end;

{ ---- the settings ---- }

{ 'True' / 'False' from Delphi's True, False, 1, 0; '' not set }
function Flag(const AText: string): string;
begin
  if SameText(AText, 'True') or (AText = '1') then
    Result := 'True'
  else if SameText(AText, 'False') or (AText = '0') then
    Result := 'False'
  else
    Result := '';
end;

{ the first number in a text ("2", "3 5"); 0 none }
function FirstNumber(const AText: string): Integer;
begin
  Result := 0;
  var Parts := Trim(AText).Split([' ', ',']);
  if Length(Parts) > 0 then
    Result := StrToIntDef(Parts[0], 0);
end;

{ Closed Projects' "TProjectModule,'C:\Path\Project.dproj',..." - the quoted path }
function QuotedPath(const AText: string): string;
begin
  Result := '';
  var First := Pos('''', AText);
  if First = 0 then
    Exit;
  var Rest := Copy(AText, First + 1, MaxInt);
  var Last := Pos('''', Rest);
  if Last > 0 then
    Result := Copy(Rest, 1, Last - 1);
end;

function ReadDelphiSettings(AValues: TDelphiValues): TDelphiSettings;
begin
  Result := Default(TDelphiSettings);
  { the newest version (37.0 over 23.0) }
  var Newest := -1.0;
  var Invariant := TFormatSettings.Invariant;
  for var Version in AValues.SubKeys(DelphiRoot) do
  begin
    var Number: Double;
    if TryStrToFloat(Version, Number, Invariant) and (Number > Newest) then
    begin
      Newest := Number;
      Result.Version := Version;
    end;
  end;
  if Result.Version = '' then
    Exit;
  var Base := DelphiRoot + '\' + Result.Version + '\';
  Result.EditorFont := AValues.Value(Base + 'Editor\Options', 'Editor Font');
  Result.EditorFontSize := StrToIntDef(AValues.Value(Base + 'Editor\Options', 'Font Size'), 0);
  Result.TabWidth := FirstNumber(AValues.Value(Base + 'Editor\Source Options\Borland.EditOptions.Pascal', 'Tab Stops'));
  Result.GridSize := StrToIntDef(AValues.Value(Base + 'Form Design', 'Grid Size X'), 0);
  Result.ShowGrid := Flag(AValues.Value(Base + 'Form Design', 'Display Grid'));
  Result.Guidelines := Flag(AValues.Value(Base + 'Form Design', 'Use Designer Guidelines'));
  Result.ShowNonVisual := Flag(AValues.Value(Base + 'Form Design', 'Show NonVisual Components'));
  var Theme := AValues.Value(Base + 'Theme', 'Theme');
  if Theme <> '' then
    Result.Theme := if Theme.ToLower.Contains('dark') then 'dark' else 'light';
  Result.UIFont := AValues.Value(Base + 'Theme', 'FontName');
  Result.UIFontSize := StrToIntDef(AValues.Value(Base + 'Theme', 'FontSize'), 0);
  { the user's own tools: Delphi's own are named by its resources, @(IDE, ...) }
  for var ToolKey in AValues.SubKeys(Base + 'Transfer') do
  begin
    var Tool := Default(TDelphiTool);
    Tool.Title := AValues.Value(Base + 'Transfer\' + ToolKey, 'Title');
    Tool.Path := AValues.Value(Base + 'Transfer\' + ToolKey, 'Path');
    Tool.Folder := AValues.Value(Base + 'Transfer\' + ToolKey, 'WorkingDir');
    Tool.Params := AValues.Value(Base + 'Transfer\' + ToolKey, 'Params');
    if (Tool.Title <> '') and (Tool.Path <> '') and not Tool.Title.StartsWith('@(') and not ToolKey.StartsWith('@(') then
      Result.Tools := Result.Tools + [Tool];
  end;
  { the projects closed last: File_0, File_1, ... }
  for var Index := 0 to 99 do
  begin
    var Entry := AValues.Value(Base + 'Closed Projects', 'File_' + IntToStr(Index));
    if Entry = '' then
      Break;
    var Path := QuotedPath(Entry);
    if Path <> '' then
      Result.Projects := Result.Projects + [Path];
  end;
end;

end.
