unit DemoScreens;

{ The demo's screens, by code: the shell opens them in tabs. }

interface

procedure RegisterScreens;

implementation

{$REGION 'uses'}
uses
  AppShell.Api.Screens,
  DemoBill,
  DemoOrder,
  DemoVisit;
{$ENDREGION}

procedure RegisterScreens;
begin
  TScreenRegistry.RegisterNative('OR0100', TOrderScreen);
  TScreenRegistry.RegisterNative('RC0100', TVisitScreen);
  TScreenRegistry.RegisterNative('AC0100', TBillScreen);
end;

end.
