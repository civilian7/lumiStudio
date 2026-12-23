unit ShellFrameTests;

{ A frame's form file: applied once, whether the frame is made in code or placed on a form. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  fpcunit,
  testregistry,
  AddressFrame,
  AddressHost;
{$ENDREGION}

type
  TShellFrameTests = class(TTestCase)
  private
    procedure CheckFrame(AFrame: TAddressFrame);
  published
    procedure MadeInCode_HasItsControls;
    procedure PlacedOnForm_HasItsControls;
  end;

implementation

procedure TShellFrameTests.CheckFrame(AFrame: TAddressFrame);
begin
  AssertNotNull('the frame', AFrame);
  AssertNotNull('CityEdit', AFrame.CityEdit);
  AssertEquals('Seoul', AFrame.CityEdit.Text);
  AssertEquals('applied once', 1, AFrame.ComponentCount);
  AssertEquals('one child', 1, AFrame.ControlCount);
end;

procedure TShellFrameTests.MadeInCode_HasItsControls;
begin
  var Frame := TAddressFrame.Create(nil);
  try
    CheckFrame(Frame);
    AssertEquals('its width', 240, Frame.Width);
    AssertEquals('its caption, a tab''s title', 'Address', Frame.Caption);
  finally
    Frame.Free;
  end;
end;

procedure TShellFrameTests.PlacedOnForm_HasItsControls;
begin
  var Host := THostForm.Create(nil);
  try
    CheckFrame(Host.HomeAddress);
    AssertEquals('where the form puts it', 20, Host.HomeAddress.Left);
  finally
    Host.Free;
  end;
end;

initialization
  RegisterTest(TShellFrameTests);

end.
