/// <summary>Tabs, lists, windows, text formats, addresses and the changes of a data set, by actions.</summary>
unit ProgramActionTests;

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
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ActionList,
  Vcl.ActionTargets,
  Vcl.StdActns,
  Vcl.ExtActns,
  Vcl.ListActns,
  Vcl.DialogActns,
  Vcl.AppActns,
  Vcl.BarActns,
  Vcl.DBActns,
  Vcl.PageControl,
  Vcl.ListBox,
  Vcl.ComboBox,
  Vcl.ListView,
  Vcl.Forms;
{$ENDREGION}

type
  TProgramActionTests = class(TTestCase)
  private
    FForm: TForm;
    FOpened: string;
    FChosen: Integer;
    FCount: Integer;
    procedure Opens(Sender: TObject; const AAddress: string; var AHandled: Boolean);
    procedure Chose(Sender: TObject; AIndex: Integer);
    procedure CountWanted(Sender: TObject; var ACount: Integer);
    procedure ItemWanted(Sender: TObject; AIndex: Integer; var ACaption, AIconName: string; var AImageIndex: Integer);
    function NewList(ATop: Integer; const AItems: array of string): TListBox;
    function TextOf(AList: TListBox): string;
    function ListAction(ACommand: TListCommand; AFrom, ATo: TControl): TListAction;
    function NewChild(const AName: string): TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  public
    procedure RunBare; override;
  published
    procedure Tabs_NextAndPrior;
    procedure Tabs_Wrap;
    procedure List_Copies;
    procedure List_Moves;
    procedure List_Deletes;
    procedure List_ToAnotherKind;
    procedure List_SelectsAll;
    procedure StaticList_FillsAndFollows;
    procedure VirtualList_AsksAgain;
    procedure Window_NextPriorClose;
    procedure Window_NoChildren_IsDimmed;
    procedure Internet_OnlyWebAddresses;
    procedure Internet_MailIsEncoded;
    procedure Programs_AreThereWithoutAControl;
    procedure Captions_AllThere;
    procedure Record_Reverts;
    procedure Change_IsUndone;
  end;

implementation

procedure TProgramActionTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, 'Tabs_NextAndPrior,Tabs_Wrap,List_Copies,List_Moves,List_Deletes,List_ToAnotherKind,' +
    'Internet_OnlyWebAddresses,Internet_MailIsEncoded,List_SelectsAll,StaticList_FillsAndFollows,VirtualList_AsksAgain,Window_NextPriorClose,Window_NoChildren_IsDimmed') then
    inherited RunBare;
end;

procedure TProgramActionTests.SetUp;
begin
  FOpened := '';
  FChosen := -2;
  FCount := 2;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
end;

procedure TProgramActionTests.TearDown;
begin
  Vcl.Forms.Application.SetMainForm(nil);
  FreeAndNil(FForm);
end;

procedure TProgramActionTests.Opens(Sender: TObject; const AAddress: string; var AHandled: Boolean);
begin
  FOpened := AAddress;
  AHandled := True;
end;

procedure TProgramActionTests.Chose(Sender: TObject; AIndex: Integer);
begin
  FChosen := AIndex;
end;

procedure TProgramActionTests.CountWanted(Sender: TObject; var ACount: Integer);
begin
  ACount := FCount;
end;

procedure TProgramActionTests.ItemWanted(Sender: TObject; AIndex: Integer; var ACaption, AIconName: string;
  var AImageIndex: Integer);
begin
  ACaption := 'item ' + IntToStr(AIndex);
end;

function TProgramActionTests.NewList(ATop: Integer; const AItems: array of string): TListBox;
begin
  Result := TListBox.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(10, ATop, 200, 100);
  for var Item in AItems do
    Result.Items.Add(Item);
end;

function TProgramActionTests.TextOf(AList: TListBox): string;
begin
  Result := '';
  for var I := 0 to AList.Items.Count - 1 do
    Result := Result + (if I = 0 then '' else ',') + AList.Items[I].Caption;
end;

function TProgramActionTests.ListAction(ACommand: TListCommand; AFrom, ATo: TControl): TListAction;
begin
  Result := TListAction.Create(FForm);
  Result.Command := ACommand;
  Result.Control := AFrom;
  Result.Destination := ATo;
  Result.Confirm := False;
end;

procedure TProgramActionTests.Tabs_NextAndPrior;
begin
  var Pages := TPageControl.Create(FForm);
  Pages.Parent := FForm;
  Pages.SetBounds(0, 0, 400, 300);
  for var I := 0 to 3 do
    Pages.AddTab('page ' + IntToStr(I));
  Pages.Pages[2].TabVisible := False;
  FForm.Show;
  Pages.TabIndex := 0;
  var Next := TTabAction.Create(FForm);
  Next.Command := tcNext;
  var Prior := TTabAction.Create(FForm);
  Prior.Command := tcPrior;
  Prior.Update;
  Chk.IsFalse(Prior.Enabled, 'nothing before the first');
  Chk.IsTrue(Next.Execute);
  Chk.AreEqual(1, Pages.TabIndex);
  Chk.IsTrue(Next.Execute);
  Chk.AreEqual(3, Pages.TabIndex, 'the hidden one is passed');
  Next.Update;
  Chk.IsFalse(Next.Enabled, 'nothing after the last');
  Chk.IsTrue(Prior.Execute);
  Chk.AreEqual(1, Pages.TabIndex);
end;

procedure TProgramActionTests.Tabs_Wrap;
begin
  var Pages := TPageControl.Create(FForm);
  Pages.Parent := FForm;
  for var I := 0 to 2 do
    Pages.AddTab('page ' + IntToStr(I));
  FForm.Show;
  Pages.TabIndex := 2;
  var Next := TTabAction.Create(FForm);
  Next.Command := tcNext;
  Next.Control := Pages;
  Next.Wrap := True;
  Chk.IsTrue(Next.Execute);
  Chk.AreEqual(0, Pages.TabIndex);
end;

procedure TProgramActionTests.List_Copies;
begin
  var From := NewList(10, ['a', 'b', 'c']);
  var Target := NewList(150, ['z']);
  From.Items[1].Hint := 'about b';
  From.Items[1].Tag := 7;
  FForm.Show;
  From.ItemIndex := 1;
  Chk.IsTrue(ListAction(lcCopy, From, Target).Execute);
  Chk.AreEqual('a,b,c', TextOf(From));
  Chk.AreEqual('z,b', TextOf(Target));
  Chk.AreEqual('about b', Target.Items[1].Hint);
  Chk.AreEqual(7, Integer(Target.Items[1].Tag));
  var Alone := ListAction(lcCopy, From, nil);
  Alone.Update;
  Chk.IsFalse(Alone.Enabled, 'nowhere to copy to');
end;

procedure TProgramActionTests.List_Moves;
begin
  var From := NewList(10, ['a', 'b', 'c']);
  From.MultiSelect := True;
  var Target := NewList(150, []);
  FForm.Show;
  From.Selected[0] := True;
  From.Selected[2] := True;
  Chk.IsTrue(ListAction(lcMove, From, Target).Execute);
  Chk.AreEqual('b', TextOf(From));
  Chk.AreEqual('a,c', TextOf(Target));
end;

procedure TProgramActionTests.List_Deletes;
begin
  var List := NewList(10, ['a', 'b', 'c']);
  FForm.Show;
  List.ItemIndex := -1;
  var Action := ListAction(lcDelete, List, nil);
  Action.Update;
  Chk.IsFalse(Action.Enabled, 'nothing is selected');
  List.ItemIndex := 1;
  Chk.IsTrue(Action.Execute);
  Chk.AreEqual('a,c', TextOf(List));
end;

procedure TProgramActionTests.List_ToAnotherKind;
begin
  var From := NewList(10, ['a', 'b']);
  var View := TListView.Create(FForm);
  View.Parent := FForm;
  View.SetBounds(220, 10, 200, 100);
  FForm.Show;
  From.ItemIndex := 1;
  Chk.IsTrue(ListAction(lcMove, From, View).Execute);
  Chk.AreEqual('a', TextOf(From));
  Chk.AreEqual(1, View.Items.Count);
  Chk.AreEqual('b', View.Items[0].Caption);
  View.ItemIndex := 0;
  Chk.IsTrue(ListAction(lcMove, View, From).Execute);
  Chk.AreEqual('a,b', TextOf(From));
  Chk.AreEqual(0, View.Items.Count);
end;

procedure TProgramActionTests.List_SelectsAll;
begin
  var List := NewList(10, ['a', 'b', 'c']);
  FForm.Show;
  var All := ListAction(lcSelectAll, List, nil);
  All.Update;
  Chk.IsFalse(All.Enabled, 'one at a time');
  List.MultiSelect := True;
  Chk.IsTrue(All.Execute);
  Chk.AreEqual(3, Integer(Length(List.SelectedIndices)));
  Chk.IsTrue(ListAction(lcClearSelection, List, nil).Execute);
  Chk.AreEqual(0, Integer(Length(List.SelectedIndices)));
end;

procedure TProgramActionTests.StaticList_FillsAndFollows;
begin
  var Action := TStaticListAction.Create(FForm);
  Action.Items.Add('one');
  Action.Items.Add('two');
  Action.OnItemSelected := Chose;
  var Combo := TComboBox.Create(FForm);
  Combo.Parent := FForm;
  Combo.SetBounds(220, 10, 150, 26);
  var List := NewList(10, []);
  Combo.Action := Action;
  List.Action := Action;
  FForm.Show;
  Action.Update;
  Chk.AreEqual(2, Combo.Items.Count);
  Chk.AreEqual('one,two', TextOf(List));
  Combo.ItemIndex := 1;
  Action.Update;
  Chk.AreEqual(1, Action.ItemIndex);
  Chk.AreEqual(1, List.ItemIndex, 'the other one follows');
  Chk.AreEqual(1, FChosen);
  Action.Items.Add('three');
  Action.Update;
  Chk.AreEqual(3, Combo.Items.Count);
end;

procedure TProgramActionTests.VirtualList_AsksAgain;
begin
  var Action := TVirtualListAction.Create(FForm);
  Action.OnGetItemCount := CountWanted;
  Action.OnGetItem := ItemWanted;
  var List := NewList(10, []);
  List.Action := Action;
  FForm.Show;
  Action.Update;
  Chk.AreEqual('item 0,item 1', TextOf(List));
  FCount := 3;
  Action.Update;
  Chk.AreEqual('item 0,item 1,item 2', TextOf(List));
end;

function TProgramActionTests.NewChild(const AName: string): TForm;
begin
  Result := TForm.CreateNew(FForm);
  Result.Caption := AName;
  Result.FormStyle := fsMDIChild;
  Result.Visible := True;
end;

procedure TProgramActionTests.Window_NextPriorClose;
begin
  Vcl.Forms.Application.SetMainForm(FForm);
  FForm.FormStyle := fsMDIForm;
  FForm.Show;
  var First := NewChild('first');
  var Second := NewChild('second');
  Chk.IsTrue(FForm.ActiveMDIChild = Second);
  for var Command in [wnNext, wnPrior] do
  begin
    var Before := FForm.ActiveMDIChild;
    var Action := TWindowAction.Create(FForm);
    Action.Command := Command;
    Chk.IsTrue(Action.Execute);
    Chk.IsTrue(FForm.ActiveMDIChild <> Before, 'another one is active');
  end;
  for var Command in [wnCascade, wnTileHorizontal, wnTileVertical, wnMinimizeAll, wnArrange] do
  begin
    var Action := TWindowAction.Create(FForm);
    Action.Command := Command;
    Chk.IsTrue(Action.Execute, TWindowAction.CommandCaption(Command));
  end;
  Chk.IsTrue((First.WindowState = wsMinimized) and (Second.WindowState = wsMinimized));
  var Close := TWindowAction.Create(FForm);
  Close.Command := wnClose;
  Chk.IsTrue(Close.Execute);
end;

procedure TProgramActionTests.Window_NoChildren_IsDimmed;
begin
  Vcl.Forms.Application.SetMainForm(FForm);
  FForm.Show;
  var Action := TWindowAction.Create(FForm);
  Action.Command := wnCascade;
  Action.Update;
  Chk.IsFalse(Action.Execute);
end;

procedure TProgramActionTests.Internet_OnlyWebAddresses;
begin
  var Action := TInternetAction.Create(FForm);
  FForm.Show;
  Action.Command := iaBrowseURL;
  Action.OnOpenAddress := Opens;
  Action.Update;
  Chk.IsFalse(Action.Execute, 'no address');
  Action.URL := 'file:///C:/Windows/notepad.exe';
  Action.Execute;
  Chk.AreEqual('', FOpened, 'a program is no web address');
  Action.URL := 'https://example.com/a?b=1';
  Chk.IsTrue(Action.Execute);
  Chk.AreEqual('https://example.com/a?b=1', FOpened);
end;

procedure TProgramActionTests.Internet_MailIsEncoded;
begin
  var Action := TInternetAction.Create(FForm);
  FForm.Show;
  Action.Command := iaSendMail;
  Action.OnOpenAddress := Opens;
  Action.Recipient := 'someone@example.com';
  Action.Subject := 'a & b?cc=other@example.com';
  Action.Body := 'one' + #13#10 + 'two';
  Chk.IsTrue(Action.Execute);
  Chk.AreEqual('mailto:someone@example.com?subject=a%20%26%20b%3Fcc%3Dother%40example.com&body=one%0D%0Atwo', FOpened);
end;

{ nothing of them is run: the dialogs, the programs and the end of this one }
procedure TProgramActionTests.Programs_AreThereWithoutAControl;
begin
  for var Command := flOpen to High(TFileCommand) do
  begin
    var Action := TFileAction.Create(FForm);
    Action.Command := Command;
    Chk.IsTrue(Action.HandlesTarget(Vcl.Forms.Application), Action.Caption);
    Chk.IsFalse(Action.HandlesTarget(FForm), Action.Caption);
  end;
  for var Command := dgOpenPicture to High(TDialogCommand) do
  begin
    var Action := TDialogAction.Create(FForm);
    Action.Command := Command;
    Chk.IsTrue(Action.HandlesTarget(Vcl.Forms.Application), Action.Caption);
  end;
  Chk.IsFalse(TFileAction.Create(FForm).HandlesTarget(Vcl.Forms.Application), 'no command');
end;

procedure TProgramActionTests.Captions_AllThere;
begin
  for var Command := Succ(Low(TWindowCommand)) to High(TWindowCommand) do
    Chk.IsTrue(TWindowAction.CommandCaption(Command) <> '');
  for var Command := Succ(Low(TFileCommand)) to High(TFileCommand) do
    Chk.IsTrue(TFileAction.CommandCaption(Command) <> '');
  for var Command := Succ(Low(TFormatCommand)) to High(TFormatCommand) do
    Chk.IsTrue(TFormatAction.CommandCaption(Command) <> '');
  for var Command := Succ(Low(TListCommand)) to High(TListCommand) do
    Chk.IsTrue(TListAction.CommandCaption(Command) <> '');
  for var Command := Succ(Low(THelpCommand)) to High(THelpCommand) do
    Chk.IsTrue(THelpAction.CommandCaption(Command) <> '');
  Chk.IsTrue(TBarCustomizeAction.Create(FForm).Caption <> '');
  Chk.IsTrue(TDownloadAction.Create(FForm).Caption <> '');
end;

function NewTable(AOwner: TComponent): TMemoryDataSet;
begin
  Result := TMemoryDataSet.Create(AOwner);
  Result.AddField('Id', ftInteger);
  Result.AddField('Name', ftWideString, 20);
  Result.Open;
  Result.AppendRecord([1, 'one']);
  Result.AppendRecord([2, 'two']);
  Result.MergeChangeLog;
  Result.First;
end;

function DataAction(AOwner: TComponent; ATable: TDataSet; ACommand: TDataSetCommand): TDataSetAction;
begin
  Result := TDataSetAction.Create(AOwner);
  Result.DataSource := TDataSource.Create(AOwner);
  Result.DataSource.DataSet := ATable;
  Result.Command := ACommand;
  Result.Confirm := False;
end;

procedure TProgramActionTests.Record_Reverts;
begin
  var Table := NewTable(FForm);
  var Action := DataAction(FForm, Table, daRevertRecord);
  Action.Update;
  Chk.IsFalse(Action.Enabled, 'not changed');
  for var I := 1 to 2 do
  begin
    Table.Edit;
    Table.FieldByName('Name').AsString := 'changed';
    Table.Post;
    Table.Next;
  end;
  Table.First;
  Chk.IsTrue(Action.Execute);
  Chk.AreEqual('one', Table.FieldByName('Name').AsString);
  Table.Next;
  Chk.AreEqual('changed', Table.FieldByName('Name').AsString, 'only the current one');
end;

procedure TProgramActionTests.Change_IsUndone;
begin
  var Table := NewTable(FForm);
  var Action := DataAction(FForm, Table, daUndoChange);
  Action.Update;
  Chk.IsFalse(Action.Enabled, 'nothing to undo');
  Table.Edit;
  Table.FieldByName('Name').AsString := 'changed';
  Table.Post;
  Table.Last;
  Table.Delete;
  Chk.AreEqual(1, Table.RecordCount);
  Chk.IsTrue(Action.Execute);
  Chk.AreEqual(2, Table.RecordCount, 'the deleted one is back');
  Chk.IsTrue(Action.Execute);
  Table.First;
  Chk.AreEqual('one', Table.FieldByName('Name').AsString);
  Action.Update;
  Chk.IsFalse(Action.Enabled);
end;

initialization
  RegisterTest(TProgramActionTests);

end.
