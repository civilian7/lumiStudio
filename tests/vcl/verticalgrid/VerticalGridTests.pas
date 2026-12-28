unit VerticalGridTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.VerticalGrid,
  Vcl.DBGrids;
{$ENDREGION}

type
  TDesignedGrid = class(TDBVerticalGrid)
  public
    procedure Design;
  end;

  TStoredRowsTests = class(TTestCase)
  private
    FOwner: TComponent;
    FDataSet: TMemoryDataSet;
    FGrid: TDesignedGrid;
    function Written: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RowsOfTheFieldsAreNotWritten;
    procedure RowsFollowTheFields;
    procedure AChangedRowIsWrittenAndStays;
    procedure DefinedRowsAreWrittenAndReadBack;
    procedure RunningProgram_AsBefore;
  end;

implementation

procedure TDesignedGrid.Design;
begin
  SetDesigning(True, False);
end;

procedure TStoredRowsTests.SetUp;
begin
  FOwner := TComponent.Create(nil);
  FDataSet := TMemoryDataSet.Create(FOwner);
  FDataSet.FieldDefs.Add('Code', ftInteger);
  FDataSet.FieldDefs.Add('Name', ftString, 20);
  FDataSet.CreateDataSet;
  var Source := TDataSource.Create(FOwner);
  Source.DataSet := FDataSet;
  FGrid := TDesignedGrid.Create(FOwner);
end;

procedure TStoredRowsTests.TearDown;
begin
  FreeAndNil(FOwner);
end;

function TStoredRowsTests.Written: string;
begin
  var Binary := TMemoryStream.Create;
  var Text := TStringStream.Create('');
  try
    Binary.WriteComponent(FGrid);
    Binary.Position := 0;
    ObjectBinaryToText(Binary, Text);
    Result := Text.DataString;
  finally
    Text.Free;
    Binary.Free;
  end;
end;

procedure TStoredRowsTests.RowsOfTheFieldsAreNotWritten;
begin
  FGrid.Design;
  FGrid.DataSource := FOwner.Components[1] as TDataSource;
  Chk.AreEqual(2, FGrid.Rows.Count);
  Chk.IsTrue(Pos('Rows', Written) = 0, Written);
end;

procedure TStoredRowsTests.RowsFollowTheFields;
begin
  FGrid.Design;
  FGrid.DataSource := FOwner.Components[1] as TDataSource;
  FDataSet.Close;
  Chk.AreEqual(0, FGrid.Rows.Count);
  FDataSet.FieldDefs.Add('Phone', ftString, 20);
  FDataSet.CreateDataSet;
  Chk.AreEqual(3, FGrid.Rows.Count);
end;

procedure TStoredRowsTests.AChangedRowIsWrittenAndStays;
begin
  FGrid.Design;
  FGrid.DataSource := FOwner.Components[1] as TDataSource;
  FGrid.Rows[1].Title := 'Customer';
  Chk.IsTrue(Pos('Customer', Written) > 0, Written);
  FDataSet.Close;
  FDataSet.Open;
  Chk.AreEqual(2, FGrid.Rows.Count);
  Chk.AreEqual('Customer', FGrid.Rows[1].Title);
end;

procedure TStoredRowsTests.DefinedRowsAreWrittenAndReadBack;
begin
  FGrid.Design;
  FGrid.Rows.AddRow('Only the name', 'Name').Category := 'Person';
  FGrid.DataSource := FOwner.Components[1] as TDataSource;
  Chk.AreEqual(1, FGrid.Rows.Count);

  var Binary := TMemoryStream.Create;
  var Copied := TDBVerticalGrid.Create(nil);
  try
    Binary.WriteComponent(FGrid);
    Binary.Position := 0;
    Binary.ReadComponent(Copied);
    Chk.AreEqual(1, Copied.Rows.Count);
    Chk.AreEqual('Only the name', Copied.Rows[0].Title);
    Chk.AreEqual('Name', Copied.Rows[0].DataField);
    Chk.AreEqual('Person', Copied.Rows[0].Category);
  finally
    Copied.Free;
    Binary.Free;
  end;
end;

procedure TStoredRowsTests.RunningProgram_AsBefore;
begin
  FGrid.DataSource := FOwner.Components[1] as TDataSource;
  FGrid.Rows[1].Title := 'Customer';
  Chk.IsTrue(Pos('Rows', Written) > 0);
  FDataSet.Close;
  Chk.AreEqual(0, FGrid.Rows.Count);
end;

initialization
  RegisterTest(TStoredRowsTests);

end.
