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

initialization
  RegisterTest(TMenuFunctionTests);

end.
