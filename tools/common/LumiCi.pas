unit LumiCi;

(* lumi ci init: a GitHub Actions workflow for the projects of a repository. The runner installs the lumi release of
  this version, then each step is a command a user can type: build, tests, package. A pushed tag v* makes a draft
  release with the installers. The file is the user's from then on: it is written once, not kept in step. *)

interface

type
  TCiProjectKind = (cpProgram, cpTests, cpService);

  TCiProject = record
    { the project's folder from the repository's, with / ('.': the repository's own) }
    Folder: string;
    Name: string;
    Kind: TCiProjectKind;
    { a program, not a package: lumi package makes an installer of it }
    Installable: Boolean;
    { the project signs what it packages: the certificate is not on a runner }
    Signs: Boolean;
  end;

{ the repository AFolder is in: the nearest folder with .git from it up, else AFolder itself }
function RepositoryOf(const AFolder: string): string;

{ the projects in AFolder and below, by folder; build output and hidden folders are not looked at }
function CiProjectsIn(const AFolder, ARepository: string): TArray<TCiProject>;

{ .github\workflows\lumi.yml of the repository }
function WorkflowFileOf(const ARepository: string): string;

{ the workflow's text; AVersion the lumi release the runner installs }
function WorkflowText(const AProjects: TArray<TCiProject>; const AVersion: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, LumiProjectFile;
{$ENDREGION}

const
  ReleaseRepository = 'civilian7/lumiStudio';

function RepositoryOf(const AFolder: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(AFolder);
  var Folder := Result;
  while Folder <> '' do
  begin
    { a folder, or a file in a worktree and a submodule }
    var GitName := IncludeTrailingPathDelimiter(Folder) + '.git';
    if DirectoryExists(GitName) or FileExists(GitName) then
      Exit(Folder);
    var Parent := ExtractFileDir(Folder);
    if Parent = Folder then
      Break;
    Folder := Parent;
  end;
end;

function ReadProject(const AFolder, ARepository: string): TCiProject;
begin
  Result := Default(TCiProject);
  Result.Name := ProjectNameOf(AFolder);
  Result.Folder := ExtractRelativePath(IncludeTrailingPathDelimiter(ARepository), IncludeTrailingPathDelimiter(AFolder));
  Result.Folder := ExcludeTrailingPathDelimiter(Result.Folder).Replace('\', '/');
  if Result.Folder = '' then
    Result.Folder := '.';

  var Text := autofree TStringList.Create;
  Text.LoadFromFile(ProjectFileOf(AFolder), TEncoding.UTF8);
  var Project := autofree ParseJsonObject(Text.Text);
  if Project = nil then
    raise Exception.Create('not a JSON object: ' + ProjectFileOf(AFolder));

  if (Project.Types['server'] = jdtString) and (Project.S['server'] <> '') then
  begin
    Result.Kind := cpService;
    Exit;
  end;

  var Main := if Project.Types['main'] = jdtString then Project.S['main'] else '';
  Result.Installable := IsProgramFileName(Main);
  Result.Signs := Project.Types['sign'] = jdtObject;
  var MainFile := IncludeTrailingPathDelimiter(AFolder) + Main.Replace('/', '\');
  if Result.Installable and FileExists(MainFile) then
  begin
    Text.LoadFromFile(MainFile);
    { as lumi build tells a test program }
    if Pos('lumitests', LowerCase(Text.Text)) > 0 then
      Result.Kind := cpTests;
  end;
end;

procedure FindProjects(const AFolder, ARepository: string; var AProjects: TArray<TCiProject>);
begin
  if HasProjectFile(AFolder) then
    AProjects := AProjects + [ReadProject(AFolder, ARepository)];

  var Names := autofree TStringList.Create;
  Names.Sorted := True;
  var Found: TSearchRec;
  if FindFirst(IncludeTrailingPathDelimiter(AFolder) + '*', faAnyFile, Found) = 0 then
    try
      repeat
        if ((Found.Attr and faDirectory) <> 0) and not Found.Name.StartsWith('.') and not SameText(Found.Name, 'out') and
          not SameText(Found.Name, 'node_modules') then
          Names.Add(Found.Name);
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
  for var Name in Names do
    FindProjects(IncludeTrailingPathDelimiter(AFolder) + Name, ARepository, AProjects);
end;

function CiProjectsIn(const AFolder, ARepository: string): TArray<TCiProject>;
begin
  Result := nil;
  FindProjects(ExcludeTrailingPathDelimiter(AFolder), ARepository, Result);
end;

function WorkflowFileOf(const ARepository: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ARepository) + '.github\workflows\lumi.yml';
end;

{ a text in single quotes: YAML and PowerShell double a quote in it alike }
function Quoted(const AText: string): string;
begin
  Result := '''' + AText.Replace('''', '''''') + '''';
end;

function WorkflowText(const AProjects: TArray<TCiProject>; const AVersion: string): string;
begin
  var Lines := autofree TStringList.Create;
  Lines.AddStrings([
    '# Made by lumi ci init: change it as you like, lumi does not write it again.',
    'name: lumi',
    '',
    'on:',
    '  push:',
    '    branches: [''**'']',
    '    tags: [''v*'']',
    '  pull_request:',
    '  workflow_dispatch:',
    '',
    'permissions:',
    '  contents: read',
    '',
    'env:',
    '  # the lumi release the runner installs',
    '  LUMI_VERSION: ' + Quoted(AVersion),
    '',
    'jobs:',
    '  build:',
    '    runs-on: windows-latest',
    '    timeout-minutes: 30',
    '    steps:',
    '      - uses: actions/checkout@v7',
    '',
    '      - name: Cache lumi',
    '        id: lumi',
    '        uses: actions/cache@v6',
    '        with:',
    '          path: ${{ runner.temp }}\lumi',
    '          key: lumi-${{ env.LUMI_VERSION }}',
    '',
    '      - name: Install lumi',
    '        if: steps.lumi.outputs.cache-hit != ''true''',
    '        env:',
    '          GH_TOKEN: ${{ github.token }}',
    '        run: |',
    '          $setup = "lumi-setup-$env:LUMI_VERSION.exe"',
    '          gh release download "v$env:LUMI_VERSION" --repo ' + ReleaseRepository + ' --pattern $setup --dir $env:RUNNER_TEMP',
    '          if ($LASTEXITCODE -ne 0) { throw "no lumi release $env:LUMI_VERSION" }',
    '          $options = ''/VERYSILENT'', ''/SUPPRESSMSGBOXES'', ''/NORESTART'', ''/CURRENTUSER'', ''/NOICONS'', ''/TASKS='', "/DIR=$env:RUNNER_TEMP\lumi"',
    '          $run = Start-Process "$env:RUNNER_TEMP\$setup" -ArgumentList $options -Wait -PassThru',
    '          if ($run.ExitCode -ne 0) { throw "the lumi installer failed ($($run.ExitCode))" }',
    '',
    '      - name: Put lumi on the path',
    '        run: Add-Content $env:GITHUB_PATH "$env:RUNNER_TEMP\lumi\bin"']);

  var HasTests := False;
  var HasInstallers := False;
  for var Project in AProjects do
    if Project.Kind = cpProgram then
      Lines.AddStrings([
        '',
        '      - name: ' + Quoted('Build ' + Project.Name),
        '        run: |',
        '          lumi build ' + Quoted(Project.Folder) + ' --format=github']);
  for var Project in AProjects do
    if Project.Kind = cpTests then
    begin
      HasTests := True;
      Lines.AddStrings([
        '',
        '      - name: ' + Quoted('Test ' + Project.Name),
        '        run: |',
        '          New-Item -ItemType Directory -Force test-results | Out-Null',
        '          lumi tests ' + Quoted(Project.Folder) + ' --format=github --junit=' +
          Quoted('test-results/' + (if Project.Folder = '.' then Project.Name else Project.Folder.Replace('/', '-')) + '.xml')]);
    end;
  if HasTests then
    Lines.AddStrings([
      '',
      '      - name: Keep the test results',
      '        if: ${{ !cancelled() }}',
      '        uses: actions/upload-artifact@v7',
      '        with:',
      '          name: test-results',
      '          path: test-results',
      '          if-no-files-found: ignore']);

  var InstallerPaths: TArray<string> := nil;
  for var Project in AProjects do
    if (Project.Kind = cpProgram) and Project.Installable and not Project.Signs then
    begin
      HasInstallers := True;
      InstallerPaths := InstallerPaths + [(if Project.Folder = '.' then '' else Project.Folder + '/') + 'out/installer/*.exe'];
      Lines.AddStrings([
        '',
        '      - name: ' + Quoted('Package ' + Project.Name),
        '        if: github.ref_type == ''tag''',
        '        run: |',
        '          lumi package ' + Quoted(Project.Folder) + ' --format=github']);
    end;
  if HasInstallers then
  begin
    Lines.AddStrings([
      '',
      '      - name: Gather the installers',
      '        if: github.ref_type == ''tag''',
      '        run: |',
      '          New-Item -ItemType Directory -Force installers | Out-Null']);
    for var Path in InstallerPaths do
      Lines.Add('          Copy-Item ' + Quoted(Path) + ' installers -ErrorAction Stop');
    Lines.AddStrings([
      '',
      '      - name: Keep the installers',
      '        if: github.ref_type == ''tag''',
      '        uses: actions/upload-artifact@v7',
      '        with:',
      '          name: installers',
      '          path: installers',
      '          if-no-files-found: error',
      '',
      '  # a pushed tag v*: a draft release with the installers, published by hand on GitHub',
      '  release:',
      '    if: github.ref_type == ''tag''',
      '    needs: build',
      '    runs-on: ubuntu-latest',
      '    permissions:',
      '      contents: write',
      '    steps:',
      '      - uses: actions/download-artifact@v8',
      '        with:',
      '          name: installers',
      '          path: installers',
      '',
      '      - name: Draft the release',
      '        env:',
      '          GH_TOKEN: ${{ github.token }}',
      '        run: gh release create "$GITHUB_REF_NAME" installers/*.exe --repo "$GITHUB_REPOSITORY" --verify-tag --generate-notes --draft']);
  end;
  Result := Lines.Text;
end;

end.
