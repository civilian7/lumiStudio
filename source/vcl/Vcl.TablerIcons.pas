unit Vcl.TablerIcons;

{ The Tabler icons (https://tabler.io/icons, MIT) as one SQLite database, tabler-icons.db in the data folder beside the
  packages: every icon's name, style, category, tags, drawing and a picture of it drawn beforehand. tools\tablerdb
  writes it. The catalog reads it whole: a search is then a pass over memory, fast enough for every key typed.
  Each icon has a Korean title, a description and tags (tools\tablerdb\meta), and a category in a group of categories.
  In the design package dclvcltabler. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections;
{$ENDREGION}

const
  { the side of a stored picture, in pixels }
  TablerThumbSize = 32;
  TablerDatabaseName = 'tabler-icons.db';

type
  TTablerStyle = (tsOutline, tsFilled);
  TTablerStyleFilter = (sfAll, sfOutline, sfFilled);

  TTablerIcon = class
  public
    Name: string;
    Style: TTablerStyle;
    { Tabler's, in English }
    Category: string;
    { separated by spaces }
    Tags: string;
    { Korean: the group of categories, the category, the icon's name and what it shows }
    Group: string;
    CategoryTitle: string;
    Title: string;
    Description: string;
    { Korean words and phrases }
    Keywords: TArray<string>;
    { the elements inside the svg element }
    Body: string;
    { the stored picture: its coverage, one byte a pixel, compressed }
    Thumb: TBytes;
    { marked by the user (TTablerCatalog.Toggle) }
    Favorite: Boolean;
    { the user's own, of the name (both styles have them): TTablerCatalog.SetUser; searched as the rest is }
    UserTags: TArray<string>;
    Memo: string;
    { heart, or heart-filled }
    function ItemName: string;
    { the whole document, drawn in the colour asked for (currentColor) }
    { AStroke: the width of an outline icon's lines in the 24 x 24 box }
    function Svg(AStroke: Single = 2): string;
    { TablerThumbSize x TablerThumbSize coverage values; unpacked at the first call }
    function Coverage: TBytes;
  private
    FCoverage: TBytes;
    { without spaces, in lower case: what the words typed are looked for in }
    FTitleKey: string;
    FKeyKeys: TArray<string>;
    FDescriptionKey: string;
    FUserKeys: TArray<string>;
    FMemoKey: string;
    procedure KeepUser(const ATags: TArray<string>; const AMemo: string);
  end;

  TTablerCategory = record
    Group: string;
    Title: string;
    { icons of both styles }
    Count: Integer;
    { the name of the icon shown beside it }
    Icon: string;
  end;

  TTablerCatalog = class
  private
    FIcons: TObjectList<TTablerIcon>;
    FCategories: TList<TTablerCategory>;
    { a Korean word and the English ones it stands for, separated by spaces }
    FWords: TDictionary<string, string>;
    FFavoritesFile: string;
    FUserFile: string;
    function OpenUser: TObject;
    function Score(AIcon: TTablerIcon; const AWord: string): Integer;
    function ScoreOfTyped(AIcon: TTablerIcon; const ATyped: string): Integer;
    function ScoreKorean(AIcon: TTablerIcon; const AWord: string): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Load(const AFileName: string);
    { the icons every word of AText is found in, the best first; AText empty: all, by name. "#word": a tag equal to it;
      "-word": not those the word is found in. AGroup, ACategory: the Korean ones, '' any }
    function Search(const AText: string; AStyle: TTablerStyleFilter; const AGroup: string = '';
      const ACategory: string = ''; AFavorites: Boolean = False): TArray<TTablerIcon>;
    { marks what the favorites file names; called by Load, and again to see what another program marked }
    procedure ReadFavorites;
    { the outline icon of that name; nil when there is none }
    function IconByName(const AName: string): TTablerIcon;
    { marks or unmarks all of them, writing the file once }
    procedure Mark(const AIcons: TArray<TTablerIcon>; AFavorite: Boolean);
    { marks or unmarks, and writes the file }
    procedure Toggle(AIcon: TTablerIcon);
    { one item name a line; the IDE's editor and lumiIcons share it. Set before Load to use another }
    property FavoritesFile: string read FFavoritesFile write FFavoritesFile;
    { gives every icon the user's tags and memo from the file; called by Load, and again to see another program's }
    procedure ReadUser;
    { the tags and the memo of the icon's name, written to the file; a tag said twice is kept once }
    procedure SetUser(AIcon: TTablerIcon; const ATags: TArray<string>; const AMemo: string);
    { the tags and memos as JSON, shared as the favorites are. Set before Load to use another }
    property UserFile: string read FUserFile write FUserFile;
    property Icons: TObjectList<TTablerIcon> read FIcons;
    { in the order they are shown: group by group }
    property Categories: TList<TTablerCategory> read FCategories;
  end;

{ the database beside this module: <folder>\data\tabler-icons.db }
function TablerDatabaseFile: string;
{ %LOCALAPPDATA%\Lumi\tabler-favorites.txt }
function TablerFavoritesFile: string;
{ %LOCALAPPDATA%\Lumi\tabler-user.json }
function TablerUserFile: string;
{ without spaces, in lower case }
function TablerKey(const AText: string): string;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults, System.Math, System.ZLib, System.Json, Winapi.Windows,
  Data.DB, Data.Sql.Components;
{$ENDREGION}

function TablerDatabaseFile: string;
begin
  var Path: array[0..MAX_PATH] of Char;
  SetString(var Module, PChar(@Path[0]), GetModuleFileName(HInstance, @Path[0], MAX_PATH));
  Result := ExtractFilePath(Module) + 'data\' + TablerDatabaseName;
end;

function TablerFavoritesFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\tabler-favorites.txt';
end;

function TablerUserFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\tabler-user.json';
end;

function TablerKey(const AText: string): string;
begin
  Result := AText.ToLower.Replace(' ', '', [rfReplaceAll]);
end;

function TTablerIcon.ItemName: string;
begin
  Result := if Style = tsFilled then Name + '-filled' else Name;
end;

function TTablerIcon.Svg(AStroke: Single): string;
begin
  var Paint := if Style = tsFilled then 'fill="currentColor"'
    else 'fill="none" stroke="currentColor" stroke-width="' + FloatToStr(AStroke, TFormatSettings.Invariant) +
      '" stroke-linecap="round" stroke-linejoin="round"';
  Result := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" ' + Paint + '>' + Body + '</svg>';
end;

function TTablerIcon.Coverage: TBytes;
begin
  if (FCoverage = nil) and (Length(Thumb) > 0) then
  begin
    var Source := TBytesStream.Create(Thumb);
    try
      var Unpack := TZDecompressionStream.Create(Source);
      try
        SetLength(FCoverage, TablerThumbSize * TablerThumbSize);
        Unpack.ReadBuffer(FCoverage[0], Length(FCoverage));
      finally
        Unpack.Free;
      end;
    finally
      Source.Free;
    end;
  end;
  Result := FCoverage;
end;

constructor TTablerCatalog.Create;
begin
  inherited;
  FIcons := TObjectList<TTablerIcon>.Create(True);
  FCategories := TList<TTablerCategory>.Create;
  FWords := TDictionary<string, string>.Create;
  FFavoritesFile := TablerFavoritesFile;
  FUserFile := TablerUserFile;
end;

destructor TTablerCatalog.Destroy;
begin
  FWords.Free;
  FCategories.Free;
  FIcons.Free;
  inherited;
end;

procedure TTablerCatalog.Load(const AFileName: string);
begin
  if not FileExists(AFileName) then
    raise EFileNotFoundException.Create(AFileName);
  FIcons.Clear;
  FCategories.Clear;
  FWords.Clear;
  var Database := TDatabase.Create(nil);
  try
    Database.Driver := dbSQLite;
    Database.DatabaseName := AFileName;
    { read only: installed, the folder cannot be written, and nothing is to be left beside the file }
    Database.Params.Values['mode'] := 'ro';
    Database.Pooling.Enabled := False;
    Database.Connected := True;
    var Query := TQuery.Create(nil);
    try
      Query.Database := Database;
      var Keywords := TDictionary<string, TList<string>>.Create;
      try
        Query.SQL.Text := 'select name, tag from tag order by name, ord';
        Query.Open;
        while not Query.Eof do
        begin
          var List: TList<string>;
          if not Keywords.TryGetValue(Query.Fields[0].AsString, List) then
          begin
            List := TList<string>.Create;
            Keywords.Add(Query.Fields[0].AsString, List);
          end;
          List.Add(Query.Fields[1].AsString);
          Query.Next;
        end;
        Query.Close;
      Query.SQL.Text := 'select i.name, i.style, i.category, i.tags, i.body, i.thumb, m.title as icon_title, m.description, c.grp, c.title as category_title ' +
        'from icon i left join meta m on m.name = i.name left join category c on c.name = i.category ' +
        'order by i.name, i.style';
      Query.Open;
      while not Query.Eof do
      begin
        var Icon := TTablerIcon.Create;
        Icon.Name := Query.Fields[0].AsString;
        Icon.Style := TTablerStyle(Query.Fields[1].AsInteger);
        Icon.Category := Query.Fields[2].AsString;
        Icon.Tags := Query.Fields[3].AsString;
        Icon.Body := Query.Fields[4].AsString;
        Icon.Thumb := Query.Fields[5].AsBytes;
        Icon.Title := Query.Fields[6].AsString;
        Icon.Description := Query.Fields[7].AsString;
        Icon.Group := Query.Fields[8].AsString;
        Icon.CategoryTitle := Query.Fields[9].AsString;
        var List: TList<string>;
        if Keywords.TryGetValue(Icon.Name, List) then
          Icon.Keywords := List.ToArray;
        Icon.FTitleKey := TablerKey(Icon.Title);
        Icon.FDescriptionKey := TablerKey(Icon.Description + Icon.CategoryTitle);
        SetLength(Icon.FKeyKeys, Length(Icon.Keywords));
        for var I := 0 to High(Icon.Keywords) do
          Icon.FKeyKeys[I] := TablerKey(Icon.Keywords[I]);
        FIcons.Add(Icon);
        Query.Next;
      end;
      Query.Close;
      finally
        for var List in Keywords.Values do
          List.Free;
        Keywords.Free;
      end;
      Query.SQL.Text := 'select c.grp, c.title, count(*), c.icon from category c join icon i on i.category = c.name ' +
        'group by c.name order by c.ord';
      Query.Open;
      while not Query.Eof do
      begin
        var Category: TTablerCategory;
        Category.Group := Query.Fields[0].AsString;
        Category.Title := Query.Fields[1].AsString;
        Category.Count := Query.Fields[2].AsInteger;
        Category.Icon := Query.Fields[3].AsString;
        FCategories.Add(Category);
        Query.Next;
      end;
      Query.Close;
      Query.SQL.Text := 'select word, english from word';
      Query.Open;
      while not Query.Eof do
      begin
        FWords.AddOrSetValue(Query.Fields[0].AsString, Query.Fields[1].AsString);
        Query.Next;
      end;
    finally
      Query.Free;
    end;
  finally
    Database.Free;
  end;
  ReadFavorites;
  ReadUser;
end;

function TTablerCatalog.IconByName(const AName: string): TTablerIcon;
begin
  for var Icon in FIcons do
    if (Icon.Style = tsOutline) and (Icon.Name = AName) then
      Exit(Icon);
  Result := nil;
end;

procedure TTablerIcon.KeepUser(const ATags: TArray<string>; const AMemo: string);
begin
  UserTags := ATags;
  Memo := AMemo;
  SetLength(FUserKeys, Length(ATags));
  for var I := 0 to High(ATags) do
    FUserKeys[I] := TablerKey(ATags[I]);
  FMemoKey := TablerKey(AMemo);
end;

{ the file's object, or an empty one; a file that cannot be read is set aside as .bak, not written over }
function TTablerCatalog.OpenUser: TObject;
begin
  if FileExists(FUserFile) then
    try
      var Read := TJsonBaseObject.ParseFromFile(FUserFile);
      if Read is TJsonObject then
        Exit(Read);
      Read.Free;
      RenameFile(FUserFile, FUserFile + '.bak');
    except
      on EJsonException do
        RenameFile(FUserFile, FUserFile + '.bak');
    end;
  Result := TJsonObject.Create;
end;

procedure TTablerCatalog.ReadUser;
begin
  var Stored := TJsonObject(OpenUser);
  try
    for var Icon in FIcons do
    begin
      var Tags: TArray<string> := nil;
      var Memo := '';
      if Stored.Contains(Icon.Name) then
      begin
        var Entry := Stored.O[Icon.Name];
        Memo := Entry.S['memo'];
        SetLength(Tags, Entry.A['tags'].Count);
        for var I := 0 to High(Tags) do
          Tags[I] := Entry.A['tags'].S[I];
      end;
      Icon.KeepUser(Tags, Memo);
    end;
  finally
    Stored.Free;
  end;
end;

procedure TTablerCatalog.SetUser(AIcon: TTablerIcon; const ATags: TArray<string>; const AMemo: string);
begin
  var Kept := TStringList.Create;
  var Stored := TJsonObject(OpenUser);
  try
    for var Tag in ATags do
      if (Trim(Tag) <> '') and (Kept.IndexOf(Trim(Tag)) < 0) then
        Kept.Add(Trim(Tag));
    Stored.Remove(AIcon.Name);
    if (Kept.Count > 0) or (Trim(AMemo) <> '') then
    begin
      var Entry := Stored.O[AIcon.Name];
      for var Tag in Kept do
        Entry.A['tags'].Add(Tag);
      Entry.S['memo'] := Trim(AMemo);
    end;
    ForceDirectories(ExtractFilePath(FUserFile));
    Stored.SaveToFile(FUserFile, False);
    for var Icon in FIcons do
      if Icon.Name = AIcon.Name then
        Icon.KeepUser(Kept.ToStringArray, Trim(AMemo));
  finally
    Stored.Free;
    Kept.Free;
  end;
end;

procedure TTablerCatalog.ReadFavorites;
begin
  var Names := TStringList.Create;
  try
    if FileExists(FFavoritesFile) then
      Names.LoadFromFile(FFavoritesFile, TEncoding.UTF8);
    Names.Sorted := True;
    var Index: Integer;
    for var Icon in FIcons do
      Icon.Favorite := Names.Find(Icon.ItemName, Index);
  finally
    Names.Free;
  end;
end;

procedure TTablerCatalog.Toggle(AIcon: TTablerIcon);
begin
  Mark([AIcon], not AIcon.Favorite);
end;

procedure TTablerCatalog.Mark(const AIcons: TArray<TTablerIcon>; AFavorite: Boolean);
begin
  { what the other program marked meanwhile is kept }
  ReadFavorites;
  for var Marked in AIcons do
    Marked.Favorite := AFavorite;
  var Names := TStringList.Create;
  try
    for var Icon in FIcons do
      if Icon.Favorite then
        Names.Add(Icon.ItemName);
    ForceDirectories(ExtractFilePath(FFavoritesFile));
    Names.SaveToFile(FFavoritesFile, TEncoding.UTF8);
  finally
    Names.Free;
  end;
end;

{ 0: not found. The name counts before the tags and the category, a whole word of it before a part }
function TTablerCatalog.Score(AIcon: TTablerIcon; const AWord: string): Integer;
begin
  if AIcon.Name = AWord then
    Exit(100);
  var Name := '-' + AIcon.Name + '-';
  if Name.StartsWith('-' + AWord + '-') then
    Exit(80);
  if Name.Contains('-' + AWord + '-') then
    Exit(70);
  if Name.Contains('-' + AWord) then
    Exit(60);
  var Tags := ' ' + AIcon.Tags + ' ';
  if Tags.Contains(' ' + AWord + ' ') then
    Exit(50);
  if Name.Contains(AWord) then
    Exit(40);
  if Tags.Contains(' ' + AWord) then
    Exit(30);
  if AIcon.Category.ToLower = AWord then
    Exit(20);
  Result := 0;
end;

{ the title counts before a tag, a tag before the description }
function TTablerCatalog.ScoreKorean(AIcon: TTablerIcon; const AWord: string): Integer;
begin
  if AIcon.FTitleKey = AWord then
    Exit(100);
  { a tag the user gave counts before the ones that came with the icon }
  Result := 0;
  for var Key in AIcon.FUserKeys do
    if Key = AWord then
      Exit(90)
    else if Key.Contains(AWord) then
      Result := 50;
  for var Key in AIcon.FKeyKeys do
    if Key = AWord then
      Exit(75)
    else if Key.Contains(AWord) then
      Result := Max(Result, 45);
  if AIcon.FTitleKey.StartsWith(AWord) then
    Result := Max(Result, 65)
  else if AIcon.FTitleKey.Contains(AWord) then
    Result := Max(Result, 55);
  if AIcon.FMemoKey.Contains(AWord) then
    Result := Max(Result, 25);
  if (Result = 0) and AIcon.FDescriptionKey.Contains(AWord) then
    Result := 15;
end;

{ a Korean word is looked up as each of its English ones. The earlier in the list, the closer in meaning: a later
  word wins only when the icon is much more nearly its name }
function TTablerCatalog.ScoreOfTyped(AIcon: TTablerIcon; const ATyped: string): Integer;
const
  Step = 40;
begin
  Result := ScoreKorean(AIcon, ATyped);
  var English: string;
  if not FWords.TryGetValue(ATyped, English) then
    Exit(Max(Result, Score(AIcon, ATyped)));
  { what both the Korean and the English side find comes before what one of them finds }
  var Meant := 0;
  var Rank := 0;
  for var Word in English.Split([' '], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Found := Score(AIcon, Word);
    if Found > 0 then
      Meant := Max(Meant, Max(1, Found - Rank * Step));
    Inc(Rank);
  end;
  Result := Max(Result, Meant) + Min(Result, Meant) div 2;
end;

function TTablerCatalog.Search(const AText: string; AStyle: TTablerStyleFilter; const AGroup: string;
  const ACategory: string; AFavorites: Boolean): TArray<TTablerIcon>;
type
  THit = record
    Icon: TTablerIcon;
    Score: Integer;
  end;
begin
  var Words := AText.Trim.ToLower.Split([' '], TStringSplitOptions.ExcludeEmpty);
  var Hits := TList<THit>.Create;
  try
    for var Icon in FIcons do
    begin
      if ((AStyle = sfOutline) and (Icon.Style <> tsOutline)) or ((AStyle = sfFilled) and (Icon.Style <> tsFilled)) or
        (AFavorites and not Icon.Favorite) or ((AGroup <> '') and (Icon.Group <> AGroup)) or ((ACategory <> '') and (Icon.CategoryTitle <> ACategory)) then
        Continue;
      var Hit: THit;
      Hit.Icon := Icon;
      Hit.Score := 0;
      var All := True;
      for var Word in Words do
      begin
        var Found := 0;
        if Word.StartsWith('#') then
        begin
          var Wanted := TablerKey(Word.Substring(1));
          for var Key in Icon.FKeyKeys do
            if (Wanted = '') or (Key = Wanted) then
              Found := 75;
          for var Key in Icon.FUserKeys do
            if (Wanted = '') or (Key = Wanted) then
              Found := 90;
        end
        else if Word.StartsWith('-') then
          Found := if (Length(Word) > 1) and (ScoreOfTyped(Icon, Word.Substring(1)) > 0) then 0 else 1
        else
          Found := ScoreOfTyped(Icon, Word);
        if Found = 0 then
        begin
          All := False;
          Break;
        end;
        Inc(Hit.Score, Found);
      end;
      if All then
        Hits.Add(Hit);
    end;
    Hits.Sort(TComparer<THit>.Construct(
      function(const A, B: THit): Integer
      begin
        Result := B.Score - A.Score;
        { the shorter name is the plainer icon }
        if (Result = 0) and (Words <> nil) then
          Result := Length(A.Icon.Name) - Length(B.Icon.Name);
        if Result = 0 then
          Result := CompareStr(A.Icon.Name, B.Icon.Name);
        if Result = 0 then
          Result := Ord(A.Icon.Style) - Ord(B.Icon.Style);
      end));
    SetLength(Result, Hits.Count);
    for var I := 0 to Hits.Count - 1 do
      Result[I] := Hits[I].Icon;
  finally
    Hits.Free;
  end;
end;

end.
