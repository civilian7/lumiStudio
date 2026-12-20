# The chart's golden test: builds ChartGolden into out\chartgolden and checks every ECharts sample's figure hash
# against tests\chart\golden-figure.txt. The samples are the gallery's (..\samples\chartgallery\echarts).
#   tests\chart\run_golden.ps1            build and verify (exit 1 when a hash differs)
#   tests\chart\run_golden.ps1 -Update    build and write the hashes anew (after a change meant to alter figures)
# A sample that differs: dump both sides with --full (ChartGolden.exe dump.txt --full --from=..\samples\chartgallery) and diff.
param([switch]$Update)

$ErrorActionPreference = 'Stop'
$Root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$Out = Join-Path $Root 'out\chartgolden'
$Log = Join-Path $Root 'out\chartgolden.log'
$Samples = Join-Path $Root '..\samples\chartgallery'

Push-Location $Root
try {
  $env:PATH = "$Root\bin;$env:PATH"
  & .\build-studio.ps1 -Program (Join-Path $PSScriptRoot 'ChartGolden.fpr') -Out $Out *> $Log
  $Exe = Join-Path $Out 'ChartGolden.exe'
  if (-not (Test-Path $Exe)) {
    Get-Content $Log | Select-String 'Error|Fatal' | Select-Object -First 20 | ForEach-Object { $_.Line }
    throw "ChartGolden did not build: $Log"
  }

  $Golden = Join-Path $PSScriptRoot 'golden-figure.txt'
  if ($Update) {
    & $Exe $Golden "--from=$Samples"
  } else {
    & $Exe $Golden --verify "--from=$Samples"
  }
  exit $LASTEXITCODE
} finally {
  Pop-Location
}
