unit System.SafePaths;

{ Paths of files in the form that is safe to give to Windows. }

interface

{ APath as Windows takes it when it is longer than MAX_PATH, also where long paths are not switched on ('\\?\'). A short one
  comes back as it is. }
function LongPath(const APath: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

function LongPath(const APath: string): string;
const
  { a folder has to leave room for a name of 8.3 below MAX_PATH }
  ShortMax = 240;
begin
  Result := APath;
  if (Length(APath) < ShortMax) or APath.StartsWith('\\?\') or APath.StartsWith('\\.\') then
    Exit;
  { behind the prefix nothing is resolved any more. A full path stays as it is: resolving takes dots and blanks off the
    ends of names }
  if (Pos('/', Result) > 0) or not (Result.StartsWith('\\') or (Copy(Result, 2, 2) = ':\')) then
    Result := ExpandFileName(StringReplace(Result, '/', '\', [rfReplaceAll]));
  Result := if Result.StartsWith('\\') then '\\?\UNC\' + Copy(Result, 3, MaxInt) else '\\?\' + Result;
end;

end.
