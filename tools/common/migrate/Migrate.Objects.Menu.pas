unit Migrate.Objects.Menu;

{ menus: a TMenuItem is an item of its menu here, not a component }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, LumiDfm, Migrate.Objects, Migrate.Objects.FinishesEdit;
{$ENDREGION}

type
  TMenuCase = class(TObjectCase)
  public
    function Takes(AMenu: TDfmObject; AForm: TFormContext): Boolean; override;
    procedure Convert(AMenu: TDfmObject; AForm: TFormContext); override;
  end;

  { Delphi's menu is above what the form's sizes are about, a TMenuBar is the first control in it: the form is higher by
    it, and what stands on the form is as much lower }
  TMenuRoomCase = class(TObjectCase)
  public
    function Takes(AForm: TDfmObject; AContext: TFormContext): Boolean; override;
    procedure Convert(AForm: TDfmObject; AContext: TFormContext); override;
  end;

  { one menu }
  TMenuReading = class
  private
    FForm: TFormContext;
    { the menu has an image list of its own; an item of it has a picture in the form's }
    FHasImages, FHasShapes: Boolean;
    function MenuItem(AItem: TDfmObject): TDfmValue;
    procedure ReadMenu(AMenu: TDfmObject);
  end;

const
  ItemProperties: array[0..12] of string = ('Action', 'Caption', 'Checked', 'Default', 'Enabled', 'GroupIndex', 'Hint', 'ImageIndex', 'RadioItem', 'AutoCheck',
    'Tag', 'Visible', 'OnClick');

{ Delphi's TShortCut: a virtual key in the low byte, Shift $2000, Ctrl $4000, Alt $8000 }
function ShortCutText(ACode: Integer): string;
begin
  var Key := ACode and $FF;
  var Name := case Key of
    8: 'BkSp'; 9: 'Tab'; 13: 'Enter'; 27: 'Esc'; 32: 'Space'; 33: 'PgUp'; 34: 'PgDn'; 35: 'End'; 36: 'Home'; 37: 'Left';
    38: 'Up'; 39: 'Right'; 40: 'Down'; 45: 'Ins'; 46: 'Del'; 106: 'Num *'; 107: 'Num +'; 109: 'Num -'; 111: 'Num /';
    187: '+'; 188: ','; 189: '-'; 190: '.'; 191: '/'
    else if (Key in [48..57]) or (Key in [65..90]) then string(Char(Key)) else if Key in [112..135] then 'F' + IntToStr(Key - 111)
      else if Key in [96..105] then 'Num ' + IntToStr(Key - 96) else '';
  if Name = '' then
    Exit('');
  Result := (if (ACode and $2000) <> 0 then 'Shift+' else '') + (if (ACode and $4000) <> 0 then 'Ctrl+' else '') +
    (if (ACode and $8000) <> 0 then 'Alt+' else '') + Name;
end;

function TMenuReading.MenuItem(AItem: TDfmObject): TDfmValue;
begin
  Result := TDfmValue.Create(dvItem);
  FForm.Speak(AItem.Name);
  for var Item in AItem.Properties do
    { without a list of the menu's the number says nothing }
    if SameText(Item.Name, 'ImageIndex') and not FHasImages then
      Inc(FForm.Dropped)
    else if IsIn(Item.Name, ItemProperties) then
    begin
      Result.Properties.Add(TDfmProperty.Create(Item.Name, TDfmValue.Create(Item.Value.Kind, Item.Value.Text), Item.Line));
      Inc(FForm.Carried);
    end
    else if SameText(Item.Name, 'ShortCut') and (Item.Value.Kind = dvNumber) then
    begin
      var Text := ShortCutText(StrToIntDef(Item.Value.Text, 0));
      if Text <> '' then
        Result.Properties.Add(TDfmProperty.Create('Shortcut', TDfmValue.Create(dvText, Text), Item.Line))
      else if Item.Value.Text <> '0' then
        FForm.ToDo(Item.Line, 'TMenuItem.ShortCut', 'a key with no name: ' + Item.Value.Text);
    end
    { a picture of its own, in the form's image list as a button's is; an item with a number in the menu's list shows that }
    else if SameText(Item.Name, 'Bitmap.Data') and (Item.Value.Kind = dvBinary) then
    begin
      if FHasImages and (AItem.Number('ImageIndex', -1) >= 0) then
        Inc(FForm.Dropped)
      else
      begin
        var Index := if FHasImages then -1 else FForm.GlyphIndex(Item.Value.Data);
        if Index >= 0 then
        begin
          FHasShapes := True;
          Result.Properties.Add(TDfmProperty.Create('ImageIndex', TDfmValue.Create(dvNumber, IntToStr(Index)), Item.Line));
          Inc(FForm.Carried);
        end
        else
          FForm.ToDo(Item.Line, 'TMenuItem.Bitmap', 'the picture of an item: IconName, or ImageIndex in the Images of its menu');
      end;
    end
    { letters to press that a menu here never makes up }
    else if not IsIn(Item.Name, ['AutoHotkeys', 'AutoLineReduction']) then
      FForm.ToDo(Item.Line, 'TMenuItem.' + Item.Name, 'a menu item has no ' + Item.Name);
  SayFinishesEdit(FForm, AItem, 'OnClick', 'TMenuItem', Result.Properties);
  if AItem.Name <> '' then
  begin
    Result.Properties.Add(TDfmProperty.Create('Name', TDfmValue.Create(dvText, AItem.Name), AItem.Line));
    { a separator is seldom named in code: its field goes without a word }
    var Caption := AItem.Find('Caption');
    if (Caption = nil) or not Caption.IsWord('-') then
      FForm.Check(AItem.Line, 'TMenuItem', 'an item of its menu, not a field of the form');
  end;
  if AItem.Children.Count > 0 then
  begin
    var Items := TDfmValue.Create(dvCollection);
    for var Child in AItem.Children do
      Items.Items.Add(MenuItem(Child));
    Result.Properties.Add(TDfmProperty.Create('Items', Items, AItem.Line));
  end;
end;

procedure TMenuReading.ReadMenu(AMenu: TDfmObject);
begin
  var Images := AMenu.Find('Images');
  FHasImages := Assigned(Images) and (Images.Kind = dvName) and FForm.HasComponent(Images.Text);
  var Items := TDfmValue.Create(dvCollection);
  for var Item in AMenu.Children do
    Items.Items.Add(MenuItem(Item));
  AMenu.Children.Clear;
  for var I := AMenu.Properties.Count - 1 downto 0 do
    if not SameText(AMenu.Properties[I].Name, 'OnPopup') and not (FHasImages and SameText(AMenu.Properties[I].Name, 'Images')) then
    begin
      FForm.Speak(AMenu.Name);
      if not IsIn(AMenu.Properties[I].Name, ['Left', 'Top', 'AutoHotkeys', 'AutoLineReduction', 'MenuAnimation', 'TrackButton', 'OwnerDraw', 'AutoPopup', 'ParentBiDiMode']) then
        FForm.ToDo(AMenu.Properties[I].Line, AMenu.TypeName + '.' + AMenu.Properties[I].Name, 'a menu has no ' + AMenu.Properties[I].Name);
      AMenu.Properties.Delete(I);
    end;
  if FForm.Descends(AMenu.TypeName, 'TMainMenu') then
  begin
    { a menu bar is a control on the form, not a component it names }
    FForm.Speak(AMenu.Name);
    { Delphi's class, which the table makes a TMenuBar: a library may have a TMenuBar of its own, which is not meant }
    AMenu.TypeName := 'TMainMenu';
    AMenu.Properties.Insert(0, TDfmProperty.Create('Align', TDfmValue.Create(dvName, 'alTop'), AMenu.Line));
    FForm.Check(AMenu.Line, 'TMainMenu', 'a TMenuBar, a control at the top of the form: the form is higher by it, and its controls are lower');
  end;
  if FHasShapes then
    AMenu.Properties.Add(TDfmProperty.Create('Images', TDfmValue.Create(dvName, FForm.GlyphList), AMenu.Line));
  if Items.Items.Count > 0 then
    AMenu.Properties.Add(TDfmProperty.Create('Items', Items, AMenu.Line))
  else
    Items.Free;
end;

function TMenuCase.Takes(AMenu: TDfmObject; AForm: TFormContext): Boolean;
begin
  Result := (AMenu.Kind = doObject) and (AForm.Descends(AMenu.TypeName, 'TPopupMenu') or AForm.Descends(AMenu.TypeName, 'TMainMenu') or
    SameText(AMenu.TypeName, 'TPopupActionBar'));
end;

procedure TMenuCase.Convert(AMenu: TDfmObject; AForm: TFormContext);
begin
  var Reading := autofree TMenuReading.Create;
  Reading.FForm := AForm;
  Reading.ReadMenu(AMenu);
end;

const
  { TMenuBar's height at 96 pixels per inch }
  BarHeight = 26;

{ the place of the form's menu among its children; -1: it has none, or its base has it }
function MenuOf(AForm: TDfmObject): Integer;
begin
  var Menu := AForm.Find('Menu');
  if Assigned(Menu) and (Menu.Kind = dvName) then
    for var I := 0 to AForm.Children.Count - 1 do
      if (AForm.Children[I].Kind = doObject) and SameText(AForm.Children[I].Name, Menu.Text) then
        Exit(I);
  Result := -1;
end;

function TMenuRoomCase.Takes(AForm: TDfmObject; AContext: TFormContext): Boolean;
begin
  Result := MenuOf(AForm) >= 0;
end;

procedure TMenuRoomCase.Convert(AForm: TDfmObject; AContext: TFormContext);

  procedure Add(AObject: TDfmObject; const AName: string; ARoom: Integer);
  begin
    var Value := AObject.Find(AName);
    if Assigned(Value) and (Value.Kind = dvNumber) then
      Value.Text := IntToStr(AObject.Number(AName, 0) + ARoom);
  end;

begin
  var Room := BarHeight * AForm.Number('PixelsPerInch', 96) div 96;
  Add(AForm, 'ClientHeight', Room);
  for var Child in AForm.Children do
    Add(Child, 'Top', Room);
  { controls at the top go one under the other as they are made }
  AForm.Children.Move(MenuOf(AForm), 0);
end;

initialization
  RegisterObject(omTree, 100, TMenuCase.Create);
  RegisterObject(omForm, 100, TMenuRoomCase.Create);
end.
