unit Insight.TermFix;

(* The words a glossary says not to write (Insight.Terms) put right: what becomes of each, with the particle after it
  ('형은' -> '타입은', '본보기를' -> '템플릿을'), and why one is not to be changed without somebody's look. lumi terms
  fix, the IDE's correction list, its quick fixes and its form designer all work on this.

  A fix is made to be shown first. The ones with no doubt are what lumi terms fix makes, and the ones the list has
  checked; the others wait for a person. It holds the line as it was: on another line than that nothing is changed. *)

interface

{$REGION 'uses'}
uses
  SysUtils, Insight.Terms;
{$ENDREGION}

type
  { why a fix waits for a person }
  TTermDoubt = (
    { only when the word means that: no English beside the text says so }
    tdMeaning,
    { it may stand for either of several (a fix each) }
    tdChoice,
    { a source's string that is no resourcestring: it may be a value somewhere }
    tdLiteral,
    { a value: compared, looked for, a key, kept in the data (Detail: what) }
    tdValue,
    { the text has the right word too: they may be two different things }
    tdBoth,
    { the particle after it is not known to fit }
    tdParticle,
    { the text would be found again }
    tdAgain
  );
  TTermDoubts = set of TTermDoubt;

  TTermFix = record
    FileName: string;
    { from 1; the word's place in its line }
    Line, Column: Integer;
    { the word with the particle that changes with it, and what stands there after }
    OldText, NewText: string;
    { the line as it was }
    LineText: string;
    Found, Use, English, Note: string;
    { Unit.Name, a .lang file's key, Button1.Caption; '' none }
    Place: string;
    Kind: TTermTextKind;
    { a form's }
    Component, Prop: string;
    { the text the word is in, without its quotes }
    Whole: string;
    { the glossary is sure of the word (an error of lumi terms check) }
    Sure: Boolean;
    Doubts: TTermDoubts;
    { tdValue: =, case, SQL, Pos, Choices ... }
    Detail: string;
    { what is told of the word: TTermFinding.Message }
    Message: string;
    { nothing speaks against it }
    function IsClear: Boolean;
    { the line with this fix made }
    function NewLine: string;
    { the doubts by name: meaning, choice, literal, value, both, particle, again }
    function Reasons: TArray<string>;
  end;

const
  TermDoubtNames: array[TTermDoubt] of string = ('meaning', 'choice', 'literal', 'value', 'both', 'particle', 'again');

{ the fixes of a file's text, by line and column; several at one place when the word may stand for either.
  APersonal (nil: none): the words its owner does not want checked }
function TermFixes(const AFileName, ASource: string; AGlossary: TGlossary; APersonal: TGlossary = nil): TArray<TTermFix>;
{ the forms' texts that the code of ASources (Pascal) uses as values: in doubt from here on. A list's text is one when the code
  has it at all, another when it is compared or looked for }
procedure DoubtValues(var AFixes: TArray<TTermFix>; const ASources: TArray<string>);
{ AFixes made in ASource, each where its line is still what it was; ADone: the ones made. Two at one place: neither }
function ApplyTermFixes(const ASource: string; const AFixes: TArray<TTermFix>; out ADone: TArray<Boolean>): string;
{ the particle after the word that ends before AAfter in AText, fitted to AUse in its place: AOld, AApart characters on (a
  closing quote), becomes ANew ('' no particle there). False: which one fits is not known }
function FitParticle(const AText: string; AAfter: Integer; const AUse: string; out AApart: Integer; out AOld, ANew: string): Boolean;
{ ASource with the texts of ALine (from 1) not to be checked: a comment after it, on a line of its own above when it has one.
  False: no comment can stand there (a text of several lines, a .lang file) }
function IgnoredHere(const AFileName, ASource: string; ALine: Integer; out AText: string): Boolean;

{ a file's text and whether it begins with a byte order mark; False: it is not UTF-8, to be left alone }
function LoadSource(const AFileName: string; out AText: string; out AHasMark: Boolean): Boolean;
{ written back with its mark, its line ends as AText has them }
procedure SaveSource(const AFileName, AText: string; AHasMark: Boolean);

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.AtomicFile, System.Hangul, System.Generics.Collections;
{$ENDREGION}

function TTermFix.IsClear: Boolean;
begin
  Result := Sure and (Doubts = []);
end;

function TTermFix.NewLine: string;
begin
  Result := Copy(LineText, 1, Column - 1) + NewText + Copy(LineText, Column + Length(OldText), MaxInt);
end;

function TTermFix.Reasons: TArray<string>;
begin
  Result := nil;
  for var Doubt := Low(TTermDoubt) to High(TTermDoubt) do
    if Doubt in Doubts then
      Result := Result + [TermDoubtNames[Doubt]];
end;

{ ---- the particle ---- }

{ one that has two forms: 을 and 를 }
function IsPaired(const AParticle: string): Boolean;
begin
  Result := JosaOf('가', AParticle) <> JosaOf('각', AParticle);
end;

function FitParticle(const AText: string; AAfter: Integer; const AUse: string; out AApart: Integer; out AOld, ANew: string): Boolean;

  function RunAt(APlace: Integer): string;
  begin
    var Stop := APlace;
    while (Stop <= Length(AText)) and IsHangul(AText[Stop]) do
      Inc(Stop);
    Result := Copy(AText, APlace, Stop - APlace);
  end;

const
  Closers = ')]}>"''』」》〉›»”’';
begin
  AApart := 0;
  AOld := RunAt(AAfter);
  ANew := AOld;
  if AOld <> '' then
  begin
    if not IsPaired(AOld) then
      Exit(True);
    { 을(를): right after any word }
    for var Other in [JosaOf('가', AOld), JosaOf('각', AOld)] do
      if Copy(AText, AAfter + Length(AOld), Length(Other) + 2) = '(' + Other + ')' then
        Exit(True);
    ANew := JosaOf(AUse, AOld);
    Exit(JongseongOf(AUse) <> jsUnknown);
  end;

  { "형"은; 판(&P)을, 판(v2)을: the particle is the word's, seldom the one's in the brackets }
  var Place := AAfter;
  var InBrackets := '';
  if Copy(AText, Place, 1) = '(' then
  begin
    var Close := Pos(')', AText, Place);
    if Close = 0 then
      Exit(True);
    InBrackets := Copy(AText, Place + 1, Close - Place - 1);
    Place := Close + 1;
  end
  else
    while (Place <= Length(AText)) and (Pos(AText[Place], Closers) > 0) do
      Inc(Place);
  if Place = AAfter then
    Exit(True);
  var Run := RunAt(Place);
  if (Run = '') or not IsPaired(Run) then
    Exit(True);
  { 판(을)를 is written for both }
  if (InBrackets <> '') and IsPaired(InBrackets) then
    Exit(True);
  var Fitted := JosaOf(AUse, Run);
  if Fitted = Run then
    Exit(JongseongOf(AUse) <> jsUnknown);
  if (InBrackets <> '') and not InBrackets.StartsWith('&') then
    Exit(False);
  AApart := Place - AAfter;
  AOld := Run;
  ANew := Fitted;
  Result := True;
end;

{ ---- the fixes ---- }

{ AText as it is written inside the quotes of its file }
function Written(const AText: string; AKind: TTermTextKind): string;
begin
  case AKind of
    ttLiteral, ttResource: Result := AText.Replace('''', '''''');
    ttForm, ttFormList, ttFormValue: Result := AText.Replace('\', '\\').Replace('"', '\"');
  else
    Result := AText;
  end;
end;

function WithoutQuotes(const AText: string; AKind: TTermTextKind): string;
begin
  Result := Trim(AText);
  if (Length(Result) >= 2) and (Result[1] = Result[Length(Result)]) and CharInSet(Result[1], ['''', '"']) then
    Result := Copy(Result, 2, Length(Result) - 2);
  if AKind in [ttLiteral, ttResource] then
    Result := Result.Replace('''''', '''')
  else if AKind <> ttLanguage then
    Result := Result.Replace('""', '"');
end;

function TermFixes(const AFileName, ASource: string; AGlossary: TGlossary; APersonal: TGlossary): TArray<TTermFix>;
begin
  Result := nil;
  if AGlossary = nil then
    Exit;
  var Lines := ASource.Split([#10]);
  for var Text in TermTexts(AFileName, ASource) do
  begin
    if Text.Ignored or (Text.Line > Length(Lines)) then
      Continue;
    for var Finding in AGlossary.Check(Text.Text, Text.English, APersonal) do
    begin
      var Fix := Default(TTermFix);
      Fix.FileName := AFileName;
      Fix.Line := Text.Line;
      Fix.Column := Text.Column + Finding.Column - 1;
      Fix.LineText := Lines[Text.Line - 1].TrimRight([#13]);
      { the place has to be the word's }
      if Copy(Fix.LineText, Fix.Column, Length(Finding.Found)) <> Finding.Found then
        Continue;
      Fix.Found := Finding.Found;
      Fix.English := Finding.English;
      Fix.Note := Finding.Note;
      Fix.Message := Finding.Message;
      Fix.Kind := Text.Kind;
      Fix.Component := Text.Component;
      Fix.Prop := Text.Prop;
      Fix.Place := if Text.Component <> '' then Text.Component + '.' + Text.Prop else Text.Key;
      Fix.Whole := WithoutQuotes(Text.Text, Text.Kind);
      Fix.Sure := Finding.Sure;
      if not Finding.Sure then
        Include(Fix.Doubts, tdMeaning);
      if Length(Finding.Choices) > 1 then
        Include(Fix.Doubts, tdChoice);
      if Text.Kind = ttLiteral then
        Include(Fix.Doubts, tdLiteral);
      if (Text.UsedAs <> '') or (Text.Kind = ttFormValue) then
      begin
        Include(Fix.Doubts, tdValue);
        Fix.Detail := if Text.UsedAs <> '' then Text.UsedAs else Text.Prop;
      end;

      for var Choice in Finding.Choices do
      begin
        var Item := Fix;
        Item.Use := Choice;
        var OldParticle, NewParticle: string;
        var Apart: Integer;
        if not FitParticle(Text.Text, Finding.Column + Length(Finding.Found), Choice, Apart, OldParticle, NewParticle) then
          Include(Item.Doubts, tdParticle);
        { what is between them as the file has it }
        Item.OldText := Copy(Fix.LineText, Fix.Column, Length(Finding.Found) + Apart + Length(OldParticle));
        Item.NewText := Written(Choice, Text.Kind) + Copy(Item.OldText, Length(Finding.Found) + 1, Apart) + NewParticle;
        if WordPosition(Text.Text, Choice, 1) > 0 then
          Include(Item.Doubts, tdBoth);

        var After := Copy(Text.Text, 1, Finding.Column - 1) + Item.NewText +
          Copy(Text.Text, Finding.Column + Length(Item.OldText), MaxInt);
        for var Again in AGlossary.Check(After, Text.English, APersonal) do
          if (Again.Column < Finding.Column + Length(Item.NewText)) and (Again.Column + Length(Again.Found) > Finding.Column) then
            Include(Item.Doubts, tdAgain);
        Result := Result + [Item];
      end;
    end;
  end;
end;

procedure DoubtValues(var AFixes: TArray<TTermFix>; const ASources: TArray<string>);
begin
  var Compared := TDictionary<string, Boolean>.Create;
  try
    for var Source in ASources do
    begin
      for var Text in ValueStrings(Source, True) do
        if not Compared.ContainsKey(Text) then
          Compared.Add(Text, False);
      for var Text in ValueStrings(Source, False) do
        Compared.AddOrSetValue(Text, True);
    end;
    for var I := 0 to High(AFixes) do
    begin
      var IsCompared: Boolean;
      if not (AFixes[I].Kind in [ttForm, ttFormList]) or not Compared.TryGetValue(AFixes[I].Whole, IsCompared) then
        Continue;
      if not IsCompared and (AFixes[I].Kind = ttForm) then
        Continue;
      Include(AFixes[I].Doubts, tdValue);
      AFixes[I].Detail := '''' + AFixes[I].Whole + '''';
    end;
  finally
    Compared.Free;
  end;
end;

function ApplyTermFixes(const ASource: string; const AFixes: TArray<TTermFix>; out ADone: TArray<Boolean>): string;
begin
  ADone := nil;
  SetLength(ADone, Length(AFixes));
  var Lines := ASource.Split([#10]);
  for var I := 0 to High(AFixes) do
  begin
    ADone[I] := (AFixes[I].Line >= 1) and (AFixes[I].Line <= Length(Lines)) and
      (Lines[AFixes[I].Line - 1].TrimRight([#13]) = AFixes[I].LineText);
    for var J := 0 to High(AFixes) do
      if (I <> J) and (AFixes[I].Line = AFixes[J].Line) and (AFixes[I].Column < AFixes[J].Column + Length(AFixes[J].OldText)) and
        (AFixes[J].Column < AFixes[I].Column + Length(AFixes[I].OldText)) then
        ADone[I] := False;
  end;

  for var I := 0 to High(AFixes) do
  begin
    if not ADone[I] then
      Continue;
    { the ones made before it in the line have moved it }
    var Column := AFixes[I].Column;
    for var J := 0 to I - 1 do
      if ADone[J] and (AFixes[J].Line = AFixes[I].Line) and (AFixes[J].Column < AFixes[I].Column) then
        Column := Column + Length(AFixes[J].NewText) - Length(AFixes[J].OldText);
    var Text := Lines[AFixes[I].Line - 1];
    Lines[AFixes[I].Line - 1] := Copy(Text, 1, Column - 1) + AFixes[I].NewText +
      Copy(Text, Column + Length(AFixes[I].OldText), MaxInt);
  end;
  Result := string.Join(#10, Lines);
end;

function IgnoredHere(const AFileName, ASource: string; ALine: Integer; out AText: string): Boolean;
const
  Mark = '// lumi:ignore LUMI4100';
begin
  AText := ASource;
  var Lines := ASource.Split([#10]);
  if SameText(ExtractFileExt(AFileName), '.lang') or (ALine < 1) or (ALine > Length(Lines)) then
    Exit(False);
  var Line := Lines[ALine - 1].TrimRight([#13]);
  var LineEnd := Copy(Lines[ALine - 1], Length(Line) + 1, 1);
  var IsAbove := Line.Contains('//');
  if IsAbove then
    Lines[ALine - 1] := Copy(Line, 1, Length(Line) - Length(TrimLeft(Line))) + Mark + LineEnd + #10 + Lines[ALine - 1]
  else
    Lines[ALine - 1] := Line + ' ' + Mark + LineEnd;
  var Marked := string.Join(#10, Lines);

  { the texts are to be what they were, those of the line alone not checked }
  var Before := TermTexts(AFileName, ASource);
  var After := TermTexts(AFileName, Marked);
  Result := Length(Before) = Length(After);
  for var I := 0 to High(Before) do
    Result := Result and (Before[I].Text = After[I].Text) and
      (After[I].Ignored = (Before[I].Ignored or (Before[I].Line = ALine)));
  if Result then
    AText := Marked;
end;

{ ---- files ---- }

function LoadSource(const AFileName: string; out AText: string; out AHasMark: Boolean): Boolean;
begin
  var Bytes := TFile.ReadAllBytes(AFileName);
  AHasMark := (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF);
  if AHasMark then
    Bytes := Copy(Bytes, 3, Length(Bytes) - 3);
  AText := TEncoding.UTF8.GetString(Bytes);
  { what is not UTF-8 does not come back as it was }
  var Back := TEncoding.UTF8.GetBytes(AText);
  Result := (Length(Back) = Length(Bytes)) and ((Bytes = nil) or CompareMem(@Back[0], @Bytes[0], Length(Bytes)));
end;

procedure SaveSource(const AFileName, AText: string; AHasMark: Boolean);
begin
  TAtomicFile.WriteAllBytes(AFileName, (if AHasMark then TBytes.Create($EF, $BB, $BF) else nil) + TEncoding.UTF8.GetBytes(AText));
end;

end.
