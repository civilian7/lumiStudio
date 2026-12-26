unit Vcl.PrintPdf;

{ Anything that prints (IPrintable: a grid, a list, a tree, a report's pages) as a PDF whose text is text and whose
  lines are lines.

  A page is drawn once by the canvas that draws it on the screen and on paper (TD2DCanvas), into a list of commands
  (TD2DPageRecorder), and the list is then read back command by command (ID2D1CommandSink) and written as the page's
  content. So the widths, the line breaks and the page breaks are the screen's own, the faces are the ones DirectWrite
  chose (a missing letter's other face included), and a glyph stands where DirectWrite put it.

  What a PDF cannot say as it is goes in as a picture of that part alone, and the result names it (TPrintPdfResult,
  and the log under PRINT). The file itself is written by the report engine's writer (Reporting.Pdf.TPdfFile): one
  writer of PDF. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.Printers,
  Vcl.PrintExport,
  Reporting.PdfCrypt,
  Reporting.PdfArchive;
{$ENDREGION}

type
  TPrintPdfSettings = record
    { dots an inch of what goes in as a picture; 0: the export's own (150) }
    Dpi: Integer;
    Protection: TReportPdfProtection;
    { PDF/A, and files in it: see TReportPdfOptions }
    Archive: Boolean;
    Attachments: TArray<TReportPdfAttachment>;
    Author: string;
    Subject: string;
    Keywords: string;
    { when the file says it was made, in UTC; 0: now. A fixed one gives the same bytes for the same pages }
    Created: TDateTime;
    class function Default: TPrintPdfSettings; static;
  end;

  TPrintPdfResult = record
    { pages written; 0: nothing was }
    Pages: Integer;
    { of those, the pages that went in whole as a picture }
    PicturePages: Integer;
    { what did not go in as it was drawn, a line each: "2쪽: … (3곳)" }
    Notes: TArray<string>;
    { every page as text and lines, nothing replaced }
    function IsVector: Boolean;
  end;

  TPrintPdf = class
  private
    class var FLastResult: TPrintPdfResult;
  public
    { a Direct2D device to draw the pages into: without one the pages go in as pictures }
    class function IsAvailable: Boolean; static;
    { the pages an export asks for (AContext: the document already prepared, the range, the stamp). As pictures
      where AContext.Options.ExportOptions has peoRasterPages }
    class function Write(const AContext: TPrintExportContext; AStream: TStream;
      const ASettings: TPrintPdfSettings): TPrintPdfResult; static;
    { no dialog, and no printer is read: the paper given, else the document's own, else A4 }
    class function SaveToStream(const ADocument: IPrintable; AStream: TStream; const AOptions: TPrintOptions;
      const ASettings: TPrintPdfSettings; APaperWidthMM: Single = 0; APaperHeightMM: Single = 0): TPrintPdfResult; static;
    class function SaveToFile(const ADocument: IPrintable; const AFileName: string; const AOptions: TPrintOptions;
      const ASettings: TPrintPdfSettings; APaperWidthMM: Single = 0; APaperHeightMM: Single = 0): TPrintPdfResult; static;
    { what the last file written here was made of: SavePrintableToPdf and the preview's "save" come through here too }
    class property LastResult: TPrintPdfResult read FLastResult;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  System.Generics.Collections,
  System.Lang,
  System.Log,
  Winapi.Windows,
  Winapi.D2D1,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Wic,
  Reporting.Fonts,
  Reporting.Pdf;
{$ENDREGION}

resourcestring
  SPrintPdfNoDevice = 'Direct2D 장치를 만들 수 없어 쪽을 그림으로 넣었습니다';
  SPrintPdfWholePage = '그리기 명령을 옮기지 못해 쪽 전체를 그림으로 넣었습니다';
  SPrintPdfShapeFont = '글꼴 "%s"은 TrueType 윤곽선이 아니어서(CFF·가변 글꼴) 글자를 도형으로 넣었습니다(찾기·복사 안 됨)';
  SPrintPdfPictureFont = '글꼴 "%s"은 문서에 넣는 것이 허락되지 않아 글자를 그림으로 넣었습니다';
  SPrintPdfSidewaysText = '세로로 눕힌 글자를 도형으로 넣었습니다(찾기·복사 안 됨)';
  SPrintPdfBrushText = '단색이 아닌 붓으로 그린 글자를 도형으로 넣었습니다(찾기·복사 안 됨)';
  SPrintPdfBrushShape = '그림 붓이나 PDF 로 옮길 수 없는 그러데이션으로 칠한 도형을 그림으로 넣었습니다';
  SPrintPdfMaskShape = '불투명도 붓·마스크로 칠한 도형을 그림으로 넣었습니다';
  SPrintPdfEffectImage = '색 글리프(이모지)나 효과를 거친 이미지를 그림으로 넣었습니다(찾기·복사 안 됨)';
  SPrintPdfOddBitmap = 'PDF 로 바로 옮길 수 없는 비트맵을 다시 그려 넣었습니다';
  SPrintPdfMesh = '메시·메타파일을 그림으로 넣었습니다';
  SPrintPdfLayerBrush = '레이어의 불투명도 붓은 옮기지 않았습니다';
  SPrintPdfBlend = '겹침 방식(더하기·최소 등)은 옮기지 않고 보통 방식으로 그렸습니다';
  SPrintPdfNoteFormat = '%d쪽: %s (%d곳)';
  SPrintPdfDoneFormat = 'PDF: %d쪽(그림으로 넣은 쪽 %d), 대체 %d건';

const
  { a page's own unit (96 an inch) in points }
  PointsPerUnit = 72 / 96;
  { how far DirectWrite leans a face it slants itself: 20 degrees }
  ObliqueLean = 0.364;
  { beyond this a bound is "none" (Direct2D's infinite rectangle, the canvas's 1e9) }
  Boundless = 1.0e6;
  { the side of a replacement picture, at most }
  MostPixels = 8192;
  { drawn, but no letter: what keeps Korean words together (Vcl.Direct2D), and its like }
  WordJoiner = #$2060;
  ZeroWidthSpace = #$200B;
  ZeroWidthNoBreak = #$FEFF;

type
  TPointArray = array[0..(MaxInt div SizeOf(D2D_POINT_2F)) - 1] of D2D_POINT_2F;
  PPointArray = ^TPointArray;
  TBezierArray = array[0..(MaxInt div SizeOf(D2D1_BEZIER_SEGMENT)) - 1] of D2D1_BEZIER_SEGMENT;
  PBezierArray = ^TBezierArray;
  TGlyphArray = array[0..(MaxInt div SizeOf(Word)) - 1] of Word;
  PGlyphArray = ^TGlyphArray;
  TAdvanceArray = array[0..(MaxInt div SizeOf(Single)) - 1] of Single;
  PAdvanceArray = ^TAdvanceArray;
  TOffsetArray = array[0..(MaxInt div SizeOf(DWRITE_GLYPH_OFFSET)) - 1] of DWRITE_GLYPH_OFFSET;
  POffsetArray = ^TOffsetArray;

  TDrawProc = reference to procedure(const ATarget: ID2D1DeviceContext);

  { how a face's glyphs go in }
  TFaceKind = (
    { as text, the face cut down to its glyphs }
    fkText,
    { as shapes: no TrueType outlines to embed (CFF), or a variable face }
    fkShapes,
    { as a picture: its maker does not allow embedding }
    fkPicture);

  TFaceEntry = record
    Kind: TFaceKind;
    Face: TReportFace;
    Caption: string;
    { DirectWrite makes it bolder, slants it }
    Bolder: Boolean;
    Leaning: Boolean;
  end;

  TPaintKind = (pkNone, pkSolid, pkShading);

  { a brush as a PDF paints }
  TPaint = record
    Kind: TPaintKind;
    Red, Green, Blue: Single;
    { 0..1, the brush's own opacity in it }
    Alpha: Single;
    { the shading's name, and what places it }
    Shading: string;
    Placement: string;
  end;

  { a geometry as a path's operators }
  TPathText = class(TInterfacedObject, ID2D1SimplifiedGeometrySink)
  private
    FText: TStringBuilder;
    FFilledOnly: Boolean;
    FSkipping: Boolean;
    FWinding: Boolean;
  public
    { AFilledOnly: a figure that is only an outline (hollow) takes no part in a fill }
    constructor Create(AFilledOnly: Boolean);
    destructor Destroy; override;
    procedure SetFillMode(aFillMode: D2D1_FILL_MODE); stdcall;
    procedure SetSegmentFlags(vertexFlags: D2D1_PATH_SEGMENT); stdcall;
    procedure BeginFigure(startPoint: D2D_POINT_2F; figureBegin: D2D1_FIGURE_BEGIN); stdcall;
    procedure AddLines(aPoints: PD2D_POINT_2F; pointsCount: Cardinal); stdcall;
    procedure AddBeziers(beziers: PD2D1_BEZIER_SEGMENT; beziersCount: Cardinal); stdcall;
    procedure EndFigure(figureEnd: D2D1_FIGURE_END); stdcall;
    function Close: HRESULT; stdcall;
    function Text: string;
    property Winding: Boolean read FWinding;
  end;

  { What the pages share: the file, the faces and the pictures already in it }
  TPdfBook = class
  private
    FFile: TPdfFile;
    FContext: ID2D1DeviceContext;
    FRaster: ID2D1DeviceContext;
    FDpi: Integer;
    FPage: Integer;
    FEntries: TDictionary<Pointer, TFaceEntry>;
    { the faces are kept: an address stays one face's }
    FHeld: TList<IUnknown>;
    FFaces: TObjectDictionary<string, TReportFace>;
    FPictures: TDictionary<string, Integer>;
    FBitmaps: TDictionary<string, Integer>;
    FShadings: TDictionary<string, string>;
    FNotes: TList<string>;
    FNoteCounts: TDictionary<string, Integer>;
    FNamed: Integer;
    function TableOf(const AFace: IDWriteFontFace; const ATag: string): TBytes;
    function FunctionText(const AStops: TArray<D2D1_GRADIENT_STOP>): string;
    function ShadingOf(AKind: Integer; const ACoords: string; const AStops: TArray<D2D1_GRADIENT_STOP>): string;
  public
    constructor Create(AFile: TPdfFile; const AContext: ID2D1DeviceContext; ADpi: Integer);
    destructor Destroy; override;
    function FaceOf(const AFace: IDWriteFontFace): TFaceEntry;
    function PaintOf(const ABrush: ID2D1Brush; AColor: PD2D1_COLOR_F): TPaint;
    { a bitmap's dots: False where they cannot be read as they are }
    function Pixels(const ABitmap: ID2D1Bitmap; const APart: D2D_RECT_U; out AColors, AAlphas: TBytes): Boolean;
    { the picture in the file, the same dots once; -1: not read. AKept: the bitmap is the application's own and stays
      (its address then tells it); one Direct2D makes for the call alone (a coloured glyph) is read each time }
    function PictureOf(const ABitmap: ID2D1Bitmap; const APart: D2D_RECT_U; AKept: Boolean): Integer;
    function AddPixels(AWidth, AHeight: Integer; const AColors, AAlphas: TBytes): Integer;
    { where a part is drawn again to become a picture; nil: no such device }
    function Raster: ID2D1DeviceContext;
    function NextName(const APrefix: string): string;
    procedure Note(const AText: string);
    function Notes: TArray<string>;
    property PdfFile: TPdfFile read FFile;
    property Context: ID2D1DeviceContext read FContext;
    property Dpi: Integer read FDpi;
    property Page: Integer read FPage write FPage;
  end;

  TLayer = record
    { drawn apart and laid over as one: what makes a layer's opacity one for all it holds }
    Grouped: Boolean;
    Opacity: Single;
    Outer: TStringBuilder;
  end;

  { One page's commands, as Direct2D plays them back }
  TPageSink = class(TInterfacedObject, ID2D1CommandSink)
  private
    FBook: TPdfBook;
    FFile: TPdfFile;
    FText: TStringBuilder;
    FLayers: TList<TLayer>;
    FClips: Integer;
    FWorld: D2D_MATRIX_3X2_F;
    FWidth: Single;
    FHeight: Single;
    FFailed: Boolean;
    FBlended: Boolean;
    procedure Failed(AError: Exception);
    function PathOf(const AGeometry: ID2D1Geometry; AFilledOnly: Boolean; AWorld: PD2D_MATRIX_3X2_F;
      out AWinding: Boolean): string;
    function RectPath(const ARect: D2D_RECT_F): string;
    function CornersPath(const ARect: D2D_RECT_F; const AWorld: D2D_MATRIX_3X2_F): string;
    function DeviceBounds(const ARect: D2D_RECT_F; const AWorld: D2D_MATRIX_3X2_F): D2D_RECT_F;
    function StyleText(const AStyle: ID2D1StrokeStyle; AWidth: Single; out AExact: Boolean): string;
    { False: the brush is not one a PDF paints with }
    function Fill(const APath: string; AWinding: Boolean; const ABrush: ID2D1Brush; AColor: PD2D1_COLOR_F;
      const AWorld: D2D_MATRIX_3X2_F): Boolean;
    function Stroke(const APath: string; const ABrush: ID2D1Brush; AWidth: Single; const AStyle: ID2D1StrokeStyle;
      const AWorld: D2D_MATRIX_3X2_F): Boolean;
    procedure StrokeGeometry(const AGeometry: ID2D1Geometry; const ABrush: ID2D1Brush; AWidth: Single;
      const AStyle: ID2D1StrokeStyle);
    procedure Picture(const ABounds: D2D_RECT_F; const AWorld: D2D_MATRIX_3X2_F; const ANote: string;
      const ADraw: TDrawProc);
    procedure PlaceBitmap(const ABitmap: ID2D1Bitmap; const ATarget: D2D_RECT_F; ASource: PD2D_RECT_F;
      AOpacity: Single; AKept: Boolean);
    function RunGeometry(constref ARun: DWRITE_GLYPH_RUN): ID2D1Geometry;
    procedure RunAsShapes(AX, AY: Single; constref ARun: DWRITE_GLYPH_RUN; const ABrush: ID2D1Brush;
      const ANote: string);
    procedure RunAsText(AX, AY: Single; constref ARun: DWRITE_GLYPH_RUN; ADescription: PDWRITE_GLYPH_RUN_DESCRIPTION;
      const AEntry: TFaceEntry; const APaint: TPaint);
    procedure Run(AX, AY: Single; constref ARun: DWRITE_GLYPH_RUN; ADescription: PDWRITE_GLYPH_RUN_DESCRIPTION;
      const ABrush: ID2D1Brush);
  public
    constructor Create(ABook: TPdfBook; AWidth, AHeight: Single);
    destructor Destroy; override;
    { the page's content; what was left open is closed }
    function Content: string;
    property HasFailed: Boolean read FFailed;

    function BeginDraw: HRESULT; stdcall;
    function EndDraw: HRESULT; stdcall;
    function SetAntialiasMode(antialiasMode: D2D1_ANTIALIAS_MODE): HRESULT; stdcall;
    function SetTags(tag1: UInt64; tag2: UInt64): HRESULT; stdcall;
    function SetTextAntialiasMode(textAntialiasMode: D2D1_TEXT_ANTIALIAS_MODE): HRESULT; stdcall;
    function SetTextRenderingParams(textRenderingParams: IDWriteRenderingParams): HRESULT; stdcall;
    function SetTransform(constref transform: D2D_MATRIX_3X2_F): HRESULT; stdcall;
    function SetPrimitiveBlend(primitiveBlend: D2D1_PRIMITIVE_BLEND): HRESULT; stdcall;
    function SetUnitMode(unitMode: D2D1_UNIT_MODE): HRESULT; stdcall;
    function Clear(aColor: PD2D1_COLOR_F): HRESULT; stdcall;
    function DrawGlyphRun(baselineOrigin: D2D_POINT_2F; constref aGlyphRun: DWRITE_GLYPH_RUN;
      glyphRunDescription: PDWRITE_GLYPH_RUN_DESCRIPTION; foregroundBrush: ID2D1Brush;
      measuringMode: DWRITE_MEASURING_MODE): HRESULT; stdcall;
    function DrawLine(point0: D2D_POINT_2F; point1: D2D_POINT_2F; brush: ID2D1Brush; strokeWidth: Single;
      strokeStyle: ID2D1StrokeStyle): HRESULT; stdcall;
    function DrawGeometry(geometry: ID2D1Geometry; brush: ID2D1Brush; strokeWidth: Single;
      strokeStyle: ID2D1StrokeStyle): HRESULT; stdcall;
    function DrawRectangle(constref aRect: D2D_RECT_F; brush: ID2D1Brush; strokeWidth: Single;
      strokeStyle: ID2D1StrokeStyle): HRESULT; stdcall;
    function DrawBitmap(aBitmap: ID2D1Bitmap; destinationRectangle: PD2D_RECT_F; opacity: Single;
      aInterpolationMode: D2D1_INTERPOLATION_MODE; sourceRectangle: PD2D_RECT_F;
      perspectiveTransform: PD2D_MATRIX_4X4_F): HRESULT; stdcall;
    function DrawImage(aImage: ID2D1Image; targetOffset: PD2D_POINT_2F; imageRectangle: PD2D_RECT_F;
      aInterpolationMode: D2D1_INTERPOLATION_MODE; compositeMode: D2D1_COMPOSITE_MODE): HRESULT; stdcall;
    function DrawGdiMetafile(gdiMetafile: ID2D1GdiMetafile; targetOffset: PD2D_POINT_2F): HRESULT; stdcall;
    function FillMesh(mesh: ID2D1Mesh; brush: ID2D1Brush): HRESULT; stdcall;
    function FillOpacityMask(opacityMask: ID2D1Bitmap; brush: ID2D1Brush; destinationRectangle: PD2D_RECT_F;
      sourceRectangle: PD2D_RECT_F): HRESULT; stdcall;
    function FillGeometry(geometry: ID2D1Geometry; brush: ID2D1Brush; opacityBrush: ID2D1Brush): HRESULT; stdcall;
    function FillRectangle(constref aRect: D2D_RECT_F; brush: ID2D1Brush): HRESULT; stdcall;
    function PushAxisAlignedClip(constref clipRect: D2D_RECT_F; antialiasMode: D2D1_ANTIALIAS_MODE): HRESULT; stdcall;
    function PushLayer(constref layerParameters1: D2D1_LAYER_PARAMETERS1; layer: ID2D1Layer): HRESULT; stdcall;
    function PopAxisAlignedClip: HRESULT; stdcall;
    function PopLayer: HRESULT; stdcall;
  end;

{$REGION 'numbers and matrices'}
function Places(AValue: Double; ADigits: Integer): string;
begin
  if IsNan(AValue) or IsInfinite(AValue) or (Abs(AValue) > 1.0e9) then
    Exit('0');

  var Unity: Int64 := 1;
  for var I := 1 to ADigits do
    Unity := Unity * 10;
  var Scaled: Int64 := Round(Abs(AValue) * Unity);
  if Scaled = 0 then
    Exit('0');

  Result := IntToStr(Scaled div Unity);
  var Rest := Scaled mod Unity;
  if Rest <> 0 then
  begin
    var Digits := IntToStr(Rest);
    while Length(Digits) < ADigits do
      Digits := '0' + Digits;
    while Digits[Length(Digits)] = '0' do
      SetLength(Digits, Length(Digits) - 1);
    Result := Result + '.' + Digits;
  end;
  if AValue < 0 then
    Result := '-' + Result;
end;

{ a length on the page: a thousandth of a unit }
function Num(AValue: Double): string;
begin
  Result := Places(AValue, 3);
end;

{ a matrix's part: a small scale is still a scale }
function Fine(AValue: Double): string;
begin
  Result := Places(AValue, 6);
end;

function IsIdentity(const AMatrix: D2D_MATRIX_3X2_F): Boolean;
begin
  Result := (AMatrix.m11 = 1) and (AMatrix.m12 = 0) and (AMatrix.m21 = 0) and (AMatrix.m22 = 1) and (AMatrix.dx = 0) and
    (AMatrix.dy = 0);
end;

function MatrixOf(A11, A12, A21, A22, ADx, ADy: Single): D2D_MATRIX_3X2_F;
begin
  Result.m11 := A11;
  Result.m12 := A12;
  Result.m21 := A21;
  Result.m22 := A22;
  Result.dx := ADx;
  Result.dy := ADy;
end;

{ "a b c d e f cm ", or nothing where it changes nothing }
function MatrixText(const AMatrix: D2D_MATRIX_3X2_F): string;
begin
  if IsIdentity(AMatrix) then
    Exit('');
  Result := Format('%s %s %s %s %s %s cm ', [Fine(AMatrix.m11), Fine(AMatrix.m12), Fine(AMatrix.m21),
    Fine(AMatrix.m22), Num(AMatrix.dx), Num(AMatrix.dy)]);
end;

function Moved(const APoint: D2D_POINT_2F; const AMatrix: D2D_MATRIX_3X2_F): D2D_POINT_2F;
begin
  Result.x := APoint.x * AMatrix.m11 + APoint.y * AMatrix.m21 + AMatrix.dx;
  Result.y := APoint.x * AMatrix.m12 + APoint.y * AMatrix.m22 + AMatrix.dy;
end;

function PointOf(AX, AY: Single): D2D_POINT_2F;
begin
  Result.x := AX;
  Result.y := AY;
end;

function RectOf(ALeft, ATop, ARight, ABottom: Single): D2D_RECT_F;
begin
  Result.left := ALeft;
  Result.top := ATop;
  Result.right := ARight;
  Result.bottom := ABottom;
end;

function ByteOf(AValue: Single): Byte;
begin
  Result := EnsureRange(Round(AValue * 255), 0, 255);
end;

function IsNoLetter(ALetter: Char): Boolean;
begin
  Result := (ALetter = WordJoiner) or (ALetter = ZeroWidthSpace) or (ALetter = ZeroWidthNoBreak);
end;

function HexText(const AText: string): string;
begin
  Result := '';
  for var Letter in AText do
    Result := Result + IntToHex(Ord(Letter), 4);
end;
{$ENDREGION}

{$REGION 'TPrintPdfSettings, TPrintPdfResult'}
class function TPrintPdfSettings.Default: TPrintPdfSettings;
begin
  Result.Dpi := 0;
  Result.Protection := TReportPdfProtection.None;
  { a record's result is not cleared: left out, PDF/A was on by chance and a password refused }
  Result.Archive := False;
  Result.Attachments := nil;
  Result.Author := '';
  Result.Subject := '';
  Result.Keywords := '';
  Result.Created := 0;
end;

function TPrintPdfResult.IsVector: Boolean;
begin
  Result := (Pages > 0) and (PicturePages = 0) and (Length(Notes) = 0);
end;
{$ENDREGION}

{$REGION 'TPathText'}
constructor TPathText.Create(AFilledOnly: Boolean);
begin
  inherited Create;
  FText := TStringBuilder.Create;
  FFilledOnly := AFilledOnly;
end;

destructor TPathText.Destroy;
begin
  FText.Free;
  inherited;
end;

procedure TPathText.SetFillMode(aFillMode: D2D1_FILL_MODE); stdcall;
begin
  FWinding := aFillMode = D2D1_FILL_MODE_WINDING;
end;

procedure TPathText.SetSegmentFlags(vertexFlags: D2D1_PATH_SEGMENT); stdcall;
begin
  { how a join is drawn at a point: the stroke's own style says it for the whole path }
end;

procedure TPathText.BeginFigure(startPoint: D2D_POINT_2F; figureBegin: D2D1_FIGURE_BEGIN); stdcall;
begin
  FSkipping := FFilledOnly and (figureBegin = D2D1_FIGURE_BEGIN_HOLLOW);
  if not FSkipping then
    FText.Append(Num(startPoint.x)).Append(' ').Append(Num(startPoint.y)).Append(' m ');
end;

procedure TPathText.AddLines(aPoints: PD2D_POINT_2F; pointsCount: Cardinal); stdcall;
begin
  if FSkipping or (aPoints = nil) then
    Exit;
  var Points := PPointArray(aPoints);
  for var I := 0 to Integer(pointsCount) - 1 do
    FText.Append(Num(Points^[I].x)).Append(' ').Append(Num(Points^[I].y)).Append(' l ');
end;

procedure TPathText.AddBeziers(beziers: PD2D1_BEZIER_SEGMENT; beziersCount: Cardinal); stdcall;
begin
  if FSkipping or (beziers = nil) then
    Exit;
  var Curves := PBezierArray(beziers);
  for var I := 0 to Integer(beziersCount) - 1 do
    FText.Append(Num(Curves^[I].point1.x)).Append(' ').Append(Num(Curves^[I].point1.y)).Append(' ')
      .Append(Num(Curves^[I].point2.x)).Append(' ').Append(Num(Curves^[I].point2.y)).Append(' ')
      .Append(Num(Curves^[I].point3.x)).Append(' ').Append(Num(Curves^[I].point3.y)).Append(' c ');
end;

procedure TPathText.EndFigure(figureEnd: D2D1_FIGURE_END); stdcall;
begin
  if not FSkipping and (figureEnd = D2D1_FIGURE_END_CLOSED) then
    FText.Append('h ');
  FSkipping := False;
end;

function TPathText.Close: HRESULT; stdcall;
begin
  Result := S_OK;
end;

function TPathText.Text: string;
begin
  Result := FText.ToString;
end;
{$ENDREGION}

{$REGION 'TPdfBook'}
constructor TPdfBook.Create(AFile: TPdfFile; const AContext: ID2D1DeviceContext; ADpi: Integer);
begin
  inherited Create;
  FFile := AFile;
  FContext := AContext;
  FDpi := Max(1, ADpi);
  FEntries := TDictionary<Pointer, TFaceEntry>.Create;
  FHeld := TList<IUnknown>.Create;
  FFaces := TObjectDictionary<string, TReportFace>.Create([doOwnsValues]);
  FPictures := TDictionary<string, Integer>.Create;
  FBitmaps := TDictionary<string, Integer>.Create;
  FShadings := TDictionary<string, string>.Create;
  FNotes := TList<string>.Create;
  FNoteCounts := TDictionary<string, Integer>.Create;
end;

destructor TPdfBook.Destroy;
begin
  FNoteCounts.Free;
  FNotes.Free;
  FShadings.Free;
  FBitmaps.Free;
  FPictures.Free;
  FFaces.Free;
  FHeld.Free;
  FEntries.Free;
  FRaster := nil;
  FContext := nil;
  inherited;
end;

function TPdfBook.NextName(const APrefix: string): string;
begin
  Inc(FNamed);
  Result := APrefix + IntToStr(FNamed);
end;

procedure TPdfBook.Note(const AText: string);
begin
  var Key := Format('%d|%s', [FPage, AText]);
  var Count := 0;
  if not FNoteCounts.TryGetValue(Key, Count) then
    FNotes.Add(Key);
  FNoteCounts.AddOrSetValue(Key, Count + 1);
end;

function TPdfBook.Notes: TArray<string>;
begin
  SetLength(Result, FNotes.Count);
  for var I := 0 to FNotes.Count - 1 do
  begin
    var Key := FNotes[I];
    var Split := Pos('|', Key);
    Result[I] := SRes(@SPrintPdfNoteFormat, [StrToIntDef(Copy(Key, 1, Split - 1), 0), Copy(Key, Split + 1, MaxInt),
      FNoteCounts[Key]]);
  end;
end;

function TPdfBook.TableOf(const AFace: IDWriteFontFace; const ATag: string): TBytes;
begin
  Result := nil;
  var Code: Cardinal := Cardinal(Ord(ATag[1])) or (Cardinal(Ord(ATag[2])) shl 8) or (Cardinal(Ord(ATag[3])) shl 16) or
    (Cardinal(Ord(ATag[4])) shl 24);
  var Data: Pointer := nil;
  var Size: Cardinal := 0;
  var Holder: Pointer := nil;
  var Found: BOOL := False;
  if not Succeeded(AFace.TryGetFontTable(Code, Data, Size, Holder, Found)) then
    Exit;
  try
    if Found and (Data <> nil) and (Size > 0) then
    begin
      SetLength(Result, Size);
      Move(Data^, Result[0], Size);
    end;
  finally
    AFace.ReleaseFontTable(Holder);
  end;
end;

{ the name a face goes by (name 4, Windows' Unicode), for a note }
function FaceCaption(const ANames: TBytes): string;
begin
  Result := '';
  var WordAt: TFunc<Integer, Integer> :=
    function(AOffset: Integer): Integer
    begin
      Result := if AOffset + 1 < Length(ANames) then (ANames[AOffset] shl 8) or ANames[AOffset + 1] else 0;
    end;

  if Length(ANames) < 6 then
    Exit;
  for var I := 0 to WordAt(2) - 1 do
  begin
    var Entry := 6 + I * 12;
    if (WordAt(Entry) = 3) and (WordAt(Entry + 6) = 4) then
    begin
      var Start := WordAt(4) + WordAt(Entry + 10);
      var Caption := '';
      for var J := 0 to WordAt(Entry + 8) div 2 - 1 do
        Caption := Caption + Char(WordAt(Start + J * 2));
      { the English one where there is one }
      if (Result = '') or (WordAt(Entry + 4) = $0409) then
        Result := Caption;
    end;
  end;
end;

function TPdfBook.FaceOf(const AFace: IDWriteFontFace): TFaceEntry;
begin
  if FEntries.TryGetValue(Pointer(AFace), Result) then
    Exit;

  Result := Default(TFaceEntry);
  var Simulated := Cardinal(AFace.GetSimulations);
  Result.Bolder := Simulated and Cardinal(DWRITE_FONT_SIMULATIONS_BOLD) <> 0;
  Result.Leaning := Simulated and Cardinal(DWRITE_FONT_SIMULATIONS_OBLIQUE) <> 0;

  { one file's face, whichever object DirectWrite hands out for it: the head table is a file's own (its checksum,
    its dates), and a collection's faces differ by their names }
  var Head := TableOf(AFace, 'head');
  var Names := TableOf(AFace, 'name');
  Result.Caption := FaceCaption(Names);
  var Key := HexOf(Head) + '|' + IntToStr(AFace.GetIndex) + '|' + IntToStr(Length(Names)) + '|' + Result.Caption;

  if not FFaces.TryGetValue(Key, Result.Face) then
  begin
    Result.Face := nil;
    var Tables := TDictionary<string, TBytes>.Create;
    try
      Tables.Add('head', Head);
      Tables.Add('name', Names);
      for var Tag in TArray<string>.Create('hhea', 'hmtx', 'maxp', 'cmap', 'glyf', 'loca', 'OS/2', 'cvt ', 'fpgm',
        'prep') do
      begin
        var Bytes := TableOf(AFace, Tag);
        if Bytes <> nil then
          Tables.Add(Tag, Bytes);
      end;

      { a variable face's outlines are its default's: the weight drawn is not in them }
      if (Head <> nil) and TReportFace.HasOutlines(Tables) and (TableOf(AFace, 'fvar') = nil) then
      begin
        var Weight := 400;
        var Slanted := False;
        var Os2: TBytes;
        if Tables.TryGetValue('OS/2', Os2) and (Length(Os2) >= 64) then
        begin
          Weight := (Os2[4] shl 8) or Os2[5];
          Slanted := Os2[63] and 1 <> 0;
        end;
        { as it is: what DirectWrite adds to it is drawn here (Bolder, Leaning), not by the face }
        Result.Face := TReportFace.Create(Key, Weight >= 600, Slanted, Tables);
        Tables := nil;
        FFaces.Add(Key, Result.Face);
      end;
    finally
      Tables.Free;
    end;
  end;

  if Result.Face = nil then
    Result.Kind := fkShapes
  else if not Result.Face.MayEmbed then
    Result.Kind := fkPicture
  else
    Result.Kind := fkText;

  FHeld.Add(AFace);
  FEntries.Add(Pointer(AFace), Result);
end;

function TPdfBook.FunctionText(const AStops: TArray<D2D1_GRADIENT_STOP>): string;
begin
  var Part: TFunc<Integer, Integer, string> :=
    function(AFrom, ATo: Integer): string
    begin
      Result := Format('<</FunctionType 2/Domain[0 1]/C0[%s %s %s]/C1[%s %s %s]/N 1>>', [Num(AStops[AFrom].color.r),
        Num(AStops[AFrom].color.g), Num(AStops[AFrom].color.b), Num(AStops[ATo].color.r), Num(AStops[ATo].color.g),
        Num(AStops[ATo].color.b)]);
    end;

  if Length(AStops) = 2 then
    Exit(Part(0, 1));

  var Parts := '';
  var Bounds := '';
  var Encode := '';
  for var I := 0 to High(AStops) - 1 do
  begin
    Parts := Parts + Part(I, I + 1);
    Encode := Encode + '0 1 ';
    if I > 0 then
      Bounds := Bounds + Fine(AStops[I].position) + ' ';
  end;
  Result := Format('<</FunctionType 3/Domain[0 1]/Functions[%s]/Bounds[%s]/Encode[%s]>>', [Parts, Bounds, Encode]);
end;

function TPdfBook.ShadingOf(AKind: Integer; const ACoords: string; const AStops: TArray<D2D1_GRADIENT_STOP>): string;
begin
  var Entry := Format('<</ShadingType %d/ColorSpace/DeviceRGB/Coords[%s]/Function%s/Extend[true true]>>', [AKind,
    ACoords, FunctionText(AStops)]);
  if FShadings.TryGetValue(Entry, Result) then
    Exit;

  var Number := FFile.Reserve;
  FFile.BeginObject(Number);
  FFile.Put(Entry + #10'endobj'#10);
  Result := NextName('S');
  FFile.AddResource('Shading', Result, Number);
  FShadings.Add(Entry, Result);
end;

function TPdfBook.PaintOf(const ABrush: ID2D1Brush; AColor: PD2D1_COLOR_F): TPaint;
begin
  Result := Default(TPaint);
  if AColor <> nil then
  begin
    Result.Kind := pkSolid;
    Result.Red := AColor^.r;
    Result.Green := AColor^.g;
    Result.Blue := AColor^.b;
    Result.Alpha := AColor^.a;
    Exit;
  end;
  if ABrush = nil then
    Exit;

  var Solid: ID2D1SolidColorBrush;
  if Supports(ABrush, ID2D1SolidColorBrush, Solid) then
  begin
    var Color: D2D1_COLOR_F;
    Solid.GetColor(Color);
    Result.Kind := pkSolid;
    Result.Red := Color.r;
    Result.Green := Color.g;
    Result.Blue := Color.b;
    Result.Alpha := Color.a * ABrush.GetOpacity;
    Exit;
  end;

  var Linear: ID2D1LinearGradientBrush;
  var Radial: ID2D1RadialGradientBrush;
  var Collection: ID2D1GradientStopCollection;
  if Supports(ABrush, ID2D1LinearGradientBrush, Linear) then
    Linear.GetGradientStopCollection(Collection)
  else if Supports(ABrush, ID2D1RadialGradientBrush, Radial) then
    Radial.GetGradientStopCollection(Collection);
  if (Collection = nil) or (Collection.GetExtendMode <> D2D1_EXTEND_MODE_CLAMP) or
    (Collection.GetColorInterpolationGamma <> D2D1_GAMMA_2_2) then
    Exit;

  var Count := Integer(Collection.GetGradientStopCount);
  if Count < 1 then
    Exit;
  var Given: TArray<D2D1_GRADIENT_STOP>;
  SetLength(Given, Count);
  Collection.GetGradientStops(@Given[0], Count);

  { a PDF's shading has one opacity: stops that differ in it are not a shading }
  for var I := 1 to Count - 1 do
    if Abs(Given[I].color.a - Given[0].color.a) > 0.004 then
      Exit;

  { from 0 to 1, each stop after the one before: a colour holds before the first stop and after the last }
  var Stops: TArray<D2D1_GRADIENT_STOP> := nil;
  if Given[0].position > 0 then
  begin
    Stops := [Given[0]];
    Stops[0].position := 0;
  end;
  for var I := 0 to Count - 1 do
  begin
    var Stop := Given[I];
    Stop.position := EnsureRange(Stop.position, 0, 1);
    if (Stops <> nil) and (Stop.position <= Stops[High(Stops)].position) then
      Stop.position := Min(1, Stops[High(Stops)].position + 0.0001);
    Stops := Stops + [Stop];
  end;
  if Stops[High(Stops)].position < 1 then
  begin
    Stops := Stops + [Stops[High(Stops)]];
    Stops[High(Stops)].position := 1;
  end;
  if Length(Stops) < 2 then
    Stops := Stops + [Stops[0]];

  var Placed: D2D_MATRIX_3X2_F;
  ABrush.GetTransform(Placed);
  Result.Alpha := Given[0].color.a * ABrush.GetOpacity;
  Result.Placement := MatrixText(Placed);

  if Linear <> nil then
  begin
    var Start, Finish: D2D_POINT_2F;
    Linear.GetStartPoint(Start);
    Linear.GetEndPoint(Finish);
    Result.Shading := ShadingOf(2, Format('%s %s %s %s', [Num(Start.x), Num(Start.y), Num(Finish.x), Num(Finish.y)]),
      Stops);
  end
  else
  begin
    var Center, Origin: D2D_POINT_2F;
    Radial.GetCenter(Center);
    Radial.GetGradientOriginOffset(Origin);
    var RadiusX := Radial.GetRadiusX;
    var RadiusY := Radial.GetRadiusY;
    if (RadiusX <= 0) or (RadiusY <= 0) then
      Exit;
    { a circle of one, stretched to the ellipse }
    Result.Placement := Result.Placement + MatrixText(MatrixOf(RadiusX, 0, 0, RadiusY, Center.x, Center.y));
    Result.Shading := ShadingOf(3, Format('%s %s 0 0 0 1', [Fine(Origin.x / RadiusX), Fine(Origin.y / RadiusY)]), Stops);
  end;
  Result.Kind := pkShading;
end;

function TPdfBook.Pixels(const ABitmap: ID2D1Bitmap; const APart: D2D_RECT_U; out AColors, AAlphas: TBytes): Boolean;
begin
  Result := False;
  AColors := nil;
  AAlphas := nil;

  var Kind: D2D1_PIXEL_FORMAT;
  ABitmap.GetPixelFormat(Kind);
  if Kind.format <> DXGI_FORMAT_B8G8R8A8_UNORM then
    Exit;
  var Width := Integer(APart.right) - Integer(APart.left);
  var Height := Integer(APart.bottom) - Integer(APart.top);
  if (Width <= 0) or (Height <= 0) then
    Exit;

  { a bitmap that is drawn with is not one that is read: a copy that is }
  var Properties := Default(D2D1_BITMAP_PROPERTIES1);
  Properties.pixelFormat := Kind;
  Properties.dpiX := 96;
  Properties.dpiY := 96;
  Properties.bitmapOptions := D2D1_BITMAP_OPTIONS(Cardinal(D2D1_BITMAP_OPTIONS_CPU_READ) or
    Cardinal(D2D1_BITMAP_OPTIONS_CANNOT_DRAW));
  var Readable: ID2D1Bitmap1;
  if not Succeeded(FContext.CreateBitmap(D2D1SizeU(Width, Height), nil, 0, Properties, Readable)) then
    Exit;
  var Part := APart;
  if not Succeeded(Readable.CopyFromBitmap(nil, ABitmap, @Part)) then
    Exit;

  var Mapped: D2D1_MAPPED_RECT;
  if not Succeeded(Readable.Map(D2D1_MAP_OPTIONS_READ, Mapped)) then
    Exit;
  try
    SetLength(AColors, Width * Height * 3);
    SetLength(AAlphas, Width * Height);
    var Straight := Kind.alphaMode = D2D1_ALPHA_MODE_STRAIGHT;
    var Opaque := Kind.alphaMode = D2D1_ALPHA_MODE_IGNORE;
    var Solid := True;
    for var I := 0 to Height - 1 do
    begin
      var Dot := Mapped.bits + NativeUInt(I) * Mapped.pitch;
      var Place := I * Width;
      for var J := 0 to Width - 1 do
      begin
        var Shown: Integer := if Opaque then 255 else Dot[3];
        var Blue: Integer := Dot[0];
        var Green: Integer := Dot[1];
        var Red: Integer := Dot[2];
        { the colours are stored already dimmed by the opacity: a PDF's are not }
        if not Straight and (Shown > 0) and (Shown < 255) then
        begin
          Red := Min(255, (Red * 255 + Shown div 2) div Shown);
          Green := Min(255, (Green * 255 + Shown div 2) div Shown);
          Blue := Min(255, (Blue * 255 + Shown div 2) div Shown);
        end;
        AColors[(Place + J) * 3] := Red;
        AColors[(Place + J) * 3 + 1] := Green;
        AColors[(Place + J) * 3 + 2] := Blue;
        AAlphas[Place + J] := Shown;
        Solid := Solid and (Shown = 255);
        Inc(Dot, 4);
      end;
    end;
    if Solid then
      AAlphas := nil;
    Result := True;
  finally
    Readable.Unmap;
  end;
end;

function TPdfBook.AddPixels(AWidth, AHeight: Integer; const AColors, AAlphas: TBytes): Integer;
begin
  { the same dots once: a logo on every page, a mark drawn row after row }
  var Mixed: UInt64 := 14695981039346656037;
  var Summed: Cardinal := 0;
  {$push}{$Q-}{$R-}
  for var I := 0 to High(AColors) do
  begin
    Mixed := (Mixed xor AColors[I]) * 1099511628211;
    Summed := Summed * 31 + AColors[I];
  end;
  for var I := 0 to High(AAlphas) do
  begin
    Mixed := (Mixed xor AAlphas[I]) * 1099511628211;
    Summed := Summed * 31 + AAlphas[I];
  end;
  {$pop}
  var Key := Format('%d|%d|%d|%x|%x', [AWidth, AHeight, Length(AAlphas), Mixed, Summed]);
  if FPictures.TryGetValue(Key, Result) then
    Exit;
  Result := FFile.AddPixels(AWidth, AHeight, AColors, AAlphas);
  FPictures.Add(Key, Result);
end;

function TPdfBook.PictureOf(const ABitmap: ID2D1Bitmap; const APart: D2D_RECT_U; AKept: Boolean): Integer;
begin
  var Key := Format('%p|%d|%d|%d|%d', [Pointer(ABitmap), APart.left, APart.top, APart.right, APart.bottom]);
  if AKept and FBitmaps.TryGetValue(Key, Result) then
    Exit;

  var Colors, Alphas: TBytes;
  Result := -1;
  if Pixels(ABitmap, APart, Colors, Alphas) then
    Result := AddPixels(Integer(APart.right) - Integer(APart.left), Integer(APart.bottom) - Integer(APart.top), Colors,
      Alphas);
  if AKept then
  begin
    { held: the address stays this bitmap's while the file is written }
    FHeld.Add(ABitmap);
    FBitmaps.Add(Key, Result);
  end;
end;

function TPdfBook.Raster: ID2D1DeviceContext;
begin
  if (FRaster = nil) and (FContext <> nil) then
  begin
    var Device: ID2D1Device;
    FContext.GetDevice(Device);
    if (Device = nil) or not Succeeded(Device.CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, FRaster)) then
      FRaster := nil;
  end;
  Result := FRaster;
end;
{$ENDREGION}

{$REGION 'TPageSink: the page'}
constructor TPageSink.Create(ABook: TPdfBook; AWidth, AHeight: Single);
begin
  inherited Create;
  FBook := ABook;
  FFile := ABook.PdfFile;
  FText := TStringBuilder.Create;
  FLayers := TList<TLayer>.Create;
  FWorld := MatrixOf(1, 0, 0, 1, 0, 0);
  FWidth := AWidth;
  FHeight := AHeight;
end;

destructor TPageSink.Destroy;
begin
  for var Layer in FLayers do
    if Layer.Grouped then
    begin
      FText.Free;
      FText := Layer.Outer;
    end;
  FLayers.Free;
  FText.Free;
  inherited;
end;

procedure TPageSink.Failed(AError: Exception);
begin
  FFailed := True;
  TLog.Instance.Warn('PDF: ' + AError.ClassName + ': ' + AError.Message, 'PRINT');
end;

function TPageSink.Content: string;
begin
  while FLayers.Count > 0 do
    PopLayer;
  while FClips > 0 do
    PopAxisAlignedClip;
  { the page's unit is a 96th of an inch and its top is 0: a PDF's is a point, and its bottom }
  Result := Format('%s 0 0 %s 0 %s cm'#10, [Fine(PointsPerUnit), Fine(-PointsPerUnit), Num(FHeight * PointsPerUnit)]) +
    FText.ToString;
end;

function TPageSink.BeginDraw: HRESULT; stdcall;
begin
  Result := S_OK;
end;

function TPageSink.EndDraw: HRESULT; stdcall;
begin
  Result := S_OK;
end;

function TPageSink.SetAntialiasMode(antialiasMode: D2D1_ANTIALIAS_MODE): HRESULT; stdcall;
begin
  Result := S_OK;
end;

function TPageSink.SetTags(tag1: UInt64; tag2: UInt64): HRESULT; stdcall;
begin
  Result := S_OK;
end;

function TPageSink.SetTextAntialiasMode(textAntialiasMode: D2D1_TEXT_ANTIALIAS_MODE): HRESULT; stdcall;
begin
  Result := S_OK;
end;

function TPageSink.SetTextRenderingParams(textRenderingParams: IDWriteRenderingParams): HRESULT; stdcall;
begin
  Result := S_OK;
end;

function TPageSink.SetTransform(constref transform: D2D_MATRIX_3X2_F): HRESULT; stdcall;
begin
  FWorld := transform;
  Result := S_OK;
end;

function TPageSink.SetPrimitiveBlend(primitiveBlend: D2D1_PRIMITIVE_BLEND): HRESULT; stdcall;
begin
  var Blended := primitiveBlend <> D2D1_PRIMITIVE_BLEND_SOURCE_OVER;
  if Blended and not FBlended then
    FBook.Note(SRes(@SPrintPdfBlend));
  FBlended := Blended;
  Result := S_OK;
end;

function TPageSink.SetUnitMode(unitMode: D2D1_UNIT_MODE): HRESULT; stdcall;
begin
  { the recorder's context is 96 dots an inch: a dot is a unit }
  Result := S_OK;
end;

function TPageSink.Clear(aColor: PD2D1_COLOR_F): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if (aColor = nil) or (aColor^.a <= 0) then
      Exit;
    var Paint := FBook.PaintOf(nil, aColor);
    FText.Append('q ');
    if ByteOf(Paint.Alpha) < 255 then
      FText.Append('/').Append(FFile.Alpha(ByteOf(Paint.Alpha))).Append(' gs ');
    FText.Append(Format('%s %s %s rg %s f Q'#10, [Num(Paint.Red), Num(Paint.Green), Num(Paint.Blue),
      RectPath(RectOf(0, 0, FWidth, FHeight))]));
  except
    on Error: Exception do
      Failed(Error);
  end;
end;
{$ENDREGION}

{$REGION 'TPageSink: paths, fills, strokes'}
function TPageSink.PathOf(const AGeometry: ID2D1Geometry; AFilledOnly: Boolean; AWorld: PD2D_MATRIX_3X2_F;
  out AWinding: Boolean): string;
begin
  var Path := TPathText.Create(AFilledOnly);
  var Sink: ID2D1SimplifiedGeometrySink := Path;
  if not Succeeded(AGeometry.Simplify(D2D1_GEOMETRY_SIMPLIFICATION_OPTION_CUBICS_AND_LINES, AWorld, 0.25, Sink)) then
    Exit('');
  AWinding := Path.Winding;
  Result := Path.Text;
end;

function TPageSink.RectPath(const ARect: D2D_RECT_F): string;
begin
  Result := Format('%s %s %s %s re ', [Num(ARect.left), Num(ARect.top), Num(ARect.right - ARect.left),
    Num(ARect.bottom - ARect.top)]);
end;

function TPageSink.CornersPath(const ARect: D2D_RECT_F; const AWorld: D2D_MATRIX_3X2_F): string;
begin
  var First := Moved(PointOf(ARect.left, ARect.top), AWorld);
  var Second := Moved(PointOf(ARect.right, ARect.top), AWorld);
  var Third := Moved(PointOf(ARect.right, ARect.bottom), AWorld);
  var Fourth := Moved(PointOf(ARect.left, ARect.bottom), AWorld);
  Result := Format('%s %s m %s %s l %s %s l %s %s l h ', [Num(First.x), Num(First.y), Num(Second.x), Num(Second.y),
    Num(Third.x), Num(Third.y), Num(Fourth.x), Num(Fourth.y)]);
end;

function TPageSink.DeviceBounds(const ARect: D2D_RECT_F; const AWorld: D2D_MATRIX_3X2_F): D2D_RECT_F;
begin
  var Corners: array[0..3] of D2D_POINT_2F;
  Corners[0] := Moved(PointOf(ARect.left, ARect.top), AWorld);
  Corners[1] := Moved(PointOf(ARect.right, ARect.top), AWorld);
  Corners[2] := Moved(PointOf(ARect.right, ARect.bottom), AWorld);
  Corners[3] := Moved(PointOf(ARect.left, ARect.bottom), AWorld);
  Result := RectOf(Corners[0].x, Corners[0].y, Corners[0].x, Corners[0].y);
  for var I := 1 to 3 do
  begin
    Result.left := Min(Result.left, Corners[I].x);
    Result.top := Min(Result.top, Corners[I].y);
    Result.right := Max(Result.right, Corners[I].x);
    Result.bottom := Max(Result.bottom, Corners[I].y);
  end;
end;

function TPageSink.StyleText(const AStyle: ID2D1StrokeStyle; AWidth: Single; out AExact: Boolean): string;
begin
  AExact := True;
  Result := Num(AWidth) + ' w ';
  if AStyle = nil then
    { Direct2D's own: flat ends, mitred corners up to ten widths }
    Exit(Result + '5 M ');

  var Cap := AStyle.GetStartCap;
  var Dashed := AStyle.GetDashStyle <> D2D1_DASH_STYLE_SOLID;
  { a PDF has one end for a line and its dashes, and no pointed one }
  AExact := (Cap <> D2D1_CAP_STYLE_TRIANGLE) and (AStyle.GetEndCap = Cap) and (not Dashed or (AStyle.GetDashCap = Cap));
  if not AExact then
    Exit;

  if Cap = D2D1_CAP_STYLE_ROUND then
    Result := Result + '1 J '
  else if Cap = D2D1_CAP_STYLE_SQUARE then
    Result := Result + '2 J ';

  var Join := AStyle.GetLineJoin;
  if Join = D2D1_LINE_JOIN_ROUND then
    Result := Result + '1 j '
  else if Join = D2D1_LINE_JOIN_BEVEL then
    Result := Result + '2 j '
  else
    { Direct2D's limit is against half the width, a PDF's against the width }
    Result := Result + Num(Max(1, AStyle.GetMiterLimit / 2)) + ' M ';

  if Dashed then
  begin
    { in widths of the line }
    var Dashes: TArray<Single> := nil;
    var Kind := AStyle.GetDashStyle;
    if Kind = D2D1_DASH_STYLE_CUSTOM then
    begin
      SetLength(Dashes, AStyle.GetDashesCount);
      if Length(Dashes) > 0 then
        AStyle.GetDashes(@Dashes[0], Length(Dashes));
    end
    else if Kind = D2D1_DASH_STYLE_DASH then
      Dashes := [2, 2]
    else if Kind = D2D1_DASH_STYLE_DOT then
      Dashes := [0, 2]
    else if Kind = D2D1_DASH_STYLE_DASH_DOT then
      Dashes := [2, 2, 0, 2]
    else
      Dashes := [2, 2, 0, 2, 0, 2];

    var Total: Double := 0;
    var Pattern := '';
    for var Dash in Dashes do
    begin
      Total := Total + Abs(Dash) * AWidth;
      Pattern := Pattern + Num(Abs(Dash) * AWidth) + ' ';
    end;
    if Total > 0.0005 then
      Result := Result + Format('[%s] %s d ', [Pattern, Num(AStyle.GetDashOffset * AWidth)]);
  end;
end;

function TPageSink.Fill(const APath: string; AWinding: Boolean; const ABrush: ID2D1Brush; AColor: PD2D1_COLOR_F;
  const AWorld: D2D_MATRIX_3X2_F): Boolean;
begin
  var Paint := FBook.PaintOf(ABrush, AColor);
  Result := Paint.Kind <> pkNone;
  if not Result or (APath = '') or (ByteOf(Paint.Alpha) = 0) then
    Exit;

  FText.Append('q ').Append(MatrixText(AWorld));
  if ByteOf(Paint.Alpha) < 255 then
    FText.Append('/').Append(FFile.Alpha(ByteOf(Paint.Alpha))).Append(' gs ');
  if Paint.Kind = pkSolid then
    FText.Append(Format('%s %s %s rg ', [Num(Paint.Red), Num(Paint.Green), Num(Paint.Blue)])).Append(APath)
      .Append(if AWinding then 'f' else 'f*')
  else
    { the shape cuts the shading out }
    FText.Append(APath).Append(if AWinding then 'W n ' else 'W* n ').Append(Paint.Placement).Append('/')
      .Append(Paint.Shading).Append(' sh');
  FText.Append(' Q'#10);
end;

function TPageSink.Stroke(const APath: string; const ABrush: ID2D1Brush; AWidth: Single;
  const AStyle: ID2D1StrokeStyle; const AWorld: D2D_MATRIX_3X2_F): Boolean;
begin
  var Paint := FBook.PaintOf(ABrush, nil);
  var Exact: Boolean;
  var Style := StyleText(AStyle, AWidth, Exact);
  Result := (Paint.Kind = pkSolid) and Exact;
  if not Result or (APath = '') or (ByteOf(Paint.Alpha) = 0) or (AWidth <= 0) then
    Exit;

  FText.Append('q ').Append(MatrixText(AWorld));
  if ByteOf(Paint.Alpha) < 255 then
    FText.Append('/').Append(FFile.Alpha(ByteOf(Paint.Alpha))).Append(' gs ');
  FText.Append(Format('%s %s %s RG ', [Num(Paint.Red), Num(Paint.Green), Num(Paint.Blue)])).Append(Style).Append(APath)
    .Append('S Q'#10);
end;

{ a line a PDF cannot draw as a line (a shaded one, pointed ends): its outline, filled }
procedure TPageSink.StrokeGeometry(const AGeometry: ID2D1Geometry; const ABrush: ID2D1Brush; AWidth: Single;
  const AStyle: ID2D1StrokeStyle);
begin
  var Path := TPathText.Create(True);
  var Sink: ID2D1SimplifiedGeometrySink := Path;
  var Filled := Succeeded(AGeometry.Widen(AWidth, AStyle, nil, 0.05, Sink)) and
    Fill(Path.Text, True, ABrush, nil, FWorld);
  if Filled then
    Exit;

  var Bounds: D2D_RECT_F;
  if not Succeeded(AGeometry.GetWidenedBounds(AWidth, AStyle, nil, 0.25, Bounds)) then
    Exit;
  var Geometry := AGeometry;
  var Brush := ABrush;
  var Style := AStyle;
  Picture(Bounds, FWorld, SRes(@SPrintPdfBrushShape),
    procedure(const ATarget: ID2D1DeviceContext)
    begin
      ATarget.DrawGeometry(Geometry, Brush, AWidth, Style);
    end);
end;

function TPageSink.DrawLine(point0: D2D_POINT_2F; point1: D2D_POINT_2F; brush: ID2D1Brush; strokeWidth: Single;
  strokeStyle: ID2D1StrokeStyle): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    var Path := Format('%s %s m %s %s l ', [Num(point0.x), Num(point0.y), Num(point1.x), Num(point1.y)]);
    if Stroke(Path, brush, strokeWidth, strokeStyle, FWorld) then
      Exit;

    var Line: ID2D1PathGeometry;
    var Sink: ID2D1GeometrySink;
    if not Succeeded(TD2DCanvas.D2DFactory.CreatePathGeometry(Line)) or not Succeeded(Line.Open(Sink)) then
      Exit;
    Sink.BeginFigure(point0, D2D1_FIGURE_BEGIN_HOLLOW);
    Sink.AddLines(@point1, 1);
    Sink.EndFigure(D2D1_FIGURE_END_OPEN);
    Sink.Close;
    StrokeGeometry(Line, brush, strokeWidth, strokeStyle);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.DrawGeometry(geometry: ID2D1Geometry; brush: ID2D1Brush; strokeWidth: Single;
  strokeStyle: ID2D1StrokeStyle): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if geometry = nil then
      Exit;
    var Winding: Boolean;
    if not Stroke(PathOf(geometry, False, nil, Winding), brush, strokeWidth, strokeStyle, FWorld) then
      StrokeGeometry(geometry, brush, strokeWidth, strokeStyle);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.DrawRectangle(constref aRect: D2D_RECT_F; brush: ID2D1Brush; strokeWidth: Single;
  strokeStyle: ID2D1StrokeStyle): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if Stroke(RectPath(aRect), brush, strokeWidth, strokeStyle, FWorld) then
      Exit;

    var Shape: ID2D1RectangleGeometry;
    if Succeeded(TD2DCanvas.D2DFactory.CreateRectangleGeometry(aRect, Shape)) then
      StrokeGeometry(Shape, brush, strokeWidth, strokeStyle);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.FillGeometry(geometry: ID2D1Geometry; brush: ID2D1Brush; opacityBrush: ID2D1Brush): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if geometry = nil then
      Exit;
    var Winding := False;
    if (opacityBrush = nil) and Fill(PathOf(geometry, True, nil, Winding), Winding, brush, nil, FWorld) then
      Exit;

    var Bounds: D2D_RECT_F;
    if not Succeeded(geometry.GetBounds(nil, Bounds)) then
      Exit;
    Picture(Bounds, FWorld, SRes(if opacityBrush = nil then @SPrintPdfBrushShape else @SPrintPdfMaskShape),
      procedure(const ATarget: ID2D1DeviceContext)
      begin
        ATarget.FillGeometry(geometry, brush, opacityBrush);
      end);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.FillRectangle(constref aRect: D2D_RECT_F; brush: ID2D1Brush): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if Fill(RectPath(aRect), True, brush, nil, FWorld) then
      Exit;

    var Bounds := aRect;
    Picture(Bounds, FWorld, SRes(@SPrintPdfBrushShape),
      procedure(const ATarget: ID2D1DeviceContext)
      begin
        ATarget.FillRectangle(Bounds, brush);
      end);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.FillMesh(mesh: ID2D1Mesh; brush: ID2D1Brush): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    { a mesh does not say where it lies: the page }
    Picture(RectOf(0, 0, FWidth, FHeight), MatrixOf(1, 0, 0, 1, 0, 0), SRes(@SPrintPdfMesh),
      procedure(const ATarget: ID2D1DeviceContext)
      begin
        ATarget.SetTransform(FWorld);
        ATarget.FillMesh(mesh, brush);
      end);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.DrawGdiMetafile(gdiMetafile: ID2D1GdiMetafile; targetOffset: PD2D_POINT_2F): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    var Offset := PointOf(0, 0);
    if targetOffset <> nil then
      Offset := targetOffset^;
    Picture(RectOf(0, 0, FWidth, FHeight), MatrixOf(1, 0, 0, 1, 0, 0), SRes(@SPrintPdfMesh),
      procedure(const ATarget: ID2D1DeviceContext)
      begin
        ATarget.SetTransform(FWorld);
        ATarget.DrawGdiMetafile(gdiMetafile, @Offset);
      end);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.FillOpacityMask(opacityMask: ID2D1Bitmap; brush: ID2D1Brush; destinationRectangle: PD2D_RECT_F;
  sourceRectangle: PD2D_RECT_F): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if opacityMask = nil then
      Exit;
    var Size: D2D_SIZE_F;
    opacityMask.GetSize(Size);
    var Target := RectOf(0, 0, Size.width, Size.height);
    if destinationRectangle <> nil then
      Target := destinationRectangle^;
    var Source := Target;
    var HasSource := sourceRectangle <> nil;
    if HasSource then
      Source := sourceRectangle^;
    Picture(Target, FWorld, SRes(@SPrintPdfMaskShape),
      procedure(const ATarget: ID2D1DeviceContext)
      begin
        { a mask is drawn without smoothing: Direct2D asks for it }
        ATarget.SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
        ATarget.FillOpacityMask(opacityMask, brush, @Target, if HasSource then @Source else nil);
        ATarget.SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
      end);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;
{$ENDREGION}

{$REGION 'TPageSink: clips and layers'}
function TPageSink.PushAxisAlignedClip(constref clipRect: D2D_RECT_F; antialiasMode: D2D1_ANTIALIAS_MODE): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    FText.Append('q ').Append(CornersPath(clipRect, FWorld)).Append('W n'#10);
    Inc(FClips);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.PopAxisAlignedClip: HRESULT; stdcall;
begin
  Result := S_OK;
  if FClips > 0 then
  begin
    FText.Append('Q'#10);
    Dec(FClips);
  end;
end;

function TPageSink.PushLayer(constref layerParameters1: D2D1_LAYER_PARAMETERS1; layer: ID2D1Layer): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    FText.Append('q ');
    var Bounds := layerParameters1.contentBounds;
    if (Abs(Bounds.left) < Boundless) and (Abs(Bounds.top) < Boundless) and (Abs(Bounds.right) < Boundless) and
      (Abs(Bounds.bottom) < Boundless) then
      FText.Append(CornersPath(Bounds, FWorld)).Append('W n ');

    if layerParameters1.geometricMask <> nil then
    begin
      { on the page: the mask's own placing, then the drawing's }
      var Placed := layerParameters1.maskTransform * FWorld;
      var Winding := False;
      var Path := PathOf(layerParameters1.geometricMask, True, @Placed, Winding);
      if Path = '' then
        { nothing is inside nothing }
        Path := '0 0 0 0 re ';
      FText.Append(Path).Append(if Winding then 'W n ' else 'W* n ');
    end;
    FText.Append(#10);

    if layerParameters1.opacityBrush <> nil then
      FBook.Note(SRes(@SPrintPdfLayerBrush));

    var Entry := Default(TLayer);
    Entry.Opacity := EnsureRange(layerParameters1.opacity, 0, 1);
    Entry.Grouped := ByteOf(Entry.Opacity) < 255;
    if Entry.Grouped then
    begin
      Entry.Outer := FText;
      FText := TStringBuilder.Create;
    end;
    FLayers.Add(Entry);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.PopLayer: HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if FLayers.Count = 0 then
      Exit;
    var Entry := FLayers[FLayers.Count - 1];
    FLayers.Delete(FLayers.Count - 1);
    if Entry.Grouped then
    begin
      { what the layer holds, drawn apart: its opacity is then one for the whole, not each shape's over the other }
      var Inner := FText.ToString;
      FText.Free;
      FText := Entry.Outer;
      var Number := FFile.Reserve;
      FFile.PutStream(Number, Format('/Type/XObject/Subtype/Form/BBox[%s %s %s %s]/Group<</S/Transparency>>' +
        '/Resources %d 0 R', [Num(-FWidth), Num(-FHeight), Num(FWidth * 2), Num(FHeight * 2), FFile.ResourcesNumber]),
        TEncoding.ASCII.GetBytes(Inner));
      var Name := FBook.NextName('G');
      FFile.AddResource('XObject', Name, Number);
      FText.Append('/').Append(FFile.Alpha(ByteOf(Entry.Opacity))).Append(' gs /').Append(Name).Append(' Do ');
    end;
    FText.Append('Q'#10);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;
{$ENDREGION}

{$REGION 'TPageSink: pictures'}
procedure TPageSink.Picture(const ABounds: D2D_RECT_F; const AWorld: D2D_MATRIX_3X2_F; const ANote: string;
  const ADraw: TDrawProc);
begin
  var Target := FBook.Raster;
  if Target = nil then
    Exit;

  { on the page, a dot more each way for what smoothing spreads, and no more than the page }
  var Place := DeviceBounds(ABounds, AWorld);
  Place.left := Max(0, Floor(Place.left) - 1);
  Place.top := Max(0, Floor(Place.top) - 1);
  Place.right := Min(Ceil(FWidth), Ceil(Place.right) + 1);
  Place.bottom := Min(Ceil(FHeight), Ceil(Place.bottom) + 1);
  if (Place.right <= Place.left) or (Place.bottom <= Place.top) then
    Exit;

  var Scale: Double := FBook.Dpi / 96;
  var Longest: Double := Max(Place.right - Place.left, Place.bottom - Place.top);
  if Longest * Scale > MostPixels then
    Scale := MostPixels / Longest;
  var Width := Max(1, Ceil((Place.right - Place.left) * Scale));
  var Height := Max(1, Ceil((Place.bottom - Place.top) * Scale));

  var Properties := Default(D2D1_BITMAP_PROPERTIES1);
  Properties.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  Properties.pixelFormat.alphaMode := D2D1_ALPHA_MODE_PREMULTIPLIED;
  Properties.dpiX := 96 * Scale;
  Properties.dpiY := 96 * Scale;
  Properties.bitmapOptions := D2D1_BITMAP_OPTIONS_TARGET;
  var Surface: ID2D1Bitmap1;
  if not Succeeded(Target.CreateBitmap(D2D1SizeU(Width, Height), nil, 0, Properties, Surface)) then
    Exit;

  Target.SetTarget(Surface);
  Target.SetDpi(96 * Scale, 96 * Scale);
  Target.BeginDraw;
  try
    Target.Clear(nil);
    Target.SetTransform(AWorld * MatrixOf(1, 0, 0, 1, -Place.left, -Place.top));
    ADraw(Target);
  finally
    var Drawn := Succeeded(Target.EndDraw);
    Target.SetTarget(nil);
    if not Drawn then
      Surface := nil;
  end;
  if Surface = nil then
    Exit;

  var Part: D2D_RECT_U;
  Part.left := 0;
  Part.top := 0;
  Part.right := Width;
  Part.bottom := Height;
  var Colors, Alphas: TBytes;
  if not FBook.Pixels(Surface, Part, Colors, Alphas) then
    Exit;
  var Index := FBook.AddPixels(Width, Height, Colors, Alphas);

  { a picture is a square of one, its bottom at 0: turned over, as the page is }
  FText.Append(Format('q %s 0 0 %s %s %s cm /I%d Do Q'#10, [Num(Width / Scale), Num(-Height / Scale), Num(Place.left),
    Num(Place.top + Height / Scale), Index]));
  FBook.Note(ANote);
end;

procedure TPageSink.PlaceBitmap(const ABitmap: ID2D1Bitmap; const ATarget: D2D_RECT_F; ASource: PD2D_RECT_F;
  AOpacity: Single; AKept: Boolean);
begin
  var Whole: D2D_SIZE_U;
  ABitmap.GetPixelSize(Whole);
  var Part: D2D_RECT_U;
  Part.left := 0;
  Part.top := 0;
  Part.right := Whole.width;
  Part.bottom := Whole.height;
  if ASource <> nil then
  begin
    { a part of it, said in the bitmap's own units }
    var DotsX, DotsY: Single;
    ABitmap.GetDpi(DotsX, DotsY);
    Part.left := EnsureRange(Floor(ASource^.left * DotsX / 96), 0, Integer(Whole.width));
    Part.top := EnsureRange(Floor(ASource^.top * DotsY / 96), 0, Integer(Whole.height));
    Part.right := EnsureRange(Ceil(ASource^.right * DotsX / 96), 0, Integer(Whole.width));
    Part.bottom := EnsureRange(Ceil(ASource^.bottom * DotsY / 96), 0, Integer(Whole.height));
  end;
  if (Part.right <= Part.left) or (Part.bottom <= Part.top) or (ByteOf(AOpacity) = 0) then
    Exit;

  var Index := FBook.PictureOf(ABitmap, Part, AKept);
  if Index < 0 then
  begin
    var Bitmap := ABitmap;
    var Target := ATarget;
    var Source := Target;
    var HasSource := ASource <> nil;
    if HasSource then
      Source := ASource^;
    Picture(ATarget, FWorld, SRes(@SPrintPdfOddBitmap),
      procedure(const AContext: ID2D1DeviceContext)
      begin
        AContext.DrawBitmap(Bitmap, Target, AOpacity, D2D1_INTERPOLATION_MODE_LINEAR,
          if HasSource then @Source else nil, nil);
      end);
    Exit;
  end;

  FText.Append('q ').Append(MatrixText(FWorld));
  if ByteOf(AOpacity) < 255 then
    FText.Append('/').Append(FFile.Alpha(ByteOf(AOpacity))).Append(' gs ');
  FText.Append(Format('%s 0 0 %s %s %s cm /I%d Do Q'#10, [Num(ATarget.right - ATarget.left),
    Num(ATarget.top - ATarget.bottom), Num(ATarget.left), Num(ATarget.bottom), Index]));
end;

function TPageSink.DrawBitmap(aBitmap: ID2D1Bitmap; destinationRectangle: PD2D_RECT_F; opacity: Single;
  aInterpolationMode: D2D1_INTERPOLATION_MODE; sourceRectangle: PD2D_RECT_F;
  perspectiveTransform: PD2D_MATRIX_4X4_F): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if aBitmap = nil then
      Exit;
    var Size: D2D_SIZE_F;
    aBitmap.GetSize(Size);
    var Target := RectOf(0, 0, Size.width, Size.height);
    if destinationRectangle <> nil then
      Target := destinationRectangle^;

    if perspectiveTransform = nil then
    begin
      PlaceBitmap(aBitmap, Target, sourceRectangle, opacity, True);
      Exit;
    end;

    { leaned back into the page: no PDF picture is. The page, then: where it ends up is not the rectangle }
    var Source := Target;
    var HasSource := sourceRectangle <> nil;
    if HasSource then
      Source := sourceRectangle^;
    var Leaned := perspectiveTransform^;
    Picture(RectOf(0, 0, FWidth, FHeight), MatrixOf(1, 0, 0, 1, 0, 0), SRes(@SPrintPdfOddBitmap),
      procedure(const AContext: ID2D1DeviceContext)
      begin
        AContext.SetTransform(FWorld);
        AContext.DrawBitmap(aBitmap, Target, opacity, aInterpolationMode, if HasSource then @Source else nil, @Leaned);
      end);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;

function TPageSink.DrawImage(aImage: ID2D1Image; targetOffset: PD2D_POINT_2F; imageRectangle: PD2D_RECT_F;
  aInterpolationMode: D2D1_INTERPOLATION_MODE; compositeMode: D2D1_COMPOSITE_MODE): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if aImage = nil then
      Exit;
    var Offset := PointOf(0, 0);
    if targetOffset <> nil then
      Offset := targetOffset^;

    var Bitmap: ID2D1Bitmap;
    if Supports(aImage, ID2D1Bitmap, Bitmap) then
    begin
      var Size: D2D_SIZE_F;
      Bitmap.GetSize(Size);
      var Shown := RectOf(0, 0, Size.width, Size.height);
      if imageRectangle <> nil then
        Shown := imageRectangle^;
      { what Direct2D itself turned into dots before handing it over: a coloured glyph (an emoji) comes this way }
      PlaceBitmap(Bitmap, RectOf(Offset.x, Offset.y, Offset.x + Shown.right - Shown.left,
        Offset.y + Shown.bottom - Shown.top), imageRectangle, 1, False);
      FBook.Note(SRes(@SPrintPdfEffectImage));
      Exit;
    end;

    { an effect's output, another list of commands: drawn, and what is drawn goes in }
    var Bounds: D2D_RECT_F;
    if not Succeeded(FBook.Context.GetImageLocalBounds(aImage, Bounds)) then
      Bounds := RectOf(-Boundless, -Boundless, Boundless, Boundless);
    if imageRectangle <> nil then
      Bounds := RectOf(0, 0, imageRectangle^.right - imageRectangle^.left, imageRectangle^.bottom - imageRectangle^.top);
    Bounds := RectOf(Bounds.left + Offset.x, Bounds.top + Offset.y, Bounds.right + Offset.x, Bounds.bottom + Offset.y);
    var HasPart := imageRectangle <> nil;
    var Part := Bounds;
    if HasPart then
      Part := imageRectangle^;
    Picture(Bounds, FWorld, SRes(@SPrintPdfEffectImage),
      procedure(const AContext: ID2D1DeviceContext)
      begin
        AContext.DrawImage(aImage, @Offset, if HasPart then @Part else nil, aInterpolationMode, compositeMode);
      end);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;
{$ENDREGION}

{$REGION 'TPageSink: text'}
function TPageSink.RunGeometry(constref ARun: DWRITE_GLYPH_RUN): ID2D1Geometry;
begin
  Result := nil;
  var Path: ID2D1PathGeometry;
  var Sink: ID2D1GeometrySink;
  if not Succeeded(TD2DCanvas.D2DFactory.CreatePathGeometry(Path)) or not Succeeded(Path.Open(Sink)) then
    Exit;
  { a glyph's inside is what its outline winds around }
  Sink.SetFillMode(D2D1_FILL_MODE_WINDING);
  var Outlined := Succeeded(ARun.fontFace.GetGlyphRunOutline(ARun.fontEmSize, ARun.glyphIndices, ARun.glyphAdvances,
    ARun.glyphOffsets, ARun.glyphCount, ARun.isSideways, Odd(ARun.bidiLevel), Sink));
  if Succeeded(Sink.Close) and Outlined then
    Result := Path;
end;

procedure TPageSink.RunAsShapes(AX, AY: Single; constref ARun: DWRITE_GLYPH_RUN; const ABrush: ID2D1Brush;
  const ANote: string);
begin
  var Shapes := RunGeometry(ARun);
  if Shapes = nil then
    Exit;
  var Winding := True;
  var Path := PathOf(Shapes, True, nil, Winding);
  var Placed := MatrixOf(1, 0, 0, 1, AX, AY) * FWorld;
  if Fill(Path, Winding, ABrush, nil, Placed) then
  begin
    if (ANote <> '') and (Path <> '') then
      FBook.Note(ANote);
    Exit;
  end;

  var Bounds: D2D_RECT_F;
  if not Succeeded(Shapes.GetBounds(nil, Bounds)) then
    Exit;
  var Brush := ABrush;
  Picture(Bounds, Placed, SRes(@SPrintPdfBrushShape),
    procedure(const ATarget: ID2D1DeviceContext)
    begin
      ATarget.FillGeometry(Shapes, Brush, nil);
    end);
end;

procedure TPageSink.RunAsText(AX, AY: Single; constref ARun: DWRITE_GLYPH_RUN;
  ADescription: PDWRITE_GLYPH_RUN_DESCRIPTION; const AEntry: TFaceEntry; const APaint: TPaint);
begin
  var Count := Integer(ARun.glyphCount);
  var Glyphs := PGlyphArray(ARun.glyphIndices);
  var Advances := PAdvanceArray(ARun.glyphAdvances);
  var Offsets := POffsetArray(ARun.glyphOffsets);
  var Face := AEntry.Face;
  var Used := FFile.FontOf(Face);
  var Size: Double := ARun.fontEmSize;
  if (Count = 0) or (Glyphs = nil) or (Size <= 0) or (ByteOf(APaint.Alpha) = 0) then
    Exit;

  { what each glyph is drawn for: the letters of its cluster to the cluster's first glyph }
  var Texts: TArray<string>;
  var Skipped: TArray<Boolean>;
  SetLength(Texts, Count);
  SetLength(Skipped, Count);
  var Known := (ADescription <> nil) and (ADescription^.&string <> nil) and
    (ADescription^.clusterMap <> nil) and (ADescription^.stringLength > 0);
  { one glyph a cluster and a glyph one text all through the file: a reader then needs nothing but the font's map }
  var Plain := True;
  var Whole := '';
  if Known then
  begin
    var Letters := ADescription^.&string;
    var Length16 := Integer(ADescription^.stringLength);
    var Clusters := PGlyphArray(ADescription^.clusterMap);
    var Position := 0;
    while Position < Length16 do
    begin
      var First := Integer(Clusters^[Position]);
      var After := Position + 1;
      while (After < Length16) and (Clusters^[After] = Clusters^[Position]) do
        Inc(After);
      var Last := if After < Length16 then Integer(Clusters^[After]) else Count;
      { a run that reads from the right counts its glyphs the same way: the next cluster's first is still after }
      if Last <= First then
        Last := First + 1;
      if (First < 0) or (First >= Count) then
        Break;
      Last := Min(Last, Count);

      var Cluster: string;
      SetString(Cluster, Letters + Position, After - Position);
      var Unseen := True;
      for var Letter in Cluster do
        Unseen := Unseen and IsNoLetter(Letter);
      if Unseen then
        for var I := First to Last - 1 do
          Skipped[I] := True
      else
      begin
        Texts[First] := Cluster;
        Whole := Whole + Cluster;
        if Last - First > 1 then
          Plain := False;
      end;
      Position := After;
    end;
  end
  else
    for var I := 0 to Count - 1 do
    begin
      var Code := Face.CharacterOf(Glyphs^[I]);
      if Code = 0 then
        Continue;
      Texts[I] := if Code < $10000 then string(Char(Code)) else
        string(Char($D800 + ((Code - $10000) shr 10))) + Char($DC00 + ((Code - $10000) and $3FF));
      if IsNoLetter(Texts[I][1]) then
        Skipped[I] := True;
    end;

  var Shown := 0;
  for var I := 0 to Count - 1 do
  begin
    if Skipped[I] then
      Continue;
    Inc(Shown);
    { not plain: the font's map already reads this glyph as something else, or the glyph is a letter's second }
    var Fits := Used.Use(Glyphs^[I], Texts[I]);
    if Known and (not Fits or (Texts[I] = '')) then
      Plain := False;
  end;
  if Shown = 0 then
    Exit;
  var Backwards := Odd(ARun.bidiLevel);
  { the text itself beside the glyphs, where the glyphs alone would not give it back }
  var Spoken := Known and (not Plain or Backwards) and (Whole <> '');

  FText.Append('q ').Append(MatrixText(FWorld));
  if ByteOf(APaint.Alpha) < 255 then
    FText.Append('/').Append(FFile.Alpha(ByteOf(APaint.Alpha))).Append(' gs ');
  FText.Append(Format('%s %s %s rg ', [Num(APaint.Red), Num(APaint.Green), Num(APaint.Blue)]));
  if Spoken then
    FText.Append('/Span<</ActualText<FEFF').Append(HexText(Whole)).Append('>>>BDC ');
  FText.Append('BT /').Append(Used.Resource).Append(' ').Append(Num(Size)).Append(' Tf ');
  if AEntry.Bolder then
    { filled and outlined, as the report's own bold that is made }
    FText.Append(Format('%s %s %s RG 2 Tr %s w ', [Num(APaint.Red), Num(APaint.Green), Num(APaint.Blue),
      Num(Size * 0.03)]));

  var Lean := if AEntry.Leaning then Fine(ObliqueLean) else '0';
  var Pen: Double := AX;
  { where the text's own pen is after what was written, and the line it is on }
  var Written: Double := 0;
  var Line: Double := 0;
  var Open := False;
  var Writing := False;
  for var I := 0 to Count - 1 do
  begin
    var Glyph := Glyphs^[I];
    var Width: Double := RoundTo(Face.GlyphWidth(Glyph), -3) * Size / 1000;
    var Advance: Double := if Advances <> nil then Advances^[I] else Width;
    var Across: Double := if Offsets <> nil then Offsets^[I].advanceOffset else 0;
    var Up: Double := if Offsets <> nil then Offsets^[I].ascenderOffset else 0;
    var Left: Double;
    if Backwards then
    begin
      Pen := Pen - Advance;
      Left := Pen - Across;
    end
    else
    begin
      Left := Pen + Across;
      Pen := Pen + Advance;
    end;
    if Skipped[I] then
      Continue;

    var Top: Double := AY - Up;
    if not Writing or (Abs(Top - Line) > 0.0005) then
    begin
      if Open then
        FText.Append('>] TJ ');
      { a glyph's up is the page's up: the page's unit counts down }
      FText.Append(Format('1 0 %s -1 %s %s Tm [<', [Lean, Num(Left), Num(Top)]));
      { the page is told the place rounded: the pen is there, not where it was asked }
      Written := StrToFloat(Num(Left), TFormatSettings.Invariant);
      Line := Top;
      Writing := True;
      Open := True;
    end
    else
    begin
      { thousandths of the size, taken from the pen }
      var Shift := RoundTo((Written - Left) * 1000 / Size, -2);
      if Shift <> 0 then
      begin
        FText.Append('> ').Append(Places(Shift, 2)).Append(' <');
        Written := Written - Shift * Size / 1000;
      end;
    end;
    FText.Append(IntToHex(Glyph, 4));
    Written := Written + Width;
  end;
  if Open then
    FText.Append('>] TJ ');
  FText.Append('ET ');
  if Spoken then
    FText.Append('EMC ');
  FText.Append('Q'#10);
end;

procedure TPageSink.Run(AX, AY: Single; constref ARun: DWRITE_GLYPH_RUN; ADescription: PDWRITE_GLYPH_RUN_DESCRIPTION;
  const ABrush: ID2D1Brush);
begin
  var Entry := FBook.FaceOf(ARun.fontFace);
  var Paint := FBook.PaintOf(ABrush, nil);

  if Entry.Kind = fkPicture then
  begin
    var Shapes := RunGeometry(ARun);
    var Bounds: D2D_RECT_F;
    if (Shapes = nil) or not Succeeded(Shapes.GetBounds(nil, Bounds)) then
      Exit;
    var Brush := ABrush;
    Picture(Bounds, MatrixOf(1, 0, 0, 1, AX, AY) * FWorld, SRes(@SPrintPdfPictureFont, [Entry.Caption]),
      procedure(const ATarget: ID2D1DeviceContext)
      begin
        if Brush <> nil then
          ATarget.FillGeometry(Shapes, Brush, nil);
      end);
    Exit;
  end;

  if Entry.Kind = fkShapes then
    RunAsShapes(AX, AY, ARun, ABrush, SRes(@SPrintPdfShapeFont, [Entry.Caption]))
  else if ARun.isSideways then
    RunAsShapes(AX, AY, ARun, ABrush, SRes(@SPrintPdfSidewaysText))
  else if Paint.Kind <> pkSolid then
    RunAsShapes(AX, AY, ARun, ABrush, SRes(@SPrintPdfBrushText))
  else
    RunAsText(AX, AY, ARun, ADescription, Entry, Paint);
end;

function TPageSink.DrawGlyphRun(baselineOrigin: D2D_POINT_2F; constref aGlyphRun: DWRITE_GLYPH_RUN;
  glyphRunDescription: PDWRITE_GLYPH_RUN_DESCRIPTION; foregroundBrush: ID2D1Brush;
  measuringMode: DWRITE_MEASURING_MODE): HRESULT; stdcall;
begin
  Result := S_OK;
  try
    if (aGlyphRun.fontFace = nil) or (aGlyphRun.glyphCount = 0) or (aGlyphRun.glyphIndices = nil) then
      Exit;
    Run(baselineOrigin.x, baselineOrigin.y, aGlyphRun, glyphRunDescription, foregroundBrush);
  except
    on Error: Exception do
      Failed(Error);
  end;
end;
{$ENDREGION}

{$REGION 'TPrintPdf'}
class function TPrintPdf.IsAvailable: Boolean;
begin
  var Recorder := TD2DPageRecorder.Create;
  try
    Result := Recorder.IsReady;
  finally
    Recorder.Free;
  end;
end;

{ the page as it prints, a picture: what the PDF was before it had text, and what it still is where a page cannot
  be read back }
function PageAsPicture(const AContext: TPrintExportContext; APageNo: Integer; AFile: TPdfFile): string;
begin
  Result := '';
  var Bitmap := TPrintExport.RenderPage(AContext, APageNo);
  if Bitmap = nil then
    Exit;
  var Stream := TBytesStream.Create;
  try
    if not TWic.SaveToStream(Bitmap, Stream, wfPng) then
      Exit;
    var Index := AFile.AddPicture(Copy(Stream.Bytes, 0, Stream.Size));
    Result := Format('q %s 0 0 %s 0 0 cm /I%d Do Q'#10, [Num(AContext.PageInfo.PageRect.Width * PointsPerUnit),
      Num(AContext.PageInfo.PageRect.Height * PointsPerUnit), Index]);
  finally
    Stream.Free;
    Bitmap.Free;
  end;
end;

class function TPrintPdf.Write(const AContext: TPrintExportContext; AStream: TStream;
  const ASettings: TPrintPdfSettings): TPrintPdfResult;
begin
  Result := Default(TPrintPdfResult);
  FLastResult := Result;
  if (AContext.Doc = nil) or (AStream = nil) or AContext.PageInfo.PageRect.IsEmpty then
    Exit;

  var Context := AContext;
  if ASettings.Dpi > 0 then
    Context.Dpi := ASettings.Dpi;
  Context.Dpi := Max(1, Context.Dpi);

  var Width: Single := Context.PageInfo.PageRect.Width;
  var Height: Single := Context.PageInfo.PageRect.Height;
  var Recorder: TD2DPageRecorder := nil;
  var Book: TPdfBook := nil;
  var Unready := False;
  { written apart: nothing reaches the caller's stream where no page does }
  var Buffer := TMemoryStream.Create;
  var PdfFile := TPdfFile.Create(Buffer, ASettings.Protection);
  try
    if not (peoRasterPages in Context.Options.ExportOptions) then
    begin
      Recorder := TD2DPageRecorder.Create;
      Unready := not Recorder.IsReady;
      if not Unready then
        Book := TPdfBook.Create(PdfFile, Recorder.Context, Context.Dpi);
    end;

    PdfFile.Title := Context.Options.Title;
    PdfFile.Author := ASettings.Author;
    PdfFile.Subject := ASettings.Subject;
    PdfFile.Keywords := ASettings.Keywords;
    PdfFile.Created := ASettings.Created;
    PdfFile.Archive := ASettings.Archive;
    for var Attachment in ASettings.Attachments do
      PdfFile.Attach(Attachment);
    PdfFile.Start;

    for var I := Context.FromPage to Context.ToPage do
    begin
      var Content := '';
      var Drawn := False;
      if Book <> nil then
      begin
        Book.Page := I;
        var Info := Context.PageInfo;
        Info.PageIndex := I;
        var Commands := Recorder.RecordPage(Context.Doc, Info);
        if Commands <> nil then
        begin
          var Page := TPageSink.Create(Book, Width, Height);
          var Sink: ID2D1CommandSink := Page;
          Drawn := Succeeded(Commands.Stream(Sink)) and not Page.HasFailed;
          if Drawn then
            Content := Page.Content;
          Sink := nil;
          { the list goes before the device it was drawn on does }
          Commands := nil;
        end;
        if not Drawn then
          Book.Note(SRes(@SPrintPdfWholePage));
      end;

      if not Drawn then
      begin
        Content := PageAsPicture(Context, I, PdfFile);
        if Content = '' then
          Continue;
        Inc(Result.PicturePages);
      end;

      var Number := PdfFile.ReservePage;
      PdfFile.WritePage(Number, Width * PointsPerUnit, Height * PointsPerUnit, Content);
      Inc(Result.Pages);
    end;

    if Result.Pages = 0 then
    begin
      Result.PicturePages := 0;
      Exit;
    end;
    PdfFile.Finish;
  
    if Book <> nil then
      Result.Notes := Book.Notes;
    if Unready then
      Result.Notes := [SRes(@SPrintPdfNoDevice)] + Result.Notes;
    Buffer.Position := 0;
    AStream.CopyFrom(Buffer, Buffer.Size);
  finally
    { the faces go after the file that was written from them }
    PdfFile.Free;
    Book.Free;
    Recorder.Free;
    Buffer.Free;
  end;

  FLastResult := Result;
  for var Line in Result.Notes do
    TLog.Instance.Warn('PDF: ' + Line, 'PRINT');
  TLog.Instance.Info(SRes(@SPrintPdfDoneFormat, [Result.Pages, Result.PicturePages, Length(Result.Notes)]), 'PRINT');
end;

class function TPrintPdf.SaveToStream(const ADocument: IPrintable; AStream: TStream; const AOptions: TPrintOptions;
  const ASettings: TPrintPdfSettings; APaperWidthMM, APaperHeightMM: Single): TPrintPdfResult;
begin
  Result := Default(TPrintPdfResult);
  FLastResult := Result;
  if ADocument = nil then
    Exit;

  { the same steps as any export's (TPrintExport.SaveToFile): the paper, the pages, the range }
  var Context := Default(TPrintExportContext);
  Context.Doc := ADocument;
  Context.Options := AOptions;
  Context.PageInfo := if (APaperWidthMM > 0) and (APaperHeightMM > 0) then
    TPrintJob.PageInfoFromPaperMM(APaperWidthMM, APaperHeightMM, AOptions) else
    TPrintJob.PageInfoForDoc(ADocument, AOptions);
  Context.PageInfo.Purpose := ppExport;
  Context.PageCount := ADocument.PreparePrint(Context.PageInfo);
  if Context.PageCount <= 0 then
    Exit;
  Context.PageInfo.PageCount := Context.PageCount;
  Context.FromPage := Max(1, AOptions.FromPage);
  Context.ToPage := Context.PageCount;
  if (AOptions.ToPage > 0) and (AOptions.ToPage < Context.ToPage) then
    Context.ToPage := AOptions.ToPage;
  Context.Dpi := 150;

  Result := Write(Context, AStream, ASettings);
end;

class function TPrintPdf.SaveToFile(const ADocument: IPrintable; const AFileName: string; const AOptions: TPrintOptions;
  const ASettings: TPrintPdfSettings; APaperWidthMM, APaperHeightMM: Single): TPrintPdfResult;
begin
  var Buffer := TMemoryStream.Create;
  try
    Result := SaveToStream(ADocument, Buffer, AOptions, ASettings, APaperWidthMM, APaperHeightMM);
    { a file only where there are pages: an empty one would pass for a document }
    if Result.Pages > 0 then
      Buffer.SaveToFile(AFileName);
  finally
    Buffer.Free;
  end;
end;
{$ENDREGION}

var
  PrintPdfResStrings: array[0..14] of TResStringItem;

initialization
  PrintPdfResStrings[0].Res := @SPrintPdfNoDevice; PrintPdfResStrings[0].Name := 'SPrintPdfNoDevice';
  PrintPdfResStrings[1].Res := @SPrintPdfWholePage; PrintPdfResStrings[1].Name := 'SPrintPdfWholePage';
  PrintPdfResStrings[2].Res := @SPrintPdfShapeFont; PrintPdfResStrings[2].Name := 'SPrintPdfShapeFont';
  PrintPdfResStrings[3].Res := @SPrintPdfPictureFont; PrintPdfResStrings[3].Name := 'SPrintPdfPictureFont';
  PrintPdfResStrings[4].Res := @SPrintPdfSidewaysText; PrintPdfResStrings[4].Name := 'SPrintPdfSidewaysText';
  PrintPdfResStrings[5].Res := @SPrintPdfBrushText; PrintPdfResStrings[5].Name := 'SPrintPdfBrushText';
  PrintPdfResStrings[6].Res := @SPrintPdfBrushShape; PrintPdfResStrings[6].Name := 'SPrintPdfBrushShape';
  PrintPdfResStrings[7].Res := @SPrintPdfMaskShape; PrintPdfResStrings[7].Name := 'SPrintPdfMaskShape';
  PrintPdfResStrings[8].Res := @SPrintPdfEffectImage; PrintPdfResStrings[8].Name := 'SPrintPdfEffectImage';
  PrintPdfResStrings[9].Res := @SPrintPdfOddBitmap; PrintPdfResStrings[9].Name := 'SPrintPdfOddBitmap';
  PrintPdfResStrings[10].Res := @SPrintPdfMesh; PrintPdfResStrings[10].Name := 'SPrintPdfMesh';
  PrintPdfResStrings[11].Res := @SPrintPdfLayerBrush; PrintPdfResStrings[11].Name := 'SPrintPdfLayerBrush';
  PrintPdfResStrings[12].Res := @SPrintPdfBlend; PrintPdfResStrings[12].Name := 'SPrintPdfBlend';
  PrintPdfResStrings[13].Res := @SPrintPdfNoteFormat; PrintPdfResStrings[13].Name := 'SPrintPdfNoteFormat';
  PrintPdfResStrings[14].Res := @SPrintPdfDoneFormat; PrintPdfResStrings[14].Name := 'SPrintPdfDoneFormat';
  RegisterLangStrings('Vcl.PrintPdf', PrintPdfResStrings);

finalization
  UnregisterLangStrings(PrintPdfResStrings);

end.
