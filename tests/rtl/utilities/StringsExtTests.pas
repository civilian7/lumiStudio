/// <summary>System.StringsExt: edit distances, similarity, natural order, splitting, common parts.</summary>
unit StringsExtTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.StringsExt;
{$ENDREGION}

type
  TStringsExtTests = class(TTestCase)
  published
    procedure Levenshtein_Known;
    procedure Damerau_CountsTransposition;
    procedure Hamming_SameLength;
    procedure JaroWinkler_Known;
    procedure Similarity_Bounds;
    procedure NaturalCompare_NumbersByValue;
    procedure Split_KeepsEmptyParts;
    procedure Tokenize_SkipsEmptyParts;
    procedure CommonParts_AndLcs;
  end;

implementation

procedure TStringsExtTests.Levenshtein_Known;
begin
  Chk.AreEqual(3, TStringsExt.Levenshtein('kitten', 'sitting'));
  Chk.AreEqual(0, TStringsExt.Levenshtein('', ''));
  Chk.AreEqual(4, TStringsExt.Levenshtein('', 'abcd'));
  Chk.AreEqual(1, TStringsExt.Levenshtein('ABC', 'abd', True), 'case ignored: only C/d differs');
  Chk.AreEqual(1, TStringsExt.Levenshtein('한글', '한굴'), 'by characters, not bytes');
end;

procedure TStringsExtTests.Damerau_CountsTransposition;
begin
  Chk.AreEqual(2, TStringsExt.Levenshtein('ca', 'ac'));
  Chk.AreEqual(1, TStringsExt.DamerauLevenshtein('ca', 'ac'), 'a swap of neighbours is one edit');
end;

procedure TStringsExtTests.Hamming_SameLength;
begin
  Chk.AreEqual(3, TStringsExt.Hamming('karolin', 'kathrin'));
end;

procedure TStringsExtTests.JaroWinkler_Known;
begin
  Chk.AreEqual(0.9444, TStringsExt.Jaro('MARTHA', 'MARHTA'), 0.0001);
  Chk.AreEqual(0.9611, TStringsExt.JaroWinkler('MARTHA', 'MARHTA'), 0.0001);
  Chk.AreEqual(1.0, TStringsExt.JaroWinkler('same', 'same'), 0);
end;

procedure TStringsExtTests.Similarity_Bounds;
begin
  Chk.AreEqual(1.0, TStringsExt.Similarity('abc', 'abc'), 0);
  Chk.AreEqual(0.0, TStringsExt.Similarity('abc', 'xyz'), 0);
  var Half := TStringsExt.Similarity('abcd', 'abxy');
  Chk.IsTrue((Half > 0) and (Half < 1), 'between: ' + FloatToStr(Half));
end;

procedure TStringsExtTests.NaturalCompare_NumbersByValue;
begin
  Chk.IsTrue(TStringsExt.NaturalCompare('file2', 'file10') < 0, '2 before 10');
  Chk.IsTrue(TStringsExt.NaturalCompare('file10', 'file2') > 0);
  Chk.AreEqual(0, TStringsExt.NaturalCompare('File1', 'file1', True));
  Chk.IsTrue(TStringsExt.NaturalCompare('a', 'b') < 0);
end;

procedure TStringsExtTests.Split_KeepsEmptyParts;
begin
  var Parts := TStringsExt.Split('a,,b', ',');
  Chk.AreEqual(3, Integer(Length(Parts)));
  Chk.AreEqual('', Parts[1]);
  Chk.AreEqual('b', Parts[2]);
end;

procedure TStringsExtTests.Tokenize_SkipsEmptyParts;
begin
  var Parts := TStringsExt.Tokenize('  a  b,c ', [' ', ',']);
  Chk.AreEqual(3, Integer(Length(Parts)));
  Chk.AreEqual('a', Parts[0]);
  Chk.AreEqual('c', Parts[2]);
end;

procedure TStringsExtTests.CommonParts_AndLcs;
begin
  Chk.AreEqual(5, TStringsExt.CommonPrefixLen('interview', 'internet'), 'inter');
  Chk.AreEqual(3, TStringsExt.CommonSuffixLen('running', 'jumping'), 'ing');
  Chk.AreEqual(4, TStringsExt.LcsLength('ABCBDAB', 'BDCABA'));
end;

initialization
  RegisterTest(TStringsExtTests);

end.
