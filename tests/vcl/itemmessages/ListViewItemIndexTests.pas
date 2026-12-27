/// <summary>ItemIndex of a list view: the first chosen item. SelectedIndex: the item the keyboard is on.</summary>
unit ListViewItemIndexTests;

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
  Vcl.ListView;
{$ENDREGION}

type
  TOwnView = class(TListView);

  TListViewItemIndexTests = class(TTestCase)
  private
    FHost: TForm;
    FView: TOwnView;
    procedure Click(AItem: Integer; AShift: TShiftState);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure One_IsTheSelectedIndex;
    procedure Many_IsTheFirstChosen;
    procedure Form_HasTheSelectedIndexOnly;
  end;

implementation

procedure TListViewItemIndexTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
  FView := TOwnView.Create(FHost);
  FView.Parent := FHost;
  FView.SetBounds(0, 0, 300, 300);
  FView.Columns.Add.Width := 200;
  for var I := 0 to 4 do
    FView.Items.Add('item ' + IntToStr(I));
end;

procedure TListViewItemIndexTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TListViewItemIndexTests.Click(AItem: Integer; AShift: TShiftState);
begin
  var Row := FView.ItemRect(AItem);
  FView.MouseDown(mbLeft, AShift + [ssLeft], Row.Left + 20, (Row.Top + Row.Bottom) div 2);
  FView.MouseUp(mbLeft, AShift, Row.Left + 20, (Row.Top + Row.Bottom) div 2);
end;

procedure TListViewItemIndexTests.One_IsTheSelectedIndex;
begin
  Chk.AreEqual(-1, FView.ItemIndex);
  Chk.IsNull(FView.Selected);
  FView.ItemIndex := 2;
  Chk.AreEqual(2, FView.SelectedIndex);
  FView.SelectedIndex := 3;
  Chk.AreEqual(3, FView.ItemIndex);
  FView.Items.Delete(3);
  Chk.AreEqual(-1, FView.ItemIndex);
end;

procedure TListViewItemIndexTests.Many_IsTheFirstChosen;
begin
  FView.MultiSelect := True;
  FHost.Show;
  Click(3, []);
  Click(1, [ssCtrl]);
  Chk.AreEqual(1, FView.ItemIndex);
  Click(1, [ssCtrl]);
  Chk.AreEqual(1, FView.SelectedIndex, 'the keyboard is on the one let go');
  Chk.AreEqual(3, FView.ItemIndex, 'the chosen one');
  Chk.AreEqual('item 3', FView.Selected.Caption, 'and that is the one to delete');
  Click(3, [ssCtrl]);
  Chk.AreEqual(-1, FView.ItemIndex, 'nothing chosen');
  Chk.IsNull(FView.Selected);
  Click(0, [ssCtrl]);
  Click(4, [ssCtrl]);
  FView.ItemIndex := 2;
  Chk.AreEqual(1, FView.SelectedCount, 'that one only');
end;

procedure TListViewItemIndexTests.Form_HasTheSelectedIndexOnly;
begin
  FView.ItemIndex := 1;
  var Binary := autofree TMemoryStream.Create;
  var Text := autofree TStringStream.Create('');
  Binary.WriteComponent(FView);
  Binary.Position := 0;
  ObjectBinaryToText(Binary, Text);
  Chk.Contains(Text.DataString, 'SelectedIndex = 1');
  Chk.IsFalse(Text.DataString.Contains('ItemIndex'));
end;

initialization
  RegisterTests([TListViewItemIndexTests]);

end.
