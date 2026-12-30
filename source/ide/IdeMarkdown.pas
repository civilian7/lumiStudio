unit IdeMarkdown;

{ the Markdown tool bar's edits, on the text alone (no editor): the whole document's lines and the selection in, the lines
  and the selection after it out. Every mark is a toggle: on what has it already it is taken away }

interface

type
  { lines and characters from 0; Start is never after Finish. Without a selection both are the caret }
  TMarkdownText = record
    Lines: TArray<string>;
    StartLine, StartChar, FinishLine, FinishChar: Integer;
  end;

  TMarkdownEditProc = reference to procedure(var AText: TMarkdownText);

  TMarkdownLineMark = (mlBullet, mlNumber, mlTask, mlQuote, mlHeading1, mlHeading2, mlHeading3);

{ AMark (** * ~~ `) around the selection, the word at the caret, or an empty pair with the caret in it }
procedure MarkInline(var AText: TMarkdownText; const AMark: string);
{ the kind of the lines the selection touches; a list or heading mark replaces the one there }
procedure MarkLines(var AText: TMarkdownText; AMark: TMarkdownLineMark);
{ [text](url), with ! an image; the part still to be typed is left selected }
procedure MarkLink(var AText: TMarkdownText; const AAddress: string; AImage: Boolean);
{ a fenced block around the lines, or the fences around the caret taken away }
procedure MarkCodeBlock(var AText: TMarkdownText);
{ a table of three columns after the caret's line, its first heading selected }
procedure InsertTable(var AText: TMarkdownText; const AColumn: string);
procedure InsertRule(var AText: TMarkdownText);

implementation

uses
  System.SysUtils, System.Math, System.Character;

type
  { an existing pair on a line: its marks' places and how many characters of them are AMark's }
  TInlineSpan = record
    Open, OpenRun, Close, CloseRun: Integer;
  end;

function HasSelection(const AText: TMarkdownText): Boolean;
begin
  Result := (AText.StartLine <> AText.FinishLine) or (AText.StartChar <> AText.FinishChar);
end;

{ the last line touched: a selection of whole lines ends at the start of the next one }
function LastTouched(const AText: TMarkdownText): Integer;
begin
  Result := AText.FinishLine;
  if (Result > AText.StartLine) and (AText.FinishChar = 0) then
    Dec(Result);
end;

procedure InsertLines(var ALines: TArray<string>; AAt: Integer; const ANew: TArray<string>);
begin
  ALines := Copy(ALines, 0, AAt) + ANew + Copy(ALines, AAt, Length(ALines));
end;

{ the end of the quotation marks and spaces a line starts with }
function QuoteEnd(const ALine: string): Integer;
begin
  Result := 0;
  while (Result < Length(ALine)) and CharInSet(ALine[Result + 1], [' ', #9, '>']) do
    Inc(Result);
end;

{ the list or heading mark at AFrom: where the line's own text starts, and what the mark is }
function MarkEnd(const ALine: string; AFrom: Integer; out AIsKind: Boolean; out AMark: TMarkdownLineMark): Integer;
begin
  Result := AFrom;
  AIsKind := False;
  AMark := mlBullet;
  var Rest := Copy(ALine, AFrom + 1, MaxInt);
  var Count := 0;
  while (Count < Length(Rest)) and (Rest[Count + 1] = '#') do
    Inc(Count);
  if (Count in [1..6]) and ((Count = Length(Rest)) or (Rest[Count + 1] = ' ')) then
  begin
    AIsKind := Count <= 3;
    if AIsKind then
      AMark := TMarkdownLineMark(Ord(mlHeading1) + Count - 1);
    Exit(AFrom + Min(Count + 1, Length(Rest)));
  end;
  if (Length(Rest) >= 2) and CharInSet(Rest[1], ['-', '*', '+']) and (Rest[2] = ' ') then
  begin
    AIsKind := True;
    if (Length(Rest) >= 5) and (Rest[3] = '[') and CharInSet(Rest[4], [' ', 'x', 'X']) and (Rest[5] = ']') and
      ((Length(Rest) = 5) or (Rest[6] = ' ')) then
    begin
      AMark := mlTask;
      Exit(AFrom + Min(6, Length(Rest)));
    end;
    Exit(AFrom + 2);
  end;
  Count := 0;
  while (Count < Length(Rest)) and CharInSet(Rest[Count + 1], ['0'..'9']) do
    Inc(Count);
  if (Count in [1..9]) and (Length(Rest) >= Count + 2) and CharInSet(Rest[Count + 1], ['.', ')']) and (Rest[Count + 2] = ' ') then
  begin
    AIsKind := True;
    AMark := mlNumber;
    Result := AFrom + Count + 2;
  end;
end;

function ContentStart(const ALine: string): Integer;
begin
  var IsKind: Boolean;
  var Mark: TMarkdownLineMark;
  Result := MarkEnd(ALine, QuoteEnd(ALine), IsKind, Mark);
end;

{ the pairs of AMark on a line. * and ** share their character: a run of one is italic, of two bold, of three both }
function SpansOf(const ALine, AMark: string): TArray<TInlineSpan>;
begin
  Result := nil;
  var Mark := AMark[1];
  var Span := Default(TInlineSpan);
  var Opened := False;
  var At := ContentStart(ALine);
  while At < Length(ALine) do
  begin
    if ALine[At + 1] = '\' then
    begin
      Inc(At, 2);
      Continue;
    end;
    if ALine[At + 1] <> Mark then
    begin
      Inc(At);
      Continue;
    end;
    var Run := 1;
    while (At + Run < Length(ALine)) and (ALine[At + Run + 1] = Mark) do
      Inc(Run);
    var Counts := if AMark = '*' then Run in [1, 3] else if AMark = '**' then Run in [2, 3] else Run = Length(AMark);
    if Counts then
    begin
      if Opened then
      begin
        Span.Close := At;
        Span.CloseRun := Run;
        Result := Result + [Span];
      end
      else
      begin
        Span.Open := At;
        Span.OpenRun := Run;
      end;
      Opened := not Opened;
    end;
    Inc(At, Run);
  end;
end;

{ ACount characters taken out of a line; the places after them move with the text }
procedure Cut(var ALine: string; AAt, ACount: Integer; var AStart, AFinish: Integer);
begin
  Delete(ALine, AAt + 1, ACount);
  if AStart > AAt then
    AStart := Max(AAt, AStart - ACount);
  if AFinish > AAt then
    AFinish := Max(AAt, AFinish - ACount);
end;

procedure CutSpan(var ALine: string; const ASpan: TInlineSpan; ALength: Integer; var AStart, AFinish: Integer);
begin
  Cut(ALine, ASpan.Close, ALength, AStart, AFinish);
  Cut(ALine, ASpan.Open, ALength, AStart, AFinish);
end;

function SpanAround(const ALine, AMark: string; AStart, AFinish: Integer; out ASpan: TInlineSpan): Boolean;
begin
  Result := False;
  for var Span in SpansOf(ALine, AMark) do
    if (Span.Open <= AStart) and (AFinish <= Span.Close + Span.CloseRun) then
    begin
      ASpan := Span;
      Exit(True);
    end;
end;

function IsWordChar(AChar: Char): Boolean;
begin
  Result := AChar.IsLetterOrDigit or (AChar = '_');
end;

{ the part of a line the selection has, without its list mark and the spaces at its ends; False when nothing is left }
function PartOfLine(const AText: TMarkdownText; ALine: Integer; out AStart, AFinish: Integer): Boolean;
begin
  var Line := AText.Lines[ALine];
  AStart := if ALine = AText.StartLine then AText.StartChar else 0;
  AFinish := if ALine = AText.FinishLine then AText.FinishChar else Length(Line);
  AStart := Max(AStart, ContentStart(Line));
  AFinish := Min(AFinish, Length(Line));
  while (AStart < AFinish) and Line[AStart + 1].IsWhiteSpace do
    Inc(AStart);
  while (AFinish > AStart) and Line[AFinish].IsWhiteSpace do
    Dec(AFinish);
  Result := AFinish > AStart;
end;

procedure MarkInline(var AText: TMarkdownText; const AMark: string);
begin
  var Size := Length(AMark);
  var Span: TInlineSpan;
  if not HasSelection(AText) then
  begin
    var Line := AText.Lines[AText.StartLine];
    { behind the line's end (the caret may be there): spaces up to it are not made }
    var Caret: Integer := Min(AText.StartChar, Length(Line));
    var Finish: Integer := Caret;
    { an empty pair, the caret in it: pressed twice }
    if (Caret >= Size) and (Copy(Line, Caret - Size + 1, Size) = AMark) and (Copy(Line, Caret + 1, Size) = AMark) and
      ((Caret = Size) or (Line[Caret - Size] <> AMark[1])) and (Copy(Line, Caret + Size + 1, 1) <> AMark[1]) then
    begin
      Delete(Line, Caret - Size + 1, Size * 2);
      Caret := Caret - Size;
    end
    else if SpanAround(Line, AMark, Caret, Caret, Span) then
      CutSpan(Line, Span, Size, Caret, Finish)
    else
    begin
      var First := Caret;
      while (First > 0) and IsWordChar(Line[First]) do
        Dec(First);
      var Last := Caret;
      while (Last < Length(Line)) and IsWordChar(Line[Last + 1]) do
        Inc(Last);
      Insert(AMark, Line, Last + 1);
      Insert(AMark, Line, First + 1);
      Inc(Caret, Size);
    end;
    AText.Lines[AText.StartLine] := Line;
    AText.StartChar := Caret;
    AText.FinishChar := Caret;
    Exit;
  end;

  { marks do not reach over a line's end in every reader: each line has its own pair }
  var First, Last: Integer;
  var Any := False;
  var All := True;
  for var Index := AText.StartLine to LastTouched(AText) do
    if PartOfLine(AText, Index, First, Last) then
    begin
      Any := True;
      if not SpanAround(AText.Lines[Index], AMark, First, Last, Span) then
        All := False;
    end;
  if not Any then
    Exit;

  var Before := AText;
  for var Index := Before.StartLine to LastTouched(Before) do
  begin
    if not PartOfLine(Before, Index, First, Last) then
      Continue;
    var Line := Before.Lines[Index];
    var Inside := SpanAround(Line, AMark, First, Last, Span);
    if All then
      CutSpan(Line, Span, Size, First, Last)
    else if not Inside then
    begin
      { pairs within the part would close the new one early }
      var Spans := SpansOf(Line, AMark);
      for var Other := High(Spans) downto 0 do
        if (Spans[Other].Open >= First) and (Spans[Other].Close + Spans[Other].CloseRun <= Last) then
          CutSpan(Line, Spans[Other], Size, First, Last);
      Insert(AMark, Line, Last + 1);
      Insert(AMark, Line, First + 1);
      Inc(First, Size);
      Inc(Last, Size);
    end;
    AText.Lines[Index] := Line;
    if Index = Before.StartLine then
      AText.StartChar := First;
    if Index = Before.FinishLine then
      AText.FinishChar := Last;
  end;
end;

procedure MarkLines(var AText: TMarkdownText; AMark: TMarkdownLineMark);

  function HasMark(const ALine: string): Boolean;
  begin
    if AMark = mlQuote then
      Exit(Copy(ALine, 1, QuoteEnd(ALine)).Contains('>'));
    var Found: TMarkdownLineMark;
    MarkEnd(ALine, QuoteEnd(ALine), Result, Found);
    Result := Result and (Found = AMark);
  end;

begin
  var Last := LastTouched(AText);
  var Single := Last = AText.StartLine;
  var Any := False;
  var All := True;
  for var Index := AText.StartLine to Last do
    if Trim(AText.Lines[Index]) <> '' then
    begin
      Any := True;
      if not HasMark(AText.Lines[Index]) then
        All := False;
    end;
  if not Any then
    All := False;

  var Selected := HasSelection(AText);
  var Number := 0;
  for var Index := AText.StartLine to Last do
  begin
    var Line := AText.Lines[Index];
    var Blank := Trim(Line) = '';
    { a blank line among others is no item; within a quotation it keeps the quotation whole }
    if Blank and not Single and (Any and (AMark <> mlQuote) or All) then
      Continue;
    var From := 0;
    var Till := 0;
    var Mark := '';
    if AMark = mlQuote then
    begin
      if All then
      begin
        From := Pos('>', Line) - 1;
        Till := From + 1;
        if Copy(Line, Till + 1, 1) = ' ' then
          Inc(Till);
      end
      else
        Mark := if Blank and not Single then '>' else '> ';
    end
    else
    begin
      From := QuoteEnd(Line);
      Till := ContentStart(Line);
      if not All then
      begin
        Inc(Number);
        case AMark of
          mlBullet: Mark := '- ';
          mlNumber: Mark := IntToStr(Number) + '. ';
          mlTask: Mark := '- [ ] ';
        else
          Mark := StringOfChar('#', Ord(AMark) - Ord(mlHeading1) + 1) + ' ';
        end;
      end;
    end;
    AText.Lines[Index] := Copy(Line, 1, From) + Mark + Copy(Line, Till + 1, MaxInt);

    var Move := function(AChar: Integer): Integer
      begin
        Result := if AChar < From then AChar else Max(From + Length(Mark), AChar + Length(Mark) - (Till - From));
      end;
    if Index = AText.FinishLine then
      AText.FinishChar := Move(AText.FinishChar);
    { a selection from the line's start keeps the mark in it }
    if Index = AText.StartLine then
      AText.StartChar := if Selected and (AText.StartChar <= From) then AText.StartChar else Move(AText.StartChar);
  end;
end;

procedure MarkLink(var AText: TMarkdownText; const AAddress: string; AImage: Boolean);
begin
  { over several lines there is no link }
  if AText.StartLine <> AText.FinishLine then
    Exit;
  var Line := AText.Lines[AText.StartLine];
  var First := Min(AText.StartChar, Length(Line));
  var Last := Min(AText.FinishChar, Length(Line));
  var Selected := Last > First;

  { in a link: its text alone }
  var Open := 1;
  while Open <= Length(Line) do
  begin
    var Middle := Pos('](', Line, Open);
    if Middle = 0 then
      Break;
    var Close := Pos(')', Line, Middle);
    var Start := Middle;
    while (Start > Open) and (Line[Start] <> '[') do
      Dec(Start);
    if Close = 0 then
      Break;
    if Line[Start] = '[' then
    begin
      var From := if (Start > 1) and (Line[Start - 1] = '!') then Start - 1 else Start;
      if (From - 1 <= First) and (Last <= Close) and ((From < Start) = AImage) then
      begin
        var Text := Copy(Line, Start + 1, Middle - Start - 1);
        AText.Lines[AText.StartLine] := Copy(Line, 1, From - 1) + Text + Copy(Line, Close + 1, MaxInt);
        AText.StartChar := From - 1;
        AText.FinishChar := From - 1 + Length(Text);
        Exit;
      end;
    end;
    Open := Close + 1;
  end;

  if not Selected then
  begin
    while (First > 0) and IsWordChar(Line[First]) do
      Dec(First);
    while (Last < Length(Line)) and IsWordChar(Line[Last + 1]) do
      Inc(Last);
  end;
  var Text := Copy(Line, First + 1, Last - First);
  var IsAddress := Text.Contains('://') and not Text.Contains(' ');
  var Lead := (if AImage then '!' else '') + '[';
  var Address := if IsAddress then Text else AAddress;
  if IsAddress then
    Text := '';
  AText.Lines[AText.StartLine] := Copy(Line, 1, First) + Lead + Text + '](' + Address + ')' + Copy(Line, Last + 1, MaxInt);
  { what is still to be typed: the text of an address, or first the text, or the address of a text }
  AText.StartChar := First + Length(Lead);
  AText.FinishChar := AText.StartChar;
  if Text <> '' then
  begin
    Inc(AText.StartChar, Length(Text) + 2);
    AText.FinishChar := AText.StartChar + Length(Address);
  end;
end;

function IsFence(const ALine: string): Boolean;
begin
  Result := ALine.TrimLeft.StartsWith('```') or ALine.TrimLeft.StartsWith('~~~');
end;

procedure MarkCodeBlock(var AText: TMarkdownText);
begin
  var Last := LastTouched(AText);
  var Opened := -1;
  for var Index := 0 to High(AText.Lines) do
    if IsFence(AText.Lines[Index]) then
      if Opened < 0 then
        Opened := Index
      else
      begin
        if (Opened <= AText.StartLine) and (Last <= Index) then
        begin
          Delete(AText.Lines, Index, 1);
          Delete(AText.Lines, Opened, 1);
          var Rows := Max(0, Index - Opened - 2);
          AText.StartLine := EnsureRange(AText.StartLine - 1, Opened, Opened + Rows);
          AText.FinishLine := EnsureRange(AText.FinishLine - 1, AText.StartLine, Opened + Rows);
          if AText.Lines = nil then
            AText.Lines := [''];
          AText.StartLine := Min(AText.StartLine, High(AText.Lines));
          AText.FinishLine := Min(AText.FinishLine, High(AText.Lines));
          AText.StartChar := Min(AText.StartChar, Length(AText.Lines[AText.StartLine]));
          AText.FinishChar := Min(AText.FinishChar, Length(AText.Lines[AText.FinishLine]));
          Exit;
        end;
        Opened := -1;
      end;
  InsertLines(AText.Lines, Last + 1, ['```']);
  InsertLines(AText.Lines, AText.StartLine, ['```']);
  Inc(AText.StartLine);
  Inc(AText.FinishLine);
end;

{ a block of its own after the caret's line (in its place when it is blank), blank lines around it; the row it starts at }
function InsertBlock(var AText: TMarkdownText; const ABlock: TArray<string>): Integer;
begin
  var At := LastTouched(AText);
  if Trim(AText.Lines[At]) = '' then
    Delete(AText.Lines, At, 1)
  else
    Inc(At);
  var Block := ABlock;
  if (At > 0) and (Trim(AText.Lines[At - 1]) <> '') then
    Block := [''] + Block;
  if (At > High(AText.Lines)) or (Trim(AText.Lines[At]) <> '') then
    Block := Block + [''];
  Result := At + (if Block[0] = '' then 1 else 0);
  InsertLines(AText.Lines, At, Block);
end;

procedure InsertTable(var AText: TMarkdownText; const AColumn: string);
begin
  var Head := '|';
  for var Index := 1 to 3 do
    Head := Head + ' ' + AColumn + ' ' + IntToStr(Index) + ' |';
  var At := InsertBlock(AText, [Head, '| --- | --- | --- |', '|  |  |  |']);
  AText.StartLine := At;
  AText.FinishLine := At;
  AText.StartChar := 2;
  AText.FinishChar := 2 + Length(AColumn) + 2;
end;

procedure InsertRule(var AText: TMarkdownText);
begin
  var At := InsertBlock(AText, ['---']);
  AText.StartLine := Min(At + 1, High(AText.Lines));
  AText.FinishLine := AText.StartLine;
  AText.StartChar := 0;
  AText.FinishChar := 0;
end;

end.
