program nettest;
{ What the net package does on Linux by means of its own: the texts of addresses and names, the interfaces, the console
  log, NTLM's digest. Connections, HTTP and TLS are tests/net's (conformance, adopt, serverunits). }
uses
  SysUtils, System.Classes, System.IOUtils, System.Log, BaseUnix, Net.IpUtils, Net.IpText.Linux, Net.DnsTypes, Net.NetworkInterfaces, Net.Logger, Net.Ntlm;

var
  Failures: Integer;

procedure Check(const AName: string; AOk: Boolean; const AGot: string = '');
begin
  if AOk then WriteLn('ok   ', AName)
  else
  begin
    WriteLn('FAIL ', AName, ' ', AGot);
    Inc(Failures);
  end;
end;

procedure Address(const AText, AExpected: string);
begin
  var Parsed: TIpAddress;
  var Got := if TIpAddress.TryParse(AText, Parsed) then Parsed.ToString else 'none';
  Check('address ' + AText, Got = AExpected, Got);
end;

procedure Name(const AText, AExpected: string);
begin
  var Got := DnsNameToAscii(AText);
  Check('name ' + AText, Got = AExpected, Got);
end;

{ what the console log writes: standard output is a file meanwhile }
function Logged: string;
begin
  Flush(Output);
  var FileName := 'logged.txt';
  var Descriptor := fpOpen(FileName, O_RDWR or O_CREAT or O_TRUNC, &600);
  var Old := fpDup(1);
  fpDup2(Descriptor, 1);
  SetupLogging('', True, llInfo);
  TLog.Instance.Warn('Net', '한글 warning');
  { at once: read before anything else could empty the buffer }
  Result := '';
  for var I := 1 to 50 do
  begin
    Result := TEncoding.UTF8.GetString(TFile.ReadAllBytes(FileName));
    if Result <> '' then
      Break;
    Sleep(20);
  end;
  fpDup2(Old, 1);
end;

begin
  Address('::1', '::1');
  Address('2001:DB8:0:0:0:0:0:1', '2001:db8::1');
  Address('fe80::1%eth0', 'fe80::1');
  Address('::ffff:10.0.0.1', '::ffff:10.0.0.1');
  Address('10.1.2.3', '10.1.2.3');
  Address('1::2::3', 'none');
  Address('fe80::12345', 'none');
  Check('subnet', SameSubnet('2001:db8::1', '2001:db8::ffff', 64) and not SameSubnet('2001:db8::1', '2001:db9::1', 32));

  Name('한글.kr', 'xn--bj0bj06e.kr');
  Name('www.example.com', 'www.example.com');
  Name('bücher.example', 'xn--bcher-kva.example');
  Name('BÜCHER.example', 'xn--bcher-kva.example');
  var Tight: array[0..3] of Char;
  Check('name without room', IdnToAscii(0, '한글', 2, @Tight[0], 4) = 0);

  var Loop := -1;
  var All := TNetworkInterfaces.GetAll;
  for var I := 0 to High(All) do
    if All[I].FriendlyName = 'lo' then
      Loop := I;
  Check('loopback', (Loop >= 0) and All[Loop].IsLoopback and (All[Loop].Status = nsUp) and (All[Loop].MacAddress = '') and (All[Loop].IfIndex = 1) and
    (All[Loop].Mtu > 1000));
  var Has127 := False;
  if Loop >= 0 then
    for var Item in All[Loop].Unicast do
      if (Item.IpAddress = '127.0.0.1') and Item.IsIPv4 and (Item.PrefixLength = 8) then
        Has127 := True;
  Check('loopback address', Has127);
  var Twice := False;
  for var I := 0 to High(All) do
    for var J := I + 1 to High(All) do
      if All[I].AdapterName = All[J].AdapterName then
        Twice := True;
  Check('each once', not Twice);
  var Cards := 0;
  for var Item in All do
    if (Item.NicType = ntEthernet) and (Length(Item.MacBytes) = 6) and (Length(Item.MacAddress) = 17) then
      Inc(Cards);
  { a container has one too; none at all would be a machine without a network }
  Check('ethernet with its address', Cards > 0);
  for var Text in TNetworkInterfaces.GetLocalIPv4Addresses do
    Check('own address ' + Text, IsValidIpv4(Text) and not Text.StartsWith('127.'));
  var Found: TNetworkInterface;
  Check('find by name', TNetworkInterfaces.FindByName('LO', Found) and not TNetworkInterfaces.FindByName('no such one', Found));

  var Text := Logged;
  Check('log line at once, no colours in a file', Text.Contains('한글 warning') and not Text.Contains(#27), Text);

  { MS-NLMP 4.2.4.1.1; MD4 comes from OpenSSL's legacy provider }
  var Digest := '';
  for var Item in TNtlm.NtOwfV2('User', 'Domain', 'Password') do
    Digest := Digest + IntToHex(Item, 2);
  Check('NTOWFv2', Digest = '0C868A403BFD7A93A3001EF22EF02E3F', Digest);

  WriteLn('failures: ', Failures);
  ExitCode := Ord(Failures > 0);
end.
