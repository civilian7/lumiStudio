/// <summary>The rtl units over System.Internal.OsApi (2026-12-21): replacing a file in one step, file times, the log
/// file, a condition variable, the random seed, the display language and the program's version.</summary>
unit OsLayerTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.DateUtils,
  System.SyncObjs,
  fpcunit,
  testregistry,
  TestChk,
  System.Json,
  System.JsonHelpers,
  System.AtomicFile,
  System.IOUtilsExt,
  System.DateUtilsExt,
  System.SyncObjsExt,
  System.Log,
  System.Random,
  System.Lang,
  System.Utils,
  System.Internal.SharedTypes;
{$ENDREGION}

type
  TOsLayerTests = class(TTestCase)
  private
    FDir: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AtomicFile_ReplacesAndLeavesNoTemp;
    procedure JsonSave_ReplacesExisting;
    procedure FileTimes_LocalTimeRoundTrips;
    procedure FileTime_ToLocalTime;
    procedure Move_ReplacesTarget;
    procedure LogFile_NewFileStartsWithBom;
    procedure Condition_TimesOut;
    procedure Random_AutoSeedsDiffer;
    procedure Language_IsKoreanOrEnglish;
    procedure AppVersion_HasFourParts;
  end;

implementation

procedure TOsLayerTests.SetUp;
begin
  FDir := TPath.Combine(TPath.GetTempPath, 'lumi-oslayer-' + IntToStr(Random(MaxInt)));
  TDirectory.CreateDirectory(FDir);
end;

procedure TOsLayerTests.TearDown;
begin
  if TDirectory.Exists(FDir) then
    TDirectory.Delete(FDir, True);
end;

procedure TOsLayerTests.AtomicFile_ReplacesAndLeavesNoTemp;
begin
  var Path := TPath.Combine(FDir, 'a.bin');
  TAtomicFile.WriteAllBytes(Path, TEncoding.UTF8.GetBytes('first'));
  TAtomicFile.WriteAllBytes(Path, TEncoding.UTF8.GetBytes('second'));
  Chk.AreEqual('second', TEncoding.UTF8.GetString(TFile.ReadAllBytes(Path)), 'the second write replaced the first');
  Chk.AreEqual(1, Length(TDirectory.GetFiles(FDir)), 'no temporary file is left');
end;

procedure TOsLayerTests.JsonSave_ReplacesExisting;
begin
  var Path := TPath.Combine(FDir, 'a.json');
  var Obj := TJsonObject.Create;
  try
    Obj.S['name'] := 'one';
    TJsonHelper.SaveObjectToFile(Obj, Path);
    Obj.S['name'] := 'two';
    TJsonHelper.SaveObjectToFile(Obj, Path);
  finally
    Obj.Free;
  end;
  var Loaded := TJsonHelper.LoadObjectFromFile(Path);
  try
    Chk.AreEqual('two', Loaded.S['name'], 'the second save replaced the first');
  finally
    Loaded.Free;
  end;
  Chk.IsFalse(TFile.Exists(Path + '.tmp'), 'no temporary file is left');
end;

procedure TOsLayerTests.FileTimes_LocalTimeRoundTrips;
begin
  var Path := TPath.Combine(FDir, 't.txt');
  TFile.WriteAllText(Path, 'x');
  { a summer and a winter date: the local time is taken by the rules of its own date }
  for var Stamp in [EncodeDateTime(2024, 7, 15, 10, 30, 0, 0), EncodeDateTime(2024, 1, 15, 10, 30, 0, 0)] do
  begin
    Chk.IsTrue(TFileUtils.SetLastWriteTime(Path, Stamp), 'set');
    Chk.IsTrue(Abs(SecondsBetween(TFile.GetLastWriteTime(Path), Stamp)) <= 1,
      'read back as it was set: ' + DateTimeToStr(TFile.GetLastWriteTime(Path)));
  end;
  { a folder too }
  Chk.IsTrue(TFileUtils.SetLastWriteTime(FDir, EncodeDateTime(2023, 3, 1, 8, 0, 0, 0)), 'a folder');
end;

procedure TOsLayerTests.FileTime_ToLocalTime;
begin
  { 2024-01-01 00:00 UTC: 133485408000000000 ticks of 100 ns since 1601 }
  var Ticks: UInt64 := 133485408000000000;
  var FileTime: TFileTime;
  FileTime.dwLowDateTime := Cardinal(Ticks);
  FileTime.dwHighDateTime := Cardinal(Ticks shr 32);
  Chk.IsTrue(SameDateTime(EncodeDateTime(2024, 1, 1, 0, 0, 0, 0), TTimeZone.Local.ToUniversalTime(TDateTime.Create(FileTime))),
    'a FILETIME is UTC, given as local time');
end;

procedure TOsLayerTests.Move_ReplacesTarget;
begin
  var Source := TPath.Combine(FDir, 's.txt');
  var Target := TPath.Combine(FDir, 'd.txt');
  TFile.WriteAllText(Source, 'new');
  TFile.WriteAllText(Target, 'old');
  Chk.IsTrue(TFileUtils.Move(Source, Target), 'moved');
  Chk.AreEqual('new', TFile.ReadAllText(Target), 'the target is replaced');
  Chk.IsFalse(TFile.Exists(Source), 'the source is gone');
end;

procedure TOsLayerTests.LogFile_NewFileStartsWithBom;
begin
  var Handler := TLogFileHandler.Create(FDir);
  try
    var Entry := Default(TLogEntry);
    Entry.Timestamp := Now;
    Entry.Level := llInfo;
    Entry.Tag := 'test';
    Entry.Text := '한글 줄';
    Handler.Write(Entry);
    Handler.Write(Entry);
    Handler.Flush;
    var Name := Handler.CurrentFileName;
    Handler.Close;
    var Bytes := TFile.ReadAllBytes(Name);
    Chk.IsTrue((Length(Bytes) > 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF), 'a UTF-8 BOM first');
    var Text := TEncoding.UTF8.GetString(Bytes, 3, Length(Bytes) - 3);
    Chk.AreEqual(2, Text.CountChar(#10), 'two lines, one BOM: ' + Text);
    Chk.IsTrue(Text.Contains('한글 줄'), 'the text in UTF-8');
  finally
    Handler.Free;
  end;
end;

procedure TOsLayerTests.Condition_TimesOut;
var
  Section: TRTLCriticalSection;
begin
  InitCriticalSection(Section);
  var Condition := TConditionVariableCS.Create;
  try
    EnterCriticalSection(Section);
    try
      Chk.IsTrue(Condition.WaitFor(Section, 20) = wrTimeout, 'no wake: timed out');
    finally
      LeaveCriticalSection(Section);
    end;
  finally
    Condition.Free;
    DoneCriticalSection(Section);
  end;
end;

procedure TOsLayerTests.Random_AutoSeedsDiffer;
begin
  var First := TRandom.CreateAutoSeed;
  var Second := TRandom.CreateAutoSeed;
  Chk.IsTrue(First.NextUInt64 <> Second.NextUInt64, 'two automatic seeds give two sequences');
end;

procedure TOsLayerTests.Language_IsKoreanOrEnglish;
begin
  var Language := SCResolveLanguage('auto');
  Chk.IsTrue((Language = 'ko') or (Language = 'en'), 'the display language: ' + Language);
  Chk.AreEqual('ja', SCResolveLanguage('JA'), 'a setting wins');
end;

procedure TOsLayerTests.AppVersion_HasFourParts;
begin
  var Version := GetAppVersion;
  Chk.AreEqual(4, Length(Version.Split(['.'])), 'four numbers: ' + Version);
end;

initialization
  RegisterTest(TOsLayerTests);

end.
