program lumisetup;

{ An installer without what it installs: build-tools.ps1 makes bin\lumisetup.exe, the packer copies it, gives it the
  program's icon and version, and puts the payload behind it (tools\common\LumiSetupPack.pas). The same program is the
  uninstaller. Parts of it are Inno Setup's (https://jrsoftware.org, LICENSE-InnoSetup.txt), altered; this is not Inno
  Setup. }

{$APPTYPE GUI}
{$R lumisetup.res}

uses
  { first: DLLs from System32 alone }
  Setup.DllPath,
  Setup.Main;

begin
  ExitCode := RunSetup;
end.
