unit PosixNames;

{ Names of Windows the tests use, on Linux: a test unit takes this in place of Winapi.Windows there. }

interface

function SetEnvironmentVariable(AName, AValue: PChar): Boolean;
function GetCurrentProcessId: Cardinal;
function GetCurrentThreadId: TThreadID;

implementation

{$REGION 'uses'}
uses
  BaseUnix;
{$ENDREGION}

function setenv(AName, AValue: PAnsiChar; AOver: LongInt): LongInt; cdecl; external 'c';
function unsetenv(AName: PAnsiChar): LongInt; cdecl; external 'c';

{ nil: there is none any more }
function SetEnvironmentVariable(AName, AValue: PChar): Boolean;
begin
  Result := (if AValue = nil then unsetenv(PAnsiChar(UTF8Encode(string(AName))))
    else setenv(PAnsiChar(UTF8Encode(string(AName))), PAnsiChar(UTF8Encode(string(AValue))), 1)) = 0;
end;

function GetCurrentProcessId: Cardinal;
begin
  Result := fpGetPid;
end;

function GetCurrentThreadId: TThreadID;
begin
  Result := System.GetCurrentThreadId;
end;

end.
