{ The buffers of StrAlloc and its kin (sizes in characters, each freed by its own StrDispose) and the characters of a
  UTF-16 PChar: the answers are those of Delphi 13, but that a size too large to be kept is refused. }
unit StrAllocTests;

interface

uses
  System.SysUtils,
  System.AnsiStrings,
  fpcunit,
  testregistry,
  TestChk;

type
  TStrAllocTests = class(TTestCase)
  published
    procedure Alloc_SizeIsInCharacters;
    procedure Alloc_HoldsWhatItSays;
    procedure Alloc_RefusesASizeThatDoesNotFit;
    procedure New_CopiesAnEmptyTextToo;
    procedure Pas_IsTheWholeText;
    procedure ByteType_TellsTheHalvesOfAPair;
    procedure NextChar_StepsOverAPair;
    procedure NextChar_StaysAtTheEnd;
  end;

implementation

const
  { a, a pair, b, a low half alone, a high half alone, c, a high half at the end }
  Mixed = 'a'#$D83D#$DE00'b'#$DE00#$D83D'c'#$D83D;

procedure TStrAllocTests.Alloc_SizeIsInCharacters;
begin
  var Text: PChar := System.SysUtils.StrAlloc(10);
  Chk.AreEqual(10, Integer(System.SysUtils.StrBufSize(Text)), 'StrAlloc');
  System.SysUtils.StrDispose(Text);
  Text := WideStrAlloc(7);
  Chk.AreEqual(7, Integer(System.SysUtils.StrBufSize(Text)), 'WideStrAlloc');
  System.SysUtils.StrDispose(Text);
  Text := System.SysUtils.StrAlloc(0);
  Chk.AreEqual(0, Integer(System.SysUtils.StrBufSize(Text)), 'an empty buffer');
  System.SysUtils.StrDispose(Text);

  var Bytes: PAnsiChar := System.SysUtils.AnsiStrAlloc(10);
  Chk.AreEqual(10, Integer(System.SysUtils.StrBufSize(Bytes)), 'AnsiStrAlloc');
  System.SysUtils.StrDispose(Bytes);
  Bytes := System.AnsiStrings.AnsiStrAlloc(9);
  Chk.AreEqual(9, Integer(System.AnsiStrings.StrBufSize(Bytes)), 'the one of System.AnsiStrings');
  System.AnsiStrings.StrDispose(Bytes);
end;

{ every character of the buffer written, the heap whole after it }
procedure TStrAllocTests.Alloc_HoldsWhatItSays;
begin
  var Before := GetFPCHeapStatus.CurrHeapUsed;
  for var I := 1 to 200 do
  begin
    var Text: PChar := System.SysUtils.StrAlloc(I);
    for var J := 0 to I - 2 do
      Text[J] := #$AC00;
    Text[I - 1] := #0;
    Chk.AreEqual(I - 1, Integer(System.SysUtils.StrLen(Text)));
    var Copied := System.SysUtils.StrNew(Text);
    Chk.AreEqual(I, Integer(System.SysUtils.StrBufSize(Copied)));
    System.SysUtils.StrDispose(Copied);
    System.SysUtils.StrDispose(Text);
  end;
  Chk.IsTrue(GetFPCHeapStatus.CurrHeapUsed <= Before + 4096, 'all given back');
end;

procedure TStrAllocTests.Alloc_RefusesASizeThatDoesNotFit;
begin
  Chk.WillRaise(procedure begin System.SysUtils.StrAlloc($7FFFFFFF); end, EOutOfMemory, 'its bytes are over 4 GB');
  Chk.WillRaise(procedure begin System.SysUtils.StrAlloc($80000001); end, EOutOfMemory, 'twice it is 2');
  Chk.WillRaise(procedure begin System.SysUtils.AnsiStrAlloc($FFFFFFFE); end, EOutOfMemory, 'with the size itself');
end;

procedure TStrAllocTests.New_CopiesAnEmptyTextToo;
begin
  var Text := System.SysUtils.StrNew(PChar(''));
  Chk.IsTrue((Text <> nil) and (Text^ = #0), 'PChar');
  Chk.AreEqual(1, Integer(System.SysUtils.StrBufSize(Text)));
  System.SysUtils.StrDispose(Text);
  var Bytes := System.SysUtils.StrNew(PAnsiChar(''));
  Chk.IsTrue((Bytes <> nil) and (Bytes^ = #0), 'PAnsiChar');
  System.SysUtils.StrDispose(Bytes);
  Text := nil;
  Chk.IsTrue(System.SysUtils.StrNew(Text) = nil, 'nil');
end;

procedure TStrAllocTests.Pas_IsTheWholeText;
begin
  Chk.AreEqual('abc', string(System.AnsiStrings.StrPas(PAnsiChar('abc'))));
end;

procedure TStrAllocTests.ByteType_TellsTheHalvesOfAPair;
begin
  var Text: string := Mixed;
  var Found := '';
  for var I := 1 to Length(Text) + 1 do
    Found := Found + IntToStr(Ord(System.SysUtils.StrByteType(PChar(Text), I)));
  Chk.AreEqual('012021010', Found);
  Chk.IsTrue(System.SysUtils.StrByteType(PChar(Text), 0) = mbSingleByte, 'nothing before the first');
end;

procedure TStrAllocTests.NextChar_StepsOverAPair;
begin
  var Text: string := Mixed;
  var Sizes := '';
  var Steps := '';
  for var I := 0 to Length(Text) do
  begin
    var At := PChar(Text) + I;
    Sizes := Sizes + IntToStr(System.SysUtils.StrCharLength(At));
    Steps := Steps + IntToStr(System.SysUtils.StrNextChar(At) - At);
  end;
  Chk.AreEqual('242222222', Sizes, 'in bytes');
  Chk.AreEqual('121111110', Steps);
end;

procedure TStrAllocTests.NextChar_StaysAtTheEnd;
begin
  var Text: string := '가'#$D83D#$DE00;
  var At := PChar(Text);
  for var I := 1 to 10 do
    At := System.SysUtils.StrNextChar(At);
  Chk.AreEqual(3, Integer(At - PChar(Text)));
end;

initialization
  RegisterTest(TStrAllocTests);

end.
