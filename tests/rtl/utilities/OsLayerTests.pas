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
  System.SyncObjsExt,
  System.Log,
  System.Random,
  System.Lang,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ENDIF}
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
    procedure LogFile_NewFileStartsWithBom;
    procedure Condition_TimesOut;
    procedure Random_AutoSeedsDiffer;
    procedure Language_IsKoreanOrEnglish;
{$IFDEF MSWINDOWS}
    procedure Language_FollowsLumiStudio;
{$ENDIF}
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

{$IFDEF MSWINDOWS}
procedure TOsLayerTests.Language_FollowsLumiStudio;
begin
  var Folder := TPath.Combine(FDir, 'Lumi\lumiStudio');
  ForceDirectories(Folder);
  var Before := GetEnvironmentVariable('LOCALAPPDATA');
  var Fallbacks := TLang.Instance.Fallbacks;
  RegisterLangText('ko', 'OsLayer.Word=단어');
  RegisterLangText('en', 'OsLayer.Word=word');
  SetEnvironmentVariableW('LOCALAPPDATA', PWideChar(WideString(FDir)));
  try
    Chk.AreEqual('', StudioLanguage, 'no settings file');
    TFile.WriteAllText(TPath.Combine(Folder, 'options.json'), '{"language":"EN"}', TEncoding.UTF8);
    Chk.AreEqual('en', StudioLanguage);
    FollowStudioLanguage;
    Chk.AreEqual('en', CurrentLangCode);
    FollowStudioLanguage('ko');
    Chk.AreEqual('ko', CurrentLangCode, 'the value passed wins');
    TFile.WriteAllText(TPath.Combine(Folder, 'options.json'), '{"language":"zz"}', TEncoding.UTF8);
    FollowStudioLanguage;
    Chk.AreEqual('en', CurrentLangCode, 'no texts of it here');
    TFile.WriteAllText(TPath.Combine(Folder, 'options.json'), '{"langu', TEncoding.UTF8);
    Chk.AreEqual('', StudioLanguage, 'a damaged file');
  finally
    SetEnvironmentVariableW('LOCALAPPDATA', PWideChar(WideString(Before)));
    TLang.Instance.Fallbacks := Fallbacks;
    ChangeLanguage('ko');
  end;
end;
{$ENDIF}

procedure TOsLayerTests.Language_IsKoreanOrEnglish;
begin
  var Language := ResolveLanguage('auto');
  Chk.IsTrue((Language = 'ko') or (Language = 'en'), 'the display language: ' + Language);
  Chk.AreEqual('ja', ResolveLanguage('JA'), 'a setting wins');
end;

procedure TOsLayerTests.AppVersion_HasFourParts;
begin
  var Version := GetAppVersion;
  Chk.AreEqual(4, Length(Version.Split(['.'])), 'four numbers: ' + Version);
end;

initialization
  RegisterTest(TOsLayerTests);

end.
