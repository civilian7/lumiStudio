/// <summary>
///   부모 컨트롤의 크기를 드래그로 조절하는 리사이즈 그립 바.
/// </summary>
unit Vcl.ResizeGrip;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Math,
  System.Types,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>분할선을 잡을 수 있을 때(호버·끌기) 띄우는 선의 두께 — <b>96DPI 기준 논리값</b>.</summary>
  EDGE_ACTIVE_WIDTH = 2;

type
  /// <summary>
  ///   얇은 분할선 컨트롤의 <b>잡는 범위</b>를 컨트롤 밖까지 넓혀 줍니다.
  /// </summary>
  /// <remarks>
  ///   <para>주의: 창은 제 영역 밖의 마우스를 받지 못한다 — 그래서 스레드 마우스 훅(<c>WH_MOUSE</c>)이 선 둘레의
  ///   이동에서 커서를 바꾸고, 누름을 가로채 드래그 시작을 알린다. 이웃 컨트롤은 그 누름을 받지 않는다.</para>
  ///   <para>끼어들지 않는 때: 누가 마우스를 잡고 있을 때(끌어 선택 중), 다른 최상위 창(팝업·대화상자) 위,
  ///   선이 보이지 않거나 비활성일 때. 다른 프로세스의 창(WebView2) 위에서는 훅이 보지 못해 넓어지지 않는다.</para>
  ///   <para>소유 컨트롤이 하나씩 만들어 들고, 소멸자에서 <b>먼저</b> 해제한다.</para>
  /// </remarks>
  TEdgeHit = class sealed
  strict private
    class var FHook: HHOOK;
    class var FHot: TEdgeHit;
    class var FItems: TList<TEdgeHit>;
    class var FPollTimer: UIntPtr;
    class destructor Destroy;
  private
    FControl: TWinControl;
    FExtent: TFunc<Integer>;
    FIsDragging: TFunc<Boolean>;
    FOnHot: TProc<Boolean>;
    FOnStart: TProc<TPoint>;
    FVertical: TFunc<Boolean>;
    class function  HookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall; static;
    class function  ItemAt(const AScreenPt: TPoint; AWnd: HWND): TEdgeHit; static;
    class procedure PollProc(AWnd: HWND; AMsg: UINT; AIdEvent: UIntPtr; ATime: DWORD); stdcall; static;
    class procedure SetHot(AItem: TEdgeHit); static;
    function  HitRect: TRect;
    function  HotCursor: TCursor;
  public
    /// <summary>컨트롤 하나의 넓힌 잡는 범위를 등록합니다. 첫 등록이 이 스레드에 훅을 겁니다.</summary>
    /// <param name="AControl">선 컨트롤. 핸들이 있고 보일 때만 잡힙니다.</param>
    /// <param name="AVertical">선이 세로(좌우로 끄는 것)인지.</param>
    /// <param name="AExtent">컨트롤 밖으로 더 잡히는 폭(양쪽 각각, <b>화면 px</b>). 0 이하면 넓히지 않습니다.</param>
    /// <param name="AIsDragging">끄는 중인지 — 그동안은 커서를 그대로 둡니다.</param>
    /// <param name="AOnStart">넓힌 범위에서 눌렀을 때 화면 좌표로 불립니다. 여기서 캡처를 잡아 드래그를 시작합니다.</param>
    /// <param name="AOnHot">마우스가 잡는 범위(몸통 포함)에 들어오면 <c>True</c>, 나가면 <c>False</c> 로 불립니다.
    ///   리사이즈 커서가 서는 동안과 같습니다. 끄는 동안에는 불리지 않습니다.</param>
    constructor Create(AControl: TWinControl; const AVertical: TFunc<Boolean>; const AExtent: TFunc<Integer>;
      const AIsDragging: TFunc<Boolean>; const AOnStart: TProc<TPoint>; const AOnHot: TProc<Boolean> = nil);
    destructor Destroy; override;
  end;

  /// <summary>
  ///   분할선을 잡을 수 있을 때(호버·끌기) 경계 자리에 겹쳐 띄우는 회색 선(<c>splitter.hover</c>).
  /// </summary>
  /// <remarks>
  ///   주의: 배치를 바꾸지 않고 <b>겹쳐</b> 그린다 — 선 하나(1px)짜리 경계는 제 몸 안에 2px 를 그릴 수 없고,
  ///   몸을 키우면 이웃 내용이 출렁인다. 그래서 같은 부모의 맨 위 형제로 얹는다.
  ///   주의: 마우스는 받지 않는다(<c>HTTRANSPARENT</c>) — 받으면 밑의 분할선이 마우스 이탈로 읽어 선이 깜빡인다.
  ///   소유자는 이 선이 부모와 함께 먼저 해제될 수 있으므로 <c>Notification</c> 으로 참조를 지운다.
  /// </remarks>
  TEdgeLine = class(TCustomControl)
  private
    procedure WMNCHitTest(var AMsg: TWMNCHitTest); message WM_NCHITTEST;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>창 없는 바닥에서도 마우스를 받지 않는다(WM_NCHITTEST 의 HTTRANSPARENT 와 같은 뜻) — 받으면 밑의
    ///   분할선을 누를 수 없어 도킹 패널 크기를 바꿀 수 없었다.</summary>
    function HitTestVisible: Boolean; override;

    /// <summary>기준 컨트롤 자리의 가운데에 선을 띄웁니다(같은 부모의 맨 위로 올립니다).</summary>
    /// <param name="AControl">분할선 컨트롤. 부모가 없으면 아무 일도 하지 않습니다.</param>
    /// <param name="AVertical">세로 선(좌우로 끄는 것)인지.</param>
    /// <param name="AOffset">끄는 축으로 옮길 거리(부모 좌표 px) — 놓을 자리를 미리 보일 때 씁니다.</param>
    procedure ShowOver(AControl: TControl; AVertical: Boolean; AOffset: Integer = 0);

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>
  ///   부모 컨트롤의 크기를 드래그로 조절하는 리사이즈 그립 바.
  ///   alTop/alBottom에 배치하면 부모의 Height를, alLeft/alRight에 배치하면 Width를 조절합니다.
  /// </summary>
  TResizeGrip = class(TCustomControl)
  private
    FDragging: Boolean;
    FDragLineWnd: HWND;
    FDragPending: Integer;
    FDragStart: Integer;
    FDragOriginal: Integer;
    FEdgeHit: TEdgeHit;
    FHitExtent: Integer;
    FMaxSize: Integer;
    FMinSize: Integer;
    FOnResized: TProc<TObject>;

    procedure SetAlign(AValue: TAlign);
    procedure StartDrag(const AScreenPt: TPoint);
    procedure CancelDrag;
    { 드래그를 마무리한다. AApply=True 면 보류 중인 크기를 부모에 적용한다.
      MouseUp / CancelDrag(버튼 뗌) 양쪽에서 호출되며, FDragging 가드로 1회만 수행된다. }
    procedure FinishDrag(AApply: Boolean);
    procedure ShowDragLine(AScreenPos: Integer);
    procedure HideDragLine;
    procedure CMCancelMode(var AMsg: TCMCancelMode); message CM_CANCELMODE;
    procedure WMCaptureChanged(var AMsg: TMessage); message WM_CAPTURECHANGED;
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>그립을 붙일 부모의 가장자리. 위·아래에서는 높이를, 왼쪽·오른쪽에서는 너비를 조절하며 커서도 해당 방향으로 바뀝니다.</summary>
    property Align write SetAlign;
    /// <summary>
    ///   그립 밖으로 더 잡히는 폭(양쪽 각각). <b>96DPI 기준 논리값</b>, 기본 3.
    /// </summary>
    /// <remarks>
    ///   주의: 그립을 1px 선으로 두고도 잡기 쉽게 하는 장치다 — 스레드 마우스 훅이 이 범위 안의 이동에서
    ///   커서를 바꾸고, 누름을 가로채 드래그를 시작한다(이웃 컨트롤은 그 클릭을 받지 못한다).
    ///   다른 프로세스의 창(WebView2 등) 위에서는 훅에 잡히지 않아 넓어지지 않는다. 0 이면 끈다.
    /// </remarks>
    property HitExtent: Integer read FHitExtent write FHitExtent;
    /// <summary>부모의 최대 크기 (0 = 제한 없음). <b>96DPI 기준 논리값</b>.</summary>
    /// <remarks>주의: 물리 픽셀을 넣지 않는다 — 쓰는 자리에서 <c>Sc()</c> 로 배율을 입힌다.</remarks>
    property MaxSize: Integer read FMaxSize write FMaxSize;
    /// <summary>부모의 최소 크기 (기본 80). <b>96DPI 기준 논리값</b>.</summary>
    /// <remarks>주의: 물리 픽셀을 넣지 않는다 — <see cref="MaxSize"/> 참조.</remarks>
    property MinSize: Integer read FMinSize write FMinSize;
    /// <summary>
    ///   리사이즈 완료 이벤트
    /// </summary>
    property OnResized: TProc<TObject> read FOnResized write FOnResized;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

uses
  Vcl.Style;

{$REGION 'TEdgeHit'}

constructor TEdgeHit.Create(AControl: TWinControl; const AVertical: TFunc<Boolean>;
  const AExtent: TFunc<Integer>; const AIsDragging: TFunc<Boolean>; const AOnStart: TProc<TPoint>;
  const AOnHot: TProc<Boolean>);
begin
  inherited Create;

  FControl := AControl;
  FVertical := AVertical;
  FExtent := AExtent;
  FIsDragging := AIsDragging;
  FOnStart := AOnStart;
  FOnHot := AOnHot;

  if not Assigned(FItems) then
  begin
    FItems := TList<TEdgeHit>.Create;
  end;

  FItems.Add(Self);

  // 주의: 훅은 등록이 하나라도 있는 동안만 건다 — 스레드 훅이라 이 스레드(메인)의 마우스 메시지만 본다.
  if FHook = 0 then
  begin
    FHook := SetWindowsHookEx(WH_MOUSE, @TEdgeHit.HookProc, 0, GetCurrentThreadId);
  end;
end;

destructor TEdgeHit.Destroy;
begin
  if FHot = Self then
  begin
    // 주의: 소유 컨트롤이 파괴 중이다 — 이탈 통지로 그 컨트롤을 다시 부르지 않는다.
    FOnHot := nil;
    SetHot(nil);
  end;

  if Assigned(FItems) then
  begin
    FItems.Remove(Self);

    if (FItems.Count = 0) and (FHook <> 0) then
    begin
      UnhookWindowsHookEx(FHook);
      FHook := 0;
    end;
  end;

  inherited;
end;

class destructor TEdgeHit.Destroy;
begin
  if FPollTimer <> 0 then
  begin
    KillTimer(0, FPollTimer);
    FPollTimer := 0;
  end;

  if FHook <> 0 then
  begin
    UnhookWindowsHookEx(FHook);
    FHook := 0;
  end;

  FreeAndNil(FItems);
end;

function TEdgeHit.HitRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);

  if not FControl.HandleAllocated then
  begin
    Exit;
  end;

  // [port] 컨트롤 자신의 화면 사각형 — 창 없는 컨트롤(플랫폼)의 Handle 은 최상위 창이라 GetWindowRect 는
  //   창 전체를 준다(잡는 범위가 엉뚱해져 선을 잡기 어려웠다). 창 있는 VCL 컨트롤에서도 같은 값이다.
  var LOrigin := FControl.ClientToScreen(Point(0, 0));
  Result := Rect(LOrigin.X, LOrigin.Y, LOrigin.X + FControl.Width, LOrigin.Y + FControl.Height);

  var LExtent := FExtent();
  if FVertical() then
  begin
    Result.Inflate(LExtent, 0);
  end
  else
  begin
    Result.Inflate(0, LExtent);
  end;
end;

function TEdgeHit.HotCursor: TCursor;
begin
  if FVertical() then
  begin
    Result := crSizeWE;
  end
  else
  begin
    Result := crSizeNS;
  end;
end;

class function TEdgeHit.ItemAt(const AScreenPt: TPoint; AWnd: HWND): TEdgeHit;
begin
  Result := nil;

  // 주의: 누가 마우스를 잡고 있으면(편집기에서 끌어 선택 중 등) 끼어들지 않는다.
  if (GetCapture <> 0) or not Assigned(FItems) then
  begin
    Exit;
  end;

  for var LItem in FItems do
  begin
    var LControl := LItem.FControl;
    // [port] 창 없는 컨트롤(플랫폼)은 최상위 창 HWND 를 함께 쓴다 — 창이 보여도 컨트롤은 숨었을 수 있다.
    if (LItem.FExtent() <= 0) or not LControl.HandleAllocated or not LControl.Visible or
       not IsWindowVisible(LControl.Handle) or not IsWindowEnabled(LControl.Handle) then
    begin
      Continue;
    end;

    // 주의: 같은 최상위 창 위에서만 — 팝업·대화상자가 선 자리에 겹쳐 있으면 그쪽 클릭이다.
    if GetAncestor(AWnd, GA_ROOT) <> GetAncestor(LControl.Handle, GA_ROOT) then
    begin
      Continue;
    end;

    if LItem.HitRect.Contains(AScreenPt) then
    begin
      Exit(LItem);
    end;
  end;
end;

{ [port] AScreenPt 가 컨트롤 몸통 위인가(창이 있든 없든) }
function OnBody(AControl: TControl; const AScreenPt: TPoint): Boolean;
begin
  var LPt := AControl.ScreenToClient(AScreenPt);
  Result := (LPt.X >= 0) and (LPt.Y >= 0) and (LPt.X < AControl.Width) and (LPt.Y < AControl.Height);
end;

class function TEdgeHit.HookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT;
begin
  if ACode = HC_ACTION then
  begin
    var LInfo := PMouseHookStruct(ALParam);

    case AWParam of
      WM_MOUSEMOVE:
        begin
          // 끄는 동안은 커서를 그대로 둔다 — 캡처 중이라 ItemAt 이 nil 을 주어 커서가 풀려 버린다.
          if not (Assigned(FHot) and FHot.FIsDragging()) then
          begin
            SetHot(ItemAt(LInfo.pt, LInfo.hwnd));
          end;
        end;
      WM_LBUTTONDOWN,
      WM_LBUTTONDBLCLK:
        begin
          var LItem := ItemAt(LInfo.pt, LInfo.hwnd);

          // 선 자신 위의 누름은 보통 길(MouseDown)로 간다. 넓힌 범위의 누름만 가로챈다.
          // [port] 창 기준(LInfo.hwnd <> 선의 창)이 아니라 점 기준 — 창 없는 컨트롤은 이웃과 HWND 가 같다.
          if Assigned(LItem) and not OnBody(LItem.FControl, LInfo.pt) then
          begin
            SetHot(LItem);
            LItem.FOnStart(LInfo.pt);

            // 주의: 0 이 아니면 메시지를 버린다 — 이웃(편집기)이 이 누름을 받지 않는다.
            Exit(1);
          end;
        end;
    end;
  end;

  Result := CallNextHookEx(FHook, ACode, AWParam, ALParam);
end;

class procedure TEdgeHit.PollProc(AWnd: HWND; AMsg: UINT; AIdEvent: UIntPtr; ATime: DWORD);
begin
  if not Assigned(FHot) or FHot.FIsDragging() then
  begin
    Exit;
  end;

  var LPt: TPoint;
  if not GetCursorPos(LPt) then
  begin
    Exit;
  end;

  // 주의: 훅은 이 스레드의 창 위 이동만 본다 — 다른 프로세스의 창(WebView2)이나 다른 앱으로 나가면
  //   이탈을 모른 채 FHot 이 남아, 커서와 호버 선이 그대로 서 있었다. 그래서 잡혀 있는 동안 직접 확인한다.
  var LWnd := WindowFromPoint(LPt);
  if (LWnd = 0) or (GetWindowThreadProcessId(LWnd, nil) <> GetCurrentThreadId) then
  begin
    SetHot(nil);
  end
  else
  begin
    SetHot(ItemAt(LPt, LWnd));
  end;
end;

class procedure TEdgeHit.SetHot(AItem: TEdgeHit);
begin
  if AItem = FHot then
  begin
    Exit;
  end;

  var LOld := FHot;

  // 주의: 앱이 모래시계 등을 걸어 둔 Screen.Cursor 는 건드리지 않는다 — 우리가 건 것만 되돌린다.
  if Assigned(FHot) and (Screen.Cursor = FHot.HotCursor) then
  begin
    Screen.Cursor := crDefault;
  end;

  FHot := nil;

  if Assigned(AItem) and (Screen.Cursor = crDefault) then
  begin
    FHot := AItem;

    // VCL 컨트롤은 WM_SETCURSOR 에서 Screen.Cursor 를 먼저 따른다 — 이웃 위에서도 ↔ 가 선다.
    Screen.Cursor := AItem.HotCursor;
  end;

  if Assigned(FHot) and (FPollTimer = 0) then
  begin
    FPollTimer := SetTimer(0, 0, 100, @TEdgeHit.PollProc);
  end
  else
  if not Assigned(FHot) and (FPollTimer <> 0) then
  begin
    KillTimer(0, FPollTimer);
    FPollTimer := 0;
  end;

  if Assigned(LOld) and (LOld <> FHot) and Assigned(LOld.FOnHot) then
  begin
    LOld.FOnHot(False);
  end;

  if Assigned(FHot) and Assigned(FHot.FOnHot) then
  begin
    FHot.FOnHot(True);
  end;
end;

{$ENDREGION}

{$REGION 'TEdgeLine'}

constructor TEdgeLine.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque, csNoDesignVisible];
  Visible := False;
end;

procedure TEdgeLine.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('splitter.hover'));
end;

procedure TEdgeLine.ShowOver(AControl: TControl; AVertical: Boolean; AOffset: Integer);
begin
  if not Assigned(AControl.Parent) then
  begin
    Exit;
  end;

  if Parent <> AControl.Parent then
  begin
    Parent := AControl.Parent;
  end;

  var LThick := MulDiv(EDGE_ACTIVE_WIDTH, AControl.CurrentPPI, 96);

  if AVertical then
  begin
    SetBounds(AControl.Left + (AControl.Width - LThick) div 2 + AOffset, AControl.Top, LThick, AControl.Height);
  end
  else
  begin
    SetBounds(AControl.Left, AControl.Top + (AControl.Height - LThick) div 2 + AOffset, AControl.Width, LThick);
  end;

  Visible := True;
  BringToFront;
end;

function TEdgeLine.HitTestVisible: Boolean;
begin
  Result := False;
end;

procedure TEdgeLine.WMNCHitTest(var AMsg: TWMNCHitTest);
begin
  AMsg.Result := HTTRANSPARENT;
end;

{$ENDREGION}

{$REGION 'TResizeGrip'}

constructor TResizeGrip.Create(AOwner: TComponent);
begin
  inherited;

  Height := 4;
  Width := 4;
  { 주의: 96DPI 논리값 — 쓰는 자리에서 Sc() 로 올린다. Screen.PixelsPerInch 는 per-monitor
    에서 주 모니터 값인 데다, ChangeScale 이 이 필드를 재계산하지 않아 DPI 가 바뀌어도
    그대로 남았다. }
  FMinSize := 80;
  FHitExtent := 3;
  FDragLineWnd := 0;
  Cursor := crSizeNS;
  Align := alTop;

  FEdgeHit := TEdgeHit.Create(Self,
    function: Boolean
    begin
      Result := Align in [alLeft, alRight];
    end,
    function: Integer
    begin
      Result := Sc(FHitExtent);
    end,
    function: Boolean
    begin
      Result := FDragging;
    end,
    procedure(APt: TPoint)
    begin
      StartDrag(APt);
    end);
end;

destructor TResizeGrip.Destroy;
begin
  // 주의: 훅이 파괴 중인 그립을 부르지 않게 먼저 내린다.
  FreeAndNil(FEdgeHit);

  // 드래그 도중 파괴되면 MouseUp 이 오지 않아 TOPMOST 드래그 라인 창(FDragLineWnd)이
  // OS 레벨 고아로 남는다. 소멸 시 강제 정리.
  HideDragLine;

  inherited;
end;

procedure TResizeGrip.StartDrag(const AScreenPt: TPoint);
begin
  if Parent = nil then
  begin
    Exit;
  end;

  FDragging := True;

  if Align in [alTop, alBottom] then
  begin
    FDragStart := AScreenPt.Y;
    FDragOriginal := Parent.Height;
  end
  else
  begin
    FDragStart := AScreenPt.X;
    FDragOriginal := Parent.Width;
  end;

  ShowDragLine(FDragStart);

  MouseCapture := True;
  Invalidate;
end;

procedure TResizeGrip.CancelDrag;
begin
  if not FDragging then
  begin
    Exit;
  end;

  // 왼쪽 버튼이 아직 눌려 있으면 진짜 취소가 아니다 — 드래그 라인 창 생성 등으로 캡처만
  // 가짜로 바뀐 것이므로 캡처를 되찾고 계속 끈다. (TSplitter 와 같은 판정)
  if (GetAsyncKeyState(VK_LBUTTON) and $8000) <> 0 then
  begin
    MouseCapture := True;
    Exit;
  end;

  // 주의: 버튼이 떼진 상태의 캡처 해제는 <b>정상 종료</b>다 — 보류 크기를 여기서 적용한다.
  //   버튼을 떼면 VCL 이 MouseUp 을 부르기 <b>전에</b> 캡처를 놓아 WM_CAPTURECHANGED 가
  //   먼저 온다. 그것을 취소로 읽고 FDragging 을 내리면, 뒤이은 MouseUp 이 FDragging=False
  //   를 보고 <b>아무것도 적용하지 않는다</b> — 안내선은 따라오는데 크기는 끝내 그대로다.
  //   커서·안내선이 모두 정상이라 원인이 드러나지 않는다. TSplitter 도 같은 방식이다.
  FinishDrag(True);
end;

procedure TResizeGrip.FinishDrag(AApply: Boolean);
begin
  if not FDragging then
  begin
    Exit;
  end;

  FDragging := False;
  HideDragLine;

  if AApply and (Parent <> nil) and (FDragPending > 0) then
  begin
    if Align in [alTop, alBottom] then
    begin
      Parent.Height := FDragPending;
    end
    else
    begin
      Parent.Width := FDragPending;
    end;

    if Assigned(FOnResized) then
    begin
      FOnResized(Self);
    end;
  end;

  FDragPending := 0;
end;

procedure TResizeGrip.WMCaptureChanged(var AMsg: TMessage);
begin
  inherited;

  CancelDrag;
end;

procedure TResizeGrip.CMCancelMode(var AMsg: TCMCancelMode);
begin
  inherited;

  CancelDrag;
end;

procedure TResizeGrip.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  var LThin := Height;
  if Align in [alLeft, alRight] then
  begin
    LThin := Width;
  end;

  inherited;

  // 주의: 1px 그립은 배율과 무관하게 물리 1px 로 둔다 — 배율대로 키우면(1.5배 → 2px) 이웃의 D2D 1px 테두리보다
  //   두꺼워 보인다. 잡는 범위는 HitExtent(훅)가 맡는다.
  if LThin <= 1 then
  begin
    if Align in [alLeft, alRight] then
    begin
      Width := 1;
    end
    else
    begin
      Height := 1;
    end;
  end;
end;

procedure TResizeGrip.SetAlign(AValue: TAlign);
begin
  inherited Align := AValue;

  if AValue in [alLeft, alRight] then
    Cursor := crSizeWE
  else
    Cursor := crSizeNS;
end;

procedure TResizeGrip.ShowDragLine(AScreenPos: Integer);
var
  LForm: TCustomWinForm;
  LRect: TRect;
  LX, LY, LW, LH: Integer;
begin
  LForm := GetParentForm(Self);
  if LForm = nil then
    Exit;

  if (Parent = nil) or (Parent.Parent = nil) then
    Exit;

  var LTarget := Parent.Parent;
  LRect := LTarget.ClientRect;
  var LTopLeft := LTarget.ClientToScreen(LRect.TopLeft);

  if Align in [alTop, alBottom] then
  begin
    LX := LTopLeft.X;
    LY := AScreenPos;
    LW := LRect.Width;
    LH := Sc(2);
  end
  else
  begin
    LX := AScreenPos;
    LY := LTopLeft.Y;
    LW := Sc(2);
    LH := LRect.Height;
  end;

  var LColor := ColorToRGB(Theme('border.strong'));

  if FDragLineWnd = 0 then
  begin
    { 클래스에 배경 brush 를 등록하지 않음 — 클래스 brush 는 프로세스 종료까지 캐시되어
      테마 변경 후에도 옛 색으로 그려짐. 직접 WM_PAINT 시점에 채움. }
    var LWndClass: TWndClass;
    if not GetClassInfo(ProgramInstance, 'SCDragLine', LWndClass) then
    begin
      FillChar(LWndClass, SizeOf(LWndClass), 0);
      LWndClass.lpfnWndProc := @DefWindowProc;
      LWndClass.hInstance := ProgramInstance;
      LWndClass.hbrBackground := 0;
      LWndClass.lpszClassName := 'SCDragLine';
      Winapi.Windows.RegisterClass(LWndClass);
    end;

    FDragLineWnd := CreateWindowEx(
      WS_EX_TOPMOST or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE,
      'SCDragLine', nil,
      WS_POPUP or WS_VISIBLE,
      LX, LY, LW, LH,
      LForm.Handle, 0, ProgramInstance, nil);

    { 첫 표시 — 명시 칠. }
    var LDC := GetDC(FDragLineWnd);
    try
      var LBrush := CreateSolidBrush(LColor);
      Winapi.Windows.FillRect(LDC, Rect(0, 0, LW, LH), LBrush);
      DeleteObject(LBrush);
    finally
      ReleaseDC(FDragLineWnd, LDC);
    end;
  end
  else
  begin
    SetWindowPos(FDragLineWnd, HWND_TOPMOST, LX, LY, LW, LH,
      SWP_NOACTIVATE or SWP_SHOWWINDOW);
    { 이동 후 배경 다시 칠하기 — STATIC 클래스 자체 repaint 가 없으므로 명시 호출. }
    var LDC := GetDC(FDragLineWnd);
    try
      var LBrush := CreateSolidBrush(LColor);
      Winapi.Windows.FillRect(LDC, Rect(0, 0, LW, LH), LBrush);
      DeleteObject(LBrush);
    finally
      ReleaseDC(FDragLineWnd, LDC);
    end;
    Winapi.Windows.InvalidateRect(FDragLineWnd, nil, False);
  end;
end;

procedure TResizeGrip.HideDragLine;
begin
  if FDragLineWnd <> 0 then
  begin
    DestroyWindow(FDragLineWnd);
    FDragLineWnd := 0;
  end;
end;

procedure TResizeGrip.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 드래그 > 일반 }
  var LState := ssNormal;
  if FDragging then
  begin
    LState := ssPressed;
  end;

  var LStyle := ResolvedStyle(LState);

  { 주의: <b>잡는 폭은 그대로, 보이는 것은 바깥 가장자리의 선 1px 뿐이다</b>.
    바탕을 부모(크기를 조절하는 판)의 색으로 칠해 판이 그립 끝까지 이어져 보이게 한다 — 본문색으로
    칠하면 회색 판 끝에 흰 띠가 끼어 그립 폭 전체가 두툼한 경계로 보인다. 선은 가운데가 아니라
    이웃과 맞닿는 쪽 가장자리에 긋는다. 그립은 판 <b>안</b>에 서므로 그 가장자리가 곧 판의 테두리다. }
  var LBgCol: TColor;
  if not ResolveStyleColor(LStyle.Bg, ParentBgColor, LBgCol) then
  begin
    LBgCol := ParentBgColor;
  end;

  D2D.Clear(LBgCol);

  // 주의: 끄는 동안에도 색을 바꾸지 않는다 —끄는 자리는 드래그 선이 보여 준다.
  //   TSplitter 의 선 하나짜리 경계와 같은 규칙이다.
  var LLineCol := Theme('splitter.line');

  // 선 굵기만큼 얇은 그립은 통째로 선이다 — 잡는 범위는 HitExtent 가 넓힌다.
  var LThickness := ClientHeight;
  if Align in [alLeft, alRight] then
  begin
    LThickness := ClientWidth;
  end;

  if LThickness <= Sc(1) then
  begin
    D2D.Clear(LLineCol);
    Exit;
  end;

  case Align of
    alRight:
      begin
        D2D.DrawVLine(ClientWidth - 1, 0, ClientHeight, LLineCol);
      end;
    alLeft:
      begin
        D2D.DrawVLine(0, 0, ClientHeight, LLineCol);
      end;
    alBottom:
      begin
        D2D.DrawHLine(0, ClientWidth, ClientHeight - 1, LLineCol);
      end;
  else
    D2D.DrawHLine(0, ClientWidth, 0, LLineCol);
  end;
end;

procedure TResizeGrip.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and (Parent <> nil) then
  begin
    StartDrag(ClientToScreen(Point(AX, AY)));
    Exit;
  end;

  inherited;
end;

procedure TResizeGrip.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LScreenPos, LDelta: Integer;
begin
  if FDragging and (Parent <> nil) then
  begin
    if Align in [alTop, alBottom] then
    begin
      LScreenPos := ClientToScreen(Point(0, AY)).Y;
      if Align = alTop then
        LDelta := FDragStart - LScreenPos
      else
        LDelta := LScreenPos - FDragStart;

      FDragPending := Max(Sc(FMinSize), FDragOriginal + LDelta);
      if (FMaxSize > 0) and (FDragPending > Sc(FMaxSize)) then
        FDragPending := Sc(FMaxSize);
      ShowDragLine(LScreenPos);
    end
    else
    begin
      LScreenPos := ClientToScreen(Point(AX, 0)).X;
      { Parent.Align 기준: alRight 컨테이너이면 왼쪽 드래그=확대 }
      if (Parent <> nil) and (Parent.Align = alRight) then
        LDelta := FDragStart - LScreenPos
      else
        LDelta := LScreenPos - FDragStart;

      FDragPending := Max(Sc(FMinSize), FDragOriginal + LDelta);
      if (FMaxSize > 0) and (FDragPending > Sc(FMaxSize)) then
        FDragPending := Sc(FMaxSize);

      ShowDragLine(LScreenPos);
    end;

    Exit;
  end;

  inherited;
end;

procedure TResizeGrip.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FDragging then
  begin
    { 크기 적용·정리는 FinishDrag 한 곳에 있다 — CancelDrag(버튼 뗌)도 같은 길로 온다. }
    FinishDrag(True);

    { 캡처 해제는 마지막 — 이 시점의 WM_CAPTURECHANGED 는 FDragging=False 라 no-op 다. }
    if MouseCapture then
    begin
      MouseCapture := False;
    end;

    Exit;
  end;

  inherited;
end;

{$ENDREGION}

function TResizeGrip.AutomationKind: TAutomationKind;
begin
  Result := akDecoration;
end;

function TEdgeLine.AutomationKind: TAutomationKind;
begin
  Result := akDecoration;
end;

end.
