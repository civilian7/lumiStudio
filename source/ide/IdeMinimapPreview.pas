unit IdeMinimapPreview;

{ Delphi's minimap preview: the mouse over an editor's minimap shows the code there in a small window beside it
  (the editor's colours and highlighting, the line under the mouse in its middle, read only, never focused); off
  the minimap it goes. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.TextEditor.CodeEditor;
{$ENDREGION}

type
  { a window that shows without taking the focus: no caption, above the IDE, not in the task bar }
  TMinimapPreviewWindow = class(Vcl.WinForms.TWinForm)
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
  end;

  TIdeMinimapPreview = class
  public
    const
      { the lines shown: the one under the mouse and as many before and after it }
      LinesAround = 7;
      WindowWidth = 520;
    var
      { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
      ShellForm: Vcl.WinForms.TWinForm;
      Window: TMinimapPreviewWindow;
      View: TCodeEditor;
      { the editor whose minimap it shows, and the text line in the middle (0-based; -1 none shown) }
      Host: TCodeEditor;
      ShownLine: Integer;
      { the last move an editor reported (its point, the minimap's line there): for minimap.preview.state }
      LastMove: TPoint;
      LastMoveLine: Integer;
      { what hid it last (move, check, host): for minimap.preview.state }
      HiddenBy: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { an editor's OnMouseMove: shown on its minimap, hidden off it }
    procedure EditorMouseMove(ASender: TObject; AShift: TShiftState; X, Y: Integer);
    { the editor's line ALine (0-based) shown beside the minimap, the window's middle at the screen's AY }
    procedure ShowAt(AEditor: TCodeEditor; ALine, AY: Integer);
    procedure Hide;
    { the shell's tick: hidden when the mouse has left the minimap (it may have left the editor too) }
    procedure Check;
    function Showing: Boolean;
    { minimap.preview.state: the active editor's minimap on the screen, the preview shown and its line }
    procedure RegisterCommands;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, Vcl.Base.Forms, Vcl.Commands, System.Json, Vcl.TextEditor.Types, IdeShell;
{$ENDREGION}

procedure TMinimapPreviewWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.Style := WS_POPUP or WS_BORDER;
  AParams.ExStyle := WS_EX_TOOLWINDOW or WS_EX_TOPMOST or WS_EX_NOACTIVATE;
end;

constructor TIdeMinimapPreview.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  ShownLine := -1;
end;

destructor TIdeMinimapPreview.Destroy;
begin
  Window.Free;
  inherited;
end;

function TIdeMinimapPreview.Showing: Boolean;
begin
  Result := Assigned(Window) and Window.Visible;
end;

procedure TIdeMinimapPreview.EditorMouseMove(ASender: TObject; AShift: TShiftState; X, Y: Integer);
begin
  if not (ASender is TCodeEditor) then
    Exit;

  var Editor := TCodeEditor(ASender);
  var Line := Editor.MinimapTextLineAt(X, Y);
  LastMove := Point(X, Y);
  LastMoveLine := Line;
  if (Line < 0) or (AShift * [ssLeft, ssRight, ssMiddle] <> []) then
  begin
    if Host = Editor then
    begin
      HiddenBy := 'move';
      Hide;
    end;
    Exit;
  end;

  ShowAt(Editor, Line, Editor.ClientToScreen(Point(X, Y)).Y);
end;

procedure TIdeMinimapPreview.ShowAt(AEditor: TCodeEditor; ALine, AY: Integer);
begin
  if (AEditor = Host) and (ALine = ShownLine) and Showing then
    Exit;

  if Window = nil then
  begin
    Window := TMinimapPreviewWindow.CreateNew(ShellForm);
    View := TCodeEditor.Create(Window);
    View.Parent := Window;
    View.Align := alClient;
  end;

  { the editor's look (font, colours, highlighter) and the lines around ALine; a new editor: its settings again }
  if AEditor <> Host then
  begin
    View.AssignEditorSettings(AEditor);
    View.MinimapVisible := False;
    View.ReadOnly := True;
  end;
  Host := AEditor;
  ShownLine := ALine;

  var First := Max(0, ALine - LinesAround);
  var Last := Min(AEditor.Lines.Count - 1, ALine + LinesAround);
  var Shown := TStringList.Create;
  try
    for var Index := First to Last do
      Shown.Add(AEditor.Lines[Index]);
    View.Text := Shown.Text.TrimRight([#13, #10]);
  finally
    Shown.Free;
  end;

  { the line under the mouse marked with the caret }
  var Position: TTextEditorTextPosition;
  Position.Char := 1;
  Position.Line := ALine - First;
  View.TextPosition := Position;

  { left of the minimap, its middle at the mouse, kept on the editor's screen }
  var Height := (LinesAround * 2 + 1) * Max(AEditor.LineHeight, 8) + 8;
  var MinimapLeft := AEditor.ClientToScreen(Point(AEditor.ClientWidth - AEditor.Minimap.Width, 0)).X;
  var Area := Screen.MonitorFromWindow(AEditor.Handle).WorkareaRect;
  var Left := Max(Area.Left, MinimapLeft - WindowWidth - 6);
  var Top := EnsureRange(AY - Height div 2, Area.Top, Max(Area.Top, Area.Bottom - Height));
  Window.SetBounds(Left, Top, WindowWidth, Height);
  { shown without taking the focus from the editor (WS_EX_NOACTIVATE, and SW_SHOWNOACTIVATE first) }
  ShowWindow(Window.Handle, SW_SHOWNOACTIVATE);
  Window.Visible := True;
end;

procedure TIdeMinimapPreview.Hide;
begin
  ShownLine := -1;
  if Showing then
  begin
    ShowWindow(Window.Handle, SW_HIDE);
    Window.Visible := False;
  end;
end;

procedure TIdeMinimapPreview.Check;
begin
  if not Showing or (Host = nil) then
    Exit;

  if not Host.Showing then
  begin
    HiddenBy := 'host';
    Hide;
    Exit;
  end;

  var Cursor: TPoint;
  GetCursorPos(Cursor);
  var At := Host.ScreenToClient(Cursor);
  if Host.MinimapTextLineAt(At.X, At.Y) < 0 then
  begin
    HiddenBy := Format('check %d,%d', [At.X, At.Y]);
    Hide;
  end;
end;

procedure TIdeMinimapPreview.RegisterCommands;
begin
  RegisterCommand('minimap.preview.state', function: string begin Result := 'The minimap preview''s state'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := TIdeShell(ShellForm).ActiveEditor;
      var Area := Rect(0, 0, 0, 0);
      if Assigned(Editor) and Editor.MinimapVisible then
      begin
        var TopLeft := Editor.ClientToScreen(Point(Editor.ClientWidth - Editor.Minimap.Width, 0));
        Area := Rect(TopLeft.X, TopLeft.Y, TopLeft.X + Editor.Minimap.Width, TopLeft.Y + Editor.ClientHeight);
      end;
      ACall.ResultDoc := JsonObjectOf(['showing', Showing, 'line', ShownLine, 'left', Area.Left, 'top', Area.Top,
        'right', Area.Right, 'bottom', Area.Bottom, 'lastMoveX', LastMove.X, 'lastMoveY', LastMove.Y,
        'lastMoveLine', LastMoveLine, 'hiddenBy', HiddenBy, 'window', if Showing then NativeInt(Window.Handle) else 0]);
    end, 'view', '', '', '', ShellForm);
end;

end.
