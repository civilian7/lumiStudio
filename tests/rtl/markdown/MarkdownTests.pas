/// <summary>System.Markdown: the viewer's small set, and a page for a browser.</summary>
unit MarkdownTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.Markdown;
{$ENDREGION}

type
  TMarkdownTests = class(TTestCase)
  published
    procedure SmallSet_AsItWas;
    procedure Page_Escapes;
    procedure Page_Emphasis;
    procedure Page_CodeSpans;
    procedure Page_HeadingIds;
    procedure Page_PageLinks;
    procedure Page_UnsafeLinks;
    procedure Page_TableCells;
    procedure Page_NestedLists;
    procedure Page_ListWithBlocks;
    procedure Page_Paragraphs;
    procedure Page_CodeBlocks;
    procedure Page_Quote;
    procedure Page_NoTagFromTheText;
    procedure Page_DeepNesting;
    procedure PlainText;
  end;

implementation

{$embedstr SmallSource 'cases\plain.md'}
{$embedstr SmallExpected 'cases\plain.html'}

{ $embedstr's constant has a character for each byte }
function Utf8Of(const ABytes: string): string;
begin
  var Bytes: TBytes := nil;
  SetLength(Bytes, Length(ABytes));
  for var I := 1 to Length(ABytes) do
    Bytes[I - 1] := Byte(Ord(ABytes[I]));
  Result := TEncoding.UTF8.GetString(Bytes).Replace(#13#10, #10);
end;

{ the page of ALines, its line ends as / }
function PageOf(const ALines: array of string; AOptions: TMarkdownOptions = []): string;
begin
  var Text := '';
  for var Line in ALines do
    Text := Text + Line + #10;
  Result := MarkdownPageToHtml(Text, AOptions).Replace(#10, '/').TrimRight(['/']);
end;

procedure TMarkdownTests.SmallSet_AsItWas;
begin
  { the expected text was written by Vcl.HtmlText before the conversion moved here }
  Chk.AreEqual(Utf8Of(SmallExpected), MarkdownToHtml(Utf8Of(SmallSource)), 'cases\plain.md');
  Chk.AreEqual('', MarkdownToHtml(''), 'nothing');
end;

procedure TMarkdownTests.Page_Escapes;
begin
  Chk.AreEqual('<p>*a* _b_ [c](d) &lt;e&gt; `f` | \</p>', PageOf(['\*a\* \_b\_ \[c\](d) \<e> \`f\` \| \\']), 'escaped marks');
  Chk.AreEqual('<p>C:\Temp &amp; "q"</p>'.Replace('"', '&quot;'), PageOf(['C:\Temp & "q"']), 'a backslash before a letter stays');
end;

procedure TMarkdownTests.Page_Emphasis;
begin
  Chk.AreEqual('<p><strong>굵게</strong>는 <em>기울임</em>이 <strong><em>둘 다</em></strong></p>', PageOf(['**굵게**는 *기울임*이 ***둘 다***']), 'marks beside Korean');
  Chk.AreEqual('<p>snake_case_name <em>밑줄</em> <strong>둘</strong> 2 * 3 * 4 **짝 없음</p>',
    PageOf(['snake_case_name _밑줄_ __둘__ 2 * 3 * 4 **짝 없음']), 'no emphasis in a word, around a sign, without its end');
  Chk.AreEqual('<p><em>가 <strong>나</strong></em></p>', PageOf(['*가 **나***']), 'one in the other');
end;

procedure TMarkdownTests.Page_CodeSpans;
begin
  Chk.AreEqual('<p><code>**a** [b](c) \|</code> <code>a ` b</code> `열린</p>', PageOf(['`**a** [b](c) \|` `` a ` b `` `열린']), 'code as it is');
end;

procedure TMarkdownTests.Page_HeadingIds;
begin
  Chk.AreEqual('<h1 id="주문-관리-a_b">주문 관리: a_b!</h1>/<h2 id="save-button"><code>Save</code> Button</h2>/<h2 id="save-button-1">Save button</h2>',
    PageOf(['# 주문 관리: a_b!', '## `Save` Button ##', '## Save button'], [moHeadingIds]), 'as GitHub');
  Chk.AreEqual('<h3>C#</h3>', PageOf(['### C#']), 'no ids unless asked');
end;

procedure TMarkdownTests.Page_PageLinks;
begin
  Chk.AreEqual('<p><a href="10-시작.html#처음">가</a> <a href="#here">나</a> <a href="https://a.b/c.md">다</a> <img src="../images/x.png" alt="그림" title="제목"></p>',
    PageOf(['[가](10-시작.md#처음) [나](#here) [다](https://a.b/c.md) ![그림](../images/x.png "제목")'], [moPageLinks]), 'pages');
  Chk.AreEqual('<p><a href="a.md">a</a> <a href="b(1).txt">b</a> <a href="c%20d.txt">[c]</a></p>', PageOf(['[a](a.md) [b](b(1).txt) [[c]](<c d.txt>)']), 'targets');
end;

procedure TMarkdownTests.Page_UnsafeLinks;
begin
  Chk.AreEqual('<p>a b <a href="mailto:x@y.z">c</a></p>', PageOf(['[a](javascript:alert(1)) [b](JavaScript:x) [c](mailto:x@y.z)']), 'a script is no target');
end;

procedure TMarkdownTests.Page_TableCells;
begin
  Chk.AreEqual('<table>/<tr><th>이름</th><th style="text-align:right">값</th></tr>/<tr><td>a|b</td><td style="text-align:right"><code>c|d</code></td></tr>/' +
    '<tr><td>\</td><td style="text-align:right"></td></tr>/</table>/<p>뒤</p>',
    PageOf(['| 이름 | 값 |', '|---|--:|', '| a\|b | `c\|d` |', '| \\ |', '뒤']), 'a bar in a cell, alignment, a cell left out');
end;

procedure TMarkdownTests.Page_NestedLists;
begin
  Chk.AreEqual('<ul>/<li>가/<ul>/<li>나/<ul>/<li>다</li>/</ul>/</li>/<li>라</li>/</ul>/</li>/<li>마</li>/</ul>',
    PageOf(['- 가', '  - 나', '    - 다', '  - 라', '- 마']), 'three levels');
  Chk.AreEqual('<ol>/<li>가/<ul>/<li>나</li>/</ul>/</li>/<li>다</li>/</ol>', PageOf(['1. 가', '  - 나', '2. 다']), 'two spaces below a number');
  Chk.AreEqual('<ol start="3">/<li>가 이어진 줄</li>/</ol>/<ul>/<li>나</li>/</ul>', PageOf(['3. 가', '이어진 줄', '- 나']), 'a number to start from, another list');
end;

procedure TMarkdownTests.Page_ListWithBlocks;
begin
  Chk.AreEqual('<ol>/<li><p>가</p>/<p>더</p>/</li>/<li><p>나</p>/</li>/</ol>/<p>끝</p>', PageOf(['1. 가', '', '   더', '', '2. 나', '', '끝']), 'paragraphs');
  Chk.AreEqual('<ul>/<li>가<pre><code>x//  - y/</code></pre>/</li>/<li>나</li>/</ul>', PageOf(['- 가', '  ```', '  x', '', '    - y', '  ```', '- 나']), 'code');
end;

procedure TMarkdownTests.Page_Paragraphs;
begin
  Chk.AreEqual('<p>한 줄 두 줄<br>/세 줄<br>/네 줄</p>/<hr>/<p>2026년</p>', PageOf(['한 줄', '두 줄  ', '세 줄\', '네 줄', '', '---', '2026년']), 'line ends');
  Chk.AreEqual('<p>작년은 2025. 올해</p>', PageOf(['작년은', '2025. 올해']), 'a number at the start of a line');
end;

procedure TMarkdownTests.Page_CodeBlocks;
begin
  Chk.AreEqual('<pre><code>```/a &lt; b/# c/</code></pre>/<pre><code>d/  e/</code></pre>', PageOf(['````', '```', 'a < b', '# c', '````', '', '    d', '      e', '']), 'a longer fence, an indent');
  Chk.AreEqual('<pre><code>a/</code></pre>', PageOf(['~~~pascal', 'a', '~~~']), 'the other fence');
end;

procedure TMarkdownTests.Page_Quote;
begin
  Chk.AreEqual('<blockquote>/<p>가 나</p>/<ul>/<li>다</li>/</ul>/</blockquote>', PageOf(['> 가', '> 나', '>', '> - 다']), 'blocks in it');
end;

procedure TMarkdownTests.Page_NoTagFromTheText;
begin
  Chk.AreEqual('<p>&lt;script&gt;x&lt;/script&gt; <a href="a&quot;onclick=&quot;b">&lt;b&gt;</a></p>', PageOf(['<script>x</script> [<b>](a"onclick="b)']), 'escaped');
end;

{ Each level of quote, list and link is a call: a line of a few thousand ">" ended the program (stack). Past the limit
  the text is written as it is, and nothing of it is lost. }
procedure TMarkdownTests.Page_DeepNesting;
begin
  var Quotes := StringOfChar('>', 20000).Replace('>', '> ') + 'deep';
  Chk.IsTrue(MarkdownPageToHtml(Quotes).Contains('deep'), 'quotes in quotes');
  var Items := StringOfChar('-', 20000).Replace('-', '- ') + 'deep';
  Chk.IsTrue(MarkdownPageToHtml(Items).Contains('deep'), 'lists in lists');
  var Links := StringOfChar('[', 5000) + 'deep' + StringOfChar(']', 5000).Replace(']', '](a)');
  Chk.IsTrue(MarkdownPageToHtml(Links).Contains('deep'), 'links in links');
end;

procedure TMarkdownTests.PlainText;
begin
  Chk.AreEqual('저장 < 버튼 & [x]', MarkdownToPlainText(' **저장** < [버튼](a.md) & \[x\] '), 'no marks');
end;

initialization
  RegisterTest(TMarkdownTests);

end.
