# source\setup\Setup.Lzma.obj from the LZMA SDK's decoder: linked into lumi's Setup ({$L}), so it is in the repository
# and made again only when the sources here change. clang-cl (Visual Studio's "C++ Clang tools"): the compiler's linker
# takes one .text section without jump tables, COMDATs or a C runtime's stack probe.
. (Join-Path $PSScriptRoot '..\VisualStudio.ps1')
$ErrorActionPreference = 'Stop'
$vs = Find-VisualStudio
$clang = Join-Path $vs.Path 'VC\Tools\Llvm\x64\bin\clang-cl.exe'
if (-not (Test-Path $clang)) { throw "clang-cl.exe not found ($clang): add 'C++ Clang tools for Windows' to Visual Studio" }
$cl = Get-ChildItem (Join-Path $vs.Path 'VC\Tools\MSVC\*\bin\Hostx64\x64\cl.exe') | Sort-Object FullName | Select-Object -Last 1
$include = Join-Path $cl.Directory.Parent.Parent.Parent.FullName 'include'
$sdk = Get-ChildItem (Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\Include') -Directory | Sort-Object Name | Select-Object -Last 1
$target = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..\source\setup\Setup.Lzma.obj'))
& $clang /nologo /c /O2 /GS- /Gy- /Gw- /X /Brepro /clang:-fno-jump-tables /clang:-fno-asynchronous-unwind-tables `
  /clang:-mno-stack-arg-probe "/I$include" "/I$($sdk.FullName)\ucrt" (Join-Path $PSScriptRoot 'LumiLzmaDec.c') "/Fo$target"
if ($LASTEXITCODE -ne 0) { throw 'LumiLzmaDec.c did not compile' }
Write-Host "  [OK] $target"
