/// <summary>
///   Toast notification. Shown as a slide-up stack at the bottom right of the screen.
///   For Delphi code: TToast.ShowInfo/Success/Warn/Error.
///   Script: global.toast (SCScript.ToastHost).
/// </summary>
unit Vcl.Toast;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ExtCtrls,
  Vcl.Direct2D,   // TD2DCanvas — needed in the interface section because it is the DrawImage parameter type
  Vcl.Themes;
{$ENDREGION}

type
  /// <summary>Classification that decides the border color and default glyph according to the notification
/// state.</summary>
  TToastKind = (
    tkInfo,
    tkSuccess,
    tkWarn,
    tkError
  );

  /// <summary>Screen corner the toast stack attaches to.</summary>
  TToastPosition = (
    tpBottomRight,
    tpBottomLeft,
    tpBottomCenter,
    tpTopRight,
    tpTopLeft,
    tpTopCenter
  );

  /// <summary>Display phase of a toast window (appear → stay → disappear).</summary>
  TToastPhase = (
    tphIn,
    tphShown,
    tphOut
  );

  TToast = class;

  /// <summary>
  ///   Content of one toast. Bundled into a record to stop <c>Show</c> overloads from multiplying every time a
  ///   field is added. Make it with <c>Create</c> and overwrite only the fields you need.
  /// </summary>
  TToastInfo = record
    /// <summary>Body. Wrapped to the width, and the height grows automatically.</summary>
    Text: string;

    /// <summary>Title shown in bold. If empty, only the body appears.</summary>
    Title: string;

    /// <summary>
    ///   Name in the SVG icon registry. If empty, the default glyph of the kind is used.
    ///   An unregistered name falls back to the default glyph (it does not silently become blank).
    /// </summary>
    IconName: string;

    /// <summary>
    ///   Picture to show on the left instead of the icon. Passed as a single string.
    /// </summary>
    /// <remarks>
    ///   <para>Accepted forms — <c>data:image/png;base64,iVBORw0...</c> (RFC 2397) or a local file path.
    ///   If set, it takes the place of <see cref="IconName"/> and is cropped to a square.</para>
    ///   <para>Warning: <c>http://</c> is not accepted — the component would have to take on network, timeouts and
    ///   caching. For a remote image, the app downloads it and passes it as <c>data:</c>.</para>
    ///   <para>It is decoded only once, when the toast is made (it is held as a pixel buffer so that the time-left
    ///   bar that runs every 30ms does not decode it again each time).</para>
    /// </remarks>
    Image: string;

    /// <summary>
    ///   Picture shown wide below the body (the large picture of Windows 11 notifications). Accepts the same forms
    ///   as <see cref="Image"/> (<c>data:</c> or a local file). It fits the body width keeping the ratio, and the
    ///   height does not exceed 180px.
    /// </summary>
    InlineImage: string;

    /// <summary>Address shown as a link below the body. Clicking opens it in the default browser. None if
/// empty.</summary>
    Url: string;

    /// <summary>Text shown instead of <see cref="Url"/>. If empty, the address is shown as is.</summary>
    UrlText: string;

    /// <summary>Text of the action link shown at the bottom right. No link if empty.</summary>
    ActionText: string;

    /// <summary>Runs when the link is clicked. The toast closes after it runs.</summary>
    OnAction: TProc;

    /// <summary>
    ///   Runs when the toast body (anywhere except the link and close button) is clicked. Closes after it runs.
    /// </summary>
    /// <remarks>Used for the "click to go to that screen" flow, as in system notifications.</remarks>
    OnClick: TProc;

    Kind: TToastKind;

    /// <summary>Display time (ms). 0 or less stays until the user clicks.</summary>
    DurationMs: Integer;

    /// <summary>Makes info filled with defaults (tkInfo, 3000ms).</summary>
    class function Create(const AText: string): TToastInfo; static;
  end;

  /// <summary>Draws one notification as a popup that does not steal focus, and handles the appear and disappear
/// animation.</summary>
  TToastWindow = class(TWinForm)
  private
    FInfo: TToastInfo;
    { Result of decoding Info.Image exactly once. Pure pixels not bound to a device, so each frame it is just uploaded
      with CreateBitmapFromBuffer and drawn (the same way as SVG icons). }
    FImageBuf: TArray<Cardinal>;
    FImageH: Integer;
    FImageW: Integer;
    FInlineBuf: TArray<Cardinal>;   // Decode result of Info.InlineImage
    FInlineH: Integer;
    FInlineW: Integer;
    FUrlRect: TRect;         // Hit area of the address link
    FUrlHot: Boolean;
    FActionRect: TRect;      // Link hit area (client coordinates). An empty rectangle if there is no link
    FActionHot: Boolean;
    FBaseLeft: Integer;      // Base position set by the stack (before applying the slide offset)
    FBaseTop: Integer;
    FCloseHot: Boolean;
    FCloseRect: TRect;       // Close (✕) hit area. An empty rectangle if not shown
    FElapsedMs: Integer;     // Elapsed since shown (does not grow while paused)
    FManager: TToast;
    FPaused: Boolean;
    FPhase: TToastPhase;
    FPPI: Integer;           // DPI of the monitor this toast is on
    FSlideFrom: Integer;     // Start offset of the appear slide (px, signed)
    FSlideOffset: Integer;   // Current offset
    FTimer: TTimer;

    procedure DoTick(Sender: TObject);
    /// <summary>
    ///   Draws the decoded picture into <paramref name="ADest"/>, center cropped (cover).
    ///   Fills the short side keeping the ratio and cuts off the overflowing side — so that it does not look
    ///   stretched.
    /// </summary>
    procedure DrawImage(AD2D: TD2DCanvas; const ADest: TRect);
    /// <summary>Draws a pixel buffer center cropped (cover) into the box.</summary>
    procedure DrawBuffer(AD2D: TD2DCanvas; const ABuf: TArray<Cardinal>; AW, AH: Integer; const ADest: TRect);
    /// <summary>Height of the large picture below the body — keeps the ratio to the width with an upper limit.
/// Measuring and drawing use the same value.</summary>
    function  InlineImageHeight(AWidth: Integer): Integer;
    /// <summary>Text to show on the address link.</summary>
    function  UrlCaption: string;
    /// <summary>
    ///   Side of the left area (96 DPI logical value). The picture size if there is a picture, otherwise the icon
    ///   size.
    ///   Warning: the left padding of the body and the minimum height must see the same value, so the calculation
    ///   is kept here alone.
    /// </summary>
    function  IconSlot: Integer;
    /// <summary>Converts a 96 DPI logical value to the scale of the monitor this toast is on.</summary>
    /// <remarks>
    ///   Warning: this window derives from <c>TWinForm</c>, so it does not inherit <c>TCustomForm.Sc</c>.
    ///   Only the name follows the platform convention; the calculation is left to the global <see cref="ScaleToPPI"/>.
    ///   Warning: <c>FPPI</c> is the DPI of the monitor this toast appeared on — not the form's CurrentPPI.
    /// </remarks>
    function  Sc(AValue: Integer): Integer;
    procedure ResolveColors(out ABg, ABorder, AText: TColor; out AGlyph: string);
    procedure StartFadeOut;
    procedure UpdateHeight;
    /// <summary>Rounded corners — a layered popup, so it has to be cut with a window region.</summary>
    procedure UpdateRegion;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure WMMouseDown(var AMsg: TMessage); message WM_LBUTTONDOWN;
    procedure WMMouseMove(var AMsg: TWMMouseMove); message WM_MOUSEMOVE;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure Paint; override;
  public
    /// <summary>Creates a transparent popup window fitting the notification content and starts the appear animation
/// timer.</summary>
    constructor CreateToast(AOwner: TComponent; const AInfo: TToastInfo);
    destructor Destroy; override;

    /// <summary>Remembers the base position set by the stack and places it with the current slide offset
/// added.</summary>
    /// <param name="ALeft">Base left (screen coordinates).</param>
    /// <param name="ATop">Base top (screen coordinates).</param>
    procedure SetBasePos(ALeft, ATop: Integer);

    /// <summary>Gives focus only when it can: silently passes if it cannot receive it.</summary>
    /// <remarks>
    ///   Warning: VCL <c>SetFocus</c> throws <c>EInvalidOperation</c> when hidden or disabled.
    ///   Focus is a convenience, so failure has no reason to be an exception.
    /// </remarks>
    procedure SetFocus; override;

    /// <summary>Notification kind that decides the border color and default glyph of this window.</summary>
    property ToastKind: TToastKind read FInfo.Kind;
  end;

  /// <summary>Manages the app-wide toast display settings and the notification stack on screen.</summary>
  TToast = class(TInterfacedObject, IThemeObserver)
  strict private
    class var FInstance: TToast;
    class var FCornerRadius: Integer;
    class var FMaxVisible: Integer;
    class var FPauseOnHover: Boolean;
    class var FPosition: TToastPosition;
    class var FScreenMargin: Integer;
    class var FShowCloseButton: Boolean;
    class var FShowProgress: Boolean;
    class var FSlideDistance: Integer;
    class var FSpacing: Integer;
    class var FToastWidth: Integer;

    class constructor Create;
    class destructor Destroy;
  private
    FWindows: TList<TToastWindow>;
    procedure NotifyWindowDestroyed(AWindow: TToastWindow);
    procedure OnToastClose(Sender: TObject; var Action: TCloseAction);
    procedure RelayoutStack;
    { IThemeObserver — a singleton, so ref-counting is suppressed }
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
    procedure ThemeChanged;
  public
    /// <summary>Creates the notification window list and registers to receive theme change notifications.</summary>
    constructor CreateInstance;
    destructor Destroy; override;

    /// <summary>Closes all managed toast windows.</summary>
    class procedure ClearAll;

    { ---- Global display settings ----
      A toast is a class API, not a component, so the settings are exposed as class properties too.
      All are 96 DPI logical values, converted to the monitor scale when shown. }

    /// <summary>Screen corner the stack attaches to. Default bottom right.</summary>
    class property Position: TToastPosition read FPosition write FPosition;
    /// <summary>Toast width (96 DPI logical px). Default 340.</summary>
    class property ToastWidth: Integer read FToastWidth write FToastWidth;
    /// <summary>Margin from the screen edge (96 DPI logical px). Default 12.</summary>
    class property ScreenMargin: Integer read FScreenMargin write FScreenMargin;
    /// <summary>Gap between toasts (96 DPI logical px). Default 8.</summary>
    class property Spacing: Integer read FSpacing write FSpacing;
    /// <summary>
    ///   Maximum number visible at once. Beyond it, the oldest are closed first. 0 means unlimited.
    /// </summary>
    class property MaxVisible: Integer read FMaxVisible write FMaxVisible;
    /// <summary>Corner radius (96 DPI logical px). 0 gives a sharp rectangle. Default 8.</summary>
    class property CornerRadius: Integer read FCornerRadius write FCornerRadius;
    /// <summary>Show the close (✕) button at the top right. Default True.</summary>
    class property ShowCloseButton: Boolean read FShowCloseButton write FShowCloseButton;
    /// <summary>Show the time left as a bar at the bottom. Default False (the look of Windows 11 notifications). Not
/// shown for toasts without a time limit.</summary>
    class property ShowProgress: Boolean read FShowProgress write FShowProgress;
    /// <summary>Hovering the mouse pauses the time left. Default True.</summary>
    class property PauseOnHover: Boolean read FPauseOnHover write FPauseOnHover;
    /// <summary>Distance it slides in from outside the stack when appearing (96 DPI logical px). 0 means fade
/// only.</summary>
    class property SlideDistance: Integer read FSlideDistance write FSlideDistance;

    /// <summary>
    ///   Shows a toast including a title, icon and action link.
    /// </summary>
    class procedure Show(const AInfo: TToastInfo); overload;
    /// <summary>Shows a body-only toast. By default an information notification with a display time of
/// 3000ms.</summary>
    class procedure Show(const AText: string; AKind: TToastKind = tkInfo; ADurationMs: Integer = 3000); overload;

    /// <summary>
    ///   Shows a toast with a clickable link at the bottom right of the body.
    ///   (For actions that follow straight from a notification, such as "undo" or "open folder".)
    /// </summary>
    /// <param name="AOnAction">Runs when the link is clicked. The toast closes after it runs.</param>
    class procedure ShowAction(const AText, AActionText: string; AOnAction: TProc;
      AKind: TToastKind = tkInfo; ADurationMs: Integer = 6000);
    /// <summary>Shows a body toast that reports an error. The default display time is 5000ms.</summary>
    class procedure ShowError(const AText: string; ADurationMs: Integer = 5000);
    /// <summary>Shows a body toast with general information. The default display time is 3000ms.</summary>
    class procedure ShowInfo(const AText: string; ADurationMs: Integer = 3000);
    /// <summary>Shows a body toast that reports success. The default display time is 3000ms.</summary>
    class procedure ShowSuccess(const AText: string; ADurationMs: Integer = 3000);
    /// <summary>Shows a body toast with a warning. The default display time is 4000ms.</summary>
    class procedure ShowWarn(const AText: string; ADurationMs: Integer = 4000);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.DialogOwner,
  Winapi.ShellAPI,
  Vcl.Controls,
  Vcl.Style,
  Vcl.Svg,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

{ 전부 96DPI 기준 논리값 — 표시할 때 모니터 배율로 환산한다(TToastWindow.Sc). }
const
  TOAST_HEIGHT   = 60;   // 최소 높이. 본문이 길면 UpdateHeight 가 늘린다
  TOAST_ICON     = 20;   // SVG 아이콘 한 변
  TOAST_INLINE_MAX = 180; // 본문 아래 큰 그림의 최대 높이
  TOAST_IMAGE    = 40;   // Info.Image 그림 한 변(아이콘보다 크게 — 로고·썸네일이 보여야 한다)
  TOAST_PADDING  = 14;
  TOAST_CLOSE    = 16;   // 닫기(✕) 버튼 한 변
  TOAST_PROGRESS = 3;    // 남은 시간 띠 두께
  TICK_INTERVAL  = 30;   // 애니·경과 타이머 주기(ms)
  FADE_STEP      = 25;
  MAX_ALPHA      = 240;

{ TToastWindow }

{$REGION 'TToastWindow'}
class function TToastInfo.Create(const AText: string): TToastInfo;
begin
  Result := Default(TToastInfo);
  Result.Text := AText;
  Result.Kind := tkInfo;
  Result.DurationMs := 3000;
end;

constructor TToastWindow.CreateToast(AOwner: TComponent; const AInfo: TToastInfo);
begin
  CreateNew(AOwner);
  FInfo := AInfo;

  { 주의: 그림은 여기서 한 번만 푼다 — 남은시간 띠가 30ms 마다 전체를 다시 그리므로,
    페인트에서 풀면 초당 서른 번 PNG 를 디코드하게 된다. 실패하면 조용히 그림 없이
    간다(아이콘 폴백) — 알림 하나 때문에 예외를 올리지 않는다. }
  if FInfo.Image <> '' then
  begin
    var LBytes: TBytes;
    if LoadImageSource(FInfo.Image, LBytes) then
    begin
      DecodeImageToBuffer(LBytes, FImageW, FImageH, FImageBuf);
    end;
  end;

  if FInfo.InlineImage <> '' then
  begin
    var LBytes: TBytes;
    if LoadImageSource(FInfo.InlineImage, LBytes) then
    begin
      DecodeImageToBuffer(LBytes, FInlineW, FInlineH, FInlineBuf);
    end;
  end;

  BorderStyle := bsNone;
  FormStyle := fsStayOnTop;
  Position := poDesigned;

  { 주의: 남은 시간 띠(DoTick, TICK_INTERVAL=30ms)가 표시 내내 전체 창을 Invalidate 한다.
    DoubleBuffered 가 없으면 매 틱마다 WM_ERASEBKGND 가 배경색으로 화면을 직접 지운 뒤
    WM_PAINT 가 그 위에 다시 그려 — 지움과 그림이 각각 화면에 노출되어 33Hz 로 번쩍인다.
    DoubleBuffered 를 켜면 두 단계가 오프스크린에서 합성된 뒤 한 번에만 화면에 올라간다
    (Vcl.Busy 와 동일 관용구). }
  DoubleBuffered := True;
  AlphaBlend := True;
  AlphaBlendValue := 0;

  { 스택이 붙는 모서리의 모니터 배율을 먼저 잡는다 — 폭·높이 계산이 전부 이 값에 걸린다.
    창이 아직 위치를 못 받았으므로 작업 영역 기준으로 고른다. }
  FPPI := 96;
  var LMon := Screen.MonitorFromPoint(Screen.WorkAreaRect.CenterPoint);
  if LMon <> nil then
  begin
    FPPI := LMon.PixelsPerInch;
  end;

  Width := Sc(TToast.ToastWidth);
  Height := Sc(TOAST_HEIGHT);

  FPhase := tphIn;
  UpdateHeight;

  { 등장 슬라이드 — 스택이 붙은 모서리 <b>바깥쪽</b>에서 밀려 들어온다. }
  FSlideFrom := Sc(TToast.SlideDistance);
  if TToast.Position in [tpTopRight, tpTopLeft, tpTopCenter] then
  begin
    FSlideFrom := -FSlideFrom;
  end;

  FSlideOffset := FSlideFrom;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := TICK_INTERVAL;
  FTimer.OnTimer := DoTick;
  FTimer.Enabled := True;
end;

function TToastWindow.Sc(AValue: Integer): Integer;
begin
  Result := ScaleToPPI(AValue, FPPI);
end;

function TToastWindow.IconSlot: Integer;
begin
  if FImageBuf <> nil then
  begin
    Result := TOAST_IMAGE;
    Exit;
  end;

  Result := TOAST_ICON;
end;

procedure TToastWindow.DrawBuffer(AD2D: TD2DCanvas; const ABuf: TArray<Cardinal>; AW, AH: Integer; const ADest: TRect);
begin
  if (ABuf = nil) or (AW <= 0) or (AH <= 0) then
  begin
    Exit;
  end;

  var LBitmap := AD2D.CreateBitmapFromBuffer(PCardinal(ABuf), AW, AH);
  if LBitmap = nil then
  begin
    Exit;
  end;

  { cover — 짧은 변을 칸에 맞추면 긴 변이 넘친다. 넘치는 만큼 좌우(또는 위아래)를
    같은 양씩 밖으로 밀어 두고, 칸으로 잘라 낸다. 늘려 채우면 얼굴·로고가 찌그러진다. }
  var LScale := System.Math.Max(ADest.Width / AW, ADest.Height / AH);
  var LW := Round(AW * LScale);
  var LH := Round(AH * LScale);
  var LX := ADest.Left + (ADest.Width - LW) div 2;
  var LY := ADest.Top + (ADest.Height - LH) div 2;

  AD2D.PushClip(ADest);
  try
    AD2D.DrawBitmap(LBitmap, Rect(LX, LY, LX + LW, LY + LH));
  finally
    AD2D.PopClip;
  end;
end;

procedure TToastWindow.DrawImage(AD2D: TD2DCanvas; const ADest: TRect);
begin
  DrawBuffer(AD2D, FImageBuf, FImageW, FImageH, ADest);
end;

function TToastWindow.InlineImageHeight(AWidth: Integer): Integer;
begin
  Result := 0;
  if (FInlineBuf = nil) or (FInlineW <= 0) or (FInlineH <= 0) or (AWidth <= 0) then
  begin
    Exit;
  end;

  Result := System.Math.Min(MulDiv(AWidth, FInlineH, FInlineW), Sc(TOAST_INLINE_MAX));
end;

function TToastWindow.UrlCaption: string;
begin
  Result := FInfo.UrlText;
  if Result = '' then
  begin
    Result := FInfo.Url;
  end;
end;

procedure TToastWindow.SetBasePos(ALeft, ATop: Integer);
begin
  FBaseLeft := ALeft;
  FBaseTop := ATop;
  SetBounds(FBaseLeft, FBaseTop + FSlideOffset, Width, Height);
end;

procedure TToastWindow.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TToastWindow.UpdateRegion;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRadius := Sc(TToast.CornerRadius);
  if LRadius <= 0 then
  begin
    SetWindowRgn(Handle, 0, True);
    Exit;
  end;

  { 주의: 레이어드 팝업은 배경을 둥글게 <b>그려도</b> 모서리 밖이 그대로 남는다 — 창 영역 자체를
    잘라야 한다. +1 은 CreateRoundRectRgn 이 우/하 경계를 배타적으로 보기 때문. }
  var LRgn := CreateRoundRectRgn(0, 0, Width + 1, Height + 1, LRadius * 2, LRadius * 2);
  SetWindowRgn(Handle, LRgn, True);   { 영역 소유권은 OS 로 넘어간다 — DeleteObject 금지 }
end;

destructor TToastWindow.Destroy;
begin
  if FTimer <> nil then
  begin
    FTimer.Enabled := False;
  end;

  { 매니저의 추적 리스트에서 자신을 제거 — 실제 해제 시점에만 참조 정리. }
  if FManager <> nil then
    FManager.NotifyWindowDestroyed(Self);
  { Toast 는 WS_POPUP + WndParent=0 의 독립 윈도우. finalization 단계엔 OS 가
    이미 자동 destroy 했을 수 있음 (process 종료 phase). inherited Destroy 가
    DestroyWindow(이미 무효 HWND) → ERROR_ACCESS_DENIED → RaiseLastOSError.
    이게 종료시 RTE 217 의 first-cause. try/except 로 swallow. }
  try
    inherited;
  except
  end;
end;

procedure TToastWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.ExStyle := AParams.ExStyle or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
  AParams.WndParent := 0;
end;

procedure TToastWindow.StartFadeOut;
begin
  FPhase := tphOut;
  if FTimer <> nil then
  begin
    FTimer.Enabled := True;
  end;
end;

{ 한 타이머가 등장 애니·경과 시간·퇴장 애니를 모두 돌린다 — 경과를 틱으로 세야 남은 시간을
  알 수 있어 진행 띠와 일시정지가 가능하다. }
procedure TToastWindow.DoTick(Sender: TObject);
begin
  case FPhase of
    tphIn:
      begin
        var LAlpha := AlphaBlendValue + FADE_STEP;
        if LAlpha >= MAX_ALPHA then
        begin
          LAlpha := MAX_ALPHA;
          FPhase := tphShown;
        end;

        AlphaBlendValue := LAlpha;

        { 알파 진행에 슬라이드를 맞물린다 — 두 값이 따로 놀면 어긋나 보인다. }
        if FSlideFrom <> 0 then
        begin
          FSlideOffset := Round(FSlideFrom * (1 - LAlpha / MAX_ALPHA));
          SetBounds(FBaseLeft, FBaseTop + FSlideOffset, Width, Height);
        end;
      end;

    tphShown:
      begin
        if FInfo.DurationMs <= 0 then
        begin
          Exit;   { 무기한 — 사용자가 닫을 때까지 남는다 }
        end;

        if FPaused then
        begin
          Exit;
        end;

        Inc(FElapsedMs, TICK_INTERVAL);
        if FElapsedMs >= FInfo.DurationMs then
        begin
          StartFadeOut;
          Exit;
        end;

        if TToast.ShowProgress then
        begin
          Invalidate;   { 남은 시간 띠 갱신 }
        end;
      end;

    tphOut:
      begin
        var LAlpha := AlphaBlendValue - FADE_STEP;
        if LAlpha <= 0 then
        begin
          FTimer.Enabled := False;
          Close;
          Exit;
        end;

        AlphaBlendValue := LAlpha;
      end;
  end;
end;

procedure TToastWindow.WMMouseDown(var AMsg: TMessage);
begin
  var LPt := ScreenToClient(Mouse.CursorPos);

  { 링크·본문 동작을 먼저 판정한다 — 닫기 버튼을 눌렀다면 어느 동작도 실행하지 않는다. }
  var LOnClose := not FCloseRect.IsEmpty and FCloseRect.Contains(LPt);
  var LAction := FInfo.OnAction;
  var LOnAction := Assigned(LAction) and not FActionRect.IsEmpty and FActionRect.Contains(LPt);
  var LOnUrl := (FInfo.Url <> '') and not FUrlRect.IsEmpty and FUrlRect.Contains(LPt);
  var LUrl := FInfo.Url;

  StartFadeOut;

  if LOnClose then
  begin
    Exit;
  end;

  if LOnAction then
  begin
    LAction();
    Exit;
  end;

  if LOnUrl then
  begin
    ShellExecute(OwnerForDialog, 'open', PChar(LUrl), nil, nil, SW_SHOWNORMAL);
    Exit;
  end;

  if Assigned(FInfo.OnClick) then
  begin
    FInfo.OnClick();
  end;
end;

procedure TToastWindow.WMMouseMove(var AMsg: TWMMouseMove);
begin
  inherited;

  var LPt := Point(AMsg.XPos, AMsg.YPos);

  var LActionHot := not FActionRect.IsEmpty and FActionRect.Contains(LPt);
  var LCloseHot := not FCloseRect.IsEmpty and FCloseRect.Contains(LPt);
  var LUrlHot := not FUrlRect.IsEmpty and FUrlRect.Contains(LPt);

  if (LActionHot <> FActionHot) or (LCloseHot <> FCloseHot) or (LUrlHot <> FUrlHot) then
  begin
    FActionHot := LActionHot;
    FCloseHot := LCloseHot;
    FUrlHot := LUrlHot;
    Invalidate;
  end;
end;

procedure TToastWindow.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  { 읽는 중에 사라지지 않도록 남은 시간을 멈춘다(시스템 알림과 같은 동작). }
  if TToast.PauseOnHover and (FPhase = tphShown) then
  begin
    FPaused := True;
    Invalidate;
  end;
end;

procedure TToastWindow.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  FPaused := False;

  if FActionHot or FCloseHot then
  begin
    FActionHot := False;
    FCloseHot := False;
  end;

  Invalidate;
end;

{ 종류별 색·기본 글리프를 한 곳에서 정한다.
  주의: 색은 테마 토큰(status.*)에서 가져온다 — 하드코딩하면 <b>다크 테마에서 흰 상자</b>가 뜬다. }
procedure TToastWindow.ResolveColors(out ABg, ABorder, AText: TColor; out AGlyph: string);
begin
  { 본문(부분 없음) — 타입 단위 캐스케이드 조회. Paint 마다 1회만 호출되므로(항목 루프 아님)
    핫패스 부담 없이 바로 써도 된다. }
  var LBaseStyle := TStyleManager.Instance.Resolve(TToastWindow, '', ssNormal, nil, 0, '');
  ResolveStyleColor(LBaseStyle.Bg, Theme('surface'), ABg);
  ResolveStyleColor(LBaseStyle.Fg, Theme('text'), AText);

  { 종류별 색 띠 — 버튼 variant(§7.1)와 같은 관용구: 종류 이름 자체를 부분(part)으로 써서
    한 겹 더 조회한다. }
  case FInfo.Kind of
    tkSuccess:
      begin
        ResolveStyleColor(TStyleManager.Instance.Resolve(TToastWindow, '', ssNormal, nil, 0, 'success').BorderColor,
          Theme('status.success'), ABorder);
        AGlyph := string(#$2713);
      end;

    tkWarn:
      begin
        ResolveStyleColor(TStyleManager.Instance.Resolve(TToastWindow, '', ssNormal, nil, 0, 'warning').BorderColor,
          Theme('status.warning'), ABorder);
        AGlyph := '!';
      end;

    tkError:
      begin
        ResolveStyleColor(TStyleManager.Instance.Resolve(TToastWindow, '', ssNormal, nil, 0, 'danger').BorderColor,
          Theme('status.danger'), ABorder);
        AGlyph := string(#$2715);
      end;

    else  // tkInfo
      begin
        ResolveStyleColor(TStyleManager.Instance.Resolve(TToastWindow, '', ssNormal, nil, 0, 'info').BorderColor,
          Theme('accent'), ABorder);
        AGlyph := 'i';
      end;
  end;
end;

{ 본문 길이에 맞춰 높이를 늘린다 — 고정 60px 이면 두 줄만 되어도 잘려 읽히지 않았다. }
procedure TToastWindow.UpdateHeight;
begin
  var LD2D := TD2DCanvas.Create;
  LD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
  try
    if not LD2D.BeginDraw(Canvas, ClientRect) then
    begin
      Exit;
    end;

    try
      var LTextLeft := Sc(TOAST_PADDING + IconSlot + 10);
      var LRightPad := Sc(TOAST_PADDING);
      if TToast.ShowCloseButton then
      begin
        Inc(LRightPad, Sc(TOAST_CLOSE + 6));   { 닫기 버튼 자리만큼 본문을 좁힌다 }
      end;

      var LTextW := Width - LTextLeft - LRightPad;
      var LH := Sc(TOAST_PADDING) * 2;

      if FInfo.Title <> '' then
      begin
        LD2D.SetFont('Segoe UI', 10, True);
        Inc(LH, LD2D.TextHeightForWidth(FInfo.Title, LTextW) + Sc(4));
      end;

      LD2D.SetFont('Segoe UI', 10);
      Inc(LH, LD2D.TextHeightForWidth(FInfo.Text, LTextW));

      if FInfo.Url <> '' then
      begin
        Inc(LH, LD2D.TextHeight('Ag') + Sc(4));
      end;

      var LInlineH := InlineImageHeight(LTextW);
      if LInlineH > 0 then
      begin
        Inc(LH, LInlineH + Sc(8));
      end;

      if FInfo.ActionText <> '' then
      begin
        Inc(LH, LD2D.TextHeight('Ag') + Sc(6));
      end;

      { 그림이 아이콘보다 크므로 본문이 짧아도 그림이 잘리지 않을 만큼은 확보한다. }
      LH := System.Math.Max(LH, Sc(TOAST_PADDING) * 2 + Sc(IconSlot));

      Height := System.Math.Max(Sc(TOAST_HEIGHT), LH);
      UpdateRegion;
    finally
      LD2D.EndDraw;
    end;
  finally
    LD2D.Free;
  end;
end;

procedure TToastWindow.Paint;
var
  LBgColor, LBorderColor, LTextColor: TColor;
  LGlyph: string;
  LRect: TRect;
  LD2D: TD2DCanvas;
begin
  ResolveColors(LBgColor, LBorderColor, LTextColor, LGlyph);

  LRect := ClientRect;
  LD2D := TD2DCanvas.Create;
  LD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
  try
    if not LD2D.BeginDraw(Canvas, LRect) then
    begin
      Exit;
    end;

    { Windows 11 알림 모양 — 배경 + 중립색 1px 테두리. 종류는 아이콘 색으로만 알린다.
      주의: 왼쪽 색 띠·종류색 테두리를 쓰지 않는다. 모서리는 창 영역(UpdateRegion)이 이미 잘라 놨다. }
    var LFrameColor: TColor;
    ResolveStyleColor(TStyleManager.Instance.Resolve(TToastWindow, '', ssNormal, nil, 0, '').BorderColor,
      Theme('border'), LFrameColor);
    var LRadius := Sc(TToast.CornerRadius);
    if LRadius > 0 then
    begin
      LD2D.FillRoundRect(LRect, LRadius, LBgColor);
      LD2D.DrawRoundRectOutline(LRect, LRadius, LFrameColor);
    end
    else
    begin
      LD2D.FillRect(LRect, LBgColor);
      LD2D.DrawRect(LRect, LFrameColor);
    end;

    var LIconX := Sc(TOAST_PADDING);
    var LIconY := Sc(TOAST_PADDING);

    { 그림 → 아이콘 → 기본 글리프 순으로 왼쪽 자리를 채운다.
      주의: 없는 아이콘 이름을 조용히 빈칸으로 두지 않는다. }
    if FImageBuf <> nil then
    begin
      DrawImage(LD2D, Rect(LIconX, LIconY, LIconX + Sc(TOAST_IMAGE), LIconY + Sc(TOAST_IMAGE)));
    end
    else
    if (FInfo.IconName <> '') and TSvgIconRegistry.Contains(FInfo.IconName) then
    begin
      TSvgIconRegistry.Draw(FInfo.IconName, LD2D, LIconX, LIconY, Sc(TOAST_ICON), LBorderColor);
    end
    else
    begin
      { 종류 아이콘 — 종류색 원 안에 흰 기호(Windows 11 상태 아이콘과 같은 꼴). }
      var LSize := Sc(TOAST_ICON);
      LD2D.FillCircle(LIconX + LSize div 2, LIconY + LSize div 2, LSize div 2, LBorderColor);
      LD2D.SetFont('Segoe UI', 9, True);
      LD2D.DrawTextRect(Rect(LIconX, LIconY, LIconX + LSize, LIconY + LSize), LGlyph, taCenter, clWhite, 1.0, 0, False);
    end;

    var LTextLeft := Sc(TOAST_PADDING + IconSlot + 10);
    var LTextRight := LRect.Right - Sc(TOAST_PADDING);
    var LY := Sc(TOAST_PADDING);

    { 닫기(✕) — 우상단. 본문은 아래에서 이 폭만큼 좁혀 그린다(UpdateHeight 와 같은 계산). }
    FCloseRect := Default(TRect);
    if TToast.ShowCloseButton then
    begin
      var LCloseSize := Sc(TOAST_CLOSE);
      FCloseRect := Rect(LRect.Right - Sc(TOAST_PADDING) - LCloseSize, Sc(TOAST_PADDING) - Sc(2),
        LRect.Right - Sc(TOAST_PADDING), Sc(TOAST_PADDING) - Sc(2) + LCloseSize);

      if FCloseHot then
      begin
        LD2D.FillRoundRect(FCloseRect, Sc(3), LTextColor, 0.08);
      end;

      LD2D.DrawClose(FCloseRect.CenterPoint.X, FCloseRect.CenterPoint.Y,
        Sc(5), LTextColor, 0.75, 1.2);

      Dec(LTextRight, LCloseSize + Sc(6));
    end;

    if FInfo.Title <> '' then
    begin
      LD2D.SetFont('Segoe UI', 10, True);
      var LTitleH := LD2D.TextHeightForWidth(FInfo.Title, LTextRight - LTextLeft);
      LD2D.DrawTextRect(Rect(LTextLeft, LY, LTextRight, LY + LTitleH),
        FInfo.Title, taLeftJustify, LTextColor, 1.0, 0, False);
      // 주의: 높이 계산(UpdateHeight)이 Sc(4)·Sc(6) 으로 잰다 — 그리기도 같아야 링크가 아래로 잘리지 않는다.
      Inc(LY, LTitleH + Sc(4));
    end;

    LD2D.SetFont('Segoe UI', 10);
    var LBodyH := LD2D.TextHeightForWidth(FInfo.Text, LTextRight - LTextLeft);
    LD2D.DrawTextRect(Rect(LTextLeft, LY, LTextRight, LY + LBodyH),
      FInfo.Text, taLeftJustify, LTextColor, 1.0, 0, False);
    Inc(LY, LBodyH);

    { 주소 링크 — 본문 바로 아래, 한 줄(넘치면 말줄임). 누르면 브라우저로 연다. }
    FUrlRect := Default(TRect);
    if FInfo.Url <> '' then
    begin
      var LUrlH := LD2D.TextHeight('Ag');
      Inc(LY, Sc(4));
      var LUrlW := System.Math.Min(LD2D.TextWidth(UrlCaption), LTextRight - LTextLeft);
      FUrlRect := Rect(LTextLeft, LY, LTextLeft + LUrlW, LY + LUrlH);
      var LUrlFg: TColor;
      ResolveStyleColor(TStyleManager.Instance.Resolve(TToastWindow, '', ssNormal, nil, 0, 'action').Fg,
        Theme('accent'), LUrlFg);
      LD2D.DrawTextRect(FUrlRect, UrlCaption, taLeftJustify, LUrlFg, 1.0, 0, True);
      if FUrlHot then
      begin
        LD2D.DrawHLine(FUrlRect.Left, FUrlRect.Right, FUrlRect.Bottom - 1, LUrlFg);
      end;

      Inc(LY, LUrlH);
    end;

    { 큰 그림 — 본문 폭에 맞춰 비율 유지(상한을 넘으면 가운데를 잘라 낸다). }
    var LInlineH := InlineImageHeight(LTextRight - LTextLeft);
    if LInlineH > 0 then
    begin
      Inc(LY, Sc(8));
      var LDest := Rect(LTextLeft, LY, LTextRight, LY + LInlineH);
      LD2D.PushClip(LDest);
      try
        DrawBuffer(LD2D, FInlineBuf, FInlineW, FInlineH, LDest);
      finally
        LD2D.PopClip;
      end;

      Inc(LY, LInlineH);
    end;

    { 동작 링크 — 오른쪽 아래. 히트 영역을 필드에 남겨 클릭 판정과 그리기가 어긋나지 않게 한다. }
    FActionRect := Default(TRect);
    if FInfo.ActionText <> '' then
    begin
      var LLinkW := LD2D.TextWidth(FInfo.ActionText);
      var LLinkH := LD2D.TextHeight('Ag');
      FActionRect := Rect(LTextRight - LLinkW, LY + Sc(6), LTextRight, LY + Sc(6) + LLinkH);

      var LActionFg: TColor;
      ResolveStyleColor(TStyleManager.Instance.Resolve(TToastWindow, '', ssNormal, nil, 0, 'action').Fg,
        Theme('accent'), LActionFg);
      LD2D.DrawTextRect(FActionRect, FInfo.ActionText, taLeftJustify, LActionFg, 1.0, 0, False);

      { 호버 시에만 밑줄 — 항상 그으면 본문과 시끄럽다. }
      if FActionHot then
      begin
        LD2D.DrawHLine(FActionRect.Left, FActionRect.Right, FActionRect.Bottom - 1, LActionFg);
      end;
    end;

    { 남은 시간 띠 — 하단에서 왼쪽으로 줄어든다. 일시정지(마우스 오버) 중에는 옅게 그려
      "멈춰 있다"는 것을 보인다. 무기한 토스트에는 나오지 않는다. }
    if TToast.ShowProgress and (FInfo.DurationMs > 0) then
    begin
      var LRemain := 1 - FElapsedMs / FInfo.DurationMs;
      if LRemain < 0 then
      begin
        LRemain := 0;
      end;

      var LBarH := Sc(TOAST_PROGRESS);
      var LBarW := Round((LRect.Width - LRadius * 2) * LRemain);
      if LBarW > 0 then
      begin
        var LAlpha: Single := 1.0;
        if FPaused then
        begin
          LAlpha := 0.4;
        end;

        LD2D.FillRect(Rect(LRect.Left + LRadius, LRect.Bottom - LBarH,
          LRect.Left + LRadius + LBarW, LRect.Bottom), LBorderColor, LAlpha);
      end;
    end;

    LD2D.EndDraw;
  finally
    LD2D.Free;
  end;
end;

{ TToast }

{$ENDREGION}

{$REGION 'TToast'}
class constructor TToast.Create;
begin
  FInstance := nil;

  { 기본값: 우하단·340px·여백 12·간격 8. }
  FCornerRadius := 8;
  FMaxVisible := 5;
  FPauseOnHover := True;
  FPosition := tpBottomRight;
  FScreenMargin := 12;
  FShowCloseButton := True;
  FShowProgress := False;   // Windows 11 알림에는 남은 시간 띠가 없다
  FSlideDistance := 24;
  FSpacing := 8;
  FToastWidth := 340;
end;

class destructor TToast.Destroy;
begin
  { finalization 단계엔 toast window 의 HWND 가 이미 OS 자동 destroy 됐을 수도.
    각 LW.Free 가 DestroyWindow ACCESS_DENIED → cascade 217. swallow. }
  try
    FreeAndNil(FInstance);
  except
  end;
end;

constructor TToast.CreateInstance;
begin
  inherited Create;
  FWindows := TList<TToastWindow>.Create;
  RegisterThemeObserver(Self);
end;

destructor TToast.Destroy;
var
  LSnapshot: TArray<TToastWindow>;
begin
  { 주의: 소멸자다 — 여기서 예외가 새면 남은 정리가 통째로 건너뛰어진다.
    테마 옵저버 해제 실패는 그 자체로 할 수 있는 일이 없으므로 의도적으로 삼킨다. }
  try
    UnregisterThemeObserver(Self);
  except
    { 의도적 무시 — 위 주석 참조 }
  end;

  { caFree 로 예약됐지만 CM_RELEASE 가 디스패치되기 전 종료된 toast 윈도우를
    강제 해제한다. LW.Free → TToastWindow.Destroy 가 NotifyWindowDestroyed 로
    FWindows 를 수정하므로, 스냅샷을 떠서 순회하고 FWindows 는 먼저 nil 화한다. }
  if FWindows <> nil then
  begin
    LSnapshot := FWindows.ToArray;
    var LList := FWindows;
    FWindows := nil;
    { 각 LW.Free 가 invalid HWND DestroyWindow 로 raise 가능 — 독립 try/except.
      한 window 의 실패가 다음 free 막지 않음. }
    for var LW in LSnapshot do
    begin
      try
        LW.Free;
      except
        { 의도적 무시 — 위 주석대로 한 창의 실패가 다음 창 해제를 막지 않아야 한다. }
      end;
    end;

    try
      LList.Free;
    except
      { 의도적 무시 — 소멸 경로다. }
    end;
  end;


  inherited;
end;

procedure TToast.ThemeChanged;
begin
  if FWindows = nil then
    Exit;

  for var LW in FWindows do
    if LW.HandleAllocated then
      LW.Invalidate;
end;

function TToast._AddRef: Integer;
begin
  Result := -1;
end;

function TToast._Release: Integer;
begin
  Result := -1;
end;

procedure TToast.NotifyWindowDestroyed(AWindow: TToastWindow);
begin
  { 윈도우가 실제로 해제되는 시점에만 추적 참조를 제거한다. caFree 로 예약된
    CM_RELEASE 가 디스패치되기 전 앱이 종료돼도 destructor 가 FWindows 에
    남은 윈도우를 강제 해제할 수 있도록 한다. }
  if FWindows <> nil then
  begin
    FWindows.Remove(AWindow);

    { 주의: 닫는 순간의 재배치(OnToastClose)는 닫히는 창이 아직 목록에 있어 그 자리를 비워 둔 채 끝난다.
      창이 실제로 빠진 지금 다시 쌓아야 위의 토스트가 내려온다. }
    RelayoutStack;
  end;
end;

procedure TToast.OnToastClose(Sender: TObject; var Action: TCloseAction);
begin
  { FWindows 에서 즉시 제거하지 않는다 — 윈도우는 caFree 로 나중에 해제되며
    그 시점에 NotifyWindowDestroyed 가 추적 참조를 정리한다. }
  Action := caFree;
  RelayoutStack;
end;

procedure TToast.RelayoutStack;
begin
  if (FWindows = nil) or (Screen.MonitorCount = 0) then
  begin
    Exit;
  end;

  var LScreenRect := Screen.WorkAreaRect;

  { 주의: 높이는 창마다 다르다 — 고정 TOAST_HEIGHT 로 쌓으면 UpdateHeight 가 늘려 놓은 높이를
    무시해 본문이 두 줄 이상인 토스트가 <b>서로 겹친다</b>. }
  var LMargin := 0;
  var LSpacing := 0;
  if FWindows.Count > 0 then
  begin
    LMargin := FWindows[0].Sc(FScreenMargin);
    LSpacing := FWindows[0].Sc(FSpacing);
  end;

  var LTopAnchored := FPosition in [tpTopRight, tpTopLeft, tpTopCenter];

  var LY := LScreenRect.Bottom - LMargin;
  if LTopAnchored then
  begin
    LY := LScreenRect.Top + LMargin;
  end;

  { 아래쪽 앵커는 최신 토스트가 모서리에 가장 가깝다(뒤에서부터 위로 쌓는다).
    위쪽 앵커는 반대로 앞에서부터 아래로 쌓는다. }
  for var LStep := 0 to FWindows.Count - 1 do
  begin
    var LIndex := FWindows.Count - 1 - LStep;
    if LTopAnchored then
    begin
      LIndex := LStep;
    end;

    var LW := FWindows[LIndex];

    var LX := LScreenRect.Right - LW.Width - LMargin;
    case FPosition of
      tpBottomLeft, tpTopLeft:
        begin
          LX := LScreenRect.Left + LMargin;
        end;

      tpBottomCenter, tpTopCenter:
        begin
          LX := LScreenRect.Left + (LScreenRect.Width - LW.Width) div 2;
        end;
    end;

    if LTopAnchored then
    begin
      LW.SetBasePos(LX, LY);
      Inc(LY, LW.Height + LSpacing);
    end
    else
    begin
      Dec(LY, LW.Height);
      LW.SetBasePos(LX, LY);
      Dec(LY, LSpacing);
    end;
  end;
end;

class procedure TToast.Show(const AText: string; AKind: TToastKind;
  ADurationMs: Integer);
begin
  var LInfo := TToastInfo.Create(AText);
  LInfo.Kind := AKind;
  LInfo.DurationMs := ADurationMs;
  Show(LInfo);
end;

class procedure TToast.ShowAction(const AText, AActionText: string; AOnAction: TProc;
  AKind: TToastKind; ADurationMs: Integer);
begin
  var LInfo := TToastInfo.Create(AText);
  LInfo.ActionText := AActionText;
  LInfo.OnAction := AOnAction;
  LInfo.Kind := AKind;
  LInfo.DurationMs := ADurationMs;
  Show(LInfo);
end;

class procedure TToast.Show(const AInfo: TToastInfo);
var
  LW: TToastWindow;
begin
  if FInstance = nil then
    FInstance := TToast.CreateInstance;

  LW := TToastWindow.CreateToast(nil, AInfo);
  LW.FManager := FInstance;
  LW.OnClose := FInstance.OnToastClose;
  FInstance.FWindows.Add(LW);

  { 화면을 채우지 않도록 오래된 것부터 물러나게 한다. 닫기는 페이드라 즉시 사라지지 않고,
    닫히는 창도 목록에 남아 있으므로 여유분(+1)까지는 세지 않는다. }
  if FMaxVisible > 0 then
  begin
    { 주의: 물러나는 중인 창은 사라질 때까지 목록에 남는다. 맨 앞만 보면 <b>이미 물러나는 창을 또 고르고</b>
      정작 보이는 창은 줄지 않는다 — 아직 물러나지 않은 창만 세고, 그 가운데 가장 오래된 것을 보낸다. }
    var LShown := 0;
    for var LWindow in FInstance.FWindows do
    begin
      if LWindow.FPhase <> tphOut then
      begin
        Inc(LShown);
      end;
    end;

    for var LWindow in FInstance.FWindows do
    begin
      if LShown <= FMaxVisible then
      begin
        Break;
      end;

      if LWindow.FPhase <> tphOut then
      begin
        LWindow.StartFadeOut;
        Dec(LShown);
      end;
    end;
  end;

  FInstance.RelayoutStack;

  { 창은 여기서 만든다 — 폼의 Handle 은 읽는다고 창을 만들지 않는다(0 이면 아무것도 뜨지 않았다). 모서리는 창이
    있어야 잘리므로 이때 자른다. }
  LW.HandleNeeded;
  LW.UpdateRegion;
  Winapi.Windows.ShowWindow(LW.Handle, SW_SHOWNA);
  LW.Visible := True;

  { fsStayOnTop 만으로는 <b>이미 떠 있는 다른 topmost 창</b>(시스템 알림 토스트 등) 아래에
    깔린다 — topmost 끼리는 z-order 가 따로 있고, 나중에 올라온 쪽이 위이기 때문이다.
    표시 직후 HWND_TOPMOST 로 한 번 더 올려 topmost 밴드의 맨 위로 보낸다(리뷰 316).
    SWP_NOACTIVATE 라 포커스는 뺏지 않는다. }
  Winapi.Windows.SetWindowPos(LW.Handle, HWND_TOPMOST, 0, 0, 0, 0,
    SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
end;

class procedure TToast.ShowInfo(const AText: string; ADurationMs: Integer);
begin
  Show(AText, tkInfo, ADurationMs);
end;

class procedure TToast.ShowSuccess(const AText: string; ADurationMs: Integer);
begin
  Show(AText, tkSuccess, ADurationMs);
end;

class procedure TToast.ShowWarn(const AText: string; ADurationMs: Integer);
begin
  Show(AText, tkWarn, ADurationMs);
end;

class procedure TToast.ShowError(const AText: string; ADurationMs: Integer);
begin
  Show(AText, tkError, ADurationMs);
end;

class procedure TToast.ClearAll;
begin
  if (FInstance = nil) or (FInstance.FWindows = nil) then
  begin
    Exit;
  end;

  for var LW in FInstance.FWindows.ToArray do
    LW.Close;
end;

{$ENDREGION}

end.
