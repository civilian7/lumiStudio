# Build the platform tools (bin\lumi.exe, bin\lumilsp.exe, bin\lumidbg.exe) from source with the
# platform compiler profile, then the platform library (bin\lumi lib):
# lib\win64 (units, package symbols) and redist\win64 (packages).
#
#   .\build-tools.ps1 [-Toolchain <MoonCompiler toolchain dir>] [-SkipLib]
#
# -SkipLib: the command line tools alone (a change in tools\ only)

param(
  [string]$Toolchain = $(if ($env:LUMI_TOOLCHAIN) { $env:LUMI_TOOLCHAIN } else { Join-Path (Split-Path $PSScriptRoot) 'MoonCompiler\toolchain' }),
  [switch]$SkipLib
)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$Bin = Join-Path $Toolchain 'bin\x86_64-win64'
$Units = Join-Path $Toolchain 'units\x86_64-win64'
$Out = Join-Path $Root 'out\tools'
New-Item -ItemType Directory -Force -Path $Out, (Join-Path $Root 'bin') | Out-Null

# The tools run on the platform's RTL, not the toolchain's: before there is a lumi to build it (lumi lib), the
# RTL is built here from the same inputs - System and the native objects from the toolchain (the compiler's
# contract), the units of source\rtl\units.txt and units-windows.txt, the Win32.* bindings and Winapi.* -
# with source\rtl\rtl.cfg,
# into out\tools\rtl. lumi lib builds the same into lib\win64.
$Base = Join-Path $Out 'base'
$Rtl = Join-Path $Out 'rtl'
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Rtl
New-Item -ItemType Directory -Force -Path $Base, $Rtl | Out-Null
foreach ($unit in 'system', 'objpas', 'sysinit', 'sysdelay', 'fpintres') {
  foreach ($file in "$unit.ppu", "$unit.o", "libimp$unit.a") {
    $from = Join-Path $Units "rtl\$file"
    if (Test-Path $from) { Copy-Item $from $Base -Force }
  }
}
Copy-Item (Join-Path $Units 'rtl\moonzlib_*.o'), (Join-Path $Units 'libpcre\libmoonpcre*.a') $Base -Force
$names = @()
$src = Join-Path $Root 'source\rtl'
foreach ($line in Get-Content (Join-Path $src 'units.txt'), (Join-Path $src 'units-windows.txt')) {
  if ($line.Trim() -eq '' -or $line.StartsWith('#')) { continue }
  $names += $line.Trim()
}
$names += Get-Content (Join-Path $Root 'source\rtl\win32\units.txt') | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() }
$names += Get-ChildItem (Join-Path $Root 'source\rtl\win\Winapi.*.pas') | ForEach-Object { $_.BaseName }
$driver = Join-Path $Rtl 'toolsrtl_all.pas'
Set-Content $driver -Encoding UTF8 -Value ("unit toolsrtl_all;`n`ninterface`n`nuses`n  " + ($names -join ",`n  ") +
  ";`n`nimplementation`n`nend.")
# LUMI_TOOLS: no memory leak report in the tools (source\rtl\win\System.Internal.SharedTypes.pas)
$rtlArgs = @('-n', "@$(Join-Path $src 'rtl.cfg')", "-Fu$Base", "-Fo$Base", "-Fl$Base", '-FNWinapi', '-FNSystem.Win',
  '-FNSystem', '-FNData', '-dLUMI_TOOLS', "-FU$Rtl", "-FE$Rtl", '-vq')
foreach ($path in Get-Content (Join-Path $src 'paths.txt') | Where-Object { $_.Trim() }) {
  $rtlArgs += "-Fu$(Join-Path $src $path.Trim())", "-Fi$(Join-Path $src $path.Trim())"
}
$rtlArgs += "-Fu$(Join-Path $Root 'source\rtl\win32')", $driver
$log = & (Join-Path $Bin 'ppcx64.exe') @rtlArgs 2>&1 | ForEach-Object { "$_" }
if ($LASTEXITCODE -ne 0) {
  $log | Select-String 'Error|Fatal' | ForEach-Object { "  $_" }
  throw 'the RTL for the tools did not compile'
}
Write-Host '  [OK] RTL for the tools (out\tools\rtl)'

# the tools' configuration: the toolchain's moon-base.cfg (defines, the pinned memory manager) without its unit
# paths, on that RTL
$toolsCfg = Join-Path $Out 'tools.cfg'
$cfg = @('# build-tools: moon-base.cfg without its unit paths, on the platform''s RTL (out\tools\rtl)')
# without MoonBot's server memory manager profile either (lumi lib leaves it out of base.cfg: IsServerMemoryProfile)
$serverMm = '-dFPCMM_BOOSTER', '-dFPCMM_MOONSHARD', '-dMOONBOT_MM_PROFILE_REQUIRED'
$cfg += Get-Content (Join-Path $Bin 'moon-base.cfg') | Where-Object { -not $_.Trim().StartsWith('-Fu') -and $_.Trim() -notin $serverMm }
# the platform's memory manager profile instead (lumi.pas PlatformMemoryProfile: the same list)
$cfg += '-dFPCMM_MS_ARENAS', '-dFPCMM_MS_TABLE', '-dFPCMM_MS_PERTHREAD'
$cfg += "-Fu$Base", "-Fo$Base", "-Fl$Base", "-Fu$Rtl"
Set-Content $toolsCfg -Encoding ASCII -Value $cfg

# lumires, the resource compiler (the platform's own, tools\lumires: UTF-8 scripts, no ANSI '?'), then the tools' icon
# (MAINICON, the IDE's): tools\common\lumitool.rc made a .res beside each tool's source (the compiler finds a {$R} file
# only by its source; *.res is ignored by git). lumires is built twice: the second time with its own icon.
function Build-Tool([string]$src, [string[]]$extra) {
  $log = & (Join-Path $Bin 'ppcx64.exe') -n "@$toolsCfg" "@$(Join-Path $Root 'platform.cfg')" `
    -B "-FU$Out" "-FE$(Join-Path $Root 'bin')" "-Fu$(Join-Path $Root 'tools\common')" "-Fu$(Join-Path $Root 'tools\common\migrate')" `
    "-Fu$(Join-Path $Root 'source\net')" "-Fu$(Join-Path $Root 'source\system')" @extra $src 2>&1 | ForEach-Object { "$_" }
  if ($LASTEXITCODE -ne 0) {
    $log | Select-String 'Error|Fatal' | ForEach-Object { "  $_" }
    throw "$src did not compile"
  }
}
$lumires = Join-Path $Root 'bin\lumires.exe'
Build-Tool (Join-Path $Root 'tools\lumires\lumires.pas') @()
foreach ($tool in 'lumires', 'lumi', 'lumilsp', 'lumidbg', 'lumidesign') {
  $toolRes = Join-Path $Root "tools\$tool\$tool.res"
  & $lumires (Join-Path $Root 'tools\common\lumitool.rc') -o $toolRes
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path $toolRes)) { throw "$tool.res was not made" }
}
Build-Tool (Join-Path $Root 'tools\lumires\lumires.pas') @('-dLUMIRES_ICON')
Write-Host '  [OK] bin\lumires.exe'

# lumi's own Setup (source\setup): the program every installer starts with, and the uninstaller; without symbols, as it is
# copied into each. A product's own Setup: tools\installer\build-installer.ps1
$setupSource = Join-Path $Root 'source\setup'
& $lumires (Join-Path $setupSource 'lumisetup.rc') -o (Join-Path $setupSource 'lumisetup.res')
if ($LASTEXITCODE -ne 0) { throw 'lumisetup.res was not made' }
$setupUnits = Join-Path $Out 'setup'
New-Item -ItemType Directory -Force -Path $setupUnits | Out-Null
Build-Tool (Join-Path $setupSource 'lumisetup.pas') @('-Xs', '-XX', '-CX', '-O2', "-FU$setupUnits", "-Fu$setupSource")
Write-Host '  [OK] bin\lumisetup.exe'

foreach ($tool in 'lumi', 'lumilsp', 'lumidbg') {
  $src = Join-Path $Root "tools\$tool\$tool.pas"
  $log = & (Join-Path $Bin 'ppcx64.exe') -n "@$toolsCfg" "@$(Join-Path $Root 'platform.cfg')" `
    -B "-FU$Out" "-FE$(Join-Path $Root 'bin')" "-Fu$(Join-Path $Root 'tools\common')" "-Fu$(Join-Path $Root 'tools\common\migrate')" `
    "-Fu$(Join-Path $Root 'source\net')" "-Fu$(Join-Path $Root 'source\system')" `
    "-Fu$(Join-Path $Root 'source\ide\insight')" "-Fu$setupSource" "-Fu$(Join-Path $Root 'tools\lumidbg')" $src 2>&1 | ForEach-Object { "$_" }
  if ($LASTEXITCODE -ne 0) {
    $log | Select-String 'Error|Fatal' | ForEach-Object { "  $_" }
    throw "$tool did not compile"
  }
  Write-Host "  [OK] bin\$tool.exe"
}

# without the symbol table and .debug_frame, which nothing reads: a copy does it, a running lumi.exe can not replace itself
$slimmer = Join-Path $Out 'slimmer.exe'
Copy-Item (Join-Path $Root 'bin\lumi.exe') $slimmer -Force
& $slimmer dbg slim @('lumi', 'lumilsp', 'lumidbg' | ForEach-Object { Join-Path $Root "bin\$_.exe" }) | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'the tools'' debug information was not made smaller' }

if ($SkipLib) { return }

& (Join-Path $Root 'bin\lumi.exe') lib
if ($LASTEXITCODE -ne 0) { throw 'platform library did not build' }

# The design host runs on the platform's packages, like an application, so it
# is built after the library and gets the run-time packages next to it.
$Lib = Join-Path $Root 'lib\win64'
$DesignOut = Join-Path $Out 'lumidesign'
New-Item -ItemType Directory -Force -Path $DesignOut | Out-Null
# on the platform's packages: the platform's compiler configuration (lumi lib's base.cfg: System from the
# toolchain, the RTL above it the platform's own)
$designArgs = @('-n', "@$(Join-Path $Lib 'base.cfg')", "@$(Join-Path $Root 'platform.cfg')",
  "@$(Join-Path $Lib 'packages.cfg')", "-Fi$(Join-Path $Root 'source')", "-Fu$Lib",
  '-FPrtlwin', '-FPrtl', '-FPrtlwinx', '-FPdbrtl', '-FPnetbase', '-FPtlsbase', '-FPhttpbase', '-FPhttptls', '-FPhttpserver', '-FPnet', '-FPnettls', '-FPnethttp', '-FPnetserver', '-FPnetapiclient', '-FPvcl', '-FPvclctrls', '-FPvclx', '-FPvclgrid', '-FPvcldb', '-FPdbsql', '-FPdesignide', "-FU$DesignOut", "-FE$(Join-Path $Root 'bin')",
  "-Fu$(Join-Path $Root 'tools\lumidesign')", "-Fu$(Join-Path $Root 'tools\common')", "-Fu$(Join-Path $Root 'source\ide\insight')", (Join-Path $Root 'tools\lumidesign\lumidesign.pas'))
$log = & (Join-Path $Bin 'ppcx64.exe') @designArgs 2>&1 | ForEach-Object { "$_" }
if ($LASTEXITCODE -ne 0) {
  $log | Select-String 'Error|Fatal' | ForEach-Object { "  $_" }
  throw 'lumidesign did not compile'
}
# the packages it runs on (with their debug information) are in bin already: lumi lib puts them there
Write-Host '  [OK] bin\lumidesign.exe'
