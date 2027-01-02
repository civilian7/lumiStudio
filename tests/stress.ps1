# Run the customers sample's self-test many times: an intermittent failure
# shows up here, with the input trace of each failing run.
#
#   tests\stress.ps1 [-Runs 40] [-Out <dir>]
#
# Prints one line per failing run and STRESS OK|FAIL runs=<n> failures=<n>;
# the failing runs' self-test reports and traces are copied to -Out.

param(
  [int]$Runs = 40,
  [string]$Out = (Join-Path $PSScriptRoot '..\out\stress')
)

$ErrorActionPreference = 'Stop'
# lumi writes UTF-8; without a console PowerShell would read it in the ANSI code page
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$Root = Resolve-Path (Join-Path $PSScriptRoot '..')
$Lumi = Join-Path $Root 'bin\lumi.exe'
$Project = Join-Path $Root '..\samples\database\customers'
New-Item -ItemType Directory -Force $Out | Out-Null
$failures = 0
for ($n = 1; $n -le $Runs; $n++) {
  $line = & $Lumi test $Project --json | Select-Object -Last 1
  $r = $line | ConvertFrom-Json
  if (-not $r.ok) {
    $failures++
    $bad = @($r.checks | Where-Object { -not $_.pass } | ForEach-Object { "$($_.check) [$($_.detail)]" })
    $bad += @($r.diagnostics | ForEach-Object { "$($_.code) $($_.message)" })
    Write-Host "run ${n}: $($bad -join ' | ')"
    foreach ($f in 'selftest.json', 'selftest.json.trace.txt') {
      $src = Join-Path $Project "out\$f"
      if (Test-Path $src) { Copy-Item $src (Join-Path $Out "run$n-$f") }
    }
  }
}
$state = if ($failures -eq 0) { 'OK' } else { 'FAIL' }
Write-Host "STRESS $state runs=$Runs failures=$failures"
if ($failures -ne 0) { exit 1 }
