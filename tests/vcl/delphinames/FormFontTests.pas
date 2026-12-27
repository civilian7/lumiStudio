/// <summary>Font of a form and of a frame: every control without a font of its own has it, already in OnCreate; nothing changes without it.</summary>
unit FormFontTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.TypInfo,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Frame,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Labels,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.StatusBar,
  Vcl.Panel,
  Vcl.Grid,
  Vcl.WinXCtrls,
  Vcl.Style,
  Vcl.Styles,
  Vcl.Themes,
  Vcl.FormFile,
  Vcl.FormFile.Surface,
  Vcl.FormFile.Design;
{$ENDREGION}

type
  TFormFontTests = class(TTestCase)
  private
    FForm: TForm;
    FTheme: string;
    procedure Navy(AForm: TCustomForm);
    procedure HasNavy(AControl: TControl; const AWhat: string);
    function HasInk(AControl: TControl; AColor: TColor): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FormFile_KnownInOnCreate;
    procedure FormFile_InsideTheConstructor;
    procedure SetLater_IsTaken;
    procedure ThroughAPanel;
    procedure OwnFont_Stays;
    procedure OwnFont_PassesToItsChildren;
    procedure GivenBack_TheirOwnReturns;
    procedure Unset_NothingChanges;
    procedure Unset_IsNotSaved;
    procedure Saved_ComesBack;
    procedure Saved_OwnFontLikeANewOne;
    procedure Theme_KeepsIt;
    procedure Density_KeepsIt;
    procedure Color_IsDrawn;
    procedure Color_GoesOverTheAppsSheet;
    procedure Color_IsUnderTheControlsStyle;
    procedure Color_LeavesTextColorOfALabel;
    procedure Buttons_KeepTheirColor;
    procedure StatusBar_KeepsTheSystemsFont;
    procedure Grid_CellsHaveTheColor;
    procedure SearchBox_EditHasIt;
    procedure Frame_HasItsOwn;
    procedure Frame_TakesTheForms;
    procedure Dialog_ContentHasIt;
    procedure Designer_ShowsAndSaves;
    procedure Moved_ToAnotherForm;
  end;

implementation

type
  TFormFontForm = class(TForm)
  published
    Big: TLabel;
    Plain: TLabel;
    Edit: TEdit;
    procedure FormCreate(Sender: TObject);
  public
    Seen: string;
    InConstructor: string;
    constructor Create(AOwner: TComponent); override;
  end;

  TFontFrame = class(TFrame)
  end;

const
  Text = 'format 1' + #10 + 'form FormFontForm: TFormFontForm {' + #10 +
    'Font = {' + #10 + 'Color = clNavy' + #10 + 'Height = -13' + #10 + 'Name = "Tahoma"' + #10 + '}' + #10 +
    'OnCreate = FormCreate' + #10 +
    'Big: TLabel {' + #10 + 'Caption = "big"' + #10 + 'Font = {' + #10 + 'Color = clRed' + #10 + 'Height = -19' + #10 + 'Name = "Arial"' + #10 +
    'Style = [fsBold]' + #10 + '}' + #10 + '}' + #10 +
    'Plain: TLabel {' + #10 + 'Caption = "plain"' + #10 + '}' + #10 +
    'Edit: TEdit {' + #10 + '}' + #10 + '}';

function Look(AFont: TFont): string;
begin
  Result := Format('%s %d %s %s', [AFont.Name, AFont.Height, ColorToString(AFont.Color), if fsBold in AFont.Style then 'bold' else 'normal']);
end;

{ without the form's own command list, which has no name and could not be read again }
function SavedText(AForm: TCustomForm): string;
begin
  Result := SaveFormFile(AForm).Replace('  : TActionList {' + #10 + '  }' + #10, '');
end;

constructor TFormFontForm.Create(AOwner: TComponent);
begin
  inherited;
  { none when the writer makes a form to compare with }
  if Assigned(Plain) then
    InConstructor := Look(Plain.Font);
end;

procedure TFormFontForm.FormCreate(Sender: TObject);
begin
  Seen := Look(Big.Font) + '|' + Look(Plain.Font) + '|' + Look(Edit.Font);
end;

procedure TFormFontTests.SetUp;
begin
  InitTheme;
  FTheme := ThemeName;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
end;

procedure TFormFontTests.TearDown;
begin
  FForm.Free;
  SetAppStyleText('', 'app.css');
  if ThemeName <> FTheme then
    SetThemeByName(FTheme);
end;

procedure TFormFontTests.Navy(AForm: TCustomForm);
begin
  AForm.Font.Name := 'Tahoma';
  AForm.Font.Height := -13;
  AForm.Font.Color := clNavy;
end;

type
  TControlAccess = class(TControl);

procedure TFormFontTests.HasNavy(AControl: TControl; const AWhat: string);
begin
  Chk.AreEqual('Tahoma -13 clNavy normal', Look(AControl.Font), AWhat);
end;

function TFormFontTests.HasInk(AControl: TControl; AColor: TColor): Boolean;
begin
  Result := False;
  var Wanted := ColorToRGB(AColor);
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FForm.Width, FForm.Height);
    FForm.HandleNeeded;
    FForm.PaintTo(Picture.Canvas, 0, 0);
    for var Y := AControl.Top to AControl.Top + AControl.Height - 1 do
      for var X := AControl.Left to AControl.Left + AControl.Width - 1 do
      begin
        var Pixel := ColorToRGB(Picture.Canvas.Pixels[X, Y]);
        if (Abs((Pixel and $FF) - (Wanted and $FF)) < 40) and (Abs(((Pixel shr 8) and $FF) - ((Wanted shr 8) and $FF)) < 40) and
          (Abs(((Pixel shr 16) and $FF) - ((Wanted shr 16) and $FF)) < 40) then
          Exit(True);
      end;
  finally
    Picture.Free;
  end;
end;

procedure TFormFontTests.FormFile_KnownInOnCreate;
begin
  var Form := TFormFontForm.Create(nil);
  try
    Chk.AreEqual('Arial -19 clRed bold|Tahoma -13 clNavy normal|Tahoma -13 clNavy normal', Form.Seen);
  finally
    Form.Free;
  end;
end;

procedure TFormFontTests.FormFile_InsideTheConstructor;
begin
  var Form := TFormFontForm.Create(nil);
  try
    Chk.AreEqual('Tahoma -13 clNavy normal', Form.InConstructor);
  finally
    Form.Free;
  end;
end;

procedure TFormFontTests.SetLater_IsTaken;
begin
  var Edit := TEdit.Create(FForm);
  Edit.Parent := FForm;
  Navy(FForm);
  HasNavy(Edit, 'there before');
  var Memo := TMemo.Create(FForm);
  Memo.Parent := FForm;
  HasNavy(Memo, 'made after');
  FForm.Font.Style := [fsBold];
  Chk.AreEqual('Tahoma -13 clNavy bold', Look(Memo.Font), 'changed');
end;

procedure TFormFontTests.ThroughAPanel;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  var Edit := TEdit.Create(FForm);
  Edit.Parent := Panel;
  Navy(FForm);
  HasNavy(Panel, 'the panel');
  HasNavy(Edit, 'what is on it');
end;

procedure TFormFontTests.OwnFont_Stays;
begin
  var Before := TLabel.Create(FForm);
  Before.Font.Size := 14;
  Before.Parent := FForm;
  Navy(FForm);
  Chk.AreEqual(14, Before.Font.Size, 'set before the parent');
  var Part := TLabel.Create(FForm);
  Part.Parent := FForm;
  Part.Font.Size := 14;
  Chk.AreEqual('Tahoma', Part.Font.Name, 'the rest is what it had, as in Delphi');
  FForm.Font.Name := 'Consolas';
  Chk.AreEqual('Tahoma', Part.Font.Name, 'and its own now');
end;

procedure TFormFontTests.OwnFont_PassesToItsChildren;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.Font.Name := 'Consolas';
  var Edit := TEdit.Create(FForm);
  Edit.Parent := Panel;
  Chk.IsTrue(Edit.Font.Name <> 'Consolas', 'no form font: as it always was');
  Navy(FForm);
  Chk.AreEqual('Consolas', Edit.Font.Name, 'the panel''s');
end;

procedure TFormFontTests.GivenBack_TheirOwnReturns;
begin
  var Edit := TEdit.Create(FForm);
  Edit.Parent := FForm;
  var Memo := TMemo.Create(FForm);
  Memo.Parent := FForm;
  var EditLook := Look(Edit.Font);
  var MemoLook := Look(Memo.Font);
  var New := TFont.Create;
  try
    New.Assign(FForm.Font);
    Navy(FForm);
    FForm.Font := New;
  finally
    New.Free;
  end;
  Chk.AreEqual(EditLook, Look(Edit.Font));
  Chk.AreEqual(MemoLook, Look(Memo.Font));
  Chk.IsFalse(IsStoredProp(FForm, 'Font'));
end;

procedure TFormFontTests.Unset_NothingChanges;
begin
  var Edit := TEdit.Create(FForm);
  Edit.Parent := FForm;
  var Alone := Look(Edit.Font);
  FForm.HandleNeeded;
  FForm.Color := clAqua;
  Chk.AreEqual(Alone, Look(Edit.Font));
  for var Kind in [ttDark, ttLight] do
  begin
    SetTheme(Kind);
    Chk.AreEqual(Alone, Look(Edit.Font), ThemeName);
  end;
end;

procedure TFormFontTests.Unset_IsNotSaved;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    for var Kind in [ttDark, ttLight] do
    begin
      SetTheme(Kind);
      Dialog.HandleNeeded;
      Chk.IsFalse(IsStoredProp(Dialog, 'Font'), 'the theme''s text color is not the program''s, ' + ThemeName);
    end;
  finally
    Dialog.Free;
  end;
  Chk.IsFalse(IsStoredProp(FForm, 'Font'));
  var Frame := TFontFrame.Create(nil);
  try
    Chk.IsFalse(IsStoredProp(Frame, 'Font'), 'a frame');
  finally
    Frame.Free;
  end;
end;

procedure TFormFontTests.Saved_ComesBack;
begin
  var Form := TFormFontForm.CreateNew(nil);
  try
    LoadFormText(Form, Text, 'font.form');
    var Saved := SavedText(Form);
    Chk.IsTrue(Saved.Contains('Name = "Tahoma"') and Saved.Contains('Color = 8388608') and Saved.Contains('Arial'), Saved);
    Chk.AreEqual(2, Length(Saved.Split(['Font = {'])) - 1, 'the form''s and the big label''s: ' + Saved);
  finally
    Form.Free;
  end;
end;

procedure TFormFontTests.Saved_OwnFontLikeANewOne;
begin
  var Form := TFormFontForm.CreateNew(nil);
  var Again := TFormFontForm.CreateNew(nil);
  try
    LoadFormText(Form, Text, 'font.form');
    var New := TFont.Create;
    try
      New.Name := TLabel(Form.Plain).Font.Name;
      var Born := TLabel.Create(nil);
      try
        New.Assign(Born.Font);
      finally
        Born.Free;
      end;
      Form.Plain.Font := New;
      LoadFormText(Again, SavedText(Form), 'font.form');
      Chk.AreEqual(Look(New), Look(Again.Plain.Font), SavedText(Form));
    finally
      New.Free;
    end;
  finally
    Again.Free;
    Form.Free;
  end;
end;

procedure TFormFontTests.Theme_KeepsIt;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    Navy(Dialog);
    var Edit := TEdit.Create(Dialog);
    Edit.Parent := Dialog.ContentPanel;
    for var Kind in [ttDark, ttLight] do
    begin
      SetTheme(Kind);
      Dialog.HandleNeeded;
      Chk.AreEqual('Tahoma -13 clNavy normal', Look(Dialog.Font), ThemeName);
      HasNavy(Edit, ThemeName);
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TFormFontTests.Density_KeepsIt;
begin
  FForm.Font.Size := 14;
  var Edit := TEdit.Create(FForm);
  Edit.Parent := FForm;
  Edit.Density := cdCompact;
  Chk.AreEqual(14, Edit.Font.Size);
end;

procedure TFormFontTests.Color_IsDrawn;
begin
  FForm.Font.Color := clRed;
  for var ControlClass in [TControlClass(TLabel), TEdit, TMemo, TCheckBox, TGroupBox] do
  begin
    var Control := ControlClass.Create(FForm);
    try
      Control.Parent := FForm;
      Control.SetBounds(10, 10, 200, 60);
      if Control is TEdit then
        TEdit(Control).Text := 'MMMMMMMM'
      else if Control is TMemo then
        TMemo(Control).Text := 'MMMMMMMM'
      else
        TControlAccess(Control).Caption := 'MMMMMMMM';
      Chk.IsTrue(HasInk(Control, clRed), string(ControlClass.ClassName));
    finally
      Control.Free;
    end;
  end;
end;

procedure TFormFontTests.Color_GoesOverTheAppsSheet;
begin
  SetAppStyleText('Label { color: #00ff00 }', 'app.css');
  var Text := TLabel.Create(FForm);
  Text.Parent := FForm;
  Text.SetBounds(10, 10, 200, 40);
  Text.Caption := 'MMMMMMMM';
  Chk.IsTrue(HasInk(Text, clLime), 'the sheet''s');
  FForm.Font.Color := clRed;
  Chk.IsTrue(HasInk(Text, clRed) and not HasInk(Text, clLime), 'the form''s');
end;

procedure TFormFontTests.Color_IsUnderTheControlsStyle;
begin
  var Text := TLabel.Create(FForm);
  Text.Parent := FForm;
  Text.SetBounds(10, 10, 200, 40);
  Text.Caption := 'MMMMMMMM';
  Text.Style := 'color: #00ff00';
  FForm.Font.Color := clRed;
  Chk.IsTrue(HasInk(Text, clLime) and not HasInk(Text, clRed));
end;

procedure TFormFontTests.Color_LeavesTextColorOfALabel;
begin
  var Text := TLabel.Create(FForm);
  Text.Parent := FForm;
  Text.SetBounds(10, 10, 200, 40);
  Text.Caption := 'MMMMMMMM';
  Text.TextColor := clLime;
  FForm.Font.Color := clRed;
  Chk.AreEqual(Integer(clLime), Integer(Text.TextColor));
  Chk.IsTrue(HasInk(Text, clLime) and not HasInk(Text, clRed), 'its own');
  Text.TextColor := clNone;
  Chk.IsTrue(HasInk(Text, clRed), 'the form''s again');
  Text.TextColor := clLime;
  Chk.IsTrue(HasInk(Text, clLime), 'set after');
end;

procedure TFormFontTests.Buttons_KeepTheirColor;
begin
  FForm.Font.Name := 'Tahoma';
  FForm.Font.Color := clRed;
  var Button := TButton.Create(FForm);
  Button.Parent := FForm;
  Button.SetBounds(10, 10, 200, 40);
  Button.Caption := 'MMMMMMMM';
  Chk.AreEqual('Tahoma', Button.Font.Name);
  Chk.IsFalse(HasInk(Button, clRed), 'as Delphi''s');
  Button.Font.Color := clLime;
  Chk.IsTrue(HasInk(Button, clLime), 'its own is');
end;

procedure TFormFontTests.StatusBar_KeepsTheSystemsFont;
begin
  Navy(FForm);
  var Bar := TStatusBar.Create(FForm);
  Bar.Parent := FForm;
  Chk.IsTrue(Bar.Font.Name <> 'Tahoma');
end;

procedure TFormFontTests.Grid_CellsHaveTheColor;
begin
  var Grid := TGrid.Create(FForm);
  Grid.Parent := FForm;
  var Before := Grid.Colors.FontColor;
  FForm.Font.Color := clNavy;
  Chk.AreEqual(Integer(clNavy), Integer(Grid.Colors.FontColor));
  FForm.Font.Color := clWindowText;
  Chk.AreEqual(Integer(Before), Integer(Grid.Colors.FontColor), 'the theme''s again');
end;

procedure TFormFontTests.SearchBox_EditHasIt;
begin
  Navy(FForm);
  var Box := TSearchBox.Create(FForm);
  Box.Parent := FForm;
  var Found := False;
  for var I := 0 to Box.ControlCount - 1 do
    if Box.Controls[I] is TEdit then
    begin
      Found := True;
      Chk.AreEqual('Tahoma', TEdit(Box.Controls[I]).Font.Name);
      Chk.AreEqual(-13, TEdit(Box.Controls[I]).Font.Height);
    end;
  Chk.IsTrue(Found);
end;

procedure TFormFontTests.Frame_HasItsOwn;
begin
  var Frame := TFontFrame.Create(FForm);
  Frame.Parent := FForm;
  var Edit := TEdit.Create(Frame);
  Edit.Parent := Frame;
  Frame.Font.Name := 'Consolas';
  Chk.AreEqual('Consolas', Edit.Font.Name, 'no form font is needed');
  Chk.IsTrue(IsStoredProp(Frame, 'Font'));
  Navy(FForm);
  Chk.AreEqual('Consolas', Edit.Font.Name, 'the frame''s goes first');
end;

procedure TFormFontTests.Frame_TakesTheForms;
begin
  Navy(FForm);
  var Frame := TFontFrame.Create(FForm);
  Frame.Parent := FForm;
  var Edit := TEdit.Create(Frame);
  Edit.Parent := Frame;
  HasNavy(Frame, 'the frame');
  HasNavy(Edit, 'on it');
  Chk.IsFalse(IsStoredProp(Frame, 'Font'));
  SetTheme(if IsDarkTheme then ttLight else ttDark);
  HasNavy(Frame, 'another theme');
end;

procedure TFormFontTests.Dialog_ContentHasIt;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    var Edit := TEdit.Create(Dialog);
    Edit.Parent := Dialog.ContentPanel;
    Navy(Dialog);
    HasNavy(Edit, 'through the content panel');
    Chk.AreEqual('Tahoma -13 clNavy normal', Look(Dialog.Font));
  finally
    Dialog.Free;
  end;
end;

procedure TFormFontTests.Designer_ShowsAndSaves;
begin
  var Surface := TFormSurface.Create(nil);
  try
    var Edit := TEdit.Create(Surface);
    Edit.Parent := Surface;
    var Born := Look(Edit.Font);
    Chk.IsFalse(IsStoredProp(Surface, 'Font'));
    var Font := GetObjectProp(Surface, 'Font') as TFont;
    Font.Name := 'Tahoma';
    Font.Height := -13;
    Font.Color := clNavy;
    Chk.IsTrue(IsStoredProp(Surface, 'Font'));
    HasNavy(Edit, 'on the surface');
    var New := TFont.Create;
    try
      New.Assign(Edit.Font);
      Font.Name := 'Segoe UI';
      Surface.Font := New;
      HasNavy(Edit, 'assigned');
    finally
      New.Free;
    end;
    var Fresh := TFormSurface.Create(nil);
    try
      Surface.Font := Fresh.Font;
    finally
      Fresh.Free;
    end;
    Chk.IsFalse(IsStoredProp(Surface, 'Font'), 'given back');
    Chk.AreEqual(Born, Look(Edit.Font));
  finally
    Surface.Free;
  end;
end;

procedure TFormFontTests.Moved_ToAnotherForm;
begin
  Navy(FForm);
  var Other := TForm.CreateNew(nil);
  try
    var Edit := TEdit.Create(nil);
    try
      var Local := TEdit.Create(Other);
      Local.Parent := Other;
      Edit.Parent := FForm;
      HasNavy(Edit, 'here');
      Edit.Parent := Other;
      Chk.AreEqual(Look(Local.Font), Look(Edit.Font), 'there');
    finally
      Edit.Free;
    end;
  finally
    Other.Free;
  end;
end;

initialization
  RegisterFormText(TFormFontForm, Text, 'font.form');
  RegisterTest(TFormFontTests);

end.
