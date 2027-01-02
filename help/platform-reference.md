# Business application platform (MVP)

Data-centric business screens on Win64 (Windows 10+), PowerBuilder-style:
a screen is a declarative form file plus business rules in code; data comes
from REST services through data sets (`TRestDataSet`) shown by data-aware
controls (`TDBGrid`).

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
bin\lumi lib add <folder>           the packages of another repository into the library (its packages.json); lib remove takes them out
bin\lumi lib list [--json]          the added folders, their packages and image bases (nothing is built)
bin\lumi lib places                 where each package is loaded (its image base), and a free place for a new one
bin\lumi build <project> [--json] [--fix]   mode check, compile, form check (--fix: apply uses fixes)
                                   --stop-running: the program being built is ended first when it runs (build,
                                   rebuild, run, debug); lumi help and lumi help <command> say what there is
bin\lumi check <project> [--json]   looks without building: the compiler, the inspections, the layout of the sources,
                                   units that use each other in a circle, terms, form and report files (what is a
                                   matter of writing is a warning: the check fails for what is wrong)
bin\lumi lib --target=linux64       the library for Linux programs -> lib\linux64 and redist\linux64
bin\lumi lib add <folder> --target=linux64   the packages of another repository into it (packages.json: "targets")
bin\lumi build <project> --target=linux64   a program for Linux, built here (Programs for Linux below)
bin\lumi lint <project|folder|file> [--json]   code that compiles but is likely wrong (nothing is built)
bin\lumi format <project|folder|file> [--check]   the layout of .pas and .form files
bin\lumi uses <project|folder> [--why=Unit] [--check] [--dot [--out=file]] [--json]
                                   what the units use of each other, and which do so in a circle (Unit dependencies below)
bin\lumi format <project|folder|file> [--check] [--json]   the sources' white space put in order
                                   (--check: nothing written, exit 1 when a source is not formatted)
bin\lumi lint  <project|folder|file> --comments
                                   also: interface declarations without a comment, or with one that only
                                   repeats the name (what lumi api shows an agent)
bin\lumi clean [project] [--all] [--dry-run] [--json]
                                   removes what a build and an editor left: out\ (out\archive stays; with "outputDir"
                                   only the program there), *.~* backups, *.bak and *.tmp named after a source beside
                                   them, *.ppu and *.o of a unit beside its source. --all: __history and __recovery
                                   too. --dry-run: only lists. Needs a project file in the folder
bin\lumi agents [folder] [--force] AGENTS.md (how an agent works on the project) for a project that has none
bin\lumi mcp                      an MCP server: build, lint, form, picture and terms tools (lumi_*), and the
                                   running IDE's tools when it is open
bin\lumi run   <project> [-- args]  build and start the application;
                                   what is behind -- goes to the application as it is; a console program's output
                                   is shown and lumi ends with its exit code (--json: both in "program")
                                   --shot[=folder] [--shot-delay=ms]: the program runs off the screen, each form
                                   and dialog shown is saved as <name>.png (default out\...\shots) and it ends
                                   --figma[=folder]: the same, each form as <name>.lumifigma.json for the Figma
                                   plugin in bin\data\figma (default out\...\figma)
bin\lumi client <service project | openapi.json> [--out=file] [--json]
                                   the unit that calls a service (Service projects below)
bin\lumi header <library project> [--lang=pascal,c,csharp] [--out=dir] [--json]
                                   the declarations a DLL's callers need: a Pascal unit, a C header, a C# class (out\sdk)
bin\lumi package <project> [--config=name] [--check] [--eject] [--dist]
                                   build, gather out\dist, sign, make the Inno Setup installer (Installers below)
                                   (--dist: out\dist alone, signed, no installer: for another packer, such as
                                   the launcher's publish.ps1)
bin\lumi imports <folder>          what the programs and libraries there need that a clean Windows does not have (Installers
                                   below); exit 1 when there is any
bin\lumi setup <file.json> [key=value ...] [--parts folder] [--make-parts | --pack]
                                   an installer made by the platform's own Setup (source\setup); the keys of the file are
                                   in tools\common\LumiSetupPack.pas. lumiStudio's own installer is made with it
bin\lumi manual <project> [--lang=ko] [--form=TForm]
                                   the application's user manual, HTML in the program's data\manual and Markdown in
                                   out\manual (The user's manual below; --no-html: the Markdown alone;
                                   --no-shots: no pictures of the forms);
                                   also manual facts|check|set|accept|rename|page
bin\lumi selftest <project> [--json]  build the app and its test server, run the self-test (also: lumi test)
bin\lumi new <Name> [folder] [--kind=app|console|test|library|activex|package | --template=id] [--style=id] [--with=tests,ci]
                                   a new project in folder\Name, with AGENTS.md for an AI agent; --title,
                                   --description, --company, --version and --lang=ko|en fill in its details. Screen layouts are
                                   templates: ShellApp (menu, tool bar, navigation, screen tabs), SidebarApp,
                                   RibbonApp, MdiApp, DashboardApp, DbApp (new --list). --style: the look
                                   AGENTS.md comes from data\agents\AGENTS.md; one at
                                   %LOCALAPPDATA%\Lumi\lumiStudio\AGENTS.md is used instead of it
bin\lumi style list [--json]        the looks a program can take (default, rounded, flat, compact, contrast, ocean)
bin\lumi style apply <id> [project]
                                   the project's app.css replaced with the look's; a sheet of your own that was there:
                                   app.css.bak (an older one of those: app.css.bak1, ...)
bin\lumi add testscript OrderForm   create OrderForm.test.js and register it in the test project
                                   also search the project's paths for the form
bin\lumi add form|frame|datamodule|dialog|unit|test <Name> [project]
                                   into the project: the files and the program's uses clause (a data module is
                                   made as the program starts, a form with --create); into a package's contains. dialog:
                                   --template=ok|login|about|duallist, the object repository's forms. test <Unit>: <Unit>Tests in
                                   tests\ (--tests=folder), its test marked not written. A name that cannot be one is
                                   refused (new and rename too): a reserved word, the program's own, a unit of the
                                   platform (SysUtils)
bin\lumi remove <Unit|Form> [project] [--delete]
                                   out of the project: the uses clause, CreateForm, a package's contains; the files
                                   stay unless --delete, which takes the project's own files only and refuses while a
                                   test uses the unit. Units that still use it are named
bin\lumi rename <Old> <New> [project] [--unit=name]
                                   a unit, or a form with its class, variable and the unit named after it, in every
                                   source of the project, its tests and its packages; comments and texts (a Caption)
                                   stay, and so does a member of a class called the same. add, remove and rename do
                                   all of it or nothing, and keep a source in the encoding it is in
bin\lumi info [project] [--json]     name, kind, main file, configurations, version, output folder, units and forms
bin\lumi debug [project] [--break=File.pas:line ...] [--eval=expr ...] [--hits=n] [--timeout=seconds] [-- arguments]
                                   a debug build run under lumidbg: at each breakpoint and exception the call stack,
                                   locals and values; ended after --hits breakpoint stops (1) or --timeout (60 s;
                                   0: none)
bin\lumi version [--json]           this lumi, its folder, the toolchain and the compiler (--version too)
bin\lumi completion powershell       the script for Tab completion: lumi completion powershell | Out-String |
                                   Invoke-Expression, in $PROFILE to keep it
bin\lumi doctor [project] [--json]   the toolchain, the libraries, the tools, native libraries, Inno Setup and the
                                   project file: what is missing or old
bin\lumi new --list [--json]        the kinds and templates (the IDE's and your own) a project can be made from
bin\lumi api <TType | TType.Member | Routine> [--examples=n] [--brief]
                                   the declaration, comment, ancestors, members and uses of it, as JSON (the IDE's
                                   api.lookup without the IDE; the current folder's project is searched too);
                                   --brief: without inherited names and examples
bin\lumi api --search <word> ...   the types, members and routines whose name or comment has the words
bin\lumi hierarchy <TType | TType.Member> [--depth=n] [--json]
                                   show ancestors and a tree of descendants in the current project and platform.
                                   For an interface, find implementing classes. For a member, inspect each declaration,
                                   its visibility, directives (virtual, override, reintroduce) and calls to inherited.
                                   --depth=n shows n levels below the type. By default, include complete levels up to
                                   150 descendants. Empty classes private to a unit are counted separately by number.
                                   --json returns one JSON object. The corresponding MCP tool is lumi_hierarchy.
bin\lumi form schema [Class[.Property] ...] [--brief]
                                   what a form file may set (collection items' classes too)
bin\lumi form shot <File.form ...> [--out=folder] [--size=WxH] [--dark]
                                   a PNG of each form (of each page of its page controls), with its style sheets, without
                                   running the program; reports what lumi form layout does
bin\lumi ci init [folder] [--force]            a GitHub Actions workflow for the projects there
bin\lumi ci run [folder] [--fetch] [--only-new]  a commit built, tested and packaged with nobody there
                                   (Unattended builds below)
bin\lumi migrate <.dproj|.dfm|folder> --out=<new folder> [--check]
                                              [--adapters] [--codepage=n]; lumi migrate --list
                                              Delphi's forms (.dfm) as form files, with a report
bin\lumi tests <test project> [--only=TClass.Method,..] [--shuffle[=seed]] [--hidden] [--timeout=seconds]
                                              [--coverage] [--junit=file] [--cobertura=file]
                                   build and run the unit tests (LumiTests); exit 3 when a test fails. A test that
                                   says nothing for 120 seconds (--timeout, or "testTimeout" in .lumiproj; 0: no
                                   limit) is stopped and an error, in the IDE's Test Explorer too. --hidden: the
                                   windows on a desktop of their own, where nothing is painted (a test that reads
                                   the screen fails there). help\unit-testing.md has the attributes and Check
bin\lumi tests <folder> [--changed[=commit]] [--failed] [--watch] [--jobs=n]
                                   every test project below it, side by side ("parallel": false in .lumiproj: not
                                   beside others): the ones a change reaches, the tests that failed last time, again
                                   at each save. lumi ci run and the workflow always run them all
                                   (--format=msbuild|github|delphi for the messages, on every command)
bin\lumi help [command]             how a command is used (also lumi <command> --help)
bin\lumilsp                         language server (LSP over stdio): the same diagnostics in an editor
bin\lumidesign palette [--json]     design host: load the design-time packages, list the registered components
bin\lumidesign check   [--json]     the design-host contract: Register, design mode, unload and reload
```

A project that needs a platform release says so in its `.lumiproj`: `"requiresLumi": "0.6.0"`. An older `lumi` stops at
once with that release's name; a newer one builds as usual. (Several releases side by side are not managed.)

A command does nothing with a word it does not know - an action, an option, a name too many. It says which one, the
nearest it knows and how the command is used, and ends with exit code 2 (with `--json` a diagnostic, `LUMI0014`). Exit
code 1: the command did its work and found errors.

`--json` prints one object: `{"ok", "command", "output", "diagnostics":[{file,line,column,severity,code,message}], "checks":[...]}`.

### The working folder

A project's own working folder is `"runFolder"` of its `.lumiproj` (Run > Parameters), relative to the project folder. `lumi run` starts the program there; without it, in the output folder.

In the IDE a default for every project is set in Tools > Options (the page with the default project folder); a project's `runFolder` wins over it. The folder is where the program starts under the IDE (without either: the program's own folder, a service project's configuration folder), where File > Open begins, and where relative paths of components are found at design time.

## Build layout

Like Delphi's `lib\*.dcu`, applications are built against compiled output
only, never the platform sources:

```text
lib\win64\        compiled platform units (.ppu/.o), package symbols (.fcp), import libraries
redist\win64\     run-time packages (rtl_1.fpl, win32_1.fpl, ui_1.fpl, data_1.fpl), copied next to every
                  application; design-time packages (dclvcl_1.fpl), loaded by a design host only
<project>\out\<configuration>\        application, packages and reports
<project>\out\<configuration>\dcu\    compiled project units
<project>\out\<configuration>\linux64\ Linux output, with its own dcu subfolder
```

Configuration names are lowercase in the default output path, for example `out\debug` and
`out\release`. A project without configurations uses `out\debug`. If set, `outputDir` takes
precedence for the executable and its runtime files. Linux appends `linux64` to that path.
Intermediate files stay under the configuration folder. A build that needs separate debug
units uses `dcu-debug` there.

On the first build with the new layout, lumi detects the previous build stamp and removes
the old executable and intermediate folders such as `out\dcu`. User files outside those
intermediate folders remain in place. Separate commands still produce `out\dist`,
`out\installer`, `out\manual` and `out\sdk`. Linux distribution archives remain in `out\linux64`.

A build compiles only what changed. Project units are compiled again when
their source or form file changed; all of them when the compiler or the
platform library changed (for example, `out\debug\dcu\build.stamp`). After changing platform
sources, run `lumi lib`; a build without the library stops with `LUMI0006`.

The form check runs the built program for a moment, on a desktop of its own:
its units are initialized, the forms are checked, and it ends there. No line
of the program itself runs, no form is made and no finalization - unless the
program file registers style sheets or form texts (`RegisterAppStyle`,
`RegisterFormStyle`, `RegisterFormText`): then its lines run up to the first
form or message box. Code of an `initialization` does run in a build: connect
to a database or ask the user later than there. A check that takes longer than
two minutes is stopped (`LUMI0003`).

## Packages and the IDE

The packages are Delphi's: an IDE (or `lumidesign`, its command-line core)
loads them while it runs, `LoadPackage`, and installs components without being
rebuilt. A program that calls `LoadPackage` is built with
`"runtimePackages": true`; one with its own copy of the run-time library gets
an `EPackageError` that says so.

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
  `Designer`: mouse and keyboard input goes to the designer, so no event handler
  runs, and the designer paints its marks over the form. A design host sets a
  `TDesigner` on `Vcl.Base.Controls.TWinControl`; a component reads
  `TCustomForm(Owner).Designer`, Delphi's `IDesignerHook` (`UniqueName`,
  `Modified`, `GetRoot`), `nil` at run time.

### An application's own packages

An application may be several packages: `"packages": ["../packages/core", ...]` in its
`.lumiproj` names the folders of the ones it is linked with, `"loadedPackages"` those it
loads while it runs. `lumi build` builds them first, in the order of their `requires`, and
only what changed; the `.fpl` go beside the program, their units under its `dcu\packages\`.
`help\en\app-packages.md` is the guide. `lumi lib add` is for components that every project
uses: it adds packages to the platform itself.

### Programs for Linux

`"target": "linux64"` in a `.lumiproj` (or in one of its configurations), or `--target=linux64`, builds a console or server
program, a library or a package for x86-64 Linux. The default output folder is `out\<configuration>\linux64`,
for example `out\release\linux64\Shop` or `out\release\linux64\libShop.so`. `lumi lib --target=linux64`
builds the platform's packages for it first. There is no `Vcl.*` and no Windows API there: a unit that uses them stops the
build with `LUMI0102`, which names the unit; leave the code out with `{$IFDEF MSWINDOWS}`. Reports (`report`, `reportdata`), Excel
(`dataexport`, `dataexcel`, `sheet`) and `ai` are there; a report needs a TrueType font with Hangul on the server, or in
`fonts` beside the program. `lumi build`, `rebuild`, `check` and
`run` take the target. `lumi run <project> --target=linux64 -- <arguments>` runs it in WSL (the distribution in `LUMI_WSL`, else the
default one) and shows its output; lumiStudio runs and debugs it there as well (`run.start`, `debug.start`). A service project is packed for Linux as well: `lumi lib add
<lumiServer> --target=linux64` once, then `lumi package --target=linux64` writes a `.tar.gz` with the server in it.
`help\en\linux-programs.md` is the guide.

## Styles (CSS)

How controls look is CSS, not properties. A program made by `lumi new` or File > New has its sheet in
`app.css`. Ready-made ones are chosen in the New Project window or with `--style=id`, and put on an existing
project with Project > Style or `lumi style apply` (a sheet of your own that was there is kept as `app.css.bak`).
They are in `data/styles`.

The cascade, later winning:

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

`SetTheme(ttDark)` and `SetTheme(ttLight)` (`Vcl.Themes`) set
`Application.ColorScheme` to `csDark` and `csLight`. `SetThemeByName`
sets it to the side of the theme it names, and a theme of your own stays
until another one is chosen or the scheme goes to the other side. An
application that followed Windows does not follow it any longer then:
to go back to that, set `Application.ColorScheme := csSystem`. With
`FollowPlatformTheme := False` these calls leave `ColorScheme` alone.

Style sheets are checked at build time with the form files, at their line
and column: `LUMI2001` syntax, `LUMI2002` unknown property, `LUMI2003`
invalid value, `LUMI2004` unknown control type, `LUMI2005` no such
component in the form, `LUMI2006` unknown pseudo-class or part,
`LUMI2007` undefined variable.

## Layout forms (rows and columns, built in code)

`TLayoutForm` (unit `Vcl.LayoutForm`) is a form without a form file and without the designer. The code creates the
controls; the form's style sheet draws where they go. It is a `TCustomForm`, not a `TForm`.

`CustomerForm.css`:

```css
:root {
  grid-template-columns: 120px 1fr auto;
  grid-template-rows: auto 1fr auto;
  grid-template-areas:
    "NameLabel NameEdit SearchButton"
    "Result    Result   Result"
    ".         .        CloseButton";
  gap: 8px;
  padding: 12px;
}
```

`CustomerForm.pas`:

```pascal
type
  TCustomerForm = class(TLayoutForm)
  protected
    procedure BuildLayout; override;
  end;

implementation

{$embedstr CustomerFormCss 'CustomerForm.css'}

procedure TCustomerForm.BuildLayout;

  procedure Add(AControl: TSurfaceControl; const AName, ACaption: string);
  begin
    AControl.Name := AName;
    AControl.Caption := ACaption;
    AControl.Parent := Self;
  end;

begin
  Caption := 'Customers';
  ClientWidth := 640;
  ClientHeight := 400;
  Add(TLabel.Create(Self), 'NameLabel', 'Name');
  Add(TEdit.Create(Self), 'NameEdit', '');
  Add(TButton.Create(Self), 'SearchButton', 'Search');
  Add(TMemo.Create(Self), 'Result', '');
  Add(TButton.Create(Self), 'CloseButton', 'Close');
end;

initialization
  RegisterFormStyle(TCustomerForm, CustomerFormCss, 'CustomerForm.css');
```

It can be the program's main form like any other: `Application.CreateForm(TCustomerForm, CustomerForm);` and
`Application.Run;`. Closing it ends the program.

Rules:

- `:root` is the form, `#Name` a control of it. A name in `grid-template-areas` is a component's `Name`; `.` is an
  empty cell; a name over several cells must cover a rectangle. A name no child has raises when the form is created.
- Grid properties: `grid-template-columns` / `-rows` (`auto`, `1fr`, `120px`, `repeat(n, ...)`),
  `grid-template-areas`, `gap` (one length), `padding` (one length), `grid-column` / `grid-row` (lines from 1:
  `2`, `2 / span 3`, `1 / 4`), `justify-self` / `align-self` (`stretch`, `start`, `center`, `end`).
  `display: grid` is accepted and changes nothing.
- Not there: flexbox, `%`, `em`, `minmax()`, `row-gap`, `column-gap`, `justify-content`, `align-items`, margins and
  widths from CSS. The build reports them (`LUMI2002`, `LUMI2003`).
- A control of one line (up to 40 high) keeps its height and the texts of a row share one baseline; a higher one fills
  its cell. Widths fill the cell unless `justify-self` says otherwise.
- A child without a cell, or with `Align` set, behaves as on any form; the grid uses what aligned children leave.
- In code, `Put(Control, Column, Row, ColumnSpan, RowSpan)` (from 0) with `Columns`, `Rows`, `Gap` does the same; what
  the style sheet says goes first. Prefer the sheet: the layout is read in one place.
- The build cannot check `#Name` of a form made in code; a misspelled one in a rule does nothing.

## Glowing text

`DrawGlowText` draws text as `DrawTextRect` does, with light in the shape of the letters behind
it, as a neon sign has. It works on every canvas (`TCanvasBase`):

```pascal
// the blur follows the height of the font
Canvas.DrawGlowText(ClientRect, 'OPEN', taCenter, clWhite, clAqua);

// blur 12, intensity 2; then DrawTextRect's own: opacity, padding, trimming (False: lines wrap)
Canvas.DrawGlowText(Cell, Letter, taCenter, clWhite, clAqua, 12, 2, 1.0, 0, False);
```

- The blur is a standard deviation in the canvas's units, like `DrawShadow`'s; it grows with
  `ScaleBy` but not by itself with the monitor (`ScaledPx(12)`). The light reaches three times
  that far and is not cut at the rectangle; `PushClip` holds it in.
- An intensity of 1 is the blurred letters as they are, 2 two layers of them, up to 8. On a light
  ground take a strong colour for the light.
- A blur or an intensity of 0, less, or not a number, and `clNone` as the light's colour, leave
  the text alone. A blur over 1000 counts as 1000.
- Neighbours drawn later put their light over text drawn before. For letters drawn one by one,
  draw the unlit ones first.
- The blurred shape is remembered by text, font, size of the rectangle and blur. Its colour,
  intensity, opacity and place are not part of that, so animating them blurs nothing again. A canvas keeps up to
  256 blurred pictures (shadows included) and 64 MB, dropping what was not used the longest.
- In a PDF the light is a picture under text that stays text; in an SVG document it is a
  `filter`, and a program that does not know filters shows the letters without light.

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
- `AddSideControl(AControl, AOrder)` stands a control of the application
  before the window buttons (language and theme buttons, a link): the bar
  keeps it there at its own size, the caption ends before it
  (`ContentRight`), a hidden one takes no room, and when the bar is too
  narrow the side controls leave it until it is wider. Among several the
  larger `AOrder` is nearer to the window buttons. Call `SideControlChanged`
  after changing the control's width. The `CaptionBar` of a shell's window
  has the same two methods.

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

## While nobody sees the window

With the display off, the screen locked or the window minimized an animation has no one
to show itself to. A control that asks for its next frame while it paints, or from a
timer, is then painted about four times a second; the timers and `ProcessMessages` go on
as usual. `IsUnseen` of a form tells it. Do not count frames to know how much time has
gone by: ask the clock (`GetTickCount64`).

What changes meanwhile is there when the display comes on. `SaveScreenshot`, `PaintTo` and
`PrintWindow` give the window's picture with the display off too. A minimized window has
none.

`Form.SaveScreenshot` writes by the file name: `.png` is transparent outside the rounded
corners Windows 11 cuts the window to, any other name is a square bitmap of the client area.
`SaveScreenshot('w.png', True)` takes the whole window (title bar and border),
`SaveScreenshot('a.png', Rect(0, 0, 400, 60))` a part of the client area and
`SaveScreenshot('c.png', Grid)` one control where it is on the form.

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
  `userdata\` beside it; `LUMI_APP_ROOT` does the same for tests.
  Settings in `Machine` are read only when the file and its folders belong to
  an administrator, the system or the user running the program.
- **Settings are any object**, read and written by RTTI: published
  properties, nested objects as groups, attributes for keys, `[Transient]`,
  `[Secret]`. Layers, later wins: the object's values, `<name>.json` next to
  the executable, `Machine\<name>.json`, `Config\<name>.json` (the user's),
  environment `TITLE_PATH` and `--set Path=Value`. Save writes only the
  user's changes, atomically, with `$version`; older files go through the
  migration given to `LoadSettings`. Wrong keys and values are listed in
  `Problems`. A file changed outside is read again when the application is
  activated (`OnChanged`). Several running copies may save the same file: a
  save keeps what another copy wrote, and changes only the settings changed
  here. `Application.Config` does the same, name by name; a name there is a
  value or a group of values, so writing `A.B` while `A` has a value raises
  `EArgumentException`. `ObjectToJson` / `JsonToObject` use the same rules.
  The values themselves are read and written by `System.ObjectJson`, which
  does the same for any object's published properties (a control's options,
  a saved layout): `help\object-json.md`.
- **Settings lifetime**. `Application.LoadSettings(Settings)` watches for changes without taking ownership
  of the object. If you free it while the application is running, call `Application.ForgetSettings(Settings)`
  before `Settings.Free` so a later reload cannot write to freed memory. This stops monitoring and releases
  the settings store. To keep pending changes, call `Application.SaveSettings(Settings)` first.
  A `TComponent` automatically unregisters when destroyed.
- **Where the settings are** (`Application.SettingsLocations`): the user can
  choose, while the application runs. `slUser` (the default), `slExe` (beside
  the executable, as `Title.settings.json`; `settings.json` there stays the
  shipped defaults), `slExeConfig` (`config\`), `slUserData` (`userdata\`) or
  `slCustom` (any folder, also as `Title.settings.json`). The settings
  objects' files, `config.json` and `state.json` go together; `Paths.Config`,
  `Data`, `Logs` and the rest stay. `Paths.SettingsLocation` and
  `Paths.SettingsFolder` say where they are now.

  ```pascal
  var Found := Application.SettingsLocations.Check(slExe);
  if not Found.Usable then
    ShowMessage(Found.Problem)                     // Program Files, no such drive ...
  else if Length(Found.ExistingFiles) = 0 then
    Application.SettingsLocations.Change(slExe)
  else if AskUseTheirs then                        // other settings are there
    Application.SettingsLocations.Change(slExe, '', esUse)
  else
    Application.SettingsLocations.Change(slExe, '', esOverwrite);   // theirs kept as .bak
  Application.SettingsLocations.Change(slCustom, 'D:\Sync\Settings');
  ```

  `Change` copies, reads the copies back and only then writes down the place;
  an error or a power cut before that leaves the old place in use. The old
  files are never removed, so going back later asks about them. Without the
  third argument other settings there raise `ESettingsExist`. A place beside
  the executable is written in `Title.location` there and holds for everyone
  who runs that copy; the user's folders and a chosen folder are this user's
  own choice, kept in `%LOCALAPPDATA%\Company\Title`. This user's choice for
  this copy comes first, then `Title.location`, then `portable`, then the
  user's general choice; an application may ship a `Title.location` with the
  line `location=config`. `LUMI_APP_ROOT` comes before all and cannot be
  changed.

  When the chosen folder is not there (a drive taken out), `LoadSettings`,
  `SaveSettings` and `Application.Config` raise `ESettingsLocation` instead of
  starting empty; `Paths.SettingsProblem` says why. To go on without it:
  `Change(slUser, '', esUse)`. `[Secret]` values are in the Windows Credential
  Manager of this user and PC, wherever the files are: on another PC they are
  empty.
- **Command line**: split by Windows' rule (`CommandLineToArgvW`), GNU
  syntax (`--name=value`, `--name value`, `-n value`, `-abc`, `--no-flag`,
  `--`). Options are an object's published properties: `[Option('o',
  'output', 'help', 'FILE')]`, `[Required]`, `[Arguments('FILE', 'help')]`
  on a `TStrings`, `[Description]` on the class; `--help` is made from them.
  The decimal point of a number is a point on every PC; one with a comma
  (`1,234`, `1,5`) is an error.
- **Window state**: `RememberState = true` on a form keeps its place, size,
  maximized state and DPI in `state.json` (`Paths.StateFile`); a monitor that is gone is
  ignored.
- **Instances**: `MaxInstances` (one named mutex per slot); a start beyond
  it hands its command line to a running copy (`OnSecondInstance`), which
  comes to the front.
- **Modal windows**: `OnModalBegin` before the first modal form or message box
  opens, `OnModalEnd` after the last one closed (also when `ShowModal` raises);
  one opened over another tells nothing. `TApplicationEvents` has both.
  `ModalStarted` / `ModalFinished` around a dialog of another library's count it
  too; `ModalLevel` is how many are open. A form's `Monitor` is the monitor it is
  on, before it has a window the one it will open on.
- **The window a dialog belongs to**: a modal form, a message box and a file
  dialog belong to the active window and stand over it, also when that one stays
  on top. While another program is in front none is active: the innermost modal
  form, else the window the user was last in, else the main form. A minimized
  window is passed by. `DialogOwnerWindow` gives it for a dialog of Windows' or
  another library's (`GetActiveWindow` is 0 then, and a dialog of no window goes
  behind the program's). The units under the VCL - Windows Hello
  (`TUserConsent`), Windows' credentials (`TWinCred`), `ShellOpen`, a script's
  `host.alert` - take the same one through `OwnerForDialog` (System.DialogOwner):
  the window the caller gives, else the VCL's choice, else, without the VCL or
  on another thread, the active window.
- **Own controls**: what follows a control's caption, font or color is best
  kept in `CaptionChanged`, `FontApplied` (`MetricsChanged` in a
  `TCustomControl`) or `ColorApplied`: they run before `CM_TEXTCHANGED`,
  `CM_FONTCHANGED` and `CM_COLORCHANGED`, also when a descendant answers the
  message without `inherited`. While a `.form` is read, a component is
  `csReading` as long as its properties and children are read (as in Delphi),
  and `Loaded` runs once, after the form's last file (its base forms' come
  first).
- **When a form file is read**: as in Delphi 13, inside `inherited Create` of a
  form, a data module or a frame. The lines after `inherited` find the
  controls, and what they set wins over the file. Then `OnCreate`, later
  `OnShow`. The form is `csLoading` meanwhile; `Loaded` runs for the form
  first, then for each child before its parent. `CreateNew` reads no file and
  calls no `Loaded`.
- **A form's Components** are the ones the application put there, as in Delphi:
  the actions of `Commands` are not among them.
- **Administrator rights**: `IsElevated`, `RegisterElevatedTask`,
  `RunElevated` (the same executable, elevated, runs only that task; the UI
  keeps painting; `EElevationCancelled` when the user says no).
  `TButton.ElevationRequired` shows the shield.

`lumi lib` and `lumi build` check that every package and executable finds
what it imports from the packages (`LUMI0011`); Windows would otherwise
refuse to start it (0xC0000139).
`lumi lib` also checks that no unit is in two of the platform's packages
(`LUMI0021`): a package that uses a unit of a package it does not require gets
a copy of it, and a process loading both would have two. An application's own
packages are checked in the same way when it is built.
It checks as well that the `rtl` package's units do not use the system's API
(`LUMI0022`): of `rtlwin`, below it, they see only `System`, `objpas` and the
shared types, not `Win32.*`, `Winapi.*` or `System.Internal.WinRtl`, so `rtl`
can stay the same source on another system. The units that still do are listed
in `source\rtl\rtl-os-users.txt`; the list only shrinks, and a unit on it that
no longer uses the API is an error too. What a unit uses is read from its ppu,
after conditional compilation.

## Global hotkeys

`TGlobalHotKeys` (`Vcl.GlobalHotKeys`, the palette's System page) registers
keys that reach the application whichever program is in front. Each of its
`Items` has a `Name`, a `ShortCut`, `WinKey` (a `TShortCut` cannot hold the
Windows key), `Enabled`, `Repeats` (off: once per press, however long the key is
held), and what to do: `OnExecute` or an `Action`. `Active` turns all of them on
and off. Nothing is registered at design time.

```pascal
if not GlobalHotKeys1.Add('show', 'Ctrl+Alt+S', procedure begin Show; end) then
  ShowMessage(GlobalHotKeys1.Find('show').ErrorText);   // another program has the key

TGlobalHotKeys.Instance.Add('hide', MOD_ALT or MOD_CTRL, VK_F2, procedure begin Hide; end);
```

- **`Add`** takes a `TShortCut`, a text (`'Win+Shift+K'`) or Windows' modifiers
  and key. It returns `False` when the key could not be registered; the item stays,
  with `Status` (`ghInUse`, `ghFailed`), `ErrorCode` and `ErrorText`. `OnRegisterFailed`
  tells every failure, a form file's items too. A name that is there already gets
  the new key and the old one is released; names are not case-sensitive. `Retry`
  tries the failed ones again.
- **Order**: the component's `OnExecute` comes first and can set `AHandled`; then one
  of the procedure given to `Add`, the item's `OnExecute`, its `Action`. A disabled
  action runs nothing, but the key stays registered; `Enabled := False` on the item
  gives the key back.
- **Modal windows** do not stop a hotkey. While an item's handler is still running (a
  dialog it opened is on the screen), pressing the same key again does nothing.
- A handler may remove items or free the component. Its exceptions go to
  `Application.HandleException`.
- Use it from the main thread. A letter without a modifier can be registered, and then
  no program receives that letter.

With a `TKeyCaptureEdit` on a settings page:

```pascal
procedure TSettingsForm.FormShow(Sender: TObject);
begin
  HotKeys.Find('show').ShowIn(ShowKeyEdit);      // its key, and whether it is registered
end;

procedure TSettingsForm.ShowKeyEditChange(Sender: TObject);
begin
  HotKeys.Find('show').ApplyFrom(ShowKeyEdit);   // registers it; the edit shows the result
end;
```

## Kinds of picture files

`System.ImageFiles` tells what a picture is by its first bytes, not by its name.
It decodes nothing and needs no graphics library, so a server can use it too.

```pascal
var Kind := ImageFileKindOf(Bytes);              // ikJpeg, ikPng, ... or ikUnknown
if Kind in [ikJpeg, ikPng, ikWebP] then
  Save(Name + ImageFileExtension(Kind), ImageFileMediaType(Kind));   // '.jpg', 'image/jpeg'
```

- `ImageFileKindOf` takes bytes (and an offset in them), a stream, whose position
  stays where it was, or a file name.
- It knows JPEG, PNG, GIF, BMP, WebP, TIFF, HEIF (HEIC), AVIF, icons, PSD and
  JPEG XL. Most camera raw files are told as TIFF, whose head they have.
- A known kind does not mean that the picture is whole, or that this PC can draw
  it: Windows reads WebP, HEIC and AVIF with extensions from the Store.
  `TWic.CanDecode` (`Vcl.Wic`) decodes the picture and answers that.
## System information and monitors

Units of `rtlwinx`, for Windows only. A query is a class function that returns records;
a monitor is a component with `Active`. What cannot be read for want of permission is told -
an exception, or a field that says so - and is never an empty value.

```pascal
FolderMonitor1.Folder := 'D:\incoming';
FolderMonitor1.Filter := '*.csv;*.xml';
FolderMonitor1.Active := True;                       // OnChange, OnOverflow, OnError, OnRestored

for var Item in TNetConnections.FindPort(8080) do
  Memo1.Lines.Add(Item.StateText + ' ' + Item.ProcessText);

TServices.Restart('MyService', 60000);               // needs an administrator

var Query := TEventQuery.Create('System');
Query.Levels := [elCritical, elError];
Query.Since := Now - 1;
for var Item in TEventLog.Query(Query).Records do
  Memo1.Lines.Add(Item.Source + ': ' + Item.Text);
```

- **`TFolderMonitor`** (`System.FolderMonitor`, the palette's System page) reports files
  created, modified, deleted and renamed, with full paths. Changes of the same file
  within `DelayMs` come once; a file kept being written comes about every two seconds.
  A rename has both names (`OldPath`, `Path`). `OnOverflow` means that Windows dropped
  changes: scan the folder again. When the folder disappears (deleted, renamed, a network
  drive lost) `OnError` comes once and it is tried again every `RetryMs`; `OnRestored` is
  the time to scan. A change does not mean that the writer has finished with the file.
- **`TServices`** (`System.Services`) lists services and reads their state, start type,
  account and dependencies; `Start`, `Stop` and `Restart` wait until it is done. The timeout
  is extended while the service reports progress, up to ten times. `Stop` refuses when
  running services depend on this one, unless `AWithDependents` is set; it returns the ones
  it stopped. `ConfigError` other than 0 means the configuration could not be read.
  **`TServiceMonitor`** (the System page) tells state changes without polling.
- **`TNetConnections`** (`System.NetConnections`) lists TCP and UDP, IPv4 and IPv6, with the
  process. `ProcessKnown` is `False` when the name could not be had.
- **`TEventLog`** (`System.EventLog`) reads by log, source, level, period and event number;
  `TEventPage.Bookmark` goes on from there. When the program that wrote a record is gone its
  text cannot be made: `MessageError` says why and `Values` still has the values. `Report`
  writes a record; it does not register the source, which is the installer's work.
  `TEventLogMonitor` tells new records. The `Security` log needs an administrator.
- **`TScheduledTasks`** (`System.ScheduledTasks`, the Task Scheduler 2.0) saves, runs, stops and
  deletes tasks under the application's own folder (`Folder`, by default `\Company\App`); tasks
  elsewhere are read only. The defaults of `TScheduledTask` are not those of Windows: it runs on
  battery, has no time limit and makes up for a missed run. `TTaskResult.Outcome` tells "not run
  yet" from a failure. When Windows refuses, the exception names what needs an administrator.
  See `system-monitoring.md` for this and the monitors below.
- **`TNetworkMonitor`** (`System.NetworkMonitor`, the System page) tells the network lost and
  back and addresses changed, once things are quiet for `DelayMs`. `Current` reads the state.
- **`TDeviceMonitor`** (`System.DeviceMonitor`, the System page) tells USB devices, serial ports
  and drives plugged in and out, with the vendor and product number, `COM3` or `E:\`.
  `Devices` lists those there are.
- **`TProcessMonitor`** (`System.ProcessMonitor`, the System page) measures CPU, memory and I/O of
  processes and tells their start and end, by comparing at `IntervalMs`: one that lives shorter
  is not told. `AccessError` other than 0 means that a 0 is not a value.
- **`TPerfCounters`** (`System.PerfCounters`, the System page) measures performance counters by
  their English names in every language of Windows; `(*)` is every instance. `Known` is `False`
  when there is no value, with the reason in `ErrorText`.
- **`TWmi.Query(wql)`** (`System.Wmi`) reads what `TSysInfo` does not have: rows with typed values,
  within a time limit, from any thread. `EWmi` says why a query failed. Look at `TSysInfo` first.
- **`TSysInfo.ToJson`** (`System.SysInfo`) writes the computer's facts for a support request, by default
  without what identifies a person or the computer (`omitted` lists it).
- **`TSecurityStatus`** (`System.SecurityStatus`), **`TFirewall`** (`System.Firewall`), **`TStartupPrograms`**
  (`System.Startup`) and **`TWindowsUpdates`** (`System.WindowsUpdates`) read antivirus, TPM and BitLocker,
  the firewall's settings and rules, what starts at logon, and updates with whether a restart is needed.
  Read only. Unknown is not "off", and none of it proves that a computer is safe.
- **`TWifi`** (`System.Wifi`), **`TShares`** (`System.Shares`) and **`TBluetooth`** (`System.Bluetooth`) read
  adapters and networks, shares with their users and open files, radios and paired devices.
  `Sessions` and `OpenFiles` need an administrator, Wi-Fi networks the permission for the location.
- **`TSysInfo.UsbDevices`** and **`.AudioDevices`**: the tree of USB devices, speakers and microphones.

**Threads.** Events come on the main thread (`EventThread = etMain`). A console program or a
service without a message loop sets `etWorker`: events then come one at a time on the monitor's
thread. After `Active := False` or `Free` returns no event comes; both may be called inside an
event. A new monitor derives from `TSystemMonitor` and `TMonitorSession` (`System.Monitoring`).

## Reading text aloud

`TSpeech` (`System.Speech`, the palette's System page) reads text with the voices built into Windows.
Nothing is installed or shipped with it and it needs no network.

```pascal
Speech1.Speak('저장했습니다.');            // stops what was being read; does not wait
Speech1.Append('다음 전표로 넘어갑니다.');  // after what is being read
Speech1.SaveToFile('안내 말씀 드립니다.', 'C:\Temp\notice.wav');
```

- `TSpeech.Instance.Speak('안녕하십니까', 'ko')` reads from anywhere without a component on a form: one object for the
  program, on the main thread only. Set its `Volume`, `Rate` ... once.
- `Speak`, `Append` and `SaveToFile` take the language as the last argument (`'ko'`, `'en-US'`), for that text only. A language the PC
  has no voice for raises `ESpeech`.
- `Voice` and `Output` take a name or a part of it (`Heami`); `TSpeech.Voices` and `TSpeech.Outputs`
  list them. A name the PC does not have falls back to the default of Windows. With `Voice` empty, text with
  Hangul goes to a Korean voice even when the default voice is another language.
- **The voices differ from PC to PC**: `TSpeech.CanSpeak('ko')` tells whether there is a Korean one. Voices are added in
  Settings > Time & language > Speech.
- `OnStart`, `OnFinish` and `OnWord` (the place being read, for marking it) come through the message loop of the
  thread that made the component. A text dropped by `Stop` or by the next `Speak` has no `OnFinish`.
- A console program uses `WaitFor`; on a form it would freeze the window.
- `Speak` raises `ESpeech` when the PC has no voice or no sound device.
- **Other voices**: an `ISpeechEngine` registered with `TSpeech.RegisterEngine` is chosen by `Engine`; empty means the voices of
  Windows. `TSpeech.Voices(Engine)` lists its voices, `Problem` tells why it cannot be used yet, and `Remote` that the text
  leaves the PC. None is part of the platform.

## SQL trace

`TSqlTrace.Enabled := True` (`Data.Sql.Trace`), or the environment variable
`LUMI_SQL_TRACE=1`, writes every statement a `TDatabase` sends to the log
(`TLog`, tag `SQL`): how long it took, the rows it read or changed, the error.
It is off by default. A statement that worked is a debug entry, one that failed a
warning. Of the parameters only the kind and the length are written, not the
value, and a value the server repeats in its error is hidden too. Text literals
in the statement are written as `'***'` and comments are left out; of a statement
that carries a password (`PRAGMA key`, `ATTACH ... KEY`, `ALTER USER ... PASSWORD`,
`IDENTIFIED BY`) everything after that word is hidden, and its error as well.
Numbers and double-quoted text (names; MySQL takes it for text) stay: pass values
as parameters.

## Passwords in connection errors

The error of a connection that failed does not hold the password: the drivers
hide it in the address they name and in what the database's library answered.
For an address of your own in a log, `RedactConnectionText` (`Data.Sql.Redact`)
writes `***` for the password of `scheme://user:password@host` and for the value
of `password=`, `pwd=`, `sslpassword=`, `sslkey=`, `key=` and the like, in a URI's
query or an ODBC connection string (`PWD={...};`); the user, the host and the
database stay. `RedactConnectionString` takes a text that is one address whole,
`RedactConnectionError` a driver's error with the address it belongs to.

## Command timeout

`TDatabase.CommandTimeoutMs`, `TDBPool.CommandTimeoutMs` and
`TConnectionPoolConfig.CommandTimeoutMs` end a statement the server does not
answer in that many milliseconds; 0 is no limit. While a `TDatabase` is open the
property reads the limit on the connection it holds, the pool's when the
component has none of its own. Setting 0 lifts the pool's limit for as long as
the component holds the connection (a long job); the pool puts its own back when
the connection returns.

`Open` and `QueryResult` read rows, and for them the limit is not a total: it counts
anew for each answer of the server, the first row and then every further row (or the
packet it comes in). A million rows that keep coming may take minutes with a limit of
ten seconds; it ends the statement only when nothing comes for ten seconds. To end one
after a total time, call `Interrupt` from another thread, or ask for fewer rows.

`TDatabase.ExecSQL` and `TQuery.ExecSQL` accept a SQL statement and return the affected row count.
Use `TQuery.Open(SQL)` for a result set or `TDatabase.ExecSQLScalar(SQL)` for its first value.
The scalar result is `Unassigned` for no row and `Null` for a SQL NULL. All four calls accept an
array of parameter values in order of first appearance, one value per distinct name.
See the [SQLite example](database.md).

`ExecSQL` and `Connection.Execute` want no rows, but a statement that has some is read to
its end, for an error may come with a later row. Only with SQL Server does the limit hold for
that whole statement, its rows included. With PostgreSQL, MySQL and Oracle it does not: as
with `Open` it counts anew for each answer of the server, so an `ExecSQL` of a `select`
whose rows keep coming runs past the limit. SQLite has no limit at all. `Interrupt` ends
either while the rows come, with every server.

Oracle sends rows by the lot: one at first, then up to 1,024 (or 2 MB) as long as they come
quickly, and the limit is for one lot. Rows with a `LONG`, LOB or `XMLTYPE` column come one
by one, a call to the server for each.

## SQL Server: temporary tables and SET

A statement without parameters is sent to SQL Server as it is, by `Open` and by
`ExecSQL`. The `#` table it makes and what it sets (`SET IDENTITY_INSERT`,
`SET DATEFORMAT`, `SET XACT_ABORT`, `USE`) stay for the following statements of the
same connection, until the connection goes back to its pool.

A statement with parameters is run the way a procedure is. A `#` table made in it,
a `SET` and a `USE` end with the statement, and the server gives no error:

```sql
select * into #picked from orders where customer = :c   -- #picked is gone at once
```

Make the table first, without a parameter, and fill it with one:

```sql
select * into #picked from orders where 1 = 0
insert into #picked select * from orders where customer = :c
```

(An identity column comes along with `select ... into`: name the columns, or make the
table with `create table`.) A `SET` that a statement with parameters needs is sent
before it, as a statement of its own. A global `##` table, too, is best made without a
parameter. All of this goes for an ODBC connection to SQL Server as well.

A `TDatabase` keeps one connection while it is open. `SET NOCOUNT ON` stays like the
others. After it `RowsAffected` of `ExecSQL` is still right for one `INSERT`, `UPDATE` or
`DELETE`: it is the statement's own count, without the rows its triggers change. For
several statements or a procedure it is 0 whatever has changed: a program that reads that
0 as "no such row" must send `SET NOCOUNT OFF` first. A statement that only reads rows,
such as a `SELECT`, is -1 with every database.

`ApplyUpdates` does not depend on it. It asks for `@@ROWCOUNT` together with each
delete, so neither `SET NOCOUNT ON` nor the row counts of a trigger make it take a
deleted record for one that another user has deleted before. When `SQLDelete` calls a
procedure with `SET NOCOUNT ON` in it, or sends several statements, the count may not be
known: a row that was gone already then goes unnoticed. Let such a procedure or text
raise an error (`THROW`) when it finds no row.

An error among the rows of SQL Server (`select 1/id from t` with an id of 0) comes with
the row, not with the statement. `Connection.Execute` and `ExecSQL` read all results to
the end, so they raise it too, although nobody has asked for the rows. That costs little,
because the rows are sent in any case, but a large `select` belongs in `Open`. `QueryInt`
and `QueryStr` read the first row only: an error after it is not seen.

### What cannot be read is an error

`QueryStr` raises `EDatabaseError` when its statement fails, like `QueryInt`. An empty
text means that there is no row, or that the value is NULL or empty. Where a failure is
expected (a function that only a newer server has), ask with
`TConnectionCommon.TryQueryStr` (`Data.Sql.Connection.Common`): it returns False.

An error of a later statement of one text (`insert ...; select 1/0`) is raised too, with
PostgreSQL as with SQL Server, and `ReadBlobChunk` raises when the BLOB cannot be read.

`ReadBlobChunk` and `GetBlobSize` raise too when the row of the key (`TSqlBlobData.RowKey`)
is not there any more, also when it goes between two parts: what has been read until then is
not the whole BLOB. A row that is there with a BLOB that is NULL is no error: nothing, and
the size -1. The key of PostgreSQL is the place of the row, and an update of the row gives
it another one. A key is not to be kept for long: once a table has been made anew, or a deleted
row has left its place, the same key may be that of another row.
A part is empty only after the end of the BLOB, or when the BLOB is NULL. Each part is compared
with the size the server tells in the same statement, and one that is shorter than it must be raises.
A call with `ASize` -1 reads at most 256 MB from Oracle, and raises for more: read it in parts.
A column of texts (`text`, `longtext`, `nvarchar(max)`, `CLOB`) raises with every server, NULL or not:
its text comes with an ordinary query. SQLite is different, because there the value has the type and
not the column: a text is read as the bytes it is stored in, and only a number raises.
The column of a BLOB that has another name in the result (`select photo as p`) is in
`TSqlBlobData.SourceColumn` under its name in the table. A BLOB that an expression makes has no
row key, and its bytes come with the result, however many they are.

The lists of the provider (`GetTables`, `GetColumns`, `GetIndexes`, `GetForeignKeys`,
`GetTriggers`, `GetTableDetail`, `GetProcedures`, `GetFunctions`, `GetSequences`) raise
as well when the dictionary cannot be read, or not to its end. An empty list means that
there is nothing, or that the connection is closed.

The lists of a table are those of the one table that the name means: in the schema of the
user, and with SQL Server in `dbo` after it. With SQL Server a name that is in neither, but
in several other schemas, is an error: write it with its schema (`sales.orders`).

Rows that end because the connection is lost are an error too, for these lists as for
`Open`, `ExecSQL` and `QueryResult`: a result never ends early as if all had come.

### The text of a table

`GetDDL` gives the statement that makes a table or a view. That of SQL Server and PostgreSQL
is written from the dictionary: the columns, with their defaults, identity and expressions,
and the primary key. Not in it: other constraints and indexes, foreign keys, comments and
privileges. Types, functions and sequences of the database's own must be there before it runs;
the sequence of a `serial` comes with it.

It is empty when one statement cannot make the same: with PostgreSQL a partition, a table that
inherits, a foreign table, one of a composite type (`OF`), and an identity whose start the user
may not see; with SQL Server a view whose text is encrypted. A partitioned table itself has its
`PARTITION BY`, without the partitions.

### No UPDATE or DELETE without its condition

A statement that would change every row is not made for a program that has not asked for
it:

- `GenerateUpdate` and `GenerateDelete` name the row by the primary key, or else by a
  unique index whose columns are all `NOT NULL` (`GetRowKeyNames`). A table with neither, a
  view and a table that is not there raise `EDatabaseError`. A `DEFERRABLE` key or unique
  constraint (PostgreSQL, Oracle) is not taken either: until the commit two rows may have
  the same value. Write the condition yourself for such a table. `GenerateDelete` used the
  first column before, and deleted every row with that value. `GenerateSelect` and
  `GenerateInsert` need no key.
  Both ask the database for the columns and the key each time, so that a table that has been
  made anew is not written to by its old key. That takes a few milliseconds a call (measured on a
  local network: MySQL 1, PostgreSQL 2.6, Oracle 4.4, SQL Server 5.5), and more for a table with
  many columns. Make the statement once, and use it for many rows with its parameters.
- The SQL editor of a `TQuery` takes the key from `KeyFields`, or else asks the database
  for it. When it finds none among the columns of the `SELECT`, it makes the `INSERT` only
  and says so: write the columns in `KeyFields`.
- `TMemoryTable` (`Data.MemoryDataSet`, package `dbrtl`) combines `TMemTable` and `TMemoryDataSet`.
  Both names remain aliases in code and form files. Saving a form writes `TMemoryTable`.
  Use `FieldDefs` and `Rows` for initial data. Console programs need no `vcldb` for this table.
- Set `TField.CalcExpression` while the data set is closed. Both `fkCalculated` and `fkInternalCalc`
  accept expressions such as `Price * Qty` using the syntax of `Filter`. Expressions run before
  `OnCalcFields`. See [memory tables](memory-tables.md).
- `TDatabase.Driver` stores a registered string name. Pascal keeps constants such as `dbPostgreSQL`.
  Form files use `Driver = "PostgreSQL"`. See [driver registration](database.md).

- `ApplyUpdates(-1)` of a `TQuery` or a `TTable` is `ApplyUpdates`: the first error rolls
  everything back and raises. `TMemoryTable.ApplyUpdates(-1)` saves every row it can, as in
  Delphi (Memory tables).
- A `TTable`, or a `TQuery` with a `TableName`, whose `KeyFields` is empty finds its rows by
  the primary key of the table. The database is asked for it at the first save and not at
  `Open`. Without a primary key an update or a delete, and `ApplyUpdates`, raises before
  anything is written, and says to set `KeyFields`; a unique index is not taken instead.
- An INSERT names only the columns that were given a value; the others get the default of the
  database, which is read back into the row (by a SELECT with the key; a column that came back
  NULL is not asked for again until the dataset is reopened). PostgreSQL, Oracle, SQLite and
  MariaDB 10.5 return it with the INSERT (`RETURNING`): the first row is read by a SELECT, the
  second by both, and when they agree the rest by the INSERT alone. They do not agree when a
  trigger changes the row after it was inserted; such a table keeps the SELECT. SQL Server and
  MySQL always take it. `FetchDefaults := False` reads the key and the new number only. `Clear` and `Value := Null` are
  values: NULL is sent. A delta carries the difference: `TDeltaRecord.UnsetFields`, `unset` in
  the JSON of a change. A delta without it, from an older version, sends every column.
- `TField.DefaultExpression` is worked out for a new row before `OnNewRecord`, by the
  expression engine of `Filter`: `'text'`, numbers, `TRUE`, `FALSE`, `NULL`, `NOW`,
  `CURRENT_TIMESTAMP`, `CURRENT_DATE`, `CURDATE`, `CURRENT_TIME`, `CURTIME`, `NEWGUID()`. Text
  without quotes, another field, a value that is too long, out of range or would be rounded
  raises `EDatabaseError` with the name of the field. `OnChange` is not called. A `TDataSet`
  of your own calls `AssignDefaultExpressions` (`Data.MemoryDataSet`) in `DoOnNewRecord`.
- `TField.OnValidate` is called in `dsEdit` and `dsInsert` for `fkData` and `fkInternalCalc`
  fields, memo and BLOB fields included (when the stream is freed), with the new value in the
  field. An exception puts the old value back; `OnChange` comes only after an accepted value. A
  value the handler gives the same field is not asked about again. `AppendRowsFrom` and
  `UpdateRowsFrom` call it, loading and deltas do not; `FillWithoutValidation`
  (`Data.MemoryDataSet`) fills a dataset without it. A `TDataSet` of your own calls
  `ValidateNewValue` once the value is in its edit buffer, and restores the buffer when it raises.
- `TField.CustomConstraint` (when a value is put in, after `OnValidate`, and at `Post`) and
  `TDataSet.Constraints` (at `Post`) are conditions in the language of `Filter`: `x > 0 and x < 100`,
  `x` any name that is no field. NULL passes, as with CHECK. `ConstraintErrorMessage` /
  `ErrorMessage` is the text of the `EDatabaseError`; an expression that cannot be read raises
  one too. Loading, defaults and deltas are not checked; `ImportedConstraint` is only kept. A
  `TDataSet` of your own calls `CheckFieldConstraint` and `CheckRowConstraints`
  (`Data.MemoryDataSet`).
- `TJsonDataSet` and `TRestDataSet` check `Required` at `Post`. A field required by the contract
  only (`FieldDef.Required`) passes when this edit did not touch it: it is left out of the JSON.
- `fkInternalCalc` fields are a column of the rows, set in `OnCalcFields` while `State` is
  `dsInternalCalc`; they can be sorted, filtered and summed, and are never sent. `TJsonDataSet`
  and `TRestDataSet` have them and `fkCalculated` and `fkLookup` fields too, by the same rules
  (`TCalcRowsDataSet` in `Data.CalcRows` is the ancestor of all of them). The values are not in
  the JSON array; `ChangesToJson` and what is sent leave out every field that is not `fkData`.
- A button that cancels (`Cancel`, or `ModalResult` `mrCancel`, `mrClose`, `mrAbort`) and closing
  the window go past the data control being typed into: it is neither checked nor written, and the
  focus stays in it. What was typed is dropped when the form closes or `DataSet.Cancel` is called,
  and stays when the form does not close. Its `OnExit` may come after the button's `OnClick`.
- `Post` takes what is being typed in the data control that has the focus. When the field refuses
  it, `Form.FinishInputs` is False and buttons that accept the form do not run, as for text that
  is no value (`TControl.ValueRefused`).
- An exception in `OnNewRecord` leaves the dataset in `dsBrowse` without the new row.
- `ApplyUpdates` needs every column of the key in the row. With a part of the key only,
  the row fails and nothing is changed; before, the rest of the key found other rows too.
- A mapper statement whose conditions are all left out (`<where>`, `<if>`, `<choose>`,
  `<foreach>`) raises `EMyBatisError` when it is an `update` or a `delete`. One that is
  written without a condition runs as it is written. `TMyBatis.AllowsAllRows := True` lets
  the others through as well.
- The import of Excel that replaces a table's rows does not empty the table when it cannot
  begin a transaction.
- The import of Excel leaves out the rows the server refuses and saves the others, on SQL Server
  too, where one value of the wrong type ends the transaction. The name of the table may have its
  schema (`sales.orders`). A date cell goes in as `2026-12-30 21:05:07`, not as the number the
  workbook keeps.

What the program writes itself (`SQL`, `SQLUpdate`, `SQLDelete`) is sent as it is.

## Work that is running when the program ends

A program always ends, whatever its thread pool (`TTask`, `TParallel`) does:

- Work that has begun gets `TThreadPool.ExitTimeout` (`System.Threading`) to end: 10 seconds
  for all of it together. The main thread runs what such work asks of it with `Synchronize`.
- Work that has not begun does not begin any more.
- What has not ended by then is left, and a note says where its code begins, on which thread it
  runs and for how long. The note goes to the log file (`TLog`, when the program uses it), the
  error output of a console program and the debugger. The exit code stays as it was.
- A task that calls `Halt` is not waited for itself. Other work that has begun is, and so is a task
  that waits for the one that called `Halt`: it uses up the time.

`TThreadPool.ExitTimeout := INFINITE` waits as long as it takes, as Delphi does: one task that never
returns then keeps the program from ending. A thread of the program's own (`TThread`,
`CreateAnonymousThread`) is not waited for, as in Delphi. Work that must not be cut off is
better waited for before the program ends (`ITask.Wait`).

## Log relay

`TLogRelay.Install` (`System.Log.Relay`) sends the program's log (`TLog`) to a
log viewer as it is written: over the named pipe `LumiLogRelay` on the same
PC, or elsewhere with `LUMI_LOG_RELAY=pipe://name` or `udp://host:port`.

`TLogRelayOptions.Mask`, or the environment variable `LUMI_LOG_MASK=1` (`true`,
`on`, `yes`), replaces sensitive values by stars before an entry leaves the
program. It is off by default. Masked are: JWTs, the value after `Bearer` or
`Basic`, the value of anything named `password`, `passwd`, `pwd`, `secret`,
`token`, `api_key`, `access_key`, `private_key`, `authorization` or
`credential` (`name=value`, `"name":"value"`), an e-mail address before the
`@` (its first character stays), the last six digits of a resident
registration number, the first twelve of a card number and the middle of a
mobile phone number. The text of an entry is always masked, its detail unless
it is bytes (`binary`). The relay's own thread does it, so the thread that
logs is not slowed; other log handlers (a file) still get the text as it was
written. `TLogRelay.MaskText` is the same function for the program's own use.
The rules are those of the other lumiLog clients.

## Korean holidays

`TKoreanHolidays` (unit `System.Holiday`, no screen needed) knows the Korean public holidays of 1950 to 2050 with
their substitute holidays, each from the year the law gave it. The calendars (`TMonthCalendar`, `TDateTimePicker`,
`TDateRangePicker`, `TScheduler`) show them with `WeekOptions.UseKoreanHolidays`; in the designer, Show Korean Holidays
in the control's menu turns it on. They are red; `WeekOptions.HolidayColor` sets another colour, `clNone` none.

Temporary holidays and election days cannot be known ahead. The application adds them once, for every calendar and
for the workday functions:

```pascal
TKoreanHolidays.Add(EncodeDate(2026, 6, 3), '지방선거일');
TKoreanHolidays.AddFromFile('holidays.txt');   // lines of 2026-06-03=지방선거일, or what ToJson writes
DueDate := TKoreanHolidays.WorkdayOnOrAfter(DueDate);   // the day itself, or the next one that is no day off
```

A day that is already a holiday or a substitute holiday keeps its name, so a whole year's list can be added as it is.

## Decimal numbers

`TDecimal` (unit `System.Decimals`) holds a number as its decimal digits, so 0.1 is 0.1 and adding it ten times is 1.
Sums, differences and products are exact (up to 200 significant digits); a quotient is rounded at 40.

```pascal
var Price: TDecimal := 1234.5;                     // whole numbers, Currency and Double convert by themselves
var Total := Price * 3 + 0.1;                      // 3703.6
Total.ToString                                     // '3703.6', the same in every locale
Total.Format(2)                                    // '3,703.60' in the locale of the PC
Total.Round(0)                                     // 3704; the second argument is a TDecimalRounding
Total.ToCurrency; Total.ToInt64                    // an error when the value does not fit, never a cut value
'1,234.50'.ToDecimal; (1200).ToDecimal; Amount.ToDecimal

Price.Percent(10); Price.AddPercent(-15)           // 10% of it; 15% off
Total.SplitVat(Supply, Tax)                        // Supply + Tax is always Total
TDecimal(100).Allocate(3)                          // 34, 33, 33
TDecimal(1000).Allocate([5, 3, 2])                 // 500, 300, 200
Total.Fits(15, 2)                                  // would NUMERIC(15,2) hold it as it is?
TDecimal.Sum(Values); TDecimal.Average(Values)
```

- A `Double` is read as the 15 digits it shows. A number with more than 15 digits is written as a text:
  `TDecimal.Parse('1234567890.123456789')`.
- `TRoundingRule` gives a rounding a name and keeps it in one place: a multiple and a way to round. `ToString` and `Parse`
  (`10 Down`) let a table of rules live in the settings or in the database.

  ```pascal
  TaxRule := TRoundingRule.TenWonDown;             // multiples of 10, toward 0
  Tax := (Base * Rate).Round(TaxRule);
  Shares := Total.Allocate(Weights, TaxRule, arLast);   // each a multiple of 10, together Total
  ```

- Which way a negative amount goes depends on the way to round: `drDown` cuts toward 0 (-2.5 is -2), `drFloor` goes to the
  smaller number (-3), `drHalfUp` sends an exact half away from 0 (-3), `drCeiling` to the greater number (-2). The whole
  table is in the documentation of `TDecimal`.
- `ToDecimal` comes from helpers that inherit the ones of `System.SysUtils`, so `Text.Trim` and `Count.ToString` stay. A
  helper of the program's own works beside them. Only in a unit that turns `multihelpers` off does the last helper in sight
  win, as in Delphi; there, inherit from `TDecimalStringHelper` or `TDecimalIntegerHelper`.

Why amounts come out one won off, and what to do about it: *Data entry*.

## Math expressions

`TMathExpression` (unit `System.MathExpression`, no screen needed) works out a formula a person wrote: in a settings
file, in a price rule, in an edit box.

```pascal
Total := TMathExpression.Evaluate('1200*3+10%').ToCurrency;       // 3960

var Value: TDecimal;
var Error: string;
if not TMathExpression.TryEvaluate(Edit1.Text, FormatSettings, Value, Error) then
  ShowMessage(Error);                                             // what is wrong and at which character

var Expression := TMathExpression.Create('price * qty * (1 + vat)');   // parsed once
Expression['price'] := Price;                                     // integers and Currency go in as they are
Expression['qty'] := 3;
Expression['vat'] := 0.1;                                         // a Double as the 15 digits it shows
Amount := Expression.AsCurrency;                                  // or Value, AsFloat, AsInteger
```

- **Decimal**: the values are `TDecimal`, so `0.1+0.2` is 0.3 and whole numbers and `Currency` keep every digit. A
  division that does not come out even has 40 significant digits, the last one rounded half up (away from zero).
  `SQRT`, `EXP`, `LN`, `LOG`, the trigonometric functions and a power that is not a whole number go through `Double`
  and come back with 15 significant digits.
- **Reading the result**: `AsCurrency` and `AsInteger` raise `ERangeError` when the value does not fit; nothing is cut
  off. `100/3` is no `Currency`: write `ROUND(100/3, 4)`, or round the `TDecimal`.
- **Operators**, the weakest first: `or`, `and`, `not`, `= <> < <= > >=`, `+ -`, `* / div mod`, the sign, `^`, `%`.
  `-2^2` is -4 and `2^3^2` is 512. A comparison gives 1 or 0, and anything but 0 is true; comparisons cannot be
  chained (`1 < x < 5` is an error). `div` drops the fraction toward zero and `mod` has the sign of the left side; both
  take fractions (`7.5 mod 2` is 1.5).
- **Functions**: `ABS`, `SIGN`, `MIN`, `MAX`, `SUM`, `AVG`, `SQRT`, `POWER`, `EXP`, `LN`, `LOG(x, base)` (base 10
  without the second), `SIN`, `COS`, `TAN`, `ASIN`, `ACOS`, `ATAN` (radians), `PI` and the
  rounding functions below. `IF(condition, yes, no)` works out only the side it takes, and `and` and `or` stop when the
  left side decides.
- **Names** are not case-sensitive and may be Korean. Full-width digits and signs and `×`, `÷`, `−` are read as the
  usual ones.

**Percent.** `10%` is 0.1. Alone on the right of `+` or `-` it is a part of what stands on the left, as on a
calculator:

| Expression | Value | With `moPlainPercent` |
|---|---|---|
| `1200 + 10%` | 1320 | 1200.1 |
| `100 + 5 - 10%` | 94.5 | 104.9 |
| `10% + 5%` | 0.105 | 0.15 |
| `1200 + (10%)`, `1200 + 10% * 1` | 1200.1 | 1200.1 |
| `1200 * 10%` | 120 | 120 |

`%` is never the remainder; that is `mod`.

**Rounding.** `ROUND`, `ROUNDUP` and `ROUNDDOWN` take a number of digits and go the way they go in Excel, below zero
too. The `MROUND` functions go the same ways with a unit instead: dropping what is under 10 won is
`ROUNDDOWN(x, -1)` or `MROUNDDOWN(x, 10)`, and `MROUND(x, 0.05)` or `MROUNDUP(x, 500)` has no number of digits at all.

| To a digit | To a unit | Direction | 1234.5 | -1234.5 |
|---|---|---|---|---|
| `ROUND(x, 0)` | `MROUND(x, 1)` | nearest, a half away from zero | 1235 | -1235 |
| `ROUNDUP(x, 0)` | `MROUNDUP(x, 1)` | away from zero | 1235 | -1235 |
| `ROUNDDOWN(x, 0)`, `TRUNC(x, 0)` | `MROUNDDOWN(x, 1)` | toward zero | 1234 | -1234 |
| | `CEIL(x, 1)`, `CEILING` | the larger number | 1235 | -1234 |
| | `FLOOR(x, 1)` | the smaller number | 1234 | -1235 |

Without the second argument the digits are 0 and the unit of `CEIL` and `FLOOR` is 1; the `MROUND` functions need it.
Unlike Excel, a unit is always above zero, for a negative number too.

**Every step.** `Explain` works out the same value and lists how: each variable, each operation with its numbers, each
rounding with the value before and after. It finds the step where two results went apart by one won, and it is a record
of how an amount came about.

```pascal
var Steps: TArray<TMathStep>;
Total := Expression.Explain(Steps).ToCurrency;       // ROUND(price * qty, 0)
for var Step in Steps do
  Memo1.Lines.Add(Step.ToString);
// price = 1234.5
// qty = 3
// price * qty = 1234.5 * 3 = 3703.5
// ROUND(price * qty, 0) = ROUND(3703.5, 0) = 3704
```

A step has its `Kind` (`skRounding` for the rounding functions), `Source`, `Arguments`, `Value`, `Position`, and
`Difference`, what the rounding added or took away; `Rule` is the rounding as a `TRoundingRule` (`10 Down`). `IsExact` is `False` where digits were lost; a division that does
not come out even is written with `≈`, a comparison with arrows (`qty > 5 → 3 > 5 → 0`). When the calculation ends in an error, the steps up to it are there. `Value`
does not collect them and is no slower for it.

**Numbers.** An expression in code has `.` for the decimal point and `,` between arguments, whatever the user's
locale. For what a user types, pass a `TFormatSettings`: its decimal and thousands separators are read, thousands only
in groups of three. When one of the two is a comma, `;` alone separates arguments:

| Typed | Korea (`1,234.5`) | Germany (`1.234,5`) | France (`1 234,5`) |
|---|---|---|---|
| `1,234.5*2` | 2469 | error | error |
| `1.234,5*2` | error | 2469 | error |
| `MAX(1; 2)` | 2 | 2 | 2 |
| `MAX(1, 2)` | error: use `;` | error: use `;` | error: use `;` |
| `MAX(1,234)` | error | error | error |

The last could be one number or two arguments, so it is refused; `MAX(1,234; 5)` and `ABS(1,234)` are clear.

**Variables.** `Variables` lists the names. A value set for a name the expression does not have is ignored, so an
application can offer everything it knows to a user's formula. A variable without a value is an error, not 0;
`OnVariable` is asked for it first, each time it is needed. Functions of the application's own go in when the
expression is made:

```pascal
var Functions := TMathFunctions.Create;
Functions.Add('RATE', 1, 2,                                       // one or two arguments
  function(const AArguments: TArray<TDecimal>): TDecimal
  begin
    Result := FindRate(AArguments);
  end);
var Expression := TMathExpression.Create('amount * RATE(grade)', [], Functions);
Functions.Free;                                                   // the expression has what it needs
```

**Errors** are `EMathExpression` with `Kind`, `Position` (from 1) and a message in the application's language. An
expression is at most 4096 characters and 100 brackets deep, and a value that grows too big (`9^9^9^9`) is an error, so
no input runs on for long.

**Threads.** Working an expression out does not change it: several threads may call `Calculate` on the same one, each
with a callback for its own values. `Value` uses the values stored in the expression, so nobody may set them meanwhile.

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
  `TMyBatisRegistry.Instance.LoadFolder('sql')` loads it. The editor colors these comments
  apart from ordinary ones, in `.sql` files and in SQL strings of a unit.

- **One name for the platform.** `uses Lumi;` brings forms, controls,
  styles, settings, the command line, `Data.DB` and `TDBGrid`: unit `Lumi` passes
  them on with `uses export` (MoonCompiler, unleashed mode). Its units keep
  their own names (`Vcl.Base.Forms.TForm`).
- **Project-wide uses.** `.lumiproj` `"uses": ["Lumi"]` gives every unit of
  the project those units, without a uses clause in each file
  (`--project-uses`). Naming them again is no duplicate.
- A unit of yours can pass units on too: `uses export Orders.Model, Orders.Rules;`
  in its interface.

## COM servers of a Delphi project

A unit Delphi's importer wrote for a type library (`MSXML_TLB`, `Excel2010`) compiles as it is. Its server classes
derive from `TOleServer` (`Vcl.OleServer`, in `vclx.fpl`): `Connect`, `ConnectTo`, `Disconnect`, `ConnectKind`,
`AutoConnect`, `RemoteMachineName` and the events work as in Delphi. With the old unit names in its `uses` clause
(`OleServer`, `Graphics`), give the project `"unitScopes": ["Vcl"]`.

An exception in an event's handler goes to the application, not into the server's code. The classes of ActiveX
controls (derived from `TOleControl`) are another matter: import the control again with Component > Import Component.

`Winapi.MSXML` (old name `msxml`) is Windows' own MSXML 3 and 6 in that form: `CoDOMDocument.Create`,
`Node.childNodes[0].text`. MSXML 4 is no part of Windows, so there is no `CoDOMDocument40`.

## Rules the build enforces

| Rule | Diagnostic |
|---|---|
| Sources are compiled in unleashed mode; a `{$mode}` directive is an error | `LUMI0001` |
| A form file names only registered component classes | `LUMI1001` |
| ... only published properties | `LUMI1002` |
| ... values of the right kind (integer, number, `'string'`, `true`/`false` in lower case) | `LUMI1003` |
| ... enum values that exist | `LUMI1004` |
| ... event handlers that are published methods of the form | `LUMI1005` |
| ... event handlers that take the event's parameters | `LUMI1021` |
| ... no place or size inside a container that lays its controls out (`TFieldPanel`, `TFieldBox`); a warning | `LUMI1022` |
| ... no two captions seen together with the same letter after `&`; a warning | `LUMI1023` |
| ... no label with a letter after `&` and no `FocusControl`; a warning | `LUMI1024` |
| ... no `Sorted` on a `TDBCheckGroup` that stores the places of its items in a field (`StoreValues` off); a warning | `LUMI1025` |
| ... the form's class in the unit of its name | `LUMI1026` |
| ... component references to components of the same form | `LUMI1006` |
| Component names are unique | `LUMI1007` |
| Form file syntax | `LUMI1008` |
| The file describes the class it is registered for | `LUMI1009` |
| A link or image in a project document names a file that is there (a warning) | `LUMI0050` |
| A text of the user's manual has its target in a form (a warning) | `LUMI0060` |
| ... and was written for the target as it is now (a warning) | `LUMI0061` |
| ... and is the only one for it (a warning) | `LUMI0064` |
| Every item of a form has a text, when `.lumiproj` says `"manual": {"requireText": true}` (a warning) | `LUMI0062` |
| `lumi manual` can draw a form for its page, whole (a warning: the picture, or what the message names, is left out) | `LUMI0066` |
| A page or a picture `lumi manual` would write is one it did not make: it is left as it is (a warning) | `LUMI0067` |
| The manual's texts, lock and word files can be read (an error; a form file left out of the manual: a warning) | `LUMI0065` |

| No unit is in two packages of an application, or in the program and in a package | `LUMI0021` |
| A package requires the packages whose units it uses, and contains every unit of its own | `LUMI0087` |
| The packages a project names (`"packages"`, `"loadedPackages"`) can be built | `LUMI0088` |

Form files are checked when the application is built, not when a form opens.

A unit named with its file, `SalesU in 'sales\SalesU.pas'`, in the main source or in a unit, is found from the folder of
the source that names it: its folder does not have to be in `"paths"`, and another file of that name in `"paths"` is not
taken for it.

## Service projects

A project whose `.lumiproj` names a server's configuration (`"server": "config/server.json"`) is a service: a package
that a server program loads. That server is not part of this release, so such a project cannot be run or packaged with it.

`lumi client openapi.json` needs no server: from an OpenAPI 3.1 document it writes the unit that calls the service. A
file (`application/octet-stream`) is a `TBytes`, as the body that is sent and as the answer.

| Case | Diagnostic |
|---|---|
| The service's routes cannot be registered: a path twice, a record JSON cannot hold, ... (an error) | `LUMI0080` |
| `lumi check`: a route is gone, a type is another, a field or a role is needed now, a limit is narrower (an error) | `LUMI0081` |
| `lumi client`: the document has something no Pascal type is made for (an error) | `LUMI0082` |
| `lumi run`: the server's configuration is not there, or the server ended with an error | `LUMI0083` |
| The server is not in this platform | `LUMI0084` |
| `lumi lib`, `lumi lib add`: two packages have the same place in memory (`imageBase`); the message has a free one | `LUMI0085` |
| `lumi lib add`, or `lumi lib` after it: the folder's packages or programs do not build | `LUMI0086` |
| `--target=linux64`: the toolchain has no units or linker for Linux | `LUMI0101` |
| `--target=linux64`: a screen or the Windows API, which are not built for Linux | `LUMI0102` |
| Error: a registered script is missing or the project using `testScripts` is not a test project | `LUMI0103` |
| Warning: a test script is not registered. Add it to `testScripts` to run it | `LUMI0104` |
| `lumi lib` in an installed lumiStudio: its library is built already, and its `source` folder is there to read only | `LUMI0100` |

## Formatting

`lumi format` does what the IDE's Format Source and Format Project Sources do: indentation, blank lines, the space
after a comma and around `:=`, never a line break or what the code means. A source keeps its byte order mark and its
line breaks. The options are those of the nearest `.formatter.json` above the source, up to the project's folder:

```json
{"indentSize": 2, "maxBlankLines": 1, "spaceAfterComma": true, "spaceAroundAssign": true, "keywordCase": ""}
```

(`keywordCase`: `lower`, `upper` or as it is.) Without the file `lumi format` takes the values above and the IDE those
of Tools > Options > Formatter; keep one in the project to have both do the same.

| Case | Diagnostic |
|---|---|
| `--check`: a source is not formatted (an error, at the first line that would change) | `LUMI0070` |
| The formatter would have changed the code: the source is left as it is (a warning) | `LUMI0071` |
| A source is not UTF-8: it is left as it is (an error) | `LUMI0072` |

## Unit dependencies

`lumi uses` lists the units of a project and what each uses of the others, from the sources alone (nothing is built;
both branches of an `{$IFDEF}` in a uses clause count). A unit used only by the implementation is marked. The IDE
shows the same in View > Unit Dependencies and in the units of View > Model View: an implementation's use is a dashed
line, and what is in a circle is red.

- `--why=Unit`: the shortest way from the program to the unit, step by step with the line that names the next one. It
  goes on through the platform's compiled units, so it also tells why a platform unit is in the program.
- `--dot`: the graph in Graphviz's language (`--out=file`: into a file).

| Case | Diagnostic |
|---|---|
| Units use each other in a circle, straight or through others: the shortest one is told (a warning, an error with `--check`) | `LUMI0051` |
| `--why`: nothing in the project leads to the unit (an error) | `LUMI0052` |

## Code inspections

`lumi lint` reports code that compiles but is likely wrong, from the text alone; the IDE's editor marks the same
as it is typed. `lumi build` and `lumi check` report them too (as warnings, once the code compiles), without the
ones marked *style*.

| Inspection | Kind | Diagnostic |
|---|---|---|
| A `// lumi:ignore` that ignores nothing | `ignore` | `LUMI4000` |
| A `with` statement (*style*) | `with` | `LUMI4001` |
| An empty `except` block without a comment saying why | `except` | `LUMI4002` |
| `Exit` in a `finally` block | `finallyExit` | `LUMI4003` |
| `Destroy` called instead of `Free` (*style*) | `destroy` | `LUMI4004` |
| A Boolean compared with `True` or `False` (*style*) | `boolean` | `LUMI4005` |
| A name assigned to itself | `self` | `LUMI4006` |
| An empty statement after `then`, `do` or `else` (not `while ... do ;`, which waits) | `empty` | `LUMI4007` |
| `raise` of a typecast, `EError(X)` | `raiseCast` | `LUMI4008` |
| `Format` with more or fewer arguments than its text has places, or one of another type: `%d` of a text, `%f` of an integer (`EConvertError` when it runs) | `format` | `LUMI4009` |
| A function that never sets its `Result` | `result` | `LUMI4010` |
| `Destroy` or `Loaded` without `inherited` | `inherited` | `LUMI4011` |
| An anonymous method or lambda kept from a loop (`Add`, `Queue`, assigned) that uses the variable of a `for` declared before it: there is one for all passes, so each sees the last value. The inline variables of a loop (`for var I`, `var` in its body) are others in each pass | `loopCapture` | `LUMI4012` |
| An `else if` with a condition an `if` before it had | `sameCondition` | `LUMI4013` |
| The same code in `then` and `else` | `sameBranches` | `LUMI4014` |
| An exception created and not raised | `notRaised` | `LUMI4015` |
| `raise E` in `on E: ...`: `raise` alone raises it again | `raiseAgain` | `LUMI4016` |
| A lock (`Enter`, `Lock`, `Acquire` ...) released without `finally` | `unguarded` | `LUMI4017` |
| An object used after its `Free` or `FreeAndNil` | `freedUse` | `LUMI4018` |
| A statement after `Exit`, `Break`, `Continue` or `raise` | `unreachable` | `LUMI4019` |
| A Korean particle that depends on the value before it, written one way (`Name + '을 '`, `Format('%s이 ...')`): `JosaFormat` chooses | `josa` | `LUMI4020` |
| Tests that never run: a class with `[Tests]` or `[Test]` methods, or a `TTestCase`, that the unit does not register; a `[Test]` that is not public; a public `TestXxx` without `[Test]` | `testNotRun` | `LUMI4021` |
| A row `[TestData(...)]` that does not fit its method: another number of values, a text for a number or a number for a text | `testData` | `LUMI4022` |
| A loop that reads past the end: `for I := 0 to List.Count do` with `List[I]`; the character 0 of a string. An array read past its end raises nothing without range checks (`"rangeChecks"`) | `loopEnd` | `LUMI4023` |
| A loop that changes the list it goes through: `List.Delete(I)` upwards, `Add` or `Remove` in `for .. in` | `loopChange` | `LUMI4024` |
| A local variable set in the `try` whose `finally` frees it: when something raises before, it holds anything | `createInTry` | `LUMI4025` |
| A getter that reads its own property, a setter that sets it: it calls itself until the stack is full | `ownProperty` | `LUMI4026` |
| `ParamByName` or `FieldByName` of a name that the query's SQL, a literal in the same block, does not have | `sqlName` | `LUMI4027` |
| An object created in a routine, used there alone and never freed (the usual classes, and those of the file) | `notFreed` | `LUMI4028` |

`// lumi:ignore LUMI4012 why` on the line, or alone on the line above, leaves a finding out. For a project, by code or
kind: `.lumiproj` `"lint": {"disable": ["empty"], "enable": ["with"], "errors": ["LUMI4015"]}` - never reported,
reported by a build although style, an error that fails the build.

## Words of the Korean screens

`terms.ko.json` is a glossary: which Korean word stands for an English one, and which not to write. A file's glossary is
the one in its folder or in the nearest folder above it.

```json
{"terms": [{"en": ["type"], "use": "타입", "also": ["형식"], "avoid": ["형"], "note": "..."}]}
```

`use` is what to write, `also` what is right too, `avoid` what not to write (whole words; a particle may follow). An
entry without `en` holds whatever the English says.

- `lumi terms find <word>`: what the glossary has for an English or a Korean word. Ask before writing one.
- `lumi terms check [folder|file] [--changed]`: the Korean strings of Pascal sources, `.form` files and `ko.lang` files that
  have a word to avoid. Of a form: the properties its screen shows (`Caption`, `Hint`, `Title`, `Description`, `Placeholder`,
  `AccessibleName`, `Items`, `Lines` ...), not names, fields, SQL or rows of data. `LUMI4100` is an error when the English beside it (`lang\en.lang`, `data\lang\en`) says which word it is, a
  warning when it only may be. `--changed`: only lines changed since the last commit. `--unused`: also the ignored words
  that kept nothing from being found (`LUMI4102`, a hint); for a whole project.
- `lumi terms fix [folder|file] [--changed] [--dry-run]`: what is certain written as the glossary has it, the particle after the
  word fitted to it (형은 becomes 타입은); a file's byte order mark and line ends stay. The others are listed with why they wait for
  a person: `meaning` (nothing says the word means that), `choice` (several replacements), `literal` (a string that is no
  `resourcestring`), `value` (compared, in `case`, SQL, `Pos`, a file's name, kept in the data), `both` (the right word is in the
  text too), `particle`, `again` (it would be found again). `--dry-run` changes nothing.
- `lumi terms ignore [word] [--in=phrase] [--remove]`: a word not to check in this project. It goes into `"ignore"` of the
  project's `terms.ko.json`, which is made over the platform's glossary (`"extends": "lumi"`) when there is none. Without a
  word it lists them. One text alone: `// lumi:ignore LUMI4100 why` on its line, or alone on the line before, in a source or a
  form file.
- `lumi terms set <word> [--en=a,b] [--also=a,b] [--avoid=a,b] [--note=text] [--remove]`: an entry of the project's own. What is
  not given stays; the file's other entries stay as they are written. One for an English word of the platform's glossary stands in
  its place. In the IDE: Tools > Glossary and Phrases, where the words not to check are listed too.
- `lumi terms import <file.tbx>`: a terminology list (Microsoft's, for one) kept on this computer to compare with. `find` shows
  its words with their part of speech and how often the list has them, the most used first; `check --reference` tells where it takes the English word over and the text does not (`LUMI4101`, a hint).

```json
{
  "extends": "lumi",
  "ignore": ["표지", {"word": "판", "in": ["인쇄 판"]}, {"word": "양식", "use": "서식"}],
  "terms": [{"en": ["customer"], "use": "거래처", "avoid": ["고객사", "손님"]}]
}
```

An entry of the file replaces the platform's with the same English word. Tools > Correct Terms lists what can be changed in a file,
a project or a project group (Help > Contents, Correct Terms). The form designer marks the components with such a
word, and the Object Inspector their properties (View > Term Marks). The quick fix of a marked word ignores it in the
project, on that line, or for this user in every project (`%LOCALAPPDATA%\Lumi\terms\ignore.ko.json`; the IDE only, so that
`lumi terms check` finds the same on every computer).

The IDE's editor marks the same words - by the platform's glossary in a project that has none - and its language editor in the
IDE's own Korean texts. Other programs ask with `terms.find` and `terms.check` (`lumi ide call`, a tool of `lumi mcp`).

### Phrases

The sentences many screens share - a delete question, an empty list, an error - are kept by domain (`common`; `erp`, which
has `common` below it), each in three tones for the kind of program it is:

| `tone` | for | `delete.confirm` |
|---|---|---|
| `formal` (default) | business programs | `{name}{을\|를} 삭제하시겠습니까?` |
| `friendly` | programs for anybody | `{name}{을\|를} 삭제할까요?` |
| `brief` | tills and handheld devices | `{name} 삭제?` |

- Tools > Glossary and Phrases, its Phrase tab: found by a word, put at the caret. In a Pascal source that is an expression -
  `JosaBind('{name}{을|를} 삭제하시겠습니까?', ['name', AName])` - with `System.Hangul` in the uses; the variables in the
  brackets are yours to fill in.
- `System.Hangul`: `JosaBind` puts values in by name and fits the particle to each: 거래처를, 품목을. In the braces: with a
  final consonant, then without; any pair (`{이에요|예요}`). `JosaFormat('%s{을|를} ...', [Name])` does it with `Format`'s
  places, `JosaFix($'{Name}을(를) ...')` with an interpolated string.
- `lumi phrases find [word] [--domain=erp] [--tone=friendly] [--code]`; `phrases.find` for other programs and an AI.
- `lumi phrases tone [formal|friendly|brief]`: the project's tone, asked or set (`"tone"` of its `terms.ko.json`).
- `lumi phrases check [file]`: a phrase with other values in braces than its Korean,
  another tone's ending, a word the glossary avoids, no English (`LUMI4103`).

A project adds its own, and replaces one by using its `id`:

```json
{
  "extends": ["erp", "lumi"],
  "tone": "friendly",
  "phrases": [{"id": "repair.done", "kind": "info", "ko": "수리가 완료되었습니다.", "en": "The repair is done.",
    "tones": {"friendly": "수리를 마쳤어요."}, "when": "수리 접수를 마감할 때", "words": ["AS"]}]
}
```

A phrase without the program's tone is said in `ko`, the formal one. The tone chooses what is found and put in; texts already
in a source do not change with it.

## File types

`TFileAssoc` (`System.FileAssoc`) opens a file type with the application, for the current user:

```pascal
var Spec := TFileAssocSpec.Make('.mydoc', 'MyCompany.Document.1', 'My document');
TFileAssoc.Apply(Spec, True);                  { when the user turns it on }

if TFileAssoc.State(Spec) = fasOverridden then { registered, but Windows does not open it here }
  ShowMessage(TFileAssoc.CurrentExe('.mydoc'));  { the app that does; '' when Windows asks which }
```

An app the user chose in Explorer (Open with > Choose another app) goes before a registration, and only the user changes
that. `State` and `IsRegistered` look at what Windows really uses. `Apply(Spec, False)` removes the application's own
registration only, and gives the type back to the app it replaced.

## Links to an application

`TUrlProtocol` (`System.FileAssoc`) registers a scheme of the application's own for the current user, and reads the link
it is started with:

```pascal
var Spec := TUrlProtocolSpec.Make('myapp', 'URL:My application', '--uri');
TUrlProtocol.Apply(Spec, True);                { when the user turns it on }

var Link: TUrlLink;
if TUrlProtocol.FindLink(Spec, Link) then      { myapp://patient/12?tab=memo }
  OpenPatient(Link.Segments[1], Link.Value('tab'));
```

`Application.OnSecondInstance` gives the arguments of a second start: `TUrlProtocol.FindLink(Spec, AArgs, Link)`. Any web
page can open such a link: ask before doing what cannot be undone.

## Windows' own icons

`IconName := 'segoe:Save'` is an icon of Windows' symbol font (Segoe Fluent Icons, Segoe MDL2 Assets), wherever an icon
name goes. `TSystemIcons.Names` (`Vcl.SystemIcons`) has them all.

## Installers

`lumi package` (the IDE's Project > Deployment) builds the program, gathers
what it runs on into `out\dist`, signs it when the project says how, and
makes its installer with Inno Setup: `out\installer\<name>-setup-<version>.exe`.
The script comes from the template `data\installer\installer.iss`; one at
`%LOCALAPPDATA%\Lumi\lumiStudio\installer.iss` is used instead of it, for all
your projects (a single project keeps its own with `lumi package --eject`).

- **Method RTTI on Windows**. Under **Project Options > Linking > RTTI**, the default
  **Automatic (only if the program uses it)** keeps RTTI for public methods only when the program
  uses a lookup such as `TRttiType.GetMethods`, `TRttiType.GetMethod` or `TypInfo.GetMethodList`.
  Omitting unused metadata can reduce executable size. **Published members only**
  (`"publishedRttiOnly": true`) retains method RTTI only for `published` methods even when the
  program uses those lookups. Leave the setting on Automatic if you discover public methods at runtime.
- **Debug map**. **Project Options > Linking > Debug map** replaces the two checkboxes and keeps the
  project keys `debugFile` and `stripSymbols`. **In the output file (compressed)** embeds routine names
  and line numbers for the error window and exception reports. Both flags default to false.
  `"debugInfo": true` (Debug) adds variables for the debugger. **In a separate file (.dbg)** (`"debugFile": true`)
  writes `<name>.dbg` beside the executable. Keep this file for each release. If the program runs
  without it, exception reports (`"reportExceptions": true`) contain addresses. Run
  `lumi dbg lines <report.txt> <name.dbg>` to recover routine names and line numbers. The command
  rejects a `.dbg` from another build. **None** (`"stripSymbols": true`) omits the debug map.
  On Linux the same settings control line information in stack traces for unhandled exceptions.
- **Build events**. In **Project Options > Build Events**, each configuration has a separate **Enable**
  checkbox for each command list. Set `preBuildDisabled` to `true` to skip all `preBuild` commands or
  `postBuildDisabled` to `true` to skip all `postBuild` commands. The IDE retains the commands and writes
  only flags set to `true`. Both the IDE and `lumi build` run the list by default when its flag is absent.
- **Executable compression**. Under **Project Options > Linking > Compress executable (UPX)**,
  choose Fast, Normal or Maximum. In the `.lumiproj`, set `compressProgram` to `"fast"`, `"normal"`
  or `"best"` per configuration. Omit the key for the default, Off. After all build checks and
  immediately before `postBuild`, `bin\lumiUPX.exe` (unmodified UPX 5.3.1) packs Win64 executables.
  Packages, libraries, Linux targets, tests and builds with `--debug` skip packing.
  Packing overrides `debugFile` and writes a separate `.dbg` unless `stripSymbols` is true.
  Keep the matching file for each release to recover line numbers. An invalid level raises
  `LUMI0013`. A missing tool stops the build with `LUMI0023`. If UPX cannot pack the executable,
  `LUMI0023` is a warning and the executable remains uncompressed. See [Build and run](build-run.md)
  for sample measurements, startup and memory costs, installer size and antivirus considerations.
- **dist**: the program's folder (its forms and data, not `dcu\` or `.dbg`),
  the packages and libraries it imports from `bin`, theirs after them, every
  package those name in `requires` (imported or not: a server that loads a
  package looks for all of them), and the native libraries their code names. One
  that is not found, or was built from other sources, stops `lumi package`
  (`LUMI0040`). `package.files` adds more (`"data\*.json"`),
  `package.exclude` leaves some out, `package.loads` names modules it loads by
  name. The Visual C++ runtime (`vcruntime140.dll`, `msvcp140.dll`) counts as not
  found when it is not beside the program or in `package.files`, though this
  computer has it: a clean Windows does not (`vc_redist.x64.exe` in
  `package.files` does too, for a script of your own that runs it). A DLL of
  Windows that some Windows lacks (`wlanapi.dll` on Windows Server) and that is
  imported at the start gives a warning, `LUMI0044`: declare its functions
  `delayed`. `lumi imports <folder>` checks a folder made in another way: exit
  code 1 when a program or library there imports what is neither beside it nor
  on every Windows.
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
- **Inno Setup 7** comes with lumiStudio (`tools\innosetup`); `LUMI_ISCC` goes
  before it, an installed one is used when there is none. The installers are
  64-bit: a script of your own has `SetupArchitecture=x64` in `[Setup]`. Its license allows commercial use;
  its makers ask commercial users to buy a license
  (https://jrsoftware.org/isorder.php).

```json
{ "main": "Hello.fpr", "title": "Hello", "icon": "hello.ico",
  "versionInfo": { "version": "1.2.0", "strings": { "CompanyName": "Example" } },
  "package": { "files": ["readme.txt"], "desktopIcon": true },
  "sign": { "certificate": "auto", "timestamp": "http://timestamp.digicert.com" } }
```

## A build number that counts

`"autoIncrement": true` in `versionInfo` gives every build a number of its own: `lumi build`,
`run` and `package` make the fourth number of `version` one more and, when the build
succeeds, write it into the project file (Project > Options > Version Info). A build that
fails, or that is not run because nothing changed, leaves the number.

```json
{ "main": "Hello.fpr", "versionInfo": { "version": "1.2.0.7", "autoIncrement": true } }
```

The project file is changed by the build: under version control it is a change to commit.

## Which sources a program was built from

`lumi build` puts the git commit of the project's sources into the program, whether they were all as in that commit, and
the time of the build:

```pascal
TAppInfo.Build.Commit      { 40 digits; '' when git does not follow the project }
TAppInfo.Build.ShortCommit { 1a2b3c4d, 1a2b3c4d+ when there were changes that are not committed }
```

An exception report has it in its head and `TAboutDialog` beside the version; a server's release has it in
`manifest.json`. Changes count in the project's folder and in its `"paths"` of the same repository: files git follows,
and new sources. `"buildInfo": false` in the project file leaves it out. `lumi package` with changes that are not
committed gives a warning, `LUMI0043`.

## Converting a Delphi project

`lumi migrate <.dproj | .dfm | folder> --out=<new folder>` converts a Delphi
project: its forms, the text and the binary `.dfm`, to `.form` files, its units
(`.pas`), and each program with a `.lumiproj`. For a single `.dfm` it converts
that form alone.

When a project explicitly references a unit outside its folder, the converter also processes
that unit and its associated form. It preserves their relative paths under a common output
root. Check the `folders` entry in the migration report to locate the converted project.

For a recognized FireDAC driver, `lumi migrate` maps `TFDConnection.Params` entries
`DriverID`, `Server`, `Port`, `Database` and `User_Name` to `Driver`, `Server`, `Port`,
`DatabaseName` and `UserName` on `TDatabase`. It omits the password from the form and
reports a `todo`. Set `Password` in code from secure storage before connecting.
`lumi form check` does not open connections declared in the form. Test connectivity separately.

- The source is never changed, and `--out` has to be new or empty. `--check`
  writes nothing and tells what would come out.
- `migrate-report.md` and `migrate-report.json` in the new folder list what is
  left, with the line in the `.dfm` and in the `.form`: `todo` was left out or
  does not load, `check` was carried over but may work differently.
- Units are changed only where they have to be; comments and layout stay.
  `uses` gets full names, loses the units that are not here and gains those of
  the classes in the unit. The form's fields and the names of Delphi's classes
  follow the forms, `X.Property` follows the same rules, and a line that sets
  something there is not here becomes a comment, `{ migrate: ... }`.
- What a class has is asked of the compiler. A member it does not have is a
  `todo` with its line; what compiles but means something else, such as the rows
  of a grid's `Cells`, is a `check`.
- Inside `with X do` the same holds when `X` is a name or a cast whose class is
  known.
- Not done: other `with`, database access, `asm`, `.inc` files (they are
  copied as they are). A converted project may still need work to build: `lumi
  build` tells where.
- Programs and packages that share a folder get a folder each: a folder has one
  project.
- A `.dpk` becomes a `.fpk` with a project file. It requires the packages of the
  platform its units come from, and contains the units it names and those they
  use. A program has a unit once, so
  units that several packages use belong in a package of their own, which each of
  them requires. A unit the package names and the folder does not have is a
  `todo`.
- Colors and fonts go to the control's `Style`. Code that sets `X.Color` or
  `X.Font.Color` at run time goes over them, as in Delphi.
- A component without a counterpart stays in the form as a comment, and the
  controls on it move to its parent. `lumi migrate --list` shows what becomes of
  each of Delphi's components.
- A component of another maker's has no counterpart, and is a `todo`. One whose
  unit is in the project is converted as what it descends from.
- `--adapters` adds units with Delphi's names where the forms or the code need
  them. A project with a `TStringGrid` gets
  `DelphiGrid.pas`, a grid with Delphi's rows and columns; one with a `TRichEdit`
  gets `DelphiRichEdit.pas`, one with a `TImage` gets `DelphiImage.pas`,
  one with a `TTreeView` gets `DelphiTree.pas`, one with a `TCheckBox` or a `TRadioButton` gets `DelphiCheckBox.pas`,
  one with a `TDBCheckBox` gets `DelphiDBCheckBox.pas`, one with a `TOpenDialog` or another of Delphi's dialogs gets `DelphiDialogs.pas`, one with a `TMetafile` gets `DelphiMetafile.pas`, one with Delphi's
  JSON classes gets `DelphiJson.pas`, one with GDI+ by Delphi's names gets `Winapi.GDIPAPI.pas`, `Winapi.GDIPOBJ.pas` and `Winapi.GDIPUTIL.pas`.
  `help\delphi-components.md` explains them.
- `--codepage=949` reads texts that are not Unicode; the default is this PC's.
- Exit codes: 0 nothing left, 1 an error (LUMI0095), 2 usage, 3 converted with
  something left to do or to read.

## GitHub Actions

`lumi ci init [folder] [--force]` writes `.github/workflows/lumi.yml` for the
projects in the folder and below, at the top of the Git repository they are in.
On a push and a pull request the runner (`windows-latest`) installs the lumi
release of this version, builds each program and package, and runs each test
project (`LumiTests`); errors and failed tests show at their lines. A pushed
tag `v*` also makes the installers (`lumi package`) and a draft release with
them, which you publish on GitHub.

- The file is yours to change: it is not written again without `--force`. New
  projects are added by hand, or by writing it again.
- A service project is left out (LUMI0091): its server is not on the runner.
- A project with a `"sign"` section is built but not packaged (LUMI0092): its
  certificate is not on the runner. Package it on your PC.

`help\github-actions.md` is the guide: releases, changing the workflow,
troubleshooting.

## Another language in a multi-line string

The code editor colors the text of a multi-line string as the language it is in. A comment before the quotes names it:

```pascal
Query.SQL.Text := {sql} '''
  SELECT id, name
    FROM customers
   WHERE id = :id
  ''';
```

The names are `sql`, `json`, `xml`, `html`, `css` and `js`. Without a comment, the first line of the text tells the
language, after the comments it starts with (`/* */`, `--`, `//`, `<!-- -->`): `SELECT`, `UPDATE`, `CREATE TABLE` (all in capitals or all in small letters), `{"name": ...`, `<?xml`, `<div>`,
`function (...) {`, `.card {`. Name the language when that line does not show it, such as the part of a statement
`WHERE ...`. `{text}` keeps a string plain. To the compiler it is a comment like any other, so the source builds in Delphi too.

## An id in a SQL statement

Ctrl+Shift+G in an interface gives it a GUID; in a SQL statement it gives the statement an id. The statement can be in a
string of a Pascal unit (on one line or several) or in a `.sql` file, and the caret anywhere in it. Edit > Code Assist >
Insert SQL ID does the same.

```sql
SELECT /* sql-id: 7w6yg2hj3s8bq */ id, name
  FROM customers
```

What a server's monitor or log shows of a slow statement then has the id, and a search for it in the project (Find in
Files) comes to the place in the source. The id has the form of Oracle's `SQL_ID`, 13 characters of `0-9` and `a-z` without
`e`, `i`, `l` and `o`, but it is random: it is not the one Oracle computes from the statement's text. The comment goes after
the statement's first word, and after an optimizer hint (`/*+ ... */`) when there is one. In a statement that has an id
already, the id is replaced by a new one.

### Who sent the statement

The id says where in the source a statement is; `TDatabase.ClientName` says who sent it. Give it the user after the
login of the program (`Database.ClientName := 'emp-1024'`). Empty, a connection goes by the program: `erp/1.2.0@PC-07`.

| Server | Where it shows | Changed while open |
|---|---|---|
| PostgreSQL | `pg_stat_activity.application_name`, the log (`%a`) | at once |
| Oracle | `V$SESSION.CLIENT_IDENTIFIER`; the program in `MODULE` | at once |
| SQL Server | `sys.dm_exec_sessions.program_name` | at the next opening |
| MySQL | `performance_schema.session_connect_attrs`, `program_name` | at the next opening |

Where the statement and the sender show together (PostgreSQL):

```sql
SELECT application_name, client_addr, query
  FROM pg_stat_activity
 WHERE query LIKE '%sql-id: 7w6yg2hj3s8bq%'
```

- A connection given back to the pool loses the name. On SQL Server and MySQL each name has a pool of its own: leave
  `ClientName` empty in a server program whose users share connections. A `TDBPool` there takes `application_name=...` in
  its address instead.
- PostgreSQL keeps 63 bytes and shows letters outside ASCII as `\xed\x99\x8d`: an employee number is better than a name.
- The client writes the name itself, so it is for finding a sender, not for permissions. It may stay in the server's log.

## The IDE for an AI agent

`lumi mcp` is an MCP server on the running IDE (`claude mcp add lumi -- lumi mcp`). Besides the single commands it has tools
that give a whole answer; `lumi ide call verify.run` and the others reach them from a terminal too.

| Tool | What it does |
|---|---|
| `verify.run` | Saves, then checks the forms and their layout (`lumi form layout`), builds with the code inspections and runs the tests that the change reaches (`tests`: `related`, `all`, `none`). Each problem has its file, line, source line and `howToFix` |
| `run.capture` | Runs the program under the debugger for some `seconds`: each exception with its stack and the variables there, the log, the exit code, the leaks. `keep: true` leaves it open for `app.*` |
| `app.windows`, `app.controls`, `app.capture` | The windows of the program this IDE started, a window's controls, its picture |
| `app.click`, `app.type` | Presses a control, gives it a text - by its name in the form file, its caption or its `ref`. The mouse and the keyboard are not used |
| `api.lookup` | A type (`TButton`), a member (`TButton.OnClick`) or a routine (`Format`): declarations, comments, what is inherited, places that use it |
| `api.search` | The declarations that match some words, when the name is not known |

`app.*` works on programs this IDE started, on no other. One that uses no UI Automation shows its window only.

## Unattended builds

`lumi ci run [folder]` builds a commit of the Git repository the folder is in: every project in the folder and below is
built, each test project (`LumiTests`) run, and installers and server releases made. The commit is cloned into a folder
of its own: what is not committed is neither built nor touched. A step that fails does not stop the others. Exit code 1
when one failed.

| Option | |
|---|---|
| `--commit=name` | a commit, tag or branch; left out: the one checked out |
| `--fetch` | `git fetch` first; the commit is then what the server has of the branch. Nothing is checked out |
| `--only-new` | nothing is done when the commit has a run that went well |
| `--out=folder` | where the runs go; left out: `out\ci` in the folder |
| `--keep=n` | runs kept, the oldest are deleted; left out: 20, 0: all |
| `--timeout=n` | a step that says nothing for so many minutes is stopped; left out: 30 |
| `--sign` | package the projects with a `"sign"` section too; the certificate has to work with nobody there |

A run is a folder `<date>-<time>-<commit>` (UTC): `result.json` (the commit, each step with its first error, the
artifacts), `logs\`, and `artifacts\` with the installers, the releases and the tests' results (JUnit).
`LUMI0093`: the run could not begin; `LUMI0094`: a step failed; `LUMI0096`: the clone or an old run could not be
deleted, because a program still has a file of it open. The next run deletes it, and what a run that was cut off left.

Every night at two, what was pushed since:

```text
schtasks /create /tn "Nightly build" /sc daily /st 02:00 /tr "C:\lumi\bin\lumi.exe ci run D:\build\orders --fetch --only-new --out=D:\build\runs"
```

- **It runs what is in the repository** (build events, tests). Use an account that is no administrator, and only a
  repository whose authors you trust.
- Git asks nobody for a password: the account needs its own access to the repository. Submodules are not supported.
- A task that runs with nobody logged on has no desktop: a test that shows windows may fail there.

## Form test scripts and modal dialogs

Only LumiTests projects accept `testScripts` in `.lumiproj`. Entries can be files, folders or patterns
such as `"testScripts": ["*.test.js"]`. Include the form units' folders in `paths`. Run `lumi tests .`
from the test project folder. Script-only changes require no rebuild. Each test gets a fresh form and
script variables. Use `Eventually` for delayed results. An empty declaration such as `test('save')`
is ignored, and async tests are unsupported.

In **Run > Tests > Test Scripts**, press **F9** for the current file or **Ctrl+Alt+F10** for the test
at the cursor. For automation, use `test.scripts` to list scripts and forms, `test.addScript` to create
and register a script, and `test.formParts` to inspect the saved form's components. Each script test
in the `tests` array returned by `test.run` identifies its file in `script`.

Register `Modal.Answer` or `Modal.AnswerFile` before opening a dialog. Pascal tests use `Testing.Modal`.
An unexpected window, an unused answer in a `[Tests]` fixture or a window still open five seconds after
its answer fails the test. Direct calls to Windows dialogs such as `MessageBoxW` bypass the handler.
See [form test examples and diagnostics](unit-testing.md).

## A project

```text
samples/database/customers/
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
(`LUMI0050`). Web addresses and code are not checked. A text of the user's manual may
link to a page `lumi manual` makes beside it (`shortcuts.md`, a form's page).

## The user's manual

`lumi manual <project>` makes the application's manual from its form files: a page
for each form with its controls, menus, list columns and shortcuts, a page of all
shortcuts and an index - as HTML in the program's folder, `data\manual\<language>\`
(open `index.html`; `_forms.json` gives each form's page), and as Markdown in
`out\manual\<language>\`. The forms give the
names; what a control does is written by a person or an AI in `docs\manual\<language>\`:

````markdown
# `TCustomerForm`

The text below the page's title.

## `SaveButton`

What the button does: the control's row in the table shows it.

## `ThemeButton` Display mode

A name after the key is shown instead of the form's.

## Adding a customer

A heading without a key is a section of its own, at the end of the page.
````

A key is the component's name; `Address.CityEdit` in a frame, `Grid.phone` a column,
a menu item or a tool button by its `Name`, its field, its handler or `"its caption"`.
An item with an `Action` has the action's text. A form that extends another, and a
frame, take the texts of the form or frame they come from when they have none of
their own. A file whose first heading is not a form's is a page of its own
(`10-getting-started.md`), listed first in the index. Use `###` and below inside a text.

Making the manual never writes these files: a control renamed or deleted leaves its
text where it is and is reported. Only `set`, `rename` and `page` write, and only the
sections they are given.

```text
lumi manual facts  <project> [--missing] [--form=TForm]   the forms' items as JSON: key, kind, name, handler and its line,
                                                          the state of each text (missing, ok, stale, draft)
lumi manual check  <project>                              what is wrong with the texts; writes nothing
lumi manual set    <project> --lang=ko [--file=texts.json] write texts (standard input without --file):
                                                          [{"key":"TForm.Button","text":"...","label":"...","base":"...","source":"ai"}]
lumi manual accept <project> <TForm.Key ...>              the text is right for its target as it is now; a draft is reviewed
lumi manual rename <project> <TForm.Old> <TForm.New>      move a text to its target's new name (TOld TNew: a form's class)
lumi manual page   <project> <TForm>                      add an empty section for each item without a text
```

`set` writes over a text only with `base`, the hash it had when it was read (`text` in
the answer of an earlier `set`, or of a `conflict`, which also carries the text there
now as `current`). A text whose `source` is `ai` (the default) stays a draft until
`accept`. `docs\manual\manual.lock.json` records what each target was when its text
was written, which is how a changed one is found: keep it in the repository.

`.lumiproj` may say `"manual": {"languages": ["ko", "en"], "exclude": ["TProgressWindow"],
"order": ["TMainWindow"], "requireText": false, "screenshots": true}`; `"title"` is the index page's title.
Without `languages`, the folders of `docs\manual` are the languages. The words the
generator adds are Korean and English; `docs\manual\<language>\words.json`
(`{"item": "...", "button": "..."}`) gives another language's.

Each form's page has a picture of it, drawn from the form file as it is designed,
without building or running the program: in the light scheme, with the project's
`app.css` and the style sheet of the form's name (`CustomerForm.css`). It shows no
data, no `Text` or `Lines`, nothing the code makes or changes, not Windows' own title
bar nor the program's icon on the form's, and of tabs the one in front. A control whose class no design package has (the
project's own components), a browser view and a terminal are left out, which
`LUMI0066` says; so it does when the form cannot be drawn at all - the session is
locked, the display is off - and the page is made without a picture. `--no-shots` or
`"screenshots": false` draws none. A picture of your own,
`docs\manual\images\TCustomerForm.png`, is shown instead and is never written over.
What it shows leaves with the manual: look at it before adding it, a customer's name on
a screenshot is a customer's name in the manual.

Captions, hints, choice lists, names, shortcuts and field descriptions leave the form
file; a control's `Text` and `Lines`, a data set's `Rows`, addresses, passwords and SQL
never do. What the code creates or changes while the program runs is not known to the
manual: write it in a section of its own.

A build checks the texts of a project that has `docs\manual` (the table above).
`lumi manual` and `check` also hint at the items without a text (`LUMI0062`) and the
controls whose name is not known (`LUMI0063`).

In `data\manual`, `_files.json` lists what was made: only that is written over or
deleted, another file there stays. `lumi package` makes the manual of a project that
has `docs\manual` or a `"manual"` setting and puts `data\manual` into the package.

In the IDE, **Project > Manual** makes the manual and opens it, checks the texts, and
opens the text file of the form in front. A component renamed in the designer takes
its text with it. The open API has the same as `manual.*` commands.

## Building blocks

| Package | Units | |
|---|---|---|
| `rtlwin.fpl` | `System`, the types shared with the Windows API, `Win32.*` (generated by `tools\win32gen` from Microsoft's Win32 metadata), `Winapi.Windows` and the other `Winapi.*` that need no rtl unit | the system's part, below rtl; another system has its own package. The bindings are declarations only: a module imports from Windows just the functions it calls |
| `rtl.fpl` | SysUtils, Classes, Variants, Generics, Rtti, IOUtils, `System.Json`, `System.Xml`, `System.Lang`, ... | one RTL for every module, the same source on every system: its units do not use the Windows API beyond the ones still listed in `source\rtl\rtl-os-users.txt` (`LUMI0022`) |
| `rtlwinx.fpl` | `System.Win.Registry`, `System.Win.RegistryExt`, `System.Win.ComObj`, `System.Win.StdVCL`, `Winapi.ActiveX`, `Winapi.ShlObj`, `System.Win.WinRT`, `System.Services`, `System.NetConnections`, `System.EventLog`, `System.FolderMonitor`, `System.ScheduledTasks`, `System.NetworkMonitor`, `System.DeviceMonitor`, `System.ProcessMonitor`, `System.PerfCounters`, `System.Wmi`, `System.SecurityStatus`, `System.Firewall`, `System.Startup`, `System.WindowsUpdates`, `System.Wifi`, `System.Shares`, `System.Bluetooth` | the Windows-only units over rtl's classes; `vcl` requires it |
| `ui.fpl` | `Vcl.Base.Graphics` (`TCanvas`, colors), `Vcl.Base.Controls` (`TControl`, `TWinControl`), `Vcl.Base.Forms` (`TForm`, `TApplication`, `Application`), `Vcl.Base.StdCtrls` (`TLabel`, `TButton`, `TEdit`), `Vcl.Grid` (`TGrid`), `Vcl.FormFile` | windowless controls, one HWND per form, Direct2D + DirectWrite |
| `dbrest.fpl` | `Data.Rest.Connection` (`TRestConnection`), `Data.Rest.DataSet` (`TRestDataSet`) | a data set over REST: open (async), edit, track changes, save the changed rows |
| `dclvcl.fpl` (design time) | `Vcl.Reg` | registers the components for the IDE's palette: Standard (TLabel, TButton, TEdit), Data (TGrid, TDBGrid) |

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
