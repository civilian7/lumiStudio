{ A thread pool of the program's own, given back as the program ends }
unit OwnedPool;

interface

uses
  System.Threading;

var
  Owned: TThreadPool;

implementation

uses
  ExitTrace;

finalization
  if Assigned(Owned) then
  begin
    Owned.Free;
    Mark('own pool freed');
  end;

end.
