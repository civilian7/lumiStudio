unit Reporting.TextLayout;

{ A text broken into lines for a width: runs of one font each, their widths by the font's own numbers. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Reporting.Model,
  Reporting.Fonts;
{$ENDREGION}

type
  TReportTextRun = record
    Text: string;
    Face: TReportFace;
    { millimetres }
    Width: Double;
    { of a rich layout alone; else the text has one look }
    FontSize: Double;
    Color, Fill: TReportColor;
    Underline, Strikeout: Boolean;
    { above the baseline }
    Rise: Double;
    Link: string;
  end;

  TReportTextLine = record
    Runs: TArray<TReportTextRun>;
    Width: Double;
    { the paragraph ends here: a justified text leaves the line as it is }
    EndsParagraph: Boolean;
    { of a rich layout alone: its height, its baseline from its top, the space above it, where it begins }
    Height, Ascent, Gap, Indent: Double;
    { its own place across, and a rule in place of a text }
    HasAlign: Boolean;
    Align: TReportHorzAlign;
    IsRule: Boolean;
    function Text: string;
    function SpaceCount: Integer;
  end;

  TReportTextLayout = record
    Lines: TArray<TReportTextLine>;
    { from one baseline to the next }
    LineHeight: Double;
    { from a line's top to its baseline }
    Ascent: Double;
    { the lines and the runs have their own looks and heights (Reporting.Html) }
    IsRich: Boolean;
    { its letters stand under one another (LayoutReportColumns) }
    IsUpright: Boolean;
    { how wide its letters are drawn, of what the font has; 0: as the font has them }
    Stretch: Double;
    { the text as it was before it was laid out, where the one who asked keeps it }
    Source: string;
    function HeightOf(ALine: Integer): Double;
    function Height: Double;
    { what was laid out in a wider room, its letters made narrower }
    procedure Narrow(AStretch: Double);
  end;

{ AWidth in millimetres, the size in points }
function LayoutReportText(AFonts: TReportFonts; AFace: TReportFace; ASize: Double; const AText: string; AWidth: Double;
  AWrap: TReportWrap; ALineSpacing: Double = 1): TReportTextLayout;
{ the letters under one another, a paragraph a column, the first at the right. A line has a letter of each column }
function LayoutReportColumns(AFonts: TReportFonts; AFace: TReportFace; ASize: Double; const AText: string;
  ALineSpacing: Double = 1): TReportTextLayout;
function ReportTextWidth(AFonts: TReportFonts; AFace: TReportFace; ASize: Double; const AText: string): Double;

{ the character at a place, one letter or two }
function ReportCodeAt(const AText: string; APosition: Integer; out ALength: Integer): Cardinal;
{ may a line end between the two? }
function ReportCanBreak(ABefore, AAfter: Cardinal; AWrap: TReportWrap): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

procedure TReportTextLayout.Narrow(AStretch: Double);
begin
  Stretch := AStretch;
  for var I := 0 to High(Lines) do
  begin
    Lines[I].Width := Lines[I].Width * AStretch;
    Lines[I].Indent := Lines[I].Indent * AStretch;
    for var J := 0 to High(Lines[I].Runs) do
      Lines[I].Runs[J].Width := Lines[I].Runs[J].Width * AStretch;
  end;
end;

const
  MmPerPoint = 25.4 / 72;
  { what may not begin a line, and what may not end one }
  NeverFirst = '.,:;!?)]}%’”、。，．：；！？）］｝〉》」』】〕·…‰℃°';
  NeverLast = '([{‘“（［｛〈《「『【〔$₩￦￥';

{$REGION 'records'}
function TReportTextLine.Text: string;
begin
  Result := '';
  for var Run in Runs do
    Result := Result + Run.Text;
end;

function TReportTextLine.SpaceCount: Integer;
begin
  Result := 0;
  for var Run in Runs do
    for var Letter in Run.Text do
      if Letter = ' ' then
        Inc(Result);
end;

function TReportTextLayout.HeightOf(ALine: Integer): Double;
begin
  Result := if IsRich then Lines[ALine].Gap + Lines[ALine].Height else LineHeight;
end;

function TReportTextLayout.Height: Double;
begin
  if IsRich then
  begin
    Result := 0;
    for var I := 0 to High(Lines) do
      Result := Result + HeightOf(I);
    Exit;
  end;
  Result := Length(Lines) * LineHeight;
end;
{$ENDREGION}

{$REGION 'characters'}
function ReportCodeAt(const AText: string; APosition: Integer; out ALength: Integer): Cardinal;
begin
  ALength := 1;
  Result := Ord(AText[APosition]);
  if (Result >= $D800) and (Result <= $DBFF) and (APosition < Length(AText)) then
  begin
    ALength := 2;
    Result := $10000 + ((Result - $D800) shl 10) + (Cardinal(Ord(AText[APosition + 1])) - $DC00);
  end;
end;

function IsHangul(ACode: Cardinal): Boolean;
begin
  Result := (ACode >= $AC00) and (ACode <= $D7A3) or (ACode >= $1100) and (ACode <= $11FF) or
    (ACode >= $3130) and (ACode <= $318F);
end;

{ Chinese and Japanese: no spaces between words }
function IsIdeograph(ACode: Cardinal): Boolean;
begin
  Result := (ACode >= $2E80) and (ACode <= $9FFF) and not IsHangul(ACode) or (ACode >= $F900) and (ACode <= $FAFF) or
    (ACode >= $20000) and (ACode <= $3FFFF);
end;

function ReportCanBreak(ABefore, AAfter: Cardinal; AWrap: TReportWrap): Boolean;
begin
  if ABefore = 32 then
    Exit(AAfter <> 32);
  if AAfter = 32 then
    Exit(False);
  if (AAfter < $10000) and (Pos(Char(AAfter), NeverFirst) > 0) or
    (ABefore < $10000) and (Pos(Char(ABefore), NeverLast) > 0) then
    Exit(False);
  if (ABefore = Ord('-')) and (AAfter > $FF) then
    Exit(True);
  if IsIdeograph(ABefore) or IsIdeograph(AAfter) then
    Exit(True);
  Result := (AWrap = wrLetter) and (IsHangul(ABefore) or IsHangul(AAfter));
end;
{$ENDREGION}

function MakeLine(AFonts: TReportFonts; AFace: TReportFace; ASize: Double; const AText: string): TReportTextLine;
begin
  Result := Default(TReportTextLine);
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Size: Integer;
    var Code := ReportCodeAt(AText, Position, Size);
    var Face := AFonts.FaceFor(AFace, Code);
    if (Result.Runs = nil) or (Result.Runs[High(Result.Runs)].Face <> Face) then
    begin
      SetLength(Result.Runs, Length(Result.Runs) + 1);
      Result.Runs[High(Result.Runs)].Face := Face;
      Result.Runs[High(Result.Runs)].Text := '';
      Result.Runs[High(Result.Runs)].Width := 0;
    end;

    var Advance: Double := Face.GlyphWidth(Face.GlyphOf(Code)) / 1000 * ASize * MmPerPoint;
    var Last := High(Result.Runs);
    Result.Runs[Last].Text := Result.Runs[Last].Text + Copy(AText, Position, Size);
    Result.Runs[Last].Width := Result.Runs[Last].Width + Advance;
    Result.Width := Result.Width + Advance;
    Inc(Position, Size);
  end;
end;

function ReportTextWidth(AFonts: TReportFonts; AFace: TReportFace; ASize: Double; const AText: string): Double;
begin
  Result := MakeLine(AFonts, AFace, ASize, AText).Width;
end;

function LayoutReportColumns(AFonts: TReportFonts; AFace: TReportFace; ASize: Double; const AText: string;
  ALineSpacing: Double): TReportTextLayout;
const
  { from one column to the next, of the letters' size }
  ColumnStep = 1.2;
begin
  Result := LayoutReportText(AFonts, AFace, ASize, '', 0, wrNone, ALineSpacing);
  Result.IsUpright := True;
  if AText = '' then
    Exit;

  var Columns := AText.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  var Places: TArray<Integer>;
  SetLength(Places, Length(Columns));
  for var I := 0 to High(Places) do
    Places[I] := 1;
  var ColumnWidth := ASize * MmPerPoint * (if Length(Columns) > 1 then ColumnStep else 1);
  while True do
  begin
    var Line := Default(TReportTextLine);
    Line.EndsParagraph := True;
    Line.Width := ColumnWidth * Length(Columns);
    var HasLetter := False;
    for var I := High(Columns) downto 0 do
    begin
      var Run := Default(TReportTextRun);
      Run.Width := ColumnWidth;
      if Places[I] <= Length(Columns[I]) then
      begin
        var Size: Integer;
        var Code := ReportCodeAt(Columns[I], Places[I], Size);
        var Letter := Default(TReportTextRun);
        Letter.Text := Copy(Columns[I], Places[I], Size);
        Letter.Face := AFonts.FaceFor(AFace, Code);
        { in the middle of its column }
        var Before := Max((ColumnWidth - Letter.Face.GlyphWidth(Letter.Face.GlyphOf(Code)) / 1000 * ASize * MmPerPoint) / 2, 0);
        Run.Width := Before;
        Letter.Width := ColumnWidth - Before;
        Line.Runs := Line.Runs + [Run, Letter];
        Inc(Places[I], Size);
        HasLetter := True;
      end
      else
        Line.Runs := Line.Runs + [Run];
    end;
    if not HasLetter then
      Break;
    Result.Lines := Result.Lines + [Line];
  end;
end;

function LayoutReportText(AFonts: TReportFonts; AFace: TReportFace; ASize: Double; const AText: string; AWidth: Double;
  AWrap: TReportWrap; ALineSpacing: Double): TReportTextLayout;
begin
  Result := Default(TReportTextLayout);
  Result.LineHeight := AFace.LineHeight * ASize * MmPerPoint * (if ALineSpacing > 0 then ALineSpacing else 1);
  { the extra of a wide spacing half above, half below }
  Result.Ascent := AFace.Ascent * ASize * MmPerPoint +
    (Result.LineHeight - (AFace.Ascent + AFace.Descent) * ASize * MmPerPoint) / 2;
  if AText = '' then
    Exit;

  var Source := AText.Replace(#13#10, #10).Replace(#13, #10).Replace(#9, '    ');
  for var Paragraph in Source.Split([#10]) do
  begin
    var Start := 1;
    if (AWrap = wrNone) or (Paragraph = '') then
    begin
      var Whole := MakeLine(AFonts, AFace, ASize, Paragraph);
      Whole.EndsParagraph := True;
      Result.Lines := Result.Lines + [Whole];
      Continue;
    end;

    while Start <= Length(Paragraph) do
    begin
      { as far as the width goes; back to the last place a line may end }
      var Position := Start;
      var Used: Double := 0;
      var BreakAt := 0;
      var Before: Cardinal := 0;
      while Position <= Length(Paragraph) do
      begin
        var Size: Integer;
        var Code := ReportCodeAt(Paragraph, Position, Size);
        if (Position > Start) and ReportCanBreak(Before, Code, AWrap) then
          BreakAt := Position;
        var Face := AFonts.FaceFor(AFace, Code);
        Used := Used + Face.GlyphWidth(Face.GlyphOf(Code)) / 1000 * ASize * MmPerPoint;
        { a space at the end hangs over the edge }
        if (Used > AWidth + 0.001) and (Code <> 32) and (Position > Start) then
          Break;
        Before := Code;
        Inc(Position, Size);
      end;

      var NextStart: Integer;
      if Position > Length(Paragraph) then
        NextStart := Position
      else
        NextStart := if BreakAt > Start then BreakAt else Position;

      var Line := MakeLine(AFonts, AFace, ASize, TrimRight(Copy(Paragraph, Start, NextStart - Start)));
      Line.EndsParagraph := NextStart > Length(Paragraph);
      Result.Lines := Result.Lines + [Line];
      Start := NextStart;
    end;
  end;
end;

end.
