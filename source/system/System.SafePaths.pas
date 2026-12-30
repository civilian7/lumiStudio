unit System.SafePaths;

{ Paths of files in the form that is safe to give to the system, and names from elsewhere (an archive, a download, another
  system) made into names that Windows takes and that stay in the folder they are put in - the same names on Linux: the
  files go from there to Windows too. }

interface

{ APath as Windows takes it when it is longer than MAX_PATH, also where long paths are not switched on ('\\?\'). A short
  one comes back as it is, and on Linux every one: there is no such limit. }
function LongPath(const APath: string): string;
{ one name: what Windows does not take becomes '_', dots and blanks at the end go, a device's name (NUL, COM1.txt) gets
  '_' in front; '': nothing is left of it ('..' too) }
function SafeFileName(const AName: string): string;
{ a path below a folder, with the system's delimiter: its parts by SafeFileName, those of which nothing is left are left out. It has no
  drive, no root and no '..'. The same path can come out of two }
function SafeRelativePath(const APath: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils;
{$ENDREGION}

function LongPath(const APath: string): string;
{$IFDEF MSWINDOWS}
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
{$ELSE}
begin
  Result := APath;
end;
{$ENDIF}

function SafeFileName(const AName: string): string;
begin
  Result := AName;
  for var I := 1 to Length(Result) do
    if (Result[I] < ' ') or CharInSet(Result[I], ['<', '>', ':', '"', '|', '?', '*', '\', '/']) then
      Result[I] := '_';
  Result := Result.TrimRight(['.', ' ']);
  if Result = '' then
    Exit;
  var Stem := Result;
  if Stem.IndexOf('.') >= 0 then
    Stem := Copy(Stem, 1, Stem.IndexOf('.'));
  { 'NUL .txt' is the device too; a raised 1, 2 or 3 is the digit }
  Stem := Stem.TrimRight([' ']).Replace(#$00B9, '1').Replace(#$00B2, '2').Replace(#$00B3, '3');
  if MatchText(Stem, ['CON', 'PRN', 'AUX', 'NUL', 'CONIN$', 'CONOUT$', 'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6',
    'COM7', 'COM8', 'COM9', 'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9']) then
    Result := '_' + Result;
end;

function SafeRelativePath(const APath: string): string;
begin
  Result := '';
  for var Part in APath.Split(['/', '\']) do
  begin
    var Name := SafeFileName(Part);
    if Name <> '' then
      Result := Result + (if Result = '' then '' else PathDelim) + Name;
  end;
end;

end.
