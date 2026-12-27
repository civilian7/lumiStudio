unit DialogOwnerTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DialogOwner,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TDialogOwnerTests = class(TTestCase)
  published
    { the hook was the VCL's while it is loaded; left behind, the next dialog called into a package that is gone }
    procedure Hook_GoesWithTheVcl;
  end;

implementation

procedure TDialogOwnerTests.Hook_GoesWithTheVcl;
begin
  Chk.IsTrue(not Assigned(DialogOwnerHook), 'no VCL yet');
  for var Round := 1 to 2 do
  begin
    var Module := LoadPackage('vcl.fpl');
    Chk.IsTrue(Assigned(DialogOwnerHook), 'the VCL chooses');
    OwnerForDialog;
    UnloadPackage(Module);
    Chk.IsTrue(not Assigned(DialogOwnerHook), 'gone with it');
    Chk.IsTrue(OwnerForDialog = GetActiveWindow, 'the active window');
  end;
end;

initialization
  RegisterTest(TDialogOwnerTests);

end.
