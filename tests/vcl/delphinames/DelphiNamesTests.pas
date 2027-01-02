/// <summary>Delphi's names a converted third-party library asks for, used as Delphi code uses them.</summary>
unit DelphiNamesTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ActiveX,
  Winapi.Winsock2,
  Winapi.WinInet,
  Winapi.RichEdit,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  { the designer's units first: Vcl.Controls' and Vcl.Forms' names win over theirs }
  Vcl.Base.Controls,
  Vcl.FormFile.Design,
  Vcl.FormFile.Surface,
  Vcl.Designer,
  Vcl.Graphics,
  Vcl.Printers,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.Panel,
  Vcl.StdCtrls,
  Vcl.Bar,
  Vcl.ImgList,
  Vcl.Buttons,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.RadioGroup,
  Vcl.TabControl,
  Vcl.Memo,
  Vcl.DateTimePicker,
  Vcl.ScrollBox,
  Vcl.ScrollControl,
  System.TypInfo,
  DelphiGrid;
{$ENDREGION}

type
  TDelphiGraphicsTests = class(TTestCase)
  published
    procedure Polygon_FillsWithTheBrush;
    procedure FloodFill_StopsAtTheBorder;
    procedure BrushCopy_PutsTheBrushWhereTheColorWas;
    procedure CopyMode_IsTheRasterOperationOfCopyRect;
    procedure Monochrome_IsOneBitAndSurvivesAStream;
    procedure TransparentColor_IsTheBottomLeftPointUntilSet;
    procedure TransparentDraw_LeavesTheTargetWhereTheColorIs;
    procedure GetDIB_GivesTheHeaderAndThePoints;
    procedure Handle_OfABitmapCanBeGiven;
    procedure Handle_OfPenBrushFontCanBeGiven;
    procedure Frame3D_DrawsAndShrinks;
    procedure Graphic_DataAndPalette;
    procedure ControlCanvas_Measures;
    procedure Refresh_TakesTheObjectsOff;
    procedure PrinterFonts_AreThePrinters;
  end;

  TDelphiMenuTests = class(TTestCase)
  published
    procedure AutoCheck_TurnsTheMark;
    procedure AutoCheck_ItemGoneBeforeTheClick;
    procedure MenuItem_CountAddInsertRemove;
    procedure MenuItems_AddTakesAnItem;
    procedure AutoHotkeys_IsKept;
    procedure ImageList_WidthHeightAreTheSize;
    procedure ImageList_DrawsOnAGdiCanvas;
  end;

  TDelphiControlTests = class(TTestCase)
  private
    FLimited: Integer;
    FHintAsked: Boolean;
    procedure Limit(Sender: TObject; var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer);
    procedure ShowHint(var HintStr: string; var CanShow: Boolean; var HintInfo: THintInfo);
  published
    procedure GetParentForm_IsACustomForm;
    procedure DoubleBufferedAndHelpContext_OnAnyControl;
    procedure BiDiMode_OnAnyControl;
    procedure ChangeBiDiModeAlignment_SwapsTheSides;
    procedure Broadcast_ReachesChildrenUntilAnswered;
    procedure ConstrainedResize_HoldsTheSize;
    procedure Change_IsVirtualOnMemoAndDatePicker;
    procedure SpeedButton_StateAndNumGlyphs;
    procedure ComboStyle_TakesDelphisNames;
    procedure DockMessages_AreMessageSized;
    procedure FindDragTarget_NothingOffScreen;
    procedure OnShowHint_CanBeSet;
    procedure Grid_EditTextIsVirtual;
    procedure ComboItems_TakeAnyStrings;
    procedure ComboItems_KeepSortedAndTheForm;
    procedure ListItems_AssignStrings;
  end;

  TDelphiOleTests = class(TTestCase)
  published
    procedure DataObjectDropSourceEnum_Implement;
  end;

  { Screen's forms, the application's hooks and help, the form's scroll bars: Vcl.Forms as Delphi code uses it }
  TDelphiFormTests = class(TTestCase)
  private
    FHooked: Integer;
    FHookedWParam: NativeUInt;
    FHookTakes: Boolean;
    FHelpCommand: Integer;
    FHelpData: NativeInt;
    function Hook(var Message: TMessage): Boolean;
    function OtherHook(var Message: TMessage): Boolean;
    function Help(Command: Word; Data: THelpEventData; var CallHelp: Boolean): Boolean;
  protected
    procedure SetUp; override;
  published
    procedure ScreenForms_AreTFormsOnly;
    procedure ScreenActiveForm_IsATFormOrNil;
    procedure FormScrollBars_KeepTheirValues;
    procedure HookMainWindow_SeesTheMainFormsMessages;
    procedure TaskWindows_DisableAndEnable;
    procedure HelpContext_AsksOnHelp;
    procedure DesignerHook_Compiles;
    procedure FormDesigner_IsNilWithoutADesigner;
    procedure FormDesigner_GivesFreeNames;
    procedure FormDesigner_OnTheIdesSurface;
    procedure FormDesigner_HookOutlivesTheDesigner;
  end;

  TDelphiWin32Tests = class(TTestCase)
  published
    procedure Names_OfWinapiUnits;
    procedure EnumFonts_PassesAPointerOn;
    procedure EnumEnhMetaFile_TakesARectangle;
    procedure RichEdit_ReadsTheRecords;
    procedure ExtTextOut_IsTheFunction;
    procedure GetLocaleChar_IsAChar;
  end;

implementation

function NewBitmap(AWidth, AHeight: Integer; AColor: TColor): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(AWidth, AHeight);
  Result.Canvas.Brush.Color := AColor;
  Result.Canvas.FillRect(Rect(0, 0, AWidth, AHeight));
end;

{ ---- graphics ---- }

procedure TDelphiGraphicsTests.Refresh_TakesTheObjectsOff;
begin
  var Bitmap := NewBitmap(20, 20, clWhite);
  try
    var Canvas := Bitmap.Canvas;
    Canvas.Font.Name := 'Arial';
    Canvas.Brush.Color := clRed;
    Canvas.Pen.Color := clBlue;
    Canvas.Rectangle(0, 0, 20, 20);
    { reading Handle puts them on: looked at through the DC itself }
    var DC := Canvas.Handle;
    Canvas.Refresh;
    Chk.IsTrue(GetCurrentObject(DC, OBJ_FONT) = GetStockObject(SYSTEM_FONT), 'the stock font');
    Chk.IsTrue(GetCurrentObject(DC, OBJ_PEN) = GetStockObject(BLACK_PEN), 'the stock pen');
    Chk.IsTrue(GetCurrentObject(DC, OBJ_BRUSH) = GetStockObject(HOLLOW_BRUSH), 'the stock brush');
    { the canvas keeps its own and puts them on again }
    Canvas.Rectangle(2, 2, 18, 18);
    Chk.AreEqual(Integer(clRed), Integer(Canvas.Pixels[10, 10]), 'the brush');
    Chk.AreEqual(Integer(clBlue), Integer(Canvas.Pixels[2, 2]), 'the pen');
  finally
    Bitmap.Free;
  end;
  { without a device context: nothing to do }
  var Bare := TCanvas.Create;
  try
    Bare.Refresh;
    Chk.IsFalse(Bare.HandleAllocated, 'none is made');
  finally
    Bare.Free;
  end;
end;

procedure TDelphiGraphicsTests.PrinterFonts_AreThePrinters;
begin
  if Printer.Printers.Count = 0 then
  begin
    var Refused := False;
    try
      Printer.Fonts;
    except
      on EPrinter do
        Refused := True;
    end;
    Chk.IsTrue(Refused, 'without a printer there are no fonts');
    Exit;
  end;
  var Names: TStrings := Printer.Fonts;
  Chk.IsTrue(Names.Count > 0, 'the fonts');
  Chk.IsTrue(Names.IndexOf('Arial') >= 0, 'TrueType ones too');
  Chk.IsTrue(Printer.Fonts = Names, 'read once');
  var Count := Names.Count;
  Printer.PrinterIndex := Printer.PrinterIndex;
  Chk.AreEqual(Count, Printer.Fonts.Count, 'read again for the printer chosen');
end;

procedure TDelphiGraphicsTests.Polygon_FillsWithTheBrush;
begin
  var Bitmap := NewBitmap(20, 20, clWhite);
  try
    Bitmap.Canvas.Brush.Color := clRed;
    Bitmap.Canvas.Pen.Color := clBlue;
    Bitmap.Canvas.Polygon([Point(2, 2), Point(17, 2), Point(17, 17), Point(2, 17)]);
    Chk.AreEqual(Integer(clRed), Integer(Bitmap.Canvas.Pixels[10, 10]), 'inside');
    Chk.AreEqual(Integer(clBlue), Integer(Bitmap.Canvas.Pixels[2, 10]), 'the outline');
    Chk.AreEqual(Integer(clWhite), Integer(Bitmap.Canvas.Pixels[0, 0]), 'outside');
    Bitmap.Canvas.Pen.Color := clGreen;
    Bitmap.Canvas.Polyline([Point(0, 19), Point(19, 19)]);
    Chk.AreEqual(Integer(clGreen), Integer(Bitmap.Canvas.Pixels[5, 19]), 'Polyline');
  finally
    Bitmap.Free;
  end;
end;

procedure TDelphiGraphicsTests.FloodFill_StopsAtTheBorder;
begin
  var Bitmap := NewBitmap(20, 20, clWhite);
  try
    Bitmap.Canvas.Brush.Style := bsClear;
    Bitmap.Canvas.Pen.Color := clBlack;
    Bitmap.Canvas.Rectangle(4, 4, 16, 16);
    Bitmap.Canvas.Brush.Style := bsSolid;
    Bitmap.Canvas.Brush.Color := clBlue;
    Bitmap.Canvas.FloodFill(10, 10, clBlack, fsBorder);
    Chk.AreEqual(Integer(clBlue), Integer(Bitmap.Canvas.Pixels[10, 10]), 'filled');
    Chk.AreEqual(Integer(clWhite), Integer(Bitmap.Canvas.Pixels[1, 1]), 'not past the border');
    Bitmap.Canvas.Brush.Color := clYellow;
    Bitmap.Canvas.FloodFill(1, 1, clWhite, fsSurface);
    Chk.AreEqual(Integer(clYellow), Integer(Bitmap.Canvas.Pixels[18, 18]), 'the surface of one color');
    Chk.AreEqual(Integer(clBlue), Integer(Bitmap.Canvas.Pixels[10, 10]), 'the other color stays');
  finally
    Bitmap.Free;
  end;
end;

procedure TDelphiGraphicsTests.BrushCopy_PutsTheBrushWhereTheColorWas;
begin
  var Source := NewBitmap(10, 10, clFuchsia);
  var Target := NewBitmap(10, 10, clWhite);
  try
    Source.Canvas.Brush.Color := clGreen;
    Source.Canvas.FillRect(Rect(0, 0, 5, 10));
    Target.Canvas.Brush.Color := clYellow;
    Target.Canvas.BrushCopy(Rect(0, 0, 10, 10), Source, Rect(0, 0, 10, 10), clFuchsia);
    Chk.AreEqual(Integer(clGreen), Integer(Target.Canvas.Pixels[2, 5]), 'the picture');
    Chk.AreEqual(Integer(clYellow), Integer(Target.Canvas.Pixels[7, 5]), 'the brush where the color was');
  finally
    Source.Free;
    Target.Free;
  end;
end;

procedure TDelphiGraphicsTests.CopyMode_IsTheRasterOperationOfCopyRect;
begin
  var Source := NewBitmap(8, 8, clWhite);
  var Target := NewBitmap(8, 8, clRed);
  try
    Chk.AreEqual(Integer(cmSrcCopy), Integer(Target.Canvas.CopyMode), 'the default');
    Target.Canvas.CopyMode := cmNotSrcCopy;
    Target.Canvas.CopyRect(Rect(0, 0, 8, 8), Source.Canvas, Rect(0, 0, 8, 8));
    Chk.AreEqual(Integer(clBlack), Integer(Target.Canvas.Pixels[3, 3]), 'white inverted');
    Target.Canvas.CopyMode := cmSrcCopy;
    Target.Canvas.CopyRect(Rect(0, 0, 8, 8), Source.Canvas, Rect(0, 0, 8, 8));
    Chk.AreEqual(Integer(clWhite), Integer(Target.Canvas.Pixels[3, 3]), 'copied');
  finally
    Source.Free;
    Target.Free;
  end;
end;

procedure TDelphiGraphicsTests.Monochrome_IsOneBitAndSurvivesAStream;
begin
  var Bitmap := TBitmap.Create;
  var Loaded := TBitmap.Create;
  var Stream := TMemoryStream.Create;
  try
    Bitmap.Monochrome := True;
    Bitmap.SetSize(16, 8);
    Chk.IsTrue(Bitmap.Monochrome, 'kept');
    Chk.IsTrue(Bitmap.PixelFormat = pf1bit, 'one bit');
    Bitmap.Canvas.Brush.Color := clWhite;
    Bitmap.Canvas.FillRect(Rect(0, 0, 16, 8));
    Bitmap.Canvas.Brush.Color := clBlack;
    Bitmap.Canvas.FillRect(Rect(0, 0, 8, 8));
    Chk.AreEqual(Integer(clBlack), Integer(Bitmap.Canvas.Pixels[2, 2]), 'black');
    Chk.AreEqual(Integer(clWhite), Integer(Bitmap.Canvas.Pixels[12, 2]), 'white');

    Bitmap.SaveToStream(Stream);
    Stream.Position := 0;
    Loaded.LoadFromStream(Stream);
    Chk.AreEqual(16, Loaded.Width, 'width');
    Chk.AreEqual(8, Loaded.Height, 'height');
    Chk.IsTrue(Loaded.Monochrome, 'read as one bit');
    Chk.AreEqual(Integer(clBlack), Integer(Loaded.Canvas.Pixels[2, 2]), 'black read');
    Chk.AreEqual(Integer(clWhite), Integer(Loaded.Canvas.Pixels[12, 2]), 'white read');

    { drawn on a color bitmap: 0 is the canvas' text color, 1 its brush color (GDI's rule, Delphi's too) }
    var Color := NewBitmap(16, 8, clRed);
    try
      Color.Canvas.Font.Color := clBlue;
      Color.Canvas.Brush.Color := clYellow;
      Color.Canvas.Draw(0, 0, Loaded);
      Chk.AreEqual(Integer(clBlue), Integer(Color.Canvas.Pixels[2, 2]), 'black bits in the text color');
      Chk.AreEqual(Integer(clYellow), Integer(Color.Canvas.Pixels[12, 2]), 'white bits in the brush color');
    finally
      Color.Free;
    end;

    Bitmap.Monochrome := False;
    Chk.IsFalse(Bitmap.PixelFormat = pf1bit, 'color again');
  finally
    Stream.Free;
    Loaded.Free;
    Bitmap.Free;
  end;
end;

procedure TDelphiGraphicsTests.TransparentColor_IsTheBottomLeftPointUntilSet;
begin
  var Bitmap := NewBitmap(8, 8, clFuchsia);
  try
    Chk.IsTrue(Bitmap.TransparentMode = tmAuto, 'tmAuto to begin with');
    Chk.AreEqual(Integer(clFuchsia) or $02000000, Integer(Bitmap.TransparentColor), 'the bottom left point');
    Bitmap.TransparentColor := clLime;
    Chk.IsTrue(Bitmap.TransparentMode = tmFixed, 'setting the color fixes it');
    Chk.AreEqual(Integer(clLime), Integer(Bitmap.TransparentColor) and $FFFFFF, 'the color given');
    Bitmap.TransparentMode := tmAuto;
    Chk.AreEqual(Integer(clFuchsia), Integer(Bitmap.TransparentColor) and $FFFFFF, 'automatic again');
  finally
    Bitmap.Free;
  end;
end;

procedure TDelphiGraphicsTests.TransparentDraw_LeavesTheTargetWhereTheColorIs;
begin
  var Source := NewBitmap(10, 10, clFuchsia);
  var Target := NewBitmap(10, 10, clWhite);
  try
    Source.Canvas.Brush.Color := clGreen;
    Source.Canvas.FillRect(Rect(5, 0, 10, 5));
    Source.Transparent := True;
    Target.Canvas.Draw(0, 0, Source);
    Chk.AreEqual(Integer(clGreen), Integer(Target.Canvas.Pixels[7, 2]), 'the picture');
    Chk.AreEqual(Integer(clWhite), Integer(Target.Canvas.Pixels[2, 7]), 'the target shows through');

    Source.TransparentColor := clGreen;
    Target.Canvas.Brush.Color := clWhite;
    Target.Canvas.FillRect(Rect(0, 0, 10, 10));
    Target.Canvas.Draw(0, 0, Source);
    Chk.AreEqual(Integer(clWhite), Integer(Target.Canvas.Pixels[7, 2]), 'the fixed color is clear');
    Chk.AreEqual(Integer(clFuchsia), Integer(Target.Canvas.Pixels[2, 7]), 'the other is drawn');
  finally
    Source.Free;
    Target.Free;
  end;
end;

procedure TDelphiGraphicsTests.GetDIB_GivesTheHeaderAndThePoints;
var
  HeaderSize, ImageSize: DWORD;
begin
  var Bitmap := NewBitmap(5, 4, clRed);
  try
    GetDIBSizes(Bitmap.Handle, HeaderSize, ImageSize);
    Chk.AreEqual(SizeOf(TBitmapInfoHeader), Integer(HeaderSize), 'a 24-bit header has no colors');
    Chk.AreEqual(16 * 4, Integer(ImageSize), 'rows of 16 bytes (5 points of 3, to 4)');
    Chk.AreEqual(16, BytesPerScanline(5, 24, 32), 'BytesPerScanline');

    var Header: TBytes;
    var Points: TBytes;
    SetLength(Header, HeaderSize);
    SetLength(Points, ImageSize);
    Chk.IsTrue(GetDIB(Bitmap.Handle, 0, Header[0], Points[0]), 'GetDIB');
    var Info := PBitmapInfoHeader(@Header[0]);
    Chk.AreEqual(5, Info^.biWidth, 'width');
    Chk.AreEqual(4, Abs(Info^.biHeight), 'height');
    Chk.AreEqual(24, Info^.biBitCount, 'bits');
    { blue, green, red }
    Chk.AreEqual(0, Points[0], 'blue');
    Chk.AreEqual(0, Points[1], 'green');
    Chk.AreEqual(255, Points[2], 'red');
  finally
    Bitmap.Free;
  end;
end;

procedure TDelphiGraphicsTests.Handle_OfABitmapCanBeGiven;
begin
  var Source := NewBitmap(6, 3, clBlue);
  var Target := TBitmap.Create;
  try
    Chk.IsTrue(Source.HandleAllocated, 'allocated');
    Target.Handle := Source.ReleaseHandle;
    Chk.AreEqual(0, Source.Width, 'the source gave it up');
    Chk.AreEqual(6, Target.Width, 'width');
    Chk.AreEqual(3, Target.Height, 'height');
    Chk.AreEqual(Integer(clBlue), Integer(Target.Canvas.Pixels[1, 1]), 'the points');

    { a device bitmap is taken as well: its points are copied }
    var Screen := GetDC(0);
    var Device := CreateCompatibleBitmap(Screen, 4, 4);
    ReleaseDC(0, Screen);
    Target.Handle := Device;
    Chk.AreEqual(4, Target.Width, 'a device bitmap');
    Target.Canvas.Brush.Color := clRed;
    Target.Canvas.FillRect(Rect(0, 0, 4, 4));
    Chk.AreEqual(Integer(clRed), Integer(Target.Canvas.Pixels[1, 1]), 'drawn on');
  finally
    Source.Free;
    Target.Free;
  end;
end;

procedure TDelphiGraphicsTests.Handle_OfPenBrushFontCanBeGiven;
begin
  var Pen := TPen.Create;
  var Brush := TBrush.Create;
  var Font := TFont.Create;
  try
    Pen.Handle := CreatePen(PS_DOT, 1, RGB(1, 2, 3));
    Chk.AreEqual(Integer(RGB(1, 2, 3)), Integer(Pen.Color), 'the pen''s color');
    Chk.IsTrue(Pen.Style = psDot, 'the pen''s style');
    Chk.IsTrue(Pen.Handle <> 0, 'a handle again');

    Brush.Handle := CreateSolidBrush(RGB(4, 5, 6));
    Chk.AreEqual(Integer(RGB(4, 5, 6)), Integer(Brush.Color), 'the brush''s color');
    Chk.IsTrue(Brush.Style = bsSolid, 'the brush''s style');

    var Shape := Default(TLogFontW);
    Shape.lfHeight := -20;
    Shape.lfWeight := FW_BOLD;
    StrPCopy(Shape.lfFaceName, 'Arial');
    Font.Handle := CreateFontIndirectW(Shape);
    Chk.AreEqual('Arial', Font.Name, 'the font''s name');
    Chk.AreEqual(-20, Font.Height, 'the font''s height');
    Chk.IsTrue(fsBold in Font.Style, 'bold');
  finally
    Pen.Free;
    Brush.Free;
    Font.Free;
  end;
end;

procedure TDelphiGraphicsTests.Frame3D_DrawsAndShrinks;
begin
  var Bitmap := NewBitmap(20, 20, clWhite);
  try
    var Frame := Rect(0, 0, 20, 20);
    Frame3D(Bitmap.Canvas, Frame, clRed, clBlue, 2);
    Chk.AreEqual(2, Frame.Left, 'left');
    Chk.AreEqual(2, Frame.Top, 'top');
    Chk.AreEqual(18, Frame.Right, 'right');
    Chk.AreEqual(18, Frame.Bottom, 'bottom');
    Chk.AreEqual(Integer(clRed), Integer(Bitmap.Canvas.Pixels[0, 10]), 'the left edge');
    Chk.AreEqual(Integer(clRed), Integer(Bitmap.Canvas.Pixels[10, 1]), 'the top edge, second line');
    Chk.AreEqual(Integer(clBlue), Integer(Bitmap.Canvas.Pixels[19, 10]), 'the right edge');
    Chk.AreEqual(Integer(clBlue), Integer(Bitmap.Canvas.Pixels[10, 18]), 'the bottom edge, second line');
    Chk.AreEqual(Integer(clWhite), Integer(Bitmap.Canvas.Pixels[10, 10]), 'inside');
  finally
    Bitmap.Free;
  end;
end;

type
  TBitmapData = class(TBitmap)
  public
    procedure Write(AStream: TStream);
    procedure Read(AStream: TStream);
  end;

procedure TBitmapData.Write(AStream: TStream);
begin
  WriteData(AStream);
end;

procedure TBitmapData.Read(AStream: TStream);
begin
  ReadData(AStream);
end;

procedure TDelphiGraphicsTests.Graphic_DataAndPalette;
begin
  var Source := TBitmapData.Create;
  var Target := TBitmapData.Create;
  var Stream := TMemoryStream.Create;
  try
    Source.PixelFormat := pf24bit;
    Source.SetSize(7, 5);
    Source.Canvas.Brush.Color := clGreen;
    Source.Canvas.FillRect(Rect(0, 0, 7, 5));
    Source.Write(Stream);
    { something after the picture, as in a form's stream }
    var Mark: Integer := $1234;
    Stream.WriteBuffer(Mark, SizeOf(Mark));
    Stream.Position := 0;
    Target.Read(Stream);
    Chk.AreEqual(7, Target.Width, 'width');
    Chk.AreEqual(5, Target.Height, 'height');
    Chk.AreEqual(Integer(clGreen), Integer(Target.Canvas.Pixels[3, 3]), 'the points');
    Mark := 0;
    Stream.ReadBuffer(Mark, SizeOf(Mark));
    Chk.AreEqual($1234, Mark, 'the stream stands right after the picture');

    var Graphic: TGraphic := Target;
    Chk.IsTrue(Graphic.Palette = 0, 'no palette');
  finally
    Stream.Free;
    Source.Free;
    Target.Free;
  end;
end;

procedure TDelphiGraphicsTests.ControlCanvas_Measures;
begin
  var Panel := TPanel.Create(nil);
  var Canvas := TControlCanvas.Create;
  try
    Canvas.Control := Panel;
    Chk.IsTrue(Canvas.Control = Panel, 'the control');
    Canvas.Font.Name := 'Arial';
    Canvas.Font.Size := 10;
    var Narrow := Canvas.TextWidth('i');
    var Wide := Canvas.TextWidth('WWWW');
    Chk.IsTrue((Narrow > 0) and (Wide > Narrow * 4), Format('text measures (%d, %d)', [Narrow, Wide]));
    Chk.IsTrue(Canvas.HandleAllocated, 'made its DC');
    Canvas.FreeHandle;
    Chk.IsFalse(Canvas.HandleAllocated, 'let go');
    Chk.IsTrue(Canvas.TextHeight('X') > 0, 'and made again');
  finally
    Canvas.Free;
    Panel.Free;
  end;
end;

{ ---- menus and image lists ---- }

procedure TDelphiMenuTests.AutoCheck_TurnsTheMark;
begin
  var Menu := autofree TPopupMenu.Create(nil);
  var Item := Menu.Items.Root.AddItem('Grid');
  Chk.IsFalse(Assigned(Item.ClickHandler), 'nothing to run');
  Item.AutoCheck := True;
  Item.DoClick(Item);
  Chk.IsTrue(Item.Checked);
  { the way of a menu that closes first }
  var Click := Item.ClickHandler;
  Click(Item);
  Chk.IsFalse(Item.Checked);
  Item.GroupIndex := 1;
  Item.DoClick(Item);
  Item.DoClick(Item);
  Chk.IsTrue(Item.Checked, 'one of a group stays on');
end;

procedure TDelphiMenuTests.AutoCheck_ItemGoneBeforeTheClick;
begin
  var Menu := autofree TPopupMenu.Create(nil);
  var Item := Menu.Items.Root.AddItem('Grid');
  Item.AutoCheck := True;
  var Click := Item.ClickHandler;
  Menu.Items.Clear;
  Click(nil);
  Chk.AreEqual(0, Menu.Items.Count);
end;

procedure TDelphiMenuTests.MenuItem_CountAddInsertRemove;
begin
  var Menu := TPopupMenu.Create(nil);
  try
    var Parent := Menu.Items.Add;
    Parent.Caption := 'File';
    Chk.AreEqual(0, Parent.Count, 'no children');

    var First := TMenuItem.Create(nil);
    First.Caption := 'Open';
    Parent.Add(First);
    var Third := TMenuItem.Create(nil);
    Third.Caption := 'Exit';
    Parent.Add(Third);
    var Second := TMenuItem.Create(nil);
    Second.Caption := 'Save';
    Parent.Insert(1, Second);
    Chk.AreEqual(3, Parent.Count, 'three');
    Chk.AreEqual('Save', Parent.Items[1].Caption, 'inserted in the middle');
    Chk.AreEqual(2, Parent.IndexOf(Third), 'IndexOf');
    Chk.IsTrue(Second.Parent = Parent, 'the parent');

    Parent.Remove(Second);
    Chk.AreEqual(2, Parent.Count, 'removed');
    Chk.AreEqual(-1, Parent.IndexOf(Second), 'not of this menu any more');
    Second.Free;

    Parent.Delete(0);
    Chk.AreEqual('Exit', Parent.Items[0].Caption, 'deleted the first');
    Parent.Clear;
    Chk.AreEqual(0, Parent.Count, 'cleared');
  finally
    Menu.Free;
  end;
end;

procedure TDelphiMenuTests.MenuItems_AddTakesAnItem;
begin
  var Menu := TPopupMenu.Create(nil);
  var Other := TPopupMenu.Create(nil);
  try
    var Item := TMenuItem.Create(nil);
    Item.Caption := 'One';
    Menu.Items.Add(Item);
    Chk.AreEqual(1, Menu.Items.Count, 'added');
    Chk.IsTrue(Menu.Items[0] = Item, 'the same item');
    { from one menu to another }
    Other.Items.Add(Item);
    Chk.AreEqual(0, Menu.Items.Count, 'moved away');
    Chk.AreEqual(1, Other.Items.Count, 'moved to');
    var Front := TMenuItem.Create(nil);
    Other.Items.Insert(0, Front);
    Chk.AreEqual(1, Other.Items.IndexOf(Item), 'Insert before it');
  finally
    Other.Free;
    Menu.Free;
  end;
end;

procedure TDelphiMenuTests.AutoHotkeys_IsKept;
begin
  var Menu := TPopupMenu.Create(nil);
  try
    Chk.IsTrue(Menu.AutoHotkeys = maManual, 'the menu never numbers its captions');
    Menu.AutoHotkeys := maAutomatic;
    Chk.IsTrue(Menu.AutoHotkeys = maAutomatic, 'kept');
    var Item := Menu.Items.Add;
    Chk.IsTrue(Item.AutoHotkeys = maParent, 'an item follows its parent');
    Item.AutoHotkeys := maManual;
    Chk.IsTrue(Item.AutoHotkeys = maManual, 'kept on the item');
    Item.HelpContext := 12;
    Chk.AreEqual(12, Integer(Item.HelpContext), 'HelpContext kept');
  finally
    Menu.Free;
  end;
end;

procedure TDelphiMenuTests.ImageList_WidthHeightAreTheSize;
begin
  var Images := TImageList.Create(nil);
  try
    Chk.AreEqual(16, Images.Width, 'width');
    Chk.AreEqual(16, Images.Height, 'height');
    Images.Width := 24;
    Chk.AreEqual(24, Images.Size, 'the size');
    Chk.AreEqual(24, Images.Height, 'a square');
    Images.Size := 32;
    Chk.AreEqual(32, Images.Width, 'from the size');
  finally
    Images.Free;
  end;
end;

procedure TDelphiMenuTests.ImageList_DrawsOnAGdiCanvas;
begin
  var Images := TImageList.Create(nil);
  var Bitmap := NewBitmap(40, 20, clWhite);
  try
    Images.Color := clBlack;
    var Item := Images.Items.Add;
    Item.ViewBoxW := 24;
    Item.ViewBoxH := 24;
    Item.PathData := 'M0 0H24V24H0Z';
    Images.Draw(Bitmap.Canvas, 2, 2, 0);
    Chk.AreEqual(Integer(clBlack), Integer(Bitmap.Canvas.Pixels[10, 10]), 'the picture');
    Chk.AreEqual(Integer(clWhite), Integer(Bitmap.Canvas.Pixels[19, 10]), 'only its square');
    Images.Draw(Bitmap.Canvas, 22, 2, 0, False);
    var Pale := Bitmap.Canvas.Pixels[30, 10];
    Chk.IsTrue((Pale <> clBlack) and (Pale <> clWhite), Format('a disabled one is pale (%.6x)', [Integer(Pale)]));
    { out of range: nothing, no error }
    Images.Draw(Bitmap.Canvas, 0, 0, 5);
    Chk.AreEqual(Integer(clWhite), Integer(Bitmap.Canvas.Pixels[0, 0]), 'no picture of that number');
  finally
    Bitmap.Free;
    Images.Free;
  end;
end;

{ ---- controls ---- }

const
  WM_ASKED = WM_USER + 100;

type
  TAsked = class(TCustomControl)
  public
    Count: Integer;
    Answer: Integer;
    procedure WMAsked(var Message: TMessage); message WM_ASKED;
  end;

  TLimited = class(TCustomControl)
  protected
    procedure ConstrainedResize(var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer); override;
  end;

  TCountingMemo = class(TMemo)
  public
    Changes: Integer;
    procedure Edited;
  protected
    procedure Change; override;
  end;

  TCountingPicker = class(TDateTimePicker)
  public
    Changes: Integer;
    procedure Edited;
  protected
    procedure Change; override;
  end;

  TStateButton = class(TSpeedButton)
  public
    function State: TButtonState;
    function Now: TButtonState;
  end;

  TTextGrid = class(TStringGrid)
  public
    Asked, Told: Integer;
    function Ask(ACol, ARow: Integer): string;
    procedure Tell(ACol, ARow: Integer; const AValue: string);
  protected
    function GetEditText(ACol, ARow: Longint): string; override;
    procedure SetEditText(ACol, ARow: Longint; const Value: string); override;
  end;

procedure TAsked.WMAsked(var Message: TMessage);
begin
  Inc(Count);
  Message.Result := Answer;
end;

procedure TLimited.ConstrainedResize(var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer);
begin
  inherited;
  MinWidth := 50;
end;

procedure TCountingMemo.Change;
begin
  Inc(Changes);
  inherited;
end;

procedure TCountingMemo.Edited;
begin
  DoChange;
end;

procedure TCountingPicker.Change;
begin
  Inc(Changes);
  inherited;
end;

procedure TCountingPicker.Edited;
begin
  DoChange;
end;

function TStateButton.State: TButtonState;
begin
  Result := FState;
end;

function TStateButton.Now: TButtonState;
begin
  Result := CurrentState;
end;

function TTextGrid.GetEditText(ACol, ARow: Longint): string;
begin
  Inc(Asked);
  Result := inherited GetEditText(ACol, ARow);
end;

procedure TTextGrid.SetEditText(ACol, ARow: Longint; const Value: string);
begin
  Inc(Told);
  inherited;
end;

function TTextGrid.Ask(ACol, ARow: Integer): string;
begin
  Result := GetEditText(ACol, ARow);
end;

procedure TTextGrid.Tell(ACol, ARow: Integer; const AValue: string);
begin
  SetEditText(ACol, ARow, AValue);
end;

procedure TDelphiControlTests.Limit(Sender: TObject; var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer);
begin
  Inc(FLimited);
  MaxHeight := 40;
end;

procedure TDelphiControlTests.ShowHint(var HintStr: string; var CanShow: Boolean; var HintInfo: THintInfo);
begin
  FHintAsked := True;
end;

procedure TDelphiControlTests.GetParentForm_IsACustomForm;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Panel := TPanel.Create(Form);
    Panel.Parent := Form;
    var Button := TButton.Create(Form);
    Button.Parent := Panel;
    { as Delphi code has it }
    var Found: TCustomForm := GetParentForm(Button);
    Chk.IsTrue(Found = Form, 'the form of a control in a panel');
    Found := ValidParentForm(Panel);
    Chk.IsTrue(Found = Form, 'ValidParentForm');
    var Loose := TPanel.Create(nil);
    try
      Chk.IsTrue(GetParentForm(Loose) = nil, 'none without a form');
    finally
      Loose.Free;
    end;
  finally
    Form.Free;
  end;
end;

procedure TDelphiControlTests.DoubleBufferedAndHelpContext_OnAnyControl;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Panel := TPanel.Create(Form);
    Panel.Parent := Form;
    var Control: TWinControl := Panel;
    Control.DoubleBuffered := True;
    Chk.IsTrue(Control.DoubleBuffered, 'kept on a control');
    Control.DoubleBuffered := False;
    Chk.IsFalse(Panel.DoubleBuffered, 'the control''s own flag');
    Control.HelpContext := 7;
    Chk.AreEqual(7, Integer(Control.HelpContext), 'HelpContext of a control');

    Control := Form;
    Control.DoubleBuffered := True;
    Chk.IsTrue(Form.DoubleBuffered, 'kept on a form');
    Control.DoubleBuffered := False;
    Chk.IsFalse(Control.DoubleBuffered, 'and read back');
    Form.HelpContext := 9;
    Chk.AreEqual(9, Integer(Form.HelpContext), 'HelpContext of a form');
    Chk.AreEqual(9, Integer(Control.HelpContext), 'the same through TWinControl');

    Chk.IsTrue(Panel.GetTopParentHandle = Form.Handle, 'GetTopParentHandle is the form''s window');
  finally
    Form.Free;
  end;
end;

type
  { as a ported grid draws its cells }
  TReading = class(TCustomControl)
  public
    function AlignmentHere: TAlignment;
    function ReadsAs(AControl: TControl): Boolean;
  end;

function TReading.AlignmentHere: TAlignment;
begin
  Result := taLeftJustify;
  if UseRightToLeftAlignment then
    ChangeBiDiModeAlignment(Result);
end;

function TReading.ReadsAs(AControl: TControl): Boolean;
begin
  Result := BiDiMode = AControl.BiDiMode;
end;

procedure TDelphiControlTests.BiDiMode_OnAnyControl;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Reading := TReading.Create(Form);
    Reading.Parent := Form;
    var Button := TButton.Create(Form);
    Button.Parent := Form;
    var Control: TControl := Button;
    Chk.IsTrue(Control.BiDiMode = bdLeftToRight, 'left to right until set');
    Chk.IsTrue(Reading.AlignmentHere = taLeftJustify, 'nothing swapped');
    Reading.BiDiMode := bdRightToLeft;
    Chk.IsTrue(Reading.AlignmentHere = taRightJustify, 'swapped');
    Chk.IsFalse(Reading.ReadsAs(Button), 'read through another control');
    Control.BiDiMode := bdRightToLeft;
    Chk.IsTrue(Button.BiDiMode = bdRightToLeft, 'the control''s own');
    Chk.IsTrue(Reading.ReadsAs(Button), 'and read again');

    Control := Form;
    Control.BiDiMode := bdRightToLeftNoAlign;
    Chk.IsTrue(Form.BiDiMode = bdRightToLeftNoAlign, 'a form''s');
    Chk.IsTrue(Control.BiDiMode = bdRightToLeftNoAlign, 'the same through TControl');
  finally
    Form.Free;
  end;
end;

procedure TDelphiControlTests.ChangeBiDiModeAlignment_SwapsTheSides;
begin
  var Alignment: TAlignment := taLeftJustify;
  ChangeBiDiModeAlignment(Alignment);
  Chk.IsTrue(Alignment = taRightJustify, 'left to right');
  ChangeBiDiModeAlignment(Alignment);
  Chk.IsTrue(Alignment = taLeftJustify, 'and back');
  Alignment := taCenter;
  ChangeBiDiModeAlignment(Alignment);
  Chk.IsTrue(Alignment = taCenter, 'the middle stays');
end;

procedure TDelphiControlTests.Broadcast_ReachesChildrenUntilAnswered;
var
  Message: TMessage;
begin
  var Panel := TPanel.Create(nil);
  try
    var First := TAsked.Create(Panel);
    First.Parent := Panel;
    var Second := TAsked.Create(Panel);
    Second.Parent := Panel;

    Message := Default(TMessage);
    Message.Msg := WM_ASKED;
    Panel.Broadcast(Message);
    Chk.AreEqual(1, First.Count, 'the first child');
    Chk.AreEqual(1, Second.Count, 'the second child');

    First.Answer := 1;
    Message := Default(TMessage);
    Message.Msg := WM_ASKED;
    Panel.Broadcast(Message);
    Chk.AreEqual(2, First.Count, 'the first again');
    Chk.AreEqual(1, Second.Count, 'not past the one that answered');
    Chk.AreEqual(1, Integer(Message.Result), 'its answer');
  finally
    Panel.Free;
  end;
end;

procedure TDelphiControlTests.ConstrainedResize_HoldsTheSize;
begin
  var Panel := TPanel.Create(nil);
  try
    var Limited := TLimited.Create(Panel);
    Limited.Parent := Panel;
    Limited.SetBounds(0, 0, 100, 100);
    Limited.Width := 10;
    Chk.AreEqual(50, Limited.Width, 'the override''s least width');

    FLimited := 0;
    Limited.OnConstrainedResize := Limit;
    Limited.Height := 90;
    Chk.IsTrue(FLimited > 0, 'OnConstrainedResize asked');
    Chk.AreEqual(40, Limited.Height, 'the event''s greatest height');
    Limited.OnConstrainedResize := nil;

    Limited.Constraints.MaxWidth := 70;
    Limited.Width := 200;
    Chk.AreEqual(70, Limited.Width, 'Constraints of a control');
    Limited.Constraints.MaxWidth := 0;
    Limited.Width := 200;
    Chk.AreEqual(200, Limited.Width, 'no limit');
  finally
    Panel.Free;
  end;
end;

procedure TDelphiControlTests.Change_IsVirtualOnMemoAndDatePicker;
begin
  var Memo := TCountingMemo.Create(nil);
  var Picker := TCountingPicker.Create(nil);
  try
    Memo.Edited;
    Chk.AreEqual(1, Memo.Changes, 'the memo''s Change');
    Picker.Edited;
    Chk.AreEqual(1, Picker.Changes, 'the date picker''s Change');
  finally
    Picker.Free;
    Memo.Free;
  end;
end;

procedure TDelphiControlTests.SpeedButton_StateAndNumGlyphs;
begin
  var Button := TStateButton.Create(nil);
  try
    Chk.AreEqual(1, Integer(Button.NumGlyphs), 'one picture to begin with');
    Button.NumGlyphs := 4;
    Chk.AreEqual(4, Integer(Button.NumGlyphs), 'kept');
    Chk.IsTrue(Button.Now = bsUp, 'up');
    Button.GroupIndex := 1;
    Button.Down := True;
    Chk.IsTrue(Button.State = bsExclusive, 'FState of a button that stays down');
    Button.Down := False;
    Chk.IsTrue(Button.State = bsUp, 'up again');
    Button.Enabled := False;
    Chk.IsTrue(Button.Now = bsDisabled, 'disabled');
  finally
    Button.Free;
  end;
end;

procedure TDelphiControlTests.ComboStyle_TakesDelphisNames;
begin
  var Combo := TComboBox.Create(nil);
  try
    Combo.Style := csDropDownList;
    Chk.IsTrue(Combo.Style = cbsDropDownList, 'csDropDownList');
    var Style: TComboBoxStyle := csDropDown;
    Combo.Style := Style;
    Chk.IsTrue(Combo.Style = cbsDropDown, 'csDropDown through TComboBoxStyle');
  finally
    Combo.Free;
  end;
end;

procedure TDelphiControlTests.DockMessages_AreMessageSized;
begin
  Chk.AreEqual(SizeOf(TMessage), SizeOf(TCMDockClient), 'TCMDockClient');
  Chk.AreEqual(SizeOf(TMessage), SizeOf(TCMUnDockClient), 'TCMUnDockClient');
  Chk.AreEqual(SizeOf(TMessage), SizeOf(TCMFloat), 'TCMFloat');
  Chk.AreEqual(SizeOf(TMessage), SizeOf(TCMDockNotification), 'TCMDockNotification');
end;

procedure TDelphiControlTests.FindDragTarget_NothingOffScreen;
begin
  Chk.IsTrue(FindDragTarget(Point(-30000, -30000), True) = nil, 'nothing there');
end;

procedure TDelphiControlTests.OnShowHint_CanBeSet;
begin
  var Before := Application.OnShowHint;
  try
    Application.OnShowHint := ShowHint;
    Chk.IsTrue(Assigned(Application.OnShowHint), 'set');
  finally
    Application.OnShowHint := Before;
  end;
end;

procedure TDelphiControlTests.Grid_EditTextIsVirtual;
begin
  var Grid := TTextGrid.Create(nil);
  try
    Grid.ColCount := 3;
    Grid.RowCount := 3;
    Grid.Cells[1, 1] := 'text';
    Chk.AreEqual('text', Grid.Ask(1, 1), 'the cell''s text');
    Chk.AreEqual(1, Grid.Asked, 'the override ran');
    Grid.Tell(1, 1, 'new');
    Chk.AreEqual(1, Grid.Told, 'SetEditText''s override ran');
  finally
    Grid.Free;
  end;
end;

procedure TDelphiControlTests.ComboItems_TakeAnyStrings;
begin
  var Form := TForm.CreateNew(nil);
  var Names := TStringList.Create;
  try
    var Combo := TComboBox.Create(Form);
    Combo.Parent := Form;
    Combo.Items := Screen.Fonts;
    Chk.IsTrue(Combo.Items.Count > 0, 'the fonts');
    Chk.AreEqual(Screen.Fonts.Text, Combo.Items.Text, 'each of them');

    { a copy: the source stays its owner's }
    Names.AddObject('pear', Form);
    Names.Add('apple');
    Combo.Items := Names;
    Names.Clear;
    Chk.AreEqual('pear,apple', Combo.Items.CommaText, 'the lines, in their order');
    Chk.IsTrue(Combo.Items.Objects[0] = Form, 'and their objects');

    { as Delphi code holds it }
    var Lines: TStrings := Combo.Items;
    Lines.Add('fig');
    Chk.AreEqual(3, Combo.Items.Count, 'the combo''s own list');

    var Memo := TMemo.Create(Form);
    Memo.Parent := Form;
    Memo.Lines := Combo.Items;
    Chk.AreEqual(3, Memo.Lines.Count, 'a memo from a combo');
    Memo.Lines.Delete(0);
    Combo.Items := Memo.Lines;
    Chk.AreEqual('apple,fig', Combo.Items.CommaText, 'a combo from a memo');
  finally
    Names.Free;
    Form.Free;
  end;
end;

procedure TDelphiControlTests.ComboItems_KeepSortedAndTheForm;
const
  FormText = 'format 1'#10#10'form Sample: TSample {'#10'  Pick: TComboBox {'#10'    Items = """'#10 +
    '      pear'#10'      apple'#10'      """'#10'  }'#10'}'#10;
begin
  Chk.IsTrue(GetTypeData(GetPropInfo(TComboBox, 'Items')^.PropType)^.ClassType = TStrings, 'published as TStrings');

  var Surface := TFormSurface.Create(nil);
  var Designed := TDesignedForm.Create(Surface, FormText, 'Sample.form', []);
  try
    Chk.AreEqual(0, Length(Designed.Diagnostics), 'the form file is read');
    var Combo := Surface.FindComponent('Pick') as TComboBox;
    Chk.AreEqual('pear,apple', Combo.Items.CommaText, 'the items of the form file');
    var Saved := Designed.Save;
    Chk.IsTrue(Pos('    Items = """'#10'      pear'#10'      apple'#10, Saved.Replace(#13, '')) > 0, 'written as they were: ' + Saved);

    Combo.Sorted := True;
    Chk.AreEqual('apple,pear', Combo.Items.CommaText, 'sorted');
    var Names := TStringList.Create;
    try
      Names.CommaText := 'plum,fig,kiwi';
      Combo.Items := Names;
    finally
      Names.Free;
    end;
    Chk.AreEqual('fig,kiwi,plum', Combo.Items.CommaText, 'a sorted combo stays sorted');
  finally
    Designed.Free;
    Surface.Free;
  end;
end;

procedure TDelphiControlTests.ListItems_AssignStrings;
begin
  var Form := TForm.CreateNew(nil);
  var Names := TStringList.Create;
  try
    Names.AddObject('one', Form);
    Names.Add('two');

    var List := TListBox.Create(Form);
    List.Parent := Form;
    List.Items.Add('old');
    List.Items.Assign(Names);
    Chk.AreEqual('one,two', List.Strings.CommaText, 'a list box');
    Chk.IsTrue(List.Strings.Objects[0] = Form, 'its objects');

    var Radio := TRadioGroup.Create(Form);
    Radio.Parent := Form;
    Radio.Items.Add('old');
    Radio.Items.Assign(Names);
    Chk.AreEqual(2, Radio.Items.Count, 'a radio group');
    Chk.AreEqual('two', Radio.Items[1].Caption, 'its captions');

    var Tabs := TTabControl.Create(Form);
    Tabs.Parent := Form;
    Tabs.Tabs.Assign(Names);
    Chk.AreEqual(2, Tabs.Tabs.Count, 'a tab control');
    Chk.AreEqual('one', Tabs.Tabs[0].Caption, 'its captions');
  finally
    Names.Free;
    Form.Free;
  end;
end;

{ ---- OLE ---- }

type
  TTestData = class(TInterfacedObject, IDataObject)
    function GetData(const formatetcIn: TFormatEtc; out medium: TStgMedium): HResult; stdcall;
    function GetDataHere(const formatetc: TFormatEtc; out medium: TStgMedium): HResult; stdcall;
    function QueryGetData(const formatetc: TFormatEtc): HResult; stdcall;
    function GetCanonicalFormatEtc(const formatetc: TFormatEtc; out formatetcOut: TFormatEtc): HResult; stdcall;
    function SetData(const formatetc: TFormatEtc; var medium: TStgMedium; fRelease: BOOL): HResult; stdcall;
    function EnumFormatEtc(dwDirection: Longint; out enumFormatEtc: IEnumFormatEtc): HResult; stdcall;
    function DAdvise(const formatetc: TFormatEtc; advf: Longint; const advSink: IAdviseSink;
      out dwConnection: Longint): HResult; stdcall;
    function DUnadvise(dwConnection: Longint): HResult; stdcall;
    function EnumDAdvise(out enumAdvise: IEnumStatData): HResult; stdcall;
  end;

  TTestSource = class(TInterfacedObject, IDropSource)
    function QueryContinueDrag(fEscapePressed: BOOL; grfKeyState: Longint): HResult; stdcall;
    function GiveFeedback(dwEffect: Longint): HResult; stdcall;
  end;

  TTestEnum = class(TInterfacedObject, IEnumFormatEtc)
  private
    FAt: Integer;
  public
    function Next(celt: Longint; out elt; pceltFetched: PLongint): HResult; stdcall;
    function Skip(celt: Longint): HResult; stdcall;
    function Reset: HResult; stdcall;
    function Clone(out Enum: IEnumFormatEtc): HResult; stdcall;
  end;

function TTestData.GetData(const formatetcIn: TFormatEtc; out medium: TStgMedium): HResult;
begin
  Result := E_NOTIMPL;
end;

function TTestData.GetDataHere(const formatetc: TFormatEtc; out medium: TStgMedium): HResult;
begin
  Result := E_NOTIMPL;
end;

function TTestData.QueryGetData(const formatetc: TFormatEtc): HResult;
begin
  Result := if formatetc.cfFormat = CF_UNICODETEXT then S_OK else S_FALSE;
end;

function TTestData.GetCanonicalFormatEtc(const formatetc: TFormatEtc; out formatetcOut: TFormatEtc): HResult;
begin
  Result := E_NOTIMPL;
end;

function TTestData.SetData(const formatetc: TFormatEtc; var medium: TStgMedium; fRelease: BOOL): HResult;
begin
  Result := E_NOTIMPL;
end;

function TTestData.EnumFormatEtc(dwDirection: Longint; out enumFormatEtc: IEnumFormatEtc): HResult;
begin
  enumFormatEtc := TTestEnum.Create;
  Result := S_OK;
end;

function TTestData.DAdvise(const formatetc: TFormatEtc; advf: Longint; const advSink: IAdviseSink;
  out dwConnection: Longint): HResult;
begin
  Result := E_NOTIMPL;
end;

function TTestData.DUnadvise(dwConnection: Longint): HResult;
begin
  Result := E_NOTIMPL;
end;

function TTestData.EnumDAdvise(out enumAdvise: IEnumStatData): HResult;
begin
  Result := E_NOTIMPL;
end;

function TTestSource.QueryContinueDrag(fEscapePressed: BOOL; grfKeyState: Longint): HResult;
begin
  Result := if fEscapePressed then DRAGDROP_S_CANCEL else S_OK;
end;

function TTestSource.GiveFeedback(dwEffect: Longint): HResult;
begin
  Result := DRAGDROP_S_USEDEFAULTCURSORS;
end;

function TTestEnum.Next(celt: Longint; out elt; pceltFetched: PLongint): HResult;
begin
  if (FAt > 0) or (celt < 1) then
  begin
    if Assigned(pceltFetched) then
      pceltFetched^ := 0;
    Exit(S_FALSE);
  end;
  var Format := Default(TFormatEtc);
  Format.cfFormat := CF_UNICODETEXT;
  Format.dwAspect := DVASPECT_CONTENT;
  Format.lindex := -1;
  Format.tymed := TYMED_HGLOBAL;
  TFormatEtc(elt) := Format;
  Inc(FAt);
  if Assigned(pceltFetched) then
    pceltFetched^ := 1;
  Result := S_OK;
end;

function TTestEnum.Skip(celt: Longint): HResult;
begin
  Inc(FAt, celt);
  Result := S_OK;
end;

function TTestEnum.Reset: HResult;
begin
  FAt := 0;
  Result := S_OK;
end;

function TTestEnum.Clone(out Enum: IEnumFormatEtc): HResult;
begin
  Result := E_NOTIMPL;
end;

procedure TDelphiOleTests.DataObjectDropSourceEnum_Implement;
begin
  var Data: IDataObject := TTestData.Create;
  var Source: IDropSource := TTestSource.Create;

  var Asked := Default(TFormatEtc);
  Asked.cfFormat := CF_UNICODETEXT;
  Chk.IsTrue(Data.QueryGetData(Asked) = S_OK, 'QueryGetData');
  Chk.IsTrue(Source.QueryContinueDrag(True, 0) = DRAGDROP_S_CANCEL, 'QueryContinueDrag');

  var Formats: IEnumFormatEtc;
  Chk.IsTrue(Data.EnumFormatEtc(DATADIR_GET, Formats) = S_OK, 'EnumFormatEtc');
  var Got: TFormatEtc;
  var Fetched: Longint := 0;
  Chk.IsTrue(Formats.Next(1, Got, @Fetched) = S_OK, 'Next');
  Chk.AreEqual(1, Fetched, 'one format');
  Chk.AreEqual(CF_UNICODETEXT, Got.cfFormat, 'the format');
  Chk.IsTrue(Formats.Next(1, Got, @Fetched) = S_FALSE, 'no more');

  { Delphi's form of the call compiles: not run (it would start a drag) }
  var Effect: Longint := 0;
  if Fetched < 0 then
    DoDragDrop(Data, Source, DROPEFFECT_COPY, Effect);
end;

{ ---- forms ---- }

const
  HookTestMessage = WM_APP + 900;

type
  { as a converted form has it: its own scroll bars by Delphi's names }
  TScrollBarForm = class(TForm)
  public
    procedure UseBars;
  end;

procedure TScrollBarForm.UseBars;
begin
  HorzScrollBar.Tracking := True;
  VertScrollBar.Position := 0;
end;

procedure TDelphiFormTests.SetUp;
begin
  { forms are shown: never the foreground }
  Application.Unattended := True;
  FHooked := 0;
  FHookedWParam := 0;
  FHookTakes := False;
  FHelpCommand := -1;
  FHelpData := -1;
end;

function TDelphiFormTests.Hook(var Message: TMessage): Boolean;
begin
  Result := False;
  if Message.Msg = HookTestMessage then
  begin
    Inc(FHooked);
    FHookedWParam := Message.WParam;
    if FHookTakes then
    begin
      Message.Result := 99;
      Result := True;
    end;
  end;
end;

function TDelphiFormTests.OtherHook(var Message: TMessage): Boolean;
begin
  Result := False;
  if Message.Msg = HookTestMessage then
    Inc(FHooked, 100);
end;

function TDelphiFormTests.Help(Command: Word; Data: THelpEventData; var CallHelp: Boolean): Boolean;
begin
  FHelpCommand := Command;
  FHelpData := Data;
  CallHelp := False;
  Result := True;
end;

procedure TDelphiFormTests.ScreenForms_AreTFormsOnly;
begin
  var FormsBefore := Screen.FormCount;
  var CustomBefore := Screen.CustomFormCount;
  var AllBefore := Screen.WinFormCount;
  { Screen lists the forms Application owns }
  var Form := TForm.CreateNew(Application);
  var Dialog := TDialog.CreateNew(Application);
  var Plain := TWinForm.CreateNew(Application);
  try
    Chk.AreEqual(FormsBefore + 1, Screen.FormCount, 'FormCount counts the TForm alone');
    Chk.AreEqual(CustomBefore + 2, Screen.CustomFormCount, 'CustomFormCount counts the TCustomForms');
    Chk.AreEqual(AllBefore + 3, Screen.WinFormCount, 'WinFormCount counts every form');

    var FormSeen := False;
    var OthersSeen := False;
    for var I := 0 to Screen.FormCount - 1 do
    begin
      { as Delphi code has it }
      var Each: TForm := Screen.Forms[I];
      Chk.IsTrue(Each.InheritsFrom(TForm), 'Forms holds TForms');
      if Each = Form then
        FormSeen := True;
      if (TObject(Each) = Dialog) or (TObject(Each) = Plain) then
        OthersSeen := True;
    end;
    Chk.IsTrue(FormSeen, 'the TForm is in Forms');
    Chk.IsFalse(OthersSeen, 'a dialog or a plain window form is not in Forms');

    var DialogSeen := False;
    var PlainSeen := False;
    FormSeen := False;
    for var I := 0 to Screen.CustomFormCount - 1 do
    begin
      var Each: TCustomForm := Screen.CustomForms[I];
      if Each = Form then
        FormSeen := True;
      if Each = Dialog then
        DialogSeen := True;
      if TObject(Each) = Plain then
        PlainSeen := True;
    end;
    Chk.IsTrue(FormSeen and DialogSeen, 'CustomForms holds the form and the dialog');
    Chk.IsFalse(PlainSeen, 'a plain window form is not in CustomForms');

    PlainSeen := False;
    for var I := 0 to Screen.WinFormCount - 1 do
      if Screen.WinForms[I] = Plain then
        PlainSeen := True;
    Chk.IsTrue(PlainSeen, 'WinForms holds every form');

    var Raised := False;
    try
      Screen.Forms[Screen.FormCount].Tag := 1;
    except
      on EListError do
        Raised := True;
    end;
    Chk.IsTrue(Raised, 'Forms[FormCount] is out of bounds');
  finally
    Plain.Free;
    Dialog.Free;
    Form.Free;
  end;
  Chk.AreEqual(FormsBefore, Screen.FormCount, 'gone with the form');
end;

procedure TDelphiFormTests.ScreenActiveForm_IsATFormOrNil;
begin
  var Form := TForm.CreateNew(Application);
  var Dialog := TDialog.CreateNew(Application);
  try
    Form.SetBounds(0, 0, 200, 120);
    Dialog.SetBounds(0, 0, 200, 120);
    Form.Show;
    { the thread's active window (not the foreground) }
    SetActiveWindow(Form.Handle);
    Chk.IsTrue(GetActiveWindow = Form.Handle, 'the form is the active window');
    { as Delphi code has it }
    var Active: TForm := Screen.ActiveForm;
    Chk.IsTrue(Active = Form, 'ActiveForm is the active TForm');
    var ActiveCustom: TCustomForm := Screen.ActiveCustomForm;
    Chk.IsTrue(ActiveCustom = Form, 'ActiveCustomForm too');

    Dialog.Show;
    SetActiveWindow(Dialog.Handle);
    Chk.IsTrue(GetActiveWindow = Dialog.Handle, 'the dialog is the active window');
    Chk.IsTrue(Screen.ActiveForm = nil, 'ActiveForm is nil while a form that is no TForm is active');
    Chk.IsTrue(Screen.ActiveCustomForm = Dialog, 'ActiveCustomForm is the dialog');
    Chk.IsTrue(Screen.ActiveWinForm = Dialog, 'ActiveWinForm is the dialog');
  finally
    Dialog.Free;
    Form.Free;
  end;
end;

procedure TDelphiFormTests.FormScrollBars_KeepTheirValues;
begin
  var Form := TScrollBarForm.CreateNew(nil);
  try
    Form.UseBars;
    Chk.IsTrue(Form.HorzScrollBar.Tracking, 'Tracking is kept');
    Chk.AreEqual(0, Form.VertScrollBar.Position, 'Position');

    var Bar: TControlScrollBar := Form.VertScrollBar;
    Chk.IsTrue(Bar.Visible, 'visible by default, as Delphi''s');
    Bar.Range := 500;
    Bar.Position := 120;
    Chk.AreEqual(500, Bar.Range, 'Range');
    Chk.AreEqual(120, Bar.Position, 'Position inside the range');
    Bar.Position := 900;
    Chk.AreEqual(500, Bar.Position, 'Position stops at the range');
    Bar.Position := -5;
    Chk.AreEqual(0, Bar.Position, 'and at 0');
    Bar.Position := 300;
    Bar.Range := 100;
    Chk.AreEqual(100, Bar.Position, 'a smaller range takes the position along');
    Bar.Visible := False;
    Bar.Increment := 20;
    Bar.Smooth := True;
    Chk.IsFalse(Bar.Visible, 'Visible');
    Chk.AreEqual(20, Bar.Increment, 'Increment');

    Chk.AreEqual(0, Form.HorzScrollBar.Range, 'the other bar has its own values');
    Chk.IsTrue(Form.HorzScrollBar.Visible, 'the other bar''s Visible');
    Chk.IsFalse(Form.HorzScrollBar.IsScrollBarVisible, 'no bar on the screen: the form does not scroll');

    { Delphi's property is written too (a form file's HorzScrollBar.* sets the same object) }
    Form.HorzScrollBar := Form.VertScrollBar;
    Chk.AreEqual(100, Form.HorzScrollBar.Range, 'assigned: Range');
    Chk.AreEqual(100, Form.HorzScrollBar.Position, 'assigned: Position');
    Chk.IsFalse(Form.HorzScrollBar.Visible, 'assigned: Visible');
    Chk.IsTrue(Form.HorzScrollBar <> Form.VertScrollBar, 'assigned by value');
  finally
    Form.Free;
  end;

  { a scroll box's bars still are the box's scroll state }
  var Box := TScrollBox.Create(nil);
  try
    Chk.AreEqual(Box.ScrollTop, Box.VertScrollBar.Position, 'a scroll box''s Position is ScrollTop');
    Chk.IsTrue(Box.VertScrollBar.Visible and not Box.HorzScrollBar.Visible, 'a scroll box''s Visible is ScrollBarVisible');
    Box.HorzScrollBar.Visible := True;
    Chk.IsTrue(Box.ScrollBarVisible = sbvBoth, 'and sets it');
  finally
    Box.Free;
  end;
end;

procedure TDelphiFormTests.HookMainWindow_SeesTheMainFormsMessages;
begin
  var Main := TForm.CreateNew(nil);
  var Other := TForm.CreateNew(nil);
  try
    Application.SetMainForm(Main);
    Main.HandleNeeded;
    Other.HandleNeeded;

    Application.HookMainWindow(Hook);
    Chk.IsTrue(SendMessage(Main.Handle, HookTestMessage, 5, 6) = 0, 'not taken: the form''s answer');
    Chk.AreEqual(1, FHooked, 'the hook saw the main form''s message');
    Chk.IsTrue(FHookedWParam = 5, 'with its parameters');

    SendMessage(Other.Handle, HookTestMessage, 7, 0);
    Chk.AreEqual(1, FHooked, 'another form''s messages are not the main window''s');

    FHookTakes := True;
    Chk.IsTrue(SendMessage(Main.Handle, HookTestMessage, 8, 0) = 99, 'taken: Message.Result is the answer');
    Chk.AreEqual(2, FHooked, 'asked again');

    { in the order they were added; one that takes the message ends it }
    Application.HookMainWindow(OtherHook);
    SendMessage(Main.Handle, HookTestMessage, 0, 0);
    Chk.AreEqual(3, FHooked, 'the first took it: the second was not asked');
    FHookTakes := False;
    SendMessage(Main.Handle, HookTestMessage, 0, 0);
    Chk.AreEqual(104, FHooked, 'not taken: both were asked');

    Application.UnhookMainWindow(Hook);
    SendMessage(Main.Handle, HookTestMessage, 0, 0);
    Chk.AreEqual(204, FHooked, 'unhooked: the other alone');
    Application.UnhookMainWindow(OtherHook);
    SendMessage(Main.Handle, HookTestMessage, 0, 0);
    Chk.AreEqual(204, FHooked, 'none left');
    { one that is not there: nothing happens }
    Application.UnhookMainWindow(Hook);
  finally
    Application.UnhookMainWindow(Hook);
    Application.UnhookMainWindow(OtherHook);
    Application.SetMainForm(nil);
    Other.Free;
    Main.Free;
  end;
end;

procedure TDelphiFormTests.TaskWindows_DisableAndEnable;
begin
  var First := TForm.CreateNew(nil);
  var Second := TForm.CreateNew(nil);
  var Hidden := TForm.CreateNew(nil);
  try
    First.SetBounds(0, 0, 200, 120);
    Second.SetBounds(40, 40, 200, 120);
    First.Show;
    Second.Show;
    Hidden.HandleNeeded;
    Chk.IsTrue(IsWindowEnabled(First.Handle) and IsWindowEnabled(Second.Handle), 'both enabled at first');

    { as a modal window does: every other window of the thread }
    var List: TTaskWindowList := DisableTaskWindows(First.Handle);
    Chk.IsTrue(IsWindowEnabled(First.Handle), 'the active window stays enabled');
    Chk.IsFalse(IsWindowEnabled(Second.Handle), 'another window is disabled');
    Chk.IsTrue(IsWindowEnabled(Hidden.Handle), 'a window that is not shown is left alone');
    EnableTaskWindows(List);
    Chk.IsTrue(IsWindowEnabled(Second.Handle), 'enabled again');

    List := DisableTaskWindows(0);
    Chk.IsFalse(IsWindowEnabled(First.Handle) or IsWindowEnabled(Second.Handle), 'DisableTaskWindows(0): all of them');
    EnableTaskWindows(List);
    Chk.IsTrue(IsWindowEnabled(First.Handle) and IsWindowEnabled(Second.Handle), 'all enabled again');

    { a window disabled before stays disabled after }
    EnableWindow(Second.Handle, False);
    List := DisableTaskWindows(0);
    EnableTaskWindows(List);
    Chk.IsFalse(IsWindowEnabled(Second.Handle), 'one disabled before is not enabled by EnableTaskWindows');
    Chk.IsTrue(IsWindowEnabled(First.Handle), 'the other is');
    EnableTaskWindows(nil);
  finally
    Hidden.Free;
    Second.Free;
    First.Free;
  end;
end;

procedure TDelphiFormTests.HelpContext_AsksOnHelp;
begin
  var Before := Application.OnHelp;
  try
    Application.OnHelp := nil;
    Chk.IsFalse(Application.HelpContext(7), 'no handler: no help shown');
    Application.OnHelp := Help;
    Chk.IsTrue(Application.HelpContext(7), 'the handler''s answer');
    Chk.AreEqual(Integer(HELP_CONTEXT), FHelpCommand, 'HELP_CONTEXT');
    Chk.IsTrue(FHelpData = 7, 'the context number');
    Application.HelpFile := 'app.chm';
    Chk.AreEqual('app.chm', Application.HelpFile, 'HelpFile is kept');
  finally
    Application.HelpFile := '';
    Application.OnHelp := Before;
  end;
end;

procedure TDelphiFormTests.DesignerHook_Compiles;
begin
  { no designer at run time: the calls compile and are not made }
  var Hook: IDesignerHook := nil;
  var Name := 'none';
  if Hook <> nil then
  begin
    Name := Hook.UniqueName('A');
    if Hook.GetRoot <> nil then
      Hook.Modified;
    if Hook.Form <> nil then
      Hook.IsControl := False;
  end;
  Chk.AreEqual('none', Name, 'nil: nothing called');
end;

type
  TBand = class(TComponent);

{ as a ported report's code has it }
function BandName(AComponent: TComponent): string;
begin
  Result := '';
  if TCustomForm(AComponent).Designer <> nil then
    Result := TCustomForm(AComponent).Designer.UniqueName('Band');
end;

function HookOf(AComponent: TComponent): IDesignerHook;
begin
  Result := IDesignerHook(TCustomForm(AComponent).Designer);
end;

procedure TDelphiFormTests.FormDesigner_IsNilWithoutADesigner;
begin
  var Form := TForm.CreateNew(nil);
  try
    Chk.IsTrue(Form.Designer = nil, 'an application''s form has none');
    Chk.AreEqual('', BandName(Form), 'none asked');
    Chk.IsTrue(HookOf(Form) = nil, 'nil through the cast');
  finally
    Form.Free;
  end;
end;

procedure TDelphiFormTests.FormDesigner_GivesFreeNames;
begin
  var Form := TForm.CreateNew(nil);
  var Designer := TFormDesigner.Create(Form);
  try
    Vcl.Base.Controls.TWinControl(Form).Designer := Designer;
    Chk.AreEqual('Band1', BandName(Form), 'the first');
    TBand.Create(Form).Name := 'Band1';
    TBand.Create(Form).Name := 'band2';
    Chk.AreEqual('Band3', BandName(Form), 'the first free one');
    Chk.AreEqual('Button1', Form.Designer.UniqueName('TButton'), 'a class name goes without its T');
    Chk.AreEqual('Table1', Form.Designer.UniqueName('Table'), 'a name that starts with one keeps it');

    var Hook := HookOf(Form);
    Chk.IsTrue(Hook = Form.Designer, 'the same one each time');
    Chk.IsTrue(Hook.GetRoot = Form, 'the root');
    Chk.IsTrue(Hook.Form = Form, 'the form');
    var Notify: IDesignerNotify := Form.Designer;
    Chk.IsTrue(Notify <> nil, 'an IDesignerNotify too');

    var Refused := False;
    try
      Hook.ValidateRename(Form.Components[0], 'Band1', 'Band2');
    except
      on EComponentError do
        Refused := True;
    end;
    Chk.IsTrue(Refused, 'a name that is taken');
    Hook.ValidateRename(Form.Components[0], 'Band1', 'Band9');

    Vcl.Base.Controls.TWinControl(Form).Designer := nil;
    Chk.IsTrue(Form.Designer = nil, 'nil again');
  finally
    Designer.Free;
    Form.Free;
  end;
end;

procedure TDelphiFormTests.FormDesigner_OnTheIdesSurface;
begin
  { the IDE designs a form on a stand-in that is no TCustomForm: the cast has to give its designer all the same }
  var Surface := TFormSurface.Create(nil);
  var Designer := TFormDesigner.Create(Surface);
  try
    Chk.AreEqual('', BandName(Surface), 'none yet');
    Surface.Designer := Designer;
    Chk.AreEqual('Band1', BandName(Surface), 'the first');
    var Added := Designer.AddComponent(TBand, 8, 8);
    Chk.AreEqual('Band1', Added.Name, 'the designer names as it answers');
    Chk.AreEqual('Band2', HookOf(Surface).UniqueName('Band'), 'the next, through the cast');
    Chk.IsTrue(HookOf(Surface).GetRoot = Surface, 'the root');
    Chk.IsTrue(HookOf(Surface).Form = nil, 'no TCustomForm to give');
    Surface.Designer := nil;
  finally
    Designer.Free;
    Surface.Free;
  end;
end;

procedure TDelphiFormTests.FormDesigner_HookOutlivesTheDesigner;
begin
  var Surface := TFormSurface.Create(nil);
  try
    var Designer := TFormDesigner.Create(Surface);
    Surface.Designer := Designer;
    var Hook := HookOf(Surface);
    Surface.Designer := nil;
    Designer.Free;
    Chk.IsTrue(Hook.GetRoot = nil, 'no root any more');
    Chk.AreEqual('Band1', Hook.UniqueName('Band'), 'nothing to look in');
    Hook.Modified;
  finally
    Surface.Free;
  end;
end;

{ ---- Win32 names ---- }

type
  TMetaRecords = record
    Count, Texts: Integer;
  end;
  PMetaRecords = ^TMetaRecords;

function CountRecord(DC: HDC; Handles: PHandleTable; MetaRecord: PEnhMetaRecord; HandleCount: Integer; Data: LPARAM): Integer; stdcall;
begin
  var Records := PMetaRecords(Data);
  Inc(Records^.Count);
  with tagENHMETARECORD(MetaRecord^) do
    case iType of
      EMR_EXTTEXTOUTW:
        Inc(Records^.Texts);
    end;
  Result := 1;
end;

procedure TDelphiWin32Tests.EnumEnhMetaFile_TakesARectangle;
begin
  var DC := CreateEnhMetaFile(0, nil, nil, nil);
  TextOut(DC, 1, 2, 'abc', 3);
  var Metafile := CloseEnhMetaFile(DC);
  Chk.IsTrue(Metafile <> 0, 'a metafile');
  try
    var Records := Default(TMetaRecords);
    { as Delphi code has it: the rectangle itself }
    Chk.IsTrue(EnumEnhMetaFile(0, Metafile, @CountRecord, @Records, Rect(0, 0, 10, 10)), 'with a rectangle');
    Chk.IsTrue(Records.Count >= 3, 'the header, the text and the end');
    Chk.AreEqual(1, Records.Texts, 'the text');

    var ByPointer := Default(TMetaRecords);
    var Area := Rect(0, 0, 10, 10);
    Chk.IsTrue(EnumEnhMetaFile(0, Metafile, @CountRecord, @ByPointer, @Area), 'with its address');
    Chk.IsTrue(EnumEnhMetaFile(0, Metafile, @CountRecord, @ByPointer, nil), 'with none');
    Chk.AreEqual(2 * Records.Count, ByPointer.Count, 'the same records');
  finally
    DeleteEnhMetaFile(Metafile);
  end;
end;

procedure TDelphiWin32Tests.RichEdit_ReadsTheRecords;
begin
  var Module := LoadLibrary('msftedit.dll');
  Chk.IsTrue(Module <> 0, 'msftedit.dll');
  var Window := CreateWindowEx(0, MSFTEDIT_CLASS, 'one two', WS_POPUP or ES_MULTILINE, 0, 0, 200, 100, 0, 0, HInstance, nil);
  Chk.IsTrue(Window <> 0, 'the window');
  try
    var Asked: TGetTextLengthEx;
    Asked.flags := GTL_NUMCHARS;
    Asked.codepage := 1200;
    Chk.AreEqual(7, Integer(SendMessage(Window, EM_GETTEXTLENGTHEX, WPARAM(@Asked), 0)), 'EM_GETTEXTLENGTHEX');

    var Selected: TCharRange;
    Selected.cpMin := 0;
    Selected.cpMax := 3;
    SendMessage(Window, EM_EXSETSEL, 0, LPARAM(@Selected));
    var Format := Default(TCharFormat2);
    Format.cbSize := SizeOf(Format);
    Format.dwMask := CFM_WEIGHT or CFM_BACKCOLOR;
    Format.wWeight := FW_BOLD;
    Format.crBackColor := $112233;
    Chk.IsTrue(SendMessage(Window, EM_SETCHARFORMAT, SCF_SELECTION, LPARAM(@Format)) <> 0, 'EM_SETCHARFORMAT');
    var Kept := Default(TCharFormat2);
    Kept.cbSize := SizeOf(Kept);
    SendMessage(Window, EM_GETCHARFORMAT, SCF_SELECTION, LPARAM(@Kept));
    Chk.AreEqual(FW_BOLD, Integer(Kept.wWeight), 'the weight');
    Chk.AreEqual($112233, Integer(Kept.crBackColor), 'the background');

    { measured for a page: how much of the text fits }
    var DC := GetDC(0);
    try
      var Page: TFormatRange;
      Page.hdc := DC;
      Page.hdcTarget := DC;
      Page.rc := Rect(0, 0, 14400, 14400);
      Page.rcPage := Page.rc;
      Page.chrg.cpMin := 0;
      Page.chrg.cpMax := -1;
      Chk.IsTrue(SendMessage(Window, EM_FORMATRANGE, 0, LPARAM(@Page)) >= 7, 'EM_FORMATRANGE takes all of it');
      SendMessage(Window, EM_FORMATRANGE, 0, 0);
    finally
      ReleaseDC(0, DC);
    end;

    var Buffer := StringOfChar(' ', 20);
    var Wanted := Default(TGetTextEx);
    Wanted.cb := Length(Buffer) * SizeOf(Char);
    Wanted.codepage := 1200;
    Chk.AreEqual(7, Integer(SendEMGetTextExMessage(Window, EM_GETTEXTEX, Wanted, Buffer)), 'EM_GETTEXTEX');
    Chk.AreEqual('one two', Buffer, 'the text');
  finally
    DestroyWindow(Window);
    FreeLibrary(Module);
  end;
end;

var
  EnumFontsData: Pointer;
  EnumFontsCalls: Integer;

function StopAtFirstFont(var LogFont: TLogFont; var TextMetric: TTextMetric; FontType: Integer; Data: Pointer): Integer; stdcall;
begin
  EnumFontsData := Data;
  Inc(EnumFontsCalls);
  { 0: no more }
  Result := 0;
end;

procedure TDelphiWin32Tests.EnumFonts_PassesAPointerOn;
begin
  var DC := GetDC(0);
  try
    var Marker: Integer := 0;
    EnumFontsData := nil;
    EnumFontsCalls := 0;
    { as Delphi code has it: a pointer for the data (Delphi's lpszData: PChar) }
    EnumFonts(DC, nil, @StopAtFirstFont, @Marker);
    Chk.AreEqual(1, EnumFontsCalls, 'the callback ran and stopped the enumeration');
    Chk.IsTrue(EnumFontsData = @Marker, 'the pointer reached the callback');

    var Text := 'data';
    EnumFonts(DC, nil, @StopAtFirstFont, PChar(Text));
    Chk.IsTrue(EnumFontsData = Pointer(PChar(Text)), 'a PChar too');

    var Proc: Pointer := @StopAtFirstFont;
    var Data: Pointer := Self;
    EnumFontsW(DC, nil, Proc, Data);
    Chk.IsTrue(EnumFontsData = Pointer(Self), 'EnumFontsW with untyped pointers');

    { the SDK's form stays: an LPARAM }
    EnumFonts(DC, nil, @StopAtFirstFont, LPARAM(1234));
    Chk.IsTrue(NativeUInt(EnumFontsData) = 1234, 'an LPARAM');
    Chk.AreEqual(4, EnumFontsCalls, 'four enumerations');
  finally
    ReleaseDC(0, DC);
  end;
end;

procedure TDelphiWin32Tests.ExtTextOut_IsTheFunction;
begin
  var Bitmap := NewBitmap(40, 20, clWhite);
  try
    var DC := Bitmap.Canvas.Handle;
    SetBkColor(DC, ColorToRGB(clRed));
    SetTextColor(DC, ColorToRGB(clBlue));
    var Area := Rect(0, 0, 40, 20);
    var Text := 'x';
    var Options: Integer := ETO_OPAQUE;
    { as Delphi code has it: the function, not GDI's escape number of the same name }
    Chk.IsTrue(ExtTextOut(DC, 1, 2, Options, @Area, Pointer(PChar(Text)), Length(Text), nil), 'ExtTextOut draws');
    Chk.AreEqual(Integer(clRed), Integer(Bitmap.Canvas.Pixels[38, 18]), 'the rectangle is filled with the background color');
    Chk.IsTrue(ExtTextOutW(DC, 1, 2, 0, nil, PChar(Text), 1, nil), 'ExtTextOutW');
    { the escape numbers have Delphi's spelling }
    Chk.AreEqual(512, _EXTTEXTOUT, '_EXTTEXTOUT');
    Chk.AreEqual(11, _ENDDOC, '_ENDDOC');
    Chk.AreEqual(2, _MOUSE_EVENT, '_MOUSE_EVENT');
  finally
    Bitmap.Free;
  end;
end;

procedure TDelphiWin32Tests.GetLocaleChar_IsAChar;
var
  Buffer: array[0..7] of Char;
begin
  var Locale := GetSystemDefaultLCID;
  { as Delphi code has it }
  var Separator: Char := GetLocaleChar(Locale, LOCALE_SDECIMAL, '!');
  Chk.IsTrue(GetLocaleInfoW(Locale, LOCALE_SDECIMAL, @Buffer[0], Length(Buffer)) > 0, 'the locale has a decimal separator');
  Chk.IsTrue(Separator = Buffer[0], 'GetLocaleChar gives its first character');
  Chk.AreEqual(string(Buffer), GetLocaleStr(Locale, LOCALE_SDECIMAL, '!'), 'GetLocaleStr gives the text');
  { no such value: the default }
  Chk.IsTrue(GetLocaleChar(Locale, $7FFFFFF, 'q') = 'q', 'GetLocaleChar''s default');
  Chk.AreEqual('none', GetLocaleStr(Locale, $7FFFFFF, 'none'), 'GetLocaleStr''s default');
  { the request's own use: the measurement system, a digit }
  var Measure: Char := GetLocaleChar(Locale, LOCALE_IMEASURE, ' ');
  Chk.IsTrue((Measure = '0') or (Measure = '1'), 'LOCALE_IMEASURE is 0 or 1');
end;

procedure TDelphiWin32Tests.Names_OfWinapiUnits;
begin
  var Address: u_long := $7F000001;
  Chk.AreEqual(4, SizeOf(Address), 'u_long is 32 bits');
  Chk.IsTrue(NativeUInt(MakeIntAtom(32770)) = 32770, 'MakeIntAtom');
  Chk.IsTrue(SendMessageA(0, WM_NULL, 0, 0) = 0, 'SendMessageA');

  { no connection is made: the session handle alone }
  var Session: HINTERNET := InternetOpen('DelphiNamesTest', INTERNET_OPEN_TYPE_DIRECT, nil, nil, 0);
  Chk.IsTrue(Session <> nil, 'InternetOpen');
  Chk.IsTrue(InternetCloseHandle(Session), 'InternetCloseHandle');
  { the ANSI one, by its name; a second handle under it without a connection }
  var Agent: AnsiString := 'DelphiNamesTest';
  Session := InternetOpenA(PAnsiChar(Agent), INTERNET_OPEN_TYPE_DIRECT, nil, nil, 0);
  Chk.IsTrue(Session <> nil, 'InternetOpenA');
  var Server := InternetConnectA(Session, 'localhost', 80, nil, nil, INTERNET_SERVICE_HTTP, 0, 0);
  Chk.IsTrue(Server <> nil, 'InternetConnectA');
  Chk.IsTrue(InternetOpenUrlA(Session, 'nonsense://', nil, 0, 0, 0) = nil, 'InternetOpenUrlA');
  InternetCloseHandle(Server);
  InternetCloseHandle(Session);
  var Port: INTERNET_PORT := 443;
  Chk.AreEqual(443, Port, 'INTERNET_PORT');
end;

initialization
  RegisterTest(TDelphiWin32Tests);
  RegisterTest(TDelphiGraphicsTests);
  RegisterTest(TDelphiMenuTests);
  RegisterTest(TDelphiControlTests);
  RegisterTest(TDelphiOleTests);
  RegisterTest(TDelphiFormTests);

end.
