# lumiStudio 0.4.0

Most of the work in 0.4.0 went into exact values and data entry screens. Amounts are calculated and stored as decimals, and input that cannot be read no longer slips through to a save. Forms can be filled in without the mouse. Reports, a spreadsheet, a ribbon, MDI and barcode reading are new, and `lumi migrate` converts Delphi projects.

Coming from 0.3.1, you have to rebuild every project, and many units and types have new names. This release also fixes defects that stored wrong numbers and BLOBs, so please read these two sections:

- [Check your stored data](#check-your-stored-data)
- [Before you upgrade](#before-you-upgrade)

## Check your stored data

Up to 0.3.1, values could be read or stored wrongly in the cases below. If one of your screens matches, check the rows that were edited with it. Upgrading to 0.4.0 does not change values that are already stored.

| If you did this in 0.3.1 | This could happen |
|---|---|
| Read with a `TQuery` into a `TBCDField`, `TFMTBCDField`, `TLargeintField` or `TFloatField` created on the form | A completely different value was read and stored. For example, -1.25 in a `NUMERIC(12,2)` became -461506371814791.5776. |
| Read a large integer column such as `BIGINT` with a `TIntegerField` or `TSmallintField` | 6000000000 was read as 1705032704, and -7 was stored as 4294967289. |
| Edited a row that has a BLOB column with a `TQuery` or `TTable` | Text such as `(BLOB 300 bytes)` was stored in the BLOB, even if you changed only another column. |
| Read a large BLOB in parts | You could get the contents of another row or column. |
| Worked with amounts of many digits, or divided with `BCDDivide` | The last digits were lost on the way through a `Double`. 1000000 ÷ 1.1 gave 909091. Expressions in the memory dataset did the same. |
| Saved without leaving a spin, search, tag, font size or date range box | The value typed last was missing. |
| Saved a new row with columns that had no value | NULL was stored instead of the database's default. |
| Saved a filtered memory dataset to a file | The rows hidden by the filter are not in the file. |
| Used totals in a grid or pivot that has cells with separators, such as "1,234" | Those cells were left out, so the total was too small. |
| Ran an Excel import that replaces a table, and it failed halfway | The table was left empty. |
| Ran a statement from `GenerateDelete` without setting a key | The first column was used as the condition, so other rows could be deleted too. |
| Started an application while another program had its settings file locked | The settings were overwritten with the defaults. |

Text converted to a floating-point number could also be off in its last bit. That is fixed; recalculate floating-point values that you compare exactly.

## Before you upgrade

### Building and names

- **Rebuild everything.** The format of compiled units has changed. Build your projects and your own packages from scratch.
- **`System.JsonDataObjects` is now `System.Json`.** The old name is gone. Change your `uses`.
- **The `SC` prefix is gone.** About 800 names changed. `SCInputQuery` is `InputQuery`. For some names dropping the prefix is not enough: `SCShellExecute` is `ShellOpen`.
- **`TDb…` is now written `TDB…`.** Only the case changed, so old code still builds.
- **Some units moved.** `Vcl.Settings` is `System.Settings`, `Vcl.CommandLine` is `System.CommandLine`, `Vcl.Rtti` is `System.TypInfoExt`, and `Data.MemDS` is `Data.MemoryDataSet`. `Vcl.PaintBox.Script` is gone; use `TFormScript` in `Vcl.Script`.
- **Some units were removed.** Most of them duplicated other units or were unused.

  | Removed | Use instead |
  |---|---|
  | `System.FileWatcher` | `TFolderMonitor` |
  | `System.TaskScheduler` | `TScheduledTasks` |
  | `System.PerfMonitor` | `TPerfCounters` |
  | `System.ShellExec` | `TProcess` (`System.Process`) |
  | `System.IOUtilsExt`, `System.RegExExt` | `System.IOUtils`, `System.RegularExpressions` |
  | `System.Service` and its units, `System.EventBus`, `System.Concurrent`, `System.AutoStart`, `System.Elevate`, `System.Storage` | Nothing. If you use them, copy the source from 0.3.1 into your project |

- **`TDataWindow` and `TGridSource` were removed.** To show data from a REST server, connect `TRestConnection`, `TRestDataSet`, `TDataSource` and `TDBGrid`.
- **There are fewer chart types.** `TChart` draws line, area, bar, range, scatter, candlestick, OHLC and pie charts. The 3D charts, heat maps, gauges, Sankey diagrams, maps and ECharts options of 0.3.1 are not in this release. If your application uses them, decide on an alternative before you upgrade. Adding a type that is not there draws nothing and writes a warning to the debug output. The engine units were renamed from `Vcl.Chart.*` to `Charting.*`.
- **The packages were split by feature.** Pivot, barcode, docking, Excel export and others have packages of their own. Programs need no change. In your own packages, add the ones you need to `requires`.
- **Use `TNumberEdit` and `TDBNumberEdit` instead of `TCalcEdit` and `TDBCalcEdit`.** The old components are still there but will be removed.

These changes show up as compile errors:

| Member | 0.4.0 |
|---|---|
| `TEdit.BorderStyle` | Delphi's `TBorderStyle` (`bsNone`, `bsSingle`). The kind of line is set with `BorderLine`. |
| `TComboBox.OnDropDown` | A `TNotifyEvent`. Fill the items in `OnFillItems`. |
| `OnDrawItem` of lists and combo boxes, `OnDrawTab` of tabs | The same events as in Delphi. Move code that drew with Direct2D to `OnPaintItem` and `OnPaintTab`. |
| `TListBox.Style`, `TProgressBar.Style` | Delphi's properties. CSS classes go into `StyleClass`. |
| A form's `OnClose` | Takes `var Action: TCloseAction`. |
| `ToggleState` | Renamed to `Toggle`. |

### How data entry behaves

- **Unreadable input blocks saving.** While a box holds text that cannot be read as its date or number, the default button and buttons with a `ModalResult` such as `mrOk` do not work. Call `FinishInputs` in your other save buttons. If a form handles such text itself, turn on `AllowsUnreadInput`.
- **Menus, tool buttons and shortcuts commit the typed value first.** With a command that takes no focus, the value reaches the field before `OnClick` is called. Set `FinishesEdit := False` on cancel buttons of your own. To turn this off for the whole application, set `Application.FinishBeforeCommands := False`.
- **Key events work as in Delphi.** `KeyPreview` is off by default; when it is on, the form gets the key first. Turn it on if your code relies on the form's `OnKeyDown`.
- **`EnterMovesFocus` is now another name for the new `KeyEntry`.** Turning it on also changes what the arrow keys and Esc do.
- **Setting `TEdit.Text` in code fires `OnChange`.** Use a flag if you need to tell it from user input. `TPageControl.OnChange` fires only when the user changes the tab.
- **A modal form asks `OnCloseQuery` once, however it is closed.** If you ask there whether to save, it now also asks when the form closes with OK. Check `ModalResult` to tell the cases apart.
- **Values set after `inherited` in a form's constructor win over the form file.** `CreateNew` does not read the form file.
- **`Color` and `Font.Color` are really painted.** Colors that had no effect before and were left in a form can now appear. Delete the ones you do not want from the form file.
- **The `Font` of a form or frame applies to controls that have no font of their own.** If an old form file names a font, the screen may look different.
- **`TSpinEdit` has no default limits.** It used to stop at 0 and 100 even if you set nothing. If you need that, set `Max` to 100. The same number for `Min` and `Max` means no limit.
- **One rule rounds floating-point numbers for display.** 1.005 with two decimals is 1.01 everywhere. `FormatFloat`, and grids that use `DisplayFormat`, used to show 1.00.

### Databases

- **If a MySQL server supports TLS, the connection now checks its certificate and host name.** A server with a self-signed certificate is refused. Give the certificate authority's file in `sslca`, or set `sslmode=require` to encrypt without checking. A server without TLS is connected in plain text, with a warning in the log.
- **Notice: from 0.5.0, MySQL connections use TLS by default.** Without an `sslmode`, a server that has no TLS will be refused. If you will keep using such a server, write `sslmode=disable` now. `TMySQLDatabase.Encrypted` tells whether a connection is encrypted.
- **Notice: from 0.5.0, SQL Server connections are encrypted by default too.** For now a connection without `encrypt` does not ask for encryption, and the log has a warning. Write `encrypt=yes`; for a server with a self-signed certificate add `trustservercertificate=yes`. To go on without encryption, write `encrypt=no`.
- **INSERT leaves out columns that have no value.** The database's default applies. To store NULL, call `Clear` on the field.
- **`Required`, `OnValidate` and `CustomConstraint` are really checked.** Values that were stored before may now raise an exception.
- **Failures are no longer hidden.** A lost connection, a failed commit and an error in a later one of several statements are raised as exceptions. `Open` on a statement without a result raises `ENoResultSet`.
- **No UPDATE or DELETE is made without a key.** `GenerateUpdate` and `GenerateDelete` raise an exception if they do not know the key. With `KeyFields` empty, the primary key is looked up. In MyBatis, an update or delete whose conditions have all dropped out is stopped with `EMyBatisError`. To change a whole table, turn on `TMyBatis.AllowsAllRows`.
- **`Refresh` and reloading raise an exception while changes are unsent.** Send them with `ApplyUpdates` or cancel them first.
- **Some columns have another field type.** SQLite's integer columns and MySQL's `INT UNSIGNED` are `TLargeintField`. Replace such fields if you created them on a form. Putting a value out of range into a `TIntegerField` raises an exception.
- **SQLite encryption is stricter.** Giving a password for an unencrypted file is an error, and a new file is encrypted from the start.
- **Copying or exporting from a grid gives the values, not the displayed text.** Dates are `yyyy-mm-dd`, and numbers of more than 15 digits go to Excel as text. Check any program that reads these files.

### Running and the command line

- **When a program ends, it waits at most 10 seconds for `TTask` work.** If some work must not be cut off, wait for it with `ITask.Wait` before the end. `TThreadPool.ExitTimeout` changes the time.
- **`lumi` does nothing and ends with exit code 2 when it gets an unknown command or option.** A wrong option in a build script now shows. `lumi tests` also counts a test program that crashes as failed.

### Network

- **The server and the low-level network units changed.** Code that only sends requests with `THttpRequest` and `TRestClient` mostly compiles as it is.
- **A server handler takes a single `THttpContext`.** Read the request from `AContext.Request` and send the reply with `AContext.Reply`. `AHandled` is gone; delete it.
- **`THttpServer` is a class.** Whoever creates it frees it. `Start` raises no exception, so check `Ok` of the `TNetError` it returns.
- **`TUtils` in `System.Utils` is gone.** The unit's other functions are still there.

  | 0.3 | 0.4 |
  |---|---|
  | `BytesToHex`, `BinToHex` | `THashIO.ToHex` (`System.Hash.IO`), in lower case as before |
  | `HexCharToByte` | `THashIO.FromHex`, which converts the whole text at once |
  | `GetString(bytes)` | `TEncodingDetector.DecodeToString` (`System.EncodingDetect`) |
  | `GetString(bytes, encoding)` | `encoding.GetString`, which does not remove a BOM |
  | `GetGUID` | `TGUID.NewGuid.ToString`, which includes braces and hyphens |
  | `RandomStr` | `TCrypt.RandomBytes` (`System.Crypt`) for tokens and passwords, `THash.GetRandomString` (`System.Hash`) for temporary names |
  | `CompareStringIncludeNumber` | `TStringsExt.NaturalCompare` (`System.StringsExt`) |

The table of units and the examples are in "What changed in the network library" below.

## New features

### Data entry

- **`TNumberEdit`, `TDBNumberEdit`**: amounts and quantities as decimals. Type `=1200*3+500` and the box holds 4,100; F4 opens a calculator.
- **Filling in forms by keyboard**: with `KeyEntry` on, Enter and the arrow keys move between boxes. Dates can be typed short, and combo boxes find items by Korean initial consonants or by code. It is on in new projects made with the IDE.
- **`TFieldPanel`**: lines up labels and boxes without a position for each one.
- Combo boxes and list boxes can be filled from JSON, and dialogs can close by themselves after a set time.

### Amounts and data

- **`TDecimal`**: a decimal type that calculates without floating-point error. `TMathExpression` evaluates expressions written as text, in decimals.
- **`RaiseOnDecimalLoss`**: a value with more decimals than its column raises an exception instead of being rounded. It is on for a `TDatabase` newly placed in the designer.
- **Saving changes with `TMemTable`**: edits are collected and sent with `ApplyUpdates`. A row that someone else changed in the meantime is reported as `EUpdateConflict`. Totals and groups, cloned cursors, and saving to files and JSON work too.
- **`CommandTimeoutMs`** stops statements that take too long, and executed SQL can be traced.
- Old Excel files (`.xls`) can be read. Pascal units can be generated from MyBatis mappers, and faulty mappers are reported at build time.

### Reports and spreadsheet

- **`TReport`, `TReportViewer`**: preview and print reports with bands, tables, charts, barcodes and scripts. They export to PDF (including PDF/A and passwords), Excel and HWPX. Templates are `.lumireport` XML files. A visual designer is not part of this release.
- **`TSpreadsheet`**: open, edit and save `.xlsx` files on a form, with formulas, filters, tables and cell styles. Charts, pictures, conditional formats and macros are not supported, and **saving removes them from the file**. Check `Book.Losses` first to see whether the original had any.

### Screens

- MDI works with the same names and in the same way as in Delphi. There is also an Office-style ribbon with a Backstage.
- Dragging between controls, printing a form or saving it as a picture, and a form's `AutoScroll` work. `AutoScroll` works in the designer too.
- Delphi code that paints on the `Canvas` in `OnPaint` can be used as it is.
- SVG draws more elements, and `SvgNotDrawn` tells what could not be drawn. AVIF pictures can be read.
- Screen readers and other assistive technology can read and operate more controls.
- New components include a slide show, an about box, PIN entry and global hotkeys. `TAiChat` is a chat with an AI model.

### Devices and Windows

- **Barcodes**: `TBarcodeReader` finds barcodes in pictures. `TBarcodeScanner` takes scanners connected as a keyboard, by COM, HID or network, and `TPhoneScanner` uses a phone's camera as a scanner.
- **System monitoring**: components for folders, services, the event log, scheduled tasks, the network, devices, processes and performance counters. `TSysInfo.ToJson` collects diagnostic data.
- Text can be read aloud or saved as WAV, and sound can be played.

### Moving from Delphi

`lumi migrate` converts Delphi forms, units and project files into a new folder. It does not change the originals. It covers the standard components that come with Delphi. What it cannot convert stays in the form as a comment and is listed in a report. With `--check` it shows the result without writing files.

### Command-line tools

| Command | What it does |
|---|---|
| `lumi lint` | Finds code that compiles but is probably wrong |
| `lumi format`, `lumi uses` | Tidies the sources, and shows units that use each other in a circle |
| `lumi tests` | Runs only what changed (`--changed`), only what failed (`--failed`), or several projects side by side (`--jobs`) |
| `lumi package` | Makes an installer. Needs Inno Setup |
| `lumi ci init` | Makes a GitHub Actions workflow |
| `lumi client` | Makes a unit that calls a service, from its routes or an OpenAPI document |
| `lumi manual` | Makes the application's user manual |
| `lumi terms`, `lumi phrases` | Checks Korean screen texts against a dictionary |
| `lumi lib add` | Adds component packages to the platform |

`lumi lib` rebuilds only the packages that changed.

### IDE

- The options dialog is arranged as in Delphi. Project templates, a theme editor and a language editor are new.
- Tests can be run from the editor's margin. Find in Files uses ripgrep and is faster.
- A unit's class relations and a routine's flow can be viewed as diagrams.
- The debugger evaluates expressions, and files changed outside the IDE are read again.

## What changed in the network library

The network layer was rewritten; the Delphi-Cross-Socket code is no longer in it. Code that uses the server or the low-level units directly has to be changed. Code that sends requests with `THttpRequest.New(...)` mostly compiles as it is.

### Units that are gone, and what to use instead

| 0.3 | 0.4 |
|---|---|
| `Net.HttpServer`, `Net.HttpRouter` | `Net.Http.Server`, `Net.Http.Router`, `Net.Http.Exchange` (request and reply) |
| `Net.HttpClient` (`IHttpClient`) | `Net.Http.Client` (`THttpClient`) |
| `Net.HttpMiddleware` | `Net.HttpFilters` (`THttpFilters`) |
| `Net.HttpParams`, `Net.HttpUtils` | `Net.Http.Headers`, `Net.Http.Cookies`, `Net.Http.Multipart`, `Net.Url` |
| `Net.WebSocketServer`, `Net.WebSocketClient` | `Net.WebSocket.Server`, `Net.WebSocket.Client` |
| `Net.Socket`, `Net.Server`, `Net.TcpClient` | `Net.Links`, `Net.Listener` |
| `Net.SslSocket`, `Net.OpenSSL` | `Net.Tls`, `Net.Tls.Link` |
| `Net.UdpSocket`, `Net.RawSocket` | nothing: use `Winapi.Winsock2` directly |

These features are gone:

- Regular expressions in a route (`:id(\d+)`). Check the value in the handler.
- Directory listings, and broadcasting to all WebSocket connections. To broadcast, keep a list of connections and send to each.
- These middlewares: `ForwardedHeaders`, `ClientAddr`, `Vhost`, `Paginate`, `SlowDown`, `HealthCheck`, `Metrics`, `MethodOverride`, `Favicon`, `CacheControl`, `LastModified`, `ContentNegotiation`, `AcceptLanguage`, `Logger`, `Timeout`, `TraceContext`. `BodyLimit` is now `Server.Options.MaxBodyBytes`, and `AccessLog` is in `Net.HttpAccessLog`.

The packages were split as well, into `netbase`, `tlsbase`, `httpbase`, `httptls`, `httpserver` and others. A program needs no change. A package of your own must list in `requires` the packages that contain the units it uses, and must be built again.

### Server: the new shape of a handler

A handler now takes one parameter, a `THttpContext`. The request is `AContext.Request`, the reply is `AContext.Reply`. There is no `AHandled` any more: a request is handled once a reply is sent.

```pascal
program Orders;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Json, Net.Types, Net.Http.Exchange, Net.Http.Server;

begin
  var Server := THttpServer.Create;
  try
    Server.Router.Get('/hello/:name',
      procedure(AContext: THttpContext)
      begin
        AContext.Reply.Text('Hello, ' + AContext.Path['name']);
      end);

    Server.Router.Post('/orders',
      procedure(AContext: THttpContext)
      begin
        var Order := autofree ParseJsonObject(AContext.Request.BodyText);
        if Order = nil then
          raise EHttpStatus.Create('A JSON object is expected', 400);

        AContext.Reply.Status := 201;
        AContext.Reply.Json(Order.ToJSON);
      end);

    var Started := Server.Start('localhost', 8080);
    if not Started.Ok then
      raise Exception.Create(Started.Text);

    WriteLn('http://localhost:8080/hello/lumi (Enter: stop)');
    ReadLn;
  finally
    Server.Free;
  end;
end.
```

- `THttpServer` is a class, not an interface. Whoever creates it frees it.
- `Start` raises no exception; it returns a `TNetError`. The address `'localhost'` accepts connections from this computer only, an empty string accepts them on all addresses.
- Limits and time-outs are together in `Server.Options`. Set them before the start. A request body may have up to 64 MB by default; a larger one is answered with 413.
- Turn on https before the server starts. Free the `Acceptor` after the server.

```pascal
{ uses Net.Tls, Net.Tls.Link }
var Tls := TTlsServerOptions.Create;
Tls.Identity := TTlsIdentity.FromFiles('chain.pem', 'key.pem');
var Acceptor := TTlsAcceptor.Create(TTlsServerSettings.Create(Tls));
Tls.Free;
Server.OnLowerProtocol := Acceptor.NewProtocol;
```

### Client

`THttpRequest` and `TRestClient` are used as before. Where you passed an `IHttpClient`, pass a `THttpClient`, and free it yourself once all its requests have ended. If you use `THttpClient` alone, turn on https once.

```pascal
{ uses Net.Http.Client, Net.Http.Client.Tls }
THttpClient.DefaultTlsFactory := OpenSslTls;

var Client := THttpClient.Create;
try
  var Reply := Client.Get('https://example.com/');
  if Reply.StatusCode = 0 then
    WriteLn('No answer: ', Reply.Failure.Text)
  else
    WriteLn(Reply.StatusCode, ' ', Reply.Text);
finally
  Client.Free;
end;
```

`TWebSocketClient.Open` only starts to connect and returns at once. Send the first message in `Handlers.OnOpened`.

### What still compiles but behaves differently

- A certificate that has its name only in the CN and not in the SAN is refused.
- A redirect from `https` to `http` is not followed. An address with `user:password@` in it is refused.
- `THttpClient` remembers cookies only with `UseCookies` on.
- A reply received into memory may have up to 256 MB. Receive larger ones into a file or a stream.
- The server compresses replies with gzip or deflate only. A request body that arrives as gzip is passed on as it is, not decompressed.
- The server does not read `X-Forwarded-For`. Behind a reverse proxy, rate limits and access logs see the proxy's address.
- When a program ends with requests still under way, these end as cancelled, and threads waiting for them go on.

## Main fixes

- 0.3.1 could fail to build projects when it was installed in a folder with Korean characters or on another PC. This is fixed.
- An installed lumiStudio could not build a component package. It can now, and install it.
- Test coverage is shown for a project in a folder with a Korean name too.
- A shell that ended before its terminal was on the screen stayed marked as running. Its end and exit code are reported now.
- The DLLs for databases, barcodes and other features now all load on a fresh Windows without the Visual C++ runtime.
- Conversions between text and numbers are 1.5 to 30 times faster, depending on the value.
- The compiled file of a unit that was deleted or renamed is no longer used in a build.
- A program that ended while other threads were running, or that called `Halt` inside a `TTask`, could raise an access violation or hang. This is fixed.
- Freeing a control inside its own mouse or key event, or a `TWebView` before it was ready, no longer raises an access violation.

## Known issues

- Application settings (`System.Settings`), INI files and YAML files keep only 15 significant digits of a floating-point number. If you need all of them, store the text from `Value.ToString`.
- If a value has more decimals than its column, the database rounds it without an error. Turn on `RaiseOnDecimalLoss` to get an exception.
- Values pasted into a grid are not checked against the column's minimum and maximum. Check them in `OnValidateEdit`.
- A nested generic type as a parameter of a generic method can crash the compiler. Move the type out of its enclosing type.

The rest, with workarounds, is in [Known issues](known-issues.md).
