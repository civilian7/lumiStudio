# Building programs for Linux

Console programs, server programs, libraries and packages can be built for Linux (x86-64) on Windows. An application with a screen is built for Windows only.

## Choosing the target

In the IDE, click the platform in the status bar and choose `Linux 64-bit`, or double-click it under Target Platforms in the project manager. The choice is kept in the project file.

```json
{ "main": "OrderServer.fpr", "target": "linux64" }
```

`target` is `win64` or `linux64`; without it the project is for Windows. Inside a configuration it is for that configuration. On the command line `--target` goes before the project file.

```text
lumi build OrderServer --target=linux64
```

## The platform's library

The library for Linux is built once, in a little over a minute, and again only when the platform's sources changed.

```text
lumi lib --target=linux64
```

It has the packages `rtl`, `dbrtl`, `dbsql`, `compress`, `net`, `nettls`, `nethttp`, `netserver`, `dbrest`, `testing` and those they use.

## What is built

The result is in `out\linux64`, or in `linux64` below the project's `outputDir`, apart from what is built for Windows.

| Project | Windows | Linux |
|---|---|---|
| Program | `Shop.exe` | `Shop` |
| Library | `Adder.dll` | `libAdder.so` |
| Package | `core.fpl` | `libcore.so` |

With `"runtimePackages": true` the platform's packages it needs (`.so`) are put beside the program. Copy the files of `out\linux64`, without its `dcu` folder, into one folder. Files copied from Windows may lack the right to be executed.

```sh
chmod +x Shop
./Shop
```

A distribution with glibc 2.34 or later is needed (Rocky Linux 9, Ubuntu 22.04 and later).

The IDE does not run or debug programs for Linux, and `lumi run`, `lumi tests` and `lumi package` are for Windows only.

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
| `LUMI0101` | The toolchain has no units or linker for Linux. |
| `LUMI0102` | It cannot be built for Linux: an application with a screen, a unit that uses the Windows API (the message names it), or a service project. |
| `LUMI0002` `link: undefined reference to ...` | The linker did not find an external function. |
