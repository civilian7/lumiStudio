unit LumiTerms;

(* lumi terms: the words of the Korean screens (Insight.Terms, terms.ko.json) from the command line, for a person and
  for an AI that is about to write one:

    lumi terms find <word>                   what the glossary has for a word, English or Korean; and the reference list's
    lumi terms check [folder|file] [--changed] [--reference]
                                             the Korean texts that have a word to avoid (LUMI4100, an error when it is
                                             sure). --changed: only on lines git has as changed (against HEAD).
                                             --reference: also where the reference list takes the English word over
                                             and the text does not (LUMI4101, a hint)
                                             --unused: also the words of a glossary's "ignore" that kept nothing from
                                             being found (LUMI4102, a hint)
    lumi terms ignore [word] [--in=phrase] [--remove]
                                             a word not to check in this project ("ignore" of its terms.ko.json, made
                                             over lumi's when there is none); without a word: what is ignored
    lumi terms import <file.tbx>             a terminology list (Microsoft's TBX) as the reference list of this computer *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Terms;
{$ENDREGION}

type
  { a text a check found something in }
  TTermHit = record
    FileName: string;
    Line, Column: Integer;
    Key: string;
    { a form's: Button1.Caption }
    Place: string;
    { from the reference list, not from the glossary }
    IsReference: Boolean;
    Finding: TTermFinding;
  end;

{ the files' texts checked. AShipped: the glossary for files with none above them ('' none); AChangedOnly: lines git has
  as changed; AReference (nil: none). AGlossaries: the ones that judged }
function CheckTerms(const AFiles: TArray<string>; const AFolder, AShipped: string; AChangedOnly: Boolean;
  AReference: TTermReference; out ATexts: Integer; out AGlossaries: TArray<TGlossary>): TArray<TTermHit>;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.Generics.Collections, System.IOUtils, LumiRun;
{$ENDREGION}

function Git(const AFolder: string; const AArguments: array of string): string;
begin
  var Output: RawByteString;
  if RunCapture('git', AArguments, AFolder, False, nil, Output) <> 0 then
    raise ETerms.CreateFmt('--changed needs a git working copy: %s', [AFolder]);
  SetCodePage(Output, CP_UTF8, False);
  Result := UTF8ToString(Output).Replace(#13, '');
end;

{ the changed lines below AFolder: |12|13| by a file's full name in lower case, | for all of a new file }
function ChangedLines(const AFolder: string): TDictionary<string, string>;
begin
  Result := TDictionary<string, string>.Create;
  try
    var Root := IncludeTrailingPathDelimiter(Git(AFolder, ['rev-parse', '--show-toplevel']).Trim.Replace('/', '\'));
    for var Name in Git(AFolder, ['-c', 'core.quotepath=false', 'ls-files', '--others', '--exclude-standard']).Split([#10]) do
      if Name <> '' then
        Result.AddOrSetValue(LowerCase(ExpandFileName(IncludeTrailingPathDelimiter(AFolder) + Name.Replace('/', '\'))), '|');

    var Current := '';
    for var Line in Git(AFolder, ['-c', 'core.quotepath=false', 'diff', '-U0', '--no-color', '--no-ext-diff', '--src-prefix=a/',
      '--dst-prefix=b/', 'HEAD', '--', '.']).Split([#10]) do
      if Line.StartsWith('+++ b/') then
      begin
        Current := LowerCase(Root + Line.Substring(6).TrimRight([#9]).Replace('/', '\'));
        Result.AddOrSetValue(Current, '||');
      end
      else if Line.StartsWith('+++ ') then
        Current := ''
      else if Line.StartsWith('@@ ') and (Current <> '') then
      begin
        { @@ -12,3 +15,2 @@: two lines from 15 }
        var Place := Line.Substring(Line.IndexOf('+') + 1);
        Place := Place.Substring(0, Place.IndexOf(' '));
        var Parts := Place.Split([',']);
        var First := StrToIntDef(Parts[0], 0);
        var Count := if Length(Parts) > 1 then StrToIntDef(Parts[1], 0) else 1;
        var Lines := Result[Current];
        for var I := First to First + Count - 1 do
          Lines := Lines + IntToStr(I) + '|';
        Result[Current] := Lines;
      end;
  except
    Result.Free;
    raise;
  end;
end;

function CheckTerms(const AFiles: TArray<string>; const AFolder, AShipped: string; AChangedOnly: Boolean;
  AReference: TTermReference; out ATexts: Integer; out AGlossaries: TArray<TGlossary>): TArray<TTermHit>;
begin
  Result := nil;
  AGlossaries := nil;
  ATexts := 0;
  var Changed: TDictionary<string, string> := nil;
  var Seen := TDictionary<string, string>.Create;
  try
    if AChangedOnly then
      Changed := ChangedLines(AFolder);
    { the sources first: a .lang file made from them repeats their texts, and is not where to correct them }
    var Files: TArray<string> := nil;
    for var Pass := 0 to 1 do
      for var Name in AFiles do
        if HasTermTexts(Name) and (SameText(ExtractFileExt(Name), '.lang') = (Pass = 1)) then
          Files := Files + [Name];

    for var Name in Files do
    begin
      var Lines := '|';
      if Assigned(Changed) and not Changed.TryGetValue(LowerCase(ExpandFileName(Name)), Lines) then
        Continue;
      var Glossary := GlossaryOf(ExtractFileDir(Name));
      if (Glossary = nil) and (AShipped <> '') then
        Glossary := GlossaryIn(AShipped);
      var IsKnown := Glossary = nil;
      for var Judge in AGlossaries do
        IsKnown := IsKnown or (Judge = Glossary);
      if not IsKnown then
        AGlossaries := AGlossaries + [Glossary];
      for var Text in TermTexts(Name, TFile.ReadAllText(Name, TEncoding.UTF8)) do
      begin
        if (Lines <> '|') and not Lines.Contains('|' + IntToStr(Text.Line) + '|') then
          Continue;
        if Text.Key <> '' then
        begin
          var IsSource := not SameText(ExtractFileExt(Name), '.lang');
          if IsSource then
            Seen.AddOrSetValue(Text.Key, '')
          else if Seen.ContainsKey(Text.Key) then
            Continue;
        end;
        Inc(ATexts);
        if Text.Ignored then
          Continue;

        var Hit := Default(TTermHit);
        Hit.FileName := Name;
        Hit.Line := Text.Line;
        Hit.Key := Text.Key;
        Hit.Place := if Text.Component <> '' then Text.Component + '.' + Text.Prop else Text.Key;
        if Assigned(Glossary) then
          for var Finding in Glossary.Check(Text.Text, Text.English) do
          begin
            Hit.Finding := Finding;
            Hit.Column := Text.Column + Finding.Column - 1;
            Result := Result + [Hit];
          end;
        if Assigned(AReference) then
          for var Finding in AReference.Check(Text.Text, Text.English, Glossary) do
          begin
            Hit.Finding := Finding;
            Hit.Column := Text.Column;
            Hit.IsReference := True;
            Result := Result + [Hit];
          end;
      end;
    end;
  finally
    Seen.Free;
    Changed.Free;
  end;
end;

end.
