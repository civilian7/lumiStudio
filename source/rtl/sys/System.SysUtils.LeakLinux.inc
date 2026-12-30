{ Linux has no memory leak report (System.Internal.LeakTrack is Windows'): nothing is tracked, which False says. }

function RegisterExpectedMemoryLeak(P: Pointer): Boolean;
begin
  Result := False;
end;

function UnregisterExpectedMemoryLeak(P: Pointer): Boolean;
begin
  Result := False;
end;

procedure BeginExpectedMemoryLeaks;
begin
end;

procedure EndExpectedMemoryLeaks;
begin
end;
