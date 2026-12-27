/// <summary>ParentFont and ParentColor: set to True they follow the parent, a form too; nothing else is touched by them.</summary>
unit ParentLookTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Labels,
  Vcl.Buttons,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.CheckControls,
  Vcl.Panel,
  Vcl.Themes,
  Vcl.FormFile,
  Vcl.FormFile.Design;
{$ENDREGION}

type
  TParentLookTests = class(TTestCase)
  private
    FForm: TForm;
    FTheme: string;
    function NewEdit(AParent: TWinControl): TEdit;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Font_IsTheForms;
    procedure Font_FollowsTheForm;
    procedure Font_GoesThroughWhatFollowsToo;
    procedure Font_StopsAtAFontOfItsOwn;
    procedure Font_OfItsOwnEndsIt;
    procedure Font_OfTheNewParent;
    procedure Font_BeforeTheParent;
    procedure Font_InsideAFramelessForm;
    procedure Font_IsNotTakenBackByTheDensity;
    procedure Font_FromAFormFileInAnyOrder;
    procedure Color_IsWhatTheFormShows;
    procedure Color_FollowsAPanel;
    procedure Color_FollowsTheTheme;
    procedure Color_OfAPanelIsKept;
    procedure Untouched_NothingFollows;
  end;

implementation

type
  TControlAccess = class(TCustomWinControl);

  TParentLookForm = class(TForm)
  published
    Edit: TEdit;
    Panel: TPanel;
  end;

procedure TParentLookTests.SetUp;
begin
  InitTheme;
  FTheme := ThemeName;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
end;

procedure TParentLookTests.TearDown;
begin
  FForm.Free;
  if ThemeName <> FTheme then
    SetThemeByName(FTheme);
end;

function TParentLookTests.NewEdit(AParent: TWinControl): TEdit;
begin
  Result := TEdit.Create(FForm);
  Result.Parent := AParent;
end;

procedure TParentLookTests.Font_IsTheForms;
begin
  FForm.Font.Size := 13;
  FForm.Font.Style := [fsBold];
  var Edit := NewEdit(FForm);
  Chk.IsTrue(Edit.Font.Size <> 13, 'born with its own');
  Edit.ParentFont := True;
  Chk.AreEqual(13, Edit.Font.Size);
  Chk.IsTrue(Edit.Font.Style = [fsBold]);
  Chk.IsTrue(Edit.ParentFont, 'and stays so');
end;

procedure TParentLookTests.Font_FollowsTheForm;
begin
  var Edit := NewEdit(FForm);
  Edit.ParentFont := True;
  FForm.Font.Size := 15;
  Chk.AreEqual(15, Edit.Font.Size);
  var Other := TFont.Create;
  try
    Other.Name := 'Consolas';
    Other.Size := 11;
    FForm.Font := Other;
  finally
    Other.Free;
  end;
  Chk.AreEqual('Consolas', Edit.Font.Name);
  Chk.AreEqual(11, Edit.Font.Size);
end;

procedure TParentLookTests.Font_GoesThroughWhatFollowsToo;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.ParentFont := True;
  var Edit := NewEdit(Panel);
  Edit.ParentFont := True;
  FForm.Font.Size := 16;
  Chk.AreEqual(16, Edit.Font.Size);
end;

procedure TParentLookTests.Font_StopsAtAFontOfItsOwn;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  var Edit := NewEdit(Panel);
  Edit.ParentFont := True;
  var Before := Edit.Font.Size;
  FForm.Font.Size := 16;
  Chk.AreEqual(Before, Edit.Font.Size, 'the panel has its own');
  Panel.Font.Size := 12;
  Chk.AreEqual(12, Edit.Font.Size);
end;

procedure TParentLookTests.Font_OfItsOwnEndsIt;
begin
  var Edit := NewEdit(FForm);
  Edit.ParentFont := True;
  Edit.Font.Size := 20;
  Chk.IsFalse(Edit.ParentFont);
  FForm.Font.Size := 15;
  Chk.AreEqual(20, Edit.Font.Size);
  Edit.ParentFont := True;
  Chk.AreEqual(15, Edit.Font.Size, 'back again');
  Edit.ParentFont := False;
  FForm.Font.Size := 12;
  Chk.AreEqual(15, Edit.Font.Size, 'False keeps what it has');
end;

procedure TParentLookTests.Font_OfTheNewParent;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.Font.Size := 17;
  var Edit := NewEdit(FForm);
  Edit.ParentFont := True;
  Edit.Parent := Panel;
  Chk.AreEqual(17, Edit.Font.Size);
end;

procedure TParentLookTests.Font_BeforeTheParent;
begin
  FForm.Font.Size := 14;
  var Edit := TEdit.Create(FForm);
  Edit.ParentFont := True;
  Edit.Parent := FForm;
  Chk.AreEqual(14, Edit.Font.Size);
end;

procedure TParentLookTests.Font_InsideAFramelessForm;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    var Edit := TEdit.Create(Dialog);
    Edit.Parent := Dialog.ContentPanel;
    Edit.ParentFont := True;
    Dialog.Font.Size := 14;
    Chk.AreEqual(14, Edit.Font.Size, 'the form''s font passes its content panel');
  finally
    Dialog.Free;
  end;
end;

procedure TParentLookTests.Font_IsNotTakenBackByTheDensity;
begin
  var Edit := NewEdit(FForm);
  { the size the edit is born with: the density would think no one has touched it }
  FForm.Font.Size := Edit.Font.Size;
  Edit.ParentFont := True;
  Edit.Density := cdCompact;
  Chk.IsTrue(Edit.ParentFont, 'still the parent''s');
  Chk.AreEqual(FForm.Font.Size, Edit.Font.Size);
end;

procedure TParentLookTests.Font_FromAFormFileInAnyOrder;
begin
  var Form := TParentLookForm.CreateNew(nil);
  try
    LoadFormText(Form, 'format 1' + #10 + 'form Host: TParentLookForm {' + #10 + 'Edit: TEdit {' + #10 + 'ParentFont = true' + #10 + '}' + #10 +
      'Panel: TPanel {' + #10 + 'ParentColor = true' + #10 + '}' + #10 + '}', 'look.form');
    Form.Font.Size := 13;
    Chk.AreEqual(13, Form.Edit.Font.Size);
    Chk.IsTrue(Form.Panel.ParentColor and not Form.Panel.UseThemeColor);
    var Saved := SaveFormFile(Form);
    Chk.IsTrue(Saved.Contains('ParentFont = true') and Saved.Contains('ParentColor = true') and not Saved.Contains(' Color = ') and
      not Saved.Contains('Font.Size'), Saved);
  finally
    Form.Free;
  end;
end;

{ a form whose Color was not set is painted by its style sheet }
procedure TParentLookTests.Color_IsWhatTheFormShows;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.ParentColor := True;
  var Shown := FForm.ComputedStyle.Background;
  Chk.IsTrue(Shown.A > 0, 'the form has a background');
  Chk.AreEqual(IntToHex(Shown.Rgb, 6), Format('%.2x%.2x%.2x', [Panel.Color and $FF, (Panel.Color shr 8) and $FF, (Panel.Color shr 16) and $FF]));
end;

procedure TParentLookTests.Color_FollowsAPanel;
begin
  var Outer := TPanel.Create(FForm);
  Outer.Parent := FForm;
  var Inner := TPanel.Create(FForm);
  Inner.Parent := Outer;
  Inner.ParentColor := True;
  Chk.AreEqual(Integer(Outer.Color), Integer(Inner.Color));
  Outer.Color := clYellow;
  Chk.AreEqual(Integer(clYellow), Integer(Inner.Color));
  Inner.Color := clRed;
  Chk.IsFalse(Inner.ParentColor);
  Outer.Color := clLime;
  Chk.AreEqual(Integer(clRed), Integer(Inner.Color));
end;

procedure TParentLookTests.Color_FollowsTheTheme;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    var Panel := TPanel.Create(Dialog);
    Panel.Parent := Dialog.ContentPanel;
    Panel.ParentColor := True;
    var Dark: TColor := clNone;
    for var Kind in [ttDark, ttLight] do
    begin
      SetTheme(Kind);
      Dialog.HandleNeeded;
      Chk.AreEqual(Integer(Theme('bg')), Integer(Panel.Color), ThemeName);
      Chk.IsTrue(Panel.ParentColor, ThemeName);
      if Kind = ttDark then
        Dark := Panel.Color;
    end;
    Chk.IsTrue(Dark <> Panel.Color, 'the two themes differ');
  finally
    Dialog.Free;
  end;
end;

procedure TParentLookTests.Color_OfAPanelIsKept;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Chk.IsFalse(Panel.ParentColor, 'born with the theme''s');
  Panel.Color := clYellow;
  Panel.ParentColor := True;
  Panel.UseThemeColor := True;
  Chk.IsFalse(Panel.ParentColor, 'the theme''s again');
end;

{ the controls as they are made: whatever the form's font and color become, theirs stay. A color that was not set reads as
  what the control is on, so it is looked at where the control has one of its own }
procedure TParentLookTests.Untouched_NothingFollows;
  function LookOf(AControl: TControlAccess): string;
  begin
    var Color := if AControl.InheritsFrom(TButton) or AControl.InheritsFrom(TSpeedButton) or AControl.InheritsFrom(TGroupBox) or
      AControl.InheritsFrom(TLabel) then 0 else Integer(AControl.Color);
    Result := Format('%s %s %d %x %x|', [AControl.ClassName, AControl.Font.Name, AControl.Font.Size,
      Integer(AControl.Font.Color), Color]);
  end;

begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  var Classes: TArray<TControlClass> := [TEdit, TMemo, TButton, TSpeedButton, TComboBox, TListBox, TGroupBox, TLabel];
  var Controls := TList.Create;
  try
    Controls.Add(Panel);
    for var ControlClass in Classes do
      for var Place in [TWinControl(FForm), TWinControl(Panel)] do
      begin
        var Control := ControlClass.Create(FForm);
        Control.Parent := Place;
        Controls.Add(Control);
      end;
    var Before := '';
    var After := '';
    for var I := 0 to Controls.Count - 1 do
      if TControl(Controls[I]) is TCustomWinControl then
        Before := Before + LookOf(TControlAccess(Controls[I]));
    FForm.Font.Name := 'Consolas';
    FForm.Font.Size := 20;
    FForm.Font.Color := clRed;
    FForm.Color := clYellow;
    for var I := 0 to Controls.Count - 1 do
      if TControl(Controls[I]) is TCustomWinControl then
        After := After + LookOf(TControlAccess(Controls[I]));
    Chk.IsTrue(Before.Contains('TEdit') and Before.Contains('TListBox'));
    Chk.AreEqual(Before, After);
  finally
    Controls.Free;
  end;
end;

initialization
  RegisterTest(TParentLookTests);

end.
