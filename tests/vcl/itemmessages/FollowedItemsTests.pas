/// <summary>The chosen item stays the chosen one while the items around it come, go and move.</summary>
unit FollowedItemsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ListBox,
  Vcl.ComboBox;
{$ENDREGION}

type
  TFollowedItemsTests = class(TTestCase)
  private
    FHost: TForm;
    FList: TListBox;
    FCombo: TComboBox;
    FEvents: Integer;
    procedure Counted(ASender: TObject);
    { the number is AItem's, by the property and the message }
    procedure IsOn(const AText: string; const AWhat: string);
    procedure Picked(const AValue: string; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure List_Items;
    procedure List_ManyInOneUpdate;
    procedure List_TheChosenOneGoes;
    procedure List_ManyChosen;
    procedure List_Sorted;
    procedure List_StaysWhereItIsScrolled;
    procedure Combo_Items;
    procedure Combo_MoveKeepsTheValue;
    procedure Combo_TheChosenOneGoes;
    procedure Combo_TypedTextStays;
  end;

implementation

function ByCaptionDown(AFirst, ASecond: TCollectionItem): Integer;
begin
  Result := CompareStr(TListItem(ASecond).Caption, TListItem(AFirst).Caption);
end;

procedure TFollowedItemsTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
  FList := TListBox.Create(FHost);
  FList.Parent := FHost;
  FList.SetBounds(0, 0, 100, 100);
  FList.Strings.CommaText := 'a,b,c,d,e';
  FList.SelectedIndex := 2;
  FCombo := TComboBox.Create(FHost);
  FCombo.Parent := FHost;
  { the names are the same: only the number tells one from another }
  for var I := 0 to 4 do
    FCombo.AddItem('Kim', IntToStr(I));
  FCombo.ItemIndex := 2;
  FEvents := 0;
  FCombo.OnChange := Counted;
end;

procedure TFollowedItemsTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TFollowedItemsTests.Counted(ASender: TObject);
begin
  Inc(FEvents);
end;

procedure TFollowedItemsTests.IsOn(const AText: string; const AWhat: string);
begin
  Chk.AreEqual(AText, if FList.SelectedIndex < 0 then '' else FList.Items[FList.SelectedIndex].Caption, AWhat);
  Chk.AreEqual(FList.SelectedIndex, Integer(SendMessage(FList.Handle, LB_GETCURSEL, 0, 0)), AWhat + ': the message');
end;

procedure TFollowedItemsTests.Picked(const AValue: string; const AWhat: string);
begin
  Chk.AreEqual(AValue, FCombo.SelectedValue, AWhat);
end;

procedure TFollowedItemsTests.List_Items;
begin
  FList.Items.Delete(0);
  IsOn('c', 'one before it deleted');
  Chk.AreEqual(1, FList.SelectedIndex);
  FList.Items.Delete(3);
  IsOn('c', 'one after it deleted');
  TListItem(FList.Items.Insert(0)).Caption := 'new';
  IsOn('c', 'one inserted before it');
  FList.Items.Move(FList.SelectedIndex, 0);
  IsOn('c', 'itself moved');
  FList.Items.Exchange(0, 2);
  IsOn('c', 'exchanged');
  Chk.AreEqual(2, FList.SelectedIndex);
  FList.Items.Sort(ByCaptionDown);
  IsOn('c', 'sorted');
  FList.Items[FList.SelectedIndex].Index := 3;
  IsOn('c', 'by Index');
end;

procedure TFollowedItemsTests.List_ManyInOneUpdate;
begin
  FList.Items.BeginUpdate;
  try
    FList.Items.Delete(0);
    IsOn('c', 'in the middle of it');
    TListItem(FList.Items.Insert(0)).Caption := 'x';
    TListItem(FList.Items.Insert(0)).Caption := 'y';
    FList.Items.Exchange(1, 3);
  finally
    FList.Items.EndUpdate;
  end;
  IsOn('c', 'after it');
end;

procedure TFollowedItemsTests.List_TheChosenOneGoes;
begin
  FList.Items.Delete(2);
  IsOn('', 'not the next one');
  FList.SelectedIndex := 1;
  FList.Items[1].Free;
  IsOn('', 'freed');
  FList.SelectedIndex := 0;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    FList.Items.Add('other');
  finally
    FList.Items.EndUpdate;
  end;
  IsOn('', 'another list');
end;

procedure TFollowedItemsTests.List_ManyChosen;
begin
  FList.MultiSelect := True;
  FList.Selected[1] := True;
  FList.Selected[3] := True;
  SendMessage(FList.Handle, LB_SETANCHORINDEX, 1, 0);
  FList.Items.Delete(0);
  Chk.IsTrue(FList.Selected[0] and FList.Selected[2] and not FList.Selected[1], 'the same ones');
  IsOn('d', 'the row of the keyboard');
  Chk.AreEqual(0, Integer(SendMessage(FList.Handle, LB_GETANCHORINDEX, 0, 0)), 'the start of a range');
  FList.Items.Exchange(0, 3);
  Chk.AreEqual(3, Integer(SendMessage(FList.Handle, LB_GETANCHORINDEX, 0, 0)));
end;

procedure TFollowedItemsTests.List_Sorted;
begin
  FList.Sorted := True;
  FList.Items.Add('aa');
  FList.Strings.Add('ab');
  IsOn('c', 'added in their places');
  Chk.AreEqual(4, FList.SelectedIndex);
end;

{ as Win32's: the number of the first row in sight does not change }
procedure TFollowedItemsTests.List_StaysWhereItIsScrolled;
begin
  for var I := 1 to 40 do
    FList.Items.Add(IntToStr(I));
  SendMessage(FList.Handle, LB_SETTOPINDEX, 10, 0);
  FList.Items.Delete(0);
  Chk.AreEqual(10, Integer(SendMessage(FList.Handle, LB_GETTOPINDEX, 0, 0)), 'Items');
  FList.Strings.Delete(0);
  Chk.AreEqual(10, Integer(SendMessage(FList.Handle, LB_GETTOPINDEX, 0, 0)), 'Strings');
end;

procedure TFollowedItemsTests.Combo_Items;
begin
  FCombo.Items.Delete(0);
  Picked('2', 'one before it deleted');
  FCombo.Items.Insert(0, 'Kim');
  Picked('2', 'one inserted before it');
  FCombo.Items.Exchange(2, 4);
  Picked('2', 'exchanged');
  Chk.AreEqual(4, FCombo.ItemIndex);
  FCombo.Items.Add('Ahn');
  TStringList(FCombo.Items).Sort;
  Picked('2', 'sorted');
  Chk.AreEqual(0, FEvents, 'the same item: nothing to tell');
end;

procedure TFollowedItemsTests.Combo_MoveKeepsTheValue;
begin
  FCombo.Items.Move(2, 0);
  Picked('2', 'itself moved');
  Chk.AreEqual(0, FCombo.ItemIndex);
  FCombo.Items.Move(4, 0);
  Picked('2', 'another one moved before it');
  Chk.AreEqual('4', FCombo.Item[0].Value);
  Chk.AreEqual(1, FCombo.ItemIndex);
end;

procedure TFollowedItemsTests.Combo_TheChosenOneGoes;
begin
  FCombo.Items.Delete(2);
  Chk.AreEqual(-1, FCombo.ItemIndex, 'not the next of that name');
  Chk.AreEqual('', FCombo.Text);
  Chk.AreEqual(0, FEvents);
end;

procedure TFollowedItemsTests.Combo_TypedTextStays;
begin
  FCombo.Style := cbsDropDown;
  FCombo.Text := 'Park';
  FCombo.Items.Delete(2);
  Chk.AreEqual('Park', FCombo.Text);
end;

initialization
  RegisterTests([TFollowedItemsTests]);

end.
