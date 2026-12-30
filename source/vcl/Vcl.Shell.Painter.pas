{ ============================================================================
  Vcl.Shell.Painter — Cell-grid painter (back buffer based).

  Text is drawn with Direct2D/DirectWrite (TD2DCanvas). GDI ExtTextOut cannot draw color emoji glyphs (COLR/CBDT),
  which left emoji spots blank; DirectWrite supports color glyphs and font fallback.

  The structure is unchanged: it draws into a TBitmap back buffer and moves it to the control with BlitTo.
  TD2DCanvas is based on ID2D1DCRenderTarget, so it can bind directly to the back buffer's HDC.
  ============================================================================ }
unit Vcl.Shell.Painter;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Shell;
{$ENDREGION}

type
  /// <summary>Terminal color palette. Holds the 16 ANSI colors and default foreground, background and selection
/// colors.</summary>
  TRataColors = class(TPersistent)
  strict private
    FAnsi: array[0..15] of TColor;
    FDefaultFg: TColor;
    FDefaultBg: TColor;
    FSelection: TColor;
    function GetAnsi(AIndex: Integer): TColor;
    procedure SetAnsi(AIndex: Integer; AValue: TColor);
  public
    constructor Create;
    procedure Assign(ASource: TPersistent); override;
    /// ANSI color index (0..15). Out of range reads clNone and writes are ignored.
    property Ansi[AIndex: Integer]: TColor read GetAnsi write SetAnsi;
  published
    /// Default foreground color.
    property DefaultFg: TColor read FDefaultFg write FDefaultFg default $CCCCCC;
    /// Default background color. A new back buffer is filled with this color.
    property DefaultBg: TColor read FDefaultBg write FDefaultBg default $000000;
    /// Selection background color.
    property Selection: TColor read FSelection write FSelection default $664433;
  end;

/// <summary>
///   Computes the cursor rectangle according to the VT (DECSCUSR) style.
///     0/1 = blinking block, 2 = steady block
///     3   = blinking underline, 4 = steady underline
///     5   = blinking bar, 6 = steady bar
/// </summary>
/// <remarks>
///   Back buffer rendering (TRataPainter.DrawEvent) and the screen overlay (blink-off erasing in TTerminal.Paint)
///   must use the same rectangle. Being copy-pasted in two places, the mapping had stayed mismatched.
/// </remarks>
/// <param name="AStyle">DECSCUSR style code (CursorStyle of the render event).</param>
/// <param name="ACol">Cursor column.</param>
/// <param name="ARow">Cursor row.</param>
/// <param name="ACellW">Cell width (px).</param>
/// <param name="ACellH">Cell height (px).</param>
function RataCursorRect(AStyle: Byte; ACol, ARow, ACellW, ACellH: Integer): TRect;

type
  /// <summary>Painter drawing a cell grid into a back buffer. Text is drawn with DirectWrite, and BlitTo moves the
/// result to the target DC.</summary>
  TRataPainter = class
  strict private
    FFont: TFont;
    FColors: TRataColors;
    FCellW: Integer;
    FCellH: Integer;
    FBackBuffer: TBitmap;
    FCols: Integer;
    FRows: Integer;
    FD2D: TD2DCanvas;   // text rendering (DirectWrite): color emoji and font fallback
    procedure RecreateBuffer;
    /// <summary>Applies the current font to the D2D canvas (with the given weight).</summary>
    procedure ApplyD2DFont(ABold: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Copies and applies the font and remeasures the cell size.</summary>
    procedure SetFont(AFont: TFont);
    /// <summary>Measures cell width and height with D2D. Values below 1 are replaced by 8x16.</summary>
    procedure MeasureCell;
    /// <summary>Changes the grid size and recreates the back buffer. Columns and rows are at least 1.</summary>
    procedure Resize(ACols, ARows: Integer);
    /// <summary>Draws one render event into the back buffer. Backgrounds are painted per run of the same color and the
/// cursor is computed with RataCursorRect.</summary>
    procedure DrawEvent(const AEvent: PRataRenderEvent);
    /// <summary>Copies the back buffer to ARect of the target DC with SRCCOPY.</summary>
    procedure BlitTo(ATargetDC: HDC; const ARect: TRect);
    /// Cell width (px).
    property CellW: Integer read FCellW;
    /// Cell height (px).
    property CellH: Integer read FCellH;
    /// Number of grid columns.
    property Cols: Integer read FCols;
    /// Number of grid rows.
    property Rows: Integer read FRows;
    /// Color palette.
    property Colors: TRataColors read FColors;
    /// Back buffer bitmap holding the picture.
    property BackBuffer: TBitmap read FBackBuffer;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.BitmapRaster;   { FillBitmap32 — GDI 없이 DIB 단색 채우기 }
{$ENDREGION}

const
  ANSI_DEFAULT: array[0..15] of TColor = (
    $000000, $0000CD, $00CD00, $00CDCD, $CD0000, $CD00CD, $CDCD00, $E5E5E5,
    $7F7F7F, $0000FF, $00FF00, $00FFFF, $FF0000, $FF00FF, $FFFF00, $FFFFFF
  );

{ TRataColors }

{$REGION 'TRataColors'}
constructor TRataColors.Create;
begin
  inherited;
  for var I := 0 to 15 do
    FAnsi[I] := ANSI_DEFAULT[I];
  FDefaultFg := $CCCCCC;
  FDefaultBg := $000000;
  FSelection := $664433;
end;

procedure TRataColors.Assign(ASource: TPersistent);
begin
  if ASource is TRataColors then
  begin
    var LSrc := TRataColors(ASource);
    for var I := 0 to 15 do
      FAnsi[I] := LSrc.FAnsi[I];
    FDefaultFg := LSrc.FDefaultFg;
    FDefaultBg := LSrc.FDefaultBg;
    FSelection := LSrc.FSelection;
  end
  else
    inherited Assign(ASource);
end;

function TRataColors.GetAnsi(AIndex: Integer): TColor;
begin
  if (AIndex >= 0) and (AIndex < 16) then
    Result := FAnsi[AIndex]
  else
    Result := clNone;
end;

procedure TRataColors.SetAnsi(AIndex: Integer; AValue: TColor);
begin
  if (AIndex >= 0) and (AIndex < 16) then
    FAnsi[AIndex] := AValue;
end;

{ TRataPainter }

{$ENDREGION}

{$REGION 'TRataPainter'}
constructor TRataPainter.Create;
begin
  inherited;
  FFont := TFont.Create;
  FFont.Name := 'Consolas';
  FFont.Size := 10;
  FFont.Color := $CCCCCC;
  FColors := TRataColors.Create;
  FBackBuffer := TBitmap.Create;
  FBackBuffer.PixelFormat := pf32bit;
  FD2D := TD2DCanvas.Create;
  MeasureCell;
end;

destructor TRataPainter.Destroy;
begin
  FD2D.Free;
  FBackBuffer.Free;
  FColors.Free;
  FFont.Free;
  inherited;
end;

procedure TRataPainter.ApplyD2DFont(ABold: Boolean);
begin
  FD2D.SetFont(FFont.Name, FFont.Size, ABold, False);
end;

procedure TRataPainter.SetFont(AFont: TFont);
begin
  FFont.Assign(AFont);
  MeasureCell;
end;

procedure TRataPainter.MeasureCell;
begin
  // 주의: 측정은 반드시 렌더와 같은 엔진으로 한다. 텍스트를 DirectWrite 로 그리면서 셀 폭만 GDI 로
  //   재면 두 폭이 미세하게 달라, 텍스트는 DirectWrite 간격으로 흐르는데 커서는 col*FCellW
  //   자리에 찍힌다 — 열이 뒤로 갈수록 커서가 글자에서 점점 벌어진다(프롬프트 옆이 아니라
  //   한참 오른쪽에 뜨는 증상).
  ApplyD2DFont(False);

  FCellW := FD2D.TextWidth('M');
  FCellH := FD2D.TextHeight('M');

  if FCellW < 1 then
  begin
    FCellW := 8;
  end;

  if FCellH < 1 then
  begin
    FCellH := 16;
  end;
end;

procedure TRataPainter.RecreateBuffer;
var
  LW: Integer;
  LH: Integer;
begin
  LW := Max(1, FCols * FCellW);
  LH := Max(1, FRows * FCellH);

  if (FBackBuffer.Width <> LW) or (FBackBuffer.Height <> LH) then
  begin
    FBackBuffer.SetSize(LW, LH);
    { 주의: SetSize 직후의 초기화다 — D2D 를 열기 전에 바탕이 정해져 있어야 첫 프레임이
      쓰레기 픽셀로 보이지 않는다. DIB 에 직접 쓴다(GDI 불필요). }
    FillBitmap32(FBackBuffer, FColors.DefaultBg);
  end;
end;

procedure TRataPainter.Resize(ACols, ARows: Integer);
begin
  FCols := Max(1, ACols);
  FRows := Max(1, ARows);
  RecreateBuffer;
end;

function RataCursorRect(AStyle: Byte; ACol, ARow, ACellW, ACellH: Integer): TRect;
begin
  var LX := ACol * ACellW;
  var LY := ARow * ACellH;

  case AStyle of
    3, 4:   { underline — 하단 2px }
      begin
        Result := Rect(LX, LY + ACellH - 2, LX + ACellW, LY + ACellH);
      end;
    5, 6:   { bar — 좌측 2px }
      begin
        Result := Rect(LX, LY, LX + 2, LY + ACellH);
      end;
  else
    { 0/1/2 — block }
    Result := Rect(LX, LY, LX + ACellW, LY + ACellH);
  end;
end;

function ResolveColor(AValue: UInt32; ADefault: TColor): TColor;
var
  LR: Byte;
  LG: Byte;
  LB: Byte;
begin
  if (AValue and RATA_DEFAULT_FLAG) <> 0 then
    Exit(ADefault);

  // Stored as 0x00RRGGBB; TColor is 0x00BBGGRR.
  LR := (AValue shr 16) and $FF;
  LG := (AValue shr 8) and $FF;
  LB := AValue and $FF;
  Result := RGB(LR, LG, LB);
end;

procedure TRataPainter.DrawEvent(const AEvent: PRataRenderEvent);
var
  LDC: HDC;
  LCell: PRataCell;
  LX: Integer;
  LY: Integer;
  LCols: Integer;
  LRows: Integer;
  LFg: TColor;
  LBg: TColor;
  LFgPrev: TColor;
  LBgPrev: TColor;
  LAttrsPrev: UInt16;
  LRunText: string;
  LRunCols: Integer;
  LRunStartX: Integer;

  { 한 run(같은 fg/bg/attrs 의 연속 셀)의 배경을 채운다. 배경은 색이 같은 구간을 한 번에
    칠하는 편이 훨씬 빠르므로 run 단위로 남긴다. 텍스트는 아래에서 셀 단위로 그린다. }
  procedure FlushRun;
  begin
    if LRunCols = 0 then
    begin
      Exit;
    end;

    FD2D.FillRect(
      Rect(LRunStartX * FCellW, LY * FCellH,
           (LRunStartX + LRunCols) * FCellW, (LY + 1) * FCellH),
      LBgPrev);

    LRunCols := 0;
  end;

  { 글자 하나를 셀 격자에 박는다.

    주의: run 을 통째로 DrawText 하면 안 된다. DirectWrite 는 글자마다 실제 advance(예: 9.6px)를
    쓰는데 셀 폭은 정수(10px)라, 열이 뒤로 갈수록 글자가 격자에서 벗어난다. 커서는 col*CellW
    자리에 찍히므로 프롬프트 끝과 커서가 눈에 띄게 벌어졌다. GDI 판이 ExtTextOut 의 Dx 배열로
    advance 를 강제하던 것과 같은 이유다 — DirectWrite 에는 그 인자가 없으니 셀마다 좌표를
    직접 준다. }
  procedure DrawCellText(ACol: Integer; const AText: string; ABold: Boolean; AColor: TColor);
  begin
    if AText.Trim = '' then
    begin
      Exit;   // 공백은 배경만으로 충분하다.
    end;

    ApplyD2DFont(ABold);
    FD2D.DrawText(AText, ACol * FCellW, LY * FCellH, AColor);
  end;

begin
  if (AEvent = nil) or (AEvent.Cells = nil) then
  begin
    Exit;
  end;

  LCols := AEvent.Cols;
  LRows := AEvent.Rows;

  // 주의: 셀 배열이 Cols×Rows 를 채우는지 확인한다. 이 루프는 Cols/Rows 만 믿고 포인터를 전진시키므로,
  //   부분/절단 스냅샷이 오면 그대로 힙을 넘어 읽는다(즉시 AV). 지금은 rata 가 항상 채우지만,
  //   그 불변식을 여기서 강제해 둔다.
  if AEvent.CellsLen < NativeUInt(LCols) * NativeUInt(LRows) then
  begin
    Exit;
  end;

  if (LCols <> FCols) or (LRows <> FRows) then
  begin
    FCols := LCols;
    FRows := LRows;
    RecreateBuffer;
  end;

  { rata 는 행 단위 dirty rect 를 보내지만 여기서는 쓰지 않고 매 프레임 전 격자를 그린다.

    주의: "dirty 행만 다시 그린다"를 구현해 실측했으나 이득이 없었다(5000줄 출력 CPU 953→828ms,
    유휴 0→0ms, 짧은 출력 797→844ms — 전부 노이즈 범위). 스크롤 중에는 어차피 거의 모든 행이
    변하고, 짧은 출력에서는 시간의 대부분이 셸 실행이지 렌더가 아니다. 유휴 CPU 는 원래 0 이었다.
    이득 없는 복잡도(인접 행 오버플로 처리 등)는 부채이므로 도입하지 않았다.

    렌더가 실제로 병목이 되면 그때 dirty rect + 셀 단위 레이아웃 캐시를 함께 넣는다. }

  LDC := FBackBuffer.Canvas.Handle;

  // 백버퍼 HDC 에 D2D 렌더타깃을 바인딩한다(TD2DCanvas 는 ID2D1DCRenderTarget 기반).
  if not FD2D.BeginDraw(LDC, Rect(0, 0, FBackBuffer.Width, FBackBuffer.Height)) then
  begin
    Exit;   // 디바이스 로스 — 다음 프레임에서 렌더타깃이 재생성된다.
  end;

  try
    LCell := AEvent.Cells;
    LFgPrev := 0;
    LBgPrev := 0;
    LAttrsPrev := $FFFF;

    for LY := 0 to LRows - 1 do
    begin
      LRunCols := 0;
      LRunStartX := 0;

      for LX := 0 to LCols - 1 do
      begin
        // 이 셀의 실효 fg/bg (REVERSE 적용).
        LFg := ResolveColor(LCell.Fg, FColors.DefaultFg);
        LBg := ResolveColor(LCell.Bg, FColors.DefaultBg);
        if (LCell.Attrs and RATA_ATTR_REVERSE) <> 0 then
        begin
          var LTmp := LFg;
          LFg := LBg;
          LBg := LTmp;
        end;

        // wide 문자의 뒤쪽 셀 — 앞 글리프의 advance 가 이미 덮는다.
        if LCell.Width = 0 then
        begin
          Inc(LCell);
          Continue;
        end;

        // 스타일이 달라지면(또는 행의 첫 셀) 새 run 을 시작한다.
        if (LRunCols = 0) or (LFgPrev <> LFg) or (LBgPrev <> LBg)
           or (LAttrsPrev <> LCell.Attrs) then
        begin
          FlushRun;
          LRunStartX := LX;
          LFgPrev := LFg;
          LBgPrev := LBg;
          LAttrsPrev := LCell.Attrs;
        end;

        Inc(LRunCols, LCell.Width);
        Inc(LCell);
      end;

      FlushRun;   // 행의 마지막 run 배경.

      // --- 이 행의 텍스트를 셀 단위로 얹는다(배경이 모두 칠해진 뒤) ---
      LCell := PRataCell(PByte(AEvent.Cells) + NativeUInt(LY) * NativeUInt(LCols) * SizeOf(TRataCell));

      for LX := 0 to LCols - 1 do
      begin
        if LCell.Width = 0 then
        begin
          Inc(LCell);
          Continue;   // wide 문자의 뒤쪽 셀 — 앞 글자가 이미 덮는다.
        end;

        if (LCell.Ch <> 0) and (LCell.Ch <> Ord(' ')) then
        begin
          LFg := ResolveColor(LCell.Fg, FColors.DefaultFg);
          LBg := ResolveColor(LCell.Bg, FColors.DefaultBg);
          if (LCell.Attrs and RATA_ATTR_REVERSE) <> 0 then
          begin
            LFg := LBg;   // REVERSE — 전경만 필요하다(배경은 이미 칠해졌다).
          end;

          // 주의: Cell.Ch 는 UInt32 코드포인트다. Char() 는 하위 16비트만 취하므로 BMP 밖 문자
          //   (이모지 U+1F300.., CJK 확장)가 깨진다 — U+1F600 이 U+F600(사용자 정의 영역)이
          //   된다. UTF-16 서로게이트 페어로 인코딩한다.
          if LCell.Ch >= $10000 then
          begin
            var LCp := LCell.Ch - $10000;
            LRunText := Char($D800 or (LCp shr 10)) + Char($DC00 or (LCp and $3FF));
          end
          else
          begin
            LRunText := Char(LCell.Ch);
          end;

          DrawCellText(LX, LRunText, (LCell.Attrs and RATA_ATTR_BOLD) <> 0, LFg);
        end;

        Inc(LCell);
      end;
    end;
  finally
    FD2D.EndDraw;
  end;

  // 주의: 커서는 여기(백버퍼)서 그리지 않는다 — TTerminal.Paint 가 화면에 직접 얹는다.
  //   백버퍼에 그려 두면 깜빡임을 "한 번 더 invert 해서 지우는" 식으로만 구현할 수 있어
  //   커서 색을 지정할 수 없다(색을 칠하면 원래 픽셀로 되돌릴 방법이 없다).
  //   Paint 시점에 그리면 blink-off 사이클엔 아예 안 그리면 되고, 색도 자유롭게 쓸 수 있다.
end;

procedure TRataPainter.BlitTo(ATargetDC: HDC; const ARect: TRect);
begin
  BitBlt(ATargetDC, ARect.Left, ARect.Top,
    ARect.Width, ARect.Height,
    FBackBuffer.Canvas.Handle, 0, 0, SRCCOPY);
end;

{$ENDREGION}

end.
