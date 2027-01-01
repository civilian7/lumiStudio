unit Vcl.SvgText;

{ The letters of an SVG's <text> as outlines, by DirectWrite: System.Svg writes them as paths, for Direct2D's SVG has no
  text. A letter the font does not have (Hangul in Arial) comes from another one, as on the screen. }

interface

{$REGION 'uses'}
uses
  System.Svg;
{$ENDREGION}

function OutlineSvgText(const AText: string; const AFont: TSvgFont; out AShape: TSvgTextShape): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.Math,
  Winapi.Windows,
  Winapi.D2D1,
  Win32.Graphics.Direct2D.Common,
  Win32.Graphics.DirectWrite,
  Vcl.Direct2D;
{$ENDREGION}

type
  { the data of a path. Format takes longer for the numbers of a word than DirectWrite for its letters }
  TPathData = class
  private
    FText: string;
    FCount: Integer;
    FDecimals: Integer;
    FScale: Double;
    procedure Letter(ALetter: Char);
  public
    { ASize: of the letters; a font of .5 in a drawing of 10 is written as exactly as one of 50 in 1000 }
    constructor Create(ASize: Double);
    function Command(ALetter: Char): TPathData;
    function Number(AValue: Double): TPathData;
    function Text: string;
  end;

  TPointArray = array[0..MaxInt div SizeOf(D2D_POINT_2F) - 1] of D2D_POINT_2F;
  PPointArray = ^TPointArray;
  TBezierArray = array[0..MaxInt div SizeOf(D2D1_BEZIER_SEGMENT) - 1] of D2D1_BEZIER_SEGMENT;
  PBezierArray = ^TBezierArray;

  { what a font face draws, moved, as the data of a path }
  TOutlineText = class(TInterfacedObject, ID2D1SimplifiedGeometrySink)
  private
    FText: TPathData;
    FX, FY: Double;
    procedure Point(const APoint: D2D_POINT_2F);
  public
    constructor Create(AText: TPathData; AX, AY: Double);
    procedure SetFillMode(aFillMode: D2D1_FILL_MODE); stdcall;
    procedure SetSegmentFlags(vertexFlags: D2D1_PATH_SEGMENT); stdcall;
    procedure BeginFigure(startPoint: D2D_POINT_2F; figureBegin: D2D1_FIGURE_BEGIN); stdcall;
    procedure AddLines(aPoints: PD2D_POINT_2F; pointsCount: Cardinal); stdcall;
    procedure AddBeziers(beziers: PD2D1_BEZIER_SEGMENT; beziersCount: Cardinal); stdcall;
    procedure EndFigure(figureEnd: D2D1_FIGURE_END); stdcall;
    function Close: HRESULT; stdcall;
  end;

  { takes the glyphs a text layout has placed }
  TOutlineRenderer = class(TInterfacedObject, IDWritePixelSnapping, IDWriteTextRenderer)
  private
    FText: TPathData;
    FBaseLine: Double;
    procedure Bar(AX, AY, AWidth, AThickness: Double);
  public
    constructor Create(AText: TPathData; ABaseLine: Double);
    function IsPixelSnappingDisabled(clientDrawingContext: Pointer; out isDisabled: BOOL): HRESULT; stdcall;
    function GetCurrentTransform(clientDrawingContext: Pointer; out transform: DWRITE_MATRIX): HRESULT; stdcall;
    function GetPixelsPerDip(clientDrawingContext: Pointer; out pixelsPerDip: Single): HRESULT; stdcall;
    function DrawGlyphRun(clientDrawingContext: Pointer; baselineOriginX: Single; baselineOriginY: Single;
      measuringMode: DWRITE_MEASURING_MODE; constref aGlyphRun: DWRITE_GLYPH_RUN;
      constref glyphRunDescription: DWRITE_GLYPH_RUN_DESCRIPTION; clientDrawingEffect: IUnknown): HRESULT; stdcall;
    function DrawUnderline(clientDrawingContext: Pointer; baselineOriginX: Single; baselineOriginY: Single;
      constref underline: DWRITE_UNDERLINE; clientDrawingEffect: IUnknown): HRESULT; stdcall;
    function DrawStrikethrough(clientDrawingContext: Pointer; baselineOriginX: Single; baselineOriginY: Single;
      constref strikethrough: DWRITE_STRIKETHROUGH; clientDrawingEffect: IUnknown): HRESULT; stdcall;
    function DrawInlineObject(clientDrawingContext: Pointer; originX: Single; originY: Single;
      inlineObject: IDWriteInlineObject; isSideways: BOOL; isRightToLeft: BOOL; clientDrawingEffect: IUnknown): HRESULT; stdcall;
  end;

{$REGION 'TPathData'}
constructor TPathData.Create(ASize: Double);
begin
  inherited Create;
  FScale := 1;
  while (ASize * FScale < 10000) and (FDecimals < 9) do
  begin
    FScale := FScale * 10;
    Inc(FDecimals);
  end;
end;

procedure TPathData.Letter(ALetter: Char);
begin
  if FCount = Length(FText) then
    SetLength(FText, Max(1024, FCount * 2));
  Inc(FCount);
  FText[FCount] := ALetter;
end;

function TPathData.Command(ALetter: Char): TPathData;
begin
  Letter(ALetter);
  Result := Self;
end;

function TPathData.Number(AValue: Double): TPathData;
begin
  Result := Self;
  var Rest: Int64 := Round(AValue * FScale);
  if Rest < 0 then
  begin
    Letter('-');
    Rest := -Rest;
  end;
  var Digits: array[0..31] of Char;
  var Count := 0;
  while (Rest > 0) or (Count <= FDecimals) do
  begin
    Digits[Count] := Char(Ord('0') + Rest mod 10);
    Rest := Rest div 10;
    Inc(Count);
  end;
  { no zeros at the end }
  var Last := 0;
  while (Last < FDecimals) and (Digits[Last] = '0') do
    Inc(Last);
  for var I := Count - 1 downto Last do
  begin
    if I = FDecimals - 1 then
      Letter('.');
    Letter(Digits[I]);
  end;
  Letter(' ');
end;

function TPathData.Text: string;
begin
  Result := Copy(FText, 1, FCount);
end;
{$ENDREGION}

{$REGION 'TOutlineText'}
constructor TOutlineText.Create(AText: TPathData; AX, AY: Double);
begin
  inherited Create;
  FText := AText;
  FX := AX;
  FY := AY;
end;

procedure TOutlineText.Point(const APoint: D2D_POINT_2F);
begin
  FText.Number(APoint.x + FX).Number(APoint.y + FY);
end;

procedure TOutlineText.SetFillMode(aFillMode: D2D1_FILL_MODE); stdcall;
begin
  { a font's figures are always by their winding, as a path's are }
end;

procedure TOutlineText.SetSegmentFlags(vertexFlags: D2D1_PATH_SEGMENT); stdcall;
begin
end;

procedure TOutlineText.BeginFigure(startPoint: D2D_POINT_2F; figureBegin: D2D1_FIGURE_BEGIN); stdcall;
begin
  FText.Command('M');
  Point(startPoint);
end;

procedure TOutlineText.AddLines(aPoints: PD2D_POINT_2F; pointsCount: Cardinal); stdcall;
begin
  if (aPoints = nil) or (pointsCount = 0) then
    Exit;
  FText.Command('L');
  for var I := 0 to Integer(pointsCount) - 1 do
    Point(PPointArray(aPoints)^[I]);
end;

procedure TOutlineText.AddBeziers(beziers: PD2D1_BEZIER_SEGMENT; beziersCount: Cardinal); stdcall;
begin
  if (beziers = nil) or (beziersCount = 0) then
    Exit;
  FText.Command('C');
  for var I := 0 to Integer(beziersCount) - 1 do
  begin
    Point(PBezierArray(beziers)^[I].point1);
    Point(PBezierArray(beziers)^[I].point2);
    Point(PBezierArray(beziers)^[I].point3);
  end;
end;

procedure TOutlineText.EndFigure(figureEnd: D2D1_FIGURE_END); stdcall;
begin
  FText.Command('Z');
end;

function TOutlineText.Close: HRESULT; stdcall;
begin
  Result := S_OK;
end;
{$ENDREGION}

{$REGION 'TOutlineRenderer'}
constructor TOutlineRenderer.Create(AText: TPathData; ABaseLine: Double);
begin
  inherited Create;
  FText := AText;
  FBaseLine := ABaseLine;
end;

procedure TOutlineRenderer.Bar(AX, AY, AWidth, AThickness: Double);
begin
  FText.Command('M').Number(AX).Number(AY).Command('h').Number(AWidth).Command('v').Number(AThickness).Command('h')
    .Number(-AWidth).Command('Z');
end;

function TOutlineRenderer.IsPixelSnappingDisabled(clientDrawingContext: Pointer; out isDisabled: BOOL): HRESULT; stdcall;
begin
  isDisabled := True;
  Result := S_OK;
end;

function TOutlineRenderer.GetCurrentTransform(clientDrawingContext: Pointer; out transform: DWRITE_MATRIX): HRESULT; stdcall;
begin
  transform := Default(DWRITE_MATRIX);
  transform.m11 := 1;
  transform.m22 := 1;
  Result := S_OK;
end;

function TOutlineRenderer.GetPixelsPerDip(clientDrawingContext: Pointer; out pixelsPerDip: Single): HRESULT; stdcall;
begin
  pixelsPerDip := 1;
  Result := S_OK;
end;

function TOutlineRenderer.DrawGlyphRun(clientDrawingContext: Pointer; baselineOriginX: Single; baselineOriginY: Single;
  measuringMode: DWRITE_MEASURING_MODE; constref aGlyphRun: DWRITE_GLYPH_RUN;
  constref glyphRunDescription: DWRITE_GLYPH_RUN_DESCRIPTION; clientDrawingEffect: IUnknown): HRESULT; stdcall;
begin
  var Sink: ID2D1SimplifiedGeometrySink := TOutlineText.Create(FText, baselineOriginX, baselineOriginY - FBaseLine);
  Result := aGlyphRun.fontFace.GetGlyphRunOutline(aGlyphRun.fontEmSize, aGlyphRun.glyphIndices, aGlyphRun.glyphAdvances,
    aGlyphRun.glyphOffsets, aGlyphRun.glyphCount, aGlyphRun.isSideways, Odd(aGlyphRun.bidiLevel), Sink);
end;

function TOutlineRenderer.DrawUnderline(clientDrawingContext: Pointer; baselineOriginX: Single; baselineOriginY: Single;
  constref underline: DWRITE_UNDERLINE; clientDrawingEffect: IUnknown): HRESULT; stdcall;
begin
  Bar(baselineOriginX, baselineOriginY - FBaseLine + underline.offset, underline.width, underline.thickness);
  Result := S_OK;
end;

function TOutlineRenderer.DrawStrikethrough(clientDrawingContext: Pointer; baselineOriginX: Single; baselineOriginY: Single;
  constref strikethrough: DWRITE_STRIKETHROUGH; clientDrawingEffect: IUnknown): HRESULT; stdcall;
begin
  Bar(baselineOriginX, baselineOriginY - FBaseLine + strikethrough.offset, strikethrough.width, strikethrough.thickness);
  Result := S_OK;
end;

function TOutlineRenderer.DrawInlineObject(clientDrawingContext: Pointer; originX: Single; originY: Single;
  inlineObject: IDWriteInlineObject; isSideways: BOOL; isRightToLeft: BOOL; clientDrawingEffect: IUnknown): HRESULT; stdcall;
begin
  Result := S_OK;
end;
{$ENDREGION}

{ the first of a CSS list that is installed }
function FamilyOf(const AFamilies: string; AWeight: Integer; AItalic: Boolean): TFaceChoice;
const
  { without a name, or with none that is here: a font with Hangul and Latin both }
  Usual = 'Malgun Gothic';
begin
  for var Part in AFamilies.Split([',']) do
  begin
    var Name := Trim(Part).DeQuotedString('"').DeQuotedString('''');
    case IndexText(Name, ['', 'sans-serif', 'serif', 'monospace', 'system-ui', 'ui-sans-serif', '-apple-system',
      'BlinkMacSystemFont']) of
      0: Continue;
      1: Name := 'Arial';
      2: Name := 'Times New Roman';
      3: Name := 'Consolas';
      4..7: Name := 'Segoe UI';
    end;
    Result := ChooseFace(Name, AWeight, AItalic);
    if Result.Installed then
      Exit;
  end;
  Result := ChooseFace(Usual, AWeight, AItalic);
end;

function XHeightOf(const AFormat: IDWriteTextFormat; const AFace: TFaceChoice; ASize: Double): Double;
begin
  Result := ASize / 2;
  var Fonts: IDWriteFontCollection;
  var Family: IDWriteFontFamily;
  var Font: IDWriteFont;
  var Place: Cardinal;
  var Exists: BOOL := False;
  if Failed(AFormat.GetFontCollection(Fonts)) or Failed(Fonts.FindFamilyName(PWideChar(AFace.Family), Place, Exists)) or
    not Exists or Failed(Fonts.GetFontFamily(Place, Family)) or
    Failed(Family.GetFirstMatchingFont(AFace.Weight, AFace.Stretch, AFace.Style, Font)) then
    Exit;
  var Metrics: DWRITE_FONT_METRICS;
  Font.GetMetrics(Metrics);
  if (Metrics.designUnitsPerEm > 0) and (Metrics.xHeight > 0) then
    Result := ASize * Metrics.xHeight / Metrics.designUnitsPerEm;
end;

function OutlineSvgText(const AText: string; const AFont: TSvgFont; out AShape: TSvgTextShape): Boolean;
begin
  Result := False;
  AShape := Default(TSvgTextShape);
  var Factory := TD2DCanvas.DWriteFactory;
  if (Factory = nil) or (AText = '') or (AFont.Size <= 0) then
    Exit;

  var Face := FamilyOf(AFont.Family, AFont.Weight, AFont.Italic);
  var TextFormat: IDWriteTextFormat;
  var Layout: IDWriteTextLayout;
  if Failed(Factory.CreateTextFormat(PWideChar(Face.Family), nil, Face.Weight, Face.Style, Face.Stretch, AFont.Size,
    PWideChar(TextLocale), TextFormat)) then
    Exit;
  TextFormat.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
  if Failed(Factory.CreateTextLayout(PWideChar(AText), Length(AText), TextFormat, 0, 0, Layout)) then
    Exit;

  var All: DWRITE_TEXT_RANGE;
  All.startPosition := 0;
  All.length := Length(AText);
  if AFont.Underline then
    Layout.SetUnderline(True, All);
  if AFont.Strikeout then
    Layout.SetStrikethrough(True, All);
  var Spaced: IDWriteTextLayout1;
  if (AFont.LetterSpacing <> 0) and Supports(Layout, IDWriteTextLayout1, Spaced) then
    Spaced.SetCharacterSpacing(0, AFont.LetterSpacing, 0, All);

  var Line: DWRITE_LINE_METRICS;
  var Lines: Cardinal;
  var Metrics: DWRITE_TEXT_METRICS;
  if Failed(Layout.GetLineMetrics(@Line, 1, Lines)) or Failed(Layout.GetMetrics(Metrics)) then
    Exit;
  AShape.Width := Metrics.widthIncludingTrailingWhitespace;
  AShape.Ascent := Line.baseline;
  AShape.Descent := Line.height - Line.baseline;
  AShape.XHeight := XHeightOf(TextFormat, Face, AFont.Size);

  var Path := autofree TPathData.Create(AFont.Size);
  var Renderer: IDWriteTextRenderer := TOutlineRenderer.Create(Path, Line.baseline);
  Result := Succeeded(Layout.Draw(nil, Renderer, 0, 0));
  AShape.Path := Path.Text;
end;

end.
