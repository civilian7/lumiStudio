unit Insight.Terms;

(* The words of a program's Korean screens: a glossary (terms.ko.json) says which word stands for an English one and
  which not to write. lumi terms, the IDE's editor, its language editor and the open API (terms.find, terms.check) all ask here.

  A file's glossary is the terms.ko.json of its folder or of the nearest folder above it that has one:

    {"terms": [{"en": ["type"], "use": "타입", "also": ["형식"], "avoid": ["형"], "note": "..."}]}

  avoid: whole words, a particle may follow (판, 판을, 판입니다 - not 출판). A word to avoid is sure when the English
  text has one of "en", or the entry has no "en"; without the English beside it, it is only likely. A text that has the
  right word or one of "also" where the word to avoid is found keeps the finding: they may be two different words.

  A terminology list of others (Microsoft's TBX file, lumi terms import) is a reference beside it, never the judge: it
  shows how a word is written elsewhere, and where it takes the English word over and the text does not. *)

interface

{$REGION 'uses'}
uses
  SysUtils, Classes, System.Generics.Collections;
{$ENDREGION}

type
  ETerms = class(Exception);

  TTermEntry = record
    English, Also, Avoid: TArray<string>;
    Use, Note: string;
  end;

  TTermFinding = record
    { from 1, in the text checked }
    Column: Integer;
    { the word found, what to write, the English word it is for ('' any) }
    Found, Use, English, Note: string;
    { False: only when the word means that (no English to tell) }
    Sure: Boolean;
    function Message: string;
  end;

  TGlossary = class
  private
    FFileName: string;
    FEntries: TArray<TTermEntry>;
  public
    constructor Create(const AFileName: string);
    { what is not to be written in AText; AEnglish: the same text in English ('' not known) }
    function Check(const AText, AEnglish: string): TArray<TTermFinding>;
    { the entries that have AWord: English or Korean, whole or a part of theirs }
    function Find(const AWord: string): TArray<TTermEntry>;
    { the entry of an English word, -1 none }
    function IndexOfEnglish(const AWord: string): Integer;
    property FileName: string read FFileName;
    property Entries: TArray<TTermEntry> read FEntries;
  end;

  TReferenceTerm = record
    English, Korean, Definition: string;
  end;

  TTermReference = class
  private
    FTerms: TArray<TReferenceTerm>;
    { an English word the list takes over as it sounds: how it writes it }
    FLoans: TDictionary<string, string>;
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    { AWord's terms: the same English or Korean, without them the ones that begin with it (AMost at most) }
    function Find(const AWord: string; AMost: Integer): TArray<TReferenceTerm>;
    { the English words the list writes as they sound and AText does not; not the ones AGlossary (nil: none) has }
    function Check(const AText, AEnglish: string; AGlossary: TGlossary): TArray<TTermFinding>;
  end;

  { a text of the screen in a file }
  TTermText = record
    Line, Column: Integer;
    { Unit.Name of a resourcestring or a .lang file's key, '' none }
    Key, Text, English: string;
  end;

{ the glossary for files in AFolder (nil: none above it either); kept, read again when its file changes }
function GlossaryOf(const AFolder: string): TGlossary;
{ the glossary in a file; kept likewise }
function GlossaryIn(const AFileName: string): TGlossary;
{ the Korean texts of a Pascal source or a Korean .lang file (ASource: what it holds now), with their English from the
  .lang files beside it }
function TermTexts(const AFileName, ASource: string): TArray<TTermText>;
{ a file TermTexts reads }
function HasTermTexts(const AFileName: string): Boolean;

{ where the reference list is kept: %LOCALAPPDATA%\Lumi\terms\reference.ko.tsv }
function ReferenceFileName: string;
{ a TBX file (Microsoft's: learn.microsoft.com/globalization/reference/microsoft-terminology) made into the reference
  list: how many terms it has }
function ImportReference(const ATbxFile, AFileName: string): Integer;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Json, Insight.Lexer;
{$ENDREGION}

const
  GlossaryName = 'terms.ko.json';
  { what may follow a word: longer ones first does not matter, each has to end the word }
  Particles = '|은|는|이|가|을|를|의|에|에서|에게|로|으로|와|과|도|만|부터|까지|마다|보다|처럼|나|이나|란|이란|라|이라|' +
    '입니다|인|이며|이다|이고|이면|들|들을|들이|들의|별|용|하기|하고|한|할|하는|합니다|했습니다|했다|된|되는|됩니다|';

type
  TEnglishTexts = class
    Signature: string;
    Texts: TDictionary<string, string>;
    constructor Create;
    destructor Destroy; override;
  end;

  TKeptGlossary = class
    Age: TDateTime;
    Glossary: TGlossary;
    destructor Destroy; override;
  end;

var
  Glossaries: TObjectDictionary<string, TKeptGlossary>;
  EnglishOfFolder: TObjectDictionary<string, TEnglishTexts>;

constructor TEnglishTexts.Create;
begin
  inherited Create;
  Texts := TDictionary<string, string>.Create;
end;

destructor TEnglishTexts.Destroy;
begin
  Texts.Free;
  inherited Destroy;
end;

destructor TKeptGlossary.Destroy;
begin
  Glossary.Free;
  inherited Destroy;
end;

function IsHangul(ALetter: Char): Boolean;
begin
  Result := (ALetter >= #$AC00) and (ALetter <= #$D7A3);
end;

function HasHangul(const AText: string): Boolean;
begin
  for var Letter in AText do
    if IsHangul(Letter) then
      Exit(True);
  Result := False;
end;

function IsLatin(ALetter: Char): Boolean;
begin
  Result := ((ALetter >= 'a') and (ALetter <= 'z')) or ((ALetter >= 'A') and (ALetter <= 'Z'));
end;

{ where AWord is in AText as a word of its own, from AFrom on; 0 nowhere }
function WordPosition(const AText, AWord: string; AFrom: Integer): Integer;
begin
  Result := Pos(AWord, AText, AFrom);
  while Result > 0 do
  begin
    var Last := Result + Length(AWord);
    var Stop := Last;
    while (Stop <= Length(AText)) and IsHangul(AText[Stop]) do
      Inc(Stop);
    if ((Result = 1) or not (IsHangul(AText[Result - 1]) or IsLatin(AText[Result - 1]))) and
      ((Stop = Last) or Particles.Contains('|' + Copy(AText, Last, Stop - Last) + '|')) then
      Exit;
    Result := Pos(AWord, AText, Result + 1);
  end;
end;

{ AEnglish has AWord, in any case, as a word (its plural too) }
function HasEnglish(const AEnglish, AWord: string): Boolean;
begin
  var Text := LowerCase(AEnglish.Replace('&', ''));
  var Word := LowerCase(AWord);
  var Found := Pos(Word, Text);
  while Found > 0 do
  begin
    var Next := Found + Length(Word);
    if (Next <= Length(Text)) and (Text[Next] = 's') then
      Inc(Next);
    if ((Found = 1) or not IsLatin(Text[Found - 1])) and ((Next > Length(Text)) or not IsLatin(Text[Next])) then
      Exit(True);
    Found := Pos(Word, Text, Found + 1);
  end;
  Result := False;
end;

{ ---- the glossary ---- }

function TTermFinding.Message: string;
begin
  Result := Format('"%s": %s"%s"', [Found, if Sure then 'the glossary has ' else 'if it means ' + English + ', the glossary has ', Use]);
  if Sure and (English <> '') then
    Result := Result + ' for ' + English;
  if Note <> '' then
    Result := Result + ' (' + Note + ')';
end;

function TextsOf(AObject: TJsonObject; const AName: string): TArray<string>;
begin
  Result := nil;
  if AObject.Types[AName] <> jdtArray then
    Exit;
  var Items := AObject.A[AName];
  for var I := 0 to Items.Count - 1 do
    Result := Result + [Items.S[I]];
end;

constructor TGlossary.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
  var Document := ParseJsonObject(TFile.ReadAllText(AFileName, TEncoding.UTF8));
  if Document = nil then
    raise ETerms.CreateFmt('not a glossary: %s', [AFileName]);
  try
    var Items := Document.A['terms'];
    for var I := 0 to Items.Count - 1 do
    begin
      var Entry := Default(TTermEntry);
      Entry.English := TextsOf(Items.O[I], 'en');
      Entry.Also := TextsOf(Items.O[I], 'also');
      Entry.Avoid := TextsOf(Items.O[I], 'avoid');
      Entry.Use := Items.O[I].S['use'];
      Entry.Note := Items.O[I].S['note'];
      if Entry.Use = '' then
        raise ETerms.CreateFmt('%s: the entry %d has no "use"', [AFileName, I + 1]);
      FEntries := FEntries + [Entry];
    end;
  finally
    Document.Free;
  end;
end;

function TGlossary.Check(const AText, AEnglish: string): TArray<TTermFinding>;
begin
  Result := nil;
  if not HasHangul(AText) then
    Exit;

  for var Entry in FEntries do
  begin
    var Matched := '';
    for var Word in Entry.English do
      if (Matched = '') and HasEnglish(AEnglish, Word) then
        Matched := Word;
    { the English is there and is about something else }
    if (AEnglish <> '') and (Entry.English <> nil) and (Matched = '') then
      Continue;

    for var Avoided in Entry.Avoid do
    begin
      var Known := False;
      for var Other in Entry.Also do
        Known := Known or (Other = Avoided);
      if Known then
        Continue;
      var Place := WordPosition(AText, Avoided, 1);
      while Place > 0 do
      begin
        var Finding := Default(TTermFinding);
        Finding.Column := Place;
        Finding.Found := Avoided;
        Finding.Use := Entry.Use;
        Finding.Note := Entry.Note;
        Finding.Sure := (Matched <> '') or (Entry.English = nil);
        Finding.English := if Matched <> '' then Matched else string.Join('/', Entry.English);
        { one word, one finding: the first sure one }
        var Same := -1;
        for var I := 0 to High(Result) do
          if (Result[I].Column < Place + Length(Avoided)) and (Place < Result[I].Column + Length(Result[I].Found)) then
            Same := I;
        if Same < 0 then
          Result := Result + [Finding]
        else if (Finding.Sure and not Result[Same].Sure) or
          ((Finding.Sure = Result[Same].Sure) and (Length(Avoided) > Length(Result[Same].Found))) then
          Result[Same] := Finding
        { it may stand for either }
        else if not Finding.Sure and not Result[Same].Sure and (Finding.Found = Result[Same].Found) and
          (Finding.Use <> Result[Same].Use) then
        begin
          Result[Same].Use := Result[Same].Use + '" or "' + Finding.Use;
          Result[Same].English := Result[Same].English + ' or ' + Finding.English;
        end;
        Place := WordPosition(AText, Avoided, Place + Length(Avoided));
      end;
    end;
  end;
end;

function TGlossary.Find(const AWord: string): TArray<TTermEntry>;
begin
  Result := nil;
  var Wanted := LowerCase(Trim(AWord));
  if Wanted = '' then
    Exit;
  var Partly: TArray<TTermEntry> := nil;
  for var Entry in FEntries do
  begin
    var Words := Entry.English + [Entry.Use] + Entry.Also + Entry.Avoid;
    var Whole := False;
    var Part := False;
    for var Word in Words do
    begin
      Whole := Whole or SameText(Word, Wanted);
      Part := Part or LowerCase(Word).Contains(Wanted);
    end;
    if Whole then
      Result := Result + [Entry]
    else if Part then
      Partly := Partly + [Entry];
  end;
  Result := Result + Partly;
end;

function TGlossary.IndexOfEnglish(const AWord: string): Integer;
begin
  for var I := 0 to High(FEntries) do
    for var Word in FEntries[I].English do
      if SameText(Word, AWord) then
        Exit(I);
  Result := -1;
end;

function GlossaryIn(const AFileName: string): TGlossary;
begin
  var Age: TDateTime;
  if not FileAge(AFileName, Age) then
    Exit(nil);
  var Kept: TKeptGlossary;
  var Key := LowerCase(AFileName);
  if Glossaries.TryGetValue(Key, Kept) and (Kept.Age = Age) then
    Exit(Kept.Glossary);
  Kept := TKeptGlossary.Create;
  Kept.Age := Age;
  try
    Kept.Glossary := TGlossary.Create(AFileName);
  except
    Kept.Free;
    raise;
  end;
  Glossaries.AddOrSetValue(Key, Kept);
  Result := Kept.Glossary;
end;

function GlossaryOf(const AFolder: string): TGlossary;
begin
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  while Folder <> '' do
  begin
    var Name := IncludeTrailingPathDelimiter(Folder) + GlossaryName;
    if FileExists(Name) then
      Exit(GlossaryIn(Name));
    var Parent := ExtractFileDir(Folder);
    if Parent = Folder then
      Break;
    Folder := Parent;
  end;
  Result := nil;
end;

{ ---- the texts of a file ---- }

{ a .lang file's language: ko.lang, ko\ide.lang }
function LanguageOfFile(const AFileName: string): string;
begin
  Result := LowerCase(ChangeFileExt(ExtractFileName(AFileName), ''));
  var Folder := LowerCase(ExtractFileName(ExtractFileDir(AFileName)));
  if (Length(Result) <> 2) and (Length(Folder) = 2) then
    Result := Folder;
end;

function IsPascal(const AFileName: string): Boolean;
begin
  Result := '|.pas|.fpr|.dpr|.lpr|.pp|'.Contains('|' + LowerCase(ExtractFileExt(AFileName)) + '|');
end;

function HasTermTexts(const AFileName: string): Boolean;
begin
  Result := IsPascal(AFileName) or (SameText(ExtractFileExt(AFileName), '.lang') and (LanguageOfFile(AFileName) = 'ko'));
end;

{ a .lang file's line: its key and text }
function LanguageLine(const ALine: string; out AKey, AText: string): Boolean;
begin
  var Equal := Pos('=', ALine);
  Result := (Equal > 1) and not (ALine[1] in ['#', ';', '@', #$FEFF]);
  if not Result then
    Exit;
  AKey := Copy(ALine, 1, Equal - 1);
  AText := Copy(ALine, Equal + 1, MaxInt);
end;

function EnglishFiles(const AFolder: string): TArray<string>;
begin
  Result := nil;
  for var Name in ['lang\en.lang', 'lang\ui\en.lang'] do
    if FileExists(AFolder + Name) then
      Result := Result + [AFolder + Name];
  if DirectoryExists(AFolder + 'data\lang\en') then
    Result := Result + TDirectory.GetFiles(AFolder + 'data\lang\en', '*.lang');
end;

{ the English texts beside a file: of its folder or the nearest above it that has some }
function EnglishBeside(const AFileName: string): TDictionary<string, string>;
begin
  Result := nil;
  var Folder := ExtractFilePath(ExpandFileName(AFileName));
  var Files: TArray<string> := nil;
  while True do
  begin
    Files := EnglishFiles(Folder);
    if Files <> nil then
      Break;
    var Parent := ExtractFilePath(ExcludeTrailingPathDelimiter(Folder));
    if Parent = Folder then
      Break;
    Folder := Parent;
  end;
  if Files = nil then
    Exit;

  var Signature := '';
  for var Name in Files do
  begin
    var Age: TDateTime := 0;
    FileAge(Name, Age);
    Signature := Signature + Name + FloatToStr(Age) + '|';
  end;
  var Kept: TEnglishTexts;
  if EnglishOfFolder.TryGetValue(LowerCase(Folder), Kept) and (Kept.Signature = Signature) then
    Exit(Kept.Texts);

  Kept := TEnglishTexts.Create;
  Kept.Signature := Signature;
  EnglishOfFolder.AddOrSetValue(LowerCase(Folder), Kept);
  for var Name in Files do
    for var Line in TFile.ReadAllLines(Name, TEncoding.UTF8) do
    begin
      var Key, Text: string;
      if LanguageLine(Line, Key, Text) then
        Kept.Texts.AddOrSetValue(Key, Text);
    end;
  Result := Kept.Texts;
end;

function PascalTexts(const ASource: string): TArray<TTermText>;
begin
  Result := nil;
  var Tokens := Tokenize(ASource);
  var UnitName_ := '';
  var InResources := False;
  var Key := '';
  for var I := 0 to High(Tokens) do
  begin
    var Token := Tokens[I];
    if Token.IsWord('unit') and (UnitName_ = '') then
    begin
      { a name with dots is a token each }
      var Next := I + 1;
      while (Next <= High(Tokens)) and not Tokens[Next].IsWord(';') do
      begin
        UnitName_ := UnitName_ + Tokens[Next].Text;
        Inc(Next);
      end;
    end
    else if Token.IsWord('resourcestring') then
      InResources := True
    else if Token.IsWord(';') then
      Key := ''
    else if (Token.Kind = tkIdentifier) and InResources then
    begin
      if (I < High(Tokens)) and Tokens[I + 1].IsWord('=') then
        Key := UnitName_ + '.' + Token.Text
      else if Key = '' then
        InResources := False;
    end
    else if (Token.Kind = tkString) and HasHangul(Token.Text) then
    begin
      { a string of several lines: each on its own }
      var Lines := Token.Text.Replace(#13, '').Split([#10]);
      for var Row := 0 to High(Lines) do
      begin
        var Item := Default(TTermText);
        Item.Line := Token.Line + Row;
        Item.Column := if Row = 0 then Token.Column else 1;
        Item.Key := Key;
        Item.Text := Lines[Row];
        if HasHangul(Item.Text) then
          Result := Result + [Item];
      end;
    end;
  end;
end;

function TermTexts(const AFileName, ASource: string): TArray<TTermText>;
begin
  Result := nil;
  if not HasTermTexts(AFileName) then
    Exit;
  if IsPascal(AFileName) then
    Result := PascalTexts(ASource)
  else
  begin
    var Lines := ASource.Replace(#13, '').Split([#10]);
    for var I := 0 to High(Lines) do
    begin
      var Item := Default(TTermText);
      if not LanguageLine(Lines[I], Item.Key, Item.Text) or not HasHangul(Item.Text) then
        Continue;
      Item.Line := I + 1;
      Item.Column := Length(Item.Key) + 2;
      Result := Result + [Item];
    end;
  end;
  if Result = nil then
    Exit;
  var English := EnglishBeside(AFileName);
  if English = nil then
    Exit;
  for var I := 0 to High(Result) do
    if Result[I].Key <> '' then
      English.TryGetValue(Result[I].Key, Result[I].English);
end;

{ ---- the reference list ---- }

function ReferenceFileName: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\terms\reference.ko.tsv';
end;

{ the consonants of an English word as Korean hears them (l r, f p, v b ... one each) }
function EnglishSound(const AWord: string): string;
const
  Letters = 'bcdfgjklmnpqrstvxz';
  Sounds = 'pktpkjkrmnpkrstpkj';
begin
  Result := '';
  for var Letter in LowerCase(AWord).Replace('ch', 'j').Replace('ph', 'f') do
  begin
    var Place := Pos(Letter, Letters);
    if (Place > 0) and ((Result = '') or (Result[Length(Result)] <> Sounds[Place])) then
      Result := Result + Sounds[Place];
  end;
end;

function KoreanSound(const AWord: string): string;
const
  { the first consonant: ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ }
  First = 'kknttrmppss jjjktp ';
begin
  Result := '';
  for var Letter in AWord do
  begin
    if not IsHangul(Letter) then
      Continue;
    var Code := Ord(Letter) - $AC00;
    var Sounds: string := First[Code div 588 + 1];
    case Code mod 28 of
      1: Sounds := Sounds + 'k';
      4: Sounds := Sounds + 'n';
      7, 25: Sounds := Sounds + 't';
      8: Sounds := Sounds + 'r';
      16: Sounds := Sounds + 'm';
      17: Sounds := Sounds + 'p';
      19: Sounds := Sounds + 's';
      21: Sounds := Sounds + 'n';
    end;
    for var Sound in Sounds do
      if (Sound <> ' ') and ((Result = '') or (Result[Length(Result)] <> Sound)) then
        Result := Result + Sound;
  end;
end;

{ AKorean is AEnglish as it sounds, not a translation: most of the consonants in the same order }
function IsLoan(const AEnglish, AKorean: string): Boolean;
begin
  var Count := 0;
  for var Letter in AKorean do
    if IsHangul(Letter) then
      Inc(Count)
    else if Letter <> ' ' then
      Exit(False);
  var English := EnglishSound(AEnglish);
  var Korean := KoreanSound(AKorean);
  if (Count < 2) or (Length(English) < 2) or (Korean = '') then
    Exit(False);
  { the longest run of common letters, in order }
  var Row: TArray<Integer> := nil;
  SetLength(Row, Length(Korean) + 1);
  for var I := 1 to Length(English) do
  begin
    var Corner := 0;
    for var J := 1 to Length(Korean) do
    begin
      var Above := Row[J];
      if English[I] = Korean[J] then
        Row[J] := Corner + 1
      else if Row[J - 1] > Row[J] then
        Row[J] := Row[J - 1];
      Corner := Above;
    end;
  end;
  Result := 8 * Row[Length(Korean)] >= 3 * (Length(English) + Length(Korean));
end;

constructor TTermReference.Create(const AFileName: string);
begin
  inherited Create;
  FLoans := TDictionary<string, string>.Create;
  var Lines := TFile.ReadAllLines(AFileName, TEncoding.UTF8);
  SetLength(FTerms, Length(Lines));
  var Count := 0;
  for var Line in Lines do
  begin
    var Parts := Line.Split([#9]);
    if Length(Parts) < 2 then
      Continue;
    FTerms[Count].English := Parts[0];
    FTerms[Count].Korean := Parts[1];
    if Length(Parts) > 2 then
      FTerms[Count].Definition := Parts[2];
    var Word := LowerCase(Parts[0]);
    var IsWord := Length(Word) >= 4;
    for var Letter in Word do
      IsWord := IsWord and IsLatin(Letter);
    IsWord := IsWord and not Parts[1].EndsWith('하다');
    if IsWord and not FLoans.ContainsKey(Word) and IsLoan(Word, Parts[1]) then
      FLoans.Add(Word, Parts[1]);
    Inc(Count);
  end;
  SetLength(FTerms, Count);
end;

destructor TTermReference.Destroy;
begin
  FLoans.Free;
  inherited Destroy;
end;

function TTermReference.Find(const AWord: string; AMost: Integer): TArray<TReferenceTerm>;
begin
  Result := nil;
  var Wanted := Trim(AWord);
  if Wanted = '' then
    Exit;
  for var Term in FTerms do
    if (Length(Result) < AMost) and (SameText(Term.English, Wanted) or (Term.Korean = Wanted)) then
      Result := Result + [Term];
  if Result <> nil then
    Exit;
  for var Term in FTerms do
    if (Length(Result) < AMost) and (SameText(Copy(Term.English, 1, Length(Wanted)), Wanted) or Term.Korean.StartsWith(Wanted)) then
      Result := Result + [Term];
end;

function TTermReference.Check(const AText, AEnglish: string; AGlossary: TGlossary): TArray<TTermFinding>;
begin
  Result := nil;
  if (AEnglish = '') or not HasHangul(AText) then
    Exit;
  var Told := '|';
  for var Token in Tokenize(AEnglish.Replace('&', '').Replace('''', ' ').Replace('{', ' ').Replace('/', ' ').Replace('(*', ' ')) do
  begin
    var Word := LowerCase(Token.Text);
    var Loan: string;
    if not FLoans.TryGetValue(Word, Loan) then
    begin
      if not Word.EndsWith('s') then
        Continue;
      SetLength(Word, Length(Word) - 1);
      if not FLoans.TryGetValue(Word, Loan) then
        Continue;
    end;
    if Told.Contains('|' + Word + '|') or (Assigned(AGlossary) and (AGlossary.IndexOfEnglish(Word) >= 0)) then
      Continue;
    Told := Told + Word + '|';
    { its last syllable may be written another way (컴퓨터, 컴퓨팅) }
    var Stem := Copy(Loan, 1, if Length(Loan) > 2 then Length(Loan) - 1 else 2);
    if AText.Contains(Stem) or LowerCase(AText).Contains(Word) then
      Continue;
    var Finding := Default(TTermFinding);
    Finding.Column := 1;
    Finding.Found := Word;
    Finding.English := Word;
    Finding.Use := Loan;
    Result := Result + [Finding];
  end;
end;

function PlainXml(const AText: string): string;
begin
  Result := AText.Replace('&lt;', '<').Replace('&gt;', '>').Replace('&quot;', '"').Replace('&apos;', '''')
    .Replace('&#xD;', ' ').Replace('&#xA;', ' ').Replace('&amp;', '&').Replace(#9, ' ').Replace(#13, ' ').Replace(#10, ' ').Trim;
end;

{ the texts of AXml's elements that begin with AStart (up to the next "<") }
function ElementTexts(const AXml, AStart: string): TArray<string>;
begin
  Result := nil;
  var Place := Pos(AStart, AXml);
  while Place > 0 do
  begin
    var First := Pos('>', AXml, Place) + 1;
    var Last := Pos('<', AXml, First);
    if (First = 1) or (Last = 0) then
      Exit;
    Result := Result + [PlainXml(Copy(AXml, First, Last - First))];
    Place := Pos(AStart, AXml, Last);
  end;
end;

function ImportReference(const ATbxFile, AFileName: string): Integer;
const
  EntryEnd = '</termEntry>';
begin
  var Xml := TFile.ReadAllText(ATbxFile, TEncoding.UTF8);
  if Pos('<martif', Copy(Xml, 1, 1000)) = 0 then
    raise ETerms.CreateFmt('not a TBX file: %s', [ATbxFile]);
  Result := 0;
  var Seen := TDictionary<string, Boolean>.Create;
  var Lines := TStringList.Create;
  try
    var Place := Pos('<termEntry', Xml);
    while Place > 0 do
    begin
      var Last := Pos(EntryEnd, Xml, Place);
      if Last = 0 then
        Break;
      var Entry := Copy(Xml, Place, Last - Place);
      var Korean := Pos('<langSet xml:lang="ko', Entry);
      if Korean > 0 then
      begin
        var English := Copy(Entry, 1, Korean - 1);
        var Definitions := ElementTexts(English, '<descrip type="definition"');
        var Definition := if Definitions <> nil then Definitions[0] else '';
        for var Term in ElementTexts(English, '<term ') do
          for var Translation in ElementTexts(Copy(Entry, Korean, MaxInt), '<term ') do
            if Seen.TryAdd(LowerCase(Term) + #9 + Translation, True) then
            begin
              Lines.Add(Term + #9 + Translation + #9 + Definition);
              Inc(Result);
            end;
      end;
      Place := Pos('<termEntry', Xml, Last);
    end;
    if Result = 0 then
      raise ETerms.CreateFmt('no Korean terms in %s', [ATbxFile]);
    ForceDirectories(ExtractFilePath(AFileName));
    Lines.WriteBOM := False;
    Lines.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    Lines.Free;
    Seen.Free;
  end;
end;

initialization
  Glossaries := TObjectDictionary<string, TKeptGlossary>.Create([doOwnsValues]);
  EnglishOfFolder := TObjectDictionary<string, TEnglishTexts>.Create([doOwnsValues]);

finalization
  EnglishOfFolder.Free;
  Glossaries.Free;

end.
