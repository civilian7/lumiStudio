# Business application platform (MVP)

Data-centric business screens on Win64 (Windows 10+), PowerBuilder-style:
a screen is a declarative form file plus business rules in code; data comes
from REST services through data sets (`TRestDataSet`) shown by data-aware
controls (`TDbGrid`).

Everything runs from the command line, for people and AI agents alike.

## Getting started

```text
.\build-tools.ps1                  bin\lumi.exe, bin\lumilsp.exe, the platform library (lumi lib), bin\lumidesign.exe
python -I tests\run_tests.py       sample self-test, negative builds, LSP session, Win32 structure sizes, design host
dotnet run -c Release --project tools\win32gen   regenerate src\win32 (see tools\win32gen\README.md)
```

## Commands

```text
bin\lumi lib                        platform sources -> lib\win64 (.ppu/.o/.fcp) and redist\win64 (.fpl)
bin\lumi build <project> [--json] [--fix]   mode check, compile, form check (--fix: apply uses fixes)
bin\lumi check <project> [--json]   the same as build (diagnostics only)
bin\lumi run   <project>            build and start the application
bin\lumi package <project> [--config=name] [--check] [--eject]
                                   build, gather out\dist, sign, make the Inno Setup installer (Installers below)
bin\lumi test  <project> [--json]   build the app and its test server, run the self-test
bin\lumi tests <test project> [--coverage] [--junit=file] [--cobertura=file]
                                   build and run the unit tests (LumiTests); exit 3 when a test fails
                                   (--format=msbuild|github|delphi for the messages, on every command)
bin\lumilsp                         language server (LSP over stdio): the same diagnostics in an editor
bin\lumidesign palette [--json]     design host: load the design-time packages, list the registered components
bin\lumidesign check   [--json]     the design-host contract: Register, design mode, unload and reload
```

`--json` prints one object: `{"ok", "command", "output", "diagnostics":[{file,line,column,severity,code,message}], "checks":[...]}`.

## Build layout

Like Delphi's `lib\*.dcu`, applications are built against compiled output
only, never the platform sources:

```text
lib\win64\        compiled platform units (.ppu/.o), package symbols (.fcp), import libraries
redist\win64\     run-time packages (rtl_1.fpl, win32_1.fpl, ui_1.fpl, data_1.fpl), copied next to every
                  application; design-time packages (dclvcl_1.fpl), loaded by a design host only
<project>\out\    the application, its packages, reports
<project>\out\dcu compiled project units
```

A build compiles only what changed. Project units are compiled again when
their source or form file changed; all of them when the compiler or the
platform library changed (`out\dcu\build.stamp`). After changing platform
sources, run `lumi lib`; a build without the library stops with `LUMI0006`.

## Packages and the IDE

The packages are Delphi's: an IDE (or `lumidesign`, its command-line core)
loads them while it runs, `LoadPackage`, and installs components without being
rebuilt.

- **Versioned names.** `src\package.inc` (`{$LIBSUFFIX '_1'}`) puts the
  platform's binary version into every package file name, as `rtl290.bpl` in
  Delphi. A package names what it requires by these file names, so packages of
  different versions sit side by side and never load against each other. The
  symbol files keep the plain name (`requires rtl`).
- **Run time and design time.** `rtl`, `win32`, `ui`, `data` are
  `{$RUNONLY}`. `dclvcl` is `{$DESIGNONLY}`: its unit `Vcl.Reg` has a
  `Register` procedure (`RegisterComponents('Standard', [TLabel, ...])`), which
  the package exports in its `REGPROCS` table; a design host calls it when it
  installs the package. An application never links a design-time package.
- **Design mode.** A form in the designer has `csDesigning` and a
  `Designer` (`TDesigner`, Delphi's `IDesignerHook`): mouse and keyboard input
  goes to the designer, so no event handler runs, and the designer paints its
  marks over the form.

## Styles (CSS)

How controls look is CSS, not properties. The cascade, later winning:

1. the platform's default sheet (in `Vcl.Styles`)
2. the application's sheets: `{$embedstr AppStyle 'app.css'}` + `RegisterAppStyle(AppStyle, 'app.css')`
   (`SetAppStyleText` swaps them at run time: themes)
3. a form's sheets, inside that form only: `RegisterFormStyle(TCustomerForm, CustomerFormCss, 'CustomerForm.css')`
4. a control's own `Style` property (`Style = 'border-radius: 0px'` in the form file)

Selectors: type (`Button`, `Form`, a form class such as `CustomerForm`),
`#Name` (the component name), `.class` (`StyleClass`), `:hover`
`:active` `:focus` `:disabled` `:root`, descendant and `>`
combinators, and parts: `Grid::header`, `::gridline`, `::row-selected`,
`::row-modified`, `::indicator`, `::cell-focus`, and `TitleBar::caption`
(see Title bar).

Properties: `color`, `background(-color)`, `border`, `border-color`,
`border-width`, `border-radius`, `font-family`, `font-size`,
`font-weight`, `text-align`, `padding`, `height`, `caret-color`,
custom properties (`--accent`) with `var(--name, fallback)`; text
properties and custom properties are inherited.

Colors are CSS Color 4/5: `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, the
148 named colors, `transparent`, `currentColor`, `rgb(0 103 192 / 80%)`,
`hsl()`, `hwb()`, `oklch()`, `oklab()`, `lab()`, `lch()`,
`color-mix(in oklch, var(--accent) 85%, white)`, and the system colors
(`AccentColor`, `AccentColorText`, `Canvas`, `CanvasText`,
`ButtonFace`, `Highlight`, ...) from the user's Windows settings, updated
when they change. The default `--accent` is `AccentColor`. In code:
`CssColor('oklch(0.62 0.16 250)')`.

**Light and dark.** `Application.ColorScheme` is `csSystem` (Windows'
app theme, followed when it changes), `csLight` or `csDark`. CSS picks
with `light-dark(<light>, <dark>)` (the default sheet's colors all do) and
`@media (prefers-color-scheme: dark) { ... }` blocks; every form is drawn
again and its frame follows (DWM). `OnColorSchemeChanged` tells the
application.
Style sheets are checked at build time with the form files, at their line
and column: `LUMI2001` syntax, `LUMI2002` unknown property, `LUMI2003`
invalid value, `LUMI2004` unknown control type, `LUMI2005` no such
component in the form, `LUMI2006` unknown pseudo-class or part,
`LUMI2007` undefined variable.

## Title bar

Put a `TTitleBar` on a form (it aligns to the top) and the form draws its
own title bar: the client area takes the whole window, so controls placed in
the bar sit in the caption area (a search box, tabs, account buttons). No
per-form hooking:

- where nothing takes input, the bar drags the window; a double click
  maximizes, a right click opens the system menu; labels let drags through,
  controls with a tab stop get the mouse;
- the window buttons are `TCaptionButton` controls: Windows sees minimize,
  maximize and close (Windows 11 snap layouts on the maximize button), UI
  Automation sees buttons, CSS styles them;
- the top edge still resizes; maximized, the content stays on the screen.

CSS: `TitleBar` (`height`, `background-color`), `TitleBar::caption` (the
form's caption), `CaptionButton` with `.minimize` `.maximize` `.close` and
`:hover` `:active`; the icons come from the first installed family of
`font-family: "Segoe Fluent Icons", "Segoe MDL2 Assets"`.

## Automation and unattended runs

- **UI Automation.** Every control is a UIA element (`Vcl.Automation`): its
  AutomationId is its name in the `.form` file, its kind and name come from
  the control (`TControl.AutomationKind`, `AutomationName`,
  `AutomationValue`, `AutomationInvoke`; a new component overrides them).
  Buttons support Invoke, edits Value. UIA only (Windows 10+), no MSAA.
  `tools\uia\uia.ps1 -Hwnd <h> -Out <json> -Do tree invoke:SaveButton set:SearchEdit=text ...`
  drives any window from outside, as screen readers and RPA tools do.
- **Unattended.** `Application.Unattended` (set by self-tests) keeps forms off
  screen, never active, and drops device input before it is translated: a test
  run cannot take the user's focus or receive the user's typing.
- **Repeatability.** `tests\stress.ps1 -Runs 40` runs the sample's self-test
  many times and keeps the input trace (`out\selftest.json.trace.txt`) of
  every failing run.

## Application services

`TApplication` gives every application the same answers to the same
questions (`System.Settings`, `System.CommandLine`, `Vcl.Base.Forms`):

```pascal
[Persistent('settings', 2)]               // settings.json, version 2
TAppSettings = class(TPersistent)
published
  [Persistent('server_url')]                // the key in the file
  property ServerUrl: string = 'https://localhost';
  property PageSize: Integer = 50;
  [Transient] property LastError: string;   // never saved
  [Secret] property ApiToken: string;       // Windows Credential Manager, not the file
end;

Application.Title := 'Orders';  Application.Company := 'Acme';
Application.MaxInstances := 1;              // 0 any number, N up to N
Application.RegisterElevatedTask('install-service', InstallService);
Application.Initialize;
if not Application.ParseCommandLine(Options) then Exit;   // --help, errors: exit code 0 / 2
Application.LoadSettings(Settings);  ...  Application.SaveSettings(Settings);
Application.RunElevated('install-service', [Path]);       // UAC, then the task in an elevated copy
```

- **Folders** (`Application.Paths`): `Config` (%APPDATA%\Company\Title),
  `Data`, `Cache`, `Logs` (%LOCALAPPDATA%), `Machine` (%PROGRAMDATA%),
  `Documents`. A `portable` file next to the executable keeps everything in
  `data\` beside it; `LUMI_APP_ROOT` does the same for tests.
- **Settings are any object**, read and written by RTTI: published
  properties, nested objects as groups, attributes for keys, `[Transient]`,
  `[Secret]`. Layers, later wins: the object's values, `<name>.json` next to
  the executable, `Machine\<name>.json`, `Config\<name>.json` (the user's),
  environment `TITLE_PATH` and `--set Path=Value`. Save writes only the
  user's changes, atomically, with `$version`; older files go through the
  migration given to `LoadSettings`. Wrong keys and values are listed in
  `Problems`. A file changed outside is read again when the application is
  activated (`OnChanged`). `ObjectToJson` / `JsonToObject` use the same rules.
- **Command line**: split by Windows' rule (`CommandLineToArgvW`), GNU
  syntax (`--name=value`, `--name value`, `-n value`, `-abc`, `--no-flag`,
  `--`). Options are an object's published properties: `[Option('o',
  'output', 'help', 'FILE')]`, `[Required]`, `[Arguments('FILE', 'help')]`
  on a `TStrings`, `[Description]` on the class; `--help` is made from them.
- **Window state**: `RememberState = True` on a form keeps its place, size,
  maximized state and DPI in `Data\state.json`; a monitor that is gone is
  ignored.
- **Instances**: `MaxInstances` (one named mutex per slot); a start beyond
  it hands its command line to a running copy (`OnSecondInstance`), which
  comes to the front.
- **Administrator rights**: `IsElevated`, `RegisterElevatedTask`,
  `RunElevated` (the same executable, elevated, runs only that task; the UI
  keeps painting; `EElevationCancelled` when the user says no).
  `TButton.ElevationRequired` shows the shield.

`lumi lib` and `lumi build` check that every package and executable finds
what it imports from the packages (`LUMI0011`); Windows would otherwise
refuse to start it (0xC0000139).
`lumi lib` also checks that no unit is in two of the platform's packages
(`LUMI0021`): a package that uses a unit of a package it does not require gets
a copy of it, and a process loading both would have two.
It checks as well that the `rtl` package's units do not use the system's API
(`LUMI0022`): of `rtlwin`, below it, they see only `System`, `objpas` and the
shared types, not `Win32.*`, `Winapi.*` or `System.Internal.WinRtl`, so `rtl`
can stay the same source on another system. The units that still do are listed
in `source\rtl\rtl-os-users.txt`; the list only shrinks, and a unit on it that
no longer uses the API is an error too. What a unit uses is read from its ppu,
after conditional compilation.

## Uses clauses

- **A missing unit is named.** "Identifier not found" comes with the unit
  that declares the name (the project's own, the platform's, mORMot's, the
  Windows API's) and a fix: `"fix": {"addUses": "Vcl.Base.StdCtrls"}`. The index is
  built by `lumi lib` (`lib\win64\symbols.txt`) plus the project's units.
- **An unused unit is a warning** (`LUMI0010`, `"fix": {"removeUses": ...}`).
  Units with an initialization section are never reported (removing them
  could change what runs).
- `lumi build --fix` applies these fixes and builds again; the language
  server offers them as quick fixes.
- `.lumiproj` `"unitScopes": ["UI", "Data"]` lets uses clauses name units
  short: `uses Forms, StdCtrls, Window`.
- `.lumiproj` `"sqlMappers": ["sql\\shop"]` makes the 2-way `.sql` files of a folder
  (one statement a file, the folder the namespace, `/* name:Type */'sample'`,
  `/*%if .. */ /*%end*/`, `/*%for item : list */`, `/*$ name */`) into the MyBatis
  mapper XML `sql\\shop.mapper.xml` at each build (`lumi sqlmapper <folder>` by hand);
  `TMyBatisRegistry.Instance.LoadFolder('sql')` loads it.

- **One name for the platform.** `uses Lumi;` brings forms, controls,
  styles, settings, the command line, `Data.DB` and `TDbGrid`: unit `Lumi` passes
  them on with `uses export` (MoonCompiler, unleashed mode). Its units keep
  their own names (`Vcl.Base.Forms.TForm`).
- **Project-wide uses.** `.lumiproj` `"uses": ["Lumi"]` gives every unit of
  the project those units, without a uses clause in each file
  (`--project-uses`). Naming them again is no duplicate.
- A unit of yours can pass units on too: `uses export Orders.Model, Orders.Rules;`
  in its interface.

## Rules the build enforces

| Rule | Diagnostic |
|---|---|
| Sources are compiled in unleashed mode; a `{$mode}` directive is an error | `LUMI0001` |
| A form file names only registered component classes | `LUMI1001` |
| ... only published properties | `LUMI1002` |
| ... values of the right kind (integer, number, `'string'`, True/False) | `LUMI1003` |
| ... enum values that exist | `LUMI1004` |
| ... event handlers that are published methods of the form | `LUMI1005` |
| ... event handlers that take the event's parameters | `LUMI1021` |
| ... component references to components of the same form | `LUMI1006` |
| Component names are unique | `LUMI1007` |
| Form file syntax | `LUMI1008` |
| The file describes the class it is registered for | `LUMI1009` |
| A link or image in a project document names a file that is there (a warning) | `LUMI0050` |

Form files are checked when the application is built, not when a form opens.

## Installers

`lumi package` (the IDE's Project > Deployment) builds the program, gathers
what it runs on into `out\dist`, signs it when the project says how, and
makes its installer with Inno Setup: `out\installer\<name>-setup-<version>.exe`.

- **dist**: the program's folder (its forms and data, not `dcu\` or `.dbg`),
  the packages and libraries it imports from `bin`, theirs after them, and a
  native library its code names. `package.files` adds more (`"data\*.json"`),
  `package.exclude` leaves some out, `package.loads` names modules it loads by
  name.
- **The script**: made from the project file - `title`, `icon` (an `.ico`),
  `versionInfo` (`version`, `CompanyName`), and `package`'s `name`, `id`,
  `publisher`, `url`, `startMenu`, `desktopIcon`, `perMachine`, `languages`.
  Three ways to change it, the generated one the default:
  1. the `package` keys above;
  2. `installer.custom.iss` beside the project file, added at the end of the
     generated script (registry, file types, `[Code]`): Project > Installer
     Script > Edit Custom Script;
  3. `installer.iss`, the project's own: `lumi package --eject` (Project >
     Installer Script > Edit Script) makes it of the generated script once,
     and from then on it is compiled as it is. The build passes
     `AppVersion`, `DistDir`, `OutputDir` and, when signing, `SignTool` as
     defines.
  Project > Runtime Dependencies lists what the built program needs: its
  packages and external DLLs, theirs after them, and what is missing or of
  another build.
  `--check` compiles the script without an installer (its errors at their lines).
- **Signing** (only with a `sign` section): `"certificate"` - a thumbprint in
  the user's store, or `"auto"`; or `"file"` - a `.pfx`, its password in
  `LUMI_SIGN_PASSWORD`; `"timestamp"` - an RFC 3161 server. signtool comes from
  the newest Windows SDK (or `LUMI_SIGNTOOL`). The dist's unsigned `.exe`, `.dll`
  and `.fpl` are signed, then the installer and its uninstaller. Secrets are
  never in the project file.
- **Inno Setup** comes with lumiStudio (`tools\innosetup`); `LUMI_ISCC` or an
  installed Inno Setup 6 is used otherwise. Its license allows commercial use;
  its makers ask commercial users to buy a license
  (https://jrsoftware.org/isorder.php).

```json
{ "main": "Hello.fpr", "title": "Hello", "icon": "hello.ico",
  "versionInfo": { "version": "1.2.0", "strings": { "CompanyName": "Example" } },
  "package": { "files": ["readme.txt"], "desktopIcon": true },
  "sign": { "certificate": "auto", "timestamp": "http://timestamp.digicert.com" } }
```

## A project

```text
samples/customers/
  CustomersApp.lumiproj  { "main": "CustomersApp.pas", "paths": ["."], "testServer": "..." }
  CustomersApp.pas      program: Application.Initialize, CreateForm, Run
  CustomerForm.pas      the form class: published fields and event handlers only
  CustomerForm.form  layout, REST data set, bindings (UTF-8 text)
  CustomerSelfTest.pas  headless self-test driven through real window messages
```

File > New > Project makes a project from a template: its name, title,
description, company and version are asked, and its folder is made in the
default project folder (Tools > Options > IDE Environment; Documents\lumiStudio\Projects
when none is set). A template is a folder with a `template.json`:
`bin\data\projects\<id>`, or the same in the settings folder's `projects\`
to add one or replace the IDE's. The built-in ones add `README.md`,
`.gitignore` and `docs\`; `lumi ide call project.create template=vclApp name=Shop`
does the same without the dialog.

A project's documents are its Markdown files: `*.md` beside the project file and
everything under `docs\`, or what `"docs": ["...", ...]` in `.lumiproj` lists (files,
folders, patterns). The project manager shows them under Documents; every build
reads their links and images and warns of the ones whose file is missing
(`LUMI0050`). Web addresses and code are not checked.

## Building blocks

| Package | Units | |
|---|---|---|
| `rtlwin.fpl` | `System`, the types shared with the Windows API, `Win32.*` (generated by `tools\win32gen` from Microsoft's Win32 metadata), `Winapi.Windows` and the other `Winapi.*` that need no rtl unit | the system's part, below rtl; another system has its own package. The bindings are declarations only: a module imports from Windows just the functions it calls |
| `rtl.fpl` | SysUtils, Classes, Variants, Generics, Rtti, IOUtils, `System.Json`, `System.Xml`, `System.Lang`, ... | one RTL for every module, the same source on every system: its units do not use the Windows API beyond the ones still listed in `source\rtl\rtl-os-users.txt` (`LUMI0022`) |
| `rtlwinx.fpl` | `System.Win.Registry`, `System.Win.RegistryExt`, `System.Win.ComObj`, `Winapi.ActiveX`, `Winapi.ShlObj`, `System.Win.WinRT` | the Windows-only units over rtl's classes; `vcl` requires it |
| `ui.fpl` | `Vcl.Base.Graphics` (`TCanvas`, colors), `Vcl.Base.Controls` (`TControl`, `TWinControl`), `Vcl.Base.Forms` (`TForm`, `TApplication`, `Application`), `Vcl.Base.StdCtrls` (`TLabel`, `TButton`, `TEdit`), `Vcl.Grid` (`TGrid`), `Vcl.FormFile` | windowless controls, one HWND per form, Direct2D + DirectWrite |
| `dbrest.fpl` | `Data.Rest.Connection` (`TRestConnection`), `Data.Rest.DataSet` (`TRestDataSet`) | a data set over REST: open (async), edit, track changes, save the changed rows |
| `dclvcl.fpl` (design time) | `Vcl.Reg` | registers the components for the IDE's palette: Standard (TLabel, TButton, TEdit), Data (TGrid, TDbGrid) |

Control properties may be read and written from any thread; painting and
input run on the form's UI thread. Long work uses the language's
`async begin ... end` and returns to the UI with `sync`.

## Toolchain

MoonCompiler with Win64 dynamic packages (upstream PR #4) and the unleashed
fixes (PR #5); set `LUMI_TOOLCHAIN` to its `toolchain` directory
(default: `MoonCompiler\toolchain` in a checkout beside this one). mORMot is the MoonORMot checkout
next to it (`LUMI_MORMOT`, default `<toolchain>\..\mormot`). The compiler profile is
`platform.cfg`.

## License

MIT, see `LICENSE`. Third-party code and libraries keep their own licenses; they are listed in
`docs/open-source-licenses.en.md` (Korean: `docs/open-source-licenses.md`), with the full texts in `docs/licenses/`.
