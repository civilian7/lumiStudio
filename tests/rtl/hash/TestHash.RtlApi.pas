unit TestHash.RtlApi;

{ Delphi's System.Hash (THashMD5, THashSHA1, THashSHA2: all six versions) on its own, against known answers: since
  2026-12-21 it runs on System.Hash.Crypto.*, so comparing the two no longer checks either. The expected values are
  Python's hashlib and hmac: "abc", the empty message, a million "a" in chunks of 1000, a UTF-8 string through the
  UnicodeString overloads, HMAC with RFC 2104/4231's "Jefe" and with a key longer than a block (131 bytes of $AA).
  And the records' behaviour: no update after the digest, Reset, streams, a byte array's first bytes. }

interface

{$REGION 'uses'}
uses
  HashTestKit;
{$ENDREGION}

/// <summary>Runs every test of this unit (ok/FAIL a line).</summary>
procedure RunTests;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Hash;
{$ENDREGION}

type
  TKnownAnswers = record
    Name, Abc, Empty, Million, Utf8, Hmac, HmacLongKey: string;
  end;

const
  KnownAnswers: array[0..7] of TKnownAnswers = (
    (Name: 'MD5'; Abc: '900150983cd24fb0d6963f7d28e17f72';
     Empty: 'd41d8cd98f00b204e9800998ecf8427e';
     Million: '7707d6ae4e027c70eea2a935c2296f21';
     Utf8: '14a7c8fdec9e853315d6cf1afd020e75';
     Hmac: '750c783e6ab0b503eaa86e310a5db738';
     HmacLongKey: 'bfecaf4efff90a3a668f3922fec3762d'),
    (Name: 'SHA1'; Abc: 'a9993e364706816aba3e25717850c26c9cd0d89d';
     Empty: 'da39a3ee5e6b4b0d3255bfef95601890afd80709';
     Million: '34aa973cd4c4daa4f61eeb2bdbad27316534016f';
     Utf8: '51d33fc3af0cc7a38ff1b0a8c807b64dcf84f20f';
     Hmac: 'effcdf6ae5eb2fa2d27416d5f184df9c259a7c79';
     HmacLongKey: '90d0dace1c1bdc957339307803160335bde6df2b'),
    (Name: 'SHA224'; Abc: '23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7';
     Empty: 'd14a028c2a3a2bc9476102bb288234c415a2b01f828ea62ac5b3e42f';
     Million: '20794655980c91d8bbb4c1ea97618a4bf03f42581948b2ee4ee7ad67';
     Utf8: 'a9fd526f55df5d9cf88ae5eb93d9da3ea14b3803678756ce8267d533';
     Hmac: 'a30e01098bc6dbbf45690f3a7e9e6d0f8bbea2a39e6148008fd05e44';
     HmacLongKey: '95e9a0db962095adaebe9b2d6f0dbce2d499f112f2d2b7273fa6870e'),
    (Name: 'SHA256'; Abc: 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
     Empty: 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
     Million: 'cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0';
     Utf8: '292f57f5d19d8ac21b0d62d85956f60831505a12dc76eec9be74ce4ca52b8716';
     Hmac: '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843';
     HmacLongKey: '60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54'),
    (Name: 'SHA384'; Abc: 'cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7';
     Empty: '38b060a751ac96384cd9327eb1b1e36a21fdb71114be07434c0cc7bf63f6e1da274edebfe76f65fbd51ad2f14898b95b';
     Million: '9d0e1809716474cb086e834e310a4a1ced149e9c00f248527972cec5704c2a5b07b8b3dc38ecc4ebae97ddd87f3d8985';
     Utf8: '9fbb10486d6b6016d3a9550335688769080c734bd54f1f18c84c2549c6bd322add1ed2a9cf75929dc329ab8125b0c75b';
     Hmac: 'af45d2e376484031617f78d2b58a6b1b9c7ef464f5a01b47e42ec3736322445e8e2240ca5e69e2c78b3239ecfab21649';
     HmacLongKey: '4ece084485813e9088d2c63a041bc5b44f9ef1012a2b588f3cd11f05033ac4c60c2ef6ab4030fe8296248df163f44952'),
    (Name: 'SHA512'; Abc: 'ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f';
     Empty: 'cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e';
     Million: 'e718483d0ce769644e2e42c7bc15b4638e1f98b13b2044285632a803afa973ebde0ff244877ea60a4cb0432ce577c31beb009c5c2c49aa2e4eadb217ad8cc09b';
     Utf8: '1c1643b98e4ff4c635a8781ec4a7aaa19193ebb20c7a7efc6f0302a9d1acea7f21c63201deb1063d5e5d6df680310e2c88f1b01e410d632d188efc799a9f6826';
     Hmac: '164b7a7bfcf819e2e395fbe73b56e0a387bd64222e831fd610270cd7ea2505549758bf75c05a994a6d034f65f8f0e6fdcaeab1a34d4a6b4b636e070a38bce737';
     HmacLongKey: '80b24263c7c1a3ebb71493c1dd7be8b49b46d1f41b4aeec1121b013783f8f3526b56d037e05f2598bd0fd2215d6a1e5295e64f73f63f0aec8b915a985d786598'),
    (Name: 'SHA512_224'; Abc: '4634270f707b6a54daae7530460842e20e37ed265ceee9a43e8924aa';
     Empty: '6ed0dd02806fa89e25de060c19d3ac86cabb87d6a0ddd05c333b84f4';
     Million: '37ab331d76f0d36de422bd0edeb22a28accd487b7a8453ae965dd287';
     Utf8: 'f447ca920462075e9ece5536448e53dfcf28ba65a2b7cc64da486726';
     Hmac: '4a530b31a79ebcce36916546317c45f247d83241dfb818fd37254bde';
     HmacLongKey: '29bef8ce88b54d4226c3c7718ea9e32ace2429026f089e38cea9aeda'),
    (Name: 'SHA512_256'; Abc: '53048e2681941ef99b2e29b76b4c7dabe4c2d0c634fc6d46e0e2f13107e7af23';
     Empty: 'c672b8d1ef56ed28ab87c3622c5114069bdd3ad7b8f9737498d0c01ecef0967a';
     Million: '9a59a052930187a97038cae692f30708aa6491923ef5194394dc68d56c74fb21';
     Utf8: '9ea09ffc11780fcc9dc1d3434696cb5beb32afcee3ab5f75013d76ebc8dec714';
     Hmac: '6df7b24630d5ccb2ee335407081a87188c221489768fa2020513b2d593359456';
     HmacLongKey: '87123c45f7c537a404f8f47cdbedda1fc9bec60eeb971982ce7ef10e774e6539'));

  HmacKey = 'Jefe';
  HmacData = 'what do ya want for nothing?';
  LongKeyData = 'Test Using Larger Than Block-Size Key - Hash Key First';
  Utf8Text = '한글 😀';

function Sha2Version(const AName: string): THashSHA2.TSHA2Version;
begin
  if AName = 'SHA224' then
    Result := THashSHA2.TSHA2Version.SHA224
  else if AName = 'SHA256' then
    Result := THashSHA2.TSHA2Version.SHA256
  else if AName = 'SHA384' then
    Result := THashSHA2.TSHA2Version.SHA384
  else if AName = 'SHA512' then
    Result := THashSHA2.TSHA2Version.SHA512
  else if AName = 'SHA512_224' then
    Result := THashSHA2.TSHA2Version.SHA512_224
  else
    Result := THashSHA2.TSHA2Version.SHA512_256;
end;

{ the hash of AData by the algorithm named AName (KnownAnswers' names), fed in chunks of AChunk bytes }
function RtlHash(const AName: string; const AData: TBytes; AChunk: Integer): string;
begin
  var Md5 := THashMD5.Create;
  var Sha1 := THashSHA1.Create;
  var Sha2 := THashSHA2.Create(Sha2Version(AName));
  var Position := 0;
  while Position < Length(AData) do
  begin
    var Count := Length(AData) - Position;
    if Count > AChunk then
      Count := AChunk;
    if AName = 'MD5' then
      Md5.Update(AData[Position], Count)
    else if AName = 'SHA1' then
      Sha1.Update(AData[Position], Count)
    else
      Sha2.Update(AData[Position], Count);
    Inc(Position, Count);
  end;
  if AName = 'MD5' then
    Result := Md5.HashAsString
  else if AName = 'SHA1' then
    Result := Sha1.HashAsString
  else
    Result := Sha2.HashAsString;
end;

{ the hash of AText's UTF-8 through the class function GetHashString(UnicodeString) }
function RtlHashOfText(const AName, AText: string): string;
begin
  if AName = 'MD5' then
    Result := THashMD5.GetHashString(AText)
  else if AName = 'SHA1' then
    Result := THashSHA1.GetHashString(AText)
  else
    Result := THashSHA2.GetHashString(AText, Sha2Version(AName));
end;

function RtlHmac(const AName: string; const AData, AKey: TBytes): string;
begin
  if AName = 'MD5' then
    Result := THash.DigestAsString(THashMD5.GetHMACAsBytes(AData, AKey))
  else if AName = 'SHA1' then
    Result := THash.DigestAsString(THashSHA1.GetHMACAsBytes(AData, AKey))
  else
    Result := THash.DigestAsString(THashSHA2.GetHMACAsBytes(AData, AKey, Sha2Version(AName)));
end;

procedure CheckKnownAnswers(const AAnswers: TKnownAnswers);
begin
  var Name := AAnswers.Name;
  Expect.AreEqual(AAnswers.Abc, RtlHash(Name, TEncoding.ASCII.GetBytes('abc'), MaxInt), 'abc');
  Expect.AreEqual(AAnswers.Abc, RtlHash(Name, TEncoding.ASCII.GetBytes('abc'), 1), 'abc, a byte at a time');
  Expect.AreEqual(AAnswers.Empty, RtlHash(Name, nil, MaxInt), 'empty');
  var Million: TBytes;
  SetLength(Million, 1000000);
  FillChar(Million[0], Length(Million), Ord('a'));
  Expect.AreEqual(AAnswers.Million, RtlHash(Name, Million, 1000), 'a million "a"');
  Expect.AreEqual(AAnswers.Utf8, RtlHashOfText(Name, Utf8Text), 'UTF-8 text');
  Expect.AreEqual(AAnswers.Hmac, RtlHmac(Name, TEncoding.ASCII.GetBytes(HmacData), TEncoding.ASCII.GetBytes(HmacKey)),
    'HMAC');
  var LongKey: TBytes;
  SetLength(LongKey, 131);
  FillChar(LongKey[0], Length(LongKey), $AA);
  Expect.AreEqual(AAnswers.HmacLongKey, RtlHmac(Name, TEncoding.ASCII.GetBytes(LongKeyData), LongKey),
    'HMAC, a key longer than a block');
end;

procedure CheckBehaviour;
begin
  { no update once the digest was taken; Reset starts again }
  var Sha2 := THashSHA2.Create(THashSHA2.TSHA2Version.SHA384);
  Sha2.Update(TEncoding.ASCII.GetBytes('abc'));
  var First := Sha2.HashAsString;
  Expect.AreEqual(First, Sha2.HashAsString, 'the digest twice');
  Expect.WillRaise(
    procedure
    begin
      Sha2.Update(TEncoding.ASCII.GetBytes('x'));
    end, EHashException, 'update after the digest');
  Sha2.Reset;
  Sha2.Update(TEncoding.ASCII.GetBytes('abc'));
  Expect.AreEqual(First, Sha2.HashAsString, 'after Reset');

  var Md5 := THashMD5.Create;
  Md5.HashAsBytes;
  Expect.WillRaise(
    procedure
    begin
      Md5.Update(TEncoding.ASCII.GetBytes('x'));
    end, EHashException, 'MD5 update after the digest');

  { a stream gives what its bytes give }
  var Data: TBytes;
  SetLength(Data, 10000);
  for var I := 0 to High(Data) do
    Data[I] := Byte(I * 7 + 3);
  var Stream := TBytesStream.Create(Data);
  try
    Expect.AreEqual(RtlHash('SHA512_256', Data, MaxInt),
      THashSHA2.GetHashString(Stream, THashSHA2.TSHA2Version.SHA512_256), 'stream');
  finally
    Stream.Free;
  end;

  { Update(bytes, n): the first n bytes }
  var Sha1 := THashSHA1.Create;
  Sha1.Update(TEncoding.ASCII.GetBytes('abcdef'), 3);
  Expect.AreEqual(KnownAnswers[1].Abc, Sha1.HashAsString, 'first bytes of an array');

  Expect.AreEqual(28, THashSHA2.Create(THashSHA2.TSHA2Version.SHA512_224).GetHashSize, 'SHA512_224 size');
  Expect.AreEqual(128, THashSHA2.Create(THashSHA2.TSHA2Version.SHA512_224).GetBlockSize, 'SHA512_224 block');
  Expect.AreEqual(Integer(64), Integer(THashSHA2.Create(THashSHA2.TSHA2Version.SHA224).GetBlockSize), 'SHA224 block');
end;

{ (a function of its own: a closure made in the loop's body would see the loop's last value) }
procedure RunKnownAnswers(const AAnswers: TKnownAnswers);
begin
  RunTest('TRtlHashTests.KnownAnswers(' + AAnswers.Name + ')',
    procedure
    begin
      CheckKnownAnswers(AAnswers);
    end);
end;

procedure RunTests;
begin
  for var Answers in KnownAnswers do
    RunKnownAnswers(Answers);
  RunTest('TRtlHashTests.Behaviour', CheckBehaviour);
end;

end.
