/// <summary>
///   D2D 로 그리는 <b>떠 있는 고스트 창</b> — 드래그 미리보기·도킹 안내·클릭 파문처럼
///   창 밖에 잠깐 뜨는 반투명 그림을 담는다.
/// </summary>
/// <remarks>
///   <para>주의: <b>왜 따로 있나 — 저장소에 반쪽짜리가 두 갈래 있었다.</b> 레이어드 고스트를
///   쓰는 자리가 열 곳인데 방식이 갈려 있었고, <b>어느 쪽도 둘 다 갖지 못했다</b>:</para>
///
///   <para>ⓐ D2D 로 그리고 DIB 로 받는 쪽(<c>Vcl.PageControl</c>·<c>Vcl.BarContainer</c>) —
///   <c>ID2D1DCRenderTarget.BindDC</c> 로 DIB 에 그리면 <b>넷째 바이트가 알파로 남지 않는다</b>.
///   그래서 <c>AlphaFormat := 0</c> 으로 물러나 상수 알파만 썼고, 고스트가 통째로
///   <b>사각형</b>이 됐다 — 둥근 모서리도 그림자도 경계에서 각지게 잘렸다.</para>
///
///   <para>ⓑ 픽셀을 손으로 쓰는 쪽(<c>Vcl.Dock.DragGhost</c>·<c>Vcl.Dock.Guides</c> 등) —
///   per-pixel alpha 는 되지만 <b>사각형 채우기 말고는 그릴 수가 없다</b>.</para>
///
///   <para>주의: <b>답은 표면을 바꾸는 것이다.</b> <c>TD2DBitmapCanvas</c> 는 WIC
///   <c>32bppPBGRA</c> 렌더타깃이라 알파가 <b>premultiplied 로 보존</b>되고, 그 형식이
///   마침 <c>UpdateLayeredWindow(AC_SRC_ALPHA)</c> 가 요구하는 바로 그것이다.
///   그래서 D2D 로 그리면서 per-pixel alpha 를 함께 얻는다 — 변환 없이 한 번 복사한다.</para>
///
///   <para>주의: <b>픽셀과 위치를 갈라 둔다.</b> 고스트는 「한 번 굽고 여러 번 움직인다」이므로
///   <see cref="MoveTo"/> 는 <c>hdcSrc = 0</c> 으로 위치만 갱신한다 — 마우스가 움직일 때마다
///   표면 전체를 다시 밀지 않는다.</para>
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
  /// <summary>고스트에 그릴 내용. 캔버스는 <b>투명으로 비워진 뒤</b> 넘어온다.</summary>
  TGhostPaintProc = reference to procedure(AD2D: TD2DCanvas);

  /// <summary>레이어드 고스트 창.</summary>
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
    /// <summary>고스트를 만듭니다. 창은 첫 <see cref="Render"/> 때 실제로 생성됩니다.</summary>
    /// <param name="AOwnerHandle">소유 창. 이 창이 사라지면 고스트도 함께 사라집니다.
    ///   화면 전역 오버레이처럼 매일 창이 없으면 <c>0</c>.</param>
    constructor Create(AOwnerHandle: HWND);
    destructor Destroy; override;

    /// <summary>
    ///   <b>이미 있는 레이어드 창</b>에 얹은 고스트를 만듭니다 — 표면과 합성만 맡고
    ///   창은 건드리지 않습니다.
    /// </summary>
    /// <param name="AWnd">얹을 창. <c>WS_EX_LAYERED</c> 여야 합니다.</param>
    /// <returns>호출자가 소유하는 고스트. 해제해도 <b>창은 살아 있습니다</b>.</returns>
    /// <remarks>
    ///   <para>주의: 자기 <c>WndProc</c> 가 필요한 소유자(<c>TBalloonTip</c> 은 <c>WM_TIMER</c> 로
    ///   스스로 닫힌다)는 창을 계속 들고 있어야 하므로, 그때는 이쪽으로 <b>그리기만</b> 넘긴다.</para>
    ///
    ///   <para>주의: <b>생성자가 아니라 클래스 함수인 까닭</b> — 인자가 <c>HWND</c> 하나뿐이라
    ///   <see cref="Create"/> 와 서명이 같아지고, 그러면 C++ 에서 둘을 구분할 수 없다
    ///   (<c>W1029</c>). 이름으로 가른다.</para>
    /// </remarks>
    class function AttachTo(AWnd: HWND): TGhostWindow; static;

    /// <summary>표면을 지정 크기로 잡고 <c>ADrawProc</c> 이 그린 내용으로 갱신합니다.</summary>
    /// <param name="AWidth">표면 폭(px). 1 미만이면 아무 일도 하지 않습니다.</param>
    /// <param name="AHeight">표면 높이(px).</param>
    /// <param name="ADrawProc">그릴 코드. 캔버스는 투명으로 비워진 상태로 넘어옵니다.</param>
    /// <returns>그려서 화면에 반영했으면 <c>True</c>.</returns>
    /// <remarks>
    ///   주의: <b>매 마우스 이동마다 부르지 마십시오</b> — 표면을 새로 굽습니다.
    ///   내용이 그대로면 <see cref="MoveTo"/> 를 쓰십시오.
    /// </remarks>
    function  Render(AWidth, AHeight: Integer; const ADrawProc: TGhostPaintProc): Boolean;

    /// <summary>표면을 다시 굽지 않고 화면 위치만 옮깁니다.</summary>
    /// <param name="AScreenPt">고스트 왼쪽 위 모서리의 화면 좌표.</param>
    procedure MoveTo(const AScreenPt: TPoint);

    /// <summary>고스트를 보입니다(포커스를 빼앗지 않습니다).</summary>
    procedure Show;
    /// <summary>고스트를 z-order 최상단으로 올립니다(포커스를 빼앗지 않습니다).</summary>
    /// <remarks>주의: 창은 이미 <c>WS_EX_TOPMOST</c> 지만, 같은 최상위 무리 안에서 다른 창이
    ///   나중에 떠오르면 가릴 수 있다 — 드롭 가이드처럼 함께 뜨는 오버레이가 있으면 부른다.</remarks>
    procedure BringToFront;
    /// <summary>고스트를 감춥니다. 표면은 그대로 두므로 다시 <see cref="Show"/> 할 수 있습니다.</summary>
    procedure Hide;

    /// <summary>
    ///   전체 불투명도(0~255, 기본 255). per-pixel alpha <b>위에 곱해집니다</b> —
    ///   모양은 그대로 두고 전체를 옅게 만들 때 씁니다.
    /// </summary>
    property Opacity: Byte read FOpacity write SetOpacity;
    /// <summary>표면 높이(px). 아직 그린 적이 없으면 0.</summary>
    property Height: Integer read FHeight;
    /// <summary>표면 폭(px). 아직 그린 적이 없으면 0.</summary>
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
