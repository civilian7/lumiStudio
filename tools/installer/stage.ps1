# Lay out what the installer carries: out\installer\stage\
#
#   bin\        the IDE, lumi, the language server, the debugger, the packages and native libraries, the data
#   lib\win64   compiled platform units (applications are built against these, never the sources)
#   redist\win64 the run-time and design-time packages
#   lib\linux64, redist\linux64, bin\linux64  the same for programs for Linux, and the debugger that runs there
#   toolchain\  the compiler (MoonCompiler's toolchain) with the units it links; for Linux its linker and the libraries
#               to link against (sysroot) alone: the units a program for Linux is built with are in lib\linux64
#   tools\innosetup  the Inno Setup compiler lumi package makes installers with (innosetup.lock's files)
#   samples\    the samples of the workspace folder beside this repository (..\samples), without their build output
#   help\       the documents Help > Contents lists
#   source\     the platform's Pascal sources, to read: Ctrl+click, completion and the lines of an error report. Nothing
#               is built from them (lib\win64 has the units; no search path names source\, lumi lib refuses)
#   docs\       licenses; the README files and LICENSE sit at the top
#
#   .\tools\installer\stage.ps1 [-Out <folder>] [-Toolchain <MoonCompiler toolchain dir>] [-UpdateLock]
#     [-InnoSetup <Inno Setup 7 folder>] [-UpdateInnoLock]
#
# The compiler is the one toolchain.lock names (repository, branch, commit): the MoonCompiler checkout beside the platform's
# must be at that commit with nothing uncommitted, or nothing is staged. -UpdateLock writes the checkout's commit into
# toolchain.lock first (commit that file with the platform change that needs the new compiler).
param(
  [string]$Out,
  [string]$Toolchain,
  [switch]$UpdateLock,
  [string]$InnoSetup,
  [switch]$UpdateInnoLock
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path (Split-Path $PSScriptRoot)
if (-not $Out) { $Out = Join-Path $Root 'out\installer\stage' }
if (-not $Toolchain) {
  $Toolchain = if ($env:LUMI_TOOLCHAIN) { $env:LUMI_TOOLCHAIN } else { Join-Path (Split-Path $Root) 'MoonCompiler\toolchain' }
}
foreach ($Needed in @('bin\lumiStudio.exe', 'bin\lumi.exe', 'lib\win64', 'redist\win64')) {
  if (-not (Test-Path (Join-Path $Root $Needed))) { throw "missing ${Needed}: build first (build-tools.ps1, build-studio.ps1)" }
}
foreach ($Needed in @('lib\linux64\lib.key', 'bin\linux64\lumidbg', 'redist\linux64\liblumisqlite.so', 'redist\linux64\liblumipgsql.so')) {
  if (-not (Test-Path (Join-Path $Root $Needed))) {
    throw "missing ${Needed}: lumi lib --target=linux64 first (the database drivers: third_party\README.md)"
  }
}
# bin and lib go in as they are: what another repository added (lumi lib add, a product of its own) must not
foreach ($Added in 'lib\added.txt', 'lib\linux64\added.packages') {
  $Added = Join-Path $Root $Added
  if ((Test-Path $Added) -and (Get-Content $Added | Where-Object { $_.Trim() })) {
    throw "the platform has added packages (${Added}): lumi lib remove $((Get-Content $Added) -join ', ') first"
  }
}
# and what another repository puts into bin by itself: only the programs, the folders and the data this one makes (a new one is added here)
$Programs = 'lumi.exe', 'lumiStudio.exe', 'lumidbg.exe', 'lumidesign.exe', 'lumilsp.exe', 'lumires.exe', 'lumiIcons.exe'
# lumi's own Setup (build-tools.ps1): the installer is made of it, it is not in it
$NotStaged = 'lumisetup.exe'
$Folders = 'Highlighters', 'axpkg', 'data', 'experts', 'help', 'licenses', 'linux64'
$Data = 'compiler-messages.json', 'contributors.json', 'ide.css', 'lang', 'migrate', 'projects', 'repository',
  'tabler-icons.db', 'templates.json', 'terms', 'terms.ko.json', 'welcome.json', 'win32-docs.txt'
$Foreign = @(Get-ChildItem (Join-Path $Root 'bin\*.exe') | Where-Object { $Programs + $NotStaged -notcontains $_.Name }) +
  @(Get-ChildItem (Join-Path $Root 'bin') -Directory | Where-Object { $Folders -notcontains $_.Name }) +
  @(Get-ChildItem (Join-Path $Root 'bin\data') | Where-Object { $Data -notcontains $_.Name }) +
  @(Get-ChildItem (Join-Path $Root 'bin\linux64') | Where-Object { $_.Name -ne 'lumidbg' })
foreach ($Language in 'ko', 'en') {
  if (-not (Test-Path (Join-Path $Root "bin\help\$Language\index.html"))) { throw "bin has no $Language help: run build-help.ps1" }
}
if ($Foreign) { throw "bin has what this repository does not make:`n$($Foreign.FullName -join "`n")" }
if (-not (Test-Path (Join-Path $Toolchain 'bin\x86_64-win64\fpc.exe'))) { throw "no toolchain at $Toolchain" }

# which compiler: the one toolchain.lock names
$LockFile = Join-Path $Root 'toolchain.lock'
$CompilerRepo = Split-Path $Toolchain
$Checkout = (& git -C $CompilerRepo rev-parse HEAD 2>$null)
$CheckoutDirty = (& git -C $CompilerRepo status --porcelain 2>$null)
if ($UpdateLock) {
  if ($CheckoutDirty) { throw "the compiler checkout has uncommitted changes: commit (and push) them first:`n$CheckoutDirty" }
  $Branch = (& git -C $CompilerRepo branch --show-current)
  $Remote = (& git -C $CompilerRepo remote get-url fork 2>$null)
  if (-not $Remote) { $Remote = (& git -C $CompilerRepo remote get-url origin) }
  @("repository=$($Remote -replace '\.git$', '')", "branch=$Branch", "commit=$Checkout") | Set-Content $LockFile -Encoding ASCII
}
if (-not (Test-Path $LockFile)) { throw 'no toolchain.lock' }
$Lock = @{}
foreach ($Line in Get-Content $LockFile) { if ($Line -match '^\s*([a-z]+)\s*=\s*(.+?)\s*$') { $Lock[$Matches[1]] = $Matches[2] } }
foreach ($Key in @('repository', 'branch', 'commit')) { if (-not $Lock[$Key]) { throw "toolchain.lock has no $Key" } }
if ($Checkout -ne $Lock['commit']) {
  throw "the compiler checkout is at $Checkout, toolchain.lock names $($Lock['commit']): check that commit out, or run with -UpdateLock"
}
if ($CheckoutDirty) { throw "the compiler checkout has uncommitted changes (the toolchain would not match its source):`n$CheckoutDirty" }

if (Test-Path $Out) { Remove-Item $Out -Recurse -Force }
New-Item -ItemType Directory $Out | Out-Null

function Copy-Tree([string]$From, [string]$To, [string[]]$ExcludeFiles = @(), [string[]]$ExcludeDirs = @()) {
  $Arguments = @($From, $To, '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1')
  if ($ExcludeFiles) { $Arguments += '/XF'; $Arguments += $ExcludeFiles }
  if ($ExcludeDirs) { $Arguments += '/XD'; $Arguments += $ExcludeDirs }
  & robocopy @Arguments | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "robocopy failed (${LASTEXITCODE}): ${From}" }
}

# bin's debug files go with it: the lines of an error report and of a call stack (the packages' are line tables alone;
# all of them 10 MB in the installer). bin's packages are the ones that run here; redist's, for the programs a user
# hands on, stay without. lib.key is of a checkout that builds its library
Copy-Tree (Join-Path $Root 'bin') (Join-Path $Out 'bin') (@('*.pdb', '*.lnk') + $NotStaged)
foreach ($Debug in Get-ChildItem (Join-Path $Out 'bin\*.dbg')) {
  if (-not (Test-Path ([IO.Path]::ChangeExtension($Debug.FullName, '.fpl'))) -and $Debug.Name -ne 'lumiStudio.dbg') { Remove-Item $Debug.FullName }
}
foreach ($Needed in 'lumiStudio.dbg', 'rtl.dbg', 'vcl.dbg') {
  if (-not (Test-Path (Join-Path $Out "bin\$Needed"))) { throw "bin has no ${Needed}: an error report would have no lines" }
}
Copy-Tree (Join-Path $Root 'lib\win64') (Join-Path $Out 'lib\win64') @('*.dbg', 'lib.key') @('studio')
Copy-Tree (Join-Path $Root 'redist\win64') (Join-Path $Out 'redist\win64') @('*.dbg')
Copy-Tree (Join-Path $Root 'lib\linux64') (Join-Path $Out 'lib\linux64') @('*.dbg', 'lib.key')
Copy-Tree (Join-Path $Root 'redist\linux64') (Join-Path $Out 'redist\linux64') @('*.dbg')

# the compiler: its programs, messages, runtime objects and the units it links; not its IDE, docs or examples
foreach ($Part in @('bin', 'msg', 'runtime', 'share', 'units', 'units-release')) {
  if (Test-Path (Join-Path $Toolchain $Part)) { Copy-Tree (Join-Path $Toolchain $Part) (Join-Path $Out "toolchain\$Part") @() @('x86_64-linux') }
}
Copy-Tree (Join-Path $Toolchain 'sysroot\x86_64-linux') (Join-Path $Out 'toolchain\sysroot\x86_64-linux')
# of its programs those lumi and a build use: a toolchain that compiles itself also has Free Pascal's other utilities
# (its text IDE, fppkg, pas2js, ...)
$Compiler = Join-Path $Out 'toolchain\bin\x86_64-win64'
$CompilerFiles = 'ar.exe', 'as.exe', 'chmcmd.exe', 'chmls.exe', 'fpc.cfg', 'fpc.exe', 'fpcjres.exe', 'fpcmkcfg.exe', 'fpcres.exe',
  'ld.exe', 'mccompact.exe', 'mccompact.o', 'mka64ins.exe', 'mkarmins.exe', 'mkx86inl.exe', 'mkx86ins.exe', 'mkz80ins.exe',
  'moon-base.cfg', 'moon-release-base.cfg', 'msg2inc.exe', 'nm.exe', 'objcopy.exe', 'objdump.exe', 'ppcx64.exe', 'ppudump.exe',
  'ppufiles.exe', 'ppumove.exe', 'strip.exe', 'windres.exe', 'x86_64-linux-ld.exe', 'x86_64-linux-objcopy.exe', 'x86_64-linux-strip.exe'
foreach ($Needed in $CompilerFiles) {
  if (-not (Test-Path (Join-Path $Compiler $Needed))) { throw "the toolchain has no ${Needed}" }
}
Get-ChildItem $Compiler | Where-Object { $CompilerFiles -notcontains $_.Name } | Remove-Item -Recurse -Force
# the compiler is GPL: its license texts travel in toolchain\share\doc\mooncompiler, and where its source is
$CompilerBranch = $Lock['branch']
$CompilerCommit = $Lock['commit']
@('The compiler in this folder is MoonCompiler (a Free Pascal based Delphi-compatible compiler),',
  'licensed under the GNU GPL v2 or later; its runtime library under the LGPL 2.1 with the static linking exception.',
  'License texts: share\doc\mooncompiler\',
  '',
  'Source code of the version built here:',
  "  $($Lock['repository'])",
  "  branch: $CompilerBranch",
  "  commit: $CompilerCommit",
  '',
  'x86_64-linux-ld.exe, x86_64-linux-strip.exe and x86_64-linux-objcopy.exe are GNU binutils 2.47, licensed under the',
  'GNU GPL v3 or later (share\doc\mooncompiler\BINUTILS-GPL3.txt). Source: https://ftp.gnu.org/gnu/binutils/binutils-2.47.tar.xz,',
  'changed and built by scripts\linux-target\build_binutils.sh of the repository above.',
  '',
  'Upstream: https://github.com/Moonbot-Tech/MoonCompiler') | Set-Content (Join-Path $Out 'toolchain\SOURCE.txt') -Encoding UTF8
if (-not (Test-Path (Join-Path $Out 'toolchain\share\doc\mooncompiler\BINUTILS-GPL3.txt'))) { throw 'the toolchain has no license text of the linker for Linux' }
foreach ($File in @('profile.txt')) {
  if (Test-Path (Join-Path $Toolchain $File)) { Copy-Item (Join-Path $Toolchain $File) (Join-Path $Out "toolchain\$File") }
}

# what is committed, from git: the help documents, the license texts, the README files, package.inc, which every
# package a user makes includes (lumi looks for it in source\: an installed lumiStudio built no package without it), and
# the platform's sources: units, include files, forms, the packages' .fpk and the compiler options lumi lib add reads.
# Not the IDE's own (source\ide: in no package a program can use), nor resources, icons, data and generators - but the
# syntax definitions: a program with an editor links them by their place in source\ (the lumiLog sample)
$Sources = @('pas', 'pp', 'inc', 'fpk', 'form', 'cfg' | ForEach-Object { ":(glob)source/**/*.$_" }) +
  @(':(glob)source/vcl/TextEditor/Highlighters/*.json', ':(glob)source/**/LICENSE*', ':(exclude)source/ide')
$Archive = Join-Path $Out '_git.tar'
& git -C $Root archive --format=tar -o $Archive HEAD help docs/licenses docs/open-source-licenses.md docs/open-source-licenses.en.md README.md README.ko.md LICENSE platform.cfg @Sources
if ($LASTEXITCODE -ne 0) { throw 'git archive failed' }
& "$env:SystemRoot\System32\tar.exe" -xf $Archive -C $Out
Remove-Item $Archive
foreach ($Needed in 'package.inc', 'rtl\common\System.Classes.pas', 'vcl\Vcl.Forms.pas', 'vcl\TextEditor\Highlighters\JSON.json', 'net\net.cfg') {
  if (-not (Test-Path (Join-Path $Out "source\$Needed"))) { throw "the staged sources have no $Needed" }
}

# Inno Setup's compiler, for lumi package (docs\design\project-lifecycle.md 10): the files innosetup.lock names, from the
# build PC's Inno Setup 7 (this repository's tools\innosetup, not in git, else the installed one), each as the lock's hash says (another version stops the staging; -UpdateInnoLock takes this
# PC's). Its license lets it travel with its notice (license.txt goes with it).
if (-not $InnoSetup) {
  $InnoSetup = @((Join-Path $Root 'tools\innosetup'), "$env:LOCALAPPDATA\Programs\Inno Setup 7", "$env:ProgramFiles\Inno Setup 7", "${env:ProgramFiles(x86)}\Inno Setup 7") |
    Where-Object { Test-Path (Join-Path $_ 'ISCC.exe') } | Select-Object -First 1
}
if (-not $InnoSetup) { throw 'Inno Setup 7 not found: install it, or pass -InnoSetup' }
$InnoLock = Join-Path $PSScriptRoot 'innosetup.lock'
$InnoLines = Get-Content $InnoLock
if ($UpdateInnoLock) {
  $Version = (Get-Item (Join-Path $InnoSetup 'ISCC.exe')).VersionInfo.ProductVersion
  $InnoLines = $InnoLines | ForEach-Object {
    if ($_ -match '^version=') { "version=$Version" }
    elseif ($_ -match '^([^#=][^=]*)=([0-9a-f]{64})$') { "$($Matches[1])=$((Get-FileHash (Join-Path $InnoSetup $Matches[1]) -Algorithm SHA256).Hash.ToLower())" }
    else { $_ }
  }
  $InnoLines | Set-Content $InnoLock -Encoding ASCII
}
foreach ($Line in $InnoLines) {
  if ($Line -notmatch '^([^#=][^=]*)=([0-9a-f]{64})$') { continue }
  $From = Join-Path $InnoSetup $Matches[1]
  if (-not (Test-Path $From)) { throw "Inno Setup has no $($Matches[1]) (innosetup.lock): another version? -UpdateInnoLock" }
  if ((Get-FileHash $From -Algorithm SHA256).Hash.ToLower() -ne $Matches[2]) {
    throw "Inno Setup's $($Matches[1]) is not innosetup.lock's: another version? -UpdateInnoLock"
  }
  $To = Join-Path $Out "tools\innosetup\$($Matches[1])"
  New-Item -ItemType Directory (Split-Path $To) -Force | Out-Null
  Copy-Item $From $To
}

# the samples a user opens first: they live beside the repository (LUMI_SAMPLES: a worktree has
# none there), so the working copy goes out, without build output
$Samples = if ($env:LUMI_SAMPLES) { $env:LUMI_SAMPLES } else { Join-Path (Split-Path $Root -Parent) 'samples' }
foreach ($Sample in @('notepad', 'customers', 'customers-server', 'datamodule', 'mcp', 'plugins')) {
  if (-not (Test-Path (Join-Path $Samples $Sample))) { throw "sample not found: $Sample in $Samples" }
  & robocopy (Join-Path $Samples $Sample) (Join-Path $Out "samples\$Sample") /E /XD out bin output /NFL /NDL /NJH /NJS | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "copying the sample $Sample failed" }
}

# nothing the compiler reads may name a folder of this PC: 0.3.1's lib\win64\base.cfg did, and it built nowhere else
$ConfigFiles = Get-ChildItem (Join-Path $Out 'lib'), (Join-Path $Out 'toolchain') -Recurse -File -Include '*.cfg', '*.pin', '*.reslst'
$LocalPaths = $ConfigFiles | Select-String -Pattern '^(?:[^#].*|#INCLUDE\s+)[A-Za-z]:(?:\\|/(?!/))'
if ($LocalPaths) { throw "configuration files with paths of this PC:`n$(($LocalPaths | ForEach-Object { "$($_.Path)($($_.LineNumber)): $($_.Line)" }) -join "`n")" }

# nothing may need a DLL that is neither here nor on every Windows (vcruntime140.dll: this PC has it, a clean one does not)
$Missing = & (Join-Path $Root 'bin\lumi.exe') imports $Out
if ($LASTEXITCODE -ne 0) { throw "files that a clean Windows does not load:`n$($Missing -join "`n")" }

$Size = (Get-ChildItem $Out -Recurse -File | Measure-Object Length -Sum).Sum
'staged {0:N0} MB in {1}' -f ($Size / 1MB), $Out
