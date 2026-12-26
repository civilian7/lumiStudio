unit LumiOrigin;

{ Where a build comes from: the commit its sources are at and whether they are the commit's, asked of git. lumi build
  puts it into the program (TAppInfo.Build reads it) and into a server's release, so that a program somebody has can be
  traced to its sources.

  Nothing is said of a project git does not follow: a folder without git, a new project before its first commit, a copy
  in an ignored folder of another repository - the commit around it is not the project's. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TBuildOrigin = record
    { 40 (or 64) hexadecimal digits; '' not known }
    Commit: string;
    { files of the project that are not as in the commit, new sources among them: from the repository's folder }
    Changed: TArray<string>;
    { one line: a build with another one is not up to date }
    function Key: string;
    { what the program's string resource has: commit, "modified" or nothing, the time it is now (UTC) }
    function ResourceText: string;
  end;

{ the folder with .git (a file in a worktree and a submodule) at or above AFolder; '' none }
function GitFolderOf(const AFolder: string): string;

{ AMain: the project's main file; AFolders: the folders its units are in (those of other repositories are not asked) }
function OriginOf(const AMain: string; const AFolders: array of string): TBuildOrigin;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.DateUtils, LumiRun;
{$ENDREGION}

const
  { a new file git does not know counts when it is one of these: what a build writes beside the sources does not }
  SourceExtensions = '|.pas|.inc|.fpr|.fpk|.form|.lumiproj|.rc|.css|.lang|';

function TBuildOrigin.Key: string;
begin
  Result := Commit + (if Length(Changed) > 0 then ' modified' else '');
end;

function TBuildOrigin.ResourceText: string;
begin
  Result := Commit + '|' + (if Length(Changed) > 0 then 'modified' else '') + '|' + DateToISO8601(TTimeZone.Local.ToUniversalTime(Now), True);
end;

function GitFolderOf(const AFolder: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  while not DirectoryExists(Result + '\.git') and not FileExists(Result + '\.git') do
  begin
    var Above := ExtractFileDir(Result);
    if (Above = Result) or (Above = '') then
      Exit('');
    Result := Above;
  end;
end;

function AskGit(const AFolder: string; const AArguments: array of string; out AAnswer: string): Boolean;
begin
  AAnswer := '';
  { no lock on the index: somebody may be committing }
  var Arguments: TArray<string> := ['--no-optional-locks', '-c', 'core.quotepath=false'];
  for var Argument in AArguments do
    Arguments := Arguments + [Argument];
  var Output: RawByteString;
  try
    if RunCapture('git', Arguments, AFolder, False, nil, Output) <> 0 then
      Exit(False);
  except
    { no git on this computer }
    on EOSError do
      Exit(False);
  end;
  SetCodePage(Output, CP_UTF8, False);
  AAnswer := UTF8ToString(Output);
  Result := True;
end;

function OriginOf(const AMain: string; const AFolders: array of string): TBuildOrigin;
begin
  Result := Default(TBuildOrigin);
  var Repository := GitFolderOf(ExtractFileDir(ExpandFileName(AMain)));
  var Answer: string;
  if (Repository = '') or not AskGit(Repository, ['ls-files', '-z', '--', ExpandFileName(AMain)], Answer) or (Answer = '') then
    Exit;

  var Arguments: TArray<string> := ['status', '--porcelain=v2', '--branch', '--untracked-files=all', '--no-renames', '-z', '--',
    ExtractFileDir(ExpandFileName(AMain))];
  for var Folder in AFolders do
    if DirectoryExists(Folder) and SameText(GitFolderOf(Folder), Repository) then
      Arguments := Arguments + [ExcludeTrailingPathDelimiter(ExpandFileName(Folder))];
  if not AskGit(Repository, Arguments, Answer) then
    Exit;

  for var Line in Answer.Split([#0]) do
    if Line.StartsWith('# branch.oid ') then
      Result.Commit := Line.Substring(Length('# branch.oid ')).Trim
    { 1 XY sub mH mI mW hH hI path }
    else if Line.StartsWith('1 ') then
      Result.Changed := Result.Changed + [Line.Split([' '], 9)[8]]
    { a conflict: u XY sub m1 m2 m3 mW h1 h2 h3 path }
    else if Line.StartsWith('u ') then
      Result.Changed := Result.Changed + [Line.Split([' '], 11)[10]]
    else if Line.StartsWith('? ') and SourceExtensions.Contains('|' + LowerCase(ExtractFileExt(Line)) + '|') then
      Result.Changed := Result.Changed + [Line.Substring(2)];
  { before the first commit: "(initial)" }
  if Result.Commit.StartsWith('(') then
    Result := Default(TBuildOrigin);
end;

end.
