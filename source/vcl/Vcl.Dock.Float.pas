unit Vcl.Dock.Float;

{
  SC docking component — floating tool window.

  An independent top-level window holding a panel torn off the dock. The panel's own caption bar (title, pin, close)
  serves as the window title, and dragging the caption moves the window or docks it again (handled by the manager).

  [Docking-only form · virtual caption]
  Derived from TCustomForm (a minimal base having only theme/D2D) — neither the standard OS caption bar nor TForm's NC
  virtual caption band (HTCAPTION + double-click maximize) is used. The caption bar of the held panel (title, return to
  dock, pin, close) fully takes over the window chrome (virtual caption). Maximizing is meaningless for tool windows,
  so it is blocked. (This fundamentally blocks the problem where inheriting TForm treated a caption double-click as
  maximize.)

  [Lifetime]
  The floating window does not own the panel. The panel's lifetime is still managed by its Owner (usually a form), and
  the manager only reparents it between docked and floating. Before freeing the window the panel must be detached first
  so that it is not destroyed with it.

  Design: LumiReport/docs/design/25-sc-docking-component.md §2·§3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Container,
  Vcl.Dock.Panel;
{$ENDREGION}

const
  /// <summary>Width at the floating window edges grabbed for resizing (logical px at 96 DPI).</summary>
  DOCK_FLOAT_BORDER = 4;
  /// <summary>Default width of a floated window (logical px at 96 DPI).</summary>
  DOCK_FLOAT_DEFAULT_W = 260;
  /// <summary>Default height of a floated window (logical px at 96 DPI).</summary>
  DOCK_FLOAT_DEFAULT_H = 320;
  /// <summary>Distance the window's left edge is left of the cursor when torn off by dragging (logical px at 96 DPI).</summary>
  DOCK_FLOAT_GRAB_X = 30;
  /// <summary>Distance the window's top edge is above the cursor when torn off by dragging (logical px at 96 DPI).</summary>
  DOCK_FLOAT_GRAB_Y = 10;

type
  /// <summary>
  ///   Top-level floating window holding one panel torn off the dock (docking only, virtual caption).
  /// </summary>
  TDockFloatForm = class(TCustomForm)
  private
    FPanel: TDockPanel;
    procedure SetPanel(AValue: TDockPanel);
    /// <summary>Swallows maximize (SC_MAXIMIZE) — tool windows are not maximized.</summary>
    procedure WMSysCommand(var AMessage: TWMSysCommand); message WM_SYSCOMMAND;
    /// <summary>Grabbing an edge resizes — a frameless window, so it answers itself.</summary>
    procedure WMNCHitTest(var AMessage: TWMNCHitTest); message WM_NCHITTEST;
    /// <summary>Left, right and bottom are the OS frame (invisible resize border), the top is client.</summary>
    procedure WMNCCalcSize(var AMessage: TWMNCCalcSize); message WM_NCCALCSIZE;
  protected
    procedure ApplyFormTheme; override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure CreateWnd; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Detaches the held panel from the window (does not destroy it). Panel is nil after the call.</summary>
    procedure DetachPanel;

    /// <summary>Panel to host. When set, places it as an alClient child of the window and turns on the caption bar.</summary>
    property Panel: TDockPanel read FPanel write SetPanel;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.DwmApi,
  Winapi.UxTheme,
  Vcl.Themes;
{$ENDREGION}

{$REGION 'TDockFloatForm'}

constructor TDockFloatForm.Create(AOwner: TComponent);
begin
  // DFM 없이 CreateNew 로 톱레벨 SC 창을 구성한다(도킹 전용, 가상 캡션).
  CreateNew(AOwner);

  { 주의: <b>크기 조절 창 스타일로 만들고 비클라이언트를 0 으로 접는다</b>(WMNCCalcSize).
    bsNone 에 CreateParams 로 WS_THICKFRAME 을 얹으면 VCL 이 bsNone 창을 만들며 그 비트를
    <b>도로 떼어</b>(스타일 $96000000) 크기 조절이 HT 코드만으로 돈다 — DWM 이 크기 조절 창으로
    다루지 않아 끄는 내내 <b>심하게 깜빡인다</b>. 메인 프레임리스 폼과 같은 길이다.
    창 크롬은 여전히 패널 캡션바가 대신한다. }
  BorderStyle := bsSizeToolWin;
  Position := poDesigned;
  Width := Sc(DOCK_FLOAT_DEFAULT_W);
  Height := Sc(DOCK_FLOAT_DEFAULT_H);
  ApplyFormTheme;
end;

procedure TDockFloatForm.ApplyFormTheme;
begin
  inherited;

  { 주의: 가장자리 여백(크기 조절 손잡이)의 색이다. 베이스는 콘텐츠 판이 없는 폼에서 일찍
    나가므로 그대로 두면 Color 가 window.border(짙은 회색)로 남아 <b>두꺼운 검은 테두리</b>처럼
    보인다. 캡션 띠와 같은 색이면 위쪽은 캡션에 녹고 나머지는 얇은
    도구창 틀로 읽힌다. 바깥 1px 은 DWM 테두리가 그린다. }
  Color := Theme('dock.caption.bg');
  Invalidate;
end;

procedure TDockFloatForm.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);

  // 도구창 — 작업표시줄에 버튼을 만들지 않고, 최대화 박스를 없앤다(가상 캡션만 사용).
  AParams.ExStyle := AParams.ExStyle or WS_EX_TOOLWINDOW;
  AParams.Style := AParams.Style and not (WS_MAXIMIZEBOX or WS_MINIMIZEBOX or WS_SYSMENU);
end;

procedure TDockFloatForm.CreateWnd;
begin
  inherited;

  { 메인 프레임리스 폼(TFramelessForm.SetupFrameless)과 같은 레시피 — 위쪽 1px 만 DWM 프레임을
    클라이언트로 확장한다. 틀을 다시 만들면 테두리색이 기본값으로 돌아가므로 DWM 속성을 다시 건다. }
  var LMargins: Winapi.UxTheme.TMargins;   // Vcl.WinControls.TMargins(클래스)와 이름이 같다
  LMargins.cxLeftWidth := 0;
  LMargins.cxRightWidth := 0;
  LMargins.cyTopHeight := 1;
  LMargins.cyBottomHeight := 0;
  DwmExtendFrameIntoClientArea(Handle, LMargins);

  SetWindowPos(Handle, 0, 0, 0, 0, 0,
    SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  ApplyDwmTheme;
end;

procedure TDockFloatForm.WMNCCalcSize(var AMessage: TWMNCCalcSize);
begin
  { 주의: <b>좌·우·아래는 운영체제 틀을 그대로 두고 위쪽만 클라이언트로 되돌린다</b> — 메인 프레임리스 폼과
    같다. 그 세 변은 창 <b>바깥</b>의 보이지 않는 크기 조절 테두리라 운영체제가 크기 조절을 맡고 DWM 이
    매끄럽게 다시 그린다. 위쪽(캡션 자리)은 패널 캡션바가 그린다.
    주의: 창 전체를 클라이언트로 돌리면(틀 0) 크기를 바꾸는 동안 창 일부가 <b>투명해져 아래가
      비친다</b> — 틀 몫의 자리를 DWM 이 칠하지 않는다. }
  if AMessage.CalcValidRects then
  begin
    var LTop := AMessage.CalcSize_Params.rgrc[0].Top;
    DefWindowProc(Handle, WM_NCCALCSIZE, WPARAM(True), LPARAM(AMessage.CalcSize_Params));
    AMessage.CalcSize_Params.rgrc[0].Top := LTop;
    AMessage.Result := 0;
    Exit;
  end;

  inherited;
end;

procedure TDockFloatForm.WMSysCommand(var AMessage: TWMSysCommand);
begin
  // 도구창은 최대화하지 않는다 — 최대화 요청은 무시한다(가상 캡션 더블클릭 등).
  if (AMessage.CmdType and $FFF0) = SC_MAXIMIZE then
  begin
    Exit;
  end;

  { 주의: 떠 있는 창을 Alt+F4 로 닫으면 창만 숨고 판은 「떠 있음」으로 남는다 — 판이 사라졌는데 배치에는 그대로 있어,
    앱이 다시 보이게 해 주기 전에는 돌아오지 않는다. 판의 닫기(캡션 ✕ 와 같은 길)로 보낸다. }
  if ((AMessage.CmdType and $FFF0) = SC_CLOSE) and Assigned(FPanel) and Assigned(FPanel.OnClose) then
  begin
    FPanel.OnClose(FPanel);
    Exit;
  end;

  inherited;
end;

procedure TDockFloatForm.WMNCHitTest(var AMessage: TWMNCHitTest);
begin
  inherited;

  { 창 자신의 픽셀(패널 여백)에 들어온 것만 여기로 온다 — 그 자리를 가장자리로
    번역해 Windows 에 돌려주면 표준 크기 조절이 그대로 동작한다. }
  if AMessage.Result <> HTCLIENT then
  begin
    Exit;
  end;

  var LPoint := ScreenToClient(TPoint.Create(AMessage.XPos, AMessage.YPos));
  { 주의: 여백은 96DPI 논리값이다 — SetPanel 이 준 Margins 와 같은 배율이어야 가장자리 판정이 맞는다. }
  var LEdge := Sc(DOCK_FLOAT_BORDER);

  // 좌·우·아래는 운영체제 틀이 답한다 — 여기서는 위쪽 여백만 번역한다.
  if LPoint.Y >= LEdge then
  begin
    Exit;
  end;

  { 모서리를 먼저 본다 — 변보다 좁으므로 나중에 보면 영영 잡히지 않는다. }
  if LPoint.X < LEdge then
  begin
    AMessage.Result := HTTOPLEFT;
  end
  else
  if LPoint.X >= ClientWidth - LEdge then
  begin
    AMessage.Result := HTTOPRIGHT;
  end
  else
  begin
    AMessage.Result := HTTOP;
  end;
end;

procedure TDockFloatForm.SetPanel(AValue: TDockPanel);
begin
  if FPanel = AValue then
  begin
    Exit;
  end;

  FPanel := AValue;
  if Assigned(FPanel) then
  begin
    // Parent 를 가장 먼저 지정한다(윈도우 핸들 확보).
    FPanel.Parent := Self;
    DockMatchPPI(FPanel);
    FPanel.Align := alClient;

    { 주의: <b>가장자리 몇 픽셀을 창에게 남긴다.</b> 자식이 창의 모든 픽셀을 덮으면
      <c>WM_NCHITTEST</c> 가 창에 오지 않아 <b>마우스로 크기를 바꿀 수 없다</b>
      (프레임리스 창의 고전적 함정).
      여백만큼이 창 자신의 픽셀이 되어 아래 히트테스트가 가장자리로 답할 수 있다. }
    { 좌·우·아래는 운영체제 틀(창 바깥)이 맡으므로 위쪽만 남긴다(WMNCCalcSize). }
    FPanel.AlignWithMargins := True;
    FPanel.Margins.SetBounds(0, Sc(DOCK_FLOAT_BORDER), 0, 0);
    // 플로팅 상태에서는 패널 캡션바가 창 제목·이동 손잡이 역할을 한다.
    FPanel.ShowCaption := True;
    // 플로팅 중에는 캡션에 도크 복귀 버튼을 노출한다.
    FPanel.ShowDockButton := True;

    { 주의: 고정 핀은 감춘다 — 핀은 「도크에 고정할지, 가장자리로 접을지」를 정하는 것이라
      도크 밖에서는 가리킬 대상이 없다. 눌러도 아무 일이 없는 단추는 고장으로 읽힌다.
      도크로 돌아가면 DetachPanel 이 되살린다. }
    FPanel.ShowPinButton := False;
    // 창 크롬(bsNone)이 없으므로 경계가 보이도록 4방향 테두리를 켠다.
    FPanel.BorderEdges := [beTop, beBottom, beLeft, beRight];
    // 패널이 먼저 파괴될 수 있으므로 통지를 받아 참조를 끊는다.
    FPanel.FreeNotification(Self);
  end;
end;

procedure TDockFloatForm.DetachPanel;
begin
  if not Assigned(FPanel) then
  begin
    Exit;
  end;

  // 창이 파괴돼도 패널이 딸려가지 않도록 부모에서 떼어낸다(매니저가 다시 도크에 붙인다).
  FPanel.RemoveFreeNotification(Self);
  // 도크로 돌아가면 도크 복귀 버튼은 숨기고 고정 핀은 되살린다.
  FPanel.ShowDockButton := False;
  FPanel.ShowPinButton := True;

  { 크기 조절용으로 남겨 둔 가장자리 여백도 되돌린다 — 도크 안에서는 사이트가 자리를
    잡으므로 여백이 남으면 존마다 테두리만큼 어긋난다. }
  FPanel.AlignWithMargins := False;
  FPanel.Margins.SetBounds(0, 0, 0, 0);
  if FPanel.Parent = Self then
  begin
    FPanel.Parent := nil;
  end;

  FPanel := nil;
end;

procedure TDockFloatForm.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  // 담긴 패널이 파괴되면 참조를 끊는다(댕글링 방어).
  if (Operation = opRemove) and (AComponent = FPanel) then
  begin
    FPanel := nil;
  end;
end;

{$ENDREGION}

end.
