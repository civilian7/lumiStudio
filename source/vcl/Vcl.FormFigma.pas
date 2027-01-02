unit Vcl.FormFigma;

{ A form - a running one, or one on the designer - as the JSON the Figma plugin in data\figma reads (.lumifigma.json): a tree of frames, one a control,
  with what a drawing of it needs - place and size in the form's own units (96 DPI), kind, texts and font. Figma's own file format is not
  public, and its SVG import does not keep texts well, so a plugin makes the layers. }

interface

{$REGION 'uses'}
uses
  Vcl.Base.Controls;
{$ENDREGION}

{ AForm and the named controls it owns, and a frame's as Frame1.Edit1, as JSON; non-visual components are left out }
function FormAsFigmaJson(AForm: TControl): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.StrUtils,
  System.TypInfo,
  System.Json;
{$ENDREGION}

{ how the plugin draws a class: by the first name in its chain of ancestors that it knows }
function KindOf(AControl: TControl): string;
const
  Kinds: array[0..22] of array[0..1] of string = (
    ('ScrollBox', 'scroll'),
    ('Label', 'label'), ('DBText', 'label'), ('CheckBox', 'check'), ('RadioButton', 'radio'), ('Switch', 'check'),
    ('Button', 'button'), ('ComboBox', 'combo'), ('DateTimePicker', 'combo'), ('Memo', 'memo'), ('Edit', 'input'),
    ('ListBox', 'list'), ('ListView', 'list'), ('TreeView', 'list'), ('Grid', 'grid'), ('Navigator', 'navigator'),
    ('PageControl', 'pages'), ('TabSheet', 'page'), ('GroupBox', 'group'), ('Splitter', 'splitter'),
    ('Image', 'image'), ('Chart', 'image'), ('Panel', 'panel'));
begin
  var Current: TClass := AControl.ClassType;
  while Assigned(Current) and (Current <> TControl) do
  begin
    var Name := string(Current.ClassName);
    for var Pair in Kinds do
      if ContainsStr(Name, Pair[0]) then
        Exit(Pair[1]);
    Current := Current.ClassParent;
  end;
  Result := 'box';
end;

{ The name AControl has in the export: its own for a control of AForm, 'Frame1.Edit1' for one a frame on the form
  declares; '' for what a control makes inside itself and for a designer's tile }
function NameIn(AForm, AControl: TControl): string;
begin
  Result := AControl.Name;
  var Owner := AControl.Owner;
  if (Result = '') or (Owner = AForm) then
    Exit;
  { a frame's control is a published field of the frame }
  if (Owner is TControl) and (Owner.FieldAddress(Result) <> nil) then
  begin
    var Outer := NameIn(AForm, TControl(Owner));
    if Outer <> '' then
      Exit(Outer + '.' + Result);
  end;
  Result := '';
end;

function TextProperty(AInstance: TObject; const AName: string): string;
begin
  Result := '';
  var Info := GetPropInfo(AInstance, AName);
  if Assigned(Info) and (Info^.PropType^.Kind in [tkUString, tkAString, tkLString, tkWString]) then
    Result := GetStrProp(AInstance, Info);
end;

function ObjectProperty(AInstance: TObject; const AName: string): TObject;
begin
  Result := nil;
  var Info := GetPropInfo(AInstance, AName);
  if Assigned(Info) and (Info^.PropType^.Kind = tkClass) then
    Result := GetObjectProp(AInstance, Info);
end;

{ the caption as it shows: without the access key's '&' }
function Shown(const ACaption: string): string;
begin
  Result := ACaption.Replace('&&', #1, [rfReplaceAll]).Replace('&', '', [rfReplaceAll]).Replace(#1, '&', [rfReplaceAll]);
end;

{ what a list, combo or grid holds that a drawing shows: items, or the columns' titles and widths }
procedure AddContent(ANode: TJsonObject; AControl: TControl);
begin
  var Columns := ObjectProperty(AControl, 'Columns');
  if Columns is TCollection then
  begin
    var List := TJsonArray.Create;
    for var I := 0 to TCollection(Columns).Count - 1 do
    begin
      var Column := TCollection(Columns).Items[I];
      var Title := TextProperty(Column, 'Title');
      var Part := ObjectProperty(Column, 'Title');
      if Assigned(Part) then
        Title := TextProperty(Part, 'Caption');
      if Title = '' then
        Title := TextProperty(Column, 'Caption');
      if Title = '' then
        Title := TextProperty(Column, 'DataField');
      var Item := TJsonObject.Create;
      Item.S['title'] := Title;
      Item.I['width'] := if GetPropInfo(Column, 'Width') <> nil then GetOrdProp(Column, 'Width') else 100;
      List.Add(Item);
    end;
    ANode.A['columns'] := List;
  end;
  var Items := ObjectProperty(AControl, 'Items');
  if Items is TStrings then
  begin
    var List := TJsonArray.Create;
    for var Line in TStrings(Items) do
      List.Add(Line);
    ANode.A['items'] := List;
  end;
end;

procedure AddChildren(AForm: TControl; AInto: TJsonArray; AParent: TControl; AX, AY: Single); forward;

function NodeOf(AForm, AControl: TControl; AX, AY: Single): TJsonObject;
begin
  Result := TJsonObject.Create;
  Result.S['name'] := NameIn(AForm, AControl);
  Result.S['class'] := string(AControl.ClassName);
  Result.S['kind'] := KindOf(AControl);
  Result.I['x'] := Round(AControl.Left + AX);
  Result.I['y'] := Round(AControl.Top + AY);
  Result.I['width'] := Round(AControl.Width);
  Result.I['height'] := Round(AControl.Height);
  Result.B['visible'] := AControl.Visible;
  Result.B['enabled'] := AControl.Enabled;

  var Caption := TextProperty(AControl, 'Caption');
  if Caption = '' then
    Caption := TextProperty(AControl, 'Text');
  Result.S['text'] := Shown(Caption);
  var Hint := TextProperty(AControl, 'TextHint');
  if Hint <> '' then
    Result.S['placeholder'] := Hint;
  if GetPropInfo(AControl, 'Checked') <> nil then
    Result.B['checked'] := GetOrdProp(AControl, 'Checked') <> 0;
  var Alignment := GetPropInfo(AControl, 'Alignment');
  if Assigned(Alignment) and (Alignment^.PropType^.Kind = tkEnumeration) then
    Result.S['align'] := GetEnumProp(AControl, Alignment);

  var Font := ObjectProperty(AControl, 'Font');
  if Assigned(Font) then
  begin
    var Item := TJsonObject.Create;
    Item.S['name'] := TextProperty(Font, 'Name');
    { points, as pixels at 96 DPI }
    var Points := if GetPropInfo(Font, 'Size') <> nil then GetOrdProp(Font, 'Size') else 9;
    Item.I['size'] := Round(Abs(Points) * 96 / 72);
    Item.B['bold'] := (GetPropInfo(Font, 'Style') <> nil) and ContainsText(GetSetProp(Font, 'Style'), 'fsBold');
    Result.O['font'] := Item;
  end;
  AddContent(Result, AControl);

  var Children := TJsonArray.Create;
  AddChildren(AForm, Children, AControl, 0, 0);
  Result.A['children'] := Children;
end;

{ the form's own controls in AParent, back to front; what a control makes inside itself (a scroll box's area) is
  passed through }
procedure AddChildren(AForm: TControl; AInto: TJsonArray; AParent: TControl; AX, AY: Single);
begin
  for var I := 0 to AParent.ChildCount - 1 do
  begin
    var Child := AParent.Children[I];
    if NameIn(AForm, Child) <> '' then
      AInto.Add(NodeOf(AForm, Child, AX, AY))
    else
      AddChildren(AForm, AInto, Child, AX + Child.Left, AY + Child.Top);
  end;
end;

function FormAsFigmaJson(AForm: TControl): string;
begin
  var Doc := autofree TJsonObject.Create;
  Doc.I['lumiFigma'] := 1;
  var Root := TJsonObject.Create;
  Root.S['name'] := AForm.Name;
  Root.S['text'] := Shown(TextProperty(AForm, 'Caption'));
  Root.I['width'] := Round(AForm.Width);
  Root.I['height'] := Round(AForm.Height);
  var Children := TJsonArray.Create;
  AddChildren(AForm, Children, AForm, 0, 0);
  Root.A['children'] := Children;
  Doc.O['form'] := Root;
  Result := Doc.ToJSON(False);
end;

end.
