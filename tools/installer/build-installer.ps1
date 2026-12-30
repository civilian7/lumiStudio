# The installer: lumi-setup-<version>.exe in out\installer\, made by the platform's own Setup (source\setup;
# lumiStudio's part of it: tools\installer\setup, lumiStudio.setup.json)
#
#   .\tools\installer\build-installer.ps1 [-SkipStage] [-Stage <folder>] [-Test]
#   .\tools\installer\build-installer.ps1 -Inno [-SkipStage] [-Iscc <path to ISCC.exe>]
#
# The version is IdeVersion in source\ide\IdeShell.pas. The file name carries "setup": Help > Check for Updates
# picks that asset of a GitHub release (see PickUpdateAsset in IdeShell.pas).
# -Test: lumi-test-setup-<version>.exe, every name it registers another, the same as
# lumi-test-setup of testiss.py: it can be tried beside an installed lumi and over a test installation Inno made.
# -Inno: with Inno Setup from lumi.iss, as before 0.6.0.
param(
  [switch]$SkipStage,
  [string]$Stage,
  [switch]$Test,
  [string]$Version,
  [switch]$Inno,
  [string]$Iscc
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path (Split-Path $PSScriptRoot)
if (-not $Version) {
  $Version = [regex]::Match((Get-Content (Join-Path $Root 'source\ide\IdeShell.pas') -Raw), "IdeVersion = '([^']+)'").Groups[1].Value
}
if (-not $Version) { throw 'no IdeVersion in IdeShell.pas' }
# the file types it registers are the ones the IDE does
& python -I (Join-Path $Root 'tests\installer\filetypes.py')
if ($LASTEXITCODE -ne 0) { throw 'the installer and FileAssociations (IdeSettings.pas) name different file types' }
if (-not $SkipStage -and -not $Stage) { & (Join-Path $PSScriptRoot 'stage.ps1') }
$OutDir = Join-Path $Root 'out\installer'
if (-not $Stage) { $Stage = Join-Path $OutDir 'stage' }
if (-not (Test-Path $Stage)) { throw 'no stage folder: run stage.ps1' }

if ($Inno) {
  if (-not $Iscc) {
    $Iscc = @((Join-Path $Root 'tools\innosetup\ISCC.exe'), "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe", "$env:ProgramFiles\Inno Setup 7\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe") |
      Where-Object { Test-Path $_ } | Select-Object -First 1
  }
  if (-not $Iscc) { throw 'Inno Setup 7 (ISCC.exe) not found: install it, or pass -Iscc' }
  # everything staged is in the installer: its [Files] names each folder and file of the stage
  $Listed = Get-Content (Join-Path $PSScriptRoot 'lumi.iss') -Raw
  $Left = Get-ChildItem $Stage | Where-Object { -not $Listed.Contains("{#StageDir}\$($_.Name)$(if ($_.PSIsContainer) { '\*' })`"") }
  if ($Left) { throw "staged, but not in the installer's [Files]: $($Left.Name -join ', ')" }
  & $Iscc "/DAppVersion=$Version" "/DStageDir=$Stage" "/DOutputDir=$OutDir" (Join-Path $PSScriptRoot 'lumi.iss')
  if ($LASTEXITCODE -ne 0) { throw 'ISCC failed' }
}
else {
  # lumiStudio's Setup and its wizard, with the platform compiler profile build-tools.ps1 left (out\tools)
  $Toolchain = if ($env:LUMI_TOOLCHAIN) { $env:LUMI_TOOLCHAIN } else { Join-Path (Split-Path $Root) 'MoonCompiler\toolchain' }
  $Kind = if ($Test) { 'test' } else { 'programs' }
  $Programs = Join-Path $OutDir $Kind
  $Units = Join-Path $Programs 'units'
  New-Item -ItemType Directory -Force -Path $Programs, $Units | Out-Null
  $Setup = Join-Path $Root 'source\setup'
  & (Join-Path $Root 'bin\lumires.exe') (Join-Path $Setup 'lumisetup.rc') -o (Join-Path $Setup 'lumisetup.res')
  if ($LASTEXITCODE -ne 0) { throw 'lumisetup.res was not made' }
  [string[]]$Defines = if ($Test) { @('-dLUMI_SETUP_TEST') } else { @() }
  $Log = & (Join-Path $Toolchain 'bin\x86_64-win64\ppcx64.exe') -n "@$(Join-Path $Root 'out\tools\tools.cfg')" `
    "@$(Join-Path $Root 'platform.cfg')" -B -Xs -XX -CX -O2 @Defines "-FU$Units" "-FE$Programs" "-Fu$Setup" `
    "-Fu$(Join-Path $Root 'source\system')" (Join-Path $PSScriptRoot 'setup\lumistudiosetup.pas') 2>&1 | ForEach-Object { "$_" }
  if ($LASTEXITCODE -ne 0) {
    $Log | Select-String 'Error|Fatal' | ForEach-Object { "  $_" }
    throw 'lumistudiosetup did not compile'
  }
  # the window: a project like any other
  & (Join-Path $Root 'bin\lumi.exe') build (Join-Path $PSScriptRoot 'setup') "--config=$(if ($Test) { 'Test' } else { 'Release' })"
  if ($LASTEXITCODE -ne 0) { throw 'lumistudiowizard did not compile' }
  Copy-Item (Join-Path $OutDir 'wizard\lumistudiowizard.exe') $Programs
  $Name = if ($Test) { 'lumi-test-setup' } else { 'lumi-setup' }
  $Values = @("version=$Version", "files=$Stage", "icon=$Stage\bin\default.ico", "license=$Stage\LICENSE",
    "output=$OutDir\$Name-$Version.exe", "setup=$Programs\lumistudiosetup.exe", "wizard=$Programs\lumistudiowizard.exe")
  if ($Test) { $Values += 'appId={7E57C41B-9A85-443D-B94C-AFCC491B5C0E}', 'appName=lumi update test', 'dir=LumiUpdateTest', 'group=lumi update test' }
  # in two steps: setup.exe, uninstall.exe and wizard.exe are finished after the first and could be signed there, the
  # installer after the second
  $Parts = Join-Path $OutDir 'parts'
  foreach ($Step in '--make-parts', '--pack') {
    & (Join-Path $Root 'bin\lumi.exe') setup (Join-Path $PSScriptRoot 'lumiStudio.setup.json') @Values --parts $Parts $Step
    if ($LASTEXITCODE -ne 0) { throw 'the installer was not made' }
  }
}
Get-ChildItem $OutDir -Filter 'lumi-*setup-*.exe' | ForEach-Object { '{0} ({1:N0} MB)' -f $_.FullName, ($_.Length / 1MB) }
