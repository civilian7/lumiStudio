unit LumiStyles;

{ The looks an application can take: style sheets shipped beside lumiStudio (data\styles, styles.json names them),
  put in the place of a project's app.css. Used by lumi style, lumi new --style and the IDE. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TAppStyle = record
    Id, Title, Description, FileName: string;
  end;

/// <summary>The shipped application styles, titles in ALanguage ('ko', 'en'). ABin: the platform's bin folder, with
/// its separator. Empty when there are none.</summary>
function AppStyles(const ABin, ALanguage: string): TArray<TAppStyle>;
/// <summary>The style called AId; raises with the ids there are when there is none.</summary>
function FindAppStyle(const ABin, ALanguage, AId: string): TAppStyle;
/// <summary>The project of AFolder takes AStyle: its app.css is replaced. The sheet that was there is kept as
/// app.css.bak when AKeepOld and it differs; a shipped one nobody changed does not take the place of an app.css.bak there
/// is, so that going through several looks leaves the project's own sheet. Returns the file written. Raises when the project has no app.css (it is
/// not a program with forms).</summary>
function ApplyAppStyle(const AFolder: string; const AStyle: TAppStyle; AKeepOld: Boolean): string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Json, LumiTemplates;
{$ENDREGION}

function StylesFolder(const ABin: string): string;
begin
  Result := ABin + 'data\styles';
  if not DirectoryExists(Result) then
    Result := ExpandFileName(ABin + '..\source\ide\data\styles');
end;

function AppStyles(const ABin, ALanguage: string): TArray<TAppStyle>;
begin
  Result := nil;
  var Folder := StylesFolder(ABin);
  var Index := TPath.Combine(Folder, 'styles.json');
  if not FileExists(Index) then
    Exit;
  { an array at the top: wrapped, as the reader takes an object }
  var Doc := autofree ParseJsonObject('{"styles":' + TFile.ReadAllText(Index, TEncoding.UTF8) + '}');
  if Doc = nil then
    Exit;
  var List := Doc.A['styles'];
  for var I := 0 to List.Count - 1 do
  begin
    var Item := List.O[I];
    var Style: TAppStyle;
    Style.Id := Item.S['id'];
    Style.Title := LocalText(Item, 'title', ALanguage);
    Style.Description := LocalText(Item, 'description', ALanguage);
    Style.FileName := TPath.Combine(Folder, Style.Id + '.css');
    if FileExists(Style.FileName) then
      Result := Result + [Style];
  end;
end;

function FindAppStyle(const ABin, ALanguage, AId: string): TAppStyle;
begin
  var Known := '';
  for var Style in AppStyles(ABin, ALanguage) do
  begin
    if SameText(Style.Id, AId) then
      Exit(Style);
    Known := Known + (if Known = '' then '' else ', ') + Style.Id;
  end;
  raise Exception.Create('no style ' + AId + ': ' + Known);
end;

{ ASheet is one of the shipped ones as it came, whatever its line breaks }
function IsShippedSheet(const AFolder, ASheet: string): Boolean;
begin
  for var FileName in TDirectory.GetFiles(AFolder, '*.css') do
    if TFile.ReadAllText(FileName, TEncoding.UTF8).Replace(#13#10, #10) = ASheet.Replace(#13#10, #10) then
      Exit(True);
  Result := False;
end;

function ApplyAppStyle(const AFolder: string; const AStyle: TAppStyle; AKeepOld: Boolean): string;
begin
  Result := TPath.Combine(AFolder, 'app.css');
  if not FileExists(Result) then
    raise Exception.Create('no app.css in ' + AFolder + ': a style is for a program with forms');
  var Sheet := TFile.ReadAllText(AStyle.FileName, TEncoding.UTF8);
  var Old := TFile.ReadAllText(Result, TEncoding.UTF8);
  if Old = Sheet then
    Exit;
  if AKeepOld and not (FileExists(Result + '.bak') and IsShippedSheet(ExtractFilePath(AStyle.FileName), Old)) then
    TFile.Copy(Result, Result + '.bak', True);
  TFile.WriteAllText(Result, Sheet, TEncoding.UTF8);
end;

end.
