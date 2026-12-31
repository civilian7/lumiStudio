unit PkgLow;
interface
uses
  System.SysUtils, System.Classes, System.Generics.Collections, PkgApi;
type
  TLowPlugin = class(TPlugin)
  private
    FNumber: Integer;
  public
    function Speak: string; override;
  published
    property Number: Integer read FNumber write FNumber;
  end;
implementation
{$R low.res}
threadvar
  Calls: Integer;
  Words: string;
resourcestring
  SLow = 'low';
function Count: Integer;
begin
  Inc(Calls);
  Words := Words + 'x';
  Result := if Length(Words) = Calls then Calls else -1;
end;
function TLowPlugin.Speak: string;
begin
  var List := TList<string>.Create;
  try
    List.Add(SLow);
    List.Add(inherited Speak);
    Result := string.Join(' ', List.ToArray);
  finally
    List.Free;
  end;
end;
initialization
  Note('low');
  Counter := Count;
  Plugins := Plugins + [TLowPlugin];
  RegisterClass(TLowPlugin);
finalization
  Note('~low');
end.
