/// <summary>
///   Floating ghost window drawn with D2D - holds translucent pictures that appear briefly outside the window, such as
///   drag previews, docking guides and click ripples.
/// </summary>
/// <remarks>
///   <para>Warning: why it exists separately - the repository had two half solutions. Layered ghosts are used in ten
///   places in different ways, and neither had both:</para>
///
///   <para>(a) The side drawing with D2D into a DIB (<c>Vcl.PageControl</c>, <c>Vcl.BarContainer</c>) - drawing into
///   a DIB with <c>ID2D1DCRenderTarget.BindDC</c> does not keep the fourth byte as alpha. So it fell back to
///   <c>AlphaFormat := 0</c> with constant alpha only, and the whole ghost became a rectangle - rounded corners and
///   shadows were cut square at the edge.</para>
///
///   <para>(b) The side writing pixels by hand (<c>Vcl.Dock.DragGhost</c>, <c>Vcl.Dock.Guides</c> and so on) -
///   per-pixel alpha works but nothing can be drawn except rectangle fills.</para>
///
///   <para>Warning: the answer is to change the surface. <c>TD2DBitmapCanvas</c> is a WIC <c>32bppPBGRA</c> render
///   target, so alpha is kept premultiplied, and that format is exactly what <c>UpdateLayeredWindow(AC_SRC_ALPHA)</c>
///   requires. So you draw with D2D and get per-pixel alpha too - copied once without conversion.</para>
///
///   <para>Warning: pixels and position are kept apart. A ghost is "bake once, move many times", so
///   <see cref="MoveTo"/> updates only the position with <c>hdcSrc = 0</c> - the whole surface is not pushed again
///   on every mouse move.</para>
/// </remarks>
unit Vcl.GhostWindow;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  Winapi.Windows,
  Vcl.Direct2D;
{$ENDREGION}

type
  /// <summary>Content to draw on the ghost. The canvas is passed after being cleared to transparent.</summary>
  TGhostPaintProc = reference to procedure(AD2D: TD2DCanvas);

  /// <summary>Layered ghost window.</summary>
  TGhostWindow = class
  private
    FBits: PByte;
    FCanvas: TD2DBitmapCanvas;
    FDib: HBITMAP;
    FDibDC: HDC;
    FHeight: Integer;
    FOldDib: HBITMAP;
    FOpacity: Byte;
    FOwnerHandle: HWND;
    FOwnsWnd: Boolean;
    FScreenPos: TPoint;
    FVisible: Boolean;
    FWidth: Integer;
    FWnd: HWND;
    procedure DestroySurface;
    function  EnsureSurface(AWidth, AHeight: Integer): Boolean;
    function  EnsureWindow: Boolean;
    procedure Present(AMoveOnly: Boolean);
    procedure SetOpacity(AValue: Byte);
  public
    /// <summary>Creates the ghost. The window is actually created at the first <see cref="Render"/>.</summary>
    /// <param name="AOwnerHandle">Owner window. When it goes away the ghost goes with it.
    ///   <c>0</c> if there is no owning window, as with a screen-wide overlay.</param>
    constructor Create(AOwnerHandle: HWND);
    destructor Destroy; override;

    /// <summary>
    ///   Creates a ghost placed on an existing layered window - takes on only the surface and compositing and does not
    ///   touch the window.
    /// </summary>
    /// <param name="AWnd">Window to place it on. Must be <c>WS_EX_LAYERED</c>.</param>
    /// <returns>A ghost owned by the caller. Freeing it leaves the window alive.</returns>
    /// <remarks>
    ///   <para>Warning: an owner that needs its own <c>WndProc</c> (<c>TBalloonTip</c> closes itself on
    ///   <c>WM_TIMER</c>) must keep holding the window, so it hands only the drawing to this.</para>
    ///
    ///   <para>Warning: why it is a class function and not a constructor - with only one <c>HWND</c> argument its
    ///   signature would equal <see cref="Create"/> and C++ could not tell them apart (<c>W1029</c>). So they are
    ///   separated by name.</para>
    /// </remarks>
    class function AttachTo(AWnd: HWND): TGhostWindow; static;

    /// <summary>Sets the surface to the given size and updates it with what <c>ADrawProc</c> draws.</summary>
    /// <param name="AWidth">Surface width (px). Does nothing if less than 1.</param>
    /// <param name="AHeight">Surface height (px).</param>
    /// <param name="ADrawProc">Drawing code. The canvas is passed cleared to transparent.</param>
    /// <returns><c>True</c> if drawn and applied to the screen.</returns>
    /// <remarks>
    ///   Warning: do not call it on every mouse move - it bakes the surface anew.
    ///   Use <see cref="MoveTo"/> if the content is unchanged.
    /// </remarks>
    function  Render(AWidth, AHeight: Integer; const ADrawProc: TGhostPaintProc): Boolean;

    /// <summary>Moves only the screen position without baking the surface again.</summary>
    /// <param name="AScreenPt">Screen coordinates of the ghost's top left corner.</param>
    procedure MoveTo(const AScreenPt: TPoint);

    /// <summary>Shows the ghost (without stealing focus).</summary>
    procedure Show;
    /// <summary>Raises the ghost to the top of the z-order (without stealing focus).</summary>
    /// <remarks>Warning: the window is already <c>WS_EX_TOPMOST</c>, but another window in the same topmost group that
    ///   appears later can cover it - call it when other overlays appear together, such as drop guides.</remarks>
    procedure BringToFront;
    /// <summary>Hides the ghost. The surface is kept, so it can be <see cref="Show"/>n again.</summary>
    procedure Hide;

    /// <summary>
    ///   Overall opacity (0 to 255, default 255). Multiplied on top of per-pixel alpha - used to make the whole faint
    ///   while keeping the shape.
    /// </summary>
    property Opacity: Byte read FOpacity write SetOpacity;
    /// <summary>Surface height (px). 0 if nothing has been drawn yet.</summary>
    property Height: Integer read FHeight;
    /// <summary>Surface width (px). 0 if nothing has been drawn yet.</summary>
    property Width: Integer read FWidth;
  end;

resourcestring
  SGhostWindowCreateDIBFailed = '고스트 DIB 생성 실패';
  SGhostWindowCreateDCFailed = '고스트 DC 생성 실패';
  SGhostWindowCreateWindowFailed = '고스트 창 생성 실패';

implementation

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.Log,
  System.Lang;
{$ENDREGION}

{$REGION 'TGhostWindow'}
constructor TGhostWindow.Create(AOwnerHandle: HWND);
begin
  inherited Create;
  FOwnerHandle := AOwnerHandle;
  FOwnsWnd := True;
  FOpacity := 255;
end;

class function TGhostWindow.AttachTo(AWnd: HWND): TGhostWindow;
begin
  Result := TGhostWindow.Create(0);
  Result.FWnd := AWnd;
  Result.FOwnsWnd := False;
end;

destructor TGhostWindow.Destroy;
begin
  DestroySurface;

  { 주의: 빌려 온 창은 파괴하지 않는다 — 소유자가 자기 수명대로 끝낸다. }
  // 소유 창과 함께 이미 파괴됐으면(IsWindow 거짓) 건드리지 않는다.
  if FOwnsWnd and (FWnd <> 0) and IsWindow(FWnd) then
  begin
    DestroyWindow(FWnd);
  end;

  FWnd := 0;
  inherited Destroy;
end;

procedure TGhostWindow.DestroySurface;
begin
  FreeAndNil(FCanvas);

  if FDibDC <> 0 then
  begin
    if FOldDib <> 0 then
    begin
      SelectObject(FDibDC, FOldDib);
      FOldDib := 0;
    end;

    DeleteDC(FDibDC);
    FDibDC := 0;
  end;

  if FDib <> 0 then
  begin
    DeleteObject(FDib);
    FDib := 0;
  end;

  FBits := nil;
  FWidth := 0;
  FHeight := 0;
end;

function TGhostWindow.EnsureSurface(AWidth, AHeight: Integer): Boolean;
begin
  if (FDib <> 0) and (FWidth = AWidth) and (FHeight = AHeight) then
  begin
    Result := True;
    Exit;
  end;

  DestroySurface;

  { 주의: top-down(biHeight 음수) 으로 잡는다 — WIC 가 위에서 아래로 주므로 그래야 한 번의
    CopyPixels 로 통째로 받는다. bottom-up 이면 줄마다 뒤집어 옮겨야 한다. }
  var LBmi: TBitmapInfo;
  FillChar(LBmi, SizeOf(LBmi), 0);
  LBmi.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
  LBmi.bmiHeader.biWidth := AWidth;
  LBmi.bmiHeader.biHeight := -AHeight;
  LBmi.bmiHeader.biPlanes := 1;
  LBmi.bmiHeader.biBitCount := 32;
  LBmi.bmiHeader.biCompression := BI_RGB;

  var LBits: Pointer := nil;
  FDib := CreateDIBSection(0, LBmi, DIB_RGB_COLORS, LBits, 0, 0);
  if (FDib = 0) or (LBits = nil) then
  begin
    FDib := 0;
    TLog.Instance.Warn(SRes(@SGhostWindowCreateDIBFailed), 'UI');
    Result := False;
    Exit;
  end;

  FDibDC := CreateCompatibleDC(0);
  if FDibDC = 0 then
  begin
    DeleteObject(FDib);
    FDib := 0;
    TLog.Instance.Warn(SRes(@SGhostWindowCreateDCFailed), 'UI');
    Result := False;
    Exit;
  end;

  FOldDib := SelectObject(FDibDC, FDib);
  FBits := LBits;
  FWidth := AWidth;
  FHeight := AHeight;
  Result := True;
end;

function TGhostWindow.EnsureWindow: Boolean;
begin
  { 주의: 핸들이 아직 살아 있는지 본다 — 소유 창이 다시 만들어지면(RecreateWnd: 테두리·스타일 전환) 소유된 이 창도 Windows 가
    함께 없애는데 FWnd 는 남아, 뒤의 그리기·표시가 죽은 핸들에 조용히 실패해 끌기 고스트가 영영 뜨지 않았다. }
  if (FWnd <> 0) and IsWindow(FWnd) then
  begin
    Result := True;
    Exit;
  end;

  if FOwnsWnd then
  begin
    FWnd := 0;
  end;

  if not FOwnsWnd then
  begin
    { CreateFor 로 받은 창이 0 이었다 — 만들어 줄 수 없다(우리 창이 아니다). }
    Result := False;
    Exit;
  end;

  // 소유 창도 다시 만들어져 옛 핸들이 죽었으면 소유자 없이 만든다(맨 위 창이라 그래도 보인다).
  if (FOwnerHandle <> 0) and not IsWindow(FOwnerHandle) then
  begin
    FOwnerHandle := 0;
  end;

  { WS_EX_TRANSPARENT — 마우스가 고스트를 통과해야 드래그 대상 판정이 계속 돈다. }
  FWnd := CreateWindowEx(
    WS_EX_LAYERED or WS_EX_TOOLWINDOW or WS_EX_TOPMOST or WS_EX_TRANSPARENT or WS_EX_NOACTIVATE,
    'STATIC', nil, WS_POPUP,
    0, 0, 1, 1, FOwnerHandle, 0, ProgramInstance, nil);

  Result := FWnd <> 0;
  if not Result then
  begin
    TLog.Instance.Warn(SRes(@SGhostWindowCreateWindowFailed), 'UI');
  end;
end;

procedure TGhostWindow.Present(AMoveOnly: Boolean);
begin
  if (FWnd = 0) or (FDibDC = 0) then
  begin
    Exit;
  end;

  var LBlend: TBlendFunction;
  LBlend.BlendOp := AC_SRC_OVER;
  LBlend.BlendFlags := 0;
  LBlend.SourceConstantAlpha := FOpacity;
  { 주의: 여기가 이 유닛의 요점이다 — 표면이 premultiplied 라 per-pixel alpha 를 켤 수 있다.
    DIB 의 알파를 믿을 수 없으면 이 값을 0 으로 둘 수밖에 없고, 그러면 고스트가 사각형이 된다. }
  LBlend.AlphaFormat := AC_SRC_ALPHA;

  var LSize: TSize;
  LSize.cx := FWidth;
  LSize.cy := FHeight;

  var LSrc: TPoint := Point(0, 0);
  var LPos := FScreenPos;

  { 주의: 위치만 바꿀 때는 hdcSrc 를 0 으로 준다 — 표면을 다시 밀지 않는다.
    이때 크기(@LSize)도 함께 넘기면 안 된다(문서: hdcSrc 가 NULL 이면 psize 도 NULL). }
  if AMoveOnly then
  begin
    UpdateLayeredWindow(FWnd, 0, @LPos, nil, 0, nil, 0, @LBlend, ULW_ALPHA);
  end
  else
  begin
    UpdateLayeredWindow(FWnd, 0, @LPos, @LSize, FDibDC, @LSrc, 0, @LBlend, ULW_ALPHA);
  end;
end;

function TGhostWindow.Render(AWidth, AHeight: Integer;
  const ADrawProc: TGhostPaintProc): Boolean;
begin
  Result := False;
  if (AWidth < 1) or (AHeight < 1) or not Assigned(ADrawProc) then
  begin
    Exit;
  end;

  if not EnsureWindow or not EnsureSurface(AWidth, AHeight) then
  begin
    Exit;
  end;

  { 주의: 캔버스는 표면 크기가 그대로면 <b>다시 만들지 않는다</b> — 파문·진행 표시처럼
    프레임마다 다시 그리는 고스트가 있고, 그때마다 WIC 비트맵과 렌더타깃을 새로
    만들면 60fps 에서 초당 60번 만드는 꼴이 된다. }
  if not Assigned(FCanvas) then
  begin
    FCanvas := TD2DBitmapCanvas.Create(AWidth, AHeight);
  end;

  if not FCanvas.BeginDraw then
  begin
    Exit;
  end;

  try
    { 주의: 투명으로 비우고 시작한다 — 이전 프레임이 남으면 반투명 합성에서 겹쳐 보인다. }
    FCanvas.Clear(TColorArgb.Transparent);
    ADrawProc(FCanvas);
  finally
    FCanvas.EndDraw;
  end;

  Result := FCanvas.CopyPixelsTo(FBits, FWidth * 4);
  if Result then
  begin
    Present(False);
  end;
end;

procedure TGhostWindow.MoveTo(const AScreenPt: TPoint);
begin
  if (FScreenPos.X = AScreenPt.X) and (FScreenPos.Y = AScreenPt.Y) then
  begin
    Exit;
  end;

  FScreenPos := AScreenPt;
  Present(True);
end;

procedure TGhostWindow.SetOpacity(AValue: Byte);
begin
  if FOpacity = AValue then
  begin
    Exit;
  end;

  FOpacity := AValue;
  Present(False);
end;

procedure TGhostWindow.BringToFront;
begin
  if FWnd = 0 then
  begin
    Exit;
  end;

  SetWindowPos(FWnd, HWND_TOPMOST, 0, 0, 0, 0,
    SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
end;

procedure TGhostWindow.Show;
begin
  if (FWnd = 0) or FVisible then
  begin
    Exit;
  end;

  ShowWindow(FWnd, SW_SHOWNOACTIVATE);
  FVisible := True;
end;

procedure TGhostWindow.Hide;
begin
  if (FWnd = 0) or not FVisible then
  begin
    Exit;
  end;

  ShowWindow(FWnd, SW_HIDE);
  FVisible := False;
end;
{$ENDREGION}

var
  GhostWindowResStrings: array[0..2] of TResStringItem;

initialization
  GhostWindowResStrings[0].Res := @SGhostWindowCreateDIBFailed; GhostWindowResStrings[0].Name := 'SGhostWindowCreateDIBFailed';
  GhostWindowResStrings[1].Res := @SGhostWindowCreateDCFailed; GhostWindowResStrings[1].Name := 'SGhostWindowCreateDCFailed';
  GhostWindowResStrings[2].Res := @SGhostWindowCreateWindowFailed; GhostWindowResStrings[2].Name := 'SGhostWindowCreateWindowFailed';
  RegisterLangStrings('Vcl.GhostWindow', GhostWindowResStrings);

finalization
  UnregisterLangStrings(GhostWindowResStrings);

end.
