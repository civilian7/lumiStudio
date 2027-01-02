# RTL/VCL Reference

Look up units, types, functions, properties and working examples.

The RTL provides conversion routines, collections and other runtime facilities. VCL supplies forms, controls and events. A database screen combines a query with a visual control.

## Look up a name

| Symbol | Unit | Guide |
|---|---|---|
| `TryStrToInt, IntToStr` | `System.SysUtils` | [RTL types and functions](rtl.md) |
| `TStringList` | `System.Classes` | [RTL types and functions](rtl.md) |
| `TObjectJson` | `System.ObjectJson` | [Objects as JSON](object-json.md) |
| `TForm` | `Vcl.Forms` | [VCL components and events](vcl.md) |
| `TEdit` | `Vcl.Edit` | [VCL components and events](vcl.md) |
| `TButton` | `Vcl.Buttons` | [VCL components and events](vcl.md) |
| `TMenuItem.AutoCheck`, `Click` | `Vcl.Bar` | [Menu item check state](vcl.md#tmenuitem-check-state-and-click) |
| `TLabel` | `Vcl.Labels` | [VCL components and events](vcl.md) |
| `TCanvas` | `Vcl.Graphics` | [Drawing on Canvas in Paint](canvas-painting.md) |
| `TDatabase, TQuery` | `Data.Sql.Components` | [Query SQLite and bind a grid](database.md) |
| `ExecSQL`, `ExecSQLScalar`, `Open` | `Data.Sql.Components` | [Execute SQL and read results](database.md#execute-sql-and-read-results) |
| `TField.CalcExpression` | `Data.DB` | [Calculated fields](memory-tables.md#calculate-a-field-with-an-expression) |
| `TMemoryTable` (aliases: `TMemTable`, `TMemoryDataSet`) | `Data.MemoryDataSet` (`dbrtl`) | [Memory tables and saving changes](memory-tables.md) |
| `TDataSource` | `Data.DB` | [Query SQLite and bind a grid](database.md) |
| `TDBGrid` | `Vcl.DBGrids` | [Query SQLite and bind a grid](database.md) |
| `TDBGrid.SelectedField`, `ReadOnly` | `Vcl.DBGrids` | [Grid focus and editing](database.md#grid-focus-and-editing) |

## Inspect your installed version

Run these commands with lumi on PATH to list members, inspect an event and search for declarations.

```powershell
lumi api TButton --brief
lumi api TButton.OnClick
lumi api --search TryStrToInt
```

### Trace inheritance and overrides

Run these commands in the project folder to include both project and platform types.

```powershell
lumi hierarchy TButton --depth=1
lumi hierarchy TControl.Paint
lumi hierarchy TButton --depth=1 --json
```

- The first command lists the ancestors of `TButton` and one level of descendants, including `TCalculatorKey`. For an interface, the tree shows implementing classes.
- The second shows where each type declares `Paint`, its visibility, directives such as `virtual`, `override` or `reintroduce`, and whether it calls `inherited`. For example, `TControl.Paint` is a protected virtual method. `TCaptionButton.Paint` overrides it without calling `inherited`.
- The third returns the first result as JSON. The MCP tool is `lumi_hierarchy`.

Without `--depth`, the tree includes complete levels up to a total of 150 descendants. Specify `--depth=n` to see the first n levels. Empty classes private to a unit appear only as a count.

This guide covers selected APIs. Use lumi api for declarations in your build. See [form design](palette.md) and [language syntax](lumipascal.md).

## RTL essentials

- [RTL types and functions](rtl.md)
- [Objects as JSON](object-json.md)

## VCL forms and controls

- [VCL components and events](vcl.md)

## UI programming

- [Entry screens](data-entry.md)
- [Laying out the fields of a form](fields.md)
- [Dialogs that close by themselves](dialogs.md)
- [MDI](mdi.md)
- [Ribbon](ribbon.md)
- [Drawing on Canvas in Paint](canvas-painting.md)
- [SVG pictures](svg.md)

## Data, charts and reports

- [Query SQLite and bind a grid](database.md)
- [Memory tables and saving changes](memory-tables.md)
- [Charts: user's guide](charts-user.md)
- [Charts: programmer's guide](charts.md)
- [Reports](reports.md)

## Devices and system

- [Barcode scanners](barcode-scanning.md)
- [Reading barcodes](barcode-reading.md)
- [Phone link](phone-link.md)
- [Scheduled tasks and system monitors](system-monitoring.md)

## Compatibility and reference

- [Delphi components and lumi components](delphi-components.md)
- [Platform reference](platform-reference.md)
