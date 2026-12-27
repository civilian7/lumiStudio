/// <summary>Color of the controls that paint a background of their own: what is set is painted, and nothing else changes.</summary>
unit ControlColorTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Base.Forms,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.ScrollBox,
  Vcl.CheckControls,
  Vcl.RadioGroup,
  Vcl.RangeControls,
  Vcl.PageControl,
  Vcl.StatusBar,
  Vcl.Styles,
  Vcl.Themes;
{$ENDREGION}

type
  TCustomControlClass = class of TCustomControl;

  TControlColorTests = class(TTestCase)
  private
    FForm: TForm;
    FBefore: TColorScheme;
    FControl: TCustomControl;
    procedure NewControl(AClass: TCustomControlClass);
    function Shown: TColor;
    procedure Scheme(AScheme: TColorScheme);
    procedure SameColor(AWanted, AShown: TColor; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Set_IsPainted;
    procedure Set_StaysWhenTheSchemeChanges;
    procedure Set_IsPaintedWhenDisabled;
    procedure Default_GivesItBack;
    procedure ButtonFace_IsTheThemes;
    procedure Window_IsWhatAFieldHas;
    procedure StyleSheet_GoesOverIt;
    procedure Children_WithParentColor;
    procedure Sheet_TakesThePageControls;
    procedure Sheet_WithTheThemesColorFollows;
  end;

implementation

type
  TControlAccess = class(TCustomControl);

const
  Classes: array[0..10] of TCustomControlClass = (TEdit, TMemo, TListBox, TListView, TScrollBox, TCheckBox, TRadioButton,
    TGroupBox, TRadioGroup, TProgressBar, TStatusBar);

procedure TControlColorTests.SetUp;
begin
  FBefore := Vcl.Base.Forms.Application.ColorScheme;
  Scheme(csLight);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
end;

procedure TControlColorTests.TearDown;
begin
  FForm.Free;
  Scheme(FBefore);
end;

procedure TControlColorTests.Scheme(AScheme: TColorScheme);
begin
  Vcl.Base.Forms.Application.ColorScheme := AScheme;
end;

procedure TControlColorTests.NewControl(AClass: TCustomControlClass);
begin
  FControl.Free;
  FControl := AClass.Create(FForm);
  FControl.Parent := FForm;
  FControl.Align := alNone;
  FControl.SetBounds(20, 20, 200, 60);
end;

{ inside the control, away from its border, its caption and its items }
function TControlColorTests.Shown: TColor;
begin
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FForm.Width, FForm.Height);
    FForm.HandleNeeded;
    FForm.PaintTo(Picture.Canvas, 0, 0);
    Result := Picture.Canvas.Pixels[FControl.Left + FControl.Width - 40, FControl.Top + FControl.Height div 2 + 2];
  finally
    Picture.Free;
  end;
end;

procedure TControlColorTests.SameColor(AWanted, AShown: TColor; const AWhat: string);
begin
  Chk.AreEqual(IntToHex(ColorToRGB(AWanted) and $FFFFFF, 6), IntToHex(ColorToRGB(AShown) and $FFFFFF, 6),
    string(FControl.ClassName) + ' ' + AWhat);
end;

procedure TControlColorTests.Set_IsPainted;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clYellow;
    SameColor(clYellow, Shown, 'before it is shown');
    TControlAccess(FControl).Color := clAqua;
    SameColor(clAqua, Shown, 'changed');
  end;
end;

procedure TControlColorTests.Set_StaysWhenTheSchemeChanges;
begin
  for var ControlClass in Classes do
  begin
    Scheme(csLight);
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clYellow;
    Scheme(csDark);
    SameColor(clYellow, Shown, 'dark');
  end;
end;

procedure TControlColorTests.Set_IsPaintedWhenDisabled;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clYellow;
    FControl.Enabled := False;
    SameColor(clYellow, Shown, 'disabled');
  end;
end;

procedure TControlColorTests.Default_GivesItBack;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    var Before := Shown;
    TControlAccess(FControl).Color := clYellow;
    TControlAccess(FControl).Color := clDefault;
    SameColor(Before, Shown, 'clDefault');
    TControlAccess(FControl).Color := clYellow;
    TControlAccess(FControl).Color := clNone;
    SameColor(Before, Shown, 'clNone');
  end;
end;

procedure TControlColorTests.ButtonFace_IsTheThemes;
begin
  for var ControlClass in Classes do
  begin
    Scheme(csLight);
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clBtnFace;
    SameColor(Theme('panel.bg'), Shown, 'light');
    Scheme(csDark);
    SameColor(Theme('panel.bg'), Shown, 'dark');
  end;
end;

{ clWindow is what a Delphi form file says for a field nobody gave a color: the same as nothing }
procedure TControlColorTests.Window_IsWhatAFieldHas;
begin
  for var ControlClass in [TCustomControlClass(TEdit), TMemo, TListBox, TListView] do
    for var Enabled in [True, False] do
    begin
      Scheme(csLight);
      NewControl(ControlClass);
      FControl.Enabled := Enabled;
      var Light := Shown;
      Scheme(csDark);
      var Dark := Shown;
      TControlAccess(FControl).Color := clWindow;
      SameColor(Dark, Shown, 'dark');
      Scheme(csLight);
      SameColor(Light, Shown, 'light');
    end;
end;

procedure TControlColorTests.StyleSheet_GoesOverIt;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    FControl.Style := 'background-color: #00ff00';
    var Styled := Shown;
    TControlAccess(FControl).Color := clYellow;
    SameColor(Styled, Shown, 'the style is there');
  end;
end;

procedure TControlColorTests.Children_WithParentColor;
begin
  for var ControlClass in [TCustomControlClass(TGroupBox), TScrollBox] do
  begin
    NewControl(ControlClass);
    var Child := TGroupBox.Create(FForm);
    Child.Parent := FControl;
    TControlAccess(TCustomControl(Child)).ParentColor := True;
    TControlAccess(FControl).Color := clYellow;
    Chk.AreEqual(Integer(clYellow), Integer(TControlAccess(TCustomControl(Child)).Color), string(FControl.ClassName));
    TControlAccess(FControl).Color := clBtnFace;
    SameColor(Theme('panel.bg'), TControlAccess(TCustomControl(Child)).Color, 'the color that is painted');
  end;
end;

procedure TControlColorTests.Sheet_TakesThePageControls;
begin
  NewControl(TPageControl);
  FControl.Height := 200;
  var Pages := TPageControl(FControl);
  var Sheet := TPageControl(FControl).AddTab('One');
  Pages.ActivePage := Sheet;
  var Before := Shown;
  TControlAccess(FControl).Color := clYellow;
  SameColor(clYellow, Shown, 'the page control''s');
  TControlAccess(TCustomControl(Sheet)).Color := clAqua;
  SameColor(clAqua, Shown, 'the sheet''s own');
  Scheme(csDark);
  SameColor(clAqua, Shown, 'dark');
  Scheme(csLight);
  TControlAccess(TCustomControl(Sheet)).Color := clDefault;
  SameColor(clYellow, Shown, 'the page control''s again');
  TControlAccess(FControl).Color := clDefault;
  SameColor(Before, Shown, 'nobody''s');
end;

procedure TControlColorTests.Sheet_WithTheThemesColorFollows;
begin
  NewControl(TPageControl);
  FControl.Height := 200;
  var Sheet := TPageControl(FControl).AddTab('One');
  TPageControl(FControl).ActivePage := Sheet;
  Scheme(csDark);
  var Dark := Shown;
  Scheme(csLight);
  TControlAccess(TCustomControl(Sheet)).Color := Theme('bg');
  Scheme(csDark);
  SameColor(Dark, Shown, 'dark');
end;

initialization
  RegisterTest(TControlColorTests);

end.
