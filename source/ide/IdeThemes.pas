unit IdeThemes;

{ The user's own themes of the IDE (Tools > Theme Editor): one JSON text file each in the settings folder's themes\:
  "name", "base" (light or dark) and "colors", an object of token: "#rrggbb" with only the colors that differ from it, so what changes in the base later carries through.
  A color not set follows the one the platform derives it from (Vcl.Themes: bg.card follows bg, menu.bg bg.secondary).
  A theme reaches the screen as a style sheet over data\ide.css (TIdeTheme.Css): the platform's variables and SC's
  tokens in one place, both control families the same. This unit knows files and colors, not the IDE's window
  (IdeThemeEditor does: the theme in use, the editor, the API). }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.UITypes, System.Generics.Collections, System.Json;
{$ENDREGION}

const
  LightThemeName = 'light';
  DarkThemeName = 'dark';
  { WCAG AA for text }
  EnoughContrast = 4.5;

type
  EIdeTheme = class(Exception);

  { a text on its background }
  TThemeContrast = record
    Text, Back: string;
    TextColor, BackColor: TColor;
    Ratio: Double;
    function Enough: Boolean;
  end;

  { the parts of the editor's list }
  TThemeGroup = record
    Id: string;
    Title: PResStringRec;
  end;

  TThemeColors = TDictionary<string, TColor>;

  TIdeTheme = class
  private
    FColors: TThemeColors;
    { colors of the file with names this version does not know: written back as they were }
    FUnknown: TStringList;
    function GetTokens: TArray<string>;
  public
    Name: string;
    Dark: Boolean;
    { Light and Dark themselves: no file, no colors of their own }
    Shipped: Boolean;
    { what was wrong in the file (or the colors set last): what is right is used }
    Problems: TArray<string>;
    constructor Create;
    destructor Destroy; override;
    { AText: a theme file's; EIdeTheme when it is no theme at all. AName '': the text's own name }
    class function FromJson(const AText, AName: string): TIdeTheme; static;
    function ToJson: string;
    function Clone: TIdeTheme;
    function BaseName: string;
    { the color the theme sets for AToken; False: it follows the base }
    function TryColor(const AToken: string; out AColor: TColor): Boolean;
    { set one: nothing is kept when it is what AToken has anyway }
    procedure SetColor(const AToken: string; AColor: TColor);
    procedure ResetColor(const AToken: string);
    { set several from text (JSON: token: color, '' or null resets); what is not understood goes to Problems }
    procedure SetColors(AColors: TJsonObject);
    { every token's color as shown; the caller frees it }
    function Effective: TThemeColors;
    { the style sheet ('' when it sets nothing); it applies in the theme's own scheme only }
    function Css: string;
    { the text and background pairs that matter }
    function Contrasts: TArray<TThemeContrast>;
    { the tokens set, sorted }
    property Tokens: TArray<string> read GetTokens;
  end;

  { the themes' folder }
  TThemeStore = class
  public
    Folder: string;
    function FileOf(const AName: string): string;
    { the user's themes, sorted }
    function Names: TArray<string>;
    function Exists(const AName: string): Boolean;
    { a shipped theme (light, dark) or a user's; EIdeTheme when it is missing or broken. The caller frees it }
    function Load(const AName: string): TIdeTheme;
    procedure Save(ATheme: TIdeTheme);
    procedure Delete(const AName: string);
    procedure Rename(const AName, ANewName: string);
  end;

function IsShippedTheme(const AName: string): Boolean;
{ 'Light', 'Dark' as the options name them, a user's theme by its name }
function ThemeTitle(const AName: string): string;
{ why AName cannot be a theme's name ('' it can) }
function ThemeNameProblem(const AName: string): string;
{ #rrggbb, rrggbb, #rgb or any opaque CSS color }
function TryThemeColor(const AText: string; out AColor: TColor): Boolean;
function ContrastRatio(AText, ABack: TColor): Double;
function ThemeGroups: TArray<TThemeGroup>;
{ the group (its Id) a token is listed in }
function ThemeGroupOf(const AToken: string): string;
function IsThemeToken(const AToken: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, System.Lang, Vcl.Color, Vcl.Styles, Vcl.Themes, IdeThemeStrings;
{$ENDREGION}

type
  TThemePair = record
    Text, Back: string;
  end;

  TTokenVariable = record
    Token, Variable: string;
  end;

const
  { the platform's variables, each by the token that stands for it: the tokens that share the variable (Vcl.Themes'
    SharedTokens) and the platform's own controls follow }
  Variables: array[0..8] of TTokenVariable = (
    (Token: 'accent'; Variable: '--accent'),
    (Token: 'text'; Variable: '--text'),
    (Token: 'text.disabled'; Variable: '--muted'),
    (Token: 'bg'; Variable: '--window'),
    (Token: 'bg.secondary'; Variable: '--face'),
    (Token: 'border'; Variable: '--border'),
    (Token: 'control.bg'; Variable: '--control'),
    (Token: 'button.hover'; Variable: '--control-hover'),
    (Token: 'button.pressed'; Variable: '--control-active'));

  { disabled text and placeholders are left out: WCAG asks nothing of them }
  Pairs: array[0..39] of TThemePair = (
    (Text: 'text'; Back: 'bg'),
    (Text: 'text'; Back: 'bg.secondary'),
    (Text: 'text'; Back: 'bg.tertiary'),
    (Text: 'text'; Back: 'bg.card'),
    (Text: 'text'; Back: 'caption.bg'),
    (Text: 'text.secondary'; Back: 'bg'),
    (Text: 'text.secondary'; Back: 'bg.secondary'),
    (Text: 'text.link'; Back: 'bg'),
    (Text: 'selection.text'; Back: 'selection'),
    (Text: 'control.text'; Back: 'control.bg'),
    (Text: 'button.fg'; Back: 'button.bg'),
    (Text: 'button.fg'; Back: 'button.hover'),
    (Text: 'text.inverse'; Back: 'button.primary'),
    (Text: 'input.fg'; Back: 'input.bg'),
    (Text: 'tab.active.fg'; Back: 'tab.active'),
    (Text: 'tab.inactive.fg'; Back: 'tab.inactive'),
    (Text: 'menu.item.fg'; Back: 'menu.bg'),
    (Text: 'menu.item.fg'; Back: 'menu.item.hover.bg'),
    (Text: 'statusbar.fg'; Back: 'statusbar.bg'),
    (Text: 'tooltip.fg'; Back: 'tooltip.bg'),
    (Text: 'inspector.name'; Back: 'inspector.bg'),
    (Text: 'inspector.value'; Back: 'inspector.bg'),
    (Text: 'inspector.subprop'; Back: 'inspector.bg'),
    (Text: 'inspector.header.fg'; Back: 'inspector.header.bg'),
    (Text: 'grid.cell.fg'; Back: 'grid.bg'),
    (Text: 'grid.header.fg'; Back: 'grid.header.bg'),
    (Text: 'nav.item.fg'; Back: 'nav.bg'),
    (Text: 'status.danger'; Back: 'bg'),
    (Text: 'status.warning'; Back: 'bg'),
    (Text: 'editor.fg'; Back: 'editor.bg'),
    (Text: 'editor.gutter.fg'; Back: 'editor.gutter.bg'),
    (Text: 'editor.selection.fg'; Back: 'editor.selection.bg'),
    (Text: 'syntax.keyword'; Back: 'editor.bg'),
    (Text: 'syntax.string'; Back: 'editor.bg'),
    (Text: 'syntax.number'; Back: 'editor.bg'),
    (Text: 'syntax.comment'; Back: 'editor.bg'),
    (Text: 'syntax.type'; Back: 'editor.bg'),
    (Text: 'syntax.function'; Back: 'editor.bg'),
    (Text: 'syntax.operator'; Back: 'editor.bg'),
    (Text: 'syntax.directive'; Back: 'editor.bg'));

function IsShippedTheme(const AName: string): Boolean;
begin
  Result := SameText(AName, LightThemeName) or SameText(AName, DarkThemeName);
end;

function ThemeTitle(const AName: string): string;
begin
  Result := if SameText(AName, DarkThemeName) then 'Dark' else if SameText(AName, LightThemeName) then 'Light' else AName;
end;

function ThemeNameProblem(const AName: string): string;
begin
  Result := '';
  if Trim(AName) = '' then
    Exit(SRes(@SThemeNameEmpty));
  if IsShippedTheme(AName) then
    Exit(SRes(@SThemeNameShipped, [ThemeTitle(AName)]));

  var Usable := (Length(AName) <= 80) and (AName = Trim(AName)) and not AName.EndsWith('.') and not AName.StartsWith('.');
  for var Letter in AName do
    Usable := Usable and (Letter >= ' ') and (Pos(Letter, '\/:*?"<>|') = 0);

  { Windows' devices are no files, whatever comes after the dot }
  var Stem := AName.Split(['.'])[0].ToUpper;
  for var Device in ['CON', 'PRN', 'AUX', 'NUL'] do
    Usable := Usable and (Stem <> Device);
  if (Length(Stem) = 4) and (Stem.StartsWith('COM') or Stem.StartsWith('LPT')) and (Pos(Stem[4], '123456789') > 0) then
    Usable := False;

  if not Usable then
    Result := SRes(@SThemeNameInvalid, [AName]);
end;

function TryThemeColor(const AText: string; out AColor: TColor): Boolean;
begin
  Result := False;
  var Text := Trim(AText);
  if Text = '' then
    Exit;

  { the digits alone, as they are often copied }
  var Digits := (Length(Text) = 6) or (Length(Text) = 3);
  for var Letter in Text do
    Digits := Digits and (Pos(UpCase(Letter), '0123456789ABCDEF') > 0);
  if Digits then
    Text := '#' + Text;

  try
    var Parsed := CssColor(Text);
    if Parsed.A < 1 then
      Exit;
    AColor := TColor(((Parsed.Rgb and $FF) shl 16) or (Parsed.Rgb and $FF00) or ((Parsed.Rgb shr 16) and $FF));
    Result := True;
  except
    on EConvertError do
      Result := False;
  end;
end;

function Luminance(AColor: TColor): Double;

  function Linear(AChannel: Cardinal): Double;
  begin
    var Share: Double := AChannel / 255;
    Result := if Share <= 0.04045 then Share / 12.92 else Power((Share + 0.055) / 1.055, 2.4);
  end;

begin
  var Rgb := Cardinal(AColor);
  Result := 0.2126 * Linear(Rgb and $FF) + 0.7152 * Linear((Rgb shr 8) and $FF) + 0.0722 * Linear((Rgb shr 16) and $FF);
end;

function ContrastRatio(AText, ABack: TColor): Double;
begin
  var First := Luminance(AText);
  var Second := Luminance(ABack);
  Result := (Max(First, Second) + 0.05) / (Min(First, Second) + 0.05);
end;

function TThemeContrast.Enough: Boolean;
begin
  Result := Ratio >= EnoughContrast;
end;

function ThemeGroups: TArray<TThemeGroup>;

  function Group(const AId: string; ATitle: PResStringRec): TThemeGroup;
  begin
    Result.Id := AId;
    Result.Title := ATitle;
  end;

begin
  Result := [Group('surface', @SThemeGroupSurface), Group('text', @SThemeGroupText), Group('border', @SThemeGroupBorder),
    Group('accent', @SThemeGroupAccent), Group('editor', @SThemeGroupEditor), Group('syntax', @SThemeGroupSyntax),
    Group('button', @SThemeGroupButton), Group('input', @SThemeGroupInput), Group('tab', @SThemeGroupTab),
    Group('menu', @SThemeGroupMenu), Group('inspector', @SThemeGroupInspector), Group('nav', @SThemeGroupNav),
    Group('grid', @SThemeGroupGrid), Group('diff', @SThemeGroupDiff), Group('other', @SThemeGroupOther)];
end;

function ThemeGroupOf(const AToken: string): string;
begin
  var First := AToken.Split(['.'])[0];
  Result := case First of
    'bg', 'panel', 'selection', 'caption', 'canvas', 'dock': 'surface';
    'text': 'text';
    'border', 'splitter', 'focus', 'window', 'shadow': 'border';
    'accent', 'status', 'required': 'accent';
    'editor': 'editor';
    'syntax': 'syntax';
    'button', 'control', 'toggle': 'button';
    'input': 'input';
    'tab': 'tab';
    'menu', 'statusbar', 'tooltip': 'menu';
    'inspector': 'inspector';
    'nav', 'scrollbar': 'nav';
    'grid': 'grid';
    'diff': 'diff';
  else
    'other';
end;

function IsThemeToken(const AToken: string): Boolean;
begin
  Result := False;
  for var Known in ThemeColorTokenNames do
    if Known = AToken then
      Exit(True);
end;

{ TIdeTheme }

constructor TIdeTheme.Create;
begin
  inherited Create;
  FColors := TThemeColors.Create;
  FUnknown := TStringList.Create;
end;

destructor TIdeTheme.Destroy;
begin
  FColors.Free;
  FUnknown.Free;
  inherited;
end;

class function TIdeTheme.FromJson(const AText, AName: string): TIdeTheme;
begin
  var Parsed: TJsonBaseObject := nil;
  try
    Parsed := TJsonBaseObject.Parse(AText);
  except
    on E: Exception do
      raise EIdeTheme.Create(E.Message);
  end;

  Result := TIdeTheme.Create;
  try
    try
      if not (Parsed is TJsonObject) then
        raise EIdeTheme.Create(SRes(@SThemeNotTheme, [AName]));
      var Doc := TJsonObject(Parsed);
      if not Doc.Contains('base') and not Doc.Contains('colors') then
        raise EIdeTheme.Create(SRes(@SThemeNotTheme, [AName]));

      Result.Name := if AName <> '' then AName else if Doc.Types['name'] = jdtString then Trim(Doc.S['name']) else '';
      var Base := if Doc.Types['base'] = jdtString then Trim(Doc.S['base']) else '';
      Result.Dark := SameText(Base, DarkThemeName);
      if not IsShippedTheme(Base) then
        Result.Problems := Result.Problems + [SRes(@SThemeBadBase, [Base])];

      for var Index := 0 to Doc.Count - 1 do
      begin
        var Key := Doc.Names[Index];
        if (Key <> 'name') and (Key <> 'base') and (Key <> 'colors') then
          Result.Problems := Result.Problems + [SRes(@SThemeUnknownKey, [Key])];
      end;

      if Doc.Types['colors'] <> jdtObject then
      begin
        if Doc.Contains('colors') then
          Result.Problems := Result.Problems + [SRes(@SThemeBadColors)];
        Exit;
      end;

      var Colors := Doc.O['colors'];
      for var Index := 0 to Colors.Count - 1 do
      begin
        var Token := Colors.Names[Index];
        var Text := if Colors.Types[Token] = jdtString then Colors.S[Token] else '';
        var Color: TColor;
        if not IsThemeToken(Token) then
        begin
          Result.Problems := Result.Problems + [SRes(@SThemeUnknownColor, [Token])];
          Result.FUnknown.Values[Token] := Text;
        end
        else if not TryThemeColor(Text, Color) then
          Result.Problems := Result.Problems + [SRes(@SThemeBadColor, [Token, Text])]
        else
          Result.FColors.AddOrSetValue(Token, Color);
      end;
    finally
      Parsed.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TIdeTheme.ToJson: string;
begin
  var Doc := TJsonObject.Create;
  try
    Doc.S['name'] := Name;
    Doc.S['base'] := BaseName;
    var Colors := Doc.O['colors'];
    for var Token in Tokens do
      Colors.S[Token] := TColorToWebHex(FColors[Token]).ToLower;
    for var Index := 0 to FUnknown.Count - 1 do
      Colors.S[FUnknown.Names[Index]] := FUnknown.ValueFromIndex[Index];
    Result := Doc.ToJSON(False);
  finally
    Doc.Free;
  end;
end;

function TIdeTheme.Clone: TIdeTheme;
begin
  Result := TIdeTheme.Create;
  Result.Name := Name;
  Result.Dark := Dark;
  Result.Shipped := Shipped;
  Result.Problems := Copy(Problems);
  Result.FUnknown.Assign(FUnknown);
  for var Token in Tokens do
    Result.FColors.Add(Token, FColors[Token]);
end;

function TIdeTheme.BaseName: string;
begin
  Result := if Dark then DarkThemeName else LightThemeName;
end;

function TIdeTheme.GetTokens: TArray<string>;
begin
  Result := FColors.Keys.ToArray;
  TArray.Sort<string>(Result);
end;

function TIdeTheme.TryColor(const AToken: string; out AColor: TColor): Boolean;
begin
  Result := FColors.TryGetValue(AToken, AColor);
end;

procedure TIdeTheme.SetColor(const AToken: string; AColor: TColor);
begin
  if Shipped then
    raise EIdeTheme.Create(SRes(@SThemeShippedFixed, [ThemeTitle(Name)]));
  if not IsThemeToken(AToken) then
    raise EIdeTheme.Create(SRes(@SThemeUnknownColor, [AToken]));

  { what it is without a value of its own }
  FColors.Remove(AToken);
  var Shown := Effective;
  try
    if Shown[AToken] <> AColor then
      FColors.AddOrSetValue(AToken, AColor);
  finally
    Shown.Free;
  end;
end;

procedure TIdeTheme.ResetColor(const AToken: string);
begin
  if Shipped then
    raise EIdeTheme.Create(SRes(@SThemeShippedFixed, [ThemeTitle(Name)]));
  FColors.Remove(AToken);
end;

procedure TIdeTheme.SetColors(AColors: TJsonObject);
begin
  if Shipped then
    raise EIdeTheme.Create(SRes(@SThemeShippedFixed, [ThemeTitle(Name)]));

  { all of them first, then each looked at: a color can differ from the base because of another of the same call }
  Problems := nil;
  var Changed: TArray<string> := nil;
  for var Index := 0 to AColors.Count - 1 do
  begin
    var Token := AColors.Names[Index];
    var Text := if AColors.Types[Token] = jdtString then Trim(AColors.S[Token]) else '';
    var Emptied := (AColors.Types[Token] = jdtString) and (Text = '') or (AColors.Types[Token] = jdtObject) and
      (AColors.Values[Token].ObjectValue = nil);
    var Color: TColor;
    if not IsThemeToken(Token) then
      Problems := Problems + [SRes(@SThemeUnknownColor, [Token])]
    else if Emptied then
      FColors.Remove(Token)
    else if TryThemeColor(Text, Color) then
    begin
      FColors.AddOrSetValue(Token, Color);
      Changed := Changed + [Token];
    end
    else
      Problems := Problems + [SRes(@SThemeBadColor, [Token, Text])];
  end;

  for var Token in Changed do
    SetColor(Token, FColors[Token]);
end;

function TIdeTheme.Effective: TThemeColors;
begin
  Result := ThemeColorsOf(Dark, [Css]);
end;

function TIdeTheme.Css: string;
begin
  Result := '';
  if FColors.Count = 0 then
    Exit;

  for var Entry in Variables do
  begin
    var Color: TColor;
    if FColors.TryGetValue(Entry.Token, Color) then
      Result := Result + '    ' + Entry.Variable + ': ' + TColorToWebHex(Color) + ';'#10;
  end;
  for var Token in Tokens do
    Result := Result + '    --sc-' + Token.Replace('.', '-') + ': ' + TColorToWebHex(FColors[Token]) + ';'#10;

  Result := '@media (prefers-color-scheme: ' + BaseName + ') {'#10'  :root {'#10 + Result + '  }'#10'}'#10;
end;

function TIdeTheme.Contrasts: TArray<TThemeContrast>;
begin
  Result := nil;
  var Shown := Effective;
  try
    for var Pair in Pairs do
    begin
      var Item: TThemeContrast;
      Item.Text := Pair.Text;
      Item.Back := Pair.Back;
      Item.TextColor := Shown[Pair.Text];
      Item.BackColor := Shown[Pair.Back];
      Item.Ratio := ContrastRatio(Item.TextColor, Item.BackColor);
      Result := Result + [Item];
    end;
  finally
    Shown.Free;
  end;
end;

{ TThemeStore }

function TThemeStore.FileOf(const AName: string): string;
begin
  var Problem := ThemeNameProblem(AName);
  if Problem <> '' then
    raise EIdeTheme.Create(Problem);
  Result := TPath.Combine(Folder, AName + '.json');
end;

function TThemeStore.Names: TArray<string>;
begin
  Result := nil;
  if not DirectoryExists(Folder) then
    Exit;
  for var FileName in TDirectory.GetFiles(Folder, '*.json') do
  begin
    var Name := TPath.GetFileNameWithoutExtension(FileName);
    if ThemeNameProblem(Name) = '' then
      Result := Result + [Name];
  end;
  TArray.Sort<string>(Result);
end;

function TThemeStore.Exists(const AName: string): Boolean;
begin
  Result := IsShippedTheme(AName) or (ThemeNameProblem(AName) = '') and FileExists(FileOf(AName));
end;

function TThemeStore.Load(const AName: string): TIdeTheme;
begin
  if IsShippedTheme(AName) then
  begin
    Result := TIdeTheme.Create;
    Result.Name := AName.ToLower;
    Result.Dark := SameText(AName, DarkThemeName);
    Result.Shipped := True;
    Exit;
  end;

  var FileName := FileOf(AName);
  if not FileExists(FileName) then
    raise EIdeTheme.Create(SRes(@SThemeMissing) + ': ' + FileName);
  var Text := '';
  try
    Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
  except
    on E: Exception do
      raise EIdeTheme.Create(E.Message);
  end;
  Result := TIdeTheme.FromJson(Text, AName);
end;

procedure TThemeStore.Save(ATheme: TIdeTheme);
begin
  var FileName := FileOf(ATheme.Name);
  ForceDirectories(Folder);
  TFile.WriteAllText(FileName, ATheme.ToJson, TEncoding.UTF8);
end;

procedure TThemeStore.Delete(const AName: string);
begin
  var FileName := FileOf(AName);
  if not FileExists(FileName) then
    raise EIdeTheme.Create(SRes(@SThemeMissing) + ': ' + FileName);
  TFile.Delete(FileName);
end;

procedure TThemeStore.Rename(const AName, ANewName: string);
begin
  if Exists(ANewName) and not SameText(AName, ANewName) then
    raise EIdeTheme.Create(SRes(@SThemeNameUsed, [ANewName]));
  var Target := FileOf(ANewName);

  var Theme := Load(AName);
  try
    TFile.Move(FileOf(AName), Target);
    Theme.Name := ANewName;
    Save(Theme);
  finally
    Theme.Free;
  end;
end;

end.
