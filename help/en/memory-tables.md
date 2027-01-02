# Memory tables and saving changes

`TMemoryTable` is a data set that keeps its rows in memory and remembers what has changed. It is on the **Data Access** page of the palette. Use it to take the rows of a query, let the user edit them, and then save only the changed rows to the database in one go, or send them to another program. Screens that used Delphi's `TClientDataSet` move to it. There is no provider (`TDataSetProvider`): `TQuery` does the reading and the saving.

Use `Data.MemoryDataSet` from the `dbrtl` package. Console projects can use `TMemoryTable` without `vcldb`. Existing code and forms can still use the aliases `TMemTable` and `TMemoryDataSet`. Saving a form writes `TMemoryTable`.

Define columns and initial data with `FieldDefs` and `Rows`. Calling `AddField` or `DeleteField` also updates `FieldDefs`. Reopening the table keeps its rows unless the field definitions changed. When migrating code, replace uses of the removed `Schema`, `DesignRows` and `CaptureDesignData` members with field definitions and initial rows.

## Read, edit, save

Put a `TMemoryTable` on the form, and a `TQuery` that knows the table to save to. The `TQuery` need not be open.

```pascal
GoodsQuery.Database := MainDatabase;
GoodsQuery.SQL.Text := 'select id, name, price from goods where kind = :kind';
GoodsQuery.TableName := 'goods';

GoodsTable.UpdateDataSet := GoodsQuery;       // or in the inspector

GoodsQuery.Open;
GoodsTable.Data := GoodsQuery.Data;           // takes the rows
GoodsQuery.Close;

// once the user has edited them
if GoodsTable.ChangeCount > 0 then
  GoodsTable.ApplyUpdates;
```

`ApplyUpdates` saves the changed rows in one transaction. A row being edited is posted first. The INSERT, UPDATE and DELETE statements are made from `TableName` and the primary key of that table, and write only the columns that changed. To use statements of your own, set `SQLInsert`, `SQLUpdate` and `SQLDelete` of the `TQuery`. A key that the server generates is put into the row after the save.

The database is asked for the primary key once, at the first save. For a table without one, a view or a synonym, set `KeyFields` to the columns that name one row (`'code'`, or `'doc;line'` for several). Without them the save raises before anything is written; a unique index is not used in place of a primary key. The key columns must be in the data set, so put them in the `SELECT`.

A field of a new row that was given no value is left out of the INSERT statement. The column gets its default (`DEFAULT`) from the database, and the row shows it after the save. To save NULL, clear the field on purpose, as in `FieldByName('qty').Clear`; `OnNewRecord` is a good place for it. With an `SQLInsert` of your own, the parameter of a field without a value is NULL.

On SQL Server and MySQL, reading the defaults takes one more `SELECT` for every new row. A program that imports many rows and does not look at them again should turn off `FetchDefaults` of the `TQuery` or `TTable`. The database still puts the defaults in; only the fields of the row look empty. Key fields and the numbers the server gives are read all the same. On PostgreSQL, Oracle, SQLite and MariaDB 10.5 or later the `INSERT` statement returns the defaults itself, so there is little reason to turn it off.

An identity, serial or `AUTO_INCREMENT` column that is left empty is numbered by the server. A value you put there is saved as it is.

The first value of a field in a new row can also be written in `DefaultExpression` of the field. `Append` and `Insert` put it in before `OnNewRecord`.

```pascal
OrdersQuery.FieldByName('status').DefaultExpression := '''new''';       // 'new' in the inspector
OrdersQuery.FieldByName('made').DefaultExpression := 'NOW';
OrdersQuery.FieldByName('due').DefaultExpression := 'CURRENT_DATE + 7';
```

- Text goes in single quotes. Numbers, `TRUE`, `FALSE`, `NULL` and arithmetic work too.
- The functions are `NOW`, `CURRENT_DATE`, `CURRENT_TIME`, `NEWGUID()` and those of `Filter`. The program works the expression out, so functions of the database cannot be used.
- Other fields cannot be used. Set a value that depends on another field in `OnNewRecord`.
- It is a value the row was given: it goes into the INSERT statement, before the default of the database. A key that came from the master is left as it is.
- A new row in which the user changed nothing is still dropped, not saved.
- When the expression is wrong, or the value does not fit the field, `Append` raises an exception with the name of the field, and there is no new row.

It is the same in `TQuery`, `TTable`, `TMemoryTable` and `TRestDataSet`. Calculated and lookup fields ignore `DefaultExpression`.

`OnValidate` of a field checks a new value. It is called before the value goes into the field. When it raises an exception, the value stays as it was and `OnChange` is not called. The field gives the new value inside the event.

```pascal
procedure TOrderForm.AmountValidate(Sender: TField);
begin
  if Sender.AsCurrency < 0 then
    raise EDatabaseError.Create('The amount cannot be negative.');
end;
```

A check that one expression can make goes into `CustomConstraint`, also in the designer.

```pascal
OrdersQuery.FieldByName('discount').CustomConstraint := 'x >= 0 and x < 100';
OrdersQuery.FieldByName('discount').ConstraintErrorMessage := 'The discount is from 0 to below 100.';

var Period := OrdersQuery.Constraints.Add;      // a condition of the whole record
Period.CustomConstraint := 'ends_on >= starts_on';
Period.ErrorMessage := 'It ends before it begins.';
```

- The condition of a field is checked when a value is put into it and at `Post`. Those in `Constraints` are checked at `Post`.
- The expression is that of `Filter`. In the condition of a field, one name that is not a field (`x` above) is the value of the field.
- As with CHECK in SQL, a comparison with NULL passes. To require a value, set `Required` of the field or write `x IS NOT NULL`.
- An expression that cannot be read raises an exception with the field and the expression. It is never skipped.
- Loaded rows are not checked. A row is checked when it is changed and posted.
- `ImportedConstraint` is SQL of the server. It is kept but not checked.

`Post` raises an exception when a field with `Required` is empty. In a `TRestDataSet`, a field that only the server's contract requires passes when it was not touched, because the server fills in numbers and defaults. A value that was cleared does not pass.

## Calculate a field with an expression

With the data set closed, set `TField.CalcExpression` on a persistent `fkCalculated` or `fkInternalCalc` field. For example, multiply the current row's `Price` and `Qty` fields to get a sortable total. This replaces the event handler in the next example.

```pascal
LinesTotal.FieldKind := fkInternalCalc;
LinesTotal.CalcExpression := 'Price * Qty';
```

The expression uses the same syntax and functions as `Filter`. A Boolean field can use `Qty > 0 AND Price IS NOT NULL`. You can reference other expression fields in the same row in any declaration order. A missing operand in the multiplication yields `NULL`. Numeric results are rounded to the field's precision and text is truncated to `Size`.

When the data set opens, an invalid expression, a circular dependency or an incompatible field kind raises `EDatabaseError` naming the field. If you also handle `OnCalcFields`, it runs after the expressions and can change their results.

## Calculated fields that are stored

A `fkCalculated` field is worked out each time it is shown, so it cannot be used for sorting or totals. With `FieldKind` set to `fkInternalCalc` the value is kept in the row, and sorting, filters and `Aggregates` can use it.

```pascal
procedure TOrderForm.LinesCalcFields(DataSet: TDataSet);
begin
  if DataSet.State = dsInternalCalc then
    LinesTotal.AsCurrency := LinesPrice.AsCurrency * LinesQty.AsInteger;   // the stored one
end;
```

- `OnCalcFields` comes separately with `State` at `dsInternalCalc` and at `dsCalcFields`. The first can change `fkInternalCalc` fields only, the second `fkCalculated` fields only.
- It is worked out again when a field of the row changes, and when rows are loaded or refreshed.
- It is not a change, and it is not sent to the server.
- It is the same in `TMemoryTable`, `TQuery`, `TTable`, `TJsonDataSet` and `TRestDataSet`. The last two have no `Aggregates`.
- `TJsonDataSet` and `TRestDataSet` do not put the value into the JSON array. When the server sends a value of the same name, the one from `OnCalcFields` is shown, and the server's is not sent back.

- It checks what the user edits, what the program assigns, and `Clear`. It is called under `DisableControls` too, and for memo and BLOB fields.
- It is not called when rows are loaded, when `Data` or a delta is put in, for a search key, or for the first value from `DefaultExpression`. Nor is it called for calculated (`fkCalculated`) and lookup fields.
- When it refuses a value in a data control, the focus and the typed text stay in the control. In a grid the cell stays open. Esc goes back to the value of the field, and the control can be left.
- Check fields against each other in `BeforePost`.

| Call | When a row cannot be saved |
|---|---|
| `ApplyUpdates` | Rolls everything back and raises. All changes stay. |
| `ApplyUpdates(0)` | Rolls everything back and returns 1. All changes stay. |
| `ApplyUpdates(10)` | Skips up to 10 rows and saves the rest. Only the rows that failed stay as changes, and their number is returned. Beyond 10, everything is rolled back. |
| `ApplyUpdates(-1)` | Saves every row it can, without a limit. Only the rows that failed stay as changes, and their number is returned. |

The number means what it means in Delphi. `ApplyUpdates(-1)` and `ApplyDelta(…, -1)` called on a `TQuery` or a `TTable` are different: there -1 is the default, and the first error rolls everything back and raises.

The reason comes to `OnReconcileError` of the `TQuery`. `raCancel` puts the row back to its old values; `raSkip` leaves it as a change.

```pascal
procedure TGoodsForm.GoodsQueryReconcileError(ASender: TObject; const ADelta: TDeltaRecord;
  const AError: string; var AAction: TReconcileAction);
begin
  Problems.Add(AError);
  AAction := raSkip;
end;
```

On Oracle and PostgreSQL too, write `TableName` and the field names as you would in SQL: `goods` is read as `GOODS` on Oracle. A table made in double quotes, such as `"Goods"`, is written in exactly those letters; when there is a table of that very name, it comes first.

For a table of another schema or database, write the names with points between them.

| `TableName` | The table |
|---|---|
| `sales.goods` | `goods` of the schema `sales` (a database on MySQL, a name given with `ATTACH` on SQLite) |
| `shop.dbo.goods`, `shop..goods` | `goods` in the database `shop` of SQL Server |
| `sales.[order details]`, `"my.shop"."Goods"` | Put a part with a space or a point in `"…"`, `[…]` or `` `…` ``. All three work on every database. |

A table whose own name has the point in it (one named `sales.goods`) comes first, so a name with points costs one more question when it is opened. When every part is quoted, they are taken as written, without that question.

## Rows that somebody else changed first

So that a row changed by somebody else since you read it is not overwritten, its values in the database are read before the save and compared with the old ones. If they differ, an `EUpdateConflict` names the field and both values, and nothing is saved. `UpdateMode` of the `TMemoryTable` says what is compared.

| `UpdateMode` | Compares |
|---|---|
| `upWhereChanged` | The fields you changed. The default of `TMemoryTable`. When somebody else changed another field, both changes stay. |
| `upWhereAll` | Every field that is not a BLOB, for deleted rows too. |
| `upWhereKeyOnly` | Nothing. The last save wins, and a change by somebody else is not noticed. The default of `TQuery` and `TTable`. |

Every mode tells you when the row is gone. The first two ask the database once more for each edited row.

- With a `SQLUpdate` of your own the values are not compared. Put `:OLD_FieldName` into its condition; when it finds no row, that is told as a conflict. MySQL also reports 0 rows for a row set to the values it already had, so there it is not told.
- When a trigger or the scale of a column changes what was saved, memory does not have that value. Read the row again before you edit the same field again; otherwise it looks like a conflict.

## Several tables in one transaction

What must be saved together, such as an order and its lines, needs a transaction of your own. Saved rows leave the change log before the `Commit`, so take `Data` beforehand to go back to. It holds the change log too.

```pascal
var HeadBefore := HeadTable.Data;
var LineBefore := LineTable.Data;
MainDatabase.StartTransaction;
try
  HeadTable.ApplyUpdates;
  LineTable.ApplyUpdates;
  MainDatabase.Commit;
except
  if MainDatabase.InTransaction then
    MainDatabase.Rollback;
  HeadTable.Data := HeadBefore;
  LineTable.Data := LineBefore;
  raise;
end;
```

When `ApplyUpdates` fails inside a transaction, only the rows that call saved are undone, and the changes stay. What was done before it is still in the transaction: put the error right and call it again, or call `Rollback`. After an error that ended the transaction on the server (a deadlock, `XACT_ABORT` of SQL Server), and on an ODBC database without savepoints, call `Rollback`.

## Looking at changes and taking them back

| Name | What it does |
|---|---|
| `ChangeCount` | The number of changed rows |
| `UpdateStatus` | Whether the current row is `usUnmodified`, `usModified`, `usInserted` or `usDeleted` |
| `Field.OldValue` | The value before the edit |
| `StatusFilter := [usDeleted]` | Shows only rows of that status, deleted ones too. `[]` goes back to normal. |
| `RevertRecord` | Puts the current row back to its old values |
| `UndoLastChange(True)` | Takes back the last change and goes to its row; False when there is none |
| `SavePoint` | Read it, and assign it later to go back to that moment |
| `CancelUpdates` | Drops all changes |
| `MergeChangeLog` | Makes the values of now the old ones. Call it only after saving them yourself. |

## Sending only the changes

`Data` is every row with the change log; `Delta` is the changed rows alone. Both are an `OleVariant` for lumi programs to exchange; the format is not that of Delphi's `Data`.

```pascal
Received.Data := GoodsTable.Delta;            // takes the changed rows
Received.UpdateDataSet := GoodsQuery;
Received.ApplyUpdates;                        // saved where the database is
```

For a web API, or to look at them, use JSON.

```pascal
Body := GoodsTable.DeltaToJSON;
Received.LoadFromJSONText(Body);
```

```json
{"schema": [{"name": "id", "type": "ftInteger", "size": 0}],
 "changes": [{"status": "modified", "before": {"id": 1}, "row": {"id": 7}},
             {"status": "deleted", "before": {"id": 2}}]}
```

`SaveDeltaToFile` and `SaveDeltaToJSON` write files that `LoadFromFile` and `LoadFromJSON` read. The sender calls `MergeChangeLog` once it has been told that the changes are saved. Called earlier, it leaves nothing to send again after a failure.

`Target.ApplyDelta(Received)` applies received changes to another memory table. `Target` needs an `ixPrimary` index.

An edited row shows as two rows in the receiving data set: first the old one, then the edited one.

## Totals and groups

Write an expression into `Aggregates` and the total follows every change. Money is added as decimals, and NULL is left out. So are rows hidden by a filter or a range.

```pascal
var Total := SalesTable.Aggregates.Add;
Total.Expression := 'SUM(qty * price)';
SalesTable.AggregatesActive := True;
lblTotal.Caption := VarToStr(Total.Value);

SalesTable.AddIndex('byCustomer', 'customer;sale_date', [], '', '', 1);
SalesTable.IndexName := 'byCustomer';
var PerCustomer := SalesTable.Aggregates.Add;
PerCustomer.Expression := 'SUM(price)';
PerCustomer.IndexName := 'byCustomer';
PerCustomer.GroupingLevel := 1;               // the total of the customer of the current row
```

`GetGroupState(1)` tells whether the current row is the first (`gbFirst`) or last (`gbLast`) of its group. In a group of one row it is both.

## Two views of the same rows

`CloneCursor` shares the rows instead of copying them. Filter, order and current row are separate. An edit on one side shows on the other.

```pascal
UnpaidTable.CloneCursor(SalesTable, True);
UnpaidTable.Filter := 'paid = False';
UnpaidTable.Filtered := True;
```

## Differences from Delphi

- There is no `FileName`, Delphi XML file (`dfXML`), .cds file or `DataSetField` (nested data sets). Read and write files yourself with `LoadFromFile` and `SaveToFile`.
- A `fkInternalCalc` field is worked out again whenever a field of its row changes. When the database sends a column of that name, the value of `OnCalcFields` comes first.
- There is no `ProviderName` and no connection to a remote server.
- Items of `Aggregates` start with `Active` True. `AggregatesActive` starts False, as in Delphi.
- With `DetailFields` empty, the fields named like those of `MasterFields` are the link, or the fields of the current index when there are none.
- `SUM` and `AVG` of a text field are NULL, not 0.

## `Data.DB` in a class that descends from it

In a method of a class that descends from `TMemoryTable` or `TQuery`, the `Data` in `Data.DB.ftString` is the property, not the unit. `Data` is an `OleVariant`, so it compiles and raises `Invalid variant operation` when it runs. Have `Data.DB` in `uses` and write `ftString` or `TFieldType.ftString`.
