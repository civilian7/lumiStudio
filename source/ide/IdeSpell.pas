unit IdeSpell;

{ Spelling with Windows' spell checker (d7studio's): the words of a Pascal source's comments and strings, of a form's
  quoted values and of Markdown and text files, checked in the languages chosen (a word is wrong when every language
  finds it wrong); the editor's blue wavy underline, its suggestions, Add to Dictionary and Ignore, and Project >
  Check Spelling are made of it. The words a name is made of (CamelCase, digits, underscores, a dotted or called name)
  are not checked. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, Win32.Globalization;
{$ENDREGION}

type
  TSpellKind = (skPascal, skForm, skText);

  { a word to check: its line and column, from 0 }
  TSpellWord = record
    Line0, Column0: Integer;
    Text: string;
  end;

  TSpellChecker = class
  private
    FCheckers: TArray<ISpellChecker>;
    FLanguages: string;
    { a word's answer (wrong or not) and its suggestions, asked once }
    FKnown: TDictionary<string, Boolean>;
    FSuggested: TDictionary<string, TArray<string>>;
    FIgnored: TStringList;
  public
    { ALanguages: language tags ('en-US;de-DE'); the ones Windows has not got are left out }
    constructor Create(const ALanguages: string);
    destructor Destroy; override;
    { a language of them is there }
    function Available: Boolean;
    function IsWrong(const AWord: string): Boolean;
    function Suggestions(const AWord: string; AMax: Integer = 5): TArray<string>;
    { into the user's dictionary of the first language (Windows keeps it) }
    procedure AddWord(const AWord: string);
    { not marked again while the IDE runs }
    procedure IgnoreWord(const AWord: string);
    { the wrong words of a file's lines }
    function Check(const ALines: TArray<string>; AKind: TSpellKind): TArray<TSpellWord>;
    property Languages: string read FLanguages;
  end;

{ the kind of a file's text by its extension; False: not checked }
function SpellKindOf(const AFileName: string; out AKind: TSpellKind): Boolean;
{ the words to check of a file's lines (the comments and strings of a source, a form's quoted values, a text's words
  outside its code) }
function SpellWords(const ALines: TArray<string>; AKind: TSpellKind): TArray<TSpellWord>;
{ the language tags Windows can check }
function SpellLanguagesInstalled: TArray<string>;

implementation

{$REGION 'uses'}
uses
  Insight.Lexer, System.StrUtils, Win32.Foundation, Win32.Core.Shell, Win32.System.Com, Win32.Macros;
{$ENDREGION}

const
  CLSID_SpellCheckerFactory: TGUID = '{7AB36653-1796-484B-BDFA-E74F1DB7C1DC}';

function SpellKindOf(const AFileName: string; out AKind: TSpellKind): Boolean;
begin
  var Extension := LowerCase(ExtractFileExt(AFileName));
  Result := True;
  if (Extension = '.pas') or (Extension = '.fpr') or (Extension = '.dpr') or (Extension = '.fpk') or (Extension = '.dpk') or (Extension = '.inc') or (Extension = '.lpr') then
    AKind := skPascal
  else if Extension = '.form' then
    AKind := skForm
  else if (Extension = '.md') or (Extension = '.txt') or (Extension = '.markdown') then
    AKind := skText
  else
    Result := False;
end;

function IsLatinLetter(AChar: Char): Boolean;
begin
  Result := CharInSet(AChar, ['A'..'Z', 'a'..'z']) or ((AChar >= #$00C0) and (AChar <= #$024F) and (AChar <> #$00D7) and
    (AChar <> #$00F7));
end;

{ the words of a piece of text (a comment's, a string's) at its line and column; a word a name is made of left out }
procedure AddWordsOf(const AText: string; ALine0, AColumn0: Integer; var AWords: TArray<TSpellWord>);
begin
  var Index := 1;
  var Count := Length(AText);
  while Index <= Count do
  begin
    if not IsLatinLetter(AText[Index]) then
    begin
      Inc(Index);
      Continue;
    end;
    var Start := Index;
    { letters, an apostrophe between them (don't) }
    while (Index <= Count) and (IsLatinLetter(AText[Index]) or ((AText[Index] = '''') and (Index < Count) and
      IsLatinLetter(AText[Index + 1]) and (Index > Start))) do
      Inc(Index);
    var Word := Copy(AText, Start, Index - Start);
    var Before := if Start > 1 then AText[Start - 1] else ' ';
    var After := if Index <= Count then AText[Index] else ' ';
    var AfterNext := if Index < Count then AText[Index + 1] else ' ';
    { a command line's option (--uia, -o): a dash at the start of a token }
    var IsOption := (Before = '-') and ((Start <= 2) or CharInSet(AText[Start - 2], [' ', #9, '-', '''', '"', '(', '[', '=']));
    var IsName := IsOption or CharInSet(Before, ['.', '_', '$', '#', '@', '\', '/', '0'..'9', '<', '&', '%']) or
      CharInSet(After, ['_', '(', '0'..'9', '\', '/', '>', '[', ':']) or
      ((After = '.') and (IsLatinLetter(AfterNext) or (AfterNext = '_')));
    { CamelCase, ALLCAPS, a short one }
    if not IsName and (Length(Word) >= 3) then
    begin
      var Inner := False;
      for var Position := 2 to Length(Word) do
        if CharInSet(Word[Position], ['A'..'Z']) then
          Inner := True;
      if not Inner then
      begin
        var Found := Default(TSpellWord);
        Found.Line0 := ALine0;
        Found.Column0 := AColumn0 + Start - 1;
        Found.Text := Word;
        AWords := AWords + [Found];
      end;
    end;
    { a word with a digit or underscore in it: the rest of it too }
    while (Index <= Count) and (IsLatinLetter(AText[Index]) or CharInSet(AText[Index], ['0'..'9', '_'])) do
      Inc(Index);
  end;
end;

{ a string that is no text for people but a token for a program - one word with a sign in it ('--uia', 'utf-8',
  'Content-Type', 'a.b') or all small letters (a key, an id: 'selftest'). A one-word caption ('Cancle') is still
  checked: it has a capital and only letters }
function IsCodeToken(const AContent: string): Boolean;
begin
  var Token := Trim(AContent);
  if (Token = '') or (Token.IndexOfAny([' ', #9]) >= 0) then
    Exit(False);
  var HasCapital := False;
  for var Character in Token do
  begin
    if not IsLatinLetter(Character) then
      Exit(True);
    if CharInSet(Character, ['A'..'Z']) then
      HasCapital := True;
  end;
  Result := not HasCapital;
end;

{ a URL or a path in a piece of text blanked out (its words are no words) }
function WithoutLinks(const AText: string): string;
begin
  Result := AText;
  var At := Pos('://', Result);
  while At > 0 do
  begin
    var Start := At;
    while (Start > 1) and not CharInSet(Result[Start - 1], [' ', #9, '(', '<', '"', '''']) do
      Dec(Start);
    var Stop := At;
    while (Stop <= Length(Result)) and not CharInSet(Result[Stop], [' ', #9, ')', '>', '"', '''']) do
      Inc(Stop);
    for var Index := Start to Stop - 1 do
      Result[Index] := ' ';
    At := Pos('://', Result);
  end;
end;

function SpellWords(const ALines: TArray<string>; AKind: TSpellKind): TArray<TSpellWord>;
begin
  Result := nil;
  case AKind of
    skText:
      begin
        var InFence := False;
        for var Line0 := 0 to High(ALines) do
        begin
          var Text := ALines[Line0];
          if TrimLeft(Text).StartsWith('```') or TrimLeft(Text).StartsWith('~~~') then
          begin
            InFence := not InFence;
            Continue;
          end;
          { a fenced block, an indented one: code }
          if InFence or Text.StartsWith('    ') or Text.StartsWith(#9) then
            Continue;
          { `code` blanked out }
          var Plain := WithoutLinks(Text);
          var Tick := Pos('`', Plain);
          while Tick > 0 do
          begin
            var Close := Pos('`', Plain, Tick + 1);
            if Close = 0 then
              Break;
            for var Index := Tick to Close do
              Plain[Index] := ' ';
            Tick := Pos('`', Plain, Close + 1);
          end;
          AddWordsOf(Plain, Line0, 0, Result);
        end;
      end;
    skForm:
      for var Line0 := 0 to High(ALines) do
      begin
        { "Caption = "..."": the quoted values }
        var Text := ALines[Line0];
        var Quote := Pos('"', Text);
        while Quote > 0 do
        begin
          var Close := Quote + 1;
          while (Close <= Length(Text)) and (Text[Close] <> '"') do
          begin
            if Text[Close] = '\' then
              Inc(Close);
            Inc(Close);
          end;
          AddWordsOf(WithoutLinks(Copy(Text, Quote + 1, Close - Quote - 1)), Line0, Quote, Result);
          Quote := Pos('"', Text, Close + 1);
        end;
      end;
    skPascal:
      begin
        { a comment open over lines: a brace's or a bracket-star's (the character it opened with) }
        var Open := #0;
        for var Line0 := 0 to High(ALines) do
        begin
          var Text := ALines[Line0];
          var Index := 1;
          while Index <= Length(Text) do
          begin
            if Open <> #0 then
            begin
              { the comment goes on: up to its end }
              var Stop := if Open = '{' then Pos('}', Text, Index) else Pos('*)', Text, Index);
              var Last := if Stop = 0 then Length(Text) + 1 else Stop;
              AddWordsOf(WithoutLinks(Copy(Text, Index, Last - Index)), Line0, Index - 1, Result);
              if Stop = 0 then
                Index := Length(Text) + 1
              else
              begin
                Index := Stop + (if Open = '{' then 1 else 2);
                Open := #0;
              end;
              Continue;
            end;
            var Current := Text[Index];
            var Next := if Index < Length(Text) then Text[Index + 1] else #0;
            if (Current = '/') and (Next = '/') then
            begin
              AddWordsOf(WithoutLinks(Copy(Text, Index + 2, MaxInt)), Line0, Index + 1, Result);
              Break;
            end
            else if (Current = '{') and not IsBodyBrace(Text, Index) then
            begin
              { a compiler directive (a brace and a dollar sign) is no comment }
              if Next = '$' then
              begin
                var Stop := Pos('}', Text, Index);
                Index := if Stop = 0 then Length(Text) + 1 else Stop + 1;
              end
              else
              begin
                Open := '{';
                Inc(Index);
              end;
            end
            else if (Current = '(') and (Next = '*') then
            begin
              Open := '(';
              Inc(Index, 2);
            end
            else if Current = '''' then
            begin
              var Stop := Index + 1;
              while Stop <= Length(Text) do
              begin
                if Text[Stop] = '''' then
                begin
                  if (Stop < Length(Text)) and (Text[Stop + 1] = '''') then
                    Inc(Stop)
                  else
                    Break;
                end;
                Inc(Stop);
              end;
              { a doubled quote is one apostrophe; a %s of Format is no word }
              var Content := Copy(Text, Index + 1, Stop - Index - 1).Replace('''''', ' ''');
              if not IsCodeToken(Content) then
                AddWordsOf(WithoutLinks(Content), Line0, Index, Result);
              Index := Stop + 1;
            end
            else
              Inc(Index);
          end;
        end;
      end;
  end;
end;

{ the strings of an enumeration (freed as they come) }
function EnumStrings(AEnum: IEnumString; AMax: Integer): TArray<string>;
begin
  Result := nil;
  if AEnum = nil then
    Exit;
  var Item: PWSTR := nil;
  var Fetched: Longint := 0;
  while (Length(Result) < AMax) and (AEnum.Next(1, Item, @Fetched) = S_OK) and (Fetched = 1) do
  begin
    Result := Result + [string(PWideChar(Item))];
    CoTaskMemFree(Item);
  end;
end;

function Factory: ISpellCheckerFactory;
begin
  Result := nil;
  if not Succeeded(CoCreateInstance(CLSID_SpellCheckerFactory, nil, CLSCTX_INPROC_SERVER, ISpellCheckerFactory, Result)) then
    Result := nil;
end;

function SpellLanguagesInstalled: TArray<string>;
begin
  Result := nil;
  var Made := Factory;
  if Made = nil then
    Exit;
  var Tags: IEnumString := nil;
  if Succeeded(Made.get_SupportedLanguages(Tags)) then
    Result := EnumStrings(Tags, 200);
end;

{ TSpellChecker }

constructor TSpellChecker.Create(const ALanguages: string);
begin
  inherited Create;
  FLanguages := ALanguages;
  FKnown := TDictionary<string, Boolean>.Create;
  FSuggested := TDictionary<string, TArray<string>>.Create;
  FIgnored := TStringList.Create;
  FIgnored.CaseSensitive := False;
  FIgnored.Sorted := True;
  FIgnored.Duplicates := dupIgnore;
  var Made := Factory;
  if Made = nil then
    Exit;
  for var Tag in ALanguages.Split([';', ',', ' '], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Supported: BOOL := False;
    var Checker: ISpellChecker := nil;
    if Succeeded(Made.IsSupported(PWideChar(Tag), Supported)) and Supported and
      Succeeded(Made.CreateSpellChecker(PWideChar(Tag), Checker)) and (Checker <> nil) then
      FCheckers := FCheckers + [Checker];
  end;
end;

destructor TSpellChecker.Destroy;
begin
  FCheckers := nil;
  FKnown.Free;
  FSuggested.Free;
  FIgnored.Free;
  inherited;
end;

function TSpellChecker.Available: Boolean;
begin
  Result := Length(FCheckers) > 0;
end;

function TSpellChecker.IsWrong(const AWord: string): Boolean;
begin
  Result := False;
  if not Available or (FIgnored.IndexOf(AWord) >= 0) then
    Exit;
  var Key := AWord;
  if FKnown.TryGetValue(Key, Result) then
    Exit;
  { right in one of the languages: right }
  Result := True;
  for var Item in FCheckers do
  begin
    var Errors: IEnumSpellingError := nil;
    if not Succeeded(Item.Check(PWideChar(AWord), Errors)) or (Errors = nil) then
      Continue;
    var Error: ISpellingError := nil;
    var Wrong := False;
    while Errors.Next(Error) = S_OK do
    begin
      var Action: CORRECTIVE_ACTION := CORRECTIVE_ACTION_NONE;
      if Succeeded(Error.get_CorrectiveAction(Action)) and (Action <> CORRECTIVE_ACTION_NONE) then
        Wrong := True;
      Error := nil;
    end;
    if not Wrong then
    begin
      Result := False;
      Break;
    end;
  end;
  FKnown.AddOrSetValue(Key, Result);
end;

function TSpellChecker.Suggestions(const AWord: string; AMax: Integer): TArray<string>;
begin
  Result := nil;
  if FSuggested.TryGetValue(AWord, Result) then
    Exit(Copy(Result, 0, AMax));
  for var Item in FCheckers do
  begin
    var Found: IEnumString := nil;
    if Succeeded(Item.Suggest(PWideChar(AWord), Found)) then
      for var Suggestion in EnumStrings(Found, 10) do
        if (Suggestion <> AWord) and (IndexStr(Suggestion, Result) < 0) then
          Result := Result + [Suggestion];
  end;
  FSuggested.AddOrSetValue(AWord, Result);
  Result := Copy(Result, 0, AMax);
end;

procedure TSpellChecker.AddWord(const AWord: string);
begin
  if Available then
    FCheckers[0].Add(PWideChar(AWord));
  FKnown.Clear;
end;

procedure TSpellChecker.IgnoreWord(const AWord: string);
begin
  FIgnored.Add(AWord);
end;

function TSpellChecker.Check(const ALines: TArray<string>; AKind: TSpellKind): TArray<TSpellWord>;
begin
  Result := nil;
  if not Available then
    Exit;
  for var Word in SpellWords(ALines, AKind) do
    if IsWrong(Word.Text) then
      Result := Result + [Word];
end;

end.
