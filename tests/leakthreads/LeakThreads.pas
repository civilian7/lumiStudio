program LeakThreads;
{$APPTYPE CONSOLE}

{ The leak report of a program that ends while its other threads allocate and give back: what the program left behind
  is in it, once, and the report does not read a block a thread gives back meanwhile. }
uses
  System.SysUtils, System.Classes;

type
  TLeftBehind = class
    Value: Integer;
  end;

  TBusy = class(TThread)
  protected
    procedure Execute; override;
  end;

procedure TBusy.Execute;
begin
  var Round := 0;
  while True do
  begin
    var Text := StringOfChar('x', (Round * 37) and 1023);
    var Block: PByte := nil;
    for var I := 1 to 3 do
      ReallocMem(Block, I * 400000);
    Block^ := Length(Text) and 255;
    FreeMem(Block);
    Inc(Round);
  end;
end;

begin
  TLeftBehind.Create.Value := 1;
  for var I := 1 to 4 do
    TBusy.Create(False);
  Sleep(5);
  ExitCode := 7;
end.
