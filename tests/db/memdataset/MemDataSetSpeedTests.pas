/// <summary>The time a full pass takes with many rows must grow with the number of rows, not with its square.</summary>
unit MemDataSetSpeedTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet;
{$ENDREGION}

type
  TMemSpeedTests = class(TTestCase)
  private
    /// <summary>Milliseconds AWork takes on a table of ARows rows.</summary>
    function Time(ARows: Integer; const AWork: TProc<TMemoryDataSet>): Double;
    /// <summary>Four times the rows may take at most ten times as long (a square would take sixteen).</summary>
    procedure CheckGrowth(const AName: string; const AWork: TProc<TMemoryDataSet>; ARows: Integer = 20000);
  published
    procedure Read_AllRows;
    procedure Append_AllRows;
    procedure Append_AllRowsInOrder;
    procedure Append_AllRowsFiltered;
    procedure Edit_AllRows;
    procedure Edit_AllRowsInOrder;
    procedure Edit_TheKeyOfAllRows;
    procedure Delete_AllRows;
    procedure Bookmark_AllRows;
    procedure FindKey_AllRows;
  end;

implementation

function TMemSpeedTests.Time(ARows: Integer; const AWork: TProc<TMemoryDataSet>): Double;
begin
  Result := MaxInt;
  for var Pass := 1 to 2 do
  begin
    var Table := TMemoryDataSet.Create(nil);
    try
      Table.AddField('Id', ftInteger);
      Table.AddField('Name', ftWideString, 20);
      Table.AddField('Amount', ftCurrency);
      Table.Open;
      Table.BeginAppendBatch;
      for var I := 1 to ARows do
        Table.AppendRow([I, 'row ' + IntToStr(I), I / 4]);

      Table.EndAppendBatch;
      Table.First;

      var Watch := TStopwatch.StartNew;
      AWork(Table);
      if Watch.Elapsed.TotalMilliseconds < Result then
        Result := Watch.Elapsed.TotalMilliseconds;
    finally
      Table.Free;
    end;
  end;
end;

procedure TMemSpeedTests.CheckGrowth(const AName: string; const AWork: TProc<TMemoryDataSet>; ARows: Integer);
begin
  var Small := Time(ARows, AWork);
  var Large := Time(ARows * 4, AWork);
  WriteLn(Format('  %s: %d rows %.1f ms, %d rows %.1f ms', [AName, ARows, Small, ARows * 4, Large]));
  { under 50 ms the clock and the machine say more than the code }
  Chk.IsTrue((Large < 50) or (Large < Small * 10), Format('%s: %.1f ms, then %.1f ms', [AName, Small, Large]));
end;

procedure TMemSpeedTests.Read_AllRows;
begin
  CheckGrowth('read',
    procedure(ATable: TMemoryDataSet)
    begin
      var Sum: Int64 := 0;
      while not ATable.Eof do
      begin
        Inc(Sum, ATable.Fields[0].AsInteger);
        ATable.Next;
      end;

      Chk.IsTrue(Sum > 0);
    end);
end;

procedure TMemSpeedTests.Append_AllRows;
begin
  CheckGrowth('append',
    procedure(ATable: TMemoryDataSet)
    begin
      for var I := 1 to ATable.RecordCount do
      begin
        ATable.Append;
        ATable.Fields[0].AsInteger := I;
        ATable.Post;
      end;
    end);
end;

procedure TMemSpeedTests.Append_AllRowsInOrder;
begin
  CheckGrowth('append in order',
    procedure(ATable: TMemoryDataSet)
    begin
      var Count := ATable.RecordCount;
      ATable.IndexFieldNames := 'Id DESC';
      for var I := 1 to Count do
      begin
        ATable.Append;
        ATable.Fields[0].AsInteger := I;
        ATable.Post;
      end;
    end);
end;

procedure TMemSpeedTests.Append_AllRowsFiltered;
begin
  CheckGrowth('append with a filter',
    procedure(ATable: TMemoryDataSet)
    begin
      var Count := ATable.RecordCount;
      ATable.Filter := 'Id > 5';
      ATable.Filtered := True;
      for var I := 1 to Count do
      begin
        ATable.Append;
        ATable.Fields[0].AsInteger := I;
        ATable.Post;
      end;
    end);
end;

procedure TMemSpeedTests.Edit_TheKeyOfAllRows;
begin
  CheckGrowth('edit the key',
    procedure(ATable: TMemoryDataSet)
    begin
      var Count := ATable.RecordCount;
      ATable.IndexFieldNames := 'Amount';
      for var I := 1 to Count do
      begin
        ATable.First;
        ATable.Edit;
        ATable.Fields[2].AsCurrency := Count + I;
        ATable.Post;
      end;
    end);
end;

procedure TMemSpeedTests.Edit_AllRows;
begin
  CheckGrowth('edit',
    procedure(ATable: TMemoryDataSet)
    begin
      while not ATable.Eof do
      begin
        ATable.Edit;
        ATable.Fields[2].AsCurrency := 1;
        ATable.Post;
        ATable.Next;
      end;
    end);
end;

procedure TMemSpeedTests.Edit_AllRowsInOrder;
begin
  CheckGrowth('edit in order',
    procedure(ATable: TMemoryDataSet)
    begin
      ATable.IndexFieldNames := 'Id DESC';
      while not ATable.Eof do
      begin
        ATable.Edit;
        ATable.Fields[2].AsCurrency := 1;
        ATable.Post;
        ATable.Next;
      end;
    end);
end;

procedure TMemSpeedTests.Delete_AllRows;
begin
  CheckGrowth('delete from the end',
    procedure(ATable: TMemoryDataSet)
    begin
      while not ATable.IsEmpty do
      begin
        ATable.Last;
        ATable.Delete;
      end;
    end);
end;

procedure TMemSpeedTests.Bookmark_AllRows;
begin
  CheckGrowth('bookmarks',
    procedure(ATable: TMemoryDataSet)
    begin
      while not ATable.Eof do
      begin
        var Mark := ATable.GetBookmark;
        ATable.Next;
        ATable.GotoBookmark(Mark);
        ATable.Next;
      end;
    end);
end;

procedure TMemSpeedTests.FindKey_AllRows;
begin
  CheckGrowth('find by key',
    procedure(ATable: TMemoryDataSet)
    begin
      ATable.IndexFieldNames := 'Name DESC';
      for var I := 1 to ATable.RecordCount do
        Chk.IsTrue(ATable.FindKey(['row ' + IntToStr(I)]));
    end);
end;

initialization
  RegisterTest(TMemSpeedTests);

end.
