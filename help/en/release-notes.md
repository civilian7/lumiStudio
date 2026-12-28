# lumiStudio 0.5.0

In 0.5.0, database connections are encrypted by default. If you have programs that connect to MySQL or SQL Server, check the points below first.

For what changed in 0.4.0, see the [0.4.0 release notes](https://github.com/civilian7/lumiStudio/releases/tag/v0.4.0).

## Before you upgrade

Write the options in `TDatabase.Params`, one a line, or add them to the end of the address as `?name=value`.

### MySQL and MariaDB: TLS is required

Without `sslmode`, a connection is made only over TLS, and the certificate and host name are checked. Before, a server without TLS was connected in plain text. If your server supports TLS, nothing changes.

Connecting to a server without TLS fails with "TLS is required but the server does not offer it". The account name and password are not sent. Choose one of these:

- Turn on TLS on the server. If its certificate is self-signed, give the certificate authority's file in `sslca`, or write `sslmode=require` to encrypt without checking.
- To go on without encryption, write `sslmode=disable`. `sslmode=prefer` encrypts only if the server supports TLS.

### SQL Server: encrypted, with the certificate checked

Without `encrypt`, the connection is encrypted and the server's certificate is checked. Before, encryption was not asked for. **A SQL Server on which no certificate was installed uses a self-signed one, so the connection fails.** Choose one of these:

- Install a certificate on the server from an authority this PC trusts.
- To encrypt without checking the certificate, write `trustservercertificate=yes`.
- To connect without encryption, write `encrypt=no`.

On a PC that has only the old driver that comes with Windows (`SQL Server`), `trustservercertificate` has no effect. Install Microsoft ODBC Driver 18.

Connections through a DSN or another database's ODBC driver do not change.

### `HInstance` in a package or DLL is that module's handle

As in Delphi. It used to be the program's everywhere. Code in a package now reads its own resources with `HInstance`. Code in a package or DLL that read the program's resources with it (`LoadIcon(HInstance, 'MAINICON')`) has to change.

- `MainInstance`: the program's handle. It is 0 in a DLL that has an RTL of its own.
- `ProgramInstance` (`System.SysUtils`): the program's handle, and in a DLL that has an RTL of its own, that DLL's.

## New features

### The platform's sources in an installed lumiStudio

The installer carries the platform's sources and line information. Ctrl+click opens platform units, code completion lists the members it used to miss, and error reports show files and line numbers. The sources are there to read: changing them does not affect your builds.

### Encryption options in the database connection window

The window's driver options now include `sslmode` and `sslca` for MySQL, and `encrypt`, `trustservercertificate` and `driver` for SQL Server. When a connection test fails, the whole error is shown and the option to change is selected.

Value lists (`TValueListEditor`) are fixed too. Esc while editing a value cancels that value instead of closing the window. Enter opens the chosen row instead of pressing the window's default button, and confirming a value no longer turns over a check on the next row. Moving through combo, spin and check rows with the arrows leaves their values alone.

### `TIPEdit`, a box for IP addresses

It takes an IPv4 address in four parts and is on the palette's **Additional** page. A dot or a space goes on to the next part, and a whole address can be pasted at once. A number above 255 is shown as an error, not changed to another value. See "Boxes for IP addresses" in the data entry help.

### lumiZip and lumiLog build with an installed lumiStudio alone

The 0.4.0 installer did not include the update launcher's units (`Launcher.*`), so both samples needed a checkout of the lumi repository beside them. The units are now part of the library, in the `vcllauncher` package. You can remove `../lumi/tools/launcher/src` from a project's `paths` or leave it there. In the lumi repository the sources are now in `source/vcl/Launcher`.

### Other open windows are found before an update is downloaded

In an application with the update launcher, **Update** first looks for other running windows of the same program. If there are any, it asks the user to close them and offers **Check again** and **Cancel**. Before, the user was told only after the whole download that the update could not be applied. For an update window of your own there is `OthersRunning` in `Launcher.Client`.

### A grid edit opened as the window appears no longer ends by itself

When `EditorMode` was turned on before the grid was first painted, in `OnShow` for instance, the first painting ended the edit, and the cell could be left with only the beginning of what was typed. Renaming an item of a `TListView` had the same fault. Both are fixed.

### A double click selects the word in an edit box

In `TEdit`, `TMaskEdit` and the like, a double click selected nothing. That is fixed. In `TNumberEdit` it selects the whole number, in `TIPEdit` the part under the pointer, and in a password box everything.

### HRESULT functions in `Winapi.Windows`

`MakeResult`, `IsError`, `HResultCode`, `HResultFacility`, `HResultSeverity`, `HResultFromWin32` and `HResultFromNT` are there, with Delphi's results. The one difference: `HResultFromWin32` returns a negative value, which is an HRESULT already, as it is, like the Windows SDK.

### More of Delphi's Windows API names and parameters

More than 700 names from C structure tags are there, such as `_OVERLAPPED`, `_SECURITY_ATTRIBUTES` and `tagVARIANT`. So are `ACCESS_MASK`, `FOURCC`, `TBStr`, `PBStr`, `TCAGUID`, `CLSCTX_INPROC` and `varObject`. `TCanvas.LockCount` is new, and `TCanvas.Lock` now really makes other threads wait until `Unlock`.

Some COM interfaces now have Delphi's parameters. Code that implements or calls them may need a change:

- `Next` of `IEnumMoniker`, `IEnumString`, `IEnumUnknown`, `IEnumSTATDATA`, `IEnumSTATSTG`, `IEnumOLEVERB`, `IEnumConnections`, `IEnumConnectionPoints`, `IEnumSTATPROPSTG`, `IEnumSTATPROPSETSTG` and `IEnumShellItems` takes the element as a variable, not its address. Write `Next(1, Item, @Fetched)` for `Next(1, @Item, @Fetched)`. Code that passed a pointer variable `P` must pass `P^`: unchanged it still compiles, but overwrites `P` itself.
- The types of the counts changed too. `IEnumSTATPROPSTG` and `IEnumSTATPROPSETSTG` keep `Cardinal`. `IEnumShellItems` has a `Longint` for the fetched count only, and the others for the requested count as well.
- `Next` of `IEnumIDList`, `IEnumFullIDList`, `IEnumGUID`, `IEnumAssocHandlers`, `IEnumExplorerCommand`, `IEnumObjects` and `IEnumResources` takes both the element and the fetched count as variables (`Next(1, Item, Fetched)`), so the count cannot be `nil`. The counts of `IEnumOleDocumentViews` are `Longint`.
- The values of `IEnumVARIANT.Next`, `IPropertyBag.Read` and `IPropertyBag.Write` are `OleVariant`.
- The interface parameters of `IPersistPropertyBag.Load` and `Save` are `const`, and `IErrorLog.AddError` takes a `PExcepInfo`.

`OleCreatePropertyFrame` has Delphi's form, which takes addresses, beside the one it had.

### `lumi form schema` says what the properties are for

With a class named, as in `lumi form schema TButton`, the class and each property come with a `description`, so an AI need not guess from the name and the kind. The words are the comments in the library's sources.

### A text hint stays until something is typed

The hint (`Placeholder`) of `TEdit`, `TComboBox` and their kin went as soon as the box got the focus. It now goes when typing begins. Delphi's `TextHint` goes with the focus.

### Lists in the settings are saved

A `TCollection` or `TStrings` property of an object saved with `Application.SaveSettings` was left out without a word, and the list was empty at the next start. It is now saved and read as a JSON array, also by `Application.Config` and `ObjectToJson`. A `[Secret]` property of a list's item is not saved: keep passwords in properties of the settings object itself.

### The focus mark of a check box fits its text

The dotted focus mark of `TCheckBox` and `TRadioButton` ends where the text ends, not at the control's width.

### Unloading a DLL that had a window no longer hangs

A program hung in `FreeLibrary` when it unloaded a DLL made with lumi that had created a window. The DLL now unloads.

### ZIP work tells how far it is

`TZipFile.OnProgress` tells how many bytes are done while a file is added, read or extracted. `ExtractZipFile` and `ZipDirectoryContents` take it as their last argument. An exception raised in the event stops the work, and an archive being written keeps what was added before.

The columns of a `TDBGrid` also have Delphi's name `Columns[I].FieldName`. `TDatabase` has `Open` and `Close`, the same as setting `Connected`.

### Windows enumerations have their right size

`AsyncStatus`, `TrustLevel`, `NotificationSetting`, `UI_UserConsentVerificationResult`, `JOBOBJECTINFOCLASS` and others were one byte, so Windows could write over the variables beside them in the barcode scanner and in Windows Hello. They now have four bytes, as in Windows. A record that holds one of them and was saved to a file has another size.

### The installer adds a desktop shortcut

"Create a desktop shortcut" is now selected from the start. Clear it if you do not want one. An update from 0.4.0 keeps the choice you made then.

### The installer asks about file associations

The installer has two choices: open lumiStudio files (`.lumiproj`, `.lumigroup`, `.fpr`, `.fpk`, `.form`) with lumiStudio, and open Pascal units (`.pas`) with it. The second is off at first when another app already has `.pas`. An update from inside the IDE does not change file associations. Turning an association off, or removing lumiStudio, gives the type back to the app that had it.

File Association in Tools > Options now looks at the app Windows really uses. If a type is on but does not open with lumiStudio, a line under the list says so and how to change it. In code, `TFileAssoc.State` tells the same, and `TFileAssoc.IsRegistered` is `True` only when the type really opens with this program.

### Pasting several rows into a data grid

Several rows copied from Excel can be pasted over the existing rows of a `TDBGrid` or `TDBBandGrid`. You first see how many rows will be saved and which cells cannot take their value. If you answer Yes, the rows are saved in one transaction, and if one fails, all are taken back. Data that cannot be taken back, such as a REST dataset, does not take several rows, and the message says why.

`PasteFromClipboard` called from code shows no question. It saves several rows only when `OnConfirmSaveRows` allows it. Without a handler nothing is changed and `EGridRowsNotSaved` is raised.

### Delphi's grid and scroll bar events

`TDBGrid` has Delphi's `OnCellClick`, `OnTitleClick` and `OnDrawColumnCell`, with `DefaultDrawColumnCell` and `DefaultDrawing`. `TScrollBar` has `OnScroll`. Handlers written for Delphi work unchanged.

**The parameters of `TDBGrid.OnCellClick` have changed.** It now takes `(Column: TColumn)`, so a handler written with `(Sender, ACol, ARow)` has to be changed. The events of `TGrid` are as before.

### A grid that shows one record vertically

`TDBVerticalGrid` is on the palette under Data Controls. It shows and edits the current record, one row for each field. Without rows of your own, it follows the dataset's fields.

### Stored floating-point numbers read back exactly

A `Double` saved in settings, INI, YAML, the registry, form files, or a memory data set's XML or CSV reads back as the same value. Only 15 significant digits were kept before. Existing files are read as before.

### Values pasted into a grid are checked

Pasted values are held to the same limits as typed ones. Cells that cannot take a value stay as they were, the rest are pasted, and one message lists the refused cells with the reasons. `PasteFromClipboard` can now raise `EGridPasteRefused` in code.

### The compiler warns of risky code

Warnings 4144, 4145 and 4146 are new. 4144 tells of a call that is calculated as `Single` because an integer was passed, as in `LdExp(1, 1015)`. Turn them off with `{$WARN name OFF}` where you do not need them.

### More of generics

- A generic type declared inside a generic type can be used for the parameters and results of methods, from other units, and in expressions. The compiler used to crash on some of these.
- A generic `reference to function` can return another generic `reference to function`.
- `T: constructor` takes types such as `Integer` and `string`; `T.Create` is then the type's default value.
- Overloads that take a generic array and an open array can stand side by side.
- A type declared inside a generic method can use the class's type parameter.
- `TTypeKind` has the name `tkMRecord`. The kind of a managed record is still `tkRecord`.

## Main fixes

- On a display scaled to more than 100%, a visible code editor made the rest of the window draw at 100%. This concerned lumiStudio and every application with a code editor.
- Setting a form's `WindowProc` did nothing. `CloseToTray` and `MinimizeToTray` of `TTrayIcon` did not work because of it.
- lumiStudio did not start again after an update was installed. It does from the update of 0.4.0 to 0.5.0 on. When a file is not saved, or another program uses a file to be installed, the installation does not begin and says why.
- A design package that does not fit the updated lumiStudio disappeared without a word. It stays on the list, and when its source is there you are asked whether to build and install it again.
- A design package with a run-time package of its own could not be installed in the IDE. The packages it needs are looked for in its folder too.
- When a function called inside an index or an expression changed the length of an array or string, the old contents were read or written.
- The arguments of an inlined call were evaluated from the right. They are now always evaluated from the left.
- With `-O3`, a `Double` could be overwritten by the copy of a record.
- When a large record was passed by value and a later argument changed it, the value passed depended on inlining. It is now always the changed one.
- `SetString(S, @Source[I], N)` garbled the text.
- A nested procedure that used a `var ShortString` or open array parameter of the outer routine ended in internal error 200409241.
- Saving NaN or an infinity in settings no longer makes the settings file unreadable.
- Values written after a float, date or time with `TRegIniFile` are no longer lost.
- Numbers such as `1.5E-7` in a form file can be read.
- When several rows are pasted into a data grid and only the first goes in, the other cells are listed. They were dropped silently before.
- A route's `MaxBodyBytes` was ignored when `THttpServer.OnRequest` was assigned. It holds now, and a HEAD request with a body has the limit of the GET route. A request over the limit is answered with 413 before its body is received.

## Known issues

Problems that are not fixed yet, and how to avoid them, are in [Known issues](known-issues.md).
