{ IRowBatch of the data sets on its own: what a handler does meanwhile, and the ways a batch ends. }
unit RowBatchTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.DB,
  Data.RowBatch,
  Data.MemoryDataSet,
  Data.JsonDataSet,
  Data.Rest.DataSet,
  Data.Sql.Components,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TRowBatchTests = class(TTestCase)
  private
    FData: TMemoryDataSet;
    FBatch: IRowBatch;
    procedure Change(ARow: Integer; const AName: string);
    function  Names: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Memory_CommitKeepsLog;
    procedure Memory_RollbackKeepsEarlierChanges;
    procedure Memory_WithoutLog;
    procedure Memory_AddedAndDeletedRowsComeBack;
    procedure Memory_LogIsNotEmptiedMeanwhile;
    procedure Memory_Closed;
    procedure Json_IsNotOne;
  end;

implementation

procedure TRowBatchTests.SetUp;
begin
  FData := TMemoryDataSet.Create(nil);
  FData.AddField('Name', ftWideString, 20);
  FData.Open;
  FData.AppendRecord(['a']);
  FData.AppendRecord(['b']);
  FData.AppendRecord(['c']);
  FData.MergeChangeLog;
  Chk.AreEqual('', RowBatchErrorOf(FData, FBatch));
end;

procedure TRowBatchTests.TearDown;
begin
  FBatch := nil;
  FreeAndNil(FData);
end;

procedure TRowBatchTests.Change(ARow: Integer; const AName: string);
begin
  FData.RecNo := ARow;
  FData.Edit;
  FData.FieldByName('Name').AsString := AName;
  FData.Post;
end;

function TRowBatchTests.Names: string;
begin
  Result := '';
  FData.First;
  while not FData.Eof do
  begin
    Result := Result + FData.FieldByName('Name').AsString + ' ';
    FData.Next;
  end;
end;

procedure TRowBatchTests.Memory_CommitKeepsLog;
begin
  Chk.IsFalse(FBatch.RowBatchStores);
  FBatch.BeginRowBatch;
  Change(1, 'x');
  Change(2, 'y');
  FBatch.CheckRowBatch;
  FBatch.CommitRowBatch;
  Chk.AreEqual('x y c ', Names);
  Chk.AreEqual(2, FData.ChangeCount);
  FData.CancelUpdates;
  Chk.AreEqual('a b c ', Names);
end;

procedure TRowBatchTests.Memory_RollbackKeepsEarlierChanges;
begin
  Change(3, 'z');
  FBatch.BeginRowBatch;
  Change(1, 'x');
  Change(3, 'zz');
  FBatch.RollbackRowBatch;
  Chk.AreEqual('a b z ', Names);
  Chk.AreEqual(1, FData.ChangeCount);
end;

procedure TRowBatchTests.Memory_WithoutLog;
begin
  FData.LogChanges := False;
  FBatch.BeginRowBatch;
  Change(1, 'x');
  FBatch.RollbackRowBatch;
  Chk.AreEqual('a b c ', Names);
  Chk.IsFalse(FData.LogChanges);

  FBatch.BeginRowBatch;
  Change(1, 'x');
  FBatch.CommitRowBatch;
  Chk.AreEqual('x b c ', Names);
  Chk.IsFalse(FData.LogChanges);
  Chk.AreEqual(0, FData.ChangeCount);
end;

procedure TRowBatchTests.Memory_AddedAndDeletedRowsComeBack;
begin
  FBatch.BeginRowBatch;
  FData.AppendRecord(['d']);
  FData.RecNo := 1;
  FData.Delete;
  Change(1, 'x');
  FBatch.RollbackRowBatch;
  Chk.AreEqual('a b c ', Names);
end;

{ what would leave nothing to go back to is refused, and the batch goes on }
procedure TRowBatchTests.Memory_LogIsNotEmptiedMeanwhile;
begin
  FBatch.BeginRowBatch;
  Change(1, 'x');
  Chk.WillRaise(procedure begin FData.MergeChangeLog; end, EDatabaseError);
  Chk.WillRaise(procedure begin FData.CancelUpdates; end, EDatabaseError);
  Chk.WillRaise(procedure begin FData.LogChanges := False; end, EDatabaseError);
  Chk.WillRaise(procedure begin FBatch.BeginRowBatch; end, EDatabaseError);
  FBatch.CheckRowBatch;
  FBatch.RollbackRowBatch;
  Chk.AreEqual('a b c ', Names);
  FData.MergeChangeLog;
end;

procedure TRowBatchTests.Memory_Closed;
begin
  FBatch.BeginRowBatch;
  Change(1, 'x');
  FData.Close;
  Chk.WillRaise(procedure begin FBatch.CheckRowBatch; end, EDatabaseError);
  FBatch.RollbackRowBatch;
  FData.Open;
  Chk.AreEqual('a b c ', Names);
end;

procedure TRowBatchTests.Json_IsNotOne;
begin
  var LBatch: IRowBatch;
  var LJson := autofree TJsonDataSet.Create(nil);
  Chk.AreNotEqual('', RowBatchErrorOf(LJson, LBatch));
  Chk.IsTrue(LBatch = nil);
  var LRest := autofree TRestDataSet.Create(nil);
  Chk.AreNotEqual('', RowBatchErrorOf(LRest, LBatch));
end;

initialization
  RegisterTest(TRowBatchTests);
end.
