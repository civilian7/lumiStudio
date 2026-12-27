# Dot-sourced by build.ps1 and ripgrep\build.ps1: builds the Rust crate in third_party\src\<Name> (cargo, x64 Release)
# into out\native\<Name> and copies lumi<Name>.dll into third_party\win64. The crates come from its Cargo.lock:
# --offline when they are in the local cargo cache already, else the first build fetches them (crates.io).
# Needs Rust (rustup, x86_64-pc-windows-msvc) and Visual Studio's linker.
function Build-Crate([string]$Name) {
    $root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
    $target = Join-Path $root "out\native\$Name"
    $cargoHome = if ($env:CARGO_HOME) { $env:CARGO_HOME } else { Join-Path $env:USERPROFILE '.cargo' }
    $before = $env:CARGO_TARGET_DIR, $env:CARGO_ENCODED_RUSTFLAGS
    $env:CARGO_TARGET_DIR = $target
    # crt-static: the CRT linked in (C sources of the crates too), so that a computer without the Visual C++ runtime loads it
    # the panic messages carry source paths: not this machine's
    $sysroot = (& rustc --print sysroot).Trim()
    $env:CARGO_ENCODED_RUSTFLAGS = '-Ctarget-feature=+crt-static', "--remap-path-prefix=$cargoHome=cargo", "--remap-path-prefix=$sysroot=rust",
        "--remap-path-prefix=$root=lumi" -join [char]0x1f
    Push-Location (Join-Path $PSScriptRoot $Name)
    try {
        & cargo build --release --locked --offline
        if ($LASTEXITCODE -ne 0) {
            Write-Host 'not every crate is in the local cargo cache: fetching them' -ForegroundColor Yellow
            & cargo build --release --locked
            if ($LASTEXITCODE -ne 0) { throw "lumi${Name}: cargo build failed (exit $LASTEXITCODE)" }
        }
    } finally {
        Pop-Location
        $env:CARGO_TARGET_DIR, $env:CARGO_ENCODED_RUSTFLAGS = $before
    }
    $dll = Join-Path $target "release\lumi$Name.dll"
    if (-not (Test-Path $dll)) { throw "lumi${Name}: the build reported success but $dll is missing" }
    Copy-Item $dll (Join-Path $root 'third_party\win64') -Force
    Write-Host ("  -> third_party\win64\lumi$Name.dll  ({0:N0} bytes)" -f (Get-Item $dll).Length) -ForegroundColor Green
}
