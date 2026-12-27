unit ItemsJsonTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  System.Json,
  System.ObjectJson,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.Controls,
  Vcl.Base.Forms,
  Vcl.Forms,
  Vcl.ItemsJson,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.DataControls;
{$ENDREGION}

type
  { the reading both controls share }
  TParseTests = class(TTestCase)
  private
    procedure Refused(const AJson, AMessagePart: string; const AValueKey: string = DefaultValueKey);
  published
    procedure BothShapes;
    procedure KeysAreChosen;
    procedure Numbers_AsWritten;
    procedure Numbers_InStringsAreLeftAlone;
    procedure Numbers_OfAnArray;
    procedure Booleans;
    procedure NullValue_IsEmpty;
    procedure MissingValue_IsTheName;
    procedure MissingValue_OfAChosenKeyRaises;
    procedure MissingName_SaysWhichItem;
    procedure WrongShapes;
  end;

  TControlTests = class(TTestCase)
  protected
    FHost: TForm;
    FEvents: Integer;
    procedure SetUp; override;
    procedure TearDown; override;
    procedure Changed(ASender: TObject);
    procedure ItemEvent(ASender: TObject; AIndex: Integer);
  end;

  TComboJsonTests = class(TControlTests)
  private
    FCombo: TComboBox;
  protected
    procedure SetUp; override;
    procedure RunBare; override;
  published
    procedure Loads;
    procedure LoadsAnArray_AndLeavesIt;
    procedure Selection_IsKeptByValue;
    procedure Selection_IsLetGo;
    procedure Selection_OfTwoWithTheValue;
    procedure Selection_InASortedList;
    procedure WrongJson_ChangesNothing;
    procedure TypedText_Stays;
    procedure PickedText_FollowsTheValue;
    procedure EmptyValue;
    procedure SelectedValue_Chooses;
    procedure SelectedValue_Unknown;
    procedure SelectedValue_OfTwoTheChosenStays;
    procedure SelectByValue_AsBefore;
    procedure LoadedInOnDropDown;
    procedure ManyItems;
  private
    procedure FillOnDropDown(ASender: TObject; AItems: TStrings);
  end;

  TComboLinesTests = class(TControlTests)
  private
    FCombo: TComboBox;
    function Apply(const AJson: string; AOptions: TObjectJsonOptions = []): TJsonProblems;
    function Saved: string;
  protected
    procedure SetUp; override;
  published
    procedure Strings_AsBefore;
    procedure Objects;
    procedure Objects_WithoutAValue;
    procedure Objects_UnknownKey;
    procedure CheckOnly_ChangesNothing;
    procedure Save_PlainLinesAreStrings;
    procedure Save_ValuesComeBack;
    procedure Save_ValuesOverTheSameText;
    procedure Schema_TellsTheKeys;
  end;

  TListJsonTests = class(TControlTests)
  private
    FList: TListBox;
  protected
    procedure SetUp; override;
  published
    procedure Loads;
    procedure Selection_IsKeptByValue;
    procedure Selection_OfAPlainList;
    procedure MultiSelect_AndChecks;
    procedure SortedList;
    procedure WrongJson_ChangesNothing;
    procedure EmptyValue;
    procedure VirtualList_Raises;
    procedure ManyItems;
  end;

  TDBJsonTests = class(TControlTests)
  private
    FTable: TMemoryDataSet;
    FSource: TDataSource;
  protected
    procedure SetUp; override;
  published
    procedure Combo_ListAfterTheRecord;
    procedure Combo_ValueGoneFromTheList;
    procedure ComboEdit_TextIsTheField;
    procedure ListBox_ListAfterTheRecord;
  end;

implementation

const
  Fruits = '[{"name":"Apple","value":"1"},{"name":"Pear","value":"2"},{"name":"Plum","value":"3"}]';
  Renamed = '[{"name":"Plum","value":"3"},{"name":"Green pear","value":"2"}]';
  Others = '[{"name":"Fig","value":"8"},{"name":"Pear","value":"9"}]';

function Parsed(const AJson: string; const ANameKey: string = DefaultNameKey; const AValueKey: string = DefaultValueKey;
  const AIconKey: string = DefaultIconKey): TJsonListItems;
begin
  Result := ParseListItems(AJson, ANameKey, AValueKey, AIconKey);
end;

{$REGION 'TParseTests'}
procedure TParseTests.Refused(const AJson, AMessagePart, AValueKey: string);
begin
  try
    Parsed(AJson, DefaultNameKey, AValueKey);
  except
    on E: EJsonException do
    begin
      if AMessagePart <> '' then
        Chk.Contains(E.Message, AMessagePart, AJson);
      Exit;
    end;
  end;
  Fail('taken: ' + AJson);
end;

procedure TParseTests.BothShapes;
begin
  var Items := Parsed('["가","나"]');
  Chk.AreEqual(2, Length(Items));
  Chk.AreEqual('나', Items[1].Caption);
  Chk.AreEqual('나', Items[1].Value);
  Items := Parsed('[{"name":"가","value":"1","icon":"star","other":[1]}]');
  Chk.AreEqual('가', Items[0].Caption);
  Chk.AreEqual('1', Items[0].Value);
  Chk.AreEqual('star', Items[0].IconName);
  Chk.AreEqual(0, Length(Parsed('[]')));
end;

procedure TParseTests.KeysAreChosen;
begin
  var Items := Parsed('[{"codeName":"가","id":7,"picture":"star","name":"x"}]', 'codeName', 'id', 'picture');
  Chk.AreEqual('가', Items[0].Caption);
  Chk.AreEqual('7', Items[0].Value);
  Chk.AreEqual('star', Items[0].IconName);
end;

procedure TParseTests.Numbers_AsWritten;
begin
  var Items := Parsed('[{"name":"a","value":123456789012345678901234567890},{"name":"b","value":1.50},' +
    '{"name":"c","value":-0.10},{"name":"d","value":9223372036854775807},{"name":"e","value":1e3},{"name":2026,"value":0}]');
  Chk.AreEqual('123456789012345678901234567890', Items[0].Value);
  Chk.AreEqual('1.50', Items[1].Value);
  Chk.AreEqual('-0.10', Items[2].Value);
  Chk.AreEqual('9223372036854775807', Items[3].Value);
  Chk.AreEqual('1e3', Items[4].Value);
  Chk.AreEqual('2026', Items[5].Caption);
end;

procedure TParseTests.Numbers_InStringsAreLeftAlone;
begin
  var Items := Parsed('[{"name":"a \"1.50\" \\","value":1.50},{"name":"-7","value":"007"}]');
  Chk.AreEqual('a "1.50" \', Items[0].Caption);
  Chk.AreEqual('1.50', Items[0].Value);
  Chk.AreEqual('-7', Items[1].Caption);
  Chk.AreEqual('007', Items[1].Value);
end;

procedure TParseTests.Numbers_OfAnArray;
begin
  var Source := autofree TJsonBaseObject.Parse('[{"name":"a","value":1.5},{"name":"b","value":9223372036854775807}]') as TJsonArray;
  var Items := ParseListItems(Source, 'name', 'value', 'icon');
  Chk.AreEqual('1.5', Items[0].Value);
  Chk.AreEqual('9223372036854775807', Items[1].Value);

  { its digits are gone: refused rather than another code }
  var Big := autofree TJsonBaseObject.Parse('[{"name":"a","value":123456789012345678901}]') as TJsonArray;
  try
    ParseListItems(Big, 'name', 'value', 'icon');
  except
    on EJsonException do
      Exit;
  end;
  Fail('a number a Double does not hold was taken');
end;

procedure TParseTests.Booleans;
begin
  var Items := Parsed('[{"name":"yes","value":true},{"name":"no","value":false}]');
  Chk.AreEqual('true', Items[0].Value);
  Chk.AreEqual('false', Items[1].Value);
end;

procedure TParseTests.NullValue_IsEmpty;
begin
  var Items := Parsed('[{"name":"all","value":null,"icon":null}]');
  Chk.AreEqual('', Items[0].Value);
  Chk.AreEqual('', Items[0].IconName);
end;

procedure TParseTests.MissingValue_IsTheName;
begin
  Chk.AreEqual('가', Parsed('[{"name":"가"}]')[0].Value);
end;

procedure TParseTests.MissingValue_OfAChosenKeyRaises;
begin
  Refused('[{"name":"a","id":1},{"name":"b","ID":2}]', '2', 'id');
end;

procedure TParseTests.MissingName_SaysWhichItem;
begin
  Refused('[{"name":"a"},{"name":"b"},{"value":"3"}]', '3', DefaultValueKey);
  Refused('[{"name":"a"},{"name":null}]', '2');
end;

procedure TParseTests.WrongShapes;
begin
  Refused('', '');
  Refused('{"items":[]}', '');
  Refused('["a",', '');
  Refused('["a"] x', '');
  Refused('["a",null]', '2');
  Refused('["a",["b"]]', '2');
  Refused('[{"name":true}]', '1');
  Refused('[{"name":"a","value":{"x":1}}]', '1');
  Refused('[{"name":"a","icon":3}]', '1');
  try
    ParseListItems(TJsonArray(nil), 'name', 'value', 'icon');
  except
    on EJsonException do
      Exit;
  end;
  Fail('nil was taken');
end;
{$ENDREGION}

{$REGION 'TControlTests'}
procedure TControlTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 300, 300);
  FEvents := 0;
end;

procedure TControlTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TControlTests.Changed(ASender: TObject);
begin
  FEvents += 1;
end;

procedure TControlTests.ItemEvent(ASender: TObject; AIndex: Integer);
begin
  FEvents += 1;
end;
{$ENDREGION}

{$REGION 'TComboJsonTests'}
procedure TComboJsonTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, 'LoadedInOnDropDown') then
    inherited RunBare;
end;

procedure TComboJsonTests.SetUp;
begin
  inherited SetUp;
  FCombo := TComboBox.Create(FHost);
  FCombo.Parent := FHost;
  FCombo.OnChange := Changed;
end;

procedure TComboJsonTests.Loads;
begin
  FCombo.LoadFromJson('[{"codeName":"가","id":1,"icon":"star"},{"codeName":"나","id":2}]', 'codeName', 'id');
  Chk.AreEqual(2, FCombo.Count);
  Chk.AreEqual('나', FCombo.Items[1]);
  Chk.AreEqual('2', FCombo.Item[1].Value);
  Chk.AreEqual('star', FCombo.Item[0].IconName);
  Chk.AreEqual(-1, FCombo.ItemIndex);
  FCombo.LoadFromJson('["x"]');
  Chk.AreEqual(1, FCombo.Count);
  Chk.AreEqual('x', FCombo.Item[0].Value);
end;

procedure TComboJsonTests.LoadsAnArray_AndLeavesIt;
begin
  var Source := autofree TJsonBaseObject.Parse(Fruits) as TJsonArray;
  FCombo.LoadFromJson(Source);
  Chk.AreEqual(3, FCombo.Count);
  Chk.AreEqual(3, Source.Count);
end;

procedure TComboJsonTests.Selection_IsKeptByValue;
begin
  FCombo.LoadFromJson(Fruits);
  FCombo.ItemIndex := 1;
  FCombo.LoadFromJson(Renamed);
  Chk.AreEqual(1, FCombo.ItemIndex);
  Chk.AreEqual('2', FCombo.SelectedValue);
  Chk.AreEqual('Green pear', FCombo.Text);
  Chk.AreEqual(0, FEvents);
end;

{ the new list has the name, for another value }
procedure TComboJsonTests.Selection_IsLetGo;
begin
  FCombo.LoadFromJson(Fruits);
  FCombo.ItemIndex := 1;
  FCombo.LoadFromJson(Others);
  Chk.AreEqual(-1, FCombo.ItemIndex);
  Chk.AreEqual('', FCombo.Text);
  Chk.AreEqual(0, FEvents);
end;

procedure TComboJsonTests.Selection_OfTwoWithTheValue;
const
  Twins = '[{"name":"Kim","value":"1"},{"name":"Kim","value":"2"},{"name":"Lee","value":"2"}]';
begin
  FCombo.LoadFromJson(Twins);
  FCombo.ItemIndex := 1;
  FCombo.LoadFromJson(Twins);
  Chk.AreEqual(1, FCombo.ItemIndex, 'the same name');
  FCombo.ItemIndex := 2;
  FCombo.LoadFromJson(Twins);
  Chk.AreEqual(2, FCombo.ItemIndex, 'the same value');
end;

procedure TComboJsonTests.Selection_InASortedList;
begin
  FCombo.Sorted := True;
  FCombo.LoadFromJson('[{"name":"b","value":"1"},{"name":"a","value":"2"}]');
  Chk.AreEqual('a', FCombo.Items[0]);
  FCombo.SelectedValue := '1';
  FCombo.LoadFromJson('[{"name":"c","value":"1"},{"name":"b","value":"3"},{"name":"a","value":"2"}]');
  Chk.AreEqual(2, FCombo.ItemIndex);
  Chk.AreEqual('1', FCombo.SelectedValue);
end;

procedure TComboJsonTests.WrongJson_ChangesNothing;
begin
  FCombo.LoadFromJson(Fruits);
  FCombo.ItemIndex := 1;
  for var Wrong in TArray<string>.Create('[{"name":"a"},', '{}', '', '[{"name":"a"},{"value":"b"}]') do
  begin
    var Raised := False;
    try
      FCombo.LoadFromJson(Wrong);
    except
      on EJsonException do
        Raised := True;
    end;
    Chk.IsTrue(Raised, Wrong);
    Chk.AreEqual(3, FCombo.Count, Wrong);
    Chk.AreEqual(1, FCombo.ItemIndex, Wrong);
    Chk.AreEqual('2', FCombo.SelectedValue, Wrong);
  end;
end;

procedure TComboJsonTests.TypedText_Stays;
begin
  FCombo.Style := csDropDown;
  FCombo.LoadFromJson(Fruits);
  FCombo.Text := 'Quince';
  FCombo.LoadFromJson(Others);
  Chk.AreEqual('Quince', FCombo.Text);
  FCombo.Text := 'Fig';
  FCombo.LoadFromJson(Fruits);
  Chk.AreEqual('Fig', FCombo.Text, 'typed, though the list had it');
end;

procedure TComboJsonTests.PickedText_FollowsTheValue;
begin
  FCombo.Style := csDropDown;
  FCombo.LoadFromJson(Fruits);
  FCombo.ItemIndex := 1;
  FCombo.LoadFromJson(Renamed);
  Chk.AreEqual('Green pear', FCombo.Text);
  FCombo.LoadFromJson(Others);
  Chk.AreEqual('', FCombo.Text);
end;

procedure TComboJsonTests.EmptyValue;
begin
  FCombo.AddItem('All', '', 'star');
  FCombo.ItemIndex := 0;
  Chk.AreEqual('', FCombo.SelectedValue, 'AddItem');
  FCombo.LoadFromJson('[{"name":"One","value":1},{"name":"All","value":null}]');
  Chk.AreEqual(1, FCombo.ItemIndex);
  Chk.AreEqual('', FCombo.SelectedValue);
  FCombo.ItemIndex := 0;
  FCombo.SelectedValue := '';
  Chk.AreEqual(1, FCombo.ItemIndex, 'an item has the empty value');
end;

procedure TComboJsonTests.SelectedValue_Chooses;
begin
  FCombo.LoadFromJson(Fruits);
  FCombo.SelectedValue := '3';
  Chk.AreEqual(2, FCombo.ItemIndex);
  Chk.AreEqual('Plum', FCombo.Text);
  Chk.AreEqual(0, FEvents);
end;

procedure TComboJsonTests.SelectedValue_Unknown;
begin
  FCombo.LoadFromJson(Fruits);
  FCombo.ItemIndex := 1;
  FCombo.SelectedValue := '99';
  Chk.AreEqual(-1, FCombo.ItemIndex);
  Chk.AreEqual('', FCombo.Text);
  FCombo.Style := csDropDown;
  FCombo.Text := 'typed';
  FCombo.SelectedValue := '99';
  Chk.AreEqual('', FCombo.Text);
end;

procedure TComboJsonTests.SelectedValue_OfTwoTheChosenStays;
begin
  FCombo.LoadFromJson('[{"name":"a","value":"1"},{"name":"b","value":"1"}]');
  FCombo.ItemIndex := 1;
  FCombo.SelectedValue := FCombo.SelectedValue;
  Chk.AreEqual(1, FCombo.ItemIndex);
end;

procedure TComboJsonTests.SelectByValue_AsBefore;
begin
  FCombo.LoadFromJson(Fruits);
  FCombo.ItemIndex := 1;
  Chk.IsFalse(FCombo.SelectByValue('99'));
  Chk.AreEqual(1, FCombo.ItemIndex);
  Chk.IsTrue(FCombo.SelectByValue('3'));
  Chk.AreEqual(2, FCombo.ItemIndex);
end;

procedure TComboJsonTests.FillOnDropDown(ASender: TObject; AItems: TStrings);
begin
  FEvents += 1;
  (ASender as TComboBox).LoadFromJson(Fruits);
end;

{ the list is filled by the event that opening it raises, and again while it is open }
procedure TComboJsonTests.LoadedInOnDropDown;
begin
  FHost.Show;
  FCombo.OnFillItems := FillOnDropDown;
  FCombo.DroppedDown := True;
  var Opened := False;
  var Shown := 0;
  var Limit := GetTickCount64 + 5000;
  Vcl.Base.Forms.Queue(
    procedure
    begin
      Opened := FCombo.DroppedDown;
      FCombo.LoadFromJson('["x"]');
      Shown := FCombo.Count;
      FCombo.DroppedDown := False;
    end);
  while (Shown = 0) and (GetTickCount64 < Limit) do
    Application.ProcessMessages;
  Chk.IsTrue(Opened, 'opened');
  Chk.AreEqual(1, Shown, 'the new items, not those of the event');
  Chk.AreEqual(1, FEvents, 'OnFillItems once');
end;

procedure TComboJsonTests.ManyItems;
begin
  var Source := autofree TJsonArray.Create;
  for var I := 1 to 20000 do
  begin
    var Line := Source.AddObject;
    Line.S['name'] := 'item ' + IntToStr(I);
    Line.I['value'] := I;
  end;
  FCombo.LoadFromJson(Source);
  FCombo.ItemIndex := 19999;
  var Started := GetTickCount64;
  FCombo.LoadFromJson(Source.ToJSON);
  Chk.AreEqual('20000', FCombo.SelectedValue);
  Chk.IsTrue(GetTickCount64 - Started < 3000, 'took ' + IntToStr(GetTickCount64 - Started) + ' ms');
end;
{$ENDREGION}

{$REGION 'TComboLinesTests'}
procedure TComboLinesTests.SetUp;
begin
  inherited SetUp;
  FCombo := TComboBox.Create(FHost);
  FCombo.Parent := FHost;
end;

function TComboLinesTests.Apply(const AJson: string; AOptions: TObjectJsonOptions): TJsonProblems;
begin
  var Source := autofree TJsonBaseObject.Parse(AJson) as TJsonObject;
  Result := TObjectJson.Apply(FCombo, Source, AOptions);
end;

function TComboLinesTests.Saved: string;
begin
  var Json := autofree TObjectJson.Save(FCombo);
  Result := if Json.Contains('Items') then Json.A['Items'].ToJSON else '';
end;

procedure TComboLinesTests.Strings_AsBefore;
begin
  Chk.AreEqual(0, Length(Apply('{"Items":["a","b"],"ItemIndex":1}')));
  Chk.AreEqual('b', FCombo.SelectedValue);
  Chk.AreEqual(0, Length(Apply('{"Items":"x\ny"}')));
  Chk.AreEqual('y', FCombo.Items[1]);
  Chk.AreEqual(1, Length(Apply('{"Items":["a",3]}')));
  Chk.AreEqual('y', FCombo.Items[1]);
end;

procedure TComboLinesTests.Objects;
begin
  Chk.AreEqual(0, Length(Apply('{"Items":[{"Caption":"a","Value":"1","IconName":"star"},{"caption":"b","value":"",' +
    '"Enabled":false}],"ItemIndex":0}')));
  Chk.AreEqual(2, FCombo.Count);
  Chk.AreEqual('1', FCombo.SelectedValue);
  Chk.AreEqual('star', FCombo.Item[0].IconName);
  Chk.AreEqual('', FCombo.Item[1].Value);
  Chk.IsFalse(FCombo.ItemEnabled[1]);
end;

procedure TComboLinesTests.Objects_WithoutAValue;
begin
  Apply('{"Items":[{"Caption":"a"}]}');
  Chk.AreEqual('a', FCombo.Item[0].Value);
end;

procedure TComboLinesTests.Objects_UnknownKey;
begin
  var Problems := Apply('{"Items":[{"Caption":"a"},{"Caption":"b","Valu":"1"}]}');
  Chk.AreEqual(1, Length(Problems));
  Chk.AreEqual('Items[1].Valu', Problems[0].Path);
  Chk.AreEqual('Value', Problems[0].Expected);
end;

procedure TComboLinesTests.CheckOnly_ChangesNothing;
begin
  FCombo.Items.Add('x');
  Chk.AreEqual(0, Length(Apply('{"Items":[{"Caption":"a"}]}', [ojCheckOnly])));
  Chk.AreEqual(1, Length(Apply('{"Items":[{"Wrong":"a"}]}', [ojCheckOnly])));
  Chk.AreEqual('x', FCombo.Items[0]);
end;

procedure TComboLinesTests.Save_PlainLinesAreStrings;
begin
  Chk.AreEqual('', Saved);
  FCombo.Items.Add('a');
  FCombo.AddItem('b', 'b');
  Chk.AreEqual('["a","b"]', Saved);
end;

procedure TComboLinesTests.Save_ValuesComeBack;
begin
  FCombo.AddItem('All', '');
  FCombo.AddItem('One', '1', 'star');
  FCombo.Items.Add('plain');
  var Json := autofree TObjectJson.Save(FCombo);
  FCombo.ClearItems;
  Chk.AreEqual(0, Length(TObjectJson.Apply(FCombo, Json)));
  Chk.AreEqual(3, FCombo.Count);
  Chk.AreEqual('', FCombo.Item[0].Value);
  Chk.AreEqual('1', FCombo.Item[1].Value);
  Chk.AreEqual('star', FCombo.Item[1].IconName);
  Chk.AreEqual('plain', FCombo.Item[2].Value);
end;

procedure TComboLinesTests.Save_ValuesOverTheSameText;
begin
  FCombo.AddItem('', '1');
  Chk.AreEqual('[{"Caption":"","Value":"1"}]', Saved);
end;

procedure TComboLinesTests.Schema_TellsTheKeys;
begin
  var Schema := autofree TObjectJson.Schema(FCombo);
  var Lines := Schema.O['properties'].O['Items'];
  Chk.AreEqual('strings', Lines.S['kind']);
  Chk.IsTrue(Lines.O['item'].O['properties'].Contains('Value'));
end;
{$ENDREGION}

{$REGION 'TListJsonTests'}
procedure TListJsonTests.SetUp;
begin
  inherited SetUp;
  FList := TListBox.Create(FHost);
  FList.Parent := FHost;
  FList.OnSelect := ItemEvent;
  FList.OnCheckClick := ItemEvent;
end;

procedure TListJsonTests.Loads;
begin
  FList.AddGroupHeader('old');
  FList.LoadFromJson('[{"codeName":"가","id":1.50,"icon":"star"},"나"]', 'codeName', 'id');
  Chk.AreEqual(2, FList.Items.Count);
  Chk.AreEqual('가', FList.Items[0].Caption);
  Chk.AreEqual('1.50', FList.Items[0].Value);
  Chk.AreEqual('star', FList.Items[0].IconName);
  Chk.AreEqual('나', FList.Items[1].Value);
end;

procedure TListJsonTests.Selection_IsKeptByValue;
begin
  FList.LoadFromJson(Fruits);
  FList.SelectedIndex := 1;
  FList.LoadFromJson(Renamed);
  Chk.AreEqual(1, FList.SelectedIndex);
  Chk.AreEqual('2', FList.SelectedValue);
  FList.LoadFromJson(Others);
  Chk.AreEqual(-1, FList.SelectedIndex);
  Chk.AreEqual(0, FEvents);
end;

procedure TListJsonTests.Selection_OfAPlainList;
begin
  FList.Items.Add('a');
  FList.Items.Add('b');
  FList.SelectedIndex := 1;
  FList.LoadFromJson('["x","b"]');
  Chk.AreEqual(1, FList.SelectedIndex);
  FList.Clear;
  FList.AddItem('All', '');
  FList.SelectedIndex := 0;
  FList.LoadFromJson('[{"name":"One","value":"1"},{"name":"All","value":""}]');
  Chk.AreEqual(1, FList.SelectedIndex, 'an empty value');
end;

procedure TListJsonTests.MultiSelect_AndChecks;
begin
  FList.MultiSelect := True;
  FList.ShowCheckBoxes := True;
  FList.LoadFromJson(Fruits);
  FList.Selected[0] := True;
  FList.Selected[1] := True;
  FList.Items[1].Checked := True;
  FList.Items[0].Checked := True;
  FList.LoadFromJson(Renamed);
  Chk.IsFalse(FList.Selected[0]);
  Chk.IsTrue(FList.Selected[1]);
  Chk.AreEqual(1, FList.SelectedCount);
  Chk.AreEqual(1, FList.CheckedCount);
  Chk.IsTrue(FList.Items[1].Checked);
  Chk.AreEqual(0, FEvents);
end;

procedure TListJsonTests.SortedList;
begin
  FList.Sorted := True;
  FList.LoadFromJson('[{"name":"b","value":"1"},{"name":"a","value":"2"}]');
  Chk.AreEqual('a', FList.Items[0].Caption);
  FList.SelectedValue := '1';
  FList.LoadFromJson('[{"name":"c","value":"1"},{"name":"b","value":"3"},{"name":"a","value":"2"}]');
  Chk.AreEqual(2, FList.SelectedIndex);
  Chk.AreEqual('c', FList.Items[2].Caption);
  FList.AddItem('0', '0');
  Chk.AreEqual('0', FList.Items[0].Caption, 'still sorted');
end;

procedure TListJsonTests.WrongJson_ChangesNothing;
begin
  FList.LoadFromJson(Fruits);
  FList.SelectedIndex := 1;
  FList.Items[2].Checked := True;
  try
    FList.LoadFromJson('[{"name":"a"},{"value":"b"}]');
    Fail('taken');
  except
    on EJsonException do;
  end;
  Chk.AreEqual(3, FList.Items.Count);
  Chk.AreEqual(1, FList.SelectedIndex);
  Chk.IsTrue(FList.Items[2].Checked);
end;

procedure TListJsonTests.EmptyValue;
begin
  FList.LoadFromJson('[{"name":"All","value":""},{"name":"One","value":1}]');
  FList.SelectedIndex := 0;
  FList.LoadFromJson('[{"name":"One","value":1},{"name":"Everything","value":null}]');
  Chk.AreEqual(1, FList.SelectedIndex);
end;

procedure TListJsonTests.VirtualList_Raises;
begin
  FList.VirtualCount := 5;
  try
    FList.LoadFromJson(Fruits);
  except
    on EInvalidOperation do
      Exit;
  end;
  Fail('taken');
end;

procedure TListJsonTests.ManyItems;
begin
  var Source := autofree TJsonArray.Create;
  for var I := 1 to 20000 do
  begin
    var Line := Source.AddObject;
    Line.S['name'] := 'item ' + IntToStr(I);
    Line.I['value'] := I;
  end;
  FList.MultiSelect := True;
  FList.LoadFromJson(Source);
  FList.SelectAll;
  var Started := GetTickCount64;
  FList.LoadFromJson(Source.ToJSON);
  Chk.AreEqual(20000, FList.SelectedCount);
  Chk.IsTrue(GetTickCount64 - Started < 3000, 'took ' + IntToStr(GetTickCount64 - Started) + ' ms');
end;
{$ENDREGION}

{$REGION 'TDBJsonTests'}
procedure TDBJsonTests.SetUp;
begin
  inherited SetUp;
  FTable := TMemoryDataSet.Create(FHost);
  FTable.AddField('Code', ftWideString, 20);
  FTable.Open;
  FTable.AppendRecord(['2']);
  FTable.First;
  FSource := TDataSource.Create(FHost);
  FSource.DataSet := FTable;
end;

procedure TDBJsonTests.Combo_ListAfterTheRecord;
begin
  var Combo := TDBComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.DataSource := FSource;
  Combo.DataField := 'Code';
  Chk.AreEqual(-1, Combo.ItemIndex);
  Combo.LoadFromJson(Fruits);
  Chk.AreEqual('Pear', Combo.Text);
  Chk.IsTrue(FTable.State = dsBrowse, 'the record is not being edited');
end;

procedure TDBJsonTests.Combo_ValueGoneFromTheList;
begin
  var Combo := TDBComboBox.Create(FHost);
  Combo.Parent := FHost;
  Combo.DataSource := FSource;
  Combo.DataField := 'Code';
  Combo.LoadFromJson(Fruits);
  Combo.LoadFromJson(Others);
  Chk.AreEqual(-1, Combo.ItemIndex);
  Combo.SelectedValue := '8';
  Chk.AreEqual('Fig', Combo.Text);
  Chk.IsTrue(FTable.State = dsBrowse);
  Chk.AreEqual('2', FTable.FieldByName('Code').AsString);
end;

procedure TDBJsonTests.ComboEdit_TextIsTheField;
begin
  var Combo := TDBComboEdit.Create(FHost);
  Combo.Parent := FHost;
  Combo.LoadFromJson('["1","2"]');
  Combo.DataSource := FSource;
  Combo.DataField := 'Code';
  Combo.ItemIndex := 1;
  Combo.LoadFromJson('["7"]');
  Chk.AreEqual('2', Combo.Text);
end;

procedure TDBJsonTests.ListBox_ListAfterTheRecord;
begin
  var List := TDBListBox.Create(FHost);
  List.Parent := FHost;
  List.DataSource := FSource;
  List.DataField := 'Code';
  List.LoadFromJson(Fruits);
  Chk.AreEqual(1, List.SelectedIndex);
  Chk.IsTrue(FTable.State = dsBrowse);
end;
{$ENDREGION}

initialization
  RegisterTests([TParseTests, TComboJsonTests, TComboLinesTests, TListJsonTests, TDBJsonTests]);

end.
