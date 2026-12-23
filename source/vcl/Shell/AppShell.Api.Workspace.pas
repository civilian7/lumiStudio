/// <summary>
///   워크스페이스 서비스 계약 — 화면을 담는 호스트(메인과 떠 있는 창), 화면 옮기기, 배치 저장·복원.
/// </summary>
/// <remarks>
///   <para>모든 호스트는 같은 워크스페이스다. 호스트마다 배치 나무(<c>AppShell.LayoutTree</c>)를 갖고, 탭 하나가
///   화면 인스턴스 하나다. 호스트 ID 는 셸 코어의 작업 창 ID(<c>IAppShellWindows</c>)와 같다.</para>
///   <para>주의: 화면을 옮겨도 다시 만들지 않는다 — 인스턴스 ID·상태·구독이 그대로다. 작업 창 범위 컨텍스트는
///   화면을 따라가지 않고, 옮긴 뒤에는 새 호스트의 값을 본다.</para>
///   <para>주의: 이 유닛은 VCL 을 쓰지 않는다 — 호스트 창 자체는 셸(vclshell 패키지)이 만든다.</para>
///   <para>주의: 판 규칙 — 공개한 GUID·메서드 순서는 바꾸지 않는다. 늘리면 <c>I…2</c>.</para>
/// </remarks>
unit AppShell.Api.Workspace;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  AppShell.Api.Contrib,
  AppShell.Api.Session,
  AppShell.LayoutTree;
{$ENDREGION}

type
  /// <summary>화면을 놓을 자리의 종류.</summary>
  TDropKind = (
    /// <summary>그룹 안의 탭으로.</summary>
    sdkIntoGroup,
    /// <summary>그룹 옆에 새 그룹을 세워서.</summary>
    sdkSplitGroup,
    /// <summary>새 떠 있는 호스트로.</summary>
    sdkNewHost
  );

  /// <summary>화면을 어디에 놓을지(끌어 놓기·키보드 명령·복원이 함께 쓴다).</summary>
  TDropSpec = record
    /// <summary>종류.</summary>
    Kind: TDropKind;
    /// <summary>대상 그룹 번호(<c>sdkIntoGroup</c>·<c>sdkSplitGroup</c>). 0 이면 활성 그룹.</summary>
    GroupId: Integer;
    /// <summary>탭 자리(<c>sdkIntoGroup</c>). -1 이면 끝.</summary>
    Index: Integer;
    /// <summary>새 그룹이 설 쪽(<c>sdkSplitGroup</c>).</summary>
    Side: TLayoutSide;
    /// <summary>모니터 번호(<c>sdkNewHost</c>). -1 이면 커서가 있는 모니터.</summary>
    Monitor: Integer;
    /// <summary>새 호스트의 자리(<c>sdkNewHost</c>, 화면 좌표). 비면 원래 그룹 크기로 커서 자리에.</summary>
    Bounds: TRect;
    /// <summary>그룹 안에 탭으로 놓는다.</summary>
    class function IntoGroup(AGroupId: Integer = 0; AIndex: Integer = -1): TDropSpec; static;
    /// <summary>그룹 옆에 새 그룹을 세워 놓는다.</summary>
    class function SplitGroup(AGroupId: Integer; ASide: TLayoutSide): TDropSpec; static;
    /// <summary>새 떠 있는 호스트에 놓는다.</summary>
    class function NewHost(AMonitor: Integer = -1): TDropSpec; overload; static;
    /// <summary>새 떠 있는 호스트를 그 자리에 만들어 놓는다.</summary>
    class function NewHost(AMonitor: Integer; const ABounds: TRect): TDropSpec; overload; static;
  end;

  /// <summary>화면을 담는 최상위 창 하나(메인 또는 떠 있는 창).</summary>
  IWorkspaceHost = interface
    ['{C4C966A1-DC30-424A-AEB7-9CCE9493DB34}']
    /// <summary>호스트 ID(= 셸 코어의 작업 창 ID).</summary>
    function  Id: Integer;
    /// <summary>메인 셸 폼인가.</summary>
    function  IsMain: Boolean;
    /// <summary>지금 있는 모니터 번호.</summary>
    function  Monitor: Integer;
    /// <summary>담고 있는 화면 인스턴스 ID 들(배치 나무 차례).</summary>
    function  Screens: TArray<Integer>;
    /// <summary>앞으로 가져와 활성화한다.</summary>
    procedure Activate;
    /// <summary>
    ///   닫는다. 떠 있는 창이면 기본 정책대로 화면을 메인으로 돌려보낸다. 메인이면 앱을 끝내려 한다.
    ///   화면이 닫기를 거부하면 False.
    /// </summary>
    function  Close: Boolean;
  end;

  /// <summary>워크스페이스의 변화를 받는다.</summary>
  IWorkspaceNotifier = interface(INotifier)
    ['{AEBD1F9C-53FA-45B5-BE98-DDE961074090}']
    /// <summary>호스트가 생겼다.</summary>
    procedure HostCreated(const AHost: IWorkspaceHost);
    /// <summary>호스트가 닫히려 한다. <c>ACanClose</c> 를 False 로 두면 막는다.</summary>
    procedure HostClosing(const AHost: IWorkspaceHost; var ACanClose: Boolean);
    /// <summary>호스트가 닫혔다.</summary>
    procedure HostClosed(AHostId: Integer);
    /// <summary>화면이 다른 호스트로 옮겨졌다(같은 호스트 안 이동이면 두 ID 가 같다).</summary>
    procedure ScreenMoved(AInstanceId, AFromHostId, AToHostId: Integer);
    /// <summary>화면이 활성화됐다(호스트를 가로질러 마지막 것).</summary>
    procedure ScreenActivated(AInstanceId: Integer);
    /// <summary>배치를 되살렸다.</summary>
    procedure LayoutRestored;
  end;

  /// <summary>
  ///   (선택) 화면이 배치 저장에 실을 상태 — 화면이 구현한다. 다음 실행에서 같은 화면을 되살리면 받은 글을 돌려준다.
  /// </summary>
  /// <remarks>주의: 글에 개인정보·토큰을 넣지 않는다 — 배치 문서는 설정 파일에 평문으로 남는다.</remarks>
  IScreenState = interface
    ['{F6DA2869-F075-4DE5-9F2D-3317439833E3}']
    /// <summary>되살릴 때 필요한 상태(선택·스크롤 자리·고른 탭 등)를 글로 내놓는다. 없으면 빈 문자열.</summary>
    function  SaveState: string;
    /// <summary>저장했던 상태를 되돌린다. 모르는 모양이면 조용히 무시한다.</summary>
    procedure RestoreState(const AState: string);
  end;

  /// <summary>워크스페이스 — 화면 열기, 호스트, 옮기기, 배치.</summary>
  IWorkspaceServices = interface
    ['{084B640E-C50D-4624-BC43-2D5BCA4722DA}']
    /// <summary>실행 명세대로 화면을 열고 인스턴스 ID 를 돌려준다. 열지 못했으면 0.</summary>
    function  Open(const ASpec: TLaunchSpec): Integer;
    /// <summary>마지막으로 활성화된 화면. 없으면 0.</summary>
    function  ActiveScreen: Integer;
    /// <summary>마지막으로 활성화된 호스트.</summary>
    function  ActiveHost: IWorkspaceHost;
    /// <summary>열린 화면들.</summary>
    /// <param name="AAllHosts">True 면 모든 호스트, False 면 활성 호스트만.</param>
    function  Screens(AAllHosts: Boolean = True): TArray<Integer>;
    /// <summary>호스트 수(메인 포함).</summary>
    function  HostCount: Integer;
    /// <summary>그 번호의 호스트(0 이 메인).</summary>
    function  GetHost(AIndex: Integer): IWorkspaceHost;
    /// <summary>ID 로 호스트를 찾는다. 없으면 nil.</summary>
    function  FindHost(AHostId: Integer): IWorkspaceHost;
    /// <summary>화면이 든 호스트. 없으면 nil.</summary>
    function  HostOf(AInstanceId: Integer): IWorkspaceHost;
    /// <summary>빈 떠 있는 호스트를 만든다.</summary>
    /// <param name="AMonitor">모니터 번호. -1 이면 커서가 있는 모니터.</param>
    /// <param name="ARect">자리(화면 좌표). 비면 그 모니터 가운데.</param>
    function  NewHost(AMonitor: Integer; const ARect: TRect): IWorkspaceHost;
    /// <summary>화면을 다시 만들지 않고 옮긴다. 모달이 떠 있는 화면이면 <c>EShellError</c>.</summary>
    /// <param name="AInstanceId">옮길 화면.</param>
    /// <param name="AHost">놓을 호스트. <c>ADrop.Kind = sdkNewHost</c> 면 무시한다.</param>
    /// <param name="ADrop">놓을 자리.</param>
    procedure MoveScreen(AInstanceId: Integer; const AHost: IWorkspaceHost; const ADrop: TDropSpec);
    /// <summary>모든 호스트의 배치와 화면 목록을 JSON 으로. 개인정보·토큰은 싣지 않는다.</summary>
    function  SaveLayout: string;
    /// <summary>배치를 되살린다. 열지 못한 화면은 건너뛰고 경고로 돌려준다.</summary>
    function  RestoreLayout(const AJson: string): TArray<string>;
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: IWorkspaceNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);

    /// <summary>호스트들(0 이 메인).</summary>
    property Hosts[AIndex: Integer]: IWorkspaceHost read GetHost;
  end;

implementation

class function TDropSpec.IntoGroup(AGroupId, AIndex: Integer): TDropSpec;
begin
  Result := Default(TDropSpec);
  Result.Kind := sdkIntoGroup;
  Result.GroupId := AGroupId;
  Result.Index := AIndex;
  Result.Monitor := -1;
end;

class function TDropSpec.SplitGroup(AGroupId: Integer; ASide: TLayoutSide): TDropSpec;
begin
  Result := Default(TDropSpec);
  Result.Kind := sdkSplitGroup;
  Result.GroupId := AGroupId;
  Result.Index := -1;
  Result.Side := ASide;
  Result.Monitor := -1;
end;

class function TDropSpec.NewHost(AMonitor: Integer): TDropSpec;
begin
  Result := Default(TDropSpec);
  Result.Kind := sdkNewHost;
  Result.Index := -1;
  Result.Monitor := AMonitor;
end;

class function TDropSpec.NewHost(AMonitor: Integer; const ABounds: TRect): TDropSpec;
begin
  Result := NewHost(AMonitor);
  Result.Bounds := ABounds;
end;

end.
