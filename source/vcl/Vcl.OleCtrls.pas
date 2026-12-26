unit Vcl.OleCtrls;

{ Delphi's name of the unit of TOleControl: every unit Delphi's importer wrote for a type library (X_TLB) uses it,
  those with no control too, which compile as they are (Vcl.OleServer). The control's class is Vcl.OleControl's, not
  Delphi's: a unit that derives a control of it (InitControlData, ControlData) is imported again with
  Component > Import Component. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.ActiveX,
  Vcl.OleControl;
{$ENDREGION}

type
  TOleEnum = Winapi.ActiveX.TOleEnum;
  TOleControl = Vcl.OleControl.TOleControl;
  EOleCtrlError = class(Exception);

{ an argument left out of a call (System.Variants' EmptyParam): old units have it from here }
function EmptyParam: OleVariant;

implementation

{$REGION 'uses'}
uses
  System.Variants;
{$ENDREGION}

function EmptyParam: OleVariant;
begin
  Result := System.Variants.EmptyParam;
end;

end.
