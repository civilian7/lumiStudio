/// <summary>
///   Registers nethttp's HTTP client as System.UrlFetch's function: put this unit in a program's uses, and code
///   under the network (Vcl.ImageBox.LoadFromURL) gets URLs through Net.HttpRequest - http and https.
/// </summary>
unit Net.UrlFetch;

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Lang,
  System.UrlFetch,
  Net.HttpClient,
  Net.HttpRequest;
{$ENDREGION}

resourcestring
  SUrlFetchHttpStatus = '%s: HTTP %d';

var
  GResStrings: array[0..0] of TResStringItem;

{ one picture or file: a client of one IO thread with that time limit, made and dropped }
function FetchOverHttp(const AUrl: string; ATimeoutMs: Integer): TBytes;
begin
  var Client: IHttpClient := THttpClient.Create(1);
  Client.TimeoutMs := ATimeoutMs;
  var Response := THttpRequest.New('GET', AUrl, Client).Send;
  if not Response.IsSuccess then
    raise EUrlFetchError.Create(SRes(@SUrlFetchHttpStatus, [AUrl, Response.StatusCode]));
  Result := Response.BodyBytes;
end;

initialization
  GResStrings[0].Res := @SUrlFetchHttpStatus; GResStrings[0].Name := 'SUrlFetchHttpStatus';
  SCRegisterResStrings('Net.UrlFetch', GResStrings);
  TUrlFetch.Register(FetchOverHttp);

finalization
  { the function is this package's code: away before the package is }
  TUrlFetch.Register(nil);
  SCUnregisterResStrings(GResStrings);

end.
