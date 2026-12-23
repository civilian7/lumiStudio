/// <summary>Zooming a picture from the size it is shown at, and the window it opens in (2026-12-23).</summary>
unit ImageBoxTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Math,
  Winapi.Windows,
  Winapi.ActiveX,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ActionTargets,
  Vcl.ImageBox,
  Vcl.Wic;
{$ENDREGION}

type
  TOpenBox = class(TImageBox)
  public
    function Wheel(ALarger: Boolean; AX, AY: Integer): Boolean;
    procedure Press(AX, AY: Integer);
    procedure Key(AKey: Word; AShift: TShiftState = []);
    function Shown: TRect;
    procedure ClickTwice;
  end;

  TImageBoxTests = class(TTestCase)
  strict private
    FForm: TForm;
    FBox: TOpenBox;
    { the zoom bar's buttons from its right end: 0 is the last one }
    procedure PressButton(AFromRight: Integer);
    function OpenedWindow: TForm;
    procedure CheckRect(const AExpected, AActual: TRect; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Wheel_GoesOnFromTheFittedSize;
    procedure Wheel_KeepsThePointUnderTheCursor;
    procedure Keys_StartFromTheFittedSize;
    procedure ZoomOut_StopsAtFit_WhenAsked;
    procedure ZoomOut_GoesBelowFit_ByDefault;
    procedure VeryLargePicture_DoesNotJump;
    procedure StretchedPicture_StartsFitted;
    procedure ActualSize_ShowsPixelForPixel;
    procedure NextPicture_IsFittedAgain;
    procedure ZoomModeSetByCode_Stays;
    procedure ViewCommands_ChangeWhatIsShown;
    procedure Bar_StartsZoomingFromFit;
    procedure Bar_IsUsableWhenNarrow;
    procedure QuickClicksOnTheBar_AreNoDoubleClick;
    procedure Window_ShowsThePicture_AndGoesWithEscape;
    procedure Window_IsOneAndFollowsTheForm;
    procedure DoubleClick_OpensTheWindow_WhenReadOnly;
  end;

implementation

function TOpenBox.Wheel(ALarger: Boolean; AX, AY: Integer): Boolean;
begin
  Result := DoMouseWheel([], if ALarger then WHEEL_DELTA else -WHEEL_DELTA, ClientToScreen(Point(AX, AY)));
end;

procedure TOpenBox.Press(AX, AY: Integer);
begin
  MouseDown(mbLeft, [ssLeft], AX, AY);
  MouseUp(mbLeft, [], AX, AY);
end;

procedure TOpenBox.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

function TOpenBox.Shown: TRect;
begin
  Result := ImageRect;
end;

procedure TOpenBox.ClickTwice;
begin
  DblClick;
end;

function PictureOf(AWidth, AHeight: Integer): TBytes;
begin
  var Bitmap := autofree TBitmap.Create;
  Bitmap.PixelFormat := pf24bit;
  Bitmap.SetSize(AWidth, AHeight);
  Bitmap.Canvas.Brush.Color := clTeal;
  Bitmap.Canvas.FillRect(Rect(0, 0, AWidth, AHeight));
  var Stream := autofree TBytesStream.Create;
  Chk.IsTrue(TWic.SaveToStream(Bitmap, Stream, wfPng, 100), 'the picture is written');
  Result := Copy(Stream.Bytes, 0, Stream.Size);
end;

procedure TImageBoxTests.SetUp;
begin
  inherited;
  CoInitialize(nil);
  FForm := TForm.CreateNew(nil);
  FForm.ClientWidth := 700;
  FForm.ClientHeight := 600;
  FBox := TOpenBox.Create(FForm);
  FBox.Parent := FForm;
  FBox.SetBounds(0, 0, 500, 500);
  FBox.ShowInfo := False;
  FBox.ReadOnly := True;
  { fitted: 500 x 250, a quarter }
  FBox.Data := PictureOf(2000, 1000);
end;

procedure TImageBoxTests.TearDown;
begin
  FreeAndNil(FForm);
  inherited;
end;

procedure TImageBoxTests.CheckRect(const AExpected, AActual: TRect; const AWhat: string);
begin
  Chk.IsTrue((Abs(AExpected.Left - AActual.Left) <= 1) and (Abs(AExpected.Top - AActual.Top) <= 1) and
    (Abs(AExpected.Right - AActual.Right) <= 1) and (Abs(AExpected.Bottom - AActual.Bottom) <= 1),
    Format('%s: (%d,%d)-(%d,%d) for (%d,%d)-(%d,%d)', [AWhat, AActual.Left, AActual.Top, AActual.Right,
      AActual.Bottom, AExpected.Left, AExpected.Top, AExpected.Right, AExpected.Bottom]));
end;

procedure TImageBoxTests.PressButton(AFromRight: Integer);
begin
  { 28 high, 10 above the edge, in the middle; four or five buttons of 26, a track of 122 with 4 on each side }
  var Buttons := if FBox.OpensWindow then 5 else 4;
  var Right := (500 - (Buttons * 26 + 130)) div 2 + Buttons * 26 + 130;
  FBox.Press(Right - AFromRight * 26 - 13, 500 - 10 - 14);
end;

function TImageBoxTests.OpenedWindow: TForm;
begin
  Result := nil;
  for var I := 0 to FForm.ComponentCount - 1 do
    if FForm.Components[I] is TForm then
      Exit(TForm(FForm.Components[I]));
end;

procedure TImageBoxTests.Wheel_GoesOnFromTheFittedSize;
begin
  CheckRect(Rect(0, 125, 500, 375), FBox.Shown, 'fitted');
  Chk.IsTrue(SameValue(0.25, FBox.ShownZoom, 1E-6), 'a quarter');
  Chk.IsTrue(FBox.Wheel(True, 250, 250), 'taken');
  Chk.IsTrue(FBox.DisplayMode = idmZoom, 'zooming');
  Chk.IsTrue(SameValue(0.25 * 1.15, FBox.Zoom, 1E-6), 'one step from a quarter');
  CheckRect(Rect(-37, 106, 538, 394), FBox.Shown, 'around the middle');
end;

procedure TImageBoxTests.Wheel_KeepsThePointUnderTheCursor;
begin
  { a tenth from the left and the top of the picture }
  for var I := 1 to 10 do
    FBox.Wheel(True, 50, 150);
  var Shown := FBox.Shown;
  Chk.IsTrue(Abs((50 - Shown.Left) / Shown.Width - 0.1) < 0.005, 'across');
  Chk.IsTrue(Abs((150 - Shown.Top) / Shown.Height - 0.1) < 0.005, 'down');
end;

procedure TImageBoxTests.Keys_StartFromTheFittedSize;
begin
  FBox.Key(VK_ADD);
  Chk.IsTrue(SameValue(0.3125, FBox.ShownZoom, 1E-6), 'a step larger');
  FBox.Key(VK_SUBTRACT);
  CheckRect(Rect(0, 125, 500, 375), FBox.Shown, 'and back');
end;

procedure TImageBoxTests.ZoomOut_StopsAtFit_WhenAsked;
begin
  FBox.ZoomOutToFit := True;
  FBox.ZoomOut;
  Chk.IsTrue(FBox.DisplayMode = idmProportional, 'fitted stays fitted');
  FBox.ZoomIn;
  FBox.ZoomIn;
  FBox.ZoomOut;
  Chk.IsTrue(FBox.DisplayMode = idmZoom, 'still larger');
  FBox.ZoomOut;
  Chk.IsTrue(FBox.DisplayMode = idmProportional, 'fitted again');
  FBox.Wheel(True, 10, 10);
  FBox.Wheel(False, 400, 400);
  Chk.IsTrue(FBox.DisplayMode = idmProportional, 'by the wheel too');
  CheckRect(Rect(0, 125, 500, 375), FBox.Shown, 'in its place');
end;

procedure TImageBoxTests.ZoomOut_GoesBelowFit_ByDefault;
begin
  FBox.ZoomOut;
  Chk.IsTrue(SameValue(0.2, FBox.ShownZoom, 1E-6), 'smaller than its place');
  FBox.Fit;
  Chk.IsTrue(SameValue(0.25, FBox.ShownZoom, 1E-6), 'fitted by code');
end;

{ fitted, it is already smaller than the smallest zoom }
procedure TImageBoxTests.VeryLargePicture_DoesNotJump;
begin
  FBox.SetBounds(0, 0, 100, 100);
  FBox.Data := PictureOf(4000, 400);
  FBox.ZoomIn;
  Chk.IsTrue(SameValue(0.025 * 1.25, FBox.ShownZoom, 1E-6), 'one step');
  FBox.ZoomOut;
  FBox.ZoomOut;
  Chk.IsTrue(SameValue(0.025, FBox.ShownZoom, 1E-6), 'no smaller than fitted');
end;

procedure TImageBoxTests.StretchedPicture_StartsFitted;
begin
  FBox.DisplayMode := idmStretch;
  FBox.ZoomIn;
  Chk.IsTrue(SameValue(0.3125, FBox.ShownZoom, 1E-6), 'from the fitted size');
end;

procedure TImageBoxTests.ActualSize_ShowsPixelForPixel;
begin
  FBox.ActualSize;
  CheckRect(Rect(-750, -250, 1250, 750), FBox.Shown, 'the middle in the middle');
  FBox.Fit;
  FBox.Key(Ord('0'), [ssCtrl]);
  Chk.IsTrue(SameValue(1, FBox.ShownZoom, 1E-6), 'Ctrl+0');
end;

procedure TImageBoxTests.NextPicture_IsFittedAgain;
begin
  FBox.ZoomIn;
  FBox.Data := PictureOf(1000, 1000);
  Chk.IsTrue(FBox.DisplayMode = idmProportional, 'as it was before zooming');
  CheckRect(Rect(0, 0, 500, 500), FBox.Shown, 'the next picture');
end;

procedure TImageBoxTests.ZoomModeSetByCode_Stays;
begin
  FBox.DisplayMode := idmZoom;
  FBox.ZoomIn;
  FBox.Data := PictureOf(1000, 1000);
  Chk.IsTrue(FBox.DisplayMode = idmZoom, 'the mode the program set');
  Chk.IsTrue(SameValue(1, FBox.ShownZoom, 1E-6), 'at its own size');
end;

procedure TImageBoxTests.ViewCommands_ChangeWhatIsShown;
begin
  FBox.ExecuteView(vwZoomIn);
  Chk.IsTrue(SameValue(0.3125, FBox.ShownZoom, 1E-6), 'larger');
  FBox.ExecuteView(vwZoomReset);
  Chk.IsTrue(SameValue(1, FBox.ShownZoom, 1E-6), 'its own size');
  FBox.ExecuteView(vwZoomFit);
  Chk.IsTrue(SameValue(0.25, FBox.ShownZoom, 1E-6), 'fitted');
end;

procedure TImageBoxTests.Bar_StartsZoomingFromFit;
begin
  FBox.ShowZoomBar := True;
  PressButton(2);
  Chk.IsTrue(SameValue(0.3125, FBox.ShownZoom, 1E-6), 'the plus');
  PressButton(0);
  Chk.IsTrue(SameValue(1, FBox.ShownZoom, 1E-6), '1:1');
  PressButton(1);
  Chk.IsTrue(FBox.DisplayMode = idmProportional, 'fit');
end;

procedure TImageBoxTests.Bar_IsUsableWhenNarrow;
begin
  FBox.SetBounds(0, 0, 150, 500);
  FBox.ShowZoomBar := True;
  { no track: four buttons in the middle, the plus is the second }
  FBox.Press((150 - 104) div 2 + 26 + 13, 500 - 24);
  Chk.IsTrue(SameValue(0.075 * 1.25, FBox.ShownZoom, 1E-6), 'the plus');
end;

procedure TImageBoxTests.QuickClicksOnTheBar_AreNoDoubleClick;
begin
  FBox.ShowZoomBar := True;
  FBox.OpensWindow := True;
  PressButton(3);
  FBox.ClickTwice;
  Chk.IsTrue(OpenedWindow = nil, 'on the plus');
end;

procedure TImageBoxTests.Window_ShowsThePicture_AndGoesWithEscape;
begin
  FBox.WindowCaption := 'receipt.jpg';
  FBox.OpenInWindow;
  var Window := OpenedWindow;
  Chk.IsTrue(Window <> nil, 'opened');
  Chk.IsTrue(Window.Visible, 'shown');
  Chk.AreEqual('receipt.jpg', Window.Caption, 'its title');
  Chk.AreEqual(1, Window.ControlCount, 'one control');
  var Box := Window.Controls[0] as TImageBox;
  Chk.AreEqual(2000, Box.ImageWidth, 'the picture');
  Chk.IsTrue(Box.ShownZoom > 0.25, 'larger than in the form');
  PostMessage(Window.Handle, WM_KEYDOWN, VK_ESCAPE, 0);
  for var I := 1 to 20 do
  begin
    Application.ProcessMessages;
    Sleep(5);
  end;
  Chk.IsTrue(OpenedWindow = nil, 'closed and freed');
  FBox.OpenInWindow;
  Chk.IsTrue(OpenedWindow <> nil, 'opens again');
end;

procedure TImageBoxTests.Window_IsOneAndFollowsTheForm;
begin
  FBox.OpenInWindow;
  var First := OpenedWindow;
  FBox.Data := PictureOf(300, 200);
  FBox.OpenInWindow;
  Chk.IsTrue(OpenedWindow = First, 'the same window');
  Chk.AreEqual(300, (First.Controls[0] as TImageBox).ImageWidth, 'the picture of now');
  { the box goes first, then the form with the window }
  FreeAndNil(FBox);
  Chk.IsTrue(First.Visible, 'the window does not need the box');
  FBox := TOpenBox.Create(FForm);
  FBox.OpenInWindow;
  Chk.IsTrue(OpenedWindow = First, 'nothing to show opens nothing');
end;

procedure TImageBoxTests.DoubleClick_OpensTheWindow_WhenReadOnly;
begin
  FBox.Press(250, 250);
  FBox.ClickTwice;
  Chk.IsTrue(OpenedWindow = nil, 'not asked for');
  FBox.OpensWindow := True;
  FBox.ClickTwice;
  Chk.IsTrue(OpenedWindow <> nil, 'opened');
end;

initialization
  RegisterTest(TImageBoxTests);

end.
