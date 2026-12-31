unit IdeLanguageTexts;

{ The texts of one language of the IDE, for translating them: every text the IDE and its controls have (the Korean
  compiled in, the English beside it), the language's own text and what is wrong with it. Nothing here knows the screen:
  the language editor (IdeLanguageEditor) and the open API (translation.*) both work on this.

  A user's languages live in the settings folder, <UserLanguageFolder>\<code>\<code>.lang, read over what the program
  ships (System.Lang, TLang.AddFolder). A text whose placeholders differ from the original's is kept in the file as a
  comment (#! key=value): Format would raise on it, so the IDE shows the English until it is right. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections;
{$ENDREGION}

type
  ELanguageText = class(Exception);

  TLanguagePart = (lpIde, lpMenus, lpControls);
  TLanguageParts = set of TLanguagePart;

  TLanguageFilter = (lfAll, lfUntranslated, lfProblems);

  TLanguageProblem = (
    { its placeholders (%s, %d, %0:s) are not the original's: Format would raise }
    lbPlaceholders,
    { not as many line breaks as the original }
    lbLineBreaks,
    { the spaces before or after the text }
    lbSpaces,
    { the original has an access key (&), the translation none or more than one }
    lbAccessKey,
    { another item of the same menu has the same access key }
    lbAccessKeyTwice,
    { a key the IDE no longer has }
    lbUnknownKey,
    { a Korean text with a word its glossary says not to write (Insight.Terms) }
    lbTerms
  );
  TLanguageProblems = set of TLanguageProblem;

  TLanguageRow = record
    Key: string;
    Part: TLanguagePart;
    Korean, English: string;
    { the translation, '' none }
    Text: string;
    Problems: TLanguageProblems;
    { lbTerms: the words and what to write ('낱말 → 단어') }
    Terms: string;
    { its place in the menus (-1: no menu item) and the menu it is in }
    MenuOrder, MenuGroup: Integer;
  end;

  TLanguageImport = record
    { texts taken, and how many of them have a problem }
    Taken, Problems: Integer;
  end;

  TLanguageTexts = class
  private
    FCode, FTitle, FSavedTitle: string;
    FRows: TArray<TLanguageRow>;
    FIndex: TDictionary<string, Integer>;
    { what the language has without the user's file; the user's file; that file as it is on disk }
    FBase, FOwn, FSaved: TDictionary<string, string>;
    procedure CheckRow(AIndex: Integer);
    procedure CheckGroup(AGroup: Integer);
    procedure LoadRows;
    function GetCount: Integer;
    function GetRow(AIndex: Integer): TLanguageRow;
    procedure WriteTo(const AFileName: string; const ATexts: TDictionary<string, string>);
  public
    constructor Create(const ACode: string);
    destructor Destroy; override;
    { the row of a key, -1 none }
    function IndexOf(const AKey: string): Integer;
    { the user's translation ('' takes it away: the shipped one, else none); a line break as it is or as \n }
    procedure SetText(const AKey, AText: string);
    { the rows a filter shows; ASearch in the key, the originals or the translation, any case }
    function Filter(AFilter: TLanguageFilter; AParts: TLanguageParts; const ASearch: string): TArray<Integer>;
    function Modified: Boolean;
    procedure Save;
    { every text the language has, as one .lang file }
    procedure ExportTo(const AFileName: string);
    function ImportFrom(const AFileName: string): TLanguageImport;
    { the texts there are (without the keys the IDE no longer has) and the ones translated }
    function Total: Integer;
    function Translated: Integer;
    function ProblemCount: Integer;
    property Code: string read FCode;
    { the language's name in itself (@lang) }
    property Title: string read FTitle write FTitle;
    property Count: Integer read GetCount;
    property Rows[AIndex: Integer]: TLanguageRow read GetRow; default;
  end;

  TLanguageInfo = record
    Code, Title: string;
    { the user has a file of their own for it }
    IsUser: Boolean;
  end;

{ the folder the user's languages are kept in: set at the start, read by System.Lang from then on (one folder: another
  replaces it) }
procedure UseLanguageFolder(const AFolder: string);
function LanguageFolder: string;
{ the user's file of a language }
function LanguageFileOf(const ACode: string): string;
{ every language there is: Korean and English first, the others by code }
function IdeLanguages: TArray<TLanguageInfo>;
{ a language's own name, its code when it is not there }
function LanguageTitle(const ACode: string): string;
{ the IDE's language for a Windows locale name ('pt-PT'): the very one, else its language alone ('es' for 'es-MX'), else
  another region's ('pt-br' for 'pt-PT'); 'en' when there is none }
function LanguageForLocale(const ALocale: string): string;
{ the IDE's language for the Windows display language: call UseLanguageFolder first }
function SystemLanguageCode: string;
{ a language's code as it is kept: lower case ('ja', 'pt-br'); '' when it is not one }
function LanguageCodeOf(const AText: string): string;
{ a new language, empty; raises when the code is not one or is taken }
procedure CreateLanguage(const ACode, ATitle: string);

{ what is wrong with a translation by itself (not the menu it is in) }
function LanguageProblemsOf(const AKorean, AEnglish, AText: string): TLanguageProblems;
{ a line break as \n, as a .lang file has it, and back }
function OneLine(const AText: string): string;
function ManyLines(const AText: string): string;

const
  { the names the open API uses }
  LanguagePartNames: array[TLanguagePart] of string = ('ide', 'menus', 'controls');
  LanguageProblemNames: array[TLanguageProblem] of string = ('placeholders', 'lineBreaks', 'spaces', 'accessKey',
    'accessKeyTwice', 'unknownKey', 'terms');

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.StrUtils, System.Math, System.Generics.Defaults, System.AtomicFile, System.Lang, Winapi.Windows, Insight.Terms,
  IdeMenus;
{$ENDREGION}

const
  { a text kept but not shown: a comment to System.Lang }
  HeldMark = '#!';

var
  UserFolder: string;

{$REGION 'the languages'}
procedure UseLanguageFolder(const AFolder: string);
begin
  if UserFolder <> '' then
    TLang.Instance.RemoveFolder(UserFolder);
  UserFolder := ExcludeTrailingPathDelimiter(AFolder);
  TLang.Instance.AddFolder(UserFolder);
  { a text a language has not got: the English, then the Korean }
  TLang.Instance.Fallbacks := ['en', 'ko'];
end;

function LanguageFolder: string;
begin
  Result := UserFolder;
end;

function LanguageFileOf(const ACode: string): string;
begin
  Result := TPath.Combine(TPath.Combine(UserFolder, ACode), ACode + '.lang');
end;

function IdeLanguages: TArray<TLanguageInfo>;
begin
  Result := nil;
  for var Pair in TLang.Instance.Available do
  begin
    var Info: TLanguageInfo;
    Info.Code := LowerCase(Pair.Key);
    Info.Title := Pair.Value;
    Info.IsUser := FileExists(LanguageFileOf(Info.Code));
    Result := Result + [Info];
  end;

  var Place := function(const ACode: string): Integer
    begin
      Result := if ACode = 'ko' then 0 else if ACode = 'en' then 1 else 2;
    end;
  TArray.Sort<TLanguageInfo>(Result, TComparer<TLanguageInfo>.Construct(
    function(const ALeft, ARight: TLanguageInfo): Integer
    begin
      Result := Place(ALeft.Code) - Place(ARight.Code);
      if Result = 0 then
        Result := CompareStr(ALeft.Code, ARight.Code);
    end));
end;

function LanguageTitle(const ACode: string): string;
begin
  Result := ACode;
  for var Info in IdeLanguages do
    if SameText(Info.Code, ACode) then
      Exit(Info.Title);
end;

function LanguageForLocale(const ALocale: string): string;
begin
  Result := 'en';
  if ALocale = '' then
    Exit;
  var Wanted := LowerCase(ALocale);
  var Alone := Wanted.Split(['-'])[0];
  var Best := 0;
  for var Info in IdeLanguages do
  begin
    var Fit := if Info.Code = Wanted then 3 else if Info.Code = Alone then 2
      else if Info.Code.StartsWith(Alone + '-') then 1 else 0;
    if Fit > Best then
    begin
      Best := Fit;
      Result := Info.Code;
    end;
  end;
end;

function SystemLanguageCode: string;
begin
  var Name: array[0..LOCALE_NAME_MAX_LENGTH - 1] of WideChar;
  if LCIDToLocaleName(GetUserDefaultUILanguage, @Name[0], Length(Name), 0) = 0 then
    Exit('en');
  Result := LanguageForLocale(PWideChar(@Name[0]));
end;

function LanguageCodeOf(const AText: string): string;
const
  { names Windows keeps for devices: no folder can have them }
  DeviceNames: array[0..3] of string = ('con', 'prn', 'aux', 'nul');
begin
  Result := '';
  var Code := LowerCase(Trim(AText)).Replace('_', '-');
  var Pieces := Code.Split(['-']);
  for var I := 0 to High(Pieces) do
  begin
    var Longest := if I = 0 then 3 else 8;
    if (Length(Pieces[I]) < 2) or (Length(Pieces[I]) > Longest) then
      Exit;
    for var Letter in Pieces[I] do
      if not CharInSet(Letter, ['a'..'z']) and ((I = 0) or not CharInSet(Letter, ['0'..'9'])) then
        Exit;
  end;
  if (Length(Pieces) = 0) or MatchStr(Pieces[0], DeviceNames) then
    Exit;
  Result := Code;
end;

procedure CreateLanguage(const ACode, ATitle: string);
begin
  var Code := LanguageCodeOf(ACode);
  if Code = '' then
    raise ELanguageText.CreateFmt('not a language code: %s', [ACode]);
  for var Info in IdeLanguages do
    if Info.Code = Code then
      raise ELanguageText.CreateFmt('the language is there already: %s', [Code]);

  var Texts := TLanguageTexts.Create(Code);
  try
    Texts.Title := if Trim(ATitle) <> '' then Trim(ATitle) else Code;
    Texts.Save;
  finally
    Texts.Free;
  end;
end;
{$ENDREGION}

{$REGION 'the checks'}
function OneLine(const AText: string): string;
begin
  Result := AText.Replace(#13#10, '\n').Replace(#10, '\n').Replace(#13, '\n');
end;

function ManyLines(const AText: string): string;
begin
  Result := OneLine(AText).Replace('\n', sLineBreak);
end;

{ the arguments a format string takes, sorted: each its number and type ('0s'), a '*' an integer. AStray: a % that starts
  no placeholder (Format raises on it); AEscaped: it has a %% }
function FormatArguments(const AText: string; out AStray, AEscaped: Boolean): string;
begin
  AStray := False;
  AEscaped := False;
  var Found := TStringList.Create;
  try
    Found.Sorted := True;
    Found.Duplicates := dupIgnore;
    var Next := 0;
    var Take := procedure(const AKind: string)
      begin
        Found.Add(Format('%.4d%s', [Next, AKind]));
        Inc(Next);
      end;

    var I := 1;
    while I <= Length(AText) do
    begin
      if AText[I] <> '%' then
      begin
        Inc(I);
        Continue;
      end;
      if Copy(AText, I + 1, 1) = '%' then
      begin
        AEscaped := True;
        Inc(I, 2);
        Continue;
      end;

      { %[number:][-][width][.precision]type }
      var At := I + 1;
      var Digits := function: string
        begin
          var From := At;
          while (At <= Length(AText)) and CharInSet(AText[At], ['0'..'9']) do
            Inc(At);
          Result := Copy(AText, From, At - From);
        end;
      var Number := Digits();
      var Widths := 0;
      if (Number <> '') and (Copy(AText, At, 1) = ':') then
      begin
        Next := StrToIntDef(Number, 0);
        Number := '';
        Inc(At);
      end;
      if Number = '' then
      begin
        if Copy(AText, At, 1) = '-' then
          Inc(At);
        if Copy(AText, At, 1) = '*' then
        begin
          Inc(Widths);
          Inc(At);
        end
        else
          Digits();
      end;
      if Copy(AText, At, 1) = '.' then
      begin
        Inc(At);
        if Copy(AText, At, 1) = '*' then
        begin
          Inc(Widths);
          Inc(At);
        end
        else
          Digits();
      end;

      if (At <= Length(AText)) and CharInSet(AText[At], ['d', 'u', 'e', 'f', 'g', 'n', 'm', 'p', 's', 'x', 'D', 'U', 'E',
        'F', 'G', 'N', 'M', 'P', 'S', 'X']) then
      begin
        for var Width := 1 to Widths do
          Take('*');
        Take(LowerCase(AText[At]));
        I := At + 1;
      end
      else
      begin
        AStray := True;
        Inc(I);
      end;
    end;
    Result := string.Join(' ', Found.ToStringArray);
  finally
    Found.Free;
  end;
end;

{ the access keys in a caption, upper case: && is the character itself, "A & B" and an HTML entity (&nbsp;) no key }
function AccessKeysOf(const AText: string): string;
begin
  Result := '';
  var I := 1;
  while I < Length(AText) do
  begin
    if AText[I] <> '&' then
    begin
      Inc(I);
      Continue;
    end;
    if AText[I + 1] = '&' then
    begin
      Inc(I, 2);
      Continue;
    end;

    var After := I + 1;
    if AText[After] = '#' then
      Inc(After);
    while (After <= Length(AText)) and CharInSet(AText[After], ['a'..'z', 'A'..'Z', '0'..'9']) do
      Inc(After);
    var IsEntity := (After > I + 2) and (Copy(AText, After, 1) = ';');
    { (a letter, of any script, or a digit: the & of "(&)" marks nothing) }
    if not IsEntity and (CharInSet(AText[I + 1], ['a'..'z', 'A'..'Z', '0'..'9']) or (AText[I + 1] > #$7F)) then
      Result := Result + UpCase(AText[I + 1]);
    Inc(I);
  end;
end;

function LineBreaksIn(const AText: string): Integer;
begin
  Result := 0;
  for var Letter in ManyLines(AText).Replace(#13#10, #10) do
    if Letter = #10 then
      Inc(Result);
end;

{ the spaces around a text: how many before, how many after }
function SpacesAround(const AText: string): string;
begin
  Result := Format('%d %d', [Length(AText) - Length(AText.TrimLeft([' '])), Length(AText) - Length(AText.TrimRight([' ']))]);
end;

function LanguageProblemsOf(const AKorean, AEnglish, AText: string): TLanguageProblems;
begin
  Result := [];
  if AText = '' then
    Exit;
  { the Korean is what the program was written with; a text only the English has is compared with that }
  var Original := if AKorean <> '' then AKorean else AEnglish;
  if Original = '' then
    Exit;

  var Stray, Escaped, TextStray, TextEscaped: Boolean;
  var Wanted := FormatArguments(Original, Stray, Escaped);
  var Given := FormatArguments(AText, TextStray, TextEscaped);
  var IsFormat := (Wanted <> '') or Escaped;
  if (Wanted <> Given) or (IsFormat and TextStray) then
    Include(Result, lbPlaceholders);

  { where the two originals differ (a sentence broken elsewhere, no access key in one) either way is right }
  var Lines := LineBreaksIn(AText);
  if (Lines <> LineBreaksIn(Original)) and ((AEnglish = '') or (Lines <> LineBreaksIn(AEnglish))) then
    Include(Result, lbLineBreaks);

  var Spaces := SpacesAround(AText);
  if (Spaces <> SpacesAround(Original)) and ((AEnglish = '') or (Spaces <> SpacesAround(AEnglish))) then
    Include(Result, lbSpaces);

  var Keys := Length(AccessKeysOf(AText));
  var EnglishKeys := if AEnglish <> '' then Length(AccessKeysOf(AEnglish)) else Length(AccessKeysOf(Original));
  if (Keys <> Length(AccessKeysOf(Original))) and (Keys <> EnglishKeys) then
    Include(Result, lbAccessKey);
end;
{$ENDREGION}

{$REGION 'TLanguageTexts'}
{ a menu command's key: IdeMenus.SCmdFileOpen for file.open (gen-ide-menus.py, resource_name) }
function MenuKeyOf(const ACommand: string): string;
begin
  Result := 'IdeMenus.SCmd';
  for var Piece in ACommand.Split(['.']) do
    Result := Result + UpperCase(Copy(Piece, 1, 1)) + Copy(Piece, 2, MaxInt);
end;

{ a language file with the texts held back in it (HeldMark) }
procedure ReadLanguageFile(const AFileName: string; ATexts: TDictionary<string, string>; var ATitle: string);
begin
  var Lines := TStringList.Create;
  try
    Lines.LoadFromFile(AFileName, TEncoding.UTF8);
    for var I := 0 to Lines.Count - 1 do
      if Lines[I].StartsWith(HeldMark) then
        Lines[I] := Copy(Lines[I], Length(HeldMark) + 1, MaxInt);
    TLang.ParseLines(Lines, ATexts, ATitle);
  finally
    Lines.Free;
  end;
end;

constructor TLanguageTexts.Create(const ACode: string);
begin
  inherited Create;
  FCode := LanguageCodeOf(ACode);
  if FCode = '' then
    raise ELanguageText.CreateFmt('not a language code: %s', [ACode]);
  FIndex := TDictionary<string, Integer>.Create;
  FBase := TDictionary<string, string>.Create;
  FOwn := TDictionary<string, string>.Create;
  FSaved := TDictionary<string, string>.Create;
  LoadRows;
end;

destructor TLanguageTexts.Destroy;
begin
  FSaved.Free;
  FOwn.Free;
  FBase.Free;
  FIndex.Free;
  inherited Destroy;
end;

procedure TLanguageTexts.LoadRows;
begin
  var Korean := TDictionary<string, string>.Create;
  var English := TDictionary<string, string>.Create;
  try
    { the originals: the Korean compiled in, over it what the program ships }
    var Ignored: string;
    for var Pair in TLang.Instance.ResStringTexts do
      Korean.AddOrSetValue(Pair.Key, ManyLines(Pair.Value));
    TLang.Instance.ReadTexts('ko', Korean, Ignored, LanguageFileOf('ko'));
    TLang.Instance.ReadTexts('en', English, Ignored, LanguageFileOf('en'));

    { the language: what there is without the user's file, then that file }
    var Own := LanguageFileOf(FCode);
    if FCode = 'ko' then
      for var Pair in Korean do
        FBase.Add(Pair.Key, Pair.Value);
    TLang.Instance.ReadTexts(FCode, FBase, FTitle, Own);
    if FileExists(Own) then
      ReadLanguageFile(Own, FOwn, FTitle);
    if FTitle = '' then
      FTitle := FCode;
    FSavedTitle := FTitle;
    for var Pair in FOwn do
      FSaved.Add(Pair.Key, Pair.Value);

    { the menu items' order and menus }
    var MenuOrders := TDictionary<string, Integer>.Create;
    var MenuGroups := TDictionary<string, Integer>.Create;
    try
      var Parents: TArray<Integer> := nil;
      SetLength(Parents, 16);
      Parents[0] := -1;
      for var I := 0 to High(MenuEntries) do
      begin
        if MenuEntries[I].Hidden or (MenuEntries[I].Id = '-') then
          Continue;
        var MenuKey := MenuKeyOf(MenuEntries[I].Id);
        MenuOrders.AddOrSetValue(MenuKey, I);
        { the item it is under: the top menus are one group (0) }
        MenuGroups.AddOrSetValue(MenuKey, Parents[MenuEntries[I].Level] + 1);
        Parents[MenuEntries[I].Level + 1] := I;
      end;

      var Keys := TDictionary<string, Boolean>.Create;
      try
        for var Key in Korean.Keys do
          Keys.AddOrSetValue(Key, True);
        for var Key in English.Keys do
          Keys.AddOrSetValue(Key, True);
        for var Key in FOwn.Keys do
          Keys.TryAdd(Key, False);

        SetLength(FRows, Keys.Count);
        var Filled := 0;
        for var Pair in Keys do
        begin
          var Row := Default(TLanguageRow);
          Row.Key := Pair.Key;
          Row.Part := if Row.Key.StartsWith('IdeMenus.') then lpMenus else if Row.Key.StartsWith('Ide') then lpIde
            else lpControls;
          Korean.TryGetValue(Row.Key, Row.Korean);
          English.TryGetValue(Row.Key, Row.English);
          if not FOwn.TryGetValue(Row.Key, Row.Text) then
            FBase.TryGetValue(Row.Key, Row.Text);
          if not MenuOrders.TryGetValue(Row.Key, Row.MenuOrder) then
            Row.MenuOrder := -1;
          if not MenuGroups.TryGetValue(Row.Key, Row.MenuGroup) then
            Row.MenuGroup := -1;
          if not Pair.Value then
            Row.Problems := [lbUnknownKey];
          FRows[Filled] := Row;
          Inc(Filled);
        end;
      finally
        Keys.Free;
      end;
    finally
      MenuGroups.Free;
      MenuOrders.Free;
    end;
  finally
    English.Free;
    Korean.Free;
  end;

  { the IDE's texts, the menus as they are on the screen (what no menu shows after them), the controls' }
  TArray.Sort<TLanguageRow>(FRows, TComparer<TLanguageRow>.Construct(
    function(const ALeft, ARight: TLanguageRow): Integer
    begin
      Result := Ord(ALeft.Part) - Ord(ARight.Part);
      if Result = 0 then
        Result := CompareValue(Cardinal(ALeft.MenuOrder), Cardinal(ARight.MenuOrder));
      if Result = 0 then
        Result := CompareStr(ALeft.Key, ARight.Key);
    end));

  for var I := 0 to High(FRows) do
    FIndex.Add(FRows[I].Key, I);
  for var I := 0 to High(FRows) do
    CheckRow(I);
  { each menu once }
  var Checked: TArray<Boolean> := nil;
  SetLength(Checked, Length(MenuEntries) + 1);
  for var I := 0 to High(FRows) do
    if (FRows[I].MenuGroup >= 0) and not Checked[FRows[I].MenuGroup] then
    begin
      Checked[FRows[I].MenuGroup] := True;
      CheckGroup(FRows[I].MenuGroup);
    end;
end;

procedure TLanguageTexts.CheckRow(AIndex: Integer);
begin
  if not (lbUnknownKey in FRows[AIndex].Problems) then
    FRows[AIndex].Problems := LanguageProblemsOf(FRows[AIndex].Korean, FRows[AIndex].English, FRows[AIndex].Text);

  { the IDE's own glossary: for its Korean }
  FRows[AIndex].Terms := '';
  if FCode <> 'ko' then
    Exit;
  var Glossary := GlossaryIn(ExtractFilePath(ParamStr(0)) + 'data\terms.ko.json');
  if Glossary = nil then
    Exit;
  for var Finding in Glossary.Check(FRows[AIndex].Text, FRows[AIndex].English) do
    if Finding.Sure then
    begin
      Include(FRows[AIndex].Problems, lbTerms);
      FRows[AIndex].Terms := FRows[AIndex].Terms + (if FRows[AIndex].Terms <> '' then ', ' else '') + Finding.Found + ' → ' + Finding.Use;
    end;
end;

{ the access keys of one menu: each translated item's against the other translated ones' }
procedure TLanguageTexts.CheckGroup(AGroup: Integer);
begin
  var Members: TArray<Integer> := nil;
  for var I := 0 to High(FRows) do
    if (FRows[I].MenuGroup = AGroup) and (FRows[I].Text <> '') then
      Members := Members + [I];

  for var Member in Members do
  begin
    Exclude(FRows[Member].Problems, lbAccessKeyTwice);
    var Own := AccessKeysOf(FRows[Member].Text);
    if Own = '' then
      Continue;
    for var Other in Members do
      if (Other <> Member) and (Copy(AccessKeysOf(FRows[Other].Text), 1, 1) = Own[1]) then
        Include(FRows[Member].Problems, lbAccessKeyTwice);
  end;
end;

function TLanguageTexts.GetCount: Integer;
begin
  Result := Length(FRows);
end;

function TLanguageTexts.GetRow(AIndex: Integer): TLanguageRow;
begin
  Result := FRows[AIndex];
end;

function TLanguageTexts.IndexOf(const AKey: string): Integer;
begin
  if not FIndex.TryGetValue(AKey, Result) then
    Result := -1;
end;

procedure TLanguageTexts.SetText(const AKey, AText: string);
begin
  var RowIndex := IndexOf(AKey);
  if RowIndex < 0 then
    raise ELanguageText.CreateFmt('no text with the key %s', [AKey]);

  var Text := ManyLines(AText);
  var Shipped := '';
  FBase.TryGetValue(AKey, Shipped);
  { what the language has anyway is not kept again }
  if (Text = '') or (Text = Shipped) then
  begin
    FOwn.Remove(AKey);
    Text := Shipped;
  end
  else
    FOwn.AddOrSetValue(AKey, Text);

  FRows[RowIndex].Text := Text;
  CheckRow(RowIndex);
  if FRows[RowIndex].MenuGroup >= 0 then
    CheckGroup(FRows[RowIndex].MenuGroup);
end;

function TLanguageTexts.Filter(AFilter: TLanguageFilter; AParts: TLanguageParts; const ASearch: string): TArray<Integer>;
begin
  SetLength(Result, Length(FRows));
  var Found := 0;
  for var I := 0 to High(FRows) do
  begin
    if not (FRows[I].Part in AParts) then
      Continue;
    if (AFilter = lfUntranslated) and (FRows[I].Text <> '') or (AFilter = lfProblems) and (FRows[I].Problems = []) then
      Continue;
    if (AFilter = lfUntranslated) and (lbUnknownKey in FRows[I].Problems) then
      Continue;
    if (ASearch <> '') and not ContainsText(FRows[I].Key, ASearch) and not ContainsText(FRows[I].Korean, ASearch) and
      not ContainsText(FRows[I].English, ASearch) and not ContainsText(FRows[I].Text, ASearch) then
      Continue;
    Result[Found] := I;
    Inc(Found);
  end;
  SetLength(Result, Found);
end;

function TLanguageTexts.Modified: Boolean;
begin
  if (FTitle <> FSavedTitle) or (FOwn.Count <> FSaved.Count) then
    Exit(True);
  for var Pair in FOwn do
  begin
    var Before: string;
    if not FSaved.TryGetValue(Pair.Key, Before) or (Before <> Pair.Value) then
      Exit(True);
  end;
  Result := False;
end;

procedure TLanguageTexts.WriteTo(const AFileName: string; const ATexts: TDictionary<string, string>);
begin
  var Lines := TStringBuilder.Create;
  try
    Lines.Append('@lang=').Append(FTitle).Append(sLineBreak);
    { in the rows' order: the menus' texts stand together as on the screen }
    for var Row in FRows do
    begin
      var Text: string;
      if not ATexts.TryGetValue(Row.Key, Text) or (Text = '') then
        Continue;
      if lbPlaceholders in Row.Problems then
        Lines.Append(HeldMark).Append(' ');
      Lines.Append(Row.Key).Append('=').Append(OneLine(Text)).Append(sLineBreak);
    end;
    TAtomicFile.WriteAllText(AFileName, Lines.ToString);
  finally
    Lines.Free;
  end;
end;

procedure TLanguageTexts.Save;
begin
  var FileName := LanguageFileOf(FCode);
  ForceDirectories(ExtractFilePath(FileName));
  WriteTo(FileName, FOwn);
  FSavedTitle := FTitle;
  FSaved.Clear;
  for var Pair in FOwn do
    FSaved.Add(Pair.Key, Pair.Value);
end;

procedure TLanguageTexts.ExportTo(const AFileName: string);
begin
  var Texts := TDictionary<string, string>.Create;
  try
    for var Row in FRows do
      Texts.Add(Row.Key, Row.Text);
    WriteTo(AFileName, Texts);
  finally
    Texts.Free;
  end;
end;

function TLanguageTexts.ImportFrom(const AFileName: string): TLanguageImport;
begin
  Result := Default(TLanguageImport);
  var Texts := TDictionary<string, string>.Create;
  try
    var ImportedTitle := '';
    ReadLanguageFile(AFileName, Texts, ImportedTitle);
    if Texts.Count = 0 then
      raise ELanguageText.CreateFmt('no texts in %s', [AFileName]);
    { the name only for a language that has none yet: a colleague's file does not rename it }
    if (ImportedTitle <> '') and (FTitle = FCode) then
      FTitle := ImportedTitle;

    { the keys the IDE has not got become rows of their own, to be seen and taken away }
    for var Pair in Texts do
      if IndexOf(Pair.Key) < 0 then
      begin
        var Row := Default(TLanguageRow);
        Row.Key := Pair.Key;
        Row.Part := lpControls;
        Row.MenuOrder := -1;
        Row.MenuGroup := -1;
        Row.Problems := [lbUnknownKey];
        FIndex.Add(Row.Key, Length(FRows));
        FRows := FRows + [Row];
      end;
    for var Pair in Texts do
      SetText(Pair.Key, Pair.Value);

    Result.Taken := Texts.Count;
    for var Key in Texts.Keys do
      if FRows[IndexOf(Key)].Problems <> [] then
        Inc(Result.Problems);
  finally
    Texts.Free;
  end;
end;

function TLanguageTexts.Total: Integer;
begin
  Result := 0;
  for var Row in FRows do
    if not (lbUnknownKey in Row.Problems) then
      Inc(Result);
end;

function TLanguageTexts.Translated: Integer;
begin
  Result := 0;
  for var Row in FRows do
    if (Row.Text <> '') and not (lbUnknownKey in Row.Problems) then
      Inc(Result);
end;

function TLanguageTexts.ProblemCount: Integer;
begin
  Result := 0;
  for var Row in FRows do
    if Row.Problems <> [] then
      Inc(Result);
end;
{$ENDREGION}

end.
