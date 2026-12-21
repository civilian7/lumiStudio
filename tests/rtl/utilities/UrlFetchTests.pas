/// <summary>System.UrlFetch: getting a URL through whatever function a package registered.</summary>
unit UrlFetchTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.UrlFetch;
{$ENDREGION}

type
  TUrlFetchTests = class(TTestCase)
  protected
    procedure TearDown; override;
  published
    procedure NoneRegistered_Raises;
    procedure Registered_GetsThroughIt;
  end;

implementation

procedure TUrlFetchTests.TearDown;
begin
  TUrlFetch.Register(nil);
end;

procedure TUrlFetchTests.NoneRegistered_Raises;
begin
  TUrlFetch.Register(nil);
  Chk.IsFalse(TUrlFetch.Available);
  Chk.WillRaise(
    procedure
    begin
      TUrlFetch.Get('http://localhost/x.png');
    end, EUrlFetchError);
end;

procedure TUrlFetchTests.Registered_GetsThroughIt;
begin
  var Seen := '';
  var SeenTimeout := 0;
  TUrlFetch.Register(
    function(const AUrl: string; ATimeoutMs: Integer): TBytes
    begin
      Seen := AUrl;
      SeenTimeout := ATimeoutMs;
      Result := TEncoding.UTF8.GetBytes('png');
    end);
  Chk.IsTrue(TUrlFetch.Available);
  Chk.AreEqual('png', TEncoding.UTF8.GetString(TUrlFetch.Get('http://localhost/x.png', 250)));
  Chk.AreEqual('http://localhost/x.png', Seen);
  Chk.AreEqual(250, SeenTimeout);
end;

initialization
  RegisterTest(TUrlFetchTests);

end.
