unit NetUser;

{ Does its requests when the package is loaded: ENDING_PORT, and ENDING_KEEP to leave the client as it is. }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Http.Client,
  Net.HttpRequest;
{$ENDREGION}

var
  Client: THttpClient;

initialization
  var Url := 'http://127.0.0.1:' + GetEnvironmentVariable('ENDING_PORT') + '/hello';
  { Net.HttpRequest fills THttpClient.DefaultTlsFactory, which is of a package below its own }
  if THttpRequest.New('GET', Url).Send.GetBody <> 'hello' then
    ExitCode := 3;
  Client := THttpClient.Create;
  for var I := 1 to 3 do
    if Client.Get(Url).Text <> 'hello' then
      ExitCode := 3;
  for var I := 1 to 4 do
    Client.Start(TClientRequest.Make('GET', Url));

finalization
  if GetEnvironmentVariable('ENDING_KEEP') = '' then
    Client.Free;
end.
