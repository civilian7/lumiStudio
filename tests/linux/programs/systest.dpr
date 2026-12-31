program systest;
{ System.SysUtils and System.Classes on Linux: files, directories, find-first,
  environment, time and locale, errors, Korean text, threads and locks. }
uses
  {$IFDEF WITH_CTHREADS}cthreads,{$ENDIF}
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Math,
  System.DateUtils,
  System.Diagnostics;

var
  Failures: Integer;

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

procedure TestFiles;
var
  Dir, F, F2: string;
  H: THandle;
  Data: TBytes;
  Search: TSearchRec;
  Count: Integer;
  Stream: TFileStream;
  Lines: TStringList;
  Age: TDateTime;
begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'lumi-systest-' + IntToStr(GetTickCount64);
  Check('create directory', CreateDir(Dir) and DirectoryExists(Dir));
  Check('force directories', ForceDirectories(Dir + '/가/나') and DirectoryExists(Dir + '/가/나'));

  F := Dir + '/한글 파일.txt';
  H := FileCreate(F);
  Check('file create', H <> THandle(-1));
  Data := TEncoding.UTF8.GetBytes('안녕하세요');
  Check('file write', FileWrite(H, Data[0], Length(Data)) = Length(Data));
  Check('file seek', FileSeek(H, 0, soFromBeginning) = 0);
  FillChar(Data[0], Length(Data), 0);
  Check('file read', (FileRead(H, Data[0], Length(Data)) = Length(Data)) and
    (TEncoding.UTF8.GetString(Data) = '안녕하세요'));
  FileClose(H);
  Check('file exists', FileExists(F) and not DirectoryExists(F));
  Check('file age', FileAge(F, Age) and (Abs(Age - Now) < 1 / 24));
  Check('set file date', (FileSetDate(F, DateTimeToFileDate(EncodeDate(2020, 3, 4) + EncodeTime(5, 6, 8, 0))) = 0)
    and FileAge(F, Age) and (FormatDateTime('yyyy-mm-dd hh:nn:ss', Age) = '2020-03-04 05:06:08'));

  F2 := Dir + '/b.dat';
  Stream := TFileStream.Create(F2, fmCreate);
  try
    Stream.WriteBuffer(Data[0], Length(Data));
    Check('file stream size', Stream.Size = Length(Data));
  finally
    Stream.Free;
  end;
  Check('rename does not overwrite', not RenameFile(F2, F) and FileExists(F2));
  Check('rename', RenameFile(F2, Dir + '/c.dat') and FileExists(Dir + '/c.dat'));
  Check('read only', (FileSetAttr(Dir + '/c.dat', faReadOnly) = 0) { root may write whatever the mode says }
    and ((FileGetAttr(Dir + '/c.dat') and faReadOnly) <> 0));
  FileSetAttr(Dir + '/c.dat', faNormal);

  Lines := TStringList.Create;
  try
    Lines.Add('첫째 줄');
    Lines.Add('둘째 줄');
    Lines.SaveToFile(Dir + '/l.txt', TEncoding.UTF8);
    Lines.Clear;
    Lines.LoadFromFile(Dir + '/l.txt', TEncoding.UTF8);
    Check('string list file', (Lines.Count = 2) and (Lines[1] = '둘째 줄'));
  finally
    Lines.Free;
  end;

  Count := 0;
  if FindFirst(Dir + '/*.*', faAnyFile, Search) = 0 then
  try
    repeat
      if (Search.Name <> '.') and (Search.Name <> '..') then
        Inc(Count);
    until FindNext(Search) <> 0;
  finally
    FindClose(Search);
  end;
  Check('find all', Count = 4);   { 가, 한글 파일.txt, c.dat, l.txt }
  Count := 0;
  if FindFirst(Dir + '/*.txt', faAnyFile, Search) = 0 then
  try
    repeat
      Inc(Count);
      if Search.Name = '한글 파일.txt' then
        Check('find size and time', (Search.Size = 15) and
          (FormatDateTime('yyyy', Search.TimeStamp) = '2020'));
    until FindNext(Search) <> 0;
  finally
    FindClose(Search);
  end;
  Check('find by mask', Count = 2);
  Check('find nothing', FindFirst(Dir + '/*.none', faAnyFile, Search) <> 0);

  Check('delete files', DeleteFile(F) and DeleteFile(Dir + '/c.dat') and DeleteFile(Dir + '/l.txt'));
  Check('remove directories', RemoveDir(Dir + '/가/나') and RemoveDir(Dir + '/가') and RemoveDir(Dir)
    and not DirectoryExists(Dir));
end;

procedure TestEnvironment;
begin
  Check('environment', GetEnvironmentVariable('HOME') <> '');
  Check('environment list', GetEnvironmentVariableCount > 0);
  Check('command', ExecuteProcess('/bin/sh', '-c "exit 7"', []) = 7);
  Check('current directory', (GetCurrentDir <> '') and SetCurrentDir('/tmp') and (GetCurrentDir = '/tmp'));
  Check('expand file name', ExpandFileName('a/../b') = '/tmp/b');
  Check('program name', ExtractFileName(ParamStr(0)) <> '');
  Check('module name', GetModuleName(HInstance) <> '');
  Check('user dir', GetUserDir <> '');
  Check('config dir', GetAppConfigDir(False) <> '');
end;

procedure TestTimeAndLocale;
var
  T: TDateTime;
  F: TFormatSettings;
  Start: UInt64;
  Guid: TGUID;
begin
  T := Now;
  Check('now', (StrToInt(FormatDateTime('yyyy', T)) >= 2026) and (Frac(T) > 0));
  Start := GetTickCount64;
  Sleep(60);
  Check('tick count and sleep', (GetTickCount64 - Start >= 55) and (GetTickCount64 - Start < 2000));
  Check('format date', FormatDateTime('yyyy-mm-dd', EncodeDate(2026, 12, 30)) = '2026-12-30');
  F := FormatSettings;
  Check('locale settings', (F.DecimalSeparator <> #0) and (F.ShortDateFormat <> '') and (F.LongMonthNames[1] <> ''));
  Check('float round trip', StrToFloat(FloatToStr(3.5)) = 3.5);
  Check('date round trip', StrToDate(DateToStr(EncodeDate(2026, 1, 2))) = EncodeDate(2026, 1, 2));
  Check('guid', (CreateGUID(Guid) = 0) and (GUIDToString(Guid) <> '{00000000-0000-0000-0000-000000000000}'));
  WriteLn('     locale: date=', F.ShortDateFormat, ' time=', F.LongTimeFormat, ' month1=', F.LongMonthNames[1],
    ' offset=', GetLocalTimeOffset);
end;

procedure TestErrors;
var
  Code: Integer;
  Raised: Boolean;
  Zero: Integer;
  P: ^Integer;
  Event: TEvent;
begin
  Check('open missing file', FileOpen('/nonexistent/x', fmOpenRead) = THandle(-1));
  Code := GetLastOSError;
  Check('last error text', (Code <> 0) and (SysErrorMessage(Code) <> ''));
  Raised := False;
  try
    RaiseLastOSError(2);
  except
    on E: EOSError do
      Raised := E.ErrorCode = 2;
  end;
  Check('EOSError', Raised);
  Raised := False;
  try
    Zero := 0;
    Code := 1 div Zero;
    WriteLn(Code);
  except
    on E: EDivByZero do
      Raised := True;
  end;
  Check('EDivByZero', Raised);
  Raised := False;
  try
    P := nil;
    P^ := 1;
  except
    on E: EAccessViolation do
      Raised := True;
  end;
  Check('EAccessViolation', Raised);
  Raised := False;
  try
    TFileStream.Create('/nonexistent/x', fmOpenRead).Free;
  except
    on E: EFOpenError do
      Raised := True;
  end;
  Check('EFOpenError', Raised);
  Raised := False;
  try
    Event := TEvent.Create(nil, True, False, 'named');
    Event.Free;
  except
    on E: ENotImplemented do
      Raised := True;
  end;
  Check('named event raises', Raised);
  Raised := False;
  try
    LoadPackage('x.so');
  except
    on E: EPackageError do
      Raised := True;
  end;
  Check('LoadPackage raises', Raised);
end;

procedure TestText;
var
  S: string;
  U: UTF8String;
  B: TBytes;
  Raw: RawByteString;
  Refused: Boolean;
begin
  S := '한글 텍스트 Abc';
  U := UTF8Encode(S);
  Check('UTF-8 length', Length(U) = 2 * 3 + 1 + 3 * 3 + 1 + 3);
  Check('UTF-8 round trip', UTF8ToString(U) = S);
  Check('default is UTF-8', Length(TEncoding.Default.GetBytes(S)) = Length(U));
  Check('ansi round trip', string(AnsiString(S)) = S);
  try
    B := TEncoding.GetEncoding(949).GetBytes('한글');
    Check('code page 949', (Length(B) = 4) and (B[0] = $C7) and (B[1] = $D1)
      and (TEncoding.GetEncoding(949).GetString(B) = '한글'));
  except
    { gconv.sh gives the converters; without them the text must not become '??' }
    on E: EEncodingError do
    begin
      Check('code page 949 without a converter: ' + E.Message,
        (GetEnvironmentVariable('GCONV_PATH') = '') and E.Message.Contains('949'));
      Refused := False;
      try
        S := TEncoding.GetEncoding(949).GetString(TBytes.Create($C7, $D1));
      except
        on EEncodingError do
          Refused := True;
      end;
      Check('code page 949 to Unicode raises too', Refused);
      S := '한글 텍스트 Abc';
    end;
  end;
  Check('upper case', AnsiUpperCase('abc 한글 é') = 'ABC 한글 É');
  Check('compare text', (AnsiCompareText('ABC한글', 'abc한글') = 0) and (CompareStr('가', '나') < 0)
    and (AnsiCompareStr('가', '나') < 0));
  Check('format', Format('%s-%d-%.2f', ['값', 12, 1.5]) = '값-12-1' + FormatSettings.DecimalSeparator + '50');
  Raw := UTF8Encode('가');
  Check('raw bytes', Length(Raw) = 3);
end;

function CHypot(X, Y: Double): Double; cdecl; external 'libm.so.6' name 'hypot' delayed;
function NoLibrary: Integer; cdecl; external 'odbc32.dll' name 'SQLAllocHandle' delayed;
function NoSymbol: Integer; cdecl; external 'libm.so.6' name 'nosuchfunction' delayed;

procedure TestDelayed;
begin
  Check('delayed call', CHypot(3, 4) = 5);
  try
    NoLibrary;
    Check('delayed: no library', False);
  except
    on E: EExternalException do
      Check('delayed: no library: ' + E.Message, E.Message.Contains('odbc32.dll') and E.Message.Contains('SQLAllocHandle'));
  end;
  try
    NoSymbol;
    Check('delayed: no symbol', False);
  except
    on E: EExternalException do
      Check('delayed: no symbol: ' + E.Message, E.Message.Contains('libm.so.6') and E.Message.Contains('nosuchfunction'));
  end;
end;

procedure TestThreads;
var
  Thread: TThread;
  Total, Done: Integer;
  Semaphore: TSemaphore;
  Mutex: TMutex;
begin
  Total := 0;
  Done := 0;
  Thread := TThread.CreateAnonymousThread(
    procedure
    begin
      TInterlocked.Add(Total, 5);
      TThread.Synchronize(nil, procedure begin Inc(Done); end);
    end);
  Thread.FreeOnTerminate := False;
  Thread.Start;
  Thread.WaitFor;
  Check('thread and synchronize', (Total = 5) and (Done = 1) and Thread.Finished);
  Thread.Free;

  Thread := TThread.CreateAnonymousThread(procedure begin Sleep(100); end);
  Thread.FreeOnTerminate := False;
  Thread.Start;
  Check('bounded wait times out', not Thread.WaitFor(1));
  Check('bounded wait', Thread.WaitFor(5000));
  Thread.Free;

  Semaphore := TSemaphore.Create(nil, 1, 2, '');
  Check('semaphore', (Semaphore.WaitFor(0) = wrSignaled) and (Semaphore.WaitFor(10) = wrTimeout));
  Semaphore.Release;
  Check('semaphore released', Semaphore.WaitFor(0) = wrSignaled);
  Semaphore.Free;

  Mutex := TMutex.Create;
  Mutex.Acquire;
  Done := -1;
  Thread := TThread.CreateAnonymousThread(procedure begin Done := Ord(Mutex.WaitFor(20) = wrTimeout); end);
  Thread.FreeOnTerminate := False;
  Thread.Start;
  Thread.WaitFor;
  Thread.Free;
  Mutex.Release;
  Check('mutex held by another thread', Done = 1);
  Mutex.Free;
  Check('cpu count and usage', TThread.ProcessorCount >= 1);
end;

procedure TestAssembler;
{ the routines written in assembler keep Windows' registers here: each answers as on Windows }
var
  S, C: Extended;
  Q, R: Integer;
  W1, W2: DWord;
  A, B: string;
  I: Integer;
  Ok: Boolean;
begin
  Ok := True;
  A := '';
  for I := 0 to 80 do
  begin
    A := A + Chr(Ord('a') + I mod 26);
    B := UpperCase(A);
    Ok := Ok and SameText(A, B) and (CompareText(A, B) = 0) and not SameText(A, B + 'x')
      and (CompareText(A + 'a', B + 'B') < 0) and (CompareText(B + 'c', A + 'b') > 0)
      and not SameText(A + '1', B + '2');
  end;
  Check('SameText and CompareText', Ok);
  Check('StrComp', (System.SysUtils.StrComp(PAnsiChar('abcdefgh'), PAnsiChar('abcdefgh')) = 0) and
    (System.SysUtils.StrComp(PAnsiChar('abcde'), PAnsiChar('abcdf')) < 0));
  SinCos(Pi / 6, S, C);
  Check('SinCos', (Abs(S - 0.5) < 1E-9) and (Abs(C - Sqrt(3) / 2) < 1E-9));
  Check('ArcTan2, Log2, Tan', (Abs(ArcTan2(1, 1) - Pi / 4) < 1E-9) and (Abs(Log2(8) - 3) < 1E-9)
    and (Abs(Tan(Pi / 4) - 1) < 1E-9));
  DivMod(Integer(17), Integer(5), Q, R);
  DivMod(DWord(100), DWord(7), W1, W2);
  Check('DivMod', (Q = 3) and (R = 2) and (W1 = 14) and (W2 = 2));
  { literals are Extended here, so results are compared within a tolerance }
  Check('RoundTo', (Abs(RoundTo(Double(1234.5678), -2) - 1234.57) < 1E-9) and (Abs(RoundTo(Single(2.25), -1) - 2.3) < 1E-6)
    and (Abs(RoundTo(Double(1234567.0), 2) - 1234600.0) < 1E-6) and (Abs(RoundToExact(Double(2.675), -2) - 2.67) < 1E-9));
end;

procedure TestLocks;
var
  Guard: TObject;
  Light: TLightweightEvent;
  Lock: TLightweightMREW;
  Thread: TThread;
  Got: Integer;
  Watch: TStopwatch;
begin
  Guard := TObject.Create;
  TMonitor.Enter(Guard);
  Check('monitor recursion', TMonitor.TryEnter(Guard));
  TMonitor.Exit(Guard);
  Check('monitor wait times out', not TMonitor.Wait(Guard, 10));
  TMonitor.Exit(Guard);
  Guard.Free;
  Light := TLightweightEvent.Create;
  Thread := TThread.CreateAnonymousThread(procedure begin Sleep(30); Light.SetEvent; end);
  Thread.FreeOnTerminate := False;
  Thread.Start;
  Check('lightweight event', Light.WaitFor(5000) = wrSignaled);
  Thread.WaitFor;
  Thread.Free;
  Light.Free;
  Lock.BeginRead;
  Check('readers share', Lock.TryBeginRead);
  Lock.EndRead;
  Check('writer waits for readers', not Lock.TryBeginWrite and not Lock.TryBeginWrite(10));
  Lock.EndRead;
  Lock.BeginWrite;
  Got := -1;
  Thread := TThread.CreateAnonymousThread(procedure begin Got := Ord(not Lock.TryBeginRead(10)); end);
  Thread.FreeOnTerminate := False;
  Thread.Start;
  Thread.WaitFor;
  Thread.Free;
  Lock.EndWrite;
  Check('writer excludes readers', Got = 1);
  Watch := TStopwatch.StartNew;
  Sleep(50);
  Check('stopwatch', (Watch.ElapsedMilliseconds >= 45) and (Watch.ElapsedMilliseconds < 2000));
  Check('time zone', (TTimeZone.Local.ID <> '') and (TTimeZone.Local.ToUniversalTime(Now) <> 0));
  WriteLn('     zone: ', TTimeZone.Local.ID, ' ', TTimeZone.Local.DisplayName);
end;

begin
  Failures := 0;
  TestFiles;
  TestEnvironment;
  TestTimeAndLocale;
  TestErrors;
  TestText;
  TestDelayed;
  TestThreads;
  TestAssembler;
  TestLocks;
  WriteLn('failures: ', Failures);
  Halt(Failures);
end.
