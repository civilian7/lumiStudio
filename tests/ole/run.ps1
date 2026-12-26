# The ActiveX host: the Web Browser control made on a form (OleApp), then the class the importer writes for it
# (SHDocVw_TLB from ieframe.dll) made and its event received (TlbApp), then TOleServer: classes in the form Delphi's
# importer writes, over MSXML, the Scripting.Dictionary, the Shell and an object of the test (ServerApp). Run from platform\: .\tests\ole\run.ps1
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot '..\..\out\ole'
New-Item -ItemType Directory -Force $out | Out-Null
$lumi = Join-Path $PSScriptRoot '..\..\bin\lumi.exe'
& $lumi build (Join-Path $PSScriptRoot 'import') | Out-Null
& (Join-Path $PSScriptRoot '..\..\out\tests\ole\import\ImportApp.exe') "$env:SystemRoot\System32\ieframe.dll" $out | Out-Null
Copy-Item (Join-Path $out 'SHDocVw_TLB.pas') (Join-Path $PSScriptRoot 'pkg') -Force
& $lumi build (Join-Path $PSScriptRoot 'pkg') | Out-Null   # axpkg.fpl: the IDE self-test installs it
foreach ($library in 'msxml6.dll', 'scrrun.dll', 'shell32.dll') {
  & (Join-Path $PSScriptRoot '..\..\out\tests\ole\import\ImportApp.exe') "$env:SystemRoot\System32\$library" $out | Out-Null
}
$failed = 0
foreach ($name in 'OleApp:.', 'TlbApp:tlb', 'ServerApp:server') {
  $exe, $dir = $name.Split(':')
  & $lumi build (Join-Path $PSScriptRoot $dir) | Out-Null
  $report = Join-Path $out "$exe.txt"
  Remove-Item $report -ErrorAction SilentlyContinue
  Start-Process (Join-Path $PSScriptRoot "..\..\out\tests\ole\$dir\$exe.exe") -ArgumentList $report -Wait
  if (-not (Test-Path $report)) { "$exe : no report"; $failed++; continue }
  Get-Content $report
  if (Select-String -Path $report -Pattern '^FAIL' -Quiet) { $failed++ }
}
if ($failed) { "OLE: FAILED"; exit 1 } else { "OLE: ok" }
