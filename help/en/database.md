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

## Choose a driver by name

`TDatabase.Driver` holds a registered name (`TDatabaseDriver = type string`). In Pascal, keep using `Db.Driver := dbPostgreSQL;` or `Db.Driver := dbSQLite;`. A form file stores the name in quotes.

```text
Driver = "PostgreSQL"
```

Assignments, equality tests and `case` still accept the constants. Replace enumeration operations such as `Ord(Driver)` and `Driver in [...]` with name comparisons. An unknown driver raises an error listing the registered names when assigned in code or when opening a connection loaded from a form.

To add a driver, use `Data.Sql.Drivers`. Register its provider factory and call `RegisterDatabaseDriver` with a `TDatabaseDriverInfo` record in the driver's unit initialization. The record supplies the name, SQL dialect, mapper database ID and default port. Registration replaces any entry with the same name. Call `UnregisterDatabaseDriver` in finalization.

## Create a SQLite file and tables on first open

To keep the products after the application exits, switch the form example from an in-memory database to a file. The DB app template (`DbApp`) uses the same initialization process.

At run time, opening a SQLite connection with `TDatabase` creates the file and any missing parent folders and initializes the tables when all three conditions hold:

- `Params` contains `CreateDatabase=true`. The default is `false`. You can also set it in the connection dialog's options list.
- `Schema` (`TStrings`) contains a SQL script. Separate statements with semicolons.
- The file specified by `DatabaseName` does not exist.

Add `System.IOUtils` to the form unit's `uses` clause. In the button handler, replace only the `if not StoreDb.Connected then` block. Keep the code starting at `Goods.Close;`.

```pascal
  if not StoreDb.Connected then
  begin
    StoreDb.Driver := dbSQLite;
    StoreDb.DatabaseName := TPath.Combine(TPath.GetHomePath, 'Shop\shop.db');
    StoreDb.Params.Values['CreateDatabase'] := 'true';
    StoreDb.Schema.Text :=
      'CREATE TABLE goods (id INTEGER PRIMARY KEY, name TEXT NOT NULL);';
    StoreDb.Open;
  end;
```

In the Object Inspector, create an `OnCreateDatabase` handler for `StoreDb` and add the following code to its body. The handler runs once after the script creates the table and inserts the initial products.

```pascal
  StoreDb.ExecSQL('INSERT INTO goods VALUES (1, ''Pen''), (2, ''Book'')');
```

Restart the application and click the button again. The grid still shows just the two original products. **An existing file, even an empty one,** skips both the script and the event. Your application must handle changes to existing tables separately.

- **Paths**. Relative paths start in the current working directory, which can change when launching from a shortcut. Set the full path before opening the connection as shown above.
- **Initialization errors**. If the script or event handler raises an exception, `Open` fails and leaves no new file. Before returning from the handler, close any datasets you opened and end any transactions you started there.
- **Missing option or script**. SQLite may still create a file, but it will contain no tables.
- **Form designer and in-memory databases**. The form designer creates no file. With the option and script set, `:memory:` runs the script and event on a fresh database every time you open the connection.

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
