program Debuggee;

{$APPTYPE CONSOLE}

uses
  SysUtils, DebugTypes;

function Twice(AValue: Integer): Integer;
begin
  Result := AValue * 2;
end;

var
  Total: Integer;

begin
  Total := 1;
  Total := Twice(Total);
  Total := Total + 5;
  WriteLn(Total);
  try ComNotice;
    raise Exception.Create('on purpose');
  except
    on E: Exception do
      WriteLn(E.Message);
  end;
  ShowTypes; { then, with --wait, long enough for a pause }
  if ParamStr(1) = '--wait' then
    Sleep(3000);
  ExitCode := Total;
  if ParamStr(1) = '--spawn' then
    ExecuteProcess(ParamStr(0), '--child');
end.
