param(
  # the program to build: lumiStudio by default, or an SC pilot (tests\sc\PilotDemo*.fpr)
  [string]$Program,
  # where the units and the program go (lumiStudio: lib\win64\studio, then bin\lumiStudio.exe)
  [string]$Out,
  # lumiStudio on run-time packages: the IDE's own controls (idectrls, source\ide\controls) built
  # first, the program on them and the platform's (lumi lib: rtlwin, rtl, rtlwinx, dbrtl, vcl, vclctrls, vclgrid, vcldb, the feature packages, vcleditor*, vclx, vclinspector, vclapp,
  # which applications link too); bin gets the .fpl files
  [switch]$Packages,
  # the program's hints shown too (with -Packages): a unit of its uses not used (5023) ...
  [switch]$Hints,
  # every unit compiled again: the output folder emptied first (otherwise only what changed, and what depends on it)
  [switch]$Clean,
  # build lumiStudio without launching it
  [switch]$NoLaunch,
  # the IDE's own code without optimization (-O-), to step through it in a debugger; otherwise -O3, as the
  # platform's packages (lumi lib) are. Switching rebuilds every unit (the stamp below)
  [switch]$Unoptimized
)
# Build lumiStudio (codename hanyang) - or another program on the SC components - statically:
# the compiler profile source\vcl\vcl.cfg (the Vcl.* aliases), the platform's sources
# (source\vcl, data, rtl, ToolsAPI), the compatibility layer and the SC packages (source\vcl).
# A program built into bin gets its run-time data next to it: data\lang (SC's text merged from
# source\vcl\lang, the IDE's own from source\ide\data\lang) and Highlighters.
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$Toolchain = if ($env:LUMI_TOOLCHAIN) { $env:LUMI_TOOLCHAIN } else { Join-Path (Split-Path $Root) 'MoonCompiler\toolchain' }
$Studio = -not $Program
# lumiStudio always on its packages: built statically it loads no design package (an empty palette) and installs none
if ($Studio) { $Packages = [switch]$true }
if ($Studio) { $Program = Join-Path $Root 'source\ide\lumiStudio.fpr' }
if (-not $Out) { $Out = if ($Studio) { Join-Path $Root 'lib\win64\studio' } else { Join-Path $Root ('out\studio-' + [IO.Path]::GetFileNameWithoutExtension($Program)) } }

if ($Studio) {
  $Bin = Join-Path $Root 'bin'
  $StudioExe = Join-Path $Bin 'lumiStudio.exe'
  Get-Process -Name lumiStudio -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -eq $StudioExe } |
    Stop-Process -Force -PassThru | Wait-Process
}

$roots = @('vcl', 'system', 'net', 'data', 'rtl', 'ToolsAPI', 'ide') | ForEach-Object { Join-Path $Root "source\$_" }
# the tools' shared units the IDE uses too (LumiPe: a program's imports, for Project > Deployment)
$roots += Join-Path $Root 'tools\common'
$dirs = foreach ($r in $roots) {
  $r
  # source\rtl's units (sys, common, win, data), the Windows API bindings (win32) and Delphi's Winapi.* names
  # over them are built by lumi lib with their own options (lib\win64\rtl, static.cfg); their sources on this path
  # would be recompiled here with the SC profile's
  Get-ChildItem $r -Recurse -Directory | Where-Object { $_.FullName.Substring($Root.Length) -notmatch '\\(Highlighters|res|lang|data|tools)(\\|$)' -and $_.FullName.Substring($Root.Length) -notmatch '\\rtl\\(sys|common|win|data|win32)(\\|$)' } | ForEach-Object FullName
}
# the IDE's open API from its one source (source\ide\api\*.json): IdeApiDefs.pas and api\README.md written again,
# the menu commands without a method warned (LUMI3001)
if ($Studio) {
  & python -I (Join-Path $Root 'source\ide\tools\gen-tools-api.py')
  if ($LASTEXITCODE -ne 0) { throw 'gen-tools-api failed' }
}
# the units already in the folder are kept: the compiler recompiles a changed one and those that depend on it. Not
# when they were made otherwise: by another compiler (its codegen is not in the ppu's checks), with or without
# -Packages, under another profile - the folder is emptied then (and with -Clean)
$PpcFile = Get-Item (Join-Path $Toolchain 'bin\x86_64-win64\ppcx64.exe')
$stampFile = Join-Path $Out 'build.stamp'
$optimization = if ($Unoptimized) { '-O-' } else { '-O3' }
$stamp = "$($PpcFile.FullName) $($PpcFile.Length) $($PpcFile.LastWriteTimeUtc.Ticks) packages=$Packages $optimization " +
  ((Get-Content (Join-Path $Root 'source\vcl\vcl.cfg')) -join ' ')
if ((Test-Path $Out) -and ($Clean -or -not (Test-Path $stampFile) -or ((Get-Content $stampFile -Raw).Trim() -ne $stamp))) {
  Remove-Item $Out -Recurse -Force
}
New-Item -ItemType Directory -Force $Out | Out-Null
Set-Content $stampFile $stamp -Encoding utf8
# lumiStudio's icon (MAINICON, source\ide\lumiStudio.ico): its .rc made a .res by the
# lumires beside it (the compiler finds a {$R} file only by its source; *.res is ignored by git)
if ([IO.Path]::GetFileNameWithoutExtension($Program) -eq 'lumiStudio') {
  $lumires = Join-Path $Root 'bin\lumires.exe'
  & $lumires (Join-Path $Root 'source\ide\lumiStudio.rc') -o (Join-Path $Root 'source\ide\lumiStudio.res')
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $Root 'source\ide\lumiStudio.res'))) { throw 'lumiStudio.res was not made' }
  # a new project's icon (IdeProject.AddDefaultIcon): there to be replaced, and a replaced one is kept
  $defaultIcon = Join-Path $Root 'bin\default.ico'
  if (-not (Test-Path $defaultIcon)) { Copy-Item (Join-Path $Root 'source\ide\res\default-app.ico') $defaultIcon }
  $defaultStyle = Join-Path $Root 'bin\default.css'
  if (-not (Test-Path $defaultStyle)) { Copy-Item (Join-Path $Root 'source\ide\res\default-app.css') $defaultStyle }
}
$paths = $dirs | ForEach-Object { "-Fu$_"; "-Fi$_" }
$profile = @(Get-Content (Join-Path $Root 'source\vcl\vcl.cfg') | Where-Object { $_ -and -not $_.StartsWith('#') }) + @($optimization)
if ($Packages) {
  # The platform's packages come from their ppus in lib\win64 (lumi lib): their sources stay off the path,
  # or the SC profile's options would recompile them here and the packages would not match.
  $Ppc = Join-Path $Toolchain 'bin\x86_64-win64\ppcx64.exe'
  # (source\vcl, system, net and data hold the platform's packages' units too: their ppus in lib\win64 come first)
  $pkgRoots = @('vcl', 'system', 'net', 'data', 'ToolsAPI', 'ide') | ForEach-Object { Join-Path $Root "source\$_" }
  $pkgRoots += Join-Path $Root 'tools\common'
  $pkgPaths = foreach ($r in $pkgRoots) {
    $r
    Get-ChildItem $r -Recurse -Directory | Where-Object { $_.FullName.Substring($Root.Length) -notmatch '\\(Highlighters|res|lang|data|tools)(\\|$)' } | ForEach-Object FullName
  }
  $lib = Join-Path $Root 'lib\win64'
  $common = @('-n', "@$(Join-Path $lib 'base.cfg')", "@$(Join-Path $Root 'platform.cfg')",
    "@$(Join-Path $lib 'packages.cfg')", "@$(Join-Path $Root 'source\net\net.cfg')") + $profile +
    # lib\win64 first (command-line paths are searched in their order): SC's sc and controls units are there
    # (lumi lib) and their sources beside the IDE's below - found first, they would be compiled again here
    @("-Fu$lib") + ($pkgPaths | ForEach-Object { "-Fu$_"; "-Fi$_" }) + @("-Fi$(Join-Path $Root 'source')", "-Fp$Out", "-FU$Out", "-FE$Out", '-vq')
  $studioPackages = @(
    @{ Name = 'idectrls'; File = 'source\ide\controls\idectrls.fpk'; Base = '17C000000' }) # its place is kept in lumi.pas (OtherPackages), as axpkg's below
  # the contained units in one compiler run, then each package: separate runs rebuild a shared unit
  # after another was compiled against it (docs\compiler-backlog.md)
  foreach ($p in $studioPackages) {
    $text = Get-Content (Join-Path $Root $p.File) -Raw
    $p.Contains = @([regex]::Matches([regex]::Match($text, 'contains([\s\S]*?);').Groups[1].Value, '([\w.]+)') | ForEach-Object { $_.Groups[1].Value })
  }
  $contained = $studioPackages | ForEach-Object { $_.Contains }
  # written when it changes: written again, it is compiled again
  $driver = Join-Path $Out 'studio_all.pas'
  $driverText = "unit studio_all;`n`ninterface`n`nuses`n$(($contained | ForEach-Object { "  $_" }) -join ",`n");`n`nimplementation`n`nend."
  if (-not (Test-Path $driver) -or ((Get-Content $driver -Raw).TrimEnd() -ne $driverText)) { Set-Content $driver $driverText -Encoding utf8 }
  $steps = @(, @{ What = 'units'; Args = @($driver) })
  $steps += $studioPackages | ForEach-Object { @{ What = $_.Name; Args = @("-WB$($_.Base)", (Join-Path $Root $_.File)); Package = $_ } }
  # the program: DWARF line information in lumiStudio.dbg (linked by .gnu_debuglink) and the line-info reader (-gl),
  # so the error window's call stack is file, line and routine. Not the SC packages: with -gw they do not link
  # (FPC_THREADVAR_RELOCATE undefined - docs\compiler-backlog.md)
  # every platform package whose units the IDE uses: a unit linked into the program instead has its registry twice - a
  # design package registers in the .fpl's copy, the IDE reads its own (vclx's property editors)
  $steps += @{ What = 'program'; Args = @(if ($Hints) { '-vh' }) + @('-gw', '-Xg', '-gl', '-FPrtlwin', '-FPrtl', '-FPrtlwinx', '-FPdbrtl', '-FPripgrep', '-FPnetbase', '-FPtlsbase', '-FPhttpbase', '-FPhttptls', '-FPhttpserver', '-FPnet', '-FPnettls', '-FPnethttp', '-FPnetserver', '-FPnetapiclient', '-FPvcl', '-FPvclctrls', '-FPvclgrid', '-FPvcldb', '-FPvcleditor', '-FPvcleditorcode', '-FPvcleditordiff', '-FPvcleditorsql', '-FPvcleditormd', '-FPvcleditordb', '-FPvclwebview', '-FPvclterminal', '-FPvclmermaid', '-FPvclboards', '-FPvcldock', '-FPvclx', '-FPvclinspector', '-FPvclapp', '-FPdesignide') + ($studioPackages | ForEach-Object { "-FP$($_.Name)" }) + @($Program) }
  # The platform's units come from lib\win64. One whose source changed after lumi lib is compiled again here, into $Out,
  # with the units built on it: other interfaces than the ones in the packages, and the compiler finds them first -
  # internal error 2026032615 at the first package, also after a lumi lib that put the library right. Such a copy is
  # deleted, and one this build makes says that the library is old.
  function Get-LibraryCopies {
    foreach ($copy in Get-ChildItem $Out -Filter *.ppu) {
      $original = @($lib, (Join-Path $lib 'rtl')) | ForEach-Object { Join-Path $_ $copy.Name } | Where-Object { Test-Path $_ } | Select-Object -First 1
      if (-not $original) { continue }
      # the checksums of a .ppu's header: its own, its interface's and its classes' and records'
      $marks = foreach ($file in $copy.FullName, $original) {
        $stream = [IO.File]::OpenRead($file)
        try { $header = [byte[]]::new(40); [void]$stream.Read($header, 0, 40) } finally { $stream.Dispose() }
        [Convert]::ToHexString($header, 20, 8) + [Convert]::ToHexString($header, 36, 4)
      }
      if ($marks[0] -ne $marks[1]) { $copy }
    }
  }
  function Remove-LibraryCopies($copies) {
    foreach ($copy in $copies) { Remove-Item $copy.FullName, ([IO.Path]::ChangeExtension($copy.FullName, '.o')) -Force -ErrorAction SilentlyContinue }
  }
  Remove-LibraryCopies (Get-LibraryCopies)
  $log = @()
  foreach ($step in $steps) {
    $stepStarted = Get-Date
    # a package not linked again when it is newer than its .fpk and its units (the units step made them)
    if ($step.Package) {
      $fpl = Get-Item (Join-Path $Out "$($step.What).fpl") -ErrorAction SilentlyContinue
      $inputs = @(Get-Item (Join-Path $Root $step.Package.File)) + @($step.Package.Contains | ForEach-Object { Get-Item (Join-Path $Out "$_.ppu") -ErrorAction SilentlyContinue })
      if ($fpl -and ($inputs.Count -eq $step.Package.Contains.Count + 1) -and
          -not ($inputs | Where-Object { $_.LastWriteTimeUtc -gt $fpl.LastWriteTimeUtc })) {
        if ($env:LUMI_BUILD_TIMES) { Write-Host "  [$($step.What)] up to date" }
        continue
      }
    }
    # LUMI_BUILD_ARGS=<folder>: each step's compiler arguments in <folder>\<step>.args (one a line), to run it again
    # by hand (a profiler, another compiler)
    if ($env:LUMI_BUILD_ARGS) { (@($common) + @($step.Args)) | Set-Content (Join-Path $env:LUMI_BUILD_ARGS "$($step.What).args") -Encoding utf8 }
    $log = & $Ppc @common @($step.Args) 2>&1 | ForEach-Object { "$_" }
    # LUMI_BUILD_TIMES=1: each step's time
    if ($env:LUMI_BUILD_TIMES) { Write-Host ("  [{0}] {1:N1} s" -f $step.What, ((Get-Date) - $stepStarted).TotalSeconds) }
    $copies = @(Get-LibraryCopies)
    if ($copies) {
      Remove-LibraryCopies $copies
      $newer = @($copies | ForEach-Object { $unit = $_; $pkgPaths | ForEach-Object { Get-Item (Join-Path $_ "$($unit.BaseName).pas") -ErrorAction SilentlyContinue } |
        Where-Object { $_.LastWriteTimeUtc -gt (Get-Item (Join-Path $lib $unit.Name) -ErrorAction SilentlyContinue).LastWriteTimeUtc } } | ForEach-Object BaseName | Sort-Object -Unique)
      if (-not $newer) { $newer = @($copies.BaseName) }
      throw "lib\win64 is older than the platform's sources ($(($newer | Select-Object -First 5) -join ', ')$(if ($newer.Count -gt 5) { ' ...' })): run bin\lumi.exe lib first"
    }
    if ($log | Select-String -Pattern '(Error|Fatal):') { $log = @("[$($step.What)] did not build") + $log; break }
  }
  if ($Hints) { $log | Select-String -Pattern 'Hint:' | ForEach-Object { $_.Line } }
} else {
  # statically, on the platform's RTL (lumi lib's static.cfg: the toolchain's product configuration without
  # its own RTL above System)
  $Ppc = Join-Path $Toolchain 'bin\x86_64-win64\ppcx64.exe'
  $log = & $Ppc -n "@$(Join-Path $Root 'lib\win64\static.cfg')" "@$(Join-Path $Root 'platform.cfg')" @profile @paths "-Fi$(Join-Path $Root 'source')" "-FU$Out" "-FE$Out" $Program 2>&1 | ForEach-Object { "$_" }
}
$errors = $log | Select-String -Pattern '(Error|Fatal):|did not build' | Select-Object -First 30 | ForEach-Object { $_.Line }
$exe = Join-Path $Out ([IO.Path]::GetFileNameWithoutExtension($Program) + '.exe')
if (-not (Test-Path $exe) -or $errors) {
  $errors
  throw "$([IO.Path]::GetFileName($Program)) did not build"
}
# its debug file without the symbol table and .debug_frame nothing reads
$dbg = [IO.Path]::ChangeExtension($exe, '.dbg')
$slimStarted = Get-Date
if (Test-Path $dbg) { & (Join-Path $Root 'bin\lumi.exe') dbg slim $dbg | Out-Null }
if ($env:LUMI_BUILD_TIMES) { Write-Host ("  [dbg slim] {0:N1} s" -f ((Get-Date) - $slimStarted).TotalSeconds) }

# the run-time data beside a program: SC's text (lang\<code>.lang + lang\ui\<code>.lang), the IDE's,
# the editor's syntax definitions

# a folder's files copied where they are missing or differ (size, time): copying all of them each build took
# longer than the compiler with nothing to compile
function Copy-Changed([string]$From, [string]$To) {
  $fromRoot = (Get-Item $From).FullName.TrimEnd('\')
  foreach ($file in Get-ChildItem $fromRoot -Recurse -File) {
    $target = Join-Path $To $file.FullName.Substring($fromRoot.Length + 1)
    $there = Get-Item -LiteralPath $target -ErrorAction SilentlyContinue
    if ($there -and ($there.Length -eq $file.Length) -and ($there.LastWriteTimeUtc -eq $file.LastWriteTimeUtc)) { continue }
    New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
    Copy-Item -LiteralPath $file.FullName $target -Force
  }
}

function Install-RuntimeData([string]$Dir) {
  $langOut = Join-Path $Dir 'data\lang'
  New-Item -ItemType Directory -Force $langOut | Out-Null
  $scLang = Join-Path $Root 'source\vcl\lang'
  foreach ($langFile in Get-ChildItem $scLang -Filter '*.lang') {
    $uiFile = Join-Path $scLang "ui\$($langFile.Name)"
    $merged = @(Get-Content $langFile.FullName -Encoding utf8) + $(if (Test-Path $uiFile) { Get-Content $uiFile -Encoding utf8 })
    [IO.File]::WriteAllLines((Join-Path $langOut $langFile.Name), [string[]]$merged, (New-Object Text.UTF8Encoding($false)))
  }
  Copy-Item (Join-Path $Root 'source\ide\data\lang\*') $langOut -Recurse -Force
  Copy-Item (Join-Path $Root 'source\ide\data\welcome.json') (Join-Path $Dir 'data\welcome.json') -Force
  Copy-Item (Join-Path $Root 'source\ide\data\templates.json') (Join-Path $Dir 'data\templates.json') -Force
  # File > New's project templates (a folder each, its template.json)
  Copy-Changed (Join-Path $Root 'source\ide\data\projects') (Join-Path $Dir 'data\projects')
  # the object repository's items (a folder each, its item.json)
  Copy-Changed (Join-Path $Root 'source\ide\data\repository') (Join-Path $Dir 'data\repository')
  # what AGENTS.md of a new project says, and what to do about each diagnostic
  Copy-Changed (Join-Path $Root 'source\ide\data\agents') (Join-Path $Dir 'data\agents')
  Copy-Item (Join-Path $Root 'source\ide\data\advice.json') (Join-Path $Dir 'data\advice.json') -Force
  # the project tree's icons and the component name prefixes
  Copy-Item (Join-Path $Root 'source\ide\data\icons.json') (Join-Path $Dir 'data\icons.json') -Force
  Copy-Item (Join-Path $Root 'source\ide\data\naming.json') (Join-Path $Dir 'data\naming.json') -Force
  # which highlighter a file's extension gets
  Copy-Item (Join-Path $Root 'source\ide\data\filetypes.json') (Join-Path $Dir 'data\filetypes.json') -Force
  # the Figma plugin that reads what Export to Figma writes
  Copy-Changed (Join-Path $Root 'source\ide\data\figma') (Join-Path $Dir 'data\figma')
  # the installer script lumi package fills in
  Copy-Changed (Join-Path $Root 'source\ide\data\installer') (Join-Path $Dir 'data\installer')
  # the keymaps Tools > Options offers beside Delphi's
  Copy-Changed (Join-Path $Root 'source\ide\data\keymaps') (Join-Path $Dir 'data\keymaps')
  # the looks an application can take (lumi style, File > New)
  Copy-Changed (Join-Path $Root 'source\ide\data\styles') (Join-Path $Dir 'data\styles')
  # lumi migrate's rules
  Copy-Changed (Join-Path $Root 'source\ide\data\migrate') (Join-Path $Dir 'data\migrate')
  # the words of the Korean screens (lumi terms, the language editor)
  Copy-Item (Join-Path $Root 'source\terms.ko.json') (Join-Path $Dir 'data\terms.ko.json') -Force
  # the phrases by domain (lumi phrases, Tools > Phrase Dictionary)
  Copy-Changed (Join-Path $Root 'source\terms') (Join-Path $Dir 'data\terms')
  Copy-Item (Join-Path $Root 'source\ide\data\ide.css') (Join-Path $Dir 'data\ide.css') -Force
  # what an earlier build copied for About's Acknowledgements (gone from the IDE; the document stays in docs)
  Remove-Item (Join-Path $Dir 'data\acknowledgements.md'), (Join-Path $langOut 'en\acknowledgements.md') -ErrorAction Ignore
  # the open-source licenses (tools\licenses\gen_licenses.py) in the install folder's licenses\: the tables
  # and the texts, for anyone to read beside the program
  $licensesOut = Join-Path $Dir 'licenses'
  New-Item -ItemType Directory -Force $licensesOut | Out-Null
  Copy-Item (Join-Path $Root 'docs\open-source-licenses*.md') $licensesOut -Force
  # a text whose library is gone must not stay: the installer takes this folder as it is
  Get-ChildItem $licensesOut -Filter '*.txt' | Where-Object { -not (Test-Path (Join-Path $Root "docs\licenses\$($_.Name)")) } | Remove-Item
  Copy-Item (Join-Path $Root 'docs\licenses\*.txt') $licensesOut -Force
  Copy-Item (Join-Path $Root 'source\ide\data\contributors.json') (Join-Path $Dir 'data\contributors.json') -Force
  # F1 on a Windows API name: its page (tools\win32gen writes the table)
  Copy-Item (Join-Path $Root 'source\rtl\win32\win32-docs.txt') (Join-Path $Dir 'data\win32-docs.txt') -Force
  # the compiler's warnings and hints (Project Options > Hints and Warnings; tools\gen-compiler-messages.py)
  Copy-Item (Join-Path $Root 'source\ide\data\compiler-messages.json') (Join-Path $Dir 'data\compiler-messages.json') -Force
  $highlighters = Join-Path $Dir 'Highlighters'
  # kept up to date (a new syntax definition, Lumi Form.json, has to reach a folder made before it)
  New-Item -ItemType Directory -Force $highlighters | Out-Null
  Copy-Changed (Join-Path $Root 'source\vcl\TextEditor\Highlighters') $highlighters
}

if ($Packages) {
  # the self-test's ActiveX package (tests\ole\pkg, its SHDocVw_TLB made by tests\ole\run.ps1): <out>\axpkg beside the program, built against
  # the packages of this build, on the same terms as the one above
  $axSource = Join-Path $Root 'tests\ole\pkg'
  if (Test-Path (Join-Path $axSource 'SHDocVw_TLB.pas')) {
    $axPkg = Join-Path $Out 'axpkg'
    $axFpl = Get-Item (Join-Path $axPkg 'axpkg.fpl') -ErrorAction SilentlyContinue
    $axNewest = @(Get-ChildItem $axSource -File) + @(Get-ChildItem (Join-Path $lib '*.fpl')) + @(Get-ChildItem (Join-Path $Out '*.fpl')) + @($PpcFile) |
      Sort-Object LastWriteTimeUtc | Select-Object -Last 1
    if (-not $axFpl -or ($axNewest.LastWriteTimeUtc -gt $axFpl.LastWriteTimeUtc)) {
      if (Test-Path $axPkg) { Remove-Item $axPkg -Recurse -Force }
      New-Item -ItemType Directory -Force $axPkg | Out-Null
      $axArgs = @('-n', "@$(Join-Path $lib 'base.cfg')", "@$(Join-Path $Root 'platform.cfg')", "@$(Join-Path $lib 'packages.cfg')",
        "-Fu$axSource", "-Fu$lib", "-Fi$(Join-Path $Root 'source')", "-FU$axPkg", "-FE$axPkg", '-vq')
      $axLog = @(& $Ppc @axArgs (Join-Path $axSource 'SHDocVw_TLB.pas') 2>&1) +
        @(& $Ppc @axArgs '-WB171000000' '-Xg' (Join-Path $axSource 'axpkg.fpk') 2>&1)
      if ($axLog | Select-String -Pattern '(Error|Fatal):') { $axLog | Select-String -Pattern '(Error|Fatal):' | Select-Object -First 5 | ForEach-Object { "axpkg: $($_.Line)" } }
    }
  }
}
if ($Studio) {
  New-Item -ItemType Directory -Force $Bin | Out-Null
  Copy-Item $exe $StudioExe -Force
  # its line information (the error window's call stack): beside it, as its .gnu_debuglink names it
  $dbg = [IO.Path]::ChangeExtension($exe, '.dbg')
  if (Test-Path $dbg) { Copy-Item $dbg (Join-Path $Bin 'lumiStudio.dbg') -Force }
  # bin is the IDE's home: its own packages go there (the platform's and the native libraries the SC
  # packages load are put there by lumi lib)
  if ($Packages) {
    Copy-Item (Join-Path $Out '*.fpl') $Bin -Force
    if (Test-Path (Join-Path $Out 'axpkg')) { Copy-Item (Join-Path $Out 'axpkg') $Bin -Recurse -Force }
    # the self-test's package for Component > Install Packages (tests\designpkg): built into out\designpkg,
    # never into bin (it is installed from there and removed again)
    $testPkg = Join-Path $Root 'out\designpkg'
    # made again only when its sources, the platform's packages under it (the library's and the ones just built) or the
    # compiler are newer than it
    $testFpl = Get-Item (Join-Path $testPkg 'checkpkg.fpl') -ErrorAction SilentlyContinue
    $newest = @(Get-ChildItem (Join-Path $Root 'tests\designpkg') -File) + @(Get-ChildItem (Join-Path $lib '*.fpl')) + @(Get-ChildItem (Join-Path $Out '*.fpl')) + @($PpcFile) |
      Sort-Object LastWriteTimeUtc | Select-Object -Last 1
    if (-not $testFpl -or ($newest.LastWriteTimeUtc -gt $testFpl.LastWriteTimeUtc)) {
      if (Test-Path $testPkg) { Remove-Item $testPkg -Recurse -Force }
      New-Item -ItemType Directory -Force $testPkg | Out-Null
      $pkgArgs = @('-n', "@$(Join-Path $lib 'base.cfg')", "@$(Join-Path $Root 'platform.cfg')", "@$(Join-Path $lib 'packages.cfg')",
        "-Fu$(Join-Path $Root 'tests\designpkg')", "-Fu$lib", "-Fi$(Join-Path $Root 'source')", "-FU$testPkg", "-FE$testPkg", '-vq')
      $pkgLog = @(& $Ppc @pkgArgs (Join-Path $Root 'tests\designpkg\CheckLamp.pas') 2>&1) +
        @(& $Ppc @pkgArgs '-WB170000000' '-Xg' (Join-Path $Root 'tests\designpkg\checkpkg.fpk') 2>&1)
      if ($pkgLog | Select-String -Pattern '(Error|Fatal):') { $pkgLog | Select-String -Pattern '(Error|Fatal):' | Select-Object -First 5 | ForEach-Object { "designpkg: $($_.Line)" } }
    }
  }
  # a library that is the same is left alone: a program running on bin (a sample open while the IDE is built) holds it,
  # and the copy stopped the build before the runtime data
  # with lumiUPX.exe (third_party\src\upx), which lumi build packs programs with
  foreach ($native in Get-ChildItem (Join-Path $Root 'third_party\win64\*') -Include '*.dll', 'lumiUPX.exe') {
    $placed = Join-Path $Bin $native.Name
    if ((Test-Path $placed) -and ((Get-FileHash $placed).Hash -eq (Get-FileHash $native.FullName).Hash)) { continue }
    Copy-Item $native.FullName $placed -Force
  }
  # the icons TImageList's editor searches (dclvcltabler)
  New-Item -ItemType Directory -Force (Join-Path $Bin 'data') | Out-Null
  Copy-Item (Join-Path $Root 'third_party\tabler-icons\tabler-icons.db') (Join-Path $Bin 'data') -Force
  # the same search on its own (tools\lumiicons), beside the IDE
  # linked anew each time: a change in a platform unit alone did not relink it
  Remove-Item -Recurse -Force -ErrorAction SilentlyContinue (Join-Path $Root 'tools\lumiicons\out')
  $env:LUMI_TOOLCHAIN = $Toolchain
  $iconsLog = & (Join-Path $Root 'bin\lumi.exe') build (Join-Path $Root 'tools\lumiicons\lumiIcons.lumiproj') 2>&1 | ForEach-Object { "$_" }
  if ($LASTEXITCODE -ne 0) {
    $iconsLog | Select-String 'error|fatal' | ForEach-Object { "  $_" }
    throw 'lumiIcons did not compile'
  }
  Copy-Item (Join-Path $Root 'tools\lumiicons\out\debug\lumiIcons.exe') $Bin -Force
  Install-RuntimeData $Bin
  # the experts (source\Experts\README.md): each folder there with a project of its own name, into bin\experts\<name>,
  # its texts beside it. One more folder is one more expert
  if ($Packages) {
    $expertsOut = Join-Path $Bin 'experts'
    $experts = @(Get-ChildItem (Join-Path $Root 'source\Experts') -Directory | Where-Object { Test-Path (Join-Path $_.FullName "$($_.Name).lumiproj") })
    $failed = @($experts | ForEach-Object -ThrottleLimit 4 -Parallel {
      $log = & (Join-Path $using:Root 'bin\lumi.exe') build (Join-Path $_.FullName "$($_.Name).lumiproj") 2>&1 | ForEach-Object { "$_" }
      if ($LASTEXITCODE -ne 0) { "$($_.Name):"; $log | Select-String 'error|fatal' | Select-Object -First 10 | ForEach-Object { "  $_" } }
    })
    if ($failed) { $failed; throw 'an expert did not build' }
    foreach ($expert in $experts) {
      $to = Join-Path $expertsOut $expert.Name
      New-Item -ItemType Directory -Force $to | Out-Null
      Copy-Item (Join-Path $Root "out\experts\$($expert.Name)\$($expert.Name).fpl") $to -Force
      if (Test-Path (Join-Path $expert.FullName 'lang')) { Copy-Changed (Join-Path $expert.FullName 'lang') (Join-Path $to 'lang') }
    }
    # one that is not made here: someone's own, or its source is gone. The IDE loads it all the same
    Get-ChildItem $expertsOut -Directory -ErrorAction Ignore | Where-Object { $experts.Name -notcontains $_.Name } |
      ForEach-Object { "experts: bin\experts\$($_.Name) is not made by this build" }
  }
  # the help's pages (Help Documents). They need a connection the first time: without one the IDE is built all the same
  try { & (Join-Path $Root 'build-help.ps1') } catch { "help: not made - $_" }
  "built: $StudioExe"
  if (-not $NoLaunch) {
    Start-Process -FilePath $StudioExe -WorkingDirectory $Bin
  }
} else {
  # a sample runs on bin's packages and native libraries (bin first on its path): none are copied beside it,
  # that is for a distribution
  Install-RuntimeData $Out
  "built: $exe"
}
