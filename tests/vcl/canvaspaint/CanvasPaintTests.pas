/// <summary>Drawing with GDI on a control's Canvas: in Paint, mixed with Direct2D, and outside Paint.</summary>
unit CanvasPaintTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  Winapi.D2D1,
  Vcl.Graphics,
  Vcl.CanvasFrame,
  Vcl.Direct2D,
  Vcl.Controls,
  Vcl.Panel,
  Vcl.PaintBox,
  Vcl.ScrollBox,
  Vcl.CheckControls,
  Vcl.Labels,
  Vcl.Themes,
  Vcl.TextEditor,
  Vcl.Forms;
{$ENDREGION}

type
  TPainting = reference to procedure(ACanvas: TCanvas; AWidth, AHeight: Integer);

  TCanvasPaintTests = class(TTestCase)
  private
    FForm: TForm;
    FShot: TBitmap;
    { fills the form with yellow }
    FGround: TCustomWinControl;
    { AControl on a yellow form, at 10, 10 and 40 x 30, as PaintTo draws it }
    procedure Shoot(AControl: TCustomWinControl);
    procedure NewShot(AWidth, AHeight: Integer);
    procedure Place(AControl: TCustomWinControl);
    procedure CheckColor(X, Y: Integer; AColor: TColor; const AWhat: string);
    { the form's window as its last frame left it, in pixels }
    function WindowColor(X, Y: Integer): TColor;
    procedure CheckWindow(X, Y: Integer; AColor: TColor; const AWhat: string);
    procedure ShowForm;
    procedure RunMessages;
    { the frame drawn now }
    procedure DrawFrame;
    procedure BoxPaints(Sender: TObject; ACanvas: TD2DCanvas);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { FillRect in an overridden Paint showed nothing, and said nothing (2026-12-27) }
    procedure CustomControl_Shows;
    procedure GraphicControl_Shows;
    procedure Panel_Shows;
    procedure CustomPanel_Shows;
    procedure PanelOverInherited_Shows;
    procedure GroupBoxOverInherited_Shows;
    procedure ScrollBox_Shows;
    procedure Form_Shows;
    procedure PaintBoxEvent_Shows;
    procedure PaintBoxPicture_HasIt;
    procedure Direct2DAndCanvas_KeepTheirOrder;
    procedure Direct2DCanvasInHand_KeepsTheOrder;
    procedure Handle_TakesWin32Drawing;
    procedure Handle_ReadBeforeDirect2D_StillShows;
    { another device context for a while (Canvas.Handle := DC), and 0: none given again }
    procedure HandleSetToNone_LabelPaintsAgain;
    procedure HandleSetToNone_FormAndPaintBoxPaintAgain;
    procedure HandleSetToNone_InPaint;
    procedure HandleSetToNone_OutsidePaint;
    { the editor drew what came after it at 100% on a display of 150% (lumiZip's issue 1, 2026-12-28) }
    procedure TextEditor_LeavesTheScaleOfTheWindow;
    procedure HandleSetToNone_IsANewOne;
    procedure HandleSetToNone_ControlCanvas;
    procedure HandleSetToNone_Bitmap;
    procedure HandleOfAnother_DrawnOnInPaint;
    procedure HandleLeftThere_TheNextPaintingIsWhole;
    procedure LockedCanvas_Paints;
    procedure Invert_ReadsWhatIsThere;
    procedure Invert_ReadsWhatIsBehind;
    procedure Pixels_ReadTheFrame;
    procedure Text_IsSmoothedOntoWhatIsThere;
    procedure ClipRect_IsTheControl;
    procedure Direct2DClip_Holds;
    procedure GdiClip_IsNotKept;
    procedure Layer_FadesBlack;
    procedure Layer_IsRead;
    procedure Opacity_Fades;
    procedure ParentsGround_AndText;
    procedure CutOffByItsParent_StaysInPlace;
    procedure MuchLargerThanTheWindow_StaysInPlace;
    procedure ObjectsOfTheCallers_AreGoneAfterwards;
    procedure PaintingThatFails_LeavesTheNextOneWhole;
    procedure Paintings_DoNotLeak;
    { one reading of the frame for controls side by side }
    procedure Siblings_AreReadForAtOnce;
    procedure Sibling_OverAnother_SeesIt;
    procedure Sibling_OverDirect2D_SeesIt;
    procedure ReadForAtOnce_IsTheSameAsReadAlone;
    { the window's own frame }
    procedure Window_ShowsIt;
    procedure Window_AtHalfAsMuchAgain;
    procedure Window_AfterItsTargetWasLost;
    { outside Paint }
    procedure Outside_ShowsUntilInvalidated;
    procedure Outside_GraphicControl_GoesWithItsParent;
    procedure Outside_InvertedTwice_IsGone;
    procedure Outside_AfterInvalidate_IsPaintedOver;
    procedure Outside_Measuring_KeepsNothing;
    { a canvas made for the control }
    procedure ControlCanvas_DrawsInPaint;
    procedure ControlCanvas_DrawsOutside;
    procedure ControlCanvas_OutlivesTheControl;
    { TForm's }
    procedure FormImage_IsTheClientArea;
    procedure FormPrintArea_FollowsPrintScale;
    procedure FormPrint_DrawsThePage;
  end;

implementation

const
  Ground = TColor($0000FFFF);

type
  TWindowAccess = class(Vcl.Base.Controls.TWinControl);

  TTestControl = class(TCustomControl)
  public
    Painting: TProc<TTestControl>;
    property Target: ID2D1RenderTarget read GetPaintTarget;
    procedure Fill(AColor: TColor; const ARect: TRect);
    { by Direct2D }
    procedure Fill2D(AColor: TColor; const ARect: TRect);
  protected
    procedure Paint; override;
  end;

  TPlainControl = class(TCustomControl)
  protected
    procedure Paint; override;
  end;

  TPlainGraphic = class(TGraphicControl)
  protected
    procedure Paint; override;
  end;

  TPlainPanel = class(TPanel)
  protected
    procedure Paint; override;
  end;

  TPlainCustomPanel = class(TCustomPanel)
  protected
    procedure Paint; override;
  end;

  TOverPanel = class(TPanel)
  protected
    procedure Paint; override;
  end;

  TOverGroup = class(TGroupBox)
  protected
    procedure Paint; override;
  end;

  TPlainScroll = class(TScrollBox)
  protected
    procedure Paint; override;
  end;

  TPlainForm = class(TForm)
  protected
    procedure Paint; override;
  end;

  TMeasuredLabel = class(TLabel)
  public
    procedure Measure;
  protected
    procedure Paint; override;
  end;

{ the way it is written everywhere }
procedure MeasureOn(ACanvas: TCanvas);
begin
  var DC := GetDC(0);
  ACanvas.Handle := DC;
  var Area := Rect(0, 0, 100, 100);
  Winapi.Windows.DrawText(ACanvas.Handle, 'text', 4, Area, DT_CALCRECT);
  ACanvas.Handle := 0;
  ReleaseDC(0, DC);
end;

function HeightOn(ACanvas: TCanvas): Integer;
begin
  var Metrics: TTextMetricW;
  GetTextMetricsW(ACanvas.Handle, Metrics);
  Result := Metrics.tmHeight;
end;

procedure Block(ACanvas: TCanvas; AWidth, AHeight: Integer);
begin
  ACanvas.Brush.Color := clRed;
  ACanvas.FillRect(Rect(2, 2, AWidth - 2, AHeight - 2));
end;

procedure TPlainControl.Paint;
begin
  Block(Canvas, Width, Height);
end;

procedure TPlainGraphic.Paint;
begin
  Block(Canvas, Width, Height);
end;

procedure TPlainPanel.Paint;
begin
  Block(Canvas, Width, Height);
end;

procedure TPlainCustomPanel.Paint;
begin
  Block(Canvas, Width, Height);
end;

procedure TOverPanel.Paint;
begin
  inherited Paint;
  Block(Canvas, Width, Height);
end;

procedure TOverGroup.Paint;
begin
  inherited Paint;
  Block(Canvas, Width, Height);
end;

procedure TPlainScroll.Paint;
begin
  Block(Canvas, Width, Height);
end;

procedure TMeasuredLabel.Measure;
begin
  var Area := ClientRect;
  var DC := GetDC(0);
  Canvas.Handle := DC;
  DoDrawText(Area, DT_CALCRECT);
  Canvas.Handle := 0;
  ReleaseDC(0, DC);
end;

procedure TMeasuredLabel.Paint;
begin
  Canvas.Font := Font;
  Canvas.Brush.Style := bsClear;
  var Area := ClientRect;
  DoDrawText(Area, DT_CALCRECT);
  DoDrawText(Area, DT_LEFT);
end;

procedure TPlainForm.Paint;
begin
  Block(Canvas, ClientWidth, ClientHeight);
end;

procedure TTestControl.Paint;
begin
  if Assigned(Painting) then
    Painting(Self);
end;

procedure TTestControl.Fill(AColor: TColor; const ARect: TRect);
begin
  Canvas.Brush.Color := AColor;
  Canvas.FillRect(ARect);
end;

procedure TTestControl.Fill2D(AColor: TColor; const ARect: TRect);
begin
  if BeginD2DPaint then
  begin
    D2D.FillRect(ARect, AColor);
    D2D.EndDraw;
  end;
end;

{ ---- TCanvasPaintTests ---- }

procedure TCanvasPaintTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.ClientWidth := 300;
  FForm.ClientHeight := 200;
  var Backdrop := TTestControl.Create(FForm);
  Backdrop.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill2D(Ground, Rect(0, 0, AControl.Width, AControl.Height));
    end;
  Backdrop.Parent := FForm;
  Backdrop.SetBounds(0, 0, 300, 200);
  FGround := Backdrop;
end;

procedure TCanvasPaintTests.TearDown;
begin
  FreeAndNil(FShot);
  FreeAndNil(FForm);
  CheckEquals(0, CanvasFramesPending, 'canvases left ahead of a frame');
  CheckEquals(0, CanvasOverlays, 'overlays left');
end;

procedure TCanvasPaintTests.Place(AControl: TCustomWinControl);
begin
  if AControl.Parent = nil then
    AControl.Parent := FForm;
  AControl.SetBounds(10, 10, 40, 30);
end;

procedure TCanvasPaintTests.NewShot(AWidth, AHeight: Integer);
begin
  FreeAndNil(FShot);
  FShot := TBitmap.Create;
  FShot.PixelFormat := pf32bit;
  FShot.SetSize(AWidth, AHeight);
  FShot.Canvas.Brush.Color := Ground;
  FShot.Canvas.FillRect(Rect(0, 0, AWidth, AHeight));
end;

procedure TCanvasPaintTests.Shoot(AControl: TCustomWinControl);
begin
  FForm.HandleNeeded;
  NewShot(AControl.Width, AControl.Height);
  AControl.PaintTo(FShot.Canvas, 0, 0);
end;

function ColorText(AColor: TColor): string;
begin
  Result := IntToHex(ColorToRGB(AColor) and $FFFFFF, 6);
end;

function Near(AFirst, ASecond: TColor; ABy: Integer): Boolean;
begin
  Result := (Abs(Integer(GetRValue(AFirst)) - Integer(GetRValue(ASecond))) <= ABy) and
    (Abs(Integer(GetGValue(AFirst)) - Integer(GetGValue(ASecond))) <= ABy) and
    (Abs(Integer(GetBValue(AFirst)) - Integer(GetBValue(ASecond))) <= ABy);
end;

procedure TCanvasPaintTests.CheckColor(X, Y: Integer; AColor: TColor; const AWhat: string);
begin
  var Found := FShot.Canvas.Pixels[X, Y];
  Check(Near(Found, AColor, 2), Format('%s at %d, %d: %s, not %s', [AWhat, X, Y, ColorText(Found), ColorText(AColor)]));
end;

procedure TCanvasPaintTests.RunMessages;
begin
  var Next: TMsg;
  while PeekMessageW(Next, 0, 0, 0, PM_REMOVE) do
  begin
    TranslateMessage(Next);
    DispatchMessageW(Next);
  end;
end;

procedure TCanvasPaintTests.ShowForm;
begin
  FForm.Show;
  RunMessages;
end;

procedure TCanvasPaintTests.DrawFrame;
begin
  TWindowAccess(Vcl.Base.Controls.TWinControl(FForm)).Render;
end;

function TCanvasPaintTests.WindowColor(X, Y: Integer): TColor;
begin
  var Target := Vcl.Base.Controls.TWinControl(FForm).PaintedTarget;
  CheckTrue(Target <> nil, 'the window has no frame');
  var Context := Target as ID2D1DeviceContext;
  var Image: ID2D1Image;
  Context.GetTarget(Image);
  var Properties := Default(D2D1_BITMAP_PROPERTIES1);
  (Image as ID2D1Bitmap).GetPixelFormat(Properties.pixelFormat);
  Properties.dpiX := 96;
  Properties.dpiY := 96;
  Properties.bitmapOptions := D2D1_BITMAP_OPTIONS_CPU_READ or D2D1_BITMAP_OPTIONS_CANNOT_DRAW;
  var Size: TD2D1SizeU;
  Size.width := 1;
  Size.height := 1;
  var Point: ID2D1Bitmap1;
  CheckTrue(Succeeded(Context.CreateBitmap(Size, nil, 0, @Properties, Point)), 'no bitmap to read into');
  var Destination := Default(D2D1_POINT_2U);
  var Source: D2D1_RECT_U;
  Source.left := X;
  Source.top := Y;
  Source.right := X + 1;
  Source.bottom := Y + 1;
  CheckTrue(Succeeded(Point.CopyFromBitmap(Destination, Image as ID2D1Bitmap, Source)), 'not read');
  var Mapped: D2D1_MAPPED_RECT;
  CheckTrue(Succeeded(Point.Map(D2D1_MAP_OPTIONS_READ, Mapped)), 'not mapped');
  var Pixel := PCardinal(Mapped.bits)^;
  Point.Unmap;
  Result := RGB((Pixel shr 16) and $FF, (Pixel shr 8) and $FF, Pixel and $FF);
end;

procedure TCanvasPaintTests.CheckWindow(X, Y: Integer; AColor: TColor; const AWhat: string);
begin
  var Found := WindowColor(X, Y);
  Check(Near(Found, AColor, 2), Format('%s at %d, %d of the window: %s, not %s',
    [AWhat, X, Y, ColorText(Found), ColorText(AColor)]));
end;

procedure TCanvasPaintTests.CustomControl_Shows;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  Shoot(Control);
  CheckColor(20, 15, clRed, 'drawn');
  CheckColor(0, 0, Ground, 'not drawn on');
  CheckColor(39, 29, Ground, 'not drawn on');
end;

procedure TCanvasPaintTests.GraphicControl_Shows;
begin
  var Control := TPlainGraphic.Create(FForm);
  Place(Control);
  Shoot(Control);
  CheckColor(20, 15, clRed, 'drawn');
  CheckColor(1, 1, Ground, 'not drawn on');
end;

procedure TCanvasPaintTests.Panel_Shows;
begin
  var Control := TPlainPanel.Create(FForm);
  Place(Control);
  Shoot(Control);
  CheckColor(20, 15, clRed, 'drawn');
end;

procedure TCanvasPaintTests.CustomPanel_Shows;
begin
  var Control := TPlainCustomPanel.Create(FForm);
  Place(Control);
  Shoot(Control);
  CheckColor(20, 15, clRed, 'drawn');
end;

procedure TCanvasPaintTests.PanelOverInherited_Shows;
begin
  var Plain := TPanel.Create(FForm);
  Place(Plain);
  Shoot(Plain);
  var Before := FShot.Canvas.Pixels[1, 15];
  var Control := TOverPanel.Create(FForm);
  Place(Control);
  Shoot(Control);
  CheckColor(20, 15, clRed, 'drawn');
  CheckColor(1, 15, Before, 'the panel''s own');
end;

procedure TCanvasPaintTests.GroupBoxOverInherited_Shows;
begin
  var Control := TOverGroup.Create(FForm);
  Place(Control);
  Shoot(Control);
  CheckColor(20, 15, clRed, 'drawn');
end;

procedure TCanvasPaintTests.ScrollBox_Shows;
begin
  var Control := TPlainScroll.Create(FForm);
  Place(Control);
  Shoot(Control);
  CheckColor(20, 15, clRed, 'drawn');
end;

procedure TCanvasPaintTests.Form_Shows;
begin
  FForm.Free;
  FForm := TPlainForm.CreateNew(nil);
  FForm.ClientWidth := 100;
  FForm.ClientHeight := 80;
  FForm.HandleNeeded;
  NewShot(100, 80);
  FForm.PaintTo(FShot.Canvas, 0, 0);
  CheckColor(50, 40, clRed, 'drawn');
  Check(not Near(FShot.Canvas.Pixels[0, 40], clRed, 60) and not Near(FShot.Canvas.Pixels[0, 40], Ground, 60), 'the form''s own');
end;

procedure TCanvasPaintTests.BoxPaints(Sender: TObject; ACanvas: TD2DCanvas);
begin
  var Box := Sender as TPaintBox;
  ACanvas.FillRect(Rect(0, 0, 40, 30), clBlue);
  Box.Canvas.Brush.Color := clRed;
  Box.Canvas.FillRect(Rect(5, 5, 35, 25));
  ACanvas.FillRect(Rect(10, 10, 30, 20), clLime);
end;

procedure TCanvasPaintTests.PaintBoxEvent_Shows;
begin
  var Control := TPaintBox.Create(FForm);
  Control.OnPaint := BoxPaints;
  Place(Control);
  Shoot(Control);
  CheckColor(2, 2, clBlue, 'first');
  CheckColor(7, 7, clRed, 'Canvas');
  CheckColor(20, 15, clLime, 'last');
end;

procedure TCanvasPaintTests.PaintBoxPicture_HasIt;
begin
  var Control := TPaintBox.Create(FForm);
  Control.OnPaint := BoxPaints;
  Place(Control);
  FForm.HandleNeeded;
  FShot := Control.RenderToBitmap;
  CheckColor(2, 2, clBlue, 'first');
  CheckColor(7, 7, clRed, 'Canvas');
  CheckColor(20, 15, clLime, 'last');
end;

procedure TCanvasPaintTests.Direct2DAndCanvas_KeepTheirOrder;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill2D(clBlue, Rect(0, 0, 40, 30));
      AControl.Fill(clRed, Rect(4, 4, 36, 26));
      AControl.Fill2D(clLime, Rect(8, 8, 32, 22));
      AControl.Fill(clBlack, Rect(12, 12, 28, 18));
      AControl.Fill2D(clWhite, Rect(16, 14, 24, 16));
    end;
  Place(Control);
  Shoot(Control);
  CheckColor(1, 1, clBlue, 'first');
  CheckColor(5, 5, clRed, 'second');
  CheckColor(9, 9, clLime, 'third');
  CheckColor(13, 13, clBlack, 'fourth');
  CheckColor(20, 15, clWhite, 'fifth');
end;

{ one TD2DCanvas open all the while }
procedure TCanvasPaintTests.Direct2DCanvasInHand_KeepsTheOrder;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      if not AControl.BeginD2DPaint then
        Exit;
      var Drawn := AControl.D2D;
      Drawn.FillRect(Rect(0, 0, 40, 30), clBlue);
      AControl.Fill(clRed, Rect(4, 4, 36, 26));
      Drawn.FillEllipse(Rect(8, 8, 32, 22), clLime);
      AControl.Fill(clBlack, Rect(18, 13, 22, 17));
      Drawn.EndDraw;
    end;
  Place(Control);
  Shoot(Control);
  CheckColor(1, 1, clBlue, 'first');
  CheckColor(5, 5, clRed, 'second');
  CheckColor(20, 10, clLime, 'third');
  CheckColor(20, 15, clBlack, 'fourth');
end;

procedure TCanvasPaintTests.Handle_TakesWin32Drawing;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill2D(clWhite, Rect(0, 0, 40, 30));
      var Edge := Rect(0, 0, 40, 30);
      DrawEdge(AControl.Canvas.Handle, Edge, EDGE_RAISED, BF_RECT);
      AControl.Canvas.Brush.Style := bsClear;
      AControl.Canvas.Font.Color := clRed;
      var Place := Rect(4, 4, 36, 26);
      Winapi.Windows.DrawText(AControl.Canvas.Handle, 'HHH', 3, Place, DT_CENTER or DT_VCENTER or DT_SINGLELINE);
      var Picture := TBitmap.Create;
      Picture.PixelFormat := pf32bit;
      Picture.SetSize(4, 4);
      Picture.Canvas.Brush.Color := clBlue;
      Picture.Canvas.FillRect(Rect(0, 0, 4, 4));
      BitBlt(AControl.Canvas.Handle, 3, 3, 4, 4, Picture.Canvas.Handle, 0, 0, SRCCOPY);
      Picture.Free;
    end;
  Place(Control);
  Shoot(Control);
  Check(not Near(FShot.Canvas.Pixels[39, 15], clWhite, 60), 'no edge');
  CheckColor(4, 4, clBlue, 'the picture');
  CheckColor(8, 24, clWhite, 'the ground');
  var Ink := 0;
  for var I := 0 to 39 do
    for var J := 0 to 29 do
      if Near(FShot.Canvas.Pixels[I, J], clRed, 60) then
        Inc(Ink);
  Check(Ink > 10, 'the text: ' + IntToStr(Ink) + ' red points');
end;

{ drawn on a device context kept over Direct2D: it shows, if only over that }
procedure TCanvasPaintTests.HandleSetToNone_LabelPaintsAgain;

  function InkOf(ALabel: TMeasuredLabel): Integer;
  begin
    FForm.HandleNeeded;
    NewShot(300, 200);
    FForm.PaintTo(FShot.Canvas, 0, 0);
    Result := 0;
    for var I := ALabel.Top to ALabel.Top + ALabel.Height - 1 do
      for var J := ALabel.Left to ALabel.Left + ALabel.Width - 1 do
        if not Near(FShot.Canvas.Pixels[J, I], Ground, 40) then
          Inc(Result);
  end;

begin
  var Text := TMeasuredLabel.Create(FForm);
  Text.AutoSize := False;
  { on the ground, which covers what is on the form itself }
  Text.Parent := FGround;
  Text.SetBounds(10, 10, 150, 30);
  Text.Font.Size := 14;
  Text.Caption := 'WWWWWWWW';
  var Before := InkOf(Text);
  Check(Before > 50, 'the label shows');
  Text.Measure;
  CheckEquals(Before, InkOf(Text), 'measured once');
  Text.Measure;
  Text.Measure;
  CheckEquals(Before, InkOf(Text), 'and twice more');
end;

procedure TCanvasPaintTests.HandleSetToNone_FormAndPaintBoxPaintAgain;
begin
  var Box := TPaintBox.Create(FForm);
  Box.Parent := FForm;
  Box.SetBounds(10, 10, 40, 30);
  Box.OnPaint := BoxPaints;
  MeasureOn(Box.Canvas);
  Shoot(Box);
  CheckColor(5, 5, clRed, 'the paint box');

  var Plain := TPlainForm.CreateNew(nil);
  try
    Plain.ClientWidth := 60;
    Plain.ClientHeight := 40;
    Plain.HandleNeeded;
    MeasureOn(Plain.Canvas);
    NewShot(60, 40);
    Plain.PaintTo(FShot.Canvas, 0, 0);
    CheckColor(20, 20, clRed, 'the form');
  finally
    Plain.Free;
  end;
end;

procedure TCanvasPaintTests.HandleSetToNone_InPaint;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill(clRed, Rect(0, 0, 20, 30));
      MeasureOn(AControl.Canvas);
      AControl.Fill(clBlue, Rect(10, 0, 30, 30));
      MeasureOn(AControl.Canvas);
    end;
  Place(Control);
  for var I := 1 to 2 do
  begin
    Shoot(Control);
    CheckColor(5, 5, clRed, 'before measuring');
    CheckColor(15, 5, clBlue, 'after it');
    CheckColor(35, 5, Ground, 'the ground');
  end;

  { first, and through Direct2D in between }
  Control.Painting := procedure(AControl: TTestControl)
    begin
      MeasureOn(AControl.Canvas);
      AControl.Fill2D(clWhite, Rect(0, 0, 30, 30));
      MeasureOn(AControl.Canvas);
      AControl.Fill(clGreen, Rect(0, 0, 10, 30));
    end;
  Shoot(Control);
  CheckColor(5, 5, clGreen, 'Canvas over Direct2D');
  CheckColor(15, 5, clWhite, 'Direct2D');
end;

procedure TCanvasPaintTests.HandleSetToNone_OutsidePaint;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  ShowForm;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  MeasureOn(Control.Canvas);
  CheckEquals(0, CanvasOverlays, 'measuring draws nothing');
  Control.Canvas.Brush.Color := clBlue;
  Control.Canvas.FillRect(Rect(10, 10, 20, 20));
  MeasureOn(Control.Canvas);
  Control.Canvas.FillRect(Rect(20, 10, 30, 20));
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clBlue, 'drawn before measuring');
  CheckWindow(Round(35 * Scale), Round(25 * Scale), clBlue, 'drawn after it');
  Control.Invalidate;
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clRed, 'painted anew');
end;

{ what the program put on the device context itself does not outlast it }
procedure TCanvasPaintTests.HandleSetToNone_IsANewOne;
begin
  var Large := CreateFontW(-60, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0, 0, 0, 0, 'Segoe UI');
  try
    var Heights: array[0..3] of Integer;
    var Modes: array[0..1] of Integer;
    var Control := TTestControl.Create(FForm);
    Control.Painting := procedure(AControl: TTestControl)
      begin
        Heights[0] := HeightOn(AControl.Canvas);
        SelectObject(AControl.Canvas.Handle, Large);
        SetBkMode(AControl.Canvas.Handle, TRANSPARENT);
        SetTextAlign(AControl.Canvas.Handle, TA_RIGHT);
        IntersectClipRect(AControl.Canvas.Handle, 0, 0, 5, 5);
        Heights[1] := HeightOn(AControl.Canvas);
        AControl.Canvas.Handle := 0;
        Heights[2] := HeightOn(AControl.Canvas);
        Modes[0] := GetTextAlign(AControl.Canvas.Handle);
        AControl.Fill(clRed, Rect(0, 0, 40, 30));
      end;
    Place(Control);
    Shoot(Control);
    Check(Heights[1] > 2 * Heights[0], 'the large font is on');
    CheckEquals(Heights[0], Heights[2], 'Font again');
    CheckEquals(TA_LEFT, Modes[0], 'the alignment');
    CheckColor(30, 20, clRed, 'the clip region is gone');

    { outside, and into the painting }
    SelectObject(Control.Canvas.Handle, Large);
    Control.Canvas.Handle := 0;
    CheckEquals(Heights[0], HeightOn(Control.Canvas), 'outside Paint');
    Shoot(Control);
    CheckEquals(Heights[0], Heights[2], 'the next painting');
  finally
    DeleteObject(Large);
  end;
end;

procedure TCanvasPaintTests.HandleSetToNone_ControlCanvas;
begin
  var Own := TControlCanvas.Create;
  try
    var Control := TTestControl.Create(FForm);
    Own.Control := Control;
    MeasureOn(Own);
    Control.Painting := procedure(AControl: TTestControl)
      begin
        AControl.Fill(clBlue, Rect(0, 0, 40, 30));
        MeasureOn(Own);
        Own.Brush.Color := clRed;
        Own.FillRect(Rect(0, 0, 10, 30));
        MeasureOn(AControl.Canvas);
        Own.FillRect(Rect(20, 0, 30, 30));
      end;
    Place(Control);
    for var I := 1 to 2 do
    begin
      Shoot(Control);
      CheckColor(5, 5, clRed, 'its own');
      CheckColor(15, 5, clBlue, 'Canvas');
      CheckColor(25, 5, clRed, 'its own after Canvas measured');
    end;
  finally
    Own.Free;
  end;
end;

procedure TCanvasPaintTests.HandleSetToNone_Bitmap;
begin
  NewShot(40, 30);
  MeasureOn(FShot.Canvas);
  FShot.Canvas.Brush.Color := clRed;
  FShot.Canvas.FillRect(Rect(0, 0, 10, 30));
  CheckColor(5, 5, clRed, 'drawn on the bitmap');
  FShot.Width := 60;
  FShot.Canvas.FillRect(Rect(50, 0, 60, 30));
  CheckColor(55, 5, clRed, 'and on the larger one');
end;

procedure TCanvasPaintTests.HandleOfAnother_DrawnOnInPaint;
begin
  var Buffer := TBitmap.Create;
  try
    Buffer.PixelFormat := pf32bit;
    Buffer.SetSize(40, 30);
    var Control := TTestControl.Create(FForm);
    Control.Painting := procedure(AControl: TTestControl)
      begin
        AControl.Fill(clBlue, Rect(0, 0, 40, 30));
        AControl.Canvas.Handle := Buffer.Canvas.Handle;
        AControl.Fill(clRed, Rect(0, 0, 40, 30));
        AControl.Canvas.Handle := 0;
        BitBlt(AControl.Canvas.Handle, 0, 0, 10, 30, Buffer.Canvas.Handle, 0, 0, SRCCOPY);
      end;
    Place(Control);
    Shoot(Control);
    CheckColor(5, 5, clRed, 'copied from the buffer');
    CheckColor(15, 5, clBlue, 'the buffer alone was drawn on');
    CheckEquals(clRed, Buffer.Canvas.Pixels[20, 5], 'the buffer');
  finally
    Buffer.Free;
  end;
end;

{ an exception between Handle := DC and Handle := 0 }
procedure TCanvasPaintTests.HandleLeftThere_TheNextPaintingIsWhole;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  var DC := GetDC(0);
  Control.Canvas.Handle := DC;
  Control.Canvas.TextWidth('text');
  Shoot(Control);
  CheckColor(5, 5, clRed, 'left on a living device context');
  ReleaseDC(0, DC);

  DC := CreateCompatibleDC(0);
  Control.Canvas.Handle := DC;
  Control.Canvas.TextWidth('text');
  DeleteDC(DC);
  Shoot(Control);
  CheckColor(5, 5, clRed, 'left on a deleted one');
  Check(Control.Canvas.TextWidth('text') > 0, 'and measures afterwards');

  { in Paint }
  var Failing := TTestControl.Create(FForm);
  var Fails := True;
  Failing.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill(clBlue, Rect(0, 0, 40, 30));
      if not Fails then
        Exit;
      var Gone := CreateCompatibleDC(0);
      AControl.Canvas.Handle := Gone;
      try
        raise EAbort.Create('in the middle');
      finally
        DeleteDC(Gone);
      end;
    end;
  Place(Failing);
  try
    Shoot(Failing);
  except
    on EAbort do;
  end;
  Fails := False;
  Shoot(Failing);
  CheckColor(5, 5, clBlue, 'after a painting that failed');
end;

procedure TCanvasPaintTests.LockedCanvas_Paints;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Canvas.&Lock;
      try
        MeasureOn(AControl.Canvas);
        AControl.Fill(clRed, Rect(0, 0, 20, 30));
      finally
        AControl.Canvas.Unlock;
      end;
      AControl.Fill(clBlue, Rect(20, 0, 40, 30));
    end;
  Place(Control);
  Control.Canvas.&Lock;
  MeasureOn(Control.Canvas);
  Control.Canvas.&Lock;
  AssertEquals('locked twice', 2, Control.Canvas.LockCount);
  Control.Canvas.Unlock;
  Control.Canvas.Unlock;
  AssertEquals('free again', 0, Control.Canvas.LockCount);
  Shoot(Control);
  CheckColor(5, 5, clRed, 'locked');
  CheckColor(30, 5, clBlue, 'unlocked');
end;

procedure TCanvasPaintTests.Handle_ReadBeforeDirect2D_StillShows;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      var DC := AControl.Canvas.Handle;
      AControl.Fill2D(clBlue, Rect(0, 0, 40, 30));
      var Place := Rect(5, 5, 20, 20);
      Winapi.Windows.FillRect(DC, Place, GetStockObject(BLACK_BRUSH));
    end;
  Place(Control);
  Shoot(Control);
  CheckColor(10, 10, clBlack, 'drawn');
  CheckColor(30, 10, clBlue, 'beside it');
end;

procedure TCanvasPaintTests.Invert_ReadsWhatIsThere;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill2D(clBlue, Rect(0, 0, 40, 30));
      PatBlt(AControl.Canvas.Handle, 0, 0, 20, 30, DSTINVERT);
      AControl.Fill2D(clRed, Rect(0, 20, 40, 30));
      PatBlt(AControl.Canvas.Handle, 10, 0, 20, 30, DSTINVERT);
    end;
  Place(Control);
  Shoot(Control);
  CheckColor(5, 5, clYellow, 'inverted');
  CheckColor(15, 5, clBlue, 'inverted twice');
  CheckColor(25, 5, clYellow, 'inverted later');
  CheckColor(5, 25, clRed, 'Direct2D over it');
  CheckColor(15, 25, clAqua, 'that inverted');
end;

procedure TCanvasPaintTests.Invert_ReadsWhatIsBehind;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      PatBlt(AControl.Canvas.Handle, 0, 0, 20, 30, DSTINVERT);
    end;
  Place(Control);
  Shoot(Control);
  CheckColor(5, 5, clBlue, 'the ground inverted');
  CheckColor(30, 5, Ground, 'the ground');
end;

procedure TCanvasPaintTests.Pixels_ReadTheFrame;
begin
  var Seen := clNone;
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill2D(clGreen, Rect(0, 0, 40, 30));
      Seen := AControl.Canvas.Pixels[7, 7];
      AControl.Canvas.Pixels[8, 8] := clRed;
      AControl.Canvas.CopyRect(Rect(20, 0, 24, 4), AControl.Canvas, Rect(6, 6, 10, 10));
      AControl.Canvas.Pen.Color := clBlue;
      AControl.Canvas.MoveTo(0, 28);
      AControl.Canvas.LineTo(40, 28);
    end;
  Place(Control);
  Shoot(Control);
  Check(Near(Seen, clGreen, 1), 'read ' + ColorText(Seen));
  CheckColor(8, 8, clRed, 'written');
  CheckColor(22, 2, clRed, 'copied');
  CheckColor(20, 0, clGreen, 'copied');
  CheckColor(20, 28, clBlue, 'the line');
end;

{ on a ground GDI takes for black the edges of white text are dark }
procedure TCanvasPaintTests.Text_IsSmoothedOntoWhatIsThere;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill2D(clWhite, Rect(0, 0, 40, 30));
      AControl.Canvas.Brush.Style := bsClear;
      AControl.Canvas.Font.Color := clWhite;
      AControl.Canvas.TextOut(4, 4, 'OSW');
    end;
  Place(Control);
  Shoot(Control);
  for var I := 0 to 39 do
    for var J := 0 to 29 do
      CheckColor(I, J, clWhite, 'white on white');
end;

procedure TCanvasPaintTests.ClipRect_IsTheControl;
begin
  var Seen := Rect(0, 0, 0, 0);
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      Seen := AControl.Canvas.ClipRect;
    end;
  Place(Control);
  Shoot(Control);
  CheckEquals(0, Seen.Left);
  CheckEquals(0, Seen.Top);
  CheckEquals(40, Seen.Right);
  CheckEquals(30, Seen.Bottom);
end;

procedure TCanvasPaintTests.Direct2DClip_Holds;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      if not AControl.BeginD2DPaint then
        Exit;
      AControl.D2D.PushClip(Rect(10, 10, 20, 20));
      AControl.Fill(clRed, Rect(0, 0, 40, 30));
      AControl.D2D.PopClip;
      AControl.Fill(clBlue, Rect(30, 0, 40, 30));
      AControl.D2D.EndDraw;
    end;
  Place(Control);
  Shoot(Control);
  CheckColor(15, 15, clRed, 'inside');
  CheckColor(25, 15, Ground, 'outside');
  CheckColor(35, 15, clBlue, 'after it');
end;

procedure TCanvasPaintTests.GdiClip_IsNotKept;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill(clRed, Rect(0, 0, 40, 30));
      IntersectClipRect(AControl.Canvas.Handle, 0, 0, 5, 5);
      SetViewportOrgEx(AControl.Canvas.Handle, 3, 3, nil);
    end;
  Place(Control);
  Shoot(Control);
  Shoot(Control);
  CheckColor(39, 29, clRed, 'the second painting');
  CheckColor(0, 0, clRed, 'the second painting');
end;

{ nothing reads as black in a layer: black drawn there has to be told from it }
procedure TCanvasPaintTests.Layer_FadesBlack;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      if not AControl.BeginD2DPaint then
        Exit;
      AControl.D2D.PushOpacity(0.5);
      AControl.Fill(clBlack, Rect(0, 0, 20, 30));
      AControl.D2D.PopClip;
      AControl.D2D.EndDraw;
    end;
  Place(Control);
  Shoot(Control);
  CheckColor(10, 10, TColor($00008080), 'half black');
  CheckColor(30, 10, Ground, 'beside it');
end;

procedure TCanvasPaintTests.Layer_IsRead;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      if not AControl.BeginD2DPaint then
        Exit;
      AControl.D2D.PushLayer(Rect(0, 0, 40, 30), 10);
      AControl.D2D.FillRect(Rect(0, 0, 40, 30), clBlue);
      PatBlt(AControl.Canvas.Handle, 0, 0, 20, 30, DSTINVERT);
      AControl.D2D.PopClip;
      AControl.D2D.EndDraw;
    end;
  Place(Control);
  Shoot(Control);
  CheckColor(10, 15, clYellow, 'inverted');
  CheckColor(30, 15, clBlue, 'not inverted');
  CheckColor(0, 0, Ground, 'the round corner');
end;

procedure TCanvasPaintTests.Opacity_Fades;
begin
  var Control := TPlainControl.Create(FForm);
  Control.Opacity := 128;
  Place(Control);
  Shoot(Control);
  CheckColor(20, 15, TColor($00007FFF), 'half red on yellow');
end;

procedure TCanvasPaintTests.ParentsGround_AndText;
begin
  ShowForm;
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill(clRed, Rect(0, 0, 40, 30));
      var Area := Rect(0, 0, 20, 30);
      StyleServices.DrawParentBackground(AControl.Handle, AControl.Canvas.Handle, nil, False, @Area);
      AControl.Fill(clBlue, Rect(5, 5, 10, 10));
    end;
  Control.Parent := FGround;
  Place(Control);
  Shoot(Control);
  CheckColor(15, 15, Ground, 'the parent''s');
  CheckColor(7, 7, clBlue, 'over it');
  CheckColor(30, 15, clRed, 'beside it');
end;

procedure TCanvasPaintTests.CutOffByItsParent_StaysInPlace;
begin
  var Holder := TTestControl.Create(FForm);
  Holder.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill(clWhite, Rect(0, 0, 40, 30));
    end;
  Place(Holder);
  var Control := TTestControl.Create(FForm);
  Control.Parent := Holder;
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill(clBlue, Rect(0, 0, 100, 100));
      AControl.Fill(clRed, Rect(20, 20, 30, 30));
    end;
  Control.SetBounds(-15, -10, 100, 100);
  Shoot(Holder);
  CheckColor(0, 0, clBlue, 'the start');
  CheckColor(5, 10, clRed, 'the block');
  CheckColor(14, 19, clRed, 'the block''s end');
  CheckColor(15, 19, clBlue, 'after it');
  Control.SetBounds(30, 5, 100, 100);
  Shoot(Holder);
  CheckColor(29, 10, clWhite, 'the holder');
  CheckColor(30, 10, clBlue, 'the control');
  { nothing of it is inside }
  Control.SetBounds(200, 5, 100, 100);
  Shoot(Holder);
  CheckColor(29, 10, clWhite, 'the holder');
end;

procedure TCanvasPaintTests.MuchLargerThanTheWindow_StaysInPlace;
begin
  var Holder := TTestControl.Create(FForm);
  Place(Holder);
  var Control := TTestControl.Create(FForm);
  Control.Parent := Holder;
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill(clBlue, Rect(0, 0, 1000000, 1000000));
      AControl.Fill(clRed, Rect(500010, 500010, 500020, 500020));
    end;
  Control.SetBounds(-500000, -500000, 1000000, 1000000);
  Shoot(Holder);
  CheckColor(5, 5, clBlue, 'around');
  CheckColor(15, 15, clRed, 'the block');
  CheckColor(21, 15, clBlue, 'after it');
end;

procedure TCanvasPaintTests.ObjectsOfTheCallers_AreGoneAfterwards;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Canvas.Brush.Color := clWhite;
      var Brush := CreateSolidBrush(clBlue);
      SelectObject(AControl.Canvas.Handle, Brush);
      PatBlt(AControl.Canvas.Handle, 0, 0, 10, 30, PATCOPY);
      DeleteObject(Brush);
      AControl.Canvas.Font.Size := AControl.Canvas.Font.Size + 1;
      AControl.Canvas.Brush.Color := clRed;
      PatBlt(AControl.Canvas.Handle, 10, 0, 10, 30, PATCOPY);
    end;
  Place(Control);
  for var I := 1 to 3 do
  begin
    Shoot(Control);
    CheckColor(5, 5, clBlue, 'the caller''s brush');
    CheckColor(15, 5, clRed, 'the canvas''s brush');
  end;
end;

procedure TCanvasPaintTests.PaintingThatFails_LeavesTheNextOneWhole;
begin
  { the window is made before: its messages would bring the failure to the application }
  FForm.HandleNeeded;
  var Fails := True;
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill(clRed, Rect(0, 0, 40, 30));
      if Fails then
        raise EInvalidOperation.Create('on purpose');
    end;
  Place(Control);
  var Failed := False;
  try
    Shoot(Control);
  except
    on EInvalidOperation do
      Failed := True;
  end;
  CheckTrue(Failed, 'the failure was not told');
  CheckEquals(0, CanvasFramesPending);
  Fails := False;
  Shoot(Control);
  CheckColor(20, 15, clRed, 'the next');
end;

procedure TCanvasPaintTests.Paintings_DoNotLeak;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  Shoot(Control);
  var Before := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
  for var I := 1 to 100 do
  begin
    Control.Canvas.Font.Size := 8 + I mod 5;
    Shoot(Control);
  end;
  var After := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
  { some come once, at any time, from the system; one a painting would be a hundred }
  Check(After <= Before + 20, Format('%d GDI objects, %d before', [After, Before]));
end;

procedure TCanvasPaintTests.Siblings_AreReadForAtOnce;
begin
  for var I := 0 to 11 do
  begin
    var Control := TPlainControl.Create(FForm);
    Control.Parent := FForm;
    Control.SetBounds(10 + (I mod 4) * 45, 10 + (I div 4) * 35, 40, 30);
  end;
  ShowForm;
  for var I := 1 to 3 do
  begin
    var Before := FrameReadings;
    DrawFrame;
    CheckEquals(1, FrameReadings - Before, 'readings');
  end;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  for var I := 0 to 11 do
  begin
    CheckWindow(Round((30 + (I mod 4) * 45) * Scale), Round((25 + (I div 4) * 35) * Scale), clRed, 'drawn');
    CheckWindow(Round((10.5 + (I mod 4) * 45) * Scale), Round((25 + (I div 4) * 35) * Scale), Ground, 'not drawn on');
  end;
end;

{ X, Y of the form's picture }
procedure TCanvasPaintTests.Sibling_OverAnother_SeesIt;
begin
  for var I := 0 to 3 do
  begin
    var Control := TTestControl.Create(FForm);
    Control.Parent := FForm;
    Control.Painting := procedure(AControl: TTestControl)
      begin
        PatBlt(AControl.Canvas.Handle, 0, 0, 40, 30, DSTINVERT);
      end;
    Control.SetBounds(10 + I * 20, 10, 40, 30);
  end;
  for var I := 1 to 2 do
  begin
    FreeAndNil(FShot);
    FShot := FForm.GetFormImage;
    CheckColor(20, 20, clBlue, 'once');
    CheckColor(40, 20, Ground, 'twice');
    CheckColor(60, 20, Ground, 'twice');
    CheckColor(80, 20, Ground, 'twice');
    CheckColor(100, 20, clBlue, 'once');
  end;
end;

procedure TCanvasPaintTests.Sibling_OverDirect2D_SeesIt;
begin
  for var I := 0 to 5 do
  begin
    var Control := TTestControl.Create(FForm);
    Control.Parent := FForm;
    if Odd(I) then
      Control.Painting := procedure(AControl: TTestControl)
        begin
          AControl.Fill2D(clRed, Rect(0, 0, 40, 30));
        end
    else
      Control.Painting := procedure(AControl: TTestControl)
        begin
          PatBlt(AControl.Canvas.Handle, 0, 0, 40, 30, DSTINVERT);
        end;
    { 1 lies over 0 and under 2, and so on }
    Control.SetBounds(10 + I * 30, 10, 40, 30);
  end;
  for var I := 1 to 2 do
  begin
    FreeAndNil(FShot);
    FShot := FForm.GetFormImage;
    CheckColor(30, 20, clBlue, '0');
    CheckColor(45, 20, clRed, '1 over 0');
    CheckColor(75, 20, clAqua, '2 over 1');
    CheckColor(90, 20, clBlue, '2');
    CheckColor(105, 20, clRed, '3 over 2');
    CheckColor(135, 20, clAqua, '4 over 3');
  end;
end;

var
  { every control reads the frame for itself }
  ReadAlone: Boolean;

type
  { draws one of several ways by its Tag }
  TAnyControl = class(TCustomControl)
  protected
    procedure Paint; override;
  end;

procedure TAnyControl.Paint;
begin
  if ReadAlone then
    { who has the target may have drawn }
    PaintTarget;
  var Shade := RGB(Tag * 37 mod 256, Tag * 91 mod 256, Tag * 13 mod 256);
  Canvas.Brush.Color := Shade;
  case Tag mod 8 of
    0:
      PatBlt(Canvas.Handle, 0, 0, Width div 2, Height, DSTINVERT);
    1:
      begin
        Canvas.Brush.Style := bsClear;
        Canvas.TextOut(1, 1, 'Text ' + IntToStr(Tag));
      end;
    2:
      if BeginD2DPaint then
      begin
        D2D.FillRoundRect(Rect(0, 0, Width, Height), 8, Shade);
        D2D.EndDraw;
      end;
    3:
      begin
        if BeginD2DPaint then
        begin
          D2D.FillEllipse(Rect(0, 0, Width, Height), Shade);
          D2D.EndDraw;
        end;
        PatBlt(Canvas.Handle, Width div 3, 0, Width div 3, Height, DSTINVERT);
      end;
    4:
      Canvas.Ellipse(0, 0, Width, Height);
    5:
      begin
        Canvas.CopyRect(Rect(0, 0, Width div 2, Height div 2), Canvas, Rect(Width div 2, Height div 2, Width, Height));
        if BeginD2DPaint then
        begin
          D2D.PushOpacity(0.5);
          Canvas.FillRect(Rect(0, 0, 9, 9));
          D2D.PopClip;
          D2D.EndDraw;
        end;
        PatBlt(Canvas.Handle, 0, Height div 2, Width, 3, DSTINVERT);
      end;
    6:
      ;
    7:
      begin
        Canvas.FillRect(Rect(3, 3, Width - 3, Height - 3));
        Canvas.Brush.Style := bsClear;
        Canvas.TextOut(4, 4, 'Over');
      end;
  end;
end;

{ controls anywhere over each other and in each other, painted both ways }
procedure TCanvasPaintTests.ReadForAtOnce_IsTheSameAsReadAlone;
begin
  RandSeed := 20261228;
  var Saved := 0;
  for var Round := 1 to 40 do
  begin
    FreeAndNil(FForm);
    SetUp;
    var Made: TArray<TAnyControl> := nil;
    for var I := 0 to 29 do
    begin
      var Control := TAnyControl.Create(FForm);
      Control.Tag := Random(1000);
      if (I > 5) and (Random(3) = 0) then
        Control.Parent := Made[Random(I)]
      else
        Control.Parent := FForm;
      if Random(6) = 0 then
        Control.Opacity := 100 + Random(150);
      Control.Font.Color := RGB(Random(256), Random(256), Random(256));
      Control.SetBounds(Random(280) - 20, Random(190) - 15, 10 + Random(90), 10 + Random(60));
      Made := Made + [Control];
    end;

    FForm.HandleNeeded;
    ReadAlone := True;
    var Alone: TBitmap := nil;
    var Together: TBitmap := nil;
    try
      var Before := FrameReadings;
      Alone := FForm.GetFormImage;
      var ReadingsAlone := FrameReadings - Before;
      ReadAlone := False;
      { the first time from the class, then from what each did }
      for var J := 1 to 2 do
      begin
        FreeAndNil(Together);
        Before := FrameReadings;
        Together := FForm.GetFormImage;
        Inc(Saved, ReadingsAlone - (FrameReadings - Before));
        for var Line := 0 to Alone.Height - 1 do
          if not CompareMem(Alone.ScanLine[Line], Together.ScanLine[Line], Alone.Width * 4) then
            for var X := 0 to Alone.Width - 1 do
              if ColorToRGB(Alone.Canvas.Pixels[X, Line]) <> ColorToRGB(Together.Canvas.Pixels[X, Line]) then
                Fail(Format('round %d, painting %d, at %d, %d: %s, alone %s', [Round, J, X, Line,
                  ColorText(Together.Canvas.Pixels[X, Line]), ColorText(Alone.Canvas.Pixels[X, Line])]));
      end;
    finally
      ReadAlone := False;
      Alone.Free;
      Together.Free;
    end;
  end;
  Check(Saved > 0, 'no reading was saved');
end;

procedure TCanvasPaintTests.Window_ShowsIt;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  ShowForm;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  CheckWindow(Round(30 * Scale), Round(25 * Scale), clRed, 'drawn');
  CheckWindow(Round(10.5 * Scale), Round(10.5 * Scale), Ground, 'not drawn on');
  CheckWindow(Round(5 * Scale), Round(5 * Scale), Ground, 'the form');
end;

{ as on a monitor at 150 percent: in the frame's pixels, not a stretched picture }
procedure TCanvasPaintTests.Window_AtHalfAsMuchAgain;
begin
  var Control := TTestControl.Create(FForm);
  Control.Painting := procedure(AControl: TTestControl)
    begin
      AControl.Fill2D(clWhite, Rect(0, 0, 40, 30));
      AControl.Fill(clRed, Rect(2, 2, 38, 28));
      AControl.Fill2D(clBlue, Rect(10, 10, 20, 20));
      PatBlt(AControl.Canvas.Handle, 20, 10, 10, 10, DSTINVERT);
    end;
  Place(Control);
  ShowForm;
  Vcl.Base.Controls.TWinControl(FForm).SetZoom(1.5);
  RunMessages;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale * 1.5;
  if Abs(Scale - 1.5) > 0.01 then
    Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  CheckWindow(Round(10 * Scale) + 1, Round(10 * Scale) + 1, clWhite, 'the ground');
  CheckWindow(Round(12 * Scale), Round(12 * Scale), clRed, 'the first pixel');
  CheckWindow(Round(48 * Scale) - 1, Round(38 * Scale) - 1, clRed, 'the last pixel');
  CheckWindow(Round(48 * Scale) + 1, Round(20 * Scale), clWhite, 'after it');
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clBlue, 'Direct2D');
  CheckWindow(Round(35 * Scale), Round(25 * Scale), clAqua, 'inverted');
end;

procedure TCanvasPaintTests.Window_AfterItsTargetWasLost;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  ShowForm;
  Control.Canvas.Brush.Color := clBlue;
  Control.Canvas.FillRect(Rect(5, 5, 10, 10));
  TWindowAccess(Vcl.Base.Controls.TWinControl(FForm)).DiscardTarget;
  { no frame to draw on: nothing happens }
  Control.Canvas.FillRect(Rect(5, 5, 10, 10));
  DrawFrame;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  CheckWindow(Round(30 * Scale), Round(25 * Scale), clRed, 'drawn');
  CheckWindow(Round(17 * Scale), Round(17 * Scale), clBlue, 'drawn outside Paint');
end;

procedure TCanvasPaintTests.Outside_ShowsUntilInvalidated;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  var Other := TPlainControl.Create(FForm);
  Other.Parent := FForm;
  Other.SetBounds(60, 10, 40, 30);
  ShowForm;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  Control.Canvas.Brush.Color := clBlue;
  Control.Canvas.FillRect(Rect(10, 10, 20, 20));
  RunMessages;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clBlue, 'by a frame of its own');
  CheckWindow(Round(40 * Scale), Round(25 * Scale), clRed, 'around it');
  Control.Canvas.Brush.Color := clLime;
  Control.Canvas.FillRect(Rect(12, 12, 18, 18));
  Other.Invalidate;
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clLime, 'more of it');
  CheckWindow(Round(21 * Scale), Round(21 * Scale), clBlue, 'what was there');
  Control.Invalidate;
  RunMessages;
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clRed, 'painted anew');
end;

procedure TCanvasPaintTests.Outside_GraphicControl_GoesWithItsParent;
begin
  var Control := TPlainGraphic.Create(FForm);
  Place(Control);
  var Windowed := TPlainControl.Create(FForm);
  Windowed.Parent := FForm;
  Windowed.SetBounds(60, 10, 40, 30);
  ShowForm;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  Control.Canvas.Brush.Color := clBlue;
  Control.Canvas.FillRect(Rect(10, 10, 20, 20));
  Windowed.Canvas.Brush.Color := clBlue;
  Windowed.Canvas.FillRect(Rect(10, 10, 20, 20));
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clBlue, 'drawn');
  FForm.Invalidate;
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clRed, 'the graphic one');
  CheckWindow(Round(75 * Scale), Round(25 * Scale), clBlue, 'the other');
end;

{ a rubber band }
procedure TCanvasPaintTests.Outside_InvertedTwice_IsGone;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  ShowForm;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  PatBlt(Control.Canvas.Handle, 10, 10, 10, 10, DSTINVERT);
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clAqua, 'inverted');
  PatBlt(Control.Canvas.Handle, 10, 10, 10, 10, DSTINVERT);
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clRed, 'as it was');
  CheckEquals(0, CanvasOverlays, 'nothing is kept');
end;

procedure TCanvasPaintTests.Outside_AfterInvalidate_IsPaintedOver;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  ShowForm;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  Control.Invalidate;
  Control.Canvas.Brush.Color := clBlue;
  Control.Canvas.FillRect(Rect(10, 10, 20, 20));
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clRed, 'painted after it');
end;

procedure TCanvasPaintTests.Outside_Measuring_KeepsNothing;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  ShowForm;
  DrawFrame;
  Check(Control.Canvas.TextWidth('text') > 0, 'measured');
  CheckEquals(0, CanvasOverlays, 'TextWidth');
  var Metrics: TTextMetricW;
  GetTextMetricsW(Control.Canvas.Handle, Metrics);
  Check(Metrics.tmHeight > 0, 'measured by the handle');
  DrawFrame;
  CheckEquals(0, CanvasOverlays, 'Handle, after a frame');
end;

procedure TCanvasPaintTests.ControlCanvas_DrawsInPaint;
begin
  var Own := TControlCanvas.Create;
  try
    var Control := TTestControl.Create(FForm);
    Own.Control := Control;
    Control.Painting := procedure(AControl: TTestControl)
      begin
        AControl.Fill2D(clWhite, Rect(0, 0, 40, 30));
        Own.Brush.Color := clRed;
        Own.FillRect(Rect(0, 0, 10, 30));
        AControl.Fill(clBlue, Rect(10, 0, 20, 30));
        { each keeps its own brush }
        PatBlt(Own.Handle, 20, 0, 5, 30, PATCOPY);
        PatBlt(AControl.Canvas.Handle, 25, 0, 5, 30, PATCOPY);
      end;
    Place(Control);
    for var I := 1 to 2 do
    begin
      Shoot(Control);
      CheckColor(5, 5, clRed, 'its own');
      CheckColor(15, 5, clBlue, 'Canvas');
      CheckColor(22, 5, clRed, 'its brush');
      CheckColor(27, 5, clBlue, 'the brush of Canvas');
      CheckColor(35, 5, clWhite, 'the ground');
    end;
  finally
    Own.Free;
  end;
end;

procedure TCanvasPaintTests.ControlCanvas_DrawsOutside;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  ShowForm;
  DrawFrame;
  var Scale := Vcl.Base.Controls.TWinControl(FForm).Scale;
  var Own := TControlCanvas.Create;
  try
    Own.Control := Control;
    Own.Brush.Color := clBlue;
    Own.FillRect(Rect(10, 10, 20, 20));
  finally
    Own.Free;
  end;
  DrawFrame;
  CheckWindow(Round(25 * Scale), Round(25 * Scale), clBlue, 'drawn');
  { on the form itself }
  Own := TControlCanvas.Create;
  try
    Own.Control := FForm;
    Own.Brush.Color := clLime;
    Own.FillRect(Rect(100, 100, 120, 120));
  finally
    Own.Free;
  end;
  CheckEquals(2, CanvasOverlays, 'the form''s');
end;

procedure TCanvasPaintTests.ControlCanvas_OutlivesTheControl;
begin
  var Own := TControlCanvas.Create;
  try
    var Control := TPlainControl.Create(FForm);
    Place(Control);
    Own.Control := Control;
    CheckTrue(Own.TextWidth('text') > 0, 'measures');
    CheckTrue(Own.HandleAllocated, 'on the control''s');
    Control.Free;
    CheckFalse(Own.HandleAllocated, 'let go');
    Own.Control := nil;
    CheckTrue(Own.TextWidth('text') > 0, 'measures alone');
  finally
    Own.Free;
  end;
end;

procedure TCanvasPaintTests.FormImage_IsTheClientArea;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  var Image := FForm.GetFormImage;
  try
    CheckEquals(FForm.ClientWidth, Image.Width);
    CheckEquals(FForm.ClientHeight, Image.Height);
    Check(Near(Image.Canvas.Pixels[30, 25], clRed, 2), 'the control: ' + ColorText(Image.Canvas.Pixels[30, 25]));
    Check(Near(Image.Canvas.Pixels[100, 100], Ground, 2), 'the form: ' + ColorText(Image.Canvas.Pixels[100, 100]));
  finally
    Image.Free;
  end;
end;

procedure TCanvasPaintTests.FormPrintArea_FollowsPrintScale;
begin
  Check(FForm.PrintScale = poProportional, 'the default');
  { a page of 4000 x 6000 at 600 dots an inch }
  var Area := FormPrintArea(poNone, 300, 200, 96, 4000, 6000, 600, 600);
  CheckEquals(300, Area.Width);
  CheckEquals(200, Area.Height);
  Area := FormPrintArea(poProportional, 300, 200, 96, 4000, 6000, 600, 600);
  CheckEquals(1875, Area.Width);
  CheckEquals(1250, Area.Height);
  Area := FormPrintArea(poPrintToFit, 300, 200, 96, 4000, 6000, 600, 600);
  CheckEquals(4000, Area.Width);
  CheckEquals(2667, Area.Height);
  Area := FormPrintArea(poPrintToFit, 200, 600, 96, 4000, 6000, 600, 600);
  CheckEquals(2000, Area.Width);
  CheckEquals(6000, Area.Height);
end;

var
  Page: TBitmap;
  PageTitle: string;

procedure PrintToPage(const ATitle: string; const APage: TProc<HDC>);
begin
  PageTitle := ATitle;
  APage(Page.Canvas.Handle);
end;

{ on a bitmap instead of a printer }
procedure TCanvasPaintTests.FormPrint_DrawsThePage;
begin
  var Control := TPlainControl.Create(FForm);
  Place(Control);
  FForm.Caption := 'The form';
  FForm.PrintScale := poNone;
  Page := TBitmap.Create;
  var Before := FormPrintHook;
  FormPrintHook := PrintToPage;
  try
    Page.PixelFormat := pf32bit;
    Page.SetSize(400, 300);
    Page.Canvas.FillRect(Rect(0, 0, 400, 300));
    FForm.Print;
    CheckEquals('The form', PageTitle);
    Check(Near(Page.Canvas.Pixels[30, 25], clRed, 2), 'the control: ' + ColorText(Page.Canvas.Pixels[30, 25]));
    Check(Near(Page.Canvas.Pixels[100, 190], Ground, 2), 'the form: ' + ColorText(Page.Canvas.Pixels[100, 190]));
    Check(Near(Page.Canvas.Pixels[350, 100], clWhite, 2), 'beside it: ' + ColorText(Page.Canvas.Pixels[350, 100]));
  finally
    FormPrintHook := Before;
    FreeAndNil(Page);
  end;
end;

procedure TCanvasPaintTests.TextEditor_LeavesTheScaleOfTheWindow;
begin
  { as a display at 150% does }
  FForm.Zoom := 1.5;
  var Editor := TTextEditor.Create(FForm);
  Editor.Parent := FForm;
  Editor.SetBounds(0, 0, 100, 60);
  Editor.Text := 'one';
  { drawn after the editor }
  var Mark := TPanel.Create(FForm);
  Mark.Parent := FForm;
  Mark.SetBounds(100, 60, 40, 30);
  Mark.BevelOuter := bvNone;
  Mark.Color := clRed;
  ShowForm;
  DrawFrame;
  var Unit_ := FForm.Scale;
  CheckWindow(Round(120 * Unit_), Round(75 * Unit_), clRed, 'the panel is where 150% puts it');
  Check(WindowColor(Round(120 * Unit_ / 1.5), Round(75 * Unit_ / 1.5)) <> clRed, 'and not where 100% would');
end;

initialization
  RegisterTest(TCanvasPaintTests);
end.
