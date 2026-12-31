unit Net.Random.Linux;

{ Random bytes of the system on Linux, under the name the Windows side has in System.Internal.OsApi (which is a
  Windows unit of the platform). }

interface

/// <summary>ACount bytes of cryptographic random data. 0 on success, otherwise errno.</summary>
function OsRandomBytes(ABuffer: Pointer; ACount: Integer): Integer;

implementation

{$REGION 'uses'}
uses
  BaseUnix,
  syscall;
{$ENDREGION}

const
  { x86-64 and nothing else: the number differs between processors }
  CallGetRandom = 318;
  ErrorInterrupted = 4;

function OsRandomBytes(ABuffer: Pointer; ACount: Integer): Integer;
begin
  var Target := PByte(ABuffer);
  while ACount > 0 do
  begin
    var Got := do_syscall(CallGetRandom, TSysParam(Target), ACount, 0);
    if Got < 0 then
    begin
      var Failure := fpgeterrno;
      if Failure <> ErrorInterrupted then
        Exit(Failure);
    end
    else
    begin
      Inc(Target, Got);
      Dec(ACount, Got);
    end;
  end;
  Result := 0;
end;

end.
