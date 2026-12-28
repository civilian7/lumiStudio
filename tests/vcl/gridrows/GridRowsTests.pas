{ A paste over several rows of a data grid: asked first, then all the rows are saved or none is. What is in the database
  is read over another connection. The clipboard is not touched: the text goes in where PasteFromClipboard puts it. }
unit GridRowsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  Data.JsonDataSet,
  Data.Sql.Components,
  Data.Sql.SQLite.Provider,
  System.Json,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.Controls,
  Vcl.Timers,
  Vcl.Forms,
  Vcl.WinForms,
  Vcl.TaskDialog,
  Vcl.Grid,
  Vcl.BandGrid,
  Vcl.DBGrids;
{$ENDREGION}

type
  TOpenGrid = class(TCustomGrid);

  TGridRowsTests = class(TKeyTestCase)
  private
    FFile: string;
    FDatabase, FOther: TDatabase;
    FQuery: TQuery;
    FMemory: TMemoryDataSet;
    FJson: TJsonDataSet;
    FSource: TDataSource;
    FGrid: TCustomGrid;
    FAnswer: Boolean;
    { what OnConfirmSaveRows was told: 'rows/refused cells/lines left out' }
    FAsked: string;
    FRefused: string;
    { EGridPasteRefused: its text, and the row }
    FError: string;
    FErrorRow: Integer;
    FCommitted: string;
    FPosts: Integer;
    { the box: its text, what is pressed, the picture }
    FBoxText: string;
    FBoxKey: Word;
    FBoxResult: TModalResult;
    FPicture: string;
    FTimer: TTimer;
    procedure Confirm(ASender: TObject; ARowCount: Integer; const ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      var ASave: Boolean);
    procedure Committed(ASender: TObject; ACol, ARow: Integer; const AOldValue, ANewValue: string);
    procedure AbortThird(ADataSet: TDataSet);
    procedure CommitHere(ADataSet: TDataSet);
    procedure RefreshHere(ADataSet: TDataSet);
    procedure CloseHere(ADataSet: TDataSet);
    procedure RefuseSeven(ASender: TField);
    procedure AnswerBox(ASender: TObject);
    { six items: id 1..6, name a..f, quantity 10..60, below 1000 }
    procedure Open(const AWhere: string = ''; ABands: Boolean = False);
    procedure OpenMemory;
    procedure Attach(ADataSet: TDataSet; ABands: Boolean = False);
    { pastes at a cell and gives the number of cells changed }
    function  Paste(ACol, ARow: Integer; const AText: string; AAsk: Boolean = False): Integer;
    { 'a10 b20 ...' by id, from another connection }
    function  Stored: string;
    { the same from the data set of the grid }
    function  Shown: string;
    procedure SameAsStored;
    procedure Untouched;
    procedure Ask(AKey: Word; AResult: TModalResult = mrNone; const APicture: string = '');
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Save_AllRows;
    procedure Save_BandGrid;
    procedure Save_ManyRows;
    procedure OneRow_AsBefore;
    procedure SameValues_AreNoChange;
    procedure Refused_ByTheApplication;
    procedure FromCode_WithoutHandler;
    procedure Fail_Constraint;
    procedure Fail_BeforePostAborts;
    procedure Fail_OnValidate;
    procedure Fail_Commit;
    procedure Fail_CommitAndReread;
    procedure Fail_ConnectionClosed;
    procedure Handler_CannotCommit;
    procedure Handler_CannotReread;
    procedure AppTransaction_IsTheApplications;
    procedure AppTransaction_FailTakesBackOnlyOurs;
    procedure SortedColumn;
    procedure FilteredColumn;
    procedure ReadOnlyCells;
    procedure ValuesTheFieldsDoNotTake;
    procedure TooManyLines;
    procedure TooManyLines_OneRow;
    procedure FromTheNewRow;
    procedure Edited_IsSavedFirst;
    procedure Edited_StaysWhenCancelled;
    procedure Edited_IsRefused;
    procedure Edited_SavedThoughTheRestFails;
    procedure Edited_NewRow;
    procedure Cached_IsNotSent;
    procedure Cached_FailKeepsEarlierChanges;
    procedure Memory_AllOrNothing;
    procedure Json_IsRefused;
    procedure Cut_SeveralRows;
    procedure HeaderCheck_AllRows;
    procedure Box_EnterChangesNothing;
    procedure Box_Yes;
    procedure Box_WhatItSays;
    procedure Box_DataChangedMeanwhile;
  end;

implementation

const
  BEFORE = 'a10 b20 c30 d40 e50 f60 ';
  COL_ID = 0;
  COL_NAME = 1;
  COL_QUANTITY = 2;
  NL = #13#10;

procedure TGridRowsTests.SetUp;
begin
  inherited;

  FAnswer := True;
  FAsked := '';
  FRefused := '';
  FError := '';
  FErrorRow := -1;
  FCommitted := '';
  FPosts := 0;
  FBoxText := '';
  FFile := TPath.Combine(TPath.GetTempPath, Format('gridrows%d_%d.db', [GetCurrentProcessId, GetTickCount64]));
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := FFile;
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('pragma foreign_keys = on');
  FDatabase.Connection.Execute('create table kind(id integer primary key)');
  FDatabase.Connection.Execute('insert into kind values(1)');
  FDatabase.Connection.Execute('create table item(id integer primary key, name varchar(20), quantity integer check(quantity < 1000), ' +
    'kind integer default 1 references kind(id) deferrable initially deferred, done integer default 0)');
  for var I := 1 to 6 do
    FDatabase.Connection.Execute(Format('insert into item(id, name, quantity) values(%d, ''%s'', %d)', [I, Chr(Ord('a') + I - 1), I * 10]));
  FOther := TDatabase.Create(nil);
  FOther.Driver := dbSQLite;
  FOther.DatabaseName := FFile;
  FOther.Pooling.Enabled := False;
  FOther.Connected := True;
  FSource := TDataSource.Create(nil);
end;

procedure TGridRowsTests.TearDown;
begin
  FreeAndNil(FTimer);
  inherited;
  FGrid := nil;
  FreeAndNil(FSource);
  FreeAndNil(FQuery);
  FreeAndNil(FMemory);
  FreeAndNil(FJson);
  FreeAndNil(FOther);
  FreeAndNil(FDatabase);
  if TFile.Exists(FFile) then
    TFile.Delete(FFile);
end;

procedure TGridRowsTests.Attach(ADataSet: TDataSet; ABands: Boolean);
begin
  FSource.DataSet := ADataSet;
  if ABands then
  begin
    FGrid := TDBBandGrid.Create(Form);
    TDBBandGrid(FGrid).OnConfirmSaveRows := Confirm;
  end
  else
  begin
    FGrid := TDBGrid.Create(Form);
    TDBGrid(FGrid).OnConfirmSaveRows := Confirm;
  end;
  FGrid.Parent := Form;
  FGrid.SetBounds(10, 10, 460, 240);
  FGrid.OnEditCommitted := Committed;
  if ABands then
    TDBBandGrid(FGrid).DataSource := FSource
  else
    TDBGrid(FGrid).DataSource := FSource;
  Form.Show;
  Pump;
end;

procedure TGridRowsTests.Open(const AWhere: string; ABands: Boolean);
begin
  FQuery := TQuery.Create(nil);
  FQuery.Database := FDatabase;
  FQuery.TableName := 'item';
  FQuery.KeyFields := 'id';
  FQuery.SQL.Text := 'select id, name, quantity, kind, done from item ' + AWhere + ' order by id';
  FQuery.Open;
  Attach(FQuery, ABands);
end;

procedure TGridRowsTests.OpenMemory;
begin
  FMemory := TMemoryDataSet.Create(nil);
  FMemory.AddField('id', ftInteger, 0);
  FMemory.AddField('name', ftWideString, 5);
  FMemory.AddField('quantity', ftInteger, 0);
  FMemory.Open;
  for var I := 1 to 6 do
    FMemory.AppendRecord([I, string(Char(Ord('a') + I - 1)), I * 10]);
  FMemory.MergeChangeLog;
  FMemory.First;
  Attach(FMemory);
end;

procedure TGridRowsTests.Confirm(ASender: TObject; ARowCount: Integer; const ARefused: TArray<TGridRefusedCell>;
  ADroppedLines: Integer; var ASave: Boolean);
begin
  Chk.IsFalse(ASave, 'not saved unless told to');
  FAsked := FAsked + Format('%d/%d/%d ', [ARowCount, Length(ARefused), ADroppedLines]);
  for var LCell in ARefused do
  begin
    Chk.AreNotEqual('', LCell.Reason);
    FRefused := FRefused + Format('%d,%d:%s ', [LCell.Col, LCell.ViewRow, LCell.Text]);
  end;
  ASave := FAnswer;
end;

procedure TGridRowsTests.Committed(ASender: TObject; ACol, ARow: Integer; const AOldValue, ANewValue: string);
begin
  FCommitted := FCommitted + Format('%d,%d:%s>%s ', [ACol, ARow, AOldValue, ANewValue]);
end;

function TGridRowsTests.Paste(ACol, ARow: Integer; const AText: string; AAsk: Boolean): Integer;
begin
  FError := '';
  FErrorRow := -1;
  FGrid.Col := ACol;
  FGrid.Row := ARow;
  Result := 0;
  try
    Result := TOpenGrid(FGrid).PasteText(AText, AAsk);
  except
    on E: EGridRowsNotSaved do
    begin
      FError := 'not saved: ' + E.Message;
      FErrorRow := E.ViewRow;
      Chk.AreEqual(0, E.Changed);
    end;
    on E: EGridPasteRefused do
      FError := Format('refused %d/%d: ', [Length(E.Cells), E.DroppedLines]) + E.Message;
  end;
end;

function TGridRowsTests.Stored: string;
begin
  Result := '';
  var LData := autofree FOther.Connection.QueryResult('select name || quantity from item order by id');
  Chk.AreEqual('', LData.ErrorMessage);
  for var I := 0 to LData.Rows.Count - 1 do
    Result := Result + LData.Rows[I][0] + ' ';
end;

function TGridRowsTests.Shown: string;
begin
  Result := '';
  { through the grid, and the way it finds the row }
  var LById: array[1..100] of string;
  for var I := 1 to 100 do
    LById[I] := '';
  for var I := 0 to FSource.DataSet.RecordCount - 1 do
    LById[StrToInt(FGrid.Cells[COL_ID, I])] := FGrid.Cells[COL_NAME, I] + FGrid.Cells[COL_QUANTITY, I] + ' ';
  for var I := 1 to 100 do
    Result := Result + LById[I];
end;

procedure TGridRowsTests.SameAsStored;
begin
  Chk.IsTrue(FSource.DataSet.State = dsBrowse, 'nothing is being edited');
  Chk.AreEqual(Stored, Shown, 'the grid shows what is stored');
  Chk.IsFalse(FDatabase.InTransaction, 'no transaction is left open');
  Chk.IsFalse(FSource.DataSet.ControlsDisabled);
end;

procedure TGridRowsTests.Untouched;
begin
  Chk.AreEqual(BEFORE, Stored);
  SameAsStored;
  Chk.AreEqual('', FCommitted, 'nothing is told as changed');
end;

procedure TGridRowsTests.Save_AllRows;
begin
  Open;
  Chk.AreEqual(4, Paste(COL_NAME, 1, 'x'#9'21' + NL + 'y'#9'31' + NL));
  Chk.AreEqual('', FError);
  Chk.AreEqual('2/0/0 ', FAsked);
  Chk.AreEqual('a10 x21 y31 d40 e50 f60 ', Stored);
  SameAsStored;
  Chk.AreEqual(1, FGrid.Row);
  Chk.AreEqual(COL_NAME, FGrid.Col);
  Chk.AreEqual(2, FQuery.RecNo);
  Chk.AreEqual('1,1:b>x 2,1:20>21 1,2:c>y 2,2:30>31 ', FCommitted);
  Chk.IsFalse(FQuery.UpdatesPending);
  { the way every single row goes still works }
  FQuery.Edit;
  FQuery.FieldByName('quantity').AsInteger := 22;
  FQuery.Post;
  Chk.AreEqual('a10 x22 y31 d40 e50 f60 ', Stored);
end;

procedure TGridRowsTests.Save_BandGrid;
begin
  Open('', True);
  Chk.AreEqual(2, Paste(COL_QUANTITY, 0, '11' + NL + '21'));
  Chk.AreEqual('a11 b21 c30 d40 e50 f60 ', Stored);
  SameAsStored;
end;

procedure TGridRowsTests.Save_ManyRows;
const
  COUNT = 2000;
begin
  FDatabase.Connection.Execute('delete from item');
  FDatabase.Connection.Execute(Format('with recursive n(i) as (select 1 union all select i + 1 from n where i < %d) ' +
    'insert into item(id, name, quantity) select i, ''n'', 1 from n', [COUNT]));
  Open;
  var LText := '';
  for var I := 1 to COUNT do
    LText := LText + 'm'#9 + IntToStr(I mod 900 + 2) + NL;
  var LBegan := GetTickCount64;
  Chk.AreEqual(COUNT * 2, Paste(COL_NAME, 0, LText));
  var LTook := GetTickCount64 - LBegan;
  WriteLn(ErrOutput, Format('  %d rows in %d ms', [COUNT, LTook]));
  Chk.IsTrue(LTook < 20000, Format('%d ms', [LTook]));
  var LData := autofree FOther.Connection.QueryResult('select count(*) from item where name = ''m'' and quantity = id % 900 + 2');
  Chk.AreEqual(IntToStr(COUNT), LData.Rows[0][0]);
end;

{ not asked, not saved: the row is saved when it is left, as after typing }
procedure TGridRowsTests.OneRow_AsBefore;
begin
  Open;
  Chk.AreEqual(2, Paste(COL_NAME, 1, 'x'#9'21'));
  Chk.AreEqual('', FAsked);
  Chk.AreEqual('', FError);
  Chk.IsTrue(FQuery.State = dsEdit);
  Chk.AreEqual(BEFORE, Stored);
  FQuery.Cancel;
  Chk.AreEqual(BEFORE, Shown);
end;

procedure TGridRowsTests.SameValues_AreNoChange;
begin
  Open;
  { all the same: nothing to ask }
  Chk.AreEqual(0, Paste(COL_NAME, 0, 'a'#9'10' + NL + 'b'#9'20'));
  Chk.AreEqual('', FAsked + FError);
  { one of three rows changes: the usual edit }
  Chk.AreEqual(1, Paste(COL_NAME, 0, 'a'#9'10' + NL + 'b'#9'21' + NL + 'c'#9'30'));
  Chk.AreEqual('', FAsked + FError);
  Chk.IsTrue(FQuery.State = dsEdit);
  Chk.AreEqual(2, FQuery.FieldByName('id').AsInteger);
  Chk.AreEqual(BEFORE, Stored);
end;

procedure TGridRowsTests.Refused_ByTheApplication;
begin
  Open;
  FAnswer := False;
  Chk.AreEqual(0, Paste(COL_QUANTITY, 0, '11' + NL + '21'));
  Chk.AreEqual('2/0/0 ', FAsked);
  Chk.AreEqual('', FError);
  Untouched;
end;

procedure TGridRowsTests.FromCode_WithoutHandler;
begin
  Open;
  TDBGrid(FGrid).OnConfirmSaveRows := nil;
  Chk.AreEqual(0, Paste(COL_QUANTITY, 0, '11' + NL + '21'));
  Chk.Contains(FError, 'not saved: ');
  Chk.Contains(FError, 'OnConfirmSaveRows');
  Untouched;
end;

procedure TGridRowsTests.Fail_Constraint;
begin
  Open;
  { 1000 is not below 1000: only the database knows }
  Chk.AreEqual(0, Paste(COL_QUANTITY, 1, '21' + NL + '31' + NL + '1000' + NL + '51'));
  Chk.AreEqual('4/0/0 ', FAsked);
  Chk.AreEqual(3, FErrorRow, FError);
  Chk.Contains(FError, '4');
  Chk.Contains(LowerCase(FError), 'check');
  Untouched;
  Chk.AreEqual(1, FGrid.Row);
  Chk.AreEqual(2, FQuery.RecNo);
  { and it can be done again }
  Chk.AreEqual(2, Paste(COL_QUANTITY, 1, '21' + NL + '31'));
  Chk.AreEqual('a10 b21 c31 d40 e50 f60 ', Stored);
  SameAsStored;
end;

procedure TGridRowsTests.AbortThird(ADataSet: TDataSet);
begin
  Inc(FPosts);
  if FPosts = 3 then
    Abort;
end;

procedure TGridRowsTests.Fail_BeforePostAborts;
begin
  Open;
  FQuery.BeforePost := AbortThird;
  Chk.AreEqual(0, Paste(COL_QUANTITY, 0, '11' + NL + '21' + NL + '31' + NL + '41'));
  Chk.AreEqual(2, FErrorRow, FError);
  Chk.AreEqual(3, FPosts);
  Untouched;
end;

procedure TGridRowsTests.RefuseSeven(ASender: TField);
begin
  if ASender.AsInteger = 7 then
    raise Exception.Create('seven is not allowed');
end;

procedure TGridRowsTests.Fail_OnValidate;
begin
  Open;
  FQuery.FieldByName('quantity').OnValidate := RefuseSeven;
  Paste(COL_QUANTITY, 0, '11' + NL + '7');
  Chk.AreEqual(1, FErrorRow, FError);
  Chk.Contains(FError, 'seven is not allowed');
  Untouched;
end;

{ each row is taken, and the commit refuses them: the foreign key is looked at then }
procedure TGridRowsTests.Fail_Commit;
begin
  Open;
  Paste(3, 0, '1'#9'0' + NL + '99' + NL + '98');
  Chk.AreEqual('2/0/0 ', FAsked);
  Chk.Contains(FError, 'not saved: ');
  Chk.AreEqual(-1, FErrorRow);
  Untouched;
  Chk.AreEqual('1', FGrid.Cells[3, 1]);
  var LData := autofree FOther.Connection.QueryResult('select count(*) from item where kind <> 1');
  Chk.AreEqual('0', LData.Rows[0][0]);
  Chk.AreEqual(2, Paste(COL_QUANTITY, 1, '21' + NL + '31'), 'the connection is usable');
  SameAsStored;
end;

{ when the values cannot be read again either, it is not claimed that nothing changed }
procedure TGridRowsTests.Fail_CommitAndReread;
begin
  FQuery := TQuery.Create(nil);
  FQuery.Database := FDatabase;
  FQuery.TableName := 'item';
  FQuery.KeyFields := 'id';
  FQuery.SQL.Text := 'select id, name, quantity, kind from item where id > abs(:floor) order by id';
  FQuery.ParamByName('floor').AsLargeInt := 0;
  FQuery.Open;
  Attach(FQuery);
  { the absolute value of this one is an error }
  FQuery.ParamByName('floor').AsLargeInt := Low(Int64);
  Paste(3, 0, '1' + NL + '99' + NL + '98');
  Chk.Contains(FError, 'not saved: ');
  Chk.Contains(FError, 'overflow');
  Chk.IsFalse(FError.Contains('아무 행도') or FError.Contains('no row was changed'), FError);
  Chk.AreEqual(BEFORE, Stored);
  Chk.AreEqual(BEFORE, Shown);
  Chk.AreEqual('1', FGrid.Cells[3, 1]);
end;

procedure TGridRowsTests.CloseHere(ADataSet: TDataSet);
begin
  Inc(FPosts);
  if FPosts = 2 then
    FDatabase.Connected := False;
end;

procedure TGridRowsTests.Fail_ConnectionClosed;
begin
  Open;
  FQuery.AfterPost := CloseHere;
  Paste(COL_QUANTITY, 0, '11' + NL + '21' + NL + '31');
  Chk.Contains(FError, 'not saved: ');
  FQuery.AfterPost := nil;
  Untouched;
end;

procedure TGridRowsTests.CommitHere(ADataSet: TDataSet);
begin
  if FDatabase.InTransaction then
    FDatabase.Commit;
end;

{ a handler written for saves of its own would leave the first row saved }
procedure TGridRowsTests.Handler_CannotCommit;
begin
  Open;
  FQuery.AfterPost := CommitHere;
  Paste(COL_QUANTITY, 0, '11' + NL + '21');
  Chk.AreEqual(0, FErrorRow, FError);
  Untouched;
end;

procedure TGridRowsTests.RefreshHere(ADataSet: TDataSet);
begin
  ADataSet.Refresh;
end;

procedure TGridRowsTests.Handler_CannotReread;
begin
  Open;
  FQuery.AfterPost := RefreshHere;
  Paste(COL_QUANTITY, 0, '11' + NL + '21');
  Chk.AreEqual(0, FErrorRow, FError);
  FQuery.AfterPost := nil;
  Untouched;
end;

procedure TGridRowsTests.AppTransaction_IsTheApplications;
begin
  Open;
  FDatabase.StartTransaction;
  Chk.AreEqual(2, Paste(COL_QUANTITY, 0, '11' + NL + '21'), FError);
  Chk.IsTrue(FDatabase.InTransaction, 'still open');
  Chk.AreEqual(BEFORE, Stored, 'and not committed');
  Chk.AreEqual('a11 b21 c30 d40 e50 f60 ', Shown);
  FDatabase.Commit;
  Chk.AreEqual('a11 b21 c30 d40 e50 f60 ', Stored);

  FDatabase.StartTransaction;
  Chk.AreEqual(2, Paste(COL_QUANTITY, 0, '12' + NL + '22'), FError);
  FDatabase.Rollback;
  Chk.AreEqual('a11 b21 c30 d40 e50 f60 ', Stored);
end;

procedure TGridRowsTests.AppTransaction_FailTakesBackOnlyOurs;
begin
  Open;
  FDatabase.StartTransaction;
  FQuery.RecNo := 6;
  FQuery.Edit;
  FQuery.FieldByName('quantity').AsInteger := 66;
  FQuery.Post;
  Paste(COL_QUANTITY, 0, '11' + NL + '1000');
  Chk.AreEqual(1, FErrorRow, FError);
  Chk.IsTrue(FDatabase.InTransaction);
  Chk.AreEqual('a10 b20 c30 d40 e50 f66 ', Shown);
  FDatabase.Commit;
  Chk.AreEqual('a10 b20 c30 d40 e50 f66 ', Stored);
  SameAsStored;
end;

{ each value changes where its row is: the rows are held on to, not their places }
procedure TGridRowsTests.SortedColumn;
begin
  Open;
  FQuery.IndexFieldNames := 'quantity';
  FQuery.First;
  Chk.AreEqual(4, Paste(COL_QUANTITY, 0, '99' + NL + '5' + NL + '98' + NL + '1'), FError);
  Chk.AreEqual('a99 b5 c98 d1 e50 f60 ', Stored);
  SameAsStored;
  Chk.AreEqual(1, FQuery.FieldByName('id').AsInteger, 'back to the record it began at');
  { told with the rows' new places: d b e f c a }
  Chk.AreEqual('2,5:10>99 2,1:20>5 2,4:30>98 2,0:40>1 ', FCommitted);
  Paste(COL_QUANTITY, 0, '70' + NL + '80' + NL + '1000');
  Chk.AreEqual(2, FErrorRow, FError);
  Chk.AreEqual('a99 b5 c98 d1 e50 f60 ', Stored);
  SameAsStored;
end;

procedure TGridRowsTests.FilteredColumn;
begin
  Open;
  FQuery.Filter := 'quantity < 45';
  FQuery.Filtered := True;
  Chk.AreEqual(4, FQuery.RecordCount);
  { the first two leave the filter as they are saved }
  Chk.AreEqual(4, Paste(COL_QUANTITY, 0, '100' + NL + '200' + NL + '3' + NL + '4'), FError);
  Chk.AreEqual('a100 b200 c3 d4 e50 f60 ', Stored);
  Chk.AreEqual('c3 d4 ', Shown);
  Chk.IsTrue(FQuery.State = dsBrowse);
end;

procedure TGridRowsTests.ReadOnlyCells;
begin
  Open;
  FQuery.FieldByName('id').ReadOnly := True;
  { the first key is the same and is no trouble, the others are }
  Chk.AreEqual(3, Paste(COL_ID, 0, '1'#9'x'#9'10' + NL + '8'#9'y'#9'20' + NL + '9'#9'z'), FError);
  Chk.AreEqual('3/2/0 ', FAsked);
  Chk.AreEqual('0,1:8 0,2:9 ', FRefused);
  Chk.AreEqual('x10 y20 z30 d40 e50 f60 ', Stored);
  SameAsStored;
  { a column of the grid }
  FAsked := '';
  FGrid.Columns[COL_NAME].ReadOnly := True;
  Chk.AreEqual(2, Paste(COL_NAME, 0, 'q'#9'11' + NL + 'y'#9'21'), FError);
  Chk.AreEqual('2/1/0 ', FAsked);
  Chk.AreEqual('x11 y21 z30 d40 e50 f60 ', Stored);
end;

procedure TGridRowsTests.ValuesTheFieldsDoNotTake;
begin
  OpenMemory;
  FMemory.FieldByName('name').Required := True;
  Chk.AreEqual(2, Paste(COL_NAME, 0, 'toolong'#9'11' + NL + ''#9'twelve' + NL + 'xyz'#9'99999999999' + NL + 'd'#9'40'), FError);
  Chk.AreEqual('2/4/0 ', FAsked);
  Chk.AreEqual('1,0:toolong 1,1: 2,1:twelve 2,2:99999999999 ', FRefused);
  Chk.AreEqual('a11 b20 xyz30 d40 e50 f60 ', Shown);
end;

procedure TGridRowsTests.TooManyLines;
begin
  Open;
  Chk.AreEqual(2, Paste(COL_QUANTITY, 4, '51' + NL + '61' + NL + '71' + NL + '81' + NL + '91'), FError);
  Chk.AreEqual('2/0/3 ', FAsked);
  Chk.AreEqual('a10 b20 c30 d40 e51 f61 ', Stored);
  SameAsStored;
end;

{ the last row takes the first line; it was saved and a new record began with the second }
procedure TGridRowsTests.TooManyLines_OneRow;
begin
  Open;
  Chk.AreEqual(0, Paste(COL_QUANTITY, 5, '61' + NL + '71'));
  Chk.Contains(FError, 'refused 0/1: ');
  Chk.AreEqual('', FAsked);
  Chk.IsTrue(FQuery.State = dsEdit);
  Chk.AreEqual(61, FQuery.FieldByName('quantity').AsInteger);
  Chk.AreEqual(6, FQuery.RecordCount);
  Chk.AreEqual(BEFORE, Stored);
end;

procedure TGridRowsTests.FromTheNewRow;
begin
  Open;
  Chk.AreEqual(1, Paste(COL_NAME, 6, 'g'), FError);
  Chk.IsTrue(FQuery.State = dsInsert);
  Chk.AreEqual('', FAsked);
  Chk.AreEqual(BEFORE, Stored);
end;

procedure TGridRowsTests.Edited_IsSavedFirst;
begin
  Open;
  Paste(COL_NAME, 0, 'x');
  Chk.IsTrue(FQuery.State = dsEdit);
  Chk.AreEqual(2, Paste(COL_QUANTITY, 0, '11' + NL + '21'), FError);
  Chk.AreEqual('2/0/0 ', FAsked);
  Chk.AreEqual('x11 b21 c30 d40 e50 f60 ', Stored);
  SameAsStored;
end;

procedure TGridRowsTests.Edited_StaysWhenCancelled;
begin
  Open;
  Paste(COL_NAME, 0, 'x');
  FAnswer := False;
  Paste(COL_QUANTITY, 0, '11' + NL + '21');
  Chk.AreEqual('2/0/0 ', FAsked);
  Chk.IsTrue(FQuery.State = dsEdit, 'still being edited');
  Chk.AreEqual('x', FQuery.FieldByName('name').AsString);
  Chk.AreEqual(10, FQuery.FieldByName('quantity').AsInteger);
  Chk.AreEqual(BEFORE, Stored);
end;

{ the row being edited cannot be saved: it stays as it is, with what was typed }
procedure TGridRowsTests.Edited_IsRefused;
begin
  Open;
  Paste(COL_QUANTITY, 0, '1000');
  Chk.IsTrue(FQuery.State = dsEdit);
  Chk.WillRaise(procedure begin TOpenGrid(FGrid).PasteText('x' + NL + 'y'); end, Exception);
  Chk.IsTrue(FQuery.State = dsEdit);
  Chk.AreEqual(1000, FQuery.FieldByName('quantity').AsInteger);
  Chk.AreEqual(BEFORE, Stored);
end;

procedure TGridRowsTests.Edited_SavedThoughTheRestFails;
begin
  Open;
  Paste(COL_NAME, 0, 'x');
  FCommitted := '';
  Paste(COL_QUANTITY, 0, '11' + NL + '1000');
  Chk.AreEqual(1, FErrorRow, FError);
  Chk.AreEqual('x10 b20 c30 d40 e50 f60 ', Stored, 'what was typed is not lost');
  SameAsStored;
end;

procedure TGridRowsTests.Edited_NewRow;
begin
  Open;
  FQuery.RecNo := 3;
  FQuery.Insert;
  FQuery.FieldByName('name').AsString := 'new';
  Paste(COL_QUANTITY, FGrid.Row, '11' + NL + '21');
  Chk.Contains(FError, 'not saved: ');
  Chk.IsTrue(FQuery.State = dsInsert);
  Chk.AreEqual('new', FQuery.FieldByName('name').AsString);
  Chk.AreEqual(BEFORE, Stored);
end;

procedure TGridRowsTests.Cached_IsNotSent;
begin
  Open;
  FQuery.CachedUpdates := True;
  Chk.AreEqual(3, Paste(COL_QUANTITY, 0, '11' + NL + '21' + NL + '31'), FError);
  Chk.AreEqual(BEFORE, Stored);
  Chk.AreEqual('a11 b21 c31 d40 e50 f60 ', Shown);
  Chk.AreEqual(3, FQuery.ChangeCount);
  Chk.AreEqual(0, FQuery.ApplyUpdates(0));
  Chk.AreEqual('a11 b21 c31 d40 e50 f60 ', Stored);
end;

procedure TGridRowsTests.Cached_FailKeepsEarlierChanges;
begin
  Open;
  FQuery.CachedUpdates := True;
  FQuery.RecNo := 2;
  FQuery.Edit;
  FQuery.FieldByName('name').AsString := 'mine';
  FQuery.Post;
  FQuery.BeforePost := AbortThird;
  Paste(COL_QUANTITY, 0, '11' + NL + '21' + NL + '31');
  Chk.AreEqual(2, FErrorRow, FError);
  Chk.AreEqual('a10 mine20 c30 d40 e50 f60 ', Shown);
  Chk.AreEqual(1, FQuery.ChangeCount);
end;

procedure TGridRowsTests.Memory_AllOrNothing;
begin
  OpenMemory;
  FMemory.BeforePost := AbortThird;
  Paste(COL_QUANTITY, 0, '11' + NL + '21' + NL + '31');
  Chk.AreEqual(2, FErrorRow, FError);
  Chk.AreEqual(BEFORE, Shown);
  Chk.AreEqual(0, FMemory.ChangeCount);
  Chk.AreEqual(3, Paste(COL_QUANTITY, 0, '11' + NL + '21' + NL + '31'), FError);
  Chk.AreEqual('a11 b21 c31 d40 e50 f60 ', Shown);
  Chk.AreEqual(3, FMemory.ChangeCount);
end;

{ as TRestDataSet, which is one: nothing takes the rows back }
procedure TGridRowsTests.Json_IsRefused;
begin
  FJson := TJsonDataSet.Create(nil);
  FJson.AttachJson(TJsonBaseObject.Parse('[{"id":1,"name":"a","quantity":10},{"id":2,"name":"b","quantity":20}]'));
  FJson.Open;
  Attach(FJson);
  Paste(COL_NAME, 0, 'x' + NL + 'y');
  Chk.Contains(FError, 'not saved: ');
  Chk.AreEqual('', FAsked, 'not even asked');
  Chk.AreEqual('a10 b20 ', Shown);
  { a single row as before }
  Chk.AreEqual(1, Paste(COL_NAME, 0, 'x'), FError);
end;

procedure TGridRowsTests.Cut_SeveralRows;
begin
  Open;
  { EditCut would write to the clipboard: the cells it empties, the way it does }
  var LCells: TArray<TGridCellWrite> := nil;
  for var I := 0 to 1 do
  begin
    var LCell := Default(TGridCellWrite);
    LCell.Col := COL_NAME;
    LCell.DataRow := I;
    LCell.ViewRow := I;
    LCells := LCells + [LCell];
  end;
  var LRefused: TArray<TGridRefusedCell> := nil;
  var LChanged: Integer;
  Chk.IsTrue(TOpenGrid(FGrid).WroteRows(LCells, LRefused, 0, True, LChanged));
  Chk.AreEqual(2, LChanged);
  Chk.AreEqual('2/0/0 ', FAsked);
  { an emptied cell is a null }
  var LData := autofree FOther.Connection.QueryResult('select count(*), min(id), max(id) from item where name is null and quantity = id * 10');
  Chk.AreEqual('2 1 2', LData.Rows[0][0] + ' ' + LData.Rows[0][1] + ' ' + LData.Rows[0][2]);
  Chk.IsTrue(FQuery.State = dsBrowse);
end;

procedure TGridRowsTests.HeaderCheck_AllRows;
begin
  Open;
  FGrid.Columns[4].ColumnType := ctBoolean;
  FGrid.Columns[4].EditorKind := ekCheckBox;
  FGrid.Columns[4].ShowHeaderCheckBox := True;
  for var I := 0 to 4 do
    FGrid.Columns[I].Width := 60;
  var LAt := MakeLParam(FGrid.Left + TOpenGrid(FGrid).IndicatorOffset + 4 * 60 + 30, FGrid.Top + 10);
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, LAt);
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, LAt);
  Pump;
  Chk.AreEqual('6/0/0 ', FAsked);
  var LData := autofree FOther.Connection.QueryResult('select sum(done), count(*) from item');
  Chk.AreEqual('6/6', LData.Rows[0][0] + '/' + LData.Rows[0][1]);
  SameAsStored;
end;

procedure TGridRowsTests.Ask(AKey: Word; AResult: TModalResult; const APicture: string);
begin
  TDBGrid(FGrid).OnConfirmSaveRows := nil;
  FBoxKey := AKey;
  FBoxResult := AResult;
  FPicture := APicture;
  FBoxText := '';
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 300;
  FTimer.OnTimer := AnswerBox;
  FTimer.Enabled := True;
end;

procedure TGridRowsTests.AnswerBox(ASender: TObject);
begin
  for var I := Screen.CustomFormCount - 1 downto 0 do
    if (Screen.CustomForms[I] is TCustomTaskDialog) and Screen.CustomForms[I].Visible then
    begin
      var LBox := TCustomTaskDialog(Screen.CustomForms[I]);
      FTimer.Enabled := False;
      FBoxText := TTaskDialog(LBox).Content;
      var LFolder := GetEnvironmentVariable('LUMI_TEST_PICTURES');
      if (FPicture <> '') and (LFolder <> '') then
        LBox.SaveScreenshot(TPath.Combine(LFolder, FPicture));
      { a program that goes on while the box is open }
      if FBoxKey = VK_F5 then
      begin
        FDatabase.Connection.Execute('update item set name = ''other'' where id = 2');
        FQuery.Refresh;
      end;
      if FBoxResult <> mrNone then
        LBox.ModalResult := FBoxResult
      else
        PostMessage(LBox.Handle, WM_KEYDOWN, FBoxKey, 1);
      Exit;
    end;
end;

procedure TGridRowsTests.Box_EnterChangesNothing;
begin
  Open;
  Ask(VK_RETURN);
  Chk.AreEqual(0, Paste(COL_QUANTITY, 0, '11' + NL + '21', True));
  Chk.AreNotEqual('', FBoxText, 'it was asked');
  Chk.AreEqual('', FError);
  Untouched;
end;

procedure TGridRowsTests.Box_Yes;
begin
  Open;
  Ask(0, mrYes, 'plain.bmp');
  Chk.AreEqual(2, Paste(COL_QUANTITY, 0, '11' + NL + '21', True), FError);
  Chk.AreEqual('a11 b21 c30 d40 e50 f60 ', Stored);
  SameAsStored;
end;

procedure TGridRowsTests.Box_WhatItSays;
begin
  Open;
  FQuery.FieldByName('id').ReadOnly := True;
  Paste(COL_NAME, 2, 'x');
  Ask(VK_ESCAPE, mrNone, 'refused.bmp');
  Paste(COL_ID, 2, '3'#9'x'#9'31' + NL + '8'#9'y'#9'twelve' + NL + '5'#9'z'#9'51' + NL + '6'#9'w'#9'61' + NL + '7'#9'v'#9'71', True);
  Chk.AreEqual('', FError);
  for var LPart in ['4', '"8"', '"twelve"'] do
    Chk.Contains(FBoxText, LPart);
  Chk.IsTrue(FQuery.State = dsEdit);
  Chk.AreEqual(BEFORE, Stored);
end;

procedure TGridRowsTests.Box_DataChangedMeanwhile;
begin
  Open;
  Ask(VK_F5, mrYes);
  Paste(COL_QUANTITY, 0, '11' + NL + '21', True);
  Chk.Contains(FError, 'not saved: ');
  Chk.AreEqual('a10 other20 c30 d40 e50 f60 ', Stored);
  SameAsStored;
end;

initialization
  RegisterTest(TGridRowsTests);
end.
