program dbtest;
{ The databases through TDatabase and TQuery: SQLite in a file, and PostgreSQL when LUMI_TEST_DATABASE names one
  (postgres.sh starts one for it). What only one of them has is asked for by name. }
uses
  SysUtils, System.Classes, System.IOUtils, System.Variants, System.SyncObjs, Data.DB, Data.Sql.Provider, Data.Sql.QueryResult,
  Data.Sql.Components, Data.Sql.Manager, Data.Sql.Connection.Pool, Data.Sql.SQLite.Export, Data.Sql.SQLite.Database, Data.Sql.SQLite.Api;

const
  Texts: array[0..4] of string = ('plain', '한글 글자', 'emoji 😀 𝒳', 'quote '' " \ ;', '');

var
  Failures: Integer;
  Lost: Integer;

procedure Check(const AName: string; AOk: Boolean; const AGot: string = '');
begin
  if AOk then WriteLn('ok   ', AName)
  else
  begin
    WriteLn('FAIL ', AName, ' ', AGot);
    Inc(Failures);
  end;
end;

function ErrorOf(const AWork: TProc): string;
begin
  Result := '';
  try
    AWork();
  except
    on E: Exception do
      Result := E.ClassName + ': ' + E.Message;
  end;
end;

procedure Values(ADatabase: TDatabase; const AName: string);
begin
  var Postgres := ADatabase.Dialect = TDialects.PostgreSQL;
  var Query := autofree TQuery.Create(nil);
  Query.Database := ADatabase;
  Query.SQL.Text := 'DROP TABLE IF EXISTS lumi_values';
  Query.ExecSQL;
  Query.SQL.Text := if Postgres then
    'CREATE TABLE lumi_values (id BIGINT PRIMARY KEY, t TEXT, d DOUBLE PRECISION, n NUMERIC(18,4), b BYTEA, w TIMESTAMP, f BOOLEAN)' else
    'CREATE TABLE lumi_values (id INTEGER PRIMARY KEY, t TEXT, d REAL, n NUMERIC(18,4), b BLOB, w DATETIME, f BOOLEAN)';
  Query.ExecSQL;
  var Bytes: TBytes;
  SetLength(Bytes, 300000);
  for var I := 0 to High(Bytes) do
    Bytes[I] := Byte(I * 7);
  var When := EncodeDate(2026, 12, 30) + EncodeTime(13, 14, 15, 0);
  Query.SQL.Text := 'INSERT INTO lumi_values VALUES (:id, :t, :d, :n, :b, :w, :f)';
  for var I := 0 to High(Texts) do
  begin
    Query.ParamByName('id').AsLargeInt := 5000000000 + I;
    Query.ParamByName('t').AsString := Texts[I];
    Query.ParamByName('d').AsFloat := 0.1 * I;
    Query.ParamByName('n').AsCurrency := 1234567.8901 + I;
    var Stream := autofree TBytesStream.Create(Bytes);
    Query.ParamByName('b').LoadFromStream(Stream, ftBlob);
    Query.ParamByName('w').AsDateTime := When + I;
    Query.ParamByName('f').AsBoolean := Odd(I);
    Query.ExecSQL;
  end;
  Query.SQL.Text := 'INSERT INTO lumi_values (id) VALUES (1)';
  Query.ExecSQL;

  Query.SQL.Text := 'SELECT * FROM lumi_values WHERE id > :low ORDER BY id';
  Query.ParamByName('low').AsLargeInt := 4000000000;
  Query.Open;
  var Row := 0;
  while not Query.Eof do
  begin
    Check(AName + ': text ' + IntToStr(Row), Query.FieldByName('t').AsString = Texts[Row], Query.FieldByName('t').AsString);
    Check(AName + ': numbers ' + IntToStr(Row), (Query.FieldByName('id').AsLargeInt = 5000000000 + Row) and
      (Abs(Query.FieldByName('d').AsFloat - 0.1 * Row) < 1E-15) and (Query.FieldByName('n').AsCurrency = 1234567.8901 + Row),
      Query.FieldByName('id').AsString + ' ' + Query.FieldByName('d').AsString + ' ' + Query.FieldByName('n').AsString);
    var Got := Query.FieldByName('b').AsBytes;
    Check(AName + ': bytes ' + IntToStr(Row), (Length(Got) = Length(Bytes)) and CompareMem(@Got[0], @Bytes[0], Length(Bytes)), IntToStr(Length(Got)));
    Check(AName + ': date, boolean ' + IntToStr(Row), (Abs(Query.FieldByName('w').AsDateTime - When - Row) < 1 / 86400) and
      (Query.FieldByName('f').AsBoolean = Odd(Row)), Query.FieldByName('w').AsString + ' ' + Query.FieldByName('f').AsString);
    Inc(Row);
    Query.Next;
  end;
  Check(AName + ': rows', Row = Length(Texts), IntToStr(Row));
  Query.Close;
  Query.SQL.Text := 'SELECT t, d, n, b, w, f FROM lumi_values WHERE id = 1';
  Query.Open;
  var Nulls := 0;
  for var Field in Query.Fields do
    if Field.IsNull then
      Inc(Nulls);
  Check(AName + ': NULL', Nulls = 6, IntToStr(Nulls));
  Query.Close;
end;

procedure Work(ADatabase: TDatabase; const AName: string);
begin
  var Connection := ADatabase.Connection;
  Connection.Execute('DROP TABLE IF EXISTS lumi_work');
  Connection.Execute('CREATE TABLE lumi_work (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE)');
  ADatabase.StartTransaction;
  Connection.Execute('INSERT INTO lumi_work VALUES (1, ''a'')');
  Connection.BeginSavepoint('s');
  Connection.Execute('INSERT INTO lumi_work VALUES (2, ''b'')');
  Connection.RollbackToSavepoint('s');
  ADatabase.Commit;
  Check(AName + ': commit, back to a savepoint', Connection.QueryInt('SELECT COUNT(*) FROM lumi_work') = 1);
  ADatabase.StartTransaction;
  Connection.Execute('DELETE FROM lumi_work');
  ADatabase.Rollback;
  Check(AName + ': rollback', Connection.QueryInt('SELECT COUNT(*) FROM lumi_work') = 1);
  var Error := ErrorOf(procedure begin Connection.Execute('INSERT INTO lumi_work VALUES (3, ''a'')'); end);
  Check(AName + ': a second "a" is refused, and why', Error.ToLower.Contains('unique'), Error);
  Error := ErrorOf(procedure begin Connection.Execute('SELECT * FROM 없는_테이블'); end);
  Check(AName + ': the name in the error is whole', Error.Contains('없는_테이블'), Error);
  Check(AName + ': and the connection goes on', Connection.QueryStr('SELECT name FROM lumi_work') = 'a');

  { edits kept and saved }
  var Query := autofree TQuery.Create(nil);
  Query.Database := ADatabase;
  Query.SQL.Text := 'SELECT id, name FROM lumi_work ORDER BY id';
  Query.TableName := 'lumi_work';
  Query.KeyFields := 'id';
  Query.CachedUpdates := True;
  Query.Open;
  Query.Edit;
  Query.FieldByName('name').AsString := '가';
  Query.Post;
  Query.AppendRecord([2, '나다']);
  Query.ApplyUpdates;
  Check(AName + ': edits are saved', Connection.QueryInt('SELECT COUNT(*) FROM lumi_work WHERE name IN (''가'', ''나다'')') = 2);
end;

procedure Pooled(const ADialect, AAddress, AName: string);
begin
  var Config := TConnectionPoolConfig.Default;
  Config.MaxTotal := 4;
  Config.CommandTimeoutMs := 10000;
  var Pool := autofree TConnectionPool.Create(AAddress, ADialect, '', TDatabaseManager.Instance.GetFactory(ADialect), Config);
  begin
    var Lease := Pool.Acquire;
    Lease.Connection.Execute('DROP TABLE IF EXISTS lumi_pool');
    Lease.Connection.Execute('CREATE TABLE lumi_pool (id INTEGER)');
    Lease := nil;
  end;
  Lost := 0;
  var Threads: TArray<TThread> := nil;
  for var I := 1 to 8 do
  begin
    var Thread := TThread.CreateAnonymousThread(
      procedure
      begin
        for var J := 1 to 25 do
          try
            var Lease := Pool.Acquire;
            Lease.Connection.Execute('INSERT INTO lumi_pool VALUES (1)');
            Lease := nil;
          except
            on E: Exception do
              if TInterlocked.Increment(Lost) = 1 then
                WriteLn('     ', E.ClassName, ' ', E.Message);
          end;
      end);
    Thread.FreeOnTerminate := False;
    Threads := Threads + [Thread];
    Thread.Start;
  end;
  for var Thread in Threads do
  begin
    Thread.WaitFor;
    Thread.Free;
  end;
  var Lease := Pool.Acquire;
  var Count := Lease.Connection.QueryInt('SELECT COUNT(*) FROM lumi_pool');
  Check(AName + ': 8 threads over 4 connections', (Lost = 0) and (Count = 200), Format('%d lost, %d rows', [Lost, Count]));
  Lease := nil;
end;

procedure SQLite;
begin
  var Folder := TPath.Combine(GetCurrentDir, '한글 폴더');
  TDirectory.CreateDirectory(Folder);
  var FileName := TPath.Combine(Folder, 'app.db');
  for var Old in TDirectory.GetFiles(Folder) do
    TFile.Delete(Old);
  var Database := autofree TDatabase.Create(nil);
  Database.Driver := dbSQLite;
  Database.DatabaseName := FileName;
  Database.Connected := True;
  Check('SQLite: the file is where it was asked for', TFile.Exists(FileName));
  Values(Database, 'SQLite');
  Work(Database, 'SQLite');
  { what is compiled into the library }
  Check('SQLite: FTS5', ErrorOf(
    procedure
    begin
      Database.Connection.Execute('CREATE VIRTUAL TABLE found USING fts5(body, tokenize = ''trigram'')');
      Database.Connection.Execute('INSERT INTO found VALUES (''대한민국 서울'')');
    end) = '');
  Check('SQLite: full text', Database.Connection.QueryInt('SELECT COUNT(*) FROM found WHERE found MATCH ''한민국''') = 1);
  var Error := ErrorOf(procedure begin Database.Connection.Execute('CREATE VIRTUAL TABLE icu USING fts5(body, tokenize = ''icu'')'); end);
  Check('SQLite: the tokenizer icu is not there, and it is told', Error.Contains('no such tokenizer'), Error);

  { the export over a file that is there }
  var Dump := TPath.Combine(Folder, 'dump.sql');
  TFile.WriteAllText(Dump, 'old');
  var Source := autofree TSQLiteDatabase.Create;
  Source.Open(FileName, LumiSqlite_OPEN_READWRITE);
  TSQLiteExport.DumpDatabase(Source.Handle, Dump);
  var Text := TFile.ReadAllText(Dump, TEncoding.UTF8);
  Check('SQLite: export', Text.Contains('CREATE TABLE lumi_work') and Text.Contains('''나다''') and (Length(TDirectory.GetFiles(Folder, '*.tmp')) = 0),
    Text.Substring(0, 200));

  { a file with a password }
  var Closed := TPath.Combine(Folder, 'closed.db');
  begin
    var Secret := autofree TDatabase.Create(nil);
    Secret.Driver := dbSQLite;
    Secret.DatabaseName := Closed;
    Secret.Password := '비밀';
    Secret.Connected := True;
    Secret.Connection.Execute('CREATE TABLE s(a TEXT)');
  end;
  var Bytes := TFile.ReadAllBytes(Closed);
  Check('SQLite: an encrypted file', not TEncoding.ANSI.GetString(Copy(Bytes, 0, 15)).StartsWith('SQLite format'));
  var Wrong := autofree TDatabase.Create(nil);
  Wrong.Driver := dbSQLite;
  Wrong.DatabaseName := Closed;
  Wrong.Password := 'other';
  Error := ErrorOf(procedure begin Wrong.Connected := True; Wrong.Connection.QueryInt('SELECT COUNT(*) FROM s'); end);
  Check('SQLite: another password is refused', Error <> '');
  Pooled(TDialects.SQLite, FileName, 'SQLite');
end;

procedure Postgres(const AAddress: string);
begin
  var Database := autofree TDatabase.Create(nil);
  Database.URI := AAddress;
  Database.Connected := True;
  Check('PostgreSQL: which one', Database.Connection.QueryStr('SHOW server_encoding') = 'UTF8');
  Values(Database, 'PostgreSQL');
  Work(Database, 'PostgreSQL');
  Database.Connection.Execute('DO $$ BEGIN RAISE NOTICE ''알림 하나''; END $$');
  var Told := Database.Connection.DrainServerMessages;
  Check('PostgreSQL: a notice', Told.Contains('알림 하나'), Told);
  Pooled(TDialects.PostgreSQL, AAddress, 'PostgreSQL');

  { a statement that takes too long, and one stopped from another thread }
  var Limit: IDbCommandTimeout;
  Check('PostgreSQL: a limit is offered', Supports(Database.Connection, IDbCommandTimeout, Limit));
  Limit.SetCommandTimeoutMs(500);
  var Start := GetTickCount64;
  var Error := ErrorOf(procedure begin Database.Connection.Execute('SELECT pg_sleep(20)'); end);
  Check('PostgreSQL: the limit of a command', (Error <> '') and (GetTickCount64 - Start < 5000), Format('%d ms %s', [GetTickCount64 - Start, Error]));
  Limit := nil;
  Database.Connected := False;
  Database.Connected := True;
  Start := GetTickCount64;
  var Stopper := TThread.CreateAnonymousThread(procedure begin Sleep(500); Database.Connection.Interrupt; end);
  Stopper.FreeOnTerminate := False;
  Stopper.Start;
  Error := ErrorOf(procedure begin Database.Connection.Execute('SELECT pg_sleep(20)'); end);
  Stopper.WaitFor;
  Stopper.Free;
  Check('PostgreSQL: Interrupt', (Error <> '') and (GetTickCount64 - Start < 5000), Format('%d ms %s', [GetTickCount64 - Start, Error]));
  Check('PostgreSQL: and the connection goes on', Database.Connection.QueryInt('SELECT 7') = 7);

  { the password is in the address: a wrong one }
  var Wrong := autofree TDatabase.Create(nil);
  Wrong.URI := AAddress.Substring(0, AAddress.IndexOf('@')) + 'x' + AAddress.Substring(AAddress.IndexOf('@'));
  Error := ErrorOf(procedure begin Wrong.Connected := True; end);
  Check('PostgreSQL: a wrong password is refused', Error.Contains('password authentication failed'), Error);
end;

begin
  try
    SQLite;
    var Address := GetEnvironmentVariable('LUMI_TEST_DATABASE');
    if Address <> '' then
      Postgres(Address);
  except
    on E: Exception do
      Check('no exception', False, E.ClassName + ': ' + E.Message);
  end;
  WriteLn('failures: ', Failures);
  ExitCode := Ord(Failures > 0);
end.
