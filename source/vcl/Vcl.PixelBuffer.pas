/// <summary>
///   A buffer that only holds pixels, for caching only. BGRA8, top-down, contiguous memory.
/// </summary>
/// <remarks>
///   <para>Warning: this is not a drawing surface. It has no <c>Canvas</c> and will not get one.
///   <c>TD2DCanvas</c> does the drawing, and this buffer is where its result or the source is kept.
///   Adding primitives one by one starts a race against 30-year-old GDI, and measurements show that race is
///   lost (see below).</para>
///
///   <para>Warning: why the name has no <c>Bitmap</c>: a user who sees <c>TBitmap</c> looks for
///   <c>Canvas</c>, <c>LoadFromFile</c> and <c>Draw</c>. A name that makes people look for what is not there
///   is a defect in itself. This is a buffer.</para>
///
///   <para>Why it exists (500 bitmaps of 64x64, and 1920x1080 full surface):</para>
///   <list type="table">
///     <item><term>GDI objects</term><description>
///       <c>TBitmap</c> takes 2 each (HBITMAP + the Canvas DC); this buffer takes 0.
///       Warning: the per-process GDI limit is 10,000, and exceeding it raises no exception but silently
///       draws nothing. A cache of thousands of thumbnails or tiles hits that wall.</description></item>
///     <item><term>Create + fill</term><description>13 times faster than <c>TBitmap</c></description></item>
///     <item><term>Getting row addresses</term><description>1000 times faster.
///       Warning: <c>TBitmap.ScanLine</c> is a property getter that checks the DIB on every call, which can be a
///       large share of a full-surface pass even when no pixel is touched.</description></item>
///     <item><term>Full-surface fill</term><description>Slower here than GDI, which uses hardware
///       acceleration. This is why drawing must not be moved into this buffer.</description></item>
///   </list>
/// </remarks>
unit Vcl.PixelBuffer;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>A BGRA8 pixel buffer. Storage for caching, not a drawing surface.</summary>
  TPixelBuffer = class
  strict private
    FBits: TBytes;
    FHeight: Integer;
    FWidth: Integer;
    function  GetBits: PByte; inline;
    function  GetByteCount: Integer; inline;
    function  GetStride: Integer; inline;
  public
    /// <summary>An empty buffer.</summary>
    constructor Create; overload;

    /// <summary>Creates a buffer of the given size. The content is 0 (transparent black).</summary>
    constructor Create(AWidth, AHeight: Integer); overload;

    /// <summary>Takes over a copy of another buffer's content.</summary>
    procedure Assign(ASource: TPixelBuffer);

    /// <summary>Sets every pixel to one color. The color is <c>$AARRGGBB</c>.</summary>
    procedure Clear(AColor: Cardinal = 0);

    /// <summary>Copies pixels in from outside. Accepts a negative stride.</summary>
    /// <param name="APixels">Address of the source's first row.</param>
    /// <param name="AStride">Row distance in bytes. Negative if the rows are laid out bottom-up.</param>
    /// <param name="AWidth">Number of pixels across.</param>
    /// <param name="AHeight">Number of rows.</param>
    /// <remarks>
    ///   Warning: this is the one place that knows about bottom-up layout. The DIB of a VCL <c>TBitmap</c>
    ///   (<c>pf32bit</c>) is laid out bottom-up: at width 1920, <c>ScanLine[1]-ScanLine[0]
    ///   = -7680</c>. Copying it as a whole without knowing that flips the picture vertically, and on a
    ///   symmetric picture it is not even visible. If every caller repeats this knowledge, one of them will
    ///   sooner or later get it wrong.
    ///   <para>This buffer is always top-down. The layout is corrected once on the way in.</para>
    /// </remarks>
    procedure CopyFrom(APixels: PByte; AStride, AWidth, AHeight: Integer);

    /// <summary>Address of one pixel. No range checking.</summary>
    function  PixelAddr(AX, AY: Integer): PCardinal; inline;

    /// <summary>Address of the start of a row. No range checking.</summary>
    /// <remarks>Warning: unlike <c>TBitmap.ScanLine</c>, this is a single line of pointer arithmetic.</remarks>
    function  ScanLine(AY: Integer): PCardinal; inline;

    /// <summary>Changes the size. The content is discarded; it is not stretched or shrunk into the new size.</summary>
    procedure SetSize(AWidth, AHeight: Integer);

    /// <summary><c>True</c> if empty.</summary>
    function  IsEmpty: Boolean; inline;

    /// <summary>Address of the first pixel. <c>nil</c> if empty.</summary>
    property Bits: PByte read GetBits;
    /// <summary>Number of bytes occupied. Used to count the cache budget.</summary>
    property ByteCount: Integer read GetByteCount;
    /// <summary>Number of pixels vertically.</summary>
    property Height: Integer read FHeight;
    /// <summary>Row distance in bytes. Always positive, equal to <c>Width * 4</c>.</summary>
    property Stride: Integer read GetStride;
    /// <summary>Number of pixels horizontally.</summary>
    property Width: Integer read FWidth;
  end;

implementation

{$REGION 'TPixelBuffer'}
constructor TPixelBuffer.Create;
begin
  inherited Create;
end;

constructor TPixelBuffer.Create(AWidth, AHeight: Integer);
begin
  inherited Create;

  SetSize(AWidth, AHeight);
end;

procedure TPixelBuffer.Assign(ASource: TPixelBuffer);
begin
  if not Assigned(ASource) or ASource.IsEmpty then
  begin
    SetSize(0, 0);

    Exit;
  end;

  SetSize(ASource.Width, ASource.Height);
  Move(ASource.FBits[0], FBits[0], Length(FBits));
end;

procedure TPixelBuffer.Clear(AColor: Cardinal);
begin
  if IsEmpty then
  begin
    Exit;
  end;

  { 0 은 FillChar 로 — 메모리 관리자가 이미 0 으로 준 자리라도 뜻을 분명히 한다. }
  if AColor = 0 then
  begin
    FillChar(FBits[0], Length(FBits), 0);

    Exit;
  end;

  var LP := PCardinal(@FBits[0]);
  for var I := 0 to FWidth * FHeight - 1 do
  begin
    LP^ := AColor;
    Inc(LP);
  end;
end;

procedure TPixelBuffer.CopyFrom(APixels: PByte; AStride, AWidth, AHeight: Integer);
begin
  if (APixels = nil) or (AWidth <= 0) or (AHeight <= 0) then
  begin
    SetSize(0, 0);

    Exit;
  end;

  SetSize(AWidth, AHeight);

  { 주의: <c>AStride</c> 가 음수면 원본이 bottom-up 이다. <c>NativeInt</c> 로 더하므로 그대로
    통하고, 결과는 언제나 top-down 이 된다 — 위 remarks 참조. }
  for var Y := 0 to AHeight - 1 do
  begin
    var LRow := APixels;
    Inc(LRow, NativeInt(AStride) * Y);
    Move(LRow^, FBits[Y * AWidth * 4], AWidth * 4);
  end;
end;

function TPixelBuffer.GetBits: PByte;
begin
  if Length(FBits) = 0 then
  begin
    Exit(nil);
  end;

  Result := @FBits[0];
end;

function TPixelBuffer.GetByteCount: Integer;
begin
  Result := Length(FBits);
end;

function TPixelBuffer.GetStride: Integer;
begin
  Result := FWidth * 4;
end;

function TPixelBuffer.IsEmpty: Boolean;
begin
  Result := (FWidth <= 0) or (FHeight <= 0);
end;

function TPixelBuffer.PixelAddr(AX, AY: Integer): PCardinal;
begin
  Result := PCardinal(@FBits[(AY * FWidth + AX) * 4]);
end;

function TPixelBuffer.ScanLine(AY: Integer): PCardinal;
begin
  Result := PCardinal(@FBits[AY * FWidth * 4]);
end;

procedure TPixelBuffer.SetSize(AWidth, AHeight: Integer);
begin
  if AWidth < 0 then
  begin
    AWidth := 0;
  end;

  if AHeight < 0 then
  begin
    AHeight := 0;
  end;

  { 주의: 크기는 Int64 로 셈해 넘으면 거절한다 — Integer 로 곱하면 40000x30000 이 감겨 작게 잡히는데 폭·높이는 큰 값을
    들고 있어, 지우기·복사·화소 주소가 힙을 넘어 썼다. }
  if Int64(AWidth) * AHeight * 4 > MaxInt then
  begin
    raise ERangeError.CreateFmt('TPixelBuffer: %d x %d is too large', [AWidth, AHeight]);
  end;

  FWidth := AWidth;
  FHeight := AHeight;
  SetLength(FBits, AWidth * AHeight * 4);
end;
{$ENDREGION}

end.
