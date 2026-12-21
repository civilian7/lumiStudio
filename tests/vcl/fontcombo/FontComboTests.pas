/// <summary>The font combo box picks from the installed fonts (2026-12-21: pick-only by default) and keeps a name
/// the program puts in that is not installed; the size box takes a typed size.</summary>
unit FontComboTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.ComboBox,
  Vcl.FontComboBox;
{$ENDREGION}

type
  TFontComboTests = class(TTestCase)
  published
    procedure Font_PickOnlyWithTheInstalledFonts;
    procedure Font_KeepsANameNotInstalled;
    procedure Size_TypedAndRead;
    procedure Paired_SizeListFollowsTheFont;
  end;

implementation

procedure TFontComboTests.Font_PickOnlyWithTheInstalledFonts;
begin
  var Combo := TFontComboBox.Create(nil);
  try
    Chk.IsTrue(Combo.Style = cbsDropDownList, 'pick-only');
    Chk.IsTrue(Combo.Count > 0, 'the installed fonts');
  finally
    Combo.Free;
  end;
end;

procedure TFontComboTests.Font_KeepsANameNotInstalled;
begin
  var Combo := TFontComboBox.Create(nil);
  try
    Combo.SelectedFont := 'No Such Font 7';
    Chk.AreEqual('No Such Font 7', Combo.SelectedFont, 'a saved setting''s font from another computer');
  finally
    Combo.Free;
  end;
end;

procedure TFontComboTests.Size_TypedAndRead;
begin
  var Size := TFontSizeComboBox.Create(nil);
  try
    Chk.IsTrue(Size.Style = cbsDropDown, 'a size is typed');
    Size.SelectedSize := 10.5;
    Chk.AreEqual('10.5', Size.Text, 'shown with a point');
    Chk.IsTrue(Abs(Size.SelectedSize - 10.5) < 0.001, 'read back');
  finally
    Size.Free;
  end;
end;

procedure TFontComboTests.Paired_SizeListFollowsTheFont;
begin
  var Combo := TFontComboBox.Create(nil);
  var Size := TFontSizeComboBox.Create(nil);
  try
    Combo.SelectedFont := 'Arial';
    Combo.SizeComboBox := Size;
    Chk.AreEqual('Arial', Size.PreviewFontName, 'paired: the size list drawn in the font');
    Combo.SelectedFont := 'Consolas';
    Chk.AreEqual('Consolas', Size.PreviewFontName, 'a font the program puts in');
  finally
    Combo.Free;
    Size.Free;
  end;
end;

initialization
  RegisterTest(TFontComboTests);

end.
