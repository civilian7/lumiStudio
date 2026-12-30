# The icon explorer for people without lumi: the program, what it runs on, the icons and the licenses, as a ZIP.
#
#   .\tools\lumiicons\dist.ps1        -> out\dist\lumiIcons-<version>.zip
#
# Run build-studio.ps1 first (bin\lumi.exe and the platform it builds against).
$ErrorActionPreference = 'Stop'
$Root = Split-Path (Split-Path $PSScriptRoot)
$Project = Join-Path $PSScriptRoot 'lumiIcons.lumiproj'
$Version = (Get-Content $Project -Raw -Encoding UTF8 | ConvertFrom-Json).versionInfo.version
$Built = Join-Path $PSScriptRoot 'out'

Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Built
& (Join-Path $Root 'bin\lumi.exe') package $PSScriptRoot --dist
if ($LASTEXITCODE -ne 0) { throw 'lumiIcons was not packaged' }

$Out = Join-Path $Root 'out\dist'
$Folder = Join-Path $Out 'lumiIcons'
$Zip = Join-Path $Out "lumiIcons-$Version.zip"
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Folder, $Zip
New-Item -ItemType Directory -Force (Join-Path $Folder 'data'), (Join-Path $Folder 'licenses') | Out-Null
Copy-Item (Join-Path $Built 'dist\*') $Folder -Recurse
Copy-Item (Join-Path $Root 'third_party\tabler-icons\tabler-icons.db') (Join-Path $Folder 'data')
foreach ($Name in 'tabler-icons', 'sqlite', 'sqlite3mc', 'sqlite-vec', 'fpc-rtl', 'fpc-rtl-lgpl', 'jsondataobjects', 'thorvg', 'zlib-ng') {
  Copy-Item (Join-Path $Root "docs\licenses\$Name.txt") (Join-Path $Folder 'licenses')
}
Compress-Archive -Path $Folder -DestinationPath $Zip
"$Zip ($([math]::Round((Get-Item $Zip).Length / 1MB, 1)) MB)"
