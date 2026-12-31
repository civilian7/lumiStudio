program settest;
{ System.Settings on Linux: places, permissions, the lock, the secrets }
uses
  cthreads, cwstring, BaseUnix, UnixType, System.SysUtils, System.Classes, System.IOUtils, System.AppInfo, System.Settings, System.Process;
function setenv(AName, AValue: PAnsiChar; AOver: LongInt): LongInt; cdecl; external 'c';
type
  TMySettings = class(TPersistent)
  private
    FName: string; FCount: Integer; FToken: string;
  published
    property Name: string read FName write FName;
    property Count: Integer read FCount write FCount;
    [Secret]
    property Token: string read FToken write FToken;
  end;
var
  Failures: Integer; D: string; Kept: array[0..7] of RawByteString; Next: Integer;
function P(const AText: string): PAnsiChar;
begin
  Next := (Next + 1) and 7; Kept[Next] := UTF8Encode(AText); Result := PAnsiChar(Kept[Next]);
end;
procedure Check(ACondition: Boolean; const AName: string);
begin
  if ACondition then WriteLn('ok ', AName) else begin Inc(Failures); WriteLn('FAIL ', AName); end;
end;
function ModeOf(const AFile: string): Integer;
var Info: Stat;
begin
  Result := if fpStat(P(AFile), Info) = 0 then Integer(Info.st_mode and &7777) else -1;
end;
function NewStore(ASettings: TMySettings; ASecrets: TSecrets): TSettingsStore;
begin
  Result := TSettingsStore.Create(ASettings, TAppInfo.Paths, ASecrets, 'SETTEST', nil);
end;
begin
  if ParamStr(1) = 'hold' then
  begin
    { a copy that keeps the lock: saves again and again }
    var S := autofree TMySettings.Create; S.Name := 'other'; var T := autofree NewStore(S, nil); T.Reload;
    for var I := 1 to 200 do begin S.Count := I; T.Save; end;
    Halt(0);
  end;
  if ParamStr(1) <> 'run' then
  begin
    D := '/tmp/settest-' + fpGetPid.ToString; TDirectory.CreateDirectory(D + '/run'); fpChmod(P(D + '/run'), &700);
    setenv('XDG_CONFIG_HOME', P(D + '/config'), 1); setenv('XDG_DATA_HOME', P(D + '/data'), 1); setenv('XDG_CACHE_HOME', P(D + '/cache'), 1);
    setenv('XDG_RUNTIME_DIR', P(D + '/run'), 1); setenv('HOME', P(D), 1); setenv('SETDIR', P(D), 1);
  end;
  fpUmask(&022);
  var Secrets := autofree TSecrets.Create('settest');
  var V: string;
  Check(not Secrets.Read('a', V), 'no secret');
  Secrets.Write('a', 'p@ss 가나'); Check(Secrets.Read('a', V) and (V = 'p@ss 가나'), 'secret read back');
  Secrets.Write('a', 'second'); Check(Secrets.Read('a', V) and (V = 'second'), 'secret written over');
  Secrets.Write('empty', ''); Check(Secrets.Read('empty', V) and (V = ''), 'empty secret');
  var Folder := D + '/config/lumi/secrets';
  var Files := TDirectory.GetFiles(Folder); Check(Length(Files) = 2, 'a file each');
  Check((ModeOf(Folder) = &700) and (ModeOf(Files[0]) = &600), 'secret modes');
  Check(Pos('second', TEncoding.ANSI.GetString(TFile.ReadAllBytes(Files[0]) + TFile.ReadAllBytes(Files[1]))) = 0, 'not in clear');
  begin
    var Other := autofree TSecrets.Create('other'); Check(not Other.Read('a', V), 'another application has its own');
  end;
  { one secret's file in the place of another's }
  Secrets.Write('b', 'bbb'); Secrets.Delete('empty'); Secrets.Delete('empty');
  Files := TDirectory.GetFiles(Folder); Check(Length(Files) = 2, 'deleted');
  var First := TFile.ReadAllBytes(Files[0]); TFile.WriteAllBytes(Files[0], TFile.ReadAllBytes(Files[1]));
  var Bad := 0;
  for var K in TArray<string>.Create('a', 'b') do
    try Secrets.Read(K, V); except on E: Exception do begin Inc(Bad); WriteLn('ok ', E.ClassName, ': ', E.Message); end; end;
  Check(Bad = 1, 'exchanged files are refused'); TFile.WriteAllBytes(Files[0], First);
  fpChmod(P(Folder), &777);
  try Secrets.Write('c', 'x'); Check(False, 'folder others write to'); except on E: Exception do Check(True, 'refused: ' + E.Message); end;
  fpChmod(P(Folder), &700);

  { a settings object }
  var S := autofree TMySettings.Create; S.Name := 'default'; S.Count := 5;
  var Store := autofree NewStore(S, Secrets); Store.Reload;
  var F := TAppInfo.Paths.SettingsFile('settings'); WriteLn('ok file ', F); Check(F.StartsWith(D + '/config/'), 'below XDG_CONFIG_HOME');
  S.Name := '한글'; S.Count := 9; S.Token := 'tok'; Store.Save;
  Check(FileExists(F) and (Pos('tok', TFile.ReadAllText(F)) = 0), 'saved, the secret not in it'); Check(ModeOf(F) and &022 = 0, 'mode');
  fpChmod(P(F), &600); S.Count := 10; Store.Save; Check(ModeOf(F) = &600, 'the permissions stay');
  Check(TDirectory.GetFiles(ExtractFileDir(F), '*.tmp') = nil, 'no temporary file left');
  begin
    var S2 := autofree TMySettings.Create; var Store2 := autofree NewStore(S2, Secrets); Store2.Reload;
    Check((S2.Name = '한글') and (S2.Count = 10) and (S2.Token = 'tok'), 'read back');
    Check(not Store2.CheckForChanges, 'no change'); S.Count := 11; Store.Save; Check(Store2.CheckForChanges and (S2.Count = 11), 'a change is seen');
  end;
  { a secret that cannot be read is said, and kept }
  begin
    var Key := D + '/config/lumi/user.key'; var Old := TFile.ReadAllBytes(Key); var Count := Length(TDirectory.GetFiles(Folder));
    var Other := Copy(Old); Other[0] := Other[0] xor 1; TFile.WriteAllBytes(Key, Other); fpChmod(P(Key), &600);
    var S3 := autofree TMySettings.Create; var Store3 := autofree NewStore(S3, Secrets); Store3.Reload;
    Check((S3.Token = '') and (Store3.Problems.Count = 1), 'unreadable secret: ' + Store3.Problems.Text.Trim);
    S3.Count := 12; Store3.Save; Check(Length(TDirectory.GetFiles(Folder)) = Count, 'and it is still there');
    TFile.WriteAllBytes(Key, Old); Store3.Reload; Check((S3.Token = 'tok') and (Store3.Problems.Count = 0), 'read when its key is back');
  end;
  { locks: several copies of the program save at once }
  begin
    var Children: TArray<TThread> := nil; var Fails := 0;
    for var I := 1 to 4 do
    begin
      var T := TThread.CreateAnonymousThread(procedure begin if ExecuteProcess(ParamStr(0), 'hold') <> 0 then AtomicIncrement(Fails); end);
      T.FreeOnTerminate := False; T.Start; Children := Children + [T];
    end;
    for var T in Children do begin T.WaitFor; T.Free; end;
    Check(Fails = 0, 'four copies save at once'); var Whole := autofree TFlatJson.Create; Check(Whole.LoadFromFile(F) and (Pos('200', TFile.ReadAllText(F)) > 0), 'the file is whole');
    Check(ModeOf(D + '/run/lumi') = &700, 'folder of the locks');
  end;
  { the machine's file }
  if fpGetUid = 0 then
  begin
    var M := TAppInfo.Paths.Machine; WriteLn('ok machine ', M); var Had := DirectoryExists(M);
    if not Had then
    begin
      TDirectory.CreateDirectory(M); TFile.WriteAllText(M + '/settings.json', '{"Name": "policy"}'); DeleteFile(F);
      var S4 := autofree TMySettings.Create; var Store4 := autofree NewStore(S4, nil); Store4.Reload; Check(S4.Name = 'policy', 'root''s policy ' + Store4.Problems.Text);
      fpChmod(P(M + '/settings.json'), &666); S4.Name := ''; Store4.Reload; Check((S4.Name <> 'policy') and (Store4.Problems.Count > 0), 'one others can write: ' + Store4.Problems.Text.Trim);
      fpChmod(P(M + '/settings.json'), &644); fpChown(P(M + '/settings.json'), 1234, 0); Store4.Reload; Check((S4.Name <> 'policy') and (Store4.Problems.Count > 0), 'another user''s: ' + Store4.Problems.Text.Trim);
      TDirectory.Delete(M, True); fpRmDir(P(ExtractFileDir(M)));
    end;
  end;
  { moving them }
  S.Name := 'moved'; Store.Reload; S.Name := 'moved'; Store.Save;
  var C := TSettingsLocations.Check(slCustom, D + '/n/e/w'); Check(C.Usable, 'a folder that is not there ' + C.Problem);
  TFile.WriteAllText(D + '/file', ''); C := TSettingsLocations.Check(slCustom, D + '/file/x'); Check(not C.Usable, 'a file: ' + C.Problem);
  C := TSettingsLocations.Check(slCustom, '/proc/x'); Check(not C.Usable, 'cannot be made: ' + C.Problem);
  TSettingsLocations.Change(slCustom, D + '/n/e/w', esRaise); Check(TAppInfo.Paths.SettingsFile('settings').StartsWith(D + '/n/e/w/') and FileExists(TAppInfo.Paths.SettingsFile('settings')), 'moved');
  S.Count := 77; Store.Save; Check(Pos('77', TFile.ReadAllText(TAppInfo.Paths.SettingsFile('settings'))) > 0, 'saved in the new place');
  TDirectory.Delete(D, True);
  WriteLn('failures ', Failures); if Failures > 0 then Halt(1);
end.
