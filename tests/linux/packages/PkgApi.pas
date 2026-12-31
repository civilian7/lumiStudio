unit PkgApi;
{ in a package the host links and the loaded ones require }
interface
uses
  System.SysUtils, System.Classes;
type
  EPlugin = class(Exception);
  ISpeaker = interface
    ['{5D5E1E2B-6E0B-4F3A-9E52-6C3A0C8F2B11}']
    function Speak: string;
  end;
  TPlugin = class(TComponent, ISpeaker)
  public
    function Speak: string; virtual;
    procedure Fail(const AText: string); virtual;
  end;
  TPluginClass = class of TPlugin;
var
  Trace: string;
  Plugins: TArray<TPluginClass>;
  Counter: function: Integer;
procedure Note(const AText: string);
implementation
function TPlugin.Speak: string;
begin
  Result := 'plugin';
end;
procedure TPlugin.Fail(const AText: string);
begin
  raise EPlugin.Create(AText);
end;
procedure Note(const AText: string);
begin
  Trace := Trace + AText + ';';
end;
end.
