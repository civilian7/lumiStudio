unit Reporting.Html;

{ The basic tags of HTML in a text of a report: read into paragraphs, broken into lines for a width.

  A line break in the source is one on paper, as in any other text of a report, except beside a tag that begins a line
  itself. A tag that is not known is left out and its content stays. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Reporting.Model,
  Reporting.Fonts,
  Reporting.TextLayout;
{$ENDREGION}

type
  { what a tag can change }
  TReportHtmlLook = record
    FontName: string;
    { points }
    FontSize: Double;
    Bold, Italic, Underline, Strikeout: Boolean;
    Color: TReportColor;
    { 0: none }
    Fill: TReportColor;
    { 1 above the line, -1 below it }
    Rise: Integer;
    Link: string;
  end;

  { of one look, for a file of cells; a line break is #10 }
  TReportHtmlPiece = record
    Text: string;
    Look: TReportHtmlLook;
  end;

{ AWidth in millimetres }
function LayoutReportHtml(AFonts: TReportFonts; const ALook: TReportHtmlLook; const ASource: string; AWidth: Double;
  AWrap: TReportWrap; ALineSpacing: Double; out APieces: TArray<TReportHtmlPiece>; AScale: Double = 1): TReportTextLayout;
{ a value as text: nothing in it is a tag }
function ReportHtmlEscape(const AText: string): string;
{ a text as it was written, its [expressions] as text: '<' in one of them is no tag }
function ReportHtmlWritten(const AText: string): string;
{ the tags in it that say nothing to a report, each once }
function ReportHtmlUnknownTags(const ASource: string): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Collections,
  Reporting.Expressions;
{$ENDREGION}

const
  MmPerPoint = 25.4 / 72;
  { of its letter }
  RaisedSize = 0.65;
  RaisedBy = 0.35;
  LoweredBy = 0.14;
  LinkColor = $FF0563C1;
  { of the letter: between paragraphs, and for a list's marks }
  ParagraphGap = 0.6;
  BulletRoom = 1.2;
  NumberRoom = 2;

  { each begins a line of its own }
  BlockTags: array[0..12] of string = ('p', 'div', 'center', 'ul', 'ol', 'li', 'hr', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6');
  InlineTags: array[0..18] of string = ('b', 'strong', 'i', 'em', 'u', 'ins', 's', 'strike', 'del', 'sub', 'sup', 'small',
    'big', 'mark', 'font', 'span', 'a', 'br', 'code');
  { the frame of a document: nothing to see }
  FrameTags: array[0..3] of string = ('html', 'body', 'head', 'meta');
  { their content is no text }
  HiddenTags: array[0..2] of string = ('script', 'style', 'title');
  HeadingSizes: array[1..6] of Double = (2, 1.5, 1.17, 1, 0.83, 0.67);
  FontSizes: array[1..7] of Double = (7.5, 10, 12, 13.5, 18, 24, 36);

  ColorNames: array[0..21] of string = ('black', 'white', 'red', 'green', 'blue', 'yellow', 'gray', 'grey', 'silver',
    'maroon', 'purple', 'fuchsia', 'magenta', 'lime', 'olive', 'navy', 'teal', 'aqua', 'cyan', 'orange', 'brown', 'pink');
  ColorValues: array[0..21] of TReportColor = ($FF000000, $FFFFFFFF, $FFFF0000, $FF008000, $FF0000FF, $FFFFFF00, $FF808080,
    $FF808080, $FFC0C0C0, $FF800000, $FF800080, $FFFF00FF, $FFFF00FF, $FF00FF00, $FF808000, $FF000080, $FF008080, $FF00FFFF,
    $FF00FFFF, $FFFFA500, $FFA52A2A, $FFFFC0CB);

  EntityNames: array[0..21] of string = ('amp', 'lt', 'gt', 'quot', 'apos', 'nbsp', 'copy', 'reg', 'trade', 'middot', 'bull',
    'hellip', 'ndash', 'mdash', 'lsquo', 'rsquo', 'ldquo', 'rdquo', 'times', 'deg', 'yen', 'euro');
  EntityCodes: array[0..21] of Integer = (38, 60, 62, 34, 39, 160, 169, 174, 8482, 183, 8226, 8230, 8211, 8212, 8216, 8217,
    8220, 8221, 215, 176, 165, 8364);

type
  TParagraph = record
    Text: string;
    { the look of each letter }
    Looks: TArray<Integer>;
    { of an empty one }
    Look: Integer;
    HasAlign: Boolean;
    Align: TReportHorzAlign;
    { millimetres }
    Gap, Indent, MarkRoom: Double;
    Mark: string;
    IsRule: Boolean;
  end;

  TOpenTag = record
    Name: string;
    Look: TReportHtmlLook;
    HasAlign: Boolean;
    Align: TReportHorzAlign;
    Indent: Double;
    { a list's }
    IsNumbered: Boolean;
    Number: Integer;
  end;

  THtmlReader = class
  private
    FSource: string;
    FPosition: Integer;
    FParagraphs: TList<TParagraph>;
    FLooks: TList<TReportHtmlLook>;
    FOpen: TList<TOpenTag>;
    FUnknown: TList<string>;
    FLook: TReportHtmlLook;
    { FLook is not the last of FLooks }
    FLookChanged: Boolean;
    FHasAlign: Boolean;
    FAlign: TReportHorzAlign;
    FIndent: Double;
    FCurrent: TParagraph;
    FLength: Integer;
    FGap: Double;
    { the last thing read began or ended a line }
    FAfterBlock: Boolean;
    function LookNumber: Integer;
    procedure AddText(const AText: string);
    procedure EndParagraph(AEvenEmpty: Boolean);
    procedure AskGap(APoints: Double);
    procedure CloseTag(const AName: string);
    procedure OpenTag(const AName: string; const ANames, AValues: TArray<string>);
    procedure ApplyStyle(const AStyle: string);
    procedure SetAlign(const AText: string);
    function ReadTag: Boolean;
  public
    constructor Create(const ASource: string; const ALook: TReportHtmlLook);
    destructor Destroy; override;
    procedure Run;
  end;

{$REGION 'words'}
function IndexIn(const AName: string; const ANames: array of string): Integer;
begin
  for var I := 0 to High(ANames) do
    if ANames[I] = AName then
      Exit(I);
  Result := -1;
end;

function ReportHtmlEscape(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;');
end;

function ReportHtmlWritten(const AText: string): string;
begin
  Result := '';
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Last := ReportFieldEnd(AText, Position);
    if Last > 0 then
      Result := Result + ReportHtmlEscape(Copy(AText, Position, Last - Position + 1))
    else
    begin
      { "[[" is one bracket, and opens nothing }
      Last := if Copy(AText, Position, 2) = '[[' then Position + 1 else Position;
      Result := Result + Copy(AText, Position, Last - Position + 1);
    end;
    Position := Last + 1;
  end;
end;

function Decoded(const AText: string): string;
begin
  if Pos('&', AText) = 0 then
    Exit(AText);
  Result := '';
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Last := if AText[Position] = '&' then Pos(';', AText, Position) else 0;
    if (Last > Position + 1) and (Last - Position <= 10) then
    begin
      var Name := Copy(AText, Position + 1, Last - Position - 1);
      var Code := 0;
      if Name[1] = '#' then
      begin
        Delete(Name, 1, 1);
        if (Name <> '') and CharInSet(Name[1], ['x', 'X']) then
          Name[1] := '$';
        Code := StrToIntDef(Name, 0);
      end
      else if IndexIn(LowerCase(Name), EntityNames) >= 0 then
        Code := EntityCodes[IndexIn(LowerCase(Name), EntityNames)];

      if (Code >= 32) and (Code <= $10FFFF) and not ((Code >= $D800) and (Code <= $DFFF)) then
      begin
        if Code < $10000 then
          Result := Result + Char(Code)
        else
          Result := Result + Char($D800 + (Code - $10000) shr 10) + Char($DC00 + (Code - $10000) and $3FF);
        Position := Last + 1;
        Continue;
      end;
    end;
    Result := Result + AText[Position];
    Inc(Position);
  end;
end;

function TryColor(const AText: string; var AColor: TReportColor): Boolean;
begin
  var Text := LowerCase(Trim(AText));
  if Text = '' then
    Exit(False);

  var Found := IndexIn(Text, ColorNames);
  if Found >= 0 then
  begin
    AColor := ColorValues[Found];
    Exit(True);
  end;

  if Text.StartsWith('rgb(') and Text.EndsWith(')') then
  begin
    var Parts := Copy(Text, 5, Length(Text) - 5).Split([',']);
    if Length(Parts) <> 3 then
      Exit(False);
    var Color: TReportColor := $FF;
    for var Part in Parts do
    begin
      var Value: Integer;
      if not TryStrToInt(Trim(Part), Value) then
        Exit(False);
      Color := (Color shl 8) or Cardinal(EnsureRange(Value, 0, 255));
    end;
    AColor := Color;
    Exit(True);
  end;

  var Color: TReportColor;
  Result := TryReportColor(Text, AColor, Color);
  if Result then
    AColor := Color;
end;

{ 12pt, 16px, 1.2em, 120%; ASize as it was when it is none of them }
function SizeOf(const AText: string; ASize: Double): Double;

  function TryUnit(const AUnit: string; out ANumber: Double): Boolean;
  begin
    var Text := LowerCase(Trim(AText));
    Result := Text.EndsWith(AUnit) and TryStrToFloat(Trim(Copy(Text, 1, Length(Text) - Length(AUnit))), ANumber,
      TFormatSettings.Invariant) and (ANumber > 0);
  end;

begin
  var Number: Double;
  Result := ASize;
  if TryUnit('pt', Number) then
    Result := Number
  else if TryUnit('px', Number) then
    Result := Number * 0.75
  else if TryUnit('em', Number) then
    Result := Number * ASize
  else if TryUnit('%', Number) then
    Result := Number / 100 * ASize
  else if TryUnit('', Number) then
    Result := Number;
  Result := EnsureRange(Result, 1, 500);
end;
{$ENDREGION}

{$REGION 'reading'}
constructor THtmlReader.Create(const ASource: string; const ALook: TReportHtmlLook);
begin
  inherited Create;
  FSource := ASource.Replace(#13#10, #10).Replace(#13, #10).Replace(#9, '    ');
  FParagraphs := TList<TParagraph>.Create;
  FLooks := TList<TReportHtmlLook>.Create;
  FOpen := TList<TOpenTag>.Create;
  FUnknown := TList<string>.Create;
  FLook := ALook;
  FLookChanged := True;
  FAfterBlock := True;
end;

destructor THtmlReader.Destroy;
begin
  FUnknown.Free;
  FOpen.Free;
  FLooks.Free;
  FParagraphs.Free;
  inherited;
end;

function THtmlReader.LookNumber: Integer;
begin
  if FLookChanged then
    FLooks.Add(FLook);
  FLookChanged := False;
  Result := FLooks.Count - 1;
end;

procedure THtmlReader.AddText(const AText: string);
begin
  if AText = '' then
    Exit;
  var Look := LookNumber;
  FCurrent.Text := FCurrent.Text + AText;
  if Length(FCurrent.Looks) < Length(FCurrent.Text) then
    SetLength(FCurrent.Looks, Max(Length(FCurrent.Text), 2 * Length(FCurrent.Looks)));
  while FLength < Length(FCurrent.Text) do
  begin
    FCurrent.Looks[FLength] := Look;
    Inc(FLength);
  end;
end;

procedure THtmlReader.EndParagraph(AEvenEmpty: Boolean);
begin
  if (FCurrent.Text <> '') or AEvenEmpty then
  begin
    FCurrent.Look := LookNumber;
    FCurrent.HasAlign := FHasAlign;
    FCurrent.Align := FAlign;
    FCurrent.Indent := FIndent;
    FCurrent.Gap := if FParagraphs.Count = 0 then 0 else FGap;
    FParagraphs.Add(FCurrent);
    FCurrent := Default(TParagraph);
    FLength := 0;
    FGap := 0;
  end;
end;

procedure THtmlReader.AskGap(APoints: Double);
begin
  FGap := Max(FGap, APoints * MmPerPoint);
end;

procedure THtmlReader.SetAlign(const AText: string);
begin
  var Which := IndexIn(LowerCase(Trim(AText)), ['left', 'center', 'right', 'justify']);
  if Which < 0 then
    Exit;
  FHasAlign := True;
  case Which of
    0: FAlign := haLeft;
    1: FAlign := haCenter;
    2: FAlign := haRight;
    3: FAlign := haJustify;
  end;
end;

procedure THtmlReader.ApplyStyle(const AStyle: string);
begin
  for var Part in AStyle.Split([';']) do
  begin
    var Colon := Pos(':', Part);
    if Colon = 0 then
      Continue;
    var Value := Trim(Copy(Part, Colon + 1, MaxInt));
    var Lower := LowerCase(Value);
    case IndexIn(LowerCase(Trim(Copy(Part, 1, Colon - 1))), ['color', 'background-color', 'background', 'font-size',
      'font-family', 'font-weight', 'font-style', 'text-decoration', 'text-align', 'vertical-align']) of
      0: TryColor(Value, FLook.Color);
      1, 2: TryColor(Value, FLook.Fill);
      3: FLook.FontSize := SizeOf(Value, FLook.FontSize);
      4:
        if Value <> '' then
          FLook.FontName := Trim(Value.Split([','])[0]).Trim(['''', '"']);
      5: FLook.Bold := (Lower = 'bold') or (Lower = 'bolder') or (StrToIntDef(Lower, 0) >= 600);
      6: FLook.Italic := (Lower = 'italic') or (Lower = 'oblique');
      7:
      begin
        FLook.Underline := Lower.Contains('underline');
        FLook.Strikeout := Lower.Contains('line-through');
      end;
      8: SetAlign(Value);
      9: FLook.Rise := if Lower = 'super' then 1 else if Lower = 'sub' then -1 else 0;
    end;
  end;
end;

procedure THtmlReader.CloseTag(const AName: string);
begin
  var Found := FOpen.Count - 1;
  while (Found >= 0) and (FOpen[Found].Name <> AName) do
    Dec(Found);
  if Found < 0 then
    Exit;

  { those left open in it end with it }
  for var I := FOpen.Count - 1 downto Found do
  begin
    var Tag := FOpen[I];
    if IndexIn(Tag.Name, BlockTags) >= 0 then
    begin
      { an item without a text has its mark }
      EndParagraph((Tag.Name = 'li') and (FCurrent.Mark <> ''));
      if Tag.Name = 'p' then
        AskGap(ParagraphGap * FLook.FontSize)
      else if Tag.Name[1] = 'h' then
        AskGap(ParagraphGap * FLook.FontSize / 2);
      FAfterBlock := True;
    end;
    FLook := Tag.Look;
    FLookChanged := True;
    FHasAlign := Tag.HasAlign;
    FAlign := Tag.Align;
    FIndent := Tag.Indent;
    FOpen.Delete(I);
  end;
end;

procedure THtmlReader.OpenTag(const AName: string; const ANames, AValues: TArray<string>);

  function ValueOf(const AAttribute: string): string;
  begin
    var Which := IndexIn(AAttribute, ANames);
    Result := if Which < 0 then '' else AValues[Which];
  end;

begin
  if AName = 'br' then
  begin
    EndParagraph(True);
    Exit;
  end;

  if IndexIn(AName, BlockTags) >= 0 then
  begin
    EndParagraph(False);
    FAfterBlock := True;
    { a paragraph ends where the next begins, and an item where the next one of its list does }
    if FOpen.Count > 0 then
      if (FOpen.Last.Name = 'p') then
        CloseTag('p');
    if AName = 'li' then
      for var I := FOpen.Count - 1 downto 0 do
        if (FOpen[I].Name = 'ul') or (FOpen[I].Name = 'ol') then
          Break
        else if FOpen[I].Name = 'li' then
        begin
          CloseTag('li');
          Break;
        end;
  end;

  if AName = 'hr' then
  begin
    FCurrent.IsRule := True;
    EndParagraph(True);
    Exit;
  end;

  var Tag := Default(TOpenTag);
  Tag.Name := AName;
  Tag.Look := FLook;
  Tag.HasAlign := FHasAlign;
  Tag.Align := FAlign;
  Tag.Indent := FIndent;
  Tag.IsNumbered := AName = 'ol';
  Tag.Number := StrToIntDef(ValueOf('start'), 1);

  case IndexIn(AName, InlineTags) of
    0, 1: FLook.Bold := True;
    2, 3: FLook.Italic := True;
    4, 5: FLook.Underline := True;
    6, 7, 8: FLook.Strikeout := True;
    9: FLook.Rise := -1;
    10: FLook.Rise := 1;
    11: FLook.FontSize := FLook.FontSize * 0.83;
    12: FLook.FontSize := FLook.FontSize * 1.2;
    13: FLook.Fill := $FFFFFF00;
    14:
    begin
      TryColor(ValueOf('color'), FLook.Color);
      if ValueOf('face') <> '' then
        FLook.FontName := Trim(ValueOf('face').Split([','])[0]);
      { 1 to 7 as in HTML, else as in a style }
      var Size := ValueOf('size');
      var Step := StrToIntDef(Size, 0);
      if (Step >= 1) and (Step <= 7) and not Size.StartsWith('+') then
        FLook.FontSize := FontSizes[Step]
      else if Size <> '' then
        FLook.FontSize := SizeOf(Size, FLook.FontSize);
    end;
    16:
      if ValueOf('href') <> '' then
      begin
        FLook.Link := Trim(ValueOf('href'));
        FLook.Color := LinkColor;
        FLook.Underline := True;
      end;
    18: FLook.FontName := 'Consolas';
  end;

  if AName = 'center' then
    SetAlign('center')
  else if AName = 'p' then
    AskGap(ParagraphGap * FLook.FontSize)
  else if (Length(AName) = 2) and (AName[1] = 'h') then
  begin
    AskGap(ParagraphGap * FLook.FontSize);
    FLook.FontSize := FLook.FontSize * HeadingSizes[Ord(AName[2]) - Ord('0')];
    FLook.Bold := True;
  end
  else if (AName = 'ul') or (AName = 'ol') then
    FIndent := FIndent + (if AName = 'ol' then NumberRoom else BulletRoom) * FLook.FontSize * MmPerPoint
  else if AName = 'li' then
  begin
    FCurrent.Mark := #$2022;
    FCurrent.MarkRoom := BulletRoom * FLook.FontSize * MmPerPoint;
    for var I := FOpen.Count - 1 downto 0 do
      if (FOpen[I].Name = 'ul') or (FOpen[I].Name = 'ol') then
      begin
        if FOpen[I].IsNumbered then
        begin
          var List := FOpen[I];
          FCurrent.Mark := IntToStr(List.Number) + '.';
          FCurrent.MarkRoom := NumberRoom * FLook.FontSize * MmPerPoint;
          Inc(List.Number);
          FOpen[I] := List;
        end;
        Break;
      end;
  end;

  if IndexIn(AName, BlockTags) >= 0 then
    SetAlign(ValueOf('align'));
  ApplyStyle(ValueOf('style'));
  FLookChanged := True;
  FOpen.Add(Tag);
end;

{ at a '<'; False: it is a letter as any other }
function THtmlReader.ReadTag: Boolean;

  function IsLetter(APlace: Integer): Boolean;
  begin
    Result := (APlace <= Length(FSource)) and CharInSet(FSource[APlace], ['a'..'z', 'A'..'Z']);
  end;

  procedure SkipSpaces(var APlace: Integer);
  begin
    while (APlace <= Length(FSource)) and CharInSet(FSource[APlace], [' ', #10, '/']) do
      Inc(APlace);
  end;

begin
  if Copy(FSource, FPosition, 4) = '<!--' then
  begin
    var Last := Pos('-->', FSource, FPosition + 4);
    FPosition := if Last = 0 then Length(FSource) + 1 else Last + 3;
    Exit(True);
  end;
  if Copy(FSource, FPosition, 2) = '<!' then
  begin
    var Last := Pos('>', FSource, FPosition);
    Result := Last > 0;
    if Result then
      FPosition := Last + 1;
    Exit;
  end;

  var IsEnd := Copy(FSource, FPosition, 2) = '</';
  var Place := FPosition + (if IsEnd then 2 else 1);
  if not IsLetter(Place) then
    Exit(False);
  var First := Place;
  while IsLetter(Place) or (Place <= Length(FSource)) and CharInSet(FSource[Place], ['0'..'9', '-', ':']) do
    Inc(Place);
  var Name := LowerCase(Copy(FSource, First, Place - First));

  var Names, Values: TArray<string>;
  SkipSpaces(Place);
  while (Place <= Length(FSource)) and (FSource[Place] <> '>') do
  begin
    First := Place;
    while (Place <= Length(FSource)) and not CharInSet(FSource[Place], [' ', #10, '=', '>', '/']) do
      Inc(Place);
    Names := Names + [LowerCase(Copy(FSource, First, Place - First))];
    var Value := '';
    while (Place <= Length(FSource)) and CharInSet(FSource[Place], [' ', #10]) do
      Inc(Place);
    if (Place <= Length(FSource)) and (FSource[Place] = '=') then
    begin
      Inc(Place);
      while (Place <= Length(FSource)) and CharInSet(FSource[Place], [' ', #10]) do
        Inc(Place);
      if (Place <= Length(FSource)) and CharInSet(FSource[Place], ['"', '''']) then
      begin
        var Last := Pos(FSource[Place], FSource, Place + 1);
        if Last = 0 then
          Exit(False);
        Value := Copy(FSource, Place + 1, Last - Place - 1);
        Place := Last + 1;
      end
      else
      begin
        First := Place;
        while (Place <= Length(FSource)) and not CharInSet(FSource[Place], [' ', #10, '>']) do
          Inc(Place);
        Value := Copy(FSource, First, Place - First);
      end;
    end;
    Values := Values + [Decoded(Value)];
    SkipSpaces(Place);
  end;
  if Place > Length(FSource) then
    Exit(False);
  FPosition := Place + 1;
  Result := True;

  if IndexIn(Name, HiddenTags) >= 0 then
  begin
    if not IsEnd then
    begin
      var Last := Pos('</' + Name, LowerCase(FSource), FPosition);
      Last := if Last = 0 then 0 else Pos('>', FSource, Last);
      FPosition := if Last = 0 then Length(FSource) + 1 else Last + 1;
    end;
  end
  else if (IndexIn(Name, BlockTags) >= 0) or (IndexIn(Name, InlineTags) >= 0) then
  begin
    if IsEnd then
      CloseTag(Name)
    else
      OpenTag(Name, Names, Values);
  end
  else if (IndexIn(Name, FrameTags) < 0) and not FUnknown.Contains(Name) then
    FUnknown.Add(Name);
end;

procedure THtmlReader.Run;

  { does the tag at the place begin or end a line? }
  function IsBlockAt(APlace: Integer): Boolean;
  begin
    if Copy(FSource, APlace, 2) = '</' then
      Inc(APlace);
    var Last := APlace + 1;
    while (Last <= Length(FSource)) and CharInSet(FSource[Last], ['a'..'z', 'A'..'Z', '0'..'9']) do
      Inc(Last);
    Result := IndexIn(LowerCase(Copy(FSource, APlace + 1, Last - APlace - 1)), BlockTags) >= 0;
  end;

  procedure AddLines(AText: string; ABeforeBlock: Boolean);
  begin
    { the line breaks the tags are written with }
    if FAfterBlock then
    begin
      var Start := 1;
      while (Start <= Length(AText)) and CharInSet(AText[Start], [' ', #10]) do
        Inc(Start);
      if (Start > Length(AText)) or (Pos(#10, Copy(AText, 1, Start - 1)) > 0) then
        Delete(AText, 1, Start - 1);
    end;
    if ABeforeBlock then
    begin
      var Trimmed := AText.TrimRight([' ', #10]);
      if Pos(#10, Copy(AText, Length(Trimmed) + 1, MaxInt)) > 0 then
        AText := Trimmed;
    end;
    if AText = '' then
      Exit;

    FAfterBlock := False;
    var Lines := AText.Split([#10]);
    for var I := 0 to High(Lines) do
    begin
      if I > 0 then
        EndParagraph(True);
      AddText(Decoded(Lines[I]));
    end;
  end;

begin
  FPosition := 1;
  while FPosition <= Length(FSource) do
  begin
    { up to the next tag; a '<' that begins none is text }
    var Start := FPosition;
    var Search := FPosition;
    var IsTag := False;
    while not IsTag do
    begin
      Search := Pos('<', FSource, Search);
      if Search = 0 then
        Break;
      IsTag := (Search < Length(FSource)) and CharInSet(FSource[Search + 1], ['a'..'z', 'A'..'Z', '/', '!']);
      if not IsTag then
        Inc(Search);
    end;
    if not IsTag then
      Search := Length(FSource) + 1;

    AddLines(Copy(FSource, Start, Search - Start), IsTag and IsBlockAt(Search));
    FPosition := Search;
    if IsTag and not ReadTag then
    begin
      AddLines('<', False);
      Inc(FPosition);
    end;
  end;
  EndParagraph(FCurrent.Mark <> '');
end;
{$ENDREGION}

function ReportHtmlUnknownTags(const ASource: string): TArray<string>;
begin
  var Reader := THtmlReader.Create(ReportHtmlWritten(ASource), Default(TReportHtmlLook));
  try
    Reader.Run;
    Result := Reader.FUnknown.ToArray;
  finally
    Reader.Free;
  end;
end;

function LayoutReportHtml(AFonts: TReportFonts; const ALook: TReportHtmlLook; const ASource: string; AWidth: Double;
  AWrap: TReportWrap; ALineSpacing: Double; out APieces: TArray<TReportHtmlPiece>; AScale: Double): TReportTextLayout;
var
  Reader: THtmlReader;
  Faces: TArray<TReportFace>;
  Lines: TList<TReportTextLine>;
  Pieces: TList<TReportHtmlPiece>;
  Spacing: Double;

  function SizeAs(ALookNumber: Integer): Double;
  begin
    Result := Reader.FLooks[ALookNumber].FontSize * (if Reader.FLooks[ALookNumber].Rise <> 0 then RaisedSize else 1);
  end;

  { of a letter, millimetres }
  function Advance(ALookNumber: Integer; ACode: Cardinal; out AFace: TReportFace): Double;
  begin
    AFace := AFonts.FaceFor(Faces[ALookNumber], ACode);
    Result := AFace.GlyphWidth(AFace.GlyphOf(ACode)) / 1000 * SizeAs(ALookNumber) * MmPerPoint;
  end;

  { the line high enough for the look; a raised letter needs no more than those beside it }
  procedure MakeRoom(var ALine: TReportTextLine; var ABelow: Double; ALookNumber: Integer);
  begin
    var Points := Reader.FLooks[ALookNumber].FontSize * MmPerPoint;
    var Face := Faces[ALookNumber];
    var Height := Face.LineHeight * Points * Spacing;
    var Above := Face.Ascent * Points + (Height - (Face.Ascent + Face.Descent) * Points) / 2;
    ALine.Ascent := Max(ALine.Ascent, Above);
    ABelow := Max(ABelow, Height - Above);
  end;

  procedure AddLetters(var ALine: TReportTextLine; const AText: string; ALookNumber: Integer; AIsNew: Boolean);
  begin
    var Position := 1;
    while Position <= Length(AText) do
    begin
      var Size: Integer;
      var Code := ReportCodeAt(AText, Position, Size);
      var Face: TReportFace;
      var Width := Advance(ALookNumber, Code, Face);
      if AIsNew or (ALine.Runs[High(ALine.Runs)].Face <> Face) then
      begin
        var Look := Reader.FLooks[ALookNumber];
        SetLength(ALine.Runs, Length(ALine.Runs) + 1);
        var Run := Default(TReportTextRun);
        Run.Face := Face;
        Run.FontSize := SizeAs(ALookNumber);
        Run.Color := Look.Color;
        Run.Fill := Look.Fill;
        Run.Underline := Look.Underline;
        Run.Strikeout := Look.Strikeout;
        Run.Link := Look.Link;
        Run.Rise := (if Look.Rise > 0 then RaisedBy else if Look.Rise < 0 then -LoweredBy else 0) * Look.FontSize * MmPerPoint;
        ALine.Runs[High(ALine.Runs)] := Run;
        AIsNew := False;
      end;
      var Last := High(ALine.Runs);
      ALine.Runs[Last].Text := ALine.Runs[Last].Text + Copy(AText, Position, Size);
      ALine.Runs[Last].Width := ALine.Runs[Last].Width + Width;
      ALine.Width := ALine.Width + Width;
      Inc(Position, Size);
    end;
  end;

  { the letters from AFirst, before AEnd }
  procedure AddLine(const AParagraph: TParagraph; AFirst, AEnd: Integer; AIsLast: Boolean);
  begin
    var Line := Default(TReportTextLine);
    var Below: Double := 0;
    Line.EndsParagraph := AIsLast;
    Line.HasAlign := AParagraph.HasAlign;
    Line.Align := AParagraph.Align;
    Line.Indent := AParagraph.Indent;
    Line.IsRule := AParagraph.IsRule;
    if AFirst = 1 then
    begin
      Line.Gap := AParagraph.Gap;
      if AParagraph.Mark <> '' then
      begin
        { the mark stands before the text, in the room of the list }
        var MarkLook := if AParagraph.Text = '' then AParagraph.Look else AParagraph.Looks[0];
        AddLetters(Line, AParagraph.Mark, MarkLook, True);
        for var I := 0 to High(Line.Runs) do
        begin
          Line.Runs[I].Underline := False;
          Line.Runs[I].Strikeout := False;
          Line.Runs[I].Fill := 0;
          Line.Runs[I].Link := '';
        end;
        var Room := Max(AParagraph.MarkRoom, Line.Width);
        Line.Runs[High(Line.Runs)].Width := Line.Runs[High(Line.Runs)].Width + Room - Line.Width;
        Line.Width := Room;
        Line.Indent := Max(Line.Indent - Room, 0);
      end;
    end;

    if AFirst >= AEnd then
      MakeRoom(Line, Below, AParagraph.Look);
    var Start := AFirst;
    while Start < AEnd do
    begin
      var Stop := Start + 1;
      while (Stop < AEnd) and (AParagraph.Looks[Stop - 1] = AParagraph.Looks[Start - 1]) do
        Inc(Stop);
      MakeRoom(Line, Below, AParagraph.Looks[Start - 1]);
      AddLetters(Line, Copy(AParagraph.Text, Start, Stop - Start), AParagraph.Looks[Start - 1], True);
      Start := Stop;
    end;
    Line.Height := Line.Ascent + Below;
    Lines.Add(Line);
  end;

  procedure AddPiece(const AText: string; ALookNumber: Integer);
  begin
    var Piece: TReportHtmlPiece;
    Piece.Text := AText;
    Piece.Look := Reader.FLooks[ALookNumber];
    Pieces.Add(Piece);
  end;

  procedure AddPieces(const AParagraph: TParagraph);
  begin
    if Pieces.Count > 0 then
    begin
      var Before := Pieces.Last;
      Before.Text := Before.Text + #10;
      Pieces[Pieces.Count - 1] := Before;
    end;
    if (AParagraph.Mark <> '') or (AParagraph.Text = '') then
      AddPiece(if AParagraph.Mark = '' then '' else AParagraph.Mark + ' ', AParagraph.Look);
    var Start := 1;
    while Start <= Length(AParagraph.Text) do
    begin
      var Stop := Start + 1;
      while (Stop <= Length(AParagraph.Text)) and (AParagraph.Looks[Stop - 1] = AParagraph.Looks[Start - 1]) do
        Inc(Stop);
      AddPiece(Copy(AParagraph.Text, Start, Stop - Start), AParagraph.Looks[Start - 1]);
      Start := Stop;
    end;
  end;

begin
  Result := Default(TReportTextLayout);
  Result.IsRich := True;
  APieces := nil;
  if ASource = '' then
    Exit;

  Spacing := if ALineSpacing > 0 then ALineSpacing else 1;
  Lines := nil;
  Pieces := nil;
  Reader := THtmlReader.Create(ASource, ALook);
  try
    Lines := TList<TReportTextLine>.Create;
    Pieces := TList<TReportHtmlPiece>.Create;
    Reader.Run;
    { smaller as a whole, whatever sizes its tags ask for }
    if AScale <> 1 then
    begin
      for var I := 0 to Reader.FLooks.Count - 1 do
      begin
        var Scaled := Reader.FLooks[I];
        Scaled.FontSize := Scaled.FontSize * AScale;
        Reader.FLooks[I] := Scaled;
      end;
      for var I := 0 to Reader.FParagraphs.Count - 1 do
      begin
        var Scaled := Reader.FParagraphs[I];
        Scaled.Gap := Scaled.Gap * AScale;
        Scaled.Indent := Scaled.Indent * AScale;
        Scaled.MarkRoom := Scaled.MarkRoom * AScale;
        Reader.FParagraphs[I] := Scaled;
      end;
    end;
    SetLength(Faces, Reader.FLooks.Count);
    for var I := 0 to High(Faces) do
      Faces[I] := AFonts.Face(Reader.FLooks[I].FontName, Reader.FLooks[I].Bold, Reader.FLooks[I].Italic);

    for var Paragraph in Reader.FParagraphs do
    begin
      AddPieces(Paragraph);
      var Text := Paragraph.Text;
      if (AWrap = wrNone) or (Text = '') then
      begin
        AddLine(Paragraph, 1, Length(Text) + 1, True);
        Continue;
      end;

      var Room := AWidth - Paragraph.Indent;
      var Start := 1;
      while Start <= Length(Text) do
      begin
        { as far as the width goes; back to the last place a line may end }
        var Position := Start;
        var Used: Double := 0;
        var BreakAt := 0;
        var Before: Cardinal := 0;
        while Position <= Length(Text) do
        begin
          var Size: Integer;
          var Code := ReportCodeAt(Text, Position, Size);
          if (Position > Start) and ReportCanBreak(Before, Code, AWrap) then
            BreakAt := Position;
          var Face: TReportFace;
          Used := Used + Advance(Paragraph.Looks[Position - 1], Code, Face);
          if (Used > Room + 0.001) and (Code <> 32) and (Position > Start) then
            Break;
          Before := Code;
          Inc(Position, Size);
        end;

        var NextStart := if Position > Length(Text) then Position else if BreakAt > Start then BreakAt else
          ReportForcedBreak(Text, Start, Position);
        var Stop := NextStart;
        while (Stop > Start) and (Text[Stop - 1] = ' ') do
          Dec(Stop);
        AddLine(Paragraph, Start, Stop, NextStart > Length(Text));
        Start := NextStart;
      end;
    end;

    Result.Lines := Lines.ToArray;
    APieces := Pieces.ToArray;
  finally
    Pieces.Free;
    Lines.Free;
    Reader.Free;
  end;
end;

end.
