/// <summary>The block HTML renderer (Vcl.HtmlText) with what System.Markdown writes: the chat and the viewers read it.</summary>
unit HtmlTextTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  System.Markdown,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Direct2D,
  Vcl.HtmlText;
{$ENDREGION}

type
  THtmlTextTests = class(TTestCase)
  strict private
    function BlocksOf(const AMarkdown: string): TArray<THtmlBlock>;
    function TextOf(const ABlock: THtmlBlock): string;
    { the words drawn into a width, joined pieces together }
    procedure Collect(const AMarkdown: string; AWidth: Integer; AWords: TList<THtmlWordHit>; ALinks: TList<THtmlLinkHit>;
      out AHeight: Integer);
  published
    procedure Lists_KeepTheirNumbersAndLevels;
    procedure List_BeginsWhereItSays;
    procedure LooseList_HasItsTextInTheItem;
    procedure Table_CellsHaveTheirAlignment;
    procedure Table_AlignedCellsStandRight;
    procedure Code_KeepsItsLinesAndSigns;
    procedure TagsInText_StayText;
    procedure LongWord_IsBrokenNotCut;
    procedure LongCodeLine_IsBrokenNotCut;
    procedure Hits_OnlyWhenAsked;
    procedure Links_HaveTheirAddress;
  end;

implementation

function Colors: THtmlDocColors;
begin
  Result.Text := clBlack;
  Result.Secondary := clGray;
  Result.Link := clBlue;
  Result.Code := clBlack;
  Result.CodeBg := clSilver;
  Result.QuoteBar := clGray;
  Result.Rule := clGray;
end;

function THtmlTextTests.BlocksOf(const AMarkdown: string): TArray<THtmlBlock>;
begin
  Result := HtmlParseDoc(MarkdownPageToHtml(AMarkdown), Colors);
end;

function THtmlTextTests.TextOf(const ABlock: THtmlBlock): string;
begin
  Result := '';
  for var Run in ABlock.Runs do
    Result := Result + Run.Text;
  Result := Result.Trim;
end;

procedure THtmlTextTests.Collect(const AMarkdown: string; AWidth: Integer; AWords: TList<THtmlWordHit>;
  ALinks: TList<THtmlLinkHit>; out AHeight: Integer);
begin
  var Blocks := BlocksOf(AMarkdown);
  var Canvas := SCMeasureBegin(96);
  try
    AHeight := THtmlRenderer.RenderDoc(Canvas, Blocks, Rect(0, 0, AWidth, 10000), 0, 'Segoe UI', 9, 'Consolas', Colors, True,
      nil, 0, 0, ALinks, AWords);
    Chk.AreEqual(0, AWords.Count, 'measuring collects nothing');
    THtmlRenderer.RenderDoc(Canvas, Blocks, Rect(0, 0, AWidth, 10000), 0, 'Segoe UI', 9, 'Consolas', Colors, False,
      nil, 0, 0, ALinks, AWords, True);
  finally
    SCMeasureEnd;
  end;
end;

procedure THtmlTextTests.Lists_KeepTheirNumbersAndLevels;
begin
  var Blocks := BlocksOf('1. one'#10'   - inner'#10'   - second'#10'2. two');
  Chk.AreEqual(4, Length(Blocks), 'four items');
  Chk.AreEqual('one', TextOf(Blocks[0]), 'the first');
  Chk.IsTrue(Blocks[0].Ordered and (Blocks[0].ListIndex = 1), '1.');
  Chk.IsTrue(not Blocks[1].Ordered and (Blocks[1].Indent > Blocks[0].Indent), 'the inner list is further in');
  Chk.IsTrue(Blocks[3].Ordered and (Blocks[3].ListIndex = 2), 'the outer list goes on with 2.');
  Chk.AreEqual(Blocks[0].Indent, Blocks[3].Indent, 'at its own level');
end;

procedure THtmlTextTests.List_BeginsWhereItSays;
begin
  var Blocks := BlocksOf('4. four'#10'5. five');
  Chk.AreEqual(4, Blocks[0].ListIndex, '4.');
  Chk.AreEqual(5, Blocks[1].ListIndex, '5.');
end;

procedure THtmlTextTests.LooseList_HasItsTextInTheItem;
begin
  var Blocks := BlocksOf('- one'#10#10'- two');
  Chk.AreEqual(2, Length(Blocks), 'no block for the paragraphs in the items');
  Chk.IsTrue(Blocks[1].Kind = hbkList, 'an item');
  Chk.AreEqual('two', TextOf(Blocks[1]), 'with its text');
end;

procedure THtmlTextTests.Table_CellsHaveTheirAlignment;
begin
  var Blocks := BlocksOf('| a | b | c |'#10'|:--|--:|:-:|'#10'| 1 | 2 | 3 |');
  Chk.AreEqual(1, Length(Blocks), 'a table');
  Chk.AreEqual(2, Length(Blocks[0].Rows), 'two rows');
  for var Row in Blocks[0].Rows do
  begin
    Chk.IsTrue(Row.Cells[0].Alignment = taLeftJustify, 'left');
    Chk.IsTrue(Row.Cells[1].Alignment = taRightJustify, 'right');
    Chk.IsTrue(Row.Cells[2].Alignment = taCenter, 'centre');
  end;
end;

procedure THtmlTextTests.Table_AlignedCellsStandRight;
begin
  var Words := autofree TList<THtmlWordHit>.Create;
  var Links := autofree TList<THtmlLinkHit>.Create;
  var Height: Integer;
  Collect('| name | amount |'#10'|:--|--:|'#10'| x | 1 |'#10'| y | 1,000,000 |', 400, Words, Links, Height);
  Chk.AreEqual('1', Words[3].Text, 'the short number');
  Chk.AreEqual('1,000,000', Words[5].Text, 'the long one');
  Chk.IsTrue(Abs(Words[3].Rect.Right - Words[5].Rect.Right) <= 1, 'end at one place');
  Chk.IsTrue(Words[3].Rect.Left > Words[5].Rect.Left, 'and begin at two');
end;

procedure THtmlTextTests.Code_KeepsItsLinesAndSigns;
begin
  var Blocks := BlocksOf('```pascal'#10'if a < b then'#10'  c := ''&'';'#10'```');
  Chk.AreEqual(1, Length(Blocks), 'one block');
  Chk.IsTrue(Blocks[0].Kind = hbkCode, 'of code');
  Chk.AreEqual('if a < b then|  c := ''&'';', string.Join('|', Blocks[0].CodeLines).TrimRight(['|']), 'as it was');
end;

procedure THtmlTextTests.TagsInText_StayText;
begin
  var Blocks := BlocksOf('a <script>alert(1)</script> b <img src="http://x/y.png"> c');
  Chk.AreEqual(1, Length(Blocks), 'a paragraph');
  Chk.IsTrue(TextOf(Blocks[0]).Contains('<script>') and TextOf(Blocks[0]).Contains('<img'), TextOf(Blocks[0]));
end;

procedure THtmlTextTests.LongWord_IsBrokenNotCut;
begin
  var Words := autofree TList<THtmlWordHit>.Create;
  var Links := autofree TList<THtmlLinkHit>.Create;
  var Height: Integer;
  var LongWord := StringOfChar('w', 200);
  Collect('a ' + LongWord, 300, Words, Links, Height);
  var Text := '';
  for var I := 0 to Words.Count - 1 do
  begin
    Chk.IsTrue(Words[I].Rect.Right <= 301, Format('inside the width (%d)', [Words[I].Rect.Right]));
    Text := Text + (if (I > 0) and not Words[I].Joined then ' ' else '') + Words[I].Text;
  end;
  Chk.AreEqual('a ' + LongWord, Text, 'whole again');
end;

procedure THtmlTextTests.LongCodeLine_IsBrokenNotCut;
begin
  var Words := autofree TList<THtmlWordHit>.Create;
  var Links := autofree TList<THtmlLinkHit>.Create;
  var Height, Short: Integer;
  var Line := '  x := ' + StringOfChar('9', 200) + ';';
  Collect('```'#10'x'#10'```', 300, Words, Links, Short);
  Words.Clear;
  Collect('```'#10 + Line + #10'```', 300, Words, Links, Height);
  Chk.IsTrue(Height > Short + 20, Format('higher than a line (%d, %d)', [Height, Short]));
  var Text := '';
  for var Word in Words do
  begin
    Chk.IsTrue(Word.Rect.Right <= 301, 'inside the width');
    Text := Text + Word.Text;
  end;
  Chk.AreEqual(Line, Text, 'whole again, its spaces too');
end;

procedure THtmlTextTests.Hits_OnlyWhenAsked;
begin
  var Words := autofree TList<THtmlWordHit>.Create;
  var Links := autofree TList<THtmlLinkHit>.Create;
  var Height: Integer;
  { Collect itself sees that measuring adds nothing }
  Collect('one two', 300, Words, Links, Height);
  Chk.AreEqual(2, Words.Count, 'the words');
  Chk.AreEqual(3, Length(Words[0].Stops), 'a stop a letter');
  Chk.AreEqual(0, Links.Count, 'no link');
end;

procedure THtmlTextTests.Links_HaveTheirAddress;
begin
  var Words := autofree TList<THtmlWordHit>.Create;
  var Links := autofree TList<THtmlLinkHit>.Create;
  var Height: Integer;
  Collect('see [the page](https://example.com/a?b=1&c=2) now', 300, Words, Links, Height);
  Chk.AreEqual(2, Links.Count, 'a place a word');
  Chk.AreEqual('https://example.com/a?b=1&c=2', Links[0].Href, 'the address');
end;

initialization
  RegisterTest(THtmlTextTests);

end.
