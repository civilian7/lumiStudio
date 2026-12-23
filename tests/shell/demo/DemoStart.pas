unit DemoStart;

{ The window before the main one: cancelled, the program ends without a main form. }

interface

{ True: go on (PIN 0000) }
function AskPin: Boolean;

implementation

{$REGION 'uses'}
uses
  Vcl.InputDialog;
{$ENDREGION}

function AskPin: Boolean;
begin
  var Pin := '';
  repeat
    if not InputQuery('표준 셸 데모', 'PIN (0000)', Pin) then
      Exit(False);
  until Pin = '0000';
  Result := True;
end;

end.
