unit ConfigTests;

{ The configuration: what is refused, what is warned about, where secrets come from. }

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TConfigTests = class(TTestCase)
  strict private
    { AText with ' for " }
    function FaultOf(const AText: string): string;
    function WarningsOf(const AText: string): string;
  published
    procedure Empty_HasTheDefaults;
    procedure Broken_SaysWhere;
    procedure UnknownKey_IsRefusedWithItsPlace;
    procedure MissingUri_IsRefused;
    procedure WrongType_IsRefused;
    procedure Secret_ComesFromTheEnvironment;
    procedure Secret_NotSet_IsRefusedByName;
    procedure Secret_ComesFromAFile;
    procedure PlainPassword_IsWarnedAndHidden;
    procedure ShortSigningSecret_IsRefused;
    procedure Auth_JwksAndSecret_IsRefused;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  Winapi.Windows,
  Server.Config,
  Server.Secrets,
  TestChk;
{$ENDREGION}

function Json(const AText: string): string;
begin
  Result := AText.Replace('''', '"');
end;

function TConfigTests.FaultOf(const AText: string): string;
begin
  Result := '';
  try
    var Config := autofree TServerConfig.Create(Json(AText), GetCurrentDir);
    Config.ServicePackage('');
  except
    on E: EServerConfig do
      Result := E.Message;
  end;
end;

function TConfigTests.WarningsOf(const AText: string): string;
begin
  var Config := autofree TServerConfig.Create(Json(AText), GetCurrentDir);
  Result := string.Join(#10, Config.Warnings);
end;

procedure TConfigTests.Empty_HasTheDefaults;
begin
  var Config := autofree TServerConfig.Create('{}', GetCurrentDir);
  Chk.AreEqual('127.0.0.1', Config.Listen.address, 'only this computer');
  Chk.AreEqual(8080, Config.Listen.port, 'port');
  Chk.AreEqual(48, Config.Limits.concurrentRequests, 'at a time');
  Chk.AreEqual(Int64(4 * 1024 * 1024), Config.Limits.bodyBytes, 'body');
  Chk.AreEqual(200, Config.Limits.pageRows, 'rows');
end;

procedure TConfigTests.Broken_SaysWhere;
begin
  Chk.Contains(FaultOf('{ ''listen'': '), 'is not JSON', 'cut off');
  Chk.Contains(FaultOf('[]'), 'must be a JSON object', 'an array');
end;

procedure TConfigTests.UnknownKey_IsRefusedWithItsPlace;
begin
  Chk.Contains(FaultOf('{''lisen'':{}}'), 'lisen', 'at the top');
  Chk.Contains(FaultOf('{''listen'':{''prot'':1}}'), 'listen.prot', 'in a section');
  Chk.Contains(FaultOf('{''databases'':{''main'':{''uri'':''a.db'',''pool'':1}}}'), 'databases.main.pool', 'in a database');
  Chk.Contains(FaultOf('{''services'':{''a'':{''pakage'':''a.fpl''}}}'), 'services.a.pakage', 'in a service');
end;

procedure TConfigTests.MissingUri_IsRefused;
begin
  Chk.Contains(FaultOf('{''databases'':{''main'':{''maxPool'':3}}}'), 'databases.main.uri', 'place');
end;

procedure TConfigTests.WrongType_IsRefused;
begin
  Chk.Contains(FaultOf('{''listen'':{''port'':''80''}}'), 'listen.port', 'a text');
  Chk.Contains(FaultOf('{''listen'':{''port'':70000}}'), 'listen.port', 'too large');
  Chk.Contains(FaultOf('{''limits'':{''concurrentRequests'':0}}'), 'limits.concurrentRequests', 'none');
end;

procedure TConfigTests.Secret_ComesFromTheEnvironment;
begin
  SetEnvironmentVariable('LUMI_TEST_PASSWORD', 'from-environment');
  var Config := autofree TServerConfig.Create(
    Json('{''databases'':{''main'':{''uri'':''a.db'',''password'':''env:LUMI_TEST_PASSWORD''}}}'), GetCurrentDir);
  Chk.AreEqual('from-environment', Config.Databases['main'].password, 'password');
  Chk.AreEqual(0, Length(Config.Warnings), 'warnings');
  Chk.AreEqual('to *** it', HideSecrets('to from-environment it'), 'hidden');
end;

procedure TConfigTests.Secret_NotSet_IsRefusedByName;
begin
  Chk.Contains(FaultOf('{''databases'':{''main'':{''uri'':''a.db'',''password'':''env:LUMI_NOT_THERE''}}}'),
    'databases.main.password: the environment variable LUMI_NOT_THERE', 'name');
end;

procedure TConfigTests.Secret_ComesFromAFile;
begin
  var Folder := ExtractFilePath(ParamStr(0));
  TFile.WriteAllText(TPath.Combine(Folder, 'secret.txt'), 'from-a-file' + sLineBreak, TEncoding.UTF8);
  var Config := autofree TServerConfig.Create(
    Json('{''databases'':{''main'':{''uri'':''a.db'',''password'':''file:secret.txt''}}}'), Folder);
  Chk.AreEqual('from-a-file', Config.Databases['main'].password, 'password');
end;

procedure TConfigTests.PlainPassword_IsWarnedAndHidden;
begin
  var Warnings := WarningsOf('{''databases'':{''main'':{''uri'':''postgresql://app:in-the-uri@db/erp''},' +
    '''other'':{''uri'':''b.db'',''password'':''in-the-file''}},' +
    '''services'':{''a'':{''settings'':{''mailPassword'':''in-settings''}}}}');
  Chk.Contains(Warnings, 'databases.main.uri', 'in an address');
  Chk.Contains(Warnings, 'databases.other.password', 'in a password');
  Chk.Contains(Warnings, 'services.a.settings.mailPassword', 'in a setting');
  Chk.IsFalse(Warnings.Contains('in-the') or Warnings.Contains('in-settings'), 'the warning shows none');
  Chk.AreEqual('*** *** ***', HideSecrets('in-the-uri in-the-file in-settings'), 'hidden');
end;

procedure TConfigTests.ShortSigningSecret_IsRefused;
begin
  SetEnvironmentVariable('LUMI_TEST_SIGNING', 'short-one');
  var Fault := FaultOf('{''auth'':{''secret'':''env:LUMI_TEST_SIGNING''}}');
  Chk.Contains(Fault, 'auth.secret', 'place');
  Chk.IsFalse(Fault.Contains('short-one'), 'not shown');
end;

procedure TConfigTests.Auth_JwksAndSecret_IsRefused;
begin
  SetEnvironmentVariable('LUMI_TEST_SIGNING', PChar(StringOfChar('s', 32)));
  Chk.Contains(FaultOf('{''auth'':{''secret'':''env:LUMI_TEST_SIGNING'',''jwks'':''https://a/b''}}'), 'one of', 'both');
  Chk.Contains(FaultOf('{''auth'':{''issuer'':''erp''}}'), 'one of', 'none');
end;

initialization
  RegisterTest(TConfigTests);

end.
