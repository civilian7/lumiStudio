program crypttest;
{ System.Crypt on Linux: known answers, the key files and who may read them, what is broken; System.CrashReport }
uses
  cthreads, cwstring, BaseUnix, UnixType, System.SysUtils, System.Classes, System.IOUtils, System.Crypt, System.CrashReport;
function setenv(AName, AValue: PAnsiChar; AOver: LongInt): LongInt; cdecl; external 'c';
function unsetenv(AName: PAnsiChar): LongInt; cdecl; external 'c';
var
  Failures: Integer; Folder, Key: string;
procedure Check(ACondition: Boolean; const AName: string);
begin
  if ACondition then WriteLn('ok ', AName) else begin Inc(Failures); WriteLn('FAIL ', AName); end;
end;
threadvar Kept: array[0..7] of RawByteString; Next: Integer;
function P(const AText: string): PAnsiChar;
begin
  Next := (Next + 1) and 7; Kept[Next] := UTF8Encode(AText); Result := PAnsiChar(Kept[Next]);
end;
function ModeOfFile(const AFile: string): Integer;
var Info: Stat;
begin
  Result := if fpLStat(P(AFile), Info) = 0 then Info.st_mode and &7777 else -1;
end;
function Fails(const AProc: TProc; const AName: string): Boolean;
begin
  Result := False;
  try AProc(); except on E: ECryptError do begin Result := True; WriteLn('   ', E.Message); end; end;
  Check(Result, 'refused: ' + AName);
end;
procedure Known;
begin
  { NIST GCM, test case 16's key and nonce without the header; case 14: zeros }
  var Zero32, Zero12, Zero16, Tag: TBytes; SetLength(Zero32, 32); SetLength(Zero12, 12); SetLength(Zero16, 16);
  var C := TCrypt.EncryptGCM(Zero16, Zero32, Zero12, Tag);
  Check((TCrypt.HexEncode(C) = 'cea7403d4d606b6e074ec5d3baf39d18') and (TCrypt.HexEncode(Tag) = 'd0d1c8a799996bf0265b98b5d48ab919'), 'GCM test case 14');
  C := TCrypt.EncryptGCM(nil, Zero32, Zero12, Tag);
  Check((C = nil) and (TCrypt.HexEncode(Tag) = '530f8afbc74536b9a963b4f1c4cb738b'), 'GCM test case 13 (empty)');
  Check(TCrypt.DecryptGCM(nil, Zero32, Zero12, Tag) = nil, 'empty back');
  C := TCrypt.EncryptGCM(Zero16, Zero32, Zero12, Tag);
  Check(TCrypt.HexEncode(TCrypt.DecryptGCM(C, Zero32, Zero12, Tag)) = StringOfChar('0', 32), 'back');
  Tag[15] := Tag[15] xor 1; Fails(procedure begin TCrypt.DecryptGCM(C, Zero32, Zero12, Tag); end, 'tag changed');
  Tag[15] := Tag[15] xor 1; C[0] := C[0] xor 1; Fails(procedure begin TCrypt.DecryptGCM(C, Zero32, Zero12, Tag); end, 'text changed');
  Fails(procedure begin TCrypt.DecryptGCM(C, Zero32, Zero12, Copy(Tag, 0, 12)); end, 'short tag');
  Fails(procedure begin TCrypt.EncryptGCM(C, Zero16, Zero12, Tag); end, 'short key');
  Fails(procedure begin TCrypt.EncryptGCM(C, Zero32, Zero16, Tag); end, 'long nonce');
  Check(TCrypt.DecryptString(TCrypt.EncryptString('안녕', 'pw'), 'pw') = '안녕', 'password');
  Fails(procedure begin TCrypt.DecryptString(TCrypt.EncryptString('안녕', 'pw'), 'pq'); end, 'wrong password');
  Check((TCrypt.HexEncode(TCrypt.RandomBytes(32)) <> TCrypt.HexEncode(TCrypt.RandomBytes(32))) and (TCrypt.RandomBytes(0) = nil), 'random');
end;
type
  TMaker = class(TThread) Blob: TBytes; procedure Execute; override; end;
procedure TMaker.Execute; begin Blob := TCrypt.ProtectData([1, 2, 3], dsMachine); end;
procedure KeyFiles;
begin
  Folder := '/tmp/crypttest-' + fpGetPid.ToString; Key := Folder + '/deep/machine.key';
  setenv('LUMI_MACHINE_KEY', P(Key), 1);
  var Old := fpUmask(0);
  { eight at once make one key }
  var All: array[0..7] of TMaker; for var I := 0 to 7 do All[I] := TMaker.Create(False);
  var Good := 0; for var I := 0 to 7 do begin All[I].WaitFor; if (All[I].FatalException = nil) and (Length(TCrypt.UnprotectData(All[I].Blob)) = 3) then Inc(Good); All[I].Free; end;
  Check(Good = 8, 'eight threads, one key'); fpUmask(&777); fpUnlink(P(Key)); TCrypt.ProtectData([1], dsMachine); fpUmask(Old);
  Check((ModeOfFile(Key) = &600) and (ModeOfFile(Folder + '/deep') = &700), 'key 0600, folder 0700, whatever the umask');
  Check(Length(TDirectory.GetFiles(Folder + '/deep')) = 1, 'nothing else left there');
  var Blob := TCrypt.ProtectData(TEncoding.UTF8.GetBytes('secret'), dsMachine);
  Check(TEncoding.UTF8.GetString(TCrypt.UnprotectData(Blob)) = 'secret', 'protected and back');
  Check(TCrypt.HexEncode(Blob) <> TCrypt.HexEncode(TCrypt.ProtectData(TEncoding.UTF8.GetBytes('secret'), dsMachine)), 'never the same twice');
  for var I in [0, 4, 5, 17, 33, High(Blob)] do
  begin
    var Bad := Copy(Blob); Bad[I] := Bad[I] xor 1; if I = 4 then unsetenv('XDG_CONFIG_HOME');
    Fails(procedure begin TCrypt.UnprotectData(Bad); end, 'byte ' + I.ToString + ' changed');
  end;
  Fails(procedure begin TCrypt.UnprotectData(nil); end, 'nothing'); Fails(procedure begin TCrypt.UnprotectData(Copy(Blob, 0, 32)); end, 'cut');
  var E1 := TEncoding.UTF8.GetBytes('a'); var E2 := TEncoding.UTF8.GetBytes('b');
  var WithEntropy := TCrypt.ProtectDataWithEntropy([9], E1, dsMachine);
  Check(TCrypt.UnprotectDataWithEntropy(WithEntropy, E1)[0] = 9, 'entropy');
  Fails(procedure begin TCrypt.UnprotectDataWithEntropy(WithEntropy, E2); end, 'other entropy'); Fails(procedure begin TCrypt.UnprotectData(WithEntropy); end, 'no entropy');
  Check(TCrypt.UnprotectData(TCrypt.ProtectData(nil, dsMachine)) = nil, 'empty data');
  { who else could have the key }
  var Use: TProc := procedure begin TCrypt.UnprotectData(Blob); end; var Make: TProc := procedure begin TCrypt.ProtectData([1], dsMachine); end;
  for var Mode in [&640, &604, &620, &602] do begin fpChmod(P(Key), Mode); Fails(Use, 'key of mode ' + OctStr(Mode, 4)); Fails(Make, 'and not used to protect'); end;
  fpChmod(P(Key), &600); fpChmod(P(Folder + '/deep'), &777); Fails(Use, 'folder everybody writes to'); fpChmod(P(Folder + '/deep'), &700);
  fpRename(P(Key), P(Key + '.real')); Fails(Use, 'key is gone'); Check(ModeOfFile(Key) = -1, 'and none is made for reading');
  fpSymLink(P(Key + '.real'), P(Key)); Fails(Use, 'key is a link'); Fails(Make, 'link, protecting'); fpUnlink(P(Key));
  fpMkFifo(P(Key), &600); Fails(Use, 'key is a pipe'); fpUnlink(P(Key));
  fpMkDir(P(Key), &700); Fails(Use, 'key is a folder'); fpRmDir(P(Key));
  TFile.WriteAllBytes(Key, [1, 2, 3]); fpChmod(P(Key), &600); Fails(Use, 'short key file'); Fails(Make, 'short key file is not replaced'); fpUnlink(P(Key));
  TCrypt.ProtectData([1], dsMachine); Fails(Use, 'another key'); fpUnlink(P(Key));
  fpRename(P(Key + '.real'), P(Key)); Check(Length(TCrypt.UnprotectData(Blob)) = 6, 'mended');
  if fpGetUid = 0 then
  begin
    fpChown(P(Key), 1234, 0); Fails(Use, 'key of another user'); fpChown(P(Key), 0, 0);
    { as another user }
    fpChmod(P(Folder), &755); fpChmod(P(Folder + '/deep'), &755); var Pid := fpFork;
    if Pid = 0 then begin fpSetGid(65534); fpSetUid(65534); try TCrypt.UnprotectData(Blob); fpExit(1); except fpExit(0); end; end;
    var Status: cint := 0; fpWaitPid(Pid, Status, 0); Check(Status = 0, 'another user cannot unprotect');
  end;
  setenv('LUMI_MACHINE_KEY', 'relative', 1); Fails(Make, 'relative path');
  setenv('XDG_CONFIG_HOME', P(Folder + '/config'), 1); Check(TCrypt.DecryptAPIKey(TCrypt.EncryptAPIKey('sk-1')) = 'sk-1', 'user key');
  Check(ModeOfFile(Folder + '/config/lumi/user.key') = &600, 'user key 0600');
  unsetenv('XDG_CONFIG_HOME'); setenv('HOME', '', 1); Fails(procedure begin TCrypt.ProtectData([1]); end, 'no HOME');
  Check((TCrypt.DecryptAPIKey('AAAA') = '') and TCrypt.ConsumeDecryptFailureFlag, 'API key that cannot be read');
  Check(TCrashReport.GetBreadcrumbsText.Contains('[Crypto]'), 'breadcrumb');
  TDirectory.Delete(Folder, True);
end;
procedure Reports;
begin
  var Path := ''; var Body := '';
  GCrashReportProc := procedure(const APath, AText: string) begin Path := APath; Body := AText; end;
  setenv('HOME', P('/tmp/crypttest-home'), 1); TCrashReport.Install; TCrashReport.SetState('k', 'v'); TCrashReport.Breadcrumb('last');
  try PInteger(nil)^ := 1; except on E: Exception do begin
    Check(TCrashReport.StackTraceOf(E).Contains('crypttest!'), 'stack of a fault: ' + TCrashReport.StackTraceOf(E).Split([#10])[0]); TCrashReport.LogException('test', E); end; end;
  Check(FileExists(Path) and Body.Contains('EAccessViolation'), 'report ' + Path);
  Check(Length(TCrashReport.CaptureStackTrace) > 1, 'stack here: ' + string.Join(' ', TCrashReport.CaptureStackTrace));
  Check(CrashRedactCommandLine('app --password=x y') = 'app --password=*** <arg>', 'command line');
  var Refused := False; try TCrashReport.UseDbgHelp := True; except on ENotImplemented do Refused := True; end; Check(Refused, 'UseDbgHelp');
end;
begin
  if ParamStr(1) = 'crash' then begin TCrashReport.Install; TCrashReport.Breadcrumb('before'); raise Exception.Create('nobody handles this'); end;
  Known; KeyFiles; Reports;
  WriteLn('failures ', Failures); if Failures > 0 then Halt(1);
end.
