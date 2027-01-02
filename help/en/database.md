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

## Execute SQL and read results

In the console example, replace the two lines setting `Q.SQL.Text` and calling `Q.Open;` after `Q.Database := Db;` with the following. Keep the existing `while` loop.

```pascal
  var Changed := Db.ExecSQL(
    'UPDATE goods SET name = :name WHERE id = :id', ['Pencil', 1]);
  WriteLn(Changed);
  var Total: Integer := Db.ExecSQLScalar('SELECT COUNT(*) FROM goods');
  WriteLn(Total);
  Q.ExecSQL('UPDATE goods SET name = :name WHERE id = :id', ['Notebook', 2]);
  Q.Open('SELECT id, name FROM goods WHERE id >= :id ORDER BY id', [1]);
```

The output is `1` changed row, `2` rows in total, then `Pencil` and `Notebook` on separate lines.

- **TDatabase.ExecSQL** returns the number of changed rows. **TDatabase.ExecSQLScalar** returns the first column of the first row as a `Variant`. No row gives `Unassigned` (test with `VarIsEmpty`). A SQL `NULL` gives `Null` (test with `VarIsNull`).
- **TQuery.ExecSQL(SQL)** replaces the query SQL, executes it and returns `RowsAffected`. **TQuery.Open(SQL)** closes the previous result and opens the new result set.
- All four methods accept an optional array of values after the SQL. Supply one value per distinct parameter name in order of first appearance. A repeated name takes one value. A count mismatch raises `EDatabaseError`.

## Grid focus and editing

Add this code after `Goods.Open;` in the form example.

```pascal
GoodsGrid.ReadOnly := True;
GoodsGrid.SelectedField := Goods.FieldByName('name');
if GoodsGrid.SelectedField <> nil then
  Caption := GoodsGrid.SelectedField.FieldName;
```

Assigning a field to `TDBGrid.SelectedField` moves focus to its column in the current row. Focus stays put if no visible column displays that field. The property returns `nil` if no cell has focus or the focused column has no field.

Set `TDBGrid.ReadOnly` to `True` to prevent cell edits in the grid. The form stores this setting as `goReadOnly` in `Options`.
