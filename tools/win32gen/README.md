# win32gen

Pascal bindings for the Windows API, generated from Microsoft's Win32
metadata (`Microsoft.Windows.SDK.Win32Metadata`, the source the Rust `windows`
crate and C#/Win32 are generated from). Output: `src/win32`, one unit per
metadata namespace (`Windows.Win32.UI.HiDpi` -> `Win32.UI.HiDpi`), plus
`win32.dpk` and the unit order `units.txt`; `win32-docs.txt` maps each name
to its Microsoft documentation page (the metadata's `DocumentationAttribute`), for
the IDE's F1. Never edit the output; change
`win32gen.json` and run the generator.

```text
dotnet run -c Release --project tools\win32gen      regenerate src\win32
bin\lumi lib                                         rebuild the platform library (win32.fpl)
tests\win32\sizecheck.ps1                           every structure's size against MSVC + SDK headers
```

The metadata version is pinned in `win32gen.csproj` (`Win32MetadataVersion`);
NuGet fetches it on the first run.

## What gets generated

`win32gen.json` names namespaces (everything in them, Unicode functions only)
or single symbols. Everything they reference comes along. Interfaces outside
the named namespaces are emitted as stubs (GUID, no methods); name the
namespace to get the methods.

## Mapping

| Metadata | Pascal |
|---|---|
| names | as in the SDK (`HWND`, `RECT`, `D2D1_COLOR_F`, `WM_PAINT`), pointers `P<name>` |
| handles (`HWND`, `HDC`, ...) | `NativeUInt`, the same type as FPC's `THandle` |
| `BOOL`, `WPARAM`, `LPARAM`, `LRESULT`, `PWSTR` | aliases of `LongBool`, `NativeUInt`, `NativeInt`, `NativeInt`, `PWideChar` |
| `RECT`, `POINT`, `SIZE` | `Types.TRect`, `TPoint`, `TSize` |
| `HINSTANCE` | `HMODULE` (the name would hide `System.HInstance`) |
| enums | integer alias + typed constants (`SW_SHOW = SHOW_WINDOW_CMD(5)`) |
| single, non-optional pointer parameters | `constref` (in), `out` (out), `var` (in/out) |
| arrays, optional pointers | pointers (`nil` allowed) |
| `[out] void**` (`riid`/`ppv`) | untyped `out` |
| `const GUID*` | `constref TGUID`: pass an interface name (`ID2D1Factory`) |
| COM method returning a structure | leading `out` parameter (MSVC member-function ABI) |
| interface methods | `overload` (a derived interface never hides a base method) |
| COM methods Delphi declares its own way (`IDataObject`, `IDropSource`, the enumerators `IEnum...`, `IPropertyBag`) | Delphi's parameter forms (`Longint`, its `out` / `var`, an untyped buffer): `ComDelphiParams` in `Program.cs`, so a class written for Delphi implements the interface |
| unions | variant records |
| `DECLSPEC_ALIGN` | not in the metadata: `align` in `win32gen.json` (e.g. `SLIST_ENTRY`) |
| interfaces inside a union (`VARIANT`, `PROPVARIANT`) | `Pointer` (FPC allows no reference-counted field in a variant record; Delphi's `TVarData` does the same) |
| a member that is a packed record (`#pragma pack(2)` union) | the holding record gets the same packing when no other member needs more |
| architecture-specific types (`CONTEXT`, `APPBARDATA`) | the x64 definition |
| variable-length arrays (`ANYSIZE_ARRAY`) | one element, marked `{ variable length }` |

Name clashes: Pascal is case-insensitive. A type named like a constant or
function of its unit, or like an RTL name (`INPUT` vs `Input`), gets a `_`
suffix (`INPUT_`); parameters named like a type get an `a` prefix
(`aHWnd: HWND`). In your own code, avoid variables named after Windows types
(`Msg: MSG` does not compile) and qualify a type a method name hides
(`Win32.UI.WindowsAndMessaging.WNDPROC` inside a class with `WndProc`).

A constant or enum named like a function of its namespace gets the `_` suffix
instead, so the function keeps its name (`STRETCHBLT_` next to `StretchBlt`,
`VARCMP_` next to `VarCmp`).

The same holds across namespaces, and for a W function's name without its W
(what `Win32.Delphi` declares): a constant or a type named like such a function
gets the `_` suffix (`EXTTEXTOUT_`, the GDI escape number, next to `ExtTextOut`;
`MOUSE_EVENT_` next to `mouse_event`; the type `URLIS_` next to `UrlIs`), so a unit
that uses both - `Winapi.Windows` passes them all on - calls the function.
`Win32.Delphi` has Delphi's spelling of those constants (`_EXTTEXTOUT`,
`_ENDDOC`, `_MOUSE_EVENT`).

`ansiNamespaces` lists the namespaces whose W functions bring their A function
with them (`DeleteFileA` beside `DeleteFileW`), as Delphi's `Winapi.Windows`,
`Winapi.ShellAPI` and `Winapi.CommDlg` declare them; elsewhere name the A function in `include`. An A function gets the
same Delphi forms as its W one (`GetTextExtentPoint32A` with `out TSize` and with
`PSize`). The name without a letter is the W function always.

`delphiParamTypes` in `win32gen.json` adds forms of a function with parameters
of another type, where Delphi's `Winapi.Windows` declares them beside the SDK's
(`EnumFonts` with a pointer for its data: `EnumFonts(DC, nil, @Proc, Pointer(Self))`);
a type with `const` or `var` before it is taken by reference (`ExtTextOut` and
`InvalidateRect` with the rectangle itself, where the SDK has a pointer that may be
`nil`; that form stays). What is listed for a W function holds for its A one.

`delphiTags` lists the C structure tags Delphi's units declare beside the
structure's name (`tagENHMETARECORD`, `_OVERLAPPED`). Only tags Delphi has are listed, by
its unit; `tag=STRUCTURE` names the structure when the tag does not.

`inlineBase` names the structures C++ derives from another one: the base's
fields are written in their place, as Delphi's records and C have them
(`Format.cbSize`, not `Format.Base.cbSize`), with the padding MSVC puts behind
the base (`CHARFORMAT2W`). A base derived in its turn is listed too (`BIND_OPTS3`,
`BIND_OPTS2`). The size check does not see a missing padding that the end of the
structure makes up for (`DWRITE_COLOR_GLYPH_RUN1`): compare `offsetof` as well.

## Libraries that not every Windows has

An import that Windows cannot resolve keeps the whole program (or package) from
starting: 0xC0000135 for a missing DLL, 0xC0000139 for a missing function.
`windowsLibraries` in `win32gen.json` says which DLLs every Windows from
`oldestBuild` on has, Windows Server and Server Core too, with the Microsoft
documents that say so. The functions of the others (`notAlways`, with why), and
those the metadata gives to a later build, are declared `delayed`: the DLL is
loaded at the first call, and a call without it raises `EExternalException`,
"Cannot load wscapi.dll for its function ...". A part of the platform that uses
them asks `TDllLoader.HasSystemLibrary` first and answers that this Windows does
not have it. A DLL in neither list stops the generator: look it up and list it.

The same lists are written to `tools\common\WindowsLibraries.inc`, by which
`lumi package` checks what a program imports.

## Namespaces that refer to each other

Some namespaces' types refer to each other (`UI.WindowsAndMessaging`,
`UI.Shell`, `Vcl.Base.Controls`, `System.Com`, `System.Ole`, ...), which Pascal units
cannot do. Their type declarations go to one shared unit, `Win32.Core.Shell`;
each namespace unit keeps its constants and functions and re-exports its types
as aliases of the shared ones (`MSG = Win32.Core.Shell.MSG`). Code keeps using
the namespace units; the shared unit is an implementation detail. The report
lists which namespaces share it.

C macros (`FAILED`, `LOWORD`, `MAKELPARAM`, `GET_X_LPARAM`, ...) are not in the
metadata: they are hand-written in `Win32.Macros.pas` and shipped with the
generated units.

## Checks

- `tests\win32\sizecheck.ps1` compiles `SizeOf` of every generated structure (1616 compared;
  four differ by C's own rules and are listed in the script)
  with MoonCompiler and `sizeof` with MSVC against the Windows SDK headers and
  compares them (part of `tests\run_tests.py`; skipped without MSVC).
- The generator report (`src\win32\win32gen.report.txt`) lists renamed
  types, skipped duplicates and constants that cannot be expressed.
