param(
  [string]$Toolchain = $env:LUMI_TOOLCHAIN,
  [switch]$Check,
  [switch]$Watch
)
$ErrorActionPreference = 'Stop'
if ($Watch -and $Check) { throw 'Choose either -Watch or -Check.' }
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
if (!$Toolchain) { $Toolchain = Join-Path (Split-Path $root) 'MoonCompiler/toolchain' }
$bin = Join-Path $root 'out/reference/tools'
New-Item -ItemType Directory -Path $bin -Force | Out-Null
if (!(Test-Path "$root/out/tools/tools.cfg")) { throw 'Run build-tools.ps1 -SkipLib first.' }
$compiler = Join-Path $Toolchain 'bin/x86_64-win64/ppcx64.exe'
& $compiler -n "@$root/out/tools/tools.cfg" "@$root/platform.cfg" -B "-FU$bin" "-FE$bin" "-Fu$root/source/ide/insight" "-Fu$root/source/system" "-Fu$root/source/net" "-Fu$root/tools/common" "$PSScriptRoot/ExtractReference.pas" 2>&1 |
  ForEach-Object { if ("$_" -match 'Error|Fatal') { Write-Host $_ } }
if ($LASTEXITCODE) { throw 'Reference extractor did not compile.' }
$options = @()
if ($Check) { $options += '--check' }
if ($Watch) { $options += '--watch' }
& python -B "$PSScriptRoot/generate.py" @options
if ($LASTEXITCODE) { throw 'Reference generation failed or pages are stale.' }
