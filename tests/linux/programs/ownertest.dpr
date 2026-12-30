program ownertest;
{ System.FileOwner and System.DllLoader on Linux }
uses
  cthreads, cwstring, BaseUnix, UnixType, System.SysUtils, System.Classes, System.IOUtils, System.FileOwner, System.DllLoader;
function setenv(AName, AValue: PAnsiChar; AOver: LongInt): LongInt; cdecl; external 'c';
var
  Failures: Integer; D: string;
  Kept: array[0..7] of RawByteString; Next: Integer;
function P(const AText: string): PAnsiChar;
begin
  Next := (Next + 1) and 7; Kept[Next] := UTF8Encode(AText); Result := PAnsiChar(Kept[Next]);
end;
procedure Check(ACondition: Boolean; const AName: string);
begin
  if ACondition then WriteLn('ok ', AName) else begin Inc(Failures); WriteLn('FAIL ', AName); end;
end;
function Problem(const AFile, AAbove: string): string;
begin
  var F := autofree TOwnedFile.Create(AFile, AAbove); Result := F.Problem;
end;
procedure Good(const AName: string; const AFile: string; const AAbove: string);
begin
  var S := Problem(AFile, AAbove); Check(S = '', AName + ' ' + S);
end;
procedure Bad(const AName: string; const AFile: string; const AAbove: string);
begin
  var S := Problem(AFile, AAbove); Check(S <> '', AName + ': ' + S);
end;
begin
  D := '/tmp/ownertest-' + fpGetPid.ToString; fpMkDir(P(D), &755); fpMkDir(P(D + '/a'), &755); fpMkDir(P(D + '/a/b'), &755);
  TFile.WriteAllText(D + '/a/b/f', 'x'); fpChmod(P(D + '/a/b/f'), &644);
  var F := D + '/a/b/f';
  Good('ours', F, D); Good('ours, below /tmp', F, '/tmp'); Good('root''s', '/etc/passwd', '/etc'); Good('not below', '/etc/passwd', D);
  Good('with ..', D + '/a/../a/b/f', D);
  Bad('is missing', D + '/a/b/none', D); Bad('folder is missing', D + '/n/f', D); Bad('above is missing', '/no/f', '/no');
  Bad('a file for a folder', F + '/g', D);
  fpChmod(P(F), &664); Bad('file its group writes', F, D); fpChmod(P(F), &646); Bad('file everybody writes', F, D); fpChmod(P(F), &644);
  fpChmod(P(D + '/a'), &777); Bad('folder everybody writes', F, D); fpChmod(P(D + '/a'), &1777); Bad('and with the sticky bit', F, D); fpChmod(P(D + '/a'), &755);
  fpChmod(P(D), &777); Bad('above: everybody writes', F, D); fpChmod(P(D), &1777); Good('above: like /tmp', F, D); fpChmod(P(D), &755);
  fpSymLink(P(D + '/a'), P(D + '/link')); Bad('folder is a link', D + '/link/b/f', D); fpSymLink('/etc/passwd', P(D + '/a/l')); Bad('file is a link', D + '/a/l', D);
  fpMkFifo(P(D + '/p'), &600); Good('a FIFO does not wait', D + '/p', D);
  if fpGetUid = 0 then
  begin
    fpChown(P(F), 1234, 0); Bad('file of another', F, D); fpChown(P(F), 0, 0); fpChown(P(D + '/a'), 1234, 0); Bad('folder of another', F, D);
    fpChown(P(D + '/a'), 0, 0); fpChown(P(D), 1234, 0); Bad('above of another', F, D); fpChown(P(D), 0, 0);
  end;
  Check(IsTrustedOwner('0') and IsTrustedOwner(fpGetEUid.ToString) and not IsTrustedOwner('1234') and not IsTrustedOwner(''), 'owners');
  { DllLoader }
  var E: string;
  Check(TDllLoader.HasSystemLibrary('libm.so.6') and not TDllLoader.HasSystemLibrary('libnosuch.so') and not TDllLoader.HasSystemLibrary('./x.so') and not TDllLoader.HasSystemLibrary(''), 'system library');
  Check(TDllLoader.Ensure('libz.so.1', E) and (E = ''), 'found by the system ' + E);
  Check(not TDllLoader.Ensure('libnosuch.so', E) and (E <> ''), 'none: ' + E); Check(not TDllLoader.Ensure('', E) and (E <> ''), 'no name: ' + E);
  TFile.Copy('/lib64/libz.so.1', D + '/liblumitest.so'); SetCurrentDir(D);
  Check(TDllLoader.Load('liblumitest.so') = 0, 'not from the current folder'); Check(TDllLoader.Load('./liblumitest.so') = 0, 'nor by a name with it');
  setenv('FB_DLL', '.', 1); Check((TDllLoader.Load('liblumitest.so') = 0) and (TDllLoader.ResolvePath('liblumitest.so') = ''), 'nor by FB_DLL');
  setenv('FB_DLL', P(D), 1); Check(TDllLoader.ResolvePath('liblumitest.so') = D + '/liblumitest.so', 'path'); 
  var H := TDllLoader.Load('liblumitest.so'); Check((H <> 0) and (GetProcAddress(H, 'zlibVersion') <> nil), 'FB_DLL'); FreeLibrary(H);
  H := TDllLoader.Load(D + '/liblumitest.so'); Check(H <> 0, 'full path'); FreeLibrary(H);
  TDirectory.Delete(D, True);
  WriteLn('failures ', Failures); if Failures > 0 then Halt(1);
end.
