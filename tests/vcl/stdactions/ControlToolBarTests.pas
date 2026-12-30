/// <summary>TControlToolBar and the default menus: naming the control is all there is to do.</summary>
unit ControlToolBarTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  System.Log,
  System.Json,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ActionTargets,
  Vcl.StdActns,
  Vcl.Bar,
  Vcl.Commands,
  Vcl.ControlCommands,
  Vcl.ControlToolBar,
  Vcl.Grid,
  Vcl.TreeList,
  Vcl.BandGrid,
  Vcl.VerticalGrid,
  Vcl.PivotGrid,
  Vcl.Sheet,
  Vcl.ListView,
  Vcl.LogViewer,
  Vcl.TreeView,
  Vcl.Memo,
  Vcl.Forms;
{$ENDREGION}

type
  { a control of an application: only the contract }
  TOwnControl = class(TCustomControl, ICommandProvider)
  public
    Runs: Integer;
    IsOn: Boolean;
    procedure ListCommands(AList: TControlCommands);
    function ShowsDefaultMenu: Boolean;
  end;

  TControlToolBarTests = class(TTestCase)
  private
    FForm: TForm;
    FBar: TControlToolBar;
    FMenu: TPopupMenu;
    FSeen: string;
    { the item to choose when the menu opens, and whether it was checked }
    FPick: string;
    FWasChecked: Boolean;
    procedure Popup(Sender: TObject);
    function Captions: string;
    procedure Place(AControl: TWinControl);
    function ItemOf(const AId: string): TToolItem;
    procedure Click(const AId: string);
    { what is in the menu of the control; the menu closes at once }
    function MenuOf(AControl: TWinControl; ADefault: TDefaultMenuItems): string;
    function PriceGrid: TGrid;
    procedure CheckKinds(AClass: TWinControlClass; const AIds: array of string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  public
    procedure RunBare; override;
  published
    procedure OwnControl_IsEnough;
    procedure Every_Kind_FillsTheBar;
    procedure Grid_ButtonsWork;
    procedure ListView_ButtonsWork;
    procedure LogView_ButtonsWork;
    procedure LogView_MenuWrapsWords;
    procedure Memo_ShowsOnlyWhatItCanDo;
    procedure Commands_ChooseAndOrder;
    procedure AppButtons_StayBehind;
    procedure Control_IsFreed;
    procedure FormFile_HasNoBuiltButtons;
    procedure Id_Twice_IsAnError;
    procedure Menu_OwnItemsBeforeAndAfter;
    procedure Menu_ItemsAreGoneAfterwards;
    procedure Menu_OfEveryKind;
    procedure Json_Describes;
    procedure Json_RunsGridCommands;
    procedure Json_SaysWhatIsWrong;
    procedure Lambda_FillsAndReads;
    procedure Json_LeavesDangerToTheUser;
    procedure Json_ExportsToAFile;
    procedure Published_ThroughTheAppsCommands;
  end;

implementation

procedure TOwnControl.ListCommands(AList: TControlCommands);
begin
  AList.Add('Run', 'Run it', 'player-play',
    procedure
    begin
      Inc(Runs);
    end,
    function: Boolean
    begin
      Result := Runs < 2;
    end);
  AList.Add('Toggle', 'Toggle', 'check',
    procedure
    begin
      IsOn := not IsOn;
    end, nil,
    function: Boolean
    begin
      Result := IsOn;
    end);
  AList.Add('Rare', 'Rare', '',
    procedure
    begin
      Runs := 100;
    end, nil, nil, []);
end;

function TOwnControl.ShowsDefaultMenu: Boolean;
begin
  Result := True;
end;

procedure TControlToolBarTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, 'OwnControl_IsEnough,Every_Kind_FillsTheBar,Grid_ButtonsWork,ListView_ButtonsWork,' +
    'LogView_ButtonsWork,LogView_MenuWrapsWords,Memo_ShowsOnlyWhatItCanDo,Commands_ChooseAndOrder,AppButtons_StayBehind,Control_IsFreed,' +
    'FormFile_HasNoBuiltButtons,Id_Twice_IsAnError,Menu_OwnItemsBeforeAndAfter,Menu_ItemsAreGoneAfterwards,' +
    'Menu_OfEveryKind,Json_Describes,Json_RunsGridCommands,Json_SaysWhatIsWrong,Lambda_FillsAndReads,Json_LeavesDangerToTheUser,Json_ExportsToAFile,Published_ThroughTheAppsCommands') then
    inherited RunBare;
end;

procedure TControlToolBarTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 500);
  FBar := TControlToolBar.Create(FForm);
  FBar.Parent := FForm;
  FBar.Align := alTop;
  FMenu := TPopupMenu.Create(FForm);
  FMenu.OnPopup := Popup;
  FSeen := '';
end;

procedure TControlToolBarTests.TearDown;
begin
  FreeAndNil(FForm);
end;

{ OnPopup comes before the menu is on the screen: Escape waits in the queue for it }
procedure TControlToolBarTests.Popup(Sender: TObject);
begin
  FSeen := '';
  if FPick <> '' then
    for var I := 0 to FMenu.Items.Count - 1 do
      if FMenu.Items[I].Caption.Replace('&', '') = FPick then
      begin
        FMenu.Items[I].Action.Update;
        FWasChecked := FMenu.Items[I].Checked;
        FMenu.Items[I].Action.Execute;
        Break;
      end;
  for var I := 0 to FMenu.Items.Count - 1 do
    FSeen := FSeen + (if I = 0 then '' else '|') + (if FMenu.Items[I].IsSeparator then '-' else FMenu.Items[I].Caption.Replace('&', ''));
  PostMessage(GetActiveWindow, WM_KEYDOWN, VK_ESCAPE, 0);
end;

procedure TControlToolBarTests.Place(AControl: TWinControl);
begin
  AControl.Parent := FForm;
  AControl.Align := alClient;
  FForm.Show;
  SetActiveWindow(FForm.Handle);
end;

function TControlToolBarTests.Captions: string;
begin
  Result := '';
  for var I := 0 to FBar.Items.Count - 1 do
    Result := Result + (if I = 0 then '' else '|') +
      (if FBar.Items[I].ItemType = tisSeparator then '-' else FBar.Items[I].Caption);
end;

function TControlToolBarTests.ItemOf(const AId: string): TToolItem;
begin
  for var I := 0 to FBar.Items.Count - 1 do
    if Assigned(FBar.Items[I].Action) and (FBar.Items[I].Action = FBar.CommandAction(AId)) then
      Exit(FBar.Items[I]);
  Result := nil;
end;

procedure TControlToolBarTests.Click(const AId: string);
begin
  Chk.IsTrue(Assigned(FBar.CommandAction(AId)), AId);
  Chk.IsTrue(FBar.CommandAction(AId).Execute, AId);
end;

procedure TControlToolBarTests.OwnControl_IsEnough;
begin
  var Own := TOwnControl.Create(FForm);
  Place(Own);
  FBar.Control := Own;
  Chk.AreEqual('Run it|Toggle', Captions);
  Click('Run');
  Click('Run');
  Chk.AreEqual(2, Own.Runs);
  Chk.IsFalse(FBar.CommandAction('Run').Execute, 'it says no');
  Click('Toggle');
  FBar.CommandAction('Toggle').Update;
  Chk.IsTrue(FBar.CommandAction('Toggle').Checked);
end;

procedure TControlToolBarTests.CheckKinds(AClass: TWinControlClass; const AIds: array of string);
begin
  var Control := AClass.Create(FForm);
  try
    Place(Control);
    FBar.Control := Control;
    for var I := Low(AIds) to High(AIds) do
      Chk.IsTrue(Assigned(FBar.CommandAction(AIds[I])), AClass.ClassName + '.' + AIds[I]);
    Chk.IsTrue(FBar.Items.Count > 2, AClass.ClassName);
    { every command can be asked on an empty control }
    for var Id in FBar.CommandIds do
    begin
      FBar.CommandAction(Id).Update;
      Chk.IsTrue(FBar.CommandAction(Id).Caption <> '', AClass.ClassName + '.' + Id);
    end;
  finally
    Control.Free;
  end;
  Chk.AreEqual(0, FBar.Items.Count, AClass.ClassName);
end;

procedure TControlToolBarTests.Every_Kind_FillsTheBar;
begin
  CheckKinds(TGrid, ['Copy', 'SortAscending', 'ExportCsv', 'DeleteRow', 'MergeCells']);
  CheckKinds(TTreeList, ['ExpandAll', 'AddChild', 'Indent', 'Copy']);
  CheckKinds(TBandGrid, ['CollapseBand', 'Copy']);
  CheckKinds(TVerticalGrid, ['CopyAll', 'ExpandAll', 'ExportXlsx']);
  CheckKinds(TPivotGrid, ['ExpandAll', 'ShowRank', 'Refresh', 'ExportCsv']);
  CheckKinds(TSpreadsheet, ['Undo', 'Sum', 'Freeze', 'NewSheet']);
  CheckKinds(TListView, ['Copy', 'Details', 'ExportCsv', 'Delete']);
  CheckKinds(TLogViewer, ['AutoScroll', 'WordWrap', 'LevelError', 'Clear', 'Save']);
  CheckKinds(TTreeView, ['Copy', 'ExpandAll', 'Print']);
end;

procedure TControlToolBarTests.Grid_ButtonsWork;
begin
  var Grid := TGrid.Create(FForm);
  Place(Grid);
  Grid.Columns.AddColumn('a', 80);
  for var Text in ['b', 'a', 'c'] do
  begin
    Grid.AddRow;
    Grid.Cells[0, Grid.RowCount - 1] := Text;
  end;
  Grid.Col := 0;
  Grid.Row := 0;
  FBar.Control := Grid;
  { the focus is anywhere: the bar knows its control }
  Click('SortAscending');
  Chk.AreEqual('a', Grid.Cells[0, Grid.MapRow(0)]);
  Click('FilterRow');
  Chk.IsTrue(Assigned(ItemOf('FilterRow')));
end;

procedure TControlToolBarTests.ListView_ButtonsWork;
begin
  var View := TListView.Create(FForm);
  Place(View);
  View.MultiSelect := True;
  View.AddItem('one');
  View.AddItem('two');
  FBar.Control := View;
  Click('SelectAll');
  Chk.AreEqual(2, View.SelectedCount);
  Click('LargeIcons');
  Chk.IsTrue(View.ViewStyle = lvsLargeIcon);
  FBar.CommandAction('LargeIcons').Update;
  Chk.IsTrue(FBar.CommandAction('LargeIcons').Checked);
end;

procedure TControlToolBarTests.LogView_ButtonsWork;
begin
  var Log := TLogViewer.Create(FForm);
  Place(Log);
  FBar.Control := Log;
  Chk.IsFalse(FBar.CommandAction('Clear').Execute, 'nothing there');
  var WasOn := Log.AutoScroll;
  Click('AutoScroll');
  Chk.IsTrue(Log.AutoScroll <> WasOn);
  Click('LevelDebug');
  Chk.IsFalse(llDebug in Log.Filter.Levels);
  Click('LevelDebug');
  Chk.IsTrue(llDebug in Log.Filter.Levels);
  Click('WordWrap');
  Chk.IsTrue(Log.WordWrap);
  FBar.CommandAction('WordWrap').Update;
  Chk.IsTrue(FBar.CommandAction('WordWrap').Checked);
end;

{ on the context menu, checked when it is on }
procedure TControlToolBarTests.LogView_MenuWrapsWords;
begin
  var Log := TLogViewer.Create(FForm);
  Place(Log);
  Log.SetFocus;
  FBar.Control := Log;
  FPick := FBar.CommandAction('WordWrap').Caption;
  Chk.IsTrue(MenuOf(Log, dmBefore).Contains(FPick), FSeen);
  Chk.IsTrue(Log.WordWrap, 'chosen');
  Chk.IsFalse(FWasChecked, 'it was off');
  MenuOf(Log, dmBefore);
  Chk.IsTrue(FWasChecked, 'it was on');
  Chk.IsFalse(Log.WordWrap, 'chosen again');
end;

{ no list of its own: what its contracts allow, once it has been possible }
procedure TControlToolBarTests.Memo_ShowsOnlyWhatItCanDo;
begin
  var Memo := TMemo.Create(FForm);
  Place(Memo);
  Memo.Text := 'one';
  FBar.Control := Memo;
  for var Id in FBar.CommandIds do
    FBar.CommandAction(Id).Update;
  Chk.IsFalse(FBar.CommandAction('Copy').Visible, 'nothing is selected yet');
  Memo.SelectAll;
  FBar.CommandAction('Copy').Update;
  Chk.IsTrue(FBar.CommandAction('Copy').Visible);
  Memo.SelLength := 0;
  FBar.CommandAction('Copy').Update;
  Chk.IsTrue(FBar.CommandAction('Copy').Visible and not FBar.CommandAction('Copy').Enabled, 'it stays, dimmed');
end;

procedure TControlToolBarTests.Commands_ChooseAndOrder;
begin
  var Own := TOwnControl.Create(FForm);
  Place(Own);
  FBar.Control := Own;
  FBar.Commands.Text := 'Rare' + sLineBreak + '-' + sLineBreak + 'Run' + sLineBreak + 'Unknown';
  Chk.AreEqual('Rare|-|Run it', Captions);
  FBar.Commands.Clear;
  Chk.AreEqual('Run it|Toggle', Captions);
end;

procedure TControlToolBarTests.AppButtons_StayBehind;
begin
  var Own := TOwnControl.Create(FForm);
  Place(Own);
  FBar.AddButton('home', nil).Caption := 'mine';
  FBar.Control := Own;
  Chk.AreEqual('Run it|Toggle|mine', Captions);
  FBar.Rebuild;
  Chk.AreEqual('Run it|Toggle|mine', Captions);
  FBar.Control := nil;
  Chk.AreEqual('mine', Captions);
end;

procedure TControlToolBarTests.Control_IsFreed;
begin
  var Own := TOwnControl.Create(FForm);
  Place(Own);
  FBar.Control := Own;
  Own.Free;
  Chk.IsTrue(FBar.Control = nil);
  Chk.AreEqual(0, FBar.Items.Count);
end;

procedure TControlToolBarTests.FormFile_HasNoBuiltButtons;
begin
  var Own := TOwnControl.Create(FForm);
  Place(Own);
  FBar.Control := Own;
  for var I := 0 to FBar.Items.Count - 1 do
    Chk.IsTrue(FBar.Items[I].IsTransientItem);
  Chk.IsFalse(FBar.AddButton('home', nil).IsTransientItem);
end;

procedure TControlToolBarTests.Id_Twice_IsAnError;
begin
  var List := TControlCommands.Create(FForm);
  try
    List.Add('A', 'a', '', procedure begin end);
    var Failed := False;
    try
      List.Add('a', 'b', '', procedure begin end);
    except
      on EArgumentException do
        Failed := True;
    end;
    Chk.IsTrue(Failed);
    Chk.AreEqual(1, List.Count);
  finally
    List.Free;
  end;
end;

type
  TWindowAccess = class(TCustomWinControl);

function TControlToolBarTests.MenuOf(AControl: TWinControl; ADefault: TDefaultMenuItems): string;
begin
  FMenu.DefaultItems := ADefault;
  TWindowAccess(AControl).PopupMenu := FMenu;
  FSeen := '';
  var Handled := False;
  TWindowAccess(AControl).DoContextPopup(Point(-1, -1), Handled);
  Chk.IsTrue(Handled, AControl.ClassName);
  Result := FSeen;
end;

procedure TControlToolBarTests.Menu_OwnItemsBeforeAndAfter;
begin
  var Own := TOwnControl.Create(FForm);
  Place(Own);
  Own.SetFocus;
  FMenu.AddItem('mine');
  Chk.AreEqual('mine', MenuOf(Own, dmNone));
  Chk.AreEqual('Run it|Toggle|-|mine', MenuOf(Own, dmBefore));
  Chk.AreEqual('mine|-|Run it|Toggle', MenuOf(Own, dmAfter));
end;

procedure TControlToolBarTests.Menu_ItemsAreGoneAfterwards;
begin
  var Own := TOwnControl.Create(FForm);
  Place(Own);
  Own.SetFocus;
  FMenu.AddItem('mine');
  MenuOf(Own, dmBefore);
  Chk.AreEqual(1, FMenu.Items.Count);
  Chk.AreEqual('mine', FMenu.Items[0].Caption.Replace('&', ''));
  Chk.AreEqual('mine|-|Run it|Toggle', MenuOf(Own, dmAfter));
  Chk.AreEqual(1, FMenu.Items.Count);
end;

procedure TControlToolBarTests.Menu_OfEveryKind;
begin
  FMenu.AddItem('mine');
  for var Kind in [TWinControlClass(TGrid), TTreeList, TVerticalGrid, TListView, TLogViewer, TPivotGrid, TSpreadsheet] do
  begin
    var Control := Kind.Create(FForm);
    Place(Control);
    Control.SetFocus;
    var Seen := MenuOf(Control, dmBefore);
    Chk.IsTrue(Seen.EndsWith('|-|mine'), Kind.ClassName + ': ' + Seen);
    Chk.IsFalse(Seen.StartsWith('-'), Kind.ClassName + ': ' + Seen);
    Chk.AreEqual(1, FMenu.Items.Count, Kind.ClassName);
    Control.Free;
  end;
end;

{ ---- by name and JSON ---- }

function TControlToolBarTests.PriceGrid: TGrid;
begin
  Result := TGrid.Create(FForm);
  Place(Result);
  Result.Columns.AddColumn('name', 80);
  Result.Columns.AddColumn('price', 80);
  for var Text in ['b', 'a', 'c'] do
  begin
    Result.AddRow;
    Result.Cells[0, Result.RowCount - 1] := Text;
    Result.Cells[1, Result.RowCount - 1] := IntToStr(Result.RowCount);
  end;
end;

procedure TControlToolBarTests.Json_Describes;
begin
  var Root := TJsonBaseObject.Parse(DescribeControlCommands(PriceGrid)) as TJsonObject;
  try
    Chk.AreEqual('TGrid', Root.S['class']);
    var Found := False;
    var List := Root.A['commands'];
    for var I := 0 to List.Count - 1 do
      if List.O[I].S['name'] = 'Sort' then
      begin
        Found := True;
        var Schema := List.O[I].O['inputSchema'];
        Chk.AreEqual('object', Schema.S['type']);
        Chk.AreEqual(1, Schema.A['required'].Count);
        Chk.AreEqual('column', Schema.A['required'].S[0]);
        Chk.AreEqual('boolean', Schema.O['properties'].O['descending'].S['type']);
      end;
    Chk.IsTrue(Found);
  finally
    Root.Free;
  end;
end;

procedure TControlToolBarTests.Json_RunsGridCommands;
begin
  var Grid := PriceGrid;
  Chk.AreEqual('{"ok":true}', ExecuteControlCommand(Grid, 'Sort', '{"column":"NAME","descending":true}'));
  Chk.AreEqual('c', Grid.Cells[0, Grid.MapRow(0)]);
  Chk.AreEqual('{"ok":true,"rowCount":3,"columns":["name","price"],"rows":[["b","1"]]}',
    ExecuteControlCommand(Grid, 'ReadRows', '{"first":1,"count":1}'));
  Chk.AreEqual('{"ok":true,"found":true,"row":2}', ExecuteControlCommand(Grid, 'FindText', '{"text":"a"}'));
  Chk.AreEqual('{"ok":true}', ExecuteControlCommand(Grid, 'GoToRow', '{"row":0}'));
  Chk.AreEqual(0, Grid.Row);
  Chk.AreEqual('{"ok":true}', ExecuteControlCommand(Grid, 'FilterRow'));
end;

procedure TControlToolBarTests.Json_SaysWhatIsWrong;

  procedure Fails(AGrid: TGrid; const AId, AParams: string);
  begin
    var Answer := TJsonBaseObject.Parse(ExecuteControlCommand(AGrid, AId, AParams)) as TJsonObject;
    try
      Chk.IsTrue(Answer.Contains('ok') and not Answer.B['ok'] and (Answer.S['error'] <> ''), AId + ' ' + AParams);
    finally
      Answer.Free;
    end;
  end;

begin
  var Grid := PriceGrid;
  Fails(Grid, 'Nothing', '');
  Fails(Grid, 'Sort', '');
  Fails(Grid, 'Sort', '{"column":"none"}');
  Fails(Grid, 'Sort', '{"column":1}');
  Fails(Grid, 'Sort', '{"column":"name","order":"up"}');
  Fails(Grid, 'Sort', '{"column":');
  Fails(Grid, 'Sort', '["name"]');
  Fails(Grid, 'GoToRow', '{"row":3}');
  Fails(Grid, 'GoToRow', '{"row":0.5}');
  Fails(Grid, 'ReadRows', '{"count":100000}');
  Fails(Grid, 'ClearSort', '');
  Chk.AreEqual('b', Grid.Cells[0, Grid.MapRow(0)], 'nothing was done');
end;

procedure TControlToolBarTests.Lambda_FillsAndReads;
begin
  var Grid := PriceGrid;
  Chk.IsTrue(ExecuteControlCommand(Grid, 'Sort',
    procedure(P: TJsonObject)
    begin
      P.S['column'] := 'name';
    end));
  Chk.AreEqual('a', Grid.Cells[0, Grid.MapRow(0)]);

  FSeen := '';
  Chk.IsTrue(ExecuteControlCommand(Grid, 'ReadRows',
    procedure(P: TJsonObject)
    begin
      P.I['count'] := 1;
    end,
    procedure(R: TJsonObject)
    begin
      FSeen := R.A['rows'].A[0].S[0];
    end));
  Chk.AreEqual('a', FSeen);

  Chk.IsTrue(ExecuteControlCommand(Grid, 'FindText', '{"text":"c"}',
    procedure(R: TJsonObject)
    begin
      FSeen := R.S['row'];
    end));
  Chk.AreEqual('2', FSeen);

  Chk.IsTrue(ExecuteControlCommand(Grid, 'FilterRow', nil), 'nothing to fill');

  { a failure is told too }
  Chk.IsFalse(ExecuteControlCommand(Grid, 'Sort', nil,
    procedure(R: TJsonObject)
    begin
      FSeen := R.S['error'];
    end));
  Chk.IsTrue(FSeen.Contains('column'), FSeen);
end;

procedure TControlToolBarTests.Json_LeavesDangerToTheUser;
begin
  var Grid := PriceGrid;
  Grid.Row := 0;
  for var Id in ['DeleteRow', 'Print', 'ExportCsv', 'DiscardChanges'] do
    Chk.IsTrue(ExecuteControlCommand(Grid, Id).StartsWith('{"ok":false'), Id);
  Chk.AreEqual(3, Grid.RowCount);
end;

procedure TControlToolBarTests.Json_ExportsToAFile;
begin
  var Grid := PriceGrid;
  var Name := ChangeFileExt(ParamStr(0), '.export.csv');
  DeleteFile(PChar(Name));
  var Params := TJsonObject.Create;
  try
    Params.S['format'] := 'csv';
    Params.S['file'] := Name;
    Chk.IsTrue(ExecuteControlCommand(Grid, 'ExportFile', Params.ToJSON).StartsWith('{"ok":true'));
    Chk.IsTrue(FileExists(Name));
    Chk.IsTrue(ExecuteControlCommand(Grid, 'ExportFile', Params.ToJSON).StartsWith('{"ok":false'), 'it is there already');
    Params.B['overwrite'] := True;
    Chk.IsTrue(ExecuteControlCommand(Grid, 'ExportFile', Params.ToJSON).StartsWith('{"ok":true'));
  finally
    Params.Free;
    DeleteFile(PChar(Name));
  end;
end;

procedure TControlToolBarTests.Published_ThroughTheAppsCommands;
begin
  var Grid := PriceGrid;
  PublishControl(Grid, 'prices');
  Chk.AreEqual('[{"name":"prices","class":"TGrid"}]', ExecuteCommand('control.list'));
  Chk.IsTrue(ExecuteCommand('control.commands', '{"control":"prices"}').Contains('"ReadRows"'));
  Chk.AreEqual('{"ok":true}',
    ExecuteCommand('control.run', '{"control":"prices","command":"Sort","params":{"column":"name"}}', True));
  Chk.AreEqual('a', Grid.Cells[0, Grid.MapRow(0)]);
  var Failed := False;
  try
    ExecuteCommand('control.run', '{"control":"other","command":"Sort"}');
  except
    on ECommandError do
      Failed := True;
  end;
  Chk.IsTrue(Failed, 'only what was opened');
  Grid.Free;
  Chk.AreEqual('[]', ExecuteCommand('control.list'));
end;

initialization
  RegisterTest(TControlToolBarTests);

end.
