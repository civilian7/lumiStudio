unit IdeDiagnostics;

{ Error Insight and quick fixes: the diagnostics of the last check and of the quick syntax check as marks in the editors, the check after typing stops, and what Alt+Enter and a mark's fixes offer - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.Timers, System.Json, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe,
  System.Generics.Collections, IdeTypes, IdeSpell, IdeStructSearch, Insight.TermFix;
{$ENDREGION}

type
  { an editor's spelling marks and the text they were found in (the same text: not checked again) }
  TSpellMarks = record
    Text: string;
    Markers: TArray<TEditorMarker>;
  end;

  TIdeDiagnostics = class
  private
    FSpell: TSpellChecker;
    FSpellMarks: TDictionary<string, TSpellMarks>;
    { the inspections' marks of each file, and the saved patterns they were found with }
    FPatternMarks: TDictionary<string, TSpellMarks>;
    FPatternsFound: string;
    { the words to avoid of each file checked, and what they become }
    FTermFixes: TDictionary<string, TArray<TTermFix>>;
    { the projects checked in this run: each has a copy of its own (its place here, a folder of InsightShadow) }
    FInsightProjects: TArray<string>;
    { a change came while a check ran: checked again after it }
    FInsightAgain: Boolean;
    function TermDiagnostics(const AFileName, AText: string): TArray<TDiagnostic>;
    function InsightCopyOf(const AFolder: string): string;
    procedure CopyForInsight(const AFolder, ACopy: string);
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { Error Insight: the check after typing stops, one at a time; the errors it found }
    InsightTimer: Vcl.Timers.TTimer;
    InsightRunning: Boolean;
    InsightErrors, InsightWarnings: Integer;
    { the last check's diagnostics (lumi check, a build) with the folder they name files in and where that
      is, and the quick syntax check's of the edited units (Insight.Syntax: at once, without the compiler) }
    CheckedDiagnostics: TArray<TDiagnostic>;
    CheckedFrom, CheckedTo: string;
    QuickDiagnostics: TArray<TDiagnostic>;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { Windows' spell checker in the languages of the options (made again when they change) }
    function Spell: TSpellChecker;
    { an editor's misspelled words as blue wavy marks: the suggestions, Add to Dictionary and Ignore their fixes }
    function SpellingMarkers(AEditor: TCodeEditor; const AFileName: string): TArray<TEditorMarker>;
    { Your Inspections: a warning at each match of a saved structural pattern marked an inspection, its replacement
      the quick fix (a Pascal source) }
    function PatternMarkers(AEditor: TCodeEditor; const AFileName: string): TArray<TEditorMarker>;
    { Delphi's Error Insight: the diagnostics as wavy underlines in the open editors (errors red, warnings
      amber) - after a build, and after typing stops (a check of the project with the unsaved texts, in a
      copy of the folder, beside the IDE); AFrom..ATo maps a copy's paths back to the project's }
    procedure MarkDiagnostics(const ADiagnostics: TArray<TDiagnostic>; const AFrom: string = ''; const ATo: string = '');
    { the marks again: the last check's and the quick ones (a line the check marked is not marked twice) }
    procedure ShowDiagnostics;
    { an editor's text through the quick syntax check (a Pascal source); its marks shown }
    procedure QuickCheck(AEditor: TCodeEditor; const AFileName: string);
    { its quick marks go with it: the Error List has the open files' }
    procedure FileClosed(const AFileName: string);
    procedure InsightTick(Sender: TObject);
    function InsightShadow: string;
    { Alt+Enter: what can be done for the name at the caret - "uses:<Unit>" for each unit that declares it,
      "var" and "field" (declare it); the menu runs the chosen one }
    function QuickFixes(AEditor: TCodeEditor): TArray<string>;
    procedure ApplyQuickFix(AEditor: TCodeEditor; const AFix: string);
    procedure QuickFixCommand;
    { a diagnostic's quick fixes (the editor's marker fixes): text the editor puts, or a refactoring the IDE makes (#1 id) }
    { a compiler warning or hint with its number ("(4035) ..."): the line between the directives PUSH, WARN n OFF and POP
      (CnPack's Insert $WARN, kept to the one line) }
    function WarningOffFixes(AEditor: TCodeEditor; const ADiagnostic: TDiagnostic; ALine0: Integer): TArray<TEditorMarkerFix>;
    function DiagnosticFixes(AEditor: TCodeEditor; const ADiagnostic: TDiagnostic; ALine0, AColumn0: Integer;
      ASole: Boolean): TArray<TEditorMarkerFix>;
    procedure ApplyEditorFix(AEditor: TCodeEditor; const AFix: TEditorMarkerFix);
    function DiagnosticsDoc: TJsonArray;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.IOUtils, System.TypInfo, Win32.UI.WindowsAndMessaging, Win32.System.Threading,
  Vcl.Commands, Vcl.Styles, Vcl.IdeServices, Vcl.Clipbrd, System.Lang, System.Hangul, Insight.Syntax, Insight.Inspections, Insight.Tests, Insight.Terms, LumiLint, Insight.Outline,
  Vcl.Bar, Vcl.Controls, Vcl.Dock.Types, Vcl.Buttons, Vcl.Labels, Vcl.Inspector.Rtti, Vcl.Themes, Vcl.TextEditor.KeyCommands, Vcl.Direct2D,
  IdeShell, IdeStrings, IdeMenus, IdeInsightApi, LumiProjectFile, IdeToolPaths, IdeTermFix;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeDiagnosticsShell = class helper for TIdeDiagnostics
    function Shell: TIdeShell; inline;
  end;

function TIdeDiagnosticsShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

type
  { a quick fix's menu item }
  TQuickFixHolder = class(TComponent)
  public
    Shell: TIdeShell;
    Fix: string;
    { a diagnostic's fix (Fix empty) }
    MarkerFix: TEditorMarkerFix;
    procedure Click(Sender: TObject);
  end;

procedure TQuickFixHolder.Click(Sender: TObject);
begin
  if Fix = '' then
    Shell.Diagnostics.ApplyEditorFix(Shell.ActiveEditor, MarkerFix)
  else
    Shell.Diagnostics.ApplyQuickFix(Shell.ActiveEditor, Fix);
end;

constructor TIdeDiagnostics.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  FSpellMarks := TDictionary<string, TSpellMarks>.Create;
  FTermFixes := TDictionary<string, TArray<TTermFix>>.Create;
  FPatternMarks := TDictionary<string, TSpellMarks>.Create;
end;

destructor TIdeDiagnostics.Destroy;
begin
  FSpell.Free;
  FSpellMarks.Free;
  FTermFixes.Free;
  FPatternMarks.Free;
  inherited;
end;

function TIdeDiagnostics.Spell: TSpellChecker;
begin
  if Assigned(FSpell) and (FSpell.Languages <> Shell.Options.SpellLanguages) then
  begin
    FreeAndNil(FSpell);
    FSpellMarks.Clear;
  end;
  if FSpell = nil then
    FSpell := TSpellChecker.Create(Shell.Options.SpellLanguages);
  Result := FSpell;
end;

function TIdeDiagnostics.SpellingMarkers(AEditor: TCodeEditor; const AFileName: string): TArray<TEditorMarker>;
begin
  Result := nil;
  var Kind: TSpellKind;
  if not Shell.Options.Spelling or not SpellKindOf(AFileName, Kind) then
    Exit;
  var Text := AEditor.Text;
  var Known: TSpellMarks;
  if FSpellMarks.TryGetValue(LowerCase(AFileName), Known) and (Known.Text = Text) then
    Exit(Known.Markers);
  for var Word in Spell.Check(Text.Replace(#13, '').Split([#10]), Kind) do
  begin
    var Marker := Default(TEditorMarker);
    Marker.Range.StartLine := Word.Line0 + 1;
    Marker.Range.StartColumn := Word.Column0 + 1;
    Marker.Range.EndLine := Word.Line0 + 1;
    Marker.Range.EndColumn := Word.Column0 + 1 + Length(Word.Text);
    Marker.Message := SRes(@SSpellUnknown, [Word.Text]);
    Marker.Severity := esInfo;
    for var Suggestion in Spell.Suggestions(Word.Text) do
    begin
      var Fix := Default(TEditorMarkerFix);
      Fix.Title := Suggestion;
      Fix.Range := Marker.Range;
      Fix.NewText := Suggestion;
      Marker.Fixes := Marker.Fixes + [Fix];
    end;
    var Add := Default(TEditorMarkerFix);
    Add.Title := SRes(@SSpellAdd);
    Add.Range := Marker.Range;
    Add.NewText := #1'spell.add:' + Word.Text;
    var Ignore := Add;
    Ignore.Title := SRes(@SSpellIgnore);
    Ignore.NewText := #1'spell.ignore:' + Word.Text;
    Marker.Fixes := Marker.Fixes + [Add, Ignore];
    Result := Result + [Marker];
  end;
  Known.Text := Text;
  Known.Markers := Result;
  FSpellMarks.AddOrSetValue(LowerCase(AFileName), Known);
end;

function TIdeDiagnostics.PatternMarkers(AEditor: TCodeEditor; const AFileName: string): TArray<TEditorMarker>;
begin
  Result := nil;
  var Extension := LowerCase(ExtractFileExt(AFileName));
  if (Extension <> '.pas') and not IsProgramFileName(Extension) and not IsPackageFileName(Extension) then
    Exit;
  if FPatternsFound <> Shell.Options.StructPatterns then
  begin
    FPatternMarks.Clear;
    FPatternsFound := Shell.Options.StructPatterns;
  end;
  var Text := AEditor.Text.Replace(#13, '');
  var Known: TSpellMarks;
  if FPatternMarks.TryGetValue(LowerCase(AFileName), Known) and (Known.Text = Text) then
    Exit(Known.Markers);
  for var Saved in StructSavedFromJson(Shell.Options.StructPatterns) do
  begin
    if not Saved.Inspection then
      Continue;
    var Pattern: TStructPattern := nil;
    try
      Pattern := TStructPattern.Create(Saved.Pattern);
    except
      on EStructPattern do
        Continue;
    end;
    try
      for var Found in Pattern.Find(Text) do
      begin
        var Marker := Default(TEditorMarker);
        var EndLine, EndColumn: Integer;
        StructPlaceOf(Text, Found.EndOffset, EndLine, EndColumn);
        Marker.Range.StartLine := Found.Line;
        Marker.Range.StartColumn := Found.Column;
        Marker.Range.EndLine := EndLine;
        Marker.Range.EndColumn := EndColumn;
        Marker.Message := SRes(@SStructInspectionMessage, [Saved.Pattern]);
        Marker.Severity := esWarning;
        if Saved.Replacement <> '' then
        begin
          var Fix := Default(TEditorMarkerFix);
          Fix.NewText := Pattern.Replacement(Found, Saved.Replacement);
          Fix.Title := SRes(@SStructInspectionFix, [Fix.NewText]);
          Fix.Range := Marker.Range;
          Marker.Fixes := [Fix];
        end;
        Result := Result + [Marker];
      end;
    finally
      Pattern.Free;
    end;
  end;
  Known.Text := Text;
  Known.Markers := Result;
  FPatternMarks.AddOrSetValue(LowerCase(AFileName), Known);
end;

function TIdeDiagnostics.DiagnosticsDoc: TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Diagnostic in Shell.FDiagnostics do
    Result.Add(JsonObjectOf(['file', Diagnostic.FileName, 'line', Diagnostic.Line, 'column', Diagnostic.Column,
      'severity', Diagnostic.Severity, 'message', Diagnostic.Message]));
end;

function TIdeDiagnostics.QuickFixes(AEditor: TCodeEditor): TArray<string>;
begin
  Result := nil;
  if AEditor = nil then
    Exit;
  var Name := AEditor.WordAtTextPosition(AEditor.TextPosition);
  if not IsValidIdent(Name) then
    Exit;
  { declared elsewhere: its unit into uses (not one this unit uses already) }
  var Own := ParseOutline(AEditor.Text);
  try
    for var UnitName in Shell.CodeInsight.UnitsDeclaring(AEditor, Name) do
    begin
      var Used := SameText(UnitName, Own.UnitName);
      for var Already in Own.UsedUnits do
        if SameText(Already, UnitName) then
          Used := True;
      if not Used then
        Result := Result + ['uses:' + UnitName];
    end;
  finally
    Own.Free;
  end;
  Result := Result + ['var', 'field'];
end;

procedure TIdeDiagnostics.ApplyQuickFix(AEditor: TCodeEditor; const AFix: string);
begin
  if AEditor = nil then
    Exit;
  if AFix.StartsWith('uses:') then
    Shell.AddUsesUnit(AEditor, Copy(AFix, 6, MaxInt), True)
  else if AFix = 'var' then
    Shell.Refactoring.DeclareCommand(False)
  else if AFix = 'field' then
    Shell.Refactoring.DeclareCommand(True);
end;

procedure TIdeDiagnostics.QuickFixCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  { a check that failed: the value it got; the caret line's diagnostics' fixes (each title once), then the name's }
  var MarkerFixes: TArray<TEditorMarkerFix> := nil;
  var ValueFix: TEditorMarkerFix;
  if Shell.Testing.ValueFix(Editor, Editor.TextPosition.Line, ValueFix) then
    MarkerFixes := [ValueFix];
  for var Fix in Editor.LineMarkerFixes(Editor.TextPosition.Line) do
  begin
    var Seen := False;
    for var Have in MarkerFixes do
      Seen := Seen or (Have.Title = Fix.Title);
    if not Seen then
      MarkerFixes := MarkerFixes + [Fix];
  end;
  var Fixes := if MarkerFixes = nil then QuickFixes(Editor) else nil;
  { an unknown name (its fixes declare it): the units that declare it as well }
  var Unknown := False;
  for var Fix in MarkerFixes do
    Unknown := Unknown or Fix.NewText.StartsWith(#1'var:');
  if Unknown then
    for var Fix in QuickFixes(Editor) do
      if Fix.StartsWith('uses:') then
        Fixes := Fixes + [Fix];
  if (Fixes = nil) and (MarkerFixes = nil) then
    Exit;
  var Popup := TPopupMenu.Create(Shell);
  for var MarkerFix in MarkerFixes do
  begin
    var Holder := TQuickFixHolder.Create(Popup);
    Holder.Shell := Shell;
    Holder.MarkerFix := MarkerFix;
    Popup.AddItem(MarkerFix.Title, Holder.Click);
  end;
  for var Fix in Fixes do
  begin
    var Holder := TQuickFixHolder.Create(Popup);
    Holder.Shell := Shell;
    Holder.Fix := Fix;
    var Title := if Fix.StartsWith('uses:') then Format(SRes(@SQuickFixUses), [Copy(Fix, 6, MaxInt)])
      else if Fix = 'var' then PlainCaption(SRes(@SCmdRefactorDeclareVariable)) else PlainCaption(SRes(@SCmdRefactorDeclareField));
    Popup.AddItem(Title, Holder.Click);
  end;
  { at the mouse (the caret's place on the screen is the editor's) }
  var At: TPoint;
  GetCursorPos(At);
  Popup.Popup(At.X, At.Y);
end;

procedure TIdeDiagnostics.MarkDiagnostics(const ADiagnostics: TArray<TDiagnostic>; const AFrom, ATo: string);
begin
  CheckedDiagnostics := ADiagnostics;
  CheckedFrom := AFrom;
  CheckedTo := ATo;
  ShowDiagnostics;
end;

function TIdeDiagnostics.TermDiagnostics(const AFileName, AText: string): TArray<TDiagnostic>;
begin
  Result := nil;
  var TermFixesFound: TArray<TTermFix> := nil;
  FTermFixes.Remove(LowerCase(AFileName));
  var Glossary: TGlossary := nil;
  try
    Glossary := GlossaryFor(ExtractFileDir(AFileName));
  except
    { the glossary is being written: when it can be read again }
    on Exception do
      Exit;
  end;
  if Glossary = nil then
    Exit;
  var Personal: TGlossary := nil;
  try
    Personal := PersonalGlossary;
  except
    { not to be read: nothing of it }
    on Exception do ;
  end;
  TermFixesFound := TermFixes(AFileName, AText, Glossary, Personal);
  FTermFixes.Add(LowerCase(AFileName), TermFixesFound);
  for var I := 0 to High(TermFixesFound) do
  begin
    var Fix := TermFixesFound[I];
    { one word, several to choose from }
    if (I > 0) and (TermFixesFound[I - 1].Line = Fix.Line) and (TermFixesFound[I - 1].Column = Fix.Column) then
      Continue;
    var Diagnostic := Default(TDiagnostic);
    Diagnostic.FileName := AFileName;
    Diagnostic.Line := Fix.Line;
    Diagnostic.Column := Fix.Column;
    Diagnostic.Severity := if Fix.Sure then 'warning' else 'hint';
    Diagnostic.Message := Fix.Message + ' (LUMI4100)';
    Diagnostic.Code := 'terms';
    Result := Result + [Diagnostic];
  end;
end;

procedure TIdeDiagnostics.QuickCheck(AEditor: TCodeEditor; const AFileName: string);
begin
  var Kept: TArray<TDiagnostic> := nil;
  for var Diagnostic in QuickDiagnostics do
    if not SameText(Diagnostic.FileName, AFileName) then
      Kept := Kept + [Diagnostic];
  var Extension := LowerCase(ExtractFileExt(AFileName));
  if (Extension = '.pas') or (Extension = '.fpr') or (Extension = '.dpr') or (Extension = '.fpk') or (Extension = '.dpk') or (Extension = '.pp') or (Extension = '.lpr') then
    for var Found in QuickSyntaxErrors(AEditor.Text) do
    begin
      var Diagnostic: TDiagnostic;
      Diagnostic.FileName := AFileName;
      Diagnostic.Line := Found.Line;
      Diagnostic.Column := Found.Column;
      Diagnostic.Severity := 'error';
      Diagnostic.Message := Found.Message;
      Kept := Kept + [Diagnostic];
    end;
  if Shell.Options.Inspections and ((Extension = '.pas') or (Extension = '.fpr') or (Extension = '.dpr') or (Extension = '.fpk') or (Extension = '.dpk') or (Extension = '.pp') or
    (Extension = '.lpr')) then
  begin
    { the project's own choice (.lumiproj "lint") over the options }
    var Rules := LintRulesIn(Shell.FFolder);
    for var Inspection in CodeInspections(AEditor.Text) do
    begin
      if Shell.Options.DisabledInspections.Contains(',' + Inspection.Kind + ',') or not Rules.Reports(Inspection.Kind, True) then
        Continue;
      var Diagnostic: TDiagnostic;
      Diagnostic.FileName := AFileName;
      Diagnostic.Line := Inspection.Line;
      Diagnostic.Column := Inspection.Column;
      Diagnostic.Severity := if Rules.IsError(Inspection.Kind) then 'error' else 'warning';
      Diagnostic.Message := Format('%s (%s)', [Inspection.Message, InspectionCode(Inspection.Kind)]);
      Diagnostic.Code := Inspection.Kind;
      Kept := Kept + [Diagnostic];
    end;
  end;
  { words the glossary says not to write (terms.ko.json in the file's folder or above it, else lumi's) }
  if Shell.Options.Inspections and HasTermTexts(AFileName) then
    Kept := Kept + TermDiagnostics(AFileName, AEditor.Text);
  { a class behind its interfaces, an interface its classes are behind }
  Kept := Kept + Shell.CodeInsight.InterfaceDiagnostics(AEditor, AFileName);
  { the plugins' providers for the file (ICodeInsightProvider) }
  Kept := Kept + PluginDiagnosticItems(AFileName, AEditor.Text);
  QuickDiagnostics := Kept;
  ShowDiagnostics;
  Shell.MessageArea.RefillErrors;
end;

procedure TIdeDiagnostics.FileClosed(const AFileName: string);
begin
  FTermFixes.Remove(LowerCase(AFileName));
  var Kept: TArray<TDiagnostic> := nil;
  for var Diagnostic in QuickDiagnostics do
    if not SameText(Diagnostic.FileName, AFileName) then
      Kept := Kept + [Diagnostic];
  if Length(Kept) = Length(QuickDiagnostics) then
    Exit;
  QuickDiagnostics := Kept;
  Shell.MessageArea.RefillErrors;
end;

procedure TIdeDiagnostics.ShowDiagnostics;
begin
  { the check's files where they are, then the quick marks on lines it has not marked }
  var ADiagnostics: TArray<TDiagnostic> := nil;
  for var Diagnostic in CheckedDiagnostics do
  begin
    { lumi's inspections (LUMI40..): an open file's are QuickDiagnostics, as the text is now }
    if Diagnostic.Code.StartsWith('LUMI40') then
      Continue;
    var Mapped := Diagnostic;
    if (CheckedFrom <> '') and SameText(Copy(Mapped.FileName, 1, Length(CheckedFrom)), CheckedFrom) then
      Mapped.FileName := CheckedTo + Copy(Mapped.FileName, Length(CheckedFrom) + 1, MaxInt);
    ADiagnostics := ADiagnostics + [Mapped];
  end;
  for var Quick in QuickDiagnostics do
  begin
    var Marked := False;
    for var Diagnostic in ADiagnostics do
      if (Diagnostic.Line = Quick.Line) and SameText(ExpandFileName(Diagnostic.FileName), ExpandFileName(Quick.FileName)) then
        Marked := True;
    if not Marked then
      ADiagnostics := ADiagnostics + [Quick];
  end;
  var AFrom := '';
  var ATo := '';
  { what the status bar counts: also of files that are not open }
  InsightErrors := 0;
  InsightWarnings := 0;
  for var Diagnostic in ADiagnostics do
    if Diagnostic.Message.StartsWith('(10026)') then
      Continue
    else if SameText(Diagnostic.Severity, 'error') or SameText(Diagnostic.Severity, 'fatal') then
      Inc(InsightErrors)
    else if SameText(Diagnostic.Severity, 'warning') then
      Inc(InsightWarnings);
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
  begin
    var Page := Shell.Tabs.Pages[Index];
    if (Page.ControlCount = 0) or not (Page.Controls[0] is TCodeEditor) then
      Continue;
    var Editor := TCodeEditor(Page.Controls[0]);
    var Markers: TArray<TEditorMarker> := nil;
    for var Diagnostic in ADiagnostics do
    begin
      var FileName := Diagnostic.FileName;
      if (AFrom <> '') and SameText(Copy(FileName, 1, Length(AFrom)), AFrom) then
        FileName := ATo + Copy(FileName, Length(AFrom) + 1, MaxInt);
      if not SameText(ExpandFileName(FileName), ExpandFileName(Page.Hint)) or (Diagnostic.Line < 1) then
        Continue;
      { the compiler's closing "There were N errors" is no place in the code }
      if Diagnostic.Message.StartsWith('(10026)') then
        Continue;
      var IsError := SameText(Diagnostic.Severity, 'error') or SameText(Diagnostic.Severity, 'fatal');
      { a hint (an unused local variable): grey, the code it marks not needed }
      var IsHint := SameText(Diagnostic.Severity, 'hint');
      if not IsError and not IsHint and not SameText(Diagnostic.Severity, 'warning') then
        Continue;
      { the identifier at the column (columns from 0 here), at least one character }
      var Line0 := Diagnostic.Line - 1;
      if Line0 >= Editor.Lines.Count then
        Continue;
      var LineText := Editor.Lines[Line0];
      var StartCol := Max(0, Diagnostic.Column - 1);
      var EndCol := StartCol;
      while (EndCol < Length(LineText)) and CharInSet(LineText[EndCol + 1], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(EndCol);
      if EndCol = StartCol then
        EndCol := Min(StartCol + 1, Max(Length(LineText), StartCol + 1));
      { what nothing uses (a hint, a unit of uses): faded - a declaration of that name alone, its whole line }
      var Faded := Shell.Options.FadeUnused and (IsHint or Diagnostic.Message.Contains(' is not used here'));
      var Sole := False;
      if IsHint then
      begin
        var Name := Copy(LineText, StartCol + 1, EndCol - StartCol);
        var Declared := Trim(LineText);
        var Lowered := LowerCase(Declared);
        for var Keyword in ['procedure ', 'function ', 'constructor ', 'destructor ', 'property ', 'class procedure ',
          'class function ', 'const ', 'type ', 'var '] do
          if Lowered.StartsWith(Keyword) then
          begin
            Declared := TrimLeft(Copy(Declared, Length(Keyword) + 1, MaxInt));
            Break;
          end;
        { the line declares this name and no other: "Name: T;", "procedure Name(...);" }
        var AfterName := TrimLeft(Copy(Declared, Length(Name) + 1, MaxInt));
        if (Name <> '') and SameText(Copy(Declared, 1, Length(Name)), Name) and (AfterName <> '') and
          CharInSet(AfterName[1], [':', '(', ';', '=']) then
          Sole := True;
        if Sole and Faded then
        begin
          StartCol := Length(LineText) - Length(TrimLeft(LineText));
          EndCol := Length(TrimRight(LineText));
        end;
      end;
      var Marker: TEditorMarker;
      Marker.Range.StartLine := Line0 + 1;
      Marker.Range.StartColumn := StartCol + 1;
      Marker.Range.EndLine := Line0 + 1;
      Marker.Range.EndColumn := EndCol + 1;
      Marker.Message := Diagnostic.Message;
      Marker.Title := '';
      Marker.Severity := if IsError then esError else if IsHint then esHint else esWarning;
      Marker.Faded := Faded;
      Marker.Fixes := DiagnosticFixes(Editor, Diagnostic, Line0, Max(0, Diagnostic.Column - 1), Sole) +
        WarningOffFixes(Editor, Diagnostic, Line0);
      Markers := Markers + [Marker];
    end;
    Markers := Markers + SpellingMarkers(Editor, Page.Hint) + PatternMarkers(Editor, Page.Hint);
    Editor.SetMarkers(Markers);
  end;
end;

function TIdeDiagnostics.WarningOffFixes(AEditor: TCodeEditor; const ADiagnostic: TDiagnostic;
  ALine0: Integer): TArray<TEditorMarkerFix>;
begin
  Result := nil;
  if SameText(ADiagnostic.Severity, 'error') or not ADiagnostic.Message.StartsWith('(') or (ALine0 < 0) or
    (ALine0 + 1 >= AEditor.Lines.Count) then
    Exit;
  var Number := Copy(ADiagnostic.Message, 2, Pos(')', ADiagnostic.Message) - 2);
  if (Number = '') or (StrToIntDef(Number, -1) < 0) then
    Exit;
  var LineText := AEditor.Lines[ALine0];
  var Indent := Copy(LineText, 1, Length(LineText) - Length(TrimLeft(LineText)));
  var Fix: TEditorMarkerFix;
  Fix.Title := Format(SRes(@SFixWarnOff), [Number]);
  Fix.Range.StartLine := ALine0 + 1;
  Fix.Range.StartColumn := 1;
  Fix.Range.EndLine := ALine0 + 2;
  Fix.Range.EndColumn := 1;
  Fix.NewText := Indent + '{$PUSH}{$WARN ' + Number + ' OFF}' + sLineBreak + LineText + sLineBreak + Indent + '{$POP}' +
    sLineBreak;
  Result := [Fix];
end;

function TIdeDiagnostics.DiagnosticFixes(AEditor: TCodeEditor; const ADiagnostic: TDiagnostic; ALine0, AColumn0: Integer;
  ASole: Boolean): TArray<TEditorMarkerFix>;
begin
  Result := nil;
  var LineText := AEditor.Lines[ALine0];
  { the compiler's: a missing ; then do of - put after the code before the token it found (the line above when that
    token starts its line; not after a // comment) }
  var Message_ := ADiagnostic.Message;
  var ExpectedAt := Pos('" expected but ', Message_);
  var SyntaxAt := Pos('Syntax error, "', Message_);
  if (SyntaxAt > 0) and (ExpectedAt > SyntaxAt) then
  begin
    var WantedAt := SyntaxAt + Length('Syntax error, "');
    var Wanted := UpperCase(Copy(Message_, WantedAt, ExpectedAt - WantedAt));
    var Inserted := if Wanted = ';' then ';' else if (Wanted = 'THEN') or (Wanted = 'DO') or (Wanted = 'OF') then
      ' ' + LowerCase(Wanted) else '';
    if Inserted = '' then
      Exit;
    var AtLine := ALine0;
    var AtColumn := Min(AColumn0, Length(LineText));
    if Trim(Copy(LineText, 1, AtColumn)) = '' then
    begin
      AtLine := ALine0 - 1;
      while (AtLine >= 0) and (Trim(AEditor.Lines[AtLine]) = '') do
        Dec(AtLine);
      if (AtLine < 0) or AEditor.Lines[AtLine].Contains('//') then
        Exit;
      AtColumn := Length(TrimRight(AEditor.Lines[AtLine]));
    end
    else
      while (AtColumn > 0) and (LineText[AtColumn] = ' ') do
        Dec(AtColumn);
    Exit([TextFix(Format(SRes(@SFixInsert), [Trim(Inserted)]), AtLine, AtColumn + 1, AtColumn + 1, Inserted)]);
  end;
  { an unknown name: the names like it in the unit (a typing slip), then declare it }
  var UnknownAt := Pos('Identifier not found "', Message_);
  if UnknownAt > 0 then
  begin
    var Name := Copy(Message_, UnknownAt + Length('Identifier not found "'), MaxInt);
    Name := Copy(Name, 1, Pos('"', Name) - 1);
    if not IsValidIdent(Name) or not SameText(Copy(LineText, AColumn0 + 1, Length(Name)), Name) then
      Exit;
    for var Similar in SimilarNames(AEditor.Text, Name) do
      Result := Result + [TextFix(Format(SRes(@SFixSimilarName), [Similar]), ALine0, AColumn0 + 1,
        AColumn0 + 1 + Length(Name), Similar)];
    var Place := IntToStr(ALine0) + ':' + IntToStr(AColumn0);
    Result := Result + [IdeFix(PlainCaption(SRes(@SCmdRefactorDeclareVariable)), 'var:' + Place),
      IdeFix(PlainCaption(SRes(@SCmdRefactorDeclareField)), 'field:' + Place)];
    Exit;
  end;
  { a word to avoid: what to write, here or in the file; not checked in this project, by this user, here }
  if ADiagnostic.Code = 'terms' then
  begin
    var Word := Copy(Message_, 2, Pos('": ', Message_) - 2);
    if Word = '' then
      Exit;
    var Fixes: TArray<TTermFix>;
    if FTermFixes.TryGetValue(LowerCase(ADiagnostic.FileName), Fixes) then
      for var Fix in Fixes do
      begin
        if (Fix.Line <> ALine0 + 1) or (Fix.Column <> AColumn0 + 1) or (Fix.LineText <> LineText) then
          Continue;
        Result := Result + [TextFix(JosaFormat(SRes(@STermReplace), [Fix.Use]), ALine0, Fix.Column, Fix.Column + Length(Fix.OldText),
          Fix.NewText)];
        var Same := Length(SameTermFixes(Fixes, Fix));
        if Same > 1 then
          Result := Result + [IdeFix(Format(SRes(@STermReplaceAll), [Fix.Use, Same]), Format('terms.all:%d:%d:%s',
            [Fix.Line, Fix.Column, Fix.Use]))];
      end;
    Result := Result + [IdeFix(Format(SRes(@STermIgnoreProject), [Word]), 'terms.project:' + Word),
      IdeFix(Format(SRes(@STermIgnoreUser), [Word]), 'terms.user:' + Word)];
    if LineText.Contains(#39) and not LineText.Contains(#39#39#39) and not SameText(ExtractFileExt(ADiagnostic.FileName), '.lang') then
      Result := Result + [IdeFix(SRes(@STermIgnoreHere), 'terms.here:' + IntToStr(ALine0 + 1))];
    Exit;
  end;
  { a class behind its interfaces: implement what they ask (and their properties); an interface: its classes }
  if ADiagnostic.Code = 'interface-gap' then
    Exit([IdeFix(SRes(@SFixImplementInterface), 'implement:' + IntToStr(ALine0)),
      IdeFix(SRes(@SFixImplementInterfaceProperties), 'implementProps:' + IntToStr(ALine0))]);
  if ADiagnostic.Code = 'interface-implementers' then
    Exit([IdeFix(SRes(@SFixUpdateImplementers), 'implementers:' + IntToStr(ALine0))]);
  { a method declared without its body: Complete Class }
  if Message_.Contains('Forward declaration not solved') then
    Exit([IdeFix(PlainCaption(SRes(@SCompleteClass)), 'complete:' + IntToStr(ALine0))]);
  { an unused unit: it, or every unused one }
  if ADiagnostic.Message.StartsWith('unit ') and ADiagnostic.Message.Contains(' is not used here') then
  begin
    var UnitName := Copy(ADiagnostic.Message, 6, Pos(' is not used here', ADiagnostic.Message) - 6);
    Result := [IdeFix(Format(SRes(@SFixRemoveUnit), [UnitName]), 'unuses:' + UnitName),
      IdeFix(SRes(@SFixRemoveAllUnits), 'unusesAll')];
    Exit;
  end;
  { an unused declaration alone on its line: the line (and its var, when it was the only one) }
  if SameText(ADiagnostic.Severity, 'hint') and ASole then
  begin
    var First := ALine0;
    if (ALine0 > 0) and SameText(Trim(AEditor.Lines[ALine0 - 1]), 'var') and (ALine0 + 1 < AEditor.Lines.Count) and
      SameText(Trim(AEditor.Lines[ALine0 + 1]), 'begin') then
      First := ALine0 - 1;
    if ALine0 + 1 < AEditor.Lines.Count then
    begin
      var Fix: TEditorMarkerFix;
      Fix.Title := SRes(@SFixRemoveDeclaration);
      Fix.Range.StartLine := First + 1;
      Fix.Range.StartColumn := 1;
      Fix.Range.EndLine := ALine0 + 2;
      Fix.Range.EndColumn := 1;
      Fix.NewText := '';
      Result := [Fix];
    end;
    Exit;
  end;
  var Kind := ADiagnostic.Code;
  if Kind = 'boolean' then
  begin
    { "X = True", "X <> False": X; "X = False", "X <> True": not X (X a dotted name before the operator) }
    var Rest := Copy(LineText, AColumn0 + 1, MaxInt);
    var Operator_ := if Rest.StartsWith('<>') then '<>' else if Rest.StartsWith('=') then '=' else '';
    if Operator_ = '' then
      Exit;
    var WordAt := Length(Operator_) + 1;
    while (WordAt <= Length(Rest)) and (Rest[WordAt] = ' ') do
      Inc(WordAt);
    var WordEnd := WordAt;
    while (WordEnd <= Length(Rest)) and CharInSet(Rest[WordEnd], ['A'..'Z', 'a'..'z']) do
      Inc(WordEnd);
    var Literal := Copy(Rest, WordAt, WordEnd - WordAt);
    if not SameText(Literal, 'True') and not SameText(Literal, 'False') then
      Exit;
    var NameEnd := AColumn0;
    while (NameEnd > 0) and (LineText[NameEnd] = ' ') do
      Dec(NameEnd);
    var NameStart := NameEnd;
    while (NameStart > 0) and CharInSet(LineText[NameStart], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
      Dec(NameStart);
    var Name := Copy(LineText, NameStart + 1, NameEnd - NameStart);
    if not IsValidIdent(Name.Replace('.', '')) then
      Exit;
    var Positive := (Operator_ = '=') = SameText(Literal, 'True');
    Result := [TextFix(SRes(@SFixBoolean), ALine0, NameStart + 1, AColumn0 + WordEnd,
      if Positive then Name else 'not ' + Name)];
  end
  else if Kind = 'destroy' then
    Result := [TextFix(SRes(@SFixFree), ALine0, AColumn0 + 1, AColumn0 + 1 + Length('Destroy'), 'Free')]
  else if Kind = 'raiseCast' then
  begin
    var NameEnd := AColumn0;
    while (NameEnd < Length(LineText)) and CharInSet(LineText[NameEnd + 1], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
      Inc(NameEnd);
    var Name := Copy(LineText, AColumn0 + 1, NameEnd - AColumn0);
    Result := [TextFix(Format(SRes(@SFixCreate), [Name]), ALine0, NameEnd + 1, NameEnd + 1, '.Create')];
  end
  else if (Kind = 'self') and (ALine0 + 1 < AEditor.Lines.Count) and IsSelfAssignment(Trim(LineText)) then
  begin
    var Fix: TEditorMarkerFix;
    Fix.Title := SRes(@SFixRemoveStatement);
    Fix.Range.StartLine := ALine0 + 1;
    Fix.Range.StartColumn := 1;
    Fix.Range.EndLine := ALine0 + 2;
    Fix.Range.EndColumn := 1;
    Fix.NewText := '';
    Result := [Fix];
  end
  else if Kind = 'with' then
    Result := [IdeFix(PlainCaption(SRes(@SCmdRefactorRemoveWith)), 'with:' + IntToStr(ALine0))]
  { a test that does not run: its class registered, its [Test] }
  else if Kind = 'testNotRun' then
  begin
    var NameEnd := AColumn0;
    while (NameEnd < Length(LineText)) and CharInSet(LineText[NameEnd + 1], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
      Inc(NameEnd);
    if Message_.Contains('RegisterTests(') then
      Result := [IdeFix(SRes(@SFixRegisterTests), 'registerTests:' + Copy(LineText, AColumn0 + 1, NameEnd - AColumn0))]
    else if Message_.Contains('has no [Test]') then
    begin
      var Indent := Length(LineText) - Length(TrimLeft(LineText));
      Result := [TextFix(SRes(@SFixInsert, ['[Test]']), ALine0, Indent + 1, Indent + 1, '[Test]' + sLineBreak + Copy(LineText, 1, Indent))];
    end;
  end;
end;

procedure TIdeDiagnostics.ApplyEditorFix(AEditor: TCodeEditor; const AFix: TEditorMarkerFix);
begin
  if AEditor = nil then
    Exit;
  if not AFix.NewText.StartsWith(#1) then
  begin
    AEditor.ApplyMarkerFix(AFix);
    Exit;
  end;
  var Id := Copy(AFix.NewText, 2, MaxInt);
  { a word Windows' dictionary takes (the user's), one passed over while the IDE runs: the marks again }
  if Id.StartsWith('spell.add:') or Id.StartsWith('spell.ignore:') then
  begin
    var Word := Copy(Id, Pos(':', Id) + 1, MaxInt);
    if Id.StartsWith('spell.add:') then
      Spell.AddWord(Word)
    else
      Spell.IgnoreWord(Word);
    FSpellMarks.Clear;
    ShowDiagnostics;
  end
  else if Id.StartsWith('terms.') then
  begin
    var FileName := '';
    for var Index := 0 to Shell.Tabs.PageCount - 1 do
      if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] = AEditor) then
        FileName := Shell.Tabs.Pages[Index].Hint;
    var Rest := Copy(Id, Pos(':', Id) + 1, MaxInt);
    if Id.StartsWith('terms.here:') then
      IgnoreTermHere(Shell, FileName, StrToIntDef(Rest, 0))
    else if Id.StartsWith('terms.all:') then
    begin
      { line:column:the word to write }
      var Parts := Rest.Split([':'], 3);
      var Fixes := TermFixesOf(Shell, [FileName]);
      for var Fix in Fixes do
        if (IntToStr(Fix.Line) = Parts[0]) and (IntToStr(Fix.Column) = Parts[1]) and (Fix.Use = Parts[2]) then
        begin
          MakeTermFixes(Shell, FileName, SameTermFixes(Fixes, Fix));
          Break;
        end;
    end
    else
      IgnoreTerm(Shell, FileName, Rest, Id.StartsWith('terms.project:'));
    QuickCheck(AEditor, FileName);
  end
  else if Id.StartsWith('unuses:') then
    Shell.RemoveUsesUnits(AEditor, [Copy(Id, 8, MaxInt)])
  else if Id = 'unusesAll' then
  begin
    { every unit the check found unused in this file }
    var Names: TArray<string> := nil;
    var FileName := '';
    for var Index := 0 to Shell.Tabs.PageCount - 1 do
      if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] = AEditor) then
        FileName := Shell.Tabs.Pages[Index].Hint;
    for var Diagnostic in CheckedDiagnostics do
      if Diagnostic.Message.StartsWith('unit ') and Diagnostic.Message.Contains(' is not used here') and
        SameText(ExtractFileName(Diagnostic.FileName), ExtractFileName(FileName)) then
        Names := Names + [Copy(Diagnostic.Message, 6, Pos(' is not used here', Diagnostic.Message) - 6)];
    Shell.RemoveUsesUnits(AEditor, Names);
  end
  else if Id.StartsWith('registerTests:') then
  begin
    var Registration := RegistrationFor(AEditor.Text, Copy(Id, Pos(':', Id) + 1, MaxInt));
    InsertLines(AEditor, Registration.Line - 1, Registration.Text.Split([#10]));
  end
  else if Id.StartsWith('with:') then
  begin
    AEditor.TextPosition := GetPosition(1, StrToIntDef(Copy(Id, 6, MaxInt), 0));
    Shell.Refactoring.RemoveWith(AEditor);
  end
  else if Id.StartsWith('var:') or Id.StartsWith('field:') then
  begin
    { the name's place (line:column, from 0), then Declare Variable or Field }
    var Place := Copy(Id, Pos(':', Id) + 1, MaxInt).Split([':']);
    if Length(Place) = 2 then
    begin
      AEditor.TextPosition := GetPosition(StrToIntDef(Place[1], 0) + 1, StrToIntDef(Place[0], 0));
      Shell.Refactoring.DeclareCommand(Id.StartsWith('field:'));
    end;
  end
  else if Id.StartsWith('complete:') then
  begin
    AEditor.TextPosition := GetPosition(1, StrToIntDef(Copy(Id, 10, MaxInt), 0));
    Shell.CodeInsight.CompleteClass(AEditor);
  end
  else if Id.StartsWith('implement:') or Id.StartsWith('implementProps:') then
    Shell.CodeInsight.ImplementInterfacesAt(AEditor, StrToIntDef(Copy(Id, Pos(':', Id) + 1, MaxInt), 0),
      Id.StartsWith('implementProps:'))
  else if Id.StartsWith('implementers:') then
    Shell.CodeInsight.UpdateImplementers(AEditor, StrToIntDef(Copy(Id, Pos(':', Id) + 1, MaxInt), 0));
end;

function TIdeDiagnostics.InsightShadow: string;
begin
  Result := TPath.Combine(TPath.GetTempPath, 'lumi-insight-' + IntToStr(GetCurrentProcessId));
end;

function TIdeDiagnostics.InsightCopyOf(const AFolder: string): string;
begin
  var At := -1;
  for var I := 0 to High(FInsightProjects) do
    if SameText(FInsightProjects[I], AFolder) then
      At := I;
  if At < 0 then
  begin
    At := Length(FInsightProjects);
    FInsightProjects := FInsightProjects + [AFolder];
  end;
  Result := TPath.Combine(InsightShadow, IntToStr(At + 1));
end;

{ the project's sources into its copy (not its compiler output): the files that changed, an open file's text as it is in
  the editor; what is gone from the project goes from the copy. A file that can not be read or written now stays as it
  is there }
procedure TIdeDiagnostics.CopyForInsight(const AFolder, ACopy: string);

  function IsOutput(const ARelative: string): Boolean;
  begin
    Result := ARelative.StartsWith('out\') or ARelative.StartsWith('lib\') or ARelative.StartsWith('.git\');
  end;

begin
  ForceDirectories(ACopy);
  { by the name under the folder, in lower case; Known has it as it is written }
  var Texts := TDictionary<string, string>.Create;
  var Known := TDictionary<string, string>.Create;
  try
    for var I := 0 to Shell.Tabs.PageCount - 1 do
    begin
      var Page := Shell.Tabs.Pages[I];
      if (Page.ControlCount > 0) and (Page.Controls[0] is TCodeEditor) and
        SameText(Copy(Page.Hint, 1, Length(AFolder)), AFolder) then
      begin
        var Relative := Copy(Page.Hint, Length(AFolder) + 1, MaxInt);
        Texts.AddOrSetValue(LowerCase(Relative), TCodeEditor(Page.Controls[0]).Text);
        Known.AddOrSetValue(LowerCase(Relative), Relative);
      end;
    end;

    for var FileName in TDirectory.GetFiles(AFolder, '*', TSearchOption.soAllDirectories) do
    begin
      var Relative := LowerCase(Copy(FileName, Length(AFolder) + 1, MaxInt));
      if IsOutput(Relative) then
        Continue;
      Known.AddOrSetValue(Relative, Copy(FileName, Length(AFolder) + 1, MaxInt));
      if Texts.ContainsKey(Relative) then
        Continue;
      var Target := ACopy + Known[Relative];
      try
        { a copy has its file's time }
        if FileExists(Target) and (TFile.GetSize(Target) = TFile.GetSize(FileName)) and
          (TFile.GetLastWriteTime(Target) = TFile.GetLastWriteTime(FileName)) then
          Continue;
        ForceDirectories(ExtractFilePath(Target));
        { a read-only file's copy is not read-only: it is written again, and deleted }
        SetFileAttributesW(PWideChar(UnicodeString(Target)), FILE_ATTRIBUTE_NORMAL);
        if CopyFileW(PWideChar(UnicodeString(FileName)), PWideChar(UnicodeString(Target)), False) then
          SetFileAttributesW(PWideChar(UnicodeString(Target)), FILE_ATTRIBUTE_NORMAL);
      except
        on Exception do
          Continue;
      end;
    end;

    for var Relative in Texts.Keys do
    begin
      var Target := ACopy + Known[Relative];
      try
        if FileExists(Target) and (TFile.ReadAllText(Target, TEncoding.UTF8) = Texts[Relative]) then
          Continue;
        { a file gone from the disk (its folder too) is still an open text: its folder in the copy is made }
        ForceDirectories(ExtractFilePath(Target));
        SetFileAttributesW(PWideChar(UnicodeString(Target)), FILE_ATTRIBUTE_NORMAL);
        TFile.WriteAllText(Target, Texts[Relative], TEncoding.UTF8);
      except
        on Exception do
          Continue;
      end;
    end;

    for var FileName in TDirectory.GetFiles(ACopy, '*', TSearchOption.soAllDirectories) do
    begin
      var Relative := LowerCase(Copy(FileName, Length(ACopy) + 1, MaxInt));
      if not IsOutput(Relative) and not Known.ContainsKey(Relative) then
        DeleteFileW(PWideChar(UnicodeString(FileName)));
    end;
  finally
    Known.Free;
    Texts.Free;
  end;
end;

procedure TIdeDiagnostics.InsightTick(Sender: TObject);
begin
  InsightTimer.Enabled := False;
  { the active unit's sure mistakes at once; the compiler's check (a project's) after }
  var Active := Shell.ActiveEditor;
  if Assigned(Active) and Assigned(Shell.Tabs.ActivePage) then
    QuickCheck(Active, Shell.Tabs.ActivePage.Hint);
  if not Shell.ProjectArea.HasProject then
    Exit;
  if InsightRunning then
  begin
    FInsightAgain := True;
    Exit;
  end;
  FInsightAgain := False;
  var Folder := IncludeTrailingPathDelimiter(Shell.FFolder);
  var Shadow := IncludeTrailingPathDelimiter(InsightCopyOf(Folder));
  try
    CopyForInsight(Folder, Shadow);
  except
    { the project's folder can not be read, the disk is full: the next change tries again }
    on Exception do
      Exit;
  end;
  InsightRunning := True;
  var Lumi := LumiExePath;
  var Checked := TThread.CreateAnonymousThread(
    procedure
    begin
      var Report := '';
      try
        RunToEnd(Lumi, ['check', ExcludeTrailingPathDelimiter(Shadow), '--json'], Report);
      except
        Report := '';
      end;
      Vcl.Base.Forms.Queue(
        procedure
        begin
          InsightRunning := False;
          if FInsightAgain then
            InsightTimer.Enabled := True;
          { another project is open now: not its mistakes }
          if not SameText(Folder, IncludeTrailingPathDelimiter(Shell.FFolder)) then
            Exit;
          var Found: TArray<TDiagnostic> := nil;
          var Start := Pos('{', Report);
          if Start > 0 then
          begin
            var Root := ParseJsonObject(Copy(Report, Start, MaxInt));
            if Assigned(Root) then
              try
                if Root.Contains('diagnostics') then
                begin
                  var List := Root.A['diagnostics'];
                  for var Index := 0 to List.Count - 1 do
                  begin
                    var Item := List.O[Index];
                    var Diagnostic: TDiagnostic;
                    Diagnostic.FileName := Item.S['file'];
                    Diagnostic.Line := Item.I['line'];
                    Diagnostic.Column := Item.I['column'];
                    Diagnostic.Severity := Item.S['severity'];
                    Diagnostic.Message := Item.S['message'];
        Diagnostic.Code := Item.S['code'];
                    Found := Found + [Diagnostic];
                  end;
                end;
              finally
                Root.Free;
              end;
          end;
          MarkDiagnostics(Found, Shadow, Folder);
        end);
    end);
  Checked.FreeOnTerminate := True;
  Checked.Start;
end;

end.
