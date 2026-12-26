/// <summary>The icons of Windows' icon fonts by name, and as icons of the registry.</summary>
unit SystemIconsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Direct2D,
  Vcl.Svg,
  Vcl.SystemIcons;
{$ENDREGION}

type
  TSystemIconsTests = class(TTestCase)
  published
    procedure Names_HaveCodes;
    procedure CodesOfFourDigits_ComeAfterTheNames;
    procedure Registry_DrawsTheOutline;
    procedure Outline_IsTheRightWayUp;
    procedure UnknownNames_AreNoIcons;
  end;

implementation

procedure TSystemIconsTests.Names_HaveCodes;
begin
  Chk.AreEqual($E74E, TSystemIcons.CodeOf('Save'), 'Save');
  Chk.AreEqual($E74E, TSystemIcons.CodeOf('save'), 'in lower case');
  Chk.AreEqual(#$E74E, TSystemIcons.Text('Save'), 'as text');
  Chk.AreEqual('', TSystemIcons.Text('NoSuchIcon'), 'none');
  Chk.IsTrue(Length(TSystemIcons.Names) > 1300, 'the list');
  for var IconName in TSystemIcons.Names do
  begin
    Chk.AreEqual(Trim(IconName), IconName, 'no spaces: ' + IconName);
  end;
end;

procedure TSystemIconsTests.CodesOfFourDigits_ComeAfterTheNames;
begin
  Chk.AreEqual($E713, TSystemIcons.CodeOf('E713'), 'a code');
  Chk.IsTrue(TSystemIcons.CodeOf('Cafe') <> $CAFE, 'Cafe is a name');
  Chk.IsTrue(TSystemIcons.CodeOf('Cafe') <> 0, 'and one there is');
end;

{ the pixels an icon inks in the part of a 32 x 32 square }
function Inked(const AIconName: string; ATop, ABottom: Integer): Integer;
begin
  Result := 0;
  var Canvas := autofree TD2DBitmapCanvas.Create(32, 32);
  if not Canvas.BeginDraw then
  begin
    Exit(-1);
  end;

  Canvas.Clear(clWhite);
  TSvgIconRegistry.Draw(AIconName, Canvas, 0, 0, 32, clBlack);
  Canvas.EndDraw;
  for var Y := ATop to ABottom - 1 do
  begin
    for var X := 0 to 31 do
    begin
      if Canvas.SnapshotPixel(X, Y) and $FF < 128 then
      begin
        Inc(Result);
      end;
    end;
  end;
end;

procedure TSystemIconsTests.Registry_DrawsTheOutline;
begin
  Chk.IsTrue(TSvgIconRegistry.Contains('segoe:Save'), 'the registry has it');
  var Ink := Inked('segoe:Save', 0, 32);
  Chk.IsTrue((Ink > 40) and (Ink < 700), Format('an outline, not a box: %d pixels', [Ink]));
end;

procedure TSystemIconsTests.Outline_IsTheRightWayUp;
begin
  var DownTop := Inked('segoe:Download', 0, 16);
  var DownBottom := Inked('segoe:Download', 16, 32);
  Chk.IsTrue(DownBottom > DownTop, Format('Download has its tray below: %d over %d', [DownTop, DownBottom]));
end;

procedure TSystemIconsTests.UnknownNames_AreNoIcons;
begin
  Chk.IsFalse(TSvgIconRegistry.Contains('segoe:NoSuchIcon'), 'no such name');
  Chk.IsFalse(TSvgIconRegistry.Contains('segoe:0041'), 'a code the font has no glyph for, or a letter it does not draw');
  Chk.IsFalse(TSvgIconRegistry.Contains('NoSuchIcon'), 'no prefix');
end;

initialization
  RegisterTest(TSystemIconsTests);

end.
