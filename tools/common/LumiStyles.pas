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
/// <summary>The project of AFolder takes AStyle: its app.css is replaced. Returns the file written. Raises when the
/// project has no app.css (it is not a program with forms).</summary>
/// <param name="AKeepOld">A sheet somebody wrote, one that is none of the shipped styles, is kept as app.css.bak. One that
/// was kept there before is not lost either: it is renamed to app.css.bak1, or the next number that is free.</param>
/// <param name="AKept">app.css.bak when the sheet that was there has been kept in it, else ''.</param>
function ApplyAppStyle(const AFolder: string; const AStyle: TAppStyle; AKeepOld: Boolean; out AKept: string): string;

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

{ whether AFileName has the text of one of the styles in AStyles, a folder; its line breaks may be others (Git's) }
function IsShippedSheet(const AFileName, AStyles: string): Boolean;
begin
  Result := False;
  var Text := TFile.ReadAllText(AFileName, TEncoding.UTF8).Replace(#13#10, #10);
  for var Sheet in TDirectory.GetFiles(AStyles, '*.css') do
    if TFile.ReadAllText(Sheet, TEncoding.UTF8).Replace(#13#10, #10) = Text then
      Exit(True);
end;

function ApplyAppStyle(const AFolder: string; const AStyle: TAppStyle; AKeepOld: Boolean; out AKept: string): string;
begin
  AKept := '';
  Result := TPath.Combine(AFolder, 'app.css');
  if not FileExists(Result) then
    raise Exception.Create('no app.css in ' + AFolder + ': a style is for a program with forms');
  var Sheet := TFile.ReadAllText(AStyle.FileName, TEncoding.UTF8);
  var Old := TFile.ReadAllText(Result, TEncoding.UTF8);
  if Old = Sheet then
    Exit;
  var Styles := ExtractFileDir(AStyle.FileName);
  if AKeepOld and not IsShippedSheet(Result, Styles) then
  begin
    AKept := Result + '.bak';
    if FileExists(AKept) and not IsShippedSheet(AKept, Styles) and (TFile.ReadAllText(AKept, TEncoding.UTF8) <> Old) then
    begin
      var Number := 1;
      while FileExists(AKept + IntToStr(Number)) do
        Inc(Number);
      TFile.Move(AKept, AKept + IntToStr(Number));
    end;
    TFile.Copy(Result, AKept, True);
  end;
  TFile.WriteAllText(Result, Sheet, TEncoding.UTF8);
end;

end.
