/// <summary>
///   프로퍼티 에디터 — 타입별 값 표시/편집 정책. 전역 레지스트리에 타입별로 등록하고,
///   인스펙터가 항목마다 인스턴스를 만들어 소유한다.
///   원본 zObjInspector 의 전역 DefaultValueManager(앱 전역 단일 클래스) 방식은
///   인스펙터마다 다른 동작이 불가능해 폐기했다.
/// </summary>
unit Vcl.Inspector.Editors;

interface

{$REGION 'uses'}
uses
  Vcl.Base.Graphics,   { 맨 앞: 여기의 TColor 가 뒤 유닛의 것을 가리지 않는다 }
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Rtti,
  System.TypInfo,
  System.Generics.Collections,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Inspector.Types;
{$ENDREGION}

type
  /// <summary>인플레이스 편집 컨트롤의 종류.</summary>
  TInspectorEditKind = (
    iekNone,       // 편집 불가(카테고리·읽기전용·컨테이너)
    iekText,       // 자유 텍스트
    iekDropDown,   // 목록에서만 선택
    iekComboText   // 목록 + 자유 입력
  );

  /// <summary>에디터가 인스펙터 그리드에 요청하는 부가 표시 특성.</summary>
  TInspectorEditorAttribute = (
    ieaDialog,          // ... 버튼 → Edit 호출
    ieaCheckBox,        // 값 셀 좌측 체크박스(ExtraClick)
    ieaColorChip,       // 값 셀 좌측 색상칩(ExtraClick)
    ieaSubProperties,   // 하위 전개 가능
    ieaSortValues,      // 드롭다운 항목 정렬
    ieaOwnerDrawValues  // 드롭다운 항목을 에디터가 직접 그림(DrawValueItem)
  );
  /// <summary>TInspectorEditorAttribute 의 집합. 에디터 한 개가 가진 특성 묶음이다.</summary>
  TInspectorEditorAttributes = set of TInspectorEditorAttribute;

  TInspectorEditor = class;
  /// <summary>에디터 클래스 참조 타입. 등록 테이블과 클래스 오버라이드 훅이 이 타입으로 에디터 클래스를 주고받는다.</summary>
  TInspectorEditorClass = class of TInspectorEditor;

  /// <summary>
  ///   값 설정 직전 veto 훅. 인스펙터 컨트롤(T5)이 DoItemSetValue 를 이 시그니처로 넘겨 주입한다.
  ///   False 를 반환하면 설정이 취소된다. AValue 는 var 라 훅에서 변조할 수 있다.
  ///   Vcl.Inspector.Types 를 건드리지 않기 위해(순환 참조 방지) 이 유닛에 정의한다.
  /// </summary>
  TInspectorSetValueHook = function(AItem: TInspectorItem; var AValue: TValue): Boolean of object;

  /// <summary>
  ///   에디터 클래스 오버라이드 훅(TCustomObjectInspector.OnGetEditorClass). 레지스트리가 고른
  ///   기본 클래스가 AClass 로 들어오며, 소비자가 다른 클래스로 바꾸거나 nil 로 지워(편집 불가로)
  ///   만들 수 있다. TInspectorEditorClass 가 이 유닛에 있으므로 이벤트 타입도 여기 둔다
  ///   (Vcl.Inspector.Types 는 이 유닛을 uses 하지 않는다 — 순환 방지).
  /// </summary>
  TInspectorEditorClassEvent = procedure(ASender: TObject; AItem: TInspectorItem;
    var AClass: TInspectorEditorClass) of object;

  /// <summary>
  ///   프로퍼티 에디터 베이스. 항목 하나당 인스턴스 하나이며, 소유·해제는 인스펙터가 한다.
  /// </summary>
  TInspectorEditor = class
  private
    FDisplayText: string;
    FHook: TInspectorSetValueHook;
    FInspector: TComponent;
    FItem: TInspectorItem;
    FSource: IInspectorSource;
  protected
    /// <summary>
    ///   다이얼로그(참조 프로퍼티 in-place 편집)로 대상 객체를 바꾸기 직전에 veto 훅을 태운다.
    ///   TFont/TStrings/TGraphic 처럼 프로퍼티를 재대입하지 않고 대상 객체에 Assign 하는 에디터는
    ///   SetValueRaw 를 거치지 않으므로 이 헬퍼로 훅을 명시 호출해야 잠금(OnItemSetValue)이 뚫리지
    ///   않는다. 훅에는 현재 객체를 담은 TValue 를 넘긴다(값 재대입은 하지 않는다).
    /// </summary>
    /// <returns>훅이 없거나 훅이 허용하면 True. 거부하면 False — 호출자는 Assign 하지 말아야 한다.</returns>
    function  AllowDialogChange: Boolean;
    /// <summary>현재 값(소스 경유).</summary>
    function  GetValue: TValue;
    /// <summary>값 설정. AHook 이 지정돼 있으면 소스를 호출하기 전에 먼저 거친다(veto). 실패 시 False.</summary>
    function  SetValueRaw(const AValue: TValue): Boolean;

    property Inspector: TComponent read FInspector;
    property Item: TInspectorItem read FItem;
    property Source: IInspectorSource read FSource;
  public
    /// <summary>
    ///   에디터를 생성한다. AInspector 는 호스트 컴포넌트, AItem 은 대상 항목, ASource 는 값
    ///   읽기/쓰기를 담당하는 프로바이더다. AHook 은 값 설정 직전 veto 훅(nil 허용) — T5 의
    ///   컨트롤이 DoItemSetValue 를 넘겨 준다. 지금은 컨트롤 클래스가 없어 순환 참조가 생기므로
    ///   TComponent + 콜백 타입으로 느슨하게 결합한다.
    /// </summary>
    constructor Create(AInspector: TComponent; AItem: TInspectorItem; const ASource: IInspectorSource; AHook: TInspectorSetValueHook); virtual;

    /// <summary>ieaCheckBox 일 때 체크 상태.</summary>
    function  Checked: Boolean; virtual;
    /// <summary>ieaColorChip 일 때 칩에 칠할 색.</summary>
    function  ChipColor: TColor; virtual;
    /// <summary>
    ///   드롭다운 목록의 항목 하나를 직접 그립니다. 값 자체가 <b>그림</b>인 프로퍼티
    ///   (색·브러시 무늬·선 스타일 등)에서 이름만 나열하면 고를 수가 없기 때문입니다.
    /// </summary>
    /// <param name="AD2D">그릴 캔버스. 배경과 선택 강조는 <b>이미 칠해져</b> 있습니다.</param>
    /// <param name="AIndex">항목 번호. 값이 열거형 서수와 같으면 그대로 형변환해 쓰면 됩니다.</param>
    /// <param name="AText">표시 문자열.</param>
    /// <param name="ARect">그릴 영역(캔버스 좌표).</param>
    /// <param name="ATextColor">인스펙터가 선택·호버 상태까지 반영해 정한 글자색.</param>
    /// <returns>직접 그렸으면 True. False 면 기본 렌더가 그대로 돕니다.</returns>
    /// <remarks>
    ///   주의: <c>GetAttributes</c> 에 <c>ieaOwnerDrawValues</c> 를 넣지 않으면 <b>호출되지
    ///   않습니다</b> — 인스펙터가 그 특성을 보고 콤보에 그리기 훅을 걸기 때문입니다.
    ///   색 정책(배경·선택·글자색)은 인스펙터 한 곳에 모아 두었으니 여기서는 값만 그립니다.
    /// </remarks>
    function  DrawValueItem(AD2D: TD2DCanvas; AIndex: Integer; const AText: string;
      const ARect: TRect; ATextColor: TColor): Boolean; virtual;
    /// <summary>... 버튼(다이얼로그). 값이 바뀌었으면 True.</summary>
    function  Edit: Boolean; virtual;
    /// <summary>체크박스/색상칩(ExtraRect) 클릭. 값이 바뀌었으면 True.</summary>
    function  ExtraClick: Boolean; virtual;
    /// <summary>이 에디터의 표시/편집 특성.</summary>
    function  GetAttributes: TInspectorEditorAttributes; virtual;
    /// <summary>인플레이스 편집 컨트롤 종류.</summary>
    function  GetEditKind: TInspectorEditKind; virtual;
    /// <summary>드롭다운 항목을 채웁니다. Objects[] 에 서수/객체를 실어 보낼 수 있습니다.</summary>
    procedure GetValues(AList: TStrings); virtual;
    /// <summary>값 셀에 표시할 문자열.</summary>
    function  GetValueText: string; virtual;
    /// <summary>
    ///   사용자가 입력/선택한 문자열로 값을 설정합니다.
    ///   변환 실패 시 False 를 반환합니다 — 예외를 던지지 않습니다(포커스 전환 중 예외 방지).
    /// </summary>
    function  SetValueText(const AText: string): Boolean; virtual;

    /// <summary>
    ///   그리드가 이 행에 마지막으로 그린 값 텍스트. 인스펙터의 TrackChange 가 현재 값과 비교해
    ///   외부 코드가 값을 바꿨는지 판정하는 데 쓴다(폴링 대체). 에디터는 항목과 수명을 같이 하므로
    ///   여기 두면 항목 해제 시 함께 정리된다.
    /// </summary>
    property DisplayText: string read FDisplayText write FDisplayText;
  end;

  /// <summary>정수/실수/문자열/문자 프로퍼티를 자유 텍스트로 표시·편집하는 기본 에디터.</summary>
  TTextInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>문자열 프로퍼티는 '...' 버튼으로 텍스트 편집창을 연다(줄 사이는 값에서 LF).</summary>
    function  Edit: Boolean; override;
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>인플레이스 편집 컨트롤로 자유 텍스트 입력(iekText)을 쓴다.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>문자열을 프로퍼티 타입으로 변환해 설정한다. 변환할 수 없으면 False.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>열거형 프로퍼티를 드롭다운 목록으로 표시·편집하는 에디터.</summary>
  TEnumInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>드롭다운 항목을 이름순으로 정렬한다(ieaSortValues).</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>인플레이스 편집 컨트롤로 목록에서만 고르는 드롭다운(iekDropDown)을 쓴다.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>열거형의 모든 원소를 이름으로 채우고, 서수를 Objects[] 에 싣는다.</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>열거형 이름 문자열을 서수로 바꿔 설정한다. 알 수 없는 이름이면 False.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>Boolean 프로퍼티 전용 에디터. 값 셀 좌측 체크박스로 토글한다.</summary>
  TBoolInspectorEditor = class(TEnumInspectorEditor)
  public
    /// <summary>값이 비어 있으면 False, 아니면 Boolean 값을 돌려준다.</summary>
    function  Checked: Boolean; override;
    /// <summary>체크 상태를 반전해 설정하고, 설정이 받아들여졌으면 True 를 돌려준다.</summary>
    function  ExtraClick: Boolean; override;
    /// <summary>기본 특성에 체크박스(ieaCheckBox)를 더한다.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    procedure GetValues(AList: TStrings); override;
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>집합(set) 원소 한 개(iikSetElement)를 체크박스로 표시·토글하는 에디터.</summary>
  TSetElementInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>원소가 집합에 포함돼 있으면 True 를 돌려준다. 값이 비어 있으면 False.</summary>
    function  Checked: Boolean; override;
    /// <summary>원소의 포함 여부를 반전해 설정한다.</summary>
    function  ExtraClick: Boolean; override;
    /// <summary>체크박스 특성(ieaCheckBox)만 준다.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>인플레이스 편집 없음(iekNone) — 체크박스로만 편집한다.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>포함 여부를 'True' 또는 'False' 문자열로 돌려준다.</summary>
    function  GetValueText: string; override;
  end;

  /// <summary>
  ///   객체(tkClass)·집합(tkSet) 컨테이너 프로퍼티용 에디터. 직접 편집은 불가하며 하위 전개만 지원한다.
  /// </summary>
  TClassInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>하위 프로퍼티 전개 특성(ieaSubProperties)만 준다.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>직접 편집 불가(iekNone).</summary>
    function  GetEditKind: TInspectorEditKind; override;
  end;

  /// <summary>
  ///   다른 컴포넌트를 가리키는 프로퍼티(PopupMenu·DataSource·FocusControl …) — 델파이처럼 같은 폼의 맞는
  ///   컴포넌트를 목록에서 고른다. 자기 몸의 일부인 컴포넌트(csSubComponent)는 객체처럼 펼쳐 편집한다.
  /// </summary>
  TComponentRefInspectorEditor = class(TInspectorEditor)
  private
    function  EditedComponent: TComponent;
    function  ExternalValue: string;
    function  IsPart: Boolean;
    function  PropertyName: string;
  protected
    /// <summary>선언 타입에 맞는 컴포넌트 가운데 목록에 낼 것인지. 타입이 넓은 프로퍼티는 파생이 좁힌다.</summary>
    function  Accepts(AComponent: TComponent): Boolean; virtual;
    /// <summary>다른 모듈의 컴포넌트는 객체가 없으므로 클래스로 가린다.</summary>
    function  AcceptsClass(AClass: TClass): Boolean; virtual;
  public
    /// <summary>고를 수 있는 컴포넌트 — 편집 중인 컴포넌트의 주인(폼)이 가진 것, 이름순.</summary>
    function  Candidates: TArray<TComponent>;
    function  GetAttributes: TInspectorEditorAttributes; override;
    function  GetEditKind: TInspectorEditKind; override;
    procedure GetValues(AList: TStrings); override;
    /// <summary>다른 모듈을 가리키면 「모듈.이름」.</summary>
    function  GetValueText: string; override;
    /// <summary>이름으로 연결하고, (없음)이면 끊는다.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>PopupMenu — 컨트롤이 띄울 수 있는 메뉴만.</summary>
  TPopupMenuRefEditor = class(TComponentRefInspectorEditor)
  protected
    function  AcceptsClass(AClass: TClass): Boolean; override;
  end;

  /// <summary>Images — 이미지 목록만(TActionList 의 것은 TComponent 로 선언돼 있다).</summary>
  TImagesRefEditor = class(TComponentRefInspectorEditor)
  protected
    function  AcceptsClass(AClass: TClass): Boolean; override;
  end;

  /// <summary>TPageControl.ActivePage — 그 페이지 컨트롤의 페이지만.</summary>
  TActivePageRefEditor = class(TComponentRefInspectorEditor)
  protected
    function  Accepts(AComponent: TComponent): Boolean; override;
    function  AcceptsClass(AClass: TClass): Boolean; override;
  end;

  /// <summary>
  ///   이벤트(tkMethod) 프로퍼티용 에디터. 현재 연결된 메서드 이름을 표시하고, 빈 문자열 입력으로
  ///   해제한다. 목록 채우기(폼 디자이너 연동)는 v1 범위 밖이며 소비자가 확장한다.
  /// </summary>
  TMethodInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>자유 입력 콤보(iekComboText)를 쓴다. 목록은 채우지 않는다(v1).</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>연결된 메서드 이름을 돌려준다. 연결이 없거나 소유자가 컴포넌트가 아니면 빈 문자열.</summary>
    function  GetValueText: string; override;
    /// <summary>빈 문자열이면 연결을 해제한다. 다른 문자열은 받지 않고 False 를 돌려준다.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>
  ///   TColor 프로퍼티 에디터. 값 셀 좌측에 색상칩을 그리고(ieaColorChip), 칩 클릭 또는 ... 버튼으로
  ///   색상 다이얼로그를 연다. 드롭다운에는 색 이름을 채우고 각 항목의 색을 Objects[] 에 실어
  ///   보내므로(컨트롤이 항목별 칩 미리보기를 그린다) 텍스트로도 색을 지정할 수 있다.
  /// </summary>
  TColorInspectorEditor = class(TInspectorEditor)
  private
    FCollectList: TStrings;   // GetValues 콜백 수집 대상(호출 구간에서만 유효)
    procedure CollectColor(const AName: string);
    function  CurrentColor: TColor;
    function  TryTextToColor(const AText: string; out AColor: TColor): Boolean;
  public
    /// <summary>현재 값을 색상칩 색으로 돌려준다.</summary>
    function  ChipColor: TColor; override;
    /// <summary>색상 다이얼로그로 색을 고르고 설정한다. 취소되면 False.</summary>
    function  Edit: Boolean; override;
    /// <summary>색상칩 클릭은 Edit 와 같이 색상 다이얼로그를 연다.</summary>
    function  ExtraClick: Boolean; override;
    /// <summary>색상칩(ieaColorChip)과 다이얼로그(ieaDialog) 특성을 준다.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>색 이름 목록과 자유 입력을 받는 콤보(iekComboText)를 쓴다.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Vcl 에 등록된 색 이름을 채우고, 각 항목의 색을 Objects[] 에 싣는다.</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>현재 색을 ColorToString 형식 문자열로 돌려준다.</summary>
    function  GetValueText: string; override;
    /// <summary>색 이름 또는 $00RRGGBB 문자열을 색으로 바꿔 설정한다. 해석할 수 없으면 False.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>
  ///   TCursor 프로퍼티 에디터. Screen.Cursors 에 등록된 커서 이름을 드롭다운으로 제공한다.
  /// </summary>
  TCursorInspectorEditor = class(TInspectorEditor)
  private
    FCollectList: TStrings;   // GetValues 콜백 수집 대상(호출 구간에서만 유효)
    procedure CollectCursor(const AName: string);
    function  CurrentCursor: TCursor;
    function  TryTextToCursor(const AText: string; out ACursor: TCursor): Boolean;
  public
    /// <summary>등록된 커서만 고르는 드롭다운(iekDropDown)을 쓴다. 자유 입력은 받지 않는다.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Vcl.WinControls 에 등록된 커서 이름을 채우고, 커서 값을 Objects[] 에 싣는다.</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>현재 커서를 CursorToString 형식 이름으로 돌려준다.</summary>
    function  GetValueText: string; override;
    /// <summary>커서 이름을 커서 값으로 바꿔 설정한다. 등록되지 않은 이름이면 False.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>
  ///   TShortCut 프로퍼티 에디터. 자주 쓰는 조합(수식키 × 문자/기능키)을 드롭다운으로 제공하되
  ///   자유 입력도 허용한다(iekComboText). 빈 문자열이면 단축키 없음(0).
  /// </summary>
  TShortCutInspectorEditor = class(TInspectorEditor)
  private
    function  CurrentShortCut: TShortCut;
  public
    /// <summary>자주 쓰는 조합 목록과 자유 입력을 받는 콤보(iekComboText)를 쓴다.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>자주 쓰는 단축키 조합(수식키 × 문자·기능키) 목록을 채운다.</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>현재 단축키를 ShortCutToText 형식 문자열로 돌려준다. 없으면 빈 문자열.</summary>
    function  GetValueText: string; override;
    /// <summary>빈 문자열이면 단축키를 해제(0)한다. 해석할 수 없으면 False.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>
  ///   TFont 프로퍼티 에디터. ... 버튼(또는 더블클릭)으로 폰트 다이얼로그를 열고, 확인 시 대상
  ///   폰트 객체에 Assign 한다(프로퍼티 재대입이 아니다 — TFont 는 참조 프로퍼티).
  /// </summary>
  TFontInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>폰트 다이얼로그로 고른 값을 대상 TFont 에 Assign 한다. 취소되거나 훅이 거부하면 False.</summary>
    function  Edit: Boolean; override;
    /// <summary>다이얼로그(ieaDialog)와 하위 전개(ieaSubProperties) 특성을 준다.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>인플레이스 편집 없음(iekNone) — 다이얼로그로만 편집한다.</summary>
    function  GetEditKind: TInspectorEditKind; override;
  end;

  /// <summary>
  ///   TStrings 프로퍼티 에디터. ... 버튼(또는 더블클릭)으로 문자열 편집 다이얼로그를 연다.
  /// </summary>
  TStringsInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>문자열 편집 다이얼로그로 대상 TStrings 를 그 자리에서 갱신한다. 되쓰기 전에 veto 훅을 거친다.</summary>
    function  Edit: Boolean; override;
    /// <summary>다이얼로그 특성(ieaDialog)만 준다.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>인플레이스 편집 없음(iekNone).</summary>
    function  GetEditKind: TInspectorEditKind; override;
  end;

  /// <summary>
  ///   TGraphic(TBitmap/TIcon/TPngImage…) 프로퍼티 에디터. ... 버튼(또는 더블클릭)으로 그래픽
  ///   편집 다이얼로그를 연다. 클래스 상속 체인 매칭으로 모든 TGraphic 파생이 이 에디터를 쓴다.
  /// </summary>
  TGraphicInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>그래픽 편집 다이얼로그로 대상 TGraphic 을 그 자리에서 갱신한다. 되쓰기 전에 veto 훅을 거친다.</summary>
    function  Edit: Boolean; override;
    /// <summary>다이얼로그 특성(ieaDialog)만 준다.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>인플레이스 편집 없음(iekNone).</summary>
    function  GetEditKind: TInspectorEditKind; override;
  end;

  /// <summary>
  ///   기반 라이브러리의 그림(<c>Vcl.Base.Graphics.TPicture</c>) 프로퍼티 에디터 — TImage.Picture, 폼의
  ///   MDIBackground. 값은 그림의 파일 이름이고, ... 버튼으로 그래픽 편집 다이얼로그를 연다.
  /// </summary>
  TPictureInspectorEditor = class(TInspectorEditor)
  public
    function  Edit: Boolean; override;
    function  GetAttributes: TInspectorEditorAttributes; override;
    function  GetEditKind: TInspectorEditKind; override;
    function  GetValueText: string; override;
  end;

  /// <summary>
  ///   TCollection 프로퍼티 에디터. TCollection.Items[] 는 RTTI 프로퍼티가 아니라 RTTI 전개로
  ///   접근할 수 없으므로, ... 버튼(또는 더블클릭)으로 전용 컬렉션 다이얼로그를 연다
  ///   (Delphi IDE 의 컬렉션 편집기 상당). 클래스 상속 체인 매칭으로 TOwnedCollection 등
  ///   모든 TCollection 파생이 이 에디터를 쓴다.
  /// </summary>
  TCollectionInspectorEditor = class(TInspectorEditor)
  protected
    function  CurrentCollection: TCollection;
  public
    /// <summary>컬렉션 편집 다이얼로그를 연다. 다이얼로그가 직접 편집하며, 열기 전에 veto 훅을 한 번 태운다.</summary>
    function  Edit: Boolean; override;
    /// <summary>다이얼로그 특성(ieaDialog)만 준다.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>인플레이스 편집 없음(iekNone).</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>'(클래스명, 개수)' 형식으로 표시한다. 컬렉션이 아니면 기본 텍스트.</summary>
    function  GetValueText: string; override;
  end;

/// <summary>ATypeInfo 와 정확히 일치하는 타입에 사용할 에디터 클래스를 등록한다.</summary>
procedure RegisterInspectorEditor(ATypeInfo: PTypeInfo; AEditorClass: TInspectorEditorClass); overload;
/// <summary>AClass(또는 그 하위 클래스)의 tkClass 프로퍼티에 사용할 에디터 클래스를 등록한다.</summary>
procedure RegisterInspectorEditor(AClass: TClass; AEditorClass: TInspectorEditorClass); overload;
/// <summary>
///   델파이의 <c>RegisterPropertyEditor</c>: 형이 ATypeInfo(클래스 형이면 그 하위 클래스 포함)인 프로퍼티 가운데,
///   AComponentClass(nil: 아무 클래스, 하위 클래스 포함)의 APropertyName(빈 문자열: 아무 이름)에 쓸 에디터를 등록한다.
///   형·클래스 등록보다 우선하며, 이름을 준 것, 더 가까운 컴포넌트 클래스, 나중에 등록한 것 순으로 이긴다.
///   패키지가 내려가면 그 패키지의 등록은 모두 없어진다.
/// </summary>
procedure RegisterPropertyEditor(ATypeInfo: PTypeInfo; AComponentClass: TClass; const APropertyName: string;
  AEditorClass: TInspectorEditorClass);
/// <summary>
///   PropTypeInfo 가 없는 항목(수동 소스 항목, T11)에 사용할 전역 폴백 에디터를 등록한다.
///   등록하지 않으면 TTextInspectorEditor 가 기본 폴백이다.
/// </summary>
procedure RegisterFallbackInspectorEditor(AEditorClass: TInspectorEditorClass);
/// <summary>
///   항목에 맞는 에디터 클래스를 찾습니다.
///   우선순위: ① 정확한 PTypeInfo → ② 클래스 상속 체인(가장 가까운 조상) → ③ TypeKind 기본.
///   AItem.PropTypeInfo 가 nil 이어도(수동 소스 항목) 죽지 않고 폴백을 반환한다.
/// </summary>
function FindInspectorEditorClass(AItem: TInspectorItem): TInspectorEditorClass;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Vcl.FormFile,
  Vcl.WinControls,
  Vcl.Menus,
  Vcl.Dialogs,
  System.Lang,
  Vcl.DialogService,
  Vcl.Controls,
  Vcl.ImgList,
  Vcl.PageControl,
  Vcl.Inspector.Rtti,
  Vcl.Inspector.Dialogs;
{$ENDREGION}

resourcestring
  SInspectorItemCount = '(%s, %d개)';

type
  TPropertyEditorEntry = record
    TypeInfo: PTypeInfo;
    ComponentClass: TClass;
    PropertyName: string;
    EditorClass: TInspectorEditorClass;
  end;

var
  { a type's (a class's) registrations, the last one the editor: a package that took over one and goes gives it
    back }
  GClassEditors: TDictionary<TClass, TArray<TInspectorEditorClass>>;
  GFallbackEditorClass: TInspectorEditorClass;
  GPropertyEditors: TArray<TPropertyEditorEntry>;
  GTypeEditors: TDictionary<PTypeInfo, TArray<TInspectorEditorClass>>;

procedure RegisterInspectorEditor(ATypeInfo: PTypeInfo; AEditorClass: TInspectorEditorClass);
begin
  var Editors: TArray<TInspectorEditorClass> := nil;
  GTypeEditors.TryGetValue(ATypeInfo, Editors);
  GTypeEditors.AddOrSetValue(ATypeInfo, Editors + [AEditorClass]);
end;

procedure RegisterInspectorEditor(AClass: TClass; AEditorClass: TInspectorEditorClass);
begin
  var Editors: TArray<TInspectorEditorClass> := nil;
  GClassEditors.TryGetValue(AClass, Editors);
  GClassEditors.AddOrSetValue(AClass, Editors + [AEditorClass]);
end;

procedure RegisterPropertyEditor(ATypeInfo: PTypeInfo; AComponentClass: TClass; const APropertyName: string;
  AEditorClass: TInspectorEditorClass);
begin
  var Entry: TPropertyEditorEntry;
  Entry.TypeInfo := ATypeInfo;
  Entry.ComponentClass := AComponentClass;
  Entry.PropertyName := APropertyName;
  Entry.EditorClass := AEditorClass;
  GPropertyEditors := GPropertyEditors + [Entry];
end;

function ClassDepth(AClass: TClass): Integer;
begin
  Result := 0;
  while Assigned(AClass) do
  begin
    Inc(Result);
    AClass := AClass.ClassParent;
  end;
end;

{ RegisterPropertyEditor's for the item, nil none }
function PropertyEditorFor(AItem: TInspectorItem): TInspectorEditorClass;
begin
  Result := nil;
  var Best := -1;
  for var Entry in GPropertyEditors do
  begin
    if Entry.TypeInfo <> AItem.PropTypeInfo then
      if (Entry.TypeInfo = nil) or (Entry.TypeInfo^.Kind <> tkClass) or (AItem.PropTypeInfo^.Kind <> tkClass) or
        not GetTypeData(AItem.PropTypeInfo)^.ClassType.InheritsFrom(GetTypeData(Entry.TypeInfo)^.ClassType) then
        Continue;
    if Assigned(Entry.ComponentClass) and
      not (Assigned(AItem.Instance) and AItem.Instance.InheritsFrom(Entry.ComponentClass)) then
      Continue;
    if (Entry.PropertyName <> '') and not SameText(Entry.PropertyName, AItem.Name) then
      Continue;
    var Score := ClassDepth(Entry.ComponentClass);
    if Entry.PropertyName <> '' then
      Inc(Score, 1000);
    if Score >= Best then
    begin
      Best := Score;
      Result := Entry.EditorClass;
    end;
  end;
end;

{ AEditors without the ones in AModule }
function EditorsOutside(const AEditors: TArray<TInspectorEditorClass>; AModule: HMODULE): TArray<TInspectorEditorClass>;
begin
  Result := nil;
  for var Editor in AEditors do
    if not InModule(Editor, AModule) then
      Result := Result + [Editor];
end;

{ a package going: its editors and the ones registered for its types forgotten - they point into its image }
procedure InspectorEditorsModuleUnload(AModule: HMODULE);
begin
  for var Info in GTypeEditors.Keys.ToArray do
  begin
    var Kept: TArray<TInspectorEditorClass> := nil;
    if not InModule(Info, AModule) then
      Kept := EditorsOutside(GTypeEditors[Info], AModule);
    if Length(Kept) = 0 then
      GTypeEditors.Remove(Info)
    else
      GTypeEditors[Info] := Kept;
  end;
  for var Key in GClassEditors.Keys.ToArray do
  begin
    var Kept: TArray<TInspectorEditorClass> := nil;
    if not InModule(Key, AModule) then
      Kept := EditorsOutside(GClassEditors[Key], AModule);
    if Length(Kept) = 0 then
      GClassEditors.Remove(Key)
    else
      GClassEditors[Key] := Kept;
  end;
  var Entries: TArray<TPropertyEditorEntry> := nil;
  for var Entry in GPropertyEditors do
    if not InModule(Entry.EditorClass, AModule) and
      not (Assigned(Entry.TypeInfo) and InModule(Entry.TypeInfo, AModule)) and
      not (Assigned(Entry.ComponentClass) and InModule(Entry.ComponentClass, AModule)) then
      Entries := Entries + [Entry];
  GPropertyEditors := Entries;
  if Assigned(GFallbackEditorClass) and InModule(GFallbackEditorClass, AModule) then
    GFallbackEditorClass := nil;
end;

procedure RegisterFallbackInspectorEditor(AEditorClass: TInspectorEditorClass);
begin
  GFallbackEditorClass := AEditorClass;
end;

function FindInspectorEditorClass(AItem: TInspectorItem): TInspectorEditorClass;
begin
  Result := nil;

  if AItem.Kind = iikCategory then
  begin
    Exit;
  end;

  if AItem.Kind = iikSetElement then
  begin
    Result := TSetElementInspectorEditor;
    Exit;
  end;

  if AItem.Kind = iikEvent then
  begin
    Result := TMethodInspectorEditor;
    Exit;
  end;

  if not Assigned(AItem.PropTypeInfo) then
  begin
    if Assigned(GFallbackEditorClass) then
    begin
      Result := GFallbackEditorClass;
    end
    else
    begin
      Result := TTextInspectorEditor;
    end;

    Exit;
  end;

  Result := PropertyEditorFor(AItem);
  if Assigned(Result) then
  begin
    Exit;
  end;

  var LEditors: TArray<TInspectorEditorClass>;
  if GTypeEditors.TryGetValue(AItem.PropTypeInfo, LEditors) then
  begin
    Exit(LEditors[High(LEditors)]);
  end;

  if AItem.PropTypeInfo.Kind = tkClass then
  begin
    var LClass := GetTypeData(AItem.PropTypeInfo)^.ClassType;
    while Assigned(LClass) do
    begin
      if GClassEditors.TryGetValue(LClass, LEditors) then
      begin
        Exit(LEditors[High(LEditors)]);
      end;

      LClass := LClass.ClassParent;
    end;

    Result := TClassInspectorEditor;
    Exit;
  end;

  case AItem.PropTypeInfo.Kind of
    tkBool:
      Result := TBoolInspectorEditor;
    tkEnumeration:
      begin
        if AItem.PropTypeInfo = TypeInfo(Boolean) then
        begin
          Result := TBoolInspectorEditor;
        end
        else
        begin
          Result := TEnumInspectorEditor;
        end;
      end;
    tkSet:
      begin
        Result := TClassInspectorEditor;
      end;
  else
    Result := TTextInspectorEditor;
  end;
end;

{$REGION 'TInspectorEditor'}
constructor TInspectorEditor.Create(AInspector: TComponent; AItem: TInspectorItem;
  const ASource: IInspectorSource; AHook: TInspectorSetValueHook);
begin
  inherited Create;
  FInspector := AInspector;
  FItem := AItem;
  FSource := ASource;
  FHook := AHook;
end;

function TInspectorEditor.AllowDialogChange: Boolean;
begin
  Result := True;
  if not Assigned(FHook) then
  begin
    Exit;
  end;

  // 참조 프로퍼티라 값을 재대입하지는 않는다 — 훅에는 현재 객체를 담은 TValue 를 넘겨
  // 거부(False) 여부만 판단하게 한다.
  var LValue := GetValue;
  Result := FHook(FItem, LValue);
end;

function TInspectorEditor.Checked: Boolean;
begin
  Result := False;
end;

function TInspectorEditor.ChipColor: TColor;
begin
  Result := clNone;
end;

function TInspectorEditor.DrawValueItem(AD2D: TD2DCanvas; AIndex: Integer;
  const AText: string; const ARect: TRect; ATextColor: TColor): Boolean;
begin
  // 기본 에디터는 값이 그림이 아니다 — 기본 렌더에 맡긴다.
  Result := False;
end;

function TInspectorEditor.Edit: Boolean;
begin
  Result := False;
end;

function TInspectorEditor.ExtraClick: Boolean;
begin
  Result := False;
end;

function TInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [];
end;

function TInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;

function TInspectorEditor.GetValue: TValue;
begin
  Result := FSource.GetValue(FItem);
end;

procedure TInspectorEditor.GetValues(AList: TStrings);
begin
  // 기본: 드롭다운 없음(하위 클래스가 필요 시 재정의)
end;

function TInspectorEditor.GetValueText: string;
begin
  Result := FSource.GetValueText(FItem);
end;

function TInspectorEditor.SetValueRaw(const AValue: TValue): Boolean;
begin
  Result := False;
  var LValue := AValue;
  if Assigned(FHook) then
  begin
    if not FHook(FItem, LValue) then
    begin
      Exit;
    end;
  end;

  Result := FSource.SetValue(FItem, LValue);
end;

function TInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;   // 기본: 텍스트로부터 변환 불가(하위 클래스가 재정의)
end;
{$ENDREGION}

{$REGION 'TTextInspectorEditor'}
function TTextInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [];
  if Assigned(Item.PropTypeInfo) and (Item.PropTypeInfo.Kind in [tkUString, tkString]) then
  begin
    Result := [ieaDialog];
  end;
end;

function TTextInspectorEditor.Edit: Boolean;
begin
  Result := False;
  if (not Assigned(Item.PropTypeInfo)) or (not (Item.PropTypeInfo.Kind in [tkUString, tkString])) then
  begin
    Exit;
  end;

  // 창은 줄 단위로 고친다. 값은 플랫폼의 줄바꿈과 무관하게 줄 사이를 LF 로 둔다(.form 과 같다).
  // 값이 비어 있어도 연다(빈 문자열을 처음 채우는 경우).
  var LValue := GetValue;
  var LLines := TStringList.Create;
  try
    if not LValue.IsEmpty then
    begin
      LLines.Text := LValue.AsString;
    end;
    if not TInspectorStringsDialog.Execute(LLines) then
    begin
      Exit;
    end;

    var LText := '';
    for var I := 0 to LLines.Count - 1 do
    begin
      LText := LText + (if I > 0 then #10 else '') + LLines[I];
    end;

    Result := SetValueRaw(TValue.From<string>(LText));
  finally
    LLines.Free;
  end;
end;

function TTextInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekText;
end;

function TTextInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  if not Assigned(Item.PropTypeInfo) then
  begin
    Exit;
  end;

  case Item.PropTypeInfo.Kind of
    tkInteger, tkInt64:
      begin
        var LIntValue: Int64;
        if not TryStrToInt64(AText, LIntValue) then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<Int64>(LIntValue));
      end;
    tkFloat:
      begin
        var LFloatValue: Double;
        if not TryStrToFloat(AText, LFloatValue) then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<Double>(LFloatValue));
      end;
    tkUString, tkString:
      begin
        Result := SetValueRaw(TValue.From<string>(AText));
      end;
    tkChar, tkWChar:
      begin
        if Length(AText) <> 1 then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<Char>(AText[1]));
      end;
  end;
end;
{$ENDREGION}

{$REGION 'TEnumInspectorEditor'}
function TEnumInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaSortValues];
end;

function TEnumInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekDropDown;
end;

procedure TEnumInspectorEditor.GetValues(AList: TStrings);
begin
  if not Assigned(Item.PropTypeInfo) then
  begin
    Exit;
  end;

  var LTypeData := GetTypeData(Item.PropTypeInfo);
  if not Assigned(LTypeData) then
  begin
    Exit;
  end;

  for var I := LTypeData.MinValue to LTypeData.MaxValue do
  begin
    AList.AddObject(GetEnumName(Item.PropTypeInfo, I), TObject(NativeInt(I)));
  end;
end;

function TEnumInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  if not Assigned(Item.PropTypeInfo) then
  begin
    Exit;
  end;

  var LOrdinal := GetEnumValue(Item.PropTypeInfo, AText);
  if LOrdinal < 0 then
  begin
    Exit;
  end;

  Result := SetValueRaw(TValue.FromOrdinal(Item.PropTypeInfo, LOrdinal));
end;
{$ENDREGION}

{$REGION 'TBoolInspectorEditor'}
function TBoolInspectorEditor.Checked: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := LValue.AsBoolean;
end;

function TBoolInspectorEditor.ExtraClick: Boolean;
begin
  Result := SetValueRaw(TValue.FromOrdinal(Item.PropTypeInfo, Ord(not Checked)));
end;

function TBoolInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := inherited GetAttributes + [ieaCheckBox];
end;

procedure TBoolInspectorEditor.GetValues(AList: TStrings);
begin
  AList.Add('False');
  AList.Add('True');
end;

function TBoolInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  if SameText(AText, 'True') then
    Exit(SetValueRaw(TValue.FromOrdinal(Item.PropTypeInfo, 1)));
  if SameText(AText, 'False') then
    Exit(SetValueRaw(TValue.FromOrdinal(Item.PropTypeInfo, 0)));
  Result := False;
end;
{$ENDREGION}

{$REGION 'TSetElementInspectorEditor'}
function TSetElementInspectorEditor.Checked: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := LValue.AsBoolean;
end;

function TSetElementInspectorEditor.ExtraClick: Boolean;
begin
  Result := SetValueRaw(TValue.From<Boolean>(not Checked));
end;

function TSetElementInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaCheckBox];
end;

function TSetElementInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;

function TSetElementInspectorEditor.GetValueText: string;
begin
  Result := BoolToStr(Checked, True);
end;
{$ENDREGION}

{$REGION 'TClassInspectorEditor'}
function TClassInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaSubProperties];
end;

function TClassInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;
{$ENDREGION}

{$REGION 'TMethodInspectorEditor'}
function TMethodInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;
end;

function TMethodInspectorEditor.GetValueText: string;
begin
  Result := '';
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  { 주의: <b>메서드 포인터만</b> TMethod 다 — 익명 메서드 이벤트(reference to)는 인터페이스라
    AsType<TMethod> 가 형 변환 오류를 낸다(그리는 도중이면 인스펙터가 죽는다). 원시 값을 직접 꺼낸다. }
  if (LValue.Kind <> tkMethod) or (LValue.DataSize <> SizeOf(TMethod)) then
  begin
    Exit;
  end;

  var LMethod: TMethod;
  LValue.ExtractRawData(@LMethod);
  if not Assigned(LMethod.Code) then
  begin
    Exit;
  end;

  var LComponent: TComponent := nil;
  if Item.Instance is TComponent then
  begin
    LComponent := TComponent(Item.Instance);
  end;

  if not Assigned(LComponent) then
  begin
    Exit;
  end;

  if Assigned(LComponent.Owner) then
  begin
    Result := LComponent.Owner.MethodName(LMethod.Code);
  end
  else
  begin
    Result := LComponent.MethodName(LMethod.Code);
  end;
end;

function TMethodInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  if AText <> '' then
  begin
    Exit;   // v1: 메서드 지정(자동완성)은 미지원 — 클리어만 지원(폼 디자이너 연동은 소비자가 확장)
  end;

  var LEmpty: TMethod;
  LEmpty.Code := nil;
  LEmpty.Data := nil;
  Result := SetValueRaw(TValue.From<TMethod>(LEmpty));
end;
{$ENDREGION}

{$REGION 'TColorInspectorEditor'}
function TColorInspectorEditor.ChipColor: TColor;
begin
  Result := CurrentColor;
end;

procedure TColorInspectorEditor.CollectColor(const AName: string);
begin
  if not Assigned(FCollectList) then
  begin
    Exit;
  end;

  var LColor: TColor;
  if not TryTextToColor(AName, LColor) then
  begin
    Exit;
  end;

  // 항목별 칩 미리보기용 — 컨트롤(TInspectorComboEdit.InitDropItem)이 Objects[] 의 색을 읽는다.
  FCollectList.AddObject(AName, TObject(NativeInt(LColor)));
end;

function TColorInspectorEditor.CurrentColor: TColor;
begin
  Result := clNone;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := TColor(LValue.AsOrdinal);
end;

function TColorInspectorEditor.Edit: Boolean;
begin
  { 주의: 자체 색 대화상자를 쓴다 — 속성 편집기는 인스펙터 안에서 열리므로 OS 창(밝기만 테마를
    따르는)보다 테마가 완전히 맞는 쪽이 맞다. }
  var LColor := CurrentColor;
  Result := TDialogService.SelectColor(LColor) and SetValueRaw(TValue.From<TColor>(LColor));
end;

function TColorInspectorEditor.ExtraClick: Boolean;
begin
  Result := Edit;   // 색상칩 클릭 = ... 버튼과 동일(색상 다이얼로그)
end;

function TColorInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaColorChip, ieaDialog];
end;

function TColorInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;   // 색 이름 목록 + 자유 입력($00RRGGBB)
end;

procedure TColorInspectorEditor.GetValues(AList: TStrings);
begin
  if not Assigned(AList) then
  begin
    Exit;
  end;

  FCollectList := AList;
  try
    Vcl.Graphics.GetColorValues(CollectColor);
  finally
    FCollectList := nil;
  end;
end;

function TColorInspectorEditor.GetValueText: string;
begin
  Result := ColorToString(CurrentColor);
end;

function TColorInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  var LColor: TColor;
  if not TryTextToColor(AText, LColor) then
  begin
    Exit;   // StringToColor 는 실패 시 예외를 던진다 — 반드시 가드한 경로로만 변환한다.
  end;

  Result := SetValueRaw(TValue.From<TColor>(LColor));
end;

function TColorInspectorEditor.TryTextToColor(const AText: string; out AColor: TColor): Boolean;
begin
  Result := False;
  AColor := clNone;

  var LText := AText.Trim;
  if LText = '' then
  begin
    Exit;
  end;

  var LIdent: Integer := 0;
  if IdentToColor(LText, LIdent) then
  begin
    AColor := TColor(LIdent);
    Result := True;
    Exit;
  end;

  // clXxx 식별자가 아니면 숫자($00RRGGBB / 10진)로 해석한다.
  var LNumber: Integer := 0;
  Result := TryStrToInt(LText, LNumber);
  if Result then
  begin
    AColor := TColor(LNumber);
  end;
end;
{$ENDREGION}

{$REGION 'TCursorInspectorEditor'}
procedure TCursorInspectorEditor.CollectCursor(const AName: string);
begin
  if not Assigned(FCollectList) then
  begin
    Exit;
  end;

  var LCursor: TCursor;
  if not TryTextToCursor(AName, LCursor) then
  begin
    Exit;
  end;

  FCollectList.AddObject(AName, TObject(NativeInt(LCursor)));
end;

function TCursorInspectorEditor.CurrentCursor: TCursor;
begin
  Result := crDefault;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := TCursor(LValue.AsOrdinal);
end;

function TCursorInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekDropDown;   // 등록된 커서만 유효 — 자유 입력 금지
end;

procedure TCursorInspectorEditor.GetValues(AList: TStrings);
begin
  if not Assigned(AList) then
  begin
    Exit;
  end;

  FCollectList := AList;
  try
    Vcl.WinControls.GetCursorValues(CollectCursor);
  finally
    FCollectList := nil;
  end;
end;

function TCursorInspectorEditor.GetValueText: string;
begin
  Result := CursorToString(CurrentCursor);
end;

function TCursorInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  var LCursor: TCursor;
  if not TryTextToCursor(AText, LCursor) then
  begin
    Exit;   // StringToCursor 는 미등록 이름에 예외/이상값을 준다 — 가드한 경로로만 변환한다.
  end;

  Result := SetValueRaw(TValue.From<TCursor>(LCursor));
end;

function TCursorInspectorEditor.TryTextToCursor(const AText: string; out ACursor: TCursor): Boolean;
begin
  Result := False;
  ACursor := crDefault;

  var LText := AText.Trim;
  if LText = '' then
  begin
    Exit;
  end;

  var LIdent: Integer := 0;
  if IdentToCursor(LText, LIdent) then
  begin
    ACursor := TCursor(LIdent);
    Result := True;
    Exit;
  end;

  var LNumber: Integer := 0;
  Result := TryStrToInt(LText, LNumber) and (LNumber >= Low(TCursor)) and (LNumber <= High(TCursor));
  if Result then
  begin
    ACursor := TCursor(LNumber);
  end;
end;
{$ENDREGION}

{$REGION 'TShortCutInspectorEditor'}
function TShortCutInspectorEditor.CurrentShortCut: TShortCut;
begin
  Result := 0;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := TShortCut(LValue.AsOrdinal);
end;

function TShortCutInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;   // 자주 쓰는 조합 목록 + 자유 입력('Ctrl+Shift+P')
end;

procedure TShortCutInspectorEditor.GetValues(AList: TStrings);
const
  // 수식키 조합 — 없음/Ctrl/Shift/Alt 및 그 조합.
  MODIFIERS: array[0..7] of TShortCut = (
    0,
    scCtrl,
    scShift,
    scAlt,
    scCtrl or scShift,
    scCtrl or scAlt,
    scShift or scAlt,
    scCtrl or scShift or scAlt
  );
  // 기능키·편집키 — 문자키(A~Z)는 아래에서 따로 채운다.
  KEYS: array[0..21] of Word = (
    VK_F1, VK_F2, VK_F3, VK_F4, VK_F5, VK_F6,
    VK_F7, VK_F8, VK_F9, VK_F10, VK_F11, VK_F12,
    VK_INSERT, VK_DELETE, VK_BACK, VK_TAB, VK_RETURN, VK_ESCAPE,
    VK_SPACE, VK_HOME, VK_END, VK_PRIOR
  );
begin
  if not Assigned(AList) then
  begin
    Exit;
  end;

  AList.Add('');   // 단축키 없음(0)

  for var I := Low(MODIFIERS) to High(MODIFIERS) do
  begin
    for var LKey := Ord('A') to Ord('Z') do
    begin
      var LText := ShortCutToText(TShortCut(LKey) or MODIFIERS[I]);
      if LText <> '' then
      begin
        AList.Add(LText);
      end;
    end;

    for var J := Low(KEYS) to High(KEYS) do
    begin
      var LText := ShortCutToText(TShortCut(KEYS[J]) or MODIFIERS[I]);
      if LText <> '' then
      begin
        AList.Add(LText);
      end;
    end;
  end;
end;

function TShortCutInspectorEditor.GetValueText: string;
begin
  Result := ShortCutToText(CurrentShortCut);
end;

function TShortCutInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;

  var LText := AText.Trim;
  if LText = '' then
  begin
    Result := SetValueRaw(TValue.From<TShortCut>(0));   // 단축키 해제
    Exit;
  end;

  var LShortCut := TextToShortCut(LText);
  if LShortCut = 0 then
  begin
    Exit;   // 해석 불가 — 값을 바꾸지 않는다(예외를 던지지 않는다)
  end;

  Result := SetValueRaw(TValue.From<TShortCut>(LShortCut));
end;
{$ENDREGION}

{$REGION 'TFontInspectorEditor'}
function TFontInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) then
  begin
    Exit;
  end;

  if not (LValue.AsObject is TFont) then
  begin
    Exit;
  end;

  var LFont := TFont(LValue.AsObject);
  var LPicked := TFont.Create;
  try
    LPicked.Assign(LFont);
    if not TDialogService.SelectFont(LPicked) then
    begin
      Exit;
    end;

    // 주의: Assign 은 SetValueRaw 를 거치지 않는다 — veto 훅(OnItemSetValue)을 명시 호출해야
    //   소비자의 잠금이 뚫리지 않는다.
    if not AllowDialogChange then
    begin
      Exit;
    end;

    // 주의: 프로퍼티 재대입이 아니라 대상 폰트 객체에 Assign — TFont 는 참조 프로퍼티다.
    LFont.Assign(LPicked);
    Result := True;
  finally
    LPicked.Free;
  end;
end;

function TFontInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog, ieaSubProperties];
end;

function TFontInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;   // 인플레이스 편집 없음 — 다이얼로그로만 편집
end;
{$ENDREGION}

{$REGION 'TComponentRefInspectorEditor'}
type
  { an item's owner (a collection item's component) }
  TPersistentAccess = class(TPersistent);

function TComponentRefInspectorEditor.EditedComponent: TComponent;
begin
  var LCurrent: TObject := Item.Instance;
  while Assigned(LCurrent) and not (LCurrent is TComponent) and (LCurrent is TPersistent) do
  begin
    LCurrent := TPersistentAccess(LCurrent).GetOwner;
  end;

  Result := if LCurrent is TComponent then TComponent(LCurrent) else nil;
end;

function TComponentRefInspectorEditor.IsPart: Boolean;
begin
  var LValue := GetValue;
  Result := (LValue.TypeInfo <> nil) and (LValue.AsObject is TComponent) and
    (csSubComponent in TComponent(LValue.AsObject).ComponentStyle);
end;

function TComponentRefInspectorEditor.Accepts(AComponent: TComponent): Boolean;
begin
  Result := AcceptsClass(AComponent.ClassType);
end;

function TComponentRefInspectorEditor.AcceptsClass(AClass: TClass): Boolean;
begin
  Result := True;
end;

function TComponentRefInspectorEditor.PropertyName: string;
begin
  Result := if Assigned(Item.RttiProp) then Item.RttiProp.Name else Item.Name;
end;

function TComponentRefInspectorEditor.ExternalValue: string;
begin
  var LValue := GetValue;
  Result := '';
  if (LValue.TypeInfo <> nil) and (LValue.AsObject = nil) then
  begin
    Result := FormExternalRefs.Value(Item.Instance, PropertyName);
  end;
end;

function TComponentRefInspectorEditor.GetValueText: string;
begin
  Result := ExternalValue;
  if Result = '' then
  begin
    Result := inherited GetValueText;
  end;
end;

function TComponentRefInspectorEditor.Candidates: TArray<TComponent>;
begin
  Result := nil;
  var LEdited := EditedComponent;
  if (LEdited = nil) or (Item.PropTypeInfo = nil) then
  begin
    Exit;
  end;

  var LRoot := if Assigned(LEdited.Owner) then LEdited.Owner else LEdited;
  var LWanted := GetTypeData(Item.PropTypeInfo)^.ClassType;
  var LNames := TStringList.Create;
  try
    for var I := 0 to LRoot.ComponentCount - 1 do
    begin
      var LComponent := LRoot.Components[I];
      if (LComponent <> LEdited) and (LComponent.Name <> '') and LComponent.InheritsFrom(LWanted) and Accepts(LComponent) then
      begin
        LNames.AddObject(LComponent.Name, LComponent);
      end;
    end;

    LNames.Sort;
    SetLength(Result, LNames.Count);
    for var I := 0 to LNames.Count - 1 do
    begin
      Result[I] := TComponent(LNames.Objects[I]);
    end;
  finally
    LNames.Free;
  end;
end;

function TComponentRefInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [];
  if IsPart then
  begin
    Include(Result, ieaSubProperties);
  end;
end;

function TComponentRefInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := if IsPart then iekNone else iekDropDown;
end;

procedure TComponentRefInspectorEditor.GetValues(AList: TStrings);
begin
  AList.Add(SRes(@SInspectorValueNone));
  for var LComponent in Candidates do
  begin
    AList.AddObject(LComponent.Name, LComponent);
  end;

  var LEdited := EditedComponent;
  if Assigned(FormModuleMembers) and Assigned(LEdited) and (Item.PropTypeInfo <> nil) then
  begin
    var LWanted := GetTypeData(Item.PropTypeInfo)^.ClassType;
    for var LMember in FormModuleMembers(LEdited) do
    begin
      if LMember.ComponentClass.InheritsFrom(LWanted) and AcceptsClass(LMember.ComponentClass) then
      begin
        AList.Add(LMember.Reference);
      end;
    end;
  end;
end;

function TComponentRefInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  var LChosen: TComponent := nil;
  var LEdited := EditedComponent;
  var LRoot: TComponent := nil;
  if Assigned(LEdited) then
  begin
    LRoot := if Assigned(LEdited.Owner) then LEdited.Owner else LEdited;
  end;

  var LExternal := '';
  if (Pos('.', AText) > 0) and Assigned(FormModuleMembers) and Assigned(LEdited) then
  begin
    for var LMember in FormModuleMembers(LEdited) do
    begin
      if SameText(LMember.Reference, AText) then
      begin
        LExternal := LMember.Reference;
      end;
    end;

    if LExternal = '' then
    begin
      Exit;
    end;
  end
  else if not SameText(AText, SRes(@SInspectorValueNone)) and (AText <> '') then
  begin
    for var LComponent in Candidates do
    begin
      if SameText(LComponent.Name, AText) then
      begin
        LChosen := LComponent;
      end;
    end;

    if LChosen = nil then
    begin
      Exit;
    end;
  end;

  { 이름을 먼저 두고 값을 쓴다 — 값을 쓰면 디자이너가 곧바로 폼 파일 글을 만든다 }
  var LBefore := FormExternalRefs.Value(Item.Instance, PropertyName);
  FormExternalRefs.Put(Item.Instance, LRoot, PropertyName, LExternal);
  var LValue: TValue;
  TValue.Make(@LChosen, Item.PropTypeInfo, LValue);
  Result := SetValueRaw(LValue);
  if not Result then
  begin
    FormExternalRefs.Put(Item.Instance, LRoot, PropertyName, LBefore);
  end;
end;

function TPopupMenuRefEditor.AcceptsClass(AClass: TClass): Boolean;
begin
  Result := AClass.GetInterfaceEntry(IControlContextMenu) <> nil;
end;

function TImagesRefEditor.AcceptsClass(AClass: TClass): Boolean;
begin
  Result := AClass.InheritsFrom(TImageList);
end;

function TActivePageRefEditor.Accepts(AComponent: TComponent): Boolean;
begin
  Result := (AComponent is TPageTabSheet) and (TPageTabSheet(AComponent).PageControl = Item.Instance);
end;

function TActivePageRefEditor.AcceptsClass(AClass: TClass): Boolean;
begin
  Result := False;
end;
{$ENDREGION}

{$REGION 'TStringsInspectorEditor'}
function TStringsInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) then
  begin
    Exit;
  end;

  if not (LValue.AsObject is TStrings) then
  begin
    Exit;
  end;

  // 대상 객체를 그 자리에서 갱신한다(TStrings 는 참조 프로퍼티).
  // 되쓰기 직전 veto 훅(OnItemSetValue)을 태운다 — Assign 은 SetValueRaw 를 거치지 않는다.
  Result := TInspectorStringsDialog.Execute(TStrings(LValue.AsObject),
    function: Boolean
    begin
      Result := AllowDialogChange;
    end);
end;

function TStringsInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TStringsInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;
{$ENDREGION}

{$REGION 'TGraphicInspectorEditor'}
function TGraphicInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) then
  begin
    Exit;
  end;

  if not (LValue.AsObject is TGraphic) then
  begin
    Exit;
  end;

  // 되쓰기 직전 veto 훅(OnItemSetValue)을 태운다 — Assign 은 SetValueRaw 를 거치지 않는다.
  Result := TInspectorGraphicDialog.Execute(TGraphic(LValue.AsObject),
    function: Boolean
    begin
      Result := AllowDialogChange;
    end);
end;

function TGraphicInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TGraphicInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;
{$ENDREGION}

{$REGION 'TPictureInspectorEditor'}
function TPictureInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) or not (LValue.AsObject is Vcl.Base.Graphics.TPicture) then
  begin
    Exit;
  end;

  // 되쓰기 직전 veto 훅(OnItemSetValue)을 태운다 — Assign 은 SetValueRaw 를 거치지 않는다.
  Result := TInspectorGraphicDialog.Execute(Vcl.Base.Graphics.TPicture(LValue.AsObject),
    function: Boolean
    begin
      Result := AllowDialogChange;
    end);
end;

function TPictureInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TPictureInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;

function TPictureInspectorEditor.GetValueText: string;
begin
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) or not (LValue.AsObject is Vcl.Base.Graphics.TPicture) then
  begin
    Exit(inherited GetValueText);
  end;

  var LPicture := Vcl.Base.Graphics.TPicture(LValue.AsObject);
  if LPicture.Empty then
    Result := SRes(@SInspectorValueNone)
  else if LPicture.SourceName <> '' then
    Result := ExtractFileName(LPicture.SourceName.Replace('/', '\'))
  else
    Result := '(' + LPicture.ClassName + ')';
end;
{$ENDREGION}

{$REGION 'TCollectionInspectorEditor'}
function TCollectionInspectorEditor.CurrentCollection: TCollection;
begin
  Result := nil;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) then
  begin
    Exit;
  end;

  if not (LValue.AsObject is TCollection) then
  begin
    Exit;
  end;

  Result := TCollection(LValue.AsObject);
end;

function TCollectionInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LCollection := CurrentCollection;
  if not Assigned(LCollection) then
  begin
    Exit;
  end;

  // 컬렉션은 다이얼로그가 직접(live) 편집한다 — 되쓰기 시점이 없으므로 veto 훅(OnItemSetValue)은
  // 다이얼로그를 열기 전에 한 번만 태운다(거부되면 열리지 않는다).
  Result := TInspectorCollectionDialog.Execute(LCollection,
    function: Boolean
    begin
      Result := AllowDialogChange;
    end);
end;

function TCollectionInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TCollectionInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;   // 인플레이스 편집 없음 — 다이얼로그로만 편집
end;

function TCollectionInspectorEditor.GetValueText: string;
begin
  var LCollection := CurrentCollection;
  if not Assigned(LCollection) then
  begin
    Result := inherited GetValueText;
    Exit;
  end;

  Result := Format(SRes(@SInspectorItemCount), [LCollection.ClassName, LCollection.Count]);
end;
{$ENDREGION}

var
  InspectorEditorsResStrings: array[0..0] of TResStringItem;

initialization
  InspectorEditorsResStrings[0].Res := @SInspectorItemCount; InspectorEditorsResStrings[0].Name := 'SInspectorItemCount';
  RegisterLangStrings('Vcl.Inspector.Editors', InspectorEditorsResStrings);

  GClassEditors := TDictionary<TClass, TArray<TInspectorEditorClass>>.Create;
  GTypeEditors := TDictionary<PTypeInfo, TArray<TInspectorEditorClass>>.Create;
  AddModuleUnloadProc(InspectorEditorsModuleUnload);

  // 주의: TColor/TCursor/TShortCut 은 모두 Integer 별칭이지만 각각 고유한 PTypeInfo 를 가지므로
  //   정확 매칭이 동작한다. 등록하지 않으면 tkInteger → 텍스트 에디터로 떨어진다.
  RegisterInspectorEditor(TypeInfo(TColor), TColorInspectorEditor);
  RegisterInspectorEditor(TypeInfo(TCursor), TCursorInspectorEditor);
  RegisterInspectorEditor(TypeInfo(TShortCut), TShortCutInspectorEditor);

  // 클래스 등록은 상속 체인 매칭 — TGraphic 하나로 TBitmap/TIcon/TPngImage 가 모두 걸린다.
  RegisterInspectorEditor(TFont, TFontInspectorEditor);
  RegisterInspectorEditor(TStrings, TStringsInspectorEditor);
  RegisterInspectorEditor(TGraphic, TGraphicInspectorEditor);
  RegisterInspectorEditor(Vcl.Base.Graphics.TPicture, TPictureInspectorEditor);

  // 다른 컴포넌트를 가리키는 프로퍼티는 모두 목록에서 고른다. 타입이 넓은 것은 이름으로 좁힌다.
  RegisterInspectorEditor(TComponent, TComponentRefInspectorEditor);
  RegisterPropertyEditor(TypeInfo(TComponent), nil, 'PopupMenu', TPopupMenuRefEditor);
  RegisterPropertyEditor(TypeInfo(TComponent), nil, 'Images', TImagesRefEditor);
  RegisterPropertyEditor(TypeInfo(TPageTabSheet), TPageControl, 'ActivePage', TActivePageRefEditor);
  // TCollection.Items[] 는 RTTI 프로퍼티가 아니다 — 전용 다이얼로그로만 편집한다(TOwnedCollection 포함).
  RegisterInspectorEditor(TCollection, TCollectionInspectorEditor);

finalization
  UnregisterLangStrings(InspectorEditorsResStrings);
  RemoveModuleUnloadProc(InspectorEditorsModuleUnload);
  FreeAndNil(GTypeEditors);
  FreeAndNil(GClassEditors);

end.
