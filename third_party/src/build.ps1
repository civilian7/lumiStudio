# Builds lumiwebview.dll, lumiquickjs.dll, lumicompress.dll and lumibarcode.dll from the sources beside this script
# (webview, quickjs, compress, barcode), x64 Release, into out\native\<name>, and copies each into third_party\win64 (build-studio.ps1 copies those into bin). The database
# drivers have their own script: db\build.ps1.
#
#   powershell -File third_party\src\build.ps1                    all four
#   powershell -File third_party\src\build.ps1 -Only quickjs      one
#
# Needs: Visual Studio 2022 or later with "Desktop development with C++" (its bundled CMake is used), and for quickjs
# its "C++ Clang tools for Windows" (clang-cl): without them the build stops rather than use cl, whose DLL is slower.
param(
    [ValidateSet('webview', 'quickjs', 'compress', 'barcode')]
    [string[]]$Only
)
$ErrorActionPreference = 'Stop'

$Here = $PSScriptRoot
$Root = [IO.Path]::GetFullPath((Join-Path $Here '..\..'))
$OutRoot = Join-Path $Root 'out\native'
$Win64 = Join-Path $Root 'third_party\win64'
. (Join-Path $Here 'VisualStudio.ps1')
$Libraries = 'webview', 'quickjs', 'compress', 'barcode'
if ($Only) { $Libraries = $Libraries | Where-Object { $Only -contains $_ } }

$vs = Find-VisualStudio
Write-Host "Visual Studio: $($vs.Path) ($($vs.Generator))"
New-Item -ItemType Directory -Force $OutRoot, $Win64 | Out-Null

foreach ($name in $Libraries) {
    $source = Join-Path $Here $name
    $out = Join-Path $OutRoot $name
    $target = "lumi$name"
    $toolset = @()
    if ($name -eq 'quickjs') {
        if (-not (Test-Path (Join-Path $vs.Path 'VC\Tools\Llvm\x64\bin\clang-cl.exe'))) {
            throw "quickjs: clang-cl not found in Visual Studio: add the component 'C++ Clang tools for Windows'."
        }
        $toolset = '-T', 'ClangCL'
    }

    Write-Host "=== ${name}: configure ===" -ForegroundColor Cyan
    & $vs.CMake -S $source -B $out -G $vs.Generator -A x64 @toolset
    if ($LASTEXITCODE -ne 0) { throw "${name}: cmake configure failed (exit $LASTEXITCODE)" }

    Write-Host "=== ${name}: build ===" -ForegroundColor Cyan
    & $vs.CMake --build $out --config Release --target $target -- /nologo /verbosity:minimal
    if ($LASTEXITCODE -ne 0) { throw "${name}: build failed (exit $LASTEXITCODE)" }

    $dll = Join-Path $out "Release\$target.dll"
    if (-not (Test-Path $dll)) { throw "${name}: the build reported success but $dll is missing" }
    Copy-Item $dll $Win64 -Force
    $item = Get-Item $dll
    Write-Host ("  -> third_party\win64\{0}  ({1:N0} bytes)" -f $item.Name, $item.Length) -ForegroundColor Green
}
