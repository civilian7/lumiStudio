unit TestCertificates;

{ The keys and certificates of the tests, good for nothing else: an authority of their own, and one certificate of it for
  localhost, 127.0.0.1 and ::1. }

interface

{$REGION 'uses'}
uses
  Net.Tls,
  Net.Tls.Link;
{$ENDREGION}

const
  { who has signed it: what a client has to trust }
  TestAuthority =
    '-----BEGIN CERTIFICATE-----'#10 +
    'MIIBdzCCAR6gAwIBAgIUS6RJkKdGsw25TB9k6NPg7vkOZp0wCgYIKoZIzj0EAwIw'#10 +
    'GTEXMBUGA1UEAwwOTHVtaSBUZXN0IFJvb3QwIBcNMjUwMTAxMDAwMDAwWhgPMjEy'#10 +
    'NTAxMDEwMDAwMDBaMBkxFzAVBgNVBAMMDkx1bWkgVGVzdCBSb290MFkwEwYHKoZI'#10 +
    'zj0CAQYIKoZIzj0DAQcDQgAE+92PsWMEAqpbPWL7HdSmjmjR8QJftMF3Hy2YMV4S'#10 +
    '2bxIy+qob0uQoEyEHxiFaQt10CHkHuy4WARRv2JE/0GDUqNCMEAwDwYDVR0TAQH/'#10 +
    'BAUwAwEB/zAOBgNVHQ8BAf8EBAMCAQYwHQYDVR0OBBYEFPcmRFq/7T8Ts4gZAD83'#10 +
    'RSTDfgEfMAoGCCqGSM49BAMCA0cAMEQCID9akibM1gWazMyaNI243ehFlDp/CDej'#10 +
    'PP6AUQP/xr/zAiAYMCDLuMK9uBYFFE7JugAmicCEqWgMtdgJsMMGSmO8Aw=='#10 +
    '-----END CERTIFICATE-----'#10;

  TestCertificate =
    '-----BEGIN CERTIFICATE-----'#10 +
    'MIIB2DCCAX2gAwIBAgIUblAvxogTuzOrL050CGWc8mUJQNQwCgYIKoZIzj0EAwIw'#10 +
    'GTEXMBUGA1UEAwwOTHVtaSBUZXN0IFJvb3QwIBcNMjUwMTAxMDAwMDAwWhgPMjEy'#10 +
    'NTAxMDEwMDAwMDBaMCgxEjAQBgNVBAoMCUx1bWkgVGVzdDESMBAGA1UEAwwJbG9j'#10 +
    'YWxob3N0MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEaT2OeDH1AMDcyhOQKeLV'#10 +
    'jSeAuGsqYM7KYdShdhVSNUYC3t+w2U6lKg8HijiNWb5v4Weu24+5+9aAvt88dNUu'#10 +
    'TaOBkTCBjjAJBgNVHRMEAjAAMBMGA1UdJQQMMAoGCCsGAQUFBwMBMCwGA1UdEQQl'#10 +
    'MCOCCWxvY2FsaG9zdIcEfwAAAYcQAAAAAAAAAAAAAAAAAAAAATAdBgNVHQ4EFgQU'#10 +
    'kfOdImTGSG4NnahtC/nArZGpVoEwHwYDVR0jBBgwFoAU9yZEWr/tPxOziBkAPzdF'#10 +
    'JMN+AR8wCgYIKoZIzj0EAwIDSQAwRgIhANQS7X4j+dEBAltlZEYE0+weh4IK6B0e'#10 +
    'azPplSy3SIE0AiEAlDaDAv9QVFoaCR9brz1ZoVxe7hK0/BOIKdBK8p8np+4='#10 +
    '-----END CERTIFICATE-----'#10;

  TestPrivateKey =
    '-----BEGIN PRIVATE KEY-----'#10 +
    'MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgPjNjaqyQu0UgDkE6'#10 +
    '22v2yxTaZWfrGGscwY27Yb7/4SmhRANCAARpPY54MfUAwNzKE5Ap4tWNJ4C4aypg'#10 +
    'zsph1KF2FVI1RgLe37DZTqUqDweKOI1Zvm/hZ67bj7n71oC+3zx01S5N'#10 +
    '-----END PRIVATE KEY-----'#10;

/// <summary>이 인증서를 내는 서버의 TLS. 만든 쪽이 서버보다 오래 두고 Free 한다.</summary>
function NewTestAcceptor: TTlsAcceptor;
/// <summary>이 인증기관만 믿는 클라이언트의 설정. 만든 쪽이 Free 한다.</summary>
function NewTestTrust: TTlsClientSettings;

implementation

function NewTestAcceptor: TTlsAcceptor;
begin
  var Options := TTlsServerOptions.Create;
  try
    Options.Identity := TTlsIdentity.FromText(TestCertificate, TestPrivateKey);
    Result := TTlsAcceptor.Create(TTlsServerSettings.Create(Options));
  finally
    Options.Free;
  end;
end;

function NewTestTrust: TTlsClientSettings;
begin
  var Options := TTlsClientOptions.Create;
  try
    Options.ExtraAuthorities := TestAuthority;
    Options.OnlyExtraAuthorities := True;
    Result := TTlsClientSettings.Create(Options);
  finally
    Options.Free;
  end;
end;

end.
