{ Enter in a search box and a tag box: theirs while there is text, the default button's when there is none. }
unit SearchTagKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.TagEdit,
  Vcl.WinXCtrls,
  Vcl.Forms;
{$ENDREGION}

type
  TSearchTagKeyTests = class(TKeyTestCase)
  private
    FBox: TSearchBox;
    FTags: TTagEdit;
    FNext: TEdit;
    FSearched: string;
    procedure Searched(Sender: TObject; const AText: string);
    procedure SearchKey(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure UseBox;
    procedure UseTags;
    procedure AskTag(Sender: TObject; const ATag: string; var AAllow: Boolean);
  published
    procedure Search_EnterSearches;
    procedure Search_EmptyGoesToOk;
    procedure Search_KeyHandlerSeesEnter;
    procedure Search_NobodyListensGoesToOk;
    procedure Tag_EnterMakesATag;
    procedure Tag_EmptyGoesToOk;
    procedure Tag_LeavingMakesATag;
    procedure Tag_RefusedStays;
  end;

implementation

procedure TSearchTagKeyTests.UseBox;
begin
  FSearched := '';
  FBox := TSearchBox.Create(Form);
  FBox.OnSearch := Searched;
  Place(FBox, 0);
  Form.Show;
  FBox.SetFocus;
  Pump;
end;

procedure TSearchTagKeyTests.UseTags;
begin
  FTags := TTagEdit.Create(Form);
  Place(FTags, 0);
  FNext := TEdit.Create(Form);
  Place(FNext, 1);
  Form.Show;
  for var I := 0 to FTags.ControlCount - 1 do
    if FTags.Controls[I] is TEdit then
      TEdit(FTags.Controls[I]).SetFocus;
  Pump;
end;

procedure TSearchTagKeyTests.Searched(Sender: TObject; const AText: string);
begin
  FSearched := FSearched + AText + ';';
end;

procedure TSearchTagKeyTests.SearchKey(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  FSearched := FSearched + 'key' + IntToStr(AKey) + ';';
end;

procedure TSearchTagKeyTests.AskTag(Sender: TObject; const ATag: string; var AAllow: Boolean);
begin
  AAllow := False;
end;

procedure TSearchTagKeyTests.Search_EnterSearches;
begin
  UseBox;
  Say('kim');
  Press(VK_RETURN);
  Chk.AreEqual('kim;', FSearched);
  Chk.AreEqual(0, Oks);
end;

procedure TSearchTagKeyTests.Search_EmptyGoesToOk;
begin
  UseBox;
  Press(VK_RETURN);
  Chk.AreEqual('', FSearched);
  Chk.AreEqual(1, Oks);
  Say(' ');
  Press(VK_RETURN);
  Chk.AreEqual(2, Oks, 'a blank is nothing to look for');
end;

procedure TSearchTagKeyTests.Search_KeyHandlerSeesEnter;
begin
  UseBox;
  FBox.OnSearch := nil;
  FBox.OnSearchKeyDown := SearchKey;
  Say('kim');
  FSearched := '';
  Press(VK_RETURN);
  Chk.AreEqual('key13;', FSearched);
  Chk.AreEqual(0, Oks);
end;

{ a box that filters while it is typed into: Enter there has always meant OK }
procedure TSearchTagKeyTests.Search_NobodyListensGoesToOk;
begin
  UseBox;
  FBox.OnSearch := nil;
  Say('kim');
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TSearchTagKeyTests.Tag_EnterMakesATag;
begin
  UseTags;
  Say('red');
  Press(VK_RETURN);
  Chk.AreEqual(1, FTags.TagCount);
  Chk.AreEqual(0, Oks);
end;

procedure TSearchTagKeyTests.Tag_EmptyGoesToOk;
begin
  UseTags;
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TSearchTagKeyTests.Tag_LeavingMakesATag;
begin
  UseTags;
  Say('red');
  Press(VK_TAB);
  Chk.IsTrue(FNext.Focused);
  Chk.AreEqual(1, FTags.TagCount);
end;

procedure TSearchTagKeyTests.Tag_RefusedStays;
begin
  UseTags;
  FTags.AddTag('red');
  Say('red');
  Press(VK_RETURN);
  Chk.AreEqual(1, FTags.TagCount);
  Chk.AreEqual(0, Oks, 'the text is still there: nothing is saved without it');
  Press(VK_TAB);
  Chk.IsTrue(FNext.Focused, 'nobody is held');
end;

initialization
  RegisterTest(TSearchTagKeyTests);

end.
