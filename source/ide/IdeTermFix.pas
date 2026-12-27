unit IdeTermFix;

{ The words the glossary says not to write, put right in the IDE (Insight.TermFix): Tools > Correct Terms lists them in
  Refactorings, a word and its replacement a box over its places; the editor's quick fixes and the words not to check.
  The texts are what is open now: a design's, an editor's, else the file's. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.TextEditor.CodeEditor, Vcl.Bar, Vcl.Inspector.Types, Insight.TermFix, IdeTypes,
  IdeFormDesigner, IdeShell;
{$ENDREGION}

{ a file's text as it is open now, else on disk (AHasMark: its byte order mark); False: not there, not UTF-8.
  AOfDesign: an open design's too }
function ReadCurrent(AShell: TIdeShell; const AFileName: string; AOfDesign: Boolean; out AText: string; out AHasMark: Boolean): Boolean;
{ put back where ReadCurrent has it from: one step to undo in a design and an editor, else the file written }
procedure WriteCurrent(AShell: TIdeShell; const AFileName: string; AOfDesign: Boolean; const AText: string; AHasMark: Boolean);

{ the fixes of AFiles, as they are open now }
function TermFixesOf(AShell: TIdeShell; const AFiles: TArray<string>): TArray<TTermFix>;
{ made at once in their file, one step; those whose line is another by now are told and left. The count }
function MakeTermFixes(AShell: TIdeShell; const AFileName: string; const AFixes: TArray<TTermFix>): Integer;
{ the ones of AFixes that AChosen stands for when all of the same are asked for: the same word to the same, no doubts of their
  own }
function SameTermFixes(const AFixes: TArray<TTermFix>; const AChosen: TTermFix): TArray<TTermFix>;

{ Tools > Correct Terms: tools.terms.file, .project, .group }
procedure CorrectTerms(AShell: TIdeShell; const ACommand: string);
{ their list in Refactorings; the boxes of a list already there stay as they are }
procedure ListTermFixes(AShell: TIdeShell; const AFiles: TArray<string>);

{ AWord not checked any more: in the project of AFileName, or for this user }
procedure IgnoreTerm(AShell: TIdeShell; const AFileName, AWord: string; AInProject: Boolean);
{ the texts of a line (from 1) not checked: a comment in its file }
procedure IgnoreTermHere(AShell: TIdeShell; const AFileName: string; ALine: Integer);

{ the glossary is another now: what is marked is looked for again }
procedure TermsChanged(AShell: TIdeShell);

{ a design's words to avoid found again when its text is another, and its components marked (Options.TermMarks) }
procedure FindDesignTerms(AShell: TIdeShell; ADesign: TDesign);
{ the ones of a component (the form: nil), of its property APath and what is in it when one is given (Caption, Columns) }
function DesignTermFixes(AShell: TIdeShell; ADesign: TDesign; AComponent: TComponent; const APath: string = ''): TArray<TTermFix>;
{ the ones of the inspector's row; none when it does not show the design's component }
function InspectedTermFixes(AShell: TIdeShell; AItem: TInspectorItem): TArray<TTermFix>;
{ Correct Terms > what each becomes, and what is not to be checked; nothing without fixes }
procedure AddTermItems(AShell: TIdeShell; APopup: TPopupMenu; const AFixes: TArray<TTermFix>);

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Hangul, System.Generics.Collections, Vcl.Commands, System.Lang, Insight.Terms,
  IdeStrings, IdeMenus;
{$ENDREGION}

function DesignOfFile(AShell: TIdeShell; const AFileName: string): TDesign;
begin
  Result := nil;
  for var Design in AShell.FormDesigner.Designs do
    if SameText(ExpandFileName(Design.FileName), ExpandFileName(AFileName)) then
      Exit(Design);
end;

function ReadCurrent(AShell: TIdeShell; const AFileName: string; AOfDesign: Boolean; out AText: string; out AHasMark: Boolean): Boolean;
begin
  AHasMark := False;
  var Design := if AOfDesign then DesignOfFile(AShell, AFileName) else nil;
  if Assigned(Design) then
  begin
    AText := AShell.FormDesigner.FormText(Design);
    Exit(True);
  end;
  var Editor := AShell.EditorForFile(AFileName);
  if Assigned(Editor) then
  begin
    AText := Editor.Text;
    Exit(True);
  end;
  Result := FileExists(AFileName) and LoadSource(AFileName, AText, AHasMark);
end;

procedure WriteCurrent(AShell: TIdeShell; const AFileName: string; AOfDesign: Boolean; const AText: string; AHasMark: Boolean);
begin
  var Design := if AOfDesign then DesignOfFile(AShell, AFileName) else nil;
  if Assigned(Design) then
  begin
    if Assigned(Design.TextEditor) then
    begin
      ReplaceEditorText(Design.TextEditor, AText);
      Design.Modified := True;
      Exit;
    end;
    { made again from the text, what was in front stays there }
    var ActivePage := AShell.Tabs.ActivePage;
    var IsShowing := Design.Showing;
    var Selected := Design.Designer.ComponentOf(Design.Designer.Selected);
    var Chosen := if Assigned(Selected) then Selected.Name else '';
    Design.UndoTexts.Add(Design.SavedText);
    Design.RedoTexts.Clear;
    var Remade := AShell.FormDesigner.RemakeDesign(Design, AText);
    if Remade.TextEditor = nil then
      Remade.Showing := IsShowing;
    if (Chosen <> '') and Assigned(Remade.Surface.FindComponent(Chosen)) and IsShowing and (Remade.Page = ActivePage) then
      Remade.Designer.SelectComponent(Remade.Surface.FindComponent(Chosen));
    AShell.Tabs.ActivePage := ActivePage;
    AShell.FormDesigner.PlaceDesigns;
    Exit;
  end;
  var Editor := AShell.EditorForFile(AFileName);
  if Assigned(Editor) then
    ReplaceEditorText(Editor, AText)
  else
    SaveSource(AFileName, AText, AHasMark);
end;

function TermFixesOf(AShell: TIdeShell; const AFiles: TArray<string>): TArray<TTermFix>;
begin
  Result := nil;
  var Personal: TGlossary := nil;
  try
    Personal := PersonalGlossary;
  except
    { not to be read: nothing of it }
    on Exception do ;
  end;
  { the code that may have a form's text as a value: the units listed, and the one beside each form }
  var Sources := TDictionary<string, string>.Create;
  try
    for var FileName in AFiles do
    begin
      if not HasTermTexts(FileName) then
        Continue;
      var Text: string;
      var HasMark: Boolean;
      if not ReadCurrent(AShell, FileName, True, Text, HasMark) then
      begin
        if FileExists(FileName) then
          AShell.Log(SRes(@STermNotUtf8, [FileName]), okWarning);
        Continue;
      end;
      Result := Result + TermFixes(FileName, Text, GlossaryFor(ExtractFileDir(FileName)), Personal);
      if SameText(ExtractFileExt(FileName), '.form') then
      begin
        var UnitFile := ChangeFileExt(FileName, '.pas');
        if not Sources.ContainsKey(LowerCase(UnitFile)) then
          Sources.Add(LowerCase(UnitFile), AShell.UnitText(UnitFile));
      end
      else if not SameText(ExtractFileExt(FileName), '.lang') then
        Sources.AddOrSetValue(LowerCase(FileName), Text);
    end;
    DoubtValues(Result, Sources.Values.ToArray);
  finally
    Sources.Free;
  end;
end;

function MakeTermFixes(AShell: TIdeShell; const AFileName: string; const AFixes: TArray<TTermFix>): Integer;
begin
  Result := 0;
  if AFixes = nil then
    Exit;
  var Text: string;
  var HasMark: Boolean;
  if not ReadCurrent(AShell, AFileName, True, Text, HasMark) then
    Exit;
  var Lines := Text.Split([#10]);
  var Made: TArray<Boolean>;
  var After := ApplyTermFixes(Text, AFixes, Made);
  for var I := 0 to High(AFixes) do
    if Made[I] then
      Inc(Result)
    else
    begin
      { the line is as it was: two for one place }
      var IsSame := (AFixes[I].Line <= Length(Lines)) and (Lines[AFixes[I].Line - 1].TrimRight([#13]) = AFixes[I].LineText);
      AShell.Log(SRes(if IsSame then @STermTwice else @STermChanged, [AFileName, AFixes[I].Line]), okWarning);
    end;
  if Result > 0 then
    WriteCurrent(AShell, AFileName, True, After, HasMark);
end;

function SameTermFixes(const AFixes: TArray<TTermFix>; const AChosen: TTermFix): TArray<TTermFix>;
begin
  Result := nil;
  for var Fix in AFixes do
    if (Fix.Found = AChosen.Found) and (Fix.Use = AChosen.Use) and
      (Fix.Doubts - AChosen.Doubts - [tdMeaning, tdChoice] = []) and (Fix.Doubts * [tdValue, tdParticle, tdAgain] = []) then
      Result := Result + [Fix];
end;

{ ---- the list ---- }

function DoubtText(const AFix: TTermFix): string;
begin
  var Texts: TArray<string> := nil;
  for var Doubt in AFix.Doubts do
    case Doubt of
      tdMeaning: Texts := Texts + [SRes(@STermDoubtMeaning)];
      tdChoice: Texts := Texts + [SRes(@STermDoubtChoice)];
      { its use says more }
      tdLiteral: if not (tdValue in AFix.Doubts) then Texts := Texts + [SRes(@STermDoubtLiteral)];
      tdValue: Texts := Texts + [SRes(@STermDoubtValue, [AFix.Detail])];
      tdBoth: Texts := Texts + [SRes(@STermDoubtBoth)];
      tdParticle: Texts := Texts + [SRes(@STermDoubtParticle)];
      tdAgain: Texts := Texts + [SRes(@STermDoubtAgain)];
    end;
  Result := string.Join(', ', Texts);
end;

procedure ListTermFixes(AShell: TIdeShell; const AFiles: TArray<string>);

  function KeyOf(const AEdit: TPendingEdit): string;
  begin
    Result := string.Join(#1, [LowerCase(AEdit.FileName), AEdit.OldText, IntToStr(AEdit.Column), AEdit.NewPiece]);
  end;

begin
  { the list made again: what was checked and what was not }
  var Kept := TDictionary<string, Boolean>.Create;
  try
    if AShell.TermFiles <> nil then
    begin
      var Checked := AShell.CheckedEdits;
      for var I := 0 to High(AShell.PendingEdits) do
        Kept.AddOrSetValue(KeyOf(AShell.PendingEdits[I]), Checked[I]);
    end;

    var Edits: TArray<TPendingEdit> := nil;
    for var Fix in TermFixesOf(AShell, AFiles) do
    begin
      var Edit := Default(TPendingEdit);
      Edit.FileName := Fix.FileName;
      Edit.Line0 := Fix.Line - 1;
      Edit.OldText := Fix.LineText;
      Edit.NewText := Fix.NewLine;
      Edit.Column := Fix.Column;
      Edit.OldPiece := Fix.OldText;
      Edit.NewPiece := Fix.NewText;
      Edit.Group := '"' + Fix.Found + '" ' + #$2192 + ' "' + Fix.Use + '"';
      Edit.Word := Fix.Found;
      Edit.Component := Fix.Component;
      Edit.Note := DoubtText(Fix);
      var IsChecked := Fix.IsClear;
      if Kept.ContainsKey(KeyOf(Edit)) then
        IsChecked := Kept[KeyOf(Edit)];
      Edit.Unchecked := not IsChecked;
      Edits := Edits + [Edit];
    end;
    AShell.ShowPendingEdits(Edits, AShell.FFolder);
    AShell.TermFiles := AFiles;
    if Edits = nil then
      AShell.Log(SRes(@STermNone));
  finally
    Kept.Free;
  end;
end;

procedure CorrectTerms(AShell: TIdeShell; const ACommand: string);
const
  Masks = '*.pas;*.fpr;*.fpk;*.dpr;*.dpk;*.form;*.lang';
begin
  var Files: TArray<string> := nil;
  if ACommand = 'tools.terms.file' then
  begin
    { the unit in front and its form: one tab }
    var Page := AShell.Tabs.ActivePage;
    if Page = nil then
      Exit;
    Files := [Page.Hint];
    var Form := ChangeFileExt(Page.Hint, '.form');
    if FileExists(Form) and not SameText(Form, Page.Hint) then
      Files := Files + [Form];
  end
  else
  begin
    var Folders: TArray<string> := [AShell.FFolder];
    if (ACommand = 'tools.terms.group') and (Length(AShell.ProjectArea.GroupProjects) > 0) then
      Folders := AShell.ProjectArea.GroupProjects;
    var Sorted := TStringList.Create;
    try
      Sorted.Sorted := True;
      Sorted.Duplicates := dupIgnore;
      for var Folder in Folders do
        if Folder <> '' then
          for var FileName in AShell.SearchFiles(Masks, Folder) do
            Sorted.Add(FileName);
      Files := Sorted.ToStringArray;
    finally
      Sorted.Free;
    end;
  end;
  AShell.DiscardPendingEdits;
  ListTermFixes(AShell, Files);
end;

{ ---- not to be checked ---- }

{ the marks and the list as the glossary is now }
procedure TermsChanged(AShell: TIdeShell);
begin
  for var I := 0 to AShell.Tabs.PageCount - 1 do
  begin
    var Editor := AShell.EditorOnPage(AShell.Tabs.Pages[I]);
    if Assigned(Editor) and HasTermTexts(AShell.Tabs.Pages[I].Hint) then
      AShell.Diagnostics.QuickCheck(Editor, AShell.Tabs.Pages[I].Hint);
  end;
  for var Design in AShell.FormDesigner.Designs do
    Design.TermText := '';
  AShell.FormDesigner.ScheduleTerms;
  if AShell.TermFiles <> nil then
    ListTermFixes(AShell, AShell.TermFiles);
end;

procedure IgnoreTerm(AShell: TIdeShell; const AFileName, AWord: string; AInProject: Boolean);
begin
  if not AInProject then
    ChangeIgnored(PersonalGlossaryFile, AWord, '', False, False)
  else
  begin
    { none above it: one is made in the project, over lumi's }
    var Folder := IncludeTrailingPathDelimiter(ExtractFileDir(AFileName));
    var Glossary := GlossaryOf(ExtractFileDir(AFileName));
    if AShell.FFolder <> '' then
    begin
      var Project := IncludeTrailingPathDelimiter(AShell.FFolder);
      if SameText(Copy(AFileName, 1, Length(Project)), Project) then
        Folder := Project;
    end;
    ChangeIgnored(if Assigned(Glossary) then Glossary.FileName else Folder + 'terms.ko.json', AWord, '', False, True);
  end;
  TermsChanged(AShell);
end;

procedure IgnoreTermHere(AShell: TIdeShell; const AFileName: string; ALine: Integer);
begin
  var Text, Marked: string;
  var HasMark: Boolean;
  if ReadCurrent(AShell, AFileName, True, Text, HasMark) and IgnoredHere(AFileName, Text, ALine, Marked) then
  begin
    WriteCurrent(AShell, AFileName, True, Marked, HasMark);
    TermsChanged(AShell);
  end
  else
    AShell.Log(SRes(@STermHereFailed, [AFileName, ALine]), okWarning);
end;

{ ---- the form designer and the inspector ---- }

procedure FindDesignTerms(AShell: TIdeShell; ADesign: TDesign);
begin
  if Assigned(ADesign.TextEditor) or ((ADesign.TermText <> '') and (ADesign.TermText = ADesign.SavedText)) then
    Exit;
  try
    ADesign.TermFixes := TermFixesOf(AShell, [ADesign.FileName]);
    ADesign.TermText := ADesign.SavedText;
  except
    { the glossary is being written: at the next change }
    on Exception do
      Exit;
  end;
  var Names: TArray<string> := nil;
  if AShell.Options.TermMarks then
    for var Fix in ADesign.TermFixes do
      if (Names = nil) or (Names[High(Names)] <> Fix.Component) then
        Names := Names + [Fix.Component];
  ADesign.Designer.MarkedNames := Names;
  AShell.Inspector.Invalidate;
end;

function DesignTermFixes(AShell: TIdeShell; ADesign: TDesign; AComponent: TComponent; const APath: string): TArray<TTermFix>;
begin
  Result := nil;
  if (ADesign = nil) or Assigned(ADesign.TextEditor) then
    Exit;
  var Name := if Assigned(AComponent) then AComponent.Name else ADesign.Surface.Name;
  for var Fix in ADesign.TermFixes do
    if SameText(Fix.Component, Name) and ((APath = '') or SameText(Fix.Prop, APath) or
      SameText(Copy(Fix.Prop, 1, Length(APath) + 1), APath + '.') or SameText(Copy(Fix.Prop, 1, Length(APath) + 1), APath + '[')) then
      Result := Result + [Fix];
end;

function InspectedTermFixes(AShell: TIdeShell; AItem: TInspectorItem): TArray<TTermFix>;
begin
  Result := nil;
  var Design := AShell.FormDesigner.ActiveDesign;
  if (AItem = nil) or (AItem.Kind in [iikCategory, iikEvent]) or (Design = nil) or (Design.TermFixes = nil) or
    (Design.Designer.SelectionCount > 1) then
    Exit;
  { Header.Caption }
  var Path := AItem.Name;
  var Root := AItem;
  while Assigned(Root.Parent) and (Root.Parent.Kind <> iikCategory) do
  begin
    Root := Root.Parent;
    Path := Root.Name + '.' + Path;
  end;
  var Selected := Design.Designer.ComponentOf(Design.Designer.Selected);
  if Selected = nil then
    Selected := Design.Surface;
  if Root.Instance = Selected then
    Result := DesignTermFixes(AShell, Design, Selected, Path);
end;

procedure AddTermItems(AShell: TIdeShell; APopup: TPopupMenu; const AFixes: TArray<TTermFix>);
begin
  if AFixes = nil then
    Exit;
  var Menu := APopup.AddSubmenu(PlainCaption(SRes(@SCmdToolsTerms)));

  { a value of its own for each item's work }
  var AddReplace := procedure(AFix: TTermFix)
    begin
      var Reasons := DoubtText(AFix);
      Menu.AddItem(Format('%s: %s ' + #$2192 + ' %s', [AFix.Prop, AFix.OldText, AFix.NewText]).Replace('&', '&&') +
        (if Reasons <> '' then ' (' + Reasons + ')' else ''), procedure(ASender: TObject)
        begin
          MakeTermFixes(AShell, AFix.FileName, [AFix]);
        end);
    end;
  var AddIgnore := procedure(AFix: TTermFix)
    begin
      Menu.AddItem(SRes(@STermIgnoreProject, [AFix.Found]), procedure(ASender: TObject)
        begin
          IgnoreTerm(AShell, AFix.FileName, AFix.Found, True);
        end);
      Menu.AddItem(SRes(@STermIgnoreUser, [AFix.Found]), procedure(ASender: TObject)
        begin
          IgnoreTerm(AShell, AFix.FileName, AFix.Found, False);
        end);
    end;
  var AddHere := procedure(AFix: TTermFix; AIsAlone: Boolean)
    begin
      Menu.AddItem(SRes(@STermIgnoreHere) + (if AIsAlone then '' else ': ' + AFix.Prop), procedure(ASender: TObject)
        begin
          IgnoreTermHere(AShell, AFix.FileName, AFix.Line);
        end);
    end;

  for var Fix in AFixes do
    AddReplace(Fix);
  Menu.AddSeparator;
  var Words := '|';
  for var Fix in AFixes do
    if not Words.Contains('|' + Fix.Found + '|') then
    begin
      AddIgnore(Fix);
      Words := Words + Fix.Found + '|';
    end;
  for var I := 0 to High(AFixes) do
    if (I = 0) or (AFixes[I].Line <> AFixes[I - 1].Line) then
      AddHere(AFixes[I], AFixes[0].Line = AFixes[High(AFixes)].Line);
  APopup.AddSeparator;
end;

end.
