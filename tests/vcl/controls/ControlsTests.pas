/// <summary>Regressions of the standard controls, one test per defect an application met (2026-12-22).</summary>
unit ControlsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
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
  Vcl.ActionList,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.TreeView;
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
    procedure ActionRuns(Sender: TObject);
  published
    procedure DataText_KeepsAmpersand;
    procedure Label_AutoSizeFollowsStyle;
    procedure Panel_ColorIsPainted;
    procedure EditingKeys_AreTheEdits;
    procedure Shortcut_WaitsForTheFocusedEdit;
    procedure Form_MakesTheExtendedClass;
  end;

implementation

type
  TListViewAccess = class(TListView);
  TListBoxAccess = class(TListBox);
  TTreeViewAccess = class(TTreeView);
  TPanelAccess = class(TPanel);

function TEdit.Extended: Boolean;
begin
  Result := True;
end;

procedure TControlsTests.ActionRuns(Sender: TObject);
begin
  Inc(FRuns);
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
    var Panel := TPanelAccess.Create(Host);
    Chk.IsTrue(List.DrawsLiteralText and Box.DrawsLiteralText and Tree.DrawsLiteralText, 'lists and trees draw data');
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

initialization
  RegisterTest(TControlsTests);
end.
