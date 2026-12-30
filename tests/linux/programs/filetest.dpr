program filetest;
{ the units over the system on Linux: System.IOUtils, System.Internal.OsApi and what uses it. No cthreads named }
uses
  System.SysUtils, System.Classes, System.Types, System.DateUtils, System.IOUtils, System.Internal.OsApi,
  System.AtomicFile, System.SyncObjsExt, System.DateTypes, System.Random, System.Async, System.Log, System.Lang,
  System.AppInfo, System.Utils, System.SafePaths, System.Internal.ExeInfo, System.VirtualFiles,
  System.VirtualFiles.Folder, System.Zip, System.RegularExpressions;

function setenv(AName, AValue: PAnsiChar; AOver: LongInt): LongInt; cdecl; external 'c';

var
  Failures: Integer;
  Dir: string;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Expect(const Name, Got, Wanted: string);
begin
  Check(Name, Got = Wanted);
  if Got <> Wanted then
    WriteLn('     "', Got, '" <> "', Wanted, '"');
end;

function Raises(const AProc: TProc; AClass: ExceptClass): Boolean;
begin
  Result := False;
  try
    AProc();
  except
    on E: Exception do
    begin
      Result := E is AClass;
      if not Result then
        WriteLn('     ', E.ClassName, ': ', E.Message);
    end;
  end;
end;

function P(const AName: string): string;
begin
  Result := TPath.Combine(Dir, AName);
end;

procedure TestPaths;
begin
  Expect('combine', TPath.Combine('/a', 'b', 'c.txt'), '/a/b/c.txt');
  Expect('combine rooted', TPath.Combine('/a', '/b'), '/b');
  Expect('combine odd names', TPath.Combine('/a', 'x*?"<>|:y'), '/a/x*?"<>|:y');
  Check('no drives', not TPath.IsDriveRooted('C:\x') and not TPath.IsPathRooted('C:\x') and TPath.IsRelativePath('C:x') and
    not TPath.IsUNCPath('//server/share') and not TPath.DriveExists('C:') and (Length(TDirectory.GetLogicalDrives) = 0));
  Check('rooted', TPath.IsPathRooted('/x') and not TPath.IsPathRooted('x'));
  Expect('root', TPath.GetPathRoot('/usr/lib'), '/');
  Expect('no root', TPath.GetPathRoot('usr/lib'), '');
  Check('invalid characters', (Length(TPath.GetInvalidFileNameChars) = 2) and (Length(TPath.GetInvalidPathChars) = 1) and
    not TPath.IsValidFileNameChar('/') and TPath.IsValidFileNameChar(':') and not TPath.IsValidPathChar(#0));
  Expect('full path', TPath.GetFullPath('/a/./b/../c'), '/a/c');
  Check('pattern', TPath.MatchesPattern('한글.txt', '*.txt', True) and not TPath.MatchesPattern('a.TXT', '*.txt', True));
  Expect('file name', TPath.GetFileNameWithoutExtension('/a/나.tar.gz'), '나.tar');
  setenv('HOME', '/home/tester', 1);
  setenv('XDG_CONFIG_HOME', '', 1);
  Expect('home', TPath.GetHomePath, '/home/tester/');
  Expect('documents without a list', TPath.GetDocumentsPath, '/home/tester/');
  Expect('cache', TPath.GetCachePath, '/home/tester/.cache/');
  setenv('XDG_CONFIG_HOME', PAnsiChar(UTF8Encode(Dir)), 1);
  TFile.WriteAllText(P('user-dirs.dirs'), '# list'#10'XDG_DOCUMENTS_DIR="$HOME/문서"'#10'XDG_DOWNLOAD_DIR="/data/down"'#10);
  Expect('documents', TPath.GetDocumentsPath, '/home/tester/문서/');
  Expect('downloads', TPath.GetDownloadsPath, '/data/down');
  Expect('public', TPath.GetPublicPath, '/var/lib/');
  setenv('HOME', '', 1);
  Expect('home of a service', TPath.GetHomePath, '/root/');
  Expect('long path', LongPath('/' + StringOfChar('a', 300)), '/' + StringOfChar('a', 300));
  Expect('safe path', SafeRelativePath('..\a/../NUL/b?'), 'a/_NUL/b_');
end;

procedure TestFiles;
var
  Text: string;
  Stream, Other: TFileStream;
begin
  var F := P('한글.txt');
  TFile.WriteAllText(F, '안녕'#10'둘');
  Expect('read back', TFile.ReadAllText(F), '안녕'#10'둘');
  Check('lines', Length(TFile.ReadAllLines(F)) = 2);
  TFile.AppendAllText(F, '끝');
  Check('size', TFile.GetSize(F) = 13);
  Check('size of none', (TFile.GetSize(P('none')) = -1) and (TFile.GetSize(Dir) = 0));
  FileSetAttr(F, faReadOnly);
  Check('attributes', TFile.GetAttributes(F) * [TFileAttribute.faReadOnly] = [TFileAttribute.faReadOnly]);
  TFile.SetAttributes(F, []);
  Check('writable again', not (TFileAttribute.faReadOnly in TFile.GetAttributes(F)));
  Check('attributes of none', Raises(procedure begin TFile.GetAttributes(P('none')) end, EFileNotFoundException));
  var Stamp := EncodeDateTime(2021, 7, 8, 9, 10, 11, 250);
  TFile.SetLastWriteTime(F, Stamp);
  Check('write time', SameDateTime(TFile.GetLastWriteTime(F), Stamp));
  TFile.SetLastWriteTimeUtc(F, Stamp);
  TFile.SetLastAccessTimeUtc(F, IncHour(Stamp, 1));
  Check('utc times', SameDateTime(TFile.GetLastWriteTimeUtc(F), Stamp) and
    SameDateTime(TFile.GetLastAccessTimeUtc(F), IncHour(Stamp, 1)));
  Check('creation time cannot be set', Raises(procedure begin TFile.SetCreationTime(F, Stamp) end, ENotImplemented));
  TFile.Copy(F, P('copy.txt'));
  Check('copy keeps the time', (TFile.ReadAllText(P('copy.txt')) = TFile.ReadAllText(F)) and
    SameDateTime(TFile.GetLastWriteTimeUtc(P('copy.txt')), Stamp));
  Check('copy does not overwrite', Raises(procedure begin TFile.Copy(F, P('copy.txt')) end, EInOutError));
  TFile.WriteAllText(P('copy.txt'), StringOfChar('x', 100000));
  TFile.Copy(F, P('copy.txt'), True);
  Check('copy over', TFile.GetSize(P('copy.txt')) = 13);
  Check('copy onto itself', Raises(procedure begin TFile.Copy(F, F, True) end, EInOutError) and (TFile.GetSize(F) = 13));
  TFile.Move(P('copy.txt'), P('moved.txt'));
  Check('move', not TFile.Exists(P('copy.txt')) and TFile.Exists(P('moved.txt')));
  Check('move onto a file', Raises(procedure begin TFile.Move(F, P('moved.txt')) end, EInOutError));
  var Shm := '/dev/shm/' + ExtractFileName(Dir) + '.txt';
  TFile.Move(P('moved.txt'), Shm);
  Check('move to another file system', not TFile.Exists(P('moved.txt')) and (TFile.GetSize(Shm) = 13) and
    SameDateTime(TFile.GetLastWriteTimeUtc(Shm), Stamp));
  TFile.Delete(Shm);
  Check('delete none', Raises(procedure begin TFile.Delete(Shm) end, EInOutError));
  TFile.WriteAllText(P('new'), 'new');
  TFile.WriteAllText(P('old'), 'old');
  TFile.Replace(P('new'), P('old'), P('bak'));
  Check('replace', (TFile.ReadAllText(P('old')) = 'new') and (TFile.ReadAllText(P('bak')) = 'old') and
    not TFile.Exists(P('new')));
  Stream := TFile.Open(P('ex'), TFileMode.fmCreateNew);
  Check('create new twice', Raises(procedure begin TFile.Open(P('ex'), TFileMode.fmCreateNew).Free end, EInOutError));
  Check('held alone', Raises(procedure begin TFile.OpenRead(P('ex')).Free end, EFOpenError));
  Stream.Free;
  Stream := TFile.OpenRead(P('ex'));
  Other := TFile.OpenRead(P('ex'));
  Check('read together', Other.Size = 0);
  Other.Free;
  Stream.Free;
  Text := TPath.GetTempFileName;
  Check('temporary file', TFile.Exists(Text) and Text.StartsWith(TPath.GetTempPath));
  TFile.Delete(Text);
  Check('pseudo file', TFile.ReadAllText('/proc/self/status').Contains('Pid:'));
end;

procedure TestFolders;
begin
  var Tree := P('tree');
  TDirectory.CreateDirectory(Tree + '/a/b');
  TFile.WriteAllText(Tree + '/a/b/f1.txt', '1');
  TFile.WriteAllText(Tree + '/a/f2.dat', '2');
  TFile.WriteAllText(Tree + '/odd*?.txt', '3');
  Check('link', TFile.CreateSymLink(Tree + '/link', 'a') and TFile.CreateSymLink(Tree + '/dangling', 'nowhere'));
  Check('get files', Length(TDirectory.GetFiles(Tree, '*.txt', TSearchOption.soAllDirectories)) = 2);
  Check('get directories', Length(TDirectory.GetDirectories(Tree)) >= 1);
  Check('of a missing one', Raises(procedure begin TDirectory.GetFiles(P('none')) end, EDirectoryNotFoundException));
  TDirectory.Copy(Tree, P('tree2'));
  Expect('copied', TFile.ReadAllText(P('tree2/a/b/f1.txt')) + TFile.ReadAllText(P('tree2/odd*?.txt')), '13');
  Check('links copied as links', OsIsLink(P('tree2/link')) and OsIsLink(P('tree2/dangling')) and
    not OsIsLink(P('tree2/a')));
  Check('not into itself', Raises(procedure begin TDirectory.Copy(Tree, Tree + '/a/c') end, EArgumentException));
  TDirectory.Move(P('tree2'), P('tree3'));
  Check('moved', not TDirectory.Exists(P('tree2')) and TFile.Exists(P('tree3/a/b/f1.txt')));
  TDirectory.CreateDirectory(P('into'));
  TDirectory.Move(P('tree3'), P('into'));
  Check('moved into one that is there', not TDirectory.Exists(P('tree3')) and TFile.Exists(P('into/a/b/f1.txt')) and
    OsIsLink(P('into/link')));
  TDirectory.CreateDirectory(P('from/a'));
  TDirectory.CreateDirectory(P('meets/a'));
  TFile.WriteAllText(P('from/first'), 'new');
  TFile.WriteAllText(P('from/a/same'), 'new');
  TFile.WriteAllText(P('meets/a/same'), 'old');
  Check('a name that is taken', Raises(procedure begin TDirectory.Move(P('from'), P('meets')) end, EInOutError));
  Check('and nothing moved', TFile.Exists(P('from/first')) and TFile.Exists(P('from/a/same')) and
    not TFile.Exists(P('meets/first')) and (TFile.ReadAllText(P('meets/a/same')) = 'old'));
  Check('delete a full one', Raises(procedure begin TDirectory.Delete(P('into')) end, EInOutError));
  TDirectory.CreateDirectory(P('kept'));
  TFile.WriteAllText(P('kept/x'), 'x');
  TFile.CreateSymLink(P('into/out'), P('kept'));
  TDirectory.Delete(P('into'), True);
  Check('delete all, not behind a link', not TDirectory.Exists(P('into')) and TFile.Exists(P('kept/x')));
  Check('is empty', not TDirectory.IsEmpty(P('kept') + '/'));
  var Files: IFileSystem := TFolderFileSystem.Create(Tree);
  Expect('virtual files', Files.ReadText('/a/b/f1.txt'), '1');
end;

procedure TestSystem;
var
  Error: Cardinal;
  Buffer: array[0..3] of AnsiChar;
  Empty: Boolean;
  Major, Minor, Release, Build: Word;
begin
  TAtomicFile.WriteAllText(P('atomic'), 'one');
  FileSetAttr(P('atomic'), 0);
  TAtomicFile.WriteAllText(P('atomic'), 'two');
  Expect('atomic', TFile.ReadAllText(P('atomic')), 'two');
  Check('no error', not OsReplaceFile(P('none'), P('atomic'), Error) and (Error = 2));
  Check('same file', OsIsSameFile(P('atomic'), Dir + '/./atomic') and not OsIsSameFile(P('atomic'), P('kept')));
  var Handle := OsOpenShared(P('atomic'), Error);
  Check('read at', (OsReadAt(Handle, 1, @Buffer, 4) = 2) and (Buffer[0] = 'w') and (OsReadAt(Handle, 9, @Buffer, 4) = 0));
  FileClose(Handle);
  Check('open shared of none', (OsOpenShared(P('none'), Error) = THandle(-1)) and (Error = 2));
  Handle := OsOpenAppend(P('append'), Empty);
  Check('append', Empty and (FileWrite(Handle, Buffer, 1) = 1) and OsFlushHandle(Handle));
  FileClose(Handle);
  FileClose(OsOpenAppend(P('append'), Empty));
  Check('append to a full one', not Empty and OsFlushFile(P('append')));
  var First := TRandom.CreateAutoSeed;
  var Second := TRandom.CreateAutoSeed;
  Check('random', First.NextUInt64 <> Second.NextUInt64);
  Check('no version', not OsFileVersion(ParamStr(0), Major, Minor, Release, Build));
  setenv('LC_ALL', 'ko_KR.UTF-8', 1);
  Expect('language', OsDisplayLanguage, 'ko-KR');
  setenv('LC_ALL', 'C', 1);
  Expect('no language', OsDisplayLanguage, '');
  Check('regular expression', TRegEx.IsMatch('가나 123', '^[가-힣]+\s\d+$'));
end;

procedure TestLocks;
const
  Rounds = 20000;
var
  Lock: TSlimLock;
  Total, Seen, Bad: Integer;
  Section: TRTLCriticalSection;
  Queue: Integer;

  function NewUser(Writer: Boolean): TThread;
  begin
    Result := TThread.CreateAnonymousThread(procedure
      begin
        for var J := 1 to Rounds do
          if Writer then
          begin
            Lock.BeginWrite;
            Inc(Total);
            Lock.EndWrite;
          end
          else
          begin
            Lock.BeginRead;
            var Before := Total;
            for var K := 1 to 20 do
              if Total <> Before then
                AtomicIncrement(Bad);
            Lock.EndRead;
          end;
      end);
    Result.FreeOnTerminate := False;
  end;

begin
  Lock := Default(TSlimLock);
  Total := 0;
  Bad := 0;
  var Threads: TArray<TThread>;
  for var I := 1 to 8 do
  begin
    Threads := Threads + [NewUser(I <= 4)];
  end;
  for var Thread in Threads do
    Thread.Start;
  for var Thread in Threads do
  begin
    Thread.WaitFor;
    Thread.Free;
  end;
  WriteLn('     total ', Total, ' bad ', Bad);
  Check('slim lock', (Total = 4 * Rounds) and (Bad = 0));
  Check('is free after', Lock.TryBeginWrite and not Lock.TryBeginRead);
  Lock.EndWrite;
  Check('read twice', Lock.TryBeginRead and Lock.TryBeginRead and not Lock.TryBeginWrite);
  Lock.EndRead;
  Lock.EndRead;
  Check('and free', Lock.TryBeginWrite);
  Lock.EndWrite;

  InitCriticalSection(Section);
  Queue := 0;
  Seen := 0;
  var Condition := TConditionVariableCS.Create;
  var Reader := TThread.CreateAnonymousThread(procedure
    begin
      while Seen < Rounds do
      begin
        EnterCriticalSection(Section);
        while Queue = 0 do
          Condition.WaitFor(Section);
        Inc(Seen, Queue);
        Queue := 0;
        LeaveCriticalSection(Section);
      end;
    end);
  Reader.FreeOnTerminate := False;
  Reader.Start;
  for var I := 1 to Rounds do
  begin
    EnterCriticalSection(Section);
    Inc(Queue);
    LeaveCriticalSection(Section);
    Condition.Release;
  end;
  Reader.WaitFor;
  Reader.Free;
  Check('condition', Seen = Rounds);
  EnterCriticalSection(Section);
  var Start := GetTickCount64;
  Condition.WaitFor(Section, 50);
  Check('condition times out', (GetTickCount64 - Start >= 45) and (GetTickCount64 - Start < 2000));
  LeaveCriticalSection(Section);
  Condition.Free;
  DoneCriticalSection(Section);
end;

procedure TestZones;
  function InZone(const AId, AUtc: string): string;
  begin
    Result := FormatDateTime('yyyy-mm-dd hh:nn', TTimeZoneExt.FindById(AId).ToLocalTime(ISO8601ToDate(AUtc, True)));
  end;
  function ToUtc(const AId, ALocal: string): string;
  begin
    Result := FormatDateTime('yyyy-mm-dd hh:nn', TTimeZoneExt.FindById(AId).ToUniversalTime(ISO8601ToDate(ALocal, True)));
  end;
begin
  Check('ids', Length(TTimeZoneExt.GetSystemTimeZoneIds) > 200);
  Expect('Seoul', InZone('Asia/Seoul', '2026-07-01T00:00:00'), '2026-07-01 09:00');
  Expect('Seoul in 1988', InZone('Asia/Seoul', '1988-07-01T00:00:00'), '1988-07-01 10:00');
  Expect('New York before', InZone('America/New_York', '2026-03-08T06:59:00'), '2026-03-08 01:59');
  Expect('New York after', InZone('America/New_York', '2026-03-08T07:00:00'), '2026-03-08 03:00');
  Expect('New York in 2060', InZone('America/New_York', '2060-07-01T12:00:00'), '2060-07-01 08:00');
  Expect('Sydney in January', InZone('Australia/Sydney', '2050-01-15T00:00:00'), '2050-01-15 11:00');
  Expect('Sydney in July', InZone('Australia/Sydney', '2050-07-15T00:00:00'), '2050-07-15 10:00');
  Expect('Kathmandu', InZone('Asia/Kathmandu', '2026-01-01T00:00:00'), '2026-01-01 05:45');
  Expect('twice: the standard one', ToUtc('America/New_York', '2026-11-01T01:30:00'), '2026-11-01 06:30');
  Expect('skipped', ToUtc('America/New_York', '2026-03-08T02:30:00'), '2026-03-08 07:30');
  Expect('Berlin', ToUtc('Europe/Berlin', '2026-06-01T12:00:00'), '2026-06-01 10:00');
  Check('has daylight', TTimeZoneExt.FindById('Europe/Dublin').SupportsDaylightSavingTime(2026) and
    not TTimeZoneExt.FindById('Asia/Seoul').SupportsDaylightSavingTime(2026));
  Check('is daylight', TTimeZoneExt.FindById('Europe/Dublin').IsDaylightSavingTime(EncodeDate(2026, 7, 1)) and
    not TTimeZoneExt.FindById('Europe/Dublin').IsDaylightSavingTime(EncodeDate(2026, 1, 1)));
  Expect('names', TTimeZoneExt.FindById('Asia/Seoul').Names.StandardName, 'KST');
  Check('unknown', Raises(procedure begin TTimeZoneExt.FindById('../../../etc/passwd') end, EDateError));
  WriteLn('     here: ', TTimeZoneExt.Local.Names.Id);
end;

procedure TestServices;
var
  Sum, Main: Integer;
  Base: Pointer;
  FileName: AnsiString;
  Exe: TExeFile;
  Offset, Size: LongInt;
begin
  Sum := 0;
  var Waiter := TThread.CreateAnonymousThread(procedure
    begin
      Sum := TAsync.Await<Integer>(function: Integer begin Result := 42 end);
    end);
  Waiter.FreeOnTerminate := False;
  Waiter.Start;
  Waiter.WaitFor;
  Waiter.Free;
  Check('await', Sum = 42);
  Sum := 0;
  Main := 0;
  TAsync.ParallelFor(1, 100, procedure(I: Integer) begin AtomicIncrement(Sum, I) end, procedure begin Inc(Main) end);
  TAsync.Run(procedure begin Sleep(10) end, procedure begin Inc(Main) end, nil);
  TAsync.Delay(20, procedure begin Inc(Main) end);
  var Start := GetTickCount64;
  while (Main < 3) and (GetTickCount64 - Start < 5000) do
    CheckSynchronize(10);
  Check('async', (Sum = 5050) and (Main = 3));

  var Handler: ILogHandler := TLogFileHandler.Create(P('logs'));
  TLog.Instance.AddHandler(Handler);
  TLog.Instance.Info('로그 한 줄');
  Handler.Flush;
  Handler.Close;
  TLog.Instance.RemoveHandler(Handler);
  Handler := nil;
  var Logs := TDirectory.GetFiles(P('logs'), '*.log');
  Check('log', (Length(Logs) = 1) and TFile.ReadAllText(Logs[0]).Contains('로그 한 줄'));

  setenv('XDG_CONFIG_HOME', '', 1);
  setenv('XDG_DATA_HOME', '', 1);
  setenv('HOME', PAnsiChar(UTF8Encode(Dir)), 1);
  TAppInfo.Company := 'Firm';
  TAppInfo.Title := 'App';
  var Paths := TAppInfo.Paths;
  Expect('config', Paths.Config, Dir + '/.config/Firm/App');
  Expect('data', Paths.Data, Dir + '/.local/share/Firm/App');
  Expect('cache', Paths.Cache, Dir + '/.cache/Firm/App');
  Expect('machine', Paths.Machine, '/var/lib/Firm/App');
  Expect('settings', Paths.SettingsFile('config'), Dir + '/.config/Firm/App/config.json');
  Expect('state', Paths.StateFile, Dir + '/.local/share/Firm/App/state.json');
  Expect('a chosen folder', Paths.PlaceOf(slCustom, Dir + '/set/').FileOf('settings'), Dir + '/set/App.settings.json');
  Check('not a full path', Raises(procedure begin Paths.PlaceOf(slCustom, 'set') end, ESettingsLocation));
  Expect('resources', Paths.Resources, ExtractFilePath(ParamStr(0)) + 'data');

  TDirectory.CreateDirectory(P('lang'));
  TFile.WriteAllText(P('lang/ko.lang'), 'hello=안녕'#10);
  Expect('language default', SLangDef('no.such.key', 'fallback'), 'fallback');

  GetModuleByAddr(@TestServices, Base, FileName);
  Check('module of an address', (Base <> nil) and (string(FileName) = ParamStr(0)));
  Check('its sections', OpenExeFile(Exe, FileName) and FindExeSection(Exe, '.text', Offset, Size) and (Size > 1000));
  CloseExeFile(Exe);
end;

procedure TestNumbers;
var
  Amount: Currency;
  Third: Double;
begin
  Check('the highest amount', TryStrToCurr('922337203685477.5807', Amount, TFormatSettings.Invariant) and (PInt64(@Amount)^ = High(Int64)));
  Check('an amount beyond it', not TryStrToCurr('922337203685477.5808', Amount, TFormatSettings.Invariant));
  Check('the lowest amount', TryStrToCurr('-922337203685477.5808', Amount, TFormatSettings.Invariant) and (PInt64(@Amount)^ = Low(Int64)));
  Check('a half ten thousandth', TryStrToCurr('1234.56785', Amount, TFormatSettings.Invariant) and (PInt64(@Amount)^ = 12345679));
  Third := 1 / 3;
  Expect('fifteen digits', Format('%g', [Third], TFormatSettings.Invariant), '0.333333333333333');
  setenv('LUMI_FILETEST', 'later', 1);
  Expect('a variable set later', GetEnvironmentVariable('LUMI_FILETEST'), 'later');
end;

begin
  Dir := TPath.Combine(TPath.GetTempPath, 'lumi-filetest-' + GetTickCount64.ToString);
  TDirectory.CreateDirectory(Dir);
  try
    TestPaths;
    TestFiles;
    TestFolders;
    TestSystem;
    TestLocks;
    TestZones;
    TestServices;
    TestNumbers;
  except
    on E: Exception do
    begin
      Inc(Failures);
      WriteLn('FAIL stopped: ', E.ClassName, ' ', E.Message);
    end;
  end;
  TDirectory.Delete(Dir, True);
  Check('all gone', not TDirectory.Exists(Dir));
  WriteLn('failures: ', Failures);
  Halt(Failures);
end.
