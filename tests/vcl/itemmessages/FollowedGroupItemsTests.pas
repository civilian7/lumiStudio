/// <summary>ItemIndex of the radio groups (and the check group's focused item) stays with its item, as a list box's.</summary>
unit FollowedGroupItemsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Data.DB,
  Data.MemoryDataSet,
  Vcl.Items,
  Vcl.CheckControls,
  Vcl.CheckGroup,
  Vcl.RadioGroup,
  Vcl.DataControls;
{$ENDREGION}

type
  TFocusedCheckGroup = class(TCheckGroup)
  public
    property FocusIndex;
  end;

  TFollowedGroupItemsTests = class(TTestCase)
  private
    FHost: TForm;
    FChanges: Integer;
    FTable: TMemoryDataSet;
    FSource: TDataSource;
    procedure Changed(ASender: TObject);
    procedure OpenTable;
    { the same steps on each group; AIndexOf answers its index }
    procedure Follows(AItems: TItems; const AIndexOf: TFunc<Integer>; const AName: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RadioGroup_Follows;
    procedure RadioButtonGroup_Follows;
    procedure RadioButtonGroup_ButtonsAgree;
    procedure CheckGroup_FocusFollows;
    procedure IndexBeforeTheItems;
    procedure DbRadioGroup_FollowsAndWritesNothing;
    procedure DbRadioGroup_ItemsAfterTheRecord;
  end;

implementation

procedure TFollowedGroupItemsTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
  FChanges := 0;
end;

procedure TFollowedGroupItemsTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TFollowedGroupItemsTests.Changed(ASender: TObject);
begin
  Inc(FChanges);
end;

procedure TFollowedGroupItemsTests.OpenTable;
begin
  FTable := TMemoryDataSet.Create(FHost);
  FTable.FieldDefs.Add('Color', ftWideString, 20);
  FTable.CreateDataSet;
  FTable.AppendRecord(['b']);
  FTable.AppendRecord(['c']);
  FTable.First;
  FSource := TDataSource.Create(FHost);
  FSource.DataSet := FTable;
end;

procedure TFollowedGroupItemsTests.Follows(AItems: TItems; const AIndexOf: TFunc<Integer>; const AName: string);
begin
  { d c b a, b chosen (2) }
  Chk.AreEqual(2, AIndexOf(), AName + ': start');
  AItems.Insert(0);
  Chk.AreEqual(3, AIndexOf(), AName + ': inserted above');
  AItems.Delete(0);
  Chk.AreEqual(2, AIndexOf(), AName + ': deleted above');
  AItems.Delete(3);
  Chk.AreEqual(2, AIndexOf(), AName + ': deleted below');
  AItems[2].Index := 0;
  Chk.AreEqual(0, AIndexOf(), AName + ': moved');
  AItems.Exchange(0, 1);
  Chk.AreEqual(1, AIndexOf(), AName + ': exchanged');
  AItems.SortByCaption;
  Chk.AreEqual(0, AIndexOf(), AName + ': sorted');
  AItems.BeginUpdate;
  AItems.Delete(0);
  AItems.Add('z');
  Chk.AreEqual(-1, AIndexOf(), AName + ': deleted, the update still open');
  AItems.EndUpdate;
  Chk.AreEqual(-1, AIndexOf(), AName + ': deleted');
  Chk.AreEqual(0, FChanges, AName + ': nobody chose anything');
end;

procedure TFollowedGroupItemsTests.RadioGroup_Follows;
begin
  var Group := TRadioGroup.Create(FHost);
  Group.Parent := FHost;
  for var Text in TArray<string>.Create('d', 'c', 'b', 'a') do
    Group.Items.Add(Text);
  Group.ItemIndex := 2;
  Group.OnClick := Changed;
  Follows(Group.Items, function: Integer begin Result := Group.ItemIndex; end, 'TRadioGroup');
end;

procedure TFollowedGroupItemsTests.RadioButtonGroup_Follows;
begin
  var Group := TRadioButtonGroup.Create(FHost);
  Group.Parent := FHost;
  for var Text in TArray<string>.Create('d', 'c', 'b', 'a') do
    Group.Items.Add(Text);
  Group.ItemIndex := 2;
  Group.OnChange := Changed;
  Follows(Group.Items, function: Integer begin Result := Group.ItemIndex; end, 'TRadioButtonGroup');
end;

procedure TFollowedGroupItemsTests.RadioButtonGroup_ButtonsAgree;
begin
  var Group := TRadioButtonGroup.Create(FHost);
  Group.Parent := FHost;
  for var Text in TArray<string>.Create('a', 'b', 'c') do
    Group.Items.Add(Text);
  Group.ItemIndex := 1;
  Group.Items.Delete(0);
  Chk.AreEqual('b', TRadioButton(Group.Controls[0]).Caption);
  Chk.IsTrue(TRadioButton(Group.Controls[0]).Checked, 'b');
  Chk.IsFalse(TRadioButton(Group.Controls[1]).Checked, 'c');
  Group.Items.Delete(0);
  Chk.IsFalse(TRadioButton(Group.Controls[0]).Checked, 'none is chosen');
end;

procedure TFollowedGroupItemsTests.CheckGroup_FocusFollows;
begin
  var Group := TFocusedCheckGroup.Create(FHost);
  Group.Parent := FHost;
  for var Text in TArray<string>.Create('d', 'c', 'b', 'a') do
    Group.Items.Add(Text);
  Group.FocusIndex := 2;
  Group.OnClick := Changed;
  Follows(Group.Items, function: Integer begin Result := Group.FocusIndex; end, 'TCheckGroup');
end;

procedure TFollowedGroupItemsTests.IndexBeforeTheItems;
begin
  var Group := TRadioGroup.Create(FHost);
  Group.Parent := FHost;
  Group.ItemIndex := 1;
  Group.Items.BeginUpdate;
  Group.Items.Add('a');
  Group.Items.Add('b');
  Group.Items.EndUpdate;
  Chk.AreEqual(1, Group.ItemIndex, 'the item that came to that place');
  Group.Items.Insert(0);
  Chk.AreEqual(2, Group.ItemIndex, 'and it is followed');
end;

procedure TFollowedGroupItemsTests.DbRadioGroup_FollowsAndWritesNothing;
begin
  OpenTable;
  var Group := TDBRadioGroup.Create(FHost);
  Group.Parent := FHost;
  for var Text in TArray<string>.Create('a', 'b', 'c') do
    Group.Items.Add(Text);
  Group.DataField := 'Color';
  Group.DataSource := FSource;
  Chk.AreEqual(1, Group.ItemIndex);
  Group.OnChange := Changed;
  Group.Items.Delete(0);
  Chk.AreEqual(0, Group.ItemIndex);
  Group.Items.Delete(0);
  Chk.AreEqual(-1, Group.ItemIndex, 'c is not taken for b');
  Chk.IsTrue(FTable.State = dsBrowse, 'no edit began');
  Chk.AreEqual(0, FChanges);
  FTable.Next;
  Chk.AreEqual(0, Group.ItemIndex, 'c');
  FTable.Prior;
  Chk.AreEqual('b', FTable.Fields[0].AsString);
end;

procedure TFollowedGroupItemsTests.DbRadioGroup_ItemsAfterTheRecord;
begin
  OpenTable;
  var Group := TDBRadioGroup.Create(FHost);
  Group.Parent := FHost;
  Group.DataField := 'Color';
  Group.DataSource := FSource;
  for var Text in TArray<string>.Create('a', 'b') do
    Group.Items.Add(Text);
  Chk.AreEqual(1, Group.ItemIndex, 'the field''s value, found when its item came');
  Group.Items.Clear;
  Chk.AreEqual(-1, Group.ItemIndex);
  for var Text in TArray<string>.Create('c', 'a', 'b') do
    Group.Items.Add(Text);
  Chk.AreEqual(2, Group.ItemIndex, 'filled again');
  Chk.IsTrue(FTable.State = dsBrowse);
end;

initialization
  RegisterTests([TFollowedGroupItemsTests]);

end.
