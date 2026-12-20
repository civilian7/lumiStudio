unit IdeMessages;

{ the Messages window: the build's and the checks' diagnostics (the chosen one with the compiler's explanation), event comments - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.ListBox,
  Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe,
  { SC's own screen text in the current language: the packages' resourcestring
    registrations (a package build links them; a static program names them) }
  System.Consts.Core, IdeTypes;
{$ENDREGION}

type
  TIdeMessages = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    Errors: TListBox;
    { its rows' diagnostics }
    ErrorRows: TArray<TDiagnostic>;
    { the compiler's explanation of each message number (the toolchain's msg\errore.msg), read once: Delphi's
      Additional Message Info, here under the chosen row of the Messages list (user 2026-12-10: one window) }
    MessageExplanations: TStringList;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure ErrorDblClick(ASender: TObject; AIndex: Integer);
    { a row chosen: its explanation unfolds under it }
    procedure ErrorSelected(ASender: TObject; AIndex: Integer);
    { the Error List: the build's diagnostics, then the quick ones }
    procedure RefillErrors;
    { Delphi's Messages > Clear All Messages: the build's messages, the search results, the message information,
      the output }
    procedure ClearAllMessages;
    { the Event Log's Add Comment (d7studio's): the user's line among the events }
    procedure AddEventComment(const AText: string);
    { a compiler message number's explanation ('' none) }
    function MessageExplanation(const ANumber: string): string;
    { a diagnostic's explanation by the number in its message ('' none) }
    function DiagnosticExplanation(const ADiagnostic: TDiagnostic): string;
    { the error list's title with its counts (errors, warnings) when there are any }
    function ErrorsTitle: string;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.RegularExpressions, System.Lang, IdeShell, IdeStrings, IdeToolPaths;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeMessagesShell = class helper for TIdeMessages
    function Shell: TIdeShell; inline;
  end;

function TIdeMessagesShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeMessages.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function TIdeMessages.ErrorsTitle: string;
begin
  Result := SRes(@SPanelErrors);
  var ErrorCount := 0;
  var WarningCount := 0;
  for var Diagnostic in Shell.FDiagnostics do
    if SameText(Diagnostic.Severity, 'error') then
      Inc(ErrorCount)
    else
      Inc(WarningCount);
  if ErrorCount + WarningCount > 0 then
    Result := Result + Format(SRes(@SPanelErrorCounts), [ErrorCount, WarningCount]);
end;

procedure TIdeMessages.ClearAllMessages;
begin
  { the build's diagnostics behind the list too (a refill would bring them back) }
  Shell.FDiagnostics := [];
  ErrorRows := nil;
  Errors.Items.Clear;
  Shell.SearchResults.Items.Clear;
  Shell.Output.ClearItems;
end;

procedure TIdeMessages.AddEventComment(const AText: string);
begin
  if Trim(AText) = '' then
    Exit;
  Shell.Debugging.EventLog.Items.Add(FormatDateTime('hh:nn:ss.zzz', Now) + '  // ' + Trim(AText));
  Shell.Debugging.EventLog.SelectedIndex := Shell.Debugging.EventLog.Items.Count - 1;
end;

function TIdeMessages.MessageExplanation(const ANumber: string): string;
begin
  if MessageExplanations = nil then
  begin
    { the toolchain's English messages: "name=05027_N_text" then its explanation's "% " lines; the TeX-like marks
      (a backslash, a word, the text in braces) as their text }
    MessageExplanations := TStringList.Create;
    var Toolchain := ToolchainFolder;
    var MessageFile := TPath.Combine(Toolchain, 'msg\errore.msg');
    if FileExists(MessageFile) then
    begin
      { an explanation kept when the next message (or anything else) starts }
      var Number := '';
      var Explained: TArray<string> := nil;
      var Lines := TFile.ReadAllLines(MessageFile, TEncoding.UTF8);
      var Marks := TRegEx.Create('\\\w+\{([^}]*)\}');
      for var Index := 0 to Length(Lines) do
      begin
        var Line := if Index < Length(Lines) then Lines[Index] else '';
        if Line.StartsWith('%') and (Number <> '') then
        begin
          var Said := Marks.Replace(Trim(Copy(Line, 2, MaxInt)), '$1');
          if (Said <> '') and not Said.StartsWith('\') then
            Explained := Explained + [Said];
          Continue;
        end;
        if (Number <> '') and (Length(Explained) > 0) then
          MessageExplanations.Values[Number] := string.Join(#10, Explained);
        Number := '';
        Explained := nil;
        if (Pos('=', Line) > 0) and not Line.StartsWith('#') then
        begin
          var Digits := Copy(Line, Pos('=', Line) + 1, 5);
          if (Length(Digits) = 5) and (StrToIntDef(Digits, -1) >= 0) then
            Number := IntToStr(StrToInt(Digits));
        end;
      end;
    end;
  end;
  Result := MessageExplanations.Values[IntToStr(StrToIntDef(ANumber, -1))].Replace(#10, sLineBreak);
end;

function TIdeMessages.DiagnosticExplanation(const ADiagnostic: TDiagnostic): string;
begin
  Result := '';
  var Found := TRegEx.Create('\((\d{4,5})\)').Match(ADiagnostic.Message);
  if Found.Success then
    Result := MessageExplanation(Found.Groups[1].Value);
end;

procedure TIdeMessages.ErrorSelected(ASender: TObject; AIndex: Integer);
begin
  { the chosen row's explanation under it, the others' folded }
  for var Index := 0 to Errors.Items.Count - 1 do
  begin
    var Explained := '';
    if (Index = AIndex) and (Index < Length(ErrorRows)) then
      Explained := DiagnosticExplanation(ErrorRows[Index]);

    Errors.Items[Index].Description := Explained;
  end;
end;

procedure TIdeMessages.RefillErrors;
begin
  { the build's, then the open files' quick ones (Error Insight, inspections) on lines the build has not marked }
  ErrorRows := Shell.FDiagnostics;
  for var Quick in Shell.Diagnostics.QuickDiagnostics do
  begin
    var Marked := False;
    for var Diagnostic in Shell.FDiagnostics do
      if (Diagnostic.Line = Quick.Line) and SameText(ExpandFileName(Diagnostic.FileName), ExpandFileName(Quick.FileName)) then
        Marked := True;
    if not Marked then
      ErrorRows := ErrorRows + [Quick];
  end;
  Errors.Items.BeginUpdate;
  try
    Errors.Items.Clear;
    for var Diagnostic in ErrorRows do
      Errors.Items.Add(Format('%s(%d,%d) %s: %s', [ExtractFileName(Diagnostic.FileName), Diagnostic.Line, Diagnostic.Column,
        Diagnostic.Severity, Diagnostic.Message]));
  finally
    Errors.Items.EndUpdate;
  end;
end;

procedure TIdeMessages.ErrorDblClick(ASender: TObject; AIndex: Integer);
begin
  Shell.GoToDiagnostic(AIndex);
end;

end.
