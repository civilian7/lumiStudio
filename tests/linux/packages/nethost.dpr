program nethost;
{ linked with the platform's packages up to netserver and dbsql: a request over 127.0.0.1, a row of SQLite }
uses
  cthreads, cwstring, System.SysUtils, System.Classes, Net.Types, Net.Http.Exchange, Net.Http.Client, Net.Http.Server, Data.Sql.Provider,
  Data.Sql.Components;
begin
  try
    var Server := THttpServer.Create;
    Server.Router.Get('/hello', procedure(AContext: THttpContext) begin AContext.Reply.Text('안녕'); end);
    WriteLn(if Server.Start('127.0.0.1', 0).Ok then 'ok listens' else 'FAIL listens');
    var Client := THttpClient.Create;
    var Answer := Client.Get('http://127.0.0.1:' + IntToStr(Server.Port) + '/hello');
    WriteLn(if (Answer.StatusCode = 200) and (Answer.Text = '안녕') then 'ok ' else 'FAIL ', 'answer ', Answer.StatusCode, ' ', Answer.Text);
    Client.Free;
    Server.Free;
    var Database := TDatabase.Create(nil);
    Database.Driver := dbSQLite;
    Database.DatabaseName := ':memory:';
    Database.Connected := True;
    WriteLn(if Database.Connection.QueryStr('select upper(''sqlite'')') = 'SQLITE' then 'ok ' else 'FAIL ', 'SQLite');
    Database.Free;
  except
    on E: Exception do WriteLn('FAIL ', E.ClassName, ': ', E.Message);
  end;
end.
