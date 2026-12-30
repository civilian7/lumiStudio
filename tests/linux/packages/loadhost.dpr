program loadhost;
{ loads packages of the platform by name, those they require first. The database's are unloaded again, the network's stay
  until the program ends: THttpClient.DefaultTlsFactory (httpbase) holds a function of a package over it, which would be
  gone by the time httpbase is finalized }
uses
  cthreads, cwstring, System.SysUtils;

procedure Load(const ANames: array of string; AStay: Boolean);
begin
  var Modules: TArray<HMODULE> := nil;
  for var Name in ANames do
    try
      Modules := Modules + [LoadPackage('lib' + Name + '.so')];
      WriteLn('ok loaded ', Name);
    except
      on E: Exception do WriteLn('FAIL ', Name, ' ', E.ClassName, ': ', E.Message);
    end;
  if AStay then
    Exit;
  for var I := High(Modules) downto 0 do
    UnloadPackage(Modules[I]);
  WriteLn('ok unloaded ', Length(Modules));
end;

const
  Net: array[0..9] of string = ('netbase', 'tlsbase', 'httpbase', 'httptls', 'httpserver', 'net', 'nettls', 'compress', 'nethttp', 'netserver');
begin
  Load(['dbrtl', 'dbsql'], False);
  Load(Net, True);
  if FileExists(ExtractFilePath(ParamStr(0)) + 'libserver.so') then
    Load(['dbrtl', 'dbsql', 'server'], True);
  WriteLn('ok end');
end.
