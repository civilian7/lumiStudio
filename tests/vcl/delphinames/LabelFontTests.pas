/// <summary>Font.Color of a label is the color of its text; a label nobody gave a color has the theme's.</summary>
unit LabelFontTests;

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
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.DataControls,
  Vcl.Styles,
  Vcl.Themes;
{$ENDREGION}

type
  TLabelFontTests = class(TTestCase)
  private
    FForm: TForm;
    FLabel: TLabel;
    FBefore: TColorScheme;
    { the color farthest from the background: the middle of a letter's stem }
    function Ink(ALabel: TCustomLabel): TColor;
    procedure InkIs(AWanted: TColor; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Set_IsTheTextsColor;
    procedure Set_StaysWhenTheThemeChanges;
    procedure Set_GoesOverTheStyleSheet;
    procedure OwnStyle_TheLaterOneHolds;
    procedure Html_HasIt;
    procedure DataText_HasIt;
    procedure Disabled_IsDimmed;
    procedure Default_IsTheThemes;
    procedure Default_IsGivenBack;
    procedure Assigned_DefaultLeavesTheTheme;
    procedure Assigned_ColorComesAlong;
    procedure ParentFont_LeavesTheTheme;
    procedure TextColor_TheLaterOneHolds;
    procedure Size_LeavesTextColor;
  end;

implementation

type
  TDataTextAccess = class(TDBText);

procedure TLabelFontTests.SetUp;
begin
  FBefore := Vcl.Base.Forms.Application.ColorScheme;
  Vcl.Base.Forms.Application.ColorScheme := csLight;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 200);
  FLabel := TLabel.Create(FForm);
  FLabel.Parent := FForm;
  FLabel.AutoSize := False;
  FLabel.SetBounds(10, 40, 200, 40);
  FLabel.Font.Size := 24;
  FLabel.Caption := 'IIIIII';
end;

procedure TLabelFontTests.TearDown;
begin
  FForm.Free;
  SetAppStyleText('', 'app.css');
  Vcl.Base.Forms.Application.ColorScheme := FBefore;
end;

function TLabelFontTests.Ink(ALabel: TCustomLabel): TColor;
begin
  Result := clNone;
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FForm.Width, FForm.Height);
    FForm.HandleNeeded;
    FForm.PaintTo(Picture.Canvas, 0, 0);
    var Back := ColorToRGB(Picture.Canvas.Pixels[ALabel.Left + ALabel.Width - 2, ALabel.Top + 2]);
    var Farthest := -1;
    for var Y := ALabel.Top + 12 to ALabel.Top + 28 do
      for var X := ALabel.Left to ALabel.Left + ALabel.Width - 1 do
      begin
        var Point := ColorToRGB(Picture.Canvas.Pixels[X, Y]);
        var Far := Abs((Point and $FF) - (Back and $FF)) + Abs(((Point shr 8) and $FF) - ((Back shr 8) and $FF)) +
          Abs(((Point shr 16) and $FF) - ((Back shr 16) and $FF));
        if Far > Farthest then
        begin
          Farthest := Far;
          Result := Point;
        end;
      end;
  finally
    Picture.Free;
  end;
end;

procedure TLabelFontTests.InkIs(AWanted: TColor; const AWhat: string);
begin
  var Shown := ColorToRGB(Ink(FLabel));
  var Wanted := ColorToRGB(AWanted);
  for var Shift in [0, 8, 16] do
    Chk.IsTrue(Abs(((Shown shr Shift) and $FF) - ((Wanted shr Shift) and $FF)) < 24,
      Format('%s: %.6x, not %.6x', [AWhat, Shown, Wanted]));
end;

procedure TLabelFontTests.Set_IsTheTextsColor;
begin
  FLabel.Font.Color := clRed;
  InkIs(clRed, 'red');
  FLabel.Font.Color := clBlue;
  InkIs(clBlue, 'blue');
end;

procedure TLabelFontTests.Set_StaysWhenTheThemeChanges;
begin
  FLabel.Font.Color := clRed;
  SetTheme(ttDark);
  InkIs(clRed, 'dark');
  FLabel.Font.Size := 20;
  InkIs(clRed, 'another size');
end;

procedure TLabelFontTests.Set_GoesOverTheStyleSheet;
begin
  SetAppStyleText('Label { color: #00ff00 }', 'app.css');
  InkIs(clLime, 'the style sheet');
  FLabel.Font.Color := clRed;
  InkIs(clRed, 'the font');
  FLabel.TextColor := clBlue;
  InkIs(clBlue, 'TextColor');
end;

procedure TLabelFontTests.OwnStyle_TheLaterOneHolds;
begin
  FLabel.Font.Color := clRed;
  FLabel.Style := 'color: #0000ff';
  InkIs(clBlue, 'the style after the font');
  FLabel.TextColor := clRed;
  InkIs(clRed, 'TextColor after the style');
  FLabel.TextColor := clNone;
  InkIs(clBlue, 'given back');
  FLabel.Font.Color := clLime;
  InkIs(clLime, 'the font after the style');
  FLabel.Font.Color := clWindowText;
  InkIs(clBlue, 'clWindowText');
end;

procedure TLabelFontTests.Html_HasIt;
begin
  FLabel.UseHtml := True;
  FLabel.Caption := '<b>IIIIII</b>';
  FLabel.Font.Color := clRed;
  InkIs(clRed, 'html');
end;

procedure TLabelFontTests.DataText_HasIt;
begin
  FLabel.Visible := False;
  var Data := TDBText.Create(FForm);
  Data.Parent := FForm;
  TDataTextAccess(Data).AutoSize := False;
  Data.SetBounds(10, 100, 200, 40);
  Data.Font.Size := 24;
  Data.Caption := 'IIIIII';
  Data.Font.Color := clRed;
  Chk.AreEqual(Integer(clRed), Integer(ColorToRGB(Ink(Data))));
end;

procedure TLabelFontTests.Disabled_IsDimmed;
begin
  FLabel.Enabled := False;
  var Dimmed := Ink(FLabel);
  FLabel.Font.Color := clRed;
  Chk.AreEqual(Integer(Dimmed), Integer(Ink(FLabel)));
end;

procedure TLabelFontTests.Default_IsTheThemes;
begin
  InkIs(Theme('text'), 'light');
  FLabel.Font.Color := Theme('text');
  SetTheme(ttDark);
  InkIs(Theme('text'), 'dark');
  FLabel.Font.Size := 20;
  InkIs(Theme('text'), 'another size');
end;

procedure TLabelFontTests.Default_IsGivenBack;
begin
  FLabel.Font.Color := clRed;
  FLabel.Font.Color := clWindowText;
  SetTheme(ttDark);
  InkIs(Theme('text'), 'clWindowText');
end;

procedure TLabelFontTests.Assigned_DefaultLeavesTheTheme;
begin
  var Plain := TFont.Create;
  try
    Plain.Size := 24;
    FLabel.Font.Assign(Plain);
    FLabel.Font := FForm.Font;
    FLabel.Font.Size := 24;
  finally
    Plain.Free;
  end;
  SetTheme(ttDark);
  InkIs(Theme('text'), 'dark');
end;

procedure TLabelFontTests.Assigned_ColorComesAlong;
begin
  var Red := TFont.Create;
  try
    Red.Size := 24;
    Red.Color := clRed;
    FLabel.Font.Assign(Red);
  finally
    Red.Free;
  end;
  InkIs(clRed, 'assigned');
end;

procedure TLabelFontTests.ParentFont_LeavesTheTheme;
begin
  FForm.Font.Size := 24;
  FLabel.Font.Color := clRed;
  FLabel.ParentFont := True;
  InkIs(Theme('text'), 'light');
  SetTheme(ttDark);
  InkIs(Theme('text'), 'dark');
  FLabel.Font.Color := clRed;
  InkIs(clRed, 'set on it');
end;

procedure TLabelFontTests.TextColor_TheLaterOneHolds;
begin
  FLabel.Font.Color := clRed;
  FLabel.TextColor := clBlue;
  InkIs(clBlue, 'TextColor');
  FLabel.Font.Color := clRed;
  InkIs(clRed, 'the same red again');
  Chk.AreEqual(Integer(clNone), Integer(FLabel.TextColor));
end;

procedure TLabelFontTests.Size_LeavesTextColor;
begin
  FLabel.TextColor := clBlue;
  FLabel.Font.Size := 22;
  FLabel.Font.Style := [fsBold];
  InkIs(clBlue, 'TextColor');
end;

initialization
  RegisterTest(TLabelFontTests);

end.
