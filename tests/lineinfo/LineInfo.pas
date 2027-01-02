program LineInfo;

{$APPTYPE CONSOLE}

{ the error window's file and line: an exception raised in the RTL package (StrToInt) - its frames as text.
  The package's line information is in the package, compressed (lumi dbg slim), the program's own in itself. }

uses
  SysUtils;

procedure Convert;
begin
  WriteLn(StrToInt('not a number'));
end;

{ the line of the error itself, each the first code of its line: a raise and an access violation }
procedure Fail(ARaise: Boolean);
begin
  if ARaise then
    raise Exception.Create('raised');  { RAISE LINE }
  PInteger(nil)^ := 1;  { FAULT LINE }
end;

begin
  for var Raised in [True, False] do
    try
      Fail(Raised);
    except
      on E: Exception do
        WriteLn(if Raised then 'raise: ' else 'fault: ', BackTraceStrFunc(ExceptionLineAddress(E, ExceptAddr)));
    end;

  try
    Convert;
  except
    on E: Exception do
    begin
      WriteLn(BackTraceStrFunc(ExceptAddr));
      for var Index := 0 to ExceptFrameCount - 1 do
        WriteLn(BackTraceStrFunc(ExceptFrames[Index]));
    end;
  end;
end.
