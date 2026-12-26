{ The height of a list box's heading rows (AddGroupHeader): a full row, for the text it shows - a separator alone is thin. }
unit ListHeadingTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ListBox;
{$ENDREGION}

type
  TListHeadingTests = class(TTestCase)
  private
    FHost: TForm;
    FList: TListBox;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Heading_IsAFullRow;
    procedure Heading_KeepsItsOwnHeight;
    procedure Heading_WithADescriptionIsOneRow;
    procedure Separator_StaysThin;
    procedure AutoSize_HasRoomForTheHeadings;
    procedure Scroll_ReachesTheLastItem;
  end;

implementation

procedure TListHeadingTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 300, 300);
  FList := TListBox.Create(FHost);
  FList.Parent := FHost;
  FList.SetBounds(0, 0, 200, 200);
  FList.ShowHeader := False;
  FList.ItemHeight := 24;
end;

procedure TListHeadingTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TListHeadingTests.Heading_IsAFullRow;
begin
  FList.AddGroupHeader('Heading');
  FList.Items.Add('item');
  Chk.AreEqual(0, FList.ItemAtY(20), 'the lower part of the heading');
  Chk.AreEqual(1, FList.ItemAtY(24 + 12), 'the item under it');
end;

procedure TListHeadingTests.Heading_KeepsItsOwnHeight;
begin
  FList.AddGroupHeader('Heading').Height := 40;
  FList.Items.Add('item');
  Chk.AreEqual(0, FList.ItemAtY(36));
  Chk.AreEqual(1, FList.ItemAtY(48));
end;

{ a heading draws its caption alone: no lines are kept for a text it does not show }
procedure TListHeadingTests.Heading_WithADescriptionIsOneRow;
begin
  FList.AddGroupHeader('Heading').Description := 'one<br>two';
  FList.Items.Add('item');
  Chk.AreEqual(1, FList.ItemAtY(24 + 12));
end;

procedure TListHeadingTests.Separator_StaysThin;
begin
  FList.AddSeparator;
  FList.Items.Add('item');
  Chk.AreEqual(0, FList.ItemAtY(4));
  Chk.AreEqual(1, FList.ItemAtY(20));
end;

procedure TListHeadingTests.AutoSize_HasRoomForTheHeadings;
begin
  FList.Items.Add('one');
  FList.Items.Add('two');
  FList.AutoSize;
  var Plain := FList.Height;
  FList.Items.Clear;
  FList.AddGroupHeader('Heading');
  FList.Items.Add('two');
  FList.AutoSize;
  Chk.AreEqual(Plain, FList.Height);
end;

procedure TListHeadingTests.Scroll_ReachesTheLastItem;
begin
  for var I := 1 to 10 do
  begin
    FList.AddGroupHeader('Heading ' + IntToStr(I));
    FList.Items.Add('item ' + IntToStr(I));
  end;
  { the scroll range is worked out with a window (shown for a moment) }
  FHost.Show;
  FList.SelectedIndex := FList.Items.Count - 1;
  FList.EnsureItemVisible(FList.Items.Count - 1);
  Chk.AreEqual(FList.Items.Count - 1, FList.ItemAtY(FList.ClientHeight - 12), 'the last row at the end of the list');
end;

initialization
  RegisterTest(TListHeadingTests);

end.
