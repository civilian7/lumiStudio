unit Insight.Terms;

(* The words of a program's Korean screens: a glossary (terms.ko.json) says which word stands for an English one and
  which not to write. lumi terms, the IDE's editor, its language editor and the open API (terms.find, terms.check) all
  ask here.

  A file's glossary is the terms.ko.json of its folder or of the nearest folder above it that has one:

    {"terms": [{"en": ["type"], "use": "타입", "also": ["형식"], "avoid": ["형"], "note": "..."}]}

  "ignore": words not to check in this project, whatever is said of them: ["표지", "인쇄 판", {"word": "판", "in": ["등사 판"]},
  {"word": "양식", "use": "서식"}] - the word everywhere (particles too), inside a phrase, or only one of the words to write
  for it. One text alone: // lumi:ignore LUMI4100 why, on its line or alone on the line before (a source's, a form file's).
  "extends": what lies below the file's own entries, one name or several, the nearest first: "lumi" is the platform's
  glossary (the words of its IDE), another name a domain's (terms\erp.ko.json beside it); without it the file stands alone.

  "phrases": the sentences a program's screens share, so that one thing is said one way:

    {"id": "delete.confirm", "ko": "{name}{을|를} 삭제하시겠습니까?", "en": "Delete {name}?", "kind": "confirm",
      "tones": {"friendly": "{name}{을|를} 삭제할까요?"}, "when": "...", "words": ["지우기"]}

  "ko" is the formal one; "tone" of the project's file chooses another for the kind of program it is (friendly: for
  anybody, brief: a till or a device with no time to read). A phrase without it is said formally.

  avoid: whole words, a particle may follow ('판', '판을', '판입니다' - not '출판'). A word to avoid is sure when the
  English text has one of "en", or the entry has no "en"; without the English beside it, it is only likely. A text that
  has the right word or one of "also" where the word to avoid is found keeps the finding: they may be two different
  words.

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
    { the glossary below it is from: lumi, erp ..., '' the file's own }
    Layer: string;
  end;

  TTermFinding = record
    { from 1, in the text checked }
    Column: Integer;
    { the word found, what to write, the English word it is for ('' any) }
    Found, Use, English, Note: string;
    { what may be written: one, or several when the word may stand for either (then Use names them all) }
    Choices: TArray<string>;
    { False: only when the word means that (no English to tell) }
    Sure: Boolean;
    function Message: string;
  end;

  TPhraseTone = record
    Name, Text: string;
  end;

  { a sentence for the screen }
  TPhrase = record
    Id: string;
    (* the formal one, with {name} for what is put in; the others in Tones *)
    Korean, English: string;
    { confirm, info, warning, error, empty, label, hint }
    Kind: string;
    { when it is said }
    Usage: string;
    { other words it is looked for by }
    Words: TArray<string>;
    Tones: TArray<TPhraseTone>;
    { the glossary it is from: common, erp ..., '' the project's own }
    Domain: string;
    { in ATone, the formal one when it has none }
    function Text(const ATone: string): string;
    { the names in the braces of a text, in order, each once }
    class function Values(const AText: string): TArray<string>; static;
  end;

  { a word that is not checked }
  TTermIgnore = record
    Word: string;
    { only inside one of these ("인쇄 판"); nil: everywhere }
    Within: TArray<string>;
    { only what would have this written for it; '' all }
    Use: string;
    { it kept something from being found }
    Used: Boolean;
  end;

  TGlossary = class
  private
    FFileName: string;
    FEntries: TArray<TTermEntry>;
    FIgnores: TArray<TTermIgnore>;
    FPhrases: TArray<TPhrase>;
    FTone, FTitle: string;
    FLayers: TArray<string>;
    procedure Extend(ABase: TGlossary; const ALayer: string);
    function IndexOfPhrase(const AId: string): Integer;
    function Ignores(const AText: string; AColumn: Integer; const AFound, AUse: string): Boolean;
  public
    constructor Create(const AFileName: string);
    { what is not to be written in AText; AEnglish: the same text in English ('' not known); APersonal (nil: none): words
      its owner does not want checked either }
    function Check(const AText, AEnglish: string; APersonal: TGlossary = nil): TArray<TTermFinding>;
    { the entries that have AWord: English or Korean, whole or a part of theirs }
    function Find(const AWord: string): TArray<TTermEntry>;
    { the entry of an English word, -1 none }
    function IndexOfEnglish(const AWord: string): Integer;
    property FileName: string read FFileName;
    property Entries: TArray<TTermEntry> read FEntries;
    { its own words not checked, not those of the glossary it extends }
    property Ignored: TArray<TTermIgnore> read FIgnores;
    { the files below it }
    property Layers: TArray<string> read FLayers;
    { what is wrong with its own phrases, "id: ..." each }
    function PhraseProblems: TArray<string>;
    property Phrases: TArray<TPhrase> read FPhrases;
    { a domain's name in Korean }
    property Title: string read FTitle;
    { formal unless the file, or the nearest below it, says another }
    function Tone: string;
  end;

  TReferenceTerm = record
    English, Korean, Definition: string;
    { noun, verb, adjective, adverb, other; name: only ever a product's or another proper name; '' not known }
    Kind: string;
    { how many entries of the list have it: the one it uses most is the first of a word's }
    Count: Integer;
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

  { what a text is: a source's string, a resourcestring, a .lang file's; a form's property, one of a form's list of texts, a
    form's text that is a value too (typed, or kept in the data: Text, Choices) }
  TTermTextKind = (ttLiteral, ttResource, ttLanguage, ttForm, ttFormList, ttFormValue);

  { a text of the screen in a file }
  TTermText = record
    Line, Column: Integer;
    { Unit.Name of a resourcestring or a .lang file's key, '' none }
    Key, Text, English: string;
    Kind: TTermTextKind;
    { a source's string that is a value to the code, and what it is there: '=', case, SQL, Pos ...; '' not known to be }
    UsedAs: string;
    { a form's: the component and its property (Columns[0].Title) }
    Component, Prop: string;
    { its line says not to check it }
    Ignored: Boolean;
  end;

var
  { the platform's glossary, what "extends": "lumi" stands for: data\terms.ko.json beside the program unless it is set }
  LumiGlossaryFile: string;

{ the file of what "extends" names }
function LayerFile(const AName: string): string;
{ the domains there are: common, erp ... }
function PhraseDomains: TArray<string>;
{ all to choose from: the ones of AGlossary (may be nil), then the domains' it does not have }
function PhrasesFor(AGlossary: TGlossary): TArray<TPhrase>;
{ the ones of APhrases that have all of AWords: in their text in any tone, their id or the words they are looked for by }
function FindPhrases(const APhrases: TArray<TPhrase>; const AWords: string): TArray<TPhrase>;
{ formal, friendly, brief }
function IsPhraseTone(const AName: string): Boolean;
(* a phrase as a Pascal expression: 'text', or JosaBind('{name}{을|를} ...', ['name', AName]) - the names have an A before
  them, so that a form's own Name is not taken for one. ABinds: it is JosaBind (System.Hangul) *)
function PhraseCode(const AText: string; out ABinds: Boolean): string;
{ "tone" of a glossary file; the rest stays as it is written. A file that is not there is made, over lumi's }
procedure SetTone(const AFileName, ATone: string);

{ the glossary for files in AFolder (nil: none above it either); kept, read again when its file changes }
function GlossaryOf(const AFolder: string): TGlossary;
{ the glossary in a file; kept likewise }
function GlossaryIn(const AFileName: string): TGlossary;
{ the words this computer's user does not want checked, in every project: %LOCALAPPDATA%\Lumi\terms\ignore.ko.json (the
  "ignore" of a glossary). For the IDE: lumi terms check finds the same on every computer }
function PersonalGlossary: TGlossary;
function PersonalGlossaryFile: string;
{ AWord (only inside AWithin, unless '') put into a glossary file's "ignore", or taken out of it with all it has; the
  rest of the file stays as it is written. A file that is not there is made, over lumi's when AExtends. False: it was so }
function ChangeIgnored(const AFileName, AWord, AWithin: string; ARemove, AExtends: Boolean): Boolean;
{ an entry of a glossary file changed, the file's other entries as they are written: AOld (its Use and its English) becomes
  ANew. AOld.Use = '': one more; ANew.Use = '': taken out. One for an English word of lumi's stands in place of lumi's. A file
  that is not there is made, over lumi's. False: AOld is not among the file's own }
function ChangeTerm(const AFileName: string; const AOld, ANew: TTermEntry): Boolean;
{ the lines of a Pascal source where "// lumi:ignore LUMI4100 why" keeps the words from being checked: |12|13| }
function IgnoredTermLines(const ASource: string): string;
{ the same of a form file: the comment at a property's line, or alone on the line before it }
function IgnoredFormLines(const ASource: string): string;
{ where AWord is in AText as a word of its own (a particle may follow), from AFrom on; 0 nowhere }
function WordPosition(const AText, AWord: string; AFrom: Integer): Integer;
function IsHangul(ALetter: Char): Boolean;
{ the glossary for files in AFolder, lumi's where there is none above it (nil: that is not there either) }
function GlossaryFor(const AFolder: string): TGlossary;
{ the strings of a Pascal source that are values to its code (or, AAll, every one), without their quotes }
function ValueStrings(const ASource: string; AAll: Boolean): TArray<string>;
{ the Korean texts of a Pascal source, a form file (what a screen shows of its components) or a Korean .lang file (ASource:
  what it holds now), with their English from the .lang files beside it. A text is as wide as it is in the file: an escape in
  a form's is that many blanks (\n), or quotes (\") }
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
  System.Math, System.IOUtils, System.Json, System.AtomicFile, System.RegularExpressions, System.FormText, Insight.Lexer;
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
    LayerAges: string;
    Glossary: TGlossary;
    destructor Destroy; override;
  end;

var
  Glossaries: TObjectDictionary<string, TKeptGlossary>;
  EnglishOfFolder: TObjectDictionary<string, TEnglishTexts>;
  { the files being read, one for the other's "extends" }
  Reading: string = '|';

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
  var Below: TArray<string> := nil;
  var Document := ParseJsonObject(TFile.ReadAllText(AFileName, TEncoding.UTF8));
  if Document = nil then
    raise ETerms.CreateFmt('not a glossary: %s', [AFileName]);
  try
    Below := if Document.Types['extends'] = jdtArray then TextsOf(Document, 'extends') else [Document.S['extends']];
    FTitle := Document.S['title'];
    FTone := LowerCase(Document.S['tone']);
    if (FTone <> '') and not IsPhraseTone(FTone) then
      raise ETerms.CreateFmt('%s: "tone": formal, friendly or brief, not "%s"', [AFileName, FTone]);
    var Sentences := Document.A['phrases'];
    for var I := 0 to Sentences.Count - 1 do
    begin
      var Phrase := Default(TPhrase);
      Phrase.Id := Sentences.O[I].S['id'];
      Phrase.Korean := Sentences.O[I].S['ko'];
      Phrase.English := Sentences.O[I].S['en'];
      Phrase.Kind := Sentences.O[I].S['kind'];
      Phrase.Usage := Sentences.O[I].S['when'];
      Phrase.Words := TextsOf(Sentences.O[I], 'words');
      if Sentences.O[I].Types['tones'] = jdtObject then
      begin
        var Tones := Sentences.O[I].O['tones'];
        for var J := 0 to Tones.Count - 1 do
        begin
          var Tone := Default(TPhraseTone);
          Tone.Name := Tones.Names[J];
          Tone.Text := Tones.S[Tone.Name];
          Phrase.Tones := Phrase.Tones + [Tone];
        end;
      end;
      if (Phrase.Id = '') or (Phrase.Korean = '') then
        raise ETerms.CreateFmt('%s: the phrase %d has no "id" or no "ko"', [AFileName, I + 1]);
      FPhrases := FPhrases + [Phrase];
    end;
    var Words := Document.A['ignore'];
    for var I := 0 to Words.Count - 1 do
    begin
      var Item := Default(TTermIgnore);
      if Words.Types[I] = jdtObject then
      begin
        Item.Word := Words.O[I].S['word'];
        Item.Within := TextsOf(Words.O[I], 'in');
        Item.Use := Words.O[I].S['use'];
      end
      else
        Item.Word := Words.S[I];
      if Item.Word = '' then
        raise ETerms.CreateFmt('%s: item %d of "ignore" has no "word"', [AFileName, I + 1]);
      FIgnores := FIgnores + [Item];
    end;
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
  for var Name in Below do
  begin
    if Name = '' then
      Continue;
    var Layer := LayerFile(Name);
    if Reading.Contains('|' + LowerCase(Layer) + '|') or SameText(Layer, AFileName) then
      raise ETerms.CreateFmt('%s: "extends" leads back to %s', [AFileName, Name]);
    Reading := Reading + LowerCase(Layer) + '|';
    var Base: TGlossary := nil;
    try
      Base := GlossaryIn(Layer);
    finally
      Reading := Copy(Reading, 1, Length(Reading) - Length(Layer) - 1);
    end;
    if Base = nil then
      raise ETerms.CreateFmt('%s: "extends": no glossary "%s" (%s)', [AFileName, Name, Layer]);
    FLayers := FLayers + [Layer] + Base.Layers;
    Extend(Base, LowerCase(Name));
    if FTone = '' then
      FTone := Base.FTone;
    var Domain := if SameText(Name, 'lumi') then '' else LowerCase(Name);
    for var Phrase in Base.FPhrases do
    begin
      if IndexOfPhrase(Phrase.Id) >= 0 then
        Continue;
      FPhrases := FPhrases + [Phrase];
      if Phrase.Domain = '' then
        FPhrases[High(FPhrases)].Domain := Domain;
    end;
  end;
end;

{ ---- phrases ---- }

function TPhrase.Text(const ATone: string): string;
begin
  for var Tone in Tones do
    if SameText(Tone.Name, ATone) and (Tone.Text <> '') then
      Exit(Tone.Text);
  Result := Korean;
end;

class function TPhrase.Values(const AText: string): TArray<string>;
begin
  Result := nil;
  var Open := Pos('{', AText);
  while Open > 0 do
  begin
    var Close := Pos('}', AText, Open);
    if Close = 0 then
      Exit;
    var Name := Copy(AText, Open + 1, Close - Open - 1);
    (* {을|를} is a particle *)
    var Known := Name.Contains('|');
    for var Value in Result do
      Known := Known or (Value = Name);
    if not Known then
      Result := Result + [Name];
    Open := Pos('{', AText, Close);
  end;
end;

function TGlossary.Tone: string;
begin
  Result := if FTone = '' then 'formal' else FTone;
end;

function TGlossary.IndexOfPhrase(const AId: string): Integer;
begin
  for var I := 0 to High(FPhrases) do
    if SameText(FPhrases[I].Id, AId) then
      Exit(I);
  Result := -1;
end;

function IsPhraseTone(const AName: string): Boolean;
begin
  Result := SameText(AName, 'formal') or SameText(AName, 'friendly') or SameText(AName, 'brief');
end;

function FindPhrases(const APhrases: TArray<TPhrase>; const AWords: string): TArray<TPhrase>;
begin
  Result := nil;
  var Wanted := LowerCase(AWords).Split([' ']);
  for var Phrase in APhrases do
  begin
    var Text := Phrase.Id + #10 + Phrase.Korean + #10 + Phrase.English + #10 + Phrase.Usage + #10 + string.Join(#10, Phrase.Words);
    for var Tone in Phrase.Tones do
      Text := Text + #10 + Tone.Text;
    Text := LowerCase(Text);
    var Fits := True;
    for var Word in Wanted do
      Fits := Fits and ((Word = '') or Text.Contains(Word));
    if Fits then
      Result := Result + [Phrase];
  end;
end;

function TGlossary.PhraseProblems: TArray<string>;
const
  Kinds = '|confirm|info|warning|error|empty|label|hint|';

  function SameValues(const AText, AOther: string): Boolean;
  begin
    var Mine := TPhrase.Values(AText);
    var Others := TPhrase.Values(AOther);
    Result := Length(Mine) = Length(Others);
    for var Value in Mine do
      Result := Result and AOther.Contains('{' + Value + '}');
  end;

begin
  Result := nil;
  var Seen := '|';
  for var Phrase in FPhrases do
  begin
    if Phrase.Domain <> '' then
      Continue;
    if Seen.Contains('|' + LowerCase(Phrase.Id) + '|') then
      Result := Result + [Phrase.Id + ': twice'];
    Seen := Seen + LowerCase(Phrase.Id) + '|';
    if not Kinds.Contains('|' + Phrase.Kind + '|') then
      Result := Result + [Format('%s: no such kind "%s"', [Phrase.Id, Phrase.Kind])];
    if Phrase.English = '' then
      Result := Result + [Phrase.Id + ': no "en"']
    else if not SameValues(Phrase.Korean, Phrase.English) then
      Result := Result + [Phrase.Id + ': "en" has other values in braces than "ko"'];

    var Formal := Default(TPhraseTone);
    Formal.Name := 'formal';
    Formal.Text := Phrase.Korean;
    for var Tone in [Formal] + Phrase.Tones do
    begin
      var Place := Phrase.Id + ' (' + Tone.Name + ')';
      if not SameValues(Phrase.Korean, Tone.Text) then
        Result := Result + [Place + ': other values in braces than "ko"'];
      var IsFormal := Tone.Text.Contains('니까?') or Tone.Text.Contains('십시오') or Tone.Text.Contains('니다');
      var IsSoft := Tone.Text.Contains('까요?') or Tone.Text.Contains('세요') or Tone.Text.Contains('어요') or
        Tone.Text.Contains('아요') or Tone.Text.Contains('해요') or Tone.Text.Contains('돼요');
      if (SameText(Tone.Name, 'formal') and IsSoft) or (SameText(Tone.Name, 'friendly') and IsFormal) or
        (SameText(Tone.Name, 'brief') and (IsSoft or IsFormal)) then
        Result := Result + [Place + ': another tone''s ending'];
      { (a domain has no words of its own: lumi's) }
      var Judge := if (FEntries = nil) and FileExists(LumiGlossaryFile) then GlossaryIn(LumiGlossaryFile) else Self;
      for var Finding in Judge.Check(Tone.Text, Phrase.English) do
        if Finding.Sure then
          Result := Result + [Place + ': ' + Finding.Message];
    end;
  end;
end;

function LayerFile(const AName: string): string;
begin
  if SameText(AName, 'lumi') then
    Exit(LumiGlossaryFile);
  for var Letter in AName do
    if not (IsLatin(Letter) or CharInSet(Letter, ['0'..'9', '-', '_'])) then
      raise ETerms.CreateFmt('"extends": not a name: %s', [AName]);
  Result := ExtractFilePath(LumiGlossaryFile) + 'terms\' + LowerCase(AName) + '.ko.json';
end;

function PhrasesFor(AGlossary: TGlossary): TArray<TPhrase>;
begin
  Result := if Assigned(AGlossary) then Copy(AGlossary.Phrases) else nil;
  var Seen := '|';
  for var Phrase in Result do
    Seen := Seen + LowerCase(Phrase.Id) + '|';
  for var Domain in PhraseDomains do
    for var Phrase in GlossaryIn(LayerFile(Domain)).Phrases do
      if not Seen.Contains('|' + LowerCase(Phrase.Id) + '|') then
      begin
        Seen := Seen + LowerCase(Phrase.Id) + '|';
        Result := Result + [Phrase];
        if Phrase.Domain = '' then
          Result[High(Result)].Domain := Domain;
      end;
end;

function PhraseCode(const AText: string; out ABinds: Boolean): string;
begin
  var Values := '';
  for var Name in TPhrase.Values(AText) do
    Values := Values + (if Values <> '' then ', ' else '') + Name.QuotedString + ', A' + UpperCase(Copy(Name, 1, 1)) +
      Copy(Name, 2, MaxInt);
  ABinds := Values <> '';
  Result := if ABinds then 'JosaBind(' + AText.QuotedString + ', [' + Values + '])' else AText.QuotedString;
end;

function PhraseDomains: TArray<string>;
begin
  Result := nil;
  var Folder := ExtractFilePath(LumiGlossaryFile) + 'terms';
  if not DirectoryExists(Folder) then
    Exit;
  for var Name in TDirectory.GetFiles(Folder, '*.ko.json') do
    Result := Result + [ExtractFileName(Name).Replace('.ko.json', '')];
end;

{ ABase's entries below its own: not those with an English word it has itself, and nothing it writes is avoided }
procedure TGlossary.Extend(ABase: TGlossary; const ALayer: string);
begin
  var Own := FEntries;
  for var Entry in ABase.FEntries do
  begin
    var Replaced := False;
    for var Word in Entry.English do
      Replaced := Replaced or (IndexOfEnglish(Word) >= 0);
    { (two layers may stand on the same one) }
    if Entry.English = nil then
      for var Mine in FEntries do
        Replaced := Replaced or ((Mine.English = nil) and (Mine.Use = Entry.Use));
    if Replaced then
      Continue;
    var Kept := Entry;
    if Kept.Layer = '' then
      Kept.Layer := ALayer;
    Kept.Avoid := nil;
    for var Avoided in Entry.Avoid do
    begin
      var Written := False;
      for var Mine in Own do
      begin
        Written := Written or (Mine.Use = Avoided);
        for var Other in Mine.Also do
          Written := Written or (Other = Avoided);
      end;
      if not Written then
        Kept.Avoid := Kept.Avoid + [Avoided];
    end;
    Own := Own + [Kept];
  end;
  FEntries := Own;
end;

{ AFound, a word to avoid at AColumn, stands in AText where a word not to be checked does }
function TGlossary.Ignores(const AText: string; AColumn: Integer; const AFound, AUse: string): Boolean;

  function Covers(const APhrase: string): Boolean;
  begin
    var Place := WordPosition(AText, APhrase, 1);
    while (Place > 0) and (Place <= AColumn) do
    begin
      if Place + Length(APhrase) >= AColumn + Length(AFound) then
        Exit(True);
      Place := WordPosition(AText, APhrase, Place + 1);
    end;
    Result := False;
  end;

begin
  Result := False;
  for var I := 0 to High(FIgnores) do
  begin
    if (FIgnores[I].Use <> '') and (FIgnores[I].Use <> AUse) then
      Continue;
    var Covered := False;
    if FIgnores[I].Within = nil then
      Covered := Covers(FIgnores[I].Word)
    else if FIgnores[I].Word = AFound then
      for var Phrase in FIgnores[I].Within do
        Covered := Covered or Covers(Phrase);
    if Covered then
      FIgnores[I].Used := True;
    Result := Result or Covered;
  end;
end;

function TGlossary.Check(const AText, AEnglish: string; APersonal: TGlossary): TArray<TTermFinding>;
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
        if Ignores(AText, Place, Avoided, Entry.Use) or
          (Assigned(APersonal) and APersonal.Ignores(AText, Place, Avoided, Entry.Use)) then
        begin
          Place := WordPosition(AText, Avoided, Place + Length(Avoided));
          Continue;
        end;
        var Finding := Default(TTermFinding);
        Finding.Column := Place;
        Finding.Found := Avoided;
        Finding.Use := Entry.Use;
        Finding.Choices := [Entry.Use];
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
          Result[Same].Choices := Result[Same].Choices + [Finding.Use];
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

function AgesOf(const AFiles: TArray<string>): string;
begin
  Result := '';
  for var Name in AFiles do
  begin
    var Age: TDateTime := 0;
    FileAge(Name, Age);
    Result := Result + FloatToStr(Age) + '|';
  end;
end;

function GlossaryIn(const AFileName: string): TGlossary;
begin
  var Age: TDateTime;
  if not FileAge(AFileName, Age) then
    Exit(nil);
  var Kept: TKeptGlossary;
  var Key := LowerCase(AFileName);
  { (it holds what the files below it had) }
  if Glossaries.TryGetValue(Key, Kept) and (Kept.Age = Age) and (Kept.LayerAges = AgesOf(Kept.Glossary.Layers)) then
    Exit(Kept.Glossary);
  Kept := TKeptGlossary.Create;
  Kept.Age := Age;
  try
    Kept.Glossary := TGlossary.Create(AFileName);
    Kept.LayerAges := AgesOf(Kept.Glossary.Layers);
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

function GlossaryFor(const AFolder: string): TGlossary;
begin
  Result := if AFolder <> '' then GlossaryOf(AFolder) else nil;
  if Result = nil then
    Result := GlossaryIn(LumiGlossaryFile);
end;

{ ---- words not checked ---- }

function PersonalGlossaryFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\terms\ignore.ko.json';
end;

function PersonalGlossary: TGlossary;
begin
  Result := GlossaryIn(PersonalGlossaryFile);
end;

function JsonText(const AText: string): string;
begin
  Result := '"' + AText.Replace('\', '\\').Replace('"', '\"').Replace(#9, '\t').Replace(#13, '').Replace(#10, '\n') + '"';
end;

{ where the array of AKey stands in a JSON object's text, from its [ to its ]; False: it has none }
function FindArray(const AText, AKey: string; out AFirst, ALast: Integer): Boolean;
begin
  AFirst := 0;
  ALast := 0;
  var Depth := 0;
  var Name := '';
  var I := 1;
  while I <= Length(AText) do
  begin
    var Letter := AText[I];
    if Letter = '"' then
    begin
      var Start := I;
      Inc(I);
      while (I <= Length(AText)) and (AText[I] <> '"') do
      begin
        if AText[I] = '\' then
          Inc(I);
        Inc(I);
      end;
      if Depth = 1 then
        Name := Copy(AText, Start + 1, I - Start - 1);
    end
    else if CharInSet(Letter, ['[', '{']) then
    begin
      if (Letter = '[') and (Depth = 1) and (Name = AKey) then
        AFirst := I;
      Inc(Depth);
    end
    else if CharInSet(Letter, [']', '}']) then
    begin
      Dec(Depth);
      if (AFirst > 0) and (Depth = 1) then
      begin
        ALast := I;
        Exit(True);
      end;
    end
    else if (Letter = ',') and (Depth = 1) then
      Name := '';
    Inc(I);
  end;
  Result := False;
end;

{ a glossary file's text to change; one that is not there: an empty one (AExtends: over lumi's) }
function ReadToChange(const AFileName: string; AExtends: Boolean; out AHasMark: Boolean): string;
begin
  AHasMark := False;
  if not FileExists(AFileName) then
    Exit('{' + sLineBreak + (if AExtends then '  "extends": "lumi"' + sLineBreak else '') + '}' + sLineBreak);
  var Bytes := TFile.ReadAllBytes(AFileName);
  AHasMark := (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF);
  Result := TEncoding.UTF8.GetString(Bytes, if AHasMark then 3 else 0, Length(Bytes) - (if AHasMark then 3 else 0));
end;

procedure WriteChanged(const AFileName, AText: string; AHasMark: Boolean);
begin
  ForceDirectories(ExtractFilePath(ExpandFileName(AFileName)));
  TAtomicFile.WriteAllBytes(AFileName, (if AHasMark then TBytes.Create($EF, $BB, $BF) else nil) + TEncoding.UTF8.GetBytes(AText));
  { (two changes in one tick of the file's time) }
  Glossaries.Remove(LowerCase(AFileName));
end;

procedure SetTone(const AFileName, ATone: string);
begin
  var HasMark: Boolean;
  var Text := ReadToChange(AFileName, True, HasMark);
  var Document := ParseJsonObject(Text);
  if Document = nil then
    raise ETerms.CreateFmt('not a glossary: %s', [AFileName]);
  var IsEmpty := Document.Count = 0;
  var HasTone := Document.Contains('tone');
  Document.Free;

  { the key of the file's own object: no phrase or term has one of this name }
  var First := if HasTone then Pos('"tone"', Text) else 0;
  if First > 0 then
  begin
    var Open := Pos('"', Text, Pos(':', Text, First) + 1);
    var Close := Pos('"', Text, Open + 1);
    Text := Copy(Text, 1, Open - 1) + JsonText(ATone) + Copy(Text, Close + 1, MaxInt);
  end
  else
  begin
    var LineEnd := if Text.Contains(#13#10) then #13#10 else #10;
    var Open := Pos('{', Text);
    Text := Copy(Text, 1, Open) + LineEnd + '  "tone": ' + JsonText(ATone) + (if IsEmpty then LineEnd else ',') +
      Copy(Text, Open + 1, MaxInt);
  end;
  WriteChanged(AFileName, Text, HasMark);
end;

function ChangeIgnored(const AFileName, AWord, AWithin: string; ARemove, AExtends: Boolean): Boolean;
begin
  Result := False;
  var Word := Trim(AWord);
  var Within := Trim(AWithin);
  if Word = '' then
    raise ETerms.Create('no word to ignore');

  if ARemove and not FileExists(AFileName) then
    Exit;
  var HasMark: Boolean;
  var Text := ReadToChange(AFileName, AExtends, HasMark);
  var Document := ParseJsonObject(Text);
  if Document = nil then
    raise ETerms.CreateFmt('not a glossary: %s', [AFileName]);
  var Items: TArray<string> := nil;
  var IsEmpty := False;
  try
    IsEmpty := Document.Count = 0;
    var Words := Document.A['ignore'];
    var Placed := False;
    for var I := 0 to Words.Count - 1 do
    begin
      var IsObject := Words.Types[I] = jdtObject;
      var Same := (if IsObject then Words.O[I].S['word'] else Words.S[I]) = Word;
      if Same and ARemove then
      begin
        Result := True;
        Continue;
      end;
      if Same and not Placed and (not IsObject or (Words.O[I].S['use'] = '')) then
      begin
        { it is there: everywhere already, or in one more place, or from now on everywhere }
        Placed := True;
        if IsObject and (TextsOf(Words.O[I], 'in') <> nil) then
        begin
          var Known := False;
          for var Phrase in TextsOf(Words.O[I], 'in') do
            Known := Known or (Phrase = Within);
          Result := not Known;
          if Within = '' then
          begin
            Items := Items + [JsonText(Word)];
            Continue;
          end;
          if not Known then
            Words.O[I].A['in'].Add(Within);
        end;
      end;
      Items := Items + [if IsObject then Words.O[I].ToJSON(True) else JsonText(Words.S[I])];
    end;
    if not Placed and not ARemove then
    begin
      Result := True;
      Items := Items + [if Within = '' then JsonText(Word)
        else '{"word": ' + JsonText(Word) + ', "in": [' + JsonText(Within) + ']}'];
    end;
  finally
    Document.Free;
  end;
  if not Result then
    Exit;

  var Break_ := if Text.Contains(#13#10) then #13#10 else #10;
  var List := if Items = nil then '[]' else '[' + Break_ + '    ' + string.Join(',' + Break_ + '    ', Items) + Break_ + '  ]';
  var First, Last: Integer;
  if FindArray(Text, 'ignore', First, Last) then
    Text := Copy(Text, 1, First - 1) + List + Copy(Text, Last + 1, MaxInt)
  else
  begin
    var Open := Pos('{', Text);
    Text := Copy(Text, 1, Open) + Break_ + '  "ignore": ' + List + (if IsEmpty then Break_ else ',') +
      Copy(Text, Open + 1, MaxInt);
  end;
  WriteChanged(AFileName, Text, HasMark);
end;

type
  TTextSpan = record
    First, Last: Integer;
  end;

{ the objects of the array from AFirst ([) to ALast (]) }
function ObjectSpans(const AText: string; AFirst, ALast: Integer): TArray<TTextSpan>;
begin
  Result := nil;
  var Depth := 0;
  var Span := Default(TTextSpan);
  var I := AFirst + 1;
  while I < ALast do
  begin
    var Letter := AText[I];
    if Letter = '"' then
    begin
      Inc(I);
      while (I < ALast) and (AText[I] <> '"') do
      begin
        if AText[I] = '\' then
          Inc(I);
        Inc(I);
      end;
    end
    else if CharInSet(Letter, ['[', '{']) then
    begin
      if Depth = 0 then
        Span.First := I;
      Inc(Depth);
    end
    else if CharInSet(Letter, [']', '}']) then
    begin
      Dec(Depth);
      Span.Last := I;
      if Depth = 0 then
        Result := Result + [Span];
    end;
    Inc(I);
  end;
end;

{ an entry as the glossaries have it, on one line }
function EntryText(const AEntry: TTermEntry): string;

  procedure AddWords(const AName: string; const AWords: TArray<string>);
  begin
    if AWords = nil then
      Exit;
    var Items: TArray<string> := nil;
    for var Word in AWords do
      Items := Items + [JsonText(Word)];
    Result := Result + (if Result <> '' then ', ' else '') + '"' + AName + '": [' + string.Join(', ', Items) + ']';
  end;

begin
  Result := '';
  AddWords('en', AEntry.English);
  Result := Result + (if Result <> '' then ', ' else '') + '"use": ' + JsonText(AEntry.Use);
  AddWords('also', AEntry.Also);
  AddWords('avoid', AEntry.Avoid);
  if AEntry.Note <> '' then
    Result := Result + ', "note": ' + JsonText(AEntry.Note);
  Result := '{' + Result + '}';
end;

function ChangeTerm(const AFileName: string; const AOld, ANew: TTermEntry): Boolean;
begin
  if (AOld.Use = '') and (ANew.Use = '') then
    raise ETerms.Create('no word to write');
  for var Word in ANew.Avoid do
    if Word = ANew.Use then
      raise ETerms.CreateFmt('"%s" cannot be the word to write and one to avoid', [Word]);

  var HasMark: Boolean;
  var Text := ReadToChange(AFileName, True, HasMark);
  var Document := ParseJsonObject(Text);
  if Document = nil then
    raise ETerms.CreateFmt('not a glossary: %s', [AFileName]);
  var Index := -1;
  var IsEmpty := False;
  try
    IsEmpty := Document.Count = 0;
    if AOld.Use <> '' then
    begin
      var Items := Document.A['terms'];
      for var I := 0 to Items.Count - 1 do
        if (Index < 0) and (Items.O[I].S['use'] = AOld.Use) and
          (string.Join(#10, TextsOf(Items.O[I], 'en')) = string.Join(#10, AOld.English)) then
          Index := I;
      if Index < 0 then
        Exit(False);
    end;
  finally
    Document.Free;
  end;

  var LineEnd := if Text.Contains(#13#10) then #13#10 else #10;
  var First, Last: Integer;
  if not FindArray(Text, 'terms', First, Last) then
  begin
    var Open := Pos('{', Text);
    Text := Copy(Text, 1, Open) + LineEnd + '  "terms": [' + LineEnd + '    ' + EntryText(ANew) + LineEnd + '  ]' +
      (if IsEmpty then LineEnd else ',') + Copy(Text, Open + 1, MaxInt);
  end
  else
  begin
    var Spans := ObjectSpans(Text, First, Last);
    if Index >= 0 then
    begin
      var From := Spans[Index].First;
      var Upto := Spans[Index].Last;
      if ANew.Use = '' then
        { with the comma to its neighbor }
        if Index < High(Spans) then
          Upto := Spans[Index + 1].First - 1
        else if Index > 0 then
          From := Spans[Index - 1].Last + 1;
      Text := Copy(Text, 1, From - 1) + (if ANew.Use = '' then '' else EntryText(ANew)) + Copy(Text, Upto + 1, MaxInt);
    end
    else if Spans = nil then
      Text := Copy(Text, 1, First) + LineEnd + '    ' + EntryText(ANew) + LineEnd + '  ' + Copy(Text, Last, MaxInt)
    else
      Text := Copy(Text, 1, Spans[High(Spans)].Last) + ',' + LineEnd + '    ' + EntryText(ANew) +
        Copy(Text, Spans[High(Spans)].Last + 1, MaxInt);
  end;
  WriteChanged(AFileName, Text, HasMark);
  Result := True;
end;

function IgnoredTermLines(const ASource: string): string;
const
  Mark = '// lumi:ignore ';
begin
  Result := '|';
  if not ASource.Contains(Mark) then
    Exit;
  var Lines := ASource.Replace(#13, '').Split([#10]);
  var Tokens := Tokenize(ASource);
  for var I := 0 to High(Lines) do
  begin
    var Comment := Pos(Mark, Lines[I]);
    if Comment = 0 then
      Continue;
    { the codes, up to the first word that is none }
    var Named := False;
    for var Item in Copy(Lines[I], Comment + Length(Mark), MaxInt).Split([' ', ',', #9]) do
    begin
      if Item = '' then
        Continue;
      if not UpperCase(Item).StartsWith('LUMI') then
        Break;
      Named := Named or SameText(Item, 'LUMI4100');
    end;
    if not Named then
      Continue;

    var Inside := False;
    var IsAlone := True;
    var Next := 0;
    for var Token in Tokens do
    begin
      var LastLine := Token.Line;
      if Token.Kind = tkString then
        for var Letter in Token.Text do
          if Letter = #10 then
            Inc(LastLine);
      if (Token.Line = I + 1) and (Token.Kind <> tkEnd) then
      begin
        IsAlone := False;
        Inside := Inside or (Token.Column + Length(Token.Text) > Comment);
      end;
      Inside := Inside or ((Token.Line < I + 1) and (LastLine >= I + 1));
      if (Token.Line > I + 1) and (Next = 0) then
        Next := Token.Line;
    end;
    if not Inside then
      Result := Result + IntToStr(if IsAlone then Next else I + 1) + '|';
  end;
end;

function IgnoredFormLines(const ASource: string): string;
const
  Mark = '// lumi:ignore ';
begin
  Result := '|';
  if not ASource.Contains(Mark) then
    Exit;
  var InBlock := False;
  var Waiting := False;
  var Lines := ASource.Replace(#13, '').Split([#10]);
  for var I := 0 to High(Lines) do
  begin
    { where the comment begins: not in "..." }
    var Comment := 0;
    var InText := False;
    var Place := 1;
    while (Place <= Length(Lines[I])) and (Comment = 0) do
    begin
      if not InText and (Copy(Lines[I], Place, 3) = '"""') then
      begin
        InBlock := not InBlock;
        Inc(Place, 2);
      end
      else if not InBlock then
        if InText and (Lines[I][Place] = '\') then
          Inc(Place)
        else if Lines[I][Place] = '"' then
          InText := not InText
        else if not InText and (Copy(Lines[I], Place, 2) = '//') then
          Comment := Place;
      Inc(Place);
    end;

    var Before := Trim(if Comment > 0 then Copy(Lines[I], 1, Comment - 1) else Lines[I]);
    if Before <> '' then
    begin
      if Waiting then
        Result := Result + IntToStr(I + 1) + '|';
      Waiting := False;
    end;
    if (Comment > 0) and TRegEx.IsMatch(Copy(Lines[I], Comment, MaxInt), '^// lumi:ignore\s+(LUMI\d+[\s,]+)*LUMI4100\b', [roIgnoreCase]) then
      if Before = '' then
        Waiting := True
      else
        Result := Result + IntToStr(I + 1) + '|';
  end;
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

function IsForm(const AFileName: string): Boolean;
begin
  Result := SameText(ExtractFileExt(AFileName), '.form');
end;

function HasTermTexts(const AFileName: string): Boolean;
begin
  Result := IsPascal(AFileName) or IsForm(AFileName) or (SameText(ExtractFileExt(AFileName), '.lang') and (LanguageOfFile(AFileName) = 'ko'));
end;

{ a .lang file's line: its key and text }
function LanguageLine(const ALine: string; out AKey, AText: string): Boolean;
begin
  var Equal := Pos('=', ALine);
  Result := (Equal > 1) and not CharInSet(ALine[1], ['#', ';', '@']) and (ALine[1] <> #$FEFF);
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

{ what the string ATokens[AIndex] is to the code when it is more than a text to read: '=', case, SQL, Pos, Values[] ...; ''
  not known to be }
function ValueUse(const ATokens: TArray<TToken>; AIndex: Integer): string;
const
  Calls = '|pos|posex|ansipos|sametext|samestr|comparetext|comparestr|ansicomparetext|ansicomparestr|ansisametext|ansisamestr|' +
    'matchstr|matchtext|ansimatchstr|ansimatchtext|indexstr|indextext|ansiindexstr|ansiindextext|startsstr|startstext|endsstr|' +
    'endstext|containsstr|containstext|ansistartsstr|ansiendsstr|ansicontainsstr|ansicontainstext|startswith|endswith|contains|' +
    'indexof|lastindexof|indexofname|equals|compare|compareto|split|replace|stringreplace|ismatch|fieldbyname|findfield|' +
    'parambyname|findparam|locate|lookup|findcomponent|trygetvalue|containskey|loadfromfile|savetofile|fileexists|' +
    'directoryexists|forcedirectories|createdir|deletefile|renamefile|copyfile|extractfilename|extractfilepath|changefileext|' +
    'combine|openkey|openkeyreadonly|createkey|deletekey|keyexists|valueexists|readstring|writestring|readinteger|writeinteger|' +
    'readbool|writebool|sectionexists|erasesection|getstrprop|setstrprop|loadlibrary|getprocaddress|shellexecute|';
  { what stands before a name whose = is no comparison: const Name = 'x', Name: string = 'x' }
  Declaring = '|;|:|const|resourcestring|var|threadvar|private|protected|public|published|';
  Sql = '\b(select\s.+\sfrom|insert\s+into|update\s.+\sset|delete\s+from|where\s.+[=<>]|order\s+by|group\s+by|(left|inner|right)\s+join)\b';

  function TokenAt(APlace: Integer): string;
  begin
    Result := if (APlace >= 0) and (APlace <= High(ATokens)) and (ATokens[APlace].Kind <> tkString) then ATokens[APlace].Lower else '';
  end;

  function IsSql(const AText: string): Boolean;
  begin
    Result := TRegEx.IsMatch(AText, Sql, [roIgnoreCase, roSingleLine]);
  end;

begin
  Result := '';
  if IsSql(ATokens[AIndex].Text) then
    Exit('SQL');
  var Before := TokenAt(AIndex - 1);
  var After := TokenAt(AIndex + 1);
  if (After = '=') or (After = '<>') then
    Exit(After);
  if Before = '<>' then
    Exit(Before);
  if Before = '=' then
  begin
    var IsDeclared := (AIndex >= 2) and (ATokens[AIndex - 2].Kind = tkIdentifier) and
      ((AIndex = 2) or (ATokens[AIndex - 3].Kind = tkDirective) or Declaring.Contains('|' + TokenAt(AIndex - 3) + '|'));
    if not IsDeclared then
      Exit(Before);
  end;

  { a label: 'a', 'b'..'c': }
  var Next := AIndex + 1;
  while (Next < High(ATokens)) and ((TokenAt(Next) = ',') or (TokenAt(Next) = '..')) and (ATokens[Next + 1].Kind = tkString) do
    Inc(Next, 2);
  if TokenAt(Next) = ':' then
    Exit('case');

  { the calls and the indexes it is in, and its statement }
  var Depth := 0;
  var Place := AIndex - 1;
  while (Place >= 0) and (AIndex - Place < 400) do
  begin
    var Text := TokenAt(Place);
    if (Text = ')') or (Text = ']') then
      Inc(Depth)
    else if (Text = '(') or (Text = '[') then
    begin
      if Depth > 0 then
        Dec(Depth)
      else if Place > 0 then
      begin
        var Name := TokenAt(Place - 1);
        if Text = '(' then
        begin
          if Calls.Contains('|' + Name + '|') then
            Exit(ATokens[Place - 1].Text);
        end
        else if Name = 'in' then
          Exit('in')
        else if (ATokens[Place - 1].Kind = tkIdentifier) and not '|of|array|and|or|not|then|else|do|return|'.Contains('|' + Name + '|') then
          Exit(ATokens[Place - 1].Text + '[]');
      end;
    end
    else if (Text = ';') or (Text = 'begin') or (Text = 'then') or (Text = 'do') then
      Break
    else if (Text = 'sql') or (Text = 'execsql') or (Text = 'commandtext') then
      Exit('SQL')
    else if (ATokens[Place].Kind = tkString) and IsSql(ATokens[Place].Text) then
      Exit('SQL');
    Dec(Place);
  end;
end;

function ValueStrings(const ASource: string; AAll: Boolean): TArray<string>;
begin
  Result := nil;
  var Tokens := Tokenize(ASource);
  for var I := 0 to High(Tokens) do
  begin
    var Text := Tokens[I].Text;
    if (Tokens[I].Kind = tkString) and HasHangul(Text) and (Text[1] = '''') and (Text[Length(Text)] = '''') and
      (AAll or (ValueUse(Tokens, I) <> '')) then
      Result := Result + [Copy(Text, 2, Length(Text) - 2).Replace('''''', '''')];
  end;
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
      var Usage := ValueUse(Tokens, I);
      for var Row := 0 to High(Lines) do
      begin
        var Item := Default(TTermText);
        Item.Line := Token.Line + Row;
        Item.Column := if Row = 0 then Token.Column else 1;
        Item.Key := Key;
        Item.Kind := if Key <> '' then ttResource else ttLiteral;
        Item.UsedAs := Usage;
        Item.Text := Lines[Row];
        if HasHangul(Item.Text) then
          Result := Result + [Item];
      end;
    end;
  end;
end;

{ ---- a form's texts ---- }

const
  { what a screen shows of a component; names, fields, SQL, formats and rows of data are not in it }
  ShownProperties = '|caption|hint|title|description|placeholder|texthint|accessiblename|accessibledescription|subtext|subcaption|' +
    'emptytext|errortext|displaylabel|fieldlabels|headercaption|headergroup|footercaption|footertext|buttoncaption|backcaption|' +
    'actioncaption|texton|textoff|checkedtext|prompttext|idletext|dialogtitle|mincaption|maxcaption|confirmcaption|okbuttonlabel|' +
    'tabhint|disabledhint|centertext|centersubtext|selectedcaption|availablecaption|windowcaption|guidetext|contextname|message|';
  ShownLists = '|items|lines|';
  { shown, and a value too: what is typed in, what is kept in the data }
  ShownValues = '|text|choices|picklist|';

type
  TFormTexts = class
  private
    FSource: string;
    { where each line begins, from 1 }
    FStarts: TArray<Integer>;
    FTexts: TArray<TTermText>;
    procedure AddText(AValue: TFormPropNode; const AText: TTermText; AIsLabels: Boolean);
    procedure AddValue(AValue: TFormPropNode; const AComponent, APath, AName: string; AIsBound: Boolean);
    procedure AddObject(AObject: TFormObjNode);
  public
    constructor Create(const ASource: string);
  end;

constructor TFormTexts.Create(const ASource: string);
begin
  inherited Create;
  FSource := ASource;
  FStarts := [1];
  for var I := 1 to Length(ASource) do
    if ASource[I] = #10 then
      FStarts := FStarts + [I + 1];
  var Parser := TFormTextParser.Create;
  var Root: TFormObjNode := nil;
  try
    Root := Parser.Parse(ASource);
    if Assigned(Root) then
      AddObject(Root);
  finally
    Root.Free;
    Parser.Free;
  end;
end;

{ a text in quotes, from where the file has it (the parser's value has no escapes, nor their places) }
procedure TFormTexts.AddText(AValue: TFormPropNode; const AText: TTermText; AIsLabels: Boolean);
begin
  if not HasHangul(AValue.Value) then
    Exit;
  var First := FStarts[AValue.Line - 1] + AValue.Col - 1;
  var Last := FStarts[AValue.EndLine - 1] + AValue.EndCol - 2;
  { after its name and = }
  if AValue.Name <> '' then
  begin
    First := Pos('=', FSource, First + Length(AValue.Name)) + 1;
    while (First < Last) and CharInSet(FSource[First], [' ', #9, #13, #10]) do
      Inc(First);
  end;
  { a comment in between: its place is not known }
  if (First >= Last) or (FSource[First] <> '"') or (FSource[Last] <> '"') then
    Exit;

  var Raw := Copy(FSource, First, Last - First + 1);
  if not Raw.StartsWith('"""') then
  begin
    var Place := 1;
    while Place < Length(Raw) do
    begin
      if Raw[Place] = '\' then
      begin
        var Stop := Place + 1;
        if Copy(Raw, Place, 3) = '\u{' then
          Stop := Max(Stop, Pos('}', Raw, Place));
        { (a quote still closes the word before it: "형"은) }
        for var I := Place to Stop do
          Raw[I] := if FSource[First + Place] = '"' then '"' else ' ';
        Place := Stop;
      end;
      Inc(Place);
    end;
  end;

  var Line := AValue.Line;
  while (Line < Length(FStarts)) and (FStarts[Line] <= First) do
    Inc(Line);
  var Rows := Raw.Split([#10]);
  for var Row := 0 to High(Rows) do
  begin
    var Item := AText;
    Item.Line := Line + Row;
    Item.Column := if Row = 0 then First - FStarts[Line - 1] + 1 else 1;
    Item.Text := Rows[Row].TrimRight([#13]);
    { field=what is shown }
    var Equal := Pos('=', Item.Text);
    if AIsLabels and (Equal > 0) then
      Item.Text := StringOfChar(' ', Equal) + Copy(Item.Text, Equal + 1, MaxInt);
    if HasHangul(Item.Text) then
      FTexts := FTexts + [Item];
  end;
end;

procedure TFormTexts.AddValue(AValue: TFormPropNode; const AComponent, APath, AName: string; AIsBound: Boolean);
begin
  { Header.Caption, Lines.Strings }
  var Name := LowerCase(AName);
  if Name.EndsWith('.strings') then
    Name := Copy(Name, 1, Length(Name) - Length('.strings'));
  Name := '|' + Copy(Name, Name.LastIndexOf('.') + 2, MaxInt) + '|';
  if AValue.Kind = vkString then
  begin
    var Item := Default(TTermText);
    Item.Component := AComponent;
    Item.Prop := APath;
    if ShownProperties.Contains(Name) then
      Item.Kind := ttForm
    else if ShownLists.Contains(Name) then
      Item.Kind := if AIsBound then ttFormValue else ttFormList
    else if ShownValues.Contains(Name) then
      Item.Kind := ttFormValue
    else
      Exit;
    AddText(AValue, Item, Name = '|fieldlabels|');
    Exit;
  end;
  { a list: of texts, or of objects with properties }
  for var I := 0 to AValue.Items.Count - 1 do
    AddValue(TFormPropNode(AValue.Items[I]), AComponent, APath + '[' + IntToStr(I) + ']', AName, AIsBound);
  for var I := 0 to AValue.Props.Count - 1 do
  begin
    var Prop := TFormPropNode(AValue.Props[I]);
    AddValue(Prop, AComponent, APath + '.' + Prop.Name, Prop.Name, AIsBound);
  end;
end;

procedure TFormTexts.AddObject(AObject: TFormObjNode);
begin
  { on a field: what its list has is what the data gets }
  var IsBound := False;
  for var I := 0 to AObject.Props.Count - 1 do
    IsBound := IsBound or SameText(TFormPropNode(AObject.Props[I]).Name, 'DataField');
  for var I := 0 to AObject.Props.Count - 1 do
  begin
    var Prop := TFormPropNode(AObject.Props[I]);
    AddValue(Prop, AObject.Name, Prop.Name, Prop.Name, IsBound);
  end;
  for var I := 0 to AObject.Children.Count - 1 do
    AddObject(TFormObjNode(AObject.Children[I]));
end;

function FormTexts(const ASource: string): TArray<TTermText>;
begin
  if not HasHangul(ASource) then
    Exit(nil);
  var Reader := TFormTexts.Create(ASource);
  try
    Result := Reader.FTexts;
  finally
    Reader.Free;
  end;
end;

function TermTexts(const AFileName, ASource: string): TArray<TTermText>;
begin
  Result := nil;
  if not HasTermTexts(AFileName) then
    Exit;
  if IsForm(AFileName) or IsPascal(AFileName) then
  begin
    Result := if IsForm(AFileName) then FormTexts(ASource) else PascalTexts(ASource);
    var Ignored := if IsForm(AFileName) then IgnoredFormLines(ASource) else IgnoredTermLines(ASource);
    for var I := 0 to High(Result) do
      Result[I].Ignored := Ignored.Contains('|' + IntToStr(Result[I].Line) + '|');
  end
  else
  begin
    var Lines := ASource.Replace(#13, '').Split([#10]);
    for var I := 0 to High(Lines) do
    begin
      var Item := Default(TTermText);
      if not LanguageLine(Lines[I], Item.Key, Item.Text) or not HasHangul(Item.Text) then
        Continue;
      Item.Line := I + 1;
      Item.Kind := ttLanguage;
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
  var Current := '';
  var Most := 0;
  for var Line in Lines do
  begin
    var Parts := Line.Split([#9]);
    if Length(Parts) < 2 then
      Continue;
    FTerms[Count].English := Parts[0];
    FTerms[Count].Korean := Parts[1];
    if Length(Parts) > 2 then
      FTerms[Count].Definition := Parts[2];
    if Length(Parts) > 4 then
    begin
      FTerms[Count].Kind := Parts[3];
      FTerms[Count].Count := StrToIntDef(Parts[4], 0);
    end;
    Inc(Count);
    if FTerms[Count - 1].Kind = 'name' then
      Continue;
    { a word's first is what the list uses most: one it uses less often does not make it a loan }
    var Word := LowerCase(Parts[0]);
    if Word <> Current then
    begin
      Current := Word;
      Most := FTerms[Count - 1].Count;
    end
    else if FTerms[Count - 1].Count < Most then
      Continue;
    var IsWord := Length(Word) >= 4;
    for var Letter in Word do
      IsWord := IsWord and IsLatin(Letter);
    IsWord := IsWord and not Parts[1].EndsWith('하다');
    if IsWord and not FLoans.ContainsKey(Word) and IsLoan(Word, Parts[1]) then
      FLoans.Add(Word, Parts[1]);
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

{ a TBX part of speech }
function KindOf(const APartOfSpeech: string): string;
begin
  Result := LowerCase(APartOfSpeech);
  if Result = 'propernoun' then
    Result := 'name';
end;

function ImportReference(const ATbxFile, AFileName: string): Integer;
const
  EntryEnd = '</termEntry>';
begin
  var Xml := TFile.ReadAllText(ATbxFile, TEncoding.UTF8);
  if Pos('<martif', Copy(Xml, 1, 1000)) = 0 then
    raise ETerms.CreateFmt('not a TBX file: %s', [ATbxFile]);
  Result := 0;
  { a pair once, with how often it is there }
  var Terms: TArray<TReferenceTerm> := nil;
  var Places := TDictionary<string, Integer>.Create;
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
        var Kinds := ElementTexts(English, '<termNote type="partOfSpeech"');
        var Kind := if Kinds <> nil then KindOf(Kinds[0]) else '';
        for var Term in ElementTexts(English, '<term ') do
          for var Translation in ElementTexts(Copy(Entry, Korean, MaxInt), '<term ') do
          begin
            var Pair := LowerCase(Term) + #9 + Translation;
            var Known: Integer;
            if Places.TryGetValue(Pair, Known) then
            begin
              Inc(Terms[Known].Count);
              { a name in one entry and a word in another: a word }
              if Terms[Known].Kind = 'name' then
                Terms[Known].Kind := Kind;
              Continue;
            end;
            var Item := Default(TReferenceTerm);
            Item.English := Term;
            Item.Korean := Translation;
            Item.Definition := if Definitions <> nil then Definitions[0] else '';
            Item.Kind := Kind;
            Item.Count := 1;
            if Result = Length(Terms) then
              SetLength(Terms, Max(1024, Result * 2));
            Terms[Result] := Item;
            Places.Add(Pair, Result);
            Inc(Result);
          end;
      end;
      Place := Pos('<termEntry', Xml, Last);
    end;
    if Result = 0 then
      raise ETerms.CreateFmt('no Korean terms in %s', [ATbxFile]);

    { a word's together: words before names, the most used first, else as the list had them }
    for var I := 0 to Result - 1 do
      Lines.AddObject(LowerCase(Terms[I].English) + #1 + (if Terms[I].Kind = 'name' then '1' else '0') +
        Format('%.6d%.7d', [999999 - Terms[I].Count, I]), TObject(NativeInt(I)));
    Lines.UseLocale := False;
    Lines.CaseSensitive := True;
    Lines.Sort;
    for var I := 0 to Lines.Count - 1 do
    begin
      var Item := Terms[NativeInt(Lines.Objects[I])];
      Lines[I] := string.Join(#9, [Item.English, Item.Korean, Item.Definition, Item.Kind, IntToStr(Item.Count)]);
    end;
    ForceDirectories(ExtractFilePath(AFileName));
    Lines.WriteBOM := False;
    Lines.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    Lines.Free;
    Places.Free;
  end;
end;

initialization
  LumiGlossaryFile := ExtractFilePath(ParamStr(0)) + 'data\terms.ko.json';
  Glossaries := TObjectDictionary<string, TKeptGlossary>.Create([doOwnsValues]);
  EnglishOfFolder := TObjectDictionary<string, TEnglishTexts>.Create([doOwnsValues]);

finalization
  EnglishOfFolder.Free;
  Glossaries.Free;

end.
