unit System.Compress.Workers;

{ Work on numbered pieces, side by side. Unlike TParallel.For it uses threads of its own, exactly as many as were asked
  for (the caller's is one of them), so that a buffer for each thread has a known price, and the first exception comes to
  the caller as it is. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{ AWork(0) .. AWork(ACount - 1), side by side. The first that fails ends it and its exception is raised here }
procedure ForEachIndex(ACount, AThreads: Integer; const AWork: TProc<Integer>);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Math,
  System.SyncObjs;
{$ENDREGION}

procedure ForEachIndex(ACount, AThreads: Integer; const AWork: TProc<Integer>);
begin
  var Next := -1;
  var Failure: TObject := nil;
  var Work: TProc := procedure
    begin
      try
        while Failure = nil do
        begin
          var Place := TInterlocked.Increment(Next);
          if Place >= ACount then
            Break;
          AWork(Place);
        end;
      except
        var Problem := TObject(AcquireExceptionObject);
        if TInterlocked.CompareExchange(Failure, Problem, nil) <> nil then
          Problem.Free;
      end;
    end;

  var Threads: TArray<TThread>;
  SetLength(Threads, Max(Min(AThreads, ACount) - 1, 0));
  for var I := 0 to High(Threads) do
  begin
    Threads[I] := TThread.CreateAnonymousThread(Work);
    Threads[I].FreeOnTerminate := False;
    Threads[I].Start;
  end;
  Work();
  for var Worker in Threads do
  begin
    Worker.WaitFor;
    Worker.Free;
  end;
  if Failure <> nil then
    raise Failure;
end;

end.
