{ ============================================================================
  Vcl.Shell.Painter — Cell-grid painter (back buffer based).

  텍스트는 Direct2D/DirectWrite(TD2DCanvas)로 그린다. GDI ExtTextOut 은 컬러 이모지
  글리프(COLR/CBDT)를 그리지 못해 이모지 자리가 빈칸이 됐다 — DirectWrite 는 컬러 글리프와
  폰트 폴백을 지원한다.

  구조는 그대로다: TBitmap 백버퍼에 그리고 BlitTo 로 컨트롤에 옮긴다. TD2DCanvas 가
  ID2D1DCRenderTarget 기반이라 백버퍼의 HDC 에 그대로 바인딩할 수 있다.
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
  /// <summary>터미널 색 팔레트. ANSI 16색과 기본 전경·배경·선택 색을 담는다.</summary>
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
    /// ANSI 색 인덱스(0..15). 범위를 벗어나면 읽을 때 clNone, 쓸 때는 무시한다.
    property Ansi[AIndex: Integer]: TColor read GetAnsi write SetAnsi;
  published
    /// 기본 전경색.
    property DefaultFg: TColor read FDefaultFg write FDefaultFg default $CCCCCC;
    /// 기본 배경색. 백버퍼를 새로 만들 때 이 색으로 채운다.
    property DefaultBg: TColor read FDefaultBg write FDefaultBg default $000000;
    /// 선택 영역 배경색.
    property Selection: TColor read FSelection write FSelection default $664433;
  end;

/// <summary>
///   커서 사각형을 VT(DECSCUSR) 스타일에 맞춰 계산한다.
///     0/1 = blinking block, 2 = steady block
///     3   = blinking underline, 4 = steady underline
///     5   = blinking bar, 6 = steady bar
/// </summary>
/// <remarks>
///   백버퍼 렌더(TRataPainter.DrawEvent)와 화면 오버레이(TTerminal.Paint 의 blink-off 지우기)가
///   <b>같은 사각형</b>을 써야 한다. 두 곳에 복붙돼 있던 탓에 매핑이 어긋난 채로 남아 있었다.
/// </remarks>
/// <param name="AStyle">DECSCUSR 스타일 코드(렌더 이벤트의 CursorStyle).</param>
/// <param name="ACol">커서 열.</param>
/// <param name="ARow">커서 행.</param>
/// <param name="ACellW">셀 폭(px).</param>
/// <param name="ACellH">셀 높이(px).</param>
function RataCursorRect(AStyle: Byte; ACol, ARow, ACellW, ACellH: Integer): TRect;

type
  /// <summary>셀 격자를 백버퍼에 그리는 페인터. 글자는 DirectWrite 로 그리고, 결과는 BlitTo 로 대상 DC 에 옮긴다.</summary>
  TRataPainter = class
  strict private
    FFont: TFont;
    FColors: TRataColors;
    FCellW: Integer;
    FCellH: Integer;
    FBackBuffer: TBitmap;
    FCols: Integer;
    FRows: Integer;
    FD2D: TD2DCanvas;   // 텍스트 렌더(DirectWrite) — 컬러 이모지·폰트 폴백
    procedure RecreateBuffer;
    /// <summary>현재 폰트를 D2D 캔버스에 적용한다(굵기 지정).</summary>
    procedure ApplyD2DFont(ABold: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>폰트를 복사해 적용하고 셀 크기를 다시 잰다.</summary>
    procedure SetFont(AFont: TFont);
    /// <summary>셀 폭·높이를 D2D 로 잰다. 값이 1 미만이면 8x16 으로 대체한다.</summary>
    procedure MeasureCell;
    /// <summary>격자 크기를 바꾸고 백버퍼를 다시 만든다. 열·행은 최소 1 이다.</summary>
    procedure Resize(ACols, ARows: Integer);
    /// <summary>렌더 이벤트 하나를 백버퍼에 그린다. 배경은 같은 색 구간(run) 단위로 칠하고 커서는 RataCursorRect 로 계산한다.</summary>
    procedure DrawEvent(const AEvent: PRataRenderEvent);
    /// <summary>백버퍼를 대상 DC 의 ARect 자리에 SRCCOPY 로 복사한다.</summary>
    procedure BlitTo(ATargetDC: HDC; const ARect: TRect);
    /// 셀 폭(px).
    property CellW: Integer read FCellW;
    /// 셀 높이(px).
    property CellH: Integer read FCellH;
    /// 격자 열 수.
    property Cols: Integer read FCols;
    /// 격자 행 수.
    property Rows: Integer read FRows;
    /// 색 팔레트.
    property Colors: TRataColors read FColors;
    /// 그림을 담는 백버퍼 비트맵.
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
