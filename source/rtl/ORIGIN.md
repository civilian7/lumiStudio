# The RTL's sources and where they came from

The units of `sys`, `common`, `win` and `data` are the platform's RTL above System: SysUtils, Classes, the
generic collections, IOUtils, Data.DB, the Winapi.* units and the rest. lumi lib builds them into the rtl, rtlwin and
dbrtl packages (`units.txt`: the list, `units-windows.txt`: Windows' own beside it, `paths.txt`: the folders, `rtl.cfg`: the options they are compiled with).
`win32` is the Windows API itself, generated from Microsoft's metadata by `tools\win32gen` (never edited by hand).

Most of them started as copies of Free Pascal's RTL and packages, from MoonCompiler commit
f0ae2c7e64546b2c119a930cfca90da282370296 (FPC's license headers are kept in the files). Since 2026-12-05 they are
the platform's own sources: they no longer follow FPC.

- Laid out as Delphi's RTL: `sys` (System.SysUtils, Types, TypInfo, Variants, Character ...), `common`
  (System.Classes, Math, StrUtils, IOUtils, Generics.*, RegularExpressions ...), `win` (Winapi.* over the `win32`
  bindings, System.Win.*), `data` (Data.DB, FmtBcd; FPC's Data.MemDS gave way to the platform's Data.MemoryDataSet).
- Every unit carries a namespace: Delphi's name where Delphi has the unit (System.IOUtils), `System.Internal.*` for
  the implementation units only the RTL uses (System.Internal.FNVHash, System.Internal.SharedTypes,
  System.Internal.WinRtl ...). Two keep the names the compiler adds by itself: `fpwinmonitor` (every program, the
  TMonitor implementation) and `lnfodwrf` (line information, -gl).
- A unit is one file: the include files one place included were put into it (`tools\unifdef\inline-includes.py`).
  The include files left are templates included several times under other macros (the string helpers for AnsiString,
  WideString and UnicodeString ...), named after the unit that includes them (System.SysUtils.HelperString.inc).
- The conditional branches for other targets were taken out: what the compiler defines for Win64 (x86-64) was
  resolved in the sources (`tools\unifdef`); a condition that depends on a unit's own settings stays.
- Left out: FPC's Windows units (the platform's are Winapi.* over `win32`), its XML, process and RegExpr units (the
  tools have `tools\common\LumiXml` and `LumiRun`; the platform's regular expressions are System.RegularExpressions).

What the toolchain still gives: the compiler, System and the units it adds to every module (objpas, sysinit,
sysdelay, fpintres), fpcres and the native objects some units link (zlib, PCRE2).
