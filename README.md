# lumiStudio

**English** | [한국어](README.ko.md)

lumiStudio is a free, open-source IDE for building Windows applications in Delphi-compatible Object Pascal. Lay out your interface in the form designer and write the event handlers in Pascal. Forms and projects are plain text, so you can edit them with an AI assistant and automate form validation, builds, and tests with the **lumi** CLI.

[lumistudio.dev](https://lumistudio.dev) · Version 0.6.0 · Windows 10 or later, x64 · [MIT license](LICENSE)

[Install](#install) · [Getting started](#getting-started) · [Documentation](#documentation) · [The story behind lumiStudio](#the-story-behind-lumistudio)

![lumiStudio: the form designer](docs/images/lumistudio-designer.png)

![lumiStudio: the code editor](docs/images/lumistudio-code.png)

## The story behind lumiStudio

### Delphi gave me a good life

It’s been more than 31 years since I first tried the Delphi 1.0 beta. I can still remember how astonished I was that day.

I learned Turbo Pascal in school. By the time I came across Delphi, I’d spent years with Turbo Pascal and Turbo C, so I knew my way around Borland’s tools. The language that actually paid my bills back then, though, was Clipper.

Then one day I tried Delphi. I dropped a button on a form and double-clicked it. The editor opened right where I needed to write the code. I typed what I wanted the button to do and ran the program.

A few clicks of the mouse and there it was, my own Windows application running in front of me. And the code I’d just written was the same Pascal I’d learned in school.

From then on, I studied Delphi in earnest. I read every bit of Delphi source code I could get my hands on. I was always curious to see how someone else had tackled a problem I’d worked on.

Years ago, I sometimes got hold of commercial source code without permission and read it. I’m still sorry I did that. I wanted to see what really good code looked like and learn from it.

Over the years, I made a bit of a name for myself among Delphi developers in Korea. I still help run a Delphi community, though these days my role is mostly in name only.

Writing Delphi programs paid the bills as I got married and raised a family. Looking back, Delphi gave me a very good life.

### All I wanted to do was change a report

Some of the business applications I wrote back then are still in use twenty years later.

Over that much time, the work itself changes. Someone needs another field on a form, or the layout of a report they’ve used for years has to change.

Adding a field to a report is easy enough. Open the project in the version of Delphi I used to write it, change a few lines and rebuild.

But sometimes that old version of Delphi won’t even install on the latest version of Windows. Why not just build the project with the latest Delphi? That’s where the trouble starts.

Imagine an old application that uses ten third-party components. I have the source for nine. For the tenth, all I have is a compiled Delphi unit, a `DCU` file. A DCU built with one version of the Delphi compiler cannot be used as is with a different version. I can recompile the nine components I have source for. That tenth one can stop the entire build.

If I can’t get a compatible version from the vendor, I have to replace the component or reinstall a version of Windows that can run the old Delphi. All that for one field on a report.

I’ve also found some of Embarcadero’s policies hard to understand. Even with a paid license, I had to worry about registration limits when I changed PCs or rebuilt my development environment. The price was steep, too. I remember needing a bug fix for a version barely a year old and having little hope of getting a patch for it.

How did keeping my development tools working turn out to be harder than keeping the application running for twenty years?

### I’d love to recommend Delphi

Even so, Delphi is the first thing that comes to mind when someone asks me how to get started in programming. I’d love them to feel the same excitement I felt when I put that first button on a form. But I hesitate to recommend it.

These days you can download most programming languages and development tools for free, learn at your own pace and even sell what you build. Delphi has a free Community Edition, but you have to check who qualifies, whether you can keep using it once you earn money and what happens when the license expires. I’ve always found those terms too restrictive.

I notice the dwindling number of Delphi developers on GitHub, too. There are far fewer public Delphi repositories than there are for other popular languages. I learned so much from reading other people’s code. Where does a beginner go to do that today?

I wanted two things. I wanted to be able to open a program I’d written years ago and change it when I needed to. And I wanted beginners to be able to download both the tools and the source code and learn by tinkering.

**What if I built that tool myself?**

### A second start for the Country Programmer

It was one thing to have the idea. How was I going to build a compiler, a form designer and a debugger on my own? I could imagine [Anders Hejlsberg](https://en.wikipedia.org/wiki/Anders_Hejlsberg), the creator of Turbo Pascal and chief architect of Delphi, doing it. But me?

Once I started writing code with Claude, things that had seemed out of reach began to look possible, one at a time. I decided to start by porting the components I’d written in Delphi and planned to sell. That was the beginning of lumiStudio.

I was lucky to have an excellent compiler and runtime library in [Free Pascal](https://www.freepascal.org). The developers of [Unleashed Pascal](https://github.com/unleashedpascal/compiler) and [MoonCompiler](https://github.com/Moonbot-Tech/MoonCompiler) had added modern syntax and improved Delphi compatibility. I’m grateful to them for giving me a head start.

As I ported the components, I kept wondering what someone would need to do to distribute an application built with them. I went through the [open-source licenses](https://lumistudio.dev/licenses/) one by one, including the LGPL.

Now I’m working on the compiler and building a whole toolchain. It still amazes me that I’m taking on the kind of work a team at Borland would have shared, just me and Claude.

Years ago, I retired at a fairly young age and lived in the mountains of [Gangwon Province](https://en.wikipedia.org/wiki/Gangwon_Province,_South_Korea). That’s when I started calling myself 시골프로그래머, or “the Country Programmer.” I’ve since moved back to the city, but I’ve grown fond of the name and kept it. Come to think of it, even after retiring I kept “programmer” in my name.

These days I open lumiStudio to work on lumiStudio. I get to change the things that used to bother me in Delphi. With AI, I finally get to try the things I’ve wanted to do for years. It feels like a second life as a programmer.

### The icon

The portrait is of the French mathematician [Blaise Pascal](https://en.wikipedia.org/wiki/Blaise_Pascal) (1623–1662). In 1970, [Niklaus Wirth](https://en.wikipedia.org/wiki/Niklaus_Wirth) named his new programming language after Pascal. That’s the Pascal we use in both Delphi and lumiStudio.

My favorite story about Pascal is the one about his father’s tax accounts. In 1642, at the age of nineteen, Pascal built a machine to spare his father some of that arithmetic. The machine, known as the Pascaline, used gears to add and subtract.

When I write business software, I’m usually trying to take a little work off someone’s hands. That’s why I chose Pascal’s portrait for the icon.

### From Delphi to Hanyang

For me, the face of Delphi will always be Venus in the Delphi 1.0 About box. I chose Pascal for the face of lumiStudio, but I wanted its name to pay tribute to Delphi.

In [ancient Greece](https://en.wikipedia.org/wiki/Ancient_Greece), people went to the [temple of Apollo](https://en.wikipedia.org/wiki/Temple_of_Apollo_%28Delphi%29) at [Delphi](https://en.wikipedia.org/wiki/Delphi) to consult the oracle. Ask a database developer about Oracle, though, and chances are they’ll think of the database first.

That was the joke behind Borland’s codename for a tool designed to build database applications. Where do you go to talk to Oracle? Delphi, of course.

<img src="https://lumistudio.dev/img/delphi1.png" alt="Venus in the Delphi 1.0 About box" width="319">

Venus in the Delphi 1.0 About box · [Embarcadero](https://delphi.embarcadero.com/wp-content/uploads/2023/10/Delphi1.png)

<img src="https://lumistudio.dev/img/delphi-temple.jpg" alt="Temple of Apollo at Delphi" width="720">

Temple of Apollo at Delphi · [Patar knight](https://commons.wikimedia.org/wiki/File:Columns_of_the_Temple_of_Apollo_at_Delphi,_Greece.jpeg) · [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/)

People gathered at Delphi to hear the oracle. That got me wondering where news from across [Korea](https://en.wikipedia.org/wiki/Korea) once came together.

I thought of the beacon station on [Namsan](https://en.wikipedia.org/wiki/Namsan) in [Seoul](https://en.wikipedia.org/wiki/Seoul).

In [Joseon](https://en.wikipedia.org/wiki/Joseon) Korea, news from the frontier traveled by smoke during the day and by fire at night. When the keepers of a beacon saw a signal on the neighboring peak, they lit their own. The signal traveled from peak to peak until it reached Namsan, then known as Mongmyeoksan, in the capital of [Hanyang](https://en.wikipedia.org/wiki/History_of_Seoul).

<img src="https://lumistudio.dev/img/mongmyeoksan.jpg" alt="Beacon station on Mongmyeoksan" width="720">

Beacon station on Mongmyeoksan · [Wei-Te Wong](https://commons.wikimedia.org/wiki/File:Wongwt_%E5%8D%97%E5%B1%B1%E7%83%BD%E7%81%AB%E5%8F%B0_%2816941231420%29.jpg) · [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0/)

<img src="https://lumistudio.dev/img/lumi-hanyang.png" alt="Namsan at night on the lumiStudio splash screen" width="720">

Namsan at night on the lumiStudio splash screen

I liked the image of a light carrying a message from one mountain to the next. So I took **lumi** from lumen, the Latin word for light.

And **Studio**? I thought of this part after I’d settled on the name. I like the idea of a workshop where I can do what I did the first day I tried Delphi. Drop a button on a form, write a few lines, run the program and keep tinkering until it feels right.

Perhaps one day the beacon fires of Mongmyeoksan will remind someone of lumiStudio the way Venus reminds me of Delphi.

In the days of Joseon, five beacon routes brought news from across the country to Hanyang. That’s why I chose **Hanyang** as the codename for the first release. It’s also why the lights on the homepage travel along the ridges toward the center.

<img src="https://lumistudio.dev/img/geunjeongjeon.jpg" alt="Geunjeongjeon Hall at Gyeongbokgung Palace in Hanyang" width="720">

Geunjeongjeon Hall at Gyeongbokgung Palace in Hanyang · [kallerna](https://commons.wikimedia.org/wiki/File:Geunjeongjeon_Seoul.jpg) · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) · resized

Today, I hope people who write programs in Pascal will gather here from all over the world.

Thank you for your interest in lumiStudio. Individuals and companies can use every feature for free, with no time limit. I hope you’ll give it a try.

<p align="right">December 28, 2026<br><a href="https://github.com/civilian7"><img src="https://lumistudio.dev/img/youngje-ahn.jpg" width="40" alt="" align="middle"> <strong>Youngje Ahn</strong></a></p>

[Why build lumiStudio in the age of AI?](https://lumistudio.dev/about/ai/) · [Open source licenses](https://lumistudio.dev/licenses/)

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
- One executable that links everything, or a small executable plus run-time packages. The IDE installs with a Setup of its own (made from parts of Inno Setup's source) and checks GitHub Releases for updates.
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
.\bin\lumi.exe run ..\samples\desktop\notepad
python -I tests\run_tests.py      runs the regression suite
```

Run `lumi` without arguments for the list of commands. The reference for the command line, the build layout, packages, styles, the title bar, automation and application services is in [help/platform-reference.md](help/platform-reference.md). The form file syntax is in [help/form-syntax.md](help/form-syntax.md).

## Documentation

- [Platform reference](help/platform-reference.md)
- [What changed in 0.6.0](help/en/release-notes.md)
- [Known issues](help/en/known-issues.md)
- [Open source licenses](docs/open-source-licenses.en.md)
- [Acknowledgements](docs/acknowledgements.en.md)

## License

The platform is released under the [MIT license](LICENSE). The compiler in the installer is MoonCompiler (GPL-2.0 or later; its runtime library LGPL-2.1 with the static linking exception). Third-party components and their licenses are listed in [docs/open-source-licenses.en.md](docs/open-source-licenses.en.md).
