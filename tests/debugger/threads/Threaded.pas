program Threaded;

{ what threads.py is about: threads that run into the same breakpoint, an access to nil, on Linux a child process }

{$APPTYPE CONSOLE}

uses
  SysUtils, Classes, SyncObjs, PartUnit;

threadvar
  Mine: Integer;

var
  Total: Integer;

type
  TWorker = class(TThread)
  public
    Number: Integer;
  protected
    procedure Execute; override;
  end;

procedure TWorker.Execute;
begin
  NameThreadForDebugging('worker' + IntToStr(Number));
  Mine := Number * 100;
  for var I := 1 to 200 do
  begin
    Inc(Mine);
    TInterlocked.Increment(Total); { every thread }
  end;
  if Number = 3 then
    Mine := Mine + 0; { the third }
end;

procedure Touch(ANumber: PInteger);
begin
  ANumber^ := 1; { nil }
end;

{ called by the debugger; --leave keeps it in the program }
function Leave(ACode: Integer): Integer;
begin
  Halt(ACode);
  Result := ACode;
end;

begin
  if ParamStr(1) = '--leave' then
    Leave(1);
  { a child process of its own, to its end }
  if ParamStr(1) = '--spawn' then
    ExecuteProcess(ParamStr(0), '');
  var Workers: array[1..6] of TWorker;
  for var I := 1 to 6 do
  begin
    Workers[I] := TWorker.Create(True);
    Workers[I].Number := I;
  end;
  for var I := 1 to 6 do
    Workers[I].Start;
  for var I := 1 to 6 do
  begin
    Workers[I].WaitFor;
    Workers[I].Free;
  end;
  WriteLn('total ', Total);
  try
    Touch(nil);
  except
    on E: Exception do
      WriteLn(E.ClassName);
  end;
  {$IFDEF LINUX}
  ExecuteProcess('/bin/echo', 'from a child');
  {$ENDIF}
  WriteLn(Joined('한글', 3)); { a package's code }
  ExitCode := 5;
end.
