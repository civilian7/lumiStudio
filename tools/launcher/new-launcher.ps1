<#
.SYNOPSIS
Gives an application a launcher: <project>\launcher with its few lines, its project and publish.json.
.EXAMPLE
pwsh new-launcher.ps1 ..\..\..\samples\lumiZip -Repository owner/repo
pwsh new-launcher.ps1 ..\..\..\samples\lumiZip -Repository owner/samples -TagPrefix lumizip-v -Files lumiarc.dll, Highlighters
pwsh new-launcher.ps1 ..\..\..\myapp -Server https://example.com/myapp/releases.json -PublicKey <launchertool keygen>
#>
param(
    [Parameter(Mandatory)][string]$Project,
    # where the releases are: a GitHub repository (owner/name), the list on a server of your own, or both
    [ValidatePattern('^([\w.-]+/[\w.-]+)?$')][string]$Repository = '',
    [ValidatePattern('^(https://\S+/[\w.-]+)?$')][string]$Server = '',
    [string]$TagPrefix = 'v',
    # beside the program in its output folder: files and folders that belong to it
    [string[]]$Files = @(),
    # what launchertool keygen printed; a server is not asked without it
    [string]$PublicKey = ''
)
$ErrorActionPreference = 'Stop'
if (-not $Repository -and -not $Server) { throw '-Repository owner/name, -Server https://.../list.json, or both' }
if ($Server -and -not $PublicKey) { throw 'a server needs -PublicKey: launchertool keygen <key file> prints it' }
$Project = (Resolve-Path $Project).Path
$file = @(Get-ChildItem $Project -Filter *.lumiproj)
if ($file.Count -ne 1) { throw "one .lumiproj expected in $Project" }
$settings = Get-Content $file[0] -Raw | ConvertFrom-Json
$name = $file[0].BaseName
$title = $settings.title ?? $name
$target = Join-Path $Project 'launcher'
if (Test-Path $target) { throw "$target exists already" }
if ($title.Contains("'")) { throw 'a title without quotation marks, please' }

New-Item -ItemType Directory $target | Out-Null
$source = [IO.Path]::GetRelativePath($target, (Join-Path $PSScriptRoot 'src')).Replace('\', '/')
$key = if ($PublicKey) { "`n  Settings.PublicKey := '$PublicKey';" } else { '' }
$from = (@($(if ($Repository) { "  Settings.Repository := '$Repository';" }), $(if ($Server) { "  Settings.Server := '$Server';" })) | Where-Object { $_ }) -join "`n"
@"
program ${name}Launcher;

{`$APPTYPE GUI}

uses
  Launcher;

begin
  var Settings: TLauncherSettings;
  Settings.Title := '$title';
  Settings.ExeName := '$name.exe';
$from
  Settings.TagPrefix := '$TagPrefix';
  Settings.AssetPrefix := '$name';$key
  RunLauncher(Settings);
end.
"@ | Set-Content (Join-Path $target "${name}Launcher.fpr") -Encoding utf8NoBOM

$launcher = [ordered]@{ paths = @($source); main = "${name}Launcher.fpr"; title = $title; appType = 'gui'
    optimize = $true; optimization = 2; stripSymbols = $true; runtimePackages = $false; outputDir = '../out/launcher' }
if ($settings.icon) { $launcher.icon = '../' + $settings.icon.Replace('\', '/') }
$launcher | ConvertTo-Json | Set-Content (Join-Path $target "${name}Launcher.lumiproj") -Encoding utf8NoBOM
# pwsh -File hands a list over as one text
[ordered]@{ files = @("$name.exe") + @($Files | ForEach-Object { $_ -split ',' } | ForEach-Object Trim | Where-Object { $_ }) } | ConvertTo-Json |
    Set-Content (Join-Path $target 'publish.json') -Encoding utf8NoBOM
if (-not $settings.versionInfo.version) { Write-Warning "$($file[0].Name) has no versionInfo.version: publish.ps1 needs it" }
Get-ChildItem $target | ForEach-Object FullName
