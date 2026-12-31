program relaytest;
{ System.Log.Relay on Linux: to a viewer behind a pipe, and by UDP to this machine }
uses
  cthreads, cwstring, BaseUnix, Syscall, System.SysUtils, System.Classes, System.SyncObjs, System.Json, System.Log, System.Ipc.Pipe, System.Log.Relay;
var
  Failures: Integer; Got: TStringList; Gate: TCriticalSection;
procedure Check(ACondition: Boolean; const AName: string);
begin
  if ACondition then WriteLn('ok ', AName) else begin Inc(Failures); WriteLn('FAIL ', AName); end;
end;
procedure Take(const AData: TBytes);
begin
  var J := TJsonBaseObject.Parse(TEncoding.UTF8.GetString(AData)) as TJsonObject;
  try
    Gate.Enter;
    if J.S['type'] = 'hello' then Got.Add('hello ' + J.I['pid'].ToString)
    else if J.S['type'] = 'batch' then for var I := 0 to J.A['items'].Count - 1 do Got.Add(J.A['items'].O[I].S['text']);
    Gate.Leave;
  finally J.Free; end;
end;
function Seen(const AText: string): Boolean;
begin
  var Ends := GetTickCount64 + 5000;
  repeat
    Gate.Enter; Result := Got.IndexOf(AText) >= 0; Gate.Leave; if not Result then Sleep(10);
  until Result or (GetTickCount64 > Ends);
end;
begin
  Got := TStringList.Create; Gate := TCriticalSection.Create;
  var O := TLogRelayOptions.Default; O.PipeName := 'relaytest.' + fpGetPid.ToString; O.Mask := True;
  var Server := TIpcPipeServer.Create(O.PipeName);
  Server.OnMessage := procedure(const AConnId: UInt64; const AData: TBytes) begin Take(AData); end;
  Server.Start;
  TLogRelay.Install('relaytest', O); TLog.Instance.Info('login password=hunter2', 'auth'); TLog.Instance.Info('가나', 'x');
  Check(Seen('login password=****'), 'masked, by the pipe'); Check(Seen('가나'), 'by the pipe'); Check(Seen('hello ' + fpGetPid.ToString), 'process id');
  TLogRelay.Uninstall; Server.Free;
  { UDP: 127.0.0.1 }
  var A: array[0..15] of Byte; FillChar(A, SizeOf(A), 0); A[0] := 2; A[4] := 127; A[7] := 1;
  var S := do_syscall(syscall_nr_socket, 2, 2, 17); do_syscall(syscall_nr_bind, S, TSysParam(@A), 16);
  var Size: Cardinal := 16; do_syscall(syscall_nr_getsockname, S, TSysParam(@A), TSysParam(@Size));
  O := TLogRelayOptions.Default; O.Transport := lrtUdp; O.UdpHost := 'localhost'; O.UdpPort := A[2] * 256 + A[3]; Got.Clear;
  TLogRelay.Install('relaytest', O); TLog.Instance.Info('before', 'x'); TLog.Instance.Info(StringOfChar('가', 60000), 'x'); TLog.Instance.Info('after', 'x');
  var Ends := GetTickCount64 + 5000; var B: TBytes;
  while (Got.IndexOf('after') < 0) and (GetTickCount64 < Ends) do
  begin
    SetLength(B, 65536); var N := do_syscall(syscall_nr_recvfrom, S, TSysParam(@B[0]), 65536, $40, 0, 0);
    if N > 0 then begin SetLength(B, N); Take(B); end else Sleep(5);
  end;
  Check((Got.IndexOf('before') >= 0) and (Got.IndexOf('after') >= 0), 'by UDP');
  TLogRelay.Uninstall; fpClose(S);
  { nobody there }
  O := TLogRelayOptions.Default; O.PipeName := 'relaytest.none'; TLogRelay.Install('relaytest', O); TLog.Instance.Info('nobody', 'x'); Sleep(300);
  var Began := GetTickCount64; TLogRelay.Uninstall; Check(GetTickCount64 - Began < 500, 'no viewer: does not wait');
  WriteLn('failures ', Failures); if Failures > 0 then Halt(1);
end.
