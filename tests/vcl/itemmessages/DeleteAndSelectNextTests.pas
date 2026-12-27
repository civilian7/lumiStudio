/// <summary>DeleteAndSelectNext of the list box and the list view: a Delete button pressed again and again.</summary>
unit DeleteAndSelectNextTests;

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
  Vcl.ListBox,
  Vcl.ListView;
{$ENDREGION}

type
  TDeleteAndSelectNextTests = class(TTestCase)
  private
    FHost: TForm;
    FSelects: Integer;
    procedure ListSelected(ASender: TObject; AIndex: Integer);
    procedure ViewSelected(ASender: TObject);
    function NewList(const ATexts: string): TListBox;
    function NewView(const ATexts: TArray<string>): TListView;
    { the chosen item's text, '' when there is none }
    function Chosen(AList: TListBox): string; overload;
    function Chosen(AView: TListView): string; overload;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure List_AgainAndAgain;
    procedure List_NothingChosen;
    procedure List_RowsThatCannotBeChosen;
    procedure List_ManyChosen;
    procedure List_ManyWithNoneBelow;
    procedure List_Virtual;
    procedure View_AgainAndAgain;
    procedure View_ManyChosen;
    procedure View_Grouped;
  end;

implementation

procedure TDeleteAndSelectNextTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
  FSelects := 0;
end;

procedure TDeleteAndSelectNextTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TDeleteAndSelectNextTests.ListSelected(ASender: TObject; AIndex: Integer);
begin
  Inc(FSelects);
end;

procedure TDeleteAndSelectNextTests.ViewSelected(ASender: TObject);
begin
  Inc(FSelects);
end;

function TDeleteAndSelectNextTests.NewList(const ATexts: string): TListBox;
begin
  Result := TListBox.Create(FHost);
  Result.Parent := FHost;
  Result.SetBounds(0, 0, 100, 200);
  Result.Strings.CommaText := ATexts;
end;

function TDeleteAndSelectNextTests.NewView(const ATexts: TArray<string>): TListView;
begin
  Result := TListView.Create(FHost);
  Result.Parent := FHost;
  Result.SetBounds(0, 0, 200, 200);
  Result.ViewStyle := lvsReport;
  Result.Columns.Add('Text', 100);
  for var Text in ATexts do
    Result.Items.Add(Text);
end;

function TDeleteAndSelectNextTests.Chosen(AList: TListBox): string;
begin
  Result := if AList.SelectedIndex >= 0 then AList.Items[AList.SelectedIndex].Caption else '';
end;

function TDeleteAndSelectNextTests.Chosen(AView: TListView): string;
begin
  Result := if AView.SelectedIndex >= 0 then AView.Items[AView.SelectedIndex].Caption else '';
end;

procedure TDeleteAndSelectNextTests.List_AgainAndAgain;
begin
  var List := NewList('a,b,c,d');
  List.OnSelect := ListSelected;
  List.SelectedIndex := 1;
  Chk.AreEqual(1, List.DeleteAndSelectNext);
  Chk.AreEqual('c', Chosen(List), 'the next one');
  List.DeleteAndSelectNext;
  Chk.AreEqual('d', Chosen(List));
  List.DeleteAndSelectNext;
  Chk.AreEqual('a', Chosen(List), 'none below: the one above');
  List.DeleteAndSelectNext;
  Chk.AreEqual(-1, List.SelectedIndex);
  Chk.AreEqual(0, List.Items.Count);
  Chk.AreEqual(0, List.DeleteAndSelectNext, 'an empty list');
  Chk.AreEqual(0, FSelects, 'code chose, not a person');
end;

procedure TDeleteAndSelectNextTests.List_NothingChosen;
begin
  var List := NewList('a,b');
  Chk.AreEqual(0, List.DeleteAndSelectNext);
  Chk.AreEqual(2, List.Items.Count);
  Chk.AreEqual(-1, List.SelectedIndex);
end;

procedure TDeleteAndSelectNextTests.List_RowsThatCannotBeChosen;
begin
  var List := NewList('a,b');
  List.AddSeparator;
  List.AddGroupHeader('more');
  List.Items.Add('off').Enabled := False;
  List.Items.Add('c');
  List.SelectedIndex := 1;
  List.DeleteAndSelectNext;
  Chk.AreEqual('c', Chosen(List));
  List.DeleteAndSelectNext;
  Chk.AreEqual('a', Chosen(List));
end;

procedure TDeleteAndSelectNextTests.List_ManyChosen;
begin
  var List := NewList('a,b,c,d,e');
  List.MultiSelect := True;
  List.Selected[1] := True;
  List.Selected[2] := True;
  List.Selected[4] := True;
  Chk.AreEqual(3, List.DeleteAndSelectNext);
  Chk.AreEqual(2, List.Items.Count);
  Chk.AreEqual('d', Chosen(List), 'after the first of them');
  Chk.IsTrue(List.Selected[1], 'chosen, not only the row of the keys');
  Chk.AreEqual(1, List.SelectedCount);
end;

procedure TDeleteAndSelectNextTests.List_ManyWithNoneBelow;
begin
  var List := NewList('a,b,c');
  List.MultiSelect := True;
  List.Selected[1] := True;
  List.Selected[2] := True;
  List.DeleteAndSelectNext;
  Chk.AreEqual('a', Chosen(List));
  Chk.IsTrue(List.Selected[0]);
  List.DeleteAndSelectNext;
  Chk.AreEqual(0, List.Items.Count);
end;

procedure TDeleteAndSelectNextTests.List_Virtual;
begin
  var List := NewList('');
  List.VirtualCount := 5;
  List.SelectedIndex := 2;
  Chk.AreEqual(0, List.DeleteAndSelectNext, 'it has no items of its own');
  Chk.AreEqual(2, List.SelectedIndex);
end;

procedure TDeleteAndSelectNextTests.View_AgainAndAgain;
begin
  var View := NewView(['a', 'b', 'c']);
  View.SelectedIndex := 1;
  View.OnSelect := ViewSelected;
  Chk.AreEqual(1, View.DeleteAndSelectNext);
  Chk.AreEqual('c', Chosen(View));
  Chk.IsTrue(View.Items[1].Selected);
  Chk.AreEqual(1, FSelects, 'another item is chosen: told once');
  View.DeleteAndSelectNext;
  Chk.AreEqual('a', Chosen(View));
  View.DeleteAndSelectNext;
  Chk.AreEqual(-1, View.SelectedIndex);
  Chk.AreEqual(0, View.DeleteAndSelectNext);
end;

procedure TDeleteAndSelectNextTests.View_ManyChosen;
begin
  var View := NewView(['a', 'b', 'c', 'd', 'e']);
  View.MultiSelect := True;
  View.Items[1].Selected := True;
  View.Items[3].Selected := True;
  Chk.AreEqual(2, View.DeleteAndSelectNext);
  Chk.AreEqual('c', Chosen(View), 'after the first of them');
  Chk.IsFalse(View.Items[0].Selected);
  Chk.IsFalse(View.Items[2].Selected);
end;

procedure TDeleteAndSelectNextTests.View_Grouped;
begin
  { shown: x: a   y: b, c }
  var View := NewView(['a', 'b', 'c']);
  View.Columns.Add('Group', 80);
  View.Items[0].SubItems.Add('x');
  View.Items[1].SubItems.Add('y');
  View.Items[2].SubItems.Add('y');
  View.GroupColumn := 1;
  View.SelectedIndex := 0;
  View.DeleteAndSelectNext;
  Chk.AreEqual('b', Chosen(View), 'over the group''s heading');
end;

initialization
  RegisterTests([TDeleteAndSelectNextTests]);

end.
