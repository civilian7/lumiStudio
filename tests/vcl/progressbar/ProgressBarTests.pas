/// <summary>TProgressBar.State, looked at on a bitmap: no window is needed.</summary>
unit ProgressBarTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Themes,
  Vcl.RangeControls;
{$ENDREGION}

type
  TProgressBarTests = class(TTestCase)
  private
    FHost: TForm;
    FBar: TProgressBar;
    { a point of the fill: near the left end, or of the ring's arc a little after its top }
    function FillColorNow: string;
    procedure SameColor(const AExpected: string; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure State_ColorsTheFill;
    procedure State_IsBeforeTheOtherColors;
    procedure State_IsNotStoredByDefault;
  end;

implementation

function ColorName(AColor: TColor): string;
begin
  Result := IntToHex(ColorToRGB(AColor), 6);
end;

procedure TProgressBarTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 400, 200);
  FBar := TProgressBar.Create(FHost);
  FBar.Parent := FHost;
  FBar.AnimateValue := False;
  FBar.SetBounds(0, 0, 200, 60);
  FBar.Position := 60;
  FHost.Show;
end;

procedure TProgressBarTests.TearDown;
begin
  SetTheme(ttLight);
  FreeAndNil(FHost);
end;

function TProgressBarTests.FillColorNow: string;
begin
  var Picture := autofree TBitmap.Create;
  Picture.PixelFormat := pf32bit;
  Picture.SetSize(FBar.Width, FBar.Height);
  FBar.PaintTo(Picture.Canvas, 0, 0);
  Result := if FBar.Kind = pbkRing then ColorName(Picture.Canvas.Pixels[104, 5]) else ColorName(Picture.Canvas.Pixels[34, 30]);
end;

procedure TProgressBarTests.SameColor(const AExpected: string; const AWhat: string);
begin
  Chk.AreEqual(AExpected, FillColorNow, AWhat);
end;

procedure TProgressBarTests.State_ColorsTheFill;
begin
  for var Kind := Low(TProgressBarKind) to High(TProgressBarKind) do
  begin
    FBar.Kind := Kind;
    for var ThemeType in TArray<TThemeType>.Create(ttLight, ttDark) do
    begin
      SetTheme(ThemeType);
      var Where := Format('kind %d, theme %d', [Ord(Kind), Ord(ThemeType)]);
      FBar.State := pbsNormal;
      SameColor(ColorName(Theme('accent')), Where + ': as before');
      FBar.State := pbsError;
      SameColor(ColorName(Theme('status.danger')), Where + ': error');
      FBar.State := pbsPaused;
      SameColor(ColorName(Theme('status.warning')), Where + ': paused');
      Chk.AreNotEqual(ColorName(Theme('status.danger')), ColorName(Theme('status.warning')));
    end;
  end;
end;

procedure TProgressBarTests.State_IsBeforeTheOtherColors;
begin
  FBar.FillColor := clLime;
  SameColor(ColorName(clLime), 'its own color');
  FBar.FillColor2 := clBlue;
  FBar.State := pbsError;
  SameColor(ColorName(Theme('status.danger')), 'an error is seen');
  FBar.State := pbsNormal;
  FBar.FillColor2 := clNone;
  SameColor(ColorName(clLime), 'and its own again');
end;

procedure TProgressBarTests.State_IsNotStoredByDefault;

  function Stored: string;
  begin
    var Binary := autofree TMemoryStream.Create;
    var Text := autofree TStringStream.Create('');
    Binary.WriteComponent(FBar);
    Binary.Position := 0;
    ObjectBinaryToText(Binary, Text);
    Result := Text.DataString;
  end;

begin
  Chk.IsTrue(FBar.State = pbsNormal);
  Chk.IsFalse(Stored.Contains('State'));
  FBar.State := pbsPaused;
  Chk.Contains(Stored, 'State = pbsPaused');
end;

initialization
  RegisterTests([TProgressBarTests]);

end.
