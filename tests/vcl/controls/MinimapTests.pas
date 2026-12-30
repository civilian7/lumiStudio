unit MinimapTests;

{ The editor's minimap: the part in view is told from the rest, and what is selected, found, wrong or unsaved is marked. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Base.Forms,
  Vcl.Base.Controls,
  Vcl.Graphics,
  Vcl.Forms,
  Vcl.Styles,
  Vcl.TextEditor.Types,
  Vcl.TextEditor.Minimap,
  Vcl.TextEditor.CodeEditor;
{$ENDREGION}

type
  TMinimapTests = class(TTestCase)
  private
    FBefore: TColorScheme;
    FForm: TForm;
    FEditor: TCodeEditor;
    { the color on the minimap beside the text of ALine (0-based), or ALeft pixels from the minimap's left side }
    function ColorAt(ALine: Integer; ALeft: Integer = -1): TColor;
    procedure Marked(ALine, ALeft: Integer; AOption: TTextEditorMinimapOption; const AWhat: string);
    procedure Start(AWrapped: Boolean = False);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure View_IsSeen;
    procedure View_DarkerUnderTheMouse;
    procedure View_AsBeforeWhenNotShaded;
    procedure Marks_AreShownAndTurnedOff;
    procedure Marks_WithWordWrap;
  end;

implementation

type
  TEditorAccess = class(TCodeEditor);

function Contrast(AOne, AOther: TColor): Double;

  function Light(AColor: TColor): Double;

    function Part(AValue: Byte): Double;
    begin
      var Value := AValue / 255;
      Result := if Value <= 0.03928 then Value / 12.92 else Power((Value + 0.055) / 1.055, 2.4);
    end;

  begin
    var Value := ColorToRGB(AColor);
    Result := 0.2126 * Part(GetRValue(Value)) + 0.7152 * Part(GetGValue(Value)) + 0.0722 * Part(GetBValue(Value));
  end;

begin
  Result := (Max(Light(AOne), Light(AOther)) + 0.05) / (Min(Light(AOne), Light(AOther)) + 0.05);
end;

function At(AChar, ALine: Integer): TTextEditorTextPosition;
begin
  Result.Char := AChar;
  Result.Line := ALine;
end;

procedure TMinimapTests.SetUp;
begin
  FBefore := Vcl.Base.Forms.Application.ColorScheme;
  Vcl.Base.Forms.Application.ColorScheme := csLight;
  Start;
end;

procedure TMinimapTests.TearDown;
begin
  FForm.Free;
  Vcl.Base.Forms.Application.ColorScheme := FBefore;
end;

procedure TMinimapTests.Start(AWrapped: Boolean);
begin
  FreeAndNil(FForm);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 640, 480);
  FEditor := TCodeEditor.Create(FForm);
  FEditor.Parent := FForm;
  FEditor.Align := alClient;
  var Text := '';
  for var I := 1 to 120 do
    Text := Text + 'word' + IntToStr(I) + ' other' + sLineBreak;
  FEditor.Text := Text;
  FEditor.WordWrapActive := AWrapped;
  FEditor.MinimapVisible := True;
  FForm.HandleNeeded;
  FEditor.HandleNeeded;
end;

function TMinimapTests.ColorAt(ALine, ALeft: Integer): TColor;
begin
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FEditor.Width, FEditor.Height);
    FEditor.PaintTo(Picture.Canvas, 0, 0);
    var RowHeight := FEditor.Minimap.CharHeight;
    var Y := ALine * RowHeight + RowHeight div 2;
    var Right := FEditor.Width - 1;
    while (Right > 0) and (FEditor.MinimapTextLineAt(Right, Y) < 0) do
      Dec(Right);
    { the text is short: the right side has none }
    var X := if ALeft < 0 then Right - 30 else Right - FEditor.Minimap.Width + ALeft + 2;
    Result := Picture.Canvas.Pixels[X, Y];
  finally
    Picture.Free;
  end;
end;

procedure TMinimapTests.View_IsSeen;
begin
  for var Scheme in [csLight, csDark] do
  begin
    Vcl.Base.Forms.Application.ColorScheme := Scheme;
    Start;
    var Ratio := Contrast(ColorAt(5), ColorAt(100));
    { 1.05 and 1.04 before; VS Code has 1.61 and 1.26 }
    Chk.IsTrue(Ratio > 1.2, FloatToStr(Ratio));
  end;
end;

procedure TMinimapTests.View_DarkerUnderTheMouse;
begin
  var Before := ColorAt(5);
  var X := FEditor.Width - 1;
  while (X > 0) and (FEditor.MinimapTextLineAt(X, 200) < 0) do
    Dec(X);
  TEditorAccess(FEditor).MouseMove([], X - 20, 200);
  Chk.IsTrue(Contrast(ColorAt(100), ColorAt(5)) > Contrast(ColorAt(100), Before) + 0.05, 'on it');
  TEditorAccess(FEditor).MouseMove([], 60, 200);
  Chk.AreEqual(IntToHex(Before, 8), IntToHex(ColorAt(5), 8), 'off it');
end;

procedure TMinimapTests.View_AsBeforeWhenNotShaded;
begin
  FEditor.Minimap.Indicator.Shaded := False;
  Chk.IsTrue(Contrast(ColorAt(5), ColorAt(100)) < 1.1, 'faint');
end;

procedure TMinimapTests.Marked(ALine, ALeft: Integer; AOption: TTextEditorMinimapOption; const AWhat: string);
begin
  FEditor.Minimap.Options := [AOption];
  var Shown := ColorAt(ALine, ALeft);
  FEditor.Minimap.Options := [];
  Chk.IsTrue(Shown <> ColorAt(ALine, ALeft), AWhat);
end;

procedure TMinimapTests.Marks_AreShownAndTurnedOff;
begin
  Chk.IsTrue(FEditor.Minimap.Options = TTextEditorMinimap.DEFAULT_OPTIONS, 'on unless told otherwise');
  FEditor.SelectionStartPosition := At(1, 60);
  FEditor.SelectionEndPosition := At(3, 70);
  Marked(65, -1, moShowSelection, 'selection');
  FEditor.AddDiagnostic(80, 0, 4, clRed);
  Marked(80, 3, moShowDiagnostics, 'error');
  FEditor.Lines.LineState[90] := lsModified;
  Marked(90, 0, moShowModifiedLines, 'unsaved line');
  FEditor.Search.Enabled := True;
  FEditor.SearchAll('word101');
  Marked(100, 3, moShowSearchResults, 'found');
end;

{ rows, not lines: the same places, drawn by another way }
procedure TMinimapTests.Marks_WithWordWrap;
begin
  Start(True);
  Marks_AreShownAndTurnedOff;
end;

initialization
  RegisterTest(TMinimapTests);

end.
