/// <summary>TDatabase.Schema: a SQLite file that is not there is made with its tables, or not at all.</summary>
unit SchemaTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  fpcunit,
  testregistry,
  TestChk,
  Data.DB,
  Data.Sql.Components;
{$ENDREGION}

type
  TSchemaTests = class(TTestCase)
  private
    FFolder: string;
    FDatabase: TDatabase;
    FCalls: Integer;
    FFileSeen: Boolean;
    function FileName: string;
    function Files: Integer;
    function Ask(const ASql: string): string;
    procedure AddRows(Sender: TObject);
    procedure Refuse(Sender: TObject);
    procedure LeaveTransaction(Sender: TObject);
    procedure ReopenInside(Sender: TObject);
    procedure OpenFails(const AText: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure MissingFile_IsMadeWithItsFolder;
    procedure ExistingFile_IsLeftAlone;
    procedure Event_ComesOnceWithTheTables;
    procedure Event_MayCloseAndOpen;
    procedure Separators_InTriggersStringsAndComments;
    procedure FailedScript_LeavesNothing;
    procedure FailedEvent_LeavesNothing;
    procedure OpenTransaction_IsRefused;
    procedure Password_EncryptsTheNewFile;
    procedure Memory_RunsAtEveryOpen;
    procedure Address_OfAFile;
    procedure ReadOnlyAddress_MakesNothing;
    procedure Options_CacheAndMode;
    procedure SharedPool_MakesItToo;
    procedure Designer_MakesNoFile;
    procedure TwoAtOnce_MakeOne;
    procedure NoSchema_IsAsBefore;
    procedure NoOption_IsAsBefore;
    procedure WrongOption_IsRefused;
  end;

implementation

uses
  System.Variants;

const
  Goods = 'create table goods(id integer primary key, name text);';

type
  TDesigned = class(TDatabase);

procedure TSchemaTests.SetUp;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'lumischema' + TGUID.NewGuid.ToString);
  FDatabase := TDatabase.Create(nil);
  FDatabase.DatabaseName := FileName;
  FDatabase.Pooling.Enabled := False;
  FDatabase.Params.Values['CreateDatabase'] := 'true';
  FDatabase.Schema.Text := Goods;
  FCalls := 0;
end;

procedure TSchemaTests.TearDown;
begin
  FreeAndNil(FDatabase);
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
end;

function TSchemaTests.FileName: string;
begin
  Result := TPath.Combine(FFolder, TPath.Combine('data 1#%', '상품.db'));
end;

function TSchemaTests.Files: Integer;
begin
  Result := if TDirectory.Exists(ExtractFilePath(FileName)) then Length(TDirectory.GetFiles(ExtractFilePath(FileName))) else 0;
end;

function TSchemaTests.Ask(const ASql: string): string;
begin
  Result := VarToStr(FDatabase.ExecSQLScalar(ASql));
end;

procedure TSchemaTests.AddRows(Sender: TObject);
begin
  Inc(FCalls);
  FFileSeen := FileExists(FileName);
  TDatabase(Sender).StartTransaction;
  TDatabase(Sender).ExecSQL('insert into goods(name) values (:n)', ['pen']);
  TDatabase(Sender).Commit;
  var Query := autofree TQuery.Create(nil);
  Query.Database := TDatabase(Sender);
  Query.SQL.Text := 'select * from goods';
  Query.Open;
  Chk.AreEqual('pen', Query.FieldByName('name').AsString);
end;

procedure TSchemaTests.Refuse(Sender: TObject);
begin
  raise EArgumentException.Create('refused');
end;

procedure TSchemaTests.LeaveTransaction(Sender: TObject);
begin
  TDatabase(Sender).StartTransaction;
end;

procedure TSchemaTests.ReopenInside(Sender: TObject);
begin
  Inc(FCalls);
  TDatabase(Sender).Close;
  TDatabase(Sender).Open;
  TDatabase(Sender).ExecSQL('insert into goods(name) values (''ink'')');
end;

procedure TSchemaTests.OpenFails(const AText: string);
begin
  var Message := '';
  try
    FDatabase.Open;
  except
    on E: Exception do
      Message := E.Message;
  end;
  Chk.IsTrue(Message.Contains(AText), 'the error: ' + Message);
  Chk.IsFalse(FDatabase.Connected, 'not connected');
  Chk.AreEqual(0, Files, 'files left');
end;

procedure TSchemaTests.MissingFile_IsMadeWithItsFolder;
begin
  FDatabase.Open;
  Chk.IsTrue(FileExists(FileName));
  Chk.AreEqual('0', Ask('select count(*) from goods'));
  FDatabase.ExecSQL('insert into goods(name) values (''a'')');
  FDatabase.Close;
  FDatabase.Open;
  Chk.AreEqual('1', Ask('select count(*) from goods'));
end;

procedure TSchemaTests.ExistingFile_IsLeftAlone;
begin
  ForceDirectories(ExtractFilePath(FileName));
  TFile.WriteAllBytes(FileName, nil);
  FDatabase.OnCreateDatabase := AddRows;
  FDatabase.Open;
  Chk.AreEqual('0', Ask('select count(*) from sqlite_master'));
  Chk.AreEqual(0, FCalls);
end;

procedure TSchemaTests.Event_ComesOnceWithTheTables;
begin
  FDatabase.OnCreateDatabase := AddRows;
  FDatabase.Open;
  FDatabase.Close;
  FDatabase.Open;
  Chk.AreEqual(1, FCalls);
  Chk.IsFalse(FFileSeen, 'no file of that name until it is complete');
  Chk.AreEqual('1', Ask('select count(*) from goods'));
end;

procedure TSchemaTests.Event_MayCloseAndOpen;
begin
  FDatabase.OnCreateDatabase := ReopenInside;
  FDatabase.Open;
  Chk.AreEqual(1, FCalls);
  Chk.AreEqual('ink', Ask('select name from goods'));
end;

procedure TSchemaTests.Separators_InTriggersStringsAndComments;
begin
  FDatabase.Schema.Text := '-- a; comment'#10 + Goods + #10'/* b; c */ create table log(t text default ''x;y'');' +
    'create trigger added after insert on goods begin'#10 +
    '  insert into log(t) values (case when new.name = '';'' then ''semi'' else new.name end);'#10 +
    '  insert into log(t) values (''x;y'');'#10'end;'#10 +
    'begin; insert into goods(name) values ('';''); commit';
  FDatabase.Open;
  Chk.AreEqual('semi|x;y', Ask('select group_concat(t, ''|'') from log'));
end;

procedure TSchemaTests.FailedScript_LeavesNothing;
begin
  FDatabase.Schema.Text := Goods + 'create tabel bad(x);';
  OpenFails('statement 2');
  FDatabase.Schema.Text := Goods;
  FDatabase.Open;
  Chk.AreEqual('0', Ask('select count(*) from goods'));
end;

procedure TSchemaTests.FailedEvent_LeavesNothing;
begin
  FDatabase.OnCreateDatabase := Refuse;
  OpenFails('refused');
end;

procedure TSchemaTests.OpenTransaction_IsRefused;
begin
  FDatabase.Schema.Text := 'begin;' + Goods;
  OpenFails('COMMIT');
  FDatabase.Schema.Text := Goods;
  FDatabase.OnCreateDatabase := LeaveTransaction;
  OpenFails('COMMIT');
end;

procedure TSchemaTests.Password_EncryptsTheNewFile;
begin
  FDatabase.Password := 'secret';
  FDatabase.OnCreateDatabase := AddRows;
  FDatabase.Open;
  Chk.AreEqual('1', Ask('select count(*) from goods'));
  FDatabase.Close;
  Chk.AreNotEqual('SQLite', TEncoding.ANSI.GetString(Copy(TFile.ReadAllBytes(FileName), 0, 6)));
end;

procedure TSchemaTests.Memory_RunsAtEveryOpen;
begin
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := True;
  FDatabase.OnCreateDatabase := AddRows;
  for var I := 1 to 3 do
  begin
    FDatabase.Open;
    Chk.AreEqual('1', Ask('select count(*) from goods'));
    Chk.AreEqual(I, FCalls);
    FDatabase.Close;
  end;
  FDatabase.OnCreateDatabase := nil;
  FDatabase.Schema.Text := 'bad';
  OpenFails('statement 1');
end;

procedure TSchemaTests.Address_OfAFile;
begin
  FDatabase.DatabaseName := '';
  FDatabase.URI := 'file:///' + FileName.Replace('\', '/').Replace('%', '%25').Replace('#', '%23').Replace(' ', '%20').TrimLeft(['/']);
  FDatabase.Open;
  Chk.IsTrue(FileExists(FileName));
  Chk.AreEqual('0', Ask('select count(*) from goods'));
end;

procedure TSchemaTests.ReadOnlyAddress_MakesNothing;
begin
  FDatabase.Params.Values['mode'] := 'ro';
  OpenFails('Failed to open');
end;

procedure TSchemaTests.Options_CacheAndMode;
begin
  FDatabase.Params.Values['mode'] := 'rwc';
  FDatabase.Params.Values['cache'] := 'private';
  FDatabase.Open;
  Chk.IsTrue(FileExists(FileName));
  Chk.AreEqual('0', Ask('select count(*) from goods'));
end;

procedure TSchemaTests.SharedPool_MakesItToo;
begin
  var Pool := autofree TDBPool.Create(nil);
  Pool.URI := FileName;
  FDatabase.DatabaseName := '';
  FDatabase.Pool := Pool;
  FDatabase.Open;
  Chk.AreEqual('0', Ask('select count(*) from goods'));
  FDatabase.Close;
  FDatabase.Pool := nil;
end;

procedure TSchemaTests.Designer_MakesNoFile;
begin
  TDesigned(FDatabase).SetDesigning(True);
  OpenFails('Schema');
  TDesigned(FDatabase).SetDesigning(False);
end;

procedure TSchemaTests.TwoAtOnce_MakeOne;
begin
  var Failures: array[0..7] of string;
  var Threads: array[0..7] of TThread;
  for var I := 0 to 7 do
  begin
    var Failure: PString := @Failures[I];
    Threads[I] := TThread.CreateAnonymousThread(procedure
      begin
        try
          var Own := autofree TDatabase.Create(nil);
          Own.DatabaseName := FileName;
          Own.Pooling.Enabled := False;
          Own.Params.Values['CreateDatabase'] := 'true';
          Own.Schema.Text := Goods + 'insert into goods(name) values (''one'');';
          Own.Open;
          if VarToStr(Own.ExecSQLScalar('select count(*) from goods')) <> '1' then
            Failure^ := 'rows';
        except
          on E: Exception do
            Failure^ := E.Message;
        end;
      end);
    Threads[I].FreeOnTerminate := False;
  end;
  for var I := 0 to 7 do
    Threads[I].Start;
  for var I := 0 to 7 do
  begin
    Threads[I].WaitFor;
    Threads[I].Free;
  end;
  for var I := 0 to 7 do
    Chk.IsTrue(Failures[I] = '', Failures[I]);
  { SQLite may leave -wal and -shm when the last two close at the same moment }
  Chk.AreEqual(0, Length(TDirectory.GetFiles(ExtractFilePath(FileName), '*.new*')), 'unfinished files left');
end;

procedure TSchemaTests.NoSchema_IsAsBefore;
begin
  ForceDirectories(ExtractFilePath(FileName));
  FDatabase.Schema.Clear;
  FDatabase.OnCreateDatabase := AddRows;
  FDatabase.Open;
  Chk.IsTrue(FileExists(FileName));
  Chk.AreEqual(0, FCalls);
end;

procedure TSchemaTests.NoOption_IsAsBefore;
begin
  ForceDirectories(ExtractFilePath(FileName));
  FDatabase.Params.Values['CreateDatabase'] := 'false';
  FDatabase.OnCreateDatabase := AddRows;
  FDatabase.Open;
  Chk.AreEqual('0', Ask('select count(*) from sqlite_master'));
  Chk.AreEqual(0, FCalls);
end;

procedure TSchemaTests.WrongOption_IsRefused;
begin
  FDatabase.Params.Values['CreateDatabase'] := 'ture';
  OpenFails('CreateDatabase');
end;

initialization
  RegisterTest(TSchemaTests);

end.
