{ Linux: libraries and the program's file. }

function SafeLoadLibrary(const FileName: AnsiString; ErrorMode: DWord): HMODULE;
begin
  Result := System.SafeLoadLibrary(FileName);
end;

function SafeLoadLibrary(const FileName: UnicodeString; ErrorMode: DWord): HMODULE;
begin
  Result := System.SafeLoadLibrary(FileName);
end;

{ the program's own file (0 or HInstance); another module's is not implemented }
function GetModuleName(Module: HMODULE): string;
begin
  if (Module <> Default(HMODULE)) and (Module <> ProgramInstance) then
    raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['GetModuleName of a library']);
  Result := string(fpReadLink(RawByteString('/proc/self/exe')));
end;
