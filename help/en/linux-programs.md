# Building programs for Linux

Console programs, server programs, services, libraries and packages can be built for Linux (x86-64) on Windows. An application with a screen is built for Windows only.

## Choosing the target

In the IDE, click the project at the right end of the status bar (`Project1 · Debug · Win64`) and choose `Linux 64-bit`, or double-click it under Target Platforms in the project manager. The choice is kept in the project file. A project with a screen, such as a VCL application, does not offer `Linux 64-bit`.

```json
{ "main": "OrderServer.fpr", "target": "linux64" }
```

`target` is `win64` or `linux64`; without it the project is for Windows. Inside a configuration it is for that configuration. On the command line `--target` goes before the project file.

```text
lumi build OrderServer --target=linux64
```

## The platform's library

An installed lumiStudio has the library for Linux; there is nothing to do. It is built only by those who build lumi from its repository:

```text
lumi lib --target=linux64
```

It has the packages `rtl`, `dbrtl`, `dbsql`, `compress`, `net`, `nettls`, `nethttp`, `netserver`, `dbrest`, `dataexport`, `dataexcel`, `sheet`, `report`, `reportdata`, `ai`, `testing` and those they use.

## What is built

Linux builds go to `out\<configuration>\linux64`. Debug uses `out\debug\linux64` and Release uses `out\release\linux64`. A project without configurations uses the Debug path. If the project sets `outputDir`, the executable and libraries go into its `linux64` subfolder.

| Project | Windows | Linux |
|---|---|---|
| Program | `Shop.exe` | `Shop` |
| Library | `Adder.dll` | `libAdder.so` |
| Package | `core.fpl` | `libcore.so` |

With `"runtimePackages": true`, the required platform packages (`.so`) are placed beside the executable. Copy the executable, libraries and data files from the Linux build folder into one directory. Exclude the intermediate folders `dcu` and `dcu-debug`. Files copied from Windows may lack execute permission.

```sh
chmod +x Shop
./Shop
```

A distribution with glibc 2.34 or later is needed (Rocky Linux 9, Ubuntu 22.04 and later).

`lumi tests` is for Windows only. `lumi package` makes packages of service projects for Linux, not of other programs.

## Running and debugging

A program for Linux is run and debugged in WSL on this PC. Without WSL, install a distribution in a terminal.

```text
wsl --install
```

In the IDE the menus and shortcuts are those for Windows programs: breakpoints, steps, the call stack, local variables, watches and the profiler. A service project runs in `lumiserver` for Linux.

The program runs in the `Run` panel at the bottom of the IDE: its output is there, you type its input there, and Ctrl+C ends it. The output stays after the program has ended, with its exit code on the tab. A console program for Windows runs in the same panel.

On the command line it is `lumi run`. The arguments after `--` go to the program.

```text
lumi run OrderServer --target=linux64 -- --port 8080
```

With several distributions, WSL's default one is used. Choose another on the `Compiling and Running` page of `Tools > Options`, or name it in the environment variable `LUMI_WSL`.

- The program gets the environment variables of the project options and of the IDE options. To pass another variable of Windows with `lumi run`, name it in WSL's variable `WSLENV` (`set WSLENV=ORDER_SECRET`).
- `Attach to Process`, the program log, the memory leak report, the diagnostic tools and heap snapshots are for Windows programs only.
- While a program you started in a terminal still runs, WSL may run its old contents even after a new build. End it first.

## Databases

Beside a program that uses `dbsql` are the drivers for SQLite and PostgreSQL too (`liblumisqlite.so`, `liblumipgsql.so`). To connect to PostgreSQL, install the distribution's package `libpq` on Linux (`libpq5` on Ubuntu). Other databases cannot be used on Linux yet.

## Reports and Excel

The report engine (`Reporting.Engine`) writes PDF, Excel and Hangul files. With the same fonts, a PDF breaks its lines and pages as one made on Windows does.

Fonts are read from their files: in `fonts` beside the program, `~/.local/share/fonts`, `~/.fonts`, `/usr/local/share/fonts` and `/usr/share/fonts`. A server does not have Malgun Gothic, so install a TrueType font with Hangul; on Ubuntu it is the package `fonts-nanum`. The distributions' Noto Sans CJK has a format (CFF) that cannot go into the PDF and is not used. `TReportFonts.Substituted` has the names of the fonts that were replaced.

- A report's script and barcodes (`reportscript`, `reportbarcode`) are not there on Linux.
- Pictures are read from PNG, JPEG, GIF, BMP and SVG. A WebP or a TIFF leaves a warning in its place.
- A PDF with a password and the signature need OpenSSL 3 (`libcrypto.so.3`).
- The column widths of a workbook are Excel's for the fonts that are used most (Malgun Gothic, Gulim, Calibri), installed or not.

## Service projects

A service of lumiServer can be built on Windows and put on Linux as well. Add the server to the library for Linux once.

```text
lumi lib add <the folder of lumiServer> --target=linux64
```

Then make the package in the folder of the service project.

```text
lumi package --target=linux64
```

`out\linux64\Orders-1.0.0-linux64.tar.gz` has the server, the service, the packages and drivers they need, and the configuration. It keeps the right to be executed, so no `chmod` is needed. Unpack it on Linux and start the server.

```sh
mkdir -p /opt/lumi
tar -C /opt/lumi -xzf Orders-1.0.0-linux64.tar.gz
/opt/lumi/releases/1.0.0/lumiserver supervise /opt/lumi/config/server.json --installation /opt/lumi
```

For a new version, raise `versionInfo.version` of the project, and unpack its archive without the configuration and `current.txt`. After `release use` the server finishes the requests under way and changes to the new version.

```sh
tar -C /opt/lumi -xzf Orders-1.1.0-linux64.tar.gz --exclude=config --exclude=current.txt
/opt/lumi/releases/1.0.0/lumiserverctl release use 1.1.0 --config /opt/lumi/config/server.json
```

`templates/systemd/README.md` of lumiServer tells how to run it under systemd. The service's routes are checked, and compared with `openapi.json`, when it is built for Windows.

## Sources for both systems

Code that uses the Windows API is set apart with conditional compilation.

```pascal
uses
  System.SysUtils{$IFDEF MSWINDOWS}, Winapi.Windows{$ENDIF};

function ConfigFolder: string;
begin
  {$IFDEF LINUX}
  Result := '/etc/shop/';
  {$ELSE}
  Result := ExtractFilePath(ParamStr(0));
  {$ENDIF}
end;
```

The `contains` of a package's source (`.fpk`) can have the same conditions. Its `requires` names `rtlwin` on both systems; a build for Linux reads it as `rtllinux`.

## Errors

| Code | Meaning |
|---|---|
| `LUMI0084` | The server is not in the library for Linux: add it with `lumi lib add <the folder of lumiServer> --target=linux64`. |
| `LUMI0101` | The toolchain has no units or linker for Linux. |
| `LUMI0102` | It cannot be built for Linux: an application with a screen, or a unit that uses the Windows API (the message names it). |
| `LUMI0002` `link: undefined reference to ...` | The linker did not find an external function. |
