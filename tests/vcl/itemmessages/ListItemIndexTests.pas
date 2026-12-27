/// <summary>ItemIndex of the list boxes: SelectedIndex by the name Delphi's code has for it.</summary>
unit ListItemIndexTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ListBox,
  Vcl.DataControls;
{$ENDREGION}

type
  { ported code: a descendant that says ItemIndex and nothing before it }
  TPortedList = class(TListBox)
  public
    function Current: Integer;
    procedure MoveTo(AItem: Integer);
  end;

  TPortedDbList = class(TDBListBox)
  public
    function Current: Integer;
    procedure MoveTo(AItem: Integer);
  end;

  TListItemIndexTests = class(TTestCase)
  private
    FHost: TForm;
    procedure Fill(AList: TCustomListBox);
    procedure IsAt(AList: TCustomListBox; AItem: Integer; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure List_IsTheSelectedIndex;
    procedure CheckList_IsTheSelectedIndex;
    procedure ManyChosen_IsTheRowOfTheKeyboard;
    procedure DbList_FollowsTheField;
    procedure Form_HasTheSelectedIndexOnly;
  end;

implementation

function TPortedList.Current: Integer;
begin
  Result := ItemIndex;
end;

procedure TPortedList.MoveTo(AItem: Integer);
begin
  ItemIndex := AItem;
end;

function TPortedDbList.Current: Integer;
begin
  Result := ItemIndex;
end;

procedure TPortedDbList.MoveTo(AItem: Integer);
begin
  ItemIndex := AItem;
end;

procedure TListItemIndexTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 400, 300);
end;

procedure TListItemIndexTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TListItemIndexTests.Fill(AList: TCustomListBox);
begin
  AList.Parent := FHost;
  AList.SetBounds(10, 10, 150, 200);
  AList.Strings.Add('red');
  AList.Strings.Add('green');
  AList.Strings.Add('blue');
end;

{ the two properties and the message, always the same }
procedure TListItemIndexTests.IsAt(AList: TCustomListBox; AItem: Integer; const AWhat: string);
begin
  Chk.AreEqual(AItem, AList.ItemIndex, AWhat + ': ItemIndex');
  Chk.AreEqual(AItem, AList.SelectedIndex, AWhat + ': SelectedIndex');
  Chk.AreEqual(AItem, Integer(SendMessageW(AList.Handle, LB_GETCURSEL, 0, 0)), AWhat + ': LB_GETCURSEL');
end;

procedure TListItemIndexTests.List_IsTheSelectedIndex;
begin
  var List := TPortedList.Create(FHost);
  Fill(List);
  IsAt(List, -1, 'nothing chosen');
  List.MoveTo(1);
  IsAt(List, 1, 'by ItemIndex');
  Chk.AreEqual(1, List.Current);
  List.SelectedIndex := 2;
  IsAt(List, 2, 'by SelectedIndex');
  SendMessageW(List.Handle, LB_SETCURSEL, 0, 0);
  IsAt(List, 0, 'by LB_SETCURSEL');
  Chk.AreEqual(0, List.Current);
  List.ItemIndex := 3;
  IsAt(List, -1, 'beyond the items');
end;

procedure TListItemIndexTests.CheckList_IsTheSelectedIndex;
begin
  var List := TPortedList.Create(FHost);
  List.ShowCheckBoxes := True;
  Fill(List);
  List.MoveTo(2);
  IsAt(List, 2, 'by ItemIndex');
  Chk.IsFalse(List.Items[2].Checked, 'chosen, not checked');
  List.Items[0].Checked := True;
  IsAt(List, 2, 'a check elsewhere');
end;

procedure TListItemIndexTests.ManyChosen_IsTheRowOfTheKeyboard;
begin
  var List := TPortedList.Create(FHost);
  List.MultiSelect := True;
  Fill(List);
  List.Selected[0] := True;
  List.Selected[2] := True;
  List.MoveTo(1);
  IsAt(List, 1, 'the row, chosen or not');
end;

procedure TListItemIndexTests.DbList_FollowsTheField;
begin
  var Table := TMemoryDataSet.Create(FHost);
  Table.FieldDefs.Add('Color', ftWideString, 20);
  Table.CreateDataSet;
  Table.AppendRecord(['green']);
  Table.AppendRecord(['blue']);
  Table.First;
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;

  var List := TPortedDbList.Create(FHost);
  Fill(List);
  { what the field holds is the item's Value, not its text }
  for var I := 0 to List.Items.Count - 1 do
    List.Items[I].Value := List.Strings[I];
  List.DataField := 'Color';
  List.DataSource := Source;
  IsAt(List, 1, 'the first record');
  Table.Next;
  IsAt(List, 2, 'the next one');
  Chk.AreEqual(2, List.Current);
  List.MoveTo(0);
  IsAt(List, 0, 'by ItemIndex');
end;

procedure TListItemIndexTests.Form_HasTheSelectedIndexOnly;
begin
  var List := TPortedList.Create(FHost);
  Fill(List);
  List.ItemIndex := 1;
  var Binary := autofree TMemoryStream.Create;
  var Text := autofree TStringStream.Create('');
  Binary.WriteComponent(List);
  Binary.Position := 0;
  ObjectBinaryToText(Binary, Text);
  Chk.Contains(Text.DataString, 'SelectedIndex = 1');
  Chk.IsFalse(Text.DataString.Contains('ItemIndex'));
end;

initialization
  RegisterTests([TListItemIndexTests]);

end.
