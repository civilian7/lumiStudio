unit IdeInsightApi;

{ The open API's sixth stage (ToolsAPI v2): the editor's extension points - code insight asked at a place
  (completions, the hint, the declaration, the references, the parameter hint, the outline, the file's problems),
  languages (a highlighter for extensions), the keys, refactorings run or previewed - commands (api\insight.json,
  language.json, keyboard.json, refactor.json), the plugins' ICodeInsightServices, ILanguageServices,
  IKeyboardServices and IRefactorServices on them. A plugin that answers code insight for its files registers an
  ICodeInsightProvider (Vcl.IdeServices, Ide.ToolsApi's InsightProviders): what it gives is in the editor and in these
  commands' answers. Lines and columns count from 1. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.Types, IdeTypes;
{$ENDREGION}

type
  TIdeInsightApi = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure RegisterCommands;
    { the hint over a place: the debugger's value aside, the declaration's and the providers' }
    function HoverAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): string;
    { the same as the editor's hint window draws it: the declaration coloured, its XML doc in its parts }
    function HoverHtmlAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): string;
  end;

{ a language registered for the file's extension (language.register): its name, '' none }
function RegisteredLanguageFor(const AFileName: string): string;
{ the providers' completions where the caret is: "text|description" }
function PluginCompletionItems(const APath: string; ALine, AColumn: Integer; const ALineText: string): TArray<string>;
{ the providers' problems in a file }
function PluginDiagnosticItems(const APath, AText: string): TArray<TDiagnostic>;

implementation

{$REGION 'uses'}
uses
  System.Math, System.TypInfo, System.Generics.Collections, System.Json, Vcl.TextEditor.Utils, Insight.Outline, Insight.Terms, Insight.Flow, Insight.Interfaces,
  Vcl.Base.Forms, Vcl.Commands, Vcl.IdeServices, IdeShell;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeInsightApiShell = class helper for TIdeInsightApi
    function Shell: TIdeShell; inline;
  end;

  TRegisteredLanguage = record
    Name, Extensions, HighlighterFile: string;
  end;

var
  GLanguages: TArray<TRegisteredLanguage>;

function TIdeInsightApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

function RegisteredLanguageFor(const AFileName: string): string;
begin
  Result := '';
  var Wanted := ',' + LowerCase(ExtractFileExt(AFileName)) + ',';
  if Wanted = ',,' then
    Exit;
  for var Language in GLanguages do
    if Pos(Wanted, Language.Extensions) > 0 then
      Exit(Language.Name);
end;

{ the providers' answers (each a JSON array) as their objects: freed by the caller with the holders }
function AnswerObjects(const AAnswers: TArray<string>; out AHolders: TArray<TJsonObject>): TArray<TJsonObject>;
begin
  Result := nil;
  AHolders := nil;
  for var Answer in AAnswers do
  begin
    var Holder := ParseJsonObject('{"a":' + Answer + '}');
    if Holder = nil then
      Continue;
    AHolders := AHolders + [Holder];
    if Holder.Types['a'] <> jdtArray then
      Continue;
    var Items := Holder.A['a'];
    for var Index := 0 to Items.Count - 1 do
      if Items.Types[Index] = jdtObject then
        Result := Result + [Items.O[Index]];
  end;
end;

procedure FreeHolders(const AHolders: TArray<TJsonObject>);
begin
  for var Holder in AHolders do
    Holder.Free;
end;

function PluginCompletionItems(const APath: string; ALine, AColumn: Integer; const ALineText: string): TArray<string>;
begin
  Result := nil;
  if not HasInsightProvider(APath) then
    Exit;
  var Holders: TArray<TJsonObject>;
  var Items := AnswerObjects(PluginCompletions(APath, ALine, AColumn, ALineText), Holders);
  try
    for var Item in Items do
      if Item.S['text'] <> '' then
        Result := Result + [Item.S['text'] + '|' + Item.S['description']];
  finally
    FreeHolders(Holders);
  end;
end;

function PluginDiagnosticItems(const APath, AText: string): TArray<TDiagnostic>;
begin
  Result := nil;
  if not HasInsightProvider(APath) then
    Exit;
  var Holders: TArray<TJsonObject>;
  var Items := AnswerObjects(PluginDiagnostics(APath, AText), Holders);
  try
    for var Item in Items do
    begin
      var Diagnostic := Default(TDiagnostic);
      Diagnostic.FileName := APath;
      Diagnostic.Line := Max(1, Item.I['line']);
      Diagnostic.Column := Max(1, Item.I['column']);
      Diagnostic.Severity := if Item.S['severity'] <> '' then LowerCase(Item.S['severity']) else 'warning';
      Diagnostic.Message := Item.S['message'];
      Diagnostic.Code := Item.S['code'];
      Result := Result + [Diagnostic];
    end;
  finally
    FreeHolders(Holders);
  end;
end;

constructor TIdeInsightApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  { the editor finds a registered language's highlighter here }
  HighlighterLookup := function(const ALangId: string): string
    begin
      Result := '';
      for var Language in GLanguages do
        if SameText(Language.Name, ALangId) then
          Exit(Language.HighlighterFile);
    end;
end;

function TIdeInsightApi.HoverAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): string;
begin
  Result := Shell.CodeInsight.DeclarationTip(AEditor, APosition);
  var Path := Shell.ModuleApi.PathOf(AEditor);
  if not HasInsightProvider(Path) then
    Exit;
  var Word := AEditor.WordAtTextPosition(APosition);
  for var Answer in PluginHover(Path, APosition.Line + 1, APosition.Char, Word) do
    Result := if Result <> '' then Result + sLineBreak + Answer else Answer;
end;

function TIdeInsightApi.HoverHtmlAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): string;
begin
  Result := Shell.CodeInsight.DeclarationTipHtml(AEditor, APosition);
  var Path := Shell.ModuleApi.PathOf(AEditor);
  if not HasInsightProvider(Path) then
    Exit;

  var Word := AEditor.WordAtTextPosition(APosition);
  for var Answer in PluginHover(Path, APosition.Line + 1, APosition.Char, Word) do
  begin
    var Shown := Answer.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace(sLineBreak, '<br>');
    Result := if Result <> '' then Result + '<hr dotted>' + Shown else '<html>' + Shown;
  end;
end;

{ the place the arguments name (line and column from 1; none: the caret's) }
function PlaceArg(AEditor: TCodeEditor; ACall: TCommandCall): TTextEditorTextPosition;
begin
  var Line := EnsureRange(ACall.ArgInt('line', AEditor.TextPosition.Line + 1), 1, Max(1, AEditor.Lines.Count));
  var LineText := if Line <= AEditor.Lines.Count then AEditor.Lines[Line - 1] else '';
  var Column := EnsureRange(ACall.ArgInt('column', AEditor.TextPosition.Char), 1, Length(LineText) + 1);
  Result := GetPosition(Column, Line - 1);
end;

{ an outline node and its children as JSON }
function OutlineDoc(ANode: TOutlineNode): TJsonObject;
begin
  var Kind := GetEnumName(TypeInfo(TOutlineKind), Ord(ANode.Kind));
  Kind := LowerCase(Copy(Kind, 3, 1)) + Copy(Kind, 4, MaxInt);
  Result := JsonObjectOf(['kind', Kind, 'name', ANode.Name, 'detail', ANode.Detail, 'line', ANode.Line, 'column',
    ANode.Column, 'endLine', ANode.EndLine]);
  if ANode.Count > 0 then
  begin
    var Children := TJsonArray.Create;
    for var Index := 0 to ANode.Count - 1 do
      Children.Add(OutlineDoc(ANode[Index]));
    Result.A['children'] := Children;
  end;
end;

function WordList(const AWords: TArray<string>): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Word in AWords do
    Result.Add(Word);
end;

{ the glossary for a file or a folder }
function NeededGlossary(const AFolder: string): TGlossary;
begin
  Result := GlossaryFor(AFolder);
  if Result = nil then
    raise ETerms.Create('no glossary (terms.ko.json)');
end;

function TermDoc(const AFinding: TTermFinding; ALine, AColumn: Integer; const AKey: string): TJsonObject;
begin
  Result := JsonObjectOf(['line', ALine, 'column', AColumn, 'found', AFinding.Found, 'use', AFinding.Use, 'english',
    AFinding.English, 'note', AFinding.Note, 'sure', AFinding.Sure, 'key', AKey, 'message', AFinding.Message]);
end;

procedure RegisterTermCommands(AShell: TIdeShell);
begin
  RegisterCommand('terms.find', function: string begin Result := 'The glossary''s word'; end,
    procedure(ACall: TCommandCall)
    begin
      var Glossary := NeededGlossary(AShell.FFolder);
      var Entries := TJsonArray.Create;
      for var Entry in Glossary.Find(ACall.ArgText('word')) do
        Entries.Add(JsonObjectOf(['en', WordList(Entry.English), 'use', Entry.Use, 'also', WordList(Entry.Also), 'avoid',
          WordList(Entry.Avoid), 'note', Entry.Note]));
      var References := TJsonArray.Create;
      if FileExists(ReferenceFileName) then
      begin
        var Reference := TTermReference.Create(ReferenceFileName);
        try
          for var Term in Reference.Find(ACall.ArgText('word'), 12) do
            References.Add(JsonObjectOf(['en', Term.English, 'ko', Term.Korean, 'definition', Term.Definition,
              'kind', Term.Kind, 'count', Term.Count]));
        finally
          Reference.Free;
        end;
      end;
      ACall.ResultDoc := JsonObjectOf(['glossary', Entries, 'reference', References, 'file', Glossary.FileName]);
    end, 'editor', '', '', '', AShell);
  RegisterCommand('terms.check', function: string begin Result := 'Words the glossary says not to write'; end,
    procedure(ACall: TCommandCall)
    begin
      var Findings := TJsonArray.Create;
      var Count := 1;
      if ACall.ArgText('text') <> '' then
      begin
        for var Finding in NeededGlossary(AShell.FFolder).Check(ACall.ArgText('text'), ACall.ArgText('english')) do
          Findings.Add(TermDoc(Finding, 1, Finding.Column, ''));
      end
      else
      begin
        var Path := ACall.ArgText('path');
        Path := if Path <> '' then ExpandFileName(Path) else AShell.ModuleApi.PathOf(AShell.ModuleApi.EditorOf(''));
        if not HasTermTexts(Path) then
          raise ETerms.CreateFmt('not a Pascal source, a form file or a Korean .lang file: %s', [Path]);
        var Glossary := NeededGlossary(ExtractFileDir(Path));
        var Texts := TermTexts(Path, AShell.UnitText(Path));
        Count := Length(Texts);
        for var Text in Texts do
          if not Text.Ignored then
            for var Finding in Glossary.Check(Text.Text, Text.English) do
              Findings.Add(TermDoc(Finding, Text.Line, Text.Column + Finding.Column - 1, Text.Key));
      end;
      ACall.ResultDoc := JsonObjectOf(['findings', Findings, 'texts', Count]);
    end, 'editor', '', '', '', AShell);
end;

procedure RegisterPhraseCommands(AShell: TIdeShell);
begin
  RegisterCommand('phrases.find', function: string begin Result := 'The sentences screens share'; end,
    procedure(ACall: TCommandCall)
    begin
      var Glossary := if AShell.FFolder <> '' then GlossaryOf(AShell.FFolder) else nil;
      var Tone := ACall.ArgText('tone');
      if Tone = '' then
        Tone := if Assigned(Glossary) then Glossary.Tone else 'formal';
      if not IsPhraseTone(Tone) then
        raise ETerms.CreateFmt('no such tone: %s (formal, friendly, brief)', [Tone]);
      var Domain := ACall.ArgText('domain');
      var Items := TJsonArray.Create;
      for var Phrase in FindPhrases(PhrasesFor(Glossary), ACall.ArgText('words')) do
      begin
        if (Domain <> '') and not SameText(Phrase.Domain, Domain) then
          Continue;
        var Binds: Boolean;
        Items.Add(JsonObjectOf(['id', Phrase.Id, 'text', Phrase.Text(Tone), 'en', Phrase.English, 'kind', Phrase.Kind,
          'when', Phrase.Usage, 'domain', Phrase.Domain, 'code', PhraseCode(Phrase.Text(Tone), Binds)]));
      end;
      ACall.ResultDoc := JsonObjectOf(['tone', Tone, 'phrases', Items]);
    end, 'editor', '', '', '', AShell);
end;

procedure TIdeInsightApi.RegisterCommands;
const
  RefactorKinds: array[0..17] of string = ('declareVariable', 'declareField', 'extractMethod', 'introduceVariable',
    'inlineVariable', 'introduceField', 'safeDelete', 'encapsulateField', 'completeCase', 'removeWith',
    'convertToFormat', 'constParameters', 'extractInterface', 'extractSuperclass', 'changeParams', 'pullMembersUp',
    'pushMembersDown', 'cleanUses');
begin
  var Shell := Self.Shell;
  var Api := Self;
  RegisterTermCommands(Shell);
  RegisterPhraseCommands(Shell);

  { code insight at a place }
  RegisterCommand('insight.complete', function: string begin Result := 'Completions at a place'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Place := PlaceArg(Editor, ACall);
      Editor.TextPosition := Place;
      var LineText := if Place.Line < Editor.Lines.Count then Editor.Lines[Place.Line] else '';
      { what is typed of the name before the place: the completions start with it }
      var Start := Place.Char;
      while (Start > 1) and CharInSet(LineText[Start - 1], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Dec(Start);
      var Typed := Copy(LineText, Start, Place.Char - Start);
      var Params := Default(TCompletionProposalParams);
      Params.Items := TTextEditorCompletionProposalItems.Create;
      try
        Shell.CodeInsight.CompletionExecute(Editor, Params);
        var Items := TJsonArray.Create;
        var Limit := ACall.ArgInt('limit', 200);
        for var Item in Params.Items do
          if (Items.Count < Limit) and ((Typed = '') or SameText(Copy(Item.Keyword, 1, Length(Typed)), Typed)) then
            Items.Add(JsonObjectOf(['text', Item.Keyword, 'description', Item.Description]));
        ACall.ResultDoc := JsonObjectOf(['typed', Typed, 'items', Items]);
      finally
        Params.Items.Free;
      end;
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.hover', function: string begin Result := 'The hint at a place'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      ACall.Result := Api.HoverAt(Editor, PlaceArg(Editor, ACall));
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.definition', function: string begin Result := 'The declaration of the name at a place'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var TargetFile: string;
      var Line, Column: Integer;
      var Node: TOutlineNode;
      if not Shell.CodeInsight.DeclarationAt(Editor, PlaceArg(Editor, ACall), TargetFile, Line, Column, Node) then
        ACall.ResultDoc := JsonObjectOf(['found', False])
      else
        ACall.ResultDoc := JsonObjectOf(['found', True, 'file', TargetFile, 'line', Line, 'column', Column, 'name',
          if Assigned(Node) then Node.Name else '', 'detail', if Assigned(Node) then Node.Detail else '']);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.references', function: string begin Result := 'The places of the name at a place'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Name: string;
      var FormHandler: Boolean;
      var Places := TJsonArray.Create;
      for var Spot in Shell.Refactoring.RenameSpots(Editor, PlaceArg(Editor, ACall), Name, FormHandler) do
        Places.Add(JsonObjectOf(['file', Spot.FileName, 'line', Spot.Line, 'column', Spot.Column, 'text', Spot.Text]));
      ACall.ResultDoc := JsonObjectOf(['name', Name, 'places', Places]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.parameterHint', function: string begin Result := 'The parameter hint at a place'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      Editor.TextPosition := PlaceArg(Editor, ACall);
      var Signature, Marked: string;
      var Argument: Integer;
      if Shell.CodeInsight.ParameterHint(Editor, Signature, Marked, Argument) then
        ACall.ResultDoc := JsonObjectOf(['found', True, 'signature', Signature, 'parameter', Marked, 'index',
          Argument])
      else
        ACall.ResultDoc := JsonObjectOf(['found', False]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.interfaceGaps', function: string begin Result := 'What the classes of a file lack of their interfaces'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Path := Shell.ModuleApi.PathOf(Editor);
      var Outline := Shell.CodeInsight.Outlines.Outline(Path, Editor.Text);
      var Find := Shell.CodeInsight.TypeFinder(Editor);
      var Gaps := TJsonArray.Create;
      for var TypeNode in Outline.Types do
        if TypeNode.Kind = okClass then
          for var Gap in InterfaceGaps(TypeNode, Find) do
            Gaps.Add(JsonObjectOf(['class', TypeNode.Name, 'line', TypeNode.Line, 'interface', Gap.InterfaceName,
              'member', Gap.Member.Name, 'signature', Gap.Member.Detail, 'kind',
              if Gap.Kind = igDifferent then 'different' else 'missing']));
      ACall.ResultDoc := JsonObjectOf(['gaps', Gaps]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.implementInterfaces', function: string begin Result := 'Give a class what its interfaces ask for'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Changes := Shell.CodeInsight.ImplementInterfacesAt(Editor, PlaceArg(Editor, ACall).Line,
        SameText(ACall.ArgText('properties'), 'true'));
      ACall.ResultDoc := JsonObjectOf(['changes', Changes]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.updateImplementers', function: string begin Result := 'Bring the classes implementing an interface in line with it'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      ACall.ResultDoc := JsonObjectOf(['classes', Shell.CodeInsight.UpdateImplementers(Editor, PlaceArg(Editor, ACall).Line)]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.interfaceLinks', function: string begin Result := 'The interface methods a method implements, the methods implementing it'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Path := Shell.ModuleApi.PathOf(Editor);
      var Line0 := PlaceArg(Editor, ACall).Line;
      var PlacesDoc := function(const ANames: TArray<string>; const APlaces: TArray<TCodePlace>): TJsonArray
        begin
          Result := TJsonArray.Create;
          for var Index := 0 to High(ANames) do
            Result.Add(JsonObjectOf(['name', ANames[Index], 'file', APlaces[Index].FileName, 'line', APlaces[Index].Line]));
        end;
      var Implements: TJsonArray := nil;
      var ImplementedBy: TJsonArray := nil;
      for var Mark in Shell.CodeInsight.OverrideMarks(Editor, Path) do
        if (Mark.Line0 = Line0) and (Implements = nil) then
        begin
          Implements := PlacesDoc(Mark.Implements, Mark.ImplementsPlaces);
          ImplementedBy := PlacesDoc(Mark.ImplementedBy, Mark.ImplementedPlaces);
        end;
      if Implements = nil then
      begin
        Implements := TJsonArray.Create;
        ImplementedBy := TJsonArray.Create;
      end;
      ACall.ResultDoc := JsonObjectOf(['implements', Implements, 'implementedBy', ImplementedBy]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('refactor.extractInterfaceAt', function: string begin Result := 'Extract an interface from the class at a place'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      Editor.TextPosition := PlaceArg(Editor, ACall);
      ACall.ResultDoc := JsonObjectOf(['done', Shell.Refactoring.ExtractInterface(Editor, ACall.ArgText('name'))]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.outline', function: string begin Result := 'A file''s outline'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Path := Shell.ModuleApi.PathOf(Editor);
      var Outline := Shell.CodeInsight.Outlines.Outline(Path, Editor.Text);
      var Nodes := TJsonArray.Create;
      if Assigned(Outline) then
        for var Index := 0 to Outline.Root.Count - 1 do
          Nodes.Add(OutlineDoc(Outline.Root[Index]));
      ACall.ResultDoc := JsonObjectOf(['unit', if Assigned(Outline) then Outline.UnitName else '', 'nodes', Nodes]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.flowchart', function: string begin Result := 'The flowchart of the routine at a place, with the flow of its data'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Lines := Editor.Text.Replace(#13#10, #10).Split([#10]);
      var Chart := ParseFlowAt(Lines, PlaceArg(Editor, ACall).Line + 1);
      try
        if Chart.Failed <> '' then
        begin
          ACall.ResultDoc := JsonObjectOf(['found', False, 'reason', Chart.Failed]);
          Exit;
        end;
        var Nodes := TJsonArray.Create;
        for var Node in Chart.Nodes do
        begin
          var Kind := GetEnumName(TypeInfo(TFlowKind), Ord(Node.Kind));
          var Reads := TJsonArray.Create;
          for var Name in Node.Reads do
            Reads.Add(Name);
          var Writes := TJsonArray.Create;
          for var Name in Node.Writes do
            Writes.Add(Name);
          var Reaching := TJsonArray.Create;
          for var Reach in Node.Reaching do
          begin
            var Defs := TJsonArray.Create;
            for var Def in Reach.Defs do
              Defs.Add(Def);
            Reaching.Add(JsonObjectOf(['name', Reach.Name, 'definitions', Defs]));
          end;
          Nodes.Add(JsonObjectOf(['id', Node.Id, 'kind', LowerCase(Copy(Kind, 3, MaxInt)), 'text', Node.Text, 'line',
            Node.Line, 'reads', Reads, 'writes', Writes, 'reaching', Reaching]));
        end;
        var Variables := TJsonArray.Create;
        for var Name in Chart.Variables do
          Variables.Add(Name);
        ACall.ResultDoc := JsonObjectOf(['found', True, 'routine', Chart.RoutineName, 'line', Chart.Line, 'endLine',
          Chart.EndLine, 'variables', Variables, 'nodes', Nodes, 'mermaid', FlowSource(Chart, ACall.ArgText('variable'))]);
      finally
        Chart.Free;
      end;
    end, 'editor', '', '', '', Shell);
  RegisterCommand('insight.check', function: string begin Result := 'A file''s problems, checked now'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Path := Shell.ModuleApi.PathOf(Editor);
      Shell.Diagnostics.QuickCheck(Editor, Path);
      var Problems := TJsonArray.Create;
      for var Diagnostic in Shell.Diagnostics.QuickDiagnostics do
        if SameText(Diagnostic.FileName, Path) then
          Problems.Add(JsonObjectOf(['line', Diagnostic.Line, 'column', Diagnostic.Column, 'severity',
            Diagnostic.Severity, 'message', Diagnostic.Message, 'code', Diagnostic.Code]));
      ACall.ResultDoc := JsonObjectOf(['path', Path, 'problems', Problems]);
    end, 'editor', '', '', '', Shell);

  { languages }
  RegisterCommand('language.register', function: string begin Result := 'Register a language'; end,
    procedure(ACall: TCommandCall)
    begin
      var Language: TRegisteredLanguage;
      Language.Name := Trim(ACall.ArgText('name'));
      Language.HighlighterFile := ExpandFileName(ACall.ArgText('highlighter'));
      if Language.Name = '' then
        raise Exception.Create('needs a name');
      if not FileExists(Language.HighlighterFile) then
        raise Exception.Create('no highlighter file ' + Language.HighlighterFile);
      Language.Extensions := ',' + LowerCase(ACall.ArgText('extensions')).Replace(' ', '') + ',';
      for var Index := High(GLanguages) downto 0 do
        if SameText(GLanguages[Index].Name, Language.Name) then
          Delete(GLanguages, Index, 1);
      GLanguages := GLanguages + [Language];
      { the files of its extensions already open: coloured by it }
      for var Index := 0 to Shell.Tabs.PageCount - 1 do
      begin
        var Page := Shell.Tabs.Pages[Index];
        if (Page.ControlCount > 0) and (Page.Controls[0] is TCodeEditor) and
          (RegisteredLanguageFor(Page.Hint) = Language.Name) then
          TCodeEditor(Page.Controls[0]).SetLanguage(Language.Name);
      end;
    end, 'editor', '', '', '', Shell);
  RegisterCommand('language.list', function: string begin Result := 'Languages'; end,
    procedure(ACall: TCommandCall)
    begin
      var Languages := TJsonArray.Create;
      for var Language in GLanguages do
        Languages.Add(JsonObjectOf(['name', Language.Name, 'extensions', Language.Extensions.Trim([',']),
          'highlighter', Language.HighlighterFile, 'registered', True]));
      var Builtin := TDictionary<string, string>.Create;
      try
        var Kinds := HighlighterKinds;
        for var I := 0 to Kinds.Count - 1 do
        begin
          var Extension := Kinds.Names[I];
          var Highlighter := Kinds.ValueFromIndex[I];
          if Builtin.ContainsKey(Highlighter) then
            Builtin[Highlighter] := Builtin[Highlighter] + ',' + Extension
          else
            Builtin.Add(Highlighter, Extension);
        end;
        for var Pair in Builtin do
          Languages.Add(JsonObjectOf(['name', Pair.Key, 'extensions', Pair.Value, 'highlighter',
            FindHighlighterFile(Pair.Key), 'registered', False]));
      finally
        Builtin.Free;
      end;
      ACall.ResultDoc := JsonObjectOf(['languages', Languages]);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('language.forFile', function: string begin Result := 'A file''s language'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.Result := HighlighterFor(ACall.ArgText('path'));
    end, 'editor', '', '', '', Shell);

  { keys }
  RegisterCommand('keyboard.bindings', function: string begin Result := 'The keys and their commands'; end,
    procedure(ACall: TCommandCall)
    begin
      var Bindings := TJsonArray.Create;
      for var Id in CommandIds do
      begin
        var Command := FindCommand(Id);
        if Assigned(Command) and (Command.Shortcut <> '') then
          Bindings.Add(JsonObjectOf(['key', Command.Shortcut, 'command', Id, 'title', Command.Caption]));
      end;
      ACall.ResultDoc := JsonObjectOf(['bindings', Bindings]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('keyboard.commandFor', function: string begin Result := 'The command a key runs'; end,
    procedure(ACall: TCommandCall)
    begin
      var Command := CommandForShortcut(ACall.ArgText('key'));
      ACall.Result := if Assigned(Command) then Command.Name else '';
    end, 'tools', '', '', '', Shell);

  { refactorings }
  RegisterCommand('refactor.kinds', function: string begin Result := 'The refactorings refactor.run knows'; end,
    procedure(ACall: TCommandCall)
    begin
      var Kinds := TJsonArray.Create;
      for var Kind in RefactorKinds do
        Kinds.Add(Kind);
      ACall.ResultDoc := JsonObjectOf(['kinds', Kinds]);
    end, 'refactor', '', '', '', Shell);
  RegisterCommand('refactor.renameAt', function: string begin Result := 'Rename the name at a place'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var OldName: string;
      var FormHandler: Boolean;
      var Spots := Shell.Refactoring.RenameSpots(Editor, PlaceArg(Editor, ACall), OldName, FormHandler);
      if Length(Spots) = 0 then
        raise Exception.Create('no name to rename there');
      var NewName := Trim(ACall.ArgText('newName'));
      if not IsValidIdent(NewName) then
        raise Exception.Create('newName: an identifier');
      var Places := TJsonArray.Create;
      for var Spot in Spots do
        Places.Add(JsonObjectOf(['file', Spot.FileName, 'line', Spot.Line, 'column', Spot.Column, 'text', Spot.Text]));
      var Conflict := Shell.Refactoring.RenameConflict(Editor, PlaceArg(Editor, ACall), Spots, OldName, NewName);
      var Changed := 0;
      if ACall.ArgText('preview', 'false') <> 'true' then
        Changed := Shell.ApplyRename(Spots, OldName, NewName, FormHandler);
      ACall.ResultDoc := JsonObjectOf(['oldName', OldName, 'places', Places, 'conflict', Conflict, 'changed', Changed]);
    end, 'refactor', '', '', '', Shell);
  RegisterCommand('refactor.run', function: string begin Result := 'Run a refactoring at a place'; end,
    procedure(ACall: TCommandCall)
    begin
      var Kind := ACall.ArgText('kind');
      var Known := False;
      for var Each in RefactorKinds do
        Known := Known or (Each = Kind);
      if not Known then
        raise Exception.Create('kind: one of refactor.kinds');
      var Editor := Shell.ModuleApi.EditorOf(ACall.ArgText('path'));
      var Place := PlaceArg(Editor, ACall);
      Editor.TextPosition := Place;
      if ACall.HasArg('endLine') then
      begin
        var LastLine := EnsureRange(ACall.ArgInt('endLine', Place.Line + 1), 1, Max(1, Editor.Lines.Count));
        var LastText := if LastLine <= Editor.Lines.Count then Editor.Lines[LastLine - 1] else '';
        var Finish := GetPosition(EnsureRange(ACall.ArgInt('endColumn', Length(LastText) + 1), 1,
          Length(LastText) + 1), LastLine - 1);
        Editor.SelectionStartPosition := Place;
        Editor.SelectionEndPosition := Finish;
      end;
      var Name := ACall.ArgText('name');
      var TypeName := ACall.ArgText('type', 'Integer');
      var Before := Editor.Text;
      var Previewed := ACall.ArgText('preview', 'false') = 'true';
      var Refactor := Shell.Refactoring;
      { no dialog for it: the API is the one asking }
      var WasUnattended := Vcl.Base.Forms.Application.Unattended;
      Vcl.Base.Forms.Application.Unattended := True;
      { a preview puts the editor's text back: the other files are not written }
      Refactor.EditorOnly := Previewed;
      var Done := False;
      try
        if Kind = 'declareVariable' then Done := Refactor.DeclareVariable(Editor, Name, TypeName)
        else if Kind = 'declareField' then Done := Refactor.DeclareField(Editor, Name, TypeName)
        else if Kind = 'extractMethod' then Done := Refactor.ExtractMethod(Editor, Name)
        else if Kind = 'introduceVariable' then Done := Refactor.IntroduceVariable(Editor, Name)
        else if Kind = 'inlineVariable' then Done := Refactor.InlineVariable(Editor)
        else if Kind = 'introduceField' then Done := Refactor.IntroduceField(Editor, Name)
        else if Kind = 'safeDelete' then Done := Refactor.SafeDelete(Editor)
        else if Kind = 'encapsulateField' then Done := Refactor.EncapsulateField(Editor)
        else if Kind = 'completeCase' then Done := Refactor.CompleteCase(Editor)
        else if Kind = 'removeWith' then Done := Refactor.RemoveWith(Editor)
        else if Kind = 'convertToFormat' then Done := Refactor.ConvertToFormat(Editor)
        else if Kind = 'constParameters' then Done := Refactor.ConstParameters(Editor)
        else if Kind = 'extractInterface' then Done := Refactor.ExtractInterface(Editor, Name)
        else if Kind = 'extractSuperclass' then Done := Refactor.ExtractSuperclass(Editor, Name)
        else if Kind = 'changeParams' then Done := Refactor.ChangeParams(Editor, ACall.ArgText('parameters'))
        else if Kind = 'pullMembersUp' then Done := Refactor.MoveMember(Editor, True)
        else if Kind = 'pushMembersDown' then Done := Refactor.MoveMember(Editor, False)
        else if Kind = 'cleanUses' then
        begin
          Refactor.CleanUsesCommand;
          Done := Editor.Text <> Before;
        end;
      finally
        Refactor.EditorOnly := False;
        Vcl.Base.Forms.Application.Unattended := WasUnattended;
      end;
      var After := Editor.Text;
      var Changes := TJsonArray.Create;
      for var Line in Shell.ChangedLines(Before, After) do
        Changes.Add(Line);
      if Previewed and (After <> Before) then
        ReplaceEditorText(Editor, Before);
      ACall.ResultDoc := JsonObjectOf(['done', Done and (After <> Before), 'applied', Done and not Previewed and
        (After <> Before), 'changes', Changes, 'text', if Previewed then After else '']);
    end, 'refactor', '', '', '', Shell);
end;

end.
