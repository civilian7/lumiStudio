unit TablerIconsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils, fpcunit, testregistry, Vcl.Graphics, Vcl.ImgList, Vcl.TablerIcons;
{$ENDREGION}

type
  TTablerIconsTests = class(TTestCase)
  private
    function First(const AText: string; AStyle: TTablerStyleFilter = sfOutline): string;
  published
    procedure AllAreThere;
    procedure ExactNameComesFirst;
    procedure EveryWordMustBeFound;
    procedure KoreanWordsAreFound;
    procedure StyleAndCategoryNarrow;
    procedure FilledTakesTheCategory;
    procedure EveryIconIsDescribed;
    procedure HashAsksForTheTagAndMinusLeavesOut;
    procedure FavoritesAreKeptInTheFile;
    procedure UsersTagsAndMemoAreSearched;
    procedure PictureIsStored;
    procedure ImageListDrawsItInItsColour;
  end;

implementation

var
  GCatalog: TTablerCatalog;

{ the repository's database, searched for upwards from the program }
function Catalog: TTablerCatalog;
begin
  if GCatalog = nil then
  begin
    var Folder := ExtractFilePath(ParamStr(0));
    while (Length(Folder) > 3) and not FileExists(Folder + 'third_party\tabler-icons\tabler-icons.db') do
      Folder := ExtractFilePath(ExcludeTrailingPathDelimiter(Folder));
    GCatalog := TTablerCatalog.Create;
    GCatalog.Load(Folder + 'third_party\tabler-icons\tabler-icons.db');
  end;
  Result := GCatalog;
end;

function TTablerIconsTests.First(const AText: string; AStyle: TTablerStyleFilter): string;
begin
  var Found := Catalog.Search(AText, AStyle, '');
  Result := if Length(Found) = 0 then '' else Found[0].ItemName;
end;

procedure TTablerIconsTests.AllAreThere;
begin
  CheckEquals(7056, Catalog.Icons.Count);
  CheckEquals(7056, Length(Catalog.Search('', sfAll, '')));
  CheckEquals(41, Catalog.Categories.Count);
end;

procedure TTablerIconsTests.ExactNameComesFirst;
begin
  CheckEquals('heart', First('heart'));
  CheckEquals('arrow-left', First('arrow left'));
  CheckEquals('heart-filled', First('heart', sfFilled));
end;

procedure TTablerIconsTests.EveryWordMustBeFound;
begin
  CheckEquals('', First('heart zzzz'));
  Check(Pos('user', First('user plus')) > 0);
end;

procedure TTablerIconsTests.KoreanWordsAreFound;
begin
  CheckEquals('device-floppy', First('저장'));
  CheckEquals('trash', First('삭제'));
  CheckEquals('search', First('검색'));
  CheckEquals('settings', First('설정'));
end;

procedure TTablerIconsTests.StyleAndCategoryNarrow;
begin
  for var Icon in Catalog.Search('arrow', sfFilled, '') do
    Check(Icon.Style = tsFilled, Icon.ItemName);
  var Arrows := Catalog.Search('', sfAll, '', '화살표');
  Check(Length(Arrows) > 300);
  for var Icon in Arrows do
    CheckEquals('Arrows', Icon.Category);
  for var Icon in Catalog.Search('', sfAll, '업무') do
    CheckEquals('업무', Icon.Group);
end;

procedure TTablerIconsTests.FilledTakesTheCategory;
begin
  var Found := Catalog.Search('heart', sfFilled, '');
  CheckEquals('Shapes', Found[0].Category);
end;

procedure TTablerIconsTests.PictureIsStored;
begin
  var Coverage := Catalog.Search('square', sfFilled, '')[0].Coverage;
  CheckEquals(TablerThumbSize * TablerThumbSize, Length(Coverage));
  CheckEquals(255, Coverage[TablerThumbSize * (TablerThumbSize div 2) + TablerThumbSize div 2]);
end;

procedure TTablerIconsTests.EveryIconIsDescribed;
begin
  for var Icon in Catalog.Icons do
    if (Icon.Title = '') or (Icon.Description = '') or (Length(Icon.Keywords) < 1) or (Icon.Group = '') or
      (Icon.CategoryTitle = '') then
      Fail(Icon.ItemName);
  var Floppy := Catalog.Search('device-floppy', sfOutline, '')[0];
  CheckEquals(Floppy.Name, Catalog.Search(Floppy.Title, sfOutline, '')[0].Name);
end;

procedure TTablerIconsTests.HashAsksForTheTagAndMinusLeavesOut;
begin
  var Saving := Catalog.Search('#저장', sfOutline, '');
  Check(Length(Saving) > 0);
  for var Icon in Saving do
  begin
    var Tagged := False;
    for var Tag in Icon.Keywords do
      Tagged := Tagged or (TablerKey(Tag) = '저장');
    Check(Tagged, Icon.ItemName);
  end;
  var All := Catalog.Search('arrow', sfOutline, '');
  var Fewer := Catalog.Search('arrow -circle', sfOutline, '');
  Check(Length(Fewer) < Length(All));
  for var Icon in Fewer do
    Check(Pos('circle', Icon.Name) = 0, Icon.Name);
end;

procedure TTablerIconsTests.FavoritesAreKeptInTheFile;
begin
  var Kept := Catalog.FavoritesFile;
  Catalog.FavoritesFile := ExtractFilePath(ParamStr(0)) + 'favorites.txt';
  try
    DeleteFile(Catalog.FavoritesFile);
    Catalog.ReadFavorites;
    var Floppy := Catalog.Search('device-floppy', sfOutline, '')[0];
    Catalog.Toggle(Floppy);
    var Marked := Catalog.Search('', sfAll, '', '', True);
    CheckEquals(1, Length(Marked));
    CheckEquals('device-floppy', Marked[0].ItemName);
    { another program reads what was written }
    Floppy.Favorite := False;
    Catalog.ReadFavorites;
    Check(Floppy.Favorite);
    Catalog.Toggle(Floppy);
    CheckEquals(0, Length(Catalog.Search('', sfAll, '', '', True)));
  finally
    DeleteFile(Catalog.FavoritesFile);
    Catalog.FavoritesFile := Kept;
    Catalog.ReadFavorites;
  end;
end;

procedure TTablerIconsTests.UsersTagsAndMemoAreSearched;
begin
  var Kept := Catalog.UserFile;
  Catalog.UserFile := ExtractFilePath(ParamStr(0)) + 'user.json';
  try
    DeleteFile(Catalog.UserFile);
    Catalog.ReadUser;
    var Floppy := Catalog.Search('device-floppy', sfOutline, '')[0];
    CheckEquals(0, Length(Catalog.Search('쀍뛟', sfAll, '')));
    Catalog.SetUser(Floppy, ['쀍뛟 단추', ' Zzyzx ', 'Zzyzx'], '삵괭이 화면의 저장 단추');
    CheckEquals(2, Length(Floppy.UserTags));
    CheckEquals('device-floppy', Catalog.Search('쀍뛟', sfOutline, '')[0].Name);
    CheckEquals('device-floppy', Catalog.Search('#zzyzx', sfOutline, '')[0].Name);
    CheckEquals('device-floppy', Catalog.Search('삵괭이', sfOutline, '')[0].Name);
    CheckEquals(0, Length(Catalog.Search('floppy -삵괭이', sfOutline, '', 'x')));
    { another program reads what was written }
    Catalog.ReadUser;
    CheckEquals('삵괭이 화면의 저장 단추', Floppy.Memo);
    CheckEquals('쀍뛟 단추', Floppy.UserTags[0]);
    Catalog.SetUser(Floppy, [], '');
    CheckEquals(0, Length(Catalog.Search('쀍뛟', sfAll, '')));
  finally
    DeleteFile(Catalog.UserFile);
    Catalog.UserFile := Kept;
    Catalog.ReadUser;
  end;
end;

{ an item as the editor adds it: drawn, and in the list's colour }
procedure TTablerIconsTests.ImageListDrawsItInItsColour;
begin
  var Images := TImageList.Create(nil);
  var Bitmap := TBitmap.Create;
  try
    Images.Size := 24;
    Images.Color := clRed;
    for var Style in [sfOutline, sfFilled] do
    begin
      var Icon := Catalog.Search('heart', Style, '')[0];
      var Item := Images.Items.Add;
      Item.Name := Icon.ItemName;
      Item.SvgText := Icon.Svg;
      Bitmap.SetSize(24, 24);
      Bitmap.Canvas.Brush.Color := clWhite;
      Bitmap.Canvas.FillRect(Bitmap.Canvas.ClipRect);
      Check(Images.GetBitmap(Images.Count - 1, Bitmap), 'drawn');
      var Red := 0;
      for var Y := 0 to 23 do
        for var X := 0 to 23 do
          if Bitmap.Canvas.Pixels[X, Y] = clRed then
            Inc(Red);
      Check(Red > 10, Icon.ItemName + ': ' + IntToStr(Red) + ' red pixels');
    end;
  finally
    Bitmap.Free;
    Images.Free;
  end;
end;

initialization
  RegisterTest(TTablerIconsTests);

finalization
  FreeAndNil(GCatalog);
end.
