# Builds lumiripgrep.dll and copies it into third_party\win64 (build-studio.ps1 copies that into bin): Cargo.ps1 says how
# and what it needs. The same as third_party\src\build.ps1 -Only ripgrep.
#
#   powershell -File third_party\src\ripgrep\build.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\Cargo.ps1')
Build-Crate 'ripgrep'
