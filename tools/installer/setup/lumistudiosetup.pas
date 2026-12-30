program lumistudiosetup;

{ source\setup\lumisetup.pas with what lumiStudio's installer does; made by build-installer.ps1 }

{$APPTYPE GUI}
{$R ..\..\..\source\setup\lumisetup.res}

uses
  { first: DLLs from System32 alone }
  Setup.DllPath,
  LumiStudioInstaller,
  Setup.Main;

begin
  ExitCode := RunSetup;
end.
