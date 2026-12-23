/// <summary>
///   업무 앱 셸 계약 — 업무 화면·셸 코어·메인 UI 가 서로를 아는 유일한 방식.
/// </summary>
/// <remarks>
///   세 계약(설계: lumiworks docs/design/framework-design.md §4.6):
///   <list type="bullet">
///     <item><c>IAppShell</c> — 업무 화면 → 셸 코어. 업무 화면이 셸에 요청하는 <b>유일한 통로</b>.
///       업무 BPL 은 메인 폼 클래스를 참조하지 않는다.</item>
///     <item><c>IAppShellView</c> — 셸 코어 → 메인 UI. 메인 UI 변형(표준·고객 전용)이 구현한다.
///       셸 코어는 메인 UI 의 구체 클래스를 모른다.</item>
///     <item><c>IScreenHost</c> — 메인 UI ↔ 업무 화면. 화면이 담기는 그릇(탭·MDI 자식·떠 있는 창·
///       도킹 패널). 화면은 어떤 그릇인지 모른다.</item>
///   </list>
///   주의: 화면 간 요청은 <b>화면 인스턴스 ID</b> 로 주소를 정하고(Link 의 「이름 → 가장 최근 등록」
///   오배달 L-6 대체), 화면이 <b>선언한 명령만</b> 받는다. 대상이 없거나 선언되지 않은 명령이면
///   조용히 지나가지 않고 <c>EShellError</c> 를 낸다(L-7 대체).
///   이 유닛은 VCL 을 쓰지 않는다 — 셸 코어(<c>appshell</c> 패키지)는 UI 없이 시험된다.
/// </remarks>
unit AppShell.Intf;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Value,
  AppShell.EventBus,
  AppShell.Context;
{$ENDREGION}

const
  // 열거값은 별칭으로 따라오지 않는다 — 이 유닛만 쓰는 코드가 그대로 컴파일되게 잇는다.
  csSession = AppShell.Context.csSession;
  csWindow = AppShell.Context.csWindow;
  coNoReplay = AppShell.Context.coNoReplay;
  coWhenVisible = AppShell.Context.coWhenVisible;

type
  // 공유 컨텍스트의 본체는 core 의 AppShell.Context 다(TShellContext.Context 가 같은 것을 돌려준다).
  // 이 유닛만 쓰는 코드가 그대로 컴파일되게 이름을 잇는다.
  EShellError = AppShell.Context.EShellError;
  TContextScope = AppShell.Context.TContextScope;
  TContextKey = AppShell.Context.TContextKey;
  TContextChange = AppShell.Context.TContextChange;
  TContextChangeProc = AppShell.Context.TContextChangeProc;
  TContextGuardFunc = AppShell.Context.TContextGuardFunc;
  TContextOption = AppShell.Context.TContextOption;
  TContextOptions = AppShell.Context.TContextOptions;
  IShellContext = AppShell.Context.IShellContext;

  /// <summary>알림 종류.</summary>
  TNotifyKind = (nkInfo, nkSuccess, nkWarning, nkError);

  IAppShell = interface;

  /// <summary>업무 화면이 담기는 그릇. 메인 UI 가 만든다.</summary>
  IScreenHost = interface
    ['{95EDA4B6-4669-4117-A4A4-EC71344B8317}']
    /// <summary>이 그릇이 속한 작업 창.</summary>
    function  WindowId: Integer;
    /// <summary>그릇의 캡션(탭·창 제목)을 정한다.</summary>
    procedure SetCaption(const ACaption: string);
    /// <summary>앞으로 가져온다(탭 선택·창 활성화).</summary>
    procedure Activate;
    /// <summary>그릇을 닫는다(안의 화면도 해제). 셸 코어만 부른다.</summary>
    procedure Close;
  end;

  /// <summary>
  ///   셸이 다루는 업무 화면. 화면 쪽(폼 베이스 <c>TBizForm</c> 등)이 구현한다.
  /// </summary>
  IShellScreen = interface
    ['{A06D00A2-AD46-413C-B7E0-85A831127D10}']
    /// <summary>이 화면이 받는 명령 목록(대소문자 무시). 여기 없는 명령은 셸이 거부한다.</summary>
    function  DeclaredCommands: TArray<string>;
    /// <summary>선언한 명령을 처리한다. 응답은 <c>AResponse</c> 에 채운다.</summary>
    procedure HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
    /// <summary>닫아도 되는지(저장 확인 등). False 면 닫기를 취소한다.</summary>
    function  CanClose: Boolean;
    /// <summary>
    ///   셸이 이 화면을 인스턴스로 등록한 직후 부른다. 화면은 셸과 자기 ID 를 기억했다가, <b>스스로</b> 닫힐 때
    ///   (사용자가 창·탭을 닫음) <c>AShell.ScreenClosed(AInstanceId)</c> 로 알린다.
    /// </summary>
    procedure ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
  end;

  /// <summary>화면 ID 로 업무 화면을 만든다(업무 BPL 로딩·폼 생성은 구현 쪽 몫).</summary>
  IScreenFactory = interface
    ['{81947D9A-BC1E-4C13-BDAB-ECD93D3B813F}']
    /// <summary>화면 ID 로 업무 화면을 만든다. 만드는 방법은 구현 쪽 몫이다.</summary>
    function  CreateScreen(const AScreenId: string; const AHost: IScreenHost;
      const AParams: IValue): IShellScreen;
  end;

  /// <summary>화면 열기 권한 판정(로그인 세션의 화면 권한). 없으면 모두 허용.</summary>
  TScreenAuthorizer = reference to function(const AScreenId: string): Boolean;

  /// <summary>셸 코어 → 메인 UI. 메인 UI 변형이 구현한다.</summary>
  IAppShellView = interface
    ['{0B0800D7-7443-45BB-90B1-70B400A0B2F7}']
    /// <summary>작업 창 하나를 더 띄우고 그 ID 를 돌려준다(§4.6.2).</summary>
    function  CreateWindow: Integer;
    /// <summary>작업 창을 닫는다(그 안의 그릇은 셸 코어가 먼저 닫는다).</summary>
    procedure CloseWindow(AWindowId: Integer);
    /// <summary>그 작업 창에 화면 그릇을 하나 만든다.</summary>
    function  CreateScreenHost(AWindowId: Integer; const AScreenId: string): IScreenHost;
    /// <summary>알림 문구를 종류(nkInfo~nkError)에 맞게 띄운다.</summary>
    procedure ShowNotification(const AText: string; AKind: TNotifyKind);
    /// <summary>작업 창의 상태 막대 문구를 바꾼다.</summary>
    procedure SetStatusText(AWindowId: Integer; const AText: string);
  end;

  /// <summary>
  ///   업무 화면 → 셸 코어. 업무 화면이 셸에 요청하는 유일한 통로.
  /// </summary>
  IAppShell = interface
    ['{35BB4F84-AFD9-4CAB-8E5B-9DA4E95EF8C3}']
    /// <summary>셸이 가진 공유 상태(IShellContext)를 돌려준다.</summary>
    function  Context: IShellContext;
    /// <summary>
    ///   화면을 연다. 돌려주는 값은 <b>화면 인스턴스 ID</b> — 같은 화면을 여러 벌 열어도 각각 다르다.
    ///   권한이 없으면 <c>EShellError</c>.
    /// </summary>
    /// <param name="AWindowId">열 작업 창. 0 이면 마지막으로 만든(주) 작업 창.</param>
    function  OpenScreen(const AScreenId: string; const AParams: IValue = nil; AWindowId: Integer = 0): Integer;
    /// <summary>화면을 닫는다. 화면이 <c>CanClose=False</c> 면 닫지 않고 False.</summary>
    function  CloseScreen(AInstanceId: Integer): Boolean;
    /// <summary>
    ///   그 인스턴스에게 명령을 보내고 응답을 돌려준다. 인스턴스가 없거나 선언되지 않은 명령이면
    ///   <c>EShellError</c>(조용히 지나가지 않는다).
    /// </summary>
    function  Request(AInstanceId: Integer; const ACommand: string; const ARequest: IValue = nil): IValue;
    /// <summary>열려 있는 그 화면의 인스턴스 ID 들(열린 순서).</summary>
    function  FindScreens(const AScreenId: string): TArray<Integer>;
    /// <summary>인스턴스의 화면 ID. 없으면 빈 문자열.</summary>
    function  ScreenIdOf(AInstanceId: Integer): string;
    /// <summary>사용자에게 알림을 띄운다. 기본 종류는 nkInfo.</summary>
    procedure Notify(const AText: string; AKind: TNotifyKind = nkInfo);
    /// <summary>상태 막대 문구를 바꾼다. AWindowId 는 대상 작업 창(0 은 주 창).</summary>
    procedure SetStatusText(const AText: string; AWindowId: Integer = 0);
    /// <summary>
    ///   화면이 <b>스스로</b> 닫혔을 때(사용자가 탭 X 를 누름 등) 그릇이 알린다. 셸이 인스턴스를 정리한다.
    /// </summary>
    procedure ScreenClosed(AInstanceId: Integer);
  end;

  /// <summary>
  ///   (선택) 그릇의 내용(화면)을 해제하지 않고 다른 그릇으로 옮긴다 — 창 간 화면 이동(§4.6.2).
  ///   옛 그릇은 내용 없이 닫힌다. 그릇이 이것을 구현하지 않으면 셸은 화면을 옮기지 않는다(<c>EShellError</c>).
  /// </summary>
  IScreenHostTransfer = interface
    ['{8E2A090C-A178-4FE8-887E-DC0FC0A76C97}']
    /// <summary>이 그릇의 화면을 ATarget 그릇으로 옮긴다.</summary>
    procedure TransferTo(const ATarget: IScreenHost);
  end;

  /// <summary>작업 창의 위치·크기(화면 좌표, 최대화 전 크기).</summary>
  TShellWindowPlacement = record
    Left, Top, Width, Height: Integer;
    Maximized: Boolean;
    /// <summary>위치·크기·최대화 값으로 배치 레코드를 만든다.</summary>
    class function Make(ALeft, ATop, AWidth, AHeight: Integer; AMaximized: Boolean = False): TShellWindowPlacement; static;
    /// <summary>화면 좌표 사각형(Left·Top 에서 Width·Height 만큼).</summary>
    function BoundsRect: TRect;
  end;

  /// <summary>(선택) 메인 UI 의 창 배치 — 배치 저장·복원(§4.6.2).</summary>
  IAppShellViewLayout = interface
    ['{8D612406-66FD-4146-A7DF-26FBE8EB32AA}']
    /// <summary>작업 창의 현재 위치·크기·최대화 값을 돌려준다.</summary>
    function  GetPlacement(AWindowId: Integer): TShellWindowPlacement;
    /// <summary>작업 창의 위치·크기·최대화 값을 정한다.</summary>
    procedure SetPlacement(AWindowId: Integer; const APlacement: TShellWindowPlacement);
    /// <summary>모니터 작업 영역(작업 표시줄 제외). 주 모니터가 [0].</summary>
    function  MonitorWorkAreas: TArray<TRect>;
  end;

  /// <summary>
  ///   (선택) 작업 창 관리 — 셸 코어 <c>TAppShell</c> 가 구현한다. 메뉴·도구 막대·에이전트·MCP 가 쓴다.
  /// </summary>
  IAppShellWindows = interface
    ['{E09E7876-414F-4C4B-8F33-175FD3022757}']
    /// <summary>작업 창을 새로 열고 그 ID 를 돌려준다.</summary>
    function  OpenWindow: Integer;
    /// <summary>작업 창을 닫는다. 닫혔으면 True.</summary>
    function  CloseWindow(AWindowId: Integer): Boolean;
    /// <summary>열려 있는 작업 창 ID 들.</summary>
    function  WindowIds: TArray<Integer>;
    /// <summary>인스턴스가 있는 작업 창. 없으면 0.</summary>
    function  WindowOf(AInstanceId: Integer): Integer;
    /// <summary>그 작업 창의 화면 인스턴스(열린 순서).</summary>
    function  ScreensIn(AWindowId: Integer): TArray<Integer>;
    /// <summary>
    ///   화면을 다른 작업 창으로 옮긴다. 화면 객체·상태·인스턴스 ID·구독은 그대로다(다시 만들지 않는다).
    ///   주의: 작업 창 범위 컨텍스트는 화면을 따라가지 않는다 — 옮긴 뒤에는 새 창의 값을 본다.
    /// </summary>
    procedure MoveScreen(AInstanceId, ATargetWindowId: Integer);
    /// <summary>
    ///   작업 창 배치와 열린 화면 ID 를 JSON 으로. 주의: 화면 파라미터·컨텍스트는 저장하지 않는다(환자 등 개인정보가
    ///   디스크에 남지 않게, 다음 로그인 사용자에게 넘어가지 않게).
    /// </summary>
    function  SaveLayout: string;
    /// <summary>
    ///   저장한 배치를 되살린다: 창을 만들고(첫 창은 주 창을 쓴다), 위치를 지금 모니터에 맞춰 고치고(<c>FitPlacement</c>),
    ///   화면을 연다. 권한이 없거나 열지 못한 화면은 건너뛰고 경고로 돌려준다. 열려 있는 화면은 닫지 않는다.
    /// </summary>
    function  RestoreLayout(const AJson: string): TArray<string>;
  end;

/// <summary>
///   저장된 창 위치를 지금 모니터 구성에 맞춘다(모니터가 빠졌거나 해상도가 바뀐 경우). 창 윗부분(제목 막대 띠)이 어떤
///   작업 영역에 충분히 보이면 그 모니터에 두고 크기만 맞추고, 아니면 주 모니터 가운데로 옮긴다. 순수 함수.
/// </summary>
function FitPlacement(const APlacement: TShellWindowPlacement; const AWorkAreas: TArray<TRect>): TShellWindowPlacement;

implementation

uses
  System.Lang;

class function TShellWindowPlacement.Make(ALeft, ATop, AWidth, AHeight: Integer; AMaximized: Boolean): TShellWindowPlacement;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Width := AWidth;
  Result.Height := AHeight;
  Result.Maximized := AMaximized;
end;

function TShellWindowPlacement.BoundsRect: TRect;
begin
  Result := TRect.Create(Left, Top, Left + Width, Top + Height);
end;

function FitPlacement(const APlacement: TShellWindowPlacement; const AWorkAreas: TArray<TRect>): TShellWindowPlacement;
const
  GRAB_H = 30;        // 제목 막대 띠
  MIN_VISIBLE_W = 100;
  MIN_W = 200;
  MIN_H = 150;
begin
  Result := APlacement;
  if Length(AWorkAreas) = 0 then
    Exit;
  if Result.Width < MIN_W then Result.Width := MIN_W;
  if Result.Height < MIN_H then Result.Height := MIN_H;

  var LGrab := TRect.Create(Result.Left, Result.Top, Result.Left + Result.Width, Result.Top + GRAB_H);
  var LArea := -1;
  for var I := 0 to High(AWorkAreas) do
  begin
    var LCut := TRect.Intersect(LGrab, AWorkAreas[I]);
    if (LCut.Width >= MIN_VISIBLE_W) and (LCut.Height >= GRAB_H div 2) then
    begin
      LArea := I;
      Break;
    end;
  end;

  if LArea < 0 then
  begin
    { 어느 모니터에서도 잡을 수 없다 — 주 모니터 가운데. }
    var A := AWorkAreas[0];
    if Result.Width > A.Width then Result.Width := A.Width;
    if Result.Height > A.Height then Result.Height := A.Height;
    Result.Left := A.Left + (A.Width - Result.Width) div 2;
    Result.Top := A.Top + (A.Height - Result.Height) div 2;
    Exit;
  end;

  { 그 모니터 안으로 크기·위치를 맞춘다. }
  var A := AWorkAreas[LArea];
  if Result.Width > A.Width then Result.Width := A.Width;
  if Result.Height > A.Height then Result.Height := A.Height;
  if Result.Left + Result.Width > A.Right then Result.Left := A.Right - Result.Width;
  if Result.Top + Result.Height > A.Bottom then Result.Top := A.Bottom - Result.Height;
  if Result.Left < A.Left then Result.Left := A.Left;
  if Result.Top < A.Top then Result.Top := A.Top;
end;

end.
