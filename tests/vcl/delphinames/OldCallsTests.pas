/// <summary>Calls of old Delphi code that were not there: arcs of a canvas, buffered painting, a control's children, properties by PPropInfo.</summary>
unit OldCallsTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  Winapi.UxTheme,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Panel,
  Vcl.Themes,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TSide = (siLeft, siRight, siTop);
  TSides = set of TSide;
  TLine = record
    First, Second: Integer;
  end;

  THolder = class(TComponent)
  private
    FSide: TSide;
    FSides: TSides;
    FText: string;
    FBytes: AnsiString;
    FCoded: UTF8String;
    FFactor: Double;
    FBig: Int64;
    FFont: TFont;
    FAny: Variant;
    FOnGo: TNotifyEvent;
  published
    property Side: TSide read FSide write FSide;
    property Sides: TSides read FSides write FSides;
    property Text: string read FText write FText;
    property Bytes: AnsiString read FBytes write FBytes;
    property Coded: UTF8String read FCoded write FCoded;
    property Factor: Double read FFactor write FFactor;
    property Big: Int64 read FBig write FBig;
    property Font: TFont read FFont write FFont;
    property Any: Variant read FAny write FAny;
    property OnGo: TNotifyEvent read FOnGo write FOnGo;
  end;

  TToldPanel = class(TPanel)
  private
    FTold: Integer;
    procedure Told(var AMessage: TMessage); message WM_USER + 71;
    procedure Lined(var AMessage: TMessage); message WM_USER + 72;
  end;

  TBufferedBox = class(TCustomControl)
  private
    FOpened: Boolean;
  protected
    function PaintsWithGdi: Boolean; override;
    procedure Paint; override;
  end;

  TOldCallsTests = class(TTestCase)
  private
    FDrawn: TBitmap;
    FForm: TForm;
    FHolder: THolder;
    procedure Clear;
    { drawn at the point or beside it }
    function Inked(X, Y: Integer): Boolean;
    function Differs(ADraw: TProc<HDC>): Integer;
    function Prop(const AName: string): PPropInfo;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Arc_AgainstTheClock;
    procedure Arc_SamePointsAreTheEllipse;
    procedure Arcs_AsWindowsDrawsThem;
    procedure ArcTo_FromThePenAndOn;
    procedure Panel_ColorsAndPicture;
    procedure Panel_Text;
    procedure StyleColors_OfButtons;
    procedure Buffered_InABitmap;
    procedure Buffered_InAControl;
    procedure Controls_InsertedAndRemoved;
    procedure Controls_AllNotified;
    procedure SelectFirst_OfAContainer;
    procedure Messages_TextAndRecords;
    procedure Props_ByTheirInfo;
    procedure Props_TextIsWhole;
    procedure Props_ClassOfAnObject;
  end;

implementation

const
  Ground = clWhite;

procedure TToldPanel.Told(var AMessage: TMessage);
begin
  Inc(FTold);
  AMessage.Result := 1;
end;

procedure TToldPanel.Lined(var AMessage: TMessage);
begin
  var Line: ^TLine := Pointer(AMessage.LParam);
  AMessage.Result := Line^.First + AMessage.WParam;
  Line^.Second := 9;
end;

function TBufferedBox.PaintsWithGdi: Boolean;
begin
  Result := True;
end;

procedure TBufferedBox.Paint;
begin
  var Buffer: HDC;
  var Whole := ClientRect;
  var Painting: HPAINTBUFFER := BeginBufferedPaint(Canvas.Handle, Whole, BPBF_TOPDOWNDIB, nil, Buffer);
  FOpened := Painting <> 0;
  if not FOpened then
    Exit;
  var Red := CreateSolidBrush(ColorToRGB(clRed));
  Winapi.Windows.FillRect(Buffer, Whole, Red);
  DeleteObject(Red);
  BufferedPaintMakeOpaque(Painting, Whole);
  EndBufferedPaint(Painting, True);
end;

procedure TOldCallsTests.SetUp;
begin
  FDrawn := TBitmap.Create;
  FDrawn.PixelFormat := pf32bit;
  FDrawn.SetSize(100, 100);
  Clear;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 300, 200);
  FHolder := THolder.Create(nil);
end;

procedure TOldCallsTests.TearDown;
begin
  FreeAndNil(FHolder);
  FreeAndNil(FForm);
  FreeAndNil(FDrawn);
end;

procedure TOldCallsTests.Clear;
begin
  FDrawn.Canvas.Brush.Color := Ground;
  FDrawn.Canvas.FillRect(Rect(0, 0, 100, 100));
  FDrawn.Canvas.Pen.Color := clBlack;
  FDrawn.Canvas.Brush.Color := clRed;
end;

function TOldCallsTests.Inked(X, Y: Integer): Boolean;
begin
  Result := False;
  for var Down := Y - 1 to Y + 1 do
    for var Along := X - 1 to X + 1 do
      if FDrawn.Canvas.Pixels[Along, Down] <> Ground then
        Exit(True);
end;

{ how many points differ from what ADraw does on a device context of Windows }
function TOldCallsTests.Differs(ADraw: TProc<HDC>): Integer;
begin
  Result := 0;
  var Screen := GetDC(0);
  var DC := CreateCompatibleDC(Screen);
  var Picture := CreateCompatibleBitmap(Screen, 100, 100);
  ReleaseDC(0, Screen);
  var Before := SelectObject(DC, Picture);
  var Red := CreateSolidBrush(ColorToRGB(clRed));
  PatBlt(DC, 0, 0, 100, 100, WHITENESS);
  SelectObject(DC, GetStockObject(BLACK_PEN));
  var OldBrush := SelectObject(DC, Red);
  ADraw(DC);
  for var Y := 0 to 99 do
    for var X := 0 to 99 do
      if TColor(GetPixel(DC, X, Y)) <> FDrawn.Canvas.Pixels[X, Y] then
        Inc(Result);
  SelectObject(DC, OldBrush);
  SelectObject(DC, Before);
  DeleteObject(Red);
  DeleteObject(Picture);
  DeleteDC(DC);
end;

function TOldCallsTests.Prop(const AName: string): PPropInfo;
begin
  Result := GetPropInfo(FHolder, AName);
end;

procedure TOldCallsTests.Arc_AgainstTheClock;
begin
  { from the right to the top: the upper right quarter, and nothing filled }
  with FDrawn.Canvas do
    Arc(10, 10, 91, 91, 90, 50, 50, 10);
  Chk.IsTrue(FDrawn.Canvas.Pixels[78, 21] <> Ground, 'the quarter');
  Chk.IsTrue(FDrawn.Canvas.Pixels[21, 78] = Ground, 'not the one across');
  Chk.IsTrue(FDrawn.Canvas.Pixels[21, 21] = Ground, 'nor the next');
  Chk.IsTrue(FDrawn.Canvas.Pixels[60, 40] = Ground, 'not filled');
end;

procedure TOldCallsTests.Arc_SamePointsAreTheEllipse;
begin
  FDrawn.Canvas.Arc(10, 10, 91, 91, 90, 50, 90, 50);
  for var Place in [Point(78, 21), Point(21, 21), Point(21, 78), Point(78, 78)] do
    Chk.IsTrue(Inked(Place.X, Place.Y), Format('at %d, %d', [Place.X, Place.Y]));
end;

procedure TOldCallsTests.Arcs_AsWindowsDrawsThem;
begin
  FDrawn.Canvas.Arc(5, 5, 90, 60, 90, 30, 10, 80);
  Chk.AreEqual(0, Differs(procedure(ADC: HDC) begin Winapi.Windows.Arc(ADC, 5, 5, 90, 60, 90, 30, 10, 80) end), 'arc');
  Clear;
  FDrawn.Canvas.Chord(5, 5, 90, 60, 90, 30, 10, 80);
  Chk.AreEqual(0, Differs(procedure(ADC: HDC) begin Winapi.Windows.Chord(ADC, 5, 5, 90, 60, 90, 30, 10, 80) end), 'chord');
  Clear;
  FDrawn.Canvas.Pie(5, 5, 90, 60, 90, 30, 10, 80);
  Chk.AreEqual(0, Differs(procedure(ADC: HDC) begin Winapi.Windows.Pie(ADC, 5, 5, 90, 60, 90, 30, 10, 80) end), 'pie');
  Chk.IsTrue(FDrawn.Canvas.Pixels[45, 15] = clRed, 'filled with the brush');
end;

procedure TOldCallsTests.ArcTo_FromThePenAndOn;
begin
  FDrawn.Canvas.MoveTo(50, 50);
  FDrawn.Canvas.ArcTo(10, 10, 91, 91, 90, 50, 50, 10);
  Chk.IsTrue(FDrawn.Canvas.Pixels[70, 50] <> Ground, 'the line to its start');
  Chk.IsTrue((Abs(FDrawn.Canvas.PenPos.X - 50) <= 1) and (Abs(FDrawn.Canvas.PenPos.Y - 10) <= 1),
    Format('the pen at its end: %d, %d', [FDrawn.Canvas.PenPos.X, FDrawn.Canvas.PenPos.Y]));
  FDrawn.Canvas.LineTo(50, 40);
  Chk.IsTrue(Inked(50, 25), 'and on from there');
  Clear;
  FDrawn.Canvas.MoveTo(50, 50);
  FDrawn.Canvas.AngleArc(50, 50, 40, 0, 90);
  Chk.IsTrue(FDrawn.Canvas.Pixels[78, 22] <> Ground, 'upwards from the right');
  Chk.IsTrue((Abs(FDrawn.Canvas.PenPos.X - 50) <= 1) and (Abs(FDrawn.Canvas.PenPos.Y - 10) <= 1), 'its end');
end;

procedure TOldCallsTests.Panel_ColorsAndPicture;
begin
  var Color: TColor;
  var Back := StyleServices.GetElementDetails(tpPanelBackground);
  var Edge := StyleServices.GetElementDetails(tpPanelBevel);
  Chk.IsTrue(Back.Element = tePanel);
  Chk.IsTrue(StyleServices.GetElementColor(Back, ecFillColor, Color));
  Chk.AreEqual(Integer(ColorToRGB(clBtnFace)), Integer(Color), 'ground');
  Chk.IsTrue(StyleServices.GetElementColor(Edge, ecEdgeHighLightColor, Color));
  Chk.AreEqual(Integer(ColorToRGB(clBtnHighlight)), Integer(Color), 'light');
  Chk.IsTrue(StyleServices.GetElementColor(Edge, ecEdgeShadowColor, Color));
  Chk.AreEqual(Integer(ColorToRGB(clBtnShadow)), Integer(Color), 'shadow');
  Chk.IsFalse(StyleServices.GetElementColor(Edge, ecGlowColor, Color));
  Chk.IsTrue(Color = clNone);
  Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, Back, Rect(10, 10, 40, 40), Rect(0, 0, 20, 100)));
  Chk.AreEqual(Integer(ColorToRGB(clBtnFace)), Integer(FDrawn.Canvas.Pixels[15, 15]), 'filled');
  Chk.AreEqual(Integer(Ground), Integer(FDrawn.Canvas.Pixels[25, 15]), 'in the clip only');
  Chk.IsTrue(StyleServices.DrawElement(FDrawn.Canvas.Handle, Edge, Rect(50, 50, 90, 90)));
  Chk.AreEqual(Integer(ColorToRGB(clBtnShadow)), Integer(FDrawn.Canvas.Pixels[89, 70]), 'right');
  Chk.AreEqual(Integer(Ground), Integer(FDrawn.Canvas.Pixels[70, 70]), 'the edge alone');
  Chk.IsFalse(StyleServices.DrawElement(FDrawn.Canvas.Handle, StyleServices.GetElementDetails(tpPanelRoot), Rect(0, 0, 9, 9)));
end;

procedure TOldCallsTests.Panel_Text;
begin
  var Area := Rect(0, 0, 100, 40);
  Chk.IsTrue(StyleServices.DrawText(FDrawn.Canvas.Handle, StyleServices.GetElementDetails(tpPanelBackground), 'Panel', Area,
    [tfCenter]));
  var Inked := 0;
  for var Y := 0 to 39 do
    for var X := 0 to 99 do
      if FDrawn.Canvas.Pixels[X, Y] <> Ground then
        Inc(Inked);
  Chk.IsTrue(Inked > 20, Inked.ToString);
end;

procedure TOldCallsTests.StyleColors_OfButtons;
begin
  Chk.IsTrue(StyleServices.GetStyleColor(scButtonNormal) = clBtnFace);
  Chk.IsTrue(StyleServices.GetStyleColor(scButtonHot) = clBtnFace);
  Chk.IsTrue(StyleServices.GetStyleColor(scButtonDisabled) = clBtnFace);
  Chk.IsTrue(StyleServices.GetStyleColor(scGenericGradientBase) = clBtnFace);
end;

procedure TOldCallsTests.Buffered_InABitmap;
begin
  Chk.IsTrue(Succeeded(BufferedPaintInit));
  var Buffer: HDC;
  var Painting: HPAINTBUFFER := BeginBufferedPaint(FDrawn.Canvas.Handle, Rect(20, 20, 60, 60), BPBF_TOPDOWNDIB, nil, Buffer);
  Chk.IsTrue((Painting <> 0) and (Buffer <> 0));
  Chk.IsTrue(GetBufferedPaintDC(Painting) = Buffer);
  var Bits: PRGBQUAD;
  var Row: Integer;
  Chk.IsTrue(Succeeded(GetBufferedPaintBits(Painting, Bits, Row)) and Assigned(Bits) and (Row >= 40));
  PatBlt(Buffer, 20, 20, 40, 40, BLACKNESS);
  Chk.IsTrue(Succeeded(BufferedPaintMakeOpaque(Painting, nil)));
  GdiFlush;
  Chk.AreEqual(255, Integer(Bits^.rgbReserved), 'opaque');
  Chk.IsTrue(FDrawn.Canvas.Pixels[30, 30] = Ground, 'not yet');
  Chk.IsTrue(Succeeded(EndBufferedPaint(Painting, True)));
  Chk.IsTrue(FDrawn.Canvas.Pixels[30, 30] = clBlack, 'there now');
  Chk.IsTrue(FDrawn.Canvas.Pixels[10, 10] = Ground, 'and only there');
  BufferedPaintUnInit;
end;

procedure TOldCallsTests.Buffered_InAControl;
begin
  var Box := TBufferedBox.Create(FForm);
  Box.Parent := FForm;
  Box.SetBounds(10, 10, 40, 30);
  FForm.Show;
  Box.PaintTo(FDrawn.Canvas, 20, 20);
  Chk.IsTrue(Box.FOpened, 'opened');
  Chk.IsTrue(FDrawn.Canvas.Pixels[22, 22] = clRed, 'drawn');
  Chk.IsTrue(FDrawn.Canvas.Pixels[58, 48] = clRed, 'to its corner');
  Chk.IsTrue(FDrawn.Canvas.Pixels[10, 10] = Ground, 'and nothing else');
end;

procedure TOldCallsTests.Controls_InsertedAndRemoved;
begin
  var Panel := TPanel.Create(FForm);
  FForm.InsertControl(Panel);
  Chk.IsTrue(Panel.Parent = FForm);
  var Edit := TEdit.Create(FForm);
  Edit.Parent := FForm;
  Panel.InsertControl(Edit);
  Chk.IsTrue(Edit.Parent = Panel, 'from the form');
  FForm.RemoveControl(Edit);
  Chk.IsTrue(Edit.Parent = Panel, 'it is not the form''s');
  Panel.RemoveControl(Edit);
  Chk.IsTrue(Edit.Parent = nil);
  Chk.AreEqual(0, Panel.ControlCount);
end;

procedure TOldCallsTests.Controls_AllNotified;
begin
  var First := TToldPanel.Create(FForm);
  First.Parent := FForm;
  var Second := TToldPanel.Create(FForm);
  Second.Parent := FForm;
  FForm.NotifyControls(WM_USER + 71);
  Chk.AreEqual(1, First.FTold);
  Chk.AreEqual(1, Second.FTold, 'though the first answered');
end;

procedure TOldCallsTests.SelectFirst_OfAContainer;
begin
  var Outside := TEdit.Create(FForm);
  Outside.Parent := FForm;
  var Panel := TPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.SetBounds(0, 40, 200, 100);
  var Later := TEdit.Create(FForm);
  Later.Parent := Panel;
  var Earlier := TEdit.Create(FForm);
  Earlier.Parent := Panel;
  Later.TabOrder := 1;
  FForm.Show;
  Panel.SelectFirst;
  Chk.IsTrue(FForm.ActiveControl = Earlier);
end;

procedure TOldCallsTests.Messages_TextAndRecords;
begin
  var Edit := TEdit.Create(FForm);
  Edit.Parent := FForm;
  SendTextMessage(Edit.Handle, WM_SETTEXT, 0, '한글 text');
  Chk.AreEqual('한글 text', Edit.Text);
  var Panel := TToldPanel.Create(FForm);
  Panel.Parent := FForm;
  var Line: TLine;
  Line.First := 4;
  Line.Second := 0;
  Chk.AreEqual(7, Integer(SendStructMessage(Panel.Handle, WM_USER + 72, 3, Line)));
  Line.Second := 0;
  Chk.AreEqual(4, Integer(SendGetStructMessage(Panel.Handle, WM_USER + 72, 0, Line)));
  Chk.AreEqual(9, Line.Second, 'filled');
end;

procedure TOldCallsTests.Props_ByTheirInfo;
begin
  SetEnumProp(FHolder, Prop('Side'), 'siTop');
  Chk.AreEqual('siTop', GetEnumProp(FHolder, Prop('Side')));
  SetSetProp(FHolder, Prop('Sides'), '[siLeft,siTop]');
  Chk.AreEqual('siLeft,siTop', GetSetProp(FHolder, Prop('Sides')));
  Chk.AreEqual('[siLeft,siTop]', GetSetProp(FHolder, Prop('Sides'), True));
  SetOrdProp(FHolder, Prop('Side'), 1);
  Chk.AreEqual(1, Integer(GetOrdProp(FHolder, Prop('Side'))));
  SetInt64Prop(FHolder, Prop('Big'), Int64(1) shl 40);
  Chk.IsTrue(GetInt64Prop(FHolder, Prop('Big')) = Int64(1) shl 40);
  SetFloatProp(FHolder, Prop('Factor'), 0.25);
  Chk.IsTrue(GetFloatProp(FHolder, Prop('Factor')) = 0.25);
  SetVariantProp(FHolder, Prop('Any'), 'some');
  Chk.AreEqual('some', string(GetVariantProp(FHolder, Prop('Any'))));
  SetObjectProp(FHolder, Prop('Font'), FForm.Font);
  Chk.IsTrue(GetObjectProp(FHolder, Prop('Font')) = FForm.Font);
  Chk.IsTrue(GetMethodProp(FHolder, Prop('OnGo')).Code = nil);
end;

procedure TOldCallsTests.Props_TextIsWhole;
begin
  { letters no Korean code page has, too }
  var Text := '한글 ' + #$D83D#$DE00 + ' ü ';
  SetStrProp(FHolder, Prop('Text'), Text);
  Chk.AreEqual(Text, FHolder.Text, 'set by its info');
  FHolder.Text := '';
  SetStrProp(FHolder, 'Text', Text);
  Chk.AreEqual(Text, FHolder.Text, 'set by its name');
  var Got: string := GetStrProp(FHolder, Prop('Text'));
  Chk.AreEqual(Text, Got, 'read by its info');
  Got := GetStrProp(FHolder, 'Text');
  Chk.AreEqual(Text, Got, 'read by its name');
  SetStrProp(FHolder, 'Coded', Text);
  Chk.AreEqual(Text, string(FHolder.Coded), 'a UTF8String');
  Chk.AreEqual(Text, GetStrProp(FHolder, Prop('Coded')), 'and read');
  SetStrProp(FHolder, 'Bytes', 'plain');
  Chk.AreEqual('plain', string(FHolder.Bytes));
  { bytes that are no text }
  var Raw: AnsiString;
  SetLength(Raw, 3);
  Raw[1] := AnsiChar(255);
  Raw[2] := AnsiChar(0);
  Raw[3] := AnsiChar(128);
  SetAnsiStrProp(FHolder, Prop('Bytes'), Raw);
  Chk.AreEqual(3, Length(FHolder.Bytes));
  Chk.AreEqual(255, Ord(GetAnsiStrProp(FHolder, Prop('Bytes'))[1]), 'kept');
end;

procedure TOldCallsTests.Props_ClassOfAnObject;
begin
  Chk.IsTrue(GetObjectPropClass(Prop('Font')) = TFont);
  var Raised := False;
  try
    GetObjectPropClass(Prop('Text'));
  except
    on EPropertyError do
      Raised := True;
  end;
  Chk.IsTrue(Raised, 'not of an object');
end;

initialization
  RegisterTest(TOldCallsTests);

end.
