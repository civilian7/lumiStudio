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
  Net.HttpRequest;
{$ENDREGION}

resourcestring
  SUrlFetchHttpStatus = '%s: HTTP %d';

var
  GResStrings: array[0..0] of TResStringItem;

function FetchOverHttp(const AUrl: string; ATimeoutMs: Integer): TBytes;
begin
  var Response := THttpRequest.New('GET', AUrl).TimeoutMs(ATimeoutMs).Send;
  if not Response.IsSuccess then
    raise EUrlFetchError.Create(SRes(@SUrlFetchHttpStatus, [AUrl, Response.StatusCode]));
  Result := Response.BodyBytes;
end;

initialization
  GResStrings[0].Res := @SUrlFetchHttpStatus; GResStrings[0].Name := 'SUrlFetchHttpStatus';
  RegisterLangStrings('Net.UrlFetch', GResStrings);
  TUrlFetch.Register(FetchOverHttp);

finalization
  { the function is this package's code: away before the package is }
  TUrlFetch.Register(nil);
  UnregisterLangStrings(GResStrings);

end.
