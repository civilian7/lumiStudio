unit Vcl.TextEditor.PaintHelper;

interface

uses
  Winapi.Windows, System.Classes, System.SysUtils, System.Types, System.UITypes, Vcl.Graphics;

const
  CFontStyleCount = Ord(High(TFontStyle)) + 1;
  CFontStyleCombineCount = 1 shl CFontStyleCount;

type
  TTextEditorStockFontPatterns = 0 .. CFontStyleCombineCount - 1;

  PTextEditorFontData = ^TTextEditorFontData;
  TTextEditorFontData = record
    CharHeight: Integer;
    CharWidth: Integer;
    FixedSize: Boolean;
    Handle: HFont;
    Style: TFontStyles;
  end;

  TTextEditorFontsData = array [TTextEditorStockFontPatterns] of TTextEditorFontData;

  PTextEditorSharedFontsInfo = ^TTextEditorSharedFontsInfo;
  TTextEditorSharedFontsInfo = record
    BaseFont: TFont;
    BaseLogFont: TLogFont;
    FontsData: TTextEditorFontsData;
    LockCount: Integer;
    RefCount: Integer;
  end;

  { TTextEditorFontsInfoManager }

  TTextEditorFontsInfoManager = class(TObject)
  strict private
    FFontsInfo: TList;
    function CreateFontsInfo(const ABaseFont: TFont; const ALogFont: TLogFont): PTextEditorSharedFontsInfo;
    function FindFontsInfo(const ALogFont: TLogFont): PTextEditorSharedFontsInfo;
    procedure DestroyFontHandles(const ASharedFontsInfo: PTextEditorSharedFontsInfo);
    procedure RetrieveLogFontForComparison(const ABaseFont: TFont; var ALogFont: TLogFont);
  public
    constructor Create;
    destructor Destroy; override;
    function GetFontsInfo(const ABaseFont: TFont): PTextEditorSharedFontsInfo;
    procedure LockFontsInfo(const ASharedFontsInfo: PTextEditorSharedFontsInfo);
    procedure ReleaseFontsInfo(const ASharedFontsInfo: PTextEditorSharedFontsInfo);
    procedure UnlockFontsInfo(const ASharedFontsInfo: PTextEditorSharedFontsInfo);
  end;

  TTextEditorFontStock = class(TObject)
  strict private
    FBaseLogFont: TLogFont;
    FCurrentFont: HFont;
    FCurrentStyle: TFontStyles;
    FHandle: HDC;
    FHandleRefCount: Integer;
    FPCurrentFontData: PTextEditorFontData;
    FSharedFontsInfo: PTextEditorSharedFontsInfo;
    FUsingFontHandles: Boolean;
    function GetBaseFont: TFont;
  protected
    function GetCharHeight: Integer;
    function GetCharWidth: Integer;
    function GetFixedSizeFont: Boolean;
    function GetFontData(const AIndex: Integer): PTextEditorFontData;
    function InternalCreateFont(const AStyle: TFontStyles): HFont;
    function InternalGetHandle: HDC;
    procedure CalculateFontMetrics(const AHandle: HDC; const ACharHeight: PInteger; const ACharWidth: PInteger);
    procedure InternalReleaseDC(const AValue: HDC);
    procedure ReleaseFontsInfo;
    procedure SetBaseFont(const AValue: TFont);
    procedure SetStyle(const AValue: TFontStyles);
    procedure UseFontHandles;
    property FontData[const AIndex: Integer]: PTextEditorFontData read GetFontData;
  public
    constructor Create(const AInitialFont: TFont);
    destructor Destroy; override;
    procedure ReleaseFontHandles; virtual;
    property BaseFont: TFont read GetBaseFont;
    property CharWidth: Integer read GetCharWidth;
    property FontHandle: HFont read FCurrentFont;
  end;

  ETextEditorFontStockException = class(Exception);

  /// <summary>Font metrics: defines the editor's cell grid (cell width and line height).</summary>
  /// <remarks>
  ///   Warning: despite the name it draws nothing. All drawing moved to DirectWrite
  ///   (<c>TTextEditorD2DRenderer</c>, <c>TD2DCanvas</c>); what remains here is only measuring.
  ///   The measuring itself is still GDI: <c>CreateFontIndirect</c> → <c>SelectObject</c> →
  ///   <c>GetTextExtentPoint32</c>, <c>GetTextMetrics</c>.
  ///
  ///   Warning: "remove GDI" <u>has already been tried; it cannot be moved</u>.
  ///   Read what follows before thinking the same thought again.
  ///
  ///   <para>■ The current state is not out of step. With a fixed-width font and ligatures off (default),
  ///   <c>GetTokenWidthRaw</c> takes only the <c>FixedCellWidth</c> branch, so where glyphs are placed and where
  ///   the caret stands come from the same value. "Two engines, so it is already out of step" is a wrong
  ///   diagnosis.</para>
  ///
  ///   <para>■ <c>CharWidth</c> and <c>FixedSizeFont</c> can be moved. <c>Round(width of 100 chars ÷
  ///   100)</c> with DirectWrite matches the GDI value (Consolas, Cascadia Mono, Courier New × 9~24pt). Warning:
  ///   do not measure a single character: <c>TextWidth('W')</c> rounds a single character up and is off by
  ///   1px in many cases.</para>
  ///
  ///   <para>■ <c>CharHeight</c> cannot be moved. GDI uses <c>Abs(tmHeight)</c>, and there is no
  ///   formula on the DirectWrite side that reproduces it: <c>usWinAscent+usWinDescent</c> (closest), rounding each,
  ///   <c>hhea</c>, <c>hhea</c>+gap, <c>sTypo…</c> and <c>DWRITE_FONT_METRICS</c> all mismatch. Moving it would
  ///   shift the Y of every line, the caret height and the page size by that much. GDI puts an unpublished
  ///   correction on top.</para>
  ///
  ///   <para>■ RTL cannot be moved in principle. DirectWrite has nothing corresponding to
  ///   <c>DT_RTLREADING</c>, so <c>GetTokenWidthRaw</c> calls <c>DrawText</c> on the DC of
  ///   <see cref="StockBitmap"/>.</para>
  ///
  ///   <para>■ The real cause is not GDI but <c>Integer</c>. The actual advance of Consolas 11pt is
  ///   8.25px, while <c>CharWidth</c> is 8. The moment it is folded into an integer, the question
  ///   "where do we round" appears, and that makes it impossible to match the two engines.
  ///   Warning: WPF does not have this problem: it has one engine (DirectWrite), holds widths and line
  ///   heights all as <c>double</c> DIPs (<c>GlyphTypeface.AdvanceWidths</c>, <c>FontFamily.LineSpacing</c>) and
  ///   does not try to reproduce GDI values (that is why text looks different going from WinForms to WPF).
  ///   AvalonEdit and the Visual Studio editor hold glyph widths as <c>double</c> too.</para>
  ///
  ///   <para>■ So the order for touching it again is: (1) change <c>CharWidth</c>/<c>CharHeight</c> to
  ///   floating point and review all integer arithmetic in the 31 places that use them (finding the column by
  ///   division, tab stops, scroll units) → (2) lay down golden tests for caret, hit test, tabs and scrolling →
  ///   (3) only then unify the engine.
  ///   Skipping (1) and (2) and changing only the engine just shakes the line height and gains nothing.</para>
  /// </remarks>
  TTextEditorPaintHelper = class(TObject)
  strict private
    FBackgroundColor: TColor;
    FCalcExtentBaseStyle: TFontStyles;
    FCharHeight: Integer;
    FCharWidth: Integer;
    FColor: TColor;
    FCurrentFont: HFont;
    FDrawingCount: Integer;
    FFixedSizeFont: Boolean;
    FFontStock: TTextEditorFontStock;
    FHandle: HDC;
    FSaveHandle: Integer;
    FStockBitmap: Vcl.Graphics.TBitmap;
  protected
    property DrawingCount: Integer read FDrawingCount;
  public
    constructor Create(const ACalcExtentBaseStyle: TFontStyles; const ABaseFont: TFont);
    destructor Destroy; override;
    procedure BeginDrawing(const AHandle: HDC);
    procedure EndDrawing;
    procedure SetBackgroundColor(const AValue: TColor);
    procedure SetBaseFont(const AValue: TFont);
    procedure SetBaseStyle(const AValue: TFontStyles);
    procedure SetForegroundColor(const AValue: TColor);
    procedure SetStyle(const AValue: TFontStyles);
    property BackgroundColor: TColor read FBackgroundColor;
    /// <summary>Height of one line (px): <c>Abs(tmHeight)</c> of <c>GetTextMetrics</c>.</summary>
    /// <remarks>Warning: cannot be moved to DirectWrite: no formula reproduces it (see the class
    ///   comment).</remarks>
    property CharHeight: Integer read FCharHeight;
    /// <summary>Width of one cell (px): the ABC width of the space character + <c>tmOverhang</c>.</summary>
    /// <remarks>
    ///   Warning: it is not the <c>'W'</c> width: <c>CalculateFontMetrics</c> uses
    ///   <c>GetCharABCWidths(' ')</c>. It is <see cref="FixedSizeFont"/> that compares <c>'W'</c> with <c>'!'</c>;
    ///   confusing the two means a long search for "why is it so narrow" with a proportional font.
    ///   Warning: it is an integer and differs from the actual advance (Consolas 11pt: actual 8.25, this
    ///   value 8). In exchange, the drawing side uses the same value, so the screen stays consistent (see the
    ///   class comment).
    /// </remarks>
    property CharWidth: Integer read FCharWidth;
    property Color: TColor read FColor;
    property FixedSizeFont: Boolean read FFixedSizeFont;
    property FontStock: TTextEditorFontStock read FFontStock;
    property StockBitmap: Vcl.Graphics.TBitmap read FStockBitmap;
  end;

  ETextEditorPaintHelperException = class(Exception);

implementation

uses
  Vcl.TextEditor.Language;

var
  GFontsInfoManager: TTextEditorFontsInfoManager;

{ TTextEditorFontsInfoManager }

procedure TTextEditorFontsInfoManager.LockFontsInfo(const ASharedFontsInfo: PTextEditorSharedFontsInfo);
begin
  Inc(ASharedFontsInfo^.LockCount);
end;

constructor TTextEditorFontsInfoManager.Create;
begin
  inherited;

  FFontsInfo := TList.Create;
end;

function TTextEditorFontsInfoManager.CreateFontsInfo(const ABaseFont: TFont; const ALogFont: TLogFont): PTextEditorSharedFontsInfo;
begin
  New(Result);
  FillChar(Result^, SizeOf(TTextEditorSharedFontsInfo), 0);

  with Result^ do
  try
    BaseFont := TFont.Create;
    BaseFont.Assign(ABaseFont);
    BaseLogFont := ALogFont;
  except
    Result^.BaseFont.Free;
    Dispose(Result);
    raise;
  end;
end;

procedure TTextEditorFontsInfoManager.UnlockFontsInfo(const ASharedFontsInfo: PTextEditorSharedFontsInfo);
begin
  with ASharedFontsInfo^ do
  begin
    Dec(LockCount);

    if LockCount = 0 then
      DestroyFontHandles(ASharedFontsInfo);
  end;
end;

destructor TTextEditorFontsInfoManager.Destroy;
var
  LSharedFontsInfo: PTextEditorSharedFontsInfo;
begin
  GFontsInfoManager := nil;

  // [SC] 원본 2fb8693 — 이 유닛의 finalization 은 Vcl.WinForms 의 것보다 먼저 돈다. 그래서 폼에 얹힌 편집기가
  // 아직 살아 있어 RefCount 가 1 이 아니고 잠금도 남아 있다. ReleaseFontsInfo(Assert) 를 거치지 않고 직접
  // 풀며, 뒤늦게 풀리는 편집기는 GFontsInfoManager 가 nil 인 것을 보고 아무것도 만지지 않는다(FontStock).
  if Assigned(FFontsInfo) then
  begin
    for var LIndex := FFontsInfo.Count - 1 downto 0 do
    begin
      LSharedFontsInfo := PTextEditorSharedFontsInfo(FFontsInfo[LIndex]);
      DestroyFontHandles(LSharedFontsInfo);
      LSharedFontsInfo^.BaseFont.Free;
      Dispose(LSharedFontsInfo);
    end;

    FFontsInfo.Free;
  end;

  inherited;
end;

procedure TTextEditorFontsInfoManager.DestroyFontHandles(const ASharedFontsInfo: PTextEditorSharedFontsInfo);
var
  LFontData: TTextEditorFontData;
begin
  with ASharedFontsInfo^ do
  for var LIndex := Low(TTextEditorStockFontPatterns) to High(TTextEditorStockFontPatterns) do
  begin
    LFontData := FontsData[LIndex];

    if LFontData.Handle <> 0 then
    begin
      DeleteObject(LFontData.Handle);
      LFontData.Handle := 0;
    end;
  end;
end;

function TTextEditorFontsInfoManager.FindFontsInfo(const ALogFont: TLogFont): PTextEditorSharedFontsInfo;
begin
  for var LIndex := 0 to FFontsInfo.Count - 1 do
  begin
    Result := PTextEditorSharedFontsInfo(FFontsInfo[LIndex]);

    if CompareMem(@(Result^.BaseLogFont), @ALogFont, SizeOf(TLogFont)) then
      Exit;
  end;

  Result := nil;
end;

function TTextEditorFontsInfoManager.GetFontsInfo(const ABaseFont: TFont): PTextEditorSharedFontsInfo;
var
  LLogFont: TLogFont;
begin
  Assert(Assigned(ABaseFont));

  RetrieveLogFontForComparison(ABaseFont, LLogFont);

  Result := FindFontsInfo(LLogFont);

  if not Assigned(Result) then
  begin
    Result := CreateFontsInfo(ABaseFont, LLogFont);
    FFontsInfo.Add(Result);
  end;

  if Assigned(Result) then
    Inc(Result^.RefCount);
end;

procedure TTextEditorFontsInfoManager.ReleaseFontsInfo(const ASharedFontsInfo: PTextEditorSharedFontsInfo);
begin
  Assert(Assigned(ASharedFontsInfo));

  with ASharedFontsInfo^ do
  begin
    Assert(LockCount < RefCount);

    if RefCount > 1 then
      Dec(RefCount)
    else
    begin
      FFontsInfo.Remove(ASharedFontsInfo);
      BaseFont.Free;
      Dispose(ASharedFontsInfo);
    end;
  end;
end;

procedure TTextEditorFontsInfoManager.RetrieveLogFontForComparison(const ABaseFont: TFont; var ALogFont: TLogFont);
var
  LPEnd: PWideChar;
begin
  GetObject(ABaseFont.Handle, SizeOf(TLogFont), @ALogFont);

  with ALogFont do
  begin
    lfItalic := 0;
    lfUnderline := 0;
    lfStrikeOut := 0;

    LPEnd := StrEnd(lfFaceName);

    FillChar(LPEnd[1], @lfFaceName[High(lfFaceName)] - LPEnd, 0);
  end;
end;

{ TTextEditorFontStock }

procedure TTextEditorFontStock.CalculateFontMetrics(const AHandle: HDC; const ACharHeight: PInteger; const ACharWidth: PInteger);
var
  LTextMetric: TTextMetric;
  LCharInfo: TABC;
  LHasABC: LongBool;
begin
  GetTextMetrics(AHandle, LTextMetric);

  LHasABC := GetCharABCWidths(AHandle, Ord(' '), Ord(' '), LCharInfo);

  if not LHasABC then
  begin
    with LCharInfo do
    begin
      abcA := 0;
      abcB := LTextMetric.tmAveCharWidth;
      abcC := 0;
    end;

    LTextMetric.tmOverhang := 0;
  end;

  with LCharInfo do
    ACharWidth^ := abcA + Integer(abcB) + abcC + LTextMetric.tmOverhang;

  ACharHeight^ := Abs(LTextMetric.tmHeight);
end;

constructor TTextEditorFontStock.Create(const AInitialFont: TFont);
begin
  inherited Create;

  SetBaseFont(AInitialFont);
end;

destructor TTextEditorFontStock.Destroy;
begin
  ReleaseFontsInfo;

  Assert(FHandleRefCount = 0);

  inherited;
end;

function TTextEditorFontStock.GetBaseFont: TFont;
begin
  Result := FSharedFontsInfo^.BaseFont;
end;

function TTextEditorFontStock.GetCharWidth: Integer;
begin
  Result := FPCurrentFontData^.CharWidth;
end;

function TTextEditorFontStock.GetCharHeight: Integer;
begin
  Result := FPCurrentFontData^.CharHeight;
end;

function TTextEditorFontStock.GetFixedSizeFont: Boolean;
begin
  Result := FPCurrentFontData^.FixedSize;
end;

function TTextEditorFontStock.GetFontData(const AIndex: Integer): PTextEditorFontData;
begin
  Result := @FSharedFontsInfo^.FontsData[AIndex];
end;

function TTextEditorFontStock.InternalCreateFont(const AStyle: TFontStyles): HFont;
const
  FontWeights: array [Boolean] of Integer = (FW_NORMAL, FW_BOLD);
begin
  with FBaseLogFont do
  begin
    lfWeight := FontWeights[fsBold in AStyle];
    lfItalic := Ord(BOOL(fsItalic in AStyle));
    lfUnderline := Ord(BOOL(fsUnderline in AStyle));
    lfStrikeOut := Ord(BOOL(fsStrikeOut in AStyle));
  end;

  Result := CreateFontIndirect(FBaseLogFont);
end;

function TTextEditorFontStock.InternalGetHandle: HDC;
begin
  if FHandleRefCount = 0 then
  begin
    Assert(FHandle = 0);
    FHandle := GetDC(0);
  end;

  Inc(FHandleRefCount);

  Result := FHandle;
end;

procedure TTextEditorFontStock.InternalReleaseDC(const AValue: HDC);
begin
  Dec(FHandleRefCount);

  if FHandleRefCount <= 0 then
  begin
    Assert((FHandle <> 0) and (FHandle = AValue));

    ReleaseDC(0, FHandle);
    FHandle := 0;

    Assert(FHandleRefCount = 0);
  end;
end;

// [SC] 원본 2fb8693 — 관리자가 먼저 풀렸으면(GFontsInfoManager = nil) 공유 글꼴 정보도 이미 풀린 것이다.
// 그때는 잠금·참조를 되돌리지 않고 가리키던 것만 놓는다. 전에는 nil 관리자와 풀린 정보를 그대로 만졌다.
procedure TTextEditorFontStock.ReleaseFontHandles;
begin
  if FUsingFontHandles and Assigned(GFontsInfoManager) then
    GFontsInfoManager.UnlockFontsInfo(FSharedFontsInfo);

  FUsingFontHandles := False;
end;

procedure TTextEditorFontStock.ReleaseFontsInfo;
begin
  if not Assigned(FSharedFontsInfo) then
    Exit;

  if Assigned(GFontsInfoManager) then
  begin
    if FUsingFontHandles then
      GFontsInfoManager.UnlockFontsInfo(FSharedFontsInfo);

    GFontsInfoManager.ReleaseFontsInfo(FSharedFontsInfo);
  end;

  FUsingFontHandles := False;
  FSharedFontsInfo := nil;
end;

procedure TTextEditorFontStock.SetBaseFont(const AValue: TFont);
var
  LSharedFontsInfo: PTextEditorSharedFontsInfo;
begin
  if Assigned(AValue) then
  begin
    LSharedFontsInfo := GFontsInfoManager.GetFontsInfo(AValue);

    if LSharedFontsInfo = FSharedFontsInfo then
      GFontsInfoManager.ReleaseFontsInfo(LSharedFontsInfo)
    else
    begin
      ReleaseFontsInfo;
      FSharedFontsInfo := LSharedFontsInfo;
      FBaseLogFont := FSharedFontsInfo^.BaseLogFont;
      SetStyle(AValue.Style);
    end;
  end
  else
    raise ETextEditorFontStockException.Create(STextEditorValueMustBeSpecified);
end;

procedure TTextEditorFontStock.SetStyle(const AValue: TFontStyles);
var
  LIndex: Byte;
  LFontDataPointer: PTextEditorFontData;
  LHandle: HDC;
  LOldFont: HFont;
  LSize1, LSize2: TSize;
begin
  Assert(SizeOf(TFontStyles) = 1);

  LIndex := Byte(AValue);

  Assert(LIndex <= High(TTextEditorStockFontPatterns));

  UseFontHandles;

  LFontDataPointer := FontData[LIndex];

  if FPCurrentFontData = LFontDataPointer then
    Exit;

  FPCurrentFontData := LFontDataPointer;

  with LFontDataPointer^ do
  if Handle <> 0 then
  begin
    FCurrentFont := Handle;
    FCurrentStyle := Style;
    Exit;
  end;

  FCurrentFont := InternalCreateFont(AValue);

  LHandle := InternalGetHandle;
  LOldFont := SelectObject(LHandle, FCurrentFont);

  GetTextExtentPoint32(LHandle, 'W', 1, LSize1);
  GetTextExtentPoint32(LHandle, '!', 1, LSize2);

  with FPCurrentFontData^ do
  begin
    Handle := FCurrentFont;
    CalculateFontMetrics(LHandle, @CharHeight, @CharWidth);
    FixedSize := LSize1.cx = LSize2.cx;
  end;

  SelectObject(LHandle, LOldFont);
  InternalReleaseDC(LHandle);
end;

procedure TTextEditorFontStock.UseFontHandles;
begin
  if not FUsingFontHandles and Assigned(GFontsInfoManager) then
  begin
    GFontsInfoManager.LockFontsInfo(FSharedFontsInfo);
    FUsingFontHandles := True;
  end;
end;

{ TTextEditorPaintHelper }

constructor TTextEditorPaintHelper.Create(const ACalcExtentBaseStyle: TFontStyles; const ABaseFont: TFont);
begin
  inherited Create;

  FFontStock := TTextEditorFontStock.Create(ABaseFont);
  FStockBitmap := Vcl.Graphics.TBitmap.Create;
  FStockBitmap.Canvas.Brush.Color := TColors.White;
  FCalcExtentBaseStyle := ACalcExtentBaseStyle;
  FColor := TColors.SysWindowText;
  FBackgroundColor := TColors.SysWindow;

  SetBaseFont(ABaseFont);
end;

destructor TTextEditorPaintHelper.Destroy;
begin
  FStockBitmap.Free;
  FFontStock.Free;

  inherited;
end;

procedure TTextEditorPaintHelper.BeginDrawing(const AHandle: HDC);
begin
  if FHandle = AHandle then
    Assert(FHandle <> 0)
  else
  begin
    Assert((FHandle = 0) and (AHandle <> 0) and (FDrawingCount = 0));

    FHandle := AHandle;
    FSaveHandle := SaveDC(AHandle);
    SelectObject(AHandle, FCurrentFont);

    Winapi.Windows.SetTextColor(AHandle, ColorToRGB(FColor));
    Winapi.Windows.SetBkColor(AHandle, ColorToRGB(FBackgroundColor));
  end;

  Inc(FDrawingCount);
end;

procedure TTextEditorPaintHelper.EndDrawing;
begin
  Assert(FDrawingCount >= 1);

  Dec(FDrawingCount);

  if FDrawingCount <= 0 then
  begin
    if FHandle <> 0 then
      RestoreDC(FHandle, FSaveHandle);

    FSaveHandle := 0;
    FHandle := 0;
    FDrawingCount := 0;
  end;
end;

procedure TTextEditorPaintHelper.SetBaseFont(const AValue: TFont);
begin
  if Assigned(AValue) then
  begin
    FStockBitmap.Canvas.Font.Assign(AValue);
    FStockBitmap.Canvas.Font.Style := [];

    with FFontStock do
    begin
      SetBaseFont(AValue);
      SetStyle(FCalcExtentBaseStyle);
      FCharWidth := GetCharWidth;
      FCharHeight := GetCharHeight;
      FFixedSizeFont := GetFixedSizeFont;
    end;

    SetStyle(AValue.Style);
  end
  else
    raise ETextEditorPaintHelperException.Create(STextEditorValueMustBeSpecified);
end;

procedure TTextEditorPaintHelper.SetBaseStyle(const AValue: TFontStyles);
begin
  if FCalcExtentBaseStyle <> AValue then
  begin
    FCalcExtentBaseStyle := AValue;

    with FFontStock do
    begin
      SetStyle(AValue);
      FCharWidth := GetCharWidth;
      FCharHeight := GetCharHeight;
      FFixedSizeFont := GetFixedSizeFont;
    end;
  end;
end;

procedure TTextEditorPaintHelper.SetStyle(const AValue: TFontStyles);
begin
  with FFontStock do
  begin
    SetStyle(AValue);
    Self.FCurrentFont := FontHandle;
  end;

  FStockBitmap.Canvas.Font.Style := AValue;

  if FHandle <> 0 then
    SelectObject(FHandle, FCurrentFont);
end;

procedure TTextEditorPaintHelper.SetForegroundColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;

    if FHandle <> 0 then
      SetTextColor(FHandle, ColorToRGB(AValue));
  end;
end;

procedure TTextEditorPaintHelper.SetBackgroundColor(const AValue: TColor);
begin
  if FBackgroundColor <> AValue then
  begin
    FBackgroundColor := AValue;

    if FHandle <> 0 then
      Winapi.Windows.SetBkColor(FHandle, ColorToRGB(AValue));
  end;
end;

initialization

  GFontsInfoManager := TTextEditorFontsInfoManager.Create;

finalization

  GFontsInfoManager.Free;

end.
