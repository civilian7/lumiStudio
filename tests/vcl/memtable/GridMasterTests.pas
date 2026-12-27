/// <summary>A grid on a master whose detail has changes that were not sent: the row stays, in the grid and in the data
///   set.</summary>
unit GridMasterTests;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.Sql.Components,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.DBGrids;
{$ENDREGION}

type
  TGridAccess = class(TDbGrid);

  TGridMasterTests = class(TTestCase)
  private
    FForm: TForm;
    FDatabase: TDatabase;
    FMaster: TQuery;
    FSource: TDataSource;
    FDetail: TQuery;
    FGrid: TGridAccess;
    procedure ChangePart;
    procedure Click(ARow: Integer);
    procedure CheckAt(ARecord: Integer; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Refused_StaysOnTheRow;
    procedure Sent_Moves;
    procedure Painting_KeepsTheChanges;
  end;

implementation

procedure TGridMasterTests.SetUp;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY, name TEXT)');
  FDatabase.Connection.Execute('INSERT INTO goods VALUES (1, ''one''), (2, ''two''), (3, ''three'')');
  FDatabase.Connection.Execute('CREATE TABLE parts (part INTEGER PRIMARY KEY, goods_id INTEGER, name TEXT)');
  FDatabase.Connection.Execute('INSERT INTO parts VALUES (11, 1, ''a''), (21, 2, ''c'')');

  FMaster := TQuery.Create(nil);
  FMaster.Database := FDatabase;
  FMaster.SQL.Text := 'SELECT id, name FROM goods ORDER BY id';
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FMaster;
  FDetail := TQuery.Create(nil);
  FDetail.Database := FDatabase;
  FDetail.SQL.Text := 'SELECT part, goods_id, name FROM parts WHERE goods_id = :id';
  FDetail.TableName := 'parts';
  FDetail.KeyFields := 'part';
  FDetail.CachedUpdates := True;
  FDetail.MasterSource := FSource;
  FMaster.Open;
  FDetail.Open;

  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
  FGrid := TGridAccess.Create(FForm);
  FGrid.Parent := FForm;
  FGrid.SetBounds(0, 0, 400, 300);
  FGrid.DataSource := FSource;
end;

procedure TGridMasterTests.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FDetail);
  FreeAndNil(FSource);
  FreeAndNil(FMaster);
  FreeAndNil(FDatabase);
end;

procedure TGridMasterTests.ChangePart;
begin
  FDetail.Edit;
  FDetail.FieldByName('name').AsString := 'changed';
  FDetail.Post;
end;

procedure TGridMasterTests.Click(ARow: Integer);
begin
  var Cell := FGrid.CellRect(0, ARow);
  FGrid.MouseDown(mbLeft, [ssLeft], Cell.Left + 4, Cell.Top + 4);
  FGrid.MouseUp(mbLeft, [], Cell.Left + 4, Cell.Top + 4);
end;

procedure TGridMasterTests.CheckAt(ARecord: Integer; const AWhat: string);
begin
  Chk.AreEqual(ARecord, FMaster.FieldByName('id').AsInteger, AWhat);
  Chk.AreEqual(ARecord, FMaster.RecNo, AWhat);
  Chk.AreEqual(ARecord - 1, FGrid.Row, AWhat + ': the grid');
end;

procedure TGridMasterTests.Refused_StaysOnTheRow;
begin
  CheckAt(1, 'opened');
  ChangePart;
  Chk.WillRaise(procedure begin Click(2); end, EDatabaseError);
  CheckAt(1, 'click');
  FGrid.MouseUp(mbLeft, [], 10, 10);
  Chk.WillRaise(
    procedure
    begin
      var Key: Word := VK_DOWN;
      FGrid.KeyDown(Key, []);
    end, EDatabaseError);
  CheckAt(1, 'arrow');
  Chk.WillRaise(procedure begin FGrid.Row := 2; end, EDatabaseError);
  CheckAt(1, 'Row');
  Click(0);
  CheckAt(1, 'the same row');
  Chk.AreEqual(1, FDetail.ChangeCount);
end;

procedure TGridMasterTests.Sent_Moves;
begin
  ChangePart;
  Chk.AreEqual(0, FDetail.ApplyUpdates);
  Click(1);
  CheckAt(2, 'click');
  Chk.AreEqual(21, FDetail.FieldByName('part').AsInteger);
end;

procedure TGridMasterTests.Painting_KeepsTheChanges;
begin
  ChangePart;
  FForm.Show;
  FGrid.Invalidate;
  Application.ProcessMessages;
  Chk.AreEqual(1, FDetail.ChangeCount);
  Chk.AreEqual('changed', FDetail.FieldByName('name').AsString);
  CheckAt(1, 'painted');
end;

initialization
  RegisterTest(TGridMasterTests);

end.
