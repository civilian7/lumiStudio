unit ZipCryptoTests;

{ The encryptions of ZIP files against what another program wrote, and names from archives that would leave the folder
  or that Windows does not take. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  System.Crypt,
  System.SafePaths,
  System.Compress,
  System.Compress.ZipCrypto,
  fpcunit,
  testregistry,
  Testing.Checks;
{$ENDREGION}

type
  TZipCryptoTests = class(TTestCase)
  published
    procedure AesReadsAnotherProgram;
    procedure AesWritesTheSame;
    procedure AesInPieces;
    procedure AesOfAllStrengths;
    procedure ChangedDataHasAnotherCode;
    procedure WrongPasswordHasAnotherVerifier;
    procedure WhatCannotBeIsTold;
    procedure ZipCryptoReadsAnotherProgram;
  end;

  TSafePathTests = class(TTestCase)
  published
    procedure NamesStay;
    procedure NamesWindowsDoesNotTake;
    procedure Devices;
    procedure PathsStayBelow;
    procedure ExtractAllStaysInTheFolder;
    procedure ExtractAllTakesLongPaths;
  end;

implementation

const
  Plain = 'lumi lumi lumi: a few bytes of text.';
  { 7-Zip reads the file these are from }
  Salt = '1cb0339425f3e47c6131b77d4c1f2e8b';
  Verifier = $01ED;
  Packed256 = '0bfa0aefef3a805ceb460f84a15959aefaaca50484b6879b63979117ac29912fdd3c5679';
  Code = 'f475901a8c3b0d4e583c';
  PackedOld = 'a4dcf9feadff0f51ae0c6971b8df9063f22641c222d73ac5d58da0863c22b3feeb945b75';

function Secret: TBytes;
begin
  Result := TEncoding.UTF8.GetBytes('secret');
end;

{ TZipCryptoTests }

procedure TZipCryptoTests.AesReadsAnotherProgram;
begin
  var Aes := TZipAes.Create(Secret, TCrypt.HexDecode(Salt), AesStrength256);
  try
    TCheck.Equal(Verifier, Aes.Verifier);
    var Data := TCrypt.HexDecode(Packed256);
    Aes.Decrypt(@Data[0], Length(Data));
    TCheck.Equal(Plain, TEncoding.UTF8.GetString(Data));
    TCheck.Equal(Code, TCrypt.HexEncode(Aes.Code));
  finally
    Aes.Free;
  end;
end;

procedure TZipCryptoTests.AesWritesTheSame;
begin
  var Aes := TZipAes.Create(Secret, TCrypt.HexDecode(Salt), AesStrength256);
  try
    var Data := TEncoding.UTF8.GetBytes(Plain);
    Aes.Encrypt(@Data[0], Length(Data));
    TCheck.Equal(Packed256, TCrypt.HexEncode(Data));
    TCheck.Equal(Code, TCrypt.HexEncode(Aes.Code));
  finally
    Aes.Free;
  end;
end;

procedure TZipCryptoTests.AesInPieces;
const
  { more than one run of counters }
  Size = 200003;
begin
  var Whole: TBytes := nil;
  SetLength(Whole, Size);
  for var I := 0 to Size - 1 do
    Whole[I] := Byte(I * 5);
  var Pieces := Copy(Whole);
  var One := TZipAes.Create(Secret, TCrypt.HexDecode(Salt), AesStrength256);
  var Other := TZipAes.Create(Secret, TCrypt.HexDecode(Salt), AesStrength256);
  try
    One.Encrypt(@Whole[0], Size);
    var Place := 0;
    var Step := 1;
    while Place < Size do
    begin
      if Step > Size - Place then
        Step := Size - Place;
      Other.Encrypt(@Pieces[Place], Step);
      Inc(Place, Step);
      Step := Step * 3 mod 65521;
    end;
    TCheck.IsTrue(CompareMem(@Whole[0], @Pieces[0], Size));
    TCheck.Equal(TCrypt.HexEncode(One.Code), TCrypt.HexEncode(Other.Code));
  finally
    One.Free;
    Other.Free;
  end;
end;

procedure TZipCryptoTests.AesOfAllStrengths;
begin
  for var Strength := 1 to 3 do
  begin
    var Given := TZipAes.RandomSalt(Strength);
    TCheck.Equal(4 + 4 * Strength, Length(Given));
    var Writer := TZipAes.Create(Secret, Given, Strength);
    var Reader := TZipAes.Create(Secret, Given, Strength);
    try
      var Data := TEncoding.UTF8.GetBytes(Plain);
      Writer.Encrypt(@Data[0], Length(Data));
      TCheck.NotEqual(Plain, TEncoding.ANSI.GetString(Data));
      Reader.Decrypt(@Data[0], Length(Data));
      TCheck.Equal(Plain, TEncoding.UTF8.GetString(Data));
      TCheck.Equal(TCrypt.HexEncode(Writer.Code), TCrypt.HexEncode(Reader.Code));
    finally
      Writer.Free;
      Reader.Free;
    end;
  end;
end;

procedure TZipCryptoTests.ChangedDataHasAnotherCode;
begin
  var Aes := TZipAes.Create(Secret, TCrypt.HexDecode(Salt), AesStrength256);
  try
    var Data := TCrypt.HexDecode(Packed256);
    Data[7] := Data[7] xor 1;
    Aes.Decrypt(@Data[0], Length(Data));
    TCheck.NotEqual(Code, TCrypt.HexEncode(Aes.Code));
  finally
    Aes.Free;
  end;
end;

procedure TZipCryptoTests.WrongPasswordHasAnotherVerifier;
begin
  var Aes := TZipAes.Create(TEncoding.UTF8.GetBytes('Secret'), TCrypt.HexDecode(Salt), AesStrength256);
  try
    TCheck.IsTrue(Aes.Verifier <> Verifier);
  finally
    Aes.Free;
  end;
end;

procedure TZipCryptoTests.WhatCannotBeIsTold;
begin
  TCheck.Raises<ECompressPasswordError>(procedure
    begin
      TZipAes.Create(nil, TCrypt.HexDecode(Salt), AesStrength256).Free;
    end);
  for var Strength in [0, 4] do
  begin
    var Given := Strength;
    TCheck.Raises<ECompressError>(procedure
      begin
        TZipAes.Create(Secret, TCrypt.HexDecode(Salt), Given).Free;
      end);
  end;
end;

procedure TZipCryptoTests.ZipCryptoReadsAnotherProgram;
begin
  var Old := TZipCrypto.Create(Secret);
  try
    var Data := TCrypt.HexDecode(PackedOld);
    Old.Decrypt(@Data[0], 5);
    Old.Decrypt(@Data[5], Length(Data) - 5);
    TCheck.Equal(Plain, TEncoding.UTF8.GetString(Data));
  finally
    Old.Free;
  end;
end;

{ TSafePathTests }

procedure TSafePathTests.NamesStay;
begin
  for var Name in ['a.txt', '.gitignore', '한글 이름.hwp', 'a b', 'COM10', 'CONSOLE', 'nul_', 'a..b'] do
    TCheck.Equal(Name, SafeFileName(Name));
end;

procedure TSafePathTests.NamesWindowsDoesNotTake;
begin
  TCheck.Equal('a_b', SafeFileName('a:b'));
  TCheck.Equal('a_b_c', SafeFileName('a\b/c'));
  TCheck.Equal('________', SafeFileName('<>:"|?*'#9));
  TCheck.Equal('a', SafeFileName('a. .'));
  TCheck.Equal('', SafeFileName('..'));
  TCheck.Equal('', SafeFileName(' '));
end;

procedure TSafePathTests.Devices;
begin
  for var Name in ['NUL', 'con', 'Aux.txt', 'COM1', 'lpt9.a.b', 'CONIN$', 'conout$', 'NUL .txt', 'COM'#$00B9,
    'LPT'#$00B3'.txt'] do
    TCheck.Equal('_' + Name, SafeFileName(Name));
end;

{ with the system's delimiter }
function Local(const APath: string): string;
begin
  Result := APath.Replace('\', PathDelim);
end;

procedure TSafePathTests.PathsStayBelow;
begin
  TCheck.Equal(Local('a\b\c.txt'), SafeRelativePath('a/b\c.txt'));
  TCheck.Equal('x', SafeRelativePath('../../x'));
  TCheck.Equal(Local('a\x'), SafeRelativePath('a/../x'));
  TCheck.Equal('x', SafeRelativePath('/x'));
  TCheck.Equal(Local('C_\x'), SafeRelativePath('C:\x'));
  TCheck.Equal(Local('server\share\x'), SafeRelativePath('\\server\share\x'));
  TCheck.Equal(Local('_\C_\x'), SafeRelativePath('\\?\C:\x'));
  TCheck.Equal('', SafeRelativePath('../..'));
  TCheck.Equal('', SafeRelativePath(''));
end;

function TestFolder: string;
begin
  Result := TPath.Combine(ExtractFilePath(ParamStr(0)), 'safepaths');
end;

procedure TSafePathTests.ExtractAllStaysInTheFolder;
begin
  var Root := TestFolder;
  TDirectory.CreateDirectory(Root);
  try
    var Name := TPath.Combine(Root, 'a.tar');
    var Writer := TArchiveWriter.Create(Name, safTar);
    try
      for var Entry in ['../out.txt', 'in/ok.txt', 'in/a:b.txt', 'in/aux.txt'] do
        Writer.AddBuffer(Entry, TEncoding.UTF8.GetBytes(Entry));
      Writer.Finish;
    finally
      Writer.Free;
    end;
    var Target := TPath.Combine(Root, 'to');
    TArchive.ExtractAll(Name, Target);
    TCheck.IsFalse(TFile.Exists(TPath.Combine(Root, 'out.txt')), 'outside');
    TCheck.Equal('in/ok.txt', TFile.ReadAllText(Target + '\in\ok.txt'));
    TCheck.Equal('in/a:b.txt', TFile.ReadAllText(Target + '\in\a_b.txt'));
    TCheck.Equal('in/aux.txt', TFile.ReadAllText(Target + '\in\_aux.txt'));
    TCheck.Equal(3, Length(TDirectory.GetFiles(Target + '\in')));
  finally
    TDirectory.Delete(Root, True);
  end;
end;

procedure TSafePathTests.ExtractAllTakesLongPaths;
begin
  var Root := TestFolder;
  TDirectory.CreateDirectory(Root);
  try
    var Name := TPath.Combine(Root, 'a.tar');
    var Part := StringOfChar('n', 100);
    var Entry := Part + '/' + Part + '/' + Part + '/x.txt';
    var Writer := TArchiveWriter.Create(Name, safTar);
    try
      Writer.AddBuffer(Entry, TEncoding.UTF8.GetBytes('long'));
      Writer.Finish;
    finally
      Writer.Free;
    end;
    var Target := TPath.Combine(Root, 'to');
    TArchive.ExtractAll(Name, Target);
    TCheck.IsTrue(FileExists(LongPath(Target + '\' + Entry.Replace('/', '\'))));
  finally
    TDirectory.Delete('\\?\' + Root, True);
  end;
end;

initialization
  RegisterTest(TZipCryptoTests);
  RegisterTest(TSafePathTests);

end.
