{ Linux: libraries and the program's file. }

function SafeLoadLibrary(const FileName: AnsiString; ErrorMode: DWord): HMODULE;
begin
  Result := System.SafeLoadLibrary(FileName);
end;

function SafeLoadLibrary(const FileName: UnicodeString; ErrorMode: DWord): HMODULE;
begin
  Result := System.SafeLoadLibrary(FileName);
end;

{ the program's own file for 0, which HInstance is }
function GetModuleName(Module: HMODULE): string;
var
  Map: plink_map;
begin
  if Module = 0 then
    Exit(string(fpReadLink(RawByteString('/proc/self/exe'))));
  Map := nil;
  if (dlinfo(Pointer(Module), RTLD_DI_LINKMAP, @Map) <> 0) or (Map = nil) then
    Exit('');
  { dlopen(nil)'s handle: the program, whose name the loader leaves empty }
  if (Map^.l_name = nil) or (Map^.l_name^ = #0) then
    Exit(GetModuleName(0));
  { a relative path is as LoadPackage was given it }
  Result := ExpandFileName(string(AnsiString(Map^.l_name)));
end;
