{ Linux: what needs Windows' modules. Packages loaded while the program runs and Windows' versions are not
  implemented here. }

const
  { Windows' language identifiers, as SysLocale has them (FormatDateTime's era formats) }
  LANG_CHINESE = $04;
  LANG_JAPANESE = $11;
  LANG_KOREAN = $12;
  SUBLANG_CHINESE_TRADITIONAL = 1;

procedure NotOnThisSystem(const AName: string);
begin
  raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, [AName]);
end;


procedure WriteExitNote(const Text: string);
begin
  try
    if Assigned(ExitNoteProc) then
      ExitNoteProc(Text);
  except
    { the end of the program goes on }
  end;
  try
    { a service's standard error is its journal }
    WriteLn(StdErr, Text);
    Flush(StdErr);
  except
  end;
end;


procedure InitializePackage(Module: HMODULE);
begin
  NotOnThisSystem('InitializePackage');
end;


procedure FinalizePackage(Module: HMODULE);
begin
  NotOnThisSystem('FinalizePackage');
end;


function LoadPackage(const Name: string): HMODULE;
begin
  Result := Default(HMODULE);
  NotOnThisSystem('LoadPackage');
end;


procedure UnloadPackage(Module: HMODULE);
begin
  NotOnThisSystem('UnloadPackage');
end;


function FindClassHInstance(AClass: TClass): HMODULE;
begin
  Result := Default(HMODULE);
  NotOnThisSystem('FindClassHInstance');
end;


function FindResourceHInstance(AInstance: HMODULE): HMODULE;
begin
  Result := AInstance;
end;


function ProgramInstance: HMODULE;
var
  Manager: TResourceManager;
begin
  GetResourceManager(Manager);
  Result := Manager.HINSTANCEFunc();
end;


function CheckWin32Version(Major: Integer): Boolean;
begin
  Result := False;
  NotOnThisSystem('CheckWin32Version');
end;


function CheckWin32Version(Major, Minor: Integer): Boolean;
begin
  Result := False;
  NotOnThisSystem('CheckWin32Version');
end;


function GetFileVersion(const AFileName: Ansistring): Cardinal;
begin
  Result := 0;
  NotOnThisSystem('GetFileVersion');
end;


function GetFileVersion(const AFileName: UnicodeString): Cardinal;
begin
  Result := 0;
  NotOnThisSystem('GetFileVersion');
end;
