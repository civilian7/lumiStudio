unit IdeSelfTest;

{ lumiStudio's self-check: lumiStudio <bitmap>.bmp goes through the IDE unattended, writes each check to
  <bitmap>.txt and paints the window into the bitmap (tests\sc\run_pilots.ps1) - moved out of lumiStudio.fpr }

interface

{$REGION 'uses'}
uses
  IdeShell, IdeGit;
{$ENDREGION}

{ the checks on the built IDE; the program ends with 1 when one failed }
procedure RunSelfTest(AShell: TIdeShell);

implementation

{$REGION 'uses'}
uses
  { first: its names (TStyleSheet ...) do not hide the platform's }
  Vcl.Style,
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.TypInfo, System.StrUtils, System.UITypes, System.Async,
  Winapi.Windows, Winapi.Imm, Winapi.ActiveX, Winapi.ShellAPI, Win32.System.Threading, Win32.UI.WindowsAndMessaging, Winapi.Messages, Vcl.WinForms, Vcl.WinControls,
  Vcl.Graphics, Vcl.Direct2D, Vcl.Commands, Vcl.Jobs, Vcl.Styles, Vcl.Base.Graphics, Vcl.Base.Forms, Vcl.Base.StdCtrls, Vcl.Base.ExtCtrls, Vcl.FormFile, Vcl.FormFile.Design, Vcl.Designer, Vcl.Timers, Vcl.CommandServer,
  System.Json, Net.Http.Proxy, Net.Http.Server, Net.Http.Exchange, Net.HttpRequest, Vcl.Shell.DragFiles, Vcl.MarkdownViewer, Vcl.TreeView, Vcl.ListBox, Vcl.PageControl, Vcl.Dock.TabControl, Vcl.Dock.Panel, Vcl.Dock.Splitter, Vcl.Dock.Host, Vcl.Dock.Types, Vcl.Dock.AutoHide, Vcl.GridPanel, Vcl.Edit, Vcl.Buttons, Vcl.Labels, Vcl.HintWindow,
  IdeLanguageTexts, IdeModelViewer, Insight.Format, LumiFormat, Insight.Metrics, Insight.Outline, Insight.Flow, Vcl.Inspector, Vcl.Inspector.Types, Vcl.Inspector.Editors, Vcl.Inspector.Dialogs, System.Lang, Vcl.Themes, Vcl.Bar, Vcl.ToolButton, Vcl.ActionList, Vcl.DataControls, Data.MemoryDataSet, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.DiffViewer,
  Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, Vcl.TextEditor.KeyCommands,
  Vcl.TextEditor.SQL, Vcl.TextEditor.SQL.Editor, Vcl.InputDialog, Vcl.Bar.Popup,
  Vcl.PopupControl, Vcl.ButtonEdit, Insight.Syntax, Insight.Inspections, Insight.Docs, Insight.XmlDoc, LumiPe, LumiAbi, LumiTarget, LumiWsl, IdeProject, Vcl.Mermaid, Insight.Diagram,
  Vcl.Image, Vcl.Image.Types, Vcl.Memo, Vcl.StatusBar, Vcl.Grid, Vcl.Splitter, Vcl.ValEdit, Vcl.ComboBox,
  Vcl.Panel, Vcl.ListView, Vcl.RadioGroup, Vcl.TabControl, Vcl.CheckControls, System.RipGrep,
  IdeToolPalette, IdeDesignArea, IdeStrings, IdeDebugger, IdeMenus, IdeDelphiSettings, IdeTypes, IdeOptions, IdeRun,
  Vcl.Events, IdePackageEditor, LumiPackageText, IdeApiDefs, IdeFormSearch, IdeStructSearch, IdeSpell, IdeHeapSnapshots, IdeFormDesigner, System.Log, System.Log.Relay, System.ExceptionReport, System.Process,
  System.Inspector.Attributes, Vcl.Inspector.Rtti, IdeElevation, IdeHelp, LumiProjectFile, System.FileAssoc, IdeSettings, IdeToolPaths, Vcl.Color, IdeThemes, IdeThemeEditor, IdeThemeStrings, IdeStatusLine, IdeRepository, IdeNewDialog, IdePhrases, Insight.Terms, IdeTermFix, Insight.TermFix, IdeNewProject, System.Diagnostics, Insight.Tests, IdeTests, IdeStandardActions;
{$ENDREGION}

type
  { the self-check reaches protected parts (a class of this program's: the access a unit's own has) }
  TSplitterAccess = class(TDockSplitter);
  TInspectorAccess = class(TObjectInspector);
  TListBoxAccess = class(TListBox);
  TCodeEditorAccess = class(TCodeEditor);
  { components with no icon of their own: one from nothing registered, one from TButton }
  TUnpictured = class(TComponent);
  TPictured = class(Vcl.Buttons.TButton);
  { closes a modal dialog from its own loop (a timer runs there): found by its window's title (a design package's
    form made with CreateNew is not in Screen.Forms) - after five seconds its thread's active window, rather than
    the test hanging }
  TDialogCloser = class(TComponent)
  public
    Title, Caption, Picture: string;
    Ticks: Integer;
    { this program's own modal dialog, whatever its title (a title is looked for on the whole desktop) }
    OwnDialog: Boolean;
    Inspect: TProc<Vcl.Base.Forms.TForm>;
    procedure Tick(ASender: TObject);
  end;

{ a window of this thread that takes input while a modal dialog keeps the others from it }
function KeepDialogWindow(AWindow: HWND; AFound: LPARAM): BOOL; stdcall;
begin
  Result := True;
  if not IsWindowVisible(AWindow) or not IsWindowEnabled(AWindow) or not (Vcl.WinControls.FindControl(AWindow) is Vcl.Base.Forms.TForm) then
    Exit;
  PHandle(AFound)^ := AWindow;
  Result := False;
end;

function ModalDialogWindow: HWND;
begin
  Result := 0;
  if not IsWindowEnabled(Vcl.Base.Forms.Application.MainForm.Handle) then
    EnumThreadWindows(GetCurrentThreadId, @KeepDialogWindow, LPARAM(@Result));
end;

procedure TDialogCloser.Tick(ASender: TObject);
begin
  Inc(Ticks);
  var Window := if OwnDialog then ModalDialogWindow else FindWindow(nil, PChar(Title));
  if (Window = 0) and not OwnDialog and (Ticks > 50) then
    Window := GetActiveWindow;
  if Window = 0 then
    Exit;
  Vcl.Timers.TTimer(ASender).Enabled := False;
  var Shown := Vcl.WinControls.FindControl(Window);
  try
    if Shown is Vcl.Base.Forms.TForm then
    begin
      Caption := Title;
      Vcl.Base.Forms.TForm(Shown).SaveScreenshot(Picture);
      if Assigned(Inspect) then
        Inspect(Vcl.Base.Forms.TForm(Shown));
    end;
  finally
    PostMessage(Window, WM_CLOSE, 0, 0);
  end;
end;

type

  { a component's published properties with the inspector's attributes - and one without, given by registration }
  TInspectorAttributeProbe = class(TComponent)
  private
    FHeightMm: Integer;
    FWidthMm: Integer;
  published
    [InspectorCategory('동작')]
    [InspectorCaption('높이(mm)')]
    property HeightMm: Integer read FHeightMm write FHeightMm;
    property WidthMm: Integer read FWidthMm write FWidthMm;
  end;

var
  Shell: TIdeShell;
  Failures: Integer = 0;
  Checks: Integer = 0;
  RunStartedAt, LastCheckAt: UInt64;

{ a check's line at the report's end, with the time since the one before it: what makes the run slow is read there }
procedure Check(const AStep: string; AOk: Boolean; const ADetail: string);
begin
  var Now_ := GetTickCount64;
  TFile.AppendAllText(ParamStr(1) + '.txt', (if AOk then 'ok   ' else 'FAIL ') + AStep + ': ' + ADetail +
    Format(' [%d ms]', [Now_ - LastCheckAt]) + sLineBreak, TEncoding.UTF8);
  LastCheckAt := Now_;
  Inc(Checks);
  if not AOk then
    Inc(Failures);
end;

{ the report's last line: a run that broke off has none }
procedure ReportEnd(const AScope: string);
begin
  TFile.AppendAllText(ParamStr(1) + '.txt', Format('done %s: %d checks, %d failed, %d s', [AScope, Checks, Failures,
    (GetTickCount64 - RunStartedAt) div 1000]) + sLineBreak, TEncoding.UTF8);
end;

{ Shapes.pas, the unit the editor's checks work on }
function ShapesText: string;
begin
  Result := 'unit Shapes;' + #10#10 + 'interface' + #10#10 + 'uses' + #10 + '  SysUtils, Classes;' + #10#10 +
    'type' + #10 + '  TShape = class' + #10 + '    procedure Draw;' + #10 + '  end;' + #10#10 + 'function Area: Integer;' + #10#10 +
    'implementation' + #10#10 + 'procedure TShape.Draw;' + #10 + 'begin' + #10 + 'end;' + #10#10 + 'function Area: Integer;' + #10 +
    'begin' + #10 + '  Result := 1;' + #10 + 'end;' + #10#10 + 'end.' + #10;
end;

{ AEditor colors the character AChar (1-based) of the line ALine (0-based) as a block comment }
function IsCommentAt(AEditor: TCodeEditor; ALine, AChar: Integer): Boolean;
begin
  Result := False;
  var Highlighter := AEditor.Highlighter;
  Highlighter.ResetRange;
  for var I := 0 to ALine do
  begin
    Highlighter.SetLine(AEditor.Lines[I]);
    while not Highlighter.EndOfLine do
    begin
      if (I = ALine) and (Highlighter.TokenPosition < AChar) then
        Result := Highlighter.TokenType = ttBlockComment;
      Highlighter.Next;
    end;
  end;
end;

{ the messages waiting, and a paint: some places are only known once a control is painted (a bar's buttons, a table's
  cells, the boxes of a diagram), and a window nobody sees - the run on a desktop of its own - paints seldom }
procedure Pump;
begin
  Application.ProcessMessages;
  if Assigned(Shell) and Shell.HandleAllocated then
    RedrawWindow(Shell.Handle, nil, 0, RDW_INVALIDATE or RDW_UPDATENOW);
  for var Round := 1 to 2 do
    Application.ProcessMessages;
end;

procedure TypeKeys(const AText: string);
begin
  for var Ch in AText do
  begin
    { the key the letter is on (a letter's own number is another key's: "." is Delete, "'" the right arrow); one on no
      key comes as Windows sends such a letter }
    var Key := VkKeyScan(Ch);
    SendMessage(Shell.Handle, WM_KEYDOWN, if Key = -1 then VK_PACKET else Lo(Key), 1);
    SendMessage(Shell.Handle, WM_CHAR, WPARAM(Ord(Ch)), 1);
  end;
end;

{ Ctrl over the code: a name is underlined (a link), a reserved word, a comment and the text without Ctrl are not }
procedure TestCtrlClickLinks(AEditor: TCodeEditor);
begin
  var TextBefore := AEditor.Text;
  AEditor.Text := 'unit Probe;' + sLineBreak + '// Total of the note' + sLineBreak + 'var Total: Integer;';
  AEditor.TextPosition := GetPosition(1, 0);
  Pump;

  var LinkAt: TFunc<Integer, Integer, TShiftState, Boolean> := function(AChar, ALine: Integer; AShift: TShiftState): Boolean
    begin
      var At := AEditor.ViewPositionToPixels(AEditor.TextToViewPosition(GetPosition(AChar, ALine)));
      AEditor.UpdateCtrlLink(AShift, At.X + 3, At.Y + 3);
      Result := AEditor.HasLinkWord;
    end;
  var HandAt: TFunc<Integer, Integer, Boolean> := function(AChar, ALine: Integer): Boolean
    begin
      var At := AEditor.ViewPositionToPixels(AEditor.TextToViewPosition(GetPosition(AChar, ALine)));
      Result := AEditor.MouseCursorHandleAt(Point(At.X + 3, At.Y + 3)) = LoadCursorW(0, IDC_HAND);
    end;

  var OnName := LinkAt(6, 2, [ssCtrl]);
  var HandOnName := HandAt(6, 2);
  var NameWord := AEditor.WordAtTextPosition(GetPosition(6, 2));
  var OnReserved := LinkAt(2, 2, [ssCtrl]);
  var OnComment := LinkAt(5, 1, [ssCtrl]);
  var WithoutCtrl := LinkAt(6, 2, []);
  var WithShift := LinkAt(6, 2, [ssCtrl, ssShift]);
  var HandWithout := HandAt(6, 2);
  AEditor.ClearLinkWord;

  AEditor.Text := TextBefore;
  AEditor.Modified := False;
  Check('editor: Ctrl over a name links it', AEditor.CtrlClickLinks and OnName and (NameWord = 'Total') and not OnReserved and
    not OnComment and not WithoutCtrl and not WithShift, Format('enabled %s, name %s (%s), reserved %s, comment %s, ' +
    'no Ctrl %s, Ctrl+Shift %s', [BoolToStr(AEditor.CtrlClickLinks, True), BoolToStr(OnName, True), NameWord,
    BoolToStr(OnReserved, True), BoolToStr(OnComment, True), BoolToStr(WithoutCtrl, True), BoolToStr(WithShift, True)]));
  { the window asks the control for the pointer (CursorHandleAt): the hand over the link, not without it }
  Check('editor: the hand over a linked name', HandOnName and not HandWithout, Format('linked %s, unlinked %s',
    [BoolToStr(HandOnName, True), BoolToStr(HandWithout, True)]));
end;

{ the tip over a name: the comment of its declaration - an XML doc, // lines over it, a comment after it on its line,
  a brace comment over the method's body when the declaration has none; a field, a method, a routine, a global and a
  local variable }
procedure TestCommentTips(AEditor: TCodeEditor);
begin
  var TextBefore := AEditor.Text;
  AEditor.Text := string.Join(sLineBreak, ['unit Shapes;', 'interface', 'type', '  TCircle = class',
    '    /// <summary>The circle''s size.</summary>', '    FRadius: Integer;', '    // Draws it.', '    procedure Draw;',
    '    procedure Fill; // fills it', '    procedure Clear;', '  end;', '/// <summary>Makes a circle.</summary>',
    'function MakeCircle: TCircle;', 'var', '  // the one shown', '  Main: TCircle;', 'implementation', '{ Clears it. }',
    'procedure TCircle.Clear;', 'begin', 'end;', '/// <param name="AStep">the step</param>', 'procedure Use(AStep: Integer);',
    'var', '  // how many', '  Count: Integer;', 'begin', '  Main.Draw;', '  Main.Fill;', '  Main.Clear;',
    '  Main.FRadius := AStep;', '  MakeCircle;', '  Count := 1;', '  // the next one', '  var Next := Count + 1;',
    '  Count := Next;', 'end;', 'function MakeCircle: TCircle;', 'begin', '  Result := nil;', 'end;', 'end.']);
  Pump;

  var Probes: TArray<string> := ['Draw|8|27|Draws it.', 'Fill|8|28|fills it', 'Clear|8|29|Clears it.',
    'FRadius|8|30|The circle''s size.', 'AStep|20|30|AStep: Integer' + sLineBreak + 'the step', 'MakeCircle|4|31|Makes a circle.',
    'Count|4|32|var Count: Integer' + sLineBreak + 'how many', 'Next|12|35|var Next' + sLineBreak + 'the next one',
    'Main|3|27|the one shown'];
  var Missing := '';
  for var Probe in Probes do
  begin
    var Parts := Probe.Split(['|']);
    var Tip := Shell.CodeInsight.DeclarationTip(AEditor, GetPosition(StrToInt(Parts[1]), StrToInt(Parts[2])));
    if not Tip.Contains(Parts[3]) then
    begin
      Missing := Missing + Format('%s: [%s] ', [Parts[0], Tip.Replace(sLineBreak, ' | ')]);
    end;
  end;

  { the hover's tip (the hint window's markup): the head coloured as code, the XML doc in its parts with its code
    coloured; the plain tip (the API's) the doc's text }
  AEditor.Text := string.Join(sLineBreak, ['unit Shapes;', 'interface',
    '/// <summary>Makes a <c>TCircle</c> of <see cref="ASize"/>.</summary>', '/// <param name="ASize">its size</param>',
    '/// <returns>the new one</returns>', 'function MakeCircle(ASize: Integer): TObject;', 'implementation',
    'function MakeCircle(ASize: Integer): TObject;', 'begin', '  Result := MakeCircle(1);', 'end;', 'end.']);
  Pump;
  var Html := Shell.CodeInsight.DeclarationTipHtml(AEditor, GetPosition(14, 9));
  var Plain := Shell.CodeInsight.DeclarationTip(AEditor, GetPosition(14, 9));
  var Keyword := '<b><span style="color:' ;
  var HtmlOk := Html.StartsWith('<html><code>' + Keyword) and Html.Contains('>function</span></b>') and
    Html.Contains('>MakeCircle</span>') and Html.Contains('Makes a <code>') and Html.Contains('>TCircle</span>') and
    Html.Contains('<b>' + SRes(@SXmlDocParameters) + '</b>') and Html.Contains('>ASize</span></code> - its size') and
    Html.Contains('<b>' + SRes(@SXmlDocReturns) + '</b> the new one') and Html.Contains('Shapes.pas (6)');

  AEditor.Text := TextBefore;
  AEditor.Modified := False;
  Check('tips: the comment of the declaration', Missing = '', Missing);
  Check('tips: the hover draws the XML doc with its code coloured', HtmlOk and Plain.Contains('Makes a TCircle of ASize.'),
    Html + ' / ' + Plain.Replace(sLineBreak, ' | '));
end;

{ lines put in through TextBetween (as the XML doc comment is: an undo block around the change) and painted: the rows
  the paint goes through are the new line count, not the one before (the last lines were not drawn until a click) }
procedure TestInsertedRowsPainted(AEditor: TCodeEditor);
begin
  var TextBefore := AEditor.Text;
  var Lines: TArray<string> := nil;
  for var Index := 1 to 12 do
    Lines := Lines + [Format('  Line%d := %d;', [Index, Index])];
  AEditor.Text := string.Join(sLineBreak, Lines);
  Pump;

  AEditor.TextBetween[GetPosition(1, 3), GetPosition(1, 3)] := '/// a' + sLineBreak + '/// b' + sLineBreak + '/// c' + sLineBreak;
  AEditor.Invalidate;
  Pump;
  var Painted := Format('lines %d, rows %d', [AEditor.Lines.Count, AEditor.LineNumbersCount]);
  var Same := AEditor.LineNumbersCount = AEditor.Lines.Count;

  AEditor.Text := TextBefore;
  AEditor.Modified := False;
  Check('editor: lines put in are painted rows', Same, Painted);
end;

{ keys in a /// comment through the editor's OnKeyDown: Tab / Shift+Tab from field to field (around), Enter goes on
  with the line's "///   "; the editor's menu has the command }
procedure TestXmlDocKeys(AEditor: TCodeEditor);

  function Key(AKey: Word; AShift: TShiftState): string;
  begin
    var Pressed := AKey;
    AEditor.OnKeyDown(AEditor, Pressed, AShift);
    Result := Format('%d:%d%s', [AEditor.TextPosition.Char, AEditor.TextPosition.Line, if Pressed = 0 then '' else '!']);
  end;

begin
  var TextBefore := AEditor.Text;
  AEditor.Text := string.Join(sLineBreak, ['unit U;', 'interface', '/// <summary>', '///   ', '/// </summary>',
    '/// <param name="A"></param>', '/// <returns></returns>', 'function F(A: Integer): Integer;', 'implementation', 'end.']);
  AEditor.TextPosition := GetPosition(7, 3);
  var Moves := Key(vkTab, []) + ' ' + Key(vkTab, []) + ' ' + Key(vkTab, []) + ' ' + Key(vkTab, [ssShift]);
  var OutsideTab := '';
  AEditor.TextPosition := GetPosition(1, 7);
  OutsideTab := Key(vkTab, []);
  AEditor.TextPosition := GetPosition(7, 3);
  var Entered := Key(vkReturn, []) + (if AEditor.SelectionAvailable then ' selected' else '');
  var NewLine := AEditor.Lines[4];
  var InMenu := (',' + string.Join(',', Shell.EditorMenuLayout) + ',').Contains(',edit.xmlDoc,');

  AEditor.Text := TextBefore;
  AEditor.Modified := False;
  Check('xml doc: Tab, Shift+Tab and Enter in the comment, the editor''s menu',
    (Moves = '21:5 14:6 7:3 14:6') and (OutsideTab.EndsWith('!')) and (Entered = '7:4') and (NewLine = '///   ') and InMenu,
    Format('%s / outside %s / enter %s "%s" / menu %s', [Moves, OutsideTab, Entered, NewLine, BoolToStr(InMenu, True)]));
end;

{ Edit > XML Documentation Comment: the frame written over the declaration, the caret in its summary and the editor
  keeps the focus (a click on the menu bar or a tool bar before does not take it) }
procedure TestXmlDocCommand(AEditor: TCodeEditor);
begin
  var TextBefore := AEditor.Text;
  AEditor.Text := string.Join(sLineBreak, ['unit Shapes;', 'interface', 'type', '  TCircle = class',
    '    procedure Draw(ACount: Integer);', '  end;', 'implementation', 'procedure TCircle.Draw(ACount: Integer);', 'begin',
    'end;', '', 'initialization', '  RegisterTest(TCircle);', 'end.']);
  AEditor.TextPosition := GetPosition(8, 4);
  AEditor.SetFocus;
  Pump;

  { picked from the menu: the press on the menu bar and on the tool bar (their empty right ends here: nothing opens
    and nothing runs) leaves the focus in the editor }
  for var Bar in [TControl(Shell.Menu), TControl(Shell.Tools)] do
  begin
    var Scale := Bar.WindowControl.Scale;
    var PressPoint := Bar.PixelsToScreen(Point(Round((Bar.Width - 4) * Scale), Round(Bar.Height * Scale / 2)));
    Winapi.Windows.ScreenToClient(Shell.Handle, PressPoint);
    var PressAt := LPARAM(Word(PressPoint.X) or (Cardinal(Word(PressPoint.Y)) shl 16));
    SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, PressAt);
    SendMessage(Shell.Handle, WM_LBUTTONUP, 0, PressAt);
  end;

  var FocusedAfterBars := AEditor.Focused;
  ExecuteCommand('edit.xmlDoc');
  { the view follows the caret on a timer: the focus after it too }
  var Started := GetTickCount64;
  while GetTickCount64 - Started < 1500 do
  begin
    Pump;
    Sleep(10);
  end;

  { the keys go to the editor's window (Windows' focus there too, not in a window the view made) }
  var KeysWindow := Winapi.Windows.GetFocus;
  var EditorWindow := AEditor.WindowControl.Handle;
  var Focused := FocusedAfterBars and AEditor.Focused and (KeysWindow = EditorWindow);
  var FocusedNow := Vcl.Base.Controls.TWinControl(Shell).FocusedControl;
  var FocusName := if Assigned(FocusedNow) then FocusedNow.ClassName + ' ' + FocusedNow.Name else 'none';
  var Caret := AEditor.TextPosition;
  var CaretLine := AEditor.Lines[Caret.Line];

  { the lines under the comment still shown (user 2026-12-09: after the comment the unit's last lines were not drawn
    until clicked): each line a row of its own, the last one's row within the rows }
  var LastLine := AEditor.Lines.Count - 1;
  var LastRow := AEditor.TextToViewPosition(GetPosition(1, LastLine)).Row;
  var RowsAfter := Format('lines %d, rows %d, last line''s row %d, visible %d', [AEditor.Lines.Count,
    AEditor.LineNumbersCount, LastRow, AEditor.VisibleLineCount]);

  AEditor.Text := TextBefore;
  AEditor.Modified := False;
  Check('xml doc: the lines under it are rows', (AEditor.Lines.Count > 0) and (LastRow = LastLine + 1) and
    (RowsAfter.Contains(Format('rows %d,', [LastLine + 1]))), RowsAfter);
  Check('xml doc: the caret in the summary, the editor focused', Focused and (Caret.Line = 5) and
    (Trim(CaretLine) = '///') and (Caret.Char = Length(CaretLine) + 1), Format('focused %s (after the bars %s, %s, keys to %x, ' +
    'editor %x), caret %d:%d "%s"', [BoolToStr(Focused, True), BoolToStr(FocusedAfterBars, True), FocusName, KeysWindow, EditorWindow, Caret.Line, Caret.Char, CaretLine]));
end;

{ UI work from another thread through the form (Vcl.UiThread): RunOnUi reaches it, RunOnUiAndWait brings a value
  back, and once the form is freed nothing reaches it - a queued call is dropped, its background work cancelled
  and waited for, the wait answered with the default }
procedure TestUiThreadCalls;
begin
  var ThreadForm := Vcl.Base.Forms.TForm.Create(nil);
  ThreadForm.Caption := 'before';
  var ThreadAsked := '';
  var ThreadDone := False;
  TThread.CreateAnonymousThread(procedure
    begin
      ThreadForm.RunOnUi(procedure
        begin
          ThreadForm.Caption := 'set from a thread';
        end);
      ThreadAsked := ThreadForm.RunOnUiAndWait<string>(function: string
        begin
          Result := ThreadForm.Caption;
        end, 'none');
      ThreadDone := True;
    end).Start;
  var ThreadStarted := GetTickCount64;
  while not ThreadDone and (GetTickCount64 - ThreadStarted < 5000) do
  begin
    Pump;
    Sleep(5);
  end;
  Check('forms: UI work from a thread reaches the form', ThreadDone and (ThreadForm.Caption = 'set from a thread') and
    (ThreadAsked = 'set from a thread'), Format('done %s, caption "%s", asked "%s"', [BoolToStr(ThreadDone, True),
    ThreadForm.Caption, ThreadAsked]));

  var QueuedRan := False;
  var WorkQueued := False;
  var WorkCancelled := False;
  var WorkAnswer := '';
  var WorkDoneCalled := False;
  ThreadForm.RunInBackground(procedure(ACancel: ICancellationToken)
    begin
      ThreadForm.RunOnUi(procedure
        begin
          QueuedRan := True;
        end);
      WorkQueued := True;
      var WaitStarted := GetTickCount64;
      while not ACancel.IsCancelled and (GetTickCount64 - WaitStarted < 5000) do
        Sleep(5);
      WorkCancelled := ACancel.IsCancelled;
      WorkAnswer := ThreadForm.RunOnUiAndWait<string>(function: string
        begin
          Result := 'asked a freed form';
        end, 'default');
    end,
    procedure
    begin
      WorkDoneCalled := True;
    end);
  var QueueStarted := GetTickCount64;
  while not WorkQueued and (GetTickCount64 - QueueStarted < 5000) do
    Sleep(5);
  ThreadForm.Free;
  Pump;
  Check('forms: a freed form gets no UI work and stops its own', WorkQueued and not QueuedRan and WorkCancelled and
    (WorkAnswer = 'default') and not WorkDoneCalled, Format('queued %s, ran %s, cancelled %s, answer "%s", done %s',
    [BoolToStr(WorkQueued, True), BoolToStr(QueuedRan, True), BoolToStr(WorkCancelled, True), WorkAnswer,
    BoolToStr(WorkDoneCalled, True)]));
end;

{ completion in a /// comment: after "<" the tags, the one taken finished with its closing tag; after name=" the
  parameters of the declaration under it, the one taken closed with its quote }
procedure TestXmlDocCompletion(AEditor: TCodeEditor);

  { AText typed at the end of line ALine (from 0), the caret after it }
  procedure TypeAt(ALine: Integer; const AText: string);
  begin
    var At := GetPosition(Length(AEditor.Lines[ALine]) + 1, ALine);
    AEditor.SetTextPositionAndSelection(At, At, At);
    AEditor.SelectedText := AText;
    At.Char := At.Char + Length(AText);
    AEditor.SetTextPositionAndSelection(At, At, At);
  end;

begin
  var TextBefore := AEditor.Text;
  AEditor.Text := string.Join(sLineBreak, ['unit U;', 'interface', '/// <summary>', '///   Sum of ', '/// </summary>',
    '/// <param name="', 'function F(ALeft, ARight: Integer): Integer;', 'implementation', 'end.']);

  var Found: Boolean;
  AEditor.TextPosition := GetPosition(Length(AEditor.Lines[5]) + 1, 5);
  var Names := string.Join(',', Shell.XmlDoc.DocCompletions(AEditor, Found));
  TypeAt(5, 'ARight');
  Shell.XmlDoc.DocCompletionTaken(AEditor, 'ARight');
  var NameLine := AEditor.Lines[5] + '|' + IntToStr(AEditor.TextPosition.Char);

  TypeAt(3, '<');
  var Tags := string.Join(',', Shell.XmlDoc.DocCompletions(AEditor, Found));
  TypeAt(3, 'paramref');
  Shell.XmlDoc.DocCompletionTaken(AEditor, 'paramref');
  var RefLine := AEditor.Lines[3] + '|' + IntToStr(AEditor.TextPosition.Char);

  AEditor.TextPosition := GetPosition(2, 1);
  var Outside := Length(Shell.XmlDoc.DocCompletions(AEditor, Found)) = 0;
  Outside := Outside and not Found;

  AEditor.Text := TextBefore;
  AEditor.Modified := False;
  Check('xml doc: completion of tags and parameters in the comment', (Names = 'ALeft,ARight') and
    (NameLine = '/// <param name="ARight"|25') and Tags.StartsWith('summary,param,') and
    (RefLine = '///   Sum of <paramref name=""/>|30') and Outside,
    Format('%s / %s / %s / %s / outside %s', [Names, NameLine, Tags, RefLine, BoolToStr(Outside, True)]));
end;

{ one popup at a time: a menu opened while another is up (a right click elsewhere - the menu loop passes the click
  on) closes the first; both stayed up, one over the other (the project manager, 2026-12-10) }
var
  StringsDialogTyped: string;
  StringsDialogUsesDefaultIme: Boolean;
  StringsDialogTimer: UINT_PTR;

procedure StringsDialogTick(AWindow: HWND; AMessage: UINT; AId: UINT_PTR; ATime: DWORD); stdcall;
begin
  KillTimer(0, StringsDialogTimer);
  var Dialog: TInspectorStringsDialog := nil;
  for var I := 0 to Vcl.WinForms.Screen.WinFormCount - 1 do
    if Vcl.WinForms.Screen.WinForms[I] is TInspectorStringsDialog then
      Dialog := TInspectorStringsDialog(Vcl.WinForms.Screen.WinForms[I]);
  if Dialog = nil then
    StringsDialogTyped := 'no dialog'
  else
  begin
    StringsDialogUsesDefaultIme := Dialog.Memo.ImeMode = imDontCare;
    for var Ch in 'ab' do
    begin
      SendMessage(Dialog.Handle, WM_KEYDOWN, Ord(UpCase(Ch)), 1);
      SendMessage(Dialog.Handle, WM_CHAR, WPARAM(Ord(Ch)), 1);
    end;
    StringsDialogTyped := Dialog.Memo.Lines.Text;
    Dialog.ModalResult := mrCancel;
  end;
end;

var
  TabOrderShotTimer: UINT_PTR;
  TabOrderShotTries: Integer;
  TabOrderShotSeen: string;

{ LUMI_SHOT=taborder: the tab order dialog as it stands (its own window), then closed; not found in five tries: the test stops }
procedure TabOrderShotTick(AWindow: HWND; AMessage: UINT; AId: UINT_PTR; ATime: DWORD); stdcall;
begin
  KillTimer(0, TabOrderShotTimer);
  var Found := Shell.FormDesigner.TabOrderWindow;
  if Found = nil then
  begin
    Inc(TabOrderShotTries);
    if TabOrderShotTries >= 5 then
      ExitProcess(3);
    TabOrderShotTimer := SetTimer(0, 0, 500, @TabOrderShotTick);
    Exit;
  end;
  Found.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'taborder.bmp');
  Found.ModalResult := mrCancel;
end;

{ a routine's flowchart and the flow of its data: the statements, the Mermaid words, the definitions reaching reads }
procedure TestFlowchart;
begin
  var Lines: TArray<string> := [
    'procedure TDemo.Run(Count: Integer);',
    'var',
    '  Total, I: Integer;',
    'begin',
    '  Total := 0;',
    '  for I := 1 to Count do',
    '  begin',
    '    if I mod 2 = 0 then',
    '      Total := Total + I',
    '    else',
    '      Continue;',
    '  end;',
    '  while Total > 100 do',
    '    Total := Total - 10;',
    '  try',
    '    Save(Total);',
    '  except',
    '    on E: Exception do',
    '      Log(E.Message);',
    '  end;',
    '  Inc(Total);',
    'end;'];
  var Chart := ParseFlow(Lines, 1, Length(Lines), 'TDemo.Run');
  try
    var Source := FlowSource(Chart, 'Total');
    var Summed: TFlowNode := nil;
    var Saved: TFlowNode := nil;
    var Counted: TFlowNode := nil;
    var Increased: TFlowNode := nil;
    for var Node in Chart.Nodes do
      if Node.Text = 'Total := Total + I' then
        Summed := Node
      else if Node.Text = 'Save(Total)' then
        Saved := Node
      else if Node.Text.StartsWith('for ') then
        Counted := Node
      else if Node.Text = 'Inc(Total)' then
        Increased := Node;
    var SummedDefs := -1;
    var SavedDefs := -1;
    var CountDefs := -1;
    var IncWrites := False;
    if Assigned(Summed) then
      for var Reach in Summed.Reaching do
        if SameText(Reach.Name, 'Total') then
          SummedDefs := Length(Reach.Defs);
    if Assigned(Saved) then
      for var Reach in Saved.Reaching do
        if SameText(Reach.Name, 'Total') then
          SavedDefs := Length(Reach.Defs);
    if Assigned(Counted) then
      for var Reach in Counted.Reaching do
        if SameText(Reach.Name, 'Count') and (Length(Reach.Defs) = 1) and (Reach.Defs[0] = FlowEntry) then
          CountDefs := 1;
    IncWrites := Assigned(Increased) and Increased.WritesName('Total') and Increased.ReadsName('Total');
    Check('flowchart', (Chart.Failed = '') and Source.StartsWith('flowchart TD') and Source.Contains('-->|yes|') and
      Source.Contains('Total := 0') and (SummedDefs = 2) and (SavedDefs >= 2) and (CountDefs = 1) and IncWrites and
      Source.Contains('-. Total .->'),
      Format('failed "%s", summed %d, saved %d, count %d, inc %s | %s',
        [Chart.Failed, SummedDefs, SavedDefs, CountDefs, BoolToStr(IncWrites, True), Source.Replace(sLineBreak, ' | ')]));
  finally
    Chart.Free;
  end;
end;

{ the strings dialog (a property's "..."): a modal form with a window of its own takes the keys typed into its
  text from its start (the form was not Visible, so no control took the focus) }
procedure TestStringsDialog;
begin
  var Lines := TStringList.Create;
  try
    Lines.Text := 'x';
    StringsDialogTimer := SetTimer(0, 0, 700, @StringsDialogTick);
    Vcl.Base.Forms.Application.Unattended := False;
    try
      TInspectorStringsDialog.Execute(Lines);
    finally
      Vcl.Base.Forms.Application.Unattended := True;
    end;
    Check('strings dialog takes keys', StringsDialogTyped.Contains('ab'), 'text=' + StringsDialogTyped);
    Check('strings dialog memo uses the Windows IME mode by default', StringsDialogUsesDefaultIme, '');
  finally
    Lines.Free;
  end;
end;

procedure TestOnePopup;
begin
  var PopupsTogether := -1;
  var PopupsBefore := -1;
  Vcl.Base.Forms.Queue(procedure
    begin
      PopupsBefore := ActivePopupCount;
      Vcl.Base.Forms.Queue(procedure
        begin
          PopupsTogether := ActivePopupCount;
          CloseAllBarPopups;
        end);
      var InnerHandled := False;
      Shell.PanelContextPopup(Shell.PanelById('terminal'), Point(-1, -1), InnerHandled);
    end);
  var OuterHandled := False;
  Shell.PanelContextPopup(Shell.PanelById('errors'), Point(-1, -1), OuterHandled);
  Pump;
  Check('menus: one popup at a time', (PopupsTogether = 1) and not HasActivePopup,
    Format('open before %d, together %d', [PopupsBefore, PopupsTogether]));
end;

{ the Model tab of a file's own tabs, and View > Flowchart on the routine at the caret }
procedure TestModelTab(AEditor: TCodeEditor);
begin
  var Allow := True;
  Shell.ViewTabChange(nil, Shell.ModelTabIndex, Allow);
  var Showing := Allow and Shell.ModelViewer.PageShowing(Shell.Tabs.ActivePage);
  var Bar := Shell.ModelViewer.OverlayOf(Shell.Tabs.ActivePage);
  var ToolsShown := Shell.CodeToolsMode = 1;
  if GetEnvironmentVariable('LUMI_SHOT') = '1' then
  begin
    Pump;
    Shell.SaveScreenshot(ParamStr(1));
  end;
  Shell.ViewTabChange(nil, Shell.CodeTabIndex, Allow);
  var Hidden := not Shell.ModelViewer.PageShowing(Shell.Tabs.ActivePage);
  Check('model tab', Showing and Hidden and Assigned(Bar) and ToolsShown and (Shell.CodeToolsMode = 0), Format('showing %s, hidden %s',
    [BoolToStr(Showing, True), BoolToStr(Hidden, True)]));
  ReplaceEditorText(AEditor, 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'procedure Run(Count: Integer);' +
    sLineBreak + 'implementation' + sLineBreak + 'procedure Run(Count: Integer);' + sLineBreak + 'var I: Integer;' + sLineBreak +
    'begin' + sLineBreak + '  Count := Count + 1;' + sLineBreak + '  for I := 1 to Count do' + sLineBreak + '    if I > 2 then' + sLineBreak + '      Inc(Count)' + sLineBreak + '    else' + sLineBreak + '      Dec(Count);' + sLineBreak + '  while Count > 10 do' + sLineBreak + '    Dec(Count);' + sLineBreak + '  try' + sLineBreak + '    Save(Count);' + sLineBreak + '  except' + sLineBreak + '    Exit;' + sLineBreak + '  end;' + sLineBreak + '  if Count > 5 then' + sLineBreak + '    Inc(Count);' + sLineBreak + 'end;' + sLineBreak + 'end.');
  AEditor.TextPosition := GetPosition(3, 8);
  ExecuteCommand('view.flowchart');
  var Viewer := Shell.ModelViewer;
  var FlowPage := Shell.Tabs.ActivePage;
  var SideView := Viewer.SideViewOf(FlowPage);
  Pump;
  if GetEnvironmentVariable('LUMI_SHOT') = 'flow' then
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'flow.bmp');
  if GetEnvironmentVariable('LUMI_SHOT') = 'flow' then
  begin
    for var Wait := 1 to 10 do
    begin
      Sleep(100);
      Pump;
    end;
    AEditor.TextPosition := GetPosition(3, 21);
    Pump;
    Viewer.CaretMoved(AEditor);
    Check('flowchart follow by call', SideView.CurrentLine = 22, IntToStr(SideView.CurrentLine));
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'flow2.bmp');
    AEditor.TextPosition := GetPosition(3, 8);
    Pump;
    Viewer.CaretMoved(AEditor);
  end;
  var Drawn := Viewer.FlowShowing(FlowPage) and Assigned(SideView) and Assigned(SideView.Chart) and
    (SideView.Chart.Nodes.Count >= 2) and (Shell.CodeToolsMode = 4) and (SideView.CurrentLine = 9);
  Check('flowchart view', Drawn, if Assigned(SideView) and Assigned(SideView.Chart) then
    Format('%d nodes, line %d, bar %d', [SideView.Chart.Nodes.Count, SideView.CurrentLine, Shell.CodeToolsMode]) else 'no chart');
  { the caret moved by the keyboard (the path a user takes): the pane follows to the statement it is on }
  for var Wait := 1 to 8 do
  begin
    Sleep(100);
    Pump;
  end;
  AEditor.SetFocus;
  SendMessage(Shell.Handle, WM_KEYDOWN, VK_DOWN, 1);
  SendMessage(Shell.Handle, WM_KEYUP, VK_DOWN, 1);
  SendMessage(Shell.Handle, WM_KEYDOWN, VK_DOWN, 1);
  SendMessage(Shell.Handle, WM_KEYUP, VK_DOWN, 1);
  Pump;
  Check('flowchart follows keys', (AEditor.TextPosition.Line + 1 = 11) and (SideView.CurrentLine = 11),
    Format('caret %d, marked %d', [AEditor.TextPosition.Line + 1, SideView.CurrentLine]));
  { a click on a box: the editor at the statement (the line of "Count := Count + 1"); the caret then follows the editor }
  AEditor.TextPosition := GetPosition(1, 2);
  Pump;
  var BoxPoint := SideView.PointOfLine(8);
  if BoxPoint.X >= 0 then
  begin
    { the view has no window: the IDE's window gets the click }
    var ClickPoint := SideView.ClientToScreen(BoxPoint);
    Winapi.Windows.ScreenToClient(Shell.Handle, ClickPoint);
    var ClickAt := LPARAM(Word(ClickPoint.X) or (Cardinal(Word(ClickPoint.Y)) shl 16));
    SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, ClickAt);
    SendMessage(Shell.Handle, WM_LBUTTONUP, 0, ClickAt);
  end;
  Check('flowchart click', (BoxPoint.X >= 0) and (Shell.Tabs.ActivePage = FlowPage) and Assigned(Shell.ActiveEditor) and
    (Shell.ActiveEditor.TextPosition.Line + 1 = 8) and (SideView.CurrentLine = 8), Format('%d,%d line %d, marked %d', [BoxPoint.X,
    BoxPoint.Y, if Assigned(Shell.ActiveEditor) then Shell.ActiveEditor.TextPosition.Line + 1 else -1, SideView.CurrentLine]));
  { the zoom slider: the thumb held and drawn up zooms in }
  var Thumb := SideView.ZoomThumb;
  var ZoomBefore := SideView.Zoom;
  var ThumbHeld := SideView.ClientToScreen(Thumb);
  Winapi.Windows.ScreenToClient(Shell.Handle, ThumbHeld);
  SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, LPARAM(Word(ThumbHeld.X) or (Cardinal(Word(ThumbHeld.Y)) shl 16)));
  SendMessage(Shell.Handle, WM_MOUSEMOVE, MK_LBUTTON, LPARAM(Word(ThumbHeld.X) or (Cardinal(Word(ThumbHeld.Y - 40)) shl 16)));
  SendMessage(Shell.Handle, WM_LBUTTONUP, 0, LPARAM(Word(ThumbHeld.X) or (Cardinal(Word(ThumbHeld.Y - 40)) shl 16)));
  Pump;
  Check('flowchart zoom slider', SideView.Zoom > ZoomBefore * 1.05, Format('%.2f -> %.2f', [ZoomBefore, SideView.Zoom]));
  { a narrow pane: the boxes are drawn all the same }
  var SidePanel := FlowPage.FindComponent('FlowSide');
  if SidePanel is TWinControl then
    TWinControl(SidePanel).Width := 150;
  Pump;
  if GetEnvironmentVariable('LUMI_SHOT') = 'narrow' then
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'narrow.bmp');
  Check('flowchart narrow', Assigned(SideView.Chart) and (SideView.Width <= 170), IntToStr(SideView.Width));
  ExecuteCommand('view.flowchart');
  Check('flowchart hidden', not Viewer.FlowShowing(FlowPage) and (Shell.CodeToolsMode = 0), IntToStr(Shell.CodeToolsMode));
  { a class box held and moved with the mouse stays where it is put (also when the model is made again) }
  ReplaceEditorText(AEditor, 'unit Zoo;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak + '  TAnimal = class' + sLineBreak +
    '  public' + sLineBreak + '    Legs: Integer;' + sLineBreak + '    procedure Speak;' + sLineBreak + '    property Name: string read FName;' + sLineBreak + '    property OnSpoke: TNotifyEvent read FOnSpoke;' + sLineBreak +
    '  end;' + sLineBreak + '  TDog = class(TAnimal)' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Viewer.Scope := msUnit;
  ExecuteCommand('view.modelView');
  Pump;
  var DogBefore := Viewer.View.BoxOrigin('TDog');
  var DogSpot := Viewer.View.BoxCenter('TDog');
  if DogSpot.X >= 0 then
  begin
    var Held := Viewer.View.ClientToScreen(DogSpot);
    Winapi.Windows.ScreenToClient(Shell.Handle, Held);
    var HeldAt := LPARAM(Word(Held.X) or (Cardinal(Word(Held.Y)) shl 16));
    var DraggedAt := LPARAM(Word(Held.X + 60) or (Cardinal(Word(Held.Y + 40)) shl 16));
    SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, HeldAt);
    SendMessage(Shell.Handle, WM_MOUSEMOVE, MK_LBUTTON, DraggedAt);
    SendMessage(Shell.Handle, WM_LBUTTONUP, 0, DraggedAt);
  end;
  Pump;
  var DogAfter := Viewer.View.BoxOrigin('TDog');
  Viewer.Refresh;
  Pump;
  var DogKept := Viewer.View.BoxOrigin('TDog');
  Check('model view: a box moved', (DogSpot.X >= 0) and (DogAfter.X > DogBefore.X) and (DogAfter.Y > DogBefore.Y) and
    (DogKept = DogAfter), Format('%d,%d -> %d,%d, kept %d,%d', [DogBefore.X, DogBefore.Y, DogAfter.X, DogAfter.Y, DogKept.X, DogKept.Y]));
  ExecuteCommand('view.modelView.resetLayout');
  Pump;
  var DogReset := Viewer.View.BoxOrigin('TDog');
  Check('model view: layout reset', DogReset = DogBefore, Format('%d,%d, was %d,%d', [DogReset.X, DogReset.Y, DogBefore.X, DogBefore.Y]));
  if GetEnvironmentVariable('LUMI_SHOT') = 'zoo' then
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'zoo.bmp');
  { closing the Model View tab goes back to the tab it was opened from }
  ExecuteCommand('file.close');
  Pump;
  Check('model view: closed, back', (Shell.Tabs.ActivePage = FlowPage) and (Viewer.Tab = nil), 'tab not the origin');
  Shell.Tabs.ActivePage := FlowPage;
  { the samples beside the repository; LUMI_SAMPLES names them for a checkout elsewhere (a worktree) }
  var SamplesFolder := GetEnvironmentVariable('LUMI_SAMPLES');
  if SamplesFolder = '' then
    SamplesFolder := ExtractFilePath(ParamStr(0)) + '..\..\samples';
  SamplesFolder := IncludeTrailingPathDelimiter(ExpandFileName(SamplesFolder));
  { LUMI_SHOT=classes: the sample project's classes, to look at }
  if GetEnvironmentVariable('LUMI_SHOT') = 'classes' then
  begin
    Shell.OpenFolder(SamplesFolder + 'ide\modelflow');
    Viewer.Scope := msProject;
    ExecuteCommand('view.modelView');
    Pump;
    Viewer.View.FitToWindow;
    Pump;
    { a size the members show at }
    Viewer.View.ZoomBy(0.9 / Viewer.View.Zoom);
    Pump;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'classes.bmp');
  end;
  { a group of two projects: the classes of both, and the units view with the projects and what they need }
  Shell.OpenFolder(SamplesFolder + 'ide\modelflow');
  Shell.ProjectArea.GroupProjects := [ExcludeTrailingPathDelimiter(SamplesFolder + 'ide\modelflow'),
    ExcludeTrailingPathDelimiter(SamplesFolder + 'desktop\notepad')];
  Viewer.Scope := msGroup;
  Viewer.Units := False;
  var GroupClasses := Viewer.BuildModel;
  Viewer.Units := True;
  var GroupUnits := Viewer.BuildModel;
  Viewer.Units := False;
  Shell.ProjectArea.GroupProjects := nil;
  Viewer.Scope := msProject;
  var OwnClasses := Viewer.BuildModel;
  Check('model view: group scope', (GroupClasses.IndexOf('TShape') >= 0) and (GroupClasses.IndexOf('TNotepadWindow') >= 0) and
    (OwnClasses.IndexOf('TNotepadWindow') < 0) and (GroupUnits.IndexOf('notepad') >= 0),
    Format('%d classes, %d own, %d units', [Length(GroupClasses.Nodes), Length(OwnClasses.Nodes), Length(GroupUnits.Nodes)]));

  { the order the places give: rows from the top, each from the left }
  { the tab order's list: a row pressed and dragged over the fourth goes in before it }
  var DragList := TListView.Create(Shell);
  DragList.Parent := Shell;
  DragList.SetBounds(0, 0, 200, 240);
  DragList.ViewStyle := lvsReport;
  DragList.HeaderSort := False;
  DragList.Columns.Add('Name', 150);
  for var Letter in TArray<string>.Create('A', 'B', 'C', 'D') do
    DragList.Items.Add(Letter);
  var MovedTo := -1;
  TListReorder.Create(DragList, procedure(AIndex: Integer) begin MovedTo := AIndex; end);
  Pump;
  var RowAt := function(ARow: Integer): LPARAM
    begin
      var Place := DragList.ItemRect(ARow);
      var Point := DragList.ClientToScreen(System.Types.Point(20, (Place.Top + Place.Bottom) div 2));
      Winapi.Windows.ScreenToClient(Shell.Handle, Point);
      Result := MakeLParam(Point.X, Point.Y);
    end;
  SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, RowAt(0));
  SendMessage(Shell.Handle, WM_MOUSEMOVE, MK_LBUTTON, RowAt(1));
  SendMessage(Shell.Handle, WM_MOUSEMOVE, MK_LBUTTON, RowAt(3));
  SendMessage(Shell.Handle, WM_LBUTTONUP, 0, RowAt(3));
  var DragOrder := '';
  for var Row := 0 to DragList.Items.Count - 1 do
    DragOrder := DragOrder + DragList.Items[Row].Caption;
  Check('tab order: dragged', (DragOrder = 'BCAD') and (MovedTo = 2), Format('%s, moved to %d', [DragOrder, MovedTo]));
  DragList.Free;
  var SortHost := TPanel.Create(Shell);
  SortHost.Parent := Shell;
  var SortPlaces: TArray<Vcl.Base.Controls.TControl> := [];
  var SortSpots := [Point(100, 10), Point(10, 52), Point(10, 12), Point(100, 50)];
  for var Spot := 0 to High(SortSpots) do
  begin
    var Piece := TPanel.Create(SortHost);
    Piece.Parent := SortHost;
    Piece.Name := 'Piece' + IntToStr(Spot);
    Piece.SetBounds(SortSpots[Spot].X, SortSpots[Spot].Y, 60, 24);
    SortPlaces := SortPlaces + [Piece];
  end;
  SortByPosition(SortPlaces);
  var SortedNames := '';
  for var Piece in SortPlaces do
    SortedNames := SortedNames + Piece.Name + ' ';
  SortHost.Free;
  Check('tab order: by position', Trim(SortedNames) = 'Piece2 Piece0 Piece1 Piece3', SortedNames);
end;

{ the refactorings' results that must still compile: what a moved member needs, the types taken from an expression,
  the whole of a declaration over several lines, one undo step }
procedure TestRefactorings(AEditor: TCodeEditor);
const
  Source =
    'unit Shapes;'#13#10'interface'#13#10'uses SysUtils, Classes;'#13#10'type'#13#10 +
    '  TPart = class'#13#10'  public'#13#10'    Left: Integer;'#13#10'  end;'#13#10 +
    '  TShape = class'#13#10'  public'#13#10'  end;'#13#10 +
    '  TBox = class(TShape)'#13#10'  private'#13#10'    FWidth: Integer;'#13#10'    FHeight: Integer;'#13#10'    FTitle: string;'#13#10 +
    '  public'#13#10'    procedure Grow(AStep: Integer);'#13#10'    procedure Lone(A: Integer;'#13#10'      B: Integer);'#13#10 +
    '  end;'#13#10'implementation'#13#10 +
    'procedure TBox.Grow(AStep: Integer);'#13#10'var'#13#10'  Part: TPart;'#13#10'begin'#13#10'  Part := TPart.Create;'#13#10 +
    '  var Extra := AStep + 1;'#13#10'  FWidth := FHeight + Extra * 2;'#13#10'  with Part do'#13#10'    Left := 3;'#13#10 +
    '  Part.Left := 4;'#13#10'end;'#13#10 +
    'procedure TBox.Lone(A: Integer;'#13#10'  B: Integer);'#13#10'begin'#13#10'end;'#13#10'end.';
begin
  var Kept := AEditor.Text;
  var CaretAt := procedure(const AText: string)
    begin
      var Lines := Source.Replace(#13#10, #10).Split([#10]);
      for var Index := 0 to High(Lines) do
        if Lines[Index].Contains(AText) then
        begin
          AEditor.TextPosition := GetPosition(Pos(AText, Lines[Index]), Index);
          Exit;
        end;
    end;
  var Start := procedure(const AText: string)
    begin
      AEditor.Text := Source;
      CaretAt(AText);
    end;
  try
    Start('procedure Grow');
    Check('pull up keeps what the ancestor lacks', not Shell.Refactoring.MoveMember(AEditor, True) and (AEditor.Text.Trim = Source), '');

    Start('procedure Lone');
    var Pulled := Shell.Refactoring.MoveMember(AEditor, True);
    Check('pull up a declaration over lines', Pulled and AEditor.Text.Contains('  public'#13#10'    procedure Lone(A: Integer;'#13#10 +
      '      B: Integer);'#13#10'  end;'#13#10'  TBox') and AEditor.Text.Contains('procedure TShape.Lone('), AEditor.Text.Replace(#13#10, ' | '));

    Start('TBox = class');
    var Extracted := Shell.Refactoring.ExtractSuperclass(AEditor, 'TBase');
    var ExtractedText := AEditor.Text;
    AEditor.DoUndo;
    Check('extract superclass takes the fields used', Extracted and ExtractedText.Contains('  private'#13#10'    FWidth: Integer;'#13#10 +
      '    FHeight: Integer;'#13#10'  end;') and ExtractedText.Contains('  TBox = class(TBase)'#13#10'  private'#13#10'    FTitle: string;'),
      ExtractedText.Replace(#13#10, ' | '));
    Check('extract superclass is one undo step', AEditor.Text.Trim = Source, AEditor.Text.Replace(#13#10, ' | '));

    AEditor.Text := Source;
    var ExpressionLine := 28;
    AEditor.SelectionStartPosition := GetPosition(23, ExpressionLine);
    AEditor.SelectionEndPosition := GetPosition(32, ExpressionLine);
    var Field := Shell.Refactoring.IntroduceField(AEditor, 'FExtra');
    Check('introduce field through an inline var', Field and AEditor.Text.Contains('    FExtra: Integer;'), AEditor.Text.Replace(#13#10, ' | '));

    Start('with Part');
    var Unwithed := Shell.Refactoring.RemoveWith(AEditor);
    Check('remove with beside an assignment', Unwithed and AEditor.Text.Contains('    Part.Left := 3;'), AEditor.Text.Replace(#13#10, ' | '));

    Start('Left: Integer');
    var OldName: string;
    var FormHandler: Boolean;
    var Places := '';
    for var Spot in Shell.Refactoring.RenameSpots(AEditor, AEditor.TextPosition, OldName, FormHandler) do
      if SameText(ExtractFileName(Spot.FileName), 'Shapes.pas') then
        Places := Places + IntToStr(Spot.Line) + ' ';
    Check('rename through a local and a with', Places = '7 31 32 ', Places);

    { a new name taken: a member, an ancestor's, a local where it is used bare; a free one }
    Start('FHeight: Integer');
    var Taken := '';
    var Spots := Shell.Refactoring.RenameSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
    for var NewName in ['FTitle', 'Extra', 'AStep', 'fheight', 'FDepth'] do
      Taken := Taken + Shell.Refactoring.RenameConflict(AEditor, AEditor.TextPosition, Spots, OldName, NewName) + '|';
    Start('TPart = class');
    Spots := Shell.Refactoring.RenameSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
    Taken := Taken + Shell.Refactoring.RenameConflict(AEditor, AEditor.TextPosition, Spots, OldName, 'TShape');
    Check('rename to a name in use', Taken = 'TBox.FTitle|Shapes.pas(28) Extra|Shapes.pas(23) AStep|||Shapes.pas(9) TShape', Taken);

    { sync edit over a block: its first repeated name, Tab to the next, only in the block, one undo step a name }
    AEditor.Text := Source;
    AEditor.SelectionStartPosition := GetPosition(1, 26);
    AEditor.SelectionEndPosition := GetPosition(Length('  Part := TPart.Create;') + 1, 26);
    Shell.Refactoring.SyncEdit(AEditor, True);
    Check('sync edit: a block without a repeated name', not AEditor.SyncEdit.Visible, AEditor.SelectedText);
    AEditor.Text := Source;
    AEditor.SelectionStartPosition := GetPosition(1, 26);
    AEditor.SelectionEndPosition := GetPosition(Length('  Part.Left := 4;') + 1, 31);
    Shell.Refactoring.SyncEdit(AEditor, True);
    var SyncNames := AEditor.SelectedText;
    { as Windows sends it: the key, then its character (a key the editor took before makes it drop a lone one) }
    for var Letter in 'Item' do
    begin
      AEditor.Perform(WM_KEYDOWN, Ord(UpCase(Letter)), 0);
      AEditor.Perform(WM_CHAR, Ord(Letter), 0);
    end;
    AEditor.Perform(WM_KEYDOWN, vkTab, 0);
    AEditor.Perform(WM_CHAR, 9, 0);
    SyncNames := SyncNames + ' ' + AEditor.SelectedText;
    for var Letter in 'More' do
      AEditor.Perform(WM_CHAR, Ord(Letter), 0);
    AEditor.Perform(WM_KEYDOWN, vkEscape, 0);
    Check('sync edit: a block, name after name', (SyncNames = 'Part Extra') and not AEditor.SyncEdit.Visible and
      AEditor.Text.Contains('  Part: TPart;') and AEditor.Text.Contains('  Item := TPart.Create;'#13#10'  var More := AStep + 1;'#13#10 +
      '  FWidth := FHeight + More * 2;'#13#10'  with Item do') and AEditor.Text.Contains('  Item.Left := 4;'),
      SyncNames + ' ' + AEditor.Text.Replace(#13#10, ' | '));

    { a parameter (both headings), inline vars of the same name in two blocks, a global some routines hide }
    var ScopeSource := 'unit Shapes;'#13#10'interface'#13#10'var'#13#10'  Total: Integer;'#13#10'type'#13#10'  TPile = class'#13#10 +
      '    Total: Integer;'#13#10'    procedure Add(AStep: Integer);'#13#10'  end;'#13#10'implementation'#13#10 +
      'procedure TPile.Add(AStep: Integer);'#13#10'begin'#13#10'  if AStep > 0 then'#13#10'  begin'#13#10'    var Part := AStep;'#13#10 +
      '    Total := Part;'#13#10'  end;'#13#10'  var Part := 2;'#13#10'  Total := Part + AStep;'#13#10'end;'#13#10 +
      'procedure Hide(Total: Integer);'#13#10'begin'#13#10'  WriteLn(Total);'#13#10'end;'#13#10'procedure Show;'#13#10'var'#13#10 +
      '  Count: Integer;'#13#10'begin'#13#10'  Count := Total;'#13#10'  WriteLn(Count, Shapes.Total);'#13#10'end;'#13#10'end.';
    AEditor.Text := ScopeSource;
    var LinesOf := function(ALine, AColumn: Integer; const ANewName: string): string
      begin
        AEditor.TextPosition := GetPosition(AColumn, ALine - 1);
        Result := '';
        var Found := Shell.Refactoring.RenameSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
        for var Spot in Found do
          if SameText(ExtractFileName(Spot.FileName), 'Shapes.pas') then
            Result := Result + IntToStr(Spot.Line) + ' ';
        Result := Result + Shell.Refactoring.RenameConflict(AEditor, AEditor.TextPosition, Found, OldName, ANewName) + '|';
      end;
    var Scoped := LinesOf(11, 22, 'Part') + LinesOf(8, 20, 'Delta') + LinesOf(15, 10, 'Total') + LinesOf(19, 12, 'Free') +
      LinesOf(4, 4, 'Count') + LinesOf(4, 4, 'Sum') + LinesOf(23, 12, 'Total2') + LinesOf(7, 6, 'Sum') + LinesOf(27, 4, 'Total');
    Check('rename in its scope', Scoped = '8 11 13 15 19 Shapes.pas(18) Part|8 11 13 15 19 |15 16 Shapes.pas(16) Total|18 19 |' +
      '4 29 30 Shapes.pas(27) Count|4 29 30 |21 23 |7 16 19 |27 29 30 Shapes.pas(29) Total|', Scoped);

    { a word selected in a routine: edited there only }
    AEditor.Text := ScopeSource;
    AEditor.SelectionStartPosition := GetPosition(11, 22);
    AEditor.SelectionEndPosition := GetPosition(16, 22);
    Shell.Refactoring.SyncEdit(AEditor, True);
    for var Letter in 'Sum' do
      AEditor.Perform(WM_CHAR, Ord(Letter), 0);
    AEditor.Perform(WM_KEYDOWN, vkEscape, 0);
    Check('sync edit: a word in its routine', AEditor.Text.Trim = ScopeSource.Replace('Hide(Total', 'Hide(Sum').Replace('WriteLn(Total)', 'WriteLn(Sum)'),
      AEditor.Text.Replace(#13#10, ' | '));

    { Shift+Tab goes back, over the first name to the last }
    AEditor.Text := Source;
    AEditor.SelectionStartPosition := GetPosition(1, 26);
    AEditor.SelectionEndPosition := GetPosition(Length('  Part.Left := 4;') + 1, 31);
    Shell.Refactoring.SyncEdit(AEditor, True);
    var Keys: TKeyboardState;
    GetKeyboardState(Keys);
    Keys[VK_SHIFT] := $80;
    SetKeyboardState(Keys);
    AEditor.Perform(WM_KEYDOWN, vkTab, 0);
    Keys[VK_SHIFT] := 0;
    SetKeyboardState(Keys);
    AEditor.Perform(WM_CHAR, 9, 0);
    var BackName := AEditor.SelectedText;
    AEditor.Perform(WM_KEYDOWN, vkTab, 0);
    AEditor.Perform(WM_CHAR, 9, 0);
    BackName := BackName + ' ' + AEditor.SelectedText;
    AEditor.Perform(WM_KEYDOWN, vkEscape, 0);
    Check('sync edit: back with Shift+Tab', BackName = 'Left Part', BackName);

    Start('procedure Grow');
    var InInterface := Shell.AddUsesUnit(AEditor, 'Math', True);
    var InterfaceText := AEditor.Text;
    Start('Part := TPart');
    var InImplementation := Shell.AddUsesUnit(AEditor, 'Math', True);
    Check('use unit where the caret is', InInterface and InterfaceText.Contains('uses SysUtils, Classes, Math;') and InImplementation and
      AEditor.Text.Contains('implementation'#13#10#13#10'uses'#13#10'  Math;'), InterfaceText.Replace(#13#10, ' | '));
  finally
    AEditor.Text := Kept;
  end;
end;

{ Project menu: Clean keeps the archives, a language file takes a string written on several lines, removing the last
  language ends its commands; the dotted frame of a dialog's default button (the button Enter presses, one at a time) }
{ Window menu: the tabs and the edit windows in it, two tabs of one name told apart, Next Window through all }
procedure TestWindowMenu;
begin
  var Work := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'windowmenu');
  var Files := [TPath.Combine(Work, 'one\Same.pas'), TPath.Combine(Work, 'two\Same.pas')];
  var Before := Shell.Tabs.ActivePage;
  var Pages := [Before, Before];
  var PageCount := 0;
  for var FileName in Files do
  begin
    ForceDirectories(ExtractFilePath(FileName));
    TFile.WriteAllText(FileName, 'unit Same;' + sLineBreak + 'end.', TEncoding.UTF8);
    Shell.OpenFile(FileName);
    Pages[PageCount] := Shell.Tabs.ActivePage;
    Inc(PageCount);
  end;
  var Window := Shell.NewEditWindow(Shell.ActiveEditor);
  Window.Show;
  Pump;

  var Titles := '';
  for var Item in Shell.OpenWindows do
    Titles := Titles + Shell.WindowTitle(Item) + '|';
  Shell.WindowMenuPopup(nil);
  var MenuItems := Shell.WindowMenuItem.Items;
  var LastItem := MenuItems[MenuItems.Count - 1].Caption;
  Check('window menu: windows', Titles.Contains('Same.pas (one)|Same.pas (two)|') and Titles.EndsWith('Same.pas:2|') and
    LastItem.EndsWith('Same.pas:2'), Titles + ' / ' + LastItem);

  { all of them once round: back where it started }
  var Seen := 0;
  var Start := Shell.Tabs.ActivePage;
  for var I := 1 to Length(Shell.OpenWindows) do
  begin
    ExecuteCommand('window.next');
    Pump;
    Inc(Seen);
    if (Shell.FrontWindow = Start) or (Seen > 50) then
      Break;
  end;
  Check('window menu: next window', (Shell.FrontWindow = Start) and FindCommand('window.next').IsAvailable, IntToStr(Seen));

  { Alt+End in the edit window: the IDE's Next Window }
  Shell.ShowWindow(Window);
  Pump;
  var EditInFront := Shell.FrontWindow = Window;
  SendMessage(Window.Handle, WM_SYSKEYDOWN, VK_END, $20000001);
  Pump;
  Check('window menu: a key in an edit window', EditInFront and (Shell.FrontWindow <> Window),
    BoolToStr(EditInFront, True) + ' ' + Shell.WindowTitle(Shell.FrontWindow));

  Window.Free;
  for var Page in Pages do
  begin
    Shell.Tabs.ActivePage := Page;
    ExecuteCommand('file.close');
  end;
  { the page the tests after this one work on }
  Shell.Tabs.ActivePage := Before;
  RemoveTree(Work);
end;

{ Tools menu: the external tools' macros, a missing program, settings files, the elevated restart }
procedure TestToolsMenu;
begin
  { Delphi's macros: functions with a file name, a name that only starts like one, text around them }
  var Folder := ExcludeTrailingPathDelimiter(Shell.FFolder);
  Check('tools menu: macros', (Shell.ExpandToolMacros('$PATH(C:\A\b.pas)|$NAME(C:\A\b.pas)|$EXT(C:\A\b.pas)') = 'C:\A\|b.pas|.pas') and
    (Shell.ExpandToolMacros('$PATHS $5 $') = '$PATHS $5 $') and (Shell.ExpandToolMacros('a$SAVEALLb') = 'a$SAVEALLb') and
    (Shell.ExpandToolMacros('$PROMPT-x') = '-x') and (Shell.ExpandToolMacros('"$PROJECT"') = '"' + Shell.FFolder + '"'),
    Shell.ExpandToolMacros('$PATH(C:\A\b.pas)|$NAME(C:\A\b.pas)|$EXT(C:\A\b.pas) $PATHS $5 $'));

  { a tool that is not there: said, nothing raised }
  var Tool := Default(TExternalTool);
  Tool.Title := 'Missing';
  Tool.Program_ := 'C:\no such folder\missing.exe';
  Shell.ExternalTools := [Tool];
  Shell.RunExternalTool(0);
  Shell.ExternalTools := nil;
  Shell.BuildMenu;

  { a file that is not a settings file is known as one }
  var Work := TPath.Combine(TPath.GetTempPath, 'lumi-tools-menu');
  ForceDirectories(Work);
  try
    var Own := TPath.Combine(Work, 'own.json');
    var Other := TPath.Combine(Work, 'other.json');
    var Broken := TPath.Combine(Work, 'broken.json');
    Shell.Settings.ExportSettings(Own);
    TFile.WriteAllText(Other, '{"name": 1}', TEncoding.UTF8);
    TFile.WriteAllText(Broken, 'not json', TEncoding.UTF8);
    Check('tools menu: settings files', Shell.Settings.IsSettingsFile(Own) and not Shell.Settings.IsSettingsFile(Other) and
      not Shell.Settings.IsSettingsFile(Broken) and not Shell.Settings.IsSettingsFile(TPath.Combine(Work, 'none.json')), Folder);

    Check('tools menu: restart elevated', Shell.ContextOf('notElevated') = not IdeIsElevated, '');
  finally
    RemoveTree(Work);
  end;
end;

{ a command's arguments as text }
function ThemeArgs(const APairs: array of const): string;
begin
  var Args := autofree JsonObjectOf(APairs);
  Result := Args.ToJSON(True);
end;

{ AShow's modal dialog: a picture of it, AInspect, closed without OK }
procedure ShootDialog(const APicture: string; const AShow: TProc; const AInspect: TProc<Vcl.Base.Forms.TForm>);
begin
  var Closer := autofree TDialogCloser.Create(nil);
  Closer.OwnDialog := True;
  Closer.Picture := ExtractFilePath(ExpandFileName(ParamStr(1))) + APicture + '.bmp';
  Closer.Inspect := AInspect;
  var CloseTimer := autofree Vcl.Timers.TTimer.Create(nil);
  CloseTimer.Interval := 100;
  CloseTimer.OnTimer := Closer.Tick;
  AShow();
end;

{ the object repository: the IDE's own items used in a project that then builds, an item's details, the two windows }
procedure TestRepository;
begin
  var Folder := ExcludeTrailingPathDelimiter(Shell.FFolder);
  var KeptRepository := Shell.RepositoryFolder;
  var KeptLibraries := Shell.TemplateLibraries;
  var Work := TPath.Combine(TPath.GetTempPath, 'lumi-repository');
  RemoveTree(Work);
  Shell.RepositoryFolder := TPath.Combine(Work, 'own');
  Shell.TemplateLibraries := nil;
  try
    var Shipped := AllRepositoryItems(Shell);
    var Problems := '';
    for var Item in Shipped do
      if Item.Own or (Item.Description = '') then
        Problems := Problems + ' ' + Item.Name;
    Check('repository: the IDE''s items', (Length(Shipped) = 7) and (Problems = ''), IntToStr(Length(Shipped)) + Problems);

    { every one of them in a project of its own, which builds }
    var Template: TProjectTemplate;
    Shell.NewProjects.FindTemplate('vclApp', Template);
    var Details := Default(TNewProjectDetails);
    Details.Name := 'RepositoryUse';
    Details.Title := Details.Name;
    Details.Version := '1.0.0';
    Details.Location := Work;
    var Project := Shell.NewProjects.CreateProject(Template, Details);
    Problems := '';
    for var Item in Shipped do
    begin
      var Design := Shell.UseRepositoryItem(Item.Name);
      if Design = nil then
        Problems := Problems + ' ' + Item.Name
      else if Design.Designer.Save.Contains('$(') then
        Problems := Problems + ' ' + Item.Name + ':text';
    end;
    Shell.ProjectArea.BuildProject;
    Check('repository: the IDE''s items build', (Problems = '') and Shell.LastBuildOk, Problems + ' ' + BoolToStr(Shell.LastBuildOk, True));

    { File > New > Dialog: each command puts its form in the project }
    var Forms := Length(TDirectory.GetFiles(Project, '*.form'));
    for var Id in ['file.new.dialog.ok', 'file.new.dialog.login', 'file.new.dialog.about', 'file.new.dialog.dualList'] do
      ExecuteCommand(Id);
    var Added := Length(TDirectory.GetFiles(Project, '*.form')) - Forms;
    Shell.ProjectArea.BuildProject;
    Check('repository: File > New > Dialog', (Added = 4) and Shell.LastBuildOk,
      IntToStr(Added) + ' ' + BoolToStr(Shell.LastBuildOk, True));

    { the new dialog window's: a template under the names and the title given }
    var Login: TNewDialogDetails;
    Login.Item := 'LoginDialog';
    Login.Name := 'SignIn';
    Login.UnitName := 'SignInUnit';
    Login.Title := 'The "one"';
    Problems := NewDialogProblem(Shell, Login);
    var LoginMade := Shell.UseRepositoryItem(Login.Item, Login.Name, Login.UnitName, Login.Title);
    if (LoginMade = nil) or not LoginMade.Designer.Save.Contains('Caption = "The \"one\""') then
      Problems := Problems + ' title';
    if NewDialogProblem(Shell, Login) = '' then
      Problems := Problems + ' twice';
    Login.Name := 'begin';
    if NewDialogProblem(Shell, Login) = '' then
      Problems := Problems + ' reserved';

    { a template of the user's in place of the IDE's: the same command makes the other dialog, listed as before }
    Shell.AddToRepository(TPath.Combine(Project, 'SignInUnit.form'), 'StandardDialog');
    var Replaced: TRepositoryItem;
    ReadRepositoryItem(Shell.RepositoryItemFolder('StandardDialog'), Replaced);
    Replaced.Description := 'ours';
    WriteRepositoryItem(Replaced);
    ReadRepositoryItem(Shell.RepositoryItemFolder('StandardDialog'), Replaced);
    if (Replaced.Order <> 10) or (Replaced.FormPrefix <> 'Dialog') or (Replaced.Description <> 'ours') or
      (Replaced.Title = 'StandardDialog') then
      Problems := Problems + ' listed';
    ExecuteCommand('file.new.dialog.ok');
    var Newest := Shell.FormDesigner.ActiveDesign;
    if (Newest = nil) or not Newest.Designer.Save.Contains('PasswordEdit') then
      Problems := Problems + ' replaced';
    Shell.ApplyRepositoryChanges(['StandardDialog'], ['']);
    Shell.ProjectArea.BuildProject;
    Check('new dialog: names, title and a template of the user''s own', (Problems = '') and Shell.LastBuildOk,
      Problems + ' ' + BoolToStr(Shell.LastBuildOk, True));

    { a template of the IDE's with its own texts: made, its form designed with no complaint, built }
    if Shell.NewProjects.FindTemplate('ShellApp', Template) then
    begin
      Details.Name := 'ShellUse';
      Details.Title := Details.Name;
      Project := Shell.NewProjects.CreateProject(Template, Details);
      var ShellDesign := Shell.FormDesigner.OpenDesign(TPath.Combine(Project, 'MainUnit.form'));
      Problems := if ShellDesign = nil then 'no design' else IntToStr(Length(ShellDesign.Designed.Diagnostics));
      var Unfilled := TFile.ReadAllText(TPath.Combine(Project, 'MainUnit.pas'), TEncoding.UTF8).Contains('$(');
      Shell.ProjectArea.BuildProject;
      Check('new project: the shell application', (Problems = '0') and not Unfilled and Shell.LastBuildOk,
        Problems + ' ' + BoolToStr(Unfilled, True) + ' ' + BoolToStr(Shell.LastBuildOk, True));
      Check('new project: a template without an icon gets the default one', FileExists(TPath.Combine(Project, 'ShellUse.ico')) and
        (Shell.ProjectArea.ReadProjectApplication(Project).Icon = 'ShellUse.ico'), Shell.ProjectArea.ReadProjectApplication(Project).Icon);
    end
    else
      Check('new project: the shell application', False, 'no template');

    if Shell.NewProjects.FindTemplate('DbApp', Template) then
    begin
      Details.Name := 'DbUse';
      Details.Title := Details.Name;
      Project := Shell.NewProjects.CreateProject(Template, Details);
      var DbDesign := Shell.FormDesigner.OpenDesign(TPath.Combine(Project, 'MainUnit.form'));
      Problems := if DbDesign = nil then 'no design' else IntToStr(Length(DbDesign.Designed.Diagnostics));
      Shell.ProjectArea.BuildProject;
      Check('new project: the database application', (Problems = '0') and Shell.LastBuildOk,
        Problems + ' ' + BoolToStr(Shell.LastBuildOk, True));
    end
    else
      Check('new project: the database application', False, 'no template');

    { the user's: added, its details kept through a new name, in the lists before the IDE's }
    Shell.AddToRepository(TPath.Combine(Shell.RepositoryItemFolder('LoginDialog'), 'LoginDialogUnit.form'), 'Mine');
    var Own: TRepositoryItem;
    ReadRepositoryItem(Shell.RepositoryItemFolder('Mine'), Own);
    Own.Description := 'described';
    WriteRepositoryItem(Own);
    Shell.ApplyRepositoryChanges(['Mine'], ['Ours']);
    var Listed := AllRepositoryItems(Shell);
    Check('repository: the user''s item', (Length(Listed) = 8) and Listed[0].Own and (Listed[0].Name = 'Ours') and
      (Listed[0].Description = 'described'), Listed[0].Name + ' ' + Listed[0].Description);

    Shell.TemplateLibraries := [TPath.Combine(Work, 'no-such-folder')];
    var Report := '';
    ShootDialog('repository', procedure begin ExecuteCommand('tools.repository'); end, procedure(AForm: Vcl.Base.Forms.TForm)
      begin
        for var I := 0 to AForm.ComponentCount - 1 do
          if AForm.Components[I] is TListView then
            Report := Report + IntToStr(TListView(AForm.Components[I]).Items.Count) + ' ';
      end);
    ShootDialog('libraries', procedure begin ExecuteCommand('tools.templateLibraries'); end, procedure(AForm: Vcl.Base.Forms.TForm)
      begin
        for var I := 0 to AForm.ComponentCount - 1 do
          if AForm.Components[I] is TListView then
            Report := Report + IntToStr(TListView(AForm.Components[I]).Items.Count) + ' ';
      end);
    { five items; three libraries (the user's, the team's, the IDE's) }
    Check('repository: the windows', Report = '8 3 ', Report);
    Shell.CloseAll;
    Shell.OpenFolder(Folder);
  finally
    Shell.RepositoryFolder := KeptRepository;
    Shell.TemplateLibraries := KeptLibraries;
    RemoveTree(Work);
  end;
end;

var
  { what went wrong in the window ('' nothing) }
  ThemeWindowReport: string;

{ a new theme, a color changed with the IDE following, undone and done again, a search }
procedure UseThemeWindow(AForm: Vcl.Base.Forms.TForm);

  procedure Expect(const AWhat: string; AOk: Boolean);
  begin
    if not AOk then
      ThemeWindowReport := ThemeWindowReport + AWhat + '; ';
  end;

begin
  var Window := Shell.ThemeEditor.Window;
  if Window = nil then
    Exit;
  ThemeWindowReport := '';
  var Base := Window.Current.Theme.Name;
  Expect('shipped is fixed', Window.Current.Theme.Shipped and not Window.ValueBox.Enabled and not Window.DeleteButton.Enabled);
  Window.NewTheme('Window Theme', Base);
  Window.SelectColor('bg');
  var Before := Vcl.Themes.Theme('bg');
  Expect('typed', Window.SetValue('#336699') and (Vcl.Themes.Theme('bg') = TColor($996633)) and Window.ResetButton.Enabled);
  Expect('not a color', not Window.SetValue('nothing') and (Vcl.Themes.Theme('bg') = TColor($996633)));
  Window.Undo;
  Expect('undone', (Vcl.Themes.Theme('bg') = Before) and Window.RedoButton.Enabled and not Window.ResetButton.Enabled);
  Window.Redo;
  Expect('done again', Vcl.Themes.Theme('bg') = TColor($996633));
  Window.SelectColor('text');
  Window.SetValue('#336699');
  ShootDialog('theme-new-' + Base + '-' + CurrentLangCode, procedure begin Shell.ThemeEditor.Window.NewButton.Click; end, nil);
  Expect('new cancelled', Window.Current.Theme.Name = 'Window Theme');
  Expect('contrast listed', Window.Contrast.Items.Count > 5);
  Window.Undo;
  Window.SelectColor('bg');
  Window.SetValue(if Base = 'light' then '#fdf6e3' else '#1b2b34');
  Window.Dialog.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'theme-editor-changed-' + Base + '-' + CurrentLangCode + '.bmp');
  Window.Search.SetText('syntax.key');
  Window.Search.OnTextChanged(Window.Search, Window.Search.Text);
  Expect('searched', (Window.Colors.Items.Count = 2) and (Window.SelectedToken = 'syntax.keyword'));
end;

{ Tools > Theme Editor: the user's themes in a folder of the test's own - made, set, kept as differences, read again,
  used and left, a broken file, the contrast, the window; the theme, its options and the language as they were after it }
{ the main window's status bar: its cells, what a build and a message do to them, the menus behind them }
procedure TestStatusLine;

  function Cell(const AName: string): TStatusPanel;
  begin
    Result := Shell.StatusBar.Panels.Find(AName);
  end;

begin
  var Line := Shell.StatusLine;
  Line.Update;
  Check('status bar: the project, its configuration and platform', Cell('project').Visible and
    Cell('project').Text.StartsWith(ExtractFileName(ExcludeTrailingPathDelimiter(Shell.FFolder)) + ' · ' + Line.CellText('configuration')) and
    Cell('project').Text.EndsWith(' · Win64') and (Line.CellText('platform') <> '') and (Cell('project').PanelAlign = spaRight),
    Cell('project').Text + '|' + Line.CellText('configuration') + '|' + Line.CellText('platform'));

  { a build: its progress, then the result - a good one with its time, a failed one that stays }
  Line.BuildStarting;
  Line.BuildProgress('Unit3.pas', 14, 22);
  var InBuild := Cell('progress').Visible and Assigned(Cell('progress').Progress) and (Cell('progress').Progress.Position = 14) and
    Cell('work').Text.Contains('Unit3.pas') and Cell('work').Text.Contains('14 / 22');
  Line.BuildFinished(True, False);
  var Good := not Cell('progress').Visible and Cell('work').Visible and (Cell('work').IconName = 'check');
  Line.BuildFinished(False, False);
  var Bad := (Cell('work').IconName = 'msg-error') and Assigned(Cell('work').OnClick);
  Line.BuildStarting;
  Line.BuildFinished(False, True);
  Check('status bar: a build', InBuild and Good and Bad and not Cell('work').Visible and not Cell('progress').Visible,
    Format('%s %s %s', [BoolToStr(InBuild, True), BoolToStr(Good, True), BoolToStr(Bad, True)]));

  Line.ShowMessage('trouble', imError);
  var Told := (Line.MessageText = 'trouble') and (Cell('message').IconName = 'msg-error');
  Line.ShowMessage('');
  Check('status bar: a message', Told and (Line.MessageText = '') and (Cell('message').IconName = ''), '');

  { the configurations: the active one checked, another chosen from the menu, and back }
  var ProjectFile := ProjectFileFor(Shell.FFolder);
  var Kept := TFile.ReadAllBytes(ProjectFile);
  try
    var Before := Line.CellText('configuration');
    var Menu := Line.ProjectMenu;
    var Listed := '';
    var Other: TMenuItem := nil;
    { the configurations come first, up to the line }
    for var I := 0 to Menu.Items.Count - 1 do
    begin
      if Menu.Items[I].Caption = '-' then
        Break;
      Listed := Listed + Menu.Items[I].Caption + (if Menu.Items[I].Checked then '* ' else ' ');
      if not Menu.Items[I].Checked and (Other = nil) then
        Other := Menu.Items[I];
    end;
    var Chosen := '';
    if Assigned(Other) then
    begin
      Chosen := Other.Caption;
      Other.DoClick(nil);
    end;
    var After := Line.CellText('configuration');
    Menu.Free;
    Check('status bar: another configuration', Listed.Contains(Before + '*') and (Chosen <> '') and (After = Chosen),
      Listed + '-> ' + After);

    { what can be chosen: no Linux for a program or package with a screen, unless the project file says it already }
    var TargetsFolder := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'targets');
    var TargetsOf := function(const AMain, AText, ATarget: string): string
      begin
        TDirectory.CreateDirectory(TargetsFolder);
        TFile.WriteAllText(TPath.Combine(TargetsFolder, AMain), AText);
        TFile.WriteAllText(TPath.Combine(TargetsFolder, 'targets.lumiproj'), '{"main":"' + AMain + '"' + ATarget + '}');
        Result := '';
        for var Target in Shell.ProjectArea.ProjectTargets(TargetsFolder) do
          Result := Result + TargetNames[Target] + ' ';
      end;
    var Choices := [TargetsOf('a.fpr', 'program a; uses System.SysUtils, Vcl.Forms; begin end.', ''),
      TargetsOf('a.fpr', 'program a; uses Forms, Unit1; begin end.', ''),
      TargetsOf('a.fpk', 'package a; requires rtl, vclgrid; contains Unit1; end.', ''),
      TargetsOf('a.fpr', 'program a; uses System.SysUtils, Net.Http; begin { Vcl.Forms } end.', ''),
      TargetsOf('a.fpr', 'program a; uses {$IFDEF MSWINDOWS} Vcl.Forms, {$ENDIF} System.SysUtils; begin end.', ''),
      TargetsOf('a.fpr', 'program a; uses Vcl.Forms; begin end.', ',"target":"linux64"')];
    TDirectory.Delete(TargetsFolder, True);
    Check('target platforms to choose', string.Join('|', Choices) =
      'win64 |win64 |win64 |win64 linux64 |win64 linux64 |win64 linux64 ', string.Join('|', Choices));

    { the target platform: Linux from the menu - kept in the project file, bold in the tree, run in WSL when there is one, its branches
      of $IFDEF read -, and Windows again by a double click in the tree }
    var Platforms := Line.ProjectMenu;
    var OfWindows: TMenuItem := nil;
    var OfLinux: TMenuItem := nil;
    for var I := 0 to Platforms.Items.Count - 1 do
      if Platforms.Items[I].Caption = IdeProject.TargetCaption(btWin64) then
        OfWindows := Platforms.Items[I]
      else if Platforms.Items[I].Caption = IdeProject.TargetCaption(btLinux64) then
        OfLinux := Platforms.Items[I];
    var IsWindowsChecked := Assigned(OfWindows) and Assigned(OfLinux) and OfWindows.Checked and not OfLinux.Checked;
    if Assigned(OfLinux) then
      OfLinux.DoClick(nil);
    Platforms.Free;
    var OnLinux := Cell('project').Text;
    IsWindowsChecked := IsWindowsChecked and OnLinux.EndsWith(' · Linux64');
    var IsKept := TFile.ReadAllText(ProjectFile).Contains('linux64');
    var IsInWsl := Shell.Runner.IsForLinux and (Shell.Runner.RunsHere = (WslDistributions <> nil));
    var IsRead := Length(QuickSyntaxErrors('{$IFDEF LINUX} begin end; {$ELSE} begin {$ENDIF}')) = 0;
    var PlatformsNode := TTreeNode(TTreeNode(Shell.Tree.RootNodes.Items[0]).Children.Items[1]);
    var IsBold := TTreeNode(PlatformsNode.Children.Items[1]).Bold and not TTreeNode(PlatformsNode.Children.Items[0]).Bold;
    Shell.TreeNodeDblClick(TTreeNode(PlatformsNode.Children.Items[0]));
    var IsBack := (Shell.ProjectArea.ProjectTarget(Shell.FFolder) = btWin64) and
      not TFile.ReadAllText(ProjectFile).Contains(TargetKey) and not Shell.Runner.IsForLinux and Shell.Runner.RunsHere;
    Check('status bar: another platform', IsWindowsChecked and IsKept and IsInWsl and IsRead and IsBold and IsBack,
      Format('%s %s %s %s %s %s %s', [OnLinux, BoolToStr(IsWindowsChecked, True), BoolToStr(IsKept, True),
      BoolToStr(IsInWsl, True), BoolToStr(IsRead, True), BoolToStr(IsBold, True), BoolToStr(IsBack, True)]));
  finally
    TFile.WriteAllBytes(ProjectFile, Kept);
    Shell.FillProjectTree;
    Line.Update;
  end;

  var Projects := Line.ProjectMenu;
  Check('status bar: the project''s menu', Projects.Items.Count >= 3, IntToStr(Projects.Items.Count));
  Projects.Free;

  { no project: nothing said of one, no gaps }
  var Folder := Shell.FFolder;
  Shell.FFolder := '';
  Line.Update;
  var Gone := not Cell('project').Visible and (Line.CellText('configuration') = '') and not Cell('errors').Visible;
  Shell.FFolder := Folder;
  Line.Update;
  Check('status bar: without a project', Gone and Cell('project').Visible, '');
end;

procedure TestThemeEditor;

  function Failed(const ACommand, AArgs: string): Boolean;
  begin
    Result := False;
    try
      ExecuteCommand(ACommand, AArgs);
    except
      Result := True;
    end;
  end;

  function OwnColors(const AResult: string): string;
  begin
    var Doc := autofree ParseJsonObject(AResult);
    Result := if Doc = nil then AResult else Doc.O['colors'].ToJSON(True);
  end;

begin
  var Themes := Shell.ThemeEditor;
  var FolderBefore := Themes.Store.Folder;
  var ThemeBefore := Shell.Options.Theme;
  var LightBefore := Shell.Options.LightTheme;
  var DarkBefore := Shell.Options.DarkTheme;
  var LanguageBefore := CurrentLangCode;
  var DarkSchemeBefore := Vcl.Themes.IsDarkTheme;
  var BackBefore := Vcl.Themes.Theme('bg');
  var CodeBefore := Vcl.Themes.Theme('syntax.keyword');
  var Work := TPath.Combine(TPath.GetTempPath, 'lumi-theme-editor');
  RemoveTree(Work);
  Themes.Store.Folder := Work;
  try
    Shell.Options.Theme := 'light';
    Shell.Options.LightTheme := 'light';
    Shell.Options.DarkTheme := 'dark';
    Shell.Settings.ApplyOptions;
    var LightBack := Vcl.Themes.Theme('bg');

    { made from a base through the API: a color that is the base's own is not kept, what is wrong is said }
    var DarkColors := ThemeColorsOf(True, []);
    var SameBorder := TColorToWebHex(DarkColors['border']);
    var DarkText := DarkColors['text'];
    DarkColors.Free;
    var Made := ExecuteCommand('theme.create', '{"name":"Test Night","base":"dark","colors":{"bg":"#102030","syntax.keyword":"#FA0",' +
      '"border":"' + SameBorder + '","no.such":"#123456","text":"reddish"}}');
    var MadeDoc := autofree ParseJsonObject(Made);
    Check('theme: created from a base', FileExists(TPath.Combine(Work, 'Test Night.json')) and
      (OwnColors(Made) = '{"bg":"#102030","syntax.keyword":"#ffaa00"}') and (MadeDoc <> nil) and (MadeDoc.S['base'] = 'dark') and
      (MadeDoc.A['problems'].Count = 2), Made);
    Check('theme: names', Failed('theme.create', '{"name":"Test Night"}') and Failed('theme.create', '{"name":"Dark"}') and
      Failed('theme.create', '{"name":"..\\\\evil"}') and Failed('theme.create', '{"name":"con"}') and Failed('theme.get', '{"name":"none"}'), '');

    { set: the shared color's followers with it; the value the base has again: no longer in the file }
    var Changed := ExecuteCommand('theme.setColors', '{"name":"Test Night","colors":{"text":"#e0e0e0","bg":""}}');
    var Restored := ExecuteCommand('theme.setColors', '{"name":"Test Night","colors":{"bg":"#102030","text":"' +
      TColorToWebHex(DarkText) + '"}}');
    var Saved := TFile.ReadAllText(TPath.Combine(Work, 'Test Night.json'), TEncoding.UTF8);
    Check('theme: only differences kept', (OwnColors(Changed) = '{"syntax.keyword":"#ffaa00","text":"#e0e0e0"}') and
      (OwnColors(Restored) = '{"bg":"#102030","syntax.keyword":"#ffaa00"}') and not Saved.Contains('"text"') and
      not Saved.Contains('border'), Saved);

    { used: the interface and the code; the shipped one again: its own colors }
    ExecuteCommand('theme.apply', '{"name":"Test Night"}');
    Pump;
    var Used := (Vcl.Themes.Theme('bg') = TColor($302010)) and (Vcl.Themes.Theme('bg.card') = TColor($302010)) and
      (Vcl.Themes.Theme('syntax.keyword') = TColor($00AAFF)) and Vcl.Themes.IsDarkTheme and (Shell.TitleTheme.Glyph = #$E706);
    { the button: light, and back to the user's }
    Shell.ThemeToggleClick(nil);
    var Toggled := (Shell.Options.Theme = 'light') and (Vcl.Themes.Theme('bg') = LightBack) and not Vcl.Themes.IsDarkTheme;
    Shell.ThemeToggleClick(nil);
    Toggled := Toggled and (Shell.Options.Theme = 'Test Night') and (Vcl.Themes.Theme('bg') = TColor($302010));
    Check('theme: used, the light/dark button', Used and Toggled, Format('%s %s %s %s', [BoolToStr(Used, True), BoolToStr(Toggled, True),
      Shell.Options.Theme, TColorToWebHex(Vcl.Themes.Theme('bg'))]));
    var Kept := TIdeOptions.FromJson(Shell.Options.ToJson);
    Check('theme: options kept', (Kept.Theme = 'Test Night') and (Kept.DarkTheme = 'Test Night') and (Kept.LightTheme = 'light') and
      (TIdeOptions.FromJson('{"theme":"Dark"}').Theme = 'dark') and (TIdeOptions.FromJson('{"theme":""}').Theme = 'light'), Kept.Theme);

    { a broken file: its scheme's shipped theme, the name kept; put right: it is back }
    var DarkBack := ThemeColorsOf(True, []);
    TFile.WriteAllText(TPath.Combine(Work, 'Test Night.json'), '{"base": "dark", "colors": {', TEncoding.UTF8);
    Shell.Settings.ApplyOptions;
    var FellBack := Vcl.Themes.IsDarkTheme and (Vcl.Themes.Theme('bg') = DarkBack['bg']) and (Shell.Options.Theme = 'Test Night');
    TFile.Delete(TPath.Combine(Work, 'Test Night.json'));
    Shell.Settings.ApplyOptions;
    var Missing := Vcl.Themes.IsDarkTheme and (Vcl.Themes.Theme('syntax.keyword') = DarkBack['syntax.keyword']);
    DarkBack.Free;
    TFile.WriteAllText(TPath.Combine(Work, 'Test Night.json'), Saved, TEncoding.UTF8);
    Shell.Settings.ApplyOptions;
    Check('theme: broken and missing files', FellBack and Missing and (Vcl.Themes.Theme('bg') = TColor($302010)),
      BoolToStr(FellBack, True) + ' ' + BoolToStr(Missing, True));

    { the contrast: black on white 21, the pair made low is found }
    ExecuteCommand('theme.create', '{"name":"Test Low","base":"light","colors":{"bg":"#ffffff","text":"#aaaaaa"}}');
    var Low := ExecuteCommand('theme.check', '{"name":"Test Low"}');
    Check('theme: contrast', (Abs(ContrastRatio(clBlack, clWhite) - 21) < 0.001) and (Abs(ContrastRatio(TColor($777777), clWhite) - 4.478) < 0.01) and
      Low.Replace(' ', '').Contains('"text":"text","background":"bg","textColor":"#aaaaaa","backgroundColor":"#ffffff","ratio":2.32,"enough":false'), Low);

    { a file out and in, a rename, a delete }
    var Out_ := TPath.Combine(Work, 'out\exported.txt');
    ForceDirectories(ExtractFilePath(Out_));
    ExecuteCommand('theme.export', ThemeArgs(['name', 'Test Night', 'file', Out_]));
    var Imported := ExecuteCommand('theme.import', ThemeArgs(['file', Out_, 'name', 'Test Copy']));
    var Twice := Failed('theme.import', ThemeArgs(['file', Out_, 'name', 'Test Copy']));
    ExecuteCommand('theme.rename', '{"name":"Test Night","newName":"Test Evening"}');
    var Renamed := (Shell.Options.Theme = 'Test Evening') and (Shell.Options.DarkTheme = 'Test Evening') and
      not Themes.Store.Exists('Test Night') and (Vcl.Themes.Theme('bg') = TColor($302010));
    ExecuteCommand('theme.delete', '{"name":"Test Evening"}');
    Check('theme: import, export, rename, delete', (OwnColors(Imported) = '{"bg":"#102030","syntax.keyword":"#ffaa00"}') and Twice and Renamed and
      (Shell.Options.Theme = 'dark') and (Vcl.Themes.Theme('bg') <> TColor($302010)) and
      (string.Join(',', Themes.Store.Names) = 'Test Copy,Test Low'), string.Join(',', Themes.Store.Names) + ' ' + Imported);

    { every color has a name, in both languages }
    var Unnamed := '';
    for var Language in ['en', 'ko'] do
    begin
      ChangeLanguage(Language);
      for var Token in ThemeColorTokenNames do
        if ThemeColorTitle(Token) = Token then
          Unnamed := Unnamed + Language + ':' + Token + ' ';
    end;
    Check('theme: every color named', Unnamed = '', Unnamed);

    { the window: a new theme, a color changed with the IDE following, undone and done again, searched; closed without
      OK: what was before }
    for var Base in ['light', 'dark'] do
      for var Language in ['ko', 'en'] do
      begin
        ChangeLanguage(Language);
        Shell.Options.Theme := Base;
        Shell.Settings.ApplyOptions;
        var BackInUse := Vcl.Themes.Theme('bg');
        ThemeWindowReport := 'not seen';
        ShootDialog('theme-editor-' + Base + '-' + Language, procedure begin Themes.Execute; end, UseThemeWindow);
        Pump;
        Check('theme: window ' + Base + ' ' + Language, (ThemeWindowReport = '') and (Vcl.Themes.Theme('bg') = BackInUse) and
          (Shell.Options.Theme = Base) and not Themes.Store.Exists('Window Theme'), ThemeWindowReport);
      end;
    { OK: the changed theme written, with its differences only, and used; Ctrl+Z on the way }
    ShootDialog('theme-ok', procedure begin Themes.Execute; end,
      procedure(AForm: Vcl.Base.Forms.TForm)
      begin
        var Window := Themes.Window;
        Window.NewTheme('Window Theme', 'dark');
        Window.SelectColor('syntax.string');
        Window.SetValue('#c3e88d');
        Window.SetValue('#ff0000');
        Window.Colors.SetFocus;
        var Key: Word := Ord('Z');
        Window.Dialog.OnKeyDown(Window.Dialog, Key, [ssCtrl]);
        for var Index := 0 to Window.Dialog.ComponentCount - 1 do
          if (Window.Dialog.Components[Index] is TButton) and TButton(Window.Dialog.Components[Index]).Default then
            TButton(Window.Dialog.Components[Index]).Click;
      end);
    Pump;
    Check('theme: OK in the window', (Shell.Options.Theme = 'Window Theme') and (Vcl.Themes.Theme('syntax.string') = TColor($8DE8C3)) and
      (OwnColors(ExecuteCommand('theme.get', '{"name":"Window Theme"}')) = '{"syntax.string":"#c3e88d"}'), Shell.Options.Theme);
    ExecuteCommand('theme.delete', '{"name":"Window Theme"}');

    { the options: the user's themes after Light and Dark, the one in use chosen }
    ExecuteCommand('theme.apply', '{"name":"Test Copy"}');
    var Listed := '';
    ShootDialog('theme-options', procedure begin Shell.Settings.OptionsDialog(3); end,
      procedure(AForm: Vcl.Base.Forms.TForm)
      begin
        for var Index := 0 to AForm.ComponentCount - 1 do
          if (AForm.Components[Index] is TComboBox) and (TComboBox(AForm.Components[Index]).Items.IndexOf('Test Low') >= 0) then
          begin
            var Choice := TComboBox(AForm.Components[Index]);
            Listed := Format('%d %s', [Choice.Items.Count, Choice.Text]);
          end;
      end);
    Pump;
    Check('theme: options page', (Listed = '4 Test Copy') and (Shell.Options.Theme = 'Test Copy'), Listed);
  finally
    Themes.Store.Folder := FolderBefore;
    Shell.Options.Theme := ThemeBefore;
    Shell.Options.LightTheme := LightBefore;
    Shell.Options.DarkTheme := DarkBefore;
    ChangeLanguage(LanguageBefore);
    Shell.Settings.ApplyOptions;
    Pump;
    RemoveTree(Work);
  end;
  Check('theme: as it was', (Vcl.Themes.Theme('bg') = BackBefore) and (Vcl.Themes.Theme('syntax.keyword') = CodeBefore) and
    (Vcl.Themes.IsDarkTheme = DarkSchemeBefore) and (CurrentLangCode = LanguageBefore) and (Shell.Options.Theme = ThemeBefore), ThemeBefore);
end;

{ Tools > Language Editor: a language made, translated by the API and in the window, checked, kept, shown by the running
  IDE and left again; the user's own languages are not touched (a folder of the run's) }
procedure TestLanguageEditor;

  function Answer(const AId, AArguments: string): string;
  begin
    Result := ExecuteCommand(AId, AArguments);
  end;

  function Failure(const AId, AArguments: string): string;
  begin
    Result := '';
    try
      ExecuteCommand(AId, AArguments);
    except
      on E: Exception do
        Result := E.Message;
    end;
  end;

  { the window's picture as it is and in the dark theme (out: <name>.bmp, <name>-dark.bmp) }
  procedure ShootInThemes(ADialog: Vcl.WinForms.TWinForm; const AName: string);
  begin
    var Pictures := ExtractFilePath(ExpandFileName(ParamStr(1))) + AName;
    ADialog.SaveScreenshot(Pictures + '.bmp');
    var ThemeBefore := Shell.Options.Theme;
    Shell.Options.Theme := 'dark';
    Shell.ApplyColorScheme;
    Pump;
    ADialog.SaveScreenshot(Pictures + '-dark.bmp');
    Shell.Options.Theme := ThemeBefore;
    Shell.ApplyColorScheme;
    Pump;
  end;

const
  { file.open's caption, a text with a placeholder, one without a translation }
  MenuKey = 'IdeMenus.SCmdFile';
  FormatKey = 'IdeStrings.SAskSave';
  LeftKey = 'IdeStrings.SOptionsLanguage';
begin
  var Work := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'languages');
  RemoveTree(Work);
  var LanguagesBefore := LanguageFolder;
  var CodeBefore := CurrentLangCode;
  var OptionBefore := Shell.Options.Language;
  var ThemeBefore := Shell.Options.Theme;
  var CaptionBefore := Shell.Menu.Items[0].Caption;
  { (the user may have a language of that code) }
  var CommandBefore := Assigned(FindCommand('tools.language.eo'));
  UseLanguageFolder(Work);
  try
    { a language: made once, under a code that is one }
    Answer('translation.create', '{"code":"eo","name":"Esperanto"}');
    var Refused := (Failure('translation.create', '{"code":"eo"}') <> '') and (Failure('translation.create', '{"code":"a b"}') <> '') and
      (Failure('translation.create', '{"code":"con"}') <> '') and (Failure('translation.texts', '{"language":"fr"}') <> '');
    var Listed := Answer('translation.languages', '{}');
    Check('language editor: create', Refused and FileExists(LanguageFileOf('eo')) and Listed.Contains('Esperanto') and
      Listed.Contains('"ko"') and Listed.Contains('"en"') and Assigned(FindCommand('tools.language.eo')), Listed);
    var Chosen := string.Join(' ', [LanguageForLocale('ko-KR'), LanguageForLocale('tr-TR'), LanguageForLocale('pt-PT'),
      LanguageForLocale('es-MX'), LanguageForLocale('ja-JP'), LanguageForLocale('pl-PL'), LanguageForLocale('ru-RU'), LanguageForLocale('zh-CN'),
      LanguageForLocale('zh-TW'), LanguageForLocale('kok-IN'), LanguageForLocale('')]);
    Check('language: for the Windows language', Chosen = 'ko tr pt-br es ja pl ru zh-cn zh-cn en en', Chosen);

    { the untranslated texts in batches, with their originals }
    var Batch := ParseJsonObject(Answer('translation.texts', '{"language":"eo","part":"menus","limit":5}'));
    try
      var First := Batch.A['texts'].O[0];
      Check('language editor: untranslated', (Batch.A['texts'].Count = 5) and (Batch.I['count'] > 300) and (First.S['korean'] <> '') and
        (First.S['english'] <> '') and (First.S['text'] = ''), Batch.ToJSON);
    finally
      Batch.Free;
    end;

    { what is wrong with a translation }
    var Problems := '';
    for var Problem in LanguageProblemsOf('%s 를 %d번', '%s, %d times', '%d %s') do
      Problems := Problems + LanguageProblemNames[Problem] + ' ';
    var ChecksOk := (Problems = 'placeholders ') and (LanguageProblemsOf('%s 를 %d번', '', '%1:d %0:s') = []) and
      (LanguageProblemsOf('%d%%', '', '%d%') = [lbPlaceholders]) and (LanguageProblemsOf('100%', '', '100 %') = []) and
      (LanguageProblemsOf('가' + sLineBreak + '나', '', 'a b') = [lbLineBreaks]) and (LanguageProblemsOf('가', '', 'a ') = [lbSpaces]) and
      (LanguageProblemsOf('열기(&O)', '&Open', 'x') = [lbAccessKey]) and (LanguageProblemsOf('열기(&O)', '&Open', '&x&y') = [lbAccessKey]) and
      (LanguageProblemsOf('열기(&O)', '&Open', 'x(&O) && y') = []) and (LanguageProblemsOf('가', '', 'R & D') = []);
    Check('language editor: checks', ChecksOk, Problems);

    { set by the API: kept at once, the wrong placeholder told }
    var Told := Answer('translation.setTexts', '{"language":"eo","texts":{"' + MenuKey + '":"ファイル(&F)","' + FormatKey +
      '":"%d を保存しますか?","No.Such":"x"}}');
    Check('language editor: a wrong placeholder', Told.Contains('"placeholders"') and Told.Contains('"No.Such"') and
      Answer('translation.check', '{"language":"eo"}').Contains(FormatKey), Told);

    { the glossary: a word asked for, a text and the IDE's own Korean checked }
    Told := Answer('terms.find', '{"word":"type"}');
    Check('terms: find', Told.Contains('"타입"'), Told);
    Told := Answer('terms.check', '{"text":"형을 고르십시오","english":"Choose the type"}');
    Check('terms: check', Told.Contains('"found":"형"') and Told.Contains('"sure":true') and
      Answer('terms.check', '{"text":"타입을 고르십시오","english":"Choose the type"}').Contains('"findings":[]'), Told);
    Told := Answer('translation.check', '{"language":"ko"}');
    Check('terms: the IDE''s Korean', not Told.Contains('"terms"'), Copy(Told, 1, 600));

    { a marked word's quick fixes: this line, then the project }
    var TermsFolder := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'terms-check');
    ForceDirectories(TermsFolder);
    var TermsFile := TPath.Combine(TermsFolder, 'Texts.pas');
    var TermsGlossary := TPath.Combine(TermsFolder, 'terms.ko.json');
    TFile.WriteAllText(TermsGlossary, '{"terms": [{"use": "단어", "avoid": ["낱말"]}]}', TEncoding.UTF8); // lumi:ignore LUMI4100
    TFile.WriteAllText(TermsFile, string.Join(sLineBreak, ['unit Texts;', 'interface', 'resourcestring', '  SOne = ''낱말'';', // lumi:ignore LUMI4100
      '  STwo = ''낱말을'';', 'implementation', 'end.', '']), TEncoding.UTF8); // lumi:ignore LUMI4100
    var TermsEditor := Shell.OpenFile(TermsFile);
    Shell.Diagnostics.QuickCheck(TermsEditor, TermsFile);
    var TermsSeen := '';
    for var Round := 1 to 2 do
    begin
      var TermsFixes := TermsEditor.LineMarkerFixes(2 + Round);
      TermsSeen := TermsSeen + IntToStr(Length(TermsFixes)) + ',';
      { the last three: the project, the user, this line }
      if Length(TermsFixes) >= 4 then
        Shell.Diagnostics.ApplyEditorFix(TermsEditor, TermsFixes[High(TermsFixes) - (if Round = 1 then 0 else 2)]);
      Shell.Diagnostics.QuickCheck(TermsEditor, TermsFile);
      TermsSeen := TermsSeen + IntToStr(Length(TermsEditor.LineMarkerFixes(2 + Round))) + ';';
    end;
    var TermsLine := TermsEditor.Lines[3];
    var TermsKept := TFile.ReadAllText(TermsGlossary, TEncoding.UTF8);
    TermsEditor.SaveToFile(TermsFile);
    ExecuteCommand('file.close');
    TDirectory.Delete(TermsFolder, True);
    Check('terms: words not to check', (TermsSeen = '5,0;4,0;') and TermsLine.EndsWith('// lumi:ignore LUMI4100') and
      TermsKept.Contains('"ignore"') and TermsKept.Contains('"단어"'), TermsSeen + ' ' + TermsLine + ' ' + TermsKept);

    { the phrases: asked for, and one put in a source from the window }
    Told := Answer('phrases.find', '{"words":"delete.confirm","tone":"friendly"}');
    Check('phrases: find', Told.Contains('삭제할까요?') and Told.Contains('JosaBind('), Copy(Told, 1, 300));
    ForceDirectories(TermsFolder);
    TFile.WriteAllText(TermsFile, string.Join(sLineBreak, ['unit Texts;', 'interface', 'implementation', '']), TEncoding.UTF8);
    TermsEditor := Shell.OpenFile(TermsFile);
    TermsEditor.TextPosition := GetPosition(1, 3);
    var Phrases := TPhraseWindow.Create(Shell);
    try
      Phrases.Dialog.Show;
      Pump;
      ShootInThemes(Phrases.Dialog, 'phrases');
      Phrases.Search('재고 음수');
      Told := IntToStr(Length(Phrases.Shown));
      Phrases.Insert;
      TermsEditor.Text := TermsEditor.Text + sLineBreak;
      TermsEditor.TextPosition := GetPosition(1, TermsEditor.Lines.Count - 1);
      Phrases.Search('delete.confirm');
      Told := Told + ' ' + IntToStr(Length(Phrases.Shown));
      Phrases.Insert;
    finally
      Phrases.Free;
    end;
    Told := Told + ' ' + TermsEditor.Text;
    TermsEditor.SaveToFile(TermsFile);
    ExecuteCommand('file.close');
    TDirectory.Delete(TermsFolder, True);
    Check('phrases: put in a source', Told.StartsWith('1 3 ') and Told.Contains('System.Hangul;') and
      Told.Contains('JosaBind(''{name}{을|를} 삭제하시겠습니까?'', [''name'', AName])') and
      Told.Contains('JosaBind(''{name}의 재고가 음수가 됩니다. 계속하시겠습니까?'', [''name'', AName])'), Told);

    { the terms' tab: one added over lumi's, changed, taken out; a word not checked, listed and taken out }
    ForceDirectories(TermsFolder);
    var HadFolder := Shell.FFolder;
    Shell.FFolder := TermsFolder;
    Phrases := TPhraseWindow.Create(Shell, True);
    try
      Phrases.Dialog.Show;
      Pump;
      ShootInThemes(Phrases.Dialog, 'glossary');
      Told := BoolToStr(Length(Phrases.Terms.Rows) > 50, True);
      var OwnTerm := Default(TTermEntry);
      OwnTerm.Use := '거래처';
      OwnTerm.English := ['component'];
      OwnTerm.Avoid := ['고객사'];
      Phrases.Terms.ChangeEntry(Default(TTermEntry), OwnTerm);
      Phrases.Terms.ShowKind(0, 'component');
      Told := Told + ' ' + Phrases.Terms.Rows[0].Entry.Use + ':' + Phrases.Terms.Rows[0].Entry.Layer;
      var OtherTerm := OwnTerm;
      OtherTerm.Note := '바꿈';
      Phrases.Terms.ChangeEntry(OwnTerm, OtherTerm);
      Phrases.Terms.ShowKind(1, '');
      Told := Told + ' ' + IntToStr(Length(Phrases.Terms.Rows)) + Phrases.Terms.Rows[0].Entry.Note;
      Phrases.Terms.ChangeEntry(OtherTerm, Default(TTermEntry));
      Told := Told + ' ' + IntToStr(Length(Phrases.Terms.Rows));
      { their dialogs, closed without OK: nothing changes }
      var Boxes := '';
      var Look: TProc<Vcl.Base.Forms.TForm> := procedure(ADialog: Vcl.Base.Forms.TForm)
        begin
          for var I := 0 to ADialog.ControlCount - 1 do
            if ADialog.Controls[I] is TEdit then
              Boxes := Boxes + TEdit(ADialog.Controls[I]).Text + '/';
        end;
      Phrases.Terms.ShowKind(0, 'dataset');
      ShootDialog('glossary-term', procedure begin Phrases.Terms.Edit; end, Look);
      Phrases.Terms.ShowKind(2, '');
      ShootDialog('glossary-ignored', procedure begin Phrases.Terms.Add; end, Look);
      Phrases.Terms.ShowKind(1, '');
      Told := Told + ' ' + Boxes + IntToStr(Length(Phrases.Terms.Rows));
      Phrases.Terms.ChangeIgnoredWord('단어', '', True, False);
      Phrases.Terms.ShowKind(2, '단어');
      Told := Told + ' ' + IntToStr(Length(Phrases.Terms.Rows));
      Phrases.Terms.ChangeIgnoredWord('단어', '', True, True);
      Told := Told + ' ' + IntToStr(Length(Phrases.Terms.Rows));
    finally
      Phrases.Free;
      Shell.FFolder := HadFolder;
    end;
    TDirectory.Delete(TermsFolder, True);
    Check('glossary: the project''s words', Told = 'True 거래처: 1바꿈 0 데이터셋/dataset, data set//데이터 집합, 데이터 세트, 자료 집합////0 1 0', Told);

    { two items of one menu with one access key }
    Told := Answer('translation.setTexts', '{"language":"eo","texts":{"IdeMenus.SCmdEdit":"編集(&F)"}}');
    Check('language editor: an access key twice', Told.Contains('"accessKeyTwice"'), Told);
    Answer('translation.setTexts', '{"language":"eo","texts":{"IdeMenus.SCmdEdit":"編集(&E)"}}');

    { the running IDE in it: the translated, else the English - for the wrong one too }
    Answer('translation.apply', '{"language":"eo"}');
    Pump;
    Check('language editor: applied', (CurrentLangCode = 'eo') and Shell.Menu.Items[0].Caption.Contains('ファイル') and
      (SRes(@SAskSave, ['X']) = 'Save changes to X?') and (SRes(@SOptionsLanguage) = 'Language'),
      Shell.Menu.Items[0].Caption + ' | ' + SRes(@SAskSave, ['X']) + ' | ' + SRes(@SOptionsLanguage));

    { the help: in the IDE's language, in English when it has none of it }
    var HelpFolder := TPath.Combine(Work, 'site') + '\';
    ForceDirectories(HelpFolder + 'en');
    ForceDirectories(HelpFolder + 'eo');
    var HelpWithout := HelpLanguage(HelpFolder);
    TFile.WriteAllText(HelpFolder + 'eo\index.html', '');
    Check('help: the language', (HelpWithout = 'en') and (HelpLanguage(HelpFolder) = 'eo'), HelpWithout + ' ' + HelpLanguage(HelpFolder));

    var HelpCommand := CommandForShortcut('F1');
    Check('help: F1 on the menu item', Assigned(HelpCommand) and (HelpCommand.Name = 'help.documents'),
      if Assigned(HelpCommand) then HelpCommand.Name else '');

    { the window: the same texts, a translation typed in the box, saved }
    ExecuteCommand('tools.languageEditor');
    Pump;
    var Editor := Shell.LanguageEditor;
    var Opened := Assigned(Editor.Window) and Editor.Window.Visible and (Editor.Texts.Code = 'eo') and
      (Length(Editor.Shown) = Editor.Texts.Count) and (Editor.Grid.RowCount = Editor.Texts.Count);
    var Started := GetTickCount64;
    for var Search in ['s', 'sa', 'sav', ''] do
      Editor.SearchFor(Search);
    var SearchTime := GetTickCount64 - Started;
    { down in the list: that text in the boxes below }
    Editor.Grid.SetFocus;
    Editor.ChooseRow(0);
    SendMessage(Editor.Window.Handle, WM_KEYDOWN, VK_DOWN, $00000001);
    Pump;
    var Below := TMemo(Editor.Window.FindComponent('KoreanText')).Lines[0];
    Check('language editor: a row chosen', (Editor.Grid.Row = 1) and Editor.Texts[Editor.Shown[1]].Korean.StartsWith(Below) and (Below <> ''),
      IntToStr(Editor.Grid.Row) + ' ' + Below);

    { typed in the list, Enter: kept, and the next row in the boxes }
    Editor.Grid.Col := 3;
    Editor.Grid.EditorMode := True;
    for var Letter in 'abc' do
      SendMessage(Editor.Window.Handle, WM_CHAR, WPARAM(Ord(Letter)), 1);
    SendMessage(Editor.Window.Handle, WM_KEYDOWN, VK_RETURN, $00000001);
    Pump;
    Below := TMemo(Editor.Window.FindComponent('KoreanText')).Lines[0];
    Check('language editor: typed in the list', (Editor.Texts[Editor.Shown[1]].Text = 'abc') and (Editor.Grid.Row = 2) and
      Editor.Texts[Editor.Shown[2]].Korean.StartsWith(Below) and (Below <> ''), Editor.Texts[Editor.Shown[1]].Text + ' ' +
      IntToStr(Editor.Grid.Row) + ' ' + Below);
    Editor.Texts.SetText(Editor.Texts[Editor.Shown[1]].Key, '');
    Editor.SearchFor(LeftKey);
    Editor.TypeTranslation('言語');
    var Typed := Editor.Texts.Modified and (Editor.Texts[Editor.Shown[0]].Text = '言語');
    ExecuteCommand('translation.setTexts', '{"language":"eo","texts":{"IdeMenus.SCmdView":"表示(&V)"}}');
    var Followed := Editor.Texts.Modified and (Editor.Texts[Editor.Texts.IndexOf('IdeMenus.SCmdView')].Text = '表示(&V)');
    Editor.Save;
    Check('language editor: window', Opened and Typed and Followed and not Editor.Texts.Modified, Format('%s %s %s, %d rows, 4 searches %d ms',
      [BoolToStr(Opened, True), BoolToStr(Typed, True), BoolToStr(Followed, True), Editor.Grid.RowCount, SearchTime]));

    { read again: what was kept, the wrong one with it }
    var Again := TLanguageTexts.Create('eo');
    try
      Check('language editor: kept', (Again[Again.IndexOf(LeftKey)].Text = '言語') and (Again[Again.IndexOf('IdeMenus.SCmdView')].Text = '表示(&V)') and
        (Again[Again.IndexOf(FormatKey)].Text = '%d を保存しますか?') and (Again.Title = 'Esperanto') and (Again.Translated = 5),
        IntToStr(Again.Translated) + ' ' + Again.Title);
    finally
      Again.Free;
    end;

    { given to a file and taken into another language }
    var Exported := TPath.Combine(Work, 'given.lang');
    Answer('translation.export', '{"language":"eo","path":"' + Exported.Replace('\', '/') + '"}');
    TFile.AppendAllText(Exported, 'IdeStrings.SGoneLongAgo=x' + sLineBreak, TEncoding.UTF8);
    Answer('translation.create', '{"code":"eo-xx","name":"Esperanto 2"}');
    var Taken := Answer('translation.import', '{"language":"eo-xx","path":"' + Exported.Replace('\', '/') + '"}');
    Check('language editor: export and import', Taken.Contains('"taken":6') and
      Answer('translation.check', '{"language":"eo-xx"}').Contains('"unknownKey"'), Taken);

    { the languages the IDE comes with: every text there, none with a problem }
    for var Shipped in ['ja', 'zh-cn', 'es', 'pt-br', 'tr', 'pl', 'ru'] do
    begin
      var Found := Answer('translation.check', '{"language":"' + Shipped + '"}');
      var Left := Answer('translation.texts', '{"language":"' + Shipped + '","limit":9999}');
      { (a few texts have no English yet: nothing to translate from) }
      var NoEnglish := Length(Left.Split(['"english":"",'])) - 1;
      var LeftDoc := ParseJsonObject(Left);
      try
        Check('language: ' + Shipped, Found.Contains('"problems":[]') and (LeftDoc.I['count'] = NoEnglish),
          Format('%d left, %d without English %s', [LeftDoc.I['count'], NoEnglish, Copy(Found, 1, 400)]));
      finally
        LeftDoc.Free;
      end;
    end;

    { its look, in both themes and languages }
    for var Look in ['ja light', 'zh-cn light', 'pl light', 'ru dark', 'ko light', 'en dark'] do
    begin
      Shell.Options.Theme := Look.Split([' '])[1];
      Shell.ApplyColorScheme;
      Shell.SetLanguage(Look.Split([' '])[0]);
      Editor.SearchFor('');
      for var I := 0 to High(Editor.Shown) do
        if Editor.Texts[Editor.Shown[I]].Key = FormatKey then
        begin
          Editor.ChooseRow(I - 3);
          Editor.ChooseRow(if Look.StartsWith('ko') then I else I + 1);
        end;
      Pump;
      Editor.Window.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'languageEditor-' + Look.Replace(' ', '-') + '.bmp');
      Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'language-' + Look.Replace(' ', '-') + '.bmp');
    end;
    var ViewCaptions := '';
    for var I := 0 to Shell.ViewTabs.Items.Count - 1 do
      ViewCaptions := ViewCaptions + Shell.ViewTabs.Items[I].Caption + ' ';
    Check('language: the editor''s tabs', ViewCaptions.Contains('Code'), ViewCaptions);
    Check('language editor: back', (Shell.Menu.Items[0].Caption = 'File') or Shell.Menu.Items[0].Caption.Contains('File'),
      Shell.Menu.Items[0].Caption);
    Editor.Window.Close;
    Pump;
    Check('language editor: closed', (Editor.Window = nil) and (Editor.Texts = nil), '');
  finally
    if Assigned(Shell.LanguageEditor.Window) then
      Shell.LanguageEditor.Window.Close;
    UseLanguageFolder(LanguagesBefore);
    Shell.LanguageEditor.RefreshLanguageCommands;
    Shell.Options.Theme := ThemeBefore;
    Shell.ApplyColorScheme;
    Shell.SetLanguage(CodeBefore);
    Shell.Options.Language := OptionBefore;
    Pump;
    RemoveTree(Work);
  end;
  Check('language editor: as before', (Shell.Menu.Items[0].Caption = CaptionBefore) and (Assigned(FindCommand('tools.language.eo')) = CommandBefore) and
    (CurrentLangCode = CodeBefore), Shell.Menu.Items[0].Caption);
end;

{ a new component's unit into a package that lacks its ancestor's: built, the requires completed, installed }
procedure TestComponentMenu;
begin
  var GridClass := GetClass('TGrid');
  if GridClass = nil then
  begin
    Check('component menu: a component installed', False, 'no TGrid');
    Exit;
  end;
  var Folder := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'componentmenu';
  if DirectoryExists(Folder) then
    TDirectory.Delete(Folder, True);
  ForceDirectories(Folder);
  var InstalledBefore := Length(Shell.InstalledPackages);
  var PackageFile := TPath.Combine(Shell.NewPackageIn(Folder), 'Package1.fpk');
  var UnitFile := TPath.Combine(ExtractFileDir(PackageFile), 'MenuGrid.pas');
  Shell.WriteComponentUnit(GridClass, 'TMenuGrid', 'Samples', UnitFile);
  Shell.AddUnitToPackage(PackageFile, UnitFile);
  var Done := Shell.BuildAndInstallPackage(PackageFile);
  { why not, in the check's line }
  var Why := '';
  if not Done then
    Why := Shell.InstallDesignPackage(TPath.Combine(ExtractFileDir(PackageFile), 'out\debug\Package1.fpl'));
  var OnPalette := string.Join(',', Shell.Palette.VisibleNames).Contains('TMenuGrid');
  var Requires := TFile.ReadAllText(PackageFile);
  var Removed := True;
  for var Installed in Copy(Shell.InstalledPackages) do
    if Installed.FileName.StartsWith(Folder, True) then
      Removed := Shell.UninstallDesignPackage(Installed.FileName);
  Shell.SaveInstalledPackages;
  Check('component menu: a component installed', Done and OnPalette and Requires.Contains('vclgrid') and Removed and
    (Length(Shell.InstalledPackages) = InstalledBefore), Format('done %s (%s) palette %s removed %s'#10'%s',
    [BoolToStr(Done, True), Why, BoolToStr(OnPalette, True), BoolToStr(Removed, True), Requires]));
end;

{ a project as another tool lays it out: the program and its units in src, more in src\engine }
procedure TestProjectFolders;

  function TreeText(ANodes: TTreeNodes): string;
  begin
    Result := '';
    for var I := 0 to ANodes.Count - 1 do
      if (ANodes[I].Tag = 0) or (ANodes[I].Tag = ProjectNodeCode) then
        Result := Result + ANodes[I].Text + (if ANodes[I].Children.Count > 0 then '(' + TreeText(ANodes[I].Children) + ')' else '') + ' ';
  end;

begin
  var Folder := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'projectfolders';
  if DirectoryExists(Folder) then
    TDirectory.Delete(Folder, True);
  ForceDirectories(Folder + '\src\engine');
  ForceDirectories(Folder + '\src\other');
  TFile.WriteAllText(Folder + '\Tool.lumiproj', '{ "main": "src/Tool.fpr", "paths": ["src", "src/engine", "../elsewhere"] }');
  TFile.WriteAllText(Folder + '\src\Tool.fpr', 'program Tool;'#13#10#13#10'uses'#13#10'  MainUnit;'#13#10#13#10'begin'#13#10'end.'#13#10);
  var UnitText := function(AName: string): string
    begin
      Result := 'unit ' + AName + ';'#13#10#13#10'interface'#13#10#13#10'implementation'#13#10#13#10'end.'#13#10;
    end;
  TFile.WriteAllText(Folder + '\src\MainUnit.pas', 'unit MainUnit;'#13#10#13#10'interface'#13#10#13#10'uses'#13#10 +
    '  Classes, Vcl.Base.Forms, Vcl.Labels;'#13#10#13#10'type'#13#10'  TMainForm = class(TForm)'#13#10'  published'#13#10 +
    '    Empty: TLabel;'#13#10'  end;'#13#10#13#10'implementation'#13#10#13#10'{$R *.form}'#13#10#13#10'end.'#13#10);
  TFile.WriteAllText(Folder + '\src\MainUnit.form', 'format 1'#10#10'form MainForm: TMainForm {'#10'  Width = 400'#10 +
    '  Height = 200'#10'  Empty: TLabel {'#10'    AutoSize = false'#10'    Bounds = (40, 40, 160, 24)'#10'  }'#10'}'#10, TEncoding.UTF8);
  for var Name in ['engine\Core', 'other\Loose'] do
    TFile.WriteAllText(Folder + '\src\' + Name + '.pas', UnitText(ExtractFileName(Name)));

  var FolderBefore := Shell.FFolder;
  Shell.OpenFolder(Folder);
  try
    var AsOpened := TreeText(Shell.Tree.RootNodes);
    { made by a tool outside, in a folder of the project }
    TFile.WriteAllText(Folder + '\src\engine\Added.pas', UnitText('Added'));
    Shell.ProjectTreeDue := 0;
    Shell.WatchProjectFiles;
    var AfterAdded := TreeText(Shell.Tree.RootNodes);
    Check('project folders: the units below the project, one made outside', Shell.Tree.RootNodes[0].Children[2].Expanded and
      (AsOpened = 'Tool(' + SRes(@SProjectCodeNode) + '(src(engine(Core.pas ) MainUnit.pas(MainUnit.form ) ) ) ) ') and
      (AfterAdded = 'Tool(' + SRes(@SProjectCodeNode) + '(src(engine(Added.pas Core.pas ) MainUnit.pas(MainUnit.form ) ) ) ) ') and
      (Length(Shell.ProjectArea.ProjectUnits) = 3) and (Length(Shell.ProjectArea.ProjectForms) = 1), AsOpened + '| ' + AfterAdded);

    { the scripts it lists, under a node of their own }
    ForceDirectories(Folder + '\scripts');
    TFile.WriteAllText(Folder + '\scripts\Main.test.js', 'useForm(''TMainForm'');'#10);
    TFile.WriteAllText(Folder + '\Tool.lumiproj', '{ "main": "src/Tool.fpr", "paths": ["src", "src/engine"], "testScripts": ["scripts"] }');
    Shell.FillProjectTree;
    var ScriptsSeen := 'none';
    var Project := Shell.Tree.RootNodes[0];
    for var I := 0 to Project.Children.Count - 1 do
      if Project.Children[I].Text = SRes(@SProjectTestScriptsNode) then
        ScriptsSeen := Project.Children[I].Children[0].Text + '\' + Project.Children[I].Children[0].Children[0].Text;
    Check('project folders: the scripts of its tests', ScriptsSeen = 'scripts\Main.test.js', ScriptsSeen);

    { units in folders that are not on the project's path: the chosen one in, the other of its folder left out }
    ForceDirectories(Folder + '\src\late');
    ForceDirectories(Folder + '\out\dcu');
    for var Name in ['src\late\Wanted', 'src\late\Spare', 'out\dcu\Made'] do
      TFile.WriteAllText(Folder + '\' + Name + '.pas', UnitText(ExtractFileName(Name)));
    var Missing := string.Join('|', Shell.ProjectArea.MissingUnits(Folder)).Replace(Folder + '\src\', '');
    Shell.ProjectArea.AddMissingUnits([Folder + '\src\late\Wanted.pas']);
    var Units := string.Join('|', Shell.ProjectArea.ProjectUnits);
    Check('project folders: missing units', (Missing = 'late\Spare.pas|late\Wanted.pas|other\Loose.pas') and
      (Pos('Wanted.pas', Units) > 0) and (Pos('Spare.pas', Units) = 0) and
      (string.Join('|', Shell.ProjectArea.MissingUnits(Folder)) = Folder + '\src\other\Loose.pas'), Missing);

    { a file below the project's folder is added where it is }
    var Count := Shell.ProjectArea.AddFilesToProject([Folder + '\src\other\Loose.pas', Folder + '\src\MainUnit.pas']);
    Check('project folders: added where it is', (Count = 1) and not FileExists(Folder + '\Loose.pas') and
      not FileExists(Folder + '\MainUnit.pas') and (Pos('other(Loose.pas', TreeText(Shell.Tree.RootNodes)) > 0) and
      SameText(Shell.ProjectArea.NewFileFolder, Folder + '\src\'), Shell.ProjectArea.ReadProjectSetting(Folder, 'paths'));

    { units nothing uses: one named in the program alone, one with an initialization, one only the first uses }
    TFile.WriteAllText(Folder + '\src\Tool.fpr', 'program Tool;'#13#10#13#10'uses'#13#10'  MainUnit, Core, Added, Started;'#13#10#13#10 +
      'begin'#13#10'  TMainForm.Create(nil).Free;'#13#10'end.'#13#10);
    TFile.WriteAllText(Folder + '\src\engine\Core.pas', 'unit Core;'#13#10#13#10'interface'#13#10#13#10'uses'#13#10'  Below;'#13#10#13#10 +
      'type'#13#10'  TCore = class end;'#13#10#13#10'implementation'#13#10#13#10'end.'#13#10);
    TFile.WriteAllText(Folder + '\src\engine\Below.pas', UnitText('Below'));
    TFile.WriteAllText(Folder + '\src\engine\Started.pas', 'unit Started;'#13#10#13#10'interface'#13#10#13#10'implementation'#13#10#13#10 +
      'uses'#13#10'  Added;'#13#10#13#10'initialization'#13#10#13#10'end.'#13#10);
    var Doubtful: TArray<string>;
    var Unused := string.Join('|', Shell.ProjectArea.UnusedUnits(Doubtful)).Replace(Folder + '\src\', '');
    Shell.ProjectArea.RemoveFileFromProject(Folder + '\src\engine\Core.pas');
    Check('project folders: unused units', (Unused = 'engine\Below.pas|engine\Core.pas|engine\Started.pas|late\Wanted.pas|other\Loose.pas') and
      (string.Join('|', Doubtful) = Folder + '\src\engine\Started.pas') and FileExists(Folder + '\src\engine\Core.pas') and
      not TFile.ReadAllText(Folder + '\src\Tool.fpr').Contains('Core'), Unused);

    var Design := Shell.FormDesigner.OpenDesign(Folder + '\src\MainUnit.form');
    Pump;
    var Blank := Design.Surface.FindComponent('Empty') as Vcl.Labels.TLabel;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'projectfolders.bmp');
    var Framed := Blank.WantsDesignFrame;
    Blank.Caption := 'x';
    Check('designer: a label has a frame, with a caption too', Framed and Blank.WantsDesignFrame, '');

    { File > New > Other: the categories at the left; every item with its icon and what it is, OK and Cancel }
    var Seen := '';
    var Bare := '';
    var Buttons := 0;
    ShootDialog('newitems', procedure begin ExecuteCommand('file.new.other'); end,
      procedure(AForm: Vcl.Base.Forms.TForm)
      begin
        var Lists: TArray<TListBox> := nil;
        for var Index := 0 to AForm.ComponentCount - 1 do
          if AForm.Components[Index] is TListBox then
            Lists := Lists + [TListBox(AForm.Components[Index])]
          else if AForm.Components[Index] is Vcl.Buttons.TButton then
            Inc(Buttons);
        if Length(Lists) <> 2 then
          Exit;
        for var Index := 0 to Lists[0].Items.Count - 1 do
        begin
          { the next category by the key, as the keyboard does }
          if Index > 0 then
          begin
            var Key: Word := VK_DOWN;
            TListBoxAccess(Lists[0]).KeyDown(Key, []);
          end;
          Seen := Seen + Lists[0].Items[Index].Caption + ' ' + IntToStr(Lists[1].Items.Count) + ', ';
          for var Row := 0 to Lists[1].Items.Count - 1 do
            if (Lists[1].Items[Row].IconName = '') or (Lists[1].Items[Row].Description = '') then
              Bare := Bare + ' ' + Lists[1].Items[Row].Caption;
          AForm.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'newitems-' + IntToStr(Index) + '.bmp');
        end;
      end);
    Check('new items: categories, icons and descriptions, OK and Cancel', (Seen = Format('%s 6, %s 6, %s 7, ',
      [SRes(@SPanelProject), SRes(@SInsightFile), SRes(@SNewProjectUserTemplates)])) and (Bare = '') and (Buttons = 2), Seen + Bare);
  finally
    Shell.CloseProject;
    if FolderBefore <> '' then
      Shell.OpenFolder(FolderBefore);
  end;
end;

procedure TestProjectMenu;
begin
  var Folder := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'projectmenu';
  if DirectoryExists(Folder) then
    TDirectory.Delete(Folder, True);
  ForceDirectories(Folder + '\out\archive');
  ForceDirectories(Folder + '\out\dcu');
  TFile.WriteAllText(Folder + '\Menu.lumiproj', '{ "main": "Menu.fpr", "paths": ["."] }');
  TFile.WriteAllText(Folder + '\Menu.fpr', 'program Menu;'#13#10#13#10'uses'#13#10'  MenuText;'#13#10#13#10'begin'#13#10'end.'#13#10);
  TFile.WriteAllText(Folder + '\MenuText.pas', 'unit MenuText;'#13#10#13#10'interface'#13#10#13#10'resourcestring'#13#10 +
    '  SLong = ''one; '' +'#13#10'    ''two''#13#10''three'';'#13#10'  SNext = ''it''''s'';'#13#10#13#10'implementation'#13#10#13#10'end.'#13#10);
  for var FileName in ['out\archive\kept.zip', 'out\dcu\Menu.ppu', 'out\Menu.exe'] do
    TFile.WriteAllText(Folder + '\' + FileName, 'x');

  var FolderBefore := Shell.FFolder;
  Shell.FFolder := Folder;
  try
    Shell.ProjectArea.CleanProject(False);
    Check('project menu: clean keeps the archives', FileExists(Folder + '\out\archive\kept.zip') and
      not FileExists(Folder + '\out\Menu.exe') and not DirectoryExists(Folder + '\out\dcu'), Folder);

    var NoneYet := Shell.ContextOf('languages');
    Shell.ProjectArea.UpdateProjectLanguages;
    var NothingMade := not FileExists(Folder + '\ProjectLanguages.pas');
    ForceDirectories(Folder + '\data\lang\en');
    var Strings := '';
    for var Item in Shell.ProjectArea.ProjectResourceStrings do
      Strings := Strings + Item.Name + '=' + Item.Text + '|';
    Check('project menu: languages', not NoneYet and NothingMade and Shell.ContextOf('languages') and
      (Strings = 'SLong=one; two\nthree|SNext=it''s|'), Strings);
  finally
    Shell.FFolder := FolderBefore;
  end;

  var Dialog := Shell.ModalDialog('Default', dsSmall);
  try
    var Name := Vcl.Edit.TEdit.Create(Dialog);
    Name.Parent := Dialog;
    var Ok := Vcl.Buttons.TButton.Create(Dialog);
    Ok.Parent := Dialog;
    Ok.Default := True;
    var Cancel := Vcl.Buttons.TButton.Create(Dialog);
    Cancel.Parent := Dialog;
    Dialog.ActiveControl := Name;
    var InBox := TPictured(Ok).TakesEnter and not TPictured(Cancel).TakesEnter;
    Dialog.ActiveControl := Cancel;
    var OnCancel := not TPictured(Ok).TakesEnter and TPictured(Cancel).TakesEnter;
    Dialog.ActiveControl := Ok;
    var OnOk := TPictured(Ok).TakesEnter and not TPictured(Cancel).TakesEnter;
    Check('default button: one dotted frame', InBox and OnCancel and OnOk,
      Format('box %s cancel %s ok %s', [BoolToStr(InBox, True), BoolToStr(OnCancel, True), BoolToStr(OnOk, True)]));
  finally
    Dialog.Free;
  end;
end;

{ the editor's commands on Shapes.pas: selection, templates, macros, fixes, toggles, comparing, strings, messages }
procedure TestEditorCommands(AEditor: TCodeEditor);
begin
  { the closing characters: put in by themselves, typed over, one put in inside another; one that was there is not }
  AEditor.SetFocus;
  var Closed := '';
  for var Typed in ['Show(''a'');', 'A[Get(B[1])] := '''';', 'X := ''it''''s'';', '(a)b)'] do
  begin
    AEditor.Text := '';
    TypeKeys(Typed);
    if AEditor.Text.Trim <> Typed then
      Closed := Closed + Typed + ' -> ' + AEditor.Text.Trim + ' | ';
  end;
  AEditor.Text := 'F(a)';
  AEditor.TextPosition := GetPosition(4, 0);
  TypeKeys(')');
  Check('editor: a closing character typed over the one put in', (Closed = '') and (AEditor.Text.Trim = 'F(a))'),
    Closed + AEditor.Text.Trim);
  AEditor.Text := ShapesText;
  Pump;
  { Edit menu on the editor: select all, copy, undo through the commands }
  AEditor.SetFocus;
  ExecuteCommand('edit.selectAll');
  var AllSelected := AEditor.SelectionAvailable and (Length(AEditor.SelectedText) >= Length(Trim(AEditor.Text)));
  ExecuteCommand('edit.delete');
  var Emptied := Trim(AEditor.Text) = '';
  ExecuteCommand('edit.undo');
  Check('edit commands', AllSelected and Emptied and (Pos('TShape', AEditor.Text) > 0), Format('selected=%s emptied=%s', [BoolToStr(AllSelected, True), BoolToStr(Emptied, True)]));
  { surround: Shapes' first two lines in try..finally (one undo step back), a line duplicated }
  var SurroundBefore := AEditor.Text;
  AEditor.SelectionStartPosition := GetPosition(1, 0);
  AEditor.SelectionEndPosition := GetPosition(1, 2);
  var Surrounded := Shell.SurroundWith(AEditor, 'finally');
  var SurroundText := AEditor.Lines[0] + '|' + AEditor.Lines[1] + '|' + AEditor.Lines[3] + '|' + AEditor.Lines[5];
  AEditor.ExecuteCommand(TKeyCommands.Undo, #0, nil);
  var SurroundUndone := AEditor.Text = SurroundBefore;
  AEditor.TextPosition := GetPosition(1, 0);
  var Duplicated := Shell.DuplicateLine(AEditor) and (AEditor.Lines[1] = AEditor.Lines[0]);
  AEditor.ExecuteCommand(TKeyCommands.Undo, #0, nil);
  Check('surround and duplicate', Surrounded and SurroundText.StartsWith('try|  ') and (Pos('|finally|end;', SurroundText) > 0) and
    SurroundUndone and Duplicated and (AEditor.Text = SurroundBefore), SurroundText);
  { an IFDEF directive around the caret's line (not indented in), a $SELECTION$ template by its name; each one undo step }
  AEditor.SelectionStartPosition := GetPosition(1, 0);
  AEditor.SelectionEndPosition := GetPosition(1, 0);
  AEditor.TextPosition := GetPosition(1, 0);
  var FirstLine := AEditor.Lines[0];
  var IfdefDone := Shell.SurroundWith(AEditor, 'ifdef');
  var IfdefText := AEditor.Lines[0] + '|' + AEditor.Lines[1] + '|' + AEditor.Lines[2];
  AEditor.ExecuteCommand(TKeyCommands.Undo, #0, nil);
  var IfdefUndone := AEditor.Text = SurroundBefore;
  AEditor.TextPosition := GetPosition(1, 0);
  var TemplateDone := Shell.SurroundWithTemplate(AEditor, 'ifdefs');
  var SurroundTemplateText := AEditor.Lines[0] + '|' + AEditor.Lines[1] + '|' + AEditor.Lines[2];
  { a template is a snippet (its places to fill): the text put back as it was }
  AEditor.Text := SurroundBefore;
  Check('surround with {$IFDEF} and with a template', IfdefDone and (IfdefText = '{$IFDEF }|' + FirstLine + '|{$ENDIF}') and
    TemplateDone and (SurroundTemplateText = '{$IFDEF }|' + FirstLine + '|{$ENDIF}') and IfdefUndone,
    IfdefText + ' // ' + SurroundTemplateText);
  { flow control: Exit and raise red and bold, another name not }
  var FlowColor: System.UITypes.TColor := 0;
  var FlowStyles: TFontStyles := [];
  var FlowUnderline: TTextEditorUnderline := ulNone;
  var FlowUnderlineColor: System.UITypes.TColor := 0;
  var FlowBack: System.UITypes.TColor := $FFFFFF;
  Shell.EditorTokenColor(AEditor, 'Exit', 0, 1, FlowColor, FlowBack, FlowStyles, FlowUnderline, FlowUnderlineColor);
  var ExitBold := TFontStyle.fsBold in FlowStyles;
  FlowStyles := [];
  Shell.EditorTokenColor(AEditor, 'Exited', 0, 1, FlowColor, FlowBack, FlowStyles, FlowUnderline, FlowUnderlineColor);
  var ExitedBold := TFontStyle.fsBold in FlowStyles;
  { yield as a keyword and as a name }
  var WordsBefore := AEditor.Text;
  var KeywordSeen := '';
  for var Line in ['yield 1;', 'Regex.Match(S);'] do
  begin
    AEditor.Text := Line;
    FlowColor := System.UITypes.TColor($123456);
    var Word := if Line.StartsWith('yield') then 'yield' else 'Match';
    Shell.EditorTokenColor(AEditor, Word, 0, Pos(Word, Line), FlowColor, FlowBack, FlowStyles, FlowUnderline, FlowUnderlineColor);
    KeywordSeen := KeywordSeen + Ord(FlowColor = AEditor.Colors.EditorReservedWordForeground).ToString;
  end;
  AEditor.Text := WordsBefore;
  Check('editor: yield and match in the color of keywords', KeywordSeen = '10', KeywordSeen);
  Check('editor: flow control words marked', ExitBold and not ExitedBold, '');
  { a keystroke macro: "ab" recorded, played once more at the line's start - "abab" }
  var MacroBefore := AEditor.Text;
  AEditor.TextPosition := GetPosition(1, 0);
  AEditor.MacroRecordToggle;
  { (keys go through the command processor - its handlers record them) }
  AEditor.CommandProcessor(TKeyCommands.Char, 'a', nil);
  AEditor.CommandProcessor(TKeyCommands.Char, 'b', nil);
  AEditor.MacroRecordToggle;
  AEditor.MacroPlay;
  var MacroLine := AEditor.Lines[0];
  AEditor.Text := MacroBefore;
  Check('keystroke macro', MacroLine.StartsWith('abab'), MacroLine);
  { quick fixes: TStringList in a unit without Classes - its unit offered, and the declarations }
  var FixBefore := AEditor.Text;
  AEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'procedure Go;' +
    sLineBreak + 'begin' + sLineBreak + '  List := TStringList.Create;' + sLineBreak + 'end;' + sLineBreak + 'end.';
  AEditor.TextPosition := GetPosition(12, 5);
  var Fixes := string.Join(',', Shell.Diagnostics.QuickFixes(AEditor));
  Shell.Diagnostics.ApplyQuickFix(AEditor, 'uses:Classes');
  var FixedText := AEditor.Text;
  AEditor.Text := FixBefore;
  Check('quick fixes', (Pos('uses:Classes', Fixes) > 0) and (Pos('var', Fixes) > 0) and (Pos('Classes', FixedText) > 0) and
    (Pos('uses', FixedText) > 0), Fixes + ' / ' + FixedText.Replace(sLineBreak, ' | '));
  { Ctrl+/: the line commented, again: as it was (the editor's own command) }
  AEditor.TextPosition := GetPosition(1, 0);
  var LineBeforeComment := AEditor.Lines[0];
  AEditor.ExecuteCommand(TKeyCommands.LineComment, #0, nil);
  var Commented := AEditor.Lines[0];
  { (the caret goes on to the next line, as editors do) }
  AEditor.TextPosition := GetPosition(1, 0);
  AEditor.ExecuteCommand(TKeyCommands.LineComment, #0, nil);
  Check('toggle comment', Commented.TrimLeft.StartsWith('//') and (AEditor.Lines[0] = LineBeforeComment),
    Commented + ' / ' + AEditor.Lines[0]);
  { Delphi's Ctrl+K N / Ctrl+K O: bound, and the selection upper then lower case (undone after) }
  var UpperAt := AEditor.KeyCommands.FindKeyCodes(Ord('K'), [ssCtrl], Ord('N'), []);
  var LowerAt := AEditor.KeyCommands.FindKeyCodes(Ord('K'), [ssCtrl], Ord('O'), []);
  var CaseBound := (UpperAt >= 0) and (AEditor.KeyCommands[UpperAt].Command = TKeyCommands.UpperCase) and
    (LowerAt >= 0) and (AEditor.KeyCommands[LowerAt].Command = TKeyCommands.LowerCase);
  var CaseLine := AEditor.Lines[0];
  AEditor.SelectionStartPosition := GetPosition(1, 0);
  AEditor.SelectionEndPosition := GetPosition(Length(CaseLine) + 1, 0);
  AEditor.ExecuteCommand(TKeyCommands.UpperCase, #0, nil);
  var UpperLine := AEditor.Lines[0];
  AEditor.ExecuteCommand(TKeyCommands.Undo, #0, nil);
  Check('editor: Ctrl+K N / Ctrl+K O', CaseBound and (UpperLine = AnsiUpperCase(CaseLine)) and (AEditor.Lines[0] = CaseLine),
    UpperLine + ' / ' + AEditor.Lines[0]);
  { Toggle Case: the selection's letters swapped (undone after) }
  var ToggleLine := AEditor.Lines[0];
  AEditor.SelectionStartPosition := GetPosition(1, 0);
  AEditor.SelectionEndPosition := GetPosition(5, 0);
  var ToggledOk := Shell.ActiveEditor = AEditor;
  if ToggledOk then
  begin
    Shell.ToggleCaseCommand;
    ToggledOk := AEditor.Lines[0] = AnsiUpperCase(Copy(ToggleLine, 1, 4)) + Copy(ToggleLine, 5, MaxInt);
    AEditor.ExecuteCommand(TKeyCommands.Undo, #0, nil);
  end;
  Check('editor: toggle case', ToggledOk and (AEditor.Lines[0] = ToggleLine), AEditor.Lines[0]);

  { the key commands by name (the API's): a range upper-cased, a line commented and back }
  var ShapesPath := Shell.ModuleApi.PathOf(AEditor);
  var PathJson := '"path":' + JsonValueText(ShapesPath);
  var NamedLine := AEditor.Lines[0];
  ExecuteCommand('editor.case.upper', '{' + PathJson + ',"startLine":1,"startColumn":1,"endLine":1,"endColumn":5}');
  var NamedUpper := AEditor.Lines[0];
  AEditor.ExecuteCommand(TKeyCommands.Undo, #0, nil);
  ExecuteCommand('editor.comment.line', '{' + PathJson + ',"line":1}');
  var NamedComment := AEditor.Lines[0];
  ExecuteCommand('editor.comment.line', '{' + PathJson + ',"line":1}');
  Check('editor: key commands by name', (NamedUpper = AnsiUpperCase(Copy(NamedLine, 1, 4)) + Copy(NamedLine, 5, MaxInt)) and
    NamedComment.TrimLeft.StartsWith('//') and (AEditor.Lines[0] = NamedLine),
    NamedUpper + ' / ' + NamedComment + ' / ' + AEditor.Lines[0]);

  { Align Lines: := in one column, then : after the names (one undo step each) }
  var AlignBefore := AEditor.Text;
  AEditor.Text := 'begin' + sLineBreak + '  A := 1;' + sLineBreak + '  Count := 2;' + sLineBreak + '  Xy := 3;' +
    sLineBreak + 'end;' + sLineBreak + 'var' + sLineBreak + '  A: Integer;' + sLineBreak + '  Total: string;';
  var AlignResult := ExecuteCommand('editor.alignLines', '{' + PathJson + ',"line":3}');
  var AssignLines := AEditor.Lines[1] + '|' + AEditor.Lines[2] + '|' + AEditor.Lines[3];
  ExecuteCommand('editor.alignLines', '{' + PathJson + ',"line":8}');
  var ColonLines := AEditor.Lines[6] + '|' + AEditor.Lines[7];
  Check('editor: align lines', (AssignLines = '  A     := 1;|  Count := 2;|  Xy    := 3;') and
    (ColonLines = '  A:     Integer;|  Total: string;') and AlignResult.Contains('"aligned":2'),
    AlignResult + ' / ' + AssignLines + ' / ' + ColonLines);

  { Swap Assignment: two lines turned round, the comment kept, a line without := left; Copy as HTML: the text in it }
  AEditor.Text := 'begin' + sLineBreak + '  A := B; // keep' + sLineBreak + '  X.Y := Z(1);' + sLineBreak + '  Go;' +
    sLineBreak + 'end;';
  AEditor.SelectionStartPosition := GetPosition(1, 1);
  AEditor.SelectionEndPosition := GetPosition(1, 4);
  var SwapResult := ExecuteCommand('editor.swapAssignment', '{' + PathJson + '}');
  var SwappedLines := AEditor.Lines[1] + '|' + AEditor.Lines[2] + '|' + AEditor.Lines[3];
  AEditor.SelectionStartPosition := GetPosition(1, 0);
  AEditor.SelectionEndPosition := GetPosition(1, 0);
  var HtmlResult := ExecuteCommand('editor.copyAsHtml', '{' + PathJson + ',"clipboard":false}');
  Check('editor: swap assignment, copy as HTML', SwapResult.Contains('"swapped":2') and
    (SwappedLines = '  B := A; // keep|  Z(1) := X.Y;|  Go;') and HtmlResult.Contains('keep') and HtmlResult.Contains('<span'),
    SwapResult + ' / ' + SwappedLines + ' / ' + Copy(HtmlResult, 1, 120));

  { $WARN: a numbered warning's fix puts its line between PUSH/WARN and POP; an error has none }
  var WarnDiagnostic: TDiagnostic;
  WarnDiagnostic.FileName := ShapesPath;
  WarnDiagnostic.Line := 3;
  WarnDiagnostic.Column := 3;
  WarnDiagnostic.Severity := 'warning';
  WarnDiagnostic.Message := '(4035) Mixing signed expressions and longwords gives a 64bit result';
  WarnDiagnostic.Code := 'FPC';
  var WarnFixes := Shell.Diagnostics.WarningOffFixes(AEditor, WarnDiagnostic, 2);
  WarnDiagnostic.Severity := 'error';
  var ErrorFixes := Shell.Diagnostics.WarningOffFixes(AEditor, WarnDiagnostic, 2);
  Check('quick fix: a warning off on its line', (Length(WarnFixes) = 1) and (ErrorFixes = nil) and
    (WarnFixes[0].NewText = '  {$PUSH}{$WARN 4035 OFF}' + sLineBreak + '  Z(1) := X.Y;' + sLineBreak + '  {$POP}' + sLineBreak) and
    (WarnFixes[0].Range.StartLine = 3) and (WarnFixes[0].Range.EndLine = 4),
    if WarnFixes = nil then 'none' else WarnFixes[0].NewText);

  { Next / Previous Change: the changed block found, none past it }
  AEditor.Text := 'a' + sLineBreak + 'b' + sLineBreak + 'c' + sLineBreak + 'd' + sLineBreak + 'e' + sLineBreak + 'f';
  ExecuteCommand('editor.replaceRange', '{' + PathJson + ',"startLine":5,"startColumn":1,"endLine":5,"endColumn":2,"text":"E"}');
  var SeqBeforeNext := LastEventSeq;
  var NextFound := ExecuteCommand('editor.nextChange', '{' + PathJson + ',"line":1}');
  { a module's command (not the router's) tells action.executed too: from the menu it ran unseen }
  var NextEvents := EventsSince(SeqBeforeNext, 'action.executed');
  { the screen's context (gen-ide-menus.py's when): a code editor in front, nothing debugging - Pause and the
    designer's commands greyed (the Run menu as it opens too), Find not; a key's call (no arguments) refused, the
    open API's with its own target not }
  var RunMenu: TMenuItem := nil;
  for var Index := 0 to Shell.Menu.Items.Count - 1 do
    if Assigned(Shell.Menu.Items[Index].FindByName('run.pause')) then
      RunMenu := Shell.Menu.Items[Index];
  if Assigned(RunMenu) then
    Shell.MainMenuPopup(RunMenu);
  var PauseRefused := False;
  try
    ExecuteCommand('run.pause');
  except
    on ECommandError do
      PauseRefused := True;
  end;
  var TargetRan := ExecuteCommand('editor.goToUses', '{' + PathJson + '}') <> '';
  { the bar's top menus open even when their items are all greyed (Windows' menus) }
  var TopsEnabled := True;
  for var Index := 0 to Shell.Menu.Items.Count - 1 do
    TopsEnabled := TopsEnabled and Shell.Menu.Items[Index].Enabled;
  Check('command context', Assigned(RunMenu) and not RunMenu.FindByName('run.pause').Enabled and
    not FindCommand('run.pause').IsAvailable and not FindCommand('edit.tabOrder').IsAvailable and
    FindCommand('search.find').IsAvailable and PauseRefused and TargetRan and not RunShortcut('Ctrl+F2') and TopsEnabled,
    'menu ' + BoolToStr(Assigned(RunMenu), True) + ' refused ' + BoolToStr(PauseRefused, True));

  { an open API query (not a menu or tool command): no action.executed }
  var SeqBeforeQuery := LastEventSeq;
  ExecuteCommand('menu.items', '{"menu":"file"}');
  var QueryEvents := EventsSince(SeqBeforeQuery, 'action.executed');
  Check('module command: action.executed', NextEvents.Contains('"command":"editor.nextChange"') and
    not QueryEvents.Contains('menu.items'), NextEvents + ' / ' + QueryEvents);
  var NextNone := ExecuteCommand('editor.nextChange', '{' + PathJson + '}');
  var PreviousFound := ExecuteCommand('editor.previousChange', '{' + PathJson + ',"line":6}');
  AEditor.Text := AlignBefore;
  Check('editor: next and previous change', NextFound.Contains('"line":5') and NextFound.Contains('"found":true') and
    NextNone.Contains('"found":false') and PreviousFound.Contains('"line":5'),
    NextFound + ' / ' + NextNone + ' / ' + PreviousFound);

  { CnPack's jumps: the uses clause of the caret's section, the var section of the caret's routine; the ///
    documentation lines fold }
  var JumpBefore := AEditor.Text;
  AEditor.Text := 'unit Jumps;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak + '  A, B;' + sLineBreak +
    '/// <summary>' + sLineBreak + '/// Doc.' + sLineBreak + '/// </summary>' + sLineBreak + 'procedure P;' + sLineBreak +
    'implementation' + sLineBreak + 'uses C;' + sLineBreak + 'procedure P;' + sLineBreak + 'var' + sLineBreak +
    '  X: Integer;' + sLineBreak + '  Y: string;' + sLineBreak + 'begin' + sLineBreak + '  X := 1;' + sLineBreak +
    'end;' + sLineBreak + 'end.';
  var UsesBelow := ExecuteCommand('editor.goToUses', '{' + PathJson + ',"line":16}');
  var UsesAbove := ExecuteCommand('editor.goToUses', '{' + PathJson + ',"line":2}');
  var VarFound := ExecuteCommand('editor.goToVar', '{' + PathJson + ',"line":16}');
  var VarNone := ExecuteCommand('editor.goToVar', '{' + PathJson + ',"line":2}');
  AEditor.RescanCodeFoldingRanges;
  var DocFolded := False;
  for var RangeIndex := 0 to AEditor.AllCodeFoldingRanges.AllCount - 1 do
    if Assigned(AEditor.AllCodeFoldingRanges[RangeIndex]) and (AEditor.AllCodeFoldingRanges[RangeIndex].FromLine = 5) and
      (AEditor.AllCodeFoldingRanges[RangeIndex].ToLine = 7) then
      DocFolded := True;
  Check('editor: go to uses and var, /// folds', UsesBelow.Contains('"line":10,"column":7') and
    UsesAbove.Contains('"line":4,"column":7') and VarFound.Contains('"line":14,"column":13') and
    VarNone.Contains('"found":false') and DocFolded,
    UsesBelow + ' / ' + UsesAbove + ' / ' + VarFound + ' / ' + VarNone + $' / folded {DocFolded}');

  { a class's sections fold, each to the line before the next or the end; a lone section word (no member) none }
  AEditor.Text := 'unit Sections;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TCalcTests = class(TTestCase)' + sLineBreak + '  strict private' + sLineBreak + '    FValue: Integer;' + sLineBreak +
    '  public // the API' + sLineBreak + '  published' + sLineBreak + '    procedure TestAdd;' + sLineBreak +
    '    procedure TestWrong;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'end.';
  AEditor.RescanCodeFoldingRanges;
  var SectionFolds := '';
  for var RangeIndex := 0 to AEditor.AllCodeFoldingRanges.AllCount - 1 do
  begin
    var Range := AEditor.AllCodeFoldingRanges[RangeIndex];
    if Assigned(Range) and (Range.FromLine >= 5) and (Range.FromLine <= 8) then
      SectionFolds := SectionFolds + Format('%d-%d ', [Range.FromLine, Range.ToLine]);
  end;
  Check('editor: a class''s sections fold', Trim(SectionFolds) = '5-6 8-10', SectionFolds);

  { Copy Raw Strings / Paste Strings As: a literal expression's text and back (not through the clipboard) }
  AEditor.Text := '  S := ''it''''s'' + sLineBreak + #9''x'';';
  var RawResult := ExecuteCommand('editor.copyStringsText', '{' + PathJson +
    ',"startLine":1,"startColumn":8,"endLine":1,"endColumn":37,"clipboard":false}');
  var RawDoc := TJsonObject.Parse(RawResult) as TJsonObject;
  var RawText := RawDoc.S['text'];
  RawDoc.Free;
  AEditor.Text := '  S := ;';
  ExecuteCommand('editor.pasteAsStrings', '{' + PathJson + ',"line":1,"column":8,"text":' + JsonValueText('a''b' + sLineBreak + 'c') + '}');
  var PastedLines := AEditor.Lines[0] + '|' + AEditor.Lines[1];
  AEditor.Text := '  S := ;';
  ExecuteCommand('editor.pasteAsStrings', '{' + PathJson + ',"line":1,"column":8,"style":"multiline","text":"a\nb"}');
  var MultiText := AEditor.Text;
  { Paste JSON as Types: at the caret's line, with the word type and the uses clause it needs; one undo takes it back }
  var JsonUnit := 'unit Order;' + sLineBreak + sLineBreak + 'interface' + sLineBreak + sLineBreak + 'implementation' + sLineBreak +
    sLineBreak + 'end.';
  AEditor.Text := JsonUnit;
  ExecuteCommand('editor.pasteJsonAsTypes', '{' + PathJson + ',"line":4,"column":1,"name":"TOrder","json":' +
    JsonValueText('{"id":1,"image":{"url":null}}') + '}');
  var JsonMade := AdjustLineBreaks(AEditor.Text);
  ExecuteCommand('editor.pasteJsonAsTypes', '{' + PathJson + ',"line":16,"column":1,"name":"TRow","json":"[{\"Id\":1}]"}');
  var JsonSecond := AdjustLineBreaks(AEditor.Text);
  AEditor.DoUndo;
  AEditor.DoUndo;
  Check('editor: JSON as types', JsonMade.Contains('uses' + sLineBreak + '  System.JsonMapper;') and
    JsonMade.Contains('type' + sLineBreak + '  TOrderImage = record') and
    JsonMade.Contains('    [JsonName(''image'')] Image: TOrderImage;' + sLineBreak + '  end;' + sLineBreak + sLineBreak +
      'implementation'), JsonMade);
  Check('editor: JSON as types beside others', (JsonSecond.CountChar('=') = 3) and (Length(JsonSecond.Split([sLineBreak + 'type' +
    sLineBreak])) = 2), JsonSecond);
  Check('editor: JSON as types undone', AdjustLineBreaks(AEditor.Text) = JsonUnit, AEditor.Text);

  { Ctrl+Shift+G: a new GUID at the caret, in brackets and quotes as an interface has it }
  AEditor.Text := '  IFoo = interface';
  var GuidResult := ExecuteCommand('editor.insertGuid', '{' + PathJson + ',"line":1,"column":19}');
  var GuidLine := AEditor.Lines[0];
  var GuidKey := CommandForShortcut('Shift+Ctrl+G');

  { file compare (no window): the editor against its file on disk, then two files as a unified diff }
  AEditor.Text := JumpBefore + sLineBreak + '// compared';
  var SavedCompare := ExecuteCommand('file.compare', '{"left":' + JsonValueText(ShapesPath) + ',"show":false}');
  var CompareHighlighted := False;
  var CompareCloser := autofree TDialogCloser.Create(nil);
  CompareCloser.Title := SRes(@SFileCompare);
  CompareCloser.Picture := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'compare-syntax.bmp';
  CompareCloser.Inspect := procedure(AForm: Vcl.Base.Forms.TForm)
    begin
      for var Index := 0 to AForm.ComponentCount - 1 do
        if AForm.Components[Index] is TDiffViewer then
        begin
          var Viewer := TDiffViewer(AForm.Components[Index]);
          CompareHighlighted := Viewer.LeftEditor.Highlighter.Loaded and Viewer.RightEditor.Highlighter.Loaded and
            (Length(Viewer.LeftEditor.Highlighter.FoldSections) > 0) and
            (Length(Viewer.RightEditor.Highlighter.FoldSections) > 0);
        end;
    end;
  var CompareTimer := autofree Vcl.Timers.TTimer.Create(nil);
  CompareTimer.Interval := 100;
  CompareTimer.OnTimer := CompareCloser.Tick;
  CompareTimer.Enabled := True;
  ExecuteCommand('file.compare', '{"left":' + JsonValueText(ShapesPath) + '}');
  CompareTimer.Enabled := False;
  Check('file compare: Pascal syntax on both sides', CompareHighlighted, CompareCloser.Caption);
  var CompareOld := TPath.Combine(ExtractFilePath(ShapesPath), 'compare-old.txt');
  var CompareNew := TPath.Combine(ExtractFilePath(ShapesPath), 'compare-new.txt');
  TFile.WriteAllText(CompareOld, 'a' + sLineBreak + 'b' + sLineBreak + 'c' + sLineBreak);
  TFile.WriteAllText(CompareNew, 'a' + sLineBreak + 'B' + sLineBreak + 'c' + sLineBreak);
  var FilesCompare := ExecuteCommand('file.compare', '{"left":' + JsonValueText(CompareOld) + ',"right":' +
    JsonValueText(CompareNew) + ',"show":false}');
  var FilesDoc := TJsonObject.Parse(FilesCompare) as TJsonObject;
  var FilesDiff := FilesDoc.S['diff'];
  FilesDoc.Free;
  TFile.Delete(CompareOld);
  TFile.Delete(CompareNew);
  Check('file compare: with the saved file, two files', SavedCompare.Contains('+// compared') and
    (FilesDiff = '--- ' + CompareOld + #10 + '+++ ' + CompareNew + #10 + '@@ -1,3 +1,3 @@' + #10 + ' a' + #10 + '-b' + #10 +
    '+B' + #10 + ' c' + #10), SavedCompare.Substring(0, 300) + ' / ' + FilesDiff);
  { CnPack's Extract Strings: a declared text keeps its name, one name for a text met twice; no letter, '' and a
    local constant stay }
  AEditor.Text := 'unit Texts;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'resourcestring' + sLineBreak + '  SHello = ''Hello'';' + sLineBreak + 'procedure P;' + sLineBreak +
    'const C = ''Const text'';' + sLineBreak + 'begin' + sLineBreak + '  Say(''Hello'');' + sLineBreak +
    '  Say(''Save the file'' + '', '' + ''Save the file'');' + sLineBreak + '  Say('''');' + sLineBreak + 'end;' + sLineBreak +
    'end.';
  var StringsPreview := ExecuteCommand('refactor.extractAllStrings', '{' + PathJson + ',"preview":true}');
  var StringsDone := ExecuteCommand('refactor.extractAllStrings', '{' + PathJson + '}');
  var StringsText := AEditor.Text.Replace(#13#10, #10);
  Check('refactor: extract all strings', StringsPreview.Contains('"name":"StrSaveTheFile"') and
    StringsPreview.Contains('"declared":true') and StringsDone.Contains('"changed":3') and
    { the new one in the interface, where the languages find it }
    (StringsText = 'unit Texts;' + #10 + 'interface' + #10#10 + 'resourcestring' + #10 +
    '  StrSaveTheFile = ''Save the file'';' + #10#10 + 'implementation' + #10 + 'resourcestring' + #10 +
    '  SHello = ''Hello'';' + #10 + 'procedure P;' + #10 +
    'const C = ''Const text'';' + #10 + 'begin' + #10 + '  Say(SHello);' + #10 +
    '  Say(StrSaveTheFile + '', '' + StrSaveTheFile);' + #10 + '  Say('''');' + #10 + 'end;' + #10 + 'end.'),
    StringsDone + ' / ' + StringsText.Replace(#10, ' | '));
  AEditor.Text := JumpBefore;
  Check('editor: insert GUID (Ctrl+Shift+G)', GuidLine.StartsWith('  IFoo = interface[''{') and GuidLine.EndsWith('}'']') and
    (Length(GuidLine) = Length('  IFoo = interface') + 42) and Assigned(GuidKey) and (GuidKey.Name = 'editor.insertGuid'),
    GuidLine + ' / ' + GuidResult);
  Check('editor: copy raw strings, paste strings as', (RawText = 'it''s' + sLineBreak + #9'x') and
    (PastedLines = '  S := ''a''''b'' + sLineBreak +|       ''c'';') and
    (MultiText.Replace(#13#10, #10) = '  S := ''''''' + #10 + '    a' + #10 + '    b' + #10 + '    '''''';'),
    RawText + ' / ' + PastedLines + ' / ' + MultiText);

  { Alt+F8 / Alt+F7: the error list's rows in turn, none past the last }
  var DiagnosticsBefore := Shell.FDiagnostics;
  Shell.FDiagnostics := [];
  Shell.MessageArea.RefillErrors;
  Shell.MessageArea.Errors.SelectedIndex := -1;
  ExecuteCommand('messages.add', '{"text":"first","file":' + JsonValueText(ShapesPath) + ',"line":2,"severity":"Error"}');
  ExecuteCommand('messages.add', '{"text":"second","file":' + JsonValueText(ShapesPath) + ',"line":3,"severity":"Error"}');
  Shell.MessageArea.Errors.SelectedIndex := -1;
  var FirstMessage := ExecuteCommand('messages.next');
  var SecondMessage := ExecuteCommand('messages.next');
  var PastLast := ExecuteCommand('messages.next');
  var BackMessage := ExecuteCommand('messages.previous');
  var MessageCaret := AEditor.TextPosition.Line + 1;
  Shell.FDiagnostics := DiagnosticsBefore;
  Shell.MessageArea.RefillErrors;
  Check('messages: next and previous (Alt+F8 / Alt+F7)', FirstMessage.Contains('"message":"first"') and
    SecondMessage.Contains('"message":"second"') and PastLast.Contains('"found":false') and
    BackMessage.Contains('"message":"first"') and (MessageCaret = 2) and
    Assigned(CommandForShortcut('Alt+F8')) and (CommandForShortcut('Alt+F8').Name = 'messages.next'),
    FirstMessage + ' / ' + SecondMessage + ' / ' + PastLast + ' / ' + BackMessage + ' / caret ' + IntToStr(MessageCaret));
end;

{ Hello.pas as it builds: what the debugger stops in }
function HelloText: string;
begin
  Result := 'program Hello;' + sLineBreak + sLineBreak + 'uses' + sLineBreak + '  SysUtils, Classes;' + sLineBreak +
    sLineBreak + 'type' + sLineBreak +
    '  TPair = record Left, Right: Integer; end;' + sLineBreak + sLineBreak + 'const' + sLineBreak +
    '  Greeting = ''안녕하세요'';' + sLineBreak + sLineBreak + 'var' + sLineBreak +
    '  Pair: TPair = (Left: 1; Right: 2);' + sLineBreak + '  Lines: TStringList;' + sLineBreak + sLineBreak +
    'begin' + sLineBreak + '  Pair.Left := Pair.Left + 1;' + sLineBreak + '  Lines := TStringList.Create;' +
    sLineBreak + '  Lines.Add(''alpha'');' + sLineBreak + '  Lines.Add(''it''''s'');' + sLineBreak +
    '  try raise EAbort.Create(''ignored''); except ExitCode := 0; end;' + sLineBreak +
    '  WriteLn(Greeting);' + sLineBreak + '  Lines.Free;' + sLineBreak + 'end.' + sLineBreak;
end;

{ the program in its editor (opened when no check before did) }
function HelloEditor: TCodeEditor;
begin
  var FileName := TPath.Combine(Shell.FFolder, 'Hello.pas');
  Result := Shell.EditorForFile(FileName);
  if Result = nil then
    Result := Shell.OpenFile(FileName);
end;

{ the debugger: what it stops at, the program's log, administrator rights }
procedure TestDebuggerRules;
begin
  { the debugger's language exceptions: another's always stops, an ignored class does not (any case), none when
    not notified; the options kept }
  var ExceptionOptions := TIdeOptions.Defaults;
  ExceptionOptions.IgnoredExceptions := 'EAbort;EMine';
  var StopsRight := ExceptionStops(ExceptionOptions, '') and ExceptionStops(ExceptionOptions, 'Exception') and
    not ExceptionStops(ExceptionOptions, 'eabort') and not ExceptionStops(ExceptionOptions, 'EMine');
  ExceptionOptions.NotifyExceptions := False;
  StopsRight := StopsRight and not ExceptionStops(ExceptionOptions, 'Exception') and ExceptionStops(ExceptionOptions, '');
  var ExceptionsBack := TIdeOptions.FromJson(ExceptionOptions.ToJson);
  Check('debugger: language exceptions to stop at', StopsRight and not ExceptionsBack.NotifyExceptions and
    (ExceptionsBack.IgnoredExceptions = 'EAbort;EMine') and TIdeOptions.FromJson('{}').NotifyExceptions and
    (TIdeOptions.FromJson('{}').IgnoredExceptions = 'EAbort'), ExceptionOptions.ToJson);
  { a project's exception rules (.lumi debug.json): a class, a message pattern, both; not added twice }
  var RulesFolder := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'lumi-rules-' + IntToStr(GetCurrentProcessId));
  var ClassRule, MessageRule: TExceptionRule;
  ClassRule.ClassName := 'EConvertError';
  ClassRule.Message := '';
  MessageRule.ClassName := 'EOSError';
  MessageRule.Message := 'time(d)? ?out';
  AddExceptionRule(RulesFolder, ClassRule);
  AddExceptionRule(RulesFolder, MessageRule);
  AddExceptionRule(RulesFolder, ClassRule);
  var RuleOptions := TIdeOptions.Defaults;
  var RulesRight := not ExceptionStops(RuleOptions, 'EConvertError', 'anything', RulesFolder) and
    not ExceptionStops(RuleOptions, 'EOSError', 'the call timed out', RulesFolder) and
    ExceptionStops(RuleOptions, 'EOSError', 'access denied', RulesFolder) and
    ExceptionStops(RuleOptions, 'EConvertError', 'anything', '');
  var RuleCount := Length(ProjectExceptionRules(RulesFolder));
  TDirectory.Delete(RulesFolder, True);
  Check('debugger: the project''s exception rules', RulesRight and (RuleCount = 2), $'{RulesRight} {RuleCount}');
  { the program's log: an entry sent with TLogRelay (here, as a program run from the IDE would: LUMI_LOG_RELAY) comes
    into the Program Log and debug.log }
  var RelayEnvironment := Shell.ProgramLog.RelayEnvironment;
  var RelaySeen := False;
  if Length(RelayEnvironment) = 1 then
  begin
    SetEnvironmentVariable('LUMI_LOG_RELAY', PChar(Copy(RelayEnvironment[0], Pos('=', RelayEnvironment[0]) + 1, MaxInt)));
    TLogRelay.Install('selftest');
    try
      TLog.Instance.Log('relayed to the IDE', llWarning, 'selftest');
      for var Wait := 1 to 100 do
      begin
        Sleep(50);
        Shell.ProgramLog.TakePending;
        for var Entry in Shell.ProgramLog.Entries do
          RelaySeen := RelaySeen or (Entry.Tag = 'selftest');
        if RelaySeen then
          Break;
      end;
    finally
      TLogRelay.Uninstall;
      SetEnvironmentVariable('LUMI_LOG_RELAY', nil);
    end;
  end;
  var LogAnswer := ExecuteCommand('debug.log', '{"tag":"selftest","level":3}');
  Check('debugger: the program''s log (TLogRelay to the IDE''s pipe)', RelaySeen and
    LogAnswer.Contains('"text":"relayed to the IDE"') and (Shell.ProgramLog.Viewer.EntryCount > 0),
    string.Join(' ', RelayEnvironment) + ' / ' + LogAnswer);
  { administrator rights: the elevated debugger's way (lumidbg --elevated: its pipes, folder and environment in a
    file) without UAC (LUMI_ELEVATE_VERB=open) - a program run to its end; a file the user may not write is found,
    and when the user says no nothing is written }
  SetEnvironmentVariable('LUMI_ELEVATE_VERB', 'open');
  var ElevatedEvents := '';
  var ElevatedLink := TElevatedLink.Create(ExtractFilePath(GetEnvironmentVariable('LUMI')) + 'lumidbg.exe',
    ['run', GetEnvironmentVariable('ComSpec'), '/c', 'exit'], ['LUMI_SELFTEST_ELEVATED=1'], GetCurrentDir);
  try
    try
      ElevatedLink.Start;
      var ElevatedLine: string;
      var ElevatedReady := False;
      while ElevatedLink.ReadLine(ElevatedLine) do
      begin
        ElevatedEvents := ElevatedEvents + ElevatedLine + ' ';
        if not ElevatedReady and ElevatedLine.Contains('"event":"ready"') then
        begin
          ElevatedReady := True;
          ElevatedLink.Write('{"cmd":"continue"}' + #10);
        end;
        if ElevatedLine.Contains('"event":"exited"') then
          Break;
      end;
    except
      on E: Exception do
        ElevatedEvents := ElevatedEvents + E.Message;
    end;
  finally
    ElevatedLink.Free;
    SetEnvironmentVariable('LUMI_ELEVATE_VERB', nil);
  end;
  var ElevatedReadySeen := ElevatedEvents.Contains('"event":"ready"');
  var ElevatedEnded := ElevatedEvents.Contains('"event":"exited"');
  Check('administrator rights: the elevated debugger on its pipes (its commands and events)', ElevatedReadySeen and
    ElevatedEnded, $'{ElevatedReadySeen} {ElevatedEnded} ' +
    Copy(ElevatedEvents, Max(1, Length(ElevatedEvents) - 400), 401));
  var ProtectedFile := TPath.Combine(GetEnvironmentVariable('SystemRoot'), 'lumi-selftest.pas');
  var ProtectedFound := IdeIsElevated or NeedsElevationToWrite(ProtectedFile);
  var WritableFound := NeedsElevationToWrite(TPath.Combine(TPath.GetTempPath, 'lumi-selftest-elevation.pas'));
  var DeclinedQuietly := IdeIsElevated;
  var ElevationEditor := HelloEditor;
  if not IdeIsElevated and Assigned(ElevationEditor) then
  begin
    ElevationAnswer := 2;
    try
      Shell.SaveEditorFile(ElevationEditor, ProtectedFile);
    except
      on EAbort do
        DeclinedQuietly := ElevationAsked.Contains(ProtectedFile) and not FileExists(ProtectedFile);
    end;
    ElevationAnswer := 0;
  end;
  Check('administrator rights: a save where the user may not write, the user saying no', ProtectedFound and
    not WritableFound and DeclinedQuietly, $'{ProtectedFound} {WritableFound} {DeclinedQuietly} [{ElevationAsked}]');
end;

{ the debugger: a program run to a breakpoint, looked at there, run on to its end }
procedure TestDebugSession;
begin
  { F9 under the debugger: a breakpoint on Hello.pas's WriteLn line - it stops there, then runs on to its end }
  var ProgramEditor := HelloEditor;
  if Assigned(ProgramEditor) then
  begin
    var WriteLine := -1;
    for var Index := 0 to ProgramEditor.Lines.Count - 1 do
      if (WriteLine < 0) and ProgramEditor.Lines[Index].Contains('WriteLn(') then
        WriteLine := Index;
    var PageBeforeDebug := Shell.Tabs.ActivePage;
    Shell.Tabs.ActivePage := ProgramEditor.Parent as TPageTabSheet;
    ProgramEditor.TextPosition := GetPosition(1, WriteLine);
    Shell.Debugging.ToggleBreakpoint;
    ExecuteCommand('run.run');
    var DebugUntil := GetTickCount64 + 30000;
    while not Shell.Debugging.DebugPaused and Shell.Debugging.DebugRunning and (GetTickCount64 < DebugUntil) do
    begin
      Application.ProcessMessages;
      Sleep(20);
    end;
    var StoppedAt := Shell.Debugging.ExecutionLine;
    var StackShown := False;
    var StackUntil := GetTickCount64 + 5000;
    while (Shell.Debugging.CallStack.Items.Count = 0) and (GetTickCount64 < StackUntil) do
    begin
      Application.ProcessMessages;
      Sleep(20);
    end;
    { Delphi's call stack: the routine's whole name, then its file and line }
    var FirstFrame := if Shell.Debugging.CallStack.Items.Count > 0 then Shell.Debugging.CallStack.Items[0].Caption else '';
    { Threads: the stopped one marked current (Delphi) }
    var CurrentMarked := False;
    for var ThreadIndex := 0 to Shell.Debugging.ThreadList.Items.Count - 1 do
      CurrentMarked := CurrentMarked or Shell.Debugging.ThreadList.Items[ThreadIndex].Caption.EndsWith('*');
    Check('debugger: the current thread marked', CurrentMarked, IntToStr(Shell.Debugging.ThreadList.Items.Count));
    { a line's id back from it, with a name and the mark }
    Shell.Debugging.ThreadNames.Values['77'] := 'worker';
    var NamedLine := Shell.Debugging.ThreadLine('77', True);
    Shell.Debugging.ThreadNames.Values['77'] := '';
    Check('debugger: a thread''s name in its line', (NamedLine = '77  worker  *') and (Shell.Debugging.ThreadLineId(NamedLine) = '77'), NamedLine);
    StackShown := not FirstFrame.StartsWith('$') and (Pos('.', FirstFrame) > 1) and (Pos('  ', FirstFrame) > 0) and
      FirstFrame.EndsWith(')');
    { the CPU window: registers (RIP among them), the code bytes, the stack }
    var CpuUntil := GetTickCount64 + 5000;
    while (Shell.Debugging.CpuList.Items.Count = 0) and (GetTickCount64 < CpuUntil) do
    begin
      Application.ProcessMessages;
      Sleep(20);
    end;
    var CpuText := '';
    for var CpuIndex := 0 to Shell.Debugging.CpuList.Items.Count - 1 do
      CpuText := CpuText + Shell.Debugging.CpuList.Items[CpuIndex].Caption + '|';
    Check('debugger: CPU window', CpuText.Contains('RIP') and CpuText.Contains('RSP') and (Shell.Debugging.CpuList.Items.Count > 10),
      Copy(CpuText, 1, 200));
    var Answer := Shell.Debugging.DebugEvaluate('Greeting');
    Check('debugger evaluates', Answer <> '', 'no answer');
    { Watches as a tree: a record's watch opens to its fields }
    Shell.Debugging.AddWatch('Pair');
    var PairNode := Shell.Debugging.Watches.RootNodes[Shell.Debugging.Watches.RootNodes.Count - 1];
    var WatchUntil := GetTickCount64 + 5000;
    while not PairNode.Text.Contains('=') and (GetTickCount64 < WatchUntil) do
    begin
      Shell.Debugging.DebugTick(nil);
      Application.ProcessMessages;
      Sleep(20);
    end;
    PairNode.Expanded := True;
    Shell.Debugging.DebugNodeExpand(PairNode);
    var PairFields := '';
    for var FieldIndex := 0 to PairNode.Children.Count - 1 do
      PairFields := PairFields + PairNode.Children[FieldIndex].Text + '|';
    Check('debugger: watches as a tree', PairFields = 'Left = 2|Right = 2|', PairNode.Text + ' / ' + PairFields);
    { the TStrings Visualizer on the paused program: the watch shows the list, the visualizer gets its strings }
    Shell.Debugging.AddWatch('Lines');
    var LinesNode := Shell.Debugging.Watches.RootNodes[Shell.Debugging.Watches.RootNodes.Count - 1];
    var LinesUntil := GetTickCount64 + 5000;
    while not LinesNode.Text.Contains('=') and (GetTickCount64 < LinesUntil) do
    begin
      Shell.Debugging.DebugTick(nil);
      Application.ProcessMessages;
      Sleep(20);
    end;
    var LiveStrings: TArray<string>;
    var LiveAnswered := Shell.Debugging.DebugStrings('Lines', LiveStrings);
    Check('debugger: an ignored exception (EAbort) runs on to the breakpoint', Shell.Debugging.LastExceptionClass = 'EAbort',
      Shell.Debugging.LastExceptionClass + ' ' + Shell.Debugging.LastExceptionMessage);
    Check('debugger: the TStrings visualizer on a running program', IsStringListValue(LinesNode.Text) and LiveAnswered and
      (string.Join('|', LiveStrings) = 'alpha|it''s'), LinesNode.Text + ' / ' + string.Join('|', LiveStrings));
    { a heap snapshot while it stands at the breakpoint: the debugger runs the snapshot's thread alone, the
      program stopped again after (its locals still read) }
    var HeapBefore := Length(Shell.HeapSnapshots.Snapshots);
    var HeapTaken := Shell.HeapSnapshots.Take;
    var HeapStill := Shell.Debugging.DebugPaused and (Shell.Debugging.DebugEvaluate('Lines') <> '');
    Check('debugger: a heap snapshot while stopped', HeapTaken and (Length(Shell.HeapSnapshots.Snapshots) = HeapBefore + 1) and
      (Shell.HeapSnapshots.Snapshots[High(Shell.HeapSnapshots.Snapshots)].Count > 0) and HeapStill,
      Format('%s %d %s', [BoolToStr(HeapTaken, True), Length(Shell.HeapSnapshots.Snapshots), BoolToStr(HeapStill, True)]));
    Shell.HeapSnapshots.Clear;
    { the Debug Inspector (Run > Inspect): the expression with its value at the root, its members under it }
    var InspectTree := TTreeView.Create(nil);
    try
      Shell.Debugging.FillInspector(InspectTree, 'Lines');
      var InspectRoot := if InspectTree.RootNodes.Count > 0 then TTreeNode(InspectTree.RootNodes[0]) else nil;
      Check('debugger: the debug inspector', Assigned(InspectRoot) and InspectRoot.Text.StartsWith('Lines = ') and
        (InspectRoot.Children.Count > 0) and (InspectRoot.Children[0].Hint <> ''),
        if Assigned(InspectRoot) then InspectRoot.Text + Format(' %d', [InspectRoot.Children.Count]) else 'none');
    finally
      InspectTree.Free;
    end;
    Shell.Debugging.WatchExpressions.Delete(Shell.Debugging.WatchExpressions.Count - 1);
    Shell.Debugging.WatchExpressions.Delete(Shell.Debugging.WatchExpressions.Count - 1);
    Shell.Debugging.RefreshWatches;
    ExecuteCommand('run.run');
    while Shell.Debugging.DebugRunning and (GetTickCount64 < DebugUntil + 10000) do
    begin
      Application.ProcessMessages;
      Sleep(20);
    end;
    Shell.Debugging.DebugTick(nil);
    Check('debugger events', Shell.Debugging.LastDebugError = '', Shell.Debugging.LastDebugError);
    var LoggedStop := False;
    for var Index := 0 to Shell.Debugging.EventLog.Items.Count - 1 do
      if Pos('stopped breakpoint', Shell.Debugging.EventLog.Items[Index].Caption) > 0 then
        LoggedStop := True;
    Check('debugger event log', LoggedStop and (Shell.Debugging.EventLog.Items.Count >= 3), IntToStr(Shell.Debugging.EventLog.Items.Count));
    Check('debugger modules', Shell.Debugging.ModuleList.Items.Count >= 3, IntToStr(Shell.Debugging.ModuleList.Items.Count));
    Check('debugger in the IDE', (WriteLine >= 0) and (StoppedAt = WriteLine + 1) and StackShown and not Shell.Debugging.DebugRunning,
      Format('line %d, stopped %d, stack %s (%s), running %s', [WriteLine + 1, StoppedAt, BoolToStr(StackShown, True), FirstFrame, BoolToStr(Shell.Debugging.DebugRunning, True)]));
    Shell.Debugging.ToggleBreakpoint;
    Shell.Tabs.ActivePage := PageBeforeDebug;
    Shell.EditorTabChanged(Shell.Tabs, 0);
  end;
end;

procedure TestDebuggerOptions;
begin
  { Options > Event Log: a kind left out not logged, the length kept; Symbol Tables: lumidbg's environment }
  var KeptDebugOptions := Shell.Options;
  var KeptEvents := Shell.Debugging.EventLog.Items.Count;
  Shell.Options.HiddenEvents := 'thread';
  Shell.Debugging.DebugEvent('{"event":"thread","text":"left out"}');
  var ThreadLeftOut := Shell.Debugging.EventLog.Items.Count = KeptEvents;
  Shell.Options.EventLength := 2;
  for var EventIndex := 1 to 4 do
    Shell.Debugging.DebugEvent('{"event":"output","text":"line ' + IntToStr(EventIndex) + '"}');
  var LengthKept := (Shell.Debugging.EventLog.Items.Count = 2) and Shell.Debugging.EventLog.Items[1].Caption.EndsWith('line 4');
  Shell.Options.LoadAllSymbols := False;
  Shell.Options.SymbolPath := 'C:\Symbols';
  Shell.Debugging.ApplyDebuggerEnvironment;
  var SymbolsSet := (GetEnvironmentVariable('LUMIDBG_MODULE_SYMBOLS') = '0') and (GetEnvironmentVariable('LUMIDBG_SYMBOLS') = 'C:\Symbols');
  Shell.Options := KeptDebugOptions;
  Shell.Debugging.ApplyDebuggerEnvironment;
  Shell.Debugging.EventLog.Items.Clear;
  Check('debugger options: event log, symbols', ThreadLeftOut and LengthKept and SymbolsSet,
    Format('thread %s length %s symbols %s', [BoolToStr(ThreadLeftOut, True), BoolToStr(LengthKept, True), BoolToStr(SymbolsSet, True)]));
  { the Event Log's comment, then Clear All Messages }
  var EventsBefore := Shell.Debugging.EventLog.Items.Count;
  Shell.MessageArea.AddEventComment('marked');
  var EventCommented := (Shell.Debugging.EventLog.Items.Count = EventsBefore + 1) and
    Shell.Debugging.EventLog.Items[Shell.Debugging.EventLog.Items.Count - 1].Caption.EndsWith('// marked');
  Shell.Debugging.EventLog.Items.Delete(Shell.Debugging.EventLog.Items.Count - 1);
  Check('event log: add comment', EventCommented, IntToStr(Shell.Debugging.EventLog.Items.Count));
end;

procedure TestBreakpoints;
begin
  { the breakpoints menu's Delete: off the list }
  var BreakpointsBefore := Shell.Debugging.DebugBreakpoints.Count;
  Shell.Debugging.DebugBreakpoints.Add('menu-test.pas|3');
  Shell.Debugging.RefreshBreakpointList;
  var ListedWithIt := Shell.Debugging.BreakpointList.Items.Count;
  Shell.Debugging.SetBreakpointEnabled('menu-test.pas|3', False);
  var SwitchedOff := not Shell.Debugging.BreakpointEnabled('menu-test.pas|3') and not Shell.Debugging.BreakpointList.Items[ListedWithIt - 1].Checked;
  Shell.Debugging.SetBreakpointEnabled('menu-test.pas|3', True);
  Check('breakpoints menu: switched off and on', SwitchedOff and Shell.Debugging.BreakpointEnabled('menu-test.pas|3') and
    Shell.Debugging.BreakpointList.Items[ListedWithIt - 1].Checked, BoolToStr(SwitchedOff, True));
  { its properties (Delphi's): sent to the debugger, a group switched off, kept with the project and read back }
  Shell.Debugging.BreakpointConditions.Values['menu-test.pas|3'] := 'Count > 1';
  Shell.Debugging.BreakpointExtras.Values['menu-test.pas|3'] := '{"passCount":3,"group":"g1","break":false,"log":"here","eval":"Count"}';
  var SentCommand := Shell.Debugging.BreakpointCommand('menu-test.pas|3');
  Check('breakpoint properties: sent', SentCommand.Contains('"passCount":3') and SentCommand.Contains('"break":false') and
    SentCommand.Contains('"log":"here"') and SentCommand.Contains('"eval":"Count"') and SentCommand.Contains('"condition":"Count > 1"'), SentCommand);
  { Delphi's address breakpoint: its key next to the lines', the debugger's commands for it, its row in the list }
  var AddressKey := Shell.Debugging.AddressKey('$1000016A0');
  Shell.Debugging.DebugBreakpoints.Add(AddressKey);
  Shell.Debugging.BreakpointConditions.Values[AddressKey] := 'Count > 1';
  Shell.Debugging.RefreshBreakpointList;
  var AddressRow := Shell.Debugging.BreakpointList.Items[Shell.Debugging.DebugBreakpoints.IndexOf(AddressKey)].Caption;
  var AddressSent := Shell.Debugging.BreakpointCommand(AddressKey);
  var AddressCleared := Shell.Debugging.ClearCommand(AddressKey);
  Shell.Debugging.DeleteBreakpoints([AddressKey]);
  Check('address breakpoint', (AddressKey = '@$00000001000016A0|0') and (Shell.Debugging.AddressKey('nowhere') = '') and
    AddressSent.StartsWith('{"cmd":"breakAddress","address":"$00000001000016A0"') and AddressSent.Contains('"condition":"Count > 1"') and
    (AddressCleared = '{"cmd":"clearAddress","address":"$00000001000016A0"}') and AddressRow.Contains('$00000001000016A0') and
    (Shell.Debugging.DebugBreakpoints.IndexOf(AddressKey) < 0), AddressSent + ' / ' + AddressCleared + ' / ' + AddressRow);
  Shell.Debugging.SetBreakpointGroupEnabled('G1', False);
  var GroupOff := not Shell.Debugging.BreakpointEnabled('menu-test.pas|3');
  Shell.Debugging.SetBreakpointGroupEnabled('g1', True);
  Check('breakpoint properties: a group off and on', GroupOff and Shell.Debugging.BreakpointEnabled('menu-test.pas|3'), BoolToStr(GroupOff, True));
  Shell.Debugging.SetModuleBreakpoint('C:\Windows\System32\imm32.dll', True);
  var Desktop := Shell.Desktops.DesktopJson;
  Shell.Desktops.ApplyDesktopJson(Desktop);
  Check('module load breakpoint: kept and read back', (Shell.Debugging.ModuleBreakpoints.Count = 1) and
    (Shell.Debugging.ModuleBreakpoints[0] = 'imm32.dll') and Desktop.Contains('"moduleBreakpoints"'), Shell.Debugging.ModuleBreakpoints.CommaText);
  Shell.Debugging.SetModuleBreakpoint('IMM32.DLL', False);
  Check('module load breakpoint: off', Shell.Debugging.ModuleBreakpoints.Count = 0, Shell.Debugging.ModuleBreakpoints.CommaText);
  Shell.Debugging.SetModuleBreakpoint('imm32.dll', True);
  Check('breakpoint properties: kept and read back', (Shell.Desktops.DesktopJson = Desktop) and
    (Shell.Debugging.DebugBreakpoints.IndexOf('menu-test.pas|3') >= 0) and (Shell.Debugging.BreakpointCommand('menu-test.pas|3') = SentCommand), Desktop);
  Shell.Debugging.SetModuleBreakpoint('imm32.dll', False);
  Shell.Debugging.DeleteBreakpoints(['menu-test.pas|3']);
  Check('breakpoints menu: delete', (ListedWithIt = BreakpointsBefore + 1) and
    (Shell.Debugging.DebugBreakpoints.Count = BreakpointsBefore) and (Shell.Debugging.BreakpointList.Items.Count = BreakpointsBefore),
    Format('%d, listed %d, then %d', [BreakpointsBefore, ListedWithIt, Shell.Debugging.BreakpointList.Items.Count]));
end;

procedure TestWatches;
begin
  { Debug spawned processes: the option reaches the debugger's environment }
  var ChildrenWas := Shell.Options.DebugChildren;
  Shell.Options.DebugChildren := True;
  Shell.Debugging.ApplyDebuggerEnvironment;
  var ChildrenOn := GetEnvironmentVariable('LUMIDBG_CHILDREN') = '1';
  Shell.Options.DebugChildren := ChildrenWas;
  Shell.Debugging.ApplyDebuggerEnvironment;
  Check('debugger: spawned processes option', ChildrenOn and (GetEnvironmentVariable('LUMIDBG_CHILDREN') = (if ChildrenWas then '1' else '0')),
    GetEnvironmentVariable('LUMIDBG_CHILDREN'));
  { a watch switched off: shown <disabled>, kept with the project; a line's name and value }
  var WatchesBefore := Shell.Debugging.WatchExpressions.Count;
  Shell.Debugging.WatchExpressions.Add('MenuTestWatch');
  Shell.Debugging.SetWatchEnabled('MenuTestWatch', False);
  var OffText := Shell.Debugging.Watches.RootNodes[WatchesBefore].Text;
  var WatchDesktop := Shell.Desktops.DesktopJson;
  Shell.Desktops.ApplyDesktopJson(WatchDesktop);
  var KeptOff := Shell.Debugging.DisabledWatches.IndexOf('MenuTestWatch') >= 0;
  Shell.Debugging.SetWatchEnabled('MenuTestWatch', True);
  Check('watches: switched off, kept, on again', OffText.EndsWith(SRes(@SWatchDisabled)) and KeptOff and
    (Shell.Debugging.DisabledWatches.Count = 0), OffText);
  { a group: its own tab, the first tab no longer shows it; kept with the project }
  Shell.Debugging.MoveWatchToGroup('MenuTestWatch', 'g2');
  var GroupTabs := Shell.Debugging.WatchTabs.Items.Count;
  var FirstRows := Shell.Debugging.Watches.RootNodes.Count;
  var GroupDesktop := Shell.Desktops.DesktopJson;
  Shell.Desktops.ApplyDesktopJson(GroupDesktop);
  Shell.Debugging.WatchTabs.TabIndex := 1;
  Shell.Debugging.RefreshWatches;
  var GroupRows := Shell.Debugging.Watches.RootNodes.Count;
  var GroupRowIs := (GroupRows = 1) and (Shell.Debugging.WatchIndexOf(Shell.Debugging.Watches.RootNodes[0]) = Shell.Debugging.WatchExpressions.IndexOf('MenuTestWatch'));
  Shell.Debugging.WatchTabs.TabIndex := 0;
  Shell.Debugging.MoveWatchToGroup('MenuTestWatch', '');
  Check('watches: a group''s tab', (GroupTabs = 2) and (FirstRows = WatchesBefore) and GroupRowIs and
    (Shell.Debugging.WatchTabs.Items.Count = 1) and (Shell.Debugging.Watches.RootNodes.Count = WatchesBefore + 1),
    Format('tabs %d, first %d of %d, group %d', [GroupTabs, FirstRows, WatchesBefore, GroupRows]));
  Shell.Debugging.WatchExpressions.Delete(Shell.Debugging.WatchExpressions.IndexOf('MenuTestWatch'));
  Shell.Debugging.RefreshWatches;
  Check('watches: a line''s name and value', (WatchLineName('Box.Title = ''a = b''') = 'Box.Title') and
    (WatchLineValue('Box.Title = ''a = b''') = '''a = b''') and (WatchLineValue('Nothing') = ''), WatchLineValue('Box.Title = ''a = b'''));
end;

procedure TestDebuggerVisualizers;
begin
  { the TStrings Visualizer: lumidbg's members of a string list - its strings (quotes doubled inside), not its
    fields; which values it is offered for }
  var VisualStrings := VisualizedStrings('{"items":[{"name":"[0]","type":"string","value":"''alpha''"},' +
    '{"name":"[1]","type":"string","value":"''it''''s''"},{"name":"FCOUNT","type":"LongInt","value":"2"}]}');
  Check('debugger: the TStrings visualizer', (Length(VisualStrings) = 2) and (VisualStrings[0] = 'alpha') and
    (VisualStrings[1] = 'it''s') and IsStringListValue('Lines = TStringList(Count: 2; ''a'', ''b'')') and
    not IsStringListValue('Count = 2'), string.Join('|', VisualStrings));
  { the debugger's visualizers: a date, a colour by its name, a system colour, another as $ }
  Check('debugger visualizers', VisualizedValue('TDateTime', '45351.5').Contains(DateToStr(45351.5)) and
    VisualizedValue('TDateTime', '45351.5').EndsWith('(45351.5)') and (VisualizedValue('TColor', '255') = 'clRed') and
    (VisualizedValue('TColor', '-16777201') = 'clBtnFace') and (VisualizedValue('TColor', '8421631') = '$008080FF') and
    (VisualizedValue('Integer', '7') = '7'), VisualizedValue('TDateTime', '45351.5') + ' ' + VisualizedValue('TColor', '8421631'));
end;

{ the debugger alone (LUMI_SELFTEST_ONLY=debugger); the whole run has each part in its place }
procedure TestDebugger;
begin
  TestDebuggerRules;
  TestDebugSession;
  TestDebuggerOptions;
  TestBreakpoints;
  TestWatches;
  TestDebuggerVisualizers;
end;

{ Main.form as it is before the designer's checks }
function MainFormText: string;
begin
  Result := 'format 1' + #10#10 + 'form Main: TMainForm extends TBaseForm {' + #10 +
    '  NameEdit: TEdit {' + #10 + '    Bounds = (16, 48, 200, 28)' + #10 + '  }' + #10 + '}' + #10;
end;

{ the open design of a form file of the project; nil: not open }
function DesignOfFile(const AName: string): TDesign;
begin
  Result := nil;
  for var Open in Shell.FormDesigner.Designs do
    if SameText(Open.FileName, TPath.Combine(Shell.FFolder, AName)) then
      Result := Open;
end;

{ Main.form in the designer, on its base form from the folder; made and opened when no check before did }
function MainFormDesign: TDesign;
begin
  Result := DesignOfFile('Main.form');
  if Assigned(Result) then
    Exit;
  TFile.WriteAllText(TPath.Combine(Shell.FFolder, 'Base.form'), 'format 1' + #10#10 + 'form Base: TBaseForm {' + #10 +
    '  Caption = "기준"' + #10 + '  OkButton: TButton {' + #10 + '    Bounds = (300, 180, 96, 32)' + #10 +
    '    Caption = "확인"' + #10 + '  }' + #10 + '}' + #10, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(Shell.FFolder, 'Main.form'), MainFormText, TEncoding.UTF8);
  Shell.OpenFile(TPath.Combine(Shell.FFolder, 'Main.form'));
  Pump;
  Result := DesignOfFile('Main.form');
end;

{ Unit1.form in front: the form the tool bar's New Form made; made here, with its edit, when no check before did }
function NewFormDesign: TDesign;
begin
  Result := DesignOfFile('Unit1.form');
  if Assigned(Result) then
  begin
    { in front: the checks before may have closed the page they had there }
    Result := Shell.FormDesigner.OpenDesign(Result.FileName);
    Pump;
    Exit;
  end;
  ExecuteCommand('file.new.form');
  Pump;
  ExecuteCommand('designer.add', '{"class":"TEdit","x":120,"y":200}');
  Result := DesignOfFile('Unit1.form');
end;

{ the designer: a form drawn, zoomed, its components inspected, checked and saved }
procedure TestFormDesigner;
begin
  var Design := MainFormDesign;
  { the designer zoomed (Ctrl+wheel) on a form without a window: drawn magnified, and a control is found where
    it is shown (out: design-zoom.bmp) }
  if Assigned(Design) and (Design.Surface.ChildCount > 0) then
  begin
    var Zoomed := Design.Surface.Children[Design.Surface.ChildCount - 1];
    Design.Surface.Zoom := 2;
    Shell.FormDesigner.PlaceDesigns;
    Pump;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'design-zoom.bmp');
    var OX, OY: Single;
    Vcl.Base.Controls.TControl(Design.Surface).WindowOrigin(OX, OY);
    var Found := Vcl.Base.Controls.TControl(Shell).ControlAt(OX + (Zoomed.Left + Zoomed.Width / 2) * 2,
      OY + (Zoomed.Top + Zoomed.Height / 2) * 2);
    Check('designer zoom', (Found = Zoomed) and (Design.Backdrop.ShownWidth = Design.Surface.Width * 2),
      'found ' + (if Assigned(Found) then Found.ClassName + ' ' + Found.Name else 'nothing') + ', wanted ' + Zoomed.Name);
    var Navigator: TDesignNavigator := nil;
    for var Index := 0 to Design.Backdrop.ChildCount - 1 do
      if Design.Backdrop.Children[Index] is TDesignNavigator then
        Navigator := TDesignNavigator(Design.Backdrop.Children[Index]);
    if Assigned(Navigator) and Navigator.Visible then
    begin
      Navigator.WindowOrigin(OX, OY);
      var CloseAt := MakeLParam(Round(OX + Navigator.Width - 9), Round(OY + 9));
      SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, CloseAt);
      SendMessage(Shell.Handle, WM_LBUTTONUP, 0, CloseAt);
      var Closed := not Navigator.Visible and not Shell.Options.ShowDesignNavigator;
      var RemainsOff := not TIdeOptions.FromJson(Shell.Options.ToJson).ShowDesignNavigator;
      Shell.Options.ShowDesignNavigator := True;
      Shell.Settings.ApplyOptions;
      Check('designer navigator', Closed and RemainsOff and Navigator.Visible and
        TIdeOptions.FromJson('{}').ShowDesignNavigator, 'close button, saved option, and re-enable');
    end
    else
      Check('designer navigator', False, 'not visible with a zoomed form');
    { Zoom to Fit: the form's width or height fills the area }
    if Shell.Tabs.ActivePage = Design.Page then
      try
        Shell.ZoomActive(2);
        var FitsWide := Abs(Design.Backdrop.ShownWidth - (Design.Backdrop.Width - 2 * DesignMargin - 4)) < 1;
        var FitsHigh := Abs(Design.Backdrop.ShownHeight - (Design.Backdrop.Height - 2 * DesignMargin - DesignCaption - 4)) < 1;
        Check('designer zoom to fit', (FitsWide or FitsHigh) and (Design.Backdrop.ShownWidth <= Design.Backdrop.Width),
          Format('zoom %.2f shown %.0fx%.0f area %dx%d', [Design.Surface.Zoom, Design.Backdrop.ShownWidth,
          Design.Backdrop.ShownHeight, Round(Design.Backdrop.Width), Round(Design.Backdrop.Height)]));
      except
        on E: Exception do
          Check('designer zoom to fit', False, E.ClassName + ': ' + E.Message);
      end;
    Design.Surface.Zoom := 1;
    Shell.FormDesigner.PlaceDesigns;
    Pump;
    { the area scrolled (the form larger than it): the form's Left and Top as they were - where it is drawn is not
      them; a Left typed (a negative one: off the screen) kept and written, the form drawn where it was }
    try
    Design.Surface.Zoom := 4;
    Shell.FormDesigner.PlaceDesigns;
    { the published ones (the inspector's, the form file's): TControlHelper's Left in code is where it is drawn }
    var LeftBefore := GetFloatProp(Design.Surface, 'Left');
    var TopBefore := GetFloatProp(Design.Surface, 'Top');
    Design.Backdrop.ScrollBy(300, 300);
    var Scrolled := (Design.Backdrop.ScrollX > 0) and (Design.Backdrop.ScrollY > 0);
    var KeptOnScroll := (GetFloatProp(Design.Surface, 'Left') = LeftBefore) and
      (GetFloatProp(Design.Surface, 'Top') = TopBefore);
    Design.Backdrop.ScrollBy(-10000, -10000);
    Design.Surface.Zoom := 1;
    Shell.FormDesigner.PlaceDesigns;
    ExecuteCommand('designer.setProperty', '{"component":"' + Design.Surface.Name +
      '","property":"Left","value":"-2000"}');
    var TypedText := ExecuteCommand('designer.formText');
    var DrawnAt := Vcl.Base.Controls.TControl(Design.Surface).Left;
    ExecuteCommand('designer.setProperty', '{"component":"' + Design.Surface.Name +
      '","property":"Left","value":"' + FloatToStr(LeftBefore) + '"}');
    Check('designer: the form''s Left and Top not the scroll', Scrolled and KeptOnScroll and
      TypedText.Contains('Left = -2000') and (DrawnAt = Design.Backdrop.FrameLeft + 1) and
      (GetFloatProp(Design.Surface, 'Left') = LeftBefore) and (LeftBefore = 0),
      Format('scrolled %s kept %s drawn at %d (frame %d) left %d before %d', [BoolToStr(Scrolled, True),
      BoolToStr(KeptOnScroll, True), Round(DrawnAt), Round(Design.Backdrop.FrameLeft + 1),
      Round(GetFloatProp(Design.Surface, 'Left')),
      Round(LeftBefore)]));
    except
      on E: Exception do
        Check('designer: the form''s Left and Top not the scroll', False, E.ClassName + ': ' + E.Message);
    end;
    Pump;
  end;
  { the form has no window of its own: the IDE's window draws it (Handle here is the helper's: the window
    that draws it) }
  Check('design in a tab', Assigned(Design) and (Shell.Tabs.ActivePage = Design.Page) and Design.Backdrop.Visible and
    not Vcl.Base.Controls.TWinControl(Design.Surface).OwnsWindow and (Shell.FormDesigner.ActiveDesign = Design),
    if Assigned(Design) then Format('backdrop visible=%s own window=%s page active=%s',
      [BoolToStr(Design.Backdrop.Visible, True), BoolToStr(Vcl.Base.Controls.TWinControl(Design.Surface).OwnsWindow, True),
      BoolToStr(Shell.Tabs.ActivePage = Design.Page, True)])
    else 'no design');
  Check('design open', Assigned(Design) and (Design.Surface.FindComponent('NameEdit') <> nil) and
    Design.Designer.IsInherited(Design.Surface.FindComponent('OkButton')),
    'designs=' + IntToStr(Length(Shell.FormDesigner.Designs)));
  { Delphi's: a form opened is in the inspector at once, its instance combo filled }
  Check('opened form inspected', Assigned(Design) and (Shell.Inspector.Component = Design.Surface) and
    (Shell.Instances.Items.Count > 0), 'inspector: ' + (if Assigned(Shell.Inspector.Component) then
    Shell.Inspector.Component.ClassName else 'nil'));
  if Assigned(Design) then
  begin
    var NameEdit := Vcl.Base.Controls.TControl(Design.Surface.FindComponent('NameEdit'));
    Design.Designer.Select(NameEdit);
    Check('design inspector', Shell.Inspector.Component = NameEdit, 'the inspector follows the selection');
    { a value typed in the inspector: Backspace (WM_CHAR #8) takes the letter before the caret, Del the one after
      it - the text box's, not Edit > Delete's (that deleted the selected component) }
    var ValueInspector := TInspectorAccess(Shell.Inspector);
    var HintItem: TInspectorItem := nil;
    for var Item in ValueInspector.VisibleItems do
      if SameText(Item.Caption, 'Hint') then
        HintItem := Item;
    var TypedValue := '';
    var AfterBackspace := '';
    if Assigned(HintItem) then
    begin
      ValueInspector.BeginEdit(HintItem);
      Pump;
      var ValueBox := Vcl.Base.Controls.TWinControl(Shell).FocusedControl;
      if ValueBox is Vcl.Edit.TCustomEdit then
      begin
        for var Character in '가나(&F)' do
          SendMessage(Shell.Handle, WM_CHAR, Ord(Character), 1);
        Vcl.Edit.TCustomEdit(ValueBox).SelStart := 2;
        SendMessage(Shell.Handle, WM_KEYDOWN, VK_BACK, 1);
        SendMessage(Shell.Handle, WM_CHAR, 8, 1);
        SendMessage(Shell.Handle, WM_KEYUP, VK_BACK, 1);
        AfterBackspace := Vcl.Edit.TCustomEdit(ValueBox).Text;
        Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'inspector-literal-edit.bmp');
        Vcl.Edit.TCustomEdit(ValueBox).SelStart := 2;
        { posted: through the message loop, where the menu bar takes a shortcut before any control }
        PostMessage(Shell.Handle, WM_KEYDOWN, VK_DELETE, 1);
        PostMessage(Shell.Handle, WM_KEYUP, VK_DELETE, 1);
        Pump;
        TypedValue := Vcl.Edit.TCustomEdit(ValueBox).Text;
      end
      else
        TypedValue := 'focus: ' + (if Assigned(ValueBox) then ValueBox.ClassName else 'nothing');
      ValueInspector.CancelEdit;
      Pump;
    end;
    Check('inspector value: Backspace and Delete follow the Korean text caret',
      (AfterBackspace = '가(&F)') and (TypedValue = '가(F)') and
      (Design.Surface.FindComponent('NameEdit') = NameEdit), 'value "' + TypedValue + '"');
    { the '...' of a strings and of a collection property opens its editor, from the docked inspector (the dialog
      is shown inside the IDE's window or in one of its own) }
    var EditorsSeen := '';
    var SharedCollectionEdited := False;
    for var EditorCase in ['TMemo|Lines', 'TListView|Columns'] do
    begin
      var ProbeClass := EditorCase.Split(['|'])[0];
      var ProbeProperty := EditorCase.Split(['|'])[1];
      ExecuteCommand('designer.add', '{"class":"' + ProbeClass + '","x":40,"y":60}');
      Pump;
      var CollectionTarget := Design.Designer.ComponentOf(Design.Designer.Selected);
      var RowIndex := -1;
      for var I := 0 to ValueInspector.VisibleItems.Count - 1 do
        if SameText(ValueInspector.VisibleItems[I].Caption, ProbeProperty) then
          RowIndex := I;
      var Seen := 'no row';
      if RowIndex >= 0 then
      begin
        ValueInspector.SelectedItem := ValueInspector.VisibleItems[RowIndex];
        ValueInspector.EnsureVisible(RowIndex);
        Pump;
        var Button := ValueInspector.DialogButtonRect(RowIndex);
        Seen := if Button.IsEmpty then 'no button' else 'nothing opened';
        if not Button.IsEmpty then
        begin
          var Shot := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'propedit-' + ProbeProperty + '.bmp';
          Vcl.Base.Forms.Queue(procedure
            begin
              var Window: Vcl.Base.Controls.TControl := Vcl.Base.Controls.TWinControl(Shell).FocusedControl;
              if DesignWindowOf(CollectionTarget) is TInspectorCollectionDialog then
                Window := TInspectorCollectionDialog(DesignWindowOf(CollectionTarget));
              while Assigned(Window) and not (Window is TInspectorStringsDialog) and not (Window is TInspectorCollectionDialog) do
                Window := Window.Parent;
              if Window = nil then
                for var I := 0 to Application.ComponentCount - 1 do
                  if (Application.Components[I] is TInspectorStringsDialog) or
                    (Application.Components[I] is TInspectorCollectionDialog) then
                    Window := Vcl.Base.Controls.TControl(Application.Components[I]);
              if Window is Vcl.WinForms.TWinForm then
              begin
                var Dialog := Vcl.WinForms.TWinForm(Window);
                Seen := Dialog.ClassName + (if Dialog.ShownInside then ' inside' else ' window') + Format(' %dx%d', [Round(Dialog.Width), Round(Dialog.Height)]);
                if Dialog.ShownInside then
                  Shell.SaveScreenshot(Shot)
                else
                  Dialog.SaveScreenshot(Shot);
                if Dialog is TInspectorCollectionDialog then
                begin
                  var HasLocalInspector := False;
                  for var ChildIndex := 0 to Dialog.ComponentCount - 1 do
                  begin
                    var Part := Dialog.Components[ChildIndex];
                    if Part is TObjectInspector then
                      HasLocalInspector := True
                    else if Part is TToolBar then
                      for var ToolIndex := 0 to TToolBar(Part).Items.Count - 1 do
                        if TToolBar(Part).Items[ToolIndex].IconName = 'add' then
                          TToolBar(Part).Items[ToolIndex].InvokeClickHandlers;
                  end;
                  var Column := Shell.Inspector.Component;
                  if Column is TCollectionItem then
                  begin
                    var CaptionItem := ValueInspector.VisibleItem('Caption');
                    if Assigned(CaptionItem) then
                    begin
                      ValueInspector.BeginEdit(CaptionItem);
                      var ColumnEditor := Shell.FocusedControl;
                      if ColumnEditor is TCustomEdit then
                      begin
                        TCustomEdit(ColumnEditor).Text := 'Shared column';
                        ValueInspector.CommitEdit;
                        SharedCollectionEdited := not HasLocalInspector and
                          (ValueInspector.Source.GetValueText(CaptionItem) = 'Shared column') and Design.Modified;
                      end;
                    end;
                  end;
                  Dialog.Close;
                end
                else
                  Dialog.ModalResult := mrCancel;
              end;
            end);
          var Center := ValueInspector.ClientToScreen(Button.CenterPoint);
          Winapi.Windows.ScreenToClient(Shell.Handle, Center);
          SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Center.X, Center.Y));
          SendMessage(Shell.Handle, WM_LBUTTONUP, 0, MakeLParam(Center.X, Center.Y));
          Pump;
        end;
      end;
      EditorsSeen := EditorsSeen + ProbeProperty + ': ' + Seen + '; ';
      Design.Designer.DeleteSelected;
      Pump;
    end;
    Check('inspector: strings and collection editors open', EditorsSeen.Contains('Lines: TInspectorStringsDialog') and
      EditorsSeen.Contains('Columns: TDesignCollectionDialog'), EditorsSeen);
    Check('collection editor edits the selected column in the main inspector', SharedCollectionEdited, '');
    ExecuteCommand('designer.add', '{"class":"TTreeView","x":40,"y":60}');
    var SharedTree := TTreeView(Design.Designer.ComponentOf(Design.Designer.Selected));
    var SharedNode := SharedTree.RootNodes.Add('Shared node');
    EditDesignProperty(Design.Designer, SharedTree, 'RootNodes');
    Pump;
    var SharedTreeWindow := DesignWindowOf(SharedTree);
    var SharedTreeSelection := (SharedTreeWindow is TInspectorTreeNodesDialog) and
      (Shell.Inspector.Component = SharedNode);
    if SharedTreeWindow is TInspectorTreeNodesDialog then
    begin
      TInspectorTreeNodesDialog(SharedTreeWindow).AddChild;
      SharedTreeSelection := SharedTreeSelection and
        (Shell.Inspector.Component = SharedNode.Children[0]);
      TInspectorTreeNodesDialog(SharedTreeWindow).Close;
      Pump;
    end;
    Check('tree nodes editor shares the main inspector and restores the component',
      SharedTreeSelection and (Shell.Inspector.Component = SharedTree), '');
    Design.Designer.DeleteSelected;
    Pump;
    { every string property has the '...' (its text editor); a number does not }
    ExecuteCommand('designer.add', '{"class":"TLabel","x":40,"y":60}');
    Pump;
    var CaptionDialog := False;
    var WidthDialog := True;
    for var I := 0 to ValueInspector.VisibleItems.Count - 1 do
    begin
      var Row := ValueInspector.VisibleItems[I];
      if Assigned(Row.PropTypeInfo) and (SameText(Row.Caption, 'Caption') or SameText(Row.Caption, 'Width')) then
      begin
        var RowEditor := Vcl.Inspector.Editors.FindInspectorEditorClass(Row).Create(ValueInspector, Row, nil, nil);
        try
          var HasDialog := ieaDialog in RowEditor.GetAttributes;
          if SameText(Row.Caption, 'Caption') then
            CaptionDialog := HasDialog
          else
            WidthDialog := HasDialog;
        finally
          RowEditor.Free;
        end;
      end;
    end;
    Check('inspector: string property has "..."', CaptionDialog and not WidthDialog, '');
    Design.Designer.DeleteSelected;
    Pump;
    { a property naming another component: a drop-down of the form's fitting ones (a popup menu property only the
      menus), the choice in the form file by name, and none again }
    ExecuteCommand('designer.add', '{"class":"TPopupMenu","x":300,"y":16}');
    Pump;
    var RefMenu := Design.Designer.ComponentOf(Design.Designer.Selected);
    ExecuteCommand('designer.add', '{"class":"TButton","x":40,"y":60}');
    Pump;
    var RefButton := TButton(Design.Designer.Selected);
    var RefSeen := 'no row';
    for var Item in ValueInspector.VisibleItems do
      if SameText(Item.Caption, 'PopupMenu') then
      begin
        ValueInspector.BeginEdit(Item);
        Pump;
        var Choices: TInspectorComboEdit := nil;
        for var I := 0 to ValueInspector.ControlCount - 1 do
          if (ValueInspector.Controls[I] is TInspectorComboEdit) and ValueInspector.Controls[I].Visible then
            Choices := TInspectorComboEdit(ValueInspector.Controls[I]);
        if Choices = nil then
        begin
          RefSeen := 'no drop-down';
          Break;
        end;
        RefSeen := Choices.Items.CommaText;
        Choices.ItemIndex := Choices.Items.IndexOf(RefMenu.Name);
        ValueInspector.CommitEdit;
        Pump;
        Break;
      end;
    var RefChosen := (RefButton.PopupMenu = RefMenu) and Design.Designer.Save.Contains('PopupMenu = ' + RefMenu.Name);
    var RefShown := '';
    for var Item in ValueInspector.VisibleItems do
      if SameText(Item.Caption, 'PopupMenu') then
        RefShown := ValueInspector.Source.GetValueText(Item);
    Check('inspector: a component property drops down', RefChosen and (RefShown = RefMenu.Name) and
      RefSeen.Contains(RefMenu.Name) and not RefSeen.Contains(RefButton.Name), RefSeen + ' -> ' + RefShown);
    var BoolRow := ValueInspector.VisibleItem('Enabled');
    var Toggled := False;
    var BoolPopup := False;
    var BoolChoices := '';
    if Assigned(BoolRow) then
    begin
      ValueInspector.SelectItem(BoolRow);
      ValueInspector.DblClick;
      Toggled := not RefButton.Enabled;
      BoolRow := ValueInspector.VisibleItem('Enabled');
      ValueInspector.SelectItem(BoolRow);
      var BoolIndex := ValueInspector.ItemIndex(BoolRow);
      ValueInspector.EnsureVisible(BoolIndex);
      var Arrow := ValueInspector.BooleanButtonRect(BoolIndex);
      if not Arrow.IsEmpty then
      begin
        Vcl.Base.Forms.Queue(procedure
          begin
            BoolPopup := HasActivePopupControl;
            for var I := 0 to ValueInspector.ControlCount - 1 do
              if (ValueInspector.Controls[I] is TInspectorComboEdit) and ValueInspector.Controls[I].Visible then
              begin
                var Choices := TInspectorComboEdit(ValueInspector.Controls[I]);
                BoolChoices := Choices.Items.CommaText;
                Choices.ItemIndex := Choices.Items.IndexOf('True');
                ValueInspector.CommitEdit;
                Break;
              end;
            CloseUnrelatedPopups(nil);
          end);
        ValueInspector.MouseDown(mbLeft, [], (Arrow.Left + Arrow.Right) div 2, (Arrow.Top + Arrow.Bottom) div 2);
        Pump;
      end;
    end;
    Check('inspector: Boolean double click and drop-down',
      Toggled and BoolPopup and (BoolChoices = 'False,True') and RefButton.Enabled, BoolChoices);
    Design.Designer.Select(RefButton);
    Design.Designer.DeleteSelected;
    Design.Surface.FindComponent(RefMenu.Name).Free;
    Design.Designer.Select(NameEdit);
    Pump;
    { and one of a data module beside the form: named "Module.Name" in the file, nothing linked }
    var ModuleUnit := ExtractFilePath(Design.FileName) + 'SelfModule.pas';
    TFile.WriteAllText(ModuleUnit, 'unit SelfModule; interface type TSelfModule1 = class(TDataModule) end; implementation end.');
    TFile.WriteAllText(ChangeFileExt(ModuleUnit, '.form'),
      'format 1'#10#10'form SelfModule1: TSelfModule1 {'#10'  ModuleMenu1: TPopupMenu {'#10'  }'#10'}'#10);
    try
      ExecuteCommand('designer.add', '{"class":"TButton","x":40,"y":60}');
      Pump;
      var Linked := TButton(Design.Designer.Selected);
      var Offered := 'no drop-down';
      for var Item in ValueInspector.VisibleItems do
        if SameText(Item.Caption, 'PopupMenu') then
        begin
          ValueInspector.BeginEdit(Item);
          Pump;
          for var I := 0 to ValueInspector.ControlCount - 1 do
            if (ValueInspector.Controls[I] is TInspectorComboEdit) and ValueInspector.Controls[I].Visible then
            begin
              var Choices := TInspectorComboEdit(ValueInspector.Controls[I]);
              Offered := Choices.Items.CommaText;
              Choices.ItemIndex := Choices.Items.IndexOf('SelfModule1.ModuleMenu1');
              ValueInspector.CommitEdit;
              Break;
            end;
          Pump;
          Break;
        end;
      var Written := Design.Designer.Save;
      var Shown := '';
      for var Item in ValueInspector.VisibleItems do
        if SameText(Item.Caption, 'PopupMenu') then
          Shown := TInspectorAccess(ValueInspector).EditorFor(Item).GetValueText;
      var Reopened := TDesignedForm.Create(Vcl.Base.Forms.TForm.Create(Shell), Written, Design.FileName, []);
      var Kept := Written.Contains('PopupMenu = SelfModule1.ModuleMenu1') and (Length(Reopened.Diagnostics) = 0) and
        Reopened.Save.Contains('PopupMenu = SelfModule1.ModuleMenu1');
      Reopened.Root.Free;
      Reopened.Free;
      Check('inspector: a data module''s component is offered and kept', Kept and (Shown = 'SelfModule1.ModuleMenu1'),
        Offered + ' -> ' + Shown);
      Design.Designer.Select(Linked);
      Design.Designer.DeleteSelected;
      Design.Designer.Select(NameEdit);
      Pump;
    finally
      System.SysUtils.DeleteFile(ModuleUnit);
      System.SysUtils.DeleteFile(ChangeFileExt(ModuleUnit, '.form'));
    end;
    { the inspector's component list follows the selection, a non-visual component's too, and choosing there
      selects it }
    ExecuteCommand('designer.add', '{"class":"TPopupMenu","x":300,"y":16}');
    Pump;
    var ListedMenu := Design.Designer.ComponentOf(Design.Designer.Selected);
    var Followed := Shell.Instances.Text;
    Design.Designer.Select(NameEdit);
    Pump;
    Shell.Instances.ItemIndex := Shell.Instances.Items.IndexOf(ListedMenu.Name + ': ' + ListedMenu.ClassName);
    Shell.InstancesChange(Shell.Instances);
    Pump;
    var ChosenThere := Design.Designer.ComponentOf(Design.Designer.Selected) = ListedMenu;
    Check('inspector: the component list follows a non-visual selection', ChosenThere and
      Followed.StartsWith(ListedMenu.Name + ':') and Shell.Instances.Text.StartsWith(ListedMenu.Name + ':') and
      (Shell.Inspector.Component = ListedMenu), Followed + ' / ' + Shell.Instances.Text);
    Design.Designer.DeleteSelected;
    Design.Designer.Select(NameEdit);
    Pump;
    { a page control's pages are not on the palette: a form file with them is designed all the same }
    var Paged := TDesignedForm.Create(Vcl.Base.Forms.TForm.Create(Shell), 'format 1'#10#10'form Paged: TPaged {'#10 +
      '  Pages: TPageControl {'#10'    FirstPage: TPageTabSheet {'#10'      Caption = "one"'#10'    }'#10'  }'#10'}'#10,
      Design.FileName, []);
    Check('designer: tab pages are read from the form file', (Length(Paged.Diagnostics) = 0) and
      Paged.Save.Contains('FirstPage: TPageTabSheet'),
      if Length(Paged.Diagnostics) > 0 then Paged.Diagnostics[0].ToText else 'ok');
    Paged.Root.Free;
    Paged.Free;
    { a tree view's nodes have their own editor: the tree as it is, a child added under the chosen node, moved and
      deleted - and the form file keeps the levels }
    ExecuteCommand('designer.add', '{"class":"TTreeView","x":40,"y":60}');
    Pump;
    var TreeHost := TTreeView(Design.Designer.Selected);
    var NodeEditor := TInspectorCollectionDialog.NewFor(TreeHost.RootNodes);
    try
      var TreeOk := NodeEditor is TInspectorTreeNodesDialog;
      var EditsSeen := '';
      if TreeOk then
      begin
        var NodesDialog := TInspectorTreeNodesDialog(NodeEditor);
        NodesDialog.Show;
        Pump;
        NodesDialog.AddChild;      { nothing chosen: a top node }
        var Top := NodesDialog.Current;
        Top.Text := 'Top';
        NodesDialog.AddChild;
        NodesDialog.Current.Text := 'First';
        NodesDialog.Choose(Top);
        NodesDialog.AddChild;
        NodesDialog.Current.Text := 'Second';
        NodesDialog.Choose(NodesDialog.Current);
        var Levels := Design.Designer.Save;
        TreeOk := (TreeHost.RootNodes.Count = 1) and (Top.Children.Count = 2) and Levels.Contains('Text = "Top"') and
          Levels.Contains('Children = [') and Levels.Contains('Text = "Second"');
        { read again by the form loader: the levels there }
        var Again := TDesignedForm.Create(Vcl.Base.Forms.TForm.Create(Shell), Levels, Design.FileName, []);
        try
          var Reread := TTreeView(Again.Root.FindComponent(TreeHost.Name));
          TreeOk := TreeOk and (Length(Again.Diagnostics) = 0) and Assigned(Reread) and (Reread.RootNodes.Count = 1) and
            (Reread.RootNodes[0].Children.Count = 2) and (Reread.RootNodes[0].Children[1].Text = 'Second');
        finally
          var AgainRoot := Again.Root;
          Again.Free;
          AgainRoot.Free;
        end;
        { typed in the dialog's inspector, and by F2 in its tree: the tree shows the new texts }
        var NodeInspector: TInspectorAccess := nil;
        for var I := 0 to NodesDialog.ComponentCount - 1 do
          if NodesDialog.Components[I] is TObjectInspector then
            NodeInspector := TInspectorAccess(NodesDialog.Components[I]);
        for var Item in NodeInspector.VisibleItems do
          if SameText(Item.Caption, 'Text') then
          begin
            NodeInspector.BeginEdit(Item);
            Break;
          end;
        Pump;
        { the dialog is not the active window here: the value's box found and given the keyboard }
        var Box: Vcl.Edit.TCustomEdit := nil;
        for var I := 0 to NodeInspector.ControlCount - 1 do
          if (NodeInspector.Controls[I] is Vcl.Edit.TCustomEdit) and NodeInspector.Controls[I].Visible then
            Box := Vcl.Edit.TCustomEdit(NodeInspector.Controls[I]);
        if Assigned(Box) then
        begin
          Box.Text := 'Typed';
          NodeInspector.CommitEdit;
          Pump;
        end;
        var Typed := NodesDialog.Tree.RootNodes[0].Children[1].Text;
        NodesDialog.Tree.BeginNodeEdit(NodesDialog.Tree.RootNodes[0].Children[0]);
        Pump;
        var NodeBox: Vcl.Edit.TCustomEdit := nil;
        for var I := 0 to NodesDialog.Tree.ControlCount - 1 do
          if (NodesDialog.Tree.Controls[I] is Vcl.Edit.TCustomEdit) and NodesDialog.Tree.Controls[I].Visible then
            NodeBox := Vcl.Edit.TCustomEdit(NodesDialog.Tree.Controls[I]);
        if Assigned(NodeBox) then
          NodeBox.Text := 'Renamed';
        NodesDialog.Tree.EndNodeEdit(True);
        Pump;
        var Renamed := Top.Children[0].Text;
        { dragged to the top level, above its parent }
        var Dragged := NodesDialog.Tree.RootNodes[0].Children[1];
        NodesDialog.Tree.MoveNode(Dragged, nil, 0);
        NodesDialog.Tree.OnNodeMoved(Dragged);
        Pump;
        var MovedOk := (TreeHost.RootNodes.Count = 2) and (TreeHost.RootNodes[0].Text = 'Typed') and (Top.Children.Count = 1);
        NodesDialog.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'propedit-nodes.bmp');
        EditsSeen := Format('typed %s, renamed %s, moved %s', [Typed, Renamed, BoolToStr(MovedOk, True)]);
        TreeOk := TreeOk and (Typed = 'Typed') and (Renamed = 'Renamed') and MovedOk;
      end;
      Check('tree node editor: levels, kept in the form file', TreeOk, NodeEditor.ClassName + ' ' + EditsSeen);
    finally
      NodeEditor.Free;
    end;
    Design.Designer.Select(TreeHost);
    Design.Designer.DeleteSelected;
    Pump;
    Design.Designer.Select(NameEdit);
    { the designer through commands: add, a property, the form text }
    { a non-visual component: a tile, the inspector on the timer, its place in the form text; then gone again }
    var TimerName := ExecuteCommand('designer.add', '{"class":"TTimer","x":200,"y":120}');
    { painted with its tile and name under it (a weight-0 style once failed here) }
    Shell.FormDesigner.LastDesign.Surface.RequestPaint;
    Pump;
    var TimerText := ExecuteCommand('designer.formText');
    var TimerInspected := Assigned(Shell.Inspector.Component) and (Shell.Inspector.Component.ClassName = 'TTimer');
    var TileShown := Shell.FormDesigner.LastDesign.Designer.Selected is TComponentTile;
    { hidden (the form's menu) and shown again }
    var TimerTile := Shell.FormDesigner.LastDesign.Designer.Selected;
    ExecuteCommand('designer.hideNonVisual');
    var HiddenOk := not TimerTile.Visible and (Shell.FormDesigner.LastDesign.Designer.Selected <> TimerTile);
    ExecuteCommand('designer.hideNonVisual');
    Check('hide non-visual components', HiddenOk and TimerTile.Visible and Shell.Options.ShowNonVisual, '');
    Shell.FormDesigner.LastDesign.Designer.Select(TimerTile);
    { the tiles show the palette's icons, not the class's letters }
    var Iconed := Assigned(TComponentTile(TimerTile).Icon);
    for var DataClass in ['TDatabase', 'TQuery', 'TTable', 'TDataSource'] do
    begin
      ExecuteCommand('designer.add', '{"class":"' + DataClass + '","x":' + IntToStr(40 + 48 * Length(DataClass) mod 5) + ',"y":200}');
      var Added := Shell.FormDesigner.LastDesign.Designer.Selected;
      Iconed := Iconed and (Added is TComponentTile) and Assigned(TComponentTile(Added).Icon);
    end;
    var Placed := Shell.FormDesigner.LastDesign.Designer.NonVisualComponents;
    for var I := 1 to High(Placed) do
      Shell.FormDesigner.LastDesign.Designer.TileOf(Placed[I]).SetBounds(24 + 80 * (I - 1), 200, 28, 28);
    Shell.FormDesigner.LastDesign.Surface.RequestPaint;
    Pump;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'tiles.bmp');
    Check('non-visual component icons', Iconed, IntToStr(Length(Placed)) + ' tiles');
    { none registered: the default picture, never nothing }
    var DefaultPicture := FormClassIcon(TUnpictured);
    Check('default component icon', DefaultPicture.Contains('<path') and (DefaultPicture <> FormClassIcon(Vcl.Buttons.TButton)) and
      (FormClassIcon(TPictured) = FormClassIcon(Vcl.Buttons.TButton)), '');
    for var I := 1 to High(Placed) do
    begin
      Shell.FormDesigner.LastDesign.Designer.Select(Shell.FormDesigner.LastDesign.Designer.TileOf(Placed[I]));
      Shell.FormDesigner.LastDesign.Designer.DeleteSelected;
    end;
    { a component freed past the designer (its owner, an editor): its tile lets go, the form still paints }
    var LooseName := ExecuteCommand('designer.add', '{"class":"TTimer","x":320,"y":200}').Trim(['"']);
    var LooseTile := TComponentTile(Shell.FormDesigner.LastDesign.Designer.Selected);
    Shell.FormDesigner.LastDesign.Designer.Select(nil);
    Shell.FormDesigner.LastDesign.Surface.FindComponent(LooseName).Free;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'tiles-freed.bmp');
    Check('a freed component leaves no tile', (LooseTile.Component = nil) and not LooseTile.Visible, LooseName);
    Shell.FormDesigner.LastDesign.Designer.Select(TimerTile);
    { the creation order: a second one put first - the form text has it first }
    ExecuteCommand('designer.add', '{"class":"TTimer","x":260,"y":120}');
    var NonVisual := Shell.FormDesigner.LastDesign.Designer.NonVisualComponents;
    var Reordered := False;
    if Length(NonVisual) = 2 then
    begin
      Shell.FormDesigner.LastDesign.Designer.SetCreationOrder([NonVisual[1], NonVisual[0]]);
      var OrderText := ExecuteCommand('designer.formText');
      Reordered := (Pos('Timer2: TTimer', OrderText) > 0) and (Pos('Timer2: TTimer', OrderText) < Pos('Timer1: TTimer', OrderText));
      Shell.FormDesigner.LastDesign.Designer.DeleteSelected;
    end;
    Check('creation order', Reordered, IntToStr(Length(NonVisual)) + ' non-visual');
    { bring to front, send to back: the form text's order; the tab order stays }
    begin
      var Restacked := Shell.FormDesigner.LastDesign;
      var Names: TArray<string> := nil;
      for var I := 0 to 2 do
        Names := Names + [ExecuteCommand('designer.add', Format('{"class":"TEdit","x":%d,"y":300}', [16 + I * 130])).Trim(['"'])];
      var TabbedNames := function: string
        begin
          Result := '';
          for var Control in Shell.TabStops(Restacked.Surface) do
            for var Name in Names do
              if Control.Name = Name then
                Result := Result + Name + ' ';
        end;
      var PlaceOf := function(const AName: string): Integer
        begin
          Result := Pos(AName + ': TEdit', ExecuteCommand('designer.formText'));
        end;
      var TabsBefore := TabbedNames();
      Restacked.Designer.Select(Vcl.Base.Controls.TControl(Restacked.Surface.FindComponent(Names[0])));
      Restacked.Designer.BringSelectionToFront;
      var IsInFront := PlaceOf(Names[0]) > PlaceOf(Names[2]);
      var TabsAfter := TabbedNames();
      Restacked.Designer.SendSelectionToBack;
      Check('bring to front is saved, the tab order stays', IsInFront and (PlaceOf(Names[0]) < PlaceOf(Names[1])) and
        (TabsBefore <> '') and (TabsAfter = TabsBefore) and (TabbedNames() = TabsBefore), TabsBefore + '/ ' + TabsAfter);
      for var Name in Names do
      begin
        Restacked.Designer.Select(Vcl.Base.Controls.TControl(Restacked.Surface.FindComponent(Name)));
        Restacked.Designer.DeleteSelected;
      end;
    end;
    Shell.FormDesigner.LastDesign.Designer.Select(Shell.FormDesigner.LastDesign.Designer.TileOf(Shell.FormDesigner.LastDesign.Surface.FindComponent('Timer1')));
    var TimerGone := Shell.FormDesigner.LastDesign.Designer.DeleteSelected and (Shell.FormDesigner.LastDesign.Surface.FindComponent('Timer1') = nil);
    Check('non-visual component', (TimerName.Trim(['"']) = 'Timer1') and (Pos('Timer1: TTimer', TimerText) > 0) and
      (Pos('DesignPosition = (200, 120)', TimerText) > 0) and TimerInspected and TileShown and TimerGone,
      Format('name=%s inspected=%s tile=%s gone=%s text=%s', [TimerName, BoolToStr(TimerInspected, True), BoolToStr(TileShown, True),
      BoolToStr(TimerGone, True), Copy(TimerText, Pos('Timer1', TimerText), 120)]));
    var AddedName := ExecuteCommand('designer.add', '{"class":"TLabel","x":16,"y":100}');
    ExecuteCommand('designer.setProperty', '{"component":"Label1","property":"Caption","value":"주소"}');
    var FormText := ExecuteCommand('designer.formText');
    var DesignerState := ExecuteCommand('designer.state');
    Check('designer commands', (AddedName = '"Label1"') and (Pos('Caption = \"주소\"', FormText) > 0) and
      (Pos('"name":"Label1"', DesignerState) > 0), Copy(FormText, 1, 200));

    { the form checks: a label's access key shared with a button and no FocusControl; the fix links the label to
      the edit beside it and puts the tab order by place (the tab orders put back after, for the save below) }
    var KeptTabOrders := TStringList.Create;
    try
      for var Index := 0 to Design.Surface.ComponentCount - 1 do
        if Design.Surface.Components[Index] is Vcl.Base.Controls.TControl then
          KeptTabOrders.AddObject(Design.Surface.Components[Index].Name,
            TObject(NativeInt(Vcl.Base.Controls.TControl(Design.Surface.Components[Index]).TabOrder)));

      ExecuteCommand('designer.setProperty', '{"component":"Label1","property":"Caption","value":"이름(&N)"}');
      var CheckEdit := ExecuteCommand('form.add', '{"class":"TEdit","x":120,"y":100}').Trim(['"']);
      var CheckButton := ExecuteCommand('form.add', '{"class":"TButton","x":16,"y":160}').Trim(['"']);
      ExecuteCommand('designer.setProperty', '{"component":"' + CheckButton + '","property":"Caption","value":"다음(&N)"}');
      { Tab: the button first, then the two edits - not their places' order }
      ExecuteCommand('designer.setProperty', '{"component":"' + CheckButton + '","property":"TabOrder","value":"0"}');
      ExecuteCommand('designer.setProperty', '{"component":"NameEdit","property":"TabOrder","value":"1"}');
      ExecuteCommand('designer.setProperty', '{"component":"' + CheckEdit + '","property":"TabOrder","value":"2"}');

      var Found := ExecuteCommand('form.check', '{"report":false}');
      var Fixes := ExecuteCommand('form.fix');
      var FocusName := ExecuteCommand('form.getProperty', '{"component":"Label1","property":"FocusControl"}');
      var Again := ExecuteCommand('form.check', '{"report":false}');
      Check('form checks: access keys, FocusControl, tab order', Found.Contains('"kind":"accessKey"') and
        Found.Contains('"kind":"focusControl"') and Found.Contains('"kind":"tabOrder"') and
        (FocusName = '"' + CheckEdit + '"') and Again.Contains('"kind":"accessKey"') and
        not Again.Contains('"kind":"focusControl"') and not Again.Contains('"kind":"tabOrder"'),
        Found + ' / ' + Fixes + ' / ' + FocusName + ' / ' + Again);
      if GetEnvironmentVariable('LUMI_SHOT') = 'taborder' then
      begin
        TabOrderShotTimer := SetTimer(0, 0, 700, @TabOrderShotTick);
        Vcl.Base.Forms.Application.Unattended := False;
        try
          Shell.FormDesigner.TabOrderDialog;
        finally
          Vcl.Base.Forms.Application.Unattended := True;
        end;
      end;

      { naming rules (the project's .lumi\naming.json): Edit1 found, renamed (this form has no unit: its code below, Form1) }
      var RulesFile := TPath.Combine(Shell.FFolder, '.lumi\naming.json');
      ForceDirectories(ExtractFileDir(RulesFile));
      TFile.WriteAllText(RulesFile, '{"prefixes":{"TLabel":"lbl"}}', TEncoding.UTF8);
      var NamedFound := ExecuteCommand('form.check', '{"report":false}');
      var RenameResult := ExecuteCommand('form.renameComponent', '{"name":"' + CheckEdit + '","newName":"edtName"}');
      var NamedAgain := ExecuteCommand('form.check', '{"report":false}');
      var RulesShown := ExecuteCommand('form.namingRules');
      TFile.Delete(RulesFile);
      Check('form naming rules and rename', NamedFound.Contains('"component":"' + CheckEdit + '"') and
        NamedFound.Contains('"kind":"name"') and (Design.Surface.FindComponent('edtName') <> nil) and
        not NamedAgain.Contains('"component":"edtName"') and NamedAgain.Contains('"component":"Label1"') and
        RulesShown.Contains('"TLabel":"lbl"') and RulesShown.Contains('"enabled":true'),
        NamedFound + ' / ' + RenameResult + ' / ' + NamedAgain);
      CheckEdit := 'edtName';

      { the label lets go of the edit before it goes }
      SetObjectProp(Design.Surface.FindComponent('Label1'), 'FocusControl', nil);
      ExecuteCommand('form.delete', '{"name":"' + CheckButton + '"}');
      ExecuteCommand('form.delete', '{"name":"' + CheckEdit + '"}');
      for var Index := 0 to KeptTabOrders.Count - 1 do
      begin
        var Control := Design.Surface.FindComponent(KeptTabOrders[Index]);
        if Control is Vcl.Base.Controls.TControl then
          Vcl.Base.Controls.TControl(Control).TabOrder := Integer(NativeInt(KeptTabOrders.Objects[Index]));
      end;
    finally
      KeptTabOrders.Free;
    end;

    ExecuteCommand('designer.select', '{"name":"Label1"}');
    Design.Designer.DeleteSelected;
    Design.Designer.Select(NameEdit);
    { the arrow beside the filter: up while a component waits to be placed; a click on it, or Esc on the form, selects again }
    var Arrow := Shell.PaletteArrow;
    var ArrowSteps := BoolToStr(Arrow.Down, True);
    Shell.FormDesigner.PalettePick(Shell.Palette, Vcl.Buttons.TButton);
    ArrowSteps := ArrowSteps + ' ' + BoolToStr(Arrow.Down, True);
    Arrow.Click;
    ArrowSteps := ArrowSteps + ' ' + BoolToStr(Arrow.Down and (Design.Designer.PlaceClass = nil), True);
    Arrow.Click;
    ArrowSteps := ArrowSteps + ' ' + BoolToStr(Arrow.Down, True);
    Shell.FormDesigner.PalettePick(Shell.Palette, Vcl.Buttons.TButton);
    Design.Designer.KeyDown(VK_ESCAPE, False, False, False);
    ArrowSteps := ArrowSteps + ' ' + BoolToStr(Arrow.Down and (Design.Designer.PlaceClass = nil) and
      (Shell.Palette.SelectedClass = nil), True);
    Check('palette: back to selecting', ArrowSteps = 'True False True True True', ArrowSteps);
    Design.Designer.PlaceClass := Vcl.Buttons.TButton;
    Shell.OpenFile(TPath.Combine(Shell.FFolder, 'Hello.pas'));
    var DesignCount := Design.Surface.ComponentCount;
    Shell.FormDesigner.PalettePlace(Shell.Palette, Vcl.Buttons.TButton);
    Check('palette inactive in code', not Shell.Palette.Enabled and not Shell.PaletteFilter.Enabled and
      (Design.Designer.PlaceClass = nil) and (Design.Surface.ComponentCount = DesignCount), '');
    Check('back to the code: the design hides', not Design.Backdrop.Visible and (Shell.FormDesigner.ActiveDesign = nil), '');
    Check('unit toolbar inside the tab', (Shell.ContextTools.Parent = Shell.Tabs.ActivePage) and
      Shell.ContextTools.Visible and Shell.CodeTools.Visible and not Design.ActionBar.Visible and
      (Shell.ActiveEditor.Top >= Shell.ContextTools.Height), '');
    Pump;
    var MissingCodeTips := '';
    for var Index := 0 to Shell.CodeTools.Items.Count - 1 do
    begin
      var Button := Shell.CodeTools.Items[Index];
      if Button.ItemType <> tisButton then
        Continue;
      var Bounds := Button.Bounds;
      var At := Shell.CodeTools.ClientToScreen(Point(Bounds.Left + Bounds.Width div 2,
        Bounds.Top + Bounds.Height div 2));
      if (Button.Hint = '') or (Application.HintAt(At) = '') then
        MissingCodeTips := MissingCodeTips + Button.Name + ' ';
    end;
    Check('code toolbar hover tooltips', MissingCodeTips = '', MissingCodeTips);
    Shell.Tabs.ActivePage := Design.Page;
    Shell.FormDesigner.PlaceDesigns;
    Check('palette active in a form', Shell.Palette.Enabled and Shell.PaletteFilter.Enabled and
      Shell.Palette.AllowsClass(Vcl.Buttons.TButton) and Shell.Palette.AllowsClass(Vcl.Timers.TTimer), '');
    Design.Designer.MoveSelected(4, 0);
    Shell.SaveAll;
    var SavedForm := TFile.ReadAllText(TPath.Combine(Shell.FFolder, 'Main.form'), TEncoding.UTF8);
    { the edit's height is its density's (SC's Loaded, as in Delphi), not the file's 28 }
    Check('design save', SavedForm = MainFormText.Replace('(16, 48, 200, 28', Format('(20, 48, 200, %d', [NameEdit.Height])),
      SavedForm.Replace(#10, ' / '));
    { the structure: the form's components; the palette adds to the design }
    var StructureRoot := TTreeNode(Shell.Structure.RootNodes[0]);
    Check('structure', (StructureRoot.Text = 'Main') and (StructureRoot.Children.Count = 2), 'children=' + IntToStr(StructureRoot.Children.Count));
    var ButtonIndex := 0;
    Shell.FormDesigner.PalettePlace(Shell.Palette, Vcl.Buttons.TButton);
    Check('palette', (ButtonIndex >= 0) and (Design.Surface.FindComponent('Button1') <> nil) and
      (TTreeNode(Shell.Structure.RootNodes[0]).Children.Count = 3), 'palette items=' + IntToStr(Length(Shell.Palette.VisibleNames)));
    Design.Designer.DeleteSelected;
    { the bar above the form follows the selection: the form's, a component's own verbs, several's alignment }
    var Captions := function: string
      begin
        Pump;
        Result := '';
        for var I := 0 to Design.Actions.Items.Count - 1 do
        begin
          var Item := Design.Actions.Items[I];
          var Text := if Item.Caption <> '' then Item.Caption else Item.Hint;
          if Text <> '' then
            Result := Result + '[' + Text + ']';
        end;
      end;
    Design.Designer.Select(nil);
    var ForForm := Captions();
    var Under := (Design.ActionBar.Parent = Shell.ContextTools) and
      (Shell.ContextTools.Parent = Design.Page) and Shell.ContextTools.Visible and Design.ActionBar.Visible and
      not Shell.CodeTools.Visible and (Design.Backdrop.Top >= Shell.ContextTools.Height);
    var PagesName := ExecuteCommand('designer.add', '{"class":"TPageControl","x":40,"y":150}').Trim(['"']);
    var ForPages := Captions();
    var PagesVerbs := Shell.FormDesigner.DesignVerbs(Design);
    Design.Designer.SelectComponent(Design.Surface.FindComponent(PagesName));
    var VerbsShown := Length(PagesVerbs) > 0;
    for var VerbText in PagesVerbs do
      VerbsShown := VerbsShown and ForPages.Contains('[' + PlainCaption(VerbText) + ']');
    { the bar's own Delete removes the selected component }
    var DeleteShown := False;
    for var I := 0 to Design.Actions.Items.Count - 1 do
      if (Design.Actions.Items[I].Hint = PlainCaption(SRes(@SCmdEditDelete))) and Design.Actions.Items[I].Enabled then
        DeleteShown := True;
    ExecuteCommand('edit.delete');
    DeleteShown := DeleteShown and (Design.Surface.FindComponent(PagesName) = nil);
    Design.Designer.Select(NameEdit);
    Design.Designer.ToggleSelection(Design.Surface.FindComponent('OkButton') as Vcl.Base.Controls.TControl);
    var ForTwo := Captions();
    Design.Designer.Select(nil);
    Check('designer action bar', Under and DeleteShown and (Design.FindEdit = nil) and
      ForForm.Contains('[' + PlainCaption(SRes(@SCmdEditTabOrder)).TrimRight(['.']) + ']') and VerbsShown and
      ForTwo.Contains('[' + PlainCaption(SRes(@SAlignBarLefts)).TrimRight(['.']) + ']') and
      not ForTwo.Contains('[' + PlainCaption(SRes(@SCmdEditTabOrder)).TrimRight(['.']) + ']'),
      Format('form %s / pages %s / two %s', [ForForm, ForPages, ForTwo]));
    { each button's tooltip: the hint window's request on the button's place answers its text. The buttons get their
      places when the bar is painted, which has not come yet at times }
    Design.Actions.Invalidate;
    var BarPainted := GetTickCount64 + 3000;
    while (Design.Actions.Items.Count > 0) and Design.Actions.Items[0].Bounds.IsEmpty and (GetTickCount64 < BarPainted) do
    begin
      Application.ProcessMessages;
      Sleep(10);
    end;
    var TipsMissing := '';
    for var I := 0 to Design.Actions.Items.Count - 1 do
    begin
      var Button := Design.Actions.Items[I];
      { those a narrow window folds into the bar's own menu have no place on it }
      if (Button.ItemType <> tisButton) or Button.Overflowed then
        Continue;
      var Tip := Default(THintInfo);
      Tip.CursorPos := Point(Button.Bounds.Left + Button.Bounds.Width div 2, Button.Bounds.Top + Button.Bounds.Height div 2);
      var Answer := Design.Actions.Perform(CM_HINTSHOW, 0, LPARAM(@Tip));
      if (Answer <> 0) or (Tip.HintStr = '') then
        TipsMissing := TipsMissing + Button.Hint + ' ';
    end;
    Check('designer action bar tooltips', (Design.Actions.Items.Count > 0) and (TipsMissing = ''),
      $'{Design.Actions.Items.Count} buttons, bar {Design.Actions.Width} x {Design.Actions.Height}, shown {Design.Actions.Showing}, the first at {Design.Actions.Items[0].Bounds.Left}..{Design.Actions.Items[0].Bounds.Right}: ' + TipsMissing);
    { the hover's way to it: the control and the hint at a screen point over the first button }
    var HoverTip := '';
    for var I := 0 to Design.Actions.Items.Count - 1 do
      if Design.Actions.Items[I].ItemType = tisButton then
      begin
        var Spot := Design.Actions.ClientToScreen(Point(Design.Actions.Items[I].Bounds.Left + 4, Design.Actions.Items[I].Bounds.Top + 4));
        HoverTip := Application.HintAt(Spot);
        Break;
      end;
    Check('hover tooltip reaches a bar button', HoverTip <> '', 'screen hint "' + HoverTip + '"');
  end;

end;

{ the components' own editors: menus, quick edit, action lists, data sources }
procedure TestComponentEditors;
begin
  var NewDesign := NewFormDesign;
  { the Align tool bar: its ten commands are there, titled }
  var AlignTitles := 0;
  for var AlignId in ['lefts', 'centers', 'centerAcross', 'spaceAcross', 'rights', 'tops', 'middles', 'centerDown', 'spaceDown', 'bottoms'] do
    if Assigned(FindCommand('designer.align.' + AlignId)) and (FindCommand('designer.align.' + AlignId).Caption <> '') then
      Inc(AlignTitles);
  Check('align tool bar', AlignTitles = 10, IntToStr(AlignTitles));
  { component editors: an image's verb on top of the menu }
  ExecuteCommand('designer.add', '{"class":"TImage","x":300,"y":16}');
  var ImageVerbs := Shell.FormDesigner.DesignVerbs(NewDesign);
  Check('component editor verbs', (Length(ImageVerbs) = 1) and (ImageVerbs[0] = SRes(@SVerbLoadPicture)),
    string.Join(',', ImageVerbs) + ' sel=' + (if Assigned(NewDesign.Designer.Selected) then NewDesign.Designer.Selected.ClassName else 'nil'));
  NewDesign.Designer.DeleteSelected;
  { a menu's: the menu designer (the items' editor) }
  ExecuteCommand('designer.add', '{"class":"TPopupMenu","x":300,"y":16}');
  var MenuVerbs := Shell.FormDesigner.DesignVerbs(NewDesign);
  Check('component editor verbs: menu designer', (Length(MenuVerbs) = 1) and (MenuVerbs[0] = SRes(@SVerbMenuDesigner)),
    string.Join(',', MenuVerbs) + ' sel=' + (if Assigned(NewDesign.Designer.Selected) then NewDesign.Designer.Selected.ClassName else 'nil'));
  { a menu item's OnClick (the menu designer's event double click): the menu's name and the caption name the
    handler, the form file keeps it under the item's path }
  var MenuComponent := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  if MenuComponent is Vcl.Bar.TPopupMenu then
  begin
    var DesignedMenu := Vcl.Bar.TPopupMenu(MenuComponent);
    var MenuName := DesignedMenu.Name;
    DesignedMenu.AddItem('Open');
    Shell.CreateEventHandler(NewDesign, DesignedMenu.Items[0], 'OnClick');
    var MenuUnit := Shell.UnitText(ExtractFilePath(TPath.Combine(Shell.FFolder, 'Hello.pas')) + 'Unit1.pas');
    var MenuFormText := NewDesign.Designer.Save;
    var HandlerName := MenuName + 'OpenClick';
    Check('menu designer: an item''s handler', MenuUnit.Contains('procedure ' + HandlerName + '(Sender: TObject);') and
      MenuUnit.Contains('procedure TForm1.' + HandlerName + '(Sender: TObject);') and
      (NewDesign.Designed.Events.Values[MenuName + '.Items[0].OnClick'] = HandlerName) and
      MenuFormText.Contains('OnClick = ' + HandlerName), MenuFormText.Replace(#10, ' / '));
    { undone and redone: the form file read again keeps the item's handler (the design's table by its path) }
    var MenuDesignFile := NewDesign.FileName;
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, MenuDesignFile) then NewDesign := Open;
    Shell.FormDesigner.RedoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, MenuDesignFile) then NewDesign := Open;
    Check('menu designer: the handler read again', NewDesign.Designed.Events.Values[MenuName + '.Items[0].OnClick'] = HandlerName,
      NewDesign.Designed.Events.Text.Replace(#13#10, ' / '));

    { Show in Designer: from the component's field, from the handler of its item, from a name the form does not have }
    var CodeFile := ChangeFileExt(MenuDesignFile, '.pas');
    var CodeLines := Shell.UnitText(CodeFile).Replace(#13#10, #10).Split([#10]);
    var ShowAt := function(const AText: string; ASkip: Integer): string
      begin
        Result := 'no line ' + AText;
        NewDesign.Designer.SelectComponent(NewDesign.Surface);
        for var LineIndex := 0 to High(CodeLines) do
          if CodeLines[LineIndex].Contains(AText) then
          begin
            ExecuteCommand('editor.showInDesigner', Format('{"path":%s,"line":%d,"column":%d}', [JsonValueText(CodeFile),
              LineIndex + 1, Pos(AText, CodeLines[LineIndex]) + ASkip]));
            var Chosen := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
            Exit(if Assigned(Chosen) then Chosen.Name else '');
          end;
      end;
    var ByField := ShowAt(MenuName + ': TPopupMenu', 2);
    var ByHandler := ShowAt('TForm1.' + HandlerName, 9);
    var ByOther := ShowAt('implementation', 2);
    Check('show in designer', (ByField = MenuName) and (ByHandler = MenuName) and (ByOther <> MenuName) and
      (Shell.FormDesigner.ActiveDesign = NewDesign), ByField + ' / ' + ByHandler + ' / ' + ByOther);
    { undone: the handler, then the menu }
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, MenuDesignFile) then NewDesign := Open;
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, MenuDesignFile) then NewDesign := Open;
    Check('menu designer: the handler undone', not Shell.UnitText(ExtractFilePath(TPath.Combine(Shell.FFolder, 'Hello.pas')) + 'Unit1.pas').Contains(HandlerName) and
      (NewDesign.Surface.FindComponent(MenuName) = nil), '');
  end
  else
  begin
    Check('menu designer: an item''s handler', False, 'no menu selected');
    NewDesign.Designer.DeleteSelected;
  end;
  { one menu property: a control's PopupMenu takes the platform's menu, its items' shortcuts are found while the
    control has the keyboard, and a freed menu leaves it (SC's second property, ContextMenu, is gone) }
  var PopupHost := Vcl.Edit.TEdit.Create(nil);
  try
    PopupHost.Parent := Shell;
    var HostMenu := Vcl.Bar.TPopupMenu.Create(nil);
    var HostItem := HostMenu.AddItem('Probe', nil, 'Ctrl+Alt+Shift+K');
    { an item with nothing to run takes no key }
    HostItem.OnClick := procedure(Sender: TObject)
      begin
      end;
    { a key arrives for the form's window: the controls have none of their own }
    PopupHost.SetFocus;
    Pump;
    var HostKey: Word := Ord('K') or $2000 or $4000 or $8000;   { TShortCut: Shift, Ctrl, Alt }
    var Without := Vcl.Bar.TMenuKeys.FindShortcutItem(Shell, Shell.Handle, HostKey) = HostItem;
    PopupHost.PopupMenu := HostMenu;
    var Found := Vcl.Bar.TMenuKeys.FindShortcutItem(Shell, Shell.Handle, HostKey) = HostItem;
    HostMenu.Free;
    Check('popup menu: one property, its shortcuts', not Without and Found and (PopupHost.PopupMenu = nil) and
      (GetPropInfo(PopupHost, 'ContextMenu') = nil), Format('without %s with %s', [BoolToStr(Without, True), BoolToStr(Found, True)]));
  finally
    PopupHost.Free;
  end;
  { the menu designer's window: the top level's items on the left, the chosen one's properties on the right (an
    item's Items: the level under it) - shown modeless here (out: menueditor.bmp) }
  var EditedMenu := Vcl.Bar.TPopupMenu.Create(nil);
  var MenuEditorShown := False;
  try
    EditedMenu.AddItem('Open', nil, 'Ctrl+O');
    EditedMenu.AddSeparator;
    EditedMenu.AddSubmenu('Recent').Items.Add.Caption := 'a.txt';
    var MenuEditorWindow := TInspectorCollectionDialog.CreateFor(EditedMenu.Items);
    try
      MenuEditorWindow.Show;
      Pump;
      var MenuEditorShot := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'menueditor.bmp';
      System.SysUtils.DeleteFile(MenuEditorShot);
      MenuEditorWindow.SaveScreenshot(MenuEditorShot);
      MenuEditorShown := FileExists(MenuEditorShot);
    finally
      MenuEditorWindow.Free;
    end;
  finally
    EditedMenu.Free;
  end;
  Check('menu designer: its window', MenuEditorShown, '');
  { the menu designer as Delphi's: a double click opens it beside the IDE (not modal), deleting the menu closes it }
  var ModelessStage := 'add';
  try
    ExecuteCommand('designer.add', '{"class":"TPopupMenu","x":300,"y":16}');
    ModelessStage := 'open';
    var OpenedMenu := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
    { its class now: deleted below, the object is gone (only compared by address after that) }
    var OpenedMenuClass := if Assigned(OpenedMenu) then OpenedMenu.ClassName else 'nil';
    var OpenError := '';
    try
      Shell.FormDesigner.DesignDefaultAction(NewDesign.Designer);
    except
      on E: Exception do
        OpenError := E.ClassName + ': ' + E.Message;
    end;
    ModelessStage := 'pump';
    Pump;
    ModelessStage := 'look';
    var DesignerWindow := TInspectorCollectionDialog(DesignWindowOf(OpenedMenu));
    { The modeless editor must be both visible to Windows and focusable to the controls. }
    var OpenedModeless := Assigned(DesignerWindow) and not (fsModal in DesignerWindow.FormState);
    var WindowRect: TRect;
    var OnScreen := Assigned(DesignerWindow) and DesignerWindow.Visible and DesignerWindow.HandleAllocated and
      IsWindowVisible(DesignerWindow.Handle) and Winapi.Windows.GetWindowRect(DesignerWindow.Handle, @WindowRect);
    OnScreen := OnScreen and (Winapi.Windows.MonitorFromRect(@WindowRect, MONITOR_DEFAULTTONULL) <> 0);
    ModelessStage := 'delete';
    NewDesign.Designer.DeleteSelected;
    ModelessStage := 'pump after delete';
    Pump;
    ModelessStage := 'check';
    var StillOpen := DesignWindowOf(OpenedMenu) <> nil;
    Check('menu designer: beside the IDE, closed with the menu', OpenedModeless and OnScreen and not StillOpen,
      Format('opened %s (on screen %s), still open %s, menu %s, window %s %s', [BoolToStr(OpenedModeless, True), BoolToStr(OnScreen, True), BoolToStr(StillOpen, True),
      OpenedMenuClass, if StillOpen then 'yes' else 'gone', OpenError]) +
      Format(' (%d,%d)-(%d,%d)', [WindowRect.Left, WindowRect.Top, WindowRect.Right, WindowRect.Bottom]));
  except
    on E: Exception do
      Check('menu designer: beside the IDE, closed with the menu', False, ModelessStage + ': ' + E.ClassName + ': ' + E.Message);
  end;
  ExecuteCommand('designer.add', '{"class":"TMenuBar","x":30,"y":90}');
  var BarDesignerComponent := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  var BarIsAligned := False;
  var DedicatedMenuWorks := False;
  var RightClickMenuWorks := False;
  var MenuMissed := '';
  var CollectionMenuWorks := False;
  if BarDesignerComponent is TMenuBar then
  begin
    var Bar := TMenuBar(BarDesignerComponent);
    BarIsAligned := (Bar.Align = alTop) and (Bar.Top = 0);
    var FileItem := Bar.Items.Add;
    FileItem.Caption := 'File';
    FileItem.AddItem('First', nil);
    var Second := FileItem.AddItem('Second', nil);
    NewDesign.Designed.Events.Values[DesignEventPath(Second) + '.OnClick'] := 'BarTestClick';
    Shell.FormDesigner.DesignDefaultAction(NewDesign.Designer);
    Pump;
    var Window := TInspectorCollectionDialog(DesignWindowOf(Bar));
    if Assigned(Window) and (Window.ClassName = 'TMenuBarEditorDialog') then
    begin
      var MenuList: TListView := nil;
      var MenuHasLocalInspector := False;
      for var Index := 0 to Window.ComponentCount - 1 do
      begin
        var Child := Window.Components[Index];
        if Child is TListView then
          MenuList := TListView(Child)
        else if Child is TObjectInspector then
          MenuHasLocalInspector := True;
      end;
      var Tools := TToolBar(Window.FindComponent('CollectionTools'));
      var MoveUp: TToolItem := nil;
      var AddChild: TToolItem := nil;
      var AddSeparator: TToolItem := nil;
      var OpenTemplate, SaveTemplate: TToolItem := nil;
      if Assigned(Tools) then
        for var Index := 0 to Tools.Items.Count - 1 do
        begin
          var MenuTool := Tools.Items[Index];
          if MenuTool.IconName = 'arrow-up' then
            MoveUp := MenuTool
          else if MenuTool.IconName = 'tab-next' then
            AddChild := MenuTool
          else if MenuTool.IconName = 'line' then
            AddSeparator := MenuTool
          else if MenuTool.IconName = 'folder-open' then
            OpenTemplate := MenuTool
          else if MenuTool.IconName = 'file-save' then
            SaveTemplate := MenuTool;
        end;
      if Assigned(MenuList) and Assigned(MoveUp) and Assigned(AddChild) and Assigned(AddSeparator) then
      begin
        MenuList.SelectedIndex := 2;
        MoveUp.InvokeClickHandlers;
        var BindingKept := NewDesign.Designed.Events.Values[DesignEventPath(Second) + '.OnClick'] = 'BarTestClick';
        Pump;
        var InlineCaption := False;
        var NewMenuCaption := '편집한 메뉴 항목';
        var MouseEnum := False;
        var MouseFocus := '';
        var CaptionButtonSeparate := False;
        var MenuDropDetail := '';
        if Shell.Inspector.Component = Second then
        begin
          var InspectorAccess := TInspectorAccess(Shell.Inspector);
          var CaptionRow := InspectorAccess.VisibleItem('Caption');
          if Assigned(CaptionRow) then
          begin
            var MenuValueCell := InspectorAccess.ValueRect(InspectorAccess.ItemIndex(CaptionRow));
            var MenuCaptionPoint := InspectorAccess.ClientToScreen(Point(MenuValueCell.Left + 2,
              (MenuValueCell.Top + MenuValueCell.Bottom) div 2));
            Winapi.Windows.ScreenToClient(Shell.Handle, @MenuCaptionPoint);
            var MenuCaptionMessage := MakeLParam(MenuCaptionPoint.X, MenuCaptionPoint.Y);
            Winapi.Windows.SendMessageW(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MenuCaptionMessage);
            Winapi.Windows.SendMessageW(Shell.Handle, WM_LBUTTONUP, 0, MenuCaptionMessage);
            Pump;
            var MenuEditFocus := Shell.FocusedControl;
            if Assigned(MenuEditFocus) then
              MouseFocus := MenuEditFocus.ClassName;
            if MenuEditFocus is TCustomEdit then
            begin
              var ValueEditor := TCustomEdit(MenuEditFocus);
              if ValueEditor.Text = 'Second' then
              begin
                var CaptionButton := InspectorAccess.DialogButtonRect(InspectorAccess.ItemIndex(CaptionRow));
                CaptionButtonSeparate := not CaptionButton.IsEmpty and
                  (ValueEditor.Left + ValueEditor.Width <= CaptionButton.Left);
                for var Letter in NewMenuCaption do
                  Winapi.Windows.SendMessageW(Shell.Handle, WM_CHAR, Ord(Letter), 1);
                Winapi.Windows.SendMessageW(Shell.Handle, WM_KEYDOWN, VK_RETURN, 1);
                Pump;
              end;
            end;
            InlineCaption := (Second.Caption = NewMenuCaption) and IsWindowVisible(Window.Handle);
          end;

          var BoolItem := InspectorAccess.VisibleItem('Visible');
          if Assigned(BoolItem) then
          begin
            var SavedItem := Second;
            InspectorAccess.SelectItem(BoolItem);
            var MenuBoolRow := InspectorAccess.ItemIndex(BoolItem);
            InspectorAccess.EnsureVisible(MenuBoolRow);
            var MenuBoolArrow := InspectorAccess.BooleanButtonRect(MenuBoolRow);
            if not MenuBoolArrow.IsEmpty then
            begin
              Vcl.Base.Forms.Queue(procedure
                begin
                  var MenuBoolList: TListBox := nil;
                  for var Index := 0 to InspectorAccess.ControlCount - 1 do
                    if InspectorAccess.Controls[Index] is TInspectorComboEdit then
                      MenuBoolList := TListBox(TInspectorComboEdit(InspectorAccess.Controls[Index]).DropdownControl);
                  if Assigned(MenuBoolList) and HasActivePopupControl then
                  begin
                    MenuDropDetail := MenuBoolList.Items[0].Caption;
                    MenuBoolList.SetFocus;
                    TListBoxAccess(MenuBoolList).MouseDown(mbLeft, [], MenuBoolList.ClientWidth div 2,
                      MenuBoolList.ItemHeight div 2);
                  end;
                  CloseUnrelatedPopups(nil);
                end);
              InspectorAccess.MouseDown(mbLeft, [], (MenuBoolArrow.Left + MenuBoolArrow.Right) div 2, (MenuBoolArrow.Top + MenuBoolArrow.Bottom) div 2);
              Pump;
              MouseEnum := not SavedItem.Visible;
            end;
          end;
        end;
        Check('menu item Caption edits in the main inspector', InlineCaption and not MenuHasLocalInspector, Second.Caption + ' focus=' + MouseFocus);
        Check('menu item Caption keeps the dialog button outside the inline editor', CaptionButtonSeparate, '');
        Check('menu item Boolean drop-down accepts a mouse click', MouseEnum, MenuDropDetail);
        var MenuImeStarted := False;
        if Shell.Inspector.Component = Second then
        begin
          var MenuImeInspector := TInspectorAccess(Shell.Inspector);
          MenuImeInspector.SelectItem(MenuImeInspector.VisibleItem('Caption'));
          MenuImeInspector.SetFocus;
          Winapi.Windows.SendMessageW(Shell.Handle, WM_IME_STARTCOMPOSITION, 0, 0);
          var MenuImeEdit := Shell.FocusedControl;
          MenuImeStarted := (MenuImeEdit is TCustomEdit) and
            (TCustomEdit(MenuImeEdit).Text = '') and Assigned(MenuImeInspector.EditingItem);
          Winapi.Windows.SendMessageW(Shell.Handle, WM_IME_ENDCOMPOSITION, 0, 0);
          MenuImeInspector.CancelEdit;
        end;
        Check('inspector forwards IME start from the selected row and can cancel it',
          MenuImeStarted and (Second.Caption = NewMenuCaption), '');
        var ReopenedIme := False;
        if Shell.Inspector.Component = Second then
        begin
          var ReopenInspector := TInspectorAccess(Shell.Inspector);
          var ReopenCaption := ReopenInspector.VisibleItem('Caption');
          var TestImeContext := ImmCreateContext;
          if TestImeContext <> 0 then
          begin
            var PreviousImeContext := ImmAssociateContext(Shell.Handle, TestImeContext);
            try
              ReopenedIme := True;
              for var Pass := 1 to 2 do
              begin
                ReopenInspector.BeginEdit(ReopenCaption);
                var ActualImeContext := ImmGetContext(Shell.Handle);
                if ActualImeContext <> 0 then
                  ImmReleaseContext(Shell.Handle, ActualImeContext);
                ReopenedIme := ReopenedIme and (Shell.FocusedControl is TCustomEdit) and
                  (ActualImeContext = TestImeContext);
                ReopenInspector.CancelEdit;
                Pump;
              end;
            finally
              ImmAssociateContext(Shell.Handle, PreviousImeContext);
              ImmDestroyContext(TestImeContext);
            end;
          end;
        end;
        Check('inspector retains the Windows IME context when an edit is reopened', ReopenedIme, '');
        MenuList.SelectedIndex := 0;
        AddChild.InvokeClickHandlers;
        AddSeparator.InvokeClickHandlers;
        DedicatedMenuWorks := BindingKept and (FileItem.Items.Count = 4) and (FileItem.Items[0] = Second) and
          FileItem.Items[3].IsSeparator and (MenuList.Items.Count = 5) and NewDesign.Modified and
          (Tools.Align = alTop) and Assigned(OpenTemplate) and Assigned(SaveTemplate);
        Second.Shortcut := 'Ctrl+R';
        Second.IconName := 'file-save';
        var CopyMenu := TMenuBar.Create(nil);
        try
          CopyMenu.Items.Add.Caption := 'Existing';
          AppendMenuTemplate(CopyMenu.Items, MenuTemplateToJson(Bar.Items));
          var Loaded := CopyMenu.Items[1];
          Check('menu template JSON appends the hierarchy and item properties',
            (CopyMenu.Items.Count = 2) and (CopyMenu.Items[0].Caption = 'Existing') and
            (Loaded.Caption = 'File') and (Loaded.Items.Count = 4) and Loaded.Items[3].IsSeparator and
            (Loaded.Items[0].Caption = Second.Caption) and (Loaded.Items[0].Shortcut = 'Ctrl+R') and
            (Loaded.Items[0].IconName = 'file-save'), MenuTemplateToJson(CopyMenu.Items));
          var Rejected := False;
          try
            AppendMenuTemplate(CopyMenu.Items,
              '{"format":"lumi-menu","version":1,"items":[{"caption":"Valid"},42]}');
          except
            on E: EConvertError do
              Rejected := True;
          end;
          Check('invalid menu template leaves existing items intact', Rejected and (CopyMenu.Items.Count = 2), '');
        finally
          CopyMenu.Free;
        end;
        Window.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'menubar-editor.bmp');
      end;
    end;
    if Assigned(Window) then
    begin
      Vcl.Base.Forms.Queue(procedure
        begin
          var Popup := Shell.FormDesigner.DesignPopup;
          var Verb: TMenuItem := nil;
          if HasActivePopup and Assigned(Popup) then
            for var MenuItem in Popup.Items do
              if SameText(PlainCaption(MenuItem.Caption), PlainCaption(SRes(@SVerbMenuDesigner))) then
              begin
                Verb := MenuItem;
                Break;
              end;
          { a menu closes by itself when another program comes to the front }
          if Verb = nil then
            MenuMissed := Format('menu open %s, %s', [BoolToStr(HasActivePopup, True), UnattendedDiagnostics]);
          CloseAllBarPopups;
          if Assigned(Verb) then
          begin
            Verb.DoClick(nil);
            RightClickMenuWorks := DesignWindowOf(Bar) = Window;
          end;
        end);
      var At := NewDesign.Surface.PixelsToScreen(Point(16, 16));
      Shell.FormDesigner.DesignContextMenu(At.X, At.Y);
      Pump;
      Window.Close;
      Pump;
      Check('closing the menu editor restores the designer selection in the inspector',
        Shell.Inspector.Component = Bar, '');
      var ItemsRow := Shell.Inspector.VisibleItem('Items');
      if Assigned(ItemsRow) then
      begin
        var ItemsEditor := TInspectorAccess(Shell.Inspector).EditorFor(ItemsRow);
        if Assigned(ItemsEditor) then
          ItemsEditor.Edit;
        Pump;
        var CollectionWindow := DesignWindowOf(Bar);
        CollectionMenuWorks := Assigned(CollectionWindow) and (CollectionWindow.ClassName = 'TMenuBarEditorDialog');
        EditDesignProperty(NewDesign.Designer, Bar, 'Items');
        CollectionMenuWorks := CollectionMenuWorks and (DesignWindowOf(Bar) = CollectionWindow);
      end;
    end;
    NewDesign.Designer.DeleteSelected;
    Pump;
  end;
  Check('menu bar defaults to top and opens its dedicated editor', BarIsAligned and DedicatedMenuWorks,
    Format('top=%s editor=%s', [BoolToStr(BarIsAligned, True), BoolToStr(DedicatedMenuWorks, True)]));
  Check('menu bar context and collection editor open the dedicated window', RightClickMenuWorks and CollectionMenuWorks,
    Format('context=%s collection=%s %s', [BoolToStr(RightClickMenuWorks, True), BoolToStr(CollectionMenuWorks, True), MenuMissed]));
  { the standard components' editors (Delphi's verbs), the design packages' registrations }
  var EditorStage := 'add';
  try
    var VerbsSeen := '';
    for var EditedClass in ['TPageControl', 'TToolBar', 'TStatusBar', 'TTreeView', 'TListView', 'TGrid', 'TDBGrid',
      'TMemoryTable', 'TQuery', 'TDatabase'] do
    begin
      EditorStage := EditedClass;
      ExecuteCommand('designer.add', '{"class":"' + EditedClass + '","x":8,"y":8}');
      var Added := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
      VerbsSeen := VerbsSeen + Format('%s %d; ', [Added.ClassName, Length(Shell.FormDesigner.DesignVerbs(NewDesign))]);
      { a verb that opens a window beside the IDE: it opens, and goes with its component }
      if Added is Vcl.StatusBar.TStatusBar then
      begin
        var Opener := GetComponentEditor(Added, NewDesign.Designer);
        try
          Opener.ExecuteVerb(0);
        finally
          Opener.Free;
        end;
        Pump;
        VerbsSeen := VerbsSeen + 'window ' + BoolToStr(DesignWindowOf(Added) <> nil, True) + '; ';
      end;
      if Added is Vcl.Bar.TToolBar then
      begin
        var Buttons := GetComponentEditor(Added, NewDesign.Designer);
        try
          { a button, then a divider: tool button controls, no Items }
          Buttons.ExecuteVerb(0);
          Buttons.ExecuteVerb(3);
        finally
          Buttons.Free;
        end;
        var Items := Vcl.Bar.TToolBar(Added).Items;
        VerbsSeen := VerbsSeen + Format('items %d controls %d divider %s; ', [Items.Count, Vcl.Bar.TToolBar(Added).ChildCount,
          BoolToStr((Vcl.Bar.TToolBar(Added).ChildCount = 2) and
            (Vcl.ToolButton.TToolButton(Vcl.Bar.TToolBar(Added).Children[1]).Kind = tbkDivider), True)]);
      end;
      NewDesign.Designer.DeleteSelected;
      Pump;
    end;
    Check('component editors: the standard components', VerbsSeen = 'TPageControl 3; TToolBar 9; items 0 controls 2 divider True; ' +
      'TStatusBar 1; window True; TTreeView 1; TListView 2; TGrid 2; TDBGrid 5; TMemoryTable 3; TQuery 5; TDatabase 1; ',
      VerbsSeen);

    EditorStage := 'pages';
    ExecuteCommand('designer.add', '{"class":"TPageControl","x":8,"y":8}');
    var Paged := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected) as Vcl.PageControl.TPageControl;
    var Run := procedure(ATarget: TComponent; AVerb: Integer)
      begin
        var PageEditor := GetComponentEditor(ATarget, NewDesign.Designer);
        try
          PageEditor.ExecuteVerb(AVerb);
        finally
          PageEditor.Free;
        end;
      end;
    Run(Paged, 0);
    Run(Paged.ActivePage, 0);
    var PagesMade := Paged.PageCount;
    Run(Paged, 1);
    var NextShown := Paged.ActiveTabIndex;
    NewDesign.Designer.AddControl(Vcl.Buttons.TButton, Paged.ActivePage, 8, 8);
    var PagedText := NewDesign.Designer.Save;
    EditorStage := 'delete page';
    Run(Paged.ActivePage, 3);
    var AfterDelete := Paged.PageCount;
    { Delete on a page itself, then the page control: neither frees a page twice }
    EditorStage := 'delete key';
    NewDesign.Designer.Select(Paged.ActivePage);
    NewDesign.Designer.DeleteSelected;
    var AfterKey := Paged.PageCount;
    EditorStage := 'delete the control';
    NewDesign.Designer.Select(Paged);
    NewDesign.Designer.DeleteSelected;
    Pump;
    Check('component editors: pages', (PagesMade = 2) and (NextShown = 0) and PagedText.Contains('TabSheet1') and
      PagedText.Contains('TabSheet2') and (AfterDelete = 1) and (AfterKey = 0),
      Format('made %d, next %d, after delete %d, after Delete %d', [PagesMade, NextShown, AfterDelete, AfterKey]) + sLineBreak +
      PagedText);
  except
    on E: Exception do
      Check('component editors: the standard components', False, EditorStage + ': ' + E.ClassName + ': ' + E.Message);
  end;
  { a table: a control goes whole into the cell it is dropped on, another cell when it is dragged, never out of one }
  var TableStage := 'add';
  try
    ExecuteCommand('designer.add', '{"class":"TGridPanel","x":8,"y":8}');
    var Table := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected) as Vcl.GridPanel.TGridPanel;
    Table.SetBounds(8, 8, 200, 120);
    Table.SetGridSize(2, 2);
    Pump;
    TableStage := 'drop';
    var Target := Table.CellRect(1, 0).CenterPoint;
    var Dropped := NewDesign.Designer.AddControl(Vcl.Edit.TEdit, Table, Target.X, Target.Y) as Vcl.Edit.TEdit;
    Pump;
    var InCell := Dropped.BoundsRect = Table.CellRect(1, 0);
    var CellNotes := Format(', dropped at %d,%d %d x %d, its cell %d,%d %d x %d', [Dropped.Left, Dropped.Top, Dropped.Width, Dropped.Height, Table.CellRect(1, 0).Left, Table.CellRect(1, 0).Top, Table.CellRect(1, 0).Width, Table.CellRect(1, 0).Height]);
    TableStage := 'drag';
    var CellPoint := function(ACol, ARow: Integer): LPARAM
      begin
        var OriginX, OriginY: Single;
        Table.FormOrigin(OriginX, OriginY);
        var Middle := Table.CellRect(ACol, ARow).CenterPoint;
        var Spot := NewDesign.Surface.PixelsToScreen(Point(Round((OriginX + Middle.X) * NewDesign.Surface.Scale),
          Round((OriginY + Middle.Y) * NewDesign.Surface.Scale)));
        Winapi.Windows.ScreenToClient(Shell.Handle, Spot);
        Result := LPARAM(Word(Spot.X) or (Cardinal(Word(Spot.Y)) shl 16));
      end;
    SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, CellPoint(1, 0));
    SendMessage(Shell.Handle, WM_MOUSEMOVE, MK_LBUTTON, CellPoint(0, 0));
    SendMessage(Shell.Handle, WM_MOUSEMOVE, MK_LBUTTON, CellPoint(0, 1));
    SendMessage(Shell.Handle, WM_LBUTTONUP, 0, CellPoint(0, 1));
    Pump;
    var Dragged := Dropped.BoundsRect = Table.CellRect(0, 1);
    TableStage := 'keys';
    NewDesign.Designer.MoveSelected(300, 300);
    var Kept := Dropped.BoundsRect = Table.CellRect(0, 1);
    TableStage := 'merge';
    NewDesign.Designer.SelectItem(Table, Table.ControlCollection.FindByControl(Dropped));
    var TableEditor := GetComponentEditor(Table, NewDesign.Designer);
    try
      TableEditor.ExecuteVerb(1);
    finally
      TableEditor.Free;
    end;
    Pump;
    var Merged := Dropped.BoundsRect = Table.CellRect(0, 1, 2, 1);
    Table.ControlCollection.FindByControl(Dropped).Margins.Left := 5;
    var TableText := NewDesign.Designer.Save;
    Check('table: controls in cells', InCell and Dragged and Kept and Merged and TableText.Contains('Left = 5') and
      TableText.Contains('ColSpan = 2'), Format('drop %s drag %s keys %s merge %s', [BoolToStr(InCell, True),
      BoolToStr(Dragged, True), BoolToStr(Kept, True), BoolToStr(Merged, True)]) + CellNotes + sLineBreak + TableText);
    NewDesign.Designer.Select(Table);
    NewDesign.Designer.DeleteSelected;
    Pump;
  except
    on E: Exception do
      Check('table: controls in cells', False, TableStage + ': ' + E.ClassName + ': ' + E.Message);
  end;
  { quick edit: the button beside the selection, the window with the usual properties and the editor's verbs;
    a value set there, or in the object inspector, changes the design }
  var QuickStage := 'add';
  try
    ExecuteCommand('designer.add', '{"class":"TCheckBox","x":16,"y":120}');
    var Quick := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
    QuickStage := 'button';
    var ButtonLeft, ButtonTop, ButtonSize: Single;
    var HasButton := NewDesign.Designer.QuickEditRect(ButtonLeft, ButtonTop, ButtonSize);
    var Pressed := NewDesign.Surface.PixelsToScreen(Point(Round((ButtonLeft + ButtonSize / 2) * NewDesign.Surface.Scale),
      Round((ButtonTop + ButtonSize / 2) * NewDesign.Surface.Scale)));
    Winapi.Windows.ScreenToClient(Shell.Handle, Pressed);
    var PressedAt := LPARAM(Word(Pressed.X) or (Cardinal(Word(Pressed.Y)) shl 16));
    SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, PressedAt);
    SendMessage(Shell.Handle, WM_LBUTTONUP, 0, PressedAt);
    Pump;
    var Window := Shell.FormDesigner.QuickEdit;
    var Shown := Assigned(Window) and (Window.Target = Quick) and Window.HandleAllocated and IsWindowVisible(Window.Handle);
    QuickStage := 'rows';
    var Rows := Shown and (Window.Inspector.VisibleItem('Name') <> nil) and (Window.Inspector.VisibleItem('Caption') <> nil) and
      (Window.Inspector.VisibleItem('Checked') <> nil) and (Window.Inspector.VisibleItem('Tag') = nil);
    var QuickCaptionTyped := False;
    if Rows then
    begin
      var QuickInspector := TInspectorAccess(Window.Inspector);
      var QuickValueCell := QuickInspector.ValueRect(QuickInspector.ItemIndex(QuickInspector.VisibleItem('Caption')));
      var QuickCaptionPoint := QuickInspector.ClientToScreen(Point(QuickValueCell.Left + 2,
        (QuickValueCell.Top + QuickValueCell.Bottom) div 2));
      Winapi.Windows.ScreenToClient(Window.Handle, @QuickCaptionPoint);
      var QuickCaptionMessage := MakeLParam(QuickCaptionPoint.X, QuickCaptionPoint.Y);
      Winapi.Windows.SendMessageW(Window.Handle, WM_LBUTTONDOWN, MK_LBUTTON, QuickCaptionMessage);
      Winapi.Windows.SendMessageW(Window.Handle, WM_LBUTTONUP, 0, QuickCaptionMessage);
      if Window.FocusedControl is TCustomEdit then
      begin
        for var Letter in '빠른 편집' do
          Winapi.Windows.SendMessageW(Window.Handle, WM_CHAR, Ord(Letter), 1);
        Winapi.Windows.SendMessageW(Window.Handle, WM_KEYDOWN, VK_RETURN, 1);
        Pump;
        QuickCaptionTyped := TCheckBox(Quick).Caption = '빠른 편집';
      end;
    end;
    Check('quick edit inspector takes text typed into the clicked value', QuickCaptionTyped, '');
    QuickStage := 'set';
    NewDesign.Modified := False;
    var SetThere := Shown and Window.Inspector.CycleValue(Window.Inspector.VisibleItem('Align'));
    var QuickMarked := NewDesign.Modified and NewDesign.Designer.Save.Contains('Align = al');
    { the object inspector the same (without the notification nothing marked the design: it was not saved) }
    QuickStage := 'inspector';
    var Notify := Shell.Inspector.OnValueChanged;
    NewDesign.Modified := False;
    Shell.Inspector.OnValueChanged := nil;
    Shell.Inspector.CycleValue(Shell.Inspector.VisibleItem('Align'));
    var UnnotifiedMarked := NewDesign.Modified;
    Shell.Inspector.OnValueChanged := Notify;
    Shell.Inspector.CycleValue(Shell.Inspector.VisibleItem('Align'));
    var InspectorMarked := NewDesign.Modified;
    QuickStage := 'follow';
    ExecuteCommand('designer.add', '{"class":"TStatusBar","x":8,"y":8}');
    Pump;
    var Followed := Assigned(Window) and (Window.Target = NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected)) and
      (Window.VerbButtons.Count = 1);
    if Assigned(Window) then
    begin
      var QuickShot := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'quickedit.bmp';
      System.SysUtils.DeleteFile(QuickShot);
      Window.SaveScreenshot(QuickShot);
    end;
    QuickStage := 'delete';
    var Bar := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
    NewDesign.Designer.DeleteSelected;
    QuickStage := 'pump';
    Pump;
    { the bar is gone (only its address compared) }
    var QuickDropped := Assigned(Window) and (Window.Target <> Bar);
    QuickStage := 'close';
    if Assigned(Window) then
      Window.Close;
    QuickStage := 'select';
    NewDesign.Designer.Select(Vcl.Base.Controls.TControl(Quick));
    QuickStage := 'delete checkbox';
    NewDesign.Designer.DeleteSelected;
    Check('quick edit', HasButton and Shown and Rows and SetThere and QuickMarked and Followed and QuickDropped,
      Format('button %s shown %s rows %s set %s marked %s followed %s dropped %s', [BoolToStr(HasButton, True),
      BoolToStr(Shown, True), BoolToStr(Rows, True), BoolToStr(SetThere, True), BoolToStr(QuickMarked, True),
      BoolToStr(Followed, True), BoolToStr(QuickDropped, True)]));
    Check('object inspector: a value set marks the design', InspectorMarked,
      Format('marked %s, without the notification %s', [BoolToStr(InspectorMarked, True), BoolToStr(UnnotifiedMarked, True)]));
  except
    on E: Exception do
      Check('quick edit', False, QuickStage + ': ' + E.ClassName + ': ' + E.Message);
  end;
  { a form with errors is opened as text, the file kept as it is (its design, which lacks what could not be
    read, was shown and saving it dropped that - the whole form for a missing format line) }
  var BrokenStage := 'write';
  try
    var BrokenFile := ExtractFilePath(NewDesign.FileName) + 'Broken.form';
    var BrokenText := 'form Broken: TBroken {' + sLineBreak + '  Button1: TButton {' + sLineBreak +
      '    Caption = "Keep me"' + sLineBreak + '  }' + sLineBreak + '}' + sLineBreak;
    TFile.WriteAllText(BrokenFile, BrokenText, TEncoding.UTF8);
    BrokenStage := 'open';
    var Broken := Shell.FormDesigner.OpenDesign(BrokenFile);
    Pump;
    var AsText := Assigned(Broken.TextEditor) and not Broken.Showing and (Shell.FormDesigner.FormText(Broken).Trim = BrokenText.Trim) and
      not Broken.Modified;
    BrokenStage := 'save';
    Shell.FormDesigner.SaveDesign(Broken);
    var FileKept := TFile.ReadAllText(BrokenFile, TEncoding.UTF8).Trim = BrokenText.Trim;
    { still broken: back to text; mended: the design, with the button }
    BrokenStage := 'toggle';
    Shell.FormDesigner.ToggleFormText;
    Pump;
    Broken := Shell.FormDesigner.DesignOnPage(Shell.Tabs.ActivePage);
    var StillText := Assigned(Broken.TextEditor) and (Broken.TextEditor.Text.Trim = BrokenText.Trim);
    BrokenStage := 'mend';
    Broken.TextEditor.Text := 'format 1' + sLineBreak + sLineBreak + BrokenText;
    Shell.FormDesigner.ToggleFormText;
    Pump;
    Broken := Shell.FormDesigner.DesignOnPage(Shell.Tabs.ActivePage);
    var Mended := (Broken.TextEditor = nil) and (Broken.Designed.Root.FindComponent('Button1') <> nil);
    Check('form with errors: opened as text, kept', AsText and FileKept and StillText and Mended,
      Format('text %s kept %s still text %s mended %s', [BoolToStr(AsText, True), BoolToStr(FileKept, True),
      BoolToStr(StillText, True), BoolToStr(Mended, True)]));
    BrokenStage := 'close';
    Broken.Modified := False;
    ExecuteCommand('file.close');
    Pump;
    System.SysUtils.DeleteFile(BrokenFile);
    { the form the checks after this work on in front again }
    Shell.FormDesigner.OpenDesign(NewDesign.FileName);
    Pump;
  except
    on E: Exception do
      Check('form with errors: opened as text, kept', False, BrokenStage + ': ' + E.ClassName + ': ' + E.Message);
  end;
  { an action list: its editor's verb, its actions inside it in the form file (no tile of their own), an
    action's OnExecute written as Delphi names it }
  ExecuteCommand('designer.add', '{"class":"TActionList","x":340,"y":16}');
  var ListComponent := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  var ListVerbs := Shell.FormDesigner.DesignVerbs(NewDesign);
  Check('action list: its editor', (Length(ListVerbs) = 1) and (ListVerbs[0] = SRes(@SVerbActionListEditor)), string.Join(',', ListVerbs));
  if ListComponent is TActionList then
  begin
    var ListName := ListComponent.Name;
    var Action := Vcl.ActionList.TAction.Create(NewDesign.Surface);
    Action.Name := 'Action1';
    Action.Caption := 'Open';
    Action.ActionList := TActionList(ListComponent);
    NewDesign.Designer.RefreshTiles;
    Shell.FormDesigner.DesignDefaultAction(NewDesign.Designer);
    Pump;
    var SharedActionWindow := DesignWindowOf(ListComponent);
    var SharedActionSelected := Assigned(SharedActionWindow) and (Shell.Inspector.Component = Action);
    if SharedActionWindow is TInspectorCollectionDialog then
    begin
      var EditorWindow := TInspectorCollectionDialog(SharedActionWindow).Handle;
      SetActiveWindow(EditorWindow);
      var EditorOwner := GetWindow(EditorWindow, GW_OWNER);
      TInspectorCollectionDialog(SharedActionWindow).Close;
      Pump;
      Check('action list editor closed: the IDE is active again', (EditorOwner = Shell.Handle) and (GetActiveWindow = Shell.Handle),
        Format('shell %d, owner %d, active %d, editor %d', [Shell.Handle, EditorOwner, GetActiveWindow, EditorWindow]));
    end;
    Check('action list editor shares the main inspector and restores the component',
      SharedActionSelected and (Shell.Inspector.Component = ListComponent), '');
    { the standard actions: every command has its words, one put in the list is in the form file with its command }
    var Standard := StandardActions;
    var Wordless := '';
    var CopyAt, AddRowAt := -1;
    for var StandardAt := 0 to High(Standard) do
    begin
      if Standard[StandardAt].Title = '' then
        Wordless := Wordless + Standard[StandardAt].BaseName + ' ';
      if Standard[StandardAt].BaseName = 'EditCopy' then
        CopyAt := StandardAt
      else if Standard[StandardAt].BaseName = 'GridAddRow' then
        AddRowAt := StandardAt;
    end;
    Check('standard actions: the ones to choose', (Length(Standard) = 280) and (Wordless = '') and (CopyAt >= 0) and (AddRowAt >= 0),
      Format('%d, wordless: %s', [Length(Standard), Wordless]));
    if (CopyAt >= 0) and (AddRowAt >= 0) then
    begin
      var CopyAction := AddStandardAction(TActionList(ListComponent), Standard[CopyAt]);
      var SecondCopy := AddStandardAction(TActionList(ListComponent), Standard[CopyAt]);
      var RowAction := AddStandardAction(TActionList(ListComponent), Standard[AddRowAt]);
      var StandardText := NewDesign.Designer.Save;
      Check('standard actions: in the form file', StandardText.Contains('EditCopy1: TEditAction {') and StandardText.Contains('Command = ecCopy') and
        StandardText.Contains('EditCopy2: TEditAction {') and StandardText.Contains('GridAddRow1: TGridAction {') and StandardText.Contains('Command = gaAddRow'),
        StandardText.Replace(#10, ' / '));
      CopyAction.Free;
      SecondCopy.Free;
      RowAction.Free;
    end;
    Shell.CreateEventHandler(NewDesign, Action, 'OnExecute');
    var ListFormText := NewDesign.Designer.Save;
    var ListUnit := Shell.UnitText(ExtractFilePath(TPath.Combine(Shell.FFolder, 'Hello.pas')) + 'Unit1.pas');
    var ListAt := Pos(ListName + ': TActionList {', ListFormText);
    var ActionAt := Pos('Action1: TAction {', ListFormText);
    Check('action list: its actions inside it', (ListAt > 0) and (ActionAt > ListAt) and
      ListFormText.Contains('OnExecute = Action1Execute') and (NewDesign.Designer.TileOf(Action) = nil) and
      ListUnit.Contains('procedure TForm1.Action1Execute(Sender: TObject);'), ListFormText.Replace(#10, ' / '));
    { read again (undo, redo): the action back in its list }
    var ListDesignFile := NewDesign.FileName;
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, ListDesignFile) then NewDesign := Open;
    Shell.FormDesigner.RedoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, ListDesignFile) then NewDesign := Open;
    var ReadList := NewDesign.Surface.FindComponent(ListName);
    var ReadAction := NewDesign.Surface.FindComponent('Action1');
    Check('action list: read again', (ReadList is TActionList) and (ReadAction is Vcl.ActionList.TAction) and
      (Vcl.ActionList.TAction(ReadAction).ActionList = ReadList) and (Vcl.ActionList.TAction(ReadAction).Caption = 'Open'), '');
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, ListDesignFile) then NewDesign := Open;
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, ListDesignFile) then NewDesign := Open;
    Check('action list: undone', NewDesign.Surface.FindComponent(ListName) = nil, '');
  end;
  { a data control: its data source a reference in the form file, read again (undo, redo) as the same link }
  var SourceAdded := ExecuteCommand('designer.add', '{"class":"TDataSource","x":380,"y":16}');
  var SourceComponent := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  var DbEditAdded := ExecuteCommand('designer.add', '{"class":"TDBEdit","x":16,"y":240}');
  var DbEditComponent := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  { the data source by its name and RTTI: the IDE program does not use Data.DB - its own copy of the unit (not the
    packages' dbrtl) would make another TDataSource class }
  if Assigned(SourceComponent) and (SourceComponent.ClassName = 'TDataSource') and (DbEditComponent is TDBEdit) then
  begin
    var SourceName := SourceComponent.Name;
    var DbEditName := DbEditComponent.Name;
    { a data source's verbs: the screen wizard and the field list (dcldbvcl) }
    var SourceEditor := GetComponentEditor(SourceComponent, NewDesign.Designer);
    var SourceVerbs := '';
    try
      for var Verb := 0 to SourceEditor.GetVerbCount - 1 do
        SourceVerbs := SourceVerbs + SourceEditor.GetVerb(Verb) + '|';
    finally
      SourceEditor.Free;
    end;
    Check('data source: the screen wizard and field list verbs', SourceVerbs = '화면 만들기...|필드 목록...|', SourceVerbs);
    SetObjectProp(DbEditComponent, 'DataSource', SourceComponent);
    TDBEdit(DbEditComponent).DataField := 'Name';
    NewDesign.Designer.Modified;
    var DataFormText := NewDesign.Designer.Save;
    var DataDesignFile := NewDesign.FileName;
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DataDesignFile) then NewDesign := Open;
    Shell.FormDesigner.RedoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DataDesignFile) then NewDesign := Open;
    var ReadEdit := NewDesign.Surface.FindComponent(DbEditName);
    Check('data controls: a data source linked', DataFormText.Contains('DataSource = ' + SourceName) and
      DataFormText.Contains('DataField = "Name"') and (ReadEdit is TDBEdit) and
      (GetObjectProp(ReadEdit, 'DataSource') = NewDesign.Surface.FindComponent(SourceName)), DataFormText.Replace(#10, ' / '));
    for var Step := 1 to 3 do
    begin
      Shell.FormDesigner.UndoDesign(NewDesign);
      for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DataDesignFile) then NewDesign := Open;
    end;
    Check('data controls: undone', (NewDesign.Surface.FindComponent(SourceName) = nil) and (NewDesign.Surface.FindComponent(DbEditName) = nil), '');
  end
  else
    Check('data controls: a data source linked', False, 'not added: ' + SourceAdded + ' / ' + DbEditAdded + ' / ' +
      (if Assigned(SourceComponent) then SourceComponent.ClassName else 'nil'));
  { a calendar's verb turns its Korean holidays on, in the form file, and off again (its options by RTTI) }
  ExecuteCommand('designer.add', '{"class":"TMonthCalendar","x":300,"y":240}');
  var CalendarComponent := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  if Assigned(CalendarComponent) and (CalendarComponent.ClassName = 'TMonthCalendar') then
  begin
    var CalendarFile := NewDesign.FileName;
    var CalendarEditor := GetComponentEditor(CalendarComponent, NewDesign.Designer);
    var CalendarItem := TVerbItem.Create('');
    var VerbChecked := False;
    var HolidaysOn := '';
    var HolidaysOff := '';
    try
      CalendarEditor.ExecuteVerb(0);
      CalendarEditor.PrepareItem(0, CalendarItem);
      VerbChecked := CalendarItem.Checked;
      HolidaysOn := NewDesign.Designer.Save;
      CalendarEditor.ExecuteVerb(0);
      HolidaysOff := NewDesign.Designer.Save;
    finally
      CalendarItem.Free;
      CalendarEditor.Free;
    end;
    Check('calendar: the Korean holidays verb', VerbChecked and HolidaysOn.Contains('UseKoreanHolidays = true') and
      not HolidaysOff.Contains('UseKoreanHolidays'), HolidaysOn.Replace(#10, ' / '));
    for var Step := 1 to 3 do
    begin
      Shell.FormDesigner.UndoDesign(NewDesign);
      for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, CalendarFile) then NewDesign := Open;
    end;
  end
  else
    Check('calendar: the Korean holidays verb', False, 'not added');
  { the in-memory table: its field definitions and rows text in the form file, open again with those rows
    (by RTTI: the IDE program does not use Data.DB, see above) }
  ExecuteCommand('designer.add', '{"class":"TMemoryTable","x":420,"y":16}');
  var TableComponent := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  if TableComponent is TMemoryTable then
  begin
    var TableName := TableComponent.Name;
    var Defs := TCollection(GetObjectProp(TableComponent, 'FieldDefs'));
    var NameDef := Defs.Add;
    SetStrProp(NameDef, 'Name', 'Name');
    SetEnumProp(NameDef, 'DataType', 'ftString');
    SetOrdProp(NameDef, 'Size', 20);
    var AgeDef := Defs.Add;
    SetStrProp(AgeDef, 'Name', 'Age');
    SetEnumProp(AgeDef, 'DataType', 'ftInteger');
    TMemoryTable(TableComponent).Rows.Text := '"Kim, Chulsoo",30' + sLineBreak + 'Lee,41';
    TMemoryTable(TableComponent).Active := True;
    NewDesign.Designer.Modified;
    var TableFormText := NewDesign.Designer.Save;
    var TableDesignFile := NewDesign.FileName;
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, TableDesignFile) then NewDesign := Open;
    Shell.FormDesigner.RedoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, TableDesignFile) then NewDesign := Open;
    var ReadTable := NewDesign.Surface.FindComponent(TableName);
    { Active is not in the form file: the table read back is closed, and opens from its definitions and rows }
    var ReadClosed := (ReadTable is TMemoryTable) and not TMemoryTable(ReadTable).Active;
    if ReadTable is TMemoryTable then
      TMemoryTable(ReadTable).Active := True;
    var ReadCount := if ReadTable is TMemoryTable then TMemoryTable(ReadTable).RecordCount else -1;
    var ReadFields := '';
    if ReadTable is TMemoryTable then
      for var FieldIndex := 0 to TMemoryTable(ReadTable).FieldCount - 1 do
        ReadFields := ReadFields + TMemoryTable(ReadTable).Fields[FieldIndex].FieldName + ';';
    Check('memory table: its rows in the form file', TableFormText.Contains('Kim, Chulsoo') and
      TableFormText.Contains('ftInteger') and TableFormText.Contains('Name = "Age"') and (ReadTable is TMemoryTable) and
      ReadClosed and not TableFormText.Contains('Active =') and TMemoryTable(ReadTable).Active and (ReadCount = 2) and (TMemoryTable(ReadTable).FindField('Age') <> nil),
      Format('count %d, fields %s / %s', [ReadCount,
      ReadFields, TableFormText.Replace(#10, ' / ')]));
    for var Step := 1 to 2 do
    begin
      Shell.FormDesigner.UndoDesign(NewDesign);
      for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, TableDesignFile) then NewDesign := Open;
    end;
  end
  else
    Check('memory table: its rows in the form file', False, 'not added');
end;

{ the form as its text, and the designer's undo }
procedure TestFormText;
begin
  var NewDesign := NewFormDesign;
  { revert to inherited: the block's values go, a component put in it stays }
  var FormText := 'form Form2: TForm2 {' + sLineBreak + '  inherited Panel1 {' + sLineBreak + '    Caption = "x"' + sLineBreak +
    '    Bounds = (1, 2, 3, 4)' + sLineBreak + '    Extra: TButton {' + sLineBreak + '      Caption = "e"' + sLineBreak + '    }' + sLineBreak +
    '  }' + sLineBreak + '  inherited Label1 {' + sLineBreak + '    Caption = "y"' + sLineBreak + '  }' + sLineBreak + '}';
  var Reverted := WithoutOverrides(FormText, 'Panel1');
  var RevertedAll := WithoutOverrides(FormText, 'Label1');
  Check('revert to inherited', not Reverted.Contains('Caption = "x"') and not Reverted.Contains('Bounds') and
    Reverted.Contains('Extra: TButton {') and Reverted.Contains('Caption = "e"') and Reverted.Contains('Caption = "y"') and
    not RevertedAll.Contains('inherited Label1') and RevertedAll.Contains('Caption = "x"'), Reverted.Replace(sLineBreak, ' | '));
  { the designer menu: every item is a command the IDE has }
  var MissingCommands := '';
  for var Entry in Shell.FormDesigner.DesignMenuLayout do
    if not ((Entry = '-') or (Entry = '<') or Entry.StartsWith('>')) and (FindCommand(Entry) = nil) then
      MissingCommands := MissingCommands + Entry + ' ';
  Check('designer menu', MissingCommands = '', MissingCommands);
  { the Align and Tab Order dialogs' choices applied: two edits' lefts, the tab order reversed }
  NewDesign.Showing := True;
  Shell.FormDesigner.PlaceDesigns;
  var EditA := NewDesign.Surface.FindComponent('Edit1') as Vcl.Base.Controls.TControl;
  ExecuteCommand('designer.add', '{"class":"TEdit","x":200,"y":260}');
  var EditB := NewDesign.Surface.FindComponent('Edit2') as Vcl.Base.Controls.TControl;
  NewDesign.Designer.Select(EditA);
  NewDesign.Designer.ToggleSelection(EditB);
  Shell.FormDesigner.ApplyAlign(1, 0);
  var Aligned := Assigned(EditA) and Assigned(EditB) and (EditA.Left = EditB.Left);
  var Stops := Shell.TabStops(NewDesign.Surface);
  var Reversed: TArray<Vcl.Base.Controls.TControl> := nil;
  for var Index := High(Stops) downto 0 do
    Reversed := Reversed + [Stops[Index]];
  Shell.FormDesigner.ApplyTabOrder(Reversed);
  var Again := Shell.TabStops(NewDesign.Surface);
  Check('align and tab order dialogs', Aligned and (Length(Again) >= 2) and (Again[0] = Reversed[0]),
    Format('aligned=%s stops=%d', [BoolToStr(Aligned, True), Length(Again)]));
  NewDesign.Designer.Select(EditB);
  NewDesign.Designer.DeleteSelected;
  { undo and redo in the designer: a label added, undone (gone), redone (back) }
  NewDesign.Showing := True;
  Shell.FormDesigner.PlaceDesigns;
  ExecuteCommand('designer.add', '{"class":"TLabel","x":40,"y":300}');
  var Added := Assigned(Shell.FormDesigner.ActiveDesign) and (Shell.FormDesigner.ActiveDesign.Surface.FindComponent('Label1') <> nil);
  ExecuteCommand('edit.undo');
  var Undone := Assigned(Shell.FormDesigner.ActiveDesign) and (Shell.FormDesigner.ActiveDesign.Surface.FindComponent('Label1') = nil);
  ExecuteCommand('edit.redo');
  var Redone := Assigned(Shell.FormDesigner.ActiveDesign) and (Shell.FormDesigner.ActiveDesign.Surface.FindComponent('Label1') <> nil);
  Check('designer undo/redo', Added and Undone and Redone, Format('%s %s %s', [BoolToStr(Added, True), BoolToStr(Undone, True), BoolToStr(Redone, True)]));
  ExecuteCommand('edit.undo');
  NewDesign := Shell.FormDesigner.ActiveDesign;
  { Alt+F12: the form as its text, a caption changed there, and back: the form has it }
  NewDesign.Showing := True;
  Shell.FormDesigner.PlaceDesigns;
  ExecuteCommand('designer.viewAsText');
  var AsText := NewDesign.TextEditor;
  var TextShown := Assigned(AsText) and (Pos('form Form1', AsText.Text) > 0) and (Shell.FormDesigner.ActiveDesign = nil);
  { coloured: the form text's own highlighter (user: the .form highlighter was not applied there) }
  var TextColoured := Assigned(AsText) and Assigned(AsText.Highlighter) and AsText.Highlighter.Loaded;
  if Assigned(AsText) then
    AsText.Text := AsText.Text.Replace('Caption = "Form1"', 'Caption = "Edited"');
  { F12 from the form's text: the code, then the text again (user: the code could not be reached) }
  ExecuteCommand('view.toggleFormUnit');
  var CodeReached := not Shell.FormDesigner.FormTextShowing and (Shell.FormDesigner.ActiveDesign = nil) and (Shell.ViewTabs.TabIndex = Shell.CodeTabIndex);
  ExecuteCommand('view.toggleFormUnit');
  var TextAgain := Shell.FormDesigner.FormTextShowing and (Shell.ViewTabs.TabIndex = Shell.DesignTabIndex) and Assigned(AsText) and
    (Pos('Caption = "Edited"', AsText.Text) > 0);
  Check('view as text: F12 to the code and back', CodeReached and TextAgain,
    BoolToStr(CodeReached, True) + ' ' + BoolToStr(TextAgain, True));
  var BackResult := '';
  try
    BackResult := ExecuteCommand('designer.viewAsText');
  except
    on E: Exception do BackResult := E.Message;
  end;
  NewDesign := Shell.FormDesigner.ActiveDesign;
  Check('view as text', TextShown and TextColoured and Assigned(NewDesign) and (NewDesign.Surface.Caption = 'Edited') and NewDesign.Modified,
    (if Assigned(NewDesign) then NewDesign.Surface.Caption else 'no design: ' + BackResult + ' shown=' + BoolToStr(TextShown, True)) +
    ' coloured=' + BoolToStr(TextColoured, True));
  Shell.SaveAll;
end;

{ the designer alone (LUMI_SELFTEST_ONLY=designer); the whole run has each part in its place }
procedure TestDesigner;
begin
  { open from a run before: closed, the checks start on a form just opened }
  var Before := DesignOfFile('Main.form');
  if Assigned(Before) then
  begin
    Shell.SaveAll;
    Shell.Tabs.ActivePage := Before.Page;
    ExecuteCommand('file.close');
    Pump;
  end;
  TestFormDesigner;
  Shell.Tabs.ActivePage := NewFormDesign.Page;
  Pump;
  TestComponentEditors;
  TestFormText;
end;

{ the project built: through the API, checked, its information }
procedure TestApiBuild;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { the open API: what another program asks the IDE (the same commands the pipe runs) }
  var State := ExecuteCommand('ide.state');
  Check('api state', (Pos('"files":[', State) > 0) and (Pos('Hello.pas', State) > 0), Copy(State, 1, 160));
  var EditorText := ExecuteCommand('editor.text', '{"path":"' + MainFile.Replace('\', '\\') + '"}');
  Check('api editor text', Pos('WriteLn(Greeting)', EditorText) > 0, Copy(EditorText, 1, 120));
  Shell.ProjectArea.BuildProject('check');
  Check('syntax check', Shell.LastBuildOk, IntToStr(Length(Shell.FDiagnostics)));
  var Built := ExecuteCommand('ide.build');
  var Information := string.Join('|', Shell.ProjectArea.ProjectInformation);
  Check('project information', Information.Contains('=' + SRes(@SInfoSucceeded)) and Information.Contains(' bytes'), Information);
  Check('api build', Pos('"ok":true', Built) > 0, Copy(Built, 1, 160));
end;

procedure TestProjectDetails;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { Project > Options' pages: the keys lumi build reads, read back the same; off and 0 left out }
  var DetailsFolder := TPath.Combine(ExtractFilePath(MainFile), 'projectdetails-check');
  ForceDirectories(DetailsFolder);
  TFile.WriteAllText(ProjectFileFor(DetailsFolder), '{ "main": "P.fpr", "optimize": true }', TEncoding.UTF8);
  var OldStyle := Shell.ProjectArea.ReadProjectDetails(DetailsFolder);
  var WantedDetails := Default(TProjectDetails);
  WantedDetails.Optimization := 3;
  WantedDetails.RangeChecks := True;
  WantedDetails.IOChecks := True;
  WantedDetails.HideHints := True;
  WantedDetails.DisabledMessages := '5025;5027';
  WantedDetails.MapFile := True;
  WantedDetails.NoRtti := True;
  WantedDetails.ReportExceptions := True;
  WantedDetails.DebugFile := True;
  WantedDetails.Compression := 'normal';
  WantedDetails.StackSize := 2097152;
  Shell.ProjectArea.WriteProjectDetails(DetailsFolder, WantedDetails);
  var DetailsText := TFile.ReadAllText(ProjectFileFor(DetailsFolder), TEncoding.UTF8).Replace(' ', '')
    .Replace(#9, '').Replace(#13, '').Replace(#10, '');
  var DetailsBack := Shell.ProjectArea.ReadProjectDetails(DetailsFolder);
  WantedDetails.Optimization := 0;
  WantedDetails.RangeChecks := False;
  Shell.ProjectArea.WriteProjectDetails(DetailsFolder, WantedDetails);
  var Cleared := TFile.ReadAllText(ProjectFileFor(DetailsFolder), TEncoding.UTF8);
  TDirectory.Delete(DetailsFolder, True);
  Check('project options: compiler, hints, linker', (OldStyle.Optimization = 2) and
    DetailsText.Contains('"optimization":3') and DetailsText.Contains('"rangeChecks":true') and
    DetailsText.Contains('"disabledMessages":["5025","5027"]') and DetailsText.Contains('"stackSize":2097152') and
    DetailsText.Contains('"reportExceptions":true') and DetailsBack.ReportExceptions and
    DetailsText.Contains('"debugFile":true') and DetailsBack.DebugFile and DetailsBack.NoRtti and
    DetailsText.Contains('"compressProgram":"normal"') and (DetailsBack.Compression = 'normal') and (OldStyle.Compression = '') and OldStyle.DebugInfo and not OldStyle.DebugFile and
    not DetailsText.Contains('overflowChecks') and (DetailsBack.Optimization = 3) and DetailsBack.IOChecks and
    DetailsBack.HideHints and (DetailsBack.DisabledMessages = '5025;5027') and DetailsBack.MapFile and
    not Cleared.Contains('optimization') and not Cleared.Contains('"optimize"') and not Cleared.Contains('rangeChecks'),
    DetailsText);
end;

procedure TestBuildConfigurations;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { build configurations (Delphi's Debug and Release): made from the project's, each one's keys over it, the active
    one set; a configuration's false written (it overrides the project's true) }
  var ConfigFolder := TPath.Combine(ExtractFilePath(MainFile), 'configurations-check');
  ForceDirectories(ConfigFolder);
  TFile.WriteAllText(ProjectFileFor(ConfigFolder), '{ "main": "P.fpr", "rangeChecks": true, "defines": ["BASE"], ' +
    '"preBuild": ["echo \"a b\" > x.txt"] }', TEncoding.UTF8);
  Shell.ProjectArea.SetActiveConfiguration(ConfigFolder, 'Release');
  var MadeConfigs := string.Join(',', Shell.ProjectArea.ProjectConfigurations(ConfigFolder));
  var ReleaseDetails := Shell.ProjectArea.ReadProjectDetails(ConfigFolder, 'Release');
  var DebugDetails := Shell.ProjectArea.ReadProjectDetails(ConfigFolder, 'Debug');
  var NoRange := ReleaseDetails;
  NoRange.RangeChecks := False;
  { Project > Options > Build Events: a command a line, a configuration's own }
  NoRange.PostBuild := 'copy "$(OUTPUTPATH)" deploy' + #10 + 'echo done';
  { the project's commands turned off in this configuration alone, kept }
  NoRange.PreBuildOff := True;
  Shell.ProjectArea.WriteProjectDetails(ConfigFolder, NoRange, 'Release');
  var ReleaseAfter := Shell.ProjectArea.ReadProjectDetails(ConfigFolder, 'Release');
  var BaseAfter := Shell.ProjectArea.ReadProjectDetails(ConfigFolder);
  var ActiveAfter := Shell.ProjectArea.ActiveConfiguration(ConfigFolder);
  TDirectory.Delete(ConfigFolder, True);
  Check('build configurations', (MadeConfigs = 'Debug,Release') and (ActiveAfter = 'Release') and
    (ReleaseDetails.Optimization = 2) and not ReleaseDetails.DebugInfo and ReleaseDetails.RangeChecks and
    (ReleaseDetails.Defines = 'RELEASE') and DebugDetails.DebugInfo and (DebugDetails.Optimization = 0) and
    DebugDetails.Assertions and not ReleaseAfter.RangeChecks and BaseAfter.RangeChecks and (BaseAfter.Defines = 'BASE') and
    (BaseAfter.PreBuild = 'echo "a b" > x.txt') and (ReleaseAfter.PreBuild = BaseAfter.PreBuild) and
    ReleaseAfter.PreBuildOff and not BaseAfter.PreBuildOff and not ReleaseAfter.PostBuildOff and
    (ReleaseAfter.PostBuild = 'copy "$(OUTPUTPATH)" deploy' + #10 + 'echo done') and (BaseAfter.PostBuild = ''),
    MadeConfigs + ' ' + ActiveAfter + ' ' + ReleaseDetails.Defines + ' [' + ReleaseAfter.PreBuild + '|' + ReleaseAfter.PostBuild + ']');
end;

{ a new project: its defaults, icon and style sheet; the order projects are built in }
procedure TestNewProjects;
begin
  var Project := ExcludeTrailingPathDelimiter(Shell.FFolder);
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { the build configurations and the defaults are the Project Options window's: no menu items of their own, the
    two commands without one still there (IDE Insight, the API) }
  var ProjectMenuItems := '';
  for var Index := 0 to Shell.Menu.Items.Count - 1 do
    for var ItemIndex := 0 to Shell.Menu.Items[Index].Items.Count - 1 do
      ProjectMenuItems := ProjectMenuItems + PlainCaption(Shell.Menu.Items[Index].Items[ItemIndex].Caption) + ';';
  Check('build configurations in Project Options only', not ProjectMenuItems.Contains(PlainCaption(SRes(@SProjectConfiguration))) and
    not ProjectMenuItems.Contains(SRes(@SProjectDefaultOptions)) and Assigned(FindCommand('project.defaultOptions')) and
    Assigned(FindCommand('project.buildAllConfigurations')), ProjectMenuItems);
  { Project > Default Options: a new project's .lumiproj from them, its own main file, paths "." when not set }
  var KeptDefaultFolder := Shell.DefaultProjectFolder;
  Shell.DefaultProjectFolder := TPath.Combine(ExtractFilePath(MainFile), 'defaultproject-check');
  if DirectoryExists(Shell.DefaultProjectFolder) then
    TDirectory.Delete(Shell.DefaultProjectFolder, True);
  var Squeezed := function(const AText: string): string
    begin
      Result := AText.Replace(' ', '').Replace(#9, '').Replace(#13, '').Replace(#10, '');
    end;
  var PlainSettings := Squeezed(Shell.ProjectArea.NewProjectSettings('P.fpr'));
  ForceDirectories(Shell.DefaultProjectFolder);
  Shell.ProjectArea.WriteProjectSettings(Shell.DefaultProjectFolder, '', '.;lib', '');
  Shell.ProjectArea.WriteCompilerOptions(Shell.DefaultProjectFolder, 'TRACE', True, False);
  var DefaultSettings := Squeezed(Shell.ProjectArea.NewProjectSettings('P.fpr'));
  TDirectory.Delete(Shell.DefaultProjectFolder, True);
  Shell.DefaultProjectFolder := KeptDefaultFolder;
  Check('project default options', PlainSettings.Contains('"paths":["."]') and
    DefaultSettings.Contains('"main":"P.fpr"') and DefaultSettings.Contains('"paths":[".","lib"]') and
    DefaultSettings.Contains('"defines":["TRACE"]') and DefaultSettings.Contains('"optimize":true'),
    PlainSettings + ' / ' + DefaultSettings);
  { a new project's icon (Delphi's Project1.ico): bin\default.ico, beside its .lumiproj, named in it }
  var IconProject := TPath.Combine(Project, 'icon-check');
  ForceDirectories(IconProject);
  TFile.WriteAllText(ProjectFileFor(IconProject), Shell.ProjectArea.NewProjectSettings('P.fpr'), TEncoding.UTF8);
  Shell.ProjectArea.AddDefaultIcon(IconProject, 'P');
  var IconBytes: TBytes := nil;
  if FileExists(TPath.Combine(IconProject, 'P.ico')) then
    IconBytes := TFile.ReadAllBytes(TPath.Combine(IconProject, 'P.ico'));
  var IconSettings := Squeezed(TFile.ReadAllText(ProjectFileFor(IconProject), TEncoding.UTF8));
  TDirectory.Delete(IconProject, True);
  { without a default.ico beside the IDE (a test build): the one built into it }
  var DefaultIcon := ExtractFilePath(ParamStr(0)) + 'default.ico';
  var IconSize: Int64 := 0;
  if FileExists(DefaultIcon) then
    IconSize := Length(TFile.ReadAllBytes(DefaultIcon))
  else
  begin
    var Embedded := autofree TResourceStream.Create(MainInstance, 'DEFAULTAPPICON', RT_RCDATA);
    IconSize := Embedded.Size;
  end;
  Check('new project icon', (Length(IconBytes) = IconSize) and
    (Length(IconBytes) > 6) and (IconBytes[2] = 1) and (IconBytes[4] >= 8) and
    IconSettings.Contains('"icon":"P.ico"') and IconSettings.Contains('"main":"P.fpr"'),
    IntToStr(Length(IconBytes)) + ' bytes / ' + IconSettings);
  { a new application's style sheet: bin\default.css (or the one built into the IDE) as app.css, a sheet that parses }
  var StyleProject := TPath.Combine(Project, 'style-check');
  ForceDirectories(StyleProject);
  Shell.ProjectArea.AddDefaultStyle(StyleProject);
  var StyleText := '';
  if FileExists(TPath.Combine(StyleProject, 'app.css')) then
    StyleText := TFile.ReadAllText(TPath.Combine(StyleProject, 'app.css'), TEncoding.UTF8);
  TDirectory.Delete(StyleProject, True);
  Check('new application style sheet', StyleText.Contains('--accent') and StyleText.Contains('Button'),
    IntToStr(Length(StyleText)) + ' characters');
  { a file on the command line (Delphi's bds File.pas): opened in the project it belongs to (the nearest folder
    up with a project file), not taken for a folder }
  var LineProject := TPath.Combine(Project, 'cmdline-check');
  ForceDirectories(TPath.Combine(LineProject, 'src'));
  TFile.WriteAllText(ProjectFileFor(LineProject), '{ "main": "src\\LineMain.pas", "paths": ["src"] }', TEncoding.UTF8);
  var LineFile := TPath.Combine(TPath.Combine(LineProject, 'src'), 'LineUnit.pas');
  TFile.WriteAllText(LineFile, 'unit LineUnit;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.' + sLineBreak, TEncoding.UTF8);
  Shell.OpenCommandLine([LineFile]);
  Pump;
  var LineFolder := Shell.FFolder;
  var LineTab := if Assigned(Shell.Tabs.ActivePage) then Shell.Tabs.ActivePage.Hint else '';
  Shell.OpenFolder(Project);
  Pump;
  TDirectory.Delete(LineProject, True);
  Check('command line file', SameText(ExcludeTrailingPathDelimiter(LineFolder), LineProject) and SameText(LineTab, LineFile),
    LineFolder + ' / ' + LineTab);
  { Project > Dependencies (Delphi's): what a project needs is built before it, each once, a cycle broken }
  var KeptDependencies := Shell.ProjectArea.GroupDependencies;
  Shell.ProjectArea.GroupDependencies := ['C:\g\app' + #9 + 'C:\g\lib', 'C:\g\lib' + #9 + 'C:\g\core',
    'C:\g\core' + #9 + 'C:\g\app'];
  var Ordered := string.Join(',', Shell.ProjectArea.BuildOrder(['C:\g\tool', 'C:\g\app', 'C:\g\lib']));
  Shell.ProjectArea.GroupDependencies := KeptDependencies;
  Check('project dependencies: build order', Ordered = 'C:\g\tool,C:\g\core,C:\g\lib,C:\g\app', Ordered);
  { Project > Clear Unit Cache / Clean (Delphi 13.2's): the units' folder, then the whole build output; nothing
    else of the project }
  var ProjectOut := TPath.Combine(ExtractFilePath(MainFile), 'out');
  ForceDirectories(TPath.Combine(ProjectOut, 'dcu'));
  TFile.WriteAllText(TPath.Combine(ProjectOut, 'dcu\probe.ppu'), 'x');
  ForceDirectories(TPath.Combine(ProjectOut, 'release\linux64\dcu-debug'));
  TFile.WriteAllText(TPath.Combine(ProjectOut, 'release\linux64\dcu-debug\probe.ppu'), 'x');
  TFile.WriteAllText(TPath.Combine(ProjectOut, 'probe.exe'), 'x');
  ExecuteCommand('project.clearUnitCache');
  var UnitsGone := not DirectoryExists(TPath.Combine(ProjectOut, 'dcu')) and
    not DirectoryExists(TPath.Combine(ProjectOut, 'release\linux64\dcu-debug')) and FileExists(TPath.Combine(ProjectOut, 'probe.exe'));
  ExecuteCommand('project.clean');
  var CleanGone := not DirectoryExists(ProjectOut) and FileExists(MainFile);
  var Delphi132Ids := True;
  for var Id in ['project.clean', 'project.clearUnitCache', 'project.addNewProject', 'search.goToDefinition',
    'search.goToImplementation', 'view.desktops.startup', 'file.openFavorite.properties'] do
    Delphi132Ids := Delphi132Ids and Assigned(FindCommand(Id));
  Check('Delphi 13.2 menu items', UnitsGone and CleanGone and Delphi132Ids and Assigned(Shell.FavoriteMenuItem),
    Format('units %s, clean %s, commands %s', [BoolToStr(UnitsGone, True), BoolToStr(CleanGone, True),
    BoolToStr(Delphi132Ids, True)]));
end;

procedure TestInstallPackages;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { Component > Install Packages: tests\designpkg's package (built beside by build-studio) - its component on
    the palette's Samples page, its Register run; removed again: off the palette }
  { the platform's out\designpkg, found up from the program's folder (bin, or a test run's folder) }
  var CheckPackage := '';
  var SearchFolder := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  while (CheckPackage = '') and (SearchFolder <> '') do
  begin
    if FileExists(SearchFolder + '\out\designpkg\checkpkg.fpl') then
      CheckPackage := SearchFolder + '\out\designpkg\checkpkg.fpl';
    var Parent := ExcludeTrailingPathDelimiter(ExtractFilePath(SearchFolder));
    if Parent = SearchFolder then
      Break;
    SearchFolder := Parent;
  end;
  { an imported ActiveX control's package (tests\ole\pkg, built into axpkg beside the program by build-studio.ps1): installed, its control on
    the ActiveX page, removed again }
  var AxPackage := ExtractFilePath(ParamStr(0)) + 'axpkg\axpkg.fpl';
  if FileExists(AxPackage) then
  begin
    var AxFailure := Shell.InstallDesignPackage(AxPackage);
    var AxOnPalette := string.Join(',', Shell.Palette.VisibleNames).Contains('TWebBrowser');
    var AxPage := FormClassCategory(GetClass('TWebBrowser'));
    var AxRemoved := Shell.UninstallDesignPackage(AxPackage);
    Check('install packages: an ActiveX control', (AxFailure = '') and AxOnPalette and (AxPage = 'ActiveX') and AxRemoved and
      not string.Join(',', Shell.Palette.VisibleNames).Contains('TWebBrowser'),
      Format('%s palette %s page %s removed %s', [AxFailure, BoolToStr(AxOnPalette, True), AxPage, BoolToStr(AxRemoved, True)]));
  end;
  if FileExists(CheckPackage) then
  begin
    var InstallFailure := Shell.InstallDesignPackage(CheckPackage);
    var LampOnPalette := string.Join(',', Shell.Palette.VisibleNames).Contains('TCheckLamp');
    var LampClass := GetClass('TCheckLamp');
    var Installed := Length(Shell.InstalledPackages);
    { Install Packages unchecked: unloaded, remembered off; checked again: loaded, nothing off }
    var OffFailures := Shell.ApplyPackageList([CheckPackage], [False]);
    var OffListed := Shell.Options.DisabledPackages.Contains(CheckPackage) and (Length(Shell.InstalledPackages) = 0);
    var OnFailures := Shell.ApplyPackageList([CheckPackage], [True]);
    Check('install packages: off and on', (OffFailures = '') and OffListed and (OnFailures = '') and
      (Shell.Options.DisabledPackages = '') and (Length(Shell.InstalledPackages) = 1), OffFailures + ' / ' + OnFailures);
    { one that does not load (built for the version before an update, gone): it was lost from the list when another
      was installed; it waits, until it is taken off }
    var GonePackage := ExtractFilePath(CheckPackage) + 'gone.fpl';
    Shell.KeepWaiting(GonePackage, 'gone');
    Shell.SaveInstalledPackages;
    var WaitListed := Shell.Options.Packages.Contains(GonePackage) and (Shell.WaitingReason(GonePackage) = 'gone');
    Shell.ApplyPackageList([CheckPackage], [True]);
    Check('install packages: one that did not load stays on the list', WaitListed and (Shell.WaitingPackages = nil) and
      not Shell.Options.Packages.Contains(GonePackage), Shell.Options.Packages);
    { a package's form taken out of the designer while it is unloaded and loaded again (its project's build), then
      back: its component of the new load, its unsaved changes kept }
    var LampForm := TPath.Combine(ExtractFilePath(MainFile), 'LampForm.form');
    TFile.WriteAllText(LampForm, 'format 1' + #10#10 + 'form LampForm: TLampForm {' + #10 + '  Lamp1: TCheckLamp {' + #10 +
      '    Bounds = (8, 8, 40, 40)' + #10 + '  }' + #10 + '}' + #10, TEncoding.UTF8);
    Shell.OpenFile(LampForm);
    Pump;
    var LampDesign: TDesign := nil;
    for var Open in Shell.FormDesigner.Designs do
      if SameText(Open.FileName, LampForm) then
        LampDesign := Open;
    var LampUsing := if Assigned(LampDesign) and (Length(Shell.InstalledPackages) = 1) then
      Length(Shell.DesignsUsingPackage(Shell.InstalledPackages[0].Handle)) else -1;
    { the package's editors: a verb with a check and sub items (PrepareItem) in the designer's menu, one for the
      platform's TTimer and one for its Interval (RegisterPropertyEditor) }
    var ProbeTimer := Vcl.Timers.TTimer.Create(nil);
    var IntervalItem := TInspectorItem.Create(nil);
    IntervalItem.Kind := iikProperty;
    IntervalItem.Instance := ProbeTimer;
    IntervalItem.Name := 'Interval';
    IntervalItem.PropTypeInfo := GetPropInfo(ProbeTimer, 'Interval')^.PropType;
    var TimerEditor := GetComponentEditor(ProbeTimer, nil);
    var TimerEditorName := if Assigned(TimerEditor) then TimerEditor.ClassName else 'none';
    TimerEditor.Free;
    var IntervalEditorName := FindInspectorEditorClass(IntervalItem).ClassName;
    var DefaultEditor := TDefaultEditor.Create(ProbeTimer, nil);
    var TimerEvent := DefaultEditor.DefaultEventName;
    DefaultEditor.Free;
    var MenuSeen := '';
    if Assigned(LampDesign) then
    begin
      var Lamp := LampDesign.Designed.Root.FindComponent('Lamp1');
      LampDesign.Designer.Select(Vcl.Base.Controls.TControl(Lamp));
      Vcl.Base.Forms.Queue(procedure
        begin
          CloseAllBarPopups;
        end);
      Shell.FormDesigner.DesignContextMenu(10, 10);
      Pump;
      var Verb := Shell.FormDesigner.DesignPopup.Items[0];
      MenuSeen := Format('%s %s %d', [PlainCaption(Verb.Caption), BoolToStr(Verb.Checked, True), Verb.Items.Count]);
      if Verb.Items.Count = 2 then
        Verb.Items[0].DoClick(nil);
      MenuSeen := MenuSeen + ' lit ' + BoolToStr(GetOrdProp(Lamp, 'Lit') <> 0, True);
      LampDesign.Designer.Select(LampDesign.Surface);
    end;
    Check('component editors of a package', (TimerEditorName = 'TCheckTimerEditor') and
      (IntervalEditorName = 'TCheckIntervalEditor') and (TimerEvent = 'OnTimer') and (MenuSeen = 'Lamp False 2 lit True'),
      TimerEditorName + ' ' + IntervalEditorName + ' ' + TimerEvent + ' / ' + MenuSeen);
    var LampBack := '';
    if Assigned(LampDesign) then
    begin
      LampDesign.Modified := True;
      var Taken := Shell.FormDesigner.TakeOutDesign(LampDesign);
      var Unloaded := (Shell.ApplyPackageList([CheckPackage], [False]) = '') and (GetClass('TCheckLamp') = nil);
      Shell.ApplyPackageList([CheckPackage], [True]);
      var Back := Shell.FormDesigner.BringBackDesign(Taken);
      var BackLamp := Back.Designed.Root.FindComponent('Lamp1');
      LampBack := Format('unloaded %s lamp %s modified %s', [BoolToStr(Unloaded, True),
        if Assigned(BackLamp) then BackLamp.ClassName else 'none', BoolToStr(Back.Modified, True)]);
      Back.Modified := False;
      Shell.Tabs.ActivePage := Back.Page;
      Shell.CloseActive;
    end;
    TFile.Delete(LampForm);
    Check('install packages: forms taken out and back', (LampUsing = 1) and
      (LampBack = 'unloaded True lamp TCheckLamp modified True'), Format('using %d %s', [LampUsing, LampBack]));
    var Removed := Shell.UninstallDesignPackage(CheckPackage);
    Check('install packages', (InstallFailure = '') and LampOnPalette and Assigned(LampClass) and (Installed = 1) and Removed and
      (Length(Shell.InstalledPackages) = 0) and not string.Join(',', Shell.Palette.VisibleNames).Contains('TCheckLamp') and
      (GetClass('TCheckLamp') = nil), InstallFailure + Format(' palette %s removed %s', [BoolToStr(LampOnPalette, True),
      BoolToStr(Removed, True)]));
    { removed: nothing of its editors left (they pointed into its image) }
    var EditorLeft := GetComponentEditor(ProbeTimer, nil);
    var IntervalAfter := FindInspectorEditorClass(IntervalItem);
    Check('component editors gone with their package', (EditorLeft = nil) and (IntervalAfter <> nil) and
      (IntervalAfter = TTextInspectorEditor), Format('component editor left %s, interval editor %s',
      [BoolToStr(EditorLeft <> nil, True), if IntervalAfter = TTextInspectorEditor then 'TTextInspectorEditor' else 'other']));
    IntervalItem.Free;
    ProbeTimer.Free;
    { a package stamped as built against another vcl (LumiAbi): not loaded, the message names vcl; stamped with
      bin's vcl, it would be }
    var Stale := TPath.Combine(TPath.GetTempPath, 'lumi-abi-' + IntToStr(GetCurrentProcessId) + '.fpl');
    TFile.Copy(CheckPackage, Stale, True);
    { bin's vcl: beside the exe, or on PATH (a pilot's exe is built elsewhere and loads bin's packages) }
    var VclPath := FileSearch('vcl.fpl', ExtractFilePath(ParamStr(0)) + ';' + GetEnvironmentVariable('PATH'), []);
    var VclAbi: TPackageAbi;
    var VclStamped := (VclPath <> '') and ReadPackageAbi(VclPath, VclAbi);
    var Abi := Default(TPackageAbi);
    Abi.Own := '0123456789ABCDEF';
    Abi.Names := ['vcl'];
    Abi.Abis := ['0000000000000000'];
    var StaleWritten := WritePackageAbi(Stale, Abi);
    var StaleFailure := Shell.InstallDesignPackage(Stale);
    Abi.Abis := [VclAbi.Own];
    WritePackageAbi(Stale, Abi);
    var Matching := MismatchedPackages(Stale, [ExtractFilePath(Stale), ExtractFilePath(VclPath)]);
    DeleteFile(Stale);
    Check('install packages: built against another vcl', VclStamped and StaleWritten and StaleFailure.Contains('vcl') and
      (Length(Shell.InstalledPackages) = 0) and (Matching = ''), StaleFailure + ' / ' + Matching);
    { a package with a core package's units compiled in (here a copy of vcleditorcode: built against the same
      packages, so its stamp matches): refused, the message names its units and their core package; checkpkg (above)
      has none }
    var CodeEditorPath := FileSearch('vcleditorcode.fpl', ExtractFilePath(ParamStr(0)) + ';' + GetEnvironmentVariable('PATH'), []);
    { beside it, so its stamp's packages are found (a pilot's IDE is not in bin) }
    var CoreCopy := TPath.Combine(ExtractFilePath(CodeEditorPath), 'lumi-core-' + IntToStr(GetCurrentProcessId) + '.fpl');
    var CoreFailure := 'no vcleditorcode.fpl';
    if CodeEditorPath <> '' then
    begin
      TFile.Copy(CodeEditorPath, CoreCopy, True);
      CoreFailure := Shell.InstallDesignPackage(CoreCopy);
      DeleteFile(CoreCopy);
    end;
    Check('install packages: a core package''s units compiled in', CoreFailure.Contains(' (vcleditorcode)') and
      (Length(Shell.InstalledPackages) = 0), CoreFailure);
  end
  else
    Check('install packages', False, 'no out\designpkg\checkpkg.fpl above ' + ParamStr(0));
end;

procedure TestArchiveProject;
begin
  { PE information of the IDE itself: kernel32 imported and found, nothing missing }
  var PeAnswer := ExecuteCommand('project.peInfo', '{"file":' + JsonValueText(ParamStr(0)) + ',"log":false}');
  Check('PE information', PeAnswer.ToLower.Contains('"module":"kernel32.dll","found":true') and
    PeAnswer.Contains('"missing":[]'), Copy(PeAnswer, 1, 300));

  { Archive Project: only what git tracks (an untracked file left out), into the zip named }
  var ArchiveFolder := TPath.Combine(TPath.GetTempPath, 'lumi-archive-check');
  var GitSaid: string;
  { git's objects are read-only: rd takes them }
  if DirectoryExists(ArchiveFolder) then
    RunToEnd('cmd', ['/c', 'rd', '/s', '/q', ArchiveFolder], GitSaid);
  ForceDirectories(ArchiveFolder);
  TFile.WriteAllText(TPath.Combine(ArchiveFolder, 'kept.pas'), 'unit kept;');
  TFile.WriteAllText(TPath.Combine(ArchiveFolder, 'left.txt'), 'not tracked');
  RunToEnd('git', ['init', '-q'], GitSaid, ArchiveFolder);
  RunToEnd('git', ['add', 'kept.pas'], GitSaid, ArchiveFolder);
  var ArchiveZip := TPath.Combine(ArchiveFolder, 'out\check.zip');
  var ArchiveAnswer := '';
  try
    ArchiveAnswer := ExecuteCommand('project.archive', '{"folder":' + JsonValueText(ArchiveFolder) + ',"file":' +
      JsonValueText(ArchiveZip) + '}');
  except
    on E: Exception do
      ArchiveAnswer := E.Message;
  end;
  var ZipListed := '';
  RunToEnd(IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemRoot')) + 'System32\tar.exe', ['-tf', ArchiveZip], ZipListed, ArchiveFolder);
  Check('archive project (git tracked files)', ArchiveAnswer.Contains('"count":1') and (Trim(ZipListed) = 'kept.pas'),
    ArchiveAnswer + ' / ' + ZipListed);
  RunToEnd('cmd', ['/c', 'rd', '/s', '/q', ArchiveFolder], GitSaid);
end;

{ packages made and built, what a program needs beside it }
procedure TestNewPackages;
begin
  { File > New > Package, Component > New Component, Install Component: a package made, a component unit made
    and put into it, a unit from elsewhere added (Name in 'path'), the package built by lumi into its .fpl }
  try
    var PackageRoot := TPath.Combine(TPath.GetTempPath, 'lumi-newpkg-' + IntToStr(GetCurrentProcessId));
    ForceDirectories(PackageRoot);
    var PackageFolder := Shell.NewPackageIn(PackageRoot);
    var PackageFile := TPath.Combine(PackageFolder, ExtractFileName(PackageFolder) + PackageFileExtension);
    var ComponentFile := Shell.NewComponentUnit(Vcl.Buttons.TButton, 'TMyLamp', 'Samples', PackageFolder);
    var ComponentAdded := Shell.AddUnitToPackage(PackageFile, ComponentFile);
    var PackageAddedTwice := Shell.AddUnitToPackage(PackageFile, ComponentFile);
    ForceDirectories(TPath.Combine(PackageRoot, 'shared'));
    TFile.WriteAllText(TPath.Combine(PackageRoot, 'shared\Helpers.pas'), 'unit Helpers;' + sLineBreak + 'interface' + sLineBreak +
      'implementation' + sLineBreak + 'end.', TEncoding.UTF8);
    var OtherAdded := Shell.AddUnitToPackage(PackageFile, TPath.Combine(PackageRoot, 'shared\Helpers.pas'));
    var PackageText := TFile.ReadAllText(PackageFile, TEncoding.UTF8);
    var PackagePaths := TFile.ReadAllText(ProjectFileFor(PackageFolder), TEncoding.UTF8);
    var BuildReport := '';
    var PackageBuild := '';
    var PackageLumi := LumiExePath;
    var PackageExit := RunToEnd(PackageLumi, ['build'], PackageBuild, PackageFolder, True);
    BuildReport := Copy(PackageBuild, Max(1, Length(PackageBuild) - 300), 300);
    var PackageBuilt := FileExists(TPath.Combine(PackageFolder, 'out\debug\' + ExtractFileName(PackageFolder) + '.fpl'));
    RunToEnd('cmd', ['/c', 'rmdir', '/s', '/q', PackageRoot], PackageBuild);
    Check('new package, new component, install component', ComponentAdded and not PackageAddedTwice and OtherAdded and
      PackageText.Contains('contains' + sLineBreak + '  MyLamp,' + sLineBreak + '  Helpers;') and
      PackagePaths.Contains('shared') and PackageBuilt,
      PackageText.Replace(sLineBreak, ' ') + ' | ' + BuildReport);
  except
    on E: Exception do
      Check('new package, new component, install component', False, E.ClassName + ': ' + E.Message);
  end;
  { Save Project As: not into the project's own folder (nor one inside it); the new commands there }
  var IntoItself := Shell.ProjectArea.SaveProjectAs(Shell.FFolder + '\copy');
  Check('save project as, what''s new, trace to next line', (IntoItself <> '') and
    FindCommand('file.saveProjectAs').IsEnabled and
    FindCommand('help.whatsNew').IsEnabled and FindCommand('run.traceToNextLine').IsEnabled, IntoItself);
  { Project > Deployment: what the IDE itself needs (it is a program on packages too) - its packages and
    theirs, the design packages it loads at the start (bin's dcl*.fpl: dclvclx brings vclx), the native library
    its HTTP client loads }
  var IdeNeeds := '';
  try
    var DesignPackages: TArray<string> := nil;
    var LumiBin := ExtractFilePath(LumiExePath);
    if TDirectory.Exists(LumiBin) then
      DesignPackages := TDirectory.GetFiles(LumiBin, 'dcl*.fpl');
    for var Needed in Shell.ProjectArea.DeploymentFiles(ParamStr(0), DesignPackages) do
      IdeNeeds := IdeNeeds + ExtractFileName(Needed) + ' ';
  except
    on E: Exception do
      IdeNeeds := E.ClassName + ': ' + E.Message;
  end;
  Check('deployment', IdeNeeds.Contains('rtl.fpl') and IdeNeeds.Contains('vcl.fpl') and IdeNeeds.Contains('vclx.fpl') and
    IdeNeeds.Contains('net.fpl') and IdeNeeds.Contains('libssl-3-x64.dll') and
    not IdeNeeds.Contains('lumihttp') and not IdeNeeds.Contains('kernel32'), IdeNeeds);
  { Project > Runtime Dependencies of the IDE itself: its packages found and of one build, the library its HTTP client
    loads when used, Windows' own told apart }
  var RuntimeSeen := '';
  for var Module in Shell.ProjectArea.RuntimeModules(ParamStr(0)) do
    RuntimeSeen := RuntimeSeen + Format('%s:%d%s%s ', [LowerCase(Module.Name), Ord(Module.Kind),
      if Module.OnDemand then 'd' else '', if not Module.Found or (Module.MissingNames > 0) then '!' else '']);
  Check('runtime dependencies', RuntimeSeen.Contains('vcl.fpl:0 ') and RuntimeSeen.Contains('kernel32.dll:2 ') and
    RuntimeSeen.Contains('libssl-3-x64.dll:1d ') and not RuntimeSeen.Contains('!'), RuntimeSeen);
end;

procedure TestProjectGroup;
begin
  { a project group: a second project added (the group made beside the first), activated, built all, then
    taken out again }
  var SecondProject := TPath.Combine(ExtractFileDir(Shell.FFolder), 'second-project');
  ForceDirectories(SecondProject);
  TFile.WriteAllText(ProjectFileFor(SecondProject), '{ "main": "Second.fpr" }');
  TFile.WriteAllText(TPath.Combine(SecondProject, 'Second.fpr'), 'program Second;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  var FirstProject := Shell.FFolder;
  var GroupAdded := Shell.ProjectArea.AddProjectToGroup(SecondProject);
  var GroupMade := FileExists(Shell.ProjectArea.GroupFile) and (Length(Shell.ProjectArea.GroupProjects) = 2);
  var GroupTree := (Shell.Tree.RootNodes.Count = 1) and (TTreeNode(Shell.Tree.RootNodes.Items[0]).Children.Count = 2);
  Shell.OpenFolder(SecondProject);
  var Activated := SameText(Shell.FFolder, SecondProject);
  Shell.OpenFolder(FirstProject);
  Shell.ProjectArea.GroupDependencies := [Shell.FFolder + #9 + ExcludeTrailingPathDelimiter(SecondProject)];
  var GroupRemoved := Shell.ProjectArea.RemoveProjectFromGroup(SecondProject) and (Length(Shell.ProjectArea.GroupProjects) = 1) and
    (Shell.ProjectArea.GroupDependencies = nil);
  var GroupFileMade := Shell.ProjectArea.GroupFile;
  Shell.ProjectArea.GroupFile := '';
  Shell.ProjectArea.GroupProjects := nil;
  Shell.OpenFolder(FirstProject);
  System.SysUtils.DeleteFile(GroupFileMade);
  TDirectory.Delete(SecondProject, True);
  Check('project group', GroupAdded and GroupMade and GroupTree and Activated and GroupRemoved,
    Format('%s %s %s %s %s', [BoolToStr(GroupAdded, True), BoolToStr(GroupMade, True), BoolToStr(GroupTree, True),
      BoolToStr(Activated, True), BoolToStr(GroupRemoved, True)]));
end;

procedure TestRemoveUnit;
begin
  var RunDir := ExtractFilePath(ExpandFileName(ParamStr(1)));
  { Remove from Project for a unit: it stays on disk, the project file lists it out (its form with it), the
    program's uses lose it, the searches skip it (it did nothing before - user 2026-12-10) }
  var RemoveProject := TPath.Combine(RunDir, 'lumi-remove-' + IntToStr(GetTickCount64));
  ForceDirectories(RemoveProject);
  TFile.WriteAllText(ProjectFileFor(RemoveProject), '{ "main": "Removing.fpr" }');
  TFile.WriteAllText(TPath.Combine(RemoveProject, 'Removing.fpr'), 'program Removing;' + sLineBreak + 'uses' + sLineBreak +
    '  Kept in ''Kept.pas'', Leaving in ''Leaving.pas'' {Form1};' + sLineBreak + 'begin' + sLineBreak + 'end.' + sLineBreak);
  TFile.WriteAllText(TPath.Combine(RemoveProject, 'Kept.pas'), 'unit Kept;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.' + sLineBreak);
  TFile.WriteAllText(TPath.Combine(RemoveProject, 'Leaving.pas'), 'unit Leaving;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.' + sLineBreak);
  TFile.WriteAllText(TPath.Combine(RemoveProject, 'Leaving.form'), 'object Form1: TForm1' + sLineBreak + 'end' + sLineBreak);
  var Removed := Shell.ProjectArea.RemoveFileFromProject(TPath.Combine(RemoveProject, 'Leaving.pas'));
  var RemovedExcluded := Shell.ProjectArea.ExcludedFiles(RemoveProject);
  var RemovedProgram := TFile.ReadAllText(TPath.Combine(RemoveProject, 'Removing.fpr'));
  var RemovedSearch := Shell.SearchFiles('*.pas;*.form', RemoveProject);
  var RemoveKept := FileExists(TPath.Combine(RemoveProject, 'Leaving.pas')) and (Length(RemovedExcluded) = 2) and
    (Length(RemovedSearch) = 1) and RemovedProgram.Contains('Kept in') and not RemovedProgram.Contains('Leaving');
  TDirectory.Delete(RemoveProject, True);
  Check('project: remove a unit', Removed and RemoveKept, Format('excluded %d, searched %d, program %s',
    [Length(RemovedExcluded), Length(RemovedSearch), RemovedProgram.Replace(sLineBreak, ' ')]));
end;

procedure TestProjectOptions;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { project options: .lumiproj written and read back, other keys kept }
  var ProjectFolder := ExtractFilePath(MainFile);
  var OldProject := TFile.ReadAllText(ProjectFileFor(ProjectFolder), TEncoding.UTF8);
  TFile.WriteAllText(ProjectFileFor(ProjectFolder), '{"main":"Hello.pas","paths":["."],"keep":1}', TEncoding.UTF8);
  Shell.ProjectArea.WriteProjectSettings(ProjectFolder, 'Hello.pas', '.;lib', 'System;Data');
  Shell.ProjectArea.WriteCompilerOptions(ProjectFolder, 'DEMO;TRACE', True, False);
  Check('project options', (Shell.ProjectArea.ReadProjectSetting(ProjectFolder, 'paths') = '.;lib') and
    (Shell.ProjectArea.ReadProjectSetting(ProjectFolder, 'unitScopes') = 'System;Data') and
    (Shell.ProjectArea.ReadProjectSetting(ProjectFolder, 'keep') = '1') and (Shell.ProjectArea.ReadProjectSetting(ProjectFolder, 'defines') = 'DEMO;TRACE') and
    Shell.ProjectArea.ReadProjectFlag(ProjectFolder, 'optimize') and not Shell.ProjectArea.ReadProjectFlag(ProjectFolder, 'debugInfo'),
    TFile.ReadAllText(ProjectFileFor(ProjectFolder)));
  { debug information: on where the file does not say it, not for a stripped program nor a package }
  var UnsaidDebug := '';
  for var Said in ['"main":"Hello.pas"', '"main":"Hello.pas","stripSymbols":true', '"main":"Hello.fpk"',
    '"main":"Hello.pas","debugInfo":false'] do
  begin
    TFile.WriteAllText(ProjectFileFor(ProjectFolder), '{' + Said + '}', TEncoding.UTF8);
    var Details := Shell.ProjectArea.ReadProjectDetails(ProjectFolder);
    Shell.ProjectArea.WriteProjectDetails(ProjectFolder, Details);
    UnsaidDebug := UnsaidDebug + (if Details.DebugInfo then '+' else '-') +
      (if TFile.ReadAllText(ProjectFileFor(ProjectFolder)).Contains('debugInfo') then 'w' else '');
  end;
  Check('debug information by default', UnsaidDebug = '+---w', UnsaidDebug);
  { build configurations inherit (Delphi's): a file of the old form (Debug with every key) - the project's range
    checks turned on reach Debug, which did not set them itself; Debug's own optimization stays its own, and only
    what differs is left in it }
  TFile.WriteAllText(ProjectFileFor(ProjectFolder), '{"main":"Hello.pas","optimization":2,"configuration":"Debug",' +
    '"configurations":{"Debug":{"defines":["DEBUG"],"optimization":0,"optimize":false,"rangeChecks":false,' +
    '"mapFile":false,"debugInfo":true}}}', TEncoding.UTF8);
  var InheritBase := Shell.ProjectArea.ReadProjectDetails(ProjectFolder);
  InheritBase.RangeChecks := True;
  Shell.ProjectArea.WriteProjectDetails(ProjectFolder, InheritBase);
  var InheritDebug := Shell.ProjectArea.ReadProjectDetails(ProjectFolder, 'Debug');
  var InheritText := TFile.ReadAllText(ProjectFileFor(ProjectFolder), TEncoding.UTF8);
  var DebugKeys := ParseJsonObject(InheritText);
  var DebugOwn := '';
  try
    for var KeyIndex := 0 to DebugKeys.O['configurations'].O['Debug'].Count - 1 do
      DebugOwn := DebugOwn + DebugKeys.O['configurations'].O['Debug'].Names[KeyIndex] + ',';
  finally
    DebugKeys.Free;
  end;
  Check('build configurations inherit', InheritDebug.RangeChecks and (InheritDebug.Optimization = 0) and
    InheritDebug.DebugInfo and (InheritDebug.Defines = 'DEBUG') and (DebugOwn = 'defines,optimization,optimize,'),
    DebugOwn + ' ' + InheritText);
  { Application and Version Info: written into .lumiproj (defaults left out, an unknown version string kept) and
    read back }
  var AppSettings := Shell.ProjectArea.ReadProjectApplication(ProjectFolder);
  AppSettings.Title := '고객 관리';
  AppSettings.OutputDir := 'bin\$(CONFIG)';
  AppSettings.ExecutionLevel := 'requireAdministrator';
  AppSettings.VersionIncluded := True;
  AppSettings.Version := '2.1.0.7';
  AppSettings.AutoIncrementBuild := True;
  AppSettings.VersionStrings := ['CompanyName=Lumi', 'Comments=kept', 'ProductName='];
  Shell.ProjectArea.WriteProjectApplication(ProjectFolder, AppSettings);
  var AppText := TFile.ReadAllText(ProjectFileFor(ProjectFolder), TEncoding.UTF8);
  var AppBack := Shell.ProjectArea.ReadProjectApplication(ProjectFolder);
  Check('project application settings', (AppBack.Title = '고객 관리') and (AppBack.OutputDir = 'bin\$(CONFIG)') and
    (AppBack.Manifest = 'auto') and (AppBack.ExecutionLevel = 'requireAdministrator') and AppBack.VersionIncluded and
    (AppBack.Version = '2.1.0.7') and AppBack.AutoIncrementBuild and (AppBack.Language = 1042) and (string.Join(';', AppBack.VersionStrings) =
    'CompanyName=Lumi;Comments=kept') and not AppText.Contains('"manifest"'), AppText);
  { the warnings made errors, read-only typed constants, the image base and the application's type: the project's,
    a configuration inheriting them but the application's type it sets itself }
  TFile.WriteAllText(ProjectFileFor(ProjectFolder), '{"main":"Hello.pas","configuration":"Debug","configurations":{"Debug":{}}}',
    TEncoding.UTF8);
  var CompilerBase := Shell.ProjectArea.ReadProjectDetails(ProjectFolder);
  CompilerBase.WarningsAsErrors := '5033;5024';
  CompilerBase.ConstantsReadOnly := True;
  CompilerBase.ImageBase := '140000000';
  Shell.ProjectArea.WriteProjectDetails(ProjectFolder, CompilerBase);
  var CompilerDebug := Shell.ProjectArea.ReadProjectDetails(ProjectFolder, 'Debug');
  CompilerDebug.AppType := 'console';
  Shell.ProjectArea.WriteProjectDetails(ProjectFolder, CompilerDebug, 'Debug');
  var CompilerDebugBack := Shell.ProjectArea.ReadProjectDetails(ProjectFolder, 'Debug');
  var CompilerText := TFile.ReadAllText(ProjectFileFor(ProjectFolder), TEncoding.UTF8);
  { Debug keeps only what it sets itself }
  var DebugOwnKeys := '';
  var CompilerDoc := ParseJsonObject(CompilerText);
  try
    for var KeyIndex := 0 to CompilerDoc.O['configurations'].O['Debug'].Count - 1 do
      DebugOwnKeys := DebugOwnKeys + CompilerDoc.O['configurations'].O['Debug'].Names[KeyIndex] + ',';
  finally
    CompilerDoc.Free;
  end;
  Check('project compiler and linker settings', (CompilerDebugBack.WarningsAsErrors = '5033;5024') and
    CompilerDebugBack.ConstantsReadOnly and (CompilerDebugBack.ImageBase = '140000000') and
    (CompilerDebugBack.AppType = 'console') and (Shell.ProjectArea.ReadProjectDetails(ProjectFolder).AppType = '') and
    (DebugOwnKeys = 'appType,'), CompilerText);
  { the same through the API (project.option, project.setOption with configuration): a configuration's own value,
    the project's it inherits, the project's value given again taking its own away }
  var OwnAnswer := ExecuteCommand('project.option', '{"key":"appType","configuration":"Debug"}');
  var InheritedAnswer := ExecuteCommand('project.option', '{"key":"imageBase","configuration":"Debug"}');
  ExecuteCommand('project.setOption', '{"key":"imageBase","value":"\"150000000\"","configuration":"Debug"}');
  var SetOwn := Shell.ProjectArea.ReadProjectDetails(ProjectFolder, 'Debug').ImageBase;
  ExecuteCommand('project.setOption', '{"key":"imageBase","value":"\"140000000\"","configuration":"Debug"}');
  var AfterSame := TFile.ReadAllText(ProjectFileFor(ProjectFolder), TEncoding.UTF8);
  var NoConfig := False;
  try
    ExecuteCommand('project.option', '{"key":"appType","configuration":"Nope"}');
  except
    on ECommandError do
      NoConfig := True;
  end;
  Check('project options by configuration (API)', OwnAnswer.Contains('"value":"console"') and
    OwnAnswer.Contains('"inherited":false') and InheritedAnswer.Contains('"value":"140000000"') and
    InheritedAnswer.Contains('"inherited":true') and (SetOwn = '150000000') and
    (Pos('150000000', AfterSame) = 0) and (Pos('"imageBase"', AfterSame, Pos('"imageBase"', AfterSame) + 1) = 0) and
    NoConfig, OwnAnswer + ' / ' + InheritedAnswer + ' / ' + AfterSame);
  { Project Options > Forms: the program's created forms read (a hand-written one too), written in a new order with
    one more - its unit added to the uses, the hand-written one kept }
  var ProgramText := 'program P;'#10#10'uses'#10'  Vcl.Base.Forms, MainUnit;'#10#10'begin'#10'  Application.Initialize;'#10 +
    '  Application.CreateForm(TMainForm, MainFormInstance);'#10'  Application.CreateForm(THandForm, HandForm);'#10 +
    '  Application.Run;'#10'end.'#10;
  var ReadForms := Shell.ProjectArea.AutoCreatedForms(ProgramText);
  var OtherForm := Default(TProjectForm);
  OtherForm.UnitName := 'OtherUnit';
  OtherForm.FormClass := 'TOtherForm';
  OtherForm.Variable := 'OtherFormInstance';
  var MainKnown := ReadForms[0];
  MainKnown.UnitName := 'MainUnit';
  var Rewritten := Shell.ProjectArea.WithAutoCreatedForms(ProgramText, [OtherForm, MainKnown, ReadForms[1]]);
  Check('project forms', (Length(ReadForms) = 2) and (ReadForms[1].Variable = 'HandForm') and
    Rewritten.Contains('  Vcl.Base.Forms, MainUnit, OtherUnit;') and
    Rewritten.Contains('  Application.Initialize;'#10'  Application.CreateForm(TOtherForm, OtherFormInstance);'#10 +
    '  Application.CreateForm(TMainForm, MainFormInstance);'#10'  Application.CreateForm(THandForm, HandForm);'#10 +
    '  Application.Run;') and not Rewritten.Contains(#13), Rewritten);
  TFile.WriteAllText(ProjectFileFor(ProjectFolder), OldProject, TEncoding.UTF8);
end;

{ the results told of the tests, and forgotten }
function ResultCount: Integer;
begin
  Result := 0;
  for var Entry in Shell.Testing.Entries do
    if Entry.Status <> '' then
      Inc(Result);
end;

procedure ForgetResults;
begin
  for var Entry in Shell.Testing.Entries do
    Entry.Status := '';
end;

procedure TestExplorer;
begin
  var RunDir := ExtractFilePath(ExpandFileName(ParamStr(1)));
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { the Test Explorer: a test project (LumiTests and a TTestCase with a pass, a failure and an error) listed,
    run, its failed ones run again; a double click goes to the method }
  var TestProject := TPath.Combine(RunDir, 'lumi-tests-' + IntToStr(GetTickCount64));
  ForceDirectories(TestProject);
  TFile.WriteAllText(ProjectFileFor(TestProject), '{ "main": "CalcTestProject.fpr", "paths": ["."] }');
  TFile.WriteAllText(TPath.Combine(TestProject, 'CalcTestProject.fpr'), 'program CalcTestProject;' + sLineBreak +
    '{$APPTYPE CONSOLE}' + sLineBreak + 'uses' + sLineBreak + '  LumiTests, CalcTests;' + sLineBreak + 'begin' + sLineBreak +
    '  RunTests;' + sLineBreak + 'end.' + sLineBreak);
  TFile.WriteAllText(TPath.Combine(TestProject, 'CalcTests.pas'), 'unit CalcTests;' + sLineBreak + 'interface' + sLineBreak +
    'uses' + sLineBreak + '  SysUtils, fpcunit, testregistry;' + sLineBreak + 'type' + sLineBreak + '  TCalcTests = class(TTestCase)' +
    sLineBreak + '  published' + sLineBreak + '    procedure TestAdd;' + sLineBreak + '    procedure TestWrong;' + sLineBreak +
    '    procedure TestRaises;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak +
    'procedure TCalcTests.TestAdd;' + sLineBreak + 'begin' + sLineBreak + '  CheckEquals(4, 2 + 2);' + sLineBreak + 'end;' + sLineBreak +
    'procedure TCalcTests.TestWrong;' + sLineBreak + 'begin' + sLineBreak + '  CheckEquals(3, 2 + 2);' + sLineBreak + 'end;' + sLineBreak +
    'procedure TCalcTests.TestRaises;' + sLineBreak + 'begin' + sLineBreak + '  raise Exception.Create(''boom'');' + sLineBreak +
    'end;' + sLineBreak + 'initialization' + sLineBreak + '  RegisterTest(TCalcTests);' + sLineBreak + 'end.' + sLineBreak);
  Shell.Testing.TestFolder := TestProject;
  Shell.Testing.RefreshTests;
  Shell.Testing.Wait;
  var TestsListed := Shell.Testing.Entries.Count;
  ExecuteCommand('run.runTests');
  Shell.Testing.Wait;
  var TestsShown := '';
  if Shell.Testing.TestTree.RootNodes.Count > 0 then
  begin
    var TestClassNode := Shell.Testing.TestTree.RootNodes[0].Children[0];
    for var TestIndex := 0 to TestClassNode.Children.Count - 1 do
      TestsShown := TestsShown + TestClassNode.Children[TestIndex].Text + ':' + TestClassNode.Children[TestIndex].SubText.Split([' '])[0] + ' ';
  end;
  var FailedNames := Shell.Testing.FailedTestNames;
  ForgetResults;
  Shell.Testing.RunTests(FailedNames);
  Shell.Testing.Wait;
  var RerunCount := ResultCount;
  var PageBeforeTests := Shell.Tabs.ActivePage;
  Shell.Testing.OpenTest(Shell.Testing.TestTree.RootNodes[0].Children[0].Children[1]);
  var OpenedLine := if Assigned(Shell.ActiveEditor) then Shell.ActiveEditor.Lines[Shell.ActiveEditor.TextPosition.Line] else '';
  ExecuteCommand('file.close');
  if Assigned(PageBeforeTests) then
    Shell.Tabs.ActivePage := PageBeforeTests;
  Pump;
  { coverage: a unit the program uses with a routine run and one not; its lines green and red, the results in the tree }
  TFile.WriteAllText(TPath.Combine(TestProject, 'CalcCore.pas'), 'unit CalcCore;' + sLineBreak + 'interface' + sLineBreak +
    'function Twice(A: Integer): Integer;' + sLineBreak + 'function Never(A: Integer): Integer;' + sLineBreak + 'implementation' +
    sLineBreak + 'function Twice(A: Integer): Integer;' + sLineBreak + 'begin' + sLineBreak + '  Result := A * 2;' + sLineBreak +
    'end;' + sLineBreak + 'function Never(A: Integer): Integer;' + sLineBreak + 'begin' + sLineBreak + '  Result := -A;' + sLineBreak +
    'end;' + sLineBreak + 'end.' + sLineBreak);
  TFile.WriteAllText(TPath.Combine(TestProject, 'CalcTestProject.fpr'), 'program CalcTestProject;' + sLineBreak +
    '{$APPTYPE CONSOLE}' + sLineBreak + 'uses' + sLineBreak + '  LumiTests, CalcTests, CalcCore;' + sLineBreak + 'begin' + sLineBreak +
    '  if Twice(1) = 2 then' + sLineBreak + '    RunTests;' + sLineBreak + 'end.' + sLineBreak);
  ForgetResults;
  Shell.Testing.RunTestsCovered;
  var CoreFile := LowerCase(TPath.Combine(TestProject, 'CalcCore.pas'));
  Check('tests: coverage', (Shell.Testing.CoverageLines.IndexOf(CoreFile + '|8:h') >= 0) and
    (Shell.Testing.CoverageLines.IndexOf(CoreFile + '|12:m') >= 0) and (ResultCount = 3),
    IntToStr(ResultCount) + ' ' + Shell.Testing.CoverageLines.CommaText + ' / ' +
    Copy(Shell.Testing.LastCoverageAnswer, 1, 600));
  Shell.Testing.CoverageLines.Clear;
  { a test under the debugger: a breakpoint in TestWrong stops it, then it runs to its end - in its own folder, the
    project's output gone (it was started there: "cannot start") }
  ExecuteCommand('project.clean');
  Shell.Testing.OpenTest(Shell.Testing.TestTree.RootNodes[0].Children[0].Children[1]);
  var TestEditor := Shell.ActiveEditor;
  var TestBreakLine := if Assigned(TestEditor) then TestEditor.TextPosition.Line + 1 else 0;
  Shell.Debugging.ToggleBreakpoint;
  Shell.Testing.DebugTest('TCalcTests.TestWrong');
  var TestDebugUntil := GetTickCount64 + 30000;
  while not Shell.Debugging.DebugPaused and Shell.Debugging.DebugRunning and (GetTickCount64 < TestDebugUntil) do
  begin
    Application.ProcessMessages;
    Sleep(20);
  end;
  var TestStoppedFile := Shell.Debugging.ExecutionFile;
  var TestStoppedLine := Shell.Debugging.ExecutionLine;
  { on to its end: the failed check's exception stops it too (as Delphi does) - on again }
  while Shell.Debugging.DebugRunning and (GetTickCount64 < TestDebugUntil + 10000) do
  begin
    if Shell.Debugging.DebugPaused then
      ExecuteCommand('run.run');
    Application.ProcessMessages;
    Sleep(20);
  end;
  Shell.Debugging.DebugTick(nil);
  var TestDebugState := '';
  if Shell.Debugging.DebugRunning then
    TestDebugState := Format(' still running, paused %s at %s %d: %s', [BoolToStr(Shell.Debugging.DebugPaused, True),
      ExtractFileName(Shell.Debugging.ExecutionFile), Shell.Debugging.ExecutionLine,
      string.Join(' || ', Shell.Debugging.RecentEvents)]);
  Shell.Debugging.ToggleBreakpoint;
  ExecuteCommand('file.close');
  if Assigned(PageBeforeTests) then
    Shell.Tabs.ActivePage := PageBeforeTests;
  Pump;
  Check('tests: debug a test', SameText(ExtractFileName(TestStoppedFile), 'CalcTests.pas') and
    (TestStoppedLine >= TestBreakLine) and (TestStoppedLine <= TestBreakLine + 3) and not Shell.Debugging.DebugRunning,
    Format('%s %d (breakpoint %d)', [TestStoppedFile, TestStoppedLine, TestBreakLine]) + TestDebugState);
  { Memory Leaks: a program that leaks a TList and a block, run: the report in the view, the TList made on its
    line 10 }
  var LeakFolder := TPath.Combine(TestProject, 'Leaky');
  ForceDirectories(LeakFolder);
  TFile.WriteAllText(ProjectFileFor(LeakFolder), '{ "main": "Leaky.fpr", "paths": ["."], "debugInfo": true }');
  TFile.WriteAllText(TPath.Combine(LeakFolder, 'Leaky.fpr'), 'program Leaky;' + sLineBreak + sLineBreak + 'uses Classes;' + sLineBreak +
    sLineBreak + 'var' + sLineBreak + '  Kept: TList;' + sLineBreak + '  Block: PInteger;' + sLineBreak + sLineBreak + 'begin' +
    sLineBreak + '  Kept := TList.Create;' + sLineBreak + '  New(Block);' + sLineBreak + 'end.' + sLineBreak);
  var LeakExe := '';
  var LeakBuilt := Shell.Testing.BuildTestProgram(LeakFolder, LeakExe);
  var LeakKeptOutput := Shell.LastOutput;
  Shell.LastOutput := LeakExe;
  Shell.Runner.RunProgram;
  var LeakUntil := GetTickCount64 + 30000;
  while Assigned(Shell.Runner.Running) and (GetTickCount64 < LeakUntil) do
  begin
    Application.ProcessMessages;
    Shell.Runner.WatchProgram;
    Sleep(20);
  end;
  Shell.LastOutput := LeakKeptOutput;
  var LeakShown := '';
  for var LeakIndex := 0 to Shell.LeakTree.RootNodes.Count - 1 do
  begin
    var LeakGroup := TTreeNode(Shell.LeakTree.RootNodes[LeakIndex]);
    LeakShown := LeakShown + LeakGroup.Text + ' [';
    for var FrameIndex := 0 to LeakGroup.Children.Count - 1 do
      LeakShown := LeakShown + LeakGroup.Children[FrameIndex].Text + ' ' + LeakGroup.Children[FrameIndex].SubText + '; ';
    LeakShown := LeakShown + '] ';
  end;
  Check('memory leaks', LeakBuilt and LeakShown.Contains('Leaky.fpr(10) Kept := TList.Create;') and
    LeakShown.Contains('Leaky.fpr(11)') and not FileExists(ExtractFilePath(LeakExe) + 'leaks.json'), LeakShown);
  { the same report in the log: a group, its frames indented, each frame of the program with its place }
  var LeakLogGroups := 0;
  var LeakLogFrames := 0;
  for var LeakRow := 0 to Shell.Output.Items.Count - 1 do
    if Shell.Output.Items[LeakRow].Data is TOutputEntry then
    begin
      var LeakEntry := TOutputEntry(Shell.Output.Items[LeakRow].Data);
      if (LeakEntry.Level = 0) and Shell.Output.Items[LeakRow].SubItems[1].Contains(': 1') then
        Inc(LeakLogGroups);
      if (LeakEntry.Level = 1) and SameText(ExtractFileName(LeakEntry.FileName), 'Leaky.fpr') and (LeakEntry.Line = 10) and
        Shell.Output.Items[LeakRow].SubItems[1].StartsWith('    ') then
        Inc(LeakLogFrames);
    end;
  Check('memory leaks in the log', (LeakLogGroups >= 2) and (LeakLogFrames >= 1),
    IntToStr(LeakLogGroups) + ' groups, ' + IntToStr(LeakLogFrames) + ' frames');
  { Run with Profiler: a program that spends its time in Slow - first in the profile, its loop line under it }
  var BusyFolder := TPath.Combine(TestProject, 'Busy');
  ForceDirectories(BusyFolder);
  TFile.WriteAllText(ProjectFileFor(BusyFolder), '{ "main": "Busy.fpr", "paths": ["."], "debugInfo": true }');
  TFile.WriteAllText(TPath.Combine(BusyFolder, 'Busy.fpr'), 'program Busy;' + sLineBreak + '{$APPTYPE CONSOLE}' + sLineBreak +
    sLineBreak + 'function Slow(N: Integer): Int64;' + sLineBreak + 'begin' + sLineBreak + '  Result := 0;' + sLineBreak +
    '  for var I := 1 to N do' + sLineBreak + '    Result := Result + I mod 7;' + sLineBreak + 'end;' + sLineBreak + sLineBreak +
    'begin' + sLineBreak + '  var Total: Int64 := 0;' + sLineBreak + '  for var Round := 1 to 10 do' + sLineBreak +
    '    Total := Total + Slow(10000000);' + sLineBreak + '  WriteLn(Total);' + sLineBreak + 'end.' + sLineBreak);
  var BusyExe: string;
  var BusyBuilt := Shell.Testing.BuildTestProgram(BusyFolder, BusyExe, True);
  var ProfileText := '';
  if BusyBuilt then
  begin
    Shell.Runner.ProfileProgram(BusyExe, []);
    var ProfileUntil := GetTickCount64 + 60000;
    while Shell.Debugging.DebugRunning and (GetTickCount64 < ProfileUntil) do
    begin
      Shell.Debugging.DebugTick(nil);
      Application.ProcessMessages;
      Sleep(20);
    end;
    Shell.Debugging.DebugTick(nil);
    if Shell.Runner.ProfileTree.RootNodes.Count > 0 then
    begin
      var Hottest := Shell.Runner.ProfileTree.RootNodes[0];
      ProfileText := Hottest.Text + ' | ' + Hottest.SubText;
      if Hottest.Children.Count > 0 then
        ProfileText := ProfileText + ' | ' + Hottest.Children[0].Text + ' ' + Hottest.Children[0].SubText;
    end;
  end;
  Check('profiler: the hottest routine and line', BusyBuilt and ProfileText.StartsWith('Slow ') and
    ProfileText.Contains('Busy.fpr(8)') and ProfileText.Contains('Result := Result + I mod 7;'), ProfileText);
  { File > New > Test Case: Shapes' first class tested (its method Draw), in the test program's uses; it builds and
    lists the new test with the others }
  var ShapesFolder := ExtractFilePath(MainFile);
  var CaseFolder := Shell.Testing.NewTestProjectIn(TestProject, ShapesFolder);
  var CaseFile := Shell.Testing.NewTestCase(TPath.Combine(ShapesFolder, 'Shapes.pas'), CaseFolder);
  var CaseText := if FileExists(CaseFile) then TFile.ReadAllText(CaseFile) else '';
  { asked for again, the tests written in it since stay }
  var CaseWritten := CaseText + '{ written by hand }' + sLineBreak;
  TFile.WriteAllText(CaseFile, CaseWritten, TEncoding.UTF8);
  var CaseAgain := Shell.Testing.NewTestCase(TPath.Combine(ShapesFolder, 'Shapes.pas'), CaseFolder);
  Check('new test case: the one that is there stays', SameText(CaseAgain, CaseFile) and
    (TFile.ReadAllText(CaseFile) = CaseWritten), CaseAgain);
  TFile.WriteAllText(CaseFile, CaseText, TEncoding.UTF8);
  var CaseMain := TFile.ReadAllText(TPath.Combine(CaseFolder, ExtractFileName(CaseFolder) + ProgramFileExtension));
  Shell.Testing.TestFolder := CaseFolder;
  Shell.Testing.RefreshTests;
  Shell.Testing.Wait;
  var CaseListed := '';
  for var CaseEntry in Shell.Testing.Entries do
    if CaseEntry.Project = CaseFolder then
      CaseListed := CaseListed + CaseEntry.UnitName + '|' + CaseEntry.TestClass + '|' + CaseEntry.Method + ',';
  for var CaseIndex := Shell.Tabs.PageCount - 1 downto 0 do
    if SameText(ExtractFilePath(Shell.Tabs.Pages[CaseIndex].Hint), IncludeTrailingPathDelimiter(CaseFolder)) then
    begin
      Shell.Tabs.ActivePage := Shell.Tabs.Pages[CaseIndex];
      ExecuteCommand('file.close');
    end;
  Check('new test case', CaseText.Contains('[Tests]') and CaseText.Contains('TShapeTests = class') and CaseText.Contains('procedure Draw;') and
    CaseText.Contains('TShape.Create') and CaseMain.Contains('ShapesTests') and
    (CaseListed = 'ShapesTests|TShapeTests|Draw,'), CaseListed + ' / ' + CaseText + ' / ' + CaseMain.Replace(sLineBreak, ' ') + ' / ' +
    TFile.ReadAllText(ProjectFileFor(CaseFolder)) + ' / ' + (if Shell.MessageArea.Errors.Items.Count > 0 then Shell.MessageArea.Errors.Items[0].Caption else '') + ' / ' +
    Copy(Shell.Output.MessageText, Max(1, Length(Shell.Output.MessageText) - 400), 400).Replace(sLineBreak, ' | '));
  Shell.Testing.TestFolder := '';
  Shell.ShowDockPanel('project');
  { Error Insight's check of the files these opened ends before its copy goes }
  var InsightUntil := GetTickCount64 + 20000;
  while Shell.Diagnostics.InsightRunning and (GetTickCount64 < InsightUntil) do
  begin
    Application.ProcessMessages;
    Sleep(20);
  end;
  RemoveTree(TestProject);
  Check('test explorer', (TestsListed = 3) and (TestsShown = Format('TestAdd:%s TestWrong:%s TestRaises:%s ',
    [SRes(@STestPassed), SRes(@STestFailed), SRes(@STestError)])) and (FailedNames = 'TCalcTests.TestWrong,TCalcTests.TestRaises') and
    (RerunCount = 2) and (OpenedLine = 'procedure TCalcTests.TestWrong;'),
    Format('listed %d, %s, failed %s, rerun %d, opened "%s"', [TestsListed, TestsShown, FailedNames, RerunCount, OpenedLine]));
end;

{ tests in the editor (LUMI_SELFTEST_ONLY=unitTests): the marks and what they run, the failures at the lines' ends, old
  results, the value taken over, rows of data, to a test and back, stopping, and what typing costs }
procedure TestUnitTests;

  function MarkOf(AEditor: TCodeEditor; const ALineText: string): string;
  const
    Kinds: array[TEditorRunMarkKind] of string = ('none', 'running', 'passed', 'failed', 'skipped');
  begin
    Result := '-';
    for var Mark in AEditor.RunMarks do
      if Trim(AEditor.Lines[Mark.Line]) = ALineText then
        Result := Kinds[Mark.Kind] + (if Mark.IsOld then ' old' else '');
  end;

  function NoteOf(AEditor: TCodeEditor; const ALineText: string): string;
  begin
    Result := '';
    for var Note in AEditor.LineNotes do
      if Trim(AEditor.Lines[Note.Line]) = ALineText then
        Result := Note.Text + (if Note.IsOld then ' old' else '');
  end;

  function LineOf(AEditor: TCodeEditor; const ALineText: string): Integer;
  begin
    Result := -1;
    for var I := 0 to AEditor.Lines.Count - 1 do
      if (Result < 0) and (Trim(AEditor.Lines[I]) = ALineText) then
        Result := I;
  end;

  { typing that has rested }
  procedure Rest;
  begin
    var Until_ := GetTickCount64 + 700;
    while GetTickCount64 < Until_ do
    begin
      Application.ProcessMessages;
      Sleep(10);
    end;
  end;

  { the window drawn into a bitmap: there also on a desktop that is not shown }
  procedure Picture(const AName: string);
  begin
    var Drawn := autofree Vcl.Graphics.TBitmap.Create;
    Drawn.PixelFormat := pf32bit;
    Drawn.SetSize(Shell.ClientWidth, Shell.ClientHeight);
    Shell.PaintTo(Drawn.Canvas.Handle, 0, 0);
    Drawn.SaveToFile(ExtractFilePath(ExpandFileName(ParamStr(1))) + AName + '.bmp');
  end;

  procedure CloseUnder(const AFolder: string);
  begin
    for var I := Shell.Tabs.PageCount - 1 downto 0 do
      if Shell.Tabs.Pages[I].Hint.ToLower.StartsWith(AFolder.ToLower) then
      begin
        Shell.Tabs.ActivePage := Shell.Tabs.Pages[I];
        if Assigned(Shell.ActiveEditor) then
          Shell.ActiveEditor.Modified := False;
        ExecuteCommand('file.close');
      end;
  end;

const
  Wrong = 'Check.Equal(3, 2 + 2);';
begin
  var Folder := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'lumi-unit-tests-' + IntToStr(GetTickCount64));
  ForceDirectories(Folder);
  var PageBefore := Shell.Tabs.ActivePage;
  TFile.WriteAllText(ProjectFileFor(Folder), '{ "main": "SumProject.fpr", "paths": ["."] }');
  TFile.WriteAllText(TPath.Combine(Folder, 'SumProject.fpr'), string.Join(sLineBreak, ['program SumProject;', '{$APPTYPE CONSOLE}', 'uses',
    '  LumiTests, Sums, SumTests;', 'begin', '  RunTests;', 'end.', '']));
  TFile.WriteAllText(TPath.Combine(Folder, 'Sums.pas'), string.Join(sLineBreak, ['unit Sums;', 'interface',
    'function Total(A, B: Integer): Integer;', 'function Doubled(const AText: string): string;', 'implementation',
    'function Total(A, B: Integer): Integer;', 'begin', '  Result := A + B;', 'end;',
    'function Doubled(const AText: string): string;', 'begin', '  Result := AText + AText;', 'end;', 'end.', '']));
  TFile.WriteAllText(TPath.Combine(Folder, 'SumTests.pas'), string.Join(sLineBreak, ['unit SumTests;', 'interface', 'uses',
    '  LumiTests, System.SysUtils, Sums;', 'type', '  [Tests]', '  TSumTests = class', '    [Test]', '    procedure Right;', '    [Test]',
    '    procedure Wrong;', '    [TestData(1, 2, 3)]', '    [TestData(2, 2, 5)]', '    procedure Rows(A, B, AExpected: Integer);', '    [Test]',
    '    procedure Open;', '    [Test]', '    procedure Slow;', '  end;', 'implementation', 'procedure TSumTests.Right;', 'begin',
    '  Check.Equal(4, Total(2, 2));', 'end;', 'procedure TSumTests.Wrong;', 'begin', '  ' + Wrong, 'end;',
    'procedure TSumTests.Rows(A, B, AExpected: Integer);', 'begin', '  Check.Equal(AExpected, Total(A, B));', 'end;',
    'procedure TSumTests.Open;', 'begin', '  Check.Equal(ToDo, Doubled(''ab''));', 'end;', 'procedure TSumTests.Slow;', 'begin',
    '  Sleep(GetEnvironmentVariable(''SUM_SLOW'').ToInteger);', '  Check.IsTrue(True);', 'end;', 'initialization',
    '  RegisterTests([TSumTests]);', 'end.', '']));
  SetEnvironmentVariableW('SUM_SLOW', '0');
  Shell.Testing.TestFolder := Folder;
  Shell.Testing.Clear;

  { the test at the caret: its method's, else its class's }
  var CaretTestEditor := TCodeEditor.Create(nil);
  try
    CaretTestEditor.Visible := False;
    CaretTestEditor.Parent := Shell;
    CaretTestEditor.Text := 'type' + sLineBreak + '  TShapeTests = class(TTestCase)' + sLineBreak + '  published' + sLineBreak +
      '    procedure TestArea;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak +
      'procedure TShapeTests.TestArea;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
      'procedure TShapeTests.Helper;' + sLineBreak + 'begin' + sLineBreak + 'end;';
    CaretTestEditor.TextPosition := GetPosition(1, 7);
    var InMethod := Shell.Testing.TestAtCaret(CaretTestEditor);
    CaretTestEditor.TextPosition := GetPosition(1, 11);
    var InHelper := Shell.Testing.TestAtCaret(CaretTestEditor);
    Check('test at caret', (InMethod = 'TShapeTests.TestArea') and (InHelper = 'TShapeTests'), InMethod + ' / ' + InHelper);
  finally
    CaretTestEditor.Free;
  end;
  { the marks before anything ran, a click on one runs that test alone }
  var Editor := Shell.OpenFile(TPath.Combine(Folder, 'SumTests.pas'));
  Pump;
  Check('tests: marks where a test is', (MarkOf(Editor, 'TSumTests = class') = 'none') and (MarkOf(Editor, 'procedure Wrong;') = 'none') and
    (MarkOf(Editor, '[TestData(2, 2, 5)]') = 'none') and (MarkOf(Editor, 'procedure TSumTests.Right;') = 'none') and
    (MarkOf(Editor, 'implementation') = '-'), IntToStr(Length(Editor.RunMarks)));
  Editor.OnRunMarkClick(Editor, LineOf(Editor, 'procedure Wrong;'), Point(0, 0));
  Pump;
  Shell.Testing.Wait;
  Check('tests: a mark runs its test alone', (Shell.Testing.Entries.Count = 1) and (MarkOf(Editor, 'procedure Wrong;') = 'failed') and
    (MarkOf(Editor, 'procedure TSumTests.Wrong;') = 'failed') and (MarkOf(Editor, 'TSumTests = class') = 'failed') and
    (MarkOf(Editor, 'procedure Right;') = 'none'), MarkOf(Editor, 'procedure Wrong;') + ' ' + IntToStr(Shell.Testing.Entries.Count) + ' ' +
    MarkOf(Editor, 'procedure Right;'));
  Check('tests: the failure at the end of its line', NoteOf(Editor, Wrong) = SRes(@STestExpectedActual, ['3', '4']), NoteOf(Editor, Wrong));

  { all: rows on their own, one that is not written is neither passed nor failed }
  ExecuteCommand('run.runTests');
  Shell.Testing.Wait;
  Check('tests: rows and what is not written', (MarkOf(Editor, '[TestData(1, 2, 3)]') = 'passed') and (MarkOf(Editor, '[TestData(2, 2, 5)]') = 'failed') and
    (NoteOf(Editor, '[TestData(2, 2, 5)]') = SRes(@STestExpectedActual, ['5', '4'])) and (MarkOf(Editor, 'procedure Open;') = 'skipped') and
    (NoteOf(Editor, 'Check.Equal(ToDo, Doubled(''ab''));') = SRes(@STestNotWritten) + ': "abab"') and (MarkOf(Editor, 'procedure Right;') = 'passed'),
    MarkOf(Editor, '[TestData(1, 2, 3)]') + ' ' + MarkOf(Editor, '[TestData(2, 2, 5)]') + ' ' + NoteOf(Editor, '[TestData(2, 2, 5)]') + ' ' +
    MarkOf(Editor, 'procedure Open;') + ' ' + NoteOf(Editor, 'Check.Equal(ToDo, Doubled(''ab''));'));
  { their pictures (out: unit-tests.bmp, unit-tests-old.bmp) }
  Shell.ShowDockPanel('tests');
  Editor.TopLine := 1;
  Pump;
  Picture('unit-tests');
  { Alt+Enter's: the value it got }
  var Fix: TEditorMarkerFix;
  var HasFix := Shell.Testing.ValueFix(Editor, LineOf(Editor, Wrong), Fix);
  var HasOpenFix := Shell.Testing.ValueFix(Editor, LineOf(Editor, 'Check.Equal(ToDo, Doubled(''ab''));'), Fix);
  var OfRow := Shell.Testing.ValueFix(Editor, LineOf(Editor, 'Check.Equal(AExpected, Total(A, B));'), Fix);
  Shell.Testing.ValueFix(Editor, LineOf(Editor, Wrong), Fix);
  if HasFix then
    Editor.ApplyMarkerFix(Fix);
  Shell.Testing.Tick;
  Check('tests: the value it got put in', HasFix and HasOpenFix and not OfRow and (LineOf(Editor, 'Check.Equal(4, 2 + 2);') > 0),
    BoolToStr(HasFix, True) + BoolToStr(HasOpenFix, True) + BoolToStr(OfRow, True));
  { edited: every result is of an earlier text, and offers no value }
  Check('tests: old after an edit', (MarkOf(Editor, 'procedure Right;') = 'passed old') and (NoteOf(Editor, '[TestData(2, 2, 5)]').EndsWith(' old')) and
    not Shell.Testing.ValueFix(Editor, LineOf(Editor, '[TestData(2, 2, 5)]'), Fix), MarkOf(Editor, 'procedure Right;'));
  Pump;
  Picture('unit-tests-old');
  ExecuteCommand('run.failedTests');
  Shell.Testing.Wait;
  Check('tests: the failed ones again', (MarkOf(Editor, 'procedure Wrong;') = 'passed') and (MarkOf(Editor, '[TestData(2, 2, 5)]') = 'failed') and
    (MarkOf(Editor, 'procedure Right;') = 'passed old'), MarkOf(Editor, 'procedure Wrong;') + ' ' + MarkOf(Editor, 'procedure Right;'));

  { changed outside: old too }
  ExecuteCommand('run.runTests');
  Shell.Testing.Wait;
  var BeforeOutside := MarkOf(Editor, 'procedure Right;');
  TFile.WriteAllText(TPath.Combine(Folder, 'Sums.pas'), TFile.ReadAllText(TPath.Combine(Folder, 'Sums.pas')).Replace('A + B', 'B + A'));
  var OutsideUntil := GetTickCount64 + 10000;
  while (MarkOf(Editor, 'procedure Right;') = BeforeOutside) and (GetTickCount64 < OutsideUntil) do
  begin
    Shell.Testing.Tick;
    Application.ProcessMessages;
    Sleep(50);
  end;
  Check('tests: old after a change outside', (BeforeOutside = 'passed') and (MarkOf(Editor, 'procedure Right;') = 'passed old'),
    BeforeOutside + ' ' + MarkOf(Editor, 'procedure Right;'));

  { the explorer: the failed ones alone, a name looked for }
  Shell.Testing.FailedOnly := True;
  Shell.Testing.ApplyEvents(Folder, ['{"event":"test","unit":"SumTests","class":"TSumTests","method":"Right","status":"pass","ms":1}']);
  var OnlyFailed := 0;
  for var Entry in Shell.Testing.Entries do
    if Assigned(Entry.Node) then
      Inc(OnlyFailed);
  Shell.Testing.FailedOnly := False;
  Check('test explorer: the failed ones alone', (OnlyFailed = 1) or (Shell.Testing.Entries.Count = 1), IntToStr(OnlyFailed));

  { stopped while one sleeps: the IDE was not held, and the results before stay }
  SetEnvironmentVariableW('SUM_SLOW', '60000');
  var StartedAt := GetTickCount64;
  Shell.Testing.RunTests;
  var CameBack := GetTickCount64 - StartedAt;
  var SlowUntil := GetTickCount64 + 60000;
  while (GetTickCount64 < SlowUntil) and (MarkOf(Editor, 'procedure Slow;') <> 'running') do
  begin
    Application.ProcessMessages;
    Sleep(20);
  end;
  var WhileRunning := MarkOf(Editor, 'procedure Slow;') + ' ' + MarkOf(Editor, 'procedure Right;');
  ExecuteCommand('run.stopTests');
  Shell.Testing.Wait;
  Check('tests: results as they come, and stopped', (WhileRunning = 'running passed') and (CameBack < 2000) and (GetTickCount64 - StartedAt < 55000) and
    (MarkOf(Editor, 'procedure Slow;') <> 'running') and not Shell.Testing.IsBusy, WhileRunning + ' ' + IntToStr(CameBack) + ' ms, ' +
    MarkOf(Editor, 'procedure Slow;'));
  SetEnvironmentVariableW('SUM_SLOW', '0');

  { rows: Tab from value to value, Enter a new row, in columns }
  Editor.TextPosition := GetPosition(Pos('1', Editor.Lines[LineOf(Editor, '[TestData(1, 2, 3)]')]), LineOf(Editor, '[TestData(1, 2, 3)]'));
  var Tabbed := Shell.Testing.DataKey(Editor, VK_TAB, []);
  var First := Editor.SelectedText;
  Shell.Testing.DataKey(Editor, VK_TAB, []);
  var Second := Editor.SelectedText;
  Editor.SelectedText := '1234';
  var RowLine := Editor.TextPosition.Line;
  Editor.TextPosition := GetPosition(Length(Editor.Lines[RowLine]) + 1, RowLine);
  var Entered := Shell.Testing.DataKey(Editor, VK_RETURN, []);
  Check('tests: rows of data', Tabbed and Entered and (First = '2') and (Second = '3') and (Editor.SelectedText = '1') and
    (Editor.Lines[RowLine] = '    [TestData(1, 2,   1234)]') and (Editor.Lines[RowLine + 1] = '    [TestData(1, 2, ''ToDo'')]') and
    not Shell.Testing.DataKey(Editor, VK_TAB, [ssCtrl]), First + '|' + Second + '|' + Editor.Lines[RowLine] + '|' + Editor.Lines[RowLine + 1]);
  Editor.DoUndo;

  { the same Tab from the keyboard; what is offered after "[" and after "Check." }
  Editor.TextPosition := GetPosition(Pos('2', Editor.Lines[LineOf(Editor, '[TestData(2, 2, 5)]')]), LineOf(Editor, '[TestData(2, 2, 5)]'));
  Editor.SetFocus;
  Pump;
  SendMessage(Shell.Handle, WM_KEYDOWN, VK_TAB, 1);
  Pump;
  var ByKey := Editor.SelectedText;
  var MarkLine := LineOf(Editor, '[Tests]');
  var Offered := '';
  var CompleteAt := procedure(ALine, AColumn: Integer)
    begin
      var Answer := autofree ParseJsonObject(ExecuteCommand('insight.complete', Format('{"path":%s,"line":%d,"column":%d}',
        [JsonQuote(TPath.Combine(Folder, 'SumTests.pas')), ALine, AColumn])));
      Offered := if Assigned(Answer) then Answer.ToJson else '';
    end;
  CompleteAt(MarkLine + 1, Pos('[', Editor.Lines[MarkLine]) + 1);
  var AfterBracket := Offered;
  CompleteAt(LineOf(Editor, 'Check.Equal(4, Total(2, 2));') + 1, Pos('.', Editor.Lines[LineOf(Editor, 'Check.Equal(4, Total(2, 2));')]) + 1);
  Check('tests: Tab from the keyboard, completion', (ByKey = '2') and AfterBracket.Contains('TestDataFile') and not AfterBracket.Contains('begin') and
    Offered.Contains('Raises'), ByKey + ' / ' + AfterBracket + ' / ' + Offered);
  CompleteAt := nil;

  { a class that is not registered, a method without [Test]: put right }
  var Unregistered := TPath.Combine(Folder, 'LostTests.pas');
  TFile.WriteAllText(Unregistered, string.Join(sLineBreak, ['unit LostTests;', 'interface', 'uses LumiTests;', 'type', '  [Tests]',
    '  TLostTests = class', '    [Test]', '    procedure One;', '    procedure TestTwo;', '  end;', 'implementation', 'procedure TLostTests.One;',
    'begin', 'end;', 'procedure TLostTests.TestTwo;', 'begin', 'end;', 'end.', '']));
  var Lost := Shell.OpenFile(Unregistered);
  for var Found in CodeInspections(Lost.Text) do
    if Found.Kind = 'testNotRun' then
    begin
      var Diagnostic := Default(TDiagnostic);
      Diagnostic.FileName := Unregistered;
      Diagnostic.Line := Found.Line;
      Diagnostic.Column := Found.Column;
      Diagnostic.Severity := 'warning';
      Diagnostic.Code := Found.Kind;
      Diagnostic.Message := Found.Message;
      { the one further down first moves nothing above it }
      for var LostFix in Shell.Diagnostics.DiagnosticFixes(Lost, Diagnostic, Diagnostic.Line - 1, Diagnostic.Column - 1, False) do
        if Diagnostic.Message.Contains('RegisterTests') then
          Shell.Diagnostics.ApplyEditorFix(Lost, LostFix);
    end;
  Check('tests: a class registered by its fix', Lost.Text.Contains('initialization' + sLineBreak + '  RegisterTests([TLostTests]);' + sLineBreak + 'end.') and
    (Length(CodeInspections(Lost.Text)) = 1), Lost.Text);
  for var Found in CodeInspections(Lost.Text) do
  begin
    var Diagnostic := Default(TDiagnostic);
    Diagnostic.FileName := Unregistered;
    Diagnostic.Line := Found.Line;
    Diagnostic.Column := Found.Column;
    Diagnostic.Severity := 'warning';
    Diagnostic.Code := Found.Kind;
    Diagnostic.Message := Found.Message;
    for var LostFix in Shell.Diagnostics.DiagnosticFixes(Lost, Diagnostic, Diagnostic.Line - 1, Diagnostic.Column - 1, False) do
      Shell.Diagnostics.ApplyEditorFix(Lost, LostFix);
  end;
  Check('tests: [Test] put in by its fix', CodeInspections(Lost.Text) = nil, Lost.Text);

  { to a routine's test: made, what it expects chosen; the same key goes back, and to the test that is there }
  var Tested := Shell.OpenFile(TPath.Combine(Folder, 'Sums.pas'));
  Tested.TextPosition := GetPosition(1, 5);
  var TestsBefore := Editor.Text;
  var Why := Shell.Testing.GoToTest(Tested, 1);
  var Made := Shell.ActiveEditor;
  var MadeText := Made.Text;
  var Chosen := Made.SelectedText;
  Check('go to test: made', (Why = '') and SameText(ExtractFileName(Shell.Tabs.ActivePage.Hint), 'SumsTests.pas') and (Chosen = 'ToDo') and
    MadeText.Contains('TSumsTests = class') and MadeText.Contains('Sums.Total(0, 0)') and MadeText.Contains('RegisterTests([TSumsTests]);') and
    (Editor.Text = TestsBefore) and TFile.ReadAllText(TPath.Combine(Folder, 'SumProject.fpr')).Contains('SumsTests'), Why + ' ' + Chosen + ' ' + MadeText);
  ExecuteCommand('run.goToTest');
  var BackAt := Shell.ActiveEditor.Lines[Shell.ActiveEditor.TextPosition.Line];
  ExecuteCommand('run.goToTest');
  var ThereAt := Shell.ActiveEditor.Lines[Shell.ActiveEditor.TextPosition.Line];
  Check('go to test: back and there', BackAt.StartsWith('function Total') and (ThereAt = 'procedure TSumsTests.Total;') and (Made.Text = MadeText),
    BackAt + ' / ' + ThereAt);
  Shell.OpenFile(TPath.Combine(Folder, 'Sums.pas'));
  Tested.TextPosition := GetPosition(1, 9);
  Shell.Testing.GoToTest(Tested, 2);
  Check('go to test: rows of data', Made.Text.Contains('[TestData('#39#39', '#39'ToDo'#39')]') and (Made.SelectedText = #39#39), Made.Text);
  Shell.Testing.RunTests;
  Shell.Testing.Wait;
  var NewOne := Shell.Testing.EntryNamed('TSumsTests.Total');
  Check('go to test: what it made builds and is not passed', Assigned(NewOne) and NewOne.IsNotWritten and (NoteOf(Made, Trim(Made.Lines[LineOf(Made, 'procedure TSumsTests.Total;') + 2])) =
    SRes(@STestNotWritten) + ': 0'), (if Assigned(NewOne) then NewOne.Status + ' ' + NewOne.Message else 'none') + ' ' + IntToStr(Length(Made.LineNotes)) + ' notes, first: ' + (if Length(Made.LineNotes) > 0 then IntToStr(Made.LineNotes[0].Line) + ' ' + Made.LineNotes[0].Text else '') + ' ' +
    (if Assigned(NewOne) and (NewOne.Failures <> nil) then NewOne.Failures[0].UnitName + ' ' + IntToStr(NewOne.Failures[0].Line) + ' ' + NewOne.Failures[0].LineText else '') + ' ' + Copy(Shell.Output.MessageText, 1, 400));

  { the open API: what an agent reads }
  var Listed := Shell.Testing.ResultsDoc;
  Check('test.list', (Listed.A['tests'].Count = Shell.Testing.Entries.Count) and Listed.ToJson.Contains('"expected"') and not Listed.B['running'], Listed.ToJson);
  Listed.Free;

  { a test in a script of the project's: its failure at the script's line, and there when it is opened }
  TFile.WriteAllText(TPath.Combine(Folder, 'MiniUnit.pas'), string.Join(sLineBreak, ['unit MiniUnit;', 'interface', 'uses', '  Vcl.Forms;', 'type',
    '  TMiniForm = class(TForm)', '  end;', 'implementation', '{$R *.form}', 'end.', '']));
  TFile.WriteAllText(TPath.Combine(Folder, 'MiniUnit.form'), string.Join(sLineBreak, ['format 1', '', 'form MiniForm: TMiniForm {', '  Width = 200',
    '  Height = 100', '  Caption = "Mini"', '}', '']));
  var ScriptFile := TPath.Combine(Folder, 'MiniForm.test.js');
  TFile.WriteAllText(ScriptFile, string.Join(sLineBreak, ['useForm(''TMiniForm'');', '', 'test(''its title'', () => {',
    '  Check.Equal(''Maxi'', form.Caption);', '});', '']));
  var PlainProject := TFile.ReadAllText(ProjectFileFor(Folder));
  TFile.WriteAllText(ProjectFileFor(Folder), '{ "main": "SumProject.fpr", "paths": ["."], "testScripts": ["*.test.js"] }');
  Shell.Testing.RunTests;
  Shell.Testing.Wait;
  var Scripted := Shell.Testing.EntryNamed('MiniForm.its title');
  var ScriptedText := 'no such test: ' + Copy(Shell.Output.MessageText, 1, 400);
  if Assigned(Scripted) then
  begin
    ScriptedText := Scripted.Status + ' ' + Scripted.Message;
    if Scripted.Failures <> nil then
      ScriptedText := ScriptedText + Format(' %d %s', [Scripted.Failures[0].Line, Scripted.Failures[0].LineText]);
    Shell.Testing.OpenTest(Scripted.Node);
    Pump;
    var ScriptEditor := Shell.EditorForFile(ScriptFile);
    if Assigned(ScriptEditor) then
      ScriptedText := ScriptedText + Format(' opened at %d', [ScriptEditor.TextPosition.Line + 1]);
  end;
  Check('tests: a script of the project', ScriptedText.StartsWith('fail ') and
    ScriptedText.EndsWith(' 4 Check.Equal(''Maxi'', form.Caption); opened at 3'), ScriptedText);
  TFile.WriteAllText(ProjectFileFor(Folder), PlainProject);

  { a unit of 20,000 lines with its tests: what a key costs with the marks and without }
  var Big := autofree TStringBuilder.Create;
  Big.Append('unit BigTests;'#10'interface'#10'uses LumiTests;'#10'type'#10'  [Tests]'#10'  TBigTests = class'#10);
  for var I := 1 to 2000 do
    Big.Append('    [Test] procedure Case' + IntToStr(I) + ';'#10);
  Big.Append('  end;'#10'implementation'#10);
  for var I := 1 to 2000 do
    Big.Append('procedure TBigTests.Case' + IntToStr(I) + ';'#10'begin'#10'  var A := 1;'#10'  var B := 2;'#10'  var C := A + B;'#10'  Check.Equal(3, C);'#10 +
      '  Check.Equal(1, A);'#10'end;'#10#10);
  Big.Append('end.'#10);
  TFile.WriteAllText(TPath.Combine(Folder, 'BigTests.pas'), Big.ToString);
  var BigEditor := Shell.OpenFile(TPath.Combine(Folder, 'BigTests.pas'));
  Pump;
  Rest;
  var Events: TArray<string> := nil;
  for var I := 1 to 2000 do
    Events := Events + [Format('{"event":"test","unit":"BigTests","class":"TBigTests","method":"Case%d","base":"Case%0:d","status":"pass","ms":1}', [I])];
  Shell.Testing.ApplyEvents(Folder, Events);
  var MarkCount := Length(BigEditor.RunMarks);
  var KeyCost := function(AWithTests: Boolean): Double
    begin
      var KeptChange := BigEditor.OnChange;
      if not AWithTests then
      begin
        BigEditor.RunMarks := nil;
        BigEditor.OnChange := procedure(Sender: TObject) begin end;
      end;
      BigEditor.TextPosition := GetPosition(3, 10000);
      Pump;
      var Clock := TStopwatch.StartNew;
      for var I := 1 to 200 do
      begin
        BigEditor.SelectedText := 'x';
        BigEditor.Update;
      end;
      Result := Clock.Elapsed.TotalMilliseconds / 200;
      BigEditor.OnChange := KeptChange;
    end;
  var CostWith := KeyCost(True);
  var ScanClock := TStopwatch.StartNew;
  var BigPlaces := Length(TestPlacesOf(BigEditor.Text));
  var ScanCost := ScanClock.Elapsed.TotalMilliseconds;
  ScanClock := TStopwatch.StartNew;
  Shell.Testing.EditorOpened(BigEditor);
  var MarkCost := ScanClock.Elapsed.TotalMilliseconds;
  Rest;
  var CostWithout := KeyCost(False);
  KeyCost := nil;
  Check('tests: typing in 20,000 lines', (MarkCount = 4001) and (BigPlaces >= 4000) and (MarkCost < 600) and (CostWith < CostWithout + 5) and (ScanCost < 400),
    Format('%d lines, %d marks, a key %.2f ms (%.2f without), looked through %.0f ms, with the marks made %.0f ms, %d places', [BigEditor.Lines.Count, MarkCount, CostWith, CostWithout, ScanCost, MarkCost, BigPlaces]));

  Shell.Testing.TestFolder := '';
  Shell.Testing.Clear;
  CloseUnder(Folder);
  if Assigned(PageBefore) then
    Shell.Tabs.ActivePage := PageBefore;
  var InsightUntil := GetTickCount64 + 20000;
  while Shell.Diagnostics.InsightRunning and (GetTickCount64 < InsightUntil) do
  begin
    Application.ProcessMessages;
    Sleep(20);
  end;
  RemoveTree(Folder);
end;

{ projects and their build alone (LUMI_SELFTEST_ONLY=build) }
procedure TestBuild;
begin
  HelloEditor;
  TestApiBuild;
  TestProjectDetails;
  TestBuildConfigurations;
  TestNewProjects;
  TestArchiveProject;
  TestProjectGroup;
  TestRemoveUnit;
  TestProjectOptions;
end;

{ packages alone (LUMI_SELFTEST_ONLY=packages) }
procedure TestPackages;
begin
  TestInstallPackages;
  TestNewPackages;
end;

{ waits, the messages handled, until ADone says so; False: not in AMilliseconds }
function WaitFor(const ADone: TFunc<Boolean>; AMilliseconds: Integer): Boolean;
begin
  var Until_ := GetTickCount64 + UInt64(AMilliseconds);
  Result := ADone();
  while not Result and (GetTickCount64 < Until_) do
  begin
    Application.ProcessMessages;
    Sleep(20);
    Result := ADone();
  end;
end;

{ a click at a point of the form being designed, as Windows sends it to the IDE's window (the form has none) }
procedure ClickDesign(ADesign: TDesign; X, Y: Integer; ADouble: Boolean = False);
begin
  var At := ADesign.Surface.PixelsToScreen(Point(X, Y));
  Winapi.Windows.ScreenToClient(Shell.Handle, At);
  var Param := LPARAM(Word(At.X) or (Cardinal(Word(At.Y)) shl 16));
  SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Param);
  SendMessage(Shell.Handle, WM_LBUTTONUP, 0, Param);
  if ADouble then
  begin
    SendMessage(Shell.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, Param);
    SendMessage(Shell.Handle, WM_LBUTTONUP, 0, Param);
  end;
  Pump;
end;

{ the program's window used: a name typed into its edit, Tab to its button, Space. A letter is its character alone:
  the program's own loop makes one more of a posted key }
procedure UseProgram(AWindow: HWND);
begin
  for var Ch in 'lumi' do
    PostMessage(AWindow, WM_CHAR, WPARAM(Ord(Ch)), 1);
  PostMessage(AWindow, WM_KEYDOWN, VK_TAB, 1);
  PostMessage(AWindow, WM_KEYUP, VK_TAB, 1);
  PostMessage(AWindow, WM_KEYDOWN, VK_SPACE, 1);
  PostMessage(AWindow, WM_KEYUP, VK_SPACE, 1);
end;

{ the line the debugger stopped on, in a screenshot: its white letters' pixels on the blue band (the letters kept their
  own colours, dark on it) }
function WhiteOnStoppedLine(const APicture: string): Integer;
begin
  Result := 0;
  var Bytes := TFile.ReadAllBytes(APicture);
  var Data := PInteger(@Bytes[10])^;
  var Width := PInteger(@Bytes[18])^;
  var Height := Abs(PInteger(@Bytes[22])^);
  for var Row := 0 to Height - 1 do
  begin
    var First := -1;
    var Last := -1;
    var Blue := 0;
    for var Column := 0 to Width - 1 do
      if PCardinal(@Bytes[Data + (Row * Width + Column) * 4])^ and $FFFFFF = $2A58B0 then
      begin
        Inc(Blue);
        Last := Column;
        if First < 0 then
          First := Column;
      end;
    if Blue < 200 then
      Continue;
    for var Column := First to Last do
      if PCardinal(@Bytes[Data + (Row * Width + Column) * 4])^ and $E0E0E0 = $E0E0E0 then
        Inc(Result);
  end;
end;

{ the IDE used from a new project to its debugging, one step on the other: File > New's dialog, two controls put on
  the form, a double click, the code typed, run, a breakpoint, closed and opened again. The program runs with its
  window off the screen (Unattended), the user's window stays in front }
procedure TestUserFlow;
begin
  var FlowRoot := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'use-' + IntToStr(GetTickCount64));
  var FlowFolder := TPath.Combine(FlowRoot, 'FlowApp');
  var FormTitle := 'Flow ' + IntToStr(GetCurrentProcessId);
  ForceDirectories(FlowRoot);
  Shell.SaveAll;

  { File > New > Application: the name typed, where it goes, Enter }
  var DialogSeen := False;
  Vcl.Base.Forms.Queue(procedure
    begin
      var Window := FindWindow(nil, PChar(SRes(@SNewProjectCaption)));
      var Shown := if Window <> 0 then Vcl.WinControls.FindControl(Window) else nil;
      if not (Shown is Vcl.Base.Forms.TForm) then
        Exit;
      DialogSeen := True;
      var NameTyped := False;
      for var I := 0 to Shown.ComponentCount - 1 do
        if (Shown.Components[I] is TEdit) and not (Shown.Components[I] is TButtonEdit) and not NameTyped then
        begin
          TEdit(Shown.Components[I]).Text := 'FlowApp';
          NameTyped := True;
        end
        else if Shown.Components[I] is TButtonEdit then
          TButtonEdit(Shown.Components[I]).Text := FlowRoot;
      SendMessage(Window, WM_KEYDOWN, VK_RETURN, 1);
    end);
  ExecuteCommand('file.new.vclApp');
  Pump;
  var Design := Shell.FormDesigner.ActiveDesign;
  var ProgramFile := TPath.Combine(FlowFolder, 'FlowApp' + ProgramFileExtension);
  var Made := DialogSeen and SameText(ExcludeTrailingPathDelimiter(Shell.FFolder), FlowFolder) and FileExists(ProgramFile) and
    Assigned(Design);
  Check('use: a new application from its dialog', Made, Format('dialog %s folder %s design %s', [BoolToStr(DialogSeen, True),
    Shell.FFolder, BoolToStr(Assigned(Design), True)]));
  if not Made then
    Exit;
  TFile.WriteAllText(ProgramFile, TFile.ReadAllText(ProgramFile, TEncoding.UTF8).Replace('  Application.Initialize;',
    '  Application.Initialize;' + sLineBreak + '  Application.Unattended := True;'), TEncoding.UTF8);

  { the form: an edit and a button from the palette, the title and the button's caption in the inspector }
  Shell.FormDesigner.PalettePick(Shell.Palette, Vcl.Edit.TEdit);
  ClickDesign(Design, 40, 40);
  Shell.FormDesigner.PalettePick(Shell.Palette, Vcl.Buttons.TButton);
  ClickDesign(Design, 40, 100);
  var Button := Design.Surface.FindComponent('Button1') as Vcl.Base.Controls.TControl;
  var SetCaption := procedure(AOf: TComponent; const AText: string)
    begin
      Design.Designer.Select(AOf as Vcl.Base.Controls.TControl);
      var Row := Shell.Inspector.VisibleItem('Caption');
      if Assigned(Row) then
        TInspectorAccess(Shell.Inspector).EditorFor(Row).SetValueText(AText);
    end;
  if Assigned(Button) then
    SetCaption(Button, '인사');
  SetCaption(Design.Surface, FormTitle);
  Check('use: controls on the form', Assigned(Button) and (Design.Surface.FindComponent('Edit1') <> nil) and
    (Design.Surface.Caption = FormTitle), Design.Designer.Save.Replace(#10, ' / '));
  if Button = nil then
    Exit;

  { a double click on the button: its handler, the code typed into it, Ctrl+S }
  ClickDesign(Design, Round(Button.Left) + 10, Round(Button.Top) + 8, True);
  var Editor := Shell.ActiveEditor;
  var UnitFile := TPath.Combine(FlowFolder, 'Unit1.pas');
  if Assigned(Editor) then
  begin
    TypeKeys('var Who := Edit1.Text;'#13'Caption := ''Hello '' + Who;');
    var SaveKey: Word := Ord('S');
    Shell.ShellKeyDown(Shell, SaveKey, [ssCtrl]);
    Pump;
  end;
  Shell.SaveAll;
  Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'use-code.bmp');
  var UnitText := TFile.ReadAllText(UnitFile, TEncoding.UTF8).Replace(#13, '');
  Check('use: double click, the code typed', UnitText.Contains('procedure TForm1.Button1Click(Sender: TObject);'#10'begin'#10 +
    '  var Who := Edit1.Text;'#10'  Caption := ''Hello '' + Who;'#10'end;'), UnitText.Replace(#10, ' / '));

  { run (Ctrl+Shift+F9), the program used, closed }
  var Title := function(AWindow: HWND): string
    begin
      var Buffer: array[0..255] of Char;
      SetString(Result, PChar(@Buffer[0]), GetWindowText(AWindow, Buffer, Length(Buffer)));
    end;
  var Window: HWND := 0;
  ExecuteCommand('run.withoutDebugging');
  var Appeared := WaitFor(function: Boolean
    begin
      Window := FindWindow(nil, PChar(FormTitle));
      Result := Window <> 0;
    end, 20000);
  var Greeted := False;
  if Appeared then
  begin
    UseProgram(Window);
    Greeted := WaitFor(function: Boolean begin Result := Title(Window).StartsWith('Hello '); end, 5000);
  end;
  var Greeting := Title(Window);
  if Appeared then
    PostMessage(Window, WM_CLOSE, 0, 0);
  WaitFor(function: Boolean
    begin
      Shell.Runner.WatchProgram;
      Result := not Assigned(Shell.Runner.Running);
    end, 10000);
  Check('use: the program run and used', Appeared and Greeted and Greeting.Contains('lumi') and
    not Assigned(Shell.Runner.Running) and (Shell.Runner.LastRunExitCode = 0), Format('appeared %s title "%s" exit %d errors %d %s',
    [BoolToStr(Appeared, True), Greeting, Shell.Runner.LastRunExitCode, Shell.MessageArea.Errors.Items.Count,
    if Shell.MessageArea.Errors.Items.Count > 0 then Shell.MessageArea.Errors.Items[0].Caption else '']));

  { F5 on the second line, F9: it stops there when the button is pressed, Who is read, F9 on, the program closed }
  var StopLine := -1;
  Editor := Shell.EditorForFile(UnitFile);
  if Assigned(Editor) then
    for var I := 0 to Editor.Lines.Count - 1 do
      if Editor.Lines[I].Contains('Caption := ''Hello ''') then
        StopLine := I;
  var StoppedAt := 0;
  var WhoSeen := '';
  var Reason := '';
  var WhiteSeen := 0;
  Appeared := False;
  if StopLine >= 0 then
  begin
    Editor.TextPosition := GetPosition(3, StopLine);
    SendMessage(Shell.Handle, WM_KEYDOWN, VK_F5, 1);
    SendMessage(Shell.Handle, WM_KEYDOWN, VK_F9, 1);
    Appeared := WaitFor(function: Boolean
      begin
        Window := FindWindow(nil, PChar(FormTitle));
        Result := Window <> 0;
      end, 20000);
    if Appeared then
    begin
      UseProgram(Window);
      if WaitFor(function: Boolean begin Result := Shell.Debugging.DebugPaused; end, 10000) then
      begin
        StoppedAt := Shell.Debugging.ExecutionLine;
        { why, when it is not the breakpoint: the last lines of the event log }
        Reason := Shell.Debugging.ExecutionFile;
        for var I := Max(0, Shell.Debugging.EventLog.Items.Count - 8) to Shell.Debugging.EventLog.Items.Count - 1 do
          Reason := Reason + ' | ' + Shell.Debugging.EventLog.Items[I].Caption;
        WhoSeen := Shell.Debugging.DebugEvaluate('Who');
        Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'use-debug.bmp');
        WhiteSeen := WhiteOnStoppedLine(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'use-debug.bmp');
        SendMessage(Shell.Handle, WM_KEYDOWN, VK_F9, 1);
      end;
      Greeted := WaitFor(function: Boolean begin Result := Title(Window).StartsWith('Hello '); end, 5000);
      Greeting := Title(Window);
      PostMessage(Window, WM_CLOSE, 0, 0);
    end;
    WaitFor(function: Boolean begin Result := not Shell.Debugging.DebugRunning; end, 10000);
    Shell.Debugging.DebugTick(nil);
  end;
  Check('use: stopped at a breakpoint, run on', Appeared and (StoppedAt = StopLine + 1) and WhoSeen.Contains('lumi') and Greeted and
    Greeting.Contains('lumi') and not Shell.Debugging.DebugRunning, Format('line %d stopped %d Who %s title "%s" running %s; %s',
    [StopLine + 1, StoppedAt, WhoSeen, Greeting, BoolToStr(Shell.Debugging.DebugRunning, True), Reason]));

  Check('use: the stopped line is white on blue', WhiteSeen > 30, IntToStr(WhiteSeen) + ' white pixels');

  { closed and opened again: the form with its controls and their event, the code as typed }
  Shell.CloseProject;
  Pump;
  var AllClosed := (Shell.FFolder = '') and (Length(Shell.FormDesigner.Designs) = 0);
  Shell.OpenFolder(FlowFolder);
  Pump;
  Shell.OpenFile(TPath.Combine(FlowFolder, 'Unit1.form'));
  Pump;
  Design := DesignOfFile('Unit1.form');
  var Kept := Assigned(Design) and (Design.Designed.Events.Values['Button1.OnClick'] = 'Button1Click') and
    (Design.Surface.Caption = FormTitle) and (Design.Surface.FindComponent('Edit1') <> nil) and
    (Shell.UnitText(UnitFile).Replace(#13, '') = UnitText) and not Design.Modified;
  Check('use: closed and opened again', AllClosed and Kept, Format('closed %s form %s', [BoolToStr(AllClosed, True),
    if Assigned(Design) then Design.Designer.Save.Replace(#10, ' / ') else 'not open']));
  Shell.CloseProject;
  Pump;
  WaitFor(function: Boolean begin Result := not Shell.Diagnostics.InsightRunning; end, 20000);
  RemoveTree(FlowRoot);
  Check('use: its folder removed', not DirectoryExists(FlowRoot), FlowRoot);
end;

{ the File menu: nothing made without a folder, Save As (the unit named as its file, its form with it, the program's
  uses), Save Project As into a folder with files, one project in the place of another }
procedure TestFileMenu;
begin
  var Root := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'file-menu-' + IntToStr(GetTickCount64));
  var First := TPath.Combine(Root, 'First');
  var Second := TPath.Combine(Root, 'R&D');
  Shell.CloseProjectAndGroup;
  Pump;

  { no folder open: the items grey, a call says why and writes nothing (it wrote Unit1.pas at the drive's root) }
  var AtRoot := FileExists('\Unit1.pas');
  var Grey := '';
  for var Id in ['file.new.unit', 'file.new.form', 'file.new.frame', 'file.new.dataModule', 'file.new.dialog.ok',
    'file.saveProjectAs'] do
    if FindCommand(Id).IsAvailable then
      Grey := Grey + Id + ' ';
  var Refused := '';
  try
    Shell.NewUnit;
  except
    on E: Exception do
      Refused := E.Message;
  end;
  Check('file: no new unit without a project', (Grey = '') and (Refused <> '') and (FileExists('\Unit1.pas') = AtRoot),
    Grey + Refused);

  for var Folder in [First, Second] do
  begin
    ForceDirectories(Folder);
    TFile.WriteAllText(TPath.Combine(Folder, 'Demo.fpr'), string.Join(sLineBreak, ['program Demo;', '', 'uses',
      '  Unit1;', '', 'begin', 'end.', '']), TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(Folder, 'Demo.lumiproj'), '{"main": "Demo.fpr", "paths": ["."]}', TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(Folder, 'Unit1.pas'), string.Join(sLineBreak, ['unit Unit1;', '', 'interface', '',
      'uses', '  Vcl.Forms;', '', 'type', '  TForm1 = class(TForm)', '  published', '  end;', '', 'implementation', '',
      '{$R *.form}', '', 'end.', '']), TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(Folder, 'Unit1.form'), 'format 1' + #10#10 + 'form Form1: TForm1 {' + #10 +
      '  Width = 320' + #10 + '  Height = 240' + #10 + '}' + #10, TEncoding.UTF8);
  end;

  { Save As }
  Shell.OpenProject(First, False);
  Shell.OpenFile(TPath.Combine(First, 'Unit1.pas'));
  Pump;
  var Bad := Shell.SavePageAs(Shell.Tabs.ActivePage, TPath.Combine(First, '1st unit.pas'));
  var Failure := Shell.SavePageAs(Shell.Tabs.ActivePage, TPath.Combine(First, 'Customers.pas'));
  var Written := TFile.ReadAllText(TPath.Combine(First, 'Customers.pas'), TEncoding.UTF8);
  var Before := TFile.ReadAllText(TPath.Combine(First, 'Unit1.pas'), TEncoding.UTF8);
  var Main := TFile.ReadAllText(TPath.Combine(First, 'Demo.fpr'), TEncoding.UTF8);
  Check('file: save as', (Bad <> '') and (Failure = '') and Written.Contains('unit Customers;') and
    Before.Contains('unit Unit1;') and FileExists(TPath.Combine(First, 'Customers.form')) and
    FileExists(TPath.Combine(First, 'Unit1.form')) and Main.Contains('Customers;') and not Main.Contains('Unit1') and
    (Shell.Tabs.ActivePage.Caption = 'Customers.pas') and not Shell.ActiveEditor.Modified,
    Bad + ' / ' + Failure + ' / ' + Shell.Tabs.ActivePage.Caption + ' / ' + Main.Replace(sLineBreak, ' '));
  var Same := Shell.OpenFile(TPath.Combine(First, 'Unit1.pas'));
  var OpenOne := Shell.SavePageAs(Shell.Tabs.ActivePage, TPath.Combine(First, 'Customers.pas'));
  Check('file: save as, not onto a file open in another tab', Assigned(Same) and (OpenOne <> '') and
    TFile.ReadAllText(TPath.Combine(First, 'Customers.pas'), TEncoding.UTF8).Contains('unit Customers;'), OpenOne);

  { a file that is gone: no tab for it (saving an empty one would make it) }
  var TabsBefore := Shell.Tabs.PageCount;
  var GoneRaised := False;
  try
    Shell.OpenFile(TPath.Combine(First, 'Gone.pas'));
  except
    on E: Exception do
      GoneRaised := True;
  end;
  Check('file: a file that is not there opens no tab', GoneRaised and (Shell.Tabs.PageCount = TabsBefore),
    Shell.Tabs.PageCount.ToString);

  { another project: the first one's files close; the one open again: they stay }
  Shell.OpenProject(First, False);
  var Stayed := Shell.Tabs.PageCount;
  Shell.OpenProject(TPath.Combine(Second, 'Demo.lumiproj'), False);
  Pump;
  Check('file: a project in the place of another', (Stayed = 2) and (Shell.Tabs.PageCount = 0) and
    SameText(Shell.FFolder, Second), Format('%d, %d, %s', [Stayed, Shell.Tabs.PageCount, Shell.FFolder]));

  { no file open: the program first, then - once it creates one - its main form in the designer }
  var ProgramFile := Shell.ProjectArea.MainFormFile;
  TFile.WriteAllText(TPath.Combine(Second, 'Demo.fpr'), string.Join(sLineBreak, ['program Demo;', '', 'uses',
    '  Vcl.Forms, Unit1;', '', 'begin', '  Application.CreateForm(TForm1, Form1);', '  Application.Run;', 'end.', '']), TEncoding.UTF8);
  var MainFormWanted := Shell.Options.OpenMainForm;
  Shell.Options.OpenMainForm := False;
  Shell.OpenProject(Second);
  Pump;
  Check('file: a project opens without its main form when the option is off', Shell.Tabs.PageCount = 0, Shell.Tabs.PageCount.ToString);
  Shell.Options.OpenMainForm := True;
  Shell.OpenProject(Second);
  Pump;
  Shell.Options.OpenMainForm := MainFormWanted;
  var Shown := if Shell.Tabs.PageCount = 1 then Shell.FormDesigner.DesignOnPage(Shell.Tabs.ActivePage) else nil;
  Check('file: a project opens with its main form', SameText(ExtractFileName(ProgramFile), 'Demo.fpr') and Assigned(Shown) and
    Shown.Showing and SameText(ExtractFileName(Shown.FileName), 'Unit1.form'), Format('%s, %d', [ProgramFile, Shell.Tabs.PageCount]));

  { a group open: closed with its project }
  Shell.ProjectArea.AddProjectToGroup(First);
  var Grouped := Shell.ProjectArea.GroupFile <> '';
  Shell.OpenFile(TPath.Combine(Second, 'Unit1.pas'));
  Shell.OpenProject(First, False);
  var InGroup := Shell.Tabs.PageCount;
  Shell.CloseAll;
  Check('file: close all, the group too', Grouped and (InGroup = 1) and (Shell.ProjectArea.GroupFile = '') and
    (Shell.Tree.RootNodes.Count = 0) and (Shell.FFolder = ''), Format('%s %d %s', [BoolToStr(Grouped, True), InGroup,
    Shell.ProjectArea.GroupFile]));

  { Save Project As: what is there already is counted (the menu asks), then the copy opens }
  Shell.OpenProject(First, False);
  var Taken := Shell.ProjectArea.SaveProjectAsConflicts(Second);
  var Copied := TPath.Combine(Root, 'Copy');
  var None := Shell.ProjectArea.SaveProjectAsConflicts(Copied);
  var CopyFailure := Shell.ProjectArea.SaveProjectAs(Copied);
  Check('file: save project as', (Taken = 4) and (None = 0) and (CopyFailure = '') and SameText(Shell.FFolder, Copied) and
    FileExists(TPath.Combine(Copied, 'Customers.form')), Format('%d %d %s %s', [Taken, None, CopyFailure, Shell.FFolder]));

  { a folder with & in its name reads as it is in the menu; one gone is left out }
  var KeptFavorites := Shell.Options.FavoriteProjects;
  Shell.Options.FavoriteProjects := Second + '|' + TPath.Combine(Root, 'gone');
  Shell.FavoriteMenuPopup(nil);
  var Favorites := Shell.FavoriteMenuItem;
  Check('file: favorites', (Favorites.Items.Count = 3) and (Favorites.Items[0].Caption = Second.Replace('&', '&&')),
    Favorites.Items[0].Caption + ' ' + IntToStr(Favorites.Items.Count));
  Shell.Options.FavoriteProjects := KeptFavorites;
  Shell.FavoriteMenuPopup(nil);

  Shell.CloseProjectAndGroup;
  Pump;
  WaitFor(function: Boolean begin Result := not Shell.Diagnostics.InsightRunning; end, 20000);
  RemoveTree(Root);
end;

{ the Edit, Search and Help menus: what each needs in front, the lock's check mark, the help documents }
procedure TestEditMenus;
begin
  { in front, whatever the checks before left there; at the end what they left is in front again }
  var FrontBefore := Shell.Tabs.ActivePage;
  var HelloWasOpen := Assigned(Shell.EditorForFile(TPath.Combine(Shell.FFolder, 'Hello.pas')));
  var MainWasOpen := Assigned(DesignOfFile('Main.form'));
  Shell.OpenFile(TPath.Combine(Shell.FFolder, 'Hello.pas'));
  Pump;
  var OnCode := FindCommand('edit.formatSource').IsAvailable and FindCommand('edit.xmlDoc').IsAvailable and
    FindCommand('search.replace').IsAvailable and FindCommand('search.findClass').IsAvailable;
  Shell.ActiveEditor.ReadOnly := True;
  var OnReadOnly := FindCommand('search.replace').IsAvailable or FindCommand('edit.formatSource').IsAvailable;
  Shell.ActiveEditor.ReadOnly := False;
  var Notes := TPath.Combine(Shell.FFolder, 'edit-menu.md');
  TFile.WriteAllText(Notes, '# Notes' + #10, TEncoding.UTF8);
  Shell.OpenFile(Notes);
  Pump;
  var OnText := FindCommand('edit.formatSource').IsAvailable or FindCommand('edit.xmlDoc').IsAvailable;
  var TextReplaced := FindCommand('search.replace').IsAvailable;
  Shell.CloseActive;
  TFile.Delete(Notes);
  Check('edit: on Pascal, a read-only file, another text', OnCode and not OnReadOnly and not OnText and TextReplaced,
    Format('%s %s %s %s', [BoolToStr(OnCode, True), BoolToStr(OnReadOnly, True), BoolToStr(OnText, True),
    BoolToStr(TextReplaced, True)]));

  var Design := MainFormDesign;
  Shell.Tabs.ActivePage := Design.Page;
  Design.Showing := True;
  Shell.FormDesigner.PlaceDesigns;
  Shell.CheckViewItems;
  var Unlocked := not FindCommand('edit.lockControls').Checked;
  ExecuteCommand('edit.lockControls');
  Shell.CheckViewItems;
  var Locked := FindCommand('edit.lockControls').Checked;
  var LockHeld := True;
  if Design.Surface.ChildCount > 0 then
  begin
    var Held := Design.Surface.Children[0];
    var LeftBefore := Held.Left;
    Design.Designer.Select(Held);
    Design.Designer.MoveSelected(8, 0);
    LockHeld := Held.Left = LeftBefore;
    Design.Designer.Select(nil);
  end;
  ExecuteCommand('edit.lockControls');
  Shell.CheckViewItems;
  Check('edit: lock controls is checked while on', Unlocked and Locked and not FindCommand('edit.lockControls').Checked, '');
  Check('edit: locked controls stay where they are', LockHeld, '');

  if not MainWasOpen then
    Shell.CloseActive;
  if not HelloWasOpen then
  begin
    Shell.OpenFile(TPath.Combine(Shell.FFolder, 'Hello.pas'));
    Shell.CloseActive;
  end;
  if Assigned(FrontBefore) then
    Shell.Tabs.ActivePage := FrontBefore;
  Shell.FormDesigner.PlaceDesigns;
  Pump;
end;

procedure TestCompletionList;
begin
  { Ctrl+Space: the IDE's candidates beside the editor's own (Shapes.pas is open: TShape) }
  var Candidates: TCompletionProposalParams := Default(TCompletionProposalParams);
  Candidates.Items := TTextEditorCompletionProposalItems.Create;
  try
    Shell.CodeInsight.CompletionExecute(Shell.ActiveEditor, Candidates);
    var Found := '';
    for var Candidate in Candidates.Items do
      if (Candidate.Keyword = 'TShape') or (Candidate.Keyword = 'Shapes') or (Candidate.Keyword = 'TButton') then
        Found := Found + Candidate.Keyword + ' ';
    Check('completion', (Pos('Shapes ', Found) > 0) and (Pos('TButton ', Found) > 0), Found);
  finally
    Candidates.Items.Free;
  end;
end;

procedure TestMetrics;
begin
  { code metrics and the units' dependencies: the project's routines listed, Hello and Shapes in the tree }
  ExecuteCommand('view.codeMetrics');
  ExecuteCommand('view.unitDependencies');
  var DependencyText := '';
  for var Index := 0 to Shell.ProjectArea.DependencyTree.RootNodes.Count - 1 do
    DependencyText := DependencyText + TTreeNode(Shell.ProjectArea.DependencyTree.RootNodes.Items[Index]).Text + ' ';
  Check('code metrics and dependencies', (Shell.CodeInsight.MetricsTree.RootNodes.Count > 0) and (Length(Shell.CodeInsight.MetricsRows) > 1) and
    (Pos('Shapes', DependencyText) > 0), IntToStr(Shell.CodeInsight.MetricsTree.RootNodes.Count) + ' / ' + DependencyText);
  { the class row: its inheritance depth and children; the unit row: its uses and users }
  var MetricsText := '';
  for var Index := 0 to Shell.CodeInsight.MetricsTree.RootNodes.Count - 1 do
  begin
    var UnitRow := Shell.CodeInsight.MetricsTree.RootNodes[Index];
    MetricsText := MetricsText + UnitRow.Text + ' | ';
    for var Child := 0 to UnitRow.Children.Count - 1 do
      MetricsText := MetricsText + UnitRow.Children[Child].Text + ' | ';
  end;
  { TShape = class: depth 1 (TObject's child), no children; Shapes uses SysUtils and Classes, no unit uses it }
  var UnitParts := Format(SRes(@SMetricsUnit), ['Shapes.pas', 0, 0, 0, 0, 2, 0]).Split([', ']);
  var UnitTail := UnitParts[High(UnitParts) - 1] + ', ' + UnitParts[High(UnitParts)];
  Check('code metrics: inheritance and coupling', MetricsText.Contains(Format(SRes(@SMetricsClass), ['TShape', 1, 1, 1, 1, 0])) and
    MetricsText.Contains(UnitTail + ' | '), MetricsText);
  { its picture (out: metrics.bmp): the tree opened, then the error list in front again }
  Shell.CodeInsight.MetricsTree.ExpandAll;
  Shell.ShowBottomPanel('metrics');
  Pump;
  Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'metrics.bmp');
  Shell.ShowBottomPanel('errors');
  { a routine's measures: its parameters, nesting, Halstead's counts; a long nested one is outside the limits }
  var Measured := MeasureRoutine('function Twice(const A, B: Integer; C: string): Integer;' + #10 + 'begin' + #10 +
    '  // twice' + #10 + '  if A > 0 then' + #10 + '  begin' + #10 + '    Result := A * 2;' + #10 + '  end' + #10 + '  else' + #10 +
    '    Result := B;' + #10 + 'end;');
  Check('code metrics: a routine', (Measured.Parameters = 3) and (Measured.Nesting = 1) and (Measured.Complexity = 2) and
    (Measured.CommentLines = 1) and (Measured.Lines = 10) and (Measured.CodeLines = 9) and (Measured.DistinctOperands > 3) and
    (Measured.Volume > 0) and (Measured.Maintainability > 0) and (Measured.Maintainability <= 100) and
    not OutsideLimits(Measured, TMetricLimits.Default),
    Format('params %d nesting %d cc %d comments %d lines %d code %d n2 %d V %.1f MI %d', [Measured.Parameters,
    Measured.Nesting, Measured.Complexity, Measured.CommentLines, Measured.Lines, Measured.CodeLines,
    Measured.DistinctOperands, Measured.Volume, Measured.Maintainability]));
end;

procedure TestCodeLens;
begin
  { parameter name hints: a call's parameters by name (not a header, not a string) }
  var HintRoutines := TStringList.Create;
  HintRoutines.Values['Bark'] := string.Join(', ', ParameterNamesOf('(const AText: string; var ACount, AMax: Integer): Boolean'));
  var CallHint := ParameterHintOf('  if Bark(''x'', N, 3) then', HintRoutines);
  var HeaderHint := ParameterHintOf('function Bark(const AText: string): Boolean;', HintRoutines);
  var StringHint := ParameterHintOf('  Log(''Bark(1)'');', HintRoutines);
  HintRoutines.Free;
  Check('parameter name hints', (CallHint = 'Bark(AText, ACount, AMax)') and (HeaderHint = '') and (StringHint = ''),
    CallHint + ' / ' + HeaderHint + ' / ' + StringHint);
  { Code Lens: a routine's whole-word uses, its headers not counted }
  var LensSource: TSourceText;
  LensSource.FileName := 'lens.pas';
  LensSource.Text := 'procedure Bark;' + #10 + 'begin end;' + #10 + 'procedure TDog.Run;' + #10 + 'begin' + #10 +
    '  Bark; Bark;  // Bark' + #10 + '  Log(''Bark''); Barking;' + #10 + 'end;';
  Check('code lens: references', Shell.CodeInsight.ReferenceCount([LensSource], 'Bark') = 2,
    IntToStr(Shell.CodeInsight.ReferenceCount([LensSource], 'Bark')));
end;

procedure TestCompletion;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { member completion: a variable's type's members and its ancestor's (the open Shapes.pas) }
  var CompletionEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  if Assigned(CompletionEditor) then
  begin
    var SavedShapes := CompletionEditor.Text;
    CompletionEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TShape = class' + sLineBreak + '    Color: Integer;' + sLineBreak + '    procedure Draw;' + sLineBreak + '  end;' + sLineBreak +
      '  TCircle = class(TShape)' + sLineBreak + '    property Radius: Integer read FRadius;' + sLineBreak + '  end;' + sLineBreak +
      'var' + sLineBreak + '  Main: TCircle;' + sLineBreak + 'implementation' + sLineBreak +
      'procedure Paint(AShape: TShape);' + sLineBreak + 'begin' + sLineBreak + '  var Ring := TCircle.Create;' + sLineBreak +
      '  Ring.Radius;' + sLineBreak + 'end;' + sLineBreak + 'end.';
    var OfVar := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Main', 3));
    var OfParam := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'AShape', 17));
    var OfInline := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Ring', 18));
    { a chain: Main.Owner (a TShape property) and Main.Parent(1) (a function's result) }
    CompletionEditor.Text := CompletionEditor.Text.Replace('    property Radius: Integer read FRadius;',
      '    property Radius: Integer read FRadius;' + sLineBreak + '    property Owner: TShape read FOwner;' + sLineBreak +
      '    function Parent(AIndex: Integer): TCircle;');
    var OfChain := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Main.Owner', 3));
    var OfCall := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Main.Parent(1).Owner', 3));
    Check('member completion: chains', OfChain.Contains('Draw|') and not OfChain.Contains('Radius|') and
      OfCall.Contains('Color|'), OfChain + ' / ' + OfCall);
    { null operators: what is before the last dot, and its members }
    var NullChain := '  Name := Main?.Parent(1)?[2]?.Owner?.';
    var OfNull := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Main?.Owner?', 3));
    Check('member completion: null operators', (ChainBefore(NullChain, Length(NullChain)) = 'Main?.Parent(1)?[2]?.Owner?') and
      (OfNull = OfChain), ChainBefore(NullChain, Length(NullChain)) + ' / ' + OfNull);
    { a lambda's parameter: its type from the event or the parameter it goes to }
    var BeforeLambda := CompletionEditor.Text;
    { another unit's private members are not offered (TStringList.ExchangeItemsInt); what autofree holds has its type }
    CompletionEditor.Text := BeforeLambda.Replace('  Main: TCircle;', '  Main: TCircle;' + sLineBreak + '  Names: TStringList;').Replace(
      'implementation', 'implementation' + sLineBreak + 'uses System.Classes;').Replace('  Ring.Radius;',
      '  Ring.Radius;' + sLineBreak + '  var Held := autofree TCircle.Create;' + sLineBreak + '  Held.Draw;');
    var OfNames := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Names', 3));
    var HeldType := '';
    for var Index := 0 to CompletionEditor.Lines.Count - 1 do
      if CompletionEditor.Lines[Index] = '  Held.Draw;' then
        HeldType := Shell.TypeNameOf(CompletionEditor, 'Held', Index + 1);
    Check('member completion: private members, autofree', OfNames.Contains('AddObject|') and
      not OfNames.Contains('ExchangeItemsInt|') and (HeldType = 'TCircle'), HeldType + ' / ' + OfNames);
    { nullable types: their own members after ".", those of the value after "?." and after Value }
    CompletionEditor.Text := BeforeLambda.Replace('  Main: TCircle;', '  Main: TCircle;' + sLineBreak + '  Spot: TShape?;').Replace(
      '  Ring.Radius;', '  Ring.Radius;' + sLineBreak + '  var Size := Spot ?? Ring;');
    var OfNullable := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Spot', 3));
    var OfValue := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Spot.Value', 3));
    var OfChained := string.Join(',', Shell.CodeInsight.MemberCompletions(CompletionEditor, 'Spot?', 3));
    Check('member completion: nullable types', OfNullable.Contains('HasValue|') and OfNullable.Contains('GetValueOrDefault|') and
      not OfNullable.Contains('Draw|') and OfValue.Contains('Draw|') and not OfValue.Contains('HasValue|') and (OfChained = OfValue),
      OfNullable + ' / ' + OfValue + ' / ' + OfChained);
    var SizeLine := 0;
    for var Index := 0 to CompletionEditor.Lines.Count - 1 do
      if CompletionEditor.Lines[Index].Contains('var Size :=') then
        SizeLine := Index + 2;
    var SizeType := Shell.TypeNameOf(CompletionEditor, 'Size', SizeLine);
    Check('the type of a value or another', SizeType = 'TShape', Format('%s, %d', [SizeType, SizeLine]));
    CompletionEditor.Text := CompletionEditor.Text.Replace('Spot ?? Ring;', 'Spot = nil ? Ring : Main;');
    SizeType := Shell.TypeNameOf(CompletionEditor, 'Size', SizeLine);
    Check('the type of A ? B : C', SizeType = 'TCircle', SizeType);
    { the braces of a lambda's body fold, and a directive's brace in it closes nothing; its text has no color of a comment }
    var BraceText := 'unit Folds;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'procedure A;' + sLineBreak +
      'begin' + sLineBreak + '  Run(() => {' + sLineBreak + '    {$R+} { note }' + sLineBreak + '    Save;' + sLineBreak + '  });' + sLineBreak +
      'end;' + sLineBreak + 'end.';
    CompletionEditor.Text := BraceText.Replace('=> {', '=> begin').Replace('  });', '  end);');
    Pump;
    var WordFolds := '';
    for var Index := 0 to CompletionEditor.AllCodeFoldingRanges.AllCount - 1 do
      WordFolds += Format('%d-%d ', [CompletionEditor.AllCodeFoldingRanges[Index].FromLine, CompletionEditor.AllCodeFoldingRanges[Index].ToLine]);
    CompletionEditor.Text := BraceText;
    Pump;
    var BraceFolds := '';
    for var Index := 0 to CompletionEditor.AllCodeFoldingRanges.AllCount - 1 do
      BraceFolds += Format('%d-%d ', [CompletionEditor.AllCodeFoldingRanges[Index].FromLine, CompletionEditor.AllCodeFoldingRanges[Index].ToLine]);
    Check('folding: the braces of a lambda', (BraceFolds = WordFolds) and BraceFolds.Contains('6-9 '), WordFolds + '/ ' + BraceFolds);
    Check('coloring: the braces of a lambda', not IsCommentAt(CompletionEditor, 7, 5) and not IsCommentAt(CompletionEditor, 8, 3) and
      IsCommentAt(CompletionEditor, 6, 13), '');
    CompletionEditor.Text := BeforeLambda;
    CompletionEditor.Text := BeforeLambda.Replace('    function Parent(AIndex: Integer): TCircle;', '    function Parent(AIndex: Integer): TCircle;' +
      sLineBreak + '    OnShape: procedure(AName: string; AShape: TShape) of object;' + sLineBreak +
      '    procedure Each(ACount: Integer; const ADone: TFunc<TCircle, TShape, Boolean>);').Replace('  Ring.Radius;',
      '  Main.OnShape := (N, S) =>' + sLineBreak + '    S.Draw;' + sLineBreak + '  Ring.Each(1, (C, D) =>' + sLineBreak +
      '    C.Radius > D.Color);' + sLineBreak + '  Ring.Each(ADone := (E, _) => E.Radius > 1, ACount := 2);' + sLineBreak + '  Ring.Radius;');
    var LambdaTypes := '';
    for var Name in ['N', 'S', 'C', 'D', 'E'] do
      LambdaTypes := LambdaTypes + Name + ':' + Shell.TypeNameOf(CompletionEditor, Name, 26) + ' ';
    Check('member completion: lambdas', LambdaTypes = 'N:string S:TShape C:TCircle D:TShape E:TCircle ', LambdaTypes);
    { the members of a value set in brackets and those a pattern tests }
    CompletionEditor.Text := BeforeLambda.Replace('    function Parent(AIndex: Integer): TCircle;', '    function Parent(AIndex: Integer): TCircle;' +
      sLineBreak + '    OnShape: procedure(AName: string; AShape: TShape) of object;').Replace('  Ring.Radius;',
      '  TCircle.Create with (Radius := 1, Owner.Color := 2, OnShape := (N, S) => S.Draw);' + sLineBreak +
      '  if AShape is TCircle (Radius: > 1, Owner: var O) var Whole then' + sLineBreak + '    Whole.Radius;' + sLineBreak +
      '  match Ring of' + sLineBreak + '    (Owner: (Color: var K)): K;' + sLineBreak + '  end;' + sLineBreak + '  Ring.Radius;');
    var Places := '';
    for var Index := 0 to CompletionEditor.Lines.Count - 1 do
      for var Word in ['Radius := 1', 'Owner.Color', 'Color := 2', 'Radius: >', 'Owner: var', 'Color: var'] do
        if CompletionEditor.Lines[Index].Contains(Word) then
          Places := Places + Shell.MemberQualifierAt(CompletionEditor, Index + 1, Pos(Word, CompletionEditor.Lines[Index])) + ' ';
    Check('members in brackets', Places = 'TCircle TCircle TCircle.Owner TCircle TCircle TShape ', Places);
    Places := Shell.MemberQualifierAt(CompletionEditor, CompletionEditor.Lines.Count, 1);
    for var Call in ['  Ring.Radius; Show(', '  Show(1, Draw(', '  match Ring of nil: Show('] do
    begin
      var Lines := CompletionEditor.Text;
      CompletionEditor.Text := Lines.Replace('  match Ring of', Call + sLineBreak + '  match Ring of');
      for var Index := 0 to CompletionEditor.Lines.Count - 1 do
        if CompletionEditor.Lines[Index] = Call then
          Places := Places + Shell.MemberQualifierAt(CompletionEditor, Index + 1, Length(Call) + 1);
      CompletionEditor.Text := Lines;
    end;
    Check('no members in the brackets of a call', Places = '', Places);
    Places := '';
    for var Name in ['S', 'O', 'Whole', 'K'] do
      Places := Places + Name + ':' + Shell.TypeNameOf(CompletionEditor, Name, 26) + ' ';
    Check('types of names in patterns', Places = 'S:TShape O:TShape Whole:TCircle K:Integer ', Places);
    CompletionEditor.Text := BeforeLambda;
    Check('member completion', OfVar.Contains('Radius|property: Integer') and OfVar.Contains('Draw|procedure') and
      OfVar.Contains('Color|var: Integer') and OfParam.Contains('Draw|') and not OfParam.Contains('Radius') and
      OfInline.Contains('Radius|'), OfVar + ' / ' + OfParam + ' / ' + OfInline);
    { find declaration: Ring.Radius -> the property's line in TCircle }
    { (two lines more since the chain check: Ring.Radius is on line 19) }
    CompletionEditor.TextPosition := GetPosition(9, 18);
    var Target: string;
    var DeclLine, DeclColumn: Integer;
    var FoundIt := Shell.CodeInsight.FindDeclaration(CompletionEditor, ExtractFilePath(MainFile) + 'Shapes.pas', Target, DeclLine, DeclColumn);
    Check('find declaration', FoundIt and SameText(ExtractFileName(Target), 'Shapes.pas') and (DeclLine = 9) and (DeclColumn = 14),
      Format('%s %s %d,%d', [BoolToStr(FoundIt, True), Target, DeclLine, DeclColumn]));
    { Ctrl-click an inherited method in a platform unit that is outside the project. }
    var PageBeforeLibraryClick := Shell.Tabs.ActivePage;
    Shell.OpenFile(ExtractFilePath(MainFile) + 'Shapes.pas');
    CompletionEditor.Text := 'unit Shapes;'#10'interface'#10'uses Data.Sql.Components;'#10 +
      'implementation'#10'procedure Probe(MonthlySales: TQuery);'#10'begin'#10 +
      '  MonthlySales.ForEach(nil);'#10'end;'#10'end.';
    CompletionEditor.TextPosition := GetPosition(1, 0);
    Pump;
    var Click := CompletionEditor.ViewPositionToPixels(CompletionEditor.TextToViewPosition(GetPosition(18, 6)));
    CompletionEditor.OnMouseUp(CompletionEditor, mbLeft, [ssCtrl], Click.X + 2, Click.Y + 2);
    Pump;
    var LibraryEditor := Shell.ActiveEditor;
    var LibraryTarget := Shell.Tabs.ActivePage.Hint;
    var LibraryDeclaration := (LibraryEditor <> CompletionEditor) and
      SameText(ExtractFileName(LibraryTarget), 'Data.Sql.Components.pas') and
      LibraryEditor.Lines[LibraryEditor.TextPosition.Line].Contains('procedure ForEach');
    Check('Ctrl-click opens inherited platform declaration', LibraryDeclaration, LibraryTarget);
    if LibraryEditor <> CompletionEditor then
      ExecuteCommand('file.close');
    Shell.Tabs.ActivePage := PageBeforeLibraryClick;
    { parameter hint: Paint(Ring, | - the second parameter of a two-parameter routine }
    CompletionEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
      'procedure Paint(AShape: TObject; const AColor, AWidth: Integer);' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
      'procedure Use;' + sLineBreak + 'begin' + sLineBreak + '  Paint(nil, Ord(''a''), ' + sLineBreak + 'end;' + sLineBreak + 'end.';
    CompletionEditor.TextPosition := GetPosition(Length('  Paint(nil, Ord(''a''), ') + 1, 8);
    var HintSignature, HintMarked: string;
    var HintArgument: Integer;
    var HasHint := Shell.CodeInsight.ParameterHint(CompletionEditor, HintSignature, HintMarked, HintArgument);
    Check('parameter hint', HasHint and (HintArgument = 2) and
      (HintMarked = 'Paint(AShape: TObject; **const AColor, AWidth: Integer**)'), HintMarked);
    { find unit: TJsonObject is the library's System.Json; added to the implementation's uses once }
    CompletionEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak + '  SysUtils;' + sLineBreak +
      'implementation' + sLineBreak + 'uses' + sLineBreak + '  Classes;' + sLineBreak + 'end.';
    var JsonUnits := string.Join(',', Shell.CodeInsight.UnitsDeclaring(CompletionEditor, 'TJsonObject'));
    var AddedOnce := Shell.AddUsesUnit(CompletionEditor, 'System.Json');
    var AddedTwice := Shell.AddUsesUnit(CompletionEditor, 'System.Json');
    { completion: TJsonArray chosen (one unit, System.Json - used now) adds nothing more; a member after a dot never }
    CompletionEditor.Text := CompletionEditor.Text.Replace('end.', 'procedure P;' + sLineBreak + 'begin' + sLineBreak + '  TJsonArray' +
      sLineBreak + 'end;' + sLineBreak + 'end.');
    CompletionEditor.TextPosition := GetPosition(Length('  TJsonArray') + 1, 10);
    var AutoAdded := Shell.CodeInsight.CompletionUsesUnit(CompletionEditor, 'TJsonArray');
    CompletionEditor.Lines[10] := '  TButton';
    CompletionEditor.TextPosition := GetPosition(Length('  TButton') + 1, 10);
    var ButtonUnit := Shell.CodeInsight.CompletionUsesUnit(CompletionEditor, 'TButton');
    Check('completion adds the unit', (ButtonUnit = 'Vcl.Buttons') and CompletionEditor.Text.Contains('  Classes,' + sLineBreak + '  System.Json,' + sLineBreak + '  Vcl.Buttons;'),
      ButtonUnit + ' / ' + string.Join(',', Shell.CodeInsight.UnitsDeclaring(CompletionEditor, 'TButton')));
    Check('find unit', JsonUnits.Contains('System.Json') and AddedOnce and not AddedTwice and (AutoAdded = '') and
      (CompletionEditor.Lines[6] = '  Classes,') and CompletionEditor.Lines[7].StartsWith('  System.Json') and
      (CompletionEditor.Lines[3] = '  SysUtils;'), JsonUnits + ' / ' + CompletionEditor.Lines[6] + ' / ' + CompletionEditor.Lines[7]);
    { declaration tip over Radius (the find-declaration text again) }
    CompletionEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TCircle = class' + sLineBreak + '    property Radius: Integer read FRadius;' + sLineBreak + '  end;' + sLineBreak +
      'var' + sLineBreak + '  Main: TCircle;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Use;' + sLineBreak +
      'begin' + sLineBreak + '  Main.Radius;' + sLineBreak + 'end;' + sLineBreak + 'end.';
    var Tip := Shell.CodeInsight.DeclarationTip(CompletionEditor, GetPosition(9, 11));
    Check('declaration tip', Tip.StartsWith('property TCircle.Radius: Integer') and Tip.Contains('Shapes.pas (5)'), Tip);
    CompletionEditor.Text := SavedShapes;
  end;
end;

procedure TestNavigationBar;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { the navigation bar: the unit's types, the caret's method chosen }
  var NavEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  if Assigned(NavEditor) and Assigned(Shell.NavBarOf(NavEditor)) then
  begin
    var SavedNav := NavEditor.Text;
    NavEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TShape = class' + sLineBreak + '    procedure Draw;' + sLineBreak + '    procedure Fill;' + sLineBreak + '  end;' + sLineBreak +
      'implementation' + sLineBreak + 'procedure TShape.Draw;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
      'procedure TShape.Fill;' + sLineBreak + 'begin' + sLineBreak + '  Draw;' + sLineBreak + 'end;' + sLineBreak + 'end.';
    NavEditor.TextPosition := GetPosition(3, 14);
    var Bar := Shell.NavBarOf(NavEditor);
    Shell.UpdateNavBar(Bar);
    Check('navigation bar', (Bar.Types.Items.Count = 2) and (Bar.Types.ItemIndex = 1) and (Bar.Members.Items.Count = 2) and
      (Bar.Members.ItemIndex = 1) and Bar.Members.Items[1].StartsWith('Fill'),
      Format('%d %d %d %d', [Bar.Types.Items.Count, Bar.Types.ItemIndex, Bar.Members.Items.Count, Bar.Members.ItemIndex]));
    { its list drops down inside the IDE window (an overlay, as GPUI): no window, the activation stays.
      Its page in front first: the designer's window (a child window) would cover the list }
    var NavPageBefore := Shell.Tabs.ActivePage;
    Shell.OpenFile(ExtractFilePath(MainFile) + 'Shapes.pas');
    Pump;
    var ListOpened := False;
    var ListInside := False;
    var ListPlace := '';
    Vcl.Base.Forms.Queue(procedure
      begin
        ListOpened := HasActivePopupControl;
        ListPlace := PopupControlsPlaces;
        ListInside := PopupControlsShownInside;
        Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'dropdown.bmp');
        CloseUnrelatedPopups(nil);
      end);
    Bar.Types.ShowDropdown;
    Pump;
    Check('drop-down inside the window', ListOpened and ListInside and not HasActivePopupControl,
      'opened=' + BoolToStr(ListOpened, True) + ' inside=' + BoolToStr(ListInside, True) + ' at ' + ListPlace);
    { the list open, the keys through the window (a dialog's Enter and Esc go to its buttons first): Up moves from
      the current line (shown chosen), the value kept until Enter picks it; Esc closes the list only }
    Bar.Types.SetFocus;
    var IndexWhileOpen := -1;
    var EnterLeftOpen := False;
    var EscClosed := False;
    Vcl.Base.Forms.Queue(procedure
      begin
        SendMessage(Shell.Handle, WM_KEYDOWN, VK_UP, 1);
        IndexWhileOpen := Bar.Types.ItemIndex;
        SendMessage(Shell.Handle, WM_KEYDOWN, VK_RETURN, 1);
        { not closed by it: closed here, after the key's turn (the run waited for ever) }
        Vcl.Base.Forms.Queue(procedure
          begin
            EnterLeftOpen := HasActivePopupControl;
            CloseUnrelatedPopups(nil);
          end);
      end);
    Bar.Types.ShowDropdown;
    Pump;
    var IndexPicked := Bar.Types.ItemIndex;
    var ClosedOnEnter := not EnterLeftOpen and not HasActivePopupControl;
    var DropLeftOpen := False;
    Vcl.Base.Forms.Queue(procedure
      begin
        SendMessage(Shell.Handle, WM_KEYDOWN, VK_ESCAPE, 1);
        { the list not closed by it: closed here, after the key's turn }
        Vcl.Base.Forms.Queue(procedure
          begin
            DropLeftOpen := HasActivePopupControl;
            CloseUnrelatedPopups(nil);
          end);
      end);
    Bar.Types.ShowDropdown;
    Pump;
    EscClosed := not DropLeftOpen and not HasActivePopupControl;
    Check('drop-down keys', (IndexWhileOpen = 1) and (IndexPicked = 0) and ClosedOnEnter and EscClosed,
      Format('open %d picked %d enter %s esc %s', [IndexWhileOpen, IndexPicked, BoolToStr(ClosedOnEnter, True),
      BoolToStr(EscClosed, True)]));
    { the page that was in front, for the checks after this one }
    Shell.Tabs.ActivePage := NavPageBefore;
    Pump;
    NavEditor.Text := SavedNav;
  end;
end;

procedure TestClassCompletion;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  var NavEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  { class completion: Paint (no body) gets one, Size's FSize a field and SetSize a method; then the toggle
    goes between Paint's declaration and its body }
  if Assigned(NavEditor) then
  begin
    var SavedComplete := NavEditor.Text;
    NavEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TShape = class' + sLineBreak + '    procedure Paint(const AColor: Integer);' + sLineBreak +
      '    property Size: Integer read FSize write SetSize;' + sLineBreak + '  end;' + sLineBreak +
      'implementation' + sLineBreak + 'end.';
    NavEditor.TextPosition := GetPosition(5, 4);
    var Added := Shell.CodeInsight.CompleteClass(NavEditor);
    var Completed := NavEditor.Text;
    { Paint's declaration, three lines down now (private, FSize, SetSize above it) }
    NavEditor.TextPosition := GetPosition(5, 7);
    var BodyLine := Shell.OtherSideLine(NavEditor);
    NavEditor.TextPosition := GetPosition(3, BodyLine);
    var BackLine := Shell.OtherSideLine(NavEditor);
    Check('class completion', (Added = 3) and Completed.Contains('procedure TShape.Paint(const AColor: Integer);') and
      Completed.Contains('procedure TShape.SetSize(const AValue: Integer);') and Completed.Contains('      FSize: Integer;') and
      Completed.Contains('      procedure SetSize(const AValue: Integer);') and (BodyLine > 10) and
      NavEditor.Lines[BodyLine - 1].StartsWith('procedure TShape.Paint') and (BackLine = 8),
      Format('%d %d / %s', [Added, BodyLine, Completed.Replace(sLineBreak, ' | ')]));
    NavEditor.Text := SavedComplete;
  end;
end;

procedure TestInterfaces;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  var ShapesFile := TPath.Combine(Shell.FFolder, 'Shapes.pas');
  var NavEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  { interfaces: Shift+Ctrl+C in the interface declares the Get/Set its property names; the class is then marked
    behind it (Area another signature, GetName and SetName missing); Shift+Ctrl+C in the class fixes all three; the
    gutter links TCircle.Area to IShape.Area; a rename of IShape.Area takes the class's too; Extract Interface
    takes the public methods and turns TObject into TInterfacedObject }
  if Assigned(NavEditor) then
  begin
    var SavedInterfaces := NavEditor.Text;
    NavEditor.Text := string.Join(sLineBreak, ['unit Shapes;', 'interface', 'type', '  IShape = interface',
      '    function Area(const AScale: Double): Double;', '    property Name: string read GetName write SetName;', '  end;',
      '  TCircle = class(TInterfacedObject, IShape)', '  public', '    function Area(const AScale: Integer): Double;', '  end;',
      'implementation', 'function TCircle.Area(const AScale: Integer): Double;', 'begin', 'end;', 'end.']);
    NavEditor.TextPosition := GetPosition(5, 5);
    var Accessors := Shell.CodeInsight.CompleteClass(NavEditor);
    var AfterAccessors := NavEditor.Text;
    var GapsBefore := Shell.CodeInsight.InterfaceDiagnostics(NavEditor, ShapesFile);
    var GapText := if Length(GapsBefore) > 0 then GapsBefore[0].Message else '';
    NavEditor.TextPosition := GetPosition(5, 10);
    var Implemented := Shell.CodeInsight.CompleteClass(NavEditor);
    var AfterImplement := NavEditor.Text;
    var GapsAfter := Shell.CodeInsight.InterfaceDiagnostics(NavEditor, ShapesFile);
    var Linked := False;
    var LinkText := '';
    for var Mark in Shell.CodeInsight.OverrideMarks(NavEditor, ShapesFile) do
    begin
      LinkText := LinkText + IntToStr(Mark.Line0) + ':' + string.Join(',', Mark.Implements) + '/' +
        string.Join(',', Mark.ImplementedBy) + ' ';
      for var Name in Mark.Implements do
        if SameText(Name, 'IShape.Area') then
          Linked := True;
    end;
    var AreaOld: string;
    var AreaHandler: Boolean;
    var AreaSpots := 0;
    for var Spot in Shell.Refactoring.RenameSpots(NavEditor, GetPosition(14, 4), AreaOld, AreaHandler) do
      if SameText(ExtractFileName(Spot.FileName), 'Shapes.pas') then
        Inc(AreaSpots);
    Check('interfaces: accessors, gaps, implement, links, rename', (Accessors = 2) and
      AfterAccessors.Contains('    function GetName: string;') and AfterAccessors.Contains('    procedure SetName(const AValue: string);') and
      (Length(GapsBefore) = 1) and (GapsBefore[0].Code = 'interface-gap') and GapText.Contains('GetName') and
      (Implemented = 3) and AfterImplement.Contains('function TCircle.Area(const AScale: Double): Double;') and
      AfterImplement.Contains('procedure TCircle.SetName(const AValue: string);') and (Length(GapsAfter) = 0) and Linked and
      (AreaSpots = 3), Format('%d %d %d %d %s %d / %s / %s', [Accessors, Length(GapsBefore), Implemented, Length(GapsAfter),
      BoolToStr(Linked, True) + ' ' + LinkText + ShapesFile, AreaSpots, GapText, AfterImplement.Replace(sLineBreak, ' | ')]));
    NavEditor.Text := string.Join(sLineBreak, ['unit Shapes;', 'interface', 'type', '  TPlain = class', '  public',
      '    procedure Paint;', '    function Size(const AWidth: Integer): Integer;', '  end;', 'implementation', 'end.']);
    NavEditor.TextPosition := GetPosition(5, 5);
    var ExtractedOk := Shell.Refactoring.ExtractInterface(NavEditor, 'IPlain');
    var Extracted := NavEditor.Text;
    Check('interfaces: extract interface', ExtractedOk and Extracted.Contains('  IPlain = interface') and
      Extracted.Contains('    function Size(const AWidth: Integer): Integer;') and
      Extracted.Contains('TPlain = class(TInterfacedObject, IPlain)'), Extracted.Replace(sLineBreak, ' | '));
    NavEditor.Text := SavedInterfaces;
  end;
end;

procedure TestSymbolHistory;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  var NavEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  { symbols and back / forward: TShape.Fill is a symbol; a jump to it, back, forward }
  if Assigned(NavEditor) then
  begin
    var SavedSymbols := NavEditor.Text;
    { the jumps change tabs: the one in front now comes back after }
    var PageBeforeSymbols := Shell.Tabs.ActivePage;
    NavEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TShape = class' + sLineBreak + '    procedure Fill;' + sLineBreak + '  end;' + sLineBreak +
      'implementation' + sLineBreak + 'procedure TShape.Fill;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.';
    var SymbolPlaces: TArray<TCodePlace>;
    var SymbolNames := Shell.CodeInsight.ProjectSymbols(SymbolPlaces);
    var FillAt := -1;
    for var Index := 0 to High(SymbolNames) do
      if SymbolNames[Index].StartsWith('TShape.Fill  - Shapes.pas') then
        FillAt := Index;
    Shell.Tabs.ActivePage := NavEditor.Parent as TPageTabSheet;
    NavEditor.TextPosition := GetPosition(1, 0);
    Shell.HistoryIndex := Length(Shell.History);
    if FillAt >= 0 then
    begin
      Shell.RecordPlace;
      Shell.GoToPlace(SymbolPlaces[FillAt]);
    end;
    var AtFill := NavEditor.TextPosition.Line;
    Shell.NavigateHistory(-1);
    var Back := NavEditor.TextPosition.Line;
    Shell.NavigateHistory(1);
    var Forward := NavEditor.TextPosition.Line;
    Check('symbols, back and forward', (FillAt >= 0) and (AtFill = 4) and (Back = 0) and (Forward = 4),
      Format('%d %d %d %d', [FillAt, AtFill, Back, Forward]));
    NavEditor.Text := SavedSymbols;
    Shell.Tabs.ActivePage := PageBeforeSymbols;
    Shell.EditorTabChanged(Shell.Tabs, 0);
  end;
end;

procedure TestRenameAndExtract;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { rename: TShape.Draw -> Render in its class, its body, a descendant's bare call, Main.Draw here and in another
    unit; another unit's own global Draw stays }
  var RenameEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  if Assigned(RenameEditor) then
  begin
    var SavedRename := RenameEditor.Text;
    var OtherFile := ExtractFilePath(MainFile) + 'Other.pas';
    TFile.WriteAllText(OtherFile, 'unit Other;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
      'uses Shapes;' + sLineBreak + 'procedure Draw;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
      'procedure Go;' + sLineBreak + 'begin' + sLineBreak + '  Main.Draw;' + sLineBreak + '  Draw;' + sLineBreak + 'end;' + sLineBreak + 'end.',
      TEncoding.UTF8);
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TShape = class' + sLineBreak + '    procedure Draw;' + sLineBreak + '  end;' + sLineBreak +
      '  TCircle = class(TShape)' + sLineBreak + '    procedure Fill;' + sLineBreak + '  end;' + sLineBreak +
      'var' + sLineBreak + '  Main: TCircle;' + sLineBreak + 'implementation' + sLineBreak +
      'procedure TShape.Draw;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
      'procedure TCircle.Fill;' + sLineBreak + 'begin' + sLineBreak + '  Draw;' + sLineBreak + 'end;' + sLineBreak + 'end.';
    var OldName: string;
    var IsHandler: Boolean;
    var Spots := Shell.Refactoring.RenameSpots(RenameEditor, GetPosition(16, 4), OldName, IsHandler);
    var Changed := Shell.ApplyRename(Spots, OldName, 'Render', IsHandler);
    var OtherText := TFile.ReadAllText(OtherFile, TEncoding.UTF8);
    Check('rename', (OldName = 'Draw') and (Changed = 4) and RenameEditor.Text.Contains('    procedure Render;') and
      RenameEditor.Text.Contains('procedure TShape.Render;') and RenameEditor.Text.Contains('  Render;' + sLineBreak + 'end;') and
      OtherText.Contains('Main.Render;') and OtherText.Contains('procedure Draw;') and OtherText.Contains('  Draw;'),
      Format('%s %d / %s', [OldName, Changed, OtherText.Replace(sLineBreak, ' | ')]));
    TFile.Delete(OtherFile);
    { declare: Count := 0 becomes an inline var; Total (an Integer from Total := 5 below) a var line;
      Cache (TList.Create) a private field of TCircle }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TCircle = class' + sLineBreak + '  public' + sLineBreak + '    procedure Fill;' + sLineBreak + '  end;' + sLineBreak +
      'implementation' + sLineBreak + 'procedure TCircle.Fill;' + sLineBreak + 'begin' + sLineBreak + '  Count := 0;' + sLineBreak +
      '  Show(Total);' + sLineBreak + '  Total := 5;' + sLineBreak + '  Cache := TList.Create;' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(4, 10);
    var DeclaredInline := Shell.Refactoring.DeclareVariable(RenameEditor, 'Count', '');
    var TotalType := Shell.GuessType(RenameEditor, 'Total', 11);
    RenameEditor.TextPosition := GetPosition(9, 11);
    var DeclaredLine := Shell.Refactoring.DeclareVariable(RenameEditor, 'Total', TotalType);
    { (one line more above it now) }
    var CacheType := Shell.GuessType(RenameEditor, 'Cache', 14);
    RenameEditor.TextPosition := GetPosition(4, 14);
    var DeclaredField := Shell.Refactoring.DeclareField(RenameEditor, 'Cache', CacheType);
    Check('declare variable, field', DeclaredInline and DeclaredLine and DeclaredField and (TotalType = 'Integer') and
      (CacheType = 'TList') and RenameEditor.Text.Contains('  var Count := 0;') and RenameEditor.Text.Contains('  var Total: Integer;' +
      sLineBreak + '  Show(Total);') and RenameEditor.Text.Contains('  TCircle = class' + sLineBreak + '  private' + sLineBreak +
      '    Cache: TList;'), RenameEditor.Text.Replace(sLineBreak, ' | '));
    { extract method: two lines that use the local Area (one assigns it) - Compute(var Area: Integer), declared
      after the class's private field }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TCircle = class' + sLineBreak + '  private' + sLineBreak + '    FRadius: Integer;' + sLineBreak + '  public' + sLineBreak +
      '    procedure Fill;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'procedure TCircle.Fill;' + sLineBreak +
      'var' + sLineBreak + '  Area: Integer;' + sLineBreak + 'begin' + sLineBreak + '  Area := 0;' + sLineBreak +
      '  Area := Area + FRadius * 3;' + sLineBreak + '  Show(Area);' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.SelectionStartPosition := GetPosition(1, 15);
    RenameEditor.SelectionEndPosition := GetPosition(1, 17);
    var Extracted := Shell.Refactoring.ExtractMethod(RenameEditor, 'Compute');
    var ExtractedText := RenameEditor.Text;
    Check('extract method', Extracted and ExtractedText.Contains('    FRadius: Integer;' + sLineBreak + '    procedure Compute(var Area: Integer);') and
      ExtractedText.Contains('procedure TCircle.Compute(var Area: Integer);' + sLineBreak + 'begin' + sLineBreak +
      '  Area := Area + FRadius * 3;' + sLineBreak + '  Show(Area);' + sLineBreak + 'end;') and
      ExtractedText.Contains('  Area := 0;' + sLineBreak + '  Compute(Area);' + sLineBreak + 'end;'), ExtractedText.Replace(sLineBreak, ' | '));
    { extract resource string: the text at the caret into an interface resourcestring }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + sLineBreak +
      'uses' + sLineBreak + '  SysUtils;' + sLineBreak + sLineBreak + 'procedure Greet;' + sLineBreak + 'begin' + sLineBreak +
      '  Show(''Hello there'');' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(12, 9);
    var Resourced := Shell.Refactoring.ExtractResourceString(RenameEditor, 'StrHelloThere');
    var ResourcedText := RenameEditor.Text;
    Check('extract resource string', Resourced and ResourcedText.Contains('interface' + sLineBreak + sLineBreak + 'resourcestring' +
      sLineBreak + '  StrHelloThere = ''Hello there'';') and ResourcedText.Contains('  Show(StrHelloThere);'),
      ResourcedText.Replace(sLineBreak, ' | '));
    { extract constant: the selected number into an implementation const }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
      'procedure Pause;' + sLineBreak + 'begin' + sLineBreak + '  Wait(1500);' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.SelectionStartPosition := GetPosition(8, 5);
    RenameEditor.SelectionEndPosition := GetPosition(12, 5);
    var Constanted := Shell.Refactoring.ExtractResourceString(RenameEditor, 'PauseTime', 'const');
    var ConstantedText := RenameEditor.Text;
    Check('extract constant', Constanted and ConstantedText.Contains('implementation' + sLineBreak + sLineBreak + 'const' +
      sLineBreak + '  PauseTime = 1500;') and ConstantedText.Contains('  Wait(PauseTime);'),
      ConstantedText.Replace(sLineBreak, ' | '));
    { encapsulate field: FRadius gets "property Radius" in the public section }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TCircle = class' + sLineBreak + '  private' + sLineBreak + '    FRadius: Integer;' + sLineBreak + '  public' +
      sLineBreak + '    procedure Draw;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(6, 5);
    var Encapsulated := Shell.Refactoring.EncapsulateField(RenameEditor);
    var EncapsulatedText := RenameEditor.Text;
    Check('encapsulate field', Encapsulated and EncapsulatedText.Contains('    procedure Draw;' + sLineBreak +
      '    property Radius: Integer read FRadius write FRadius;' + sLineBreak + '  end;'),
      EncapsulatedText.Replace(sLineBreak, ' | '));
    RenameEditor.Text := SavedRename;
  end;
end;

{ the call and type hierarchy, the marks and places of a name, the peeked declaration }
procedure TestHierarchyAndMarks;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  var RenameEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  if Assigned(RenameEditor) then
  begin
    var SavedRename := RenameEditor.Text;
    { call and type hierarchy: a unit in the project folder }
    var HierarchyFile := TPath.Combine(Shell.FFolder, 'HierarchyTest.pas');
    TFile.WriteAllText(HierarchyFile, 'unit HierarchyTest;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TAnimal = class' + sLineBreak + '  end;' + sLineBreak + '  TDog = class(TAnimal)' + sLineBreak + '  end;' + sLineBreak +
      '  TPuppy = class(TDog)' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Bark;' + sLineBreak +
      'begin' + sLineBreak + 'end;' + sLineBreak + 'procedure Walk;' + sLineBreak + 'begin' + sLineBreak + '  Bark;' + sLineBreak +
      'end;' + sLineBreak + 'procedure Park;' + sLineBreak + 'begin' + sLineBreak + '  Walk;' + sLineBreak + 'end;' + sLineBreak + 'end.');
    Shell.CodeInsight.ShowTypeHierarchy('TDog');
    Shell.CodeInsight.HierarchyRoutine := '';
    var TypeLines := '';
    if Shell.CodeInsight.HierarchyTree.RootNodes.Count > 0 then
    begin
      var TypeNode := TTreeNode(Shell.CodeInsight.HierarchyTree.RootNodes.Items[0]);
      while Assigned(TypeNode) do
      begin
        TypeLines := TypeLines + Copy(TypeNode.Text, 1, Pos(' ', TypeNode.Text + ' ') - 1) + '>';
        TypeNode := if TypeNode.Children.Count > 0 then TTreeNode(TypeNode.Children.Items[0]) else nil;
      end;
    end;
    Shell.CodeInsight.ShowCallHierarchy('Bark');
    var CallLines := '';
    if Shell.CodeInsight.HierarchyTree.RootNodes.Count > 0 then
    begin
      var CallNode := TTreeNode(Shell.CodeInsight.HierarchyTree.RootNodes.Items[0]);
      while Assigned(CallNode) do
      begin
        CallLines := CallLines + Copy(CallNode.Text, 1, Pos(' ', CallNode.Text + ' ') - 1) + '<';
        CallNode := if CallNode.Children.Count > 0 then TTreeNode(CallNode.Children.Items[0]) else nil;
      end;
    end;
    Shell.CodeInsight.ShowCallHierarchy('Park', True);
    var CalleeLines := '';
    if Shell.CodeInsight.HierarchyTree.RootNodes.Count > 0 then
    begin
      var CalleeNode := TTreeNode(Shell.CodeInsight.HierarchyTree.RootNodes.Items[0]);
      while Assigned(CalleeNode) do
      begin
        CalleeLines := CalleeLines + Copy(CalleeNode.Text, 1, Pos(' ', CalleeNode.Text + ' ') - 1) + '>';
        CalleeNode := if CalleeNode.Children.Count > 0 then TTreeNode(CalleeNode.Children.Items[0]) else nil;
      end;
    end;
    System.SysUtils.DeleteFile(HierarchyFile);
    Check('type and call hierarchy', (TypeLines = 'TAnimal>TDog>TPuppy>') and (CallLines = 'Bark<Walk<Park<') and
      (CalleeLines = 'Park>Walk>Bark>') and Shell.CodeInsight.HierarchyCallees, TypeLines + ' / ' + CallLines + ' / ' + CalleeLines);
    { the update's file: a setup .exe before a zip and others; none fitting: no download }
    var UpdateRelease := ParseJsonObject('{"tag_name":"v0.2.0","assets":[{"name":"notes.txt","browser_download_url":"u1"},' +
      '{"name":"lumiStudio-0.2.0.zip","browser_download_url":"u2"},{"name":"lumiStudio-0.2.0-setup.exe","browser_download_url":"u3"}]}');
    var NoAssets := ParseJsonObject('{"tag_name":"v0.2.0","assets":[{"name":"notes.txt","browser_download_url":"u1"}]}');
    try
      var PickedName, PickedUrl, NoneName, NoneUrl: string;
      var Picked := PickUpdateAsset(UpdateRelease, PickedName, PickedUrl);
      var NonePicked := PickUpdateAsset(NoAssets, NoneName, NoneUrl);
      Check('update download: the asset', Picked and (PickedName = 'lumiStudio-0.2.0-setup.exe') and (PickedUrl = 'u3') and
        not NonePicked, PickedName + ' ' + PickedUrl);
    finally
      UpdateRelease.Free;
      NoAssets.Free;
    end;
    { a package's frame in the leak report: its source in the platform's source folder }
    var PackageSource := PackageSourceFile(ExtractFilePath(ParamStr(0)) + 'rtl.fpl',
      '..\..\source\rtl\common\System.Classes.pas');
    Check('leak report: a package frame''s source', FileExists(PackageSource) and PackageSource.EndsWith('System.Classes.pas'), PackageSource);
    TestDebuggerVisualizers;
    { Find Symbol's matching: the name's humps, the start before the inside, the case typed first }
    Check('symbol matching', (NameMatchScore('TMF', 'TMainForm') >= 0) and (NameMatchScore('TMaFo', 'TMainForm') >= 0) and
      (NameMatchScore('MF', 'MainForm') >= 0) and (NameMatchScore('b1c', 'TMainForm.Button1Click') >= 0) and
      (NameMatchScore('XY', 'TMainForm') < 0) and (NameMatchScore('Main', 'MainForm') < NameMatchScore('Main', 'TMainForm')) and
      (NameMatchScore('Form', 'TForm') < NameMatchScore('form', 'TForm')), IntToStr(NameMatchScore('TMF', 'TMainForm')));
    { override marks: the ancestor's method (overridden: down) and the descendant's (overrides: up), each at its
      declaration and its implementation }
    var TextBeforeMarks := RenameEditor.Text;
    RenameEditor.Text := 'unit Shapes;' + #10 + 'interface' + #10 + 'type' + #10 + '  TAnimal = class' + #10 +
      '    procedure Speak; virtual;' + #10 + '  end;' + #10 + '  TDog = class(TAnimal)' + #10 + '    procedure Speak; override;' + #10 +
      '  end;' + #10 + 'implementation' + #10 + 'procedure TAnimal.Speak;' + #10 + 'begin' + #10 + 'end;' + #10 +
      'procedure TDog.Speak;' + #10 + 'begin' + #10 + 'end;' + #10 + 'end.';
    var ShapesName := ExtractFilePath(MainFile) + 'Shapes.pas';
    var MarkText := '';
    for var Mark in Shell.CodeInsight.OverrideMarks(RenameEditor, ShapesName) do
      MarkText := MarkText + IntToStr(Mark.Line0) + (if Length(Mark.Overrides) > 0 then '^' else '') +
        (if Length(Mark.Overridden) > 0 then 'v' else '') + ' ';
    Shell.CodeInsight.RefreshOverrideMarks(RenameEditor, ShapesName);
    { a picture: the marks in the gutter }
    var PageBeforeMarks := Shell.Tabs.ActivePage;
    for var TabIndex := 0 to Shell.Tabs.PageCount - 1 do
      if (Shell.Tabs.Pages[TabIndex].ControlCount > 0) and (Shell.Tabs.Pages[TabIndex].Controls[0] = RenameEditor) then
        Shell.Tabs.ActivePage := Shell.Tabs.Pages[TabIndex];
    Pump;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'override.bmp');
    if Assigned(PageBeforeMarks) then
      Shell.Tabs.ActivePage := PageBeforeMarks;
    var GlyphCount := Length(RenameEditor.LineGlyphs);
    var GlyphHint := if GlyphCount > 0 then RenameEditor.LineGlyphs[0].Hint else '';
    RenameEditor.Text := TextBeforeMarks;
    Shell.CodeInsight.RefreshOverrideMarks(RenameEditor, ShapesName);
    { Peek Definition: TDog.Speak's declaration under the caret's line, in a view zone; again: closed }
    RenameEditor.Text := 'unit Shapes;' + #10 + 'interface' + #10 + 'type' + #10 + '  TDog = class' + #10 +
      '    procedure Speak;' + #10 + '  end;' + #10 + 'implementation' + #10 + 'procedure TDog.Speak;' + #10 + 'begin' + #10 +
      '  Speak;' + #10 + 'end;' + #10 + 'end.';
    var PageBeforePeek := Shell.Tabs.ActivePage;
    var PeekTab := -1;
    for var TabIndex := 0 to Shell.Tabs.PageCount - 1 do
      if (Shell.Tabs.Pages[TabIndex].ControlCount > 0) and (Shell.Tabs.Pages[TabIndex].Controls[0] = RenameEditor) then
        PeekTab := TabIndex;
    if PeekTab >= 0 then
      Shell.Tabs.ActivePage := Shell.Tabs.Pages[PeekTab];
    RenameEditor.TextPosition := GetPosition(3, 9);
    Shell.PeekDefinition;
    { a picture: the peeked declaration, the name's places }
    Shell.RefreshNameSpots(RenameEditor, True);
    Pump;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'peek.bmp');
    var PeekedLines := string.Join('|', Shell.PeekLines);
    var PeekedHost := Shell.PeekHost = RenameEditor;
    Shell.PeekDefinition;
    var PeekClosed := Shell.PeekHost = nil;
    if Assigned(PageBeforePeek) then
      Shell.Tabs.ActivePage := PageBeforePeek;
    RenameEditor.Text := TextBeforeMarks;
    Shell.CodeInsight.RefreshOverrideMarks(RenameEditor, ShapesName);
    { the places of the name at the caret: Speak three times (not in a string or a comment) }
    RenameEditor.Text := 'unit Shapes;' + #10 + 'interface' + #10 + 'procedure Speak;' + #10 + 'implementation' + #10 +
      'procedure Speak;' + #10 + 'begin' + #10 + '  Speak; // Speak' + #10 + '  Log(''Speak'');' + #10 + 'end;' + #10 + 'end.';
    RenameEditor.TextPosition := GetPosition(12, 2);
    Shell.RefreshNameSpots(RenameEditor, True);
    var NameSpotCount := Length(RenameEditor.NameSpots);
    var NameMarkCount := Length(RenameEditor.OverviewMarks);
    RenameEditor.TextPosition := GetPosition(1, 0);
    Shell.RefreshNameSpots(RenameEditor, True);
    Check('same name places', (NameSpotCount = 3) and (NameMarkCount >= 3) and (Length(RenameEditor.NameSpots) = 0),
      Format('%d %d', [NameSpotCount, NameMarkCount]));
    RenameEditor.Text := TextBeforeMarks;
    Check('peek definition', PeekedHost and PeekClosed and (PeekedLines = '    procedure Speak;'), PeekedLines);
    Check('override marks', (MarkText = '4v 10v 7^ 13^ ') and (GlyphCount = 4) and GlyphHint.Contains('TDog.Speak') and
      (Length(RenameEditor.LineGlyphs) = 0), MarkText + ' ' + IntToStr(GlyphCount) + ' ' + GlyphHint);
    RenameEditor.Text := SavedRename;
  end;
end;

{ refactorings of a statement or a unit }
procedure TestSmallRefactorings;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  var RenameEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  if Assigned(RenameEditor) then
  begin
    var SavedRename := RenameEditor.Text;
    { remove with: the members of the subject's type get "Box." before them }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TBox = class' + sLineBreak + '    Width: Integer;' + sLineBreak + '    procedure Draw;' + sLineBreak + '  end;' +
      sLineBreak + 'implementation' + sLineBreak + 'procedure Show(Box: TBox; Width: Integer);' + sLineBreak + 'begin' +
      sLineBreak + '  with Box do' + sLineBreak + '  begin' + sLineBreak + '    Width := 3;' + sLineBreak +
      '    Draw; Log(''Draw'');' + sLineBreak + '  end;' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(3, 10);
    var Unwithed := Shell.Refactoring.RemoveWith(RenameEditor);
    Check('remove with', Unwithed and not RenameEditor.Text.Contains('with Box') and RenameEditor.Text.Contains(
      '  begin' + sLineBreak + '    Box.Width := 3;' + sLineBreak + '    Box.Draw; Log(''Draw'');' + sLineBreak + '  end;'),
      RenameEditor.Text.Replace(sLineBreak, ' | '));
    { complete case: the values of the enumeration the case does not have, before its else }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TShape = (shCircle, shSquare, shTriangle);' + sLineBreak + 'implementation' + sLineBreak +
      'procedure Draw(AShape: TShape);' + sLineBreak + 'begin' + sLineBreak + '  case AShape of' + sLineBreak +
      '    shCircle: Circle;' + sLineBreak + '  else' + sLineBreak + '    Nothing;' + sLineBreak + '  end;' + sLineBreak +
      'end;' + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(3, 7);
    var Cased := Shell.Refactoring.CompleteCase(RenameEditor);
    Check('complete case', Cased and RenameEditor.Text.Contains('    shCircle: Circle;' + sLineBreak + '    shSquare: ;' +
      sLineBreak + '    shTriangle: ;' + sLineBreak + '  else'), RenameEditor.Text.Replace(sLineBreak, ' | '));
    { clean uses: Math has nothing the unit uses (SysUtils has IntToStr) }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak +
      '  SysUtils, Math;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Show(const AText: string);' +
      sLineBreak + 'begin' + sLineBreak + '  Writeln(IntToStr(Length(AText)));' + sLineBreak + 'end;' + sLineBreak + 'end.';
    var Unused := Shell.CodeInsight.UnusedUnits(RenameEditor);
    var Cleaned := Shell.RemoveUsesUnits(RenameEditor, Unused);
    Check('clean uses', Cleaned and (Length(Unused) = 1) and SameText(Unused[0], 'Math') and
      RenameEditor.Text.Contains('uses' + sLineBreak + '  SysUtils;' + sLineBreak + 'implementation'),
      string.Join(',', Unused) + ' / ' + RenameEditor.Text.Replace(sLineBreak, ' | '));
    { used by a type alone, by a name in an interpolated string, or by an operator: none
      can go }
    RenameEditor.Text := string.Join(sLineBreak, ['unit Shapes;', 'interface', 'uses',
      '  System.Classes, System.Math, System.Types, System.Generics.Collections;', 'type', '  TNames = class',
      '    List: TStringList;', '    Spots: TList<TPoint>;', '  end;', 'implementation',
      'function Largest(A: Integer): string;', 'begin', '  Result := $''most {Max(A, 2)}'';', 'end;', 'end.']);
    var UnusedOfTypes := string.Join(',', Shell.CodeInsight.UnusedUnits(RenameEditor));
    RenameEditor.Text := RenameEditor.Text.Replace('{Max(A, 2)}', '{A}');
    var UnusedWithoutMax := string.Join(',', Shell.CodeInsight.UnusedUnits(RenameEditor));
    RenameEditor.Text := RenameEditor.Text.Replace('{A}', '{2.0 ** A}');
    var UnusedWithPower := string.Join(',', Shell.CodeInsight.UnusedUnits(RenameEditor));
    Check('clean uses: types, interpolated strings, operators', (UnusedOfTypes = '') and (UnusedWithoutMax = 'System.Math') and
      (UnusedWithPower = ''), Format('[%s] [%s] [%s]', [UnusedOfTypes, UnusedWithoutMax, UnusedWithPower]));
    { units out of a uses clause: the directives and the other comments stay, a conditional one's comma moves }
    var Clause := 'uses'#10'  {$IFDEF X} A, {$ENDIF} B, // b'#10'  C {FormC}, D in ''D.pas'';'#10;
    var Cut := Shell.WithoutUsesUnits(Clause, ['C']) + '|' + Shell.WithoutUsesUnits(Clause, ['D', 'C']) + '|' +
      Shell.WithoutUsesUnits('uses A, {$IFDEF X} B, {$ENDIF} C;', ['C']) + '|' + Shell.WithoutUsesUnits('uses A;'#10, ['a']) + '|' +
      Shell.WithoutUsesUnits('uses {$IFDEF X} A, {$ENDIF} B;', ['B']);
    Check('units out of a uses clause', Cut = Clause.Replace('C {FormC}, ', '') + '|' +
      'uses'#10'  {$IFDEF X} A, {$ENDIF} B // b'#10'  ;'#10 + '|uses A {$IFDEF X} , B {$ENDIF} ;||', Cut.Replace(#10, ' / '));
    { the refactoring preview's lines: what goes (-) and what comes (+) }
    var Previewed := string.Join('|', Shell.ChangedLines('a' + sLineBreak + 'b' + sLineBreak + 'c', 'a' + sLineBreak + 'B' +
      sLineBreak + 'x' + sLineBreak + 'c'));
    Check('refactoring preview lines', Previewed = '    2 - b|    2 + B|    3 + x', Previewed);
    { the style editors: the sheet's class names (not values, not comments), declarations a line each and back }
    var SheetClasses := string.Join(',', StyleSheetClasses('/* .old */ .primary { color: red; width: 1.5em }' +
      sLineBreak + 'Button.primary:hover, .danger-text { }'));
    var StyleLines := StyleToLines('color: red; border-radius: 0;');
    Check('style editors', (SheetClasses = 'primary,danger-text') and
      (StyleLines = 'color: red' + sLineBreak + 'border-radius: 0') and (LinesToStyle(StyleLines) = 'color: red; border-radius: 0'),
      SheetClasses + ' / ' + StyleLines.Replace(sLineBreak, '|'));
    { const parameters: the managed value parameters of the routine at the caret, in both headers }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TLog = class' + sLineBreak + '    procedure Add(AText: string; ACount: Integer; var AOut: string; AItems: TArray<Integer>);' +
      sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak +
      'procedure TLog.Add(AText: string; ACount: Integer; var AOut: string; AItems: TArray<Integer>);' + sLineBreak +
      'begin' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(1, 9);
    var Constified := Shell.Refactoring.ConstParameters(RenameEditor);
    var Wanted := '(const AText: string; ACount: Integer; var AOut: string; const AItems: TArray<Integer>);';
    Check('const parameters', Constified and RenameEditor.Text.Contains('    procedure Add' + Wanted) and
      RenameEditor.Text.Contains('procedure TLog.Add' + Wanted), RenameEditor.Text.Replace(sLineBreak, ' | '));
    { convert to Format: the selected concatenation }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
      'procedure Greet(const Name: string; Count: Integer);' + sLineBreak + 'begin' + sLineBreak +
      '  Show(''Hello '' + Name + '', 100% '' + IntToStr(Count));' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.SelectionStartPosition := GetPosition(8, 5);
    RenameEditor.SelectionEndPosition := GetPosition(53, 5);
    var Formatted := Shell.Refactoring.ConvertToFormat(RenameEditor);
    Check('convert to Format', Formatted and RenameEditor.Text.Contains(
      '  Show(Format(''Hello %s, 100%% %s'', [Name, IntToStr(Count)]));'), RenameEditor.Text.Replace(sLineBreak, ' | '));
    { rename unit: the file, its unit line, another unit's uses and qualifier }
    var RenameFolder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'rename-unit-test');
    ForceDirectories(RenameFolder);
    TFile.WriteAllText(TPath.Combine(RenameFolder, 'Alpha.pas'), 'unit Alpha;' + sLineBreak + 'interface' + sLineBreak +
      'procedure Go;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Go; begin end;' + sLineBreak + 'end.');
    TFile.WriteAllText(TPath.Combine(RenameFolder, 'Beta.pas'), 'unit Beta;' + sLineBreak + 'interface' + sLineBreak +
      'uses' + sLineBreak + '  SysUtils, Alpha;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Run;' +
      sLineBreak + 'begin' + sLineBreak + '  Alpha.Go; // Alpha stays in a comment' + sLineBreak + 'end;' + sLineBreak + 'end.');
    var RenamedTo := Shell.Refactoring.RenameUnit(TPath.Combine(RenameFolder, 'Alpha.pas'), 'Gamma');
    var GammaText := if FileExists(RenamedTo) then TFile.ReadAllText(RenamedTo) else '';
    var BetaText := TFile.ReadAllText(TPath.Combine(RenameFolder, 'Beta.pas'));
    Check('rename unit', SameText(ExtractFileName(RenamedTo), 'Gamma.pas') and GammaText.StartsWith('unit Gamma;') and
      not FileExists(TPath.Combine(RenameFolder, 'Alpha.pas')) and BetaText.Contains('  SysUtils, Gamma;') and
      BetaText.Contains('  Gamma.Go; // Alpha stays in a comment'), BetaText.Replace(sLineBreak, ' | '));
    { its file after an "in"; a longer name, a comment and the line breaks as they were }
    var ProgramText := RenameUnitInText('program P;'#10'uses Alpha in ''sub\Alpha.pas'', Alpha.More; { Alpha }'#10'begin'#10 +
      '  Alpha.More.Go; Alpha.Go;'#10'end.', 'Alpha', 'Gamma');
    Check('rename unit: in a program', ProgramText = 'program P;'#10'uses Gamma in ''sub\Gamma.pas'', Alpha.More; { Alpha }'#10'begin'#10 +
      '  Alpha.More.Go; Gamma.Go;'#10'end.', ProgramText.Replace(#10, ' | '));
    TDirectory.Delete(RenameFolder, True);
    RenameEditor.Text := SavedRename;
  end;
end;

{ refactorings of a variable, a member, a class, a routine }
procedure TestMemberRefactorings;
begin
  var Project := ExcludeTrailingPathDelimiter(Shell.FFolder);
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  var RenameEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
  if Assigned(RenameEditor) then
  begin
    var SavedRename := RenameEditor.Text;
    { introduce, then inline a variable: the expression out and back }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
      'procedure Draw(Width: Integer);' + sLineBreak + 'begin' + sLineBreak + '  Show(Width * 2 + 1);' + sLineBreak +
      '  Log(Width);' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.SelectionStartPosition := GetPosition(8, 5);
    RenameEditor.SelectionEndPosition := GetPosition(17, 5);
    var Introduced := Shell.Refactoring.IntroduceVariable(RenameEditor, 'Twice');
    var IntroducedText := RenameEditor.Text;
    RenameEditor.TextPosition := GetPosition(7, 5);
    var Inlined := Shell.Refactoring.InlineVariable(RenameEditor);
    var InlinedText := RenameEditor.Text;
    Check('introduce and inline variable', Introduced and IntroducedText.Contains('  var Twice := Width * 2;' + sLineBreak +
      '  Show(Twice + 1);') and Inlined and InlinedText.Contains('begin' + sLineBreak + '  Show((Width * 2) + 1);'),
      IntroducedText.Replace(sLineBreak, ' | ') + ' // ' + InlinedText.Replace(sLineBreak, ' | '));
    { a value of an interpolated string is a use like any other: renamed, inlined, and what it calls is not deleted }
    RenameEditor.Text := string.Join(sLineBreak, ['unit Shapes;', 'interface', 'implementation', 'function Size: Integer;',
      'begin', '  Result := 1;', 'end;', 'procedure Draw(Width: Integer);', 'begin',
      '  var Twice := Width * 2;', '  Show($''{Twice:0} of {Size}, Twice'');', 'end;', 'end.']);
    var NamedText := RenameEditor.Text;
    RenameEditor.TextPosition := GetPosition(11, 3);
    var KeptCalled := not Shell.Refactoring.SafeDelete(RenameEditor) and (RenameEditor.Text = NamedText);
    var TwiceName: string;
    var TwiceIsHandler: Boolean;
    var TwiceSpots := Shell.Refactoring.RenameSpots(RenameEditor, GetPosition(8, 9), TwiceName, TwiceIsHandler);
    Shell.ApplyRename(TwiceSpots, TwiceName, 'Doubled', TwiceIsHandler);
    var RenamedValue := RenameEditor.Lines[10];
    RenameEditor.Text := NamedText;
    RenameEditor.TextPosition := GetPosition(8, 9);
    Shell.Refactoring.InlineVariable(RenameEditor);
    Check('interpolated strings: rename, inline, safe delete', KeptCalled and
      (RenamedValue = '  Show($''{Doubled:0} of {Size}, Twice'');') and
      RenameEditor.Text.Contains('  Show($''{Width * 2:0} of {Size}, Twice'');') and not RenameEditor.Text.Contains('var Twice'),
      Format('%s [%s] %s', [BoolToStr(KeptCalled, True), RenamedValue, RenameEditor.Text.Replace(sLineBreak, ' | ')]));
    { introduce field: Radius * 2 into FDiameter (Integer), declared in TCircle's private part }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TCircle = class' + sLineBreak + '  private' + sLineBreak + '    Radius: Integer;' + sLineBreak + '  public' + sLineBreak +
      '    procedure Fill;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'procedure TCircle.Fill;' + sLineBreak +
      'begin' + sLineBreak + '  Show(Radius * 2);' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.SelectionStartPosition := GetPosition(8, 12);
    RenameEditor.SelectionEndPosition := GetPosition(18, 12);
    var FieldIntroduced := Shell.Refactoring.IntroduceField(RenameEditor, 'FDiameter');
    var FieldText := RenameEditor.Text;
    Check('introduce field', FieldIntroduced and FieldText.Contains('  private' + sLineBreak + '    FDiameter: Integer;') and
      FieldText.Contains('  FDiameter := Radius * 2;' + sLineBreak + '  Show(FDiameter);'), FieldText.Replace(sLineBreak, ' | '));
    { extract interface, then pull a method up into the ancestor and push it down again }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TShape = class' + sLineBreak + '  public' + sLineBreak + '    procedure Draw;' + sLineBreak + '  end;' + sLineBreak +
      '  TCircle = class(TShape)' + sLineBreak + '  private' + sLineBreak + '    procedure Helper;' + sLineBreak + '  public' + sLineBreak +
      '    procedure Fill;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'procedure TShape.Draw;' + sLineBreak +
      'begin' + sLineBreak + 'end;' + sLineBreak + 'procedure TCircle.Helper;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
      'procedure TCircle.Fill;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(5, 11);
    var PulledUp := Shell.Refactoring.MoveMember(RenameEditor, True);
    var PulledText := RenameEditor.Text;
    { Fill now TShape's (line 7, after Draw) }
    RenameEditor.TextPosition := GetPosition(5, 6);
    var PushedDown := Shell.Refactoring.MoveMember(RenameEditor, False);
    var PushedText := RenameEditor.Text;
    Check('pull up and push down', PulledUp and PulledText.Contains('    procedure Draw;' + sLineBreak + '    procedure Fill;' + sLineBreak +
      '  end;') and PulledText.Contains('procedure TShape.Fill;') and PushedDown and PushedText.Contains('  public' + sLineBreak +
      '    procedure Fill;' + sLineBreak + '  end;' + sLineBreak + 'implementation') and PushedText.Contains('procedure TCircle.Fill;'),
      PulledText.Replace(sLineBreak, ' | ') + ' // ' + PushedText.Replace(sLineBreak, ' | '));
    { extract superclass from TCircle: TRound between it and TShape, Fill up into it }
    var BeforeSuper := RenameEditor.Text;
    RenameEditor.TextPosition := GetPosition(5, 8);
    var SuperMade := Shell.Refactoring.ExtractSuperclass(RenameEditor, 'TRound');
    var SuperText := RenameEditor.Text;
    Check('extract superclass', SuperMade and SuperText.Contains('  TRound = class(TShape)' + sLineBreak + '  public' + sLineBreak +
      '    procedure Fill;' + sLineBreak + '  end;') and SuperText.Contains('  TCircle = class(TRound)') and
      SuperText.Contains('procedure TRound.Fill;'), SuperText.Replace(sLineBreak, ' | '));
    RenameEditor.Text := BeforeSuper;
    RenameEditor.TextPosition := GetPosition(5, 4);
    var InterfaceMade := Shell.Refactoring.ExtractInterface(RenameEditor, 'IShape');
    var InterfaceText := RenameEditor.Text;
    Check('extract interface', InterfaceMade and InterfaceText.Contains('  IShape = interface') and
      InterfaceText.Contains('    procedure Draw;' + sLineBreak + '  end;' + sLineBreak + sLineBreak + '  TShape = class(TInterfacedObject, IShape)'),
      InterfaceText.Replace(sLineBreak, ' | '));
    { change parameters: (A: Integer; B: string) to (B: string; A: Integer; C: Boolean = False) - the call follows by name }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'procedure Draw(A: Integer; B: string);' + sLineBreak +
      'implementation' + sLineBreak + 'procedure Draw(A: Integer; B: string);' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
      'procedure Use;' + sLineBreak + 'begin' + sLineBreak + '  Draw(1, ''x'');' + sLineBreak + 'end;' + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(12, 2);
    var ParamsChanged := Shell.Refactoring.ChangeParams(RenameEditor, 'B: string; A: Integer; C: Boolean = False');
    var ParamsText := RenameEditor.Text;
    Check('change parameters', ParamsChanged and
      ParamsText.Contains('interface' + sLineBreak + 'procedure Draw(B: string; A: Integer; C: Boolean = False);') and
      ParamsText.Contains('implementation' + sLineBreak + 'procedure Draw(B: string; A: Integer; C: Boolean = False);') and
      ParamsText.Contains('  Draw(''x'', 1);'), ParamsText.Replace(sLineBreak, ' | '));
    { move: Helper from Shapes into a Tools unit - declared and kept there, Shapes uses Tools (it still calls it) }
    var ToolsFile := TPath.Combine(Project, 'Tools.pas');
    TFile.WriteAllText(ToolsFile, 'unit Tools;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.',
      TEncoding.UTF8);
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'procedure Helper;' + sLineBreak +
      'procedure Use;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Helper;' + sLineBreak + 'begin' + sLineBreak +
      'end;' + sLineBreak + sLineBreak + 'procedure Use;' + sLineBreak + 'begin' + sLineBreak + '  Helper;' + sLineBreak + 'end;' +
      sLineBreak + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(12, 2);
    var MovedRoutine := Shell.Refactoring.MoveRoutine(RenameEditor, ToolsFile);
    var MovedSource := RenameEditor.Text;
    var MovedTarget := TFile.ReadAllText(ToolsFile, TEncoding.UTF8);
    TFile.Delete(ToolsFile);
    Check('move a routine', MovedRoutine and not MovedSource.Contains('procedure Helper;') and MovedSource.Contains('Tools') and
      MovedSource.Contains('  Helper;') and MovedTarget.Contains('interface' + sLineBreak + 'procedure Helper;' + sLineBreak + sLineBreak +
      'implementation') and MovedTarget.Contains('procedure Helper;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + sLineBreak + 'end.'),
      MovedSource.Replace(sLineBreak, ' | ') + ' // ' + MovedTarget.Replace(sLineBreak, ' | '));
    { safe delete: Used is called by Unused - it stays; Unused goes with its declaration }
    RenameEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'procedure Used;' + sLineBreak +
      'procedure Unused;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Used;' + sLineBreak + 'begin' + sLineBreak +
      'end;' + sLineBreak + sLineBreak + 'procedure Unused;' + sLineBreak + 'begin' + sLineBreak + '  Used;' + sLineBreak + 'end;' +
      sLineBreak + sLineBreak + 'end.';
    RenameEditor.TextPosition := GetPosition(12, 2);
    var KeptUsed := not Shell.Refactoring.SafeDelete(RenameEditor);
    RenameEditor.TextPosition := GetPosition(12, 3);
    var DeletedUnused := Shell.Refactoring.SafeDelete(RenameEditor);
    var SafeText := RenameEditor.Text;
    Check('safe delete', KeptUsed and DeletedUnused and not SafeText.Contains('Unused') and SafeText.Contains('procedure Used;' +
      sLineBreak + 'begin' + sLineBreak + 'end;'), SafeText.Replace(sLineBreak, ' | '));
    RenameEditor.Text := SavedRename;
  end;
end;

procedure TestInspections;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { Error Insight: a diagnostic in the open unit is a wavy underline there (and counted) }
  var Synthetic := Default(TDiagnostic);
  Synthetic.FileName := MainFile;
  Synthetic.Line := 1;
  Synthetic.Column := 1;
  Synthetic.Severity := 'error';
  Synthetic.Message := 'test';
  Shell.Diagnostics.MarkDiagnostics([Synthetic]);
  var Underlined := Assigned(Shell.EditorForFile(MainFile)) and (Shell.EditorForFile(MainFile).DiagnosticCount = 1) and
    (Shell.Diagnostics.InsightErrors = 1);
  { a hint (lumi's unused local variable, LUMI0011): marked too (grey), not counted as an error }
  Synthetic.Severity := 'hint';
  Shell.Diagnostics.MarkDiagnostics([Synthetic]);
  var HintMarked := (Shell.EditorForFile(MainFile).DiagnosticCount = 1) and (Shell.Diagnostics.InsightErrors = 0) and
    Shell.EditorForFile(MainFile).DiagnosticItem(0).Fade;
  { faded only while the option is on: off, the grey underline again }
  Shell.Options.FadeUnused := False;
  Shell.Diagnostics.MarkDiagnostics([Synthetic]);
  HintMarked := HintMarked and (Shell.EditorForFile(MainFile).DiagnosticCount = 1) and
    not Shell.EditorForFile(MainFile).DiagnosticItem(0).Fade;
  Shell.Options.FadeUnused := True;
  Shell.Diagnostics.MarkDiagnostics([]);
  { inspections: each kind once in a unit that has them, none in a good one }
  var InspectedKinds := '';
  for var Inspection in CodeInspections('unit A;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'uses SysUtils;' + sLineBreak + 'type' + sLineBreak + '  TA = class' + sLineBreak + '    function F: Integer;' + sLineBreak +
    '    destructor Destroy; override;' + sLineBreak + '  end;' + sLineBreak +
    'function TA.F: Integer;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'destructor TA.Destroy;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'procedure P(B: Boolean; O: TObject; X: Integer);' + sLineBreak + 'begin' + sLineBreak +
    '  if B = True then ;' + sLineBreak + '  X := X;' + sLineBreak + '  with O do Free;' + sLineBreak + '  O.Destroy;' + sLineBreak +
    '  try except end;' + sLineBreak + '  try finally Exit; end;' + sLineBreak +
    '  WriteLn(Format(''%d %s'', [X]));' + sLineBreak + '  raise EAbort(O);' + sLineBreak + 'end;' + sLineBreak + 'end.') do
    InspectedKinds := InspectedKinds + Inspection.Kind + ' ';
  { inspections in the Error List, one kind turned off }
  var InspectQuickFile := TPath.Combine(Shell.FFolder, 'InspectRows.pas');
  TFile.WriteAllText(InspectQuickFile, 'unit InspectRows;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'procedure P(A: Boolean);' +
    #10 + 'begin' + #10 + '  if A = True then' + #10 + '    A := A;' + #10 + 'end;' + #10 + 'end.' + #10, TEncoding.UTF8);
  var InspectQuickEditor := TCodeEditor.Create(nil);
  try
    InspectQuickEditor.Text := TFile.ReadAllText(InspectQuickFile);
    var DisabledBefore := Shell.Options.DisabledInspections;
    Shell.Diagnostics.QuickCheck(InspectQuickEditor, InspectQuickFile);
    var RowsBoth := 0;
    for var Row in Shell.MessageArea.ErrorRows do
      if SameText(Row.FileName, InspectQuickFile) then
        Inc(RowsBoth);
    Shell.Options.DisabledInspections := ',self,';
    Shell.Diagnostics.QuickCheck(InspectQuickEditor, InspectQuickFile);
    var RowsOne := 0;
    for var Row in Shell.MessageArea.ErrorRows do
      if SameText(Row.FileName, InspectQuickFile) then
        Inc(RowsOne);
    Shell.Options.DisabledInspections := DisabledBefore;
    InspectQuickEditor.Text := '';
    Shell.Diagnostics.QuickCheck(InspectQuickEditor, InspectQuickFile);
    Check('inspections in the error list', (RowsBoth = 2) and (RowsOne = 1) and (Shell.MessageArea.Errors.Items.Count = Length(Shell.MessageArea.ErrorRows)),
      Format('%d %d', [RowsBoth, RowsOne]));
  finally
    InspectQuickEditor.Free;
    System.SysUtils.DeleteFile(InspectQuickFile);
  end;
  var InspectedGood := Length(CodeInspections('unit A;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'function F(B: Boolean; const S: string): Integer;' + sLineBreak + 'begin' + sLineBreak + '  Result := 0;' + sLineBreak +
    '  if B then Result := Length(Format(''%d%% %s'', [1, S]));' + sLineBreak + '  try Result := 1; finally Result := 2; end;' + sLineBreak +
    'end;' + sLineBreak + 'end.'));
  { quick fixes of the inspections (the editor's marker fixes, from the last line up): the Boolean itself, Free,
    .Create, the self-assignment gone }
  var FixFile := ExtractFilePath(MainFile) + 'QuickFixes.pas';
  TFile.WriteAllText(FixFile, string.Join(sLineBreak, ['unit QuickFixes;', 'interface', 'implementation', 'uses SysUtils;',
    'procedure P(B: Boolean; O: TObject; X: Integer);', 'begin', '  if B = True then', '    X := 1;', '  if B <> True then',
    '    X := 2;', '  X := X;', '  O.Destroy;', '  raise EAbort(O);', 'end;', 'end.']), TEncoding.UTF8);
  var FixKeptPage := Shell.Tabs.ActivePage;
  var FixEditor := Shell.OpenFile(FixFile);
  Shell.Diagnostics.QuickCheck(FixEditor, FixFile);
  var FixTitles := '';
  for var FixLine := FixEditor.Lines.Count - 1 downto 0 do
  begin
    var LineFixes := FixEditor.LineMarkerFixes(FixLine);
    if Length(LineFixes) > 0 then
    begin
      FixTitles := FixTitles + LineFixes[0].Title + '; ';
      Shell.Diagnostics.ApplyEditorFix(FixEditor, LineFixes[0]);
    end;
  end;
  var InspectionFixed := FixEditor.Text.Replace(sLineBreak, ' | ');
  FixEditor.Modified := False;
  ExecuteCommand('file.close');
  if Assigned(FixKeptPage) then
    Shell.Tabs.ActivePage := FixKeptPage;
  SysUtils.DeleteFile(FixFile);
  { a closed file's marks leave the Error List }
  var ClosedRows := 0;
  for var Row in Shell.MessageArea.ErrorRows do
    if SameText(Row.FileName, FixFile) then
      Inc(ClosedRows);
  Check('inspections: a closed file leaves the error list', ClosedRows = 0, ClosedRows.ToString);
  { the compiler's errors' quick fixes: ; then do put after the code before, a mistyped name to the near one, a
    method without its body completed }
  var CompilerFixFile := ExtractFilePath(MainFile) + 'CompilerFixes.pas';
  TFile.WriteAllText(CompilerFixFile, string.Join(sLineBreak, ['unit CompilerFixes;', 'interface', 'type',
    '  TThing = class', '    procedure Run;', '    procedure Missing;', '  end;', 'implementation',
    'procedure TThing.Run;', 'var', '  Counter: Integer;', 'begin', '  Counter := 3', '  Countr := 4;',
    '  if Counter > 0', '    Counter := 2;', '  while Counter > 0 Counter := 1;', 'end;', 'end.']), TEncoding.UTF8);
  var CompilerFixPage := Shell.Tabs.ActivePage;
  var CompilerFixEditor := Shell.OpenFile(CompilerFixFile);
  var CompilerFixTitles := '';
  { from the last line up: each fix's lines stay where they were }
  for var FixProbe in [TArray<string>.Create('17', '21', '(2003) Syntax error, "DO" expected but "identifier COUNTER" found'),
    TArray<string>.Create('16', '5', '(2003) Syntax error, "THEN" expected but "identifier COUNTER" found'),
    TArray<string>.Create('14', '3', '(5000) Identifier not found "Countr"'),
    TArray<string>.Create('14', '3', '(2003) Syntax error, ";" expected but "identifier COUNTR" found'),
    TArray<string>.Create('6', '15', '(5005) Forward declaration not solved "Missing;"')] do
  begin
    var Diagnostic := Default(TDiagnostic);
    Diagnostic.Line := StrToInt(FixProbe[0]);
    Diagnostic.Column := StrToInt(FixProbe[1]);
    Diagnostic.Severity := 'error';
    Diagnostic.Code := 'FPC';
    Diagnostic.Message := FixProbe[2];
    var ProbeFixes := Shell.Diagnostics.DiagnosticFixes(CompilerFixEditor, Diagnostic, Diagnostic.Line - 1, Diagnostic.Column - 1, False);
    if Length(ProbeFixes) > 0 then
    begin
      CompilerFixTitles := CompilerFixTitles + ProbeFixes[0].Title + '; ';
      Shell.Diagnostics.ApplyEditorFix(CompilerFixEditor, ProbeFixes[0]);
    end;
  end;
  var CompilerFixed := CompilerFixEditor.Text.Replace(sLineBreak, ' | ');
  CompilerFixEditor.Modified := False;
  ExecuteCommand('file.close');
  if Assigned(CompilerFixPage) then
    Shell.Tabs.ActivePage := CompilerFixPage;
  SysUtils.DeleteFile(CompilerFixFile);
  { Expand Selection: from a caret in an argument - it, the arguments, the brackets, the line, the block, the
    routine, the whole text; from a name in a dotted one - the dotted name first; Shrink Selection back }
  var ExpandText := 'unit E;' + #10 + 'implementation' + #10 + 'procedure P;' + #10 + 'begin' + #10 +
    '  Foo.Bar(Alpha, B);' + #10 + 'end;' + #10 + 'end.';
  var ExpandSteps := '';
  var StepStart := ExpandText.IndexOf('Alpha') + 2;
  var StepStop := StepStart;
  var NextStart, NextStop: Integer;
  while ExpandedRange(ExpandText, StepStart, StepStop, NextStart, NextStop) do
  begin
    ExpandSteps := ExpandSteps + '[' + Copy(ExpandText, NextStart + 1, NextStop - NextStart).Replace(#10, '/') + ']';
    StepStart := NextStart;
    StepStop := NextStop;
  end;
  var DottedStart: Integer := ExpandText.IndexOf('Bar') + 1;
  var DottedStop: Integer;
  var DottedOk := ExpandedRange(ExpandText, DottedStart, DottedStart, DottedStart, DottedStop) and
    ExpandedRange(ExpandText, DottedStart, DottedStop, DottedStart, DottedStop) and
    (Copy(ExpandText, DottedStart + 1, DottedStop - DottedStart) = 'Foo.Bar');
  var ExpandFile := ExtractFilePath(MainFile) + 'ExpandSelection.pas';
  TFile.WriteAllText(ExpandFile, ExpandText.Replace(#10, sLineBreak), TEncoding.UTF8);
  var ExpandPage := Shell.Tabs.ActivePage;
  var ExpandEditor := Shell.OpenFile(ExpandFile);
  ExpandEditor.TextPosition := GetPosition(12, 4);
  ExecuteCommand('edit.expandSelection');
  ExecuteCommand('edit.expandSelection');
  var SelectionExpanded := ExpandEditor.SelectedText;
  ExecuteCommand('edit.shrinkSelection');
  var Shrunk := ExpandEditor.SelectedText;
  ExpandEditor.Modified := False;
  ExecuteCommand('file.close');
  if Assigned(ExpandPage) then
    Shell.Tabs.ActivePage := ExpandPage;
  SysUtils.DeleteFile(ExpandFile);
  Check('expand and shrink selection', (ExpandSteps = '[Alpha][Alpha, B][(Alpha, B)][Foo.Bar(Alpha, B);]' +
    '[begin/  Foo.Bar(Alpha, B);/end;][procedure P;/begin/  Foo.Bar(Alpha, B);/end;]' +
    '[unit E;/implementation/procedure P;/begin/  Foo.Bar(Alpha, B);/end;/end.]') and DottedOk and
    (SelectionExpanded = 'Alpha, B') and (Shrunk = 'Alpha') and (KeyShortcutText($BB, True, False, True) = 'Shift+Alt+='),
    ExpandSteps + ' / ' + SelectionExpanded + ' / ' + Shrunk);
  Check('compiler error quick fixes', CompilerFixed.Contains('  Counter := 3; |   Counter := 4; |   if Counter > 0 then |') and
    CompilerFixed.Contains('while Counter > 0 do Counter := 1;') and CompilerFixed.Contains('procedure TThing.Missing;') and
    (Length(SimilarNames('Alpha Beta Alphx', 'Alpah')) = 2) and (EditDistance('Countr', 'Counter') = 1),
    CompilerFixTitles + '/ ' + CompilerFixed);
  Check('inspection quick fixes', InspectionFixed.Contains('  if B then |') and InspectionFixed.Contains('  if not B then |') and
    InspectionFixed.Contains('O.Free;') and InspectionFixed.Contains('raise EAbort.Create(O);') and not InspectionFixed.Contains('X := X'),
    FixTitles + '/ ' + InspectionFixed);
  Check('code inspections', (InspectedKinds = 'result inherited boolean empty self with destroy except finallyExit format raiseCast ') and
    (InspectedGood = 0), InspectedKinds + '/ ' + IntToStr(InspectedGood));
  Check('error insight', Underlined and HintMarked and (Shell.EditorForFile(MainFile).DiagnosticCount = 0),
    BoolToStr(Underlined, True) + ' ' + BoolToStr(HintMarked, True) + ' ' + IntToStr(Shell.EditorForFile(MainFile).DiagnosticCount));
end;

procedure TestQuickSyntax;
begin
  { Error Insight without the compiler: the quick syntax check of the text - a begin without its end, a
    string cut by its line's end, an end without a block; none in a good unit (nor in this IDE's own
    sources: a false mark there is a bug) }
  var QuickFound := function(const AText: string): string
    begin
      Result := '';
      for var Found in QuickSyntaxErrors(AText) do
        Result := Result + Format('%d:%d %s;', [Found.Line, Found.Column, Found.Message]);
    end;
  var GoodUnit := 'unit A;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak + '  TA = class(TObject)' + sLineBreak +
    '    procedure P;' + sLineBreak + '  end;' + sLineBreak + '  TB = class;' + sLineBreak + '  TR = record case Integer of 0: (X: Integer); end;' +
    sLineBreak + 'implementation' + sLineBreak + 'procedure TA.P;' + sLineBreak + 'begin' + sLineBreak +
    '  var S := case 1 of 1: ''a'' else ''b'';' + sLineBreak + '  try repeat until True; finally end;' + sLineBreak + 'end;' + sLineBreak + 'end.';
  var QuickGood := QuickFound(GoodUnit);
  var QuickNoEnd := QuickFound(GoodUnit.Replace('  try repeat', '  begin try repeat'));
  var QuickString := QuickFound(GoodUnit.Replace('''a''', '''a'));
  var QuickStray := QuickFound('unit A;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end;' + sLineBreak + 'end.');
  var QuickBracket := QuickFound(GoodUnit.Replace('(X: Integer)', '(X: Integer'));
  { Delphi's forms: a keyword as a name (&End, function Match), a type helper, the branches one build takes,
    a try expression, a unit's begin as its initialization }
  var QuickDelphi := QuickFound('unit B;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak + '  I = interface' + sLineBreak +
    '    function &End: Integer;' + sLineBreak + '    function Match: Integer;' + sLineBreak + '  end;' + sLineBreak +
    '  H = type helper for Integer' + sLineBreak + '    procedure P;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak +
    'procedure H.P;' + sLineBreak + 'begin' + sLineBreak + '{$IFDEF NEVER}' + sLineBreak + '  if True then begin' + sLineBreak + '{$ELSE}' +
    sLineBreak + '  begin' + sLineBreak + '{$ENDIF}' + sLineBreak + '  end;' + sLineBreak + '  if not (try True except False) then;' + sLineBreak +
    '  for var Match in Matches do Use(Match.Value);' + sLineBreak +
    'end;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  var OwnSources := '';
  { the sources from the exe's folder up (bin, or a test run's copy under out): the insight's units, in an installed IDE,
    which has the platform's sources alone, the network's }
  var SourceRoot := ExtractFilePath(ParamStr(0));
  while (Length(SourceRoot) > 3) and not DirectoryExists(SourceRoot + 'source\rtl') do
    SourceRoot := ExtractFilePath(ExcludeTrailingPathDelimiter(SourceRoot));
  var OwnFolder := SourceRoot + 'source\ide\insight';
  if not DirectoryExists(OwnFolder) then
    OwnFolder := SourceRoot + 'source\net';
  var OwnFiles: TArray<string> := if DirectoryExists(OwnFolder) then TDirectory.GetFiles(OwnFolder, '*.pas') else ['missing ' + OwnFolder];
  for var OwnFile in OwnFiles do
    if not FileExists(OwnFile) then
      OwnSources := OwnSources + OwnFile
    else if QuickFound(TFile.ReadAllText(OwnFile)) <> '' then
      OwnSources := OwnSources + ExtractFileName(OwnFile) + ' ' + QuickFound(TFile.ReadAllText(OwnFile));
  Check('quick syntax check', (QuickGood = '') and QuickNoEnd.Contains('"begin" without its end') and
    QuickString.Contains('string not closed') and QuickStray.StartsWith('4:1 "end" without a block') and
    QuickBracket.Contains('"(" not closed') and (QuickDelphi = '') and (OwnSources = ''),
    Format('good [%s] noend [%s] string [%s] stray [%s] bracket [%s] delphi [%s] own [%s]', [QuickGood, QuickNoEnd, QuickString, QuickStray,
      QuickBracket, QuickDelphi, OwnSources]));
end;

procedure TestCodeTemplates;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { code templates: forb typed, Ctrl+J - the loop with the caret after "to " }
  var TemplateEditor := Shell.EditorForFile(MainFile);
  if Assigned(TemplateEditor) then
  begin
    var TextBefore := TemplateEditor.Text;
    TemplateEditor.Text := 'forb' + sLineBreak + TextBefore;
    TemplateEditor.TextPosition := GetPosition(5, 0);
    Shell.CodeTemplateIn(TemplateEditor);
    var Inserted := TemplateEditor.Lines[0];
    var Caret := TemplateEditor.TextPosition;
    Check('code template', (Length(Shell.CodeTemplates) >= 16) and (Inserted = 'for var I := 0 to  do') and
      (Caret.Line = 0) and (Caret.Char = Length('for var I := 0 to ') + 1) and (TemplateEditor.Lines[1] = 'begin'),
      Format('%s / %d,%d', [Inserted, Caret.Line, Caret.Char]));
    { block completion: Enter after begin - its end under it; again - nothing more }
    TemplateEditor.Text := 'procedure P;' + sLineBreak + 'begin' + sLineBreak + '  ' + sLineBreak + sLineBreak + TextBefore;
    TemplateEditor.TextPosition := GetPosition(3, 2);
    var Completed := Shell.CodeInsight.CompleteBlockEnd(TemplateEditor);
    var Again := Shell.CodeInsight.CompleteBlockEnd(TemplateEditor);
    var CaretLineAfter := TemplateEditor.TextPosition.Line;
    var LinesWithEnd := TemplateEditor.Lines.Count;
    TemplateEditor.ExecuteCommand(TKeyCommands.Undo, #0, nil);
    var AfterUndo := TemplateEditor.Lines.Count;
    var UndoneEnd := AfterUndo = LinesWithEnd - 1;
    TemplateEditor.ExecuteCommand(TKeyCommands.Redo, #0, nil);
    Check('block completion', Completed and not Again and UndoneEnd and (TemplateEditor.Lines[3] = 'end;') and
      (CaretLineAfter = 2) and TemplateEditor.MatchingPairs.AutoComplete,
      Format('[%s] [%s] [%s] %d->%d', [TemplateEditor.Lines[1], TemplateEditor.Lines[2], TemplateEditor.Lines[3], LinesWithEnd, AfterUndo]));
    { a closed class, a new line after its head: its published is at the head's indent - no end added (it was);
      a record with a variant part, closed: none either; a begin typed into a routine that has its end: one }
    TemplateEditor.Text := 'unit Calc;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TCalcTests = class(TTestCase)' + sLineBreak + '    ' + sLineBreak + '  published' + sLineBreak +
      '    procedure TestAdd;' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'end.';
    TemplateEditor.TextPosition := GetPosition(5, 4);
    var ClassCompleted := Shell.CodeInsight.CompleteBlockEnd(TemplateEditor);
    TemplateEditor.Text := 'unit Calc;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
      '  TShape = record' + sLineBreak + '    ' + sLineBreak + '    case Integer of' + sLineBreak + '      0: (X: Integer);' +
      sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'end.';
    TemplateEditor.TextPosition := GetPosition(5, 4);
    var RecordCompleted := Shell.CodeInsight.CompleteBlockEnd(TemplateEditor);
    TemplateEditor.Text := 'unit Calc;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
      'procedure P;' + sLineBreak + 'begin' + sLineBreak + '  if True then begin' + sLineBreak + '    ' + sLineBreak +
      '  { an end; in a comment } Writeln(''end;'');' + sLineBreak + 'end;' + sLineBreak + 'end.';
    TemplateEditor.TextPosition := GetPosition(5, 6);
    var InnerCompleted := Shell.CodeInsight.CompleteBlockEnd(TemplateEditor);
    Check('block completion: a closed class or record gets no end, an open begin does', not ClassCompleted and
      not RecordCompleted and InnerCompleted and (Trim(TemplateEditor.Lines[7]) = 'end;'),
      Format('class %s record %s inner %s [%s]', [BoolToStr(ClassCompleted, True), BoolToStr(RecordCompleted, True),
      BoolToStr(InnerCompleted, True), TemplateEditor.Lines[7]]));
    { the blocks of the unit that have no end of their own do not count as open }
    var ClosedOnes: TArray<string> := ['type'#10'  EMine = class(Exception);', 'type'#10'  TBox<T: record> = class'#10'  end;',
      'function F(A: Integer): Integer;'#10'begin'#10'  Result := if A > 1 then case A of 2: 3; else 4; else 5;'#10'end;',
      'function G: Integer;'#10'begin'#10'  Result := try StrToInt(''1'') except 3;'#10'end;',
      'type'#10'  TBits = record'#10'    union'#10'      A: Integer;'#10'      B: Single;'#10'    end;'#10'  end;'];
    var WronglyOpen := '';
    for var ClosedOne in ClosedOnes do
    begin
      TemplateEditor.Text := ('unit Calc;'#10'interface'#10'implementation'#10 + ClosedOne +
        #10'procedure P;'#10'begin'#10'  if True then'#10'  begin'#10'    '#10'    Run;'#10'  end;'#10'end;'#10'end.').Replace(#10, sLineBreak);
      TemplateEditor.TextPosition := GetPosition(5, TemplateEditor.Lines.Count - 5);
      if Shell.CodeInsight.CompleteBlockEnd(TemplateEditor) then
        WronglyOpen := WronglyOpen + ClosedOne.Replace(#10, ' | ') + ' // ';
    end;
    Check('block completion: no end for what has none', WronglyOpen = '', WronglyOpen);
    { a caret on a later line: begin ... end, the caret indented in the middle }
    TemplateEditor.Text := 'begin' + sLineBreak + TextBefore;
    TemplateEditor.TextPosition := GetPosition(6, 0);
    Shell.CodeTemplateIn(TemplateEditor);
    var BlockCaret := TemplateEditor.TextPosition;
    Check('code template: caret inside', (TemplateEditor.Lines[0] = 'begin') and (TemplateEditor.Lines[2] = 'end;') and
      (BlockCaret.Line = 1) and (BlockCaret.Char = 3), Format('%d,%d', [BlockCaret.Line, BlockCaret.Char]));
    { template variables: the routine's name in "log", the caret after it; the unit, the class, the selection, $$,
      an unknown one left }
    TemplateEditor.Text := 'unit Tpl;' + sLineBreak + 'implementation' + sLineBreak + 'procedure TFoo.Bar;' + sLineBreak +
      'begin' + sLineBreak + '  log' + sLineBreak + 'end;' + sLineBreak + 'end.';
    TemplateEditor.TextPosition := GetPosition(6, 4);
    Shell.CodeTemplateIn(TemplateEditor);
    var LogLine := TemplateEditor.Lines[4];
    var LogCaret := TemplateEditor.TextPosition;
    var TemplateExpanded := Shell.ExpandTemplateVariables(TemplateEditor, '$UNIT$/$CLASS$/$SELECTION$/$$/$NOPE$/#$0D', 'S');
    Check('code template variables', (LogLine = '  TLog.Instance.Log(''TFoo.Bar: '');') and (LogCaret.Line = 4) and
      (LogCaret.Char = Length('  TLog.Instance.Log(''TFoo.Bar: ') + 1) and (TemplateExpanded = 'Tpl/TFoo/S/$/$NOPE$/#$0D'),
      Format('%s / %d,%d / %s', [LogLine, LogCaret.Line, LogCaret.Char, TemplateExpanded]));
    TemplateEditor.Text := TextBefore;
  end;
end;

procedure TestIdeInsight;
begin
  { IDE Insight: commands with their keys, the project's files, the components }
  var Insight := Shell.InsightEntries;
  var HasSave := False;
  var HasUnit := False;
  var HasEdit := False;
  var HasSetting := False;
  for var Entry in Insight do
  begin
    HasSave := HasSave or ((Entry.Kind = ikCommand) and (Entry.Value = 'file.save') and Entry.Text.Contains('(Ctrl+S)'));
    HasUnit := HasUnit or ((Entry.Kind = ikFile) and SameText(ExtractFileName(Entry.Value), 'Hello.pas'));
    HasEdit := HasEdit or ((Entry.Kind = ikComponent) and (Entry.Value = 'TEdit'));
    HasSetting := HasSetting or ((Entry.Kind = ikSetting) and Entry.Text.StartsWith(PlainCaption(SRes(@SOptionsSnapLines))));
  end;
  Check('ide insight', HasSave and HasUnit and HasEdit and HasSetting and (FindCommand('ide.insight').Shortcut = 'Ctrl+.') and
    (KeyShortcutText($BE, False, True, False) = 'Ctrl+.') and (KeyShortcutText($26, True, True, False) = 'Shift+Ctrl+Up') and
    (KeyShortcutText($20, True, True, False) = 'Shift+Ctrl+Space') and (KeyShortcutText($09, False, True, False) = 'Ctrl+Tab'),
    Format('%d entries', [Length(Insight)]));
end;

{ code insight alone (LUMI_SELFTEST_ONLY=insight) }
procedure TestInsight;
begin
  HelloEditor;
  TestCompletionList;
  TestMetrics;
  TestCodeLens;
  TestCompletion;
  TestNavigationBar;
  TestClassCompletion;
  TestInterfaces;
  TestSymbolHistory;
  TestInspections;
  TestQuickSyntax;
  TestCodeTemplates;
  TestIdeInsight;
end;

{ the refactorings alone (LUMI_SELFTEST_ONLY=refactoring) }
procedure TestRefactoring(AEditor: TCodeEditor);
begin
  HelloEditor;
  TestRenameAndExtract;
  TestHierarchyAndMarks;
  TestSmallRefactorings;
  TestMemberRefactorings;
  TestRefactorings(AEditor);
end;

procedure TestStructuralSearch;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { Structural Search: spacing, comments and case not minding, the same placeholder the same code, a statement's
    placeholder, a replacement previewed (the file untouched) }
  var StructStage := 'write';
  try
    var StructFile := TPath.Combine(ExtractFilePath(MainFile), 'StructTest.pas');
    TFile.WriteAllText(StructFile, 'unit StructTest;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Run;' +
      sLineBreak + 'begin' + sLineBreak + '  List.Free;' + sLineBreak + '  LIST := { gone } nil;' + sLineBreak +
      '  Other.Free; List := nil;' + sLineBreak + '  if Ready then begin Go(1); Stop end;' + sLineBreak + 'end;' +
      sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);
    StructStage := 'find';
    var StructFound := Shell.StructuralFind('$X$.Free; $X$ := nil;', [StructFile]);
    var StructFirst := if Length(Shell.FoundAt) > 0 then Shell.FoundAt[0].Line else 0;
    StructStage := 'block';
    var StructBlock := Shell.StructuralFind('if $C$ then $S:stmt$;', [StructFile]);
    StructStage := 'bad';
    var StructBad := Shell.StructuralFind('$X:ident', [StructFile]);
    StructStage := 'replace';
    var StructLines := Shell.StructuralReplacePreview('$X$.Free; $X$ := nil;', 'FreeAndNil($X$);', [StructFile]);
    var StructNew := if Length(Shell.PendingEdits) > 0 then Shell.PendingEdits[0].NewText else '';
    Shell.DiscardPendingEdits;
    var StructKept := TFile.ReadAllText(StructFile).Contains('LIST := { gone } nil;');
    StructStage := 'inspection';
    var StructSaved := Default(TStructSaved);
    StructSaved.Pattern := '$X$.Free; $X$ := nil;';
    StructSaved.Replacement := 'FreeAndNil($X$);';
    StructSaved.Inspection := True;
    var StructOptions := Shell.Options.StructPatterns;
    Shell.Options.StructPatterns := StructSavedToJson([StructSaved]);
    var StructRoundTrip := StructSavedFromJson(Shell.Options.StructPatterns);
    var StructEditor := TCodeEditor.Create(nil);
    var StructMarks: TArray<TEditorMarker> := nil;
    try
      StructEditor.Text := TFile.ReadAllText(StructFile);
      StructMarks := Shell.Diagnostics.PatternMarkers(StructEditor, StructFile);
    finally
      StructEditor.Free;
      Shell.Options.StructPatterns := StructOptions;
    end;
    var StructInspected := (Length(StructMarks) = 1) and (StructMarks[0].Range.StartLine = 5) and
      (StructMarks[0].Range.StartColumn = 3) and (StructMarks[0].Range.EndLine = 6) and (Length(StructMarks[0].Fixes) = 1) and
      (StructMarks[0].Fixes[0].NewText = 'FreeAndNil(List);') and (Length(StructRoundTrip) = 1) and StructRoundTrip[0].Inspection;
    TFile.Delete(StructFile);
    Check('structural search', (StructFound = 1) and (StructFirst = 5) and (StructBlock = 1) and (StructBad <= 0) and
      (StructLines = 2) and (StructNew = '  FreeAndNil(List);') and StructKept and StructInspected,
      Format('found %d at %d block %d bad %d lines %d new %s inspected %s', [StructFound, StructFirst, StructBlock, StructBad,
      StructLines, StructNew, BoolToStr(StructInspected, True)]));
  except
    on E: Exception do
      Check('structural search', False, StructStage + ': ' + E.ClassName + ': ' + E.Message);
  end;
end;

procedure TestFindInForms;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { Search > Find in Forms / Replace in Forms: components found by class, name pattern and a property's value;
    a property set (a new line under the object) and removed, a class replaced (the unit's field and uses
    follow), components renamed by a pattern (the code and another form's reference follow) - through the
    Refactorings preview and Apply }
  var FormsFolder := TPath.Combine(ExtractFilePath(MainFile), 'forms-check');
  ForceDirectories(FormsFolder);
  var FormA := TPath.Combine(FormsFolder, 'FormA.form');
  var FormB := TPath.Combine(FormsFolder, 'FormB.form');
  var UnitA := TPath.Combine(FormsFolder, 'FormA.pas');
  TFile.WriteAllText(FormA, 'format 1' + sLineBreak + sLineBreak + 'form FormA: TFormA {' + sLineBreak +
    '  EditName: TEdit {' + sLineBreak + '    Left = 8' + sLineBreak + '    Text = "first"' + sLineBreak + '  }' + sLineBreak +
    '  EditMail: TEdit {' + sLineBreak + '    Left = 8' + sLineBreak + '    Text = "second"' + sLineBreak + '  }' + sLineBreak +
    '  NameLabel: TLabel {' + sLineBreak + '    Caption = "Name"' + sLineBreak + '    FocusControl = EditName' + sLineBreak +
    '  }' + sLineBreak + '}' + sLineBreak, TEncoding.UTF8);
  TFile.WriteAllText(FormB, 'format 1' + sLineBreak + sLineBreak + 'form FormB: TFormB {' + sLineBreak +
    '  Other: TLabel {' + sLineBreak + '    FocusControl = FormA.EditName' + sLineBreak + '  }' + sLineBreak + '}' + sLineBreak,
    TEncoding.UTF8);
  TFile.WriteAllText(UnitA, 'unit FormA;' + sLineBreak + sLineBreak + 'interface' + sLineBreak + sLineBreak + 'uses' + sLineBreak +
    '  Vcl.Forms, Vcl.Edit;' + sLineBreak + sLineBreak + 'type' + sLineBreak + '  TFormA = class(TForm)' + sLineBreak +
    '    EditName: TEdit;' + sLineBreak + '    EditMail: TEdit;' + sLineBreak + '    procedure Clear;' + sLineBreak + '  end;' +
    sLineBreak + sLineBreak + 'implementation' + sLineBreak + sLineBreak + 'procedure TFormA.Clear;' + sLineBreak + 'begin' +
    sLineBreak + '  EditName.Text := '''';' + sLineBreak + 'end;' + sLineBreak + sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);
  var FormStage := 'files';
  try
  var FormFiles := Shell.FormSearchFiles(3, FormsFolder);
  var FormQuery := Default(TFormQuery);
  FormQuery.ClassName := 'TEdit';
  FormQuery.PropertyName := 'Text';
  FormQuery.Value := 'sec';
  FormStage := 'find';
  var ByValue := Length(Shell.FindInForms(FormQuery, FormFiles));
  FormQuery := Default(TFormQuery);
  FormQuery.NamePattern := 'Edit*';
  var EditHits := Shell.FindInForms(FormQuery, FormFiles);
  var FormReplace := Default(TFormReplace);
  FormStage := 'set';
  FormReplace.Kind := frSetProperty;
  FormReplace.PropertyName := 'Hint';
  FormReplace.Value := '"typed"';
  Shell.ReplaceInFormsPreview(EditHits, FormReplace, FormFiles);
  Shell.ApplyPendingEdits;
  FormStage := 'remove';
  FormReplace.Kind := frRemoveProperty;
  FormReplace.PropertyName := 'Left';
  Shell.ReplaceInFormsPreview(EditHits, FormReplace, FormFiles);
  Shell.ApplyPendingEdits;
  FormStage := 'class';
  FormReplace.Kind := frReplaceClass;
  FormReplace.NewClass := 'TMemo';
  Shell.ReplaceInFormsPreview(EditHits, FormReplace, FormFiles);
  Shell.ApplyPendingEdits;
  FormStage := 'rename';
  FormReplace.Kind := frRename;
  FormReplace.FromPattern := 'Edit*';
  FormReplace.ToPattern := 'ed*';
  Shell.ReplaceInFormsPreview(Shell.FindInForms(FormQuery, FormFiles), FormReplace, FormFiles);
  Shell.ApplyPendingEdits;
  var FormAText := TFile.ReadAllText(FormA, TEncoding.UTF8);
  var FormBText := TFile.ReadAllText(FormB, TEncoding.UTF8);
  var UnitAText := TFile.ReadAllText(UnitA, TEncoding.UTF8);
  TDirectory.Delete(FormsFolder, True);
  Check('find and replace in forms', (ByValue = 1) and (Length(EditHits) = 2) and FormAText.Contains('edName: TMemo {') and
    FormAText.Contains('edMail: TMemo {') and FormAText.Contains('Hint = "typed"') and not FormAText.Contains('Left = 8') and
    FormAText.Contains('FocusControl = edName') and FormBText.Contains('FocusControl = FormA.edName') and
    UnitAText.Contains('edName: TMemo;') and UnitAText.Contains('edName.Text :=') and UnitAText.Contains('Vcl.Memo'),
    Format('%d %d ', [ByValue, Length(EditHits)]) + FormAText.Replace(sLineBreak, '|') + ' / ' + UnitAText.Replace(sLineBreak, '|'));
  except
    on E: Exception do
      Check('find and replace in forms', False, FormStage + ': ' + E.ClassName + ': ' + E.Message);
  end;
end;

procedure TestSearchOptions;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { Options > Search: an editor's Find starts with them; Options > Status Bar: a part left out, then back }
  var KeptOptionsForSearch := Shell.Options;
  Shell.Options.SearchCase := True;
  Shell.Options.SearchWrap := False;
  var SearchFile := ExtractFilePath(MainFile) + 'search-check.pas';
  TFile.WriteAllText(SearchFile, 'unit SearchCheck;' + sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);
  var SearchEditor := Shell.OpenFile(SearchFile);
  var SearchTook := Assigned(SearchEditor) and SearchEditor.FindController.CaseSensitive and
    not SearchEditor.FindController.WrapAround and SearchEditor.FindController.HighlightResults;
  ExecuteCommand('file.close');
  System.SysUtils.DeleteFile(SearchFile);
  { the zoom left out; the line ends said only when asked for, CRLF being the usual one }
  var Cells := Shell.StatusBar.Panels;
  Shell.OpenFile(MainFile);
  Shell.Options.HiddenStatusParts := 'zoom';
  Shell.Options.ShowFileFormat := False;
  Shell.Settings.ApplyStatusParts;
  var PartsHidden := not Cells.Find('zoom').Visible and not Cells.Find('lineEnding').Visible and Cells.Find('position').Visible;
  Shell.Options.ShowFileFormat := True;
  Shell.Settings.ApplyStatusParts;
  PartsHidden := PartsHidden and Cells.Find('encoding').Visible and Cells.Find('lineEnding').Visible;
  Shell.Options := KeptOptionsForSearch;
  Shell.Settings.ApplyStatusParts;
  var PartsBack := Cells.Find('zoom').Visible;
  Check('search and status bar options', SearchTook and PartsHidden and PartsBack,
    Format('search %s hidden %s back %s: %s, %s', [BoolToStr(SearchTook, True), BoolToStr(PartsHidden, True), BoolToStr(PartsBack, True),
    Shell.StatusLine.CellText('position'), Shell.StatusLine.CellText('encoding')]));
end;

procedure TestFindReferences(AEditor: TCodeEditor);
begin
  { Find References: the name at the caret, whole words, into Search Results }
  AEditor.TextPosition := GetPosition(1, 0);
  var ReferenceName := AEditor.WordAtTextPosition(AEditor.TextPosition);
  ExecuteCommand('search.findLocalReferences');
  var LocalFound := Length(Shell.FoundAt);
  Check('find references', IsValidIdent(ReferenceName) and (LocalFound >= 1),
    Format('%s: %d', [ReferenceName, LocalFound]));
end;

procedure TestExceptionReport;
begin
  { the exception report's text: the exception and where, the raising thread's frames, the other threads, the modules
    and the system }
  var ReportText := '';
  try
    raise EConvertError.Create('report check');
  except
    on E: Exception do
      ReportText := ExceptionReportText(E, ExceptAddr, ExceptFrameCount, ExceptFrames);
  end;
  Check('exception report', ReportText.Contains('Exception: EConvertError') and ReportText.Contains('Message: report check') and
    ReportText.Contains('IdeSelfTest') and ReportText.Contains('(raised the exception):') and ReportText.Contains('Modules:') and
    ReportText.Contains('lumiStudio.exe') and ReportText.Contains('System:'), ReportText.Replace(sLineBreak, ' | '));
end;

procedure TestErrorPlaces;
begin
  { the error window's call stack: file, line and routine from the debug information (an installed IDE has it too: bin's
    .dbg files) - the program's, a package's its line and the routine it exports there }
  var PlaceInProgram := ErrorPlace(@TIdeShell.ZoomActive);
  { an address inside the ui package: its RTTI's property reader (a routine's address taken here would be the
    program's import stub) }
  var UiCode := CodePointer(GetPropInfo(Vcl.Base.Controls.TControl, 'Left')^.GetProc);
  var PlaceInUi := ErrorSymbol(UiCode);
  var LineInUi := ErrorPlace(UiCode);
  Check('error report: lines in the call stack', PlaceInProgram.StartsWith('IdeShell.pas') and LineInUi.StartsWith('Vcl.') and
    PlaceInUi.StartsWith('vcl.fpl: ') and PlaceInUi.ToUpper.Contains('GETLEFT'), PlaceInProgram + ' | ' + PlaceInUi + ' | ' + LineInUi + ' | ' + Trim(string(BackTraceStrFunc(UiCode))));
  { a call stack's frame in a package: its line table's name for the file, found in the platform's source folder }
  var FrameFile := PlatformFrameFile('..\..\source\vcl\Vcl.Forms.pas');
  Check('call stack: a package frame''s source', FileExists(FrameFile) and FrameFile.EndsWith('source\vcl\Vcl.Forms.pas') and
    not FrameFile.Contains('..') and (PlatformFrameFile('Unit1.pas') = 'Unit1.pas'), FrameFile);
end;

procedure TestFindSourceFile;
begin
  { Find source file: a unit of the platform's sources by its name (an installed IDE has them, not its own) }
  var FoundSource := Shell.FindSourceFile('Data.Sql.Components.pas', '');
  Check('open file at cursor: a platform unit', FoundSource.EndsWith('source\data\Data.Sql.Components.pas'), FoundSource);
end;

procedure TestFindInFiles;
begin
  var RunDir := ExtractFilePath(ExpandFileName(ParamStr(1)));
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { Find in Files: the form class's name in the project's units }
  var FoundCount := Shell.FindInFiles('TForm1', '*.pas', ExtractFilePath(MainFile), False);
  var FirstMatch := '';
  for var Row := 0 to Shell.SearchResults.Items.Count - 1 do
    if not Shell.SearchResults.Items[Row].IsGroupHeader then
    begin
      FirstMatch := Shell.SearchResults.Items[Row].Caption;
      Break;
    end;
  Check('find in files', (FoundCount >= 2) and (Pos('Unit1.pas(', FirstMatch) > 0), IntToStr(FoundCount) + ' ' + FirstMatch);
  { the rows: the summary, a heading for each file, then its matches; each match row is one of the results, with
    the text it matched kept to mark; a heading is none }
  var Headings := 0;
  var Matches := 0;
  var RowsMapped := Shell.SearchResults.Items.Count = Length(Shell.ResultRows);
  var Marked := True;
  for var Row := 0 to Shell.SearchResults.Items.Count - 1 do
    if Shell.SearchResults.Items[Row].IsGroupHeader then
    begin
      Inc(Headings);
      if Shell.ResultFoundIndex(Row) <> -1 then
        RowsMapped := False;
    end
    else
    begin
      Inc(Matches);
      var FoundIndex := Shell.ResultFoundIndex(Row);
      if (FoundIndex < 0) or (FoundIndex > High(Shell.FoundAt)) or
        (Pos(LowerCase(Shell.FoundNeedles[FoundIndex]), LowerCase(Shell.FoundAt[FoundIndex].Message)) = 0) then
        Marked := False;
    end;
  Check('find in files: summary, a heading for each file', (Matches = FoundCount) and RowsMapped and Marked and
    (Headings >= 2) and (Length(Shell.FoundNeedles) = FoundCount) and Shell.SearchResults.Items[0].IsGroupHeader and
    (Pos('TForm1', Shell.SearchResults.Items[0].Caption) > 0),
    Format('matches %d of %d, headings %d, mapped %s, marked %s', [Matches, FoundCount, Headings, BoolToStr(RowsMapped, True),
    BoolToStr(Marked, True)]));
  { the panel's tool bar: Next goes to the first match (past the headings), Previous round to the last, the same
    search again gives the same rows and no second entry in the earlier searches }
  var StepRuns := Length(Shell.SearchRuns);
  Shell.SearchStep(1);
  var NextRow := Shell.SearchResults.SelectedIndex;
  Shell.SearchStep(-1);
  var PreviousRow := Shell.SearchResults.SelectedIndex;
  Shell.SearchRerun;
  Check('search results tool bar: next, previous, again', (Shell.SearchTools.Items.Count >= 9) and
    (NextRow >= 0) and (Shell.ResultFoundIndex(NextRow) = 0) and (PreviousRow > NextRow) and
    (Shell.ResultFoundIndex(PreviousRow) = FoundCount - 1) and (Length(Shell.FoundAt) = FoundCount) and
    (Length(Shell.SearchRuns) = StepRuns) and (Shell.ShownRun = 0),
    Format('next %d previous %d runs %d/%d', [NextRow, PreviousRow, StepRuns, Length(Shell.SearchRuns)]));
  { GExperts' Grep: comments and strings left out; the earlier searches shown again }
  var GrepFolder := TPath.Combine(RunDir, 'lumi-grep-' + IntToStr(GetCurrentProcessId));
  ForceDirectories(GrepFolder);
  TFile.WriteAllText(TPath.Combine(GrepFolder, 'G.pas'), 'Needle := 1; // Needle' + #10 + '{ Needle' + #10 + 'Needle }' + #10 +
    'S := ''Needle'';' + #10 + '{$IFDEF Needle}' + #10, TEncoding.UTF8);
  var GrepAll := Shell.FindInFiles('Needle', '*.pas', GrepFolder, False);
  var GrepCode := Shell.FindInFiles('Needle', '*.pas', GrepFolder, False, False, True, False);
  var GrepCodeOnly := Shell.FindInFiles('Needle', '*.pas', GrepFolder, False, False, True, True);
  var GrepCodeLines := '';
  for var Place in Shell.FoundAt do
    GrepCodeLines := GrepCodeLines + IntToStr(Place.Line) + ',';
  var GrepHistory := ExecuteCommand('search.history');
  var GrepAgain := ExecuteCommand('search.showResults', '{"index":2}');
  TDirectory.Delete(GrepFolder, True);
  Check('find in files: skip comments and strings, earlier searches', (GrepAll = 5) and (GrepCode = 3) and
    (GrepCodeOnly = 2) and (GrepCodeLines = '1,5,') and GrepHistory.Contains('"count":2') and
    (Length(Shell.FoundAt) = 5) and GrepAgain.Contains('"text":"Needle"'),
    Format('%d %d %d [%s] ', [GrepAll, GrepCode, GrepCodeOnly, GrepCodeLines]) + GrepHistory.Substring(0, 200));
  { the engine (lumiripgrep.dll): whole words, .gitignore followed (a git folder) or not }
  if TRipGrep.Available then
  begin
    var IgnoreFolder := TPath.Combine(RunDir, 'lumi-grep-ignore-' + IntToStr(GetCurrentProcessId));
    ForceDirectories(TPath.Combine(IgnoreFolder, '.git'));
    TFile.WriteAllText(TPath.Combine(IgnoreFolder, '.gitignore'), 'Ignored.pas' + #10, TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(IgnoreFolder, 'Kept.pas'), 'Needle := NeedleCount;' + #10 + 'Needles' + #10, TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(IgnoreFolder, 'Ignored.pas'), 'Needle' + #10, TEncoding.UTF8);
    ForceDirectories(TPath.Combine(IgnoreFolder, 'sub'));
    TFile.WriteAllText(TPath.Combine(IgnoreFolder, 'sub\Deep.pas'), 'Needle' + #10, TEncoding.UTF8);
    var IgnoredPlain := Shell.FindInFiles('Needle', '*.pas', IgnoreFolder, False);
    var IgnoredWords := Shell.FindInFiles('Needle', '*.pas', IgnoreFolder, False, False, False, False, True);
    var WordColumn := if Length(Shell.FoundAt) > 0 then Shell.FoundAt[0].Column else 0;
    var IgnoredOff := Shell.FindInFiles('Needle', '*.pas', IgnoreFolder, False, False, False, False, False, False);
    var Shallow := Shell.FindInFiles('Needle', '*.pas', IgnoreFolder, False, False, False, False, False, True, False);
    TDirectory.Delete(IgnoreFolder, True);
    Check('find in files: the engine, whole words, .gitignore, subfolders', (IgnoredPlain = 3) and (IgnoredWords = 2) and
      (WordColumn = 1) and (IgnoredOff = 4) and (Shallow = 2),
      Format('%d %d %d %d %d', [IgnoredPlain, IgnoredWords, WordColumn, IgnoredOff, Shallow]));
  end;
end;

procedure TestBookmarks;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { a bookmark set in the open unit shows in the panel }
  { the unit is open already: no tab switch (the design stays the active page) }
  var MarkEditor := Shell.EditorForFile(MainFile);
  MarkEditor.SetBookmark(3, GetPosition(0, 1));
  var MarkCount := Shell.ShowBookmarks;
  Check('bookmarks', (MarkCount >= 1) and Shell.Bookmarks.Items[0].Caption.StartsWith('3  Hello.pas(2)'),
    if Shell.Bookmarks.Items.Count > 0 then Shell.Bookmarks.Items[0].Caption else 'none');
  MarkEditor.DeleteBookmark(1, 3);
end;

type
  { the inspector's drawing }
  TInspectorProbe = class(TObjectInspector);

{ Correct Terms: the list, what is checked in it, made in an open unit, an open form and closed files; the editor's quick
  fixes (LUMI_SELFTEST_ONLY=terms) }
procedure TestTerms;
const
  Word = '낱말'; // lumi:ignore LUMI4100
  Either = '판'; // lumi:ignore LUMI4100

  function Checked: string;
  begin
    Result := '';
    var Boxes := Shell.CheckedEdits;
    for var I := 0 to High(Boxes) do
      Result := Result + ExtractFileName(Shell.PendingEdits[I].FileName)[1] + IntToStr(Shell.PendingEdits[I].Line0 + 1) +
        (if Boxes[I] then '+ ' else '- ');
  end;

  function Node(AIndex: Integer): TTreeNode;
  begin
    Result := nil;
    for var Root := 0 to Shell.PendingTree.RootNodes.Count - 1 do
      for var Child := 0 to TTreeNode(Shell.PendingTree.RootNodes[Root]).Children.Count - 1 do
        if TTreeNode(Shell.PendingTree.RootNodes[Root]).Children[Child].Tag = AIndex then
          Exit(TTreeNode(Shell.PendingTree.RootNodes[Root]).Children[Child]);
  end;

begin
  var Folder := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'terms-list');
  ForceDirectories(Folder);
  var UnitFile := TPath.Combine(Folder, 'Texts.pas');
  var FormFile := TPath.Combine(Folder, 'Main.form');
  var ClosedFile := TPath.Combine(Folder, 'Closed.pas');
  var LateFile := TPath.Combine(Folder, 'Late.pas');
  TFile.WriteAllText(TPath.Combine(Folder, 'terms.ko.json'), '{"terms": [{"use": "단어", "avoid": ["' + Word +
    '"]}, {"en": ["version"], "use": "버전", "avoid": ["' + Either + '"]}, {"en": ["panel"], "use": "패널", "avoid": ["' + Either +
    '"]}]}', TEncoding.UTF8);
  var UnitBefore := string.Join(#13#10, ['unit Texts;', 'interface', 'resourcestring', '  SOne = ''' + Word + '을 ' + Word + '로'';',
    '  STwo = ''' + Either + '을'';', 'implementation', 'const', '  Kept = ''' + Word + ''';', 'end.', '']);
  SaveSource(UnitFile, UnitBefore, True);
  SaveSource(FormFile, 'format 1'#10#10'form Main: TForm {'#10'  Caption = "' + Word + '은"'#10'  Bounds = (0, 0, 300, 200)'#10 +
    '  First: TLabel {'#10'    Bounds = (8, 8, 100, 20)'#10'    Caption = "' + Word + '"'#10'  }'#10'}'#10, False);
  SaveSource(ClosedFile, 'unit Closed;'#10'resourcestring'#10'  S = ''' + Word + '이'';'#10'end.', True);
  SaveSource(LateFile, 'unit Late;'#10'resourcestring'#10'  S = ''' + Word + ''';'#10'end.', False);

  var Editor := Shell.OpenFile(UnitFile);
  UnitBefore := Editor.Text;
  var Design := Shell.FormDesigner.OpenDesign(FormFile);
  var FormBefore := Shell.FormDesigner.FormText(Design);
  ListTermFixes(Shell, [UnitFile, FormFile, ClosedFile, LateFile]);
  var First := Checked;
  Check('terms: only the sure ones are checked', (First = 'T4+ T4+ T5- T5- T8- M6+ M9+ C3+ L3+ ') and
    (Shell.PendingTree.RootNodes.Count = 3) and (Shell.PendingEdits[4].Note <> ''), First);

  { the design's marks, the component's menu and the inspector's row }
  Pump;
  Design.Designer.SelectComponent(Design.Surface.FindComponent('First'));
  Pump;
  { drawn on a picture: nothing of a window that does not show can be read }
  var Drawn := '';
  var Picture := TD2DBitmapCanvas.Create(300, 200);
  var Canvas := Vcl.Base.Graphics.TCanvas.Create;
  try
    if Picture.BeginDraw then
    begin
      Canvas.Attach(Picture.RenderTarget);
      Canvas.FillRect(0, 0, 300, 200, StyleColorOf($FFFFFF));
      Design.Designer.PaintOverlay(Design.Surface, Canvas);
      Canvas.Detach;
      Picture.EndDraw;
      { First at 8, 8: its corner, and the form's }
      var MarkRight := 8 + Round(TControl(Design.Surface.FindComponent('First')).Width);
      Drawn := IntToHex(Picture.SnapshotPixel(MarkRight - 5, 9) and $FFFFFF, 6) + ' ' + IntToHex(Picture.SnapshotPixel(298, 1) and $FFFFFF, 6) + ' ' +
        IntToHex(Picture.SnapshotPixel(MarkRight - 12, 14) and $FFFFFF, 6);
      Picture.SaveToPng(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'terms-design.png');
    end;
  finally
    Canvas.Free;
    Picture.Free;
  end;
  Picture := TD2DBitmapCanvas.Create(Max(Shell.Inspector.Width, 50), Max(Shell.Inspector.Height, 50));
  try
    var Row := TInspectorProbe(Shell.Inspector).VisibleItems.IndexOf(Shell.Inspector.VisibleItem('Caption'));
    if Picture.BeginDraw then
    begin
      TInspectorProbe(Shell.Inspector).PaintRow(Picture, Row, Rect(0, 0, Shell.Inspector.Width, 24));
      Picture.EndDraw;
      Picture.SaveToPng(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'terms-inspector.png');
    end;
  finally
    Picture.Free;
  end;
  var Marked := string.Join(',', Design.Designer.MarkedNames);
  var Rows := '';
  for var Name in ['Caption', 'Name', 'Hint'] do
    if Shell.InspectorItemMarked(nil, Shell.Inspector.VisibleItem(Name)) then
      Rows := Rows + Name + ',';
  ExecuteCommand('view.termMarks');
  Pump;
  var Off := Length(Design.Designer.MarkedNames);
  ExecuteCommand('view.termMarks');
  Pump;
  Check('terms: marks in the designer', (Marked = 'Main,First') and (Rows = 'Caption,') and (Off = 0) and (Drawn = 'D97706 D97706 FFFFFF') and
    (Length(Design.Designer.MarkedNames) = 2), Marked + ' ' + Rows + ' ' + IntToStr(Off) + ' ' + Drawn);

  var Popup := TPopupMenu.Create(nil);
  try
    AddTermItems(Shell, Popup, DesignTermFixes(Shell, Design, Design.Surface.FindComponent('First')));
    var Menu := Popup.Items[0];
    Marked := '';
    for var I := 0 to Menu.Items.Count - 1 do
      Marked := Marked + Menu.Items[I].Caption + '|';
    Menu.Items[0].DoClick(nil);
  finally
    Popup.Free;
  end;
  Design := Shell.FormDesigner.Designs[High(Shell.FormDesigner.Designs)];
  Pump;
  Check('terms: the designer''s menu', Marked.StartsWith('Caption: ' + Word + ' ' + #$2192 + ' 단어|-|') and
    Shell.FormDesigner.FormText(Design).Contains('Caption = "단어"') and (string.Join(',', Design.Designer.MarkedNames) = 'Main'),
    Marked + ' ' + string.Join(',', Design.Designer.MarkedNames));
  Shell.FormDesigner.UndoDesign(Design);
  Design := Shell.FormDesigner.Designs[High(Shell.FormDesigner.Designs)];

  { a comment put in the design stays when it is saved }
  IgnoreTermHere(Shell, FormFile, 9);
  Design := Shell.FormDesigner.Designs[High(Shell.FormDesigner.Designs)];
  Pump;
  Check('terms: ignored in a design', (string.Join(',', Design.Designer.MarkedNames) = 'Main') and
    Design.Designer.Save.Contains('"' + Word + '" // lumi:ignore LUMI4100'), Design.Designer.Save);
  Shell.FormDesigner.UndoDesign(Design);
  Design := Shell.FormDesigner.Designs[High(Shell.FormDesigner.Designs)];
  ListTermFixes(Shell, [UnitFile, FormFile, ClosedFile, LateFile]);

  { a box cleared stays so when the list is made again }
  Node(5).Checked := False;
  IgnoreTermHere(Shell, UnitFile, 8);
  First := Checked;
  Check('terms: the list again after one is ignored', (First = 'T4+ T4+ T5- T5- M6- M9+ C3+ L3+ ') and
    Editor.Lines[7].EndsWith('// lumi:ignore LUMI4100'), First);
  Editor.DoUndo;

  { both of either: neither; a file changed meanwhile: left }
  Node(2).Checked := True;
  Node(3).Checked := True;
  SaveSource(LateFile, 'unit Late;'#10'resourcestring'#10'  S = ''' + Word + ' '';'#10'end.', False);
  var Made := Shell.ApplyPendingEdits;
  Design := Shell.FormDesigner.Designs[High(Shell.FormDesigner.Designs)];
  var FormAfter := Shell.FormDesigner.FormText(Design);
  var ClosedText: string;
  var HasMark: Boolean;
  LoadSource(ClosedFile, ClosedText, HasMark);
  Check('terms: made in open and closed files', (Made = 4) and Editor.Lines[3].EndsWith('''단어를 단어로'';') and
    Editor.Lines[4].Contains(Either + '을') and Editor.Lines[7].Contains(Word) and FormAfter.Contains('Caption = "단어"') and
    FormAfter.Contains('Caption = "' + Word + '은"') and HasMark and
    (ClosedText = 'unit Closed;'#10'resourcestring'#10'  S = ''단어가'';'#10'end.') and
    TFile.ReadAllText(LateFile, TEncoding.UTF8).Contains(Word), IntToStr(Made) + ' ' + Editor.Lines[3] + ' ' + FormAfter + ' ' + ClosedText);

  Shell.FormDesigner.UndoDesign(Design);
  Design := Shell.FormDesigner.Designs[High(Shell.FormDesigner.Designs)];
  Editor.DoUndo;
  Check('terms: one step to undo', (Shell.FormDesigner.FormText(Design) = FormBefore) and (Editor.Text = UnitBefore), Editor.Text);

  { the editor's: this one, then all of the same (not the source's own string) }
  Shell.OpenFile(UnitFile);
  Shell.Diagnostics.QuickCheck(Editor, UnitFile);
  var Fixes := Editor.LineMarkerFixes(3);
  var Titles := '';
  for var Fix in Fixes do
    Titles := Titles + Fix.Title + '|';
  if Length(Fixes) > 1 then
    Shell.Diagnostics.ApplyEditorFix(Editor, Fixes[0]);
  var One := Editor.Lines[3];
  Editor.DoUndo;
  Shell.Diagnostics.QuickCheck(Editor, UnitFile);
  if Length(Fixes) > 1 then
    Shell.Diagnostics.ApplyEditorFix(Editor, Fixes[1]);
  Check('terms: quick fixes', Titles.StartsWith('"단어"로 바꾸기|') and One.Contains('''단어를 ' + Word + '로''') and
    Editor.Lines[3].Contains('''단어를 단어로''') and Editor.Lines[7].Contains(Word), Titles + ' ' + One + ' ' + Editor.Lines[3]);
  Editor.SaveToFile(UnitFile);
  ExecuteCommand('file.close');
  Design.Modified := False;
  Shell.Tabs.ActivePage := Design.Page;
  ExecuteCommand('file.close');
  TDirectory.Delete(Folder, True);
end;

procedure TestReplaceInFiles;
begin
  var RunDir := ExtractFilePath(ExpandFileName(ParamStr(1)));
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { Find in Files with a pattern; Replace in Files in a scratch folder }
  var PatternCount := Shell.FindInFiles('T[A-Z]\w+1\b', '*.pas', ExtractFilePath(MainFile), True, True);
  var Scratch := TPath.Combine(RunDir, 'lumi-replace-' + IntToStr(GetCurrentProcessId));
  ForceDirectories(Scratch);
  TFile.WriteAllText(TPath.Combine(Scratch, 'A.pas'), 'Old1 := Old2;'#10'keep'#10'Old3;'#10, TEncoding.UTF8);
  var ReplacedCount := Shell.ReplaceInFiles('Old(\d)', 'New$1', '*.pas', Scratch, True, True);
  { nothing changed before Apply; the second line's box cleared: it stays }
  var BeforeApply := TFile.ReadAllText(TPath.Combine(Scratch, 'A.pas'), TEncoding.UTF8);
  var PendingShown := Shell.PendingTree.RootNodes.Count;
  if (PendingShown = 1) and (TTreeNode(Shell.PendingTree.RootNodes[0]).Children.Count = 2) then
    TTreeNode(Shell.PendingTree.RootNodes[0]).Children[1].Checked := False;
  var AppliedCount := Shell.ApplyPendingEdits;
  var ReplacedText := TFile.ReadAllText(TPath.Combine(Scratch, 'A.pas'), TEncoding.UTF8);
  { whole words only, not in a comment }
  TFile.WriteAllText(TPath.Combine(Scratch, 'B.pas'), 'Old := Older; { Old } Old := 1;'#10, TEncoding.UTF8);
  Shell.ReplaceInFiles('Old', 'New', 'B.pas', Scratch, True, False, True, False, True);
  Shell.ApplyPendingEdits;
  var OutsideText := TFile.ReadAllText(TPath.Combine(Scratch, 'B.pas'), TEncoding.UTF8);
  Check('replace in files: whole words outside comments', OutsideText.StartsWith('New := Older; { Old } New := 1;'), OutsideText);
  TDirectory.Delete(Scratch, True);
  Check('find/replace in files', (PatternCount >= 2) and (ReplacedCount = 2) and BeforeApply.StartsWith('Old1') and
    (AppliedCount = 1) and ReplacedText.StartsWith('New1 := New2;') and ReplacedText.Contains('Old3;') and
    (Length(Shell.PendingEdits) = 0), IntToStr(PatternCount) + ' ' + IntToStr(ReplacedCount) + ' ' + IntToStr(AppliedCount) + ' ' +
    ReplacedText);
end;

{ finding and replacing alone (LUMI_SELFTEST_ONLY=find) }
procedure TestFind;
begin
  { a form's unit to find in, when the project has none yet: a file alone, no design left open for the checks after }
  var FormUnit := TPath.Combine(Shell.FFolder, 'Unit1.pas');
  var FormUnitMade := not FileExists(FormUnit);
  if FormUnitMade then
    TFile.WriteAllText(FormUnit, string.Join(sLineBreak, ['unit Unit1;', 'interface', 'uses Vcl.Forms;', 'type',
      '  TForm1 = class(TForm)', '  end;', 'var', '  Form1: TForm1;', 'implementation', 'end.', '']), TEncoding.UTF8);
  TestStructuralSearch;
  TestFindInForms;
  TestSearchOptions;
  TestFindReferences(Shell.OpenFile(TPath.Combine(Shell.FFolder, 'Hello.pas')));
  TestFindSourceFile;
  TestFindInFiles;
  TestBookmarks;
  TestReplaceInFiles;
  if FormUnitMade then
    TFile.Delete(FormUnit);
end;

procedure TestDockSplitter;
begin
  { the right dock's split between the projects and the palette: a press reaches it, a drag moves it }
  var Splitter := FindDockSplitter(Shell.RightDock);
  var SplitHit := '';
  var PaletteBefore := Shell.Palette.Height;
  var PaletteAfter := PaletteBefore;
  if Assigned(Splitter) then
  begin
    var SplitX, SplitY: Single;
    Vcl.Base.Controls.TControl(Splitter).WindowOrigin(SplitX, SplitY);
    var Hit := Vcl.Base.Controls.TControl(Shell).ControlAt(SplitX + Splitter.Width / 2, SplitY + Splitter.Height / 2);
    SplitHit := if Assigned(Hit) then Hit.ClassName else 'nil';
    TSplitterAccess(Splitter).DoSplitDrag(-40);
    Application.ProcessMessages;
    PaletteAfter := Shell.Palette.Height;
  end;
  Check('dock split', Assigned(Splitter) and (SplitHit = 'TDockSplitter') and (PaletteAfter <> PaletteBefore),
    Format('splitter=%s hit=%s palette %d -> %d', [BoolToStr(Assigned(Splitter), True), SplitHit, PaletteBefore, PaletteAfter]));
end;

{ the bottom dock: one row with its tabs, pin and close }
procedure TestCompactDock(APanel: TDockPanel);
begin
  var CompactDock := False;
  var DockPinned := False;
  var DockClosed := False;
  if (APanel.Parent is TPageTabSheet) and (APanel.Parent.Parent is TDockTabControl) then
  begin
    var DockTabs := TDockTabControl(APanel.Parent.Parent);
    CompactDock := not APanel.ShowCaption and (APanel.Content.Top = 0) and
      (DockTabs.ScrollButtonMode = tsbAlways) and (DockTabs.ToolbarItems.Count = 2) and
      DockTabs.ToolbarItems[0].Visible and DockTabs.ToolbarItems[1].Visible;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'compact-dock.bmp');
    if CompactDock then
    begin
      var ClickDockAction := procedure(ATabs: TDockTabControl; AOffset: Integer)
        begin
          var Tab := ATabs.TabScreenRect(ATabs.ActiveTabIndex);
          var At := ATabs.PixelsToScreen(Point(Round(ATabs.Width) - MulDiv(AOffset, ATabs.CurrentPPI, 96),
            (Tab.Top + Tab.Bottom) div 2));
          Winapi.Windows.ScreenToClient(Shell.Handle, At);
          var Click := LPARAM(Word(At.X) or (Cardinal(Word(At.Y)) shl 16));
          SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Click);
          SendMessage(Shell.Handle, WM_LBUTTONUP, 0, Click);
        end;
      ClickDockAction(DockTabs, 42);
      Pump;
      DockPinned := not APanel.Pinned;
      Shell.BottomDock.Docking.Pin('output');
      Shell.ShowBottomPanel('output');
      if (APanel.Parent is TPageTabSheet) and (APanel.Parent.Parent is TDockTabControl) then
      begin
        ClickDockAction(TDockTabControl(APanel.Parent.Parent), 16);
        Pump;
        DockClosed := not Shell.BottomDock.Docking.IsPanelVisible('output');
      end;
      Shell.ShowBottomPanel('output');
    end;
  end;
  Check('compact bottom dock uses one row with pin and close', CompactDock and DockPinned and DockClosed,
    Format('compact=%s pin=%s close=%s', [BoolToStr(CompactDock, True), BoolToStr(DockPinned, True),
      BoolToStr(DockClosed, True)]));
end;

{ a page control's tab menu }
procedure TestTabMenu;
begin
  var TabMenuProbe := TPageControl.Create(Shell);
  try
    TabMenuProbe.Parent := Shell;
    TabMenuProbe.SetBounds(100, 100, 420, 110);
    TabMenuProbe.BringToFront;
    var FirstTab := TabMenuProbe.AddTab('First');
    TabMenuProbe.AddTab('Second');
    TabMenuProbe.AddTab('Third');
    TabMenuProbe.ActivePage := FirstTab;
    Pump;
    var FirstTabRect := TabMenuProbe.TabScreenRect(0);
    var TabMenuAt := TabMenuProbe.PixelsToScreen(
      Point((FirstTabRect.Left + FirstTabRect.Right) div 2, (FirstTabRect.Top + FirstTabRect.Bottom) div 2));
    Winapi.Windows.ScreenToClient(Shell.Handle, TabMenuAt);
    var TabMenuParam := LPARAM(Word(TabMenuAt.X) or (Cardinal(Word(TabMenuAt.Y)) shl 16));
    var TabMenuAction := procedure(AItem: Integer)
      begin
        Vcl.Base.Forms.Queue(procedure
          begin
            if HasActivePopup then
            begin
              CloseAllBarPopups;
              TabMenuProbe.TabMenu.Items[AItem].DoClick(nil);
            end;
          end);
        SendMessage(Shell.Handle, WM_RBUTTONDOWN, MK_RBUTTON, TabMenuParam);
        SendMessage(Shell.Handle, WM_RBUTTONUP, 0, TabMenuParam);
        Pump;
      end;
    TabMenuAction(0);
    var PinnedByMenu := FirstTab.Pinned;
    TabMenuAction(4);
    var RightClosed := (TabMenuProbe.PageCount = 1) and (TabMenuProbe.ActivePage = FirstTab);
    TabMenuProbe.AddTab('New second');
    TabMenuAction(3);
    var OthersClosed := TabMenuProbe.PageCount = 1;
    TabMenuProbe.AddTab('New third');
    TabMenuAction(6);
    var AllUnpinnedClosed := TabMenuProbe.PageCount = 1;
    TabMenuAction(0);
    TabMenuAction(2);
    Check('tab menu actions', PinnedByMenu and RightClosed and OthersClosed and AllUnpinnedClosed and
      (TabMenuProbe.PageCount = 0),
      Format('pin=%s right=%s others=%s all=%s count=%d', [BoolToStr(PinnedByMenu, True),
        BoolToStr(RightClosed, True), BoolToStr(OthersClosed, True), BoolToStr(AllUnpinnedClosed, True),
        TabMenuProbe.PageCount]));
  finally
    TabMenuProbe.Free;
  end;
end;

procedure TestDesktops;
begin
  { View > Desktops: a saved one is listed (in the menu too) and deleted }
  var DeskName := 'selftest-' + IntToStr(GetTickCount64);
  ForceDirectories(Shell.Desktops.DesktopFolder);
  TFile.WriteAllText(Shell.Desktops.DesktopFolder + DeskName + '.json', Shell.Desktops.DesktopText, TEncoding.UTF8);
  Shell.BuildMenu;
  var DeskListed := IsListed(DeskName, Shell.Desktops.SavedDesktops) and not IsListed('Last', Shell.Desktops.SavedDesktops);
  var DeskInMenu := False;
  for var MenuIndex := 0 to Shell.Menu.Items.Count - 1 do
    for var ItemIndex := 0 to Shell.Menu.Items[MenuIndex].Items.Count - 1 do
      if PlainCaption(Shell.Menu.Items[MenuIndex].Items[ItemIndex].Caption) = PlainCaption(SRes(@SCmdViewDesktops)) then
        for var SubIndex := 0 to Shell.Menu.Items[MenuIndex].Items[ItemIndex].Items.Count - 1 do
          if Shell.Menu.Items[MenuIndex].Items[ItemIndex].Items[SubIndex].Caption = DeskName then
            DeskInMenu := True;
  { a debug session in the debug desktop and back (Delphi's); <None>: the layout stays }
  var KeptDebugDesktop := Shell.Options.DebugDesktop;
  var LayoutBefore := Shell.Desktops.DesktopText;
  Shell.Options.DebugDesktop := DeskName;
  Shell.Debugging.EnterDebugDesktop;
  var DebugEntered := Shell.Debugging.DesktopBeforeDebug = LayoutBefore;
  Shell.Debugging.LeaveDebugDesktop;
  var DebugLeft := (Shell.Debugging.DesktopBeforeDebug = '') and (Shell.Desktops.DesktopText = LayoutBefore);
  Shell.Options.DebugDesktop := '';
  Shell.Debugging.EnterDebugDesktop;
  var NoneStays := Shell.Debugging.DesktopBeforeDebug = '';
  Shell.Options.DebugDesktop := KeptDebugDesktop;
  Check('desktops: a debug session in the debug desktop', DebugEntered and DebugLeft and NoneStays,
    BoolToStr(DebugEntered, True) + ' ' + BoolToStr(DebugLeft, True) + ' ' + BoolToStr(NoneStays, True));
  { the title bar: the program's icon before the caption, a click there the window's menu (Windows' own) }
  Shell.TitleBar.Repaint;
  Pump;
  var TitleIcon := Shell.TitleBar.IconRect;
  Check('title bar: the program''s icon', (TitleIcon.Right > TitleIcon.Left) and
    (Shell.TitleBar.HitTest((TitleIcon.Left + TitleIcon.Right) / 2, (TitleIcon.Top + TitleIcon.Bottom) / 2) = HTSYSMENU),
    Format('%g,%g %g,%g', [TitleIcon.Left, TitleIcon.Top, TitleIcon.Right, TitleIcon.Bottom]));
  { search boxes: the magnifier, the text after it; the inspector's object list inset from the panel's edges }
  Check('search boxes: the search icon', Shell.PaletteFilter.SearchIcon and Shell.FileFilter.SearchIcon and
    (Shell.PaletteFilter.ContentRect.Left > Shell.PaletteFilter.SearchIconRect.Right) and
    (Shell.Instances.Left > 0) and (Shell.Instances.Left + Shell.Instances.Width < Shell.InspectorHost.ClientWidth),
    Format('text at %d, icon to %d; list %d..%d of %d', [Shell.PaletteFilter.ContentRect.Left, Shell.PaletteFilter.SearchIconRect.Right,
    Shell.Instances.Left, Shell.Instances.Left + Shell.Instances.Width, Shell.InspectorHost.ClientWidth]));
  { the title bar's desktop box: the desktop loaded, the default layout once it is deleted }
  Shell.Desktops.LoadDesktop(DeskName);
  var DeskTitled := Shell.TitleDesktop.Caption = DeskName;
  Shell.Desktops.DeleteDesktop(DeskName);
  Check('desktops: the title bar''s box', DeskTitled and (Shell.TitleDesktop.Caption = PlainCaption(SRes(@SCmdViewDesktopsDefault))) and
    (Shell.TitleDesktop.Top = Shell.TitleSearch.Top) and (Shell.TitleDesktop.Height = Shell.TitleSearch.Height) and (Shell.TitleDesktop.Hint = ''),
    Shell.TitleDesktop.Caption + ' ' + FloatToStr(Shell.TitleDesktop.Height) + '/' + FloatToStr(Shell.TitleBar.Height));
  Shell.BuildMenu;
  Check('desktops: listed and deleted', DeskListed and DeskInMenu and not IsListed(DeskName, Shell.Desktops.SavedDesktops) and
    not FileExists(Shell.Desktops.DesktopFolder + DeskName + '.json'), BoolToStr(DeskListed, True) + ' ' + BoolToStr(DeskInMenu, True));
end;

procedure TestToolBarCaptions;
begin
  { View > Toolbars > Show Captions: the buttons' titles beside their icons, and off again }
  var CaptionsBefore := Shell.Options.ToolCaptions;
  if CaptionsBefore then
    ExecuteCommand('view.toolbars.captions');
  ExecuteCommand('view.toolbars.captions');
  var CaptionShown := '';
  for var Index := 0 to Shell.Tools.Items.Count - 1 do
    if (CaptionShown = '') and (Shell.Tools.Items[Index].DisplayStyle = dsIconAndText) then
      CaptionShown := Shell.Tools.Items[Index].Caption;
  ExecuteCommand('view.toolbars.captions');
  var CaptionsOff := True;
  for var Index := 0 to Shell.Tools.Items.Count - 1 do
    if Shell.Tools.Items[Index].DisplayStyle = dsIconAndText then
      CaptionsOff := False;
  if CaptionsBefore then
    ExecuteCommand('view.toolbars.captions');
  Check('toolbars: show captions', (CaptionShown <> '') and (Pos('(', CaptionShown) = 0) and CaptionsOff, CaptionShown);
  { the main window's place: read, then put back the same way }
  var PlaceBefore := Shell.WindowPlaceText;
  Shell.RestoreWindowPlace(PlaceBefore);
  Check('window place kept', (PlaceBefore <> '') and (Shell.WindowPlaceText = PlaceBefore) and
    (TIdeOptions.FromJson('{"windowPlace":"1,2,3,4,0"}').WindowPlace = '1,2,3,4,0'), PlaceBefore + ' / ' + Shell.WindowPlaceText);
end;

procedure TestDockOptions;
begin
  { the dock's options: the bottom group full width (under the side groups), the bottom tabs at the bottom; back again }
  var EditorWidth := Shell.BottomDock.Width;
  Shell.Options.BottomFullWidth := True;
  Shell.Options.BottomTabs := 'bottom';
  Shell.Settings.ApplyDockOptions;
  Pump;
  var FullWidthNow := (Shell.BottomDock.Parent = Shell) and (Shell.BottomDock.Width > EditorWidth) and
    (Shell.LeftDock.BoundsRect.Bottom <= Shell.BottomDock.Top + 1);
  var TabsBottom := Shell.BottomDock.Docking.TabPosition = tpBottom;
  var FullWidthInfo := Format('parent %s bounds %d,%d,%d,%d left %d,%d', [BoolToStr(Shell.BottomDock.Parent = Shell, True),
    Shell.BottomDock.Left, Shell.BottomDock.Top, Shell.BottomDock.Width, Shell.BottomDock.Height, Shell.LeftDock.Top,
    Shell.LeftDock.Height]);
  Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'fullwidth.bmp');
  Shell.Options.BottomFullWidth := False;
  Shell.Options.BottomTabs := '';
  Shell.Settings.ApplyDockOptions;
  Pump;
  Check('dock: full width and tab side', FullWidthNow and TabsBottom and (Shell.BottomDock.Parent = Shell.EditorArea) and
    (Shell.BottomDock.Width = EditorWidth) and (Shell.BottomDock.Docking.TabPosition = tpTop) and
    (Shell.Tabs.Top < Shell.BottomDock.Top), Format('%s %s %d %d', [BoolToStr(FullWidthNow, True),
    BoolToStr(TabsBottom, True), EditorWidth, Shell.BottomDock.Width]) + ' ' + FullWidthInfo + Format(' after: in area %s tabs %d bar %d dock %d', [BoolToStr(Shell.BottomDock.Parent = Shell.EditorArea, True), Ord(Shell.BottomDock.Docking.TabPosition), Shell.Tabs.Top, Shell.BottomDock.Top]));
  { the focused panel's caption in the accent colour: the file tree focused, then the error list }
  Shell.ShowDockPanel('files');
  Pump;
  Shell.FileTree.SetFocus;
  Shell.HighlightFocusedPanel;
  var FilesPanel := Shell.FileTree.Parent;
  while Assigned(FilesPanel) and not (FilesPanel is TDockPanel) do
    FilesPanel := FilesPanel.Parent;
  var FilesActive := Assigned(FilesPanel) and TDockPanel(FilesPanel).ActiveCaption;
  var OthersPlain := True;
  for var Host in [Shell.LeftDock, Shell.RightDock, Shell.BottomDock] do
    for var Index := 0 to Host.Docking.PanelCount - 1 do
      if (Host.Docking.Panels[Index] <> FilesPanel) and Host.Docking.Panels[Index].ActiveCaption then
        OthersPlain := False;
  Check('active panel caption', FilesActive and OthersPlain, BoolToStr(Assigned(FilesPanel), True));
end;

procedure TestToolBars;
begin
  { tool bars: the debug bar hidden - its buttons gone - and shown again }
  var ButtonsBefore := Shell.Tools.Items.Count;
  ExecuteCommand('view.toolbars.debug');
  var ButtonsHidden := Shell.Tools.Items.Count;
  ExecuteCommand('view.toolbars.debug');
  { the desktop bar (its three: default, debug, save desktop, and its separator) the same }
  ExecuteCommand('view.toolbars.desktop');
  var DesktopHidden := Shell.Tools.Items.Count;
  ExecuteCommand('view.toolbars.desktop');
  Check('tool bars', (ButtonsHidden < ButtonsBefore) and (DesktopHidden = ButtonsBefore - 4) and
    (Shell.Tools.Items.Count = ButtonsBefore) and (Shell.Options.HiddenTools = ''),
    Format('%d -> %d / %d -> %d', [ButtonsBefore, ButtonsHidden, DesktopHidden, Shell.Tools.Items.Count]));
end;

procedure TestLayouts;
begin
  { the project desktop keeps the views' layout (Delphi 7's): a closed view comes back closed with it }
  Shell.RightDock.Docking.SetCollapsed('project', True);
  var ProjectDesk := Shell.Desktops.DesktopJson;
  Shell.Desktops.ApplyDesktop(Shell.Desktops.DefaultDesktop);
  var ProjectDeskOpen := not Shell.RightDock.Docking.IsCollapsed('project');
  Shell.Desktops.ApplyDesktopJson(ProjectDesk);
  var ProjectDeskClosed := Shell.RightDock.Docking.IsCollapsed('project');
  Shell.Desktops.ApplyDesktop(Shell.Desktops.DefaultDesktop);
  Check('desktops: the project desktop keeps the layout', ProjectDesk.Contains('"layout"') and ProjectDeskOpen and ProjectDeskClosed and
    not Shell.RightDock.Docking.IsCollapsed('project'), Format('%s %s', [BoolToStr(ProjectDeskOpen, True), BoolToStr(ProjectDeskClosed, True)]));
  { Design before Code (the option): the tabs in that order, the one shown still the code's }
  Shell.Options.DesignTabFirst := True;
  Shell.ArrangeViewTabs;
  var DesignFirstText := Shell.ViewTabs.Items[0].Caption;
  var DesignFirstShown := Shell.ViewTabs.TabIndex;
  Shell.Options.DesignTabFirst := False;
  Shell.ArrangeViewTabs;
  Check('view: the design tab first', (DesignFirstText = SRes(@SViewDesign)) and (DesignFirstShown = 1) and
    (Shell.ViewTabs.Items[0].Caption = SRes(@SViewCode)) and (Shell.ViewTabs.TabIndex = 0), Format('%s %d', [DesignFirstText, DesignFirstShown]));
  { the inspector layout (View > Desktops): the palette beside the inspector, the right side hidden; Default Layout
    puts Delphi's back }
  ExecuteCommand('view.desktops.inspector');
  var InspectorPalette := Assigned(Shell.LeftDock.Docking.FindPanel('palette')) and
    Assigned(Shell.LeftDock.Docking.Layout.FindLeafOf('palette')) and
    (Shell.LeftDock.Docking.Layout.FindLeafOf('palette') = Shell.LeftDock.Docking.Layout.FindLeafOf('inspector'));
  var InspectorHidden := Shell.RightDock.Docking.IsHidden('project');
  ExecuteCommand('view.desktops.default');
  Check('desktops: the inspector layout', InspectorPalette and InspectorHidden and
    Assigned(Shell.RightDock.Docking.FindPanel('palette')) and not Shell.RightDock.Docking.IsHidden('project'),
    Format('%s %s palette right %s project hidden %s', [BoolToStr(InspectorPalette, True), BoolToStr(InspectorHidden, True),
    BoolToStr(Assigned(Shell.RightDock.Docking.FindPanel('palette')), True),
    BoolToStr(Shell.RightDock.Docking.IsHidden('project'), True)]));
  { auto-hide: two tab groups hidden to one edge - each group's tabs together, a gap between the groups (a host of
    its own, the IDE's layout untouched) }
  var StripHost := TDockHost.Create(nil);
  try
    StripHost.Parent := Shell;
    StripHost.Visible := False;
    StripHost.SetBounds(0, 0, 400, 600);
    for var StripId in ['a1', 'a2', 'b1', 'b2'] do
    begin
      var StripPanel := TDockPanel.Create(StripHost);
      StripPanel.PanelId := StripId;
      StripPanel.Title := 'Panel ' + StripId;
      StripHost.Docking.RegisterPanel(StripPanel);
    end;
    StripHost.Docking.AddFirstPanel('a1');
    StripHost.Docking.DockPanel('a1', daCenter, 'a2');
    StripHost.Docking.DockPanel('a1', daBottom, 'b1');
    StripHost.Docking.DockPanel('b1', daCenter, 'b2');
    for var StripId in ['a1', 'b1', 'a2', 'b2'] do
      StripHost.Docking.AutoHideTo(StripId, daLeft);
    var Strip := StripHost.Docking.StripForTest(daLeft);
    var StripOrder := '';
    var StripGaps: TArray<Integer> := nil;
    for var Index := 0 to Strip.TabCount - 1 do
    begin
      StripOrder := StripOrder + Strip.TabPanelId(Index) + ' ';
      if Index > 0 then
        StripGaps := StripGaps + [Strip.TabBounds(Index).Top - Strip.TabBounds(Index - 1).Bottom];
    end;
    var StripGrouped := (Strip.TabCount = 4) and (Length(StripGaps) = 3) and
      (Copy(StripOrder, 1, 1) = Copy(Strip.TabPanelId(1), 1, 1)) and (Copy(Strip.TabPanelId(2), 1, 1) = Copy(Strip.TabPanelId(3), 1, 1));
    Check('auto-hide: groups apart on the strip', StripGrouped and (StripGaps[0] = 0) and (StripGaps[1] > 0) and (StripGaps[2] = 0),
      StripOrder + Format('%d', [Length(StripGaps)]) + if Length(StripGaps) = 3 then Format(' %d %d %d', [StripGaps[0], StripGaps[1], StripGaps[2]]) else '');
  finally
    StripHost.Free;
  end;
end;

procedure TestClosedPanel;
begin
  { desktops: a closed panel comes back with the layout saved before }
  var DesktopBefore := Shell.Desktops.DesktopText;
  Shell.RightDock.Docking.SetCollapsed('project', True);
  var Closed := Shell.RightDock.Docking.IsCollapsed('project');
  Shell.Desktops.ApplyDesktop(DesktopBefore);
  Check('desktops', (DesktopBefore <> '') and Closed and not Shell.RightDock.Docking.IsCollapsed('project'), Copy(DesktopBefore, 1, 120));
end;

procedure TestZenMode;
begin
  { View > Zen Mode: the panels and (the options) the tool bar and the status bar hidden; again: back as they were }
  var ToolsBefore := Shell.Tools.Visible;
  var LeftBefore := Shell.LeftDock.Visible;
  ExecuteCommand('view.zenMode');
  var ZenHid := Shell.Desktops.ZenOn and not Shell.LeftDock.Visible and not Shell.RightDock.Visible and not Shell.BottomDock.Visible and
    (Shell.Tools.Visible = not Shell.Options.ZenHideTools) and (Shell.Menu.Visible = not Shell.Options.ZenHideMenu);
  ExecuteCommand('view.zenMode');
  var ZenBack := not Shell.Desktops.ZenOn and (Shell.Tools.Visible = ToolsBefore) and (Shell.LeftDock.Visible = LeftBefore);
  Check('zen mode', ZenHid and ZenBack and (FindCommand('view.zenMode').Shortcut = 'Shift+Alt+Z'),
    BoolToStr(ZenHid, True) + ' ' + BoolToStr(ZenBack, True));
end;

procedure TestDragPanel;
begin
  { dock guides across the IDE's docks: the To-Do panel dragged from the bottom dock onto the left one moves
    there (and back by its menu) }
  var LeftMiddle := Shell.LeftDock.ClientToScreen(Point(Shell.LeftDock.Width div 2, Shell.LeftDock.Height div 2));
  Shell.BottomDock.Docking.SimulateDragForTest(Shell.PanelById('todo'), LeftMiddle);
  var MovedLeft := Shell.HostOfPanel('todo') = Shell.LeftDock;
  Shell.MoveDockPanel('todo', Shell.BottomDock);
  Check('dock: drag a panel to another dock', MovedLeft and (Shell.HostOfPanel('todo') = Shell.BottomDock),
    BoolToStr(MovedLeft, True));
end;

procedure TestDragTab;
begin
  { the active tab of a tabbed group dragged to the group's bottom: split off below the others (it was taken for a
    drop on itself - guides shown, nothing moved; 2026-12-07) }
  var PaletteHome := Shell.HostOfPanel('palette');
  if (PaletteHome = Shell.RightDock) and (Shell.RightDock.Docking.Layout.FindLeafOf('project') <> nil) and
    (Shell.RightDock.Docking.Layout.FindLeafOf('palette') <> Shell.RightDock.Docking.Layout.FindLeafOf('project')) then
  begin
    Shell.RightDock.Docking.Layout.RemovePanel('palette');
    Shell.RightDock.Docking.DockPanel('project', daCenter, 'palette');
  end;
  Shell.RightDock.Docking.ShowPanel('palette');
  var TabbedLeaf := Shell.RightDock.Docking.Layout.FindLeafOf('palette');
  var WasTabbed := Assigned(TabbedLeaf) and (TabbedLeaf = Shell.RightDock.Docking.Layout.FindLeafOf('project'));
  var SplitOff := False;
  if WasTabbed then
  begin
    var GroupBottom := Shell.RightDock.ClientToScreen(Point((TabbedLeaf.Rect.Left + TabbedLeaf.Rect.Right) div 2, TabbedLeaf.Rect.Bottom - 8));
    Shell.RightDock.Docking.SimulateDragForTest(Shell.PanelById('palette'), GroupBottom);
    var PaletteLeaf := Shell.RightDock.Docking.Layout.FindLeafOf('palette');
    SplitOff := Assigned(PaletteLeaf) and (PaletteLeaf <> Shell.RightDock.Docking.Layout.FindLeafOf('project')) and
      (Shell.HostOfPanel('palette') = Shell.RightDock);
    Shell.Desktops.ApplyDesktop(Shell.Desktops.DefaultDesktop);
  end;
  Check('dock: the active tab dragged out of its own group', WasTabbed and SplitOff,
    Format('tabbed %s, split %s; palette in %s, project in %s', [BoolToStr(WasTabbed, True), BoolToStr(SplitOff, True), if Assigned(PaletteHome) then PaletteHome.Name else 'none', if Assigned(Shell.HostOfPanel('project')) then Shell.HostOfPanel('project').Name else 'none']));
end;

procedure TestMoveDockPanel;
begin
  { docking: the structure panel moved to the bottom dock and back; then the layout as it was (moved back it is a tab
    over the inspector's) }
  var LayoutBefore := Shell.Desktops.DesktopText;
  Shell.MoveDockPanel('structure', Shell.BottomDock);
  var MovedDown := Shell.HostOfPanel('structure') = Shell.BottomDock;
  Shell.MoveDockPanel('structure', Shell.LeftDock);
  Check('dock: move a panel between docks', MovedDown and (Shell.HostOfPanel('structure') = Shell.LeftDock), '');
  Shell.Desktops.ApplyDesktop(LayoutBefore);
  Pump;
end;

type
  { the mouse in an open menu, from a thread of its own (the menu's loop has the main one): rests on every item that has
    items of its own, and sees that they open by themselves and close when it goes on (where they open: tests/ide/
    user_paths.py, an unattended window is not on the screen) }
  TMenuVisitor = class(TThread)
  private
    FMenuName: string;
    procedure Visit(ALevel: Integer; const APath: string);
    procedure MoveTo(ALevel, AIndex: Integer);
    function LevelIsOpen(ALevel: Integer; AOpen: Boolean): Boolean;
    function OpensUnderMouse(ALevel, AIndex: Integer): Boolean;
  protected
    procedure Execute; override;
  public
    Opened, Grey, Moves: Integer;
    Faults, GreyNames: string;
    constructor Create(const AMenuName: string);
  end;

constructor TMenuVisitor.Create(const AMenuName: string);
begin
  FMenuName := AMenuName;
  inherited Create(False);
end;

procedure TMenuVisitor.MoveTo(ALevel, AIndex: Integer);
begin
  Synchronize(procedure
    begin
      var Items := TMenuItems(OpenPopupItems(ALevel));
      if (Items = nil) or (AIndex >= Items.Count) then
        Exit;
      var Middle := Items[AIndex].Bounds.CenterPoint;
      { a hand is never quite still }
      Inc(Moves);
      PostMessage(OpenPopupWindow(ALevel), WM_MOUSEMOVE, 0, MakeLParam(Word(Middle.X + Moves mod 2), Word(Middle.Y)));
    end);
end;

{ the mouse stays on the item, trembling, until the item's own submenu is the one that is open }
function TMenuVisitor.OpensUnderMouse(ALevel, AIndex: Integer): Boolean;
begin
  Result := False;
  for var Wait := 1 to 200 do
  begin
    MoveTo(ALevel, AIndex);
    var Now := False;
    Synchronize(procedure
      begin
        var Items := TMenuItems(OpenPopupItems(ALevel));
        Now := Assigned(Items) and (AIndex < Items.Count) and (OpenPopupItems(ALevel + 1) = TObject(Items[AIndex].Items));
      end);
    if Now then
      Exit(True);
    Sleep(8);
  end;
end;

function TMenuVisitor.LevelIsOpen(ALevel: Integer; AOpen: Boolean): Boolean;
begin
  Result := False;
  for var Wait := 1 to 100 do
  begin
    var Now := False;
    Synchronize(procedure begin Now := OpenPopupWindow(ALevel) <> 0; end);
    if Now = AOpen then
      Exit(True);
    Sleep(15);
  end;
end;

procedure TMenuVisitor.Visit(ALevel: Integer; const APath: string);
begin
  var Count := 0;
  Synchronize(procedure
    begin
      var Items := TMenuItems(OpenPopupItems(ALevel));
      if Assigned(Items) then
        Count := Items.Count;
    end);
  for var Index := 0 to Count - 1 do
  begin
    var Name := '';
    var Opens := False;
    Synchronize(procedure
      begin
        var Items := TMenuItems(OpenPopupItems(ALevel));
        if (Items = nil) or (Index >= Items.Count) or not Items[Index].Visible or not Items[Index].HasChildren then
          Exit;
        Name := APath + ' > ' + PlainCaption(Items[Index].Caption);
        Opens := Items[Index].Enabled;
      end);
    if Name = '' then
      Continue;
    if not Opens then
    begin
      Inc(Grey);
      GreyNames := GreyNames + Name + '; ';
      Continue;
    end;
    if not OpensUnderMouse(ALevel, Index) then
    begin
      Faults := Faults + Name + ' does not open; ';
      Continue;
    end;
    Inc(Opened);
    Visit(ALevel + 1, Name);
    { the next one that has items is entered straight from this one; after the last, an item without: the submenu closes }
    var More := False;
    Synchronize(procedure
      begin
        var Items := TMenuItems(OpenPopupItems(ALevel));
        if Assigned(Items) then
          for var Other := Index + 1 to Items.Count - 1 do
            More := More or (Items[Other].Visible and Items[Other].Enabled and Items[Other].HasChildren);
      end);
    if More then
      Continue;
    var Plain := -1;
    Synchronize(procedure
      begin
        var Items := TMenuItems(OpenPopupItems(ALevel));
        if Assigned(Items) then
          for var Other := 0 to Items.Count - 1 do
            if Items[Other].Visible and Items[Other].Enabled and not Items[Other].HasChildren and
              not Items[Other].IsSeparator and not Items[Other].IsControl then
              Plain := Other;
      end);
    if Plain < 0 then
      Continue;
    MoveTo(ALevel, Plain);
    if not LevelIsOpen(ALevel + 1, False) then
      Faults := Faults + Name + ' stays open; ';
  end;
end;

procedure TMenuVisitor.Execute;
begin
  if LevelIsOpen(0, True) then
    Visit(0, FMenuName)
  else
    Faults := FMenuName + ' is not open';
  Synchronize(procedure begin CloseAllBarPopups; end);
end;

{ as the button does it: the window gets the press and the release }
procedure RightClickAt(const APlace: TPoint);
begin
  var Place := APlace;
  Winapi.Windows.ScreenToClient(Shell.Handle, Place);
  var Param := MakeLParam(Word(Place.X), Word(Place.Y));
  SendMessage(Shell.Handle, WM_RBUTTONDOWN, MK_RBUTTON, Param);
  SendMessage(Shell.Handle, WM_RBUTTONUP, 0, Param);
end;

{ every menu of the IDE under the mouse: the menu bar's, the designer's, the editor's, the panels', the caption bar's }
procedure TestMenus;
var
  Opened, Grey: Integer;
  Faults, GreyNames: string;

  procedure VisitMenu(const AName: string; const AOpen: TProc);
  begin
    var Visitor := autofree TMenuVisitor.Create(AName);
    AOpen();
    Visitor.WaitFor;
    Opened := Opened + Visitor.Opened;
    Grey := Grey + Visitor.Grey;
    Faults := Faults + Visitor.Faults;
    GreyNames := GreyNames + Visitor.GreyNames;
    Pump;
  end;

  procedure Judge(const AName: string);
  begin
    Check('menus: submenus open under the mouse, ' + AName, (Faults = '') and (Opened > 0),
      Format('%d opened, %d grey (%s) %s', [Opened, Grey, GreyNames, Faults]));
    Opened := 0;
    Grey := 0;
    Faults := '';
    GreyNames := '';
  end;

  procedure VisitBar;
  begin
    for var Index := 0 to Shell.Menu.Items.Count - 1 do
      VisitMenu(PlainCaption(Shell.Menu.Items[Index].Caption), procedure begin Shell.Menu.DropDown(Index); end);
  end;

begin
  Opened := 0;
  Grey := 0;
  HelloEditor;
  VisitBar;
  Judge('the menu bar over code');
  var Handled := False;
  VisitMenu('editor', procedure begin Shell.EditorContextPopup(Shell.ActiveEditor, Point(-1, -1), Handled); end);
  Judge('the editor');
  var Design := MainFormDesign;
  Shell.Tabs.ActivePage := Design.Page;
  Shell.FormDesigner.PlaceDesigns;
  Pump;
  VisitBar;
  Judge('the menu bar over a form');
  Design.Designer.Select(Design.Surface);
  var At := Design.Surface.PixelsToScreen(Point(60, 60));
  VisitMenu('form', procedure begin RightClickAt(At); end);
  Judge('the designer on the form');
  for var Index := 0 to Design.Surface.ChildCount - 1 do
    if Design.Surface.Children[Index].Owner = Design.Surface then
    begin
      Design.Designer.Select(Design.Surface.Children[Index]);
      VisitMenu(Design.Surface.Children[Index].Name, procedure
        begin
          var Control := Design.Surface.Children[Index];
          RightClickAt(Design.Surface.PixelsToScreen(Point(Round(Control.Left) + 4, Round(Control.Top) + 4)));
        end);
    end;
  Judge('the designer on a control');
  for var Panel in Shell.Panels do
    VisitMenu(Panel.PanelId, procedure begin Shell.ShowPanelMenu(Panel, At); end);
  Judge('the panels');
end;

{ the docks, the desktops and the tool bars alone (LUMI_SELFTEST_ONLY=docking) }
procedure TestDocking;
begin
  HelloEditor;
  TestDockSplitter;
  Shell.ShowBottomPanel('output');
  Pump;
  TestCompactDock(Shell.PanelById('output'));
  TestTabMenu;
  TestDesktops;
  TestToolBarCaptions;
  TestDockOptions;
  TestToolBars;
  TestLayouts;
  TestClosedPanel;
  TestZenMode;
  TestDragPanel;
  TestDragTab;
  TestMoveDockPanel;
end;

{ what another program may do: the four kinds refused here (no one to ask) unless the option allows all, also through
  another command; the option not theirs to change, nor in an exported file }
procedure TestOutsideRights;
const
  Through = 'selfTest.outside';
begin
  var Refused := function(const AId, AArgs: string; AOutside: Boolean): string
    begin
      Result := 'run';
      try
        ExecuteCommand(AId, AArgs, AOutside);
      except
        on E: Exception do
          Result := if E.Message.Contains('did not allow') or E.Message.Contains('set by the user') then 'refused' else 'run';
      end;
    end;
  var KeptRights := Shell.Options.OutsideRights;
  RegisterCommand(Through, function: string begin Result := 'Self test'; end,
    procedure(ACall: TCommandCall) begin ExecuteCommand('macros.delete', '{"name":"no such macro"}'); end);
  try
    Shell.Options.OutsideRights := 'ask';
    var Asked := '';
    for var Work in ['git.commit|{"message":"m"}', 'git.switch|{"branch":"no such branch"}', 'macros.delete|{"name":"no such macro"}',
      'desktop.delete|{"name":"no such desktop"}', 'theme.delete|{"name":"no such theme"}', 'plugin.load|{"path":"no such.dll"}',
      'packages.install|{"path":"no such.fpl"}', Through + '|', 'options.set|{"key":"outsideRights","value":"allow"}'] do
    begin
      var Parts := Work.Split(['|']);
      Asked := Asked + Refused(Parts[0], Parts[1], True) + ' ';
    end;
    Check('outside programs: asked first', Asked = 'refused refused refused refused refused refused refused refused refused ', Asked);
    Check('outside programs: the IDE itself is not asked', Refused(Through, '', False) + ' ' +
      Refused('macros.delete', '{"name":"no such macro"}', False) + ' ' + Refused('ide.state', '', True) = 'run run run', '');
    Shell.Options.OutsideRights := 'allow';
    Check('outside programs: allowed', Refused('macros.delete', '{"name":"no such macro"}', True) + ' ' + Refused(Through, '', True) +
      ' ' + Refused('options.set', '{"key":"outsideRights","value":"ask"}', True) = 'run run refused', '');
    var Read := TIdeOptions.FromJson(Shell.Options.ToJson).OutsideRights + ' ' + TIdeOptions.FromJson('{"outsideRights":"x"}').OutsideRights;
    var ExportFile := TPath.Combine(TPath.GetTempPath, 'lumi-outside-' + IntToStr(GetCurrentProcessId) + '.json');
    Shell.Settings.ExportSettings(ExportFile);
    var Exported := TFile.ReadAllText(ExportFile, TEncoding.UTF8).Contains('outsideRights');
    System.SysUtils.DeleteFile(ExportFile);
    Check('outside programs: the option', (Read = 'allow ask') and not Exported, Read + ' ' + BoolToStr(Exported, True));
  finally
    UnregisterCommand(Through);
    Shell.Options.OutsideRights := KeptRights;
  end;
end;

{ an open file changed by another program: read again, or left alone when the editor has changes }
procedure TestFileSync;
begin
  var Folder := TPath.Combine(TPath.GetTempPath, 'lumi-sync-' + IntToStr(GetCurrentProcessId));
  ForceDirectories(Folder);
  var FileName := TPath.Combine(Folder, 'SyncCheck.pas');
  var Before := 'one'#13#10'two'#13#10'three'#13#10'four'#13#10'five'#13#10;
  TFile.WriteAllText(FileName, Before, TEncoding.UTF8);
  var Editor := Shell.OpenFile(FileName);
  var OnScreen := function: string begin Result := Editor.Text.Replace(#13#10, #10).TrimRight([#10]); end;

  { every place a change can be: the text as on disk, not marked as changed, and one undo away }
  var Failed := '';
  for var After in ['zero|one|two|three|four|five', 'two|three|four|five', 'one|two|2a|2b|three|four|five', 'one|five',
    'one|two|three|four|five|six', 'one|two|three|four', 'x', 'other|lines|only', 'one|two|three|four|five', '',
    'one|two|three|four|five'] do
  begin
    var Shown := OnScreen();
    TFile.WriteAllText(FileName, After.Replace('|', #13#10) + #13#10, TEncoding.UTF8);
    Shell.FileSync.CheckFiles;
    var Wanted := After.Replace('|', #10);
    if (OnScreen() <> Wanted) or Editor.Modified then
      Failed := Failed + Format('[%s: %s %s] ', [After, OnScreen().Replace(#10, '|'), BoolToStr(Editor.Modified, True)]);
    Editor.DoUndo;
    if OnScreen() <> Shown then
      Failed := Failed + Format('[undo %s: %s] ', [After, OnScreen().Replace(#10, '|')]);
    Editor.DoRedo;
    Editor.Modified := False;
  end;
  Editor.TextPosition := GetPosition(2, 3);
  TFile.WriteAllText(FileName, 'zero'#13#10 + Before, TEncoding.UTF8);
  Shell.FileSync.CheckFiles;
  Shell.FileSync.Notify;
  var Caret := Editor.TextPosition;
  Check('outside change: read again', (Failed = '') and (Caret.Line = 4) and (Caret.Char = 2) and
    Shell.FileSync.LastNotice.Contains('SyncCheck.pas'), Format('%scaret %d of %d %s', [Failed, Caret.Line, Editor.Lines.Count, Shell.FileSync.LastNotice]));

  { the editor has a change too: both stay, and saving does not write over the other program's text }
  Editor.Lines.Add('mine');
  Editor.Modified := True;
  TFile.WriteAllText(FileName, 'theirs'#13#10, TEncoding.UTF8);
  Shell.FileSync.CheckFiles;
  Shell.FileSync.Notify;
  var Kept := Editor.Text.Contains('mine') and Editor.Modified;
  var Refused := False;
  try
    Shell.SaveActive;
  except
    on E: EAbort do
      Refused := True;
  end;
  var OnDisk := TFile.ReadAllText(FileName, TEncoding.UTF8);
  Check('outside change: not saved over', Kept and Refused and (Trim(OnDisk) = 'theirs'),
    Format('kept %s, refused %s, disk "%s"', [BoolToStr(Kept, True), BoolToStr(Refused, True), Trim(OnDisk)]));
  { written with what the editor shows: nothing left to ask, and saving goes on }
  TFile.WriteAllText(FileName, Editor.Text, TEncoding.UTF8);
  Shell.FileSync.CheckFiles;
  var Settled := not Editor.Modified;
  Editor.Lines.Add('more');
  Editor.Modified := True;
  Shell.SaveActive;
  Check('outside change: settled', Settled and TFile.ReadAllText(FileName, TEncoding.UTF8).Contains('more'), BoolToStr(Settled, True));
  Shell.CloseActive;
  TDirectory.Delete(Folder, True);
end;

{ commits git has rules of its own for, a file in Windows' code page, and a pull and a push }
procedure TestGitRules(const AProject: string);
begin
  var Said: string;
  var Git := function(const AArguments: array of string): string
    begin
      RunToEnd('git', AArguments, Result, AProject, True);
      Result := Trim(Result);
    end;
  var Notes := TPath.Combine(AProject, 'Notes.txt');
  var Moved := TPath.Combine(AProject, 'Moved notes.txt');
  var Korean := TPath.Combine(AProject, 'Korean.txt');
  TFile.WriteAllText(Notes, 'a'#10'b'#10'c'#10'd'#10'e'#10'f'#10'g'#10'h'#10);
  { "hangul" in code page 949 }
  TFile.WriteAllBytes(Korean, [$C7, $D1, $B1, $DB, 10]);
  Shell.Git.GitRefresh;
  Shell.Git.GitCommit('notes');

  Git(['mv', 'Notes.txt', 'Moved notes.txt']);
  Shell.Git.GitRefresh;
  var Renamed := Shell.Git.GitCommit('renamed');
  var Tree := Git(['ls-tree', '--name-only', 'HEAD']);
  Check('git: a renamed file', Renamed and Tree.Contains('Moved notes.txt') and not (#10 + Tree).Contains(#10'Notes.txt') and
    (Shell.Git.GitPaths = nil), Shell.Git.GitError + ' ' + Tree.Replace(#10, ' '));

  { staged in part outside: only that part }
  TFile.WriteAllText(Moved, 'A'#10'b'#10'c'#10'd'#10'e'#10'f'#10'g'#10'h'#10);
  Git(['add', '.']);
  TFile.WriteAllText(Moved, 'A'#10'b'#10'c'#10'd'#10'e'#10'f'#10'g'#10'H'#10);
  Shell.Git.GitRefresh;
  var PartDone := Shell.Git.GitCommit('a part');
  var Part := Git(['show', 'HEAD:Moved notes.txt']);
  Check('git: a file staged in part', PartDone and Part.StartsWith('A') and Part.EndsWith('h') and (Length(Shell.Git.GitPaths) = 1),
    Shell.Git.GitError + ' ' + Part.Replace(#10, ' '));
  Shell.Git.GitCommit('the rest');

  { a staged deletion, a cleared box that stays cleared }
  Git(['rm', '-q', 'Korean.txt']);
  TFile.WriteAllText(Moved, 'A'#10'b'#10);
  Shell.Git.GitRefresh;
  for var Index := 0 to High(Shell.Git.GitPaths) do
    Shell.Git.GitList.Items[Index].Checked := not Shell.Git.GitPaths[Index].EndsWith('Moved notes.txt');
  Shell.Git.GitRefresh;
  var Chosen := Shell.Git.GitCommit('without the notes');
  Check('git: only the checked files', Chosen and (Length(Shell.Git.GitPaths) = 1) and
    Shell.Git.GitPaths[0].EndsWith('Moved notes.txt'), Shell.Git.GitError + ' ' + string.Join(' ', Shell.Git.GitPaths));
  Shell.Git.GitList.Items[0].Checked := True;
  Shell.Git.GitCommit('the notes');

  TFile.WriteAllBytes(Korean, [$C7, $D1, $B1, $DB, 10, $C7, $D1, 10]);
  Shell.Git.GitRun(['diff', '--no-index', '--', 'NUL', 'Korean.txt'], Said);
  Check('git: a diff in code page 949', (GetACP <> 949) or Said.Contains(#$D55C#$AE00), Said);
  Shell.Git.GitRefresh;
  Shell.Git.GitCommit('korean');

  { a merge with a conflict: not committed while git's marks are there, then whole }
  var Main := Git(['branch', '--show-current']);
  Git(['switch', '-c', 'side']);
  TFile.WriteAllText(Moved, 'side'#10);
  Git(['commit', '-qam', 'side']);
  Git(['switch', Main]);
  TFile.WriteAllText(Moved, 'main'#10);
  Git(['commit', '-qam', 'main']);
  Git(['merge', 'side']);
  Shell.Git.GitRefresh;
  var Early := Shell.Git.GitCommit('too early');
  var EarlyError := Shell.Git.GitError;
  TFile.WriteAllText(Moved, 'both'#10);
  Shell.Git.GitRefresh;
  var Merged := Shell.Git.GitCommit('merged');
  var Parents := Git(['show', '-s', '--format=%P', 'HEAD']);
  Check('git: a merge committed', not Early and EarlyError.Contains('Moved notes.txt') and Merged and Parents.Contains(' '),
    EarlyError + ' / ' + Shell.Git.GitError + ' / ' + Parents);

  { an open file changed by a switch }
  var Editor := Shell.OpenFile(Moved);
  Shell.Git.GitSwitch('side');
  var OnSide := Trim(Editor.Text);
  Shell.Git.GitSwitch(Main);
  Check('git: a switch reads the open files again', (OnSide = 'side') and (Trim(Editor.Text) = 'both') and
    not Shell.Git.GitSwitch('-f'), OnSide + ' ' + Trim(Editor.Text));
  Shell.CloseActive;

  { push and pull in the background, with a repository beside the project }
  var Remote := AProject + '-remote.git';
  Git(['init', '-q', '--bare', Remote]);
  Git(['remote', 'add', 'origin', Remote]);
  Git(['push', '-q', '-u', 'origin', Main]);
  TFile.WriteAllText(Moved, 'pushed'#10);
  Git(['commit', '-qam', 'pushed']);
  Shell.Git.GitRefresh;
  var WaitForGit := procedure
    begin
      var Deadline := GetTickCount64 + 30000;
      while Shell.Git.GitBusy and (GetTickCount64 < Deadline) do
      begin
        Application.ProcessMessages;
        CheckSynchronize(10);
      end;
    end;
  Shell.Git.GitPullPush(True);
  var WentOn := Shell.Git.GitBusy;
  WaitForGit();
  var Head := Git(['rev-parse', 'HEAD']);
  var Pushed := Git(['-C', Remote, 'rev-parse', Main]) = Head;
  Git(['reset', '-q', '--hard', 'HEAD~1']);
  Shell.Git.GitPullPush(False);
  WaitForGit();
  Check('git: push and pull', WentOn and Pushed and (Git(['rev-parse', 'HEAD']) = Head) and
    (TFile.ReadAllText(Moved).Trim = 'pushed'), Format('%s %s %s', [BoolToStr(WentOn, True), BoolToStr(Pushed, True), Shell.Git.GitError]));

  Git(['remote', 'remove', 'origin']);
  RunToEnd('cmd', ['/c', 'rd', '/s', '/q', Remote], Said);
  Check('git: no credentials in the log', WithoutCredentials('fatal: https://me:secret@host.test/a.git') = 'fatal: https://***@host.test/a.git',
    WithoutCredentials('fatal: https://me:secret@host.test/a.git'));
  { the project as it was }
  TFile.Delete(Moved);
  TFile.Delete(Korean);
  Shell.Git.GitRefresh;
  Shell.Git.GitCommit('cleaned');
end;

procedure TestGit;
begin
  TestFileSync;
  TestOutsideRights;
  var Project := ExcludeTrailingPathDelimiter(Shell.FFolder);
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { git: the test project made a repository - its files new, then committed (a local identity, nothing of the user's) }
  var GitOutput: string;
  RunToEnd('git', ['-C', Project, 'init', '-q'], GitOutput);
  RunToEnd('git', ['-C', Project, 'config', 'user.name', 'lumi'], GitOutput);
  RunToEnd('git', ['-C', Project, 'config', 'user.email', 'lumi@localhost'], GitOutput);
  Shell.Git.GitRefresh;
  var NewFiles := Length(Shell.Git.GitPaths);
  var Committed := Shell.Git.GitCommit('first');
  Check('git: status and commit', (NewFiles > 0) and Committed and (Length(Shell.Git.GitPaths) = 0) and (Shell.Git.GitBranch <> ''),
    Format('new %d, committed %s, left %d, branch "%s"', [NewFiles, BoolToStr(Committed, True), Length(Shell.Git.GitPaths), Shell.Git.GitBranch]) + ' ' + Copy(Shell.Git.GitError, 1, 300));
  { a line added after the commit and saved: only it is marked in the margin }
  var MarginEditor := Shell.EditorForFile(MainFile);
  var MarkedRight := False;
  var MarginMarks := '';
  if Assigned(MarginEditor) then
  begin
    MarginEditor.Lines.Add('// changed');
    MarginEditor.SaveToFile(MainFile);
    Shell.Git.GitRefresh;
    var Last := MarginEditor.Lines.Count - 1;
    MarkedRight := (MarginEditor.Lines.LineState[Last] = lsModified) and (MarginEditor.Lines.LineState[0] = lsNone);
    { the changed line on the scroll bar too }
    var OverviewHasIt := False;
    for var Mark in MarginEditor.OverviewMarks do
    begin
      { at the first line of the changed run that ends with it }
      var RunStart := Last;
      while (RunStart > 0) and (MarginEditor.Lines.LineState[RunStart - 1] <> lsNone) do
        Dec(RunStart);
      OverviewHasIt := OverviewHasIt or (Mark.Line = RunStart);
      MarginMarks := MarginMarks + IntToStr(Mark.Line) + ' ';
    end;
    MarginMarks := MarginMarks + '/ last ' + IntToStr(Last);
    MarkedRight := MarkedRight and OverviewHasIt;
    MarginEditor.Lines.Delete(Last);
    MarginEditor.SaveToFile(MainFile);
    Shell.Git.GitRefresh;
  end;
  Check('git: changed lines in the margin', MarkedRight, 'editor ' + BoolToStr(Assigned(MarginEditor), True) + ' ' + MarginMarks);
  { blame: the first line of the committed unit has the test's commit }
  var Blamed := Shell.Git.GitBlameLine(MainFile, 1);
  Check('git: blame a line', Blamed.Contains('lumi') and Blamed.EndsWith('first'), Blamed);
  { history: the commit, of the repository and of the main file; its changes in a diff tab }
  Shell.Git.RefreshGitHistory;
  var AllHistory := Shell.Git.GitHistoryList.Items.Count;
  var FirstRow := if AllHistory > 0 then Shell.Git.GitHistoryList.Items[0].Caption else '';
  Shell.Git.RefreshGitHistory(MainFile);
  var FileHistory := Shell.Git.GitHistoryList.Items.Count;
  Shell.Git.GitShowCommit(0);
  var CommitTab := Assigned(Shell.Tabs.ActivePage) and Shell.Tabs.ActivePage.Hint.EndsWith('.diff');
  if CommitTab then
    Shell.CloseActive;
  Check('git: history', (AllHistory = 1) and (FileHistory = 1) and FirstRow.EndsWith('first') and FirstRow.Contains('lumi') and CommitTab,
    Format('%d %d %s', [AllHistory, FileHistory, FirstRow]));
  { branches: a new one made and switched to, then back }
  var BranchBefore := Trim(Shell.Git.GitBranch.Split([' ', '['])[0]);
  var MadeBranch := Shell.Git.GitSwitch('menu-test', True);
  var OnNew := Shell.Git.GitBranch.StartsWith('menu-test');
  var Listed := string.Join(',', Shell.Git.GitBranches);
  var SwitchedBack := Shell.Git.GitSwitch(BranchBefore);
  Check('git: branches', MadeBranch and OnNew and Listed.Contains('menu-test') and SwitchedBack and
    Shell.Git.GitBranch.StartsWith(BranchBefore), Format('%s -> %s (%s) %s', [BranchBefore, Shell.Git.GitBranch, Listed,
    Shell.Git.GitError]));
  TestGitRules(Project);
end;

procedure TestFormInheritance;
begin
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { visual form inheritance: an event whose handler is the ancestor form's, double clicked - the form's own handler
    of that name, beginning with inherited; }
  var VfiFolder := TPath.Combine(ExtractFilePath(MainFile), 'vfi-check');
  ForceDirectories(VfiFolder);
  var VfiStage := 'files';
  try
    TFile.WriteAllText(TPath.Combine(VfiFolder, 'VfiBase.form'), 'format 1' + #10#10 + 'form VfiBase: TVfiBaseForm {' + #10 +
      '  OkButton: TButton {' + #10 + '    Bounds = (16, 16, 96, 32)' + #10 + '    OnClick = OkButtonClick' + #10 + '  }' + #10 +
      '}' + #10, TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(VfiFolder, 'VfiChild.form'), 'format 1' + #10#10 +
      'form VfiChild: TVfiChildForm extends TVfiBaseForm {' + #10 + '}' + #10, TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(VfiFolder, 'VfiChild.pas'), 'unit VfiChild;' + #10#10 + 'interface' + #10#10 +
      'uses' + #10 + '  VfiBase;' + #10#10 + 'type' + #10 + '  TVfiChildForm = class(TVfiBaseForm)' + #10 + '  private' + #10 +
      '  public' + #10 + '  end;' + #10#10 + 'implementation' + #10#10 + 'end.' + #10, TEncoding.UTF8);
    VfiStage := 'open';
    Shell.OpenFile(TPath.Combine(VfiFolder, 'VfiChild.form'));
    Pump;
    var VfiDesign: TDesign := nil;
    for var Open in Shell.FormDesigner.Designs do
      if SameText(ExtractFileName(Open.FileName), 'VfiChild.form') then
        VfiDesign := Open;
    var VfiButton := if Assigned(VfiDesign) then VfiDesign.Designed.Root.FindComponent('OkButton') else nil;
    VfiStage := 'handler';
    if Assigned(VfiButton) then
      Shell.CreateEventHandler(VfiDesign, VfiButton, 'OnClick');
    var VfiUnit := Shell.UnitText(TPath.Combine(VfiFolder, 'VfiChild.pas')).Replace(#13, '');
    var VfiSaved := if Assigned(VfiDesign) then VfiDesign.Designer.Save else '';
    Check('visual form inheritance: the ancestor''s handler', Assigned(VfiButton) and
      VfiUnit.Contains('procedure TVfiChildForm.OkButtonClick(Sender: TObject);' + #10 + 'begin' + #10 + '  inherited;' + #10 +
      '  ' + #10 + 'end;') and not VfiSaved.Contains('OnClick'), VfiUnit.Replace(#10, ' / '));
    VfiStage := 'close';
    { the unit's tab (the design on it) and any other of the folder's }
    for var Index := Shell.Tabs.PageCount - 1 downto 0 do
      if (Index < Shell.Tabs.PageCount) and Shell.Tabs.Pages[Index].Hint.Contains('vfi-check') then
      begin
        Shell.Tabs.ActivePage := Shell.Tabs.Pages[Index];
        Shell.CloseActive;
      end;
  except
    on E: Exception do
      Check('visual form inheritance: the ancestor''s handler', False, VfiStage + ': ' + E.ClassName + ': ' + E.Message);
  end;
end;

procedure TestNewDataModule;
begin
  var Project := ExcludeTrailingPathDelimiter(Shell.FFolder);
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { File > New > Data Module: a TDataModule unit and its form file, in the designer - a timer goes on it, a
    button does not; the project still checks (the data module's file against its class) }
  ExecuteCommand('file.new.dataModule');
  var ModuleDesign := Shell.FormDesigner.ActiveDesign;
  var ModuleUnitText := if Assigned(ModuleDesign) then
    TFile.ReadAllText(ChangeFileExt(ModuleDesign.FileName, '.pas'), TEncoding.UTF8) else '';
  var ModuleComponents := -1;
  var ModuleIsData := Assigned(ModuleDesign) and ModuleDesign.IsDataModule and
    ModuleDesign.Designed.FormClassName.StartsWith('TDataModule') and
    ModuleUnitText.Contains('  ' + ModuleDesign.Designed.FormClassName + ' = class(TDataModule)');
  var ModuleTimer := False;
  if Assigned(ModuleDesign) then
  begin
    var ComponentsBefore := ModuleDesign.Surface.ComponentCount;
    Shell.Palette.SetFavorite(Vcl.Buttons.TButton, True);
    var ModulePaletteNames := string.Join(',', Shell.Palette.VisibleNames);
    Shell.Palette.Filter := 'Button';
    var ModuleFilter := string.Join(',', Shell.Palette.VisibleNames);
    Shell.Palette.Filter := '';
    Shell.Palette.SetFavorite(Vcl.Buttons.TButton, False);
    Check('palette shows nonvisual components only in data modules', Shell.Palette.Enabled and
      Shell.PaletteFilter.Enabled and Shell.Palette.NonVisualOnly and ModulePaletteNames.Contains('TTimer') and
      ModulePaletteNames.Contains('TQuery') and not ModulePaletteNames.Contains('TButton') and (ModuleFilter = ''),
      ModulePaletteNames);
    Shell.FormDesigner.PalettePlace(nil, Vcl.Buttons.TButton);
    var AfterButton := ModuleDesign.Surface.ComponentCount;
    Shell.FormDesigner.PalettePlace(nil, Vcl.Timers.TTimer);
    ModuleTimer := ModuleDesign.Surface.ComponentCount = AfterButton + 1;
    ModuleComponents := AfterButton - ComponentsBefore;
    { the find bar: typed text selects by name or Description, Enter the next, Esc clears; designer.find the same }
    var QueryName := ExecuteCommand('designer.add', '{"class":"TQuery","x":40,"y":40}').Trim(['"']);
    var TableName := ExecuteCommand('designer.add', '{"class":"TTable","x":120,"y":40}').Trim(['"']);
    ExecuteCommand('designer.setProperty', '{"component":"' + QueryName + '","property":"Description","value":"월별 매출 집계"}');
    ExecuteCommand('designer.setProperty', '{"component":"' + TableName + '","property":"Description","value":"고객 원장"}');
    var SelectedName := function: string
      begin
        var Chosen := ModuleDesign.Designer.Selected;
        Result := if Chosen is TComponentTile then TComponentTile(Chosen).Component.Name else '';
      end;
    Pump;
    ModuleDesign.FindEdit.SetFocus;
    TypeKeys('원장');
    Pump;
    var ByText := SelectedName();
    var ByTextStatus := ModuleDesign.FindStatus.Caption;
    { the match is emphasized, the others faint; cleared, all plain again }
    var TableTile := ModuleDesign.Designer.TileOf(ModuleDesign.Surface.FindComponent(TableName));
    var QueryTile := ModuleDesign.Designer.TileOf(ModuleDesign.Surface.FindComponent(QueryName));
    var Marked := TableTile.Matched and not TableTile.Dimmed and QueryTile.Dimmed and not QueryTile.Matched;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'module-marked.bmp');
    SendMessage(Shell.Handle, WM_KEYDOWN, VK_ESCAPE, 1);
    var FindCleared := (ModuleDesign.FindEdit.Text = '') and (ModuleDesign.FindStatus.Caption = '') and Marked and
      not TableTile.Dimmed and not QueryTile.Dimmed and not TableTile.Matched;
    TypeKeys('1');
    Pump;
    var First := SelectedName();
    var FirstStatus := ModuleDesign.FindStatus.Caption;
    SendMessage(Shell.Handle, WM_KEYDOWN, VK_RETURN, 1);
    Pump;
    var Second := SelectedName();
    var SecondStatus := ModuleDesign.FindStatus.Caption;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'module-find.bmp');
    var Answered := ExecuteCommand('designer.find', '{"text":"매출"}');
    Check('data module find', (ByText = TableName) and (ByTextStatus = '1 / 1') and FindCleared and (FirstStatus = '1 / 3') and
      (SecondStatus = '2 / 3') and (First <> '') and (Second <> '') and (First <> Second) and
      Answered.Contains('"name":"' + QueryName + '"') and not Answered.Contains(TableName),
      Format('%s %s, cleared %s, %s %s -> %s %s, %s', [ByText, ByTextStatus, BoolToStr(FindCleared, True), First, FirstStatus,
      Second, SecondStatus, Answered]));
    var Step := 'start';
    var BaseName := '';
    try
    { a query's data previewed at design time: an empty file is an empty SQLite database; only reading SQL }
    TFile.WriteAllText(TPath.Combine(Project, 'preview.db'), '');
    Step := 'add';
    BaseName := ExecuteCommand('designer.add', '{"class":"TDatabase","x":200,"y":40}').Trim(['"']);
    var SetQuery := function(const AProperty, AValue: string): string
      begin
        Result := ExecuteCommand('designer.setProperty', '{"component":"' + QueryName + '","property":"' + AProperty +
          '","value":"' + AValue + '"}');
      end;
    var Previewed := function(const AArgs: string): string
      begin
        try
          Result := ExecuteCommand('designer.previewData', '{"component":"' + QueryName + '"' + AArgs + '}');
        except
          on Failure: Exception do
            Result := 'error: ' + Failure.Message;
        end;
      end;
    SetQuery('Database', BaseName);
    SetQuery('SQL', 'with recursive n(x) as (select 1 union all select x + 1 from n where x < :upto) ' +
      'select x, ''row'' || x as label from n;');
    Step := 'preview';
    var NoName := Previewed('');
    ExecuteCommand('designer.setProperty', '{"component":"' + BaseName + '","property":"DatabaseName","value":"preview.db"}');
    var Rows := Previewed(',"params":"upto=120","rows":3').Replace(' ', '').Replace(#13, '').Replace(#10, '');
    var AllRows := Previewed(',"params":"upto=2"').Replace(' ', '').Replace(#13, '').Replace(#10, '');
    { the dialog, from the editor's verb: shown, then closed }
    Step := 'dialog';
    ModuleDesign.Designer.SelectComponent(ModuleDesign.Surface.FindComponent(QueryName));
    var Verbs := Shell.FormDesigner.DesignVerbs(ModuleDesign);
    var Closer := autofree TDialogCloser.Create(nil);
    Closer.Title := '데이터 미리보기 - ' + QueryName;
    Closer.Picture := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'preview.bmp';
    var CloseTimer := autofree Vcl.Timers.TTimer.Create(nil);
    CloseTimer.Interval := 100;
    CloseTimer.OnTimer := Closer.Tick;
    var PreviewEditor := GetComponentEditor(ModuleDesign.Surface.FindComponent(QueryName), ModuleDesign.Designer);
    try
      { the preview is the verb before the data set's two (the screen wizard, the field list) }
      PreviewEditor.ExecuteVerb(PreviewEditor.GetVerbCount - 3);
    finally
      PreviewEditor.Free;
    end;
    Step := 'refused';
    var DialogCaption := Closer.Caption;
    var Refused := '';
    for var Statement in ['delete from n', 'select 1; drop table n', 'with d as (delete from n returning 1) select * from d',
      'pragma user_version = 7', 'select * into copy from n'] do
    begin
      SetQuery('SQL', Statement);
      var Answer := Previewed('');
      if not Answer.StartsWith('error: ') then
        Refused := Refused + ' ran: ' + Statement;
    end;
    SetQuery('SQL', 'select ''delete; drop'' as text -- update');
    var Quoted := Previewed('');
    Check('query data preview', (Length(Verbs) = 5) and NoName.StartsWith('error: ') and Rows.Contains('"columns":["x","label"]') and
      Rows.Contains('["1","row1"],["2","row2"],["3","row3"]') and not Rows.Contains('row4') and Rows.Contains('"more":true') and
      AllRows.Contains('"more":false') and DialogCaption.Contains(QueryName) and (Refused = '') and
      Quoted.Contains('delete; drop') and (Length(TFile.ReadAllBytes(TPath.Combine(Project, 'preview.db'))) = 0) and
      not FileExists(TPath.Combine(Project, 'preview.db-wal')),
      Format('verbs %d, no name %s, %s / %s, dialog %s,%s quoted %s', [Length(Verbs), NoName, Rows, AllRows, DialogCaption,
      Refused, Quoted]));
    Step := 'SQL editor';
    var Editors := 0;
    var Highlighted := 0;
    var UnderlineTabs := False;
    var Refreshed := False;
    var ResultsOnRun := False;
    var SqlResized := False;
    var SqlCloser := autofree TDialogCloser.Create(nil);
    SqlCloser.Title := 'SQL 편집 - ' + QueryName;
    SqlCloser.Picture := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'query-sql.bmp';
    SqlCloser.Inspect := procedure(AForm: Vcl.Base.Forms.TForm)
      begin
        var SelectEditor: TSQLEditor := nil;
        var ResultsGrid: Vcl.Grid.TGrid := nil;
        var Splitter: Vcl.Splitter.TSplitter := nil;
        var SqlPages: TPageControl := nil;
        var RunTool: TToolItem := nil;
        for var Index := 0 to AForm.ComponentCount - 1 do
        begin
          var Component := AForm.Components[Index];
          if Component is TSQLEditor then
          begin
            Inc(Editors);
            var SqlEditor := TSQLEditor(Component);
            if SelectEditor = nil then
              SelectEditor := SqlEditor;
            if SqlEditor.Highlighter.Loaded and (SqlEditor.Dialect = sdSQLite) and SqlEditor.CompletionProposal.Active and
              (SqlEditor.Fonts.Text.Name = 'D2Coding') then
              Inc(Highlighted);
          end
          else if Component is TPageControl then
          begin
            SqlPages := TPageControl(Component);
            UnderlineTabs := (SqlPages.TabStyle = tsLine) and (SqlPages.PageCount = 4) and
              (SqlPages.ActivePage = SqlPages.Pages[0]);
          end
          else if Component is TToolBar then
          begin
            Step := 'SQL toolbar';
            var SqlToolbar := TToolBar(Component);
            for var ToolIndex := 0 to SqlToolbar.Items.Count - 1 do
            begin
              var Tool := SqlToolbar.Items[ToolIndex];
              if Tool.Caption = '스키마 새로고침' then
                Tool.OnExecute()
              else if Tool.IconName = 'play' then
                RunTool := Tool
              else if Pos('테이블 및 뷰 0개', Tool.Caption) > 0 then
                Refreshed := True;
            end;
          end
          else if Component is Vcl.Grid.TGrid then
            ResultsGrid := Vcl.Grid.TGrid(Component)
          else if Component is Vcl.Splitter.TSplitter then
            Splitter := Vcl.Splitter.TSplitter(Component);
        end;
        if Assigned(SelectEditor) and Assigned(ResultsGrid) and Assigned(RunTool) and Assigned(SqlPages) and
          Assigned(Splitter) and not ResultsGrid.Visible and not Splitter.Visible then
        begin
          Step := 'SQL run';
          SelectEditor.Text := 'select 1 as answer';
          RunTool.OnExecute();
          ResultsOnRun := ResultsGrid.Visible and (ResultsGrid.RowCount = 1) and (ResultsGrid.Cells[0, 0] = '1');
          var GridWidth := ResultsGrid.Width;
          var PageHeight := SqlPages.Height;
          Step := 'SQL resize';
          AForm.Width := AForm.Width + 100;
          AForm.Height := AForm.Height + 96;
          SqlResized := Splitter.Visible and (Splitter.LinkedControl = ResultsGrid) and
            (SqlPages.Height > PageHeight) and (ResultsGrid.Width > GridWidth) and
            (SqlPages.Top + SqlPages.Height = Splitter.Top) and (Splitter.Top + Splitter.Height = ResultsGrid.Top);
          var EditorHeight := SqlPages.Height;
          Step := 'SQL split';
          ResultsGrid.Height := ResultsGrid.Height + 25;
          Splitter.OnMoved(Splitter);
          SqlResized := SqlResized and (SqlPages.Height < EditorHeight);
        end;
        Step := 'SQL close';
      end;
    var SqlTimer := autofree Vcl.Timers.TTimer.Create(nil);
    SqlTimer.Interval := 100;
    SqlTimer.OnTimer := SqlCloser.Tick;
    var SqlComponentEditor := GetComponentEditor(ModuleDesign.Surface.FindComponent(QueryName), ModuleDesign.Designer);
    try
      SqlComponentEditor.ExecuteVerb(0);
    finally
      SqlComponentEditor.Free;
    end;
    Check('query SQL editor', (Editors = 4) and (Highlighted = 4) and UnderlineTabs and Refreshed and ResultsOnRun and SqlResized,
      Format('editors %d, dialect, highlighter and font %d, tabs %s, schema refresh %s, results on run %s, resize %s',
        [Editors, Highlighted, BoolToStr(UnderlineTabs, True), BoolToStr(Refreshed, True), BoolToStr(ResultsOnRun, True),
         BoolToStr(SqlResized, True)]));
    Step := 'database editor';
    var DatabaseControls := False;
    var DatabaseTested := False;
    var DriverDefaults := False;
    var DbCloser := autofree TDialogCloser.Create(nil);
    DbCloser.Title := '데이터베이스 연결 - ' + BaseName;
    DbCloser.Picture := ExtractFilePath(ExpandFileName(ParamStr(1))) + 'database-connection.bmp';
    DbCloser.Inspect := procedure(AForm: Vcl.Base.Forms.TForm)
      begin
        var TabsSeen := False;
        var MaskedPassword := False;
        var Driver: TComboBox := nil;
        var Options: TValueListEditor := nil;
        var DbPages: TPageControl := nil;
        for var I := 0 to AForm.ComponentCount - 1 do
        begin
          var Control := AForm.Components[I];
          if Control is TPageControl then
          begin
            DbPages := TPageControl(Control);
            TabsSeen := DbPages.PageCount = 3;
          end
          else if (Control is TEdit) and (TEdit(Control).PasswordChar <> #0) then
            MaskedPassword := True
          else if (Control is TComboBox) and (TComboBox(Control).Items.IndexOf('PostgreSQL') >= 0) then
            Driver := TComboBox(Control)
          else if Control is TValueListEditor then
            Options := TValueListEditor(Control)
          else if (Control is Vcl.Buttons.TButton) and (Vcl.Buttons.TButton(Control).Caption = '연결 테스트') then
            Vcl.Buttons.TButton(Control).OnClick(Control);
        end;
        DatabaseControls := TabsSeen and MaskedPassword and Assigned(Driver) and Assigned(Options);
        for var I := 0 to AForm.ComponentCount - 1 do
          if (AForm.Components[I] is Vcl.Labels.TLabel) and
            (Vcl.Labels.TLabel(AForm.Components[I]).Caption = '연결에 성공했습니다.') then
            DatabaseTested := True;
        if DatabaseControls then
        begin
          DriverDefaults := (Options.Items.Count = 3) and (Options.Items[0].Key = 'mode') and
            (Options.Items[0].Value = 'rwc') and (Options.Items[1].Key = 'cache') and
            (Options.Items[2].Key = 'CreateDatabase') and (Options.Items[2].Value = 'false');
          Driver.ItemIndex := Driver.Items.IndexOf('PostgreSQL');
          Driver.OnChange(Driver);
          DriverDefaults := DriverDefaults and (Options.Items.Count = 6) and
            (Options.Items[0].Key = 'sslmode') and (Options.Items[0].Value = 'prefer');
          Options.Items[0].Value := 'require';
          Driver.ItemIndex := Driver.Items.IndexOf('MySQL');
          Driver.OnChange(Driver);
          DriverDefaults := DriverDefaults and (Options.Items.Count = 3) and (Options.Items[0].Key = 'sslmode') and
            (Options.Items[0].Value = 'verify-full') and (Options.Items[1].Key = 'sslca');
          Driver.ItemIndex := Driver.Items.IndexOf('PostgreSQL');
          Driver.OnChange(Driver);
          DriverDefaults := DriverDefaults and (Options.Items.Count = 6) and (Options.Items[0].Value = 'require');
          Driver.ItemIndex := Driver.Items.IndexOf('SQLite');
          Driver.OnChange(Driver);
          DbPages.ActivePage := DbPages.Pages[1];
          AForm.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'database-options.bmp');
        end;
      end;
    var DbTimer := autofree Vcl.Timers.TTimer.Create(nil);
    DbTimer.Interval := 100;
    DbTimer.OnTimer := DbCloser.Tick;
    var DbComponent := ModuleDesign.Surface.FindComponent(BaseName);
    var DbEditor := GetComponentEditor(DbComponent, ModuleDesign.Designer);
    try
      DbEditor.Edit;
    finally
      DbEditor.Free;
    end;
    Check('database connection editor', DatabaseControls and DatabaseTested and DriverDefaults and
      (GetOrdProp(DbComponent, 'Connected') = 0),
      Format('controls %s, tested %s, driver defaults %s', [BoolToStr(DatabaseControls, True),
        BoolToStr(DatabaseTested, True), BoolToStr(DriverDefaults, True)]));
    except
      on Failure: Exception do
        Check('query data preview', False, Step + ': ' +
          ExceptionReportText(Failure, ExceptAddr, ExceptFrameCount, ExceptFrames));
    end;
    { the components in order: the databases first, each dataset with its data source beside it }
    var SourceName := ExecuteCommand('designer.add', '{"class":"TDataSource","x":300,"y":200}').Trim(['"']);
    ExecuteCommand('designer.setProperty', '{"component":"' + SourceName + '","property":"DataSet","value":"' + QueryName + '"}');
    var Arranged := ExecuteCommand('designer.arrangeModule');
    var PlaceOf := function(const AName: string): TPoint
      begin
        var Info := ModuleDesign.Surface.FindComponent(AName).DesignInfo;
        Result := Point(Info and $FFFF, (Info shr 16) and $FFFF);
      end;
    Pump;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'arranged.bmp');
    var DatabaseAt := PlaceOf(BaseName);
    var QueryAt := PlaceOf(QueryName);
    var SourceAt := PlaceOf(SourceName);
    var TableAt := PlaceOf(TableName);
    var Tiled := ModuleDesign.Designer.TileOf(ModuleDesign.Surface.FindComponent(SourceName));
    Check('arrange data module', Arranged.Contains('"moved"') and (QueryAt.Y = SourceAt.Y) and (QueryAt.X < SourceAt.X) and
      (DatabaseAt.Y < QueryAt.Y) and (TableAt.Y >= QueryAt.Y) and ((TableAt.Y > QueryAt.Y) or (TableAt.X > SourceAt.X)) and
      Assigned(Tiled) and (Round(Tiled.Left) = SourceAt.X) and
      (Round(Tiled.Top) = SourceAt.Y), Format('%s db %d,%d query %d,%d source %d,%d table %d,%d', [Arranged, DatabaseAt.X,
      DatabaseAt.Y, QueryAt.X, QueryAt.Y, SourceAt.X, SourceAt.Y, TableAt.X, TableAt.Y]));
    { the data module's bar: the links drop-down opens under its button; a hover on a link tells what it is }
    ModuleDesign.Designer.Select(nil);
    Shell.FormDesigner.ScheduleActions;
    Pump;
    var DropText := 'no dropdown';
    var DropOk := False;
    for var I := 0 to ModuleDesign.Actions.Items.Count - 1 do
      if ModuleDesign.Actions.Items[I].ItemType = tisDropdown then
      begin
        var Origin := ModuleDesign.Actions.Items[I].DropdownOrigin;
        var Wanted := ModuleDesign.Actions.ClientToScreen(Point(ModuleDesign.Actions.Items[I].Bounds.Left,
          ModuleDesign.Actions.Items[I].Bounds.Bottom));
        var BarTop := ModuleDesign.Actions.ClientToScreen(Point(0, 0));
        DropOk := (Origin = Wanted) and (Origin.Y > BarTop.Y);
        DropText := Format('origin %d,%d wanted %d,%d bar %d,%d', [Origin.X, Origin.Y, Wanted.X, Wanted.Y, BarTop.X, BarTop.Y]);
        Break;
      end;
    Check('bar dropdown opens under its button', DropOk, DropText);
    var LinkTip := '';
    if Assigned(Tiled) then
    begin
      var LinkFrom := ModuleDesign.Designer.TileOf(ModuleDesign.Surface.FindComponent(QueryName));
      var Tip := Default(THintInfo);
      { halfway along the straight link of the arranged query and its source }
      Tip.CursorPos := Point(Round((LinkFrom.Left + Tiled.Left) / 2 + LinkFrom.Width / 4), Round(LinkFrom.Top + LinkFrom.Height / 2));
      ModuleDesign.Surface.Perform(CM_HINTSHOW, 0, LPARAM(@Tip));
      LinkTip := Tip.HintStr;
    end;
    Check('hover on a data link', LinkTip.Contains(QueryName) and LinkTip.Contains(SourceName), LinkTip);
    { the drop-down open, a press on the design surface closes it (and only that) }
    var DropClosed := False;
    var DropWasOpen := False;
    var DropDetail := '';
    for var I := 0 to ModuleDesign.Actions.Items.Count - 1 do
      if ModuleDesign.Actions.Items[I].ItemType = tisDropdown then
      begin
        Vcl.Base.Forms.Queue(procedure
          begin
            DropWasOpen := HasActivePopupControl;
            DropDetail := 'inside=' + BoolToStr(PopupControlsShownInside, True) + ' at ' + PopupControlsPlaces;
            { what the mouse hook decides for a press on the window: outside the list, it closes }
            DropClosed := ClosePopupsOnPress(Shell.Handle);
            CloseUnrelatedPopups(nil);
          end);
        ModuleDesign.Actions.Items[I].ShowDropdown;
        Pump;
        Break;
      end;
    Check('drop-down closes on a press over the design', DropWasOpen and DropClosed,
      'open=' + BoolToStr(DropWasOpen, True) + ' closed=' + BoolToStr(DropClosed, True) + ' ' + DropDetail);
    { the links of the selected query only, the source off the line: a curve (out: links-curved.bmp) }
    if Assigned(Tiled) then
      Tiled.SetBounds(Tiled.Left + 40, Tiled.Top + 60, Tiled.Width, Tiled.Height);
    ModuleDesign.Designer.LinkMode := lmSelected;
    ModuleDesign.Designer.SelectComponent(ModuleDesign.Surface.FindComponent(QueryName));
    Pump;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'links-curved.bmp');
    ModuleDesign.Designer.LinkMode := lmAlways;
    ModuleDesign.Designer.SelectComponent(ModuleDesign.Surface.FindComponent(SourceName));
    ModuleDesign.Designer.DeleteSelected;
    ModuleDesign.Designer.SelectComponent(ModuleDesign.Surface.FindComponent(BaseName));
    ModuleDesign.Designer.DeleteSelected;
    for var Added in [QueryName, TableName] do
    begin
      ModuleDesign.Designer.SelectComponent(ModuleDesign.Surface.FindComponent(Added));
      ModuleDesign.Designer.DeleteSelected;
    end;
    Shell.FormDesigner.SaveDesign(ModuleDesign);
    { closed again (the tests after count the designs open) }
    Shell.Tabs.ActivePage := ModuleDesign.Page;
    ExecuteCommand('file.close');
  end;
  Shell.ProjectArea.BuildProject('check');
  var PaletteHasModule := False;
  for var PaletteClass in Shell.Palette.AllClasses do
    PaletteHasModule := PaletteHasModule or PaletteClass.InheritsFrom(Vcl.Base.ExtCtrls.TDataModule);
  Check('new data module', ModuleIsData and ModuleUnitText.Contains('= class(TDataModule)') and
    (ModuleComponents = 0) and ModuleTimer and Shell.LastBuildOk and not PaletteHasModule,
    Format('design %s, button %d, timer %s, built %s', [BoolToStr(Assigned(ModuleDesign), True), ModuleComponents,
    BoolToStr(ModuleTimer, True), BoolToStr(Shell.LastBuildOk, True)]));
end;

procedure TestPlacedFrame;
begin
  { a frame placed on a form: its own file makes its components (owned by it), the form's file places it }
  RegisterFormText(TCheckFrame, 'format 1' + #10 + 'form CheckFrame: TCheckFrame {' + #10 + '  Width = 200' + #10 +
    '  FrameEdit: TEdit {' + #10 + '    Left = 4' + #10 + '  }' + #10 + '}' + #10, 'CheckFrame.form');
  RegisterFormText(TCheckFrameHost, 'format 1' + #10 + 'form CheckFrameHost: TCheckFrameHost {' + #10 +
    '  PlacedFrame: TCheckFrame {' + #10 + '    Left = 10' + #10 + '  }' + #10 + '}' + #10, 'CheckFrameHost.form');
  var FrameHost := TCheckFrameHost.Create(nil);
  try
    var PlacedFrame := FrameHost.PlacedFrame;
    Check('frame placed on a form', Assigned(PlacedFrame) and (PlacedFrame.Left = 10) and (PlacedFrame.Width = 200) and
      Assigned(PlacedFrame.FrameEdit) and (PlacedFrame.FrameEdit.Owner = PlacedFrame) and (PlacedFrame.FrameEdit.Parent = PlacedFrame) and
      (PlacedFrame.FrameEdit.Left = 4), if Assigned(PlacedFrame) then Format('left %d width %d', [PlacedFrame.Left, PlacedFrame.Width]) else 'none');
  finally
    FrameHost.Free;
  end;
end;

procedure TestCloneRepository;
begin
  { File > Open From Version Control: a repository (a local one made here) cloned beside it, its file there }
  var CloneRoot := TPath.Combine(TPath.GetTempPath, 'lumi-clone-' + IntToStr(GetCurrentProcessId));
  ForceDirectories(CloneRoot + '\origin');
  TFile.WriteAllText(CloneRoot + '\origin\Hello.pas', 'unit Hello;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  var GitOut := '';
  RunToEnd('git', ['init', '-q'], GitOut, CloneRoot + '\origin', True);
  RunToEnd('git', ['add', '.'], GitOut, CloneRoot + '\origin', True);
  RunToEnd('git', ['-c', 'user.name=check', '-c', 'user.email=check@localhost', 'commit', '-q', '-m', 'one'],
    GitOut, CloneRoot + '\origin', True);
  ForceDirectories(CloneRoot + '\into');
  var ClonedFolder := '';
  var CloneFailure := Shell.Git.CloneRepository(CloneRoot + '\origin', CloneRoot + '\into', ClonedFolder);
  var Cloned := FileExists(ClonedFolder + '\Hello.pas');
  var BadFailure := Shell.Git.CloneRepository(CloneRoot + '\nothing-here', CloneRoot + '\into', ClonedFolder);
  RunToEnd('cmd', ['/c', 'rmdir', '/s', '/q', CloneRoot], GitOut);
  Check('open from version control', (CloneFailure = '') and Cloned and (BadFailure <> ''), CloneFailure + ' / ' + BadFailure);
end;

procedure TestInspectorCategories;
begin
  { View >: a category hidden and shown again (arranged by category) }
  Shell.Inspector.SortByCategory := True;
  var InspectorCategories := Shell.Inspector.CategoryNames;
  var CategoryHidden := False;
  if Length(InspectorCategories) > 0 then
  begin
    Shell.Inspector.SetCategoryVisible(InspectorCategories[0], False);
    CategoryHidden := not Shell.Inspector.CategoryVisible(InspectorCategories[0]);
    Shell.Inspector.SetCategoryVisible(InspectorCategories[0], True);
  end;
  Shell.Inspector.SortByCategory := False;
  Check('inspector View: categories', (Length(InspectorCategories) > 0) and CategoryHidden,
    string.Join(', ', InspectorCategories));
  { the attributes on a published property, and the same by registration (as a design package's Register does) }
  RegisterPropertyInCategory('동작', TInspectorAttributeProbe, 'WidthMm');
  RegisterPropertyCaption(TInspectorAttributeProbe, 'WidthMm', '폭(mm)');
  var AttributeProbe := TInspectorAttributeProbe.Create(nil);
  var AttributeSource := TRttiInspectorSource.Create(AttributeProbe);
  var AttributeSourceRef: IInspectorSource := AttributeSource;
  var AttributeItems := TInspectorItemList.Create(True);
  var AttributeRows := '';
  try
    AttributeSource.SortByCategory := True;
    AttributeSource.BuildRoot(AttributeItems);
    for var AttributeRoot in AttributeItems do
      if AttributeRoot.Kind = iikCategory then
        for var AttributeRow in AttributeRoot.Children do
          AttributeRows := AttributeRows + AttributeRoot.Caption + '/' + AttributeRow.Name + '=' + AttributeRow.Caption + ';';
  finally
    AttributeItems.Free;
    AttributeSourceRef := nil;
    AttributeProbe.Free;
  end;
  Check('inspector: attributes and registered category, caption',
    AttributeRows.Contains('동작/HeightMm=높이(mm);') and AttributeRows.Contains('동작/WidthMm=폭(mm);'), AttributeRows);
end;

procedure TestInspectorSelection;
begin
  var NewDesign := NewFormDesign;
  Shell.Tabs.ActivePage := NewDesign.Page;
  var Placed := NewDesign.Surface.FindComponent('Edit1') as Vcl.Base.Controls.TControl;
  { the inspector's double click on a listed value: the next one (Align: alNone -> alTop) }
  Shell.Inspector.Component := Placed;
  var PlacedBounds := RectF(Vcl.Base.Controls.TControl(Placed).Left, Vcl.Base.Controls.TControl(Placed).Top,
    Vcl.Base.Controls.TControl(Placed).Width, Vcl.Base.Controls.TControl(Placed).Height);
  var AlignRow := Shell.Inspector.VisibleItem('Align');
  var Cycled := Assigned(AlignRow) and Shell.Inspector.CycleValue(AlignRow);
  var CycledTo := Vcl.Base.Controls.TControl(Placed).Align;
  Vcl.Base.Controls.TControl(Placed).Align := alNone;
  Vcl.Base.Controls.TControl(Placed).SetBounds(PlacedBounds.Left, PlacedBounds.Top, PlacedBounds.Right, PlacedBounds.Bottom);
  Check('inspector: double click cycles a value', Cycled and (CycledTo = alTop),
    Format('row %s, cycled %s, to %d', [BoolToStr(Assigned(AlignRow), True), BoolToStr(Cycled, True), Ord(CycledTo)]));
  { dragged from the palette and let go on the form: placed there }
  Shell.Tabs.ActivePage := NewDesign.Page;
  NewDesign.Showing := True;
  Shell.FormDesigner.PlaceDesigns;
  var DropButtonsBefore := 0;
  for var Index := 0 to NewDesign.Surface.ComponentCount - 1 do
    if NewDesign.Surface.Components[Index] is Vcl.Buttons.TButton then
      Inc(DropButtonsBefore);
  Shell.FormDesigner.PaletteDrop(Shell.Palette, Vcl.Buttons.TButton, NewDesign.Surface.PixelsToScreen(
    Point(Round(200 * NewDesign.Surface.Scale * NewDesign.Surface.Zoom), Round(300 * NewDesign.Surface.Scale * NewDesign.Surface.Zoom))));
  var DropBack := NewDesign.Surface.ScreenToPixels(NewDesign.Surface.PixelsToScreen(Point(400, 600)));
  var Dropped: Vcl.Base.Controls.TControl := nil;
  var DropButtonsAfter := 0;
  for var Index := 0 to NewDesign.Surface.ComponentCount - 1 do
    if NewDesign.Surface.Components[Index] is Vcl.Buttons.TButton then
    begin
      Inc(DropButtonsAfter);
      Dropped := Vcl.Base.Controls.TControl(NewDesign.Surface.Components[Index]);
    end;
  Check('palette: drag onto the form', (DropButtonsAfter = DropButtonsBefore + 1) and Assigned(Dropped) and
    (Abs(Dropped.Left - 200) <= 4) and (Abs(Dropped.Top - 300) <= 4), Format('showing %s, back %d,%d, scale %g zoom %g; ',
    [BoolToStr(NewDesign.Showing, True), DropBack.X, DropBack.Y, NewDesign.Surface.Scale, NewDesign.Surface.Zoom]) +
    Format('%d -> %d at %g,%g', [DropButtonsBefore, DropButtonsAfter,
    if Assigned(Dropped) then Dropped.Left else -1.0, if Assigned(Dropped) then Dropped.Top else -1.0]));
  if Assigned(Dropped) then
  begin
    NewDesign.Designer.Select(Dropped);
    ExecuteCommand('edit.delete');
  end;
  Check('palette: click to place', Assigned(Placed) and (Vcl.Base.Controls.TControl(Placed).Left = 120) and
    (Vcl.Edit.TEdit(Placed).Text = 'Edit1') and (NewDesign.Designer.PlaceClass = nil), 'Edit1 at 120,200');
end;

procedure TestEvents;
begin
  var NewDesign := NewFormDesign;
  Shell.Tabs.ActivePage := NewDesign.Page;
  var Placed := NewDesign.Surface.FindComponent('Edit1') as Vcl.Base.Controls.TControl;
  var MainFile := TPath.Combine(Shell.FFolder, 'Hello.pas');
  { the events every control has (Delphi's), and each one's handler written with its own parameters }
  var EventCount := 0;
  var EventList: PPropList := nil;
  var PropCount := GetPropList(Placed.ClassInfo, [tkMethod], nil);
  GetMem(EventList, PropCount * SizeOf(PPropInfo));
  try
    EventCount := GetPropList(Placed.ClassInfo, [tkMethod], EventList);
  finally
    FreeMem(EventList);
  end;
  Check('events: a control has Delphi''s', (EventCount >= 15) and
    (EventParamText(Placed, 'OnKeyDown') = '(Sender: TObject; var Key: Word; Shift: TShiftState)') and
    (EventParamText(Placed, 'OnMouseDown') = '(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer)') and
    (EventParamText(Placed, 'OnChange') = '(Sender: TObject)') and
    (EventParamText(NewDesign.Surface, 'OnCloseQuery') = '(Sender: TObject; var CanClose: Boolean)') and
    (EventParamText(NewDesign.Surface, 'OnActivate') = '(Sender: TObject)'),
    Format('%d events; OnKeyDown%s; OnMouseDown%s', [EventCount, EventParamText(Placed, 'OnKeyDown'),
      EventParamText(Placed, 'OnMouseDown')]));
  { the form positioner: the form in front, moved to a screen place (its designed position), saved in the form }
  NewDesign.Showing := True;
  Shell.FormDesigner.PlaceDesigns;
  var PositionedForm := Assigned(Shell.Positioner.Form);
  Shell.Positioner.Form := NewDesign.Surface;
  Shell.Positioner.MoveFormTo(200, 120);
  var PositionedText := NewDesign.Designer.Save;
  Check('form positioner', PositionedForm and (NewDesign.Surface.StartPosition = spDesigned) and
    PositionedText.Contains('StartPosition = spDesigned') and PositionedText.Contains('DesignedLeft = 200') and
    PositionedText.Contains('DesignedTop = 120'), Format('had form %s; position %d at %d; root is surface %s: ',
    [BoolToStr(PositionedForm, True), Ord(NewDesign.Surface.StartPosition), NewDesign.Surface.DesignedLeft,
    BoolToStr(NewDesign.Designed.Root = NewDesign.Surface, True)]) + PositionedText.Replace(#10, ' | '));
  Shell.Positioner.MoveFormTo(0, 0);
  NewDesign.Surface.StartPosition := spDefault;
  { the inspector's instance list: the form and its components; choosing one selects it }
  NewDesign.Showing := True;
  Shell.FormDesigner.PlaceDesigns;
  Shell.FillInstances;
  var EditAt := -1;
  for var Index := 0 to Shell.Instances.Items.Count - 1 do
    if Shell.Instances.Items[Index] = 'Edit1: TEdit' then
      EditAt := Index;
  NewDesign.Designer.Select(NewDesign.Surface);
  if EditAt >= 0 then
  begin
    Shell.Instances.ItemIndex := EditAt;
    Shell.InstancesChange(Shell.Instances);
  end;
  Check('inspector instances', (EditAt > 0) and (NewDesign.Designer.Selected = Placed) and
    Shell.Instances.Items[0].StartsWith('Form1: TForm1'), Shell.Instances.Items.CommaText);
  Shell.Inspector.Component := Placed;
  var EventItem := TInspectorItem.Create(nil);
  var EventEditor := TDesignEventEditor.Create(Shell.Inspector, EventItem, nil, nil);
  try
    EventItem.Instance := Placed;
    EventItem.Name := 'OnChange';
    EventItem.Kind := iikEvent;
    var Typed := EventEditor.SetValueText('NameChanged');
    var Shown := EventEditor.GetValueText;
    var EditUnit := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
    Check('inspector: an event handler by name', Typed and (Shown = 'NameChanged') and
      (Pos('procedure TForm1.NameChanged(Sender: TObject);', EditUnit) > 0), Shown);
  finally
    EventEditor.Free;
    EventItem.Free;
  end;
  Shell.Tabs.ActivePage := NewDesign.Page;
  Shell.FormDesigner.PlaceDesigns;
  Shell.SaveAll;
  { several selected: the inspector holds them all }
  var FirstEdit := NewDesign.Surface.FindComponent('Edit1') as Vcl.Base.Controls.TControl;
  NewDesign.Showing := True;
  Shell.FormDesigner.PlaceDesigns;
  NewDesign.Designer.Select(FirstEdit);
  ExecuteCommand('designer.add', '{"class":"TEdit","x":200,"y":300}');
  var EditC := NewDesign.Surface.FindComponent('Edit2') as Vcl.Base.Controls.TControl;
  NewDesign.Designer.Select(FirstEdit);
  NewDesign.Designer.ToggleSelection(EditC);
  Check('inspector: several selected', Shell.InspectedCount = 2, IntToStr(Shell.InspectedCount));
  NewDesign.Designer.Select(EditC);
  NewDesign.Designer.DeleteSelected;
  { the event list and a rename: Button1Click is the form's (Sender: TObject) method, renamed it moves }
  var Handlers := Shell.HandlerMethods(NewDesign);
  Check('event list', string.Join(',', Handlers).Contains('Button1Click'), string.Join(',', Handlers));
  var Renamed := Shell.RenameEventHandler(NewDesign, 'Button1.OnClick', 'OkClick');
  var RenamedText := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
  Check('event rename', Renamed and (NewDesign.Designed.Events.Values['Button1.OnClick'] = 'OkClick') and
    RenamedText.Contains('procedure OkClick(Sender: TObject);') and RenamedText.Contains('procedure TForm1.OkClick(Sender: TObject);') and
    not RenamedText.Contains('Button1Click'), RenamedText);
  { undo takes the rename back in the unit and the form at once }
  var RenameFile_ := NewDesign.FileName;
  Shell.FormDesigner.UndoDesign(NewDesign);
  for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, RenameFile_) then NewDesign := Open;
  var UnrenamedText := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
  Check('event rename: undone with the code', (NewDesign.Designed.Events.Values['Button1.OnClick'] = 'Button1Click') and
    UnrenamedText.Contains('procedure TForm1.Button1Click(Sender: TObject);') and not UnrenamedText.Contains('OkClick'),
    NewDesign.Designed.Events.Values['Button1.OnClick']);
  { an empty handler goes on save, a written one stays }
  var Gone: TArray<string>;
  var Stripped := WithoutEmptyHandlers('type'#10'  TForm1 = class(TForm)'#10'    procedure Button1Click(Sender: TObject);'#10 +
    '    procedure Button2Click(Sender: TObject);'#10'  end;'#10'implementation'#10 +
    'procedure TForm1.Button1Click(Sender: TObject);'#10'begin'#10#10'end;'#10#10 +
    'procedure TForm1.Button2Click(Sender: TObject);'#10'begin'#10'  Close;'#10'end;'#10'end.'#10,
    'TForm1', ['Button1Click', 'Button2Click'], Gone);
  Check('empty handlers removed', (Length(Gone) = 1) and (Gone[0] = 'Button1Click') and
    not Stripped.Contains('Button1Click') and Stripped.Contains('procedure TForm1.Button2Click'), Stripped);
  { another class's method of the same name keeps its declaration }
  Stripped := WithoutEmptyHandlers('type'#10'  TOther = class'#10'    procedure Go(Sender: TObject);'#10'  end;'#10 +
    '  TForm1 = class(TForm)'#10'    procedure Go(Sender: TObject);'#10'  end;'#10'implementation'#10 +
    'procedure TForm1.Go(Sender: TObject);'#10'begin'#10'end;'#10'end.'#10, 'TForm1', ['Go'], Gone);
  Check('empty handlers: of the form''s class only', (Length(Gone) = 1) and
    Stripped.Replace(#13, '').Contains('  TOther = class'#10'    procedure Go(') and
    Stripped.Replace(#13, '').Contains('  TForm1 = class(TForm)'#10'  end;'), Stripped);
  { Delphi's events of the data grid and the scroll bar: each one's handler written with its own parameters }
  var HandlerFile := ExtractFilePath(MainFile) + 'Unit1.pas';
  var BeforeHandlers := Shell.UnitText(HandlerFile);
  ExecuteCommand('designer.add', '{"class":"TDBGrid","x":8,"y":200}');
  var DataGrid := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  ExecuteCommand('designer.add', '{"class":"TScrollBar","x":8,"y":160}');
  var Bar := NewDesign.Designer.ComponentOf(NewDesign.Designer.Selected);
  for var Event in ['OnCellClick', 'OnTitleClick', 'OnDrawColumnCell'] do
    Shell.CreateEventHandler(NewDesign, DataGrid, Event);
  Shell.CreateEventHandler(NewDesign, Bar, 'OnScroll');
  var HandlersText := Shell.UnitText(HandlerFile);
  Check('events: Delphi''s of the data grid and the scroll bar',
    HandlersText.Contains('procedure TForm1.' + DataGrid.Name + 'CellClick(Column: TColumn);') and
    HandlersText.Contains('procedure TForm1.' + DataGrid.Name + 'TitleClick(Column: TColumn);') and
    HandlersText.Contains('procedure TForm1.' + DataGrid.Name + 'DrawColumnCell(Sender: TObject; const Rect: TRect; ' +
      'DataCol: Integer; Column: TColumn; State: TGridDrawState);') and
    HandlersText.Contains('procedure TForm1.' + Bar.Name + 'Scroll(Sender: TObject; ScrollCode: TScrollCode; ' +
      'var ScrollPos: Integer);'), HandlersText);
  { lines of a string that read like the unit's end or the handler itself: the body goes before the real end }
  Shell.SetUnitText(HandlerFile, BeforeHandlers.Replace('implementation', 'implementation' + sLineBreak + sLineBreak + 'const' +
    sLineBreak + '  Sample = ''''''' + sLineBreak + '    initialization' + sLineBreak + '    procedure TForm1.' + Bar.Name +
    'Change(Sender: TObject);' + sLineBreak + '    end.' + sLineBreak + '    '''''';'), False);
  Shell.CreateEventHandler(NewDesign, Bar, 'OnChange');
  var InStringText := Shell.UnitText(HandlerFile).Replace(#13, '');
  Check('events: a handler beside a string of code lines', InStringText.Contains('  Sample = '''''''#10'    initialization'#10 +
    '    procedure TForm1.' + Bar.Name + 'Change(Sender: TObject);'#10'    end.'#10'    '''''';'#10) and
    (InStringText.IndexOf(#10'procedure TForm1.' + Bar.Name + 'Change(Sender: TObject);'#10'begin'#10) > InStringText.IndexOf('    '''''';')),
    InStringText);
  for var Made in [DataGrid, Bar] do
  begin
    NewDesign.Designer.Select(Made as Vcl.Base.Controls.TControl);
    NewDesign.Designer.DeleteSelected;
  end;
  Shell.SetUnitText(HandlerFile, BeforeHandlers, False);
end;

{ the application's manual alone (LUMI_SELFTEST_ONLY=manual), in a project of its own beside the result }
procedure TestManual;

  function Failure(const AId, AArguments: string): string;
  begin
    Result := '';
    try
      ExecuteCommand(AId, AArguments);
    except
      on E: Exception do
        Result := E.Message;
    end;
  end;

  function DesignOf(const AFileName: string): TDesign;
  begin
    Result := nil;
    for var Open in Shell.FormDesigner.Designs do
      if SameText(Open.FileName, AFileName) then
        Result := Open;
  end;

  function DiskText(const AFileName: string): string;
  begin
    Result := if FileExists(AFileName) then TFile.ReadAllText(AFileName, TEncoding.UTF8).Replace(#13, '') else '';
  end;

const
  FormText = 'format 1' + #10 + 'form OrderForm: TOrderForm {' + #10 + '  Caption = "주문"' + #10 + '  ClientWidth = 300' + #10 +
    '  ClientHeight = 200' + #10 + '  SaveButton: TButton {' + #10 + '    Bounds = (10, 10, 80, 25)' + #10 +
    '    Caption = "저장"' + #10 + '  }' + #10 + '  NameEdit: TEdit {' + #10 + '    Bounds = (10, 50, 80, 25)' + #10 +
    '    Text = "SECRET-IDE"' + #10 + '  }' + #10 + '}' + #10;
  UnitText = 'unit OrderUnit;' + #10 + #10 + 'interface' + #10 + #10 + 'uses' + #10 +
    '  System.Classes, Vcl.Base.Controls, Vcl.WinForms, Vcl.Button, Vcl.Edit;' + #10 + #10 + 'type' + #10 +
    '  TOrderForm = class(TForm)' + #10 + '    SaveButton: TButton;' + #10 + '    NameEdit: TEdit;' + #10 + '  end;' + #10 + #10 +
    'var' + #10 + '  OrderForm: TOrderForm;' + #10 + #10 + 'implementation' + #10 + #10 + '{$R *.form}' + #10 + #10 + 'end.' + #10;
begin
  var Work := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'manual');
  RemoveTree(Work);
  ForceDirectories(Work);
  var FormFile := TPath.Combine(Work, 'OrderUnit.form');
  var TextFile_ := TPath.Combine(Work, 'docs\manual\ko\TOrderForm.md');
  var LockFile_ := TPath.Combine(Work, 'docs\manual\manual.lock.json');
  TFile.WriteAllText(TPath.Combine(Work, 'ManualIde.lumiproj'), '{ "main": "ManualIde.fpr", "paths": ["."], "manual": {"languages": ["ko"]} }');
  TFile.WriteAllText(TPath.Combine(Work, 'ManualIde.fpr'), 'program ManualIde;' + #10 + #10 + 'uses' + #10 +
    '  Vcl.Base.Forms, OrderUnit;' + #10 + #10 + 'begin' + #10 + '  Application.CreateForm(TOrderForm, OrderForm);' + #10 +
    '  Application.Run;' + #10 + 'end.' + #10);
  TFile.WriteAllBytes(FormFile, TEncoding.UTF8.GetBytes(FormText));
  TFile.WriteAllText(TPath.Combine(Work, 'OrderUnit.pas'), UnitText);
  Shell.OpenFolder(Work);
  Pump;

  { what the forms say; a value typed into a control is not told }
  var Facts := ExecuteCommand('manual.facts', '{"missing":true}');
  Check('manual: facts', Facts.Contains('"key":"SaveButton"') and Facts.Contains('저장') and not Facts.Contains('SECRET'), Facts);

  { texts set, read, refused, in conflict }
  var Written := ExecuteCommand('manual.setTexts', '{"language":"ko","texts":[{"key":"TOrderForm.SaveButton","text":"주문을 저장합니다."},' +
    '{"key":"TOrderForm.Nothing","text":"x"}]}');
  var Conflict := ExecuteCommand('manual.setTexts', '{"language":"ko","texts":[{"key":"TOrderForm.SaveButton","text":"다른 글","base":"old"}]}');
  var Texts := ExecuteCommand('manual.texts', '{"language":"ko","form":"TOrderForm"}');
  Check('manual: texts', Written.Contains('"written"') and Written.Contains('"unknown"') and Conflict.Contains('"conflict"') and
    Texts.Contains('주문을 저장합니다.') and Texts.Contains('"draft"') and DiskText(TextFile_).Contains('`SaveButton`'),
    Written + ' / ' + Conflict + ' / ' + Texts);
  var Accepted := ExecuteCommand('manual.accept', '{"language":"ko","keys":["TOrderForm.SaveButton","TOrderForm.NameEdit"]}');
  Check('manual: accept', Accepted.Contains('"count":1') and Accepted.Contains('"TOrderForm.NameEdit"') and
    ExecuteCommand('manual.texts', '{"language":"ko"}').Contains('"ok"'), Accepted);

  { a component renamed in the designer: its text's heading and the lock's line too; undone and done again as well }
  Shell.OpenFile(FormFile);
  Pump;
  ExecuteCommand('form.renameComponent', '{"path":' + JsonValueText(FormFile) + ',"name":"SaveButton","newName":"StoreButton"}');
  var AfterRename := DiskText(TextFile_);
  var LockAfterRename := DiskText(LockFile_);
  Shell.FormDesigner.UndoDesign(DesignOf(FormFile));
  Pump;
  var AfterUndo := DiskText(TextFile_);
  Shell.FormDesigner.RedoDesign(DesignOf(FormFile));
  Pump;
  Check('manual: a component renamed', AfterRename.Contains('`StoreButton`') and not AfterRename.Contains('`SaveButton`') and
    AfterRename.Contains('주문을 저장합니다.') and LockAfterRename.Contains('ko/TOrderForm.StoreButton') and
    not LockAfterRename.Contains('SaveButton') and AfterUndo.Contains('`SaveButton`') and DiskText(TextFile_).Contains('`StoreButton`'),
    AfterRename + ' / ' + LockAfterRename + ' / ' + AfterUndo);

  { its Name in the inspector }
  var Design := DesignOf(FormFile);
  Shell.Tabs.ActivePage := Design.Page;
  var Renamed := Design.Surface.FindComponent('StoreButton');
  Design.Designer.Select(Vcl.Base.Controls.TControl(Renamed));
  Renamed.Name := 'KeepButton';
  Shell.FormDesigner.DesignChanged(Design.Designer);
  Pump;
  Check('manual: renamed in the inspector', DiskText(TextFile_).Contains('`KeepButton`') and not DiskText(TextFile_).Contains('`StoreButton`'),
    DiskText(TextFile_));

  { the form is not saved: the facts are the designer's, and the file on disk is as it was }
  Check('manual: an open form counts as it is', ExecuteCommand('manual.facts', '{}').Contains('"key":"KeepButton"') and
    DiskText(FormFile).Contains('SaveButton'), DiskText(FormFile));

  { the text file in its editor: an empty section for the edit; what is set from here on goes into the editor }
  Shell.Tabs.ActivePage := Design.Page;
  ExecuteCommand('project.manual.edit');
  Pump;
  var Editor := Shell.EditorForFile(TextFile_);
  var Opened := Assigned(Editor) and Editor.Text.Contains('`NameEdit`');
  Check('manual: the form''s text file', Opened, DiskText(TextFile_));
  if Opened then
  begin
    Editor.Text := Editor.Text.Replace('주문을 저장합니다.', '주문을 보관합니다.');
    Editor.Modified := True;
    var Set_ := ExecuteCommand('manual.setTexts', '{"language":"ko","texts":[{"key":"TOrderForm.NameEdit","text":"주문한 사람의 이름입니다."}]}');
    Check('manual: an open text is changed in its editor', Set_.Contains('"written"') and Editor.Text.Contains('주문한 사람의 이름입니다.') and
      Editor.Text.Contains('주문을 보관합니다.') and Editor.Modified and not DiskText(TextFile_).Contains('주문한 사람의'), Set_ + ' / ' + Editor.Text);
  end;

  { made: everything saved, the pages and the forms' map; the answer has no error }
  var Made := ExecuteCommand('manual.generate', '{}');
  var Answer := ParseJsonObject(Made);
  try
    var HtmlFolder := Answer.O['manual'].S['html'];
    var Page := DiskText(TPath.Combine(HtmlFolder, 'ko\TOrderForm.html'));
    Check('manual: generate', Answer.B['ok'] and Page.Contains('주문을 보관합니다.') and not Page.Contains('SECRET') and
      FileExists(TPath.Combine(HtmlFolder, 'ko\_forms.json')) and FileExists(Answer.O['manual'].S['index']) and
      Page.Contains('src="../images/TOrderForm.png"') and FileExists(TPath.Combine(HtmlFolder, 'images\TOrderForm.png')) and
      DiskText(TextFile_).Contains('주문한 사람의'), Made);
  finally
    Answer.Free;
  end;
  var Started := ParseJsonObject(ExecuteCommand('manual.generate', '{"wait":false,"screenshots":false}'));
  try
    var Job := Started.I['job'];
    var Deadline := GetTickCount64 + 30000;
    while not JobFinished(Job) and (GetTickCount64 < Deadline) do
      Pump;
    Check('manual: generate as a job', JobFinished(Job) and JobJson(Job).Contains('"ok":true'),
      JobJson(Job));
  finally
    Started.Free;
  end;

  { a text without its target: in the error list, and its key's new name by the API }
  TFile.WriteAllText(TextFile_, DiskText(TextFile_).Replace('`KeepButton`', '`OldButton`'), TEncoding.UTF8);
  { changed outside: its editor reads it again, as it does when the IDE gets the focus }
  Shell.FileSync.CheckFiles;
  ExecuteCommand('project.manual.check');
  var Listed := False;
  for var Diagnostic in Shell.FDiagnostics do
    Listed := Listed or (Diagnostic.Code = 'LUMI0060');
  var Checked := ExecuteCommand('manual.check', '{}');
  var Unknown := Failure('manual.renameKey', '{"oldKey":"TOrderForm.OldButton","newKey":"TOrderForm.NoButton"}');
  var KeyRenamed := ExecuteCommand('manual.renameKey', '{"oldKey":"TOrderForm.OldButton","newKey":"TOrderForm.KeepButton"}');
  Check('manual: check and rename a key', Listed and Checked.Contains('LUMI0060') and (Unknown <> '') and KeyRenamed.Contains('"count":1') and
    not ExecuteCommand('manual.check', '{}').Contains('LUMI0060'), Checked + ' / ' + Unknown + ' / ' + KeyRenamed);
  Check('manual: texts are needed', Failure('manual.setTexts', '{"language":"ko"}') <> '', 'no error');

  { nothing of it is asked about when the folder closes }
  Shell.SaveAll;
end;

{ git alone (LUMI_SELFTEST_ONLY=git) }
procedure TestGitAlone;
begin
  HelloEditor;
  TestGit;
  TestCloneRepository;
  { its repository goes: another run of it starts without one }
  var Said: string;
  RunToEnd('cmd', ['/c', 'rd', '/s', '/q', TPath.Combine(Shell.FFolder, '.git')], Said);
  Shell.Git.GitRefresh;
end;

{ the inspector, a form's events and data modules alone (LUMI_SELFTEST_ONLY=inspector) }
procedure TestInspector;
begin
  { Unit1.form with its edit, and a button that has its handler }
  var Design := NewFormDesign;
  if Design.Surface.FindComponent('Button1') = nil then
  begin
    ExecuteCommand('designer.add', '{"class":"TButton","x":40,"y":40}');
    Shell.CreateEventHandler(Design, Design.Surface.FindComponent('Button1'), 'OnClick');
    { a statement on the caret's line: an empty handler goes on save }
    var Code := Shell.ActiveEditor;
    Code.Lines[Code.TextPosition.Line] := '  Close;';
    Shell.SaveAll;
  end;
  TestFormInheritance;
  TestNewDataModule;
  TestPlacedFrame;
  Shell.Tabs.ActivePage := NewFormDesign.Page;
  NewFormDesign.Designer.Select(NewFormDesign.Surface);
  TestInspectorCategories;
  TestInspectorSelection;
  TestEvents;
end;

{ the formatter: the token check (a changed word, a removed one: not the same code), the options' file (a
  profile, a project's), a project's .formatter.json over Tools > Options', Format Project Sources in a
  folder (one source changed, one already formatted, one that cannot be read as UTF-8) }
procedure TestFormatter;
begin
  var FormatSafe: string;
  var CheckedOk := FormatPascalChecked(FormatSample, TFormatOptions.Default, FormatSafe) and
    (FormatSafe <> FormatSample) and SameTokens('Begin A:=B; End;', 'begin A := b; end;') and
    not SameTokens('a := b;', 'a := c;') and not SameTokens('a := b;', 'a := b; c;');
  var FormatRoundTrip := TFormatOptions.Default;
  FormatRoundTrip.IndentSize := 4;
  FormatRoundTrip.KeywordCase := kcUpper;
  FormatRoundTrip.SpaceAfterComma := False;
  var FormatReadBack := TFormatOptions.Default;
  var JsonOk := FormatOptionsFromJson(FormatOptionsToJson(FormatRoundTrip), FormatReadBack) and (FormatReadBack.IndentSize = 4) and
    (FormatReadBack.KeywordCase = kcUpper) and not FormatReadBack.SpaceAfterComma and
    not FormatOptionsFromJson('not json', FormatReadBack);
  var FormatFolder := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'formatsources');
  if DirectoryExists(FormatFolder) then
    TDirectory.Delete(FormatFolder, True);
  ForceDirectories(FormatFolder);
  TFile.WriteAllText(TPath.Combine(FormatFolder, 'Messy.pas'), 'unit Messy;' + #13#10 + 'interface' + #13#10 +
    'implementation' + #13#10 + 'procedure P;' + #13#10 + 'var' + #13#10 + 'I:Integer;' + #13#10 + 'begin' +
    #13#10 + 'I:=1;' + #13#10 + 'end;' + #13#10 + 'end.' + #13#10, TUTF8Encoding.Create(False));
  TFile.WriteAllText(TPath.Combine(FormatFolder, 'Tidy.pas'), FormatPascal('unit Tidy;' + #10 + 'interface' + #10 +
    'implementation' + #10 + 'end.', TFormatOptions.Default), TUTF8Encoding.Create(False));
  { a code page's: left, not turned into question marks }
  var AnsiSource: TBytes := [$7B, $C7, $D1, $7D, $0D, $0A, $20, $20, $0D, $0A];
  TFile.WriteAllBytes(TPath.Combine(FormatFolder, 'Ansi.pas'), AnsiSource);
  TFile.WriteAllText(TPath.Combine(FormatFolder, '.formatter.json'), '{"indentSize":4}', TUTF8Encoding.Create(False));
  var ProjectIndent := Shell.Settings.FormatOptionsFor(TPath.Combine(FormatFolder, 'Messy.pas')).IndentSize;
  var Counts := Shell.FormatSources(FormatFolder, False);
  var MessyAfter := TFile.ReadAllText(TPath.Combine(FormatFolder, 'Messy.pas'));
  var AnsiAfter := TFile.ReadAllBytes(TPath.Combine(FormatFolder, 'Ansi.pas'));
  var AnsiKept := (Length(AnsiAfter) = Length(AnsiSource)) and CompareMem(@AnsiAfter[0], @AnsiSource[0], Length(AnsiSource));
  TDirectory.Delete(FormatFolder, True);
  Check('formatter: the token check, profiles, a project''s options, format project sources', CheckedOk and JsonOk and
    (ProjectIndent = 4) and (Length(Counts) = 3) and (Counts[0] = 1) and (Counts[1] = 1) and (Counts[2] = 1) and AnsiKept and
    MessyAfter.Contains('    I := 1;'), Format('%s %s indent %d counts %d %d %d', [BoolToStr(CheckedOk, True),
    BoolToStr(JsonOk, True), ProjectIndent, Counts[0], Counts[1], Counts[2]]));
end;

{ a service project from its template: the routes, where they are registered, the API client's requests, and Run: lumiserver
  under the debugger, stopped in the service by a request (only where the server was added: lumi lib add) }
procedure TestServiceProject;
begin
  if not FileExists(ExtractFilePath(ParamStr(0)) + 'lumiserver.exe') then
    Exit;
  var Folder := ExcludeTrailingPathDelimiter(Shell.FFolder);
  var Work := TPath.Combine(ExtractFilePath(ExpandFileName(ParamStr(1))), 'service-project');
  RemoveTree(Work);
  try
    var Template: TProjectTemplate;
    Check('service: the template', Shell.NewProjects.FindTemplate('service', Template), '');
    var Details := Default(TNewProjectDetails);
    Details.Name := 'Stock';
    Details.Title := 'Stock "in hand"';
    Details.Version := '1.0.0';
    Details.Location := Work;
    var Project := Shell.NewProjects.CreateProject(Template, Details);
    ExecuteCommand('tools.serviceRoutes');
    var Shown := Shell.ServiceRoutes.List <> nil;
    Check('service: its routes', Shell.LastBuildOk and Shown and (Shell.ServiceRoutes.List.Items.Count = 6),
      BoolToStr(Shell.LastBuildOk, True) + ' ' + IntToStr(Length(Shell.ServiceRoutes.Routes)));
    if not Shown then
      Exit;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'service-routes.bmp');

    { GET /stock is the table's, GET /stock/find its own }
    var Places := '';
    for var I := 0 to High(Shell.ServiceRoutes.Routes) do
    begin
      var Route := Shell.ServiceRoutes.Routes[I];
      if (Route.Method <> 'GET') or Route.Path.Contains('{') then
        Continue;
      ExecuteCommand('tools.serviceRoutes');
      Shell.ServiceRoutes.List.SelectedIndex := I;
      Shell.ServiceRoutes.GoToSource;
      var Editor := Shell.ActiveEditor;
      if Assigned(Editor) then
        Places := Places + Trim(Editor.Lines[Editor.TextPosition.Line]) + '|';
    end;
    Check('service: where a route is registered', Places.Contains('ARoutes.Table<TItem>') and Places.Contains('''/find'''), Places);

    ExecuteCommand('tools.serviceRoutes');
    { the API client is an expert of its own: what it is handed }
    var Handed: string := '';
    RegisterCommand('tools.apiClient.new', function: string begin Result := 'New'; end,
      procedure(ACall: TCommandCall) begin Handed := ACall.Args.ToJSON(True); end);
    Shell.ServiceRoutes.OpenInApiClient;
    UnregisterCommand('tools.apiClient.new');
    Check('service: its requests', Handed.StartsWith('{"collection":{') and Handed.Contains('{{base}}/stock/{{id}}') and
      Handed.Contains('Quantity'), Handed);

    { any free port: the server says which }
    var Config := TPath.Combine(Project, 'config\server.json');
    TFile.WriteAllText(Config, TFile.ReadAllText(Config, TEncoding.UTF8).Replace('8080', '0'), TEncoding.UTF8);
    var Source := Shell.OpenFile(TPath.Combine(Project, 'Stock.Service.pas'));
    var StopLine := -1;
    for var I := 0 to Source.Lines.Count - 1 do
      if Source.Lines[I].Contains('Query.Open;') then
        StopLine := I;
    Source.TextPosition := GetPosition(1, StopLine);
    Shell.Debugging.ToggleBreakpoint;
    ExecuteCommand('run.run');
    var Port := 0;
    WaitFor(function: Boolean
      begin
        for var I := 0 to Shell.Debugging.EventLog.Items.Count - 1 do
        begin
          var Said := Shell.Debugging.EventLog.Items[I].Caption;
          var At := Said.IndexOf('listening on 127.0.0.1:');
          if At >= 0 then
            Port := StrToIntDef(Trim(Said.Substring(At + Length('listening on 127.0.0.1:'))), 0);
        end;
        Result := Port > 0;
      end, 30000);
    var Status := 0;
    var Asking: TThread := nil;
    var Seen := '';
    if Port > 0 then
    begin
      Asking := TThread.CreateAnonymousThread(procedure
        begin
          Status := THttpRequest.New('GET', Format('http://127.0.0.1:%d/stock/find?name=pen', [Port])).Send.StatusCode;
        end);
      Asking.FreeOnTerminate := False;
      Asking.Start;
      if WaitFor(function: Boolean begin Result := Shell.Debugging.DebugPaused; end, 15000) then
        Seen := IntToStr(Shell.Debugging.ExecutionLine - StopLine) + ' ' + Shell.Debugging.DebugEvaluate('ACall.User.Name');
      ExecuteCommand('run.run');
      WaitFor(function: Boolean begin Result := Status <> 0; end, 15000);
    end;
    ExecuteCommand('run.reset');
    WaitFor(function: Boolean begin Result := not Shell.Debugging.DebugRunning; end, 10000);
    if Asking <> nil then
    begin
      Asking.WaitFor;
      Asking.Free;
    end;
    Check('service: Run stops in it at a request', Seen.Contains('developer') and Seen.StartsWith('1 ') and (Status = 200),
      Format('port %d, seen %s, status %d', [Port, Seen, Status]));
    Source.TextPosition := GetPosition(1, StopLine);
    Shell.Debugging.ToggleBreakpoint;
  finally
    Shell.CloseAll;
    Shell.OpenFolder(Folder);
    RemoveTree(Work);
  end;
end;

{ a Markdown file's tool bar, on a file of its own }
procedure TestMarkdownTools;
begin
  var FileName := TPath.Combine(Shell.FFolder, 'MarkTools.md');
  TFile.WriteAllText(FileName, 'one two', TEncoding.UTF8);
  var NotesEditor := Shell.OpenFile(FileName);
  Check('markdown tool bar: a file open', Assigned(NotesEditor), '');
  if NotesEditor = nil then
    Exit;
  { wide enough for the whole bar: what does not fit is in its overflow menu }
  var WidthBefore := Shell.Width;
  Shell.Width := 1800;
  Shell.UpdateStatus(nil);
  Pump;
  var Preview := NotesEditor.Parent.FindComponent('MarkdownPreview');
  { the buttons, clicked with the mouse's messages: a button whose command is not found is drawn and does nothing }
  var ClickTool := procedure(const AName: string)
    begin
      { Undo is greyed until there is something to undo: the shell's tick }
      Shell.RefreshCommandStates;
      { a bar filled anew has its buttons' places once it is painted }
      Shell.Update;
      Pump;
      for var I := 0 to Shell.CodeTools.Items.Count - 1 do
        if Shell.CodeTools.Items[I].Name = AName then
        begin
          var Bounds := Shell.CodeTools.Items[I].Bounds;
          var Middle := Point(Bounds.Left + Bounds.Width div 2, Bounds.Top + Bounds.Height div 2);
          Middle := Shell.CodeTools.ClientToScreen(Middle);
          Winapi.Windows.ScreenToClient(Shell.Handle, Middle);
          SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Middle.X, Middle.Y));
          SendMessage(Shell.Handle, WM_LBUTTONUP, 0, MakeLParam(Middle.X, Middle.Y));
          Exit;
        end;
    end;
  var MarkWrong := '';
  { a name with + is pressed twice }
  var MarkCheck := procedure(const AName: string; AFirst, ALast: Integer; const AWanted: string)
    begin
      NotesEditor.Text := 'one two' + #13#10 + 'three';
      NotesEditor.TextPosition := GetPosition(ALast, 0);
      NotesEditor.SelectionStartPosition := GetPosition(AFirst, 0);
      NotesEditor.SelectionEndPosition := GetPosition(ALast, 0);
      var Name := AName.Replace('+', '');
      ClickTool('markdown.' + Name);
      if Name <> AName then
        ClickTool('markdown.' + Name);
      var Got := NotesEditor.Text.TrimRight.Replace(#13#10, '/');
      if Got <> AWanted then
        MarkWrong := MarkWrong + AName + ': ' + Got + ' ';
      if Name = AName then
      begin
        ClickTool('edit.undo');
        if NotesEditor.Text.TrimRight.Replace(#13#10, '/') <> 'one two/three' then
          MarkWrong := MarkWrong + AName + ' undone: ' + NotesEditor.Text.TrimRight.Replace(#13#10, '/') + ' ';
      end;
    end;
  MarkCheck('bold', 5, 8, 'one **two**/three');
  MarkCheck('bold+', 5, 8, 'one two/three');
  MarkCheck('italic', 6, 6, 'one *two*/three');
  MarkCheck('strikethrough', 5, 8, 'one ~~two~~/three');
  MarkCheck('code', 5, 8, 'one `two`/three');
  MarkCheck('heading2', 3, 3, '## one two/three');
  MarkCheck('list', 5, 8, '- one two/three');
  MarkCheck('list+', 5, 8, 'one two/three');
  MarkCheck('numberedList', 1, 1, '1. one two/three');
  MarkCheck('taskList', 1, 1, '- [ ] one two/three');
  MarkCheck('quote', 5, 8, '> one two/three');
  MarkCheck('link', 5, 8, 'one [two](url)/three');
  MarkCheck('codeBlock', 1, 1, '```/one two/```/three');
  MarkCheck('codeBlock+', 1, 1, 'one two/three');
  MarkCheck('rule', 1, 1, 'one two//---//three');
  Check('markdown tool bar: each button, twice, undone', MarkWrong = '', MarkWrong);
  ClickTool('view.markdownPreview');
  var ByButton := TMarkdownViewer(Preview).Visible and (Shell.CodeToolsMode = 6);
  ClickTool('view.markdownPreview');
  Check('markdown tool bar: preview and back', ByButton and NotesEditor.Visible and (Shell.CodeToolsMode = 5),
    Format('shown %s, text %s, bar %d', [BoolToStr(ByButton, True), BoolToStr(NotesEditor.Visible, True), Shell.CodeToolsMode]));
  { a file with LF line ends keeps them }
  TFile.WriteAllBytes(FileName, TEncoding.UTF8.GetBytes('one'#10'two'#10));
  NotesEditor.LoadFromFile(FileName);
  NotesEditor.TextPosition := GetPosition(1, 0);
  ClickTool('markdown.table');
  Check('markdown tool bar: the file''s line ends', NotesEditor.Text.Contains('---') and not NotesEditor.Text.Contains(#13), NotesEditor.Text);
  NotesEditor.Modified := False;
  ExecuteCommand('file.close');
  Shell.Width := WidthBefore;
  System.SysUtils.DeleteFile(FileName);
end;

procedure TestIssue;
begin
  { the error window's report: the error and the environment, no user's folder in it, and a page's marks taken as text }
  var Profile := ExcludeTrailingPathDelimiter(GetEnvironmentVariable('USERPROFILE'));
  var Issue := Shell.HelpArea.IssueText('<b> & ' + Profile + '\a.pas');
  var IssuePage := Shell.HelpArea.IssuePage('<b> & ' + Profile + '\a.pas');
  { looked at in a browser by hand }
  if GetEnvironmentVariable('LUMI_ISSUE_PAGE') <> '' then
    TFile.WriteAllText(GetEnvironmentVariable('LUMI_ISSUE_PAGE'), IssuePage, TEncoding.UTF8);
  Check('bug report: an error as an issue', Issue.Contains('<b> & %USERPROFILE%\a.pas') and Issue.Contains(IdeVersion) and
    IssuePage.Contains('&lt;b&gt; &amp; %USERPROFILE%') and not IssuePage.Contains(Profile) and
    Assigned(Vcl.Base.Forms.ErrorReportAction) and (Vcl.Base.Forms.ErrorReportCaption() <> ''), Issue);
end;

{ the editor's checks by name (LUMI_SELFTEST_ONLY=xmlDocKeys,commentTips): a change's own checks, alone }
function RunEditorTest(const AName: string; AEditor: TCodeEditor): Boolean;
begin
  Result := True;
  if SameText(AName, 'editorCommands') then
    TestEditorCommands(AEditor)
  else if SameText(AName, 'designer') then
    TestDesigner
  else if SameText(AName, 'build') then
    TestBuild
  else if SameText(AName, 'service') then
    TestServiceProject
  else if SameText(AName, 'packages') then
    TestPackages
  else if SameText(AName, 'testExplorer') then
    TestExplorer
  else if SameText(AName, 'projectFolders') then
    TestProjectFolders
  else if SameText(AName, 'unitTests') then
    TestUnitTests
  else if SameText(AName, 'userFlow') then
    TestUserFlow
  else if SameText(AName, 'fileMenu') then
    TestFileMenu
  else if SameText(AName, 'editMenus') then
    TestEditMenus
  else if SameText(AName, 'insight') then
    TestInsight
  else if SameText(AName, 'refactoring') then
    TestRefactoring(AEditor)
  else if SameText(AName, 'find') then
    TestFind
  else if SameText(AName, 'errorReport') then
  begin
    TestExceptionReport;
    TestErrorPlaces;
    TestIssue;
  end
  else if SameText(AName, 'markdown') then
    TestMarkdownTools
  else if SameText(AName, 'terms') then
    TestTerms
  else if SameText(AName, 'docking') then
    TestDocking
  else if SameText(AName, 'git') then
    TestGitAlone
  else if SameText(AName, 'inspector') then
    TestInspector
  else if SameText(AName, 'debugger') then
    TestDebugger
  else if SameText(AName, 'ctrlClick') then
    TestCtrlClickLinks(AEditor)
  else if SameText(AName, 'commentTips') then
    TestCommentTips(AEditor)
  else if SameText(AName, 'xmlDoc') then
    TestXmlDocCommand(AEditor)
  else if SameText(AName, 'xmlDocKeys') then
    TestXmlDocKeys(AEditor)
  else if SameText(AName, 'xmlDocCompletion') then
    TestXmlDocCompletion(AEditor)
  else if SameText(AName, 'insertedRows') then
    TestInsertedRowsPainted(AEditor)
  else if SameText(AName, 'onePopup') then
    TestOnePopup
  else if SameText(AName, 'menus') then
    TestMenus
  else if SameText(AName, 'stringsDialog') then
    TestStringsDialog
  else if SameText(AName, 'flowchart') then
    TestFlowchart
  else if SameText(AName, 'modelTab') then
    TestModelTab(AEditor)
  else if SameText(AName, 'refactorings') then
    TestRefactorings(AEditor)
  else if SameText(AName, 'projectFolders') then
    TestProjectFolders
  else if SameText(AName, 'projectMenu') then
    TestProjectMenu
  else if SameText(AName, 'componentMenu') then
    TestComponentMenu
  else if SameText(AName, 'toolsMenu') then
    TestToolsMenu
  else if SameText(AName, 'repository') then
    TestRepository
  else if SameText(AName, 'windowMenu') then
    TestWindowMenu
  else if SameText(AName, 'statusLine') then
    TestStatusLine
  else if SameText(AName, 'themeEditor') then
    TestThemeEditor
  else if SameText(AName, 'languageEditor') then
    TestLanguageEditor
  else if SameText(AName, 'formatter') then
    TestFormatter
  else if SameText(AName, 'manual') then
    TestManual
  else
    Result := False;
end;

{ a part by its name, on Shapes.pas; the project's folder, the page in front and the unit's text are after it what
  they were - the part after it works on them (one that left another project open made the next one fail) }
function RunPart(const AName: string; var AEditor: TCodeEditor): Boolean;
begin
  var Folder := Shell.FFolder;
  var Page := Shell.Tabs.ActivePage;
  var Text := AEditor.Text;
  { the IDE this program's active window (the user's window in front stays): hints ask for the active form }
  SetActiveWindow(Shell.Handle);
  { its unit in front: a part works on the page the user would see }
  for var I := 0 to Shell.Tabs.PageCount - 1 do
    if Shell.Tabs.Pages[I].ContainsControl(AEditor) then
      Shell.Tabs.ActivePage := Shell.Tabs.Pages[I];
  Pump;
  Result := RunEditorTest(AName, AEditor);
  if not SameText(Shell.FFolder, Folder) then
    Shell.OpenFolder(Folder);
  { a part that closed the project (userFlow) closed the unit too: opened again }
  AEditor := Shell.OpenFile(TPath.Combine(Folder, 'Shapes.pas'));
  for var I := 0 to Shell.Tabs.PageCount - 1 do
    if Shell.Tabs.Pages[I] = Page then
      Shell.Tabs.ActivePage := Page;
  AEditor.Text := Text;
  AEditor.TextPosition := GetPosition(1, 0);
  Pump;
end;

procedure RunSelfTest(AShell: TIdeShell);
begin
  Shell := AShell;
  { this run's report alone }
  DeleteFile(ParamStr(1) + '.txt');
  RunStartedAt := GetTickCount64;
  LastCheckAt := RunStartedAt;

  { the command router: every id routed is a registered command, every menu command with a handler is routed }
  var Unregistered := '';
  for var Id in Shell.Router.Ids do
    if FindCommand(Id) = nil then
      Unregistered += Id + ' ';

  Check('command router', (Length(Shell.Router.Ids) >= 211) and (Unregistered = ''),
    Format('%d routed, unregistered: %s', [Length(Shell.Router.Ids), Unregistered]));
  { a test run: nothing of the user's is read or written (options, recent projects, the session), no window
    waits for them, the mouse and keys stay theirs }
  Vcl.Base.Forms.Application.Unattended := True;
  Shell.Options := TIdeOptions.Defaults;
  { what the run makes (a project it builds, scratch folders) goes beside its result file: the test
    runner's folder in the project's out, not the system's temporary folder }
  var RunDir := ExtractFilePath(ExpandFileName(ParamStr(1)));
  var Project := TPath.Combine(RunDir, 'sc-ide-' + IntToStr(GetTickCount64));
  ForceDirectories(Project);
  var MainFile := TPath.Combine(Project, 'Hello.pas');
  var Only := GetEnvironmentVariable('LUMI_SELFTEST_ONLY');
  TFile.WriteAllText(ProjectFileFor(Project), '{ "main": "Hello.pas", "paths": ["."] }');
  TFile.WriteAllText(MainFile, 'program Hello;' + sLineBreak + sLineBreak + 'begin' + sLineBreak +
    '  WriteLn(Greeting);' + sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);
  try
    Shell.Show;
    Pump;
    Shell.OpenFolder(Project);
    Pump;
    if Only <> '' then
    begin
      { the named checks alone, in Shapes.pas (a tip names the file) }
      var OnlyFile := TPath.Combine(Project, 'Shapes.pas');
      TFile.WriteAllText(OnlyFile, ShapesText, TEncoding.UTF8);
      TFile.WriteAllText(MainFile, HelloText, TEncoding.UTF8);
      var OnlyEditor := Shell.OpenFile(OnlyFile);
      for var Name in Only.Split([',']) do
        if not RunPart(Trim(Name), OnlyEditor) then
          Check('only ' + Trim(Name), False, 'no such check');
      OnlyEditor.Modified := False;
      Exit;
    end;
    var Root := TTreeNode(Shell.Tree.RootNodes.Items[0]);
    { nothing listed: Hello.pas is the program (Project > View Source), .lumiproj the project itself (the nodes
      that are no file - build configurations, target platforms - aside) }
    var FileNodes := 0;
    for var Index := 0 to Root.Children.Count - 1 do
      if TTreeNode(Root.Children.Items[Index]).Tag = 0 then
        Inc(FileNodes);
    Check('project', FileNodes = 0, 'files=' + IntToStr(FileNodes));

    { Delphi's project manager: Build Configurations (the active one bold) and Target Platforms first; a double
      click on a configuration makes it the active one }
    var ProjectText := TFile.ReadAllText(ProjectFileFor(Project));
    var ConfigurationsNode := TTreeNode(Root.Children.Items[0]);
    var PlatformsNode := TTreeNode(Root.Children.Items[1]);
    var NodesMade := (ConfigurationsNode.Tag = ProjectNodeConfigurations) and (ConfigurationsNode.Children.Count = 2) and
      TTreeNode(ConfigurationsNode.Children.Items[0]).Bold and (PlatformsNode.Tag = ProjectNodePlatforms) and
      (PlatformsNode.Children.Count = 2) and TTreeNode(PlatformsNode.Children.Items[0]).Bold;
    Shell.TreeNodeDblClick(TTreeNode(ConfigurationsNode.Children.Items[1]));
    var ActiveChosen := Shell.ProjectArea.ActiveConfiguration(Project);
    Root := TTreeNode(Shell.Tree.RootNodes.Items[0]);
    var ReleaseBold := TTreeNode(TTreeNode(Root.Children.Items[0]).Children.Items[1]).Bold;
    var ConfigurationsText := TTreeNode(Root.Children.Items[0]).Text;
    TFile.WriteAllText(ProjectFileFor(Project), ProjectText);
    Shell.FillProjectTree;
    Root := TTreeNode(Shell.Tree.RootNodes.Items[0]);
    Check('project tree: build configurations and platforms', NodesMade and (ActiveChosen = 'Release') and ReleaseBold and
      ConfigurationsText.EndsWith('(Release)'), ConfigurationsText + ' active=' + ActiveChosen);

    { the program: Project > View Source (Delphi's; it is not in the tree) }
    ExecuteCommand('project.viewSource');
    Pump;
    var Editor := Shell.ActiveEditor;
    Check('open', Assigned(Editor) and (Editor.Lines.Count >= 5),
      if Assigned(Editor) then 'lines=' + IntToStr(Editor.Lines.Count) else 'no editor');
    ExecuteCommand('project.viewSource');
    Pump;
    Check('one tab', Shell.Tabs.PageCount = 1, 'tabs=' + IntToStr(Shell.Tabs.PageCount));

    { typed as the keyboard sends it, then Ctrl+S }
    Editor.SetFocus;
    Pump;
    TypeKeys('// 수정 ');
    { Ctrl+S: the shell's key handler with Ctrl down (a real Ctrl press would
      mix with the user's keyboard) }
    var SaveKey: Word := Ord('S');
    Shell.ShellKeyDown(Shell, SaveKey, [ssCtrl]);
    Pump;
    var OnDisk := TFile.ReadAllText(MainFile, TEncoding.UTF8);
    Check('save', OnDisk.StartsWith('// 수정 program Hello;'), 'file starts "' + Copy(OnDisk, 1, 24) + '"');

    { F9: Greeting is not declared - the build fails with it on line 4 }
    var BuildKey: Word := VK_F9;
    Shell.ShellKeyDown(Shell, BuildKey, []);
    Pump;
    Check('build fails', not Shell.LastBuildOk and (Shell.MessageArea.Errors.Items.Count > 0) and
      (Pos('Greeting', Shell.MessageArea.Errors.Items[0].Caption) > 0),
      if Shell.MessageArea.Errors.Items.Count > 0 then 'first="' + Shell.MessageArea.Errors.Items[0].Caption + '"' else 'no diagnostics');

    { the double click on the error: the caret goes to its line }
    Shell.MessageArea.ErrorDblClick(Shell.MessageArea.Errors, 0);
    Pump;
    Check('go to error', Editor.TextPosition.Line = 3, 'caret line ' + IntToStr(Editor.TextPosition.Line + 1));
    Check('error list counts', (Shell.MessageArea.ErrorsTitle <> SRes(@SPanelErrors)) and (Pos(SRes(@SPanelErrors), Shell.MessageArea.ErrorsTitle) = 1), Shell.MessageArea.ErrorsTitle);

    { the fix, saved, and the build passes }
    Editor.Text := HelloText;
    Shell.SaveActive;
    Shell.ProjectArea.BuildProject;
    Pump;
    Check('build passes', Shell.LastBuildOk and (Length(Shell.FDiagnostics) = 0),
      Format('ok=%s diagnostics=%d', [BoolToStr(Shell.LastBuildOk, True), Length(Shell.FDiagnostics)]));
    Check('inspector', Shell.Inspector.Component = nil, 'a unit''s code: nothing inspected (Delphi''s)');

    { both first languages: the titles follow a change at once }
    Shell.SetLanguage('ko');
    Pump;
    TestDockSplitter;
    { the tool palette: pages, a filter (prefix matches first, a mask), a folded page }
    var PaletteAll := string.Join(',', Shell.Palette.VisibleNames);
    Shell.Palette.Filter := 'ed';
    var PaletteFiltered := string.Join(',', Shell.Palette.VisibleNames);
    Shell.Palette.Filter := '*box';
    var PaletteMasked := string.Join(',', Shell.Palette.VisibleNames);
    Shell.Palette.Filter := '';
    Shell.Palette.FoldPage('Standard', True);
    var PaletteFolded := string.Join(',', Shell.Palette.VisibleNames);
    Shell.Palette.FoldPage('Standard', False);
    Check('tool palette', PaletteAll.StartsWith('[Standard],TMenuBar,TPopupMenu,TLabel,TEdit,TMemo,TButton') and (Pos('<path', FormClassIcon(Vcl.Buttons.TButton)) > 0) and
      PaletteFiltered.StartsWith('TEdit') and PaletteMasked.StartsWith('TCheckBox,TListBox,TComboBox,TGroupBox,TScrollBox,') and
      PaletteMasked.Contains(',TDBComboBox,') and not PaletteMasked.Contains('TEdit') and
      not PaletteFolded.Contains('TLabel') and PaletteFolded.StartsWith('[Standard],[Additional]'),
      PaletteAll + ' | ' + PaletteFiltered + ' | ' + PaletteMasked + ' | ' + PaletteFolded);
    Check('VCL component base classes',
      (Vcl.Buttons.TButton.ClassParent = Vcl.Buttons.TCustomButton) and
      (Vcl.CheckControls.TCheckBox.ClassParent = Vcl.CheckControls.TCustomCheckBox) and
      (Vcl.CheckControls.TGroupBox.ClassParent = Vcl.CheckControls.TCustomGroupBox) and
      (Vcl.ComboBox.TComboBox.ClassParent = Vcl.ComboBox.TCustomComboBox) and
      (Vcl.Edit.TEdit.ClassParent = Vcl.Edit.TCustomEdit) and
      (Vcl.ListBox.TListBox.ClassParent = Vcl.ListBox.TCustomListBox) and
      (Vcl.ListView.TListView.ClassParent = Vcl.ListView.TCustomListView) and
      (Vcl.Memo.TMemo.ClassParent = Vcl.Memo.TCustomMemo) and
      (Vcl.Panel.TPanel.ClassParent = Vcl.Panel.TCustomPanel) and
      (Vcl.RadioGroup.TRadioGroup.ClassParent = Vcl.RadioGroup.TCustomRadioGroup) and
      (Vcl.TabControl.TTabControl.ClassParent = Vcl.TabControl.TCustomTabControl), '');
    var AncestryDifferences := '';
    for var Entry in [
      'TFlowPanel=TCustomFlowPanel', 'TGridPanel=TCustomGridPanel', 'TStatusBar=TCustomStatusBar',
      'TUpDown=TCustomUpDown', 'TSpeedButton=TCustomSpeedButton', 'TLinkLabel=TCustomLinkLabel',
      'TLabel=TCustomLabel', 'TMaskEdit=TCustomMaskEdit', 'TTaskDialog=TCustomTaskDialog',
      'TDBCheckBox=TCustomCheckBox', 'TDBComboBox=TCustomComboBox', 'TDBGrid=TCustomDBGrid',
      'TDBListBox=TCustomListBox', 'TDBMemo=TCustomMemo', 'TDBNavigator=TBaseNavigator', 'TDBText=TCustomLabel'] do
    begin
      var Pair := Entry.Split(['=']);
      var Registered := GetClass(Pair[0]);
      if (Registered = nil) or (Registered.ClassParent.ClassName <> Pair[1]) then
        AncestryDifferences := AncestryDifferences + Entry + ' ';
    end;
    Check('additional VCL component base classes', AncestryDifferences = '', AncestryDifferences);
    { a component's description (registered by its design package): the row's tooltip, under its name }
    var PaletteNames := Shell.Palette.VisibleNames;
    var ButtonAt := -1;
    for var Index := 0 to High(PaletteNames) do
      if PaletteNames[Index] = 'TButton' then
        ButtonAt := Index;
    var ButtonHint := Shell.Palette.RowHint(ButtonAt);
    var ButtonDescription := ComponentDescription(Vcl.Buttons.TButton);
    Check('palette: a component''s description', (ButtonDescription <> '') and ButtonHint.StartsWith('TButton') and
      ButtonHint.Contains(ButtonDescription) and (ComponentDescription(Vcl.Base.StdCtrls.TImage) <> ''), ButtonHint);
    { the list dialogs' filter: part of the name, or a mask }
    var Probe := TListChoice.Create;
    Probe.Dialog := Vcl.WinForms.TWinForm.CreateNew(nil);
    try
      Probe.Filter := TEdit.Create(Probe.Dialog);
      Probe.Filter.Parent := Probe.Dialog;
      Probe.List := TListBox.Create(Probe.Dialog);
      Probe.List.Parent := Probe.Dialog;
      Probe.Names := ['p\Form1.pas', 'p\Unit2.pas', 'p\Main.pas'];
      Probe.Filter.Text := 'form';
      Probe.Refill;
      var ByPart := Probe.List.Items.Count;
      Probe.Filter.Text := 'u*';
      Probe.Refill;
      Check('list filter', (ByPart = 1) and (Probe.List.Items.Count = 1) and (Probe.Shown[0] = 1),
        Format('%d %d', [ByPart, Probe.List.Items.Count]));
      { the Component List's rows: each its icon, the chosen one's description under the list }
      Probe.Detail := TLabel.Create(Probe.Dialog);
      Probe.Detail.Parent := Probe.Dialog;
      Probe.Icons := ['', 'palette.TButton', ''];
      Probe.Details := ['first', 'second', 'third'];
      Probe.Refill;
      Check('list icon and description', (Probe.List.Items[0].IconName = 'palette.TButton') and
        (Probe.Detail.Caption = 'second') and (Shell.Palette.IconSvgOf(Vcl.Buttons.TButton) <> ''),
        Probe.List.Items[0].IconName + ' / ' + Probe.Detail.Caption);
    finally
      Probe.Dialog.Free;
      Probe.Free;
    end;
    { the welcome page: its tab in front, links that are the File menu's commands }
    ExecuteCommand('view.welcomePage');
    var TabsBeforeClose := Shell.Tabs.PageCount;
    var CloseAllowed := True;
    Shell.TabBeforeClose(Shell.Tabs, Shell.Tabs.TabIndex, CloseAllowed);
    Check('tab close button', (Shell.Tabs.PageCount = TabsBeforeClose - 1) and not CloseAllowed and (Shell.StartPage.WelcomeTab = nil),
      Format('%d -> %d', [TabsBeforeClose, Shell.Tabs.PageCount]));
    ExecuteCommand('view.welcomePage');
    var WelcomeLinks := '';
    if Assigned(Shell.StartPage.Welcome) then
      for var Link in Shell.StartPage.Welcome.Items do
        if Link.CommandId <> '' then
          WelcomeLinks := WelcomeLinks + Link.CommandId + ' ';
    { the welcome page the first tab, before a tab opened after it and one dragged to the front }
    var Later := Shell.Tabs.AddTab('later');
    Shell.Tabs.MoveTab(Shell.Tabs.IndexOfTab(Later), 0);
    var WelcomeFirst := Shell.Tabs.Pages[0] = Shell.StartPage.WelcomeTab;
    Shell.Tabs.CloseTab(Shell.Tabs.IndexOfTab(Later));
    Shell.Tabs.ActivePage := Shell.StartPage.WelcomeTab;
    Check('welcome page first', WelcomeFirst and Shell.StartPage.WelcomeTab.Pinned, Shell.Tabs.Pages[0].Caption);
    Check('welcome page', Assigned(Shell.StartPage.WelcomeTab) and (Shell.Tabs.ActivePage = Shell.StartPage.WelcomeTab) and
      (Pos('file.new.form', WelcomeLinks) > 0) and (Pos('file.openProject', WelcomeLinks) > 0) and
      (Shell.StartPage.Welcome.Title = 'lumiStudio'), WelcomeLinks);
    ExecuteCommand('file.close');
    Check('korean', (Shell.Panels[0].Title = '프로젝트') and (Pos('언어: ko', Shell.Output.MessageText) > 0),
      'project panel="' + Shell.Panels[0].Title + '"');
    Shell.SetLanguage('en');
    Pump;
    Check('english', (Shell.Panels[0].Title = 'Project') and (Shell.Panels[3].Title = 'Error List') and
      (Pos('Language: en', Shell.Output.MessageText) > 0), 'project panel="' + Shell.Panels[0].Title + '"');
    Shell.ProjectArea.BuildProject;
    Check('english sc text', SRes(@SInspectorHeaderPropText) = 'Name', 'inspector header="' + SRes(@SInspectorHeaderPropText) + '"');
    Check('english log', Pos('Build succeeded', Shell.Output.MessageText) > 0, 'last="' +
      Trim(Copy(Shell.Output.MessageText, Length(Shell.Output.MessageText) - 40, 41)) + '"');
    var FirstOutputRow := Shell.Output.Items.Count;
    Shell.Log('output warning' + sLineBreak + 'output continuation', okWarning);
    Shell.Log('output error', okError);
    Check('structured output',
      (Shell.Output.Columns.Count = 4) and (Shell.Output.Columns[0].Caption = 'Time') and
      (Shell.Output.Items.Count = FirstOutputRow + 3) and
      (Length(Shell.Output.Items[FirstOutputRow].Caption) = 8) and
      (Shell.Output.Items[FirstOutputRow].SubItems[0] = 'Warning') and
      (Shell.Output.Items[FirstOutputRow + 1].SubItems[1] = 'output continuation') and
      (Shell.Output.Items[FirstOutputRow + 2].SubItems[0] = 'Error'),
      Shell.Output.Items[FirstOutputRow].Caption);
    { a message with its place: the row knows the file, the line and the code, and shows them }
    var PlacedRow := Shell.Output.Items.Count;
    var PlacedEntry := TOutputEntry.Create;
    PlacedEntry.FileName := ParamStr(0);
    PlacedEntry.Line := 7;
    PlacedEntry.Code := 'LUMI9999';
    Shell.LogEntry('placed message', okWarning, PlacedEntry);
    var Commanded := TOutputEntry.Create;
    Commanded.Command := 'view.debug.memoryLeaks';
    Shell.LogEntry('commanded message', okInfo, Commanded);
    Check('output entries',
      (Shell.Output.Items.Count = PlacedRow + 2) and
      (Shell.Output.Items[PlacedRow].SubItems[2] = ExtractFileName(ParamStr(0)) + '(7) LUMI9999') and
      (Shell.Output.Items[PlacedRow].Data is TOutputEntry) and
      (TOutputEntry(Shell.Output.Items[PlacedRow].Data).Line = 7) and
      (Shell.Output.Items[PlacedRow + 1].SubItems[2] = '') and
      (TOutputEntry(Shell.Output.Items[PlacedRow + 1].Data).Command = 'view.debug.memoryLeaks') and
      (Shell.Output.Items[FirstOutputRow].Data = nil),
      Shell.Output.Items[PlacedRow].SubItems[2]);
    Shell.ShowBottomPanel('output');
    Pump;
    Shell.Output.SelectedIndex := Shell.Output.Items.Count - 1;
    var CheckOutputMenu := function(const AAt: TPoint; AClear: Boolean): Boolean
      begin
        var Works := False;
        Shell.PanelPopupFor := '';
        Vcl.Base.Forms.Queue(procedure
          begin
            var Popup := Shell.PanelPopup;
            if HasActivePopup and (Shell.PanelPopupFor = 'output') and Assigned(Popup) then
              Works := Popup.Items[0].Enabled and Popup.Items[1].Enabled and Popup.Items[3].Enabled;
            CloseAllBarPopups;
            if Works and AClear then
              Popup.Items[3].DoClick(nil);
          end);
        var ClickParam := LPARAM(Word(AAt.X) or (Cardinal(Word(AAt.Y)) shl 16));
        SendMessage(Shell.Handle, WM_CONTEXTMENU, Shell.Handle, ClickParam);
        Pump;
        Result := Works;
      end;
    var OutputMenuWorks := CheckOutputMenu(Shell.Output.PixelsToScreen(Point(40, 40)), False);
    var DockTabMenuWorks := False;
    var OutputPanel := Shell.PanelById('output');
    if (OutputPanel.Parent is TPageTabSheet) and (OutputPanel.Parent.Parent is TDockTabControl) then
    begin
      var DockTabs := TDockTabControl(OutputPanel.Parent.Parent);
      var OutputTab := DockTabs.TabScreenRect(DockTabs.IndexOfTab(TPageTabSheet(OutputPanel.Parent)));
      if OutputTab.Width > 0 then
        DockTabMenuWorks := CheckOutputMenu(DockTabs.PixelsToScreen(
          Point((OutputTab.Left + OutputTab.Right) div 2, (OutputTab.Top + OutputTab.Bottom) div 2)), True);
    end;
    Check('output context menu and clear all', OutputMenuWorks and DockTabMenuWorks and (Shell.Output.Items.Count = 0),
      Format('list=%s tab=%s rows=%d', [BoolToStr(OutputMenuWorks, True), BoolToStr(DockTabMenuWorks, True),
        Shell.Output.Items.Count]));
    TestCompactDock(OutputPanel);
    TestTabMenu;
    { the menu and the tool bar, in English now; the language menu turns it back }
    Check('menu', (Shell.Menu.Items.Count = 11) and (Shell.Menu.Items[0].Caption = '&File') and
      (Shell.Menu.Items[10].Caption = '&Help') and (FindCommand('file.save').Shortcut = 'Ctrl+S'),
      'menus=' + IntToStr(Shell.Menu.Items.Count) + ' first="' + Shell.Menu.Items[0].Caption + '"');
    { a menu opens inside the IDE window (its overlay layer, as GPUI): no window of its own, the activation
      does not move (the frame flickered between menus) }
    var MenuInside := False;
    var MenuOpened := False;
    Vcl.Base.Forms.Queue(procedure
      begin
        MenuOpened := HasActivePopup;
        MenuInside := ActivePopupsShownInside;
        { the picture of it, beside the result (menu.bmp) }
        Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'menu.bmp');
        CloseAllBarPopups;
      end);
    Shell.Menu.DropDown(0);
    Pump;
    { a menu has a window of its own (Windows' menus' behaviour, SC's; GMenusInsideWindow keeps the overlay
      way off) - the frame's flicker is the WM_NCACTIVATE guard's }
    Check('menu opens', MenuOpened and not MenuInside and not HasActivePopup,
      'opened=' + BoolToStr(MenuOpened, True) + ' inside=' + BoolToStr(MenuInside, True));
    { every dialog in a window of its own, small or large (2026-12-20: its size decided nothing); one that asks for it
      (ModalInside = miInside) inside the IDE window - a dimmed window behind it, Esc cancels it and Enter takes its
      default button (out: dialog.bmp) }
    var LargeDialog := Shell.ModalDialog('Large', dsLarge);
    var SmallDialog := Shell.ModalDialog('Small', dsSmall);
    var LargeInWindow := not Assigned(LargeDialog.ModalHost);
    var SmallInWindow := not Assigned(SmallDialog.ModalHost);
    LargeDialog.Free;
    SmallDialog.Free;
    var InsideDialog := Shell.ModalDialog('Inside', dsSmall);
    var DialogInside := False;
    var Cancelled := False;
    var Accepted := False;
    try
      InsideDialog.ModalInside := miInside;
      var InsideText := Vcl.Edit.TEdit.Create(InsideDialog);
      InsideText.Parent := InsideDialog;
      InsideDialog.ActiveControl := InsideText;
      Shell.DialogButtons(InsideDialog);
      Shell.ArrangeDialog(InsideDialog, []);
      Vcl.Base.Forms.Queue(procedure
        begin
          DialogInside := Assigned(Vcl.Base.Controls.TWinControl(Shell).ModalScope);
          Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'dialog.bmp');
          SendMessage(Shell.Handle, WM_KEYDOWN, VK_ESCAPE, 0);
        end);
      Cancelled := InsideDialog.ShowModal = mrCancel;
      Vcl.Base.Forms.Queue(procedure begin SendMessage(Shell.Handle, WM_KEYDOWN, VK_RETURN, 0); end);
      Accepted := InsideDialog.ShowModal = mrOk;
    finally
      InsideDialog.Free;
    end;
    Check('dialogs in a window, one asked inside the window', LargeInWindow and SmallInWindow and DialogInside and
      Cancelled and Accepted and not Assigned(Vcl.Base.Controls.TWinControl(Shell).ModalScope),
      Format('large in a window=%s small in a window=%s inside=%s esc=%s enter=%s', [BoolToStr(LargeInWindow, True),
        BoolToStr(SmallInWindow, True), BoolToStr(DialogInside, True), BoolToStr(Cancelled, True), BoolToStr(Accepted, True)]));
    { a hint inside the IDE window: on its overlay layer, no window of its own (out: hint.bmp) }
    var HintWindow := THintWindow.Create(nil);
    try
      var HintArea := HintWindow.CalcHintRect(300, 'Hint inside the window', nil);
      var HintAt := Vcl.Base.Controls.TControl(Shell).PixelsToScreen(Point(400, 300));
      HintArea.Offset(HintAt.X, HintAt.Y);
      HintWindow.ActivateHint(HintArea, 'Hint inside the window');
      Pump;
      var HintInside := Vcl.Base.Controls.TWinControl(Shell).IsOverlay(HintWindow);
      Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'hint.bmp');
      HintWindow.ReleaseHandle;
      Pump;
      Check('hint inside the window', HintInside and not Vcl.Base.Controls.TWinControl(Shell).IsOverlay(HintWindow),
        'inside=' + BoolToStr(HintInside, True));
      var LongHint := '<html><code>procedure ForEach(const AVisit: TProc)</code><hr dotted>' +
        'Visits loaded records from First to Eof with data controls disabled. On success it returns to First.';
      var Unwrapped := HintWindow.CalcHintRect(230, LongHint, nil);
      HintWindow.WrapContent := True;
      var Wrapped := HintWindow.CalcHintRect(230, LongHint, nil);
      var ShortHint := HintWindow.CalcHintRect(230, 'Short hint', nil);
      var PlainText := StringOfChar('x', 140);
      var PlainWrapped := HintWindow.CalcHintRect(230, PlainText, nil);
      Check('code hint wraps within its maximum width', (Unwrapped.Width > 230) and
        (Wrapped.Width <= 230) and (Wrapped.Height > Unwrapped.Height) and (ShortHint.Width < 230) and
        (PlainWrapped.Width <= 230) and (PlainWrapped.Height > ShortHint.Height),
        Format('unwrapped %dx%d, wrapped %dx%d', [Unwrapped.Width, Unwrapped.Height, Wrapped.Width, Wrapped.Height]));
      Wrapped.Offset(HintAt.X, HintAt.Y);
      HintWindow.ActivateHint(Wrapped, LongHint);
      Pump;
      Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'code-hint-wrap.bmp');
      HintWindow.ReleaseHandle;
    finally
      HintWindow.Free;
    end;
    Check('tool bar', Shell.Tools.Items.Count >= 18, 'buttons=' + IntToStr(Shell.Tools.Items.Count));
    Check('commands', (Length(CommandIds) > 150) and (ExecuteCommand('refactor.rename') = 'null'),
      IntToStr(Length(CommandIds)) + ' commands');
    { the language Korean (Tools > Options > Language; its command, no menu item): the menus and panels made again
      in it }
    ExecuteCommand('tools.language.korean');
    Pump;
    Check('language command', (Shell.Menu.Items[0].Caption = '파일(&F)') and (Shell.Panels[0].Title = '프로젝트') and
      (CurrentLangCode = 'ko'), 'first menu="' + Shell.Menu.Items[0].Caption + '"');

    { a form file opens in the designer (its base form from the folder); the
      inspector follows the selection; a move saved is one line of the file }
    var Design := MainFormDesign;
    { the picture of the design (out: design.bmp) }
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'design.bmp');
    TestDesktops;
    TestToolBarCaptions;
    { several carets: the word at the caret, its next place, all of them; typing replaces each; carets above and below }
    { (the tab in front comes back after it: the designer's checks below want theirs) }
    var PageBeforeCarets := Shell.Tabs.ActivePage;
    var CaretEditor := Shell.OpenFile(TPath.Combine(Shell.FFolder, 'Hello.pas'));
    if Assigned(CaretEditor) then
    begin
      var CaretTextBefore := CaretEditor.Text;
      CaretEditor.Text := 'var Alpha, Beta: Integer;' + sLineBreak + 'begin' + sLineBreak + '  Alpha := Beta + Alpha;' + sLineBreak + 'end.';
      CaretEditor.TextPosition := GetPosition(6, 0);
      CaretEditor.SelectNextOccurrence;
      var WordPicked := CaretEditor.SelectedText;
      CaretEditor.SelectNextOccurrence;
      var AfterNext := CaretEditor.MultiCaretCount;
      CaretEditor.SelectNextOccurrence(True);
      var AfterAll := CaretEditor.MultiCaretCount;
      CaretEditor.CommandProcessor(TKeyCommands.Char, 'X', nil);
      var Typed := CaretEditor.Text;
      CaretEditor.ClearMultiCarets;
      CaretEditor.TextPosition := GetPosition(1, 1);
      CaretEditor.AddCaretVertically(True);
      var Vertical := CaretEditor.MultiCaretCount;
      CaretEditor.ClearMultiCarets;
      CaretEditor.Text := CaretTextBefore;
      CaretEditor.Modified := False;
      Check('several carets: next and all occurrences', (WordPicked = 'Alpha') and (AfterNext = 2) and (AfterAll = 3) and
        Typed.Contains('var X, Beta') and Typed.Contains('X := Beta + X;') and (Vertical = 2),
        Format('%s %d %d %d / %s', [WordPicked, AfterNext, AfterAll, Vertical, Typed.Replace(sLineBreak, ' | ')]));
      TestCtrlClickLinks(CaretEditor);
      TestXmlDocCommand(CaretEditor);
      TestInsertedRowsPainted(CaretEditor);
      TestXmlDocKeys(CaretEditor);
      TestXmlDocCompletion(CaretEditor);
    end
    else
      Check('several carets: next and all occurrences', False, 'no editor');
    if Assigned(PageBeforeCarets) then
      Shell.Tabs.ActivePage := PageBeforeCarets;
    Pump;
    TestDockOptions;
    { Tools > Options > Theme > the IDE's font: the panels take it, its picture (out: uifont.bmp), then the default again }
    var FontBefore := Shell.FileTree.Font.Name;
    { the designed form's own controls keep theirs }
    var DesignedFont := '';
    if (Length(Shell.FormDesigner.Designs) > 0) and (Shell.FormDesigner.Designs[0].Surface.ControlCount > 0) then
      DesignedFont := Shell.FormDesigner.Designs[0].Surface.Controls[0].Font.Name;
    Shell.Options.UIFont := 'Consolas';
    Shell.Options.UIFontSize := 11;
    Shell.Settings.ApplyOptions;
    Pump;
    var PanelFont := Shell.FileTree.Font.Name;
    var PanelSize := Shell.FileTree.Font.Size;
    var DesignedKept := (DesignedFont = '') or (Shell.FormDesigner.Designs[0].Surface.Controls[0].Font.Name = DesignedFont);
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'uifont.bmp');
    Shell.Options.UIFont := '';
    Shell.Options.UIFontSize := 0;
    Shell.Settings.ApplyOptions;
    Pump;
    Check('ui font', DesignedKept and (DesignedFont <> '') and (PanelFont = 'Consolas') and (PanelSize = 11) and (Shell.FileTree.Font.Name = FontBefore) and (Shell.MessageArea.Errors.Font.Name = FontBefore) and
      (TIdeOptions.FromJson('{"uiFont":"Arial","uiFontSize":10}').UIFont = 'Arial'), PanelFont + ' ' + IntToStr(PanelSize) + ' designed ' + DesignedFont + ' ' + BoolToStr(DesignedKept, True));
    { Tools > Options > Theme: dark, its picture (out: dark.bmp), then light again }
    Shell.Options.Theme := 'dark';
    Shell.Settings.ApplyOptions;
    Pump;
    var WentDark := Vcl.Themes.IsDarkTheme;
    Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'dark.bmp');
    Shell.Options.Theme := 'light';
    Shell.Settings.ApplyOptions;
    Pump;
    Check('theme: dark and back', WentDark and not Vcl.Themes.IsDarkTheme and
      (TIdeOptions.FromJson('{"theme":"dark"}').Theme = 'dark'), BoolToStr(WentDark, True));
    TestFormatter;
    TestDebuggerRules;
    { Import Delphi Settings: the newest BDS key's values (a test's lines, Delphi 13's names) - the editor's font,
      size, Pascal tab width, the designer's, the theme, the user's own tools (not Delphi's @(IDE, ...)), the
      closed projects; over the options only the parts asked for }
    var DelphiValues := TListValues.Create([
      DelphiRoot + '\23.0\Editor\Options|Editor Font=Old',
      DelphiRoot + '\37.0\Editor\Options|Editor Font=D2Coding',
      DelphiRoot + '\37.0\Editor\Options|Font Size=11',
      DelphiRoot + '\37.0\Editor\Source Options\Borland.EditOptions.Pascal|Tab Stops=3 5',
      DelphiRoot + '\37.0\Form Design|Grid Size X=8',
      DelphiRoot + '\37.0\Form Design|Display Grid=False',
      DelphiRoot + '\37.0\Form Design|Use Designer Guidelines=True',
      DelphiRoot + '\37.0\Theme|Theme=Dark',
      DelphiRoot + '\37.0\Transfer\@(IDE, sRSConsole)|Title=@(IDE, sRSConsole)',
      DelphiRoot + '\37.0\Transfer\@(IDE, sRSConsole)|Path=rsconsole.exe',
      DelphiRoot + '\37.0\Transfer\Mine|Title=My Tool',
      DelphiRoot + '\37.0\Transfer\Mine|Path=C:\Tools\mine.exe',
      DelphiRoot + '\37.0\Closed Projects|File_0=TProjectModule,''C:\Work\App\App.dproj'',0',
      DelphiRoot + '\37.0\Closed Projects|File_1=TProjectModule,''D:\Other\Other.dproj'',0']);
    var FromDelphi: TDelphiSettings;
    try
      FromDelphi := ReadDelphiSettings(DelphiValues);
    finally
      DelphiValues.Free;
    end;
    var EmptyValues := TListValues.Create([]);
    var NoDelphi := ReadDelphiSettings(EmptyValues);
    EmptyValues.Free;
    var DelphiOptions := TIdeOptions.Defaults;
    DelphiOverOptions(FromDelphi, [True, True, False, False, False], DelphiOptions);
    Check('import Delphi settings', (FromDelphi.Version = '37.0') and (FromDelphi.EditorFont = 'D2Coding') and
      (FromDelphi.TabWidth = 3) and (Length(FromDelphi.Tools) = 1) and (FromDelphi.Tools[0].Path = 'C:\Tools\mine.exe') and
      (Length(FromDelphi.Projects) = 2) and (FromDelphi.Projects[1] = 'D:\Other\Other.dproj') and
      (FromDelphi.Theme = 'dark') and (DelphiOptions.EditorFont = 'D2Coding') and (DelphiOptions.EditorFontSize = 11) and
      (DelphiOptions.TabWidth = 3) and (DelphiOptions.GridSize = 8) and not DelphiOptions.ShowGrid and
      (DelphiOptions.Theme = 'light') and (NoDelphi.Version = ''),
      Format('%s %s %d tools %d projects %d', [FromDelphi.Version, FromDelphi.EditorFont, FromDelphi.TabWidth,
      Length(FromDelphi.Tools), Length(FromDelphi.Projects)]));
    { the language in the options (the next start's): written, read back; the system's when none }
    var LanguageOptions := TIdeOptions.Defaults;
    LanguageOptions.Language := 'en';
    Check('options: the language kept', (TIdeOptions.FromJson(LanguageOptions.ToJson).Language = 'en') and
      (TIdeOptions.FromJson('{}').Language = ''), LanguageOptions.ToJson);
    TestFormDesigner;
    { the terminal panel: a shell in the project folder (when lumishell.dll is found: beside the IDE or on
      the path - bin, for a test build in out) }
    if FileSearch('lumishell.dll', ExtractFilePath(ParamStr(0)) + ';' + GetEnvironmentVariable('PATH')) <> '' then
    begin
      Shell.ShowTerminal;
      var Ready := GetTickCount64 + 3000;
      while not Shell.Terminal.IsAlive and (GetTickCount64 < Ready) do
      begin
        Application.ProcessMessages;
        Sleep(20);
      end;
      Check('terminal', Shell.Terminal.IsAlive, 'shell alive=' + BoolToStr(Shell.Terminal.IsAlive, True));
      Shell.Terminal.SendText('exit 4' + #13);
      var Gone := GetTickCount64 + 5000;
      while Shell.Terminal.IsAlive and (GetTickCount64 < Gone) do
      begin
        Application.ProcessMessages;
        Sleep(20);
      end;
      { the exit notice arrives as a message after the process is gone }
      var Ended := GetTickCount64;
      while Shell.Terminal.Active and (GetTickCount64 < Ended + 5000) do
      begin
        Application.ProcessMessages;
        Sleep(20);
      end;
      Check('terminal exit', not Shell.Terminal.IsAlive and (Shell.Terminal.ExitCode = 4),
        $'exit code={Shell.Terminal.ExitCode} active={Shell.Terminal.Active}, told after {GetTickCount64 - Ended} ms');
    end;
    { the structure of a unit: uses, types with their methods, routines; a node goes to its line }
    var ShapesFile := ExtractFilePath(MainFile) + 'Shapes.pas';
    TFile.WriteAllText(ShapesFile, ShapesText, TEncoding.UTF8);
    var ShapesEditor := Shell.OpenFile(ShapesFile);
    Pump;
    Shell.RefreshCodeStructure;
    var StructureRoot := TTreeNode(Shell.Structure.RootNodes[0]);
    var UsesCount := StructureRoot.Children[0].Children.Count;
    var ShapeNode := if StructureRoot.Children[1].Children.Count > 0 then StructureRoot.Children[1].Children[0] else nil;
    var Methods := if Assigned(ShapeNode) then ShapeNode.Children.Count else -1;
    var Routines := StructureRoot.Children[2].Children.Count;
    Check('code structure', (StructureRoot.Text = 'Shapes.pas') and (UsesCount = 2) and Assigned(ShapeNode) and
      (ShapeNode.Text = 'TShape') and (Methods = 1) and (Routines = 1),
      Format('uses=%d methods=%d routines=%d', [UsesCount, Methods, Routines]));
    if Assigned(ShapeNode) and (Methods = 1) then
    begin
      Shell.GoToStructureNode(ShapeNode.Children[0]);
      Pump;
      Check('structure goes to the line', ShapesEditor.TextPosition.Line = ShapeNode.Children[0].Tag - 1,
        Format('line %d, node %d', [ShapesEditor.TextPosition.Line + 1, ShapeNode.Children[0].Tag]));
    end;
    { the minimap preview: the mouse on the minimap's top shows the first lines beside it, off the minimap hides them }
    var MinimapWas := Shell.EditorsMinimap;
    Shell.EditorsMinimap := True;
    Shell.ApplyEditorView;
    Pump;
    { a point on the minimap: from the right, past the scroll bar and the search map }
    var MinimapX := ShapesEditor.ClientWidth - 1;
    while (MinimapX > ShapesEditor.ClientWidth - 400) and (ShapesEditor.MinimapTextLineAt(MinimapX, 1) < 0) do
      Dec(MinimapX);
    var LineAtMinimap := ShapesEditor.MinimapTextLineAt(MinimapX, 1);
    Shell.MinimapPreview.EditorMouseMove(ShapesEditor, [], MinimapX, 1);
    var PreviewShown := Shell.MinimapPreview.Showing and (Shell.MinimapPreview.ShownLine = 0) and
      Shell.MinimapPreview.View.Text.StartsWith(ShapesEditor.Lines[0]);
    { the editor keeps the focus: the window is not activated }
    var PreviewActive := Assigned(Shell.MinimapPreview.Window) and (GetActiveWindow = Shell.MinimapPreview.Window.Handle);
    var PreviewFocused := Assigned(Shell.MinimapPreview.View) and Shell.MinimapPreview.View.Focused;
    var PreviewNotActive := Assigned(Shell.MinimapPreview.Window) and not PreviewActive and not PreviewFocused;
    var PreviewText := if Assigned(Shell.MinimapPreview.View) then Shell.MinimapPreview.View.Text.Substring(0, 30) else '';
    Shell.MinimapPreview.EditorMouseMove(ShapesEditor, [], 10, 10);
    var PreviewHidden := not Shell.MinimapPreview.Showing;
    { the minimap's own close button: off for every editor and in the options, a large one too }
    var MinimapLargeWas := Shell.EditorsMinimapLarge;
    Shell.EditorsMinimapLarge := True;
    Shell.KeepEditorView;
    ShapesEditor.Invalidate;
    Pump;
    MinimapX := ShapesEditor.ClientWidth - 1;
    while (MinimapX > ShapesEditor.ClientWidth - 400) and (ShapesEditor.MinimapTextLineAt(MinimapX, 1) < 0) do
      Dec(MinimapX);
    TCodeEditorAccess(ShapesEditor).MouseDown(mbLeft, [ssLeft], MinimapX - 10, 10);
    Shell.Settings.ApplyOptions;
    Check('minimap: closed on it, it stays closed', not ShapesEditor.MinimapVisible and not Shell.EditorsMinimap and
      not Shell.Options.EditorMinimap, Format('%d of %d', [MinimapX, ShapesEditor.ClientWidth]));
    Shell.EditorsMinimapLarge := MinimapLargeWas;
    Shell.EditorsMinimap := MinimapWas;
    Shell.KeepEditorView;
    Check('minimap preview', PreviewShown and PreviewNotActive and PreviewHidden,
      $'{PreviewShown} {PreviewNotActive} {PreviewHidden} active {PreviewActive} focused {PreviewFocused} line {LineAtMinimap} at {MinimapX}: ' + PreviewText);
    { the fold commands: the methods' bodies folded (the class's declaration not), then all open again; the
      current block around the caret }
    var ShapesFoldRanges := '';
    for var RangeIndex := 0 to ShapesEditor.AllCodeFoldingRanges.AllCount - 1 do
      if Assigned(ShapesEditor.AllCodeFoldingRanges[RangeIndex]) then
        ShapesFoldRanges := ShapesFoldRanges + Format('%d-%d ', [ShapesEditor.AllCodeFoldingRanges[RangeIndex].FromLine,
          ShapesEditor.AllCodeFoldingRanges[RangeIndex].ToLine]);
    ExecuteCommand('editor.foldMethods');
    var FoldedLines := '';
    for var RangeIndex := 0 to ShapesEditor.AllCodeFoldingRanges.AllCount - 1 do
      if Assigned(ShapesEditor.AllCodeFoldingRanges[RangeIndex]) and ShapesEditor.AllCodeFoldingRanges[RangeIndex].Collapsed then
        FoldedLines := FoldedLines + IntToStr(ShapesEditor.AllCodeFoldingRanges[RangeIndex].FromLine) + ' ';
    ExecuteCommand('editor.unfoldAll');
    ShapesEditor.TextPosition := GetPosition(1, 22);
    ExecuteCommand('editor.foldCurrent');
    var CurrentFolded := '';
    for var RangeIndex := 0 to ShapesEditor.AllCodeFoldingRanges.AllCount - 1 do
      if Assigned(ShapesEditor.AllCodeFoldingRanges[RangeIndex]) and ShapesEditor.AllCodeFoldingRanges[RangeIndex].Collapsed then
        CurrentFolded := CurrentFolded + IntToStr(ShapesEditor.AllCodeFoldingRanges[RangeIndex].FromLine) + ' ';
    var CaretAfterFold := ShapesEditor.TextPosition.Line + 1;
    ExecuteCommand('editor.unfoldCurrent');
    var StillFolded := False;
    for var RangeIndex := 0 to ShapesEditor.AllCodeFoldingRanges.AllCount - 1 do
      if Assigned(ShapesEditor.AllCodeFoldingRanges[RangeIndex]) and ShapesEditor.AllCodeFoldingRanges[RangeIndex].Collapsed then
        StillFolded := True;
    Check('fold commands', (FoldedLines <> '') and not FoldedLines.Contains('9 ') and (CurrentFolded <> '') and not StillFolded,
      'ranges ' + ShapesFoldRanges + '/ methods ' + FoldedLines + '/ current ' + CurrentFolded + '/ caret ' + IntToStr(CaretAfterFold));
    { join and sort lines: the uses' two lines sorted, then joined; undone back }
    var LinesBefore := ShapesEditor.Text;
    ShapesEditor.SelectionStartPosition := GetPosition(1, 8);
    ShapesEditor.SelectionEndPosition := GetPosition(1, 11);
    ExecuteCommand('editor.sortLines');
    var SortedLines := ShapesEditor.Lines[8] + '|' + ShapesEditor.Lines[9] + '|' + ShapesEditor.Lines[10];
    ShapesEditor.SelectionStartPosition := GetPosition(1, 8);
    ShapesEditor.SelectionEndPosition := GetPosition(1, 10);
    ExecuteCommand('editor.joinLines');
    var JoinedLine := ShapesEditor.Lines[8];
    ShapesEditor.Text := LinesBefore;
    Check('join and sort lines', (SortedLines = '    procedure Draw;|  end;|  TShape = class') and
      (JoinedLine = '    procedure Draw; end;'), SortedLines + ' / ' + JoinedLine);
    { the structure follows the caret: in TShape.Draw's body its method under the class, in Area's body Area }
    ShapesEditor.TextPosition := GetPosition(1, 18);
    Shell.FollowCaretInStructure;
    var InDraw := if Assigned(Shell.Structure.SelectedNode) then Shell.Structure.SelectedNode.Text else '';
    ShapesEditor.TextPosition := GetPosition(1, 22);
    Shell.FollowCaretInStructure;
    var InArea := if Assigned(Shell.Structure.SelectedNode) then Shell.Structure.SelectedNode.Text else '';
    Check('structure follows the caret', (InDraw = 'Draw') and (InArea = 'Area'), InDraw + ' / ' + InArea);
    TestToolBars;
    { the palette has the non-visual ones too: TTimer on the System page }
    Check('palette: non-visual components', Pos('TTimer', string.Join(',', Shell.Palette.VisibleNames)) > 0,
      string.Join(',', Shell.Palette.VisibleNames));
    { the palette by use: TButton used twice, TLabel once - TButton first; back to palette order }
    Shell.Palette.UsageText := '';
    Shell.Palette.Used(Vcl.Labels.TLabel);
    Shell.Palette.Used(Vcl.Buttons.TButton);
    Shell.Palette.Used(Vcl.Buttons.TButton);
    Shell.Palette.Sort := psMostUsed;
    var ByUse := string.Join(',', Shell.Palette.VisibleNames);
    Shell.Palette.Sort := psPalette;
    Check('palette by use', (Pos('TButton', ByUse) > 0) and (Pos('TButton', ByUse) < Pos('TLabel', ByUse)) and
      (Pos('TButton=2', Shell.Palette.UsageText) > 0), ByUse + ' / ' + Shell.Palette.UsageText);
    { names by kind: TShape a type there (its unit open) }
    var KindEditor := Shell.EditorForFile(TPath.Combine(Project, 'Shapes.pas'));
    Check('names by kind', Assigned(KindEditor) and (Shell.CodeInsight.NameKind(KindEditor, 'TShape') = 't') and
      (Shell.CodeInsight.NameKind(KindEditor, 'begin') = #0), '');
    { locals by kind: Twice's AValue on its body line (Debuggee-like text in a scratch editor) }
    if Assigned(KindEditor) then
    begin
      var KindBefore := KindEditor.Text;
      KindEditor.Text := 'unit Shapes;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
        'function Twice(AValue: Integer): Integer;' + sLineBreak + 'var' + sLineBreak + '  Half: Integer;' + sLineBreak + 'begin' + sLineBreak +
        '  var Total := AValue;' + sLineBreak + '  Result := Total * 2;' + sLineBreak + 'end;' + sLineBreak + 'end.';
      Shell.EditorChanged(KindEditor);
      { as if the typing had paused }
      Shell.CodeInsight.NamesTick(nil);
      var LocalsOk := Shell.CodeInsight.IsLocalName(KindEditor, 8, 'AValue') and Shell.CodeInsight.IsLocalName(KindEditor, 8, 'Half') and
        Shell.CodeInsight.IsLocalName(KindEditor, 8, 'Total') and not Shell.CodeInsight.IsLocalName(KindEditor, 1, 'AValue') and
        not Shell.CodeInsight.IsLocalName(KindEditor, 8, 'Integer');
      KindEditor.Text := KindBefore;
      Shell.EditorChanged(KindEditor);
      Shell.CodeInsight.NamesTick(nil);
      Check('locals by kind', LocalsOk, '');
    end;
    TestMarkdownTools;
    { a Markdown file: its preview beside it, following an edit }
    var NotesFile := TPath.Combine(Project, 'Notes.md');
    TFile.WriteAllText(NotesFile, '# Title' + sLineBreak + sLineBreak + 'text', TEncoding.UTF8);
    var NotesEditor := Shell.OpenFile(NotesFile);
    var PreviewOk := False;
    if Assigned(NotesEditor) then
    begin
      NotesEditor.Text := '# Changed';
      Shell.EditorChanged(NotesEditor);
      var Preview := NotesEditor.Parent.FindComponent('MarkdownPreview');
      Shell.ArrangeViewTabs;
      var SourceTabs := (Shell.ViewTabs.Items.Count = 2) and (Shell.ViewTabs.Items[0].Caption = SRes(@SViewSource)) and
        (Shell.ViewTabs.TabIndex = 0) and NotesEditor.Visible and (Preview is TMarkdownViewer) and not TMarkdownViewer(Preview).Visible;
      var TabAllowed := True;
      Shell.ViewTabChange(Shell.ViewTabs, 1, TabAllowed);
      var PreviewTabs := SourceTabs and TMarkdownViewer(Preview).Visible and not NotesEditor.Visible;
      Check('markdown tabs: source, preview', PreviewTabs, '');
      { the bar over the editor is the file's kind's: a Markdown file's has no form / unit button }
      var BarNames := '';
      for var I := 0 to Shell.CodeTools.Items.Count - 1 do
        BarNames := BarNames + Shell.CodeTools.Items[I].Name + ' ';
      Check('markdown preview: its own tool bar', (Shell.CodeToolsMode = 6) and BarNames.Contains('view.markdownPreview') and
        not BarNames.Contains('view.toggleFormUnit'), BarNames);
      if GetEnvironmentVariable('LUMI_SHOT') = 'md' then
      begin
        TMarkdownViewer(Preview).Markdown := '# Changed' + sLineBreak + sLineBreak + 'A **bold** word and `code`.' + sLineBreak + sLineBreak +
          '- one' + sLineBreak + '- two';
        for var Wait := 1 to 30 do
        begin
          Sleep(100);
          Pump;
        end;
        Shell.SaveScreenshot(ExtractFilePath(ExpandFileName(ParamStr(1))) + 'md.bmp');
        TMarkdownViewer(Preview).Markdown := '# Changed';
      end;
      PreviewOk := (Preview is TMarkdownViewer) and (TMarkdownViewer(Preview).Markdown = '# Changed');
      { its page up (the Preview tab in front): the page says ready only once lumiwebview.dll has served it from the bundle (tar+zstd) }
      if Preview is TMarkdownViewer then
      begin
        var ReadyStarted := GetTickCount64;
        while not TMarkdownViewer(Preview).Ready and (GetTickCount64 - ReadyStarted < 15000) do
        begin
          Pump;
          Sleep(10);
        end;
        Check('markdown preview: its page from the bundle', TMarkdownViewer(Preview).Ready,
          Format('%d ms', [GetTickCount64 - ReadyStarted]));
      end;
      { its menu's link: the one the mouse was over, when the menu opens near it, none far from it }
      var Cursor := Mouse.CursorPos;
      Shell.MarkdownLinkHover(Preview, 'https://example.com/a', 'web', Cursor);
      var LinkNear := Shell.MarkdownMenuLink = 'https://example.com/a';
      Shell.MarkdownLinkHover(Preview, 'https://example.com/a', 'web', Point(Cursor.X + 400, Cursor.Y + 400));
      var LinkFar := Shell.MarkdownMenuLink = '';
      Shell.MarkdownLinkHover(Preview, '', '', Cursor);
      Check('markdown preview: the menu''s link', LinkNear and LinkFar, BoolToStr(LinkNear, True) + ' ' + BoolToStr(LinkFar, True));
      { View > Large Minimap: shown, wider, its characters larger; off: as before }
      var MinimapBefore := Shell.EditorsMinimap;
      ExecuteCommand('view.minimapLarge');
      var LargeOn := NotesEditor.MinimapVisible and (NotesEditor.Minimap.Width = 240) and (NotesEditor.Fonts.Minimap.Size = 2);
      ExecuteCommand('view.minimapLarge');
      var LargeOff := (NotesEditor.Minimap.Width = 140) and (NotesEditor.Fonts.Minimap.Size = 1);
      { Tools > Options > Editor Display: the part in view shaded or not }
      var ShadeWas := Shell.Options.EditorMinimapShade;
      Shell.Options.EditorMinimapShade := not ShadeWas;
      Shell.ApplyEditorView;
      var ShadeSet := NotesEditor.Minimap.Indicator.Shaded = not ShadeWas;
      Shell.Options.EditorMinimapShade := ShadeWas;
      Shell.ApplyEditorView;
      Check('minimap: the part in view as the option says', ShadeSet and (NotesEditor.Minimap.Indicator.Shaded = ShadeWas), '');
      Check('large minimap', LargeOn and LargeOff, BoolToStr(LargeOn, True) + ' ' + BoolToStr(LargeOff, True));

      { the menu kept it in the options: put back there too }
      Shell.EditorsMinimap := MinimapBefore;
      Shell.KeepEditorView;

      { the macro library: a macro recorded (one Z), saved, played twice, exported and imported under another name,
        moved, renamed, both deleted }
      var Macros := Shell.MacroLibrary;
      NotesEditor.MacroRecordToggle;
      NotesEditor.CommandProcessor(TKeyCommands.Char, 'Z', nil);
      NotesEditor.MacroRecordToggle;
      var ZCount := function: Integer begin Result := Length(NotesEditor.Text) - Length(NotesEditor.Text.Replace('Z', '')); end;
      var Saved := Macros.Save('SelfTestMacroA');
      var ZBefore := ZCount();
      var Played := Macros.Play('SelfTestMacroA', 2) and (ZCount() = ZBefore + 2);
      var ExportFile := ExtractFilePath(NotesFile) + 'SelfTestMacroB.tmac';
      var Copied := Macros.Export('SelfTestMacroA', ExportFile) and (Macros.Import(ExportFile) = 'SelfTestMacroB');
      TFile.Delete(ExportFile);
      var Moved := Macros.Move('SelfTestMacroB', -1) and
        (IndexText('SelfTestMacroB', Macros.Names) < IndexText('SelfTestMacroA', Macros.Names));
      var Renamed := Macros.Rename('SelfTestMacroA', 'SelfTestMacroC') and (IndexText('SelfTestMacroC', Macros.Names) >= 0);
      var Deleted := Macros.Delete('SelfTestMacroB') and Macros.Delete('SelfTestMacroC') and
        (IndexText('SelfTestMacroB', Macros.Names) < 0) and (IndexText('SelfTestMacroC', Macros.Names) < 0);
      NotesEditor.Modified := False;
      Check('macro library', Saved and Played and Copied and Moved and Renamed and Deleted,
        $'{Saved} {Played} {Copied} {Moved} {Renamed} {Deleted}');
      ExecuteCommand('file.close');
    end;
    TFile.Delete(NotesFile);
    Check('markdown preview', PreviewOk, '');

    { the package editor's sections: read past comments, a required package added before contains, a unit added and
      removed, the last required taken out with its section; package.info over the command server's way }
    var EditedPackage := TPath.Combine(Project, 'SelfTestPkg.fpk');
    TFile.WriteAllText(EditedPackage, '''
      package SelfTestPkg;

      { requires: not this one }
      contains
        First, // the first
        Second in 'Second.pas';

      end.
      ''', TEncoding.UTF8);
    var Entries := LumiPackageText.PackageEntries(TFile.ReadAllText(EditedPackage), PackageContains);
    var ReadOk := (Length(Entries) = 2) and (Entries[0] = 'First') and (Entries[1] = 'Second in ''Second.pas''');
    var RequiresOk := Shell.PackageEditor.AddRequires(EditedPackage, 'rtl') and
      (Pos('requires' + sLineBreak + '  rtl', TFile.ReadAllText(EditedPackage)) < Pos('contains', TFile.ReadAllText(EditedPackage)));
    var UnitOk := Shell.AddUnitToPackage(EditedPackage, TPath.Combine(Project, 'Third.pas')) and
      Shell.PackageEditor.Remove(EditedPackage, PackageContains, 'First');
    var Info := ExecuteCommand('package.info', '{"path":' + JsonValueText(EditedPackage) + '}');
    var InfoOk := (Pos('"Second in ''Second.pas''"', Info) > 0) and (Pos('"Third"', Info) > 0) and (Pos('"First"', Info) = 0) and
      (Pos('"rtl"', Info) > 0);
    var RemovedOk := Shell.PackageEditor.Remove(EditedPackage, PackageRequires, 'rtl') and
      (Length(LumiPackageText.PackageEntries(TFile.ReadAllText(EditedPackage), PackageRequires)) = 0) and
      (Pos('rtl', TFile.ReadAllText(EditedPackage)) = 0);
    { a comment that names a section is not that section; an entry goes with its own comment, the others' stay }
    var CommentedPackage := 'package P;'#10'{ it contains, and requires; }'#10'contains'#10'  A, // a'#10'  B, // b'#10'  C;'#10'end.';
    RemovedOk := RemovedOk and
      (WithPackageEntry(CommentedPackage, PackageContains, 'D') = CommentedPackage.Replace('C;', 'C,' + sLineBreak + '  D;')) and
      (WithoutPackageEntry(CommentedPackage, PackageContains, 'B') = CommentedPackage.Replace('B, // b'#10'  ', '')) and
      (WithoutPackageEntry(CommentedPackage, PackageContains, 'X') = CommentedPackage);
    { the editor's window on the package open in a tab: its two lists filled, closed again }
    { the IDE's events: a listener on module.* sees the package opened and closed; ide/events (the command server)
      gives them after a number, filtered }
    var Heard := '';
    var SeqBefore := LastEventSeq;
    var Listening := AddEventListener('module.opened,module.closed', procedure(const AName, ADataJson: string)
      begin
        if Pos('SelfTestPkg', ADataJson) > 0 then
          Heard := Heard + AName + ' ';
      end);
    var PackageTab := Shell.OpenFile(EditedPackage);
    Pump;
    var WindowLists := '';
    Vcl.Base.Forms.Queue(procedure
      begin
        { the dialog: a form the shell owns (ModalDialog), titled after the package; any other modal one closed too
          (a message box would stop the self-check) }
        for var ComponentIndex := Shell.ComponentCount - 1 downto 0 do
          if (Shell.Components[ComponentIndex] is Vcl.WinForms.TWinForm) and
            Vcl.WinForms.TWinForm(Shell.Components[ComponentIndex]).Modal then
          begin
            var Window := Vcl.WinForms.TWinForm(Shell.Components[ComponentIndex]);
            WindowLists := WindowLists + '[' + Window.Caption + '] ';
            for var ControlIndex := 0 to Window.ControlCount - 1 do
              if Window.Controls[ControlIndex] is TListView then
                WindowLists := WindowLists + IntToStr(TListView(Window.Controls[ControlIndex]).Items.Count) + ' ';
            Window.ModalResult := mrCancel;
          end;
      end);
    ExecuteCommand('component.packageEditor');
    var WindowOk := WindowLists.EndsWith('SelfTestPkg.fpk] 2 0 ') and (Pos('..', WindowLists) = 0);
    if Assigned(PackageTab) then
    begin
      PackageTab.Modified := False;
      ExecuteCommand('file.close');
    end;
    RemoveEventListener(Listening);
    var Polled := HandleCommandRequest('{"jsonrpc":"2.0","id":7,"method":"ide/events","params":{"since":' +
      IntToStr(SeqBefore) + ',"events":["module.closed"]}}');
    var EventsOk := (Heard = 'module.opened module.closed ') and (Pos('"name":"module.closed"', Polled) > 0) and
      (Pos('"name":"module.opened"', Polled) = 0) and (Pos('SelfTestPkg.fpk', Polled) > 0);
    Check('events: listener and ide/events', EventsOk, Heard + '| ' + Polled.Substring(0, 300));

    { the open API's one source (api\*.json -> IdeApiDefs): every command registered is a method there and every
      method is registered; a command's schema comes from it }
    var Defined := TStringList.Create;
    try
      Defined.Sorted := True;
      Defined.AddStrings(ApiMethodIds);
      var Undefined := '';
      var Registered := TStringList.Create;
      try
        Registered.Sorted := True;
        for var CommandId in CommandIds do
        begin
          { (the languages a user made have a command each: no methods) }
          if CommandId.StartsWith('tools.language.') and not MatchStr(CommandId, ['tools.language.korean', 'tools.language.english']) then
            Continue;
          Registered.Add(CommandId);
          if Defined.IndexOf(CommandId) < 0 then
            Undefined := Undefined + CommandId + ' ';
        end;

        var NotRegistered := '';
        for var MethodId in Defined do
          if Registered.IndexOf(MethodId) < 0 then
            NotRegistered := NotRegistered + MethodId + ' ';
        var BuildSchema := FindCommand('ide.build').Schema;
        Check('api definitions: commands and methods the same', (Undefined = '') and (NotRegistered = '') and
          (Pos('"wait"', BuildSchema) > 0), Format('%d methods; not defined: %s; not registered: %s; ide.build %s',
          [Defined.Count, Undefined, NotRegistered, BuildSchema]));
      finally
        Registered.Free;
      end;
    finally
      Defined.Free;
    end;
    TFile.Delete(EditedPackage);
    Check('package editor window', WindowOk, WindowLists);
    Check('package editor', ReadOk and RequiresOk and UnitOk and InfoOk and RemovedOk,
      $'{ReadOk} {RequiresOk} {UnitOk} {InfoOk} {RemovedOk} ' + Info);
    { the model view: Expand All has every class's members, Collapse All the classes alone }
    Shell.ModelViewer.Scope := msProject;
    ExecuteCommand('view.modelView.expandAll');
    var ExpandedSource := ModelSource(Shell.ModelViewer.BuildModel);
    ExecuteCommand('view.modelView.collapseAll');
    var CollapsedSource := ModelSource(Shell.ModelViewer.BuildModel);
    Shell.ModelViewer.MemberLimit := Insight.Diagram.DiagramMembers;
    Shell.ModelViewer.Scope := msUnit;
    { a member line: a method's "(" or a field's " : " }
    var ExpandedMembers := Length(ExpandedSource) - Length(ExpandedSource.Replace('(', ''));
    var CollapsedMembers := Length(CollapsedSource) - Length(CollapsedSource.Replace('(', '')) +
      Length(CollapsedSource) - Length(CollapsedSource.Replace(' : ', ''));
    Check('model view: expand all, collapse all', (Pos('classDiagram', ExpandedSource) > 0) and (ExpandedMembers > 0) and
      (Pos('classDiagram', CollapsedSource) > 0) and (CollapsedMembers = 0),
      IntToStr(ExpandedMembers) + ' / ' + CollapsedSource.Substring(0, 120));
    TestMetrics;
    { resources: a file added as one, written into .lumiproj and read back }
    var LogoFile := TPath.Combine(Project, 'logo.ico');
    TFile.WriteAllText(LogoFile, 'x');
    Shell.ProjectArea.WriteResources(Project, [Shell.ProjectArea.ResourceFor(Project, LogoFile)]);
    var ResourcesBack := Shell.ProjectArea.ReadResources(Project);
    Shell.ProjectArea.WriteResources(Project, nil);
    TFile.Delete(LogoFile);
    Check('project resources', (Length(ResourcesBack) = 1) and (ResourcesBack[0].Name = 'LOGO') and (ResourcesBack[0].Kind = 'ICON') and
      (ResourcesBack[0].FileName = 'logo.ico') and (Length(Shell.ProjectArea.ReadResources(Project)) = 0), '');
    { highlighting by kind: a style sheet opened in the editor is colored, its highlighter is there }
    var SheetFile := TPath.Combine(Project, 'app.css');
    TFile.WriteAllText(SheetFile, ':root { --accent: rgb(0 103 192); }'#10, TEncoding.UTF8);
    Shell.OpenFile(SheetFile);
    var Sheet := Shell.ActiveEditor;
    var SheetColored := Assigned(Sheet) and Assigned(Sheet.Highlighter) and Sheet.Highlighter.Loaded;
    { and the platform's form text (.form: its own highlighter, Highlighters\Lumi Form.json) }
    Check('form text highlighting', (HighlighterFor('Main.form') = 'Lumi Form') and
      FileExists(ExtractFilePath(ParamStr(0)) + 'Highlighters\Lumi Form.json'), HighlighterFor('Main.form'));
    Check('style sheet highlighting', (HighlighterFor(SheetFile) = 'CSS') and SheetColored and
      FileExists(ExtractFilePath(ParamStr(0)) + 'Highlighters\CSS.json'),
      if SheetColored then 'loaded' else 'not loaded');
    ExecuteCommand('file.close');
    { external tools: the macros filled in, the Tools menu's item there }
    var ToolsMenuBefore := Shell.Menu.Items[8].Items.Count;
    var Tool: TExternalTool;
    Tool.Title := 'Echo';
    Tool.Program_ := 'cmd.exe';
    Tool.Parameters := '/c echo $EDNAME $PROJECT';
    Shell.ExternalTools := [Tool];
    Shell.BuildMenu;
    var ToolsMenuAfter := Shell.Menu.Items[8].Items.Count;
    var Expanded := Shell.ExpandToolMacros('$PROJECT|$LINE');
    Shell.ExternalTools := nil;
    Shell.BuildMenu;
    Check('external tools', (ToolsMenuAfter = ToolsMenuBefore + 2) and Expanded.StartsWith(Project + '|'), Expanded);
    { the file explorer: the project folder's files (Hello.pas among them) }
    ExecuteCommand('view.fileExplorer');
    var FilesShown := '';
    if Shell.FileTree.RootNodes.Count > 0 then
    begin
      var FilesRoot := TTreeNode(Shell.FileTree.RootNodes.Items[0]);
      for var Index := 0 to FilesRoot.Children.Count - 1 do
        FilesShown := FilesShown + TTreeNode(FilesRoot.Children.Items[Index]).Text + ' ';
    end;
    Check('file explorer', (Pos('Hello.pas', FilesShown) > 0) and (Pos('.git', FilesShown) = 0), FilesShown);
    { the project's leak report: on by default, off in .lumiproj, then on again (the key gone) }
    var LeakOnBefore := Shell.LeakReportWanted(Shell.FFolder);
    Shell.WriteLeakReportWanted(Shell.FFolder, False);
    var LeakOff := not Shell.LeakReportWanted(Shell.FFolder);
    Shell.StartLeakReport(ParamStr(0));
    var LeakSkipped := Shell.LeakProgram = '';
    Shell.Runner.StopLeakReport;
    Shell.WriteLeakReportWanted(Shell.FFolder, True);
    var LeakKeyGone := not TFile.ReadAllText(ProjectFileFor(Shell.FFolder)).Contains('leakReport');
    Check('leak report option', LeakOnBefore and LeakOff and LeakSkipped and LeakKeyGone and Shell.LeakReportWanted(Shell.FFolder), '');
    { pinned folders: another root, then gone again; Source Files Only drops the others; Follow the Editor selects the
      active file }
    var PinFolder := TPath.Combine(TPath.GetTempPath, 'lumi-pin-test');
    ForceDirectories(PinFolder);
    TFile.WriteAllText(TPath.Combine(PinFolder, 'Pinned.pas'), 'unit Pinned; interface implementation end.');
    TFile.WriteAllText(TPath.Combine(PinFolder, 'notes.txt'), 'notes');
    var PinnedBefore := Shell.Options.FilesPinned;
    Shell.FilesPin(PinFolder);
    var RootsPinned := Shell.FileTree.RootNodes.Count;
    var PinnedRootNode := if RootsPinned > 1 then Shell.FileTree.RootNodes[RootsPinned - 1] else nil;
    var PinnedFiles := if Assigned(PinnedRootNode) then PinnedRootNode.Children.Count else -1;
    Shell.Options.FilesSourceOnly := True;
    Shell.RefreshFileExplorer;
    PinnedRootNode := if Shell.FileTree.RootNodes.Count > 1 then Shell.FileTree.RootNodes[Shell.FileTree.RootNodes.Count - 1] else nil;
    var SourceOnlyFiles := if Assigned(PinnedRootNode) then PinnedRootNode.Children.Count else -1;
    Shell.Options.FilesSourceOnly := False;
    Shell.FilesUnpin(PinFolder);
    var RootsAfter := Shell.FileTree.RootNodes.Count;
    Shell.Options.FilesPinned := PinnedBefore;
    Shell.Settings.SaveOptions;
    TDirectory.Delete(PinFolder, True);
    Check('file explorer: pinned folders and Show', (RootsPinned = 2) and (PinnedFiles = 2) and (SourceOnlyFiles = 1) and
      (RootsAfter = 1), Format('%d %d %d %d', [RootsPinned, PinnedFiles, SourceOnlyFiles, RootsAfter]));
    { a file made on the disk: the explorer shows it once the watch sees it (no refresh asked for) }
    Shell.RefreshFileExplorer;
    Shell.WatchProjectFiles;
    var MadeFile := TPath.Combine(Shell.FFolder, 'MadeOnDisk.txt');
    TFile.WriteAllText(MadeFile, 'x');
    var SeenMade := False;
    var WaitUntil := GetTickCount64 + 5000;
    while not SeenMade and (GetTickCount64 < WaitUntil) do
    begin
      Sleep(50);
      Shell.WatchProjectFiles;
      if Shell.FileTree.RootNodes.Count > 0 then
        for var Index := 0 to Shell.FileTree.RootNodes[0].Children.Count - 1 do
          if SameText(Shell.FileTree.RootNodes[0].Children[Index].Hint, MadeFile) then
            SeenMade := True;
    end;
    SysUtils.DeleteFile(MadeFile);
    Check('file explorer: changes on the disk', SeenMade, '');
    { its filter: Hello's files only; cleared: all again }
    Shell.FileFilter.Text := 'hello';
    Shell.RefreshFileExplorer;
    var FilteredShown := '';
    if Shell.FileTree.RootNodes.Count > 0 then
      for var Index := 0 to TTreeNode(Shell.FileTree.RootNodes.Items[0]).Children.Count - 1 do
        FilteredShown := FilteredShown + TTreeNode(TTreeNode(Shell.FileTree.RootNodes.Items[0]).Children.Items[Index]).Text + ' ';
    Shell.FileFilter.Text := '';
    Shell.RefreshFileExplorer;
    Check('file explorer filter', FilteredShown.Contains('Hello.pas') and not FilteredShown.Contains(ProjectFileExtension), FilteredShown);
    { the view menu's panels: the project manager closed, then back }
    Shell.RightDock.Docking.SetCollapsed('project', True);
    ExecuteCommand('view.projects');
    Check('view: panels back', not Shell.RightDock.Docking.IsCollapsed('project'), '');
    { Check for Updates: the dialog of a new version - the versions in its head, the release's notes as Markdown, the link
      to all of them, the button that updates (no network here: the dialog alone) }
    var Updates := Shell.UpdateDialog('v9.9.9', '## Added' + sLineBreak + sLineBreak + '- [Notes](https://example.com/notes)',
      'lumi-9.9.9.zip', 'https://example.com/release');
    try
      var UpdateNotes := TMarkdownViewer(Updates.FindComponent('UpdateNotes'));
      var UpdateNow := TButton(Updates.FindComponent('UpdateNow'));
      var UpdateFull := Vcl.Labels.TLabel(Updates.FindComponent('UpdateFullNotes'));
      var UpdateLater := TButton(Updates.FindComponent('UpdateLater'));
      Check('updates: the release notes as Markdown', Assigned(UpdateNotes) and UpdateNotes.Markdown.StartsWith('## Added') and
        Assigned(UpdateNotes.OnLinkClick), '');
      Check('updates: update now, the release page, later', Assigned(UpdateNow) and (UpdateNow.ModalResult = mrOk) and
        Assigned(UpdateFull) and UpdateFull.Visible and (UpdateFull.Hint = 'https://example.com/release') and
        Assigned(UpdateLater) and (UpdateLater.ModalResult = mrCancel), '');
    finally
      Updates.Free;
    end;
    { the IDE's sheet (data\ide.css) reaches the SC controls through the bridge (ForeignStyleText): color, size, weight and
      underline of what the update dialog's classes say }
    var UpdateButton := TStyleManager.Instance.Resolve('TButton', 'update-now', TControlStyleState.ssNormal);
    var UpdateLink := TStyleManager.Instance.Resolve('TLabel', 'update-link', TControlStyleState.ssNormal);
    Check('css reaches SC controls: button', (UpdateButton.Bg = TColor($CA3843)) and (UpdateButton.FontSize = 11) and
      UpdateButton.FontStyleSet and (fsBold in UpdateButton.FontStyle),
      IntToHex(UpdateButton.Bg, 8) + ' size ' + IntToStr(UpdateButton.FontSize));
    { every property of the sheet language reaches the SC controls' resolved style }
    TStyleManager.Instance.LoadFromText('TButton.css-probe { border: 2px solid #ff0000; opacity: 50%; text-align: center; ' +
      'caret-color: #00ff00; cursor: pointer; padding: 1px 2px 3px 4px; font-weight: 600; font-family: "Consolas", monospace; font-style: italic; transition: color 1s; }' +
      ' TButton.css-none { border: none; } TButton.css-style { border-style: none; }');
    var CssProbe := TStyleManager.Instance.Resolve('TButton', 'css-probe', TControlStyleState.ssNormal);
    var ProbeNone := TStyleManager.Instance.Resolve('TButton', 'css-none', TControlStyleState.ssNormal);
    var ProbeStyle := TStyleManager.Instance.Resolve('TButton', 'css-style', TControlStyleState.ssNormal);
    TStyleManager.Instance.LoadFromText(Vcl.Styles.ForeignStyleText('SC'));
    Check('css reaches SC controls: every property', (CssProbe.BorderWidth = 2) and (CssProbe.BorderColor = TColor($0000FF)) and
      (Abs(CssProbe.Opacity - 0.5) < 0.001) and (CssProbe.TextAlign = 1) and (CssProbe.CaretColor = TColor($00FF00)) and
      (CssProbe.CursorName = 'pointer') and (CssProbe.PadTop = 1) and (CssProbe.PadRight = 2) and (CssProbe.PadBottom = 3) and
      (CssProbe.PadLeft = 4) and CssProbe.FontStyleSet and (fsBold in CssProbe.FontStyle) and
      (fsItalic in CssProbe.FontStyle) and (CssProbe.FontName = 'Consolas') and (ProbeNone.BorderWidth = 0) and
      (ProbeStyle.BorderWidth = 0), 'border ' + FloatToStr(CssProbe.BorderWidth) + ' opacity ' + FloatToStr(CssProbe.Opacity) +
      ' bc ' + IntToHex(CssProbe.BorderColor, 8) + ' caret ' + IntToHex(CssProbe.CaretColor, 8) + ' font [' + CssProbe.FontName + '] set ' + BoolToStr(CssProbe.FontStyleSet, True) + ' none ' + FloatToStr(ProbeNone.BorderWidth) + '/' + FloatToStr(ProbeStyle.BorderWidth) + ' pads ' + IntToStr(CssProbe.PadTop) + IntToStr(CssProbe.PadRight) + IntToStr(CssProbe.PadBottom) + ' align ' + IntToStr(CssProbe.TextAlign) + ' cursor ' + CssProbe.CursorName + ' pad ' + IntToStr(CssProbe.PadLeft));
    { the application's :root font reaches the SC controls' defaults }
    SetRootFont('"Consolas", monospace', '16px');
    var RootFontOk := (SheetRootFontName = 'Consolas') and (SheetRootFontSize = 12);
    SetRootFont('', '');
    Check('css reaches SC controls: :root font', RootFontOk and (SheetRootFontName = '') and (SheetRootFontSize = -1), '');
    Check('css reaches SC controls: label underline', UpdateLink.FontStyleSet and (fsUnderline in UpdateLink.FontStyle), '');
    { the parts of the complex controls carry the font and the line width }
    TStyleManager.Instance.LoadFromText('TGrid::header { font-family: "Georgia", serif; font-size: 16px; font-weight: 700; } ' +
      'TGrid::line { border-width: 2px; } TListBox::footer { font-size: 11px; font-style: italic; } TObjectInspector::item { font-size: 12px; }');
    var PartHeader := TStyleManager.Instance.Resolve('TGrid', '', TControlStyleState.ssNormal, nil, 0, 'header');
    var PartLine := TStyleManager.Instance.Resolve('TGrid', '', TControlStyleState.ssNormal, nil, 0, 'line');
    var PartFooter := TStyleManager.Instance.Resolve('TListBox', '', TControlStyleState.ssNormal, nil, 0, 'footer');
    var PartItem := TStyleManager.Instance.Resolve('TObjectInspector', '', TControlStyleState.ssNormal, nil, 0, 'item');
    TStyleManager.Instance.LoadFromText(Vcl.Styles.ForeignStyleText('SC'));
    Check('css reaches SC controls: part fonts', (PartHeader.FontName = 'Georgia') and (PartHeader.FontSize = 12) and
      PartHeader.FontStyleSet and (fsBold in PartHeader.FontStyle) and (PartLine.BorderWidth = 2) and (PartFooter.FontSize = 8) and
      PartFooter.FontStyleSet and (fsItalic in PartFooter.FontStyle) and (PartItem.FontSize = 9),
      PartHeader.FontName + ' ' + IntToStr(PartHeader.FontSize) + ' line ' + FloatToStr(PartLine.BorderWidth) + ' footer ' +
      IntToStr(PartFooter.FontSize) + ' item ' + IntToStr(PartItem.FontSize));
    { the file explorer drags its files out: the tree hands the node over, the shell's data object has the file
      (CF_HDROP, as Explorer takes it) }
    var DragOutFile := TPath.Combine(RunDir, 'drag-out.txt');
    TFile.WriteAllText(DragOutFile, 'x');
    var DragOutData := ShellDataObject([DragOutFile]);
    var DragOutDropped := '';
    if Assigned(DragOutData) then
    begin
      var DropFormat: TFormatEtc;
      DropFormat.cfFormat := CF_HDROP;
      DropFormat.ptd := nil;
      DropFormat.dwAspect := DVASPECT_CONTENT;
      DropFormat.lindex := -1;
      DropFormat.tymed := TYMED_HGLOBAL;
      var DropMedium: TStgMedium;
      if Succeeded(DragOutData.GetData(DropFormat, DropMedium)) then
      begin
        var DropName: array[0..MAX_PATH] of WideChar;
        if DragQueryFileW(HDROP(DropMedium.hGlobal), 0, @DropName[0], Length(DropName)) > 0 then
          DragOutDropped := DropName;
        ReleaseStgMedium(DropMedium);
      end;
    end;
    Check('files: dragged out as the shell has them', Assigned(Shell.FileTree.OnNodeDragOut) and SameText(DragOutDropped, DragOutFile) and
      (ShellDataObject([DragOutFile + '.none']) = nil), DragOutDropped);
    { the proxy from the environment as git and curl read it: the account apart and decoded, NO_PROXY's domains as
      the bypass - a host of one is reached directly, this computer always; nothing set, none (the variables put
      back) }
    var KeptProxyVars: TArray<string> := nil;
    for var ProxyVar in ['HTTPS_PROXY', 'https_proxy', 'HTTP_PROXY', 'http_proxy', 'ALL_PROXY', 'all_proxy', 'NO_PROXY', 'no_proxy'] do
    begin
      KeptProxyVars := KeptProxyVars + [GetEnvironmentVariable(ProxyVar)];
      SetEnvironmentVariable(PChar(ProxyVar), nil);
    end;
    var NoProxy: TProxySettings;
    var ProxyNone := not TProxySettings.FromEnvironment(NoProxy);
    SetEnvironmentVariable('HTTPS_PROXY', 'http://me:p%40ss@proxy.corp:8080/');
    SetEnvironmentVariable('NO_PROXY', '.corp.example, build01');
    var EnvProxy: TProxySettings;
    var ProxyFound := TProxySettings.FromEnvironment(EnvProxy);
    var ProxyVarIndex := 0;
    for var ProxyVar in ['HTTPS_PROXY', 'https_proxy', 'HTTP_PROXY', 'http_proxy', 'ALL_PROXY', 'all_proxy', 'NO_PROXY', 'no_proxy'] do
    begin
      if KeptProxyVars[ProxyVarIndex] <> '' then
        SetEnvironmentVariable(PChar(ProxyVar), PChar(KeptProxyVars[ProxyVarIndex]))
      else
        SetEnvironmentVariable(PChar(ProxyVar), nil);
      Inc(ProxyVarIndex);
    end;
    Check('net: the proxy from the environment', ProxyNone and ProxyFound and (EnvProxy.Host = 'proxy.corp') and
      (EnvProxy.Port = 8080) and (EnvProxy.User = 'me') and (EnvProxy.Password = 'p@ss') and
      (EnvProxy.Authorization = 'Basic bWU6cEBzcw==') and EnvProxy.AppliesTo('example.com') and
      not EnvProxy.AppliesTo('git.corp.example') and not EnvProxy.AppliesTo('corp.example') and
      not EnvProxy.AppliesTo('build01') and not EnvProxy.AppliesTo('localhost') and not EnvProxy.AppliesTo('[::1]'),
      EnvProxy.Host + ':' + IntToStr(EnvProxy.Port) + ' ' + EnvProxy.User + ' ' + EnvProxy.Bypass);
    TestLayouts;
    { the class explorer: Shapes' TShape with its method }
    ExecuteCommand('view.classExplorer');
    var ExplorerText := '';
    for var Index := 0 to Shell.ClassTree.RootNodes.Count - 1 do
    begin
      var UnitNode := TTreeNode(Shell.ClassTree.RootNodes.Items[Index]);
      ExplorerText := ExplorerText + UnitNode.Text + '[';
      for var ClassIndex := 0 to UnitNode.Children.Count - 1 do
        ExplorerText := ExplorerText + TTreeNode(UnitNode.Children.Items[ClassIndex]).Text + ';';
      ExplorerText := ExplorerText + ']';
    end;
    Check('class explorer', Pos('TShape', ExplorerText) > 0, ExplorerText);
    { the to-do list: a TODO comment in the open unit (not saved) is listed with its place }
    var ToDoEditor := Shell.EditorForFile(MainFile);
    var ToDoFound := False;
    if Assigned(ToDoEditor) then
    begin
      var ToDoBefore := ToDoEditor.Text;
      ToDoEditor.Text := ToDoBefore + sLineBreak + '// TODO -oLumi: check the greeting';
      ExecuteCommand('view.toDoList');
      for var Index := 0 to Shell.ToDoList.Items.Count - 1 do
        if Shell.ToDoList.Items[Index].Caption.StartsWith('TODO -oLumi: check the greeting') then
          ToDoFound := True;
      ToDoEditor.Text := ToDoBefore;
    end;
    Check('to-do list', ToDoFound, IntToStr(Shell.ToDoList.Items.Count));
    TestClosedPanel;
    TestGit;
    TestDebugSession;
    { run without debugging: the program runs and its exit code comes back }
    ExecuteCommand('run.withoutDebugging');
    var RunUntil := GetTickCount64 + 20000;
    while Assigned(Shell.Runner.Running) and (GetTickCount64 < RunUntil) do
    begin
      Application.ProcessMessages;
      Sleep(50);
      Shell.Runner.WatchProgram;
    end;
    Check('run', (Shell.Runner.LastRunExitCode = 0) and not Assigned(Shell.Runner.Running), 'exit code ' + IntToStr(Shell.Runner.LastRunExitCode));
    TestEditorCommands(ShapesEditor);
    Check('units and forms', (Length(Shell.ProjectArea.ProjectUnits) >= 2) and (Length(Shell.ProjectArea.ProjectForms) >= 2),
      Format('units=%d forms=%d', [Length(Shell.ProjectArea.ProjectUnits), Length(Shell.ProjectArea.ProjectForms)]));
    TestCompletionList;
    TestApiBuild;
    { A previously removed unit can leave an exclusion behind after its files are gone. }
    var DesignsBefore := Length(Shell.FormDesigner.Designs);
    var NewUnitFile := ExtractFilePath(MainFile) + 'Unit1.pas';
    Shell.ProjectArea.WriteExcludedFiles(Shell.FFolder, [NewUnitFile, ChangeFileExt(NewUnitFile, '.form')]);
    for var Index := 0 to Shell.Tools.Items.Count - 1 do
      if Shell.Tools.Items[Index].IconName = 'file-template' then
      begin
        Shell.Tools.Items[Index].InvokeClickHandlers;
        Break;
      end;
    var NewDesign := Shell.FormDesigner.ActiveDesign;
    var NewFormNode := False;
    for var Group in Shell.Tree.RootNodes[0].Children do
      if Group.Tag = ProjectNodeCode then
        for var Node in Group.Children do
          if Node.Text = 'Unit1.pas' then
            NewFormNode := (Node.Children.Count = 1) and (Node.Children[0].Text = 'Unit1.form');
    Check('new form from toolbar includes its unit', Assigned(NewDesign) and
      (Length(Shell.FormDesigner.Designs) = DesignsBefore + 1) and FileExists(NewUnitFile) and
      (NewDesign.Designed.FormClassName = 'TForm1') and (NewDesign.Surface.Caption = 'Form1') and NewFormNode and
      (Length(Shell.ProjectArea.ExcludedFiles(Shell.FFolder)) = 0),
      if Assigned(NewDesign) then NewDesign.FileName + ' caption=' + NewDesign.Surface.Caption else 'no design');
    { File > New > Frame: a TFrame unit and its form file, in the designer; the project still checks }
    ExecuteCommand('file.new.frame');
    var FrameDesign := Shell.FormDesigner.ActiveDesign;
    var FrameUnitText := if FileExists(ExtractFilePath(MainFile) + 'Unit2.pas') then
      TFile.ReadAllText(ExtractFilePath(MainFile) + 'Unit2.pas', TEncoding.UTF8) else '';
    Check('palette active in a frame', Shell.Palette.Enabled and not Shell.Palette.NonVisualOnly and
      Shell.Palette.AllowsClass(Vcl.Buttons.TButton), '');
    Shell.ProjectArea.BuildProject('check');
    Check('new frame', Assigned(FrameDesign) and (FrameDesign.Designed.FormClassName = 'TFrame1') and
      FrameUnitText.Contains('= class(TFrame)') and Shell.LastBuildOk,
      if Assigned(FrameDesign) then FrameDesign.FileName + ' built=' + BoolToStr(Shell.LastBuildOk, True) else 'no design');
    { Tools > Options (Delphi 13.2's pages): the environment overrides while a program starts, then the IDE's own
      values again; the new options through their file }
    var KeptOverrides := Shell.Options.EnvironmentOverrides;
    Shell.Options.EnvironmentOverrides := 'LUMI_SELFTEST_ENV=42' + #10 + 'LUMI_SELFTEST_TWO=a=b';
    Shell.StartLeakReport('');
    var DuringRun := GetEnvironmentVariable('LUMI_SELFTEST_ENV') + '|' + GetEnvironmentVariable('LUMI_SELFTEST_TWO');
    Shell.Runner.StopLeakReport;
    var AfterRun := GetEnvironmentVariable('LUMI_SELFTEST_ENV');
    Shell.Options.EnvironmentOverrides := KeptOverrides;
    var PageOptions := TIdeOptions.Defaults;
    PageOptions.ShowBuildProgress := False;
    PageOptions.CompletionDelay := 750;
    PageOptions.AutoParameterHints := False;
    PageOptions.EnvironmentOverrides := 'A=1' + #10 + 'B=2';
    var PageBack := TIdeOptions.FromJson(PageOptions.ToJson);
    var KeptInspectorOptions := Shell.Options;
    Shell.Options.InspectorInstances := False;
    Shell.Options.InspectorStatusBar := True;
    Shell.Options.InspectorGridLines := False;
    Shell.Settings.ApplyOptions;
    var InspectorLook := not Shell.Instances.Visible and Shell.Inspector.ShowStatusBar and not Shell.Inspector.ShowGridLines;
    Shell.Options := KeptInspectorOptions;
    Shell.Settings.ApplyOptions;
    InspectorLook := InspectorLook and Shell.Instances.Visible and not Shell.Inspector.ShowStatusBar;
    Check('options page: object inspector', InspectorLook, BoolToStr(InspectorLook, True));
    { IDE Environment: through the options file; the Reopen list no longer than asked }
    var EnvironmentOptions := TIdeOptions.Defaults;
    EnvironmentOptions.WelcomeAtStart := False;
    EnvironmentOptions.RecentCount := 3;
    var EnvironmentBack := TIdeOptions.FromJson(EnvironmentOptions.ToJson);
    var KeptRecentCount := Shell.Options.RecentCount;
    Shell.Options.RecentCount := 1;
    var RecentShown := Length(Shell.ProjectArea.RecentProjects);
    Shell.Options.RecentCount := KeptRecentCount;
    Check('options page: ide environment', not EnvironmentBack.WelcomeAtStart and (EnvironmentBack.RecentCount = 3) and
      TIdeOptions.Defaults.WelcomeAtStart and (TIdeOptions.Defaults.RecentCount = 10) and (RecentShown <= 1),
      Format('%d %d', [EnvironmentBack.RecentCount, RecentShown]));
    Check('options pages: compiling, environment, code insight', (DuringRun = '42|a=b') and (AfterRun = '') and
      not PageBack.ShowBuildProgress and (PageBack.CompletionDelay = 750) and not PageBack.AutoParameterHints and
      (PageBack.EnvironmentOverrides = 'A=1' + #10 + 'B=2'), Format('during %s, after "%s"', [DuringRun, AfterRun]));
    TestProjectDetails;
    TestFormInheritance;
    { Heap Snapshots: two snapshots' lines compared (a class grown, one new, one gone), saved and opened again; a
      snapshot asked of no program says so }
    var Heap := Shell.HeapSnapshots;
    Heap.Clear;
    Heap.Add(ParseHeapSnapshot('{"kind":"class","name":"TList","count":2,"bytes":80,"stack":["P.exe+10"]}' + #10 +
      '{"kind":"class","name":"TGone","count":1,"bytes":16}' + #10 + '{"kind":"done","count":3,"bytes":96}' + #10, 'one'));
    Heap.Add(ParseHeapSnapshot('{"kind":"class","name":"TList","count":5,"bytes":200,"stack":["P.exe+10"]}' + #10 +
      '{"kind":"string","name":"UnicodeString","count":1,"bytes":40,"sample":"abc"}' + #10 +
      '{"kind":"done","count":6,"bytes":240}' + #10, 'two'));
    var HeapLines := '';
    for var Index := 0 to Heap.Tree.RootNodes.Count - 1 do
      HeapLines := HeapLines + TTreeNode(Heap.Tree.RootNodes[Index]).Text + '|';
    var HeapFile := TPath.Combine(ExtractFilePath(MainFile), 'test.lumiheap');
    Heap.SaveTo(HeapFile);
    Heap.OpenFrom(HeapFile);
    var HeapReopened := (Length(Heap.Snapshots) = 3) and (Heap.Snapshots[2].Count = 6) and (Length(Heap.Snapshots[2].Groups) = 2);
    TFile.Delete(HeapFile);
    Heap.Clear;
    { by line: one class from two places - summed by kind, two groups by line, each its place (the stub's) }
    var KeptResolve := Heap.ResolveFrames;
    Heap.ResolveFrames := function(AFrames: TArray<string>): TArray<string>
      begin
        SetLength(Result, Length(AFrames));
        for var Index := 0 to High(AFrames) do
          Result[Index] := 'C:\p\Unit' + AFrames[Index].Substring(AFrames[Index].Length - 1) + '.pas|' + IntToStr(10 + Index);
      end;
    Heap.Add(ParseHeapSnapshot('{"kind":"class","name":"TList","count":2,"bytes":80,"stack":["P.exe+11"]}' + #10 +
      '{"kind":"class","name":"TList","count":3,"bytes":120,"stack":["P.exe+12"]}' + #10 + '{"kind":"done","count":5,"bytes":200}', 'sites'));
    var HeapByKind := Heap.Tree.RootNodes.Count;
    var HeapKindText := if HeapByKind > 0 then TTreeNode(Heap.Tree.RootNodes[0]).Text else '';
    Heap.SetByLine(True);
    var HeapByLine := Heap.Tree.RootNodes.Count;
    var HeapSiteHint := if HeapByLine > 0 then TTreeNode(Heap.Tree.RootNodes[0]).Hint else '';
    Heap.SetByLine(False);
    Heap.ResolveFrames := KeptResolve;
    Heap.Clear;
    Check('heap snapshots: by line', (HeapByKind = 1) and (HeapKindText = SRes(@SHeapGroup, ['TList', 5, 200])) and
      (HeapByLine = 2) and HeapSiteHint.StartsWith('C:\p\Unit') and HeapSiteHint.Contains('|'),
      Format('%d %s %d %s', [HeapByKind, HeapKindText, HeapByLine, HeapSiteHint]));
    var HeapNone := Heap.Take;
    Check('heap snapshots', HeapLines.StartsWith(SRes(@SHeapGroup, ['TList', 5, 200]) + '   ' + SRes(@SHeapChange, ['+3', '+120'])) and
      HeapLines.Contains(SRes(@SHeapGroup, ['TGone', 0, 0]) + '   ' + SRes(@SHeapChange, ['-1', '-16'])) and HeapLines.Contains(SRes(@SHeapNew)) and HeapReopened and
      not HeapNone, HeapLines);
    { Diagnostic Tools: a process sampled (memory, threads, handles, CSV), an event, a program's end with its exit code,
      Clear }
    var Diag := Shell.DiagTools;
    Diag.Clear;
    Diag.Attach(GetCurrentProcessId, ParamStr(0));
    Sleep(150);
    Diag.Refresh;
    Sleep(150);
    Diag.Refresh;
    var DiagSamples := Diag.Sampler.Samples;
    var DiagCsv := Diag.Sampler.CsvText;
    var DiagCounters := Diag.Sampler.CountersText;
    var DiagChild := TProcess.Create('cmd.exe', ['/c', 'exit 3']);
    var DiagEnded := '';
    try
      DiagChild.Start;
      Diag.Attach(DiagChild.Pid, 'cmd.exe');
      DiagChild.WaitFor(5000);
      Diag.Refresh;
      for var DiagEvent in Diag.Sampler.Events do
        DiagEnded := DiagEnded + DiagEvent.Text + '|';
    finally
      DiagChild.Free;
    end;
    var DiagListed := Diag.EventList.Items.Count;
    Diag.Clear;
    Check('diagnostic tools', (Length(DiagSamples) >= 2) and (DiagSamples[High(DiagSamples)].WorkingSet > 0) and
      (DiagSamples[High(DiagSamples)].Threads >= 1) and (DiagSamples[High(DiagSamples)].Handles > 0) and
      DiagCsv.StartsWith('time_ms,cpu_percent,private_bytes') and (DiagCounters <> '') and
      DiagEnded.Contains(SRes(@SDiagEnded, [3])) and (DiagListed >= 3) and (Length(Diag.Sampler.Samples) = 0),
      Format('samples %d ended %s listed %d counters %s', [Length(DiagSamples), DiagEnded, DiagListed, DiagCounters]));
    TestStructuralSearch;
    TestExceptionReport;
    TestBuildConfigurations;
    TestFindInForms;
    { Spelling: the words of comments and strings (not a directive's, a dotted or CamelCase name's), Windows' checker
      on them, Project > Check Spelling into Search Results, an open text's blue marks with the suggestions, Ignore
      taking a word's marks away }
    var SpellLines: TArray<string> := ['// This is a mispeled comment', '  Caption := ''Recieve the TFormMain data'';',
      '  {$IFDEF DEBUG} X := 1; { another wrod with System.SysUtils }'];
    var SpellSeen := '';
    for var SpellWord in SpellWords(SpellLines, skPascal) do
      SpellSeen := SpellSeen + SpellWord.Text + ',';
    var SpellFolder := TPath.Combine(ExtractFilePath(MainFile), 'spell-check');
    ForceDirectories(SpellFolder);
    TFile.WriteAllText(TPath.Combine(SpellFolder, 'Spelled.pas'), string.Join(sLineBreak, SpellLines) + sLineBreak, TEncoding.UTF8);
    var SpellText := TPath.Combine(SpellFolder, 'Notes.md');
    TFile.WriteAllText(SpellText, '# Notes' + sLineBreak + sLineBreak + 'Teh build is `lumi.exe` here.' + sLineBreak, TEncoding.UTF8);
    var SpellAvailable := Shell.Diagnostics.Spell.Available;
    var SpellFound := Shell.CheckSpelling(SpellFolder);
    var SpellSuggested := string.Join(',', Shell.Diagnostics.Spell.Suggestions('Recieve'));
    var SpellEditor := Shell.OpenFile(SpellText);
    var SpellMarks := Shell.Diagnostics.SpellingMarkers(SpellEditor, SpellText);
    var SpellFixes := '';
    if Length(SpellMarks) = 1 then
      for var SpellFix in SpellMarks[0].Fixes do
        SpellFixes := SpellFixes + SpellFix.Title + ',';
    if Length(SpellMarks) = 1 then
      Shell.Diagnostics.ApplyEditorFix(SpellEditor, SpellMarks[0].Fixes[High(SpellMarks[0].Fixes)]);
    var SpellAfter := Length(Shell.Diagnostics.SpellingMarkers(SpellEditor, SpellText));
    ExecuteCommand('file.close');
    TDirectory.Delete(SpellFolder, True);
    Check('spelling', (SpellSeen = 'This,mispeled,comment,Recieve,the,data,another,wrod,with,') and SpellAvailable and
      (SpellFound = 4) and SpellSuggested.Contains('Receive') and (Length(SpellMarks) = 1) and (SpellMarks[0].Severity = esInfo) and
      SpellFixes.Contains('The,') and SpellFixes.Contains(SRes(@SSpellAdd)) and (SpellAfter = 0),
      Format('words %s available %s found %d suggested %s marks %d fixes %s after %d', [SpellSeen, BoolToStr(SpellAvailable, True),
      SpellFound, SpellSuggested, Length(SpellMarks), SpellFixes, SpellAfter]));
    { a string that is a program's token is no text ('--uia', 'utf-8', a key 'selftest'), an option in a sentence is no
      word (--quiet); a one-word caption with a capital still is ('Cancle') }
    var TokenSeen := '';
    for var SpellWord in SpellWords(['  if Arg(''--uia'') <> '''' then Key := ''selftest''; Code := ''utf-8'';',
      '  Caption := ''Cancle''; Hint := ''run it --quiet please'';'], skPascal) do
      TokenSeen := TokenSeen + SpellWord.Text + ',';
    Check('spelling skips tokens', TokenSeen = 'Cancle,run,please,', TokenSeen);
    TestNewProjects;
    TestNewDataModule;
    TestPlacedFrame;
    { Project > Add to Repository, then the item from New Items: copied in as Form2 (unit, class and form
      renamed), added to the program, and the project still checks; the test's own repository, removed after }
    Shell.RepositoryFolder := TPath.Combine(ExtractFilePath(MainFile), 'repository-check');
    var ShippedItems := Shell.ShippedRepository;
    Shell.ShippedRepository := '';
    var AddedToRepository := Shell.AddToRepository(ExtractFilePath(MainFile) + 'Unit1.form', 'CheckItem');
    var RepositoryListed := string.Join(',', Shell.RepositoryItems) = 'CheckItem';
    var UsedDesign := Shell.UseRepositoryItem('CheckItem');
    var UsedUnit := if FileExists(ExtractFilePath(MainFile) + 'Unit4.pas') then
      TFile.ReadAllText(ExtractFilePath(MainFile) + 'Unit4.pas', TEncoding.UTF8) else '';
    Shell.ProjectArea.BuildProject('check');
    var UsedBuilt := Shell.LastBuildOk;
    Check('object repository', AddedToRepository and RepositoryListed and Assigned(UsedDesign) and
      (UsedDesign.Designed.FormClassName = 'TForm2') and UsedUnit.Contains('unit Unit4;') and
      UsedUnit.Contains('TForm2 = class(TForm)') and UsedUnit.Contains('{$R *.form}') and not UsedUnit.Contains('Form1') and not UsedUnit.Contains('Unit1') and UsedBuilt,
      Format('added %s listed %s built %s', [BoolToStr(AddedToRepository, True), BoolToStr(RepositoryListed, True),
        BoolToStr(UsedBuilt, True)]) + ' ' + Copy(UsedUnit.Replace(#10, ' / '), 1, 200));
    if Assigned(UsedDesign) then
    begin
      Shell.Tabs.ActivePage := UsedDesign.Page;
      ExecuteCommand('file.close');
    end;
    { Line Endings: a file's own kept for new lines, mixed ones made the same on opening (the option), Edit > Line
      Endings > LF changing every line; the files the IDE makes with the option's }
    var EndingsFile := ExtractFilePath(MainFile) + 'Endings.pas';
    TFile.WriteAllText(EndingsFile, 'unit Endings;'#10'interface'#13#10'implementation'#10'end.'#10, TEncoding.UTF8);
    var KeptUnify := Shell.Options.UnifyLineEndings;
    Shell.Options.UnifyLineEndings := True;
    var EndingsEditor := Shell.OpenFile(EndingsFile);
    Shell.Options.UnifyLineEndings := KeptUnify;
    var EndingsMixed, EndingsAny: Boolean;
    var OpenedEnding := LineEndingOf(EndingsEditor, EndingsMixed, EndingsAny);
    var UnifiedOnOpen := (OpenedEnding = lbLF) and not EndingsMixed and (EndingsEditor.Lines.LineBreak = lbLF);
    ExecuteCommand('editor.lineEnding.crlf');
    Shell.SaveActive;
    var SavedEndings := TFile.ReadAllText(EndingsFile, TEncoding.UTF8);
    var ConvertedSaved := (Length(SavedEndings) - Length(SavedEndings.Replace(#10, '')) = 4) and
      (Length(SavedEndings) - Length(SavedEndings.Replace(#13, '')) = 4);
    var EndingTitle := FindCommand('editor.lineEnding.crlf').Caption;
    ExecuteCommand('file.close');
    System.SysUtils.DeleteFile(EndingsFile);
    Check('line endings', UnifiedOnOpen and ConvertedSaved and EndingTitle.StartsWith(#$2713),
      Format('opened %s mixed %s saved %s', [LineEndingName(OpenedEnding), BoolToStr(EndingsMixed, True),
      SavedEndings.Replace(#13, '\r').Replace(#10, '\n')]));
    { Source Options: a language's own tab width and tab character on its files, the others the editor's }
    var KeptLanguageTabs := Shell.Options.LanguageTabs;
    Shell.Options.LanguageTabs := 'CSS=2,tabs';
    var CssFile := ExtractFilePath(MainFile) + 'tabs-check.css';
    TFile.WriteAllText(CssFile, 'a { color: red; }' + sLineBreak, TEncoding.UTF8);
    var CssEditor := Shell.OpenFile(CssFile);
    var CssTabs := Assigned(CssEditor) and (CssEditor.Tabs.Width = 2) and not (toTabsToSpaces in CssEditor.Tabs.Options);
    ExecuteCommand('file.close');
    System.SysUtils.DeleteFile(CssFile);
    var PascalWidth := 0;
    var PascalTabs := False;
    var PascalOwn := LanguageTabsOf(Shell.Options.LanguageTabs, 'Pascal', PascalWidth, PascalTabs);
    Shell.Options.LanguageTabs := KeptLanguageTabs;
    Check('source options', CssTabs and not PascalOwn and (SourceLanguageOf('X.dpr') = 0) and (SourceLanguageOf('a.CSS') = 2),
      BoolToStr(CssTabs, True));
    TestSearchOptions;
    TestZenMode;
    { IDE Insight: the options' pages listed (one opens its page), a kind left out, the one chosen last first }
    var KeptInsight := Shell.Options;
    var PageListed := False;
    for var Entry in Shell.InsightEntries do
      if (Entry.Kind = ikSetting) and (Entry.Value = 'page:16') then
        PageListed := True;
    Shell.Options.HiddenInsight := 'components';
    var ComponentsLeft := False;
    for var Entry in Shell.InsightEntries do
      if Entry.Kind = ikComponent then
        ComponentsLeft := True;
    Shell.Options := KeptInsight;
    Check('ide insight options', PageListed and not ComponentsLeft and (Length(Shell.Settings.OptionsPageTitles) = 29),
      BoolToStr(PageListed, True) + ' ' + BoolToStr(ComponentsLeft, True));
    { a plugin's page in Tools > Options (options.addPage): its node after the IDE's, a box per field, the value typed
      kept as its setting on OK }
    ExecuteCommand('options.addPage', '{"id":"selfTest","title":"Self Test","fields":[{"key":"name","title":"Name"},' +
      '{"key":"on","title":"On","type":"boolean"}]}');
    var PluginPageSeen := '';
    Vcl.Base.Forms.Queue(procedure
      begin
        for var ComponentIndex := Shell.ComponentCount - 1 downto 0 do
          if (Shell.Components[ComponentIndex] is Vcl.WinForms.TWinForm) and
            Vcl.WinForms.TWinForm(Shell.Components[ComponentIndex]).Modal then
          begin
            var Window := Vcl.WinForms.TWinForm(Shell.Components[ComponentIndex]);
            { the tree and the pages at any depth (the tree, a line and the pages' area in a body) }
            var Walk: TProc<Vcl.WinControls.TWinControl>;
            Walk := procedure(AParent: Vcl.WinControls.TWinControl)
              begin
                for var ControlIndex := 0 to AParent.ControlCount - 1 do
                begin
                  var Control := AParent.Controls[ControlIndex];
                  if Control is TTreeView then
                  begin
                    var Nodes := TTreeView(Control).RootNodes;
                    PluginPageSeen := PluginPageSeen + IntToStr(Nodes.Count) + ':' + TTreeNode(Nodes[Nodes.Count - 1]).Text + ' ';
                  end
                  { the page shown: the plugin's, its text box given a value (not the title bar's search box) }
                  else if (Control is TEdit) and AParent.Visible and (TObject(AParent) <> TObject(Window.TitleBar)) then
                  begin
                    TEdit(Control).Text := 'typed';
                    PluginPageSeen := PluginPageSeen + 'edit ';
                  end
                  else if (Control is Vcl.WinControls.TWinControl) and Control.Visible then
                    Walk(Vcl.WinControls.TWinControl(Control));
                end;
              end;
            Walk(Window);
            Window.ModalResult := mrOk;
          end;
      end);
    { the plugin's page after the IDE's own, under Third Party (the tree's last root) }
    ExecuteCommand('ide.optionsPage', Format('{"page":%d}', [Length(Shell.Settings.OptionsPageTitles)]));
    var PluginSettingKept := Shell.Settings.PluginSetting('selfTest', 'name');
    ExecuteCommand('options.removePage', '{"id":"selfTest"}');
    Check('options: a plugin''s page', (PluginPageSeen = '6:' + PlainCaption(SRes(@SOptionsCatThirdParty)) + ' edit ') and (PluginSettingKept = 'typed'),
      PluginPageSeen + '| ' + PluginSettingKept);
    TestDebuggerOptions;
    { Tools > Repository: an item of its own renamed, then deleted (CheckItem is the later checks') }
    Shell.AddToRepository(ExtractFilePath(MainFile) + 'Unit1.form', 'RenameCheck');
    Shell.ApplyRepositoryChanges(['RenameCheck'], ['Renamed']);
    var RenamedListed := string.Join(',', Shell.RepositoryItems);
    { a name changed in its case only }
    Shell.ApplyRepositoryChanges(['Renamed'], ['RENAMED']);
    var CaseOnly := '';
    for var Item in TDirectory.GetDirectories(Shell.RepositoryFolder) do
      if SameText(ExtractFileName(Item), 'Renamed') then
        CaseOnly := ExtractFileName(Item);
    Check('repository: renamed in case only', CaseOnly = 'RENAMED', CaseOnly);
    Shell.ApplyRepositoryChanges(['Renamed'], ['']);
    var DeletedListed := string.Join(',', Shell.RepositoryItems);
    Check('tools repository: rename, delete', (RenamedListed = 'CheckItem,Renamed') and (DeletedListed = 'CheckItem') and
      not DirectoryExists(TPath.Combine(Shell.RepositoryFolder, 'Renamed')), RenamedListed + ' / ' + DeletedListed);
    { Project > Languages: a unit's resource strings into en's file and the registering unit; the project built
      with it; a translation kept by an update that adds a new string; the language removed }
    var LangUnit := ExtractFilePath(MainFile) + 'Greeting.pas';
    TFile.WriteAllText(LangUnit, 'unit Greeting;' + sLineBreak + sLineBreak + 'interface' + sLineBreak + sLineBreak +
      'resourcestring' + sLineBreak + '  SHello = ''안녕''''하세요'';' + sLineBreak + sLineBreak + 'implementation' + sLineBreak +
      sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);
    var LanguageAdded := Shell.ProjectArea.AddProjectLanguage('en');
    var EnFile := Shell.ProjectArea.ProjectLanguageFile('en');
    var EnText := if FileExists(EnFile) then TFile.ReadAllText(EnFile, TEncoding.UTF8) else '';
    Shell.ProjectArea.BuildProject;
    var LanguageBuilt := Shell.LastBuildOk;
    var BuiltLang := FileExists(TPath.Combine(ExtractFilePath(Shell.LastOutput), 'data\lang\en\' + ExtractFileName(EnFile)));
    TFile.WriteAllText(EnFile, EnText.Replace('Greeting.SHello=안녕''하세요', '# a note' + sLineBreak + 'Greeting.SHello=Hello') +
      'Greeting.SGone=Gone' + sLineBreak, TEncoding.UTF8);
    TFile.WriteAllText(LangUnit, TFile.ReadAllText(LangUnit, TEncoding.UTF8).Replace('resourcestring' + sLineBreak,
      'resourcestring' + sLineBreak + '  SBye = ''잘 가요'';' + sLineBreak), TEncoding.UTF8);
    Shell.ProjectArea.UpdateProjectLanguages;
    var Updated := TFile.ReadAllText(EnFile, TEncoding.UTF8);
    var LanguageRemoved := Shell.ProjectArea.RemoveProjectLanguage('en');
    var MainUses := TFile.ReadAllText(Shell.ProjectArea.ProjectMainFile, TEncoding.UTF8).Contains('ProjectLanguages');
    Check('project languages', LanguageAdded and EnText.Contains('@lang=en') and EnText.Contains('Greeting.SHello=안녕''하세요') and
      LanguageBuilt and BuiltLang and Updated.Contains('Greeting.SHello=Hello') and Updated.Contains('Greeting.SBye=잘 가요') and
      Updated.Contains('# a note' + sLineBreak) and Updated.Contains('Greeting.SGone=Gone') and
      LanguageRemoved and not DirectoryExists(ExtractFilePath(EnFile)) and MainUses,
      Format('added %s built %s copied %s removed %s uses %s | ', [BoolToStr(LanguageAdded, True), BoolToStr(LanguageBuilt, True),
        BoolToStr(BuiltLang, True), BoolToStr(LanguageRemoved, True), BoolToStr(MainUses, True)]) + Updated.Replace(sLineBreak, ' / '));
    { Tools > Template Libraries: a library folder's item listed after the user's and found there }
    var LibraryFolder := TPath.Combine(ExtractFilePath(MainFile), 'library-check');
    ForceDirectories(TPath.Combine(LibraryFolder, 'TeamItem'));
    TFile.Copy(ExtractFilePath(MainFile) + 'Unit1.form', TPath.Combine(LibraryFolder, 'TeamItem\Form1.form'), True);
    Shell.TemplateLibraries := [LibraryFolder];
    var LibraryItems := string.Join(',', Shell.RepositoryItems);
    var LibraryItemFolder := Shell.RepositoryItemFolder('TeamItem');
    Shell.TemplateLibraries := nil;
    TDirectory.Delete(LibraryFolder, True);
    { View > New Edit Window: typing in the window changes the file's editor (one buffer); closing the tab's
      editor takes the window with it }
    var SharedOk := False;
    var SharedText := '';
    if Assigned(Shell.ActiveEditor) then
    begin
      var Primary := Shell.ActiveEditor;
      var Before := Primary.Text;
      var Window := Shell.NewEditWindow(Primary);
      InsertText(Window.View, GetPosition(1, 0), '{shared}');
      SharedText := Copy(Primary.Text, 1, 20);
      var BackInWindow := Window.View.Text.StartsWith('{shared}');
      InsertText(Primary, GetPosition(1, 0), '{both}');
      SharedOk := SharedText.StartsWith('{shared}') and BackInWindow and Window.View.Text.StartsWith('{both}{shared}');
      Window.Free;
      Primary.Text := Before;
      Primary.Modified := False;
    end;
    Check('new edit window', SharedOk and FindCommand('view.newEditWindow').IsEnabled, SharedText);
    { Tools > Options > Editor: the open editors take the font, its size, the tab width and the completion after
      a dot; kept in the options' JSON }
    var KeptOptions := Shell.Options;
    Shell.Options.EditorFont := 'Consolas';
    Shell.Options.EditorFontSize := 13;
    Shell.Options.TabWidth := 4;
    Shell.Options.AutoCompletion := True;
    Shell.Settings.ApplyOptions;
    var OptionsEditor := Shell.ActiveEditor;
    var EditorTook := Assigned(OptionsEditor) and (OptionsEditor.Fonts.Text.Name = 'Consolas') and (OptionsEditor.Fonts.Text.Size = 13) and
      (OptionsEditor.Tabs.Width = 4) and OptionsEditor.CompletionProposal.Trigger.Active;
    var RoundTrip := TIdeOptions.FromJson(Shell.Options.ToJson);
    Shell.Options := KeptOptions;
    Shell.Settings.ApplyOptions;
    Check('editor options', EditorTook and (RoundTrip.EditorFont = 'Consolas') and (RoundTrip.EditorFontSize = 13) and
      (RoundTrip.TabWidth = 4) and RoundTrip.AutoCompletion, BoolToStr(EditorTook, True));
    Check('template libraries', (LibraryItems = 'CheckItem,TeamItem') and SameText(LibraryItemFolder, TPath.Combine(LibraryFolder, 'TeamItem')) and
      FindCommand('tools.templateLibraries').IsEnabled, LibraryItems + ' ' + LibraryItemFolder);
    TDirectory.Delete(Shell.RepositoryFolder, True);
    Shell.ShippedRepository := ShippedItems;
    TestInstallPackages;
    { the image data (Vcl.Image, on WIC since lumiimage.dll went): a 4x3 picture through PNG (exact) and JPEG (its
      size), then resized, turned and cut }
    begin
      var ImageFailure := '';
      try
        var Picture := Vcl.Image.TImageData.CreateBlank(4, 3, pfBGRA8);
        var Locked := Picture.Lock;
        PCardinal(Locked.Pixels)^ := $FF0000FF;   { the first pixel opaque red (B G R A in memory: FF 00 00 FF) }
        PCardinal(Locked.Pixels + Locked.Stride + 4)^ := $8000FF00;   { (1, 1) half-transparent green }
        Picture.Unlock;
        var Png := TMemoryStream.Create;
        try
          Picture.SaveToStream(Png, ifPNG);
          Png.Position := 0;
          var Back := Vcl.Image.TImageData.FromStream(Png);
          var BackPixels := Back.Lock;
          if (Back.Width <> 4) or (Back.Height <> 3) or (PCardinal(BackPixels.Pixels)^ <> $FF0000FF) or
            (PCardinal(BackPixels.Pixels + BackPixels.Stride + 4)^ <> $8000FF00) then
            ImageFailure := ImageFailure + ' png';
          Back.Unlock;
        finally
          Png.Free;
        end;
        var Jpeg := TMemoryStream.Create;
        try
          Picture.SaveToStream(Jpeg, ifJPEG, 80);
          Jpeg.Position := 0;
          var JpegBack := Vcl.Image.TImageData.FromStream(Jpeg);
          if (JpegBack.Width <> 4) or (JpegBack.Height <> 3) then
            ImageFailure := ImageFailure + ' jpeg';
        finally
          Jpeg.Free;
        end;
        Picture.Resize(8, 6);
        Picture.Rotate90;
        if (Picture.Width <> 6) or (Picture.Height <> 8) then
          ImageFailure := ImageFailure + Format(' turned %dx%d', [Picture.Width, Picture.Height]);
        Picture.Crop(1, 2, 3, 4);
        Picture.ConvertTo(pfGray8);
        if (Picture.Width <> 3) or (Picture.Height <> 4) or (Picture.Info.Stride <> 3) then
          ImageFailure := ImageFailure + ' cut';
      except
        on Error: Exception do
          ImageFailure := ImageFailure + ' ' + Error.ClassName + ': ' + Error.Message;
      end;
      Check('image data on WIC', ImageFailure = '', ImageFailure);
    end;
    { MCP (lumi mcp passes these through the pipe): initialize, the tools (the own ones and commands/call), a
      tool and call run, a notification without an answer, an unknown tool a -32602 }
    var McpInit := ParseJsonObject(HandleCommandRequest(
      '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'));
    var McpList := ParseJsonObject(HandleCommandRequest('{"jsonrpc":"2.0","id":2,"method":"tools/list"}'));
    var McpState := ParseJsonObject(HandleCommandRequest(
      '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"ide_state","arguments":{}}}'));
    var McpCall := ParseJsonObject(HandleCommandRequest(
      '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"call","arguments":{"command":"no.such"}}}'));
    var McpUnknown := ParseJsonObject(HandleCommandRequest(
      '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"nothing_here"}}'));
    try
      var McpNames := '';
      if Assigned(McpList) then
        for var ToolIndex := 0 to McpList.O['result'].A['tools'].Count - 1 do
          McpNames := McpNames + ',' + McpList.O['result'].A['tools'].O[ToolIndex].S['name'];
      var InitOk := Assigned(McpInit) and (McpInit.O['result'].O['serverInfo'].S['name'] = 'lumiStudio') and
        (McpInit.O['result'].S['protocolVersion'] = '2025-06-18');
      var ListOk := McpNames.Contains(',ide_state,') and McpNames.Contains(',designer_setProperty,') and
        McpNames.EndsWith(',commands,call');
      var StateOk := Assigned(McpState) and McpState.Contains('result') and not McpState.O['result'].B['isError'] and
        (McpState.O['result'].A['content'].Count = 1) and McpState.O['result'].A['content'].O[0].S['text'].Contains('"files"');
      var CallOk := Assigned(McpCall) and McpCall.O['result'].B['isError'];
      var UnknownOk := Assigned(McpUnknown) and (McpUnknown.O['error'].I['code'] = -32602);
      var NotificationOk := HandleCommandRequest('{"jsonrpc":"2.0","method":"notifications/initialized"}') = '';
      Check('mcp', InitOk and ListOk and StateOk and CallOk and UnknownOk and NotificationOk,
        Format('init %s list %s state %s call %s unknown %s notification %s', [BoolToStr(InitOk, True), BoolToStr(ListOk, True),
        BoolToStr(StateOk, True), BoolToStr(CallOk, True), BoolToStr(UnknownOk, True), BoolToStr(NotificationOk, True)]));
    finally
      McpInit.Free;
      McpList.Free;
      McpState.Free;
      McpCall.Free;
      McpUnknown.Free;
    end;
    { closed again: the form's steps below count the open designs }
    if Assigned(FrameDesign) then
    begin
      Shell.Tabs.ActivePage := FrameDesign.Page;
      ExecuteCommand('file.close');
    end;
    Shell.Tabs.ActivePage := NewDesign.Page;
    { double click on a button: OnClick's handler in the unit and the form file, and it builds }
    var ButtonName := ExecuteCommand('designer.add', '{"class":"TButton","x":16,"y":16}');
    Shell.FormDesigner.DesignDefaultAction(NewDesign.Designer);
    var FormUnit := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
    { undo takes the handler out of the unit too, redo puts it back }
    { undo and redo make the design again: found again by its file }
    var DesignFile := NewDesign.FileName;
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DesignFile) then NewDesign := Open;
    var UndoneUnit := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
    Shell.FormDesigner.RedoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DesignFile) then NewDesign := Open;
    var RedoneUnit := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
    Check('undo with the code', not UndoneUnit.Contains('Button1Click') and SameCode(RedoneUnit, FormUnit) and
      (NewDesign.Designed.Events.Values['Button1.OnClick'] = 'Button1Click'), UndoneUnit.Replace(#10, ' / '));
    { a component renamed with its code: the unit's field and uses, its handler's key (the handler keeps its
      name), then back for the steps below }
    { (the handler's editor keeps its caret: the steps below type at it) }
    var HandlerEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Unit1.pas');
    var HandlerCaret := if Assigned(HandlerEditor) then HandlerEditor.TextPosition else Default(TTextEditorTextPosition);
    var HandlerLines := if Assigned(HandlerEditor) then HandlerEditor.Lines.Count else 0;
    var ComponentRenamed := ExecuteCommand('form.renameComponent', '{"path":' + JsonValueText(DesignFile) +
      ',"name":"Button1","newName":"btnSave"}');
    var RenamedFormUnit := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DesignFile) then NewDesign := Open;
    var RenamedHandler := NewDesign.Designed.Events.Values['btnSave.OnClick'];
    ExecuteCommand('form.renameComponent', '{"path":' + JsonValueText(DesignFile) + ',"name":"btnSave","newName":"Button1"}');
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DesignFile) then NewDesign := Open;
    var RenamedBack := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
    { (the field the rename made the designer write moved the lines under it) }
    if Assigned(HandlerEditor) then
      HandlerEditor.TextPosition := GetPosition(HandlerCaret.Char, HandlerCaret.Line + HandlerEditor.Lines.Count - HandlerLines);
    Check('rename a component with its code', RenamedFormUnit.Contains('btnSave: TButton') and
      not RenamedFormUnit.Contains('Button1:') and (RenamedHandler = 'Button1Click') and
      RenamedFormUnit.Contains('procedure Button1Click') and RenamedBack.Contains('Button1: TButton') and
      not RenamedBack.Contains('btnSave'),
      ComponentRenamed + ' handler=' + RenamedHandler + ' / ' + RenamedFormUnit.Replace(#13, '').Replace(#10, ' / ') + ' // back: ' +
      RenamedBack.Replace(#13, '').Replace(#10, ' / '));
    { GExperts' Components to Code: a panel and its child (Parent the panel), a text of lines, an object value's
      property, a collection left as a comment; a component not named not there }
    var CodeDeclarations: string;
    var Quotes3 := StringOfChar('"', 3);
    var ComponentsCode := FormComponentsCode('format 1' + #10 + 'form F: TF {' + #10 + '  P: TPanel {' + #10 +
      '    Bounds = (1, 2, 3, 4)' + #10 + '    Caption = "it''s \"x\""' + #10 + '    Font = {' + #10 + '      Size = 10' + #10 +
      '    }' + #10 + '    L: TLabel {' + #10 + '      Caption = ' + Quotes3 + #10 + '        a' + #10 + '        b' + #10 +
      '        ' + Quotes3 + #10 + '      Visible = false' + #10 + '      OnClick = LClick' + #10 + '    }' + #10 + '    Cols = [' + #10 +
      '      {' + #10 + '        Width = 3' + #10 + '      }' + #10 + '    ]' + #10 + '  }' + #10 + '  Q: TTimer {' + #10 +
      '    Interval = 5' + #10 + '  }' + #10 + '}' + #10, ['P'],
      function(AName: string): Boolean begin Result := AName <> 'Q'; end, CodeDeclarations);
    var ExpectedCode := 'P := TPanel.Create(Self);|P.Name := ''P'';|P.Parent := Self;|P.SetBounds(1, 2, 3, 4);|' +
      'P.Caption := ''it''''s "x"'';|P.Font.Size := 10;||L := TLabel.Create(Self);|L.Name := ''L'';|L.Parent := P;|' +
      'L.Caption := ''a'' + sLineBreak + ''b'';|L.Visible := False;|L.OnClick := LClick;|// P.Cols: a collection, not converted';
    TestArchiveProject;

    { settings out and back: the options without the window's place; a file's grid size put on (then the options
      as they were) }
    var SettingsFile := TPath.Combine(TPath.GetTempPath, 'lumi-settings-check.json');
    var OptionsBefore := Shell.Options;
    ExecuteCommand('options.export', '{"file":' + JsonValueText(SettingsFile) + '}');
    var Exported := TFile.ReadAllText(SettingsFile);
    TFile.WriteAllText(SettingsFile, '{"lumiStudioSettings":1,"options":{"gridSize":7,"windowPlace":"x"}}');
    var ImportAnswer := ExecuteCommand('options.import', '{"file":' + JsonValueText(SettingsFile) + '}');
    var ImportedGrid := Shell.Options.GridSize;
    var KeptPlace := Shell.Options.WindowPlace = OptionsBefore.WindowPlace;
    Shell.Options := OptionsBefore;
    Shell.Settings.ApplyOptions;
    DeleteFile(SettingsFile);
    Check('settings export and import', Exported.Contains('"options"') and Exported.Contains('"gridSize"') and
      not Exported.Contains('windowPlace') and (ImportedGrid = 7) and KeptPlace and ImportAnswer.Contains('"parts":"options"'),
      ImportAnswer + ' grid=' + IntToStr(ImportedGrid));

    { file sets: the open files saved by name, listed, opened again }
    Shell.Desktops.FileSetsFileOverride := TPath.Combine(TPath.GetTempPath, 'lumi-filesets-check.json');
    DeleteFile(Shell.Desktops.FileSetsFileOverride);
    var SetSaved := ExecuteCommand('window.saveFileSet', '{"name":"work"}');
    var SetNames := ExecuteCommand('window.fileSets');
    var SetOpened := ExecuteCommand('window.openFileSet', '{"name":"work"}');
    var SetMissing := '';
    try
      ExecuteCommand('window.openFileSet', '{"name":"none"}');
    except
      on E: Exception do
        SetMissing := E.Message;
    end;
    Shell.Desktops.DeleteFileSet('work');
    Check('file sets: deleted', not Shell.Desktops.HasFileSets and not FindCommand('window.openFileSet').IsAvailable, '');
    DeleteFile(Shell.Desktops.FileSetsFileOverride);
    Shell.Desktops.FileSetsFileOverride := '';
    Check('file sets', SetSaved.Contains('"name":"work"') and not SetSaved.Contains('"count":0') and
      SetNames.Contains('"work"') and (Copy(SetOpened, Pos('"count"', SetOpened), 20) = Copy(SetSaved, Pos('"count"', SetSaved), 20)) and
      SetMissing.Contains('none'), SetSaved + ' / ' + SetNames + ' / ' + SetOpened + ' / ' + SetMissing);

    Check('components to code', (ComponentsCode.Replace(sLineBreak, '|') = ExpectedCode) and
      (CodeDeclarations = 'P: TPanel;' + sLineBreak + 'L: TLabel;' + sLineBreak), ComponentsCode.Replace(sLineBreak, '|'));
    { GExperts' Replace Components: the text (a value of lines, a brace in a string, a child block), then Button1
      a check box with its handler and field, and one undo back (the unit too) }
    var ReplaceDropped: TArray<string>;
    var ClassReplacedText := ReplaceFormClassText('form F: TF {' + #10 + '  B: TButton {' + #10 + '    Bounds = (1, 2, 3, 4)' + #10 +
      '    Caption = "a } b"' + #10 + '    Hint = """' + #10 + 'x { y' + #10 + '"""' + #10 + '    Tag = 3' + #10 +
      '    Font.Size = 10' + #10 + '    L: TLabel {' + #10 + '      Caption = "c"' + #10 + '    }' + #10 + '  }' + #10 + '}' + #10,
      'b', TComponent, ReplaceDropped);
    var ReplaceTextRight := (ClassReplacedText = 'form F: TF {' + #10 + '  B: TComponent {' + #10 + '    Bounds = (1, 2, 3, 4)' + #10 +
      '    Tag = 3' + #10 + '    L: TLabel {' + #10 + '      Caption = "c"' + #10 + '    }' + #10 + '  }' + #10 + '}' + #10) and
      (string.Join(',', ReplaceDropped) = 'Caption,Hint,Font.Size');
    var UnitBeforeReplace := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
    var ReplaceAnswer := ExecuteCommand('form.replaceClass', '{"path":' + JsonValueText(DesignFile) +
      ',"names":["Button1"],"class":"TCheckBox"}');
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DesignFile) then NewDesign := Open;
    var ReplacedComponent := NewDesign.Surface.FindComponent('Button1');
    var ReplacedClass := if Assigned(ReplacedComponent) then ReplacedComponent.ClassName else 'none';
    var ReplacedUnit := Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas');
    var ReplacedHandler := NewDesign.Designed.Events.Values['Button1.OnClick'];
    Shell.FormDesigner.UndoDesign(NewDesign);
    for var Open in Shell.FormDesigner.Designs do if SameText(Open.FileName, DesignFile) then NewDesign := Open;
    var UndoneComponent := NewDesign.Surface.FindComponent('Button1');
    var UndoneClass := if Assigned(UndoneComponent) then UndoneComponent.ClassName else 'none';
    Check('replace a component''s class (form text, unit, undo)', ReplaceTextRight and (ReplacedClass = 'TCheckBox') and
      ReplacedUnit.Contains('Button1: TCheckBox') and (ReplacedHandler = 'Button1Click') and (UndoneClass = 'TButton') and
      SameCode(Shell.UnitText(ExtractFilePath(MainFile) + 'Unit1.pas'), UnitBeforeReplace),
      Format('text %s [%s] %s %s handler=%s undone %s ', [BoolToStr(ReplaceTextRight, True), string.Join(',', ReplaceDropped),
      ReplacedClass, BoolToStr(ReplacedUnit.Contains('Button1: TCheckBox'), True), ReplacedHandler, UndoneClass]) + ReplaceAnswer +
      ' // ' + ClassReplacedText.Replace(#10, ' / '));
    { Component > Create Component Template: the button (its event link left behind) onto the Templates page,
      then placed back on the form as a paste; the test's own folder, removed after }
    Shell.TemplatesFolder := TPath.Combine(ExtractFilePath(MainFile), 'templates-check');
    var ButtonControl := NewDesign.Surface.FindComponent('Button1');
    if ButtonControl is Vcl.Base.Controls.TControl then
      NewDesign.Designer.Select(Vcl.Base.Controls.TControl(ButtonControl));
    var TemplateMade := Shell.FormDesigner.CreateComponentTemplate(NewDesign, 'CheckTemplate');
    { one given a page (Standard: after its components, before the next page) and an icon (TButton's), kept in
      its .json }
    var PagedMade := Shell.FormDesigner.CreateComponentTemplate(NewDesign, 'CheckPaged', 'Standard', 'TButton');
    var PagedVisible := string.Join(',', Shell.Palette.VisibleNames);
    var StandardAt := PagedVisible.IndexOf('[Standard]');
    var PagedAt := PagedVisible.IndexOf(',CheckPaged');
    var AfterStandardAt := PagedVisible.IndexOf('[', StandardAt + 1);
    var PagedInfo := if FileExists(TPath.Combine(Shell.TemplatesFolder, 'CheckPaged.json')) then
      TFile.ReadAllText(TPath.Combine(Shell.TemplatesFolder, 'CheckPaged.json'), TEncoding.UTF8) else '';
    Check('component template: its page and icon', PagedMade and (StandardAt >= 0) and (PagedAt > StandardAt) and
      ((AfterStandardAt < 0) or (PagedAt < AfterStandardAt)) and PagedInfo.Contains('"Standard"') and
      PagedInfo.Contains('"TButton"') and not MatchText('Standard', Shell.Palette.TemplateOnlyPages),
      Format('made %s at %d (Standard %d, next %d) %s', [BoolToStr(PagedMade, True), PagedAt, StandardAt, AfterStandardAt,
        PagedInfo]));
    System.SysUtils.DeleteFile(TPath.Combine(Shell.TemplatesFolder, 'CheckPaged.form'));
    System.SysUtils.DeleteFile(TPath.Combine(Shell.TemplatesFolder, 'CheckPaged.json'));
    Shell.FormDesigner.LoadComponentTemplates;
    var TemplateText := if FileExists(TPath.Combine(Shell.TemplatesFolder, 'CheckTemplate.form')) then
      TFile.ReadAllText(TPath.Combine(Shell.TemplatesFolder, 'CheckTemplate.form'), TEncoding.UTF8) else '';
    var TemplateShown := string.Join(',', Shell.Palette.VisibleNames).Contains('[Templates],CheckTemplate');
    var ComponentsBefore := NewDesign.Surface.ComponentCount;
    var TemplatePlaced := Shell.FormDesigner.PlaceComponentTemplate(NewDesign, 'CheckTemplate');
    var ComponentsAfter := NewDesign.Surface.ComponentCount;
    { the placed copy taken out again: the steps below know the form with one button }
    NewDesign.Designer.DeleteSelected;
    var ComponentsAgain := NewDesign.Surface.ComponentCount;
    TDirectory.Delete(Shell.TemplatesFolder, True);
    Shell.FormDesigner.LoadComponentTemplates;
    Check('component template', TemplateMade and TemplateShown and TemplatePlaced and (ComponentsAfter = ComponentsBefore + 1) and (ComponentsAgain = ComponentsBefore) and
      TemplateText.Contains('TButton') and not TemplateText.Contains('OnClick') and
      not string.Join(',', Shell.Palette.VisibleNames).Contains('[Templates]'),
      Format('made %s shown %s placed %s, %d -> %d', [BoolToStr(TemplateMade, True), BoolToStr(TemplateShown, True),
        BoolToStr(TemplatePlaced, True), ComponentsBefore, ComponentsAfter]));
    { a statement in the body (the caret's line), so saving keeps the handler }
    Shell.ActiveEditor.Lines[Shell.ActiveEditor.TextPosition.Line] := '  Close;';
    try
      Shell.SaveAll;
    except
      { a file the IDE wrote itself and did not say so }
      on EAbort do
        Check('save all: nothing changed outside', False, Shell.FileSync.LastNotice);
    end;
    var FormFileText := TFile.ReadAllText(ExtractFilePath(MainFile) + 'Unit1.form', TEncoding.UTF8);
    Check('double click: the handler', (ButtonName = '"Button1"') and (Pos('procedure Button1Click(Sender: TObject);', FormUnit) > 0) and
      (Pos('procedure TForm1.Button1Click(Sender: TObject);', FormUnit) > 0) and (Pos('OnClick = Button1Click', FormFileText) > 0) and
      SameText(ExtractFileName(Shell.Tabs.ActivePage.Hint), 'Unit1.pas'), FormFileText.Replace(#10, ' / '));
    { the palette and the form: pick TEdit, click the form - it is there, named and showing its name;
      the inspector's event column: a typed handler name goes into the code and the form file }
    Shell.Tabs.ActivePage := NewDesign.Page;
    Shell.FormDesigner.PlaceDesigns;
    Shell.FormDesigner.PalettePick(Shell.Palette, Vcl.Edit.TEdit);
    { at 120, 200 on the form: the IDE's window gets the click (the form has no window) }
    var ClickPoint := NewDesign.Surface.PixelsToScreen(Point(120, 200));
    Winapi.Windows.ScreenToClient(Shell.Handle, ClickPoint);
    var ClickAt := LPARAM(Word(ClickPoint.X) or (Cardinal(Word(ClickPoint.Y)) shl 16));
    SendMessage(Shell.Handle, WM_LBUTTONDOWN, MK_LBUTTON, ClickAt);
    SendMessage(Shell.Handle, WM_LBUTTONUP, 0, ClickAt);
    var Placed := NewDesign.Surface.FindComponent('Edit1');
    { the right button on the form: the designer menu opens where it was pressed (the form has no window: the
      IDE's window gets the press, the designer the point) }
    var MenuOpenedAt := Default(TRect);
    var DesignMenuOpened := False;
    Vcl.Base.Forms.Queue(procedure
      begin
        DesignMenuOpened := HasActivePopup;
        MenuOpenedAt := ActivePopupScreenRect;
        CloseAllBarPopups;
      end);
    var RightAt := NewDesign.Surface.PixelsToScreen(Point(300, 250));
    var RightClient := RightAt;
    Winapi.Windows.ScreenToClient(Shell.Handle, RightClient);
    var RightParam := LPARAM(Word(RightClient.X) or (Cardinal(Word(RightClient.Y)) shl 16));
    SendMessage(Shell.Handle, WM_RBUTTONDOWN, MK_RBUTTON, RightParam);
    SendMessage(Shell.Handle, WM_RBUTTONUP, 0, RightParam);
    Pump;
    { asked for where it was pressed (the menu itself is then kept on the monitor: an unattended run's window is
      off it, so the menu's own place is not the point here) }
    Check('designer menu on the right button', DesignMenuOpened and (Abs(Shell.FormDesigner.DesignPopupAt.X - RightAt.X) <= 2) and
      (Abs(Shell.FormDesigner.DesignPopupAt.Y - RightAt.Y) <= 2) and Assigned(Shell.FormDesigner.DesignPopup) and not HasActivePopup,
      Format('opened=%s asked at %d,%d (pressed %d,%d), shown at %d,%d', [BoolToStr(DesignMenuOpened, True),
        Shell.FormDesigner.DesignPopupAt.X, Shell.FormDesigner.DesignPopupAt.Y, RightAt.X, RightAt.Y, MenuOpenedAt.Left, MenuOpenedAt.Top]));
    { every panel's menu: its own items, then Docking >, Auto Hide, Close (the palette's own: Sort >) }
    var PanelMenuSeen: TArray<string> := nil;
    for var MenuPanelId in ['palette', 'errors', 'terminal', 'changes'] do
    begin
      Vcl.Base.Forms.Queue(procedure
        begin
          if HasActivePopup and Assigned(Shell.PanelPopup) then
            PanelMenuSeen := PanelMenuSeen + [Shell.PanelPopupFor + '|' + Shell.PanelPopup.Items[0].Caption + '|' +
              Shell.PanelPopup.Items[Shell.PanelPopup.Items.Count - 1].Caption];
          CloseAllBarPopups;
        end);
      var MenuHandled := False;
      Shell.PanelContextPopup(Shell.PanelById(MenuPanelId), Point(-1, -1), MenuHandled);
      Pump;
    end;
    TestOnePopup;
    { the code editor's menu on the right button: its items are the IDE's commands (Cut is one) }
    var EditorMenuItems := 0;
    var EditorMenuHasCut := False;
    { a plugin's item in the editor's menu (menu.addContextItem): at its end, what it was opened on kept }
    var EditorMenuLast := '';
    var EditorMenuCaptions := '';
    var MenuEditor := Shell.OpenFile(ChangeFileExt(NewDesign.FileName, '.pas'));
    { Tools > Options > Editor Display: an editor takes them }
    var KeptDisplay := Shell.Options;
    Shell.Options.EditorTabsToSpaces := False;
    Shell.Options.EditorSmartTabs := True;
    Shell.Options.EditorPastEndOfLine := True;
    Shell.Options.EditorRightMargin := True;
    Shell.Options.EditorRightMarginColumn := 100;
    Shell.Options.EditorActiveLine := False;
    { the Editor page's and the languages' common ones (their defaults on: off; off: on) }
    Shell.Options.EditorAutoIndent := False;
    Shell.Options.EditorGroupUndo := False;
    Shell.Options.EditorUndoAfterSave := False;
    Shell.Options.EditorBracePairs := False;
    Shell.Options.EditorKeepTrailingBlanks := False;
    Shell.Options.EditorShowSpaces := True;
    Shell.Settings.ApplyEditorOptions(MenuEditor);
    var DisplayTaken := not (toTabsToSpaces in MenuEditor.Tabs.Options) and (toPreviousLineIndent in MenuEditor.Tabs.Options) and
      (soPastEndOfLine in MenuEditor.Scroll.Options) and MenuEditor.RightMargin.Visible and
      (MenuEditor.RightMargin.Position = 100) and not MenuEditor.ActiveLine.Visible and
      not (eoAutoIndent in MenuEditor.Options) and (eoTrimTrailingSpaces in MenuEditor.Options) and
      (MenuEditor.Undo.Options = []) and not MenuEditor.MatchingPairs.Active and MenuEditor.SpecialChars.Visible;
    Shell.Options := KeptDisplay;
    Shell.Settings.ApplyEditorOptions(MenuEditor);
    var DisplayBack := (toTabsToSpaces in MenuEditor.Tabs.Options) and (MenuEditor.RightMargin.Position = 80) and
      MenuEditor.ActiveLine.Visible and (eoAutoIndent in MenuEditor.Options) and
      not (eoTrimTrailingSpaces in MenuEditor.Options) and (MenuEditor.Undo.Options = [uoGroupUndo, uoUndoAfterSave]) and
      MenuEditor.MatchingPairs.Active and not MenuEditor.SpecialChars.Visible;
    Check('options: editor display', DisplayTaken and DisplayBack, BoolToStr(DisplayTaken, True) + ' ' +
      BoolToStr(DisplayBack, True));
    { Autorecover: the unsaved edit kept, the text back, put back from the kept text }
    var MenuEditorText := MenuEditor.Text;
    var MenuEditorModified := MenuEditor.Modified;
    ReplaceEditorText(MenuEditor, MenuEditorText + '// recovered' + sLineBreak);
    MenuEditor.Modified := True;
    var Kept := Shell.RecoveryText;
    ReplaceEditorText(MenuEditor, MenuEditorText);
    MenuEditor.Modified := False;
    { only this file's (a form remade would leave the test's design behind) }
    var OnlyThis := JsonObjectOf(['files', JsonArrayOf([JsonObjectOf(['file', ChangeFileExt(NewDesign.FileName,
      '.pas'), 'text', MenuEditorText + '// recovered' + sLineBreak])])]);
    var OnlyThisText := OnlyThis.ToJSON(False);
    OnlyThis.Free;
    var RecoveredCount := Shell.RestoreRecovery(OnlyThisText);
    var Recovered := MenuEditor.Text.Contains('// recovered') and MenuEditor.Modified;
    ReplaceEditorText(MenuEditor, MenuEditorText);
    MenuEditor.Modified := MenuEditorModified;
    Check('autorecover', Kept.Contains('// recovered') and (RecoveredCount = 1) and Recovered,
      Format('%d %s', [RecoveredCount, BoolToStr(Recovered, True)]));
    { a panel menu left open by the loop above would be the active one when this one is looked at }
    CloseAllBarPopups;
    Pump;
    Vcl.Base.Forms.Queue(procedure
      begin
        if HasActivePopup and Assigned(Shell.EditorPopup) then
        begin
          EditorMenuItems := Shell.EditorPopup.Items.Count;
          for var MenuIndex := 0 to Shell.EditorPopup.Items.Count - 1 do
            EditorMenuHasCut := EditorMenuHasCut or (PlainCaption(Shell.EditorPopup.Items[MenuIndex].Caption) = PlainCaption(FindCommand('edit.cut').Caption));
          if not EditorMenuHasCut then
            for var MenuIndex := 0 to Shell.EditorPopup.Items.Count - 1 do
              EditorMenuCaptions := EditorMenuCaptions + Shell.EditorPopup.Items[MenuIndex].Caption + '|';
          EditorMenuLast := PlainCaption(Shell.EditorPopup.Items[Shell.EditorPopup.Items.Count - 1].Caption);
        end;
        CloseAllBarPopups;
      end);
    ExecuteCommand('menu.addContextItem', '{"context":"editor","command":"search.goToLine"}');
    var EditorMenuHandled := False;
    Shell.EditorContextPopup(MenuEditor, Point(-1, -1), EditorMenuHandled);
    Pump;
    var ContextRemoved := ExecuteCommand('menu.removeItem', '{"command":"search.goToLine"}');
    Check('context menu: a plugin''s item', (EditorMenuLast = PlainCaption(FindCommand('search.goToLine').Caption)) and
      (Shell.UiApi.MenuContext = 'editor') and (Shell.UiApi.MenuContextLine = MenuEditor.TextPosition.Line + 1) and
      (ContextRemoved = '1'), EditorMenuLast + ' ' + Shell.UiApi.MenuContext + ' ' + ContextRemoved);
    { Toggle Bookmarks > 3: set, then cleared again }
    MenuEditor.SetFocus;
    var MarksBefore := Shell.RefreshBookmarks;
    ExecuteCommand('editor.bookmark.toggle.3');
    var MarksSet := Length(Shell.BookmarkAt);
    var SlotPlace: TTextEditorTextPosition;
    var SlotThree := MenuEditor.GetBookmark(3, SlotPlace);
    ExecuteCommand('editor.bookmark.toggle.3');
    { To-Do: added at the caret, changed, taken away }
    Shell.RefreshToDo;
    var ToDosBefore := Length(Shell.ToDoPlaces);
    MenuEditor.TextPosition := GetPosition(0, 1);
    ExecuteCommand('editor.addToDo', '{"text":"menu test"}');
    var ToDoAdded := (Length(Shell.ToDoPlaces) = ToDosBefore + 1) and MenuEditor.Text.Contains('{ TODO : menu test }');
    var ToDoIndex := -1;
    for var Index := 0 to Shell.ToDoList.Items.Count - 1 do
      if Shell.ToDoList.Items[Index].Caption.Contains('menu test') then
        ToDoIndex := Index;
    Shell.ChangeToDo(ToDoIndex, 'menu changed');
    var ToDoChanged := MenuEditor.Text.Contains('{ TODO : menu changed }') and not MenuEditor.Text.Contains('menu test');
    for var Index := 0 to Shell.ToDoList.Items.Count - 1 do
      if Shell.ToDoList.Items[Index].Caption.Contains('menu changed') then
        ToDoIndex := Index;
    Shell.ChangeToDo(ToDoIndex, '');
    Check('to-do: add, edit, delete', ToDoAdded and ToDoChanged and not MenuEditor.Text.Contains('TODO : menu') and
      (Length(Shell.ToDoPlaces) = ToDosBefore), Format('%d, added %s, changed %s, then %d', [ToDosBefore,
      BoolToStr(ToDoAdded, True), BoolToStr(ToDoChanged, True), Length(Shell.ToDoPlaces)]));
    Check('editor menu: bookmark 3 toggled', SlotThree and (MarksSet = MarksBefore + 1) and (Length(Shell.BookmarkAt) = MarksBefore),
      Format('%d, %d, %d', [MarksBefore, MarksSet, Length(Shell.BookmarkAt)]));
    { Sync Edit on and off from the command (the editor's own feature): a word selected (a block only marks the
      range it works in) }
    MenuEditor.SelectionStartPosition := GetPosition(1, 0);
    MenuEditor.SelectionEndPosition := GetPosition(5, 0);
    ExecuteCommand('refactor.syncEdit');
    var SyncOn := MenuEditor.SyncEdit.Visible;
    ExecuteCommand('refactor.syncEdit');
    Check('sync edit command', SyncOn and not MenuEditor.SyncEdit.Visible, BoolToStr(SyncOn, True));
    // an IFDEF .. ENDIF directive pair folds (as REGION does): one fold range more than the text with plain comments
    var FoldText := 'unit Folds;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + '{$IFDEF DEBUG}' +
      sLineBreak + 'procedure A;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + '{$ENDIF}' + sLineBreak + 'end.';
    var FoldsBefore := MenuEditor.Text;
    MenuEditor.Text := FoldText.Replace('{$IFDEF DEBUG}', '{ DEBUG }').Replace('{$ENDIF}', '{ }');
    Pump;
    var PlainFolds := MenuEditor.AllCodeFoldingRanges.AllCount;
    MenuEditor.Text := FoldText;
    Pump;
    var IfdefFolds := MenuEditor.AllCodeFoldingRanges.AllCount;
    MenuEditor.Text := FoldsBefore;
    Check('folding: {$IFDEF}', IfdefFolds = PlainFolds + 1, Format('%d, %d', [PlainFolds, IfdefFolds]));
    { Encoding >: UTF-16 LE chosen, then UTF-8 again }
    var EncodingBefore := MenuEditor.Lines.Encoding;
    ExecuteCommand('editor.encoding.utf16le');
    var EncodedAs := EncodingName(MenuEditor.Lines.Encoding);
    var EncodingTitle := FindCommand('editor.encoding.utf16le').Caption;
    MenuEditor.Lines.Encoding := EncodingBefore;
    MenuEditor.Modified := False;
    Check('editor: encoding', (EncodedAs = 'UTF-16 LE') and EncodingTitle.StartsWith(#$2713), EncodedAs + ' / ' + EncodingTitle);
    { the main menu greys a command the IDE does not do (CPU window: done; Import Component: put off) }
    { Explorer's file types: the project file and the group; registered, seen and removed again (a type of the test's
      own - the real ones only when the user turns them on in Tools > Options) }
    var AssociationSpecs := FileAssociations;
    var TrialSpec := TFileAssocSpec.Make('.lumiselftest', 'LumiStudio.SelfTest.1', 'lumiStudio self-test');
    var TrialRegistered := False;
    var TrialRemoved := False;
    try
      TFileAssoc.Register(TrialSpec);
      TrialRegistered := TFileAssoc.IsRegistered(TrialSpec);
    finally
      TFileAssoc.Unregister(TrialSpec);
      TrialRemoved := not TFileAssoc.IsRegistered(TrialSpec);
    end;
    Check('options: Explorer file types', (Length(AssociationSpecs) = 6) and (AssociationSpecs[0].Extension = '.lumiproj') and
      (AssociationSpecs[1].Extension = '.lumigroup') and (AssociationSpecs[2].Extension = '.fpr') and
      (AssociationSpecs[4].Extension = '.pas') and (AssociationSpecs[5].Extension = '.form') and TrialRegistered and TrialRemoved,
      Format('%d specs, registered %s, removed %s', [Length(AssociationSpecs), BoolToStr(TrialRegistered, True),
      BoolToStr(TrialRemoved, True)]));
    { the same through the open API: the types listed with their state; a type not among them refused (the
      registry not touched) }
    { each type's icon in lumiStudio.exe: the resource its negative index names }
    var IconsMissing := '';
    for var Spec in AssociationSpecs do
      if (Spec.IconIndex >= 0) or (FindResource(MainInstance, PChar(NativeUInt(-Spec.IconIndex)), RT_GROUP_ICON) = 0) then
        IconsMissing := IconsMissing + ' ' + Spec.Extension;
    Check('options: file type icons', IconsMissing = '', 'missing:' + IconsMissing);
    var AssociationsAnswer := ExecuteCommand('options.fileAssociations');
    var UnknownTypeRefused := False;
    try
      ExecuteCommand('options.setFileAssociation', '{"extension":".lumiselftest","open":true}');
    except
      on E: Exception do
        UnknownTypeRefused := E.Message.Contains('no file type .lumiselftest');
    end;
    Check('options: file types through the API', AssociationsAnswer.Contains('"extension":".pas"') and
      AssociationsAnswer.Contains('"progId":"LumiStudio.Form.1"') and AssociationsAnswer.Contains('"registered":') and
      UnknownTypeRefused, AssociationsAnswer);
    { F1 on a Windows API name: its own page (win32gen's table), a W function's under its Delphi name too; a name
      not in the table: a search }
    var CreateFileHelp := Win32HelpUrl('CreateFile');
    var RectHelp := Win32HelpUrl('RECT');
    var UnknownHelp := Win32HelpUrl('NoSuchApiName');
    Check('F1: Windows API documentation', (CreateFileHelp = 'https://learn.microsoft.com/windows/win32/api/fileapi/nf-fileapi-createfilew') and
      RectHelp.EndsWith('/ns-windef-rect') and UnknownHelp.Contains('search/?terms=NoSuchApiName'),
      CreateFileHelp + ' / ' + RectHelp + ' / ' + UnknownHelp);
    { the commands of the API in the main menu too: their own handlers, not grey }
    var MenuApiGrey := '';
    for var MenuApiId in ['editor.alignLines', 'editor.swapAssignment', 'editor.copyAsHtml', 'form.check', 'messages.next',
      'editor.goToUses', 'file.compare', 'editor.extractAllStrings', 'project.peInfo', 'project.archive', 'options.export',
      'options.import', 'window.saveFileSet', 'window.openFileSet'] do
      if (FindCommand(MenuApiId) = nil) or Assigned(FindCommand(MenuApiId).EnabledPredicate) then
        MenuApiGrey := MenuApiGrey + ' ' + MenuApiId;
    Check('menus: the API''s commands in the main menu work', MenuApiGrey = '', MenuApiGrey);
    Check('menus: Component > Import Component has its handler', FindCommand('component.import').IsEnabled,
      BoolToStr(FindCommand('component.import').IsEnabled, True));
    { Import Component: Windows' Scripting library (scrrun.dll) as a unit - its dual interface (safecall), its
      dispinterface, an enumeration's constants, a class's creator }
    var ImportFolder := TPath.Combine(TPath.GetTempPath, 'lumi-import-check');
    var ImportedText := '';
    var ImportError := '';
    var SystemFolder: array[0..MAX_PATH] of WideChar;
    GetSystemDirectoryW(@SystemFolder[0], Length(SystemFolder));
    try
      var Imported := Shell.ComponentWizards.ImportTypeLibraryTo(TPath.Combine(string(SystemFolder), 'scrrun.dll'),
        ImportFolder, '');
      ImportedText := TFile.ReadAllText(Imported, TEncoding.UTF8);
    except
      on E: Exception do
        ImportError := E.Message;
    end;
    if DirectoryExists(ImportFolder) then
      TDirectory.Delete(ImportFolder, True);
    Check('component import: a type library as a unit', ImportedText.Contains('unit Scripting_TLB;') and
      ImportedText.Contains('IFileSystem3 = interface(IFileSystem)') and ImportedText.Contains('IFileSystem3Disp = dispinterface') and
      ImportedText.Contains('; safecall;') and ImportedText.Contains('ForReading = $00000001;') and
      ImportedText.Contains('class function CoFileSystemObject.Create: IFileSystem3;'),
      ImportError + ' ' + Copy(ImportedText, 1, 200));
    { an ActiveX control (the Web Browser, in ieframe.dll): a class of TOleControl with its default interface and the
      events of its default source interface typed }
    var ControlText := '';
    var ControlError := '';
    try
      var BrowserFolder := TPath.Combine(TPath.GetTempPath, 'lumi-import-control');
      var BrowserLibrary := Shell.ComponentWizards.ImportTypeLibraryTo(
        TPath.Combine(string(SystemFolder), 'ieframe.dll'), BrowserFolder, '');
      ControlText := TFile.ReadAllText(BrowserLibrary, TEncoding.UTF8);
      TDirectory.Delete(BrowserFolder, True);
    except
      on E: Exception do
        ControlError := E.Message;
    end;
    Check('component import: an ActiveX control as a class', ControlText.Contains('TWebBrowser = class(TOleControl)') and
      ControlText.Contains('property DefaultInterface: IWebBrowser2 read GetDefaultInterface;') and
      ControlText.Contains('property OnDocumentComplete: TWebBrowserDocumentCompleteEvent') and
      ControlText.Contains('OleSetByRef(AArguments[1], A1);'), ControlError + ' ' + Copy(ControlText, 1, 100));
    { Help (F1): a declaration's comment - over it (braces, //, ///  with XML tags), after it on its line, none }
    var DocLines: TArray<string> := ['type', '  { a box', '    of things }', '  [Weak]', '  TBox = class', '  /// <summary>The count.</summary>',
      '  /// <param name="A">the first</param>', '  function Count(A: Integer): Integer;', '  Size: Integer; // its size', '  Plain: Integer;'];
    var BraceDoc := DeclarationComment(DocLines, 5);
    var XmlDoc := DeclarationComment(DocLines, 8);
    var AfterDoc := DeclarationComment(DocLines, 9);
    var NoDoc := DeclarationComment(DocLines, 10);
    Check('help: declaration comments', (BraceDoc = 'a box' + sLineBreak + 'of things') and
      (XmlDoc = 'The count.' + sLineBreak + 'A: the first') and (AfterDoc = 'its size') and (NoDoc = ''),
      Format('[%s] [%s] [%s] [%s]', [BraceDoc, XmlDoc, AfterDoc, NoDoc]).Replace(sLineBreak, '|'));
    { XML doc comments (Insight.XmlDoc): the block over a declaration read into its parts, written back the same, the
      parameters from a signature }
    var DocFirst, DocCount: Integer;
    var DocFound := FindXmlDocBlock(DocLines, 7, DocFirst, DocCount);
    var DocParts := ParseXmlDoc(Copy(DocLines, DocFirst, DocCount));
    Check('xml doc: read', DocFound and (DocFirst = 5) and (DocCount = 2) and (DocParts.Summary = 'The count.') and
      (DocParts.ParamText('A') = 'the first'), Format('%d %d [%s] [%s]', [DocFirst, DocCount, DocParts.Summary, DocParts.ParamText('A')]));
    var DocWritten := string.Join('|', FormatXmlDoc(DocParts, '  ', True));
    Check('xml doc: written', DocWritten = '  /// <summary>|  ///   The count.|  /// </summary>|  /// <param name="A">the first</param>|' +
      '  /// <returns></returns>', DocWritten);
    var SigNames: TArray<string>;
    var SigResult: Boolean;
    SignatureParts('(const A: string; var [Ref] B, C: Integer; D: TProc<string, Integer> = nil): Boolean', SigNames, SigResult);
    var SigProcNames: TArray<string>;
    var SigProcResult: Boolean;
    SignatureParts('', SigProcNames, SigProcResult);
    Check('xml doc: signature', (string.Join(',', SigNames) = 'A,B,C,D') and SigResult and (Length(SigProcNames) = 0) and not SigProcResult,
      string.Join(',', SigNames));
    var Fitted := FitXmlDoc(DocParts, ['B', 'A']);
    Check('xml doc: fitted keeps what was written', (Length(Fitted.Params) = 2) and (Fitted.Params[0].Name = 'B') and
      (Fitted.Params[1].Text = 'the first'), IntToStr(Length(Fitted.Params)));
    TestNewPackages;
    { View > Data Explorer: a REST data set put into a form file of the project - its URL (the connection's base
      and its select path; the connection after it) and its fields in the tree }
    var DataForm := TPath.Combine(Shell.FFolder, 'DataCheck.form');
    TFile.WriteAllText(DataForm, 'format 1' + sLineBreak + sLineBreak + 'form DataCheck: TForm {' + sLineBreak +
      '  Customers: TRestDataSet {' + sLineBreak + '    Connection = Backend' + sLineBreak +
      '    SelectEndpoint = {' + sLineBreak + '      Path = "/customers"' + sLineBreak + '    }' + sLineBreak +
      '    FieldDefs = [' + sLineBreak + '      {' + sLineBreak + '        Name = "id"' + sLineBreak +
      '        DataType = ftInteger' + sLineBreak + '      }' + sLineBreak + '      {' + sLineBreak +
      '        Name = "name"' + sLineBreak + '        DataType = ftString' + sLineBreak + '      }' + sLineBreak +
      '    ]' + sLineBreak + '  }' + sLineBreak + '  Backend: TRestConnection {' + sLineBreak +
      '    BaseUrl = "http://127.0.0.1:1/"' + sLineBreak + '  }' + sLineBreak + '}' + sLineBreak, TEncoding.UTF8);
    ExecuteCommand('view.dataExplorer');
    var DataNodes := '';
    for var Index := 0 to Shell.DataTree.RootNodes.Count - 1 do
    begin
      var DataRoot := TTreeNode(Shell.DataTree.RootNodes.Items[Index]);
      DataNodes := DataNodes + DataRoot.Text + '[' + DataRoot.Hint + ']';
      for var Child := 0 to DataRoot.Children.Count - 1 do
        DataNodes := DataNodes + ' ' + TTreeNode(DataRoot.Children.Items[Child]).Text;
    end;
    SysUtils.DeleteFile(DataForm);
    Shell.ShowDockPanel('project');
    Check('data explorer', DataNodes.Contains('DataCheck.Customers[http://127.0.0.1:1/customers]') and DataNodes.Contains(' id') and
      DataNodes.Contains(' name'), DataNodes);
    { View > Model View: a tab with the viewer; the project's classes (Shapes' TShape and its heirs) and units as the
      model it draws }
    var Viewer := Shell.ModelViewer;
    Viewer.Scope := msProject;
    Viewer.Units := False;
    var ClassModel := Viewer.BuildModel;
    var ClassText := ModelSource(ClassModel);
    Viewer.Units := True;
    var UnitModel := Viewer.BuildModel;
    Viewer.Units := False;
    { the project group (no group file here: the active project alone) }
    Viewer.Scope := msGroup;
    var GroupModel := Viewer.BuildModel;
    Viewer.Scope := msUnit;
    var PageBeforeModel := Shell.Tabs.ActivePage;
    ExecuteCommand('view.modelView');
    var InTab := Viewer.Owns(Shell.Tabs.ActivePage) and Assigned(Viewer.View) and (Length(Viewer.View.Model.Nodes) > 0);
    { closed as a user closes it; the viewer is a tab of the editor area now, and closing it leaves its neighbour in
      front: the tab that was in front back there, for the checks after this one }
    Shell.CloseActive;
    Shell.Tabs.ActivePage := PageBeforeModel;
    var ClosedAgain := not Viewer.Owns(Shell.Tabs.ActivePage) and (Viewer.Tab = nil);
    Check('model view', ClassText.StartsWith('classDiagram') and ClassText.Contains('class TShape') and
      (UnitModel.IndexOf('Shapes') >= 0) and (GroupModel.IndexOf('TShape') >= 0) and InTab and ClosedAgain,
      Copy(ClassText, 1, 300).Replace(sLineBreak, ' '));
    { the class diagram of one unit: its classes, one step out for what they are tied to, the lines between }
    var FocusOutline := ParseOutline('unit A; interface type TItem = class end; TOwner = class(TBase, IThing) private ' +
      'FItem: TItem; FOther: TList<TOutsider>; end; implementation end.');
    var OtherOutline := ParseOutline('unit B; interface type TOutsider = class end; TBase = class end; ' +
      'TUnrelated = class end; implementation end.');
    var OneUnit := UnitDiagramSource(FocusOutline, [FocusOutline, OtherOutline]);
    FocusOutline.Free;
    OtherOutline.Free;
    Check('class diagram of a unit', OneUnit.Contains('TOwner --> TItem : FItem') and
      OneUnit.Contains('TOwner --> TOutsider : FOther') and OneUnit.Contains('class TOutsider') and
      OneUnit.Contains('TBase <|-- TOwner') and OneUnit.Contains('IThing <|.. TOwner') and
      not OneUnit.Contains('TUnrelated'), OneUnit.Replace(sLineBreak, ' | '));
    TestCloneRepository;
    { Run > Attach to Process: the programs running, this user's (the IDE not among them) }
    var Running := Shell.Runner.RunningPrograms;
    var RunningNames := '';
    var SelfListed := False;
    for var Each in Running do
    begin
      RunningNames := RunningNames + ExtractFileName(Each.FileName) + ' ';
      if Each.Id = GetCurrentProcessId then
        SelfListed := True;
    end;
    Check('attach: running programs', (Length(Running) > 3) and not SelfListed and RunningNames.ToLower.Contains('explorer.exe'),
      Format('%d programs', [Length(Running)]));
    { Tools > Keymap: Visual Studio's keys (F5 runs, F9 a breakpoint), then Delphi's back }
    ExecuteCommand('tools.keymap.visualStudio');
    var VsRun := FindCommand('run.run').Shortcut;
    var VsByF9 := CommandForShortcut('F9');
    ExecuteCommand('tools.keymap.default');
    Check('keymap', (VsRun = 'F5') and Assigned(VsByF9) and (VsByF9.Name = 'run.toggleBreakpoint') and
      (FindCommand('run.run').Shortcut = 'F9') and (CommandForShortcut('F9').Name = 'run.run'),
      VsRun + ' / ' + FindCommand('run.run').Shortcut);
    { Check for Updates: a release tag against the IDE's version }
    { a tag a major version on is newer, the IDE's own is not (whatever IdeVersion is now) }
    Check('version compare', VersionNewer('v99.0.0', IdeVersion) and not VersionNewer('v' + IdeVersion, IdeVersion) and
      not VersionNewer('v0.1.0', '0.1.0') and
      VersionNewer('v0.10.0', '0.9.1') and not VersionNewer('v0.9.9', '0.10.0'), IdeVersion);
    { New Items: the new kinds the IDE makes }
    var NewIds := string.Join(',', Shell.NewItemIds);
    Check('new items', NewIds.Contains('file.new.form') and NewIds.Contains('file.new.unit') and NewIds.Contains('file.new.vclApp'),
      NewIds);
    TestProjectGroup;
    { Window: the open tabs after its commands, the one in front checked; again: not twice }
    Shell.WindowMenuPopup(nil);
    Shell.WindowMenuPopup(nil);
    var WindowTabs := '';
    var WindowChecked := '';
    if Assigned(Shell.WindowMenuItem) then
      for var Index := 0 to Shell.WindowMenuItem.Items.Count - 1 do
      begin
        var WindowItem := Shell.WindowMenuItem.Items[Index];
        WindowTabs := WindowTabs + PlainCaption(WindowItem.Caption) + '|';
        if WindowItem.Checked then
          WindowChecked := WindowItem.Caption;
      end;
    Check('window menu: the open tabs', Assigned(Shell.Tabs.ActivePage) and
      WindowChecked.EndsWith(' ' + StringReplace(Shell.Tabs.ActivePage.Caption, '&', '&&', [rfReplaceAll])) and
      (Length(WindowTabs.Split(['|'], TStringSplitOptions.ExcludeEmpty)) = Shell.WindowOwnItems + 1 + Shell.Tabs.PageCount), WindowTabs);
    { the status bars' menus: their groups (the editor's: 4 separators, Encoding > among them; the window's: Copy first) }
    var EditorStatusPopup := Shell.EditorStatusMenu;
    var MainStatusPopup := Shell.MainStatusMenu;
    var StatusSeparators := 0;
    var StatusEncoding := False;
    for var Index := 0 to EditorStatusPopup.Items.Count - 1 do
    begin
      if EditorStatusPopup.Items[Index].Caption = '-' then
        Inc(StatusSeparators);
      if EditorStatusPopup.Items[Index].Caption = SRes(@SMenuEncoding) then
        StatusEncoding := EditorStatusPopup.Items[Index].Items.Count = 7;
    end;
    Check('status bar menus', (StatusSeparators = 4) and StatusEncoding and
      (MainStatusPopup.Items[0].Caption = SRes(@SMenuCopyItem)),
      Format('%d %s %s', [StatusSeparators, BoolToStr(StatusEncoding, True), MainStatusPopup.Items[0].Caption]));
    EditorStatusPopup.Free;
    MainStatusPopup.Free;
    { the caption bar: the window's top, its buttons before the window buttons; a notice counted, then seen; the
      theme button changes the theme (and back) }
    var CaptionBar := Shell.TitleBar;
    var BarOrder := Assigned(CaptionBar) and (CaptionBar.Top = 0) and (Shell.TitleDesktop.Left < Shell.TitleSearch.Left) and
      (Shell.TitleSearch.Left < Shell.TitleNotices.Left) and
      (Shell.TitleNotices.Left < Shell.TitleLanguage.Left) and (Shell.TitleLanguage.Left < Shell.TitleTheme.Left) and
      (Shell.TitleTheme.Left + Shell.TitleTheme.Width <= CaptionBar.Button(cbMinimize).Left);
    var BarHits := Assigned(CaptionBar) and (CaptionBar.HitTest(Shell.TitleSearch.Left + 10, 16) = HTCLIENT) and
      (CaptionBar.HitTest(Shell.TitleDesktop.Left + 10, 16) = HTCLIENT) and (CaptionBar.HitTest(Shell.TitleDesktop.Left - 20, 16) = HTCAPTION);
    var Chip := Shell.TitleChip;
    var ProgramMenu := Shell.ProgramMenu;
    Check('caption bar: the program''s name and version, with its menu', Chip.Visible and Chip.Caption.StartsWith(ProductName + ' v' + IdeVersion) and
      (Chip.Left >= CaptionBar.IconRect.Right) and (Chip.Left + Chip.Width < Shell.TitleDesktop.Left) and
      (CaptionBar.HitTest(Chip.Left + 10, 16) = HTCLIENT) and (ProgramMenu.Items.Count = 6) and
      (ProgramMenu.Items[5].Caption = FindCommand('help.about').Caption),
      Format('%s %d..%d, icon to %g, %d items', [Chip.Caption, Chip.Left, Chip.Left + Chip.Width, CaptionBar.IconRect.Right, ProgramMenu.Items.Count]));
    ProgramMenu.Free;
    Shell.Notices := nil;
    Shell.UnreadNotices := 0;
    Shell.Notify('self-test');
    var NoticeCounted := (Shell.UnreadNotices = 1) and (Shell.TitleNotices.Caption = '1');
    var NoticeMenu := Shell.NoticeMenu;
    var NoticeListed := (NoticeMenu.Items.Count = 3) and NoticeMenu.Items[0].Caption.EndsWith('self-test');
    NoticeMenu.Free;
    var ThemeBefore := Shell.Options.Theme;
    Shell.ThemeToggleClick(nil);
    var ThemeFlipped := (Shell.Options.Theme <> ThemeBefore) and (Vcl.Themes.IsDarkTheme = (Shell.Options.Theme = 'dark')) and
      (Shell.TitleTheme.Glyph = (if Shell.Options.Theme = 'dark' then #$E706 else #$E708));
    Shell.ThemeToggleClick(nil);
    var LanguageList := Shell.LanguageEditor.LanguageMenu;
    var LanguagesChecked := 0;
    for var Index := 0 to LanguageList.Items.Count - 1 do
      if LanguageList.Items[Index].Checked then
        Inc(LanguagesChecked);
    Check('caption bar: the list of languages', (LanguageList.Items.Count = Length(IdeLanguages)) and
      (LanguagesChecked = 1), Format('%d %d', [LanguageList.Items.Count, LanguagesChecked]));
    Check('caption bar: its buttons, notices, theme', BarOrder and BarHits and NoticeCounted and NoticeListed and
      ThemeFlipped and (Shell.Options.Theme = ThemeBefore), Format('%s %s %s %s %s', [BoolToStr(BarOrder, True),
      BoolToStr(BarHits, True), BoolToStr(NoticeCounted, True), BoolToStr(NoticeListed, True), BoolToStr(ThemeFlipped, True)]));
    { File > Reopen: the recent projects (a test run keeps none: the empty item) }
    Shell.ReopenMenuPopup(nil);
    var ReopenItems := if Assigned(Shell.ReopenMenuItem) then Shell.ReopenMenuItem.Items.Count else -1;
    { Project > Add to Project: a file copied into the project's folder (a second time: not again) }
    var AddSource := TPath.Combine(ExtractFilePath(ParamStr(0)), 'AddedUnit.pas');
    TFile.WriteAllText(AddSource, 'unit AddedUnit;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
    var AddedFirst := Shell.ProjectArea.AddFilesToProject([AddSource]);
    var AddedAgain := Shell.ProjectArea.AddFilesToProject([AddSource]);
    var AddedThere := FileExists(TPath.Combine(Shell.FFolder, 'AddedUnit.pas'));
    System.SysUtils.DeleteFile(TPath.Combine(Shell.FFolder, 'AddedUnit.pas'));
    System.SysUtils.DeleteFile(AddSource);
    Shell.OpenFolder(Shell.FFolder);
    { dropped from Explorer onto the project manager: into the project }
    TFile.WriteAllText(AddSource, 'unit AddedUnit;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
    Shell.DropFiles([AddSource], Shell.Tree.PixelsToScreen(Point(10, 10)));
    var DroppedThere := FileExists(TPath.Combine(Shell.FFolder, 'AddedUnit.pas'));
    System.SysUtils.DeleteFile(TPath.Combine(Shell.FFolder, 'AddedUnit.pas'));
    System.SysUtils.DeleteFile(AddSource);
    Shell.OpenFolder(Shell.FFolder);
    Check('drop files on the project manager', DroppedThere, '');
    Check('file reopen, add to project', (ReopenItems >= 1) and (AddedFirst = 1) and (AddedAgain = 0) and AddedThere,
      Format('reopen %d, added %d then %d', [ReopenItems, AddedFirst, AddedAgain]));
    { Run > Parameters: kept in .lumiproj, split as a command line }
    var ParametersBefore := Shell.Runner.RunParameters;
    Shell.Runner.SetRunParameters('-v "a b" c');
    var ParametersKept := Shell.Runner.RunParameters;
    var Split := string.Join('|', SplitArguments(ParametersKept));
    Shell.Runner.SetRunParameters(ParametersBefore);
    Check('run parameters', (ParametersKept = '-v "a b" c') and (Split = '-v|a b|c') and (Shell.Runner.RunParameters = ParametersBefore),
      ParametersKept + ' / ' + Split);
    { Project Options > Debugger: the host, the working folder, the environment kept in .lumiproj (the parameters
      too); a program started with them runs in that folder and sees the variable, the IDE's own still there }
    var RunBefore := Shell.Runner.ReadRunSettings(Shell.FFolder);
    var RunWanted := RunBefore;
    RunWanted.Folder := 'runfolder';
    RunWanted.Host := 'host\Host.exe';
    RunWanted.Environment := ['LUMI_RUN_CHECK=시험 값', 'LUMI_RUN_OTHER=1'];
    ForceDirectories(TPath.Combine(Shell.FFolder, 'runfolder'));
    Shell.Runner.WriteRunSettings(Shell.FFolder, RunWanted);
    var RunBack := Shell.Runner.ReadRunSettings(Shell.FFolder);
    var RunFolderSeen := Shell.Runner.RunFolder;
    var RunTargetSeen := Shell.Runner.RunTarget;
    var RunEnvironmentSeen := Shell.Runner.RunEnvironment;
    Shell.Runner.WriteRunSettings(Shell.FFolder, RunBefore);
    var RunReport := TPath.Combine(TPath.Combine(Shell.FFolder, 'runfolder'), 'run.txt');
    { a batch file (cmd's /c "..." quoting stays out of it) by its full name (NoDefaultCurrentDirectoryInExePath=1:
      cmd does not look in the folder it runs in): the folder, the variable, PATH }
    TFile.WriteAllText(TPath.Combine(TPath.Combine(Shell.FFolder, 'runfolder'), 'run.cmd'),
      '@cd> run.txt'#13#10'@echo [%LUMI_RUN_OTHER%]>> run.txt'#13#10'@echo %PATH%>> run.txt'#13#10, TEncoding.ASCII);
    var RunStarted := TStartedProgram.Create(GetEnvironmentVariable('ComSpec'), ['/c', TPath.Combine(RunFolderSeen, 'run.cmd')],
      RunFolderSeen, RunEnvironmentSeen, True);
    var RunExit := -1;
    try
      var RunWaited := GetTickCount64;
      while RunStarted.Running and (GetTickCount64 - RunWaited < 10000) do
        Sleep(20);
      RunExit := RunStarted.ExitCode;
    finally
      RunStarted.Free;
    end;
    var RunSaid := if FileExists(RunReport) then TFile.ReadAllText(RunReport) else '';
    { the folder, the variable set, the IDE's PATH still there }
    var RunLines := RunSaid.Split([#13#10, #10], TStringSplitOptions.ExcludeEmpty);
    Check('project debugger settings', (RunBack.Folder = 'runfolder') and (RunBack.Host = 'host\Host.exe') and
      (string.Join(';', RunBack.Environment) = 'LUMI_RUN_CHECK=시험 값;LUMI_RUN_OTHER=1') and
      SameText(ExcludeTrailingPathDelimiter(RunFolderSeen), TPath.Combine(Shell.FFolder, 'runfolder')) and
      SameText(RunTargetSeen, TPath.Combine(Shell.FFolder, 'host\Host.exe')) and
      (Length(RunLines) >= 3) and RunLines[0].Trim.EndsWith('runfolder', True) and (RunLines[1].Trim = '[1]') and
      (RunLines[2].Trim <> '') and not RunLines[2].Contains('%PATH%'),
      RunFolderSeen + ' | ' + RunTargetSeen + ' | ' + RunSaid + ' | exit ' + IntToStr(RunExit));
    TDirectory.Delete(TPath.Combine(Shell.FFolder, 'runfolder'), True);
    TestFindReferences(MenuEditor);
    { View > Sticky Scroll: the editor gets one, then not }
    ExecuteCommand('view.stickyScroll');
    var StickyMade := MenuEditor.FindComponent('StickyScroll') is TStickyScroll;
    ExecuteCommand('view.stickyScroll');
    Check('view: sticky scroll', StickyMade and (MenuEditor.FindComponent('StickyScroll') = nil), BoolToStr(StickyMade, True));
    { View > Minimap and Word Wrap: on for the open editors, then off again }
    var ViewStart := Format('start: minimap %s/%s, wrap %s/%s, large %s', [BoolToStr(Shell.EditorsMinimap, True),
      BoolToStr(MenuEditor.MinimapVisible, True), BoolToStr(Shell.EditorsWordWrap, True),
      BoolToStr(MenuEditor.WordWrapActive, True), BoolToStr(Shell.EditorsMinimapLarge, True)]);
    ExecuteCommand('view.minimap');
    ExecuteCommand('view.wordWrap');
    var ViewOn := MenuEditor.MinimapVisible and MenuEditor.WordWrapActive;
    ExecuteCommand('view.minimap');
    ExecuteCommand('view.wordWrap');
    Check('view: minimap and word wrap', ViewOn and not MenuEditor.MinimapVisible and not MenuEditor.WordWrapActive,
      BoolToStr(ViewOn, True) + ' ' + ViewStart);
    { Format Source: white space only (strings and comments as they were) }
    { the formatter's options: a step of 4, no blank lines, no space after commas, reserved words in lower case }
    var FormatChoice := TFormatOptions.Default;
    FormatChoice.IndentSize := 4;
    FormatChoice.MaxBlankLines := 0;
    FormatChoice.SpaceAfterComma := False;
    FormatChoice.KeywordCase := kcLower;
    var FormattedWithOptions := FormatPascal('procedure P;' + #10 + 'BEGIN' + #10 + 'if A then' + #10 + 'Begin' + #10 + 'X(A, B);' +
      #10#10 + 'end;' + #10 + 'END;', FormatChoice).Replace(#13#10, '|');
    Check('formatter options', FormattedWithOptions = 'procedure P;|begin|    if A then|    begin|        X(A, B);|    end;|end;|',
      FormattedWithOptions);
    var FormattedSample := FormatPascal('begin' + #10 + #9 + 'A:=B ,C;' + #10#10#10 + '  X(''a,b'',C);  ' + #10 + 'end.');
    Check('format source', FormattedSample = 'begin' + #13#10 + '  A := B, C;' + #13#10 + #13#10 + '  X(''a,b'', C);' + #13#10 +
      'end.' + #13#10, FormattedSample.Replace(#13#10, '|'));
    { the text in ` ` and in ''' ''' (more quotes too) is the program's: as it was, the code around it formatted }
    { (~ for the quotes) }
    var Quoted := 'A:=`x,y  `+`it``s, a``b`;|B:=`one,two  |||  three:=4  `;|C:=|  ~~~|  a,b  |||  c:=~~d~~|  ~~~;|' +
      'D:=|  ~~~~~|  ~~~,x|  ~~~~~;|E:=F ,G;|';
    var QuotedWanted := 'A := `x,y  `+`it``s, a``b`;|B := `one,two  |||  three:=4  `;|C :=|  ~~~|  a,b  |||  c:=~~d~~|  ~~~;|' +
      'D :=|  ~~~~~|  ~~~,x|  ~~~~~;|E := F, G;|';
    var QuotedFormatted := '';
    var QuotedSafe := FormatPascalChecked(Quoted.Replace('~', '''').Replace('|', #10), TFormatOptions.Default, QuotedFormatted);
    Check('format source: strings of several lines', QuotedSafe and (QuotedFormatted = QuotedWanted.Replace('~', '''').Replace('|', #13#10)),
      QuotedFormatted.Replace(#13#10, '|'));
    { and the blocks' indentation: a body two in from its opening line (moved whole), the closing words under
      it; a case expression has no end; a record keeps its shape; a leading comma keeps its indentation }
    var Reindented := FormatPascal('procedure P;' + #10 + 'begin' + #10 + '      if A then' + #10 + '      begin' + #10 +
      '  B;' + #10 + '    C(1,' + #10 + '      2);' + #10 + '          end;' + #10 + '      try' + #10 + '  X := case Y of 1: 2; else 3;' + #10 +
      '  finally' + #10 + '  Z;' + #10 + '    end;' + #10 + 'end;' + #10 + 'uses A' + #10 + '  , B;');
    var ReindentWanted := 'procedure P;|begin|  if A then|  begin|    B;|      C(1,|        2);|  end;|' +
      '  try|    X := case Y of 1: 2; else 3;|  finally|    Z;|  end;|end;|uses A|  , B;|';
    Check('format source: indentation', Reindented = ReindentWanted.Replace('|', #13#10),
      Reindented.Replace(#13#10, '|'));
    TestErrorPlaces;
    TestCodeLens;
    { View > Zoom In / Reset Zoom on the editor in front }
    ExecuteCommand('view.zoomIn');
    var ZoomedTo := MenuEditor.ZoomPercentage;
    ExecuteCommand('view.zoomReset');
    Check('view zoom: the editor', (ZoomedTo > 100) and (MenuEditor.ZoomPercentage = 100),
      Format('%d, then %d', [ZoomedTo, MenuEditor.ZoomPercentage]));
    { the menus' icon column: a command on a tool bar has its icon in the menus too (Cut) }
    var CutIcon := '';
    for var MenuIndex := 0 to Shell.EditorPopup.Items.Count - 1 do
      if PlainCaption(Shell.EditorPopup.Items[MenuIndex].Caption) = PlainCaption(FindCommand('edit.cut').Caption) then
        CutIcon := Shell.EditorPopup.Items[MenuIndex].IconName;
    Check('menus: icons beside commands', (IconOfCommand('file.open') = 'file-open') and
      ((CutIcon <> '') = (IconOfCommand('edit.cut') <> '')), IconOfCommand('edit.cut') + ' / ' + CutIcon);
    Check('editor menu', EditorMenuHandled and (EditorMenuItems >= 15) and EditorMenuHasCut,
      Format('%d items, Cut %s %s', [EditorMenuItems, BoolToStr(EditorMenuHasCut, True), EditorMenuCaptions]));
    { the right button on the project tree (a message to the IDE's window): the project manager's menu }
    var TreeMenuFor := '';
    var TreeMenuFirst := '';
    { what went on when it fails now and then: the menu made (for whom), open when looked at, the row the click chose }
    var TreeMenuSeen := '';
    { a menu an earlier step left open (the changes panel's, now and then) is not this one: every menu closed (one
      closing goes on a few messages), the last panel menu's record cleared }
    var OpenBefore := 0;
    for var Round_ := 1 to 20 do
    begin
      CloseAllBarPopups;
      Pump;
      if not HasActivePopup then
        Break;
      Inc(OpenBefore);
      Sleep(20);
    end;
    FreeAndNil(Shell.PanelPopup);
    Shell.PanelPopupFor := '';
    Vcl.Base.Forms.Queue(procedure
      begin
        TreeMenuSeen := Format('made for "%s", open %s', [Shell.PanelPopupFor, BoolToStr(HasActivePopup, True)]);
        if HasActivePopup and Assigned(Shell.PanelPopup) then
        begin
          TreeMenuFor := Shell.PanelPopupFor;
          TreeMenuFirst := Shell.PanelPopup.Items[0].Caption;
        end;
        CloseAllBarPopups;
      end);
    { the first row: the project itself }
    var TreeAt := Shell.Tree.PixelsToScreen(Point(40, 10));
    var TreeClient := TreeAt;
    Winapi.Windows.ScreenToClient(Shell.Handle, TreeClient);
    var TreeParam := LPARAM(Word(TreeClient.X) or (Cardinal(Word(TreeClient.Y)) shl 16));
    SendMessage(Shell.Handle, WM_RBUTTONDOWN, MK_RBUTTON, TreeParam);
    SendMessage(Shell.Handle, WM_RBUTTONUP, 0, TreeParam);
    var TreeChosen := if Assigned(Shell.Tree.SelectedNode) then Shell.Tree.SelectedNode.Text else '(none)';
    var TreeShown := Shell.Tree.Visible;
    Pump;
    for var Round_ := 1 to 20 do
    begin
      CloseAllBarPopups;
      Pump;
      if not HasActivePopup then
        Break;
      Sleep(20);
    end;
    FreeAndNil(Shell.PanelPopup);
    Shell.PanelPopupFor := '';
    var InspectorMenuFor := '';
    Vcl.Base.Forms.Queue(procedure
      begin
        if HasActivePopup and Assigned(Shell.PanelPopup) then
          InspectorMenuFor := Shell.PanelPopupFor + '|' + Shell.PanelPopup.Items[0].Caption;
        CloseAllBarPopups;
      end);
    var InspectorAt := Shell.Inspector.PixelsToScreen(Point(40, 80));
    var InspectorClient := InspectorAt;
    Winapi.Windows.ScreenToClient(Shell.Handle, InspectorClient);
    var InspectorParam := LPARAM(Word(InspectorClient.X) or (Cardinal(Word(InspectorClient.Y)) shl 16));
    SendMessage(Shell.Handle, WM_RBUTTONDOWN, MK_RBUTTON, InspectorParam);
    SendMessage(Shell.Handle, WM_RBUTTONUP, 0, InspectorParam);
    Pump;
    Check('inspector menu on the right button', InspectorMenuFor = 'inspector|' + SRes(@SMenuViewCategories),
      Format('%s at %d,%d; inspector %s %dx%d, tree at %d,%d', [InspectorMenuFor, InspectorAt.X, InspectorAt.Y,
      BoolToStr(Shell.Inspector.Visible, True), Shell.Inspector.Width, Shell.Inspector.Height, TreeAt.X, TreeAt.Y]));
    TestInspectorCategories;
    var PaletteMenuFor := '';
    Vcl.Base.Forms.Queue(procedure
      begin
        if HasActivePopup and Assigned(Shell.PanelPopup) then
          PaletteMenuFor := Shell.PanelPopupFor + '|' + Shell.PanelPopup.Items[0].Caption;
        CloseAllBarPopups;
      end);
    var PaletteAt := Shell.Palette.PixelsToScreen(Point(60, 70));
    var PaletteClient := PaletteAt;
    Winapi.Windows.ScreenToClient(Shell.Handle, PaletteClient);
    var PaletteParam := LPARAM(Word(PaletteClient.X) or (Cardinal(Word(PaletteClient.Y)) shl 16));
    SendMessage(Shell.Handle, WM_RBUTTONDOWN, MK_RBUTTON, PaletteParam);
    SendMessage(Shell.Handle, WM_RBUTTONUP, 0, PaletteParam);
    Pump;
    { Favorites: a page of its own, first; Jump to Category }
    Shell.Palette.SetFavorite(Vcl.Buttons.TButton, True);
    var FavoritePages := Shell.Palette.PageNames;
    var FavoriteRows := string.Join(' ', Shell.Palette.VisibleNames);
    Shell.Palette.SetFavorite(Vcl.Buttons.TButton, False);
    Shell.Palette.JumpToPage('Additional');
    Check('palette: favorites and jump to category', (Length(FavoritePages) > 1) and
      (FavoritePages[0] = TIdeToolPalette.FavoritesPage) and FavoriteRows.StartsWith('[Favorites] TButton') and
      not Shell.Palette.IsFavorite(Vcl.Buttons.TButton), FavoriteRows);
    { Configure Palette: a box per component; a component hidden goes off the palette }
    var PaletteDialog := Shell.ConfigurePalette(False);
    var ConfigureRows := 0;
    for var Index := 0 to PaletteDialog.ComponentCount - 1 do
      if PaletteDialog.Components[Index] is TListBox then
        ConfigureRows := TListBox(PaletteDialog.Components[Index]).Items.Count;
    PaletteDialog.Free;
    Shell.Palette.SetHidden(Vcl.Buttons.TButton, True);
    var HiddenRows := string.Join(' ', Shell.Palette.VisibleNames);
    Shell.Palette.SetHidden(Vcl.Buttons.TButton, False);
    Check('palette: configure (hide a component)', (ConfigureRows = Length(Shell.Palette.AllClasses)) and
      not HiddenRows.Contains(' TButton ') and string.Join(' ', Shell.Palette.VisibleNames).Contains(' TButton '),
      Format('%d rows; %s', [ConfigureRows, HiddenRows]));
    Check('palette menu on the right button (on its release)', PaletteMenuFor = 'palette|' + SRes(@SMenuAddToForm),
      PaletteMenuFor);
    Check('project manager menu on the right button', (TreeMenuFor = 'project') and
      (TreeMenuFirst = SRes(@SMenuOpenInFolder)), TreeMenuFor + ' ' + TreeMenuFirst + Format(' (menus open before: %d; %s; row %s; ' +
      'tree shown %s)', [OpenBefore, TreeMenuSeen, TreeChosen, BoolToStr(TreeShown, True)]));
    { the tab menu's Pages >: one item per open file }
    Shell.TabMenuPopup(nil);
    { each item its own page (not all the last one) }
    var PageBeforeMenu := Shell.Tabs.ActivePage;
    Shell.TabPagesItem.Items[0].DoClick(nil);
    var FirstChosen := Shell.Tabs.ActivePage = Shell.Tabs.Pages[0];
    Shell.Tabs.ActivePage := PageBeforeMenu;
    Check('tab menu: pages', FirstChosen and (Shell.Tabs.PageCount > 0) and (Shell.TabPagesItem.Items.Count = Shell.Tabs.PageCount),
      Format('%d pages, %d items', [Shell.Tabs.PageCount, Shell.TabPagesItem.Items.Count]));
    TestDragPanel;
    { a hovered control taken out of its window, then freed: the window forgets it (it kept it, and the next mouse
      leave called into freed memory - TPageControl.CMMouseLeave, 2026-12-07) }
    var HoverProbe := Vcl.Base.StdCtrls.TImage.Create(nil);
    HoverProbe.Parent := Shell;
    HoverProbe.SetBounds(Shell.ClientWidth div 2 - 20, Shell.ClientHeight div 2 - 20, 40, 40);
    HoverProbe.BringToFront;
    SendMessage(Shell.Handle, WM_MOUSEMOVE, 0, MakeLParam(Shell.ClientWidth div 2, Shell.ClientHeight div 2));
    var ProbeHovered := Shell.HoverControl = HoverProbe;
    HoverProbe.Parent := nil;
    var ProbeForgotten := Shell.HoverControl <> HoverProbe;
    HoverProbe.Free;
    SendMessage(Shell.Handle, WM_MOUSELEAVE, 0, 0);
    Check('controls: a hovered control taken out is forgotten', ProbeHovered and ProbeForgotten,
      Format('hovered %s, forgotten %s', [BoolToStr(ProbeHovered, True), BoolToStr(ProbeForgotten, True)]));
    { a wheel over a memo that cannot scroll: the memo passes it to its parent's window, which is the one that gave
      it - this recursed until the stack overflowed (About's Version Info, 2026-12-10); it must just end }
    var WheelProbe := TMemo.Create(nil);
    WheelProbe.Parent := Shell;
    WheelProbe.SetBounds(Shell.ClientWidth div 2 - 60, Shell.ClientHeight div 2 - 30, 120, 60);
    WheelProbe.BringToFront;
    WheelProbe.Text := 'one line';
    SendMessage(Shell.Handle, WM_MOUSEMOVE, 0, MakeLParam(Shell.ClientWidth div 2, Shell.ClientHeight div 2));
    var WheelHovered := Shell.HoverControl = WheelProbe;
    var Center := Shell.ClientToScreen(Point(Shell.ClientWidth div 2, Shell.ClientHeight div 2));
    SendMessage(Shell.Handle, WM_MOUSEWHEEL, WPARAM(Cardinal(Word(SmallInt(-120))) shl 16), MakeLParam(Center.X, Center.Y));
    WheelProbe.Parent := nil;
    WheelProbe.Free;
    SendMessage(Shell.Handle, WM_MOUSELEAVE, 0, 0);
    Check('controls: a wheel nobody uses ends', WheelHovered, 'hovered ' + BoolToStr(WheelHovered, True));

    TestUiThreadCalls;
    TestDragTab;
    TestBreakpoints;
    { Additional Message Info: a compiler message number's explanation }
    var Explained5027 := Shell.MessageArea.MessageExplanation('5027');
    Check('message info: an explanation', Explained5027.Contains('assigned') and not Explained5027.Contains('\var'), Explained5027 + ' count=' + IntToStr(Shell.MessageArea.MessageExplanations.Count));
    { ... unfolded under the chosen row of the Messages list, the other rows folded }
    var ExplainedBefore := Shell.FDiagnostics;
    var Numbered: TDiagnostic;
    Numbered.FileName := 'menu-test.pas';
    Numbered.Line := 3;
    Numbered.Column := 1;
    Numbered.Severity := 'Hint';
    Numbered.Message := 'Local variable "X" is assigned but never used (5027)';
    var Plain := Numbered;
    Plain.Message := 'no number here';
    Shell.FDiagnostics := [Numbered, Plain];
    Shell.MessageArea.RefillErrors;
    Shell.MessageArea.ErrorSelected(nil, 0);
    var FirstUnfolded := Shell.MessageArea.Errors.Items[0].Description.Contains('assigned');
    Shell.MessageArea.ErrorSelected(nil, 1);
    var FirstFolded := (Shell.MessageArea.Errors.Items[0].Description = '') and (Shell.MessageArea.Errors.Items[1].Description = '');
    Shell.FDiagnostics := ExplainedBefore;
    Shell.MessageArea.RefillErrors;
    Check('message info: under the chosen message', FirstUnfolded and FirstFolded,
      Format('unfolded %s, folded %s', [BoolToStr(FirstUnfolded, True), BoolToStr(FirstFolded, True)]));
    TestRemoveUnit;
    TestFindSourceFile;
    { a Markdown preview's links: a page beside the document, a wiki name, a web address (none) }
    var LinkFile := Shell.MarkdownLinkFile('docs/guide.md#start', 'file', 'C:\work\README.md');
    var WikiFile := Shell.MarkdownLinkFile('Notes', 'wiki', 'C:\work\README.md');
    Check('markdown preview: links', SameText(LinkFile, 'C:\work\docs\guide.md') and SameText(WikiFile, 'C:\work\Notes.md') and
      (Shell.MarkdownLinkFile('https://example.com', 'external', 'C:\work\README.md') = ''), LinkFile + ' / ' + WikiFile);
    { Reopen with Encoding: UTF-8 bytes read as ANSI, then as UTF-8 again }
    var ReopenFile := TPath.Combine(ExtractFilePath(ParamStr(1)), 'reopen.txt');
    { (no BOM: a BOM decides the encoding by itself) }
    TFile.WriteAllBytes(ReopenFile, TEncoding.UTF8.GetBytes(#$D55C#$AE00));
    var ReopenEditor := TCodeEditor.Create(nil);
    try
      ReopenEditor.Visible := False;
      ReopenEditor.Parent := Shell;
      ReopenEditor.LoadFromFile(ReopenFile, TEncoding.GetEncoding(65001));
      var AsAnsi := Shell.ReopenWithEncoding(ReopenEditor, ReopenFile, 4) and (Trim(ReopenEditor.Text) <> #$D55C#$AE00);
      var AnsiText := Trim(ReopenEditor.Text) + ' cp=' + IntToStr(ReopenEditor.Lines.Encoding.CodePage);
      var AsUtf8 := Shell.ReopenWithEncoding(ReopenEditor, ReopenFile, 0) and (Trim(ReopenEditor.Text) = #$D55C#$AE00);
      Check('editor: reopen with encoding', AsAnsi and AsUtf8, AnsiText + ' / ' + Trim(ReopenEditor.Text));
    finally
      ReopenEditor.Free;
    end;
    { Create Bug Report: the About text and Windows' version }
    var Report := Shell.HelpArea.BugReportText;
    Check('bug report: about and windows', Report.Contains(IdeVersion) and Report.Contains('| ' + Shell.HelpArea.WindowsLines[0] + ' |') and
      Report.Contains('| dclvcl.fpl | ' + IdeVersion + ' | '), Copy(Report, 1, 200).Replace(sLineBreak, ' / '));
    { the same error twice is one row, the newest first; a bar in a message does not end its cell }
    var Entry := function(const ATime, AMessage: string): string
      begin
        Result := '---- ' + ATime + sLineBreak + AMessage + sLineBreak + 'Unit1.pas 12 (RUN)' + sLineBreak + sLineBreak +
          'C:\a\b.exe' + sLineBreak + ATime + sLineBreak;
      end;
    var ErrorsText := Shell.HelpArea.ErrorsReport(Entry('10:01', 'a|b') + Entry('10:02', 'other') + Entry('10:03', 'a|b'));
    Check('bug report: errors in a table', ErrorsText.Contains('| 1 | 10:03 | 2 | a\|b | Unit1.pas 12 (RUN) |') and
      ErrorsText.Contains('| 2 | 10:02 | 1 | other |') and (Shell.HelpArea.ErrorsReport('') = ''), ErrorsText);
    TestIssue;
    { About: the version, the program, the packages it loaded }
    var About := Shell.HelpArea.AboutText;
    Check('about: version and packages', About.Contains(IdeVersion) and About.Contains(ParamStr(0)) and
      About.Contains('dclvcl.fpl ' + IdeVersion + ' - ') and About.Contains('designide.fpl'), About.Replace(sLineBreak, ' | '));
    { About's right side: the packages by name, Windows' edition, version name and build, the memory }
    var AboutWindows := Shell.HelpArea.WindowsLines;
    { only the design-time packages and the IDE's own, each with its version and what it is }
    var AboutPackages := '';
    var AboutDescribed := True;
    for var Package in Shell.HelpArea.LoadedPackages do
    begin
      AboutPackages := AboutPackages + ',' + Package.Name;
      if Package.Name.StartsWith('dcl') and ((Package.Version <> IdeVersion) or (Package.Description = '')) then
        AboutDescribed := False;
    end;
    AboutPackages := AboutPackages + ',';
    Check('about: windows and packages', (Length(AboutWindows) = 2) and AboutWindows[0].StartsWith('Windows 1') and
      (Pos('.', AboutWindows[0]) > 0) and AboutWindows[1].Contains('KB') and AboutPackages.Contains(',dclvcl.fpl,') and
      not AboutPackages.Contains(',vcl.fpl,') and not AboutPackages.Contains(',rtl.fpl,') and AboutDescribed and
      not AboutPackages.Contains(PathDelim), string.Join(' | ', AboutWindows) + ' / ' + AboutPackages);
    { the open source licenses and their texts beside the IDE (licenses) }
    var AboutData := ExtractFilePath(ParamStr(0)) + 'data\';
    Check('about: documents', FileExists(AboutData + '..\licenses\open-source-licenses.md') and
      FileExists(AboutData + '..\licenses\open-source-licenses.en.md') and FileExists(AboutData + '..\licenses\openssl.txt'), AboutData);
    TestWatches;
    Check('panel menus: own items, then docking', (Length(PanelMenuSeen) = 4) and
      (PanelMenuSeen[2] = 'terminal|' + SRes(@SMenuCopyItem) + '|' + SRes(@SDockAutoHide)) and
      (PanelMenuSeen[3] = 'changes|' + SRes(@SMenuShowDiff) + '|' + SRes(@SDockAutoHide)) and
      (PanelMenuSeen[0] = 'palette|' + SRes(@SMenuAddToForm) + '|' + SRes(@SDockAutoHide)) and
      (PanelMenuSeen[1] = 'errors|' + SRes(@SQuickFix) + '|' + SRes(@SDockAutoHide)), string.Join('; ', PanelMenuSeen));
    TestInspectorSelection;
    TestEvents;
    NewDesign := NewFormDesign;
    TestProjectOptions;
    { the options: written and read back, put on the designs }
    var Saved := TIdeOptions.Defaults;
    Saved.GridSize := 8;
    Saved.SnapLines := False;
    var ReadBack := TIdeOptions.FromJson(Saved.ToJson);
    var OldOptions := Shell.Options;
    Shell.Options := ReadBack;
    Shell.Settings.ApplyOptions;
    Check('options', (ReadBack.GridSize = 8) and not ReadBack.SnapLines and ReadBack.ShowGrid and
      (NewDesign.Designer.Grid = 8) and not NewDesign.Designer.SnapLines, Saved.ToJson);
    { the editor's view toggles kept in the options: word wrap and code lens turned on by their commands are in them,
      come back from their JSON and are put on again by ApplyOptions; turned off again after }
    var WrapWas := Shell.EditorsWordWrap;
    var LensWas := Shell.CodeInsight.EditorsCodeLens;
    if not WrapWas then
      ExecuteCommand('view.wordWrap');
    if not LensWas then
      ExecuteCommand('view.codeLens');
    var ViewKept := TIdeOptions.FromJson(Shell.Options.ToJson);
    Shell.EditorsWordWrap := False;
    Shell.CodeInsight.EditorsCodeLens := False;
    Shell.Options := ViewKept;
    Shell.Settings.ApplyOptions;
    var ViewBack := Shell.EditorsWordWrap and Shell.CodeInsight.EditorsCodeLens;
    { what Tools > Options holds is not in the menus again (its commands stay, for a key and the open API): none of
      these is an item of the main menu, at any level }
    var InMenu := '';
    var Pending: TArray<TMenuItem> := [];
    for var TopIndex := 0 to Shell.Menu.Items.Count - 1 do
      Pending := Pending + [Shell.Menu.Items[TopIndex]];
    while Length(Pending) > 0 do
    begin
      var Item := Pending[High(Pending)];
      SetLength(Pending, Length(Pending) - 1);
      for var SettingId in ['view.wordWrap', 'view.minimap', 'view.minimapLarge', 'view.stickyScroll', 'view.codeLens',
        'view.parameterNames', 'tools.editorOptions', 'tools.debuggerOptions', 'tools.formatterOptions',
        'tools.language.korean', 'tools.language.english', 'tools.keymap.default', 'tools.keymap.visualStudio',
        'run.parameters'] do
        if Item.Name = SettingId then
          InMenu := InMenu + Item.Name + ',';
      for var ChildIndex := 0 to Item.Items.Count - 1 do
        Pending := Pending + [Item.Items[ChildIndex]];
    end;
    ViewBack := ViewBack and FindCommand('view.codeLens').Checked;
    if not WrapWas then
      ExecuteCommand('view.wordWrap');
    if not LensWas then
      ExecuteCommand('view.codeLens');
    Check('editor view toggles kept', ViewKept.EditorWordWrap and ViewKept.EditorCodeLens and ViewBack and
      (Shell.EditorsWordWrap = WrapWas) and (Shell.Options.EditorWordWrap = WrapWas), ViewKept.ToJson);
    Check('options not again in the menus', InMenu = '', InMenu);
    { the start: LoadOptions puts the options on by itself (a test run reads no file: the defaults, both off) }
    Shell.Settings.PaletteToOptions;
    var StartOptions := Shell.Options;
    Shell.EditorsMinimap := True;
    Shell.EditorsWordWrap := True;
    Shell.Settings.LoadOptions;
    var StartApplied := not Shell.EditorsMinimap and not Shell.EditorsWordWrap;
    Shell.Options := StartOptions;
    Shell.Settings.PaletteFromOptions;
    Shell.Settings.ApplyOptions;
    Check('options put on at the start', StartApplied, '');
    { the design style sheet (Tools > Options): the designed form's controls drawn with it, in the platform's CSS
      (variables resolved), the IDE's own look not }
    var DesignSheetFile := ExtractFilePath(MainFile) + 'design-test.css';
    TFile.WriteAllText(DesignSheetFile, ':root { --brand: #123456; --sc-border-focus: #ABCDEF; }'#10'.brand { background-color: var(--brand); }'#10,
      TEncoding.UTF8);
    var DesignOptions := Shell.Options;
    DesignOptions.DesignStyleSheet := DesignSheetFile;
    Shell.Options := DesignOptions;
    Shell.Settings.ApplyOptions;
    { 주의: 인터페이스 변수는 여기서 바로 놓는다 — 프로시저 끝까지 두면 디자인 표면(폼)이 닫힌 뒤에
      해제된 폼의 _Release 를 부른다(종료 코드 217) }
    var DesignScope := OwningStyleForm(NewDesign.Surface);
    var HasDesignScope := Assigned(DesignScope);
    DesignScope := nil;
    var InDesign := TStyleManager.Instance.Resolve('TPanel', 'brand', TControlStyleState.ssNormal,
      NewDesign.Surface.ScopeStyleSheet, NewDesign.Surface.ScopeStyleGen).Bg;
    var InIde := TStyleManager.Instance.Resolve('TPanel', 'brand', TControlStyleState.ssNormal).Bg;
    Check('design style sheet', HasDesignScope and (InDesign = TColor($563412)) and (InIde <> InDesign),
      NewDesign.Surface.StyleText);
    { and its tokens: the surface's controls get the sheet's focus color while they are drawn, the IDE's own never }
    var DesignTheme := NewDesign.Surface.ThemeScope;
    var AccentInScope := Assigned(DesignTheme) and DesignTheme.Colors.ContainsKey('border.focus');
    var IdeAccent := Theme('border.focus');
    PushThemeScope(DesignTheme);
    var AccentWhilePainted := Theme('border.focus');
    PopThemeScope;
    Check('design theme scope', AccentInScope and (Integer(AccentWhilePainted) = $EFCDAB) and
      (Theme('border.focus') = IdeAccent) and (IdeAccent <> AccentWhilePainted),
      IntToHex(Integer(AccentWhilePainted), 6) + ' ' + IntToHex(Integer(IdeAccent), 6));
    Shell.Options := OldOptions;
    Shell.Settings.ApplyOptions;
    TFile.Delete(DesignSheetFile);
    { the utility classes (Tailwind's names) every program has, in the inspector's StyleClass list too }
    var Utility := TStyleManager.Instance.Resolve('TPanel', 'bg-blue-600 rounded-lg text-white', TControlStyleState.ssNormal);
    Check('utility classes', (Utility.Bg = TColor($EB6325)) and (Utility.Radius = 8) and (Utility.Fg = TColor($FFFFFF)) and
      (Pos('.text-2xl {', UtilityStyleSheetCss) > 0), IntToHex(Utility.Bg, 6) + ' ' + IntToStr(Utility.Radius));
    TestFindInFiles;
    TestBookmarks;
    TestReplaceInFiles;
    TestTerms;
    TestComponentEditors;
    NewDesign := NewFormDesign;
    TestMoveDockPanel;
    { the Welcome Page: no Code / Design tabs; a project: the bottom dock }
    var PageBefore := Shell.Tabs.ActivePage;
    Shell.StartPage.ShowWelcome;
    Shell.EditorTabChanged(Shell.Tabs, 0);
    var BarOnWelcome := Shell.ContextTools.Visible;
    Shell.Tabs.ActivePage := PageBefore;
    Shell.EditorTabChanged(Shell.Tabs, 0);
    Check('welcome page chrome', not BarOnWelcome and Shell.ContextTools.Visible and Shell.BottomDock.Visible and Assigned(Shell.FormDesigner.ActiveDesign),
      BoolToStr(BarOnWelcome, True));
    { the status bar: the unit's encoding and zoom }
    Check('status: encoding, zoom', EncodingName(TEncoding.UTF8).StartsWith('UTF-8') and (EncodingName(TEncoding.Unicode) = 'UTF-16 LE') and
      Assigned(Shell.EditorForFile(MainFile)) and (Shell.EditorForFile(MainFile).ZoomPercentage = 100), EncodingName(TEncoding.UTF8));
    TestCompletion;
    var CompletionEditor := Shell.EditorForFile(ExtractFilePath(MainFile) + 'Shapes.pas');
    if Assigned(CompletionEditor) then
    begin
      var SavedShapes := CompletionEditor.Text;
      TestCommentTips(CompletionEditor);
      TestRefactorings(CompletionEditor);
      TestProjectMenu;
      TestComponentMenu;
      TestToolsMenu;
      TestWindowMenu;
      TestEditMenus;
      TestThemeEditor;
      TestLanguageEditor;
      TestStatusLine;
      for var Part in ['stringsDialog', 'flowchart', 'modelTab'] do
        RunPart(Part, CompletionEditor);
      CompletionEditor.Text := SavedShapes;
    end;
    TestNavigationBar;
    TestClassCompletion;
    TestInterfaces;
    TestSymbolHistory;
    TestRenameAndExtract;
    TestHierarchyAndMarks;
    TestSmallRefactorings;
    TestMemberRefactorings;
    TestInspections;
    TestQuickSyntax;
    TestCodeTemplates;
    TestIdeInsight;
    TestFormText;
    NewDesign := NewFormDesign;
    { a file dropped from Explorer opens in the editor: WM_DROPFILES as the shell sends it (an HDROP the window
      frees), through the form's OnDropFiles }
    var PageBeforeDrop := Shell.Tabs.ActivePage;
    var DroppedFile := TPath.Combine(TPath.GetTempPath, 'lumi-dropped-check.txt');
    TFile.WriteAllText(DroppedFile, 'dropped', TEncoding.UTF8);
    var DropList := DroppedFile + #0#0;
    var DropMemory := GlobalAlloc(GHND, 20 + Length(DropList) * SizeOf(WideChar));
    var DropHeader := PCardinal(GlobalLock(DropMemory));
    DropHeader^ := 20;  { DROPFILES.pFiles: the names after the 20-byte header }
    PLongBool(PByte(DropHeader) + 16)^ := True;  { fWide }
    Move(PWideChar(DropList)^, (PByte(DropHeader) + 20)^, Length(DropList) * SizeOf(WideChar));
    GlobalUnlock(DropMemory);
    SendMessage(Shell.Handle, WM_DROPFILES, WPARAM(DropMemory), 0);
    var DroppedOpen := False;
    for var PageIndex := 0 to Shell.Tabs.PageCount - 1 do
      if SameText(Shell.Tabs.Pages[PageIndex].Hint, DroppedFile) then
        DroppedOpen := Shell.Tabs.ActivePage = Shell.Tabs.Pages[PageIndex];
    Check('dropped from Explorer: the file opens', DroppedOpen and Assigned(Shell.ActiveEditor) and
      (Trim(Shell.ActiveEditor.Text) = 'dropped'), if Assigned(Shell.Tabs.ActivePage) then Shell.Tabs.ActivePage.Hint else 'no tab');
    if DroppedOpen then
      ExecuteCommand('file.close');
    DeleteFile(DroppedFile);
    { the steps below go on with the page they had }
    Shell.Tabs.ActivePage := PageBeforeDrop;
    { the project tree as Delphi's: the form under its unit, not beside it }
    Shell.FillProjectTree;
    var FormUnder := '';
    var FormBeside := False;
    var LookNodes: TProc<TTreeNode>;
    LookNodes := procedure(AParent: TTreeNode)
      begin
        for var Index := 0 to AParent.Children.Count - 1 do
        begin
          var Node := TTreeNode(AParent.Children.Items[Index]);
          if Node.Text = 'Unit1.form' then
            FormBeside := True;
          for var Inner := 0 to Node.Children.Count - 1 do
            if TTreeNode(Node.Children.Items[Inner]).Text = 'Unit1.form' then
              FormUnder := Node.Text;
          if not SameText(ExtractFileExt(Node.Text), '.pas') then
            LookNodes(Node);
        end;
      end;
    for var Index := 0 to Shell.Tree.RootNodes.Count - 1 do
      LookNodes(TTreeNode(Shell.Tree.RootNodes.Items[Index]));
    Check('project tree: the form under its unit', (FormUnder = 'Unit1.pas') and not FormBeside,
      FormUnder + ' beside=' + BoolToStr(FormBeside, True));
    ExecuteCommand('file.close');
    var BuiltWithForm := ExecuteCommand('ide.build');
    Check('new form in the program: it builds', (Pos('"ok":true', BuiltWithForm) > 0) and
      (Pos('Unit1', TFile.ReadAllText(MainFile, TEncoding.UTF8)) > 0),
      { a failed build: its first error, and the form's unit as built }
      Copy(BuiltWithForm, Max(1, Pos('"severity":"error"', BuiltWithForm) - 150), 500) + ' // ' +
      (if FileExists(ExtractFilePath(MainFile) + 'Unit1.pas') then
        TFile.ReadAllText(ExtractFilePath(MainFile) + 'Unit1.pas', TEncoding.UTF8).Replace(#13, '').Replace(#10, ' / ')
      else ''));
    var TabsBefore := Shell.Tabs.PageCount;
    ExecuteCommand('file.new.unit');
    Check('new unit and close', (Length(Shell.FormDesigner.Designs) = DesignsBefore) and (Shell.Tabs.PageCount = TabsBefore + 1) and
      FileExists(ExtractFilePath(MainFile) + 'Unit5.pas'), Format('designs=%d tabs=%d', [Length(Shell.FormDesigner.Designs), Shell.Tabs.PageCount]));
    ExecuteCommand('file.close');
    for var Made in ['Unit1.pas', 'Unit1.form', 'Unit5.pas'] do
      SysUtils.DeleteFile(ExtractFilePath(MainFile) + Made);
    TestExplorer;
    TestUnitTests;
    TestUserFlow;
    TestFileMenu;
    TestRepository;
    TestServiceProject;
    { the inspector shows the design's edit while the screenshot paints (its events once faulted it) }
    if Length(Shell.FormDesigner.Designs) > 0 then
      Shell.Inspector.Component := Shell.FormDesigner.Designs[0].Surface.FindComponent('NameEdit');
    Shell.SaveScreenshot(ParamStr(1));
    { last: it opens a project of its own }
    TestProjectFolders;
  finally
    { git's folder is hidden and its objects read-only (TDirectory.Delete leaves them): everything, by hand }
    RemoveTree(Project);
    Check('test project removed', not DirectoryExists(Project), Project);
    { Error Insight's copy of the project too: the run ends here, before the IDE's own cleanup }
    if DirectoryExists(Shell.Diagnostics.InsightShadow) then
      RemoveTree(Shell.Diagnostics.InsightShadow);
    Check('insight copy removed', not DirectoryExists(Shell.Diagnostics.InsightShadow), Shell.Diagnostics.InsightShadow);
    { the named checks alone: the run ends in here (Exit) }
    if Only <> '' then
    begin
      ReportEnd('only ' + Only);
      if Failures > 0 then
        Halt(1);
    end;
  end;
  ReportEnd('full');
  if Failures > 0 then
    Halt(1);
  Exit;
end;

end.
