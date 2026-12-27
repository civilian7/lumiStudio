// Vcl.UIAProvider.pas
//
// SC 컨트롤용 UI Automation(UIA) 프로바이더 기반 유닛.
// COM 브리지(IRawElementProviderSimple/Fragment/FragmentRoot)를 통해 SC 커스텀
// 컨트롤을 Windows UI Automation 트리에 노출한다.
//
// - IAccessibleControl: 컨트롤이 자신의 UIA 시맨틱(역할·이름·값·패턴 등)을 제공하기 위해
//   구현하는 opt-in 인터페이스.
// - TUIAProvider: WM_GETOBJECT 응답용 루트 프로바이더(단일 요소 = 자식 없음).
//   WM_GETOBJECT 처리는 소비자(Vcl.Controls.TCustomControl.WMGetObject)가 인라인으로 수행한다.

unit Vcl.UIAProvider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,   { TMessage — TUIAHost.HandleGetObject }
  Winapi.ActiveX,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.UIAutomation;
{$ENDREGION}

type
  /// <summary>UIA 컨트롤 역할. SC 컨트롤이 자신을 어떤 UIA ControlType 으로 노출할지 지정한다.</summary>
  TUIARole = (
    urPane,
    urGroup,
    urButton,
    urEdit,
    urText,
    urCheckBox,
    urRadioButton,
    urComboBox,
    urList,
    urListItem,
    urDataGrid,
    urDataItem,
    urCell,
    urTree,
    urTreeItem,
    urTab,
    urTabItem,
    urSlider,
    urProgressBar,
    urScrollBar,
    urCustom,
    urDocument,
    urImage,
    urTable,
    urCalendar,
    urToolBar,
    urMenuBar,
    urMenu,
    urStatusBar,
    urMenuItem,
    urTitleBar,
    // 그리드/리스트의 헤더 영역(컨테이너)과 개별 컬럼 헤더. 기존 역할 뒤에 추가해 서수 변경을 피한다.
    urHeader,
    urHeaderItem,
    /// <summary>구분선·테두리 같은 <b>순수 장식</b>. 조작 대상도 읽을 대상도 아니다.</summary>
    /// <remarks>
    ///   주의: 이 역할을 주면 프로바이더가 <c>IsControlElement</c>·<c>IsContentElement</c> 를
    ///   <b>False</b> 로 답해 보조기술의 훑기에서 빠진다. <b>숨기는 것도 접근성 작업이다</b> —
    ///   의미 없는 것을 읽어 주면 정작 중요한 것이 묻히고, 에이전트는 후보가 늘어 잘못 고른다.
    /// </remarks>
    urSeparator
  );

  /// <summary>SC 컨트롤이 지원하는 UIA 패턴 종류.</summary>
  TUIAPattern = (
    upInvoke,
    upValue,
    upToggle,
    upSelection,
    upSelectionItem,
    upGrid,
    { 주의: upText 와 같다 — GetPatternProvider 가 다루지 않는다. 광고하기 전에 구현할 것.
      (지금 광고하는 컨트롤은 없다. tools/check-uia-patterns.py 가 대조한다.) }
    upGridItem,
    upExpandCollapse,
    upRangeValue,
    upScroll,
    { 주의: <b>아직 구현이 없다 — 광고하지 말 것.</b> GetPatternProvider 가 이 값을 다루지
      않으므로, 광고하면 클라이언트가 TextPattern 을 <b>있다고 믿고 요청했다가 실패</b>한다.
      컴파일러도 게이트도 잡지 못하는 조용한 결함이다. ITextProvider 를 구현한 뒤에 쓴다. }
    upText
  );
  /// <summary>광고할 UIA 패턴 종류들의 집합. 광고하지 않은 패턴은 GetPatternProvider 가 nil 을 돌려준다.</summary>
  TUIAPatterns = set of TUIAPattern;

  /// <summary>토글(체크박스 등) 상태.</summary>
  TUIAToggle = (
    utOff,
    utOn,
    utIndeterminate
  );

  /// <summary>Scroll 패턴의 스크롤 증분(UIA ScrollAmount 의 SC 대응 열거형).</summary>
  TUIAScrollAmount = (
    saNoAmount,
    saSmallDecrement,
    saLargeDecrement,
    saSmallIncrement,
    saLargeIncrement
  );

  /// <summary>
  /// Scroll 패턴(IScrollProvider)에 필요한 스크롤 상태 묶음.
  /// 퍼센트·뷰 크기는 UIA 규약대로 0~100 범위이며, 해당 축이 스크롤 불가면
  /// 퍼센트는 <c>UIA_ScrollPatternNoScroll</c>(-1), 뷰 크기는 100 으로 보고한다.
  /// </summary>
  TUIAScrollInfo = record
    HorizontallyScrollable: Boolean;
    VerticallyScrollable: Boolean;
    HorizontalScrollPercent: Double;
    VerticalScrollPercent: Double;
    HorizontalViewSize: Double;
    VerticalViewSize: Double;
  end;

  /// <summary>컨트롤 내부 논리 요소(셀·항목 등) 1개의 UIA 메타데이터.</summary>
  TUIAElement = record
    Id: Integer;
    Role: TUIARole;
    Name: string;
    Value: string;
    AutomationId: string; // UIA AutomationId. 빈 문자열이면 미보고(VT_EMPTY) — 제로필 안전 설계라
                          // 이 필드를 채우지 않는 기존 producer(그리드 셀 등)는 종전과 동일하다.
    Bounds: TRect;
    Patterns: TUIAPatterns;
    Row: Integer;
    Col: Integer;
    Selected: Boolean;
    Checked: Boolean;     // 체크박스형 항목의 체크 상태(기본 False, 기존 소비자 무영향)
    Editable: Boolean;    // 항목 값 쓰기(ValuePattern.SetValue) 허용 여부.
                          // 주의: 제로필 안전 설계: Default(TUIAElement) 는 False = 읽기전용 이므로
                          // 이 필드를 채우지 않는 기존 producer 는 종전대로 읽기전용으로 보고된다
                          // (ParentId 처럼 "기본값이 위험한 쪽"이 되지 않도록 의도적으로 반전 명명).
    Enabled: Boolean;     // 항목 활성화 상태. 주의: Default(TUIAElement) 제로필은 False 이므로
                          // 요소를 생성하는 모든 producer 가 반드시 명시 설정해야 한다(True 또는 실제값).
                          // 미설정 시 프래그먼트가 비활성으로 오보고된다.
    Focused: Boolean;     // 이 항목이 현재 키보드 포커스를 가졌는지(UIA HasKeyboardFocus).
                          // 주의: 제로필 안전 설계: Default 는 False = "포커스 없음" 이므로 이 필드를
                          // 채우지 않는 기존 producer 는 종전과 동일하게 보고된다(무회귀).

    // 트리 계층/확장 상태(리스트·플랫 요소는 기본값으로 미해당). 기존 그리드 소비자는 채우지 않아도 무방하다.
    Level: Integer;       // 트리 깊이(-1=미해당)
    Expandable: Boolean;  // 확장 가능 노드 여부
    Expanded: Boolean;    // 현재 펼쳐진 상태 여부
    ParentId: Integer;    // 트리 부모 요소 Id(-1=루트/미해당)
    HelpText: string;     // UIA HelpText(툴팁). 주의: 제로필 안전 — 빈 문자열이면 미보고라
                          // 이 필드를 채우지 않는 기존 producer 는 종전과 동일하다.
                          // 태그는 프래그먼트가 UIA 로 넘길 때 걷으므로 원본 힌트를 그대로 넣으면 된다.
  end;
  TUIAElements = TArray<TUIAElement>;

  /// <summary>
  /// RangeValue 패턴(IRangeValueProvider)에 필요한 값 묶음. 인터페이스 비대화를 막기 위해
  /// 값·최소·최대·증분을 레코드 하나로 묶어 <see cref="IAccessibleControl.UIARange"/> 로 반환한다.
  /// RangeValue 패턴을 지원하지 않는 컨트롤은 기본값(Default(TUIARange), 전부 0/True)을
  /// 반환하면 되고, 실제로는 <see cref="TUIAPatterns"/> 에 upRangeValue 가 없으면
  /// GetPatternProvider 가 조회 자체를 생략한다.
  /// </summary>
  TUIARange = record
    Value: Double;
    Min: Double;
    Max: Double;
    SmallChange: Double;
    LargeChange: Double;
    ReadOnly: Boolean;
  end;

  /// <summary>
  /// 컨트롤이 UIA AutomationId 를 직접 제공할 때 구현하는 경량 opt-in 인터페이스.
  /// <see cref="IAccessibleControl"/> 를 넓히지 않고 따로 둔 이유: 그 인터페이스는 구현 컨트롤이
  /// 70종을 넘어 계약을 확장하면 전부 수정해야 한다. 프로바이더는 <c>Supports</c> 로 선택적으로
  /// 조회하며, 미구현(또는 빈 값)이면 컴포넌트 <c>Name</c> 으로 폴백한다.
  /// </summary>
  IUIAAutomationId = interface
    ['{3F2A1C64-9E5B-4D77-8A31-6C0E2B4F91D5}']
    /// <summary>UIA AutomationId 속성 값(빈 문자열이면 프로바이더가 컴포넌트 Name 으로 폴백).</summary>
    function UIAAutomationId: string;
  end;

  /// <summary>
  ///   이 컨트롤이 <b>다른 컨트롤의 이름</b>이 되어 준다고 알린다(라벨).
  /// </summary>
  /// <remarks>
  ///   주의: <b>캡션이 없는 칸에 이름을 주는 제자리다.</b> 콤보·글상자·슬라이더는 스스로
  ///   말할 이름이 없어, 이것이 없으면 <c>Hint</c> 로, 그것도 없으면 <b>컴포넌트 이름</b>으로
  ///   떨어진다 — 스크린리더가 「에프 씨엠비 디바이스」라고 읽는다.
  ///
  ///   주의: <c>Hint</c> 를 이름으로 쓰는 것은 <b>두 가지로 충돌한다</b>: ①<c>ShowHint</c> 가
  ///   기본 켜짐이라 마우스만 올려도 <b>툴팁이 뜬다</b> ②같은 글이 <c>Name</c> 과
  ///   <c>HelpText</c> 에 <b>둘 다</b> 실려 스크린리더가 두 번 읽는다.
  ///
  ///   주의: <b>디자이너에서 새로 넣을 것이 없다</b> — 라벨의 <c>FocusControl</c> 은 Alt
  ///   액셀러레이터 때문에 <b>이미 연결해 두는</b> 값이다. 그 연결을 이름으로도 쓴다.
  /// </remarks>
  /// <seealso cref="IUIALabelHost"/>
  IUIALabelFor = interface
    ['{7A5C1E42-9D31-4B6A-8C0F-2E4B7D915AC3}']
    /// <summary>이름을 대신 줄 대상. 없으면 <c>nil</c>.</summary>
    function UIALabelTarget: TWinControl;
    /// <summary>대상에게 줄 이름(액셀러레이터 <c>&amp;</c> 는 뺀 캡션).</summary>
    function UIALabelText: string;
  end;

  /// <summary>안의 컨트롤들에게 이름을 지어 주는 컨테이너(입력 폼의 칸 <c>TFieldBox</c>).</summary>
  /// <remarks>
  ///   주의: 라벨 하나에 입력이 둘 이상일 때를 위한 것이다 — <see cref="IUIALabelFor"/> 는 첫 입력만 이름을 얻어,
  ///   뒤의 것은 이름 없는 칸이 된다. 컨트롤 자신의 이름(대개 <c>Hint</c>)보다 먼저 묻는다.
  /// </remarks>
  IUIALabelHost = interface
    ['{52D8E3B7-6C0A-4B19-9F4E-A1C7D03E8B66}']
    /// <summary>안의 컨트롤의 이름. 스스로 캡션을 가진 것(단추·체크박스)이면 빈 문자열.</summary>
    function UIALabelOf(AControl: TControl): string;
  end;

  /// <summary>
  ///   컨트롤이 UIA <c>AccessKey</c>(예: <c>Alt+C</c>)를 알릴 때 구현하는 opt-in 인터페이스.
  /// </summary>
  /// <remarks>
  ///   <see cref="IAccessibleControl"/> 를 넓히지 않고 따로 둔 이유는 <see cref="IUIAAutomationId"/> 와 같다.
  ///   값은 대개 <see cref="UIACaptionAccessKey"/> 로 만든다.
  /// </remarks>
  IUIAAccessKey = interface
    ['{C4E1B7A2-5D93-4F0E-9B6A-1F2D8C3E7A40}']
    /// <summary>UIA AccessKey 속성 값. 없으면 빈 문자열.</summary>
    function UIAAccessKey: string;
  end;

  /// <summary>
  /// SC 컨트롤이 UIA 시맨틱을 제공하기 위해 구현하는 opt-in 인터페이스.
  /// 컨트롤이 이 인터페이스를 구현하면 TUIAProvider 가 이를 통해 역할·이름·값·패턴을
  /// 조회하고, 미구현 시에는 기본 폴백(Hint/Name, urPane)을 사용한다.
  /// </summary>
  IAccessibleControl = interface
    ['{66B79D45-0720-40F4-912D-13C43E0EA52B}']
    /// <summary>컨트롤의 UIA 역할(ControlType 매핑 소스).</summary>
    function  UIARole: TUIARole;
    /// <summary>UIA Name 속성 값.</summary>
    function  UIAName: string;
    /// <summary>UIA Value 패턴의 현재 값.</summary>
    function  UIAValue: string;
    /// <summary>컨트롤이 지원하는 UIA 패턴 집합.</summary>
    function  UIAPatterns: TUIAPatterns;
    /// <summary>컨트롤 활성화 여부(IsEnabled).</summary>
    function  UIAEnabled: Boolean;
    /// <summary>Invoke 패턴 실행(버튼 클릭 등).</summary>
    procedure UIAInvoke;
    /// <summary>Toggle 패턴 현재 상태.</summary>
    function  UIAToggleState: TUIAToggle;
    /// <summary>Toggle 패턴 상태 전환.</summary>
    procedure UIAToggle;
    /// <summary>Value 패턴 읽기 전용 여부.</summary>
    function  UIAReadOnly: Boolean;
    /// <summary>Value 패턴 값 설정.</summary>
    /// <param name="AValue">설정할 새 값.</param>
    procedure UIASetValue(const AValue: string);
    /// <summary>컨트롤 내부 논리 요소(셀·항목 등) 목록.</summary>
    function  UIAElements: TUIAElements;
    /// <summary>지정 내부 요소를 Invoke.</summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure UIAElementInvoke(const AId: Integer);
    /// <summary>지정 내부 요소를 선택.</summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure UIAElementSelect(const AId: Integer);
    /// <summary>지정 내부 요소를 확장/축소한다(트리 노드 등). 미지원 컨트롤은 no-op.</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <param name="AExpand">True=확장, False=축소.</param>
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    /// <summary>이 컨트롤 자체가 선택 항목(라디오 등)일 때의 선택 상태. 미해당 컨트롤은 False.</summary>
    function  UIASelected: Boolean;
    /// <summary>이 컨트롤 자체를 선택 항목으로 선택한다(라디오 체크 등). 미해당 컨트롤은 no-op.</summary>
    procedure UIASelectSelf;
    /// <summary>지정 내부 요소의 토글(체크) 상태를 전환한다. 미지원 컨트롤은 no-op.</summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure UIAElementToggle(const AId: Integer);
    /// <summary>RangeValue 패턴(IRangeValueProvider)의 현재 값 묶음. 미지원 컨트롤은
    /// 기본값(Default(TUIARange))을 반환한다(무해 — upRangeValue 미광고 시 조회되지 않음).</summary>
    function  UIARange: TUIARange;
    /// <summary>RangeValue 패턴의 SetValue 요청을 처리한다(범위로 클램프 후 반영). 미지원/읽기전용
    /// 컨트롤은 no-op.</summary>
    /// <param name="AValue">설정할 새 값.</param>
    procedure UIARangeSetValue(const AValue: Double);
    /// <summary>이 컨트롤(루트) 자체의 ExpandCollapse 패턴(IExpandCollapseProvider) 확장 상태.
    /// 콤보박스의 드롭다운 여부 등. 미지원 컨트롤은 False 고정(무해 — upExpandCollapse 미광고 시
    /// 조회되지 않음).</summary>
    function  UIAExpanded: Boolean;
    /// <summary>이 컨트롤(루트) 자체를 확장/축소한다(콤보박스 드롭다운 열기/닫기 등). 미지원
    /// 컨트롤은 no-op.</summary>
    /// <param name="AExpand">True=확장(Expand), False=축소(Collapse).</param>
    procedure UIAExpandSelf(const AExpand: Boolean);
  end;

  /// <summary>
  /// 다중 선택을 지원하는 리스트형 컨트롤이 <see cref="IAccessibleControl"/> 과 함께 선택적으로
  /// 구현하는 확장 인터페이스. SelectionPattern 의 CanSelectMultiple 이 이 인터페이스
  /// 구현 여부(Supports)로 실제 값을 반영한다. 미구현 컨트롤은 기존처럼 False 로 보고된다.
  /// </summary>
  IAccessibleMultiSelect = interface
    ['{B0C75D8B-25D4-4253-85F5-694DDE2B9897}']
    /// <summary>이 컨트롤이 현재 다중 선택을 허용하는지 여부(예: FMultiSelect).</summary>
    function UIACanSelectMultiple: Boolean;
  end;

  /// <summary>
  ///   선택 상태를 <b>뷰포트와 무관하게</b> 보고하는 컨트롤이 <see cref="IAccessibleControl"/> 와
  ///   함께 선택적으로 구현하는 확장 인터페이스.
  /// </summary>
  /// <remarks>
  ///   <c>UIAElements</c> 는 성능 때문에 화면에 걸친 요소만 담는 것이 이 라이브러리의 관례다.
  ///   그런데 <c>ISelectionProvider.GetSelection</c> 이 그 스냅샷을 훑으면
  ///   <b>스크롤 밖의 선택이 통째로 빠진다</b> — 자동화가 "선택 없음"으로 읽는다.
  ///   <para>이 인터페이스를 구현하면 프로바이더가 스냅샷 대신 여기서 받은 요소로 응답한다.
  ///   선택은 보통 몇 개라 전량 스냅샷보다 훨씬 싸다.</para>
  ///   <para>미구현 컨트롤은 종전대로 스냅샷을 훑는다(무회귀).</para>
  /// </remarks>
  IAccessibleSelectionState = interface
    ['{5D3E9A47-1C86-4B02-9F5D-7A24E8B0C316}']
    /// <summary>현재 선택된 요소 전부. 화면 밖 요소도 포함한다.</summary>
    /// <returns>선택된 요소 배열. 선택이 없으면 빈 배열.</returns>
    function UIASelectedElements: TUIAElements;
  end;

  /// <summary>내부 요소 값을 쓰는 선택적 인터페이스. 구현하지 않은 컨트롤은 값 쓰기를 지원하지 않는다.</summary>
  IAccessibleEditable = interface
    ['{9C1D4E3A-5B77-42F0-9E58-1D6B0C7A4F82}']
    /// <summary>지정 내부 요소에 새 값을 설정한다(정식 커밋 경로 사용). 읽기전용·비활성 요소는 무시(no-op).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <param name="AValue">설정할 새 값.</param>
    procedure UIAElementSetValue(const AId: Integer; const AValue: string);
  end;

  /// <summary>
  /// 그리드형 컨트롤이 <see cref="IAccessibleControl"/> 과 함께 선택적으로 구현하는 확장 인터페이스.
  /// IGridProvider 의 행/열 개수를 <b>컨트롤의 실제 총 개수</b>로 보고하고, 화면 밖 셀을
  /// 실체화(스크롤)하는 경로를 제공한다.
  /// </summary>
  /// <remarks>
  /// 미구현 컨트롤은 종전처럼 요소 스냅샷의 max(Row/Col)+1 로 폴백한다(무회귀). 스냅샷은 가시
  /// 요소만 담으므로 그 값은 스크롤 위치에 따라 변한다 — 그리드는 반드시 이 인터페이스를 구현해야 한다.
  /// </remarks>
  IAccessibleGrid = interface
    ['{2E7B8A15-6F04-4C9B-B3D1-0A5E9C2F7B64}']
    /// <summary>그리드의 총 행 수(스크롤 위치와 무관).</summary>
    function  UIAGridRowCount: Integer;
    /// <summary>그리드의 총 컬럼 수(숨겨진 컬럼 포함 — 요소 Row/Col 인덱스 공간과 동일).</summary>
    function  UIAGridColumnCount: Integer;
    /// <summary>지정 (행,열) 셀이 화면에 보이도록 스크롤한다(선택 상태는 바꾸지 않는다).</summary>
    /// <param name="ARow">대상 행(요소 스냅샷의 Row 와 동일한 좌표계).</param>
    /// <param name="ACol">대상 컬럼.</param>
    procedure UIAGridScrollCellIntoView(const ARow, ACol: Integer);
  end;

  /// <summary>
  /// 스크롤 가능한 컨트롤이 <see cref="IAccessibleControl"/> 과 함께 선택적으로 구현하는 확장 인터페이스
  /// (Scroll 패턴 = IScrollProvider, ScrollItem 패턴 = IScrollItemProvider 의 소스).
  /// </summary>
  /// <remarks>
  /// 프로바이더는 <c>UIAPatterns</c> 에 <c>upScroll</c> 이 있고 이 인터페이스를 구현한 컨트롤에만
  /// Scroll 패턴을 부착한다(둘 중 하나라도 없으면 패턴 미광고 — 죽은 패턴 방지).
  /// </remarks>
  IAccessibleScroll = interface
    ['{7A4F0C36-9B21-4D58-8E0A-3C6D1B7E52F9}']
    /// <summary>현재 스크롤 상태(가능 여부·퍼센트·뷰 크기).</summary>
    function  UIAScrollInfo: TUIAScrollInfo;
    /// <summary>지정 증분만큼 스크롤한다.</summary>
    /// <param name="AHorz">수평 증분(saNoAmount=변경 없음).</param>
    /// <param name="AVert">수직 증분(saNoAmount=변경 없음).</param>
    procedure UIAScroll(const AHorz, AVert: TUIAScrollAmount);
    /// <summary>스크롤 위치를 퍼센트(0~100)로 설정한다. 음수(UIA_ScrollPatternNoScroll)는 해당 축 변경 없음.</summary>
    /// <param name="AHorzPercent">수평 위치(0~100), 음수면 유지.</param>
    /// <param name="AVertPercent">수직 위치(0~100), 음수면 유지.</param>
    procedure UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
    /// <summary>지정 내부 요소가 화면에 보이도록 스크롤한다(선택 상태는 바꾸지 않는다).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure UIAElementScrollIntoView(const AId: Integer);
  end;

  /// <summary>
  /// 내부 논리 요소(셀·항목)에 <b>키보드 포커스</b>를 옮길 수 있는 컨트롤이 <see cref="IAccessibleControl"/> 과
  /// 함께 선택적으로 구현하는 확장 인터페이스(IRawElementProviderFragment.SetFocus 의 요소 버전).
  /// </summary>
  /// <remarks>
  /// 미구현 컨트롤의 프래그먼트 SetFocus 는 종전대로 no-op(S_OK)이다(무회귀). 구현 컨트롤은 자기 자신에게
  /// 윈도우 포커스를 준 뒤 해당 요소를 현재 항목(그리드의 현재 셀 등)으로 만들어야 하며, 요소 스냅샷의
  /// <c>Focused</c> 필드로 그 상태를 보고해야 한다(HasKeyboardFocus).
  /// </remarks>
  IAccessibleFocus = interface
    ['{5D3E6B21-08AF-4C1E-9B72-4E1F8A0D63C7}']
    /// <summary>지정 내부 요소에 키보드 포커스를 준다(컨트롤 포커스 + 현재 항목 이동). 미해당 요소는 no-op.</summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure UIAElementSetFocus(const AId: Integer);
  end;

  /// <summary>
  /// 내부 논리 요소(셀·행·항목)의 <b>선택 집합을 실제로 가감</b>할 수 있는 컨트롤이
  /// <see cref="IAccessibleControl"/> 과 함께 선택적으로 구현하는 확장 인터페이스
  /// (SelectionItemPattern 의 AddToSelection / RemoveFromSelection).
  /// </summary>
  /// <remarks>
  /// 미구현 컨트롤은 AddToSelection 이 종전대로 단일 Select 로 격하되고, RemoveFromSelection 은
  /// <b>거짓 성공 대신</b> <c>UIA_E_INVALIDOPERATION</c> 를 반환한다(실제로 아무 일도 하지 않았음을 정직하게 보고).
  /// </remarks>
  IAccessibleSelectionEdit = interface
    ['{4A9F2D70-3C18-4E6B-9F45-8B27C1E0D5A3}']
    /// <summary>지정 요소를 현재 선택 집합에 추가한다.</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <returns>실제로 선택에 추가됐으면 True. 다중 선택 미허용·잘못된 Id 등은 False(호출측이 실패로 보고).</returns>
    function UIAElementAddToSelection(const AId: Integer): Boolean;
    /// <summary>지정 요소를 현재 선택 집합에서 제거한다.</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <returns>실제로 선택에서 제외됐으면 True. 해제 불가(현재 항목 등)·잘못된 Id 는 False.</returns>
    function UIAElementRemoveFromSelection(const AId: Integer): Boolean;
  end;

  /// <summary>요소 선택 가감 요청의 처리 결과.</summary>
  TUIASelectResult = (
    usrNotSupported,  // 컨트롤이 IAccessibleSelectionEdit 미구현
    usrFailed,        // 구현했으나 처리 거부(다중 선택 미허용 등)
    usrOk             // 처리됨
  );

  /// <summary>셀 프래그먼트(복합 컨트롤의 내부 요소) — 전방 선언.</summary>
  TUIAFragment = class;

  /// <summary>
  ///   <c>WM_GETOBJECT</c> 응답으로 돌려주는 <b>루트</b> 프로바이더의 공통 조상.
  /// </summary>
  /// <remarks>
  ///   루트는 종류가 둘이다 — 컨트롤용 <see cref="TUIAProvider"/> 와 폼용
  ///   <see cref="TUIAFormProvider"/>. 둘은 구현이 전혀 다르지만 <b>호스팅 쪽에서 보면</b>
  ///   생성 방식(대상 컨트롤 하나)과 해제 방식(<c>Invalidate</c>)이 같다.
  ///   그 공통점만 여기에 모아 <see cref="TUIAHost"/> 가 클래스 참조 하나로 둘 다 다룬다.
  ///   <para>주의: <c>Invalidate</c> 는 <b>반드시</b> 대상 소멸 전에 불러야 한다 — 안 부르면
  ///   UIA 클라이언트가 이미 해제된 컨트롤을 통해 들어와 UAF 가 된다.</para>
  /// </remarks>
  TUIARootProvider = class(TInterfacedObject)
  public
    /// <summary>대상 컨트롤을 받아 생성한다(소유하지 않는다).</summary>
    /// <param name="AControl">노출 대상. raw 참조로만 보관한다.</param>
    constructor Create(AControl: TWinControl); virtual;

    /// <summary>대상 참조를 끊는다. 이후 모든 조회는 요소 없음으로 응답한다.</summary>
    procedure Invalidate; virtual; abstract;
  end;

  /// <summary>루트 프로바이더 클래스 참조 — <see cref="TUIAHost"/> 가 이것으로 만든다.</summary>
  TUIARootProviderClass = class of TUIARootProvider;

  /// <summary>
  /// WM_GETOBJECT 응답으로 반환되는 SC 컨트롤 루트 UIA 프로바이더.
  /// IRawElementProviderSimple/Fragment/FragmentRoot 3종을 구현하며, 단일요소 컨트롤은
  /// 자식 없는 루트로, 복합 컨트롤(IAccessibleControl.UIAElements 비어있지 않음)은 그리드
  /// FragmentRoot(IGridProvider) + 온디맨드 셀 프래그먼트 트리로 동작한다.
  /// </summary>
  /// <remarks>
  /// TInterfacedObject 파생으로 UIA 프레임워크의 인터페이스 참조가 수명을 관리한다.
  /// FControl 은 소유하지 않는 raw 참조(weak 취지)이며, 대상 컨트롤 소멸 시 반드시
  /// Invalidate 를 호출해 FControl 을 nil 로 만들어야 한다(모든 메서드는 nil 가드).
  /// 셀 프래그먼트는 온디맨드로 생성되며 루트를 인터페이스로 보유해 루트 수명을 유지한다
  /// (루트→셀 단방향, 순환 참조 없음).
  /// </remarks>
  TUIAProvider = class(TUIARootProvider, IRawElementProviderSimple,
    IRawElementProviderFragment, IRawElementProviderFragmentRoot,
    IInvokeProvider, IValueProvider, IToggleProvider, IGridProvider, ITableProvider, IItemContainerProvider,
    ISelectionProvider, ISelectionItemProvider, IRangeValueProvider,
    IExpandCollapseProvider, IScrollProvider)
  strict private
    FControl: TWinControl;
    { 요소 스냅숏의 짧은 캐시. 메인 스레드의 클로저 안에서만 읽고 쓴다(SnapshotElements 참조). }
    FSnapshot: TUIAElements;
    FSnapshotTick: UInt64;
    FSnapshotValid: Boolean;
    { 캐시를 버리라는 표식(interlocked 0/1) — UIA 스레드가 세우고 메인 스레드가 거둔다. }
    FSnapshotStale: Integer;
    function  Acc(out AAcc: IAccessibleControl): Boolean;
    function  RootAutomationId: string;
    function  RootName: string;
    function  RootRole: TUIARole;
    /// <summary>컨트롤의 총 행/열 수(IAccessibleGrid). 미구현이면 False 를 반환하고 스냅샷 폴백을 쓴다.</summary>
    function  GridCounts(out ARowCount, AColCount: Integer): Boolean;
    /// <summary>컨트롤의 현재 스크롤 상태(IAccessibleScroll). 미구현이면 "스크롤 불가" 기본값.</summary>
    function  ScrollInfo: TUIAScrollInfo;
    /// <summary>HWND 없는 자식 컨트롤(라벨 등)을 요소 스냅샷에 덧붙인다. 반드시 메인 스레드에서 호출.</summary>
    procedure AppendGraphicChildren(var AElements: TUIAElements);
  strict protected
    /// <summary>노출 대상. <c>Invalidate</c> 뒤에는 <c>nil</c>.</summary>
    /// <remarks>
    ///   주의: <c>FControl</c> 은 <c>strict private</c> 로 둔다 — 자손이 <b>대입</b>하면 수명
    ///   규약(<c>Invalidate</c> 로만 끊는다)이 무너진다. 읽기만 열어 준다.
    /// </remarks>
    function  Control: TWinControl;
  public
    /// <summary>지정 컨트롤을 대상으로 프로바이더를 생성한다.</summary>
    /// <param name="AControl">노출 대상 컨트롤(소유하지 않음).</param>
    constructor Create(AControl: TWinControl); override;
    /// <summary>대상 컨트롤 소멸 시 호출해 내부 참조를 무효화한다(이후 모든 메서드는 UIA_E_ELEMENTNOTAVAILABLE 반환).</summary>
    procedure Invalidate; override;
    /// <summary>대상 컨트롤이 아직 유효한지(Invalidate 전) 반환한다. 스레드 무관(원자적 포인터 nil 검사).</summary>
    function  IsControlValid: Boolean;
    /// <summary>요소들의 부모: 컨트롤의 UIA 요소(Vcl.Automation 의 트리)이고, 없으면 이 루트 자신.</summary>
    function  ParentFragment: IRawElementProviderFragment;
    /// <summary>컨트롤이 담은 첫 컨트롤의 요소. 내부 요소들 다음에 온다(없으면 nil).</summary>
    function  FirstChildControl: IRawElementProviderFragment;
    /// <summary>대상 컨트롤의 내부 요소(셀) 스냅샷을 메인 스레드에서 조회해 값복사로 반환한다.</summary>
    function  SnapshotElements: TUIAElements;
    /// <summary>캐시해 둔 요소 스냅숏을 버리게 한다 — 접근성 동작이 컨트롤을 바꾼 직후에 부른다.</summary>
    procedure MarkSnapshotStale;
    /// <summary>지정 Id 의 내부 요소를 선택한다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure SelectElement(const AId: Integer);
    /// <summary>UIA 요청이 끝난 뒤 메인 스레드에서 AProc 를 실행한다(모달이 요청을 막지 않게).</summary>
    procedure RunLater(AProc: TThreadProcedure);
    /// <summary>지정 Id 의 내부 요소를 Invoke(활성화)한다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure InvokeElement(const AId: Integer);
    /// <summary>지정 Id 의 내부 요소를 확장/축소한다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <param name="AExpand">True=확장, False=축소.</param>
    procedure ExpandElement(const AId: Integer; AExpand: Boolean);
    /// <summary>지정 Id 의 내부 요소를 토글(체크 전환)한다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure ToggleElement(const AId: Integer);
    /// <summary>지정 Id 의 내부 요소에 값을 설정한다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <param name="AValue">설정할 새 값.</param>
    /// <returns>컨트롤이 <see cref="IAccessibleEditable"/> 를 구현하고 예외 없이 처리했으면 True.</returns>
    function  SetElementValue(const AId: Integer; const AValue: string): Boolean;
    /// <summary>지정 Id 의 내부 요소가 보이도록 스크롤한다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <returns>컨트롤이 <see cref="IAccessibleScroll"/> 를 구현했으면 True.</returns>
    function  ScrollElementIntoView(const AId: Integer): Boolean;
    /// <summary>대상 컨트롤이 <see cref="IAccessibleScroll"/> 를 구현하는지(ScrollItem 패턴 광고 게이트).</summary>
    function  SupportsScroll: Boolean;
    /// <summary>대상 컨트롤이 <see cref="IAccessibleFocus"/> 를 구현하는지(IsKeyboardFocusable 보고 게이트).</summary>
    /// <returns>구현하면 True — 프래그먼트가 IsKeyboardFocusable=True 로 보고해야 UIA 가 SetFocus 를 허용한다.</returns>
    function  SupportsFocus: Boolean;
    /// <summary>지정 Id 의 내부 요소에 키보드 포커스를 준다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <returns>컨트롤이 <see cref="IAccessibleFocus"/> 를 구현하고 예외 없이 처리했으면 True.</returns>
    function  FocusElement(const AId: Integer): Boolean;
    /// <summary>지정 Id 의 내부 요소를 선택 집합에 추가한다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <returns>처리 결과(미지원/거부/성공).</returns>
    function  AddElementToSelection(const AId: Integer): TUIASelectResult;
    /// <summary>지정 Id 의 내부 요소를 선택 집합에서 제거한다(메인 스레드 마샬링).</summary>
    /// <param name="AId">대상 요소 Id.</param>
    /// <returns>처리 결과(미지원/거부/성공).</returns>
    function  RemoveElementFromSelection(const AId: Integer): TUIASelectResult;
    // IRawElementProviderSimple
    /// <summary>서버 측 프로바이더이며 COM 스레딩을 쓴다고 광고한다.</summary>
    /// <remarks>
    ///   주의: <c>UseComThreading</c> 을 빼지 마라 — 빼면 크로스 프로세스 호출이 메인 스레드로 모이지 않고 COM RPC 워커 스레드에서 곧바로 불린다.
    /// </remarks>
    function get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
    /// <summary>역할이 광고한 패턴의 인터페이스를 돌려준다. 광고하지 않은 패턴은 nil 이다.</summary>
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    /// <summary>속성 값을 돌려준다. 값이 없는 속성은 Unassigned 로 남겨 UIA 기본값에 맡긴다.</summary>
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
    /// <summary>컨트롤 HWND 의 호스트 프로바이더를 돌려준다.</summary>
    function get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // IRawElementProviderFragment
    /// <summary>루트는 부모·형제가 없다. 복합 컨트롤이면 FirstChild·LastChild 만 최상위 요소로 답한다.</summary>
    function Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>런타임 Id 는 호스트가 제공하므로 nil 을 돌려준다.</summary>
    function GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>컨트롤의 화면 좌표 사각형을 돌려준다.</summary>
    function get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
    /// <summary>임베디드 프래그먼트 루트가 없어 nil 을 돌려준다.</summary>
    function GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>컨트롤이 IAccessibleFocus 를 구현하면 실제로 포커스를 옮긴다. 옮길 수 없으면 실패를 돌려준다.</summary>
    function SetFocus: HRESULT; stdcall;
    /// <summary>이 프로바이더 자신이 프래그먼트 루트다.</summary>
    function get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
    // IRawElementProviderFragmentRoot
    /// <summary>루트는 자식이 없어 좌표 히트테스트 결과가 항상 nil 이다.</summary>
    function ElementProviderFromPoint(x: Double; y: Double; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>포커스된 하위 프래그먼트가 없어 항상 nil 을 돌려준다.</summary>
    function GetFocus(out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    // IInvokeProvider
    /// <summary>컨트롤의 기본 동작을 메인 스레드에서 수행한다(IInvokeProvider).</summary>
    function Invoke: HRESULT; stdcall;
    // IValueProvider — SetValue/get_Value 는 IRangeValueProvider 와 이름이 겹치되 파라미터
    // 타입이 달라(PChar vs Double) overload 로 구분한다. get_IsReadOnly 는 두 인터페이스가
    // 동일 시그니처(out BOOL)라 구현 하나를 공용으로 사용한다.
    /// <summary>문자열 값을 설정한다(IValueProvider).</summary>
    function SetValue(val: PChar): HRESULT; overload; stdcall;
    /// <summary>문자열 값을 돌려준다(IValueProvider). 값이 없으면 빈 문자열이다.</summary>
    function get_Value(out pRetVal: PChar): HRESULT; overload; stdcall;
    /// <summary>읽기 전용 여부를 돌려준다. 기본값은 True 다.</summary>
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
    // IToggleProvider
    /// <summary>체크 상태를 메인 스레드에서 전환한다.</summary>
    function Toggle: HRESULT; stdcall;
    /// <summary>체크 상태를 UIA ToggleState 로 바꿔 돌려준다. 기본은 꺼짐(utOff)이다.</summary>
    function get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
    // IItemContainerProvider — AutomationId <그리드>.r<행>.<열 키> 는 화면 밖 행도 GetItem 으로 실체화해 찾는다.
    // 그 밖의 속성(Name·Value·AutomationId 일반)은 지금 요소에서 찾는다. propertyId 0 이면 pStartAfter 다음 요소.
    /// <summary>pStartAfter 다음 요소부터 속성 값이 같은 항목을 찾는다. 없으면 pFound 는 nil 이다.</summary>
    function FindItemByProperty(pStartAfter: IRawElementProviderSimple; propertyId: UIA_PROPERTY_ID;
      value: OleVariant; out pFound: IRawElementProviderSimple): HRESULT; stdcall;
    // ITableProvider — 머리글 항목(urHeaderItem)을 열 머리글로. 행 머리글은 없다.
    /// <summary>행 머리글이 없어 항상 빈 배열을 돌려준다.</summary>
    function GetRowHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>열 머리글 항목(urHeaderItem)을 돌려준다.</summary>
    function GetColumnHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>항상 행 우선(RowMajor)으로 답한다.</summary>
    function get_RowOrColumnMajor(out pRetVal: RowOrColumnMajor): HRESULT; stdcall;
    /// <summary>요소 목록 중 조건에 맞는 것을 프래그먼트 SAFEARRAY 로(빈 배열 포함).</summary>
    function  FragmentArray(const AElements: TUIAElements; const AWhere: TFunc<TUIAElement, Boolean>;
      out pRetVal: SAFEARRAY): HRESULT;
    // IGridProvider
    /// <summary>행·열 위치의 셀 프래그먼트를 찾아 돌려준다.</summary>
    function GetItem(row: Integer; column: Integer; out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    /// <summary>그리드 행 수를 돌려준다. 가장 큰 행 인덱스에 1 을 더한 값이다.</summary>
    function get_RowCount(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>그리드 열 수를 돌려준다. 가장 큰 열 인덱스에 1 을 더한 값이다.</summary>
    function get_ColumnCount(out pRetVal: Integer): HRESULT; stdcall;
    // ISelectionProvider
    /// <summary>선택된 셀 프래그먼트 배열을 돌려준다. 선택이 없으면 빈 배열이다.</summary>
    function GetSelection(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>다중 선택 가능 여부를 돌려준다. IAccessibleMultiSelect 를 구현한 컨트롤만 실제 설정을 따른다.</summary>
    function get_CanSelectMultiple(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>선택 필수 여부를 돌려준다. 항상 False 다.</summary>
    function get_IsSelectionRequired(out pRetVal: BOOL): HRESULT; stdcall;
    // ISelectionItemProvider — 컨트롤 자체가 선택 항목(라디오 등)일 때.
    /// <summary>컨트롤 자신을 선택한다(라디오 등 선택 항목일 때, 메인 스레드).</summary>
    function Select: HRESULT; stdcall;
    /// <summary>단일 선택 항목이므로 Select 와 같이 처리한다.</summary>
    function AddToSelection: HRESULT; stdcall;
    /// <summary>개별 해제를 지원하지 않아 무시하고 성공을 돌려준다.</summary>
    function RemoveFromSelection: HRESULT; stdcall;
    /// <summary>선택 여부를 돌려준다. 기본은 False 다.</summary>
    function get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>선택 컨테이너 프로바이더가 없어 nil 을 돌려준다.</summary>
    function get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // IRangeValueProvider — RTL Winapi.UIAutomation.pas 의 IRangeValueProvider 시그니처를
    // 그대로 따른다(SetValue/get_Value 는 위 IValueProvider 오버로드와 짝).
    /// <summary>범위 값을 메인 스레드에서 설정한다(IRangeValueProvider).</summary>
    function SetValue(val: Double): HRESULT; overload; stdcall;
    /// <summary>현재 범위 값을 돌려준다(IRangeValueProvider).</summary>
    function get_Value(out pRetVal: Double): HRESULT; overload; stdcall;
    /// <summary>최댓값을 돌려준다.</summary>
    function get_Maximum(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>최솟값을 돌려준다.</summary>
    function get_Minimum(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>큰 증분을 돌려준다.</summary>
    function get_LargeChange(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>작은 증분을 돌려준다.</summary>
    function get_SmallChange(out pRetVal: Double): HRESULT; stdcall;
    // IExpandCollapseProvider — 루트 자체의 확장/축소(콤보박스 드롭다운 등). TUIAFragment 와
    // 동일 RTL 시그니처(Winapi.UIAutomation.IExpandCollapseProvider).
    /// <summary>컨트롤 자신을 펼친다(메인 스레드).</summary>
    function Expand: HRESULT; stdcall;
    /// <summary>컨트롤 자신을 접는다(메인 스레드).</summary>
    function Collapse: HRESULT; stdcall;
    /// <summary>펼침 상태를 돌려준다.</summary>
    function get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
    // IScrollProvider — 컨트롤이 upScroll 광고 + IAccessibleScroll 구현 시에만 패턴이 부착된다.
    /// <summary>UIA 스크롤 증분을 SC 증분으로 옮겨 컨트롤에 위임한다.</summary>
    function Scroll(horizontalAmount: ScrollAmount; verticalAmount: ScrollAmount): HRESULT; stdcall;
    /// <summary>지정한 퍼센트(0~100) 위치로 스크롤한다.</summary>
    function SetScrollPercent(horizontalPercent: Double; verticalPercent: Double): HRESULT; stdcall;
    /// <summary>가로 스크롤 위치(0~100)를 돌려준다. 가로로 스크롤할 수 없으면 UIA_ScrollPatternNoScroll(-1)이다.</summary>
    function get_HorizontalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>세로 스크롤 위치(0~100)를 돌려준다. 세로로 스크롤할 수 없으면 UIA_ScrollPatternNoScroll(-1)이다.</summary>
    function get_VerticalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>가로 뷰 크기(0~100)를 돌려준다. 스크롤할 수 없으면 100 이다.</summary>
    function get_HorizontalViewSize(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>세로 뷰 크기(0~100)를 돌려준다. 스크롤할 수 없으면 100 이다.</summary>
    function get_VerticalViewSize(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>가로 스크롤 가능 여부를 돌려준다.</summary>
    function get_HorizontallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>세로 스크롤 가능 여부를 돌려준다.</summary>
    function get_VerticallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
  end;

  /// <summary>
  /// 폼(창) UIA 프로바이더 — 속성·패턴은 <b>OS 기본 창 프로바이더</b>에 맡기고
  /// <b>AutomationId 와 자식 트리</b>만 우리가 낸다.
  /// </summary>
  /// <remarks>
  /// 주의: <b>속성을 우리가 말하면 안 된다.</b> <see cref="TUIAProvider"/> 의 <c>GetPropertyValue</c>
  /// 를 그대로 쓰면 창의 ControlType 이 <c>Window</c> 가 아니라 <c>Pane</c> 으로 보고되고 캡션도
  /// 덮여 UIA 트리가 망가진다. 그래서 <c>GetPropertyValue</c>·<c>GetPatternProvider</c> 만
  /// 다시 구현해 AutomationId 를 뺀 나머지를 <c>Unassigned</c>/<c>nil</c> 로 돌려준다.
  ///
  /// 주의: <b>그렇다고 프래그먼트까지 버리면 안 된다</b>. <c>IRawElementProviderSimple</c>
  /// <b>하나만</b> 구현하면 <c>Navigate</c> 가 없어 <b>폼 바로 밑에 놓인 창 없는 자식(라벨)이
  /// UIA 트리에 아예 안 올라간다</b>. 컨테이너(탭 페이지·패널) 안의 라벨은 그 컨테이너의
  /// <see cref="TUIAProvider"/> 가 내주므로 <b>우연히</b> 보이고, 폼 직속 라벨만 조용히
  /// 사라진다 — 화면 낭독도 NVDA 도 못 읽는다.
  /// 그래서 <see cref="TUIAProvider"/> 에서 파생해 <c>AppendGraphicChildren</c> 을 그대로 물려받는다.
  /// </remarks>
  TUIAFormProvider = class(TUIAProvider, IRawElementProviderSimple)
  public
    // IRawElementProviderSimple — 이 둘만 폼 규약으로 덮는다.
    /// <summary>패턴을 하나도 주지 않는다. 창의 Window·Transform 패턴은 OS 기본 프로바이더가 담당한다.</summary>
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    /// <summary>AutomationId 만 이 프로바이더가 주고, 나머지 속성은 Unassigned 로 두어 OS 에 맡긴다.</summary>
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
  end;

  /// <summary>
  /// 복합 컨트롤(그리드)의 내부 셀 1개를 UIA 트리에 노출하는 프래그먼트(잎 요소).
  /// IRawElementProviderSimple/Fragment + IGridItemProvider + ISelectionItemProvider 를
  /// 구현한다. 루트(TUIAProvider)를 온디맨드로 참조하며, 셀 스냅샷(FElement)은 값복사다.
  /// </summary>
  /// <remarks>
  /// 루트를 인터페이스(FRootIntf)로 보유해 루트 수명을 유지한다 — FRoot(typed) 포인터는
  /// FRootIntf 가 살아있는 동안 유효하다. 루트는 셀을 보유하지 않으므로(온디맨드 생성)
  /// 순환 참조가 없다. 루트 컨트롤이 무효화(Invalidate)되면 셀 메서드도
  /// UIA_E_ELEMENTNOTAVAILABLE 를 반환한다.
  /// </remarks>
  TUIAFragment = class(TInterfacedObject, IRawElementProviderSimple,
    IRawElementProviderFragment, IGridItemProvider, ITableItemProvider, ISelectionItemProvider,
    IValueProvider, IInvokeProvider, IExpandCollapseProvider, IToggleProvider,
    IScrollItemProvider, IVirtualizedItemProvider)
  strict private
    FRoot: TUIAProvider;
    FRootIntf: IRawElementProviderFragmentRoot;
    FElement: TUIAElement;
    /// <summary>같은 ParentId(형제) 그룹에서 문서 순서 기준 ADelta 만큼 떨어진 형제 프래그먼트.</summary>
    function  SiblingAt(const AElements: TUIAElements; ADelta: Integer): IRawElementProviderFragment;
    /// <summary>ParentId 가 현재 요소 Id 인 자식 요소 중 첫(AFirst=True)/마지막 프래그먼트.</summary>
    function  ChildEdge(const AElements: TUIAElements; AFirst: Boolean): IRawElementProviderFragment;
  public
    /// <summary>루트 프로바이더와 셀 스냅샷으로 셀 프래그먼트를 생성한다.</summary>
    /// <param name="ARoot">부모 루트 프로바이더(인터페이스로 보유해 수명 유지).</param>
    /// <param name="AElement">셀 메타데이터 스냅샷(값복사).</param>
    constructor Create(ARoot: TUIAProvider; const AElement: TUIAElement);
    /// <summary>상태(선택·체크·펼침)를 읽기 전에 부른다 — 이 요소의 값복사가 동작 뒤에도 옛 값이면 클라이언트가
    ///   같은 요소를 다시 읽어 바뀌지 않았다고 본다. 컨트롤의 지금 스냅숏에서 같은 Id 로 다시 가져온다.</summary>
    procedure RefreshElement;
    // IRawElementProviderSimple
    /// <summary>루트와 같이 서버 측 프로바이더이며 COM 스레딩을 쓴다고 광고한다.</summary>
    function get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
    /// <summary>셀의 역할이 광고한 패턴만 돌려준다(FElement.Patterns 기준). 해당하지 않으면 nil 이다.</summary>
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    /// <summary>셀 스냅샷(FElement)의 값으로 속성을 돌려준다.</summary>
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
    /// <summary>셀은 자체 HWND 가 없어 nil 을 돌려준다.</summary>
    function get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // IRawElementProviderFragment
    /// <summary>방향에 따라 형제(SiblingAt)나 자식의 처음·끝(ChildEdge)을 찾아 돌려준다.</summary>
    function Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>셀 요소 Id 로 런타임 Id 배열을 만든다.</summary>
    function GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>셀의 화면 좌표 사각형을 돌려준다. 스냅샷 Bounds 는 이미 화면 좌표다.</summary>
    function get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
    /// <summary>임베디드 프래그먼트 루트가 없어 nil 을 돌려준다.</summary>
    function GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>IAccessibleFocus 를 구현한 컨트롤이면 실제로 포커스를 옮긴다. 그리드는 해당 셀로 이동한다.</summary>
    function SetFocus: HRESULT; stdcall;
    /// <summary>루트 프래그먼트(FRootIntf)를 돌려준다.</summary>
    function get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
    // IGridItemProvider
    /// <summary>셀의 행 인덱스를 돌려준다.</summary>
    function get_Row(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>셀의 열 인덱스를 돌려준다.</summary>
    function get_Column(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>셀 병합을 지원하지 않아 항상 1 이다.</summary>
    function get_RowSpan(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>셀 병합을 지원하지 않아 항상 1 이다.</summary>
    function get_ColumnSpan(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>소속 그리드인 루트 프로바이더를 돌려준다.</summary>
    function get_ContainingGrid(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // ITableItemProvider — 같은 열의 머리글 항목.
    /// <summary>행 머리글이 없어 항상 빈 배열을 돌려준다.</summary>
    function GetRowHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>같은 열(Col)의 머리글 항목을 돌려준다.</summary>
    function GetColumnHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    // ISelectionItemProvider
    /// <summary>루트의 SelectElement 로 이 셀을 선택한다.</summary>
    function Select: HRESULT; stdcall;
    /// <summary>다중 선택에 추가한다. 다중 선택 경로가 없는 컨트롤은 단일 선택으로 격하하고, 거부되면 UIA_E_INVALIDOPERATION 을 돌려준다.</summary>
    function AddToSelection: HRESULT; stdcall;
    /// <summary>실제로 선택을 해제한다. 해제하지 못하면 거짓 성공 대신 UIA_E_INVALIDOPERATION 을 돌려준다.</summary>
    function RemoveFromSelection: HRESULT; stdcall;
    /// <summary>셀의 선택 여부(FElement.Selected)를 돌려준다.</summary>
    function get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>선택 컨테이너로 루트 프로바이더를 돌려준다.</summary>
    function get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // IValueProvider
    /// <summary>Editable 로 표시된 요소만 루트를 거쳐 값을 쓴다. 그 밖에는 UIA_E_NOTSUPPORTED 를 돌려준다.</summary>
    function SetValue(val: PChar): HRESULT; stdcall;
    /// <summary>셀 값(스냅샷)을 돌려준다.</summary>
    function get_Value(out pRetVal: PChar): HRESULT; stdcall;
    /// <summary>셀의 실제 편집 가능 여부(컬럼 ReadOnly 등)를 반영해 돌려준다.</summary>
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
    // IInvokeProvider
    /// <summary>루트의 InvokeElement 로 항목 활성화를 위임한다(메인 스레드).</summary>
    function Invoke: HRESULT; stdcall;
    // IExpandCollapseProvider
    /// <summary>루트의 ExpandElement 로 펼침을 위임한다.</summary>
    function Expand: HRESULT; stdcall;
    /// <summary>루트의 ExpandElement 로 접음을 위임한다.</summary>
    function Collapse: HRESULT; stdcall;
    /// <summary>스냅샷의 펼침 상태를 돌려준다.</summary>
    function get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
    // IToggleProvider — 체크박스형 항목(CheckListBox 항목 등).
    /// <summary>루트의 ToggleElement 로 체크 전환을 위임한다(메인 스레드).</summary>
    function Toggle: HRESULT; stdcall;
    /// <summary>스냅샷의 체크 상태를 돌려준다.</summary>
    function get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
    // IScrollItemProvider — 화면 밖 요소를 보이게 스크롤(컨트롤이 IAccessibleScroll 구현 시에만 광고).
    /// <summary>루트의 ScrollElementIntoView 로 셀이 보이도록 스크롤한다.</summary>
    function ScrollIntoView: HRESULT; stdcall;
    // IVirtualizedItemProvider — ItemContainer 로 찾은 화면 밖 셀을 실체화(= 보이게 스크롤).
    /// <summary>ScrollIntoView 와 같다. 화면 밖 셀을 실체화하려고 보이게 스크롤한다.</summary>
    function Realize: HRESULT; stdcall;
  end;

  /// <summary>
  ///   <c>TCustomControl</c> 계열이 <b>아닌</b> 컨트롤(<c>TWinControl</c>/<c>TCustomWinControl</c>
  ///   직접 상속)이 UIA 루트 프로바이더를 호스팅할 때 쓰는 도우미. 프로바이더의 생성·수명·
  ///   해제(UAF 가드 포함)를 한곳에 모은다.
  /// </summary>
  /// <remarks>
  ///   <c>TCustomControl</c> 자손은 이것이 필요 없다 — 베이스의 <c>WMGetObject</c> 가 이미
  ///   같은 일을 한다. 이 레코드는 그 인프라가 없는 컨트롤을 위한 것이다.
  ///   <para>사용법 — 컨트롤에 필드 하나를 두고 두 곳에서 부른다.</para>
  ///   <code>
  ///   procedure TFoo.WMGetObject(var AMessage: TMessage);
  ///   begin
  ///     if not FUIAHost.HandleGetObject(Self, AMessage) then
  ///     begin
  ///       inherited;
  ///     end;
  ///   end;
  ///
  ///   destructor TFoo.Destroy;
  ///   begin
  ///     FUIAHost.Release;
  ///     inherited;
  ///   end;
  ///   </code>
  ///   주의: <c>Release</c> 는 <b>반드시 <c>inherited Destroy</c> 앞</b>에서 불러야 한다. 핸들이
  ///   사라진 뒤에는 UIA 가 이미 해제된 컨트롤을 통해 들어올 수 있다.
  /// </remarks>
  TUIAHost = record
  private
    FProvider: IRawElementProviderSimple;   { RC 보유 — 컨트롤이 프로바이더 수명을 쥔다 }
    FProviderObj: TUIARootProvider;       { Invalidate 호출용 raw 참조(소유하지 않음) }
  public
    /// <summary>
    ///   <c>WM_GETOBJECT</c> 를 처리한다. 루트 요청이면 프로바이더를 만들어(최초 1회) 응답을
    ///   <c>AMessage.Result</c> 에 채우고 True 를 반환한다. 그 외 요청은 False 를 반환하므로
    ///   호출자가 <c>inherited</c> 로 넘겨야 한다.
    /// </summary>
    /// <param name="AControl">프로바이더가 가리킬 컨트롤. 소멸 중이면 아무것도 하지 않는다.</param>
    /// <param name="AMessage">처리할 메시지. True 를 반환할 때만 Result 를 채운다.</param>
    /// <param name="AProviderClass">만들 루트 프로바이더 클래스. 생략하면
    ///   <see cref="TUIAProvider"/>(컨트롤용). 폼은 <see cref="TUIAFormProvider"/> 를 넘긴다.</param>
    /// <returns>이 도우미가 응답했으면 True.</returns>
    function  HandleGetObject(AControl: TWinControl; var AMessage: TMessage;
      AProviderClass: TUIARootProviderClass = nil): Boolean;

    /// <summary>
    ///   프로바이더를 무효화·연결 해제하고 참조를 버린다. 여러 번 불러도 안전하다.
    /// </summary>
    procedure Release;

    /// <summary>프로바이더가 이미 만들어져 있는지(= 누군가 이 컨트롤에 UIA 로 접근한 적이 있는지).</summary>
    /// <returns>있으면 True.</returns>
    /// <remarks>
    ///   프로바이더는 <c>WM_GETOBJECT</c> 가 올 때 <b>비로소</b> 만들어진다. 보조기술이
    ///   붙지 않은 앱에서는 끝까지 nil 이고, 그래서 통지도 전부 조용히 건너뛴다.
    ///   주의: 계측(왜 통지가 안 나갔나)을 위한 조회다 — 동작 판단에 쓰지 말 것.
    /// </remarks>
    function  HasProvider: Boolean;

    /// <summary>프로바이더가 아직 없으면 지금 만든다(이미 있으면 아무것도 하지 않는다).</summary>
    /// <param name="AControl">프로바이더가 가리킬 컨트롤. 소멸 중이면 만들지 않는다.</param>
    /// <param name="AProviderClass">만들 루트 프로바이더 클래스. 생략하면 <see cref="TUIAProvider"/>.</param>
    /// <remarks>
    ///   주의: <b>통지를 내기 전에 이것을 불러야 한다.</b> 프로바이더는 원래 <c>WM_GETOBJECT</c> 가
    ///   와야 생기는데, 그 물음은 <b>통지보다 늦게</b> 올 수 있다. 그러면 컨트롤의
    ///   <b>첫 통지가 통째로 버려진다</b> — 목록에서 처음 고른 항목의 선택 변경이 전달되지
    ///   않는 식이다.
    ///   <para>주의: <b>듣는 이가 없으면 만들지 않는다</b>(<c>UiaClientsAreListening</c>). 그 판단을
    ///   여기 두어 부르는 쪽이 빠뜨릴 수 없게 한다 — UIA 를 쓰지 않는 앱에 COM 객체를
    ///   심지 않는다.</para>
    ///   <para>이미 있으면 <c>UiaClientsAreListening</c> 을 부르기도 전에 빠지므로
    ///   통지마다 불러도 비용이 없다.</para>
    /// </remarks>
    procedure EnsureProvider(AControl: TWinControl;
      AProviderClass: TUIARootProviderClass = nil);

    /// <summary>
    ///   이 컨트롤에 <b>포커스가 왔음</b>을 보조기술에 알린다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>이것을 보내지 않으면 스크린리더는 화면이 그대로인 줄 안다.</b> 프로바이더는
    ///   <b>물었을 때</b> 답할 뿐이라, 자동화·시험에는 충분해도 NVDA·내레이터·센스리더에게는
    ///   아무 일도 일어나지 않은 것과 같다.
    ///   <para>주의: <b>프로바이더가 아직 없으면 만들지 않는다.</b> 듣는 쪽이 없으면 그것을
    ///   만드는 일 자체가 낭비이고, UIA 를 쓰지 않는 앱에 COM 객체를 심게 된다.</para>
    /// </remarks>
    procedure NotifyFocus;

    /// <summary>
    ///   속성이 바뀌었음을 알린다(값·토글 상태 등).
    /// </summary>
    /// <param name="APropertyId">UIA_*PropertyId.</param>
    /// <param name="AOld">이전 값.</param>
    /// <param name="ANew">새 값.</param>
    /// <remarks>
    ///   주의: <b>같은 값이면 보내지 않는다</b> — 스크린리더가 같은 말을 되풀이한다.
    /// </remarks>
    procedure NotifyPropertyChanged(APropertyId: Cardinal; const AOld, ANew: OleVariant);

    /// <summary>이벤트 하나를 알린다(선택 변경 등).</summary>
    /// <param name="AEventId">UIA_*EventId.</param>
    procedure NotifyEvent(AEventId: Integer);

    /// <summary>자식 목록이 통째로 바뀌었음을 알린다(항목 추가·삭제·정렬·필터).</summary>
    /// <remarks>
    ///   주의: UIA 클라이언트는 자식을 <b>캐시</b>한다 — 알리지 않으면 낡은 목록을 계속 들고
    ///   있어 스크린리더가 <b>없는 항목을 읽고</b> 에이전트가 사라진 요소를 조작하려 한다.
    ///   <para>주의: <c>ChildrenInvalidated</c> 로 보낸다 — "다시 읽어라"는 뜻이라 RuntimeId 가
    ///   필요 없고, 어느 항목이 어떻게 바뀌었는지 추적하지 않아도 된다. 정확한 종류
    ///   (ChildAdded 등)는 항목별 RuntimeId 를 만들어야 하므로 비용이 크다.</para>
    ///   <para>듣는 쪽이 없거나 프로바이더가 아직 없으면 곧바로 빠진다(비용 없음).</para>
    /// </remarks>
    procedure NotifyStructureChanged;
  end;

const
  /// <summary>
  ///   HWND 없는 자식 컨트롤(그래픽 컨트롤 — 라벨 등)을 프래그먼트로 노출할 때 부여하는 Id 의 시작값.
  ///   컨트롤이 <see cref="IAccessibleControl.UIAElements"/> 로 내보내는 자체 요소 Id 와 충돌하지 않도록
  ///   충분히 큰 값으로 띄운다. 컨트롤 구현자는 요소 Id 를 이 값 미만으로 유지해야 한다.
  /// </summary>
  UIA_GRAPHIC_CHILD_ID_BASE = $10000000;

  /// <summary>이 수 이하면 항목을 <b>전부</b> 내보낸다. 넘으면 화면에 걸친 것만 낸다.</summary>
  /// <remarks>
  ///   주의: 스크롤 밖 항목을 빼면 <b>같은 지시가 화면 상태에 따라 다르게 동작한다</b> —
  ///   "목록에서 세 번째를 고르라"가 스크롤 위치에 따라 성공하거나 실패한다.
  ///   선택 변경 통지도 반쪽이 된다(통지는 가는데 클라이언트가 그 항목을 못 찾는다).
  ///   <para>주의: 그렇다고 무조건 전부 내면 안 된다 — UIA 는 속성 조회를 자주 하므로
  ///   수만 행 그리드에서 매번 전체 스냅샷을 만들면 앱이 멈춘다. 그래서 <b>수로 가른다</b>:
  ///   대부분의 목록·콤보는 수백 개라 전부 나가고, 대용량만 종전 동작을 유지한다.</para>
  ///   <para>정석은 <c>IItemContainerProvider</c> 로 "가상화되어 있다"고 알리고 클라이언트가
  ///   요청할 때 실체화하는 것이다 — 구현 비용이 커서 별건으로 둔다.</para>
  /// </remarks>
  UIA_FULL_EMIT_LIMIT = 1000;

/// <summary>TUIARole 을 UIA ControlType Id 로 매핑한다.</summary>
/// <param name="ARole">SC UIA 역할.</param>
/// <returns>대응하는 UIA_*ControlTypeId 상수(미지정 역할은 Pane).</returns>
function UIARoleToControlTypeId(ARole: TUIARole): Integer;

/// <summary>요소를 전부 내보낼지(True) 화면에 걸친 것만 낼지(False) 정한다.</summary>
/// <param name="ACount">컨트롤이 가진 항목의 총 수.</param>
/// <returns>전부 내보내도 좋으면 True. 자세한 기준은 <see cref="UIA_FULL_EMIT_LIMIT"/>.</returns>
function UIAEmitAll(ACount: Integer): Boolean;

/// <summary>
///   컨트롤의 현재 값을 <b>갈래에 맞게</b> 읽는다.
/// </summary>
/// <param name="AAcc">읽을 컨트롤.</param>
/// <returns>사람이 읽거나 저장할 수 있는 문자열. 값이 없으면 빈 문자열.</returns>
/// <remarks>
///   주의: <b><c>UIAValue</c> 를 직접 읽으면 안 된다.</b> UIA 는 칸 갈래마다 다른 패턴을 쓰고
///   값(Value) 패턴은 <b>글상자 계열만</b> 쓴다 — 체크상자는 Toggle, 목록은 Selection,
///   라디오는 SelectionItem 이라 그쪽 <c>UIAValue</c> 는 <b>언제나 빈 문자열</b>이다.
///   그대로 읽으면 「흡연: 비어 있음」·「진료과: 비어 있음」이 된다.
///
///   주의: 두 곳이 같은 답을 얻어야 해서 여기(계약이 있는 자리)에 둔다 — 폼을 소리로 읽는
///   쪽과 JSON 으로 내주는 쪽이 갈리면, 같은 화면인데 <b>듣는 값과 보내는 값이 달라진다</b>.
/// </remarks>
function UIAReadValue(const AAcc: IAccessibleControl): string;

/// <summary>그 역할이 <b>장식</b>인지(구분선처럼 고를 수도 읽을 수도 없는 것).</summary>
/// <param name="ARole">판정할 역할.</param>
/// <returns>장식이면 True — 자동화 트리에도 낭독에도 담지 않는다.</returns>
/// <remarks>
///   주의: 판정을 <b>한 곳</b>에 둔다. 「구분선은 빼자」가 여러 자리에 흩어지면 늘어날 때
///   한쪽만 고쳐진다 — 프로바이더는 빼는데 낭독은 읽는 식이 된다.
/// </remarks>
function UIARoleIsDecorative(ARole: TUIARole): Boolean;

type
  /// <summary>표현용 태그를 걷어 평문을 돌려주는 함수의 형태.</summary>
  /// <param name="AText">태그가 섞여 있을 수 있는 원문.</param>
  /// <returns>화면에 보이는 글자와 같은 평문.</returns>
  TUIAPlainTextFunc = function(const AText: string): string;

/// <summary>
///   이름·도움말에서 표현용 태그를 걷어낼 함수를 등록한다.
/// </summary>
/// <param name="AFunc">평문 변환 함수. nil 이면 변환 없이 원문을 그대로 쓴다.</param>
/// <remarks>
///   이름은 <b>평문</b>이어야 한다. 힌트는 <c>THintWindow</c> 가 HTML 로 렌더할 수 있어
///   <c>&lt;b&gt;</c>·<c>&lt;kbd&gt;</c>·<c>&lt;br&gt;</c> 가 들어 있을 수 있고, 그대로
///   넘기면 화면 리더가 태그까지 읽는다.
///   <para>주의: 이 유닛이 <c>Vcl.HtmlText</c>(FBControls)를 직접 부르지 않는 이유는 <b>패키지
///   방향</b> 때문이다 — FBUIA 는 FBControls 보다 아래에 있어야 멀티미디어·시리얼처럼
///   컨트롤 라이브러리를 쓰지 않는 패키지도 UIA 를 얹을 수 있다. 배선은 FBControls 의
///   <c>Vcl.Controls</c> initialization 이 한다(그 패키지를 쓰면 반드시 링크되는 유닛).</para>
///   <para>미등록 상태에서는 원문을 그대로 쓴다 — 태그가 없는 컨트롤에는 무해하고,
///   FBControls 를 링크하지 않은 앱에서 기능이 죽는 것보다 낫다.</para>
/// </remarks>
procedure UIASetPlainTextFunc(const AFunc: TUIAPlainTextFunc);

/// <summary>그 컨트롤에 포커스를 <b>실제로 줄 수 있는</b> 상태인지 판정합니다.</summary>
/// <param name="AControl">판정할 컨트롤. <c>nil</c> 이어도 됩니다(False 를 돌려줍니다).</param>
/// <returns>포커스를 줘도 되면 True, 숨김·비활성·부모 없음·파괴 중이면 False.</returns>
/// <remarks>
///   주의: VCL <c>TWinControl.SetFocus</c> 는 유효성을 검사하지 않고
///   <c>EInvalidOperation('Cannot focus a disabled or invisible window')</c> 를 던진다.
///   포커스는 <b>편의 동작</b>이라 실패가 예외일 이유가 없다 — 못 주면 안 주면 된다.
///   <para>판정은 두 갈래다.
///   ① <c>CanFocus</c> — 자신부터 부모 폼까지 Visible·Enabled 사슬이 끊기지 않았고 부모 폼이 있다.
///   ② <c>ParentWindow</c> — VCL 폼이 아닌 창에 얹힌 경우. <c>CanFocus</c> 는 False 지만 포커스는
///   줄 수 있어 VCL 도 이 경로를 따로 처리한다(<c>TWinControl.SetFocus</c>).</para>
///   <para>주의: 이 판정이 <b>FBUIA</b> 에 있는 이유는 패키지 방향 때문이다 — 멀티미디어·시리얼처럼
///   FBControls 를 쓰지 않는 패키지의 컨트롤도 이것으로 <c>SetFocus</c> 를 방어한다.
///   같은 식이 유닛마다 복사되면 한쪽만 고쳐진다.</para>
/// </remarks>
function CanTakeFocus(AControl: TWinControl): Boolean;

/// <summary>자기를 가리키는 형제 라벨(<see cref="IUIALabelFor"/>)의 캡션을 컨트롤의 이름으로 돌려줍니다.</summary>
/// <param name="AControl">이름을 찾을 대상 컨트롤.</param>
/// <returns>연결된 라벨이 없으면 빈 문자열.</returns>
/// <remarks>
///   주의: <b>같은 부모 안에서만</b> 찾는다 — 폼 전체를 뒤지면 다른 그룹의 라벨이 엉뚱한 칸의
///   이름이 될 수 있고, 화면이 커질수록 비용도 커진다.
/// </remarks>
function UIALabelNameOf(AControl: TControl): string;

/// <summary>액셀러레이터 표기(<c>&amp;</c>)가 든 캡션을 UIA 이름으로 바꿉니다.</summary>
/// <param name="ACaption">컨트롤·항목의 원문 캡션(예: <c>취소(&amp;C)</c>, <c>&amp;Open</c>, <c>A&amp;&amp;B</c>).</param>
/// <returns>
///   표기를 걷어낸 이름. 한국어식 <c>(&amp;X)</c> 꼬리는 앞 공백까지 통째로, 영문식 <c>&amp;X</c> 는
///   <c>&amp;</c> 만 빠지고, <c>&amp;&amp;</c> 는 글자 <c>&amp;</c> 하나가 된다
///   (<c>취소(&amp;C)</c> → <c>취소</c>, <c>&amp;Open</c> → <c>Open</c>, <c>A&amp;&amp;B</c> → <c>A&amp;B</c>).
/// </returns>
/// <remarks>
///   주의: <b>캡션을 이름으로 내는 컨트롤·항목은 반드시 이것을 거친다.</b> 그대로 내면 화면 읽기
///   프로그램이 「취소 앰퍼샌드 C」라고 읽고, 이름으로 찾는 자동화가 「취소」를 못 찾는다
///   (「취소(&amp;C)」로 나가면 「취소」로 찾는 e2e 가 실패한다).
///   <para>주의: <b>프로바이더가 이름 전체에 일괄로 걸지 않는 까닭</b>: 이름이 캡션이 아닐 때가 있다 —
///   주소(<c>?a=1&amp;b=2</c>)·힌트·자료 항목(목록·그리드 칸)의 <c>&amp;</c> 는 표기가 아니라 글자다.
///   캡션이 표기를 따르는지는 그 컨트롤만 안다.</para>
///   <para>주의: Win32 프록시는 <c>(&amp;C)</c> 의 <c>&amp;</c> 만 지워 「취소(C)」를 낸다. 여기서 꼬리를
///   통째로 지우는 것은 VCL <c>StripHotkey</c>(동아시아 로캘)·SC 메뉴 항목의 이름과 맞춘 것이다 —
///   괄호 속 글자는 밑줄을 칠 라틴 글자가 없어 붙인 표시일 뿐이고, 그 키는 <c>AccessKey</c> 가 따로 말한다.</para>
/// </remarks>
function UIACaptionName(const ACaption: string): string;

/// <summary>캡션의 액셀러레이터를 UIA <c>AccessKey</c> 꼴(<c>Alt+C</c>)로 돌려줍니다.</summary>
/// <param name="ACaption">컨트롤의 원문 캡션.</param>
/// <returns>표기가 없으면 빈 문자열.</returns>
/// <remarks>
///   주의: <b>그 키를 실제로 처리하는 컨트롤만</b> 내야 한다(<c>CM_DIALOGCHAR</c>). 듣지 않는 키를
///   알리면 화면 읽기 프로그램이 안내한 키가 아무 일도 하지 않는다.
/// </remarks>
function UIACaptionAccessKey(const ACaption: string): string;

resourcestring
  SUIAProviderCallbackException = 'UIA 콜백 실행 중 예외 발생: %s: %s%s%s';

implementation

{$REGION 'uses'}
uses
  System.Variants,
  System.TypInfo,
  System.Generics.Collections,
  System.Log,
  System.Lang,
  System.Utils,
  Vcl.Base.Controls,
  Vcl.Automation;
{$ENDREGION}

function UIACaptionName(const ACaption: string): string;
begin
  Result := StripCaptionAccelerator(ACaption);
end;

function UIACaptionAccessKey(const ACaption: string): string;
begin
  var LKey := GetCaptionAccelerator(ACaption);
  if LKey = #0 then
  begin
    Exit('');
  end;

  Result := 'Alt+' + LKey;
end;

var
  { 표현용 태그 제거기. Vcl.Controls(FBControls) 의 initialization 이 등록한다 —
    이 유닛은 Vcl.HtmlText 를 직접 알지 않는다(UIASetPlainTextFunc 의 remarks 참조). }
  GPlainTextFunc: TUIAPlainTextFunc = nil;

function CanTakeFocus(AControl: TWinControl): Boolean;
begin
  Result := False;

  if not Assigned(AControl) or (csDestroying in AControl.ComponentState) then
  begin
    Exit;
  end;

  if AControl.CanFocusOnceShown then
  begin
    { 아직 뜨지 않은 폼(FormCreate)에서도 준다 — 창이 없어도 포커스는 폼 안의 값이라 예외가 없고, 뜰 때 그 컨트롤이 갖는다.
      주의: 대화상자는 뜨기 전과 닫힌 뒤에 자기 Visible 이 False 라 CanFocus 로 물으면 여기서 준 포커스가 버려졌다 —
        예·아니오 물음에서 「아니오」 대신 먼저 만든 「예」가 포커스를 가졌다. }
    var LForm := GetParentForm(AControl);
    Result := not Assigned(LForm) or LForm.Enabled or (csDesigning in LForm.ComponentState);
    Exit;
  end;

  Result := (AControl.ParentWindow <> 0) and AControl.HandleAllocated and
    AControl.Visible and AControl.Enabled;
end;

procedure UIASetPlainTextFunc(const AFunc: TUIAPlainTextFunc);
begin
  GPlainTextFunc := AFunc;
end;

{ 등록돼 있으면 태그를 걷고, 아니면 원문 그대로. 이름을 만드는 모든 자리가 이것만 쓴다 —
  자리마다 걷게 하면 반드시 빠뜨린다. }
function PlainText(const AText: string): string;
begin
  if Assigned(GPlainTextFunc) then
  begin
    Result := GPlainTextFunc(AText);
  end
  else
  begin
    Result := AText;
  end;
end;

type
  // TWinControl.TabStop 은 protected 다 — 포커스 가능 여부 판정에만 쓰는 캐스트 액세서.
  TTabStopAccess = class(TWinControl);

// 주의: oleaut32 SafeArrayPutElement 의 pv 는 요소 타입에 따라 의미가 다르다(문서화된 예외).
//   - 값 타입(VT_I4 등): pv = **데이터의 주소** — 포인터를 따라가 cbElements 바이트를 복사한다.
//   - VT_UNKNOWN / VT_DISPATCH / VT_BSTR: pv = **포인터 값 그 자체**. 내부에서 pv 를 곧바로 IUnknown*
//     로 간주해 AddRef 한 뒤 배열 슬롯에 저장한다(주소를 한 번 더 따라가지 않는다).
//
//   그런데 Winapi.ActiveX 의 선언은 `const pv`(무형 파라미터)라 Delphi 는 **인자의 주소**를 넘긴다.
//   따라서 인터페이스(또는 그 포인터를 담은 지역변수)를 그대로 넘기면 pv = @지역변수 가 되고, oleaut32 는
//   그 **스택 주소**를 IUnknown 객체로 오인해 AddRef 를 호출한다 → 가짜 VMT 를 타고 널 함수 포인터를
//   호출(주소 0 실행 AV) → stdcall 경계를 넘어 클라이언트에는 RPC_E_SERVERFAULT 로 보인다.
//   VT_I4 배열(GetRuntimeId)은 주소 전달이 정답이므로 같은 선언으로도 정상 동작한다 — 이 함정은
//   **인터페이스 요소 배열에서만** 드러난다.
//
//   해결: 인터페이스 요소 전용으로 pv 를 **값 전달(Pointer)** 하는 별도 임포트를 둔다.
function SafeArrayPutIntfElement(psa: PSafeArray; const rgIndices; pv: Pointer): HRESULT; stdcall;
  external 'oleaut32.dll' name 'SafeArrayPutElement';

// VCL(스레드 비안전) 접근을 항상 메인 스레드에서 실행하도록 마샬링한다.
// 주의: UIA COM stdcall 예외 배리어: AProc(사용자 콜백 — OnClick/UIASetValue 파싱/SetFocus 등)에서
// 발생한 Delphi 예외가 stdcall 경계를 넘어 UIAutomationCore.dll 로 탈출하면 프로세스가
// 크래시(UB)하므로, 여기서 전역적으로 흡수한다. 예외를 삼키는 대신 로깅하고, 호출자에게는
// 성공 여부를 Boolean 으로 알려 필요 시 HRESULT(E_FAIL)로 매핑할 수 있게 한다.
function RunMain(AProc: TThreadProcedure): Boolean;
begin
  Result := True;
  try
    if GetCurrentThreadId = MainThreadID then
    begin
      AProc();
    end
    else
    begin
      // TThread.Synchronize 는 워커 스레드 호출 시 대상 프로시저의 예외를 호출 스레드로
      // 재발생시키므로, 이 try 블록이 동기/비동기 경로 모두를 포괄한다.
      TThread.Synchronize(nil, AProc);
    end;
  except
    on E: Exception do
    begin
      // UIA 콜백 예외는 COM 경계 밖(UIAutomationCore)으로 전파시키지 않고 여기서 흡수한다
      // (정당한 예외 삼킴 — stdcall 경계 방어). 원인 추적을 위해 로그는 남긴다.
      { 주의: 스택까지 남긴다. 여기서 삼킨 예외는 <b>다른 어디에도 나타나지 않으므로</b>
        (COM 경계 밖으로 내보내지 않는다) 이 한 줄이 유일한 단서다. 클래스명과 메시지만으로는
        「AV 가 난다」는 사실만 알 뿐 <b>어느 컨트롤인지 알 길이 없다</b>.
        <c>E.StackTrace</c> 는 크래시 리포터가 채우며, 미설치 앱에서는 빈 문자열이라
        클래스명·메시지만 남는다. }
      TLog.Instance.Error(SRes(@SUIAProviderCallbackException, [E.ClassName, E.Message, sLineBreak, E.StackTrace]), 'UIA');
      Result := False;
    end;
  end;
end;

{ 주의: <b>UIA 조회가 <u>창을 만들게 해서는 안 된다</u>.</b>
  부모가 없는 컨트롤에 <c>Handle</c>·<c>ClientToScreen</c> 을 물으면 VCL 이
  <c>CreateWnd</c> 로 들어가 <c>EInvalidOperation('has no parent window')</c> 를 던진다.
  <c>RunMain</c> 이 그것을 흡수하고 로그만 남기므로 <b>UIA 는 조용히 빈손</b>이 되고,
  로그에는 같은 예외가 수십 줄 쌓인다.

  주의: <b>드롭다운이 정확히 이 모양이다.</b> <c>TComboBox</c> 의 목록은
  <c>TListBox.Create(nil)</c> 로 태어나 <b>펼쳐질 때만</b> 팝업에 붙는다 —
  닫히면 다시 부모가 없다. 그런데 열려 있는 동안 만들어진 프로바이더를 UIA 가
  <b>닫힌 뒤에도</b> 쥐고 물어본다.
  (거르지 않으면 콤보에서 항목을 고를 때 호스트 24건 · 리더 6건이 쏟아진다 —
   콤보가 있는 <b>모든 SC 앱</b>에 해당한다.)

  주의: <b>「핸들이 없다」로 판정하지 않는다</b> — 아직 안 만들어졌을 뿐 부모가 있으면
  만들 수 있고, 그때는 만들어서 제 좌표를 내는 것이 맞다. 여기서 걸러야
  하는 것은 <b>만들 수가 없는</b> 것뿐이다. }
function UIACanRealizeWindow(AControl: TControl): Boolean;
begin
  Result := False;
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  { 주의: <b>부모 사슬 끝까지</b> 본다. 부모가 있어도 그 부모가 창 없이 떠 있으면(접힌 사이드바 판처럼
    떼어 둔 그릇) 핸들을 만들다 맨 위에서 같은 예외가 난다 — 바로 위 부모만 보면 그 경우를 놓친다.
    창을 이미 가졌거나 바깥 창(ParentWindow)에 붙은 조상이 있으면 그 아래는 만들 수 있다.
    그래픽 컨트롤은 부모의 창으로 좌표를 옮기므로 자기는 건너뛰고 부모부터 본다. }
  var LNode: TControl := AControl;
  if not (LNode is TWinControl) then
  begin
    LNode := LNode.Parent;
  end;

  while Assigned(LNode) do
  begin
    var LWin := LNode as TWinControl;
    if LWin.HandleAllocated or (LWin.ParentWindow <> 0) then
    begin
      Exit(True);
    end;

    if not Assigned(LWin.Parent) then
    begin
      // 맨 위다. 폼은 부모 없이 제 창을 만들 수 있고, 그 밖의 것은 만들 수 없다.
      Exit(LWin.InheritsFrom(TCustomWinForm));
    end;

    LNode := LWin.Parent;
  end;
end;


function UIARoleToControlTypeId(ARole: TUIARole): Integer;
begin
  case ARole of
    urButton:
      Result := UIA_ButtonControlTypeId;
    urEdit:
      Result := UIA_EditControlTypeId;
    urText:
      Result := UIA_TextControlTypeId;
    urCheckBox:
      Result := UIA_CheckBoxControlTypeId;
    urRadioButton:
      Result := UIA_RadioButtonControlTypeId;
    urComboBox:
      Result := UIA_ComboBoxControlTypeId;
    urList:
      Result := UIA_ListControlTypeId;
    urListItem:
      Result := UIA_ListItemControlTypeId;
    urDataGrid:
      Result := UIA_DataGridControlTypeId;
    urDataItem:
      Result := UIA_DataItemControlTypeId;
    urCell:
      Result := UIA_DataItemControlTypeId;
    urTree:
      Result := UIA_TreeControlTypeId;
    urTreeItem:
      Result := UIA_TreeItemControlTypeId;
    urTab:
      Result := UIA_TabControlTypeId;
    urTabItem:
      Result := UIA_TabItemControlTypeId;
    urSlider:
      Result := UIA_SliderControlTypeId;
    urProgressBar:
      Result := UIA_ProgressBarControlTypeId;
    urScrollBar:
      Result := UIA_ScrollBarControlTypeId;
    urGroup:
      Result := UIA_GroupControlTypeId;
    urCustom:
      Result := UIA_CustomControlTypeId;
    urDocument:
      Result := UIA_DocumentControlTypeId;
    urImage:
      Result := UIA_ImageControlTypeId;
    urTable:
      Result := UIA_TableControlTypeId;
    urCalendar:
      Result := UIA_CalendarControlTypeId;
    urToolBar:
      Result := UIA_ToolBarControlTypeId;
    urMenuBar:
      Result := UIA_MenuBarControlTypeId;
    urMenu:
      Result := UIA_MenuControlTypeId;
    urStatusBar:
      Result := UIA_StatusBarControlTypeId;
    urMenuItem:
      Result := UIA_MenuItemControlTypeId;
    urTitleBar:
      Result := UIA_TitleBarControlTypeId;
    urHeader:
      Result := UIA_HeaderControlTypeId;
    urHeaderItem:
      Result := UIA_HeaderItemControlTypeId;
    urSeparator:
      Result := UIA_SeparatorControlTypeId;
  else
    Result := UIA_PaneControlTypeId;
  end;
end;

function UIAEmitAll(ACount: Integer): Boolean;
begin
  Result := (ACount >= 0) and (ACount <= UIA_FULL_EMIT_LIMIT);
end;

function UIARoleIsDecorative(ARole: TUIARole): Boolean;
begin
  { 지금은 구분선 하나뿐이지만, 장식 판정을 <b>한 곳</b>에 두어 늘릴 때 흩어지지 않게 한다. }
  Result := ARole = urSeparator;
end;

function UIAReadValue(const AAcc: IAccessibleControl): string;
begin
  Result := '';
  if not Assigned(AAcc) then
  begin
    Exit;
  end;

  var LPatterns := AAcc.UIAPatterns;

  { 주의: upValue 를 가장 먼저 본다 — 글상자 계열이 가장 흔하고, Value 와 RangeValue 를 함께
    광고하는 칸(스핀에디트)도 여기서 제 값을 낸다. }
  if upValue in LPatterns then
  begin
    Exit(AAcc.UIAValue);
  end;

  if upToggle in LPatterns then
  begin
    if AAcc.UIAToggleState = utOn then
    begin
      Exit('true');
    end;

    Exit('false');
  end;

  if upSelection in LPatterns then
  begin
    for var LEl in AAcc.UIAElements do
    begin
      if LEl.Selected then
      begin
        Exit(LEl.Name);
      end;
    end;

    Exit('');
  end;

  if upSelectionItem in LPatterns then
  begin
    if AAcc.UIASelected then
    begin
      Exit('true');
    end;

    Exit('false');
  end;

  if upRangeValue in LPatterns then
  begin
    Exit(FloatToStr(AAcc.UIARange.Value));
  end;

  { 아무 패턴도 광고하지 않는 칸 — 종전처럼 값 세터를 읽어 본다. }
  Result := AAcc.UIAValue;
end;

{$REGION 'TUIAProvider'}
constructor TUIARootProvider.Create(AControl: TWinControl);
begin
  inherited Create;
  { 대상 보관은 파생 쪽 몫이다 — 컨트롤 루트와 폼 루트가 서로 다른 필드를 쓴다. }
end;

constructor TUIAProvider.Create(AControl: TWinControl);
begin
  inherited Create(AControl);
  FControl := AControl;
end;

function TUIAProvider.Acc(out AAcc: IAccessibleControl): Boolean;
begin
  Result := Supports(FControl, IAccessibleControl, AAcc);
end;

function TUIAProvider.ElementProviderFromPoint(x: Double; y: Double;
  out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 루트는 단일요소 → 좌표 히트테스트 대상 자식 없음.
  pRetVal := nil;
  Result := S_OK;
end;

function TUIAProvider.get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
var
  LRect: TRect;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRect := TRect.Empty;
  RunMain(
    procedure
    var
      LTopLeft: TPoint;
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if not UIACanRealizeWindow(FControl) then
      begin
        Exit;
      end;

      LTopLeft := FControl.ClientToScreen(Point(0, 0));
      LRect := TRect.Create(LTopLeft.X, LTopLeft.Y,
        LTopLeft.X + FControl.Width, LTopLeft.Y + FControl.Height);
    end);

  pRetVal.left := LRect.Left;
  pRetVal.top := LRect.Top;
  pRetVal.width := LRect.Width;
  pRetVal.height := LRect.Height;
  Result := S_OK;
end;

function TUIAProvider.GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 임베디드 프래그먼트 루트 없음 → null SAFEARRAY 포인터 슬롯.
  PPointer(@pRetVal)^ := nil;
  Result := S_OK;
end;

function TUIAProvider.GetFocus(out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := nil;
  Result := S_OK;
end;

function TUIAProvider.get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := Self;
  Result := S_OK;
end;

function TUIAProvider.get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
var
  LHost: IRawElementProviderSimple;
  LHandle: HWND;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LHandle := 0;
  RunMain(
    procedure
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if not UIACanRealizeWindow(FControl) then
      begin
        Exit;
      end;

      LHandle := FControl.Handle;
    end);

  LHost := nil;
  if LHandle <> 0 then
  begin
    // 기본 HWND 프로바이더 체인으로 폴백(호스트 프로바이더).
    UiaHostProviderFromHwnd(LHandle, LHost);
  end;

  pRetVal := LHost;
  Result := S_OK;
end;

function TUIAProvider.get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
var
  LReadOnly: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LReadOnly := True;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LReadOnly := LAcc.UIAReadOnly;
      end;
    end);

  pRetVal := LReadOnly;
  Result := S_OK;
end;

function TUIAProvider.GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
var
  LPatterns: TUIAPatterns;
  LHasAcc: Boolean;
  LHasScroll: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LPatterns := [];
  LHasAcc := False;
  LHasScroll := False;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LHasAcc := True;
        LPatterns := LAcc.UIAPatterns;
      end;

      LHasScroll := Supports(FControl, IAccessibleScroll);
    end);

  // Self 로부터의 인터페이스 캐스팅은 VCL 무관 → 클로저 밖에서 수행해도 안전.
  pRetVal := nil;
  if LHasAcc then
  begin
    case patternId of
      UIA_InvokePatternId:
        if upInvoke in LPatterns then
        begin
          pRetVal := Self as IInvokeProvider;
        end;
      UIA_ValuePatternId:
        if upValue in LPatterns then
        begin
          pRetVal := Self as IValueProvider;
        end;
      UIA_TogglePatternId:
        if upToggle in LPatterns then
        begin
          pRetVal := Self as IToggleProvider;
        end;
      UIA_GridPatternId:
        if upGrid in LPatterns then
        begin
          pRetVal := Self as IGridProvider;
        end;
      UIA_TablePatternId:
        { 머리글이 있는 격자 — Grid 를 광고하는 곳에서 함께. }
        if upGrid in LPatterns then
        begin
          pRetVal := Self as ITableProvider;
        end;
      UIA_ItemContainerPatternId:
        if upGrid in LPatterns then
        begin
          pRetVal := Self as IItemContainerProvider;
        end;
      UIA_SelectionPatternId:
        if upSelection in LPatterns then
        begin
          pRetVal := Self as ISelectionProvider;
        end;
      UIA_SelectionItemPatternId:
        if upSelectionItem in LPatterns then
        begin
          pRetVal := Self as ISelectionItemProvider;
        end;
      UIA_RangeValuePatternId:
        if upRangeValue in LPatterns then
        begin
          pRetVal := Self as IRangeValueProvider;
        end;
      UIA_ExpandCollapsePatternId:
        if upExpandCollapse in LPatterns then
        begin
          pRetVal := Self as IExpandCollapseProvider;
        end;
      UIA_ScrollPatternId:
        // upScroll 광고 + IAccessibleScroll 구현이 둘 다 있을 때만 부착(죽은 패턴 방지).
        if (upScroll in LPatterns) and LHasScroll then
        begin
          pRetVal := Self as IScrollProvider;
        end;
    end;
  end;

  Result := S_OK;
end;

function TUIAProvider.GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
var
  LValue: OleVariant;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LValue := Unassigned;
  RunMain(
    procedure
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      case propertyId of
        UIA_NamePropertyId:
          LValue := RootName;
        UIA_IsRequiredForFormPropertyId:
          { 입력의 Required. 라벨의 Required 는 별표를 그리라는 뜻일 뿐이다. }
          if RootRole <> urText then
          begin
            var LInfo := GetPropInfo(FControl, 'Required');
            LValue := Assigned(LInfo) and (LInfo^.PropType^.Kind = tkBool) and (GetOrdProp(FControl, LInfo) <> 0);
          end;
        UIA_HelpTextPropertyId:
          { 주의: 툴팁의 제자리는 Name 이 아니라 HelpText 다. 지금까지 힌트는 오직 Name 으로만
            소비돼(RootName 폴백) '이름이 곧 툴팁'이 되어 있었다 — 이름은 짧은 라벨,
            HelpText 는 보충 설명이라는 UIA 구분이 무너진 상태였다.
            힌트는 HTML 일 수 있으므로 여기서도 태그를 걷는다. }
          LValue := PlainText(TControl(FControl).Hint);
        UIA_AutomationIdPropertyId:
          LValue := RootAutomationId;
        UIA_AccessKeyPropertyId:
          begin
            var LKey: IUIAAccessKey;
            if Supports(FControl, IUIAAccessKey, LKey) then
            begin
              LValue := LKey.UIAAccessKey;
            end;
          end;
        UIA_ControlTypePropertyId:
          LValue := UIARoleToControlTypeId(RootRole);
        UIA_IsEnabledPropertyId:
          LValue := FControl.Enabled;
        UIA_HasKeyboardFocusPropertyId:
          LValue := FControl.Focused;
        UIA_IsKeyboardFocusablePropertyId:
          // 주의: UIA 는 IsKeyboardFocusable=True 인 요소에만 SetFocus 를 허용한다 — 미보고하면
          // 클라이언트가 "대상 요소가 포커스를 받을 수 없습니다"로 거부한다(에디트에 포커스를
          // 주고 타이핑하는 가장 흔한 자동화 시나리오가 막힌다).
          // TabStop 을 함께 보는 이유: 패널·그룹박스 같은 컨테이너도 CanFocus 는 True 라
          // CanFocus 만으로는 포커스 대상이 아닌 것까지 광고하게 된다.
          LValue := FControl.CanFocus and TTabStopAccess(FControl).TabStop;
        { 주의: 순수 장식(구분선 등)은 훑기에서 뺀다 — 의미 없는 것을 읽어 주면 정작
          중요한 것이 묻히고, 에이전트는 후보가 늘어 잘못 고른다. }
        UIA_IsControlElementPropertyId:
          LValue := not UIARoleIsDecorative(RootRole);
        UIA_IsContentElementPropertyId:
          LValue := not UIARoleIsDecorative(RootRole);
      end;
    end);

  pRetVal := LValue;
  Result := S_OK;
end;

function TUIAProvider.get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  { 주의: UseComThreading 를 빼지 마라 — 이 한 비트가 크로스 프로세스 호출을 <b>메인 스레드로</b>
    모아 준다. 빼면 UIA 가 COM RPC 워커 스레드에서 곧바로 부르는데, 우리 프로바이더는 거기서
    문자열·클로저 캡처 레코드를 델파이 힙에 할당한다. 그 스레드는 BeginThread 를 거치지 않아
    IsMultiThread 가 꺼져 있고, 그러면 FastMM 이 잠금을 건너뛰어 힙이 깨진다(System.Service 의
    IsMultiThread 주석 참조). 컴파일도 게이트도 잡지 못하고, 증상은 원인에서 멀리 떨어져 나온다.
    같은 등록 방식에서 이 비트만 빼면 다른 프로세스의 조회 64회 중 <b>37회를 워커 스레드로</b>
    받는다. 비트가 있으면 0회다.
    파생·새 프래그먼트 프로바이더도 마찬가지다(TUIAFragment 의 같은 메서드 참조). }
  pRetVal := ProviderOptions_ServerSideProvider or ProviderOptions_UseComThreading;
  Result := S_OK;
end;

function TUIAProvider.GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 런타임 Id 는 호스트 프로바이더가 제공 → null SAFEARRAY 포인터 슬롯.
  PPointer(@pRetVal)^ := nil;
  Result := S_OK;
end;

function TUIAProvider.Control: TWinControl;
begin
  Result := FControl;
end;

procedure TUIAProvider.Invalidate;
begin
  FControl := nil;
end;

{ 주의: UIA 의 Invoke·Toggle 은 바로 돌아와야 한다. 호출은 주 스레드에서 COM 요청 안으로 들어오므로(UseComThreading),
  OnClick 이 모달 창을 열면 그 창이 닫힐 때까지 요청이 끝나지 않고 이 프로그램으로 오는 다른 UIA 요청도 모두 멈춘다.
  그래서 요청이 끝난 뒤의 메시지에서 실행한다 — 다음 UIA 요청보다는 먼저 돈다. }
procedure TUIAProvider.RunLater(AProc: TThreadProcedure);
var
  LKeep: IRawElementProviderSimple;
begin
  LKeep := Self;   // 요청이 끝나면 클라이언트가 이 공급자를 놓을 수 있다
  TThread.ForceQueue(nil,
    procedure
    begin
      RunMain(AProc);
      LKeep := nil;
    end);
end;

function TUIAProvider.Invoke: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RunLater(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAInvoke;
      end;
    end);

  Result := S_OK;
end;

function TUIAProvider.Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
var
  LElements: TUIAElements;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 루트는 부모/형제 없음. 복합(셀 스냅샷 존재)이면 FirstChild/LastChild 를 최상위 요소로.
  // 최상위 = ParentId < 0 인 요소. 플랫 컨트롤(그리드·리스트·탭 등)은 모든 요소가 ParentId=-1
  // 이라 곧 첫/마지막 배열 원소가 되어 기존 동작과 동일하다(무회귀). 트리는 루트 노드만 -1 이므로
  // 첫/마지막 루트 노드가 선택된다.
  pRetVal := nil;
  case direction of
    NavigateDirection_FirstChild:
      begin
        LElements := SnapshotElements;
        for var I := 0 to High(LElements) do
        begin
          if LElements[I].ParentId < 0 then
          begin
            pRetVal := TUIAFragment.Create(Self, LElements[I]) as IRawElementProviderFragment;
            Break;
          end;
        end;
      end;
    NavigateDirection_LastChild:
      begin
        LElements := SnapshotElements;
        for var I := High(LElements) downto 0 do
        begin
          if LElements[I].ParentId < 0 then
          begin
            pRetVal := TUIAFragment.Create(Self, LElements[I]) as IRawElementProviderFragment;
            Break;
          end;
        end;
      end;
  end;

  Result := S_OK;
end;

/// <summary>
///   UIA AutomationId — 컨트롤이 <see cref="IUIAAutomationId"/> 로 지정한 값을 우선하고,
///   없거나 비었으면 컴포넌트 <c>Name</c>(예: <c>btnSave</c>)으로 폴백한다. 이 폴백 덕분에
///   기존 폼들은 아무 수정 없이도 안정적인 automationId 셀렉터를 갖는다(캡션·언어 변경에
///   흔들리는 Name 속성보다 견고).
/// </summary>
function TUIAProvider.RootAutomationId: string;
var
  LAid: IUIAAutomationId;
begin
  Result := '';

  if Supports(FControl, IUIAAutomationId, LAid) then
  begin
    Result := LAid.UIAAutomationId;
  end;

  if Result = '' then
  begin
    Result := FControl.Name;
  end;
end;

function UIALabelNameOf(AControl: TControl): string;
begin
  Result := '';
  if not Assigned(AControl) or not Assigned(AControl.Parent) then
  begin
    Exit;
  end;

  var LParent := AControl.Parent;
  var LHost: IUIALabelHost;
  if Supports(LParent, IUIALabelHost, LHost) then
  begin
    Exit(LHost.UIALabelOf(AControl));
  end;

  for var I := 0 to LParent.ControlCount - 1 do
  begin
    var LLabel: IUIALabelFor;
    if not Supports(LParent.Controls[I], IUIALabelFor, LLabel) then
    begin
      Continue;
    end;

    if LLabel.UIALabelTarget <> AControl then
    begin
      Continue;
    end;

    Result := LLabel.UIALabelText;
    if Result <> '' then
    begin
      Exit;
    end;
  end;
end;

function TUIAProvider.RootName: string;
var
  LAcc: IAccessibleControl;
begin
  { 칸 안의 입력은 칸이 이름을 짓는다 — 힌트는 그 이름의 일부거나 HelpText 다. }
  var LHost: IUIALabelHost;
  if Assigned(FControl.Parent) and Supports(FControl.Parent, IUIALabelHost, LHost) then
  begin
    Result := LHost.UIALabelOf(FControl);
    if Result <> '' then
    begin
      Exit(PlainText(Result));
    end;
  end;

  var LSelf := '';
  if Acc(LAcc) then
  begin
    LSelf := PlainText(LAcc.UIAName);
  end;

  { 주의: <b>컨트롤이 <u>컴포넌트 이름</u>을 돌려준 것은 「이름이 없다」는 뜻이다.</b>
    캡션 없는 칸(콤보·글상자·슬라이더)의 <c>UIAName</c> 은 대개 <c>Hint</c> → <c>Name</c> 으로
    물러선다 — 그 값을 이름으로 받아들이면 「에프 씨엠비 디바이스」를 읽게 되고,
    <b>형제 라벨을 볼 기회조차 사라진다</b>. 그래서 여기서 한 번 걸러 낸다. }
  if (LSelf <> '') and not SameText(LSelf, FControl.Name) then
  begin
    Exit(LSelf);
  end;

  Result := UIALabelNameOf(FControl);
  if Result <> '' then
  begin
    Exit(PlainText(Result));
  end;

  { 주의: <b>컴포넌트 이름으로 물러서지 않는다.</b> <c>FPages</c>·<c>FCmbDevice</c> 같은
    델파이 식별자는 <b>사람에게 읽어 줄 이름이 아니다</b> — 스크린리더가 「에프 페이지스,
    탭」이라고 읽느니 <b>이름 없이</b> 두는 편이 낫다. 그러면 클라이언트가 컨트롤 종류
    (「탭」)로 말해 주고, 그것이 정직하다.
    주의: <b>자동화는 <c>AutomationId</c> 로 찾는다</b> — 거기에는 컴포넌트 이름이 그대로
    들어간다(<c>RootAutomationId</c>). 이름과 식별자는 다른 것이고, 섞으면 둘 다 나빠진다.
    주의: 이름을 주고 싶으면 라벨을 <c>FocusControl</c> 로 잇는다(<c>IUIALabelFor</c>). }
  Result := TControl(FControl).Hint;

  { 주의: 이름은 <b>평문</b>이어야 한다. 힌트는 THintWindow 가 HTML 로 렌더할 수 있어
    <c>&lt;b&gt;</c>·<c>&lt;kbd&gt;</c>·<c>&lt;br&gt;</c> 가 들어 있을 수 있는데, 그대로
    넘기면 화면 리더가 태그까지 읽는다.
    주의: 여기서 한 번 걷으면 <b>모든 컨트롤</b>이 덮인다 — 컨트롤마다 걷게 하면 빠뜨린 곳이
    생기고, 접근성 전용 프로퍼티를 새로 두면 라이브러리 관례(이름 = Hint)와 어긋난다. }
  Result := PlainText(Result);
end;

function TUIAProvider.RootRole: TUIARole;
var
  LAcc: IAccessibleControl;
begin
  if Acc(LAcc) then
  begin
    Exit(LAcc.UIARole);
  end;

  Result := urPane;
end;

/// <summary>
///   컨트롤에 키보드 포커스를 준다(IRawElementProviderFragment.SetFocus).
/// </summary>
/// <remarks>
///   종전에는 S_OK 만 돌려주는 no-op 이었다 — 클라이언트는 성공했다고 믿는데 포커스는
///   그대로여서, 뒤이은 키 입력이 엉뚱한 컨트롤로 갔다. 거짓 성공 대신 실제로 옮기고,
///   옮길 수 없으면 실패를 정직하게 보고한다.
/// </remarks>
function TUIAProvider.SetFocus: HRESULT; stdcall;
var
  LFocused: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LFocused := False;
  RunMain(
    procedure
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if not FControl.CanFocus then
      begin
        Exit;
      end;

      FControl.SetFocus;
      LFocused := FControl.Focused;
    end);

  if not LFocused then
  begin
    Exit(HRESULT(UIA_E_INVALIDOPERATION));
  end;

  Result := S_OK;
end;

function TUIAProvider.SetValue(val: PChar): HRESULT; stdcall;
var
  LValue: string;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LValue := val;
  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIASetValue(LValue);
      end;
    end) then
  begin
    // UIASetValue 파싱 등에서 예외 발생 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.Toggle: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RunLater(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAToggle;
      end;
    end);

  Result := S_OK;
end;

function TUIAProvider.get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
var
  LState: TUIAToggle;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LState := utOff;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LState := LAcc.UIAToggleState;
      end;
    end);

  case LState of
    utOn:
      pRetVal := ToggleState_On;
    utIndeterminate:
      pRetVal := ToggleState_Indeterminate;
  else
    pRetVal := ToggleState_Off;
  end;

  Result := S_OK;
end;

function TUIAProvider.get_Value(out pRetVal: PChar): HRESULT; stdcall;
var
  LValue: string;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LValue := '';
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LValue := LAcc.UIAValue;
      end;
    end);

  pRetVal := SysAllocString(PWideChar(LValue));
  Result := S_OK;
end;

function TUIAProvider.SetValue(val: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIARangeSetValue(val);
      end;
    end) then
  begin
    // UIARangeSetValue 콜백 예외 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.get_Value(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.Value;
  Result := S_OK;
end;

function TUIAProvider.get_Maximum(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.Max;
  Result := S_OK;
end;

function TUIAProvider.get_Minimum(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.Min;
  Result := S_OK;
end;

function TUIAProvider.get_LargeChange(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.LargeChange;
  Result := S_OK;
end;

function TUIAProvider.get_SmallChange(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.SmallChange;
  Result := S_OK;
end;

function TUIAProvider.ParentFragment: IRawElementProviderFragment;
begin
  Result := nil;
  if FControl <> nil then
  begin
    // Vcl.Automation speaks the Win32 binding's interfaces, this unit Vcl.UIAutomation's - the same COM interfaces
    var Element: TAutomationFragment := AutomationFragment(FControl);
    if Assigned(Element) then
      Supports(Element, IRawElementProviderFragment, Result);
  end;
  if Result = nil then
    Result := Self as IRawElementProviderFragment;
end;

function TUIAProvider.FirstChildControl: IRawElementProviderFragment;
begin
  Result := nil;
  if FControl <> nil then
  begin
    var Element: TAutomationFragment := AutomationFirstChild(FControl);
    if Assigned(Element) then
      Supports(Element, IRawElementProviderFragment, Result);
  end;
end;

function TUIAProvider.IsControlValid: Boolean;
begin
  // 포인터 nil 검사만 수행 — Invalidate 의 단일 대입과 원자적이라 스레드 무관하게 안전.
  Result := FControl <> nil;
end;

const
  // 요소 스냅숏을 다시 쓰는 시한(밀리초). 한 번의 훑기(형제 순회)가 이어지는 동안만 살아 있으면 된다.
  SNAPSHOT_CACHE_MS = 50;

function TUIAProvider.SnapshotElements: TUIAElements;
var
  LResult: TUIAElements;
begin
  LResult := nil;
  if FControl = nil then
  begin
    Exit(nil);
  end;

  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      { 주의: 스냅숏을 <b>잠깐 캐시한다</b>. 형제로 한 칸 옮길 때마다 컨트롤 전체를 다시 훑으면, 요소가 n 개인
        컨트롤을 끝까지 걷는 데 n 번의 전체 훑기가 든다(요소 781개 그리드에서 2초).
        주의: 오래 쥐지 않는다 — 화면이 바뀌었는데 옛 요소를 돌려주면 자동화가 없는 것을 누르려 한다.
          접근성 동작과 이벤트는 캐시를 곧바로 버리고(MarkSnapshotStale), 그 밖의 변화는 이 짧은 시한이 덮는다. }
      var LNow := GetTickCount64;
      if AtomicExchange(FSnapshotStale, 0) <> 0 then
      begin
        FSnapshotValid := False;
      end;

      if FSnapshotValid and (LNow - FSnapshotTick <= SNAPSHOT_CACHE_MS) then
      begin
        LResult := FSnapshot;
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LResult := LAcc.UIAElements;
      end;

      AppendGraphicChildren(LResult);

      FSnapshot := LResult;
      FSnapshotTick := LNow;
      FSnapshotValid := True;
    end);

  Result := LResult;
end;

procedure TUIAProvider.MarkSnapshotStale;
begin
  AtomicExchange(FSnapshotStale, 1);
end;

/// <summary>
///   HWND 가 없는 자식 컨트롤(그래픽 컨트롤 — 라벨 등)을 요소 스냅샷 뒤에 덧붙인다.
/// </summary>
/// <remarks>
///   <para><b>왜 필요한가.</b> UIA 는 HWND 를 가진 컨트롤만 스스로 발견한다. 그래픽 컨트롤은 부모의
///   서피스에 직접 그리므로 창이 없고, 따라서 접근성 트리에서 통째로 사라진다. 그렇다고 창을 주면
///   부모 픽셀이 비치는 <b>진짜 투명</b>을 잃는다(창은 자기 클라이언트 영역을 소유하므로, 부모의
///   그라디언트·이미지 배경을 단색 하나로만 흉내낼 수 있다). 그래서 그리드 셀과 같은 길을 쓴다 —
///   창 없이 <b>부모의 프래그먼트</b>로 노출한다.</para>
///
///   <para><b>타입이 아니라 창 유무로 판별하는 이유.</b> 이 유닛은 <c>Vcl.Controls</c> 를 uses 할 수 없다
///   (그쪽이 <c>IAccessibleControl</c> 을 쓰므로 순환). 그래서 <c>TGraphicControl</c> 을 직접 참조하지
///   않고 <c>not (… is TWinControl)</c> 로 판별하는데, 이는 우회가 아니라 오히려 정확한 정의다 —
///   "OS 가 스스로 발견하지 못하는 자식"이 바로 우리가 채워야 할 대상이기 때문이다.</para>
///
///   <para><b>패턴을 붙이지 않는 이유.</b> 프래그먼트의 조작은 <c>UIAElementInvoke(AId)</c> 처럼
///   Id 로 <b>부모 컨트롤</b>에 위임되는데, 부모는 이 Id 를 모른다(자식이 소유한 요소가 아니다).
///   위임 경로 없이 패턴만 광고하면 죽은 패턴이 되므로 <c>Patterns</c> 를 비워 둔다. 라벨은 조작
///   대상이 아니라 <b>읽히는</b> 요소라 Name/Value 만으로 충분하다. 조작 가능한 그래픽 컨트롤이
///   생기면 그때 Id 라우팅을 추가한다.</para>
/// </remarks>
procedure TUIAProvider.AppendGraphicChildren(var AElements: TUIAElements);
var
  LAcc: IAccessibleControl;
  LAid: IUIAAutomationId;
begin
  if FControl = nil then
  begin
    Exit;
  end;

  { 자식 좌표를 스크린으로 옮기려면 이 컨트롤의 창이 필요하다 — 위 헬퍼 주석 참조. }
  if not UIACanRealizeWindow(FControl) then
  begin
    Exit;
  end;

  for var I := 0 to FControl.ControlCount - 1 do
  begin
    var LChild := FControl.Controls[I];

    // HWND 가 있으면 UIA 가 알아서 찾는다 — 중복 노출 금지.
    if LChild is TWinControl then
    begin
      Continue;
    end;

    if not LChild.Visible then
    begin
      Continue;
    end;

    if not Supports(LChild, IAccessibleControl, LAcc) then
    begin
      Continue;
    end;

    var LElement := Default(TUIAElement);
    LElement.Id := UIA_GRAPHIC_CHILD_ID_BASE + I;
    LElement.Role := LAcc.UIARole;
    LElement.Name := LAcc.UIAName;
    LElement.Value := LAcc.UIAValue;
    LElement.Enabled := LAcc.UIAEnabled;   // 제로필 False 가 "비활성 오보고"가 되므로 반드시 명시.
    LElement.Patterns := [];               // 위 remarks 참조 — 위임 경로가 없어 패턴을 광고하지 않는다.
    LElement.Level := -1;
    LElement.ParentId := -1;               // 컨트롤의 직계 자식(최상위 프래그먼트).

    LElement.AutomationId := '';
    if Supports(LChild, IUIAAutomationId, LAid) then
    begin
      LElement.AutomationId := LAid.UIAAutomationId;
    end;

    if LElement.AutomationId = '' then
    begin
      LElement.AutomationId := LChild.Name;   // 컴포넌트 Name 폴백(루트 프로바이더와 동일 규칙).
    end;

    // 프래그먼트 Bounds 는 스크린 좌표 규약(get_BoundingRectangle 참조).
    var LTopLeft := FControl.ClientToScreen(LChild.BoundsRect.TopLeft);
    var LBotRight := FControl.ClientToScreen(LChild.BoundsRect.BottomRight);
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

    AElements := AElements + [LElement];
  end;
end;

procedure TUIAProvider.SelectElement(const AId: Integer);
begin
  if FControl = nil then
  begin
    Exit;
  end;

  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAElementSelect(AId);
      end;
    end);
end;

procedure TUIAProvider.InvokeElement(const AId: Integer);
begin
  if FControl = nil then
  begin
    Exit;
  end;

  RunLater(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAElementInvoke(AId);
      end;
    end);
end;

procedure TUIAProvider.ExpandElement(const AId: Integer; AExpand: Boolean);
begin
  if FControl = nil then
  begin
    Exit;
  end;

  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAElementExpand(AId, AExpand);
      end;
    end);
end;

procedure TUIAProvider.ToggleElement(const AId: Integer);
begin
  if FControl = nil then
  begin
    Exit;
  end;

  RunLater(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAElementToggle(AId);
      end;
    end);
end;

function TUIAProvider.SetElementValue(const AId: Integer; const AValue: string): Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  if not RunMain(
    procedure
    var
      LEdit: IAccessibleEditable;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleEditable, LEdit) then
      begin
        LSupported := True;
        MarkSnapshotStale;
        LEdit.UIAElementSetValue(AId, AValue);
      end;
    end) then
  begin
    // 커밋 경로(OnSetCellText 등 사용자 코드)에서 예외 → RunMain 이 흡수. 호출측에는 실패로 보고.
    Exit(False);
  end;

  Result := LSupported;
end;

function TUIAProvider.ScrollElementIntoView(const AId: Integer): Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  if not RunMain(
    procedure
    var
      LScroll: IAccessibleScroll;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleScroll, LScroll) then
      begin
        LSupported := True;
        MarkSnapshotStale;
        LScroll.UIAElementScrollIntoView(AId);
      end;
    end) then
  begin
    Exit(False);
  end;

  Result := LSupported;
end;

function TUIAProvider.SupportsFocus: Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  RunMain(
    procedure
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      LSupported := Supports(FControl, IAccessibleFocus);
    end);

  Result := LSupported;
end;

function TUIAProvider.SupportsScroll: Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  RunMain(
    procedure
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      LSupported := Supports(FControl, IAccessibleScroll);
    end);

  Result := LSupported;
end;

function TUIAProvider.FocusElement(const AId: Integer): Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  if not RunMain(
    procedure
    var
      LFocus: IAccessibleFocus;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleFocus, LFocus) then
      begin
        LSupported := True;
        MarkSnapshotStale;
        LFocus.UIAElementSetFocus(AId);
      end;
    end) then
  begin
    Exit(False);
  end;

  Result := LSupported;
end;

function TUIAProvider.AddElementToSelection(const AId: Integer): TUIASelectResult;
var
  LResult: TUIASelectResult;
begin
  if FControl = nil then
  begin
    Exit(usrNotSupported);
  end;

  LResult := usrNotSupported;
  if not RunMain(
    procedure
    var
      LSel: IAccessibleSelectionEdit;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleSelectionEdit, LSel) then
      begin
        MarkSnapshotStale;
        if LSel.UIAElementAddToSelection(AId) then
        begin
          LResult := usrOk;
        end
        else
        begin
          LResult := usrFailed;
        end;
      end;
    end) then
  begin
    Exit(usrFailed);
  end;

  Result := LResult;
end;

function TUIAProvider.RemoveElementFromSelection(const AId: Integer): TUIASelectResult;
var
  LResult: TUIASelectResult;
begin
  if FControl = nil then
  begin
    Exit(usrNotSupported);
  end;

  LResult := usrNotSupported;
  if not RunMain(
    procedure
    var
      LSel: IAccessibleSelectionEdit;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleSelectionEdit, LSel) then
      begin
        MarkSnapshotStale;
        if LSel.UIAElementRemoveFromSelection(AId) then
        begin
          LResult := usrOk;
        end
        else
        begin
          LResult := usrFailed;
        end;
      end;
    end) then
  begin
    Exit(usrFailed);
  end;

  Result := LResult;
end;

function TUIAProvider.Scroll(horizontalAmount: ScrollAmount; verticalAmount: ScrollAmount): HRESULT; stdcall;
var
  LHorz: TUIAScrollAmount;
  LVert: TUIAScrollAmount;

  function MapAmount(AAmount: ScrollAmount): TUIAScrollAmount;
  begin
    case AAmount of
      ScrollAmount_LargeDecrement:
        Result := saLargeDecrement;
      ScrollAmount_SmallDecrement:
        Result := saSmallDecrement;
      ScrollAmount_LargeIncrement:
        Result := saLargeIncrement;
      ScrollAmount_SmallIncrement:
        Result := saSmallIncrement;
    else
      Result := saNoAmount;
    end;
  end;

begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LHorz := MapAmount(horizontalAmount);
  LVert := MapAmount(verticalAmount);
  if not RunMain(
    procedure
    var
      LScroll: IAccessibleScroll;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleScroll, LScroll) then
      begin
        LScroll.UIAScroll(LHorz, LVert);
      end;
    end) then
  begin
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.SetScrollPercent(horizontalPercent: Double; verticalPercent: Double): HRESULT; stdcall;
var
  LHorz: Double;
  LVert: Double;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 음수(UIA_ScrollPatternNoScroll)는 "해당 축 변경 없음" — 컨트롤 구현이 그대로 판별한다.
  LHorz := horizontalPercent;
  LVert := verticalPercent;
  if not RunMain(
    procedure
    var
      LScroll: IAccessibleScroll;
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleScroll, LScroll) then
      begin
        LScroll.UIAScrollToPercent(LHorz, LVert);
      end;
    end) then
  begin
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.ScrollInfo: TUIAScrollInfo;
var
  LInfo: TUIAScrollInfo;
begin
  LInfo := Default(TUIAScrollInfo);
  LInfo.HorizontalScrollPercent := UIA_ScrollPatternNoScroll;
  LInfo.VerticalScrollPercent := UIA_ScrollPatternNoScroll;
  LInfo.HorizontalViewSize := 100;
  LInfo.VerticalViewSize := 100;

  if FControl = nil then
  begin
    Exit(LInfo);
  end;

  RunMain(
    procedure
    var
      LScroll: IAccessibleScroll;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleScroll, LScroll) then
      begin
        LInfo := LScroll.UIAScrollInfo;
      end;
    end);

  Result := LInfo;
end;

function TUIAProvider.get_HorizontalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.HorizontalScrollPercent;
  Result := S_OK;
end;

function TUIAProvider.get_VerticalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.VerticalScrollPercent;
  Result := S_OK;
end;

function TUIAProvider.get_HorizontalViewSize(out pRetVal: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.HorizontalViewSize;
  Result := S_OK;
end;

function TUIAProvider.get_VerticalViewSize(out pRetVal: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.VerticalViewSize;
  Result := S_OK;
end;

function TUIAProvider.get_HorizontallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.HorizontallyScrollable;
  Result := S_OK;
end;

function TUIAProvider.get_VerticallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.VerticallyScrollable;
  Result := S_OK;
end;

function TUIAProvider.GridCounts(out ARowCount, AColCount: Integer): Boolean;
var
  LRows: Integer;
  LCols: Integer;
  LOk: Boolean;
begin
  ARowCount := 0;
  AColCount := 0;
  if FControl = nil then
  begin
    Exit(False);
  end;

  LRows := 0;
  LCols := 0;
  LOk := False;
  RunMain(
    procedure
    var
      LGrid: IAccessibleGrid;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleGrid, LGrid) then
      begin
        LRows := LGrid.UIAGridRowCount;
        LCols := LGrid.UIAGridColumnCount;
        LOk := True;
      end;
    end);

  ARowCount := LRows;
  AColCount := LCols;
  Result := LOk;
end;

function TUIAProvider.GetItem(row: Integer; column: Integer; out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
var
  LElements: TUIAElements;

  function FindFragment: Boolean;
  begin
    Result := False;
    LElements := SnapshotElements;
    for var I := 0 to High(LElements) do
    begin
      if (LElements[I].Row = row) and (LElements[I].Col = column) then
      begin
        pRetVal := TUIAFragment.Create(Self, LElements[I]) as IRawElementProviderSimple;
        Exit(True);
      end;
    end;
  end;

var
  LRowCount: Integer;
  LColCount: Integer;
  LTargetRow: Integer;
  LTargetCol: Integer;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := nil;
  if FindFragment then
  begin
    Exit(S_OK);
  end;

  // 스냅샷은 가시 요소만 담으므로 화면 밖 셀은 여기서 발견되지 않는다. 그리드가
  // IAccessibleGrid 를 구현하면 대상 셀을 화면으로 스크롤(실체화)한 뒤 재조회한다 —
  // 이것이 없으면 스크립트가 화면 밖 행에 영영 접근할 수 없다(가상화 그리드의 표준 동작).
  if not GridCounts(LRowCount, LColCount) then
  begin
    Exit(S_OK);
  end;

  if (row < 0) or (row >= LRowCount) or (column < 0) or (column >= LColCount) then
  begin
    Exit(S_OK);
  end;

  LTargetRow := row;
  LTargetCol := column;
  RunMain(
    procedure
    var
      LGrid: IAccessibleGrid;
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleGrid, LGrid) then
      begin
        LGrid.UIAGridScrollCellIntoView(LTargetRow, LTargetCol);
      end;
    end);

  FindFragment;
  Result := S_OK;
end;

function TUIAProvider.get_RowCount(out pRetVal: Integer): HRESULT; stdcall;
var
  LElements: TUIAElements;
  LMax: Integer;
  LRowCount: Integer;
  LColCount: Integer;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 컨트롤이 총 행수를 보고하면 그 값을 쓴다(스냅샷 max 는 가시 범위라 스크롤 위치에 따라 변한다).
  if GridCounts(LRowCount, LColCount) then
  begin
    pRetVal := LRowCount;
    Exit(S_OK);
  end;

  LElements := SnapshotElements;
  LMax := -1;
  for var I := 0 to High(LElements) do
  begin
    if LElements[I].Row > LMax then
    begin
      LMax := LElements[I].Row;
    end;
  end;

  pRetVal := LMax + 1;
  Result := S_OK;
end;

function TUIAProvider.get_ColumnCount(out pRetVal: Integer): HRESULT; stdcall;
var
  LElements: TUIAElements;
  LMax: Integer;
  LRowCount: Integer;
  LColCount: Integer;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if GridCounts(LRowCount, LColCount) then
  begin
    pRetVal := LColCount;
    Exit(S_OK);
  end;

  LElements := SnapshotElements;
  LMax := -1;
  for var I := 0 to High(LElements) do
  begin
    if LElements[I].Col > LMax then
    begin
      LMax := LElements[I].Col;
    end;
  end;

  pRetVal := LMax + 1;
  Result := S_OK;
end;

function TUIAProvider.GetSelection(out pRetVal: SAFEARRAY): HRESULT; stdcall;
var
  LElements: TUIAElements;
  LArray: PSafeArray;
  LIndex: Longint;
  LCount: Integer;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 기본값(빈 선택)으로 out 슬롯 초기화.
  PPointer(@pRetVal)^ := nil;

  { 주의: 스냅샷은 화면에 걸친 요소만 담는다(관례) — 그것만 훑으면 스크롤 밖의 선택이 빠진다.
    컨트롤이 IAccessibleSelectionState 를 구현하면 뷰포트와 무관한 목록을 받아 쓴다.
    미구현이면 종전대로 스냅샷을 훑는다(무회귀). }
  var LSelState: IAccessibleSelectionState;
  if Supports(FControl, IAccessibleSelectionState, LSelState) then
  begin
    LElements := LSelState.UIASelectedElements;
    for var I := 0 to High(LElements) do
    begin
      { 컨트롤이 Selected 를 안 채웠어도 "선택된 것들"로 받았으므로 그렇게 다룬다. }
      LElements[I].Selected := True;
    end;
  end
  else
  begin
    LElements := SnapshotElements;
  end;

  LCount := 0;
  for var I := 0 to High(LElements) do
  begin
    if LElements[I].Selected then
    begin
      Inc(LCount);
    end;
  end;

  // VT_UNKNOWN 벡터(선택된 요소의 프래그먼트). 빈 선택도 0-길이 배열로 반환.
  LArray := SafeArrayCreateVector(VT_UNKNOWN, 0, LCount);
  if LArray = nil then
  begin
    Exit(E_OUTOFMEMORY);
  end;

  LIndex := 0;
  for var I := 0 to High(LElements) do
  begin
    if not LElements[I].Selected then
    begin
      Continue;
    end;

    // 프래그먼트 인터페이스를 SAFEARRAY 에 저장한다. VT_UNKNOWN 요소는 **인터페이스 포인터 값 자체**를
    // pv 로 넘겨야 한다(SafeArrayPutIntfElement 주석의 함정 참조). 배열이 AddRef 로 소유권을 잡고, 지역
    // 인터페이스 변수는 스코프를 벗어나며 Release 되어 참조는 정확히 1(배열 소유)로 남는다.
    var LFrag: IRawElementProviderSimple := TUIAFragment.Create(Self, LElements[I]) as IRawElementProviderSimple;
    SafeArrayPutIntfElement(LArray, LIndex, Pointer(LFrag));
    Inc(LIndex);
  end;

  PPointer(@pRetVal)^ := LArray;
  Result := S_OK;
end;

function TUIAProvider.FragmentArray(const AElements: TUIAElements; const AWhere: TFunc<TUIAElement, Boolean>;
  out pRetVal: SAFEARRAY): HRESULT;
var
  LArray: PSafeArray;
  LIndex: Longint;
begin
  PPointer(@pRetVal)^ := nil;
  var LCount := 0;
  for var I := 0 to High(AElements) do
    if AWhere(AElements[I]) then
      Inc(LCount);
  LArray := SafeArrayCreateVector(VT_UNKNOWN, 0, LCount);
  if LArray = nil then
    Exit(E_OUTOFMEMORY);
  LIndex := 0;
  for var I := 0 to High(AElements) do
    if AWhere(AElements[I]) then
    begin
      { VT_UNKNOWN 은 인터페이스 포인터 값 자체를 넘긴다 — GetSelection 의 주석과 같다. }
      var LFrag: IRawElementProviderSimple := TUIAFragment.Create(Self, AElements[I]) as IRawElementProviderSimple;
      SafeArrayPutIntfElement(LArray, LIndex, Pointer(LFrag));
      Inc(LIndex);
    end;
  PPointer(@pRetVal)^ := LArray;
  Result := S_OK;
end;

function TUIAProvider.FindItemByProperty(pStartAfter: IRawElementProviderSimple; propertyId: UIA_PROPERTY_ID;
  value: OleVariant; out pFound: IRawElementProviderSimple): HRESULT; stdcall;
var
  LAfterId: OleVariant;
begin
  pFound := nil;
  if FControl = nil then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  var LElements := SnapshotElements;

  { 1) 그리드 셀 AutomationId(<그리드>.r<행>.<열 키>) — 열 키는 머리글 AutomationId 에서 열 번호로 바꾸고 GetItem 이
       화면 밖 행을 실체화한다. }
  if (propertyId = UIA_AutomationIdPropertyId) and (pStartAfter = nil) then
  begin
    var LWant := VarToStr(value);
    var R := LWant.IndexOf('.r');
    if R > 0 then
    begin
      var LRest := LWant.Substring(R + 2);
      var D := LRest.IndexOf('.');
      var LRow := StrToIntDef(LRest.Substring(0, D), -1);
      var LKey := LRest.Substring(D + 1);
      if (D > 0) and (LRow >= 0) then
        for var E in LElements do
          if (E.Role = urHeaderItem) and E.AutomationId.EndsWith('.header.' + LKey) then
          begin
            Result := GetItem(LRow, E.Col, pFound);
            Exit;
          end;
    end;
  end;

  { 2) 지금 요소에서 — pStartAfter 다음부터. }
  var LStart := 0;
  if pStartAfter <> nil then
  begin
    pStartAfter.GetPropertyValue(UIA_AutomationIdPropertyId, LAfterId);
    var LAfterName: OleVariant;
    pStartAfter.GetPropertyValue(UIA_NamePropertyId, LAfterName);
    for var I := 0 to High(LElements) do
      if (LElements[I].AutomationId = VarToStr(LAfterId)) and (PlainText(LElements[I].Name) = VarToStr(LAfterName)) then
      begin
        LStart := I + 1;
        Break;
      end;
  end;
  for var I := LStart to High(LElements) do
  begin
    var E := LElements[I];
    var LHit := False;
    if propertyId = 0 then
      LHit := True
    else
    if propertyId = UIA_AutomationIdPropertyId then
      LHit := E.AutomationId = VarToStr(value)
    else
    if propertyId = UIA_NamePropertyId then
      LHit := PlainText(E.Name) = VarToStr(value)
    else
    if propertyId = UIA_ValueValuePropertyId then
      LHit := E.Value = VarToStr(value)
    else
      Exit(E_INVALIDARG);
    if LHit then
    begin
      pFound := TUIAFragment.Create(Self, E) as IRawElementProviderSimple;
      Exit(S_OK);
    end;
  end;
  Result := S_OK;   // 못 찾으면 pFound=nil(UIA 규약)
end;

function TUIAProvider.GetRowHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if FControl = nil then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  Result := FragmentArray(nil, function(E: TUIAElement): Boolean begin Result := False; end, pRetVal);
end;

function TUIAProvider.GetColumnHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if FControl = nil then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  Result := FragmentArray(SnapshotElements,
    function(E: TUIAElement): Boolean begin Result := E.Role = urHeaderItem; end, pRetVal);
end;

function TUIAProvider.get_RowOrColumnMajor(out pRetVal: RowOrColumnMajor): HRESULT; stdcall;
begin
  if FControl = nil then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  pRetVal := RowOrColumnMajor_RowMajor;
  Result := S_OK;
end;

function TUIAProvider.get_CanSelectMultiple(out pRetVal: BOOL): HRESULT; stdcall;
var
  LCanMulti: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // IAccessibleMultiSelect 를 함께 구현한 컨트롤(예: TThumbView)은 실제 다중선택
  // 여부를 반영하고, 미구현 컨트롤(단일 선택)은 기존처럼 False.
  LCanMulti := False;
  RunMain(
    procedure
    var
      LMulti: IAccessibleMultiSelect;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleMultiSelect, LMulti) then
      begin
        LCanMulti := LMulti.UIACanSelectMultiple;
      end;
    end);

  pRetVal := LCanMulti;
  Result := S_OK;
end;

function TUIAProvider.get_IsSelectionRequired(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := False;
  Result := S_OK;
end;

function TUIAProvider.Select: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIASelectSelf;
      end;
    end) then
  begin
    // UIASelectSelf 콜백 예외 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.AddToSelection: HRESULT; stdcall;
begin
  // 단일 선택 항목(라디오) — AddToSelection 은 Select 와 동일하게 처리.
  Result := Select;
end;

function TUIAProvider.RemoveFromSelection: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 라디오 항목은 개별 선택 해제 불가 → 무시(S_OK).
  Result := S_OK;
end;

function TUIAProvider.get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
var
  LSelected: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LSelected := False;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LSelected := LAcc.UIASelected;
      end;
    end);

  pRetVal := LSelected;
  Result := S_OK;
end;

function TUIAProvider.get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 라디오 항목 자체 컨트롤은 명시적 선택 컨테이너 프로바이더가 없다(호스트 트리가 그룹 노출).
  pRetVal := nil;
  Result := S_OK;
end;

function TUIAProvider.Expand: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAExpandSelf(True);
      end;
    end) then
  begin
    // UIAExpandSelf 콜백 예외 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.Collapse: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAExpandSelf(False);
      end;
    end) then
  begin
    // UIAExpandSelf 콜백 예외 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
var
  LExpanded: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LExpanded := False;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LExpanded := LAcc.UIAExpanded;
      end;
    end);

  // 루트는 패턴 광고 자체가 upExpandCollapse 여부로 게이팅되므로(GetPatternProvider),
  // 여기까지 도달했다면 항상 Expandable — LeafNode 는 보고하지 않는다.
  if LExpanded then
  begin
    pRetVal := ExpandCollapseState_Expanded;
  end
  else
  begin
    pRetVal := ExpandCollapseState_Collapsed;
  end;

  Result := S_OK;
end;
{$ENDREGION}

{$REGION 'TUIAFormProvider'}

/// <summary>패턴은 하나도 제공하지 않는다 — 창의 Window/Transform 패턴은 호스트(OS)가 담당한다.</summary>
function TUIAFormProvider.GetPatternProvider(patternId: UIA_PATTERN_ID;
  out pRetVal: IUnknown): HRESULT; stdcall;
begin
  pRetVal := nil;
  Result := S_OK;
end;

/// <summary>
///   AutomationId 만 채운다. 그 외 속성은 <c>Unassigned</c> 를 반환해 UIA 가 호스트(기본 창)
///   프로바이더의 값을 쓰게 한다 — 그래야 ControlType 이 <c>Window</c> 로, Name 이 캡션으로
///   정상 보고된다. 폼이 <see cref="IUIAAutomationId"/> 로 지정한 값을 우선하고, 비었으면
///   컴포넌트 <c>Name</c>(예: <c>frmLogin</c>)으로 폴백한다(컨트롤과 동일한 규약).
/// </summary>
/// <remarks>
///   주의: <b>조상 것을 부르지 않는다.</b> <see cref="TUIAProvider"/> 는 Name·ControlType·
///   IsEnabled 를 자기 값으로 내는데, 창에서는 그것이 곧 트리를 망가뜨린다(클래스 주석 참조).
/// </remarks>
function TUIAFormProvider.GetPropertyValue(propertyId: UIA_PROPERTY_ID;
  out pRetVal: OleVariant): HRESULT; stdcall;
var
  LValue: OleVariant;
begin
  if Control = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LValue := Unassigned;

  if propertyId = UIA_AutomationIdPropertyId then
  begin
    RunMain(
      procedure
      var
        LAid: IUIAAutomationId;
        LText: string;
      begin
        if Control = nil then
        begin
          Exit;
        end;

        LText := '';
        if Supports(Control, IUIAAutomationId, LAid) then
        begin
          LText := LAid.UIAAutomationId;
        end;

        if LText = '' then
        begin
          LText := Control.Name;
        end;

        if LText <> '' then
        begin
          LValue := LText;
        end;
      end);
  end;

  pRetVal := LValue;
  Result := S_OK;
end;
{$ENDREGION}

{$REGION 'TUIAFragment'}
constructor TUIAFragment.Create(ARoot: TUIAProvider; const AElement: TUIAElement);
begin
  inherited Create;
  FRoot := ARoot;
  // 루트를 인터페이스로 보유 → 루트 수명 유지(FRoot 포인터가 유효함을 보장).
  FRootIntf := ARoot as IRawElementProviderFragmentRoot;
  FElement := AElement;
end;

function TUIAFragment.SiblingAt(const AElements: TUIAElements; ADelta: Integer): IRawElementProviderFragment;
var
  LOrder: TList<Integer>;
begin
  Result := nil;
  // 같은 ParentId 를 가진 형제 요소들을 문서(배열) 순서대로 수집한다. 플랫 컨트롤은 모든 요소가
  // 동일 ParentId(-1)라 배열 전체가 형제가 되어 기존 인접-인덱스 탐색과 동일하게 동작한다(무회귀).
  LOrder := TList<Integer>.Create;
  try
    for var I := 0 to High(AElements) do
    begin
      if AElements[I].ParentId = FElement.ParentId then
      begin
        LOrder.Add(I);
      end;
    end;

    var LPos := -1;
    for var K := 0 to LOrder.Count - 1 do
    begin
      if AElements[LOrder[K]].Id = FElement.Id then
      begin
        LPos := K;
        Break;
      end;
    end;

    if LPos < 0 then
    begin
      Exit;
    end;

    var LTarget := LPos + ADelta;
    if (LTarget >= 0) and (LTarget < LOrder.Count) then
    begin
      Result := TUIAFragment.Create(FRoot, AElements[LOrder[LTarget]]) as IRawElementProviderFragment;
    end;
  finally
    LOrder.Free;
  end;
end;

function TUIAFragment.ChildEdge(const AElements: TUIAElements; AFirst: Boolean): IRawElementProviderFragment;
var
  LFound: Integer;
begin
  Result := nil;
  // ParentId 가 현재 요소 Id 인 자식을 찾는다. 플랫 컨트롤은 자식이 없어(모두 ParentId=-1) nil 을
  // 반환하므로 잎 요소로 동작한다(무회귀).
  LFound := -1;
  for var I := 0 to High(AElements) do
  begin
    if AElements[I].ParentId = FElement.Id then
    begin
      LFound := I;
      if AFirst then
      begin
        Break;
      end;
    end;
  end;

  if LFound >= 0 then
  begin
    Result := TUIAFragment.Create(FRoot, AElements[LFound]) as IRawElementProviderFragment;
  end;
end;

function TUIAFragment.get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 주의: UseComThreading 를 빼지 마라 — 까닭은 TUIAProvider.get_ProviderOptions 의 주석에 있다.
  pRetVal := ProviderOptions_ServerSideProvider or ProviderOptions_UseComThreading;
  Result := S_OK;
end;

function TUIAFragment.GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 패턴 광고는 전적으로 FElement.Patterns 에 근거(역할별 요소 공용). 미해당 패턴은 nil.
  pRetVal := nil;
  case patternId of
    UIA_GridItemPatternId:
      if upGridItem in FElement.Patterns then
      begin
        pRetVal := Self as IGridItemProvider;
      end;
    UIA_TableItemPatternId:
      if upGridItem in FElement.Patterns then
      begin
        pRetVal := Self as ITableItemProvider;
      end;
    UIA_SelectionItemPatternId:
      if upSelectionItem in FElement.Patterns then
      begin
        pRetVal := Self as ISelectionItemProvider;
      end;
    UIA_ValuePatternId:
      if upValue in FElement.Patterns then
      begin
        // 값을 정식 ValuePattern 으로 노출(GetPropertyValue 의 UIA_ValueValuePropertyId 와 연동).
        pRetVal := Self as IValueProvider;
      end;
    UIA_InvokePatternId:
      if upInvoke in FElement.Patterns then
      begin
        pRetVal := Self as IInvokeProvider;
      end;
    UIA_ExpandCollapsePatternId:
      if upExpandCollapse in FElement.Patterns then
      begin
        pRetVal := Self as IExpandCollapseProvider;
      end;
    UIA_TogglePatternId:
      if upToggle in FElement.Patterns then
      begin
        pRetVal := Self as IToggleProvider;
      end;
    UIA_ScrollItemPatternId:
      // 컨트롤이 스크롤 경로(IAccessibleScroll)를 제공할 때만 광고 — no-op 패턴 방지.
      if FRoot.SupportsScroll then
      begin
        pRetVal := Self as IScrollItemProvider;
      end;
    UIA_VirtualizedItemPatternId:
      // 격자 셀이고 스크롤할 수 있을 때만(ItemContainer 짝).
      if (upGridItem in FElement.Patterns) and FRoot.SupportsScroll then
      begin
        pRetVal := Self as IVirtualizedItemProvider;
      end;
  end;

  Result := S_OK;
end;

function TUIAFragment.GetRowHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  Result := FRoot.FragmentArray(nil, function(E: TUIAElement): Boolean begin Result := False; end, pRetVal);
end;

function TUIAFragment.GetColumnHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  var LCol := FElement.Col;
  Result := FRoot.FragmentArray(FRoot.SnapshotElements,
    function(E: TUIAElement): Boolean begin Result := (E.Role = urHeaderItem) and (E.Col = LCol); end, pRetVal);
end;

function TUIAFragment.Realize: HRESULT; stdcall;
begin
  Result := ScrollIntoView;
end;

function TUIAFragment.ScrollIntoView: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not FRoot.ScrollElementIntoView(FElement.Id) then
  begin
    Exit(HRESULT(UIA_E_NOTSUPPORTED));
  end;

  Result := S_OK;
end;

function TUIAFragment.GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // FElement 는 값복사 스냅샷 → VCL 접근 없이 안전(RunMain 불요).
  case propertyId of
    UIA_NamePropertyId:
      { RootName 과 같은 이유로 태그를 걷는다 — 내부 요소 이름도 힌트에서 오는 일이 많다. }
      pRetVal := PlainText(FElement.Name);
    UIA_HelpTextPropertyId:
      { 요소가 자기 툴팁을 제공할 때만 보고한다. 빈 값이면 VT_EMPTY —
        이 필드를 채우지 않는 기존 producer 는 종전대로 미보고된다(무회귀). }
      if FElement.HelpText <> '' then
      begin
        pRetVal := PlainText(FElement.HelpText);
      end;
    UIA_ControlTypePropertyId:
      pRetVal := UIARoleToControlTypeId(FElement.Role);
    UIA_ValueValuePropertyId:
      pRetVal := FElement.Value;
    UIA_AutomationIdPropertyId:
      // 요소가 자기 AutomationId 를 제공하면 그것을, 아니면 컨트롤 안의 자리(Item_3)를 쓴다 — 클라이언트가
      // 이름 없는 항목도 찾을 수 있게. 자리는 항목이 바뀌지 않는 동안 안정이다.
      if FElement.AutomationId <> '' then
      begin
        pRetVal := FElement.AutomationId;
      end
      else
      begin
        pRetVal := 'Item_' + IntToStr(FElement.Id + 1);
      end;
    UIA_IsEnabledPropertyId:
      // 항목 실제 활성화 상태 반영(모든 producer 가 Enabled 를 명시 설정).
      pRetVal := FElement.Enabled;
    UIA_HasKeyboardFocusPropertyId:
      // 항목 단위 키보드 포커스(그리드의 현재 셀 + 컨트롤 포커스). Focused 를 채우지 않는 producer 는
      // 제로필 False 라 종전과 동일하게 보고된다.
      pRetVal := FElement.Focused;
    UIA_IsKeyboardFocusablePropertyId:
      // 주의: UIA 는 IsKeyboardFocusable=True 인 요소에만 SetFocus 를 허용한다(False 면 클라이언트에
      // "대상 요소가 포커스를 받을 수 없습니다" 예외). 컨트롤이 IAccessibleFocus 를 구현해 실제로
      // 항목 포커스를 옮길 수 있을 때만 True — 미구현 컨트롤은 종전대로 미보고(무회귀).
      pRetVal := FElement.Enabled and FRoot.SupportsFocus;
    UIA_LevelPropertyId:
      // 트리 계층 깊이(1-based, 루트=1). FElement.Level 은 0-based → +1. 미해당(-1)이면 미반환(VT_EMPTY).
      if FElement.Level >= 0 then
      begin
        pRetVal := FElement.Level + 1;
      end
      else
      begin
        pRetVal := Unassigned;
      end;
    { 주의: 요소 단위 장식도 뺀다 — 메뉴 구분선처럼 <b>훑기에 걸리면 안 되는 항목</b>이
      컬렉션 안에 섞여 있다. 판정은 루트와 같은 함수를 쓴다. }
    UIA_IsControlElementPropertyId:
      pRetVal := not UIARoleIsDecorative(FElement.Role);
    UIA_IsContentElementPropertyId:
      pRetVal := not UIARoleIsDecorative(FElement.Role);
  else
    pRetVal := Unassigned;
  end;

  Result := S_OK;
end;

function TUIAFragment.get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 셀은 자체 HWND 가 없음 → 호스트 프로바이더 없음.
  pRetVal := nil;
  Result := S_OK;
end;

function TUIAFragment.Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
var
  LElements: TUIAElements;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 계층(Level/ParentId 기반) Navigate. 스냅샷을 재취득해 부모/자식/형제를 ParentId·Id 로 탐색한다.
  // 플랫 컨트롤(그리드·리스트·탭 등, 모든 요소 ParentId=-1)은 Parent→루트, 형제→배열 인접, 자식→없음
  // 으로 자연히 귀결되어 기존 동작과 동일하다(무회귀).
  pRetVal := nil;
  case direction of
    NavigateDirection_Parent:
      begin
        if FElement.ParentId < 0 then
        begin
          // 루트 노드(부모 없음) → 컨트롤의 UIA 요소(없으면 FragmentRoot)가 부모.
          pRetVal := FRoot.ParentFragment;
        end
        else
        begin
          LElements := FRoot.SnapshotElements;
          var LParent: IRawElementProviderFragment := nil;
          for var I := 0 to High(LElements) do
          begin
            if LElements[I].Id = FElement.ParentId then
            begin
              LParent := TUIAFragment.Create(FRoot, LElements[I]) as IRawElementProviderFragment;
              Break;
            end;
          end;

          // 부모 요소가 스냅샷에 없으면(방어) 루트로 폴백.
          if LParent = nil then
          begin
            LParent := FRoot.ParentFragment;
          end;

          pRetVal := LParent;
        end;
      end;
    NavigateDirection_FirstChild:
      begin
        LElements := FRoot.SnapshotElements;
        pRetVal := ChildEdge(LElements, True);
      end;
    NavigateDirection_LastChild:
      begin
        LElements := FRoot.SnapshotElements;
        pRetVal := ChildEdge(LElements, False);
      end;
    NavigateDirection_NextSibling:
      begin
        LElements := FRoot.SnapshotElements;
        pRetVal := SiblingAt(LElements, 1);
        // 마지막 최상위 요소 다음은 컨트롤이 담은 컨트롤이다(탭 다음의 페이지).
        if (pRetVal = nil) and (FElement.ParentId < 0) then
        begin
          pRetVal := FRoot.FirstChildControl;
        end;
      end;
    NavigateDirection_PreviousSibling:
      begin
        LElements := FRoot.SnapshotElements;
        pRetVal := SiblingAt(LElements, -1);
      end;
  end;

  Result := S_OK;
end;

function TUIAFragment.GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
var
  LArray: PSafeArray;
  LIndex: Longint;
  LValue: Integer;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 안정 런타임 Id: [UiaAppendRuntimeId, FElement.Id] — UIA 가 동일 셀을 동일 요소로 인식.
  LArray := SafeArrayCreateVector(VT_I4, 0, 2);
  if LArray = nil then
  begin
    Exit(E_OUTOFMEMORY);
  end;

  LIndex := 0;
  LValue := UiaAppendRuntimeId;
  SafeArrayPutElement(LArray, LIndex, LValue);
  LIndex := 1;
  LValue := FElement.Id;
  SafeArrayPutElement(LArray, LIndex, LValue);

  // UIA 규약상 out 슬롯에 SAFEARRAY 포인터를 기록한다(Task1 의 null 슬롯 처리와 동형).
  PPointer(@pRetVal)^ := LArray;
  Result := S_OK;
end;

function TUIAFragment.get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // FElement.Bounds 는 이미 스크린 좌표(UIAElements 에서 ClientToScreen 완료).
  pRetVal.left := FElement.Bounds.Left;
  pRetVal.top := FElement.Bounds.Top;
  pRetVal.width := FElement.Bounds.Width;
  pRetVal.height := FElement.Bounds.Height;
  Result := S_OK;
end;

function TUIAFragment.GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 임베디드 프래그먼트 루트 없음 → null SAFEARRAY 포인터 슬롯.
  PPointer(@pRetVal)^ := nil;
  Result := S_OK;
end;

function TUIAFragment.SetFocus: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 컨트롤이 IAccessibleFocus 를 구현하면 실제로 포커스를 옮긴다(그리드=현재 셀 이동).
  // 미구현 컨트롤은 종전대로 no-op(S_OK) — 자동화가 SetFocus 실패로 중단되지 않게 한다(무회귀).
  FRoot.FocusElement(FElement.Id);
  Result := S_OK;
end;

function TUIAFragment.get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FRootIntf;
  Result := S_OK;
end;

function TUIAFragment.get_Row(out pRetVal: Integer): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FElement.Row;
  Result := S_OK;
end;

function TUIAFragment.get_Column(out pRetVal: Integer): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FElement.Col;
  Result := S_OK;
end;

function TUIAFragment.get_RowSpan(out pRetVal: Integer): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := 1;
  Result := S_OK;
end;

function TUIAFragment.get_ColumnSpan(out pRetVal: Integer): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := 1;
  Result := S_OK;
end;

function TUIAFragment.get_ContainingGrid(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FRoot as IRawElementProviderSimple;
  Result := S_OK;
end;

function TUIAFragment.Select: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  FRoot.SelectElement(FElement.Id);
  Result := S_OK;
end;

function TUIAFragment.AddToSelection: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  case FRoot.AddElementToSelection(FElement.Id) of
    usrOk:
      Result := S_OK;
    usrFailed:
      // 컨트롤이 다중 선택 경로를 갖되 거부(예: goMultiSelect 미설정) → 정직한 실패.
      Result := HRESULT(UIA_E_INVALIDOPERATION);
  else
    // IAccessibleSelectionEdit 미구현 컨트롤 → 종전대로 단일 선택으로 격하(무회귀).
    FRoot.SelectElement(FElement.Id);
    Result := S_OK;
  end;
end;

function TUIAFragment.RemoveFromSelection: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 주의: 거짓 성공 제거: 실제로 선택을 해제하지 못하면(미구현 컨트롤 포함) 실패를 반환한다.
  // 종전에는 아무 일도 하지 않고 S_OK 를 돌려줘 자동화가 해제된 줄로 오인했다.
  if FRoot.RemoveElementFromSelection(FElement.Id) = usrOk then
  begin
    Exit(S_OK);
  end;

  Result := HRESULT(UIA_E_INVALIDOPERATION);
end;

procedure TUIAFragment.RefreshElement;
var
  LElements: TUIAElements;
  I: Integer;
begin
  LElements := FRoot.SnapshotElements;
  // by its own id when it has one (a tree's node: the display index moves when another opens above it), else by place
  for I := 0 to High(LElements) do
    if ((FElement.AutomationId <> '') and (LElements[I].AutomationId = FElement.AutomationId)) or
       ((FElement.AutomationId = '') and (LElements[I].Id = FElement.Id)) then
    begin
      FElement := LElements[I];
      Break;
    end;
end;

function TUIAFragment.get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;

  pRetVal := FElement.Selected;
  Result := S_OK;
end;

function TUIAFragment.get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FRoot as IRawElementProviderSimple;
  Result := S_OK;
end;

function TUIAFragment.SetValue(val: PChar): HRESULT; stdcall;
var
  LValue: string;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 요소가 편집 가능(Editable)하다고 명시한 경우에만 쓰기를 허용한다. Editable 을 채우지 않는
  // 기존 producer 는 제로필(False)로 종전과 동일하게 미지원을 반환한다(무회귀).
  if not FElement.Editable then
  begin
    Exit(HRESULT(UIA_E_NOTSUPPORTED));
  end;

  LValue := val;
  if not FRoot.SetElementValue(FElement.Id, LValue) then
  begin
    // 컨트롤이 IAccessibleEditable 미구현이거나 커밋 중 예외 발생.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAFragment.get_Value(out pRetVal: PChar): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // FElement 는 값복사 스냅샷 → VCL 접근 없이 안전(루트 get_Value 패턴과 동일하게 SysAllocString 소유권 이전).
  pRetVal := SysAllocString(PWideChar(FElement.Value));
  Result := S_OK;
end;

function TUIAFragment.get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 요소 스냅샷의 실제 편집 가능 여부(컬럼 ReadOnly·goReadOnly 등)를 반영한다.
  pRetVal := not FElement.Editable;
  Result := S_OK;
end;

function TUIAFragment.Invoke: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  // 항목 활성화를 루트 경유로 위임(메인 스레드 마샬링).
  FRoot.InvokeElement(FElement.Id);
  Result := S_OK;
end;

function TUIAFragment.Expand: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  FRoot.ExpandElement(FElement.Id, True);
  Result := S_OK;
end;

function TUIAFragment.Collapse: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  FRoot.ExpandElement(FElement.Id, False);
  Result := S_OK;
end;

function TUIAFragment.get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;

  // FElement 는 값복사 스냅샷 → VCL 접근 없이 안전.
  if not FElement.Expandable then
  begin
    pRetVal := ExpandCollapseState_LeafNode;
  end
  else
  if FElement.Expanded then
  begin
    pRetVal := ExpandCollapseState_Expanded;
  end
  else
  begin
    pRetVal := ExpandCollapseState_Collapsed;
  end;

  Result := S_OK;
end;

function TUIAFragment.Toggle: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  // 항목 체크 전환을 루트 경유로 위임(메인 스레드 마샬링).
  FRoot.ToggleElement(FElement.Id);
  Result := S_OK;
end;

function TUIAFragment.get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;

  // FElement 는 값복사 스냅샷 → VCL 접근 없이 안전.
  if FElement.Checked then
  begin
    pRetVal := ToggleState_On;
  end
  else
  begin
    pRetVal := ToggleState_Off;
  end;

  Result := S_OK;
end;
{$ENDREGION}

{$REGION 'TUIAHost'}
function TUIAHost.HandleGetObject(AControl: TWinControl; var AMessage: TMessage;
  AProviderClass: TUIARootProviderClass): Boolean;
begin
  Result := False;

  { 소멸 중에는 새 프로바이더를 만들지 않는다 — 소멸 중 컨트롤로 만들면 이후 UIA 클라이언트가
    이미 해제된 FControl 을 통해 들어와 UAF 가 된다. 기본 처리로 넘긴다. }
  if (AControl = nil) or (csDestroying in AControl.ComponentState) then
  begin
    Exit;
  end;

  { UiaRootObjectId($FFFFFFE7)는 음수 리터럴이므로 DWORD 캐스트로 비교한다. }
  if DWORD(AMessage.LParam) <> DWORD(UiaRootObjectId) then
  begin
    Exit;
  end;

  EnsureProvider(AControl, AProviderClass);
  if not Assigned(FProvider) then
  begin
    Exit;
  end;

  AMessage.Result := UiaReturnRawElementProvider(AControl.Handle, AMessage.WParam,
    AMessage.LParam, FProvider);
  Result := True;
end;

function TUIAHost.HasProvider: Boolean;
begin
  Result := Assigned(FProvider);
end;

procedure TUIAHost.EnsureProvider(AControl: TWinControl;
  AProviderClass: TUIARootProviderClass);
begin
  if Assigned(FProviderObj) then
  begin
    Exit;
  end;

  { 소멸 중에는 새 프로바이더를 만들지 않는다 — 소멸 중 컨트롤로 만들면 이후 UIA 클라이언트가
    이미 해제된 FControl 을 통해 들어와 UAF 가 된다. }
  if (AControl = nil) or (csDestroying in AControl.ComponentState) then
  begin
    Exit;
  end;

  { 핸들이 없으면 아직 화면에 없다. 여기서 핸들을 만들지는 않는다 — 생성 순서를 흔든다. }
  if not AControl.HandleAllocated then
  begin
    Exit;
  end;

  { 주의: 듣는 이가 있을 때만 만든다. WM_GETOBJECT 경로에서는 이미 물어본 뒤라 늘 참이고,
    통지 경로에서는 이 검사가 "UIA 를 쓰지 않는 앱에 COM 을 심지 않는다"를 지켜 준다. }
  if not UiaClientsAreListening then
  begin
    Exit;
  end;

  if AProviderClass = nil then
  begin
    AProviderClass := TUIAProvider;
  end;

  var LObj := AProviderClass.Create(AControl);

  { 인터페이스로 받아 RC=1 을 만든다 — 컨트롤이 수명을 쥔다(조기 해제 방지).
    공통 조상은 IRawElementProviderSimple 을 선언하지 않으므로 Supports 로 질의한다.
    실패하면 RC 가 0 인 채 새는 객체가 되므로 그 자리에서 해제한다(실제로는 두 파생
    모두 구현하므로 일어나지 않는다 — 새 루트 종류를 추가할 때의 안전망이다). }
  if not Supports(LObj, IRawElementProviderSimple, FProvider) then
  begin
    LObj.Free;
    Exit;
  end;

  FProviderObj := LObj;
end;

procedure TUIAHost.Release;
begin
  if Assigned(FProviderObj) then
  begin
    FProviderObj.Invalidate;
  end;

  { UiaDisconnectProvider 는 SendMessage 컨텍스트에서 RPC_E_CANTCALLOUT 를 낸다 —
    그 경우는 건너뛴다. 안전은 위의 Invalidate(FControl=nil 가드)가 이미 확보한다. }
  if Assigned(FProvider) and (InSendMessageEx(nil) = ISMEX_NOSEND) then
  begin
    UiaDisconnectProvider(FProvider);
  end;

  FProvider := nil;
  FProviderObj := nil;
end;

procedure TUIAHost.NotifyEvent(AEventId: Integer);
begin
  { 컨트롤이 「바뀌었다」고 알리는 자리다 — 듣는 쪽이 있든 없든 캐시해 둔 요소 스냅숏은 더 쓸 수 없다. }
  if Assigned(FProvider) then
  begin
    (FProvider as TUIAProvider).MarkSnapshotStale;
  end;

  { 주의: 듣는 쪽이 없으면 아무것도 하지 않는다 — 값 변경처럼 자주 일어나는 자리에서
    이 한 줄이 낭비를 다 걷어낸다.
    주의: 프로바이더가 아직 없어도 <b>만들지 않는다</b>. 만드는 것 자체가 비용이고,
    UIA 를 쓰지 않는 앱에 COM 객체를 심게 된다. }
  if (not Assigned(FProvider)) or (not UiaClientsAreListening) then
  begin
    Exit;
  end;

  UiaRaiseAutomationEvent(FProvider, AEventId);
end;

procedure TUIAHost.NotifyFocus;
begin
  NotifyEvent(UIA_AutomationFocusChangedEventId);
end;

procedure TUIAHost.NotifyStructureChanged;
begin
  if Assigned(FProvider) then
  begin
    (FProvider as TUIAProvider).MarkSnapshotStale;
  end;

  if (not Assigned(FProvider)) or (not UiaClientsAreListening) then
  begin
    Exit;
  end;

  { ChildrenInvalidated 는 RuntimeId 를 쓰지 않지만 API 가 var 인자를 요구한다 —
    길이 0 을 함께 넘겨 "없음"을 뜻하게 한다. }
  var LDummy := 0;
  UiaRaiseStructureChangedEvent(FProvider, StructureChangeType_ChildrenInvalidated,
    LDummy, 0);
end;

procedure TUIAHost.NotifyPropertyChanged(APropertyId: Cardinal; const AOld, ANew: OleVariant);
begin
  if Assigned(FProvider) then
  begin
    (FProvider as TUIAProvider).MarkSnapshotStale;
  end;

  if (not Assigned(FProvider)) or (not UiaClientsAreListening) then
  begin
    Exit;
  end;

  { 주의: 같은 값이면 보내지 않는다 — 스크린리더가 같은 말을 되풀이한다.
    OleVariant 비교는 타입이 다르면 예외를 낼 수 있어 감싼다(비교에 실패하면 보낸다). }
  try
    if AOld = ANew then
    begin
      Exit;
    end;
  except
    { 비교할 수 없는 짝이면 그냥 보낸다 — 안 보내는 쪽이 더 나쁘다. }
  end;

  UiaRaiseAutomationPropertyChangedEvent(FProvider, APropertyId, AOld, ANew);
end;
{$ENDREGION}

{$REGION 'the bridge of Vcl.Automation'}
// The controls of the SC layer describe themselves by IAccessibleControl; Vcl.Automation, which serves the UIA tree
//   of the windowless controls, asks them through this bridge (it sits below this unit).
type
  TAccessibleBridge = class(TAutomationBridge)
  private
    function Accessible(AControl: TControl; out AAccessible: IAccessibleControl): Boolean;
  public
    function Applies(AControl: TControl): Boolean; override;
    function ControlType(AControl: TControl): Integer; override;
    function Name(AControl: TControl): string; override;
    function Enabled(AControl: TControl): Boolean; override;
    function CanInvoke(AControl: TControl): Boolean; override;
    procedure Invoke(AControl: TControl); override;
    function HasValue(AControl: TControl; out AValue: string): Boolean; override;
    function ReadOnly(AControl: TControl): Boolean; override;
    procedure SetValue(AControl: TControl; const AValue: string); override;
    function CanToggle(AControl: TControl): Boolean; override;
    function ToggleState(AControl: TControl): Integer; override;
    procedure Toggle(AControl: TControl); override;
    function WantsHosted(AControl: TControl): Boolean; override;
    function CreateHosted(AControl: TControl): IInterface; override;
    procedure ReleaseHosted(const AHosted: IInterface); override;
    function HostedPattern(const AHosted: IInterface; APatternId: Integer; out APattern: IUnknown): Boolean; override;
    function HostedChild(const AHosted: IInterface; AFirst: Boolean): TAutomationFragment; override;
  end;

function TAccessibleBridge.Accessible(AControl: TControl; out AAccessible: IAccessibleControl): Boolean;
begin
  Result := Supports(AControl, IAccessibleControl, AAccessible);
end;

function TAccessibleBridge.Applies(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := Accessible(AControl, Found);
end;

function TAccessibleBridge.ControlType(AControl: TControl): Integer;
var
  Found: IAccessibleControl;
begin
  Result := UIA_CustomControlTypeId;
  if Accessible(AControl, Found) then
    Result := UIARoleToControlTypeId(Found.UIARole);
end;

function TAccessibleBridge.Name(AControl: TControl): string;
var
  Found: IAccessibleControl;
begin
  Result := '';
  if Accessible(AControl, Found) then
    Result := Found.UIAName;
end;

function TAccessibleBridge.Enabled(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := not Accessible(AControl, Found) or Found.UIAEnabled;
end;

function TAccessibleBridge.CanInvoke(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := Accessible(AControl, Found) and (upInvoke in Found.UIAPatterns);
end;

procedure TAccessibleBridge.Invoke(AControl: TControl);
var
  Found: IAccessibleControl;
begin
  if Accessible(AControl, Found) then
    Found.UIAInvoke;
end;

function TAccessibleBridge.HasValue(AControl: TControl; out AValue: string): Boolean;
var
  Found: IAccessibleControl;
begin
  AValue := '';
  Result := Accessible(AControl, Found) and (upValue in Found.UIAPatterns);
  if Result then
    AValue := Found.UIAValue;
end;

function TAccessibleBridge.ReadOnly(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := not Accessible(AControl, Found) or Found.UIAReadOnly;
end;

procedure TAccessibleBridge.SetValue(AControl: TControl; const AValue: string);
var
  Found: IAccessibleControl;
begin
  if Accessible(AControl, Found) then
    Found.UIASetValue(AValue);
end;

function TAccessibleBridge.CanToggle(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := Accessible(AControl, Found) and (upToggle in Found.UIAPatterns);
end;

function TAccessibleBridge.ToggleState(AControl: TControl): Integer;
var
  Found: IAccessibleControl;
begin
  Result := 0;
  if Accessible(AControl, Found) then
    case Found.UIAToggleState of
      utOn: Result := 1;
      utIndeterminate: Result := 2;
    end;
end;

procedure TAccessibleBridge.Toggle(AControl: TControl);
var
  Found: IAccessibleControl;
begin
  if Accessible(AControl, Found) then
    Found.UIAToggle;
end;
// What TUIAProvider serves for a control: the inner elements and the patterns of a container. A control that
//   advertises none of these needs no provider.
function TAccessibleBridge.WantsHosted(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  { the container patterns, or elements inside it (a box's own buttons: TButtonEdit) - the platform's own element
    knows neither }
  Result := Accessible(AControl, Found) and
    ((Found.UIAPatterns * [upSelection, upSelectionItem, upGrid, upExpandCollapse, upRangeValue, upScroll] <> []) or
     (Length(Found.UIAElements) > 0));
end;

function TAccessibleBridge.CreateHosted(AControl: TControl): IInterface;
begin
  Result := TUIAProvider.Create(AControl) as IRawElementProviderSimple;
end;

procedure TAccessibleBridge.ReleaseHosted(const AHosted: IInterface);
begin
  if AHosted <> nil then
    TUIAProvider((AHosted as IRawElementProviderSimple) as TObject).Invalidate;
end;

function TAccessibleBridge.HostedPattern(const AHosted: IInterface; APatternId: Integer;
  out APattern: IUnknown): Boolean;
begin
  APattern := nil;
  Result := ((AHosted as IRawElementProviderSimple).GetPatternProvider(APatternId, APattern) = S_OK) and
    (APattern <> nil);
end;

function TAccessibleBridge.HostedChild(const AHosted: IInterface; AFirst: Boolean): TAutomationFragment;
begin
  Result := nil;
  var Direction := NavigateDirection_LastChild;
  if AFirst then
    Direction := NavigateDirection_FirstChild;
  var Child: IRawElementProviderFragment := nil;
  if ((AHosted as IRawElementProviderFragment).Navigate(Direction, Child) = S_OK) and Assigned(Child) then
    Supports(Child, TAutomationFragment, Result);
end;
{$ENDREGION}

initialization
  AutomationBridge := TAccessibleBridge.Create;

finalization
  FreeAndNil(AutomationBridge);

end.
