# Builds lumiripgrep.dll (cargo, x64 Release) into out\native\ripgrep and copies it into third_party\win64
# (build-studio.ps1 copies that into bin).
#
#   powershell -File third_party\src\ripgrep\build.ps1
#
# Needs: Rust (rustup, x86_64-pc-windows-msvc) and Visual Studio's linker. The crates come from Cargo.lock: --offline
# when they are in the local cargo cache already, else the first build fetches them (crates.io).
$ErrorActionPreference = 'Stop'
$Root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
$Target = Join-Path $Root 'out\native\ripgrep'
$env:CARGO_TARGET_DIR = $Target
Push-Location $PSScriptRoot
try {
    & cargo build --release --locked --offline
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'not every crate is in the local cargo cache: fetching them' -ForegroundColor Yellow
        & cargo build --release --locked
        if ($LASTEXITCODE -ne 0) { throw "lumiripgrep: cargo build failed (exit $LASTEXITCODE)" }
    }
} finally {
    Pop-Location
}
$dll = Join-Path $Target 'release\lumiripgrep.dll'
if (-not (Test-Path $dll)) { throw "lumiripgrep: the build reported success but $dll is missing" }
Copy-Item $dll (Join-Path $Root 'third_party\win64') -Force
Write-Host ("  -> third_party\win64\lumiripgrep.dll  ({0:N0} bytes)" -f (Get-Item $dll).Length) -ForegroundColor Green
