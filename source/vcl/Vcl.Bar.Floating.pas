{ 화면 위에 떠오르는 작은 툴바 — 고른 글 위의 서식 바(Typora·Notion), 그림 위의 도구
  팔레트처럼 <b>본문을 가리지 않고 잠깐 떠 있는</b> 명령 묶음을 담는 창이다.

  주의: <b>포커스를 <u>절대</u> 가져가지 않는다.</b> 이 창이 활성화되는 순간 편집기의 선택이
  풀리고(캐럿을 잃는다) 그러면 <b>띄운 까닭 자체가 사라진다</b>. 그래서 세 겹으로 막는다 —
  <c>WS_EX_NOACTIVATE</c>(생성), <c>CM_SHOWINGCHANGED</c> 재정의(띄울 때 VCL 기본
  <c>SW_SHOWNORMAL</c> 대신 <c>SW_SHOWNOACTIVATE</c>), <c>WM_MOUSEACTIVATE</c>(누를 때).
  <c>TPopupControl</c> 을 쓰지 않은 까닭도 같다 — 그쪽 <c>ShowAt</c> 은 <b>모달 루프</b>다.

  주의: <b>도구상자 창</b>(<c>WS_EX_TOOLWINDOW</c>) — 작업 표시줄에 뜨지 않고 Alt+Tab 에도
  끼지 않는다. 떠 있는 보조물이지 창이 아니다.

  주의: <b>무엇을 담을지는 밖에서 정한다.</b> 이 유닛은 명령을 모른다 — <c>Bar</c> 로
  <c>TToolBar</c> 를 그대로 내주므로 <c>AddButton</c>·<c>AddDropdown</c>·
  <c>AddSeparator</c> 등 툴바의 모든 API 를 쓸 수 있다.

  쓰는 모양:
  <code>
    FBar := TFloatingBar.CreateNew(Self);
    FBar.Bar.AddButton('format-bold', DoBold).Hint := '굵게';
    FBar.Bar.AddButton('format-italic', DoItalic).Hint := '기울임';
    FBar.Opacity := 235;          // 밑의 글이 살짝 비친다
    FBar.FitToContent;
    FBar.ShowAt(LSelectionRectOnScreen);
  </code> }
unit Vcl.Bar.Floating;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Bar;
{$ENDREGION}

type
  /// <summary>기준 사각형의 어느 쪽에 뜨는 것을 선호하는가.</summary>
  TFloatingBarSide = (
    fbsAbove,
    fbsBelow
  );

  /// <summary>
  ///   기준 사각형(고른 글·선택 영역·도형) 곁에 떠오르는 툴바 창.
  ///   포커스를 가져가지 않으므로 띄운 뒤에도 원래 컨트롤의 선택·캐럿이 그대로 남는다.
  /// </summary>
  TFloatingBar = class(TCustomWinForm)
  private
    { 띄울 모니터의 배율(ShowAt 이 정한다). 0 이면 아직 모른다 — CurrentPPI 를 쓴다. }
    FTargetPPI: Integer;
    FBar: TToolBar;
    FBarHeight: Integer;
    FGap: Integer;
    FOpacity: Byte;
    FPreferredSide: TFloatingBarSide;
    function  Sc(AValue: Integer): Integer;
    procedure SetOpacity(const AValue: Byte);
    procedure CMShowingChanged(var AMessage: TMessage); message CM_SHOWINGCHANGED;
    procedure WMMouseActivate(var AMessage: TWMMouseActivate); message WM_MOUSEACTIVATE;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure CreateWnd; override;
  public
    /// <summary>빈 툴바를 단 창을 만든다. <see cref="Bar"/> 로 채운 뒤
    ///   <see cref="FitToContent"/> 를 부른다.</summary>
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;

    /// <summary>담은 항목에 맞춰 창 크기를 맞춘다. 항목을 다 넣은 뒤 한 번 부른다.</summary>
    /// <remarks>폭은 툴바가 스스로 잰 <c>ContentWidth</c> 다 — 단추 수에 상수를 곱해
    ///   어림하면 드롭다운·콤보·구분선이 섞이는 순간 어긋난다.</remarks>
    procedure FitToContent;

    /// <summary>기준 사각형 곁에 띄운다. 선호하는 쪽에 자리가 없으면 반대쪽으로 뒤집는다.</summary>
    /// <param name="AAnchor">기준이 될 사각형 — <b>화면</b> 좌표.</param>
    /// <remarks>
    ///   주의: 기본이 <b>위</b>인 까닭: 아래에 띄우면 이어지는 문장을 덮어 무엇을 골랐는지
    ///   읽을 수 없다. 위에 자리가 모자랄 때만 아래로 간다.
    ///   주의: 모니터 작업 영역 밖으로 나가지 않게 가로·세로 모두 밀어 넣는다.
    /// </remarks>
    procedure ShowAt(const AAnchor: TRect);

    /// <summary>감춘다. 이미 감춰져 있으면 아무 일도 하지 않는다.</summary>
    procedure HideBar;

    /// <summary>담긴 툴바. 항목을 넣고 빼는 창구다.</summary>
    property Bar: TToolBar read FBar;
    /// <summary>창 높이(96DPI 기준 논리값). 기본 30.</summary>
    property BarHeight: Integer read FBarHeight write FBarHeight;
    /// <summary>기준 사각형과 창 사이 틈(96DPI 기준 논리값). 기본 8.</summary>
    /// <remarks>붙이면 고른 글의 윗변을 덮어 어디까지 골랐는지 안 보인다.</remarks>
    property Gap: Integer read FGap write FGap;
    /// <summary>불투명도(0~255). 기본 255(불투명).</summary>
    /// <remarks>
    ///   255 보다 작게 두면 밑의 글이 비쳐 <b>무엇을 골랐는지</b> 가려지지 않는다.
    ///   주의: 단추 그림까지 함께 옅어지므로 220 아래로는 잘 안 보인다.
    ///   0 은 <b>완전히 투명</b>해 눌러도 보이지 않는다 — 감출 때는 <see cref="HideBar"/> 다.
    /// </remarks>
    property Opacity: Byte read FOpacity write SetOpacity;
    /// <summary>기준 사각형의 어느 쪽을 선호하는가. 기본 <c>fbsAbove</c>(위).</summary>
    property PreferredSide: TFloatingBarSide read FPreferredSide write FPreferredSide;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  { 96DPI 기준 논리값 — 쓰는 자리에서 배율로 올린다. }
  BAR_H_96 = 30;
  GAP_96 = 8;

function DwmSetWindowAttribute(AWnd: HWND; AAttribute: DWORD; APValue: Pointer;
  ASize: DWORD): HRESULT; stdcall; external 'dwmapi.dll';

{$REGION 'TFloatingBar'}

constructor TFloatingBar.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited;

  BorderStyle := bsNone;
  Position := poDesigned;
  // 주의: fsStayOnTop 을 두지 않는다 — 시스템 전체 최상위가 되어 다른 앱의 창 위에도 뜬다.
  //   주 창을 소유자로 두므로(CreateParams·ShowAt) 최상위가 아니어도 자기 앱의 창 위에는 늘 붙어 있다.
  FBarHeight := BAR_H_96;
  FGap := GAP_96;
  FOpacity := 255;
  FPreferredSide := fbsAbove;
  Width := Sc(FBarHeight);
  Height := Sc(FBarHeight);

  FBar := TToolBar.Create(Self);
  FBar.Parent := Self;   // 주의: Parent 가 먼저다 — 핸들 없이는 이후가 성립하지 않는다.
  FBar.Align := alClient;
  FBar.TopLine := False;
  FBar.BottomLine := False;
end;

procedure TFloatingBar.CMShowingChanged(var AMessage: TMessage);
begin
  { 주의: <b><c>inherited</c> 를 부르지 않는다.</b> <c>TCustomWinForm</c> 의 기본은
    <c>ShowWindow(SW_SHOWNORMAL)</c> — 그것은 <b>창을 활성화</b>해 편집기의 선택을 푼다.
    자식 컨트롤을 만들고 보이게 하는 일은 이 메시지가 오기 <b>전에</b>
    <c>TWinControl.UpdateShowing</c> 이 이미 마쳤으므로, 여기서는 창만 올리면 된다.
    덤으로 <c>Application.UpdateVisible</c> 도 건너뛴다 — 보조물 하나 때문에 앱 창의
    작업 표시줄 표시가 흔들릴 이유가 없다. }
  if Showing then
  begin
    ShowWindow(Handle, SW_SHOWNOACTIVATE);
  end
  else
  begin
    ShowWindow(Handle, SW_HIDE);
  end;
end;

procedure TFloatingBar.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  { 주의: <b>활성화되지 않는 창</b> — 띄워도·눌러도 원래 컨트롤이 포커스를 잃지 않는다.
    주의: <b>도구상자</b> — 작업 표시줄·Alt+Tab 에 끼지 않는다. }
  AParams.ExStyle := AParams.ExStyle or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW;
  AParams.Style := AParams.Style and not WS_CAPTION or WS_POPUP;

  { 떠 있는 것처럼 보이게 그림자 한 겹 — 본문 위에 얹히므로 경계가 필요하다. }
  AParams.WindowClass.style := AParams.WindowClass.style or CS_DROPSHADOW;

  { 소유자를 두어 주 창 뒤로 숨지 않게 한다. }
  if Assigned(Application.MainForm) and Application.MainForm.HandleAllocated then
  begin
    AParams.WndParent := Application.MainForm.Handle;
  end;
end;

procedure TFloatingBar.CreateWnd;
begin
  inherited;

  { Windows 11 22000+ : 모서리 둥글게(DWMWA_WINDOW_CORNER_PREFERENCE=33, 3=약간 둥글게).
    작은 보조 창이라 큰 라운드(2)는 과하다. Windows 10 이하는 조용히 무시된다. }
  var LCorner: DWORD := 3;
  DwmSetWindowAttribute(Handle, 33, @LCorner, SizeOf(LCorner));

  { 핸들이 새로 생기면 레이어드 속성은 사라진다 — 다시 건다. }
  if FOpacity < 255 then
  begin
    AlphaBlend := True;
    AlphaBlendValue := FOpacity;
  end;
end;

procedure TFloatingBar.FitToContent;
begin
  var LW := FBar.ContentWidth;

  if LW < Sc(FBarHeight) then
  begin
    LW := Sc(FBarHeight);
  end;

  SetBounds(Left, Top, LW, Sc(FBarHeight));
end;

procedure TFloatingBar.HideBar;
begin
  if Visible then
  begin
    Visible := False;
  end;
end;

function TFloatingBar.Sc(AValue: Integer): Integer;
begin
  { 주의: 뜰 모니터의 배율로 잰다 — 핸들이 있으면 CurrentPPI 는 창이 <b>아직 있는</b> 모니터의 DPI 라, 배율이 다른 모니터로
    옮겨 띄울 때 높이·틈이 옛 배율로 정해졌다(창이 옮겨진 뒤의 WM_DPICHANGED 는 VCL 이 이미 같은 배율로 알아 무시한다). }
  var LPPI := FTargetPPI;
  if LPPI <= 0 then
  begin
    LPPI := CurrentPPI;
  end;

  Result := MulDiv(AValue, LPPI, 96);
end;

procedure TFloatingBar.SetOpacity(const AValue: Byte);
begin
  if FOpacity = AValue then
  begin
    Exit;
  end;

  FOpacity := AValue;

  { <c>AlphaBlend</c> 는 <c>SetLayeredWindowAttributes</c> 로 걸린다 — 핸들을 다시 만들지
    않으므로 떠 있는 중에 바꿔도 깜빡이지 않는다. }
  AlphaBlend := FOpacity < 255;
  AlphaBlendValue := FOpacity;
end;

procedure TFloatingBar.ShowAt(const AAnchor: TRect);
begin
  var LMon := Screen.MonitorFromPoint(AAnchor.TopLeft);

  { 주의: <c>CreateNew</c> 로 만든 폼은 PPI 가 96 에 머문다(부모도 .dfm 도 없어 VCL 이 맞춰 주지
    않는다) — 그대로 띄우면 고배율에서 툴바가 96DPI 크기로 뜨고 자기 <c>Sc()</c> 도 1배다.
    뜰 모니터의 배율로 먼저 맞추고 크기를 다시 잰다.
    주의: <b><c>CurrentPPI</c> 와 견주지 않는다</b>. 핸들이 있으면 <c>CurrentPPI</c> 는 VCL 이 쥔 배율이
    아니라 <b>창의 실제 DPI</b>(<c>GetDpiForWindow</c>)라, 창이 이미 그 모니터에 있으면 둘이 같아 보여
    <b>맞추기를 건너뛰고</b> VCL 의 배율은 96 에 남는다 — 단추 크기와 창 폭을 서로 다른 배율로 재게 된다.
    주의: <c>ScaleForPPI</c> 는 VCL 이 쥔 값과 같으면 스스로 아무것도 하지 않으므로 매번 불러도 된다. }
  if Assigned(LMon) and (LMon.PixelsPerInch > 0) then
  begin
    FTargetPPI := LMon.PixelsPerInch;
    ScaleForPPI(LMon.PixelsPerInch);
    FitToContent;
  end;

  var LGap := Sc(FGap);

  { 기준의 <b>가로 가운데</b>에 맞춘다 — 왼쪽 끝에 붙이면 긴 선택에서 눈과 멀어진다. }
  var LX := AAnchor.Left + (AAnchor.Width - Width) div 2;
  var LY := AAnchor.Top - Height - LGap;

  if FPreferredSide = fbsBelow then
  begin
    LY := AAnchor.Bottom + LGap;
  end;

  if Assigned(LMon) then
  begin
    var LWork := LMon.WorkareaRect;

    { 선호하는 쪽에 자리가 없으면 반대쪽으로 뒤집는다. }
    if (FPreferredSide = fbsAbove) and (LY < LWork.Top) then
    begin
      LY := AAnchor.Bottom + LGap;
    end
    else
    if (FPreferredSide = fbsBelow) and (LY + Height > LWork.Bottom) then
    begin
      LY := AAnchor.Top - Height - LGap;
    end;

    LX := EnsureRange(LX, LWork.Left, Max(LWork.Left, LWork.Right - Width));
    LY := EnsureRange(LY, LWork.Top, Max(LWork.Top, LWork.Bottom - Height));
  end;

  SetBounds(LX, LY, Width, Height);

  { 주의: 창은 아래에서 활성화하지 않고 올린다 — <c>Visible := True</c> 를 먼저 두면 <c>Show</c> 처럼 활성화해 편집기의
    선택이 풀린다. }
  HandleNeeded;

  { 주의: 소유자가 있어야 주 창 위에 붙는다 — 주 창 핸들이 생기기 전에 이 창이 만들어졌으면(CreateParams 가 소유자를
    못 걸었으면) 여기서 건다. 소유 창은 늘 소유자 위에 그려지고, 다른 앱이 앞에 오면 소유자와 함께 뒤로 간다. }
  if Assigned(Application.MainForm) and Application.MainForm.HandleAllocated and
    (Application.MainForm.Handle <> Handle) and (GetWindow(Handle, GW_OWNER) = 0) then
  begin
    SetWindowLongPtr(Handle, GWLP_HWNDPARENT, LONG_PTR(Application.MainForm.Handle));
  end;

  { 주의: HWND_TOPMOST 가 아니라 HWND_TOP 이다 — 최상위로 올리면 다른 앱의 창 위에도 뜬다. 자기 앱 안에서 맨 앞이면 된다. }
  SetWindowPos(Handle, HWND_TOP, LX, LY, Width, Height,
    SWP_NOACTIVATE or SWP_SHOWWINDOW);
  Visible := True;
end;

procedure TFloatingBar.WMMouseActivate(var AMessage: TWMMouseActivate);
begin
  { 주의: 누를 때도 활성화하지 않는다 — 단추를 누른 순간 원래 컨트롤의 선택이 풀리면
    그 단추가 무엇에 걸릴지가 사라진다. }
  AMessage.Result := MA_NOACTIVATE;
end;

{$ENDREGION}

end.
