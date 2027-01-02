unit LumiTemplates;

{ Project templates, for lumi new and the IDE's File > New alike: a folder with a template.json, read and copied into
  a new project's folder with its placeholders replaced.

  A template is data\projects\<id> beside the platform's programs, then the user's own in the settings folder's
  projects\ (one of the same id takes the shipped one's place; data\projects\README.md shows one):
    "title", "description"  text, or one per language (an object of "ko", "en")
    "icon"                  the list's icon (an IDE icon name)
    "order"                 its place in the list
    "generator"             the program's code for the sources: vclApp, consoleApp, library, activeX, package,
                            testProject; none: the files only (a .lumiproj among them, or one made with the main file
                            "main")
    "main"                  without a generator: the program's file (its name may use the placeholders)
    "folders"               the folders made in the project's
    "files"                 an object of "target": "source" - a file copied from the template's folder ("../common/x"
                            too), the placeholders replaced in its name and text
    "texts"                 the template's own placeholders, each a text or one per language
  The placeholders: $(Name) $(LowerName) $(Title) $(Description) $(Company) $(Version) $(Year) $(Date). Each is written
  as the file it goes in needs it (PlaceheldIn); the template's own texts go in as they are. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Json;
{$ENDREGION}

type
  { a template read from its template.json, its texts in one language; or one of the IDE's project types (BuiltIn) }
  TProjectTemplate = record
    Id: string;
    Folder: string;
    Title: string;
    Description: string;
    Icon: string;
    Generator: string;
    Main: string;
    Order: Integer;
    Folders: TArray<string>;
    FileTargets: TArray<string>;
    FileSources: TArray<string>;
    { the template's own placeholders ("texts") }
    TextNames: TArray<string>;
    TextValues: TArray<string>;
    { one of the IDE's project types: the standard layout written by the IDE }
    BuiltIn: Boolean;
  end;

  { what a new project is called and says about itself: what fills a template's placeholders }
  TNewProjectDetails = record
    Name: string;
    Title: string;
    Description: string;
    Company: string;
    Version: string;
    { the folder the project's folder goes in (the IDE's dialog) }
    Location: string;
    AddToGroup: Boolean;
    { the id of the look the program takes (LumiStyles); '' the template's own }
    Style: string;
  end;

{ The text AName of ADoc: the string itself, or ALanguage's of an object of languages (English, then the first, when it
  has none). '' when there is no such text }
function LocalText(ADoc: TJsonObject; const AName, ALanguage: string): string;
{ Reads AFolder\template.json into ATemplate, its texts in ALanguage. False when there is none or it is not JSON }
function ReadTemplate(const AFolder, ALanguage: string; out ATemplate: TProjectTemplate): Boolean;
{ The templates of the folders' subfolders, by order and title; one of a later folder takes the place of an earlier one
  with the same id. A folder that is not there is passed over }
function FindTemplates(const ALibraries: TArray<string>; const ALanguage: string): TArray<TProjectTemplate>;
{ The user's templates: %LOCALAPPDATA%\Lumi\lumiStudio\projects (the IDE's Make Project Template writes there) }
function UserTemplatesFolder: string;
{ Whether the file is text (no zero byte at its start): placeholders go in it }
function IsTemplateText(const AFileName: string): Boolean;
{ AName, a file's or a folder's with its path, with the $(...) placeholders replaced by ADetails and today's date; what a
  file's name cannot have (a colon in the title) is an underscore }
function PlaceheldName(const AName: string; const ADetails: TNewProjectDetails): string;
{ AText, a file called AFileName, with the placeholders replaced. A detail is quoted for the place it goes in: in a
  string of a Pascal source, a text of a form or a JSON file, in HTML or XML; it cannot end a comment it is in }
function PlaceheldIn(const AText, AFileName: string; const ADetails: TNewProjectDetails): string;
{ Makes the template's folders and copies its files into AFolder, the placeholders replaced in their names and in the
  text files. A file that is there is kept; a source that is not there is passed over }
procedure CopyTemplateFiles(const ATemplate: TProjectTemplate; const AFolder: string; const ADetails: TNewProjectDetails);
{ Puts the title, description and version information of ADetails in AFolder's project file. ALanguageId: the version
  information's Windows language (1042 Korean, 1033 English). Nothing when there is no project file }
procedure WriteProjectDetails(const AFolder: string; const ADetails: TNewProjectDetails; ALanguageId: Integer);
{ The AGENTS.md kind of a new project of AGenerator ('' none) in AFolder: 'app', 'console', 'test', 'library', 'package' or '' }
function TemplateProjectKind(const AFolder, AGenerator: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.Math, System.StrUtils, LumiProjectFile;
{$ENDREGION}

function LocalText(ADoc: TJsonObject; const AName, ALanguage: string): string;
begin
  Result := '';
  if ADoc.Types[AName] = jdtString then
    Exit(ADoc.S[AName]);
  if ADoc.Types[AName] <> jdtObject then
    Exit;
  var Texts := ADoc.O[AName];
  if Texts.Types[ALanguage] = jdtString then
    Exit(Texts.S[ALanguage]);
  if Texts.Types['en'] = jdtString then
    Exit(Texts.S['en']);
  if Texts.Count > 0 then
    Result := Texts.Items[0]^.Value;
end;

function ReadTemplate(const AFolder, ALanguage: string; out ATemplate: TProjectTemplate): Boolean;
begin
  Result := False;
  ATemplate := Default(TProjectTemplate);
  var InfoFile := TPath.Combine(AFolder, 'template.json');
  if not FileExists(InfoFile) then
    Exit;
  var Doc := ParseJsonObject(TFile.ReadAllText(InfoFile, TEncoding.UTF8));
  if Doc = nil then
    Exit;
  try
    ATemplate.Id := ExtractFileName(ExcludeTrailingPathDelimiter(AFolder));
    ATemplate.Folder := AFolder;
    ATemplate.Title := LocalText(Doc, 'title', ALanguage);
    if ATemplate.Title = '' then
      ATemplate.Title := ATemplate.Id;
    ATemplate.Description := LocalText(Doc, 'description', ALanguage);
    ATemplate.Icon := if Doc.Types['icon'] = jdtString then Doc.S['icon'] else 'project-app';
    ATemplate.Generator := if Doc.Types['generator'] = jdtString then Doc.S['generator'] else '';
    ATemplate.Main := if Doc.Types['main'] = jdtString then Doc.S['main'] else '';
    ATemplate.Order := if Doc.Contains('order') then Doc.I['order'] else 1000;
    if Doc.Types['folders'] = jdtArray then
      for var I := 0 to Doc.A['folders'].Count - 1 do
        ATemplate.Folders := ATemplate.Folders + [Doc.A['folders'].S[I]];
    if Doc.Types['files'] = jdtObject then
      for var I := 0 to Doc.O['files'].Count - 1 do
      begin
        ATemplate.FileTargets := ATemplate.FileTargets + [Doc.O['files'].Names[I]];
        ATemplate.FileSources := ATemplate.FileSources + [Doc.O['files'].Items[I]^.Value];
      end;
    if Doc.Types['texts'] = jdtObject then
      for var I := 0 to Doc.O['texts'].Count - 1 do
      begin
        var TextName := Doc.O['texts'].Names[I];
        ATemplate.TextNames := ATemplate.TextNames + [TextName];
        ATemplate.TextValues := ATemplate.TextValues + [LocalText(Doc.O['texts'], TextName, ALanguage)];
      end;
    Result := True;
  finally
    Doc.Free;
  end;
end;

function FindTemplates(const ALibraries: TArray<string>; const ALanguage: string): TArray<TProjectTemplate>;
begin
  Result := nil;
  for var Library_ in ALibraries do
    if DirectoryExists(Library_) then
      for var Folder in TDirectory.GetDirectories(Library_) do
      begin
        var Template: TProjectTemplate;
        if not ReadTemplate(Folder, ALanguage, Template) then
          Continue;
        { a later folder's of the same id in the earlier one's place }
        var At := -1;
        for var I := 0 to High(Result) do
          if SameText(Result[I].Id, Template.Id) then
            At := I;
        if At >= 0 then
          Result[At] := Template
        else
          Result := Result + [Template];
      end;
  { by order, then title }
  for var I := 1 to High(Result) do
  begin
    var Moving := Result[I];
    var J := I - 1;
    while (J >= 0) and ((Result[J].Order > Moving.Order) or
      ((Result[J].Order = Moving.Order) and (AnsiCompareText(Result[J].Title, Moving.Title) > 0))) do
    begin
      Result[J + 1] := Result[J];
      Dec(J);
    end;
    Result[J + 1] := Moving;
  end;
end;

{ a placeholder's name, its value in ADetails; False when it is none }
function DetailOf(const AName: string; const ADetails: TNewProjectDetails; out AValue: string): Boolean;
begin
  Result := True;
  match AName of
    'Name': AValue := ADetails.Name;
    'LowerName': AValue := LowerCase(ADetails.Name);
    'Title': AValue := ADetails.Title;
    'Description': AValue := ADetails.Description;
    'Company': AValue := ADetails.Company;
    'Version': AValue := ADetails.Version;
    'Year': AValue := FormatDateTime('yyyy', Now);
    'Date': AValue := FormatDateTime('yyyy-mm-dd', Now);
    _: Result := False;
  end;
end;

function PlaceheldName(const AName: string; const ADetails: TNewProjectDetails): string;
begin
  Result := AName;
  for var Key in ['Name', 'LowerName', 'Title', 'Description', 'Company', 'Version', 'Year', 'Date'] do
  begin
    var Value: string;
    DetailOf(Key, ADetails, Value);
    for var I := 1 to Length(Value) do
      if (Value[I] < ' ') or CharInSet(Value[I], ['\', '/', ':', '*', '?', '"', '<', '>', '|']) then
        Value[I] := '_';
    Result := Result.Replace('$(' + Key + ')', Value);
  end;
end;

type
  { what the text at a place of a file is }
  TTextPlace = (tpPlain, tpString, tpBraceComment, tpStarComment, tpLineComment, tpBlock);

{ one line of AValue: a string or a comment to the line's end cannot go on in the next }
function OneLine(const AValue: string): string;
begin
  Result := AValue.Replace(#13#10, ' ').Replace(#13, ' ').Replace(#10, ' ');
end;

function PascalText(const AValue: string; APlace: TTextPlace): string;
begin
  match APlace of
    tpString: Result := OneLine(AValue).Replace('''', '''''');
    tpBraceComment: Result := AValue.Replace('}', ')');
    tpStarComment: Result := AValue.Replace('*)', '* )');
    tpLineComment: Result := OneLine(AValue);
    _: Result := AValue;
  end;
end;

{ in a text of a form file or a JSON document, which quote alike }
function QuotedText(const AValue: string; APlace: TTextPlace): string;
begin
  Result := AValue;
  if APlace = tpString then
    Result := AValue.Replace('\', '\\').Replace('"', '\"').Replace(#13, '').Replace(#10, '\n').Replace(#9, '\t');
end;

function MarkupText(const AValue: string): string;
begin
  Result := AValue.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;');
end;

function PlaceheldIn(const AText, AFileName: string; const ADetails: TNewProjectDetails): string;
begin
  var Extension := LowerCase(ExtractFileExt(AFileName));
  var IsPascal := MatchStr(Extension, ['.pas', '.inc', '.pp', ProgramFileExtension, '.fpk', '.dpr', '.dpk']);
  var IsQuoted := MatchStr(Extension, ['.form', '.json', ProjectFileExtension]);
  var IsMarkup := MatchStr(Extension, ['.html', '.htm', '.xml', '.svg', '.manifest']);
  var Made := autofree TStringBuilder.Create;
  var Place := tpPlain;
  var I := 1;
  while I <= Length(AText) do
  begin
    var Two := Copy(AText, I, 2);
    if Two = '$(' then
    begin
      var Close := Pos(')', AText, I);
      var Value: string;
      if (Close > 0) and DetailOf(Copy(AText, I + 2, Close - I - 2), ADetails, Value) then
      begin
        Made.Append(if IsPascal then PascalText(Value, Place) else if IsQuoted then QuotedText(Value, Place)
          else if IsMarkup then MarkupText(Value) else Value);
        I := Close + 1;
        Continue;
      end;
    end;

    var Taken := 1;
    var Ch := AText[I];
    if IsPascal then
      match Place of
        tpPlain:
          if Ch = '''' then
            Place := tpString
          else if Ch = '{' then
            Place := tpBraceComment
          else if Two = '(*' then
          begin
            Place := tpStarComment;
            Taken := 2;
          end
          else if Two = '//' then
            Place := tpLineComment;
        tpString:
          if CharInSet(Ch, ['''', #10]) then
            Place := tpPlain;
        tpBraceComment:
          if Ch = '}' then
            Place := tpPlain;
        tpStarComment:
          if Two = '*)' then
          begin
            Place := tpPlain;
            Taken := 2;
          end;
        tpLineComment:
          if Ch = #10 then
            Place := tpPlain;
        _: ;
      end
    else if IsQuoted then
      match Place of
        tpPlain:
          if (Extension = '.form') and (Copy(AText, I, 3) = '"""') then
          begin
            Place := tpBlock;
            Taken := 3;
          end
          else if Ch = '"' then
            Place := tpString;
        tpString:
          if Ch = '\' then
            Taken := 2
          else if Ch = '"' then
            Place := tpPlain;
        tpBlock:
          if Copy(AText, I, 3) = '"""' then
          begin
            Place := tpPlain;
            Taken := 3;
          end;
        _: ;
      end;
    Made.Append(Copy(AText, I, Taken));
    Inc(I, Taken);
  end;
  Result := Made.ToString;
end;

function UserTemplatesFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\lumiStudio\projects';
end;

function IsTemplateText(const AFileName: string): Boolean;
begin
  var Bytes := TFile.ReadAllBytes(AFileName);
  for var I := 0 to Min(High(Bytes), 8191) do
    if Bytes[I] = 0 then
      Exit(False);
  Result := True;
end;

{ a text file's text: UTF-8, with or without a mark, else the ANSI code page's }
function TemplateText(const AFileName: string): string;
begin
  try
    Result := TFile.ReadAllText(AFileName, TEncoding.UTF8);
    if (Result = '') and (Length(TFile.ReadAllBytes(AFileName)) > 3) then
      Result := TFile.ReadAllText(AFileName, TEncoding.ANSI);
  except
    on EEncodingError do
      Result := TFile.ReadAllText(AFileName, TEncoding.ANSI);
  end;
end;

procedure CopyTemplateFiles(const ATemplate: TProjectTemplate; const AFolder: string; const ADetails: TNewProjectDetails);
begin
  for var Folder in ATemplate.Folders do
    ForceDirectories(TPath.Combine(AFolder, PlaceheldName(Folder, ADetails)));
  for var I := 0 to High(ATemplate.FileTargets) do
  begin
    var Source := ExpandFileName(TPath.Combine(ATemplate.Folder, ATemplate.FileSources[I].Replace('/', '\')));
    if not FileExists(Source) then
      Continue;
    var Target := TPath.Combine(AFolder, PlaceheldName(ATemplate.FileTargets[I], ADetails).Replace('/', '\'));
    if FileExists(Target) then
      Continue;
    ForceDirectories(ExtractFileDir(Target));
    if IsTemplateText(Source) then
    begin
      var Text := TemplateText(Source);
      for var J := 0 to High(ATemplate.TextNames) do
        Text := Text.Replace('$(' + ATemplate.TextNames[J] + ')', ATemplate.TextValues[J]);
      TFile.WriteAllText(Target, PlaceheldIn(Text, Target, ADetails), TEncoding.UTF8);
    end
    else
      TFile.Copy(Source, Target, False);
  end;
end;

procedure WriteProjectDetails(const AFolder: string; const ADetails: TNewProjectDetails; ALanguageId: Integer);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    if (ADetails.Title <> '') and not SameText(ADetails.Title, ADetails.Name) then
      Doc.S['title'] := ADetails.Title;
    if ADetails.Description <> '' then
      Doc.S['description'] := ADetails.Description;
    if (ADetails.Version <> '') or (ADetails.Company <> '') then
    begin
      var Info := Doc.O['versionInfo'];
      Info.S['version'] := if ADetails.Version <> '' then ADetails.Version else '1.0.0';
      Info.I['language'] := ALanguageId;
      var Strings := Info.O['strings'];
      if ADetails.Company <> '' then
      begin
        Strings.S['CompanyName'] := ADetails.Company;
        Strings.S['LegalCopyright'] := '© ' + FormatDateTime('yyyy', Now) + ' ' + ADetails.Company;
      end;
      Strings.S['ProductName'] := if ADetails.Title <> '' then ADetails.Title else ADetails.Name;
      if ADetails.Description <> '' then
        Strings.S['FileDescription'] := ADetails.Description;
    end;
    TFile.WriteAllText(ProjectFile, Doc.ToJSON(False) + sLineBreak, TEncoding.UTF8);
  finally
    Doc.Free;
  end;
end;

function TemplateProjectKind(const AFolder, AGenerator: string): string;
begin
  var Generator := LowerCase(AGenerator);
  if Generator = 'vclapp' then
    Result := 'app'
  else if Generator = 'consoleapp' then
    Result := 'console'
  else if Generator = 'testproject' then
    Result := 'test'
  else if (Generator = 'library') or (Generator = 'activex') then
    Result := 'library'
  else if Generator = 'package' then
    Result := 'package'
  else if FileExists(TPath.Combine(AFolder, 'app.css')) or (Length(TDirectory.GetFiles(AFolder, '*.form')) > 0) then
    Result := 'app'
  else
    Result := '';
end;

end.
