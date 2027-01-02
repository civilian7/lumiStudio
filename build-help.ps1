param(
  # made again although nothing changed
  [switch]$Force
)
# The help documents (help\*.md, help\<language>\*.md) made into web pages with MkDocs: bin\help\<language>, what the IDE's
# Help Documents window shows. A language is made when tools\help has its <language>.yml; documents it lacks are in English. MkDocs and its theme (tools\help\requirements.txt: exact versions, checked by their hashes)
# go into out\help\venv the first time - that needs a connection, and uv or Python.
# build-studio.ps1 runs it; it takes a few seconds, and nothing when the documents are the ones made before.
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$Tools = Join-Path $Root 'tools\help'
$Work = Join-Path $Root 'out\help'
$Site = Join-Path $Root 'bin\help'
$Venv = Join-Path $Work 'venv'
$Python = Join-Path $Venv 'Scripts\python.exe'

$Logo = Join-Path $Root 'source\ide\lumiStudio.ico'
$Inputs = @((Get-Item $Logo)) + @(Get-ChildItem (Join-Path $Root 'help') -Recurse -File) + @(Get-ChildItem $Tools -Recurse -File) + @(Get-Item $PSCommandPath)
$Key = ($Inputs | Sort-Object FullName | ForEach-Object { $_.FullName.Substring($Root.Length) + ' ' + (Get-FileHash $_.FullName).Hash }) -join "`n"
$KeyFile = Join-Path $Work 'site.key'
$Made = (Test-Path (Join-Path $Site 'ko\index.html')) -and (Test-Path (Join-Path $Site 'en\index.html'))
if (-not $Force -and $Made -and (Test-Path $KeyFile) -and ((Get-Content $KeyFile -Raw) -eq $Key)) { 'help: up to date'; return }
New-Item -ItemType Directory -Force $Work | Out-Null

# the tools, again when their versions change
$Requirements = Join-Path $Tools 'requirements.txt'
$Installed = Join-Path $Venv 'requirements.txt'
if (-not (Test-Path $Installed) -or ((Get-FileHash $Installed).Hash -ne (Get-FileHash $Requirements).Hash)) {
  if (Test-Path $Venv) { Remove-Item $Venv -Recurse -Force }
  if (Get-Command uv -ErrorAction Ignore) {
    & uv venv $Venv --python 3.12 --quiet
    if ($LASTEXITCODE -ne 0) { throw 'uv made no Python environment for the help' }
    & uv pip install --python $Python --require-hashes --link-mode copy --quiet -r $Requirements
  } elseif (Get-Command python -ErrorAction Ignore) {
    & python -m venv $Venv
    if ($LASTEXITCODE -ne 0) { throw 'python made no environment for the help' }
    & $Python -m pip install --require-hashes --quiet --disable-pip-version-check -r $Requirements
  } else { throw 'the help needs uv or Python to be made (https://docs.astral.sh/uv)' }
  if ($LASTEXITCODE -ne 0) { throw 'MkDocs was not installed' }
  Copy-Item $Requirements $Installed
}

$env:NO_MKDOCS_2_WARNING = '1'
# a document in Korean with no English one would stand in Korean in every other language's help
$Korean = @(Get-ChildItem (Join-Path $Root 'help\*.md') | Where-Object {
  $Text = Get-Content $_.FullName -Raw -Encoding utf8
  -not (Test-Path (Join-Path $Root "help\en\$($_.Name)")) -and ([regex]::Matches($Text, '[\uAC00-\uD7A3]').Count -gt $Text.Length / 50) })
if ($Korean) { throw "no English in help\en: $($Korean.Name -join ', ')" }

$Languages = @(Get-ChildItem (Join-Path $Tools '*.yml') | Where-Object { $_.BaseName -ne 'base' } | ForEach-Object BaseName)
foreach ($Language in $Languages) {
  # the documents of the language; one it does not have is the English one (help\*.md: Korean, and what is English only)
  $Source = Join-Path $Work "src\$Language"
  if (Test-Path $Source) { Remove-Item $Source -Recurse -Force }
  New-Item -ItemType Directory -Force (Join-Path $Source 'assets') | Out-Null
  Copy-Item (Join-Path $Root 'help\*.md') $Source
  if ($Language -ne 'ko') {
    foreach ($From in 'en', $Language) { Copy-Item (Join-Path $Root "help\$From\*.md") $Source -Force }
  }
  Copy-Item (Join-Path $Tools 'assets\*') (Join-Path $Source 'assets')
  Copy-Item $Logo (Join-Path $Source 'assets')
  foreach ($File in 'base.yml', "$Language.yml") { Copy-Item (Join-Path $Tools $File) $Work -Force }
  Add-Content (Join-Path $Work "$Language.yml") "docs_dir: src/$Language`nsite_dir: site/$Language"
  $Log = @(& $Python -B -m mkdocs build --strict --quiet --clean -f (Join-Path $Work "$Language.yml") 2>&1 | ForEach-Object { "$_" })
  if ($LASTEXITCODE -ne 0) { $Log; throw "the $Language help was not made" }
  # not needed to read it: the scripts' debugging maps, the search's other languages, the site's map for search engines
  $Pages = Join-Path $Work "site\$Language"
  Get-ChildItem $Pages -Recurse -File | Where-Object { $_.Name -like '*.map' -or $_.Name -like 'sitemap.xml*' -or
    $_.Name -in 'tinyseg.js', 'wordcut.js' -or
    ($_.DirectoryName -like '*\lunr\min' -and $_.Name -notin 'lunr.ko.min.js', 'lunr.multi.min.js', 'lunr.stemmer.support.min.js') } | Remove-Item
}
New-Item -ItemType Directory -Force $Site | Out-Null
& robocopy (Join-Path $Work 'site') $Site /MIR /NFL /NDL /NJH /NJS /NP /R:2 /W:1 | Out-Null
if ($LASTEXITCODE -ge 8) { throw "the help was not copied to $Site" }
$global:LASTEXITCODE = 0
Set-Content $KeyFile $Key -NoNewline -Encoding utf8
"help: $((Get-ChildItem $Site -Recurse -Filter *.html).Count) pages in $Site"
