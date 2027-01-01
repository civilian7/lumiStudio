unit IdeModuleApi;

{ The open API's first services (ToolsAPI v2, stage 1): modules (the open files: list, save, close), the editor
  (caret, selection, a range's text, insert and replace as one undo step - any open file by its path, the one in
  front when none is given) and messages (a line in the output, a diagnostic in the error list, clear) - commands
  (api\module.json, editor.json, messages.json), the plugins' IModuleServices, IEditorServices and
  IMessageServices on them. And the editor's events: editor.changed and editor.caretMoved, at most one each per
  file in a tenth of a second. Positions are 1-based (line, column), as the editor shows them. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.Commands, Vcl.TextEditor.KeyCommands, Vcl.TextEditor.CodeEditor;
{$ENDREGION}

type
  TIdeModuleApi = class
  public
    const
      { how long editor events gather before they go (ms) }
      EventDelay = 100;
    var
      { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
      ShellForm: Vcl.WinForms.TWinForm;
      { the files changed and moved in since the last events went, and when the first came }
      ChangedFiles, MovedFiles: TStringList;
      PendingSince: UInt64;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    procedure RegisterCommands;
    { the editor's OnChange / OnCaretChanged (from the shell's handlers): noted for the next events }
    procedure EditorChanged(AEditor: TCodeEditor);
    procedure EditorCaretMoved(AEditor: TCodeEditor);
    { the shell's tick: the gathered events published }
    procedure Tick;
    { the file's editor (opened when it is not; '' the one in front); raises when there is none }
    function EditorOf(const APath: string): TCodeEditor;
    { the editor's file ('' none) }
    function PathOf(AEditor: TCodeEditor): string;
    { the call's editor (path), its range selected or its caret put (startLine.. or line, column) first }
    function EditorAt(ACall: TCommandCall): TCodeEditor;
    { one of the editor's key commands as a command; AOnWord: on the word at the caret when nothing is selected }
    procedure RegisterKeyCommand(const AId: string; ACaption: PResStringRec; ACommand: TTextEditorCommand;
      AOnWord: Boolean);
    { the caret to the next (previous) block of changed lines; the result's found False when there is none }
    procedure GoToChange(ACall: TCommandCall; AForward: Boolean);
    { the error list's next (previous) row chosen and its place shown; the result's found False at an end }
    procedure GoToMessage(ACall: TCommandCall; AForward: Boolean);
    { GExperts' Align Lines: the lines' token (:=, :, = or the one given) in one column, one undo step }
    procedure AlignLines(ACall: TCommandCall);
    { GExperts' Reverse Statement: the selected lines' (the caret's) assignments the other way round - A := B; as
      B := A; - their indent and comments kept, one undo step; lines without := stay }
    procedure SwapAssignment(ACall: TCommandCall);
    { CnPack's Copy as HTML: the selection (none: the whole text) highlighted as the editor shows it, as HTML on the
      clipboard with the plain text (clipboard false: only the result's html) }
    procedure CopyAsHtml(ACall: TCommandCall);
    { CnPack's jumps: the caret to the end of the uses clause of the caret's section (before its ';'), or of the
      var section of the caret's routine; the place before is kept for Alt+Left; the result's found False when
      there is none (the caret stays) }
    procedure GoToUses(ACall: TCommandCall);
    procedure GoToVar(ACall: TCommandCall);
    { GExperts' Copy Raw Strings: the text of the selection's string literals ('a''b' + sLineBreak + #9'c': a'b,
      a line break, a tab, c), on the clipboard too unless clipboard is false }
    procedure CopyStringsText(ACall: TCommandCall);
    { GExperts' Paste Strings As: the text (the clipboard's when none is given) as a Pascal string expression in
      place of the selection: its lines joined with sLineBreak, or one triple-quoted multi-line string }
    procedure PasteAsStrings(ACall: TCommandCall);
    { record types for the JSON (the clipboard's when none is given) at the caret's line (Insight.JsonTypes), one undo
      step; the outermost one's name is asked for when the clipboard's is pasted without one }
    procedure PasteJsonAsTypes(ACall: TCommandCall);
    { the component at the caret selected in the form designer (TIdeFormDesigner.ComponentAt) }
    procedure ShowInDesigner(ACall: TCommandCall);
    { Delphi's Ctrl+Shift+G: a new GUID in place of the selection (or at the caret), as an interface's GUID attribute (the braces in brackets and quotes) }
    procedure InsertGuid(ACall: TCommandCall);
    { a new id for the SQL statement at the caret, as a comment after its first word (Insight.SqlId): in a .sql file, or
      in a Pascal string. False when the caret is in none }
    function PutSqlId(ACall: TCommandCall; AEditor: TCodeEditor): Boolean;
    procedure InsertSqlId(ACall: TCommandCall);
    { a file's text as the IDE has it: its editor's (saved or not), else the file's }
    function TextOf(const APath: string): string;
    { GExperts' / CnPack's file compare: a file on disk against its editor, two files, or (APick) a file chosen
      against the one in front - side by side in a window (show false: none), the result a unified diff }
    procedure CompareFiles(ACall: TCommandCall; APick: Boolean);
    { CnPack's Extract Strings: the string literals of the unit's routine bodies (with a letter in them; all: any)
      as resourcestrings - one name a text, a text declared already keeps its name; skip: the texts left (as
      preview gave them, by index); preview: only the list. One undo step }
    procedure ExtractAllStrings(ACall: TCommandCall);
    { the same with a list to choose from (the names can be changed there) }
    procedure ExtractAllStringsDialog;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.StrUtils, Vcl.WinControls, Vcl.Events, System.Lang, System.Json, Vcl.TextEditor.Types, Vcl.TextEditor.Utils,
  Vcl.TextEditor.Keymaps, Vcl.PageControl, Vcl.Clipbrd, System.IOUtils, System.UITypes, Vcl.Base.Dialogs, Vcl.Panel,
  Vcl.Buttons, Vcl.Base.Controls, Vcl.TextEditor.Diff, Vcl.TextEditor.DiffViewer,
  Insight.Lexer, Insight.Outline, Insight.JsonTypes, Insight.SqlId, Vcl.InputDialog, System.Types, System.Character, System.Generics.Collections, System.Generics.Defaults, Vcl.TreeView, Vcl.Edit, Vcl.Labels,
  IdeRefactor, IdeCodeInsight,
  IdeTypes, IdeStrings, IdeShell;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeModuleApiShell = class helper for TIdeModuleApi
    function Shell: TIdeShell; inline;
  end;

function TIdeModuleApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeModuleApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  ChangedFiles := TStringList.Create;
  ChangedFiles.CaseSensitive := False;
  MovedFiles := TStringList.Create;
  MovedFiles.CaseSensitive := False;
end;

destructor TIdeModuleApi.Destroy;
begin
  ChangedFiles.Free;
  MovedFiles.Free;
  inherited;
end;

function TIdeModuleApi.PathOf(AEditor: TCodeEditor): string;
begin
  Result := '';
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
  begin
    var Page := Shell.Tabs.Pages[Index];
    if (Page.ControlCount > 0) and (Page.Controls[0] = AEditor) then
      Exit(Page.Hint);
  end;
end;

function TIdeModuleApi.EditorOf(const APath: string): TCodeEditor;
begin
  if APath = '' then
    Result := Shell.ActiveEditor
  else
  begin
    Result := Shell.EditorForFile(ExpandFileName(APath));
    if (Result = nil) and FileExists(APath) then
      Result := Shell.OpenFile(ExpandFileName(APath));
  end;
  if Result = nil then
    raise Exception.Create(if APath = '' then 'no editor open' else 'no such file: ' + APath);
end;

procedure TIdeModuleApi.EditorChanged(AEditor: TCodeEditor);
begin
  var Path := PathOf(AEditor);
  if (Path = '') or (ChangedFiles.IndexOf(Path) >= 0) then
    Exit;
  ChangedFiles.Add(Path);
  if PendingSince = 0 then
    PendingSince := GetTickCount64;
end;

procedure TIdeModuleApi.EditorCaretMoved(AEditor: TCodeEditor);
begin
  var Path := PathOf(AEditor);
  if (Path = '') or (MovedFiles.IndexOf(Path) >= 0) then
    Exit;
  MovedFiles.Add(Path);
  if PendingSince = 0 then
    PendingSince := GetTickCount64;
end;

procedure TIdeModuleApi.Tick;
begin
  if (PendingSince = 0) or (GetTickCount64 - PendingSince < EventDelay) then
    Exit;
  PendingSince := 0;

  for var Path in ChangedFiles.ToStringArray do
  begin
    var Editor := Shell.EditorForFile(Path);
    if Assigned(Editor) then
      EmitEvent('editor.changed', ['path', Path, 'modified', Editor.Modified, 'lines', Editor.Lines.Count]);
  end;
  ChangedFiles.Clear;

  for var Path in MovedFiles.ToStringArray do
  begin
    var Editor := Shell.EditorForFile(Path);
    if Assigned(Editor) then
      EmitEvent('editor.caretMoved', ['path', Path, 'line', Editor.TextPosition.Line + 1, 'column',
        Editor.TextPosition.Char]);
  end;
  MovedFiles.Clear;
end;

{ a 1-based (line, column) from the arguments as the editor's position (its line 0-based), kept in the text }
function PositionArg(AEditor: TCodeEditor; ACall: TCommandCall; const ALineName, AColumnName: string): TTextEditorTextPosition;
begin
  var Line := EnsureRange(ACall.ArgInt(ALineName, AEditor.TextPosition.Line + 1), 1, Max(1, AEditor.Lines.Count));
  var LineText := if Line <= AEditor.Lines.Count then AEditor.Lines[Line - 1] else '';
  var Column := EnsureRange(ACall.ArgInt(AColumnName, 1), 1, Length(LineText) + 1);
  Result := GetPosition(Column, Line - 1);
end;

{ the range the arguments name (startLine, startColumn, endLine, endColumn): all four needed }
procedure RangeArgs(AEditor: TCodeEditor; ACall: TCommandCall; out AStart, AEnd: TTextEditorTextPosition);
begin
  if not (ACall.HasArg('startLine') and ACall.HasArg('startColumn') and ACall.HasArg('endLine') and
    ACall.HasArg('endColumn')) then
    raise Exception.Create('needs startLine, startColumn, endLine, endColumn');
  AStart := PositionArg(AEditor, ACall, 'startLine', 'startColumn');
  AEnd := PositionArg(AEditor, ACall, 'endLine', 'endColumn');
end;

function PositionDoc(const APath: string; const APosition: TTextEditorTextPosition): TJsonObject;
begin
  Result := JsonObjectOf(['path', APath, 'line', APosition.Line + 1, 'column', APosition.Char]);
end;

procedure TIdeModuleApi.RegisterCommands;
begin
  var Api := Self;
  var Shell := Self.Shell;

  { modules: the open files }
  RegisterCommand('module.list', function: string begin Result := 'Open files'; end,
    procedure(ACall: TCommandCall)
    begin
      var Modules := TJsonArray.Create;
      var Active := if Assigned(Shell.Tabs.ActivePage) then Shell.Tabs.ActivePage.Hint else '';
      for var Index := 0 to Shell.Tabs.PageCount - 1 do
      begin
        var Page := Shell.Tabs.Pages[Index];
        if Page.Hint = '' then
          Continue;
        var Editor := if (Page.ControlCount > 0) and (Page.Controls[0] is TCodeEditor) then
          TCodeEditor(Page.Controls[0]) else nil;
        var Design := Shell.FormDesigner.DesignOnPage(Page);
        Modules.Add(JsonObjectOf(['path', Page.Hint, 'kind', if Assigned(Editor) then 'text' else 'other',
          'modified', (Assigned(Editor) and Editor.Modified) or (Assigned(Design) and Design.Modified),
          'active', SameText(Page.Hint, Active)]));
      end;
      ACall.ResultDoc := JsonObjectOf(['modules', Modules]);
    end, 'file', '', '', '', Shell);
  RegisterCommand('module.save', function: string begin Result := 'Save a file'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      var Before := Shell.Tabs.ActivePage;
      Shell.Tabs.ActivePage := Editor.Parent as TPageTabSheet;
      try
        Shell.SaveActive;
      finally
        if Assigned(Before) and (Before <> Shell.Tabs.ActivePage) then
          Shell.Tabs.ActivePage := Before;
      end;
      ACall.ResultDoc := JsonObjectOf(['path', Api.PathOf(Editor), 'modified', Editor.Modified]);
    end, 'file', '', '', '', Shell);
  RegisterCommand('module.close', function: string begin Result := 'Close a file'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      { no question asked: changes kept unless discard; the form on the unit's tab closes with it }
      Shell.FinishInspectorEdit;
      var Design := Shell.FormDesigner.DesignOnPage(Editor.Parent as TPageTabSheet);
      if Editor.Modified or (Assigned(Design) and Design.Modified) then
      begin
        if not SameText(ACall.ArgText('discard', 'false'), 'true') then
          raise Exception.Create('the file has changes: save it first, or pass discard');
        Editor.Modified := False;
        if Assigned(Design) then
          Design.Modified := False;
      end;
      Shell.Tabs.ActivePage := Editor.Parent as TPageTabSheet;
      ACall.Result := Shell.CloseActive;
    end, 'file', '', '', '', Shell);

  { the editor: caret, selection, ranges }
  RegisterCommand('editor.caret', function: string begin Result := 'Caret position'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      ACall.ResultDoc := PositionDoc(Api.PathOf(Editor), Editor.TextPosition);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.setCaret', function: string begin Result := 'Move the caret'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      Editor.TextPosition := PositionArg(Editor, ACall, 'line', 'column');
      Api.EditorCaretMoved(Editor);
      ACall.ResultDoc := PositionDoc(Api.PathOf(Editor), Editor.TextPosition);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.selection', function: string begin Result := 'Selection'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      var Start := if Editor.SelectionAvailable then Editor.SelectionStartPosition else Editor.TextPosition;
      var Finish := if Editor.SelectionAvailable then Editor.SelectionEndPosition else Editor.TextPosition;
      ACall.ResultDoc := JsonObjectOf(['path', Api.PathOf(Editor), 'startLine', Start.Line + 1, 'startColumn', Start.Char,
        'endLine', Finish.Line + 1, 'endColumn', Finish.Char, 'text', if Editor.SelectionAvailable then
        Editor.SelectedText else '']);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.select', function: string begin Result := 'Select a range'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      var Start, Finish: TTextEditorTextPosition;
      RangeArgs(Editor, ACall, Start, Finish);
      Editor.SelectionStartPosition := Start;
      Editor.SelectionEndPosition := Finish;
      Editor.TextPosition := Finish;
      Api.EditorCaretMoved(Editor);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.rangeText', function: string begin Result := 'Text of a range'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      var Start, Finish: TTextEditorTextPosition;
      RangeArgs(Editor, ACall, Start, Finish);
      ACall.Result := Editor.TextBetween[Start, Finish];
    end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.replaceRange', function: string begin Result := 'Replace a range'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      var Start, Finish: TTextEditorTextPosition;
      RangeArgs(Editor, ACall, Start, Finish);
      { one undo step (TextBetween's), as typed: not saved, checked after the pause }
      Editor.TextBetween[Start, Finish] := ACall.ArgText('text');
      Editor.Modified := True;
      Shell.EditorChanged(Editor);
      Api.EditorCaretMoved(Editor);
      ACall.ResultDoc := PositionDoc(Api.PathOf(Editor), Editor.TextPosition);
    end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.insertText', function: string begin Result := 'Insert text'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorOf(ACall.ArgText('path'));
      var At := if ACall.HasArg('line') then PositionArg(Editor, ACall, 'line', 'column') else Editor.TextPosition;
      Editor.TextBetween[At, At] := ACall.ArgText('text');
      Editor.Modified := True;
      Shell.EditorChanged(Editor);
      Api.EditorCaretMoved(Editor);
      ACall.ResultDoc := PositionDoc(Api.PathOf(Editor), Editor.TextPosition);
    end, 'editor', '', '', '', Shell);

  { messages: the output, the error list }
  RegisterCommand('messages.add', function: string begin Result := 'Add a message'; end,
    procedure(ACall: TCommandCall)
    begin
      var Text := ACall.ArgText('text');
      var FileName := ACall.ArgText('file');
      if FileName = '' then
        Shell.Log(Text)
      else
      begin
        var Diagnostic: TDiagnostic;
        Diagnostic.FileName := ExpandFileName(FileName);
        Diagnostic.Line := ACall.ArgInt('line', 1);
        Diagnostic.Column := ACall.ArgInt('column', 1);
        Diagnostic.Severity := ACall.ArgText('severity', 'Hint');
        Diagnostic.Message := Text;
        Diagnostic.Code := ACall.ArgText('code');
        Shell.FDiagnostics := Shell.FDiagnostics + [Diagnostic];
        Shell.MessageArea.RefillErrors;
        { the log has it too, with its place: a double click goes there }
        var Entry := TOutputEntry.Create;
        Entry.FileName := Diagnostic.FileName;
        Entry.Line := Diagnostic.Line;
        Entry.Column := Diagnostic.Column;
        Entry.Code := Diagnostic.Code;
        Shell.LogEntry(Text, if SameText(Diagnostic.Severity, 'error') then okError
          else if SameText(Diagnostic.Severity, 'warning') then okWarning else okInfo, Entry);
      end;
      EmitEvent('messages.added', ['text', Text, 'file', FileName]);
    end, 'view', '', '', '', Shell);
  RegisterCommand('messages.clear', function: string begin Result := 'Clear the messages'; end,
    procedure(ACall: TCommandCall)
    begin
      Shell.MessageArea.ClearAllMessages;
      EmitEvent('messages.cleared', []);
    end, 'view', '', '', '', Shell);
  { Delphi's Alt+F8 / Alt+F7: the error list's next (previous) row, its place in the editor }
  RegisterCommand('messages.next', function: string begin Result := SRes(@SMessagesNext); end,
    procedure(ACall: TCommandCall) begin Api.GoToMessage(ACall, True); end, 'view', 'Alt+F8', '', '', Shell);
  RegisterCommand('messages.previous', function: string begin Result := SRes(@SMessagesPrevious); end,
    procedure(ACall: TCommandCall) begin Api.GoToMessage(ACall, False); end, 'view', 'Alt+F7', '', '', Shell);

  { the editor's key commands, by name too (menus, the key map, IDE Insight, the API): the keymap's captions }
  RegisterKeyCommand('editor.matchingPair', @STextEditorKeymapsCmdGoToMatchingPair, TKeyCommands.GoToMatchingPair, False);
  RegisterKeyCommand('editor.indent', @STextEditorKeymapsCmdBlockIndent, TKeyCommands.BlockIndent, False);
  RegisterKeyCommand('editor.unindent', @STextEditorKeymapsCmdBlockUnindent, TKeyCommands.BlockUnindent, False);
  RegisterKeyCommand('editor.comment.line', @STextEditorKeymapsCmdLineComment, TKeyCommands.LineComment, False);
  RegisterKeyCommand('editor.comment.block', @STextEditorKeymapsCmdBlockComment, TKeyCommands.BlockComment, False);
  RegisterKeyCommand('editor.case.upper', @STextEditorKeymapsCmdUpperCase, TKeyCommands.UpperCase, True);
  RegisterKeyCommand('editor.case.lower', @STextEditorKeymapsCmdLowerCase, TKeyCommands.LowerCase, True);
  RegisterKeyCommand('editor.case.title', @STextEditorKeymapsCmdTitleCase, TKeyCommands.TitleCase, True);
  RegisterKeyCommand('editor.case.sentence', @STextEditorKeymapsCmdSentenceCase, TKeyCommands.SentenceCase, True);
  RegisterKeyCommand('editor.moveLines.up', @STextEditorKeymapsCmdMoveLinesUp, TKeyCommands.MoveLinesUp, False);
  RegisterKeyCommand('editor.moveLines.down', @STextEditorKeymapsCmdMoveLinesDown, TKeyCommands.MoveLinesDown, False);
  RegisterKeyCommand('editor.deleteLine', @STextEditorKeymapsCmdDeleteLine, TKeyCommands.DeleteLine, False);
  RegisterKeyCommand('editor.bookmark.next', @STextEditorKeymapsCmdGoToNextBookmark, TKeyCommands.GoToNextBookmark, False);
  RegisterKeyCommand('editor.bookmark.previous', @STextEditorKeymapsCmdGoToPreviousBookmark,
    TKeyCommands.GoToPreviousBookmark, False);
  RegisterKeyCommand('editor.fold.next', @STextEditorKeymapsCmdFoldingGoToNext, TKeyCommands.FoldingGoToNext, False);
  RegisterKeyCommand('editor.fold.previous', @STextEditorKeymapsCmdFoldingGoToPrevious, TKeyCommands.FoldingGoToPrevious,
    False);

  RegisterCommand('editor.alignLines', function: string begin Result := SRes(@SEditorAlignLines); end,
    procedure(ACall: TCommandCall) begin Api.AlignLines(ACall); end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.swapAssignment', function: string begin Result := SRes(@SEditorSwapAssignment); end,
    procedure(ACall: TCommandCall) begin Api.SwapAssignment(ACall); end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.copyAsHtml', function: string begin Result := SRes(@SEditorCopyAsHtml); end,
    procedure(ACall: TCommandCall) begin Api.CopyAsHtml(ACall); end, 'editor', '', '', '', Shell);

  { CnPack's jumps to the uses clause and the var section (Alt+Left comes back) }
  RegisterCommand('editor.goToUses', function: string begin Result := SRes(@SEditorGoToUses); end,
    procedure(ACall: TCommandCall) begin Api.GoToUses(ACall); end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.goToVar', function: string begin Result := SRes(@SEditorGoToVar); end,
    procedure(ACall: TCommandCall) begin Api.GoToVar(ACall); end, 'editor', '', '', '', Shell);

  { file compare: the file on disk against its editor, two files, a file chosen against the one in front }
  RegisterCommand('file.compare', function: string begin Result := SRes(@SFileCompare); end,
    procedure(ACall: TCommandCall) begin Api.CompareFiles(ACall, False); end, 'file', '', '', '', Shell);
  RegisterCommand('file.compareWith', function: string begin Result := SRes(@SFileCompareWith); end,
    procedure(ACall: TCommandCall) begin Api.CompareFiles(ACall, True); end, 'file', '', '', '', Shell);

  RegisterCommand('editor.insertGuid', function: string begin Result := SRes(@SEditorInsertGuid); end,
    procedure(ACall: TCommandCall) begin Api.InsertGuid(ACall); end, 'editor', 'Shift+Ctrl+G', '', '', Shell);
  RegisterCommand('editor.insertSqlId', function: string begin Result := SRes(@SEditorInsertSqlId); end,
    procedure(ACall: TCommandCall) begin Api.InsertSqlId(ACall); end, 'editor', '', '', '', Shell);

  { GExperts' Copy Raw Strings / Paste Strings As }
  RegisterCommand('editor.copyStringsText', function: string begin Result := SRes(@SEditorCopyStringsText); end,
    procedure(ACall: TCommandCall) begin Api.CopyStringsText(ACall); end, 'editor', '', '', '', Shell);
  RegisterCommand('refactor.extractAllStrings', function: string begin Result := SRes(@SExtractStringsTitle); end,
    procedure(ACall: TCommandCall) begin Api.ExtractAllStrings(ACall); end, 'refactor', '', '', '', Shell);
  RegisterCommand('editor.extractAllStrings', function: string begin Result := SRes(@SExtractStringsMenu); end,
    procedure(ACall: TCommandCall) begin Api.ExtractAllStringsDialog; end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.pasteAsStrings', function: string begin Result := SRes(@SEditorPasteAsStrings); end,
    procedure(ACall: TCommandCall) begin Api.PasteAsStrings(ACall); end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.pasteJsonAsTypes', function: string begin Result := SRes(@SEditorPasteJson); end,
    procedure(ACall: TCommandCall) begin Api.PasteJsonAsTypes(ACall); end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.showInDesigner', function: string begin Result := SRes(@SEditorShowInDesigner); end,
    procedure(ACall: TCommandCall) begin Api.ShowInDesigner(ACall); end, 'editor', '', '', '', Shell);

  { the changed lines (the margin's marks: changed since opened, saved or not), block by block }
  RegisterCommand('editor.nextChange', function: string begin Result := SRes(@SEditorNextChange); end,
    procedure(ACall: TCommandCall) begin Api.GoToChange(ACall, True); end, 'editor', '', '', '', Shell);
  RegisterCommand('editor.previousChange', function: string begin Result := SRes(@SEditorPreviousChange); end,
    procedure(ACall: TCommandCall) begin Api.GoToChange(ACall, False); end, 'editor', '', '', '', Shell);
end;

procedure TIdeModuleApi.RegisterKeyCommand(const AId: string; ACaption: PResStringRec; ACommand: TTextEditorCommand;
  AOnWord: Boolean);
begin
  var Api := Self;

  RegisterCommand(AId, function: string begin Result := SRes(ACaption); end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := Api.EditorAt(ACall);

      { a case command with nothing selected: the word at the caret }
      if AOnWord and not Editor.SelectionAvailable then
        Editor.WordAtTextPosition(Editor.TextPosition, True);

      Editor.ExecuteCommand(ACommand, #0, nil);
      Api.EditorCaretMoved(Editor);
      ACall.ResultDoc := PositionDoc(Api.PathOf(Editor), Editor.TextPosition);
    end, 'editor', '', '', '', Shell);
end;

function TIdeModuleApi.EditorAt(ACall: TCommandCall): TCodeEditor;
begin
  Result := EditorOf(ACall.ArgText('path'));

  { where it works: a range selected, or the caret put; none - the editor's own caret and selection }
  if ACall.HasArg('startLine') then
  begin
    var Start, Finish: TTextEditorTextPosition;
    RangeArgs(Result, ACall, Start, Finish);
    Result.SelectionStartPosition := Start;
    Result.SelectionEndPosition := Finish;
    Result.TextPosition := Finish;
  end
  else
  if ACall.HasArg('line') then
  begin
    { a place, not a range: what was selected before goes }
    var At := PositionArg(Result, ACall, 'line', 'column');
    Result.SelectionStartPosition := At;
    Result.SelectionEndPosition := At;
    Result.TextPosition := At;
  end;
end;

{ where a line's ATarget is (1-based; 0 none): outside strings and comments; ':' is not ':=', '=' is not part of
  ':=', '<=', '>=' or '<>' }
function TokenAt(const ALine, ATarget: string): Integer;
begin
  Result := 0;
  var Index := 1;

  while Index <= Length(ALine) do
  begin
    var Ch := ALine[Index];

    if Ch = '''' then
    begin
      Inc(Index);
      while (Index <= Length(ALine)) and (ALine[Index] <> '''') do
        Inc(Index);
      Inc(Index);
      Continue;
    end;

    if (Ch = '/') and (Copy(ALine, Index, 2) = '//') then
      Exit;

    if (Ch = '{') and not IsBodyBrace(ALine, Index) then
    begin
      while (Index <= Length(ALine)) and (ALine[Index] <> '}') do
        Inc(Index);
      Inc(Index);
      Continue;
    end;

    if Copy(ALine, Index, Length(ATarget)) = ATarget then
    begin
      var Next := Copy(ALine, Index + Length(ATarget), 1);
      var Before := if Index > 1 then ALine[Index - 1] else ' ';
      var Taken := True;
      if ATarget = ':' then
        Taken := Next <> '='
      else
      if ATarget = '=' then
        Taken := not CharInSet(Before, [':', '<', '>']);
      if Taken then
        Exit(Index);
    end;

    Inc(Index);
  end;
end;

procedure TIdeModuleApi.AlignLines(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);

  { the selected lines (a selection ending at a line's start does not take that line); none: the caret's line and
    the lines next to it that have the token }
  var First := Editor.TextPosition.Line;
  var Last := First;
  if Editor.SelectionAvailable then
  begin
    var Start := Editor.SelectionStartPosition;
    var Finish := Editor.SelectionEndPosition;
    if (Finish.Line < Start.Line) or ((Finish.Line = Start.Line) and (Finish.Char < Start.Char)) then
    begin
      var Swap := Start;
      Start := Finish;
      Finish := Swap;
    end;
    First := Start.Line;
    Last := Finish.Line;
    if (Last > First) and (Finish.Char <= 1) then
      Dec(Last);
  end;

  { the token: the one asked for, else the first of :=, : and = the first line has }
  var Token := ACall.ArgText('token', '');
  if Token = '' then
    for var Candidate in [':=', ':', '='] do
      if TokenAt(Editor.Lines[First], Candidate) > 0 then
      begin
        Token := Candidate;
        Break;
      end;

  if Token = '' then
  begin
    ACall.ResultDoc := JsonObjectOf(['aligned', 0, 'token', '']);
    Exit;
  end;

  if not Editor.SelectionAvailable then
  begin
    while (First > 0) and (TokenAt(Editor.Lines[First - 1], Token) > 0) do
      Dec(First);
    while (Last < Editor.Lines.Count - 1) and (TokenAt(Editor.Lines[Last + 1], Token) > 0) do
      Inc(Last);
  end;

  { the widest text before the token, then each line's token one space after it }
  var Width := 0;
  for var Line := First to Last do
  begin
    var At := TokenAt(Editor.Lines[Line], Token);
    if At > 0 then
      Width := Max(Width, Length(TrimRight(Copy(Editor.Lines[Line], 1, At - 1))));
  end;

  var Aligned := 0;
  var Lines: TArray<string> := nil;
  for var Line := First to Last do
  begin
    var Text := Editor.Lines[Line];
    var At := TokenAt(Text, Token);
    if At > 0 then
    begin
      var Before := TrimRight(Copy(Text, 1, At - 1));
      var After := TrimLeft(Copy(Text, At + Length(Token), MaxInt));
      var Spaced := if After = '' then '' else ' ' + After;
      var Made := Before.PadRight(Width) + ' ' + Token + Spaced;
      { a colon keeps no space before it (A: Integer), as the formatter writes it }
      if (Token = ':') and (After <> '') then
        Made := Before + ':' + StringOfChar(' ', Width - Length(Before) + 1) + After
      else
      if Token = ':' then
        Made := Before + ':';
      if Made <> Text then
        Inc(Aligned);
      Text := Made;
    end;
    Lines := Lines + [Text];
  end;

  { one undo step, only when something moved }
  if Aligned > 0 then
  begin
    var Start := GetPosition(1, First);
    var Finish := GetPosition(Length(Editor.Lines[Last]) + 1, Last);
    Editor.TextBetween[Start, Finish] := string.Join(sLineBreak, Lines);
    Editor.Modified := True;
    Shell.EditorChanged(Editor);
  end;

  ACall.ResultDoc := JsonObjectOf(['aligned', Aligned, 'token', Token, 'firstLine', First + 1, 'lastLine', Last + 1]);
end;

{ a line's code and its comment (// or a brace comment that is not a directive), outside string literals }
procedure SplitComment(const ALine: string; out ACode, AComment: string);
begin
  var Index := 1;
  while Index <= Length(ALine) do
  begin
    var Ch := ALine[Index];
    if Ch = '''' then
    begin
      Inc(Index);
      while (Index <= Length(ALine)) and (ALine[Index] <> '''') do
        Inc(Index);
    end
    else if ((Ch = '/') and (Copy(ALine, Index, 2) = '//')) or ((Ch = '{') and (Copy(ALine, Index, 2) <> '{$') and not IsBodyBrace(ALine, Index)) then
      Break;
    Inc(Index);
  end;
  ACode := Copy(ALine, 1, Index - 1);
  AComment := Copy(ALine, Index, MaxInt);
end;

procedure TIdeModuleApi.SwapAssignment(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);

  { the selected lines (a selection ending at a line's start does not take that line), else the caret's }
  var First := Editor.TextPosition.Line;
  var Last := First;
  if Editor.SelectionAvailable then
  begin
    var Start := Editor.SelectionStartPosition;
    var Finish := Editor.SelectionEndPosition;
    if (Finish.Line < Start.Line) or ((Finish.Line = Start.Line) and (Finish.Char < Start.Char)) then
    begin
      var Swap := Start;
      Start := Finish;
      Finish := Swap;
    end;
    First := Start.Line;
    Last := Finish.Line;
    if (Last > First) and (Finish.Char <= 1) then
      Dec(Last);
  end;

  var Swapped := 0;
  var Lines: TArray<string> := nil;
  for var Line := First to Last do
  begin
    var Text := Editor.Lines[Line];
    var Code, Comment: string;
    SplitComment(Text, Code, Comment);
    var At := TokenAt(Code, ':=');
    if At > 0 then
    begin
      var Indent := Copy(Code, 1, Length(Code) - Length(TrimLeft(Code)));
      var Left := Trim(Copy(Code, 1, At - 1));
      var Right := Trim(Copy(Code, At + 2, MaxInt));
      var Ending := '';
      if Right.EndsWith(';') then
      begin
        Ending := ';';
        Right := TrimRight(Copy(Right, 1, Length(Right) - 1));
      end;
      { the space before the comment as it was }
      var Gap := Copy(Code, Length(TrimRight(Code)) + 1, MaxInt);
      if (Left <> '') and (Right <> '') then
      begin
        Text := Indent + Right + ' := ' + Left + Ending + (if Comment <> '' then Gap + Comment else '');
        Inc(Swapped);
      end;
    end;
    Lines := Lines + [Text];
  end;

  if Swapped > 0 then
  begin
    var Start := GetPosition(1, First);
    var Finish := GetPosition(Length(Editor.Lines[Last]) + 1, Last);
    Editor.TextBetween[Start, Finish] := string.Join(sLineBreak, Lines);
    Editor.Modified := True;
    Shell.EditorChanged(Editor);
  end;

  ACall.ResultDoc := JsonObjectOf(['swapped', Swapped, 'firstLine', First + 1, 'lastLine', Last + 1]);
end;

procedure TIdeModuleApi.CopyAsHtml(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);
  var Html := Editor.TextToHTML(True);
  var Plain := if Editor.SelectionAvailable then Editor.SelectedText else Editor.Text;
  if not SameText(ACall.ArgText('clipboard', 'true'), 'false') then
    Editor.SetClipboardText(Plain, Html);
  ACall.ResultDoc := JsonObjectOf(['html', Html, 'length', Length(Plain)]);
end;

procedure TIdeModuleApi.GoToMessage(ACall: TCommandCall; AForward: Boolean);
begin
  var Errors := Shell.MessageArea.Errors;
  var Count := Length(Shell.MessageArea.ErrorRows);
  var Index := Errors.SelectedIndex;

  { none chosen yet: the first going forward, the last going back; at an end it stays }
  if Index < 0 then
    Index := if AForward then 0 else Count - 1
  else
    Index := if AForward then Index + 1 else Index - 1;

  var Found := (Index >= 0) and (Index < Count);
  if not Found then
  begin
    Shell.Log(SRes(@SLogNoMessageToGo));
    ACall.ResultDoc := JsonObjectOf(['found', False, 'count', Count]);
    Exit;
  end;

  Errors.SelectedIndex := Index;
  Shell.GoToDiagnostic(Index);
  var Diagnostic := Shell.MessageArea.ErrorRows[Index];
  ACall.ResultDoc := JsonObjectOf(['found', True, 'count', Count, 'index', Index, 'file', Diagnostic.FileName,
    'line', Diagnostic.Line, 'column', Diagnostic.Column, 'severity', Diagnostic.Severity, 'message',
    Diagnostic.Message]);
end;

procedure TIdeModuleApi.GoToChange(ACall: TCommandCall; AForward: Boolean);
begin
  var Editor := EditorAt(ACall);
  var Lines := Editor.Lines;
  var Step := if AForward then 1 else -1;
  var Line := Editor.TextPosition.Line;

  { out of the block the caret is in, over the unchanged lines, then (going back) to the block's first line }
  while (Line >= 0) and (Line < Lines.Count) and (Lines.LineState[Line] <> lsNone) do
    Inc(Line, Step);

  while (Line >= 0) and (Line < Lines.Count) and (Lines.LineState[Line] = lsNone) do
    Inc(Line, Step);

  var Found := (Line >= 0) and (Line < Lines.Count);
  if Found and not AForward then
    while (Line > 0) and (Lines.LineState[Line - 1] <> lsNone) do
      Dec(Line);

  if Found then
  begin
    Editor.TextPosition := GetPosition(1, Line);
    EditorCaretMoved(Editor);
  end;

  var Doc := PositionDoc(PathOf(Editor), Editor.TextPosition);
  Doc.B['found'] := Found;
  if not Found then
    Shell.Log(SRes(@SLogNoTargetHere));
  ACall.ResultDoc := Doc;
end;
{ the token index after the routine whose name is at AIndex (the word procedure ... passed): its heading, its
  declarations (a nested routine skipped the same way), its body; AVarLast: its own var sections' last token (-1 none) }
function SkipRoutine(const ATokens: TArray<TToken>; AIndex: Integer; out AVarLast: Integer;
  ABodies: TList<TPoint> = nil): Integer;
begin
  AVarLast := -1;
  var Index := AIndex;

  { the heading: to the ';' outside its parentheses }
  var Depth := 0;
  while (ATokens[Index].Kind <> tkEnd) and not ((Depth = 0) and ATokens[Index].IsWord(';')) do
  begin
    if ATokens[Index].IsWord('(') then
      Inc(Depth)
    else
    if ATokens[Index].IsWord(')') then
      Dec(Depth);
    Inc(Index);
  end;

  { the declarations, to the body; a local record or class (its methods' headings are not routines) to its end }
  var InVar := False;
  var TypeDepth := 0;
  while ATokens[Index].Kind <> tkEnd do
  begin
    var Token := ATokens[Index];

    if (TypeDepth = 0) and (Token.IsWord('begin') or Token.IsWord('asm')) then
      Break;

    if (TypeDepth = 0) and (Token.IsWord('forward') or Token.IsWord('external')) then
    begin
      while (ATokens[Index].Kind <> tkEnd) and not ATokens[Index].IsWord(';') do
        Inc(Index);
      Exit(Index + 1);
    end;

    var IsRoutineWord := Token.IsWord('procedure') or Token.IsWord('function') or Token.IsWord('constructor') or
      Token.IsWord('destructor');
    if (TypeDepth = 0) and IsRoutineWord and ATokens[Index - 1].IsWord(';') then
    begin
      InVar := False;
      var NestedVar: Integer;
      Index := SkipRoutine(ATokens, Index + 1, NestedVar, ABodies);
      Continue;
    end;

    if (TypeDepth = 0) and Token.IsWord('var') then
      InVar := True
    else
    if (TypeDepth = 0) and (Token.IsWord('const') or Token.IsWord('type') or Token.IsWord('label') or
      Token.IsWord('resourcestring') or Token.IsWord('threadvar')) then
      InVar := False
    else
    begin
      { record ... end; = class ... end, but not class of T, class; or class(TBase); }
      var OpensType := Token.IsWord('record');
      if (Token.IsWord('class') or Token.IsWord('interface')) and ATokens[Index - 1].IsWord('=') and
        not ATokens[Index + 1].IsWord('of') and not ATokens[Index + 1].IsWord(';') then
      begin
        OpensType := True;
        if ATokens[Index + 1].IsWord('(') then
        begin
          var Close := Index + 1;
          while (ATokens[Close].Kind <> tkEnd) and not ATokens[Close].IsWord(')') do
            Inc(Close);
          if ATokens[Close + 1].IsWord(';') then
            OpensType := False;
        end;
      end;

      if OpensType then
        Inc(TypeDepth)
      else
      if Token.IsWord('end') and (TypeDepth > 0) then
        Dec(TypeDepth);

      if InVar and (Token.Kind <> tkDirective) then
        AVarLast := Index;
    end;

    Inc(Index);
  end;

  { the body: begin (asm) .. its end }
  var BodyStart := Index;
  Depth := 0;
  while ATokens[Index].Kind <> tkEnd do
  begin
    var Token := ATokens[Index];
    if Token.IsWord('begin') or ChoiceHasEnd(ATokens, Index) or Token.IsWord('try') or Token.IsWord('asm') or
      Token.IsWord('record') then
      Inc(Depth)
    else
    if Token.IsWord('end') then
      Dec(Depth);
    Inc(Index);
    if Depth = 0 then
      Break;
  end;
  Result := Index;
  if Assigned(ABodies) then
    ABodies.Add(Point(BodyStart, Index - 1));
end;

{ the token at a line and column (from 1); -1 none }
function TokenIndexAt(const ATokens: TArray<TToken>; ALine, AColumn: Integer): Integer;
begin
  Result := -1;
  for var Index := 0 to High(ATokens) do
    if (ATokens[Index].Line = ALine) and (ATokens[Index].Column = AColumn) then
      Exit(Index);
end;

procedure TIdeModuleApi.GoToUses(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);
  var CaretLine := Editor.TextPosition.Line + 1;
  var Found := False;
  var Place := Editor.TextPosition;

  var Tokens := Tokenize(Editor.Text);
  var Outline := ParseOutline(Editor.Text);
  try
    { the caret's section (or the one asked for): a unit's implementation starts at the word }
    var ImplementationLine := MaxInt;
    for var Token in Tokens do
      if Token.IsWord('implementation') then
      begin
        ImplementationLine := Token.Line;
        Break;
      end;
    var Section := ACall.ArgText('section', if CaretLine > ImplementationLine then 'implementation' else 'interface');
    var WantImplementation := SameText(Section, 'implementation');

    var Clause: TOutlineNode := nil;
    for var Index := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[Index].Kind = okUses) and (Outline.Root[Index].InImplementation = WantImplementation) then
        Clause := Outline.Root[Index];

    { its ';' }
    if Assigned(Clause) then
    begin
      var Index := TokenIndexAt(Tokens, Clause.Line, Clause.Column);
      if Index >= 0 then
      begin
        while (Tokens[Index].Kind <> tkEnd) and not Tokens[Index].IsWord(';') do
          Inc(Index);
        if Tokens[Index].IsWord(';') then
        begin
          Found := True;
          Place := GetPosition(Tokens[Index].Column, Tokens[Index].Line - 1);
        end;
      end;
    end;
  finally
    Outline.Free;
  end;

  if Found then
  begin
    if Editor = Shell.ActiveEditor then
      Shell.RecordPlace;
    Editor.TextPosition := Place;
    EditorCaretMoved(Editor);
  end;

  var Doc := PositionDoc(PathOf(Editor), Editor.TextPosition);
  Doc.B['found'] := Found;
  if not Found then
    Shell.Log(SRes(@SLogNoTargetHere));
  ACall.ResultDoc := Doc;
end;

procedure TIdeModuleApi.GoToVar(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);
  var CaretLine := Editor.TextPosition.Line + 1;
  var Found := False;
  var Place := Editor.TextPosition;

  var Tokens := Tokenize(Editor.Text);
  var Outline := ParseOutline(Editor.Text);
  try
    { the routine with a body around the caret }
    var Routine: TOutlineNode := nil;
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[Index];
      if (Node.Kind = okRoutine) and Node.InImplementation and (Node.Line <= CaretLine) and (CaretLine <= Node.EndLine) then
        Routine := Node;
    end;

    { its var sections' last line: the caret at its end }
    if Assigned(Routine) then
    begin
      var Index := TokenIndexAt(Tokens, Routine.Line, Routine.Column);
      if Index >= 0 then
      begin
        var VarLast: Integer;
        SkipRoutine(Tokens, Index, VarLast);
        if VarLast >= 0 then
        begin
          Found := True;
          var Line := Tokens[VarLast].Line - 1;
          Place := GetPosition(Length(Editor.Lines[Line]) + 1, Line);
        end;
      end;
    end;
  finally
    Outline.Free;
  end;

  if Found then
  begin
    if Editor = Shell.ActiveEditor then
      Shell.RecordPlace;
    Editor.TextPosition := Place;
    EditorCaretMoved(Editor);
  end;

  var Doc := PositionDoc(PathOf(Editor), Editor.TextPosition);
  Doc.B['found'] := Found;
  if not Found then
    Shell.Log(SRes(@SLogNoTargetHere));
  ACall.ResultDoc := Doc;
end;

{ the text of the string literals in a piece of Pascal: 'a''b', #13 / #$0D, sLineBreak, a triple-quoted multi-line
  string (its closing line's indentation off each line); what is between them (+, spaces, line breaks, comments,
  other names) goes }
function StringsTextOf(const ACode: string): string;
begin
  Result := '';
  var Index := 1;
  var Count := Length(ACode);

  while Index <= Count do
  begin
    var Ch := ACode[Index];

    { ''' and a line break: a multi-line string, to the line that starts with ''' }
    if (Ch = '''') and (Copy(ACode, Index, 3) = '''''''') and (Index + 3 <= Count) and
      CharInSet(ACode[Index + 3], [#13, #10]) then
    begin
      var LineStart := Index + 3;
      if Copy(ACode, LineStart, 2) = #13#10 then
        Inc(LineStart, 2)
      else
        Inc(LineStart);

      var Content: TArray<string> := nil;
      Index := Count + 1;
      while LineStart <= Count do
      begin
        var LineEnd := LineStart;
        while (LineEnd <= Count) and (ACode[LineEnd] <> #10) do
          Inc(LineEnd);
        var LineText := Copy(ACode, LineStart, LineEnd - LineStart);
        if LineText.EndsWith(#13) then
          SetLength(LineText, Length(LineText) - 1);

        var Indent := Length(LineText) - Length(TrimLeft(LineText));
        if TrimLeft(LineText).StartsWith('''''''') then
        begin
          for var ContentIndex := 0 to High(Content) do
            Content[ContentIndex] := Copy(Content[ContentIndex], Indent + 1, MaxInt);
          Index := LineStart + Indent + 3;
          Break;
        end;

        Content := Content + [LineText];
        LineStart := LineEnd + 1;
      end;

      Result := Result + string.Join(sLineBreak, Content);
      Continue;
    end;

    if Ch = '''' then
    begin
      Inc(Index);
      while Index <= Count do
      begin
        if ACode[Index] = '''' then
        begin
          if (Index < Count) and (ACode[Index + 1] = '''') then
          begin
            Result := Result + '''';
            Inc(Index, 2);
            Continue;
          end;
          Inc(Index);
          Break;
        end;
        Result := Result + ACode[Index];
        Inc(Index);
      end;
      Continue;
    end;

    { #13, #$0D }
    if Ch = '#' then
    begin
      Inc(Index);
      var Digits := '';
      if (Index <= Count) and (ACode[Index] = '$') then
      begin
        Digits := '$';
        Inc(Index);
        while (Index <= Count) and CharInSet(ACode[Index], ['0'..'9', 'a'..'f', 'A'..'F']) do
        begin
          Digits := Digits + ACode[Index];
          Inc(Index);
        end;
      end
      else
        while (Index <= Count) and CharInSet(ACode[Index], ['0'..'9']) do
        begin
          Digits := Digits + ACode[Index];
          Inc(Index);
        end;
      var Code := StrToIntDef(Digits, -1);
      if Code >= 0 then
        Result := Result + Char(Code);
      Continue;
    end;

    { comments }
    if (Ch = '/') and (Index < Count) and (ACode[Index + 1] = '/') then
    begin
      while (Index <= Count) and not CharInSet(ACode[Index], [#13, #10]) do
        Inc(Index);
      Continue;
    end;
    if (Ch = '{') and not IsBodyBrace(ACode, Index) then
    begin
      while (Index <= Count) and (ACode[Index] <> '}') do
        Inc(Index);
      Inc(Index);
      Continue;
    end;
    if (Ch = '(') and (Index < Count) and (ACode[Index + 1] = '*') then
    begin
      var Close := Pos('*)', ACode, Index + 2);
      Index := if Close > 0 then Close + 2 else Count + 1;
      Continue;
    end;

    { names: sLineBreak is a line break, the others go }
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '_']) then
    begin
      var Start := Index;
      while (Index <= Count) and CharInSet(ACode[Index], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
        Inc(Index);
      var Name := Copy(ACode, Start, Index - Start);
      if SameText(Name, 'sLineBreak') or SameText(Name, 'System.sLineBreak') then
        Result := Result + sLineBreak;
      Continue;
    end;

    Inc(Index);
  end;
end;

{ a line as a Pascal literal: quotes doubled, control characters as #n ('' for none) }
function PascalLiteral(const ALine: string): string;
begin
  Result := '';
  var InQuote := False;

  for var Ch in ALine do
    if Ch < ' ' then
    begin
      if InQuote then
        Result := Result + '''';
      InQuote := False;
      Result := Result + '#' + IntToStr(Ord(Ch));
    end
    else
    begin
      if not InQuote then
        Result := Result + '''';
      InQuote := True;
      Result := Result + (if Ch = '''' then '''''' else Ch);
    end;

  if InQuote then
    Result := Result + ''''
  else
  if Result = '' then
    Result := '''''';
end;

procedure TIdeModuleApi.CopyStringsText(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);
  var Text := StringsTextOf(Editor.SelectedText);

  { nothing selected: the clipboard keeps what it has }
  if (Text <> '') and not SameText(ACall.ArgText('clipboard', 'true'), 'false') then
    Vcl.Clipbrd.Clipboard.AsText := Text;

  ACall.ResultDoc := JsonObjectOf(['text', Text]);
end;

procedure TIdeModuleApi.InsertGuid(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);

  { in SQL the same key gives the statement its id }
  if not ACall.HasArg('form') and not Editor.SelectionAvailable and PutSqlId(ACall, Editor) then
    Exit;

  var Guid: TGUID;
  CreateGUID(Guid);
  var GuidText := GUIDToString(Guid);
  var Made := if SameText(ACall.ArgText('form', 'interface'), 'plain') then GuidText else '[''' + GuidText + ''']';

  if Editor.SelectionAvailable then
    Editor.SelectedText := Made
  else
    Editor.TextBetween[Editor.TextPosition, Editor.TextPosition] := Made;
  Editor.Modified := True;
  Shell.EditorChanged(Editor);

  ACall.ResultDoc := JsonObjectOf(['guid', GuidText, 'text', Made]);
end;

function TIdeModuleApi.PutSqlId(ACall: TCommandCall; AEditor: TCodeEditor): Boolean;
begin
  { offsets in the lines joined with #10 }
  var Text := '';
  var Caret := 0;
  var Position := AEditor.TextPosition;
  var Builder := autofree TStringBuilder.Create;
  for var I := 0 to AEditor.Lines.Count - 1 do
  begin
    if I = Position.Line then
      Caret := Builder.Length + Position.Char;
    Builder.Append(AEditor.Lines[I]).Append(#10);
  end;
  Text := Builder.ToString;

  var First: Integer := 1;
  var Count: Integer := Length(Text);
  var Extension := LowerCase(ExtractFileExt(PathOf(AEditor)));
  var IsSql := Extension = '.sql';
  if not IsSql and (not MatchText(Extension, ['.pas', '.fpr', '.fpk', '.dpr', '.dpk', '.inc', '.lpr', '.pp']) or
    not SqlInPascal(Text, Caret, First, Count)) then
    Exit(False);

  var Id := NewSqlId;
  var PlaceFirst, PlaceLength: Integer;
  var Made: string;
  if not SqlIdPlace(Copy(Text, First, Count), Caret - First + 1, Id, PlaceFirst, PlaceLength, Made) then
    Exit(False);

  { back to lines: the place is within one }
  var Start := Position;
  Start.Line := 0;
  var Left := First + PlaceFirst - 1;
  while Left > Length(AEditor.Lines[Start.Line]) + 1 do
  begin
    Dec(Left, Length(AEditor.Lines[Start.Line]) + 1);
    Inc(Start.Line);
  end;
  Start.Char := Left;
  var Finish := Start;
  Finish.Char := Start.Char + PlaceLength;

  AEditor.TextBetween[Start, Finish] := Made;
  AEditor.Modified := True;
  Shell.EditorChanged(AEditor);

  ACall.ResultDoc := JsonObjectOf(['sqlId', Id, 'text', Trim(Made), 'line', Start.Line + 1]);
  Result := True;
end;

procedure TIdeModuleApi.InsertSqlId(ACall: TCommandCall);
begin
  if not PutSqlId(ACall, EditorAt(ACall)) then
    raise Exception.CreateRes(@SEditorNoSqlHere);
end;

procedure TIdeModuleApi.PasteAsStrings(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);
  var Text := if ACall.HasArg('text') then ACall.ArgText('text') else Vcl.Clipbrd.Clipboard.AsText;
  var Style := ACall.ArgText('style', 'lines');

  { where the expression starts: the lines after the first go under it (a multi-line string's lines: the line's
    indentation and two more) }
  var Start := Editor.TextPosition;
  if Editor.SelectionAvailable then
  begin
    Start := Editor.SelectionStartPosition;
    var Finish := Editor.SelectionEndPosition;
    if (Finish.Line < Start.Line) or ((Finish.Line = Start.Line) and (Finish.Char < Start.Char)) then
      Start := Finish;
  end;
  var LineText := Editor.Lines[Start.Line];
  var LineIndent := Length(LineText) - Length(TrimLeft(LineText));

  var Lines := Text.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  var Made := '';
  if SameText(Style, 'multiline') then
  begin
    for var Line in Lines do
      if Line.Contains('''''''') then
        raise Exception.Create('a line has three quotes: a multi-line string cannot hold it');

    var Indent := StringOfChar(' ', LineIndent + 2);
    Made := '''''''';
    for var Line in Lines do
      Made := Made + sLineBreak + (if Line = '' then '' else Indent + Line);
    Made := Made + sLineBreak + Indent + '''''''';
  end
  else
  begin
    { a line break at the end: the last line ends with sLineBreak, no empty literal after it }
    var TrailingBreak := (Length(Lines) > 1) and (Lines[High(Lines)] = '');
    if TrailingBreak then
      SetLength(Lines, Length(Lines) - 1);

    var Indent := StringOfChar(' ', Max(0, Start.Char - 1));
    for var Index := 0 to High(Lines) do
    begin
      var Piece := PascalLiteral(Lines[Index]);
      if (Index < High(Lines)) or TrailingBreak then
        Piece := Piece + ' + sLineBreak';
      if Index < High(Lines) then
        Piece := Piece + ' +' + sLineBreak + Indent;
      Made := Made + Piece;
    end;
  end;

  { in place of the selection, one undo step }
  if Editor.SelectionAvailable then
    Editor.SelectedText := Made
  else
    Editor.TextBetween[Start, Start] := Made;
  Editor.Modified := True;
  Shell.EditorChanged(Editor);

  ACall.ResultDoc := JsonObjectOf(['text', Made, 'lines', Length(Lines)]);
end;

procedure TIdeModuleApi.PasteJsonAsTypes(ACall: TCommandCall);
begin
  var Json := if ACall.HasArg('json') then ACall.ArgText('json') else Vcl.Clipbrd.Clipboard.AsText;
  var RootName := ACall.ArgText('name', 'TRoot');

  if not ACall.HasArg('json') and not ACall.HasArg('name') and not Vcl.Base.Forms.Application.Unattended then
  begin
    { what cannot be read is told before the name is asked for }
    try
      JsonToTypes(Json, RootName);
    except
      on E: Exception do
        raise Exception.Create(SRes(@SPasteJsonNone, [E.Message]));
    end;
    if not InputQuery(SRes(@SEditorPasteJson), SRes(@SPasteJsonName), RootName) then
      Exit;
    RootName := Trim(RootName);
  end;

  var Made := JsonToTypes(Json, RootName);
  var Text := Made.Text;

  if not SameText(ACall.ArgText('insert', 'true'), 'false') then
  begin
    var Editor := EditorAt(ACall);
    if Editor.ReadOnly then
      raise Exception.Create('the editor is read only');

    { an empty line is taken, else under the caret's line; an empty line between it and its neighbours }
    var Line := Editor.TextPosition.Line;
    var OnEmpty := (Line < Editor.Lines.Count) and (Trim(Editor.Lines[Line]) = '');
    if not OnEmpty then
      Inc(Line);
    if not InTypeSection(Editor.Text, Line + 1) then
      Text := 'type' + sLineBreak + Text;
    var Added := Text.TrimRight([#13, #10]).Split([sLineBreak]);
    if (Line > 0) and (Trim(Editor.Lines[Line - 1]) <> '') and not SameText(Trim(Editor.Lines[Line - 1]), 'type') then
      Added := [''] + Added;
    var NextLine := if OnEmpty then Line + 1 else Line;
    if not OnEmpty and (NextLine < Editor.Lines.Count) and (Trim(Editor.Lines[NextLine]) <> '') then
      Added := Added + [''];

    Editor.BeginUndoBlock;
    try
      InsertLines(Editor, Line, Added);
      Editor.TextPosition := GetPosition(1, Line);
      if Made.HasAttributes then
        Shell.AddUsesUnit(Editor, 'System.JsonMapper', True);
    finally
      Editor.EndUndoBlock;
    end;
    Editor.Modified := True;
    Shell.EditorChanged(Editor);
    Shell.Log(SRes(@SPasteJsonDone, [Length(Made.Names), string.Join(', ', Made.Names)]));
  end;

  var Doc := JsonObjectOf(['text', Text, 'rootIsArray', Made.RootIsArray]);
  for var Name in Made.Names do
    Doc.A['names'].Add(Name);
  ACall.ResultDoc := Doc;
end;

procedure TIdeModuleApi.ShowInDesigner(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);
  var ComponentName := '';
  var ComponentClass := '';
  var Found := Shell.FormDesigner.ComponentAt(Editor, ComponentName, ComponentClass) and
    Shell.FormDesigner.ShowComponent(ChangeFileExt(PathOf(Editor), '.form'), ComponentName);

  if not Found then
    Shell.Log(SRes(@SShowInDesignerNone));
  ACall.ResultDoc := JsonObjectOf(['found', Found, 'name', ComponentName, 'class', ComponentClass]);
end;

{ a file's text as the IDE has it: its editor's (what is typed, saved or not), else the file's on disk }
function TIdeModuleApi.TextOf(const APath: string): string;
begin
  var Editor := Shell.EditorForFile(APath);
  if Assigned(Editor) then
    Exit(Editor.Text);
  if not FileExists(APath) then
    raise Exception.Create('no such file: ' + APath);
  Result := TFile.ReadAllText(APath);
end;

{ a text's lines for a diff: the line break at the end ends the last line, it starts no empty one (git's) }
function DiffLinesOf(const AText: string): TArray<string>;
begin
  Result := SplitLines(AText);
  if (Length(Result) > 0) and (Result[High(Result)] = '') then
    SetLength(Result, Length(Result) - 1);
end;

procedure TIdeModuleApi.CompareFiles(ACall: TCommandCall; APick: Boolean);
begin
  { the file: the one asked for, else the one in front }
  var Left := ExpandFileName(ACall.ArgText('left', ACall.ArgText('path')));
  if ACall.ArgText('left', ACall.ArgText('path')) = '' then
  begin
    if Shell.ActiveEditor = nil then
      raise Exception.Create('no editor open');
    Left := PathOf(Shell.ActiveEditor);
  end;

  { the other: given, picked (Compare With), or none - the file on disk against its editor }
  var Right := ACall.ArgText('right');
  if (Right = '') and APick then
  begin
    var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
    try
      if not FileDialog.Execute(Shell.Handle) then
      begin
        ACall.ResultDoc := JsonObjectOf(['cancelled', True]);
        Exit;
      end;
      Right := FileDialog.FileName;
    finally
      FileDialog.Free;
    end;
  end;

  var OldText, NewText, OldTitle, NewTitle: string;
  if Right = '' then
  begin
    if not FileExists(Left) then
      raise Exception.Create('no such file on disk: ' + Left);
    OldText := TFile.ReadAllText(Left);
    NewText := TextOf(Left);
    OldTitle := SRes(@SCompareSaved, [ExtractFileName(Left)]);
    NewTitle := SRes(@SCompareEditing, [ExtractFileName(Left)]);
  end
  else
  begin
    Right := ExpandFileName(Right);
    { the picked file is the old side: the one in front is what is being worked on }
    if APick then
    begin
      var Swap := Left;
      Left := Right;
      Right := Swap;
    end;
    OldText := TextOf(Left);
    NewText := TextOf(Right);
    OldTitle := Left;
    NewTitle := Right;
  end;

  var HunkCount: Integer;
  var Diff := UnifiedDiff(DiffLinesOf(OldText), DiffLinesOf(NewText), OldTitle, NewTitle, 3, HunkCount);
  var Added := 0;
  var Removed := 0;
  for var Line in Diff.Split([#10]) do
    if Line.StartsWith('+') and not Line.StartsWith('+++ ') then
      Inc(Added)
    else
    if Line.StartsWith('-') and not Line.StartsWith('--- ') then
      Inc(Removed);

  { the window: the two side by side (read-only), Close }
  if not SameText(ACall.ArgText('show', 'true'), 'false') then
  begin
    var Dialog := Shell.ModalDialog(SRes(@SFileCompare), dsView);
    try
      Dialog.BorderStyle := bsSizeable;
      var Bar := TPanel.Create(Dialog);
      Bar.Parent := Dialog;
      Bar.Align := alBottom;
      Bar.Height := 44;
      var Close := TButton.Create(Dialog);
      Close.Parent := Bar;
      Close.Caption := SRes(@SDialogClose);
      Close.ModalResult := mrCancel;
      Close.Cancel := True;
      Close.Default := True;
      Close.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
      Close.Anchors := [akRight, akTop];
      var Viewer := TDiffViewer.Create(Dialog);
      Viewer.Parent := Dialog;
      Viewer.Align := alClient;
      Viewer.LeftTitle := OldTitle;
      Viewer.RightTitle := NewTitle;
      var LeftSyntax := FindHighlighterFile(HighlighterFor(Left));
      var RightSyntax := if Right = '' then LeftSyntax else FindHighlighterFile(HighlighterFor(Right));
      if LeftSyntax <> '' then
        Viewer.LeftEditor.Highlighter.LoadFromFile(LeftSyntax);
      if RightSyntax <> '' then
        Viewer.RightEditor.Highlighter.LoadFromFile(RightSyntax);
      Viewer.SetTexts(OldText, NewText);
      Dialog.ShowModal;
    finally
      Dialog.Free;
    end;
  end;

  ACall.ResultDoc := JsonObjectOf(['left', OldTitle, 'right', NewTitle, 'changes', HunkCount, 'added', Added,
    'removed', Removed, 'diff', Diff]);
end;

type
  { a text the unit's code has: its resource's name, where it is (token lines and columns), declared already }
  TExtractedString = record
    Literal, Name: string;
    Declared: Boolean;
    Places: TArray<TPoint>;
  end;

{ the string literals of AText's routine bodies, by text in the order met; '' a not a unit (no implementation) }
function ExtractedStringsOf(const AText: string; AAll: Boolean; out AFound: TArray<TExtractedString>): Boolean;
begin
  AFound := nil;
  var Tokens := Tokenize(AText);
  var ImplementationAt := -1;
  for var Index := 0 to High(Tokens) do
    if Tokens[Index].IsWord('implementation') then
    begin
      ImplementationAt := Index;
      Break;
    end;
  if ImplementationAt < 0 then
    Exit(False);

  { the names taken; the resourcestrings declared (their text -> name) }
  var Taken := TStringList.Create;
  var Declared := TDictionary<string, string>.Create;
  var Bodies := TList<TPoint>.Create;
  var Outline := ParseOutline(AText);
  try
    Taken.CaseSensitive := False;
    Taken.Sorted := True;
    Taken.Duplicates := dupIgnore;
    var Section := '';
    for var Index := 0 to High(Tokens) do
    begin
      var Token := Tokens[Index];
      if Token.Kind = tkIdentifier then
      begin
        Taken.Add(Token.Text);
        if Token.IsWord('resourcestring') or Token.IsWord('const') or Token.IsWord('var') or Token.IsWord('type') or
          Token.IsWord('begin') or Token.IsWord('procedure') or Token.IsWord('function') then
          Section := LowerCase(Token.Text);
        if (Section = 'resourcestring') and (Index + 3 <= High(Tokens)) and Tokens[Index + 1].IsWord('=') and
          (Tokens[Index + 2].Kind = tkString) and Tokens[Index + 3].IsWord(';') then
          Declared.AddOrSetValue(Tokens[Index + 2].Text, Token.Text);
      end;
    end;

    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[Index];
      if (Node.Kind <> okRoutine) or not Node.InImplementation then
        Continue;
      var At := TokenIndexAt(Tokens, Node.Line, Node.Column);
      if At < 0 then
        Continue;
      var VarLast: Integer;
      SkipRoutine(Tokens, At, VarLast, Bodies);
    end;

    var ByText := TStringList.Create;
    try
      { 'Open' and 'open' are two texts }
      ByText.CaseSensitive := True;
      for var Body in Bodies do
      begin
        if Tokens[Body.X].IsWord('asm') then
          Continue;
        for var Index := Body.X + 1 to Body.Y - 1 do
        begin
          var Literal := Tokens[Index].Text;
          { a quoted text on one line: not $'..', not a multi-line one, not '' or #13 alone }
          if (Tokens[Index].Kind <> tkString) or not Literal.StartsWith('''') or Literal.StartsWith('''''''') or
            (Literal = '''''') or Literal.Contains(#10) or Literal.Contains(#13) then
            Continue;
          { a case's label ('a', 'b'..'c':) takes a constant only }
          var LabelEnd := Index + 1;
          while (LabelEnd + 1 < Body.Y) and (Tokens[LabelEnd].IsWord(',') or Tokens[LabelEnd].IsWord('..')) and
            (Tokens[LabelEnd + 1].Kind = tkString) do
            Inc(LabelEnd, 2);
          if Tokens[LabelEnd].IsWord(':') then
            Continue;
          var HasLetter := False;
          for var Ch in Literal do
            HasLetter := HasLetter or TCharacter.IsLetter(Ch);
          if not (HasLetter or AAll) then
            Continue;

          var Found := ByText.IndexOf(Literal);
          if Found < 0 then
          begin
            var Extracted: TExtractedString;
            Extracted.Literal := Literal;
            Extracted.Declared := Declared.ContainsKey(Literal);
            if Extracted.Declared then
              Extracted.Name := Declared[Literal]
            else
            begin
              { a name of its own: one the unit does not have }
              var Base := ResourceNameOf(Literal);
              Extracted.Name := Base;
              var Suffix := 1;
              while Taken.IndexOf(Extracted.Name) >= 0 do
              begin
                Inc(Suffix);
                Extracted.Name := Base + IntToStr(Suffix);
              end;
              Taken.Add(Extracted.Name);
            end;
            Extracted.Places := nil;
            AFound := AFound + [Extracted];
            Found := ByText.Add(Literal);
          end;
          AFound[Found].Places := AFound[Found].Places + [Point(Tokens[Index].Column, Tokens[Index].Line)];
        end;
      end;
    finally
      ByText.Free;
    end;
  finally
    Outline.Free;
    Bodies.Free;
    Declared.Free;
    Taken.Free;
  end;
  Result := True;
end;

{ the Extract All Strings list's events: the chosen string's name in the box, changed there }
type
  TExtractStringsList = class(TComponent)
  public
    Found: TArray<TExtractedString>;
    Names: TArray<string>;
    List: TTreeView;
    NameEdit: TEdit;
    Chosen: Integer;
    function Caption(AIndex: Integer): string;
    procedure NodeSelected(ANode: TTreeNode);
    procedure NameChanged(ASender: TObject);
  end;

function TExtractStringsList.Caption(AIndex: Integer): string;
begin
  Result := Format('%s = %s  (%d)', [Names[AIndex], Found[AIndex].Literal, Length(Found[AIndex].Places)]);
end;

procedure TExtractStringsList.NodeSelected(ANode: TTreeNode);
begin
  Chosen := if Assigned(ANode) then List.RootNodes.IndexOf(ANode) else -1;
  NameEdit.Enabled := (Chosen >= 0) and not Found[Chosen].Declared;
  NameEdit.Text := if Chosen >= 0 then Names[Chosen] else '';
end;

procedure TExtractStringsList.NameChanged(ASender: TObject);
begin
  if (Chosen < 0) or Found[Chosen].Declared or not IsValidIdent(Trim(NameEdit.Text)) then
    Exit;
  Names[Chosen] := Trim(NameEdit.Text);
  List.RootNodes[Chosen].Text := Caption(Chosen);
end;

{ AText with the texts chosen in their resources' places and declared; the places' lines end alike }
function WithExtractedStrings(const AText: string; const AFound: TArray<TExtractedString>): string;
begin
  var Lines := AText.Replace(#13#10, #10).Split([#10]);
  { the places, the right ones first on each line (the left ones keep their columns) }
  var Edits := TList<TPoint>.Create;
  var EditNames := TStringList.Create;
  try
    for var Index := 0 to High(AFound) do
      for var Place in AFound[Index].Places do
      begin
        Edits.Add(Place);
        EditNames.Add(IntToStr(Index));
      end;
    var Order: TArray<Integer> := nil;
    for var Index := 0 to Edits.Count - 1 do
      Order := Order + [Index];
    TArray.Sort<Integer>(Order, TComparer<Integer>.Construct(
      function(const ALeft, ARight: Integer): Integer
      begin
        Result := Edits[ARight].Y - Edits[ALeft].Y;
        if Result = 0 then
          Result := Edits[ARight].X - Edits[ALeft].X;
      end));
    var FirstLine := MaxInt;
    for var Index in Order do
    begin
      var Place := Edits[Index];
      var Extracted := AFound[StrToInt(EditNames[Index])];
      var Line := Lines[Place.Y - 1];
      Lines[Place.Y - 1] := Copy(Line, 1, Place.X - 1) + Extracted.Name + Copy(Line, Place.X + Length(Extracted.Literal), MaxInt);
      FirstLine := Min(FirstLine, Place.Y - 1);
    end;

    var Declarations: TArray<string> := nil;
    for var Extracted in AFound do
      if not Extracted.Declared then
        Declarations := Declarations + ['  ' + Extracted.Name + ' = ' + Extracted.Literal + ';'];
    if (Declarations <> nil) and not AddResourceStrings(Lines, Declarations, FirstLine) then
      raise Exception.Create('no implementation section before the strings');
  finally
    EditNames.Free;
    Edits.Free;
  end;
  Result := string.Join(sLineBreak, Lines);
end;

procedure TIdeModuleApi.ExtractAllStrings(ACall: TCommandCall);
begin
  var Editor := EditorAt(ACall);
  var Found: TArray<TExtractedString>;
  if not ExtractedStringsOf(Editor.Text, ACall.ArgText('all', 'false') = 'true', Found) then
    raise Exception.Create('not a unit: no implementation');

  { the names asked for (text -> name), the texts left }
  var Kept: TArray<TExtractedString> := nil;
  var Skipped := TStringList.Create;
  try
    if ACall.Args.Contains('skip') then
      for var Index := 0 to ACall.Args.A['skip'].Count - 1 do
        Skipped.Add(IntToStr(ACall.Args.A['skip'].I[Index]));
    for var Index := 0 to High(Found) do
    begin
      if Skipped.IndexOf(IntToStr(Index)) >= 0 then
        Continue;
      var Extracted := Found[Index];
      if ACall.Args.Contains('names') and ACall.Args.O['names'].Contains(Extracted.Literal) and not Extracted.Declared then
      begin
        Extracted.Name := ACall.Args.O['names'].S[Extracted.Literal];
        if not IsValidIdent(Extracted.Name) then
          raise Exception.CreateFmt('%s is not a name', [Extracted.Name]);
      end;
      Kept := Kept + [Extracted];
    end;
  finally
    Skipped.Free;
  end;

  var List := TJsonArray.Create;
  for var Index := 0 to High(Found) do
  begin
    var Places := TJsonArray.Create;
    for var Place in Found[Index].Places do
      Places.Add(JsonObjectOf(['line', Place.Y, 'column', Place.X]));
    List.Add(JsonObjectOf(['index', Index, 'text', Found[Index].Literal, 'name', Found[Index].Name, 'declared',
      Found[Index].Declared, 'places', Places]));
  end;

  var Changed := 0;
  if (ACall.ArgText('preview', 'false') <> 'true') and (Kept <> nil) then
  begin
    ReplaceEditorText(Editor, WithExtractedStrings(Editor.Text, Kept));
    for var Extracted in Kept do
      Inc(Changed, Length(Extracted.Places));
  end;
  ACall.ResultDoc := JsonObjectOf(['strings', List, 'changed', Changed]);
end;

procedure TIdeModuleApi.ExtractAllStringsDialog;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Found: TArray<TExtractedString>;
  if not ExtractedStringsOf(Editor.Text, False, Found) or (Found = nil) then
  begin
    Shell.Log(SRes(@SExtractStringsNone));
    Exit;
  end;

  var Dialog := Shell.ModalDialog(SRes(@SExtractStringsTitle), dsMedium);
  try
    var Said := TLabel.Create(Dialog);
    Said.Parent := Dialog;
    Said.Caption := SRes(@SExtractStringsPrompt);
    var Holder := TExtractStringsList.Create(Dialog);
    Holder.Found := Found;
    Holder.Chosen := -1;
    for var Extracted in Found do
      Holder.Names := Holder.Names + [Extracted.Name];
    var List := TTreeView.Create(Dialog);
    List.ToggleOnNodeClick := False;
    List.Parent := Dialog;
    List.ShowCheckBoxes := True;
    TCodeRows.Create(Dialog, Shell, Editor, crCode).Attach(List);
    Holder.List := List;
    for var Index := 0 to High(Found) do
      List.RootNodes.Add(Holder.Caption(Index)).Checked := True;
    { the chosen one's name }
    var NameLabel := TLabel.Create(Dialog);
    NameLabel.Parent := Dialog;
    NameLabel.Caption := SRes(@SPromptResourceName);
    var NameEdit := TEdit.Create(Dialog);
    NameEdit.Parent := Dialog;
    Holder.NameEdit := NameEdit;
    List.OnNodeSelected := Holder.NodeSelected;
    NameEdit.OnChange := Holder.NameChanged;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;

    var Skip := TJsonArray.Create;
    var Renamed := TJsonObject.Create;
    for var Index := 0 to High(Found) do
    begin
      if not List.RootNodes[Index].Checked then
        Skip.Add(Index);
      if Holder.Names[Index] <> Found[Index].Name then
        Renamed.S[Found[Index].Literal] := Holder.Names[Index];
    end;
    var Args := JsonObjectOf(['skip', Skip, 'names', Renamed]);
    try
      ExecuteCommand('refactor.extractAllStrings', Args.ToJSON(True));
    finally
      Args.Free;
    end;
  finally
    Dialog.Free;
  end;
end;

end.
