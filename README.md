# lumiStudio

**English** | [한국어](README.ko.md)

A development environment for Windows business applications, in Delphi-compatible Pascal. It is an IDE, **lumiStudio**, a command line tool, **`lumi`**, and the component library and runtime they share. A screen is a declarative form file plus Pascal code. Data comes from REST services or databases. Everything can be driven from the command line, by people and by AI agents alike.

[lumistudio.dev](https://lumistudio.dev) · Version 0.4.0 · Windows 10 or later, x64 · [MIT license](LICENSE)

![lumiStudio: the form designer](docs/images/lumistudio-designer.png)

![lumiStudio: the code editor](docs/images/lumistudio-code.png)

## A word from the developer

I have used Delphi for more than 31 years, from the beta of Delphi 1.0 to this day. Through my whole career, Delphi is how I made a living, married and raised my children.

After its creator left and Borland fell, Delphi went into decline, and as someone who has spent a lifetime with it, that has always saddened me. Once I could not have imagined building a development tool myself. With the help of AI (Claude), I decided to try. We have a fine compiler in Free Pascal, and on it Unleashed Pascal and MoonCompiler had already opened paths. On that ground I ported the components I had been building in Delphi to sell as commercial products.

This is not a copy of Delphi. It keeps what Delphi does well and takes this chance to clear away its long-standing ailments. Delphi began on a 16-bit operating system and still carries the limits of that start, so lumiStudio is not fully compatible with it. It supports one operating system, 64-bit Windows: there is no reason to use 32 bits today, and I do not know much about other systems. It does not aim to be a general-purpose tool for everything. Its first goal is to make the business systems that are built in Delphi and running today easy to keep improving.

Thank you for trying it.

*Youngje Ahn (안영제), 시골프로그래머 (the country programmer), [@civilian7](https://github.com/civilian7)*

## The story of the name

In Joseon Korea, news from the frontier reached the capital, Hanyang, by fire. A beacon on a hilltop sent smoke by day and flame by night; the next hill saw it and lit its own. Five routes of beacons crossed the country, and all of them ended at one place: the beacon on Namsan in Hanyang, today's Seoul.

**lumi** comes from the Latin *lumen*, light. I hope this tool carries intent the way that light carried word from hill to hill: from code to screen, from the one who writes a program to the one who uses it. The first release's codename, **hanyang**, is where those lights met. Later releases take their codenames from where the five beacon routes began: Gyeongheung, Dongnae, Ganggye, Uiju, Suncheon.

Delphi was named for the temple at Delphi, where people went to ask the oracle. Delphi is where you go for an answer; Namsan is where the news comes in, carried by light.

The icon is a portrait of Blaise Pascal, the mathematician Niklaus Wirth named the Pascal language after. At nineteen he built a gear-driven calculator to help his father with tax accounts, a machine that took work off people's hands. That is a fitting face for a tool for making business programs. More in the [acknowledgements](docs/acknowledgements.en.md).

## What you can do with it

lumiStudio is for building the screens and services of a business system: data entry forms, grids, master-detail views, reports, dashboards, and the REST or database layer behind them.

**Build screens**
- Lay out a form in the designer, with the palette, object inspector, structure view, alignment, tab order, anchors, data links between non-visual components, and a style sheet applied at design time. The result is a plain-text `.form` file next to your unit.
- Inherit forms: a base form with shared buttons and layout, derived forms that change only what differs (`inherited SaveButton { ... }`).
- Style everything with CSS: type, `#Name`, `.class`, `:hover` and `:focus`, parts such as `Grid::row-selected`, variables, modern color functions (`oklch()`, `color-mix()`), light and dark themes that follow Windows, and a custom title bar made of controls. Style sheets are checked at build time, with line and column.
- Choose from over 100 palette components: the standard controls, grids and tree lists, charts, a spreadsheet, a ribbon, a terminal, an Edge WebView2 browser, Lottie animation, a Markdown viewer, a report viewer with print preview, ActiveX hosting, and a JavaScript (QuickJS) engine for scripted painting.

**Connect to data**
- `TRestDataSet` fetches from a REST service, edits, and sends the changes back; grids and data-aware controls connect to it as to any dataset.
- `TDatabase`, `TQuery` and `TTable` for SQLite (with encryption), PostgreSQL, MySQL and MariaDB, Oracle, SQL Server and ODBC, with connection pools. Data-aware controls and a dataset editor with field definitions.
- Excel import and export, with templates and report rendering.
- An HTTP and WebSocket client and server, JSON, compression (Brotli, Zstandard, LZ4, xz), and hashing and encryption in the runtime library.

**Write and run code**
- A code editor with an incremental parser: completion, parameter hints, code folding, error insight while you type, rename, extract strings, declare variable, clean uses, a code formatter, and Delphi or Visual Studio key maps.
- A debugger of its own (`lumidbg`): breakpoints and stepping, lists of threads and modules, and a memory-leak report; also a profiler, code metrics, a heap snapshot and a call hierarchy.
- A test runner in the IDE (LumiTests), with coverage and JUnit and Cobertura output.
- A model view that draws the unit graph and class diagrams, and a Git panel with status, diff, history and blame.
- An API client in the Tools menu, like Postman, with collections, environments and history.
- Project groups, saved desktops (window layouts), packages you can install without restarting the IDE, component templates, and a type-library importer for ActiveX controls.

**Work with AI and automation**
- lumiStudio is an MCP server: every IDE command is available to AI tools (`lumi ide call ...`), and most of them return structured results.
- `lumi build --json` gives diagnostics as JSON. `lumi form schema` lists the classes and properties a form can use, `lumi form check` validates a form exactly as the designer reads it, and `lumi form fmt` writes it in one canonical shape. An AI agent or a script never has to guess.
- Every control is a UI Automation element, so screen readers, RPA tools and tests can drive an application from outside. Self-tests run without taking your keyboard.

**Ship it**
- One executable that links everything, or a small executable plus run-time packages. An installer for the IDE itself, built with Inno Setup, and an update check against GitHub Releases.
- `TApplication` services: per-user settings by RTTI with secrets in the Windows Credential Manager, GNU-style command lines, window state, single-instance limits, elevated tasks.

## Delphi, and how this differs

lumiStudio is built to feel familiar to a Delphi developer, and to leave behind what Delphi carries from its past.

| | Like Delphi | Different here |
|---|---|---|
| **Language** | Delphi-compatible Pascal: units, classes, properties, generics, anonymous methods, RTTI, `uses`, the usual RTL unit names (`System.SysUtils`, `System.Classes`) | Modern syntax is the norm: inline `var`, `for` over collections, `if ... then ... else` as an expression. Unicode only. No 16-bit or 32-bit legacy |
| **IDE** | The layout, menus and shortcuts follow Delphi: structure and class explorer on the left, project manager and palette on the right, object inspector, Code and Design tabs, messages below. Delphi's key map is the default | Command search (Ctrl+.), saved desktops, an MCP server, Korean and English at the same level, and a command for everything |
| **Forms** | A form is a class with published components, with an inspector, events, actions and inheritance | The form is a text `.form` file with CSS, not a binary-compatible `.dfm`. It is meant to be read and written by people and AI, and to diff well in Git |
| **Controls** | The same names: `TForm`, `TButton`, `TEdit`, `TMemo`, `TListBox`, `TGrid` and so on. Keyboard and mouse behavior matches Windows | Controls have no window handle of their own. They are drawn with Direct2D into the form, which makes them fast, lets them be translucent and rounded, and keeps them DPI-aware per monitor. `TStyle` is replaced by CSS |
| **Packages** | Run-time and design-time packages, `Register`, component and property editors, a ToolsAPI-like open API | `.fpl` packages carry the platform's version in the file name, so versions sit side by side. |
| **Data** | Datasets, data sources, data-aware controls | `TRestDataSet` works over REST services, and the SQL components are plain `TDatabase` / `TQuery` / `TTable` with an enumerated driver |
| **Projects** | Project, unit and form files, project groups | `.lumiproj` (JSON) and `.fpr`, one project file per folder. A Delphi `.dproj` can be imported, but nothing reads old formats |
| **Platform** | A Windows desktop tool for business applications | Windows 10 and later on x64 only. No mobile, no FMX, no Linux IDE |
| **Tools** | An IDE you click | Everything also has a command line and a JSON answer, so builds, checks and form edits work the same for a person, a script and an AI agent |

The goal is parity with Delphi where it matters for business applications, not a clone. Code that sticks to the common RTL and VCL classes is the intended starting point. Code that depends on `.dfm` binary details, window handles, FMX or 32-bit specifics needs porting. `lumi migrate` converts Delphi's forms (`.dfm`, text or binary) to `.form` and reports what is left to do, and `lumi import` reads a Delphi `.dproj`.

## Install

Download `lumi-setup-<version>.exe` from the [Releases](https://github.com/civilian7/lumiStudio/releases) page and run it. It installs for the current user without administrator rights (the dialog also offers all users), with the compiler, the platform library and the samples included, and can add `lumi` to the PATH. Later versions are offered by lumiStudio itself: Help > Check for Updates, and once a day at startup (Tools > Options > IDE Environment turns that off).

To build from source instead, read on.

## Getting started

You need the [MoonCompiler](https://github.com/civilian7/MoonCompiler) toolchain, a Delphi-compatible Pascal compiler based on Free Pascal. By default the build looks for it in `..\MoonCompiler\toolchain`; set `LUMI_TOOLCHAIN` to use another place. `toolchain.lock` names the compiler commit the installer is built with.

```text
.\build-tools.ps1                 builds lumi, the language server, the platform library and the design host
.\bin\lumi.exe lib                rebuilds the platform packages after you change the sources
.\build-studio.ps1                builds and starts lumiStudio
.\bin\lumi.exe run ..\samples\notepad
python -I tests\run_tests.py      runs the regression suite
```

Run `lumi` without arguments for the list of commands. The reference for the command line, the build layout, packages, styles, the title bar, automation and application services is in [help/platform-reference.md](help/platform-reference.md). The form file syntax is in [help/form-syntax.md](help/form-syntax.md).

## Documentation

- [Platform reference](help/platform-reference.md)
- [Known issues](help/en/known-issues.md)
- [Open source licenses](docs/open-source-licenses.en.md)
- [Acknowledgements](docs/acknowledgements.en.md)

## License

The platform is released under the [MIT license](LICENSE). The units in `source/net` derive from Delphi-Cross-Socket and stay under LGPL-3.0; see [source/net/LICENSE.md](source/net/LICENSE.md). The compiler in the installer is MoonCompiler (GPL-2.0 or later; its runtime library LGPL-2.1 with the static linking exception). Third-party components and their licenses are listed in [docs/open-source-licenses.en.md](docs/open-source-licenses.en.md).
