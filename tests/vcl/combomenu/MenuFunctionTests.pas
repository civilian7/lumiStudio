/// <summary>Vcl.Menus' functions that make menu items in code, called as Delphi code calls them.</summary>
unit MenuFunctionTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  Vcl.Forms,
  Vcl.Menus;
{$ENDREGION}

type
  TMenuFunctionTests = class(TTestCase)
  private
    FClicked: TObject;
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
  end;

implementation

procedure TMenuFunctionTests.ItemClick(Sender: TObject);
begin
  FClicked := Sender;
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
      NewPopupMenu(nil, 'M', if I = 0 then paRight else paLeft, I = 0, []).Free;
    except
      on EArgumentException do
        Inc(Refused);
    end;
  AssertEquals(2, Refused);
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
