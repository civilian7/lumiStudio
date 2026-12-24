/// <summary>A unit of a package that requires vclgrid: it looks for a class vclgrid registers, when it starts and when it ends.</summary>
unit LazyUserUnit;

interface

implementation

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Grid;
{$ENDREGION}

function GridKnown: string;
begin
  Result := if GetClass('TGrid') = TGrid then 'registered' else 'gone';
end;

initialization
  WriteLn('user loaded: TGrid ', GridKnown);
  Flush(Output);

finalization
  { vclgrid has to be whole still: LazyApp unloaded it first, by name }
  WriteLn('user unloaded: TGrid ', GridKnown);
  Flush(Output);

end.
