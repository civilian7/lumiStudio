unit Prices;

interface

// what a thing costs
function PriceOf(const AName: string): Currency;

implementation

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.SysUtils,
  System.StrUtils, // text
  DelphiGrid;

function PriceOf(const AName: string): Currency;
begin
  if AnsiContainsText(AName, 'tea') then
    Result := 4.5
  else
    Result := Length(Trim(AName));
end;

end.
