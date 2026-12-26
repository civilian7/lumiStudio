{ The AnsiStr... functions over PWideChar (Delphi's PChar): the answers are those of Delphi 13,
  but that an empty text has no character before its first. }
unit AnsiStrTests;

interface

uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk;

type
  TAnsiStrTests = class(TTestCase)
  published
    procedure Find_FirstAndLast;
    procedure LastChar_StepsOverAPair;
    procedure Case_ChangesTheBuffer;
    procedure Compare_AsTheUsersLanguage;
    procedure Compare_OnlyTheFirstCharacters;
  end;

implementation

{ how far into the text a function points, -1 for nil }
function Place(AText, AFound: PChar): Integer;
begin
  Result := if AFound = nil then -1 else Integer(AFound - AText);
end;

procedure TAnsiStrTests.Find_FirstAndLast;
begin
  var Text: string := 'abcABC'#$AC00'c'#$D83D#$DE00;
  var P := PChar(Text);
  Chk.AreEqual(2, Place(P, AnsiStrPos(P, 'c')));
  Chk.AreEqual(6, Place(P, AnsiStrPos(P, #$AC00)));
  Chk.AreEqual(-1, Place(P, AnsiStrPos(P, 'zz')));
  Chk.AreEqual(-1, Place(P, AnsiStrPos(P, PChar(''))), 'an empty text is nowhere');
  Chk.IsTrue(StrPos(PAnsiChar('abc'), PAnsiChar('')) = nil, 'nor in 8-bit characters');
  Chk.AreEqual(7, Place(P, AnsiStrRScan(P, 'c')));
  Chk.AreEqual(-1, Place(P, AnsiStrRScan(P, 'z')));
  Chk.AreEqual(10, Place(P, AnsiStrRScan(P, #0)));
end;

procedure TAnsiStrTests.LastChar_StepsOverAPair;
begin
  var Text: string := 'abcABC'#$AC00'c'#$D83D#$DE00;
  Chk.AreEqual(8, Place(PChar(Text), AnsiStrLastChar(PChar(Text))));
  Text := 'abc';
  Chk.AreEqual(2, Place(PChar(Text), AnsiStrLastChar(PChar(Text))));
  Text := '';
  Chk.AreEqual(0, Place(PChar(Text), AnsiStrLastChar(PChar(Text))), 'nothing before an empty text');
  Chk.IsTrue(AnsiStrLastChar(PChar(nil)) = nil, 'nil');
end;

procedure TAnsiStrTests.Case_ChangesTheBuffer;
begin
  var Buffer: array[0..15] of Char;
  StrPCopy(Buffer, 'aBc'#$00C9'xYz');
  Chk.IsTrue(AnsiStrLower(Buffer) = @Buffer[0], 'lower gives the buffer');
  Chk.AreEqual('abc'#$00E9'xyz', string(PChar(@Buffer[0])));
  Chk.IsTrue(AnsiStrUpper(Buffer) = @Buffer[0], 'upper gives the buffer');
  Chk.AreEqual('ABC'#$00C9'XYZ', string(PChar(@Buffer[0])));
end;

procedure TAnsiStrTests.Compare_AsTheUsersLanguage;
begin
  Chk.AreEqual(0, AnsiStrComp(PChar('abc'), PChar('abc')));
  Chk.IsTrue(AnsiStrComp(PChar('a'), PChar('B')) < 0);
  Chk.IsTrue(AnsiStrComp(PChar('B'), PChar('a')) > 0);
  Chk.IsTrue(AnsiStrComp(PChar('a'), PChar('A')) < 0, 'small letters first');
  Chk.IsTrue(AnsiStrComp(PChar(''), PChar('a')) < 0);
  Chk.IsTrue(AnsiStrComp(PChar('ab'), PChar('abc')) < 0);
  Chk.AreEqual(0, AnsiStrIComp(PChar('ABC'), PChar('abc')));
  Chk.IsTrue(AnsiStrIComp(PChar('b'), PChar('A')) > 0);
end;

procedure TAnsiStrTests.Compare_OnlyTheFirstCharacters;
begin
  Chk.AreEqual(0, AnsiStrLComp(PChar('abcX'), PChar('abcY'), 3));
  Chk.IsTrue(AnsiStrLComp(PChar('abcX'), PChar('abcY'), 4) < 0);
  Chk.IsTrue(AnsiStrLComp(PChar('ab'), PChar('abc'), 10) < 0, 'a text ends at its #0');
  Chk.AreEqual(0, AnsiStrLComp(PChar('a'), PChar('b'), 0));
  Chk.AreEqual(0, AnsiStrLIComp(PChar('ABCx'), PChar('abcy'), 3));
  Chk.IsTrue(AnsiStrLIComp(PChar('ABCx'), PChar('abcy'), 4) < 0);
end;

initialization
  RegisterTest(TAnsiStrTests);

end.
