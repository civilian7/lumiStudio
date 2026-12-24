unit System.Markdown;

{ Markdown as HTML, two readings of it:

  MarkdownToHtml      the small set the text viewer draws (Vcl.HtmlText, THtmlViewer): one line of HTML, flat lists,
                      nothing escaped with a backslash.
  MarkdownPageToHtml  a page for a browser: nested lists and lists with paragraphs or code in them, backslash escapes,
                      code spans as they are, a \| in a table's cell, column alignment, indented code, ~~~ fences.
                      A tag written in the text is text: what comes out holds only the tags made here. Not read:
                      underlined headings, [text][label] links.

  No class of a screen and no call of the system: a command line tool uses it too. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Character;
{$ENDREGION}

type
  TMarkdownOption = (
    { an id for each heading, as GitHub names them: small letters, digits, _ and -, a space as -; the second of a name
      gets -1 }
    moHeadingIds,
    { a link to another page, page.md#part, as page.html#part }
    moPageLinks
  );
  TMarkdownOptions = set of TMarkdownOption;

function MarkdownToHtml(const AMarkdown: string): string;

function MarkdownPageToHtml(const AMarkdown: string; AOptions: TMarkdownOptions = []): string;

{ a line of Markdown (a heading's) as the text a reader sees }
function MarkdownToPlainText(const ALine: string): string;

{ AText's own characters in an HTML text or a quoted attribute }
function HtmlEscape(const AText: string): string;

implementation

{$REGION 'the small set'}

function MdEscape(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;', [rfReplaceAll])
    .Replace('<', '&lt;', [rfReplaceAll])
    .Replace('>', '&gt;', [rfReplaceAll]);
end;

{ 인라인 마크다운(**굵게** *기울임* `코드` [텍스트](URL))을 HTML 로 변환.
  먼저 &<> 이스케이프 → 코드 → 링크 → 굵게 → 기울임 순. }
function MdInline(const ARaw: string): string;

  function PairWrap(const ASrc, AMark, ATagOpen, ATagClose: string): string;
  var
    LP, LStart: Integer;
    LSB: TStringBuilder;
  begin
    LSB := TStringBuilder.Create;
    try
      LP := 1;
      while True do
      begin
        LStart := ASrc.IndexOf(AMark, LP - 1) + 1;
        if LStart = 0 then
        begin
          Break;
        end;
        var LEnd := ASrc.IndexOf(AMark, LStart - 1 + Length(AMark)) + 1;
        if LEnd = 0 then
        begin
          Break;
        end;
        LSB.Append(Copy(ASrc, LP, LStart - LP));
        LSB.Append(ATagOpen);
        LSB.Append(Copy(ASrc, LStart + Length(AMark), LEnd - LStart - Length(AMark)));
        LSB.Append(ATagClose);
        LP := LEnd + Length(AMark);
      end;
      LSB.Append(Copy(ASrc, LP, MaxInt));
      Result := LSB.ToString;
    finally
      LSB.Free;
    end;
  end;

  function ParseLinks(const ASrc: string): string;
  var
    LP, LB: Integer;
    LSB: TStringBuilder;
  begin
    LSB := TStringBuilder.Create;
    try
      LP := 1;
      while LP <= Length(ASrc) do
      begin
        LB := ASrc.IndexOf('[', LP - 1) + 1;
        if LB = 0 then
        begin
          LSB.Append(Copy(ASrc, LP, MaxInt));
          Break;
        end;
        var LBE := ASrc.IndexOf(']', LB) + 1;
        var LPO := LBE + 1;
        if (LBE > 0) and (LPO <= Length(ASrc)) and (ASrc[LPO] = '(') then
        begin
          var LPE := ASrc.IndexOf(')', LPO) + 1;
          if LPE > 0 then
          begin
            LSB.Append(Copy(ASrc, LP, LB - LP));
            var LTxt := Copy(ASrc, LB + 1, LBE - LB - 1);
            var LUrl := Copy(ASrc, LPO + 1, LPE - LPO - 1);
            LSB.Append('<a href="');
            LSB.Append(LUrl);
            LSB.Append('">');
            LSB.Append(LTxt);
            LSB.Append('</a>');
            LP := LPE + 1;
            Continue;
          end;
        end;
        LSB.Append(Copy(ASrc, LP, LB - LP + 1));
        LP := LB + 1;
      end;
      Result := LSB.ToString;
    finally
      LSB.Free;
    end;
  end;

  { ![alt](src) → <img src="src" alt="alt"> }
  function ParseImages(const ASrc: string): string;
  var
    LP, LB: Integer;
    LSB: TStringBuilder;
  begin
    LSB := TStringBuilder.Create;
    try
      LP := 1;
      while LP <= Length(ASrc) do
      begin
        LB := ASrc.IndexOf('![', LP - 1) + 1;
        if LB = 0 then
        begin
          LSB.Append(Copy(ASrc, LP, MaxInt));
          Break;
        end;
        var LBE := ASrc.IndexOf(']', LB + 1) + 1;
        var LPO := LBE + 1;
        if (LBE > 0) and (LPO <= Length(ASrc)) and (ASrc[LPO] = '(') then
        begin
          var LPE := ASrc.IndexOf(')', LPO) + 1;
          if LPE > 0 then
          begin
            LSB.Append(Copy(ASrc, LP, LB - LP));
            var LAlt := Copy(ASrc, LB + 2, LBE - LB - 2);
            var LUrl := Copy(ASrc, LPO + 1, LPE - LPO - 1);
            LSB.Append('<img src="');
            LSB.Append(LUrl);
            LSB.Append('" alt="');
            LSB.Append(LAlt);
            LSB.Append('">');
            LP := LPE + 1;
            Continue;
          end;
        end;
        LSB.Append(Copy(ASrc, LP, LB - LP + 2));
        LP := LB + 2;
      end;
      Result := LSB.ToString;
    finally
      LSB.Free;
    end;
  end;

begin
  Result := MdEscape(ARaw);
  Result := PairWrap(Result, '`', '<code>', '</code>');
  Result := ParseImages(Result);
  Result := ParseLinks(Result);
  Result := PairWrap(Result, '**', '<b>', '</b>');
  Result := PairWrap(Result, '*', '<i>', '</i>');
end;

function MarkdownToHtml(const AMarkdown: string): string;
var
  LLines: TArray<string>;
  LSB: TStringBuilder;
  I: Integer;
  LInCode, LInList, LInTable: Boolean;
  LListOrdered: Boolean;
  LParaBuf: string;

  procedure FlushPara;
  begin
    if LParaBuf <> '' then
    begin
      LSB.Append('<p>').Append(MdInline(LParaBuf.Trim)).Append('</p>');
      LParaBuf := '';
    end;
  end;

  { 표 구분선인가? (| - : 공백 으로만 구성 + '-' 포함) }
  function IsTableSep(const ALine: string): Boolean;
  begin
    var LS := ALine.Trim;
    if (LS = '') or (not LS.Contains('-')) or (not LS.Contains('|')) then
      Exit(False);
    Result := True;
    for var Ch in LS do
      if not CharInSet(Ch, ['|', '-', ':', ' ']) then
        Exit(False);
  end;

  procedure EmitTableRow(const ALine: string; AHeader: Boolean);
  begin
    var LS := ALine.Trim;
    if LS.StartsWith('|') then
    begin
      LS := LS.Substring(1);
    end;

    if LS.EndsWith('|') then
    begin
      LS := LS.Substring(0, LS.Length - 1);
    end;

    LSB.Append('<tr>');
    for var LCell in LS.Split(['|']) do
      if AHeader then
        LSB.Append('<th>').Append(MdInline(LCell.Trim)).Append('</th>')
      else
        LSB.Append('<td>').Append(MdInline(LCell.Trim)).Append('</td>');
    LSB.Append('</tr>');
  end;

  procedure CloseList;
  begin
    if LInList then
    begin
      if LListOrdered then
      begin
        LSB.Append('</ol>');
      end
      else
      begin
        LSB.Append('</ul>');
      end;

      LInList := False;
    end;
  end;

begin
  LSB := TStringBuilder.Create;
  try
    LLines := AMarkdown.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
    LInCode := False;
    LInList := False;
    LInTable := False;
    LListOrdered := False;
    LParaBuf := '';

    for I := 0 to High(LLines) do
    begin
      var LLine := LLines[I];
      var LTrim := LLine.Trim;

      { 표 진행 중 }
      if LInTable then
      begin
        if IsTableSep(LTrim) then
          Continue;   { 구분선 스킵 }
        if (LTrim <> '') and LTrim.Contains('|') then
        begin
          EmitTableRow(LTrim, False);
          Continue;
        end;
        LSB.Append('</table>');
        LInTable := False;
        { 현재 줄은 아래 일반 처리로 진행 }
      end;

      { 표 시작 — 헤더행 + 다음 줄이 구분선 }
      if (not LInCode) and (LTrim <> '') and LTrim.Contains('|') and
         (I < High(LLines)) and IsTableSep(LLines[I + 1].Trim) then
      begin
        FlushPara; CloseList;
        LSB.Append('<table>');
        EmitTableRow(LTrim, True);
        LInTable := True;
        Continue;
      end;

      { 코드펜스 ``` }
      if LTrim.StartsWith('```') then
      begin
        if LInCode then
        begin
          LSB.Append('</pre>');
          LInCode := False;
        end
        else
        begin
          FlushPara; CloseList;
          LSB.Append('<pre>');
          LInCode := True;
        end;
        Continue;
      end;
      if LInCode then
      begin
        LSB.Append(MdEscape(LLine)).Append(#10);
        Continue;
      end;

      { 빈 줄 → 문단 구분 }
      if LTrim = '' then
      begin
        FlushPara; CloseList;
        Continue;
      end;

      { hr }
      if (LTrim = '---') or (LTrim = '***') or (LTrim = '___') then
      begin
        FlushPara; CloseList;
        LSB.Append('<hr>');
        Continue;
      end;

      { 제목 # }
      if LTrim.StartsWith('#') then
      begin
        var LH := 0;
        while (LH < LTrim.Length) and (LTrim.Chars[LH] = '#') do
        begin
          Inc(LH);
        end;

        if (LH >= 1) and (LH <= 6) and (LH < LTrim.Length) and (LTrim.Chars[LH] = ' ') then
        begin
          FlushPara; CloseList;
          var LTxt := LTrim.Substring(LH).Trim;
          LSB.Append(Format('<h%d>%s</h%d>', [LH, MdInline(LTxt), LH]));
          Continue;
        end;
      end;

      { 인용 > }
      if LTrim.StartsWith('>') then
      begin
        FlushPara; CloseList;
        LSB.Append('<blockquote>').Append(MdInline(LTrim.Substring(1).Trim))
          .Append('</blockquote>');
        Continue;
      end;

      { 목록 - * + 또는 1. }
      var LIsUl := LTrim.StartsWith('- ') or LTrim.StartsWith('* ') or LTrim.StartsWith('+ ');
      var LDot := LTrim.IndexOf('. ');
      var LIsOl := (LDot > 0) and (LDot <= 3) and
        (StrToIntDef(LTrim.Substring(0, LDot), -1) >= 0);
      if LIsUl or LIsOl then
      begin
        FlushPara;
        var LWantOrdered := LIsOl;
        if LInList and (LListOrdered <> LWantOrdered) then
          CloseList;
        if not LInList then
        begin
          if LWantOrdered then
          begin
            LSB.Append('<ol>');
          end
          else
          begin
            LSB.Append('<ul>');
          end;

          LInList := True;
          LListOrdered := LWantOrdered;
        end;
        var LItem: string;
        if LIsOl then
          LItem := LTrim.Substring(LDot + 2).Trim
        else
          LItem := LTrim.Substring(2).Trim;
        LSB.Append('<li>').Append(MdInline(LItem)).Append('</li>');
        Continue;
      end;

      { 일반 텍스트 — 문단 누적(연속 줄 합침) }
      CloseList;
      if LParaBuf <> '' then
      begin
        LParaBuf := LParaBuf + ' ';
      end;

      LParaBuf := LParaBuf + LTrim;
    end;

    if LInCode then
    begin
      LSB.Append('</pre>');
    end;

    if LInTable then
    begin
      LSB.Append('</table>');
    end;

    FlushPara; CloseList;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{$ENDREGION}

{$REGION 'a page'}

type
  TPageReader = class
  strict private
    FOptions: TMarkdownOptions;
    FOut: TStringBuilder;
    FIds: TStringList;
    { how deep the blocks (quotes, lists) and the spans (links, emphasis) are nested now: past MaxNesting the text
      is written as it is. Each level is a call: a line of a few thousand ">" ended the program (stack). }
    FBlockDepth: Integer;
    FSpanDepth: Integer;
    function SpansOf(const AText: string): string;
    procedure ReadTable(const ALines: TArray<string>; var AIndex: Integer);
    procedure ReadList(const ALines: TArray<string>; var AIndex: Integer);
    procedure ReadFence(const ALines: TArray<string>; var AIndex: Integer);
    procedure AddCode(const ACode: TArray<string>);
    procedure AddHeading(ALevel: Integer; const AText: string);
    function PageTarget(const ATarget: string): string;
  public
    constructor Create(AOptions: TMarkdownOptions);
    destructor Destroy; override;
    { ALines' blocks; AIsTight: a paragraph without its tag (an item of a list with no blank lines) }
    procedure ReadBlocks(const ALines: TArray<string>; AIsTight: Boolean);
    function SpansToHtml(const AText: string): string;
    function Html: string;
  end;

  { the marker a list's item starts with }
  TListMarker = record
    { its place in the line, and the place of the text after it }
    Indent, TextIndent: Integer;
    { -, *, + or the character after the number }
    Sign: Char;
    IsOrdered: Boolean;
    Number: Integer;
  end;

const
  Punctuation = ['!'..'/', ':'..'@', '['..'`', '{'..'~'];
  { a line's own end in a paragraph: two spaces or a backslash at its end }
  BreakMark = #10;
  { quotes in quotes, lists in lists, links in links: deeper than this is text }
  MaxNesting = 64;

function HtmlEscape(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;');
end;

{ the text of HTML made here: every < in it starts a tag }
function TextOfHtml(const AHtml: string): string;
begin
  Result := '';
  var IsInTag := False;
  for var Character in AHtml do
    if Character = '<' then
      IsInTag := True
    else if Character = '>' then
      IsInTag := False
    else if not IsInTag then
      Result := Result + Character;
  Result := Result.Replace('&lt;', '<').Replace('&gt;', '>').Replace('&quot;', '"').Replace('&amp;', '&');
end;

function IndentOf(const ALine: string): Integer;
begin
  Result := 0;
  while (Result < Length(ALine)) and (ALine[Result + 1] = ' ') do
    Inc(Result);
end;

function Dedented(const ALine: string; ACount: Integer): string;
begin
  var Indent := IndentOf(ALine);
  Result := Copy(ALine, (if Indent < ACount then Indent else ACount) + 1, MaxInt);
end;

function RunLength(const AText: string; AAt: Integer): Integer;
begin
  Result := 0;
  while (AAt + Result <= Length(AText)) and (AText[AAt + Result] = AText[AAt]) do
    Inc(Result);
end;

{ ``` or ~~~ and longer: its length, 0 none }
function FenceLength(const ALine: string): Integer;
begin
  Result := 0;
  var Text := Trim(ALine);
  if not Text.StartsWith('```') and not Text.StartsWith('~~~') then
    Exit;
  Result := RunLength(Text, 1);
  { ```code``` in a line is a code span }
  if (Text[1] = '`') and (Pos('`', Copy(Text, Result + 1, MaxInt)) > 0) then
    Result := 0;
end;

function HeadingLevelOf(const ALine: string): Integer;
begin
  Result := 0;
  var Text := Trim(ALine);
  if not Text.StartsWith('#') then
    Exit;
  var Level := RunLength(Text, 1);
  if (Level <= 6) and ((Level = Length(Text)) or (Text[Level + 1] = ' ')) then
    Result := Level;
end;

function IsRule(const ALine: string): Boolean;
begin
  var Text := ALine.Replace(' ', '');
  Result := (Length(Text) >= 3) and CharInSet(Text[1], ['-', '*', '_']) and (RunLength(Text, 1) = Length(Text));
end;

function IsTableRule(const ALine: string): Boolean;
begin
  Result := (Pos('-', ALine) > 0) and (Pos('|', ALine) > 0);
  if Result then
    for var Character in ALine do
      if not CharInSet(Character, ['|', '-', ':', ' ']) then
        Exit(False);
end;

function ReadMarker(const ALine: string; out AMarker: TListMarker): Boolean;
begin
  Result := False;
  AMarker := Default(TListMarker);
  if IsRule(ALine) then
    Exit;
  AMarker.Indent := IndentOf(ALine);
  var At := AMarker.Indent + 1;
  if At > Length(ALine) then
    Exit;
  if CharInSet(ALine[At], ['-', '*', '+']) then
    AMarker.Sign := ALine[At]
  else
  begin
    var Digits := 0;
    while (At <= Length(ALine)) and CharInSet(ALine[At], ['0'..'9']) and (Digits < 9) do
    begin
      AMarker.Number := AMarker.Number * 10 + Ord(ALine[At]) - Ord('0');
      Inc(At);
      Inc(Digits);
    end;
    if (Digits = 0) or (At > Length(ALine)) or not CharInSet(ALine[At], ['.', ')']) then
      Exit;
    AMarker.Sign := ALine[At];
    AMarker.IsOrdered := True;
  end;
  { its text, or nothing at all: an empty item }
  if (At < Length(ALine)) and (ALine[At + 1] <> ' ') then
    Exit;
  var Spaces := IndentOf(Copy(ALine, At + 1, MaxInt));
  { five and more: one, and the text is indented code }
  if (Spaces = 0) or (Spaces > 4) or (Trim(Copy(ALine, At + 1, MaxInt)) = '') then
    Spaces := 1;
  AMarker.TextIndent := At + Spaces;
  Result := True;
end;

{ does ALine end the paragraph before it }
function StartsBlock(const ALine: string): Boolean;
begin
  var Marker: TListMarker;
  Result := (FenceLength(ALine) > 0) or (HeadingLevelOf(ALine) > 0) or IsRule(ALine) or TrimLeft(ALine).StartsWith('>') or
    { a number that starts a line of a paragraph is no list: "... in\n2027. That" }
    (ReadMarker(ALine, Marker) and (not Marker.IsOrdered or (Marker.Number = 1)));
end;

{ a table's line at its bars; a \| is a character of the cell }
function CellsOf(const ALine: string): TArray<string>;
begin
  Result := nil;
  var Text := Trim(ALine);
  var At := if Text.StartsWith('|') then 2 else 1;
  var Cell := '';
  var EndsWithBar := False;
  while At <= Length(Text) do
  begin
    EndsWithBar := False;
    if (Text[At] = '\') and (At < Length(Text)) then
    begin
      Cell := Cell + (if Text[At + 1] = '|' then '|' else Copy(Text, At, 2));
      Inc(At, 2);
      Continue;
    end;
    if Text[At] = '|' then
    begin
      Result := Result + [Trim(Cell)];
      Cell := '';
      EndsWithBar := True;
    end
    else
      Cell := Cell + Text[At];
    Inc(At);
  end;
  if not EndsWithBar then
    Result := Result + [Trim(Cell)];
end;

constructor TPageReader.Create(AOptions: TMarkdownOptions);
begin
  inherited Create;
  FOptions := AOptions;
  FOut := TStringBuilder.Create;
  FIds := TStringList.Create;
end;

destructor TPageReader.Destroy;
begin
  FIds.Free;
  FOut.Free;
  inherited Destroy;
end;

function TPageReader.Html: string;
begin
  Result := FOut.ToString;
end;

function TPageReader.PageTarget(const ATarget: string): string;
begin
  Result := ATarget;
  if not (moPageLinks in FOptions) or (Pos(':', ATarget) > 0) then
    Exit;
  var Hash := Pos('#', ATarget);
  var Path := if Hash > 0 then Copy(ATarget, 1, Hash - 1) else ATarget;
  if SameText(Copy(Path, Length(Path) - 2, 3), '.md') then
    Result := Copy(Path, 1, Length(Path) - 3) + '.html' + (if Hash > 0 then Copy(ATarget, Hash, MaxInt) else '');
end;

{ a target that runs something when it is opened }
function IsUnsafeTarget(const ATarget: string): Boolean;
begin
  var Colon := Pos(':', ATarget);
  var Scheme := '';
  for var I := 1 to Colon - 1 do
    if ATarget[I] > ' ' then
      Scheme := Scheme + LowerCase(ATarget[I]);
  Result := (Scheme = 'javascript') or (Scheme = 'vbscript') or (Scheme = 'data');
end;

{ the place after what starts at AAt and is not looked into: an escaped character, a code span (its backticks alone when
  nothing closes them), any other character }
function AfterUnit(const AText: string; AAt: Integer): Integer;
begin
  if (AText[AAt] = '\') and (AAt < Length(AText)) then
    Exit(AAt + 2);
  if AText[AAt] <> '`' then
    Exit(AAt + 1);
  var Ticks := RunLength(AText, AAt);
  Result := AAt + Ticks;
  var At := Result;
  while At <= Length(AText) do
    if AText[At] <> '`' then
      Inc(At)
    else
    begin
      var Closing := RunLength(AText, At);
      Inc(At, Closing);
      if Closing = Ticks then
        Exit(At);
    end;
end;

{ [text](target "title") at AAt }
function ReadLink(const AText: string; AAt: Integer; out AInner, ATarget, ATitle: string; out AAfter: Integer): Boolean;
begin
  Result := False;
  AInner := '';
  ATarget := '';
  ATitle := '';
  var Depth := 0;
  var At := AAt;
  while At <= Length(AText) do
  begin
    if AText[At] = '[' then
      Inc(Depth)
    else if AText[At] = ']' then
      Dec(Depth);
    if Depth = 0 then
      Break;
    At := AfterUnit(AText, At);
  end;
  if (At >= Length(AText)) or (AText[At + 1] <> '(') then
    Exit;
  AInner := Copy(AText, AAt + 1, At - AAt - 1);
  Inc(At, 2);

  while (At <= Length(AText)) and (AText[At] = ' ') do
    Inc(At);
  if (At <= Length(AText)) and (AText[At] = '<') then
  begin
    var Closing := AText.IndexOf('>', At) + 1;
    if Closing = 0 then
      Exit;
    ATarget := Copy(AText, At + 1, Closing - At - 1).Replace(' ', '%20');
    At := Closing + 1;
  end
  else
  begin
    Depth := 0;
    while (At <= Length(AText)) and (AText[At] <> ' ') do
    begin
      if (AText[At] = '\') and (At < Length(AText)) and CharInSet(AText[At + 1], Punctuation) then
        Inc(At)
      else if AText[At] = '(' then
        Inc(Depth)
      else if AText[At] = ')' then
      begin
        if Depth = 0 then
          Break;
        Dec(Depth);
      end;
      ATarget := ATarget + AText[At];
      Inc(At);
    end;
  end;

  while (At <= Length(AText)) and (AText[At] = ' ') do
    Inc(At);
  if (At <= Length(AText)) and CharInSet(AText[At], ['"', '''']) then
  begin
    var Closing := AText.IndexOf(AText[At], At) + 1;
    if Closing = 0 then
      Exit;
    ATitle := Copy(AText, At + 1, Closing - At - 1);
    At := Closing + 1;
    while (At <= Length(AText)) and (AText[At] = ' ') do
      Inc(At);
  end;
  Result := (At <= Length(AText)) and (AText[At] = ')');
  AAfter := At + 1;
end;

{ the end of the emphasis whose ACount marks are at AAt: the place of the closing ones, 0 none }
function ClosingMarks(const AText: string; AAt, ACount: Integer): Integer;

  function IsWordAt(APlace: Integer): Boolean;
  begin
    Result := (APlace >= 1) and (APlace <= Length(AText)) and AText[APlace].IsLetterOrDigit;
  end;

begin
  Result := 0;
  var Mark := AText[AAt];
  var At := AAt + ACount;
  if (At > Length(AText)) or (AText[At] <= ' ') or ((Mark = '_') and IsWordAt(AAt - 1)) then
    Exit;
  while At <= Length(AText) do
  begin
    if AText[At] <> Mark then
    begin
      At := AfterUnit(AText, At);
      Continue;
    end;
    var Count := RunLength(AText, At);
    { ** inside *...* is an emphasis of its own }
    var IsClosing := (if ACount = 2 then Count >= 2 else (Count = 1) or (Count = 3)) and (AText[At - 1] > ' ') and
      (At > AAt + ACount) and not ((Mark = '_') and IsWordAt(At + Count));
    if IsClosing then
      Exit(At + Count - ACount);
    Inc(At, Count);
  end;
end;

function TPageReader.SpansToHtml(const AText: string): string;
begin
  if FSpanDepth >= MaxNesting then
    Exit(HtmlEscape(AText.Replace(BreakMark, ' ')));
  Inc(FSpanDepth);
  try
    Result := SpansOf(AText);
  finally
    Dec(FSpanDepth);
  end;
end;

function TPageReader.SpansOf(const AText: string): string;
begin
  Result := '';
  var At := 1;
  while At <= Length(AText) do
  begin
    var Character := AText[At];
    if Character = BreakMark then
      Result := Result + '<br>'#10
    else if (Character = '\') and (At < Length(AText)) and CharInSet(AText[At + 1], Punctuation) then
    begin
      Inc(At);
      Result := Result + HtmlEscape(AText[At]);
    end
    else if Character = '`' then
    begin
      var Ticks := RunLength(AText, At);
      var After := AfterUnit(AText, At);
      if After = At + Ticks then
        Result := Result + StringOfChar('`', Ticks)
      else
      begin
        var Code := Copy(AText, At + Ticks, After - At - 2 * Ticks).Replace(BreakMark, ' ');
        { a space inside each end is there for a code that starts with a backtick }
        if (Length(Code) > 2) and Code.StartsWith(' ') and Code.EndsWith(' ') and (Trim(Code) <> '') then
          Code := Copy(Code, 2, Length(Code) - 2);
        Result := Result + '<code>' + HtmlEscape(Code) + '</code>';
      end;
      At := After;
      Continue;
    end
    else if (Character = '[') or ((Character = '!') and (At < Length(AText)) and (AText[At + 1] = '[')) then
    begin
      var Inner, Target, Title: string;
      var After: Integer;
      var IsImage := Character = '!';
      if ReadLink(AText, (if IsImage then At + 1 else At), Inner, Target, Title, After) then
      begin
        var TitlePart := if Title <> '' then ' title="' + HtmlEscape(Title) + '"' else '';
        if IsUnsafeTarget(Target) then
          Result := Result + SpansToHtml(Inner)
        else if IsImage then
          Result := Result + '<img src="' + HtmlEscape(Target) + '" alt="' + HtmlEscape(TextOfHtml(SpansToHtml(Inner))) + '"' + TitlePart + '>'
        else
          Result := Result + '<a href="' + HtmlEscape(PageTarget(Target)) + '"' + TitlePart + '>' + SpansToHtml(Inner) + '</a>';
        At := After;
        Continue;
      end;
      Result := Result + Character;
    end
    else if (Character = '<') and (Copy(AText, At + 1, 7).StartsWith('http://') or Copy(AText, At + 1, 8).StartsWith('https://')) and
      (AText.IndexOf('>', At) > 0) then
    begin
      var Closing := AText.IndexOf('>', At) + 1;
      var Address := HtmlEscape(Copy(AText, At + 1, Closing - At - 1));
      Result := Result + '<a href="' + Address + '">' + Address + '</a>';
      At := Closing;
    end
    else if CharInSet(Character, ['*', '_']) then
    begin
      var Count := RunLength(AText, At);
      var MarkCount := if Count >= 2 then 2 else 1;
      var Closing := if Count <= 3 then ClosingMarks(AText, At, MarkCount) else 0;
      if Closing > 0 then
      begin
        var Tag := if MarkCount = 2 then 'strong' else 'em';
        Result := Result + '<' + Tag + '>' + SpansToHtml(Copy(AText, At + MarkCount, Closing - At - MarkCount)) + '</' + Tag + '>';
        At := Closing + MarkCount;
        Continue;
      end;
      Result := Result + StringOfChar(Character, Count);
      Inc(At, Count);
      Continue;
    end
    else
      Result := Result + HtmlEscape(Character);
    Inc(At);
  end;
end;

procedure TPageReader.AddHeading(ALevel: Integer; const AText: string);
begin
  var Content := SpansToHtml(AText);
  var IdPart := '';
  if moHeadingIds in FOptions then
  begin
    var Id := '';
    for var Character in TextOfHtml(Content).Trim do
      if Character = ' ' then
        Id := Id + '-'
      else if Character.IsLetterOrDigit or CharInSet(Character, ['_', '-']) then
        Id := Id + Character.ToLower;
    var Base := Id;
    var Count := 0;
    while FIds.IndexOf(Id) >= 0 do
    begin
      Inc(Count);
      Id := Base + '-' + IntToStr(Count);
    end;
    FIds.Add(Id);
    if Id <> '' then
      IdPart := ' id="' + HtmlEscape(Id) + '"';
  end;
  FOut.Append(Format('<h%d%s>%s</h%d>'#10, [ALevel, IdPart, Content, ALevel]));
end;

procedure TPageReader.AddCode(const ACode: TArray<string>);
begin
  FOut.Append('<pre><code>');
  for var Line in ACode do
    FOut.Append(HtmlEscape(Line)).Append(#10);
  FOut.Append('</code></pre>'#10);
end;

procedure TPageReader.ReadFence(const ALines: TArray<string>; var AIndex: Integer);
begin
  var Fence := Trim(ALines[AIndex]);
  var Count := FenceLength(Fence);
  var Indent := IndentOf(ALines[AIndex]);
  var Code: TArray<string> := nil;
  Inc(AIndex);
  while AIndex <= High(ALines) do
  begin
    var Line := ALines[AIndex];
    Inc(AIndex);
    var Text := Trim(Line);
    if (Length(Text) >= Count) and (Text = StringOfChar(Fence[1], Length(Text))) then
      Break;
    Code := Code + [Dedented(Line, Indent)];
  end;
  AddCode(Code);
end;

procedure TPageReader.ReadTable(const ALines: TArray<string>; var AIndex: Integer);
var
  Aligns: TArray<string>;

  procedure AddRow(const ACells: TArray<string>; const ATag: string);
  begin
    FOut.Append('<tr>');
    { as many cells as the head has }
    for var I := 0 to High(Aligns) do
      FOut.Append('<').Append(ATag).Append(Aligns[I]).Append('>').Append(SpansToHtml(if I <= High(ACells) then ACells[I] else ''))
        .Append('</').Append(ATag).Append('>');
    FOut.Append('</tr>'#10);
  end;

begin
  Aligns := nil;
  var Heads := CellsOf(ALines[AIndex]);
  var Rules := CellsOf(ALines[AIndex + 1]);
  for var I := 0 to High(Heads) do
  begin
    var Rule := if I <= High(Rules) then Rules[I] else '';
    Aligns := Aligns + [if Rule.EndsWith(':') then
      (if Rule.StartsWith(':') then ' style="text-align:center"' else ' style="text-align:right"') else ''];
  end;
  FOut.Append('<table>'#10);
  AddRow(Heads, 'th');
  Inc(AIndex, 2);
  while (AIndex <= High(ALines)) and (Pos('|', ALines[AIndex]) > 0) do
  begin
    AddRow(CellsOf(ALines[AIndex]), 'td');
    Inc(AIndex);
  end;
  FOut.Append('</table>'#10);
end;

procedure TPageReader.ReadList(const ALines: TArray<string>; var AIndex: Integer);
begin
  var First, Marker: TListMarker;
  ReadMarker(ALines[AIndex], First);
  var Items: TArray<TArray<string>> := nil;
  var IsLoose := False;
  while (AIndex <= High(ALines)) and ReadMarker(ALines[AIndex], Marker) and (Marker.Sign = First.Sign) and
    (Marker.IsOrdered = First.IsOrdered) do
  begin
    var Item: TArray<string> := [Copy(ALines[AIndex], Marker.TextIndent + 1, MaxInt)];
    { a list below "1. " is written with two spaces as often as with three }
    var Inner := if Marker.TextIndent > Marker.Indent + 2 then Marker.Indent + 2 else Marker.TextIndent;
    var Blanks := 0;
    var FenceMark := if FenceLength(Item[0]) > 0 then Copy(Trim(Item[0]), 1, FenceLength(Item[0])) else '';
    Inc(AIndex);
    while AIndex <= High(ALines) do
    begin
      var Line := ALines[AIndex];
      if Trim(Line) = '' then
      begin
        Inc(Blanks);
        Inc(AIndex);
        Continue;
      end;
      var Next: TListMarker;
      if IndentOf(Line) < Inner then
        { a paragraph goes on without its indent }
        if (Blanks > 0) or StartsBlock(Line) or ReadMarker(Line, Next) or (FenceMark <> '') then
          Break;
      if Blanks > 0 then
      begin
        IsLoose := IsLoose or (FenceMark = '');
        for var I := 1 to Blanks do
          Item := Item + [''];
        Blanks := 0;
      end;
      Line := Dedented(Line, Marker.TextIndent);
      if FenceMark = '' then
      begin
        if FenceLength(Line) > 0 then
          FenceMark := Copy(Trim(Line), 1, FenceLength(Line));
      end
      else if Trim(Line).StartsWith(FenceMark) and (RunLength(Trim(Line), 1) = Length(Trim(Line))) then
        FenceMark := '';
      Item := Item + [Line];
      Inc(AIndex);
    end;
    Items := Items + [Item];
    { a blank line between two items; the one after the last is not the list's }
    if (Blanks > 0) and (AIndex <= High(ALines)) and ReadMarker(ALines[AIndex], Marker) and (Marker.Sign = First.Sign) and
      (Marker.IsOrdered = First.IsOrdered) then
      IsLoose := True;
  end;

  var Tag := if First.IsOrdered then 'ol' else 'ul';
  FOut.Append('<').Append(Tag);
  if First.IsOrdered and (First.Number <> 1) then
    FOut.Append(' start="').Append(IntToStr(First.Number)).Append('"');
  FOut.Append('>'#10);
  for var Item in Items do
  begin
    FOut.Append('<li>');
    ReadBlocks(Item, not IsLoose);
    FOut.Append('</li>'#10);
  end;
  FOut.Append('</').Append(Tag).Append('>'#10);
end;

procedure TPageReader.ReadBlocks(const ALines: TArray<string>; AIsTight: Boolean);
var
  Paragraph: string;

  procedure EndParagraph;
  begin
    if Paragraph = '' then
      Exit;
    var Content := SpansToHtml(Paragraph.TrimRight([BreakMark, ' ']));
    if AIsTight then
      FOut.Append(Content)
    else
      FOut.Append('<p>').Append(Content).Append('</p>'#10);
    Paragraph := '';
  end;

begin
  if FBlockDepth >= MaxNesting then
  begin
    for var Plain in ALines do
      if Trim(Plain) <> '' then
        FOut.Append(HtmlEscape(Trim(Plain))).Append(#10);
    Exit;
  end;
  Inc(FBlockDepth);
  try
  Paragraph := '';
  var I := 0;
  while I <= High(ALines) do
  begin
    var Line := ALines[I];
    var Text := Trim(Line);
    if Text = '' then
    begin
      EndParagraph;
      Inc(I);
      Continue;
    end;

    if (Paragraph = '') and (IndentOf(Line) >= 4) then
    begin
      var Code: TArray<string> := nil;
      while (I <= High(ALines)) and ((IndentOf(ALines[I]) >= 4) or (Trim(ALines[I]) = '')) do
      begin
        Code := Code + [Dedented(ALines[I], 4)];
        Inc(I);
      end;
      while Trim(Code[High(Code)]) = '' do
        SetLength(Code, Length(Code) - 1);
      AddCode(Code);
      Continue;
    end;

    if (Pos('|', Text) > 0) and (I < High(ALines)) and IsTableRule(ALines[I + 1]) then
    begin
      EndParagraph;
      ReadTable(ALines, I);
      Continue;
    end;

    if (Paragraph = '') or StartsBlock(Line) then
    begin
      var Marker: TListMarker;
      var Level := HeadingLevelOf(Line);
      if FenceLength(Line) > 0 then
      begin
        EndParagraph;
        ReadFence(ALines, I);
        Continue;
      end;
      if Level > 0 then
      begin
        EndParagraph;
        var Title := Trim(Copy(Text, Level + 1, MaxInt));
        { the closing marks of "## Title ##" }
        var Bare := Title.TrimRight(['#']);
        if (Bare = '') or Bare.EndsWith(' ') then
          Title := Trim(Bare);
        AddHeading(Level, Title);
        Inc(I);
        Continue;
      end;
      if IsRule(Line) then
      begin
        EndParagraph;
        FOut.Append('<hr>'#10);
        Inc(I);
        Continue;
      end;
      if Text.StartsWith('>') then
      begin
        EndParagraph;
        var Quoted: TArray<string> := nil;
        while (I <= High(ALines)) and TrimLeft(ALines[I]).StartsWith('>') do
        begin
          var Rest := Copy(TrimLeft(ALines[I]), 2, MaxInt);
          Quoted := Quoted + [if Rest.StartsWith(' ') then Copy(Rest, 2, MaxInt) else Rest];
          Inc(I);
        end;
        FOut.Append('<blockquote>'#10);
        ReadBlocks(Quoted, False);
        FOut.Append('</blockquote>'#10);
        Continue;
      end;
      if ReadMarker(Line, Marker) then
      begin
        EndParagraph;
        if AIsTight then
          FOut.Append(#10);
        ReadList(ALines, I);
        Continue;
      end;
    end;

    var HasBreak := Line.EndsWith('  ') or (Text.EndsWith('\') and not Text.EndsWith('\\'));
    if Text.EndsWith('\') and HasBreak then
      Text := TrimRight(Copy(Text, 1, Length(Text) - 1));
    if (Paragraph <> '') and not Paragraph.EndsWith(BreakMark) then
      Paragraph := Paragraph + ' ';
    Paragraph := Paragraph + Text + (if HasBreak then BreakMark else '');
    Inc(I);
  end;
  EndParagraph;
  finally
    Dec(FBlockDepth);
  end;
end;

function MarkdownPageToHtml(const AMarkdown: string; AOptions: TMarkdownOptions): string;
begin
  var Reader := autofree TPageReader.Create(AOptions);
  Reader.ReadBlocks(AMarkdown.Replace(#13#10, #10).Replace(#13, #10).Replace(#9, '    ').Split([#10]), False);
  Result := Reader.Html;
end;

function MarkdownToPlainText(const ALine: string): string;
begin
  var Reader := autofree TPageReader.Create([]);
  Result := TextOfHtml(Reader.SpansToHtml(Trim(ALine)));
end;

{$ENDREGION}

end.
