unit ServerCase;

{ A test with an HTTP server on 127.0.0.1 that a raw client asks. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  Net.Http.Exchange,
  Net.Http.Server,
  ConfRawSocket;
{$ENDREGION}

type
  TServerCase = class(TTestCase)
  protected
    FServer: THttpServer;
    procedure SetUp; override;
    procedure TearDown; override;
    procedure Start;
    { one request on a connection of its own; AExtra is whole header lines, each with its CRLF }
    function Ask(const AMethod, ATarget: string; const AExtra: string = ''; const ABody: string = ''): TRawResponse;
  end;

implementation

{$REGION 'uses'}
uses
  TestChk;
{$ENDREGION}

procedure TServerCase.SetUp;
begin
  FServer := THttpServer.Create;
end;

procedure TServerCase.TearDown;
begin
  FreeAndNil(FServer);
end;

procedure TServerCase.Start;
begin
  var Started := FServer.Start('127.0.0.1', 0);
  Chk.IsTrue(Started.Ok, 'the server listens: ' + Started.Text);
end;

function TServerCase.Ask(const AMethod, ATarget, AExtra, ABody: string): TRawResponse;
begin
  var Client := TRawConnection.Dial(FServer.Port);
  try
    var Head := AMethod + ' ' + ATarget + ' HTTP/1.1'#13#10'Host: test'#13#10'Connection: close'#13#10 + AExtra;
    if ABody <> '' then
      Head := Head + 'Content-Length: ' + IntToStr(Length(TEncoding.UTF8.GetBytes(ABody))) + #13#10;
    Client.SendUtf8(Head + #13#10 + ABody);
    Result := ReadRawResponse(Client, AMethod = 'HEAD');
  finally
    Client.Free;
  end;
end;

end.
