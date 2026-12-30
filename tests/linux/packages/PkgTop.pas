unit PkgTop;
interface
uses
  System.SysUtils, System.Classes, PkgApi, PkgLow;
type
  ETop = class(EPlugin);
  TTopPlugin = class(TLowPlugin)
  public
    function Speak: string; override;
    procedure Fail(const AText: string); override;
  end;
implementation
function TTopPlugin.Speak: string;
begin
  Result := 'top ' + inherited Speak;
end;
procedure TTopPlugin.Fail(const AText: string);
begin
  try
    raise ETop.Create(AText + ' ' + Speak);
  finally
    Note('finally');
  end;
end;
initialization
  Note('top');
  Plugins := Plugins + [TTopPlugin];
  RegisterClass(TTopPlugin);
finalization
  Note('~top');
end.
