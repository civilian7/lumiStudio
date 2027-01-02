# Builds lumiUPX.exe - UPX under lumi's name, its sources as they are - and copies it into third_party\win64
# (build-studio.ps1 copies that into bin): lumi build packs a program with it ("compressProgram" in its .lumiproj).
# The sources come from UPX's repository into out\native\upx\src, at the commit upx.lock names.
#
#   powershell -File third_party\src\upx\build.ps1
#
# Needs: git, and Visual Studio 2022 or later with "Desktop development with C++" (its bundled CMake is used).
# Do not patch UPX here: its license lets programs that are not GPL be packed by an unmodified one only.
$ErrorActionPreference = 'Stop'
$Here = $PSScriptRoot
$Root = [IO.Path]::GetFullPath((Join-Path $Here '..\..\..'))
$Out = Join-Path $Root 'out\native\upx'
$Source = Join-Path $Out 'src'
$Win64 = Join-Path $Root 'third_party\win64'
. (Join-Path $Here '..\VisualStudio.ps1')

$Lock = @{}
foreach ($Line in Get-Content (Join-Path $Here 'upx.lock')) { if ($Line -match '^\s*([a-z]+)\s*=\s*(.+?)\s*$') { $Lock[$Matches[1]] = $Matches[2] } }

New-Item -ItemType Directory -Force $Out, $Win64 | Out-Null
$Have = if (Test-Path (Join-Path $Source '.git')) { & git -C $Source rev-parse HEAD } else { '' }
if ($Have -ne $Lock['commit']) {
    if (Test-Path $Source) { Remove-Item $Source -Recurse -Force }
    & git -c advice.detachedHead=false clone --quiet --depth 1 --branch $Lock['tag'] --recurse-submodules --shallow-submodules $Lock['repository'] $Source
    if ($LASTEXITCODE -ne 0) { throw "upx: git clone failed (exit $LASTEXITCODE)" }
    $Have = & git -C $Source rev-parse HEAD
    if ($Have -ne $Lock['commit']) { throw "upx: $($Lock['tag']) is $Have, upx.lock names $($Lock['commit'])" }
}
# the working copy too, and the submodules at the commits it names
$Changed = @(& git -C $Source status --porcelain) + @(& git -C $Source submodule status | Where-Object { $_ -notmatch '^ ' })
if ($Changed) { throw "upx: the sources are not UPX's own:`n$($Changed -join "`n")" }

$vs = Find-VisualStudio
$Build = Join-Path $Out 'build'
& $vs.CMake -S $Source -B $Build -G $vs.Generator -A x64 -DUPX_CONFIG_DISABLE_WERROR=ON
if ($LASTEXITCODE -ne 0) { throw "upx: cmake configure failed (exit $LASTEXITCODE)" }
& $vs.CMake --build $Build --config Release --target upx -- /nologo /verbosity:minimal /m
if ($LASTEXITCODE -ne 0) { throw "upx: build failed (exit $LASTEXITCODE)" }
$Exe = Join-Path $Build 'Release\upx.exe'
if (-not (Test-Path $Exe)) { throw "upx: the build reported success but $Exe is missing" }
Assert-StaticRuntime $vs $Exe
Copy-Item $Exe (Join-Path $Win64 'lumiUPX.exe') -Force
$Item = Get-Item (Join-Path $Win64 'lumiUPX.exe')
Write-Host ("  -> third_party\win64\{0}  ({1:N0} bytes)" -f $Item.Name, $Item.Length) -ForegroundColor Green
