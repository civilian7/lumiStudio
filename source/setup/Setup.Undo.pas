unit Setup.Undo;

{ What an installation changed so far, so that it can all be taken back: when a step fails, when the user cancels, or
  at the next start of Setup when the computer went off in the middle. Every change is written to a file (in the
  installation's own temporary folder) and to the disk before it is made; taking back is safe to do twice and for
  changes that were not made any more.

  Files are not overwritten: the old one is moved aside and the new one moved into its place, so taking back is moving
  too, and needs no room. Lines of tab-separated fields:
    D dir                       the folder was made
    T file                      a temporary file
    N file                      the file was made; it was not there
    R file, moved               the file that was there was moved aside
    K root, key                 the registry key was made
    V root, key, name, type, data (hex)     the value as it was; type -1: it was not there
    C                           done: nothing is taken back any more, only the temporary files go }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils, Setup.Common;
{$ENDREGION}

const
  JournalName = 'journal.txt';

type
  TUndo = class
  strict private
    FHandle: THandle;
    FLines: TArray<string>;
    FDone: Boolean;
    { the files that could not be put back, and where they wait }
    FLost, FWaiting: TArray<string>;
    procedure Write(const ALines: TArray<string>);
    procedure Add(const AFields: TArray<string>);
    procedure DeleteTemporaries;
    procedure TakeBackLine(const AFields: TArray<string>);
  public
    constructor Create;
    destructor Destroy; override;
    { from here on the changes are written to AFileName too }
    procedure Open(const AFileName: string);
    { the folder made with those above it; the ones made, from the top }
    function MakeDir(const ADir: string): TArray<string>;
    procedure NoteTemporary(const AFileName: string);
    { the replacements that follow, in one write: many files go faster so. AMoved '': the file is new }
    procedure PlanFiles(const AFiles, AMoved: TArray<string>);
    { a file replaced (or made) by moving; AMoved '': there was none }
    { a file moved aside, nothing comes into its place }
    procedure RemoveFile(const ATarget, AMoved: string);
    procedure ReplaceFile(const ANew, ATarget, AMoved: string; APlanned: Boolean = False);
    procedure SetValue(ARoot: HKEY; const AKey, AName: string; AType: DWORD; const AData: TBytes);
    procedure SetText(ARoot: HKEY; const AKey, AName, AValue: string);
    procedure DeleteValue(ARoot: HKEY; const AKey, AName: string);
    { a registry key with all in it }
    procedure DeleteKey(ARoot: HKEY; const AKey: string);
    { it stays as it is now: the old files beside those outside of the staging folder are deleted }
    procedure Commit;
    { all taken back, from the last to the first, and AStaging deleted ('' none) }
    { False: an old file could not be put back. It stays in AStaging with the journal, and the next Setup goes on }
    function TakeBack(const AStaging: string): Boolean;
    { an installation that did not end in ADir (is-*.tmp with a journal): taken back, or its temporary files removed
      when it was done. The files that cannot be put back yet: nothing may be installed then, for the journal must not
      be played back over a newer version }
    class function Recover(const ADir: string): TArray<string>; static;
    property Done: Boolean read FDone;
    property Lost: TArray<string> read FLost;
  end;

{ the keys of AKey that are not there yet, from the top }
function MissingKeys(ARoot: HKEY; const AKey: string): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.Classes, Setup.Log;
{$ENDREGION}

const
  MoveReplace = MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH;

function Escaped(const AText: string): string;
begin
  Result := AText.Replace('%', '%25', [rfReplaceAll]).Replace(#9, '%09', [rfReplaceAll]).Replace(#10, '%0a', [rfReplaceAll])
    .Replace(#13, '%0d', [rfReplaceAll]);
end;

function Unescaped(const AText: string): string;
begin
  Result := AText.Replace('%0d', #13, [rfReplaceAll]).Replace('%0a', #10, [rfReplaceAll]).Replace('%09', #9, [rfReplaceAll])
    .Replace('%25', '%', [rfReplaceAll]);
end;

function LineOf(const AFields: TArray<string>): string;
begin
  Result := '';
  for var I := 0 to High(AFields) do
    Result := Result + (if I > 0 then #9 else '') + Escaped(AFields[I]);
end;

function FieldsOf(const ALine: string): TArray<string>;
begin
  Result := ALine.Split([#9]);
  for var I := 0 to High(Result) do
    Result[I] := Unescaped(Result[I]);
end;

constructor TUndo.Create;
begin
  FHandle := INVALID_HANDLE_VALUE;
end;

destructor TUndo.Destroy;
begin
  if FHandle <> INVALID_HANDLE_VALUE then
    CloseHandle(FHandle);
  inherited;
end;

procedure TUndo.Write(const ALines: TArray<string>);
begin
  if (FHandle = INVALID_HANDLE_VALUE) or (Length(ALines) = 0) then
    Exit;
  var Bytes := TEncoding.UTF8.GetBytes(string.Join(#10, ALines) + #10);
  var Written: DWORD := 0;
  if not WriteFile(FHandle, Bytes[0], Length(Bytes), Written, nil) or (Written <> Length(Bytes)) or
    not FlushFileBuffers(FHandle) then
    RaiseLastOSError;
end;

procedure TUndo.Add(const AFields: TArray<string>);
begin
  var Line := LineOf(AFields);
  FLines := FLines + [Line];
  Write([Line]);
end;

procedure TUndo.Open(const AFileName: string);
begin
  FHandle := CreateFile(PChar(LongPath(AFileName)), GENERIC_WRITE, FILE_SHARE_READ, nil, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, 0);
  if FHandle = INVALID_HANDLE_VALUE then
    raise ESetupError.CreateFmt('%s: %s', [AFileName, SysErrorMessage(GetLastError)]);
  { what was changed before the folder for the journal was there }
  Write(FLines);
end;

function TUndo.MakeDir(const ADir: string): TArray<string>;
begin
  Result := nil;
  var Dir := RemoveBackslash(ADir);
  if (Dir = '') or DirThere(Dir) then
    Exit;
  var Parent := PathDir(Dir);
  if (Parent <> '') and not PathSame(Parent, Dir) then
    Result := MakeDir(Parent);
  Add(['D', Dir]);
  if not CreateDirectory(PChar(LongPath(Dir)), nil) and (GetLastError <> ERROR_ALREADY_EXISTS) then
    raise ESetupError.CreateFmt('%s: %s', [Dir, SysErrorMessage(GetLastError)]);
  LogFmt('Made folder: %s', [Dir]);
  Result := Result + [Dir];
end;

procedure TUndo.NoteTemporary(const AFileName: string);
begin
  Add(['T', AFileName]);
end;

procedure TUndo.PlanFiles(const AFiles, AMoved: TArray<string>);
begin
  var Lines: TArray<string>;
  SetLength(Lines, Length(AFiles));
  for var I := 0 to High(AFiles) do
    Lines[I] := if AMoved[I] = '' then LineOf(['N', AFiles[I]]) else LineOf(['R', AFiles[I], AMoved[I]]);
  FLines := FLines + Lines;
  Write(Lines);
end;

{ a virus scanner may hold a file just written for a moment }
function Move_(const AFrom, ATo: string; AFlags: DWORD): Boolean;
begin
  for var I := 1 to 20 do
  begin
    if MoveFileEx(PChar(LongPath(AFrom)), PChar(LongPath(ATo)), AFlags) then
      Exit(True);
    if not (GetLastError in [ERROR_ACCESS_DENIED, ERROR_SHARING_VIOLATION]) then
      Break;
    Sleep(100);
  end;
  Result := False;
end;

procedure TUndo.RemoveFile(const ATarget, AMoved: string);
begin
  Add(['R', ATarget, AMoved]);
  if not Move_(ATarget, AMoved, 0) then
    raise ESetupError.CreateFmt('%s: %s', [ATarget, SysErrorMessage(GetLastError)]);
end;

procedure TUndo.ReplaceFile(const ANew, ATarget, AMoved: string; APlanned: Boolean);
begin
  if not APlanned then
    if AMoved = '' then
      Add(['N', ATarget])
    else
      Add(['R', ATarget, AMoved]);
  if (AMoved <> '') and not Move_(ATarget, AMoved, 0) then
    raise ESetupError.CreateFmt('%s: %s', [ATarget, SysErrorMessage(GetLastError)]);
  if not Move_(ANew, ATarget, 0) then
    raise ESetupError.CreateFmt('%s: %s', [ATarget, SysErrorMessage(GetLastError)]);
end;

function MissingKeys(ARoot: HKEY; const AKey: string): TArray<string>;
begin
  Result := nil;
  var Key := AKey;
  while (Key <> '') and not RegKeyThere(ARoot, Key) do
  begin
    Result := [Key] + Result;
    var Last := Key.LastIndexOf('\');
    Key := if Last < 0 then '' else Copy(Key, 1, Last);
  end;
end;

procedure RegError(ARoot: HKEY; const AKey: string; AError: Longint);
begin
  if AError <> ERROR_SUCCESS then
    raise ESetupError.CreateFmt('%s\%s: %s', [RootName(ARoot), AKey, SysErrorMessage(AError)]);
end;

procedure TUndo.SetValue(ARoot: HKEY; const AKey, AName: string; AType: DWORD; const AData: TBytes);
begin
  for var Key in MissingKeys(ARoot, AKey) do
    Add(['K', RootName(ARoot), Key]);
  var OldType: DWORD;
  var OldData: TBytes;
  if RegReadRaw(ARoot, AKey, AName, OldType, OldData) then
  begin
    if (OldType = AType) and (Length(OldData) = Length(AData)) and
      ((Length(AData) = 0) or CompareMem(@OldData[0], @AData[0], Length(AData))) then
      Exit;
    Add(['V', RootName(ARoot), AKey, AName, IntToStr(OldType), BytesToHex(OldData)]);
  end
  else
    Add(['V', RootName(ARoot), AKey, AName, '-1', '']);
  RegError(ARoot, AKey, RegWriteRaw(ARoot, AKey, AName, AType, AData));
end;

procedure TUndo.SetText(ARoot: HKEY; const AKey, AName, AValue: string);
begin
  SetValue(ARoot, AKey, AName, REG_SZ, TextData(AValue));
end;

procedure TUndo.DeleteValue(ARoot: HKEY; const AKey, AName: string);
begin
  var OldType: DWORD;
  var OldData: TBytes;
  if not RegReadRaw(ARoot, AKey, AName, OldType, OldData) then
    Exit;
  Add(['V', RootName(ARoot), AKey, AName, IntToStr(OldType), BytesToHex(OldData)]);
  RegError(ARoot, AKey, RegDeleteValueOf(ARoot, AKey, AName));
end;

{ the names of a key's values (AKeys False) or keys }
function NamesIn(ARoot: HKEY; const AKey: string; AKeys: Boolean): TArray<string>;
var
  { a value's name has 16383 characters at most }
  Name: array[0..16383] of Char;
begin
  Result := nil;
  var Key: HKEY;
  if RegOpenKeyEx(ARoot, PChar(AKey), 0, KEY_READ, Key) <> ERROR_SUCCESS then
    Exit;
  var Index: DWORD := 0;
  while True do
  begin
    var Size: DWORD := Length(Name);
    var Error := if AKeys then RegEnumKeyEx(Key, Index, Name, Size, nil, nil, nil, nil)
      else RegEnumValue(Key, Index, Name, Size, nil, nil, nil, nil);
    if Error <> ERROR_SUCCESS then
      Break;
    var Text: string;
    SetString(Text, PChar(@Name[0]), Size);
    Result := Result + [Text];
    Inc(Index);
  end;
  RegCloseKey(Key);
end;

procedure TUndo.DeleteKey(ARoot: HKEY; const AKey: string);
begin
  if (AKey = '') or not RegKeyThere(ARoot, AKey) then
    Exit;
  for var Name in NamesIn(ARoot, AKey, True) do
    DeleteKey(ARoot, AKey + '\' + Name);
  for var Name in NamesIn(ARoot, AKey, False) do
    DeleteValue(ARoot, AKey, Name);
  RegError(ARoot, AKey, RegDeleteKeyIfEmpty(ARoot, AKey));
end;

procedure TUndo.Commit;
begin
  Add(['C']);
  FDone := True;
  DeleteTemporaries;
end;

procedure TUndo.DeleteTemporaries;
begin
  for var Line in FLines do
    if Line.StartsWith('T'#9) then
      TakeBackLine(FieldsOf(Line));
end;

procedure TUndo.TakeBackLine(const AFields: TArray<string>);
begin
  var Field := function(AIndex: Integer): string
    begin
      Result := if AIndex <= High(AFields) then AFields[AIndex] else '';
    end;
  if Length(AFields) = 0 then
    Exit;
  case (AFields[0] + ' ')[1] of
    'D': RemoveDirectory(PChar(LongPath(Field(1))));
    'T':
      if not InList(Field(1), FWaiting) then
        Winapi.Windows.DeleteFile(PChar(LongPath(Field(1))));
    'N': Winapi.Windows.DeleteFile(PChar(LongPath(Field(1))));
    'R':
      { the old file is still in its place when it was not moved yet }
      if FileThere(Field(2)) and not Move_(Field(2), Field(1), MoveReplace) then
      begin
        LogFmt('Not taken back: %s (%d)', [Field(1), GetLastError]);
        FLost := FLost + [Field(1)];
        FWaiting := FWaiting + [Field(2)];
      end;
    'K': RegDeleteKeyIfEmpty(RootOf(Field(1)), Field(2));
    'V':
      if Field(4) = '-1' then
        RegDeleteValueOf(RootOf(Field(1)), Field(2), Field(3))
      else
        RegWriteRaw(RootOf(Field(1)), Field(2), Field(3), StrToIntDef(Field(4), REG_SZ), HexToBytes(Field(5)));
  end;
end;

function TUndo.TakeBack(const AStaging: string): Boolean;
begin
  Result := True;
  if FDone then
    Exit;
  FLost := nil;
  FWaiting := nil;
  LogFmt('Taking back %d changes.', [Length(FLines)]);
  for var I := High(FLines) downto 0 do
    if not FLines[I].StartsWith('D'#9) then
      TakeBackLine(FieldsOf(FLines[I]));
  if FHandle <> INVALID_HANDLE_VALUE then
    CloseHandle(FHandle);
  FHandle := INVALID_HANDLE_VALUE;
  { the only copy of that file is in the staging folder }
  if Length(FLost) > 0 then
    Exit(False);
  { the folders last: the staging folder is in one of them }
  if AStaging <> '' then
    DeleteTree(AStaging);
  for var I := High(FLines) downto 0 do
    if FLines[I].StartsWith('D'#9) then
      TakeBackLine(FieldsOf(FLines[I]));
end;

class function TUndo.Recover(const ADir: string): TArray<string>;
var
  Found: TWin32FindData;
begin
  Result := nil;
  var Dirs: TArray<string> := nil;
  var Handle := FindFirstFile(PChar(LongPath(AddBackslash(ADir)) + 'is-*.tmp'), Found);
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  repeat
    if Found.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY <> 0 then
      Dirs := Dirs + [AddBackslash(ADir) + Found.cFileName];
  until not FindNextFile(Handle, Found);
  Winapi.Windows.FindClose(Handle);
  for var Dir in Dirs do
  begin
    var Journal := AddBackslash(Dir) + JournalName;
    if not FileThere(Journal) then
      Continue;
    { another Setup that is at work holds it open for writing }
    var Held := CreateFile(PChar(LongPath(Journal)), GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
    if Held = INVALID_HANDLE_VALUE then
      Continue;
    CloseHandle(Held);
    LogFmt('An installation did not end here: %s', [Dir]);
    { elevated: only what an elevated Setup wrote, not what someone put into a folder they may write to }
    if IsAdmin and not OwnedByAdmins(Journal) then
    begin
      LogFmt('Left alone, not made by an administrator: %s', [Dir]);
      Continue;
    end;
    var Undo := autofree TUndo.Create;
    var Text := TEncoding.UTF8.GetString(ReadFileBytes(Journal));
    { a line without its end was being written when all stopped: its change was not made, and its path is not whole }
    SetLength(Text, Text.LastIndexOf(#10) + 1);
    for var Line in Text.Split([#10]) do
      if Line = 'C' then
        Undo.FDone := True
      else if Line <> '' then
        Undo.FLines := Undo.FLines + [Line];
    if Undo.FDone then
    begin
      Undo.DeleteTemporaries;
      DeleteTree(Dir);
    end
    else if not Undo.TakeBack(Dir) then
      Result := Result + Undo.Lost;
  end;
end;

end.
