<#
.SYNOPSIS
Builds an application and its launcher, packs them as a release's asset and, with -Upload, publishes it: as a GitHub
release, on the publisher's own server, or both - wherever the launcher looks (its Repository and Server).
.DESCRIPTION
The version is the application project's versionInfo.version; what goes into the archive is in launcher\publish.json.
The archive serves both a first download (unpack it and start the launcher) and every update. With an "installer"
section in publish.json (id, publisher) an installer is made too; that needs Inno Setup 6. With "keepReleases": n only
the newest n releases of this application stay on GitHub; their tags stay all. "prepare" names a script of the project that
makes files of the program that the build does not.

A program on runtime packages ("runtimePackages": true), or "dist": true in publish.json, is packed with the packages and
libraries it runs on (lumi package --dist); "files" are then what that leaves out.

For a launcher with a Server the folder out\release\server is made: the list of releases under the name the launcher
asks for, and the archive beside it. That is all the server needs, and any web server that hands out files will do.
-Upload puts it there as publish.json says:
    "server": { "copyTo": "\\\\host\\share\\myapp" }                       a folder the web server hands out
    "server": { "command": "rclone copy {folder} remote:bucket/myapp" }  any command; {folder} {list} {version}
and "page" there is the address of a page about the release, for the card's link.
.EXAMPLE
pwsh publish.ps1 ..\..\..\samples\lumiZip
pwsh publish.ps1 ..\..\..\samples\lumiZip -Upload -NotesFile notes.md
#>
param(
    [Parameter(Mandatory)][string]$Project,
    [switch]$Upload,
    [string]$NotesFile,
    # an installer for tests: it registers nothing
    [switch]$TrialInstaller,
    # of launchertool keygen; needed when the launcher has a public key
    [string]$KeyFile = $env:LUMI_UPDATE_KEY,
    [string]$Lumi = (Join-Path $PSScriptRoot '..\..\bin\lumi.exe')
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
function Invoke-Native([string]$What, [scriptblock]$Command) {
    $output = & $Command 2>&1 | Out-String
    if ($LASTEXITCODE) { throw "$What failed:`n$output" }
    $output.Trim()
}

$Project = (Resolve-Path $Project).Path
$folder = Join-Path $Project 'launcher'
$projectFile = (Get-ChildItem $Project -Filter *.lumiproj | Select-Object -First 1).FullName
$settings = Get-Content $projectFile -Raw | ConvertFrom-Json
$version = $settings.versionInfo.version
if ($version -notmatch '^\d+(\.\d+){1,3}$') { throw "versionInfo.version in $projectFile is to be like 1.2.0, not '$version'" }

Invoke-Native 'building the application' { & $Lumi build $Project } | Out-Null
Invoke-Native 'building the launcher' { & $Lumi build $folder } | Out-Null
$launcherFile = @(Get-ChildItem (Join-Path $Project 'out\launcher') -Filter *.exe)
if ($launcherFile.Count -ne 1) { throw "one program expected in $Project\out\launcher" }

# the launcher says what it will look for: nothing here can differ from it
$infoFile = Join-Path $Project 'out\launcher\info.json'
Start-Process $launcherFile[0] "--launcher-info=`"$infoFile`"" -Wait
$info = Get-Content $infoFile -Raw | ConvertFrom-Json
Remove-Item $infoFile
if ($info.problem) { throw "the launcher can take no release: $($info.problem)" }
$tag = $info.tagPrefix + $version
$assetName = "$($info.assetPrefix)-$version.zip"

$release = Join-Path $Project 'out\release'
$stage = Join-Path $release 'stage'
if (Test-Path $stage) { Remove-Item $stage -Recurse }
New-Item -ItemType Directory (Join-Path $stage 'app') -Force | Out-Null
$output = Join-Path $Project ($settings.outputDir ?? 'out')
$publish = Get-Content (Join-Path $folder 'publish.json') -Raw | ConvertFrom-Json
if ($publish.prepare) {
    $script = Join-Path $Project $publish.prepare
    Invoke-Native $publish.prepare { pwsh -NoProfile -File $script } | Out-Null
}
$configuration = $settings.configuration
$onPackages = if ($configuration -and $null -ne $settings.configurations.$configuration.runtimePackages) {
    $settings.configurations.$configuration.runtimePackages } else { [bool]$settings.runtimePackages }
if ($onPackages -or $publish.dist) {
    # the program does not run on its own files alone: the packages and libraries it loads come from lumiStudio's bin
    $made = Invoke-Native 'gathering what the program runs on' { & $Lumi package $Project --dist --json } | ConvertFrom-Json
    Copy-Item (Join-Path $made.package.dist '*') (Join-Path $stage 'app') -Recurse -Force
}
foreach ($file in $publish.files) {
    Copy-Item (Join-Path $output $file) (Join-Path $stage 'app') -Recurse -Force
}
if (-not (Test-Path (Join-Path $stage "app\$($info.exeName)"))) { throw "publish.json does not name $($info.exeName)" }
@{ version = $version } | ConvertTo-Json -Compress |
    Set-Content (Join-Path $stage 'app\release.json') -Encoding utf8NoBOM -NoNewline
Copy-Item $launcherFile[0] (Join-Path $stage $info.exeName)

$asset = Join-Path $release $assetName
if (Test-Path $asset) { Remove-Item $asset }
[IO.Compression.ZipFile]::CreateFromDirectory($stage, $asset, 'Optimal', $false)
$assets = @($asset)
if ($publish.installer) {
    if ($Upload -and $TrialInstaller) { throw 'an installer for tests is not for a release' }
    $iscc = @($env:LUMI_ISCC, "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if (-not $iscc) { throw 'the installer needs Inno Setup 6 (ISCC.exe); LUMI_ISCC says where it is' }
    if ($publish.installer.id -notmatch '^[\w.-]+$') { throw 'publish.json: installer.id is to be a name that never changes' }
    $setupName = "$($info.assetPrefix)-setup-$version" + $(if ($TrialInstaller) { '-trial' })
    $defines = @("/DAppName=$($info.title)", "/DAppId=$($publish.installer.id)", "/DAppVersion=$version",
        "/DPublisher=$($publish.installer.publisher ?? $info.title)", "/DExeName=$($info.exeName)", "/DStageDir=$stage",
        "/DOutputDir=$release", "/DOutputName=$setupName")
    if ($settings.icon) { $defines += "/DIconFile=$(Join-Path $Project $settings.icon)" }
    $custom = Join-Path $folder 'installer.iss'
    if (Test-Path $custom) { $defines += "/DCustom=$custom" }
    if ($TrialInstaller) { $defines += '/DTrial' }
    Invoke-Native 'the installer' { & $iscc /Q @defines (Join-Path $PSScriptRoot 'installer.iss') } | Out-Null
    $assets += Join-Path $release "$setupName.exe"
}
Remove-Item $stage -Recurse
if ($info.publicKey) {
    if (-not $KeyFile) { throw 'the launcher asks for signed releases: -KeyFile or LUMI_UPDATE_KEY' }
    $tool = Join-Path $PSScriptRoot 'bin\launchertool.exe'
    if (-not (Test-Path $tool)) { Invoke-Native 'building launchertool' { & $Lumi build (Join-Path $PSScriptRoot 'tool') } | Out-Null }
    Invoke-Native 'signing' { & $tool sign $KeyFile $asset } | Out-Null
    Invoke-Native 'the key is not that of the launcher; the check' { & $tool verify $info.publicKey $asset } | Out-Null
    $assets += "$asset.sig"
}
foreach ($file in $assets) { Write-Host ('{0}  {1:n1} MB' -f $file, ((Get-Item $file).Length / 1MB)) }

if ($info.server) {
    # the publisher's own server: the list and what it names, as they are to lie there. The signature is in the list
    $listName = ([uri]$info.server).Segments[-1]
    if ($listName -notmatch '^[\w.-]+$') { throw "the launcher's Server is to end with the name of the list, not '$listName'" }
    $serverFolder = Join-Path $release 'server'
    if (Test-Path $serverFolder) { Remove-Item $serverFolder -Recurse }
    New-Item -ItemType Directory $serverFolder | Out-Null
    $assets | Where-Object { $_ -notlike '*.sig' } | Copy-Item -Destination $serverFolder
    $entry = [ordered]@{ version = $version; file = $assetName; size = (Get-Item $asset).Length
        sha256 = (Get-FileHash $asset -Algorithm SHA256).Hash.ToLower()
        signature = (Get-Content "$asset.sig" -Raw).Trim()
        published = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
        notes = if ($NotesFile) { Get-Content (Resolve-Path $NotesFile).Path -Raw } else { '' } }
    if ($publish.server.page) { $entry.page = $publish.server.page }
    [ordered]@{ format = 1; releases = @($entry) } | ConvertTo-Json -Depth 4 |
        Set-Content (Join-Path $serverFolder $listName) -Encoding utf8NoBOM
    Write-Host "$serverFolder  for $($info.server)"
}

if (-not $Upload) {
    $places = @($(if ($info.repository) { "$tag of $($info.repository)" }), $(if ($info.server) { $info.server })) | Where-Object { $_ }
    Write-Host "not uploaded; with -Upload it becomes $($places -join ' and ')"
    return
}
if ($info.server) {
    $target = $publish.server
    if (-not $target.copyTo -and -not $target.command) {
        throw 'publish.json: "server" is to say how the files get there, "copyTo" (a folder) or "command"'
    }
    if ($target.copyTo) {
        $copyTo = [Environment]::ExpandEnvironmentVariables($target.copyTo)
        if (-not (Test-Path $copyTo -PathType Container)) { throw "publish.json: server.copyTo is not a folder: $copyTo" }
        if (Test-Path (Join-Path $copyTo $assetName)) { throw "$assetName is there already: raise versionInfo.version" }
    }
}
if ($info.repository) {
    Push-Location $Project
    try {
        if (git status --porcelain -- .) { throw 'the project has changes that are not committed' }
        $commit = Invoke-Native 'git' { git rev-parse HEAD }
        if (-not (git branch -r --contains $commit)) { throw 'the commit is not pushed' }
        gh release view $tag -R $info.repository *> $null
        if ($LASTEXITCODE -eq 0) { throw "$tag is there already: raise versionInfo.version" }
        $notes = if ($NotesFile) { @('--notes-file', (Resolve-Path $NotesFile).Path) } else { @('--generate-notes') }
        # a draft until every file is there: launchers do not see drafts
        Invoke-Native 'the release' { gh release create $tag @assets -R $info.repository --target $commit --title "$($info.title) $version" --draft @notes } | Out-Null
        Invoke-Native 'publishing the release' { gh release edit $tag -R $info.repository --draft=false }
        if ($publish.keepReleases -ge 1) {
            # a repository may hold the releases of other applications: only this one's tags count
            $list = Invoke-Native 'listing the releases' { gh release list -R $info.repository --limit 200 --json 'tagName,isDraft,isPrerelease' }
            $older = @($list | ConvertFrom-Json) | Where-Object {
                -not $_.isDraft -and -not $_.isPrerelease -and $_.tagName -cmatch ('^' + [regex]::Escape($info.tagPrefix) + '\d+(\.\d+){1,3}$')
            } | Sort-Object { [version]$_.tagName.Substring($info.tagPrefix.Length) } -Descending | Select-Object -Skip $publish.keepReleases
            foreach ($release in $older) {
                Invoke-Native "removing $($release.tagName)" { gh release delete $release.tagName -R $info.repository --yes } | Out-Null
                Write-Host "removed the release $($release.tagName)"
            }
        }
    }
    finally { Pop-Location }
}
if ($info.server) {
    if ($target.copyTo) {
        # the list last and in one step: no launcher reads a list whose archive is not there yet, or half a list
        Get-ChildItem $serverFolder -File | Where-Object Name -ne $listName | Copy-Item -Destination $copyTo
        Copy-Item (Join-Path $serverFolder $listName) (Join-Path $copyTo "$listName.new")
        Move-Item (Join-Path $copyTo "$listName.new") (Join-Path $copyTo $listName) -Force
        if ($publish.keepReleases -ge 1) {
            # only this application's archives and installers; the list names the newest alone
            $pattern = '^' + [regex]::Escape($info.assetPrefix) + '-(setup-)?(\d+(\.\d+){1,3})\.(zip|exe)$'
            $versions = Get-ChildItem $copyTo -File | Where-Object Name -cmatch $pattern |
                Group-Object { [version]([regex]::Match($_.Name, $pattern).Groups[2].Value) } | Sort-Object { $_.Values[0] } -Descending
            foreach ($older in $versions | Select-Object -Skip $publish.keepReleases) {
                $older.Group | Remove-Item
                Write-Host "removed $($older.Name) from $copyTo"
            }
        }
        Write-Host "copied to $copyTo"
    }
    else {
        $command = $target.command.Replace('{folder}', $serverFolder).Replace('{list}', $listName).Replace('{version}', $version)
        Invoke-Native 'the upload command' { pwsh -NoProfile -Command $command } | Write-Host
    }
}
