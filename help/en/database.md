# Query SQLite and bind a grid

Create a new console application named GoodsDemo. Replace its program source with the following. The in-memory database disappears when the connection closes.

```pascal
program GoodsDemo;
uses System.SysUtils, Data.DB, Data.Sql.Components;

procedure ListGoods;
begin
  var Db := autofree TDatabase.Create(nil);
  Db.Driver := dbSQLite;
  Db.DatabaseName := ':memory:';
  Db.Pooling.Enabled := False;
  Db.Connected := True;
  Db.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY, name TEXT)');
  Db.Connection.Execute('INSERT INTO goods VALUES (1, ''Pen''), (2, ''Book'')');
  var Q := autofree TQuery.Create(nil);
  Q.Database := Db;
  Q.SQL.Text := 'SELECT id, name FROM goods ORDER BY id';
  Q.Open;
  while not Q.Eof do
  begin
    WriteLn(Q.FieldByName('name').AsString);
    Q.Next;
  end;
end;

begin
  ListGoods;
end.
```

Run with Ctrl+Shift+F9 or use `lumi run .` in the project folder. Expect Pen followed by Book. Sort by name instead of id to reverse that order. Keep Q.Next to advance the cursor.

For a form, place TDatabase, TQuery, TDataSource, TDBGrid and TButton. Name them StoreDb, Goods, RowsSource, GoodsGrid and LoadButton. Set the button caption to Load. Set Goods.Database to StoreDb, RowsSource.DataSet to Goods and GoodsGrid.DataSource to RowsSource. Include Data.Sql.Components and put this in the button handler.

```pascal
  if not StoreDb.Connected then
  begin
    StoreDb.Driver := dbSQLite;
    StoreDb.DatabaseName := ':memory:';
    StoreDb.Pooling.Enabled := False;
    StoreDb.Connected := True;
    StoreDb.Connection.Execute('CREATE TABLE goods (id INTEGER PRIMARY KEY, name TEXT)');
    StoreDb.Connection.Execute('INSERT INTO goods VALUES (1, ''Pen''), (2, ''Book'')');
  end;
  Goods.Close;
  Goods.SQL.Text := 'SELECT id, name FROM goods ORDER BY id';
  Goods.Open;
```

Click to display two rows. Check the open query, DataSet and DataSource in that order if the grid is empty. See [saving changes](memory-tables.md).

[![The Load button displays Pen and Book in id order.](assets/goods.png)](assets/goods.png)

*The Load button displays Pen and Book in id order.*
