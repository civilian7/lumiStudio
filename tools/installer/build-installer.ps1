# The installer: lumi-setup-<version>.exe (Inno Setup) in out\installer\
#
#   .\tools\installer\build-installer.ps1 [-SkipStage] [-Iscc <path to ISCC.exe>]
#
# The version is IdeVersion in source\ide\IdeShell.pas. The file name carries "setup": Help > Check for Updates
# picks that asset of a GitHub release (see PickUpdateAsset in IdeShell.pas).
param(
  [switch]$SkipStage,
  [string]$Iscc
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path (Split-Path $PSScriptRoot)
$Version = [regex]::Match((Get-Content (Join-Path $Root 'source\ide\IdeShell.pas') -Raw), "IdeVersion = '([^']+)'").Groups[1].Value
if (-not $Version) { throw 'no IdeVersion in IdeShell.pas' }
if (-not $Iscc) {
  $Iscc = @((Join-Path $Root 'tools\innosetup\ISCC.exe'), "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe", "$env:ProgramFiles\Inno Setup 7\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $Iscc) { throw 'Inno Setup 7 (ISCC.exe) not found: install it, or pass -Iscc' }
# the file types it registers are the ones the IDE does
& python -I (Join-Path $Root 'tests\installer\filetypes.py')
if ($LASTEXITCODE -ne 0) { throw 'lumi.iss and FileAssociations (IdeSettings.pas) name different file types' }
if (-not $SkipStage) { & (Join-Path $PSScriptRoot 'stage.ps1') }
$Stage = Join-Path $Root 'out\installer\stage'
# everything staged is in the installer: its [Files] names each folder and file of the stage
$Listed = Get-Content (Join-Path $PSScriptRoot 'lumi.iss') -Raw
$Left = Get-ChildItem $Stage | Where-Object { -not $Listed.Contains("{#StageDir}\$($_.Name)$(if ($_.PSIsContainer) { '\*' })`"") }
if ($Left) { throw "staged, but not in the installer's [Files]: $($Left.Name -join ', ')" }
if (-not (Test-Path $Stage)) { throw 'no stage folder: run stage.ps1' }
& $Iscc "/DAppVersion=$Version" "/DStageDir=$Stage" "/DOutputDir=$(Join-Path $Root 'out\installer')" (Join-Path $PSScriptRoot 'lumi.iss')
if ($LASTEXITCODE -ne 0) { throw 'ISCC failed' }
Get-ChildItem (Join-Path $Root 'out\installer') -Filter 'lumi-setup-*.exe' | ForEach-Object { '{0} ({1:N0} MB)' -f $_.FullName, ($_.Length / 1MB) }
