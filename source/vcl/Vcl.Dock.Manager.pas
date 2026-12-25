unit Vcl.Dock.Manager;

{
  SC 도킹 컴포넌트 — 오케스트레이터.

  레이아웃 트리(Vcl.Dock.Layout)를 **단일 권위**로 삼아 화면을 구성한다.
    트리(리프)  ⟷  TDockSite   (존 컨테이너, 패널 2개↑면 탭)
    트리(분할)  ⟷  TDockSplitter (자식 사이 손잡이)
    패널 ID     ⟷  TDockPanel  (매니저가 레지스트리로 보유·소유)

  [배치 모델 — 절대 좌표]
  VCL Align 으로 배치하지 않는다. `Layout.Compute` 가 낸 사각형을 그대로 `SetBounds` 한다.
  이유: VCL 정렬을 쓰면 "트리"와 "VCL 정렬"이라는 두 권위가 생겨 어긋난다. 트리만이 권위여야
  T1 에서 단위테스트한 배분·히트테스트(T4 드래그 도킹이 쓸)가 화면과 일치한다.

  분할 손잡이는 자식 경계 위에 걸쳐 놓고, 양옆 자식을 손잡이 두께의 절반씩 물러나게 배치한다
  (레이아웃 계산은 손잡이를 모른 채 순수하게 유지된다).

  [수명 — 소유자는 언제나 VCL Owner 하나뿐]
  - 패널: **호출자가 지정한 Owner**(보통 폼)가 해제한다. 매니저는 등록만 받아 참조한다.
  - 사이트/손잡이: 매니저를 Owner 로 만들어지고 매니저가 해제될 때 함께 해제된다.
  - 패널의 콘텐츠 컨트롤: 패널도 매니저도 소유하지 않는다(호출자 몫).
  내부 목록(FPanels/FSites/FSplitters)은 전부 **비소유 인덱스**다. 목록도 소유하게 두면
  Owner 와 이중 해제되어 종료 시 EInvalidPointer 가 난다(실측으로 겪음).

  설계: LumiReport/docs/design/25-sc-docking-component.md §2·§3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.PageControl,
  Vcl.Dock.Types,
  Vcl.Dock.Layout,
  Vcl.Dock.Panel,
  Vcl.Dock.Site,
  Vcl.Dock.Splitter,
  Vcl.Dock.Guides,
  Vcl.Dock.DragGhost,
  Vcl.Dock.Float,
  Vcl.Dock.AutoHide,
  System.Json,   { 다중 호스트 레이아웃 직렬화 }
  System.Log;
{$ENDREGION}

resourcestring
  SDockHostNil = '도크 호스트가 nil 입니다.';
  SDockPanelIdEmpty = '패널 ID 가 비어 있습니다.';
  SDockAnchorPanelNotFound = '기준 패널을 레이아웃에서 찾을 수 없습니다: %s';
  SDockLayoutsParseFailed = '도킹 배치 저장값을 읽을 수 없습니다(올바른 JSON 객체가 아닙니다).';

type
  TDockManager = class;

  /// <summary>레이아웃이 바뀌었을 때(도킹/제거/접기/드래그 종료).</summary>
  TDockManagerEvent = procedure(ASender: TDockManager) of object;

  /// <summary>
  ///   드롭 허용 여부를 앱이 최종 결정한다. 패널·호스트 규칙을 모두 통과한 뒤에만 불린다.
  /// </summary>
  /// <param name="ASender">대상 호스트의 매니저.</param>
  /// <param name="APanel">끌고 있는 패널.</param>
  /// <param name="ATargetPanelId">붙일 기준 패널 ID(빈 도크면 빈 문자열).</param>
  /// <param name="AArea">붙일 방향.</param>
  /// <param name="AAllow">기본 True. False 로 두면 그 방향은 가이드에도 나오지 않는다.</param>
  TDockCanDockEvent = procedure(ASender: TDockManager; APanel: TDockPanel;
    const ATargetPanelId: string; AArea: TDockArea; var AAllow: Boolean) of object;

  /// <summary>
  ///   도크 매니저. 트리 · 패널 레지스트리 · 사이트/손잡이 컨트롤을 총괄한다.
  /// </summary>
  TDockManager = class(TComponent)
  strict private
    /// <summary>
    ///   살아 있는 모든 매니저. <b>매니저 사이로 패널을 옮기기 위해</b> 필요하다.
    /// </summary>
    /// <remarks>
    ///   주의: 한 매니저는 자기 호스트만 안다 — 이 목록이 없으면 커서가 다른 호스트 위에 있어도
    ///   그쪽 레이아웃을 물어볼 방법이 없어, 다른 호스트에 떨군 패널이 "대상 없음" 으로 판정돼
    ///   플로팅으로 떨어지거나 트리 밖에 남는다(사라진다).
    /// </remarks>
    class var FManagers: TList<TDockManager>;
    /// <summary>지금 열려 있는 끌기 세션 수(모든 매니저 합계).</summary>
    /// <remarks>
    ///   주의: 클래스 변수인 까닭 — 끄는 판은 한 매니저 것이지만 띠를 펼쳐야 하는 것은
    ///   <b>다른</b> 빈 호스트다. 그 호스트의 매니저는 남의 끌기를 알 길이 없다.
    /// </remarks>
    class var FDragSessions: Integer;
    class constructor CreateClass;
    class destructor DestroyClass;
  private
    type
      /// <summary>손잡이 ↔ 그것이 나누는 분할 노드와 왼쪽(위쪽) 자식 인덱스.</summary>
      TSplitterLink = record
        Node: TDockNode;
        ChildIndex: Integer;
      end;
  private
    FDragArea: TDockArea;
    FDragFloating: Boolean;      // 현재 드래그가 플로팅 창 이동인지
    FDragOffset: TPoint;         // 플로팅 창 좌상단 − 커서(창 이동 오프셋)
    FDragPanelId: string;
    FDragTargetId: string;
    FFloatOfPanel: TDictionary<string, TDockFloatForm>;
    FFloats: TObjectList<TDockFloatForm>;   // 비소유(창 Owner 는 매니저)
    FGuides: TDockGuides;
    FGhost: TDockDragGhost;    // 떼어내기 드래그 시 커서를 따라다니는 반투명 고스트
    FHiddenEdge: TDictionary<string, TDockArea>;   // 자동숨김 패널 → 접힌 에지
    FLastDock: TDictionary<string, TPair<string, TDockArea>>;   // 패널 → 마지막 도크 위치 힌트(기준 패널, 방향)
    FHost: TWinControl;
    FPoppedId: string;                        // 현재 팝아웃된 자동숨김 패널(없으면 '')
    FPopTimer: TTimer;                        // 팝아웃 중 커서 이탈 감시
    FShowAutoHideStrips: Boolean;
    FPopArmed: Boolean;
    FAppliedMinLeaf: Integer;                 // 배율에 맞춰 마지막으로 넣은 최소 영역 크기(처음은 기본값)                       // 펼친 판에 커서나 포커스가 한 번이라도 들어왔는지 — 그 전에는 접지 않는다
    FPreferredHideEdge: TDockArea;          // 호스트의 바깥 변 — 접을 변을 정할 때 이긴다(daNone 이면 가까운 변)
    FStrips: TDictionary<TDockArea, TAutoHideStrip>;
    FHostOldResize: TNotifyEvent;
    FLayout: TDockLayout;
    FLayoutLocked: Boolean;
    FPanels: TObjectList<TDockPanel>;          // 소유
    FSiteOfNode: TDictionary<TDockNode, TDockSite>;
    FSites: TObjectList<TDockSite>;            // 소유
    FSplitterLinks: TDictionary<TDockSplitter, TSplitterLink>;
    FSplitters: TObjectList<TDockSplitter>;    // 소유
    FSplitterSize: Integer;
    FTabPosition: TTabPosition;
    FCompactTabs: Boolean;
    FUpdating: Boolean;

    FDockGroup: string;
    /// <summary>
    ///   지금 끄는 판이 움직일 수 없어 이번 끌기를 통째로 무시하는 중인지.
    /// </summary>
    /// <remarks>
    ///   주의: 끌기 시작에서만 판정하고 이동·놓기는 이 표식만 본다 — 끄는 도중 잠금이 바뀌어도
    ///   시작에 가이드를 안 띄운 끌기가 놓을 때 갑자기 떼어지는 일이 없다.
    /// </remarks>
    FDragBlocked: Boolean;
    FDragCancelled: Boolean;   // 드래그 중 ESC — 놓아도 아무 일도 하지 않는다
    FInDragSession: Boolean;   // 이 매니저가 FDragSessions 를 하나 올려 둔 상태인지(짝 맞추기)
    FRescuing: Boolean;   // EnsureNoOrphanPanels 재진입 방지(구조 취소 시 무한 루프 차단)
    /// <summary>
    ///   <b>의도적으로 닫아 둔</b> 패널 ID. 안전망이 이것을 다시 끌어올리지 않게 한다.
    /// </summary>
    /// <remarks>
    ///   주의: "닫힘" 과 "사라짐" 은 구조적으로 <b>구분되지 않는다</b> — 둘 다 트리에도 없고 부모도
    ///   없다. 차이는 <b>의도</b>뿐이라 기록해 두는 수밖에 없다. 기록이 어긋나지 않도록
    ///   해제는 안전망이 한다: 패널이 트리·플로팅·스트립 중 어디든 들어가 있으면 그 순간
    ///   이 표시를 지운다(어느 경로로 돌아왔든 자동으로 맞는다).
    /// </remarks>
    FUndocked: TDictionary<string, Boolean>;
    /// <summary>
    ///   <b>한 번이라도 배치된 적 있는</b> 패널 ID. 안전망은 이 목록에 든 패널만 구조한다.
    /// </summary>
    /// <remarks>
    ///   주의: "등록은 됐지만 아직 배치 전" 은 <b>정상 상태</b>다 — 앱은 패널을 여러 개 등록해 두고
    ///   AddFirstPanel/DockPanel 로 하나씩 배치한다. 그 중간 단계를 "사라짐" 으로 보고 되살리면
    ///   <b>앱이 짜려던 배치가 통째로 뒤집힌다</b>(분할로 만들려던 것이 전부 탭이 됐다 —
    ///   UI 자동화 스크린샷이 잡아냈다). 잃어버린 패널은 정의상 <b>전에 배치돼 있었다</b>.
    /// </remarks>
    FEverPlaced: TDictionary<string, Boolean>;

    FOnCanDock: TDockCanDockEvent;
    FOnHostSync: TDockManagerEvent;
    FOnLayoutChanged: TDockManagerEvent;
    /// <summary>끌기 세션을 연다 — 세션 수를 올리고 모든 매니저에 OnHostSync 를 보낸다. 두 번 불러도 한 번이다.</summary>
    procedure BeginDragSession;
    /// <summary>끌기 세션을 닫는다(취소 포함) — 세션 수를 내리고 모든 매니저에 OnHostSync 를 보낸다.</summary>
    procedure EndDragSession;
    /// <summary>등록된 모든 판의 실제 보임을 다시 잰다(VCL 이 알려 주지 않는 경로를 메운다).</summary>
    procedure CheckShownAll;
    /// <summary>OnHostSync 를 낸다.</summary>
    procedure DoHostSync;
    /// <summary>살아 있는 모든 매니저에 OnHostSync 를 낸다.</summary>
    class procedure HostSyncAll;
    /// <summary>사람이 탭을 눌러 사이트의 활성 판이 바뀌었을 때 — 트리를 맞추고 보임을 다시 잰다.</summary>
    procedure HandleSiteActivePanelChanged(ASender: TDockSite);
    function  GetPanel(AIndex: Integer): TDockPanel;
    function  GetPanelCount: Integer;
    procedure HandleHostResize(ASender: TObject);
    /// <summary>패널 캡션의 닫기 — 도크 안이든 플로팅이든 같은 길로 보낸다.</summary>
    procedure HandlePanelCloseRequest(ASender: TDockPanel);
    procedure HandleSiteDragStart(ASender: TDockSite; APanel: TDockPanel; const AScreenPos: TPoint);
    procedure HandleSiteDragMove(ASender: TDockSite; APanel: TDockPanel; const AScreenPos: TPoint);
    procedure HandleSiteDragEnd(ASender: TDockSite; APanel: TDockPanel; const AScreenPos: TPoint);
    /// <summary>같은 탭 그룹 안 순서 변경을 트리에 반영한다.</summary>
    procedure HandleSiteReorder(ASender: TDockSite; APanel: TDockPanel; ANewIndex: Integer);
    procedure HandleSplitDrag(ASender: TDockSplitter; ADelta: Integer);
    procedure HandlePanelDragStart(ASender: TDockPanel; const AScreenPos: TPoint);
    procedure HandlePanelDragMove(ASender: TDockPanel; const AScreenPos: TPoint);
    procedure HandlePanelDragEnd(ASender: TDockPanel; const AScreenPos: TPoint);
    /// <summary>놓기 처리 본체 — 재도킹·이관·띄우기를 정한다. 끌기 세션은 부르는 쪽이 닫는다.</summary>
    procedure DropDraggedPanel(const AScreenPos: TPoint);
    procedure HandlePanelPin(ASender: TDockPanel);
    /// <summary>플로팅 창 캡션 더블클릭 — 마지막 도크 위치로 복귀시킨다.</summary>
    procedure HandlePanelCaptionDblClick(ASender: TDockPanel);
    /// <summary>캡션의 도크 복귀 버튼 — 마지막 도크 위치로 복귀시킨다.</summary>
    procedure HandlePanelRedock(ASender: TDockPanel);
    /// <summary>패널이 레이아웃을 떠나기 직전, 복귀용 위치 힌트(기준 패널·방향)를 기억한다.</summary>
    procedure RememberLocation(const APanelId: string);
    /// <summary>
    ///   <b>불변식 검사</b> — 등록된 패널은 반드시 셋 중 하나에 있어야 한다:
    ///   레이아웃 트리 · 플로팅 창 · 자동숨김 스트립. 어디에도 없으면 되살린다.
    /// </summary>
    /// <remarks>
    ///   주의: 도킹은 경로가 많아(드래그·탭 드래그·플로팅 복귀·이관·닫기·핀·레이아웃 복원)
    ///   한 곳만 빠뜨려도 패널이 화면에서 사라진다. 개별 경로를 다 고쳐도 <b>다음에 새로
    ///   추가되는 경로</b>가 또 같은 실수를 한다. 그래서 재배치 끝에서 한 번 훑어
    ///   "사라짐" 을 구조적으로 불가능하게 만든다. 정상 경로에서는 아무 일도 하지 않는다.
    /// </remarks>
    procedure EnsureNoOrphanPanels;
    /// <summary>실제 구조 작업. <see cref="EnsureNoOrphanPanels"/> 가 재진입 가드 안에서 부른다.</summary>
    procedure DoRescueOrphans;
    /// <summary>
    ///   화면 좌표를 품는 <b>다른</b> 매니저를 찾는다(자기 자신은 제외). 없으면 nil.
    /// </summary>
    /// <remarks>
    ///   주의: 끌고 있는 패널을 <b>인자로</b> 받는다 — <c>HandlePanelDragEnd</c> 는 맨 앞에서
    ///   <c>FDragPanelId</c> 를 비우므로, 필드에서 읽으면 언제나 nil 이 되어 어떤 호스트도
    ///   대상이 되지 못한다(자동화 테스트가 잡았다. 같은 실수를 <c>DropInfoAt</c> 에서도 했다).
    /// </remarks>
    function  ManagerAt(APanel: TDockPanel; const AScreenPos: TPoint): TDockManager;
    /// <summary>
    ///   그 지점이 <b>어떤 도크 호스트 위</b>이기라도 한지(받아 줄 수 있는지와 무관하게).
    /// </summary>
    function  HostOfAnyManagerAt(const AScreenPos: TPoint): Boolean;
    /// <summary>
    ///   이 매니저의 패널 하나를 <b>다른 매니저로 이관</b>한다(등록·레이아웃·이벤트 배선까지).
    /// </summary>
    /// <remarks>
    ///   대상 매니저에서 붙일 자리를 찾지 못하면 첫 패널로 넣는다 — 어떤 경로로도 패널이
    ///   트리 밖에 남지 않게 한다(패널이 사라지는 유일한 원인이었다).
    /// </remarks>
    /// <param name="APanelId">옮길 패널 ID.</param>
    /// <param name="ATarget">받을 매니저.</param>
    /// <param name="AScreenPos">드롭 지점(대상 존 판정에 쓴다).</param>
    procedure TransferPanelTo(const APanelId: string; ATarget: TDockManager;
      const AScreenPos: TPoint);
    /// <summary>
    ///   이 호스트가 그 패널을 <b>받을 수 있는지</b>(패널의 AllowedGroups ↔ 호스트 DockGroup).
    /// </summary>
    function  AcceptsPanel(APanel: TDockPanel): Boolean;
    /// <summary>
    ///   이 호스트에서 그 패널에 실제로 허용되는 방향 집합. 받을 수 없으면 빈 집합.
    /// </summary>
    /// <remarks>
    ///   패널의 <c>AllowedAreas</c> 로 시작해 호스트 수용 여부·<c>OnCanDock</c> 이벤트로 좁힌다.
    ///   드래그 가이드는 이 집합만 그린다 — 화면에 보이는 것과 실제로 붙는 곳이 항상 같다.
    /// </remarks>
    /// <param name="APanel">끌고 있는 패널.</param>
    /// <param name="ATargetPanelId">기준 패널 ID.</param>
    /// <returns>허용 방향 집합.</returns>
    function  AllowedAreasFor(APanel: TDockPanel; const ATargetPanelId: string): TDockAreas;
    /// <summary>노드 아래 첫 패널 ID(재귀). 없으면 ''.</summary>
    function  FirstPanelOf(ANode: TDockNode): string;
    /// <summary>패널이 속한 존에서 그 패널을 활성 탭으로 만든다.</summary>
    procedure ActivatePanel(const APanelId: string);
    procedure HandleStripTabClick(ASender: TAutoHideStrip; const APanelId: string);
    procedure HandlePopTimer(ASender: TObject);
    /// <summary>레이아웃 노드가 해제되기 직전 — 그 노드로 만든 매핑(사이트·손잡이 링크)을
    ///   dangling 이 되기 전에 정리한다.</summary>
    procedure HandleNodeDestroying(ANode: TDockNode);
    /// <summary>패널을 자동숨김한다 — 도크에서 빼서 에지 스트립으로 접는다.</summary>
    /// <param name="APanelId">접을 판 ID. 트리에 있어야 한다.</param>
    /// <param name="AEdge">접을 에지. daNone 이면 존에서 가장 가까운 에지.</param>
    procedure HidePanelToEdge(const APanelId: string; AEdge: TDockArea = daNone);
    /// <summary>
    ///   접을 에지를 판의 허용 방향에 맞춘다. 원하는 에지가 막혔으면 허용된 에지 중 첫째,
    ///   하나도 없으면 daNone.
    /// </summary>
    function  ResolveHideEdge(APanel: TDockPanel; AEdge: TDockArea): TDockArea;
    /// <summary>
    ///   복원 전에 띄운 창·자동 숨김을 모두 거둔다. 거둔 판은 「닫힘」으로 표시해 안전망이
    ///   복원 도중에 끌어올리지 않게 한다. 배치는 다시 하지 않는다.
    /// </summary>
    procedure ClearDetachedForLoad;
    /// <summary>
    ///   판 하나를 이 매니저의 모든 자리(트리·띄운 창·자동 숨김)와 등록에서 뺀다 — 다른 매니저로
    ///   소속을 옮기기 직전에 쓴다(끌어 놓기 이관·배치 복원).
    /// </summary>
    procedure ForgetPanel(const APanelId: string);
    /// <summary>판을 담은 띄운 창을 거둔다(판은 창에서 떼어 남긴다).</summary>
    /// <returns>거둘 창이 있었으면 True.</returns>
    function  DiscardFloat(const APanelId: string): Boolean;
    /// <summary>
    ///   어느 자리(트리·띄운 창·자동 숨김)에도 없는 등록 판을 「닫힘」으로 다시 표시한다.
    /// </summary>
    /// <remarks>
    ///   주의: 표시하지 않으면 안전망이 사라진 판으로 보고 억지로 되살려, 복원한 배치가 저장한
    ///   것과 달라진다.
    /// </remarks>
    procedure RecomputeUndocked;
    /// <summary>자동숨김 패널을 에지에서 팝아웃한다(임시 표시).</summary>
    procedure PopOutPanel(const APanelId: string);
    /// <summary>팝아웃을 접는다(패널은 여전히 자동숨김 상태, 스트립 탭만 남음).</summary>
    procedure CollapsePopout;
    /// <summary>사라진 패널을 자동 숨김 목록·펼친 판에서 거둔다.</summary>
    procedure ForgetHiddenPanel(const APanelId: string);
    /// <summary>자동숨김 패널을 도크로 복귀시킨다(핀).</summary>
    procedure RestoreHidden(const APanelId: string);
    /// <summary>에지별 스트립 탭을 현재 숨김 목록으로 다시 채운다.</summary>
    procedure RebuildStrips;
    /// <summary>에지 스트립을 얻는다(없으면 만든다).</summary>
    function  StripFor(AEdge: TDockArea): TAutoHideStrip;
    /// <summary>존 사각형이 호스트 안에서 가장 가까운 에지.</summary>
    function  NearestEdge(const AZone: TRect): TDockArea;
    /// <summary>드래그 중 커서(스크린) 아래의 드롭 판정 — 기준 존·프리뷰·방향을 낸다.
    ///   드래그 중인 패널 자신이 유일한 존은 대상에서 제외한다(자기 위로 못 놓음).</summary>
    /// <returns>유효한 드롭 대상을 찾았으면 True.</returns>
    /// <remarks>
    ///   주의: 끌고 있는 패널을 <b>인자로</b> 받는다 — 다른 매니저에게 물을 때(호스트 간 이동)
    ///   그쪽 <c>FDragPanelId</c> 는 비어 있어서, 필드에서 읽으면 언제나 "대상 없음" 이 된다.
    /// </remarks>
    function  DropInfoAt(APanel: TDockPanel; const AScreenPos: TPoint;
      out AZoneScreen, APreviewScreen: TRect; out AArea: TDockArea; out ATargetId: string;
      out AAllowed: TDockAreas): Boolean;
    /// <summary>존 사각형 + 방향 → 프리뷰 사각형(클라이언트 좌표).</summary>
    function  PreviewRectFor(const AZone: TRect; AArea: TDockArea): TRect;
    /// <summary>방향에 따라 프리뷰를 잴 <b>기준 사각형</b>을 고른다(클라이언트 좌표).</summary>
    /// <remarks>
    ///   주의: 바깥 네 방향은 <b>도크 사이트 전체</b>가 기준이다 — <c>DockPanel</c> 이 그렇게
    ///   붙이기 때문이다. 여기서 잎을 기준으로 재면 <b>보여 준 자리와 붙는 자리가 갈린다</b>.
    ///   가운데(탭 합류)만 커서가 얹힌 잎이 기준이다.
    /// </remarks>
    function  PreviewBaseClient(const AZoneClient: TRect; AArea: TDockArea): TRect;
    /// <summary>방향이 바뀌었을 때 프리뷰만 다시 잡는다(화면 좌표 입출력).</summary>
    procedure RecomputePreview(const AZoneScreen: TRect; AArea: TDockArea;
      var APreviewScreen: TRect);
    /// <summary>커서가 다이아몬드 칸 위면 그 칸이 방향을 정한다(가장자리 근접 판정보다 우선).</summary>
    /// <param name="AScreenPos">판정 기준점 — <b>커서</b>다. 끌리는 창의 모서리가 아니다.</param>
    /// <param name="AZoneOwner">존·프리뷰 좌표계를 가진 매니저. 다른 도크로 옮길 땐 그쪽이다.</param>
    /// <remarks>
    ///   주의: <b>이 판정을 두 갈래가 함께 쓴다</b> — 같은 호스트 위(HandlePanelDragMove 끝부분)와
    ///   다른 호스트 위(중간 분기·TransferPanelTo). 한쪽에만 두면
    ///   <b>다른 도크로 옮기는 드래그는 칸을 눌러도 방향이 안 먹는다</b>. 그리는 자리와 맞히는
    ///   자리를 <c>TDockGuides.CellRect</c> 한 곳에서 내는 것과 같은 이유다 —
    ///   같은 판단을 두 곳에 두면 갈라진다.
    /// </remarks>
    procedure ApplyGuideCell(const AScreenPos: TPoint; AZoneOwner: TDockManager;
      const AZoneScreen: TRect; var AArea: TDockArea; var APreviewScreen: TRect;
      const AAllowed: TDockAreas);
    /// <summary>커서(스크린)가 도크 호스트 영역 안인지.</summary>
    function  PointOverHost(const AScreenPos: TPoint): Boolean;
    /// <summary>패널을 떼어내 커서 근처에 플로팅 창으로 띄운다.</summary>
    procedure FloatPanelAt(const APanelId: string; const AScreenPos: TPoint);
    /// <summary>플로팅 창의 패널을 도크로 되돌리고 창을 해제한다.</summary>
    procedure RedockFloating(const APanelId, ATargetId: string; AArea: TDockArea);
    /// <summary>사용하지 않게 된 사이트/손잡이를 해제한다(트리에 대응 노드가 없는 것들).</summary>
    procedure PruneControls(AUsedSites: TList<TDockSite>; AUsedSplitters: TList<TDockSplitter>);
    /// <summary>노드에 대응하는 사이트를 얻는다(없으면 만든다).</summary>
    function  SiteFor(ANode: TDockNode): TDockSite;
    /// <summary>손잡이 하나를 얻는다(풀에서 재사용하거나 새로 만든다).</summary>
    function  TakeSplitter(AIndex: Integer): TDockSplitter;
    /// <summary>노드를 재귀 배치한다. AUsed* 에 이번에 쓴 컨트롤을 기록한다.</summary>
    procedure PlaceNode(ANode: TDockNode; AUsedSites: TList<TDockSite>;
      AUsedSplitters: TList<TDockSplitter>; var ASplitterIndex: Integer);
    /// <summary>분할 축 방향 길이.</summary>
    function  AxisExtent(const ARect: TRect; AOrientation: TDockOrientation): Integer;
    procedure SetLayoutLocked(AValue: Boolean);
    procedure SetTabPosition(AValue: TTabPosition);
    procedure SetCompactTabs(AValue: Boolean);
    procedure SetShowAutoHideStrips(AValue: Boolean);
    /// <summary>등록된 모든 판의 핀 단추를 지금의 움직임 허용 상태에 맞춘다.</summary>
    /// <remarks>
    ///   주의: 띄운 창 안의 판은 늘 감춘다(Vcl.Dock.Float 의 규칙과 같다). 자동 숨김으로 접힌 판은
    ///   잠가도 남긴다 — 핀이 도크로 되돌리는 유일한 단추라, 감추면 그 판은 잠금을 풀 때까지
    ///   가장자리에 갇힌다.
    ///   주의: 띄운 창에서 도크로 돌아올 때 <c>DetachPanel</c> 이 핀을 무조건 되살리므로
    ///   <see cref="Relayout"/> 끝에서도 부른다.
    /// </remarks>
    procedure SyncPinButtons;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    /// <summary>펼친 판을 접을 때인지 — 커서 이탈 감시 타이머가 부른다.</summary>
    /// <param name="ACursor">화면 좌표의 커서 위치.</param>
    /// <returns>접어야 하면 True.</returns>
    /// <remarks>
    ///   주의: 커서만 보지 않는다 — 판 안에 포커스가 있거나, 끌기·누름이 진행 중이면(캡처·왼쪽 단추) 둔다. 커서만
    ///   보면 판 가장자리 밖으로 펼친 콤보 목록에 올라가거나, 제목줄을 끌어 다시 붙이거나, 글을 끌어 고르는 도중에
    ///   판이 사라졌다. 코드(<c>ShowPanel</c>·<c>PopOut</c>)로 편 판은 커서가 다른 곳에 있으므로, 커서나 포커스가 한 번
    ///   들어오기 전에는 접지 않는다(그러지 않으면 첫 틱에 접혀 깜박이고 끝났다).
    /// </remarks>
    function  ShouldCollapsePopout(const ACursor: TPoint): Boolean;
    /// <summary>레이아웃 변경 통지.</summary>
    procedure DoLayoutChanged; virtual;
  public
    /// <summary>
    ///   저장된 띄운 창 사각형을 화면 안으로 들인다 — 어느 모니터와도 겹치지 않으면 주 모니터 작업 영역 가운데로,
    ///   걸쳐 있어도 제목줄이 잡히지 않으면 그 모니터 작업 영역 안으로 당긴다.
    /// </summary>
    /// <param name="ABounds">저장된 사각형(화면 좌표).</param>
    /// <returns>화면 안의 사각형. 이미 괜찮으면 그대로.</returns>
    /// <remarks>
    ///   크기는 지키고, 작업 영역보다 크면 작업 영역에 맞춰 줄인다. 모니터를 떼어 낸 뒤 연
    ///   경우 창이 보이지 않는 곳에 뜨는 것을 막는다.
    /// </remarks>
    class function OnScreenBounds(const ABounds: TRect): TRect;
    /// <summary>매니저를 만든다. AHost 의 클라이언트 영역 전체를 도크 영역으로 쓴다.</summary>
    /// <param name="AHost">도크 존들을 담을 컨테이너. 이 컨트롤을 Owner 로 삼는다.</param>
    constructor Create(AHost: TWinControl); reintroduce;
    destructor Destroy; override;

    /// <summary>패널을 매니저에 등록한다. **소유권은 옮겨지지 않는다** — 패널 수명은
    ///   호출자가 지정한 Owner 가 관리한다. 아직 화면에 배치되지는 않는다.</summary>
    procedure RegisterPanel(APanel: TDockPanel);
    /// <summary>등록된 패널을 ID 로 찾는다(없으면 nil).</summary>
    function  FindPanel(const APanelId: string): TDockPanel;

    /// <summary>첫 패널을 빈 레이아웃에 넣는다.</summary>
    procedure AddFirstPanel(const APanelId: string);
    /// <summary>패널을 기준 패널이 있는 존에 도킹한다.</summary>
    /// <param name="ATargetPanelId">기준 패널 ID(그 패널이 속한 존이 분할/합류 대상).</param>
    /// <param name="AArea">붙일 방향. daCenter 면 탭으로 합류.</param>
    /// <param name="APanelId">도킹할 패널 ID.</param>
    /// <exception cref="EDockError">기준 패널을 찾을 수 없을 때.</exception>
    procedure DockPanel(const ATargetPanelId: string; AArea: TDockArea; const APanelId: string);
    /// <summary>사람이 <b>끌어다 놓은</b> 결과로 도킹한다 — 바깥 방향은 사이트 가장자리.</summary>
    /// <remarks>
    ///   주의: <c>DockPanel</c> 과 <b>일부러 다른</b> 규칙이다. 그쪽은 앱이 초기 배치를 짤 때 쓰는
    ///   <b>잎 기준</b>이고, 이쪽은 다이아몬드가 가리키는 <b>사이트 기준</b>이다.
    ///   한 메서드로 합치면 셸의 초기 도구창 배치가 통째로 달라진다.
    /// </remarks>
    procedure DockPanelDropped(const ATargetPanelId: string; AArea: TDockArea;
      const APanelId: string);
    /// <summary>
    ///   <b>모든 도크 호스트</b>의 레이아웃과 패널 소속을 한 문자열(JSON)로 저장한다.
    /// </summary>
    /// <remarks>
    ///   주의: 패널을 호스트 사이로 옮길 수 있게 되면서 <b>매니저별 SaveLayout 만으로는 부족</b>해졌다 —
    ///   어느 패널이 어느 호스트에 있었는지가 빠지기 때문이다. 이 함수는 호스트를 그 이름
    ///   (<c>DockGroup</c>, 없으면 호스트 컴포넌트 <c>Name</c>)으로 구분해 함께 저장한다.
    ///   복원은 <see cref="LoadAllLayouts"/> 가 같은 키로 되돌린다.
    /// </remarks>
    /// <returns>JSON 문자열. <see cref="SaveLayouts"/> 에 살아 있는 매니저 전부를 넘긴 것과 같다.</returns>
    class function  SaveAllLayouts: string;
    /// <summary>
    ///   <see cref="SaveAllLayouts"/> 로 저장한 상태를 되돌린다. 패널이 다른 호스트에 있었으면
    ///   <b>그 호스트로 옮긴 뒤</b> 각자의 레이아웃을 복원한다.
    /// </summary>
    /// <param name="AText">SaveAllLayouts 가 만든 JSON.</param>
    /// <exception cref="EDockError">AText 가 JSON 객체가 아닐 때.</exception>
    class procedure LoadAllLayouts(const AText: string);
    /// <summary>
    ///   넘긴 매니저들의 배치를 한 문자열(JSON)로 저장한다 — 트리, 소속 판 목록, 띄운 창의
    ///   화면 사각형, 자동 숨김 판과 그 에지까지.
    /// </summary>
    /// <remarks>
    ///   호스트 하나의 모양:
    ///   <c>{"key":…,"layout":"{트리}","panels":[…],"floats":[{"id","l","t","w","h"}],"hidden":[{"id","edge"}]}</c>.
    ///   트리 크기는 96dpi 논리값이다(호스트의 지금 배율에서 환산). 띄운 창 좌표는 <b>화면 물리 px</b>
    ///   그대로다 — 모니터 배치를 되돌리는 값이라 논리값으로 바꾸지 않는다.
    ///   넘기지 않은 매니저는 저장하지 않는다.
    /// </remarks>
    /// <param name="AManagers">저장할 매니저들. nil 항목은 건너뛴다.</param>
    /// <returns>JSON 문자열(<c>{"hosts":[…]}</c>).</returns>
    class function  SaveLayouts(const AManagers: TArray<TDockManager>): string;
    /// <summary>
    ///   <see cref="SaveLayouts"/> 로 저장한 배치를 넘긴 매니저들에 되돌린다.
    /// </summary>
    /// <remarks>
    ///   순서: 저장본에 있는 매니저의 띄운 창·자동 숨김을 거두고 → 판 소속을 옮기고 →
    ///   트리를 읽고 → 띄운 창을 다시 띄우고(어느 모니터와도 겹치지 않으면 주 모니터 작업
    ///   영역 안으로 옮긴다) → 자동 숨김을 되돌린다.
    ///   저장본에 키가 없는 매니저는 건드리지 않는다. <c>"layout":""</c> 는 「트리 없음」이라 트리를
    ///   그대로 둔다. 등록되지 않은 판 ID 는 조용히 버린다.
    ///   띄우기는 <see cref="FloatPanel"/> 규칙을 따르므로 움직일 수 없는 판은 제자리에 남는다.
    ///   자동 숨김은 <see cref="AutoHideTo"/> 로 되돌리므로 잠금과 무관하다.
    /// </remarks>
    /// <param name="AManagers">되돌릴 매니저들. 키(<see cref="LayoutKey"/>)로 저장본과 짝짓는다.</param>
    /// <param name="AText">SaveLayouts 가 만든 JSON. 빈 문자열이면 아무 일도 하지 않는다.</param>
    /// <exception cref="EDockError">AText 가 JSON 객체가 아니거나 트리가 깨졌을 때.</exception>
    class procedure LoadLayouts(const AManagers: TArray<TDockManager>; const AText: string);
    /// <summary>이 매니저를 식별하는 키(DockGroup → 호스트 Name → 빈 문자열).</summary>
    function  LayoutKey: string;
    /// <summary>
    ///   판을 레이아웃에서 뺀다(「닫힘」). 도킹·띄움·자동 숨김 어느 상태에서든 화면에서 거둔다.
    ///   판 객체는 남아 <see cref="ShowPanel"/> 로 다시 열 수 있다.
    /// </summary>
    /// <param name="APanelId">닫을 판 ID.</param>
    /// <returns>어딘가에서 거뒀으면 True.</returns>
    function  UndockPanel(const APanelId: string): Boolean;
    /// <summary>
    ///   판의 소속을 다른 매니저로 옮긴다 — 이 매니저의 모든 자리(트리·띄운 창·자동 숨김)에서
    ///   빼고 대상에 <b>등록만</b> 한다.
    /// </summary>
    /// <remarks>
    ///   배치는 하지 않는다. 호출자가 대상의 <see cref="AddFirstPanel"/>·<see cref="DockPanel"/>
    ///   로 자리를 정한다(정하기 전까지 대상에서 「닫힘」이라 안전망이 끌어올리지 않는다).
    ///   프로그램이 배치를 짜는 경로라 <see cref="LayoutLocked"/>·<c>Movable</c>·<c>AllowedGroups</c>
    ///   를 보지 않는다 — 사람이 끄는 이동은 여전히 그 규칙을 따른다.
    ///   판이 이 매니저에 없거나 대상이 nil·자신이면 아무 일도 하지 않는다.
    /// </remarks>
    /// <param name="APanelId">옮길 판 ID.</param>
    /// <param name="ATarget">새 소속 매니저.</param>
    procedure MovePanelTo(const APanelId: string; ATarget: TDockManager);
    /// <summary>
    ///   판을 이 매니저에서 <b>완전히</b>뺀다 — 모든 자리(트리·띄운 창·자동 숨김)·복귀 기억·등록·사건 배선을 걷는다.
    ///   판을 풀기 직전에 쓴다.
    /// </summary>
    /// <remarks>
    ///   주의: 판 객체는 풀지 않는다(수명은 판의 Owner 가 진다). 그냥 풀어 버리면 트리·복귀 기억에 ID 가 남아 다음
    ///   배치 되읽기가 없는 판을 찾아 어긋난다.
    /// </remarks>
    /// <param name="APanelId">뺄 판 ID.</param>
    /// <returns>등록된 판이었으면 True.</returns>
    function  UnregisterPanel(const APanelId: string): Boolean;

    /// <summary>패널이 현재 화면에 있는지(도킹됐거나 플로팅 중).</summary>
    function  IsPanelVisible(const APanelId: string): Boolean;
    /// <summary>패널을 마지막 도크 위치로 되돌린다. 플로팅 중이면 창을 닫고 도킹하고,
    ///   닫혀 있으면(레이아웃·플로팅 모두 없음) 기억된 위치(없으면 폴백)로 재도킹한다.
    ///   이미 도킹돼 있으면 활성 탭으로 만든다.</summary>
    procedure RedockToLast(const APanelId: string);
    /// <summary>
    ///   패널을 화면에 보이게 한다 — 어느 상태에 있든 그 상태를 지키며 앞으로 낸다.
    ///   도킹돼 있으면 활성 탭으로, 자동 숨김이면 가장자리에서 펼치고, 띄워져 있으면 창을
    ///   앞으로, 닫혀 있으면 마지막 도크 자리로 되붙인다.
    /// </summary>
    /// <param name="APanelId">보일 판 ID. 등록되지 않았으면 아무 일도 하지 않는다.</param>
    procedure ShowPanel(const APanelId: string);
    /// <summary>패널 하나를 다른 매니저의 패널 옆(AArea, daCenter 면 탭)으로 옮긴다 — 프로그램이 짜는
    ///   배치용(끌어다 놓기는 TransferPanelTo).</summary>
    procedure MovePanelTo(const APanelId: string; ATarget: TDockManager; const ATargetPanelId: string; AArea: TDockArea);
    /// <summary>
    ///   판을 지정한 화면 사각형의 떠 있는 창으로 띄운다. 도킹돼 있으면 마지막 자리를
    ///   기억한 뒤 트리에서 빼고, 자동 숨김이면 가장자리에서 거둔다.
    /// </summary>
    /// <remarks>
    ///   <see cref="IsMovable"/> 가 False 거나 판의 <c>AllowFloat</c> 가 False 면 아무 일도
    ///   하지 않는다(판은 제자리에 남는다). 이미 떠 있으면 그대로 둔다.
    ///   캡션을 도크 밖으로 끌어 놓을 때도 이 길을 탄다.
    /// </remarks>
    /// <param name="APanelId">띄울 판 ID.</param>
    /// <param name="AScreenBounds">창이 놓일 화면 좌표 사각형(px).</param>
    procedure FloatPanel(const APanelId: string; const AScreenBounds: TRect);
    /// <summary>트리에 판이 하나도 없으면 True(떠 있는 판·자동 숨김으로 접힌 판은 세지 않는다).</summary>
    function  IsEmpty: Boolean;
    /// <summary>
    ///   어느 매니저에서든 판을 끄는 중이면 True. 빈 호스트가 놓일 띠를 펼칠지 정할 때 쓴다.
    /// </summary>
    class function  DragSessionActive: Boolean;

    /// <summary>패널이 속한 존의 접힘을 설정한다.</summary>
    procedure SetCollapsed(const APanelId: string; AValue: Boolean);
    /// <summary>패널이 속한 존이 접혀 있는지.</summary>
    function  IsCollapsed(const APanelId: string): Boolean;

    /// <summary>트리를 다시 계산해 사이트/손잡이를 배치한다.</summary>
    procedure Relayout;

    /// <summary>레이아웃을 JSON 문자열로 저장한다.</summary>
    function  SaveLayout: string;
    /// <summary>레이아웃을 복원하고 등록된 패널을 다시 붙인다.
    ///   JSON 에 있으나 등록되지 않은 패널 ID 는 조용히 버린다(구버전 설정 방어).</summary>
    /// <exception cref="EDockError">JSON 이 올바르지 않을 때.</exception>
    procedure LoadLayout(const AText: string);

    /// <summary>패널을 자동숨김한다(핀 해제와 동일 경로) — 가까운 에지 스트립으로 접는다.
    ///   보기 메뉴 토글 등에서 프로그램적으로 호출할 수 있다.
    ///   <see cref="IsMovable"/> 가 False 인 판(움직임 막힘·레이아웃 잠금)은 아무 일도 하지 않는다.</summary>
    procedure AutoHide(const APanelId: string);
    /// <summary>
    ///   판을 지정한 에지의 자동 숨김으로 접는다. 도킹돼 있으면 트리에서 빼고, 닫혀 있으면
    ///   (트리 밖) 그대로 에지 띠에 탭으로 올린다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>복원 경로</b>다 — <see cref="LayoutLocked"/> 와 판의 <c>Movable</c> 을 보지 않는다.
    ///   저장해 둔 배치를 되돌리는 것은 사람의 조작이 아니며, 셸은 복원한 뒤에 잠금을 건다.
    ///   사람이 누르는 핀(<see cref="AutoHide"/>)은 여전히 거절된다.
    ///   에지가 판의 <c>AllowedAreas</c> 에 없으면 허용된 에지 중 첫째로 접고, 허용된 에지가
    ///   없으면 아무 일도 하지 않는다. 띄워져 있거나 이미 숨겨진 판도 그대로 둔다.
    /// </remarks>
    /// <param name="APanelId">접을 판 ID. 등록되지 않았으면 아무 일도 하지 않는다.</param>
    /// <param name="AEdge">접을 에지(daLeft/daRight/daTop/daBottom).</param>
    procedure AutoHideTo(const APanelId: string; AEdge: TDockArea);
    /// <summary>판이 떠 있는 창에 들어 있으면 True.</summary>
    /// <param name="APanelId">물어볼 판 ID.</param>
    function  IsFloating(const APanelId: string): Boolean;
    /// <summary>[검증용] 판을 담은 떠 있는 창. 떠 있지 않으면 nil.</summary>
    /// <param name="APanelId">판 ID.</param>
    function  FloatFormForTest(const APanelId: string): TDockFloatForm;
    function  StripForTest(AEdge: TDockArea): TAutoHideStrip;
    /// <summary>자동숨김 패널을 에지에서 팝아웃한다(스트립 탭 클릭과 동일 경로).</summary>
    procedure PopOut(const APanelId: string);
    /// <summary>자동숨김 패널을 도크로 복귀시킨다(팝아웃 상태에서 핀과 동일 경로).</summary>
    procedure Pin(const APanelId: string);

    /// <summary>[검증용] 자동숨김된 패널 수.</summary>
    function  HiddenCount: Integer;
    /// <summary>
    ///   자동숨김한 판을 가장자리 세로 탭 띠로 보일지(기본 True). 같은 판을 이미 아이콘 줄(셸의 레일)이 보이면 끈다 —
    ///   끄면 띠 자리도 비우지 않고, 판은 아이콘으로 펼친다(<see cref="ShowPanel"/>).
    /// </summary>
    property ShowAutoHideStrips: Boolean read FShowAutoHideStrips write SetShowAutoHideStrips;
    /// <summary>[검증용] 패널이 자동숨김 상태인지.</summary>
    function  IsHidden(const APanelId: string): Boolean;
    /// <summary>[검증용] 현재 팝아웃된 자동숨김 패널 ID(없으면 빈 문자열).</summary>
    function  PoppedPanelId: string;

    /// <summary>
    ///   판을 지금 <b>제자리에서 옮길 수 있는지</b> — 판의 <c>Movable</c> 이 켜져 있고
    ///   레이아웃이 잠겨 있지 않을 때만 True.
    /// </summary>
    /// <remarks>
    ///   False 면 끌어 떼기·다른 자리나 다른 호스트로 옮기기·띄우기·자동 숨김(핀)을 거절한다.
    ///   같은 탭 줄 안의 순서 바꾸기·닫기·크기 조절은 이 값과 무관하게 된다.
    ///   이미 띄운 판의 창은 화면에서 옮길 수 있다 — 놓아도 도크에 붙지 않고 그 자리에 남는다.
    /// </remarks>
    /// <param name="APanel">물어볼 판. nil 이면 False.</param>
    /// <returns>옮길 수 있으면 True.</returns>
    function  IsMovable(APanel: TDockPanel): Boolean;

    /// <summary>[검증용] 지금 화면에 있는 도크 사이트 전부.</summary>
    /// <returns>사이트 배열(복사본). 사이트 자체는 매니저가 소유한다.</returns>
    function  SitesForTest: TArray<TDockSite>;
    /// <summary>
    ///   [검증용] 판 캡션 끌기를 그대로 흉내 낸다 — 판 가운데에서 시작해 <c>AScreenDrop</c> 로
    ///   옮긴 뒤 놓는다.
    /// </summary>
    /// <remarks>
    ///   마우스가 쓰는 경로(<c>HandlePanelDragStart</c> → <c>HandlePanelDragMove</c> →
    ///   <c>HandlePanelDragEnd</c>)를 그대로 부르므로 잠금·움직임 막기·띄우기 판정이 실제와 같다.
    /// </remarks>
    /// <param name="APanel">끌 판. 이 매니저에 등록돼 있어야 한다.</param>
    /// <param name="AScreenDrop">놓을 화면 좌표.</param>
    procedure SimulateDragForTest(APanel: TDockPanel; const AScreenDrop: TPoint);
    /// <summary>[검증용] 끌기 세션의 시작 통지만 낸다(세션 수 올림 + 모든 매니저 OnHostSync).</summary>
    /// <param name="APanel">끄는 판. 실제 끌기와 같은 모양으로 부르려고 받는다 — 통지에는 쓰지 않는다.</param>
    procedure BeginDragForTest(APanel: TDockPanel);
    /// <summary>[검증용] 끌기 세션의 끝 통지만 낸다(세션 수 내림 + 모든 매니저 OnHostSync).</summary>
    procedure EndDragForTest;

    /// <summary>레이아웃 트리(고급 사용·검증용).</summary>
    property Layout: TDockLayout read FLayout;
    /// <summary>이 매니저에 등록된 패널 수를 돌려준다. 숨겨져 있거나 떠 있는 패널도 포함한다.</summary>
    property PanelCount: Integer read GetPanelCount;
    /// <summary>이 매니저의 패널 등록 목록에서 0부터 시작하는 인덱스로 패널을 가져온다.</summary>
    property Panels[AIndex: Integer]: TDockPanel read GetPanel;
    /// <summary>분할 손잡이 두께(96DPI 기준 논리값). 기본 DOCK_SPLITTER_SIZE. 화면에서는 호스트 배율만큼 커집니다.</summary>
    property SplitterSize: Integer read FSplitterSize write FSplitterSize;

    /// <summary>
    ///   이 도크의 <b>그룹 이름</b>. 패널의 <c>AllowedGroups</c> 와 대조해 수용 여부를 정한다.
    ///   비우면 그룹 제한이 없는 도크다(모든 패널을 받는다).
    /// </summary>
    property DockGroup: string read FDockGroup write FDockGroup;

    /// <summary>
    ///   레이아웃 잠금. True 면 모든 판이 <see cref="IsMovable"/> = False 가 되어 끌어 떼기·핀·
    ///   다른 호스트 이동이 막힌다. 닫기·크기 조절·같은 탭 줄 안의 순서 바꾸기는 된다.
    /// </summary>
    /// <remarks>쓰는 순간 등록된 모든 판의 핀 단추를 다시 맞춘다(잠그면 감추고, 풀면 되살린다).</remarks>
    property LayoutLocked: Boolean read FLayoutLocked write SetLayoutLocked;

    /// <summary>
    ///   탭으로 합쳐진 사이트의 탭 줄 자리. 기본 <c>tpTop</c>.
    /// </summary>
    /// <remarks>바꾸면 지금 있는 모든 사이트에 즉시 내려 주고, 나중에 생기는 사이트도 이 값으로 만든다.</remarks>
    property TabPosition: TTabPosition read FTabPosition write SetTabPosition default tpTop;
    property CompactTabs: Boolean read FCompactTabs write SetCompactTabs default False;

    /// <summary>드롭 허용 여부를 앱이 최종 결정한다(패널·호스트 규칙 통과 후).</summary>
    property OnCanDock: TDockCanDockEvent read FOnCanDock write FOnCanDock;
    /// <summary>도킹이나 활성 탭 전환 등으로 레이아웃이 바뀌면 이 매니저를 인자로 전달해 호출한다.</summary>
    /// <remarks>주의: 분할 손잡이로 크기만 바꾸면 이 이벤트를 호출하지 않는다.</remarks>
    property OnLayoutChanged: TDockManagerEvent read FOnLayoutChanged write FOnLayoutChanged;
    /// <summary>
    ///   <b><c>TDockHost</c> 전용</b> 통지 — 배치(<see cref="Relayout"/>)가 끝날 때와 어느
    ///   매니저에서든 끌기 세션이 열리고 닫힐 때 부른다. 호스트가 빈 영역을 접고 펼치는 데 쓴다.
    /// </summary>
    /// <remarks>앱은 <see cref="OnLayoutChanged"/> 를 쓴다. 호스트가 이 자리를 차지하므로 덮어쓰지 않는다.</remarks>
    property OnHostSync: TDockManagerEvent read FOnHostSync write FOnHostSync;
    /// <summary>
    ///   판을 가장자리로 접을 때 쓸 변. <c>daNone</c> 이면 판이 가장 가까운 변으로 접힌다.
    ///   도크 호스트가 자기 바깥 변(<c>DockEdge</c>)으로 채운다.
    /// </summary>
    /// <remarks>
    ///   주의: 판 하나가 호스트를 꽉 채우면 좌우 거리가 같아 「가까운 변」이 늘 왼쪽이다 — 이 값이 없으면
    ///   오른쪽 사이드바의 판이 <b>안쪽(왼쪽)</b> 띠로 접힌다.
    /// </remarks>
    property PreferredHideEdge: TDockArea read FPreferredHideEdge write FPreferredHideEdge;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.WinForms,
  System.JsonHelpers,
  System.Lang;
{$ENDREGION}

type
  // TControl.OnResize 는 protected 라 외부에서 대입할 수 없다. 표준 protected 접근 우회
  // (같은 유닛의 파생 선언으로 노출) — 이 코드베이스에서 이미 쓰는 패턴이다.
  THackControl = class(TControl);

/// <summary>JSON 배열에서 객체 원소만 고른다(배열이 nil 이면 빈 배열).</summary>
/// <remarks>저장값이 손상돼 원소가 객체가 아니어도 형변환 예외로 죽지 않게 한다.</remarks>
function DockJsonObjects(AArray: TJsonArray): TArray<TJsonObject>;
begin
  Result := [];
  if not Assigned(AArray) then
  begin
    Exit;
  end;

  for var I := 0 to AArray.Count - 1 do
  begin
    if AArray.Types[I] = jdtObject then
    begin
      Result := Result + [AArray.O[I]];
    end;
  end;
end;

{$REGION 'TDockManager'}

class constructor TDockManager.CreateClass;
begin
  FManagers := TList<TDockManager>.Create;
end;

class destructor TDockManager.DestroyClass;
begin
  FreeAndNil(FManagers);
end;

function TDockManager.AcceptsPanel(APanel: TDockPanel): Boolean;
begin
  Result := True;
  if not Assigned(APanel) then
  begin
    Exit(False);
  end;

  { 패널이 그룹을 지정하지 않았으면 어느 도크든 받는다(기본값 = 제한 없음). }
  var LGroups := Trim(APanel.AllowedGroups);
  if LGroups = '' then
  begin
    Exit;
  end;

  { 그룹을 지정한 패널은 <b>이름 없는 도크</b>에는 못 간다 — 지정의 의미가 사라지기 때문이다. }
  if FDockGroup = '' then
  begin
    Exit(False);
  end;

  { 콤마·세미콜론·공백 아무거나 구분자로 받는다 — 앱이 어떻게 쓸지 강요하지 않는다. }
  var LList := LGroups.Split([',', ';', ' '], TStringSplitOptions.ExcludeEmpty);
  for var LName in LList do
  begin
    if SameText(Trim(LName), FDockGroup) then
    begin
      Exit;
    end;
  end;

  Result := False;
end;

function TDockManager.AllowedAreasFor(APanel: TDockPanel;
  const ATargetPanelId: string): TDockAreas;
begin
  Result := [];
  if not AcceptsPanel(APanel) then
  begin
    Exit;
  end;

  Result := APanel.AllowedAreas * DOCK_ALL_AREAS;
  if Result = [] then
  begin
    Exit;
  end;

  { 앱이 마지막으로 거른다 — 방향마다 물어 가이드와 실제 동작이 어긋나지 않게 한다. }
  if not Assigned(FOnCanDock) then
  begin
    Exit;
  end;

  var LFiltered: TDockAreas := [];
  for var LArea := daLeft to daCenter do
  begin
    if not (LArea in Result) then
    begin
      Continue;
    end;

    var LAllow := True;
    FOnCanDock(Self, APanel, ATargetPanelId, LArea, LAllow);
    if LAllow then
    begin
      Include(LFiltered, LArea);
    end;
  end;

  Result := LFiltered;
end;

function TDockManager.HostOfAnyManagerAt(const AScreenPos: TPoint): Boolean;
begin
  Result := False;
  if FManagers = nil then
  begin
    Exit;
  end;

  for var LManager in FManagers do
  begin
    if (LManager.FHost = nil) or not LManager.FHost.Showing then
    begin
      Continue;
    end;

    if LManager.PointOverHost(AScreenPos) then
    begin
      Exit(True);
    end;
  end;
end;

function TDockManager.ManagerAt(APanel: TDockPanel; const AScreenPos: TPoint): TDockManager;
begin
  Result := nil;
  if FManagers = nil then
  begin
    Exit;
  end;

  for var LManager in FManagers do
  begin
    if (LManager = Self) or (LManager.FHost = nil) then
    begin
      Continue;
    end;

    { 보이지 않는 호스트(다른 탭·닫힌 폼)는 대상이 아니다 — 화면에 없는 곳에 떨굴 수는 없다. }
    if not LManager.FHost.Showing then
    begin
      Continue;
    end;

    if not LManager.PointOverHost(AScreenPos) then
    begin
      Continue;
    end;

    { 주의: 받을 수 없는 도크는 <b>없는 것처럼</b> 취급한다 — 가이드도 안 뜨고 드롭도 안 된다.
      "보이는데 안 붙는다" 가 가장 나쁜 경우다. }
    if not LManager.AcceptsPanel(APanel) then
    begin
      Continue;
    end;

    Exit(LManager);
  end;
end;

constructor TDockManager.Create(AHost: TWinControl);
begin
  if not Assigned(AHost) then
  begin
    raise EDockError.Create(SRes(@SDockHostNil));
  end;

  inherited Create(AHost);
  FHost := AHost;
  FManagers.Add(Self);
  FSplitterSize := DOCK_SPLITTER_SIZE;
  FTabPosition := tpTop;

  FLayout := TDockLayout.Create;
  FAppliedMinLeaf := FLayout.MinLeafSize;
  // 주의: 목록은 전부 **비소유 인덱스**다(OwnsObjects=False). 수명은 VCL Owner 가 관리한다 —
  // 패널은 호출자가 지정한 Owner(보통 폼), 사이트·손잡이는 매니저(Create(Self)).
  // 목록도 소유하게 두면 Owner 와 이중 해제되어 종료 시 EInvalidPointer 가 난다.
  FPanels := TObjectList<TDockPanel>.Create(False);
  FSites := TObjectList<TDockSite>.Create(False);
  FSplitters := TObjectList<TDockSplitter>.Create(False);
  FSiteOfNode := TDictionary<TDockNode, TDockSite>.Create;
  FSplitterLinks := TDictionary<TDockSplitter, TSplitterLink>.Create;
  FFloatOfPanel := TDictionary<string, TDockFloatForm>.Create;
  FFloats := TObjectList<TDockFloatForm>.Create(False);   // 창 Owner 는 매니저
  FHiddenEdge := TDictionary<string, TDockArea>.Create;
  FUndocked := TDictionary<string, Boolean>.Create;
  FEverPlaced := TDictionary<string, Boolean>.Create;
  FLastDock := TDictionary<string, TPair<string, TDockArea>>.Create;
  FStrips := TDictionary<TDockArea, TAutoHideStrip>.Create;

  // 팝아웃 중 커서 이탈 감시 타이머(팝아웃 중에만 활성).
  FShowAutoHideStrips := True;
  FPopTimer := TTimer.Create(Self);
  FPopTimer.Enabled := False;
  FPopTimer.Interval := 120;
  FPopTimer.OnTimer := HandlePopTimer;

  // 드래그 도킹 가이드 오버레이(레이어드 창) — 매니저 소유.
  FGuides := TDockGuides.Create(Self);
  // 떼어내기 드래그 고스트(레이어드 창) — 매니저 소유.
  FGhost := TDockDragGhost.Create(Self);
  FDragArea := daNone;

  // 호스트 크기가 바뀌면 재배치한다. 기존 핸들러가 있으면 이어서 호출한다(가로채지 않음).
  FHostOldResize := THackControl(FHost).OnResize;
  THackControl(FHost).OnResize := HandleHostResize;
end;

destructor TDockManager.Destroy;
begin

  if FManagers <> nil then
  begin
    FManagers.Remove(Self);
  end;

  { 끌기 도중에 사라지면 놓기가 오지 않는다 — 올려 둔 세션 수를 돌려놓지 않으면 다른 빈
    호스트가 띠를 영영 펼친 채 남는다. 통지는 하지 않는다(종료 중인 호스트를 건드릴 수 있다). }
  if FInDragSession then
  begin
    FInDragSession := False;
    Dec(FDragSessions);
  end;

  // 주의: 팝아웃 감시 타이머를 가장 먼저 끈다 — 종료 중 Tick 이 죽어가는 패널/스트립을 참조하면
  // AV 가 난다. 여기서 끄고, HandlePopTimer 도 csDestroying 을 가드한다.
  if Assigned(FPopTimer) then
  begin
    FPopTimer.Enabled := False;
  end;

  FPoppedId := '';

  // 호스트가 살아 있으면 훅을 되돌린다(매니저만 해제되는 경우 방어).
  if Assigned(FHost) and not (csDestroying in FHost.ComponentState) then
  begin
    THackControl(FHost).OnResize := FHostOldResize;
  end;

  // 사이트가 패널을 참조하므로(비소유) 먼저 끊는다 — 패널이 매니저보다 먼저 해제되는
  // 순서(패널 Owner 는 폼)에서 사이트가 죽은 패널을 건드리는 것을 막는다.
  for var LSite in FSites do
  begin
    while LSite.PanelCount > 0 do
    begin
      LSite.RemovePanel(LSite.Panels[0]);
    end;
  end;

  // 플로팅 창도 패널을 참조하므로(비소유) 먼저 떼어낸다.
  for var LFloat in FFloats do
  begin
    LFloat.DetachPanel;
  end;

  // 목록은 인덱스일 뿐이라 여기서는 목록 자체만 해제한다. 사이트·손잡이·플로팅 창·스트립
  // 인스턴스는 inherited(TComponent) 가 Owner 로서 해제하고, 패널은 각자의 Owner 가 해제한다.
  FreeAndNil(FStrips);
  FreeAndNil(FHiddenEdge);
  FreeAndNil(FLastDock);
  FreeAndNil(FEverPlaced);
  FreeAndNil(FUndocked);
  FreeAndNil(FFloatOfPanel);
  FreeAndNil(FFloats);
  FreeAndNil(FSplitterLinks);
  FreeAndNil(FSiteOfNode);
  FreeAndNil(FSplitters);
  FreeAndNil(FSites);
  FreeAndNil(FPanels);
  FreeAndNil(FLayout);
  inherited;
end;

function TDockManager.GetPanel(AIndex: Integer): TDockPanel;
begin
  Result := FPanels[AIndex];
end;

function TDockManager.GetPanelCount: Integer;
begin
  Result := FPanels.Count;
end;

procedure TDockManager.HandleHostResize(ASender: TObject);
begin
  Relayout;

  if Assigned(FHostOldResize) then
  begin
    FHostOldResize(ASender);
  end;
end;

procedure TDockManager.RegisterPanel(APanel: TDockPanel);
begin
  if not Assigned(APanel) then
  begin
    Exit;
  end;

  if APanel.PanelId = '' then
  begin
    raise EDockError.Create(SRes(@SDockPanelIdEmpty));
  end;

  if FPanels.IndexOf(APanel) < 0 then
  begin
    FPanels.Add(APanel);
    // 패널 Owner(보통 폼)가 매니저보다 먼저 파괴될 수 있다 — 통지로 참조를 끊는다.
    APanel.FreeNotification(Self);

    // 캡션 드래그로 재도킹할 수 있게 드래그 이벤트를 배선한다.
    APanel.OnDragStart := HandlePanelDragStart;
    APanel.OnDragMove := HandlePanelDragMove;
    APanel.OnDragEnd := HandlePanelDragEnd;
    // 핀 토글 → 자동숨김/복귀.
    APanel.OnPinToggle := HandlePanelPin;
    // 캡션 더블클릭 → 마지막 도크 위치로 복귀.
    APanel.OnCaptionDblClick := HandlePanelCaptionDblClick;
    // 캡션 도크 복귀 버튼 → 마지막 도크 위치로 복귀.
    APanel.OnRedock := HandlePanelRedock;

    { 주의: 닫기도 <b>패널에</b> 배선한다. 사이트(<c>OnPanelClose</c>)에만 걸면
      도크 안에서는 닫히지만 <b>플로팅 창에서는 눌러도 아무 일이 없다</b> — 플로팅
      패널은 사이트가 아니라 창에 담기기 때문이다.
      주의: 사이트 경로와 <b>같은 곳</b>으로 보낸다(UndockPanel) — 닫는 뜻이 두 갈래로 갈리면
      한쪽만 고쳐지는 날이 온다. }
    APanel.OnClose := HandlePanelCloseRequest;
  end;
end;

procedure TDockManager.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  if Operation <> opRemove then
  begin
    Exit;
  end;

  // 죽어가는 컴포넌트는 절대 건드리지 않고 목록/사전에서 빼기만 한다.
  if (AComponent is TDockPanel) and Assigned(FPanels) then
  begin
    // 레이아웃 트리의 ID 항목은 그대로 두어도 무해하다(다음 Relayout 에서 대응 패널을
    // 못 찾으면 그냥 비워진다).
    var LIndex := FPanels.IndexOf(TDockPanel(AComponent));
    if LIndex >= 0 then
    begin
      FPanels.Delete(LIndex);

      { 주의: 자동 숨김 목록·펼친 판도 거둔다 — 남기면 가장자리 탭이 눌러도 아무 일 없는 채 영영 남고, 펼친 채
        사라졌으면 호스트가 펼친 폭으로 넓혀진 채 감시 타이머가 끝없이 돈다. PanelId 는 문자열 필드라 죽어
        가는 판에서도 읽을 수 있다. }
      ForgetHiddenPanel(TDockPanel(AComponent).PanelId);
    end;
  end
  else
  // 주의: 사이트/손잡이는 호스트(부모 컨트롤)가 자식으로서 먼저 파괴할 수 있다. 매니저는 이들의
  // Owner 라 통지를 받으므로, 여기서 목록을 정리하지 않으면 소멸자가 죽은 사이트를 순회해
  // AV 가 난다.
  if (AComponent is TDockSite) and Assigned(FSites) then
  begin
    var LSite := TDockSite(AComponent);
    FSites.Remove(LSite);

    if Assigned(FSiteOfNode) then
    begin
      var LDeadKeys := TList<TDockNode>.Create;
      try
        for var LPair in FSiteOfNode do
        begin
          if LPair.Value = LSite then
          begin
            LDeadKeys.Add(LPair.Key);
          end;
        end;

        for var LKey in LDeadKeys do
        begin
          FSiteOfNode.Remove(LKey);
        end;
      finally
        LDeadKeys.Free;
      end;
    end;
  end
  else
  if (AComponent is TDockSplitter) and Assigned(FSplitters) then
  begin
    var LSplitter := TDockSplitter(AComponent);
    FSplitters.Remove(LSplitter);
    if Assigned(FSplitterLinks) then
    begin
      FSplitterLinks.Remove(LSplitter);
    end;
  end
  else
  if (AComponent is TAutoHideStrip) and Assigned(FStrips) then
  begin
    var LStrip := TAutoHideStrip(AComponent);
    var LDeadEdges := TList<TDockArea>.Create;
    try
      for var LPair in FStrips do
      begin
        if LPair.Value = LStrip then
        begin
          LDeadEdges.Add(LPair.Key);
        end;
      end;

      for var LKey in LDeadEdges do
      begin
        FStrips.Remove(LKey);
      end;
    finally
      LDeadEdges.Free;
    end;
  end
  else
  if (AComponent is TDockFloatForm) and Assigned(FFloats) then
  begin
    var LFloat := TDockFloatForm(AComponent);
    FFloats.Remove(LFloat);

    if Assigned(FFloatOfPanel) then
    begin
      var LDeadIds := TList<string>.Create;
      try
        for var LPair in FFloatOfPanel do
        begin
          if LPair.Value = LFloat then
          begin
            LDeadIds.Add(LPair.Key);
          end;
        end;

        for var LId in LDeadIds do
        begin
          FFloatOfPanel.Remove(LId);
        end;
      finally
        LDeadIds.Free;
      end;
    end;
  end;
end;

function TDockManager.FindPanel(const APanelId: string): TDockPanel;
begin
  for var LPanel in FPanels do
  begin
    if SameText(LPanel.PanelId, APanelId) then
    begin
      Exit(LPanel);
    end;
  end;

  Result := nil;
end;

procedure TDockManager.AddFirstPanel(const APanelId: string);
begin
  FLayout.AddFirstPanel(APanelId);
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.DockPanel(const ATargetPanelId: string; AArea: TDockArea;
  const APanelId: string);
begin
  { 주의: 이미 트리에 있는 판은 먼저 뺀다 — 그대로 두면 같은 ID 가 두 잎에 들어가 한쪽은 빈 칸으로 보이고, 닫기는
    첫째만 지워 유령이 남았다. 빼고 나면 정리로 기준 잎이 바뀔 수 있으므로 기준은 그 뒤에 다시 찾는다. }
  if SameText(ATargetPanelId, APanelId) then
  begin
    Exit;
  end;

  if Assigned(FLayout.FindLeafOf(APanelId)) and Assigned(FLayout.FindLeafOf(ATargetPanelId)) then
  begin
    FLayout.RemovePanel(APanelId);
  end;

  var LTarget := FLayout.FindLeafOf(ATargetPanelId);
  if not Assigned(LTarget) then
  begin
    raise EDockError.Create(SRes(@SDockAnchorPanelNotFound, [ATargetPanelId]));
  end;

  FLayout.DockPanel(LTarget, AArea, APanelId);
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.DockPanelDropped(const ATargetPanelId: string; AArea: TDockArea;
  const APanelId: string);
begin
  { 주의: <b>다이아몬드의 바깥 네 칸은 도크 사이트 전체가 기준이다.</b> 「이 <b>사이트</b>의 그 쪽
    영역으로 보내라」는 뜻이지, 커서가 얹힌 패널을 쪼개라는 뜻이 아니다. 커서 아래
    <b>잎</b>을 쪼개면 패널이 둘 이상 쌓인 도크에서 「위」가 그 작은 잎만 갈라 — 원하는
    자리로 안 간다고 읽힌다.
    가운데만 잎을 대상으로 한다(그 패널에 <b>탭으로 합류</b>).

    주의: <b>이 규칙을 <c>DockPanel</c> 에 넣지 않는다.</b> 그쪽은 앱이 초기 배치를 짤 때
    「이 패널 <b>아래</b>에 붙여라」로 쓰는 <b>잎 기준</b> API 다 — 뜻을 바꾸면 셸이 만드는
    도구창 배치가 통째로 달라진다. 사이트 기준은 <b>사람이 끌어다 놓은 경우에만</b>이다. }
  if AArea = daCenter then
  begin
    DockPanel(ATargetPanelId, AArea, APanelId);
    Exit;
  end;

  FLayout.DockPanelAtEdge(AArea, APanelId);
  Relayout;
  DoLayoutChanged;
end;

function TDockManager.UndockPanel(const APanelId: string): Boolean;
begin
  // 빼기 전에 복귀용 위치를 기억한다(닫기/토글 후 다시 열 때 원래 자리로).
  RememberLocation(APanelId);

  { 의도적으로 뺀 것이라고 표시한다 — 안전망이 "사라진 패널" 로 오인해 되살리지 않도록. }
  FUndocked.AddOrSetValue(APanelId, True);

  { 주의: <b>자동 숨김 판도 트리에 없다</b> — 아래 RemovePanel 이 False 라 가장자리 탭이 그대로
    남고 「닫힘」 표시만 붙은 어긋난 상태가 됐다. 가장자리에서 거두고 닫는다. }
  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    if SameText(FPoppedId, APanelId) then
    begin
      CollapsePopout;
    end;

    FHiddenEdge.Remove(APanelId);
    var LHiddenPanel := FindPanel(APanelId);
    if Assigned(LHiddenPanel) then
    begin
      LHiddenPanel.Pinned := True;
      LHiddenPanel.Parent := nil;
    end;

    RebuildStrips;
    Relayout;
    DoLayoutChanged;

    Exit(True);
  end;

  { 주의: <b>떠 있는 패널은 레이아웃에 없다.</b> 플로팅으로 나가는 순간 트리에서 빠지므로
    아래 <c>FLayout.RemovePanel</c> 이 False 를 돌려주고 <b>아무 일도 일어나지 않는다</b> —
    플로팅 창의 닫기 단추를 눌러도 창이 그대로 남는다.
    창을 먼저 거둔다. }
  if DiscardFloat(APanelId) then
  begin
    var LFloatPanel := FindPanel(APanelId);
    if Assigned(LFloatPanel) then
    begin
      LFloatPanel.Parent := nil;
    end;

    CheckShownAll;
    DoLayoutChanged;

    Exit(True);
  end;

  Result := FLayout.RemovePanel(APanelId);
  if Result then
  begin
    // 화면에서 떼어낸다 — 패널 객체는 매니저가 계속 소유한다(플로팅 등 재사용).
    var LPanel := FindPanel(APanelId);
    if Assigned(LPanel) then
    begin
      LPanel.Parent := nil;
    end;

    Relayout;
    DoLayoutChanged;
  end;
end;

function TDockManager.UnregisterPanel(const APanelId: string): Boolean;
begin
  var LPanel := FindPanel(APanelId);
  Result := Assigned(LPanel);
  if not Result then
  begin
    Exit;
  end;

  ForgetPanel(APanelId);

  // ForgetPanel 은 소속을 옮기는 길이라 배선을 남긴다 — 풀 판은 이 매니저를 더 부르지 않게 끊는다.
  LPanel.OnDragStart := nil;
  LPanel.OnDragMove := nil;
  LPanel.OnDragEnd := nil;
  LPanel.OnPinToggle := nil;
  LPanel.OnCaptionDblClick := nil;
  LPanel.OnRedock := nil;
  LPanel.OnClose := nil;
  LPanel.RemoveFreeNotification(Self);
  if Assigned(LPanel.Parent) and not (csDestroying in LPanel.ComponentState) then
  begin
    LPanel.Parent := nil;
  end;
end;

procedure TDockManager.MovePanelTo(const APanelId: string; ATarget: TDockManager);
begin
  if not Assigned(ATarget) or (ATarget = Self) then
  begin
    Exit;
  end;

  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  ForgetPanel(APanelId);
  ATarget.RegisterPanel(LPanel);
  ATarget.FUndocked.AddOrSetValue(APanelId, True);   // 자리를 정하기 전까지 안전망이 끌어올리지 않게
  ATarget.DoLayoutChanged;
end;

procedure TDockManager.SetCollapsed(const APanelId: string; AValue: Boolean);
begin
  var LLeaf := FLayout.FindLeafOf(APanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  LLeaf.Collapsed := AValue;
  Relayout;
  DoLayoutChanged;
end;

function TDockManager.IsCollapsed(const APanelId: string): Boolean;
begin
  var LLeaf := FLayout.FindLeafOf(APanelId);
  Result := Assigned(LLeaf) and LLeaf.Collapsed;
end;

function TDockManager.SiteFor(ANode: TDockNode): TDockSite;
begin
  if FSiteOfNode.TryGetValue(ANode, Result) then
  begin
    Exit;
  end;

  Result := TDockSite.Create(Self);
  // Parent 를 가장 먼저 지정한다(윈도우 핸들 확보).
  Result.Parent := FHost;
  Result.Align := alNone;   // 배치 권위는 레이아웃 트리다
  Result.TabPosition := FTabPosition;
  Result.CompactTabs := FCompactTabs;
  // 탭 드래그 → T4 캡션 드래그와 동일한 드래그 세션(가이드 오버레이 + 도킹/플로팅 결정)으로 중계.
  Result.OnPanelDragStart := HandleSiteDragStart;
  Result.OnPanelDragMove := HandleSiteDragMove;
  Result.OnPanelDragEnd := HandleSiteDragEnd;
  Result.OnPanelReorder := HandleSiteReorder;
  Result.OnActivePanelChanged := HandleSiteActivePanelChanged;
  FSites.Add(Result);
  FSiteOfNode.Add(ANode, Result);
end;

function TDockManager.TakeSplitter(AIndex: Integer): TDockSplitter;
begin
  if AIndex < FSplitters.Count then
  begin
    Exit(FSplitters[AIndex]);
  end;

  Result := TDockSplitter.Create(Self);
  Result.Parent := FHost;
  Result.Align := alNone;
  Result.OnSplitDrag := HandleSplitDrag;
  FSplitters.Add(Result);
end;

function TDockManager.AxisExtent(const ARect: TRect; AOrientation: TDockOrientation): Integer;
begin
  if AOrientation = doHorizontal then
  begin
    Result := ARect.Width;
  end
  else
  begin
    Result := ARect.Height;
  end;
end;

procedure TDockManager.PlaceNode(ANode: TDockNode; AUsedSites: TList<TDockSite>;
  AUsedSplitters: TList<TDockSplitter>; var ASplitterIndex: Integer);
begin
  // 배치되는 모든 노드(리프·분할)에 소멸 통지를 건다 — 트리 재구성으로 이 노드가 해제될 때
  // 매니저의 노드→사이트/손잡이 매핑을 dangling 이 되기 전에 정리한다(AV 근본 원인 차단).
  ANode.OnDestroying := HandleNodeDestroying;

  if ANode.IsLeaf then
  begin
    var LSite := SiteFor(ANode);
    AUsedSites.Add(LSite);

    var LRect := ANode.Rect;
    LSite.Visible := (LRect.Width > 0) and (LRect.Height > 0);
    if LSite.Visible then
    begin
      LSite.SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
    end;

    // 이 존이 담아야 할 패널을 맞춘다 — 빠진 것은 넣고, 남는 것은 뺀다.
    for var I := LSite.PanelCount - 1 downto 0 do
    begin
      var LExisting := LSite.Panels[I];
      if ANode.IndexOfPanel(LExisting.PanelId) < 0 then
      begin
        LSite.RemovePanel(LExisting);
      end;
    end;

    for var I := 0 to ANode.PanelCount - 1 do
    begin
      var LPanel := FindPanel(ANode.Panels[I]);
      if Assigned(LPanel) and (LSite.FindPanel(LPanel.PanelId) = nil) then
      begin
        LSite.AddPanel(LPanel);
      end;
    end;

    // 활성 탭을 트리 상태에 맞춘다.
    var LActiveId := ANode.ActivePanel;
    if LActiveId <> '' then
    begin
      var LActive := LSite.FindPanel(LActiveId);
      if Assigned(LActive) then
      begin
        LSite.ActivePanel := LActive;
      end;
    end;

    Exit;
  end;

  // 분할 노드 — 자식들을 배치하고 경계마다 손잡이를 놓는다.
  { 주의: SplitterSize 는 96DPI 논리값이다 — 호스트 배율로 올려야 고배율에서 손잡이가 잡힌다. }
  var LSplitterPx := MulDiv(FSplitterSize, FHost.CurrentPPI, 96);
  var LHalf := LSplitterPx div 2;
  var LHorz := ANode.Orientation = doHorizontal;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    PlaceNode(ANode.Children[I], AUsedSites, AUsedSplitters, ASplitterIndex);
  end;

  // 손잡이는 자식 사이 경계에 걸친다. 접힌 자식(길이 0)의 경계에는 놓지 않는다.
  for var I := 0 to ANode.ChildCount - 2 do
  begin
    var LA := ANode.Children[I];
    var LB := ANode.Children[I + 1];
    if (AxisExtent(LA.Rect, ANode.Orientation) <= 0) or
       (AxisExtent(LB.Rect, ANode.Orientation) <= 0) then
    begin
      Continue;
    end;

    var LSplitter := TakeSplitter(ASplitterIndex);
    Inc(ASplitterIndex);
    AUsedSplitters.Add(LSplitter);

    var LLink: TSplitterLink;
    LLink.Node := ANode;
    LLink.ChildIndex := I;
    FSplitterLinks.AddOrSetValue(LSplitter, LLink);

    LSplitter.Orientation := ANode.Orientation;
    LSplitter.Visible := True;

    if LHorz then
    begin
      var LBoundary := LA.Rect.Right;
      LSplitter.SetBounds(LBoundary - LHalf, ANode.Rect.Top, LSplitterPx, ANode.Rect.Height);
    end
    else
    begin
      var LBoundary := LA.Rect.Bottom;
      LSplitter.SetBounds(ANode.Rect.Left, LBoundary - LHalf, ANode.Rect.Width, LSplitterPx);
    end;

    LSplitter.BringToFront;
  end;
end;

procedure TDockManager.PruneControls(AUsedSites: TList<TDockSite>;
  AUsedSplitters: TList<TDockSplitter>);
begin
  // 이번 배치에 쓰이지 않은 사이트 — 트리에서 사라진 존이다. 패널을 먼저 떼고 해제한다.
  for var I := FSites.Count - 1 downto 0 do
  begin
    var LSite := FSites[I];
    if AUsedSites.IndexOf(LSite) >= 0 then
    begin
      Continue;
    end;

    while LSite.PanelCount > 0 do
    begin
      LSite.RemovePanel(LSite.Panels[0]);
    end;

    // 매핑에서 이 사이트를 가리키는 노드 항목을 지운다.
    var LDeadKeys := TList<TDockNode>.Create;
    try
      for var LPair in FSiteOfNode do
      begin
        if LPair.Value = LSite then
        begin
          LDeadKeys.Add(LPair.Key);
        end;
      end;

      for var LKey in LDeadKeys do
      begin
        FSiteOfNode.Remove(LKey);
      end;
    finally
      LDeadKeys.Free;
    end;

    // 목록은 비소유이므로 목록에서 빼고 인스턴스는 명시적으로 해제한다
    // (Free 가 Owner 인 매니저의 컴포넌트 목록에서도 자동으로 제거한다).
    FSites.Delete(I);
    LSite.Free;
  end;

  // 남는 손잡이는 파괴하지 않고 숨겨 둔다(재배치마다 만들고 부수는 비용 회피 — 풀로 재사용).
  for var LSplitter in FSplitters do
  begin
    if AUsedSplitters.IndexOf(LSplitter) < 0 then
    begin
      LSplitter.Visible := False;
      FSplitterLinks.Remove(LSplitter);
    end;
  end;
end;

procedure TDockManager.Relayout;
begin
  if FUpdating or not Assigned(FHost) then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FUpdating := True;
  try
    // 자동숨김 스트립이 붙은 에지만큼 도크 영역을 안으로 줄인다. 스트립 자신은 에지에 배치.
    var LDock := FHost.ClientRect;
    for var LPair in FStrips do
    begin
      var LStrip := LPair.Value;
      if not LStrip.Visible then
      begin
        Continue;
      end;

      var LThick := LStrip.Thickness;
      case LPair.Key of
        daLeft:
          begin
            LStrip.SetBounds(LDock.Left, LDock.Top, LThick, LDock.Height);
            LDock.Left := LDock.Left + LThick;
          end;
        daRight:
          begin
            LStrip.SetBounds(LDock.Right - LThick, LDock.Top, LThick, LDock.Height);
            LDock.Right := LDock.Right - LThick;
          end;
        daTop:
          begin
            LStrip.SetBounds(LDock.Left, LDock.Top, LDock.Width, LThick);
            LDock.Top := LDock.Top + LThick;
          end;
        daBottom:
          begin
            LStrip.SetBounds(LDock.Left, LDock.Bottom - LThick, LDock.Width, LThick);
            LDock.Bottom := LDock.Bottom - LThick;
          end;
      end;

      LStrip.BringToFront;
    end;

    { 주의: 최소 영역 크기는 물리 픽셀이다 — 배율에 맞춰 키우지 않으면 200% 에서 영역이 제목줄보다 낮게 눌려
      제목이 잘리고 잡기도 어려웠다. 끌기(HandleSplitDrag)도 같은 값을 쓴다. }
    { 앱이 따로 정한 값은 건드리지 않는다 — 우리가 마지막으로 넣은 값 그대로일 때만 배율을 따라간다. }
    if FLayout.MinLeafSize = FAppliedMinLeaf then
    begin
      FAppliedMinLeaf := MulDiv(DOCK_MIN_LEAF_SIZE, FHost.CurrentPPI, 96);
      FLayout.MinLeafSize := FAppliedMinLeaf;
    end;

    FLayout.Compute(LDock);

    var LUsedSites := TList<TDockSite>.Create;
    var LUsedSplitters := TList<TDockSplitter>.Create;
    try
      var LSplitterIndex := 0;
      PlaceNode(FLayout.Root, LUsedSites, LUsedSplitters, LSplitterIndex);
      PruneControls(LUsedSites, LUsedSplitters);
    finally
      LUsedSplitters.Free;
      LUsedSites.Free;
    end;

    // 팝아웃 패널은 도크 영역 위에 겹치므로 마지막에 올린다.
    if FPoppedId <> '' then
    begin
      var LPop := FindPanel(FPoppedId);
      if Assigned(LPop) then
      begin
        LPop.BringToFront;
      end;
    end;
  finally
    FUpdating := False;
  end;

  SyncPinButtons;

  { 마지막 안전망 — 어느 경로로도 패널이 사라지지 않게 한다(위 remarks 참조). }
  EnsureNoOrphanPanels;

  { 호스트가 접고 펼치면 크기가 바뀌어 여기로 한 번 더 들어온다 — 그때는 같은 크기라 멈춘다. }
  DoHostSync;
  CheckShownAll;
end;

procedure TDockManager.CheckShownAll;
begin
  if (FPanels = nil) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  for var LPanel in FPanels.ToArray do
  begin
    LPanel.CheckShown;
  end;
end;

procedure TDockManager.DoHostSync;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnHostSync) then
  begin
    FOnHostSync(Self);
  end;
end;

class procedure TDockManager.HostSyncAll;
begin
  if FManagers = nil then
  begin
    Exit;
  end;

  for var LManager in FManagers.ToArray do
  begin
    LManager.DoHostSync;
  end;
end;

procedure TDockManager.BeginDragSession;
begin
  if FInDragSession then
  begin
    Exit;
  end;

  FInDragSession := True;
  Inc(FDragSessions);
  HostSyncAll;
end;

procedure TDockManager.EndDragSession;
begin
  if not FInDragSession then
  begin
    Exit;
  end;

  FInDragSession := False;
  Dec(FDragSessions);
  HostSyncAll;
end;

class function TDockManager.DragSessionActive: Boolean;
begin
  Result := FDragSessions > 0;
end;

function TDockManager.IsEmpty: Boolean;
begin
  Result := Length(FLayout.AllPanels) = 0;
end;

procedure TDockManager.HandleSiteActivePanelChanged(ASender: TDockSite);
begin
  { 배치 중에는 매니저가 트리 값을 사이트에 내려 주는 중이라 되받을 것이 없다. }
  if FUpdating then
  begin
    Exit;
  end;

  { 주의: 트리도 맞춘다 — 사이트만 바뀌고 트리가 옛 활성 판을 들고 있으면 다음 배치
    (창 크기만 바꿔도 돈다)가 사람이 누른 탭을 옛 탭으로 되돌린다. }
  var LActive := ASender.ActivePanel;
  if Assigned(LActive) then
  begin
    for var LPair in FSiteOfNode do
    begin
      if LPair.Value <> ASender then
      begin
        Continue;
      end;

      var LIndex := LPair.Key.IndexOfPanel(LActive.PanelId);
      if (LIndex >= 0) and (LPair.Key.ActiveIndex <> LIndex) then
      begin
        LPair.Key.ActiveIndex := LIndex;
        DoLayoutChanged;
      end;

      Break;
    end;
  end;

  CheckShownAll;
end;

procedure TDockManager.EnsureNoOrphanPanels;
begin
  if FUpdating or FRescuing or (csDestroying in ComponentState) or (FPanels = nil) then
  begin
    Exit;
  end;

  { 주의: 한 번의 재배치에 <b>한 번만</b> 구조한다. 되살렸는데도 배치가 안 되는 상황이면
    다시 시도해도 같은 결과라 무한 루프가 된다 — 로그만 남기고 멈춘다. }
  FRescuing := True;
  try
    DoRescueOrphans;
  finally
    FRescuing := False;
  end;
end;

procedure TDockManager.DoRescueOrphans;
begin
  { 주의: 호스트가 아직 화면에 없으면 손대지 않는다 — 구성 중에는 패널이 트리에 들어갔어도
    부모가 아직 없을 수 있다. 그 상태를 "사라짐" 으로 보고 다시 넣으면 <b>앱이 짜 둔 배치가
    바뀐다</b>(분할로 만든 존이 탭 합류로 바뀌는 것을 실측했다 — 자동화 테스트가 잡았다). }
  if not Assigned(FHost) or not FHost.HandleAllocated then
  begin
    Exit;
  end;

  var LRescued := False;

  { 목록이 재배치 중 바뀔 수 있으므로 스냅샷으로 순회한다. }
  for var LPanel in FPanels.ToArray do
  begin
    if not Assigned(LPanel) or (LPanel.PanelId = '') then
    begin
      Continue;
    end;

    { 플로팅 창 안 · 자동숨김 스트립에 접힌 상태는 정상이다.
      주의: 어디든 제자리에 있으면 "닫힘" 표시를 지운다 — 어느 경로로 돌아왔든 자동으로 맞는다. }
    if FFloatOfPanel.ContainsKey(LPanel.PanelId) or FHiddenEdge.ContainsKey(LPanel.PanelId) then
    begin
      FUndocked.Remove(LPanel.PanelId);
      FEverPlaced.AddOrSetValue(LPanel.PanelId, True);
      Continue;
    end;

    { 주의: 트리에 있으면 그것으로 충분하다. 부모까지 함께 보면 안 된다 — 배치가 끝나기 전
      (핸들 생성 전·크기 0 등) 부모가 잠깐 비어 있을 수 있고, 그때 "고아" 로 오인해 다시
      넣으면 앱이 짜 둔 구조가 바뀐다. }
    if Assigned(FLayout.FindLeafOf(LPanel.PanelId)) then
    begin
      FUndocked.Remove(LPanel.PanelId);
      FEverPlaced.AddOrSetValue(LPanel.PanelId, True);
      Continue;
    end;

    { 사용자가 닫은 패널은 그대로 둔다 — 되살리면 닫기 버튼이 동작하지 않는 것처럼 보인다. }
    if FUndocked.ContainsKey(LPanel.PanelId) then
    begin
      Continue;
    end;

    { 주의: 한 번도 배치된 적 없으면 아직 앱이 배치하는 중이다 — 손대지 않는다(위 remarks). }
    if not FEverPlaced.ContainsKey(LPanel.PanelId) then
    begin
      Continue;
    end;

    { 여기 오면 어디에도 없다 = 화면에서 사라진 패널. 트리에 다시 넣는다. }
    if FLayout.Root.IsLeaf and (FLayout.Root.PanelCount = 0) then
    begin
      FLayout.AddFirstPanel(LPanel.PanelId);
    end
    else
    begin
      var LAnchor := FirstPanelOf(FLayout.Root);
      if LAnchor = '' then
      begin
        FLayout.AddFirstPanel(LPanel.PanelId);
      end
      else
      begin
        FLayout.DockPanel(FLayout.FindLeafOf(LAnchor), daCenter, LPanel.PanelId);
      end;
    end;

    LRescued := True;
    { 로그는 남긴다 — 안전망이 실제로 도는 경로가 있으면 그 자체가 결함 신호다. }
    TLog.Instance.Warn('도크: 고아 패널을 되살렸습니다 — ' + LPanel.PanelId, 'Dock');
  end;

  if not LRescued then
  begin
    Exit;
  end;

  { 되살린 것이 있으면 한 번 더 배치한다. 이때는 트리에 들어가 있으므로 재귀하지 않는다
    (다음 호출에서 위 Continue 로 빠진다). }
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.HandleSplitDrag(ASender: TDockSplitter; ADelta: Integer);
begin
  var LLink: TSplitterLink;
  if not FSplitterLinks.TryGetValue(ASender, LLink) then
  begin
    Exit;
  end;

  var LNode := LLink.Node;
  if (LLink.ChildIndex < 0) or (LLink.ChildIndex + 1 >= LNode.ChildCount) then
  begin
    Exit;
  end;

  var LA := LNode.Children[LLink.ChildIndex];
  var LB := LNode.Children[LLink.ChildIndex + 1];

  var LExtentA := AxisExtent(LA.Rect, LNode.Orientation);
  var LExtentB := AxisExtent(LB.Rect, LNode.Orientation);

  { 최소 크기 아래로는 밀 수 없다 — 두 이웃 모두 지킨다. 주의: 넘는 변위는 버리지 않고 <b>한계까지 잘라</b> 쓴다 — 통째로
    버리면 지연 모드에서 최소 폭 너머로 끌어 놓았을 때 크기가 전혀 바뀌지 않았고, 빠르게 끈 한 번의 증분이 여유보다 크면
    최소 폭에 못 미친 채 멈췄다. }
  var LMin := FLayout.MinLeafSize;
  var LLo := LMin - LExtentA;
  var LHi := LExtentB - LMin;
  if LLo > LHi then
  begin
    Exit;
  end;

  var LDelta := ADelta;
  if LDelta < LLo then
  begin
    LDelta := LLo;
  end;

  if LDelta > LHi then
  begin
    LDelta := LHi;
  end;

  if LDelta = 0 then
  begin
    Exit;
  end;

  var LNewA := LExtentA + LDelta;
  var LNewB := LExtentB - LDelta;

  // 끌린 쪽은 고정 픽셀로 못박는다(IDE 도크 관례 — 드래그로 정한 폭은 리사이즈에도 유지).
  LA.Size := TDockSize.Pixel(LNewA);

  // 반대쪽이 나머지를 흡수하는 fr 이면 건드리지 않는다. 고정/비율이면 함께 갱신해야
  // 합이 어긋나지 않는다.
  { 주의: 나머지를 흡수하는 fr 이 반대쪽 하나뿐일 때만 그대로 둔다 — 다른 fr 형제가 있으면 남은 자리를 그들과 나눠,
    끌지 않은 옆 분할선까지 움직였다. 그때는 반대쪽도 픽셀로 못박는다. }
  var LOtherFr := False;
  for var I := 0 to LNode.ChildCount - 1 do
  begin
    var LChild := LNode.Children[I];
    if (LChild <> LA) and (LChild <> LB) and (LChild.Size.Kind = dskFraction) then
    begin
      LOtherFr := True;
      Break;
    end;
  end;

  if (LB.Size.Kind <> dskFraction) or LOtherFr then
  begin
    LB.Size := TDockSize.Pixel(LNewB);
  end;

  Relayout;
end;

procedure TDockManager.HandlePanelCloseRequest(ASender: TDockPanel);
begin
  { 주의: 사이트 경로(HandlePanelClose)와 <b>같은 곳</b>으로 보낸다 — 닫는다는 뜻이 두
    갈래로 갈리면 한쪽만 고쳐지는 날이 온다.
    주의: <c>UndockPanel</c> 은 플로팅 창도 함께 정리한다. }
  if Assigned(ASender) then
  begin
    UndockPanel(ASender.PanelId);
  end;
end;

procedure TDockManager.HandleSiteDragStart(ASender: TDockSite; APanel: TDockPanel;
  const AScreenPos: TPoint);
begin
  // 탭 드래그를 캡션 드래그(T4)와 동일한 세션으로 태운다 — 가이드 오버레이(존 크기 프리뷰 +
  // 방향 다이아몬드)가 표시되고, 놓는 위치에 따라 재도킹/플로팅이 결정된다.
  HandlePanelDragStart(APanel, AScreenPos);
end;

procedure TDockManager.HandleSiteDragMove(ASender: TDockSite; APanel: TDockPanel;
  const AScreenPos: TPoint);
begin
  HandlePanelDragMove(APanel, AScreenPos);
end;

procedure TDockManager.HandleSiteDragEnd(ASender: TDockSite; APanel: TDockPanel;
  const AScreenPos: TPoint);
begin
  HandlePanelDragEnd(APanel, AScreenPos);
end;

procedure TDockManager.HandleSiteReorder(ASender: TDockSite; APanel: TDockPanel;
  ANewIndex: Integer);
begin
  { 드래그 세션을 정리한다 — 재정렬로 끝났으므로 도킹 판정은 쓰지 않는다. }
  EndDragSession;
  FGuides.EndSession;
  FGhost.Hide;
  FDragBlocked := False;
  FDragPanelId := '';
  FDragTargetId := '';
  FDragArea := daNone;

  var LLeaf := FLayout.FindLeafOf(APanel.PanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  if not LLeaf.MovePanel(APanel.PanelId, ANewIndex) then
  begin
    Exit;
  end;

  { 사이트의 패널 목록도 같은 순서로 맞춘다 — 트리와 화면이 어긋나면 탭 캡션이 뒤바뀐다. }
  ASender.MovePanel(APanel, ANewIndex);

  Relayout;
  DoLayoutChanged;
end;

function TDockManager.NearestEdge(const AZone: TRect): TDockArea;
begin
  // 호스트가 바깥 변을 알려 줬으면 그쪽이다(PreferredHideEdge 설명).
  if FPreferredHideEdge <> daNone then
  begin
    Exit(FPreferredHideEdge);
  end;

  var LHost := FHost.ClientRect;
  var LZCX := (AZone.Left + AZone.Right) div 2;
  var LZCY := (AZone.Top + AZone.Bottom) div 2;

  // 존 중심에서 각 변까지 거리 — 가장 가까운 변이 접힐 에지.
  var LLeft := LZCX - LHost.Left;
  var LRight := LHost.Right - LZCX;
  var LTop := LZCY - LHost.Top;
  var LBottom := LHost.Bottom - LZCY;

  var LMin := LLeft;
  Result := daLeft;
  if LRight < LMin then
  begin
    LMin := LRight;
    Result := daRight;
  end;

  if LTop < LMin then
  begin
    LMin := LTop;
    Result := daTop;
  end;

  if LBottom < LMin then
  begin
    Result := daBottom;
  end;
end;

function TDockManager.StripFor(AEdge: TDockArea): TAutoHideStrip;
begin
  if FStrips.TryGetValue(AEdge, Result) then
  begin
    Exit;
  end;

  Result := TAutoHideStrip.Create(Self);
  // Parent 를 가장 먼저 지정한다(윈도우 핸들 확보).
  Result.Parent := FHost;
  Result.Align := alNone;
  Result.Edge := AEdge;
  Result.OnTabClick := HandleStripTabClick;
  FStrips.Add(AEdge, Result);
end;

procedure TDockManager.SetShowAutoHideStrips(AValue: Boolean);
begin
  if FShowAutoHideStrips = AValue then
  begin
    Exit;
  end;

  FShowAutoHideStrips := AValue;
  RebuildStrips;
  Relayout;
end;

procedure TDockManager.RebuildStrips;
begin
  // 모든 스트립을 비운다.
  for var LPair in FStrips do
  begin
    LPair.Value.ClearTabs;
  end;

  { 숨김 패널을 에지별 스트립 탭으로 채운다 — 한 존(탭 묶음)에서 접힌 것끼리 붙여 두고, 묶음 사이는
    띠가 간격을 둔다(d7studio). 같은 묶음: 다시 고정할 때 탭으로 합류할 상대(FLastDock 의 daCenter)가
    같은 에지에 숨어 있다. }
  var LGroupOf := TDictionary<string, string>.Create;
  try
    var LRootOf := function(const AId: string): string
      begin
        Result := AId;
        var LNext: string;
        var LSteps := 0;
        while LGroupOf.TryGetValue(Result, LNext) and (LNext <> Result) and (LSteps < 64) do
        begin
          Result := LNext;
          Inc(LSteps);
        end;
      end;
    for var LPair in FHiddenEdge do
    begin
      LGroupOf.AddOrSetValue(LPair.Key, LPair.Key);
    end;
    for var LPair in FHiddenEdge do
    begin
      var LLast: TPair<string, TDockArea>;
      var LOtherEdge: TDockArea;
      if FLastDock.TryGetValue(LPair.Key, LLast) and (LLast.Value = daCenter) and
        FHiddenEdge.TryGetValue(LLast.Key, LOtherEdge) and (LOtherEdge = LPair.Value) then
      begin
        var LMine := LRootOf(LPair.Key);
        var LTheirs := LRootOf(LLast.Key);
        if LMine <> LTheirs then
        begin
          LGroupOf[LMine] := LTheirs;
        end;
      end;
    end;
    { 묶음 순서는 처음 나온 차례, 묶음 안은 숨긴 차례 그대로 }
    var LRoots := TList<string>.Create;
    try
      for var LPair in FHiddenEdge do
      begin
        var LRoot := LRootOf(LPair.Key);
        if not LRoots.Contains(LRoot) then
        begin
          LRoots.Add(LRoot);
        end;
      end;
      for var LRoot in LRoots do
      begin
        var LFirst := True;
        for var LPair in FHiddenEdge do
        begin
          if LRootOf(LPair.Key) <> LRoot then
          begin
            Continue;
          end;
          var LStrip := StripFor(LPair.Value);
          var LPanel := FindPanel(LPair.Key);
          var LTitle := LPair.Key;
          if Assigned(LPanel) and (LPanel.Title <> '') then
          begin
            LTitle := LPanel.Title;
          end;

          LStrip.AddTab(LPair.Key, LTitle, LFirst);
          LFirst := False;
        end;
      end;
    finally
      LRoots.Free;
    end;
  finally
    LGroupOf.Free;
  end;

  // 탭이 하나도 없는 스트립은 숨긴다(도크 영역 회복). 띠를 끈 매니저는 늘 숨긴다.
  for var LPair in FStrips do
  begin
    LPair.Value.Visible := FShowAutoHideStrips and (LPair.Value.TabCount > 0);
  end;
end;

function TDockManager.ResolveHideEdge(APanel: TDockPanel; AEdge: TDockArea): TDockArea;
begin
  { 주의: 접히는 에지도 허용 방향을 따른다 — [daBottom] 만 허용한 패널이 왼쪽 에지로 접히면
    다시 펼 때 그쪽에 붙게 되어 제약이 무너진다. }
  var LAllowedEdges := APanel.AllowedAreas * [daLeft, daRight, daTop, daBottom];
  if AEdge in LAllowedEdges then
  begin
    Exit(AEdge);
  end;

  Result := daNone;
  for var LTry := daLeft to daBottom do
  begin
    if LTry in LAllowedEdges then
    begin
      Exit(LTry);
    end;
  end;
end;

procedure TDockManager.HidePanelToEdge(const APanelId: string; AEdge: TDockArea);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 이미 숨김/플로팅이면 무시.
  if FHiddenEdge.ContainsKey(APanelId) or FFloatOfPanel.ContainsKey(APanelId) then
  begin
    Exit;
  end;

  var LLeaf := FLayout.FindLeafOf(APanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  var LWanted := AEdge;
  if LWanted = daNone then
  begin
    LWanted := NearestEdge(LLeaf.Rect);
  end;

  var LEdge := ResolveHideEdge(LPanel, LWanted);
  if LEdge = daNone then
  begin
    LPanel.Pinned := True;   { 접을 곳이 없다 — 핀을 되돌려 도크에 남긴다 }
    Exit;
  end;

  { 다시 고정할 때 돌아갈 자리를 기억한다(RestoreHidden) — 닫기(UndockPanel)와 같다. 기억하지 않으면 탭으로
    묶여 있던 판이 고정할 때 옆에 나란히 붙는다. }
  RememberLocation(APanelId);
  FLayout.RemovePanel(APanelId);
  FHiddenEdge.Add(APanelId, LEdge);

  { 주의: 핀 모양도 함께 맞춘다 — 프로그램으로 접으면(AutoHide) 판이 Pinned=True 인 채 남아,
    펼친 판의 핀을 한 번 눌러도 「접기」로 읽혀 아무 일도 없고 두 번째에야 도크로 돌아왔다. }
  LPanel.Pinned := False;

  // 화면에서 떼어낸다(스트립 탭으로만 표시).
  LPanel.Parent := nil;

  RebuildStrips;
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.PopOutPanel(const APanelId: string);
begin
  var LEdge: TDockArea;
  if not FHiddenEdge.TryGetValue(APanelId, LEdge) then
  begin
    Exit;
  end;

  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 재클릭이면 접는다(토글).
  if SameText(FPoppedId, APanelId) then
  begin
    CollapsePopout;
    Exit;
  end;

  // 다른 게 팝아웃 중이면 먼저 접는다.
  if FPoppedId <> '' then
  begin
    CollapsePopout;
  end;

  FPoppedId := APanelId;
  FPopArmed := False;

  // 팝아웃 크기·위치 — 에지에서 안쪽으로 고정 폭/높이. 스트립 두께만큼 비켜 놓는다.
  var LStrip := StripFor(LEdge);
  // 펼친 판의 탭을 활성 모양으로(문서 탭과 같은 규칙).
  LStrip.ActiveTabId := APanelId;
  var LThick := 0;
  if LStrip.Visible then
  begin
    LThick := LStrip.Thickness;
  end;

  var LPopSize := MulDiv(DOCK_POPOUT_EXTENT, FHost.CurrentPPI, 96);

  { 주의: <b>호스트 안에 펼치고, 호스트가 띠 두께로 접혀 있으면 펼치는 동안만 넓혀 달라고 한다</b>(OnHostSync →
    TDockHost.HandleHostSync 가 PoppedPanelId 를 본다). 판을 폼 위로 옮겨 겹쳐 띄우지 않는다.
    주의: 펼친 판이 안 그려지면 배치 방식이 아니라 D2D 렌더타깃 세대를 의심한다
    (Vcl.Direct2D TD2DCanvas.AttachTarget).
    넓히기를 위치 계산보다 먼저 해야 LDock 이 넓어진 폭을 본다. }
  DoHostSync;
  var LDock := FHost.ClientRect;

  LPanel.Parent := FHost;
  // 같은 호스트 안이라 보통은 할 일이 없다 — 폼의 기록 배율이 창의 실제 배율과 어긋난 순간만 메운다.
  DockMatchPPI(LPanel);
  LPanel.ShowCaption := True;
  LPanel.Align := alNone;

  case LEdge of
    daLeft:
      begin
        LPanel.SetBounds(LDock.Left + LThick, LDock.Top, LPopSize, LDock.Height);
      end;
    daRight:
      begin
        LPanel.SetBounds(LDock.Right - LThick - LPopSize, LDock.Top, LPopSize, LDock.Height);
      end;
    daTop:
      begin
        LPanel.SetBounds(LDock.Left, LDock.Top + LThick, LDock.Width, LPopSize);
      end;
    daBottom:
      begin
        LPanel.SetBounds(LDock.Left, LDock.Bottom - LThick - LPopSize, LDock.Width, LPopSize);
      end;
  end;

  LPanel.Visible := True;
  LPanel.BringToFront;

  // 커서 이탈 감시 시작.
  FPopTimer.Enabled := True;
  CheckShownAll;
end;

procedure TDockManager.CollapsePopout;
begin
  if FPoppedId = '' then
  begin
    Exit;
  end;

  FPopTimer.Enabled := False;

  // 띠의 활성 탭 표시를 거둔다 — 접힌 판은 모두 비활성 모양이다.
  for var LPair in FStrips do
  begin
    LPair.Value.ActiveTabId := '';
  end;

  var LPanel := FindPanel(FPoppedId);
  FPoppedId := '';

  if Assigned(LPanel) then
  begin
    // 다시 스트립 탭으로만 — 화면에서 뗀다.
    LPanel.Parent := nil;
  end;

  // 펼치는 동안 넓혔던 호스트를 띠 두께로 되돌린다(PopOutPanel 참조).
  DoHostSync;
  CheckShownAll;
end;

procedure TDockManager.ForgetHiddenPanel(const APanelId: string);
begin
  if (APanelId = '') or not Assigned(FHiddenEdge) or not FHiddenEdge.ContainsKey(APanelId) then
  begin
    Exit;
  end;

  if SameText(FPoppedId, APanelId) then
  begin
    CollapsePopout;
  end;

  FHiddenEdge.Remove(APanelId);

  if not (csDestroying in ComponentState) and Assigned(FHost) and not (csDestroying in FHost.ComponentState) then
  begin
    RebuildStrips;
    Relayout;
  end;
end;

procedure TDockManager.RestoreHidden(const APanelId: string);
begin
  var LEdge: TDockArea;
  if not FHiddenEdge.TryGetValue(APanelId, LEdge) then
  begin
    Exit;
  end;

  // 팝아웃 중이면 정리 — 띠의 활성 탭 표시까지 거둬야 다시 접었을 때 탭이 펼친 모양으로 남지 않는다.
  if SameText(FPoppedId, APanelId) then
  begin
    CollapsePopout;
  end;

  FHiddenEdge.Remove(APanelId);

  var LPinned := FindPanel(APanelId);
  if Assigned(LPinned) then
  begin
    LPinned.Pinned := True;   // Pin() 으로 되돌릴 때도 핀 모양이 도크 상태와 맞게(HidePanelToEdge 참조)
  end;

  { 도크에 다시 붙인다(접을 때 HidePanelToEdge 가 RememberLocation 으로 기억해 둔다). 탭 묶음이 먼저다:
    ① 내 기억이 「그 판과 같은 탭」이고 그 판이 도크에 있으면 그 탭에,
    ② 「나와 같은 탭이었다」고 기억하는 판이 도크에 있으면 그 탭에 — 둘 다 접은 뒤 하나씩 고정하면, 나중에
       접힌 판은 그때 혼자라 「이웃 옆」을 기억하므로 ①만으로는 다시 묶이지 않는다,
    ③ 내 기억이 분할이면 그 자리에, ④ 그것도 없으면 접혔던 에지 방향으로. 도크가 비었으면 첫 패널. }
  var LHint: TPair<string, TDockArea>;
  var LHasHint := FLastDock.TryGetValue(APanelId, LHint) and (LHint.Key <> '') and
    Assigned(FLayout.FindLeafOf(LHint.Key));

  var LBackRef := '';
  for var LPair in FLastDock do
  begin
    if SameText(LPair.Value.Key, APanelId) and (LPair.Value.Value = daCenter) and
       Assigned(FLayout.FindLeafOf(LPair.Key)) then
    begin
      LBackRef := LPair.Key;
      Break;
    end;
  end;

  var LPanels := FLayout.AllPanels;
  if LHasHint and (LHint.Value = daCenter) then
  begin
    FLayout.DockPanel(FLayout.FindLeafOf(LHint.Key), daCenter, APanelId);
  end
  else
  if LBackRef <> '' then
  begin
    FLayout.DockPanel(FLayout.FindLeafOf(LBackRef), daCenter, APanelId);
  end
  else
  if LHasHint then
  begin
    FLayout.DockPanel(FLayout.FindLeafOf(LHint.Key), LHint.Value, APanelId);
  end
  else
  if Length(LPanels) = 0 then
  begin
    FLayout.AddFirstPanel(APanelId);
  end
  else
  begin
    // 그 에지 방향으로 대표 패널(첫 리프)을 기준 분할.
    var LLeaves := TList<TDockNode>.Create;
    try
      FLayout.Root.CollectLeaves(LLeaves);
      var LTargetId := '';
      if (LLeaves.Count > 0) and (LLeaves[0].PanelCount > 0) then
      begin
        LTargetId := LLeaves[0].Panels[0];
      end;

      if LTargetId <> '' then
      begin
        var LTarget := FLayout.FindLeafOf(LTargetId);
        FLayout.DockPanel(LTarget, LEdge, APanelId);
      end
      else
      begin
        FLayout.AddFirstPanel(APanelId);
      end;
    finally
      LLeaves.Free;
    end;
  end;

  RebuildStrips;
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.HandlePanelPin(ASender: TDockPanel);
begin
  // Pinned 는 이미 토글된 뒤다(패널 DoPinToggle 이 반전 후 통지).
  if ASender.Pinned then
  begin
    // 핀 = 도크로 복귀(자동숨김 상태였을 때만 의미).
    if FHiddenEdge.ContainsKey(ASender.PanelId) then
    begin
      RestoreHidden(ASender.PanelId);
    end;
  end
  else
  begin
    { 움직일 수 없는 판은 가장자리로 접지 않는다. 판이 이미 Pinned 를 뒤집어 통지했으므로
      되돌려 놓아야 캡션의 핀 모양과 실제 상태가 갈리지 않는다. }
    if not IsMovable(ASender) then
    begin
      ASender.Pinned := True;
      Exit;
    end;

    // 핀 해제 = 자동숨김(도크에 있을 때만; 플로팅은 대상 아님).
    if not FFloatOfPanel.ContainsKey(ASender.PanelId) then
    begin
      HidePanelToEdge(ASender.PanelId);
    end;
  end;
end;

procedure TDockManager.HandleStripTabClick(ASender: TAutoHideStrip; const APanelId: string);
begin
  PopOutPanel(APanelId);
end;

procedure TDockManager.AutoHide(const APanelId: string);
begin
  if not IsMovable(FindPanel(APanelId)) then
  begin
    Exit;
  end;

  HidePanelToEdge(APanelId);
end;

procedure TDockManager.AutoHideTo(const APanelId: string; AEdge: TDockArea);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  if FHiddenEdge.ContainsKey(APanelId) or FFloatOfPanel.ContainsKey(APanelId) then
  begin
    Exit;
  end;

  if Assigned(FLayout.FindLeafOf(APanelId)) then
  begin
    HidePanelToEdge(APanelId, AEdge);
    Exit;
  end;

  var LEdge := ResolveHideEdge(LPanel, AEdge);
  if LEdge = daNone then
  begin
    Exit;
  end;

  FHiddenEdge.Add(APanelId, LEdge);
  LPanel.Pinned := False;
  LPanel.Parent := nil;

  RebuildStrips;
  Relayout;
  DoLayoutChanged;
end;

function TDockManager.IsFloating(const APanelId: string): Boolean;
begin
  Result := FFloatOfPanel.ContainsKey(APanelId);
end;

function TDockManager.StripForTest(AEdge: TDockArea): TAutoHideStrip;
begin
  Result := StripFor(AEdge);
end;

function TDockManager.FloatFormForTest(const APanelId: string): TDockFloatForm;
begin
  if not FFloatOfPanel.TryGetValue(APanelId, Result) then
  begin
    Result := nil;
  end;
end;

procedure TDockManager.PopOut(const APanelId: string);
begin
  PopOutPanel(APanelId);
end;

procedure TDockManager.Pin(const APanelId: string);
begin
  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    RestoreHidden(APanelId);
  end;
end;

procedure TDockManager.HandleNodeDestroying(ANode: TDockNode);
begin
  // 노드는 아직 살아 있다(Destroy 진입 직후) — 포인터 해시가 유효하므로 Remove 가 안전하다.
  if Assigned(FSiteOfNode) then
  begin
    FSiteOfNode.Remove(ANode);
  end;

  // 이 노드를 참조하는 손잡이 링크도 정리한다(분할 노드 해제 시).
  if Assigned(FSplitterLinks) then
  begin
    var LDead := TList<TDockSplitter>.Create;
    try
      for var LPair in FSplitterLinks do
      begin
        if LPair.Value.Node = ANode then
        begin
          LDead.Add(LPair.Key);
        end;
      end;

      for var LKey in LDead do
      begin
        FSplitterLinks.Remove(LKey);
      end;
    finally
      LDead.Free;
    end;
  end;
end;

function TDockManager.HiddenCount: Integer;
begin
  Result := FHiddenEdge.Count;
end;

function TDockManager.IsHidden(const APanelId: string): Boolean;
begin
  Result := FHiddenEdge.ContainsKey(APanelId);
end;

function TDockManager.PoppedPanelId: string;
begin
  Result := FPoppedId;
end;

function TDockManager.IsMovable(APanel: TDockPanel): Boolean;
begin
  Result := Assigned(APanel) and APanel.Movable and not FLayoutLocked;
end;

function TDockManager.SitesForTest: TArray<TDockSite>;
begin
  Result := FSites.ToArray;
end;

procedure TDockManager.SimulateDragForTest(APanel: TDockPanel; const AScreenDrop: TPoint);
begin
  var LStart := APanel.ClientToScreen(TPoint.Create(APanel.Width div 2, APanel.Height div 2));
  HandlePanelDragStart(APanel, LStart);
  HandlePanelDragMove(APanel, AScreenDrop);
  HandlePanelDragEnd(APanel, AScreenDrop);
end;

procedure TDockManager.BeginDragForTest(APanel: TDockPanel);
begin
  BeginDragSession;
end;

procedure TDockManager.EndDragForTest;
begin
  EndDragSession;
end;

procedure TDockManager.SetLayoutLocked(AValue: Boolean);
begin
  FLayoutLocked := AValue;
  SyncPinButtons;
end;

procedure TDockManager.SetTabPosition(AValue: TTabPosition);
begin
  FTabPosition := AValue;
  for var LSite in FSites do
  begin
    LSite.TabPosition := AValue;
  end;
end;

procedure TDockManager.SetCompactTabs(AValue: Boolean);
begin
  if FCompactTabs = AValue then
    Exit;
  FCompactTabs := AValue;
  for var Site in FSites do
    Site.CompactTabs := AValue;
end;

procedure TDockManager.SyncPinButtons;
begin
  for var LPanel in FPanels do
  begin
    if FFloatOfPanel.ContainsKey(LPanel.PanelId) then
    begin
      LPanel.ShowPinButton := False;
    end
    else
    begin
      LPanel.ShowPinButton := IsMovable(LPanel) or FHiddenEdge.ContainsKey(LPanel.PanelId);
    end;
  end;
  for var Site in FSites do
    Site.RefreshTabActions;
end;

procedure TDockManager.HandlePopTimer(ASender: TObject);
begin
  // 종료 중이면 아무 것도 참조하지 않는다.
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if FPoppedId = '' then
  begin
    FPopTimer.Enabled := False;
    Exit;
  end;

  { 앱이 펼친 판을 숨기거나 없앴으면 접는다 — 그냥 나가면 호스트가 넓혀진 채 타이머가 끝없이 돈다. }
  var LPanel := FindPanel(FPoppedId);
  if not Assigned(LPanel) or not LPanel.Visible then
  begin
    CollapsePopout;
    Exit;
  end;

  var LCursor: TPoint;
  if not GetCursorPos(LCursor) then
  begin
    Exit;
  end;

  if ShouldCollapsePopout(LCursor) then
  begin
    CollapsePopout;
  end;
end;

function TDockManager.ShouldCollapsePopout(const ACursor: TPoint): Boolean;
begin
  Result := False;
  var LPanel := FindPanel(FPoppedId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 커서가 팝아웃 패널 위에 있으면 유지. 스트립 위(재-호버)도 유지.
  var LPanelScreen := TRect.Create(
    LPanel.ClientToScreen(TPoint.Create(0, 0)),
    LPanel.ClientToScreen(TPoint.Create(LPanel.Width, LPanel.Height)));
  if LPanelScreen.Contains(ACursor) then
  begin
    FPopArmed := True;
    Exit;
  end;

  var LEdge: TDockArea;
  if FHiddenEdge.TryGetValue(FPoppedId, LEdge) then
  begin
    var LStrip: TAutoHideStrip;
    if FStrips.TryGetValue(LEdge, LStrip) and LStrip.Visible then
    begin
      var LStripScreen := TRect.Create(
        LStrip.ClientToScreen(TPoint.Create(0, 0)),
        LStrip.ClientToScreen(TPoint.Create(LStrip.Width, LStrip.Height)));
      if LStripScreen.Contains(ACursor) then
      begin
        FPopArmed := True;
        Exit;
      end;
    end;
  end;

  // 판 안에서 일하는 중이면 둔다 — 포커스가 판 밖으로 나가면 그때 접힌다.
  var LFocused := Screen.ActiveControl;
  if Assigned(LFocused) and LPanel.ContainsControl(LFocused) then
  begin
    FPopArmed := True;
    Exit;
  end;

  // 끌기·누름 도중(제목줄 끌기, 글 끌어 고르기, 펼친 목록)은 놓을 때까지 둔다.
  if FInDragSession or (GetCapture <> 0) or (GetAsyncKeyState(VK_LBUTTON) < 0) then
  begin
    Exit;
  end;

  Result := FPopArmed;
end;

function TDockManager.PreviewRectFor(const AZone: TRect; AArea: TDockArea): TRect;
begin
  // 방향에 따라 존의 절반을 프리뷰로 삼는다. daCenter(탭 합류)는 존 전체.
  Result := AZone;
  case AArea of
    daLeft:
      begin
        Result.Right := AZone.Left + AZone.Width div 2;
      end;
    daRight:
      begin
        Result.Left := AZone.Left + AZone.Width div 2;
      end;
    daTop:
      begin
        Result.Bottom := AZone.Top + AZone.Height div 2;
      end;
    daBottom:
      begin
        Result.Top := AZone.Top + AZone.Height div 2;
      end;
  end;
end;

function TDockManager.DropInfoAt(APanel: TDockPanel; const AScreenPos: TPoint;
  out AZoneScreen, APreviewScreen: TRect; out AArea: TDockArea; out ATargetId: string;
  out AAllowed: TDockAreas): Boolean;
begin
  Result := False;
  AZoneScreen := TRect.Empty;
  APreviewScreen := TRect.Empty;
  AArea := daNone;
  ATargetId := '';
  AAllowed := [];

  { 끌고 있는 패널의 제약을 먼저 확인한다 — 받을 수 없는 도크면 존 자체를 내놓지 않는다. }
  if not AcceptsPanel(APanel) then
  begin
    Exit;
  end;

  var LClient := FHost.ScreenToClient(AScreenPos);

  var LLeaf: TDockNode;
  var LArea: TDockArea;
  if not FLayout.DropTargetAt(LClient, LLeaf, LArea) then
  begin
    Exit;
  end;

  // 기준 존의 대표 패널(활성, 없으면 첫 패널)을 도킹 기준으로 삼는다.
  ATargetId := LLeaf.ActivePanel;
  if ATargetId = '' then
  begin
    if LLeaf.PanelCount > 0 then
    begin
      ATargetId := LLeaf.Panels[0];
    end
    else
    begin
      // 빈 도크(패널을 모두 떼어냄) — 호스트 전체를 대상 존으로 삼아 첫 패널로 재도킹한다.
      // 대표 패널이 없으므로 ATargetId 는 '' 로 두고(HandlePanelDragEnd/RedockFloating 이
      // '빈 도크' 로 인식해 AddFirstPanel 경로를 탄다), 존·프리뷰는 도크 전체로 한다.
      { 주의: 빈 도크에 <b>첫 패널</b>로 넣는 것은 방향 개념이 아니다 — 나눌 상대가 없다.
        그래서 AllowedAreas 로 거르지 않는다(예: [daBottom] 만 허용한 패널도 빈 도크에는
        들어갈 수 있어야 한다. 아니면 도크를 한 번 비우는 순간 영영 되돌릴 수 없다).
        수용 여부(그룹)만 보고, 표시는 가운데 칸 하나로 한다. }
      if AllowedAreasFor(APanel, '') = [] then
      begin
        Exit;
      end;

      AAllowed := [daCenter];

      AArea := daCenter;
      AZoneScreen := TRect.Create(
        FHost.ClientToScreen(LLeaf.Rect.TopLeft),
        FHost.ClientToScreen(LLeaf.Rect.BottomRight));
      APreviewScreen := AZoneScreen;
      Result := True;
      Exit;
    end;
  end;

  // 드래그 중인 패널만 홀로 있는 존은 대상에서 뺀다(자기 위로 놓아도 의미 없음).
  // 주의: 필드가 아니라 인자를 본다 — 다른 매니저에 물을 때 그쪽 필드는 비어 있다.
  if (LLeaf.PanelCount = 1) and SameText(LLeaf.Panels[0], APanel.PanelId) then
  begin
    Exit;
  end;

  { 주의: 탭으로 묶인 존에서 <b>활성 탭을 끌면</b> 대표 패널이 끄는 패널 자신이 된다 — 그대로 두면 안내선과
    미리보기는 나오는데 놓을 때 「자기 위」로 판정돼 아무 일도 없다(2026-12-07 사용자 보고: 도구 팔레트를
    프로젝트와 묶인 칸의 아래로 끌어도 옮겨지지 않음). 같은 존의 다른 패널을 기준으로 삼는다 — 끄는 패널은
    놓을 때 먼저 빠지므로 그 패널이 남아 기준이 된다. }
  if SameText(ATargetId, APanel.PanelId) then
  begin
    for var LIndex := 0 to LLeaf.PanelCount - 1 do
    begin
      if not SameText(LLeaf.Panels[LIndex], APanel.PanelId) then
      begin
        ATargetId := LLeaf.Panels[LIndex];
        Break;
      end;
    end;
  end;

  { 주의: 허용 집합을 먼저 구한다. 기하로 고른 방향이 그 안에 없으면 <b>방향만</b> 비우고
    존은 그대로 내놓는다 — 다이아몬드에 갈 수 있는 칸이 보여야 사용자가 그리로 옮긴다. }
  AAllowed := AllowedAreasFor(APanel, ATargetId);
  if AAllowed = [] then
  begin
    ATargetId := '';
    Exit;
  end;

  if not (LArea in AAllowed) then
  begin
    LArea := daNone;
  end;

  AArea := LArea;

  // 존/프리뷰를 스크린 좌표로 되돌려 오버레이에 넘긴다.
  var LZoneClient := LLeaf.Rect;
  var LPreviewClient := TRect.Empty;
  if LArea <> daNone then
  begin
    LPreviewClient := PreviewRectFor(PreviewBaseClient(LZoneClient, LArea), LArea);
  end;

  AZoneScreen := TRect.Create(
    FHost.ClientToScreen(LZoneClient.TopLeft),
    FHost.ClientToScreen(LZoneClient.BottomRight));

  if not LPreviewClient.IsEmpty then
  begin
    APreviewScreen := TRect.Create(
      FHost.ClientToScreen(LPreviewClient.TopLeft),
      FHost.ClientToScreen(LPreviewClient.BottomRight));
  end;

  Result := True;
end;

{ 방향이 바뀌었을 때 프리뷰만 다시 잡는다(존은 그대로).

  주의: <c>PreviewRectFor</c> 를 <b>같이 쓴다</b> — 다이아몬드로 고른 방향과 커서 위치로 고른
  방향이 서로 다른 식으로 프리뷰를 그리면, 사용자가 보는 자리와 실제 붙는 자리가 갈린다. }
function TDockManager.PreviewBaseClient(const AZoneClient: TRect; AArea: TDockArea): TRect;
begin
  if AArea = daCenter then
  begin
    Result := AZoneClient;
  end
  else
  begin
    Result := FHost.ClientRect;
  end;
end;

procedure TDockManager.RecomputePreview(const AZoneScreen: TRect;
  AArea: TDockArea; var APreviewScreen: TRect);
begin
  APreviewScreen := TRect.Empty;
  if (AArea = daNone) or AZoneScreen.IsEmpty then
  begin
    Exit;
  end;

  var LZoneClient := TRect.Create(
    FHost.ScreenToClient(AZoneScreen.TopLeft),
    FHost.ScreenToClient(AZoneScreen.BottomRight));

  var LPreviewClient := PreviewRectFor(PreviewBaseClient(LZoneClient, AArea), AArea);
  if LPreviewClient.IsEmpty then
  begin
    Exit;
  end;

  APreviewScreen := TRect.Create(
    FHost.ClientToScreen(LPreviewClient.TopLeft),
    FHost.ClientToScreen(LPreviewClient.BottomRight));
end;

procedure TDockManager.ApplyGuideCell(const AScreenPos: TPoint; AZoneOwner: TDockManager;
  const AZoneScreen: TRect; var AArea: TDockArea; var APreviewScreen: TRect;
  const AAllowed: TDockAreas);
begin
  if not Assigned(FGuides) then
  begin
    Exit;
  end;

  var LCell := FGuides.AreaAt(AScreenPos);
  if (LCell = daNone) or not (LCell in AAllowed) or (LCell = AArea) then
  begin
    Exit;
  end;

  AArea := LCell;

  { 프리뷰는 <b>존을 가진 쪽</b>의 좌표계로 다시 잡는다 — RecomputePreview 가 자기 FHost 로
    화면↔클라이언트를 오간다. 여기서 Self 를 쓰면 다른 도크로 옮길 때 엉뚱한 자리에 그린다. }
  if Assigned(AZoneOwner) then
  begin
    AZoneOwner.RecomputePreview(AZoneScreen, AArea, APreviewScreen);
  end
  else
  begin
    RecomputePreview(AZoneScreen, AArea, APreviewScreen);
  end;
end;

function TDockManager.PointOverHost(const AScreenPos: TPoint): Boolean;
begin
  var LHostScreen := TRect.Create(
    FHost.ClientToScreen(FHost.ClientRect.TopLeft),
    FHost.ClientToScreen(FHost.ClientRect.BottomRight));
  Result := LHostScreen.Contains(AScreenPos);
end;

procedure TDockManager.MovePanelTo(const APanelId: string; ATarget: TDockManager; const ATargetPanelId: string;
  AArea: TDockArea);
begin
  var LPanel := FindPanel(APanelId);
  if (ATarget = nil) or (ATarget = Self) or not Assigned(LPanel) or not Assigned(ATarget.FLayout.FindLeafOf(ATargetPanelId)) then
  begin
    Exit;
  end;

  ForgetPanel(APanelId);
  ATarget.RegisterPanel(LPanel);
  ATarget.DockPanel(ATargetPanelId, AArea, APanelId);
  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.TransferPanelTo(const APanelId: string; ATarget: TDockManager;
  const AScreenPos: TPoint);
begin
  if (ATarget = nil) or (ATarget = Self) then
  begin
    Exit;
  end;

  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  { 대상 도크가 이 패널을 받지 않으면 아무 일도 하지 않는다 — 원래 자리에 그대로 남는다. }
  if not ATarget.AcceptsPanel(LPanel) then
  begin
    Exit;
  end;

  { 대상 존을 <b>옮기기 전에</b> 물어본다 — 옮긴 뒤에는 대상 매니저의 트리가 이미 바뀐다. }
  var LZone: TRect;
  var LPreview: TRect;
  var LArea: TDockArea;
  var LTargetId: string;
  var LAllowed: TDockAreas;
  var LHasZone := ATarget.DropInfoAt(LPanel, AScreenPos, LZone, LPreview, LArea, LTargetId, LAllowed);

  { 주의: <b>끌 때 보여 준 것과 같은 판정으로 붙인다.</b> 드래그 중에는 다이아몬드 칸이 방향을
    정해 주는데(ApplyGuideCell), 여기서 <c>DropInfoAt</c> 의 변 근접 판정만 쓰면 <b>미리보기와
    실제로 붙는 자리가 갈린다</b> — 「칸을 골랐는데 다른 데로 간다」가 그 증상이다.
    가이드 오버레이는 보내는 쪽(Self)의 것이라 칸 좌표도 Self 에게 묻는다. }
  if LHasZone then
  begin
    ApplyGuideCell(AScreenPos, ATarget, LZone, LArea, LPreview, LAllowed);
  end;

  { 보내는 쪽에서 뺀다 — 트리·띄운 창·자동 숨김 어디에 있었든. }
  ForgetPanel(APanelId);

  { 받는 쪽에 등록하고 붙인다. 등록이 드래그·핀 이벤트를 대상 매니저로 다시 배선한다. }
  ATarget.RegisterPanel(LPanel);

  if LHasZone and (LTargetId <> '') and Assigned(ATarget.FLayout.FindLeafOf(LTargetId)) then
  begin
    ATarget.DockPanelDropped(LTargetId, LArea, APanelId);
    Exit;
  end;

  { 대상 존을 못 잡았다 — 빈 도크면 첫 패널로, 아니면 아무 리프 옆에 붙인다.
    주의: 어떤 경우에도 트리 밖에 남기지 않는다. 그것이 패널이 사라지던 원인이다. }
  var LAnchor := ATarget.FirstPanelOf(ATarget.FLayout.Root);
  if LAnchor = '' then
  begin
    ATarget.FLayout.AddFirstPanel(APanelId);
    ATarget.Relayout;
    ATarget.DoLayoutChanged;
    Exit;
  end;

  { 폴백 방향도 허용 집합에서 고른다 — 탭 합류를 막은 패널을 탭으로 밀어 넣지 않는다. }
  var LFallbackAreas := ATarget.AllowedAreasFor(LPanel, LAnchor);
  var LFallback := daCenter;
  if not (daCenter in LFallbackAreas) then
  begin
    LFallback := daNone;
    for var LTry := daLeft to daBottom do
    begin
      if LTry in LFallbackAreas then
      begin
        LFallback := LTry;
        Break;
      end;
    end;
  end;

  if LFallback = daNone then
  begin
    { 어느 방향도 허용되지 않는다 — 보내는 쪽으로 되돌린다(유실 방지). }
    ATarget.FPanels.Remove(LPanel);
    RegisterPanel(LPanel);
    var LHomeAnchor := FirstPanelOf(FLayout.Root);
    if LHomeAnchor = '' then
    begin
      FLayout.AddFirstPanel(APanelId);
    end
    else
    begin
      FLayout.DockPanel(FLayout.FindLeafOf(LHomeAnchor), daCenter, APanelId);
    end;

    Relayout;
    DoLayoutChanged;
    Exit;
  end;

  ATarget.DockPanel(LAnchor, LFallback, APanelId);
end;

procedure TDockManager.FloatPanelAt(const APanelId: string; const AScreenPos: TPoint);
begin
  { 커서가 캡션 안쪽에 오도록 살짝 왼쪽/위로 둔다. 치수는 논리값이라 호스트의 배율로 올린다 —
    px 로 두면 150% 화면에서 띄운 창이 기본 크기의 2/3 로 줄어든다. }
  var LPPI := FHost.CurrentPPI;
  var LLeftTop := TPoint.Create(AScreenPos.X - MulDiv(DOCK_FLOAT_GRAB_X, LPPI, 96),
    AScreenPos.Y - MulDiv(DOCK_FLOAT_GRAB_Y, LPPI, 96));
  FloatPanel(APanelId, TRect.Create(LLeftTop, MulDiv(DOCK_FLOAT_DEFAULT_W, LPPI, 96),
    MulDiv(DOCK_FLOAT_DEFAULT_H, LPPI, 96)));
end;

procedure TDockManager.FloatPanel(const APanelId: string; const AScreenBounds: TRect);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  { 주의: 띄우기를 막은 판은 제자리에 남는다 — 레이아웃에서 빼지 않는다.
    (빼고 창을 안 띄우면 그대로 사라진다.) }
  if not IsMovable(LPanel) or not LPanel.AllowFloat then
  begin
    Exit;
  end;

  // 이미 플로팅 중이면 새로 띄우지 않는다.
  if FFloatOfPanel.ContainsKey(APanelId) then
  begin
    Exit;
  end;

  { 자동 숨김으로 접혀 있었으면 가장자리에서 거둔다 — 두 상태에 동시에 있으면 스트립 탭이
    떠 있는 판을 가리키게 된다. }
  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    if SameText(FPoppedId, APanelId) then
    begin
      CollapsePopout;
    end;

    FHiddenEdge.Remove(APanelId);
    LPanel.Pinned := True;
    RebuildStrips;
  end;

  if Assigned(FLayout.FindLeafOf(APanelId)) then
  begin
    // 빼기 전에 복귀용 위치를 기억한다(더블클릭·재도킹으로 원래 자리로 돌아가게).
    RememberLocation(APanelId);
    FLayout.RemovePanel(APanelId);
  end;

  var LFloat := TDockFloatForm.Create(Self);
  FFloats.Add(LFloat);
  FFloatOfPanel.Add(APanelId, LFloat);

  LFloat.Panel := LPanel;
  LFloat.BoundsRect := AScreenBounds;
  LFloat.Show;

  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.RedockFloating(const APanelId, ATargetId: string; AArea: TDockArea);
begin
  if not DiscardFloat(APanelId) then
  begin
    Exit;
  end;

  // 도크 트리에 다시 붙인다.
  if Assigned(FLayout.FindLeafOf(ATargetId)) then
  begin
    DockPanelDropped(ATargetId, AArea, APanelId);
    Exit;
  end;

  { 주의: 대상이 사라졌어도 <b>반드시 어딘가에 붙인다</b>. 창에서 이미 떼어냈으므로 여기서
    되돌리지 않으면 패널은 부모 없는 상태로 남아 화면에서 사라진다.
    "루트가 빈 리프" 가 아닌 경우도 처리한다. }
  if FLayout.Root.IsLeaf and (FLayout.Root.PanelCount = 0) then
  begin
    FLayout.AddFirstPanel(APanelId);
  end
  else
  begin
    var LAnchor := FirstPanelOf(FLayout.Root);
    if LAnchor = '' then
    begin
      FLayout.AddFirstPanel(APanelId);
    end
    else
    begin
      FLayout.DockPanel(FLayout.FindLeafOf(LAnchor), daCenter, APanelId);
    end;
  end;

  Relayout;
  DoLayoutChanged;
end;

function TDockManager.FirstPanelOf(ANode: TDockNode): string;
begin
  Result := '';
  if not Assigned(ANode) then
  begin
    Exit;
  end;

  if ANode.IsLeaf then
  begin
    if ANode.PanelCount > 0 then
    begin
      Result := ANode.Panels[0];
    end;

    Exit;
  end;

  for var I := 0 to ANode.ChildCount - 1 do
  begin
    Result := FirstPanelOf(ANode.Children[I]);
    if Result <> '' then
    begin
      Exit;
    end;
  end;
end;

procedure TDockManager.RememberLocation(const APanelId: string);
begin
  var LLeaf := FLayout.FindLeafOf(APanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  var LRefId := '';
  var LArea := daCenter;

  // 1) 같은 존(탭)에 다른 패널이 있으면 그 옆(탭 합류)으로 복귀하도록 기억한다.
  for var I := 0 to LLeaf.PanelCount - 1 do
  begin
    if not SameText(LLeaf.Panels[I], APanelId) then
    begin
      LRefId := LLeaf.Panels[I];
      LArea := daCenter;
      Break;
    end;
  end;

  // 2) 존에 혼자면, 형제 존의 대표 패널과 분할 방향으로 복귀 변을 정한다.
  if LRefId = '' then
  begin
    var LParent := LLeaf.Parent;
    if Assigned(LParent) and not LParent.IsLeaf then
    begin
      var LOurIndex := -1;
      for var I := 0 to LParent.ChildCount - 1 do
      begin
        if LParent.Children[I] = LLeaf then
        begin
          LOurIndex := I;
          Break;
        end;
      end;

      // 바로 뒤(오른쪽/아래) 이웃을 우선, 없으면 바로 앞을 쓴다.
      var LNeighbor: TDockNode := nil;
      var LNeighborAfter := True;
      if (LOurIndex >= 0) and (LOurIndex + 1 < LParent.ChildCount) then
      begin
        LNeighbor := LParent.Children[LOurIndex + 1];
        LNeighborAfter := True;
      end
      else
      if LOurIndex - 1 >= 0 then
      begin
        LNeighbor := LParent.Children[LOurIndex - 1];
        LNeighborAfter := False;
      end;

      if Assigned(LNeighbor) then
      begin
        LRefId := FirstPanelOf(LNeighbor);
        if LRefId <> '' then
        begin
          // 이웃 기준으로 우리가 원래 있던 변을 고른다(수평 분할이면 좌/우, 수직이면 상/하).
          if LParent.Orientation = doHorizontal then
          begin
            if LNeighborAfter then
            begin
              LArea := daLeft;
            end
            else
            begin
              LArea := daRight;
            end;
          end
          else
          begin
            if LNeighborAfter then
            begin
              LArea := daTop;
            end
            else
            begin
              LArea := daBottom;
            end;
          end;
        end;
      end;
    end;
  end;

  FLastDock.AddOrSetValue(APanelId, TPair<string, TDockArea>.Create(LRefId, LArea));
end;

procedure TDockManager.ActivatePanel(const APanelId: string);
begin
  var LLeaf := FLayout.FindLeafOf(APanelId);
  if not Assigned(LLeaf) then
  begin
    Exit;
  end;

  var LIdx := LLeaf.IndexOfPanel(APanelId);
  if LIdx >= 0 then
  begin
    LLeaf.ActiveIndex := LIdx;
    Relayout;
    DoLayoutChanged;
  end;
end;

function TDockManager.IsPanelVisible(const APanelId: string): Boolean;
begin
  Result := Assigned(FLayout.FindLeafOf(APanelId)) or FFloatOfPanel.ContainsKey(APanelId);
end;

procedure TDockManager.RedockToLast(const APanelId: string);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 플로팅 중이면 창을 거둔다(패널 객체는 보존).
  DiscardFloat(APanelId);

  // 이미 도킹돼 있으면 활성 탭으로만 만든다.
  if Assigned(FLayout.FindLeafOf(APanelId)) then
  begin
    ActivatePanel(APanelId);
    Exit;
  end;

  // 기억된 위치가 있고 그 기준 패널이 아직 살아 있으면 그 옆에 복귀한다.
  var LHint: TPair<string, TDockArea>;
  if FLastDock.TryGetValue(APanelId, LHint) and (LHint.Key <> '')
    and Assigned(FLayout.FindLeafOf(LHint.Key)) then
  begin
    FLayout.DockPanel(FLayout.FindLeafOf(LHint.Key), LHint.Value, APanelId);
  end
  else
  if FLayout.Root.IsLeaf and (FLayout.Root.PanelCount = 0) then
  begin
    // 도크가 비어 있으면 첫 패널로 넣는다.
    FLayout.AddFirstPanel(APanelId);
  end
  else
  begin
    // 폴백 — 루트의 첫 패널 존에 탭으로 합류시킨다.
    var LFirst := FirstPanelOf(FLayout.Root);
    if LFirst <> '' then
    begin
      FLayout.DockPanel(FLayout.FindLeafOf(LFirst), daCenter, APanelId);
    end
    else
    begin
      FLayout.AddFirstPanel(APanelId);
    end;
  end;

  Relayout;
  DoLayoutChanged;
  ActivatePanel(APanelId);
end;

procedure TDockManager.ShowPanel(const APanelId: string);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  // 도킹돼 있으면 활성화만.
  if Assigned(FLayout.FindLeafOf(APanelId)) then
  begin
    ActivatePanel(APanelId);
    Exit;
  end;

  { 자동 숨김이면 가장자리에서 펼친다 — 되붙이면 사람이 고른 「접어 두기」가 풀린다.
    이미 펼쳐져 있으면 그대로 둔다(PopOutPanel 은 같은 판을 다시 부르면 접는다). }
  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    if not SameText(FPoppedId, APanelId) then
    begin
      PopOutPanel(APanelId);
    end;

    Exit;
  end;

  // 플로팅 중이면 창을 앞으로 올린다.
  var LFloat: TDockFloatForm;
  if FFloatOfPanel.TryGetValue(APanelId, LFloat) then
  begin
    LFloat.Show;
    LFloat.BringToFront;
    CheckShownAll;
    Exit;
  end;

  // 닫혀 있으면 마지막 도크 위치로 재도킹한다.
  RedockToLast(APanelId);
end;

procedure TDockManager.HandlePanelCaptionDblClick(ASender: TDockPanel);
begin
  // 플로팅 창 캡션 더블클릭 = 마지막 도크 위치로 복귀(표준 IDE 관례).
  if FFloatOfPanel.ContainsKey(ASender.PanelId) then
  begin
    RedockToLast(ASender.PanelId);
  end;
end;

procedure TDockManager.HandlePanelRedock(ASender: TDockPanel);
begin
  // 캡션의 도크 복귀 버튼 = 마지막 도크 위치로 복귀.
  RedockToLast(ASender.PanelId);
end;

procedure TDockManager.HandlePanelDragStart(ASender: TDockPanel; const AScreenPos: TPoint);
begin
  { 주의: 움직일 수 없는 판은 고스트·가이드를 아예 띄우지 않는다 — 다이아몬드가 보이면
    「붙일 수 있다」로 읽힌다. 같은 탭 줄 안의 순서 바꾸기는 사이트가 놓는 자리를 보고
    OnPanelReorder 로 따로 내므로 여기서 막아도 그대로 된다. }
  { 주의: 단, <b>이미 띄운 판</b>의 창 이동은 막지 않는다 — 잠금은 「배치를 바꾸지 마라」이지
    「창을 화면에서 옮기지 마라」가 아니다. 막으면 잠그기 전에 띄운 창이 그 자리에 박힌다.
    그때는 가이드만 안 띄우고, 놓을 때 도킹·다른 호스트 판정을 건너뛴다(DragEnd). }
  var LFloat: TDockFloatForm;
  var LIsFloating := FFloatOfPanel.TryGetValue(ASender.PanelId, LFloat);
  FDragBlocked := not IsMovable(ASender);
  if FDragBlocked and not LIsFloating then
  begin
    FDragFloating := False;
    Exit;
  end;

  FDragPanelId := ASender.PanelId;
  FDragTargetId := '';
  FDragArea := daNone;
  FDragCancelled := False;

  // 이 패널이 이미 플로팅 창 안에 있으면 = 창 이동 모드.
  FDragFloating := LIsFloating;
  if FDragFloating then
  begin
    // 창 좌상단과 커서의 오프셋을 보관해 이동 중 커서 상대 위치를 유지한다.
    FDragOffset := TPoint.Create(LFloat.Left - AScreenPos.X, LFloat.Top - AScreenPos.Y);
    if FDragBlocked then
    begin
      Exit;
    end;
  end
  else
  begin
    // 도킹된 패널을 떼어내는 중 — 실제 창이 아직 없으므로, 패널(도크 존) 크기의 반투명
    // 고스트를 커서에 띄워 "무엇을 어디로" 끌고 있는지 보여준다.
    FGhost.Show(TSize.Create(ASender.Width, ASender.Height), AScreenPos);
  end;

  { 도크 위 재배치/재도킹 표시용 가이드 오버레이를 띄운다.
    주의: 오버레이 창을 <b>이 패널이 갈 수 있는 모든 호스트를 덮는 사각형</b>으로 만든다.
      자기 호스트 크기로만 만들면 다른 호스트 위에 그린 다이아몬드가 창 밖이라 잘려 안 보인다
      (호스트 간 이동의 함정).
    주의: 세션을 <b>먼저</b> 연다 — 접혀 있던 빈 호스트가 놓일 띠를 펼쳐야 아래 합집합에 든다. }
  BeginDragSession;

  var LHostScreen := TRect.Create(
    FHost.ClientToScreen(FHost.ClientRect.TopLeft),
    FHost.ClientToScreen(FHost.ClientRect.BottomRight));

  if FManagers <> nil then
  begin
    for var LManager in FManagers do
    begin
      if (LManager = Self) or (LManager.FHost = nil) or not LManager.FHost.Showing then
      begin
        Continue;
      end;

      if not LManager.AcceptsPanel(ASender) then
      begin
        Continue;
      end;

      var LOtherRect := TRect.Create(
        LManager.FHost.ClientToScreen(LManager.FHost.ClientRect.TopLeft),
        LManager.FHost.ClientToScreen(LManager.FHost.ClientRect.BottomRight));
      LHostScreen := TRect.Union(LHostScreen, LOtherRect);
    end;
  end;

  FGuides.BeginSession(LHostScreen);
end;

procedure TDockManager.HandlePanelDragMove(ASender: TDockPanel; const AScreenPos: TPoint);
begin
  // 막힌 끌기라도 띄운 창이면 아래 창 이동만 한다(가이드 세션을 열지 않았으므로 판정은 건너뛴다).
  if FDragBlocked and not FDragFloating then
  begin
    Exit;
  end;

  // 플로팅 창 이동 — 커서를 따라 창을 옮긴다.
  if FDragFloating then
  begin
    var LFloat: TDockFloatForm;
    if FFloatOfPanel.TryGetValue(FDragPanelId, LFloat) then
    begin
      LFloat.SetBounds(AScreenPos.X + FDragOffset.X, AScreenPos.Y + FDragOffset.Y,
        LFloat.Width, LFloat.Height);
    end;
  end;

  // 떼어내기 고스트 — 커서를 따라 옮긴다.
  if FGhost.Active then
  begin
    FGhost.MoveTo(AScreenPos);
  end;

  if not FGuides.Active then
  begin
    Exit;
  end;

  var LZone: TRect;
  var LPreview: TRect;
  var LArea: TDockArea;
  var LTargetId: string;
  var LAllowed: TDockAreas;

  var LDragPanel := FindPanel(FDragPanelId);
  if not Assigned(LDragPanel) then
  begin
    Exit;   { 드래그 중인 패널을 못 찾으면 판정할 것이 없다 }
  end;

  { 주의: ESC — 끌던 것을 취소한다. 마우스 캡처는 패널이 쥐고 있어 여기서 놓을 수 없으므로,
    표시를 지우고 취소 표식만 세운다. 실제 드롭(DragEnd)이 그 표식을 보고 아무 일도 하지 않는다.
    GetAsyncKeyState 를 쓰는 이유 — 드래그 중에는 마우스 캡처 탓에 키 메시지가 오지 않는다. }
  if (GetAsyncKeyState(VK_ESCAPE) and $8000) <> 0 then
  begin
    FDragCancelled := True;
    FDragTargetId := '';
    FDragArea := daNone;
    FGuides.Update(TRect.Empty, TRect.Empty, daNone, []);
    FGhost.Hide;
    Exit;
  end;

  { 커서가 <b>다른 호스트</b> 위면 그쪽 레이아웃에 물어 가이드를 그린다 — 존·프리뷰가 화면
    좌표라 오버레이는 그대로 쓸 수 있다. 실제 이관은 DragEnd 가 한다.
    주의: 가이드가 안 보이면 사용자는 "여기엔 못 붙이는구나" 로 읽는다 — 붙는데 표시가 없으면
      그것대로 버그다. }
  var LHit: Boolean;
  if not PointOverHost(AScreenPos) then
  begin
    var LOther := ManagerAt(LDragPanel, AScreenPos);
    if Assigned(LOther) then
    begin
      LHit := LOther.DropInfoAt(LDragPanel, AScreenPos, LZone, LPreview, LArea, LTargetId, LAllowed);
      if LHit then
      begin
        { 주의: <b>여기서도 다이아몬드 칸이 이긴다.</b> <b>다른 도크로 옮기는 드래그는 거의 다
          이 갈래</b>다(팔레트↔왼쪽 도크) — 여기서 칸 판정을 건너뛰면 「칸은 보이는데 고를 수가
          없다」가 된다. }
        ApplyGuideCell(AScreenPos, LOther, LZone, LArea, LPreview, LAllowed);

        { 대상 id 는 저쪽 트리의 것이라 이쪽 DragEnd 의 같은-호스트 경로가 쓰면 안 된다.
          비워 두면 그 경로가 "대상 없음" 으로 보고, 앞선 이관 분기가 먼저 처리한다.
          주의: 방향은 따로 들고 다니지 않는다 — 이관은 <c>TransferPanelTo</c> 가 <b>같은
          헬퍼로 다시 물어</b> 정한다. 상태를 하나 더 두면 그것이 또 갈릴 자리가 된다. }
        FDragTargetId := '';
        FDragArea := daNone;
        FGuides.Update(LZone, LPreview, LArea, LAllowed);
        FGuides.BringToFront;
        Exit;
      end;
    end;
  end;

  if DropInfoAt(LDragPanel, AScreenPos, LZone, LPreview, LArea, LTargetId, LAllowed) then
  begin
    { 주의: <b>다이아몬드 칸을 가리키고 있으면 그 방향이 이긴다.</b>
      <c>DropInfoAt</c> 의 방향은 「커서가 존의 어느 <b>변</b>에 가까운가」로 정해지는데,
      다이아몬드는 존 <b>한가운데</b>에 그려진다 — 칸에 커서를 올리면 어느 변에도 가깝지
      않아 늘 가운데가 잡힌다(「칸은 보이는데 고를 수가 없다」).
      주의: <b>이전 프레임의 칸 좌표</b>로 맞힌다. 그것이 지금 화면에 그려져 있는 것이고,
      사용자가 겨눈 것도 그것이다 — 이번 프레임 값으로 다시 계산하면 존이 바뀌는 순간
      겨눈 칸과 다른 것을 집는다. }
    ApplyGuideCell(AScreenPos, Self, LZone, LArea, LPreview, LAllowed);

    FDragTargetId := LTargetId;
    FDragArea := LArea;
    FGuides.Update(LZone, LPreview, LArea, LAllowed);
    // 플로팅 창·고스트가 가이드를 가리지 않도록 가이드를 앞으로 올린다.
    if FDragFloating or FGhost.Active then
    begin
      FGuides.BringToFront;
    end;
  end
  else
  begin
    // 유효 대상 없음 — 프리뷰/다이아몬드 지운다.
    FDragTargetId := '';
    FDragArea := daNone;
    FGuides.Update(TRect.Empty, TRect.Empty, daNone, []);
  end;
end;

procedure TDockManager.HandlePanelDragEnd(ASender: TDockPanel; const AScreenPos: TPoint);
begin
  { 막힌 끌기는 아무 데도 붙이지 않는다. 띄운 창이었다면 이동 중에 이미 옮겨 두었으므로
    놓인 자리에 그대로 둔다. }
  if FDragBlocked then
  begin
    FDragBlocked := False;
    FDragPanelId := '';
    FDragFloating := False;
    Exit;
  end;

  { 주의: 세션은 놓기를 <b>다 처리한 뒤</b> 닫는다 — 먼저 닫으면 빈 호스트가 띠를 접어,
    방금 그 띠 위에 놓은 판이 「호스트 밖」으로 판정된다. }
  try
    DropDraggedPanel(AScreenPos);
  finally
    EndDragSession;
  end;
end;

procedure TDockManager.DropDraggedPanel(const AScreenPos: TPoint);
begin
  FGuides.EndSession;
  FGhost.Hide;

  { 주의: 놓는 시점에도 ESC 를 확인한다. GetAsyncKeyState 의 <b>최하위 비트</b>는 "지난 호출 이후
    한 번이라도 눌렸는가" 다 — 드래그 중 잠깐 눌렀다 뗀 경우 이동 이벤트가 더 오지 않아
    상위 비트(현재 눌림)만 보면 놓친다(자동화 테스트가 잡았다). }
  if (GetAsyncKeyState(VK_ESCAPE) and 1) <> 0 then
  begin
    FDragCancelled := True;
  end;

  // 판·탭이 캡처를 잃어 끌기를 접었다 — ESC 와 같이 취소로 끝낸다.
  if GDockDragCancel then
  begin
    FDragCancelled := True;
  end;

  { ESC 로 취소한 드래그 — 상태만 정리하고 아무 것도 옮기지 않는다. }
  if FDragCancelled then
  begin
    FDragCancelled := False;
    FDragPanelId := '';
    FDragTargetId := '';
    FDragArea := daNone;
    FDragFloating := False;
    Exit;
  end;

  var LDraggedId := FDragPanelId;
  var LTargetId := FDragTargetId;
  var LArea := FDragArea;
  var LFloating := FDragFloating;

  FDragPanelId := '';
  FDragTargetId := '';
  FDragArea := daNone;
  FDragFloating := False;

  // 유효 드롭 대상 = 방향이 정해졌고(LArea<>daNone) 자기 자신 위가 아님. LTargetId 가 ''
  // 인 경우는 '빈 도크에 첫 패널로 재도킹'(DropInfoAt 의 빈 존 경로)을 의미하므로 대상으로 본다.
  var LHasTarget := (LArea <> daNone) and not SameText(LTargetId, LDraggedId);

  { 주의: 다른 호스트 위에 떨어졌으면 그쪽으로 <b>이관</b>한다 — 자기 레이아웃만 보면
    "대상 없음" 으로 판정돼 패널이 사라진다. 자기 호스트 위가 아닐 때만
    찾으므로 같은 호스트 안 재배치는 아래 경로를 탄다. }
  if not PointOverHost(AScreenPos) then
  begin
    var LOther := ManagerAt(FindPanel(LDraggedId), AScreenPos);
    if Assigned(LOther) then
    begin
      TransferPanelTo(LDraggedId, LOther, AScreenPos);
      Exit;
    end;

    { 주의: 받아 주지 않는 도크 <b>위</b>에 놓았다면 제자리에 둔다 — 플로팅으로 떨어뜨리지 않는다.
      "여기엔 못 놓는다" 는 뜻이지 "떼어내라" 는 뜻이 아니다(자동화 테스트가 잡았다).
      도크가 아닌 빈 화면에 놓았을 때만 아래 FloatPanelAt 경로로 간다. }
    if HostOfAnyManagerAt(AScreenPos) then
    begin
      Exit;
    end;
  end;

  // 플로팅 창을 끌던 경우 — 도크 위 유효 대상이면 재도킹, 아니면 창 위치만 확정(그대로 플로팅).
  if LFloating then
  begin
    if LHasTarget then
    begin
      RedockFloating(LDraggedId, LTargetId, LArea);
    end;

    Exit;
  end;

  // 도크 패널을 끌던 경우 —
  //   유효 대상 있음 → 재배치.
  //   대상 없고 커서가 도크 밖 → 플로팅으로 분리.
  //   대상 없고 도크 안(빈 곳) → 제자리.
  if not LHasTarget then
  begin
    if not PointOverHost(AScreenPos) then
    begin
      FloatPanelAt(LDraggedId, AScreenPos);
    end;

    Exit;
  end;

  // 재도킹 = 원위치에서 뺀 뒤 대상 존에 붙인다. 대상은 패널 ID(문자열)로 참조하므로
  // 제거로 트리가 재구성돼도 유효하다.
  if not FLayout.RemovePanel(LDraggedId) then
  begin
    Exit;
  end;

  if not Assigned(FLayout.FindLeafOf(LTargetId)) then
  begin
    { 대상이 사라졌다 — 원 상태로 되살릴 수는 없지만 <b>반드시 어딘가에 다시 넣는다</b>.
      주의: 루트가 빈 리프가 아니어도 되살린다 — 아니면 패널이 트리 밖에 남아
        사이트가 해제되며 부모를 잃는다 = 화면에서 사라짐. }
    if FLayout.Root.IsLeaf and (FLayout.Root.PanelCount = 0) then
    begin
      FLayout.AddFirstPanel(LDraggedId);
    end
    else
    begin
      var LAnchor := FirstPanelOf(FLayout.Root);
      if LAnchor <> '' then
      begin
        FLayout.DockPanel(FLayout.FindLeafOf(LAnchor), daCenter, LDraggedId);
      end
      else
      begin
        FLayout.AddFirstPanel(LDraggedId);
      end;
    end;

    Relayout;
    DoLayoutChanged;
    Exit;
  end;

  DockPanelDropped(LTargetId, LArea, LDraggedId);
end;

function TDockManager.SaveLayout: string;
begin
  Result := FLayout.SaveToString(FHost.CurrentPPI);
end;

function TDockManager.LayoutKey: string;
begin
  Result := FDockGroup;
  if (Result = '') and Assigned(FHost) then
  begin
    { 그룹 이름이 없으면 호스트 컴포넌트 이름으로 구분한다 — 폼에 놓인 도크는 이름이 있다. }
    Result := FHost.Name;
    if (Result = '') and (FHost.Owner <> nil) then
    begin
      Result := FHost.Owner.Name;
    end;
  end;
end;

class function TDockManager.SaveAllLayouts: string;
begin
  if not Assigned(FManagers) then
  begin
    Exit(SaveLayouts([]));
  end;

  Result := SaveLayouts(FManagers.ToArray);
end;

class procedure TDockManager.LoadAllLayouts(const AText: string);
begin
  if not Assigned(FManagers) then
  begin
    Exit;
  end;

  LoadLayouts(FManagers.ToArray, AText);
end;

class function TDockManager.SaveLayouts(const AManagers: TArray<TDockManager>): string;
begin
  var LRoot := TJsonObject.Create;
  try
    var LHosts := LRoot.A['hosts'];

    for var LManager in AManagers do
    begin
      if not Assigned(LManager) then
      begin
        Continue;
      end;

      var LItem := LHosts.AddObject;
      LItem.S['key'] := LManager.LayoutKey;
      LItem.S['layout'] := LManager.SaveLayout;

      { 이 호스트가 현재 데리고 있는 패널 목록 — 복원 때 소속을 되돌리는 근거다. }
      var LIds := LItem.A['panels'];
      for var LPanel in LManager.FPanels do
      begin
        LIds.Add(LPanel.PanelId);
      end;

      var LFloats := LItem.A['floats'];
      for var LPair in LManager.FFloatOfPanel do
      begin
        var LBounds := LPair.Value.BoundsRect;
        var LFloat := LFloats.AddObject;
        LFloat.S['id'] := LPair.Key;
        LFloat.I['l'] := LBounds.Left;
        LFloat.I['t'] := LBounds.Top;
        LFloat.I['w'] := LBounds.Width;
        LFloat.I['h'] := LBounds.Height;
      end;

      var LHidden := LItem.A['hidden'];
      for var LPair in LManager.FHiddenEdge do
      begin
        var LEntry := LHidden.AddObject;
        LEntry.S['id'] := LPair.Key;
        LEntry.S['edge'] := DockAreaToStr(LPair.Value);
      end;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

class procedure TDockManager.LoadLayouts(const AManagers: TArray<TDockManager>; const AText: string);
begin
  if AText = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AText);
  if not Assigned(LRoot) then
  begin
    raise EDockError.Create(SRes(@SDockLayoutsParseFailed));
  end;

  try
    { 저장본의 각 호스트를 넘겨받은 매니저와 키로 짝짓는다. 짝이 없는 항목은 건너뛴다. }
    var LItems := DockJsonObjects(LRoot.PathArr('hosts'));
    var LMatched: TArray<TDockManager>;
    SetLength(LMatched, Length(LItems));
    for var I := 0 to High(LItems) do
    begin
      LMatched[I] := nil;
      var LKey := LItems[I].Str('key');
      { 주의: 이미 짝지은 매니저는 건너뛴다 — 같은 DockGroup 을 준 호스트들은 키가 같아, 건너뛰지 않으면 모든 항목이
        첫 호스트로 몰린다. 저장은 넘겨받은 순서대로 적으므로 같은 키끼리는 순서로 짝이 맞는다. }
      for var LManager in AManagers do
      begin
        if not (Assigned(LManager) and SameText(LManager.LayoutKey, LKey)) then
        begin
          Continue;
        end;

        var LTaken := False;
        for var J := 0 to I - 1 do
        begin
          LTaken := LTaken or (LMatched[J] = LManager);
        end;

        if not LTaken then
        begin
          LMatched[I] := LManager;
          Break;
        end;
      end;
    end;

    { ⓪ 띄운 창·자동 숨김을 먼저 거둔다 — 남겨 두면 저장 때 트리에 있던 판이 트리와 띄운 창에
      동시에 들어가 같은 판이 두 군데 붙는다. }
    for var LManager in LMatched do
    begin
      if Assigned(LManager) then
      begin
        LManager.ClearDetachedForLoad;
      end;
    end;

    { ① 소속부터 되돌린다 — 레이아웃을 먼저 읽으면 아직 없는 패널 ID 가 걷어내진다. }
    for var I := 0 to High(LItems) do
    begin
      var LTarget := LMatched[I];
      if not Assigned(LTarget) then
      begin
        Continue;
      end;

      var LIds := LItems[I].PathArr('panels');
      if not Assigned(LIds) then
      begin
        Continue;
      end;

      for var J := 0 to LIds.Count - 1 do
      begin
        if LIds.Types[J] <> jdtString then
        begin
          Continue;   { 손상된 원소 — floats/hidden 의 객체 검사와 같은 까닭 }
        end;

        var LId := LIds.S[J];
        if (LId = '') or Assigned(LTarget.FindPanel(LId)) then
        begin
          Continue;   { 이미 제자리 }
        end;

        { 다른 매니저가 데리고 있으면 옮겨 온다. }
        for var LOther in AManagers do
        begin
          if not Assigned(LOther) or (LOther = LTarget) then
          begin
            Continue;
          end;

          var LPanel := LOther.FindPanel(LId);
          if not Assigned(LPanel) then
          begin
            Continue;
          end;

          LOther.ForgetPanel(LId);
          LTarget.RegisterPanel(LPanel);
          LTarget.FUndocked.AddOrSetValue(LId, True);   // 자리를 정하기 전까지 안전망이 끌어올리지 않게
          Break;
        end;
      end;
    end;

    { ② 각 호스트의 트리를 복원한다. 빈 문자열은 「트리 없음」이라 지금 트리를 둔다. }
    for var I := 0 to High(LItems) do
    begin
      var LLayoutText := LItems[I].Str('layout');
      if Assigned(LMatched[I]) and (LLayoutText <> '') then
      begin
        LMatched[I].LoadLayout(LLayoutText);
      end;
    end;

    { ③ 띄운 창을 다시 띄운다. 좌표는 화면 물리 px 그대로이고, 보이지 않는 곳이면 옮긴다. }
    for var I := 0 to High(LItems) do
    begin
      var LManager := LMatched[I];
      if not Assigned(LManager) then
      begin
        Continue;
      end;

      for var LFloat in DockJsonObjects(LItems[I].PathArr('floats')) do
      begin
        var LId := LFloat.Str('id');
        var LWidth := LFloat.Int('w');
        var LHeight := LFloat.Int('h');
        if (LId = '') or (LWidth <= 0) or (LHeight <= 0) then
        begin
          Continue;
        end;

        var LBounds := TRect.Create(
          TPoint.Create(LFloat.Int('l'), LFloat.Int('t')),
          LWidth, LHeight);
        LManager.FloatPanel(LId, OnScreenBounds(LBounds));
      end;
    end;

    { ④ 자동 숨김을 되돌린다. }
    for var I := 0 to High(LItems) do
    begin
      var LManager := LMatched[I];
      if not Assigned(LManager) then
      begin
        Continue;
      end;

      for var LEntry in DockJsonObjects(LItems[I].PathArr('hidden')) do
      begin
        var LId := LEntry.Str('id');
        if LId <> '' then
        begin
          LManager.AutoHideTo(LId, DockStrToArea(LEntry.Str('edge')));
        end;
      end;
    end;

    { ⑤ 어디에도 자리 잡지 못한 판은 「닫힘」으로 맞춘다. }
    for var LManager in LMatched do
    begin
      if Assigned(LManager) then
      begin
        LManager.RecomputeUndocked;
        LManager.Relayout;
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

class function TDockManager.OnScreenBounds(const ABounds: TRect): TRect;
begin
  Result := ABounds;

  { 주의: 겹치기만 하면 되는 것이 아니다 — 제목줄이 잡을 만큼 작업 영역 안에 있어야 한다. 빠진 모니터에 걸쳐 있던 창이
    한 조각만 남은 모니터에 걸치면 제목줄이 화면 밖이라 옮길 수 없었다. 그때는 그 모니터 안으로 당긴다. }
  var LMon := Screen.MonitorFromRect(ABounds, mdNull);
  if Assigned(LMon) then
  begin
    var LWorkArea := LMon.WorkareaRect;
    var LCaption := TRect.Create(ABounds.Left, ABounds.Top, ABounds.Right, ABounds.Top + 24);
    var LSeen: TRect;
    if IntersectRect(LSeen, LCaption, LWorkArea) and (LSeen.Width >= Min(80, ABounds.Width)) and
       (LSeen.Height >= 12) then
    begin
      Exit;
    end;

    var LW := Min(ABounds.Width, LWorkArea.Width);
    var LH := Min(ABounds.Height, LWorkArea.Height);
    Result := TRect.Create(TPoint.Create(EnsureRange(ABounds.Left, LWorkArea.Left, LWorkArea.Right - LW),
      EnsureRange(ABounds.Top, LWorkArea.Top, LWorkArea.Bottom - LH)), LW, LH);
    Exit;
  end;

  var LPrimary := Screen.PrimaryMonitor;
  if not Assigned(LPrimary) then
  begin
    Exit;
  end;

  var LWork := LPrimary.WorkareaRect;
  var LWidth := Min(ABounds.Width, LWork.Width);
  var LHeight := Min(ABounds.Height, LWork.Height);
  var LLeft := LWork.Left + (LWork.Width - LWidth) div 2;
  var LTop := LWork.Top + (LWork.Height - LHeight) div 2;
  Result := TRect.Create(TPoint.Create(LLeft, LTop), LWidth, LHeight);
end;

procedure TDockManager.ClearDetachedForLoad;
begin
  CollapsePopout;

  for var LId in FFloatOfPanel.Keys.ToArray do
  begin
    DiscardFloat(LId);
    FUndocked.AddOrSetValue(LId, True);
  end;

  for var LId in FHiddenEdge.Keys.ToArray do
  begin
    var LPanel := FindPanel(LId);
    if Assigned(LPanel) then
    begin
      LPanel.Pinned := True;
    end;

    FUndocked.AddOrSetValue(LId, True);
  end;

  FHiddenEdge.Clear;
  RebuildStrips;
end;

function TDockManager.DiscardFloat(const APanelId: string): Boolean;
begin
  var LFloat: TDockFloatForm;
  Result := FFloatOfPanel.TryGetValue(APanelId, LFloat);
  if not Result then
  begin
    Exit;
  end;

  { 주의: 판을 먼저 떼어 낸다 — 창은 판을 소유하지 않지만 자식으로 품고 있어, 떼지 않고 해제하면
    판까지 함께 파괴된다.
    주의: Free 가 아니라 Release — 이 호출은 대개 그 창 안 판의 마우스 이벤트(캡션 끌기·닫기·
    더블클릭)에서 올라온 것이라, 즉시 해제하면 반환 경로가 죽은 창을 밟는다. }
  LFloat.DetachPanel;
  FFloatOfPanel.Remove(APanelId);
  FFloats.Remove(LFloat);
  LFloat.Release;
end;

procedure TDockManager.ForgetPanel(const APanelId: string);
begin
  if SameText(FPoppedId, APanelId) then
  begin
    CollapsePopout;
  end;

  DiscardFloat(APanelId);

  if FHiddenEdge.ContainsKey(APanelId) then
  begin
    FHiddenEdge.Remove(APanelId);
    RebuildStrips;
  end;

  FLayout.RemovePanel(APanelId);
  FLastDock.Remove(APanelId);
  FUndocked.Remove(APanelId);
  FEverPlaced.Remove(APanelId);

  var LPanel := FindPanel(APanelId);
  if Assigned(LPanel) then
  begin
    LPanel.Pinned := True;
    FPanels.Remove(LPanel);
  end;

  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.RecomputeUndocked;
begin
  FUndocked.Clear;
  for var LPanel in FPanels do
  begin
    if (LPanel.PanelId <> '') and not Assigned(FLayout.FindLeafOf(LPanel.PanelId))
      and not FFloatOfPanel.ContainsKey(LPanel.PanelId)
      and not FHiddenEdge.ContainsKey(LPanel.PanelId) then
    begin
      FUndocked.AddOrSetValue(LPanel.PanelId, True);
    end;
  end;
end;

procedure TDockManager.LoadLayout(const AText: string);
begin
  FLayout.LoadFromString(AText, FHost.CurrentPPI);

  // 복원된 트리에 등록되지 않은 패널 ID 가 있으면 걷어낸다(구버전 설정·삭제된 툴창 방어).
  for var LId in FLayout.AllPanels do
  begin
    if not Assigned(FindPanel(LId)) then
    begin
      FLayout.RemovePanel(LId);
    end;
  end;

  { 반대 방향도 맞춘다 — 등록돼 있는데 저장된 트리에 없는 패널은 "저장 당시 닫혀 있던" 것이다. }
  RecomputeUndocked;

  Relayout;
  DoLayoutChanged;
end;

procedure TDockManager.DoLayoutChanged;
begin
  if Assigned(FOnLayoutChanged) then
  begin
    FOnLayoutChanged(Self);
  end;
end;

{$ENDREGION}

var
  ManagerResStrings: array[0..3] of TResStringItem;

initialization
  ManagerResStrings[0].Res := @SDockHostNil; ManagerResStrings[0].Name := 'SDockHostNil';
  ManagerResStrings[1].Res := @SDockPanelIdEmpty; ManagerResStrings[1].Name := 'SDockPanelIdEmpty';
  ManagerResStrings[2].Res := @SDockAnchorPanelNotFound; ManagerResStrings[2].Name := 'SDockAnchorPanelNotFound';
  ManagerResStrings[3].Res := @SDockLayoutsParseFailed; ManagerResStrings[3].Name := 'SDockLayoutsParseFailed';
  RegisterLangStrings('Vcl.Dock.Manager', ManagerResStrings);

finalization
  UnregisterLangStrings(ManagerResStrings);

end.
