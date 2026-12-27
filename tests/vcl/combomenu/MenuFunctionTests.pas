/// <summary>Vcl.Menus' functions that make menu items in code, called as Delphi code calls them.</summary>
unit MenuFunctionTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.Bar.Popup,
  Vcl.Menus;
{$ENDREGION}

type
  TMenuFunctionTests = class(TTestCase)
  private
    FClicked: TObject;
    FMenu: TPopupMenu;
    FStep: Integer;
    FHot: string;
    { what the open menu looks like, then a key, then what that chose }
    procedure LookAtTheMenu(Sender: TObject);
    { FMenu shown and closed again: its items have their places }
    procedure ShowMenu;
    procedure ItemClick(Sender: TObject);
  published
    procedure NewItem_HasWhatItWasGiven;
    procedure NewLine_IsASeparator;
    procedure Items_GoIntoAMenuAndBelongToIt;
    procedure NewSubMenu_HoldsItsItems;
    procedure NewPopupMenu_HoldsItsItems;
    procedure NewPopupMenu_RefusesWhatItCannotDo;
    procedure NewMenu_IsOnItsForm;
    procedure ShortCutFunctions_AreStillHere;
    procedure StripHotkey_AsDelphi;
    procedure Root_HoldsTheMenusItems;
    procedure Root_OfABarAndOfASubMenu;
    procedure Root_InsertDeleteClear;
    procedure Root_FreedWithItsMenu;
    procedure Parent_AsDelphi;
    procedure Find_ByCaption;
    procedure Radio_AtTheTopOfAMenu;
    procedure Item_ByNumber;
    procedure Break_StartsAColumn;
    procedure Break_ArrowsGoBetweenColumns;
    procedure Break_IsCopiedAndDefaultsToNone;
  end;

implementation

procedure TMenuFunctionTests.ItemClick(Sender: TObject);
begin
  FClicked := Sender;
end;

procedure TMenuFunctionTests.LookAtTheMenu(Sender: TObject);
const
  Keys: array[0..3] of Word = (VK_DOWN, VK_RIGHT, VK_DOWN, VK_LEFT);
begin
  if not HasActivePopup then
    Exit;
  if FStep > 0 then
    FHot := FHot + (if ActivePopupHotItem = nil then '-' else TMenuItem(ActivePopupHotItem).Caption);
  if (FStep <= High(Keys)) and (GetFocus <> 0) then
  begin
    PostMessage(GetFocus, WM_KEYDOWN, Keys[FStep], 1);
    PostMessage(GetFocus, WM_KEYUP, Keys[FStep], LPARAM($C0000001));
    Inc(FStep);
  end
  else
    CloseAllBarPopups;
end;

procedure TMenuFunctionTests.ShowMenu;
begin
  var Form := TForm.CreateNew(nil);
  var Timer := TTimer.Create(Form);
  try
    Form.SetBounds(0, 0, 600, 400);
    Form.Show;
    SetFocus(Form.Handle);
    FStep := 0;
    FHot := '';
    Timer.Interval := 100;
    Timer.OnTimer := LookAtTheMenu;
    Timer.Enabled := True;
    FMenu.Popup(50, 50);
  finally
    Form.Free;
  end;
end;

procedure TMenuFunctionTests.Item_ByNumber;
begin
  var Top := NewSubMenu('File', 0, '', [NewItem('Open', 0, False, True, nil, 0, ''),
    NewSubMenu('Recent', 0, '', [NewItem('a.txt', 0, False, True, nil, 0, '')])]);
  try
    var Source: TMenuItem := Top;
    Source := Source[1];
    AssertEquals('Recent', Source.Caption);
    AssertEquals('a.txt', Source[0].Caption);
    AssertEquals('a.txt', Top[1][0].Caption);
  finally
    Top.Free;
  end;
end;

procedure TMenuFunctionTests.Break_StartsAColumn;
begin
  FMenu := NewPopupMenu(nil, 'Columns', paLeft, True, [NewItem('a', 0, False, True, nil, 0, ''),
    NewItem('b', 0, False, True, nil, 0, ''), NewItem('c', 0, False, True, nil, 0, ''),
    NewItem('d', 0, False, True, nil, 0, ''), NewItem('e', 0, False, True, nil, 0, '')]);
  try
    ShowMenu;
    AssertTrue('one column', (FMenu.Items[4].Bounds.Left = FMenu.Items[0].Bounds.Left) and
      (FMenu.Items[4].Bounds.Top > FMenu.Items[3].Bounds.Top));
    var OneWidth := FMenu.Items[0].Bounds.Width;

    FMenu.Items[2].Break := mbBreak;
    FMenu.Items[4].Break := mbBarBreak;
    ShowMenu;
    for var I := 1 to 2 do
    begin
      var First := FMenu.Items[I * 2].Bounds;
      AssertEquals('at the top again', FMenu.Items[0].Bounds.Top, First.Top);
      AssertTrue('beside the last column', First.Left >= FMenu.Items[I * 2 - 1].Bounds.Right);
    end;
    AssertEquals('below it in the column', FMenu.Items[1].Bounds.Top, FMenu.Items[3].Bounds.Top);
    AssertEquals('and in line', FMenu.Items[2].Bounds.Left, FMenu.Items[3].Bounds.Left);
    AssertTrue('a column takes what it needs', FMenu.Items[0].Bounds.Width <= OneWidth);
  finally
    FreeAndNil(FMenu);
  end;
end;

procedure TMenuFunctionTests.Break_ArrowsGoBetweenColumns;
begin
  FMenu := NewPopupMenu(nil, 'Columns', paLeft, True, [NewItem('a', 0, False, True, nil, 0, ''),
    NewItem('b', 0, False, True, nil, 0, ''), NewItem('c', 0, False, True, nil, 0, ''),
    NewItem('d', 0, False, True, nil, 0, '')]);
  try
    FMenu.Items[2].Break := mbBreak;
    ShowMenu;
    { down: a; right: c beside it; down: d; left: b beside that }
    AssertEquals('&a&c&d&b', FHot);
  finally
    FreeAndNil(FMenu);
  end;
end;

procedure TMenuFunctionTests.Break_IsCopiedAndDefaultsToNone;
begin
  var Item := NewItem('a', 0, False, True, nil, 0, '');
  var Copied := NewItem('b', 0, False, True, nil, 0, '');
  try
    AssertTrue('none', Item.Break = mbNone);
    Item.Break := mbBarBreak;
    Copied.Assign(Item);
    AssertTrue('copied', Copied.Break = mbBarBreak);
  finally
    Copied.Free;
    Item.Free;
  end;
end;

procedure TMenuFunctionTests.NewItem_HasWhatItWasGiven;
begin
  var Item: TMenuItem := NewItem('&Save', TextToShortCut('Ctrl+S'), True, False, ItemClick, 12, 'SaveItem');
  try
    AssertEquals('&Save', Item.Caption);
    AssertEquals('Ctrl+S', Item.Shortcut);
    AssertTrue('Checked', Item.Checked);
    AssertFalse('Enabled', Item.Enabled);
    AssertEquals(12, Item.HelpContext);
    AssertEquals('SaveItem', Item.Name);
    Item.OnClick(Item);
    AssertTrue('OnClick', FClicked = Item);
  finally
    Item.Free;
  end;

  var Bare := NewItem('Plain', 0, False, True, nil, 0, '');
  try
    AssertEquals('no shortcut', '', Bare.Shortcut);
    AssertTrue('no OnClick', not Assigned(Bare.OnClick));
  finally
    Bare.Free;
  end;
end;

procedure TMenuFunctionTests.NewLine_IsASeparator;
begin
  var Line := NewLine;
  try
    AssertTrue(Line.IsSeparator);
  finally
    Line.Free;
  end;
end;

procedure TMenuFunctionTests.Items_GoIntoAMenuAndBelongToIt;
begin
  var Menu := TPopupMenu.Create(nil);
  try
    Menu.Items.Add(NewItem('Open', ShortCut(Ord('O'), [ssCtrl]), False, True, ItemClick, 0, 'OpenItem'));
    Menu.Items.Add(NewLine);
    Menu.Items.Insert(0, NewItem('New', 0, False, True, ItemClick, 0, 'NewItem1'));
    AssertEquals(3, Menu.Items.Count);
    AssertEquals('New', Menu.Items[0].Caption);
    AssertEquals('Ctrl+O', Menu.Items[1].Shortcut);
    AssertTrue(Menu.Items[2].IsSeparator);
    AssertTrue('found by name', Menu.FindByName('OpenItem') = Menu.Items[1]);
    Menu.Items[1].DoClick(Menu.Items[1]);
    AssertTrue('clicked', FClicked = Menu.Items[1]);
  finally
    Menu.Free;
  end;
end;

procedure TMenuFunctionTests.NewSubMenu_HoldsItsItems;
begin
  var Item := NewSubMenu('Recent', 3, 'RecentItem', [NewItem('a.txt', 0, False, True, ItemClick, 0, ''), NewLine]);
  try
    AssertEquals('Recent', Item.Caption);
    AssertEquals(3, Item.HelpContext);
    AssertEquals(2, Item.Items.Count);
    AssertEquals('a.txt', Item.Items[0].Caption);
    AssertTrue('Parent', Item.Items[0].Parent = Item);
    AssertTrue('Enabled', Item.Enabled);
  finally
    Item.Free;
  end;
end;

procedure TMenuFunctionTests.NewPopupMenu_HoldsItsItems;
begin
  var Holder := TComponent.Create(nil);
  try
    var Menu := NewPopupMenu(Holder, 'RowMenu', paLeft, True, [NewItem('Copy', 0, False, True, nil, 0, ''), NewLine]);
    AssertTrue('owned', Holder.FindComponent('RowMenu') = Menu);
    AssertEquals(2, Menu.Items.Count);
  finally
    Holder.Free;
  end;
end;

procedure TMenuFunctionTests.NewPopupMenu_RefusesWhatItCannotDo;
begin
  var Refused := 0;
  for var I := 0 to 1 do
    try
      NewPopupMenu(nil, 'M', if I = 0 then paRight else paCenter, True, []).Free;
    except
      on EArgumentException do
        Inc(Refused);
    end;
  AssertEquals(2, Refused);
  var Menu := NewPopupMenu(nil, 'M', paLeft, False, []);
  AssertFalse('by Popup only', Menu.AutoPopup);
  Menu.Free;
end;

procedure TMenuFunctionTests.NewMenu_IsOnItsForm;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Bar := NewMenu(Form, 'MainBar', [NewSubMenu('&File', 0, 'FileItem', [NewItem('E&xit', 0, False, True, nil, 0, '')])]);
    AssertTrue('on the form', Bar.Parent = Form);
    AssertTrue('named', Form.FindComponent('MainBar') = Bar);
    AssertEquals('E&xit', Bar.Items[0].Items[0].Caption);
  finally
    Form.Free;
  end;
end;

procedure TMenuFunctionTests.ShortCutFunctions_AreStillHere;
begin
  AssertEquals('Ctrl+Shift+F5', ShortCutToText(scCtrl or scShift or VK_F5).Replace('Shift+Ctrl', 'Ctrl+Shift'));
  AssertEquals('Save', StripHotkey('&Save'));
  AssertEquals('S', GetHotkey('&Save'));
  AssertEquals('-', cLineCaption);
end;

{ measured with Delphi 13 on a Korean Windows }
procedure TMenuFunctionTests.StripHotkey_AsDelphi;
begin
  AssertEquals('File', StripHotkey('&File'));
  AssertEquals('A & B', StripHotkey('A && B'));
  AssertEquals('Trail', StripHotkey('Trail&'));
  AssertEquals('파일', StripHotkey('파일(&F)'));
  AssertEquals('파일...', StripHotkey('파일(&F)...'));
  AssertEquals('X ', StripHotkey('X (&F)'));
  AssertEquals('(', StripHotkey('(&'));
  AssertEquals('&X', StripHotkey('&&&X'));
  AssertEquals('(F)', StripHotkey('(F)'));
  AssertEquals('a()b', StripHotkey('a(&)b'));
  AssertEquals('파일(F', StripHotkey('파일(&F'));
  AssertEquals('ab', StripHotkey('a(&F)b(&G)'));
  AssertEquals('', StripHotkey(''));
end;

procedure TMenuFunctionTests.Root_HoldsTheMenusItems;
begin
  var Menu := TPopupMenu.Create(nil);
  try
    Menu.Items.Add(NewItem('Open', 0, False, True, nil, 0, 'OpenItem'));
    Menu.Items.Add(NewSubMenu('Recent', 0, 'RecentItem', [NewItem('a.txt', 0, False, True, nil, 0, '')]));

    var Root: TMenuItem := Menu.Items.Root;
    AssertTrue('one root', Root = Menu.Items.Root);
    AssertTrue('a root', Root.IsRoot);
    AssertEquals(2, Root.Count);
    AssertTrue('the same items', Root[0] = Menu.Items[0]);
    AssertTrue('the same list', Root.Items = Menu.Items);
    AssertEquals(1, Root.IndexOf(Menu.Items[1]));
    AssertEquals('not one of its own', -1, Root.IndexOf(Menu.Items[1][0]));
    AssertTrue('no parent', Root.Parent = nil);
    AssertTrue('the list still belongs to the menu', Menu.Items.OwnerComponent = Menu);
  finally
    Menu.Free;
  end;
end;

procedure TMenuFunctionTests.Root_OfABarAndOfASubMenu;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Bar := NewMenu(Form, 'MainBar', [NewSubMenu('&File', 0, 'FileItem', [NewItem('E&xit', 0, False, True, nil, 0, '')])]);
    AssertEquals('File', StripHotkey(Bar.Items.Root[0].Caption));
    AssertTrue('of a sub menu: its item', Bar.Items[0].Items.Root = Bar.Items[0]);
    AssertFalse('which is no root', Bar.Items[0].IsRoot);
  finally
    Form.Free;
  end;
end;

procedure TMenuFunctionTests.Root_InsertDeleteClear;
begin
  var Menu := TPopupMenu.Create(nil);
  try
    var Root := Menu.Items.Root;
    Root.Add(NewItem('B', 0, False, True, nil, 0, ''));
    Root.Insert(0, NewItem('A', 0, False, True, nil, 0, ''));
    Root.Add(NewItem('C', 0, False, True, nil, 0, ''));
    AssertEquals('A', Menu.Items[0].Caption);
    AssertEquals('B', Menu.Items[1].Caption);

    Root.Delete(0);
    AssertEquals(2, Menu.Items.Count);
    AssertEquals('B', Menu.Items[0].Caption);

    var Taken := Root[1];
    Root.Remove(Taken);
    AssertEquals(1, Menu.Items.Count);
    AssertTrue('taken out, not freed', Taken.Parent = nil);
    Taken.Free;

    Root.Clear;
    AssertEquals(0, Menu.Items.Count);
    AssertTrue('the root stays', Menu.Items.Root = Root);
  finally
    Menu.Free;
  end;
end;

procedure TMenuFunctionTests.Root_FreedWithItsMenu;
begin
  { asked for only while the menu goes, and never asked for }
  var Menu := TPopupMenu.Create(nil);
  Menu.Items.Add(NewItem('A', 0, False, True, nil, 0, ''));
  Menu.Free;

  { a root that was freed by hand, which Delphi's code does not do: the menu makes another one }
  Menu := TPopupMenu.Create(nil);
  try
    Menu.Items.Add(NewItem('A', 0, False, True, nil, 0, ''));
    var First := Menu.Items.Root;
    First.Free;
    AssertEquals(1, Menu.Items.Count);
    AssertEquals(1, Menu.Items.Root.Count);
  finally
    Menu.Free;
  end;
end;

procedure TMenuFunctionTests.Parent_AsDelphi;
begin
  var Alone := NewItem('Alone', 0, False, True, nil, 0, '');
  AssertTrue('of no menu', Alone.Parent = nil);
  Alone.Free;

  var Menu := TPopupMenu.Create(nil);
  try
    Menu.Items.Add(NewSubMenu('Recent', 0, '', [NewItem('a.txt', 0, False, True, nil, 0, '')]));
    var Top := Menu.Items[0];
    AssertTrue('at the top: the root', Top.Parent = Menu.Items.Root);
    AssertTrue('below: the item', Top[0].Parent = Top);
    AssertEquals(0, Top.Parent.IndexOf(Top));
    Top.Parent.Delete(0);
    AssertEquals(0, Menu.Items.Count);
  finally
    Menu.Free;
  end;
end;

{ measured with Delphi 13: hotkeys and case do not count, spaces do, and only the items of the list itself are looked at }
procedure TMenuFunctionTests.Find_ByCaption;
begin
  var Menu := TPopupMenu.Create(nil);
  try
    Menu.Items.Add(NewItem('A && B', 0, False, True, nil, 0, ''));
    Menu.Items.Add(NewSubMenu('&File', 0, '', [NewItem('&Sub', 0, False, True, nil, 0, '')]));
    Menu.Items.Add(NewItem('편집(&E)', 0, False, True, nil, 0, ''));
    Menu.Items.Add(NewItem('file', 0, False, True, nil, 0, ''));

    AssertTrue('file', Menu.Items.Find('file') = Menu.Items[1]);
    AssertTrue('&FILE', Menu.Items.Find('&FILE') = Menu.Items[1]);
    AssertTrue('Fi&le', Menu.Items.Root.Find('Fi&le') = Menu.Items[1]);
    AssertTrue('편집', Menu.Items.Find('편집') = Menu.Items[2]);
    AssertTrue('편집(&E)', Menu.Items.Find('편집(&E)') = Menu.Items[2]);
    AssertTrue('편집(E)', Menu.Items.Find('편집(E)') = nil);
    AssertTrue('A && B', Menu.Items.Find('A && B') = Menu.Items[0]);
    AssertTrue('A & B', Menu.Items.Find('A & B') = nil);
    AssertTrue('of a sub menu', Menu.Items.Find('Sub') = nil);
    AssertTrue('there', Menu.Items[1].Find('sub') = Menu.Items[1][0]);
    AssertTrue('nothing', Menu.Items.Find('') = nil);
  finally
    Menu.Free;
  end;
end;

procedure TMenuFunctionTests.Radio_AtTheTopOfAMenu;
begin
  var Menu := TPopupMenu.Create(nil);
  try
    for var I := 1 to 3 do
    begin
      var Item := NewItem(I.ToString, 0, False, True, nil, 0, '');
      Menu.Items.Add(Item);
      Item.GroupIndex := if I = 3 then 0 else 1;
    end;
    Menu.Items[2].Checked := True;
    Menu.Items[0].Checked := True;
    Menu.Items[1].Checked := True;
    AssertFalse('the other of the group', Menu.Items[0].Checked);
    AssertTrue(Menu.Items[1].Checked);
    AssertTrue('of no group', Menu.Items[2].Checked);
  finally
    Menu.Free;
  end;
end;

initialization
  RegisterTest(TMenuFunctionTests);

end.
