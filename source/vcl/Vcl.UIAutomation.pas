/// <summary>UI Automation 서버 사이드 프로바이더 COM 선언 — SC 라이브러리가 쓰는 표면만.
///   RTL 의 <c>Winapi.UIAutomation</c> 은 Delphi 13 에서 도입돼 12 Athens 에는 없다. 그 유닛에
///   의존하면 라이브러리가 12 에서 컴파일되지 않으므로, 필요한 선언만 여기에 둔다.</summary>
/// <remarks>
///   <para>여기 담긴 것은 Microsoft 가 공표한 COM ABI 다(MSDN, Windows SDK 의
///   <c>uiautomationcore.h</c>). IID·메서드 순서·상수 값은 사실이며 구현체가 무엇이든 같아야 한다.</para>
///
///   <para>주의: <b>이 유닛의 오류는 조용하다.</b> IID 가 한 바이트만 달라도 컴파일은 되고, 예외도 로그도
///   없이 그 패턴만 접근성 트리에서 사라진다. 메서드 순서가 어긋나면 vtable 이 밀려 엉뚱한 함수가
///   호출된다. 따라서 이 파일은 <b>눈으로 검사하지 않는다</b> — <c>uia/tools/verify_uia_subset.py</c>
///   가 RTL 원본과 GUID·메서드 순서·시그니처·상수 값을 기계 대조한다. 손대면 반드시 다시 돌릴 것.</para>
///
///   <para>주의: <b>열거형은 안 쓰는 멤버도 전부 선언한다.</b> 서수(ordinal)가 그대로 ABI 를 건너가므로
///   중간 멤버를 빼면 뒤의 값이 밀린다. 예: <c>ExpandCollapseState</c> 에서
///   <c>PartiallyExpanded</c> 를 빼면 <c>LeafNode</c> 가 3 이 아니라 2 로 전달된다.</para>
///
///   <para>식별자 철자·대소문자·파라미터명은 ABI 문서를 따르며 이 저장소의 명명 규칙(<c>A</c> 접두어
///   등)을 적용하지 않는다 — 원본과 기계 대조가 가능해야 하기 때문이다.</para>
/// </remarks>
unit Vcl.UIAutomation;

{ 주의: COM ABI 의 열거형은 <b>4바이트</b>다. 델파이 기본은 최소 크기(1바이트)라,
  이것을 걸지 않으면 <c>out pRetVal: ToggleState</c> 같은 자리에서 <b>1바이트만 쓰고</b>
  나머지 3바이트를 클라이언트가 쓰레기로 읽는다. 대개 0 초기화 덕에 우연히 동작해
  드러나지 않는다 — 이 유닛 머리말이 말하는 "조용한 오류"의 전형이다.
  RTL 의 Winapi.UIAutomation 도 같은 지시어를 유닛 전체에 건다. }
{$MINENUMSIZE 4}

interface

{$REGION 'uses'}
uses
  System.Variants,
  Winapi.Windows,
  Winapi.ActiveX;   { SAFEARRAY — 재선언하지 않고 그대로 쓴다 }
{$ENDREGION}

type
  /// <summary>패턴 식별자(UIA_*PatternId).</summary>
  UIA_PATTERN_ID = Cardinal;
  /// <summary>프로퍼티 식별자(UIA_*PropertyId).</summary>
  UIA_PROPERTY_ID = Cardinal;
  /// <summary>
  ///   이벤트 식별자(UIA_*EventId).
  /// </summary>
  /// <remarks>
  ///   주의: RTL 과 같이 <b>부호 있는 정수</b>다(<c>UIA_PROPERTY_ID</c> 는 <c>Cardinal</c> 이라
  ///   둘을 섞으면 W1024 가 난다 — 서로 다른 타입인 것이 맞다).
  /// </remarks>
  UIA_EVENT_ID = Integer;

  /// <summary>프로바이더 종류 플래그. 열거형이 아니라 비트마스크라 정수다.</summary>
  ProviderOptions = Integer;

  /// <summary>단편 탐색 방향. 전체 멤버를 선언한다(서수가 ABI 를 건너간다).</summary>
  NavigateDirection = (
    NavigateDirection_Parent,
    NavigateDirection_NextSibling,
    NavigateDirection_PreviousSibling,
    NavigateDirection_FirstChild,
    NavigateDirection_LastChild
  );

  /// <summary>토글 상태. 전체 멤버를 선언한다.</summary>
  ToggleState = (
    ToggleState_Off,
    ToggleState_On,
    ToggleState_Indeterminate
  );

  /// <summary>펼침/접힘 상태. 주의: PartiallyExpanded 를 쓰지 않더라도 빼면 LeafNode 서수가 밀린다.</summary>
  ExpandCollapseState = (
    ExpandCollapseState_Collapsed,
    ExpandCollapseState_Expanded,
    ExpandCollapseState_PartiallyExpanded,
    ExpandCollapseState_LeafNode
  );

  /// <summary>구조 변경의 종류. 주의: 안 쓰는 멤버도 전부 선언한다(서수가 ABI 를 건너간다).</summary>
  StructureChangeType = (
    StructureChangeType_ChildAdded,
    StructureChangeType_ChildRemoved,
    StructureChangeType_ChildrenInvalidated,
    StructureChangeType_ChildrenBulkAdded,
    StructureChangeType_ChildrenBulkRemoved,
    StructureChangeType_ChildrenReordered
  );

  /// <summary>스크롤 증감량. 주의: NoAmount 를 쓰지 않더라도 빼면 Increment 값들이 밀린다.</summary>
  ScrollAmount = (
    ScrollAmount_LargeDecrement,
    ScrollAmount_SmallDecrement,
    ScrollAmount_NoAmount,
    ScrollAmount_LargeIncrement,
    ScrollAmount_SmallIncrement
  );

  /// <summary>요소 경계 사각형. 주의: right/bottom 이 아니라 width/height 다.</summary>
  UiaRect = record
    left: Double;
    top: Double;
    width: Double;
    height: Double;
  end;
  PUiaRect = ^UiaRect;

type
  IRawElementProviderSimple = interface;
  IRawElementProviderFragment = interface;
  IRawElementProviderFragmentRoot = interface;

  /// <summary>모든 프로바이더의 기본. 패턴·프로퍼티 조회 진입점.</summary>
  IRawElementProviderSimple = interface(IUnknown)
  ['{D6DD68D1-86FD-4332-8666-9ABEDEA2D24C}']
    /// <summary>이 프로바이더의 종류 플래그(ProviderOptions_* 비트 조합)를 돌려준다.</summary>
    function get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
    /// <summary>patternId 에 해당하는 패턴 프로바이더를 pRetVal 로 돌려준다.</summary>
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    /// <summary>propertyId 속성의 현재 값을 돌려준다.</summary>
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
    /// <summary>이 프로바이더를 호스팅하는 상위 프로바이더를 돌려준다.</summary>
    function get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
  end;

  /// <summary>트리 안에서 위치를 갖는 요소. 탐색·경계·포커스를 제공한다.</summary>
  IRawElementProviderFragment = interface(IUnknown)
  ['{F7063DA8-8359-439C-9297-BBC5299A7D87}']
    /// <summary>direction 방향의 이웃 단편을 pRetVal 로 돌려준다.</summary>
    function Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>런타임 ID 배열을 돌려준다.</summary>
    function GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>화면 좌표의 경계 사각형을 돌려준다.</summary>
    function get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
    /// <summary>이 단편에 내장된 다른 단편 트리의 뿌리 목록을 돌려준다.</summary>
    function GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>이 요소에 키보드 포커스를 준다.</summary>
    function SetFocus: HRESULT; stdcall;
    /// <summary>이 단편이 속한 트리의 뿌리를 돌려준다.</summary>
    function get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
  end;

  /// <summary>단편 트리의 뿌리(보통 창). 주의: IRawElementProviderFragment 를 상속하지 않는다 —
  ///   이름과 달리 IUnknown 직속이며 별도로 구현한다.</summary>
  IRawElementProviderFragmentRoot = interface(IUnknown)
  ['{620CE2A5-AB8F-40A9-86CB-DE3C75599B58}']
    /// <summary>화면 좌표 (x, y) 에 있는 단편을 돌려준다.</summary>
    function ElementProviderFromPoint(x: Double; y: Double; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>현재 포커스를 가진 단편을 돌려준다.</summary>
    function GetFocus(out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
  end;

  /// <summary>Invoke 패턴 — 버튼처럼 한 번 실행되는 동작.</summary>
  IInvokeProvider = interface(IUnknown)
  ['{54FCB24B-E18E-47A2-B4D3-ECCBE77599A2}']
    /// <summary>동작을 한 번 실행한다.</summary>
    function Invoke: HRESULT; stdcall;
  end;

  /// <summary>Value 패턴 — 문자열 값을 읽고 쓴다.</summary>
  IValueProvider = interface(IUnknown)
  ['{C7935180-6FB3-4201-B174-7DF73ADBF64A}']
    /// <summary>문자열 값을 설정한다.</summary>
    function SetValue(val: PChar): HRESULT; stdcall;
    /// <summary>현재 문자열 값을 돌려준다.</summary>
    function get_Value(out pRetVal: PChar): HRESULT; stdcall;
    /// <summary>읽기 전용이면 참을 돌려준다.</summary>
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
  end;

  /// <summary>Toggle 패턴 — 체크박스·스위치.</summary>
  IToggleProvider = interface(IUnknown)
  ['{56D00BD0-C4F4-433C-A836-1A52A57E0892}']
    /// <summary>토글 상태를 한 단계 바꾼다.</summary>
    function Toggle: HRESULT; stdcall;
    /// <summary>현재 토글 상태를 돌려준다.</summary>
    function get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
  end;

  /// <summary>Selection 패턴 — 선택 컨테이너(목록·탭).</summary>
  ISelectionProvider = interface(IUnknown)
  ['{FB8B03AF-3BDF-48D4-BD36-1A65793BE168}']
    /// <summary>선택된 항목들의 배열을 돌려준다.</summary>
    function GetSelection(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>여러 항목을 동시에 선택할 수 있으면 참을 돌려준다.</summary>
    function get_CanSelectMultiple(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>항상 하나 이상 선택되어야 하면 참을 돌려준다.</summary>
    function get_IsSelectionRequired(out pRetVal: BOOL): HRESULT; stdcall;
  end;

  /// <summary>SelectionItem 패턴 — 선택 컨테이너의 개별 항목.</summary>
  ISelectionItemProvider = interface(IUnknown)
  ['{2ACAD808-B2D4-452D-A407-91FF1AD167B2}']
    /// <summary>이 항목만 선택하고 나머지 선택은 푼다.</summary>
    function Select: HRESULT; stdcall;
    /// <summary>이 항목을 기존 선택에 더한다.</summary>
    function AddToSelection: HRESULT; stdcall;
    /// <summary>이 항목의 선택을 푼다.</summary>
    function RemoveFromSelection: HRESULT; stdcall;
    /// <summary>이 항목이 선택되었으면 참을 돌려준다.</summary>
    function get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>이 항목을 담은 선택 컨테이너를 돌려준다.</summary>
    function get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
  end;

  /// <summary>RangeValue 패턴 — 슬라이더·진행률처럼 범위를 갖는 값.</summary>
  IRangeValueProvider = interface(IUnknown)
  ['{36DC7AEF-33E6-4691-AFE1-2BE7274B3D33}']
    /// <summary>범위 값을 설정한다.</summary>
    function SetValue(val: Double): HRESULT; stdcall;
    /// <summary>현재 범위 값을 돌려준다.</summary>
    function get_Value(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>읽기 전용이면 참을 돌려준다.</summary>
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>최댓값을 돌려준다.</summary>
    function get_Maximum(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>최솟값을 돌려준다.</summary>
    function get_Minimum(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>큰 증감 단위(예: PageUp·PageDown)를 돌려준다.</summary>
    function get_LargeChange(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>작은 증감 단위(예: 화살표 키)를 돌려준다.</summary>
    function get_SmallChange(out pRetVal: Double): HRESULT; stdcall;
  end;

  /// <summary>ExpandCollapse 패턴 — 펼침/접힘(메뉴·트리 노드·콤보).</summary>
  IExpandCollapseProvider = interface(IUnknown)
  ['{D847D3A5-CAB0-4A98-8C32-ECB45C59AD24}']
    /// <summary>펼친다.</summary>
    function Expand: HRESULT; stdcall;
    /// <summary>접는다.</summary>
    function Collapse: HRESULT; stdcall;
    /// <summary>현재 펼침·접힘 상태를 돌려준다.</summary>
    function get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
  end;

  /// <summary>Scroll 패턴 — 스크롤 가능한 컨테이너.</summary>
  IScrollProvider = interface(IUnknown)
  ['{B38B8077-1FC3-42A5-8CAE-D40C2215055A}']
    /// <summary>수평·수직 방향으로 정해진 단위만큼 스크롤한다.</summary>
    function Scroll(horizontalAmount: ScrollAmount; verticalAmount: ScrollAmount): HRESULT; stdcall;
    /// <summary>수평·수직 스크롤 위치를 백분율로 설정한다. 스크롤하지 않을 방향은 -1 을 준다.</summary>
    function SetScrollPercent(horizontalPercent: Double; verticalPercent: Double): HRESULT; stdcall;
    /// <summary>수평 스크롤 위치를 백분율로 돌려준다.</summary>
    function get_HorizontalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>수직 스크롤 위치를 백분율로 돌려준다.</summary>
    function get_VerticalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>수평으로 보이는 영역의 크기를 백분율로 돌려준다.</summary>
    function get_HorizontalViewSize(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>수직으로 보이는 영역의 크기를 백분율로 돌려준다.</summary>
    function get_VerticalViewSize(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>수평 스크롤이 가능하면 참을 돌려준다.</summary>
    function get_HorizontallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>수직 스크롤이 가능하면 참을 돌려준다.</summary>
    function get_VerticallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
  end;

  /// <summary>ScrollItem 패턴 — 자기를 보이게 스크롤시킬 수 있는 항목.</summary>
  IScrollItemProvider = interface(IUnknown)
  ['{2360C714-4BF1-4B26-BA65-9B21316127EB}']
    /// <summary>이 항목이 보이도록 상위 스크롤 영역을 스크롤한다.</summary>
    function ScrollIntoView: HRESULT; stdcall;
  end;

  /// <summary>Grid 패턴 — 행/열 구조를 갖는 컨테이너.</summary>
  IGridProvider = interface(IUnknown)
  ['{B17D6187-0907-464B-A168-0EF17A1572B1}']
    /// <summary>row, column 위치의 셀을 돌려준다.</summary>
    function GetItem(row: Integer; column: Integer; out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    /// <summary>행 수를 돌려준다.</summary>
    function get_RowCount(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>열 수를 돌려준다.</summary>
    function get_ColumnCount(out pRetVal: Integer): HRESULT; stdcall;
  end;

  /// <summary>Table/TableItem 의 행·열 우선 순서.</summary>
  RowOrColumnMajor = (RowOrColumnMajor_RowMajor, RowOrColumnMajor_ColumnMajor, RowOrColumnMajor_Indeterminate);

  /// <summary>Table 패턴 — 머리글이 있는 격자. 화면 읽기·UI 자동화가 셀을 「열 이름」으로 찾는다.</summary>
  ITableProvider = interface(IUnknown)
  ['{9C860395-97B3-490A-B52A-858CC22AF166}']
    /// <summary>행 머리글 요소들의 배열을 돌려준다.</summary>
    function GetRowHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>열 머리글 요소들의 배열을 돌려준다.</summary>
    function GetColumnHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>행 우선인지 열 우선인지를 돌려준다.</summary>
    function get_RowOrColumnMajor(out pRetVal: RowOrColumnMajor): HRESULT; stdcall;
  end;

  /// <summary>ItemContainer 패턴 — 화면 밖(가상화된) 항목까지 속성으로 찾는다.</summary>
  IItemContainerProvider = interface(IUnknown)
  ['{E747770B-39CE-4382-AB30-D8FB3F336F24}']
    /// <summary>pStartAfter 다음부터 propertyId 속성이 value 와 같은 항목을 찾아 pFound 로 돌려준다. pStartAfter 가 nil 이면 처음부터 찾는다.</summary>
    function FindItemByProperty(pStartAfter: IRawElementProviderSimple; propertyId: UIA_PROPERTY_ID;
      value: OleVariant; out pFound: IRawElementProviderSimple): HRESULT; stdcall;
  end;

  /// <summary>VirtualizedItem 패턴 — 화면 밖 항목을 실체화(보이게 스크롤)한다.</summary>
  IVirtualizedItemProvider = interface(IUnknown)
  ['{CB98B665-2D35-4FAC-AD35-F3C60D0C0B8B}']
    /// <summary>화면 밖 항목을 실체화한다.</summary>
    function Realize: HRESULT; stdcall;
  end;

  /// <summary>TableItem 패턴 — 셀의 머리글.</summary>
  ITableItemProvider = interface(IUnknown)
  ['{B9734FA6-771F-4D78-9C90-2517999349CD}']
    /// <summary>이 셀의 행 머리글 항목 배열을 돌려준다.</summary>
    function GetRowHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>이 셀의 열 머리글 항목 배열을 돌려준다.</summary>
    function GetColumnHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
  end;

  /// <summary>GridItem 패턴 — 격자 안의 셀.</summary>
  IGridItemProvider = interface(IUnknown)
  ['{D02541F1-FB81-4D64-AE32-F520F8A6DBD1}']
    /// <summary>행 번호를 돌려준다.</summary>
    function get_Row(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>열 번호를 돌려준다.</summary>
    function get_Column(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>차지하는 행 수를 돌려준다.</summary>
    function get_RowSpan(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>차지하는 열 수를 돌려준다.</summary>
    function get_ColumnSpan(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>이 셀을 담은 격자 요소를 돌려준다.</summary>
    function get_ContainingGrid(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
  end;

const
  { ── 프로바이더 종류 플래그 (ProviderOptions) ── }
  ProviderOptions_ClientSideProvider     = $1;
  ProviderOptions_ServerSideProvider     = $2;
  ProviderOptions_NonClientAreaProvider  = $4;
  ProviderOptions_OverrideProvider       = $8;
  ProviderOptions_ProviderOwnsSetFocus   = $10;
  ProviderOptions_UseComThreading        = $20;
  ProviderOptions_RefuseNonClientSupport = $40;
  ProviderOptions_HasNativeIAccessible   = $80;
  ProviderOptions_UseClientCoordinates   = $100;

  { ── WM_GETOBJECT 식별자 ── }

  /// <summary>WM_GETOBJECT 의 lParam 이 이 값이면 UIA 가 루트 프로바이더를 요구하는 것이다.</summary>
  /// <remarks>
  ///   주의: <b>Win64 함정 — 값을 "고치지" 말 것.</b> 이 상수는 RTL 과 동일하게 <c>$FFFFFFE7</c> 로
  ///   두었고, 델파이는 이를 <b>양수 4294967271</b> 로 추론한다. Win64 의 <c>LPARAM</c> 은 Int64 라
  ///   VCL 의 <c>TWinControl.WMGetObject</c> 가 하는 <c>Message.LParam = LPARAM(UiaRootObjectId)</c>
  ///   비교는 좌변 −25 대 우변 4294967271 이 되어 <b>절대 일치하지 않는다</b>(Win32 에서는 LPARAM 이
  ///   32비트라 캐스트가 −25 로 wrap 되어 우연히 동작한다).
  ///
  ///   이 유닛은 RTL 과의 <b>동작 동일성</b>이 계약이므로 값을 −25 로 바꾸지 않는다. 바꾸면 RTL 을
  ///   쓰던 코드와 이 유닛을 쓰는 코드가 갈려, 이 유닛의 존재 이유(버전 간 동일 경로)가 무너진다.
  ///   비교하는 쪽에서 <c>DWORD</c> 로 좁혀 맞추는 것이 옳다 —
  ///   <c>automation/demos/LoginDemo/UIAInterposer.pas</c> 가 그렇게 한다.
  /// </remarks>
  UiaRootObjectId    = $FFFFFFE7;   { 양수 4294967271 — 위 remarks 참조 }
  UiaAppendRuntimeId = $3;

  { ── 오류 코드 ── }
  UIA_E_ELEMENTNOTAVAILABLE = HRESULT($80040201);
  UIA_E_INVALIDOPERATION    = HRESULT($80131509);
  UIA_E_NOTSUPPORTED        = HRESULT($80040204);

  { ── 패턴 ID ── }
  UIA_InvokePatternId         = $2710;   { 10000 }
  UIA_SelectionPatternId      = $2711;   { 10001 }
  UIA_ValuePatternId          = $2712;   { 10002 }
  UIA_RangeValuePatternId     = $2713;   { 10003 }
  UIA_ScrollPatternId         = $2714;   { 10004 }
  UIA_ExpandCollapsePatternId = $2715;   { 10005 }
  UIA_GridPatternId           = $2716;   { 10006 }
  UIA_GridItemPatternId       = $2717;   { 10007 }
  UIA_SelectionItemPatternId  = $271A;   { 10010 }
  UIA_TablePatternId          = $271C;   { 10012 }
  UIA_TableItemPatternId      = $271D;   { 10013 }
  UIA_ItemContainerPatternId  = $2723;   { 10019 }
  UIA_VirtualizedItemPatternId = $2724;  { 10020 }
  UIA_TogglePatternId         = $271F;   { 10015 }
  UIA_ScrollItemPatternId     = $2721;   { 10017 }

  /// <summary>스크롤 불가를 뜻하는 퍼센트 값.</summary>
  UIA_ScrollPatternNoScroll = -1;

  { ── 프로퍼티 ID ── }
  UIA_ControlTypePropertyId         = $7533;   { 30003 }
  UIA_NamePropertyId                = $7535;   { 30005 }
  UIA_AccessKeyPropertyId           = $7537;   { 30007 }
  UIA_HasKeyboardFocusPropertyId    = $7538;   { 30008 }
  UIA_IsKeyboardFocusablePropertyId = $7539;   { 30009 }
  UIA_IsRequiredForFormPropertyId   = $7549;   { 30025 }
  UIA_IsEnabledPropertyId           = $753A;   { 30010 }
  UIA_AutomationIdPropertyId        = $753B;   { 30011 }
  UIA_HelpTextPropertyId            = $753D;   { 30013 }
  UIA_IsControlElementPropertyId    = $7540;   { 30016 }
  UIA_IsContentElementPropertyId    = $7541;   { 30017 }
  UIA_ValueValuePropertyId          = $755D;   { 30045 }
  UIA_LevelPropertyId               = $75CA;   { 30154 }

  { ── 컨트롤 타입 ID ── }
  UIA_ButtonControlTypeId      = $C350;   { 50000 }
  UIA_CalendarControlTypeId    = $C351;   { 50001 }
  UIA_CheckBoxControlTypeId    = $C352;   { 50002 }
  UIA_ComboBoxControlTypeId    = $C353;   { 50003 }
  UIA_EditControlTypeId        = $C354;   { 50004 }
  UIA_ImageControlTypeId       = $C356;   { 50006 }
  UIA_ListItemControlTypeId    = $C357;   { 50007 }
  UIA_ListControlTypeId        = $C358;   { 50008 }
  UIA_MenuControlTypeId        = $C359;   { 50009 }
  UIA_MenuBarControlTypeId     = $C35A;   { 50010 }
  UIA_MenuItemControlTypeId    = $C35B;   { 50011 }
  UIA_ProgressBarControlTypeId = $C35C;   { 50012 }
  UIA_RadioButtonControlTypeId = $C35D;   { 50013 }
  UIA_ScrollBarControlTypeId   = $C35E;   { 50014 }
  UIA_SliderControlTypeId      = $C35F;   { 50015 }
  UIA_StatusBarControlTypeId   = $C361;   { 50017 }
  UIA_TabControlTypeId         = $C362;   { 50018 }
  UIA_TabItemControlTypeId     = $C363;   { 50019 }
  UIA_TextControlTypeId        = $C364;   { 50020 }
  UIA_ToolBarControlTypeId     = $C365;   { 50021 }
  UIA_TreeControlTypeId        = $C367;   { 50023 }
  UIA_TreeItemControlTypeId    = $C368;   { 50024 }
  UIA_CustomControlTypeId      = $C369;   { 50025 }
  UIA_GroupControlTypeId       = $C36A;   { 50026 }
  UIA_DataGridControlTypeId    = $C36C;   { 50028 }
  UIA_DataItemControlTypeId    = $C36D;   { 50029 }
  UIA_DocumentControlTypeId    = $C36E;   { 50030 }
  UIA_PaneControlTypeId        = $C371;   { 50033 }
  UIA_HeaderControlTypeId      = $C372;   { 50034 }
  UIA_HeaderItemControlTypeId  = $C373;   { 50035 }
  UIA_TableControlTypeId       = $C374;   { 50036 }
  UIA_TitleBarControlTypeId    = $C375;   { 50037 }
  /// <summary>구분선·장식. 주의: 보조기술은 이 종류를 <b>읽을 것 목록에서 뺀다</b>.</summary>
  UIA_SeparatorControlTypeId   = $C376;   { 50038 }

{ ── 이벤트 ID ──
  주의: 값은 Microsoft 가 공표한 것이고 RTL(Winapi.UIAutomation)과 <b>같아야 한다</b> —
  verify_uia_subset.py 가 대조한다. }

  /// <summary>포커스가 옮겨갔다. 스크린리더가 가장 먼저 기다리는 것이다.</summary>
  UIA_AutomationFocusChangedEventId        = $4E25;   { 20005 }
  /// <summary>선택 항목 하나가 선택됐다(목록·트리·라디오).</summary>
  UIA_SelectionItem_ElementSelectedEventId = $4E2C;   { 20012 }

{ ── 속성 ID(변경 발신용) ──
  주의: <c>UIA_ValueValuePropertyId</c>·<c>UIA_NamePropertyId</c> 는 <b>위에 이미 있다</b> —
  여기 다시 적으면 E2004 다. 발신에 필요한데 없던 것만 더한다. }

  /// <summary>RangeValue 패턴의 값(슬라이더·진행률).</summary>
  UIA_RangeValueValuePropertyId            = $755F;   { 30047 }
  /// <summary>Toggle 패턴의 상태(체크박스).</summary>
  UIA_ToggleToggleStatePropertyId          = $7586;   { 30086 }
  /// <summary>ExpandCollapse 패턴의 상태(콤보·트리 노드).</summary>
  UIA_ExpandCollapseExpandCollapseStatePropertyId = $7576;   { 30070 }
  /// <summary>SelectionItem 패턴의 선택 여부(라디오 버튼·목록 항목).</summary>
  UIA_SelectionItemIsSelectedPropertyId    = $757F;   { 30079 }

{ ── UIAutomationCore.dll 진입점 ── }

/// <summary>WM_GETOBJECT 응답으로 프로바이더를 반환한다. 반환값을 그대로 메시지 결과로 쓴다.</summary>
function UiaReturnRawElementProvider(hwnd: HWND; wParam: WPARAM; lParam: LPARAM;
  el: IRawElementProviderSimple): LRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaReturnRawElementProvider';

/// <summary>창의 기본(호스트) 프로바이더를 얻는다. get_HostRawElementProvider 구현에 쓴다.</summary>
function UiaHostProviderFromHwnd(hwnd: HWND; out ppProvider: IRawElementProviderSimple): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaHostProviderFromHwnd';

/// <summary>프로바이더를 UIA 에서 분리한다. 요소가 사라질 때 호출해 dangling 참조를 끊는다.</summary>
function UiaDisconnectProvider(pProvider: IRawElementProviderSimple): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaDisconnectProvider';

{ ── 이벤트 발신 ──

  주의: <b>여기까지가 없으면 스크린리더는 아무것도 못 읽는다.</b> 위의 것들은 UIA 가 <b>물었을 때</b>
  답하는 길이고, 자동화·시험에는 그것으로 충분하다. 그러나 NVDA·내레이터·센스리더는
  <b>먼저 알려 주기를</b> 기다린다 — 포커스가 옮겨간 사실을 앱이 쏘지 않으면 그들은
  <b>화면이 그대로인 줄 안다</b>.

  주의: <c>UiaClientsAreListening</c> 을 먼저 묻는다. 듣는 쪽이 없으면 발신은 순수한 낭비이고,
  값 변경처럼 <b>자주</b> 일어나는 자리에서는 그 낭비가 눈에 띈다. }

/// <summary>
///   보조기술이 UIA 를 듣고 있는지. 발신 전에 물어 헛일을 줄인다.
/// </summary>
/// <returns>듣는 클라이언트가 있으면 True.</returns>
function UiaClientsAreListening: BOOL; stdcall;
  external 'UIAutomationCore.dll' name 'UiaClientsAreListening';

/// <summary>이벤트를 발신한다(포커스 변경·선택 등).</summary>
/// <param name="pProvider">이벤트를 낸 요소의 프로바이더.</param>
/// <param name="id">UIA_*EventId.</param>
function UiaRaiseAutomationEvent(pProvider: IRawElementProviderSimple;
  id: UIA_EVENT_ID): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaRaiseAutomationEvent';

/// <summary>속성이 바뀌었음을 발신한다(값·토글 상태 등).</summary>
/// <param name="pProvider">바뀐 요소의 프로바이더.</param>
/// <param name="id">UIA_*PropertyId.</param>
/// <param name="oldValue">이전 값.</param>
/// <param name="newValue">새 값.</param>
/// <remarks>
///   주의: <b>이전 값과 새 값이 같으면 보내지 않는다</b> — 스크린리더가 같은 말을 되풀이한다.
///   부르는 쪽에서 걸러야 한다(이 함수는 그냥 넘긴다).
/// </remarks>
function UiaRaiseAutomationPropertyChangedEvent(pProvider: IRawElementProviderSimple;
  id: UIA_PROPERTY_ID; oldValue: OleVariant; newValue: OleVariant): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaRaiseAutomationPropertyChangedEvent';

/// <summary>자식 구조가 바뀌었음을 발신한다(항목 추가·삭제·재정렬).</summary>
/// <param name="pProvider">구조가 바뀐 <b>부모</b>의 프로바이더.</param>
/// <param name="structureChangeType">무엇이 일어났는지.</param>
/// <param name="pRuntimeId">바뀐 자식의 RuntimeId. <c>ChildrenInvalidated</c> 는 필요 없다.</param>
/// <param name="cRuntimeIdLen">위 배열 길이. RuntimeId 를 주지 않으면 0.</param>
/// <remarks>
///   주의: UIA 클라이언트는 자식 목록을 <b>캐시</b>한다. 구조가 바뀌었는데 알리지 않으면
///   낡은 목록을 계속 들고 있어, 스크린리더가 <b>없는 항목을 읽고</b> 에이전트가
///   사라진 요소를 조작하려 한다.
/// </remarks>
function UiaRaiseStructureChangedEvent(pProvider: IRawElementProviderSimple;
  structureChangeType: StructureChangeType; var pRuntimeId: Integer;
  cRuntimeIdLen: Integer): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaRaiseStructureChangedEvent';

implementation

end.
