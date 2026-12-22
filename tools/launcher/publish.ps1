<#
.SYNOPSIS
Builds an application and its launcher, packs them as a release's asset and, with -Upload, makes the GitHub release.
.DESCRIPTION
The version is the application project's versionInfo.version; what goes into the archive is in launcher\publish.json.
The archive serves both a first download (unpack it and start the launcher) and every update. With an "installer"
section in publish.json (id, publisher) an installer is made too; that needs Inno Setup 6. With "keepReleases": n only
the newest n releases of this application stay on GitHub; their tags stay all. "prepare" names a script of the project that
makes files of the program that the build does not.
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
$infoFile = New-TemporaryFile
Start-Process $launcherFile[0] "--launcher-info=`"$infoFile`"" -Wait
$info = Get-Content $infoFile -Raw | ConvertFrom-Json
Remove-Item $infoFile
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
foreach ($file in $publish.files) {
    Copy-Item (Join-Path $output $file) (Join-Path $stage 'app') -Recurse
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

if (-not $Upload) {
    Write-Host "not uploaded; with -Upload it becomes $tag of $($info.repository)"
    return
}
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
