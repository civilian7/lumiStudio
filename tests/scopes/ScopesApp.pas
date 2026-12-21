program ScopesApp;

{ .lumiproj "unitScopes": ["Vcl", "Data"] - short unit names resolve to the
  platform's (Forms is Vcl.WinForms, DB is Data.DB). }

uses
  Forms, StdCtrls, Styles, DB;

var
  B: TImage;
  D: TDataSource;
begin
  B := nil;
  D := nil;
  if (B = nil) and (D = nil) and (CssColor('oklch(0.6 0.1 250)').A = 1) then
    ExitCode := 0;
end.