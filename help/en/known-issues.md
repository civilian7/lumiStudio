# Known issues

Problems in lumiStudio 0.4.0 that are not fixed yet, and how to avoid them. Those that can lose a value or store a wrong one come first.

What was deliberately made different from Delphi is not listed. If you run into a problem that is not here, please report it on [GitHub](https://github.com/civilian7/lumiStudio/issues).

## Values lost or stored wrongly

### Floating-point numbers in settings and INI files lose their last digits

- **When**: a `Double` is saved in `System.Settings` settings, an INI file, a YAML file, or the registry through `System.Win.RegistryExt`. Only 15 significant digits are kept, so the value read back can differ slightly.
- **What to do**: save the text from `Value.ToString` and read it with `StrToFloat`. Handle amounts as `TDecimal` or `Currency` and save them as text.

### The database rounds decimals without telling

- **When**: a value has more decimals than its column. In MySQL and Oracle, a fraction put into an integer column gives no error either. For integer columns in PostgreSQL and SQL Server, lumi refuses the value, except for `abs(:value)` and `+:value` in PostgreSQL.
- **What to do**: turn on `TDatabase.RaiseOnDecimalLoss` to get an exception. It is on for a `TDatabase` newly placed in the designer; turn it on yourself for one made in code or on an older form. Round values that you pass directly to SQL statements first.

### Floating-point parameters in MyBatis carry only 15 digits

- **When**: a mapper parameter is a `Double` with more than 15 significant digits. `TDecimal` and `Currency` are not affected.
- **What to do**: use `TDecimal` for the parameter.

### Values pasted into a grid are not checked against the limits

- **When**: you paste without opening the cell, or call `EditCellValue` in code. Values outside the column's `MinValue` and `MaxValue` are accepted.
- **What to do**: check them in `OnValidateEdit`, which is also called for a paste.

### A spin box changes values outside its limits without telling

- **When**: you type a number outside the `Min` and `Max` you set on a `TSpinEdit` or `TDBSpinEdit`. With `Max` at 100, typing 1000 stores 100.
- **What to do**: use `TNumberEdit` where the user has to be told.

### A date box drops text it cannot read

- **When**: you type text that is not a date and leave the box. It beeps and goes back to the previous date.
- **What to do**: show important dates again and ask for confirmation before saving.

### Saving a spreadsheet removes what it does not support

- **When**: `TSpreadsheet` opens and saves an Excel file with charts, pictures, conditional formats, data validation, hyperlinks, sheet protection or macros.
- **What to do**: look at `Book.Losses` after opening. If it is not empty, save under another name.

### The last digit of a floating-point constant can be off

- **When**: a constant in the source has many significant digits, or you convert with `Val` or `Str`. In rare cases the last digit is wrong.
- **What to do**: use `StrToFloat` and `Value.ToString` at run time. For amounts, use `TDecimal` or `Currency` instead of floating-point types.

## Databases

| Symptom | When | What to do |
|---|---|---|
| The connection is not encrypted | Connecting without `sslmode` to a MySQL server that has no TLS. The log has a warning. From 0.5.0 the connection will be refused | Turn on TLS on the server and write `sslmode=verify-full` |
| The connection is not encrypted | Connecting without `encrypt` to SQL Server, unless the server forces it. The log has a warning. From 0.5.0 the connection will be encrypted and the certificate checked | Add `encrypt=yes`, and `trustservercertificate=yes` for a self-signed certificate |
| A whole sheet fails in an Excel import | Importing into SQL Server when a single row has a value of the wrong type | Correct the column's values first, or import into a text column and move them from there |
| Date columns are read as text | `date` and `datetime2` columns on a PC that has only an old SQL Server ODBC driver | Install Microsoft ODBC Driver 17 or 18 |
| A table behind a database link cannot be read | `table@link` in `TableName` with Oracle | Make a view or synonym for the link |
| Tables of other schemas are not listed | Reading the lists of tables and columns in PostgreSQL, Oracle and MySQL | Open the table directly, with the schema in its name |
| Importing into a table of another schema fails | The table name of an Excel import contains a dot. The whole is taken as one name | Connect with that schema as the default |
| Filtering, sorting and totals do not work on a calculated field | `fkCalculated` and `fkLookup` fields of a memory dataset | Make it an `fkInternalCalc` field |

## Screens and controls

| Symptom | When | What to do |
|---|---|---|
| The end of the contents is hidden behind a scroll bar | A scroll box shows both a horizontal and a vertical bar | Leave a margin as wide as the bar at the right and bottom of the contents |
| PageUp and PageDown do not scroll | A form with `AutoScroll` on | Use the mouse wheel or the scroll bar |
| A panel stays light | A panel with `Color` set to `clBtnFace` in a dark theme | Remove `Color`, so that it follows the theme |
| Alt+F4 does not close the form | The list of a combo box is open. Only the list closes | Press it once more |
| A screen reader does not find controls | Controls on the pages of a `TPageControl` | Nothing yet |
| Row heights differ from Excel | `TSpreadsheet` with a file that has rows without a height of their own | Set the row heights in Excel and save |
| The build does not report a wrong CSS property name | Rules for a control type such as `Button` or `Edit` | If the look does not change, check the spelling of the property first |

## IDE

| Symptom | When | What to do |
|---|---|---|
| The source of a platform unit does not open, and code completion misses some members. Error reports show addresses instead of line numbers | lumiStudio was installed with the installer, which does not carry the platform's sources | Read the sources in the [repository](https://github.com/civilian7/lumiStudio) |

## Compiler

### Compiles, but the result can differ

| Symptom | When | What to do |
|---|---|---|
| The array is read as it was before it grew | A function called inside the index changes the array's length: `Items[AddItem]` | Put the index into a variable first |
| Text is garbled | `SetString(S, @Source[I], N)` where `S` is a `string` | Pass `PChar(@Source[I])` |
| The result is inexact or infinite | A number is written directly in a call to a function that takes both `Single` and `Double`: `LdExp(1, 1015)`. It is calculated as `Single` | Write the type: `Double(1)` |
| Values are read in the wrong order | Several arguments of one call read the same stream: `Apply(ReadByte, ReadBool)`. The rightmost is evaluated first | Read into variables in order, then pass them |
| A resource is not found | Code in a package reads its resource with `HInstance`, which is the program's handle | Use `FindClassHInstance(TMyClass)` |

### Does not compile

| Symptom | When | What to do |
|---|---|---|
| The compiler crashes | A nested generic type is a parameter or result of a generic method. Using a nested generic type of another unit can do it too | Move the nested type out |
| Internal error 200409241 | A nested procedure uses a `var ShortString` parameter of the outer routine (`-O2` and above) | Use `string`, or copy it into a local variable |
| The implementation does not match the declaration | Overloads that take a generic array and an open array | Give them different names |
| The outer type parameter is not found | A type declared inside a generic method uses the class's type parameter | Move the type to the `private` section of the class |
| `Class type expected` | A type such as `Integer` for a parameter constrained only by `T: constructor` | Remove the constraint |
| A generic callback is refused | A generic `reference to function` returns another generic `reference to function` | Declare the inner type first, under a name of its own |
| Korean names are refused | Korean letters in the names of variables, types or methods | Use English names. Strings and comments can be in Korean |

## Not tested

lumiStudio has not been tested in these environments yet. That does not mean there are problems.

- Windows Server 2019 and Server Core
- Windows 10 1809. This version and Server 2019 have no `icu.dll`, so the `icu` tokenizer of SQLite's full-text search is not available.
- Real barcode scanners and COM port devices
- Moving with `KeyEntry` while a Korean input method is composing
- Wi-Fi and Bluetooth information on a notebook, and Wi-Fi and shared folder functions that need administrator rights
- Printing a form (`Form.Print`) on a real printer
- The workflow of `lumi ci init` on GitHub's runners
