/// <summary>Form.Color and TFrame.Color: what is set is painted, and nothing changes where it was not set.</summary>
unit FormColorTests;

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
  Vcl.Base.Forms,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Frame,
  Vcl.Panel,
  Vcl.Edit,
  Vcl.Styles,
  Vcl.Themes,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.FormFile.Surface;
{$ENDREGION}

type
  TFormColorTests = class(TTestCase)
  private
    FForm: TForm;
    FTheme: string;
    { the color at a point of the form as it is painted }
    function Shown(AForm: TWinForm; X, Y: Integer): TColor;
    procedure SameColor(AWanted, AShown: TColor; const AWhat: string = '');
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Unset_IsWhatIsPainted;
    procedure Set_IsPaintedAndRead;
    procedure Set_ThroughAnyClass;
    procedure Set_StaysWhenTheThemeChanges;
    procedure ColorScheme_ChangesOnlyWhatFollowsIt;
    procedure Set_ToWhatWasShown_StaysToo;
    procedure SystemColor_IsTheThemes;
    procedure Default_GivesItBack;
    procedure OwnStyle_TheLaterOneHolds;
    procedure Children_WithParentColor;
    procedure Children_Others_StayAsTheyWere;
    procedure Dialog_PaintsIt;
    procedure Dialog_KeepsItWhenTheThemeChanges;
    procedure Frameless_PaintsIt;
    procedure InsideAnotherForm;
    procedure MdiChild_PaintsIt;
    procedure Frame_LetsTheFormThrough;
    procedure Frame_PaintsIt;
    procedure Frame_StaysWhenTheThemeChanges;
    procedure Frame_TakesTheParents;
    procedure FormFile_WritesOnlyWhatWasSet;
    procedure FormFile_SetsIt;
    procedure Designer_ShowsIt;
  end;

implementation

type
  TColorForm = class(TForm)
  end;

  { ParentColor is protected in both, as a class of your own would use it }
  TFormAccess = class(TForm);
  TFrameAccess = class(TFrame);

procedure TFormColorTests.SetUp;
begin
  InitTheme;
  FTheme := ThemeName;
  SetTheme(ttLight);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 300, 200);
end;

procedure TFormColorTests.TearDown;
begin
  FForm.Free;
  if ThemeName <> FTheme then
    SetThemeByName(FTheme);
end;

function TFormColorTests.Shown(AForm: TWinForm; X, Y: Integer): TColor;
begin
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(AForm.Width, AForm.Height);
    AForm.HandleNeeded;
    AForm.PaintTo(Picture.Canvas, 0, 0);
    Result := Picture.Canvas.Pixels[X, Y];
  finally
    Picture.Free;
  end;
end;

procedure TFormColorTests.SameColor(AWanted, AShown: TColor; const AWhat: string);
begin
  Chk.AreEqual(IntToHex(ColorToRGB(AWanted) and $FFFFFF, 6), IntToHex(ColorToRGB(AShown) and $FFFFFF, 6), AWhat);
end;

procedure TFormColorTests.Unset_IsWhatIsPainted;
begin
  for var Kind in [ttLight, ttDark] do
  begin
    SetTheme(Kind);
    SameColor(Shown(FForm, 100, 100), FForm.Color, ThemeName);
  end;
end;

procedure TFormColorTests.Set_IsPaintedAndRead;
begin
  FForm.Color := clYellow;
  Chk.AreEqual(Integer(clYellow), Integer(FForm.Color));
  SameColor(clYellow, Shown(FForm, 100, 100));
  FForm.Color := clWhite;
  SameColor(clWhite, Shown(FForm, 100, 100));
end;

procedure TFormColorTests.Set_ThroughAnyClass;
begin
  TWinForm(FForm).Color := clYellow;
  SameColor(clYellow, Shown(FForm, 100, 100), 'TWinForm');
  TWinControl(FForm).Color := clLime;
  SameColor(clLime, Shown(FForm, 100, 100), 'TWinControl');
  Chk.AreEqual(Integer(clLime), Integer(TCustomForm(FForm).Color));
end;

procedure TFormColorTests.Set_StaysWhenTheThemeChanges;
begin
  FForm.Color := clYellow;
  SetTheme(ttDark);
  SameColor(clYellow, Shown(FForm, 100, 100), 'dark');
  SetTheme(ttLight);
  SameColor(clYellow, Shown(FForm, 100, 100), 'light');
end;

{ an application is made dark with the color scheme: the style sheets and the theme change together }
procedure TFormColorTests.ColorScheme_ChangesOnlyWhatFollowsIt;
begin
  var Before := Vcl.Base.Forms.Application.ColorScheme;
  try
    Vcl.Base.Forms.Application.ColorScheme := csLight;
    var Light := FForm.Color;
    Vcl.Base.Forms.Application.ColorScheme := csDark;
    var Dark := FForm.Color;
    Chk.IsTrue(Dark <> Light, 'a form without a color follows');
    SameColor(Dark, Shown(FForm, 100, 100), 'not set');
    FForm.Color := clBtnFace;
    SameColor(Dark, Shown(FForm, 100, 100), 'clBtnFace is what a form has');
    FForm.Color := clYellow;
    Vcl.Base.Forms.Application.ColorScheme := csLight;
    SameColor(clYellow, Shown(FForm, 100, 100), 'set');
    FForm.Color := clBtnFace;
    SameColor(Light, Shown(FForm, 100, 100), 'clBtnFace, light');
  finally
    Vcl.Base.Forms.Application.ColorScheme := Before;
  end;
end;

{ the color it had anyway: set is set }
procedure TFormColorTests.Set_ToWhatWasShown_StaysToo;
begin
  var Before := FForm.Color;
  FForm.Color := Before;
  SetTheme(ttDark);
  SameColor(Before, Shown(FForm, 100, 100));
end;

procedure TFormColorTests.SystemColor_IsTheThemes;
begin
  FForm.Color := clWindow;
  Chk.AreEqual(Integer(clWindow), Integer(FForm.Color), 'read as set');
  for var Kind in [ttLight, ttDark] do
  begin
    SetTheme(Kind);
    SameColor(Theme('bg'), Shown(FForm, 100, 100), ThemeName);
  end;
  FForm.Color := clBtnFace;
  for var Kind in [ttLight, ttDark] do
  begin
    SetTheme(Kind);
    SameColor(Theme('panel.bg'), Shown(FForm, 100, 100), ThemeName);
  end;
end;

procedure TFormColorTests.Default_GivesItBack;
begin
  var Before := FForm.Color;
  FForm.Color := clYellow;
  FForm.Color := clDefault;
  SameColor(Before, FForm.Color);
  SameColor(Before, Shown(FForm, 100, 100));
  Chk.IsFalse(IsStoredProp(FForm, 'Color'));
end;

procedure TFormColorTests.OwnStyle_TheLaterOneHolds;
begin
  FForm.Style := 'background-color: #ffeecc';
  SameColor($CCEEFF, FForm.Color, 'the style''s');
  FForm.Color := clYellow;
  SameColor(clYellow, Shown(FForm, 100, 100), 'the color after it');
  FForm.Color := clDefault;
  SameColor($CCEEFF, Shown(FForm, 100, 100), 'given back');
  FForm.Color := clYellow;
  FForm.Style := 'background-color: #00ff00';
  SameColor(clLime, Shown(FForm, 100, 100), 'the style after it');
  FForm.Style := '';
  SameColor(clYellow, Shown(FForm, 100, 100), 'without the style');
end;

procedure TFormColorTests.Children_WithParentColor;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.ParentColor := True;
  FForm.Color := clYellow;
  SameColor(clYellow, Panel.Color);
  FForm.Color := clBtnFace;
  SameColor(Theme('panel.bg'), Panel.Color, 'a system color as it is painted');
  SetTheme(ttDark);
  FForm.HandleNeeded;
  SameColor(Shown(FForm, 250, 150), Panel.Color, 'the other theme');
  FForm.Color := clDefault;
  SameColor(FForm.Color, Panel.Color, 'given back');
  Chk.IsTrue(Panel.ParentColor);
end;

procedure TFormColorTests.Children_Others_StayAsTheyWere;
begin
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  var Edit := TEdit.Create(FForm);
  Edit.Parent := FForm;
  var Before := [Panel.Color, Edit.Color];
  FForm.Color := clYellow;
  Chk.AreEqual(Integer(Before[0]), Integer(Panel.Color));
  Chk.AreEqual(Integer(Before[1]), Integer(Edit.Color));
end;

procedure TFormColorTests.Dialog_PaintsIt;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    Dialog.Width := 300;
    Dialog.Height := 200;
    SameColor(Shown(Dialog, 100, 100), Dialog.ContentPanel.Color, 'not set');
    Dialog.Color := clYellow;
    SameColor(clYellow, Shown(Dialog, 100, 100));
    SameColor(clYellow, Shown(Dialog, 1, 100), 'at its edge');
    Dialog.Color := clDefault;
    SameColor(Theme('bg'), Shown(Dialog, 100, 100), 'given back');
  finally
    Dialog.Free;
  end;
end;

procedure TFormColorTests.Dialog_KeepsItWhenTheThemeChanges;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    Dialog.Width := 300;
    Dialog.Height := 200;
    Dialog.Color := clYellow;
    SetTheme(ttDark);
    SameColor(clYellow, Shown(Dialog, 100, 100));
    Dialog.Color := clWindow;
    SameColor(Theme('bg'), Shown(Dialog, 100, 100), 'dark');
    SetTheme(ttLight);
    SameColor(Theme('bg'), Shown(Dialog, 100, 100), 'light');
  finally
    Dialog.Free;
  end;
end;

procedure TFormColorTests.Frameless_PaintsIt;
begin
  var Frameless := TFramelessForm.Create(nil);
  try
    Frameless.Width := 300;
    Frameless.Height := 200;
    Frameless.Color := clYellow;
    SameColor(clYellow, Shown(Frameless, 100, 100));
    var Caption := Shown(Frameless, 100, 5);
    Chk.IsTrue(ColorToRGB(Caption) <> clYellow, 'its caption bar keeps its own');
    SetTheme(ttDark);
    SameColor(clYellow, Shown(Frameless, 100, 100), 'dark');
  finally
    Frameless.Free;
  end;
end;

procedure TFormColorTests.InsideAnotherForm;
begin
  var Inner := TForm.CreateNew(FForm);
  Inner.Embedded := True;
  Inner.Parent := FForm;
  Inner.SetBounds(50, 50, 100, 100);
  Inner.Visible := True;
  FForm.Color := clYellow;
  Inner.Color := clLime;
  SameColor(clLime, Shown(FForm, 100, 100));
  SameColor(clYellow, Shown(FForm, 20, 20));
  TFormAccess(Inner).ParentColor := True;
  SameColor(clYellow, Shown(FForm, 100, 100), 'the parent''s');
  FForm.Color := clRed;
  SameColor(clRed, Shown(FForm, 100, 100), 'and what it becomes');
end;

procedure TFormColorTests.MdiChild_PaintsIt;
begin
  FForm.SetBounds(0, 0, 600, 400);
  Vcl.Base.Forms.Application.SetMainForm(FForm);
  try
    FForm.FormStyle := fsMDIForm;
    FForm.HandleNeeded;
    var Child := TForm.CreateNew(FForm);
    Child.SetBounds(0, 0, 300, 200);
    Child.Color := clYellow;
    Chk.IsNotNull(FForm.MdiClient);
    Child.FormStyle := fsMDIChild;
    Child.Show;
    var Place := Child.MdiFrame;
    Chk.IsNotNull(Place, 'shown as a child');
    SameColor(clYellow, Shown(FForm, Place.Left + 150, Place.Top + 120));
    Child.Color := clLime;
    SameColor(clLime, Shown(FForm, Place.Left + 150, Place.Top + 120), 'while it is open');
    SetTheme(ttDark);
    SameColor(clLime, Shown(FForm, Place.Left + 150, Place.Top + 120), 'dark');
    Child.Free;
  finally
    Vcl.Base.Forms.Application.SetMainForm(nil);
  end;
end;

procedure TFormColorTests.Frame_LetsTheFormThrough;
begin
  var Frame := TFrame.Create(FForm);
  Frame.Parent := FForm;
  Frame.SetBounds(50, 50, 100, 100);
  var Before := FForm.Color;
  SameColor(Before, Shown(FForm, 100, 100));
  SameColor(Before, Frame.Color, 'read as it is seen');
  FForm.Color := clYellow;
  SameColor(clYellow, Shown(FForm, 100, 100));
  SameColor(clYellow, Frame.Color);
  var Panel := TPanel.Create(FForm);
  Panel.Parent := Frame;
  Panel.ParentColor := True;
  SameColor(clYellow, Panel.Color, 'a child of the frame');
  FForm.Color := clLime;
  SameColor(clLime, Panel.Color, 'and later');
end;

procedure TFormColorTests.Frame_PaintsIt;
begin
  var Frame := TFrame.Create(FForm);
  Frame.Parent := FForm;
  Frame.SetBounds(50, 50, 100, 100);
  Frame.Color := clYellow;
  Chk.AreEqual(Integer(clYellow), Integer(Frame.Color));
  SameColor(clYellow, Shown(FForm, 100, 100));
  TWinControl(Frame).Color := clLime;
  SameColor(clLime, Shown(FForm, 100, 100), 'through another class');
  var Panel := TPanel.Create(FForm);
  Panel.Parent := Frame;
  Panel.ParentColor := True;
  SameColor(clLime, Panel.Color);
  Frame.Color := clDefault;
  SameColor(FForm.Color, Shown(FForm, 140, 140), 'given back');
  SameColor(FForm.Color, Panel.Color);
end;

procedure TFormColorTests.Frame_StaysWhenTheThemeChanges;
begin
  var Frame := TFrame.Create(FForm);
  Frame.Parent := FForm;
  Frame.SetBounds(50, 50, 100, 100);
  { the theme's own value, set: it is the frame's now }
  Frame.Color := Theme('bg');
  var Light := Frame.Color;
  SetTheme(ttDark);
  SameColor(Light, Shown(FForm, 100, 100));
  Frame.Color := clWindow;
  SameColor(Theme('bg'), Shown(FForm, 100, 100), 'dark');
  SetTheme(ttLight);
  SameColor(Theme('bg'), Shown(FForm, 100, 100), 'light');
end;

procedure TFormColorTests.Frame_TakesTheParents;
begin
  var Frame := TFrame.Create(FForm);
  Frame.Parent := FForm;
  Frame.Color := clRed;
  TFrameAccess(Frame).ParentColor := True;
  FForm.Color := clYellow;
  SameColor(clYellow, Frame.Color);
  Chk.IsFalse(IsStoredProp(Frame, 'Color'));
  SetTheme(ttDark);
  Chk.IsTrue(TFrameAccess(Frame).ParentColor, 'the theme does not end it');
  SameColor(clYellow, Frame.Color);
end;

procedure TFormColorTests.FormFile_WritesOnlyWhatWasSet;
begin
  Chk.IsFalse(IsStoredProp(FForm, 'Color'), 'a new form');
  SetTheme(ttDark);
  Chk.IsFalse(IsStoredProp(FForm, 'Color'), 'the theme does not set it');
  FForm.Color := clBtnFace;
  Chk.IsTrue(IsStoredProp(FForm, 'Color'), 'set, though it is the class''s first value');
  var Frame := TFrame.Create(FForm);
  Chk.IsFalse(IsStoredProp(Frame, 'Color'), 'a new frame');
  Frame.Color := clYellow;
  Chk.IsTrue(IsStoredProp(Frame, 'Color'));
end;

procedure TFormColorTests.FormFile_SetsIt;
begin
  var Form := TColorForm.CreateNew(nil);
  try
    LoadFormText(Form, 'format 1' + #10 + 'form Host: TColorForm {' + #10 + 'Width = 300' + #10 + 'Height = 200' + #10 +
      'Color = 65535' + #10 + 'Style = "background-color: #00ff00"' + #10 + '}', 'color.form');
    Chk.AreEqual(Integer(clYellow), Integer(Form.Color));
    SameColor(clLime, Shown(Form, 100, 100), 'its own style goes first');
    Form.Style := '';
    SameColor(clYellow, Shown(Form, 100, 100));
    Chk.IsTrue(SaveFormFile(Form).Contains('Color = '), 'saved');
    Form.Color := clDefault;
    Chk.IsFalse(SaveFormFile(Form).Contains(' Color = '), 'not saved');
  finally
    Form.Free;
  end;
end;

procedure TFormColorTests.Designer_ShowsIt;
begin
  var Surface := TFormSurface.Create(nil);
  try
    Chk.IsFalse(IsStoredProp(Surface, 'Color'));
    SetOrdProp(Surface, 'Color', Integer(clYellow));
    Chk.IsTrue(IsStoredProp(Surface, 'Color'));
    Chk.AreEqual(IntToHex($FFFF00, 6), IntToHex(Surface.ComputedStyle.Background.Rgb, 6));
    SetOrdProp(Surface, 'Color', Integer(clDefault));
    Chk.IsFalse(IsStoredProp(Surface, 'Color'));
  finally
    Surface.Free;
  end;
end;

initialization
  RegisterTest(TFormColorTests);

end.
