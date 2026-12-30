{ A list view's check boxes changed by the user: Space on the selected row, a click on the box; what code sets is silent. }
unit ListViewCheckTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ListView;
{$ENDREGION}

type
  TKeyList = class(TListView)
  public
    procedure Press(AKey: Word);
  end;

  TListViewCheckTests = class(TTestCase)
  private
    FHost: TForm;
    FList: TKeyList;
    FTold: string;
    procedure ItemChecked(ASender: TObject; AIndex: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Space_ChecksTheSelectedRow;
    procedure Space_WithoutBoxesDoesNothing;
    procedure Space_WithoutASelectionDoesNothing;
    procedure Code_IsSilent;
  end;

implementation

procedure TKeyList.Press(AKey: Word);
begin
  KeyDown(AKey, []);
end;

procedure TListViewCheckTests.SetUp;
begin
  FTold := '';
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 300, 300);
  FList := TKeyList.Create(FHost);
  FList.Parent := FHost;
  FList.SetBounds(0, 0, 200, 200);
  FList.ViewStyle := lvsReport;
  FList.ShowCheckBoxes := True;
  FList.Columns.Add('Name', 150);
  FList.Items.Add('one');
  FList.Items.Add('two');
  FList.OnItemChecked := ItemChecked;
end;

procedure TListViewCheckTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TListViewCheckTests.ItemChecked(ASender: TObject; AIndex: Integer);
begin
  FTold := FTold + IntToStr(AIndex) + (if FList.Items[AIndex].Checked then '+' else '-');
end;

procedure TListViewCheckTests.Space_ChecksTheSelectedRow;
begin
  FList.SelectedIndex := 1;
  FList.Press(VK_SPACE);
  Chk.IsTrue(FList.Items[1].Checked, 'checked');
  FList.Press(VK_SPACE);
  Chk.IsFalse(FList.Items[1].Checked, 'unchecked');
  Chk.IsFalse(FList.Items[0].Checked, 'the other row');
  Chk.AreEqual('1+1-', FTold, 'told');
end;

procedure TListViewCheckTests.Space_WithoutBoxesDoesNothing;
begin
  FList.ShowCheckBoxes := False;
  FList.SelectedIndex := 0;
  FList.Press(VK_SPACE);
  Chk.IsFalse(FList.Items[0].Checked);
  Chk.AreEqual('', FTold);
end;

procedure TListViewCheckTests.Space_WithoutASelectionDoesNothing;
begin
  FList.SelectedIndex := -1;
  FList.Press(VK_SPACE);
  Chk.AreEqual('', FTold);
end;

procedure TListViewCheckTests.Code_IsSilent;
begin
  FList.Items[0].Checked := True;
  Chk.AreEqual('', FTold);
end;

initialization
  RegisterTest(TListViewCheckTests);

end.
