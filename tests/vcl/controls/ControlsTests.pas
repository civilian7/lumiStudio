/// <summary>Regressions of the standard controls, one test per defect an application met (2026-12-22).</summary>
unit ControlsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Math,
  System.IOUtils,
  System.Lang,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Style,
  Vcl.Base.Forms,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.FormFile,
  Vcl.Canvas,
  Vcl.Printers,
  Vcl.ActionList,
  Vcl.Panel,
  Vcl.Divider,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.TreeView,
  Vcl.Buttons,
  Vcl.Timers,
  Vcl.Bar,
  Vcl.ScrollBox,
  Vcl.ScrollController,
  Vcl.CheckControls,
  Vcl.RadioGroup,
  Vcl.StatusBar,
  Vcl.PrintPreview,
  Vcl.GridFilterBuilderDlg,
  Vcl.PivotValueDlg,
  Vcl.Shell.ShellCtrls;
{$ENDREGION}

type
  { an interposer: TEdit extended under its own name, as form units do }
  TEdit = class(Vcl.Edit.TEdit)
  public
    function Extended: Boolean;
  end;

  TInterposedForm = class(TForm)
  published
    Input: TEdit;
  end;

  TControlsTests = class(TTestCase)
  private
    FRuns: Integer;
    FDialog: TForm;
    FKey: Word;
    FTicks: Integer;
    procedure ActionRuns(Sender: TObject);
    procedure PressKey(Sender: TObject);
    { a dialog with a list focused, an OK and a Cancel button: what the key closes it with (mrAbort: it did not) }
    function ClosedBy(AFocused: TControlClass; AKey: Word): Integer;
  published
    procedure DataText_KeepsAmpersand;
    procedure Label_AutoSizeFollowsStyle;
    procedure Panel_ColorIsPainted;
    procedure EditingKeys_AreTheEdits;
    procedure Shortcut_WaitsForTheFocusedEdit;
    procedure Form_MakesTheExtendedClass;
    { each raised on creation: a Delphi .dfm read as a form file (2026-12-22) }
    procedure PrintPreview_HasItsForm;
    procedure FilterBuilder_HasItsForm;
    procedure PivotValueDialog_HasItsForm;
    { a landscape document came out upright (2026-12-22) }
    procedure Print_TurnsThePageAsTheDocumentWants;
    procedure Dialog_HasOneTitleBar;
    procedure Dialog_KeysReachItsButtons;
    procedure Tab_LeavesListsAndMemos;
    procedure ToolBar_LeavesAFormsControlToIt;
    procedure ScrollBox_AtRestPaintsNoMore;
    procedure StatusBar_HiddenProgressPaintsNoMore;
    procedure GroupBox_IsItsParentsColor;
    { a white band on a dialog (2026-12-22) }
    procedure Divider_IsItsParentsColor;
    procedure ControlsText_NeedsNoFiles;
    procedure Downloads_IsTheDownloadsFolder;
    procedure ShellList_ZipIsAFile;
  end;

implementation

type
  TListViewAccess = class(TListView);
  TListBoxAccess = class(TListBox);
  TTreeViewAccess = class(TTreeView);
  TMemoAccess = class(TMemo);
  TPanelAccess = class(TPanel);
  TGroupBoxAccess = class(TGroupBox);

function TEdit.Extended: Boolean;
begin
  Result := True;
end;

procedure TControlsTests.ActionRuns(Sender: TObject);
begin
  Inc(FRuns);
end;

procedure TControlsTests.PressKey(Sender: TObject);
begin
  Inc(FTicks);
  if FTicks = 1 then
    PostMessage(FDialog.Handle, WM_KEYDOWN, FKey, 1)
  else if FTicks > 5 then
    FDialog.ModalResult := mrAbort;
end;

function TControlsTests.ClosedBy(AFocused: TControlClass; AKey: Word): Integer;
begin
  FDialog := TForm.CreateNew(nil);
  try
    FDialog.SetBounds(0, 0, 300, 240);
    var Focused := AFocused.Create(FDialog) as TWinControl;
    Focused.Parent := FDialog;
    Focused.SetBounds(8, 8, 200, 100);
    var Accept := TButton.Create(FDialog);
    Accept.Parent := FDialog;
    Accept.SetBounds(8, 150, 80, 28);
    Accept.Default := True;
    Accept.ModalResult := mrOk;
    var Cancel := TButton.Create(FDialog);
    Cancel.Parent := FDialog;
    Cancel.SetBounds(100, 150, 80, 28);
    Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel;
    FDialog.ActiveControl := Focused;
    FKey := AKey;
    FTicks := 0;
    var Timer := TTimer.Create(FDialog);
    Timer.Interval := 50;
    Timer.OnTimer := PressKey;
    Timer.Enabled := True;
    Result := FDialog.ShowModal;
  finally
    FDialog.Free;
  end;
end;

procedure TControlsTests.Dialog_KeysReachItsButtons;
begin
  Chk.AreEqual(mrCancel, ClosedBy(TEdit, VK_ESCAPE), 'Esc in an edit');
  Chk.AreEqual(mrCancel, ClosedBy(TListBox, VK_ESCAPE), 'Esc in a list box');
  Chk.AreEqual(mrCancel, ClosedBy(TListView, VK_ESCAPE), 'Esc in a list view');
  Chk.AreEqual(mrCancel, ClosedBy(TTreeView, VK_ESCAPE), 'Esc in a tree');
  Chk.AreEqual(mrOk, ClosedBy(TListBox, VK_RETURN), 'Enter in a list box');
end;

procedure TControlsTests.Tab_LeavesListsAndMemos;
begin
  var Host := TForm.CreateNew(nil);
  try
    var List := TListBox.Create(Host);
    List.Parent := Host;
    var Notes := TMemo.Create(Host);
    Notes.Parent := Host;
    var Input := TEdit.Create(Host);
    Input.Parent := Host;
    Host.Show;
    List.SetFocus;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 1);
    Chk.IsTrue(Notes.Focused, 'from the list to the memo');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 1);
    Chk.IsTrue(Input.Focused, 'from the memo to the edit');
    Notes.WantTabs := True;
    Notes.SetFocus;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 1);
    Chk.IsTrue(Notes.Focused, 'a memo that wants tabs keeps them');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Dialog_HasOneTitleBar;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.BorderStyle := bsDialog;
    Host.SetBounds(0, 0, 320, 200);
    var ContentHeight := Host.ClientHeight;
    Host.Show;
    var Frame: TRect;
    GetWindowRect(Host.Handle, Frame);
    var Origin := Host.ClientToScreen(Point(0, 0));
    var System_ := Origin.Y - Frame.Top > GetSystemMetrics(SM_CYCAPTION) div 2;
    var Own := Assigned(Host.TitleBar);
    Chk.IsTrue(System_ <> Own, Format('one title bar (Windows'' %s, its own %s)', [BoolToStr(System_, True), BoolToStr(Own, True)]));
    var OwnHeight := 0;
    if Own then
      OwnHeight := Round(Host.TitleBar.Height);
    Chk.IsTrue(Abs(Host.ClientHeight - OwnHeight - ContentHeight) <= 1, Format('the content keeps its room (%d - %d, was %d)',
      [Host.ClientHeight, OwnHeight, ContentHeight]));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.DataText_KeepsAmpersand;
begin
  var Canvas := TD2DCanvas.Create;
  try
    Canvas.SetFont('Segoe UI', 9);
    var Marked := Canvas.TextWidth('a & b.txt');
    Canvas.LiteralText := True;
    Chk.IsTrue(Canvas.TextWidth('a & b.txt') > Marked + 3, 'literal text keeps the & a caption drops');
  finally
    Canvas.Free;
  end;

  var Host := TForm.CreateNew(nil);
  try
    var List := TListViewAccess.Create(Host);
    var Box := TListBoxAccess.Create(Host);
    var Tree := TTreeViewAccess.Create(Host);
    var Notes := TMemoAccess.Create(Host);
    var Panel := TPanelAccess.Create(Host);
    Chk.IsTrue(List.DrawsLiteralText and Box.DrawsLiteralText and Tree.DrawsLiteralText, 'lists and trees draw data');
    Chk.IsTrue(Notes.DrawsLiteralText, 'a memo draws what is typed');
    Chk.IsFalse(Panel.DrawsLiteralText, 'a panel draws a caption');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Label_AutoSizeFollowsStyle;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Plain := TLabel.Create(Host);
    Plain.Parent := Host;
    Plain.Caption := '최근 파일';
    var Styled := TLabel.Create(Host);
    Styled.Parent := Host;
    Styled.Caption := '최근 파일';
    Styled.Style := 'font-size: 24px';
    Chk.IsTrue(Styled.Width > Plain.Width * 3 div 2, Format('wide enough (%d, plain %d)', [Styled.Width, Plain.Width]));
    Chk.IsTrue(Styled.Height > Plain.Height * 3 div 2, Format('tall enough (%d, plain %d)', [Styled.Height, Plain.Height]));
    Styled.Style := '';
    Chk.AreEqual(Plain.Width, Styled.Width, 'back to the font''s size');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Panel_ColorIsPainted;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Panel := TPanelAccess.Create(Host);
    Panel.Parent := Host;
    Chk.IsTrue(Panel.UseThemeColor, 'the theme''s color until one is set');
    Panel.Color := clRed;
    Chk.IsFalse(Panel.UseThemeColor, 'a color set is kept');
    var Painted: TColor;
    Chk.IsTrue(SCResolveColor(Panel.ResolvedStyle(ssNormal).Bg, Panel.Color, Painted), 'a background is painted');
    Chk.AreEqual(Integer(clRed), Integer(Painted), 'the color set is the one painted');
    Panel.ThemeChanged;
    Chk.AreEqual(Integer(clRed), Integer(Panel.Color), 'a theme change keeps it');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.EditingKeys_AreTheEdits;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Input := TEdit.Create(Host);
    var Notes := TMemo.Create(Host);
    Chk.IsTrue(Input.EditsWithKey(VK_DELETE, []), 'Del');
    Chk.IsTrue(Input.EditsWithKey(Ord('C'), [ssCtrl]), 'Ctrl+C');
    Chk.IsTrue(Input.EditsWithKey(Ord('A'), []), 'a character');
    Chk.IsFalse(Input.EditsWithKey(VK_F5, []), 'F5 is the form''s');
    Chk.IsFalse(Input.EditsWithKey(Ord('S'), [ssCtrl]), 'Ctrl+S is the form''s');
    Chk.IsFalse(Input.EditsWithKey(VK_RETURN, []), 'Enter is not a one-line edit''s');
    Chk.IsFalse(Input.EditsWithKey(Ord('C'), [ssCtrl, ssAlt]), 'Ctrl+Alt+C is the form''s');
    Chk.IsTrue(Notes.EditsWithKey(VK_RETURN, []), 'Enter is a memo''s');
    Input.ReadOnly := True;
    Chk.IsFalse(Input.EditsWithKey(VK_DELETE, []), 'Del does nothing in a read-only edit');
    Chk.IsTrue(Input.EditsWithKey(Ord('C'), [ssCtrl]), 'copying still does');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Shortcut_WaitsForTheFocusedEdit;

  procedure Press(AForm: TForm; AKey: Word);
  begin
    PostMessage(AForm.Handle, WM_KEYDOWN, AKey, 1);
    Application.ProcessMessages;
  end;

begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Actions := TActionList.Create(Host);
    for var Key in [VK_DELETE, VK_F5] do
    begin
      var Action := TAction.Create(Host);
      Action.ActionList := Actions;
      Action.ShortCut := Key;
      Action.OnExecute := ActionRuns;
    end;
    var Input := TEdit.Create(Host);
    Input.Parent := Host;
    Input.Text := 'abc';
    var List := TListBox.Create(Host);
    List.Parent := Host;
    List.Top := 60;
    Host.Show;
    SetActiveWindow(Host.Handle);
    Host.ActiveControl := Input;
    Input.SelStart := 0;
    FRuns := 0;
    Press(Host, VK_DELETE);
    Chk.AreEqual(0, FRuns, 'Del in the edit runs no action');
    Chk.AreEqual('bc', Input.Text, 'it deletes a character');
    Press(Host, VK_F5);
    Chk.AreEqual(1, FRuns, 'F5 runs its action');
    Host.ActiveControl := List;
    Press(Host, VK_DELETE);
    Chk.AreEqual(2, FRuns, 'Del in the list runs its action');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Form_MakesTheExtendedClass;
begin
  RegisterClasses([Vcl.Edit.TEdit]);
  RegisterFormText(TInterposedForm, 'format 1' + LineEnding + 'form InterposedForm: TInterposedForm {' + LineEnding +
    '  Input: TEdit {' + LineEnding + '    Text = "x"' + LineEnding + '  }' + LineEnding + '}' + LineEnding,
    'Interposed.form');
  var Made := TInterposedForm.CreateNew(nil);
  try
    { the constructor loads the registered form }
    Chk.IsNotNull(Made.Input, 'the field is set');
    Chk.IsTrue(Made.Input.ClassType = TEdit, 'the unit''s own TEdit, not the one it extends');
  finally
    Made.Free;
  end;
end;

{ a control the form owns, put on a tool bar: the form frees it before the bar, the bar not once more }
procedure TControlsTests.ToolBar_LeavesAFormsControlToIt;
begin
  var Form := TForm.CreateNew(nil);
  var Bar := TToolBar.Create(Form);
  Bar.Parent := Form;
  var Input := TEdit.Create(Form);
  Bar.AddControlHost(Input, 100);
  Form.Free;

  { the other order: the bar first, its control with it }
  Form := TForm.CreateNew(nil);
  Input := TEdit.Create(Form);
  Bar := TToolBar.Create(Form);
  Bar.Parent := Form;
  Bar.AddControlHost(Input, 100);
  Form.Free;
end;

{ a box with both bars, left alone: its painting asked for itself again and again (2026-12-22), and the posted
  paints kept the mouse's input waiting }
{ how often the window is painted meanwhile }
function PaintsIn(AMilliseconds: Cardinal): Integer;
begin
  Result := 0;
  var Until_ := GetTickCount64 + AMilliseconds;
  var Message := Default(TMsg);
  while GetTickCount64 < Until_ do
    if PeekMessage(Message, 0, 0, 0, PM_REMOVE) then
    begin
      { WM_UI_PAINT }
      if Message.message = WM_APP + 1 then
        Inc(Result);
      TranslateMessage(Message);
      DispatchMessage(Message);
    end
    else
      Sleep(1);
end;

{ a panel hidden with the control it holds: given a width below zero at every paint, it asked for the next one }
procedure TControlsTests.StatusBar_HiddenProgressPaintsNoMore;
begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 200);
    var Bar := TStatusBar.Create(Host);
    Bar.Parent := Host;
    Bar.Align := alBottom;
    var Cell := Bar.Panels.Add('progress');
    Cell.Kind := spkProgress;
    Cell.Visible := False;
    Host.Show;
    PaintsIn(1000);
    var Paints := PaintsIn(1000);
    Chk.IsTrue(Paints <= 5, Format('%d paints in a second at rest', [Paints]));
    Chk.IsFalse(Cell.Progress.Visible, 'hidden with its panel');

    Cell.Visible := True;
    PaintsIn(300);
    Chk.IsTrue(Cell.Progress.Visible and (Cell.Progress.Width > 0), 'shown with its panel');
    Paints := PaintsIn(1000);
    Chk.IsTrue(Paints <= 5, Format('%d paints in a second at rest, shown', [Paints]));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.ScrollBox_AtRestPaintsNoMore;
begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Box := TScrollBox.Create(Host);
    Box.ScrollBarVisible := sbvBoth;
    Box.Parent := Host;
    Box.SetBounds(10, 10, 200, 120);
    var Content := TPanel.Create(Host);
    Content.Parent := Box;
    Content.SetBounds(0, 0, 600, 900);
    Host.Show;
    PaintsIn(1500);
    Chk.AreEqual(3, Box.ControlCount, 'the content and both bars');
    var Paints := PaintsIn(1000);
    Chk.IsTrue(Paints <= 5, Format('%d paints in a second at rest', [Paints]));

    { the bars stay over the content, and follow the box }
    Chk.IsTrue(Box.Controls[Box.ControlCount - 1] <> Content, 'a bar is over the content');
    Content.BringToFront;
    Box.SetBounds(10, 10, 240, 150);
    PaintsIn(500);
    Chk.IsTrue(Box.Controls[0] = Content, 'the content under the bars again');
    var Rightmost := 0;
    for var I := 1 to Box.ControlCount - 1 do
      Rightmost := Max(Rightmost, Round(Box.Controls[I].Left + Box.Controls[I].Width));
    Chk.IsTrue(Abs(Rightmost - Box.ClientWidth) <= 2, Format('the bar at the right edge: %d of %d', [Rightmost, Round(Box.ClientWidth)]));
  finally
    Host.Free;
  end;
end;

{ a group box and a radio group with no color of their own: the parent's, not the theme's }
procedure TControlsTests.Divider_IsItsParentsColor;
begin
  var Picture := TPath.Combine(ExtractFilePath(ParamStr(0)), 'divider.bmp');
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(0, 0, 300, 200);
    var Panel := TPanel.Create(Host);
    Panel.Parent := Host;
    Panel.Align := alClient;
    Panel.Color := clRed;
    var Divider := TDivider.Create(Host);
    Divider.Parent := Panel;
    Divider.Align := alClient;
    Divider.Caption := 'A';
    Divider.CaptionAlign := dcaLeft;
    Host.Show;
    Application.ProcessMessages;
    Host.SaveScreenshot(Picture);
    Shot.LoadFromFile(Picture);
    { below the caption and the line }
    Chk.AreEqual(Integer(clRed), Integer(Shot.Canvas.Pixels[Shot.Width div 2, Shot.Height * 7 div 8]), 'the panel''s color');
  finally
    Shot.Free;
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

procedure TControlsTests.GroupBox_IsItsParentsColor;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Panel := TPanel.Create(Host);
    Panel.Parent := Host;
    Panel.SetBounds(0, 0, 300, 200);
    Panel.Color := clRed;
    var Group := TGroupBoxAccess.Create(Host);
    Group.Parent := Panel;
    Chk.AreEqual(Integer(clRed), Integer(Group.PaintedBgColor), 'the panel''s color');
  finally
    Host.Free;
  end;
end;

{ this program has no language files: the controls' own text is in the library, in both languages }
procedure TControlsTests.ControlsText_NeedsNoFiles;
begin
  var Shown := CurrentLangCode;
  try
    ChangeLanguage('en');
    Chk.AreEqual('Date modified', SLang('shelllistview.col.modified'), 'English');
    ChangeLanguage('ko');
    Chk.AreEqual('수정한 날짜', SLang('shelllistview.col.modified'), 'Korean');

    { what the application loads goes over it }
    var Own := TPath.Combine(TPath.GetTempPath, 'lumi-controls-test.lang');
    TFile.WriteAllText(Own, 'shelllistview.col.modified=Mine' + LineEnding, TEncoding.UTF8);
    LoadLangFile(Own);
    TFile.Delete(Own);
    Chk.AreEqual('Mine', SLang('shelllistview.col.modified'), 'the application''s');
    Chk.AreEqual('크기', SLang('shelllistview.col.size'), 'the others stay');
  finally
    ChangeLanguage(Shown);
  end;
end;

procedure TControlsTests.Downloads_IsTheDownloadsFolder;
begin
  Chk.IsFalse(SameText(ExcludeTrailingPathDelimiter(TPath.GetDownloadsPath), ExcludeTrailingPathDelimiter(TPath.GetCachePath)),
    'not the local application data');
  Chk.IsTrue(TPath.GetDownloadsPath <> '', TPath.GetDownloadsPath);
end;

{ the shell calls a .zip a folder: in the list it is a file, with its size and date }
procedure TControlsTests.ShellList_ZipIsAFile;
const
  { an empty archive }
  EmptyZip: array[0..21] of Byte = ($50, $4B, 5, 6, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
begin
  var Folder := TPath.Combine(TPath.GetTempPath, 'lumi-shell-list-' + IntToStr(GetCurrentProcessId));
  TDirectory.CreateDirectory(TPath.Combine(Folder, 'inner'));
  var Bytes: TBytes;
  SetLength(Bytes, Length(EmptyZip));
  Move(EmptyZip, Bytes[0], Length(EmptyZip));
  TFile.WriteAllBytes(TPath.Combine(Folder, 'archive.zip'), Bytes);
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 300);
    var List := TShellListView.Create(Host);
    List.AsyncLoad := False;
    List.Parent := Host;
    List.RootFolder := Folder;
    Chk.AreEqual(2, List.Count, 'the folder and the archive');
    Chk.IsTrue(TShellNode(List.Items[0].Data).IsFolder, 'the folder first');
    Chk.IsFalse(TShellNode(List.Items[1].Data).IsFolder, 'the archive is a file');
    Chk.IsTrue(List.Items[1].SubItems[0] <> '', 'its size');
    Chk.IsTrue(List.Items[1].SubItems[2] <> '', 'its date');
  finally
    Host.Free;
    TDirectory.Delete(Folder, True);
  end;
end;

procedure TControlsTests.PrintPreview_HasItsForm;
begin
  var Preview := TPrintPreviewForm.Create(nil);
  try
    Chk.IsTrue(Preview.ControlCount > 2, 'the preview has its controls');
  finally
    Preview.Free;
  end;
end;

procedure TControlsTests.FilterBuilder_HasItsForm;
begin
  var Filter := TFilterBuilderForm.Create(nil);
  try
    Chk.IsTrue(Assigned(Filter.tree) and Assigned(Filter.cmbOp) and Assigned(Filter.edtValue2), 'the filter builder has its controls');
    Chk.AreEqual(MulDiv(520, Filter.CurrentPPI, 96), Filter.ClientWidth, 'the filter builder''s client width');
  finally
    Filter.Free;
  end;
end;

procedure TControlsTests.PivotValueDialog_HasItsForm;
begin
  var Value := TPivotValueDlgForm.Create(nil);
  try
    Chk.IsTrue(Assigned(Value.FPnlContent) and Assigned(Value.FEdtFormat), 'the pivot value dialog has its controls');
    Chk.AreEqual(5, Value.FCboAggregate.Items.Count, 'its aggregates');
  finally
    Value.Free;
  end;
end;

type
  { a document that knows its paper }
  TPaperDocument = class(TInterfacedObject, IPrintable, IPrintPaper)
    FWidthMM, FHeightMM: Single;
    constructor Create(AWidthMM, AHeightMM: Single);
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
    function GetPaperSizeMM(out AWidthMM, AHeightMM: Single): Boolean;
  end;

constructor TPaperDocument.Create(AWidthMM, AHeightMM: Single);
begin
  inherited Create;
  FWidthMM := AWidthMM;
  FHeightMM := AHeightMM;
end;

function TPaperDocument.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 1;
end;

procedure TPaperDocument.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
end;

function TPaperDocument.GetPaperSizeMM(out AWidthMM, AHeightMM: Single): Boolean;
begin
  AWidthMM := FWidthMM;
  AHeightMM := FHeightMM;
  Result := True;
end;

procedure TControlsTests.Print_TurnsThePageAsTheDocumentWants;
begin
  var HasPrinter := Printer.Printers.Count > 0;
  var Before := if HasPrinter then Printer.Orientation else poPortrait;
  var Lying: IPrintable := TPaperDocument.Create(297, 210);
  var Upright: IPrintable := TPaperDocument.Create(210, 297);
  var Options := Default(TPrintOptions);

  var Page := TPrintJob.PageInfoForPrint(Lying, Options).PageRect;
  Chk.IsTrue(Page.Width > Page.Height, Format('a landscape document: %.0f x %.0f', [Page.Width, Page.Height]));
  Page := TPrintJob.PageInfoForPrint(Upright, Options).PageRect;
  Chk.IsTrue(Page.Width < Page.Height, Format('an upright document: %.0f x %.0f', [Page.Width, Page.Height]));
  if HasPrinter then
    Chk.IsTrue(Printer.Orientation = Before, 'the printer''s own setting stays');
end;

initialization
  RegisterTest(TControlsTests);
end.
