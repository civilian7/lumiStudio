unit Server.Admin.Log;

{ The server's log read back: its own files and the supervisor's, as one, by what a person looks for. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TLogQuery = record
    { a part of the text: the number of a request, a path }
    Text: string;
    { this level and what is worse; '' for all }
    Level: string;
    { 0: from the beginning }
    Since: TDateTime;
    { the newest of those found }
    Count: Integer;
  end;

{ whole lines, the oldest first }
function ReadLog(const AFolder: string; const AQuery: TLogQuery): TArray<string>;

{ "30m", "2h", "3d" before now, or a time: 2026-12-31 or 2026-12-31T09:00 }
function ParseSince(const AText: string): TDateTime;
{ whether AText is a level of the log }
function IsLogLevel(const AText: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils;
{$ENDREGION}

const
  Levels: array of string = ['trace', 'debug', 'info', 'warn', 'error'];
  { 2026-12-31 09:00:00.000 and a blank, then the level }
  StampLength = 23;

function LevelIndex(const AText: string): Integer;
begin
  for var I := 0 to High(Levels) do
    if SameText(Levels[I], AText) then
      Exit(I);
  Result := -1;
end;

function IsLogLevel(const AText: string): Boolean;
begin
  Result := LevelIndex(AText) >= 0;
end;

function ParseSince(const AText: string): TDateTime;
begin
  var Amount: Integer;
  if (Length(AText) > 1) and TryStrToInt(Copy(AText, 1, Length(AText) - 1), Amount) and (Amount >= 0) then
    case AText[Length(AText)] of
      'm': Exit(IncMinute(Now, -Amount));
      'h': Exit(IncHour(Now, -Amount));
      'd': Exit(IncDay(Now, -Amount));
    end;
  if not TryISO8601ToDate(AText, Result, True) then
    raise EArgumentException.CreateFmt('"%s" is no time: 30m, 2h, 3d or 2026-12-31T09:00', [AText]);
end;

{ the server has the file open for writing }
function ReadShared(const AFileName: string): string;
begin
  var Source := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  var Data: TBytes := nil;
  SetLength(Data, Source.Size);
  if Length(Data) > 0 then
    SetLength(Data, Source.Read(Data[0], Length(Data)));
  Result := TEncoding.UTF8.GetString(Data);
end;

{ a file is a day: those before the first day asked for are not opened }
function FilesOf(const AFolder, APrefix: string; ASince: TDateTime): TArray<string>;
begin
  Result := nil;
  if not DirectoryExists(AFolder) then
    Exit;
  var FirstDay := if ASince = 0 then '' else FormatDateTime('yyyy-mm-dd', ASince);
  for var FileName in TDirectory.GetFiles(AFolder, APrefix + '*.log') do
    if ChangeFileExt(ExtractFileName(FileName), '').Substring(Length(APrefix)) >= FirstDay then
      Result := Result + [FileName];
  { the names are the days }
  TArray.Sort<string>(Result);
end;

{ the lines found in the files of one program, in their order }
function FindLines(const AFolder, APrefix: string; const AQuery: TLogQuery): TStringList;
begin
  var Since := if AQuery.Since = 0 then '' else FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', AQuery.Since);
  var Lowest := LevelIndex(AQuery.Level);
  var Lines := autofree TStringList.Create;
  Result := TStringList.Create;
  for var FileName in FilesOf(AFolder, APrefix, AQuery.Since) do
  begin
    Lines.Text := ReadShared(FileName);
    for var Line in Lines do
    begin
      if (Line = '') or (CompareStr(Copy(Line, 1, StampLength), Since) < 0) then
        Continue;
      if (Lowest >= 0) and (LevelIndex(Trim(Copy(Line, StampLength + 2, 5))) < Lowest) then
        Continue;
      if (AQuery.Text = '') or Line.Contains(AQuery.Text) then
        Result.Add(Line);
    end;
  end;
end;

function ReadLog(const AFolder: string; const AQuery: TLogQuery): TArray<string>;
begin
  var Server := autofree FindLines(AFolder, 'server-', AQuery);
  var Supervisor := autofree FindLines(AFolder, 'supervisor-', AQuery);
  { from the newest back, the later of the two at a time }
  var Wanted := Server.Count + Supervisor.Count;
  if (AQuery.Count > 0) and (Wanted > AQuery.Count) then
    Wanted := AQuery.Count;
  Result := nil;
  SetLength(Result, Wanted);
  var ServerPlace := Server.Count - 1;
  var SupervisorPlace := Supervisor.Count - 1;
  for var I := Wanted - 1 downto 0 do
    if (SupervisorPlace < 0) or ((ServerPlace >= 0) and (CompareStr(Copy(Server[ServerPlace], 1, StampLength),
      Copy(Supervisor[SupervisorPlace], 1, StampLength)) >= 0)) then
    begin
      Result[I] := Server[ServerPlace];
      Dec(ServerPlace);
    end
    else
    begin
      Result[I] := Supervisor[SupervisorPlace];
      Dec(SupervisorPlace);
    end;
end;

end.
