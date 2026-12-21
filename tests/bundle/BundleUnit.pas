unit BundleUnit;

{ No uses clause: .lumiproj "uses": ["Lumi"] gives it the platform. }

interface

function Describe: string;

implementation

function Describe: string;
begin
  var Button := autofree TButton.Create(nil);
  Button.Caption := 'ok';
  var Grid := autofree TDbGrid.Create(nil);
  var Red := CssColor('red');
  Result := $'{Button.Caption} {Grid.ClassName} {Ord(Red.A > 0)}';
end;

end.